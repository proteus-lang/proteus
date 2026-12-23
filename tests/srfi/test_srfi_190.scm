;;; =======================================================================
;;; SRFI 190 (Coroutine Generators) Test Suite
;;; Path: tests/srfi/test_srfi_190.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context)
        (srfi 158) (srfi 190))

(define *srfi190-pass* 0)
(define *srfi190-fail* 0)

(define (srfi190-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi190-pass* (+ *srfi190-pass* 1))
      (begin
        (set! *srfi190-fail* (+ *srfi190-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Basic coroutine-generator
(let ((g-empty (coroutine-generator #f)))
  (srfi190-check "empty 1" (eof-object? (g-empty)) #t)
  (srfi190-check "empty 2" (eof-object? (g-empty)) #t))

(let ((g-one (coroutine-generator (yield 42))))
  (srfi190-check "single 1" (g-one) 42)
  (srfi190-check "single eof 1" (eof-object? (g-one)) #t)
  (srfi190-check "single eof 2" (eof-object? (g-one)) #t))

(let ((g-multi (coroutine-generator
                (yield 'a)
                (yield 'b)
                (yield 'c))))
  (srfi190-check "multi 1" (g-multi) 'a)
  (srfi190-check "multi 2" (g-multi) 'b)
  (srfi190-check "multi 3" (g-multi) 'c)
  (srfi190-check "multi eof 1" (eof-object? (g-multi)) #t)
  (srfi190-check "multi eof 2" (eof-object? (g-multi)) #t))

(srfi190-check "generator->list"
               (generator->list
                (coroutine-generator
                 (yield 1)
                 (yield 2)
                 (yield 3)
                 (yield 4)))
               '(1 2 3 4))

;; 2. define-coroutine-generator (fixed, variadic, curried)
(define-coroutine-generator (gen-range start end)
  (let loop ((i start))
    (if (< i end)
        (begin
          (yield i)
          (loop (+ i 1)))
        'done)))

(srfi190-check "define-coroutine-generator fixed"
               (generator->list (gen-range 3 8))
               '(3 4 5 6 7))

(define-coroutine-generator (gen-all . xs)
  (for-each yield xs))

(srfi190-check "define-coroutine-generator variadic + first-class yield"
               (generator->list (gen-all 10 20 30))
               '(10 20 30))

(srfi190-check "define-coroutine-generator variadic empty"
               (generator->list (gen-all))
               '())

(define-coroutine-generator ((make-step-gen step) start count)
  (let loop ((i 0) (v start))
    (if (< i count)
        (begin
          (yield v)
          (loop (+ i 1) (+ v step)))
        'done)))

(let ((by-3 (make-step-gen 3)))
  (srfi190-check "define-coroutine-generator curried"
                 (generator->list (by-3 1 5))
                 '(1 4 7 10 13)))

;; 3. Infinite generator
(define-coroutine-generator (gen-fibs)
  (let loop ((a 0) (b 1))
    (yield a)
    (loop b (+ a b))))

(srfi190-check "infinite fibs take 8"
               (generator->list (gtake (gen-fibs) 8))
               '(0 1 1 2 3 5 8 13))

;; 4. Nested coroutine generators & interleaved stepping
(define-coroutine-generator (gen-outer)
  (let ((inner (coroutine-generator
                (yield 10)
                (yield 20))))
    (yield 1)
    (let loop ()
      (let ((v (inner)))
        (if (eof-object? v)
            (yield 2)
            (begin
              (yield (+ v 5))
              (loop)))))))

(srfi190-check "nested coroutine generators"
               (generator->list (gen-outer))
               '(1 15 25 2))

(let ((g1 (gen-range 1 4))
      (g2 (gen-range 10 13)))
  (srfi190-check "interleaved g1 1" (g1) 1)
  (srfi190-check "interleaved g2 1" (g2) 10)
  (srfi190-check "interleaved g1 2" (g1) 2)
  (srfi190-check "interleaved g2 2" (g2) 11)
  (srfi190-check "interleaved g1 3" (g1) 3)
  (srfi190-check "interleaved g2 3" (g2) 12)
  (srfi190-check "interleaved g1 eof" (eof-object? (g1)) #t)
  (srfi190-check "interleaved g2 eof" (eof-object? (g2)) #t))

;; 5. Helper procedure calling yield
(define (emit-pair a b)
  (yield a)
  (yield b))

(srfi190-check "helper calling yield"
               (generator->list
                (coroutine-generator
                 (emit-pair 'x 'y)
                 (yield 'z)))
               '(x y z))

;; 6. dynamic-wind inside coroutine-generator
(let ((log '()))
  (define (record! s)
    (set! log (cons s log)))
  (let ((g (coroutine-generator
            (dynamic-wind
                (lambda () (record! 'in))
                (lambda ()
                  (yield 1)
                  (yield 2))
                (lambda () (record! 'out))))))
    (srfi190-check "dw step 1" (g) 1)
    (srfi190-check "dw step 2" (g) 2)
    (srfi190-check "dw step eof" (eof-object? (g)) #t)
    (srfi190-check "dw log"
                   (reverse log)
                   '(in out in out in out))))

;; 7. Calling yield outside coroutine-generator raises an error
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (yield 99))
  (srfi190-check "yield outside coroutine errors" caught #t))

(display "SRFI 190 tests: ")
(display *srfi190-pass*)
(display " passed, ")
(display *srfi190-fail*)
(display " failed")
(newline)
(if (= *srfi190-fail* 0)
    (exit 0)
    (exit 1))
