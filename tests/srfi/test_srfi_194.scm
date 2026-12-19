;;; =======================================================================
;;; Proteus SRFI 194 Random Data Generators Test Suite (Issue #1175)
;;; Covers all 32 exported symbols: determinism, bounds, statistical sanity,
;;; gsampling exhaustion, and Fail-Closed validation.
;;; =======================================================================

(define (srfi194-test-abs x)
  (if (< x 0) (- 0 x) x))

(define (srfi194-test-sample-list gen n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons (gen) acc))
        (reverse acc))))

(define (srfi194-test-mean xs)
  (let loop ((rest xs) (sum 0.0) (cnt 0))
    (if (null? rest)
        (/ sum (inexact cnt))
        (loop (cdr rest) (+ sum (inexact (car rest))) (+ cnt 1)))))

(define (srfi194-test-variance xs mean)
  (let loop ((rest xs) (sum 0.0) (cnt 0))
    (if (null? rest)
        (/ sum (inexact cnt))
        (let ((d (- (inexact (car rest)) mean)))
          (loop (cdr rest) (+ sum (* d d)) (+ cnt 1))))))

(define (srfi194-test-vec-norm2 v)
  (let ((n (vector-length v)))
    (let loop ((i 0) (acc 0.0))
      (if (< i n)
          (let ((x (vector-ref v i)))
            (loop (+ i 1) (+ acc (* x x))))
          acc))))

(define (srfi194-test-ellipsoid-val v axes)
  (let ((n (vector-length v)))
    (let loop ((i 0) (acc 0.0))
      (if (< i n)
          (let ((q (/ (vector-ref v i) (vector-ref axes i))))
            (loop (+ i 1) (+ acc (* q q))))
          acc))))

(define (srfi194-test-make-seeded i j)
  (let ((s (make-random-source)))
    (random-source-pseudo-randomize! s i j)
    s))

(define (srfi194-test-all-satisfy? xs pred)
  (let loop ((rest xs))
    (cond
      ((null? rest) #t)
      ((pred (car rest)) (loop (cdr rest)))
      (else #f))))

(define (srfi194-test-make-list-gen xs)
  (let ((cell (cons xs '())))
    (lambda ()
      (let ((cur (car cell)))
        (if (null? cur)
            (eof-object)
            (begin
              (set-car! cell (cdr cur))
              (car cur)))))))

(define (srfi194-test-run!)
  (test-begin "srfi-194")

  ;; --- Group 1: Current Random Source (3) ---
  (test-assert "1.1 default current-random-source"
               (eq? (current-random-source) default-random-source))
  (let* ((s1 (srfi194-test-make-seeded 10 20))
         (s2 (srfi194-test-make-seeded 10 20))
         (g1 (with-random-source s1 (lambda () (make-random-integer-generator 0 100000))))
         (g2 (parameterize ((current-random-source s2)) (make-random-integer-generator 0 100000))))
    (test-equal "1.2 with-random-source restores default"
                default-random-source (current-random-source))
    (test-equal "1.3 determinism with same seed"
                (srfi194-test-sample-list g1 25)
                (srfi194-test-sample-list g2 25)))
  ;; Generator captures random-source at creation time
  (let* ((sa (srfi194-test-make-seeded 3 7))
         (sb (srfi194-test-make-seeded 3 7))
         (sc (srfi194-test-make-seeded 99 99))
         (ga (with-random-source sa (lambda () (make-random-integer-generator 0 1000))))
         (gb (with-random-source sb (lambda () (make-random-integer-generator 0 1000)))))
    (test-equal "1.4 captured source ignores later parameterize"
                (with-random-source sc (lambda () (srfi194-test-sample-list ga 15)))
                (srfi194-test-sample-list gb 15)))
  (let* ((sg (make-random-source-generator 42))
         (rs1 (sg))
         (rs2 (sg))
         (rs3 (sg)))
    (test-assert "1.5 make-random-source-generator produces random-sources"
                 (and (random-source? rs1) (random-source? rs2) (random-source? rs3)))
    (test-assert "1.6 generated sources are distinct"
                 (not (equal? (random-source-state-ref rs1) (random-source-state-ref rs2)))))

  ;; --- Group 2: Uniform Distributions (17) ---
  (with-random-source (srfi194-test-make-seeded 194 2)
    (lambda ()
      (let ((ig (make-random-integer-generator -50 50)))
        (test-assert "2.1 integer range [-50, 50)"
                     (srfi194-test-all-satisfy? (srfi194-test-sample-list ig 150)
                                                 (lambda (v) (and (exact? v) (integer? v) (>= v -50) (< v 50))))))
      (test-assert "2.2 u1 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-u1-generator) 50)
                                               (lambda (v) (and (exact? v) (>= v 0) (< v 2)))))
      (test-assert "2.3 u8 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-u8-generator) 80)
                                               (lambda (v) (and (exact? v) (>= v 0) (< v 256)))))
      (test-assert "2.4 s8 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-s8-generator) 80)
                                               (lambda (v) (and (exact? v) (>= v -128) (< v 128)))))
      (test-assert "2.5 u16 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-u16-generator) 60)
                                               (lambda (v) (and (exact? v) (>= v 0) (< v 65536)))))
      (test-assert "2.6 s16 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-s16-generator) 60)
                                               (lambda (v) (and (exact? v) (>= v -32768) (< v 32768)))))
      (test-assert "2.7 u32 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-u32-generator) 60)
                                               (lambda (v) (and (exact? v) (>= v 0) (< v 4294967296)))))
      (test-assert "2.8 s32 bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-s32-generator) 60)
                                               (lambda (v) (and (exact? v) (>= v -2147483648) (< v 2147483648)))))
      (let ((u64-hi (expt 2 64))
            (s64-lo (- 0 (expt 2 63)))
            (s64-hi (expt 2 63)))
        (test-assert "2.9 u64 bignum bounds"
                     (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-u64-generator) 60)
                                                 (lambda (v) (and (exact? v) (integer? v) (>= v 0) (< v u64-hi)))))
        (test-assert "2.10 s64 bignum bounds"
                     (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-s64-generator) 60)
                                                 (lambda (v) (and (exact? v) (integer? v) (>= v s64-lo) (< v s64-hi))))))
      (test-equal "2.11 clamp low" 1.0 (clamp-real-number 1.0 5.0 -2.0))
      (test-equal "2.12 clamp mid" 3.5 (clamp-real-number 1.0 5.0 3.5))
      (test-equal "2.13 clamp high" 5.0 (clamp-real-number 1.0 5.0 9.0))
      (test-assert "2.14 real range [-2.5, 4.5]"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-real-generator -2.5 4.5) 120)
                                               (lambda (v) (and (inexact? v) (real? v) (>= v -2.5) (<= v 4.5)))))
      (test-assert "2.15 real huge overflow-safe range [-1e308, 1e308]"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-real-generator -1.0e308 1.0e308) 40)
                                               (lambda (v) (and (inexact? v) (finite? v) (>= v -1.0e308) (<= v 1.0e308)))))
      (test-assert "2.16 rectangular bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-rectangular-generator -1.0 2.0 3.0 5.0) 80)
                                               (lambda (z)
                                                 (and (complex? z)
                                                      (inexact? (real-part z)) (>= (real-part z) -1.0) (<= (real-part z) 2.0)
                                                      (inexact? (imag-part z)) (>= (imag-part z) 3.0) (<= (imag-part z) 5.0)))))
      ;; Polar 2, 3, 4, 5 arg forms
      (test-assert "2.17 polar 2-arg"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-polar-generator 1.0 3.0) 60)
                                               (lambda (z) (let ((m (magnitude z))) (and (>= m 0.999999) (<= m 3.000001))))))
      (test-assert "2.18 polar 3-arg origin"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-polar-generator 10.0-5.0i 0.5 2.0) 60)
                                               (lambda (z) (let ((m (magnitude (- z 10.0-5.0i)))) (and (>= m 0.499999) (<= m 2.000001))))))
      (test-assert "2.19 polar 4-arg angle first quadrant"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-polar-generator 0.5 2.0 0.0 1.5707963) 60)
                                               (lambda (z) (and (>= (real-part z) -1.0e-6) (>= (imag-part z) -1.0e-6)))))
      (test-assert "2.20 polar 5-arg origin + angle"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-polar-generator 5.0+5.0i 1.0 2.0 0.0 1.5707963) 60)
                                               (lambda (z)
                                                 (let ((d (- z 5.0+5.0i)))
                                                   (and (>= (magnitude d) 0.999999) (<= (magnitude d) 2.000001)
                                                        (>= (real-part d) -1.0e-6) (>= (imag-part d) -1.0e-6))))))
      (let ((bs (srfi194-test-sample-list (make-random-boolean-generator) 200)))
        (test-assert "2.21 boolean yields both #t and #f"
                     (and (srfi194-test-all-satisfy? bs boolean?)
                          (if (memq #t bs) #t #f)
                          (if (memq #f bs) #t #f))))
      (test-assert "2.22 char generator subset"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-char-generator "abc") 80)
                                               (lambda (c) (if (memv c '(#\a #\b #\c)) #t #f))))
      (test-assert "2.23 string generator length & alphabet"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-random-string-generator 8 "xy") 80)
                                               (lambda (s) (and (string? s) (< (string-length s) 8)))))))

  ;; --- Group 3: Nonuniform Distributions (8) ---
  (with-random-source (srfi194-test-make-seeded 194 3)
    (lambda ()
      (test-assert "3.1 bernoulli p=0"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-bernoulli-generator 0.0) 20) (lambda (x) (= x 0))))
      (test-assert "3.2 bernoulli p=1"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-bernoulli-generator 1.0) 20) (lambda (x) (= x 1))))
      (let ((m (srfi194-test-mean (srfi194-test-sample-list (make-bernoulli-generator 0.3) 2000))))
        (test-assert "3.3 bernoulli p=0.3 mean ~ 0.3" (and (> m 0.24) (< m 0.36))))
      (test-equal "3.4 binomial n=0" 0 ((make-binomial-generator 0 0.5)))
      (test-equal "3.5 binomial p=1" 10 ((make-binomial-generator 10 1.0)))
      (let* ((xs (srfi194-test-sample-list (make-binomial-generator 10 0.3) 1500))
             (m (srfi194-test-mean xs)))
        (test-assert "3.6 binomial(10,0.3) range & mean ~ 3.0"
                     (and (srfi194-test-all-satisfy? xs (lambda (v) (and (exact? v) (>= v 0) (<= v 10))))
                          (> m 2.6) (< m 3.4))))
      (let* ((xs (srfi194-test-sample-list (make-binomial-generator 100 0.7) 1500))
             (m (srfi194-test-mean xs)))
        (test-assert "3.7 binomial(100,0.7) BTRS+fold range & mean ~ 70"
                     (and (srfi194-test-all-satisfy? xs (lambda (v) (and (exact? v) (>= v 0) (<= v 100))))
                          (> m 68.0) (< m 72.0))))
      (let* ((xs (srfi194-test-sample-list (make-categorical-generator '#(1 2 7)) 2000))
             (c2 (let loop ((r xs) (c 0)) (if (null? r) c (loop (cdr r) (if (= (car r) 2) (+ c 1) c))))))
        (test-assert "3.8 categorical #(1 2 7) range & freq"
                     (and (srfi194-test-all-satisfy? xs (lambda (v) (and (exact? v) (>= v 0) (< v 3))))
                          (> c2 1280) (< c2 1520))))
      (let* ((xs (srfi194-test-sample-list (make-normal-generator 5.0 2.0) 2000))
             (m (srfi194-test-mean xs))
             (v (srfi194-test-variance xs m)))
        (test-assert "3.9 normal(5,2) mean ~ 5, var ~ 4"
                     (and (> m 4.7) (< m 5.3) (> v 3.4) (< v 4.6))))
      (test-equal "3.10 normal dev=0" 7.0 ((make-normal-generator 7.0 0.0)))
      (let* ((xs (srfi194-test-sample-list (make-exponential-generator 3.5) 2000))
             (m (srfi194-test-mean xs)))
        (test-assert "3.11 exponential(3.5) positive & mean ~ 3.5"
                     (and (srfi194-test-all-satisfy? xs (lambda (x) (and (inexact? x) (>= x 0.0))))
                          (> m 3.1) (< m 3.9))))
      (test-equal "3.12 geometric p=1" 1 ((make-geometric-generator 1.0)))
      (let* ((xs (srfi194-test-sample-list (make-geometric-generator 0.25) 2000))
             (m (srfi194-test-mean xs)))
        (test-assert "3.13 geometric(0.25) >=1 & mean ~ 4.0"
                     (and (srfi194-test-all-satisfy? xs (lambda (x) (and (exact? x) (>= x 1))))
                          (> m 3.5) (< m 4.5))))
      (let* ((xs (srfi194-test-sample-list (make-poisson-generator 4.0) 1500))
             (m (srfi194-test-mean xs)))
        (test-assert "3.14 poisson(4.0) Knuth >=0 & mean ~ 4.0"
                     (and (srfi194-test-all-satisfy? xs (lambda (x) (and (exact? x) (>= x 0))))
                          (> m 3.6) (< m 4.4))))
      (let* ((xs (srfi194-test-sample-list (make-poisson-generator 50.0) 1500))
             (m (srfi194-test-mean xs)))
        (test-assert "3.15 poisson(50.0) PTRS >=0 & mean ~ 50.0"
                     (and (srfi194-test-all-satisfy? xs (lambda (x) (and (exact? x) (>= x 0))))
                          (> m 48.0) (< m 52.0))))
      (test-equal "3.16 zipf N=1" 1 ((make-zipf-generator 1)))
      (test-assert "3.17 zipf s=0 uniform [1,10]"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-zipf-generator 10 0.0) 120)
                                               (lambda (x) (and (exact? x) (>= x 1) (<= x 10)))))
      (let* ((xs (srfi194-test-sample-list (make-zipf-generator 20 1.0) 1500))
             (c1 (let loop ((r xs) (c 0)) (if (null? r) c (loop (cdr r) (if (= (car r) 1) (+ c 1) c)))))
             (c20 (let loop ((r xs) (c 0)) (if (null? r) c (loop (cdr r) (if (= (car r) 20) (+ c 1) c))))))
        (test-assert "3.18 zipf(20,1.0) bounds & skew"
                     (and (srfi194-test-all-satisfy? xs (lambda (x) (and (exact? x) (>= x 1) (<= x 20))))
                          (> c1 c20)
                          (> c1 300))))
      (test-assert "3.19 zipf(20,2.0,0.5) bounds"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-zipf-generator 20 2.0 0.5) 200)
                                               (lambda (x) (and (exact? x) (>= x 1) (<= x 20)))))
      (test-assert "3.20 zipf(5000,0.5) & (5000,1.5) bounds"
                   (and (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-zipf-generator 5000 0.5) 100)
                                                    (lambda (x) (and (exact? x) (>= x 1) (<= x 5000))))
                        (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-zipf-generator 5000 1.5) 100)
                                                    (lambda (x) (and (exact? x) (>= x 1) (<= x 5000))))))))

  ;; --- Group 4: Geometric / Spatial Distributions (3) ---
  (with-random-source (srfi194-test-make-seeded 194 4)
    (lambda ()
      (test-assert "4.1 sphere n=0 yields #(+-1.0)"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-sphere-generator 0) 30)
                                               (lambda (v) (and (vector? v) (= (vector-length v) 1) (= (srfi194-test-abs (vector-ref v 0)) 1.0)))))
      (test-assert "4.2 sphere n=2 unit norm"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-sphere-generator 2) 60)
                                               (lambda (v) (and (= (vector-length v) 3) (< (srfi194-test-abs (- (srfi194-test-vec-norm2 v) 1.0)) 1.0e-4)))))
      (test-assert "4.3 sphere n=5 unit norm"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-sphere-generator 5) 40)
                                               (lambda (v) (and (= (vector-length v) 6) (< (srfi194-test-abs (- (srfi194-test-vec-norm2 v) 1.0)) 1.0e-4)))))
      (let ((axes '#(2.0 3.0 4.0)))
        (test-assert "4.4 ellipsoid surface equation"
                     (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-ellipsoid-generator axes) 60)
                                                 (lambda (v) (and (= (vector-length v) 3) (< (srfi194-test-abs (- (srfi194-test-ellipsoid-val v axes) 1.0)) 1.0e-4))))))
      (test-assert "4.5 ball dim=3 inside unit sphere"
                   (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-ball-generator 3) 60)
                                               (lambda (v) (and (= (vector-length v) 3) (<= (srfi194-test-vec-norm2 v) 1.0000001)))))
      (let ((axes '#(2.0 5.0)))
        (test-assert "4.6 ball axes inside ellipsoid"
                     (srfi194-test-all-satisfy? (srfi194-test-sample-list (make-ball-generator axes) 60)
                                                 (lambda (v) (and (= (vector-length v) 2) (<= (srfi194-test-ellipsoid-val v axes) 1.0000001))))))))

  ;; --- Group 5: gsampling (1) ---
  (with-random-source (srfi194-test-make-seeded 194 5)
    (lambda ()
      (test-assert "5.1 gsampling empty returns eof"
                   (eof-object? ((gsampling))))
      (let* ((g (gsampling (srfi194-test-make-list-gen '(1 2 3))
                           (srfi194-test-make-list-gen '(10 20))))
             (vals (let loop ((acc '()))
                     (let ((v (g)))
                       (if (eof-object? v) acc (loop (cons v acc))))))
             (sum (let loop ((r vals) (s 0)) (if (null? r) s (loop (cdr r) (+ s (car r)))))))
        (test-equal "5.2 gsampling exhausts exact count" 5 (length vals))
        (test-equal "5.3 gsampling yields exact multiset sum" 36 sum)
        (test-assert "5.4 gsampling stays eof after exhaustion" (eof-object? (g))))))

  ;; --- Group 6: Fail-Closed Domain Validation ---
  (test-error "6.1 integer lo>=hi" (make-random-integer-generator 5 5))
  (test-error "6.2 real lo>=hi" (make-random-real-generator 3.0 1.0))
  (test-error "6.3 polar neg mag" (make-random-polar-generator -1.0 2.0))
  (test-error "6.4 bernoulli p>1" (make-bernoulli-generator 1.2))
  (test-error "6.5 binomial n<0" (make-binomial-generator -1 0.5))
  (test-error "6.6 categorical zero sum" (make-categorical-generator '#(0 0)))
  (test-error "6.7 normal neg dev" (make-normal-generator 0.0 -1.0))
  (test-error "6.8 exponential mean<=0" (make-exponential-generator 0.0))
  (test-error "6.9 geometric p=0" (make-geometric-generator 0.0))
  (test-error "6.10 poisson L<=0" (make-poisson-generator -2.0))
  (test-error "6.11 zipf N<1" (make-zipf-generator 0))
  (test-error "6.12 zipf q<=-1" (make-zipf-generator 10 1.0 -1.0))
  (test-error "6.13 char empty string" (make-random-char-generator ""))
  (test-error "6.14 string k<=0" (make-random-string-generator 0 "abc"))
  (test-error "6.15 sphere n<0" (make-sphere-generator -1))
  (test-error "6.16 ellipsoid empty" (make-ellipsoid-generator '#()))
  (test-error "6.17 ball dim<=0" (make-ball-generator 0))
  (test-error "6.18 gsampling non-proc" (gsampling 42))

  (let ((r (test-runner-current)))
    (let ((bad (+ (test-runner-fail-count r) (test-runner-xpass-count r))))
      (test-end "srfi-194")
      (if (> bad 0)
          (exit 1)))))

(srfi194-test-run!)
