;;; =======================================================================
;;; SRFI 224 (Integer Mappings / fxmapping) Test Suite
;;; Path: tests/srfi/test_srfi_224.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context)
        (srfi 128) (srfi 224))

(define *srfi224-pass* 0)
(define *srfi224-fail* 0)

(define (srfi224-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi224-pass* (+ *srfi224-pass* 1))
      (begin
        (set! *srfi224-fail* (+ *srfi224-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Constructors
(define empty-m (fxmapping))
(define m1 (fxmapping 3 'c -1 'a 1 'b 3 'ignored))
(srfi224-check "fxmapping?" (fxmapping? m1) #t)
(srfi224-check "fxmapping? false" (fxmapping? '((1 . a))) #f)
(srfi224-check "fxmapping-empty? true" (fxmapping-empty? empty-m) #t)
(srfi224-check "fxmapping-empty? false" (fxmapping-empty? m1) #f)
(srfi224-check "fxmapping-size" (fxmapping-size m1) 3)
(srfi224-check "fxmapping->alist" (fxmapping->alist m1) '((-1 . a) (1 . b) (3 . c)))
(srfi224-check "fxmapping->decreasing-alist" (fxmapping->decreasing-alist m1) '((3 . c) (1 . b) (-1 . a)))

(srfi224-check "alist->fxmapping"
               (fxmapping->alist (alist->fxmapping '((2 . x) (1 . y) (2 . z))))
               '((1 . y) (2 . x)))
(srfi224-check "alist->fxmapping/combinator"
               (fxmapping->alist (alist->fxmapping/combinator (lambda (k n o) (+ n o))
                                                              '((1 . 10) (2 . 20) (1 . 5))))
               '((1 . 15) (2 . 20)))

(srfi224-check "fxmapping-unfold"
               (fxmapping->alist
                (fxmapping-unfold (lambda (i) (= i 4))
                                  (lambda (i) (values i (* i 10)))
                                  (lambda (i) (+ i 1))
                                  1))
               '((1 . 10) (2 . 20) (3 . 30)))

(call-with-values
    (lambda ()
      (fxmapping-accumulate
       (lambda (stop i)
         (if (= i 4)
             (stop 'done)
             (cons i (cons (* i i) (list (+ i 1))))))
       1))
  (lambda (fm tag)
    (srfi224-check "accumulate map" (fxmapping->alist fm) '((1 . 1) (2 . 4) (3 . 9)))
    (srfi224-check "accumulate tag" tag 'done)))

;; 2. Predicates & Accessors
(define cmp (make-default-comparator))
(define ma (fxmapping 1 'a 2 'b))
(define mb (fxmapping 1 'a 2 'b 3 'c))
(define mc (fxmapping 1 'a 2 'b 3 'c 4 'd))
(define md (fxmapping 10 'x 20 'y))

(srfi224-check "contains? true" (fxmapping-contains? m1 -1) #t)
(srfi224-check "contains? false" (fxmapping-contains? m1 99) #f)
(srfi224-check "disjoint? true" (fxmapping-disjoint? ma md) #t)
(srfi224-check "disjoint? false" (fxmapping-disjoint? ma mb) #f)
(srfi224-check "fxmapping=?" (fxmapping=? cmp ma (fxmapping 2 'b 1 'a)) #t)
(srfi224-check "fxmapping=? diff val" (fxmapping=? cmp ma (fxmapping 1 'z 2 'b)) #f)
(srfi224-check "fxmapping<?" (fxmapping<? cmp ma mb mc) #t)
(srfi224-check "fxmapping<=?" (fxmapping<=? cmp ma ma mb) #t)
(srfi224-check "fxmapping>?" (fxmapping>? cmp mc mb ma) #t)
(srfi224-check "fxmapping>=?" (fxmapping>=? cmp mc mc mb) #t)

(srfi224-check "ref hit" (fxmapping-ref m1 1) 'b)
(srfi224-check "ref fail" (fxmapping-ref m1 99 (lambda () 'miss)) 'miss)
(srfi224-check "ref success" (fxmapping-ref m1 1 (lambda () 'miss) (lambda (v) (list 'ok v))) '(ok b))
(srfi224-check "ref/default hit" (fxmapping-ref/default m1 3 'none) 'c)
(srfi224-check "ref/default miss" (fxmapping-ref/default m1 99 'none) 'none)

(call-with-values (lambda () (fxmapping-min m1))
  (lambda (k v)
    (srfi224-check "min" (cons k v) '(-1 . a))))
(call-with-values (lambda () (fxmapping-max m1))
  (lambda (k v)
    (srfi224-check "max" (cons k v) '(3 . c))))

;; 3. Updaters
(srfi224-check "adjoin" (fxmapping->alist (fxmapping-adjoin ma 2 'z 3 'c)) '((1 . a) (2 . b) (3 . c)))
(srfi224-check "set" (fxmapping->alist (fxmapping-set ma 2 'z 3 'c)) '((1 . a) (2 . z) (3 . c)))
(srfi224-check "adjoin/comb"
               (fxmapping->alist (fxmapping-adjoin/combinator (fxmapping 1 10 2 20)
                                                              (lambda (k n o) (+ n o))
                                                              2 5 3 30))
               '((1 . 10) (2 . 25) (3 . 30)))
(srfi224-check "adjust"
               (fxmapping->alist (fxmapping-adjust (fxmapping 1 10 2 20) 2 (lambda (k v) (* v 3))))
               '((1 . 10) (2 . 60)))
(srfi224-check "delete" (fxmapping->alist (fxmapping-delete mc 2 4)) '((1 . a) (3 . c)))
(srfi224-check "delete-all" (fxmapping->alist (fxmapping-delete-all mc '(1 3))) '((2 . b) (4 . d)))
(srfi224-check "update replace"
               (fxmapping->alist (fxmapping-update ma 2 (lambda (k v rep del) (rep 'B))))
               '((1 . a) (2 . B)))
(srfi224-check "update delete"
               (fxmapping->alist (fxmapping-update ma 2 (lambda (k v rep del) (del))))
               '((1 . a)))
(call-with-values
    (lambda ()
      (fxmapping-alter ma 3
                       (lambda (ins ign) (ins 'c 'added))
                       (lambda (k v rep del) (del 'bad))))
  (lambda (fm obj)
    (srfi224-check "alter insert" (fxmapping->alist fm) '((1 . a) (2 . b) (3 . c)))
    (srfi224-check "alter obj" obj 'added)))
(call-with-values (lambda () (fxmapping-pop-min mb))
  (lambda (k v r)
    (srfi224-check "pop-min kv" (cons k v) '(1 . a))
    (srfi224-check "pop-min rest" (fxmapping->alist r) '((2 . b) (3 . c)))))
(call-with-values (lambda () (fxmapping-pop-max mb))
  (lambda (k v r)
    (srfi224-check "pop-max kv" (cons k v) '(3 . c))
    (srfi224-check "pop-max rest" (fxmapping->alist r) '((1 . a) (2 . b)))))

;; 4. Iteration, Mapping & Filtering
(define mn (fxmapping 1 10 2 20 3 30 4 40))
(srfi224-check "count" (fxmapping-count (lambda (k v) (even? k)) mn) 2)
(srfi224-check "any? true" (fxmapping-any? (lambda (k v) (= v 30)) mn) #t)
(srfi224-check "every? true" (fxmapping-every? (lambda (k v) (= v (* k 10))) mn) #t)
(call-with-values (lambda () (fxmapping-find (lambda (k v) (> v 25)) mn (lambda () (values #f #f))))
  (lambda (k v) (srfi224-check "find" (cons k v) '(3 . 30))))
(srfi224-check "keys" (fxmapping-keys mn) '(1 2 3 4))
(srfi224-check "values" (fxmapping-values mn) '(10 20 30 40))
(srfi224-check "map" (fxmapping->alist (fxmapping-map (lambda (k v) (+ v 1)) mn)) '((1 . 11) (2 . 21) (3 . 31) (4 . 41)))
(srfi224-check "map->list" (fxmapping-map->list (lambda (k v) (+ k v)) mn) '(11 22 33 44))
(srfi224-check "fold" (fxmapping-fold (lambda (k v acc) (cons k acc)) '() mn) '(4 3 2 1))
(srfi224-check "fold-right" (fxmapping-fold-right (lambda (k v acc) (cons k acc)) '() mn) '(1 2 3 4))
(srfi224-check "filter" (fxmapping->alist (fxmapping-filter (lambda (k v) (even? k)) mn)) '((2 . 20) (4 . 40)))
(srfi224-check "remove" (fxmapping->alist (fxmapping-remove (lambda (k v) (even? k)) mn)) '((1 . 10) (3 . 30)))
(call-with-values (lambda () (fxmapping-partition (lambda (k v) (<= k 2)) mn))
  (lambda (lo hi)
    (srfi224-check "partition lo" (fxmapping-keys lo) '(1 2))
    (srfi224-check "partition hi" (fxmapping-keys hi) '(3 4))))
(srfi224-check "relation-map"
               (fxmapping->alist (fxmapping-relation-map (lambda (k v) (values (* k 10) (+ v 1))) (fxmapping 1 2 3 4)))
               '((10 . 3) (30 . 5)))

;; 5. Set Operations & Intervals & Split
(define x1 (fxmapping 1 10 2 20 3 30))
(define x2 (fxmapping 2 200 3 300 4 400))
(srfi224-check "union left-biased" (fxmapping->alist (fxmapping-union x1 x2)) '((1 . 10) (2 . 20) (3 . 30) (4 . 400)))
(srfi224-check "union/comb" (fxmapping->alist (fxmapping-union/combinator (lambda (k a b) (+ a b)) x1 x2)) '((1 . 10) (2 . 220) (3 . 330) (4 . 400)))
(srfi224-check "intersection" (fxmapping->alist (fxmapping-intersection x1 x2)) '((2 . 20) (3 . 30)))
(srfi224-check "intersection/comb" (fxmapping->alist (fxmapping-intersection/combinator (lambda (k a b) (+ a b)) x1 x2)) '((2 . 220) (3 . 330)))
(srfi224-check "difference" (fxmapping->alist (fxmapping-difference x1 x2)) '((1 . 10)))
(srfi224-check "xor" (fxmapping->alist (fxmapping-xor x1 x2)) '((1 . 10) (4 . 400)))

(srfi224-check "open-interval" (fxmapping-keys (fxmapping-open-interval mn 1 4)) '(2 3))
(srfi224-check "closed-interval" (fxmapping-keys (fxmapping-closed-interval mn 1 3)) '(1 2 3))
(srfi224-check "open-closed" (fxmapping-keys (fxmapping-open-closed-interval mn 1 3)) '(2 3))
(srfi224-check "closed-open" (fxmapping-keys (fxmapping-closed-open-interval mn 1 3)) '(1 2))
(srfi224-check "submapping=" (fxmapping->alist (fxsubmapping= mn 2)) '((2 . 20)))
(srfi224-check "submapping<" (fxmapping-keys (fxsubmapping< mn 3)) '(1 2))
(srfi224-check "submapping<=" (fxmapping-keys (fxsubmapping<= mn 3)) '(1 2 3))
(srfi224-check "submapping>" (fxmapping-keys (fxsubmapping> mn 2)) '(3 4))
(srfi224-check "submapping>=" (fxmapping-keys (fxsubmapping>= mn 2)) '(2 3 4))
(call-with-values (lambda () (fxmapping-split mn 2))
  (lambda (l r)
    (srfi224-check "split left" (fxmapping-keys l) '(1 2))
    (srfi224-check "split right" (fxmapping-keys r) '(3 4))))

;; 6. Generators & Stress Test
(let ((g (fxmapping->generator mn 2 4)))
  (srfi224-check "gen 1" (g) '(2 . 20))
  (srfi224-check "gen 2" (g) '(3 . 30))
  (srfi224-check "gen eof" (eof-object? (g)) #t))
(let ((gd (fxmapping->decreasing-generator (fxmapping 1 'a 2 'b))))
  (srfi224-check "dec-gen 1" (gd) '(2 . b))
  (srfi224-check "dec-gen 2" (gd) '(1 . a))
  (srfi224-check "dec-gen eof" (eof-object? (gd)) #t))

(let ((big (fxmapping-unfold (lambda (i) (= i 50))
                             (lambda (i) (values i (* i 2)))
                             (lambda (i) (+ i 1))
                             -50)))
  (srfi224-check "stress size" (fxmapping-size big) 100)
  (srfi224-check "stress ref" (fxmapping-ref big 25) 50))

(display "SRFI 224 tests: ")
(display *srfi224-pass*)
(display " passed, ")
(display *srfi224-fail*)
(display " failed")
(newline)
(if (= *srfi224-fail* 0)
    (exit 0)
    (exit 1))
