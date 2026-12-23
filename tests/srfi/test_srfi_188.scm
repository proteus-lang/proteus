;;; =======================================================================
;;; SRFI 188 (Splicing let-syntax / letrec-syntax) Test Suite
;;; Path: tests/srfi/test_srfi_188.scm
;;; =======================================================================

(define *srfi188-pass* 0)
(define *srfi188-fail* 0)

(define (srfi188-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi188-pass* (+ *srfi188-pass* 1))
      (begin
        (set! *srfi188-fail* (+ *srfi188-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Top-level splicing-let-syntax: defines visible outside
(splicing-let-syntax ((defconst (syntax-rules ()
                                  ((defconst name val)
                                   (define name val)))))
  (defconst top-x 42)
  (define (top-add-x y) (+ top-x y)))

(srfi188-check "top-level spliced var" top-x 42)
(srfi188-check "top-level spliced fn" (top-add-x 8) 50)

;; 2. Internal definition context: splicing into enclosing let/lambda body
(srfi188-check "internal splicing-let-syntax in let"
               (let ((base 10))
                 (splicing-let-syntax ((def-helper (syntax-rules ()
                                                     ((def-helper name n)
                                                      (define (name v) (+ v n))))))
                   (def-helper add5 5)
                   (define local-y (+ base 3)))
                 (+ (add5 local-y) 2))
               20)

(srfi188-check "internal splicing-let-syntax in lambda"
               ((lambda (k)
                  (splicing-let-syntax ((mkdef (syntax-rules ()
                                                 ((mkdef id expr)
                                                  (define id expr)))))
                    (mkdef doubled (* k 2)))
                  (+ doubled 1))
                7)
               15)

;; 3. splicing-letrec-syntax with mutually recursive macros splicing definitions
(splicing-letrec-syntax ((even-sum (syntax-rules ()
                                     ((even-sum acc) acc)
                                     ((even-sum acc x . rest)
                                      (odd-sum (+ acc x) . rest))))
                         (odd-sum (syntax-rules ()
                                    ((odd-sum acc) acc)
                                    ((odd-sum acc x . rest)
                                     (even-sum (+ acc (* x 2)) . rest)))))
  (define rec-spliced-val (even-sum 0 1 2 3 4)))

;; step: 1 (even->+1=1), 2 (odd->+4=5), 3 (even->+3=8), 4 (odd->+8=16)
(srfi188-check "top-level splicing-letrec-syntax mutual recursion" rec-spliced-val 16)

(srfi188-check "internal splicing-letrec-syntax mutual recursion"
               (let ((init 10))
                 (splicing-letrec-syntax ((m1 (syntax-rules ()
                                                ((m1 0) init)
                                                ((m1 (s n)) (+ 1 (m2 n)))))
                                          (m2 (syntax-rules ()
                                                ((m2 0) init)
                                                ((m2 (s n)) (+ 2 (m1 n))))))
                   (define r (m1 (s (s (s 0))))))
                 r)
               14)

;; 4. Expression context evaluation returns last expression value
(srfi188-check "expression context splicing-let-syntax"
               (+ 100
                  (splicing-let-syntax ((inc (syntax-rules ()
                                               ((inc e) (+ e 1)))))
                    (inc 10)
                    (inc 20)))
               121)

(srfi188-check "expression context splicing-letrec-syntax"
               (splicing-letrec-syntax ((a (syntax-rules ()
                                             ((a x) (b (+ x 1)))))
                                        (b (syntax-rules ()
                                             ((b x) (* x 3)))))
                 (a 5))
               18)

;; 5. Non-leakage: outer binding with same name is preserved after splicing-let-syntax
(define (outer-tag x) (+ x 100))

(srfi188-check "non-leakage of local splicing macro (top-level)"
               (let ((inside (splicing-let-syntax ((outer-tag (syntax-rules ()
                                                                ((outer-tag x) (* x 10)))))
                               (outer-tag 3))))
                 (list inside (outer-tag 3)))
               '(30 103))

(srfi188-check "non-leakage of local splicing macro (internal def ctx)"
               (let ((tag (lambda (x) (+ x 1000))))
                 (splicing-let-syntax ((tag (syntax-rules ()
                                              ((tag x) (* x 5)))))
                   (define inside-val (tag 4)))
                 (list inside-val (tag 4)))
               '(20 1004))

;; 6. Local splicing macro invoking outer macro and splicing definition
(define-syntax wrap-val
  (syntax-rules ()
    ((wrap-val x) (+ x 1000))))

(srfi188-check "splicing-let-syntax uses outer macro and splices define"
               (let ()
                 (splicing-let-syntax ((def-wrapped (syntax-rules ()
                                                      ((def-wrapped id x)
                                                       (define id (wrap-val (* x 2)))))))
                   (def-wrapped wrapped-res 3))
                 (list wrapped-res (wrap-val 3)))
               '(1006 1003))

(display "SRFI 188: ")
(display *srfi188-pass*)
(display " passed, ")
(display *srfi188-fail*)
(display " failed\n")
(if (> *srfi188-fail* 0) (exit 1))
