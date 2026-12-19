;;; =======================================================================
;;; Proteus Standard Library: Random Data Generators (SRFI 194)
;;; Full 32-symbol implementation on SRFI 27 & SRFI 158 (Issue #1175)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; Internal Constants, Validation & Numerical Helpers
;; -----------------------------------------------------------------------

(define *srfi194-pi* 3.141592653589793)
(define *srfi194-2pi* 6.283185307179586)
(define *srfi194-log-2pi* 1.8378770664093453)
(define *srfi194-two-pow-53* 9007199254740992.0)
(define *srfi194-u64-bound* (expt 2 64))
(define *srfi194-s64-lo* (- 0 (expt 2 63)))
(define *srfi194-s64-hi* (expt 2 63))

(define *srfi194-log-fact-table*
  (vector
    0.0
    0.0
    0.6931471805599453
    1.791759469228055
    3.1780538303479458
    4.787491742782046
    6.579251212010101
    8.525161361065415
    10.60460290274525
    12.801827480081469
    15.104412573075516
    17.502307845873887
    19.987214495661885
    22.552163853123425
    25.19122118273868
    27.89927138384089
    30.671860106080672
    33.50507345013689
    36.39544520803305
    39.339884187199495
    42.335616460753485))

(define (%srfi194-log-factorial k)
  (let ((ik (exact k)))
    (if (and (>= ik 0) (<= ik 20))
        (vector-ref *srfi194-log-fact-table* ik)
        (let* ((fk (inexact ik))
               (f2 (* fk fk))
               (f3 (* f2 fk))
               (f5 (* f3 f2))
               (t1 (* (+ fk 0.5) (log fk)))
               (t2 (- 0.0 fk))
               (t3 (* 0.5 *srfi194-log-2pi*))
               (t4 (/ 1.0 (* 12.0 fk)))
               (t5 (/ -1.0 (* 360.0 f3)))
               (t6 (/ 1.0 (* 1260.0 f5))))
          (+ t1 (+ t2 (+ t3 (+ t4 (+ t5 t6)))))))))

(define (%srfi194-exact-int? x)
  (and (integer? x) (exact? x)))

(define (%srfi194-finite-real? x)
  (and (real? x) (finite? x)))

(define (%srfi194-abs x)
  (if (< x 0) (- 0 x) x))

(define (%srfi194-check-exact-int who x)
  (if (not (%srfi194-exact-int? x))
      (error (string-append who ": expected exact integer") x)))

(define (%srfi194-check-finite-real who x)
  (if (not (%srfi194-finite-real? x))
      (error (string-append who ": expected finite real") x)))

(define (%srfi194-check-random-source who s)
  (if (not (random-source? s))
      (error (string-append who ": expected random-source") s)))

(define (%srfi194-check-positive-real-vector who v)
  (if (or (not (vector? v)) (= (vector-length v) 0))
      (error (string-append who ": expected non-empty vector of positive reals") v))
  (let ((len (vector-length v)))
    (let loop ((i 0))
      (if (< i len)
          (let ((a (vector-ref v i)))
            (if (or (not (%srfi194-finite-real? a)) (<= a 0))
                (error (string-append who ": expected positive finite real element") a))
            (loop (+ i 1)))))))

;; Strictly in (0.0, 1.0) so (log u) never diverges.
(define (%srfi194-make-unit-open-real src)
  (let ((ri (random-source-make-integers src)))
    (lambda ()
      (/ (inexact (+ (ri 9007199254740991) 1)) *srfi194-two-pow-53*))))

;; Uniformly in [0.0, 1.0] inclusive.
(define (%srfi194-make-unit-closed-real src)
  (let ((ri (random-source-make-integers src)))
    (lambda ()
      (/ (inexact (ri 9007199254740993)) *srfi194-two-pow-53*))))

;; Uniformly in [0.0, 1.0) half-open.
(define (%srfi194-make-unit-real src)
  (let ((ri (random-source-make-integers src)))
    (lambda ()
      (/ (inexact (ri 9007199254740992)) *srfi194-two-pow-53*))))

;; -----------------------------------------------------------------------
;; §1. Current Random Source (3)
;; -----------------------------------------------------------------------

(define current-random-source
  (make-parameter
    default-random-source
    (lambda (s)
      (%srfi194-check-random-source "current-random-source" s)
      s)))

(define (with-random-source random-source thunk)
  (%srfi194-check-random-source "with-random-source" random-source)
  (if (not (procedure? thunk))
      (error "with-random-source: expected procedure thunk" thunk))
  (parameterize ((current-random-source random-source))
    (thunk)))

(define (make-random-source-generator i)
  (%srfi194-check-exact-int "make-random-source-generator" i)
  (if (< i 0)
      (error "make-random-source-generator: expected non-negative exact integer" i))
  (let ((j-box (cons 0 '())))
    (lambda ()
      (let ((j (car j-box))
            (src (make-random-source)))
        (set-car! j-box (+ j 1))
        (random-source-pseudo-randomize! src i j)
        src))))

;; -----------------------------------------------------------------------
;; §2. Uniform Distributions (17)
;; -----------------------------------------------------------------------

(define (make-random-integer-generator lower-bound upper-bound)
  (%srfi194-check-exact-int "make-random-integer-generator" lower-bound)
  (%srfi194-check-exact-int "make-random-integer-generator" upper-bound)
  (if (not (< lower-bound upper-bound))
      (error "make-random-integer-generator: expected lower-bound < upper-bound"
             (list lower-bound upper-bound)))
  (let ((rand-int (random-source-make-integers (current-random-source)))
        (span (- upper-bound lower-bound)))
    (lambda ()
      (+ lower-bound (rand-int span)))))

(define (make-random-u1-generator)
  (make-random-integer-generator 0 2))

(define (make-random-u8-generator)
  (make-random-integer-generator 0 256))

(define (make-random-s8-generator)
  (make-random-integer-generator -128 128))

(define (make-random-u16-generator)
  (make-random-integer-generator 0 65536))

(define (make-random-s16-generator)
  (make-random-integer-generator -32768 32768))

(define (make-random-u32-generator)
  (make-random-integer-generator 0 4294967296))

(define (make-random-s32-generator)
  (make-random-integer-generator -2147483648 2147483648))

(define (make-random-u64-generator)
  (make-random-integer-generator 0 *srfi194-u64-bound*))

(define (make-random-s64-generator)
  (make-random-integer-generator *srfi194-s64-lo* *srfi194-s64-hi*))

(define (clamp-real-number lower-bound upper-bound value)
  (if (or (not (real? lower-bound)) (not (real? upper-bound)) (not (real? value)))
      (error "clamp-real-number: expected real arguments"
             (list lower-bound upper-bound value)))
  (if (not (<= lower-bound upper-bound))
      (error "clamp-real-number: expected lower-bound <= upper-bound"
             (list lower-bound upper-bound)))
  (cond
    ((< value lower-bound) lower-bound)
    ((> value upper-bound) upper-bound)
    (else value)))

(define (make-random-real-generator lower-bound upper-bound)
  (%srfi194-check-finite-real "make-random-real-generator" lower-bound)
  (%srfi194-check-finite-real "make-random-real-generator" upper-bound)
  (if (not (< lower-bound upper-bound))
      (error "make-random-real-generator: expected lower-bound < upper-bound"
             (list lower-bound upper-bound)))
  (let* ((lo (inexact lower-bound))
         (hi (inexact upper-bound))
         (diff (- hi lo))
         (u-gen (%srfi194-make-unit-closed-real (current-random-source))))
    (if (finite? diff)
        (lambda ()
          (clamp-real-number lo hi (+ lo (* (u-gen) diff))))
        (lambda ()
          (let ((u (u-gen)))
            (clamp-real-number lo hi (+ (* lo (- 1.0 u)) (* hi u))))))))

(define (make-random-rectangular-generator real-lo real-hi imag-lo imag-hi)
  (%srfi194-check-finite-real "make-random-rectangular-generator" real-lo)
  (%srfi194-check-finite-real "make-random-rectangular-generator" real-hi)
  (%srfi194-check-finite-real "make-random-rectangular-generator" imag-lo)
  (%srfi194-check-finite-real "make-random-rectangular-generator" imag-hi)
  (if (or (not (< real-lo real-hi)) (not (< imag-lo imag-hi)))
      (error "make-random-rectangular-generator: expected non-empty bounds"
             (list real-lo real-hi imag-lo imag-hi)))
  (let ((r-gen (make-random-real-generator real-lo real-hi))
        (i-gen (make-random-real-generator imag-lo imag-hi)))
    (lambda ()
      (make-rectangular (r-gen) (i-gen)))))

(define (%srfi194-make-polar-core origin mag-lo mag-hi ang-lo ang-hi)
  (if (not (complex? origin))
      (error "make-random-polar-generator: expected complex origin" origin))
  (%srfi194-check-finite-real "make-random-polar-generator" mag-lo)
  (%srfi194-check-finite-real "make-random-polar-generator" mag-hi)
  (%srfi194-check-finite-real "make-random-polar-generator" ang-lo)
  (%srfi194-check-finite-real "make-random-polar-generator" ang-hi)
  (if (or (< mag-lo 0) (not (< mag-lo mag-hi)))
      (error "make-random-polar-generator: expected 0 <= mag-lo < mag-hi"
             (list mag-lo mag-hi)))
  (if (not (< ang-lo ang-hi))
      (error "make-random-polar-generator: expected ang-lo < ang-hi"
             (list ang-lo ang-hi)))
  (let* ((ox (inexact (real-part origin)))
         (oy (inexact (imag-part origin)))
         (r-lo (inexact mag-lo))
         (r-hi (inexact mag-hi))
         (r-lo2 (* r-lo r-lo))
         (r-hi2 (* r-hi r-hi))
         (r2-gen (if (and (finite? r-lo2) (finite? r-hi2) (< r-lo2 r-hi2))
                     (make-random-real-generator r-lo2 r-hi2)
                     #f))
         (r-lin-gen (make-random-real-generator r-lo r-hi))
         (ang-gen (make-random-real-generator ang-lo ang-hi)))
    (lambda ()
      (let* ((r (if r2-gen (sqrt (r2-gen)) (r-lin-gen)))
             (ang (ang-gen)))
        (make-rectangular (+ ox (* r (cos ang)))
                          (+ oy (* r (sin ang))))))))

(define make-random-polar-generator
  (case-lambda
    ((mag-lo mag-hi)
     (%srfi194-make-polar-core 0.0+0.0i mag-lo mag-hi 0.0 *srfi194-2pi*))
    ((origin mag-lo mag-hi)
     (%srfi194-make-polar-core origin mag-lo mag-hi 0.0 *srfi194-2pi*))
    ((mag-lo mag-hi ang-lo ang-hi)
     (%srfi194-make-polar-core 0.0+0.0i mag-lo mag-hi ang-lo ang-hi))
    ((origin mag-lo mag-hi ang-lo ang-hi)
     (%srfi194-make-polar-core origin mag-lo mag-hi ang-lo ang-hi))))

(define (make-random-boolean-generator)
  (let ((ri (random-source-make-integers (current-random-source))))
    (lambda ()
      (= (ri 2) 1))))

(define (make-random-char-generator str)
  (if (or (not (string? str)) (= (string-length str) 0))
      (error "make-random-char-generator: expected non-empty string" str))
  (let ((ri (random-source-make-integers (current-random-source)))
        (slen (string-length str)))
    (lambda ()
      (string-ref str (ri slen)))))

(define (make-random-string-generator k str)
  (%srfi194-check-exact-int "make-random-string-generator" k)
  (if (<= k 0)
      (error "make-random-string-generator: expected positive exact integer k" k))
  (if (or (not (string? str)) (= (string-length str) 0))
      (error "make-random-string-generator: expected non-empty string" str))
  (let ((len-gen (make-random-integer-generator 0 k))
        (ch-gen (make-random-char-generator str)))
    (lambda ()
      (let* ((len (len-gen))
             (out (make-string len)))
        (let loop ((i 0))
          (if (< i len)
              (begin
                (string-set! out i (ch-gen))
                (loop (+ i 1)))
              out))))))

;; -----------------------------------------------------------------------
;; §3. Nonuniform Distributions (8)
;; -----------------------------------------------------------------------

(define (make-bernoulli-generator p)
  (%srfi194-check-finite-real "make-bernoulli-generator" p)
  (if (or (< p 0) (> p 1))
      (error "make-bernoulli-generator: expected 0 <= p <= 1" p))
  (let ((pf (inexact p))
        (u-gen (%srfi194-make-unit-real (current-random-source))))
    (lambda ()
      (if (< (u-gen) pf) 1 0))))

(define (%srfi194-make-binomial-btrs n p u-open)
  ;; Hoermann (1993) BTRS exact O(1) transformed rejection (n*p >= 10, p <= 0.5)
  (let* ((nf (inexact n))
         (pf (inexact p))
         (qf (- 1.0 pf))
         (spq (sqrt (* (* nf pf) qf)))
         (b (+ 1.15 (* 2.53 spq)))
         (a (+ -0.0873 (+ (* 0.0248 b) (* 0.01 pf))))
         (c (+ (* nf pf) 0.5))
         (v-r (- 0.92 (/ 4.2 b)))
         (alpha (* (+ 2.83 (/ 5.1 b)) spq))
         (l-pq (log (/ pf qf)))
         (m (floor (* (+ nf 1.0) pf)))
         (h (+ (%srfi194-log-factorial m) (%srfi194-log-factorial (- n (exact m))))))
    (lambda ()
      (let loop ()
        (let* ((u (- (u-open) 0.5))
               (v (u-open))
               (us (- 0.5 (%srfi194-abs u)))
               (kf (floor (+ (* (+ (* 2.0 (/ a us)) b) u) c)))
               (k (exact kf)))
          (cond
            ((and (>= us 0.07) (<= v v-r) (>= k 0) (<= k n))
             k)
            ((or (< k 0) (> k n))
             (loop))
            (else
             (let* ((v2 (log (* v (/ alpha (+ (/ a (* us us)) b)))))
                    (rhs (+ h (+ (* (- kf m) l-pq)
                                 (- 0.0 (+ (%srfi194-log-factorial k)
                                           (%srfi194-log-factorial (- n k))))))))
               (if (<= v2 rhs)
                   k
                   (loop))))))))))

(define (make-binomial-generator n p)
  (%srfi194-check-exact-int "make-binomial-generator" n)
  (%srfi194-check-finite-real "make-binomial-generator" p)
  (if (< n 0)
      (error "make-binomial-generator: expected non-negative exact integer n" n))
  (if (or (< p 0) (> p 1))
      (error "make-binomial-generator: expected 0 <= p <= 1" p))
  (cond
    ((or (= n 0) (= p 0))
     (lambda () 0))
    ((= p 1)
     (lambda () n))
    ((> p 0.5)
     (let ((inner (make-binomial-generator n (- 1.0 (inexact p)))))
       (lambda () (- n (inner)))))
    (else
     (let ((pf (inexact p))
           (u-open (%srfi194-make-unit-open-real (current-random-source))))
       (if (< (* (inexact n) pf) 10.0)
           ;; Devroye First Waiting Time exact generator for small n*p
           (let ((log-q (log (- 1.0 pf))))
             (lambda ()
               (let loop ((x 0) (s 0))
                 (let* ((g (exact (floor (/ (log (u-open)) log-q))))
                        (s2 (+ s (+ g 1))))
                   (if (> s2 n)
                       x
                       (loop (+ x 1) s2))))))
           (%srfi194-make-binomial-btrs n pf u-open))))))

(define (make-categorical-generator weight-vec)
  (if (or (not (vector? weight-vec)) (= (vector-length weight-vec) 0))
      (error "make-categorical-generator: expected non-empty weight vector" weight-vec))
  (let* ((len (vector-length weight-vec))
         (cdf (make-vector len)))
    (let ((total
           (let loop ((i 0) (acc 0.0))
             (if (< i len)
                 (let ((w (vector-ref weight-vec i)))
                   (if (or (not (%srfi194-finite-real? w)) (< w 0))
                       (error "make-categorical-generator: expected non-negative finite weight" w))
                   (let ((next (+ acc (inexact w))))
                     (vector-set! cdf i next)
                     (loop (+ i 1) next)))
                 acc))))
      (if (<= total 0.0)
          (error "make-categorical-generator: weight sum must be positive" weight-vec))
      (let ((u-gen (%srfi194-make-unit-real (current-random-source))))
        (lambda ()
          (let ((target (* (u-gen) total)))
            ;; Binary search for smallest index i with target < cdf[i]
            (let bsearch ((lo 0) (hi (- len 1)))
              (if (>= lo hi)
                  lo
                  (let ((mid (quotient (+ lo hi) 2)))
                    (if (< target (vector-ref cdf mid))
                        (bsearch lo mid)
                        (bsearch (+ mid 1) hi)))))))))))

(define (%srfi194-make-normal-core mean deviation)
  (%srfi194-check-finite-real "make-normal-generator" mean)
  (%srfi194-check-finite-real "make-normal-generator" deviation)
  (if (< deviation 0)
      (error "make-normal-generator: expected non-negative deviation" deviation))
  (let ((mf (inexact mean))
        (df (inexact deviation)))
    (if (= df 0.0)
        (lambda () mf)
        (let ((u-open (%srfi194-make-unit-open-real (current-random-source)))
              (cache (cons #f 0.0)))
          (lambda ()
            (if (car cache)
                (let ((z (cdr cache)))
                  (set-car! cache #f)
                  (+ mf (* df z)))
                (let loop ()
                  (let* ((u (- (* 2.0 (u-open)) 1.0))
                         (v (- (* 2.0 (u-open)) 1.0))
                         (s (+ (* u u) (* v v))))
                    (if (or (= s 0.0) (>= s 1.0))
                        (loop)
                        (let ((mul (sqrt (/ (* -2.0 (log s)) s))))
                          (set-car! cache #t)
                          (set-cdr! cache (* v mul))
                          (+ mf (* df (* u mul)))))))))))))

(define make-normal-generator
  (case-lambda
    (() (%srfi194-make-normal-core 0.0 1.0))
    ((mean) (%srfi194-make-normal-core mean 1.0))
    ((mean deviation) (%srfi194-make-normal-core mean deviation))))

(define (make-exponential-generator mean)
  (%srfi194-check-finite-real "make-exponential-generator" mean)
  (if (<= mean 0)
      (error "make-exponential-generator: expected positive mean" mean))
  (let ((mf (inexact mean))
        (u-open (%srfi194-make-unit-open-real (current-random-source))))
    (lambda ()
      (- 0.0 (* mf (log (u-open)))))))

(define (make-geometric-generator p)
  (%srfi194-check-finite-real "make-geometric-generator" p)
  (if (or (<= p 0) (> p 1))
      (error "make-geometric-generator: expected 0 < p <= 1" p))
  (if (= p 1)
      (lambda () 1)
      (let ((inv-log-q (/ 1.0 (log (- 1.0 (inexact p)))))
            (u-open (%srfi194-make-unit-open-real (current-random-source))))
        (lambda ()
          (+ 1 (exact (floor (* (log (u-open)) inv-log-q))))))))

(define (%srfi194-make-poisson-ptrs lam u-open)
  ;; Hoermann (1993) PTRS transformed rejection for lam >= 10
  (let* ((slam (sqrt lam))
         (b (+ 0.931 (* 2.53 slam)))
         (a (+ -0.059 (* 0.02483 b)))
         (inv-alpha (+ 1.1239 (/ 1.1328 (- b 3.4))))
         (v-r (- 0.9277 (/ 3.6224 (- b 2.0))))
         (log-lam (log lam)))
    (lambda ()
      (let loop ()
        (let* ((u (- (u-open) 0.5))
               (v (u-open))
               (us (- 0.5 (%srfi194-abs u)))
               (kf (floor (+ (* (+ (* 2.0 (/ a us)) b) u) (+ lam 0.43))))
               (k (exact kf)))
          (cond
            ((and (>= us 0.07) (<= v v-r) (>= k 0))
             k)
            ((or (< k 0) (and (< us 0.013) (> v us)))
             (loop))
            (else
             (let ((lhs (+ (log v) (+ (log inv-alpha) (log (+ (/ a (* us us)) b)))))
                   (rhs (+ (- 0.0 lam) (- (* kf log-lam) (%srfi194-log-factorial k)))))
               (if (<= lhs rhs)
                   k
                   (loop))))))))))

(define (make-poisson-generator L)
  (%srfi194-check-finite-real "make-poisson-generator" L)
  (if (<= L 0)
      (error "make-poisson-generator: expected positive parameter L" L))
  (let ((lam (inexact L))
        (u-open (%srfi194-make-unit-open-real (current-random-source))))
    (if (< lam 10.0)
        (let ((threshold (exp (- 0.0 lam))))
          (lambda ()
            (let loop ((k 0) (prod 1.0))
              (let ((p2 (* prod (u-open))))
                (if (> p2 threshold)
                    (loop (+ k 1) p2)
                    k)))))
        (%srfi194-make-poisson-ptrs lam u-open))))

(define (%srfi194-make-zipf-core N s q)
  ;; Hoermann-Derflinger (1996) ZRI rejection-inversion for all N >= 1, s >= 0, q > -1
  (%srfi194-check-exact-int "make-zipf-generator" N)
  (%srfi194-check-finite-real "make-zipf-generator" s)
  (%srfi194-check-finite-real "make-zipf-generator" q)
  (if (< N 1)
      (error "make-zipf-generator: expected exact integer N >= 1" N))
  (if (< s 0)
      (error "make-zipf-generator: expected s >= 0" s))
  (if (<= q -1.0)
      (error "make-zipf-generator: expected q > -1" q))
  (cond
    ((= N 1)
     (lambda () 1))
    ((= s 0)
     (make-random-integer-generator 1 (+ N 1)))
    (else
     (let* ((nf (inexact N))
            (sf (inexact s))
            (qf (inexact q))
            (one-minus-s (- 1.0 sf))
            (near-one? (< (%srfi194-abs one-minus-s) 1.0e-5))
            (H (lambda (x)
                 (if near-one?
                     (log (+ x qf))
                     (/ (- (expt (+ x qf) one-minus-s) 1.0) one-minus-s))))
            (H-inv (lambda (y)
                     (if near-one?
                         (- (exp y) qf)
                         (- (expt (+ 1.0 (* one-minus-s y)) (/ 1.0 one-minus-s)) qf))))
            (h (lambda (x)
                 (expt (+ x qf) (- 0.0 sf))))
            (u-open (%srfi194-make-unit-open-real (current-random-source)))
            (h-1 (h 1.0))
            (u-lo (- (H 1.5) h-1))
            (u-hi (H (+ nf 0.5)))
            (u-span (- u-hi u-lo)))
       ;; Hoermann-Derflinger ZRI with strictly increasing antiderivative H:
       ;;   u in (H(1.5) - h(1), H(N + 0.5))
       ;;   For u in (H(1.5) - h(1), H(1.5)), accept k = 1 immediately (no H-inv needed,
       ;;   preventing non-positive base when q < 0 or large s!).
       ;;   For u in [H(1.5), H(N + 0.5)), x = H-inv(u) >= 1.5, k = floor(x + 0.5) in [2, N].
       ;;   Accept k when k <= x (equivalently x - k >= 0) or u > H(k + 0.5) - h(k).
       (let ((H-1.5 (H 1.5)))
         (lambda ()
           (let loop ()
             (let ((u (+ u-lo (* (u-open) u-span))))
               (if (< u H-1.5)
                   1
                   (let* ((x (H-inv u))
                          (kf (floor (+ x 0.5)))
                          (k (exact kf)))
                     (cond
                       ((> k N)
                        (loop))
                       ((<= kf x)
                        k)
                       ((> u (- (H (+ kf 0.5)) (h kf)))
                        k)
                       (else
                        (loop)))))))))))))

(define make-zipf-generator
  (case-lambda
    ((N) (%srfi194-make-zipf-core N 1.0 0.0))
    ((N s) (%srfi194-make-zipf-core N s 0.0))
    ((N s q) (%srfi194-make-zipf-core N s q))))

;; -----------------------------------------------------------------------
;; §4. Geometric / Spatial Distributions (3)
;; -----------------------------------------------------------------------

(define (make-sphere-generator n)
  (%srfi194-check-exact-int "make-sphere-generator" n)
  (if (< n 0)
      (error "make-sphere-generator: expected non-negative exact integer n" n))
  (if (= n 0)
      (let ((b-gen (make-random-boolean-generator)))
        (lambda ()
          (vector (if (b-gen) 1.0 -1.0))))
      (let ((d (+ n 1))
            (n-gen (make-normal-generator 0.0 1.0)))
        (lambda ()
          (let loop ()
            (let ((v (make-vector d)))
              (let ((norm2
                     (let fill ((i 0) (acc 0.0))
                       (if (< i d)
                           (let ((x (n-gen)))
                             (vector-set! v i x)
                             (fill (+ i 1) (+ acc (* x x))))
                           acc))))
                (if (= norm2 0.0)
                    (loop)
                    (let ((inv-norm (/ 1.0 (sqrt norm2))))
                      (let scale ((i 0))
                        (if (< i d)
                            (begin
                              (vector-set! v i (* (vector-ref v i) inv-norm))
                              (scale (+ i 1)))
                            v)))))))))))

(define (make-ellipsoid-generator axes)
  (%srfi194-check-positive-real-vector "make-ellipsoid-generator" axes)
  (let* ((d (vector-length axes))
         (a-copy (make-vector d))
         (a-min (let loop ((i 1) (m (inexact (vector-ref axes 0))))
                  (if (< i d)
                      (let ((ai (inexact (vector-ref axes i))))
                        (loop (+ i 1) (if (< ai m) ai m)))
                      m)))
         (sphere-gen (make-sphere-generator (- d 1)))
         (u-gen (%srfi194-make-unit-real (current-random-source))))
    (let copy-loop ((i 0))
      (if (< i d)
          (begin
            (vector-set! a-copy i (inexact (vector-ref axes i)))
            (copy-loop (+ i 1)))))
    (lambda ()
      (let loop ()
        (let* ((pt (sphere-gen))
               (w2 (let wloop ((i 0) (acc 0.0))
                     (if (< i d)
                         (let ((q (/ (vector-ref pt i) (vector-ref a-copy i))))
                           (wloop (+ i 1) (+ acc (* q q))))
                         acc)))
               (prob (* a-min (sqrt w2))))
          (if (<= (u-gen) prob)
              (let out-loop ((i 0))
                (if (< i d)
                    (begin
                      (vector-set! pt i (* (vector-ref pt i) (vector-ref a-copy i)))
                      (out-loop (+ i 1)))
                    pt))
              (loop)))))))

(define (make-ball-generator dimensions)
  (cond
    ((%srfi194-exact-int? dimensions)
     (if (<= dimensions 0)
         (error "make-ball-generator: expected positive exact integer dimension" dimensions))
     (let ((d dimensions)
           (inv-d (/ 1.0 (inexact dimensions)))
           (sphere-gen (make-sphere-generator (- dimensions 1)))
           (u-open (%srfi194-make-unit-open-real (current-random-source))))
       (lambda ()
         (let ((pt (sphere-gen))
               (r (expt (u-open) inv-d)))
           (let scale ((i 0))
             (if (< i d)
                 (begin
                   (vector-set! pt i (* (vector-ref pt i) r))
                   (scale (+ i 1)))
                 pt))))))
    ((vector? dimensions)
     (%srfi194-check-positive-real-vector "make-ball-generator" dimensions)
     (let* ((d (vector-length dimensions))
            (inv-d (/ 1.0 (inexact d)))
            (a-copy (make-vector d))
            (sphere-gen (make-sphere-generator (- d 1)))
            (u-open (%srfi194-make-unit-open-real (current-random-source))))
       (let copy-loop ((i 0))
         (if (< i d)
             (begin
               (vector-set! a-copy i (inexact (vector-ref dimensions i)))
               (copy-loop (+ i 1)))))
       (lambda ()
         (let ((pt (sphere-gen))
               (r (expt (u-open) inv-d)))
           (let scale ((i 0))
             (if (< i d)
                 (begin
                   (vector-set! pt i (* (* (vector-ref pt i) r) (vector-ref a-copy i)))
                   (scale (+ i 1)))
                 pt))))))
    (else
     (error "make-ball-generator: expected positive exact integer or positive real vector" dimensions))))

;; -----------------------------------------------------------------------
;; §5. Generator Operations (1)
;; -----------------------------------------------------------------------

(define (gsampling . gens)
  (let check ((xs gens))
    (if (pair? xs)
        (begin
          (if (not (procedure? (car xs)))
              (error "gsampling: expected generator procedure" (car xs)))
          (check (cdr xs)))))
  (let* ((n (length gens))
         (pool (list->vector gens))
         (cnt-box (cons n '()))
         (ri (random-source-make-integers (current-random-source))))
    (lambda ()
      (let loop ()
        (let ((cnt (car cnt-box)))
          (if (= cnt 0)
              (eof-object)
              (let* ((idx (ri cnt))
                     (val ((vector-ref pool idx))))
                (if (eof-object? val)
                    (let ((last-idx (- cnt 1)))
                      (if (< idx last-idx)
                          (vector-set! pool idx (vector-ref pool last-idx)))
                      (set-car! cnt-box last-idx)
                      (loop))
                    val))))))))
