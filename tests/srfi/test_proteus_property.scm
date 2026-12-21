;;; =======================================================================
;;; Proteus Practical PBT Extensions & Shrinker Test Suite (Issue #1179)
;;; Covers (proteus property) and (proteus property shrinker):
;;;   1. Generalized shrinkers (int, list, vector, string, bytevector,
;;;      sexpr, multi-arg tuple) & monotonic step budget
;;;   2. Seed controls, with-property-seed isolation & pbt-env-* Fail-Closed
;;;   3. Practical generators & combinators
;;;   4. test-property/shrink: zero overhead on pass, minimized counterexample
;;;      & 1-shot random-source-state replay on fail, silent under null runner
;;; =======================================================================

(define (pp-assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (pp-assert-equal msg expected actual)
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

(define (pp-assert-raises msg thunk)
  (let ((raised? (guard (ex (else #t))
                   (thunk)
                   #f)))
    (pp-assert-true msg raised?)))

(define (pp-take gen n)
  (let loop ((i 0) (acc '()))
    (if (< i n)
        (loop (+ i 1) (cons (gen) acc))
        (reverse acc))))

(define (pp-all? xs pred)
  (let loop ((rest xs))
    (cond
      ((null? rest) #t)
      ((pred (car rest)) (loop (cdr rest)))
      (else #f))))

(define (pp-make-bv-from-list xs)
  (let* ((len (length xs))
         (bv (make-bytevector len)))
    (let loop ((i 0) (rest xs))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i (car rest))
            (loop (+ i 1) (cdr rest)))
          bv))))

;; ---------------------------------------------------------------------
;; Test 1: Generalized Shrinkers & Monotonic Step Budget
;; ---------------------------------------------------------------------
(display "--- Test 1: Generalized Shrinkers & Budget ---\n")

;; Scalar integer shrinks toward 0
(let* ((sb (cons 0 '()))
       (min-n (shrink-scalar-int 9876
                                 (lambda (n) (>= n 42))
                                 (lambda (n) #t)
                                 sb 200)))
  (pp-assert-equal "shrink-scalar-int reaches 42" 42 min-n)
  (pp-assert-true "shrink-scalar-int respects budget" (<= (car sb) 200)))

;; List ddmin
(let* ((sb (cons 0 '()))
       (min-xs (shrink-ddmin-list '(1 2 3 4 5 6 7 8 9 10)
                                  (lambda (xs) (and (memq 7 xs) #t))
                                  (lambda (xs) #t)
                                  sb 200)))
  (pp-assert-equal "shrink-ddmin-list isolates (7)" '(7) min-xs))

;; Vector shrinker
(let* ((sb (cons 0 '()))
       (orig '#(10 20 99 30 40 50))
       (has-large? (lambda (v)
                     (let loop ((i 0))
                       (if (>= i (vector-length v))
                           #f
                           (if (>= (vector-ref v i) 50)
                               #t
                               (loop (+ i 1)))))))
       (min-v (shrink-vector orig has-large? (lambda (v) #t) sb 300)))
  (pp-assert-true "shrink-vector reduces length" (< (vector-length min-v) (vector-length orig)))
  (pp-assert-true "shrink-vector preserves failure" (has-large? min-v))
  (pp-assert-equal "shrink-vector yields #(50)" '#(50) min-v))

;; String shrinker
(let* ((sb (cons 0 '()))
       (orig "xxzxxx!yyy")
       (has-bang? (lambda (s)
                    (let loop ((i 0))
                      (if (>= i (string-length s))
                          #f
                          (if (char=? (string-ref s i) #\!)
                              #t
                              (loop (+ i 1)))))))
       (min-s (shrink-string orig has-bang? (lambda (s) #t) sb 200)))
  (pp-assert-equal "shrink-string isolates \"!\"" "!" min-s))

;; Bytevector shrinker
(let* ((sb (cons 0 '()))
       (orig (pp-make-bv-from-list '(1 2 200 3 4)))
       (has-big? (lambda (bv)
                   (let loop ((i 0))
                     (if (>= i (bytevector-length bv))
                         #f
                         (if (>= (bytevector-u8-ref bv i) 100)
                             #t
                             (loop (+ i 1)))))))
       (min-bv (shrink-bytevector orig has-big? (lambda (bv) #t) sb 300)))
  (pp-assert-equal "shrink-bytevector length == 1" 1 (bytevector-length min-bv))
  (pp-assert-equal "shrink-bytevector value == 100" 100 (bytevector-u8-ref min-bv 0)))

;; Multi-arg tuple shrinker
(let* ((res (shrink-failing-args
             (list '(1 2 3 4 5) "abcdef" 500)
             (lambda (xs s n) (and (>= (length xs) 2) (>= (string-length s) 1) (>= n 10)))
             300))
       (min-args (car res))
       (orig-sz (cadr res))
       (min-sz (caddr res))
       (steps (cadddr res)))
  (pp-assert-true "shrink-failing-args reduces size" (< min-sz orig-sz))
  (pp-assert-true "shrink-failing-args steps bounded" (and (> steps 0) (<= steps 300)))
  (pp-assert-equal "shrink-failing-args min list len" 2 (length (car min-args)))
  (pp-assert-equal "shrink-failing-args min string len" 1 (string-length (cadr min-args)))
  (pp-assert-equal "shrink-failing-args min int" 10 (caddr min-args)))

;; Strict budget = 0 returns original unchanged
(let* ((sb (cons 0 '()))
       (orig '(1 2 3 4))
       (res (shrink-ddmin-list orig (lambda (x) #t) (lambda (x) #t) sb 0)))
  (pp-assert-equal "budget 0 returns original" orig res)
  (pp-assert-equal "budget 0 executes 0 steps" 0 (car sb)))
(display "  [PASS] Generalized shrinkers and step budget verified.\n")

;; ---------------------------------------------------------------------
;; Test 2: Seed Controls, Isolation & Environment Helpers
;; ---------------------------------------------------------------------
(display "--- Test 2: Seed Controls & Environment Helpers ---\n")

(pp-assert-equal "property-random-seed-set!/get"
                 20261179
                 (begin
                   (property-random-seed-set! 20261179)
                   (property-random-seed-get)))

(let ((s1 (with-property-seed 777
            (lambda () (pp-take (exact-integer-range-generator 0 1000) 10))))
      (s2 (with-property-seed 777
            (lambda () (pp-take (exact-integer-range-generator 0 1000) 10)))))
  (pp-assert-equal "with-property-seed determinism" s1 s2)
  (pp-assert-equal "with-property-seed restores outer seed" 20261179 (property-random-seed-get)))

(pp-assert-equal "pbt-env-seed default" 42 (pbt-env-seed 42))
(pp-assert-equal "pbt-env-runs default" 100 (pbt-env-runs))
(pp-assert-equal "pbt-deep-mode? default" #f (pbt-deep-mode?))
(pp-assert-raises "property-random-seed-set! rejects non-int"
                  (lambda () (property-random-seed-set! 1.5)))
(pp-assert-raises "exact-integer-range-generator rejects lo > hi"
                  (lambda () (exact-integer-range-generator 10 5)))
(display "  [PASS] Seed controls, isolation, and env helpers verified.\n")

;; ---------------------------------------------------------------------
;; Test 3: Practical Generators & Combinators
;; ---------------------------------------------------------------------
(display "--- Test 3: Practical Generators & Combinators ---\n")
(property-random-seed-set! 117903)

(let ((fxs (pp-take (fixnum-boundary-generator) 15)))
  (pp-assert-true "fixnum-boundary includes 59-bit max" (and (member 288230376151711743 fxs) #t))
  (pp-assert-true "fixnum-boundary includes 62-bit max" (and (member 2305843009213693951 fxs) #t))
  (pp-assert-true "fixnum-boundary all exact ints" (pp-all? fxs (lambda (x) (and (integer? x) (exact? x))))))

(let ((bns (pp-take (bignum-generator) 12)))
  (pp-assert-true "bignum-generator all exact ints" (pp-all? bns (lambda (x) (and (integer? x) (exact? x)))))
  (pp-assert-true "bignum-generator includes 2^64" (and (member 18446744073709551616 bns) #t)))

(let ((fls (pp-take (ieee754-flonum-generator) 16)))
  (pp-assert-true "ieee754-flonum all inexact reals" (pp-all? fls (lambda (x) (and (real? x) (inexact? x)))))
  (pp-assert-true "ieee754-flonum includes -0.0" (eqv? -0.0 (list-ref fls 1)))
  (pp-assert-true "ieee754-flonum includes +inf.0" (eqv? +inf.0 (list-ref fls 10)))
  (pp-assert-true "ieee754-flonum includes NaN" (nan? (list-ref fls 12))))

(let ((chs (pp-take (unicode-char-generator) 30)))
  (pp-assert-true "unicode-char non-surrogate chars"
                  (pp-all? chs (lambda (c)
                                 (and (char? c)
                                      (let ((cp (char->integer c)))
                                        (or (< cp #xD800) (> cp #xDFFF))))))))

(pp-assert-true "choose-from list" (pp-all? (pp-take (choose-from '(a b c)) 20) (lambda (x) (and (memq x '(a b c)) #t))))
(pp-assert-true "choose-from vector" (pp-all? (pp-take (choose-from '#(1 2 3)) 20) (lambda (x) (and (memq x '(1 2 3)) #t))))
(pp-assert-raises "choose-from empty fails" (lambda () (choose-from '())))

(let ((og (one-of (lambda () 'x) (lambda () 'y))))
  (pp-assert-true "one-of yields from members" (pp-all? (pp-take og 20) (lambda (x) (or (eq? x 'x) (eq? x 'y))))))
(pp-assert-raises "one-of empty fails" (lambda () (one-of)))

(let ((wg (weighted-generator (list (cons 100 (lambda () 'heavy))
                                    (cons 1 (lambda () 'light))))))
  (let ((xs (pp-take wg 50)))
    (pp-assert-true "weighted-generator valid values"
                    (pp-all? xs (lambda (x) (or (eq? x 'heavy) (eq? x 'light)))))))
(pp-assert-raises "weighted-generator bad weight fails"
                  (lambda () (weighted-generator (list (cons 0 (lambda () 1))))))

;; sexpr-generator Reader/Printer roundtrip
(let ((sg (sexpr-generator 3)))
  (pp-assert-true "sexpr-generator roundtrips"
                  (pp-all? (pp-take sg 25)
                           (lambda (expr)
                             (let ((out (open-output-string)))
                               (write expr out)
                               (let ((in (open-input-string (get-output-string out))))
                                 (equal? expr (read in))))))))

;; Legacy aliases work
(pp-assert-true "pair-generator alias" (pair? ((pair-generator (boolean-generator) (boolean-generator)))))
(pp-assert-true "list-generator alias" (list? ((list-generator (boolean-generator) 5))))
(pp-assert-true "vector-generator alias" (vector? ((vector-generator (boolean-generator) 5))))
(display "  [PASS] Practical generators, combinators, and legacy aliases verified.\n")

;; ---------------------------------------------------------------------
;; Test 4: test-property/shrink Zero-Overhead Pass & Failure Minimization
;; ---------------------------------------------------------------------
(display "--- Test 4: test-property/shrink Integration ---\n")

;; Pass case: shrinker must NOT be called (0 overhead)
(let ((shrink-calls (cons 0 '()))
      (r (test-runner-null)))
  (parameterize ((current-property-shrinker
                  (lambda (args fp vp sb ms)
                    (set-car! shrink-calls (+ (car shrink-calls) 1))
                    args)))
    (test-with-runner r
      (test-begin "shrink-pass")
      (pp-assert-true "passing prop returns #t"
                      (test-property/shrink "add-comm"
                                            (lambda (a b) (= (+ a b) (+ b a)))
                                            (list (exact-integer-range-generator -50 50)
                                                  (exact-integer-range-generator -50 50))
                                            30))
      (test-end "shrink-pass")))
  (pp-assert-equal "shrinker invoked 0 times on pass" 0 (car shrink-calls))
  (pp-assert-equal "pass count == 1" 1 (test-runner-pass-count r)))

;; Fail case: counterexample minimized, original recorded, 1-shot replay works, null runner silent
(let ((saved (cons '() '()))
      (silent (open-output-string))
      (prop (lambda (xs) (< (length xs) 4))))
  (parameterize ((current-output-port silent))
    (let ((r (test-runner-null))
          (src (make-random-source)))
      (random-source-pseudo-randomize! src 1179 42)
      (test-runner-on-test-end! r (lambda (rn) (set-car! saved (test-result-alist rn))))
      (with-random-source src
        (lambda ()
          (test-with-runner r
            (test-begin "shrink-fail")
            (pp-assert-true "failing prop returns #f"
                            (not (test-property/shrink
                                  "len-lt-4"
                                  prop
                                  (list (list-generator-of (exact-integer-range-generator 0 100) 20))
                                  100)))
            (test-end "shrink-fail"))))))
  (pp-assert-equal "test-runner-null silent under test-property/shrink" "" (get-output-string silent))
  (let* ((alist (car saved))
         (ce (cdr (assq 'counterexample alist)))
         (orig-ce (cdr (assq 'original-counterexample alist)))
         (steps (cdr (assq 'shrink-steps alist)))
         (st (cdr (assq 'random-source-state alist))))
    (pp-assert-true "shrink recorded positive steps" (> steps 0))
    (pp-assert-true "shrink minimized list length to 4" (= (length (car ce)) 4))
    (pp-assert-true "shrink <= original size" (<= (length (car ce)) (length (car orig-ce))))))

;; Pre-iteration random-source-state reproduces exact failing iteration in 1 shot
(let ((saved (cons '() '()))
      (stateless-prop (lambda (n) (< n 800))))
  (let ((r (test-runner-null))
        (src (make-random-source)))
    (random-source-pseudo-randomize! src 1179 77)
    (test-runner-on-test-end! r (lambda (rn) (set-car! saved (test-result-alist rn))))
    (with-random-source src
      (lambda ()
        (let ((g (make-random-integer-generator 0 1000)))
          (test-with-runner r
            (test-begin "shrink-state-capture")
            (pp-assert-true "stateless prop fails"
                            (not (test-property/shrink "lt-800" stateless-prop (list g) 200)))
            (test-end "shrink-state-capture"))))))
  (let* ((alist (car saved))
         (orig-ce (cdr (assq 'original-counterexample alist)))
         (st (cdr (assq 'random-source-state alist)))
         (src2 (make-random-source))
         (saved2 (cons '() '())))
    (random-source-state-set! src2 st)
    (let ((r2 (test-runner-null)))
      (test-runner-on-test-end! r2 (lambda (rn) (set-car! saved2 (test-result-ref rn 'original-counterexample))))
      (with-random-source src2
        (lambda ()
          (let ((g2 (make-random-integer-generator 0 1000)))
            (test-with-runner r2
              (test-begin "shrink-state-replay")
              (test-property/shrink "lt-800-replay" stateless-prop (list g2) 1)
              (test-end "shrink-state-replay"))))))
    (pp-assert-equal "pre-iteration random-source-state reproduces exact original args"
                     orig-ce (car saved2))))

;; Also verify exception-raising property shrinks cleanly
(let ((saved (cons '() '())))
  (let ((r (test-runner-null)))
    (test-runner-on-test-end! r (lambda (rn) (set-car! saved (test-result-alist rn))))
    (test-with-runner r
      (test-begin "shrink-ex")
      (pp-assert-true "exception prop returns #f"
                      (not (test-property/shrink
                            "boom-at-50"
                            (lambda (n) (if (>= n 50) (error "boom" n) #t))
                            (list (exact-integer-range-generator 0 1000))
                            200)))
      (test-end "shrink-ex")))
  (pp-assert-equal "exception prop shrunk to (50)" '(50) (cdr (assq 'counterexample (car saved)))))
(display "  [PASS] test-property/shrink pass/fail/exception/replay verified.\n")

;; ---------------------------------------------------------------------
;; Test 5: User-defined closure generators in list/pair (Issue #1185)
;; ---------------------------------------------------------------------
(let ((my-gen (lambda () 42))
      (r (test-runner-null)))
  (test-with-runner r
    (test-begin "issue-1185")
    (pp-assert-true "test-property accepts (list my-gen)"
                    (test-property "i1185-tp" (lambda (x) (= x 42)) (list my-gen) 5))
    (pp-assert-true "test-property/shrink accepts (list my-gen)"
                    (test-property/shrink "i1185-tps" (lambda (x) (= x 42)) (list my-gen) 5))
    (test-end "issue-1185"))
  (pp-assert-equal "weighted-generator accepts nested lambda"
                   42
                   ((weighted-generator (list (cons 1 (lambda () 42)))))))

(display "PASS: test_proteus_property (all groups passed)\n")
