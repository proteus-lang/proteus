#!/usr/bin/env bash
# ==============================================================================
# Polyglot Phase F1+F2 E2E Verification Suite (Issue #1291)
#   Group 1: (define-foreign ...) direct declarations (Native ELF64 + Wasm32)
#            bool, i8..u32, i64/u64 (bignum), f32, f64, cstr, bv-slice
#   Group 2: (import-c "vec_math.h" ...) & external .sld (PROTEUS_LIB_PATH)
#            enum, 16B SSE struct Vec2, 32B sret struct Vec4, slice sum
#            on BOTH Native ELF64 AND single-module Wasm32 (0 imports)
#   Group 3: Fail-Closed security negatives (CWE-22, FFI-RANGE-001,
#            FFI-TAG-001, FFI-CALLBACK-001, POLYGLOT-CB-001, POLYGLOT-DYN-001)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
EX_DIR="$PROTEUS_DIR/examples/polyglot"

TMP_DIR="$(mktemp -d /tmp/proteus_f12_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$label ($actual)"
    else
        fail "$label expected=[$expected] actual=[$actual]"
    fi
}

expect_fail_msg() {
    local label="$1" needle="$2"
    shift 2
    if "$@" >"$TMP_DIR/neg_out.log" 2>"$TMP_DIR/neg_err.log"; then
        fail "$label unexpectedly succeeded"
    elif grep -q "$needle" "$TMP_DIR/neg_err.log" || grep -q "$needle" "$TMP_DIR/neg_out.log"; then
        pass "$label rejected ($needle)"
    else
        fail "$label failed without expected '$needle': $(cat "$TMP_DIR/neg_err.log" "$TMP_DIR/neg_out.log")"
    fi
}

run_wasm() {
    local wasm_file="$1"
    node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
WebAssembly.instantiate(bytes, {}).then(({instance}) => {
  const mods = WebAssembly.Module.imports(new WebAssembly.Module(bytes));
  if (mods.length !== 0) {
    console.error("EXPECTED_0_IMPORTS_GOT_" + mods.length);
    process.exit(2);
  }
  const res = instance.exports.main ? instance.exports.main() : instance.exports._start();
  console.log(String(res));
}).catch(e => { console.error(e); process.exit(1); });
' "$wasm_file"
}

echo "======================================================================"
echo " Polyglot Phase F1+F2 E2E Suite (Issue #1291)"
echo "======================================================================"

echo "--- Group 1: (define-foreign ...) Direct FFI (Native ELF64) ---"
cat > "$TMP_DIR/g1_kern.c" <<'EOF'
#include <stdint.h>
#include <stdbool.h>
bool k_pos(int32_t x) { return x > 0; }
int32_t k_add32(int32_t a, int32_t b) { return a + b; }
uint64_t k_add64(uint64_t a, uint64_t b) { return a + b; }
double k_mul_f64(double a, double b) { return a * b; }
int32_t k_cstr_len(const char *s) { int32_t n = 0; if (!s) return -1; while (s[n]) n++; return n; }
int32_t k_bv_sum(const uint8_t *p, int32_t n) { int32_t i, s = 0; if (!p) return -1; for (i = 0; i < n; i++) s += p[i]; return s; }
EOF

cat > "$TMP_DIR/g1_app.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (k-pos (x i32)) -> bool (symbol "k_pos") (abi sysv-abi) (callback #f))
(define-foreign (k-add32 (a i32) (b i32)) -> i32 (symbol "k_add32") (abi sysv-abi) (callback #f))
(define-foreign (k-add64 (a u64) (b u64)) -> u64 (symbol "k_add64") (abi sysv-abi) (callback #f))
(define-foreign (k-mul-f64 (a f64) (b f64)) -> f64 (symbol "k_mul_f64") (abi sysv-abi) (callback #f))
(define-foreign (k-cstr-len (s cstr)) -> i32 (symbol "k_cstr_len") (abi sysv-abi) (callback #f))
(define-foreign (k-bv-sum (p bv-slice) (n i32)) -> i32 (symbol "k_bv_sum") (abi sysv-abi) (callback #f))

(define bv (bytevector 10 20 30 40))
(display (k-pos 5)) (display " ")
(display (k-pos -1)) (display " ")
(display (k-add32 19 23)) (display " ")
(display (k-add64 10000000000000000000 42)) (display " ")
(display (k-mul-f64 2.5 4.0)) (display " ")
(display (k-cstr-len "proteus")) (display " ")
(display (k-cstr-len #f)) (display " ")
(display (k-bv-sum bv 4))
(newline)
EOF

"$PROTEUS_CC" --target=elf -o "$TMP_DIR/g1_elf" "$TMP_DIR/g1_app.scm" "$TMP_DIR/g1_kern.c"
g1_out="$(timeout 30 "$TMP_DIR/g1_elf")"
check_eq "g1 define-foreign ELF64" "#t #f 42 10000000000000000042 10.0 7 -1 100" "$g1_out"

echo "--- Group 2: (import-c ...) & External .sld (Native ELF64 + Wasm32) ---"
cat > "$TMP_DIR/g2_app.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus example vec_math))
(define a (make-Vec2 3.0 4.0))
(define b (make-Vec2 1.0 2.0))
(define c (vm_vec2_add a b))
(define v4 (vm_vec4_make 10 20 30 40))
(define buf (bytevector 1 2 3 4 5))
(display VEC_MODE_ADD) (display " ")
(display (vm_add_i32 20 22)) (display " ")
(display (vm_add_u64 10000000000000000000 7)) (display " ")
(display (vm_dot2 a b)) (display " ")
(display (Vec2-x c)) (display ",") (display (Vec2-y c)) (display " ")
(display (vm_vec4_sum v4)) (display " ")
(display (vm_sum_bytes buf 5)) (display " ")
(display (vm_str_len "hello"))
(newline)
EOF

PROTEUS_LIB_PATH="$EX_DIR" "$PROTEUS_CC" --target=elf -o "$TMP_DIR/g2_elf" "$TMP_DIR/g2_app.scm"
g2_out="$(timeout 30 "$TMP_DIR/g2_elf")"
check_eq "g2 import-c external .sld ELF64" "1 42 10000000000000000007 11.0 4.0,6.0 100 15 5" "$g2_out"

# Wasm32 single-module unified LIR LTO (0 imports)
cat > "$TMP_DIR/g2_wasm.scm" <<'EOF'
(define-foreign (w-add (a i32) (b i32)) -> i32 (symbol "vm_add_i32") (abi sysv-abi) (callback #f))
(define-foreign (w-sum (p bv-slice) (n i32)) -> i32 (symbol "vm_sum_bytes") (abi sysv-abi) (callback #f))
(let ((b (make-bytevector 4 10)))
  (+ (w-add 20 22) (w-sum b 4)))
EOF
if command -v node >/dev/null 2>&1; then
    "$PROTEUS_CC" --target=wasm -o "$TMP_DIR/g2_mod.wasm" "$TMP_DIR/g2_wasm.scm" "$EX_DIR/proteus/example/vec_math.c"
    w_out="$(timeout 30 bash -c "node -e 'const fs=require(\"fs\");const b=fs.readFileSync(process.argv[1]);const m=new WebAssembly.Module(b);const imps=WebAssembly.Module.imports(m);if(imps.length!==0){console.error(\"IMPS=\"+imps.length);process.exit(2);}WebAssembly.instantiate(m,{}).then(i=>{const fn=i.exports.proteus_main||i.exports.main||i.exports._start;console.log(String(fn()));});' '$TMP_DIR/g2_mod.wasm'")"
    check_eq "g2 unified LIR Wasm32 (0 imports)" "82" "$w_out"
fi

echo "--- Group 3: Fail-Closed Security Negatives ---"
# Runtime CWE-190 FFI-RANGE-001
cat > "$TMP_DIR/neg_range.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (k-u8 (x u8)) -> u8 (symbol "k_u8") (abi sysv-abi) (callback #f))
(define caught-hi (guard (ex (else #t)) (k-u8 300) #f))
(define caught-neg (guard (ex (else #t)) (k-u8 -1) #f))
(display caught-hi) (display " ") (display caught-neg) (newline)
EOF
echo '#include <stdint.h>
uint8_t k_u8(uint8_t x) { return x; }' > "$TMP_DIR/neg_range.c"
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_range_elf" "$TMP_DIR/neg_range.scm" "$TMP_DIR/neg_range.c"
check_eq "runtime FFI-RANGE-001 (CWE-190)" "#t #t" "$(timeout 30 "$TMP_DIR/neg_range_elf")"

# Runtime CWE-704 FFI-TAG-001
cat > "$TMP_DIR/neg_tag.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (k-ptr (p (ptr TagA))) -> i32 (symbol "k_ptr") (abi sysv-abi) (callback #f))
(define bad (vector '%foreign-ptr 'TagB (make-bytevector 8 0)))
(display (guard (ex (else #t)) (k-ptr bad) #f)) (newline)
EOF
echo '#include <stdint.h>
int32_t k_ptr(void *p) { return p ? 1 : 0; }' > "$TMP_DIR/neg_tag.c"
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_tag_elf" "$TMP_DIR/neg_tag.scm" "$TMP_DIR/neg_tag.c"
check_eq "runtime FFI-TAG-001 (CWE-704)" "#t" "$(timeout 30 "$TMP_DIR/neg_tag_elf")"

# Issue #1305: (ptr <Tag>) bytevector marshaling allowed under (callback #f), rejected under (callback #t)
cat > "$TMP_DIR/ptr_bv.c" <<'EOF'
#include <stdint.h>
struct OutBox { int32_t a; int32_t b; };
int32_t k_fill_outbox(struct OutBox *p) {
    if (!p) return -1;
    p->a = 123;
    p->b = 456;
    return 7;
}
EOF
cat > "$TMP_DIR/ptr_bv.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (fill-box (p (ptr OutBox))) -> i32 (symbol "k_fill_outbox") (abi sysv-abi) (callback #f))
(define-foreign (fill-box-cb (p (ptr OutBox))) -> i32 (symbol "k_fill_outbox") (abi sysv-abi) (callback #t))
(define bv (make-bytevector 8 0))
(define rc (fill-box bv))
(define a (+ (bytevector-u8-ref bv 0) (* (bytevector-u8-ref bv 1) 256)))
(define b (+ (bytevector-u8-ref bv 4) (* (bytevector-u8-ref bv 5) 256)))
(define null-rc (fill-box #f))
(define cb-rej (guard (ex (else #t)) (fill-box-cb bv) #f))
(define wrong-tag (guard (ex (else #t)) (fill-box (vector '%foreign-ptr 'WrongTag (make-bytevector 8 0))) #f))
(display rc) (display " ") (display a) (display " ") (display b) (display " ")
(display null-rc) (display " ") (display cb-rej) (display " ") (display wrong-tag) (newline)
EOF
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/ptr_bv_elf" "$TMP_DIR/ptr_bv.scm" "$TMP_DIR/ptr_bv.c"
check_eq "ptr<Tag> bv under callback=#f + CWE-416 callback=#t reject" "7 123 456 -1 #t #t" "$(timeout 30 "$TMP_DIR/ptr_bv_elf")"

# Compile-time CWE-22
cat > "$TMP_DIR/neg_cwe22.scm" <<'EOF'
(import-c "../../etc/passwd")
EOF
expect_fail_msg "CWE-22 import-c header traversal" "CWE-22" \
    "$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg22" "$TMP_DIR/neg_cwe22.scm"

# Compile-time CWE-416 FFI-CALLBACK-001
cat > "$TMP_DIR/neg_cb.scm" <<'EOF'
(define-foreign (k-cb (p bv-slice)) -> i32 (symbol "k_cb") (callback #t))
EOF
expect_fail_msg "CWE-416 FFI-CALLBACK-001" "FFI-CALLBACK-001" \
    "$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_cb" "$TMP_DIR/neg_cb.scm"

# Compile-time Zero-libc POLYGLOT-DYN-001
cat > "$TMP_DIR/neg_dyn.scm" <<'EOF'
(define-foreign (k-dyn (x i32)) -> i32 (symbol "k_dyn") (library "libm.so.6"))
EOF
expect_fail_msg "Zero-libc POLYGLOT-DYN-001" "POLYGLOT-DYN-001" \
    "$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_dyn" "$TMP_DIR/neg_dyn.scm"

echo "--- Group 4: IEEE-754 Bit-Exact f64/f32 FFI Round-Trip (Issue #1304) ---"
cat > "$TMP_DIR/g4_ieee.c" <<'EOF'
#include <stdint.h>
double g4_id_f64(double x) { return x; }
float g4_id_f32(float x) { return x; }
uint64_t g4_f64_bits(double x) { union { double d; uint64_t u; } v; v.d = x; return v.u; }
double g4_bits_f64(uint64_t u) { union { double d; uint64_t u; } v; v.u = u; return v.d; }
uint32_t g4_f32_bits(float x) { union { float f; uint32_t u; } v; v.f = x; return v.u; }
float g4_bits_f32(uint32_t u) { union { float f; uint32_t u; } v; v.u = u; return v.f; }
struct G4Pair { double d; float f; uint32_t pad; };
struct G4Pair g4_echo_pair(struct G4Pair p) { return p; }
EOF

cat > "$TMP_DIR/g4_ieee.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (id-f64 (x f64)) -> f64 (symbol "g4_id_f64") (abi sysv-abi) (callback #f))
(define-foreign (id-f32 (x f32)) -> f32 (symbol "g4_id_f32") (abi sysv-abi) (callback #f))
(define-foreign (f64-bits-c (x f64)) -> u64 (symbol "g4_f64_bits") (abi sysv-abi) (callback #f))
(define-foreign (bits-f64-c (u u64)) -> f64 (symbol "g4_bits_f64") (abi sysv-abi) (callback #f))
(define-foreign (f32-bits-c (x f32)) -> u32 (symbol "g4_f32_bits") (abi sysv-abi) (callback #f))
(define-foreign (bits-f32-c (u u32)) -> f32 (symbol "g4_bits_f32") (abi sysv-abi) (callback #f))
(define-foreign (echo-pair (p (struct 16 SSE SSE))) -> (struct 16 SSE SSE)
  (symbol "g4_echo_pair") (abi sysv-abi) (callback #f))

(define fail-count 0)
(define (chk name exp act)
  (if (not (equal? exp act))
      (begin
        (set! fail-count (+ fail-count 1))
        (display "FAIL:") (display name)
        (display " exp=") (write exp)
        (display " act=") (write act) (newline))))

(define f64-cases
  (list
    #x400921fb54442d18 ; 3.141592653589793
    #x3ff72f169eb99b3a ; 1.4489974452386991
    #x3d719799812dea11 ; 1e-12
    #x01a56e1fc2f8f359 ; 1e-300
    #x0010000000000000 ; DBL_MIN
    #x0000000000000001 ; DBL_TRUE_MIN (subnormal)
    #x4415af1d78b58c40 ; 1e20
    #x7e37e43c8800759c ; 1e300
    #x7fe1ccf385ebc8a0 ; 1e308
    #x7fefffffffffffff ; DBL_MAX
    #x8000000000000000 ; -0.0
    #x0000000000000000 ; +0.0
    #x7ff0000000000000 ; +inf.0
    #xfff0000000000000 ; -inf.0
    #x7ff8000000000000 ; +nan.0
    #x7ff8000000001234 ; quiet NaN payload
  ))

(for-each
  (lambda (u)
    (let ((fl (f64-bits->flonum u)))
      (chk "f64-c-roundtrip" u (f64-bits-c (id-f64 fl)))
      (chk "f64-from-c-bits" u (flonum->f64-bits (bits-f64-c u)))))
  f64-cases)

;; Decimal literal -> C raw bits
(chk "f64-lit-pi" #x400921fb54442d18 (f64-bits-c (string->number "3.141592653589793")))
(chk "f64-lit-1e-12" #x3d719799812dea11 (f64-bits-c (string->number "1e-12")))
(chk "f64-lit-neg0" #x8000000000000000 (f64-bits-c (string->number "-0.0")))
(chk "f64-lit-sub" 1 (f64-bits-c (string->number "4.9406564584124654e-324")))
(chk "f64-lit-max" #x7fefffffffffffff (f64-bits-c (string->number "1.7976931348623157e+308")))

(define f32-cases
  (list
    #x40490fdb ; ~pi
    #x00000001 ; FLT_TRUE_MIN (subnormal)
    #x80000000 ; -0.0f
    #x00000000 ; +0.0f
    #x7f800000 ; +inf
    #xff800000 ; -inf
    #x7fc01234 ; quiet NaN payload
  ))

(for-each
  (lambda (u)
    (let ((fl (bits-f32-c u)))
      (chk "f32-c-roundtrip" u (f32-bits-c (id-f32 fl)))))
  f32-cases)

;; Struct f64 + f32 field roundtrip via bytevector
(let ((in-bv (make-bytevector 16 0)))
  (f64-bv-set-flonum! in-bv 0 (f64-bits->flonum #x7ff8000000001234))
  (f32-bv-set-flonum! in-bv 8 (bits-f32-c #x7fc01234))
  (let ((out-bv (echo-pair in-bv)))
    (chk "struct-f64-qnan" #x7ff8000000001234 (flonum->f64-bits (f64-bv-ref-flonum out-bv 0)))
    (chk "struct-f32-qnan" #x7fc01234 (f32-bits-c (f32-bv-ref-flonum out-bv 8)))))

(let ((in-bv (make-bytevector 16 0)))
  (f64-bv-set-flonum! in-bv 0 (f64-bits->flonum #x0000000000000001))
  (f32-bv-set-flonum! in-bv 8 (bits-f32-c #x00000001))
  (let ((out-bv (echo-pair in-bv)))
    (chk "struct-f64-sub" 1 (flonum->f64-bits (f64-bv-ref-flonum out-bv 0)))
    (chk "struct-f32-sub" 1 (f32-bits-c (f32-bv-ref-flonum out-bv 8)))))

;; Negative security checks: CWE-704 / CWE-190 / CWE-374 / CWE-400
(chk "cwe704-str-to-f64" #t (guard (ex (else #t)) (id-f64 "3.14") #f))
(chk "cwe704-comp-to-f32" #t (guard (ex (else #t)) (id-f32 (make-rectangular 1 2)) #f))
(chk "cwe190-bits-neg" #t (guard (ex (else #t)) (f64-bits->flonum -1) #f))
(chk "cwe190-bits-over" #t (guard (ex (else #t)) (f64-bits->flonum 18446744073709551616) #f))
(let* ((bv (flonum->f64-bv (f64-bits->flonum #x400921fb54442d18)))
       (fl2 (f64-bv->flonum bv)))
  (bytevector-u8-set! bv 0 0)
  (chk "cwe374-def-copy" #x400921fb54442d18 (flonum->f64-bits fl2)))
(chk "cwe400-huge-exp" +inf.0 (string->number "1e99999999"))
(chk "cwe400-tiny-exp" 0 (flonum->f64-bits (string->number "1e-99999999")))

(if (= fail-count 0)
    (begin (display "IEEE754_FFI_OK") (newline))
    (begin (display "IEEE754_FFI_FAIL=") (display fail-count) (newline) (exit 1)))
EOF

"$PROTEUS_CC" --target=elf -o "$TMP_DIR/g4_elf" "$TMP_DIR/g4_ieee.scm" "$TMP_DIR/g4_ieee.c"
check_eq "g4 IEEE-754 bit-exact f64/f32 FFI round-trip" "IEEE754_FFI_OK" "$(timeout 30 "$TMP_DIR/g4_elf")"

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
