;;; =======================================================================
;;; Test Suite: Axiom × AI Autonomous Repair Protocol (#1137)
;;; Verifies:
;;;   1. Unified S-expression diagnostic fields: phase, counterexample, fix-hint
;;;   2. Standardized exit codes (0..4) across BV cex, security, budget, audit
;;;   3. proof-superopt-verify-file (valid accepted vs forged/invalid rejected)
;;; =======================================================================

(display "\n=== [Test Suite: Axiom × AI Repair Protocol (#1137)] ===\n\n")

(let ((orig-abort (car *compiler-abort-on-error*))
      (orig-fmt (diagnostic-format-mode))
      (orig-suppress (diagnostic-suppress-output?)))
  (set-car! *compiler-abort-on-error* #f)
  (set-diagnostic-format-mode! 'sexpr)
  (set-diagnostic-suppress-output! #t)

  ;; Group 1: Unified S-expr diagnostic fields (phase, counterexample, fix-hint)
  (display "--- Group 1: Unified S-expr Diagnostic Schema ---\n")
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (let* ((sp (make-source-span "sample.rules" 1 1 1 10 #f 0))
         (diag (make-diagnostic 'error 'AXIOM-EQUIV-CEX sp "mismatch")))
    (diagnostic-set-phase! diag 'axiom-bv-solver)
    (diagnostic-set-counterexample! diag '(inputs ((x 0))))
    (diagnostic-set-fix-hint! diag '(patch reject-unsafe-opt))
    (let ((sx (format-diagnostic-sexpr diag)))
      (assert-true "sexpr contains (phase axiom-bv-solver)"
                   (string-contains? sx "(phase axiom-bv-solver)"))
      (assert-true "sexpr contains (counterexample (inputs ((x 0))))"
                   (string-contains? sx "(counterexample (inputs ((x 0))))"))
      (assert-true "sexpr contains (fix-hint (patch reject-unsafe-opt))"
                   (string-contains? sx "(fix-hint (patch reject-unsafe-opt))"))))

  ;; Group 2: BV counterexample helper separates counterexample & sets exit=2
  (display "--- Group 2: BV Counterexample & Exit Code 2 ---\n")
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (proof-format-bv-counterexample-diagnostic! 'add_zero '(orig opt) '((%arg0 . 1)))
  (assert-equal "BV cex sets exit code 2" 2 (proof-last-failure-exit-code))
  (let* ((ds (diagnostic-collected-list))
         (sx (if (pair? ds) (format-diagnostic-sexpr (car ds)) "")))
    (assert-true "BV cex emits phase axiom-bv-solver"
                 (string-contains? sx "(phase axiom-bv-solver)"))
    (assert-true "BV cex emits counterexample field"
                 (string-contains? sx "(counterexample (inputs ")))

  ;; Group 3: Kernel rejection exit codes (security=3, budget=4, path-mismatch=2)
  (display "--- Group 3: Kernel Rejection Exit Codes (2/3/4) ---\n")
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (%proof-emit-kernel-rejection! '(rejected security-violation (AXIOM-CT-001 secret-branch)) '() '() 'fn_sec)
  (assert-equal "security-violation sets exit code 3" 3 (proof-last-failure-exit-code))

  (reset-diagnostic-state!)
  (reset-proof-state!)
  (%proof-emit-kernel-rejection! '(rejected budget-exceeded) '() '() 'fn_bud)
  (assert-equal "budget-exceeded sets exit code 4" 4 (proof-last-failure-exit-code))

  (reset-diagnostic-state!)
  (reset-proof-state!)
  (%proof-emit-kernel-rejection! '(rejected path-mismatch (1 2)) '() '() 'fn_path)
  (assert-equal "path-mismatch sets exit code 2" 2 (proof-last-failure-exit-code))

  ;; Group 4: proof-superopt-verify-file (valid vs invalid bundle)
  (display "--- Group 4: proof-superopt-verify-file ---\n")
  (let ((valid-p (test-build-path "build" "test_1137_valid_bundle.sexpr"))
        (bad-p (test-build-path "build" "test_1137_bad_bundle.sexpr")))
    (call-with-output-file valid-p
      (lambda (p)
        (write '(equiv-bundle
                 (:fn add0_test)
                 (:orig ((%add %ret %arg0 0)))
                 (:opt ((%mov %ret %arg0)))
                 (:obs-regs (%ret)))
               p)
        (newline p)))
    (call-with-output-file bad-p
      (lambda (p)
        (write '(equiv-bundle
                 (:fn bad_test)
                 (:orig ((%add %ret %arg0 1)))
                 (:opt ((%add %ret %arg0 2)))
                 (:obs-regs (%ret)))
               p)
        (newline p)))
    (reset-diagnostic-state!)
    (reset-proof-state!)
    (assert-true "valid bundle passes proof-superopt-verify-file"
                 (proof-superopt-verify-file valid-p #f #f))
    (assert-equal "valid bundle exit code 0" 0 (proof-last-failure-exit-code))

    (reset-diagnostic-state!)
    (reset-proof-state!)
    (assert-false "invalid bundle rejected by proof-superopt-verify-file"
                  (proof-superopt-verify-file bad-p #f #f))
    (assert-equal "invalid bundle exit code 2" 2 (proof-last-failure-exit-code))
    (delete-file valid-p)
    (delete-file bad-p))

  ;; Group 5: Unified cut-point, proof-report-error! defaults & CWE-20 CLI parsers (#1348)
  (display "--- Group 5: Cut-point, proof-report-error! Defaults & CWE-20 Parsers (#1348) ---\n")
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (let* ((sp (make-source-span "loop.lir" 10 2 10 18 #f 0))
         (diag (make-diagnostic 'error 'PROOF-CUTPOINT-FAIL sp "cut-point mismatch")))
    (diagnostic-set-phase! diag 'axiom-kernel)
    (diagnostic-set-ast-path! diag '(loop-cert base-case))
    (diagnostic-set-cut-point! diag 'L_loop_head)
    (diagnostic-set-counterexample! diag '((%r0 . 1)))
    (diagnostic-set-fix-hint! diag '(patch fix-loop-entry-invariant))
    (let ((sx (format-diagnostic-sexpr diag)))
      (assert-true "sexpr contains (cut-point L_loop_head)"
                   (string-contains? sx "(cut-point L_loop_head)"))
      (assert-true "sexpr contains (ast-path (loop-cert base-case))"
                   (string-contains? sx "(ast-path (loop-cert base-case))"))
      (assert-equal "diagnostic-cut-point roundtrip" 'L_loop_head (diagnostic-cut-point diag))))

  (reset-diagnostic-state!)
  (reset-proof-state!)
  (proof-report-error! 'PROOF-TOTALITY-FAIL '(define/total (loop x) (loop x)) "not total" "Add decreasing measure.")
  (let* ((ds (diagnostic-collected-list))
         (sx (if (pair? ds) (format-diagnostic-sexpr (car ds)) "")))
    (assert-true "proof-report-error! populates phase"
                 (string-contains? sx "(phase axiom-verifier)"))
    (assert-true "proof-report-error! populates ast-path"
                 (string-contains? sx "(ast-path (form define/total))"))
    (assert-true "proof-report-error! populates fix-hint"
                 (string-contains? sx "(fix-hint (patch inspect-axiom-obligation PROOF-TOTALITY-FAIL))")))

  ;; parse-axiom-level-str (CWE-20 strict)
  (assert-equal "parse-axiom-level-str 0" 0 (parse-axiom-level-str "0"))
  (assert-equal "parse-axiom-level-str 1" 1 (parse-axiom-level-str "1"))
  (assert-equal "parse-axiom-level-str 2" 2 (parse-axiom-level-str "2"))
  (assert-equal "parse-axiom-level-str 3" 3 (parse-axiom-level-str "3"))
  (assert-false "parse-axiom-level-str rejects -1" (parse-axiom-level-str "-1"))
  (assert-false "parse-axiom-level-str rejects 4" (parse-axiom-level-str "4"))
  (assert-false "parse-axiom-level-str rejects abc" (parse-axiom-level-str "abc"))
  (assert-false "parse-axiom-level-str rejects empty" (parse-axiom-level-str ""))

  ;; parse-diagnostic-format-str (CWE-20 strict)
  (assert-equal "parse-diagnostic-format-str human" 'human (parse-diagnostic-format-str "human"))
  (assert-equal "parse-diagnostic-format-str sexpr" 'sexpr (parse-diagnostic-format-str "sexpr"))
  (assert-equal "parse-diagnostic-format-str sexpr-pretty" 'sexpr-pretty (parse-diagnostic-format-str "sexpr-pretty"))
  (assert-equal "parse-diagnostic-format-str sarif" 'sarif (parse-diagnostic-format-str "sarif"))
  (assert-false "parse-diagnostic-format-str rejects xml" (parse-diagnostic-format-str "xml"))
  (assert-false "parse-diagnostic-format-str rejects empty" (parse-diagnostic-format-str ""))

  ;; set-axiom-level! state transitions & trust boundary summary
  (let ((orig-lvl (axiom-level))
        (orig-vir (verify-ir-profile))
        (orig-sast (self-sast-enabled?)))
    (assert-equal "set-axiom-level! 1" 1 (set-axiom-level! 1))
    (assert-equal "axiom-level is 1" 1 (axiom-level))
    (assert-true "level 1 enables proof verification" (proof-verification-enabled?))
    (assert-equal "set-axiom-level! 2" 2 (set-axiom-level! 2))
    (assert-true "level 2 enables self-sast" (self-sast-enabled?))
    (assert-equal "set-axiom-level! 3" 3 (set-axiom-level! 3))
    (assert-equal "level 3 sets verify-ir full" 'full (verify-ir-profile))
    (assert-false "set-axiom-level! rejects 4" (set-axiom-level! 4))
    (assert-equal "axiom-level unchanged after reject" 3 (axiom-level))
    (assert-true "axiom-trust-boundary-summary mentions TCB"
                 (string-contains? (axiom-trust-boundary-summary) "lrat_checker.scm"))
    (assert-true "axiom-trust-boundary-summary mentions Non-guarantees"
                 (string-contains? (axiom-trust-boundary-summary) "Non-guarantees:"))
    (set-axiom-level! orig-lvl)
    (set-verify-ir-profile! orig-vir)
    (if (not orig-sast) (disable-self-sast!)))

  (set-car! *compiler-abort-on-error* orig-abort)
  (set-diagnostic-format-mode! orig-fmt)
  (set-diagnostic-suppress-output! orig-suppress))

(display "\n[PASS] All Axiom × AI Repair Protocol tests passed.\n")
