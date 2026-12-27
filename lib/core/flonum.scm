;;; =======================================================================
;;; Proteus Standard Library: SRFI 144 / (scheme flonum) Flonums
;;; Conforms to R7RS-large Tangerine Edition & SRFI 144 (all 123 symbols)
;;; Traceability: docs/ref_r7rs_compliance.md
;;;
;;; Notes:
;;;   - §6.2.6 Flonums: Built on Proteus <flonum> (#(proteus-flonum-tag
;;;     micros-or-sym)) at 10^-6 fixed micro-unit resolution with signed
;;;     zero ('neg-zero), infinities ('pos-inf / 'neg-inf), and NaN ('nan).
;;;   - SRFI 144 (make-flonum x n) = x * 2^n is defined internally as
;;;     srfi144-make-flonum and exported as make-flonum via (srfi 144) /
;;;     (scheme flonum) and interpreter_large_libs.scm to avoid colliding
;;;     with Proteus's existing base (make-flonum int-part micro-frac).
;;;   - Strictly conforms to lint_sexpr self-hosting subset rules (binary
;;;     + / * / -, no first-class car / cdr, tail-recursive loops).
;;; =======================================================================

;; §6.2.6 Flonum Representation & High-Precision Fixed-Point Scales

(define *fl-s6* 1000000)
(define *fl-s12* 1000000000000)
(define *fl-s15* 1000000000000000)

;; IEEE 754 DBL_MAX (~1.7976931348623157e308) in micro-units:
;; ((2^1024 - 2^971) * 10^6)
(define *fl-greatest-micros*
  (bignum-mul
    (bignum-sub (bignum-shift-left (bignum-one) 1024)
                (bignum-shift-left (bignum-one) 971))
    (fixnum->bignum 1000000)))

(define *fl-neg-greatest-micros*
  (bignum-negate *fl-greatest-micros*))

;;; -----------------------------------------------------------------------
;;; §1. Mathematical & Implementation Constants (39 + 6 = 45 constants)
;;; -----------------------------------------------------------------------

;; Mathematical constants (rounded to nearest 10^-6 micro-unit)
(define fl-e          (make-flonum-micros 2718282))
(define fl-1/e        (make-flonum-micros 367879))
(define fl-e-2        (make-flonum-micros 7389056))
(define fl-e-pi/4     (make-flonum-micros 2193280))
(define fl-log2-e     (make-flonum-micros 1442695))
(define fl-log10-e    (make-flonum-micros 434294))
(define fl-log-2      (make-flonum-micros 693147))
(define fl-1/log-2    (make-flonum-micros 1442695))
(define fl-log-3      (make-flonum-micros 1098612))
(define fl-log-pi     (make-flonum-micros 1144730))
(define fl-log-10     (make-flonum-micros 2302585))
(define fl-1/log-10   (make-flonum-micros 434294))
(define fl-pi         (make-flonum-micros 3141593))
(define fl-1/pi       (make-flonum-micros 318310))
(define fl-2pi        (make-flonum-micros 6283185))
(define fl-pi/2       (make-flonum-micros 1570796))
(define fl-pi/4       (make-flonum-micros 785398))
(define fl-pi-squared (make-flonum-micros 9869604))
(define fl-degree     (make-flonum-micros 17453))
(define fl-2/pi       (make-flonum-micros 636620))
(define fl-2/sqrt-pi  (make-flonum-micros 1128379))
(define fl-sqrt-2     (make-flonum-micros 1414214))
(define fl-sqrt-3     (make-flonum-micros 1732051))
(define fl-sqrt-5     (make-flonum-micros 2236068))
(define fl-sqrt-10    (make-flonum-micros 3162278))
(define fl-1/sqrt-2   (make-flonum-micros 707107))
(define fl-cbrt-2     (make-flonum-micros 1259921))
(define fl-cbrt-3     (make-flonum-micros 1442250))
(define fl-4thrt-2    (make-flonum-micros 1189207))
(define fl-phi        (make-flonum-micros 1618034))
(define fl-log-phi    (make-flonum-micros 481212))
(define fl-1/log-phi  (make-flonum-micros 2078087))
(define fl-euler      (make-flonum-micros 577216))
(define fl-e-euler    (make-flonum-micros 1781072))
(define fl-sin-1      (make-flonum-micros 841471))
(define fl-cos-1      (make-flonum-micros 540302))
(define fl-gamma-1/2  (make-flonum-micros 1772454))
(define fl-gamma-1/3  (make-flonum-micros 2678939))
(define fl-gamma-2/3  (make-flonum-micros 1354118))

;; Implementation constants (6 constants)
(define fl-greatest               (make-flonum-micros *fl-greatest-micros*))
(define fl-least                  (make-flonum-micros 1))
(define fl-epsilon                (make-flonum-micros 1))
(define fl-fast-fl+*              #f)
(define fl-integer-exponent-zero  -2147483648)
(define fl-integer-exponent-nan   -2147483648)

;;; -----------------------------------------------------------------------
;;; §2. Internal Validation, Representation & Scaling Helpers
;;; -----------------------------------------------------------------------

(define (srfi144-flonum? x)
  (and (vector? x) (= (vector-length x) 2) (eq? (vector-ref x 0) 'proteus-flonum-tag)))

(define (%fl-check x)
  (if (srfi144-flonum? x)
      (if (%flonum-neg-zero? x) 'neg-zero (%to-flonum-val x))
      (error "flonum procedure: expected flonum" x)))

(define (%fl-neg-zero? x)
  (%flonum-neg-zero? x))

(define (%fl-payload-kind v)
  (cond
    ((eq? v 'nan) 'nan)
    ((eq? v 'pos-inf) 'pos-inf)
    ((eq? v 'neg-inf) 'neg-inf)
    ((eq? v 'neg-zero) 'zero)
    ((and (fixnum? v) (= v 0)) 'zero)
    (else 'finite)))

(define (%fl-payload-neg-bit v)
  (cond
    ((or (eq? v 'neg-inf) (eq? v 'neg-zero)) 1)
    ((or (eq? v 'pos-inf) (eq? v 'nan)) 0)
    ((< v 0) 1)
    (else 0)))

(define (%fl-payload->num v)
  (if (eq? v 'neg-zero) 0 v))

(define (%fl-clamp-micros n neg-if-zero?)
  (let ((dn (if (bignum? n) (bignum-demote n) n)))
    (cond
      ((and (fixnum? dn) (= dn 0))
       (make-flonum-micros (if neg-if-zero? 'neg-zero 0)))
      ((bignum? dn)
       (cond
         ((bignum>? dn *fl-greatest-micros*) +inf.0)
         ((bignum<? dn *fl-neg-greatest-micros*) -inf.0)
         (else (make-flonum-micros dn))))
      (else
       (make-flonum-micros dn)))))

(define (%fl-negate-val v)
  (cond
    ((eq? v 'nan) +nan.0)
    ((eq? v 'pos-inf) -inf.0)
    ((eq? v 'neg-inf) +inf.0)
    ((eq? v 'neg-zero) (make-flonum-micros 0))
    ((and (fixnum? v) (= v 0)) (make-flonum-micros 'neg-zero))
    (else (%fl-clamp-micros (- 0 v) #f))))

(define (%fl-abs-micros v)
  (let ((n (%fl-payload->num v)))
    (if (< n 0) (- 0 n) n)))

;; High-precision scaled integer arithmetic at *fl-s12* (10^12)
(define (%fl-s12-mul a b)
  (round-quotient (* a b) *fl-s12*))

(define (%fl-s12-div a b)
  (round-quotient (* a *fl-s12*) b))

(define (%fl-s12-sqrt a)
  (if (<= a 0)
      0
      (%micro-isqrt (* a *fl-s12*))))

(define (%fl-from-s12 v12)
  (%fl-clamp-micros (round-quotient v12 *fl-s6*) (< v12 0)))

(define (%fl-from-s12-signed v12 neg?)
  (%fl-clamp-micros (round-quotient v12 *fl-s6*) neg?))

;; High-precision scaled integer arithmetic at *fl-s15* (10^15)
(define (%fl-s15-mul a b)
  (round-quotient (* a b) *fl-s15*))

(define (%fl-s15-div a b)
  (round-quotient (* a *fl-s15*) b))

(define *fl-ln2-15* 693147180559945)
(define *fl-pi-15* 3141592653589793)
(define *fl-half-pi-15* 1570796326794897)
(define *fl-two-pi-15* 6283185307179586)
(define *fl-inv-sqrt2-15* 707106781186548)
(define *fl-sqrt2-15* 1414213562373095)
(define *fl-sqrt-pi-15* 1772453850905516)
(define *fl-two-over-pi-15* 636619772367581)
(define *fl-two-over-sqrt-pi-15* 1128379167095513)
(define *fl-euler-15* 577215664901533)
(define *fl-ln-sqrt2pi-12* 918938533205)

;; Compute integer k = floor(log2(|x|)) for positive micro-unit integer a > 0
(define (%fl-floor-log2-micros a)
  (let* ((num (%ensure-bignum a))
         (den (fixnum->bignum *fl-s6*))
         (b-num (%bignum-bit-length num))
         (b-den (%bignum-bit-length den))
         (k-est (- b-num b-den)))
    (let adj-down ((k k-est))
      (let ((lhs (if (>= k 0) num (bignum-shift-left num (- 0 k))))
            (rhs (if (>= k 0) (bignum-shift-left den k) den)))
        (if (bignum<? lhs rhs)
            (adj-down (- k 1))
            (let adj-up ((c k))
              (let* ((nxt (+ c 1))
                     (nl (if (>= nxt 0) num (bignum-shift-left num (- 0 nxt))))
                     (nr (if (>= nxt 0) (bignum-shift-left den nxt) den)))
                (if (bignum<=? nr nl)
                    (adj-up nxt)
                    c))))))))

;;; -----------------------------------------------------------------------
;;; §3. Constructors (4 procedures)
;;; -----------------------------------------------------------------------

(define (flonum number)
  (cond
    ((srfi144-flonum? number) number)
    ((or (fixnum? number) (bignum? number))
     (%fl-clamp-micros
       (bignum-demote (bignum-mul (%ensure-bignum number) (fixnum->bignum *fl-s6*)))
       #f))
    ((ratnum? number)
     (%fl-clamp-micros
       (round-quotient (* (vector-ref number 1) *fl-s6*) (vector-ref number 2))
       (< (vector-ref number 1) 0)))
    ((compnum? number)
     (let ((im (vector-ref number 2)))
       (if (and (fixnum? im) (= im 0))
           (flonum (vector-ref number 1))
           +nan.0)))
    (else
     (if (number? number)
         +nan.0
         (error "flonum: expected number" number)))))

(define (flcopysign x y)
  (let* ((vx (%fl-check x))
         (vy (%fl-check y))
         (sx (%fl-payload-neg-bit vx))
         (sy (%fl-payload-neg-bit vy)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((= sx sy) x)
      (else (%fl-negate-val vx)))))

(define (fladjacent x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((fl=? x y) y)
      ((eq? vx 'pos-inf)
       (if (fl<? y x) fl-greatest +inf.0))
      ((eq? vx 'neg-inf)
       (if (fl>? y x) (flnegate-safe fl-greatest) -inf.0))
      (else
       (let ((nx (%fl-payload->num vx)))
         (if (fl<? x y)
             (cond
               ((and (= nx 0) (%fl-neg-zero? x)) (make-flonum-micros 1))
               ((= nx -1) (make-flonum-micros 'neg-zero))
               (else (%fl-clamp-micros (+ nx 1) #f)))
             (cond
               ((= nx 0) (make-flonum-micros -1))
               ((= nx 1) (make-flonum-micros 0))
               (else (%fl-clamp-micros (- nx 1) #f)))))))))

(define (flnegate-safe x)
  (%fl-negate-val (%fl-check x)))

;; Internal SRFI 144 (make-flonum x n) = x * 2^n (exported as make-flonum via rename)
(define (srfi144-make-flonum x n)
  (let ((vx (%fl-check x)))
    (if (not (and (integer? n) (exact? n)))
        (error "make-flonum: expected exact integer exponent" n))
    (let ((en (exact n)))
      (cond
        ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)
             (eq? vx 'neg-zero) (and (fixnum? vx) (= vx 0)))
         x)
        ((> en 1200)
         (if (< vx 0) -inf.0 +inf.0))
        ((< en -1200)
         (make-flonum-micros (if (< vx 0) 'neg-zero 0)))
        ((= en 0) x)
        ((> en 0)
         (let ((scaled (bignum-demote (bignum-shift-left (%ensure-bignum vx) en))))
           (%fl-clamp-micros scaled #f)))
        (else
         (let* ((shift (- 0 en))
                (mag (%fl-abs-micros vx))
                (den (bignum-shift-left (bignum-one) shift))
                (q (bignum-demote (round-quotient (%ensure-bignum mag) (bignum-demote den)))))
           (if (= q 0)
               (make-flonum-micros (if (< vx 0) 'neg-zero 0))
               (%fl-clamp-micros (if (< vx 0) (- 0 q) q) (< vx 0)))))))))

;;; -----------------------------------------------------------------------
;;; §4. Accessors (5 procedures)
;;; -----------------------------------------------------------------------

(define (flinteger-fraction x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) (values +nan.0 +nan.0))
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf))
       (values x (make-flonum-micros (if (eq? vx 'neg-inf) 'neg-zero 0))))
      ((eq? vx 'neg-zero)
       (values x x))
      (else
       (let* ((q (truncate-quotient vx *fl-s6*))
              (int-micros (* q *fl-s6*))
              (frac-micros (- vx int-micros))
              (neg? (< vx 0))
              (int-fl (if (= int-micros 0)
                          (make-flonum-micros (if neg? 'neg-zero 0))
                          (make-flonum-micros int-micros)))
              (frac-fl (if (= frac-micros 0)
                           (make-flonum-micros (if neg? 'neg-zero 0))
                           (make-flonum-micros frac-micros))))
         (values int-fl frac-fl))))))

(define (flexponent x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +inf.0)
      ((or (eq? vx 'neg-zero) (and (fixnum? vx) (= vx 0))) -inf.0)
      (else
       (let ((k (%fl-floor-log2-micros (%fl-abs-micros vx))))
         (make-flonum-micros (* k *fl-s6*)))))))

(define (flinteger-exponent x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) fl-integer-exponent-nan)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) 2147483647)
      ((or (eq? vx 'neg-zero) (and (fixnum? vx) (= vx 0))) fl-integer-exponent-zero)
      (else (%fl-floor-log2-micros (%fl-abs-micros vx))))))

(define (flnormalized-fraction-exponent x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) (values +nan.0 0))
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)
           (eq? vx 'neg-zero) (and (fixnum? vx) (= vx 0)))
       (values x 0))
      (else
       (let* ((e (+ (%fl-floor-log2-micros (%fl-abs-micros vx)) 1))
              (f (srfi144-make-flonum x (- 0 e))))
         (values f e))))))

(define (flsign-bit x)
  (%fl-payload-neg-bit (%fl-check x)))

;;; -----------------------------------------------------------------------
;;; §5. Predicates (17 new + flonum? from core predicates.scm)
;;; -----------------------------------------------------------------------

(define (%fl-bin=? a b)
  (let ((va (%fl-check a))
        (vb (%fl-check b)))
    (cond
      ((or (eq? va 'nan) (eq? vb 'nan)) #f)
      ((or (eq? va 'pos-inf) (eq? vb 'pos-inf))
       (eq? va vb))
      ((or (eq? va 'neg-inf) (eq? vb 'neg-inf))
       (eq? va vb))
      (else
       (let ((na (%fl-payload->num va))
             (nb (%fl-payload->num vb)))
         (if (and (fixnum? na) (fixnum? nb))
             (= na nb)
             (bignum=? (%ensure-bignum na) (%ensure-bignum nb))))))))

(define (%fl-bin<? a b)
  (let ((va (%fl-check a))
        (vb (%fl-check b)))
    (cond
      ((or (eq? va 'nan) (eq? vb 'nan)) #f)
      ((or (eq? va 'pos-inf) (eq? vb 'neg-inf)) #f)
      ((and (eq? va 'neg-inf) (eq? vb 'neg-inf)) #f)
      ((eq? va 'neg-inf) #t)
      ((eq? vb 'pos-inf) #t)
      (else
       (let ((na (%fl-payload->num va))
             (nb (%fl-payload->num vb)))
         (if (and (fixnum? na) (fixnum? nb))
             (< na nb)
             (bignum<? (%ensure-bignum na) (%ensure-bignum nb))))))))

(define (%fl-bin<=? a b)
  (or (%fl-bin=? a b) (%fl-bin<? a b)))

(define (%fl-bin>? a b)
  (%fl-bin<? b a))

(define (%fl-bin>=? a b)
  (or (%fl-bin=? a b) (%fl-bin<? b a)))

(define (%fl-chain-cmp pred a b rest)
  (let loop ((prev a) (cur b) (xs rest) (ok #t))
    (let ((next-ok (and ok (pred prev cur))))
      (if (null? xs)
          next-ok
          (loop cur (car xs) (cdr xs) next-ok)))))

(define fl=?
  (case-lambda
    ((a b) (%fl-bin=? a b))
    ((a b c) (and (%fl-bin=? a b) (%fl-bin=? b c)))
    ((a b c . rest) (%fl-chain-cmp %fl-bin=? a b (cons c rest)))))

(define fl<?
  (case-lambda
    ((a b) (%fl-bin<? a b))
    ((a b c) (and (%fl-bin<? a b) (%fl-bin<? b c)))
    ((a b c . rest) (%fl-chain-cmp %fl-bin<? a b (cons c rest)))))

(define fl>?
  (case-lambda
    ((a b) (%fl-bin>? a b))
    ((a b c) (and (%fl-bin>? a b) (%fl-bin>? b c)))
    ((a b c . rest) (%fl-chain-cmp %fl-bin>? a b (cons c rest)))))

(define fl<=?
  (case-lambda
    ((a b) (%fl-bin<=? a b))
    ((a b c) (and (%fl-bin<=? a b) (%fl-bin<=? b c)))
    ((a b c . rest) (%fl-chain-cmp %fl-bin<=? a b (cons c rest)))))

(define fl>=?
  (case-lambda
    ((a b) (%fl-bin>=? a b))
    ((a b c) (and (%fl-bin>=? a b) (%fl-bin>=? b c)))
    ((a b c . rest) (%fl-chain-cmp %fl-bin>=? a b (cons c rest)))))

(define (flunordered? x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (or (eq? vx 'nan) (eq? vy 'nan))))

(define (flinteger? x)
  (let ((vx (%fl-check x)))
    (cond
      ((symbol? vx) (eq? vx 'neg-zero))
      ((bignum? vx) (bignum-zero? (bignum-remainder vx (fixnum->bignum *fl-s6*))))
      (else (= (remainder vx *fl-s6*) 0)))))

(define (flzero? x)
  (let ((vx (%fl-check x)))
    (or (eq? vx 'neg-zero)
        (and (fixnum? vx) (= vx 0)))))

(define (flpositive? x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'pos-inf) #t)
      ((symbol? vx) #f)
      ((bignum? vx) (bignum-positive? vx))
      (else (> vx 0)))))

(define (flnegative? x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'neg-inf) #t)
      ((symbol? vx) #f) ; -0.0 is NOT negative per IEEE/R7RS/SRFI 144
      ((bignum? vx) (bignum-negative? vx))
      (else (< vx 0)))))

(define (flodd? x)
  (let ((vx (%fl-check x)))
    (if (not (flinteger? x))
        (error "flodd?: expected integer flonum" x)
        (if (flzero? x)
            #f
            (let ((q (truncate-quotient vx *fl-s6*)))
              (= (modulo q 2) 1))))))

(define (fleven? x)
  (let ((vx (%fl-check x)))
    (if (not (flinteger? x))
        (error "fleven?: expected integer flonum" x)
        (if (flzero? x)
            #t
            (let ((q (truncate-quotient vx *fl-s6*)))
              (= (modulo q 2) 0))))))

(define (flfinite? x)
  (let ((vx (%fl-check x)))
    (not (or (eq? vx 'pos-inf) (eq? vx 'neg-inf) (eq? vx 'nan)))))

(define (flinfinite? x)
  (let ((vx (%fl-check x)))
    (or (eq? vx 'pos-inf) (eq? vx 'neg-inf))))

(define (flnan? x)
  (eq? (%fl-check x) 'nan))

(define (flnormalized? x)
  (and (flfinite? x) (not (flzero? x))))

(define (fldenormalized? x)
  (%fl-check x)
  #f)

;;; -----------------------------------------------------------------------
;;; §6. Basic Arithmetic & Rounding (17 procedures)
;;; -----------------------------------------------------------------------

(define (%fl-bin-max x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((%fl-bin<? x y) y)
      ((%fl-bin>? x y) x)
      ;; Equal values (e.g. +0.0 vs -0.0): +0.0 wins per IEEE 754 maxNum
      ((%fl-neg-zero? x) y)
      (else x))))

(define (%fl-bin-min x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((%fl-bin<? x y) x)
      ((%fl-bin>? x y) y)
      ;; Equal values (e.g. +0.0 vs -0.0): -0.0 wins per IEEE 754 minNum
      ((%fl-neg-zero? y) y)
      (else x))))

(define flmax
  (case-lambda
    (() -inf.0)
    ((a) (%fl-check a) a)
    ((a b) (%fl-bin-max a b))
    ((a b . rest)
     (let loop ((acc (%fl-bin-max a b)) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin-max acc (car xs)) (cdr xs)))))))

(define flmin
  (case-lambda
    (() +inf.0)
    ((a) (%fl-check a) a)
    ((a b) (%fl-bin-min a b))
    ((a b . rest)
     (let loop ((acc (%fl-bin-min a b)) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin-min acc (car xs)) (cdr xs)))))))

(define (%fl-bin+ a b)
  (let ((va (%fl-check a))
        (vb (%fl-check b)))
    (cond
      ((or (eq? va 'nan) (eq? vb 'nan)) +nan.0)
      ((and (eq? va 'pos-inf) (eq? vb 'neg-inf)) +nan.0)
      ((and (eq? va 'neg-inf) (eq? vb 'pos-inf)) +nan.0)
      ((or (eq? va 'pos-inf) (eq? vb 'pos-inf)) +inf.0)
      ((or (eq? va 'neg-inf) (eq? vb 'neg-inf)) -inf.0)
      ((and (flzero? a) (flzero? b))
       (if (and (%fl-neg-zero? a) (%fl-neg-zero? b))
           (make-flonum-micros 'neg-zero)
           (make-flonum-micros 0)))
      (else
       (%fl-clamp-micros (+ (%fl-payload->num va) (%fl-payload->num vb)) #f)))))

(define fl+
  (case-lambda
    (() (make-flonum-micros 0))
    ((a) (%fl-check a) a)
    ((a b) (%fl-bin+ a b))
    ((a b . rest)
     (let loop ((acc (%fl-bin+ a b)) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin+ acc (car xs)) (cdr xs)))))))

(define (%fl-mul-sign va vb)
  (not (= (%fl-payload-neg-bit va) (%fl-payload-neg-bit vb))))

(define (%fl-bin* a b)
  (let ((va (%fl-check a))
        (vb (%fl-check b)))
    (cond
      ((or (eq? va 'nan) (eq? vb 'nan)) +nan.0)
      ((or (and (or (eq? va 'pos-inf) (eq? va 'neg-inf)) (flzero? b))
           (and (or (eq? vb 'pos-inf) (eq? vb 'neg-inf)) (flzero? a)))
       +nan.0)
      ((or (eq? va 'pos-inf) (eq? va 'neg-inf)
           (eq? vb 'pos-inf) (eq? vb 'neg-inf))
       (if (%fl-mul-sign va vb) -inf.0 +inf.0))
      ((or (flzero? a) (flzero? b))
       (make-flonum-micros (if (%fl-mul-sign va vb) 'neg-zero 0)))
      (else
       (let* ((na (%fl-payload->num va))
              (nb (%fl-payload->num vb))
              (neg? (%fl-mul-sign va vb))
              (prod (round-quotient (* na nb) *fl-s6*)))
         (%fl-clamp-micros prod neg?))))))

(define fl*
  (case-lambda
    (() (make-flonum-micros *fl-s6*))
    ((a) (%fl-check a) a)
    ((a b) (%fl-bin* a b))
    ((a b . rest)
     (let loop ((acc (%fl-bin* a b)) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin* acc (car xs)) (cdr xs)))))))

;; True single-rounding fused multiply-add: (x * y) + z
(define (fl+* x y z)
  (let ((vx (%fl-check x))
        (vy (%fl-check y))
        (vz (%fl-check z)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan) (eq? vz 'nan)) +nan.0)
      ((or (and (or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) (flzero? y))
           (and (or (eq? vy 'pos-inf) (eq? vy 'neg-inf)) (flzero? x)))
       +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)
           (eq? vy 'pos-inf) (eq? vy 'neg-inf))
       (let ((prod-neg? (%fl-mul-sign vx vy)))
         (cond
           ((and (not prod-neg?) (eq? vz 'neg-inf)) +nan.0)
           ((and prod-neg? (eq? vz 'pos-inf)) +nan.0)
           (prod-neg? -inf.0)
           (else +inf.0))))
      ((eq? vz 'pos-inf) +inf.0)
      ((eq? vz 'neg-inf) -inf.0)
      (else
       (let* ((nx (%fl-payload->num vx))
              (ny (%fl-payload->num vy))
              (nz (%fl-payload->num vz))
              (both-neg-zero? (and (or (flzero? x) (flzero? y))
                                   (%fl-mul-sign vx vy)
                                   (%fl-neg-zero? z)))
              (num (+ (* nx ny) (* nz *fl-s6*)))
              (res (round-quotient num *fl-s6*)))
         (%fl-clamp-micros res both-neg-zero?))))))

(define fl-
  (case-lambda
    ((a) (%fl-negate-val (%fl-check a)))
    ((a b) (%fl-bin+ a (%fl-negate-val (%fl-check b))))
    ((a b . rest)
     (let loop ((acc (%fl-bin+ a (%fl-negate-val (%fl-check b)))) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin+ acc (%fl-negate-val (%fl-check (car xs)))) (cdr xs)))))))

(define (%fl-bin/ a b)
  (let ((va (%fl-check a))
        (vb (%fl-check b))
        (neg? (%fl-mul-sign (%fl-check a) (%fl-check b))))
    (cond
      ((or (eq? va 'nan) (eq? vb 'nan)) +nan.0)
      ((and (flinfinite? a) (flinfinite? b)) +nan.0)
      ((and (flzero? a) (flzero? b)) +nan.0)
      ((flinfinite? b) (make-flonum-micros (if neg? 'neg-zero 0)))
      ((flzero? b) (if neg? -inf.0 +inf.0))
      ((flinfinite? a) (if neg? -inf.0 +inf.0))
      ((flzero? a) (make-flonum-micros (if neg? 'neg-zero 0)))
      (else
       (let* ((na (%fl-payload->num va))
              (nb (%fl-payload->num vb))
              (q (round-quotient (* na *fl-s6*) nb)))
         (%fl-clamp-micros q neg?))))))

(define fl/
  (case-lambda
    ((a) (%fl-bin/ (make-flonum-micros *fl-s6*) a))
    ((a b) (%fl-bin/ a b))
    ((a b . rest)
     (let loop ((acc (%fl-bin/ a b)) (xs rest))
       (if (null? xs)
           acc
           (loop (%fl-bin/ acc (car xs)) (cdr xs)))))))

(define (flabs x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +inf.0)
      ((eq? vx 'neg-zero) (make-flonum-micros 0))
      ((< vx 0) (make-flonum-micros (- 0 vx)))
      (else x))))

(define (flabsdiff x y)
  (flabs (fl- x y)))

(define (flposdiff x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((fl>? x y) (fl- x y))
      (else (make-flonum-micros 0)))))

(define (flsgn x)
  (let ((vx (%fl-check x)))
    (if (eq? vx 'nan)
        +nan.0
        (flcopysign (make-flonum-micros *fl-s6*) x))))

(define (flnumerator x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)
           (eq? vx 'neg-zero) (and (fixnum? vx) (= vx 0)))
       x)
      (else (numerator x)))))

(define (fldenominator x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf) (flzero? x))
       (make-flonum-micros *fl-s6*))
      (else (denominator x)))))

(define (flfloor x)
  (let ((vx (%fl-check x)))
    (cond
      ((symbol? vx) x)
      ((and (fixnum? vx) (= vx 0)) x)
      (else
       (let ((m (* (floor-quotient vx *fl-s6*) *fl-s6*)))
         (make-flonum-micros m))))))

(define (flceiling x)
  (let ((vx (%fl-check x)))
    (cond
      ((symbol? vx) x)
      ((and (fixnum? vx) (= vx 0)) x)
      (else
       (let ((m (* (ceiling-quotient vx *fl-s6*) *fl-s6*)))
         (if (and (= m 0) (< vx 0))
             (make-flonum-micros 'neg-zero)
             (make-flonum-micros m)))))))

(define (fltruncate x)
  (let ((vx (%fl-check x)))
    (cond
      ((symbol? vx) x)
      ((and (fixnum? vx) (= vx 0)) x)
      (else
       (let ((m (* (truncate-quotient vx *fl-s6*) *fl-s6*)))
         (if (and (= m 0) (< vx 0))
             (make-flonum-micros 'neg-zero)
             (make-flonum-micros m)))))))

(define (flround x)
  (let ((vx (%fl-check x)))
    (cond
      ((symbol? vx) x)
      ((and (fixnum? vx) (= vx 0)) x)
      (else
       (let ((m (* (round-quotient vx *fl-s6*) *fl-s6*)))
         (if (and (= m 0) (< vx 0))
             (make-flonum-micros 'neg-zero)
             (make-flonum-micros m)))))))

;;; -----------------------------------------------------------------------
;;; §7. Exponents, Roots, Hypotenuse & Logarithms (13 procedures)
;;; -----------------------------------------------------------------------

(define (%fl-exp-s12-pos v12)
  ;; Compute exp(v12 / 10^12) in s12 units with range check
  (let ((k (round-quotient v12 *ln2-12*)))
    (cond
      ((> k 1024) 'overflow)
      ((< k -45) 0)
      (else
       (let ((r (- v12 (* k *ln2-12*))))
         (let loop ((n 1) (t *fl-s12*) (er *fl-s12*))
           (if (<= n 18)
               (let ((nt (round-quotient (* t r) (* n *fl-s12*))))
                 (loop (+ n 1) nt (+ er nt)))
               (cond
                 ((= k 0) er)
                 ((> k 0) (* er (%int-expt 2 k)))
                 (else (round-quotient er (%int-expt 2 (- 0 k))))))))))))

(define (%fl-exp-s15 r15)
  ;; Compute exp(r15 / 10^15) in s15 units
  (let ((k (round-quotient r15 *fl-ln2-15*)))
    (cond
      ((> k 1024) 'overflow)
      ((< k -55) 0)
      (else
       (let ((r (- r15 (* k *fl-ln2-15*))))
         (let loop ((n 1) (t *fl-s15*) (er *fl-s15*))
           (if (<= n 20)
               (let ((nt (round-quotient (* t r) (* n *fl-s15*))))
                 (loop (+ n 1) nt (+ er nt)))
               (cond
                 ((= k 0) er)
                 ((> k 0) (* er (%int-expt 2 k)))
                 (else (round-quotient er (%int-expt 2 (- 0 k))))))))))))

(define (flexp x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) (make-flonum-micros 0))
      ((flzero? x) (make-flonum-micros *fl-s6*))
      ((> vx 710000000) +inf.0)
      ((< vx -30000000) (make-flonum-micros 0))
      (else
       (let ((e12 (%fl-exp-s12-pos (* vx *fl-s6*))))
         (if (eq? e12 'overflow)
             +inf.0
             (%fl-from-s12 e12)))))))

(define (flexp2 x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) (make-flonum-micros 0))
      ((flzero? x) (make-flonum-micros *fl-s6*))
      ((> vx 1025000000) +inf.0)
      ((< vx -30000000) (make-flonum-micros 0))
      (else
       (let ((k (round-quotient vx *fl-s6*)))
         (if (= (* k *fl-s6*) vx)
             (if (> k 0)
                 (%fl-clamp-micros (bignum-shift-left (fixnum->bignum *fl-s6*) k) #f)
                 (make-flonum-micros (round-quotient *fl-s6* (%int-expt 2 (- 0 k)))))
             (let ((e12 (%fl-exp-s12-pos (* (round-quotient (* vx *ln2-12*) *fl-s6*) 1))))
               (if (eq? e12 'overflow)
                   +inf.0
                   (%fl-from-s12 e12)))))))))

(define (flexp-1 x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) (make-flonum-micros (- 0 *fl-s6*)))
      ((flzero? x) x)
      ((< (if (< vx 0) (- 0 vx) vx) 10000)
       ;; For small |x| < 0.01, compute Taylor series directly in s15: x + x^2/2! + x^3/3! + ...
       (let ((x15 (* vx 1000000000)))
         (let loop ((n 2) (t x15) (sum x15))
           (if (> n 8)
               (%fl-clamp-micros (round-quotient sum 1000000000) (< sum 0))
               (let ((nt (round-quotient (* t x15) (* n *fl-s15*))))
                 (loop (+ n 1) nt (+ sum nt)))))))
      (else (fl- (flexp x) (make-flonum-micros *fl-s6*))))))

(define (flsquare x)
  (fl* x x))

(define (flsqrt x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((flzero? x) x)
      ((< vx 0) +nan.0)
      (else
       (make-flonum-micros (%micro-isqrt (* vx *fl-s6*)))))))

(define (flcbrt x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf) (flzero? x)) x)
      (else
       (let* ((neg? (< vx 0))
              (mag (%fl-abs-micros vx))
              ;; Find integer root of target = mag * 10^12 so root^3 ~= mag * 10^12
              (target (* mag *fl-s12*))
              (bits (%bignum-bit-length (%ensure-bignum target)))
              (hi (bignum-demote (bignum-shift-left (bignum-one) (+ (quotient bits 3) 2)))))
         (let loop ((lo 0) (h hi) (ans 0))
           (if (<= lo h)
               (let* ((mid (quotient (+ lo h) 2))
                      (m3 (* (* mid mid) mid)))
                 (if (<= m3 target)
                     (loop (+ mid 1) h mid)
                     (loop lo (- mid 1) ans)))
               (let* ((err-lo (- target (* (* ans ans) ans)))
                      (nxt (+ ans 1))
                      (err-hi (- (* (* nxt nxt) nxt) target))
                      (best (if (< err-hi err-lo) nxt ans)))
                 (make-flonum-micros (if neg? (- 0 best) best))))))))))

(define (flhypot x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ;; IEEE 754 / SRFI 144: infinite in either arg returns +inf.0 even if other is NaN
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)
           (eq? vy 'pos-inf) (eq? vy 'neg-inf))
       +inf.0)
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((flzero? x) (flabs y))
      ((flzero? y) (flabs x))
      (else
       (let* ((ax (%fl-abs-micros vx))
              (ay (%fl-abs-micros vy))
              (mx (if (>= ax ay) ax ay))
              (mn (if (< ax ay) ax ay))
              (u12 (round-quotient (* mn *fl-s12*) mx))
              (rad (%micro-isqrt (+ (* *fl-s12* *fl-s12*) (* u12 u12))))
              (res (round-quotient (* mx rad) *fl-s12*)))
         (%fl-clamp-micros res #f))))))

(define (%fl-log-s12-raw v-micros)
  ;; Compute ln(v-micros / 10^6) in s12 units using bit-length normalization
  (let* ((v12 (* v-micros *fl-s6*))
         (e-approx (%fl-floor-log2-micros v-micros))
         (m0 (if (= e-approx 0)
                 v12
                 (if (> e-approx 0)
                     (round-quotient v12 (bignum-shift-left (bignum-one) e-approx))
                     (* v12 (bignum-shift-left (bignum-one) (- 0 e-approx)))))))
    ;; Normalize m0 into [1/sqrt(2), sqrt(2)]
    (let loop ((m m0) (k e-approx))
      (cond
        ((< m *inv-sqrt2-12*) (loop (* m 2) (- k 1)))
        ((> m *sqrt2-12*) (loop (round-quotient m 2) (+ k 1)))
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
                                                (round-quotient u15 15)))))))))))
           (+ (* k *ln2-12*) ln-m)))))))

(define (%fl-log-s15-raw v-micros)
  (let* ((v15 (* v-micros 1000000000))
         (e-approx (%fl-floor-log2-micros v-micros))
         (m0 (if (= e-approx 0)
                 v15
                 (if (> e-approx 0)
                     (round-quotient v15 (bignum-shift-left (bignum-one) e-approx))
                     (* v15 (bignum-shift-left (bignum-one) (- 0 e-approx)))))))
    (let loop ((m m0) (k e-approx))
      (cond
        ((< m *fl-inv-sqrt2-15*) (loop (* m 2) (- k 1)))
        ((> m *fl-sqrt2-15*) (loop (round-quotient m 2) (+ k 1)))
        (else
         (let* ((u (round-quotient (* (- m *fl-s15*) *fl-s15*) (+ m *fl-s15*)))
                (u2 (round-quotient (* u u) *fl-s15*)))
           (let ser ((j 1) (term u) (acc u))
             (if (> j 19)
                 (+ (* k *fl-ln2-15*) (* 2 acc))
                 (let ((nterm (round-quotient (* term u2) *fl-s15*))
                       (nj (+ j 2)))
                   (ser nj nterm (+ acc (round-quotient nterm nj))))))))))))

(define (fllog x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((flzero? x) -inf.0)
      ((< vx 0) +nan.0)
      ((= vx *fl-s6*) (make-flonum-micros 0))
      (else (%fl-from-s12 (%fl-log-s12-raw vx))))))

(define (fllog1+ x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((flzero? x) x)
      ((= vx (- 0 *fl-s6*)) -inf.0)
      ((< vx (- 0 *fl-s6*)) +nan.0)
      ((< (if (< vx 0) (- 0 vx) vx) 10000)
       ;; For small |x| < 0.01, artanh(x / (2 + x)) converges extremely fast
       (let* ((x15 (* vx 1000000000))
              (u (round-quotient (* x15 *fl-s15*) (+ (* 2 *fl-s15*) x15)))
              (u2 (round-quotient (* u u) *fl-s15*))
              (u3 (round-quotient (* u u2) *fl-s15*))
              (u5 (round-quotient (* u3 u2) *fl-s15*))
              (res15 (* 2 (+ u (+ (round-quotient u3 3) (round-quotient u5 5))))))
         (%fl-clamp-micros (round-quotient res15 1000000000) (< res15 0))))
      (else (%fl-from-s12 (%fl-log-s12-raw (+ *fl-s6* vx)))))))

(define (fllog2 x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((flzero? x) -inf.0)
      ((< vx 0) +nan.0)
      ((= vx *fl-s6*) (make-flonum-micros 0))
      (else
       (let* ((ln12 (%fl-log-s12-raw vx))
              (log2-res (round-quotient (* ln12 *fl-s6*) *ln2-12*)))
         (%fl-clamp-micros log2-res #f))))))

(define (fllog10 x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((flzero? x) -inf.0)
      ((< vx 0) +nan.0)
      ((= vx *fl-s6*) (make-flonum-micros 0))
      (else
       (let* ((ln12 (%fl-log-s12-raw vx))
              ;; ln(10) * 10^12 = 2302585092994
              (log10-res (round-quotient (* ln12 *fl-s6*) 2302585092994)))
         (%fl-clamp-micros log10-res #f))))))

(define (make-fllog-base base)
  (let ((vb (%fl-check base)))
    (cond
      ((or (eq? vb 'nan) (eq? vb 'neg-inf) (< (%fl-payload->num vb) 0))
       (lambda (x) (%fl-check x) +nan.0))
      ((eq? vb 'pos-inf)
       (lambda (x)
         (let ((vx (%fl-check x)))
           (cond
             ((or (eq? vx 'nan) (eq? vx 'neg-inf) (< (%fl-payload->num vx) 0)) +nan.0)
             ((eq? vx 'pos-inf) +nan.0)
             ((flzero? x) -inf.0)
             (else (make-flonum-micros 0))))))
      ((flzero? base)
       (lambda (x)
         (let ((vx (%fl-check x)))
           (cond
             ((or (eq? vx 'nan) (eq? vx 'neg-inf) (< (%fl-payload->num vx) 0)) +nan.0)
             ((flzero? x) +nan.0)
             ((eq? vx 'pos-inf) -inf.0)
             (else (make-flonum-micros 0))))))
      ((= vb *fl-s6*)
       (lambda (x)
         (let ((vx (%fl-check x)))
           (cond
             ((or (eq? vx 'nan) (= (%fl-payload->num vx) *fl-s6*) (< (%fl-payload->num vx) 0)) +nan.0)
             ((eq? vx 'pos-inf) +inf.0)
             ((flzero? x) -inf.0)
             ((> vx *fl-s6*) +inf.0)
             (else -inf.0)))))
      (else
       (let ((ln-b (%fl-log-s12-raw vb)))
         (lambda (x)
           (let ((vx (%fl-check x)))
             (cond
               ((eq? vx 'nan) +nan.0)
               ((eq? vx 'neg-inf) +nan.0)
               ((eq? vx 'pos-inf) (if (> vb *fl-s6*) +inf.0 -inf.0))
               ((flzero? x) (if (> vb *fl-s6*) -inf.0 +inf.0))
               ((< vx 0) +nan.0)
               ((= vx *fl-s6*) (make-flonum-micros 0))
               (else
                (%fl-clamp-micros (round-quotient (* (%fl-log-s12-raw vx) *fl-s6*) ln-b) #f))))))))))

(define (flexpt x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((and (not (eq? vx 'nan)) (not (symbol? vx)) (= vx *fl-s6*))
       (make-flonum-micros *fl-s6*))
      ((flzero? y) (make-flonum-micros *fl-s6*))
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((flzero? x)
       (let ((neg-zero? (%fl-neg-zero? x))
             (odd-neg-int? (and (flinteger? y) (flodd? y)))
             (y-neg? (flnegative? y)))
         (if y-neg?
             (if (and neg-zero? odd-neg-int?) -inf.0 +inf.0)
             (if (and neg-zero? odd-neg-int?)
                 (make-flonum-micros 'neg-zero)
                 (make-flonum-micros 0)))))
      ((eq? vy 'pos-inf)
       (let ((ax (flabs x)))
         (cond
           ((fl=? ax (make-flonum-micros *fl-s6*)) (make-flonum-micros *fl-s6*))
           ((fl>? ax (make-flonum-micros *fl-s6*)) +inf.0)
           (else (make-flonum-micros 0)))))
      ((eq? vy 'neg-inf)
       (let ((ax (flabs x)))
         (cond
           ((fl=? ax (make-flonum-micros *fl-s6*)) (make-flonum-micros *fl-s6*))
           ((fl>? ax (make-flonum-micros *fl-s6*)) (make-flonum-micros 0))
           (else +inf.0))))
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf))
       (let* ((y-neg? (flnegative? y))
              (odd-int? (and (flinteger? y) (flodd? y)))
              (neg-res? (and (eq? vx 'neg-inf) odd-int?)))
         (if y-neg?
             (make-flonum-micros (if neg-res? 'neg-zero 0))
             (if neg-res? -inf.0 +inf.0))))
      ((< vx 0)
       (if (not (flinteger? y))
           +nan.0
           (let* ((ey (truncate-quotient vy *fl-s6*))
                  (neg-res? (= (modulo ey 2) 1))
                  (abs-res (flexpt (flabs x) y)))
             (if neg-res? (fl- abs-res) abs-res))))
      ((flinteger? y)
       (let ((ey (truncate-quotient vy *fl-s6*)))
         (if (<= (if (< ey 0) (- 0 ey) ey) 64)
             (let* ((neg-exp? (< ey 0))
                    (p (if neg-exp? (- 0 ey) ey)))
               (let loop ((b x) (e p) (acc (make-flonum-micros *fl-s6*)))
                 (cond
                   ((= e 0) (if neg-exp? (fl/ acc) acc))
                   ((= (modulo e 2) 1) (loop (fl* b b) (quotient e 2) (fl* acc b)))
                   (else (loop (fl* b b) (quotient e 2) acc)))))
             (flexp (fl* y (fllog x))))))
      (else
       (let* ((ln-x (%fl-log-s12-raw vx))
              (prod12 (round-quotient (* vy ln-x) *fl-s6*))
              (e12 (%fl-exp-s12-pos prod12)))
         (if (eq? e12 'overflow)
             +inf.0
             (%fl-from-s12 e12)))))))

;;; -----------------------------------------------------------------------
;;; §8. Trigonometric & Hyperbolic Functions (12 procedures)
;;; -----------------------------------------------------------------------

(define (flsin x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? x) x)
      (else (make-flonum-micros (round-quotient (%sin-12 vx) *fl-s6*))))))

(define (flcos x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? x) (make-flonum-micros *fl-s6*))
      (else (make-flonum-micros (round-quotient (%cos-12 vx) *fl-s6*))))))

(define (fltan x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? x) x)
      (else
       (let ((s12 (%sin-12 vx))
             (c12 (%cos-12 vx)))
         (if (= c12 0)
             (if (>= s12 0) +inf.0 -inf.0)
             (%fl-clamp-micros (round-quotient (* s12 *fl-s6*) c12) #f)))))))

(define (flasin x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? x) x)
      ((or (> vx *fl-s6*) (< vx (- 0 *fl-s6*))) +nan.0)
      (else
       (let* ((v12 (* vx *fl-s6*))
              (c12 (%micro-isqrt (- *s12-sq* (* v12 v12)))))
         (if (= c12 0)
             (make-flonum-micros (round-quotient (if (> vx 0) *half-pi-12* (- 0 *half-pi-12*)) *fl-s6*))
             (make-flonum-micros (round-quotient (%atan-12 (round-quotient (* v12 *s12*) c12)) *fl-s6*))))))))

(define (flacos x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((and (not (eq? vx 'neg-zero)) (> vx *fl-s6*)) +nan.0)
      ((and (not (eq? vx 'neg-zero)) (< vx (- 0 *fl-s6*))) +nan.0)
      (else
       (let* ((nx (%fl-payload->num vx))
              (v12 (* nx *fl-s6*))
              (c12 (%micro-isqrt (- *s12-sq* (* v12 v12)))))
         (cond
           ((= v12 0) (make-flonum-micros (round-quotient *half-pi-12* *fl-s6*)))
           ((> v12 0) (make-flonum-micros (round-quotient (%atan-12 (round-quotient (* c12 *s12*) v12)) *fl-s6*)))
           (else (make-flonum-micros (round-quotient (+ (%atan-12 (round-quotient (* c12 *s12*) v12)) *pi-12*) *fl-s6*)))))))))

(define flatan
  (case-lambda
    ((y)
     (let ((vy (%fl-check y)))
       (cond
         ((eq? vy 'nan) +nan.0)
         ((eq? vy 'pos-inf) fl-pi/2)
         ((eq? vy 'neg-inf) (fl- fl-pi/2))
         ((flzero? y) y)
         (else (make-flonum-micros (round-quotient (%atan-12 (* vy *fl-s6*)) *fl-s6*))))))
    ((y x)
     (let ((vy (%fl-check y))
           (vx (%fl-check x)))
       (cond
         ((or (eq? vy 'nan) (eq? vx 'nan)) +nan.0)
         ((or (eq? vy 'pos-inf) (eq? vy 'neg-inf))
          (let ((yneg? (eq? vy 'neg-inf)))
            (cond
              ((eq? vx 'pos-inf)
               (if yneg? (fl- fl-pi/4) fl-pi/4))
              ((eq? vx 'neg-inf)
               (let ((three-pi-4 (make-flonum-micros 2356194)))
                 (if yneg? (fl- three-pi-4) three-pi-4)))
              (else (if yneg? (fl- fl-pi/2) fl-pi/2)))))
         ((eq? vx 'pos-inf)
          (if (flnegative? y)
              (if (flzero? y) (make-flonum-micros 'neg-zero) (make-flonum-micros 0))
              (if (%fl-neg-zero? y) (make-flonum-micros 'neg-zero) (make-flonum-micros 0))))
         ((eq? vx 'neg-inf)
          (if (or (flnegative? y) (%fl-neg-zero? y)) (fl- fl-pi) fl-pi))
         ((flzero? x)
          (cond
            ((> (%fl-payload->num vy) 0) fl-pi/2)
            ((< (%fl-payload->num vy) 0) (fl- fl-pi/2))
            ((%fl-neg-zero? x)
             (if (%fl-neg-zero? y) (fl- fl-pi) fl-pi))
            ((%fl-neg-zero? y) (make-flonum-micros 'neg-zero))
            (else (make-flonum-micros 0))))
         ((> vx 0)
          (if (flzero? y)
              y
              (make-flonum-micros
                (round-quotient (%atan-12 (round-quotient (* vy *s12*) vx)) *fl-s6*))))
         ((flzero? y)
          (if (%fl-neg-zero? y) (fl- fl-pi) fl-pi))
         ((> vy 0)
          (make-flonum-micros
            (round-quotient (+ (%atan-12 (round-quotient (* vy *s12*) vx)) *pi-12*) *fl-s6*)))
         (else
          (make-flonum-micros
            (round-quotient (- (%atan-12 (round-quotient (* vy *s12*) vx)) *pi-12*) *fl-s6*))))))))

(define (flsinh x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf) (flzero? x)) x)
      ((> vx 710000000) +inf.0)
      ((< vx -710000000) -inf.0)
      ((< (if (< vx 0) (- 0 vx) vx) 10000)
       ;; Taylor series x + x^3/6 for small |x|
       (let* ((x15 (* vx 1000000000))
              (x2 (round-quotient (* x15 x15) *fl-s15*))
              (x3 (round-quotient (* x15 x2) *fl-s15*))
              (res15 (+ x15 (round-quotient x3 6))))
         (%fl-clamp-micros (round-quotient res15 1000000000) #f)))
      (else
       (let* ((ax (%fl-abs-micros vx))
              (ep (%fl-exp-s12-pos (* ax *fl-s6*))))
         (if (eq? ep 'overflow)
             (if (< vx 0) -inf.0 +inf.0)
             (let* ((em (round-quotient (* *fl-s12* *fl-s12*) ep))
                    (sh (round-quotient (- ep em) 2))
                    (signed (if (< vx 0) (- 0 sh) sh)))
               (%fl-from-s12 signed))))))))

(define (flcosh x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +inf.0)
      ((flzero? x) (make-flonum-micros *fl-s6*))
      ((or (> vx 710000000) (< vx -710000000)) +inf.0)
      (else
       (let* ((ax (%fl-abs-micros vx))
              (ep (%fl-exp-s12-pos (* ax *fl-s6*))))
         (if (eq? ep 'overflow)
             +inf.0
             (let ((em (round-quotient (* *fl-s12* *fl-s12*) ep)))
               (%fl-from-s12 (round-quotient (+ ep em) 2)))))))))

(define (fltanh x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) (make-flonum-micros *fl-s6*))
      ((eq? vx 'neg-inf) (make-flonum-micros (- 0 *fl-s6*)))
      ((flzero? x) x)
      ((> vx 20000000) (make-flonum-micros *fl-s6*))
      ((< vx -20000000) (make-flonum-micros (- 0 *fl-s6*)))
      (else
       (let* ((e2x (%fl-exp-s12-pos (* (* 2 vx) *fl-s6*)))
              (res (round-quotient (* (- e2x *fl-s12*) *fl-s6*) (+ e2x *fl-s12*))))
         (make-flonum-micros res))))))

(define (flasinh x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf) (flzero? x)) x)
      ((< (if (< vx 0) (- 0 vx) vx) 10000) x)
      (else
       (let* ((neg? (< vx 0))
              (ax (if neg? (- 0 vx) vx))
              ;; ln(ax + sqrt(ax^2 + 1)) in s12 without overflow
              (rad12 (if (> ax 1000000000000)
                         (* ax *fl-s6*)
                         (%micro-isqrt (+ (* (* ax *fl-s6*) (* ax *fl-s6*)) (* *fl-s12* *fl-s12*)))))
              (sum-micros (+ ax (round-quotient rad12 *fl-s6*)))
              (res12 (%fl-log-s12-raw sum-micros)))
         (%fl-from-s12 (if neg? (- 0 res12) res12)))))))

(define (flacosh x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((or (flzero? x) (< vx *fl-s6*)) +nan.0)
      ((= vx *fl-s6*) (make-flonum-micros 0))
      (else
       (let* ((x12 (* vx *fl-s6*))
              (sq-diff (if (> vx 1000000000000)
                           (* x12 x12)
                           (- (* x12 x12) (* *fl-s12* *fl-s12*))))
              (rad-micros (round-quotient (%micro-isqrt sq-diff) *fl-s6*))
              (res12 (%fl-log-s12-raw (+ vx rad-micros))))
         (%fl-from-s12 res12))))))

(define (flatanh x)
  (let ((vx (%fl-check x)))
    (cond
      ((or (eq? vx 'nan) (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? x) x)
      ((= vx *fl-s6*) +inf.0)
      ((= vx (- 0 *fl-s6*)) -inf.0)
      ((or (> vx *fl-s6*) (< vx (- 0 *fl-s6*))) +nan.0)
      (else
       (let* ((num (+ *fl-s6* vx))
              (den (- *fl-s6* vx))
              (ratio-micros (round-quotient (* num *fl-s6*) den))
              (res12 (round-quotient (%fl-log-s12-raw ratio-micros) 2)))
         (%fl-from-s12 res12))))))

;;; -----------------------------------------------------------------------
;;; §9. Integer Division & Remainder (3 procedures)
;;; -----------------------------------------------------------------------

(define (flquotient x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y))
        (neg? (%fl-mul-sign (%fl-check x) (%fl-check y))))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? y) +nan.0)
      ((or (eq? vy 'pos-inf) (eq? vy 'neg-inf))
       (make-flonum-micros (if neg? 'neg-zero 0)))
      ((flzero? x) x)
      (else
       (let* ((nx (%fl-payload->num vx))
              (ny (%fl-payload->num vy))
              (q (truncate-quotient nx ny)))
         (if (= q 0)
             (make-flonum-micros (if neg? 'neg-zero 0))
             (%fl-clamp-micros (* q *fl-s6*) neg?)))))))

(define (flremainder x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) +nan.0)
      ((flzero? y) +nan.0)
      ((or (eq? vy 'pos-inf) (eq? vy 'neg-inf)) x)
      ((flzero? x) x)
      (else
       (let* ((nx (%fl-payload->num vx))
              (ny (%fl-payload->num vy)))
         (call-with-values (lambda () (round/ nx ny))
           (lambda (q r)
             (if (= r 0)
                 (make-flonum-micros (if (< nx 0) 'neg-zero 0))
                 (make-flonum-micros r)))))))))

(define (flremquo x y)
  (let ((vx (%fl-check x))
        (vy (%fl-check y)))
    (cond
      ((or (eq? vx 'nan) (eq? vy 'nan)
           (eq? vx 'pos-inf) (eq? vx 'neg-inf)
           (flzero? y))
       (values +nan.0 0))
      ((or (eq? vy 'pos-inf) (eq? vy 'neg-inf))
       (values x 0))
      ((flzero? x)
       (values x 0))
      (else
       (let* ((nx (%fl-payload->num vx))
              (ny (%fl-payload->num vy)))
         (call-with-values (lambda () (round/ nx ny))
           (lambda (q r)
             (let ((rem-fl (if (= r 0)
                               (make-flonum-micros (if (< nx 0) 'neg-zero 0))
                               (make-flonum-micros r))))
               (values rem-fl q)))))))))

;;; -----------------------------------------------------------------------
;;; §10. Special Functions: Gamma, Erf, Bessel (6 procedures)
;;; -----------------------------------------------------------------------

;; Lanczos coefficients (g=7, n=9) scaled by 10^12
(define *fl-lanczos-coefs*
  (vector
    999999999999
    676520368121885
    -1259139216722403
    771323428777653
    -176615029162141
    12507343278687
    -138571095266
    9984370
    150563))

(define (%fl-lanczos-loggamma-s12 z-micros)
  ;; Computes ln(Gamma(z)) in s12 units for z > 0 (micros > 0)
  ;; Uses reflection if z < 0.5 handled by caller, so here assume z >= 0.5 (z-micros >= 500000)
  (let* ((zm (- z-micros *fl-s6*))
         (sum12
          (let loop ((k 1) (acc (vector-ref *fl-lanczos-coefs* 0)))
            (if (> k 8)
                acc
                (let* ((ck (vector-ref *fl-lanczos-coefs* k))
                       (denom-micros (+ zm (* k *fl-s6*)))
                       (term (round-quotient (* ck *fl-s6*) denom-micros)))
                  (loop (+ k 1) (+ acc term))))))
         (t-micros (+ zm 7500000))
         (ln-t12 (%fl-log-s12-raw t-micros))
         (sum-micros (round-quotient sum12 *fl-s6*))
         (ln-sum12 (%fl-log-s12-raw sum-micros))
         ;; (zm + 0.5) * ln(t) - t + ln(sqrt(2*pi)) + ln(sum)
         (zphalf-micros (+ zm 500000))
         (term1 (round-quotient (* zphalf-micros ln-t12) *fl-s6*))
         (t12 (* t-micros *fl-s6*)))
    (+ (+ (- term1 t12) *fl-ln-sqrt2pi-12*) ln-sum12)))

(define (flloggamma x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) (values +nan.0 +nan.0))
      ((eq? vx 'pos-inf) (values +inf.0 (make-flonum-micros *fl-s6*)))
      ((eq? vx 'neg-inf) (values +inf.0 +nan.0))
      ((flzero? x) (values +inf.0 (make-flonum-micros *fl-s6*)))
      ((and (flinteger? x) (< vx 0))
       ;; Non-positive integers: log|Gamma(x)| = +inf.0, sign = (-1)^(floor(x))
       ;; Matching Gauche/C99 signgam convention: odd negative ints -> -1.0, even -> +1.0
       (let* ((n (truncate-quotient vx *fl-s6*))
              (sgn-fl (if (= (modulo n 2) 0)
                          (make-flonum-micros *fl-s6*)
                          (make-flonum-micros (- 0 *fl-s6*)))))
         (values +inf.0 sgn-fl)))
      ((or (= vx *fl-s6*) (= vx (* 2 *fl-s6*)))
       (values (make-flonum-micros 0) (make-flonum-micros *fl-s6*)))
      ((> vx 0)
       (let ((lg12 (if (< vx 500000)
                       ;; Gamma(z) = Gamma(z + 1) / z -> ln(Gamma(z)) = ln(Gamma(z+1)) - ln(z)
                       (- (%fl-lanczos-loggamma-s12 (+ vx *fl-s6*))
                          (%fl-log-s12-raw vx))
                       (%fl-lanczos-loggamma-s12 vx))))
         (values (%fl-from-s12 lg12) (make-flonum-micros *fl-s6*))))
      (else
       ;; z < 0 non-integer: ln|Gamma(z)| = ln(pi) - ln|sin(pi*z)| - ln(Gamma(1 - z))
       (let* ((ax (- 0 vx))
              (q (floor-quotient ax *fl-s6*))
              (frac (- ax (* q *fl-s6*))) ; frac in (0, 10^6)
              ;; sign of Gamma(z) = sign(sin(pi*z)):
              ;; z = -(q + f): sin(pi*z) = -sin(pi*(q+f)) = -((-1)^q * sin(pi*f))
              ;; So q even -> sign = -1, q odd -> sign = +1
              (sgn-fl (if (= (modulo q 2) 0)
                          (make-flonum-micros (- 0 *fl-s6*))
                          (make-flonum-micros *fl-s6*)))
              (pi-f-micros (round-quotient (* frac *pi-12*) *fl-s12*))
              (sin12 (%sin-12 pi-f-micros))
              (abs-sin-micros (round-quotient (if (< sin12 0) (- 0 sin12) sin12) *fl-s6*))
              (ln-pi12 1144729885849)
              (ln-sin12 (%fl-log-s12-raw (if (< abs-sin-micros 1) 1 abs-sin-micros)))
              (lg1mz12 (%fl-lanczos-loggamma-s12 (+ *fl-s6* ax)))
              (lg12 (- (- ln-pi12 ln-sin12) lg1mz12)))
         (values (%fl-from-s12 lg12) sgn-fl))))))

(define (flgamma x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) +inf.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((%fl-neg-zero? x) -inf.0)
      ((flzero? x) +inf.0)
      ((and (flinteger? x) (< vx 0)) +nan.0)
      ((and (flinteger? x) (> vx 0) (<= vx (* 20 *fl-s6*)))
       (let ((n (truncate-quotient vx *fl-s6*)))
         (let loop ((i 2) (acc 1))
           (if (> i (- n 1))
               (%fl-clamp-micros (* acc *fl-s6*) #f)
               (loop (+ i 1) (* acc i))))))
      ((> vx 172000000) +inf.0)
      ((< vx -172000000) (make-flonum-micros 0))
      (else
       (call-with-values (lambda () (flloggamma x))
         (lambda (lg sgn)
           (fl* sgn (flexp lg))))))))

;; Precision erf(x) and erfc(x) in s15 fixed point
(define (%fl-erf-pos-15 ax-micros)
  (let ((x15 (* ax-micros 1000000000)))
    (cond
      ((>= ax-micros 6000000) *fl-s15*)
      ((<= ax-micros 2500000)
       ;; erf(x) = (2/sqrt(pi)) * x * exp(-x^2) * sum_{k>=0} (2*x^2)^k / (2k+1)!!
       (let* ((x2-15 (%fl-s15-mul x15 x15))
              (two-x2-15 (* 2 x2-15))
              (emx2 (%fl-exp-s15 (- 0 x2-15)))
              (series
               (let loop ((k 0) (term *fl-s15*) (sum *fl-s15*))
                 (if (or (>= k 50) (= term 0))
                     sum
                     (let ((nterm (round-quotient (* term two-x2-15)
                                                  (* (+ (* 2 k) 3) *fl-s15*))))
                       (loop (+ k 1) nterm (+ sum nterm))))))
              (pref (%fl-s15-mul (%fl-s15-mul *fl-two-over-sqrt-pi-15* x15) emx2)))
         (%fl-s15-mul pref series)))
      (else
       ;; Continued fraction for erfc(x) via backward recurrence from depth 28:
       ;; erfc(x) = (exp(-x^2)/sqrt(pi)) * 1 / (x + (1/2)/(x + 1/(x + (3/2)/...)))
       ;; Transform u = 1 / x_k step by step bottom-up: cf = x + k/(2*cf)
       (let* ((tail
               (let loop ((k 28) (cf x15))
                 (if (< k 1)
                     cf
                     (let* ((half-k-15 (* k 500000000000000))
                            (next-cf (+ x15 (%fl-s15-div half-k-15 cf))))
                       (loop (- k 1) next-cf)))))
              (x2-15 (%fl-s15-mul x15 x15))
              (emx2 (%fl-exp-s15 (- 0 x2-15)))
              (inv-sqrt-pi 564189583547756)
              (erfc-val (%fl-s15-div (%fl-s15-mul emx2 inv-sqrt-pi) tail)))
         (- *fl-s15* erfc-val))))))

(define (flerf x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) (make-flonum-micros *fl-s6*))
      ((eq? vx 'neg-inf) (make-flonum-micros (- 0 *fl-s6*)))
      ((flzero? x) x)
      (else
       (let* ((neg? (< vx 0))
              (ax (if neg? (- 0 vx) vx))
              (e15 (%fl-erf-pos-15 ax))
              (m (round-quotient e15 1000000000)))
         (make-flonum-micros (if neg? (- 0 m) m)))))))

(define (flerfc x)
  (let ((vx (%fl-check x)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'pos-inf) (make-flonum-micros 0))
      ((eq? vx 'neg-inf) (make-flonum-micros (* 2 *fl-s6*)))
      ((flzero? x) (make-flonum-micros *fl-s6*))
      (else
       (let* ((neg? (< vx 0))
              (ax (if neg? (- 0 vx) vx))
              (erf15 (%fl-erf-pos-15 ax))
              (erfc15 (if neg?
                          (+ *fl-s15* erf15)
                          (- *fl-s15* erf15)))
              (m (round-quotient erfc15 1000000000)))
         (make-flonum-micros m))))))

;; Bessel helpers in s15 fixed point
(define (%fl-bessel-hankel-15 nu x15 is-y?)
  ;; Hankel asymptotic expansion for J_nu(x) / Y_nu(x) at x > 12 (in s15)
  ;; Valid accurately when x >= 8 and x > nu
  (let* ((mu15 (* (* 4 (* nu nu)) *fl-s15*))
         (one15 *fl-s15*)
         (e8x (* 8 x15))
         ;; P(nu,x) = 1 - (mu-1)(mu-9)/(2!(8x)^2) + (mu-1)(mu-9)(mu-25)(mu-49)/(4!(8x)^4) - ...
         ;; Q(nu,x) = (mu-1)/(8x) - (mu-1)(mu-9)(mu-25)/(3!(8x)^3) + ...
         (term-step
          (lambda (k prev)
            (let* ((two-km1 (- (* 2 k) 1))
                   (sq (* (* two-km1 two-km1) *fl-s15*))
                   (num (%fl-s15-mul prev (- mu15 sq))))
              (round-quotient num (* k e8x)))))
         (t1 (%fl-s15-div (- mu15 one15) e8x))
         (t2 (term-step 2 t1))
         (t3 (term-step 3 t2))
         (t4 (term-step 4 t3))
         (t5 (term-step 5 t4))
         (t6 (term-step 6 t5))
         (P (+ (- one15 t2) (- t4 t6)))
         (Q (+ (- t1 t3) t5))
         ;; chi = x - (nu/2 + 1/4)*pi
         (nu-shift (round-quotient (* (+ (* 2 nu) 1) *fl-pi-15*) 4))
         (chi15 (- x15 nu-shift))
         (chi-micros (round-quotient chi15 1000000000))
         (sin-chi (* (%sin-12 chi-micros) 1000))
         (cos-chi (* (%cos-12 chi-micros) 1000))
         (amp (round-quotient (* *fl-two-over-pi-15* *fl-s15*) x15))
         (sqrt-amp (%micro-isqrt (* amp *fl-s15*)))
         (comb (if is-y?
                   (+ (%fl-s15-mul P sin-chi) (%fl-s15-mul Q cos-chi))
                   (- (%fl-s15-mul P cos-chi) (%fl-s15-mul Q sin-chi)))))
    (%fl-s15-mul sqrt-amp comb)))

(define (%fl-bessel-j-series-15 n x15)
  ;; Power series for J_n(x) (n >= 0, 0 < x <= 12) in s15:
  ;; J_n(x) = sum_{k>=0} (-1)^k * t_k where t_0 = (x/2)^n / n!, t_{k+1} = t_k * (x/2)^2 / ((k+1)*(n+k+1))
  (let* ((half-x (quotient x15 2))
         (hx2 (%fl-s15-mul half-x half-x))
         (t0
          (let init ((j 1) (acc *fl-s15*))
            (if (> j n)
                acc
                (init (+ j 1) (round-quotient (* acc half-x) (* j *fl-s15*)))))))
    (let loop ((k 0) (tk t0) (sgn 1) (sum 0))
      (if (or (> k 45) (= tk 0))
          sum
          (let ((next-sum (if (= sgn 1) (+ sum tk) (- sum tk)))
                (kp1 (+ k 1))
                (nkp1 (+ n (+ k 1))))
            (let ((next-tk (round-quotient (* tk hx2) (* (* kp1 nkp1) *fl-s15*))))
              (loop kp1 next-tk (- 0 sgn) next-sum)))))))

(define (%fl-bessel-j-miller-15 n x15)
  ;; Miller downward recurrence for J_n(x), exact and unconditionally stable for all n, x > 0
  ;; Start from M = min(350, max(n + 50, floor(x) + 50))
  (let* ((x-int (quotient x15 *fl-s15*))
         (m0 (+ (if (> n x-int) n x-int) 50))
         (M (if (> m0 350) 350 m0))
         (scale 1000000000000000000)) ; s18 seed for downward normalization
    (let loop ((k M) (j-kp1 0) (j-k 1) (j-n 0) (norm-acc 0))
      (if (= k 0)
          (let* ((total-norm (+ j-k (* 2 norm-acc))))
            (if (= total-norm 0)
                0
                (round-quotient (* j-n *fl-s15*) total-norm)))
          (let* ((next-j-n (if (= k n) j-k j-n))
                 (next-norm (if (= (modulo k 2) 0) (+ norm-acc j-k) norm-acc))
                 ;; j_{k-1} = (2*k / x) * j_k - j_{k+1}
                 (two-k-over-x (round-quotient (* (* 2 k) *fl-s15*) x15))
                 (j-km1 (- (round-quotient (* two-k-over-x j-k) *fl-s15*) j-kp1))
                 ;; Rescale if magnitude grows too large to bound bignum size
                 (abs-km1 (if (< j-km1 0) (- 0 j-km1) j-km1)))
            (if (> abs-km1 scale)
                (loop (- k 1)
                      (quotient j-k 1000000)
                      (quotient j-km1 1000000)
                      (quotient next-j-n 1000000)
                      (quotient next-norm 1000000))
                (loop (- k 1) j-k j-km1 next-j-n next-norm)))))))

(define (%fl-bessel-j-pos n ax-micros)
  ;; Compute J_n(x) for n >= 0 and x >= 0, returning s15
  (cond
    ((= ax-micros 0) (if (= n 0) *fl-s15* 0))
    ((and (> n 200) (< ax-micros (* n 500000))) 0)
    (else
     (let ((x15 (* ax-micros 1000000000)))
       (cond
         ((<= ax-micros 12000000)
          (%fl-bessel-j-series-15 n x15))
         ((>= ax-micros (* (+ (* 3 n) 15) *fl-s6*))
          (%fl-bessel-hankel-15 n x15 #f))
         (else
          (%fl-bessel-j-miller-15 n x15)))))))

(define (flfirst-bessel n x)
  (if (not (and (integer? n) (exact? n)))
      (error "flfirst-bessel: expected exact integer order" n))
  (let ((vx (%fl-check x))
        (en (exact n)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((or (eq? vx 'pos-inf) (eq? vx 'neg-inf)) (make-flonum-micros 0))
      ((flzero? x) (make-flonum-micros (if (= en 0) *fl-s6* 0)))
      (else
       (let* ((ord (if (< en 0) (- 0 en) en))
              (x-neg? (< vx 0))
              (ax (if x-neg? (- 0 vx) vx))
              (j15 (%fl-bessel-j-pos ord ax))
              ;; Parity signs: J_{-n}(x) = (-1)^n J_n(x), J_n(-x) = (-1)^n J_n(x)
              (flip-n? (and (< en 0) (= (modulo ord 2) 1)))
              (flip-x? (and x-neg? (= (modulo ord 2) 1)))
              (neg-res? (if flip-n? (not flip-x?) flip-x?))
              (m (round-quotient j15 1000000000)))
         (make-flonum-micros (if neg-res? (- 0 m) m)))))))

;; Neumann Bessel Y_0(x) & Y_1(x) series for 0 < x <= 12 (in s15)
(define (%fl-bessel-y0-series-15 x15 ax-micros)
  (let* ((j0 (%fl-bessel-j-series-15 0 x15))
         (hx (quotient x15 2))
         (hx2 (%fl-s15-mul hx hx))
         (ln-hx (- (%fl-log-s15-raw ax-micros) *fl-ln2-15*))
         (head (%fl-s15-mul (+ ln-hx *fl-euler-15*) j0))
         (ser
          (let loop ((k 1) (hk15 0) (tk *fl-s15*) (sgn 1) (acc 0))
            (if (or (> k 30) (= tk 0))
                acc
                (let* ((next-hk (+ hk15 (round-quotient *fl-s15* k)))
                       (next-tk (round-quotient (* tk hx2) (* (* k k) *fl-s15*)))
                       (term (%fl-s15-mul next-hk next-tk))
                       (next-acc (if (= sgn 1) (+ acc term) (- acc term))))
                  (loop (+ k 1) next-hk next-tk (- 0 sgn) next-acc))))))
    (%fl-s15-mul *fl-two-over-pi-15* (+ head ser))))

(define (%fl-bessel-y1-series-15 x15 ax-micros)
  (let* ((j1 (%fl-bessel-j-series-15 1 x15))
         (hx (quotient x15 2))
         (hx2 (%fl-s15-mul hx hx))
         (ln-hx (- (%fl-log-s15-raw ax-micros) *fl-ln2-15*))
         (head (%fl-s15-mul (+ ln-hx *fl-euler-15*) j1))
         (inv-x (%fl-s15-div *fl-s15* x15))
         ;; sum_{k=0..30} (-1)^k * (H_k + H_{k+1}) * (x/2)^(2k+1) / (k! * (k+1)!)
         (ser
          (let loop ((k 0) (hk15 0) (hkp1 *fl-s15*) (tk hx) (sgn 1) (acc 0))
            (if (or (> k 30) (= tk 0))
                acc
                (let* ((term (%fl-s15-mul (+ hk15 hkp1) tk))
                       (next-acc (if (= sgn 1) (+ acc term) (- acc term)))
                       (kp1 (+ k 1))
                       (next-hkp1 (+ hkp1 (round-quotient *fl-s15* (+ kp1 1))))
                       (next-tk (round-quotient (* tk hx2) (* (* kp1 (+ kp1 1)) *fl-s15*))))
                  (loop kp1 hkp1 next-hkp1 next-tk (- 0 sgn) next-acc))))))
    (%fl-s15-mul *fl-two-over-pi-15* (- (- head inv-x) (quotient ser 2)))))

(define (%fl-bessel-y-pos ord x-micros)
  ;; Computes Y_ord(x) for ord >= 0 and x > 0 in micros (or 'neg-inf)
  (let* ((x15 (* x-micros 1000000000))
         (use-hankel? (> x-micros 12000000))
         (y0 (if use-hankel?
                 (%fl-bessel-hankel-15 0 x15 #t)
                 (%fl-bessel-y0-series-15 x15 x-micros))))
    (if (= ord 0)
        y0
        (let ((y1 (if use-hankel?
                      (%fl-bessel-hankel-15 1 x15 #t)
                      (%fl-bessel-y1-series-15 x15 x-micros))))
          (if (= ord 1)
              y1
              (if (> ord 200)
                  'neg-inf
                  (let loop ((k 1) (ym1 y0) (yk y1))
                    (if (>= k ord)
                        yk
                        (let* ((two-k-over-x (round-quotient (* (* 2 k) (* *fl-s15* *fl-s15*)) x15))
                               (ykp1 (- (%fl-s15-mul two-k-over-x yk) ym1))
                               (lim (* *fl-greatest-micros* 1000000000)))
                          (if (bignum? ykp1)
                              (cond
                                ((bignum<? ykp1 (bignum-negate lim)) 'neg-inf)
                                ((bignum>? ykp1 lim) 'pos-inf)
                                (else (loop (+ k 1) yk ykp1)))
                              (loop (+ k 1) yk ykp1)))))))))))

(define (flsecond-bessel n x)
  (if (not (and (integer? n) (exact? n)))
      (error "flsecond-bessel: expected exact integer order" n))
  (let ((vx (%fl-check x))
        (en (exact n)))
    (cond
      ((eq? vx 'nan) +nan.0)
      ((eq? vx 'neg-inf) +nan.0)
      ((eq? vx 'pos-inf) (make-flonum-micros 0))
      ((flzero? x) -inf.0)
      ((< vx 0) +nan.0)
      (else
       (let* ((ord (if (< en 0) (- 0 en) en))
              (y15 (%fl-bessel-y-pos ord vx))
              (flip-n? (and (< en 0) (= (modulo ord 2) 1))))
         (cond
           ((eq? y15 'neg-inf) (if flip-n? +inf.0 -inf.0))
           ((eq? y15 'pos-inf) (if flip-n? -inf.0 +inf.0))
           (else
            (let ((m (round-quotient y15 1000000000)))
              (%fl-clamp-micros (if flip-n? (- 0 m) m) #f)))))))))
