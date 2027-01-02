;;; =======================================================================
;;; Axiom Pure-Scheme Bitvector CDCL SAT Solver & CEX Test Suite
;;; Issue #1040 / Phase F3 / DSN-33-46 §3.5, §4
;;; Covers:
;;;   1. Zero-lemma 64-bit bit-trick equivalence proofs via CDCL SAT
;;;   2. End-to-end simulation verification WITHOUT manual lemmas
;;;   3. Concrete counterexample generation, CWE-681 64-bit exactness check,
;;;      and structured (diagnostic ...) S-expression formatting
;;;   4. CWE-400 conflict budget fail-closed behavior ('unknown) & 0 external deps
;;; =======================================================================

(test-begin "Axiom Pure-Scheme BV CDCL SAT Solver & Counterexamples (#1040)")

(define (bv-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

;;; -----------------------------------------------------------------------
;;; Group 1: Zero-Lemma 64-Bit Bit-Trick Proofs
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Zero-Lemma 64-Bit Bitvector Equivalence Proofs ---\n")

;; 1.1 (+ x y) == (+ (bit-xor x y) (shl (bit-and x y) 1)) with NO lemmas!
(let* ((lhs '(sym-add (sym-in %rdi) (sym-in %rsi)))
       (rhs '(sym-add (sym-xor (sym-in %rdi) (sym-in %rsi))
                      (sym-shl (sym-and (sym-in %rdi) (sym-in %rsi)) 1)))
       (res (axiom-bv-prove-implication '() lhs rhs '() '() (cons 4096 '()))))
  (assert-equal "1.1 (+ x y) = xor + (and << 1) proved in exact 64-bit CDCL" 'valid (car res)))

;; 1.2 Double bitwise not, two's complement subtraction, x & ~x = 0
(let ((r1 (axiom-bv-prove-implication '() '(sym-not (sym-not (sym-in %rdi))) '(sym-in %rdi) '() '() (cons 4096 '())))
      (r2 (axiom-bv-prove-implication '() '(sym-sub (sym-in %rdi) (sym-in %rsi))
                                          '(sym-add (sym-in %rdi) (sym-add (sym-not (sym-in %rsi)) 1))
                                          '() '() (cons 4096 '())))
      (r3 (axiom-bv-prove-implication '() '(sym-and (sym-in %rdi) (sym-not (sym-in %rdi))) 0 '() '() (cons 4096 '()))))
  (assert-equal "1.2a (not (not x)) = x proved" 'valid (car r1))
  (assert-equal "1.2b x - y = x + (~y + 1) proved" 'valid (car r2))
  (assert-equal "1.2c x & ~x = 0 proved" 'valid (car r3)))

;; 1.3 Signed negative bit test: (<s x 0) <=> (!= (shr x 63) 0)
(let ((res (axiom-bv-check-formula
            '()
            '(<=> (<s (sym-in %rdi) 0) (!= (shr (sym-in %rdi) 63) 0)))))
  (assert-equal "1.3 (<s x 0) <=> (!= (shr x 63) 0) proved in 64-bit" 'valid (car res)))

;; 1.4 Conditional ite + assumption implication
(let ((res (axiom-bv-check-formula
            '((= (sym-in %rdi) (sym-in %rsi)))
            '(= (+ (sym-in %rdi) 5) (ite (= (sym-in %rdi) 0) 5 (+ (sym-in %rsi) 5))))))
  (assert-equal "1.4 conditional ite under equality assumption proved" 'valid (car res)))

;;; -----------------------------------------------------------------------
;;; Group 2: End-to-End Simulation Without Manual Lemmas
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: End-to-End Simulation Closed by BV Solver (No Lemmas) ---\n")

(let* ((orig '((%label L_e)
               (%mov %rax %rdi)
               (%add %rax %rsi)
               (%ret)))
       (opt  '((%label R_e)
               (%mov %rax %rdi)
               (%xor %rax %rsi)
               (%mov %r10 %rdi)
               (%and %r10 %rsi)
               (%shl %r10 1)
               (%add %rax %r10)
               (%ret)))
       (proof-no-lem
        '(equiv-proof
           (target-fn "bv_auto_xor_add")
           (matching-points
             ((L_e R_e) (relation (equal-machine-state? L R))))
           (obs-spec sysv-amd64-obs)))
       (res (axiom-verify-simulation proof-no-lem orig opt '())))
  (assert-equal "2.1a simulation closed automatically via bv_solver with zero lemmas" 'proved (car res))
  (assert-true  "2.1b genuine *proof-seal-cap* issued" (eq? (cadr res) *proof-seal-cap*)))

;;; -----------------------------------------------------------------------
;;; Group 3: Concrete Counterexamples, CWE-681 Exactness & (diagnostic ...)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Concrete Counterexamples, CWE-681 & Diagnostic Output ---\n")

;; 3.1 Buggy rewrite: xor(x, y) != x + y -> returns concrete counterexample model verified at 64-bit
(let* ((lhs '(sym-xor (sym-in %rdi) (sym-in %rsi)))
       (rhs '(sym-add (sym-in %rdi) (sym-in %rsi)))
       (res (axiom-bv-prove-implication '() lhs rhs '() '() (cons 4096 '()))))
  (assert-equal "3.1a buggy xor=add refuted as invalid" 'invalid (car res))
  (assert-equal "3.1b counterexample wrapper present" 'counterexample (car (cadr res)))
  (let* ((cex-model (cadr (cadr res)))
         (m-sym (map (lambda (p) (cons (list 'sym-in (car p)) (cdr p))) cex-model))
         (vL (%bv-eval-u64 lhs m-sym))
         (vR (%bv-eval-u64 rhs m-sym)))
    (assert-true "3.1c counterexample binds non-empty registers" (pair? cex-model))
    (assert-false "3.1d concrete 64-bit evaluation confirms LHS != RHS" (= vL vR))))

;; 3.2 CWE-681 Staged-Width Soundness: (x & #xff) == x is TRUE at 8-bit, FALSE at 64-bit!
(let* ((lhs '(sym-and (sym-in %rdi) 255))
       (rhs '(sym-in %rdi))
       (res (axiom-bv-prove-implication '() lhs rhs '() '() (cons 4096 '()))))
  (assert-equal "3.2a (x & 0xff) = x MUST NOT be fooled by 8-bit UNSAT (CWE-681)" 'invalid (car res))
  (let* ((cex-model (cadr (cadr res)))
         (rdi-val (cdr (assoc '%rdi cex-model))))
    (assert-true "3.2b counterexample assigns value >= 256 in 64-bit" (>= rdi-val 256))))

;; 3.3 Structured (diagnostic ...) S-expression emission
(let ((prev-mode (diagnostic-format-mode))
      (prev-list (diagnostic-collected-list)))
  (set-diagnostic-format-mode! 'sexpr)
  (proof-format-bv-counterexample-diagnostic!
   'buggy_fn
   '(L_loop_head R_loop_head)
   '((%rdi . 1) (%rsi . 1)))
  (let ((last-d (car (diagnostic-collected-list))))
    (assert-true "3.3a AXIOM-EQUIV-CEX diagnostic recorded" (diagnostic? last-d))
    (assert-equal "3.3b diagnostic code is AXIOM-EQUIV-CEX" 'AXIOM-EQUIV-CEX (diagnostic-code last-d))
    (assert-equal "3.3c ast-path contains matching point pair"
                  '(equiv (L_loop_head R_loop_head))
                  (diagnostic-ast-path last-d))
    (assert-equal "3.3d counterexample contains concrete inputs"
                  '(inputs ((%rdi . 1) (%rsi . 1)))
                  (diagnostic-counterexample last-d))
    (assert-equal "3.3e fix-hint recommends rejecting unsafe opt"
                  '(patch reject-unsafe-opt)
                  (diagnostic-fix-hint last-d)))
  (set-diagnostic-format-mode! prev-mode))

;;; -----------------------------------------------------------------------
;;; Group 4: CWE-400 Fail-Closed Budget Limit
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Conflict Budget Fail-Closed Verification (CWE-400) ---\n")

(let ((saved (axiom-bv-max-conflicts)))
  (axiom-bv-set-max-conflicts! 1)
  (let ((res (axiom-bv-check-formula
              '()
              '(= (+ (sym-mul (sym-in %rdi) (sym-in %rsi)) 1)
                  (+ (sym-mul (sym-in %rdi) (sym-in %rsi)) 2)))))
    (assert-false "4.1a conflict budget 1 never falsely returns valid" (eq? (car res) 'valid)))
  (let ((res2 (axiom-bv-check-formula
               '()
               '(= (sym-mul (sym-in %rdi) (sym-in %rsi))
                   (sym-mul (sym-in %rdi) (sym-in %rdx))))))
    (assert-true "4.1b non-trivial formula hits conflict cap cleanly with 'unknown or 'invalid"
                 (not (eq? (car res2) 'valid))))
  (axiom-bv-set-max-conflicts! saved)
  (assert-equal "4.2 default max conflicts restored" saved (axiom-bv-max-conflicts)))

;;; -----------------------------------------------------------------------
;;; Group 5: Minimal-TCB LRAT Verification, Tamper Rejection & Fake UNSAT Guard
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: LRAT Proof Checking & Tampered Certificate Rejection (#1058) ---\n")

;; 5.1 Positive LRAT proofs: unit chain, RUP resolution, valid RAT, and bv-search-solve UNSAT
;; Variables: v1 -> pos=2, neg=3; v2 -> pos=4, neg=5; v3 -> pos=6, neg=7
(let* ((cnf-pigeon '((2 4) (3 4) (2 5) (3 5)))
       (proof-rup '((add 5 (4) (1 2))
                    (add 6 (5) (3 4))
                    (add 7 ()  (5 6)))))
  (assert-true "5.1a valid multi-step RUP LRAT proof accepted"
               (lrat-verify-unsat 2 cnf-pigeon proof-rup)))

;; RAT step check: formula ((2 4) (3 4) (5)), add (2) via RAT witness (-2 1), then derive () via (3 4 2)
(let* ((cnf-rat '((2 4) (3 4) (5)))
       (proof-rat '((add 4 (2) (-2 1))
                    (add 5 ()  (3 4 2)))))
  (assert-true "5.1b valid RAT LRAT step with negative hint ID accepted"
               (lrat-verify-unsat 2 cnf-rat proof-rat)))

;; Direct bv-search-solve -> UNSAT certificate must pass lrat-verify-unsat
(let* ((cnf-unsat '((2 4) (3 4) (2 5) (3 5)))
       (sres (bv-search-solve 2 cnf-unsat 1024)))
  (assert-equal "5.1c bv-search-solve returns unsat with certificate" 'unsat (car sres))
  (assert-true  "5.1d emitted certificate is non-empty LRAT trace" (pair? (cadr sres)))
  (assert-true  "5.1e lrat-verify-unsat verifies bv-search-solve certificate"
                (lrat-verify-unsat 2 cnf-unsat (cadr sres))))

;; Harder UNSAT needing level-1 branching & 1-UIP learned clauses (v1..v3):
;; (v1 v2), (~v1 v2), (v1 ~v2), (~v1 ~v2 v3), (~v1 ~v2 ~v3) ->Wait: use 3-var pure conflict at dlevel >= 1
(let* ((cnf-3 '((2 4 6) (2 4 7) (2 5 6) (2 5 7)
                (3 4 6) (3 4 7) (3 5 6) (3 5 7)))
       (sres (bv-search-solve 3 cnf-3 1024)))
  (assert-equal "5.1f 3-var full unsatisfiable CNF solved as unsat" 'unsat (car sres))
  (assert-true  "5.1g multi-branch 1-UIP LRAT trace passes lrat-verify-unsat"
                (lrat-verify-unsat 3 cnf-3 (cadr sres))))

;; 5.2 Tampered / Forged LRAT Certificate 100% Rejection
(let ((cnf '((2 4) (3 4) (2 5) (3 5))))
  (assert-false "5.2a empty LRAT proof rejected"
                (lrat-verify-unsat 2 cnf '()))
  (assert-false "5.2b valid add step missing empty clause rejected"
                (lrat-verify-unsat 2 cnf '((add 5 (4) (1 2)))))
  (assert-false "5.2c wrong hint clause ID rejected"
                (lrat-verify-unsat 2 cnf '((add 5 (4) (1 3))
                                           (add 6 () (5)))))
  (assert-false "5.2d deleted clause ID referenced in hint rejected"
                (lrat-verify-unsat 2 cnf '((del (1))
                                           (add 5 (4) (1 2))
                                           (add 6 () (5)))))
  (assert-false "5.2e non-unit hint (2+ unassigned lits) rejected"
                (lrat-verify-unsat 2 cnf '((add 5 () (1 4)))))
  (assert-false "5.2f non-monotonic / overwrite clause ID rejected"
                (lrat-verify-unsat 2 cnf '((add 4 () (1 2 3 4)))))
  (assert-false "5.2g out-of-range variable literal rejected"
                (lrat-verify-unsat 2 cnf '((add 5 (99) (1))
                                           (add 6 () (5)))))
  (let ((saved-steps (lrat-max-steps)))
    (lrat-set-max-steps! 1)
    (assert-false "5.2h LRAT step budget exceeded rejected (CWE-400)"
                  (lrat-verify-unsat 2 cnf '((add 5 (4) (1 2))
                                             (add 6 (5) (3 4))
                                             (add 7 () (5 6)))))
    (lrat-set-max-steps! saved-steps))
  ;; Missing active RAT witness for ~pivot (neg(2) = 3 appears in clauses 2 & 4, only -2 provided)
  (assert-false "5.2i RAT step missing active ~pivot witness rejected"
                (lrat-verify-unsat 2 cnf '((add 5 (2) (-2 1))
                                           (add 6 () (5))))))

;; 5.3 Simulated Buggy Solver (Fake UNSAT) Must Fail-Closed in bv_solver TCB Bridge
(let ((orig-fn (car *axiom-bv-search-proc*)))
  (axiom-bv-set-search-proc!
   (lambda (nv cls max-c)
     ;; Buggy / adversarial untrusted solver claims UNSAT with a forged empty proof!
     (list 'unsat '((add 99999 () (1))))))
  (let ((res (axiom-bv-check-formula
              '()
              '(= (sym-xor (sym-in %rdi) (sym-in %rsi))
                  (sym-add (sym-in %rdi) (sym-in %rsi))))))
    (assert-equal "5.3a fake UNSAT from buggy search proc MUST NOT return valid" 'unknown (car res))
    (assert-equal "5.3b failure reason identifies lrat-verification-failed"
                  'lrat-verification-failed (car (cadr res))))
  (axiom-bv-reset-search-proc!)
  (assert-true "5.3c original bv-search-solve restored" (eq? (car *axiom-bv-search-proc*) orig-fn))
  ;; Confirm restored verifier still proves real 64-bit theorem
  (let ((res-ok (axiom-bv-check-formula
                 '()
                 '(= (sym-add (sym-in %rdi) (sym-in %rsi))
                     (sym-add (sym-xor (sym-in %rdi) (sym-in %rsi))
                              (sym-shl (sym-and (sym-in %rdi) (sym-in %rsi)) 1))))))
    (assert-equal "5.3d restored LRAT-verified solver proves 64-bit theorem as valid" 'valid (car res-ok))))

;; -----------------------------------------------------------------------
;; Group 6: Issue #1343 — trunc/sext/zext, div/rem, SIMD v128, FP bits & LRAT Cache
;; -----------------------------------------------------------------------

;; 6.1 Multi-width trunc / zext / sext
(axiom-lrat-cache-reset!)
(let ((r-trunc (axiom-bv-check-formula
                '()
                '(= (trunc (sym-in %rdi) 8)
                    (sym-and (sym-in %rdi) 255))))
      (r-zext (axiom-bv-check-formula
               '()
               '(= (zext (trunc (sym-in %rdi) 16) 16)
                   (sym-and (sym-in %rdi) 65535))))
      (r-sext-bad (axiom-bv-check-formula
                   '()
                   '(= (sext (sym-in %rdi) 8)
                       (zext (sym-in %rdi) 8)))))
  (assert-equal "6.1a (trunc x 8) == (and x 255) proved valid" 'valid (car r-trunc))
  (assert-equal "6.1b (zext (trunc x 16) 16) == (and x 65535) proved valid" 'valid (car r-zext))
  (assert-equal "6.1c (sext x 8) == (zext x 8) refuted with counterexample" 'invalid (car r-sext-bad)))

;; 6.2 Unsigned/Signed div & rem (strength reduction, b==0, INT64_MIN/-1, counterexample)
(let ((r-udiv-p2 (axiom-bv-check-formula
                  '()
                  '(= (udiv (sym-in %rdi) 8)
                      (shr (sym-in %rdi) 3))))
      (r-urem-p2 (axiom-bv-check-formula
                  '()
                  '(= (urem (sym-in %rdi) 8)
                      (bit-and (sym-in %rdi) 7))))
      (r-udiv-0 (axiom-bv-check-formula
                 '()
                 '(= (udiv (sym-in %rdi) 0) 18446744073709551615)))
      (r-urem-0 (axiom-bv-check-formula
                 '()
                 '(= (urem (sym-in %rdi) 0) (sym-in %rdi))))
      (r-sdiv-min (axiom-bv-check-formula
                   '()
                   '(= (sdiv 9223372036854775808 18446744073709551615)
                       9223372036854775808)))
      (r-srem-min (axiom-bv-check-formula
                   '()
                   '(= (srem 9223372036854775808 18446744073709551615) 0)))
      (r-sdiv-bad (axiom-bv-check-formula
                   '()
                   '(= (sdiv (sym-in %rdi) 2)
                       (sar (sym-in %rdi) 1)))))
  (assert-equal "6.2a (udiv x 8) == (shr x 3) proved valid" 'valid (car r-udiv-p2))
  (assert-equal "6.2b (urem x 8) == (and x 7) proved valid" 'valid (car r-urem-p2))
  (assert-equal "6.2c (udiv x 0) == UINT64_MAX proved valid" 'valid (car r-udiv-0))
  (assert-equal "6.2d (urem x 0) == x proved valid" 'valid (car r-urem-0))
  (assert-equal "6.2e (sdiv INT64_MIN -1) == INT64_MIN proved valid" 'valid (car r-sdiv-min))
  (assert-equal "6.2f (srem INT64_MIN -1) == 0 proved valid" 'valid (car r-srem-min))
  (assert-equal "6.2g (sdiv x 2) == (sar x 1) refuted on odd negative" 'invalid (car r-sdiv-bad)))

;; 6.3 128-bit SIMD lane-decomposed equivalence
(let ((r-v128-ok (axiom-bv-check-v128-equiv
                  '()
                  '(v64-add-i32x2 (sym-in %a_lo) (sym-in %b_lo))
                  '(v64-add-i32x2 (sym-in %a_hi) (sym-in %b_hi))
                  '(v64-add-i32x2 (sym-in %b_lo) (sym-in %a_lo))
                  '(v64-add-i32x2 (sym-in %b_hi) (sym-in %a_hi))))
      (r-v128-sub (axiom-bv-check-formula
                   '()
                   '(= (v64-sub-i32x2 (sym-in %a) (sym-in %a)) 0)))
      (r-v128-splat (axiom-bv-check-formula
                     '()
                     '(= (trunc (v64-splat-i32 (sym-in %a)) 32)
                         (shr (v64-splat-i32 (sym-in %a)) 32))))
      (r-v128-bad (axiom-bv-check-formula
                   '()
                   '(= (v64-add-i32x2 (sym-in %a) (sym-in %b))
                       (+ (sym-in %a) (sym-in %b))))))
  (assert-equal "6.3a 128-bit i32x4 lane addition commutativity proved valid" 'valid (car r-v128-ok))
  (assert-equal "6.3b (v64-sub-i32x2 a a) == 0 proved valid" 'valid (car r-v128-sub))
  (assert-equal "6.3c (v64-splat-i32 a) lo == hi proved valid" 'valid (car r-v128-splat))
  (assert-equal "6.3d v64-add-i32x2 != 64-bit add refuted (bit-31 carry)" 'invalid (car r-v128-bad)))

;; 6.4 IEEE-754 64-bit bit-level ops (sign bit & NaN payload preservation)
(let ((r-fneg (axiom-bv-check-formula
               '()
               '(= (f64-neg (f64-neg (sym-in %x))) (sym-in %x))))
      (r-fabs (axiom-bv-check-formula
               '()
               '(= (f64-abs (f64-neg (sym-in %x))) (f64-abs (sym-in %x)))))
      (r-fcs (axiom-bv-check-formula
              '()
              '(= (f64-copysign (f64-abs (sym-in %x)) (sym-in %x)) (sym-in %x))))
      (r-fabs-bad (axiom-bv-check-formula
                   '()
                   '(= (f64-abs (sym-in %x)) (sym-in %x)))))
  (assert-equal "6.4a (f64-neg (f64-neg x)) == x proved valid" 'valid (car r-fneg))
  (assert-equal "6.4b (f64-abs (f64-neg x)) == (f64-abs x) proved valid" 'valid (car r-fabs))
  (assert-equal "6.4c (f64-copysign (f64-abs x) x) == x proved valid" 'valid (car r-fcs))
  (assert-equal "6.4d (f64-abs x) == x refuted on negative/NaN sign bit" 'invalid (car r-fabs-bad)))

;; 6.5 Incremental LRAT Proof Cache (hit skips search + 1-bit tamper Fail-Closed)
(axiom-lrat-cache-reset!)
(let* ((thm '(= (sym-add (sym-in %rdi) (sym-in %rsi))
                (sym-add (sym-xor (sym-in %rdi) (sym-in %rsi))
                         (sym-shl (sym-and (sym-in %rdi) (sym-in %rsi)) 1))))
       (r1 (axiom-bv-check-formula '() thm))
       (st1 (axiom-lrat-cache-stats))
       (search-called? (cons #f '())))
  (assert-equal "6.5a first run proves theorem valid and populates cache" 'valid (car r1))
  (assert-true "6.5b cache recorded at least 1 miss" (> (cdr (assq 'misses st1)) 0))
  (assert-true "6.5c cache stores verified LRAT proof entry" (> (cdr (assq 'entries st1)) 0))
  ;; Install trap search proc: second run MUST hit LRAT cache and skip search!
  (axiom-bv-set-search-proc!
   (lambda (nv cls max-c)
     (set-car! search-called? #t)
     (list 'unknown 'search-should-be-skipped)))
  (let* ((r2 (axiom-bv-check-formula '() thm))
         (st2 (axiom-lrat-cache-stats)))
    (assert-equal "6.5d second run proves theorem valid from LRAT cache" 'valid (car r2))
    (assert-false "6.5e cached re-verification skipped untrusted search" (car search-called?))
    (assert-true "6.5f cache hit counter incremented" (> (cdr (assq 'hits st2)) 0)))
  ;; Tamper cached LRAT proof: MUST fail closed (CWE-345)!
  (assert-true "6.5g corrupted cached LRAT proof" (axiom-lrat-cache-corrupt-for-test!))
  (let* ((r3 (axiom-bv-check-formula '() thm))
         (st3 (axiom-lrat-cache-stats)))
    (assert-equal "6.5h tampered LRAT cache entry rejected Fail-Closed" 'unknown (car r3))
    (assert-equal "6.5i failure reason is lrat-verification-failed"
                  'lrat-verification-failed (car (cadr r3)))
    (assert-true "6.5j tamper-rejected counter incremented" (> (cdr (assq 'tamper-rejected st3)) 0)))
  (axiom-bv-reset-search-proc!)
  (axiom-lrat-cache-reset!))

;;; -----------------------------------------------------------------------
;;; Group 7: Width-Aware BV Solving, SAT Reduction & CWE-681 Soundness (#1393)
;;; -----------------------------------------------------------------------
(display "\n--- Group 7: Width-Aware BV Solving & CWE-681 Fallback (#1393) ---\n")

(let* ((thm-add '(= (sym-add (sym-in %x) (sym-in %y))
                    (sym-add (sym-xor (sym-in %x) (sym-in %y))
                             (sym-shl (sym-and (sym-in %x) (sym-in %y)) 1))))
       (c32 '(define-lir-contract w32_add_c (:reg-types ((%x u32) (%y u32)))))
       (uf32 (axiom-contract->unary-facts c32))
       (r32 (axiom-bv-check-formula-with-facts '() thm-add uf32))
       (st32 (axiom-bv-last-stats))
       (r64 (axiom-bv-check-formula '() thm-add))
       (st64 (axiom-bv-last-stats)))
  (assert-equal "7.1a 32-bit xor+shift add identity proved valid" 'valid (car r32))
  (assert-equal "7.1b 32-bit proof solved at width 32" 32 (car st32))
  (assert-equal "7.1c 64-bit proof solved at width 64" 64 (car st64))
  (assert-true  "7.1d 32-bit SAT vars strictly smaller than 64-bit"
                (< (cadr st32) (cadr st64))))

;; 7.2 8-bit and 16-bit LRAT-verified identities + SAT reduction
(let* ((c8 '(define-lir-contract w8_c (:reg-types ((%x u8) (%y u8)))))
       (uf8 (axiom-contract->unary-facts c8))
       (r8-mask (axiom-bv-check-formula-with-facts '() '(= (sym-and (sym-in %x) 255) (sym-in %x)) uf8))
       (st8-mask (axiom-bv-last-stats))
       (r8-add (axiom-bv-check-formula-with-facts
                '()
                '(= (sym-add (sym-in %x) (sym-in %y))
                    (sym-add (sym-xor (sym-in %x) (sym-in %y))
                             (sym-shl (sym-and (sym-in %x) (sym-in %y)) 1)))
                uf8))
       (st8-add (axiom-bv-last-stats))
       (c16 '(define-lir-contract w16_c (:reg-types ((%x u16)))))
       (uf16 (axiom-contract->unary-facts c16))
       (r16-neg (axiom-bv-check-formula-with-facts '() '(= (sym-add (sym-not (sym-in %x)) 1) (sym-neg (sym-in %x))) uf16))
       (st16 (axiom-bv-last-stats))
       (r64-mask (axiom-bv-check-formula-with-facts '() '(= (sym-and (sym-in %x) 255) (sym-in %x)) '()))
       (st64-mask (axiom-bv-last-stats))
       (r32-ref (axiom-bv-check-formula-with-facts
                 '()
                 '(= (sym-add (sym-in %x) (sym-in %y))
                     (sym-add (sym-xor (sym-in %x) (sym-in %y))
                              (sym-shl (sym-and (sym-in %x) (sym-in %y)) 1)))
                 '((bv-width %x 32 #f) (bv-width %y 32 #f))))
       (st32-ref (axiom-bv-last-stats)))
  (assert-equal "7.2a (x & 255) == x proved valid for u8" 'valid (car r8-mask))
  (assert-equal "7.2b u8 proof solved at width 8" 8 (car st8-mask))
  (assert-equal "7.2c 8-bit xor+shift add identity proved valid" 'valid (car r8-add))
  (assert-true  "7.2d 8-bit SAT vars strictly smaller than 32-bit"
                (< (cadr st8-add) (cadr st32-ref)))
  (assert-equal "7.2e 16-bit (~x + 1) == -x proved valid" 'valid (car r16-neg))
  (assert-equal "7.2f u16 proof solved at width 16" 16 (car st16))
  (assert-equal "7.2g untyped (x & 255) == x MUST fail at 64-bit (CWE-681)" 'invalid (car r64-mask))
  (assert-equal "7.2h untyped mask refuted at width 64" 64 (car st64-mask))
  (assert-equal "7.2i 32-bit add ref check valid" 'valid (car r32-ref))
  (assert-equal "7.2j 32-bit ref width 32" 32 (car st32-ref)))

;; 7.3 CWE-681 Fail-Closed fallbacks to 64-bit & 32-bit concrete counterexample
(let* ((r-mixed (axiom-bv-check-formula-with-facts
                 '()
                 '(= (sym-add (sym-in %x) (sym-in %y))
                     (sym-add (sym-in %y) (sym-in %x)))
                 '((bv-width %x 32 #f))))
       (st-mixed (axiom-bv-last-stats))
       (r-conf (axiom-bv-check-formula-with-facts
                '()
                '(= (sym-and (sym-in %x) 255) (sym-in %x))
                '((bv-width %x 8 #f) (bv-width %x 32 #f))))
       (st-conf (axiom-bv-last-stats))
       (r-lit (axiom-bv-check-formula-with-facts
               '()
               '(= (sym-and (sym-in %x) 300) (sym-and 300 (sym-in %x)))
               '((bv-width %x 8 #f))))
       (st-lit (axiom-bv-last-stats))
       (r-bad32 (axiom-bv-check-formula-with-facts
                 '()
                 '(= (sym-xor (sym-in %x) (sym-in %y))
                     (sym-add (sym-in %x) (sym-in %y)))
                 '((bv-width %x 32 #f) (bv-width %y 32 #f))))
       (st-bad32 (axiom-bv-last-stats)))
  (assert-equal "7.3a mixed u32/untyped falls back to width 64" 64 (car st-mixed))
  (assert-equal "7.3b mixed u32/untyped still proved valid" 'valid (car r-mixed))
  (assert-equal "7.3c conflicting unary-facts falls back to width 64" 64 (car st-conf))
  (assert-equal "7.3d conflicting facts (x & 255) == x refuted at 64-bit" 'invalid (car r-conf))
  (assert-equal "7.3e out-of-range literal 300 with u8 falls back to width 64" 64 (car st-lit))
  (assert-equal "7.3f out-of-range literal formula still valid" 'valid (car r-lit))
  (assert-equal "7.3g false 32-bit xor=add refuted invalid" 'invalid (car r-bad32))
  (assert-equal "7.3h false 32-bit xor=add reported width 32" 32 (car st-bad32)))

;; 7.4 End-to-End Typed L_mir_ssa simulation closed by width-aware BV solver
(let* ((orig '((%block L_e ((%reg u32 %rdi) (%reg u32 %rsi))
                 (%add (%reg u32 %rax) (%reg u32 %rdi) (%reg u32 %rsi))
                 (%ret))))
       (opt  '((%block R_e ((%reg u32 %rdi) (%reg u32 %rsi))
                 (%xor (%reg u32 %rax) (%reg u32 %rdi) (%reg u32 %rsi))
                 (%and (%reg u32 %r10) (%reg u32 %rdi) (%reg u32 %rsi))
                 (%shl (%reg u32 %r10) (%reg u32 %r10) 1)
                 (%add (%reg u32 %rax) (%reg u32 %rax) (%reg u32 %r10))
                 (%ret))))
       (sc (axiom-synthesize-lir-contract 'mir_bv_xor_add orig '()))
       (uf (axiom-contract->unary-facts (cadr sc)))
       (proof '(equiv-proof
                 (target-fn "mir_bv_xor_add")
                 (matching-points
                   ((L_e R_e) (relation (equal-machine-state? L R))))
                 (obs-spec sysv-amd64-obs)))
       (res (axiom-verify-simulation proof orig opt uf)))
  (assert-true  "7.4a contract auto-synthesized from Typed L_mir_ssa" (car sc))
  (assert-equal "7.4b Typed L_mir_ssa simulation proved with width-aware BV" 'proved (car res))
  (assert-true  "7.4c genuine *proof-seal-cap* issued" (eq? (cadr res) *proof-seal-cap*)))

(test-end)
