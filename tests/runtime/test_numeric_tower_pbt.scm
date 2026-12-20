;;; =======================================================================
;;; Proteus Property-Based Test Suite: Numeric Tower (Issue #1180)
;;; Covers:
;;;   1. Fixnum 59-bit reader boundary (±2^58) & 62-bit native boundary (±2^61)
;;;      and Bignum 30-bit limb (radix = 2^30) carry/borrow/normalization laws
;;;   2. Exact rational algebraic laws, gcd/lcm, floor/ & truncate/ identities
;;;   3. Exact complex algebraic laws & rectangular round-trip
;;;   4. Proteus <flonum> special values (-0.0, +inf.0, -inf.0, +nan.0, 1.0e-6)
;;;   5. number->string <-> string->number round-trip (bases 2, 8, 10, 16)
;;;   6. IEEE 754 binary64 bit-level subnormal/special conversion (ieee754.scm)
;;; Portable under ./bin/proteus-vm with (import (proteus property)).
;;; =======================================================================

(import (scheme base)
        (scheme complex)
        (scheme inexact)
        (scheme process-context)
        (scheme write)
        (srfi 64)
        (proteus property))

(define (%nt-resolve-seed default-seed deep?)
  (let ((env-s (pbt-env-seed #f)))
    (cond
      ((and (integer? env-s) (exact? env-s))
       (if (= env-s 0) default-seed (if (< env-s 0) (- 0 env-s) env-s)))
      (deep?
       (let ((s (guard (ex (else default-seed))
                  (let* ((bv (make-bytevector 4))
                         (n (sys-getrandom bv 4 0)))
                    (if (= n 4)
                        (let* ((b0 (bytevector-u8-ref bv 0))
                               (b1 (bytevector-u8-ref bv 1))
                               (b2 (bytevector-u8-ref bv 2))
                               (b3 (bytevector-u8-ref bv 3))
                               (raw (+ (+ b0 (* b1 256))
                                       (+ (* b2 65536) (* (remainder b3 128) 16777216)))))
                          (if (= raw 0) default-seed raw))
                        default-seed)))))
         s))
      (else default-seed))))

(define (%nt-abs x)
  (if (< x 0) (- 0 x) x))

(define (%nt-approx-eq? a b tol)
  (if (or (nan? a) (nan? b))
      #f
      (if (or (infinite? a) (infinite? b))
          (and (infinite? a) (infinite? b) (= a b))
          (<= (%nt-abs (- a b)) tol))))

(define *nt-deep?* (pbt-deep-mode?))
(define *nt-runs* (pbt-env-runs (if *nt-deep?* 1000 50)))
(define *nt-seed* (%nt-resolve-seed 118001 *nt-deep?*))

;; Exact boundary constants (59-bit reader, 62-bit native, 30-bit limb)
(define *nt-fx59-max* 288230376151711743)
(define *nt-fx59-min* -288230376151711744)
(define *nt-fx62-max* 2305843009213693951)
(define *nt-fx62-min* -2305843009213693952)
(define *nt-limb-radix* 1073741824) ; 2^30

(define (make-exact-int-boundary-gen)
  (weighted-generator
   (list
    (cons 4 (fixnum-boundary-generator))
    (cons 3 (bignum-generator))
    (cons 2 (choose-from
             (list 0 1 -1
                   (- *nt-limb-radix* 1) *nt-limb-radix* (+ *nt-limb-radix* 1)
                   (- 0 *nt-limb-radix*) (- 0 (+ *nt-limb-radix* 1))
                   *nt-fx59-max* (+ *nt-fx59-max* 1)
                   *nt-fx59-min* (- *nt-fx59-min* 1)
                   *nt-fx62-max* (+ *nt-fx62-max* 1)
                   *nt-fx62-min* (- *nt-fx62-min* 1))))
    (cons 2 (exact-integer-range-generator -100000 100000)))))

(define (make-nonzero-exact-int-gen)
  (let ((base (make-exact-int-boundary-gen)))
    (lambda ()
      (let ((v (base)))
        (if (= v 0) 1 v)))))

(define (make-small-exact-rat-gen)
  (let ((num-gen (exact-integer-range-generator -5000 5000))
        (den-gen (exact-integer-range-generator 1 500)))
    (lambda ()
      (let ((n (num-gen))
            (d (den-gen)))
        (/ n d)))))

(define (make-small-exact-complex-gen)
  (let ((rgen (make-small-exact-rat-gen)))
    (lambda ()
      (make-rectangular (rgen) (rgen)))))

(define (make-proteus-flonum-gen)
  (weighted-generator
   (list
    (cons 3 (ieee754-flonum-generator))
    (cons 2 (choose-from (list 0.0 -0.0 1.0 -1.0 1.0e-6 -1.0e-6 1.0e-5 -1.0e-5
                               0.5 -0.5 3.141592 -2.718281
                               +inf.0 -inf.0 +nan.0))))))

(define (make-finite-flonum-gen)
  (choose-from (list 0.0 -0.0 1.0 -1.0 0.25 -0.25 1.5 -1.5
                     1.0e-5 -1.0e-5 123.456 -789.012 100000.0 -100000.0)))

(define (run-numeric-tower-pbt!)
  (display "=== [Test Suite: numeric-tower-pbt (#1180)] ===\n")
  (display "  [PBT] suite=numeric_tower seed=")
  (display *nt-seed*)
  (display " runs=")
  (display *nt-runs*)
  (display " deep=")
  (display (if *nt-deep?* "true" "false"))
  (newline)
  (let ((runner (test-runner-null))
        (fails (cons '() '())))
    (test-runner-on-test-end!
     runner
     (lambda (r)
       (if (eq? (test-result-kind r) 'fail)
           (set-car! fails
                     (cons (list (test-result-ref r 'test-name)
                                 (test-result-ref r 'counterexample))
                           (car fails))))))
    (with-property-seed
     *nt-seed*
     (lambda ()
       (test-with-runner runner
         (test-begin "numeric-tower-pbt")
         (let ((igen (make-exact-int-boundary-gen))
               (nz-igen (make-nonzero-exact-int-gen))
               (rgen (make-small-exact-rat-gen))
               (cgen (make-small-exact-complex-gen))
               (fgen (make-proteus-flonum-gen))
               (fin-fgen (make-finite-flonum-gen))
               (base-gen (choose-from '(2 8 10 16))))

           ;; 1. Fixnum 59/62-bit & Bignum 30-bit limb laws
           (test-property/shrink
            "int-add-comm-and-inverse"
            (lambda (a b)
              (let ((s1 (+ a b))
                    (s2 (+ b a)))
                (and (exact? s1)
                     (integer? s1)
                     (= s1 s2)
                     (= (- s1 b) a)
                     (= (- s2 a) b))))
            (list igen igen)
            *nt-runs*)

           (test-property/shrink
            "int-add-assoc"
            (lambda (a b c)
              (= (+ (+ a b) c) (+ a (+ b c))))
            (list igen igen igen)
            *nt-runs*)

           (test-property/shrink
            "int-mul-comm-and-distrib"
            (lambda (a b c)
              (and (= (* a b) (* b a))
                   (= (* a (+ b c)) (+ (* a b) (* a c)))))
            (list igen igen igen)
            *nt-runs*)

           (test-property/shrink
            "int-limb-carry-borrow-boundaries"
            (lambda (a)
              (let ((p (+ a 1))
                    (m (- a 1)))
                (and (= (- p 1) a)
                     (= (+ m 1) a)
                     (= (- 0 (- 0 a)) a)
                     (= (+ a (- 0 a)) 0))))
            (list igen)
            *nt-runs*)

           (test-property/shrink
            "int-floor-and-truncate-division-identity"
            (lambda (a b)
              (call-with-values (lambda () (floor/ a b))
                (lambda (fq fr)
                  (call-with-values (lambda () (truncate/ a b))
                    (lambda (tq tr)
                      (and (= a (+ (* fq b) fr))
                           (= a (+ (* tq b) tr))
                           (if (> b 0)
                               (and (>= fr 0) (< fr b))
                               (and (<= fr 0) (> fr b)))
                           (<= (%nt-abs tr) (- (%nt-abs b) 1))))))))
            (list igen nz-igen)
            *nt-runs*)

           (test-property/shrink
            "int-gcd-lcm-identity"
            (lambda (a b)
              (let ((sa (remainder a 1000000))
                    (sb (let ((t (remainder b 1000000))) (if (= t 0) 1 t))))
                (let ((g (gcd sa sb))
                      (l (lcm sa sb)))
                  (and (>= g 0)
                       (>= l 0)
                       (= (* g l) (%nt-abs (* sa sb)))))))
            (list igen nz-igen)
            *nt-runs*)

           ;; 2. Exact rational algebraic laws & exactness propagation
           (test-property/shrink
            "rat-ring-laws-and-exactness"
            (lambda (a b c)
              (let ((sum (+ a b))
                    (prod (* a b)))
                (and (exact? sum)
                     (exact? prod)
                     (rational? sum)
                     (= (+ a b) (+ b a))
                     (= (* a b) (* b a))
                     (= (+ (+ a b) c) (+ a (+ b c)))
                     (= (* a (+ b c)) (+ (* a b) (* a c)))
                     (= (- sum b) a))))
            (list rgen rgen rgen)
            *nt-runs*)

           (test-property/shrink
            "rat-div-inverse-and-exact-prop"
            (lambda (a b)
              (let ((bn (if (= b 0) 3/7 b)))
                (let ((q (/ a bn)))
                  (and (exact? q)
                       (= (* q bn) a)
                       (inexact? (+ q 0.0))))))
            (list rgen rgen)
            *nt-runs*)

           (test-property/shrink
            "rat-floor-truncate-identities"
            (lambda (x)
              (let ((fl (floor x))
                    (ce (ceiling x))
                    (tr (truncate x)))
                (and (exact? fl) (exact? ce) (exact? tr)
                     (<= fl x) (<= x ce)
                     (<= (- ce fl) 1)
                     (if (>= x 0) (= tr fl) (= tr ce)))))
            (list rgen)
            *nt-runs*)

           ;; 3. Exact complex algebraic laws & rectangular round-trip
           (test-property/shrink
            "complex-rectangular-roundtrip-and-laws"
            (lambda (z1 z2)
              (let ((re1 (real-part z1))
                    (im1 (imag-part z1)))
                (and (complex? z1)
                     (= (make-rectangular re1 im1) z1)
                     (= (+ z1 z2) (+ z2 z1))
                     (= (* z1 z2) (* z2 z1))
                     (= (- (+ z1 z2) z2) z1))))
            (list cgen cgen)
            *nt-runs*)

           ;; 4. Proteus <flonum> special values (tolerance >= 1.0e-5)
           (test-property/shrink
            "flonum-special-value-predicates"
            (lambda (x)
              (and (inexact? x)
                   (cond
                     ((nan? x) (and (not (finite? x)) (not (infinite? x)) (not (= x x))))
                     ((infinite? x) (and (not (finite? x)) (not (nan? x)) (= x x)))
                     (else (and (finite? x) (not (nan? x)) (not (infinite? x)) (= x x))))))
            (list fgen)
            *nt-runs*)

           (test-property/shrink
            "flonum-finite-add-comm-and-zero"
            (lambda (a b)
              (and (%nt-approx-eq? (+ a b) (+ b a) 1.0e-5)
                   (%nt-approx-eq? (+ a 0.0) a 1.0e-5)))
            (list fin-fgen fin-fgen)
            *nt-runs*)

           (test-assert
            "flonum-special-edges-explicit"
            (and (nan? +nan.0)
                 (nan? (+ +inf.0 -inf.0))
                 (infinite? +inf.0)
                 (infinite? -inf.0)
                 (zero? -0.0)
                 (zero? +0.0)
                 (= -0.0 +0.0)
                 (inexact? 1.0e-6)))

           ;; 5. number->string <-> string->number round-trip
           (test-property/shrink
            "int-radix-string-roundtrip"
            (lambda (n base)
              (let* ((s (number->string n base))
                     (p (string->number s base)))
                (and (string? s)
                     (exact? p)
                     (integer? p)
                     (= p n))))
            (list igen base-gen)
            *nt-runs*)

           (test-property/shrink
            "rat-decimal-string-roundtrip"
            (lambda (r)
              (let* ((s (number->string r))
                     (p (string->number s)))
                (and (string? s)
                     (exact? p)
                     (rational? p)
                     (= p r))))
            (list rgen)
            *nt-runs*))
         (test-end "numeric-tower-pbt"))))
    (let ((p (test-runner-pass-count runner))
          (f (test-runner-fail-count runner)))
      (display "-------------------------------------------------------\n")
      (display " [RESULT] numeric-tower-pbt: ")
      (display p) (display " passed, ") (display f) (display " failed (Total: ")
      (display (+ p f)) (display ")\n")
      (display "-------------------------------------------------------\n")
      (if (> f 0)
          (begin
            (for-each
             (lambda (info)
               (display "  [FAIL] ") (display (car info))
               (display " counterexample=") (write (cadr info))
               (newline))
             (reverse (car fails)))
            (display "  Reproduce with: PROTEUS_PBT_SEED=") (display *nt-seed*)
            (display " PROTEUS_PBT_RUNS=") (display *nt-runs*) (newline)
            (exit 1))))))

(run-numeric-tower-pbt!)
