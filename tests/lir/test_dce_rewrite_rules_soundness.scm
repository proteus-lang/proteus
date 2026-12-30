;;; =======================================================================
;;; Test Suite: Declarative DCE/DSE Rewrite Rules & Soundness Verification
;;; Issue #1404 / DSN-33-15 §6 (Phase D3)
;;; =======================================================================

(display "=============================================================\n")
(display " Starting DCE/DSE Rewrite Rules Soundness Suite (#1404)\n")
(display "=============================================================\n")

(define *drs-total* (cons 0 '()))
(define *drs-passed* (cons 0 '()))

(define (drs-assert name cond)
  (set-car! *drs-total* (+ (car *drs-total*) 1))
  (if cond
      (begin
        (set-car! *drs-passed* (+ (car *drs-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_dce_rewrite_rules_soundness assertion failed" name))))

;;; Group 1: Declarative Rule Registry & 1:1 Verifier Bijection
(display "\n--- Group 1: Rule Registry & Fail-Closed Bijection ---\n")
(let* ((dce-rules (all-lir-dce-rewrite-rules))
       (dse-rules (all-lir-window-dse-rules))
       (all-rules (append dce-rules dse-rules))
       (cov (verify-dce-rule-registry-coverage))
       (miss (verify-dce-rule-registry-coverage-for
              (cons '(rule-synthetic-unverified a0 none) all-rules)))
       (stale (verify-dce-rule-registry-coverage-for (cdr all-rules))))
  (drs-assert "1.1 all-lir-dce-rewrite-rules has 16 rules" (= (length dce-rules) 16))
  (drs-assert "1.2 all-lir-window-dse-rules has 4 rules" (= (length dse-rules) 4))
  (drs-assert "1.3 verify-dce-rule-registry-coverage returns (ok 20)" (equal? cov '(ok 20)))
  (drs-assert "1.4 unverified synthetic rule fails closed (missing-verifier)"
              (and (eq? (car miss) 'fail)
                   (eq? (cadr miss) 'missing-verifier)
                   (equal? (caddr miss) '(rule-synthetic-unverified))))
  (drs-assert "1.5 dropped rule fails closed (stale-verifier)"
              (and (eq? (car stale) 'fail)
                   (eq? (cadr stale) 'stale-verifier)
                   (pair? (caddr stale)))))

;;; Group 2: Exhaustive W=4/W=8 & 64-Bit Axiom BV+LRAT Verification
(display "\n--- Group 2: Exhaustive W-Bit & Axiom BV64+LRAT Closure ---\n")
(let ((rules (get-registered-peephole-verif-rules))
      (ax-res (verify-all-registered-peephole-rules-axiom)))
  (if (not (eq? (car ax-res) 'ok))
      (begin
        (display "  [DETAIL] ax-res: ")
        (write ax-res)
        (newline)))
  (drs-assert "2.1 >= 24 rules registered (incl. Phase D3 A0/A1c)"
              (>= (length rules) 24))
  (drs-assert "2.2 verify-all-registered-peephole-rules-axiom returns ok"
              (eq? (car ax-res) 'ok))
  (drs-assert "2.3 bv64-ok matches total registered rule count"
              (let ((stats (cadr ax-res)))
                (= (cdr (assq 'bv64-ok stats)) (length rules)))))

;;; Group 3: Unsound Demotion Counterexample Detection (Negative Cases)
(display "\n--- Group 3: Unsound Demotion Counterexample Detection ---\n")
(let* ((bad-sub-swap '(bug-sub-dv-eq-s2-swap lir 2 ()
                       ((sub r0 r1 r0))
                       ((sub r0 r0 r1))))
       (bad-sub-clobber '(bug-sub-dv-eq-s2-clobber lir 2 ()
                          ((sub r0 r1 r0))
                          ((mov r0 r1) (sub r0 r0 r0))))
       (w-swap (verify-peephole-rule-w bad-sub-swap 4 #t))
       (bv-swap (verify-peephole-rule-bv64 bad-sub-swap))
       (w-clob (verify-peephole-rule-w bad-sub-clobber 4 #t))
       (bv-clob (verify-peephole-rule-bv64 bad-sub-clobber)))
  (drs-assert "3.1 non-commutative sub swap rejected at W=4"
              (eq? (car w-swap) 'counterexample))
  (drs-assert "3.2 non-commutative sub swap rejected by Axiom BV64"
              (eq? (car bv-swap) 'counterexample))
  (drs-assert "3.3 sub dv==s2 clobber rejected at W=4"
              (eq? (car w-clob) 'counterexample))
  (drs-assert "3.4 sub dv==s2 clobber rejected by Axiom BV64"
              (eq? (car bv-clob) 'counterexample)))

;;; Group 4: Live Pass 135 CFG/A0/A1c & Pass 133a DSE Soundness Checks
(display "\n--- Group 4: Live CFG / A0 / A1c / DSE Soundness Checks ---\n")
(let ((res (verify-dce-cfg-and-dse-rules)))
  (if (not (eq? (car res) 'ok))
      (begin
        (display "  [DETAIL] Failures: ")
        (write (cadr res))
        (newline)))
  (drs-assert "4.1 verify-dce-cfg-and-dse-rules returns ok"
              (eq? (car res) 'ok))
  (drs-assert "4.2 all >= 12 live soundness checks passed"
              (and (eq? (car res) 'ok)
                   (>= (cdr (assq 'checks-passed (cadr res))) 12)))
  (drs-assert "4.3 disabled rules list restored to empty"
              (lir-dce-rule-enabled? 'rule-a0-ovf-const-fold)))

(display "\n=============================================================\n")
(display " Passed: ")
(display (car *drs-passed*))
(display " / ")
(display (car *drs-total*))
(display "\n=============================================================\n")
