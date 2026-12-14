;;; =======================================================================
;;; Proteus SRFI 27 Test Suite (getrandom Entropy & PRNG - #1119)
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 27))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

(define (run-srfi-27-tests)
  ;; 1. Default random source & range invariants
  (assert-true "default-random-source" (random-source? default-random-source))
  (let loop ((i 0))
    (if (< i 50)
        (let ((r (random-integer 100))
              (f (random-real)))
          (assert-true "random-integer in [0,100)" (and (>= r 0) (< r 100)))
          (assert-true "random-real in [0,1)" (and (>= f 0.0) (< f 1.0)))
          (loop (+ i 1)))))

  ;; 2. Deterministic pseudo-randomize & state save/restore
  (let ((s1 (make-random-source))
        (s2 (make-random-source)))
    (random-source-pseudo-randomize! s1 42 7)
    (random-source-pseudo-randomize! s2 42 7)
    (let ((g1 (random-source-make-integers s1))
          (g2 (random-source-make-integers s2)))
      (assert-eq "determ 0" (g1 1000000) (g2 1000000))
      (assert-eq "determ 1" (g1 1000000) (g2 1000000))
      (let ((saved (random-source-state-ref s1))
            (next-expected (g1 1000000)))
        (g1 1000000)
        (random-source-state-set! s1 saved)
        (assert-eq "state restore exact" next-expected (g1 1000000)))))

  ;; 3. Kernel entropy seeding via sys-getrandom (CWE-338)
  (let ((sa (make-random-source))
        (sb (make-random-source)))
    (random-source-randomize! sa)
    (random-source-randomize! sb)
    (let ((ga (random-source-make-integers sa))
          (gb (random-source-make-integers sb)))
      ;; 64-bit random comparison (collision probability ~ 2^-64)
      (assert-true "getrandom produces independent states"
                   (not (equal? (list (ga 1000000000) (ga 1000000000))
                                (list (gb 1000000000) (gb 1000000000)))))))

  ;; 4. Negative CWE-20 bounds validation
  (assert-true "reject random-integer 0"
               (guard (ex (else #t))
                 (random-integer 0)
                 #f))
  (assert-true "reject random-integer -5"
               (guard (ex (else #t))
                 (random-integer -5)
                 #f))
  (assert-true "reject all-zero random state"
               (guard (ex (else #t))
                 (random-source-state-set! (make-random-source) #(0 0 0 0))
                 #f)))

(run-srfi-27-tests)
(display "PASS\n")
(flush-output-port)
