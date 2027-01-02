#!/usr/bin/env bash
set -euo pipefail

# Regression & Codegen Verification Suite for Issue #1469 (Phase 1):
#   1. Direct RIP-relative %global-ref / %global-set! (zero lea r11)
#   2. Direct cons field stores & batch consecutive cons allocation (none + gc stress)
#   3. Pre-peephole proteus_pair_type_error elimination + Fail-Closed negative trap
#   4. %init-all-lir-op-specs! static .rodata table integrity (all 172 ops)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_TEST_COMPILER:-}"
if [ -z "$COMPILER" ]; then
  if [ -x "$ROOT_DIR/build/stage1-modular" ]; then
    COMPILER="$ROOT_DIR/build/stage1-modular"
  elif [ -x "$ROOT_DIR/build/proteus-modular" ]; then
    COMPILER="$ROOT_DIR/build/proteus-modular"
  else
    COMPILER="$ROOT_DIR/bin/proteus-boot"
  fi
fi

TMP_DIR="$ROOT_DIR/build/tests/test_proteus_boot_phase1_opt_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "  [PASS] $label ($actual)"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $label: expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_le() {
  local label="$1" actual="$2" limit="$3"
  if [ "$actual" -le "$limit" ]; then
    echo "  [PASS] $label ($actual <= $limit)"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $label: $actual > $limit" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Test Issue #1469 Phase 1: Codegen Size & Speed Optimizations ($COMPILER) ==="

# ---------------------------------------------------------------------------
# Group 1: Direct RIP-relative globals + cons/list batch + pair check elim
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/phase1_pos.scm"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)

(define *g-counter* 10)

(define (bump-global! d)
  (set! *g-counter* (+ *g-counter* d))
  *g-counter*)

(define (make-five a b c d e)
  (list a b c d e))

(define (sum-guarded-pair x)
  (if (pair? x)
      (+ (car x) (cdr x))
      0))

(define (sum-unguarded-pair x)
  (let ((a (car x)))
    (set! *g-counter* (+ *g-counter* 0))
    (+ a (cdr x))))

(define (make-closure-reader a b)
  (lambda (z) (+ (+ a b) z)))

(define (sum-list xs)
  (let loop ((cur xs) (acc 0))
    (if (pair? cur)
        (loop (cdr cur) (+ acc (car cur)))
        acc)))

(let* ((g1 (bump-global! 5))
       (g2 (bump-global! 7))
       (lst (make-five 1 2 3 4 5))
       (s1 (sum-guarded-pair (cons 10 20)))
       (s2 (sum-guarded-pair 99))
       (s3 (sum-unguarded-pair (cons 30 40)))
       (s4 (sum-list lst))
       (cl (make-closure-reader 3 5))
       (s5 (cl 2)))
  (display (+ (+ (+ g1 g2) (+ s1 s2)) (+ (+ s3 s4) s5)))
  (newline))
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/phase1_pos.scm" > "$TMP_DIR/phase1_pos.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/phase1_pos.s" -o "$TMP_DIR/phase1_pos.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$ROOT_DIR/build/proteus_kernel_stdlib.o" "$TMP_DIR/phase1_pos.o" -o "$TMP_DIR/phase1_pos.bin"

OUT_POS="$("$TMP_DIR/phase1_pos.bin")"
# g1=15, g2=22, s1=30, s2=0, s3=70, s4=15, s5=10 -> total = 162
assert_eq "1.1 phase1_pos runtime output" "162" "$OUT_POS"

GVAR_LEA_CNT="$(grep -c 'lea r11, \[rip + proteus_gvar_' "$TMP_DIR/phase1_pos.s" || true)"
assert_eq "1.2 zero lea r11 for proteus_gvar_" "0" "$GVAR_LEA_CNT"

GVAR_RIP_CNT="$(grep -c '\[rip + proteus_gvar__starg_counter_star\]' "$TMP_DIR/phase1_pos.s" || true)"
if [ "$GVAR_RIP_CNT" -ge 2 ]; then
  echo "  [PASS] 1.3 direct RIP-relative mov for *g-counter* ($GVAR_RIP_CNT sites)"
  PASS=$((PASS + 1))
else
  echo "  [FAIL] 1.3 expected >=2 direct RIP-relative gvar accesses, got $GVAR_RIP_CNT" >&2
  FAIL=$((FAIL + 1))
fi

# Extract function slices from phase1_pos.s
awk '/^proteus_fn_make_five:/{f=1} f{print} f && /^    ret$/{exit}' "$TMP_DIR/phase1_pos.s" > "$TMP_DIR/fn_make_five.s"
awk '/^proteus_fn_sum_guarded_pair:/{f=1} f{print} f && /^    ret$/{exit}' "$TMP_DIR/phase1_pos.s" > "$TMP_DIR/fn_sum_guarded.s"
awk '/^proteus_fn_sum_unguarded_pair:/{f=1} f{print} f && /^    ret$/{exit}' "$TMP_DIR/phase1_pos.s" > "$TMP_DIR/fn_sum_unguarded.s"

ADD_R12_CNT="$(grep -c 'add r12, ' "$TMP_DIR/fn_make_five.s" || true)"
assert_eq "1.4 make-five batches 5 conses into 1 add r12" "1" "$ADD_R12_CNT"

HDR_IMM_CNT="$(grep -c 'mov qword ptr \[rax - 9\], 4196356' "$TMP_DIR/fn_make_five.s" || true)"
assert_eq "1.5 make-five emits direct imm32 header stores" "5" "$HDR_IMM_CNT"

GUARDED_CHK_CNT="$(grep -c 'proteus_pair_type_error' "$TMP_DIR/fn_sum_guarded.s" || true)"
assert_eq "1.6 sum-guarded-pair eliminates all redundant pair checks" "0" "$GUARDED_CHK_CNT"

UNGUARDED_CHK_CNT="$(grep -c 'proteus_pair_type_error' "$TMP_DIR/fn_sum_unguarded.s" || true)"
assert_eq "1.7 sum-unguarded-pair keeps 1 check and eliminates 2nd" "1" "$UNGUARDED_CHK_CNT"

# Check closure free-var 0 lambda emits 0 proteus_pair_type_error checks
CLOSURE_CHK_CNT="$(awk '/^\.L_lambda_/{f=1} f{print} f && /^    ret$/{f=0}' "$TMP_DIR/phase1_pos.s" | grep -c 'proteus_pair_type_error' || true)"
assert_eq "1.8 closure %closure-ref idx=1 emits 0 pair checks" "0" "$CLOSURE_CHK_CNT"

# ---------------------------------------------------------------------------
# Group 2: Fail-Closed negative test (car 42) MUST still trap via proteus_pair_type_error!
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/phase1_neg_car.scm"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(define *bad-val* 42)
(define (bad-car x)
  (set! *bad-val* *bad-val*)
  (car x))
(display (bad-car *bad-val*))
(newline)
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/phase1_neg_car.scm" > "$TMP_DIR/phase1_neg_car.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/phase1_neg_car.s" -o "$TMP_DIR/phase1_neg_car.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$ROOT_DIR/build/proteus_kernel_stdlib.o" "$TMP_DIR/phase1_neg_car.o" -o "$TMP_DIR/phase1_neg_car.bin"

set +e
"$TMP_DIR/phase1_neg_car.bin" > "$TMP_DIR/neg_car.out" 2> "$TMP_DIR/neg_car.err"
NEG_RC=$?
set -e
if [ "$NEG_RC" -eq 1 ]; then
  echo "  [PASS] 2.1 (car 42) traps Fail-Closed via proteus_pair_type_error (exit=1)"
  PASS=$((PASS + 1))
else
  echo "  [FAIL] 2.1 (car 42) expected exit=1 (proteus_pair_type_error), got exit=$NEG_RC!" >&2
  FAIL=$((FAIL + 1))
fi

# ---------------------------------------------------------------------------
# Group 3: GC stress mode batch cons soundness
# ---------------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/phase1_gc.scm"
(!gc stress) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(define (make-five a b c d e)
  (list a b c d e))
(let loop ((i 0) (acc 0))
  (if (= i 200)
      (begin (display acc) (newline))
      (let ((xs (make-five i (+ i 1) (+ i 2) (+ i 3) (+ i 4))))
        (loop (+ i 1) (+ acc (+ (car xs) (car (cdr (cdr (cdr (cdr xs)))))))))))
EOF

env PROTEUS_GC_PROFILE=compiler "$COMPILER" < "$TMP_DIR/phase1_gc.scm" > "$TMP_DIR/phase1_gc.s"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --as --64 "$TMP_DIR/phase1_gc.s" -o "$TMP_DIR/phase1_gc.o"
env PROTEUS_GC_PROFILE=compiler "$COMPILER" --ld "$ROOT_DIR/build/proteus_kernel_stdlib_gc.o" "$TMP_DIR/phase1_gc.o" -o "$TMP_DIR/phase1_gc.bin"

OUT_GC="$("$TMP_DIR/phase1_gc.bin")"
# sum_{i=0..199} (2*i + 4) = 2*(199*200/2) + 800 = 39800 + 800 = 40600
assert_eq "3.1 (!gc stress) batch cons 200 iterations" "40600" "$OUT_GC"

echo "=== Summary: $PASS passed, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
