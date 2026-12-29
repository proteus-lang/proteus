#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$ROOT_DIR/build/tests/test_opt_o3_e2e_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ -n "${PROTEUS_COMPILER_CMD:-}" ]; then
  COMP="$PROTEUS_COMPILER_CMD"
elif [ -x "$ROOT_DIR/build/proteus-modular" ]; then
  COMP="$ROOT_DIR/build/proteus-modular"
else
  COMP="$ROOT_DIR/bin/proteus-boot"
fi

echo "=== Optimization Phase O3 E2E: FBIP Drop-Reuse, Scoped Region Rewind & GC Stress (#1299) ==="
echo "  Compiler: $COMP"

extract_alloc_bytes() {
  local stats_line="$1"
  python3 - "$stats_line" <<'PY'
import re, sys
s = sys.argv[1]
m = re.search(r"Alloc:\s*(\d+)\s*bytes", s)
print(m.group(1) if m else "MISSING")
PY
}

compile_and_run_x86() {
  local name="$1" opt="$2" src="$3" env_vars="$4" with_macros="${5:-0}"
  local sfile="$TMP_DIR/${name}_${opt}.s"
  local ofile="$TMP_DIR/${name}_${opt}.o"
  local bfile="$TMP_DIR/${name}_${opt}"
  {
    echo "$opt"
    if [ "$with_macros" = "1" ]; then
      echo '(!allow-extern #t)'
      cat "$ROOT_DIR/lib/core/stdlib_macros.scm" "$ROOT_DIR/lib/core/continuation.scm" "$ROOT_DIR/lib/core/exception.scm" "$src"
    else
      cat "$src"
    fi
    echo "(main)"
  } > "$TMP_DIR/${name}_${opt}.scm"
  "$COMP" "$TMP_DIR/${name}_${opt}.scm" > "$sfile"
  as --64 "$sfile" -o "$ofile"
  ld -m elf_x86_64 -static --gc-sections "$ofile" "$ROOT_DIR/build/proteus_stdlib_gc.o" -o "$bfile"
  if [ -n "$env_vars" ]; then
    env $env_vars "$bfile"
  else
    "$bfile"
  fi
}

# Measure fixed runtime startup allocation baseline (empty (main) returning 0)
cat <<'EOF' > "$TMP_DIR/bench_base.scm"
(define (main) 0)
EOF
OUT_BASE="$(compile_and_run_x86 base -O2 "$TMP_DIR/bench_base.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1" 2>&1)"
STATS_BASE="$(echo "$OUT_BASE" | grep '^\[PROTEUS GC STATS\]' | tail -n 1)"
ALLOC_BASE="$(extract_alloc_bytes "$STATS_BASE")"
echo "  [STARTUP-BASE] alloc=${ALLOC_BASE}B | $STATS_BASE"

# -----------------------------------------------------------------------
# 1. Bench 1: FBIP Drop-Reuse Pair Loop (50,000 iterations)
# -----------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/bench_fbip.scm"
(define (transform-pair-chain n)
  (let loop ((i 0) (p (cons 0 1)))
    (if (= i n)
        (+ (car p) (cdr p))
        (loop (+ i 1) (cons (+ (car p) 1) (+ (cdr p) 2))))))

(define (main)
  (transform-pair-chain 50000))
EOF

OUT_FBIP_O2="$(compile_and_run_x86 fbip -O2 "$TMP_DIR/bench_fbip.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1" 2>&1)"
OUT_FBIP_O3="$(compile_and_run_x86 fbip -O3 "$TMP_DIR/bench_fbip.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1" 2>&1)"
RES_FBIP_O2="$(echo "$OUT_FBIP_O2" | grep -v '^\[PROTEUS GC STATS\]' | tail -n 1)"
RES_FBIP_O3="$(echo "$OUT_FBIP_O3" | grep -v '^\[PROTEUS GC STATS\]' | tail -n 1)"
STATS_FBIP_O2="$(echo "$OUT_FBIP_O2" | grep '^\[PROTEUS GC STATS\]' | tail -n 1)"
STATS_FBIP_O3="$(echo "$OUT_FBIP_O3" | grep '^\[PROTEUS GC STATS\]' | tail -n 1)"
ALLOC_FBIP_O2="$(extract_alloc_bytes "$STATS_FBIP_O2")"
ALLOC_FBIP_O3="$(extract_alloc_bytes "$STATS_FBIP_O3")"
echo "  [FBIP-O2] result=$RES_FBIP_O2 alloc=${ALLOC_FBIP_O2}B | $STATS_FBIP_O2"
echo "  [FBIP-O3] result=$RES_FBIP_O3 alloc=${ALLOC_FBIP_O3}B | $STATS_FBIP_O3"
test "$RES_FBIP_O2" = "150001"
test "$RES_FBIP_O3" = "150001"
python3 - "$ALLOC_BASE" "$ALLOC_FBIP_O2" "$ALLOC_FBIP_O3" <<'PY'
import sys
base, a2, a3 = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
w2, w3 = max(0, a2 - base), max(0, a3 - base)
tot_pct = 100.0 * (a2 - a3) / a2 if a2 > 0 else 0.0
wrk_pct = 100.0 * (w2 - w3) / w2 if w2 > 0 else 0.0
print(f"  [PASS] FBIP total alloc: {a2} B -> {a3} B ({tot_pct:.1f}% reduction)")
print(f"  [PASS] FBIP workload alloc (net of {base} B startup): {w2} B -> {w3} B ({wrk_pct:.3f}% reduction)")
assert w2 > 0 and w3 * 5 <= w2, f"expected >= 80% workload alloc reduction for FBIP, got {w2} -> {w3} ({wrk_pct:.1f}%)"
PY

# -----------------------------------------------------------------------
# 2. Bench 2: Scoped Region Rewind Tree & List Build-and-Fold (500 iters)
# -----------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/bench_region.scm"
(define (build-tree depth seed)
  (if (<= depth 0)
      seed
      (cons (build-tree (- depth 1) (+ seed 1))
            (build-tree (- depth 1) (+ seed 2)))))

(define (sum-tree t)
  (if (pair? t)
      (+ (sum-tree (car t)) (sum-tree (cdr t)))
      t))

(define (build-range n acc)
  (if (<= n 0)
      acc
      (build-range (- n 1) (cons n acc))))

(define (sum-list xs acc)
  (if (null? xs)
      acc
      (sum-list (cdr xs) (+ acc (car xs)))))

(define (run-region-bench iters)
  (let loop ((i 0) (acc 0))
    (if (= i iters)
        acc
        (let ((s1 (let ((t (build-tree 5 i))) (sum-tree t))))
          (let ((s2 (let ((xs (build-range 20 '()))) (sum-list xs 0))))
            (loop (+ i 1) (+ acc (+ s1 s2))))))))

(define (main)
  (run-region-bench 500))
EOF

OUT_REG_O2="$(compile_and_run_x86 region -O2 "$TMP_DIR/bench_region.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1" 2>&1)"
OUT_REG_O3="$(compile_and_run_x86 region -O3 "$TMP_DIR/bench_region.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1" 2>&1)"
RES_REG_O2="$(echo "$OUT_REG_O2" | grep -v '^\[PROTEUS GC STATS\]' | tail -n 1)"
RES_REG_O3="$(echo "$OUT_REG_O3" | grep -v '^\[PROTEUS GC STATS\]' | tail -n 1)"
STATS_REG_O2="$(echo "$OUT_REG_O2" | grep '^\[PROTEUS GC STATS\]' | tail -n 1)"
STATS_REG_O3="$(echo "$OUT_REG_O3" | grep '^\[PROTEUS GC STATS\]' | tail -n 1)"
ALLOC_REG_O2="$(extract_alloc_bytes "$STATS_REG_O2")"
ALLOC_REG_O3="$(extract_alloc_bytes "$STATS_REG_O3")"
echo "  [REG-O2] result=$RES_REG_O2 alloc=${ALLOC_REG_O2}B | $STATS_REG_O2"
echo "  [REG-O3] result=$RES_REG_O3 alloc=${ALLOC_REG_O3}B | $STATS_REG_O3"
test "$RES_REG_O2" = "$RES_REG_O3"
python3 - "$ALLOC_BASE" "$ALLOC_REG_O2" "$ALLOC_REG_O3" <<'PY'
import sys
base, a2, a3 = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
w2, w3 = max(0, a2 - base), max(0, a3 - base)
tot_pct = 100.0 * (a2 - a3) / a2 if a2 > 0 else 0.0
wrk_pct = 100.0 * (w2 - w3) / w2 if w2 > 0 else 0.0
print(f"  [PASS] Region-rewind total alloc: {a2} B -> {a3} B ({tot_pct:.1f}% reduction)")
print(f"  [PASS] Region-rewind workload alloc (net of {base} B startup): {w2} B -> {w3} B ({wrk_pct:.3f}% reduction)")
assert w2 > 0 and w3 * 5 <= w2, f"expected >= 80% workload alloc reduction for region-rewind, got {w2} -> {w3} ({wrk_pct:.1f}%)"
PY

# -----------------------------------------------------------------------
# 3. Stress Test: PROTEUS_GC_STRESS=1 on Native x86-64 AND Portable C (-O3)
#    Includes mature->nursery child allocation in FBIP + region rewind
# -----------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/stress_o3.scm"
(define (build-tree depth seed)
  (if (<= depth 0)
      seed
      (cons (build-tree (- depth 1) (+ seed 1))
            (build-tree (- depth 1) (+ seed 2)))))

(define (sum-tree t)
  (if (pair? t)
      (+ (sum-tree (car t)) (sum-tree (cdr t)))
      t))

(define (fbip-with-child-alloc n)
  (let loop ((i 0) (p (cons 0 1)))
    (if (= i n)
        (+ (car (car p)) (cdr p))
        (let ((child (cons i (+ i 1))))
          (loop (+ i 1) (cons child (+ (cdr p) 1)))))))

(define (region-under-gc iters)
  (let loop ((i 0) (acc 0))
    (if (= i iters)
        acc
        (let ((s (let ((t (build-tree 4 i))) (sum-tree t))))
          (loop (+ i 1) (+ acc s))))))

(define (main)
  (+ (fbip-with-child-alloc 200)
     (region-under-gc 50)))
EOF

EXP_STRESS="$(compile_and_run_x86 stress_o2 -O2 "$TMP_DIR/stress_o3.scm" "PROTEUS_PRINT_RESULT=1")"
GOT_STRESS_X86="$(compile_and_run_x86 stress_o3 -O3 "$TMP_DIR/stress_o3.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STRESS=1")"
echo "  [STRESS x86-64] -O2=$EXP_STRESS -O3(GC_STRESS)=$GOT_STRESS_X86"
test "$EXP_STRESS" = "$GOT_STRESS_X86"

# Portable C backend with -O3 and PROTEUS_GC_STRESS=1
{
  echo '(!target c)'
  echo '-O3'
  cat "$ROOT_DIR/lib/core/list.scm" "$ROOT_DIR/lib/core/char.scm" "$ROOT_DIR/lib/core/string.scm" "$ROOT_DIR/lib/core/vector.scm" "$TMP_DIR/stress_o3.scm"
  echo '(main)'
} > "$TMP_DIR/stress_o3_c.scm"
"$COMP" "$TMP_DIR/stress_o3_c.scm" > "$TMP_DIR/stress_o3_c.c"
${CC:-gcc} -O2 -w "$TMP_DIR/stress_o3_c.c" -o "$TMP_DIR/stress_o3_c"
GOT_STRESS_C="$(PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STRESS=1 "$TMP_DIR/stress_o3_c")"
echo "  [STRESS C]      -O3(GC_STRESS)=$GOT_STRESS_C"
test "$EXP_STRESS" = "$GOT_STRESS_C"
echo "  [PASS] PROTEUS_GC_STRESS=1 parity on Native x86-64 and Portable C under -O3"

# -----------------------------------------------------------------------
# 4. Adversarial Hazard Tests under -O3 + PROTEUS_GC_STRESS=1
#    (call/cc multi-shot re-entry, dynamic-wind, exception unwind, alias/mutation)
# -----------------------------------------------------------------------
cat <<'EOF' > "$TMP_DIR/adversarial_o3.scm"
(define (test-callcc)
  (let ((saved #f)
        (count 0)
        (p (cons 10 20)))
    (let ((v (call/cc (lambda (k)
                        (set! saved k)
                        (+ (car p) (cdr p))))))
      (set! count (+ count 1))
      (if (< count 3)
          (saved (+ v (car p)))
          (+ v (cdr p))))))

(define (test-dynwind)
  (let ((log 0)
        (p (cons 3 7)))
    (call/cc
     (lambda (esc)
       (dynamic-wind
         (lambda () (set! log (+ log 1)))
         (lambda () (let ((q (cons (car p) (cdr p))))
                      (esc (+ (+ (car q) (cdr q)) log))))
         (lambda () (set! log (+ log 100))))))
    (+ log (+ (car p) (cdr p)))))

(define (test-exc)
  (let ((p (cons 40 2)))
    (with-exception-handler
      (lambda (e) (+ e (+ (car p) (cdr p))))
      (lambda ()
        (let ((q (cons 100 200)))
          (raise (+ (car q) 5)))))))

(define (test-alias-mut)
  (let ((p (cons 1 2)))
    (let ((alias p))
      (set-car! alias 77)
      (+ (car p) (cdr alias)))))

(define (main)
  (+ (+ (test-callcc) (test-dynwind))
     (+ (test-exc) (test-alias-mut))))
EOF

EXP_ADV="$(compile_and_run_x86 adv_o2 -O2 "$TMP_DIR/adversarial_o3.scm" "PROTEUS_PRINT_RESULT=1" 1)"
GOT_ADV="$(compile_and_run_x86 adv_o3 -O3 "$TMP_DIR/adversarial_o3.scm" "PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STRESS=1" 1)"
echo "  [ADVERSARIAL] -O2=$EXP_ADV -O3(GC_STRESS)=$GOT_ADV"
test "$EXP_ADV" = "$GOT_ADV"
echo "  [PASS] Adversarial call/cc, dynamic-wind, exception & alias/mutation tests passed under -O3 + PROTEUS_GC_STRESS=1"
echo "=== [PASS] Optimization Phase O3 E2E Suite ALL PASSED ==="
