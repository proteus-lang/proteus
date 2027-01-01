;;; =======================================================================
;;; Axiom Per-Pass Hybrid Translation Validation Test Suite (#1359)
;;; Covers:
;;;   1. CWE-20 strict CLI allowlist parsing (--tv-pass, --tv-budget-ms)
;;;   2. Positive L_lir_core passes (128, 132c, 133) -> proved via Stage 1+2
;;;   3. Fault injection (constant, boundary, sign) -> AXIOM-TV-FAIL + CEX
;;;   4. Non-core vm-only-unsupported-op classification, --tv-strict timeout,
;;;      and lean built-in Stage 1 fallback (proteus-boot mode)
;;; =======================================================================

(test-begin "Axiom Per-Pass Hybrid Translation Validation (#1359)")

(init-default-pass-registry!)
(disable-hybrid-tv!)
(reset-hybrid-tv-stats!)

;;; -----------------------------------------------------------------------
;;; Group 1: CWE-20 CLI Argument Validation
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: CWE-20 CLI Argument Validation ---\n")

(assert-true "1.1a parse 128,132c,133 valid"
             (let ((ps (parse-tv-pass-list-str "128,132c,133")))
               (and (list? ps)
                    (memq 'pass-128-lir-branch-fusion ps)
                    (memq 'pass-132a-mir-sccp ps)
                    (memq 'pass-133-lir-peephole ps)
                    #t)))
(assert-equal "1.1b parse all valid" '(all) (parse-tv-pass-list-str "all"))
(assert-equal "1.1c parse individual pass-133-lir-peephole valid"
              '(pass-133-lir-peephole)
              (parse-tv-pass-list-str "pass-133-lir-peephole"))
(assert-false "1.2a empty string rejected" (parse-tv-pass-list-str ""))
(assert-false "1.2b trailing comma rejected" (parse-tv-pass-list-str "128,"))
(assert-false "1.2c unknown token rejected" (parse-tv-pass-list-str "bogus"))
(assert-false "1.2d mixed valid+invalid rejected" (parse-tv-pass-list-str "128,999"))
(assert-equal "1.3a budget 500 valid" 500 (parse-tv-budget-ms-str "500"))
(assert-equal "1.3b budget 1 valid" 1 (parse-tv-budget-ms-str "1"))
(assert-equal "1.3c budget 60000 valid" 60000 (parse-tv-budget-ms-str "60000"))
(assert-false "1.4a budget 0 rejected" (parse-tv-budget-ms-str "0"))
(assert-false "1.4b budget -5 rejected" (parse-tv-budget-ms-str "-5"))
(assert-false "1.4c budget 60001 rejected" (parse-tv-budget-ms-str "60001"))
(assert-false "1.4d budget abc rejected" (parse-tv-budget-ms-str "abc"))

;;; -----------------------------------------------------------------------
;;; Group 2: Positive L_lir_core Passes (Stage 1 -> Stage 2 Proved)
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Positive L_lir_core Passes (128, 132c, 133) ---\n")

(let* ((orig-abort (car *compiler-abort-on-error*))
       (orig-suppress (car *compiler-suppress-diagnostics*))
       (src-add-zero
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%lir-function .add0 (%arg0)
             (frame-size 0)
             (body
              (%mov %ret %arg0)
              (%add %ret 0)
              (%return %ret)))
           (%lir-function .mul2 (%arg0)
             (frame-size 0)
             (body
              (%mov %ret %arg0)
              (%imul %ret 2)
              (%return %ret))))
          (%lir-main
           (frame-size 0)
           (body (%return 0)))))
       (opt-peep
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%lir-function .add0 (%arg0)
             (frame-size 0)
             (body
              (%mov %ret %arg0)
              (%return %ret)))
           (%lir-function .mul2 (%arg0)
             (frame-size 0)
             (body
              (%mov %ret %arg0)
              (%shl %ret 1)
              (%return %ret))))
          (%lir-main
           (frame-size 0)
           (body (%return 0)))))
       (pass-ok-133
        (make-pass-descriptor
         'pass-133-lir-peephole
         "Peephole Test Pass"
         'lir 2 (lambda (p) opt-peep) #f 'L_lir_core 'L_lir_core '() #f))
       (pass-ok-128
        (make-pass-descriptor
         'pass-128-lir-branch-fusion
         "Branch Fusion Test Pass"
         'lir 2 (lambda (p) opt-peep) #f 'L_lir_core 'L_lir_core '() #f))
       (pass-ok-132c
        (make-pass-descriptor
         'pass-132a-mir-sccp
         "SCCP Test Pass"
         'middle 2 (lambda (p) opt-peep) #f 'L_mir_ssa 'L_mir_ssa '() #f)))
  (set-car! *compiler-abort-on-error* #f)
  (set-car! *compiler-suppress-diagnostics* #t)
  (set-hybrid-tv-abort-on-fail! #f)
  (reset-hybrid-tv-stats!)
  (enable-hybrid-tv-passes! (parse-tv-pass-list-str "128,132c,133") "128,132c,133")

  (run-single-pass pass-ok-128 src-add-zero #f #f)
  (run-single-pass pass-ok-132c src-add-zero #f #f)
  (run-single-pass pass-ok-133 src-add-zero #f #f)

  (let ((st (hybrid-tv-stats-summary)))
    (assert-equal "2.1 6 changed core functions proved across 128/132c/133"
                  6 (cdr (assq 'proved st)))
    (assert-equal "2.2 zero counterexample failures on valid passes"
                  0 (cdr (assq 'counterexample-failed st)))
    (assert-equal "2.3 checked-passes == 3"
                  3 (cdr (assq 'checked-passes st))))

  ;;; ---------------------------------------------------------------------
  ;;; Group 3: Fault Injection Miscompilations (Constant, Boundary, Sign)
  ;;; ---------------------------------------------------------------------
  (display "\n--- Group 3: Fault Injection Catching Miscompilations ---\n")

  (let ((src-const
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .inc (%arg0)
              (frame-size 0)
              (body (%mov %ret %arg0) (%add %ret 1) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (bad-const
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .inc (%arg0)
              (frame-size 0)
              (body (%mov %ret %arg0) (%add %ret 2) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (src-bound
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .lt10 (%arg0)
              (frame-size 0)
              (body
               (%cmp %arg0 10)
               (%jump-cond %jb .L_yes)
               (%mov %ret 0)
               (%return %ret)
               (%label .L_yes)
               (%mov %ret 1)
               (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (bad-bound
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .lt10 (%arg0)
              (frame-size 0)
              (body
               (%cmp %arg0 10)
               (%jump-cond %jbe .L_yes)
               (%mov %ret 0)
               (%return %ret)
               (%label .L_yes)
               (%mov %ret 1)
               (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (src-sign
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .half_s (%arg0)
              (frame-size 0)
              (body (%mov %ret %arg0) (%sar %ret 1) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (bad-sign
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .half_s (%arg0)
              (frame-size 0)
              (body (%mov %ret %arg0) (%shr %ret 1) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0))))))
    (reset-hybrid-tv-stats!)
    (let ((r-const (hybrid-tv-verify-pass-step! 'pass-133-lir-peephole src-const bad-const)))
      (assert-true "3.1a wrong constant caught"
                   (and (pair? r-const) (pair? (car r-const))
                        (eq? (caar r-const) 'axiom-tv-failure)))
      (assert-equal "3.1b counterexample-failed == 1"
                    1 (cdr (assq 'counterexample-failed (hybrid-tv-stats-summary)))))

    (reset-hybrid-tv-stats!)
    (let ((r-bound (hybrid-tv-verify-pass-step! 'pass-128-lir-branch-fusion src-bound bad-bound)))
      (assert-true "3.2a off-by-one boundary bug caught (stage 2 or stage 1)"
                   (and (pair? r-bound) (pair? (car r-bound))
                        (eq? (caar r-bound) 'axiom-tv-failure)))
      (assert-equal "3.2b counterexample-failed == 1"
                    1 (cdr (assq 'counterexample-failed (hybrid-tv-stats-summary)))))

    (reset-hybrid-tv-stats!)
    (let ((r-sign (hybrid-tv-verify-pass-step! 'pass-133-lir-peephole src-sign bad-sign)))
      (assert-true "3.3a sar vs shr sign bug caught"
                   (and (pair? r-sign) (pair? (car r-sign))
                        (eq? (caar r-sign) 'axiom-tv-failure)))
      (assert-equal "3.3b counterexample-failed == 1"
                    1 (cdr (assq 'counterexample-failed (hybrid-tv-stats-summary))))))

  ;;; ---------------------------------------------------------------------
  ;;; Group 4: Non-Core Classification, Strict Budget & Built-in Fallback
  ;;; ---------------------------------------------------------------------
  (display "\n--- Group 4: Non-Core Classification & Built-in Fallback ---\n")

  (let ((src-ext
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .ext_fn (%arg0)
              (frame-size 0)
              (body (%c-call ext_helper %arg0) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0)))))
        (opt-ext
         '(%lir-program
           (strings ()) (stackmaps ())
           (%lir-functions
            (%lir-function .ext_fn (%arg0)
              (frame-size 0)
              (body (%c-call ext_helper %arg0) (%add %ret 0) (%return %ret))))
           (%lir-main (frame-size 0) (body (%return 0))))))
    (reset-hybrid-tv-stats!)
    (let ((r-ext (hybrid-tv-verify-pass-step! 'pass-133-lir-peephole src-ext opt-ext)))
      (assert-equal "4.1a external call classified as vm-only-unsupported-op"
                    'vm-only-unsupported-op (caar r-ext))
      (assert-equal "4.1b zero false-positive failures"
                    0 (cdr (assq 'counterexample-failed (hybrid-tv-stats-summary))))))

  ;; Verify built-in lean concrete Stage 1 fallback works when VM hook is absent (proteus-boot)
  (let ((saved-hook (car *axiom-hybrid-tv-prefilter-hook*)))
    (axiom-register-hybrid-tv-prefilter-hook! #f)
    (reset-hybrid-tv-stats!)
    (let ((r-ok (hybrid-tv-verify-pass-step! 'pass-133-lir-peephole src-add-zero opt-peep)))
      (assert-equal "4.2a lean fallback proves valid functions"
                    2 (cdr (assq 'proved (hybrid-tv-stats-summary))))
      (assert-equal "4.2b lean fallback zero failures on valid pass"
                    0 (cdr (assq 'counterexample-failed (hybrid-tv-stats-summary)))))
    (let ((src-bad
           '(%lir-program
             (strings ()) (stackmaps ())
             (%lir-functions
              (%lir-function .s (%arg0)
                (frame-size 0)
                (body (%mov %ret %arg0) (%sar %ret 1) (%return %ret))))
             (%lir-main (frame-size 0) (body (%return 0)))))
          (opt-bad
           '(%lir-program
             (strings ()) (stackmaps ())
             (%lir-functions
              (%lir-function .s (%arg0)
                (frame-size 0)
                (body (%mov %ret %arg0) (%shr %ret 1) (%return %ret))))
             (%lir-main (frame-size 0) (body (%return 0))))))
      (reset-hybrid-tv-stats!)
      (let ((r-bad (hybrid-tv-verify-pass-step! 'pass-133-lir-peephole src-bad opt-bad)))
        (assert-true "4.3 lean fallback catches sar vs shr sign bug"
                     (and (pair? r-bad) (pair? (car r-bad))
                          (eq? (caar r-bad) 'axiom-tv-failure)))))
    (axiom-register-hybrid-tv-prefilter-hook! saved-hook))

  ;; Verify strict timeout/unknown handling
  (reset-hybrid-tv-stats!)
  (set-hybrid-tv-strict! #t)
  (let ((rec (%htv-handle-unknown! 'pass-133-lir-peephole '.slow 'stage2-budget-exceeded)))
    (assert-equal "4.4a strict mode turns unknown into axiom-tv-budget failure"
                  'axiom-tv-budget (car rec))
    (assert-equal "4.4b timeout-unknown stat incremented"
                  1 (cdr (assq 'timeout-unknown (hybrid-tv-stats-summary)))))

  (disable-hybrid-tv!)
  (set-hybrid-tv-abort-on-fail! #t)
  (set-car! *compiler-abort-on-error* orig-abort)
  (set-car! *compiler-suppress-diagnostics* orig-suppress))

(test-end)
(assert-report)
