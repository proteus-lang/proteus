;;; =======================================================================
;;; SRFI 217 (Integer Sets) Test Suite
;;; Path: tests/srfi/test_srfi_217.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 217))

(define *srfi217-pass* 0)
(define *srfi217-fail* 0)

(define (srfi217-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi217-pass* (+ *srfi217-pass* 1))
      (begin
        (set! *srfi217-fail* (+ *srfi217-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Constructors
(define empty-s (iset))
(define s1 (iset 3 -1 0 5 -1 3))
(srfi217-check "iset?" (iset? s1) #t)
(srfi217-check "iset? false" (iset? '(1 2)) #f)
(srfi217-check "iset->list dedup+sorted" (iset->list s1) '(-1 0 3 5))
(srfi217-check "iset-size" (iset-size s1) 4)
(srfi217-check "iset-empty? true" (iset-empty? empty-s) #t)
(srfi217-check "iset-empty? false" (iset-empty? s1) #f)

(srfi217-check "make-range-iset pos" (iset->list (make-range-iset -2 5 2)) '(-2 0 2 4))
(srfi217-check "make-range-iset neg" (iset->list (make-range-iset 5 0 -2)) '(1 3 5))
(srfi217-check "make-range-iset empty" (iset-empty? (make-range-iset 5 2)) #t)
(srfi217-check "iset-unfold"
               (iset->list (iset-unfold (lambda (n) (> n 4))
                                        (lambda (n) (* n n))
                                        (lambda (n) (+ n 1))
                                        0))
               '(0 1 4 9 16))
(srfi217-check "list->iset" (iset->list (list->iset '(9 1 5 1 3))) '(1 3 5 9))
(srfi217-check "list->iset!" (iset->list (list->iset! (iset 0) '(4 2))) '(0 2 4))

;; 2. Predicates & Accessors
(srfi217-check "iset-contains? true" (iset-contains? s1 -1) #t)
(srfi217-check "iset-contains? false" (iset-contains? s1 2) #f)
(srfi217-check "iset-member hit" (iset-member s1 3 'none) 3)
(srfi217-check "iset-member miss" (iset-member s1 4 'none) 'none)
(srfi217-check "iset-min" (iset-min s1) -1)
(srfi217-check "iset-max" (iset-max s1) 5)
(srfi217-check "iset-min empty" (iset-min empty-s) #f)
(srfi217-check "iset-max empty" (iset-max empty-s) #f)

(define sa (iset 1 2))
(define sb (iset 1 2 3))
(define sc (iset 1 2 3 4))
(define sd (iset 10 20))
(srfi217-check "iset-disjoint? true" (iset-disjoint? sa sd) #t)
(srfi217-check "iset-disjoint? false" (iset-disjoint? sa sb) #f)
(srfi217-check "iset=?" (iset=? sa (iset 2 1) (list->iset '(1 2 2))) #t)
(srfi217-check "iset<?" (iset<? sa sb sc) #t)
(srfi217-check "iset<=?" (iset<=? sa sa sb sc) #t)
(srfi217-check "iset>?" (iset>? sc sb sa) #t)
(srfi217-check "iset>=?" (iset>=? sc sc sb sa) #t)

;; 3. Updaters
(srfi217-check "iset-adjoin" (iset->list (iset-adjoin sa 3 0)) '(0 1 2 3))
(srfi217-check "iset-adjoin! persistence" (iset->list sa) '(1 2))
(srfi217-check "iset-delete" (iset->list (iset-delete sc 2 4)) '(1 3))
(srfi217-check "iset-delete-all" (iset->list (iset-delete-all sc '(1 3 99))) '(2 4))
(call-with-values (lambda () (iset-delete-min sb))
  (lambda (m r)
    (srfi217-check "delete-min val" m 1)
    (srfi217-check "delete-min rest" (iset->list r) '(2 3))))
(call-with-values (lambda () (iset-delete-max sb))
  (lambda (m r)
    (srfi217-check "delete-max val" m 3)
    (srfi217-check "delete-max rest" (iset->list r) '(1 2))))

;; iset-search: insert, ignore, update, remove
(call-with-values
    (lambda ()
      (iset-search sa 9
                   (lambda (ins ign) (ins 'inserted))
                   (lambda (el upd rem) 'bad)))
  (lambda (ns obj)
    (srfi217-check "search insert set" (iset->list ns) '(1 2 9))
    (srfi217-check "search insert obj" obj 'inserted)))
(call-with-values
    (lambda ()
      (iset-search sa 2
                   (lambda (ins ign) (ign 'bad))
                   (lambda (el upd rem) (upd 20 'updated))))
  (lambda (ns obj)
    (srfi217-check "search update set" (iset->list ns) '(1 20))
    (srfi217-check "search update obj" obj 'updated)))
(call-with-values
    (lambda ()
      (iset-search sa 2
                   (lambda (ins ign) (ign 'bad))
                   (lambda (el upd rem) (rem 'removed))))
  (lambda (ns obj)
    (srfi217-check "search remove set" (iset->list ns) '(1))
    (srfi217-check "search remove obj" obj 'removed)))

;; 4. Set Theory
(define u1 (iset 1 2 3 4))
(define u2 (iset 3 4 5 6))
(define u3 (iset 4 6 7))
(srfi217-check "iset-union" (iset->list (iset-union u1 u2 u3)) '(1 2 3 4 5 6 7))
(srfi217-check "iset-intersection" (iset->list (iset-intersection u1 u2 u3)) '(4))
(srfi217-check "iset-difference" (iset->list (iset-difference u1 u2 u3)) '(1 2))
(srfi217-check "iset-xor" (iset->list (iset-xor u1 u2)) '(1 2 5 6))

;; 5. Intervals & Subranges
(define r10 (make-range-iset 0 10))
(srfi217-check "open-interval" (iset->list (iset-open-interval r10 2 6)) '(3 4 5))
(srfi217-check "closed-interval" (iset->list (iset-closed-interval r10 2 6)) '(2 3 4 5 6))
(srfi217-check "open-closed-interval" (iset->list (iset-open-closed-interval r10 2 6)) '(3 4 5 6))
(srfi217-check "closed-open-interval" (iset->list (iset-closed-open-interval r10 2 6)) '(2 3 4 5))
(srfi217-check "isubset= hit" (iset->list (isubset= r10 5)) '(5))
(srfi217-check "isubset= miss" (iset->list (isubset= r10 99)) '())
(srfi217-check "isubset<" (iset->list (isubset< r10 3)) '(0 1 2))
(srfi217-check "isubset<=" (iset->list (isubset<= r10 3)) '(0 1 2 3))
(srfi217-check "isubset>" (iset->list (isubset> r10 6)) '(7 8 9))
(srfi217-check "isubset>=" (iset->list (isubset>= r10 6)) '(6 7 8 9))

;; 6. Iteration, Mapping & Filtering
(srfi217-check "iset-find hit" (iset-find (lambda (x) (> x 5)) r10 (lambda () 'none)) 6)
(srfi217-check "iset-find miss" (iset-find (lambda (x) (> x 99)) r10 (lambda () 'none)) 'none)
(srfi217-check "iset-count" (iset-count even? r10) 5)
(srfi217-check "iset-any? true" (iset-any? (lambda (x) (= x 7)) r10) #t)
(srfi217-check "iset-any? false" (iset-any? (lambda (x) (= x 77)) r10) #f)
(srfi217-check "iset-every? true" (iset-every? (lambda (x) (< x 10)) r10) #t)
(srfi217-check "iset-every? false" (iset-every? even? r10) #f)
(srfi217-check "iset-map" (iset->list (iset-map (lambda (x) (* x x)) (iset -2 -1 0 1 2))) '(0 1 4))
(srfi217-check "iset-fold" (iset-fold cons '() (iset 1 2 3)) '(3 2 1))
(srfi217-check "iset-fold-right" (iset-fold-right cons '() (iset 1 2 3)) '(1 2 3))
(let ((acc '()))
  (iset-for-each (lambda (x) (set! acc (cons x acc))) (iset 1 2 3))
  (srfi217-check "iset-for-each" acc '(3 2 1)))
(srfi217-check "iset-filter" (iset->list (iset-filter even? r10)) '(0 2 4 6 8))
(srfi217-check "iset-remove" (iset->list (iset-remove even? r10)) '(1 3 5 7 9))
(call-with-values (lambda () (iset-partition even? r10))
  (lambda (ev od)
    (srfi217-check "partition even" (iset->list ev) '(0 2 4 6 8))
    (srfi217-check "partition odd" (iset->list od) '(1 3 5 7 9))))

;; 7. Cursors, Generator & Stress Test
(let ((c (iset-cursor (iset 10 20 30))))
  (srfi217-check "cursor end? false" (end-of-iset? c) #f)
  (srfi217-check "cursor 1" (iset-ref (iset 10 20 30) c) 10)
  (let ((c2 (iset-cursor-next (iset 10 20 30) c)))
    (srfi217-check "cursor 2" (iset-ref (iset 10 20 30) c2) 20)
    (let ((c3 (iset-cursor-next (iset 10 20 30) c2)))
      (srfi217-check "cursor 3" (iset-ref (iset 10 20 30) c3) 30)
      (srfi217-check "cursor end? true" (end-of-iset? (iset-cursor-next (iset 10 20 30) c3)) #t))))

(let ((g (iset->generator (iset 5 10 15))))
  (srfi217-check "gen 1" (g) 5)
  (srfi217-check "gen 2" (g) 10)
  (srfi217-check "gen 3" (g) 15)
  (srfi217-check "gen eof" (eof-object? (g)) #t))

(let* ((big (make-range-iset -100 100))
       (evens (iset-filter even? big)))
  (srfi217-check "stress size" (iset-size big) 200)
  (srfi217-check "stress min" (iset-min big) -100)
  (srfi217-check "stress max" (iset-max big) 99)
  (srfi217-check "stress evens size" (iset-size evens) 100)
  (srfi217-check "stress diff" (iset-size (iset-difference big evens)) 100))

(display "SRFI 217 tests: ")
(display *srfi217-pass*)
(display " passed, ")
(display *srfi217-fail*)
(display " failed")
(newline)
(if (= *srfi217-fail* 0)
    (exit 0)
    (exit 1))
