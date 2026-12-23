;;; =======================================================================
;;; SRFI 196 (Range Objects) Test Suite
;;; Path: tests/srfi/test_srfi_196.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 196))

(define *srfi196-pass* 0)
(define *srfi196-fail* 0)

(define (srfi196-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi196-pass* (+ *srfi196-pass* 1))
      (begin
        (set! *srfi196-fail* (+ *srfi196-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Constructors
(let ((r (range 5 (lambda (n) (* n n)))))
  (srfi196-check "range?" (range? r) #t)
  (srfi196-check "range? non-range" (range? '(1 2 3)) #f)
  (srfi196-check "range-length" (range-length r) 5)
  (srfi196-check "range->list" (range->list r) '(0 1 4 9 16))
  (srfi196-check "range-first" (range-first r) 0)
  (srfi196-check "range-last" (range-last r) 16)
  (srfi196-check "range-ref 3" (range-ref r 3) 9))

(srfi196-check "numeric-range default" (range->list (numeric-range 2 6)) '(2 3 4 5))
(srfi196-check "numeric-range step 2" (range->list (numeric-range 0 10 2)) '(0 2 4 6 8))
(srfi196-check "numeric-range neg step" (range->list (numeric-range 5 0 -2)) '(5 3 1))
(srfi196-check "numeric-range empty" (range->list (numeric-range 5 2)) '())
(srfi196-check "numeric-range inexact"
               (range-length (numeric-range 0.0 1.0 0.25))
               4)

(srfi196-check "iota-range 1" (range->list (iota-range 4)) '(0 1 2 3))
(srfi196-check "iota-range 2" (range->list (iota-range 4 10)) '(10 11 12 13))
(srfi196-check "iota-range 3" (range->list (iota-range 4 10 -3)) '(10 7 4 1))
(srfi196-check "iota-range 0" (range->list (iota-range 0)) '())

(let* ((v (vector 'a 'b 'c))
       (vr (vector-range v))
       (vrc (vector->range v)))
  (vector-set! v 1 'z)
  (srfi196-check "vector-range live view" (range->list vr) '(a z c))
  (srfi196-check "vector->range isolated copy" (range->list vrc) '(a b c)))

(let ((sr (string-range "hello")))
  (srfi196-check "string-range len" (range-length sr) 5)
  (srfi196-check "string-range ref" (range-ref sr 1) #\e)
  (srfi196-check "range->string" (range->string sr) "hello"))

(srfi196-check "range-append 0" (range->list (range-append)) '())
(srfi196-check "range-append 1" (range->list (range-append (iota-range 3))) '(0 1 2))
(srfi196-check "range-append multi with empty"
               (range->list (range-append (iota-range 0)
                                          (iota-range 3 1)
                                          (iota-range 0)
                                          (iota-range 2 10)
                                          (iota-range 1 99)))
               '(1 2 3 10 11 99))

;; 2. Predicates & Bounds Error
(srfi196-check "range=? true 3"
               (range=? = (iota-range 4) (numeric-range 0 4) (vector->range #(0 1 2 3)))
               #t)
(srfi196-check "range=? false len"
               (range=? = (iota-range 4) (iota-range 3))
               #f)
(srfi196-check "range=? false val"
               (range=? = (iota-range 4) (vector->range #(0 1 9 3)))
               #f)

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (range-ref (iota-range 3) 3))
  (srfi196-check "range-ref oob" caught #t))

;; 3. Slicing & Splitting
(let ((r (iota-range 10)))
  (srfi196-check "subrange" (range->list (subrange r 2 6)) '(2 3 4 5))
  (srfi196-check "subrange nested" (range->list (subrange (subrange r 2 8) 1 4)) '(3 4 5))
  (call-with-values
      (lambda () (range-split-at r 4))
    (lambda (a b)
      (srfi196-check "split-at left" (range->list a) '(0 1 2 3))
      (srfi196-check "split-at right" (range->list b) '(4 5 6 7 8 9))))
  (srfi196-check "range-segment"
                 (map range->list (range-segment r 3))
                 '((0 1 2) (3 4 5) (6 7 8) (9)))
  (srfi196-check "range-take" (range->list (range-take r 3)) '(0 1 2))
  (srfi196-check "range-take-right" (range->list (range-take-right r 3)) '(7 8 9))
  (srfi196-check "range-drop" (range->list (range-drop r 7)) '(7 8 9))
  (srfi196-check "range-drop-right" (range->list (range-drop-right r 7)) '(0 1 2))
  (srfi196-check "range-reverse" (range->list (range-reverse (iota-range 4))) '(3 2 1 0)))

;; Deep reverse to exercise complexity compaction (> 16)
(let loop ((i 0) (r (iota-range 5)))
  (if (= i 20)
      (srfi196-check "deep reverse compact" (range->list r) '(0 1 2 3 4))
      (loop (+ i 1) (range-reverse r))))

;; 4. Higher-Order
(let ((r (iota-range 6))
      (r2 (iota-range 4 10)))
  (srfi196-check "range-count single" (range-count even? r) 3)
  (srfi196-check "range-count multi" (range-count (lambda (a b) (= (+ a b) 12)) r r2) 1)
  (srfi196-check "range-map->list" (range-map->list (lambda (x) (* x 2)) (iota-range 4)) '(0 2 4 6))
  (srfi196-check "range-map->list multi" (range-map->list + (iota-range 3) (iota-range 5 10)) '(10 12 14))
  (srfi196-check "range-map->vector" (range-map->vector (lambda (x) (+ x 1)) (iota-range 3)) #(1 2 3))
  (let ((acc '()))
    (range-for-each (lambda (x) (set! acc (cons x acc))) (iota-range 4))
    (srfi196-check "range-for-each" acc '(3 2 1 0)))
  (srfi196-check "range-fold" (range-fold (lambda (acc x) (cons x acc)) '() (iota-range 4)) '(3 2 1 0))
  (srfi196-check "range-fold-right" (range-fold-right (lambda (acc x) (cons x acc)) '() (iota-range 4)) '(0 1 2 3))
  (srfi196-check "range-fold multi"
                 (range-fold (lambda (acc a b) (+ acc (* a b))) 0 (iota-range 3 1) (iota-range 3 10))
                 (+ (* 1 10) (+ (* 2 11) (* 3 12))))
  (srfi196-check "range-any hit" (range-any (lambda (x) (if (> x 3) (* x 10) #f)) r) 40)
  (srfi196-check "range-any miss" (range-any (lambda (x) (> x 99)) r) #f)
  (srfi196-check "range-every true" (range-every (lambda (x) (< x 6)) r) #t)
  (srfi196-check "range-every false" (range-every even? r) #f)
  (srfi196-check "range-every empty" (range-every even? (iota-range 0)) #t))

;; 5. Filter, Remove & Search
(let ((r (vector->range #(1 2 3 4 5 2 1))))
  (srfi196-check "range-filter" (range->list (range-filter even? r)) '(2 4 2))
  (srfi196-check "range-filter->list" (range-filter->list odd? r) '(1 3 5 1))
  (srfi196-check "range-remove" (range->list (range-remove even? r)) '(1 3 5 1))
  (srfi196-check "range-remove->list" (range-remove->list (lambda (x) (< x 4)) r) '(4 5))
  (srfi196-check "range-index hit" (range-index (lambda (x) (= x 2)) r) 1)
  (srfi196-check "range-index miss" (range-index (lambda (x) (= x 9)) r) #f)
  (srfi196-check "range-index-right hit" (range-index-right (lambda (x) (= x 2)) r) 5)
  (srfi196-check "range-take-while" (range->list (range-take-while (lambda (x) (< x 4)) r)) '(1 2 3))
  (srfi196-check "range-take-while-right" (range->list (range-take-while-right (lambda (x) (< x 4)) r)) '(2 1))
  (srfi196-check "range-drop-while" (range->list (range-drop-while (lambda (x) (< x 4)) r)) '(4 5 2 1))
  (srfi196-check "range-drop-while-right" (range->list (range-drop-while-right (lambda (x) (< x 4)) r)) '(1 2 3 4 5)))

;; 6. Conversions
(srfi196-check "range->vector" (range->vector (iota-range 4 1)) #(1 2 3 4))
(let ((g (range->generator (iota-range 3 10))))
  (srfi196-check "gen 1" (g) 10)
  (srfi196-check "gen 2" (g) 11)
  (srfi196-check "gen 3" (g) 12)
  (srfi196-check "gen eof 1" (eof-object? (g)) #t)
  (srfi196-check "gen eof 2" (eof-object? (g)) #t))

(display "SRFI 196 tests: ")
(display *srfi196-pass*)
(display " passed, ")
(display *srfi196-fail*)
(display " failed")
(newline)
(if (= *srfi196-fail* 0)
    (exit 0)
    (exit 1))
