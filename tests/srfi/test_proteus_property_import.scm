;;; =======================================================================
;;; Proteus (proteus property) & (proteus property shrinker) Import Test
;;; Issue #1179 — Portable across all 5 interpreter modes + AOT ELF.
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 27)
        (srfi 64)
        (srfi 194)
        (srfi 252)
        (proteus property shrinker)
        (proteus property)
        (prefix (proteus property) pp:))

(define (assert-true msg v)
  (if (not v)
      (begin (display "FAIL: ") (display msg) (newline) (exit 1))))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ") (display msg)
        (display " expected=") (write expected)
        (display " actual=") (write actual)
        (newline)
        (exit 1))))

;; 1. Verify seed control and prefixed import
(assert-eq "with-property-seed"
           (with-property-seed 1179 (lambda () ((exact-integer-range-generator 0 100))))
           (pp:with-property-seed 1179 (lambda () ((pp:exact-integer-range-generator 0 100)))))

;; 2. Verify practical generators & legacy aliases
(assert-true "choose-from" (and (memq ((choose-from '(a b c))) '(a b c)) #t))
(assert-true "one-of" (eq? 'ok ((one-of (lambda () 'ok)))))
(assert-true "weighted-generator" (eq? 'w ((weighted-generator (list (cons 5 (choose-from '(w))))))))
(assert-true "fixnum-boundary" (exact? ((fixnum-boundary-generator))))
(assert-true "bignum" (exact? ((bignum-generator))))
(assert-true "ieee754-flonum" (inexact? ((ieee754-flonum-generator))))
(assert-true "unicode-char" (char? ((unicode-char-generator))))
(assert-true "pair-generator alias" (pair? ((pair-generator (boolean-generator) (boolean-generator)))))
(assert-true "list-generator alias" (list? ((list-generator (boolean-generator) 4))))
(assert-true "vector-generator alias" (vector? ((vector-generator (boolean-generator) 4))))

;; 3. Verify shrinker + test-property/shrink + parameterize
(assert-eq "shrink-failing-args"
           '(50)
           (car (shrink-failing-args '(999) (lambda (n) (>= n 50)) 200)))

(let ((r (test-runner-null))
      (saved (cons '() '())))
  (test-runner-on-test-end! r (lambda (rn) (set-car! saved (test-result-ref rn 'counterexample))))
  (test-with-runner r
    (test-begin "pp-import-shrink")
    (assert-true "pass"
                 (test-property/shrink "id" (lambda (x) (boolean? x)) (list (boolean-generator)) 10))
    (assert-true "fail-shrink"
                 (not (test-property/shrink "lt-25" (lambda (n) (< n 25)) (list (exact-integer-range-generator 0 500)) 200)))
    (parameterize ((current-property-shrinker #f))
      (assert-true "disabled-shrinker"
                   (not (test-property/shrink "no-shrink" (lambda (n) (< n 25)) (list (exact-integer-range-generator 0 500)) 200))))
    (test-end "pp-import-shrink"))
  (assert-eq "pass-count" 1 (test-runner-pass-count r))
  (assert-eq "fail-count" 2 (test-runner-fail-count r)))

;; 4. Issue #1185: nested user-defined closures inside list/pair passed to AOT host procs
(define (my-gen-1185) 42)
(assert-true "issue-1185-test-property-nested-list"
             (let ((r (test-runner-null)))
               (test-with-runner r
                 (test-begin "i1185-tp")
                 (let ((ok (test-property "i1185-gen" (lambda (x) (= x 42)) (list my-gen-1185) 5)))
                   (test-end "i1185-tp")
                   ok))))
(assert-true "issue-1185-test-property-shrink-nested-list"
             (let ((r (test-runner-null)))
               (test-with-runner r
                 (test-begin "i1185-tps")
                 (let ((ok (test-property/shrink "i1185-gen-shrink" (lambda (x) (= x 42)) (list my-gen-1185) 5)))
                   (test-end "i1185-tps")
                   ok))))
(assert-eq "issue-1185-weighted-generator-nested-pair"
           42
           ((weighted-generator (list (cons 1 (lambda () 42))))))

(display "PASS\n")
