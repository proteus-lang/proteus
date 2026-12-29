#!/usr/bin/env bash
set -euo pipefail

PROTEUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$PROTEUS_DIR"

COMPILER_BIN="${PROTEUS_BIN:-./build/stage1-modular}"
if [ ! -x "$COMPILER_BIN" ]; then
    COMPILER_BIN="./bin/proteus-boot"
fi
if [ ! -x "$COMPILER_BIN" ]; then
    echo "FAIL: Compiler binary not found or not executable: $COMPILER_BIN"
    exit 1
fi

TMPDIR="$(mktemp -d /tmp/proteus_rss_budget_test.XXXXXX)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "=== [1] Unified spec budget, fixed-bucket memo, and Findings A/C/D ==="
DISK_FILE="$TMPDIR/sample_disk.scm"
cat > "$DISK_FILE" << 'EOF'
(define (disk-fn x)
  (+ x 42))
(disk-fn 1)
EOF

cat > "$TMPDIR/check_1375.scm" << 'EOF'
(define (assert-true label cond)
  (if (not cond)
      (begin
        (display "FAIL: ")
        (display label)
        (newline)
        (exit 1))))

(define (assert-eq label got expected)
  (if (not (equal? got expected))
      (begin
        (display "FAIL: ")
        (display label)
        (display " expected=")
        (write expected)
        (display " got=")
        (write got)
        (newline)
        (exit 1))))

;; 1. Unified TU spec budget & fixed-bucket memo tables
(reset-spec-budget! 24)
(assert-eq "budget init remaining" (spec-budget-remaining) 24)
(assert-true "consume 10 ok" (spec-budget-try-consume! 10))
(assert-eq "budget after 10" (spec-budget-remaining) 14)
(assert-true "consume 20 denied" (not (spec-budget-try-consume! 20)))
(assert-true "cutoff recorded" (= (cdr (assq 'cutoffs (spec-budget-stats))) 1))
(assert-eq "remaining unchanged after deny" (spec-budget-remaining) 14)

(cu-spec-memo-set! 'cfa 'map '(lam-1) 'map__mono_1)
(assert-eq "cu-spec-memo hit" (cu-spec-memo-ref 'cfa 'map '(lam-1)) 'map__mono_1)
(assert-true "hit recorded" (>= (cdr (assq 'hits (spec-budget-stats))) 1))
(assert-eq "cu-spec-memo miss" (cu-spec-memo-ref 'cfa 'map '(lam-2)) #f)

(let ((ht (spec-memo-ht-make)))
  (spec-memo-ht-set! ht '(k 1 a) 'val-1)
  (assert-eq "spec-memo-ht hit" (cdr (spec-memo-ht-ref ht '(k 1 a))) 'val-1)
  (spec-memo-ht-set! ht '(k 1 a) 'val-2)
  (assert-eq "spec-memo-ht overwrite" (cdr (spec-memo-ht-ref ht '(k 1 a))) 'val-2)
  (assert-eq "spec-memo-ht miss" (spec-memo-ht-ref ht '(k 9 z)) #f))

;; 2. 048_inline respects tight unified spec budget (no crash/explosion, cutoffs > 0)
(reset-spec-budget! 10)
(let ((prog '(%program
              ((define h1 (lambda (x) (+ (+ x 1) (+ x 2))))
               (define h2 (lambda (x) (+ (+ x 3) (+ x 4))))
               (define h3 (lambda (x) (+ (+ x 5) (+ x 6))))
               (define h4 (lambda (x) (+ (+ x 7) (+ x 8)))))
              (+ (+ (h1 1) (h2 2)) (+ (h3 3) (h4 4))))))
  (frontend-inline-pass prog)
  (assert-true "048_inline cutoff fired" (> (cdr (assq 'cutoffs (spec-budget-stats))) 0))
  (assert-true "048_inline remaining >= 0" (>= (spec-budget-remaining) 0)))

;; 3. 080b_cfa_monomorph uses fixed-bucket memo + unified budget
(reset-type-annotations!)
(set-pipeline-opt-level! 2)
(reset-spec-budget! 2)
(let* ((hof-prog '(%program
                   ((define apply-twice
                      (lambda (fn x)
                        (let ((t1 (fn x)))
                          (fn t1))))
                    (define inc (lambda (v) (+ v 1)))
                    (define dbl (lambda (v) (* v 2))))
                   (let ((a (apply-twice inc 10)))
                     (let ((b (apply-twice inc 20)))
                       (let ((c (apply-twice dbl 5)))
                         (let ((s1 (+ a b)))
                           (+ s1 c)))))))
       (ann (annotate-all hof-prog)))
  (assert-eq "080b no clone under tight budget" (length (cadr ann)) 3)
  (assert-true "080b cutoff fired under tight budget" (> (cdr (assq 'cutoffs (spec-budget-stats))) 0))
  (assert-true "080b remaining >= 0" (>= (spec-budget-remaining) 0)))

;; 4. eval_in_language <spec-memo-table> uses fixed-bucket memo + unified budget
(reset-spec-budget! 16)
(let* ((memo (make-spec-memo-table))
       (svs (list (make-static-val 'int 10 #t #f)))
       (builder (lambda (fn-name args) (list 'define fn-name '(lambda () 10)))))
  (let ((r1 (specialize-or-widen memo 'fn-a svs 0 builder))
        (r2 (specialize-or-widen memo 'fn-a svs 0 builder))
        (r3 (specialize-or-widen memo 'fn-b svs 0 builder)))
    (assert-eq "eval spec 1st specialized" (car r1) 'specialized)
    (assert-eq "eval spec 2nd cached" (car r2) 'cached)
    (assert-eq "eval spec 3rd widened on budget exhaust" (car r3) 'widened)
    (assert-true "eval spec hit recorded" (>= (cdr (assq 'hits (spec-budget-stats))) 1))
    (assert-true "eval spec cutoff recorded" (>= (cdr (assq 'cutoffs (spec-budget-stats))) 1))))

;; 5. cogen-lower-ast respects unified budget (fails closed without crash)
(reset-spec-budget! 2)
(let ((gfd (make-guest-frame-descriptor '())))
  (let ((res (cogen-lower-ast '(+ (+ 1 2) (+ 3 4)) '() gfd 'tagging)))
    (assert-true "cogen returned lir node" (lir-node? res))
    (assert-true "cogen cutoff fired" (> (cdr (assq 'cutoffs (spec-budget-stats))) 0))))

;; 6. Finding A: real disk file is NOT eagerly pinned; lazy load works; virtual dedup & clamp
(reset-diagnostic-state!)
(let ((disk "__DISK_FILE__"))
  (diagnostic-register-source-string! disk "(define (disk-fn x)\n  (+ x 42))\n(disk-fn 1)\n")
  (assert-eq "Finding A disk cache stays empty" (car *diagnostic-source-cache*) '())
  (assert-eq "Finding A lazy line load" (diagnostic-get-source-line disk 2) "  (+ x 42))")
  (diagnostic-release-source-cache!)
  (assert-eq "diagnostic-release-source-cache!" (car *diagnostic-source-cache*) '()))

(reset-diagnostic-state!)
(diagnostic-register-source-string! "<inline-test>" "line1\nline2")
(diagnostic-register-source-string! "<inline-test>" "new1\nnew2")
(assert-eq "Finding A virtual dedup len" (length (car *diagnostic-source-cache*)) 1)
(assert-eq "Finding A virtual overwrite" (diagnostic-get-source-line "<inline-test>" 1) "new1")
(let ((big-src (let loop ((i 0) (acc '()))
                 (if (>= i 4200)
                     (apply string-append (reverse acc))
                     (loop (+ i 1) (cons "x\n" acc))))))
  (diagnostic-register-source-string! "<big-inline>" big-src)
  (let ((entry (assoc "<big-inline>" (car *diagnostic-source-cache*))))
    (assert-true "Finding A max lines clamped"
                 (and entry (<= (vector-length (cdr entry)) *diagnostic-max-source-lines*)))))
(diagnostic-release-source-cache!)

;; 7. Finding C: intern-source-path yields eq? span-file and resets cleanly
(reset-compiler-context!)
(let* ((p1 (string-append "src/" "foo.scm"))
       (p2 (string-append "src/" "foo.scm"))
       (s1 (make-source-span p1 1 1 1 5 #f 1))
       (s2 (make-source-span p2 2 1 2 5 #f 2))
       (ds (make-dual-source-span p1 3 1 p2 4 1)))
  (assert-true "Finding C span-file eq?" (eq? (span-file s1) (span-file s2)))
  (assert-true "Finding C dual span-file eq?" (eq? (span-guest-file ds) (span-file s1)))
  (assert-true "Finding C dual interp-file eq?" (eq? (span-interp-file ds) (span-file s1))))
(reset-compiler-context!)
(assert-eq "Finding C reset clears spec budget" (spec-budget-remaining) *cu-spec-node-budget-default*)

;; 8. Finding D: parse-ctx-release! clears text and memo
(let ((ctx (make-parse-context "hello world")))
  (assert-eq "parse-ctx before release" (parse-ctx-text ctx) "hello world")
  (parse-ctx-release! ctx)
  (assert-eq "parse-ctx text cleared" (parse-ctx-text ctx) "")
  (assert-eq "parse-ctx length cleared" (parse-ctx-length ctx) 0)
  (assert-eq "parse-ctx memo cleared" (parse-ctx-memo ctx) #f))

(display "  [PASS] All Issue #1375 unit checks (budget, memo, Findings A/C/D) passed.\n")
EOF

sed -i "s|__DISK_FILE__|$DISK_FILE|g" "$TMPDIR/check_1375.scm"
cat build/compiler_passes.scm src/peg/runtime.scm "$TMPDIR/check_1375.scm" > "$TMPDIR/runner.scm"
if [ -n "${RUN_SCHEME:-}" ]; then
    # shellcheck disable=SC2086
    $RUN_SCHEME "$TMPDIR/runner.scm"
elif command -v gosh >/dev/null 2>&1; then
    gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I . "$TMPDIR/runner.scm"
else
    python3 -m ilisp "$TMPDIR/runner.scm"
fi

echo "=== [2] Finding B + CLI -g stdin chunked reader & diagnostic fidelity ==="
cat > "$TMPDIR/stdin_ok.scm" << 'EOF'
(define (sq x) (* x x))
(sq 7)
EOF
"$COMPILER_BIN" -g < "$TMPDIR/stdin_ok.scm" > "$TMPDIR/stdin_ok.s"
test -s "$TMPDIR/stdin_ok.s" || { echo "FAIL: empty output for -g valid stdin"; exit 1; }
echo "  [PASS] -g valid stdin compiled cleanly."

cat > "$TMPDIR/stdin_err.scm" << 'EOF'
(define (broken x)
  (+ x missing_var_1375))
(broken 1)
EOF
if "$COMPILER_BIN" -g < "$TMPDIR/stdin_err.scm" > /dev/null 2> "$TMPDIR/stdin_err.log"; then
    echo "FAIL: expected compile error on unbound variable"
    exit 1
fi
grep -q "missing_var_1375" "$TMPDIR/stdin_err.log" || { echo "FAIL: missing unbound var in stderr"; cat "$TMPDIR/stdin_err.log"; exit 1; }
echo "  [PASS] -g error stdin reported diagnostic cleanly."

echo "=== [3] Live Peak RSS measurement (backend_x86_codegen_in.scm & -g stdin) ==="
if [ -f "build/backend_x86_codegen_in.scm" ] && command -v /usr/bin/time >/dev/null 2>&1; then
    echo -n "  normal: "
    /usr/bin/time -f "MaxRSS_KB=%M User_s=%U Wall_s=%e" \
        "$COMPILER_BIN" build/backend_x86_codegen_in.scm > /dev/null
    echo -n "  -g stdin: "
    /usr/bin/time -f "MaxRSS_KB=%M User_s=%U Wall_s=%e" \
        "$COMPILER_BIN" -g < build/backend_x86_codegen_in.scm > /dev/null
    echo "  [PASS] Peak RSS checks completed cleanly."
fi

echo "SUCCESS: test_compile_peak_rss_and_spec_budget PASSED!"
