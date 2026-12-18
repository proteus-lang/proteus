;;; =======================================================================
;;; Proteus SRFI 144 & (scheme flonum) Portable Import Test (Issue #1152)
;;; Portable across tiered/trace/eval/cng/vm AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 144)
        (prefix (scheme flonum) sf:))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (assert-close msg actual expected tol)
  (if (not (and (flonum? actual)
                (flfinite? actual)
                (fl<=? (flabsdiff actual expected) tol)))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " actual=")
        (write actual)
        (display " expected=")
        (write expected)
        (newline)
        (exit 1))))

(define f1.5 (flonum 3/2))
(define tol (flonum 1/10000))

;; 1. Verify (srfi 144) make-flonum (x * 2^n) vs base constructor separation
(assert-true "srfi144 make-flonum 1.5 * 2^3 = 12.0"
             (fl=? (make-flonum f1.5 3) (flonum 12)))
(assert-true "(scheme flonum) prefixed make-flonum 1.5 * 2^3 = 12.0"
             (sf:fl=? (sf:make-flonum f1.5 3) (sf:flonum 12)))

;; 2. Verify constants across both module names
(assert-true "fl-pi = sf:fl-pi" (fl=? fl-pi sf:fl-pi))
(assert-true "fl-fast-fl+* boolean" (boolean? fl-fast-fl+*))
(assert-true "fl-greatest positive" (flpositive? fl-greatest))
(assert-true "fl-least positive" (flpositive? fl-least))

;; 3. Verify arithmetic, transcendental & special functions via module imports
(assert-close "flexp 1 ~ fl-e" (flexp (flonum 1)) fl-e tol)
(assert-close "flsin fl-pi/2 ~ 1" (sf:flsin sf:fl-pi/2) (flonum 1) tol)
(assert-close "flgamma 0.5 ~ fl-gamma-1/2" (flgamma (flonum 1/2)) fl-gamma-1/2 tol)
(assert-close "flfirst-bessel 0 1" (flfirst-bessel 0 (flonum 1)) (flonum 765198/1000000) tol)
(assert-close "flsecond-bessel 0 1" (flsecond-bessel 0 (flonum 1)) (flonum 88257/1000000) tol)
(assert-close "flerf 1" (flerf (flonum 1)) (flonum 842701/1000000) tol)

;; 4. Verify multi-value returns
(call-with-values
  (lambda () (flnormalized-fraction-exponent f1.5))
  (lambda (m e)
    (assert-true "norm 1.5 mantissa" (fl=? m (flonum 3/4)))
    (assert-true "norm 1.5 exponent" (= e 1))))

(call-with-values
  (lambda () (flremquo (flonum 7) (flonum 2)))
  (lambda (r q)
    (assert-true "remquo 7 2 rem = -1" (fl=? r (flonum -1)))
    (assert-true "remquo 7 2 quo = 4" (= q 4))))

(display "PASS\n")
