;;; =======================================================================
;;; Proteus Standard Library: Property Testing (SRFI 252)
;;; Conforms to DSN-33 Architecture Specification & Issues #821, #1177, #1178
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §1. Internal Helpers & SRFI 194 Integration
;; ---------------------------------------------------------------------

;; Proteus fixnum bounds (signed 59-bit tagged fixnum: [-2^58, 2^58 - 1]).
(define *property-fixnum-max* 288230376151711743)
(define *property-fixnum-min* -288230376151711744)
(define *property-bignum-pos* 288230376151711744)
(define *property-bignum-neg* -288230376151711745)
(define *property-two-pow-64* 18446744073709551616)
(define *property-neg-two-pow-64* -18446744073709551616)

(define *property-default-max-length* 100)

(define (%property-int-gen lo hi)
  ;; Inclusive [lo, hi] uniform exact integer generator via SRFI 194.
  (make-random-integer-generator lo (+ hi 1)))

(define (%property-edge-then edge-list gen)
  ;; Emits elements of edge-list in deterministic order, then delegates to gen.
  ;; Equivalent to SRFI 158 (gappend (list->generator edge-list) gen), implemented
  ;; inline so lib/core/property.scm does not require lib/core/generator.scm.
  (let ((cell (cons edge-list '())))
    (lambda ()
      (let ((cur (car cell)))
        (if (pair? cur)
            (let ((v (car cur)))
              (set-car! cell (cdr cur))
              v)
            (gen))))))

(define (%property-check-nonneg-exact-int who x)
  (if (not (and (integer? x) (exact? x) (>= x 0)))
      (error (string-append who ": expected non-negative exact integer") x)))

(define (%property-check-procedure who x)
  (if (not (procedure? x))
      (error (string-append who ": expected procedure") x)))

(define (%property-check-exact-int who x)
  (if (not (and (integer? x) (exact? x)))
      (error (string-append who ": expected exact integer") x)))

(define (%property-check-char who x)
  (if (not (char? x))
      (error (string-append who ": expected char") x)))

(define (%property-filter-range-dedup candidates lo hi)
  (let loop ((xs candidates) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((v (car xs)))
          (if (and (>= v lo) (<= v hi) (not (member v acc)))
              (loop (cdr xs) (cons v acc))
              (loop (cdr xs) acc))))))

(define (%property-capture-random-state)
  (random-source-state-ref (current-random-source)))

;; Returns the active SRFI 64 runner or #f. Uses the procedure test-runner-get
;; (not a direct call of the parameter object test-runner-current) so AOT
;; on-demand library compilation links against proteus_fn_test_runner_get.
(define (%property-current-runner)
  (guard (ex (else #f))
    (test-runner-get)))

;; ---------------------------------------------------------------------
;; §2. Built-in Type Generators (SRFI 252)
;; ---------------------------------------------------------------------

(define (boolean-generator)
  (let ((b-gen (make-random-boolean-generator)))
    (%property-edge-then '(#t #f) b-gen)))

(define (%property-unicode-char-gen)
  (let ((bool-gen (make-random-boolean-generator))
        (ascii-gen (%property-int-gen 32 126))
        (uni-gen (%property-int-gen 0 #x10FFFF)))
    (lambda ()
      (if (bool-gen)
          (integer->char (ascii-gen))
          (let loop ()
            (let ((cp (uni-gen)))
              (if (and (>= cp #xD800) (<= cp #xDFFF))
                  (loop)
                  (integer->char cp))))))))

(define char-generator
  (case-lambda
    (()
     (%property-edge-then (list #\null) (%property-unicode-char-gen)))
    ((min-c max-c)
     (%property-check-char "char-generator" min-c)
     (%property-check-char "char-generator" max-c)
     (let* ((a (char->integer min-c))
            (b (char->integer max-c))
            (lo (if (<= a b) a b))
            (hi (if (<= a b) b a))
            (int-gen (%property-int-gen lo hi))
            (edges (if (= lo hi)
                       (list (integer->char lo))
                       (list (integer->char lo) (integer->char hi)))))
       (%property-edge-then
        edges
        (lambda ()
          (integer->char (int-gen))))))))

(define string-generator
  (case-lambda
    (() (string-generator (char-generator) *property-default-max-length*))
    ((c-gen) (string-generator c-gen *property-default-max-length*))
    ((c-gen max-len)
     (%property-check-procedure "string-generator" c-gen)
     (%property-check-nonneg-exact-int "string-generator" max-len)
     (if (= max-len 0)
         (lambda () "")
         (let ((len-gen (%property-int-gen 1 max-len)))
           (%property-edge-then
            '("")
            (lambda ()
              (let* ((len (len-gen))
                     (s (make-string len)))
                (let loop ((i 0))
                  (if (< i len)
                      (let ((ch (c-gen)))
                        (if (eof-object? ch)
                            (eof-object)
                            (begin
                              (string-set! s i ch)
                              (loop (+ i 1)))))
                      s))))))))))

(define symbol-generator
  (case-lambda
    (() (symbol-generator *property-default-max-length*))
    ((max-len)
     (%property-check-nonneg-exact-int "symbol-generator" max-len)
     (let ((empty-sym (string->symbol "")))
       (if (= max-len 0)
           (lambda () empty-sym)
           (let* ((init-chars "abcdefghijklmnopqrstuvwxyz")
                  (rest-chars "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_+-*/")
                  (init-gen (%property-int-gen 0 (- (string-length init-chars) 1)))
                  (rest-gen (%property-int-gen 0 (- (string-length rest-chars) 1)))
                  (len-gen (%property-int-gen 1 max-len)))
             (%property-edge-then
              (list empty-sym)
              (lambda ()
                (let* ((len (len-gen))
                       (s (make-string len)))
                  (string-set! s 0 (string-ref init-chars (init-gen)))
                  (let loop ((i 1))
                    (if (< i len)
                        (begin
                          (string-set! s i (string-ref rest-chars (rest-gen)))
                          (loop (+ i 1)))
                        (string->symbol s))))))))))))

(define bytevector-generator
  (case-lambda
    (() (bytevector-generator *property-default-max-length*))
    ((max-len)
     (%property-check-nonneg-exact-int "bytevector-generator" max-len)
     (if (= max-len 0)
         (lambda () (make-bytevector 0))
         (let ((len-gen (%property-int-gen 1 max-len))
               (byte-gen (%property-int-gen 0 255)))
           (%property-edge-then
            (list (make-bytevector 0))
            (lambda ()
              (let* ((len (len-gen))
                     (bv (make-bytevector len)))
                (let loop ((i 0))
                  (if (< i len)
                      (begin
                        (bytevector-u8-set! bv i (byte-gen))
                        (loop (+ i 1)))
                      bv))))))))))

;; ---------------------------------------------------------------------
;; §3. Numeric Generators (Exact, Inexact, and General)
;; ---------------------------------------------------------------------

(define exact-integer-generator
  (case-lambda
    (()
     (let* ((small-gen (%property-int-gen -1000 1000))
            (wide-gen (make-random-integer-generator *property-neg-two-pow-64* *property-two-pow-64*))
            (mix-gen (gsampling small-gen wide-gen))
            (edges (list 0 1 -1
                         *property-fixnum-max*
                         *property-fixnum-min*
                         *property-bignum-pos*
                         *property-bignum-neg*)))
       (%property-edge-then edges mix-gen)))
    ((low high)
     (%property-check-exact-int "exact-integer-generator" low)
     (%property-check-exact-int "exact-integer-generator" high)
     (let* ((lo (if (<= low high) low high))
            (hi (if (<= low high) high low))
            (edges (%property-filter-range-dedup (list 0 1 -1 lo hi) lo hi))
            (int-gen (%property-int-gen lo hi)))
       (%property-edge-then edges int-gen)))))

(define (exact-rational-generator)
  (let ((num-gen (%property-int-gen -1000 1000))
        (den-gen (%property-int-gen -1000 1000)))
    (%property-edge-then
     '(0 1 -1 1/2 -1/2)
     (lambda ()
       (let ((num (num-gen))
             (den (let loop ()
                    (let ((d (den-gen)))
                      (if (= d 0) (loop) d)))))
         (/ num den))))))

(define (exact-real-generator)
  (gsampling (exact-integer-generator) (exact-rational-generator)))

(define (exact-integer-complex-generator)
  (let ((re-gen (%property-int-gen -1000 1000))
        (im-gen (%property-int-gen -1000 1000))
        (edges (list 0 1 -1
                     (make-rectangular 0 1)
                     (make-rectangular 0 -1)
                     (make-rectangular 1 1)
                     (make-rectangular -1 -1))))
    (%property-edge-then
     edges
     (lambda ()
       (make-rectangular (re-gen) (im-gen))))))

(define (exact-complex-generator)
  (let ((re-gen (exact-rational-generator))
        (im-gen (exact-rational-generator))
        (edges (list 0 1 -1
                     (make-rectangular 0 1)
                     (make-rectangular 0 -1)
                     (make-rectangular 1/2 1/2)
                     (make-rectangular -1/2 -1/2))))
    (%property-edge-then
     edges
     (lambda ()
       (make-rectangular (re-gen) (im-gen))))))

(define (exact-number-generator)
  (gsampling (exact-real-generator) (exact-complex-generator)))

(define (inexact-integer-generator)
  (let ((int-gen (%property-int-gen -1000000 1000000)))
    (%property-edge-then
     '(0.0 -0.0 1.0 -1.0)
     (lambda ()
       (inexact (int-gen))))))

(define (inexact-rational-generator)
  (let ((real-gen (make-random-real-generator -1000000.0 1000000.0)))
    (%property-edge-then
     '(0.0 -0.0 1.0 -1.0 0.5 -0.5)
     real-gen)))

(define (inexact-real-generator)
  (let* ((wide-gen (make-random-real-generator -1000000.0 1000000.0))
         (unit-gen (make-random-real-generator -1.0 1.0))
         (mix-gen (gsampling wide-gen unit-gen)))
    (%property-edge-then
     '(0.0 -0.0 1.0 -1.0 0.5 -0.5 +inf.0 -inf.0 +nan.0)
     mix-gen)))

(define (inexact-complex-generator)
  (let ((re-gen (make-random-real-generator -1000000.0 1000000.0))
        (im-gen (make-random-real-generator -1000000.0 1000000.0))
        (edges (list (make-rectangular 0.0 0.0)
                     (make-rectangular 1.0 0.0)
                     (make-rectangular 0.0 1.0)
                     (make-rectangular +inf.0 +inf.0)
                     (make-rectangular +nan.0 +nan.0))))
    (%property-edge-then
     edges
     (lambda ()
       (make-rectangular (re-gen) (im-gen))))))

(define (inexact-number-generator)
  (gsampling (inexact-real-generator) (inexact-complex-generator)))

(define (integer-generator)
  (gsampling (exact-integer-generator) (inexact-integer-generator)))

(define (rational-generator)
  (gsampling (exact-rational-generator) (inexact-rational-generator)))

(define (real-generator)
  (gsampling (exact-real-generator) (inexact-real-generator)))

(define (complex-generator)
  (gsampling (exact-complex-generator) (inexact-complex-generator)))

(define (number-generator)
  (gsampling (exact-number-generator) (inexact-number-generator)))

;; ---------------------------------------------------------------------
;; §4. Compound & Higher-Order Generators (*-generator-of)
;; ---------------------------------------------------------------------

(define list-generator-of
  (case-lambda
    ((subgen) (list-generator-of subgen *property-default-max-length*))
    ((subgen max-len)
     (%property-check-procedure "list-generator-of" subgen)
     (%property-check-nonneg-exact-int "list-generator-of" max-len)
     (if (= max-len 0)
         (lambda () '())
         (let ((len-gen (%property-int-gen 1 max-len)))
           (%property-edge-then
            '(())
            (lambda ()
              (let ((len (len-gen)))
                (let loop ((i 0) (acc '()))
                  (if (< i len)
                      (let ((v (subgen)))
                        (if (eof-object? v)
                            (eof-object)
                            (loop (+ i 1) (cons v acc))))
                      (reverse acc)))))))))))

(define vector-generator-of
  (case-lambda
    ((subgen) (vector-generator-of subgen *property-default-max-length*))
    ((subgen max-len)
     (%property-check-procedure "vector-generator-of" subgen)
     (%property-check-nonneg-exact-int "vector-generator-of" max-len)
     (if (= max-len 0)
         (lambda () '#())
         (let ((len-gen (%property-int-gen 1 max-len)))
           (%property-edge-then
            '(#())
            (lambda ()
              (let* ((len (len-gen))
                     (vec (make-vector len)))
                (let loop ((i 0))
                  (if (< i len)
                      (let ((v (subgen)))
                        (if (eof-object? v)
                            (eof-object)
                            (begin
                              (vector-set! vec i v)
                              (loop (+ i 1)))))
                      vec))))))))))

(define pair-generator-of
  (case-lambda
    ((subgen)
     (%property-check-procedure "pair-generator-of" subgen)
     (pair-generator-of subgen subgen))
    ((car-gen cdr-gen)
     (%property-check-procedure "pair-generator-of" car-gen)
     (%property-check-procedure "pair-generator-of" cdr-gen)
     (lambda ()
       (let ((a (car-gen)))
         (if (eof-object? a)
             (eof-object)
             (let ((d (cdr-gen)))
               (if (eof-object? d)
                   (eof-object)
                   (cons a d)))))))))

(define (procedure-generator-of subgen)
  (%property-check-procedure "procedure-generator-of" subgen)
  (lambda ()
    (lambda args
      (subgen))))

;; ---------------------------------------------------------------------
;; §5. Property Testing Execution Engine & SRFI 64 Runner Integration
;; ---------------------------------------------------------------------

(define (%test-property-eval prop args)
  (guard (ex (else (cons 'property-exception ex)))
    (apply prop args)))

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

(define (%property-record-result! runner iter runs initial-state args result err)
  (if runner
      (begin
        (test-result-set! runner 'counterexample args)
        (test-result-set! runner 'property-iteration iter)
        (test-result-set! runner 'property-runs runs)
        (test-result-set! runner 'property-result result)
        (test-result-set! runner 'property-error err)
        (test-result-set! runner 'random-source-state initial-state))))

(define (%property-run-loop name prop gen-list runs expect-kind expected-type initial-state runner contract-err)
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
                       (begin
                         (%property-record-result!
                          runner i runs initial-state args
                          "Expected exception, but returned normal value" #f)
                         #f)
                       (if res
                           (loop (+ i 1))
                           (begin
                             (%property-record-result!
                              runner i runs initial-state args #f #f)
                             #f))))
                  ;; Exception was captured
                  (else
                   (let ((ex (cdr res)))
                     (if (or (eq? expect-kind 'error)
                             (and (eq? expect-kind 'error-type)
                                  (%property-exception-matches? expected-type ex)))
                         (loop (+ i 1))
                         (begin
                           (%property-record-result!
                            runner i runs initial-state args
                            "Unexpected exception raised" ex)
                           #f)))))))))))

(define (%property-run-expect-fail name prop gen-list runs initial-state runner contract-err)
  ;; SRFI 252 semantics: test-property-expect-fail expects ALL inputs to fail.
  ;; Returns #t to test-assert on unexpected pass (XPASS), #f when all runs fail (XFAIL).
  (let ((last-fail-args (cons '() '()))
        (last-fail-iter (cons 0 '())))
    (let loop ((i 1))
      (if (> i runs)
          (begin
            (%property-record-result!
             runner (car last-fail-iter) runs initial-state (car last-fail-args) #f #f)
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
                      (begin
                        (%property-record-result!
                         runner i runs initial-state args
                         "Expected all runs to fail, but returned truthy value" #f)
                        #t)
                      (begin
                        (set-car! last-fail-args args)
                        (set-car! last-fail-iter i)
                        (loop (+ i 1)))))))))))

(define (%property-raise-contract-error err-info)
  (error (car err-info) (cadr err-info) (caddr err-info) (cadddr err-info)))

(define (%test-property-core name prop gen-list runs expect-kind expected-type)
  (%property-validate-args prop gen-list runs)
  (let ((runner (%property-current-runner))
        (initial-state (%property-capture-random-state)))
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
               (let ((xpass? (%property-run-expect-fail name prop gen-list runs initial-state runner contract-err)))
                 (set-car! outcome (not xpass?))
                 xpass?))
             (set-car! armed #f)
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (car outcome))
           (let* ((contract-err (cons #f '()))
                  (xpass? (%property-run-expect-fail name prop gen-list runs initial-state #f contract-err)))
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (not xpass?))))
      (else
       (if runner
           (let ((outcome (cons #t '()))
                 (contract-err (cons #f '())))
             (test-assert name
               (let ((ok (%property-run-loop name prop gen-list runs expect-kind expected-type initial-state runner contract-err)))
                 (set-car! outcome ok)
                 ok))
             (if (car contract-err)
                 (%property-raise-contract-error (car contract-err)))
             (car outcome))
           (let* ((contract-err (cons #f '()))
                  (ok (%property-run-loop name prop gen-list runs expect-kind expected-type initial-state #f contract-err)))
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

(define (%property-on-test-end runner)
  (let ((kind (test-result-ref runner 'result-kind))
        (runs (test-result-ref runner 'property-runs #f)))
    (if (and runs (or (eq? kind 'fail) (eq? kind 'xpass)))
        (let ((name (test-result-ref runner 'test-name "(unnamed)"))
              (iter (test-result-ref runner 'property-iteration #f))
              (args (test-result-ref runner 'counterexample '()))
              (result (test-result-ref runner 'property-result #f))
              (err (test-result-ref runner 'property-error #f))
              (state (test-result-ref runner 'random-source-state #f)))
          (display (if (eq? kind 'xpass)
                       "*** Property test unexpectedly passed: "
                       "*** Property test failed: "))
          (display name)
          (newline)
          (display "  Iteration:      ")
          (display iter)
          (display " / ")
          (display runs)
          (newline)
          (display "  Counterexample: ")
          (write args)
          (newline)
          (display "  Result:         ")
          (write result)
          (newline)
          (if err
              (begin
                (display "  Error:          ")
                (write err)
                (newline)))
          (display "  Random state:   ")
          (write state)
          (newline)
          (flush-output-port))
        (test-on-test-end-simple runner))))

(define (property-test-runner)
  (let ((runner (test-runner-simple)))
    (test-runner-on-test-end! runner %property-on-test-end)
    runner))
