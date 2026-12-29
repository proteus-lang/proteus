#!/bin/bash
set -euo pipefail

# =======================================================================
# Test Suite: Tiered JIT Upcall Cost Model, Static Filter & Auto-Demotion
# Issue #1371
#   1. Static pre-promotion filter rejects loop-free high-upcall-density fns ('upcall-heavy)
#   2. Runtime auto-demotion disables slow-upcall-heavy fns ('upcall-demoted, demotions>=1)
#      without re-promotion thrashing (CWE-400)
#   3. --jit-stats emits demotions= / upcall-heavy= / upcall-demoted=
#   4. Pure numeric/recursive workloads (fib / tak) keep upcalls=0 and demotions=0
#   5. Exception restoration and fuel enforcement remain intact across upcalls (CWE-400/CWE-755)
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="$ROOT_DIR/bin/proteus"
PROTEUS_VM="$ROOT_DIR/bin/proteus-vm"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_upcall_cost.XXXXXX")"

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
    if printf '%s' "$haystack" | grep -qF -- "$needle"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label: expected to contain '$needle', got: $haystack" >&2
        exit 1
    fi
}

assert_ge() {
    local label="$1"
    local threshold="$2"
    local actual="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ -n "$actual" ] && [ "$actual" -ge "$threshold" ] 2>/dev/null; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label ($actual >= $threshold)"
    else
        echo "  [FAIL] $label: expected >= $threshold, got '$actual'" >&2
        exit 1
    fi
}

assert_le() {
    local label="$1"
    local threshold="$2"
    local actual="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ -n "$actual" ] && [ "$actual" -le "$threshold" ] 2>/dev/null; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label ($actual <= $threshold)"
    else
        echo "  [FAIL] $label: expected <= $threshold, got '$actual'" >&2
        exit 1
    fi
}

extract_stat() {
    local key="$1"
    local text="$2"
    printf '%s\n' "$text" | sed -n "s/.*[[:space:]]${key}=\\([0-9]*\\).*/\\1/p" | head -n 1
}

echo "=== Group 1: Static Pre-Promotion 'upcall-heavy Filter ==="
cat > "$TMP_DIR/static_filter.scm" << 'EOF'
(import (scheme base) (scheme write))
;; Rest-arg top-level procedure has no Tier-1 inline metadata so caller must upcall.
(define (opaque-fn x . rest)
  (if (null? rest)
      (+ x 7)
      (+ x (car rest))))
;; Loop-free wrapper dominated by upcalls to opaque-fn.
(define (upcall-wrapper x)
  (+ (opaque-fn x) (opaque-fn (+ x 1))))
(define (run n)
  (let loop ((i 0) (acc 0))
    (if (< i n)
        (loop (+ i 1) (+ acc (upcall-wrapper i)))
        acc)))
(display (run 200))
(newline)
EOF

VM_OUT="$("$PROTEUS_VM" "$TMP_DIR/static_filter.scm")"
TIERED_OUT="$("$PROTEUS_BIN" --mode=tiered --stats --tier1-threshold 16 "$TMP_DIR/static_filter.scm" 2>"$TMP_DIR/static_filter.err")"
STATIC_ERR="$(cat "$TMP_DIR/static_filter.err")"
assert_eq "static filter parity vs VM" "$VM_OUT" "$TIERED_OUT"
assert_contains "stats prints demotions=" "demotions=" "$STATIC_ERR"
UH_CNT="$(extract_stat "upcall-heavy" "$STATIC_ERR")"
assert_ge "static filter rejected upcall-wrapper with upcall-heavy" 1 "$UH_CNT"

echo "=== Group 2: Runtime Auto-Demotion ('upcall-demoted) Without Thrashing ==="
cat > "$TMP_DIR/runtime_demote.scm" << 'EOF'
(import (scheme base) (scheme write))
;; Rest-arg top-level callee stays in VM (forces slow upcall path).
(define (slow-callee x . rest)
  (if (null? rest)
      (+ x 3)
      (+ x 3 (car rest))))
;; Has a loop so it bypasses the static loop-free filter, then gets demoted at runtime.
(define (loop-upcaller n)
  (let loop ((i 0) (acc 0))
    (if (< i n)
        (loop (+ i 1) (+ acc (slow-callee i)))
        acc)))
(define (drive m)
  (let loop ((j 0) (s 0))
    (if (< j m)
        (loop (+ j 1) (+ s (loop-upcaller 4)))
        s)))
(display (drive 500))
(newline)
EOF

VM_DEMOTE_OUT="$("$PROTEUS_VM" "$TMP_DIR/runtime_demote.scm")"
T_DEMOTE_OUT="$("$PROTEUS_BIN" --mode=tiered --stats --tier1-threshold 16 "$TMP_DIR/runtime_demote.scm" 2>"$TMP_DIR/runtime_demote.err")"
DEMOTE_ERR="$(cat "$TMP_DIR/runtime_demote.err")"
assert_eq "runtime demotion parity vs VM" "$VM_DEMOTE_OUT" "$T_DEMOTE_OUT"
DEMOTIONS="$(extract_stat "demotions" "$DEMOTE_ERR")"
UD_CNT="$(extract_stat "upcall-demoted" "$DEMOTE_ERR")"
PROMOTIONS="$(extract_stat "promotions" "$DEMOTE_ERR")"
assert_ge "runtime demotion triggered (demotions >= 1)" 1 "$DEMOTIONS"
assert_ge "reject counter upcall-demoted >= 1" 1 "$UD_CNT"
assert_eq "demotions matches upcall-demoted count" "$DEMOTIONS" "$UD_CNT"
assert_le "no re-promotion thrashing (promotions <= 8)" 8 "$PROMOTIONS"

echo "=== Group 3: Pure Numeric/Recursive Fast Path (Zero Upcalls, Zero Demotions) ==="
cat > "$TMP_DIR/pure_numeric.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(define (tak x y z)
  (if (not (< y x))
      z
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))))
(display (list (fib 22) (tak 12 6 3)))
(newline)
EOF

VM_NUM_OUT="$("$PROTEUS_VM" "$TMP_DIR/pure_numeric.scm")"
T_NUM_OUT="$("$PROTEUS_BIN" --mode=tiered --stats --tier1-threshold 16 "$TMP_DIR/pure_numeric.scm" 2>"$TMP_DIR/pure_numeric.err")"
NUM_ERR="$(cat "$TMP_DIR/pure_numeric.err")"
assert_eq "pure numeric parity vs VM" "$VM_NUM_OUT" "$T_NUM_OUT"
assert_eq "pure numeric upcalls == 0" "0" "$(extract_stat "upcalls" "$NUM_ERR")"
assert_eq "pure numeric demotions == 0" "0" "$(extract_stat "demotions" "$NUM_ERR")"
assert_ge "pure numeric promoted >= 1" 1 "$(extract_stat "promotions" "$NUM_ERR")"

echo "=== Group 4: Exception Recovery & Fuel Restoration Across Upcalls ==="
cat > "$TMP_DIR/exc_upcall.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (throw-fn x . rest)
  (if (= x 5)
      (error "boom" x)
      (+ x 1)))
(define (call-loop n)
  (let loop ((i 0) (acc 0))
    (if (< i n)
        (loop (+ i 1) (+ acc (throw-fn i)))
        acc)))
(define (safe-call n)
  (guard (ex (else 'caught))
    (call-loop n)))
(define (driver)
  (let loop ((i 0) (c 0))
    (if (< i 80)
        (let ((r (safe-call 6)))
          (loop (+ i 1) (if (eq? r 'caught) (+ c 1) c)))
        c)))
(display (driver))
(newline)
EOF

VM_EXC_OUT="$("$PROTEUS_VM" "$TMP_DIR/exc_upcall.scm")"
T_EXC_OUT="$("$PROTEUS_BIN" --mode=tiered --tier1-threshold 16 "$TMP_DIR/exc_upcall.scm")"
assert_eq "exception recovery parity vs VM" "$VM_EXC_OUT" "$T_EXC_OUT"
assert_eq "exception recovery caught all 80" "80" "$T_EXC_OUT"

cat > "$TMP_DIR/fuel_upcall.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (spin-fn x . rest) (+ x 1))
(define (spin n)
  (let loop ((i 0) (acc 0))
    (if (< i n)
        (loop (+ i 1) (+ acc (spin-fn i)))
        acc)))
(display (spin 100000))
(newline)
EOF

set +e
"$PROTEUS_BIN" --mode=tiered --tier1-threshold 8 --fuel 2000 "$TMP_DIR/fuel_upcall.scm" >/dev/null 2>"$TMP_DIR/fuel_upcall.err"
FUEL_RC=$?
set -e
TESTS_RUN=$((TESTS_RUN + 1))
if [ "$FUEL_RC" -ne 0 ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  [PASS] fuel limit enforced across upcalls (exit=$FUEL_RC)"
else
    echo "  [FAIL] fuel limit was not enforced across upcalls" >&2
    exit 1
fi
assert_contains "fuel error message emitted" "fuel limit exceeded" "$(cat "$TMP_DIR/fuel_upcall.err")"

echo "=== Group 5: Fast Host-GC Tier-1 Callee Native-to-Native Upcall Parity ==="
cat > "$TMP_DIR/fast_host_gc.scm" << 'EOF'
(import (scheme base) (scheme write))
;; Returns a freshly allocated pair (forces 'host-gc Tier-1 slab on callee)
;; and is invoked via higher-order parameter f so it executes through %vm-tier1-upcall-1.
(define (pa x)
  (let loop ((i 0) (p (cons (+ x 11) x)))
    (if (< i 2)
        (loop (+ i 1) (cons (+ (car p) 1) (cdr p)))
        p)))
(define (alloc-loop f n)
  (let loop ((i 0) (acc 0))
    (if (< i n)
        (let ((p (f i)))
          (loop (+ i 1) (+ acc (car p))))
        acc)))
(define (driver m)
  (let loop ((j 0) (s 0))
    (if (< j m)
        (loop (+ j 1) (+ s (alloc-loop pa 10)))
        s)))
;; Warm pa directly first so pa is Tier-1 'host-gc before alloc-loop calls it.
(let warm ((i 0) (acc 0))
  (if (< i 40)
      (warm (+ i 1) (+ acc (car (pa i))))
      (begin
        (display (driver 150))
        (newline))))
EOF

VM_HGC_OUT="$("$PROTEUS_VM" "$TMP_DIR/fast_host_gc.scm")"
T_HGC_OUT="$("$PROTEUS_BIN" --mode=tiered --stats --tier1-threshold 16 "$TMP_DIR/fast_host_gc.scm" 2>"$TMP_DIR/fast_host_gc.err")"
HGC_ERR="$(cat "$TMP_DIR/fast_host_gc.err")"
assert_eq "fast host-gc upcall parity vs VM" "$VM_HGC_OUT" "$T_HGC_OUT"
assert_eq "fast host-gc upcall kept demotions == 0" "0" "$(extract_stat "demotions" "$HGC_ERR")"

echo "PASS: test_tiered_jit_upcall_cost_model ($TESTS_PASSED/$TESTS_RUN assertions)"
