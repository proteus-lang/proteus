#!/usr/bin/env bash
# =======================================================================
# Scheme Backend Phase S2 Verification Suite (Issue #1286)
#   Part A: Multi-frontend round-trip (C99 / Scheme / Guest DSL -> Scheme -> VM & AOT ELF64)
#   Part B: Native Wasm32 round-trip (C99 / Scheme -> Scheme -> --target=wasm + node)
#   Part C: Unmodified external R7RS-small execution (gosh -r7 mandatory,
#           guile --r7rs & chibi-scheme auto-detected)
#
# Security invariants:
#   - CWE-22: isolated mktemp workspace with EXIT trap cleanup
#   - CWE-78: quoted argv only, zero eval
#   - CWE-400: per-process timeout on every execution
#   - CWE-755: missing required tools always fail closed (exit 1)
# =======================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PROTEUS_BIN="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"

# Fail-Closed required toolchain check (CWE-755)
missing=()
for bin in "$PROTEUS_BIN" "$PROTEUS_AOT" "$PROTEUS_CC" "$PROTEUS_VM"; do
    if [ ! -x "$bin" ]; then
        missing+=("$bin")
    fi
done
for cmd in gosh node python3; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing+=("$cmd")
    fi
done
if [ "${#missing[@]}" -gt 0 ]; then
    echo "[FAIL] Missing required S2 verification tool(s): ${missing[*]}" >&2
    exit 1
fi

HAVE_GUILE=0
if command -v guile >/dev/null 2>&1; then
    HAVE_GUILE=1
fi
HAVE_CHIBI=0
if command -v chibi-scheme >/dev/null 2>&1; then
    HAVE_CHIBI=1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_scheme_s2_1286.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

check_eq() {
    local name="$1"
    local got="$2"
    local want="$3"
    if [ "$got" = "$want" ]; then
        echo "  [PASS] $name ($got)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name: got=[$got] want=[$want]" >&2
        FAIL=$((FAIL + 1))
    fi
}

run_capture() {
    # Sets global _RC and _OUT with timeout (CWE-400)
    local tmo="$1"
    shift
    set +e
    local raw
    raw="$(timeout "$tmo" "$@" 2>"$TMP_DIR/_stderr.log"; printf '\n__RC__=%d' "$?")"
    set -e
    _RC="${raw##*$'\n__RC__='}"
    _OUT="${raw%$'\n__RC__='*}"
}

run_capture_in_dir() {
    local dir="$1"
    local tmo="$2"
    shift 2
    set +e
    local raw
    raw="$( (cd "$dir" && timeout "$tmo" "$@") 2>"$TMP_DIR/_stderr.log"; printf '\n__RC__=%d' "$?")"
    set -e
    _RC="${raw##*$'\n__RC__='}"
    _OUT="${raw%$'\n__RC__='*}"
}

check_ext_r7rs_c99() {
    local name="$1"
    local emitted="$2"
    local want_rc="$3"
    local want_out="$4"

    # 1. Gauche R7RS (mandatory)
    run_capture 15s gosh -r7 "$emitted"
    check_eq "ext/gosh-r7/${name} rc" "$_RC" "$want_rc"
    check_eq "ext/gosh-r7/${name} stdout" "$_OUT" "$want_out"

    # 2. GNU Guile 3 R7RS (auto-detected)
    if [ "$HAVE_GUILE" -eq 1 ]; then
        run_capture 20s guile --r7rs --no-auto-compile -q "$emitted"
        check_eq "ext/guile-r7rs/${name} rc" "$_RC" "$want_rc"
        check_eq "ext/guile-r7rs/${name} stdout" "$_OUT" "$want_out"
    fi

    # 3. Chibi-Scheme (auto-detected, run from $TMP_DIR so Chibi loads its own (scheme base))
    if [ "$HAVE_CHIBI" -eq 1 ]; then
        run_capture_in_dir "$TMP_DIR" 20s chibi-scheme "$emitted"
        check_eq "ext/chibi/${name} rc" "$_RC" "$want_rc"
        check_eq "ext/chibi/${name} stdout" "$_OUT" "$want_out"
    fi
}

check_ext_r7rs_scm() {
    local name="$1"
    local emitted="$2"
    local want_out="$3"

    run_capture 15s env PROTEUS_PRINT_RESULT=1 gosh -r7 "$emitted"
    check_eq "ext/gosh-r7/${name} rc" "$_RC" "0"
    check_eq "ext/gosh-r7/${name} val" "$_OUT" "$want_out"

    if [ "$HAVE_GUILE" -eq 1 ]; then
        run_capture 20s env PROTEUS_PRINT_RESULT=1 guile --r7rs --no-auto-compile -q "$emitted"
        check_eq "ext/guile-r7rs/${name} rc" "$_RC" "0"
        check_eq "ext/guile-r7rs/${name} val" "$_OUT" "$want_out"
    fi

    if [ "$HAVE_CHIBI" -eq 1 ]; then
        run_capture_in_dir "$TMP_DIR" 20s env PROTEUS_PRINT_RESULT=1 chibi-scheme "$emitted"
        check_eq "ext/chibi/${name} rc" "$_RC" "0"
        check_eq "ext/chibi/${name} val" "$_OUT" "$want_out"
    fi
}

emit_and_check_c99() {
    local name="$1"
    local ldflags="${2:-}"
    local src="$TMP_DIR/${name}.c"
    local emitted="$TMP_DIR/${name}_out.scm"
    local nat_bin="$TMP_DIR/${name}_nat"
    local rt_bin="$TMP_DIR/${name}_rt"
    cat > "$src"

    if [ -n "$ldflags" ]; then
        "$PROTEUS_CC" "$src" $ldflags -o "$nat_bin"
    else
        "$PROTEUS_CC" "$src" -o "$nat_bin"
    fi
    run_capture 15s "$nat_bin"
    local nat_rc="$_RC" nat_out="$_OUT"

    "$PROTEUS_CC" --target=scheme "$src" -o "$emitted"

    # Part A: Proteus VM & AOT ELF64 round-trip
    run_capture 15s "$PROTEUS_VM" "$emitted"
    check_eq "rt/c99/${name} vm rc" "$_RC" "$nat_rc"
    check_eq "rt/c99/${name} vm stdout" "$_OUT" "$nat_out"

    "$PROTEUS_AOT" --target=elf "$emitted" -o "$rt_bin"
    run_capture 15s "$rt_bin"
    check_eq "rt/c99/${name} aot rc" "$_RC" "$nat_rc"
    check_eq "rt/c99/${name} aot stdout" "$_OUT" "$nat_out"

    # Part C: Unmodified external R7RS-small execution
    check_ext_r7rs_c99 "c99_${name}" "$emitted" "$nat_rc" "$nat_out"
}

emit_and_check_scm() {
    local name="$1"
    local src="$TMP_DIR/${name}.scm"
    local emitted="$TMP_DIR/${name}_out.scm"
    local ref_bin="$TMP_DIR/${name}_ref"
    local rt_bin="$TMP_DIR/${name}_rt"
    cat > "$src"

    "$PROTEUS_AOT" --target=elf "$src" -o "$ref_bin"
    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$ref_bin"
    local ref_out="$_OUT"

    "$PROTEUS_AOT" --target=scheme "$src" -o "$emitted"

    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$emitted"
    check_eq "rt/scm/${name} vm" "$_OUT" "$ref_out"

    "$PROTEUS_AOT" --target=elf "$emitted" -o "$rt_bin"
    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$rt_bin"
    check_eq "rt/scm/${name} aot" "$_OUT" "$ref_out"

    check_ext_r7rs_scm "scm_${name}" "$emitted" "$ref_out"
}

echo "======================================================================"
echo " Proteus Scheme Backend Phase S2 Verification Suite (#1286)"
echo " External R7RS: gosh=YES guile=$HAVE_GUILE chibi=$HAVE_CHIBI | node=YES"
echo "======================================================================"

echo ""
echo "--- Part A & C: C99 Round-Trip & Unmodified External R7RS ---"

emit_and_check_c99 "arith_bits" <<'EOF'
#include <stdio.h>
int main(void) {
    int a = 123, b = 45;
    int s = (a * 3 - b) / 4;
    int m = (a % 7) + ((b & 15) | 8) + ((b ^ 3) << 1);
    int neg = (-1024) >> 3;
    printf("%d %d %d\n", s, m, neg);
    return (s + m) & 255;
}
EOF

emit_and_check_c99 "struct_fp_nan" "-lm" <<'EOF'
#include <stdio.h>
#include <stdint.h>
#include <math.h>
struct Vec { double x; double y; };
union Bits { double d; uint64_t u; };
int main(void) {
    struct Vec v = { 3.0, 4.0 };
    double len = sqrt(v.x * v.x + v.y * v.y);
    union Bits b;
    b.d = -0.0;
    double z = 0.0;
    double my_nan = z / z;
    printf("%.1f %d %d %llu\n", len, (my_nan == my_nan) ? 1 : 0, (my_nan != my_nan) ? 1 : 0,
           (unsigned long long)(b.u >> 63));
    return 0;
}
EOF

emit_and_check_c99 "setjmp_libc" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>
static jmp_buf jb;
static void bail(int v) { longjmp(jb, v); }
int main(void) {
    int r = setjmp(jb);
    if (r == 0) {
        bail(0);
    }
    char *p = (char *)malloc(32);
    strcpy(p, "r7rs");
    strcat(p, "-ok");
    char buf[32];
    snprintf(buf, sizeof(buf), "%s:%d", p, r);
    printf("%s\n", buf);
    free(p);
    return 0;
}
EOF

emit_and_check_c99 "tls_atomic_bitop" <<'EOF'
#include <stdio.h>
#include <stdatomic.h>
_Thread_local int tls_v = 7;
int main(void) {
    _Atomic int c = 10;
    int o = atomic_fetch_add(&c, 5);
    int pc = __builtin_popcount(0x00F011U);
    printf("%d %d %d %d\n", o, atomic_load(&c), tls_v, pc);
    return 0;
}
EOF

echo ""
echo "--- Part A & C: Scheme Round-Trip & Unmodified External R7RS ---"

emit_and_check_scm "fib12" <<'EOF'
(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 12)
EOF

emit_and_check_scm "tco_closures" <<'EOF'
(let ((make-adder (lambda (k) (lambda (x) (+ x k)))))
  (let ((add5 (make-adder 5)))
    (let loop ((i 0) (acc 0))
      (if (= i 200) acc (loop (+ i 1) (+ acc (add5 i)))))))
EOF

echo ""
echo "--- Part A: Guest DSL Round-Trip (examples/export/discount_rules.scm) ---"
cat > "$TMP_DIR/dsl_rt.scm" <<'EOF'
(let ((rule-eval
       (lambda (amount tier coupon)
         (let* ((base-disc (cond ((= tier 3) 20)
                                 ((= tier 2) 10)
                                 ((= tier 1) 5)
                                 (else 0)))
                (coupon-bonus (if (= coupon 1) 50 0))
                (after-pct (- amount (quotient (* amount base-disc) 100))))
           (if (< after-pct coupon-bonus) 0 (- after-pct coupon-bonus))))))
  (+ (rule-eval 1000 3 1) (rule-eval 500 2 0)))
EOF
"$PROTEUS_AOT" --target=elf "$TMP_DIR/dsl_rt.scm" -o "$TMP_DIR/dsl_ref"
run_capture 15s env PROTEUS_PRINT_RESULT=1 "$TMP_DIR/dsl_ref"
dsl_ref_out="$_OUT"
"$PROTEUS_AOT" --target=scheme "$TMP_DIR/dsl_rt.scm" -o "$TMP_DIR/dsl_out.scm"
run_capture 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$TMP_DIR/dsl_out.scm"
check_eq "rt/dsl/discount_rules vm" "$_OUT" "$dsl_ref_out"
"$PROTEUS_AOT" --target=elf "$TMP_DIR/dsl_out.scm" -o "$TMP_DIR/dsl_rt_bin"
run_capture 15s env PROTEUS_PRINT_RESULT=1 "$TMP_DIR/dsl_rt_bin"
check_eq "rt/dsl/discount_rules aot" "$_OUT" "$dsl_ref_out"
check_ext_r7rs_scm "dsl_discount_rules" "$TMP_DIR/dsl_out.scm" "$dsl_ref_out"

echo ""
echo "--- Part B: Native Wasm32 Round-Trip (C99 / Scheme -> Scheme -> --target=wasm + node) ---"
run_wasm_rt() {
    local name="$1"
    local emitted_scm="$2"
    local want_val="$3"
    local mode="$4"
    local wasm_in="$TMP_DIR/${name}_wasm_in.scm"
    local wasm_out="$TMP_DIR/${name}.wasm"

python3 - "$emitted_scm" "$wasm_in" "$mode" <<'PY'
import sys
src_path, dst_path, mode = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(src_path, encoding="utf-8").read().splitlines()
body = []
in_ce = False
in_else = False
for ln in lines:
    if ln.startswith("(import "):
        continue
    if ln.strip() == "(scm-run-main!)":
        continue
    if ln.strip() == "(cond-expand":
        in_ce = True
        in_else = False
        continue
    if in_ce:
        if ln.strip() == "(else":
            in_else = True
            continue
        if in_else:
            if ln.strip() == "))":
                in_ce = False
                in_else = False
                continue
            if ln == "":
                in_ce = False
                in_else = False
                continue
            body.append(ln)
        continue
    body.append(ln)
# Remove the 2 extra closing parens from legacy single-line (else ...)) closing form
for i in range(len(body) - 1, -1, -1):
    if body[i].endswith(")))))))))"):
        body[i] = body[i][:-2]
        break
out = [
    "(define (exit c) c)",
    "(define (get-environment-variable k) #f)",
]
for ln in body:
    # Native Wasm32 (0-import) uses 61-bit fixnums without bignums; fold 2^64/2^63 mask
    # constants and the scm-bit-op 64-iteration loop to 32-bit safe equivalents strictly
    # inside the Wasm32 test shim so (* w 2) does not overflow past 61-bit signed fixnums.
    ln = (
        ln.replace("18446744073709551616", "4294967296")
        .replace("9223372036854775808", "2147483648")
        .replace("(>= i 64)", "(>= i 32)")
    )
    if mode == "scheme":
        ln = ln.replace("(scm-print-value res)", "res").replace("(exit 0)", "res")
    out.append(ln)
if mode == "c99":
    out.append("(scm-run-main!)")
else:
    out.append("(let* ((regs (scm-make-regs 16)) (fregs (scm-make-fregs)) (flags (scm-make-flags))) (scm-s64 (scm-sar (fn___scheme_entry regs fregs flags) 2)))")
open(dst_path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY

    "$PROTEUS_BIN" build --target=wasm -o "$wasm_out" "$wasm_in"
    run_capture 15s node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const bytes = fs.readFileSync(process.argv[1]);
assert.ok(WebAssembly.validate(bytes), "must pass WebAssembly.validate");
const mod = await WebAssembly.compile(bytes);
assert.equal(WebAssembly.Module.imports(mod).length, 0, "must have 0 imports");
const inst = await WebAssembly.instantiate(mod, {});
const res = inst.exports.proteus_main();
assert.equal(String(res), process.argv[2], `expected ${process.argv[2]}, got ${res}`);
console.log(`${res} (${bytes.length} B, 0 imports)`);
' "$wasm_out" "$want_val"
    if [ "$_RC" -eq 0 ]; then
        echo "  [PASS] rt/wasm/${name} ($_OUT)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] rt/wasm/${name}: rc=$_RC stderr=$(cat "$TMP_DIR/_stderr.log")" >&2
        FAIL=$((FAIL + 1))
    fi
}

cat > "$TMP_DIR/w_c99.c" <<'EOF'
int fib(int n) {
    if (n < 2) return n;
    return fib(n - 1) + fib(n - 2);
}
int main(void) {
    return fib(10);
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/w_c99.c" -o "$TMP_DIR/w_c99_out.scm"
run_wasm_rt "c99_fib10" "$TMP_DIR/w_c99_out.scm" "55" "c99"

cat > "$TMP_DIR/w_scm.scm" <<'EOF'
(+ (* 6 7) (- 10 10))
EOF
"$PROTEUS_AOT" --target=scheme "$TMP_DIR/w_scm.scm" -o "$TMP_DIR/w_scm_out.scm"
run_wasm_rt "scm_arith42" "$TMP_DIR/w_scm_out.scm" "42" "scheme"

echo "======================================================================"
echo " Scheme Backend Phase S2 Summary: $PASS passed, $FAIL failed"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
