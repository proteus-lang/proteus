#!/usr/bin/env bash
# ==============================================================================
# Unified --verify-ir=off|fast|full CLI & Fail-Closed Regression Suite (ID: 1293)
#   Group 1: Scheme compilation parity (off / fast / space-fast / full) across
#            bin/proteus, bin/proteus-boot, and bin/proteus-cc
#   Group 2: C99 compilation parity (off / fast / space-fast / full) on proteus-cc
#   Group 3: Semantic non-interference (--verify-ir=fast matches --verify-ir=off)
#   Group 4: CWE-20 Fail-Closed negatives (bogus / empty / missing arg)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="${PROTEUS_BIN:-$PROTEUS_DIR/bin/proteus}"
PROTEUS_BOOT="${PROTEUS_BOOT:-$PROTEUS_DIR/bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"

TMP_DIR="$(mktemp -d /tmp/proteus_verify_ir.XXXXXX)"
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

echo "======================================================================"
echo " Unified --verify-ir=off|fast|full CLI Suite (Issue #1293)"
echo "======================================================================"

cat > "$TMP_DIR/fib.scm" <<'EOF'
(import (scheme base) (scheme write))
(define (fib n)
  (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(display (fib 10))
(newline)
EOF

cat > "$TMP_DIR/c99_app.c" <<'EOF'
int leaf_add(int a, int b) {
    return (a * 3) + (b - 1);
}
int main(void) {
    int s = 0;
    for (int i = 0; i < 6; i++) {
        s += leaf_add(i, i + 2);
    }
    return s & 127;
}
EOF

echo "--- Group 1: Scheme --verify-ir Parity (proteus / proteus-boot / proteus-cc) ---"
for mode in "off" "fast" "full"; do
    "$PROTEUS_BIN" --target=elf --verify-ir="$mode" -o "$TMP_DIR/prot_$mode" "$TMP_DIR/fib.scm"
    check_eq "bin/proteus --verify-ir=$mode fib(10)" "55" "$(timeout 30 "$TMP_DIR/prot_$mode")"

    "$PROTEUS_BOOT" --target=elf --verify-ir="$mode" -o "$TMP_DIR/boot_$mode" "$TMP_DIR/fib.scm"
    check_eq "bin/proteus-boot --verify-ir=$mode fib(10)" "55" "$(timeout 30 "$TMP_DIR/boot_$mode")"

    "$PROTEUS_CC" --target=elf --verify-ir="$mode" -o "$TMP_DIR/cc_scm_$mode" "$TMP_DIR/fib.scm"
    check_eq "bin/proteus-cc (Scheme) --verify-ir=$mode fib(10)" "55" "$(timeout 30 "$TMP_DIR/cc_scm_$mode")"
done
"$PROTEUS_BIN" --target=elf --verify-ir fast -o "$TMP_DIR/prot_sp_fast" "$TMP_DIR/fib.scm"
check_eq "bin/proteus --verify-ir fast fib(10)" "55" "$(timeout 30 "$TMP_DIR/prot_sp_fast")"
"$PROTEUS_BOOT" --target=elf --verify-ir fast -o "$TMP_DIR/boot_sp_fast" "$TMP_DIR/fib.scm"
check_eq "bin/proteus-boot --verify-ir fast fib(10)" "55" "$(timeout 30 "$TMP_DIR/boot_sp_fast")"

echo "--- Group 2: C99 --verify-ir Parity (proteus-cc) ---"
# Expected: sum_{i=0..5} (3*i + (i+1)) = sum(4*i+1) = 1+5+9+13+17+21 = 66
for mode in "off" "fast" "full"; do
    "$PROTEUS_CC" --target=elf -O2 --verify-ir="$mode" -o "$TMP_DIR/cc_c_$mode" "$TMP_DIR/c99_app.c"
    set +e
    timeout 30 "$TMP_DIR/cc_c_$mode"
    rc=$?
    set -e
    check_eq "bin/proteus-cc (C99 -O2) --verify-ir=$mode exit" "66" "$rc"
done
"$PROTEUS_CC" --target=elf -O2 --verify-ir fast -o "$TMP_DIR/cc_c_sp_fast" "$TMP_DIR/c99_app.c"
set +e
timeout 30 "$TMP_DIR/cc_c_sp_fast"
rc=$?
set -e
check_eq "bin/proteus-cc (C99 -O2) --verify-ir fast exit" "66" "$rc"

echo "--- Group 3: Semantic Non-Interference (off vs fast asm) ---"
cat > "$TMP_DIR/fib_pure.scm" <<'EOF'
(define (fib n)
  (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$PROTEUS_BOOT" --target=x86-64 --verify-ir=off -o "$TMP_DIR/fib_off.s" "$TMP_DIR/fib_pure.scm"
"$PROTEUS_BOOT" --target=x86-64 --verify-ir=fast -o "$TMP_DIR/fib_fast.s" "$TMP_DIR/fib_pure.scm"
if diff -u "$TMP_DIR/fib_off.s" "$TMP_DIR/fib_fast.s" >/dev/null; then
    pass "x86-64 asm identical between --verify-ir=off and --verify-ir=fast (proteus-boot)"
else
    fail "x86-64 asm differs between --verify-ir=off and --verify-ir=fast (proteus-boot)"
fi

echo "--- Group 4: CWE-20 Fail-Closed Negatives ---"
expect_fail_msg "bin/proteus --verify-ir=bogus" "DRV-VERIFY-001" \
    "$PROTEUS_BIN" --target=elf --verify-ir=bogus -o "$TMP_DIR/neg1" "$TMP_DIR/fib.scm"
expect_fail_msg "bin/proteus --verify-ir=" "DRV-VERIFY-001" \
    "$PROTEUS_BIN" --target=elf --verify-ir= -o "$TMP_DIR/neg2" "$TMP_DIR/fib.scm"
expect_fail_msg "bin/proteus --verify-ir (missing)" "DRV-VERIFY-001" \
    "$PROTEUS_BIN" --target=elf --verify-ir

expect_fail_msg "bin/proteus-boot --verify-ir=bogus" "DRV-VERIFY-001" \
    "$PROTEUS_BOOT" --target=elf --verify-ir=bogus -o "$TMP_DIR/neg3" "$TMP_DIR/fib.scm"
expect_fail_msg "bin/proteus-boot --verify-ir=" "DRV-VERIFY-001" \
    "$PROTEUS_BOOT" --target=elf --verify-ir= -o "$TMP_DIR/neg4" "$TMP_DIR/fib.scm"
expect_fail_msg "bin/proteus-boot --verify-ir (missing)" "DRV-VERIFY-001" \
    "$PROTEUS_BOOT" --target=elf --verify-ir

expect_fail_msg "bin/proteus-cc --verify-ir=bogus" "C99-DRV-002" \
    "$PROTEUS_CC" --target=elf --verify-ir=bogus -o "$TMP_DIR/neg5" "$TMP_DIR/c99_app.c"
expect_fail_msg "bin/proteus-cc --verify-ir=" "C99-DRV-002" \
    "$PROTEUS_CC" --target=elf --verify-ir= -o "$TMP_DIR/neg6" "$TMP_DIR/c99_app.c"
expect_fail_msg "bin/proteus-cc --verify-ir (missing)" "C99-DRV-002" \
    "$PROTEUS_CC" --target=elf --verify-ir

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
