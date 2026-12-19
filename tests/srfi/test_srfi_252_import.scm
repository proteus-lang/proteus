;;; =======================================================================
;;; Proteus SRFI 252 & SRFI 64 Portable Import Test (Issue #1177)
;;; Portable across tiered/trace/eval/cng/vm AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 64)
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

;; 1. Verify seed control and prefixed import
(assert-eq "seed set/get" 20261177 (property-random-seed-set! 20261177))
(assert-eq "prefixed seed get" 20261177 (p252:property-random-seed-get))
(assert-true "property-test-runner is runner" (test-runner? (property-test-runner)))

;; 2. Verify exact-integer-generator strict bounds
(let ((g (p252:exact-integer-generator 10 20)))
  (let loop ((i 0))
    (if (< i 200)
        (let ((v (g)))
          (assert-true "exact-integer-generator in [10,20]" (and (>= v 10) (<= v 20)))
          (loop (+ i 1))))))

;; 3. Verify all property forms and exact SRFI 64 counts via null runner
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

;; 4. Verify finite generator EOF raises error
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
