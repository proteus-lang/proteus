;;; =======================================================================
;;; SRFI 228 (Composing Comparators) Test Suite
;;; Path: tests/srfi/test_srfi_228.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context)
        (srfi 88) (srfi 128) (srfi 209) (srfi 222) (srfi 228))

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

;; 5. default-comparator integration with SRFI 88 / 209 / 222 (#1221)
;; 5a. SRFI 88 keywords (rank 9)
(srfi228-check "default kw =?" (=? default-comparator alpha: alpha:) #t)
(srfi228-check "default kw !=?" (=? default-comparator alpha: beta:) #f)
(srfi228-check "default kw compare -1" (comparator-compare default-comparator alpha: beta:) -1)
(srfi228-check "default kw compare 0" (comparator-compare default-comparator alpha: alpha:) 0)
(srfi228-check "default kw compare 1" (comparator-compare default-comparator beta: alpha:) 1)
(srfi228-check "default sym < kw" (<? default-comparator 'z alpha:) #t)
(srfi228-check "default bv < kw" (<? default-comparator #u8(9) alpha:) #t)
(srfi228-check "default kw hash exact" (exact-integer? (comparator-hash default-comparator alpha:)) #t)
(srfi228-check "default kw hash eq"
               (= (comparator-hash default-comparator alpha:)
                  (comparator-hash default-comparator (string->keyword "alpha")))
               #t)

;; 5b. SRFI 209 <enum> and <enum-set> (cycle-free total order, no SIGSEGV)
(define color-et (make-enum-type '(red green blue)))
(define shape-et (make-enum-type '(circle square)))
(define c-red (enum-name->enum color-et 'red))
(define c-green (enum-name->enum color-et 'green))
(define c-blue (enum-name->enum color-et 'blue))
(define s-circle (enum-name->enum shape-et 'circle))

(srfi228-check "default enum same =?" (=? default-comparator c-red c-red) #t)
(srfi228-check "default enum same !=?" (=? default-comparator c-red c-green) #f)
(srfi228-check "default enum same <?" (<? default-comparator c-red c-green) #t)
(srfi228-check "default enum same <?" (<? default-comparator c-green c-blue) #t)
(srfi228-check "default enum same >?" (>? default-comparator c-blue c-red) #t)
(srfi228-check "default enum hash eq"
               (= (comparator-hash default-comparator c-green)
                  (comparator-hash default-comparator c-green))
               #t)
(srfi228-check "default enum cross-type -1"
               (comparator-compare default-comparator c-red s-circle)
               -1)
(srfi228-check "default enum cross-type 1"
               (comparator-compare default-comparator s-circle c-red)
               1)
(srfi228-check "default enum cross-type !=?"
               (=? default-comparator c-red s-circle)
               #f)

(define cs1 (enum-set color-et c-red))
(define cs1b (enum-set color-et c-red))
(define cs2 (enum-set color-et c-red c-blue))
(srfi228-check "default enum-set =?" (=? default-comparator cs1 cs1b) #t)
(srfi228-check "default enum-set !=?" (=? default-comparator cs1 cs2) #f)
(srfi228-check "default enum-set <?" (<? default-comparator cs1 cs2) #t)
(srfi228-check "default enum-set hash eq"
               (= (comparator-hash default-comparator cs1)
                  (comparator-hash default-comparator cs1b))
               #t)

;; Issue #1233: define-enum followed directly by top-level define
(define-enum traffic (stop yield go) traffic-set)
(define t-stop (traffic stop))
(define t-go (traffic go))
(define ts1 (traffic-set stop))
(define ts2 (traffic-set stop go))
(srfi228-check "default define-enum <?" (<? default-comparator t-stop t-go) #t)
(srfi228-check "default define-enum-set =?" (=? default-comparator ts1 (traffic-set stop)) #t)
(srfi228-check "default define-enum-set <?" (<? default-comparator ts1 ts2) #t)
(srfi228-check "default define-enum-set hash eq"
               (= (comparator-hash default-comparator ts1)
                  (comparator-hash default-comparator (traffic-set stop)))
               #t)

;; Nested list & vector containing SRFI 88 / 209
(srfi228-check "default nested list =?"
               (=? default-comparator (list c-red alpha:) (list c-red alpha:))
               #t)
(srfi228-check "default nested list <?"
               (<? default-comparator (list c-red alpha:) (list c-green alpha:))
               #t)
(srfi228-check "default nested list hash eq"
               (= (comparator-hash default-comparator (list c-red alpha:))
                  (comparator-hash default-comparator (list c-red alpha:)))
               #t)
(srfi228-check "default nested vec hash eq"
               (= (comparator-hash default-comparator (vector c-red))
                  (comparator-hash default-comparator (vector c-red)))
               #t)

;; 5c. SRFI 222 <compound> (disjoint from plain vector)
(define cmpd-a (make-compound 1 "a"))
(define cmpd-ab (make-compound 1 "a"))
(define cmpd-b (make-compound 1 "b"))
(define cmpd-long (make-compound 1 2 3))

(srfi228-check "default compound =?" (=? default-comparator cmpd-a cmpd-ab) #t)
(srfi228-check "default compound !=?" (=? default-comparator cmpd-a cmpd-b) #f)
(srfi228-check "default compound <? elem" (<? default-comparator cmpd-a cmpd-b) #t)
(srfi228-check "default compound <? len" (<? default-comparator cmpd-a cmpd-long) #t)
(srfi228-check "default compound >?" (>? default-comparator cmpd-b cmpd-a) #t)
(srfi228-check "default compound hash eq"
               (= (comparator-hash default-comparator cmpd-a)
                  (comparator-hash default-comparator cmpd-ab))
               #t)
(srfi228-check "default compound disjoint vec =?"
               (=? default-comparator #(1 2) (make-compound 1 2))
               #f)
(srfi228-check "default vec < compound"
               (<? default-comparator #(1 2) (make-compound 1 2))
               #t)
(srfi228-check "default compound with kw+enum <?"
               (<? default-comparator
                   (make-compound alpha: c-red)
                   (make-compound alpha: c-green))
               #t)
(srfi228-check "default compound with kw+enum hash eq"
               (= (comparator-hash default-comparator (make-compound alpha: c-red))
                  (comparator-hash default-comparator (make-compound alpha: c-red)))
               #t)

;; 5d. SRFI 228 composition with SRFI 88 / 209 / 222
(define tagged-item-cmp
  (make-product-comparator
   (make-wrapper-comparator pair? (lambda (p) (car p)) default-comparator)
   (make-wrapper-comparator pair? (lambda (p) (cdr p)) default-comparator)))
(srfi228-check "srfi228 product kw+enum <?"
               (<? tagged-item-cmp (cons alpha: c-red) (cons alpha: c-green))
               #t)
(srfi228-check "srfi228 product kw+enum hash eq"
               (= (comparator-hash tagged-item-cmp (cons alpha: c-red))
                  (comparator-hash tagged-item-cmp (cons alpha: c-red)))
               #t)

(define enum-or-str-cmp
  (make-sum-comparator (make-enum-comparator color-et) string-comparator))
(srfi228-check "srfi228 sum enum < str"
               (<? enum-or-str-cmp c-blue "aaa")
               #t)
(srfi228-check "srfi228 sum enum hash exact"
               (exact-integer? (comparator-hash enum-or-str-cmp c-blue))
               #t)

(display "SRFI 228 tests: ")
(display *srfi228-pass*)
(display " passed, ")
(display *srfi228-fail*)
(display " failed")
(newline)
(if (= *srfi228-fail* 0)
    (exit 0)
    (exit 1))
