#!/bin/bash
set -euo pipefail

# =======================================================================
# Test Suite: Fast Baseline Codegen Tier & 3-Tier JIT (Issue #1088)
# Covers Groups 1-5:
#   1. --cng-tier=fast vs opt semantic equivalence & 4MB Nursery GC
#   2. Zero-text streaming assembler live-base, --emit-ucng, --cng-batch, CWE-400
#   3. 3-Tier JIT (VM -> Tier-1 Fast -> Tier-2 Opt), CWE-416 UAF, GSET invalidation
#   4. .ucng cache fast/opt tier isolation & header flags bit 2 validation
#   5. Fail-closed CLI & PROTEUS_CNG_TIER validation
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BIN="$ROOT_DIR/bin/proteus"
PROTEUS_CNG="$ROOT_DIR/bin/proteus-cng"
PROTEUS_AOT="$ROOT_DIR/build/proteus-modular"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_fast_tier.XXXXXX")"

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

assert_gt() {
    local label="$1"
    local threshold="$2"
    local actual="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ -n "$actual" ] && [ "$actual" -gt "$threshold" ] 2>/dev/null; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo "  [PASS] $label ($actual > $threshold)"
    else
        echo "  [FAIL] $label: expected > $threshold, got '$actual'" >&2
        exit 1
    fi
}

assert_fail() {
    local label="$1"
    shift
    TESTS_RUN=$((TESTS_RUN + 1))
    local err_file="$TMP_DIR/fail_$$.err"
    set +e
    "$@" >"$TMP_DIR/fail_$$.out" 2>"$err_file"
    local rc=$?
    set -e
    if [ "$rc" -eq 0 ]; then
        echo "  [FAIL] $label: expected non-zero exit, got 0" >&2
        exit 1
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
    echo "  [PASS] $label (exit=$rc)"
}

extract_stat() {
    local key="$1"
    local text="$2"
    printf '%s\n' "$text" | sed -n "s/.*[[:space:]]${key}=\\([A-Za-z0-9_-]*\\).*/\\1/p" | head -n 1
}

echo "=== Group 1: --cng-tier=fast vs opt Equivalence & 4MB Nursery GC ==="
cat > "$TMP_DIR/equiv.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(define (make-list-sum n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons (+ i 1) acc))
        (let sum-loop ((xs acc) (s 0))
          (if (null? xs) s (sum-loop (cdr xs) (+ s (car xs))))))))
(display (list (fib 15) (make-list-sum 5000)))
(newline)
EOF

FAST_OUT="$("$PROTEUS_CNG" --cng-whole-module --cng-tier=fast "$TMP_DIR/equiv.scm")"
OPT_OUT="$("$PROTEUS_CNG" --cng-whole-module --cng-tier=opt "$TMP_DIR/equiv.scm")"
assert_eq "fast and opt tier produce identical output" "$OPT_OUT" "$FAST_OUT"
assert_eq "expected value (610 12502500)" "(610 12502500)" "$FAST_OUT"

# Check compiler fixture output equivalence against AOT modular binary (if compiler_driver_in exists)
if [ -x "$PROTEUS_AOT" ] && [ -f "$ROOT_DIR/build/compiler_r7rs_expanded.scm" ]; then
    MINI_SRC="$TMP_DIR/mini_comp_in.scm"
    cat > "$MINI_SRC" << 'EOF'
(define (fact n) (if (<= n 1) 1 (* n (fact (- n 1)))))
(display (fact 10))
(newline)
EOF
    AOT_MINI_BIN="$TMP_DIR/mini_aot"
    "$PROTEUS_AOT" --target=elf -o "$AOT_MINI_BIN" "$MINI_SRC" >/dev/null 2>&1 || true
    if [ -x "$AOT_MINI_BIN" ]; then
        AOT_RES="$("$AOT_MINI_BIN")"
        CNG_FAST_RES="$("$PROTEUS_CNG" --cng-whole-module --cng-tier=fast "$MINI_SRC")"
        CNG_OPT_RES="$("$PROTEUS_CNG" --cng-whole-module --cng-tier=opt "$MINI_SRC")"
        assert_eq "AOT vs CNG fast output match" "$AOT_RES" "$CNG_FAST_RES"
        assert_eq "AOT vs CNG opt output match" "$AOT_RES" "$CNG_OPT_RES"
    fi
fi

# 4MB standard Nursery GC stress (> 8MB allocated cleanly across GC cycles)
cat > "$TMP_DIR/gc_stress.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (alloc-rounds n)
  (let loop ((i 0) (total 0))
    (if (= i n)
        total
        (let ((v (make-vector 256 i)))
          (loop (+ i 1) (+ total (vector-ref v 0)))))))
(display (alloc-rounds 6000))
(newline)
EOF
GC_FAST="$(env PROTEUS_GC_PROFILE=standard "$PROTEUS_CNG" --cng-whole-module --cng-tier=fast "$TMP_DIR/gc_stress.scm")"
GC_OPT="$(env PROTEUS_GC_PROFILE=standard "$PROTEUS_CNG" --cng-whole-module --cng-tier=opt "$TMP_DIR/gc_stress.scm")"
assert_eq "4MB Nursery GC stress (fast)" "17997000" "$GC_FAST"
assert_eq "4MB Nursery GC stress (opt)" "17997000" "$GC_OPT"

echo "=== Group 2: Streaming Assembler, --cng-batch & CWE-400 Bounds ==="
cat > "$TMP_DIR/batch_prog.scm" << 'EOF'
(import (scheme base) (scheme read) (scheme write))
(let ((v (read)))
  (display (+ (* v v) 7))
  (newline))
EOF
printf '5\n' > "$TMP_DIR/b1.in"
printf '12\n' > "$TMP_DIR/b2.in"
cat > "$TMP_DIR/manifest.scm" << EOF
("$TMP_DIR/b1.in" "$TMP_DIR/b1.out")
("$TMP_DIR/b2.in" "$TMP_DIR/b2.out")
EOF
BATCH_ERR="$("$PROTEUS_CNG" --cng-whole-module --cng-tier=fast --cng-batch "$TMP_DIR/manifest.scm" --cng-jobs 2 --stats "$TMP_DIR/batch_prog.scm" 2>&1 >/dev/null)"
assert_contains "batch reports tier=fast" "tier=fast" "$BATCH_ERR"
assert_eq "batch worker 1 output" "32" "$(cat "$TMP_DIR/b1.out")"
assert_eq "batch worker 2 output" "151" "$(cat "$TMP_DIR/b2.out")"

# Live-base vs --emit-ucng / --load-ucng relocatable match
"$PROTEUS_CNG" --cng-whole-module --cng-tier=fast --emit-ucng "$TMP_DIR/equiv.fast.ucng" "$TMP_DIR/equiv.scm" >/dev/null
LOAD_FAST="$("$PROTEUS_CNG" --load-ucng "$TMP_DIR/equiv.fast.ucng")"
assert_eq "streaming live-base == relocatable .ucng (fast)" "$FAST_OUT" "$LOAD_FAST"

# CWE-400: PROTEUS_CNG_MAX_CODE_BYTES=128 causes immediate fail-closed error
assert_fail "CWE-400 PROTEUS_CNG_MAX_CODE_BYTES bound triggers error" \
    env PROTEUS_CNG_MAX_CODE_BYTES=128 "$PROTEUS_CNG" --cng-whole-module --cng-tier=fast "$TMP_DIR/equiv.scm"

echo "=== Group 3: 3-Tier JIT (Tier-0 -> Tier-1 Fast -> Tier-2 Opt), CWE-416 & GSET ==="
T3_ERR="$TMP_DIR/t3.err"
T3_OUT="$("$PROTEUS_BIN" --mode=tiered --tier1-threshold=4 --tier2-threshold=8 --stats \
    -e "(define (f x) (if (<= x 1) 1 (+ (f (- x 1)) (f (- x 2))))) (let loop ((i 0) (s 0)) (if (< i 25) (loop (+ i 1) (+ s (f 9))) (begin (display s) (newline))))" \
    2>"$T3_ERR")"
T3_STATS="$(cat "$T3_ERR")"
assert_eq "3-tier JIT fib result" "1375" "$T3_OUT"
assert_gt "Tier-1 promotions > 0" 0 "$(extract_stat promotions "$T3_STATS")"
assert_gt "Tier-2 promotions > 0" 0 "$(extract_stat tier2-promotions "$T3_STATS")"
assert_gt "Tier-2 dispatches > 0" 0 "$(extract_stat tier2-dispatches "$T3_STATS")"

# CWE-416 UAF test: recursive VM + Tier-1 function whose callee triggers Tier-2 promotion while outer Tier-1 frame may be superseded/re-entered
cat > "$TMP_DIR/uaf_test.scm" << 'EOF'
(define (hot-leaf x)
  (let loop ((i 0) (a 0))
    (if (= i 10) a (loop (+ i 1) (+ a (+ x i))))))
(define (outer k)
  (if (<= k 0)
      0
      (let ((a (hot-leaf k)))
        (+ a (outer (- k 1))))))
(let loop ((i 0) (s 0))
  (if (< i 20)
      (loop (+ i 1) (+ s (outer 6)))
      (begin (display s) (newline))))
EOF
UAF_ERR="$TMP_DIR/uaf.err"
UAF_OUT="$("$PROTEUS_BIN" --mode=tiered --tier1-threshold=3 --tier2-threshold=6 --stats "$TMP_DIR/uaf_test.scm" 2>"$UAF_ERR")"
assert_eq "CWE-416 retired Tier-1 slab UAF test" "9600" "$UAF_OUT"
assert_gt "CWE-416 test hit Tier-2 promotions" 0 "$(extract_stat tier2-promotions "$(cat "$UAF_ERR")")"

# GSET global redefinition invalidation resets both Tier-1 and Tier-2
cat > "$TMP_DIR/gset_test.scm" << 'EOF'
(define (helper x) (+ x 1))
(define (caller x) (helper x))
(define before-sum
  (let loop ((i 0) (s 0))
    (if (< i 20) (loop (+ i 1) (+ s (caller 5))) s)))
(set! helper (lambda (x) (+ x 100)))
(define after-val (caller 5))
(set! caller (lambda (x) (+ x 1000)))
(define final-val (caller 5))
(display (list before-sum after-val final-val))
(newline)
EOF
GSET_ERR="$TMP_DIR/gset.err"
GSET_OUT="$("$PROTEUS_BIN" --mode=tiered --tier1-threshold=3 --tier2-threshold=6 --stats "$TMP_DIR/gset_test.scm" 2>"$GSET_ERR")"
assert_eq "GSET transitive Tier-2 invalidation" "(120 105 1005)" "$GSET_OUT"

# --cng-tier=opt skips Tier-2 re-promotion and executes Tier-2 opt directly
OPT_T3_ERR="$TMP_DIR/opt_t3.err"
OPT_T3_OUT="$("$PROTEUS_BIN" --mode=tiered --cng-tier=opt --tier1-threshold=4 --stats \
    -e "(define (f x) (if (<= x 1) 1 (+ (f (- x 1)) (f (- x 2))))) (let loop ((i 0) (s 0)) (if (< i 20) (loop (+ i 1) (+ s (f 9))) (begin (display s) (newline))))" \
    2>"$OPT_T3_ERR")"
OPT_T3_STATS="$(cat "$OPT_T3_ERR")"
assert_eq "--mode=tiered --cng-tier=opt result" "1100" "$OPT_T3_OUT"
assert_gt "--mode=tiered --cng-tier=opt promotions > 0" 0 "$(extract_stat promotions "$OPT_T3_STATS")"
assert_eq "--mode=tiered --cng-tier=opt tier2-promotions=0" "0" "$(extract_stat tier2-promotions "$OPT_T3_STATS")"
assert_gt "--mode=tiered --cng-tier=opt tier2-dispatches > 0" 0 "$(extract_stat tier2-dispatches "$OPT_T3_STATS")"

echo "=== Group 4: .ucng Cache Tier Isolation & Header Flag Security ==="
CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$CACHE_DIR"

E1="$("$PROTEUS_CNG" --cng-whole-module --ucng-cache "$CACHE_DIR" --cng-tier=fast --stats "$TMP_DIR/equiv.scm" 2>&1 >/dev/null)"
assert_contains "ucng fast run 1 is miss" "ucng-cache=miss" "$E1"
E2="$("$PROTEUS_CNG" --cng-whole-module --ucng-cache "$CACHE_DIR" --cng-tier=fast --stats "$TMP_DIR/equiv.scm" 2>&1 >/dev/null)"
assert_contains "ucng fast run 2 is hit" "ucng-cache=hit" "$E2"

E3="$("$PROTEUS_CNG" --cng-whole-module --ucng-cache "$CACHE_DIR" --cng-tier=opt --stats "$TMP_DIR/equiv.scm" 2>&1 >/dev/null)"
assert_contains "ucng opt run 1 is miss (isolated from fast)" "ucng-cache=miss" "$E3"
E4="$("$PROTEUS_CNG" --cng-whole-module --ucng-cache "$CACHE_DIR" --cng-tier=opt --stats "$TMP_DIR/equiv.scm" 2>&1 >/dev/null)"
assert_contains "ucng opt run 2 is hit" "ucng-cache=hit" "$E4"

CACHE_CNT="$(ls -1 "$CACHE_DIR"/*.ucng | wc -l | tr -d ' ')"
assert_eq "distinct .ucng cache files created for fast and opt" "2" "$CACHE_CNT"

"$PROTEUS_CNG" --cng-whole-module --cng-tier=opt --emit-ucng "$TMP_DIR/equiv.opt.ucng" "$TMP_DIR/equiv.scm" >/dev/null
FLAGS_FAST="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(128); print(struct.unpack("<Q", d[120:128])[0])' "$TMP_DIR/equiv.fast.ucng")"
FLAGS_OPT="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(128); print(struct.unpack("<Q", d[120:128])[0])' "$TMP_DIR/equiv.opt.ucng")"
assert_eq ".ucng fast tier flags == 7" "7" "$FLAGS_FAST"
assert_eq ".ucng opt tier flags == 3" "3" "$FLAGS_OPT"

python3 -c '
import struct, sys
b = bytearray(open(sys.argv[1], "rb").read())
b[120:128] = struct.pack("<Q", 11) # set invalid bit 3 (8)
open(sys.argv[2], "wb").write(b)
' "$TMP_DIR/equiv.fast.ucng" "$TMP_DIR/equiv.badflags.ucng"
assert_fail "CWE-345 invalid .ucng flags bit >= 8 rejected" "$PROTEUS_CNG" --load-ucng "$TMP_DIR/equiv.badflags.ucng"

echo "=== Group 5: Fail-Closed CLI & PROTEUS_CNG_TIER Validation ==="
assert_fail "invalid --cng-tier=invalid rejected" "$PROTEUS_CNG" --cng-tier=invalid -e "(+ 1 2)"
assert_fail "invalid --cng-tier bogus rejected" "$PROTEUS_CNG" --cng-tier bogus -e "(+ 1 2)"
assert_fail "invalid --tier2-threshold=0 rejected" "$PROTEUS_BIN" --tier2-threshold=0 -e "(+ 1 2)"
assert_fail "invalid --tier2-threshold=-5 rejected" "$PROTEUS_BIN" --tier2-threshold=-5 -e "(+ 1 2)"
assert_fail "invalid --tier2-threshold=abc rejected" "$PROTEUS_BIN" --tier2-threshold=abc -e "(+ 1 2)"
assert_fail "invalid PROTEUS_CNG_TIER=bad rejected" env PROTEUS_CNG_TIER=bad "$PROTEUS_CNG" -e "(+ 1 2)"

echo "-------------------------------------------------------"
echo " [RESULT] Fast Baseline Tier & 3-Tier JIT (#1088): $TESTS_PASSED passed (Total: $TESTS_RUN)"
echo "-------------------------------------------------------"
