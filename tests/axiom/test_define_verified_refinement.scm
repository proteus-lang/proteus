;;; =======================================================================
;;; Proteus Test Suite: define/verified Refinement Types & Hybrid BCE
;;; Covers Issue #1339 (static BCE sealing, hybrid fallback, strict mode,
;;; postcondition :ensures, and PROOF-CWE-807 forged seal rejection)
;;; =======================================================================

(define (%dv-test-has-code? code)
  (let loop ((ds (diagnostic-collected-list)))
    (if (null? ds)
        #f
        (if (eq? (diagnostic-code (car ds)) code)
            #t
            (loop (cdr ds))))))

(define (%dv-test-clear!)
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (set-car! *compiler-in-error* #f))

(define (%dv-has-valid-bce-seal? expr)
  (cond
    ((not (pair? expr)) #f)
    ((and (eq? (car expr) '%proof-seal)
          (proof-valid-seal? expr)
          (proof-seal-has-attr? expr ':bounds-checked))
     #t)
    (else (or (%dv-has-valid-bce-seal? (car expr))
              (%dv-has-valid-bce-seal? (cdr expr))))))

(test-begin "Axiom define/verified Refinement Types & Hybrid BCE (#1339)")

;; -----------------------------------------------------------------------
;; 1. Static BCE Proved via (where ...) Refinement Type
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((define/verified (safe-vref (v vector)
                                       (i (where i (and (>= i 0) (< i (vector-length v))))))
             (vector-ref v i)))))
       (stats (proof-stats-summary)))
  (assert-equal "Test 1: 0 proof errors" 0 (proof-error-count))
  (assert-true "Test 1: pco-bce > 0" (> (cdr (assq 'pco-bce stats)) 0))
  (assert-true "Test 1: scheme-bce > 0" (> (cdr (assq 'scheme-bce stats)) 0))
  (assert-equal "Test 1: hybrid-fallback == 0" 0 (cdr (assq 'hybrid-fallback stats)))
  (assert-true "Test 1: contains valid :bounds-checked seal"
               (%dv-has-valid-bce-seal? (car expanded))))

;; -----------------------------------------------------------------------
;; 2. Static BCE Proved via :requires Clause on bytevector-u8-ref
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((define/verified (safe-bvref (bv bytevector) (i integer))
             :requires ((>= i 0) (< i (bytevector-length bv)))
             (bytevector-u8-ref bv i)))))
       (stats (proof-stats-summary)))
  (assert-equal "Test 2: 0 proof errors" 0 (proof-error-count))
  (assert-true "Test 2: pco-bce > 0" (> (cdr (assq 'pco-bce stats)) 0))
  (assert-true "Test 2: contains valid :bounds-checked seal"
               (%dv-has-valid-bce-seal? (car expanded))))

;; -----------------------------------------------------------------------
;; 3. Hybrid Mode Falls Back to Runtime Bounds Guard & Catches OOB
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((define/verified (hybrid-vref (v vector) (i integer))
             :mode hybrid
             (vector-ref v i)))))
       (stats (proof-stats-summary))
       (def-form (car expanded))
       (fn-body (caddr def-form))
       (fn-params (cdadr def-form)))
  (assert-equal "Test 3: 0 compile-time proof errors" 0 (proof-error-count))
  (assert-equal "Test 3: pco-bce == 0 for unproved site" 0 (cdr (assq 'pco-bce stats)))
  (assert-true "Test 3: hybrid-fallback > 0" (> (cdr (assq 'hybrid-fallback stats)) 0))
  (assert-true "Test 3: generated guard has runtime bounds check"
               (let has-err ((x fn-body))
                 (cond
                   ((not (pair? x)) #f)
                   ((eq? (car x) 'error) #t)
                   (else (or (has-err (car x)) (has-err (cdr x)))))))
  (let* ((env (interaction-environment))
         (f (eval (list 'lambda fn-params
                        (list 'let (list (list 'error '(lambda args (cons 'contract-error args))))
                              fn-body))
                  env))
         (vec (vector 10 20 30))
         (oob-res (f vec 5)))
    (assert-equal "Test 3: in-bounds call succeeds" 20 (f vec 1))
    (assert-true "Test 3: OOB index triggers contract violation"
                 (and (pair? oob-res) (eq? (car oob-res) 'contract-error)))))

;; -----------------------------------------------------------------------
;; 4. Strict Mode Rejects Unproved Bounds Obligation Fail-Closed
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(expand-dsl-forms
 '((define/verified (strict-vref (v vector) (i integer))
     :mode strict
     (vector-ref v i))))
(assert-true "Test 4: strict mode reports proof error" (> (proof-error-count) 0))
(assert-true "Test 4: PROOF-VERIFIED-UNPROVED diagnostic emitted"
             (%dv-test-has-code? 'PROOF-VERIFIED-UNPROVED))

;; -----------------------------------------------------------------------
;; 5. Forged :bounds-checked Attribute Rejected (PROOF-CWE-807)
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(expand-dsl-forms
 '((define/verified (forged-fn (v vector) (i integer))
     (%proof-seal (:bounds-checked) (vector-ref v i)))))
(assert-true "Test 5: forged seal increments forged-seals" (> (proof-forged-seal-count) 0))
(assert-true "Test 5: PROOF-CWE-807 diagnostic emitted"
             (%dv-test-has-code? 'PROOF-CWE-807))

;; -----------------------------------------------------------------------
;; 6. Postcondition :ensures Guard in Hybrid Mode
;; -----------------------------------------------------------------------
(%dv-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((define/verified (checked-inc (x integer))
             :ensures ((> result 0))
             :mode hybrid
             (+ x 1)))))
       (stats (proof-stats-summary))
       (def-form (car expanded))
       (f (eval (list 'lambda (cdadr def-form)
                      (list 'let (list (list 'error '(lambda args (cons 'contract-error args))))
                            (caddr def-form)))
                (interaction-environment)))
       (bad-res (f -5)))
  (assert-equal "Test 6: 0 proof errors" 0 (proof-error-count))
  (assert-true "Test 6: hybrid-fallback > 0 for runtime :ensures"
               (> (cdr (assq 'hybrid-fallback stats)) 0))
  (assert-equal "Test 6: valid result passes :ensures" 6 (f 5))
  (assert-true "Test 6: violating result rejected by :ensures"
               (and (pair? bad-res) (eq? (car bad-res) 'contract-error))))

(test-end)
