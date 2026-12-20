;;; =======================================================================
;;; Proteus SRFI 252 & SRFI 64 Portable Import Test (Issues #1177 / #1178)
;;; Portable across tiered/trace/eval/cng/vm AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme complex)
        (scheme inexact)
        (srfi 27)
        (srfi 64)
        (srfi 194)
        (srfi 252)
        (prefix (srfi 252) p252:))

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

;; 1. Verify all 31 official symbols are exported and are procedures
(define (all-procs? xs)
  (let loop ((rest xs))
    (cond
      ((null? rest) #t)
      ((procedure? (car rest)) (loop (cdr rest)))
      (else #f))))

(assert-true "all 31 SRFI 252 exports are procedures"
  (all-procs?
   (list test-property test-property-expect-fail test-property-skip
         test-property-error test-property-error-type property-test-runner
         boolean-generator bytevector-generator char-generator string-generator
         symbol-generator complex-generator integer-generator number-generator
         rational-generator real-generator exact-complex-generator
         exact-integer-complex-generator exact-integer-generator
         exact-number-generator exact-rational-generator exact-real-generator
         inexact-complex-generator inexact-integer-generator
         inexact-number-generator inexact-rational-generator
         inexact-real-generator list-generator-of pair-generator-of
         procedure-generator-of vector-generator-of)))

(assert-true "property-test-runner is runner" (test-runner? (p252:property-test-runner)))

;; 2. Verify determinism via SRFI 27/194 random source control
(let ((s1 (make-random-source))
      (s2 (make-random-source)))
  (random-source-pseudo-randomize! s1 2026 1178)
  (random-source-pseudo-randomize! s2 2026 1178)
  (let ((v1 (with-random-source s1 (lambda () ((exact-integer-generator 10 200)))))
        (v2 (parameterize ((current-random-source s2)) ((p252:exact-integer-generator 10 200)))))
    (assert-eq "determinism with-random-source == parameterize" v1 v2)))

;; 3. Verify leading edges and exact-integer-generator bounds
(assert-eq "boolean edge 1" #t ((boolean-generator)))
(assert-eq "list-generator-of edge" '() ((list-generator-of (boolean-generator))))
(assert-eq "vector-generator-of edge" '#() ((vector-generator-of (boolean-generator))))
(let ((g (p252:exact-integer-generator 10 20)))
  (let loop ((i 0))
    (if (< i 200)
        (let ((v (g)))
          (assert-true "exact-integer-generator in [10,20]" (and (>= v 10) (<= v 20)))
          (loop (+ i 1))))))

;; 4. Verify all property forms and exact SRFI 64 counts via null runner
(let ((r (test-runner-null))
      (err-prop (lambda (x) (error "boom" x)))
      (cnt (list 0)))
  (test-with-runner r
    (test-begin "srfi-252-import-counts")
    (assert-true "pass prop"
                 (test-property "add-comm"
                                (lambda (a b) (= (+ a b) (+ b a)))
                                (list (exact-integer-generator -50 50)
                                      (exact-integer-generator -50 50))
                                20))
    (assert-true "error prop"
                 (test-property-error "always-err" err-prop (list (boolean-generator)) 10))
    (assert-true "error-type predicate pass"
                 (test-property-error-type error-object? "err-pred-ok" err-prop (list (boolean-generator)) 10))
    (assert-true "error-type normal return fails"
                 (not (test-property-error-type error-object? "err-pred-no-raise" (lambda (x) #t) (list (boolean-generator)) 5)))
    (assert-true "fail prop"
                 (not (test-property "always-fail" (lambda (x) #f) (list (boolean-generator)) 5)))
    (assert-true "skip prop"
                 (test-property-skip "skip-it" (lambda (x) #f) (list (boolean-generator)) 5))
    (assert-true "xfail prop"
                 (test-property-expect-fail "all-fail" (lambda (x) #f) (list (boolean-generator)) 5))
    (assert-true "xpass prop"
                 (not (test-property-expect-fail
                       "sometimes-pass"
                       (lambda (x)
                         (set-car! cnt (+ (car cnt) 1))
                         (= (car cnt) 3))
                       (list (boolean-generator))
                       5)))
    (test-end "srfi-252-import-counts"))
  (assert-eq "pass-count" 3 (test-runner-pass-count r))
  (assert-eq "fail-count" 2 (test-runner-fail-count r))
  (assert-eq "skip-count" 1 (test-runner-skip-count r))
  (assert-eq "xfail-count" 1 (test-runner-xfail-count r))
  (assert-eq "xpass-count" 1 (test-runner-xpass-count r)))

;; 5. Verify finite generator EOF raises error
(let ((raised? (guard (ex (else #t))
                 (let ((n (list 0)))
                   (test-property "eof-test"
                                  (lambda (x) #t)
                                  (list (lambda ()
                                          (if (>= (car n) 2)
                                              (eof-object)
                                              (begin
                                                (set-car! n (+ (car n) 1))
                                                (car n)))))
                                  5))
                 #f)))
  (assert-true "finite generator EOF raised" raised?))

(display "PASS\n")
