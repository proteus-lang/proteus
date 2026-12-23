;;; =======================================================================
;;; SRFI 222 (Compound Objects) Test Suite
;;; Path: tests/srfi/test_srfi_222.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 222))

(define *srfi222-pass* 0)
(define *srfi222-fail* 0)

(define (srfi222-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi222-pass* (+ *srfi222-pass* 1))
      (begin
        (set! *srfi222-fail* (+ *srfi222-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Constructors, predicates & flattening
(define c-empty (make-compound))
(define c-one (make-compound 42))
(define c-flat (make-compound 1 (make-compound 2 (make-compound 3 4)) 5))

(srfi222-check "compound? empty" (compound? c-empty) #t)
(srfi222-check "compound? one" (compound? c-one) #t)
(srfi222-check "compound? flat" (compound? c-flat) #t)
(srfi222-check "compound? non-compound" (compound? 42) #f)
(srfi222-check "compound? list" (compound? '(1 2)) #f)

(srfi222-check "subobjects empty" (compound-subobjects c-empty) '())
(srfi222-check "subobjects one" (compound-subobjects c-one) '(42))
(srfi222-check "subobjects flat" (compound-subobjects c-flat) '(1 2 3 4 5))
(srfi222-check "subobjects non-compound" (compound-subobjects 'x) '(x))

(srfi222-check "length empty" (compound-length c-empty) 0)
(srfi222-check "length flat" (compound-length c-flat) 5)
(srfi222-check "length non-compound" (compound-length 'x) 1)

(srfi222-check "ref 0" (compound-ref c-flat 0) 1)
(srfi222-check "ref 3" (compound-ref c-flat 3) 4)
(srfi222-check "ref non-compound 0" (compound-ref 'solo 0) 'solo)

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (compound-ref c-flat 5))
  (srfi222-check "ref oob compound" caught #t))

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (compound-ref 'solo 1))
  (srfi222-check "ref oob non-compound" caught #t))

;; 2. Mapping & filtering
(define c-mapped
  (compound-map (lambda (x) (make-compound x (* x 10)))
                (make-compound 1 2 3)))
(srfi222-check "compound-map flattened" (compound-subobjects c-mapped) '(1 10 2 20 3 30))
(srfi222-check "compound-map non-compound"
               (compound-subobjects (compound-map (lambda (x) (+ x 1)) 10))
               '(11))
(srfi222-check "compound-map->list"
               (compound-map->list (lambda (x) (* x 2)) c-flat)
               '(2 4 6 8 10))
(srfi222-check "compound-map->list non-compound"
               (compound-map->list (lambda (x) (* x 2)) 7)
               '(14))
(srfi222-check "compound-filter"
               (compound-subobjects (compound-filter even? c-flat))
               '(2 4))
(srfi222-check "compound-filter non-compound hit"
               (compound-subobjects (compound-filter even? 4))
               '(4))
(srfi222-check "compound-filter non-compound miss"
               (compound-subobjects (compound-filter even? 3))
               '())

;; 3. compound-predicate & compound-access with record types
(define-record-type <tag-a>
  (make-tag-a val)
  tag-a?
  (val tag-a-val))

(define-record-type <tag-b>
  (make-tag-b val)
  tag-b?
  (val tag-b-val))

(define has-tag-a? (compound-predicate tag-a?))
(define has-tag-b? (compound-predicate tag-b?))
(define get-tag-a (compound-access tag-a? tag-a-val 'missing))

(define obj-ab (make-compound (make-tag-a 'first) (make-tag-b 'beta) (make-tag-a 'second)))
(define obj-b (make-tag-b 'only-b))

(srfi222-check "predicate hit compound" (has-tag-a? obj-ab) #t)
(srfi222-check "predicate miss compound" (has-tag-a? (make-compound obj-b 123)) #f)
(srfi222-check "predicate hit non-compound" (has-tag-b? obj-b) #t)
(srfi222-check "predicate miss non-compound" (has-tag-a? obj-b) #f)
(srfi222-check "access first match" (get-tag-a obj-ab) 'first)
(srfi222-check "access default compound" (get-tag-a (make-compound obj-b)) 'missing)
(srfi222-check "access hit non-compound" (get-tag-a (make-tag-a 'direct)) 'direct)
(srfi222-check "access default non-compound" (get-tag-a obj-b) 'missing)

(display "SRFI 222 tests: ")
(display *srfi222-pass*)
(display " passed, ")
(display *srfi222-fail*)
(display " failed")
(newline)
(if (= *srfi222-fail* 0)
    (exit 0)
    (exit 1))
