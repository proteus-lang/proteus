;;; =======================================================================
;;; Proteus Benchmark Statistical Regression Core (R7RS / Proteus Scheme)
;;; Zero-dependency Welch's t-test, Lanczos lgamma, Lentz continued-fraction
;;; incomplete beta, JSON baseline verifier, and Markdown/JSON reporter.
;;; Conforms to Issue #1107, Issue #1096, Issue #623, and DSN-33.
;;; Requires: -l lib/core/json.scm
;;; =======================================================================

(define *default-p-value* 1/20)
(define *max-file-size-bytes* 5242880) ; 5 MiB DoS limit (CWE-400)

;; S = 10^12 fixed-point integer constants (avoids 10^6 flonum underflow)
(define *fp-scale* 1000000000000)
(define *fp-scale2* 1000000000000000000000000)
(define *fp-half* 500000000000)
(define *fp-ln2* 693147180560)
(define *fp-sqrt2* 1414213562373)
(define *fp-inv-sqrt2* 707106781187)
(define *fp-log-sqrt-2pi* 918938533205)
(define *fp-two-over-sqrt-pi* 1128379167096)
(define *fp-inv-sqrt-pi* 564189583548)
(define *lanczos-p*
  (vector 999999999999
          676520368121885
          -1259139216722403
          771323428777653
          -176615029162141
          12507343278687
          -138571095266
          9984370
          150563))

;; -----------------------------------------------------------------------
;; §1. Security & Path / JSON Helpers (CWE-22, CWE-73, CWE-400, CWE-20)
;; -----------------------------------------------------------------------

(define (string-prefix-ci? prefix str)
  (let ((plen (string-length prefix))
        (slen (string-length str)))
    (and (<= plen slen)
         (string=? prefix (substring str 0 plen)))))

(define (string-contains-char? str ch)
  (let ((n (string-length str)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((char=? (string-ref str i) ch) #t)
        (else (loop (+ i 1)))))))

(define (path-has-dotdot-or-ctrl? path)
  (let ((n (string-length path)))
    (let ((ctrl?
           (let loop ((i 0))
             (cond
               ((>= i n) #f)
               ((< (char->integer (string-ref path i)) 32) #t)
               (else (loop (+ i 1)))))))
      (if ctrl?
          #t
          (let seg-loop ((i 0))
            (if (>= i n)
                #f
                (let ((slash
                       (let find-slash ((j i))
                         (cond
                           ((>= j n) j)
                           ((or (char=? (string-ref path j) #\/)
                                (char=? (string-ref path j) #\\)) j)
                           (else (find-slash (+ j 1)))))))
                  (let ((seg (substring path i slash)))
                    (if (string=? seg "..")
                        #t
                        (seg-loop (+ slash 1)))))))))))

(define (get-repo-root-dir)
  (let ((r (get-environment-variable "PROTEUS_ROOT_DIR")))
    (if (and r (> (string-length r) 0))
        r
        (let ((pwd (get-environment-variable "PWD")))
          (if (and pwd (> (string-length pwd) 0))
              pwd
              #f)))))

(define (safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (not (path-has-dotdot-or-ctrl? path))
       (let ((ch0 (string-ref path 0)))
         (if (or (char=? ch0 #\/) (char=? ch0 #\\))
             (or (string-prefix-ci? "/tmp/" path)
                 (let ((root (get-repo-root-dir)))
                   (and root
                        (or (string=? path root)
                            (string-prefix-ci? (string-append root "/") path)))))
             #t))))

(define (validate-safe-path path)
  (if (safe-path? path)
      path
      (error "Security Alert: Path traverses outside repository root (CWE-22)" path)))

(define (path-basename path)
  (let ((n (string-length path)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) path)
        ((or (char=? (string-ref path i) #\/)
             (char=? (string-ref path i) #\\))
         (substring path (+ i 1) n))
        (else (loop (- i 1)))))))

(define (read-file-bounded path max-chars)
  (if (not (file-exists? path))
      (error "File not found" path))
  (let ((p (open-input-file path)))
    (let loop ((chunks '()) (buf '()) (buf-len 0) (total 0))
      (let ((ch (read-char p)))
        (cond
          ((eof-object? ch)
           (close-input-port p)
           (let ((tail (list->string (reverse buf))))
             (apply string-append (reverse (cons tail chunks)))))
          ((>= total max-chars)
           (close-input-port p)
           (error "File size exceeds limit (CWE-400)" path))
          (else
           (let ((next-buf (cons ch buf))
                 (next-len (+ buf-len 1)))
             (if (>= next-len 4096)
                 (loop (cons (list->string (reverse next-buf)) chunks) '() 0 (+ total 1))
                 (loop chunks next-buf next-len (+ total 1))))))))))

(define (write-text-file path content)
  (let ((safe (validate-safe-path path)))
    (if (file-exists? safe)
        (delete-file safe))
    (let ((p (open-output-file safe)))
      (display content p)
      (close-output-port p)
      safe)))

(define (load-json-any-bounded path max-chars)
  (let* ((safe (validate-safe-path path))
         (text (read-file-bounded safe max-chars)))
    (parameterize ((json-nesting-depth-limit 64)
                   (json-number-of-character-limit max-chars))
      (call-with-port (open-input-string text) json-read))))

(define (load-json-safe-bounded path max-chars)
  (let ((val (load-json-any-bounded path max-chars)))
    (if (or (null? val) (and (pair? val) (pair? (car val))))
        val
        (error "Expected JSON object" path))))

(define (load-json-safe path)
  (load-json-safe-bounded path *max-file-size-bytes*))

(define (json-alist-ref obj key default-val)
  (if (and (pair? obj) (not (null? obj)))
      (let ((entry (assq key obj)))
        (if entry (cdr entry) default-val))
      default-val))

(define (json-get-alist obj key)
  (let ((v (json-alist-ref obj key '())))
    (if (or (null? v) (and (pair? v) (pair? (car v))))
        v
        '())))

(define (json-get-vector obj key)
  (let ((v (json-alist-ref obj key '#())))
    (if (vector? v) v '#())))

(define (json-get-string obj key default-val)
  (let ((v (json-alist-ref obj key default-val)))
    (cond
      ((string? v) v)
      ((symbol? v) (if (eq? v 'null) default-val (symbol->string v)))
      ((number? v) (number->string v))
      (else default-val))))

(define (json-get-exact-number obj key default-exact)
  (let ((v (json-alist-ref obj key #f)))
    (if (and (number? v) (real? v) (finite? v))
        (exact v)
        default-exact)))

(define (json-get-exact-int-opt obj key)
  (let ((v (json-alist-ref obj key #f)))
    (cond
      ((integer? v) (exact v))
      ((and (number? v) (real? v) (finite? v)) (truncate (exact v)))
      (else #f))))

;; -----------------------------------------------------------------------
;; §2. High-Precision S = 10^12 Fixed-Point & Exact Rational Math Core
;; -----------------------------------------------------------------------

(define (round-div a b)
  (let* ((aa (if (< b 0) (- a) a))
         (bb (if (< b 0) (- b) b)))
    (if (>= aa 0)
        (quotient (+ (* 2 aa) bb) (* 2 bb))
        (- (quotient (+ (* 2 (- aa)) bb) (* 2 bb))))))

(define (round-exact ex)
  (round-div (numerator ex) (denominator ex)))

(define (exact-from-real x)
  (if (and (number? x) (real? x) (finite? x))
      (exact x)
      (error "Expected finite real number (CWE-369)" x)))

(define (fp-from-exact ex)
  (round-exact (* ex *fp-scale*)))

(define (fp-from-real x)
  (fp-from-exact (exact-from-real x)))

(define (fp-to-exact a12)
  (/ a12 *fp-scale*))

(define (fp-to-inexact a12)
  (inexact (/ a12 *fp-scale*)))

(define (fp-mul a b)
  (round-div (* a b) *fp-scale*))

(define (fp-div a b)
  (if (= b 0)
      (error "Division by zero in fp-div (CWE-369)" a)
      (round-div (* a *fp-scale*) b)))

(define (fp-sqrt a)
  (if (< a 0)
      (error "Square root of negative number in fp-sqrt" a)
      (let-values (((s rem) (exact-integer-sqrt (* a *fp-scale*))))
        (if (> (* 2 rem) (* 2 s)) (+ s 1) s))))

(define (int-expt-2 k)
  (if (<= k 0)
      1
      (let loop ((n k) (acc 1) (base 2))
        (cond
          ((= n 0) acc)
          ((= (remainder n 2) 1)
           (loop (quotient n 2) (* acc base) (* base base)))
          (else
           (loop (quotient n 2) acc (* base base)))))))

(define (fp-exp x12)
  (let* ((k (round-div x12 *fp-ln2*))
         (r (- x12 (* k *fp-ln2*))))
    (cond
      ((< k -45) 0)
      ((> k 500) (error "Exponent overflow in fp-exp" x12))
      (else
       (let loop ((n 1) (term *fp-scale*) (sum *fp-scale*))
         (if (<= n 18)
             (let ((next-term (round-div (* term r) (* n *fp-scale*))))
               (loop (+ n 1) next-term (+ sum next-term)))
             (if (>= k 0)
                 (* sum (int-expt-2 k))
                 (round-div sum (int-expt-2 (- k))))))))))

(define (fp-log x12)
  (if (<= x12 0)
      (error "Logarithm of non-positive value in fp-log (CWE-369)" x12)
      (let* ((k-and-m
              (if (< x12 *fp-inv-sqrt2*)
                  (let loop-dn ((k 0) (p2 1))
                    (if (< (* x12 p2) *fp-inv-sqrt2*)
                        (loop-dn (- k 1) (* p2 2))
                        (cons k (* x12 p2))))
                  (let loop-up ((k 0) (p2 1))
                    (if (> x12 (* *fp-sqrt2* p2))
                        (loop-up (+ k 1) (* p2 2))
                        (cons k (round-div x12 p2))))))
             (k (car k-and-m))
             (m (cdr k-and-m))
             (u (fp-div (- m *fp-scale*) (+ m *fp-scale*)))
             (u2 (fp-mul u u)))
        (let loop ((j 1) (p u) (acc 0))
          (if (< j 20)
              (loop (+ j 2) (fp-mul p u2) (+ acc (round-div p j)))
              (+ (* k *fp-ln2*) (* 2 acc)))))))

(define (fp-lgamma z12)
  (if (<= z12 0)
      (error "lgamma undefined for non-positive argument" z12)
      (if (< z12 *fp-half*)
          (- (fp-lgamma (+ z12 *fp-scale*)) (fp-log z12))
          (let* ((zm1 (- z12 *fp-scale*))
                 (x0 (vector-ref *lanczos-p* 0)))
            (let loop ((i 1) (x x0))
              (if (< i 9)
                  (let ((pi (vector-ref *lanczos-p* i))
                        (denom (+ zm1 (* i *fp-scale*))))
                    (loop (+ i 1) (+ x (fp-div pi denom))))
                  (let ((t (+ zm1 7500000000000)))
                    (+ (- (+ *fp-log-sqrt-2pi*
                             (fp-mul (+ zm1 *fp-half*) (fp-log t)))
                          t)
                       (fp-log x)))))))))

(define (fp-erfc x12)
  (cond
    ((< x12 0) (- (* 2 *fp-scale*) (fp-erfc (- x12))))
    ((= x12 0) *fp-scale*)
    ((> x12 (* 6 *fp-scale*)) 0)
    (else
     (let ((x2 (fp-mul x12 x12)))
       (if (<= x12 1500000000000)
           (let ((two-x2 (* 2 x2)))
             (let loop ((n 1) (term x12) (sum x12))
               (if (< n 50)
                   (let ((next-term (round-div (* term two-x2) (* (+ (* 2 n) 1) *fp-scale*))))
                     (if (= next-term 0)
                         (let ((erf-val (fp-mul *fp-two-over-sqrt-pi* (fp-mul (fp-exp (- x2)) sum))))
                           (if (>= erf-val *fp-scale*) 0 (- *fp-scale* erf-val)))
                         (loop (+ n 1) next-term (+ sum next-term))))
                   (let ((erf-val (fp-mul *fp-two-over-sqrt-pi* (fp-mul (fp-exp (- x2)) sum))))
                     (if (>= erf-val *fp-scale*) 0 (- *fp-scale* erf-val))))))
           (let loop-cf ((k 50) (cf 0))
             (if (> k 0)
                 (loop-cf (- k 1) (fp-div (* k *fp-half*) (+ x12 cf)))
                 (fp-mul (fp-mul *fp-inv-sqrt-pi* (fp-exp (- x2)))
                         (fp-div *fp-scale* (+ x12 cf))))))))))

(define (fp-betacf a12 b12 x12)
  (let* ((eps 3)
         (max-iter 100)
         (qab (+ a12 b12))
         (qap (+ a12 *fp-scale*))
         (qam (- a12 *fp-scale*))
         (d0-raw (- *fp-scale* (fp-div (fp-mul qab x12) qap)))
         (d0 (if (< (abs d0-raw) eps) eps d0-raw))
         (d1 (fp-div *fp-scale* d0)))
    (let loop ((m 1) (c *fp-scale*) (d d1) (h d1))
      (if (> m max-iter)
          h
          (let* ((m12 (* m *fp-scale*))
                 (m2 (* 2 m12))
                 ;; Even step
                 (aa1 (fp-div (fp-mul (fp-mul m12 (- b12 m12)) x12)
                              (fp-mul (+ qam m2) (+ a12 m2))))
                 (d-e-raw (+ *fp-scale* (fp-mul aa1 d)))
                 (d-e1 (if (< (abs d-e-raw) eps) eps d-e-raw))
                 (c-e-raw (+ *fp-scale* (fp-div aa1 c)))
                 (c-e (if (< (abs c-e-raw) eps) eps c-e-raw))
                 (d-e (fp-div *fp-scale* d-e1))
                 (h-e (fp-mul h (fp-mul d-e c-e)))
                 ;; Odd step
                 (aa2 (fp-div (- (fp-mul (fp-mul (+ a12 m12) (+ qab m12)) x12))
                              (fp-mul (+ a12 m2) (+ qap m2))))
                 (d-o-raw (+ *fp-scale* (fp-mul aa2 d-e)))
                 (d-o1 (if (< (abs d-o-raw) eps) eps d-o-raw))
                 (c-o-raw (+ *fp-scale* (fp-div aa2 c-e)))
                 (c-o (if (< (abs c-o-raw) eps) eps c-o-raw))
                 (d-o (fp-div *fp-scale* d-o1))
                 (del-h (fp-mul d-o c-o))
                 (h-next (fp-mul h-e del-h)))
            (if (< (abs (- del-h *fp-scale*)) eps)
                h-next
                (loop (+ m 1) c-o d-o h-next)))))))

(define (incbeta a b x)
  (let ((ea (exact-from-real a))
        (eb (exact-from-real b))
        (ex (exact-from-real x)))
    (cond
      ((<= ex 0) 0)
      ((>= ex 1) 1)
      (else
       (let* ((a12 (fp-from-exact ea))
              (b12 (fp-from-exact eb))
              (x12 (fp-from-exact ex))
              (one-minus-x12 (- *fp-scale* x12))
              (lg-ab (fp-lgamma (+ a12 b12)))
              (lg-a (fp-lgamma a12))
              (lg-b (fp-lgamma b12))
              (log-x (fp-log x12))
              (log-1mx (fp-log one-minus-x12))
              (exponent (+ (- (- lg-ab lg-a) lg-b)
                           (+ (fp-mul a12 log-x) (fp-mul b12 log-1mx))))
              (factor (fp-exp exponent))
              (thresh (/ (+ ea 1) (+ ea (+ eb 2))))
              (res12 (if (< ex thresh)
                         (fp-div (fp-mul factor (fp-betacf a12 b12 x12)) a12)
                         (- *fp-scale*
                            (fp-div (fp-mul factor (fp-betacf b12 a12 one-minus-x12)) b12))))
              (clamped (cond ((< res12 0) 0)
                             ((> res12 *fp-scale*) *fp-scale*)
                             (else res12))))
         (/ clamped *fp-scale*))))))

(define (student-t-sf t df)
  (let ((et (exact-from-real t))
        (edf (exact-from-real df)))
    (cond
      ((<= edf 0) 1)
      ((= et 0) 1/2)
      ((> edf 100)
       (let* ((t12 (fp-from-exact et))
              (arg12 (fp-div t12 *fp-sqrt2*))
              (res12 (round-div (fp-erfc arg12) 2)))
         (/ res12 *fp-scale*)))
      (else
       (let* ((x (/ edf (+ edf (* et et))))
              (prob (* 1/2 (incbeta (/ edf 2) 1/2 x))))
         (if (> et 0) prob (- 1 prob)))))))

;; -----------------------------------------------------------------------
;; §3. Welch's t-test & Latency Regression Evaluator
;; -----------------------------------------------------------------------

(define (exact-list-stats xs)
  (let ((n (length xs)))
    (let ((sum (let loop ((ys xs) (acc 0))
                 (if (null? ys) acc (loop (cdr ys) (+ acc (exact-from-real (car ys))))))))
      (let ((mean (/ sum n)))
        (let ((ss (let loop ((ys xs) (acc 0))
                    (if (null? ys)
                        acc
                        (let ((d (- (exact-from-real (car ys)) mean)))
                          (loop (cdr ys) (+ acc (* d d))))))))
          (list n mean (/ ss (- n 1))))))))

(define (resolve-one-side-stats sample mean-opt std-opt n-opt)
  (if (and (list? sample) (>= (length sample) 2))
      (exact-list-stats sample)
      (let* ((eff-n (cond
                      ((and n-opt (number? n-opt)) (truncate (exact-from-real n-opt)))
                      ((and (list? sample) (not (null? sample))) (length sample))
                      (else 1)))
             (eff-mean (cond
                         ((and mean-opt (number? mean-opt)) (exact-from-real mean-opt))
                         ((and (list? sample) (not (null? sample))) (exact-from-real (car sample)))
                         (else 0)))
             (s-raw (if (and std-opt (number? std-opt)) (exact-from-real std-opt) 0))
             (s-clamped (if (< s-raw 0) 0 s-raw)))
        (list eff-n eff-mean (* s-clamped s-clamped)))))

(define (welch-t-test-impl s1 s2 mean1 std1 n1 mean2 std2 n2)
  (let* ((st1 (resolve-one-side-stats s1 mean1 std1 n1))
         (st2 (resolve-one-side-stats s2 mean2 std2 n2))
         (eff-n1 (car st1))
         (eff-mean1 (cadr st1))
         (eff-var1 (caddr st1))
         (eff-n2 (car st2))
         (eff-mean2 (cadr st2))
         (eff-var2 (caddr st2)))
    (if (or (<= eff-n1 1) (<= eff-n2 1))
        (let ((diff (- eff-mean2 eff-mean1)))
          (list 0 1 (cond
                      ((< (abs diff) 1/1000000000) 1/2)
                      ((> diff 0) 1/1000)
                      (else 999/1000))))
        (let* ((se1 (/ eff-var1 eff-n1))
               (se2 (/ eff-var2 eff-n2))
               (se-sum (+ se1 se2)))
          (if (< se-sum 1/1000000000000000000000000)
              (let ((diff (- eff-mean2 eff-mean1))
                    (fallback-df (+ eff-n1 (- eff-n2 2))))
                (cond
                  ((< (abs diff) 1/1000000000000) (list 0 fallback-df 1/2))
                  ((> diff 0) (list 999 fallback-df 0))
                  (else (list -999 fallback-df 1))))
              (let* ((se-scaled (round-exact (* se-sum *fp-scale2*)))
                     (se-total-12 (let-values (((s rem) (exact-integer-sqrt se-scaled)))
                                    (if (> (* 2 rem) (* 2 s)) (+ s 1) s)))
                     (se-total (/ se-total-12 *fp-scale*))
                     (t-stat (/ (- eff-mean2 eff-mean1) se-total))
                     (denom (+ (/ (* se1 se1) (- eff-n1 1))
                               (/ (* se2 se2) (- eff-n2 1))))
                     (df-raw (if (> denom 1/1000000000000)
                                 (/ (* se-sum se-sum) denom)
                                 1))
                     (df (if (< df-raw 1) 1 df-raw))
                     (p-val (student-t-sf t-stat df)))
                (list t-stat df p-val)))))))

(define (welch-t-test-opts s1 s2 opts)
  (welch-t-test-impl
    s1 s2
    (json-alist-ref opts 'mean1 #f)
    (json-alist-ref opts 'std1 #f)
    (json-alist-ref opts 'n1 #f)
    (json-alist-ref opts 'mean2 #f)
    (json-alist-ref opts 'std2 #f)
    (json-alist-ref opts 'n2 #f)))

(define (resolve-sample-count metrics samples default-n)
  (if (>= (length samples) 2)
      (length samples)
      (let ((raw-iter (json-get-exact-int-opt metrics 'iterations)))
        (if (and raw-iter (>= raw-iter 2))
            raw-iter
            (let ((std-val (json-get-exact-number metrics 'std_ms 0)))
              (if (and (> std-val 0) (>= default-n 2))
                  default-n
                  1))))))

;; -----------------------------------------------------------------------
;; §4. Formatting Helpers (exact decimal rounding & comma separation)
;; -----------------------------------------------------------------------

(define (repeat-char ch count)
  (let loop ((i 0) (acc '()))
    (if (>= i count)
        (list->string acc)
        (loop (+ i 1) (cons ch acc)))))

(define (pad-right str width)
  (let ((len (string-length str)))
    (if (>= len width)
        str
        (string-append str (repeat-char #\space (- width len))))))

(define (pow10-exact k)
  (let loop ((i 0) (acc 1))
    (if (>= i k) acc (loop (+ i 1) (* acc 10)))))

(define (zero-pad-left str width)
  (let ((len (string-length str)))
    (if (>= len width)
        str
        (string-append (repeat-char #\0 (- width len)) str))))

(define (format-fixed x digits)
  (let* ((ex (exact-from-real x))
         (p10 (pow10-exact digits))
         (scaled (round-exact (* (abs ex) p10)))
         (neg? (and (< ex 0) (> scaled 0)))
         (whole (quotient scaled p10))
         (frac (remainder scaled p10))
         (prefix (if neg? "-" "")))
    (if (= digits 0)
        (string-append prefix (number->string whole))
        (string-append prefix
                       (number->string whole)
                       "."
                       (zero-pad-left (number->string frac) digits)))))

(define (format-signed-fixed x digits)
  (let* ((ex (exact-from-real x))
         (p10 (pow10-exact digits))
         (scaled (round-exact (* (abs ex) p10)))
         (neg? (and (< ex 0) (> scaled 0)))
         (s (format-fixed (abs ex) digits)))
    (if neg?
        (string-append "-" s)
        (string-append "+" s))))

(define (format-int-commas n)
  (let* ((k (truncate (exact-from-real n)))
         (neg? (< k 0))
         (s (number->string (abs k)))
         (len (string-length s)))
    (let loop ((i (- len 1)) (cnt 0) (acc '()))
      (if (< i 0)
          (let ((body (list->string acc)))
            (if neg? (string-append "-" body) body))
          (let ((ch (string-ref s i)))
            (if (and (> cnt 0) (= (modulo cnt 3) 0))
                (loop (- i 1) (+ cnt 1) (cons ch (cons #\, acc)))
                (loop (- i 1) (+ cnt 1) (cons ch acc))))))))

(define (extract-numeric-list obj key)
  (let ((vec (json-get-vector obj key)))
    (let ((n (vector-length vec)))
      (let loop ((i 0) (acc '()))
        (if (>= i n)
            (reverse acc)
            (let ((v (vector-ref vec i)))
              (if (and (number? v) (real? v) (finite? v))
                  (loop (+ i 1) (cons (exact v) acc))
                  (loop (+ i 1) acc))))))))

(define (evaluate-latency-regression base-metrics cand-metrics threshold-pct p-value-threshold default-n-base default-n-cand use-stats)
  (let* ((thresh (exact-from-real threshold-pct))
         (pval-thresh (exact-from-real p-value-threshold))
         (base-samples (extract-numeric-list base-metrics 'raw_samples_ms))
         (cand-samples (extract-numeric-list cand-metrics 'raw_samples_ms))
         (base-n (resolve-sample-count base-metrics base-samples default-n-base))
         (cand-n (resolve-sample-count cand-metrics cand-samples default-n-cand))
         (base-mean (if (>= (length base-samples) 2)
                        (cadr (exact-list-stats base-samples))
                        (json-get-exact-number base-metrics 'mean_ms 0)))
         (cand-mean (if (>= (length cand-samples) 2)
                        (cadr (exact-list-stats cand-samples))
                        (json-get-exact-number cand-metrics 'mean_ms 0)))
         (base-std (json-get-exact-number base-metrics 'std_ms 0))
         (cand-std (json-get-exact-number cand-metrics 'std_ms 0))
         (delta-ratio (if (<= base-mean 1/1000000000)
                          0
                          (/ (- cand-mean base-mean) base-mean)))
         (delta-percent (* delta-ratio 100))
         (wt (welch-t-test-impl base-samples cand-samples base-mean base-std base-n cand-mean cand-std cand-n))
         (t-stat (car wt))
         (df (cadr wt))
         (p-val (caddr wt))
         (has-stats (and use-stats
                         (>= base-n 2)
                         (>= cand-n 2)
                         (or (pair? base-samples)
                             (> base-std 0)
                             (pair? cand-samples)
                             (> cand-std 0))))
         (status-and-reason
          (cond
            ((<= base-mean 1/1000000000)
             (list "PASS" "Baseline latency <= 0; check skipped"))
            ((<= delta-percent 0)
             (list "PASS"
                   (string-append "Speedup of " (format-fixed (abs delta-percent) 2) "% ("
                                  (format-fixed base-mean 2) " ms -> "
                                  (format-fixed cand-mean 2) " ms)")))
            ((<= delta-percent thresh)
             (list "PASS"
                   (string-append "Within threshold (+" (format-fixed delta-percent 2) "% <= +"
                                  (format-fixed thresh 1) "%)")))
            (has-stats
             (if (< p-val pval-thresh)
                 (list "FAIL"
                       (string-append "Statistically significant regression +" (format-fixed delta-percent 2) "% ("
                                      (format-fixed base-mean 2) " ms -> "
                                      (format-fixed cand-mean 2) " ms, t="
                                      (format-fixed t-stat 2) ", p="
                                      (format-fixed p-val 4) " < "
                                      (format-fixed pval-thresh 2) ", limit: +"
                                      (format-fixed thresh 1) "%)"))
                 (list "WARN"
                       (string-append "Latency increased +" (format-fixed delta-percent 2) "% ("
                                      (format-fixed base-mean 2) " ms -> "
                                      (format-fixed cand-mean 2) " ms), but high variance renders it not statistically significant (t="
                                      (format-fixed t-stat 2) ", p="
                                      (format-fixed p-val 4) " >= "
                                      (format-fixed pval-thresh 2) ")"))))
            (else
             (list "FAIL"
                   (string-append "Regression in latency: +" (format-fixed delta-percent 2) "% ("
                                  (format-fixed base-mean 2) " ms -> "
                                  (format-fixed cand-mean 2) " ms, limit: +"
                                  (format-fixed thresh 1) "%, Welch test disabled/unavailable)"))))))
    (list (cons 'base_mean_ms base-mean)
          (cons 'cand_mean_ms cand-mean)
          (cons 'delta_ratio delta-ratio)
          (cons 'delta_percent delta-percent)
          (cons 't_statistic t-stat)
          (cons 'degrees_of_freedom df)
          (cons 'p_value p-val)
          (cons 'has_stats has-stats)
          (cons 'base_n base-n)
          (cons 'cand_n cand-n)
          (cons 'status (car status-and-reason))
          (cons 'reason (cadr status-and-reason)))))

;; -----------------------------------------------------------------------
;; §5. Verification Engine, Report Generation, and Trio Regression Check
;; -----------------------------------------------------------------------

(define (get-system-metadata data)
  (let* ((p1 (let ((v (json-alist-ref data 'os #f)))
               (if v (list (json-get-string data 'os "")) '())))
         (p2 (let ((v (json-alist-ref data 'arch #f)))
               (if v (cons (json-get-string data 'arch "") p1) p1)))
         (p3 (let ((v (json-alist-ref data 'gcc #f)))
               (if v (cons (string-append "GCC " (json-get-string data 'gcc "")) p2) p2)))
         (p4 (let ((v (json-alist-ref data 'cpu_model #f)))
               (if v (cons (json-get-string data 'cpu_model "") p3) p3)))
         (parts (reverse p4)))
    (if (null? parts)
        "Unknown"
        (let loop ((xs (cdr parts)) (acc (car parts)))
          (if (null? xs)
              acc
              (loop (cdr xs) (string-append acc ", " (car xs))))))))

(define (join-lines lines)
  (if (null? lines)
      ""
      (let loop ((xs (cdr lines)) (acc (list (car lines))))
        (if (null? xs)
            (apply string-append (reverse (cons "\n" acc)))
            (loop (cdr xs) (cons (car xs) (cons "\n" acc)))))))

(define (index-baseline-results results-vec)
  (let ((n (vector-length results-vec)))
    (let loop ((i 0) (acc '()))
      (if (>= i n)
          (reverse acc)
          (let* ((r (vector-ref results-vec i))
                 (wid (json-alist-ref r 'id #f)))
            (if (string? wid)
                (loop (+ i 1) (cons (cons wid r) acc))
                (loop (+ i 1) acc)))))))

(define (assoc-str key alist)
  (if (null? alist)
      #f
      (let ((head (car alist)))
        (if (and (pair? head) (string? (car head)) (string=? key (car head)))
            head
            (assoc-str key (cdr alist))))))

(define (make-check-record wid wname metric base-str curr-str delta-str welch-str t-val p-val df-val status reason)
  (list (cons 'workload_id wid)
        (cons 'workload wname)
        (cons 'metric metric)
        (cons 'baseline base-str)
        (cons 'current curr-str)
        (cons 'delta delta-str)
        (cons 'welch welch-str)
        (cons 't_statistic (if t-val (inexact t-val) 'null))
        (cons 'p_value (if p-val (inexact p-val) 'null))
        (cons 'degrees_of_freedom (if df-val (inexact df-val) 'null))
        (cons 'status status)
        (cons 'reason reason)))

(define (format-console-status status)
  (let ((esc (string (integer->char 27))))
    (cond
      ((string=? status "PASS") (string-append "[" esc "[32mPASS" esc "[0m]"))
      ((string=? status "FAIL") (string-append "[" esc "[31mFAIL" esc "[0m]"))
      (else (string-append "[" esc "[33m" status esc "[0m]")))))

(define (build-markdown-report base-name curr-name t-lat t-size stats-label overall checks failures warnings)
  (let* ((header
          (list
           "# Proteus Continuous Performance Regression Verification Report"
           ""
           (string-append "- **Baseline Reference**: `" base-name "`")
           (string-append "- **Current Evaluation**: `" curr-name "`")
           (string-append "- **Latency Threshold**: `+" (format-fixed t-lat 1) "%`")
           (string-append "- **Size Threshold**: `+" (format-fixed t-size 1) "%`")
           (string-append "- **Statistical Significance (Welch's t-test)**: `" stats-label "`")
           (string-append "- **Overall Verification Status**: `" overall "`")
           ""
           "## 1. 測定値差分・統計検定結果"
           ""
           "| ワークロード | 評価項目 | 正典ベースライン | 最新測定値 | 乖離率 (Delta) | Welch's t / p値 | 判定結果 |"
           "|---|---|---|---|---|---|---:|"))
         (rows
          (let loop ((cs checks) (acc '()))
            (if (null? cs)
                (reverse acc)
                (let* ((c (car cs))
                       (st (json-get-string c 'status "PASS"))
                       (badge (cond
                                ((string=? st "PASS") "PASS")
                                ((string=? st "FAIL") "**FAIL**")
                                (else "WARN")))
                       (row (string-append
                             "| **" (json-get-string c 'workload "") "** | "
                             (json-get-string c 'metric "") " | "
                             (json-get-string c 'baseline "") " | "
                             (json-get-string c 'current "") " | `"
                             (json-get-string c 'delta "") "` | `"
                             (json-get-string c 'welch "") "` | "
                             badge " |")))
                  (loop (cdr cs) (cons row acc))))))
         (fail-lines
          (if (null? failures)
              '()
              (let loop ((fs failures) (acc (list "## 2. 検出された性能回帰 / 障害詳細" "")))
                (if (null? fs)
                    (reverse acc)
                    (loop (cdr fs) (cons (string-append "- FAIL: **" (car fs) "**") acc))))))
         (warn-lines
          (if (null? warnings)
              '()
              (let* ((sec (if (null? failures) "2" "3"))
                     (hdr (list (string-append "## " sec ". 警告事項 (高分散 / 閾値監視)") "")))
                (let loop ((ws warnings) (acc (reverse hdr)))
                  (if (null? ws)
                      (reverse acc)
                      (loop (cdr ws) (cons (string-append "- WARN: " (car ws)) acc))))))))
    (join-lines (append header rows (if (null? fail-lines) '() (cons "" fail-lines)) (if (null? warn-lines) '() (cons "" warn-lines))))))

(define (verify-regression-opts opts)
  (let* ((baseline-path (json-alist-ref opts 'baseline "benchmarks/baselines/canonical_baseline.json"))
         (current-path (json-alist-ref opts 'current "benchmarks/baselines/latest.json"))
         (t-lat (exact-from-real (json-alist-ref opts 'threshold_latency 15)))
         (t-size (exact-from-real (json-alist-ref opts 'threshold_size 5)))
         (t-ins (exact-from-real (json-alist-ref opts 'threshold_instructions 10)))
         (report-path (json-alist-ref opts 'report #f))
         (json-out-path (json-alist-ref opts 'json_out #f))
         (pval-thresh (exact-from-real (json-alist-ref opts 'p_value *default-p-value*)))
         (base-iters (json-alist-ref opts 'baseline_iters 30))
         (curr-iters (json-alist-ref opts 'current_iters 10))
         (use-stats (json-alist-ref opts 'use_stats #t))
         (strict (json-alist-ref opts 'strict #f))
         (verbose (json-alist-ref opts 'verbose #f))
         (baseline-data
          (guard (ex (else
                      (display "[ERROR] Failed to load baseline JSON (" (current-error-port))
                      (display baseline-path (current-error-port))
                      (display "): " (current-error-port))
                      (display ex (current-error-port))
                      (newline (current-error-port))
                      #f))
            (load-json-safe baseline-path)))
         (current-data
          (if baseline-data
              (guard (ex (else
                          (display "[ERROR] Failed to load current benchmark JSON (" (current-error-port))
                          (display current-path (current-error-port))
                          (display "): " (current-error-port))
                          (display ex (current-error-port))
                          (newline (current-error-port))
                          #f))
                (load-json-safe current-path))
              #f)))
    (if (or (not baseline-data) (not current-data))
        1
        (let* ((base-vec (json-get-vector baseline-data 'results))
               (curr-vec (json-get-vector current-data 'results))
               (base-map (index-baseline-results base-vec)))
          (cond
            ((null? base-map)
             (display "[ERROR] Baseline data contains no workload results.\n" (current-error-port))
             1)
            ((= (vector-length curr-vec) 0)
             (display "[ERROR] Current benchmark data contains no workload results.\n" (current-error-port))
             1)
            (else
             (let* ((stats-label (if use-stats
                                     (string-append "Welch t-test p < " (format-fixed pval-thresh 2)
                                                    " (strict=" (if strict "True" "False") ")")
                                     "Disabled (--no-stats)"))
                    (base-name (path-basename baseline-path))
                    (curr-name (path-basename current-path))
                    (n-curr (vector-length curr-vec))
                    (esc (string (integer->char 27))))
               (display (repeat-char #\= 114)) (newline)
               (display " Proteus Performance Regression Verification (Welch's t-test Integrated)\n")
               (display (string-append " Baseline  : " base-name " (" (get-system-metadata baseline-data) ")\n"))
               (display (string-append " Current   : " curr-name " (" (get-system-metadata current-data) ")\n"))
               (display (string-append " Thresholds: Latency +" (format-fixed t-lat 1)
                                       "%, Binary Size +" (format-fixed t-size 1)
                                       "% | Stats: " stats-label "\n"))
               (display (repeat-char #\= 114)) (newline)
               (let loop ((i 0) (checks-rev '()) (failures-rev '()) (warnings-rev '()))
                 (if (< i n-curr)
                     (let* ((curr (vector-ref curr-vec i))
                            (wid (json-alist-ref curr 'id #f))
                            (wname (json-get-string curr 'name (if (string? wid) wid "")))
                            (base-pair (if (string? wid) (assoc-str wid base-map) #f)))
                       (if (not base-pair)
                           (begin
                             (if verbose
                                 (begin
                                   (display "[WARN] Workload '")
                                   (display wid)
                                   (display "' not found in baseline. Skipping.\n")))
                             (loop (+ i 1) checks-rev failures-rev warnings-rev))
                           (let* ((base (cdr base-pair))
                                  (curr-x86 (json-get-alist curr 'x86))
                                  (base-x86 (json-get-alist base 'x86))
                                  (lat-eval (evaluate-latency-regression
                                             base-x86 curr-x86 t-lat pval-thresh base-iters curr-iters use-stats))
                                  (raw-lat-st (json-get-string lat-eval 'status "PASS"))
                                  (lat-reason (json-get-string lat-eval 'reason ""))
                                  (lat-st (if (and (string=? raw-lat-st "WARN") strict) "FAIL" raw-lat-st))
                                  (failures1 (cond
                                               ((and (string=? raw-lat-st "WARN") strict)
                                                (cons (string-append wname " (strict mode): " lat-reason) failures-rev))
                                               ((string=? lat-st "FAIL")
                                                (cons (string-append wname ": " lat-reason) failures-rev))
                                               (else failures-rev)))
                                  (warnings1 (if (and (string=? raw-lat-st "WARN") (not strict))
                                                 (cons (string-append wname ": " lat-reason) warnings-rev)
                                                 warnings-rev))
                                  (has-stats (json-alist-ref lat-eval 'has_stats #f))
                                  (t-val (json-alist-ref lat-eval 't_statistic 0))
                                  (p-val (json-alist-ref lat-eval 'p_value 1))
                                  (df-val (json-alist-ref lat-eval 'degrees_of_freedom 1))
                                  (welch-col (if has-stats
                                                 (string-append "t=" (format-fixed t-val 2)
                                                                ", p=" (format-fixed p-val 4))
                                                 "N/A"))
                                  (chk-lat (make-check-record
                                            wid wname "Latency (mean_ms)"
                                            (string-append (format-fixed (json-alist-ref lat-eval 'base_mean_ms 0) 2) " ms")
                                            (string-append (format-fixed (json-alist-ref lat-eval 'cand_mean_ms 0) 2) " ms")
                                            (string-append (format-signed-fixed (json-alist-ref lat-eval 'delta_percent 0) 2) "%")
                                            welch-col
                                            (if has-stats t-val #f)
                                            (if has-stats p-val #f)
                                            (if has-stats df-val #f)
                                            lat-st lat-reason))
                                  ;; Binary size check
                                  (curr-size (json-get-exact-number curr-x86 'size_bytes 0))
                                  (base-size (json-get-exact-number base-x86 'size_bytes 0))
                                  (size-diff-pct (if (> base-size 0)
                                                     (* (/ (- curr-size base-size) base-size) 100)
                                                     0))
                                  (size-fail? (and (> base-size 0) (> size-diff-pct t-size)))
                                  (size-st (if size-fail? "FAIL" "PASS"))
                                  (size-reason (if size-fail?
                                                   (string-append "Binary bloat in " wname ": Size grew by "
                                                                  (format-signed-fixed size-diff-pct 2) "% ("
                                                                  (format-int-commas base-size) " B -> "
                                                                  (format-int-commas curr-size) " B, limit: +"
                                                                  (format-fixed t-size 1) "%)")
                                                   "Within threshold"))
                                  (failures2 (if size-fail? (cons size-reason failures1) failures1))
                                  (chk-size (make-check-record
                                             wid wname "Binary Size"
                                             (string-append (format-int-commas base-size) " B")
                                             (string-append (format-int-commas curr-size) " B")
                                             (string-append (format-signed-fixed size-diff-pct 2) "%")
                                             "-" #f #f #f size-st size-reason))
                                  ;; Instruction count check
                                  (curr-perf (json-get-alist (json-get-alist curr 'perf) 'x86))
                                  (base-perf (json-get-alist (json-get-alist base 'perf) 'x86))
                                  (c-ins (json-get-exact-int-opt curr-perf 'instructions))
                                  (b-ins (json-get-exact-int-opt base-perf 'instructions))
                                  (has-ins? (and c-ins b-ins (> b-ins 0)))
                                  (ins-diff-pct (if has-ins?
                                                    (* (/ (- c-ins b-ins) b-ins) 100)
                                                    0))
                                  (ins-warn? (and has-ins? (> ins-diff-pct t-ins)))
                                  (ins-st (if ins-warn? "WARN" "PASS"))
                                  (ins-reason (if ins-warn?
                                                  (string-append "Instruction count increased by "
                                                                 (format-signed-fixed ins-diff-pct 2) "%")
                                                  "Within threshold"))
                                  (warnings2 (if ins-warn?
                                                 (cons (string-append wname ": " ins-reason) warnings1)
                                                 warnings1))
                                  (checks1 (cons chk-size (cons chk-lat checks-rev)))
                                  (checks2 (if has-ins?
                                               (cons (make-check-record
                                                      wid wname "Instructions"
                                                      (format-int-commas b-ins)
                                                      (format-int-commas c-ins)
                                                      (string-append (format-signed-fixed ins-diff-pct 2) "%")
                                                      "-" #f #f #f ins-st ins-reason)
                                                     checks1)
                                               checks1)))
                             (loop (+ i 1) checks2 failures2 warnings2))))
                     (let* ((checks (reverse checks-rev))
                            (failures (reverse failures-rev))
                            (warnings (reverse warnings-rev))
                            (overall (cond ((pair? failures) "FAILED")
                                           ((pair? warnings) "WARNING")
                                           (else "PASS"))))
                       (display (string-append
                                 (pad-right "Workload" 32) " | "
                                 (pad-right "Metric" 17) " | "
                                 (pad-right "Baseline" 11) " | "
                                 (pad-right "Current" 11) " | "
                                 (pad-right "Delta" 9) " | "
                                 (pad-right "Welch t / p" 17) " | Status\n"))
                       (display (repeat-char #\- 114)) (newline)
                       (for-each
                        (lambda (c)
                          (display (string-append
                                    (pad-right (json-get-string c 'workload "") 32) " | "
                                    (pad-right (json-get-string c 'metric "") 17) " | "
                                    (pad-right (json-get-string c 'baseline "") 11) " | "
                                    (pad-right (json-get-string c 'current "") 11) " | "
                                    (pad-right (json-get-string c 'delta "") 9) " | "
                                    (pad-right (json-get-string c 'welch "") 17) " | "
                                    (format-console-status (json-get-string c 'status "PASS"))
                                    "\n")))
                        checks)
                       (display (repeat-char #\= 114)) (newline)
                       (if report-path
                           (let ((md (build-markdown-report base-name curr-name t-lat t-size stats-label overall checks failures warnings)))
                             (write-text-file report-path md)
                             (display (string-append "[INFO] Regression report written to: " report-path "\n"))))
                       (if json-out-path
                           (let ((payload
                                  (list
                                   (cons 'status overall)
                                   (cons 'baseline baseline-path)
                                   (cons 'current current-path)
                                   (cons 'thresholds
                                         (list (cons 'latency_pct (inexact t-lat))
                                               (cons 'size_pct (inexact t-size))
                                               (cons 'instructions_pct (inexact t-ins))
                                               (cons 'p_value (inexact pval-thresh))
                                               (cons 'use_stats use-stats)
                                               (cons 'strict strict)))
                                   (cons 'checks (list->vector checks))
                                   (cons 'failures (list->vector failures))
                                   (cons 'warnings (list->vector warnings)))))
                             (write-text-file json-out-path (string-append (json->string payload) "\n"))
                             (display (string-append "[INFO] Regression JSON written to: " json-out-path "\n"))))
                       (if (and (pair? warnings) (null? failures))
                           (begin
                             (display (string-append "\n" esc "[33m[WARNING]" esc "[0m Non-blocking variance/metric warnings detected:\n"))
                             (for-each (lambda (w) (display (string-append "  - WARN: " w "\n"))) warnings)))
                       (if (pair? failures)
                           (begin
                             (display (string-append "\n" esc "[31m[REGRESSION DETECTED]" esc "[0m The following performance regressions were detected:\n"))
                             (for-each (lambda (f) (display (string-append "  - FAIL: " f "\n"))) failures)
                             1)
                           (begin
                             (display (string-append "\n" esc "[32m[VERIFICATION SUCCESS]" esc "[0m All benchmark metrics are within acceptable thresholds (0 regressions).\n"))
                             0))))))))))))

(define (index-trio-baseline results-vec)
  (let ((n (vector-length results-vec)))
    (let loop ((i 0) (acc '()))
      (if (>= i n)
          (reverse acc)
          (let* ((r (vector-ref results-vec i))
                 (wid (json-alist-ref r 'workload_id #f)))
            (if (string? wid)
                (loop (+ i 1) (cons (cons wid r) acc))
                (loop (+ i 1) acc)))))))

(define (check-trio-regression current-results-list base-path threshold p-value strict)
  (let ((safe-base (validate-safe-path base-path)))
    (if (not (file-exists? safe-base))
        (list '() (list (string-append "Notice: Baseline file '" base-path "' does not exist. Skipping regression check.")))
        (let* ((base-data (load-json-safe safe-base))
               (base-vec (json-get-vector base-data 'results))
               (base-map (index-trio-baseline base-vec)))
          (if (null? base-map)
              (list '() (list (string-append "Notice: Baseline file '" base-path "' contains no compatible workload_id entries. Skipping regression check.")))
              (let* ((t-ratio (exact-from-real threshold))
                     (raw-pct (* (- t-ratio 1) 100))
                     (threshold-pct (if (< raw-pct 0) 0 raw-pct))
                     (pval (exact-from-real p-value)))
                (let loop ((cs current-results-list) (failures-rev '()) (warnings-rev '()))
                  (if (null? cs)
                      (list (reverse failures-rev) (reverse warnings-rev))
                      (let* ((curr (car cs))
                             (wid (json-alist-ref curr 'workload_id #f))
                             (base-pair (if (string? wid) (assoc-str wid base-map) #f)))
                        (if (not base-pair)
                            (loop (cdr cs) failures-rev warnings-rev)
                            (let ((base (cdr base-pair)))
                              (let tier-loop ((tiers (list (cons 'proteus_aot "Proteus AOT")
                                                           (cons 'proteus_jit "Proteus JIT")))
                                              (f-acc failures-rev)
                                              (w-acc warnings-rev))
                                (if (null? tiers)
                                    (loop (cdr cs) f-acc w-acc)
                                    (let* ((t-key (caar tiers))
                                           (t-label (cdar tiers))
                                           (c-metrics (json-alist-ref curr t-key #f))
                                           (b-metrics (json-alist-ref base t-key #f)))
                                      (if (not (and (pair? c-metrics) (pair? b-metrics)))
                                          (tier-loop (cdr tiers) f-acc w-acc)
                                          (let* ((ev (evaluate-latency-regression
                                                      b-metrics c-metrics threshold-pct pval 1 1 #t))
                                                 (st (json-get-string ev 'status "PASS"))
                                                 (has-stats (json-alist-ref ev 'has_stats #f))
                                                 (stats-sfx (if has-stats
                                                                (string-append ", t=" (format-fixed (json-alist-ref ev 't_statistic 0) 2)
                                                                               ", p=" (format-fixed (json-alist-ref ev 'p_value 1) 4))
                                                                ""))
                                                 (msg (string-append
                                                       wid " (" t-label "): "
                                                       (format-fixed (json-alist-ref ev 'base_mean_ms 0) 2) "ms -> "
                                                       (format-fixed (json-alist-ref ev 'cand_mean_ms 0) 2) "ms ("
                                                       (format-signed-fixed (json-alist-ref ev 'delta_percent 0) 2) "%"
                                                       stats-sfx ")")))
                                            (cond
                                              ((string=? st "FAIL")
                                               (tier-loop (cdr tiers)
                                                          (cons (string-append "REGRESSION in " msg) f-acc)
                                                          w-acc))
                                              ((string=? st "WARN")
                                               (if strict
                                                   (tier-loop (cdr tiers)
                                                              (cons (string-append "STRICT REGRESSION in " msg) f-acc)
                                                              w-acc)
                                                   (tier-loop (cdr tiers)
                                                              f-acc
                                                              (cons (string-append "HIGH-VARIANCE WARNING in " msg) w-acc))))
                                              (else
                                               (tier-loop (cdr tiers) f-acc w-acc)))))))))))))))))))
