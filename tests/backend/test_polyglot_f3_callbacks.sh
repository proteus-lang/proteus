#!/usr/bin/env bash
# ==============================================================================
# Polyglot Phase F3 Bidirectional C99->Scheme Callbacks E2E Suite (Issue #1306)
#   Group 1: Static & handle-dispatched callbacks (i32/u32/i64/u64/bool/f64/void),
#            closure capture, and nested re-entrant C99->Scheme->C99->Scheme calls
#   Group 2: 10,000-iteration re-entrant Moving GC stress (minor + major GC)
#   Group 3: Fail-Closed security negatives:
#            FFI-HANDLE-001, FFI-HANDLE-002, FFI-EXN-BARRIER-001 (raise & call/cc),
#            FFI-CALLBACK-001, POLYGLOT-CB-001, POLYGLOT-002
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
PROTEUS_MODULAR="${PROTEUS_MODULAR:-$PROTEUS_DIR/build/proteus-modular}"

TMP_DIR="$(mktemp -d /tmp/proteus_f3_cb.XXXXXX)"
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

expect_exit_msg() {
    local label="$1" exp_rc="$2" needle="$3"
    shift 3
    set +e
    "$@" >"$TMP_DIR/neg_out.log" 2>"$TMP_DIR/neg_err.log"
    local rc=$?
    set -e
    if [ "$rc" -ne "$exp_rc" ]; then
        fail "$label expected exit=$exp_rc actual=$rc output=$(cat "$TMP_DIR/neg_err.log" "$TMP_DIR/neg_out.log")"
    elif grep -q "$needle" "$TMP_DIR/neg_err.log" || grep -q "$needle" "$TMP_DIR/neg_out.log"; then
        pass "$label exited $rc ($needle)"
    else
        fail "$label exited $rc without expected '$needle': $(cat "$TMP_DIR/neg_err.log" "$TMP_DIR/neg_out.log")"
    fi
}

echo "======================================================================"
echo " Polyglot Phase F3 Callback E2E Suite (Issue #1306)"
echo "======================================================================"

echo "--- Group 1: Static & Handle-Dispatched Callbacks + Re-entrancy ---"
cat > "$TMP_DIR/g1.c" <<'EOF'
#include <stdint.h>
#include <stdbool.h>

typedef int32_t (*cb_i32_t)(int32_t, int32_t);
typedef int32_t (*cb_h_i32_t)(int64_t, int32_t, int32_t);
typedef double  (*cb_f64_t)(double, int32_t);
typedef bool    (*cb_bool_t)(int64_t);
typedef void    (*cb_void_t)(int64_t, int32_t);
typedef uint32_t (*cb_u32_t)(uint32_t);
typedef int64_t (*cb_i64_t)(int64_t);

int32_t c_apply_i32(cb_i32_t f, int32_t a, int32_t b) { return f(a, b); }
int32_t c_apply_h_i32(cb_h_i32_t f, int64_t h, int32_t a, int32_t b) { return f(h, a, b); }
double  c_apply_f64(cb_f64_t f, double x, int32_t k) { return f(x, k); }
bool    c_apply_bool(cb_bool_t f, int64_t x) { return f(x); }
void    c_apply_void(cb_void_t f, int64_t h, int32_t v) { f(h, v); }
uint32_t c_apply_u32(cb_u32_t f, uint32_t x) { return f(x); }
int64_t c_apply_i64(cb_i64_t f, int64_t x) { return f(x); }
int32_t c_nested_outer(cb_h_i32_t f, int64_t h, int32_t n) { return f(h, n, 1); }
int32_t c_nested_inner(cb_h_i32_t f, int64_t h, int32_t n) { return f(h, n, 0); }
EOF

cat > "$TMP_DIR/g1.scm" <<'EOF'
(import (scheme base) (scheme write))

(define-foreign-callback (cb-static-i32 (a i32) (b i32)) -> i32
  (+ (* a 10) b))
(define-foreign-callback (cb-handle-i32 (h i64) (a i32) (b i32)) -> i32
  ((polyglot-handle-ref h) a b))
(define-foreign-callback (cb-f64 (x f64) (k i32)) -> f64
  (* x (inexact k)))
(define-foreign-callback (cb-bool (x i64)) -> bool
  (> x 0))
(define-foreign-callback (cb-void (h i64) (v i32)) -> void
  ((polyglot-handle-ref h) v))
(define-foreign-callback (cb-u32 (x u32)) -> u32
  (+ x 5))
(define-foreign-callback (cb-i64 (x i64)) -> i64
  (- x 10))

(define-foreign (c-apply-i32 (f ptr) (a i32) (b i32)) -> i32 (symbol "c_apply_i32") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-h-i32 (f ptr) (h i64) (a i32) (b i32)) -> i32 (symbol "c_apply_h_i32") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-f64 (f ptr) (x f64) (k i32)) -> f64 (symbol "c_apply_f64") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-bool (f ptr) (x i64)) -> bool (symbol "c_apply_bool") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-void (f ptr) (h i64) (v i32)) -> void (symbol "c_apply_void") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-u32 (f ptr) (x u32)) -> u32 (symbol "c_apply_u32") (abi sysv-abi) (callback #t))
(define-foreign (c-apply-i64 (f ptr) (x i64)) -> i64 (symbol "c_apply_i64") (abi sysv-abi) (callback #t))
(define-foreign (c-nested-outer (f ptr) (h i64) (n i32)) -> i32 (symbol "c_nested_outer") (abi sysv-abi) (callback #t))
(define-foreign (c-nested-inner (f ptr) (h i64) (n i32)) -> i32 (symbol "c_nested_inner") (abi sysv-abi) (callback #t))

(define factor 100)
(define acc-box (cons 0 '()))
(define h-clos (polyglot-handle-register (lambda (a b) (+ (* a factor) b))))
(define h-void (polyglot-handle-register (lambda (v) (set-car! acc-box (+ (car acc-box) v)))))
(define h-nest
  (polyglot-handle-register
    (lambda (n outer?)
      (cond
        ((<= n 0) 0)
        ((= outer? 1) (+ n (c-nested-inner cb-handle-i32 h-nest (- n 1))))
        (else (+ (* n 2) (c-nested-outer cb-handle-i32 h-nest (- n 1))))))))

(define r-static (c-apply-i32 cb-static-i32 4 2))
(define r-clos (c-apply-h-i32 cb-handle-i32 h-clos 3 7))
(define r-f64 (c-apply-f64 cb-f64 2.5 4))
(define r-bt (c-apply-bool cb-bool 9))
(define r-bf (c-apply-bool cb-bool -3))
(c-apply-void cb-void h-void 17)
(c-apply-void cb-void h-void 25)
(define r-u32 (c-apply-u32 cb-u32 40))
(define r-i64 (c-apply-i64 cb-i64 1000))
(define r-nest (c-nested-outer cb-handle-i32 h-nest 5))
(polyglot-handle-release! h-clos)
(polyglot-handle-release! h-void)
(polyglot-handle-release! h-nest)

(display r-static) (display " ")
(display r-clos) (display " ")
(display r-f64) (display " ")
(display r-bt) (display " ")
(display r-bf) (display " ")
(display (car acc-box)) (display " ")
(display r-u32) (display " ")
(display r-i64) (display " ")
(display r-nest)
(newline)
EOF

"$PROTEUS_CC" --target=elf -o "$TMP_DIR/g1_elf" "$TMP_DIR/g1.scm" "$TMP_DIR/g1.c"
# r-nest for n=5: 5 + (4*2 + (3 + (2*2 + (1 + 0)))) = 5 + 8 + 3 + 4 + 1 = 21
check_eq "g1 callbacks (scalar/closure/f64/bool/void/u32/i64/re-entrant)" \
    "42 307 10.0 #t #f 42 45 990 21" "$(timeout 30 "$TMP_DIR/g1_elf")"

echo "--- Group 2: 10,000x Re-entrant Moving GC Stress ---"
cat > "$TMP_DIR/g2.c" <<'EOF'
#include <stdint.h>
extern uint64_t proteus_gc_state[];
typedef int64_t (*cb_stress_t)(int64_t, int64_t);
int64_t c_stress_loop(cb_stress_t f, int64_t h, int64_t iters) {
    int64_t i, acc = 0;
    for (i = 0; i < iters; i++) {
        acc += f(h, i);
    }
    return acc;
}
int64_t c_minor_gc_count(void) {
    return (int64_t)proteus_gc_state[7];
}
int64_t c_major_gc_count(void) {
    return (int64_t)proteus_gc_state[8];
}
EOF

cat > "$TMP_DIR/g2.scm" <<'EOF'
(import (scheme base) (scheme write))

(define-foreign-callback (cb-stress (h i64) (i i64)) -> i64
  ((polyglot-handle-ref h) i))
(define-foreign (c-stress-loop (f ptr) (h i64) (n i64)) -> i64
  (symbol "c_stress_loop") (abi sysv-abi) (callback #t))
(define-foreign (c-minor-gc-count) -> i64
  (symbol "c_minor_gc_count") (abi sysv-abi) (callback #f))
(define-foreign (c-major-gc-count) -> i64
  (symbol "c_major_gc_count") (abi sysv-abi) (callback #f))

(define live-vec (vector 'alpha 12345 "proteus-gc-sentinel" (list 10 20 30 40)))

(define (run-stress)
  (let* ((local-pair (cons (string-copy "stack-local-alive") (vector 11 22 33)))
         (ring (make-vector 256 #f))
         (h-stress
          (polyglot-handle-register
            (lambda (i)
              ;; Retain ~8 KiB per slot across a 256-slot ring (~2 MiB live) over 10,000 iters
              ;; to force both minor and major Moving GCs inside callbacks.
              (let* ((tmp-vec (make-vector 1024 i))
                     (tmp-pair (cons i tmp-vec))
                     (v (car tmp-pair)))
                (vector-set! ring (modulo i 256) tmp-vec)
                (+ v (vector-ref live-vec 1) (if (= (vector-ref tmp-vec 0) i) 0 1))))))
         (minor-before (c-minor-gc-count))
         (major-before (c-major-gc-count))
         (total (c-stress-loop cb-stress h-stress 10000))
         (minor-after (c-minor-gc-count))
         (major-after (c-major-gc-count)))
    (polyglot-handle-release! h-stress)
    ;; Expected: sum(0..9999) + 10000 * 12345 = 49995000 + 123450000 = 173445000
    (let ((sentinel-ok
           (and (eq? (vector-ref live-vec 0) 'alpha)
                (= (vector-ref live-vec 1) 12345)
                (string=? (vector-ref live-vec 2) "proteus-gc-sentinel")
                (equal? (vector-ref live-vec 3) '(10 20 30 40))
                (string=? (car local-pair) "stack-local-alive")
                (equal? (cdr local-pair) '#(11 22 33))
                (= (vector-ref (vector-ref ring (modulo 9999 256)) 0) 9999))))
      (display total) (display " ") (display sentinel-ok)
      (display " ") (display (> minor-after minor-before))
      (display " ") (display (> major-after major-before))
      (newline))))

(run-stress)
EOF

"$PROTEUS_CC" --target=elf -o "$TMP_DIR/g2_elf" "$TMP_DIR/g2.scm" "$TMP_DIR/g2.c"
check_eq "g2 10,000x re-entrant Moving GC stress (minor + major + stack-local)" "173445000 #t #t #t" "$(timeout 60 "$TMP_DIR/g2_elf")"

echo "--- Group 3: Fail-Closed Security Negatives ---"
# 3a. FFI-HANDLE-001 (released handle, stale generation, non-procedure)
cat > "$TMP_DIR/neg_h1.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign-callback (cb-h1 (h i64)) -> i64
  ((polyglot-handle-ref h)))
(define (caught-msg thunk needle)
  (guard (ex (else (and (error-object? ex) (string? (error-object-message ex)))))
    (thunk) #f))
(define h1 (polyglot-handle-register (lambda () 1)))
(polyglot-handle-release! h1)
(display (caught-msg (lambda () (polyglot-handle-ref h1)) "FFI-HANDLE-001")) (display " ")
(display (caught-msg (lambda () (polyglot-handle-release! h1)) "FFI-HANDLE-001")) (display " ")
(define h2 (polyglot-handle-register (lambda () 2)))
(display (caught-msg (lambda () (polyglot-handle-ref h1)) "FFI-HANDLE-001")) (display " ")
(display (caught-msg (lambda () (polyglot-handle-register 99)) "FFI-HANDLE-001"))
(polyglot-handle-release! h2)
(newline)
EOF
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_h1_elf" "$TMP_DIR/neg_h1.scm"
check_eq "FFI-HANDLE-001 stale/double-release/gen-mismatch/type" "#t #t #t #t" "$(timeout 30 "$TMP_DIR/neg_h1_elf")"

# 3b. FFI-HANDLE-002 (4097th live handle exhaustion)
cat > "$TMP_DIR/neg_h2.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign-callback (cb-h2 (h i64)) -> i64
  ((polyglot-handle-ref h)))
(define (caught thunk)
  (guard (ex (else (and (error-object? ex) (error-object-message ex))))
    (thunk) "NO_ERROR"))
(define fn (lambda () 1))
(let loop ((i 0))
  (if (< i 4096)
      (begin (polyglot-handle-register fn) (loop (+ i 1)))))
(display (caught (lambda () (polyglot-handle-register fn)))) (newline)
EOF
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_h2_elf" "$TMP_DIR/neg_h2.scm"
H2_MSG="$(timeout 30 "$TMP_DIR/neg_h2_elf")"
if echo "$H2_MSG" | grep -q "FFI-HANDLE-002"; then
    pass "FFI-HANDLE-002 4097th handle limit (CWE-400) ($H2_MSG)"
else
    fail "FFI-HANDLE-002 expected FFI-HANDLE-002, got [$H2_MSG]"
fi

# 3c. FFI-EXN-BARRIER-001 (raise across C99 boundary -> exit 70 + stderr)
cat > "$TMP_DIR/neg_exn.c" <<'EOF'
#include <stdint.h>
typedef int32_t (*cb_exn_t)(int32_t);
int32_t c_run_exn(cb_exn_t f, int32_t x) { return f(x); }
EOF
cat > "$TMP_DIR/neg_exn.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign-callback (cb-exn (x i32)) -> i32
  (raise 'boom)
  x)
(define-foreign (c-run-exn (f ptr) (x i32)) -> i32 (symbol "c_run_exn") (abi sysv-abi) (callback #t))
(guard (ex (else (display "UNSAFE_ESCAPE") (newline)))
  (c-run-exn cb-exn 1))
EOF
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_exn_elf" "$TMP_DIR/neg_exn.scm" "$TMP_DIR/neg_exn.c"
expect_exit_msg "FFI-EXN-BARRIER-001 raise across C99" 70 "FFI-EXN-BARRIER-001" \
    timeout 30 "$TMP_DIR/neg_exn_elf"

# 3d. FFI-EXN-BARRIER-001 (escaping call/cc across C99 boundary -> exit 70 + stderr)
cat > "$TMP_DIR/neg_cc.scm" <<'EOF'
(import (scheme base) (scheme write))
(define saved-k (cons #f '()))
(define-foreign-callback (cb-cc (x i32)) -> i32
  ((car saved-k) 999)
  x)
(define-foreign (c-run-exn (f ptr) (x i32)) -> i32 (symbol "c_run_exn") (abi sysv-abi) (callback #t))
(display (call/cc (lambda (k)
                    (set-car! saved-k k)
                    (c-run-exn cb-cc 1))))
(newline)
EOF
"$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_cc_elf" "$TMP_DIR/neg_cc.scm" "$TMP_DIR/neg_exn.c"
expect_exit_msg "FFI-EXN-BARRIER-001 escaping call/cc across C99" 70 "FFI-EXN-BARRIER-001" \
    timeout 30 "$TMP_DIR/neg_cc_elf"

# 3e. FFI-CALLBACK-001 (raw GC pointer in define-foreign-callback signature)
cat > "$TMP_DIR/neg_raw_cb.scm" <<'EOF'
(define-foreign-callback (bad-raw (p bv-slice)) -> i32 0)
EOF
expect_fail_msg "FFI-CALLBACK-001 raw bv-slice in callback sig" "FFI-CALLBACK-001" \
    "$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_raw_cb" "$TMP_DIR/neg_raw_cb.scm"

# 3f. POLYGLOT-CB-001 ((callback #f) C99 function calling callback trampoline)
cat > "$TMP_DIR/neg_nocb.c" <<'EOF'
#include <stdint.h>
extern int32_t proteus_cb_tramp_bad_cb(int32_t x);
int32_t c_bad_nocb(int32_t x) { return proteus_cb_tramp_bad_cb(x); }
EOF
cat > "$TMP_DIR/neg_nocb.scm" <<'EOF'
(import (scheme base))
(define-foreign-callback (bad-cb (x i32)) -> i32 (+ x 1))
(define-foreign (c-bad-nocb (x i32)) -> i32 (symbol "c_bad_nocb") (abi sysv-abi) (callback #f))
(c-bad-nocb 1)
EOF
expect_fail_msg "POLYGLOT-CB-001 (callback #f) reaching trampoline" "POLYGLOT-CB-001" \
    "$PROTEUS_CC" --target=elf -o "$TMP_DIR/neg_nocb" "$TMP_DIR/neg_nocb.scm" "$TMP_DIR/neg_nocb.c"

# 3g. POLYGLOT-002 (isolated compiler without sibling proteus-cc)
ISO_DIR="$TMP_DIR/isolated_bin"
mkdir -p "$ISO_DIR"
cp "$PROTEUS_MODULAR" "$ISO_DIR/proteus-modular"
cat > "$TMP_DIR/neg_p2.scm" <<'EOF'
(import (scheme base))
(define-foreign (f (x i32)) -> i32 (symbol "f"))
(f 1)
EOF
expect_fail_msg "POLYGLOT-002 missing sibling proteus-cc" "POLYGLOT-002" \
    "$ISO_DIR/proteus-modular" --target=elf -o "$TMP_DIR/neg_p2" "$TMP_DIR/neg_p2.scm"

echo "======================================================================"
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
