;;; =======================================================================
;;; SRFI 223 (Generalized Binary Search) Test Suite
;;; Path: tests/srfi/test_srfi_223.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 223))

(define *srfi223-pass* 0)
(define *srfi223-fail* 0)

(define (srfi223-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi223-pass* (+ *srfi223-pass* 1))
      (begin
        (set! *srfi223-fail* (+ *srfi223-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Vector bisect: empty, single, duplicates, out-of-range
(define empty-v #())
(define single-v #(10))
(define dup-v #(1 2 2 2 5 8 8 10))

(srfi223-check "empty left" (vector-bisect-left empty-v 5 <) 0)
(srfi223-check "empty right" (vector-bisect-right empty-v 5 <) 0)
(srfi223-check "single below" (vector-bisect-left single-v 5 <) 0)
(srfi223-check "single equal left" (vector-bisect-left single-v 10 <) 0)
(srfi223-check "single equal right" (vector-bisect-right single-v 10 <) 1)
(srfi223-check "single above" (vector-bisect-left single-v 20 <) 1)

(srfi223-check "dup 2 left" (vector-bisect-left dup-v 2 <) 1)
(srfi223-check "dup 2 right" (vector-bisect-right dup-v 2 <) 4)
(srfi223-check "dup 8 left" (vector-bisect-left dup-v 8 <) 5)
(srfi223-check "dup 8 right" (vector-bisect-right dup-v 8 <) 7)
(srfi223-check "dup missing 4 left" (vector-bisect-left dup-v 4 <) 4)
(srfi223-check "dup missing 4 right" (vector-bisect-right dup-v 4 <) 4)
(srfi223-check "dup below min" (vector-bisect-left dup-v 0 <) 0)
(srfi223-check "dup above max" (vector-bisect-right dup-v 99 <) 8)

;; 2. Optional subrange [lo, hi)
(srfi223-check "subrange lo only" (vector-bisect-left dup-v 2 < 2) 2)
(srfi223-check "subrange lo hi left" (vector-bisect-left dup-v 2 < 2 4) 2)
(srfi223-check "subrange lo hi right" (vector-bisect-right dup-v 2 < 0 3) 3)
(srfi223-check "subrange empty" (vector-bisect-left dup-v 2 < 3 3) 3)

;; 3. Custom comparators
(define words #("alpha" "beta" "beta" "gamma" "omega"))
(srfi223-check "string left" (vector-bisect-left words "beta" string<?) 1)
(srfi223-check "string right" (vector-bisect-right words "beta" string<?) 3)

(define desc #(100 50 50 20 10))
(srfi223-check "desc left" (vector-bisect-left desc 50 >) 1)
(srfi223-check "desc right" (vector-bisect-right desc 50 >) 3)

;; 4. Generalized bisect over negative range and integer sqrt
(srfi223-check "neg domain left"
               (bisect-left (lambda (i) (* i 3)) -12 < -100 100)
               -4)
(srfi223-check "neg domain right"
               (bisect-right (lambda (i) (* i 3)) -12 < -100 100)
               -3)
(srfi223-check "isqrt exact 144"
               (bisect-left (lambda (i) (* i i)) 144 < 0 10000)
               12)
(srfi223-check "isqrt non-exact 150"
               (bisect-left (lambda (i) (* i i)) 150 < 0 10000)
               13)
(srfi223-check "isqrt floor 150"
               (- (bisect-right (lambda (i) (* i i)) 150 < 0 10000) 1)
               12)

;; 5. Bounds error checks
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (bisect-left (lambda (i) i) 0 < 5 2))
  (srfi223-check "bisect lo > hi errors" caught #t))

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (vector-bisect-left dup-v 2 < 0 99))
  (srfi223-check "vector-bisect hi oob errors" caught #t))

(display "SRFI 223 tests: ")
(display *srfi223-pass*)
(display " passed, ")
(display *srfi223-fail*)
(display " failed")
(newline)
(if (= *srfi223-fail* 0)
    (exit 0)
    (exit 1))
