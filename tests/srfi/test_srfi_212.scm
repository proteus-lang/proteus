;;; =======================================================================
;;; SRFI 212 (Identifier Aliasing) Test Suite
;;; Path: tests/srfi/test_srfi_212.scm
;;; =======================================================================

(define *srfi212-pass* 0)
(define *srfi212-fail* 0)

(define (srfi212-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi212-pass* (+ *srfi212-pass* 1))
      (begin
        (set! *srfi212-fail* (+ *srfi212-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Top-level variable & function alias
(define orig-val 42)
(alias alt-val orig-val)
(srfi212-check "top-level var alias" alt-val 42)

(define (orig-fn x) (* x 3))
(alias alt-fn orig-fn)
(srfi212-check "top-level fn alias" (alt-fn 7) 21)

;; 2. Top-level macro alias
(define-syntax orig-mac
  (syntax-rules ()
    ((orig-mac x) (+ x 100))))
(alias alt-mac orig-mac)
(srfi212-check "top-level macro alias" (alt-mac 5) 105)

;; 3. Internal definition alias with bidirectional set! sharing
(srfi212-check "internal var alias set! sharing"
               (let ()
                 (define a 1)
                 (alias b a)
                 (set! b 10)
                 (let ((r1 (list a b)))
                   (set! a 20)
                   (list r1 (list a b))))
               '((10 10) (20 20)))

;; 4. Chained aliases with set! sharing
(srfi212-check "chained aliases set! sharing"
               (let ()
                 (define a 5)
                 (alias b a)
                 (alias c b)
                 (set! c 99)
                 (list a b c))
               '(99 99 99))

;; 5. Internal macro alias inside let
(srfi212-check "internal macro alias"
               (let ((base 10))
                 (alias m orig-mac)
                 (m base))
               110)

;; 6. Shadowing safety
(srfi212-check "shadowing alias leaves original intact"
               (let ()
                 (define a 7)
                 (alias b a)
                 (let ((b 999))
                   (list a b)))
               '(7 999))

;; 7. Internal function alias inside lambda
(srfi212-check "internal fn alias in lambda"
               ((lambda (k)
                  (define (double x) (* x 2))
                  (alias twice double)
                  (twice (+ k 1)))
                4)
               10)

(display "SRFI 212: ")
(display *srfi212-pass*)
(display " passed, ")
(display *srfi212-fail*)
(display " failed\n")
(if (> *srfi212-fail* 0) (exit 1))
