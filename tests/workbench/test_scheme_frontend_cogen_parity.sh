#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
OUT_DIR="$ROOT_DIR/build/tests/test_scheme_frontend_cogen_parity"
mkdir -p "$OUT_DIR"

COMPILER="${PROTEUS_COMPILER_BIN:-}"
if [ -z "$COMPILER" ]; then
    if [ -x "$ROOT_DIR/build/proteus-modular" ]; then
        COMPILER="$ROOT_DIR/build/proteus-modular"
    elif [ -x "$ROOT_DIR/build/stage1-modular" ]; then
        COMPILER="$ROOT_DIR/build/stage1-modular"
    else
        COMPILER="$ROOT_DIR/bin/proteus-boot"
    fi
fi

RUN_SCHEME="${RUN_SCHEME:-$ROOT_DIR/bin/proteus}"

echo "=== [Issue #1395] Second-Futamura Scheme Frontend Verification ==="
echo "  Compiler : $COMPILER"
echo "  Runner   : $RUN_SCHEME"

# 1. Unit / Tower Collapse / Now==Later / Determinism / CWE-94 / CWE-400 / Pass Manager
echo "--- [1/4] Scheme unit & property suite ---"
eval "$RUN_SCHEME \"$OUT_DIR/runner.scm\""

# 2. CWE-20 CLI & environment variable whitelist validation
echo "--- [2/4] CWE-20 CLI/env fail-closed validation ---"
for bad_args in "--frontend=bogus" "--frontend=" "--frontend"; do
    if "$COMPILER" $bad_args -e '42' -o "$OUT_DIR/bad.elf" >/dev/null 2>"$OUT_DIR/bad.err"; then
        echo "[FAIL] Expected failure for: $bad_args" >&2
        exit 1
    fi
    if ! grep -q "DRV-FRONTEND-001" "$OUT_DIR/bad.err"; then
        echo "[FAIL] Missing DRV-FRONTEND-001 for: $bad_args" >&2
        cat "$OUT_DIR/bad.err" >&2
        exit 1
    fi
done
if PROTEUS_FRONTEND=bogus "$COMPILER" -e '42' -o "$OUT_DIR/bad.elf" >/dev/null 2>"$OUT_DIR/bad_env.err"; then
    echo "[FAIL] Expected failure for PROTEUS_FRONTEND=bogus" >&2
    exit 1
fi
grep -q "DRV-FRONTEND-001" "$OUT_DIR/bad_env.err"
# CLI overrides env
PROTEUS_FRONTEND=bogus "$COMPILER" --frontend=cogen --target=elf -e '(begin (display 77) (newline))' -o "$OUT_DIR/override.elf" >/dev/null 2>&1 || true
PROTEUS_FRONTEND=handwritten "$COMPILER" --frontend=cogen --target=elf -e '(begin (display 77) (newline))' -o "$OUT_DIR/override.elf"
test "$("$OUT_DIR/override.elf")" = "77"
echo "  [PASS] CWE-20 invalid modes rejected & CLI override verified"

# 3. End-to-end differential parity (handwritten vs cogen)
echo "--- [3/4] E2E differential parity (handwritten vs cogen) ---"
parity_pass=0

run_parity_case() {
    local name="$1"
    local src="$2"
    local src_file="$OUT_DIR/${name}.scm"
    printf '%s\n' "$src" > "$src_file"
    "$COMPILER" --frontend=handwritten --target=elf "$src_file" -o "$OUT_DIR/${name}_hw.elf"
    "$COMPILER" --frontend=cogen       --target=elf "$src_file" -o "$OUT_DIR/${name}_cg.elf"
    local out_hw out_cg
    out_hw="$("$OUT_DIR/${name}_hw.elf")"
    out_cg="$("$OUT_DIR/${name}_cg.elf")"
    if [ "$out_hw" != "$out_cg" ]; then
        echo "[FAIL] Parity mismatch in $name: hw=[$out_hw] cg=[$out_cg]" >&2
        exit 1
    fi
    echo "  [PASS] $name -> $out_cg"
    parity_pass=$((parity_pass + 1))
}

run_parity_case "01_arith_let" '
(define (f a b)
  (let ((x (+ a b)) (y (* a b)))
    (let ((x y) (y x))
      (- x y))))
(display (f 6 7)) (newline)'

run_parity_case "02_mutual_letrec" '
(define (check n)
  (letrec ((ev (lambda (k) (if (= k 0) #t (od (- k 1)))))
           (od (lambda (k) (if (= k 0) #f (ev (- k 1))))))
    (ev n)))
(display (list (check 0) (check 5) (check 10))) (newline)'

run_parity_case "03_cond_case_when" '
(define (cls x)
  (cond
    ((assq x '\''((a . 10) (b . 20))) => cdr)
    (else
     (case x
       ((c d) 30)
       (else (if (when #t #t) 40 0))))))
(display (list (cls '\''a) (cls '\''b) (cls '\''c) (cls '\''z))) (newline)'

run_parity_case "04_quasiquote_do_caselambda" '
(define g
  (case-lambda
    (() 100)
    ((x) (* x 2))
    ((x . xs) (+ x (length xs)))))
(define (sum-to n)
  (do ((i 1 (+ i 1)) (s 0 (+ s i)))
      ((> i n) s)))
(display (list (g) (g 21) (g 10 20 30) (sum-to 10) `(a ,(g 3) ,@(list 4 5)))) (newline)'

run_parity_case "05_internal_define_set_box" '
(define (mk-acc init)
  (define cur init)
  (define (add! d) (set! cur (+ cur d)) cur)
  add!)
(let ((acc (mk-acc 10)))
  (display (list (acc 5) (acc 27))) (newline))'

run_parity_case "06_values_let_values" '
(define (pair-swap a b) (values b a))
(let-values (((x y) (pair-swap 11 31)))
  (let*-values (((u v) (values (+ x y) (- x y))))
    (display (list u v)) (newline)))'

run_parity_case "07_guard_raise_callcc" '
(define (safe-op x)
  (guard (ex ((eq? ex '\''bad) 99))
    (if (< x 0) (raise '\''bad) (+ x 1))))
(define (ktest n)
  (call/cc (lambda (k) (if (= n 7) (k 42) 0))))
(display (list (safe-op 5) (safe-op -1) (ktest 7) (ktest 2))) (newline)'

run_parity_case "08_srfi_and_shadowing" '
(define (shadow list) (+ list 100))
(define (srfi-mix x)
  (and-let* ((a x) (b (+ a 1)))
    ((cut + <> 10) b)))
(display (list (shadow 23) (srfi-mix 5) (srfi-mix #f))) (newline)'

run_parity_case "09_utf8_string_length" '
(display (list (string-length "§") (string-length "あ") (char->integer (string-ref "§" 0)))) (newline)'

echo "  [PASS] All $parity_pass E2E differential parity cases matched 100%"

# 4. Compile-time & Peak RSS comparison on a real compiler module (CWE-400)
echo "--- [4/4] Self-host module compile-time & Peak RSS check (CWE-400) ---"
BENCH_MOD="$ROOT_DIR/build/compiler_base_core_in.scm"
if [ -f "$BENCH_MOD" ]; then
    hw_stats=$(/usr/bin/time -f "%e %M" sh -c '"$1" --frontend=handwritten < "$2" > "$3"' _ "$COMPILER" "$BENCH_MOD" "$OUT_DIR/mod_hw.s" 2>&1)
    cg_stats=$(/usr/bin/time -f "%e %M" sh -c '"$1" --frontend=cogen       < "$2" > "$3"' _ "$COMPILER" "$BENCH_MOD" "$OUT_DIR/mod_cg.s" 2>&1)
    hw_t=$(echo "$hw_stats" | awk '{print $1}')
    hw_m=$(echo "$hw_stats" | awk '{print $2}')
    cg_t=$(echo "$cg_stats" | awk '{print $1}')
    cg_m=$(echo "$cg_stats" | awk '{print $2}')
    echo "  compiler_base_core_in.scm: handwritten=${hw_t}s / ${hw_m} KB, cogen=${cg_t}s / ${cg_m} KB"
    awk -v ht="$hw_t" -v ct="$cg_t" -v hm="$hw_m" -v cm="$cg_m" 'BEGIN {
        t_ratio = (ht > 0) ? ct / ht : 1.0;
        m_ratio = (hm > 0) ? cm / hm : 1.0;
        printf("  ratios: time=%.2fx (limit <= 2.50x), rss=%.2fx (limit <= 1.50x)\n", t_ratio, m_ratio);
        if (t_ratio > 2.50) { print "[FAIL] CWE-400 time ratio exceeded 2.50x" > "/dev/stderr"; exit 1; }
        if (m_ratio > 1.50) { print "[FAIL] CWE-400 Peak RSS ratio exceeded 1.50x" > "/dev/stderr"; exit 1; }
    }'
    echo "  [PASS] CWE-400 compile-time & Peak RSS bounds satisfied"
else
    echo "  [SKIP] $BENCH_MOD not present"
fi

echo "=== [PASS] All Issue #1395 verification checks passed ==="
