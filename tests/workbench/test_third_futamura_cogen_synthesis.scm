;;; =======================================================================
;;; Test Suite: 3rd Futamura Projection Direct Cogen Meta-Generator
;;;             & Hybrid IR Boundary Contract (Issue #1398)
;;; =======================================================================
;;; Groups:
;;;   1. <cogen-meta-spec>, SSOT value-repr resolution, picopass rules
;;;   2. Standalone Direct Cogen source synthesis & branch evaporation
;;;   3. 5-Way equivalence, picopass LIR folding, synthesized source load
;;;   4. Hybrid IR boundary contract (always Fail-Closed at verifier=0)
;;;   5. Security negative tests (CWE-20 / CWE-94 / CWE-400)
;;;   6. Synthesis determinism (byte-identical 2-run output)
;;; =======================================================================

(register-case-a-cogen-spec! (make-scheme-cogen-interp-spec))

(define (t1398-ok? res) (and (pair? res) (eq? (car res) 'ok)))
(define (t1398-err-code? res code)
  (and (pair? res) (eq? (car res) 'err) (pair? (cdr res)) (eq? (cadr res) code)))

(define (t1398-make-list-n n item)
  (let loop ((i 0) (acc '()))
    (if (>= i n) acc (loop (+ i 1) (cons item acc)))))

;;; -----------------------------------------------------------------------
;;; Group 1: <cogen-meta-spec>, SSOT value-repr, picopass rule lookup
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: <cogen-meta-spec> & SSOT Value-Repr Resolution ---\n")

(let ((s-tag (runtime-model->cogen-meta-spec 'tagging))
      (s-nan (runtime-model->cogen-meta-spec 'nan-boxing))
      (s-raw (runtime-model->cogen-meta-spec 'raw-c))
      (s-bad (runtime-model->cogen-meta-spec 'unknown-model)))
  (assert-true "1.1 runtime-model->cogen-meta-spec 'tagging ok" (t1398-ok? s-tag))
  (assert-true "1.2 cogen-meta-spec? predicate" (cogen-meta-spec? (cadr s-tag)))
  (assert-equal "1.3 tagging default target-ir" 'lir-tree (cogen-meta-spec-target-ir (cadr s-tag)))
  (assert-true "1.4 runtime-model->cogen-meta-spec 'nan-boxing ok" (t1398-ok? s-nan))
  (assert-equal "1.5 nan-boxing default bta-lattice" 'psds-field (cogen-meta-spec-bta-lattice (cadr s-nan)))
  (assert-true "1.6 runtime-model->cogen-meta-spec 'raw-c ok" (t1398-ok? s-raw))
  (assert-equal "1.7 raw-c default target-ir" 'production-mir-ssa (cogen-meta-spec-target-ir (cadr s-raw)))
  (assert-true "1.8 unknown model rejected COGEN-META-001" (t1398-err-code? s-bad 'COGEN-META-001)))

(let ((r-tag (cogen-meta-resolve-value-repr 'tagging))
      (r-nan (cogen-meta-resolve-value-repr 'nan-boxing))
      (r-raw (cogen-meta-resolve-value-repr 'raw-c)))
  (assert-true "1.9 SSOT tagging ok" (t1398-ok? r-tag))
  (assert-equal "1.10 tagging shift=3" 3 (cdr (assq 'fixnum-shift (cadr r-tag))))
  (assert-equal "1.11 tagging mask=7" 7 (cdr (assq 'tag-mask (cadr r-tag))))
  (assert-true "1.12 SSOT nan-boxing ok" (t1398-ok? r-nan))
  (assert-equal "1.13 nan-boxing base matches NAN_BOX_BASE"
                NAN_BOX_BASE (cdr (assq 'nan-base (cadr r-nan))))
  (assert-true "1.14 SSOT raw-c ok" (t1398-ok? r-raw))
  (assert-equal "1.15 raw-c tag-mask=0" 0 (cdr (assq 'tag-mask (cadr r-raw))))
  (assert-equal "1.16 raw-c align=8" 8 (cdr (assq 'align (cadr r-raw)))))

(let* ((lir-rules (nanopass-list-lir-rules))
       (inline-rule (list 'picopass-rule 'strip-id 'LIR-ID 'identity-op))
       (spec-inline (make-cogen-meta-spec 'custom-inline 'tagging '4-level 'lir-tree
                                          (list 'fold-const-arith 'elim-dead-if inline-rule)))
       (v-inline (validate-cogen-meta-spec spec-inline)))
  (assert-true "1.17 inline picopass-rule + builtin rules validate ok" (t1398-ok? v-inline))
  (if (pair? lir-rules)
      (let* ((rname (nanopass-lir-rule-name (car lir-rules)))
             (spec-reg (make-cogen-meta-spec 'custom-reg 'tagging '4-level 'lir-tree (list rname))))
        (assert-true "1.18 registered define-lir-picopass rule validates ok"
                     (t1398-ok? (validate-cogen-meta-spec spec-reg))))
      (assert-true "1.18 registered lir rules optional check" #t)))

;;; -----------------------------------------------------------------------
;;; Group 2: Standalone Source Synthesis & Branch Evaporation
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Source Synthesis & Branch Evaporation ---\n")

(let ((models '(tagging nan-boxing raw-c)))
  (for-each
   (lambda (m)
     (let ((res (futamura-third-projection-synthesize-source m)))
       (assert-true (string-append "2.x synthesize ok for " (symbol->string m)) (t1398-ok? res))
       (let* ((payload (cadr res))
              (src (car payload))
              (evap (cogen-meta-verify-branch-evaporation src m)))
         (assert-true (string-append "2.x non-empty source for " (symbol->string m))
                      (> (string-length src) 100))
         (assert-true (string-append "2.x branch evaporation pass for " (symbol->string m))
                      (t1398-ok? evap)))))
   models))

(let* ((bad-src-1 "(define (f) (if (eq? runtime-model 'nan-boxing) 1 0))")
       (bad-src-2 "(define COGEN-FIXNUM-SHIFT 3) (define x (nan-box-int32 1))")
       (e1 (cogen-meta-verify-branch-evaporation bad-src-1 'tagging))
       (e2 (cogen-meta-verify-branch-evaporation bad-src-2 'tagging)))
  (assert-true "2.7 evaporation rejects runtime-model dispatch" (t1398-err-code? e1 'COGEN-META-EVAP-001))
  (assert-true "2.8 evaporation rejects non-selected nan-box branch" (t1398-err-code? e2 'COGEN-META-EVAP-001)))

;;; -----------------------------------------------------------------------
;;; Group 3: 5-Way Equivalence, Picopass Folding & Synthesized Module Eval
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: 5-Way Equivalence & Picopass Folding ---\n")

(let ((cases
       (list
        (list "3.1 literal" 42 '() 42)
        (list "3.2 arithmetic let" '(let ((x 10) (y 15)) (+ (* x 2) (* y 2))) '() 50)
        (list "3.3 staged conditional"
              '(let ((dyn (stage-later 5)))
                 (if (stage-now (< 2 5))
                     (+ dyn (stage-now (* 6 10)))
                     0))
              '() 65)
        (list "3.4 recursive fact"
              '(letrec ((fact (lambda (n) (if (<= n 1) 1 (* n (fact (- n 1)))))))
                 (fact (stage-later 5)))
              '() 120))))
  (for-each
   (lambda (tc)
     (let ((res5 (verify-core-anf-five-way-equivalence (cadr tc) (caddr tc))))
       (assert-true (string-append (car tc) " 5-way eq?") (car res5))
       (assert-equal (string-append (car tc) " value") (cadddr tc) (list-ref res5 4))))
   cases))

(let* ((spec (make-scheme-cogen-interp-spec))
       (comp2 (futamura-second-projection spec 'tagging))
       (comp3 ((futamura-third-projection 'tagging) spec))
       (staged '(let ((x 12)) (+ (stage-now (* 2 3)) x)))
       (lir2 (comp2 staged (gfd-empty)))
       (lir3 (comp3 staged (gfd-empty))))
  (assert-equal "3.5 2nd and 3rd projections produce identical default LIR" lir2 lir3)
  (assert-equal "3.6 default 3rd projection LIR evaluates to 18" 18 (lir-eval lir3 (make-vector 1 #f))))

(let* ((spec (make-scheme-cogen-interp-spec))
       (mspec (make-cogen-meta-spec 'pico-fold-cogen 'tagging '4-level 'lir-tree
                                    '(fold-const-arith elim-dead-if)))
       (comp-raw ((futamura-third-projection 'tagging) spec))
       (comp-opt ((futamura-third-projection mspec) spec))
       (prog '(if 1 (+ (* 3 4) 5) (+ 99 1)))
       (lir-raw (comp-raw prog (gfd-empty)))
       (lir-opt (comp-opt prog (gfd-empty))))
  (assert-equal "3.7 picopass folds dead-if + const arith to LIR-CONST 17"
                '(LIR-CONST 17) lir-opt)
  (assert-equal "3.8 folded LIR matches raw LIR eval"
                (lir-eval lir-raw (make-vector 1 #f))
                (lir-eval lir-opt (make-vector 1 #f))))

;; Verify CWE-369: division by zero is NOT constant-folded
(let* ((spec (make-scheme-cogen-interp-spec))
       (mspec (make-cogen-meta-spec 'pico-div0-cogen 'tagging '4-level 'lir-tree '(fold-const-arith)))
       (comp-opt ((futamura-third-projection mspec) spec))
       (lir-div0 (comp-opt '(/ 10 0) (gfd-empty))))
  (assert-equal "3.9 fold-const-arith leaves (/ 10 0) unfolded (CWE-369)"
                'LIR-BINOP (car lir-div0)))

;; Verify synthesized standalone source parses cleanly as valid S-expressions
(let* ((mspec (make-cogen-meta-spec 'synth-parse-mod 'tagging '4-level 'lir-tree
                                    '(fold-const-arith elim-dead-if)))
       (res (futamura-third-projection-synthesize-source mspec))
       (src (car (cadr res)))
       (forms (call-with-port (open-input-string src)
                (lambda (p)
                  (let loop ((acc '()))
                    (let ((f (read p)))
                      (if (eof-object? f) (reverse acc) (loop (cons f acc)))))))))
  (assert-true "3.10 synthesized standalone source parses into >= 10 top-level forms"
               (>= (length forms) 10))
  (assert-true "3.11 synthesized source contains derive-compiler entry"
               (let loop ((fs forms))
                 (and (pair? fs)
                      (or (and (pair? (car fs))
                               (eq? (caar fs) 'define)
                               (pair? (cdar fs))
                               (pair? (cadar fs))
                               (eq? (caadar fs) 'synth-parse-mod-derive-compiler))
                          (loop (cdr fs)))))))

;;; -----------------------------------------------------------------------
;;; Group 4: Hybrid IR Boundary Contract (Always Fail-Closed)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Hybrid IR Boundary Contract ---\n")

(let ((prev-lvl (verifier-level)))
  (set-verifier-level! 0)
  (let* ((anf-mspec (make-cogen-meta-spec 'anf-boundary-cogen 'tagging '4-level 'production-anf '()))
         (anf-comp ((futamura-third-projection anf-mspec) (make-scheme-cogen-interp-spec)))
         (anf-out (anf-comp '(+ 10 20) (gfd-empty)))
         (mir-mspec (make-cogen-meta-spec 'mir-boundary-cogen 'raw-c 'strict-static 'production-mir-ssa '()))
         (mir-comp ((futamura-third-projection mir-mspec) (make-scheme-cogen-interp-spec)))
         (mir-out (mir-comp '(+ 10 20) (gfd-empty))))
    (assert-true "4.1 production-anf output passes boundary check at verifier=0"
                 (t1398-ok? (cogen-meta-verify-hybrid-boundary 'production-anf anf-out)))
    (assert-true "4.2 production-mir-ssa output passes boundary check at verifier=0"
                 (t1398-ok? (cogen-meta-verify-hybrid-boundary 'production-mir-ssa mir-out)))
    (assert-true "4.3 production-mir-ssa connects directly to lower-mir-ssa-to-mach-lir"
                 (let ((ml (lower-mir-ssa-to-mach-lir mir-out)))
                   (and (pair? ml) (eq? (car ml) '%lir-program)))))
  ;; Negative boundary leak tests
  (assert-true "4.4 production-anf rejects stage-meta leak"
               (t1398-err-code? (cogen-meta-verify-hybrid-boundary 'production-anf '(stage-now 1))
                                'COGEN-META-BOUNDARY-001))
  (assert-true "4.5 production-mir-ssa rejects phys-reg leak"
               (t1398-err-code? (cogen-meta-verify-hybrid-boundary 'production-mir-ssa
                                                                   '(%lir-program (strings) (stackmaps) (%lir-functions) (%lir-main (body (mov %rax 1)))))
                                'COGEN-META-BOUNDARY-001))
  (assert-true "4.6 production-mir-ssa rejects malformed MIR"
               (t1398-err-code? (cogen-meta-verify-hybrid-boundary 'production-mir-ssa '(not-a-mir-program))
                                'COGEN-META-BOUNDARY-001))
  (assert-true "4.7 lir-tree accepts valid tree"
               (t1398-ok? (cogen-meta-verify-hybrid-boundary 'lir-tree '(LIR-BINOP + (LIR-CONST 1) (LIR-CONST 2)))))
  (assert-true "4.8 lir-tree rejects mach-op leak"
               (t1398-err-code? (cogen-meta-verify-hybrid-boundary 'lir-tree '(movq %rax 1))
                                'COGEN-META-BOUNDARY-001))
  (assert-true "4.9 lir-tree rejects elf-section leak"
               (t1398-err-code? (cogen-meta-verify-hybrid-boundary 'lir-tree '(%elf-section ".text"))
                                'COGEN-META-BOUNDARY-001))
  (set-verifier-level! prev-lvl))

;;; -----------------------------------------------------------------------
;;; Group 5: Security Negative Tests (CWE-20 / CWE-94 / CWE-400)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Security Negative Tests ---\n")

(assert-true "5.1 CWE-20 bad value-repr -> COGEN-META-001"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm1 'bogus '4-level 'lir-tree '()))
              'COGEN-META-001))
(assert-true "5.2 CWE-20 bad bta-lattice -> COGEN-META-002"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm2 'tagging 'bogus 'lir-tree '()))
              'COGEN-META-002))
(assert-true "5.3 CWE-20 bad target-ir -> COGEN-META-003"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm3 'tagging '4-level 'bogus '()))
              'COGEN-META-003))
(assert-true "5.4 CWE-20 unknown picopass rule -> COGEN-META-003"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm4 'tagging '4-level 'lir-tree '(no-such-rule)))
              'COGEN-META-003))
(assert-true "5.5 CWE-20 bad inline emit-kind -> COGEN-META-003"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm5 'tagging '4-level 'lir-tree
                                                              '((picopass-rule r1 LIR-X evil-emit))))
              'COGEN-META-003))
(assert-true "5.6 CWE-94 injection in module name -> COGEN-META-004"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec "bad)(exit 1" 'tagging '4-level 'lir-tree '()))
              'COGEN-META-004))
(assert-true "5.7 CWE-94 injection in inline rule name -> COGEN-META-004"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm7 'tagging '4-level 'lir-tree
                                                              (list (list 'picopass-rule "r)(bad" 'LIR-X 'identity-op))))
              'COGEN-META-004))
(assert-true "5.8 CWE-400 excessive fuel-limit -> COGEN-META-400"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec-with-limits 'm8 'tagging '4-level 'lir-tree '() 999999 64 65536))
              'COGEN-META-400))
(assert-true "5.9 CWE-400 excessive depth-limit -> COGEN-META-400"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec-with-limits 'm9 'tagging '4-level 'lir-tree '() 1024 999 65536))
              'COGEN-META-400))
(assert-true "5.10 CWE-400 excessive max-source-bytes -> COGEN-META-400"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec-with-limits 'm10 'tagging '4-level 'lir-tree '() 1024 64 9999999))
              'COGEN-META-400))
(assert-true "5.11 CWE-400 >256 picopass rules -> COGEN-META-400"
             (t1398-err-code?
              (validate-cogen-meta-spec (make-cogen-meta-spec 'm11 'tagging '4-level 'lir-tree
                                                              (t1398-make-list-n 257 'fold-const-arith)))
              'COGEN-META-400))
(assert-true "5.12 CWE-400 tiny max-source-bytes triggers COGEN-META-400"
             (t1398-err-code?
              (futamura-third-projection-synthesize-source
               (make-cogen-meta-spec-with-limits 'm12 'tagging '4-level 'lir-tree '() 1024 64 64))
              'COGEN-META-400))

;;; -----------------------------------------------------------------------
;;; Group 6: Synthesis Determinism (3-Stage Fixed-Point Compatibility)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: Synthesis Determinism ---\n")

(let* ((mspec (make-cogen-meta-spec 'det-cogen 'nan-boxing 'psds-field 'lir-tree
                                    '(fold-const-arith elim-dead-if fold-psds-field)))
       (r1 (futamura-third-projection-synthesize-source mspec))
       (r2 (futamura-third-projection-synthesize-source mspec)))
  (assert-true "6.1 both deterministic runs ok" (and (t1398-ok? r1) (t1398-ok? r2)))
  (assert-true "6.2 two syntheses produce byte-identical source"
               (string=? (car (cadr r1)) (car (cadr r2))))
  (assert-true "6.3 deterministic source passes branch evaporation"
               (t1398-ok? (cogen-meta-verify-branch-evaporation (car (cadr r1)) 'nan-boxing))))

(assert-report)
