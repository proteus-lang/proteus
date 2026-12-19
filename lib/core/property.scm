;;; =======================================================================
;;; Proteus Standard Library: Property Testing (SRFI 252)
;;; Conforms to DSN-33 Architecture Specification & Issues #821, #1177
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §1. Deterministic PRNG & Seed Management
;; ---------------------------------------------------------------------

(define *property-random-seed* (box 123456789))

(define (property-random-seed-set! seed)
  (let ((s (if (= seed 0)
               123456789
               (if (< seed 0) (- 0 seed) seed))))
    (set-box! *property-random-seed* s)
    s))

(define (property-random-seed-get)
  (unbox *property-random-seed*))

(define (%property-bitwise-xor a b)
  (- (bitwise-ior a b) (bitwise-and a b)))

(define (%property-next-random!)
  (let* ((seed (unbox *property-random-seed*))
         ;; Marsaglia Xorshift32 on 31-bit positive integers
         (x1 (%property-bitwise-xor seed (bitwise-and (* seed 8192) 2147483647)))
         (x2 (%property-bitwise-xor x1 (quotient x1 131072)))
         (x3 (%property-bitwise-xor x2 (bitwise-and (* x2 32) 2147483647)))
         (next (if (= x3 0) 123456789 x3)))
    (set-box! *property-random-seed* next)
    next))

(define (%property-random-range low high)
  (if (= low high)
      low
      (let* ((lo (if (< low high) low high))
             (hi (if (< low high) high low))
             (range (+ (- hi lo) 1)))
        (+ lo (modulo (%property-next-random!) range)))))

(define (%property-random-boolean)
  (= (modulo (%property-next-random!) 2) 0))

;; ---------------------------------------------------------------------
;; §2. Built-in Type Generators (SRFI 252 & SRFI 158)
;; ---------------------------------------------------------------------

(define (boolean-generator)
  (lambda () (%property-random-boolean)))

(define char-generator
  (case-lambda
    (() (char-generator #\space #\~))
    ((min-c max-c)
     (let ((lo (char->integer min-c))
           (hi (char->integer max-c)))
       (lambda ()
         (integer->char (%property-random-range lo hi)))))))

(define string-generator
  (case-lambda
    (() (string-generator (char-generator) 16))
    ((c-gen) (string-generator c-gen 16))
    ((c-gen max-len)
     (lambda ()
       (let* ((cap (if (< max-len 0) 0 (if (> max-len 32) 32 max-len)))
              (len (%property-random-range 0 cap))
              (s (make-string len)))
         (let loop ((i 0))
           (if (< i len)
               (let ((ch (c-gen)))
                 (if (eof-object? ch)
                     (eof-object)
                     (begin
                       (string-set! s i ch)
                       (loop (+ i 1)))))
               s)))))))

(define (%property-ident-char-generator)
  (let ((chars "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_+-*/"))
    (lambda ()
      (string-ref chars (%property-random-range 0 (- (string-length chars) 1))))))

(define symbol-generator
  (case-lambda
    (() (symbol-generator 8))
    ((max-len)
     (let ((c-gen (%property-ident-char-generator))
           (init-chars "abcdefghijklmnopqrstuvwxyz"))
       (lambda ()
         (let* ((cap (if (< max-len 1) 1 (if (> max-len 32) 32 max-len)))
                (len (%property-random-range 1 cap))
                (s (make-string len)))
           (string-set! s 0 (string-ref init-chars (%property-random-range 0 (- (string-length init-chars) 1))))
           (let loop ((i 1))
             (if (< i len)
                 (begin
                   (string-set! s i (c-gen))
                   (loop (+ i 1)))
                 (string->symbol s)))))))))

(define bytevector-generator
  (case-lambda
    (() (bytevector-generator 16))
    ((max-len)
     (lambda ()
       (let* ((cap (if (< max-len 0) 0 (if (> max-len 32) 32 max-len)))
              (len (%property-random-range 0 cap))
              (bv (make-bytevector len)))
         (let loop ((i 0))
           (if (< i len)
               (begin
                 (bytevector-u8-set! bv i (%property-random-range 0 255))
                 (loop (+ i 1)))
               bv)))))))

(define (%property-filter-range candidates lo hi)
  (let loop ((xs candidates) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((v (car xs)))
          (if (and (>= v lo) (<= v hi))
              (loop (cdr xs) (cons v acc))
              (loop (cdr xs) acc))))))

(define exact-integer-generator
  (case-lambda
    (() (exact-integer-generator -1000 1000))
    ((low high)
     (let* ((lo (if (< low high) low high))
            (hi (if (< low high) high low))
            (edge-cases (%property-filter-range (list 0 1 -1 lo hi) lo hi)))
       (lambda ()
         ;; 15% edge case bias strictly within [lo, hi]
         (if (and (pair? edge-cases) (< (%property-random-range 0 99) 15))
             (let ((idx (%property-random-range 0 (- (length edge-cases) 1))))
               (list-ref edge-cases idx))
             (%property-random-range lo hi)))))))

(define (exact-rational-generator)
  (let ((int-gen (exact-integer-generator -1000 1000)))
    (lambda ()
      (let ((num (int-gen))
            (den (let loop ()
                   (let ((d (int-gen)))
                     (if (= d 0) (loop) d)))))
        (/ num den)))))

(define (exact-complex-generator)
  (let ((int-gen (exact-integer-generator -1000 1000)))
    (lambda ()
      (make-rectangular (int-gen) (int-gen)))))

(define (exact-real-generator)
  (let ((int-gen (exact-integer-generator -1000 1000))
        (rat-gen (exact-rational-generator)))
    (lambda ()
      (if (%property-random-boolean)
          (int-gen)
          (rat-gen)))))

(define (exact-number-generator)
  (let ((real-gen (exact-real-generator))
        (cplx-gen (exact-complex-generator)))
    (lambda ()
      (if (%property-random-boolean)
          (real-gen)
          (cplx-gen)))))

(define (inexact-real-generator)
  (let ((int-gen (exact-integer-generator -10000 10000)))
    (lambda ()
      (inexact (/ (int-gen) 100)))))

(define (inexact-integer-generator)
  (let ((int-gen (exact-integer-generator -1000 1000)))
    (lambda ()
      (inexact (int-gen)))))

(define (inexact-rational-generator)
  (inexact-real-generator))

(define (inexact-complex-generator)
  (let ((r-gen (inexact-real-generator)))
    (lambda ()
      (make-rectangular (r-gen) (r-gen)))))

(define (inexact-number-generator)
  (let ((r-gen (inexact-real-generator))
        (c-gen (inexact-complex-generator)))
    (lambda ()
      (if (%property-random-boolean)
          (r-gen)
          (c-gen)))))

(define (pair-generator car-gen cdr-gen)
  (lambda ()
    (let ((a (car-gen)))
      (if (eof-object? a)
          (eof-object)
          (let ((d (cdr-gen)))
            (if (eof-object? d)
                (eof-object)
                (cons a d)))))))

(define list-generator
  (case-lambda
    ((elem-gen) (list-generator elem-gen 16))
    ((elem-gen max-len)
     (lambda ()
       (let* ((cap (if (< max-len 0) 0 (if (> max-len 32) 32 max-len)))
              (len (%property-random-range 0 cap)))
         (let loop ((i 0) (acc '()))
           (if (< i len)
               (let ((v (elem-gen)))
                 (if (eof-object? v)
                     (eof-object)
                     (loop (+ i 1) (cons v acc))))
               acc)))))))

(define vector-generator
  (case-lambda
    ((elem-gen) (vector-generator elem-gen 16))
    ((elem-gen max-len)
     (lambda ()
       (let* ((cap (if (< max-len 0) 0 (if (> max-len 32) 32 max-len)))
              (len (%property-random-range 0 cap))
              (vec (make-vector len)))
         (let loop ((i 0))
           (if (< i len)
               (let ((v (elem-gen)))
                 (if (eof-object? v)
                     (eof-object)
                     (begin
                       (vector-set! vec i v)
                       (loop (+ i 1)))))
               vec)))))))

(define sexpr-generator
  (case-lambda
    (() (sexpr-generator 4))
    ((max-depth)
     (let ((sym-gen (symbol-generator 6))
           (int-gen (exact-integer-generator -100 100))
           (bool-gen (boolean-generator))
           (str-gen (string-generator (char-generator #\a #\z) 6)))
       (define (gen-atom)
         (case (%property-random-range 0 3)
           ((0) (sym-gen))
           ((1) (int-gen))
           ((2) (bool-gen))
           (else (str-gen))))
       (define (gen-expr depth)
         (if (or (<= depth 0) (< (%property-random-range 0 99) 45))
             (gen-atom)
             (let ((len (%property-random-range 0 4)))
               (let loop ((i 0) (acc '()))
                 (if (< i len)
                     (loop (+ i 1) (cons (gen-expr (- depth 1)) acc))
                     acc)))))
       (lambda ()
         (gen-expr max-depth))))))

;; ---------------------------------------------------------------------
;; §3. Property Testing Execution Engine
;; ---------------------------------------------------------------------

(define (%test-property-eval prop args)
  (guard (ex (else (cons 'property-exception ex)))
    (apply prop args)))

(define (%test-property-report-fail name iter seed args res)
  (write-string "\n*** Property test failed: ")
  (display name)
  (write-string "\n  Iteration:      ")
  (display iter)
  (write-string "\n  Seed:           ")
  (display seed)
  (write-string "\n  Counterexample: ")
  (write args)
  (write-string "\n  Result:         ")
  (write res)
  (newline)
  (flush-output-port))

(define (%property-valid-gen-list? xs)
  (and (list? xs)
       (let loop ((rest xs))
         (cond
           ((null? rest) #t)
           ((procedure? (car rest)) (loop (cdr rest)))
           (else #f)))))

(define (%property-validate-args prop gen-list runs)
  (if (not (procedure? prop))
      (error "test-property: expected procedure for property" prop))
  (if (not (%property-valid-gen-list? gen-list))
      (error "test-property: expected list of generator procedures" gen-list))
  (if (not (and (integer? runs) (exact? runs) (> runs 0)))
      (error "test-property: expected positive exact integer for runs" runs)))

(define (%property-draw-args gen-list)
  (let loop ((gs gen-list) (acc '()))
    (if (null? gs)
        (cons 'property-args (reverse acc))
        (let ((v ((car gs))))
          (if (eof-object? v)
              (cons 'property-eof #f)
              (loop (cdr gs) (cons v acc)))))))

(define (%property-exception-matches? expected-type ex)
  (cond
    ((eq? expected-type #t) #t)
    ((procedure? expected-type) (if (expected-type ex) #t #f))
    (else (equal? expected-type ex))))

(define (%property-record-result! runner seed args)
  (if runner
      (begin
        (test-result-set! runner 'counterexample args)
        (test-result-set! runner 'random-seed seed))))

(define (%property-run-loop name prop gen-list runs expect-kind expected-type initial-seed runner contract-err)
  (let loop ((i 1))
    (if (> i runs)
        #t
        (let ((drawn (%property-draw-args gen-list)))
          (if (eq? (car drawn) 'property-eof)
              (begin
                (set-car! contract-err
                          (list "test-property: generator exhausted before completing runs" name i runs))
                #f)
              (let* ((args (cdr drawn))
                     (res (%test-property-eval prop args)))
                (cond
                  ;; Normal evaluation returned value (no exception)
                  ((not (and (pair? res) (eq? (car res) 'property-exception)))
                   (if (or (eq? expect-kind 'error)
                           (eq? expect-kind 'error-type))
                       ;; Expected exception, but got normal value -> FAIL
                       (begin
                         (%property-record-result! runner initial-seed args)
                         (%test-property-report-fail name i initial-seed args "Expected exception, but returned normal value")
                         #f)
                       (if res
                           (loop (+ i 1))
                           (begin
                             (%property-record-result! runner initial-seed args)
                             (%test-property-report-fail name i initial-seed args #f)
                             #f))))
                  ;; Exception was captured
                  (else
                   (let ((ex (cdr res)))
                     (if (or (eq? expect-kind 'error)
                             (and (eq? expect-kind 'error-type)
                                  (%property-exception-matches? expected-type ex)))
                         (loop (+ i 1))
                         (begin
                           (%property-record-result! runner initial-seed args)
                           (%test-property-report-fail name i initial-seed args (cons 'exception ex))
                           #f)))))))))))

(define (%property-run-expect-fail name prop gen-list runs initial-seed runner contract-err)
  ;; SRFI 252 semantics: test-property-expect-fail expects ALL inputs to fail.
  ;; Returns #t to test-assert on unexpected pass (XPASS), #f when all runs fail (XFAIL).
  (let ((last-fail-args (cons '() '())))
    (let loop ((i 1))
      (if (> i runs)
          (begin
            (%property-record-result! runner initial-seed (car last-fail-args))
            #f)
          (let ((drawn (%property-draw-args gen-list)))
            (if (eq? (car drawn) 'property-eof)
                (begin
                  (set-car! contract-err
                            (list "test-property: generator exhausted before completing runs" name i runs))
                  #f)
                (let* ((args (cdr drawn))
                       (res (%test-property-eval prop args)))
                  (if (and (not (and (pair? res) (eq? (car res) 'property-exception)))
                           res)
                      ;; Unexpected truthy result -> XPASS
                      (begin
                        (%property-record-result! runner initial-seed args)
                        (%test-property-report-fail name i initial-seed args "Expected all runs to fail, but returned truthy value")
                        #t)
                      (begin
                        (set-car! last-fail-args args)
                        (loop (+ i 1)))))))))))

(define (%property-raise-contract-error err-info)
  (error (car err-info) (cadr err-info) (caddr err-info) (cadddr err-info)))

(define (%test-property-core name prop gen-list runs expect-kind expected-type)
  (%property-validate-args prop gen-list runs)
  (let ((runner (test-runner-current))
        (initial-seed (property-random-seed-get)))
    (cond
      ((eq? expect-kind 'skip)
       (if runner
           (let ((armed (cons #t '())))
             (test-skip (lambda (r)
                          (if (car armed)
                              (begin (set-car! armed #f) #t)
                              #f)))
             (test-assert name #t)
             (set-car! armed #f)))
       #t)
      ((eq? expect-kind 'xfail)
       (if runner
           (let ((armed (cons #t '()))
                 (outcome (cons #t '()))
                 (contract-err (cons #f '())))
             (test-expect-fail (lambda (r)
                                 (if (car armed)
                                     (begin (set-car! armed #f) #t)
                                     #f)))
             (test-assert name
               (let ((xpass? (%property-run-expect-fail name prop gen-list runs initial-seed runner contract-err)))
                 (set-car! outcome (not xpass?))
                 xpass?))
             (set-car! armed #f)
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (car outcome))
           (let* ((contract-err (cons #f '()))
                  (xpass? (%property-run-expect-fail name prop gen-list runs initial-seed #f contract-err)))
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (not xpass?))))
      (else
       (if runner
           (let ((outcome (cons #t '()))
                 (contract-err (cons #f '())))
             (test-assert name
               (let ((ok (%property-run-loop name prop gen-list runs expect-kind expected-type initial-seed runner contract-err)))
                 (set-car! outcome ok)
                 ok))
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (car outcome))
           (let* ((contract-err (cons #f '()))
                  (ok (%property-run-loop name prop gen-list runs expect-kind expected-type initial-seed #f contract-err)))
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             ok))))))

(define test-property
  (case-lambda
    ((prop gen-list)
     (%test-property-core "test-property" prop gen-list 100 'pass #f))
    ((a b c)
     (if (procedure? a)
         (%test-property-core "test-property" a b c 'pass #f)
         (%test-property-core a b c 100 'pass #f)))
    ((name prop gen-list runs)
     (%test-property-core name prop gen-list runs 'pass #f))))

(define test-property-expect-fail
  (case-lambda
    ((prop gen-list)
     (%test-property-core "test-property-expect-fail" prop gen-list 100 'xfail #f))
    ((a b c)
     (if (procedure? a)
         (%test-property-core "test-property-expect-fail" a b c 'xfail #f)
         (%test-property-core a b c 100 'xfail #f)))
    ((name prop gen-list runs)
     (%test-property-core name prop gen-list runs 'xfail #f))))

(define test-property-skip
  (case-lambda
    ((prop gen-list)
     (%test-property-core "test-property-skip" prop gen-list 100 'skip #f))
    ((a b c)
     (if (procedure? a)
         (%test-property-core "test-property-skip" a b c 'skip #f)
         (%test-property-core a b c 100 'skip #f)))
    ((name prop gen-list runs)
     (%test-property-core name prop gen-list runs 'skip #f))))

(define test-property-error
  (case-lambda
    ((prop gen-list)
     (%test-property-core "test-property-error" prop gen-list 100 'error #f))
    ((a b c)
     (if (procedure? a)
         (%test-property-core "test-property-error" a b c 'error #f)
         (%test-property-core a b c 100 'error #f)))
    ((name prop gen-list runs)
     (%test-property-core name prop gen-list runs 'error #f))))

(define test-property-error-type
  (case-lambda
    ((error-type prop gen-list)
     (%test-property-core "test-property-error-type" prop gen-list 100 'error-type error-type))
    ((error-type a b c)
     (if (procedure? a)
         (%test-property-core "test-property-error-type" a b c 'error-type error-type)
         (%test-property-core a b c 100 'error-type error-type)))
    ((error-type name prop gen-list runs)
     (%test-property-core name prop gen-list runs 'error-type error-type))))

;; ---------------------------------------------------------------------
;; §4. SRFI 64 Integration & Custom Test Runner
;; ---------------------------------------------------------------------

(define (property-test-runner)
  (test-runner-simple))
