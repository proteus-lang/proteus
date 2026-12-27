;;; =======================================================================
;;; Proteus Standard Library: SRFI 160 / (scheme vector @)
;;; Homogeneous Numeric Vectors (u8, s8, u16, s16, u32, s32, u64, s64,
;;;                              f32, f64, c64, c128)
;;; Traceability: docs/ref_r7rs_compliance.md
;;;
;;; Notes:
;;;   - §6.9 Bytevectors & Homogeneous Numeric Vectors:
;;;     u8vector is identical to R7RS bytevector. All other 11 types are
;;;     disjoint define-record-type wrappers around packed native-endian
;;;     (little-endian) bytevectors.
;;;   - Strictly conforms to lint_sexpr self-hosting subset rules (binary
;;;     + / * / -, no first-class car / cdr, tail-recursive loops).
;;;   - Descriptor-driven generic factories keep code compact across all
;;;     12 types x 57 exported procedures = 684 identifiers.
;;; =======================================================================

;; §6.9 Security Bounds (CWE-190 / CWE-400)
(define *hv-max-bytes* 67108864)
(define *hv-max-length* 16777216)

;; -----------------------------------------------------------------------
;; §6.9 Exact Integer Bounds & Element Predicates (@?)
;; -----------------------------------------------------------------------

(define *hv-u64-max*
  (bignum-sub (bignum-shift-left (bignum-one) 64) (bignum-one)))

(define *hv-s64-max*
  (bignum-sub (bignum-shift-left (bignum-one) 63) (bignum-one)))

(define *hv-s64-min*
  (bignum-negate (bignum-shift-left (bignum-one) 63)))

(define *hv-u32-max*
  (bignum-sub (bignum-shift-left (bignum-one) 32) (bignum-one)))

(define *hv-s32-max* 2147483647)
(define *hv-s32-min* -2147483648)

(define (%hv-int-in-range-bn? x lo-bn hi-bn)
  (if (%exact-integer? x)
      (let ((bx (%ensure-bignum x)))
        (and (bignum>=? bx lo-bn) (bignum<=? bx hi-bn)))
      #f))

(define (u8? x)
  (and (fixnum? x) (>= x 0) (<= x 255)))

(define (s8? x)
  (and (fixnum? x) (>= x -128) (<= x 127)))

(define (u16? x)
  (and (fixnum? x) (>= x 0) (<= x 65535)))

(define (s16? x)
  (and (fixnum? x) (>= x -32768) (<= x 32767)))

(define (u32? x)
  (%hv-int-in-range-bn? x (bignum-zero) *hv-u32-max*))

(define (s32? x)
  (and (fixnum? x) (>= x *hv-s32-min*) (<= x *hv-s32-max*)))

(define (u64? x)
  (%hv-int-in-range-bn? x (bignum-zero) *hv-u64-max*))

(define (s64? x)
  (%hv-int-in-range-bn? x *hv-s64-min* *hv-s64-max*))

(define (f32? x)
  (and (real? x) (inexact? x)))

(define (f64? x)
  (and (real? x) (inexact? x)))

(define (c64? x)
  (and (complex? x) (inexact? x)))

(define (c128? x)
  (and (complex? x) (inexact? x)))

;; -----------------------------------------------------------------------
;; §6.9 Element Normalization, Equality, Ordering & Hashing Helpers
;; -----------------------------------------------------------------------

(define (%hv-fl-val x)
  (cond
    ((flonum? x) (%to-flonum-val x))
    ((compnum? x)
     (%hv-fl-val (vector-ref x 1)))
    ((or (fixnum? x) (bignum? x))
     (bignum-demote (bignum-mul (%ensure-bignum x) (fixnum->bignum 1000000))))
    ((ratnum? x)
     (round-quotient (* (vector-ref x 1) 1000000) (vector-ref x 2)))
    (else 0)))

(define (%hv-real-eq? a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (= a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum=? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (flonum? a) (flonum? b))
     (flo= a b))
    (else
     (let ((va (%hv-fl-val a))
           (vb (%hv-fl-val b)))
       (cond
         ((or (eq? va 'nan) (eq? vb 'nan)) #f)
         ((or (symbol? va) (symbol? vb)) (eq? va vb))
         ((and (fixnum? va) (fixnum? vb)) (= va vb))
         (else (bignum=? (%ensure-bignum va) (%ensure-bignum vb))))))))

(define (%hv-real-lt? a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (< a b))
    ((and (%exact-integer? a) (%exact-integer? b))
     (bignum<? (%ensure-bignum a) (%ensure-bignum b)))
    ((or (flonum? a) (flonum? b))
     (flo< a b))
    (else
     (let ((va (%hv-fl-val a))
           (vb (%hv-fl-val b)))
       (cond
         ((or (eq? va 'nan) (eq? vb 'nan)) #f)
         ((and (symbol? va) (eq? va vb)) #f)
         ((eq? va 'neg-inf) #t)
         ((eq? vb 'pos-inf) #t)
         ((or (eq? va 'pos-inf) (eq? vb 'neg-inf)) #f)
         ((and (fixnum? va) (fixnum? vb)) (< va vb))
         (else (bignum<? (%ensure-bignum va) (%ensure-bignum vb))))))))

(define (%hv-comp-eq? a b)
  (and (%hv-real-eq? (real-part a) (real-part b))
       (%hv-real-eq? (imag-part a) (imag-part b))))

(define (%hv-comp-lt? a b)
  (let ((ra (real-part a))
        (rb (real-part b)))
    (cond
      ((%hv-real-lt? ra rb) #t)
      ((%hv-real-lt? rb ra) #f)
      ((%hv-real-eq? ra rb)
       (%hv-real-lt? (imag-part a) (imag-part b)))
      (else #f))))

(define (%hv-int-hash x)
  (let ((h (if (fixnum? x)
               (modulo x %ht-hash-modulus)
               (bignum->fixnum (bignum-modulo (bignum-abs x) (fixnum->bignum %ht-hash-modulus))))))
    (modulo (+ (* (if (< h 0) (+ h %ht-hash-modulus) h) 265443) 13) %ht-hash-modulus)))

(define (%hv-fl-hash x)
  (if (flonum? x)
      (let ((bv (flonum->f64-bv x)))
        (cond
          ((%f64-bv-zero? bv) 0)
          ((%f64-bv-pos-inf? bv) 7919)
          ((%f64-bv-neg-inf? bv) 7927)
          ((%f64-bv-nan? bv) 7933)
          (else
           (let loop ((i 0) (h 17))
             (if (>= i 8)
                 h
                 (loop (+ i 1)
                       (modulo (+ (* h 31) (bytevector-u8-ref bv i)) %ht-hash-modulus)))))))
      (let ((v (%hv-fl-val x)))
        (cond
          ((eq? v 'neg-zero) 0)
          ((eq? v 'pos-inf) 7919)
          ((eq? v 'neg-inf) 7927)
          ((eq? v 'nan) 7933)
          (else (%hv-int-hash v))))))

(define (%hv-comp-hash z)
  (let ((hr (%hv-fl-hash (real-part z)))
        (hi (%hv-fl-hash (imag-part z))))
    (modulo (+ (* (modulo hr 450000) 37) hi) %ht-hash-modulus)))

(define (%hv-int-eq? a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (= a b))
    (else (bignum=? (%ensure-bignum a) (%ensure-bignum b)))))

(define (%hv-int-lt? a b)
  (cond
    ((and (fixnum? a) (fixnum? b)) (< a b))
    (else (bignum<? (%ensure-bignum a) (%ensure-bignum b)))))

;; -----------------------------------------------------------------------
;; §6.9 Native Little-Endian Fixed-Width Integer Codecs
;; -----------------------------------------------------------------------

(define (%hv-get-u8 bv off)
  (bytevector-u8-ref bv off))

(define (%hv-set-u8! bv off v)
  (bytevector-u8-set! bv off v))

(define (%hv-get-s8 bv off)
  (let ((u (bytevector-u8-ref bv off)))
    (if (< u 128) u (- u 256))))

(define (%hv-set-s8! bv off v)
  (bytevector-u8-set! bv off (if (< v 0) (+ v 256) v)))

(define (%hv-get-u16 bv off)
  (+ (bytevector-u8-ref bv off)
     (* (bytevector-u8-ref bv (+ off 1)) 256)))

(define (%hv-set-u16! bv off v)
  (bytevector-u8-set! bv off (modulo v 256))
  (bytevector-u8-set! bv (+ off 1) (modulo (quotient v 256) 256)))

(define (%hv-get-s16 bv off)
  (let ((u (%hv-get-u16 bv off)))
    (if (< u 32768) u (- u 65536))))

(define (%hv-set-s16! bv off v)
  (%hv-set-u16! bv off (if (< v 0) (+ v 65536) v)))

(define (%hv-get-u32 bv off)
  (let* ((b0 (bytevector-u8-ref bv off))
         (b1 (bytevector-u8-ref bv (+ off 1)))
         (b2 (bytevector-u8-ref bv (+ off 2)))
         (b3 (bytevector-u8-ref bv (+ off 3)))
         (lo (+ b0 (* b1 256)))
         (hi (+ b2 (* b3 256))))
    (+ lo (* hi 65536))))

(define (%hv-set-u32! bv off v)
  (let ((u (if (bignum? v) (bignum->fixnum (bignum-u64-mask v)) v)))
    (let loop ((k 0) (cur u))
      (if (< k 4)
          (begin
            (bytevector-u8-set! bv (+ off k) (modulo cur 256))
            (loop (+ k 1) (quotient cur 256)))))))

(define (%hv-get-s32 bv off)
  (let ((u (%hv-get-u32 bv off)))
    (if (< u 2147483648) u (- u 4294967296))))

(define (%hv-set-s32! bv off v)
  (%hv-set-u32! bv off (if (< v 0) (+ v 4294967296) v)))

(define *hv-256-bn* (fixnum->bignum 256))
(define *hv-2p64-bn* (bignum-shift-left (bignum-one) 64))
(define *hv-2p63-bn* (bignum-shift-left (bignum-one) 63))

(define (%hv-get-u64 bv off)
  (let loop ((k 7) (acc (bignum-zero)))
    (if (< k 0)
        (bignum-demote acc)
        (let ((b (fixnum->bignum (bytevector-u8-ref bv (+ off k)))))
          (loop (- k 1)
                (bignum-add (bignum-shift-left acc 8) b))))))

(define (%hv-set-u64! bv off v)
  (let loop ((k 0) (cur (%ensure-bignum v)))
    (if (< k 8)
        (call-with-values (lambda () (bignum-div-rem cur *hv-256-bn*))
          (lambda (q r)
            (bytevector-u8-set! bv (+ off k) (bignum->fixnum r))
            (loop (+ k 1) q))))))

(define (%hv-get-s64 bv off)
  (let ((u (%ensure-bignum (%hv-get-u64 bv off))))
    (if (bignum<? u *hv-2p63-bn*)
        (bignum-demote u)
        (bignum-demote (bignum-sub u *hv-2p64-bn*)))))

(define (%hv-set-s64! bv off v)
  (let ((bv-val (%ensure-bignum v)))
    (%hv-set-u64! bv off
                  (if (bignum-negative? bv-val)
                      (bignum-add bv-val *hv-2p64-bn*)
                      bv-val))))

;; -----------------------------------------------------------------------
;; §6.9 IEEE 754 Binary32 (f32) & Binary64 (f64) Direct Micros Codecs
;; -----------------------------------------------------------------------

(define *hv-micros-bn* (fixnum->bignum 1000000))

(define (%hv-round-div-even num den)
  (call-with-values (lambda () (bignum-div-rem (bignum-shift-left num 1) den))
    (lambda (q r)
      (let* ((s (bignum-shift-right q 1))
             (rbit (bignum->fixnum (bignum-bitwise-and q (bignum-one))))
             (sticky (if (bignum-zero? r) 0 1)))
        (if (and (= rbit 1)
                 (or (= sticky 1)
                     (= (bignum->fixnum (bignum-bitwise-and s (bignum-one))) 1)))
            (bignum-add s (bignum-one))
            s)))))

(define (%hv-pack-ieee sign biased-exp frac frac-bits)
  (let* ((s-part (if (= sign 1)
                     (bignum-shift-left (bignum-one) (+ frac-bits (if (= frac-bits 23) 8 11)))
                     (bignum-zero)))
         (e-part (bignum-shift-left (fixnum->bignum biased-exp) frac-bits))
         (f-mask (bignum-sub (bignum-shift-left (bignum-one) frac-bits) (bignum-one)))
         (f-part (bignum-bitwise-and frac f-mask)))
    (bignum-bitwise-ior s-part (bignum-bitwise-ior e-part f-part))))

(define (%hv-flonum->ieee-bits fl bias frac-bits exp-max)
  (let ((v (vector-ref fl 1)))
    (cond
      ((eq? v 'neg-zero) (%hv-pack-ieee 1 0 (bignum-zero) frac-bits))
      ((eq? v 'pos-inf)  (%hv-pack-ieee 0 exp-max (bignum-zero) frac-bits))
      ((eq? v 'neg-inf)  (%hv-pack-ieee 1 exp-max (bignum-zero) frac-bits))
      ((eq? v 'nan)
       (%hv-pack-ieee 0 exp-max (bignum-shift-left (bignum-one) (- frac-bits 1)) frac-bits))
      (else
       (let ((bn (%ensure-bignum v)))
         (if (bignum-zero? bn)
             (bignum-zero)
             (let* ((is-neg (bignum-negative? bn))
                    (sign (if is-neg 1 0))
                    (num (bignum-abs bn))
                    (den *hv-micros-bn*)
                    ;; Estimate p such that 2^p <= num/den < 2^(p+1); 10^6 ~ 2^19.93
                    (p-est (- (%bignum-bit-length num) 20))
                    (p (let adj-down ((cur p-est))
                         (let ((ds (if (>= cur 0) (bignum-shift-left den cur) den))
                               (ns (if (>= cur 0) num (bignum-shift-left num (- 0 cur)))))
                           (if (bignum>? ds ns)
                               (adj-down (- cur 1))
                               (let adj-up ((cand cur))
                                 (let* ((nx (+ cand 1))
                                        (dn (if (>= nx 0) (bignum-shift-left den nx) den))
                                        (nn (if (>= nx 0) num (bignum-shift-left num (- 0 nx)))))
                                   (if (bignum<=? dn nn)
                                       (adj-up nx)
                                       cand)))))))
                    (p-max (- (- exp-max bias) 1))
                    (p-min (- 1 bias))
                    (p-sub-min (- (- p-min frac-bits) 1)))
               (cond
                 ((> p p-max)
                  (%hv-pack-ieee sign exp-max (bignum-zero) frac-bits))
                 ((< p p-sub-min)
                  (%hv-pack-ieee sign 0 (bignum-zero) frac-bits))
                 ((>= p p-min)
                  (let* ((bexp (+ p bias))
                         (shift (- frac-bits p))
                         (snum (if (>= shift 0) (bignum-shift-left num shift) num))
                         (sden (if (< shift 0) (bignum-shift-left den (- 0 shift)) den))
                         (rs (%hv-round-div-even snum sden))
                         (carry-lim (bignum-shift-left (bignum-one) (+ frac-bits 1)))
                         (fs (if (bignum>=? rs carry-lim) (bignum-shift-right rs 1) rs))
                         (fe (if (bignum>=? rs carry-lim) (+ bexp 1) bexp)))
                    (if (>= fe exp-max)
                        (%hv-pack-ieee sign exp-max (bignum-zero) frac-bits)
                        (%hv-pack-ieee sign fe fs frac-bits))))
                 (else
                  (let* ((shift (+ (- bias 1) frac-bits))
                         (snum (bignum-shift-left num shift))
                         (rs (%hv-round-div-even snum den))
                         (norm-lim (bignum-shift-left (bignum-one) frac-bits)))
                    (if (bignum>=? rs norm-lim)
                        (%hv-pack-ieee sign 1 rs frac-bits)
                        (%hv-pack-ieee sign 0 rs frac-bits))))))))))))

(define (%hv-ieee-bits->flonum bits-bn bias frac-bits exp-max)
  (let* ((exp-bits (if (= frac-bits 23) 8 11))
         (sign-shift (+ frac-bits exp-bits))
         (sign (if (bignum-zero? (bignum-shift-right bits-bn sign-shift)) 0 1))
         (exp-mask (fixnum->bignum exp-max))
         (bexp (bignum->fixnum (bignum-bitwise-and (bignum-shift-right bits-bn frac-bits) exp-mask)))
         (fmask (bignum-sub (bignum-shift-left (bignum-one) frac-bits) (bignum-one)))
         (frac (bignum-bitwise-and bits-bn fmask)))
    (cond
      ((= bexp exp-max)
       (if (bignum-zero? frac)
           (make-flonum-micros (if (= sign 1) 'neg-inf 'pos-inf))
           (make-flonum-micros 'nan)))
      ((and (= bexp 0) (bignum-zero? frac))
       (make-flonum-micros (if (= sign 1) 'neg-zero 0)))
      (else
       (let* ((is-norm (> bexp 0))
              (m (if is-norm
                     (bignum-bitwise-ior (bignum-shift-left (bignum-one) frac-bits) frac)
                     frac))
              (e (if is-norm
                     (- (- bexp bias) frac-bits)
                     (- (- 1 bias) frac-bits)))
              (num0 (bignum-mul m *hv-micros-bn*)))
         (cond
           ((>= e 0)
            (let* ((mag (bignum-shift-left num0 e))
                   (signed (if (= sign 1) (bignum-negate mag) mag)))
              (make-flonum-micros (bignum-demote signed))))
           ((> (- 0 e) (+ (%bignum-bit-length num0) 2))
            (make-flonum-micros (if (= sign 1) 'neg-zero 0)))
           (else
            (let* ((den (bignum-shift-left (bignum-one) (- 0 e)))
                   (mag (%hv-round-div-even num0 den)))
              (if (bignum-zero? mag)
                  (make-flonum-micros (if (= sign 1) 'neg-zero 0))
                  (let ((signed (if (= sign 1) (bignum-negate mag) mag)))
                    (make-flonum-micros (bignum-demote signed))))))))))))

(define (%hv-get-f32 bv off)
  (f32-bv-ref-flonum bv off))

(define (%hv-set-f32! bv off v)
  (f32-bv-set-flonum! bv off v))

(define (%hv-get-f64 bv off)
  (f64-bv-ref-flonum bv off))

(define (%hv-set-f64! bv off v)
  (f64-bv-set-flonum! bv off v))

(define (%hv-get-c64 bv off)
  (let ((re (%hv-get-f32 bv off))
        (im (%hv-get-f32 bv (+ off 4))))
    (make-rectangular re im)))

(define (%hv-set-c64! bv off z)
  (%hv-set-f32! bv off (inexact (real-part z)))
  (%hv-set-f32! bv (+ off 4) (inexact (imag-part z))))

(define (%hv-get-c128 bv off)
  (let ((re (%hv-get-f64 bv off))
        (im (%hv-get-f64 bv (+ off 8))))
    (make-rectangular re im)))

(define (%hv-set-c128! bv off z)
  (%hv-set-f64! bv off (inexact (real-part z)))
  (%hv-set-f64! bv (+ off 8) (inexact (imag-part z))))

;; -----------------------------------------------------------------------
;; §6.9 Disjoint Record Types (11 types; u8vector == R7RS bytevector)
;; -----------------------------------------------------------------------

(define-record-type <s8vector>   (%make-raw-s8v bv)   s8vector?   (bv %s8v-bv))
(define-record-type <u16vector>  (%make-raw-u16v bv)  u16vector?  (bv %u16v-bv))
(define-record-type <s16vector>  (%make-raw-s16v bv)  s16vector?  (bv %s16v-bv))
(define-record-type <u32vector>  (%make-raw-u32v bv)  u32vector?  (bv %u32v-bv))
(define-record-type <s32vector>  (%make-raw-s32v bv)  s32vector?  (bv %s32v-bv))
(define-record-type <u64vector>  (%make-raw-u64v bv)  u64vector?  (bv %u64v-bv))
(define-record-type <s64vector>  (%make-raw-s64v bv)  s64vector?  (bv %s64v-bv))
(define-record-type <f32vector>  (%make-raw-f32v bv)  f32vector?  (bv %f32v-bv))
(define-record-type <f64vector>  (%make-raw-f64v bv)  f64vector?  (bv %f64v-bv))
(define-record-type <c64vector>  (%make-raw-c64v bv)  c64vector?  (bv %c64v-bv))
(define-record-type <c128vector> (%make-raw-c128v bv) c128vector? (bv %c128v-bv))

(define (u8vector? x) (bytevector? x))

;; -----------------------------------------------------------------------
;; §6.9 Descriptor Layout (13 slots):
;;   0: name-str     ("u8", "s8", ...)
;;   1: elem-pred    (u8?, s8?, ...)
;;   2: vec-pred     (u8vector?, s8vector?, ...)
;;   3: make-raw     (lambda (bv) ...)
;;   4: raw-bv       (lambda (v) ...)
;;   5: elem-size    (1, 2, 4, 8, 16)
;;   6: get-elem     (lambda (bv off) ...)
;;   7: set-elem!    (lambda (bv off val) ...)
;;   8: default-zero (0, 0.0, 0.0+0.0i)
;;   9: write-prefix ("#u8(", ...)
;;  10: elem-eq?
;;  11: elem-lt?
;;  12: elem-hash
;; -----------------------------------------------------------------------

(define %hv-zero-f (make-flonum-micros 0))
(define %hv-zero-c (vector 'proteus-complex-tag %hv-zero-f %hv-zero-f))

(define %hv-desc-u8
  (vector "u8" u8? u8vector? (lambda (bv) bv) (lambda (v) v)
          1 %hv-get-u8 %hv-set-u8! 0 "#u8(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-s8
  (vector "s8" s8? s8vector? %make-raw-s8v %s8v-bv
          1 %hv-get-s8 %hv-set-s8! 0 "#s8(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-u16
  (vector "u16" u16? u16vector? %make-raw-u16v %u16v-bv
          2 %hv-get-u16 %hv-set-u16! 0 "#u16(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-s16
  (vector "s16" s16? s16vector? %make-raw-s16v %s16v-bv
          2 %hv-get-s16 %hv-set-s16! 0 "#s16(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-u32
  (vector "u32" u32? u32vector? %make-raw-u32v %u32v-bv
          4 %hv-get-u32 %hv-set-u32! 0 "#u32(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-s32
  (vector "s32" s32? s32vector? %make-raw-s32v %s32v-bv
          4 %hv-get-s32 %hv-set-s32! 0 "#s32(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-u64
  (vector "u64" u64? u64vector? %make-raw-u64v %u64v-bv
          8 %hv-get-u64 %hv-set-u64! 0 "#u64(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-s64
  (vector "s64" s64? s64vector? %make-raw-s64v %s64v-bv
          8 %hv-get-s64 %hv-set-s64! 0 "#s64(" %hv-int-eq? %hv-int-lt? %hv-int-hash))

(define %hv-desc-f32
  (vector "f32" f32? f32vector? %make-raw-f32v %f32v-bv
          4 %hv-get-f32 %hv-set-f32! %hv-zero-f "#f32(" %hv-real-eq? %hv-real-lt? %hv-fl-hash))

(define %hv-desc-f64
  (vector "f64" f64? f64vector? %make-raw-f64v %f64v-bv
          8 %hv-get-f64 %hv-set-f64! %hv-zero-f "#f64(" %hv-real-eq? %hv-real-lt? %hv-fl-hash))

(define %hv-desc-c64
  (vector "c64" c64? c64vector? %make-raw-c64v %c64v-bv
          8 %hv-get-c64 %hv-set-c64! %hv-zero-c "#c64(" %hv-comp-eq? %hv-comp-lt? %hv-comp-hash))

(define %hv-desc-c128
  (vector "c128" c128? c128vector? %make-raw-c128v %c128v-bv
          16 %hv-get-c128 %hv-set-c128! %hv-zero-c "#c128(" %hv-comp-eq? %hv-comp-lt? %hv-comp-hash))

;; -----------------------------------------------------------------------
;; §6.9 Core Descriptor Accessors & Bounds Checks (CWE-20 / 190 / 400)
;; -----------------------------------------------------------------------

(define (%hv-check-alloc-len! desc len who)
  (if (or (not (exact-integer? len)) (< len 0))
      (error (string-append who ": expected non-negative exact integer length") len))
  (let ((es (vector-ref desc 5)))
    (if (or (> len *hv-max-length*)
            (> len (quotient *hv-max-bytes* es)))
        (error (string-append who ": vector length exceeds safety limit") len))))

(define (%hv-alloc desc len)
  (%hv-check-alloc-len! desc len (string-append "make-" (vector-ref desc 0) "vector"))
  (let* ((es (vector-ref desc 5))
         (bv (%make-bytevector (* len es))))
    ((vector-ref desc 3) bv)))

(define (%hv-check-vec! desc v who)
  (if (not ((vector-ref desc 2) v))
      (error (string-append who ": expected " (vector-ref desc 0) "vector") v)))

(define (%hv-check-elem! desc x who)
  (if (not ((vector-ref desc 1) x))
      (error (string-append who ": invalid " (vector-ref desc 0) " element") x)))

(define (%hv-raw-len desc v)
  (quotient (bytevector-length ((vector-ref desc 4) v)) (vector-ref desc 5)))

(define (%hv-check-index! desc v i who)
  (%hv-check-vec! desc v who)
  (let ((len (%hv-raw-len desc v)))
    (if (or (not (exact-integer? i)) (< i 0) (>= i len))
        (error (string-append who ": index out of range") i))))

(define (%hv-check-range! desc v start end who)
  (%hv-check-vec! desc v who)
  (let ((len (%hv-raw-len desc v)))
    (if (or (not (exact-integer? start)) (not (exact-integer? end))
            (< start 0) (< end start) (> end len))
        (error (string-append who ": invalid start/end range") (list start end len)))))

(define (%hv-get desc v i)
  (let ((bv ((vector-ref desc 4) v))
        (es (vector-ref desc 5)))
    ((vector-ref desc 6) bv (* i es))))

(define (%hv-set-raw! desc v i x)
  (let ((bv ((vector-ref desc 4) v))
        (es (vector-ref desc 5)))
    ((vector-ref desc 7) bv (* i es) x)))

(define (%hv-parse-range desc v opt who)
  (let ((len (%hv-raw-len desc v)))
    (cond
      ((null? opt) (values 0 len))
      ((null? (cdr opt))
       (let ((s (car opt)))
         (%hv-check-range! desc v s len who)
         (values s len)))
      ((null? (cddr opt))
       (let ((s (car opt))
             (e (cadr opt)))
         (%hv-check-range! desc v s e who)
         (values s e)))
      (else (error (string-append who ": too many arguments") opt)))))

(define (%hv-min-len desc vecs who)
  (let loop ((vs vecs) (ml #f))
    (if (null? vs)
        ml
        (let ((v (car vs)))
          (%hv-check-vec! desc v who)
          (let ((l (%hv-raw-len desc v)))
            (loop (cdr vs) (if (or (not ml) (< l ml)) l ml)))))))

(define (%hv-fill-all! desc out len fill)
  (%hv-check-elem! desc fill (string-append "make-" (vector-ref desc 0) "vector"))
  (let loop ((i 0))
    (if (< i len)
        (begin
          (%hv-set-raw! desc out i fill)
          (loop (+ i 1)))
        out)))

;; -----------------------------------------------------------------------
;; §6.9 Base Operations (9 per type x 12 types = 108 procedures)
;; -----------------------------------------------------------------------

(define (%hv-make desc)
  (let ((who (string-append "make-" (vector-ref desc 0) "vector")))
    (lambda (len . opt)
      (let ((out (%hv-alloc desc len)))
        (if (null? opt)
            out
            (if (null? (cdr opt))
                (%hv-fill-all! desc out len (car opt))
                (error (string-append who ": too many arguments") opt)))))))

(define (%hv-ctor desc)
  (let ((who (string-append (vector-ref desc 0) "vector")))
    (lambda elems
      (let* ((len (length elems))
             (out (%hv-alloc desc len)))
        (let loop ((xs elems) (i 0))
          (if (null? xs)
              out
              (let ((x (car xs)))
                (%hv-check-elem! desc x who)
                (%hv-set-raw! desc out i x)
                (loop (cdr xs) (+ i 1)))))))))

(define (%hv-length desc)
  (let ((who (string-append (vector-ref desc 0) "vector-length")))
    (lambda (v)
      (%hv-check-vec! desc v who)
      (%hv-raw-len desc v))))

(define (%hv-ref desc)
  (let ((who (string-append (vector-ref desc 0) "vector-ref")))
    (lambda (v i)
      (%hv-check-index! desc v i who)
      (%hv-get desc v i))))

(define (%hv-set! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-set!")))
    (lambda (v i x)
      (%hv-check-index! desc v i who)
      (%hv-check-elem! desc x who)
      (%hv-set-raw! desc v i x))))

(define (%hv-to-list desc)
  (let ((who (string-append (vector-ref desc 0) "vector->list")))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let loop ((i (- end 1)) (acc '()))
            (if (< i start)
                acc
                (loop (- i 1) (cons (%hv-get desc v i) acc)))))))))

(define (%hv-from-list desc)
  (let ((who (string-append "list->" (vector-ref desc 0) "vector")))
    (lambda (lst)
      (if (not (list? lst))
          (error (string-append who ": expected proper list") lst))
      (let* ((len (length lst))
             (out (%hv-alloc desc len)))
        (let loop ((xs lst) (i 0))
          (if (null? xs)
              out
              (let ((x (car xs)))
                (%hv-check-elem! desc x who)
                (%hv-set-raw! desc out i x)
                (loop (cdr xs) (+ i 1)))))))))

;; Base exports for all 12 types (108 symbols)
(define make-u8vector    (%hv-make %hv-desc-u8))
(define u8vector         (%hv-ctor %hv-desc-u8))
(define u8vector-length  (%hv-length %hv-desc-u8))
(define u8vector-ref     (%hv-ref %hv-desc-u8))
(define u8vector-set!    (%hv-set! %hv-desc-u8))
(define u8vector->list   (%hv-to-list %hv-desc-u8))
(define list->u8vector   (%hv-from-list %hv-desc-u8))

(define make-s8vector    (%hv-make %hv-desc-s8))
(define s8vector         (%hv-ctor %hv-desc-s8))
(define s8vector-length  (%hv-length %hv-desc-s8))
(define s8vector-ref     (%hv-ref %hv-desc-s8))
(define s8vector-set!    (%hv-set! %hv-desc-s8))
(define s8vector->list   (%hv-to-list %hv-desc-s8))
(define list->s8vector   (%hv-from-list %hv-desc-s8))

(define make-u16vector   (%hv-make %hv-desc-u16))
(define u16vector        (%hv-ctor %hv-desc-u16))
(define u16vector-length (%hv-length %hv-desc-u16))
(define u16vector-ref    (%hv-ref %hv-desc-u16))
(define u16vector-set!   (%hv-set! %hv-desc-u16))
(define u16vector->list  (%hv-to-list %hv-desc-u16))
(define list->u16vector  (%hv-from-list %hv-desc-u16))

(define make-s16vector   (%hv-make %hv-desc-s16))
(define s16vector        (%hv-ctor %hv-desc-s16))
(define s16vector-length (%hv-length %hv-desc-s16))
(define s16vector-ref    (%hv-ref %hv-desc-s16))
(define s16vector-set!   (%hv-set! %hv-desc-s16))
(define s16vector->list  (%hv-to-list %hv-desc-s16))
(define list->s16vector  (%hv-from-list %hv-desc-s16))

(define make-u32vector   (%hv-make %hv-desc-u32))
(define u32vector        (%hv-ctor %hv-desc-u32))
(define u32vector-length (%hv-length %hv-desc-u32))
(define u32vector-ref    (%hv-ref %hv-desc-u32))
(define u32vector-set!   (%hv-set! %hv-desc-u32))
(define u32vector->list  (%hv-to-list %hv-desc-u32))
(define list->u32vector  (%hv-from-list %hv-desc-u32))

(define make-s32vector   (%hv-make %hv-desc-s32))
(define s32vector        (%hv-ctor %hv-desc-s32))
(define s32vector-length (%hv-length %hv-desc-s32))
(define s32vector-ref    (%hv-ref %hv-desc-s32))
(define s32vector-set!   (%hv-set! %hv-desc-s32))
(define s32vector->list  (%hv-to-list %hv-desc-s32))
(define list->s32vector  (%hv-from-list %hv-desc-s32))

(define make-u64vector   (%hv-make %hv-desc-u64))
(define u64vector        (%hv-ctor %hv-desc-u64))
(define u64vector-length (%hv-length %hv-desc-u64))
(define u64vector-ref    (%hv-ref %hv-desc-u64))
(define u64vector-set!   (%hv-set! %hv-desc-u64))
(define u64vector->list  (%hv-to-list %hv-desc-u64))
(define list->u64vector  (%hv-from-list %hv-desc-u64))

(define make-s64vector   (%hv-make %hv-desc-s64))
(define s64vector        (%hv-ctor %hv-desc-s64))
(define s64vector-length (%hv-length %hv-desc-s64))
(define s64vector-ref    (%hv-ref %hv-desc-s64))
(define s64vector-set!   (%hv-set! %hv-desc-s64))
(define s64vector->list  (%hv-to-list %hv-desc-s64))
(define list->s64vector  (%hv-from-list %hv-desc-s64))

(define make-f32vector   (%hv-make %hv-desc-f32))
(define f32vector        (%hv-ctor %hv-desc-f32))
(define f32vector-length (%hv-length %hv-desc-f32))
(define f32vector-ref    (%hv-ref %hv-desc-f32))
(define f32vector-set!   (%hv-set! %hv-desc-f32))
(define f32vector->list  (%hv-to-list %hv-desc-f32))
(define list->f32vector  (%hv-from-list %hv-desc-f32))

(define make-f64vector   (%hv-make %hv-desc-f64))
(define f64vector        (%hv-ctor %hv-desc-f64))
(define f64vector-length (%hv-length %hv-desc-f64))
(define f64vector-ref    (%hv-ref %hv-desc-f64))
(define f64vector-set!   (%hv-set! %hv-desc-f64))
(define f64vector->list  (%hv-to-list %hv-desc-f64))
(define list->f64vector  (%hv-from-list %hv-desc-f64))

(define make-c64vector   (%hv-make %hv-desc-c64))
(define c64vector        (%hv-ctor %hv-desc-c64))
(define c64vector-length (%hv-length %hv-desc-c64))
(define c64vector-ref    (%hv-ref %hv-desc-c64))
(define c64vector-set!   (%hv-set! %hv-desc-c64))
(define c64vector->list  (%hv-to-list %hv-desc-c64))
(define list->c64vector  (%hv-from-list %hv-desc-c64))

(define make-c128vector   (%hv-make %hv-desc-c128))
(define c128vector        (%hv-ctor %hv-desc-c128))
(define c128vector-length (%hv-length %hv-desc-c128))
(define c128vector-ref    (%hv-ref %hv-desc-c128))
(define c128vector-set!   (%hv-set! %hv-desc-c128))
(define c128vector->list  (%hv-to-list %hv-desc-c128))
(define list->c128vector  (%hv-from-list %hv-desc-c128))

;; -----------------------------------------------------------------------
;; §6.9 Extended Generic Factories (48 per type)
;; -----------------------------------------------------------------------

;; Helper: collect elements at index i across list of vectors
(define (%hv-collect-at desc vecs i)
  (let loop ((vs vecs) (acc '()))
    (if (null? vs)
        (reverse acc)
        (loop (cdr vs) (cons (%hv-get desc (car vs) i) acc)))))

;; --- 1. Constructors, Copying & Appending (7) ---

(define (%hv-make-unfold desc)
  (let ((who (string-append (vector-ref desc 0) "vector-unfold")))
    (lambda (f len seed)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (let ((out (%hv-alloc desc len)))
        (let loop ((i 0) (s seed))
          (if (>= i len)
              out
              (call-with-values (lambda () (f i s))
                (lambda (elem next-s)
                  (%hv-check-elem! desc elem who)
                  (%hv-set-raw! desc out i elem)
                  (loop (+ i 1) next-s)))))))))

(define (%hv-make-unfold-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-unfold-right")))
    (lambda (f len seed)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (let ((out (%hv-alloc desc len)))
        (let loop ((i (- len 1)) (s seed))
          (if (< i 0)
              out
              (call-with-values (lambda () (f i s))
                (lambda (elem next-s)
                  (%hv-check-elem! desc elem who)
                  (%hv-set-raw! desc out i elem)
                  (loop (- i 1) next-s)))))))))

(define (%hv-make-copy desc)
  (let ((who (string-append (vector-ref desc 0) "vector-copy")))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let* ((count (- end start))
                 (out (%hv-alloc desc count)))
            (let loop ((i 0))
              (if (< i count)
                  (begin
                    (%hv-set-raw! desc out i (%hv-get desc v (+ start i)))
                    (loop (+ i 1)))
                  out))))))))

(define (%hv-make-reverse-copy desc)
  (let ((who (string-append (vector-ref desc 0) "vector-reverse-copy")))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let* ((count (- end start))
                 (out (%hv-alloc desc count)))
            (let loop ((i 0))
              (if (< i count)
                  (begin
                    (%hv-set-raw! desc out i (%hv-get desc v (- (- end 1) i)))
                    (loop (+ i 1)))
                  out))))))))

(define (%hv-concat-list desc vecs who)
  (let ((total (let sum ((vs vecs) (acc 0))
                 (if (null? vs)
                     acc
                     (let ((v (car vs)))
                       (%hv-check-vec! desc v who)
                       (let ((next (+ acc (%hv-raw-len desc v))))
                         (if (> next *hv-max-length*)
                             (error (string-append who ": total length exceeds safety limit") next))
                         (sum (cdr vs) next)))))))
    (let ((out (%hv-alloc desc total)))
      (let outer ((vs vecs) (pos 0))
        (if (null? vs)
            out
            (let* ((v (car vs))
                   (n (%hv-raw-len desc v)))
              (let inner ((i 0))
                (if (< i n)
                    (begin
                      (%hv-set-raw! desc out (+ pos i) (%hv-get desc v i))
                      (inner (+ i 1)))
                    (outer (cdr vs) (+ pos n))))))))))

(define (%hv-make-append desc)
  (let ((who (string-append (vector-ref desc 0) "vector-append")))
    (lambda vecs
      (%hv-concat-list desc vecs who))))

(define (%hv-make-concatenate desc)
  (let ((who (string-append (vector-ref desc 0) "vector-concatenate")))
    (lambda (lst)
      (if (not (list? lst)) (error (string-append who ": expected list of vectors") lst))
      (%hv-concat-list desc lst who))))

(define (%hv-make-append-subvectors desc)
  (let ((who (string-append (vector-ref desc 0) "vector-append-subvectors")))
    (lambda args
      (let* ((triples (let parse ((xs args) (acc '()))
                        (cond
                          ((null? xs) (reverse acc))
                          ((or (null? (cdr xs)) (null? (cddr xs)))
                           (error (string-append who ": arguments must be (vec start end) triples") args))
                          (else
                           (let ((v (car xs)) (s (cadr xs)) (e (caddr xs)))
                             (%hv-check-range! desc v s e who)
                             (parse (cdddr xs) (cons (vector v s e) acc)))))))
             (total (let sum ((ts triples) (acc 0))
                      (if (null? ts)
                          acc
                          (let ((t (car ts)))
                            (let ((next (+ acc (- (vector-ref t 2) (vector-ref t 1)))))
                              (if (> next *hv-max-length*)
                                  (error (string-append who ": total length exceeds safety limit") next))
                              (sum (cdr ts) next))))))
             (out (%hv-alloc desc total)))
        (let outer ((ts triples) (pos 0))
          (if (null? ts)
              out
              (let* ((t (car ts))
                     (v (vector-ref t 0))
                     (s (vector-ref t 1))
                     (e (vector-ref t 2))
                     (n (- e s)))
                (let inner ((i 0))
                  (if (< i n)
                      (begin
                        (%hv-set-raw! desc out (+ pos i) (%hv-get desc v (+ s i)))
                        (inner (+ i 1)))
                      (outer (cdr ts) (+ pos n)))))))))))

;; --- 2. Predicates (2) ---

(define (%hv-make-empty? desc)
  (let ((who (string-append (vector-ref desc 0) "vector-empty?")))
    (lambda (v)
      (%hv-check-vec! desc v who)
      (= (%hv-raw-len desc v) 0))))

(define (%hv-make-= desc)
  (let ((who (string-append (vector-ref desc 0) "vector="))
        (eqfn (vector-ref desc 10)))
    (define (eq2? a b)
      (let ((la (%hv-raw-len desc a))
            (lb (%hv-raw-len desc b)))
        (and (= la lb)
             (let loop ((i 0))
               (if (>= i la)
                   #t
                   (if (eqfn (%hv-get desc a i) (%hv-get desc b i))
                       (loop (+ i 1))
                       #f))))))
    (lambda vecs
      (cond
        ((null? vecs) #t)
        (else
         (%hv-check-vec! desc (car vecs) who)
         (let loop ((prev (car vecs)) (rest (cdr vecs)))
           (if (null? rest)
               #t
               (let ((cur (car rest)))
                 (%hv-check-vec! desc cur who)
                 (if (eq2? prev cur)
                     (loop cur (cdr rest))
                     #f)))))))))

;; --- 3. Slicing, Segmentation & Iteration (12) ---

(define (%hv-slice desc v start end)
  (let* ((count (- end start))
         (out (%hv-alloc desc count)))
    (let loop ((i 0))
      (if (< i count)
          (begin
            (%hv-set-raw! desc out i (%hv-get desc v (+ start i)))
            (loop (+ i 1)))
          out))))

(define (%hv-make-take desc)
  (let ((who (string-append (vector-ref desc 0) "vector-take")))
    (lambda (v n)
      (%hv-check-range! desc v 0 n who)
      (%hv-slice desc v 0 n))))

(define (%hv-make-take-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-take-right")))
    (lambda (v n)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (%hv-check-range! desc v (- len n) len who)
        (%hv-slice desc v (- len n) len)))))

(define (%hv-make-drop desc)
  (let ((who (string-append (vector-ref desc 0) "vector-drop")))
    (lambda (v n)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (%hv-check-range! desc v n len who)
        (%hv-slice desc v n len)))))

(define (%hv-make-drop-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-drop-right")))
    (lambda (v n)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (%hv-check-range! desc v 0 (- len n) who)
        (%hv-slice desc v 0 (- len n))))))

(define (%hv-make-segment desc)
  (let ((who (string-append (vector-ref desc 0) "vector-segment")))
    (lambda (v n)
      (%hv-check-vec! desc v who)
      (if (or (not (exact-integer? n)) (<= n 0))
          (error (string-append who ": segment size must be positive exact integer") n))
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0) (acc '()))
          (if (>= i len)
              (reverse acc)
              (let ((end (let ((cand (+ i n))) (if (< cand len) cand len))))
                (loop end (cons (%hv-slice desc v i end) acc)))))))))

(define (%hv-make-fold desc)
  (let ((who (string-append (vector-ref desc 0) "vector-fold")))
    (lambda (kons knil v1 . rest)
      (if (not (procedure? kons)) (error (string-append who ": expected procedure") kons))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0) (acc knil))
          (if (>= i ml)
              acc
              (loop (+ i 1)
                    (if (null? rest)
                        (kons acc (%hv-get desc v1 i))
                        (apply kons (cons acc (%hv-collect-at desc vecs i)))))))))))

(define (%hv-make-fold-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-fold-right")))
    (lambda (kons knil v1 . rest)
      (if (not (procedure? kons)) (error (string-append who ": expected procedure") kons))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i (- ml 1)) (acc knil))
          (if (< i 0)
              acc
              (loop (- i 1)
                    (if (null? rest)
                        (kons acc (%hv-get desc v1 i))
                        (apply kons (cons acc (%hv-collect-at desc vecs i)))))))))))

(define (%hv-make-map desc)
  (let ((who (string-append (vector-ref desc 0) "vector-map")))
    (lambda (f v1 . rest)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who))
             (out (%hv-alloc desc ml)))
        (let loop ((i 0))
          (if (>= i ml)
              out
              (let ((val (if (null? rest)
                             (f (%hv-get desc v1 i))
                             (apply f (%hv-collect-at desc vecs i)))))
                (%hv-check-elem! desc val who)
                (%hv-set-raw! desc out i val)
                (loop (+ i 1)))))))))

(define (%hv-make-map! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-map!")))
    (lambda (f v1 . rest)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0))
          (if (< i ml)
              (let ((val (if (null? rest)
                             (f (%hv-get desc v1 i))
                             (apply f (%hv-collect-at desc vecs i)))))
                (%hv-check-elem! desc val who)
                (%hv-set-raw! desc v1 i val)
                (loop (+ i 1)))))))))

(define (%hv-make-for-each desc)
  (let ((who (string-append (vector-ref desc 0) "vector-for-each")))
    (lambda (f v1 . rest)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0))
          (if (< i ml)
              (begin
                (if (null? rest)
                    (f (%hv-get desc v1 i))
                    (apply f (%hv-collect-at desc vecs i)))
                (loop (+ i 1)))))))))

(define (%hv-make-count desc)
  (let ((who (string-append (vector-ref desc 0) "vector-count")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0) (cnt 0))
          (if (>= i ml)
              cnt
              (let ((hit (if (null? rest)
                             (pred (%hv-get desc v1 i))
                             (apply pred (%hv-collect-at desc vecs i)))))
                (loop (+ i 1) (if hit (+ cnt 1) cnt)))))))))

(define (%hv-make-cumulate desc)
  (let ((who (string-append (vector-ref desc 0) "vector-cumulate")))
    (lambda (f knil v)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (%hv-check-vec! desc v who)
      (let* ((len (%hv-raw-len desc v))
             (out (%hv-alloc desc len)))
        (let loop ((i 0) (acc knil))
          (if (>= i len)
              out
              (let ((next (f acc (%hv-get desc v i))))
                (%hv-check-elem! desc next who)
                (%hv-set-raw! desc out i next)
                (loop (+ i 1) next))))))))

;; --- 4. Searching & Filtering (13) ---

(define (%hv-make-take-while desc)
  (let ((who (string-append (vector-ref desc 0) "vector-take-while")))
    (lambda (pred v)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0))
          (if (or (>= i len) (not (pred (%hv-get desc v i))))
              (%hv-slice desc v 0 i)
              (loop (+ i 1))))))))

(define (%hv-make-take-while-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-take-while-right")))
    (lambda (pred v)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i (- len 1)))
          (if (or (< i 0) (not (pred (%hv-get desc v i))))
              (%hv-slice desc v (+ i 1) len)
              (loop (- i 1))))))))

(define (%hv-make-drop-while desc)
  (let ((who (string-append (vector-ref desc 0) "vector-drop-while")))
    (lambda (pred v)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0))
          (if (or (>= i len) (not (pred (%hv-get desc v i))))
              (%hv-slice desc v i len)
              (loop (+ i 1))))))))

(define (%hv-make-drop-while-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-drop-while-right")))
    (lambda (pred v)
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i (- len 1)))
          (if (or (< i 0) (not (pred (%hv-get desc v i))))
              (%hv-slice desc v 0 (+ i 1))
              (loop (- i 1))))))))

(define (%hv-make-index desc)
  (let ((who (string-append (vector-ref desc 0) "vector-index")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0))
          (cond
            ((>= i ml) #f)
            ((if (null? rest)
                 (pred (%hv-get desc v1 i))
                 (apply pred (%hv-collect-at desc vecs i)))
             i)
            (else (loop (+ i 1)))))))))

(define (%hv-make-index-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-index-right")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i (- ml 1)))
          (cond
            ((< i 0) #f)
            ((if (null? rest)
                 (pred (%hv-get desc v1 i))
                 (apply pred (%hv-collect-at desc vecs i)))
             i)
            (else (loop (- i 1)))))))))

(define (%hv-make-skip desc)
  (let ((who (string-append (vector-ref desc 0) "vector-skip")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0))
          (cond
            ((>= i ml) #f)
            ((not (if (null? rest)
                      (pred (%hv-get desc v1 i))
                      (apply pred (%hv-collect-at desc vecs i))))
             i)
            (else (loop (+ i 1)))))))))

(define (%hv-make-skip-right desc)
  (let ((who (string-append (vector-ref desc 0) "vector-skip-right")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i (- ml 1)))
          (cond
            ((< i 0) #f)
            ((not (if (null? rest)
                      (pred (%hv-get desc v1 i))
                      (apply pred (%hv-collect-at desc vecs i))))
             i)
            (else (loop (- i 1)))))))))

(define (%hv-make-any desc)
  (let ((who (string-append (vector-ref desc 0) "vector-any")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (let loop ((i 0))
          (if (>= i ml)
              #f
              (let ((res (if (null? rest)
                             (pred (%hv-get desc v1 i))
                             (apply pred (%hv-collect-at desc vecs i)))))
                (if res res (loop (+ i 1))))))))))

(define (%hv-make-every desc)
  (let ((who (string-append (vector-ref desc 0) "vector-every")))
    (lambda (pred v1 . rest)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (let* ((vecs (cons v1 rest))
             (ml (%hv-min-len desc vecs who)))
        (if (= ml 0)
            #t
            (let loop ((i 0))
              (let ((res (if (null? rest)
                             (pred (%hv-get desc v1 i))
                             (apply pred (%hv-collect-at desc vecs i)))))
                (cond
                  ((not res) #f)
                  ((= i (- ml 1)) res)
                  (else (loop (+ i 1)))))))))))

(define (%hv-make-partition desc)
  (let ((who (string-append (vector-ref desc 0) "vector-partition")))
    (lambda (pred v)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0) (yes '()) (no '()) (yc 0))
          (if (>= i len)
              (let ((out (%hv-alloc desc len)))
                (let write-yes ((xs (reverse yes)) (j 0))
                  (if (null? xs)
                      (let write-no ((ys (reverse no)) (k j))
                        (if (null? ys)
                            (values out yc)
                            (begin
                              (%hv-set-raw! desc out k (car ys))
                              (write-no (cdr ys) (+ k 1)))))
                      (begin
                        (%hv-set-raw! desc out j (car xs))
                        (write-yes (cdr xs) (+ j 1))))))
              (let ((x (%hv-get desc v i)))
                (if (pred x)
                    (loop (+ i 1) (cons x yes) no (+ yc 1))
                    (loop (+ i 1) yes (cons x no) yc)))))))))

(define (%hv-make-filter desc)
  (let ((who (string-append (vector-ref desc 0) "vector-filter")))
    (lambda (pred v)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0) (acc '()) (cnt 0))
          (if (>= i len)
              (let ((out (%hv-alloc desc cnt)))
                (let fill ((xs (reverse acc)) (j 0))
                  (if (null? xs)
                      out
                      (begin
                        (%hv-set-raw! desc out j (car xs))
                        (fill (cdr xs) (+ j 1))))))
              (let ((x (%hv-get desc v i)))
                (if (pred x)
                    (loop (+ i 1) (cons x acc) (+ cnt 1))
                    (loop (+ i 1) acc cnt)))))))))

(define (%hv-make-remove desc)
  (let ((who (string-append (vector-ref desc 0) "vector-remove")))
    (lambda (pred v)
      (if (not (procedure? pred)) (error (string-append who ": expected procedure") pred))
      (%hv-check-vec! desc v who)
      (let ((len (%hv-raw-len desc v)))
        (let loop ((i 0) (acc '()) (cnt 0))
          (if (>= i len)
              (let ((out (%hv-alloc desc cnt)))
                (let fill ((xs (reverse acc)) (j 0))
                  (if (null? xs)
                      out
                      (begin
                        (%hv-set-raw! desc out j (car xs))
                        (fill (cdr xs) (+ j 1))))))
              (let ((x (%hv-get desc v i)))
                (if (pred x)
                    (loop (+ i 1) acc cnt)
                    (loop (+ i 1) (cons x acc) (+ cnt 1))))))))))

;; --- 5. Mutators (7) ---

(define (%hv-make-swap! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-swap!")))
    (lambda (v i j)
      (%hv-check-index! desc v i who)
      (%hv-check-index! desc v j who)
      (let ((ti (%hv-get desc v i))
            (tj (%hv-get desc v j)))
        (%hv-set-raw! desc v i tj)
        (%hv-set-raw! desc v j ti)))))

(define (%hv-make-fill! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-fill!")))
    (lambda (v fill . opt)
      (%hv-check-elem! desc fill who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let loop ((i start))
            (if (< i end)
                (begin
                  (%hv-set-raw! desc v i fill)
                  (loop (+ i 1))))))))))

(define (%hv-make-reverse! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-reverse!")))
    (lambda (v . opt)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let loop ((i start) (j (- end 1)))
            (if (< i j)
                (let ((ti (%hv-get desc v i))
                      (tj (%hv-get desc v j)))
                  (%hv-set-raw! desc v i tj)
                  (%hv-set-raw! desc v j ti)
                  (loop (+ i 1) (- j 1))))))))))

(define (%hv-make-copy! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-copy!")))
    (lambda (to at from . opt)
      (%hv-check-vec! desc to who)
      (%hv-check-vec! desc from who)
      (call-with-values (lambda () (%hv-parse-range desc from opt who))
        (lambda (start end)
          (let ((count (- end start))
                (tlen (%hv-raw-len desc to)))
            (if (or (not (exact-integer? at)) (< at 0) (> (+ at count) tlen))
                (error (string-append who ": destination index out of range") at))
            (if (and (eq? to from) (> at start))
                (let loop ((i (- count 1)))
                  (if (>= i 0)
                      (begin
                        (%hv-set-raw! desc to (+ at i) (%hv-get desc from (+ start i)))
                        (loop (- i 1)))))
                (let loop ((i 0))
                  (if (< i count)
                      (begin
                        (%hv-set-raw! desc to (+ at i) (%hv-get desc from (+ start i)))
                        (loop (+ i 1))))))))))))

(define (%hv-make-reverse-copy! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-reverse-copy!")))
    (lambda (to at from . opt)
      (%hv-check-vec! desc to who)
      (%hv-check-vec! desc from who)
      (call-with-values (lambda () (%hv-parse-range desc from opt who))
        (lambda (start end)
          (let ((count (- end start))
                (tlen (%hv-raw-len desc to)))
            (if (or (not (exact-integer? at)) (< at 0) (> (+ at count) tlen))
                (error (string-append who ": destination index out of range") at))
            (if (eq? to from)
                ;; Safe snapshot for overlapping reverse copy
                (let ((tmp (%hv-slice desc from start end)))
                  (let loop ((i 0))
                    (if (< i count)
                        (begin
                          (%hv-set-raw! desc to (+ at i) (%hv-get desc tmp (- (- count 1) i)))
                          (loop (+ i 1))))))
                (let loop ((i 0))
                  (if (< i count)
                      (begin
                        (%hv-set-raw! desc to (+ at i) (%hv-get desc from (- (- end 1) i)))
                        (loop (+ i 1))))))))))))

(define (%hv-make-unfold! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-unfold!")))
    (lambda (f v start end seed)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (%hv-check-range! desc v start end who)
      (let loop ((i start) (s seed))
        (if (< i end)
            (call-with-values (lambda () (f i s))
              (lambda (elem next-s)
                (%hv-check-elem! desc elem who)
                (%hv-set-raw! desc v i elem)
                (loop (+ i 1) next-s))))))))

(define (%hv-make-unfold-right! desc)
  (let ((who (string-append (vector-ref desc 0) "vector-unfold-right!")))
    (lambda (f v start end seed)
      (if (not (procedure? f)) (error (string-append who ": expected procedure") f))
      (%hv-check-range! desc v start end who)
      (let loop ((i (- end 1)) (s seed))
        (if (>= i start)
            (call-with-values (lambda () (f i s))
              (lambda (elem next-s)
                (%hv-check-elem! desc elem who)
                (%hv-set-raw! desc v i elem)
                (loop (- i 1) next-s))))))))

;; --- 6. Conversions, Generator, Comparator & Writer (7) ---

(define (%hv-make-reverse->list desc)
  (let ((who (string-append "reverse-" (vector-ref desc 0) "vector->list")))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let loop ((i start) (acc '()))
            (if (>= i end)
                acc
                (loop (+ i 1) (cons (%hv-get desc v i) acc)))))))))

(define (%hv-make-reverse-list-> desc)
  (let ((who (string-append "reverse-list->" (vector-ref desc 0) "vector")))
    (lambda (lst)
      (if (not (list? lst))
          (error (string-append who ": expected proper list") lst))
      (let* ((len (length lst))
             (out (%hv-alloc desc len)))
        (let loop ((xs lst) (i (- len 1)))
          (if (null? xs)
              out
              (let ((x (car xs)))
                (%hv-check-elem! desc x who)
                (%hv-set-raw! desc out i x)
                (loop (cdr xs) (- i 1)))))))))

(define (%hv-make->vector desc)
  (let ((who (string-append (vector-ref desc 0) "vector->vector")))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (call-with-values (lambda () (%hv-parse-range desc v opt who))
        (lambda (start end)
          (let* ((count (- end start))
                 (out (make-vector count)))
            (let loop ((i 0))
              (if (< i count)
                  (begin
                    (vector-set! out i (%hv-get desc v (+ start i)))
                    (loop (+ i 1)))
                  out))))))))

(define (%hv-make-vector-> desc)
  (let ((who (string-append "vector->" (vector-ref desc 0) "vector")))
    (lambda (vec . opt)
      (if (not (vector? vec))
          (error (string-append who ": expected vector") vec))
      (let ((len (vector-length vec)))
        (let ((start (if (null? opt) 0 (car opt)))
              (end (if (or (null? opt) (null? (cdr opt))) len (cadr opt))))
          (if (or (not (exact-integer? start)) (not (exact-integer? end))
                  (< start 0) (< end start) (> end len))
              (error (string-append who ": invalid start/end range") (list start end len)))
          (let* ((count (- end start))
                 (out (%hv-alloc desc count)))
            (let loop ((i 0))
              (if (< i count)
                  (let ((x (vector-ref vec (+ start i))))
                    (%hv-check-elem! desc x who)
                    (%hv-set-raw! desc out i x)
                    (loop (+ i 1)))
                  out))))))))

(define (%hv-make-generator desc)
  (let ((who (string-append "make-" (vector-ref desc 0) "vector-generator")))
    (lambda (v)
      (%hv-check-vec! desc v who)
      (let ((i 0)
            (len (%hv-raw-len desc v)))
        (lambda ()
          (if (>= i len)
              (eof-object)
              (let ((val (%hv-get desc v i)))
                (set! i (+ i 1))
                val)))))))

(define (%hv-make-comparator desc)
  (let ((vpred (vector-ref desc 2))
        (eqfn (vector-ref desc 10))
        (ltfn (vector-ref desc 11))
        (hfn (vector-ref desc 12)))
    (make-comparator
     vpred
     (lambda (a b)
       (let ((la (%hv-raw-len desc a))
             (lb (%hv-raw-len desc b)))
         (and (= la lb)
              (let loop ((i 0))
                (if (>= i la)
                    #t
                    (if (eqfn (%hv-get desc a i) (%hv-get desc b i))
                        (loop (+ i 1))
                        #f))))))
     (lambda (a b)
       (let ((la (%hv-raw-len desc a))
             (lb (%hv-raw-len desc b)))
         (cond
           ((< la lb) #t)
           ((> la lb) #f)
           (else
            (let loop ((i 0))
              (if (>= i la)
                  #f
                  (let ((ea (%hv-get desc a i))
                        (eb (%hv-get desc b i)))
                    (cond
                      ((ltfn ea eb) #t)
                      ((ltfn eb ea) #f)
                      (else (loop (+ i 1)))))))))))
     (lambda (obj)
       (let ((len (%hv-raw-len desc obj)))
         (let loop ((i 0) (h (+ 733 len)))
           (if (>= i len)
               (modulo h %ht-hash-modulus)
               (let ((eh (hfn (%hv-get desc obj i))))
                 (loop (+ i 1)
                       (modulo (+ (* (modulo h 500000) 31) eh) %ht-hash-modulus))))))))))

(define (%hv-make-write desc)
  (let ((who (string-append "write-" (vector-ref desc 0) "vector"))
        (prefix (vector-ref desc 9)))
    (lambda (v . opt)
      (%hv-check-vec! desc v who)
      (let ((p (cond
                 ((null? opt) (current-output-port))
                 ((null? (cdr opt)) (car opt))
                 (else (error (string-append who ": too many arguments") opt)))))
        (if (not (output-port? p))
            (error (string-append who ": expected output port") p))
        (port-write-string prefix p)
        (let ((len (%hv-raw-len desc v)))
          (let loop ((i 0))
            (if (< i len)
                (begin
                  (if (> i 0) (port-write-char #\space p))
                  (port-write-string (number->string (%hv-get desc v i)) p)
                  (loop (+ i 1))))))
        (port-write-char #\) p)))))
