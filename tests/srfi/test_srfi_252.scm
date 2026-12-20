;;; =======================================================================
;;; Proteus SRFI 252 Property Testing Test Suite (Issues #821, #1177, #1178)
;;; Verifies all 31 official exports, deterministic leading edge cases,
;;; SRFI 194 random source integration, property-test-runner formatting,
;;; test-runner-null silence, exact SRFI 64 counts, and Fail-Closed guards.
;;; =======================================================================

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (assert-equal msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display "\n  expected: ")
        (write expected)
        (display "\n  actual:   ")
        (write actual)
        (newline)
        (exit 1))))

(define (assert-eqv msg expected actual)
  (if (not (eqv? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display "\n  expected: ")
        (write expected)
        (display "\n  actual:   ")
        (write actual)
        (newline)
        (exit 1))))

(define (assert-raises msg thunk)
  (let ((raised? (guard (ex (else #t))
                   (thunk)
                   #f)))
    (assert-true msg raised?)))

(define (srfi252-test-take gen n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons (gen) acc))
        (reverse acc))))

(define (srfi252-test-all-satisfy? xs pred)
  (let loop ((rest xs))
    (cond
      ((null? rest) #t)
      ((pred (car rest)) (loop (cdr rest)))
      (else #f))))

(define (srfi252-test-string-contains? haystack needle)
  (let ((hlen (string-length haystack))
        (nlen (string-length needle)))
    (let loop ((i 0))
      (cond
        ((> (+ i nlen) hlen) #f)
        ((string=? (substring haystack i (+ i nlen)) needle) #t)
        (else (loop (+ i 1)))))))

;; Exact SRFI 64 check helper for standalone AOT test execution
(define (%srfi252-assert-runner-counts msg r p f s xf xp)
  (assert-equal (string-append msg " pass-count") p (test-runner-pass-count r))
  (assert-equal (string-append msg " fail-count") f (test-runner-fail-count r))
  (assert-equal (string-append msg " skip-count") s (test-runner-skip-count r))
  (assert-equal (string-append msg " xfail-count") xf (test-runner-xfail-count r))
  (assert-equal (string-append msg " xpass-count") xp (test-runner-xpass-count r)))

;; ---------------------------------------------------------------------
;; Test 1: All 31 Official Exports Present & Type Predicates
;; ---------------------------------------------------------------------
(display "--- Test 1: All 31 Official Exports & Type Predicates ---\n")
(random-source-pseudo-randomize! default-random-source 2026 1178)

(assert-true "all 31 symbols are procedures"
  (srfi252-test-all-satisfy?
   (list test-property test-property-expect-fail test-property-skip
         test-property-error test-property-error-type property-test-runner
         boolean-generator bytevector-generator char-generator string-generator
         symbol-generator complex-generator integer-generator number-generator
         rational-generator real-generator exact-complex-generator
         exact-integer-complex-generator exact-integer-generator
         exact-number-generator exact-rational-generator exact-real-generator
         inexact-complex-generator inexact-integer-generator
         inexact-number-generator inexact-rational-generator
         inexact-real-generator list-generator-of pair-generator-of
         procedure-generator-of vector-generator-of)
   procedure?))

(assert-true "property-test-runner returns runner" (test-runner? (property-test-runner)))

;; Basic types
(assert-true "boolean-generator produces booleans"
  (srfi252-test-all-satisfy? (srfi252-test-take (boolean-generator) 40) boolean?))
(assert-true "bytevector-generator produces bytevectors"
  (srfi252-test-all-satisfy? (srfi252-test-take (bytevector-generator) 30) bytevector?))
(assert-true "char-generator produces valid non-surrogate chars"
  (srfi252-test-all-satisfy? (srfi252-test-take (char-generator) 60)
                             (lambda (c)
                               (and (char? c)
                                    (let ((cp (char->integer c)))
                                      (or (< cp #xD800) (> cp #xDFFF)))))))
(assert-true "string-generator produces strings"
  (srfi252-test-all-satisfy? (srfi252-test-take (string-generator) 30) string?))
(assert-true "symbol-generator produces symbols"
  (srfi252-test-all-satisfy? (srfi252-test-take (symbol-generator) 30) symbol?))

;; Exact numeric types
(assert-true "exact-integer-generator produces exact integers"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-integer-generator) 50)
                             (lambda (x) (and (integer? x) (exact? x)))))
(assert-true "exact-integer-generator bounds strictly respected"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-integer-generator 10 20) 200)
                             (lambda (x) (and (integer? x) (exact? x) (>= x 10) (<= x 20)))))
(assert-true "exact-rational-generator produces exact rationals"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-rational-generator) 50)
                             (lambda (x) (and (rational? x) (exact? x)))))
(assert-true "exact-real-generator produces exact reals"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-real-generator) 50)
                             (lambda (x) (and (real? x) (exact? x)))))
(assert-true "exact-integer-complex-generator produces exact Gaussian integers"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-integer-complex-generator) 50)
                             (lambda (z)
                               (and (complex? z) (exact? z)
                                    (integer? (real-part z)) (exact? (real-part z))
                                    (integer? (imag-part z)) (exact? (imag-part z))))))
(assert-true "exact-complex-generator produces exact complexes including non-integers"
  (let ((xs (srfi252-test-take (exact-complex-generator) 60)))
    (and (srfi252-test-all-satisfy? xs (lambda (z) (and (complex? z) (exact? z))))
         (let loop ((rest xs))
           (cond
             ((null? rest) #f)
             ((not (integer? (real-part (car rest)))) #t)
             (else (loop (cdr rest))))))))
(assert-true "exact-number-generator produces exact numbers"
  (srfi252-test-all-satisfy? (srfi252-test-take (exact-number-generator) 50)
                             (lambda (x) (and (number? x) (exact? x)))))

;; Inexact numeric types
(assert-true "inexact-integer-generator produces inexact integers"
  (srfi252-test-all-satisfy? (srfi252-test-take (inexact-integer-generator) 50)
                             (lambda (x) (and (integer? x) (inexact? x)))))
(assert-true "inexact-rational-generator produces finite inexact rationals"
  (srfi252-test-all-satisfy? (srfi252-test-take (inexact-rational-generator) 80)
                             (lambda (x) (and (rational? x) (inexact? x) (finite? x)))))
(assert-true "inexact-real-generator produces inexact reals"
  (srfi252-test-all-satisfy? (srfi252-test-take (inexact-real-generator) 50)
                             (lambda (x) (and (real? x) (inexact? x)))))
(assert-true "inexact-complex-generator produces inexact complexes"
  (srfi252-test-all-satisfy? (srfi252-test-take (inexact-complex-generator) 50)
                             (lambda (z) (and (complex? z) (inexact? z)))))
(assert-true "inexact-number-generator produces inexact numbers"
  (srfi252-test-all-satisfy? (srfi252-test-take (inexact-number-generator) 50)
                             (lambda (x) (and (number? x) (inexact? x)))))

;; General numeric types
(assert-true "integer-generator produces integers"
  (srfi252-test-all-satisfy? (srfi252-test-take (integer-generator) 40) integer?))
(assert-true "rational-generator produces rationals"
  (srfi252-test-all-satisfy? (srfi252-test-take (rational-generator) 40) rational?))
(assert-true "real-generator produces reals"
  (srfi252-test-all-satisfy? (srfi252-test-take (real-generator) 40) real?))
(assert-true "complex-generator produces complexes"
  (srfi252-test-all-satisfy? (srfi252-test-take (complex-generator) 40) complex?))
(assert-true "number-generator produces numbers"
  (srfi252-test-all-satisfy? (srfi252-test-take (number-generator) 40) number?))

;; Higher-order generators
(assert-true "pair-generator-of 1-arg"
  (let ((p ((pair-generator-of (boolean-generator)))))
    (and (pair? p) (boolean? (car p)) (boolean? (cdr p)))))
(assert-true "pair-generator-of 2-arg"
  (let ((p ((pair-generator-of (boolean-generator) (exact-integer-generator 0 5)))))
    (and (pair? p) (boolean? (car p)) (integer? (cdr p)) (>= (cdr p) 0) (<= (cdr p) 5))))
(assert-true "procedure-generator-of returns arbitrary-arity proc"
  (let ((f ((procedure-generator-of (lambda () 42)))))
    (and (procedure? f) (= (f) 42) (= (f 1) 42) (= (f 1 2 3) 42))))
(display "  [PASS] All 31 exports and generator types verified.\n")

;; ---------------------------------------------------------------------
;; Test 2: Deterministic Leading Edge Cases & Unclamped max-length
;; ---------------------------------------------------------------------
(display "--- Test 2: Leading Edge Cases & Unclamped max-length ---\n")
(random-source-pseudo-randomize! default-random-source 7 13)

(assert-equal "boolean edges" '(#t #f) (srfi252-test-take (boolean-generator) 2))
(assert-equal "exact-integer first 3 edges" '(0 1 -1) (srfi252-test-take (exact-integer-generator) 3))
(assert-equal "exact-integer fixnum/bignum edges"
              '(0 1 -1 288230376151711743 -288230376151711744 288230376151711744 -288230376151711745)
              (srfi252-test-take (exact-integer-generator) 7))
(assert-equal "exact-rational edges" '(0 1 -1 1/2 -1/2) (srfi252-test-take (exact-rational-generator) 5))
(assert-equal "list-generator-of edge" '() ((list-generator-of (boolean-generator) 10)))
(assert-equal "vector-generator-of edge" '#() ((vector-generator-of (boolean-generator) 10)))
(assert-equal "string-generator edge" "" ((string-generator)))
(assert-equal "bytevector-generator edge" (make-bytevector 0) ((bytevector-generator)))
(assert-equal "char-generator edge" #\null ((char-generator)))
(assert-equal "symbol-generator edge" (string->symbol "") ((symbol-generator)))

;; Inexact edge sequences checked with eqv? / predicates (-0.0 & +nan.0)
(let ((ii (srfi252-test-take (inexact-integer-generator) 4)))
  (assert-eqv "inexact-integer[0]" 0.0 (list-ref ii 0))
  (assert-eqv "inexact-integer[1]" -0.0 (list-ref ii 1))
  (assert-eqv "inexact-integer[2]" 1.0 (list-ref ii 2))
  (assert-eqv "inexact-integer[3]" -1.0 (list-ref ii 3)))

(let ((ir (srfi252-test-take (inexact-real-generator) 9)))
  (assert-eqv "inexact-real[0]" 0.0 (list-ref ir 0))
  (assert-eqv "inexact-real[1]" -0.0 (list-ref ir 1))
  (assert-eqv "inexact-real[2]" 1.0 (list-ref ir 2))
  (assert-eqv "inexact-real[3]" -1.0 (list-ref ir 3))
  (assert-eqv "inexact-real[4]" 0.5 (list-ref ir 4))
  (assert-eqv "inexact-real[5]" -0.5 (list-ref ir 5))
  (assert-eqv "inexact-real[6]" +inf.0 (list-ref ir 6))
  (assert-eqv "inexact-real[7]" -inf.0 (list-ref ir 7))
  (assert-true "inexact-real[8] is NaN" (nan? (list-ref ir 8))))

;; Verify max-length 32 hard clamp is removed
(random-source-pseudo-randomize! default-random-source 99 101)
(let ((lg (list-generator-of (boolean-generator) 200))
      (saw-over-32? #f))
  (let loop ((i 0))
    (if (< i 300)
        (let* ((xs (lg))
               (len (length xs)))
          (assert-true "list-generator-of respects max-len 200" (<= len 200))
          (if (> len 32) (set! saw-over-32? #t))
          (loop (+ i 1)))))
  (assert-true "list-generator-of yields length > 32 (no 32 clamp)" saw-over-32?))

;; Verify Fail-Closed max-length validation
(assert-raises "list-generator-of rejects negative max-len"
               (lambda () (list-generator-of (boolean-generator) -1)))
(assert-raises "list-generator-of rejects inexact max-len"
               (lambda () (list-generator-of (boolean-generator) 1.5)))
(assert-raises "vector-generator-of rejects negative max-len"
               (lambda () (vector-generator-of (boolean-generator) -1)))
(assert-raises "string-generator rejects inexact max-len"
               (lambda () (string-generator (char-generator) 2.5)))
(assert-raises "bytevector-generator rejects negative max-len"
               (lambda () (bytevector-generator -3)))
(assert-raises "symbol-generator rejects inexact max-len"
               (lambda () (symbol-generator 3.5)))
(assert-raises "pair-generator-of rejects non-procedure"
               (lambda () (pair-generator-of 123)))
(assert-raises "procedure-generator-of rejects non-procedure"
               (lambda () (procedure-generator-of 'nope)))
(display "  [PASS] Edge cases, unclamped max-length, and Fail-Closed checks verified.\n")

;; ---------------------------------------------------------------------
;; Test 3: SRFI 194 Determinism, Task-Local Isolation & State Reproduction
;; ---------------------------------------------------------------------
(display "--- Test 3: SRFI 194 Determinism & State Reproduction ---\n")
(let ((s1 (make-random-source))
      (s2 (make-random-source)))
  (random-source-pseudo-randomize! s1 42 77)
  (random-source-pseudo-randomize! s2 42 77)
  (let ((seq1 (with-random-source s1
                (lambda () (srfi252-test-take (exact-integer-generator -1000 1000) 20))))
        (seq2 (parameterize ((current-random-source s2))
                (srfi252-test-take (exact-integer-generator -1000 1000) 20))))
    (assert-equal "with-random-source == parameterize" seq1 seq2)))

;; Capture random-source-state from failing property and reproduce identical counterexample
(let ((saved-alist (cons '() '()))
      (prop (lambda (n) (< n 50))))
  (let ((r (test-runner-null)))
    (test-runner-on-test-end! r (lambda (rn) (set-car! saved-alist (test-result-alist rn))))
    (let ((src (make-random-source)))
      (random-source-pseudo-randomize! src 314 159)
      (with-random-source src
        (lambda ()
          (test-with-runner r
            (test-begin "capture-state")
            (assert-true "prop fails"
                         (not (test-property "lt-50" prop (list (exact-integer-generator 0 1000)) 500)))
            (test-end "capture-state"))))))
  (let* ((alist (car saved-alist))
         (ce-pair (assq 'counterexample alist))
         (st-pair (assq 'random-source-state alist))
         (iter-pair (assq 'property-iteration alist))
         (runs-pair (assq 'property-runs alist)))
    (assert-true "counterexample recorded" (and ce-pair (pair? (cdr ce-pair))))
    (assert-true "random-source-state recorded" (and st-pair (vector? (cdr st-pair))))
    (assert-true "property-iteration recorded" (and iter-pair (integer? (cdr iter-pair))))
    (assert-equal "property-runs recorded" 500 (cdr runs-pair))
    (let ((src2 (make-random-source))
          (saved-ce2 (cons '() '())))
      (random-source-state-set! src2 (cdr st-pair))
      (let ((r2 (test-runner-null)))
        (test-runner-on-test-end! r2 (lambda (rn) (set-car! saved-ce2 (test-result-ref rn 'counterexample))))
        (with-random-source src2
          (lambda ()
            (test-with-runner r2
              (test-begin "replay-state")
              (assert-true "replayed prop fails"
                           (not (test-property "lt-50" prop (list (exact-integer-generator 0 1000)) 500)))
              (test-end "replay-state")))))
      (assert-equal "reproduced counterexample matches" (cdr ce-pair) (car saved-ce2)))))
(display "  [PASS] Determinism, isolation, and random-source-state reproduction verified.\n")

;; ---------------------------------------------------------------------
;; Test 4: property-test-runner Formatting & test-runner-null Silence
;; ---------------------------------------------------------------------
(display "--- Test 4: property-test-runner Formatting & Silence ---\n")
(let ((out-port (open-output-string)))
  (parameterize ((current-output-port out-port))
    (let ((r (property-test-runner)))
      (test-with-runner r
        (test-begin "runner-format")
        (test-property "must-fail" (lambda (x) #f) (list (boolean-generator)) 5)
        (test-end "runner-format"))))
  (let ((txt (get-output-string out-port)))
    (assert-true "runner outputs failure header" (srfi252-test-string-contains? txt "Property test failed:"))
    (assert-true "runner outputs Iteration" (srfi252-test-string-contains? txt "Iteration:"))
    (assert-true "runner outputs Counterexample" (srfi252-test-string-contains? txt "Counterexample:"))
    (assert-true "runner outputs Random state" (srfi252-test-string-contains? txt "Random state:"))))

(let ((silent-port (open-output-string)))
  (parameterize ((current-output-port silent-port))
    (let ((r (test-runner-null)))
      (test-with-runner r
        (test-begin "runner-silent")
        (test-property "silent-fail" (lambda (x) #f) (list (boolean-generator)) 5)
        (test-property-expect-fail "silent-xpass" (lambda (x) #t) (list (boolean-generator)) 5)
        (test-property-error "silent-err-fail" (lambda (x) #t) (list (boolean-generator)) 5)
        (test-end "runner-silent"))))
  (assert-equal "test-runner-null is completely silent" "" (get-output-string silent-port)))
(display "  [PASS] property-test-runner formatting and test-runner-null silence verified.\n")

;; ---------------------------------------------------------------------
;; Test 5: Skip, Expect-Fail (all-inputs), Error, Error-Type, EOF & Exact Counts
;; ---------------------------------------------------------------------
(display "--- Test 5: SRFI 64 Exact Counts, Semantics & EOF Propagation ---\n")
(let ((r (test-runner-null))
      (err-prop (lambda (x) (error "deliberate error" x)))
      (cnt (list 0)))
  (test-with-runner r
    (test-begin "srfi-252-exact-counts")
    (assert-true "pass add-comm"
                 (test-property "add-comm"
                                (lambda (a b) (= (+ a b) (+ b a)))
                                (list (exact-integer-generator -50 50)
                                      (exact-integer-generator -50 50))
                                30))
    (assert-true "fail always-false"
                 (not (test-property "always-false" (lambda (x) #f) (list (boolean-generator)) 5)))
    (assert-true "skip1"
                 (test-property-skip "skip1" (lambda (x) #f) (list (boolean-generator)) 5))
    (assert-true "skip2"
                 (test-property-skip (lambda (x) #f) (list (boolean-generator))))
    (assert-true "xfail all-fail"
                 (test-property-expect-fail "all-fail" (lambda (x) #f) (list (boolean-generator)) 5))
    (assert-true "xfail all-error"
                 (test-property-expect-fail "all-error" err-prop (list (boolean-generator)) 5))
    (assert-true "xpass partial-pass"
                 (not (test-property-expect-fail
                       "partial-pass"
                       (lambda (x)
                         (set-car! cnt (+ (car cnt) 1))
                         (= (car cnt) 3))
                       (list (boolean-generator))
                       5)))
    (assert-true "error-pass"
                 (test-property-error "err-ok" err-prop (list (boolean-generator)) 5))
    (assert-true "error-type predicate pass"
                 (test-property-error-type error-object? "err-pred-ok" err-prop (list (boolean-generator)) 5))
    (assert-true "error-type normal return fails"
                 (not (test-property-error-type error-object? "err-pred-no-raise" (lambda (x) #t) (list (boolean-generator)) 5)))
    (assert-true "error-type mismatch fails"
                 (not (test-property-error-type symbol? "err-pred-mismatch" err-prop (list (boolean-generator)) 5)))
    (test-end "srfi-252-exact-counts"))
  (%srfi252-assert-runner-counts "srfi-252-exact-counts" r 3 3 2 2 1))

;; EOF propagation in compound generators & test-property
(let ((make-eof-gen (lambda (limit)
                      (let ((n (list 0)))
                        (lambda ()
                          (if (>= (car n) limit)
                              (eof-object)
                              (begin
                                (set-car! n (+ (car n) 1))
                                (car n))))))))
  (assert-true "pair-generator-of propagates EOF"
               (eof-object? ((pair-generator-of (make-eof-gen 0) (boolean-generator)))))
  (assert-true "string-generator propagates EOF"
               (let ((g (string-generator (make-eof-gen 0) 5)))
                 (let loop ((i 0))
                   (if (>= i 20)
                       #f
                       (if (eof-object? (g))
                           #t
                           (loop (+ i 1)))))))
  (let ((r-eof (test-runner-null)))
    (assert-raises "test-property raises on generator EOF"
                   (lambda ()
                     (test-with-runner r-eof
                       (test-begin "srfi-252-eof")
                       (test-property "eof-prop" (lambda (x) #t) (list (make-eof-gen 2)) 5)
                       (test-end "srfi-252-eof")))))
  (assert-raises "test-property rejects runs=0"
                 (lambda () (test-property (lambda (x) #t) (list (boolean-generator)) 0)))
  (assert-raises "test-property rejects non-procedure prop"
                 (lambda () (test-property 42 (list (boolean-generator))))))
(display "  [PASS] Exact SRFI 64 counts, semantics, EOF, and Fail-Closed verified.\n")

;; ---------------------------------------------------------------------
;; Test 6: Test-local S-Expression Generator & Reader/Printer Roundtrip
;; ---------------------------------------------------------------------
(display "--- Test 6: S-Expression Generator & Roundtrip ---\n")
(let* ((syms '#(alpha beta gamma foo bar baz))
       (pick-sym (let ((ig (exact-integer-generator 0 (- (vector-length syms) 1))))
                   (lambda () (vector-ref syms (ig)))))
       (int-g (exact-integer-generator -100 100))
       (bool-g (boolean-generator))
       (str-g (string-generator (char-generator #\a #\z) 6))
       (atom-g (let ((kind-g (exact-integer-generator 0 3)))
                 (lambda ()
                   (case (kind-g)
                     ((0) (pick-sym))
                     ((1) (int-g))
                     ((2) (bool-g))
                     (else (str-g))))))
       (make-local-sexpr-gen
        (lambda ()
          (letrec ((gen-expr
                    (lambda (depth)
                      (if (<= depth 0)
                          (atom-g)
                          (let ((lg (list-generator-of (lambda () (gen-expr (- depth 1))) 3)))
                            (lg) ;; skip leading '() edge half the time by taking next
                            (lg))))))
            (lambda () (gen-expr 2)))))
       (prop-roundtrip
        (lambda (expr)
          (let ((out (open-output-string)))
            (write expr out)
            (let* ((in (open-input-string (get-output-string out)))
                   (parsed (read in)))
              (equal? expr parsed))))))
  (let ((r (test-runner-null)))
    (test-with-runner r
      (test-begin "srfi-252-roundtrip")
      (assert-true "local sexpr roundtrip"
                   (test-property "sexpr-roundtrip" prop-roundtrip (list (make-local-sexpr-gen)) 30))
      (test-end "srfi-252-roundtrip"))
    (%srfi252-assert-runner-counts "srfi-252-roundtrip" r 1 0 0 0 0)))
(display "  [PASS] Reader/Printer roundtrip verified.\n")

(display "PASS: test_srfi_252 (all groups passed)\n")
