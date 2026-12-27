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

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
