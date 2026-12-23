;;; =======================================================================
;;; SRFI 210 (Procedures and Syntax for Multiple Values) Test Suite
;;; Path: tests/srfi/test_srfi_210.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 210))

(define *srfi210-pass* 0)
(define *srfi210-fail* 0)

(define (srfi210-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi210-pass* (+ *srfi210-pass* 1))
      (begin
        (set! *srfi210-fail* (+ *srfi210-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. list-values, vector-values, box-values, value, identity
(srfi210-check "list-values"
               (call-with-values (lambda () (list-values '(1 2 3))) list)
               '(1 2 3))
(srfi210-check "vector-values"
               (call-with-values (lambda () (vector-values '#(4 5 6))) list)
               '(4 5 6))
(srfi210-check "box-values single"
               (call-with-values (lambda () (box-values (box/mv 42))) list)
               '(42))
(srfi210-check "box-values multi"
               (call-with-values (lambda () (box-values (box/mv (values 7 8 9)))) list)
               '(7 8 9))
(srfi210-check "value" (value 1 'a 'b 'c) 'b)
(srfi210-check "identity multi"
               (call-with-values (lambda () (identity 10 20)) list)
               '(10 20))

;; 2. compose-left, compose-right, map-values
(define (split-pair x) (values (+ x 1) (* x 2)))
(srfi210-check "compose-left"
               ((compose-left split-pair +) 5)
               16)
(srfi210-check "compose-right"
               ((compose-right + split-pair) 5)
               16)
(srfi210-check "map-values"
               (call-with-values
                 (lambda () ((map-values (lambda (x) (* x 3))) 1 2 3))
                 list)
               '(3 6 9))

;; 3. bind/list, bind/box, bind, bind/mv
(srfi210-check "bind/list"
               (call-with-values
                 (lambda () (bind/list '(2 3) (lambda (a b) (values (+ a b) (* a b))) +))
                 list)
               '(11))
(srfi210-check "bind/box"
               (call-with-values
                 (lambda () (bind/box (box/mv (values 2 4)) (lambda (a b) (values (* a 10) (+ b 1)))))
                 list)
               '(20 5))
(srfi210-check "bind"
               (bind 5 split-pair (lambda (a b) (+ a b)))
               16)
(srfi210-check "bind/mv"
               (bind/mv (values 3 4) (lambda (a b) (values (+ a b) (* a b))) +)
               19)

;; 4. apply/mv, call/mv
(srfi210-check "apply/mv 0 leading"
               (apply/mv + (values 1 2 3))
               6)
(srfi210-check "apply/mv 1 leading"
               (apply/mv list 'a (values 'b 'c))
               '(a b c))
(srfi210-check "apply/mv multi leading"
               (apply/mv + 10 20 (values 3 4))
               37)
(srfi210-check "call/mv multi producers"
               (call/mv list (values 1 2) 3 (values 4 5))
               '(1 2 3 4 5))

;; 5. list/mv, vector/mv, box/mv, value/mv, coarity
(srfi210-check "list/mv" (list/mv 1 2 (values 3 4)) '(1 2 3 4))
(srfi210-check "vector/mv" (vector/mv 1 (values 2 3)) '#(1 2 3))
(srfi210-check "value/mv" (value/mv 2 'a (values 'b 'c 'd)) 'c)
(srfi210-check "coarity 0" (coarity (values)) 0)
(srfi210-check "coarity 3" (coarity (values 1 2 3)) 3)

;; 6. set!-values (fixed and dotted)
(srfi210-check "set!-values fixed"
               (let ((sv-a 0) (sv-b 0))
                 (set!-values (sv-a sv-b) (values 11 22))
                 (list sv-a sv-b))
               '(11 22))

(srfi210-check "set!-values dotted"
               (let ((sv-h 0) (sv-r '()))
                 (set!-values (sv-h . sv-r) (values 1 2 3 4))
                 (cons sv-h sv-r))
               '(1 2 3 4))

;; 7. with-values, case-receive
(srfi210-check "with-values"
               (with-values (values 6 7) *)
               42)
(srfi210-check "case-receive 1-arg"
               (case-receive (values 9)
                 ((a) (* a a))
                 ((a b) (+ a b)))
               81)
(srfi210-check "case-receive 2-arg"
               (case-receive (values 9 11)
                 ((a) (* a a))
                 ((a b) (+ a b)))
               20)

(display "SRFI 210: ")
(display *srfi210-pass*)
(display " passed, ")
(display *srfi210-fail*)
(display " failed\n")
(if (> *srfi210-fail* 0) (exit 1))
