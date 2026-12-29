#!/usr/bin/env bash
# =======================================================================
# Issue #1370: Inline Bitwise Arithmetic Shift / XOR & VM Warm Startup
# Regression, Disassembly, Cross-Engine Correctness & Latency Test Suite
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_1370_test.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== [Issue #1370] Inline Bitwise Shift/XOR & VM Warm Startup Verification ==="

# -----------------------------------------------------------------------
# 1. Disassembly Verification: proteus_fn_ubc_sha256_bv has ZERO idiv/imul
# -----------------------------------------------------------------------
echo "--- [1/5] Checking bin/proteus-vm proteus_fn_ubc_sha256_bv disassembly ---"
SHA_DISASM="$TMP_DIR/ubc_sha256.disasm"
objdump -d --disassemble=proteus_fn_ubc_sha256_bv bin/proteus-vm > "$SHA_DISASM"
SHA_LINES="$(wc -l < "$SHA_DISASM")"
SHA_IDIV="$(grep -Ec '\bidiv\b' "$SHA_DISASM" || true)"
SHA_IMUL="$(grep -Ec '\bimul\b' "$SHA_DISASM" || true)"
SHA_SAR="$(grep -Ec '\bsar\b' "$SHA_DISASM" || true)"
SHA_SHL="$(grep -Ec '\bshl\b' "$SHA_DISASM" || true)"
SHA_XOR="$(grep -Ec '\bxor\b' "$SHA_DISASM" || true)"
echo "  proteus_fn_ubc_sha256_bv: lines=$SHA_LINES idiv=$SHA_IDIV imul=$SHA_IMUL sar=$SHA_SAR shl=$SHA_SHL xor=$SHA_XOR"
if [ "$SHA_LINES" -lt 20 ]; then
  echo "FAIL: proteus_fn_ubc_sha256_bv symbol missing or empty in bin/proteus-vm" >&2
  exit 1
fi
if [ "$SHA_IDIV" -ne 0 ]; then
  echo "FAIL: expected 0 idiv in proteus_fn_ubc_sha256_bv, found $SHA_IDIV" >&2
  exit 1
fi
if [ "$SHA_IMUL" -ne 0 ]; then
  echo "FAIL: expected 0 imul in proteus_fn_ubc_sha256_bv, found $SHA_IMUL" >&2
  exit 1
fi
if [ "$SHA_SAR" -lt 10 ] || [ "$SHA_SHL" -lt 5 ]; then
  echo "FAIL: expected inline sar/shl instructions in proteus_fn_ubc_sha256_bv" >&2
  exit 1
fi
echo "  [PASS] proteus_fn_ubc_sha256_bv has 0 idiv, 0 imul, inline sar/shl/xor"

# -----------------------------------------------------------------------
# 2. Standalone x86-64 & AArch64 Backend Codegen Verification
# -----------------------------------------------------------------------
echo "--- [2/5] Checking standalone x86-64 & AArch64 direct shift codegen ---"
cat > "$TMP_DIR/shift_unit.scm" <<'EOF'
(define (shift-const-r x) (arithmetic-shift x -7))
(define (shift-const-l x) (bitwise-arithmetic-shift (bitwise-and x 127) 25))
(define (shift-dyn x k) (arithmetic-shift x k))
(+ (+ (shift-const-r 1024) (shift-const-l 3)) (shift-dyn -16 -2))
EOF

./bin/proteus-boot --target=asm "$TMP_DIR/shift_unit.scm" -o "$TMP_DIR/shift_unit.x86.s"
./bin/proteus-boot --target=aarch64 "$TMP_DIR/shift_unit.scm" -o "$TMP_DIR/shift_unit.arm.s"

X86_IDIV="$(grep -Ec '\bidiv\b' "$TMP_DIR/shift_unit.x86.s" || true)"
X86_SAR="$(grep -Ec '\bsar\b' "$TMP_DIR/shift_unit.x86.s" || true)"
X86_SHL="$(grep -Ec '\bshl\b' "$TMP_DIR/shift_unit.x86.s" || true)"
ARM_SDIV="$(grep -Ec '\bsdiv\b' "$TMP_DIR/shift_unit.arm.s" || true)"
ARM_ASR="$(grep -Ec '\basr\b' "$TMP_DIR/shift_unit.arm.s" || true)"
ARM_LSL="$(grep -Ec '\blsl\b' "$TMP_DIR/shift_unit.arm.s" || true)"
echo "  x86-64: idiv=$X86_IDIV sar=$X86_SAR shl=$X86_SHL | AArch64: sdiv=$ARM_SDIV asr=$ARM_ASR lsl=$ARM_LSL"
if [ "$X86_IDIV" -ne 0 ] || [ "$X86_SAR" -lt 2 ] || [ "$X86_SHL" -lt 1 ]; then
  echo "FAIL: x86-64 shift codegen mismatch" >&2
  exit 1
fi
if [ "$ARM_SDIV" -ne 0 ] || [ "$ARM_ASR" -lt 2 ] || [ "$ARM_LSL" -lt 1 ]; then
  echo "FAIL: AArch64 shift codegen mismatch" >&2
  exit 1
fi
echo "  [PASS] x86-64 (sar/shl, 0 idiv) & AArch64 (asr/lsl, 0 sdiv) verified"

# -----------------------------------------------------------------------
# 3. Cross-Engine Edge-Case Correctness (AOT vs VM vs CNG)
# -----------------------------------------------------------------------
echo "--- [3/5] Verifying boundary, bignum, first-class & CWE-400 across AOT / VM / CNG ---"
cat > "$TMP_DIR/shift_edges.scm" <<'EOF'
(import (scheme base) (scheme write) (srfi 151))

(define (dyn-ash x k) (arithmetic-shift x k))
(define (dyn-bash x k) (bitwise-arithmetic-shift x k))
(define (dyn-xor a b) (bitwise-xor a b))

(define fx-max 2305843009213693951)
(define fx-min -2305843009213693952)

(define results
  (list
    ;; Constant shifts (arithmetic-shift & bitwise-arithmetic-shift)
    (arithmetic-shift 42 0)
    (bitwise-arithmetic-shift 42 0)
    (arithmetic-shift -1 -1)
    (arithmetic-shift -3 -1)
    (arithmetic-shift -4 -1)
    (bitwise-arithmetic-shift -3 -1)
    (arithmetic-shift -1 -61)
    (arithmetic-shift -1 -62)
    (arithmetic-shift -1 -1000)
    (arithmetic-shift fx-max -60)
    (arithmetic-shift fx-max -61)
    (arithmetic-shift fx-max -62)
    (arithmetic-shift fx-min -60)
    (arithmetic-shift fx-min -61)
    (arithmetic-shift fx-min -62)
    (arithmetic-shift 1 60)
    (arithmetic-shift 1 61)
    (arithmetic-shift -1 61)
    (arithmetic-shift -2 61)
    (bitwise-arithmetic-shift 1 61)
    (bitwise-arithmetic-shift -1 61)
    (arithmetic-shift 0 100)
    (arithmetic-shift 0 -1000)
    (arithmetic-shift (arithmetic-shift 1 100) -100)
    (arithmetic-shift (arithmetic-shift -1 100) -100)
    ;; Dynamic shifts
    (dyn-ash 42 0)
    (dyn-bash -3 -1)
    (dyn-ash -1 -62)
    (dyn-ash -1 -1000)
    (dyn-ash fx-max -61)
    (dyn-ash fx-min -61)
    (dyn-ash fx-min -1000)
    (dyn-ash fx-min fx-min)
    (dyn-ash 12345 fx-min)
    (dyn-ash 1 60)
    (dyn-ash 1 61)
    (dyn-ash -1 61)
    (dyn-ash -2 61)
    (dyn-bash 1 61)
    (dyn-bash -1 61)
    (dyn-ash 0 100)
    (dyn-ash (dyn-ash 37 90) -90)
    (dyn-ash (dyn-ash -37 90) -90)
    ;; First-class application
    (apply arithmetic-shift '(13 5))
    (apply bitwise-arithmetic-shift '(-5 -1))
    (apply bitwise-xor '(#x55aa #x0ff0))
    ;; XOR boundaries + bignum
    (dyn-xor fx-max fx-min)
    (dyn-xor #xdeadbeef #xcafebabe)
    (bitwise-xor (arithmetic-shift 1 80) 255)
    ;; CWE-400 shift cap
    (guard (ex (else 'cwe400-ok))
      (arithmetic-shift 1 1000000000))
    (guard (ex (else 'cwe400-ok))
      (dyn-ash 1 1000000000))))

(write results)
(newline)
EOF

./bin/proteus build "$TMP_DIR/shift_edges.scm" -o "$TMP_DIR/shift_edges_aot" >/dev/null
OUT_AOT="$("$TMP_DIR/shift_edges_aot")"
OUT_VM="$(./bin/proteus-vm "$TMP_DIR/shift_edges.scm")"
OUT_CNG="$(./bin/proteus-cng "$TMP_DIR/shift_edges.scm")"

if [ "$OUT_AOT" != "$OUT_VM" ] || [ "$OUT_AOT" != "$OUT_CNG" ]; then
  echo "FAIL: Cross-engine mismatch!" >&2
  echo "  AOT: $OUT_AOT" >&2
  echo "  VM : $OUT_VM" >&2
  echo "  CNG: $OUT_CNG" >&2
  exit 1
fi
if ! echo "$OUT_AOT" | grep -q "2305843009213693952 -2305843009213693952 -4611686018427387904" \
   || ! echo "$OUT_AOT" | grep -q "cwe400-ok cwe400-ok"; then
  echo "FAIL: Unexpected boundary/bignum/CWE-400 output: $OUT_AOT" >&2
  exit 1
fi
echo "  [PASS] AOT == VM == CNG (51 edge/bignum/first-class/CWE-400 cases identical)"

# -----------------------------------------------------------------------
# 4. NIST FIPS 180-4 SHA-256 Vectors & 64 KiB Pure-Scheme Throughput
# -----------------------------------------------------------------------
echo "--- [4/5] Verifying NIST FIPS 180-4 SHA-256 vectors & 64 KiB throughput ---"
cat > "$TMP_DIR/sha256_bench.scm" <<'EOF'
(import (scheme base) (scheme write) (srfi 151))

(define *k*
  (vector
   #x428a2f98 #x71374491 #xb5c0fbcf #xe9b5dba5
   #x3956c25b #x59f111f1 #x923f82a4 #xab1c5ed5
   #xd807aa98 #x12835b01 #x243185be #x550c7dc3
   #x72be5d74 #x80deb1fe #x9bdc06a7 #xc19bf174
   #xe49b69c1 #xefbe4786 #x0fc19dc6 #x240ca1cc
   #x2de92c6f #x4a7484aa #x5cb0a9dc #x76f988da
   #x983e5152 #xa831c66d #xb00327c8 #xbf597fc7
   #xc6e00bf3 #xd5a79147 #x06ca6351 #x14292967
   #x27b70a85 #x2e1b2138 #x4d2c6dfc #x53380d13
   #x650a7354 #x766a0abb #x81c2c92e #x92722c85
   #xa2bfe8a1 #xa81a664b #xc24b8b70 #xc76c51a3
   #xd192e819 #xd6990624 #xf40e3585 #x106aa070
   #x19a4c116 #x1e376c08 #x2748774c #x34b0bcb5
   #x391c0cb3 #x4ed8aa4a #x5b9cca4f #x682e6ff3
   #x748f82ee #x78a5636f #x84c87814 #x8cc70208
   #x90befffa #xa4506ceb #xbef9a3f7 #xc67178f2))

(define-syntax %u32 (syntax-rules () ((_ x) (bitwise-and x 4294967295))))
(define-syntax %rotr
  (syntax-rules ()
    ((_ x r m l)
     (bitwise-ior (arithmetic-shift x r)
                  (arithmetic-shift (bitwise-and x m) l)))))
(define-syntax %be!
  (syntax-rules ()
    ((_ bv off val)
     (let ((%uv (bitwise-and val 4294967295)))
       (bytevector-u8-set! bv off (bitwise-and (arithmetic-shift %uv -24) 255))
       (bytevector-u8-set! bv (+ off 1) (bitwise-and (arithmetic-shift %uv -16) 255))
       (bytevector-u8-set! bv (+ off 2) (bitwise-and (arithmetic-shift %uv -8) 255))
       (bytevector-u8-set! bv (+ off 3) (bitwise-and %uv 255))))))

(define (sha256-bv src-bv)
  (let* ((len (bytevector-length src-bv))
         (bit-len (arithmetic-shift len 3))
         (rem (bitwise-and (+ len 9) 63))
         (pad-len (if (= rem 0) 0 (- 64 rem)))
         (total-len (+ (+ len 9) pad-len))
         (buf (make-bytevector total-len 0))
         (w (make-vector 64 0))
         (kvec *k*))
    (let cp ((i 0))
      (if (< i len)
          (begin
            (bytevector-u8-set! buf i (bytevector-u8-ref src-bv i))
            (cp (+ i 1)))))
    (bytevector-u8-set! buf len #x80)
    (%be! buf (- total-len 8) (arithmetic-shift bit-len -32))
    (%be! buf (- total-len 4) (bitwise-and bit-len 4294967295))
    (let block-loop ((boff 0)
                     (g0 #x6a09e667) (g1 #xbb67ae85) (g2 #x3c6ef372) (g3 #xa54ff53a)
                     (g4 #x510e527f) (g5 #x9b05688c) (g6 #x1f83d9ab) (g7 #x5be0cd19))
      (if (= boff total-len)
          (let ((out (make-bytevector 32 0)))
            (%be! out 0 g0) (%be! out 4 g1) (%be! out 8 g2) (%be! out 12 g3)
            (%be! out 16 g4) (%be! out 20 g5) (%be! out 24 g6) (%be! out 28 g7)
            out)
          (begin
            (let winit ((i 0))
              (if (< i 16)
                  (let ((p (+ boff (arithmetic-shift i 2))))
                    (vector-set! w i
                      (bitwise-ior
                        (bitwise-ior (arithmetic-shift (bytevector-u8-ref buf p) 24)
                                     (arithmetic-shift (bytevector-u8-ref buf (+ p 1)) 16))
                        (bitwise-ior (arithmetic-shift (bytevector-u8-ref buf (+ p 2)) 8)
                                     (bytevector-u8-ref buf (+ p 3)))))
                    (winit (+ i 1)))))
            (let wext ((i 16))
              (if (< i 64)
                  (let* ((w15 (%u32 (vector-ref w (- i 15))))
                         (w2 (%u32 (vector-ref w (- i 2))))
                         (w16 (%u32 (vector-ref w (- i 16))))
                         (w7 (%u32 (vector-ref w (- i 7))))
                         (s0 (bitwise-xor (bitwise-xor (%rotr w15 -7 127 25) (%rotr w15 -18 262143 14))
                                          (arithmetic-shift w15 -3)))
                         (s1 (bitwise-xor (bitwise-xor (%rotr w2 -17 131071 15) (%rotr w2 -19 524287 13))
                                          (arithmetic-shift w2 -10)))
                         (v (%u32 (+ (+ w16 s0) (+ w7 s1)))))
                    (vector-set! w i v)
                    (wext (+ i 1)))))
            (let round ((i 0) (a g0) (b g1) (c g2) (d g3) (e g4) (f g5) (g g6) (h g7))
              (if (= i 64)
                  (block-loop (+ boff 64)
                              (%u32 (+ g0 a)) (%u32 (+ g1 b)) (%u32 (+ g2 c)) (%u32 (+ g3 d))
                              (%u32 (+ g4 e)) (%u32 (+ g5 f)) (%u32 (+ g6 g)) (%u32 (+ g7 h)))
                  (let* ((ki (%u32 (vector-ref kvec i)))
                         (wi (%u32 (vector-ref w i)))
                         (big-s1 (bitwise-xor (bitwise-xor (%rotr e -6 63 26) (%rotr e -11 2047 21))
                                              (%rotr e -25 33554431 7)))
                         (ch (bitwise-xor g (bitwise-and e (bitwise-xor f g))))
                         (t1 (%u32 (+ (+ (+ h big-s1) (+ ch ki)) wi)))
                         (big-s0 (bitwise-xor (bitwise-xor (%rotr a -2 3 30) (%rotr a -13 8191 19))
                                              (%rotr a -22 4194303 10)))
                         (maj (bitwise-ior (bitwise-and a b) (bitwise-and (bitwise-xor a b) c)))
                         (t2 (%u32 (+ big-s0 maj))))
                    (round (+ i 1) (%u32 (+ t1 t2)) a b c (%u32 (+ d t1)) e f g)))))))))

(define (nib n) (integer->char (if (< n 10) (+ 48 n) (+ 87 n))))
(define (bv->hex bv)
  (let* ((n (bytevector-length bv))
         (s (make-string (arithmetic-shift n 1))))
    (let loop ((i 0))
      (if (= i n)
          s
          (let ((b (bytevector-u8-ref bv i))
                (p (arithmetic-shift i 1)))
            (string-set! s p (nib (arithmetic-shift b -4)))
            (string-set! s (+ p 1) (nib (bitwise-and b 15)))
            (loop (+ i 1)))))))

(define (sha256-str s) (bv->hex (sha256-bv (string->utf8 s))))

(define v1 (sha256-str ""))
(define v2 (sha256-str "abc"))
(define v3 (sha256-str "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"))
(define v64k (bv->hex (sha256-bv (make-bytevector 65536 65))))

(if (not (string=? v1 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"))
    (error "NIST empty SHA-256 mismatch" v1))
(if (not (string=? v2 "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
    (error "NIST abc SHA-256 mismatch" v2))
(if (not (string=? v3 "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"))
    (error "NIST 2-block SHA-256 mismatch" v3))
(if (not (string=? v64k "156c38442089c1323d3e3ba549a6ac24341c47e8b6367bec4740c9b8c865826e"))
    (error "64 KiB SHA-256 mismatch" v64k))
(display "NIST-OK")
(newline)
EOF

./bin/proteus build "$TMP_DIR/sha256_bench.scm" -o "$TMP_DIR/sha256_bench" >/dev/null
SHA_OUT="$("$TMP_DIR/sha256_bench")"
if [ "$SHA_OUT" != "NIST-OK" ]; then
  echo "FAIL: SHA-256 vector check failed: $SHA_OUT" >&2
  exit 1
fi
echo "  [PASS] NIST FIPS 180-4 SHA-256 vectors + 64 KiB digest verified"

# -----------------------------------------------------------------------
# 5. proteus-vm .ubc Warm vs Cold Startup Regression Check
# -----------------------------------------------------------------------
echo "--- [5/5] Measuring proteus-vm .ubc warm vs cold startup (tcp+http) ---"
python3 - "$TMP_DIR" <<'PY'
import os, subprocess, sys, time, statistics

td = sys.argv[1]
cache_dir = os.path.join(td, "ubc_cache")
os.makedirs(cache_dir, exist_ok=True)
cmd = ["./bin/proteus-vm", "-e", "(import (proteus net tcp) (proteus net http)) (display 1)"]
env_cold = {**os.environ, "PROTEUS_NO_LIB_CACHE": "1"}
env_warm = {**os.environ, "PROTEUS_LIB_CACHE_DIR": cache_dir}
env_warm.pop("PROTEUS_NO_LIB_CACHE", None)

# Prime cache
r = subprocess.run(cmd, env=env_warm, check=True, capture_output=True)
assert r.stdout == b"1", f"unexpected output: {r.stdout!r}"

def measure(env, n=7):
    ts = []
    for _ in range(n):
        t0 = time.perf_counter()
        res = subprocess.run(cmd, env=env, check=True, capture_output=True)
        assert res.stdout == b"1"
        ts.append((time.perf_counter() - t0) * 1000.0)
    return statistics.median(ts), min(ts)

cold_med, cold_min = measure(env_cold)
warm_med, warm_min = measure(env_warm)
print(f"  tcp+http cold (--no-lib-cache): median={cold_med:.2f} ms (min={cold_min:.2f} ms)")
print(f"  tcp+http warm (.ubc hit)      : median={warm_med:.2f} ms (min={warm_min:.2f} ms)")
# Verify warm startup does NOT regress into cold inversion (generous CI jitter margin 1.10x)
if warm_med > cold_med * 1.10:
    print(f"FAIL: proteus-vm .ubc warm ({warm_med:.2f} ms) regressed vs cold ({cold_med:.2f} ms)", file=sys.stderr)
    sys.exit(1)
print("  [PASS] proteus-vm .ubc warm startup inversion eliminated")
PY

echo "=== [PASS] All Issue #1370 Bitwise Shift Inline & VM Warm Startup Tests PASSED! ==="
