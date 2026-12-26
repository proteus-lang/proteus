#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT_DIR"

MODE="${1:-default}"
PROTEUS_CC="${PROTEUS_CC:-$ROOT_DIR/bin/proteus-cc}"
TIME_BIN="/usr/bin/time"

if [ ! -x "$PROTEUS_CC" ]; then
  echo "[FAIL] Missing executable: $PROTEUS_CC" >&2
  exit 1
fi
if [ ! -x "$TIME_BIN" ]; then
  echo "[FAIL] Missing /usr/bin/time for Peak RSS measurement" >&2
  exit 1
fi

TMP_DIR="$ROOT_DIR/build/tmp_large_tu_budget_$$"
mkdir -p "$TMP_DIR"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

measure_cmd() {
  # Sets MEAS_RC, MEAS_RSS_KB, MEAS_MS
  local log="$TMP_DIR/time.log"
  local t0 t1
  t0="$(python3 -c 'import time; print(int(time.monotonic()*1000))')"
  set +e
  "$TIME_BIN" -v -o "$log" "$@" >"$TMP_DIR/cmd.out" 2>"$TMP_DIR/cmd.err"
  MEAS_RC=$?
  set -e
  t1="$(python3 -c 'import time; print(int(time.monotonic()*1000))')"
  MEAS_MS=$((t1 - t0))
  MEAS_RSS_KB="$(awk -F: '/Maximum resident set size/ { gsub(/[^0-9]/,"",$2); print $2; exit }' "$log")"
  MEAS_RSS_KB="${MEAS_RSS_KB:-0}"
}

run_cpython_budget() {
  local cp_dir="$ROOT_DIR/build/cpython312_proteus"
  if [ ! -d "$cp_dir" ]; then
    echo "[SKIP] build/cpython312_proteus not present; skipping CPython TU budget check."
    return 0
  fi
  local srcdir
  srcdir="$(grep -m1 '^srcdir=' "$cp_dir/Makefile" | sed 's/^srcdir=//' | tr -d ' \t')"
  local rss_cap_kb=$((1536 * 1024)) # 1.5 GiB

  echo "=== [Issue #1278] CPython 3.12 Heavyweight TU Budget Gate (-O, RSS <= 1.5 GiB, Time <= +15%) ==="
  local failed=0
  local spec tu max_ms out_o
  for spec in \
    "Parser/parser.c:10600" \
    "Objects/unicodeobject.c:8800" \
    "Modules/posixmodule.c:5200" \
    "Python/pylifecycle.c:3900" \
    "Python/pystate.c:4200" \
    "Python/ceval.c:4000"; do
    tu="${spec%%:*}"
    max_ms="${spec##*:}"
    out_o="$TMP_DIR/cp_$(basename "$tu" .c).o"
    measure_cmd env -u PROTEUS_GC_PROFILE -C "$cp_dir" "$PROTEUS_CC" \
      -DNDEBUG -O -std=c11 \
      -I. -I"$srcdir/Include" -I"$srcdir/Include/internal" -I"$srcdir/Modules" \
      -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include \
      -DPy_BUILD_CORE -c "$srcdir/$tu" -o "$out_o"
    local rss_mb=$((MEAS_RSS_KB / 1024))
    if [ "$MEAS_RC" -ne 0 ] || [ ! -s "$out_o" ] || [ "$MEAS_RSS_KB" -gt "$rss_cap_kb" ] || [ "$MEAS_MS" -gt "$max_ms" ]; then
      echo "  [FAIL] $tu: rc=$MEAS_RC rss=${rss_mb}MB (cap 1536MB) time=${MEAS_MS}ms (cap ${max_ms}ms)"
      head -n 5 "$TMP_DIR/cmd.err" || true
      failed=1
    else
      echo "  [PASS] $tu: rss=${rss_mb}MB time=${MEAS_MS}ms (caps: 1536MB / ${max_ms}ms)"
    fi
  done
  [ "$failed" -eq 0 ]
}

if [ "$MODE" = "--cpython-only" ]; then
  run_cpython_budget
  exit $?
fi

echo "=== [Issue #1278] Synthetic Large-TU RSS/Time & CWE-400 Budget Gate ==="

# 1. Generate deterministic ~40 KLOC synthetic large C99 TU (~300 functions, big switch, static arrays)
SYNTH_C="$TMP_DIR/large_tu_synth.c"
python3 - "$SYNTH_C" <<'PY'
import sys
out = sys.argv[1]
with open(out, "w", encoding="utf-8") as f:
    f.write("typedef struct { int id; long acc; unsigned tag; const char *name; } Item;\n")
    f.write("static const Item g_items[256] = {\n")
    for i in range(256):
        f.write(f'  {{ {i}, {i * 37}L, {i & 15}u, "item_{i}" }},\n')
    f.write("};\n")
    f.write("static int g_table[512] = {\n")
    for i in range(512):
        f.write(f"  {(i * 13 + 7) & 1023},\n")
    f.write("};\n")
    # 120 functions (~90 lines each => ~11 KLOC, ~150K asm lines ~1.6x Parser/parser.c)
    for fn in range(120):
        f.write(f"int synth_fn_{fn}(int x, int y) {{\n")
        f.write(f"  int a = x + {fn};\n")
        f.write(f"  int b = y ^ g_table[{fn & 511}];\n")
        f.write(f"  int s = (int)g_items[{fn & 255}].acc;\n")
        for k in range(18):
            f.write(f"  a = ((a + b + {k}) ^ (s >> {(k % 7) + 1})) + g_table[({fn + k}) & 511];\n")
            f.write(f"  b = (b + a) - (x & {(1 << (k % 8)) - 1});\n")
            f.write(f"  if ((a & 3) == {k & 3}) {{ s += b + {k}; }} else {{ s -= (a & 15); }}\n")
        f.write("  switch (a & 15) {\n")
        for c in range(16):
            f.write(f"    case {c}: s += b + {c * 3 + (fn & 7)}; break;\n")
        f.write("    default: s ^= a; break;\n")
        f.write("  }\n")
        f.write("  return s + a + b;\n")
        f.write("}\n")
    f.write("int synth_dispatch(int sel, int x, int y) {\n")
    f.write("  switch (sel & 63) {\n")
    for c in range(64):
        f.write(f"    case {c}: return synth_fn_{c}(x, y);\n")
    f.write("    default: return synth_fn_119(x, y);\n")
    f.write("  }\n")
    f.write("}\n")
PY
SYNTH_LINES="$(wc -l < "$SYNTH_C" | tr -d ' ')"
echo "  [INFO] Generated synthetic TU: $SYNTH_LINES lines"

# 1a. Single -O compile: RSS <= 512 MB, time <= 15s
SYNTH_O="$TMP_DIR/large_tu_synth.o"
measure_cmd env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" -O -std=c11 -c "$SYNTH_C" -o "$SYNTH_O"
SYNTH_RSS_MB=$((MEAS_RSS_KB / 1024))
if [ "$MEAS_RC" -ne 0 ] || [ ! -s "$SYNTH_O" ]; then
  echo "  [FAIL] Synthetic TU compile failed (rc=$MEAS_RC)"
  cat "$TMP_DIR/cmd.err" || true
  exit 1
fi
if [ "$MEAS_RSS_KB" -gt $((512 * 1024)) ] || [ "$MEAS_MS" -gt 15000 ]; then
  echo "  [FAIL] Synthetic TU exceeded budget: rss=${SYNTH_RSS_MB}MB (cap 512MB) time=${MEAS_MS}ms (cap 15000ms)"
  exit 1
fi
echo "  [PASS] Synthetic TU single -O: rss=${SYNTH_RSS_MB}MB (cap 512MB) time=${MEAS_MS}ms (cap 15000ms)"

# 2. 4-way parallel -O compile: aggregate Peak RSS < 2.5 GB
PIDS=()
for i in 1 2 3 4; do
  "$TIME_BIN" -v -o "$TMP_DIR/par_${i}.time" env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" -O -std=c11 -c "$SYNTH_C" -o "$TMP_DIR/par_${i}.o" \
    >"$TMP_DIR/par_${i}.out" 2>"$TMP_DIR/par_${i}.err" &
  PIDS+=($!)
done
PAR_FAIL=0
for pid in "${PIDS[@]}"; do
  if ! wait "$pid"; then PAR_FAIL=1; fi
done
if [ "$PAR_FAIL" -ne 0 ]; then
  echo "  [FAIL] 4-way parallel synthetic TU compile failed"
  exit 1
fi
TOTAL_RSS_KB=0
for i in 1 2 3 4; do
  r="$(awk -F: '/Maximum resident set size/ { gsub(/[^0-9]/,"",$2); print $2; exit }' "$TMP_DIR/par_${i}.time")"
  r="${r:-0}"
  TOTAL_RSS_KB=$((TOTAL_RSS_KB + r))
done
TOTAL_RSS_MB=$((TOTAL_RSS_KB / 1024))
if [ "$TOTAL_RSS_KB" -ge $((2560 * 1024)) ]; then
  echo "  [FAIL] 4-way parallel aggregate RSS=${TOTAL_RSS_MB}MB >= 2560MB"
  exit 1
fi
echo "  [PASS] 4-way parallel synthetic TU (-j4): sum_rss=${TOTAL_RSS_MB}MB (cap < 2560MB)"

# 3. CWE-400 diagnostic test: ~2 MB C file + ~250 KB dense token stream with syntax error near EOF
BAD_C="$TMP_DIR/cwe400_bad.c"
python3 - "$BAD_C" <<'PY'
import sys
out = sys.argv[1]
with open(out, "w", encoding="utf-8") as f:
    f.write("/* " + ("a" * 78 + "\n") * 25000 + " */\n")
    f.write("static int g_ok_arr[] = {\n")
    for i in range(6000):
        f.write(f"  {i}, {i + 1}, {i + 2}, {i + 3}, {i + 4}, {i + 5}, {i + 6}, {i + 7},\n")
    f.write("};\n")
    f.write("int broken_fn(void) { int x = ; return x; }\n")
PY
BAD_BYTES="$(wc -c < "$BAD_C" | tr -d ' ')"
measure_cmd env -u PROTEUS_GC_PROFILE "$PROTEUS_CC" -c "$BAD_C" -o "$TMP_DIR/cwe400_bad.o"
BAD_RSS_MB=$((MEAS_RSS_KB / 1024))
if [ "$MEAS_RC" -eq 0 ]; then
  echo "  [FAIL] CWE-400 bad input unexpectedly succeeded"
  exit 1
fi
if ! grep -q "C99-PARSE-001" "$TMP_DIR/cmd.err"; then
  echo "  [FAIL] CWE-400 bad input missing C99-PARSE-001 diagnostic"
  head -n 10 "$TMP_DIR/cmd.err" || true
  exit 1
fi
if [ "$MEAS_MS" -ge 2000 ] || [ "$MEAS_RSS_KB" -ge $((256 * 1024)) ]; then
  echo "  [FAIL] CWE-400 diagnostic exceeded budget: bytes=$BAD_BYTES time=${MEAS_MS}ms (cap <2000ms) rss=${BAD_RSS_MB}MB (cap <256MB)"
  exit 1
fi
echo "  [PASS] CWE-400 diagnostic (${BAD_BYTES}B): C99-PARSE-001 in ${MEAS_MS}ms (cap <2000ms), rss=${BAD_RSS_MB}MB (cap <256MB)"

# 4. O(1) string-length & embedded NUL verification
STRLEN_SCM="$TMP_DIR/test_o1_strlen.scm"
{
  echo '(!gc hybrid) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)'
  cat "$ROOT_DIR/lib/core/stdlib_macros.scm"
  cat <<'SCM'
(define (assert-eq label got want)
  (if (not (= got want))
      (begin
        (display "FAIL ") (display label) (display " got=") (display got)
        (display " want=") (display want) (newline)
        (exit 1))))
(assert-eq "lit-empty" (string-length "") 0)
(assert-eq "lit-1" (string-length "a") 1)
(assert-eq "lit-5" (string-length "hello") 5)
(assert-eq "lit-7" (string-length "1234567") 7)
(assert-eq "lit-8" (string-length "12345678") 8)
(assert-eq "lit-9" (string-length "123456789") 9)
(let ((z (make-string 16 #\x)))
  (string-set! z 4 (integer->char 0))
  (assert-eq "embedded-nul" (string-length z) 16))
(let ((big (make-string 2097152 #\a)))
  (let loop ((i 0) (acc 0))
    (if (>= i 10000)
        (assert-eq "o1-2mb-x10000" acc 20971520000)
        (loop (+ i 1) (+ acc (string-length big))))))
(display "O1_STRLEN_OK\n")
SCM
} > "$STRLEN_SCM"
if [ -x "$ROOT_DIR/build/proteus-modular" ] && [ -f "$ROOT_DIR/build/proteus_stdlib_gc.o" ]; then
  "$ROOT_DIR/build/proteus-modular" < "$STRLEN_SCM" > "$TMP_DIR/test_o1_strlen.s"
  as --64 "$TMP_DIR/test_o1_strlen.s" -o "$TMP_DIR/test_o1_strlen.o"
  ld -m elf_x86_64 -static --gc-sections "$TMP_DIR/test_o1_strlen.o" "$ROOT_DIR/build/proteus_stdlib_gc.o" -o "$TMP_DIR/test_o1_strlen"
  measure_cmd "$TMP_DIR/test_o1_strlen"
  if [ "$MEAS_RC" -ne 0 ] || ! grep -q "O1_STRLEN_OK" "$TMP_DIR/cmd.out" || [ "$MEAS_MS" -ge 500 ]; then
    echo "  [FAIL] O(1) string-length check failed: rc=$MEAS_RC time=${MEAS_MS}ms (cap <500ms)"
    cat "$TMP_DIR/cmd.out" "$TMP_DIR/cmd.err" || true
    exit 1
  fi
  echo "  [PASS] O(1) string-length (2MB x 10000 + embedded NUL + literals): ${MEAS_MS}ms (cap <500ms)"
else
  echo "  [SKIP] build/proteus-modular or build/proteus_stdlib_gc.o missing; skipping O(1) strlen micro-bench."
fi

echo "=== [PASS] test_c99_large_tu_budget ALL CHECKS PASSED ==="
