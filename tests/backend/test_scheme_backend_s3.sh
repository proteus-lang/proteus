#!/usr/bin/env bash
# =======================================================================
# Scheme Backend Phase S3 Verification Suite (Issue #1287)
#   - High-level readable lifting (--target=scheme-high) with ZERO
#     *scm-mem* linear memory and ZERO regs/fregs vectors for pure scalar
#     C99 / Scheme / Guest DSL programs.
#   - Exact equivalence with Tier 1 (--target=scheme) across Proteus VM,
#     Proteus AOT ELF64, and unmodified Gauche R7RS (gosh -r7).
#   - Automatic fallback banner for ineligible C99 (struct/ptr/printf)
#     and Fail-Closed SCHEME-HIGH-001 under --scheme-high-strict.
#   - CWE-22 unsafe -o path rejection on both proteus-boot and proteus-cc.
# =======================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"

for bin in "$PROTEUS_AOT" "$PROTEUS_CC" "$PROTEUS_VM"; do
    if [ ! -x "$bin" ]; then
        echo "[FAIL] Missing required binary: $bin" >&2
        exit 1
    fi
done
if ! command -v gosh >/dev/null 2>&1; then
    echo "[FAIL] Missing required external R7RS runtime: gosh" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_scheme_s3_1287.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

check_eq() {
    local name="$1" got="$2" want="$3"
    if [ "$got" = "$want" ]; then
        echo "  [PASS] $name ($got)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name: got=[$got] want=[$want]" >&2
        FAIL=$((FAIL + 1))
    fi
}

check_no_linmem() {
    local name="$1" file="$2"
    if grep -qE '\*scm-mem\*|make-bytevector|\(vector-set!|\(set! ' "$file"; then
        echo "  [FAIL] $name: unexpectedly contains low-level linear-memory/mutation construct" >&2
        FAIL=$((FAIL + 1))
    else
        echo "  [PASS] $name (pure functional, zero *scm-mem*/set!)"
        PASS=$((PASS + 1))
    fi
}

run_capture() {
    local tmo="$1"; shift
    set +e
    local raw
    raw="$(timeout "$tmo" "$@" 2>"$TMP_DIR/_stderr.log"; printf '\n__RC__=%d' "$?")"
    set -e
    _RC="${raw##*$'\n__RC__='}"
    _OUT="${raw%$'\n__RC__='*}"
}

check_c99_high() {
    local name="$1" opt="$2"
    local src="$TMP_DIR/${name}_${opt}.c"
    local t1_scm="$TMP_DIR/${name}_${opt}_t1.scm"
    local hi_scm="$TMP_DIR/${name}_${opt}_hi.scm"
    local hi_bin="$TMP_DIR/${name}_${opt}_hi_bin"
    cat > "$src"

    "$PROTEUS_CC" "-${opt}" --target=scheme "$src" -o "$t1_scm"
    "$PROTEUS_CC" "-${opt}" --target=scheme-high --scheme-high-strict "$src" -o "$hi_scm"
    check_no_linmem "c99/${name}(-${opt}) high-level purity" "$hi_scm"

    run_capture 15s "$PROTEUS_VM" "$t1_scm"
    local want_rc="$_RC" want_out="$_OUT"

    run_capture 15s "$PROTEUS_VM" "$hi_scm"
    check_eq "c99/${name}(-${opt}) vm rc" "$_RC" "$want_rc"
    check_eq "c99/${name}(-${opt}) vm stdout" "$_OUT" "$want_out"

    "$PROTEUS_AOT" --target=elf "$hi_scm" -o "$hi_bin"
    run_capture 15s "$hi_bin"
    check_eq "c99/${name}(-${opt}) aot rc" "$_RC" "$want_rc"
    check_eq "c99/${name}(-${opt}) aot stdout" "$_OUT" "$want_out"

    run_capture 15s gosh -r7 "$hi_scm"
    check_eq "c99/${name}(-${opt}) gosh-r7 rc" "$_RC" "$want_rc"
    check_eq "c99/${name}(-${opt}) gosh-r7 stdout" "$_OUT" "$want_out"
}

check_scm_high() {
    local name="$1"
    local src="$TMP_DIR/${name}.scm"
    local t1_scm="$TMP_DIR/${name}_t1.scm"
    local hi_scm="$TMP_DIR/${name}_hi.scm"
    local hi_bin="$TMP_DIR/${name}_hi_bin"
    cat > "$src"

    "$PROTEUS_AOT" --target=scheme "$src" -o "$t1_scm"
    "$PROTEUS_AOT" --target=scheme-high --scheme-high-strict "$src" -o "$hi_scm"
    check_no_linmem "scm/${name} high-level purity" "$hi_scm"

    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$t1_scm"
    local want_out="$_OUT"

    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$hi_scm"
    check_eq "scm/${name} vm" "$_OUT" "$want_out"

    "$PROTEUS_AOT" --target=elf "$hi_scm" -o "$hi_bin"
    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$hi_bin"
    check_eq "scm/${name} aot" "$_OUT" "$want_out"

    run_capture 15s env PROTEUS_PRINT_RESULT=1 gosh -r7 "$hi_scm"
    check_eq "scm/${name} gosh-r7" "$_OUT" "$want_out"
}

echo "=== Scheme Backend Phase S3 E2E Tests (#1287) ==="

echo "--- Group 1: Pure Scalar C99 (-O0 / -O2) -> --target=scheme-high --scheme-high-strict ---"
for opt in O0 O2; do
    check_c99_high "fib10" "$opt" <<'EOF'
int fib(int n) {
    if (n <= 1) return n;
    return fib(n - 1) + fib(n - 2);
}
int main(void) { return fib(10); }
EOF

    check_c99_high "arith_bits" "$opt" <<'EOF'
int mix(int a, int b) {
    int x = (a * 7 - b * 3) + ((a & 15) | (b ^ 5));
    int y = (x << 1) ^ (x >> 2);
    return (y + 13) & 255;
}
int main(void) { return mix(19, 11); }
EOF

    check_c99_high "gcd_loop" "$opt" <<'EOF'
int gcd(int a, int b) {
    while (b != 0) {
        int t = a % b;
        a = b;
        b = t;
    }
    return a;
}
int main(void) { return gcd(252, 105); }
EOF
done

echo "--- Group 2: Pure Scalar Scheme & Guest DSL -> --target=scheme-high --scheme-high-strict ---"
check_scm_high "arith" <<'EOF'
(+ (* 6 7) (- 15 3))
EOF

check_scm_high "add2_direct" <<'EOF'
(define (add2 x y) (+ x y))
(add2 19 23)
EOF

check_scm_high "tail_sum" <<'EOF'
(let loop ((i 100) (acc 0))
  (if (= i 0) acc (loop (- i 1) (+ acc i))))
EOF

check_scm_high "dsl_discount_rules" <<'EOF'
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

echo "--- Group 3: Automatic Fallback & Strict SCHEME-HIGH-001 Fail-Closed ---"
cat > "$TMP_DIR/fb_printf.c" <<'EOF'
#include <stdio.h>
struct Pair { int a; int b; };
int main(void) {
    struct Pair p = { 17, 25 };
    printf("sum=%d\n", p.a + p.b);
    return p.a + p.b;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/fb_printf.c" -o "$TMP_DIR/fb_t1.scm"
"$PROTEUS_CC" --target=scheme-high "$TMP_DIR/fb_printf.c" -o "$TMP_DIR/fb_hi.scm"
if grep -q ";;; \[scheme-high\] Fallback to Tier 1" "$TMP_DIR/fb_hi.scm"; then
    echo "  [PASS] c99/fallback banner emitted"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] c99/fallback banner missing" >&2
    FAIL=$((FAIL + 1))
fi
run_capture 15s "$PROTEUS_VM" "$TMP_DIR/fb_t1.scm"
fb_rc="$_RC"; fb_out="$_OUT"
run_capture 15s "$PROTEUS_VM" "$TMP_DIR/fb_hi.scm"
check_eq "c99/fallback vm rc" "$_RC" "$fb_rc"
check_eq "c99/fallback vm stdout" "$_OUT" "$fb_out"
"$PROTEUS_AOT" --target=elf "$TMP_DIR/fb_hi.scm" -o "$TMP_DIR/fb_bin"
run_capture 15s "$TMP_DIR/fb_bin"
check_eq "c99/fallback aot rc" "$_RC" "$fb_rc"
check_eq "c99/fallback aot stdout" "$_OUT" "$fb_out"
run_capture 15s gosh -r7 "$TMP_DIR/fb_hi.scm"
check_eq "c99/fallback gosh-r7 rc" "$_RC" "$fb_rc"
check_eq "c99/fallback gosh-r7 stdout" "$_OUT" "$fb_out"

set +e
strict_err="$("$PROTEUS_CC" --target=scheme-high --scheme-high-strict "$TMP_DIR/fb_printf.c" -o "$TMP_DIR/fb_strict.scm" 2>&1)"
strict_rc=$?
set -e
if [ "$strict_rc" -ne 0 ] && printf '%s' "$strict_err" | grep -q "SCHEME-HIGH-001"; then
    echo "  [PASS] c99/strict rejected ineligible program (SCHEME-HIGH-001, rc=$strict_rc)"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] c99/strict expected rc!=0 + SCHEME-HIGH-001, got rc=$strict_rc err=$strict_err" >&2
    FAIL=$((FAIL + 1))
fi

echo "--- Group 4: CWE-22 Unsafe Output Path Rejection ---"
cat > "$TMP_DIR/cwe22.c" <<'EOF'
int main(void) { return 0; }
EOF
cat > "$TMP_DIR/cwe22.scm" <<'EOF'
42
EOF
set +e
"$PROTEUS_CC" --target=scheme-high "$TMP_DIR/cwe22.c" -o "$TMP_DIR/../escape_s3.scm" >/dev/null 2>&1
rc_c=$?
"$PROTEUS_AOT" --target=scheme-high "$TMP_DIR/cwe22.scm" -o "$TMP_DIR/../escape_s3.scm" >/dev/null 2>&1
rc_s=$?
set -e
if [ "$rc_c" -ne 0 ] && [ "$rc_s" -ne 0 ]; then
    echo "  [PASS] CWE-22 unsafe -o rejected on both proteus-cc and proteus-boot"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] CWE-22 unsafe -o not rejected (rc_c=$rc_c rc_s=$rc_s)" >&2
    FAIL=$((FAIL + 1))
fi

echo "--- Group 5: Pure R7RS Stdlib Tree-Shaking Parity (Issue #1420) ---"
cat > "$TMP_DIR/hof_1420.scm" <<'EOF'
(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(display "evens   = ") (display evens) (newline)
(display "squares = ") (display squares) (newline)
(display "sum     = ") (display total) (newline)
total
EOF
want_hof_1420=$'evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nsum     = 220\n220\n'
for tgt in scheme scheme-high; do
    hof_out="$TMP_DIR/hof_1420_${tgt}.scm"
    "$PROTEUS_AOT" --target="$tgt" --dce-output "$TMP_DIR/hof_1420.scm" -o "$hof_out"
    run_capture 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$hof_out"
    check_eq "hof-1420/${tgt} vm" "$_OUT" "$want_hof_1420"
    run_capture 15s env PROTEUS_PRINT_RESULT=1 gosh -r7 "$hof_out"
    check_eq "hof-1420/${tgt} gosh-r7" "$_OUT" "$want_hof_1420"
done

echo "======================================================================"
echo " Scheme Backend Phase S3 E2E Summary: $PASS passed, $FAIL failed"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
