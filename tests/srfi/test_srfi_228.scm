;;; =======================================================================
;;; SRFI 228 (Composing Comparators) Test Suite
;;; Path: tests/srfi/test_srfi_228.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context)
        (srfi 128) (srfi 228))

(define *srfi228-pass* 0)
(define *srfi228-fail* 0)

(define (srfi228-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi228-pass* (+ *srfi228-pass* 1))
      (begin
        (set! *srfi228-fail* (+ *srfi228-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Identity & Zero comparators
(srfi228-check "one type-test" (comparator-test-type comparator-one 'anything) #t)
(srfi228-check "one =?" (=? comparator-one 1 "hello") #t)
(srfi228-check "one <?" (<? comparator-one 1 2) #f)
(srfi228-check "one hash" (comparator-hash comparator-one 'abc) 0)
(srfi228-check "one ordered?" (comparator-ordered? comparator-one) #t)
(srfi228-check "one hashable?" (comparator-hashable? comparator-one) #t)

(srfi228-check "zero type-test" (comparator-test-type comparator-zero 42) #f)
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (=? comparator-zero 1 1))
  (srfi228-check "zero =? errors" caught #t))

(srfi228-check "product 0 = one" (=? (make-product-comparator) 'a 'b) #t)
(srfi228-check "sum 0 = zero" (comparator-test-type (make-sum-comparator) 'a) #f)

;; 2. Wrapper & Product comparators on a record type
(define-record-type <person>
  (make-person name age)
  person?
  (name person-name)
  (age person-age))

(define person-name-cmp
  (make-wrapper-comparator person? person-name string-comparator))
(define person-age-cmp
  (make-wrapper-comparator person? person-age exact-integer-comparator))
(define person-cmp
  (make-product-comparator person-name-cmp person-age-cmp))

(define alice-25 (make-person "Alice" 25))
(define alice-30 (make-person "Alice" 30))
(define alice-30b (make-person "Alice" 30))
(define bob-20 (make-person "Bob" 20))

(srfi228-check "wrapper type true" (comparator-test-type person-name-cmp alice-25) #t)
(srfi228-check "wrapper type false" (comparator-test-type person-name-cmp "Alice") #f)
(srfi228-check "wrapper =?" (=? person-name-cmp alice-25 alice-30) #t)
(srfi228-check "wrapper <?" (<? person-age-cmp alice-25 alice-30) #t)

(srfi228-check "product ordered?" (comparator-ordered? person-cmp) #t)
(srfi228-check "product hashable?" (comparator-hashable? person-cmp) #t)
(srfi228-check "product =? true" (=? person-cmp alice-30 alice-30b) #t)
(srfi228-check "product =? false" (=? person-cmp alice-25 alice-30) #f)
(srfi228-check "product <? second field" (<? person-cmp alice-25 alice-30) #t)
(srfi228-check "product <? first field" (<? person-cmp alice-30 bob-20) #t)
(srfi228-check "product >?" (>? person-cmp bob-20 alice-25) #t)
(srfi228-check "product hash eq"
               (= (comparator-hash person-cmp alice-30)
                  (comparator-hash person-cmp alice-30b))
               #t)

;; 3. Sum comparator across heterogeneous types
(define val-cmp
  (make-sum-comparator exact-integer-comparator string-comparator symbol-comparator))

(srfi228-check "sum type int" (comparator-test-type val-cmp 42) #t)
(srfi228-check "sum type str" (comparator-test-type val-cmp "hi") #t)
(srfi228-check "sum type sym" (comparator-test-type val-cmp 'ok) #t)
(srfi228-check "sum type reject" (comparator-test-type val-cmp '(1 2)) #f)
(srfi228-check "sum =? same" (=? val-cmp "hi" "hi") #t)
(srfi228-check "sum =? diff variant" (=? val-cmp 1 "1") #f)
(srfi228-check "sum <? same variant" (<? val-cmp 2 10) #t)
(srfi228-check "sum <? cross variant 1" (<? val-cmp 999 "a") #t)
(srfi228-check "sum <? cross variant 2" (<? val-cmp "zzz" 'aaa) #t)
(srfi228-check "sum >? cross variant" (>? val-cmp 'a 1) #t)
(srfi228-check "sum hash exact" (exact-integer? (comparator-hash val-cmp "hi")) #t)

;; 4. ordered? / hashable? propagation
(define eq-only-cmp (make-comparator (lambda (x) #t) equal? #f #f))
(define prod-unord (make-product-comparator exact-integer-comparator eq-only-cmp))
(define sum-unord (make-sum-comparator exact-integer-comparator eq-only-cmp))

(srfi228-check "product unordered prop" (comparator-ordered? prod-unord) #f)
(srfi228-check "product unhashable prop" (comparator-hashable? prod-unord) #f)
(srfi228-check "sum unordered prop" (comparator-ordered? sum-unord) #f)
(srfi228-check "sum unhashable prop" (comparator-hashable? sum-unord) #f)

(display "SRFI 228 tests: ")
(display *srfi228-pass*)
(display " passed, ")
(display *srfi228-fail*)
(display " failed")
(newline)
(if (= *srfi228-fail* 0)
    (exit 0)
    (exit 1))
