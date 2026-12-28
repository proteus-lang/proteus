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

  (set-car! *compiler-abort-on-error* orig-abort)
  (set-diagnostic-format-mode! orig-fmt)
  (set-diagnostic-suppress-output! orig-suppress))

(display "\n[PASS] All Axiom × AI Repair Protocol tests passed.\n")
