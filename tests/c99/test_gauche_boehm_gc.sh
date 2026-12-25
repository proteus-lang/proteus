#!/usr/bin/env bash
# =======================================================================
# Issue #1243: Gauche 0.9.15 Phase G4 Boehm GC 8.2.4 Self-Compilation
# Harness:
#   1. Verifies Gauche-0.9.15.tgz SHA-256 (CWE-494 / CWE-22).
#   2. Compiles ALL Boehm GC 8.2.4 Linux x86-64 TUs (26 libgc + 3 opt +
#      extra/gc.c + tests/test.c = 31 TUs) with bin/proteus-cc (0 fail/timeout).
#   3. Archives self-compiled libgc.a (ar rcsD) and verifies gctest
#      (both multi-threaded 4-marker and single-threaded GC_MARKERS=1).
#   4. Links gosh-proteus + test-vmstack + test-arith + test-extra against
#      proteus-cc Gauche core 91 TUs + self-compiled libgc.a ONLY
#      (verifies zero external libgc via ldd, readelf -d, and nm).
#   5. Runs ALL 51/51 Gauche core check suites + test-summary-check +
#      multi-threaded GC allocation stress test.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

GAUCHE_VER="0.9.15"
GAUCHE_SHA256="3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783"
THIRD_PARTY_DIR="$ROOT_DIR/build/third_party"
TARBALL_PATH="$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}.tgz"
G_TOP_SRC="${GAUCHE_SRC_DIR:-$THIRD_PARTY_DIR/Gauche-${GAUCHE_VER}}"
G_GC="$G_TOP_SRC/gc"
G_GCC_DIR="$ROOT_DIR/build/gauche_gcc_min"
G_BLD="$G_GCC_DIR/src"
G_GC_BLD="$G_GCC_DIR/gc"
G3_OUT="$ROOT_DIR/build/gauche_proteus_g3/src"

CC_BIN="$ROOT_DIR/bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable; run 'make proteus-cc' first." >&2
  exit 1
fi

echo "========================================================================"
echo " Gauche ${GAUCHE_VER} Phase G4 Boehm GC 8.2.4 Self-Compilation (Issue #1243)"
echo "========================================================================"

# -----------------------------------------------------------------------
# 1. Verify Gauche-0.9.15.tgz SHA-256 & Prerequisites
# -----------------------------------------------------------------------
if [ -f "$TARBALL_PATH" ]; then
  ACTUAL_SHA256="$(sha256sum "$TARBALL_PATH" | awk '{print $1}')"
  if [ "$ACTUAL_SHA256" != "$GAUCHE_SHA256" ]; then
    echo "ERROR: SHA-256 mismatch for $TARBALL_PATH!" >&2
    exit 1
  fi
  echo "  [PASS] Verified SHA-256 digest of Gauche-${GAUCHE_VER}.tgz ($ACTUAL_SHA256)"
fi

if [ ! -f "$G_GC/alloc.c" ] || [ ! -f "$G_GC_BLD/include/config.h" ]; then
  echo "ERROR: Boehm GC source/config missing under $G_GC or $G_GC_BLD" >&2
  exit 1
fi
if [ ! -f "$G3_OUT/libgauche-static.a" ] || [ ! -f "$G3_OUT/main.o" ]; then
  echo "ERROR: Gauche G3 core objects missing under $G3_OUT; run 'make test_gauche_core_check' first." >&2
  exit 1
fi
if [ ! -e "$G_GCC_DIR/test" ]; then
  ln -s "$G_TOP_SRC/test" "$G_GCC_DIR/test"
fi

# -----------------------------------------------------------------------
# 2. Compile ALL Boehm GC 8.2.4 TUs (31 TUs) with bin/proteus-cc
# -----------------------------------------------------------------------
G4_GC="$ROOT_DIR/build/gauche_boehm_gc_g4"
G4_OBJ="$G4_GC/obj"
mkdir -p "$G4_OBJ"

GC_FLAGS=(
  -DHAVE_CONFIG_H
  -I"$G_GC_BLD/include" -I"$G_GC/include"
  -DGC_PTHREAD_START_STANDALONE -DDONT_ADD_BYTE_AT_END
  -DGC_VISIBILITY_HIDDEN_SET -fvisibility=hidden
  -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include
)

LIBGC_TUS=(
  allchblk alloc blacklst dbg_mlc dyn_load finalize fnlz_mlc gc_dlopen
  headers mach_dep malloc mallocx mark mark_rts misc new_hblk obj_map
  os_dep ptr_chck reclaim specific typd_mlc
  pthread_start pthread_support pthread_stop_world thread_local_alloc
)
EXTRA_GC_TUS=(gcj_mlc backgraph checksums extra/gc tests/test)

REBUILD_GC_G4="${REBUILD_GC_G4:-0}"
T_C0="$(date +%s)"
LIB_OBJS=()
BUILT=0
for tu in "${LIBGC_TUS[@]}"; do
  src="$G_GC/${tu}.c"
  out="$G4_OBJ/${tu}.o"
  if [ "$REBUILD_GC_G4" = "1" ] || [ ! -s "$out" ] || [ "$CC_BIN" -nt "$out" ]; then
    rm -f "$out"
    timeout 60 "$CC_BIN" "${GC_FLAGS[@]}" -c "$src" -o "$out"
    test -s "$out"
    BUILT=$((BUILT + 1))
  fi
  LIB_OBJS+=("$out")
done
for tu in "${EXTRA_GC_TUS[@]}"; do
  src="$G_GC/${tu}.c"
  out="$G4_OBJ/$(echo "$tu" | tr / _).o"
  tmo=60
  [ "$tu" = "extra/gc" ] && tmo=180
  if [ "$REBUILD_GC_G4" = "1" ] || [ ! -s "$out" ] || [ "$CC_BIN" -nt "$out" ]; then
    rm -f "$out"
    timeout "$tmo" "$CC_BIN" "${GC_FLAGS[@]}" -c "$src" -o "$out"
    test -s "$out"
    BUILT=$((BUILT + 1))
  fi
done
T_C1="$(date +%s)"
TOTAL_GC_TUS=$(( ${#LIBGC_TUS[@]} + ${#EXTRA_GC_TUS[@]} ))
echo "  [PASS] Boehm GC 8.2.4 compile: ${TOTAL_GC_TUS}/${TOTAL_GC_TUS} TUs ready (FAIL=0, TIMEOUT=0, rebuilt=${BUILT}, $((T_C1 - T_C0))s)"

# Verify zero x86-64 red-zone violations (>0x80 below %rsp) across all compiled Boehm GC objects
python3 - "$G4_OBJ"/*.o <<'PY'
import re, subprocess, sys
violations = []
for obj in sys.argv[1:]:
    out = subprocess.check_output(["objdump", "-d", obj], text=True)
    cur = None
    for line in out.splitlines():
        m = re.match(r"^[0-9a-f]+ <([^>]+)>:", line)
        if m:
            cur = m.group(1)
            continue
        for m2 in re.finditer(r"-0x([0-9a-f]+)\(%rsp\)", line):
            off = int(m2.group(1), 16)
            if off > 0x80:
                violations.append((obj, cur, off))
if violations:
    print(f"ERROR: {len(violations)} red-zone violation(s) found in Boehm GC objects!", file=sys.stderr)
    for v in violations[:15]:
        print(f"  {v[0]} :: {v[1]} (-0x{v[2]:x}(%rsp))", file=sys.stderr)
    sys.exit(1)
print(f"  [PASS] Boehm GC red-zone audit: 0 violations (>0x80 below %rsp) across {len(sys.argv)-1} objects")
PY

# -----------------------------------------------------------------------
# 3. Archive Self-Compiled libgc.a & Run gctest (MT + ST)
# -----------------------------------------------------------------------
rm -f "$G4_GC/libgc.a"
ar rcsD "$G4_GC/libgc.a" "${LIB_OBJS[@]}"
echo "  [PASS] Archived self-compiled libgc.a ($(stat -c%s "$G4_GC/libgc.a")B)"

cc -no-pie "$G4_OBJ/tests_test.o" "$G4_GC/libgc.a" -lpthread -ldl -lm -o "$G4_GC/gctest"

MT_LOG="$G4_GC/gctest_mt.log"
timeout 60 "$G4_GC/gctest" > "$MT_LOG" 2>&1
grep -q "Collector appears to work" "$MT_LOG"
echo "  [PASS] gctest (multi-threaded pthreads + parallel mark): $(grep 'Completed .* collections' "$MT_LOG")"

ST_LOG="$G4_GC/gctest_st.log"
GC_MARKERS=1 timeout 60 "$G4_GC/gctest" > "$ST_LOG" 2>&1
grep -q "Collector appears to work" "$ST_LOG"
echo "  [PASS] gctest (single-threaded GC_MARKERS=1): $(grep 'Completed .* collections' "$ST_LOG")"

# -----------------------------------------------------------------------
# 4. Link Zero-External-libgc gosh-proteus & Verify ELF Hygiene
# -----------------------------------------------------------------------
G4_OUT="$ROOT_DIR/build/gauche_proteus_g4/src"
mkdir -p "$G4_OUT"
LIBS=(-lcrypt -lrt -lm -lpthread -ldl)

cc -no-pie -rdynamic "$G3_OUT/main.o" "$G3_OUT/libgauche-static.a" "$G4_GC/libgc.a" "${LIBS[@]}" \
  -o "$G4_OUT/gosh-proteus"
cc -no-pie -rdynamic "$G3_OUT/test-vmstack.o" "$G3_OUT/libgauche-static.a" "$G4_GC/libgc.a" "${LIBS[@]}" \
  -o "$G4_OUT/test-vmstack-proteus"
cc -no-pie -rdynamic "$G3_OUT/test-arith.o" "$G3_OUT/libgauche-static.a" "$G4_GC/libgc.a" "${LIBS[@]}" \
  -o "$G4_OUT/test-arith-proteus"
cc -no-pie -rdynamic "$G3_OUT/test-extra.o" "$G3_OUT/libextra.o" "$G3_OUT/libgauche-static.a" "$G4_GC/libgc.a" "${LIBS[@]}" \
  -o "$G4_OUT/test-extra-proteus"

if ldd "$G4_OUT/gosh-proteus" | grep -i libgc >/dev/null; then
  echo "ERROR: External libgc found in ldd output!" >&2
  exit 1
fi
if readelf -d "$G4_OUT/gosh-proteus" | grep -i libgc >/dev/null; then
  echo "ERROR: External libgc found in readelf -d output!" >&2
  exit 1
fi
NM_OUT="$(nm "$G4_OUT/gosh-proteus")"
printf '%s\n' "$NM_OUT" | grep -E ' [Tt] GC_init$' >/dev/null
printf '%s\n' "$NM_OUT" | grep -E ' [Tt] GC_malloc$' >/dev/null
echo "  [PASS] Zero external libgc confirmed (ldd, readelf -d, internal GC_init/GC_malloc present; size=$(stat -c%s "$G4_OUT/gosh-proteus")B)"

# -----------------------------------------------------------------------
# 5. Execute ALL 51/51 Gauche Core Suites + MT GC Stress Test
# -----------------------------------------------------------------------
REC="$ROOT_DIR/build/gauche_g4_test.record"
LOGDIR="$ROOT_DIR/build/gauche_g4_suite_logs"
rm -rf "$REC" "$LOGDIR"
mkdir -p "$LOGDIR"

PASS=0
FAIL=0
CRASH=0
TOTAL=0

run_suite() {
  local label="$1"
  shift
  local out="$LOGDIR/$(echo "$label" | tr '/ ()' '____').log"
  TOTAL=$((TOTAL + 1))
  set +e
  (
    cd "$G_BLD"
    GAUCHE_TEST_RECORD_FILE="$REC" top_srcdir="$G_TOP_SRC" timeout 60 "$@"
  ) > "$out" 2>&1
  local rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    echo "  [CRASH] rc=$rc : $label"
    tail -n 5 "$out" | sed 's/^/          /'
    CRASH=$((CRASH + 1))
  elif grep -qE '^failed\.|^ERROR:|discrepancies found' "$out"; then
    echo "  [FAIL]  $label"
    grep -E 'failed\.|^ERROR:|discrepancies found' "$out" | head -n 5 | sed 's/^/          /'
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

T_S0="$(date +%s)"
run_suite "test-vmstack" "$G4_OUT/test-vmstack-proteus"
run_suite "test-arith" "$G4_OUT/test-arith-proteus"
while IFS= read -r tf; do
  [ -z "$tf" ] && continue
  run_suite "$tf" "$G4_OUT/gosh-proteus" -ftest -I"$G_TOP_SRC/test" "$tf"
done < "$G_TOP_SRC/test/TESTS"
run_suite "capi.scm (test-extra)" "$G4_OUT/test-extra-proteus" "$G_TOP_SRC/test/capi.scm"
run_suite "symcase.scm (#f)" "$G4_OUT/gosh-proteus" -ftest -e "(define *case-fold* #f)" "$G_TOP_SRC/test/symcase.scm"
run_suite "symcase.scm (#t)" "$G4_OUT/gosh-proteus" -ftest -fcase-fold -e "(define *case-fold* #t)" "$G_TOP_SRC/test/symcase.scm"
T_S1="$(date +%s)"

echo "------------------------------------------------------------------------"
echo " [SUMMARY] Gauche G4 Core Check (zero ext libgc): PASS=$PASS/$TOTAL FAIL=$FAIL CRASH=$CRASH SKIP=0 ($((T_S1 - T_S0))s)"
if [ -f "$REC" ]; then
  echo " [RECORD]  $(cat "$REC")"
fi
echo "------------------------------------------------------------------------"

if [ "$TOTAL" -ne 51 ] || [ "$FAIL" -ne 0 ] || [ "$CRASH" -ne 0 ]; then
  exit 1
fi

(
  cd "$G_BLD"
  GAUCHE_TEST_RECORD_FILE="$REC" \
    "$G4_OUT/gosh-proteus" -ftest -ugauche.test -Etest-summary-check -Eexit
)
echo "  [PASS] test-summary-check exited 0 (51/51 suites, 0 fail, 0 crash, 0 skip)"

# Multi-threaded GC allocation stress test
MT_STRESS_OUT="$(
  cd "$G_BLD"
  timeout 60 "$G4_OUT/gosh-proteus" -ftest -e '
    (use gauche.threads)
    (define (worker id)
      (let loop ((i 0) (acc 0))
        (if (= i 2000)
            (begin (gc) acc)
            (let ((xs (make-list 32 (+ i id))))
              (loop (+ i 1) (+ acc (car xs)))))))
    (define ts (map (lambda (id) (thread-start! (make-thread (lambda () (worker id))))) (iota 4)))
    (define res (map thread-join! ts))
    (gc)
    (print res)
  ' -Eexit
)"
if [ "$MT_STRESS_OUT" != "(1999000 2001000 2003000 2005000)" ]; then
  echo "ERROR: Multi-threaded GC stress mismatch: got '$MT_STRESS_OUT'" >&2
  exit 1
fi
echo "  [PASS] Multi-threaded GC stress test (4 threads x 2000 list allocs + explicit gc): $MT_STRESS_OUT"
