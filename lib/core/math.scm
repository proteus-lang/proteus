;;; =======================================================================
;;; Proteus Standard Library: Elementary Integer Math (R7RS Section 6.2.6)
;;; Conforms to DSN-33 Architecture Specification & Issue #558
;;; Traceability: docs/r7rs_specification_compliance.md
;;;
;;; Notes:
;;;   - `gcd` / `lcm` calls are desugared by Pass 030 into left-folded
;;;     chains of the binary kernels `gcd-2` / `lcm-2` (variadic support,
;;;     0 args -> 0 / 1, 1 arg -> |n|).
;;;   - `max` / `min` calls are desugared by Pass 030 into left-folded
;;;     chains of `max-2` / `min-2` (variadic support, 1 arg -> x,
;;;     2+ args -> (max-2 ...)). Procedural objects are provided via case-lambda.
;;;   - `abs` is intentionally NOT defined here because compiler/helpers.scm
;;;     already defines it inside build/proteus_core.scm (duplicate top-level
;;;     definition avoidance). `%math-abs` is used internally instead.
;;; =======================================================================

;; ---------------------------------------------------------------------
;; Internal helper: absolute value
;; ---------------------------------------------------------------------
(define (%math-abs x)
  (if (bignum? x)
      (bignum-demote (bignum-abs x))
      (if (< x 0) (- 0 x) x)))

(define (num-quotient a b)
  (if (or (flonum? a) (flonum? b))
      (inexact (num-quotient (exact a) (exact b)))
      (bignum-demote (bignum-quotient (%ensure-bignum a) (%ensure-bignum b)))))

(define (num-modulo a b)
  (if (or (flonum? a) (flonum? b))
      (inexact (num-modulo (exact a) (exact b)))
      (bignum-demote (bignum-modulo (%ensure-bignum a) (%ensure-bignum b)))))

(define (num-bitwise-and a b)
  (bignum-demote (bignum-bitwise-and (%ensure-bignum a) (%ensure-bignum b))))

(define (num-bitwise-ior a b)
  (bignum-demote (bignum-bitwise-ior (%ensure-bignum a) (%ensure-bignum b))))

(define (num-bitwise-xor a b)
  (bignum-demote (bignum-bitwise-xor (%ensure-bignum a) (%ensure-bignum b))))

(define (num-arithmetic-shift i count)
  (cond
    ((not (or (fixnum? i) (bignum? i)))
     (error "arithmetic-shift: expected exact integer" i))
    ((not (or (fixnum? count) (bignum? count)))
     (error "arithmetic-shift: expected exact integer shift count" count))
    ((if (bignum? count) (bignum-zero? count) (= count 0))
     i)
    ((if (bignum? i) (bignum-zero? i) (= i 0))
     0)
    ((bignum? count)
     (if (bignum-positive? count)
         (error "arithmetic-shift: shift count exceeds maximum bignum limb bound" count)
         (if (if (bignum? i) (bignum-negative? i) (< i 0)) -1 0)))
    ((> count 0)
     (if (> count (* *bignum-max-limbs* *bignum-radix-bits*))
         (error "arithmetic-shift: shift count exceeds maximum bignum limb bound" count)
         (bignum-demote (bignum-shift-left (%ensure-bignum i) count))))
    (else
     (let ((max-bits (* *bignum-max-limbs* *bignum-radix-bits*)))
       (if (< count (- 0 max-bits))
           (if (if (bignum? i) (bignum-negative? i) (< i 0)) -1 0)
           (bignum-demote (bignum-shift-right (%ensure-bignum i) (- 0 count))))))))

;; ---------------------------------------------------------------------
;; §6.2.6 square
;; ---------------------------------------------------------------------
(define (square z)
  (* z z))

;; ---------------------------------------------------------------------
;; §6.2.6 remainder (truncated division; result has the sign of n1)
;;   (= n1 (+ (* n2 (quotient n1 n2)) (remainder n1 n2)))
;; Implemented via quotient so that semantics are identical on the host
;; Scheme (ILisp) and on native AOT backends.
;; ---------------------------------------------------------------------
(define (remainder n1 n2)
  (if (or (flonum? n1) (flonum? n2))
      (inexact (remainder (exact n1) (exact n2)))
      (- n1 (* (quotient n1 n2) n2))))

;; ---------------------------------------------------------------------
;; §6.2.6 gcd kernel (Euclidean algorithm, non-negative result)
;; ---------------------------------------------------------------------
(define (gcd-2 a b)
  (if (or (flonum? a) (flonum? b))
      (inexact (gcd-2 (exact a) (exact b)))
      (let loop ((x (%math-abs a)) (y (%math-abs b)))
        (if (= y 0)
            x
            (loop y (remainder x y))))))

;; ---------------------------------------------------------------------
;; §6.2.6 lcm kernel (non-negative result, 0 if any argument is 0)
;; Divide before multiply to reduce fixnum overflow risk.
;; ---------------------------------------------------------------------
(define (lcm-2 a b)
  (if (or (flonum? a) (flonum? b))
      (inexact (lcm-2 (exact a) (exact b)))
      (if (= a 0)
          0
          (if (= b 0)
              0
              (* (quotient (%math-abs a) (gcd-2 a b)) (%math-abs b))))))

;; ---------------------------------------------------------------------
;; §6.2.6 Exact Rationals (<ratnum>), numerator, denominator (Issue #711)
;;   Canonical invariants:
;;   - Denominator d > 0
;;   - gcd(|n|, d) = 1
;;   - If d = 1, automatically demotes to immediate Fixnum n.
;;   - Otherwise boxed as #(proteus-ratnum-tag n d)
;; ---------------------------------------------------------------------
(define (make-rational n d)
  (if (= d 0)
      (error "make-rational: division by zero" n d)
      (let* ((num0 (if (< d 0) (- 0 n) n))
             (den0 (if (< d 0) (- 0 d) d))
             (g (gcd-2 num0 den0))
             (num (quotient num0 g))
             (den (quotient den0 g)))
        (if (= den 1)
            num
            (vector 'proteus-ratnum-tag num den)))))

(define (numerator q)
  (cond
    ((%exact-integer? q) q)
    ((ratnum? q) (vector-ref q 1))
    ((flonum? q)
     (let ((v (vector-ref q 1)))
       (cond
         ((%f64-bv? v)
          (cond
            ((%f64-bv-neg-zero? v) q)
            ((%f64-bv-finite? v)
             (let ((r (%f64-bv->exact-rat v)))
               (inexact (if (ratnum? r) (vector-ref r 1) r))))
            (else (error "numerator: non-rational flonum" q))))
         ((eq? v 'neg-zero) (make-flonum-micros 'neg-zero))
         ((or (fixnum? v) (bignum? v))
          (let ((r (make-rational v 1000000)))
            (make-flonum-micros
             (* (if (or (fixnum? r) (bignum? r)) r (vector-ref r 1)) 1000000))))
         (else (error "numerator: non-rational flonum" q)))))
    (else (error "numerator: expected rational number" q))))

(define (denominator q)
  (cond
    ((%exact-integer? q) 1)
    ((ratnum? q) (vector-ref q 2))
    ((flonum? q)
     (let ((v (vector-ref q 1)))
       (cond
         ((%f64-bv? v)
          (cond
            ((%f64-bv-neg-zero? v) (make-flonum-ratio 1 1))
            ((%f64-bv-finite? v)
             (let ((r (%f64-bv->exact-rat v)))
               (inexact (if (ratnum? r) (vector-ref r 2) 1))))
            (else (error "denominator: non-rational flonum" q))))
         ((eq? v 'neg-zero) (make-flonum-micros 1000000))
         ((or (fixnum? v) (bignum? v))
          (let ((r (make-rational v 1000000)))
            (make-flonum-micros
             (* (if (or (fixnum? r) (bignum? r)) 1 (vector-ref r 2)) 1000000))))
         (else (error "denominator: non-rational flonum" q)))))
    (else (error "denominator: expected rational number" q))))

(define (%exact-rat-num x)
  (cond
    ((%exact-integer? x) x)
    ((ratnum? x) (vector-ref x 1))
    ((flonum? x)
     (let ((v (vector-ref x 1)))
       (cond
         ((%f64-bv? v)
          (if (%f64-bv-finite? v)
              (let ((r (%f64-bv->exact-rat v)))
                (if (ratnum? r) (vector-ref r 1) r))
              (error "rational operation: non-finite flonum" x)))
         ((eq? v 'neg-zero) 0)
         ((or (fixnum? v) (bignum? v))
          (let ((r (make-rational v 1000000)))
            (if (or (fixnum? r) (bignum? r)) r (vector-ref r 1))))
         (else (error "rational operation: expected rational number" x)))))
    (else (error "rational operation: expected rational number" x))))

(define (%exact-rat-den x)
  (cond
    ((%exact-integer? x) 1)
    ((ratnum? x) (vector-ref x 2))
    ((flonum? x)
     (let ((v (vector-ref x 1)))
       (cond
         ((%f64-bv? v)
          (if (%f64-bv-finite? v)
              (let ((r (%f64-bv->exact-rat v)))
                (if (ratnum? r) (vector-ref r 2) 1))
              (error "rational operation: non-finite flonum" x)))
         ((eq? v 'neg-zero) 1)
         ((or (fixnum? v) (bignum? v))
          (let ((r (make-rational v 1000000)))
            (if (or (fixnum? r) (bignum? r)) 1 (vector-ref r 2))))
         (else (error "rational operation: expected rational number" x)))))
    (else (error "rational operation: expected rational number" x))))

(define (rat+ a b)
  (let ((na (%exact-rat-num a))
        (da (%exact-rat-den a))
        (nb (%exact-rat-num b))
        (db (%exact-rat-den b)))
    (make-rational (+ (* na db) (* nb da)) (* da db))))

(define rat-
  (case-lambda
    ((a)
     (make-rational (- 0 (%exact-rat-num a)) (%exact-rat-den a)))
    ((a b)
     (let ((na (%exact-rat-num a))
           (da (%exact-rat-den a))
           (nb (%exact-rat-num b))
           (db (%exact-rat-den b)))
       (make-rational (- (* na db) (* nb da)) (* da db))))))

(define (rat* a b)
  (let ((na (%exact-rat-num a))
        (da (%exact-rat-den a))
        (nb (%exact-rat-num b))
        (db (%exact-rat-den b)))
    (make-rational (* na nb) (* da db))))

(define rat/
  (case-lambda
    ((a)
     (make-rational (%exact-rat-den a) (%exact-rat-num a)))
    ((a b)
     (let ((na (%exact-rat-num a))
           (da (%exact-rat-den a))
           (nb (%exact-rat-num b))
           (db (%exact-rat-den b)))
       (make-rational (* na db) (* da nb))))))

(define (rat= a b)
  (and (= (%exact-rat-num a) (%exact-rat-num b))
       (= (%exact-rat-den a) (%exact-rat-den b))))

(define (rat< a b)
  (< (* (%exact-rat-num a) (%exact-rat-den b))
     (* (%exact-rat-num b) (%exact-rat-den a))))

(define (rat<= a b)
  (<= (* (%exact-rat-num a) (%exact-rat-den b))
      (* (%exact-rat-num b) (%exact-rat-den a))))

(define (rat> a b)
  (> (* (%exact-rat-num a) (%exact-rat-den b))
     (* (%exact-rat-num b) (%exact-rat-den a))))

(define (rat>= a b)
  (>= (* (%exact-rat-num a) (%exact-rat-den b))
      (* (%exact-rat-num b) (%exact-rat-den a))))

(define (%int-expt base exp)
  (let loop ((b base) (e exp) (acc 1))
    (if (= e 0)
        acc
        (loop (* b b)
              (quotient e 2)
              (if (= (remainder e 2) 0) acc (* acc b))))))

;; ---------------------------------------------------------------------
;; §6.2.6 expt (exact integer/rational exponentiation, O(log n))
;;   z2 = 0  -> 1 (including 0^0 = 1 per R7RS)
;;   z2 < 0  -> exact rational 1 / z1^|z2|; 0^(-k) raises an error.
;; ---------------------------------------------------------------------
(define (expt z1 z2)
  (cond
    ((or (inexact? z1) (inexact? z2))
     (cond
       ((= z2 0) (inexact 1))
       ((and (= z1 0) (> z2 0)) (inexact 0))
       ((%integer? z2)
        (let ((ex-e (exact z2)))
          (if (or (%exact-integer? z1) (ratnum? z1))
              (inexact (expt z1 ex-e))
              (exp (* z2 (log z1))))))
       (else
        (exp (* z2 (log z1))))))
    ((= z2 0) 1)
    ((ratnum? z1)
     (let ((n (vector-ref z1 1))
           (d (vector-ref z1 2)))
       (if (< z2 0)
           (let ((pos-e (- 0 z2)))
             (make-rational (%int-expt d pos-e) (%int-expt n pos-e)))
           (make-rational (%int-expt n z2) (%int-expt d z2)))))
    ((< z2 0)
     (if (= z1 0)
         (error "expt: zero base with negative exponent" z2)
         (make-rational 1 (%int-expt z1 (- 0 z2)))))
    (else
     (%int-expt z1 z2))))

;; ---------------------------------------------------------------------
;; §6.2.6 Truncated & Floored Integer Division (SRFI 141)
;; ---------------------------------------------------------------------
(define (truncate-quotient n1 n2)
  (quotient n1 n2))

(define (truncate-remainder n1 n2)
  (remainder n1 n2))

(define (truncate/ n1 n2)
  (let ((q (quotient n1 n2)))
    (values q (- n1 (* q n2)))))

(define (floor-quotient n1 n2)
  (let* ((q (quotient n1 n2))
         (r (- n1 (* q n2))))
    (if (or (= r 0)
            (if (< n1 0)
                (< n2 0)
                (>= n2 0)))
        q
        (- q 1))))

(define (floor-remainder n1 n2)
  (let ((r (remainder n1 n2)))
    (if (or (= r 0)
            (if (< n1 0)
                (< n2 0)
                (>= n2 0)))
        r
        (+ r n2))))

(define (floor/ n1 n2)
  (let* ((q (quotient n1 n2))
         (r (- n1 (* q n2))))
    (if (or (= r 0)
            (if (< n1 0)
                (< n2 0)
                (>= n2 0)))
        (values q r)
        (values (- q 1) (+ r n2)))))

;; §6.2.6 Ceiling Integer Division (SRFI 141)
(define (ceiling/ n1 n2)
  (let* ((q (quotient n1 n2))
         (r (- n1 (* q n2))))
    (if (or (= r 0)
            (if (> n1 0)
                (<= n2 0)
                (>= n2 0)))
        (values q r)
        (values (+ q 1) (- r n2)))))

(define (ceiling-quotient n1 n2)
  (call-with-values (lambda () (ceiling/ n1 n2)) (lambda (q r) q)))

(define (ceiling-remainder n1 n2)
  (call-with-values (lambda () (ceiling/ n1 n2)) (lambda (q r) r)))

;; §6.2.6 Round Integer Division (SRFI 141)
(define (round/ n1 n2)
  (let* ((q-t (quotient n1 n2))
         (r-t (- n1 (* q-t n2)))
         (r-abs (if (< r-t 0) (- 0 r-t) r-t))
         (d-abs (if (< n2 0) (- 0 n2) n2))
         (same-sign? (or (and (> n1 0) (> n2 0)) (and (< n1 0) (< n2 0)))))
    (cond
      ((= r-t 0)
       (values q-t 0))
      ((< (* 2 r-abs) d-abs)
       (values q-t r-t))
      ((> (* 2 r-abs) d-abs)
       (if same-sign?
           (values (+ q-t 1) (- r-t n2))
           (values (- q-t 1) (+ r-t n2))))
      (else
       ;; Half-way tie: round to nearest even quotient
       (if (= (modulo q-t 2) 0)
           (values q-t r-t)
           (if same-sign?
               (values (+ q-t 1) (- r-t n2))
               (values (- q-t 1) (+ r-t n2))))))))

(define (round-quotient n1 n2)
  (call-with-values (lambda () (round/ n1 n2)) (lambda (q r) q)))

(define (round-remainder n1 n2)
  (call-with-values (lambda () (round/ n1 n2)) (lambda (q r) r)))

;; §6.2.6 Euclidean Integer Division (SRFI 141)
(define (euclidean/ n1 n2)
  (if (> n2 0)
      (floor/ n1 n2)
      (ceiling/ n1 n2)))

(define (euclidean-quotient n1 n2)
  (call-with-values (lambda () (euclidean/ n1 n2)) (lambda (q r) q)))

(define (euclidean-remainder n1 n2)
  (call-with-values (lambda () (euclidean/ n1 n2)) (lambda (q r) r)))

;; §6.2.6 Centered Integer Division (SRFI 141)
(define (centered/ n1 n2)
  (call-with-values (lambda () (euclidean/ n1 n2))
    (lambda (q r)
      (let ((d-abs (if (< n2 0) (- 0 n2) n2)))
        (if (>= (* 2 r) d-abs)
            (if (> n2 0)
                (values (+ q 1) (- r d-abs))
                (values (- q 1) (+ r d-abs)))
            (values q r))))))

(define (centered-quotient n1 n2)
  (call-with-values (lambda () (centered/ n1 n2)) (lambda (q r) q)))

(define (centered-remainder n1 n2)
  (call-with-values (lambda () (centered/ n1 n2)) (lambda (q r) r)))

;; ---------------------------------------------------------------------
;; §6.2.6 exact-integer-sqrt (R7RS Section 6.2.6)
;; ---------------------------------------------------------------------
(define (%bignum-isqrt k)
  (let* ((n-limbs (bignum-num-limbs k))
         (init-shift (* n-limbs 15))
         (x0 (bignum-shift-left (bignum-one) (if (> init-shift 0) init-shift 1))))
    (let loop ((x (quotient (+ x0 (quotient k x0)) 2)))
      (let ((x1 (quotient (+ x (quotient k x)) 2)))
        (if (>= x1 x)
            (values x (- k (* x x)))
            (loop x1))))))

(define (exact-integer-sqrt k)
  (if (< k 0)
      (error "exact-integer-sqrt: argument must be non-negative" k)
      (if (bignum? k)
          (%bignum-isqrt k)
          (if (<= k 1)
              (values k 0)
              (let loop ((low 1)
                         (high (if (< k 1518500250) k 1518500250))
                         (ans 1))
                (if (<= low high)
                    (let ((mid (quotient (+ low high) 2)))
                      (if (<= mid (quotient k mid))
                          (loop (+ mid 1) high mid)
                          (loop low (- mid 1) ans)))
                    (values ans (- k (* ans ans)))))))))

;; ---------------------------------------------------------------------
;; §6.2.6 max and min (variadic support, Issue #653, CWE-681 inexact contagion)
;; ---------------------------------------------------------------------
(define (max-2 a b)
  (let ((res (if (> a b) a b)))
    (if (or (%inexact? a) (%inexact? b))
        (inexact res)
        res)))

(define (min-2 a b)
  (let ((res (if (< a b) a b)))
    (if (or (%inexact? a) (%inexact? b))
        (inexact res)
        res)))

(define max
  (case-lambda
    ((a) a)
    ((a b) (max-2 a b))
    ((a b c) (max-2 (max-2 a b) c))
    ((a b c d) (max-2 (max-2 (max-2 a b) c) d))
    ((a b c d . rest)
     (let loop ((m (max-2 (max-2 (max-2 a b) c) d)) (r rest))
       (if (null? r)
           m
           (loop (max-2 m (car r)) (cdr r)))))))

(define min
  (case-lambda
    ((a) a)
    ((a b) (min-2 a b))
    ((a b c) (min-2 (min-2 a b) c))
    ((a b c d) (min-2 (min-2 (min-2 a b) c) d))
    ((a b c d . rest)
     (let loop ((m (min-2 (min-2 (min-2 a b) c) d)) (r rest))
       (if (null? r)
           m
           (loop (min-2 m (car r)) (cdr r)))))))

;; ---------------------------------------------------------------------
;; §6.2.6 Rounding & Simplest Rational (floor, ceiling, truncate, round, rationalize)
;;   Conforms to R7RS §6.2.6 & Issue #711
;; ---------------------------------------------------------------------

(define (%flonum-round-with x rounder)
  (let ((v (vector-ref x 1)))
    (cond
      ((%f64-bv? v)
       (cond
         ((or (not (%f64-bv-finite? v)) (%f64-bv-zero? v)) x)
         (else
          (let* ((r (%f64-bv->exact-rat v))
                 (k (if (ratnum? r)
                        (rounder (vector-ref r 1) (vector-ref r 2))
                        r)))
            (if (and (equal? k 0) (= (%f64-bv-sign v) 1))
                (vector 'proteus-flonum-tag (%f64-bv-neg-zero-bytes))
                (make-flonum-ratio k 1))))))
      ((fixnum? v)
       (make-flonum-micros (* (rounder v 1000000) 1000000)))
      (else x))))

(define (floor x)
  (cond
    ((fixnum? x) x)
    ((bignum? x) x)
    ((ratnum? x)
     (floor-quotient (vector-ref x 1) (vector-ref x 2)))
    ((flonum? x)
     (%flonum-round-with x floor-quotient))
    (else (error "floor: expected real number" x))))

(define (ceiling x)
  (cond
    ((fixnum? x) x)
    ((bignum? x) x)
    ((ratnum? x)
     (ceiling-quotient (vector-ref x 1) (vector-ref x 2)))
    ((flonum? x)
     (%flonum-round-with x ceiling-quotient))
    (else (error "ceiling: expected real number" x))))

(define (truncate x)
  (cond
    ((fixnum? x) x)
    ((bignum? x) x)
    ((ratnum? x)
     (truncate-quotient (vector-ref x 1) (vector-ref x 2)))
    ((flonum? x)
     (%flonum-round-with x truncate-quotient))
    (else (error "truncate: expected real number" x))))

(define (round x)
  (cond
    ((fixnum? x) x)
    ((bignum? x) x)
    ((ratnum? x)
     (round-quotient (vector-ref x 1) (vector-ref x 2)))
    ((flonum? x)
     (%flonum-round-with x round-quotient))
    (else (error "round: expected real number" x))))

;; Continued-fraction / Stern-Brocot simplest rational in [n1/d1, n2/d2]
;; Preconditions: 0 < n1/d1 <= n2/d2, d1 > 0, d2 > 0
(define (%simplest-pos-rational n1 d1 n2 d2)
  (let ((q1 (quotient n1 d1))
        (r1 (remainder n1 d1))
        (q2 (quotient n2 d2))
        (r2 (remainder n2 d2)))
    (cond
      ((= r1 0)
       (cons q1 1))
      ((< q1 q2)
       (cons (+ q1 1) 1))
      (else
       (let ((sub (%simplest-pos-rational d2 r2 d1 r1)))
         (cons (+ (* q1 (car sub)) (cdr sub))
               (car sub)))))))

(define (rationalize x y)
  (let* ((inex? (or (flonum? x) (flonum? y)))
         (nx (%exact-rat-num x))
         (dx (%exact-rat-den x))
         (ny0 (%exact-rat-num y))
         (dy (%exact-rat-den y))
         (ny (if (< ny0 0) (- 0 ny0) ny0))
         (lo (rat- (make-rational nx dx) (make-rational ny dy)))
         (hi (rat+ (make-rational nx dx) (make-rational ny dy)))
         (n1 (%exact-rat-num lo))
         (d1 (%exact-rat-den lo))
         (n2 (%exact-rat-num hi))
         (d2 (%exact-rat-den hi))
         (exact-res
          (cond
            ((and (<= n1 0) (>= n2 0))
             0)
            ((< n2 0)
             (let ((pq (%simplest-pos-rational (- 0 n2) d2 (- 0 n1) d1)))
               (make-rational (- 0 (car pq)) (cdr pq))))
            (else
             (let ((pq (%simplest-pos-rational n1 d1 n2 d2)))
               (make-rational (car pq) (cdr pq)))))))
    (if inex?
        (make-flonum-ratio (%exact-rat-num exact-res) (%exact-rat-den exact-res))
        exact-res)))

;; ---------------------------------------------------------------------
;; §6.2.6 Native IEEE-754 Binary64 Boxed Flonums (#(proteus-flonum-tag <bv8>))
;;   Conforms to R7RS §6.2.2, §6.2.6, IEEE 754-2008 & Issue #1304
;; ---------------------------------------------------------------------

(define (%f64-bv-from-bytes b0 b1 b2 b3 b4 b5 b6 b7)
  (let ((bv (make-bytevector 8 0)))
    (bytevector-u8-set! bv 0 b0)
    (bytevector-u8-set! bv 1 b1)
    (bytevector-u8-set! bv 2 b2)
    (bytevector-u8-set! bv 3 b3)
    (bytevector-u8-set! bv 4 b4)
    (bytevector-u8-set! bv 5 b5)
    (bytevector-u8-set! bv 6 b6)
    (bytevector-u8-set! bv 7 b7)
    bv))

(define (%f64-bv-copy bv)
  (%f64-bv-from-bytes
   (bytevector-u8-ref bv 0)
   (bytevector-u8-ref bv 1)
   (bytevector-u8-ref bv 2)
   (bytevector-u8-ref bv 3)
   (bytevector-u8-ref bv 4)
   (bytevector-u8-ref bv 5)
   (bytevector-u8-ref bv 6)
   (bytevector-u8-ref bv 7)))

(define (%f64-bv-pos-zero-bytes) (%f64-bv-from-bytes 0 0 0 0 0 0 0 0))
(define (%f64-bv-neg-zero-bytes) (%f64-bv-from-bytes 0 0 0 0 0 0 0 128))
(define (%f64-bv-pos-inf-bytes)  (%f64-bv-from-bytes 0 0 0 0 0 0 240 127))
(define (%f64-bv-neg-inf-bytes)  (%f64-bv-from-bytes 0 0 0 0 0 0 240 255))
(define (%f64-bv-pos-nan-bytes)  (%f64-bv-from-bytes 0 0 0 0 0 0 248 127))
(define (%f64-bv-neg-nan-bytes)  (%f64-bv-from-bytes 0 0 0 0 0 0 248 255))

(define (%f64-bv-bit-length bn)
  (let ((b (%ensure-bignum bn)))
    (if (bignum-zero? b)
        0
        (let* ((la (bignum-limbs b))
               (na (vector-length la))
               (top (vector-ref la (- na 1))))
          (let loop ((v top) (bits 0))
            (if (= v 0)
                (+ (* (- na 1) 30) bits)
                (loop (quotient v 2) (+ bits 1))))))))

(define (%f64-bv-pow10 k)
  (if (<= k 0)
      (bignum-one)
      (bignum-expt-10 k)))

(define (%f64-bv-frac-bn bv)
  (let* ((b0 (bytevector-u8-ref bv 0))
         (b1 (bytevector-u8-ref bv 1))
         (b2 (bytevector-u8-ref bv 2))
         (b3 (bytevector-u8-ref bv 3))
         (b4 (bytevector-u8-ref bv 4))
         (b5 (bytevector-u8-ref bv 5))
         (b6 (modulo (bytevector-u8-ref bv 6) 16))
         (lo (+ (+ b0 (* b1 256))
                (+ (* b2 65536) (* b3 16777216))))
         (hi (+ (+ b4 (* b5 256))
                (* b6 65536))))
    (bignum-add (bignum-shift-left (%ensure-bignum hi) 32)
                (%ensure-bignum lo))))

(define (%f64-bv-pack sign bexp frac-val)
  (let* ((f-bn (bignum-bitwise-and (%ensure-bignum frac-val)
                                   (bignum-sub (bignum-shift-left (bignum-one) 52) (bignum-one))))
         (b0 (bignum->fixnum (bignum-bitwise-and f-bn (fixnum->bignum 255))))
         (f1 (bignum-shift-right f-bn 8))
         (b1 (bignum->fixnum (bignum-bitwise-and f1 (fixnum->bignum 255))))
         (f2 (bignum-shift-right f1 8))
         (b2 (bignum->fixnum (bignum-bitwise-and f2 (fixnum->bignum 255))))
         (f3 (bignum-shift-right f2 8))
         (b3 (bignum->fixnum (bignum-bitwise-and f3 (fixnum->bignum 255))))
         (f4 (bignum-shift-right f3 8))
         (b4 (bignum->fixnum (bignum-bitwise-and f4 (fixnum->bignum 255))))
         (f5 (bignum-shift-right f4 8))
         (b5 (bignum->fixnum (bignum-bitwise-and f5 (fixnum->bignum 255))))
         (f6 (bignum->fixnum (bignum-bitwise-and (bignum-shift-right f5 8) (fixnum->bignum 15))))
         (b6 (+ f6 (* (modulo bexp 16) 16)))
         (b7 (+ (quotient bexp 16) (if (= sign 1) 128 0))))
    (%f64-bv-from-bytes b0 b1 b2 b3 b4 b5 b6 b7)))

(define (%f64-bv-round-shift sig-bn drop sticky?)
  ;; Shifts positive bignum sig-bn right by drop (>= 1) using RNE, merging sticky?
  (let* ((q (bignum-shift-right sig-bn drop))
         (rbit (bignum->fixnum (bignum-bitwise-and (bignum-shift-right sig-bn (- drop 1)) (bignum-one))))
         (low-sticky?
          (if (= drop 1)
              #f
              (not (bignum-zero?
                    (bignum-bitwise-and sig-bn
                                        (bignum-sub (bignum-shift-left (bignum-one) (- drop 1))
                                                    (bignum-one)))))))
         (st? (or sticky? low-sticky?))
         (odd? (= (bignum->fixnum (bignum-bitwise-and q (bignum-one))) 1)))
    (if (and (= rbit 1) (or st? odd?))
        (bignum-add q (bignum-one))
        q)))

(define (%f64-bv-round-to-ieee sign sig-raw exp2 sticky?)
  ;; sig-raw >= 0 integer/bignum representing (sig-raw + eps)*2^exp2 (0<eps<1 if sticky?)
  (let ((sig-bn (%ensure-bignum sig-raw)))
    (if (bignum-zero? sig-bn)
        (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes))
        (let* ((bl (%f64-bv-bit-length sig-bn))
               (p (+ (- bl 1) exp2)))
          (cond
            ((> p 1023)
             (if (= sign 1) (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes)))
            ((< p -1075)
             (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
            ((>= p -1022)
             (let* ((bexp (+ p 1023))
                    (sh (- 53 bl))
                    (rounded (cond
                               ((> sh 0) (bignum-shift-left sig-bn sh))
                               ((= sh 0) sig-bn)
                               (else (%f64-bv-round-shift sig-bn (- 0 sh) sticky?))))
                    (two53 (bignum-shift-left (bignum-one) 53))
                    (carry? (bignum>=? rounded two53))
                    (fs (if carry? (bignum-shift-right rounded 1) rounded))
                    (fe (if carry? (+ bexp 1) bexp)))
               (if (> fe 2046)
                   (if (= sign 1) (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes))
                   (%f64-bv-pack sign fe fs))))
            (else
             (let* ((sh (+ exp2 1074))
                    (rounded (cond
                               ((> sh 0) (bignum-shift-left sig-bn sh))
                               ((= sh 0) sig-bn)
                               (else (%f64-bv-round-shift sig-bn (- 0 sh) sticky?))))
                    (two52 (bignum-shift-left (bignum-one) 52)))
               (if (bignum>=? rounded two52)
                   (%f64-bv-pack sign 1 (bignum-zero))
                   (%f64-bv-pack sign 0 rounded)))))))))

(define (%ratio->f64-bv num den neg-if-zero?)
  (let* ((n-bn (%ensure-bignum num))
         (d-bn (%ensure-bignum den)))
    (if (bignum-zero? d-bn)
        (if (bignum-zero? n-bn)
            (%f64-bv-pos-nan-bytes)
            (if (bignum-negative? n-bn)
                (%f64-bv-neg-inf-bytes)
                (%f64-bv-pos-inf-bytes)))
        (let* ((neg-d? (bignum-negative? d-bn))
               (ad (if neg-d? (bignum-abs d-bn) d-bn))
               (neg-n? (bignum-negative? n-bn))
               (an (if neg-n? (bignum-abs n-bn) n-bn))
               (sign (if (or (and neg-n? (not neg-d?))
                             (and (not neg-n?) neg-d?))
                         1 0)))
          (if (bignum-zero? an)
              (if (or (= sign 1) neg-if-zero?)
                  (%f64-bv-neg-zero-bytes)
                  (%f64-bv-pos-zero-bytes))
              (let* ((p-est (- (%f64-bv-bit-length an) (%f64-bv-bit-length ad)))
                     (p
                      (let adj-down ((cp p-est))
                        (let ((ds (if (>= cp 0) (bignum-shift-left ad cp) ad))
                              (ns (if (>= cp 0) an (bignum-shift-left an (- 0 cp)))))
                          (if (bignum>? ds ns)
                              (adj-down (- cp 1))
                              (let adj-up ((pc cp))
                                (let* ((np (+ pc 1))
                                       (dn (if (>= np 0) (bignum-shift-left ad np) ad))
                                       (nn (if (>= np 0) an (bignum-shift-left an (- 0 np)))))
                                  (if (bignum<=? dn nn)
                                      (adj-up np)
                                      pc))))))))
                (cond
                  ((> p 1023)
                   (if (= sign 1) (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes)))
                  ((< p -1075)
                   (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
                  (else
                   (let* ((shift (if (>= p -1022) (- 54 p) 1075))
                          (s-num (if (>= shift 0) (bignum-shift-left an shift) an))
                          (s-den (if (< shift 0) (bignum-shift-left ad (- 0 shift)) ad)))
                     (call-with-values (lambda () (bignum-div-rem s-num s-den))
                       (lambda (q r)
                         (%f64-bv-round-to-ieee sign q (- 0 shift) (not (bignum-zero? r))))))))))))))

(define (%decimal->f64-bv neg? mant-abs exp10)
  (let* ((m (%ensure-bignum mant-abs))
         (sign (if neg? 1 0)))
    (cond
      ((bignum-zero? m)
       (if neg? (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
      ((> exp10 320)
       (if neg? (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes)))
      ((< exp10 -360)
       (if neg? (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
      (else
       (let* ((num (if (>= exp10 0) (bignum-mul m (%f64-bv-pow10 exp10)) m))
              (den (if (< exp10 0) (%f64-bv-pow10 (- 0 exp10)) (bignum-one)))
              (signed-num (if (= sign 1) (bignum-negate num) num)))
         (%ratio->f64-bv signed-num den neg?))))))

(define (%f64-bv->exact-rat bv)
  (cond
    ((not (%f64-bv-finite? bv))
     (error "exact: cannot convert non-finite flonum to exact" (vector 'proteus-flonum-tag bv)))
    ((%f64-bv-zero? bv) 0)
    (else
     (let* ((sign (%f64-bv-sign bv))
            (bexp (%f64-bv-exp bv))
            (frac (%f64-bv-frac-bn bv))
            (m (if (> bexp 0)
                   (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) frac)
                   frac))
            (e (if (> bexp 0) (- bexp 1075) -1074))
            (sm (if (= sign 1) (bignum-negate m) m)))
       (cond
         ((= e 0) (bignum-demote sm))
         ((> e 0) (bignum-demote (bignum-shift-left sm e)))
         (else (make-rational (bignum-demote sm)
                              (bignum-demote (bignum-shift-left (bignum-one) (- 0 e))))))))))

(define (%f64-bv->rounded-micros bv)
  (cond
    ((%f64-bv-nan? bv) 'nan)
    ((%f64-bv-pos-inf? bv) 'pos-inf)
    ((%f64-bv-neg-inf? bv) 'neg-inf)
    ((%f64-bv-zero? bv) 0)
    (else
     (let* ((sign (%f64-bv-sign bv))
            (bexp (%f64-bv-exp bv))
            (frac (%f64-bv-frac-bn bv))
            (m (if (> bexp 0)
                   (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) frac)
                   frac))
            (e (if (> bexp 0) (- bexp 1075) -1074))
            (num0 (bignum-mul m (fixnum->bignum 1000000))))
       (cond
         ((>= e 0)
          (let ((mag (bignum-shift-left num0 e)))
            (bignum-demote (if (= sign 1) (bignum-negate mag) mag))))
         ((> (- 0 e) (+ (%f64-bv-bit-length num0) 2))
          0)
         (else
          (let* ((den (bignum-shift-left (bignum-one) (- 0 e)))
                 (mag (round-quotient (bignum-demote num0) (bignum-demote den))))
            (if (equal? mag 0)
                0
                (if (= sign 1) (- 0 mag) mag)))))))))

(define (%f64-bv-neg bv)
  (let ((out (%f64-bv-copy bv))
        (b7 (bytevector-u8-ref bv 7)))
    (bytevector-u8-set! out 7 (if (>= b7 128) (- b7 128) (+ b7 128)))
    out))

(define (%f64-bv-abs bv)
  (let ((out (%f64-bv-copy bv))
        (b7 (bytevector-u8-ref bv 7)))
    (bytevector-u8-set! out 7 (modulo b7 128))
    out))

(define (%f64-bv-add a b)
  (cond
    ((or (%f64-bv-nan? a) (%f64-bv-nan? b)) (%f64-bv-pos-nan-bytes))
    ((and (%f64-bv-inf? a) (%f64-bv-inf? b))
     (if (= (%f64-bv-sign a) (%f64-bv-sign b))
         (%f64-bv-copy a)
         (%f64-bv-pos-nan-bytes)))
    ((%f64-bv-inf? a) (%f64-bv-copy a))
    ((%f64-bv-inf? b) (%f64-bv-copy b))
    ((and (%f64-bv-zero? a) (%f64-bv-zero? b))
     (if (and (= (%f64-bv-sign a) 1) (= (%f64-bv-sign b) 1))
         (%f64-bv-neg-zero-bytes)
         (%f64-bv-pos-zero-bytes)))
    ((%f64-bv-zero? a) (%f64-bv-copy b))
    ((%f64-bv-zero? b) (%f64-bv-copy a))
    (else
     (let* ((sa (%f64-bv-sign a))
            (ea0 (%f64-bv-exp a))
            (fa (%f64-bv-frac-bn a))
            (ma (if (> ea0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fa) fa))
            (ea (if (> ea0 0) (- ea0 1075) -1074))
            (sb (%f64-bv-sign b))
            (eb0 (%f64-bv-exp b))
            (fb (%f64-bv-frac-bn b))
            (mb (if (> eb0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fb) fb))
            (eb (if (> eb0 0) (- eb0 1075) -1074))
            (pa (+ (- (%f64-bv-bit-length ma) 1) ea))
            (pb (+ (- (%f64-bv-bit-length mb) 1) eb))
            (diff (- pa pb)))
       (cond
         ((> diff 56)
          (let ((mg (bignum-shift-left ma 3)))
            (%f64-bv-round-to-ieee sa
                                   (if (= sa sb) mg (bignum-sub mg (bignum-one)))
                                   (- ea 3)
                                   #t)))
         ((< diff -56)
          (let ((mg (bignum-shift-left mb 3)))
            (%f64-bv-round-to-ieee sb
                                   (if (= sa sb) mg (bignum-sub mg (bignum-one)))
                                   (- eb 3)
                                   #t)))
         (else
          (let* ((ec (if (< ea eb) ea eb))
                 (sa-m (if (> ea ec) (bignum-shift-left ma (- ea ec)) ma))
                 (sb-m (if (> eb ec) (bignum-shift-left mb (- eb ec)) mb)))
            (if (= sa sb)
                (%f64-bv-round-to-ieee sa (bignum-add sa-m sb-m) ec #f)
                (let ((cmp (bignum-cmp-abs sa-m sb-m)))
                  (cond
                    ((= cmp 0) (%f64-bv-pos-zero-bytes))
                    ((> cmp 0) (%f64-bv-round-to-ieee sa (bignum-sub sa-m sb-m) ec #f))
                    (else (%f64-bv-round-to-ieee sb (bignum-sub sb-m sa-m) ec #f))))))))))))

(define (%f64-bv-sub a b)
  (if (%f64-bv-nan? b)
      (%f64-bv-pos-nan-bytes)
      (%f64-bv-add a (%f64-bv-neg b))))

(define (%f64-bv-mul a b)
  (let ((sign (if (= (%f64-bv-sign a) (%f64-bv-sign b)) 0 1)))
    (cond
      ((or (%f64-bv-nan? a) (%f64-bv-nan? b)) (%f64-bv-pos-nan-bytes))
      ((or (and (%f64-bv-inf? a) (%f64-bv-zero? b))
           (and (%f64-bv-zero? a) (%f64-bv-inf? b)))
       (%f64-bv-pos-nan-bytes))
      ((or (%f64-bv-inf? a) (%f64-bv-inf? b))
       (if (= sign 1) (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes)))
      ((or (%f64-bv-zero? a) (%f64-bv-zero? b))
       (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
      (else
       (let* ((ea0 (%f64-bv-exp a))
              (fa (%f64-bv-frac-bn a))
              (ma (if (> ea0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fa) fa))
              (ea (if (> ea0 0) (- ea0 1075) -1074))
              (eb0 (%f64-bv-exp b))
              (fb (%f64-bv-frac-bn b))
              (mb (if (> eb0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fb) fb))
              (eb (if (> eb0 0) (- eb0 1075) -1074)))
         (%f64-bv-round-to-ieee sign (bignum-mul ma mb) (+ ea eb) #f))))))

(define (%f64-bv-div a b)
  (let ((sign (if (= (%f64-bv-sign a) (%f64-bv-sign b)) 0 1)))
    (cond
      ((or (%f64-bv-nan? a) (%f64-bv-nan? b)) (%f64-bv-pos-nan-bytes))
      ((and (%f64-bv-inf? a) (%f64-bv-inf? b)) (%f64-bv-pos-nan-bytes))
      ((and (%f64-bv-zero? a) (%f64-bv-zero? b)) (%f64-bv-pos-nan-bytes))
      ((or (%f64-bv-inf? a) (%f64-bv-zero? b))
       (if (= sign 1) (%f64-bv-neg-inf-bytes) (%f64-bv-pos-inf-bytes)))
      ((or (%f64-bv-zero? a) (%f64-bv-inf? b))
       (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
      (else
       (let* ((ea0 (%f64-bv-exp a))
              (fa (%f64-bv-frac-bn a))
              (ma (if (> ea0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fa) fa))
              (ea (if (> ea0 0) (- ea0 1075) -1074))
              (eb0 (%f64-bv-exp b))
              (fb (%f64-bv-frac-bn b))
              (mb (if (> eb0 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) fb) fb))
              (eb (if (> eb0 0) (- eb0 1075) -1074))
              (ed (- ea eb))
              (num (if (>= ed 0) (bignum-shift-left ma ed) ma))
              (den (if (< ed 0) (bignum-shift-left mb (- 0 ed)) mb))
              (snum (if (= sign 1) (bignum-negate num) num)))
         (%ratio->f64-bv snum den (= sign 1)))))))

(define (%f64-bv-cmp-mag a b)
  (let loop ((i 7))
    (if (< i 0)
        0
        (let ((ba (if (= i 7) (modulo (bytevector-u8-ref a 7) 128) (bytevector-u8-ref a i)))
              (bb (if (= i 7) (modulo (bytevector-u8-ref b 7) 128) (bytevector-u8-ref b i))))
          (cond
            ((< ba bb) -1)
            ((> ba bb) 1)
            (else (loop (- i 1))))))))

(define (%f64-bv-cmp-ord a b)
  (cond
    ((or (%f64-bv-nan? a) (%f64-bv-nan? b)) 'unordered)
    ((and (%f64-bv-zero? a) (%f64-bv-zero? b)) 0)
    (else
     (let ((sa (%f64-bv-sign a))
           (sb (%f64-bv-sign b)))
       (cond
         ((and (= sa 1) (= sb 0)) -1)
         ((and (= sa 0) (= sb 1)) 1)
         (else
          (let ((cm (%f64-bv-cmp-mag a b)))
            (if (= sa 1) (- 0 cm) cm))))))))

;; Public / Core Bit-Exact IEEE-754 Conversion & Bytevector API (Issue #1304)
(define (make-flonum-f64-bv bv)
  (if (not (%f64-bv? bv))
      (error "make-flonum-f64-bv: expected 8-byte bytevector (CWE-20)" bv)
      (vector 'proteus-flonum-tag (%f64-bv-copy bv))))

(define (f64-bv->flonum bv)
  (make-flonum-f64-bv bv))

(define (make-flonum-ratio num den)
  (vector 'proteus-flonum-tag (%ratio->f64-bv num den #f)))

(define (make-flonum-decimal neg? mant-abs exp10)
  (vector 'proteus-flonum-tag (%decimal->f64-bv neg? mant-abs exp10)))

(define (make-flonum-micros micros-or-sym)
  (cond
    ((%f64-bv? micros-or-sym) (make-flonum-f64-bv micros-or-sym))
    ((eq? micros-or-sym 'nan) (vector 'proteus-flonum-tag (%f64-bv-pos-nan-bytes)))
    ((eq? micros-or-sym 'pos-inf) (vector 'proteus-flonum-tag (%f64-bv-pos-inf-bytes)))
    ((eq? micros-or-sym 'neg-inf) (vector 'proteus-flonum-tag (%f64-bv-neg-inf-bytes)))
    ((eq? micros-or-sym 'neg-zero) (vector 'proteus-flonum-tag (%f64-bv-neg-zero-bytes)))
    (else (vector 'proteus-flonum-tag (%ratio->f64-bv micros-or-sym 1000000 #f)))))

(define (make-flonum-hp micros mant exp10)
  (let ((neg? (if (bignum? mant) (bignum-negative? mant) (< mant 0)))
        (amant (if (bignum? mant) (bignum-abs mant) (if (< mant 0) (- 0 mant) mant))))
    (vector 'proteus-flonum-tag (%decimal->f64-bv neg? amant exp10))))

(define (make-flonum int-part micro-frac)
  (vector 'proteus-flonum-tag (%ratio->f64-bv (+ (* int-part 1000000) micro-frac) 1000000 #f)))

(define +inf.0 (vector 'proteus-flonum-tag (%f64-bv-pos-inf-bytes)))
(define -inf.0 (vector 'proteus-flonum-tag (%f64-bv-neg-inf-bytes)))
(define +nan.0 (vector 'proteus-flonum-tag (%f64-bv-pos-nan-bytes)))
(define -nan.0 (vector 'proteus-flonum-tag (%f64-bv-neg-nan-bytes)))

(define (flonum->f64-bv x)
  (cond
    ((flonum? x)
     (let ((v (vector-ref x 1)))
       (cond
         ((%f64-bv? v) v)
         ((= (vector-length x) 3)
          (let* ((p (vector-ref x 2))
                 (m (car p))
                 (e (cdr p))
                 (neg? (if (bignum? m) (bignum-negative? m) (< m 0)))
                 (am (if (bignum? m) (bignum-abs m) (if (< m 0) (- 0 m) m))))
            (%decimal->f64-bv neg? am e)))
         ((eq? v 'nan) (%f64-bv-pos-nan-bytes))
         ((eq? v 'pos-inf) (%f64-bv-pos-inf-bytes))
         ((eq? v 'neg-inf) (%f64-bv-neg-inf-bytes))
         ((eq? v 'neg-zero) (%f64-bv-neg-zero-bytes))
         (else (%ratio->f64-bv v 1000000 #f)))))
    ((or (fixnum? x) (bignum? x))
     (%ratio->f64-bv x 1 #f))
    ((ratnum? x)
     (%ratio->f64-bv (vector-ref x 1) (vector-ref x 2) #f))
    (else
     (error "flonum->f64-bv: expected real number" x))))

(define (flonum->f64-bits x)
  (let* ((bv (flonum->f64-bv x))
         (lo (+ (+ (bytevector-u8-ref bv 0) (* (bytevector-u8-ref bv 1) 256))
                (+ (* (bytevector-u8-ref bv 2) 65536) (* (bytevector-u8-ref bv 3) 16777216))))
         (hi (+ (+ (bytevector-u8-ref bv 4) (* (bytevector-u8-ref bv 5) 256))
                (+ (* (bytevector-u8-ref bv 6) 65536) (* (bytevector-u8-ref bv 7) 16777216)))))
    (bignum-demote
     (bignum-add (bignum-shift-left (%ensure-bignum hi) 32)
                 (%ensure-bignum lo)))))

(define (f64-bits->flonum u64)
  (if (or (not (and (integer? u64) (exact? u64)))
          (< u64 0)
          (> (quotient u64 4294967296) 4294967295))
      (error "f64-bits->flonum: expected exact integer in [0, 2^64-1] (CWE-190)" u64)
      (let* ((bn (%ensure-bignum u64))
             (bv (make-bytevector 8 0)))
        (let loop ((i 0) (cur bn))
          (if (>= i 8)
              (vector 'proteus-flonum-tag bv)
              (begin
                (bytevector-u8-set! bv i (bignum->fixnum (bignum-bitwise-and cur (fixnum->bignum 255))))
                (loop (+ i 1) (bignum-shift-right cur 8))))))))

(define (f64-bv-ref-flonum bv off)
  (if (or (not (bytevector? bv)) (not (exact-integer? off))
          (< off 0) (> (+ off 8) (bytevector-length bv)))
      (error "f64-bv-ref-flonum: index out of bounds (CWE-125)" off)
      (vector 'proteus-flonum-tag
              (%f64-bv-from-bytes
               (bytevector-u8-ref bv off)
               (bytevector-u8-ref bv (+ off 1))
               (bytevector-u8-ref bv (+ off 2))
               (bytevector-u8-ref bv (+ off 3))
               (bytevector-u8-ref bv (+ off 4))
               (bytevector-u8-ref bv (+ off 5))
               (bytevector-u8-ref bv (+ off 6))
               (bytevector-u8-ref bv (+ off 7))))))

(define (f64-bv-set-flonum! bv off x)
  (if (or (not (bytevector? bv)) (not (exact-integer? off))
          (< off 0) (> (+ off 8) (bytevector-length bv)))
      (error "f64-bv-set-flonum!: index out of bounds (CWE-787)" off)
      (let ((src (flonum->f64-bv x)))
        (let loop ((i 0))
          (if (< i 8)
              (begin
                (bytevector-u8-set! bv (+ off i) (bytevector-u8-ref src i))
                (loop (+ i 1))))))))

(define (f32-bv-ref-flonum bv off)
  (if (or (not (bytevector? bv)) (not (exact-integer? off))
          (< off 0) (> (+ off 4) (bytevector-length bv)))
      (error "f32-bv-ref-flonum: index out of bounds (CWE-125)" off)
      (let* ((b0 (bytevector-u8-ref bv off))
             (b1 (bytevector-u8-ref bv (+ off 1)))
             (b2 (bytevector-u8-ref bv (+ off 2)))
             (b3 (bytevector-u8-ref bv (+ off 3)))
             (sign (quotient b3 128))
             (bexp (+ (* (modulo b3 128) 2) (quotient b2 128)))
             (frac (+ (+ b0 (* b1 256)) (* (modulo b2 128) 65536))))
        (cond
          ((= bexp 255)
           (if (= frac 0)
               (vector 'proteus-flonum-tag (%f64-bv-pack sign 2047 0))
               (vector 'proteus-flonum-tag
                       (%f64-bv-pack sign 2047
                                     (bignum-bitwise-ior
                                      (bignum-shift-left (bignum-one) 51)
                                      (bignum-shift-left (%ensure-bignum frac) 29))))))
          ((= bexp 0)
           (if (= frac 0)
               (vector 'proteus-flonum-tag (if (= sign 1) (%f64-bv-neg-zero-bytes) (%f64-bv-pos-zero-bytes)))
               (vector 'proteus-flonum-tag (%f64-bv-round-to-ieee sign frac -149 #f))))
          (else
           (vector 'proteus-flonum-tag
                   (%f64-bv-pack sign (+ (- bexp 127) 1023)
                                 (bignum-shift-left (%ensure-bignum frac) 29))))))))

(define (%f32-pack-into! bv off sign bexp frac23)
  (let* ((b0 (modulo frac23 256))
         (f1 (quotient frac23 256))
         (b1 (modulo f1 256))
         (f2 (quotient f1 256))
         (b2 (+ (modulo f2 128) (* (modulo bexp 2) 128)))
         (b3 (+ (quotient bexp 2) (if (= sign 1) 128 0))))
    (bytevector-u8-set! bv off b0)
    (bytevector-u8-set! bv (+ off 1) b1)
    (bytevector-u8-set! bv (+ off 2) b2)
    (bytevector-u8-set! bv (+ off 3) b3)))

(define (f32-bv-set-flonum! bv off x)
  (if (or (not (bytevector? bv)) (not (exact-integer? off))
          (< off 0) (> (+ off 4) (bytevector-length bv)))
      (error "f32-bv-set-flonum!: index out of bounds (CWE-787)" off)
      (let* ((src (flonum->f64-bv x))
             (sign (%f64-bv-sign src))
             (bexp (%f64-bv-exp src)))
        (cond
          ((%f64-bv-nan? src)
           (let* ((frac (%f64-bv-frac-bn src))
                  (pay (bignum->fixnum (bignum-bitwise-and (bignum-shift-right frac 29) (fixnum->bignum 8388607))))
                  (qpay (if (>= pay 4194304) pay (+ pay 4194304))))
             (%f32-pack-into! bv off sign 255 qpay)))
          ((%f64-bv-inf? src)
           (%f32-pack-into! bv off sign 255 0))
          ((%f64-bv-zero? src)
           (%f32-pack-into! bv off sign 0 0))
          (else
           (let* ((frac (%f64-bv-frac-bn src))
                  (sig (if (> bexp 0) (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) frac) frac))
                  (exp2 (if (> bexp 0) (- bexp 1075) -1074))
                  (bl (%f64-bv-bit-length sig))
                  (p (+ (- bl 1) exp2)))
             (cond
               ((> p 127) (%f32-pack-into! bv off sign 255 0))
               ((< p -150) (%f32-pack-into! bv off sign 0 0))
               ((>= p -126)
                (let* ((fe0 (+ p 127))
                       (sh (- 24 bl))
                       (rounded (cond
                                  ((> sh 0) (bignum-shift-left sig sh))
                                  ((= sh 0) sig)
                                  (else (%f64-bv-round-shift sig (- 0 sh) #f))))
                       (two24 (bignum-shift-left (bignum-one) 24))
                       (carry? (bignum>=? rounded two24))
                       (fs (if carry? (bignum-shift-right rounded 1) rounded))
                       (fe (if carry? (+ fe0 1) fe0)))
                  (if (> fe 254)
                      (%f32-pack-into! bv off sign 255 0)
                      (%f32-pack-into! bv off sign fe (bignum->fixnum (bignum-bitwise-and fs (fixnum->bignum 8388607)))))))
               (else
                (let* ((sh (+ exp2 149))
                       (rounded (cond
                                  ((> sh 0) (bignum-shift-left sig sh))
                                  ((= sh 0) sig)
                                  (else (%f64-bv-round-shift sig (- 0 sh) #f))))
                       (two23 (bignum-shift-left (bignum-one) 23)))
                  (if (bignum>=? rounded two23)
                      (%f32-pack-into! bv off sign 1 0)
                      (%f32-pack-into! bv off sign 0 (bignum->fixnum rounded))))))))))))

(define (inexact z)
  (cond
    ((or (fixnum? z) (bignum? z))
     (make-flonum-ratio z 1))
    ((ratnum? z)
     (make-flonum-ratio (vector-ref z 1) (vector-ref z 2)))
    ((flonum? z)
     (if (%f64-bv? (vector-ref z 1))
         z
         (vector 'proteus-flonum-tag (flonum->f64-bv z))))
    ((compnum? z)
     (vector 'proteus-complex-tag
             (inexact (vector-ref z 1))
             (inexact (vector-ref z 2))))
    (else
     (error "inexact: expected number" z))))

(define (exact z)
  (cond
    ((fixnum? z) z)
    ((bignum? z) z)
    ((ratnum? z) z)
    ((flonum? z)
     (let ((v (vector-ref z 1)))
       (cond
         ((%f64-bv? v) (%f64-bv->exact-rat v))
         ((= (vector-length z) 3)
          (let* ((p (vector-ref z 2))
                 (m (car p))
                 (e (cdr p)))
            (cond
              ((= e 0) m)
              ((> e 0)
               (bignum-demote (bignum-mul (%ensure-bignum m) (bignum-expt-10 e))))
              (else
               (make-rational m (bignum-demote (bignum-expt-10 (- 0 e))))))))
         ((eq? v 'neg-zero) 0)
         ((or (fixnum? v) (bignum? v))
          (make-rational v 1000000))
         (else
          (error "exact: cannot convert non-finite flonum to exact" z)))))
    ((compnum? z)
     (let ((re (exact (vector-ref z 1)))
           (im (exact (vector-ref z 2))))
       (if (and (fixnum? im) (= im 0))
           re
           (vector 'proteus-complex-tag re im))))
    (else
     (error "exact: expected number" z))))

(define (exact->inexact z) (inexact z))
(define (inexact->exact z) (exact z))

(define (%flonum-neg-zero? x)
  (and (flonum? x)
       (let ((v (vector-ref x 1)))
         (if (%f64-bv? v)
             (%f64-bv-neg-zero? v)
             (eq? v 'neg-zero)))))

(define (%to-flonum-val x)
  (cond
    ((flonum? x)
     (let ((v (vector-ref x 1)))
       (cond
         ((%f64-bv? v) (%f64-bv->rounded-micros v))
         ((eq? v 'neg-zero) 0)
         (else v))))
    ((or (fixnum? x) (bignum? x))
     (bignum-demote (bignum-mul (%ensure-bignum x) (fixnum->bignum 1000000))))
    ((ratnum? x)
     (round-quotient (* (vector-ref x 1) 1000000) (vector-ref x 2)))
    (else (error "flonum operation: expected real number" x))))

(define (flo+ a b)
  (vector 'proteus-flonum-tag (%f64-bv-add (flonum->f64-bv a) (flonum->f64-bv b))))

(define flo-
  (case-lambda
    ((a)
     (let ((ba (flonum->f64-bv a)))
       (if (%f64-bv-nan? ba)
           +nan.0
           (vector 'proteus-flonum-tag (%f64-bv-neg ba)))))
    ((a b)
     (vector 'proteus-flonum-tag (%f64-bv-sub (flonum->f64-bv a) (flonum->f64-bv b))))))

(define (flo* a b)
  (vector 'proteus-flonum-tag (%f64-bv-mul (flonum->f64-bv a) (flonum->f64-bv b))))

(define flo/
  (case-lambda
    ((a)
     (vector 'proteus-flonum-tag
             (%f64-bv-div (%f64-bv-pack 0 1023 0) (flonum->f64-bv a))))
    ((a b)
     (vector 'proteus-flonum-tag (%f64-bv-div (flonum->f64-bv a) (flonum->f64-bv b))))))

(define (%real-cmp-ord a b)
  (cond
    ((and (flonum? a) (flonum? b))
     (%f64-bv-cmp-ord (flonum->f64-bv a) (flonum->f64-bv b)))
    ((flonum? a)
     (let ((ba (flonum->f64-bv a)))
       (cond
         ((%f64-bv-nan? ba) 'unordered)
         ((%f64-bv-pos-inf? ba) 1)
         ((%f64-bv-neg-inf? ba) -1)
         (else
          (let ((ra (%f64-bv->exact-rat ba)))
            (cond ((rat= ra b) 0) ((rat< ra b) -1) (else 1)))))))
    ((flonum? b)
     (let ((bb (flonum->f64-bv b)))
       (cond
         ((%f64-bv-nan? bb) 'unordered)
         ((%f64-bv-pos-inf? bb) -1)
         ((%f64-bv-neg-inf? bb) 1)
         (else
          (let ((rb (%f64-bv->exact-rat bb)))
            (cond ((rat= a rb) 0) ((rat< a rb) -1) (else 1)))))))
    (else
     (cond ((rat= a b) 0) ((rat< a b) -1) (else 1)))))

(define (flo= a b)
  (let ((c (%real-cmp-ord a b)))
    (and (fixnum? c) (= c 0))))

(define (flo< a b)
  (let ((c (%real-cmp-ord a b)))
    (and (fixnum? c) (< c 0))))

(define (flo<= a b)
  (let ((c (%real-cmp-ord a b)))
    (and (fixnum? c) (<= c 0))))

(define (flo> a b)
  (let ((c (%real-cmp-ord a b)))
    (and (fixnum? c) (> c 0))))

(define (flo>= a b)
  (let ((c (%real-cmp-ord a b)))
    (and (fixnum? c) (>= c 0))))

;; Mixed-exactness real & complex arithmetic with R7RS Inexactness Contagion
;; Note: %real-num+, %real-num-, and %real-num* serve as the LIR overflow
;; fallback targets (`proteus_fn_num_plus`, `proteus_fn_num_`, `proteus_fn_num_star`),
;; so they MUST NOT invoke generic +/-/* directly on two fixnums.
(define (%real-num+ a b)
  (cond
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum-demote (bignum-add (%ensure-bignum a) (%ensure-bignum b))))
    ((or (inexact? a) (inexact? b)) (flo+ a b))
    (else (rat+ a b))))

(define %real-num-
  (case-lambda
    ((a)
     (cond
       ((%exact-integer? a)
        (bignum-demote (bignum-negate (%ensure-bignum a))))
       ((inexact? a) (flo- a))
       (else (rat- a))))
    ((a b)
     (cond
       ((and (%exact-integer? a) (%exact-integer? b))
        (bignum-demote (bignum-sub (%ensure-bignum a) (%ensure-bignum b))))
       ((or (inexact? a) (inexact? b)) (flo- a b))
       (else (rat- a b))))))

(define (%real-num* a b)
  (cond
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum-demote (bignum-mul (%ensure-bignum a) (%ensure-bignum b))))
    ((or (inexact? a) (inexact? b)) (flo* a b))
    (else (rat* a b))))

(define %real-num/
  (case-lambda
    ((a)
     (if (inexact? a) (flo/ a) (rat/ a)))
    ((a b)
     (if (or (inexact? a) (inexact? b))
         (flo/ a b)
         (rat/ a b)))))

(define (%real-num= a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (= a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum=? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (inexact? a) (inexact? b)) (flo= a b))
    ((or (ratnum? a) (ratnum? b))
     (and (%rational? a) (%rational? b) (rat= a b)))
    (else #f)))

;; ---------------------------------------------------------------------
;; §6.2.6 Complex Numbers ((scheme complex), Issue #714)
;;   make-rectangular, make-polar, real-part, imag-part, magnitude, angle
;; ---------------------------------------------------------------------

(define (make-rectangular x1 x2)
  (if (and (fixnum? x2) (= x2 0))
      x1
      (vector 'proteus-complex-tag x1 x2)))

(define (real-part z)
  (cond
    ((compnum? z) (vector-ref z 1))
    ((%real? z) z)
    (else (error "real-part: expected complex number" z))))

(define (imag-part z)
  (cond
    ((compnum? z) (vector-ref z 2))
    ((%real? z) 0)
    (else (error "imag-part: expected complex number" z))))

(define (comp+ z1 z2)
  (make-rectangular (%real-num+ (real-part z1) (real-part z2))
                    (%real-num+ (imag-part z1) (imag-part z2))))

(define comp-
  (case-lambda
    ((z1)
     (make-rectangular (%real-num- (real-part z1))
                       (%real-num- (imag-part z1))))
    ((z1 z2)
     (make-rectangular (%real-num- (real-part z1) (real-part z2))
                       (%real-num- (imag-part z1) (imag-part z2))))))

(define (comp* z1 z2)
  (let ((a (real-part z1))
        (b (imag-part z1))
        (c (real-part z2))
        (d (imag-part z2)))
    (make-rectangular (%real-num- (%real-num* a c) (%real-num* b d))
                      (%real-num+ (%real-num* a d) (%real-num* b c)))))

(define comp/
  (case-lambda
    ((z1)
     (comp/ 1 z1))
    ((z1 z2)
     (let* ((a (real-part z1))
            (b (imag-part z1))
            (c (real-part z2))
            (d (imag-part z2))
            (denom (%real-num+ (%real-num* c c) (%real-num* d d))))
       (make-rectangular (%real-num/ (%real-num+ (%real-num* a c) (%real-num* b d)) denom)
                         (%real-num/ (%real-num- (%real-num* b c) (%real-num* a d)) denom))))))

(define (comp= z1 z2)
  (and (%real-num= (real-part z1) (real-part z2))
       (%real-num= (imag-part z1) (imag-part z2))))

(define (num+ a b)
  (if (or (compnum? a) (compnum? b))
      (comp+ a b)
      (%real-num+ a b)))

(define num-
  (case-lambda
    ((a)
     (if (compnum? a) (comp- a) (%real-num- a)))
    ((a b)
     (if (or (compnum? a) (compnum? b))
         (comp- a b)
         (%real-num- a b)))))

(define (num* a b)
  (if (or (compnum? a) (compnum? b))
      (comp* a b)
      (%real-num* a b)))

(define num/
  (case-lambda
    ((a)
     (if (compnum? a) (comp/ a) (%real-num/ a)))
    ((a b)
     (if (or (compnum? a) (compnum? b))
         (comp/ a b)
         (%real-num/ a b)))))

(define (num= a b)
  (if (or (compnum? a) (compnum? b))
      (comp= a b)
      (%real-num= a b)))

(define (num< a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (< a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum<? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (inexact? a) (inexact? b)) (flo< a b))
    (else (rat< a b))))

(define (num<= a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (<= a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum<=? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (inexact? a) (inexact? b)) (flo<= a b))
    (else (rat<= a b))))

(define (num> a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (> a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum>? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (inexact? a) (inexact? b)) (flo> a b))
    (else (rat> a b))))

(define (num>= a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (>= a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum>=? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (inexact? a) (inexact? b)) (flo>= a b))
    (else (rat>= a b))))

;; ---------------------------------------------------------------------
;; §6.2.6 Transcendental Functions & Square Root ((scheme inexact), Issue #713)
;;   Pure Scheme fixed-point micro-unit (10^6) algorithms:
;;   sqrt, exp, log, sin, cos, tan, asin, acos, atan
;; ---------------------------------------------------------------------

(define (%micro-isqrt n)
  (if (<= n 0)
      0
      (call-with-values
        (lambda () (exact-integer-sqrt n))
        (lambda (s r)
          (if (> r s) (+ s 1) s)))))

(define (sqrt z)
  (cond
    ((fixnum? z)
     (if (< z 0)
         (let ((im (sqrt (- 0 z))))
           (vector 'proteus-complex-tag 0 im))
         (call-with-values
           (lambda () (exact-integer-sqrt z))
           (lambda (s r)
             (if (= r 0)
                 s
                 (make-flonum-micros (%micro-isqrt (* z 1000000000000))))))))
    ((ratnum? z)
     (let ((n (vector-ref z 1))
           (d (vector-ref z 2)))
       (if (< n 0)
           (vector 'proteus-complex-tag 0 (sqrt (make-rational (- 0 n) d)))
           (call-with-values
             (lambda () (exact-integer-sqrt n))
             (lambda (sn rn)
               (call-with-values
                 (lambda () (exact-integer-sqrt d))
                 (lambda (sd rd)
                   (if (and (= rn 0) (= rd 0))
                       (make-rational sn sd)
                       (let ((v (round-quotient (* n 1000000) d)))
                         (make-flonum-micros (%micro-isqrt (* v 1000000))))))))))))
    ((flonum? z)
     (let ((bv (flonum->f64-bv z)))
       (cond
         ((%f64-bv-nan? bv) +nan.0)
         ((%f64-bv-pos-inf? bv) +inf.0)
         ((%f64-bv-neg-inf? bv) (vector 'proteus-complex-tag (make-flonum-ratio 0 1) +inf.0))
         ((%f64-bv-neg-zero? bv) z)
         ((%f64-bv-zero? bv) z)
         ((= (%f64-bv-sign bv) 1)
          (vector 'proteus-complex-tag
                  (make-flonum-ratio 0 1)
                  (sqrt (vector 'proteus-flonum-tag (%f64-bv-abs bv)))))
         (else
          (let* ((bexp (%f64-bv-exp bv))
                 (frac (%f64-bv-frac-bn bv))
                 (m (if (> bexp 0)
                        (bignum-bitwise-ior (bignum-shift-left (bignum-one) 52) frac)
                        frac))
                 (e (if (> bexp 0) (- bexp 1075) -1074))
                 (bl (%f64-bv-bit-length m))
                 (s0 (if (< bl 110) (- 110 bl) 0))
                 (s1 (if (= (modulo (- e s0) 2) 0) s0 (+ s0 1)))
                 (scaled (bignum-shift-left m s1))
                 (exp-r (quotient (- e s1) 2)))
            (call-with-values
              (lambda () (exact-integer-sqrt scaled))
              (lambda (q r)
                (vector 'proteus-flonum-tag
                        (%f64-bv-round-to-ieee 0 (%ensure-bignum q) exp-r (not (equal? r 0)))))))))))
    ((compnum? z)
     (let* ((a (vector-ref z 1))
            (b (vector-ref z 2))
            (r (sqrt (%real-num+ (%real-num* a a) (%real-num* b b))))
            (re (sqrt (%real-num/ (%real-num+ r a) 2)))
            (im-mag (sqrt (%real-num/ (%real-num- r a) 2)))
            (im (if (num< b 0) (num- im-mag) im-mag)))
       (make-rectangular (inexact re) (inexact im))))
    (else
     (error "sqrt: expected number" z))))

(define *s12* 1000000000000)
(define *s12-sq* 1000000000000000000000000)
(define *ln2-12* 693147180560)
(define *pi-12* 3141592653590)
(define *half-pi-12* 1570796326795)
(define *quarter-pi-12* 785398163397)
(define *two-pi-12* 6283185307180)
(define *inv-sqrt2-12* 707106781187)
(define *sqrt2-12* 1414213562373)

(define (exp z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((eq? v 'nan) +nan.0)
      ((eq? v 'pos-inf) +inf.0)
      ((eq? v 'neg-inf) (make-flonum-micros 0))
      ((= v 0) (if (exact? z) 1 (make-flonum-micros 1000000)))
      (else
       (let* ((v12 (* v 1000000))
              (k (round-quotient v12 *ln2-12*))
              (r (- v12 (* k *ln2-12*))))
         (cond
           ((> k 1024) +inf.0)
           ((< k -30) (make-flonum-micros 0))
           (else
            (let loop ((n 1) (t *s12*) (er *s12*))
              (if (<= n 14)
                  (let ((nt (round-quotient (* t r) (* n *s12*))))
                    (loop (+ n 1) nt (+ er nt)))
                  (let ((res12 (cond
                                 ((= k 0) er)
                                 ((> k 0) (* er (%int-expt 2 k)))
                                 (else (round-quotient er (%int-expt 2 (- 0 k)))))))
                    (make-flonum-ratio res12 *s12*)))))))))))

(define (%log-natural z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((eq? v 'nan) +nan.0)
      ((eq? v 'pos-inf) +inf.0)
      ((eq? v 'neg-inf) +nan.0)
      ((= v 0) (error "log: undefined for zero" z))
      ((< v 0)
       (vector 'proteus-complex-tag
               (%log-natural (make-flonum-micros (- 0 v)))
               (make-flonum-micros (round-quotient *pi-12* 1000000))))
      ((= v 1000000)
       (if (exact? z) 0 (make-flonum-micros 0)))
      (else
       (let loop ((m (* v 1000000)) (k 0))
         (cond
           ((< m *inv-sqrt2-12*)
            (loop (* m 2) (- k 1)))
           ((> m *sqrt2-12*)
            (loop (round-quotient m 2) (+ k 1)))
           (else
            (let* ((u (round-quotient (* (- m *s12*) *s12*) (+ m *s12*)))
                   (u2 (round-quotient (* u u) *s12*))
                   (u3 (round-quotient (* u u2) *s12*))
                   (u5 (round-quotient (* u3 u2) *s12*))
                   (u7 (round-quotient (* u5 u2) *s12*))
                   (u9 (round-quotient (* u7 u2) *s12*))
                   (u11 (round-quotient (* u9 u2) *s12*))
                   (u13 (round-quotient (* u11 u2) *s12*))
                   (u15 (round-quotient (* u13 u2) *s12*))
                   (ln-m (* 2 (+ u
                                 (+ (round-quotient u3 3)
                                    (+ (round-quotient u5 5)
                                       (+ (round-quotient u7 7)
                                          (+ (round-quotient u9 9)
                                             (+ (round-quotient u11 11)
                                                (+ (round-quotient u13 13)
                                                   (round-quotient u15 15))))))))))
                   (res12 (+ (* k *ln2-12*) ln-m)))
              (make-flonum-ratio res12 *s12*)))))))))

(define log
  (case-lambda
    ((z) (%log-natural z))
    ((z base)
     (let ((exact-pow
            (and (%integer? z)
                 (%integer? base)
                 (> base 1)
                 (>= z 1)
                 (let ((ez (exact z))
                       (eb (exact base)))
                   (let loop ((p 1) (k 0))
                     (cond
                       ((= p ez) (inexact k))
                       ((< p ez) (loop (* p eb) (+ k 1)))
                       (else #f)))))))
       (or exact-pow
           (flo/ (%log-natural z) (%log-natural base)))))))

(define (%sin-quarter-12 r)
  (let* ((r2 (round-quotient (* r r) *s12*))
         (t3 (round-quotient (* r r2) *s12*))
         (t5 (round-quotient (* t3 r2) *s12*))
         (t7 (round-quotient (* t5 r2) *s12*))
         (t9 (round-quotient (* t7 r2) *s12*))
         (t11 (round-quotient (* t9 r2) *s12*)))
    (- (+ (- (+ (- r (round-quotient t3 6))
                (round-quotient t5 120))
             (round-quotient t7 5040))
          (round-quotient t9 362880))
       (round-quotient t11 39916800))))

(define (%cos-quarter-12 r)
  (let* ((r2 (round-quotient (* r r) *s12*))
         (t4 (round-quotient (* r2 r2) *s12*))
         (t6 (round-quotient (* t4 r2) *s12*))
         (t8 (round-quotient (* t6 r2) *s12*))
         (t10 (round-quotient (* t8 r2) *s12*))
         (t12 (round-quotient (* t10 r2) *s12*)))
    (+ (- (+ (- (+ (- *s12* (round-quotient r2 2))
                   (round-quotient t4 24))
                (round-quotient t6 720))
             (round-quotient t8 40320))
          (round-quotient t10 3628800))
       (round-quotient t12 479001600))))

(define (%sin-half-pi-12 r)
  (cond
    ((< r 0) (- 0 (%sin-half-pi-12 (- 0 r))))
    ((> r *quarter-pi-12*) (%cos-quarter-12 (- *half-pi-12* r)))
    (else (%sin-quarter-12 r))))

(define (%cos-half-pi-12 r)
  (let ((ar (if (< r 0) (- 0 r) r)))
    (if (> ar *quarter-pi-12*)
        (%sin-quarter-12 (- *half-pi-12* ar))
        (%cos-quarter-12 ar))))

(define (%reduce-angle-12 v)
  (let* ((v12 (* v 1000000))
         (k (round-quotient v12 *two-pi-12*)))
    (- v12 (* k *two-pi-12*))))

(define (%sin-12 v)
  (let* ((r (%reduce-angle-12 v))
         (adj (cond
                ((> r *half-pi-12*) (- *pi-12* r))
                ((< r (- 0 *half-pi-12*)) (- (- 0 *pi-12*) r))
                (else r))))
    (%sin-half-pi-12 adj)))

(define (%cos-12 v)
  (let* ((r-raw (%reduce-angle-12 v))
         (r (if (< r-raw 0) (- 0 r-raw) r-raw)))
    (if (> r *half-pi-12*)
        (- 0 (%cos-half-pi-12 (- *pi-12* r)))
        (%cos-half-pi-12 r))))

(define (sin z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((or (eq? v 'nan) (eq? v 'pos-inf) (eq? v 'neg-inf)) +nan.0)
      ((= v 0) (if (exact? z) 0 (if (%flonum-neg-zero? z) z (make-flonum-micros 0))))
      (else (make-flonum-ratio (%sin-12 v) *s12*)))))

(define (cos z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((or (eq? v 'nan) (eq? v 'pos-inf) (eq? v 'neg-inf)) +nan.0)
      ((= v 0) (if (exact? z) 1 (make-flonum-micros 1000000)))
      (else (make-flonum-ratio (%cos-12 v) *s12*)))))

(define (tan z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((or (eq? v 'nan) (eq? v 'pos-inf) (eq? v 'neg-inf)) +nan.0)
      ((= v 0) (if (exact? z) 0 (if (%flonum-neg-zero? z) z (make-flonum-micros 0))))
      (else
       (let ((s12 (%sin-12 v))
             (c12 (%cos-12 v)))
         (cond
           ((= c12 0) (if (>= s12 0) +inf.0 -inf.0))
           (else (make-flonum-ratio s12 c12))))))))

(define (%atan-unit-12 u)
  ;; u in [0, 10^12]; apply half-angle reduction twice so u2 <= 0.198912e12
  (let* ((s1 (%micro-isqrt (+ *s12-sq* (* u u))))
         (u1 (round-quotient (* u *s12*) (+ *s12* s1)))
         (s2 (%micro-isqrt (+ *s12-sq* (* u1 u1))))
         (u2 (round-quotient (* u1 *s12*) (+ *s12* s2)))
         (u2-sq (round-quotient (* u2 u2) *s12*))
         (u2-3 (round-quotient (* u2 u2-sq) *s12*))
         (u2-5 (round-quotient (* u2-3 u2-sq) *s12*))
         (u2-7 (round-quotient (* u2-5 u2-sq) *s12*))
         (u2-9 (round-quotient (* u2-7 u2-sq) *s12*))
         (u2-11 (round-quotient (* u2-9 u2-sq) *s12*))
         (at2 (+ (- u2 (round-quotient u2-3 3))
                 (- (round-quotient u2-5 5)
                    (- (round-quotient u2-7 7)
                       (- (round-quotient u2-9 9)
                          (round-quotient u2-11 11)))))))
    (* 4 at2)))

(define (%atan-12 v12)
  (cond
    ((= v12 0) 0)
    ((< v12 0) (- 0 (%atan-12 (- 0 v12))))
    ((= v12 *s12*) *quarter-pi-12*)
    ((> v12 *s12*)
     (- *half-pi-12* (%atan-unit-12 (round-quotient *s12-sq* v12))))
    (else
     (%atan-unit-12 v12))))

(define atan
  (case-lambda
    ((z)
     (let ((v (%to-flonum-val z)))
       (cond
         ((eq? v 'nan) +nan.0)
         ((eq? v 'pos-inf) (make-flonum-ratio *half-pi-12* *s12*))
         ((eq? v 'neg-inf) (make-flonum-ratio (- 0 *half-pi-12*) *s12*))
         ((and (= v 0) (exact? z)) 0)
         ((and (= v 0) (%flonum-neg-zero? z)) z)
         (else (make-flonum-ratio (%atan-12 (* v 1000000)) *s12*)))))
    ((y x)
     (let ((vy (%to-flonum-val y))
           (vx (%to-flonum-val x)))
       (cond
         ((or (eq? vy 'nan) (eq? vx 'nan)) +nan.0)
         ((= vx 0)
          (cond
            ((> vy 0) (make-flonum-ratio *half-pi-12* *s12*))
            ((< vy 0) (make-flonum-ratio (- 0 *half-pi-12*) *s12*))
            ((%flonum-neg-zero? x)
             (if (%flonum-neg-zero? y)
                 (make-flonum-ratio (- 0 *pi-12*) *s12*)
                 (make-flonum-ratio *pi-12* *s12*)))
            ((%flonum-neg-zero? y) (make-flonum-micros 'neg-zero))
            (else (make-flonum-micros 0))))
         ((> vx 0)
          (if (and (= vy 0) (%flonum-neg-zero? y))
              (make-flonum-micros 'neg-zero)
              (make-flonum-ratio (%atan-12 (round-quotient (* vy *s12*) vx)) *s12*)))
         ((= vy 0)
          (if (%flonum-neg-zero? y)
              (make-flonum-ratio (- 0 *pi-12*) *s12*)
              (make-flonum-ratio *pi-12* *s12*)))
         ((> vy 0)
          (make-flonum-ratio (+ (%atan-12 (round-quotient (* vy *s12*) vx)) *pi-12*) *s12*))
         (else
          (make-flonum-ratio (- (%atan-12 (round-quotient (* vy *s12*) vx)) *pi-12*) *s12*)))))))

(define (asin z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((eq? v 'nan) +nan.0)
      ((and (= v 0) (exact? z)) 0)
      ((and (= v 0) (%flonum-neg-zero? z)) z)
      ((or (> v 1000000) (< v -1000000)) +nan.0)
      (else
       (let* ((v12 (* v 1000000))
              (c12 (%micro-isqrt (- *s12-sq* (* v12 v12)))))
         (if (= c12 0)
             (make-flonum-ratio (if (> v 0) *half-pi-12* (- 0 *half-pi-12*)) *s12*)
             (make-flonum-ratio (%atan-12 (round-quotient (* v12 *s12*) c12)) *s12*)))))))

(define (acos z)
  (let ((v (%to-flonum-val z)))
    (cond
      ((eq? v 'nan) +nan.0)
      ((and (= v 1000000) (exact? z)) 0)
      ((or (> v 1000000) (< v -1000000)) +nan.0)
      (else
       (let* ((v12 (* v 1000000))
              (c12 (%micro-isqrt (- *s12-sq* (* v12 v12)))))
         (cond
           ((= v12 0) (make-flonum-ratio *half-pi-12* *s12*))
           ((> v12 0)
            (make-flonum-ratio (%atan-12 (round-quotient (* c12 *s12*) v12)) *s12*))
           (else
            (make-flonum-ratio (+ (%atan-12 (round-quotient (* c12 *s12*) v12)) *pi-12*) *s12*))))))))

;; §6.2.6 make-polar, magnitude, angle ((scheme complex), Issue #714)

(define (make-polar r theta)
  (cond
    ((and (fixnum? theta) (= theta 0)) r)
    ((and (fixnum? r) (= r 0)) 0)
    (else
     (make-rectangular (%real-num* r (cos theta))
                       (%real-num* r (sin theta))))))

(define (magnitude z)
  (cond
    ((fixnum? z) (if (< z 0) (- 0 z) z))
    ((bignum? z) (bignum-demote (bignum-abs z)))
    ((ratnum? z)
     (let ((n (vector-ref z 1))
           (d (vector-ref z 2)))
       (make-rational (if (< n 0) (- 0 n) n) d)))
    ((flonum? z)
     (let ((bv (flonum->f64-bv z)))
       (cond
         ((%f64-bv-nan? bv) +nan.0)
         ((%f64-bv-inf? bv) +inf.0)
         ((%f64-bv-zero? bv) (make-flonum-ratio 0 1))
         ((= (%f64-bv-sign bv) 1) (vector 'proteus-flonum-tag (%f64-bv-abs bv)))
         (else z))))
    ((compnum? z)
     (let ((re (vector-ref z 1))
           (im (vector-ref z 2)))
       (cond
         ((or (infinite? re) (infinite? im)) +inf.0)
         ((or (nan? re) (nan? im)) +nan.0)
         (else
          (sqrt (%real-num+ (%real-num* re re) (%real-num* im im)))))))
    (else
     (error "magnitude: expected complex number" z))))

(define (angle z)
  (let ((re (real-part z))
        (im (imag-part z)))
    (if (and (%real-num= re 0) (%real-num= im 0))
        (error "angle: undefined for zero" z)
        (atan im re))))
