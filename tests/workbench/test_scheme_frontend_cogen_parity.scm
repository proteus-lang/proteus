;;; =======================================================================
;;; Issue #1395: Second-Futamura Derived Scheme Frontend Parity & Security Test
;;; Verifies:
;;;   Group 1: futamura-second-projection 'scheme-frontend derivation,
;;;            Tower Collapse (verify-residual-anf-conformance), and R7RS +
;;;            Proteus self-host constructs lowering.
;;;   Group 2: Now vs Later SSOT equivalence across core R7RS constructs.
;;;   Group 3: Deterministic output identity (repeated runs equal?).
;;;   Group 4: CWE-94 CSP rejection, CWE-20 invalid frontend mode rejection,
;;;            and CWE-400 depth/fuel limit Fail-Closed enforcement.
;;;   Group 5: Pass Manager pipeline dispatch & prerequisite satisfaction.
;;; =======================================================================

(define *fe-test-pass* (cons 0 '()))
(define *fe-test-fail* (cons 0 '()))

(define (fe-assert! name cond-val detail)
  (if cond-val
      (begin
        (set-car! *fe-test-pass* (+ (car *fe-test-pass*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (set-car! *fe-test-fail* (+ (car *fe-test-fail*) 1))
        (display "  [FAIL] ")
        (display name)
        (display " -- ")
        (write detail)
        (newline))))

(define (fe-assert-raises! name thunk)
  (let ((raised? (guard (ex (else #t))
                   (thunk)
                   #f)))
    (fe-assert! name raised? (list 'expected-error raised?))))

;; Register hooks (same as driver.scm startup)
(register-cogen-scheme-frontend-hook! cogen-scheme-frontend-compile-unit)
(register-scheme-fe-syntax-step-hook! scheme-fe-expand-extended-head)

(display "=== Test Suite: Second-Futamura Derived Scheme Frontend (Issue #1395) ===\n")

;;; -----------------------------------------------------------------------
;;; Group 1: Derivation & Tower Collapse across R7RS + Proteus Self-Host Forms
;;; -----------------------------------------------------------------------
(display "--- Group 1: derive-scheme-frontend-compiler & Tower Collapse ---\n")

(let ((fe-comp (futamura-second-projection #f 'scheme-frontend)))
  (fe-assert! "1.0 futamura-second-projection returns procedure"
              (procedure? fe-comp)
              fe-comp)

  (let ((check-unit
         (lambda (label forms)
           (let ((anf (fe-comp forms)))
             (fe-assert! (string-append label " (pair/program)")
                         (and (pair? anf) (eq? (car anf) '%program))
                         anf)
             (fe-assert! (string-append label " (Tower Collapse)")
                         (verify-residual-anf-conformance anf)
                         anf)
             anf))))

    (check-unit "1.1 top-level define & arithmetic"
                '((define (add2 a b) (+ a b))
                  (add2 20 22)))

    (check-unit "1.2 parallel let shadowing"
                '((define (swap-pair x y)
                    (let ((x y) (y x))
                      (list x y)))
                  (swap-pair 1 2)))

    (check-unit "1.3 let*, letrec & named let"
                '((define (fact n)
                    (let loop ((k n) (acc 1))
                      (if (= k 0) acc (loop (- k 1) (* acc k)))))
                  (define (mutual n)
                    (letrec ((ev (lambda (x) (if (= x 0) #t (od (- x 1)))))
                             (od (lambda (x) (if (= x 0) #f (ev (- x 1))))))
                      (ev n)))
                  (let* ((a 3) (b (+ a 2)))
                    (if (mutual 4) (fact b) 0))))

    (check-unit "1.4 cond (incl. =>), case, and, or, when, unless"
                '((define (classify x)
                    (cond
                      ((assq x '((a . 1) (b . 2))) => cdr)
                      (else
                       (case x
                         ((c d) (if (and #t (or #f 9)) 9 0))
                         (else (begin (when (> 2 1) 1) (unless #t 2) 0))))))
                  (classify 'b)))

    (check-unit "1.5 do, quasiquote, case-lambda, rest-arg lambda"
                '((define f
                    (case-lambda
                      (() 0)
                      ((x) x)
                      ((x . xs) (+ x (length xs)))))
                  (define (mk-list a b) `(start ,a ,@b end))
                  (define (sum-to n)
                    (do ((i 0 (+ i 1))
                         (acc 0 (+ acc i)))
                        ((= i n) acc)))
                  (cons (sum-to 10) (mk-list (f 1 2 3) '(4 5)))))

    (check-unit "1.6 internal define, set! boxing, values & let-values"
                '((define (make-counter init)
                    (define n init)
                    (define (inc! d) (set! n (+ n d)) n)
                    inc!)
                  (define (mv-test x)
                    (let-values (((a b) (values (+ x 1) (+ x 2))))
                      (let*-values (((c d) (values (* a 2) (* b 3))))
                        (+ c d))))
                  (let ((c (make-counter 10)))
                    (+ (c 5) (mv-test 3)))))

    (check-unit "1.7 guard/raise, with-exception-handler, call/cc"
                '((define (safe-div a b)
                    (guard (ex ((eq? ex 'div0) -1))
                      (if (= b 0) (raise 'div0) (quotient a b))))
                  (define (esc x)
                    (call/cc (lambda (k) (if (> x 0) (k 42) 0))))
                  (+ (safe-div 10 0) (esc 5))))

    (check-unit "1.8 parameterize, delay/delay-force, cut/cute, and-let*"
                '((define p (make-parameter 10))
                  (define (param-test)
                    (parameterize ((p 42)) (p)))
                  (define (lazy-test)
                    (let ((pr (delay (+ 20 22))))
                      (delay-force pr)))
                  (define (srfi-test x)
                    (and-let* ((a x) (b (+ a 1)))
                      ((cut + <> 10) b)))
                  (list (param-test) (lazy-test) (srfi-test 5))))

    (check-unit "1.9 low-level compiler forms (%proof-seal, %call-foreign, declare)"
                '((define (fast-inc x)
                    (declare (no-safepoints))
                    (+ x 1))
                  (define (foreign-wrap x)
                    (%call-foreign 'sym x))
                  (fast-inc 41)))

    (check-unit "1.10 local variable shadowing list/format/vector does not mis-expand"
                '((define (shadow-test list vector format)
                    (list (vector 1) (format 2)))
                  (shadow-test (lambda (a b) (+ a b))
                               (lambda (x) (+ x 10))
                               (lambda (y) (+ y 20)))))))

;;; -----------------------------------------------------------------------
;;; Group 2: Now vs Later SSOT Equivalence
;;; -----------------------------------------------------------------------
(display "--- Group 2: Now vs Later SSOT Equivalence ---\n")

(let ((check-now-later
       (lambda (label expr)
         (let* ((now-sv (eval-in-stage (make-now-dict) '() expr 50000 256))
                (later-sv (eval-in-stage (make-later-dict) '() expr 50000 256)))
           (fe-assert! (string-append label " (Now ok)")
                       (and (stage-val? now-sv) (not (stage-csp-error? now-sv)))
                       now-sv)
           (fe-assert! (string-append label " (Later ok)")
                       (and (stage-val? later-sv) (not (stage-csp-error? later-sv)))
                       later-sv)
           (let* ((res-expr (stage-sv->residual-expr (make-later-dict) later-sv))
                  (re-now (eval-in-stage (make-now-dict) '() res-expr 50000 256)))
             (fe-assert! (string-append label " (Now == eval(Later))")
                         (and (stage-val? re-now)
                              (equal? (stage-val-payload now-sv) (stage-val-payload re-now)))
                         (list 'now (stage-val-payload now-sv) 're-now re-now 'res res-expr)))))))

  (check-now-later "2.1 parallel let swap"
                   '(let ((x 1) (y 2))
                      (let ((x y) (y x))
                        (cons x y))))
  (check-now-later "2.2 cond arrow =>"
                   '(cond ((+ 20 22) => (lambda (v) (+ v 0))) (else -1)))
  (check-now-later "2.3 when & unless"
                   '(let ((a 5))
                      (if (when (> a 0) #t)
                          (unless (< a 0) 42)
                          0)))
  (check-now-later "2.4 letrec mutual recursion"
                   '(letrec ((even? (lambda (n) (if (= n 0) #t (odd? (- n 1)))))
                             (odd? (lambda (n) (if (= n 0) #f (even? (- n 1))))))
                      (even? 6)))
  (check-now-later "2.5 values & call-with-values"
                   '(call-with-values
                      (lambda () (values 17 25))
                      (lambda (a b) (+ a b)))))

;;; -----------------------------------------------------------------------
;;; Group 3: Deterministic Bit-Identical Output
;;; -----------------------------------------------------------------------
(display "--- Group 3: Deterministic Compilation-Unit Output ---\n")

(let* ((sample '((define (fib n)
                   (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
                 (define (run-it k)
                   (let* ((a (+ k 1))
                          (b (cond ((> a 0) => (lambda (x) x)) (else #f))))
                     (if b (fib a) 0)))
                 (run-it 6)))
       (fe-comp (futamura-second-projection #f 'scheme-frontend))
       (out1 (fe-comp sample))
       (out2 (fe-comp sample)))
  (fe-assert! "3.1 repeated runs produce equal? L_anf ASTs"
              (equal? out1 out2)
              (list 'diff out1 out2)))

;;; -----------------------------------------------------------------------
;;; Group 4: Security & Resource Guards (CWE-20, CWE-94, CWE-400)
;;; -----------------------------------------------------------------------
(display "--- Group 4: CWE-20 / CWE-94 / CWE-400 Fail-Closed Guards ---\n")

;; CWE-20: invalid frontend mode strings (symbol rejection checked via CLI subprocess in .sh)
(fe-assert! "4.1 parse-frontend-mode-str rejects bogus"
            (and (eq? (parse-frontend-mode-str "handwritten") 'handwritten)
                 (eq? (parse-frontend-mode-str "cogen") 'cogen)
                 (not (parse-frontend-mode-str "bogus"))
                 (not (parse-frontend-mode-str "")))
            'parse-frontend-mode-str)

;; CWE-94: unsafe CSP lifting (host procedure / mutable box)
(let* ((later-d (make-later-dict))
       (proc-err (stage-lift-val later-d (lambda (x) x) #f))
       (box-err (stage-lift-val later-d (list '%box 42) #f)))
  (fe-assert! "4.3 CWE-94 rejects raw host procedure lift"
              (stage-csp-error? proc-err)
              proc-err)
  (fe-assert! "4.4 CWE-94 rejects raw mutable box lift"
              (stage-csp-error? box-err)
              box-err))

;; CWE-400: depth limit & fuel exhaustion return structured CSP errors (fail-closed)
(let ((prev-fe (car *scheme-frontend-lowering-active*)))
  (set-car! *scheme-frontend-lowering-active* #t)
  (let ((depth-err (eval-in-stage (make-later-dict) '()
                                  '(+ 1 (+ 1 (+ 1 (+ 1 (+ 1 (+ 1 1))))))
                                  1000 3))
        (fuel-err (eval-in-stage (make-later-dict) '()
                                 '(+ 1 (+ 1 (+ 1 (+ 1 1))))
                                 2 100)))
    (set-car! *scheme-frontend-lowering-active* prev-fe)
    (fe-assert! "4.5 CWE-400 depth limit fails closed"
                (and (stage-csp-error? depth-err)
                     (eq? (stage-csp-error-reason depth-err) 'ctfe-depth-overflow))
                depth-err)
    (fe-assert! "4.6 CWE-400 fuel limit fails closed"
                (and (stage-csp-error? fuel-err)
                     (eq? (stage-csp-error-reason fuel-err) 'ctfe-fuel-exhausted))
                fuel-err)))

;;; -----------------------------------------------------------------------
;;; Group 5: Pass Manager Pipeline Dispatch & Prerequisites
;;; -----------------------------------------------------------------------
(display "--- Group 5: Pass Manager Pipeline Dispatch ---\n")

(init-default-pass-registry!)
(let ((prev-mode (frontend-mode)))
  (set-frontend-mode! 'handwritten)
  (let ((hw-pipe (map pass-id (build-pipeline 2 '()))))
    (fe-assert! "5.1 handwritten pipeline includes pass-030/070 and excludes pass-025-cogen-frontend"
                (and (memq 'pass-030-desugar hw-pipe)
                     (memq 'pass-070-anf hw-pipe)
                     (not (memq 'pass-025-cogen-frontend hw-pipe)))
                hw-pipe))
  (set-frontend-mode! 'cogen)
  (let* ((cg-descs (build-pipeline 2 '()))
         (cg-pipe (map pass-id cg-descs)))
    (fe-assert! "5.2 cogen pipeline includes pass-025-cogen-frontend and excludes handwritten 025..070"
                (and (memq 'pass-020-macro-expander cg-pipe)
                     (memq 'pass-025-cogen-frontend cg-pipe)
                     (memq 'pass-080-annotator cg-pipe)
                     (memq 'pass-130-lir cg-pipe)
                     (not (memq 'pass-025-top-level cg-pipe))
                     (not (memq 'pass-030-desugar cg-pipe))
                     (not (memq 'pass-070-anf cg-pipe)))
                cg-pipe)
    (fe-assert! "5.3 cogen pipeline satisfies validate-pipeline-prerequisites"
                (validate-pipeline-prerequisites cg-descs)
                cg-pipe))
  (set-frontend-mode! prev-mode))

(display "=== Result: ")
(display (car *fe-test-pass*))
(display " passed, ")
(display (car *fe-test-fail*))
(display " failed ===\n")

(if (> (car *fe-test-fail*) 0)
    (exit 1))
