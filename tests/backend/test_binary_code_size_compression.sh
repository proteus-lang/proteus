#!/bin/bash
set -euo pipefail

# =======================================================================
# Test Suite: Native Binary Code-Size Compression & --strip CLI (Issue #1378)
#   1. Dead proteus_gc_stress_mode check removed from non-stress GC alloc fast path
#   2. Shared proteus_alloc_slow_trampoline_chk24 used for 24B %alloc slow paths
#   3. Compact 3-instruction pair tag check (lea ecx, [rax - 1]; test cl, 7; jne)
#   4. Cold init loops (.vec_init_loop_ / .strlen_loop_) omit .p2align 4
#   5. --strip vs --keep-symtab and --strip vs -g Fail-Closed mutual exclusion
#   6. Default / --strip ELF strips .symtab while --keep-symtab preserves it
#   7. E2E correctness across hybrid GC, stress GC, pair guard error, and bignum overflow
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="${PROTEUS_BIN:-$ROOT_DIR/bin/proteus}"
PROTEUS_BOOT="${PROTEUS_BOOT:-$ROOT_DIR/bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-$ROOT_DIR/bin/proteus-cc}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_size_1378.XXXXXX")"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

TESTS_RUN=0
TESTS_PASSED=0

assert_eq() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ "$expected" = "$actual" ]; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected '$expected', got '$actual'" >&2
        exit 1
    fi
}

assert_contains() {
    local label="$1"
    local needle="$2"
    local haystack="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if grep -qF -- "$needle" <<< "$haystack"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected to contain '$needle'" >&2
        exit 1
    fi
}

assert_not_contains() {
    local label="$1"
    local needle="$2"
    local haystack="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if ! grep -qF -- "$needle" <<< "$haystack"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected NOT to contain '$needle'" >&2
        exit 1
    fi
}

assert_fail() {
    local label="$1"
    shift
    TESTS_RUN=$((TESTS_RUN + 1))
    set +e
    "$@" >"$TMP_DIR/fail.out" 2>"$TMP_DIR/fail.err"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        echo "  [FAIL] $label: expected non-zero exit, got 0" >&2
        exit 1
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  [PASS] $label (exit=$rc)"
}

assert_fail_msg() {
    local label="$1"
    local needle="$2"
    shift 2
    TESTS_RUN=$((TESTS_RUN + 1))
    set +e
    "$@" >"$TMP_DIR/fail.out" 2>"$TMP_DIR/fail.err"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        echo "  [FAIL] $label: expected non-zero exit, got 0" >&2
        exit 1
    fi
    if ! grep -qF -- "$needle" "$TMP_DIR/fail.err"; then
        echo "  [FAIL] $label: stderr missing '$needle': $(cat "$TMP_DIR/fail.err")" >&2
        exit 1
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  [PASS] $label (exit=$rc)"
}

echo "=== Group 1: Generated x86-64 Code-Size Invariants ==="
{
    echo "(!gc hybrid)"
    cat "$ROOT_DIR/lib/core/stdlib_macros.scm"
    cat << 'EOF'
(define (build-list n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons i acc))
        acc)))
(define (sum-pairs xs)
  (let loop ((cur xs) (s 0))
    (if (null? cur)
        s
        (loop (cdr cur) (+ s (car cur))))))
(define (make-vec-sum n)
  (let ((v (make-vector n 7)))
    (let loop ((i 0) (s 0))
      (if (< i n)
          (loop (+ i 1) (+ s (vector-ref v i)))
          s))))
(display (list (sum-pairs (build-list 500)) (make-vec-sum 20)))
(newline)
EOF
} > "$TMP_DIR/sample_gc.scm"

"$PROTEUS_BOOT" -S "$TMP_DIR/sample_gc.scm" -o "$TMP_DIR/sample_gc.s"
ASM_TEXT="$(cat "$TMP_DIR/sample_gc.s")"

assert_not_contains "zero proteus_gc_stress_mode checks on hybrid GC alloc path" \
    "cmp byte ptr [rip + proteus_gc_stress_mode], 0" "$ASM_TEXT"
assert_contains "uses shared proteus_alloc_slow_trampoline_chk24" \
    "call proteus_alloc_slow_trampoline_chk24" "$ASM_TEXT"
assert_contains "uses compact lea ecx, [rax - 1] pair tag check" \
    "lea ecx, [rax - 1]" "$ASM_TEXT"
assert_contains "uses compact test cl, 7 pair tag check" \
    "test cl, 7" "$ASM_TEXT"
assert_not_contains "removed old mov ecx, eax / and ecx, 7 / cmp ecx, 1 pair check" \
    "and ecx, 7" "$ASM_TEXT"

VEC_ALIGN_CNT="$(grep -B1 '^\.vec_init_loop_' "$TMP_DIR/sample_gc.s" | grep -c '\.p2align 4' || true)"
STR_ALIGN_CNT="$(grep -B1 '^\.strlen_loop_' "$TMP_DIR/sample_gc.s" | grep -c '\.p2align 4' || true)"
assert_eq "cold .vec_init_loop_ omits .p2align 4" "0" "$VEC_ALIGN_CNT"
assert_eq "cold .strlen_loop_ omits .p2align 4" "0" "$STR_ALIGN_CNT"

echo "=== Group 2: --strip / --keep-symtab / -g Mutual Exclusion (CWE-20) ==="
cat > "$TMP_DIR/hello.scm" << 'EOF'
(define (compute-answer x) (+ (* x 6) 6))
(port-display (compute-answer 6) *stdout-port*)
(port-newline *stdout-port*)
EOF

assert_fail_msg "proteus --strip --keep-symtab rejected" "mutually exclusive" \
    "$PROTEUS_BOOT" --target-elf --strip --keep-symtab -o "$TMP_DIR/bad1" "$TMP_DIR/hello.scm"
assert_fail_msg "proteus --keep-symtab --strip rejected" "mutually exclusive" \
    "$PROTEUS_BOOT" --target-elf --keep-symtab --strip -o "$TMP_DIR/bad2" "$TMP_DIR/hello.scm"
assert_fail_msg "proteus --strip -g rejected" "mutually exclusive" \
    "$PROTEUS_BOOT" --target-elf --strip -g -o "$TMP_DIR/bad3" "$TMP_DIR/hello.scm"

if [ -x "$PROTEUS_CC" ]; then
    echo "int main(void) { return 0; }" > "$TMP_DIR/hello.c"
    assert_fail_msg "proteus-cc --strip --keep-symtab rejected" "mutually exclusive" \
        "$PROTEUS_CC" --target=elf --strip --keep-symtab -o "$TMP_DIR/cbad1" "$TMP_DIR/hello.c"
    assert_fail_msg "proteus-cc --strip -g rejected" "mutually exclusive" \
        "$PROTEUS_CC" --target=elf --strip -g -o "$TMP_DIR/cbad2" "$TMP_DIR/hello.c"
fi

echo "=== Group 3: --strip vs --keep-symtab ELF Output Verification ==="
"$PROTEUS_BOOT" --target-elf --strip -o "$TMP_DIR/hello_stripped" "$TMP_DIR/hello.scm"
"$PROTEUS_BOOT" --target-elf --keep-symtab -o "$TMP_DIR/hello_kept" "$TMP_DIR/hello.scm"
assert_eq "stripped ELF runs cleanly" "42" "$("$TMP_DIR/hello_stripped")"
assert_eq "kept-symtab ELF runs cleanly" "42" "$("$TMP_DIR/hello_kept")"

STRIP_NM="$(nm "$TMP_DIR/hello_stripped" 2>&1 || true)"
KEPT_NM="$(nm "$TMP_DIR/hello_kept" 2>&1 || true)"
assert_contains "stripped ELF has no symbols" "no symbols" "$STRIP_NM"
assert_contains "kept-symtab ELF retains scheme_entry symbol" "scheme_entry" "$KEPT_NM"

STRIP_SZ="$(stat -c %s "$TMP_DIR/hello_stripped")"
KEPT_SZ="$(stat -c %s "$TMP_DIR/hello_kept")"
TESTS_RUN=$((TESTS_RUN + 1))
if [ "$STRIP_SZ" -lt "$KEPT_SZ" ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  [PASS] stripped ELF smaller than kept-symtab (${STRIP_SZ} B < ${KEPT_SZ} B)"
else
    echo "  [FAIL] expected stripped (${STRIP_SZ}) < kept (${KEPT_SZ})" >&2
    exit 1
fi

echo "=== Group 4: E2E Correctness (Hybrid GC, Stress GC, Pair Guard, Overflow) ==="
"$PROTEUS_BOOT" --target-elf -o "$TMP_DIR/sample_hybrid" "$TMP_DIR/sample_gc.scm"
assert_eq "hybrid GC sample output" "(124750 140)" "$("$TMP_DIR/sample_hybrid")"

cat > "$TMP_DIR/sample_stress.scm" << 'EOF'
(!gc stress)
(define (build-list n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons i acc))
        acc)))
(define (sum-pairs xs)
  (let loop ((cur xs) (s 0))
    (if (null? cur)
        s
        (loop (cdr cur) (+ s (car cur))))))
(port-display (sum-pairs (build-list 50)) *stdout-port*)
(port-newline *stdout-port*)
EOF
"$PROTEUS_BOOT" --target-elf -o "$TMP_DIR/sample_stress" "$TMP_DIR/sample_stress.scm"
assert_eq "stress GC sample output" "1225" "$("$TMP_DIR/sample_stress")"

cat > "$TMP_DIR/pair_err.scm" << 'EOF'
(!gc hybrid)
(port-display (car 123) *stdout-port*)
(port-newline *stdout-port*)
EOF
"$PROTEUS_BOOT" --target-elf -o "$TMP_DIR/pair_err" "$TMP_DIR/pair_err.scm"
assert_fail "compact pair guard traps non-pair car" "$TMP_DIR/pair_err"

cat > "$TMP_DIR/bignum_ovf.scm" << 'EOF'
(!gc hybrid)
(define x 536870911)
(port-display (+ (+ x x) 1) *stdout-port*)
(port-newline *stdout-port*)
EOF
"$PROTEUS_BOOT" --target-elf -o "$TMP_DIR/bignum_ovf" "$TMP_DIR/bignum_ovf.scm"
assert_eq "fixnum->bignum overflow intact" "1073741823" "$("$TMP_DIR/bignum_ovf")"

echo "=== Size Summary ==="
stat -c "  %n: %s B" "$PROTEUS_BOOT" "$PROTEUS_BIN" "$ROOT_DIR/bin/proteus-vm"
echo "PASS: test_binary_code_size_compression ($TESTS_PASSED/$TESTS_RUN assertions)"
