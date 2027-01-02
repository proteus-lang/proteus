;;; =======================================================================
;;; Test Suite: Direct Cogen --verify-oracle PEG Fuzzing, Shrinking &
;;;             DualSourceSpan Structured S-expr Diagnostics (#1364)
;;; =======================================================================

(test-begin "Direct Cogen Oracle PEG Fuzzing, Shrinking & DualSourceSpan (#1364)")

(define *t1364-grammar* "examples/dsl/mini_rules/rules.peg")
(define *t1364-interp*  "examples/dsl/mini_rules/rules_interp.scm")

(define (%t1364-all-parse? xs)
  (let loop ((rem xs))
    (cond
      ((null? rem) #t)
      ((and (string? (car rem))
            (> (string-length (car rem)) 0)
            (<= (string-length (car rem)) 512)
            (eq? (car (%cogen-host-parse-guest (car rem))) 'ok))
       (loop (cdr rem)))
      (else #f))))

(define (%t1364-has-arith-op? xs)
  (let loop ((rem xs))
    (if (null? rem)
        #f
        (let ((s (car rem)))
          (if (or (string-contains? s " + ") (string-contains? s " * "))
              #t
              (loop (cdr rem)))))))

(define (%t1364-env-weight env)
  (let loop ((xs env) (sum 0))
    (if (null? xs)
        sum
        (let ((v (cdar xs)))
          (loop (cdr xs) (+ sum (if (integer? v) (if (< v 0) (- 0 v) v) 0)))))))

(define (%t1364-ast-has-gt? node)
  (if (not (pair? node))
      #f
      (if (eq? (car node) '>)
          #t
          (let loop ((xs (cdr node)))
            (if (null? xs)
                #f
                (if (%t1364-ast-has-gt? (car xs))
                    #t
                    (loop (cdr xs))))))))

;;; -----------------------------------------------------------------------
;;; Group 1: Seeded Grammar Generation & src/peg/fuzzer.scm Hook Bridge
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Seeded Grammar Generation & PEG Fuzzer Hook ---\n")

(let* ((gtext (cogen-read-file-as-string *t1364-grammar*))
       (a (cogen-oracle-generate-from-grammar gtext 42 25))
       (b (cogen-oracle-generate-from-grammar gtext 42 25))
       (c (cogen-oracle-generate-from-grammar gtext 99 25)))
  (assert-equal "1.1 count matches requested" 25 (length a))
  (assert-equal "1.2 same seed produces identical expressions" a b)
  (assert-equal "1.3 different seed produces different expressions" #f (equal? a c))
  (assert-equal "1.4 all generated expressions parse cleanly within 512B" #t (%t1364-all-parse? a))
  (assert-equal "1.5 respects rules.peg (no arithmetic +/* ops)" #f (%t1364-has-arith-op? a)))

;; Hook bridge to full src/peg/fuzzer.scm AST min-height inverter
(let* ((mini-g (make-peg-grammar-def
                'mini_oracle
                (list (make-peg-rule-def
                       'expr
                       (make-peg-choice-expr
                        (list (make-peg-lit-expr "(status >= 500)")
                              (make-peg-lit-expr "(port == 22)")))
                       #f #f))
                '()))
       (heights (peg-compute-grammar-min-heights mini-g))
       (hook-called (cons 0 '())))
  (assert-equal "1.6 peg-compute-grammar-min-heights yields finite height"
                0 (cdr (assq 'expr heights)))
  (cogen-register-peg-fuzzer-hook!
   (lambda (gtext seed n max-depth max-len)
     (set-car! hook-called (+ (car hook-called) 1))
     (let ((rng (make-peg-rng seed)))
       (let loop ((i 0) (acc '()))
         (if (>= i n)
             (reverse acc)
             (loop (+ i 1)
                   (cons (peg-fuzz-generate mini-g 'expr rng 'valid max-depth 64) acc)))))))
  (let ((g1 (cogen-oracle-generate-from-grammar "" 136401 6))
        (g2 (cogen-oracle-generate-from-grammar "" 136401 6)))
    (assert-equal "1.7 hook was invoked" 2 (car hook-called))
    (assert-equal "1.8 fuzzer hook output deterministic" g1 g2)
    (assert-equal "1.9 fuzzer hook output parses cleanly" #t (%t1364-all-parse? g1)))
  (cogen-register-peg-fuzzer-hook! #f))

;;; -----------------------------------------------------------------------
;;; Group 2: Injected Fault Detection, Monotonic Shrinking & shrink.scm Hook
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Fault Detection, Monotonic Shrinking & Shrinker Hook ---\n")

(let* ((orig-ast '(if (and (> status 200) (== is_external 1)) 2 (or (> latency 50) (== port 22))))
       (orig-env '((status . 503) (is_external . 1) (latency . 443) (port . 80)))
       (fail-pred (lambda (a e)
                    (and (%t1364-ast-has-gt? a)
                         (let ((h (assq 'status e)))
                           (and h (> (cdr h) 100))))))
       (s1 (cogen-oracle-shrink-counterexample orig-ast orig-env fail-pred 128))
       (s2 (cogen-oracle-shrink-counterexample orig-ast orig-env fail-pred 128))
       (min-ast (cdr (assq 'ast s1)))
       (min-env (cdr (assq 'env s1)))
       (steps (cdr (assq 'steps s1))))
  (assert-equal "2.1 shrink preserves failing predicate" #t (fail-pred min-ast min-env))
  (assert-equal "2.2 AST size shrinks strictly" #t
                (< (cogen-oracle-ast-size min-ast) (cogen-oracle-ast-size orig-ast)))
  (assert-equal "2.3 env weight shrinks strictly" #t
                (< (%t1364-env-weight min-env) (%t1364-env-weight orig-env)))
  (assert-equal "2.4 shrink steps capped at 128" #t (and (>= steps 1) (<= steps 128)))
  (assert-equal "2.5 shrink is deterministic" s1 s2)
  (assert-equal "2.6 shrunk infix round-trips through parser" 'ok
                (car (%cogen-host-parse-guest (cdr (assq 'expr s1))))))

;; Hook bridge to lib/core/shrink.scm (shrink-failing-case)
(let* ((hook-hits (cons 0 '()))
       (orig-ast '(if (and (> x 10) (> y 20)) 2 0))
       (orig-env '((x . 500) (y . 400)))
       (fail-pred (lambda (a e)
                    (and (%t1364-ast-has-gt? a)
                         (let ((hx (assq 'x e)))
                           (and hx (> (cdr hx) 5)))))))
  (cogen-register-shrinker-hook!
   (lambda (ast env fpred cap)
     (set-car! hook-hits (+ (car hook-hits) 1))
     (let* ((x-val (cdr (assq 'x env)))
            (res (shrink-failing-case
                  x-val
                  (lambda (v) (fpred ast (list (cons 'x v) (cons 'y (cdr (assq 'y env))))))
                  (lambda (v) (integer? v))
                  cap))
            (min-x (car res))
            (steps (cadddr res)))
       (list (cons 'ast ast)
             (cons 'env (list (cons 'x min-x) (cons 'y (cdr (assq 'y env)))))
             (cons 'steps steps)))))
  (let* ((out (cogen-oracle-shrink-counterexample orig-ast orig-env fail-pred 64))
         (out-env (cdr (assq 'env out))))
    (assert-equal "2.7 shrinker hook invoked" 1 (car hook-hits))
    (assert-equal "2.8 shrinker hook reduced x monotonically" #t
                  (and (> (cdr (assq 'x out-env)) 5)
                       (< (cdr (assq 'x out-env)) 500)))
    (assert-equal "2.9 shrinker hook respects step cap" #t
                  (<= (cdr (assq 'steps out)) 64)))
  (cogen-register-shrinker-hook! #f))

;;; -----------------------------------------------------------------------
;;; Group 3: End-to-End Grammar Oracle & DualSourceSpan S-expr Diagnostic
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Grammar Oracle & DualSourceSpan S-expr Diagnostic ---\n")

(reset-diagnostic-state!)
(let ((orig-fmt (diagnostic-format-mode))
      (orig-sup (diagnostic-suppress-output?)))
  (set-diagnostic-format-mode! 'sexpr)
  (set-diagnostic-suppress-output! #t)

  ;; Clean run (no fault)
  (cogen-set-oracle-fault-hook! #f)
  (assert-equal "3.1 clean grammar oracle passes 30 cases"
                #t (cogen-run-grammar-oracle! *t1364-interp* *t1364-grammar* 42 30))

  ;; Fault-injected run: flip candidate whenever AST contains '>'
  (cogen-set-oracle-fault-hook!
   (lambda (ast spec-ast env ref-val cand-raw)
     (if (%t1364-ast-has-gt? ast) (+ cand-raw 1) cand-raw)))
  (let ((ok? (cogen-run-grammar-oracle! *t1364-interp* *t1364-grammar* 42 30)))
    (assert-equal "3.2 fault-injected grammar oracle detects mismatch" #f ok?)
    (let* ((diags (diagnostic-collected-list))
           (diag (if (pair? diags) (car diags) #f)))
      (assert-equal "3.3 emitted 1 diagnostic" 1 (length diags))
      (let* ((sexpr-str (format-diagnostic-sexpr diag))
             (form (read (open-input-string sexpr-str)))
             (code-f (assq 'code (cdr form)))
             (phase-f (assq 'phase (cdr form)))
             (dspan-f (assq 'dual-span (cdr form)))
             (cex-f (assq 'counterexample (cdr form)))
             (hint-f (assq 'fix-hint (cdr form))))
        (assert-equal "3.4 diagnostic head is diagnostic" 'diagnostic (car form))
        (assert-equal "3.5 code is AXIOM-ORACLE-MISMATCH" 'AXIOM-ORACLE-MISMATCH (cadr code-f))
        (assert-equal "3.6 phase is cogen-oracle" 'cogen-oracle (cadr phase-f))
        (assert-equal "3.7 dual-span has guest & interp file/line/col" #t
                      (and (pair? dspan-f)
                           (equal? *t1364-grammar* (cadr (assq 'guest-file (cdr dspan-f))))
                           (equal? *t1364-interp* (cadr (assq 'interp-file (cdr dspan-f))))
                           (>= (cadr (assq 'interp-line (cdr dspan-f))) 1)))
        (assert-equal "3.8 counterexample has required fields" #t
                      (and (pair? cex-f)
                           (pair? (assq 'guest-expr (cadr cex-f)))
                           (pair? (assq 'inputs (cadr cex-f)))
                           (pair? (assq 'reference-result (cadr cex-f)))
                           (pair? (assq 'candidate-result (cadr cex-f)))
                           (= 42 (cadr (assq 'seed (cadr cex-f))))
                           (pair? (assq 'shrink-steps (cadr cex-f)))))
        (assert-equal "3.9 fix-hint present" #t (pair? hint-f)))))

  (cogen-set-oracle-fault-hook! #f)
  (set-diagnostic-format-mode! orig-fmt)
  (set-diagnostic-suppress-output! orig-sup))

;;; -----------------------------------------------------------------------
;;; Group 4: CWE-20 & CWE-400 Fail-Closed Validation
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: CWE-20 / CWE-400 Fail-Closed Validation ---\n")

(assert-equal "4.1 valid seed positive" 42 (cogen-parse-oracle-seed-str "42"))
(assert-equal "4.2 valid seed negative" -7 (cogen-parse-oracle-seed-str "-7"))
(assert-equal "4.3 reject non-numeric seed" #f (cogen-parse-oracle-seed-str "abc"))
(assert-equal "4.4 reject empty seed" #f (cogen-parse-oracle-seed-str ""))
(assert-equal "4.5 reject float seed" #f (cogen-parse-oracle-seed-str "12.5"))
(assert-equal "4.6 reject oversized seed string" #f (cogen-parse-oracle-seed-str "123456789012345678901"))

(assert-equal "4.7 valid cases lower bound" 1 (cogen-parse-oracle-cases-str "1"))
(assert-equal "4.8 valid cases upper bound" 1000 (cogen-parse-oracle-cases-str "1000"))
(assert-equal "4.9 reject cases 0" #f (cogen-parse-oracle-cases-str "0"))
(assert-equal "4.10 reject cases 1001" #f (cogen-parse-oracle-cases-str "1001"))
(assert-equal "4.11 reject cases negative" #f (cogen-parse-oracle-cases-str "-5"))
(assert-equal "4.12 reject cases non-numeric" #f (cogen-parse-oracle-cases-str "ten"))

(assert-report)
