;;; =======================================================================
;;; Proteus Standard Library: Practical PBT Extensions (proteus property)
;;; Conforms to DSN-33 Architecture Specification & Issue #1179
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================
;;; Pure Scheme, self-hosting subset safe (binary +/-/* only, no first-class
;;; car/cdr, no abs, no quoted #u8(), no direct (test-runner-current) calls).
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §1. Seed, Random State & CI Environment Controls
;; ---------------------------------------------------------------------

(define *prop-ext-fixnum-59-max* 288230376151711743)
(define *prop-ext-fixnum-59-min* -288230376151711744)
(define *prop-ext-bignum-59-pos* 288230376151711744)
(define *prop-ext-bignum-59-neg* -288230376151711745)
(define *prop-ext-fixnum-62-max* 2305843009213693951)
(define *prop-ext-fixnum-62-min* -2305843009213693952)
(define *prop-ext-bignum-62-pos* 2305843009213693952)
(define *prop-ext-bignum-62-neg* -2305843009213693953)
(define *prop-ext-two-pow-64* 18446744073709551616)
(define *prop-ext-two-pow-100* 1267650600228229401496703205376)
(define *prop-ext-two-pow-128* 340282366920938463463374607431768211456)

(define *prop-ext-seed-box* (cons 123456789 '()))

;; Returns the active SRFI 64 runner or #f without directly calling the
;; parameter object test-runner-current (AOT --target=elf link safety).
(define (%prop-ext-current-runner)
  (guard (ex (else #f))
    (test-runner-get)))

(define (%prop-ext-getenv name)
  (or (guard (ex (else #f)) (get-environment-variable name))
      (guard (ex (else #f)) (sys-getenv name))))

(define (%prop-ext-check-exact-int who x)
  (if (not (and (integer? x) (exact? x)))
      (error (string-append who ": expected exact integer") x)))

(define (%prop-ext-check-nonneg-exact-int who x)
  (if (not (and (integer? x) (exact? x) (>= x 0)))
      (error (string-append who ": expected non-negative exact integer") x)))

(define (%prop-ext-check-procedure who x)
  (if (not (procedure? x))
      (error (string-append who ": expected procedure") x)))

(define (%prop-ext-normalize-seed seed)
  (%prop-ext-check-exact-int "property-random-seed" seed)
  (if (= seed 0)
      123456789
      (if (< seed 0) (- 0 seed) seed)))

(define (property-random-seed-set! seed)
  (let ((s (%prop-ext-normalize-seed seed)))
    (random-source-pseudo-randomize! (current-random-source) s 0)
    (set-car! *prop-ext-seed-box* s)
    s))

(define (property-random-seed-get)
  (car *prop-ext-seed-box*))

(define (with-property-seed seed thunk)
  (let ((s (%prop-ext-normalize-seed seed)))
    (%prop-ext-check-procedure "with-property-seed" thunk)
    (let ((prev-seed (car *prop-ext-seed-box*))
          (src (make-random-source)))
      (random-source-pseudo-randomize! src s 0)
      (dynamic-wind
        (lambda () (set-car! *prop-ext-seed-box* s))
        (lambda () (with-random-source src thunk))
        (lambda () (set-car! *prop-ext-seed-box* prev-seed))))))

(define (%prop-ext-string-downcase-ascii s)
  (let* ((len (string-length s))
         (out (make-string len)))
    (let loop ((i 0))
      (if (< i len)
          (let* ((c (string-ref s i))
                 (code (char->integer c)))
            (string-set! out i (if (and (>= code 65) (<= code 90))
                                   (integer->char (+ code 32))
                                   c))
            (loop (+ i 1)))
          out))))

(define pbt-env-seed
  (case-lambda
    (() (pbt-env-seed #f))
    ((default)
     (let ((raw (%prop-ext-getenv "PROTEUS_PBT_SEED")))
       (if (or (not (string? raw)) (string=? raw ""))
           default
           (let ((n (string->number raw)))
             (if (and n (integer? n) (exact? n))
                 n
                 (error "pbt-env-seed: invalid PROTEUS_PBT_SEED (expected exact integer)" raw))))))))

(define pbt-env-runs
  (case-lambda
    (() (pbt-env-runs 100))
    ((default)
     (%prop-ext-check-nonneg-exact-int "pbt-env-runs" default)
     (let ((raw (%prop-ext-getenv "PROTEUS_PBT_RUNS")))
       (if (or (not (string? raw)) (string=? raw ""))
           default
           (let ((n (string->number raw)))
             (if (and n (integer? n) (exact? n) (> n 0))
                 n
                 (error "pbt-env-runs: invalid PROTEUS_PBT_RUNS (expected positive exact integer)" raw))))))))

(define (pbt-deep-mode?)
  (let ((raw (%prop-ext-getenv "PROTEUS_PBT_DEEP")))
    (if (or (not (string? raw)) (string=? raw ""))
        #f
        (let ((low (%prop-ext-string-downcase-ascii raw)))
          (cond
            ((or (string=? low "1") (string=? low "true") (string=? low "yes")) #t)
            ((or (string=? low "0") (string=? low "false") (string=? low "no")) #f)
            (else
             (error "pbt-deep-mode?: invalid PROTEUS_PBT_DEEP (expected 0/1/true/false/yes/no)" raw)))))))

;; ---------------------------------------------------------------------
;; §2. Practical Generators & Combinators
;; ---------------------------------------------------------------------

(define (%prop-ext-edge-then edge-list gen)
  (let ((cell (cons edge-list '())))
    (lambda ()
      (let ((cur (car cell)))
        (if (pair? cur)
            (let ((v (car cur)))
              (set-car! cell (cdr cur))
              v)
            (gen))))))

(define (exact-integer-range-generator lo hi)
  (%prop-ext-check-exact-int "exact-integer-range-generator" lo)
  (%prop-ext-check-exact-int "exact-integer-range-generator" hi)
  (if (> lo hi)
      (error "exact-integer-range-generator: expected lo <= hi" lo hi))
  (exact-integer-generator lo hi))

(define (fixnum-boundary-generator)
  (let* ((edges (list 0 1 -1
                      *prop-ext-fixnum-59-max*
                      *prop-ext-fixnum-59-min*
                      *prop-ext-bignum-59-pos*
                      *prop-ext-bignum-59-neg*
                      *prop-ext-fixnum-62-max*
                      *prop-ext-fixnum-62-min*
                      *prop-ext-bignum-62-pos*
                      *prop-ext-bignum-62-neg*))
         (near-59-pos (make-random-integer-generator (- *prop-ext-fixnum-59-max* 16) (+ *prop-ext-fixnum-59-max* 17)))
         (near-59-neg (make-random-integer-generator (- *prop-ext-fixnum-59-min* 16) (+ *prop-ext-fixnum-59-min* 17)))
         (near-62-pos (make-random-integer-generator (- *prop-ext-fixnum-62-max* 16) (+ *prop-ext-fixnum-62-max* 17)))
         (near-62-neg (make-random-integer-generator (- *prop-ext-fixnum-62-min* 16) (+ *prop-ext-fixnum-62-min* 17)))
         (body (gsampling near-59-pos near-59-neg near-62-pos near-62-neg)))
    (%prop-ext-edge-then edges body)))

(define (bignum-generator)
  (let* ((edges (list *prop-ext-bignum-59-pos*
                      *prop-ext-bignum-59-neg*
                      *prop-ext-two-pow-64*
                      (- 0 *prop-ext-two-pow-64*)
                      *prop-ext-two-pow-100*
                      (- 0 *prop-ext-two-pow-100*)))
         (wide (make-random-integer-generator (- 0 *prop-ext-two-pow-128*) *prop-ext-two-pow-128*)))
    (%prop-ext-edge-then edges wide)))

(define (ieee754-flonum-generator)
  ;; Aligns with Proteus micro-flonum (10^-6 resolution; subnormals < 10^-6 are 0.0).
  (let ((edges (list 0.0 -0.0 1.0 -1.0 0.5 -0.5 1.0e-5 -1.0e-5 1.0e-6 -1.0e-6
                     +inf.0 -inf.0 +nan.0 1000000000000.0 -1000000000000.0)))
    (%prop-ext-edge-then edges (inexact-real-generator))))

(define (unicode-char-generator)
  (let ((edges (list #\null #\newline #\tab #\space #\~
                     (integer->char #x00E9)
                     (integer->char #x3042)
                     (integer->char #x1F600))))
    (%prop-ext-edge-then edges (char-generator))))

(define (choose-from items)
  (cond
    ((vector? items)
     (let ((len (vector-length items)))
       (if (= len 0)
           (error "choose-from: expected non-empty vector" items))
       (let ((idx-gen (make-random-integer-generator 0 len)))
         (lambda ()
           (vector-ref items (idx-gen))))))
    ((and (list? items) (pair? items))
     (let* ((vec (list->vector items))
            (len (vector-length vec))
            (idx-gen (make-random-integer-generator 0 len)))
       (lambda ()
         (vector-ref vec (idx-gen)))))
    (else
     (error "choose-from: expected non-empty list or vector" items))))

(define (one-of . gens)
  (if (null? gens)
      (error "one-of: expected at least one generator procedure" gens))
  (let loop ((gs gens))
    (if (pair? gs)
        (begin
          (%prop-ext-check-procedure "one-of" (car gs))
          (loop (cdr gs)))))
  (apply gsampling gens))

(define (weighted-generator pairs)
  (if (or (not (list? pairs)) (null? pairs))
      (error "weighted-generator: expected non-empty list of (weight . gen) pairs" pairs))
  (let* ((len (length pairs))
         (weights (make-vector len))
         (gens (make-vector len)))
    (let loop ((i 0) (rest pairs))
      (if (< i len)
          (let ((entry (car rest)))
            (if (not (pair? entry))
                (error "weighted-generator: expected (weight . gen) pair" entry))
            (let ((w (car entry))
                  (g (cdr entry)))
              (if (not (and (real? w) (finite? w) (> w 0)))
                  (error "weighted-generator: expected positive finite weight" w))
              (%prop-ext-check-procedure "weighted-generator" g)
              (vector-set! weights i w)
              (vector-set! gens i g)
              (loop (+ i 1) (cdr rest))))))
    (let ((cat-gen (make-categorical-generator weights)))
      (lambda ()
        ((vector-ref gens (cat-gen)))))))

(define sexpr-generator
  (case-lambda
    (() (sexpr-generator 4))
    ((max-depth)
     (%prop-ext-check-nonneg-exact-int "sexpr-generator" max-depth)
     (let* ((syms (vector 'alpha 'beta 'gamma 'foo 'bar 'baz 'x 'y 'z))
            (sym-gen (choose-from syms))
            (int-gen (exact-integer-generator -100 100))
            (bool-gen (boolean-generator))
            (str-gen (string-generator (char-generator #\a #\z) 6))
            (kind-gen (make-random-integer-generator 0 4))
            (len-gen (make-random-integer-generator 0 5))
            (leaf-pick (make-random-integer-generator 0 100)))
       (let ((gen-atom (lambda ()
                         (case (kind-gen)
                           ((0) (sym-gen))
                           ((1) (int-gen))
                           ((2) (bool-gen))
                           (else (str-gen))))))
         (letrec ((gen-expr
                   (lambda (depth)
                     (if (or (<= depth 0) (< (leaf-pick) 45))
                         (gen-atom)
                         (let ((len (len-gen)))
                           (let loop ((i 0) (acc '()))
                             (if (< i len)
                                 (loop (+ i 1) (cons (gen-expr (- depth 1)) acc))
                                 (reverse acc))))))))
           (lambda ()
             (gen-expr max-depth))))))))

;; Legacy convenience aliases separated from (srfi 252) in Issue #1178.
(define (pair-generator car-gen cdr-gen)
  (pair-generator-of car-gen cdr-gen))

(define list-generator
  (case-lambda
    ((elem-gen) (list-generator-of elem-gen))
    ((elem-gen max-len) (list-generator-of elem-gen max-len))))

(define vector-generator
  (case-lambda
    ((elem-gen) (vector-generator-of elem-gen))
    ((elem-gen max-len) (vector-generator-of elem-gen max-len))))

;; ---------------------------------------------------------------------
;; §3. Post-Hoc Structural Shrinking Integration
;; ---------------------------------------------------------------------

(define current-property-shrinker
  (make-parameter
   shrink-args-tuple
   (lambda (v)
     (if (or (eq? v #f) (procedure? v))
         v
         (error "current-property-shrinker: expected procedure or #f" v)))))

(define (%prop-ext-valid-gen-list? xs)
  (and (list? xs)
       (let loop ((rest xs))
         (cond
           ((null? rest) #t)
           ((procedure? (car rest)) (loop (cdr rest)))
           (else #f)))))

(define (%prop-ext-validate-args prop gen-list runs)
  (if (not (procedure? prop))
      (error "test-property/shrink: expected procedure for property" prop))
  (if (not (%prop-ext-valid-gen-list? gen-list))
      (error "test-property/shrink: expected list of generator procedures" gen-list))
  (if (not (and (integer? runs) (exact? runs) (> runs 0)))
      (error "test-property/shrink: expected positive exact integer for runs" runs)))

(define (%prop-ext-draw-args gen-list)
  (let loop ((gs gen-list) (acc '()))
    (if (null? gs)
        (cons 'property-args (reverse acc))
        (let ((v ((car gs))))
          (if (eof-object? v)
              (cons 'property-eof #f)
              (loop (cdr gs) (cons v acc)))))))

(define (%prop-ext-eval-prop prop args)
  (guard (ex (else (cons 'property-exception ex)))
    (apply prop args)))

(define (%prop-ext-record-failure! runner iter runs iter-state orig-args min-args steps result err)
  (if runner
      (begin
        (test-result-set! runner 'counterexample min-args)
        (test-result-set! runner 'original-counterexample orig-args)
        (test-result-set! runner 'shrink-steps steps)
        (test-result-set! runner 'property-iteration iter)
        (test-result-set! runner 'property-runs runs)
        (test-result-set! runner 'property-result result)
        (test-result-set! runner 'property-error err)
        (test-result-set! runner 'random-source-state iter-state))))

(define (%prop-ext-run-shrink! prop orig-args shrinker)
  (if (not (procedure? shrinker))
      (cons orig-args 0)
      (let* ((steps-box (cons 0 '()))
             (fail-pred? (lambda (cand-args)
                           (let ((r (%prop-ext-eval-prop prop cand-args)))
                             (or (and (pair? r) (eq? (car r) 'property-exception))
                                 (not r)))))
             (valid-pred? (lambda (cand-args) (list? cand-args)))
             (minimal (guard (ex (else orig-args))
                        (shrinker orig-args fail-pred? valid-pred? steps-box 500))))
        (cons minimal (car steps-box)))))

(define (%prop-ext-run-loop/shrink name prop gen-list runs runner contract-err shrinker)
  (let loop ((i 1))
    (if (> i runs)
        #t
        (let* ((iter-state (random-source-state-ref (current-random-source)))
               (drawn (%prop-ext-draw-args gen-list)))
          (if (eq? (car drawn) 'property-eof)
              (begin
                (set-car! contract-err
                          (list "test-property/shrink: generator exhausted before completing runs" name i runs))
                #f)
              (let* ((args (cdr drawn))
                     (res (%prop-ext-eval-prop prop args)))
                (cond
                  ((and (pair? res) (eq? (car res) 'property-exception))
                   (let* ((ex (cdr res))
                          (shrunk (%prop-ext-run-shrink! prop args shrinker)))
                     (%prop-ext-record-failure!
                      runner i runs iter-state args (car shrunk) (cdr shrunk)
                      "Unexpected exception raised" ex)
                     #f))
                  (res
                   (loop (+ i 1)))
                  (else
                   (let ((shrunk (%prop-ext-run-shrink! prop args shrinker)))
                     (%prop-ext-record-failure!
                      runner i runs iter-state args (car shrunk) (cdr shrunk)
                      #f #f)
                     #f)))))))))

(define (%prop-ext-test-property/shrink name prop gen-list runs)
  (%prop-ext-validate-args prop gen-list runs)
  (let ((runner (%prop-ext-current-runner))
        (shrinker (current-property-shrinker)))
    (if runner
        (let ((outcome (cons #t '()))
              (contract-err (cons #f '())))
          (test-assert name
            (let ((ok (%prop-ext-run-loop/shrink name prop gen-list runs runner contract-err shrinker)))
              (set-car! outcome ok)
              ok))
          (if (car contract-err)
              (let ((info (car contract-err)))
                (error (car info) (cadr info) (caddr info) (cadddr info))))
          (car outcome))
        (let* ((contract-err (cons #f '()))
               (ok (%prop-ext-run-loop/shrink name prop gen-list runs #f contract-err shrinker)))
          (if (car contract-err)
              (let ((info (car contract-err)))
                (error (car info) (cadr info) (caddr info) (cadddr info))))
          ok))))

(define test-property/shrink
  (case-lambda
    ((prop gen-list)
     (%prop-ext-test-property/shrink "test-property/shrink" prop gen-list 100))
    ((a b c)
     (if (procedure? a)
         (%prop-ext-test-property/shrink "test-property/shrink" a b c)
         (%prop-ext-test-property/shrink a b c 100)))
    ((name prop gen-list runs)
     (%prop-ext-test-property/shrink name prop gen-list runs))))
