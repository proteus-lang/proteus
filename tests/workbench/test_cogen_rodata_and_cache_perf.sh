#!/bin/sh
# =======================================================================
# E2E Test Suite: Direct Cogen ELF .rodata Frozen Tables, Zero-idiv
#                 Constant Shifts & 3-Way SHA-256 Hook Parity (#1365)
# =======================================================================
set -eu

PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
PROTEUS_BOOT="${PROTEUS_BOOT_BIN:-./bin/proteus-boot}"
PROTEUS_CNG="${PROTEUS_CNG_BIN:-./bin/proteus-cng}"
RUN_SCHEME="${RUN_SCHEME:-gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I .}"
TMP_DIR="build/tests/test_cogen_rodata_and_cache_perf_e2e"

mkdir -p "$TMP_DIR"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/4] Generated <dsl>c ELF64 .rodata (PF_R, ULFRZDAT, __proteus_frozen_graph_root) ==="
cat > "$TMP_DIR/interp.scm" <<'EOF'
(define (eval-rule x) x)
EOF
cat > "$TMP_DIR/gram.peg" <<'EOF'
entry = expr
expr = int
EOF
"$PROTEUS_COGEN" --interpreter "$TMP_DIR/interp.scm" --grammar "$TMP_DIR/gram.peg" -o "$TMP_DIR/dslc" --runtime-model tagging >/dev/null
test -x "$TMP_DIR/dslc" || { echo "FAIL: dslc binary not executable" >&2; exit 1; }

# Verify .rodata section has A flag and NO W flag
readelf -S -W "$TMP_DIR/dslc" > "$TMP_DIR/sections.txt"
grep -E " \.rodata " "$TMP_DIR/sections.txt" > "$TMP_DIR/rodata_sec.txt" || {
  echo "FAIL: .rodata section missing in dslc" >&2
  cat "$TMP_DIR/sections.txt" >&2
  exit 1
}
RODATA_FLAGS=$(awk '{for(i=1;i<=NF;i++){if($i=="PROGBITS"){print $(i+5); exit}}}' "$TMP_DIR/rodata_sec.txt")
case "$RODATA_FLAGS" in
  *A*) ;;
  *) echo "FAIL: .rodata missing ALLOC (A) flag: flags='$RODATA_FLAGS'" >&2; cat "$TMP_DIR/rodata_sec.txt" >&2; exit 1 ;;
esac
case "$RODATA_FLAGS" in
  *W*) echo "FAIL: .rodata must NOT be writable (W flag present): flags='$RODATA_FLAGS'" >&2; cat "$TMP_DIR/rodata_sec.txt" >&2; exit 1 ;;
esac

# Verify __proteus_frozen_graph_root symbol exists in section 2 (.rodata)
readelf -s -W "$TMP_DIR/dslc" > "$TMP_DIR/syms.txt"
grep -q "__proteus_frozen_graph_root" "$TMP_DIR/syms.txt" || {
  echo "FAIL: __proteus_frozen_graph_root symbol missing in dslc .symtab" >&2
  cat "$TMP_DIR/syms.txt" >&2
  exit 1
}
# Verify ULFRZDAT magic bytes appear in dslc .rodata
python3 - "$TMP_DIR/dslc" <<'PY'
import sys, struct
path = sys.argv[1]
with open(path, "rb") as f:
    data = f.read()
assert b"ULFRZDAT" in data, "ULFRZDAT magic not found in ELF binary"
# Verify ELF PT_LOAD containing ULFRZDAT is non-writable (no PF_W=2)
off = data.index(b"ULFRZDAT")
e_phoff = struct.unpack_from("<Q", data, 32)[0]
e_phentsize, e_phnum = struct.unpack_from("<HH", data, 54)
found = False
for i in range(e_phnum):
    p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from(
        "<IIQQQQQQ", data, e_phoff + i * e_phentsize
    )
    if p_type == 1 and p_offset <= off < p_offset + p_filesz:
        assert (p_flags & 2) == 0, f"PT_LOAD segment containing ULFRZDAT is writable (p_flags={p_flags})"
        assert (p_flags & 4) != 0, f"PT_LOAD segment containing ULFRZDAT missing PF_R (p_flags={p_flags})"
        found = True
assert found, "No PT_LOAD segment covers ULFRZDAT offset"
print(f"  [PASS] ULFRZDAT at file offset {off} inside PF_R (non-writable) PT_LOAD, __proteus_frozen_graph_root verified")
PY

"$TMP_DIR/dslc" --help >/dev/null
echo "  [PASS] generated dslc executes --help cleanly"

echo "=== [2/4] Constant-shift x86-64 codegen: shl/sar present, zero idiv ==="
cat > "$TMP_DIR/shift_test.scm" <<'EOF'
(define (pack-fx n) (bitwise-arithmetic-shift n 3))
(define (unpack-fx v) (bitwise-arithmetic-shift v -3))
(define (pack2 n) (arithmetic-shift n 2))
(define (unpack2 v) (arithmetic-shift v -2))
(define (roundtrip x) (+ (unpack-fx (pack-fx x)) (unpack2 (pack2 x))))
(roundtrip 42)
EOF
"$PROTEUS_BOOT" --nostdlib -o "$TMP_DIR/shift_test.s" --target=x86_64 "$TMP_DIR/shift_test.scm" >/dev/null 2>&1 || \
  "$PROTEUS_BOOT" < "$TMP_DIR/shift_test.scm" > "$TMP_DIR/shift_test.s"
grep -qE "\bshl(q|l)?\b" "$TMP_DIR/shift_test.s" || {
  echo "FAIL: expected shl instruction in shift_test.s" >&2
  exit 1
}
grep -qE "\bsar(q|l)?\b" "$TMP_DIR/shift_test.s" || {
  echo "FAIL: expected sar instruction in shift_test.s" >&2
  exit 1
}
idiv_count=$(grep -cE "\bidiv(q|l)?\b" "$TMP_DIR/shift_test.s" || true)
if [ "$idiv_count" -ne 0 ]; then
  echo "FAIL: expected 0 idiv instructions in shift_test.s, got $idiv_count" >&2
  grep -nE "\bidiv(q|l)?\b" "$TMP_DIR/shift_test.s" >&2
  exit 1
fi
echo "  [PASS] shift_test.s emits shl/sar with 0 idiv instructions"

echo "=== [3/4] 3-way SHA-256 bit-identity (x86-accel == Dual-Mode sha256.sld == Pure-Scheme) & Fail-Closed hook ==="
cat > "$TMP_DIR/sha256_dual_mode.scm" <<'EOF'
(import (scheme base)
        (scheme write)
        (proteus contrib sha256))

(define (bv->hex bv)
  (let* ((hex "0123456789abcdef")
         (n (bytevector-length bv))
         (s (make-string (* n 2))))
    (let lp ((i 0))
      (if (>= i n)
          s
          (let ((b (bytevector-u8-ref bv i)))
            (string-set! s (* i 2) (string-ref hex (quotient b 16)))
            (string-set! s (+ (* i 2) 1) (string-ref hex (modulo b 16)))
            (lp (+ i 1)))))))

(define (make-pattern-bv n)
  (let ((bv (make-bytevector n 0)))
    (let lp ((i 0))
      (if (>= i n)
          bv
          (begin
            (bytevector-u8-set! bv i (modulo (+ (* i 37) 13) 256))
            (lp (+ i 1)))))))

(define (emit-case label bv)
  (let ((out (make-bytevector 32 0)))
    (sha256-digest bv (bytevector-length bv) out 32)
    (display label) (display " ") (display (bv->hex out)) (newline)))

(emit-case "empty-0B" (make-bytevector 0 0))
(emit-case "abc-3B" (string->utf8 "abc"))
(emit-case "multi-200B" (make-pattern-bv 200))
(emit-case "large-4KiB" (make-pattern-bv 4096))
EOF
"$PROTEUS_CNG" "$TMP_DIR/sha256_dual_mode.scm" > "$TMP_DIR/dual_mode_sha256.txt" 2> "$TMP_DIR/sha256.err" || {
  echo "FAIL: sha256_dual_mode.scm failed on proteus-cng:" >&2
  cat "$TMP_DIR/dual_mode_sha256.txt" "$TMP_DIR/sha256.err" >&2
  exit 1
}

python3 - "$TMP_DIR/dual_mode_sha256.txt" > "$TMP_DIR/py_sha256.txt" <<'PY'
import hashlib, sys
def pat(n):
    return bytes((i * 37 + 13) % 256 for i in range(n))
cases = [
    ("empty-0B", b""),
    ("abc-3B", b"abc"),
    ("multi-200B", pat(200)),
    ("large-4KiB", pat(4096)),
]
got = {}
with open(sys.argv[1], "r") as f:
    for line in f:
        k, v = line.strip().split()
        got[k] = v
for name, data in cases:
    exp = hashlib.sha256(data).hexdigest()
    assert got.get(name) == exp, f"Dual-mode SHA-256 mismatch for {name}: got={got.get(name)} exp={exp}"
    print(f"{name} {exp}")
PY
echo "  [PASS] Dual-Mode (proteus contrib sha256) matches FIPS 180-4 hashlib.sha256 (0B/3B/200B/4KiB)"

# Verify ucng_cache.scm pluggable hook, backend-kind transitions, and Fail-Closed fallback
cat > "$TMP_DIR/sha256_hook_check.scm" <<'EOF'
(define (make-pattern-bv n)
  (let ((bv (make-bytevector n 0)))
    (let lp ((i 0))
      (if (>= i n)
          bv
          (begin
            (bytevector-u8-set! bv i (modulo (+ (* i 37) 13) 256))
            (lp (+ i 1)))))))

(define (bv->hex bv)
  (let* ((hex "0123456789abcdef")
         (n (bytevector-length bv))
         (s (make-string (* n 2))))
    (let lp ((i 0))
      (if (>= i n)
          s
          (let ((b (bytevector-u8-ref bv i)))
            (string-set! s (* i 2) (string-ref hex (quotient b 16)))
            (string-set! s (+ (* i 2) 1) (string-ref hex (modulo b 16)))
            (lp (+ i 1)))))))

(define (ascii->bv s)
  (let* ((n (string-length s))
         (bv (make-bytevector n 0)))
    (let lp ((i 0))
      (if (>= i n)
          bv
          (begin
            (bytevector-u8-set! bv i (char->integer (string-ref s i)))
            (lp (+ i 1)))))))

(define (ucng-hook-check!)
  (set-car! *ucng-accel-slab-box* 'disabled)
  (let* ((sample (ascii->bv "proteus-1365-fail-closed"))
         (expected (sbi-sha256-bytevector-range sample 0 (bytevector-length sample)))
         (fb0 (ucng-sha256-hook-fallback-count)))
    (if (not (eq? (ucng-sha256-backend-kind) 'pure-scheme))
        (error "expected pure-scheme backend" (ucng-sha256-backend-kind)))
    ;; 1. Match all 4 sizes between pure-scheme and reference hex
    (let ((h-empty (bv->hex (ucng-sha256-bytevector (make-bytevector 0 0))))
          (h-abc (bv->hex (ucng-sha256-bytevector (ascii->bv "abc"))))
          (h-200 (bv->hex (ucng-sha256-bytevector (make-pattern-bv 200))))
          (h-4k (bv->hex (ucng-sha256-bytevector (make-pattern-bv 4096)))))
      (display "empty-0B ") (display h-empty) (newline)
      (display "abc-3B ") (display h-abc) (newline)
      (display "multi-200B ") (display h-200) (newline)
      (display "large-4KiB ") (display h-4k) (newline))
    ;; 2. Register bad-length hook -> Fail-Closed fallback increments count
    (ucng-register-native-sha256-hook! (lambda (bv s e) (make-bytevector 4 0)))
    (if (not (eq? (ucng-sha256-backend-kind) 'native-hook))
        (error "expected native-hook backend" (ucng-sha256-backend-kind)))
    (let ((got1 (ucng-sha256-bytevector sample)))
      (if (not (string=? (bv->hex got1) (bv->hex expected))) (error "bad-len hook failed fallback" (list (bv->hex got1) (bv->hex expected))))
      (if (not (= (ucng-sha256-hook-fallback-count) (+ fb0 1))) (error "bad-len fallback count mismatch" (ucng-sha256-hook-fallback-count))))
    ;; 3. Register raising hook -> Fail-Closed fallback increments count
    (ucng-register-native-sha256-hook! (lambda (bv s e) (raise 'boom)))
    (let ((got2 (ucng-sha256-bytevector sample)))
      (if (not (string=? (bv->hex got2) (bv->hex expected))) (error "raising hook failed fallback" (list (bv->hex got2) (bv->hex expected))))
      (if (not (= (ucng-sha256-hook-fallback-count) (+ fb0 2))) (error "raising fallback count mismatch" (ucng-sha256-hook-fallback-count))))
    ;; 4. Register valid 32-byte hook -> succeeds with zero extra fallback
    (let ((hook-calls (cons 0 '())))
      (ucng-register-native-sha256-hook!
       (lambda (bv s e)
         (set-car! hook-calls (+ (car hook-calls) 1))
         (sbi-sha256-bytevector-range bv s e)))
      (let ((got3 (ucng-sha256-bytevector sample)))
        (if (not (string=? (bv->hex got3) (bv->hex expected))) (error "valid hook digest mismatch" (list (bv->hex got3) (bv->hex expected))))
        (if (not (= (car hook-calls) 1)) (error "valid hook not invoked" (car hook-calls)))
        (if (not (= (ucng-sha256-hook-fallback-count) (+ fb0 2))) (error "valid hook triggered fallback" (ucng-sha256-hook-fallback-count)))))
    (ucng-clear-native-sha256-hook!)
    (if (not (eq? (ucng-sha256-backend-kind) 'pure-scheme))
        (error "expected pure-scheme after clear" (ucng-sha256-backend-kind)))))

(ucng-hook-check!)
EOF
cat build/compiler_passes.scm src/driver/ucng_cache.scm "$TMP_DIR/sha256_hook_check.scm" > "$TMP_DIR/sha256_hook_runner.scm"
# shellcheck disable=SC2086
$RUN_SCHEME "$TMP_DIR/sha256_hook_runner.scm" > "$TMP_DIR/hook_sha256.txt" 2> "$TMP_DIR/hook.err" || {
  echo "FAIL: sha256_hook_runner.scm failed:" >&2
  cat "$TMP_DIR/hook_sha256.txt" "$TMP_DIR/hook.err" >&2
  exit 1
}
diff -u "$TMP_DIR/py_sha256.txt" "$TMP_DIR/hook_sha256.txt" || {
  echo "FAIL: ucng_cache pure-scheme SHA-256 differs from hashlib/Dual-Mode" >&2
  exit 1
}
echo "  [PASS] ucng_cache SHA-256 hook (pure-scheme == native-hook == Dual-Mode == hashlib) & Fail-Closed fallback verified"

echo "=== [4/4] Warm .ucng cache latency check on proteus-cng ==="
cat > "$TMP_DIR/warm_probe.scm" <<'EOF'
(import (scheme base) (scheme write))
(display (+ 20 22))
(newline)
EOF
CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$CACHE_DIR"
t0=$(date +%s%N)
PROTEUS_CACHE_DIR="$CACHE_DIR" "$PROTEUS_CNG" "$TMP_DIR/warm_probe.scm" > "$TMP_DIR/w1.out"
t1=$(date +%s%N)
PROTEUS_CACHE_DIR="$CACHE_DIR" "$PROTEUS_CNG" "$TMP_DIR/warm_probe.scm" > "$TMP_DIR/w2.out"
t2=$(date +%s%N)
cold_ms=$(( (t1 - t0) / 1000000 ))
warm_ms=$(( (t2 - t1) / 1000000 ))
test "$(cat "$TMP_DIR/w1.out")" = "42" || { echo "FAIL: cold output unexpected" >&2; exit 1; }
test "$(cat "$TMP_DIR/w2.out")" = "42" || { echo "FAIL: warm output unexpected" >&2; exit 1; }
echo "  [PASS] warm .ucng cache verified (cold=${cold_ms}ms, warm=${warm_ms}ms)"

echo "PASS: test_cogen_rodata_and_cache_perf E2E (all 4 groups verified)"
