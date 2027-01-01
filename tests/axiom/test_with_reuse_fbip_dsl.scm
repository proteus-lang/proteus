;;; =======================================================================
;;; Proteus Test Suite: Axiom (with-reuse ...) FBIP DSL (#1341)
;;; Verifies:
;;;   1. Zero-alloc in-place pair reuse (eq? cell identity + :borrow rw)
;;;   2. Strict mode rejects closure escape (AXIOM-FBIP-001)
;;;   3. Strict mode rejects heap store escape (AXIOM-FBIP-001)
;;;   4. Fallback mode safely lowers to standard let allocation on escape
;;;   5. Forged %proof-seal inside with-reuse rejected (PROOF-CWE-807)
;;; =======================================================================

(define (%wr-test-has-code? code)
  (let loop ((ds (diagnostic-collected-list)))
    (if (null? ds)
        #f
        (if (eq? (diagnostic-code (car ds)) code)
            #t
            (loop (cdr ds))))))

(define (%wr-test-clear!)
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (set-car! *compiler-in-error* #f))

(test-begin "Axiom (with-reuse ...) FBIP DSL & :borrow rw Bridge (#1341)")

;; -----------------------------------------------------------------------
;; 1. Zero-Alloc In-Place Pair Reuse (eq? Identity + :borrow rw Contract)
;; -----------------------------------------------------------------------
(%wr-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((define (update-car orig)
             (with-reuse (p orig)
               (cons (+ (car p) 1) (cdr p)))))))
       (def-form (car expanded))
       (env (interaction-environment)))
  (assert-equal "Test 1: 0 proof errors" 0 (proof-error-count))
  (assert-true "Test 1: reuse count > 0" (> (proof-fbip-reuse-count) 0))
  (assert-equal "Test 1: fallback count == 0" 0 (proof-fbip-fallback-count))
  (assert-true "Test 1: :borrow rw contract recorded"
               (let ((cs (proof-fbip-contracts)))
                 (and (pair? cs)
                      (equal? (car cs) '(p :borrow rw fbip-reuse)))))
  (let* ((f (eval (list 'lambda (cdadr def-form) (caddr def-form)) env))
         (cell (cons 10 20))
         (res (f cell)))
    (assert-true "Test 1: eq? cell identity preserved (zero-alloc reuse)"
                 (eq? cell res))
    (assert-equal "Test 1: car updated in place" 11 (car res))
    (assert-equal "Test 1: cdr preserved" 20 (cdr res))))

;; -----------------------------------------------------------------------
;; 2. Strict Mode Rejects Closure Escape (AXIOM-FBIP-001)
;; -----------------------------------------------------------------------
(%wr-test-clear!)
(expand-dsl-forms
 '((with-reuse (p (cons 1 2))
     :mode strict
     (let ((f (lambda () p)))
       (cons 3 (cdr p))))))
(assert-true "Test 2: closure escape reports proof error" (> (proof-error-count) 0))
(assert-true "Test 2: AXIOM-FBIP-001 emitted on closure escape"
             (%wr-test-has-code? 'AXIOM-FBIP-001))

;; -----------------------------------------------------------------------
;; 3. Strict Mode Rejects Heap Store Escape (AXIOM-FBIP-001)
;; -----------------------------------------------------------------------
(%wr-test-clear!)
(expand-dsl-forms
 '((with-reuse (p (cons 1 2))
     :mode strict
     (begin
       (set-car! box p)
       (cons 3 (cdr p))))))
(assert-true "Test 3: heap store escape reports proof error" (> (proof-error-count) 0))
(assert-true "Test 3: AXIOM-FBIP-001 emitted on heap store escape"
             (%wr-test-has-code? 'AXIOM-FBIP-001))

;; -----------------------------------------------------------------------
;; 4. Fallback Mode Safely Lowers to Standard Allocation on Escape
;; -----------------------------------------------------------------------
(%wr-test-clear!)
(let* ((expanded
        (expand-dsl-forms
         '((with-reuse (p (cons 1 2))
             :mode fallback
             (let ((f (lambda () p)))
               (cons 3 (cdr p)))))))
       (res (eval (car expanded) (interaction-environment))))
  (assert-equal "Test 4: 0 proof errors in fallback mode" 0 (proof-error-count))
  (assert-true "Test 4: fallback count > 0" (> (proof-fbip-fallback-count) 0))
  (assert-equal "Test 4: fallback result car" 3 (car res))
  (assert-equal "Test 4: fallback result cdr" 2 (cdr res)))

;; -----------------------------------------------------------------------
;; 5. Forged %proof-seal Inside with-reuse Rejected (PROOF-CWE-807)
;; -----------------------------------------------------------------------
(%wr-test-clear!)
(expand-dsl-forms
 '((with-reuse (p (cons 1 2))
     (%proof-seal (:meets-verified) (cons 3 (cdr p))))))
(assert-true "Test 5: forged seal increments forged-seals" (> (proof-forged-seal-count) 0))
(assert-true "Test 5: PROOF-CWE-807 diagnostic emitted"
             (%wr-test-has-code? 'PROOF-CWE-807))

(test-end)
