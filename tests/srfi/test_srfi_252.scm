;;; =======================================================================
;;; Proteus SRFI 252 Property Testing Test Suite
;;; Conforms to DSN-33 Architecture Specification & Issues #821, #1177
;;; =======================================================================

;; Initialize deterministic PRNG seed for reproducible test run
(property-random-seed-set! 42)

(define (assert-true-252 msg cond-val)
  (if (not cond-val)
      (error msg)))

(define (assert-equal-252 msg expected actual)
  (if (not (equal? expected actual))
      (error msg expected actual)))

;; Helper: check that thunk raises an exception
(define (assert-raises-252 msg thunk)
  (let ((raised? (guard (ex (else #t))
                   (thunk)
                   #f)))
    (if (not raised?)
        (error (string-append msg ": expected exception but returned normally")))))

;; -----------------------------------------------------------------------
;; Test 1: Built-in Type Generators Basic Validation (all exported types)
;; -----------------------------------------------------------------------
(write-string "--- Test 1: Built-in Type Generators ---\n")

(let ((b-gen (boolean-generator))
      (c-gen (char-generator))
      (s-gen (string-generator))
      (sym-gen (symbol-generator))
      (bv-gen (bytevector-generator))
      (int-gen (exact-integer-generator -50 50))
      (rat-gen (exact-rational-generator))
      (cplx-gen (exact-complex-generator))
      (ereal-gen (exact-real-generator))
      (enum-gen (exact-number-generator))
      (ireal-gen (inexact-real-generator))
      (iint-gen (inexact-integer-generator))
      (irat-gen (inexact-rational-generator))
      (icplx-gen (inexact-complex-generator))
      (inum-gen (inexact-number-generator))
      (p-gen (pair-generator (exact-integer-generator 0 10) (boolean-generator)))
      (lst-gen (list-generator (exact-integer-generator 0 10) 5))
      (vec-gen (vector-generator (boolean-generator) 5))
      (sx-gen (sexpr-generator 3)))
  (let loop ((i 0))
    (if (< i 20)
        (let ((b (b-gen))
              (c (c-gen))
              (s (s-gen))
              (sym (sym-gen))
              (bv (bv-gen))
              (n (int-gen))
              (q (rat-gen))
              (z (cplx-gen))
              (er (ereal-gen))
              (en (enum-gen))
              (ir (ireal-gen))
              (ii (iint-gen))
              (iq (irat-gen))
              (iz (icplx-gen))
              (in (inum-gen))
              (pr (p-gen))
              (lst (lst-gen))
              (v (vec-gen))
              (sx (sx-gen)))
          (assert-true-252 "Expected boolean" (boolean? b))
          (assert-true-252 "Expected char" (char? c))
          (assert-true-252 "Expected string" (string? s))
          (assert-true-252 "Expected symbol" (symbol? sym))
          (assert-true-252 "Expected bytevector" (bytevector? bv))
          (assert-true-252 "Expected exact integer" (and (exact? n) (integer? n)))
          (assert-true-252 "Expected exact rational" (and (exact? q) (rational? q)))
          (assert-true-252 "Expected exact complex" (and (exact? z) (complex? z)))
          (assert-true-252 "Expected exact real" (and (exact? er) (real? er)))
          (assert-true-252 "Expected exact number" (and (exact? en) (number? en)))
          (assert-true-252 "Expected inexact real" (and (inexact? ir) (real? ir)))
          (assert-true-252 "Expected inexact integer" (and (inexact? ii) (integer? ii)))
          (assert-true-252 "Expected inexact rational" (and (inexact? iq) (rational? iq)))
          (assert-true-252 "Expected inexact complex" (and (inexact? iz) (complex? iz)))
          (assert-true-252 "Expected inexact number" (and (inexact? in) (number? in)))
          (assert-true-252 "Expected pair" (pair? pr))
          (assert-true-252 "Expected list" (list? lst))
          (assert-true-252 "Expected vector" (vector? v))
          (assert-true-252 "Expected sexpr atom/list" (or (symbol? sx) (integer? sx) (boolean? sx) (string? sx) (list? sx)))
          (loop (+ i 1))))))

;; Strict bounds check for exact-integer-generator (regression for #1177: no out-of-range 0, 1, -1)
(let ((pos-gen (exact-integer-generator 10 20))
      (neg-gen (exact-integer-generator -50 -10)))
  (let loop ((i 0))
    (if (< i 250)
        (let ((p (pos-gen))
              (n (neg-gen)))
          (if (or (< p 10) (> p 20))
              (error "exact-integer-generator returned value outside [10, 20]" p))
          (if (or (< n -50) (> n -10))
              (error "exact-integer-generator returned value outside [-50, -10]" n))
          (loop (+ i 1))))))

;; Seed get/set check
(let ((saved (property-random-seed-set! 314159)))
  (assert-equal-252 "property-random-seed-get matches set!" 314159 (property-random-seed-get))
  (assert-equal-252 "property-random-seed-set! returns seed" 314159 saved))

(assert-true-252 "property-test-runner returns test-runner" (test-runner? (property-test-runner)))

(write-string "  [PASS] All generator outputs, bounds, seed API, and runner valid.\n")

;; -----------------------------------------------------------------------
;; Test 2: Mathematical Properties (Algebraic Invariants)
;; -----------------------------------------------------------------------
(write-string "--- Test 2: Mathematical Invariants ---\n")

(define prop-add-comm (lambda (a b) (= (+ a b) (+ b a))))
(define prop-mul-comm (lambda (a b) (= (* a b) (* b a))))
(define prop-add-assoc (lambda (a b c) (= (+ (+ a b) c) (+ a (+ b c)))))
(define prop-distrib (lambda (a b c) (= (* a (+ b c)) (+ (* a b) (* a c)))))
(define prop-identities (lambda (a) (and (= (+ a 0) a) (= (* a 1) a))))

(let ((int-gen (exact-integer-generator -500 500)))
  (assert-true-252 "prop-add-comm failed" (test-property "addition commutativity" prop-add-comm (list int-gen int-gen) 50))
  (assert-true-252 "prop-mul-comm failed" (test-property "multiplication commutativity" prop-mul-comm (list int-gen int-gen) 50))
  (assert-true-252 "prop-add-assoc failed" (test-property "addition associativity" prop-add-assoc (list int-gen int-gen int-gen) 50))
  (assert-true-252 "prop-distrib failed" (test-property "distributivity" prop-distrib (list int-gen int-gen int-gen) 50))
  (assert-true-252 "prop-identities failed" (test-property "additive & multiplicative identity" prop-identities (list int-gen) 50)))

(write-string "  [PASS] Mathematical properties hold for all generated inputs.\n")

;; -----------------------------------------------------------------------
;; Test 3: Collection Structure Invariants
;; -----------------------------------------------------------------------
(write-string "--- Test 3: Collection Structure Invariants ---\n")

(define prop-list-reverse (lambda (lst) (equal? (reverse (reverse lst)) lst)))
(define prop-append-length (lambda (a b) (= (length (append a b)) (+ (length a) (length b)))))
(define prop-vector-list-roundtrip (lambda (v) (equal? (list->vector (vector->list v)) v)))
(define prop-string-append-len (lambda (s1 s2) (= (string-length (string-append s1 s2)) (+ (string-length s1) (string-length s2)))))

(let ((lst-gen (list-generator (exact-integer-generator -100 100) 10))
      (vec-gen (vector-generator (symbol-generator 6) 8))
      (str-gen (string-generator (char-generator #\a #\z) 12)))
  (assert-true-252 "prop-list-reverse failed" (test-property "list double reversal" prop-list-reverse (list lst-gen) 50))
  (assert-true-252 "prop-append-length failed" (test-property "append length preservation" prop-append-length (list lst-gen lst-gen) 50))
  (assert-true-252 "prop-vector-list-roundtrip failed" (test-property "vector-list roundtrip" prop-vector-list-roundtrip (list vec-gen) 50))
  (assert-true-252 "prop-string-append-len failed" (test-property "string append length" prop-string-append-len (list str-gen str-gen) 50)))

(write-string "  [PASS] Collection structural invariants verified.\n")

;; -----------------------------------------------------------------------
;; Test 4: Skip, Expect-Fail, Error, Error-Type, EOF & Invalid Arguments
;; -----------------------------------------------------------------------
(write-string "--- Test 4: Skip, Expect-Fail, Error, Error-Type & Fail-Closed ---\n")

(assert-true-252 "test-property-skip failed"
                 (test-property-skip "skipped test" (lambda (x) (= x x)) (list (exact-integer-generator)) 20))

(define prop-unreasonable (lambda (x) (> x 100000)))
(assert-true-252 "test-property-expect-fail should have reported expected failure"
                 (test-property-expect-fail "expected failure" prop-unreasonable (list (exact-integer-generator 0 100)) 30))

;; XPASS standalone: fails 9 times then passes on 10th -> MUST return #f
(let ((cnt (box 0)))
  (assert-true-252 "test-property-expect-fail must return #f if any run passes (XPASS)"
                   (not (test-property-expect-fail
                         "partial pass xpass"
                         (lambda (x)
                           (let ((n (+ (unbox cnt) 1)))
                             (set-box! cnt n)
                             (= n 10)))
                         (list (exact-integer-generator 0 10))
                         10))))

(define prop-err-test (lambda (x) (error "deliberate error" x)))
(assert-true-252 "test-property-error should have caught expected exception"
                 (test-property-error "deliberate error test" prop-err-test (list (exact-integer-generator 1 100)) 20))

;; test-property-error-type: predicate match (PASS), normal return (FAIL), predicate mismatch (FAIL)
(assert-true-252 "test-property-error-type predicate match should PASS"
                 (test-property-error-type error-object? "err-type-ok" prop-err-test (list (exact-integer-generator 1 10)) 15))
(assert-true-252 "test-property-error-type normal return MUST FAIL (Fail-Open regression)"
                 (not (test-property-error-type error-object? "err-type-no-raise" (lambda (x) #t) (list (boolean-generator)) 10)))
(assert-true-252 "test-property-error-type predicate mismatch MUST FAIL"
                 (not (test-property-error-type (lambda (ex) #f) "err-type-mismatch" prop-err-test (list (exact-integer-generator 1 10)) 5)))

;; Finite generator exhaustion (EOF) must raise contract error
(define (make-finite-int-gen limit)
  (let ((i (box 0)))
    (lambda ()
      (let ((cur (unbox i)))
        (if (>= cur limit)
            (eof-object)
            (begin
              (set-box! i (+ cur 1))
              cur))))))

(assert-raises-252 "finite generator EOF must error in test-property"
                   (lambda ()
                     (test-property "eof-prop" (lambda (x) (>= x 0)) (list (make-finite-int-gen 3)) 10)))
(assert-raises-252 "finite generator EOF must error in test-property-expect-fail"
                   (lambda ()
                     (test-property-expect-fail "eof-xfail" (lambda (x) #f) (list (make-finite-int-gen 2)) 5)))
(assert-true-252 "string-generator propagates EOF from subgenerator"
                 (let ((sg (string-generator (lambda () (eof-object)) 4)))
                   (let loop ((i 0))
                     (if (>= i 40)
                         #f
                         (let ((r (sg)))
                           (if (eof-object? r)
                               #t
                               (loop (+ i 1))))))))
(assert-true-252 "pair-generator propagates EOF from subgenerator"
                 (eof-object? ((pair-generator (lambda () (eof-object)) (boolean-generator)))))

;; Fail-Closed argument checks
(assert-raises-252 "runs = 0 must error"
                   (lambda () (test-property "zero-runs" (lambda (x) #t) (list (boolean-generator)) 0)))
(assert-raises-252 "runs = -5 must error"
                   (lambda () (test-property "neg-runs" (lambda (x) #t) (list (boolean-generator)) -5)))
(assert-raises-252 "non-procedure prop must error"
                   (lambda () (test-property "bad-prop" 42 (list (boolean-generator)) 5)))
(assert-raises-252 "non-procedure generator must error"
                   (lambda () (test-property "bad-gen" (lambda (x) #t) (list 99) 5)))

(write-string "  [PASS] Skip, expect-fail, error, error-type, EOF, and Fail-Closed guards verified.\n")

;; -----------------------------------------------------------------------
;; Test 5: Deterministic Counterexample Reproduction
;; -----------------------------------------------------------------------
(write-string "--- Test 5: Deterministic Counterexample Reproduction ---\n")

(define fixed-seed 987654321)
(define prop-small (lambda (x) (< x 25)))

(let* ((_1 (property-random-seed-set! fixed-seed))
       (gen-1 (exact-integer-generator 0 100))
       (val-1 (let loop ((i 0))
                (if (< i 50)
                    (let ((v (gen-1)))
                      (if (not (prop-small v)) v (loop (+ i 1))))
                    #f)))
       (_2 (property-random-seed-set! fixed-seed))
       (gen-2 (exact-integer-generator 0 100))
       (val-2 (let loop ((i 0))
                (if (< i 50)
                    (let ((v (gen-2)))
                      (if (not (prop-small v)) v (loop (+ i 1))))
                    #f))))
  (assert-equal-252 "PRNG determinism failed: counterexamples differ" val-1 val-2)
  (write-string "  [PASS] Counterexample deterministically reproduced with seed: ")
  (write fixed-seed)
  (write-string " => value: ")
  (write val-1)
  (newline))

;; -----------------------------------------------------------------------
;; Test 6: S-expression AST Generator & Reader/Printer Roundtrip
;; -----------------------------------------------------------------------
(write-string "--- Test 6: S-Expression AST Generator & Roundtrip ---\n")

(define (sexpr->string obj)
  (let ((p (open-output-string)))
    (write obj p)
    (get-output-string p)))

(define (string->sexpr str)
  (let ((p (open-input-string str)))
    (read p)))

(define prop-ast-roundtrip
  (lambda (ast)
    (equal? ast (string->sexpr (sexpr->string ast)))))

(assert-true-252 "prop-ast-roundtrip failed on generated S-expressions"
                 (test-property "ast-roundtrip" prop-ast-roundtrip (list (sexpr-generator 3)) 30))

(write-string "  [PASS] S-expression AST generator passes Reader/Printer roundtrip.\n")

;; -----------------------------------------------------------------------
;; Test 7: SRFI 64 Test Runner Exact Count Integration (Regression #1177)
;; -----------------------------------------------------------------------
(write-string "--- Test 7: SRFI 64 Exact Runner Count Integration ---\n")

(let ((r (test-runner-null)))
  (test-with-runner r
    (test-begin "srfi-252-exact-counts")
    ;; 2 passes
    (assert-true-252 "r pass 1" (test-property "p1" (lambda (x) (= (+ x 0) x)) (list (exact-integer-generator -100 100)) 25))
    (assert-true-252 "r pass 2" (test-property "p2" (lambda (lst) (= (length (reverse lst)) (length lst))) (list (list-generator (exact-integer-generator 0 50) 6)) 25))
    ;; 1 fail (normal)
    (assert-true-252 "r fail 1" (not (test-property "f1" (lambda (x) #f) (list (boolean-generator)) 5)))
    ;; 1 fail (error-type normal return Fail-Open regression)
    (assert-true-252 "r fail 2" (not (test-property-error-type error-object? "f2" (lambda (x) #t) (list (boolean-generator)) 5)))
    ;; 1 skip via test-property-skip
    (assert-true-252 "r skip 1" (test-property-skip "s1" (lambda (x) #f) (list (boolean-generator)) 5))
    ;; 1 skip via outer test-skip
    (test-skip "s2")
    (assert-true-252 "r skip 2" (test-property "s2" (lambda (x) #f) (list (boolean-generator)) 5))
    ;; 1 xfail (all fail)
    (assert-true-252 "r xfail 1" (test-property-expect-fail "xf1" (lambda (x) #f) (list (boolean-generator)) 10))
    ;; 1 xpass (passes on run 5)
    (let ((c (box 0)))
      (assert-true-252 "r xpass 1"
                       (not (test-property-expect-fail
                             "xp1"
                             (lambda (x)
                               (let ((n (+ (unbox c) 1)))
                                 (set-box! c n)
                                 (= n 5)))
                             (list (boolean-generator))
                             10))))
    ;; 1 outer test-expect-fail wrapping test-property
    (test-expect-fail "outer-xf")
    (assert-true-252 "r outer-xf" (not (test-property "outer-xf" (lambda (x) #f) (list (boolean-generator)) 5)))
    ;; 1 error-type pass
    (assert-true-252 "r pass 3" (test-property-error-type error-object? "et1" prop-err-test (list (exact-integer-generator 1 10)) 5))
    (test-end "srfi-252-exact-counts"))
  (assert-equal-252 "exact pass-count" 3 (test-runner-pass-count r))
  (assert-equal-252 "exact fail-count" 2 (test-runner-fail-count r))
  (assert-equal-252 "exact skip-count" 2 (test-runner-skip-count r))
  (assert-equal-252 "exact xfail-count" 2 (test-runner-xfail-count r))
  (assert-equal-252 "exact xpass-count" 1 (test-runner-xpass-count r)))

;; Verify EOF inside active runner propagates outside test-assert guard
(let ((r2 (test-runner-null)))
  (test-with-runner r2
    (test-begin "srfi-252-eof-runner")
    (assert-raises-252 "EOF inside active runner must raise"
                       (lambda ()
                         (test-property "eof-in-runner" (lambda (x) #t) (list (make-finite-int-gen 1)) 5)))
    (test-end "srfi-252-eof-runner")))

(write-string "  [PASS] SRFI 64 runner counts exact (pass=3, fail=2, skip=2, xfail=2, xpass=1).\n")

;; Standard visible integrated suite
(test-begin "srfi-252-integrated-suite")
(test-property "srfi64-int-identity"
               (lambda (x) (= (+ x 0) x))
               (list (exact-integer-generator -100 100))
               25)
(test-property "srfi64-list-rev-length"
               (lambda (lst) (= (length (reverse lst)) (length lst)))
               (list (list-generator (exact-integer-generator 0 50) 6))
               25)
(test-end "srfi-252-integrated-suite")

(if (not (= (test-runner-pass-count (test-runner-current)) 2))
    (error "integrated suite pass-count mismatch" (test-runner-pass-count (test-runner-current))))
