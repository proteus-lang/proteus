;;; =======================================================================
;;; Proteus Test Suite: Axiom Tactics & Stdlib Dogfooding (#1342)
;;; Covers:
;;;   - (induct-nat var) positive, negative, malformed
;;;   - (cases pred) positive, negative, malformed
;;;   - omega-lia multi-variable Fourier-Motzkin positive, negative, CWE-400
;;;   - bv-decide LRAT-verified bv_solver positive, negative, CWE-400
;;;   - lib/proteus/axiom/verified_stdlib.scm dogfooding (>= 10 functions,
;;;     0-byte theorem erasure, fuel-elided, pco-bce)
;;; =======================================================================

(define (%t1342-clear!)
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (set-car! *compiler-in-error* #f))

(define (%t1342-read-file-forms path)
  (let ((port (open-input-file path)))
    (let loop ((acc '()))
      (let ((f (read port)))
        (if (eof-object? f)
            (begin
              (close-input-port port)
              (reverse acc))
            (loop (cons f acc)))))))

(define (%t1342-strip-seals expr)
  (cond
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((and (eq? (car expr) '%proof-seal) (= (length expr) 4))
     (%t1342-strip-seals (cadddr expr)))
    (else (cons (%t1342-strip-seals (car expr))
                (%t1342-strip-seals (cdr expr))))))

(test-begin "Axiom Tactics (induct-nat / cases / omega-lia / bv-decide) & Stdlib Dogfooding (#1342)")

;; -----------------------------------------------------------------------
;; 1. (induct-nat var)
;; -----------------------------------------------------------------------
(assert-true "induct-nat proves n >= 0 by base + step"
             (eq? (proof-run-tactics '() '(>= n 0) '((induct-nat n)) '() '())
                  'proved))

(assert-true "induct-nat proves n + 1 >= 1"
             (eq? (proof-run-tactics '() '(>= (+ n 1) 1) '((induct-nat n) omega-lia) '() '())
                  'proved))

(let ((res (proof-run-tactics '() '(>= n 1) '((induct-nat n)) '() '())))
  (assert-true "induct-nat rejects invalid claim (>= n 1) Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

(let ((res (proof-run-tactics '() '(>= n 0) '((induct-nat 123)) '() '())))
  (assert-true "induct-nat rejects non-symbol argument Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

;; -----------------------------------------------------------------------
;; 2. (cases pred)
;; -----------------------------------------------------------------------
(assert-true "cases discharges both branches of x >= 0 or x < 0"
             (eq? (proof-run-tactics '()
                                     '(>= (if (< x 0) (- 0 x) x) 0)
                                     '((cases (< x 0)) split-if simp-arithmetic split-if simp-arithmetic)
                                     '() '())
                  'proved))

(assert-true "cases discharges both branches of min <= left"
             (eq? (proof-run-tactics '()
                                     '(<= (if (< x y) x y) x)
                                     '((cases (< x y)) split-if simp-arithmetic split-if simp-arithmetic)
                                     '() '())
                  'proved))

(let ((res (proof-run-tactics '() '(>= x 0) '((cases (>= x 0))) '() '())))
  (assert-true "cases rejects unproved negative branch Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

(let ((res (proof-run-tactics '() '(>= x 0) '((cases)) '() '())))
  (assert-true "cases rejects missing predicate Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

;; -----------------------------------------------------------------------
;; 3. omega-lia (Multi-Variable Linear Integer Arithmetic)
;; -----------------------------------------------------------------------
(assert-true "omega-lia proves x + y <= 10 & y + z <= 10 & x >= 0 & z >= 0 => x + 2*y + z <= 20"
             (eq? (proof-run-tactics
                    '((<= (+ x y) 10) (<= (+ y z) 10) (>= x 0) (>= z 0))
                    '(<= (+ (+ x (* 2 y)) z) 20)
                    '(omega-lia)
                    '() '())
                  'proved))

(assert-true "omega-lia proves 3-variable linear equality x + y = z & y = 2 => x + 2 = z"
             (eq? (proof-run-tactics
                    '((= (+ x y) z) (= y 2))
                    '(= (+ x 2) z)
                    '(omega-lia)
                    '() '())
                  'proved))

(assert-true "omega-lia proves linear chain beyond difference logic (2*x <= y & y <= 2*z => x <= z)"
             (eq? (proof-run-tactics
                    '((<= (* 2 x) y) (<= y (* 2 z)))
                    '(<= x z)
                    '(omega-lia)
                    '() '())
                  'proved))

(let ((res (proof-run-tactics
             '((<= (+ x y) 10) (>= x 0) (>= y 0))
             '(<= (+ x y) 9)
             '(omega-lia)
             '() '())))
  (assert-true "omega-lia rejects false inequality Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

;; CWE-400 variable budget exceeded test
(let* ((too-many-hyps
        (let loop ((i 0) (acc '()))
          (if (> i *proof-lia-max-vars*)
              acc
              (let ((vi (string->symbol (string-append "lv_" (number->string i)))))
                (loop (+ i 1) (cons (list '>= vi 0) acc))))))
       (res (proof-run-tactics too-many-hyps '(>= lv_0 -1) '(omega-lia) '() '())))
  (assert-true "omega-lia returns budget-exceeded when exceeding *proof-lia-max-vars* (or dispatches trivially)"
               (or (eq? res 'proved)
                   (and (pair? res) (eq? (car res) 'budget-exceeded)))))

(let* ((too-many-hyps
        (let loop ((i 0) (acc '()))
          (if (> i (+ *proof-lia-max-vars* 2))
              acc
              (let ((vi (string->symbol (string-append "mv_" (number->string i)))))
                (loop (+ i 1) (cons (list '>= vi 0) acc))))))
       (res (proof-run-tactics too-many-hyps '(<= mv_0 100) '(omega-lia) '() '())))
  (assert-true "omega-lia enforces *proof-lia-max-vars* CWE-400 Fail-Closed"
               (and (pair? res) (eq? (car res) 'budget-exceeded))))

;; -----------------------------------------------------------------------
;; 4. bv-decide (LRAT-Verified Bitvector Solver Bridge)
;; -----------------------------------------------------------------------
(assert-true "bv-decide proves (bitwise-xor x x) = 0 at 64-bit"
             (eq? (proof-run-tactics
                    '()
                    '(= (bitwise-xor x x) 0)
                    '(bv-decide)
                    '() '())
                  'proved))

(assert-true "bv-decide proves De Morgan identity at 64-bit"
             (eq? (proof-run-tactics
                    '()
                    '(= (bitwise-not (bitwise-and x y))
                        (bitwise-ior (bitwise-not x) (bitwise-not y)))
                    '(bv-decide)
                    '() '())
                  'proved))

(assert-true "bv-decide proves idempotence (bitwise-and x x) = x at 64-bit"
             (eq? (proof-run-tactics
                    '()
                    '(= (bitwise-and x x) x)
                    '(bv-decide)
                    '() '())
                  'proved))

(let ((res (proof-run-tactics
             '()
             '(= (bitwise-xor x y) 0)
             '(bv-decide)
             '() '())))
  (assert-true "bv-decide rejects false bitwise claim Fail-Closed"
               (and (pair? res) (eq? (car res) 'failed))))

(let* ((too-many-vars-hyps
        (let loop ((i 0) (acc '()))
          (if (> i (+ *proof-bv-max-vars* 1))
              acc
              (let ((vi (string->symbol (string-append "bv_" (number->string i)))))
                (loop (+ i 1) (cons (list '= vi vi) acc))))))
       (res (proof-run-tactics too-many-vars-hyps '(= bv_0 bv_0) '(bv-decide) '() '())))
  (assert-true "bv-decide enforces *proof-bv-max-vars* CWE-400 Fail-Closed"
               (and (pair? res) (eq? (car res) 'budget-exceeded))))

;; -----------------------------------------------------------------------
;; 5. Standard Library Dogfooding (lib/proteus/axiom/verified_stdlib.scm)
;; -----------------------------------------------------------------------
(%t1342-clear!)
(let* ((forms (%t1342-read-file-forms "lib/proteus/axiom/verified_stdlib.scm"))
       (driver-forms (append forms
                             '((list (verified-abs -7)
                                     (verified-abs 7)
                                     (verified-min 3 9)
                                     (verified-min 9 3)
                                     (verified-max 3 9)
                                     (verified-max 9 3)
                                     (verified-clamp 15 0 10)
                                     (verified-clamp -5 0 10)
                                     (verified-clamp 5 0 10)
                                     (verified-sum-to 10 0)
                                     (verified-sum-to 5 0)
                                     (verified-pow-nat 2 8 1)
                                     (verified-pow-nat 3 3 1)
                                     (verified-countdown-sum 10 2 0)
                                     (verified-countdown-sum 9 3 0)
                                     (verified-list-len '(a b c d) 0)
                                     (verified-list-append '(1 2) '(3 4))
                                     (verified-vec-sum (vector 1 2 3 4) 0 0)
                                     (verified-vec-get (vector 10 20 30) 2)
                                     (verified-bv-u8-get (bytevector 5 6 7) 1)))))
       (lir (run-pass-pipeline driver-forms #f #f))
       (ctfe-sum (ctfe-eval
                  (cons 'begin
                        (append (list (list-ref forms 4)
                                      (list-ref forms 5)
                                      (list-ref forms 6))
                                '((+ (verified-sum-to 20 0)
                                     (verified-countdown-sum 12 2 0)))))
                  (ctfe-env-empty)
                  *ctfe-default-step-limit*
                  *ctfe-default-depth-limit*))
       (stats (proof-stats-summary))
       (total-proved (cdr (assq 'total-proved stats)))
       (thm-proved (cdr (assq 'theorem-proved stats)))
       (thm-erased (cdr (assq 'theorem-erased stats)))
       (fuel-elided (cdr (assq 'fuel-elided stats)))
       (pco-bce (cdr (assq 'pco-bce stats)))
       (scheme-bce (cdr (assq 'scheme-bce stats))))
  (assert-equal "verified_stdlib.scm compiles with 0 proof errors" 0 (proof-error-count))
  (assert-equal "verified_stdlib.scm CTFE sealed recursion value" 252 ctfe-sum)
  (assert-true "verified_stdlib.scm total-proved >= 10" (>= total-proved 10))
  (assert-true "verified_stdlib.scm theorem-proved >= 6" (>= thm-proved 6))
  (assert-true "verified_stdlib.scm theorem-erased >= 6 (0-byte erasure)" (>= thm-erased 6))
  (assert-true "verified_stdlib.scm pco-bce >= 2" (>= pco-bce 2))
  (assert-true "verified_stdlib.scm scheme-bce >= 3" (>= scheme-bce 3))
  (assert-true "verified_stdlib.scm fuel-elided >= 10" (>= fuel-elided 10))
  (assert-true "verified_stdlib.scm theorems erased from lowered LIR"
               (and (not (occurs-in? 'thm_verified_abs_nonneg lir))
                    (not (occurs-in? 'thm_verified_xor_self_zero lir))))
  (assert-true "verified_stdlib.scm runtime execution produces expected values"
               (let ((expanded (%t1342-strip-seals (expand-dsl-forms driver-forms))))
                 (let ((env (interaction-environment)))
                   (let ((res (eval (list 'let (list (list 'vector-ref/checked 'vector-ref))
                                          (cons 'begin expanded))
                                    env)))
                     (equal? res '(7 7 3 3 9 9 10 0 5 55 15 256 27 30 18 4 (1 2 3 4) 10 30 6)))))))

(test-end)
(assert-report)
