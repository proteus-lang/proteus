;;; =======================================================================
;;; Proteus Standard Library: Sources of Random Bits (SRFI 27)
;;; Linux getrandom (CWE-338) + Fixnum-Safe Xorshift128 PRNG (DSN-38 #1119)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Random Source Record & Kernel Entropy Seeding (sys-getrandom)
;; -----------------------------------------------------------------------

(define *srfi27-u32-mask* 4294967295)
(define *srfi27-eintr* -4)

(define (%srfi27-make-raw-source x y z w)
  (vector '%srfi-27-random-source x y z w))

(define (random-source? obj)
  (and (vector? obj)
       (= (vector-length obj) 5)
       (eq? (vector-ref obj 0) '%srfi-27-random-source)))

(define (%srfi27-check-source who src)
  (if (not (random-source? src))
      (error (string-append who ": expected random-source") src)))

(define (make-random-source)
  (%srfi27-make-raw-source 123456789 362436069 521288629 88675123))

(define default-random-source (make-random-source))

(define (random-source-state-ref src)
  (%srfi27-check-source "random-source-state-ref" src)
  (vector (vector-ref src 1) (vector-ref src 2) (vector-ref src 3) (vector-ref src 4)))

(define (%srfi27-valid-u32? v)
  (and (integer? v) (exact? v) (>= v 0) (<= v *srfi27-u32-mask*)))

(define (random-source-state-set! src state)
  (%srfi27-check-source "random-source-state-set!" src)
  (if (or (not (vector? state))
          (not (= (vector-length state) 4))
          (not (%srfi27-valid-u32? (vector-ref state 0)))
          (not (%srfi27-valid-u32? (vector-ref state 1)))
          (not (%srfi27-valid-u32? (vector-ref state 2)))
          (not (%srfi27-valid-u32? (vector-ref state 3)))
          (and (= (vector-ref state 0) 0)
               (= (vector-ref state 1) 0)
               (= (vector-ref state 2) 0)
               (= (vector-ref state 3) 0)))
      (error "random-source-state-set!: invalid state" state))
  (vector-set! src 1 (vector-ref state 0))
  (vector-set! src 2 (vector-ref state 1))
  (vector-set! src 3 (vector-ref state 2))
  (vector-set! src 4 (vector-ref state 3)))

(define (%srfi27-bv-u32-le bv off)
  (+ (bytevector-u8-ref bv off)
     (+ (* (bytevector-u8-ref bv (+ off 1)) 256)
        (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
           (* (bytevector-u8-ref bv (+ off 3)) 16777216)))))

(define (random-source-randomize! src)
  (%srfi27-check-source "random-source-randomize!" src)
  (let ((buf (make-bytevector 16 0)))
    (let loop ((got 0))
      (if (< got 16)
          (let* ((slice (if (= got 0) buf (cons buf got)))
                 (n (sys-getrandom slice (- 16 got) 0)))
            (cond
              ((> n 0) (loop (+ got n)))
              ((= n *srfi27-eintr*) (loop got))
              (else (error "random-source-randomize!: sys-getrandom failed" n))))))
    (let ((x (%srfi27-bv-u32-le buf 0))
          (y (%srfi27-bv-u32-le buf 4))
          (z (%srfi27-bv-u32-le buf 8))
          (w (%srfi27-bv-u32-le buf 12)))
      (vector-set! src 1 x)
      (vector-set! src 2 y)
      (vector-set! src 3 z)
      (vector-set! src 4 (if (and (= x 0) (= y 0) (= z 0) (= w 0)) 88675123 w)))))

(define (%srfi27-next-u32! src)
  (let* ((x (vector-ref src 1))
         (y (vector-ref src 2))
         (z (vector-ref src 3))
         (w (vector-ref src 4))
         (t (bitwise-and (bitwise-xor x (bitwise-and (arithmetic-shift x 11) *srfi27-u32-mask*))
                         *srfi27-u32-mask*))
         (w1 (bitwise-and (bitwise-xor w (arithmetic-shift w -19)) *srfi27-u32-mask*))
         (t1 (bitwise-and (bitwise-xor t (arithmetic-shift t -8)) *srfi27-u32-mask*))
         (nw (bitwise-xor w1 t1)))
    (vector-set! src 1 y)
    (vector-set! src 2 z)
    (vector-set! src 3 w)
    (vector-set! src 4 nw)
    nw))

(define (random-source-pseudo-randomize! src i j)
  (%srfi27-check-source "random-source-pseudo-randomize!" src)
  (if (or (not (integer? i)) (not (integer? j)) (< i 0) (< j 0))
      (error "random-source-pseudo-randomize!: expected non-negative integers" (list i j)))
  (let ((x (bitwise-and (+ 123456789 (modulo (* (+ i 1) 2654435761) 4294967296)) *srfi27-u32-mask*))
        (y (bitwise-and (+ 362436069 (modulo (* (+ j 1) 2246822519) 4294967296)) *srfi27-u32-mask*))
        (z (bitwise-and (+ 521288629 (bitwise-xor i j)) *srfi27-u32-mask*))
        (w 88675123))
    (vector-set! src 1 x)
    (vector-set! src 2 y)
    (vector-set! src 3 z)
    (vector-set! src 4 w)
    ;; Warm up state 4 steps for strong avalanche
    (%srfi27-next-u32! src)
    (%srfi27-next-u32! src)
    (%srfi27-next-u32! src)
    (%srfi27-next-u32! src)
    #t))

;; -----------------------------------------------------------------------
;; §2. Integer & Real Generators (Rejection-Sampled Unbiased Output)
;; -----------------------------------------------------------------------

(define (%srfi27-gen-integer src n)
  (if (or (not (integer? n)) (not (exact? n)) (<= n 0))
      (error "random-integer: expected positive exact integer n > 0" n))
  (cond
    ((= n 1) 0)
    ((<= n 4294967296)
     (let ((limit (- 4294967296 (modulo 4294967296 n))))
       (let loop ()
         (let ((u (%srfi27-next-u32! src)))
           (if (< u limit)
               (modulo u n)
               (loop))))))
    (else
     ;; Exact large integer up to multi-word range via 32-bit limbs
     (let* ((words (let wloop ((k 1) (cap 4294967296))
                     (if (>= cap n)
                         (cons k cap)
                         (wloop (+ k 1) (* cap 4294967296)))))
            (k (car words))
            (cap (cdr words))
            (limit (- cap (modulo cap n))))
       (let loop ()
         (let ((u (let acc-loop ((i 0) (acc 0))
                    (if (>= i k)
                        acc
                        (acc-loop (+ i 1) (+ (* acc 4294967296) (%srfi27-next-u32! src)))))))
           (if (< u limit)
               (modulo u n)
               (loop))))))))

(define (%srfi27-gen-real src)
  (let* ((u0 (%srfi27-next-u32! src))
         (u1 (%srfi27-next-u32! src))
         (hi (quotient u0 32)) ; 27 bits
         (lo (quotient u1 64))) ; 26 bits
    (/ (+ (* (inexact hi) 67108864.0) (inexact lo)) 9007199254740992.0)))

(define (random-source-make-integers src)
  (%srfi27-check-source "random-source-make-integers" src)
  (lambda (n) (%srfi27-gen-integer src n)))

(define (random-source-make-reals src)
  (%srfi27-check-source "random-source-make-reals" src)
  (lambda () (%srfi27-gen-real src)))

(define (random-integer n)
  (%srfi27-gen-integer default-random-source n))

(define (random-real)
  (%srfi27-gen-real default-random-source))
