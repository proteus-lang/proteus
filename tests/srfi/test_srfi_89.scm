;;; =======================================================================
;;; SRFI 89: Optional positional and named parameters test suite (Issue #1174)
;;; =======================================================================

(import (scheme base) (scheme write) (srfi 88) (srfi 89))

(define *pass* 0)
(define *fail* 0)

(define (check name expected actual)
  (if (equal? expected actual)
      (set! *pass* (+ *pass* 1))
      (begin
        (set! *fail* (+ *fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

(define (check-error name thunk)
  (let ((raised #f))
    (guard (e (else (set! raised #t)))
      (thunk))
    (if raised
        (set! *pass* (+ *pass* 1))
        (begin
          (set! *fail* (+ *fail* 1))
          (display "FAIL (expected error): ")
          (display name)
          (newline)))))

;; 1. Required positional only, empty formals, single rest identifier
(define* (f-empty) 'ok)
(define* (f-req a b) (list a b))
(define f-rest-only (lambda* args args))

(check "empty formals" 'ok (f-empty))
(check "req positional" '(1 2) (f-req 1 2))
(check "single rest only" '(1 2 3) (f-rest-only 1 2 3))
(check "single rest empty" '() (f-rest-only))

;; 2. Optional positional with sequential let* scoping & lazy default eval
(define *side-count* 0)
(define (bump v)
  (set! *side-count* (+ *side-count* 1))
  v)

(define* (f-opt a (b (bump 10)) (c (+ a b)))
  (list a b c))

(check "opt pos all provided (lazy)" '(1 2 3) (f-opt 1 2 3))
(check "opt pos lazy counter 0" 0 *side-count*)
(check "opt pos default c" '(1 2 3) (f-opt 1 2))
(check "opt pos default c counter 0" 0 *side-count*)
(check "opt pos default b and c" '(1 10 11) (f-opt 1))
(check "opt pos default b counter 1" 1 *side-count*)

;; 3. Explicit #f and '() must NOT trigger default
(define* (f-falsy (a 10) (b 20) (x: x 30) (y: y 40))
  (list a b x y))

(check "explicit #f/'() pos" '(#f () 30 40) (f-falsy #f '()))
(check "explicit #f/'() named" '(10 20 #f ()) (f-falsy x: #f y: '()))
(check "explicit #f/'() all" '(#f () () #f) (f-falsy #f '() y: #f x: '()))

;; 4. Required & optional named parameters in arbitrary order
(define* (f-named (a: a) (b: b 20) (c: c (+ a b)))
  (list a b c))

(check "named req only" '(5 20 25) (f-named a: 5))
(check "named all reversed" '(1 2 3) (f-named c: 3 b: 2 a: 1))
(check "named partial" '(4 9 13) (f-named b: 9 a: 4))

;; 5. pos-first combined with named (including skipping opt pos via keyword)
(define* (g-pos-first x (y 2) (a: a 10) (b: b (+ x y a)))
  (list x y a b))

(check "pos-first minimal" '(1 2 10 13) (g-pos-first 1))
(check "pos-first skip opt pos" '(1 2 5 8) (g-pos-first 1 a: 5))
(check "pos-first all" '(1 3 5 9) (g-pos-first 1 3 b: 9 a: 5))

;; 6. named-first combined with positional
(define* (h-named-first (a: a 1) (b: b 2) x (y 3))
  (list a b x y))

(check "named-first no kw" '(1 2 10 3) (h-named-first 10))
(check "named-first no kw all pos" '(1 2 10 20) (h-named-first 10 20))
(check "named-first with kw" '(7 2 10 20) (h-named-first a: 7 10 20))
(check "named-first kw reversed" '(7 8 10 3) (h-named-first b: 8 a: 7 10))

;; 7. . rest combined with positional & named (pos-first and named-first)
(define* (r-pos-first x (a: a 1) . rest)
  (list x a rest))
(define* (r-named-first (a: a 1) x . rest)
  (list a x rest))

(check "rest pos-first basic" '(1 1 (2 3)) (r-pos-first 1 2 3))
(check "rest pos-first with kw" '(1 9 (2 3)) (r-pos-first 1 a: 9 2 3))
(check "rest named-first with kw" '(9 1 (2 3)) (r-named-first a: 9 1 2 3))
(check "rest named-first empty" '(1 5 ()) (r-named-first 5))

;; 8. Curried define* and variable define*
(define* ((adder (x 1)) (y 2)) (+ x y))
(define* var-def 42)

(check "curried default/default" 3 ((adder)))
(check "curried arg/default" 12 ((adder 10)))
(check "curried arg/arg" 15 ((adder 10) 5))
(check "var define*" 42 var-def)

;; 9. Internal define* (fixed arity) and nested lambda* in default expression and body
(define (outer-fixed x)
  (define* (add-x y) (+ x y))
  (add-x 10))
(define* (outer-nested-def x (y (+ x 1)) (f (lambda* ((z 10)) (+ y z))))
  (f))

(check "internal define* fixed arity" 15 (outer-fixed 5))
(check "nested lambda* in default" 16 (outer-nested-def 5))
(check "nested lambda* override" 110 (outer-nested-def 5 6 (lambda* ((z 10)) (+ 100 z))))

;; 9b. Internal variadic / optional / keyword define* in tail position (Issue #1223)
(define (outer-opt-var x)
  (define* (inner a (b 10) (k: k 1) . rest)
    (list x a b k rest))
  (inner 2))
(define (outer-kw-var x)
  (define* (inner a (b 10) (k: k 1) . rest)
    (list x a b k rest))
  (inner 2 3 k: 9 4 5))
(define (outer-rest-var x)
  (define* (inner . args) args)
  (inner x 2 3))
(define (outer-rest-var-empty x)
  (define* (inner . args) args)
  (inner))

(check "internal define* opt/kw/rest default" '(5 2 10 1 ()) (outer-opt-var 5))
(check "internal define* opt/kw/rest full" '(5 2 3 9 (4 5)) (outer-kw-var 5))
(check "internal define* rest-only 3 args" '(7 2 3) (outer-rest-var 7))
(check "internal define* rest-only 0 args" '() (outer-rest-var-empty 7))

;; 10. Keyword passed as positional value when NO named parameters exist
(define* (k-pos (x 0)) x)
(check "kw as pos value (no named)" #t (eq? (k-pos foo:) foo:))

;; 11. Runtime error cases (Fail-Closed)
(check-error "missing req positional" (lambda () (g-pos-first)))
(check-error "missing req named" (lambda () (f-named b: 2)))
(check-error "unknown keyword" (lambda () (f-named a: 1 z: 9)))
(check-error "duplicate keyword" (lambda () (f-named a: 1 a: 2)))
(check-error "dangling keyword missing value" (lambda () (f-named a: 1 b:)))
(check-error "too many positional args after opt" (lambda () (f-opt 1 2 3 4)))
(check-error "missing req positional (named-first)" (lambda () (h-named-first a: 1)))

(display "SRFI 89 tests: ")
(display *pass*)
(display " passed, ")
(display *fail*)
(display " failed")
(newline)
(if (> *fail* 0) (exit 1))
