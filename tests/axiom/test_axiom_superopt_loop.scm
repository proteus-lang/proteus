;;; =======================================================================
;;; Axiom Autonomous Superoptimizer Loop & Oracle Repair Test Suite (#1361)
;;; Covers:
;;;   1. Counterexample-guided self-repair via optimize-with-oracle
;;;      (Round 0 overflow/xor bug -> AXIOM-EQUIV-CEX -> Round 1 valid fix
;;;       -> :equiv-verified seal -> safe Pass 133 replacement)
;;;   2. Built-in enumerative superoptimizer (zero external process)
;;;   3. Untrusted/malicious proposer defense (forged seal, malformed IR,
;;;      secret-dependent branch, max-rounds fail-closed exit)
;;;   4. Security negative tests (CWE-78, CWE-22, CWE-400)
;;; =======================================================================

(test-begin "Axiom Autonomous Superopt CLI & Oracle Repair Loop (#1361)")

(axiom-reset-verified-patches!)
(axiom-register-patch-prefilter! axiom-vm-prefilter)

;;; -----------------------------------------------------------------------
;;; Group 1: Counterexample-Guided Self-Repair Loop
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Counterexample-Guided Self-Repair Loop ---\n")

(let* ((orig '((%label L0) (%mov %rax %rdi) (%add %rax %rsi) (%return)))
       (bad-cand '((%label R0) (%mov %rax %rdi) (%xor %rax %rsi) (%return)))
       (good-cand '((%label R0) (%mov %rax %rdi) (%xor %rax %rsi) (%mov %r10 %rdi) (%and %r10 %rsi) (%shl %r10 1) (%add %rax %r10) (%return)))
       (good-cert '(equiv-proof
                     (target-fn "hot_add2")
                     (matching-points ((L0 R0) (relation (equal-machine-state? L R))))
                     (obs-spec sysv-amd64-obs)))
       (saw-cex-box (cons #f '()))
       (proposer (lambda (round last-diag)
                   (if (= round 0)
                       bad-cand
                       (begin
                         (if (and (pair? last-diag)
                                  (eq? (car last-diag) 'diagnostic)
                                  (equal? (assq 'code (cdr last-diag)) '(code AXIOM-EQUIV-CEX))
                                  (pair? (assq 'counterexample (cdr last-diag))))
                             (set-car! saw-cex-box #t))
                         (list 'candidate good-cand good-cert)))))
       (res (optimize-with-oracle
             (list (cons 'fn 'hot_add2)
                   (cons 'orig orig)
                   (cons 'obs-spec 'sysv-amd64-obs))
             proposer
             '((max-rounds . 4)))))
  (assert-equal "1.1a loop converges to proved" 'proved (car res))
  (assert-equal "1.1b repaired on round 2" 2 (list-ref res 3))
  (assert-true  "1.1c genuine *proof-seal-cap* with :equiv-verified minted"
                (and (proof-valid-seal? (list-ref res 4))
                     (proof-seal-has-attr? (list-ref res 4) ':equiv-verified)))
  (assert-true  "1.1d proposer received concrete AXIOM-EQUIV-CEX feedback"
                (car saw-cex-box))
  (let* ((prog (list '%lir-program '(strings ()) '(stackmaps ())
                     (list '%lir-functions
                           (list '%lir-function 'hot_add2 '(params (%rdi %rsi)) '(frame-size 0)
                                 (cons 'body orig)))
                     '(%lir-main (frame-size 0) (body (%mov %rax 0) (%return)))))
         (patched (axiom-apply-verified-patches prog)))
    (assert-true "1.1e sealed patch applied safely to %lir-program"
                 (and (pair? patched) (not (equal? patched prog))))))

;;; -----------------------------------------------------------------------
;;; Group 2: Built-in Lightweight Enumerative Superoptimizer
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Built-in Enumerative Superoptimizer ---\n")

(axiom-reset-verified-patches!)
(let* ((orig '((%mov %rax %rdi) (%imul %rax 2) (%return)))
       (proposer (superopt-make-builtin-proposer orig))
       (res (axiom-optimize-with-oracle
             (list (cons 'fn 'hot_mul2)
                   (cons 'orig orig)
                   (cons 'obs-spec 'sysv-amd64-obs))
             proposer
             '((max-rounds . 8)))))
  (assert-equal "2.1a builtin superopt proved" 'proved (car res))
  (assert-equal "2.1b rewrites imul 2 -> shl 1"
                '((%mov %rax %rdi) (%shl %rax 1) (%return))
                (list-ref res 2))
  (assert-true  "2.1c genuine :equiv-verified seal attached"
                (proof-seal-has-attr? (list-ref res 4) ':equiv-verified)))

;;; -----------------------------------------------------------------------
;;; Group 3: Untrusted / Malicious Proposer Fail-Closed Defense
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Untrusted Proposer Defense (CWE-807 / CWE-345 / CWE-400) ---\n")

(axiom-reset-verified-patches!)
(let* ((orig '((%mov %rax %rdi) (%add %rax 0) (%return)))
       (forged-prop (lambda (r d)
                      (list (list '%proof-seal (vector '%proof-seal-cap) '(:equiv-verified) '(%mov %rax %rdi))
                            '(%return))))
       (res-forged (optimize-with-oracle orig forged-prop '((fn . f_forged) (obs-spec . sysv-amd64-obs) (max-rounds . 2))))
       (bad-syntax-prop (lambda (r d) "not-an-inst-list"))
       (res-mal (optimize-with-oracle orig bad-syntax-prop '((fn . f_mal) (obs-spec . sysv-amd64-obs) (max-rounds . 2))))
       (secret-orig '((%mov %rax %rdi) (%return)))
       (secret-prop (lambda (r d)
                      '((%cmp %rdi 0) (%jump-cond je .L0) (%mov %rax 1) (%return) (%label .L0) (%mov %rax 0) (%return))))
       (res-sec (optimize-with-oracle secret-orig secret-prop
                                      '((fn . f_sec) (obs-spec . sysv-amd64-obs) (unary-facts . ((:secret %rdi))) (max-rounds . 2)))))
  (assert-equal "3.1a forged seal fails closed at max-rounds-exceeded" 'failed (car res-forged))
  (assert-equal "3.1b forged seal diagnostic code is PROOF-CWE-807"
                '(code PROOF-CWE-807) (assq 'code (cdr (list-ref res-forged 3))))
  (assert-equal "3.2a malformed candidate fails closed" 'failed (car res-mal))
  (assert-equal "3.2b malformed candidate diagnostic is AXIOM-PATCH-FAIL"
                '(code AXIOM-PATCH-FAIL) (assq 'code (cdr (list-ref res-mal 3))))
  (assert-equal "3.3 secret-leaking candidate fails closed" 'failed (car res-sec)))

;;; -----------------------------------------------------------------------
;;; Group 4: Security Negative Tests (CWE-78 / CWE-22 / CWE-400)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Security Tests (CWE-78 / CWE-22 / CWE-400) ---\n")

(assert-false "4.1a CWE-78 rejects semicolon injection" (superopt-safe-proposer-cmd? "/bin/sh;id"))
(assert-false "4.1b CWE-78 rejects pipe injection" (superopt-safe-proposer-cmd? "cmd|sh"))
(assert-false "4.1c CWE-78 rejects command substitution" (superopt-safe-proposer-cmd? "$(id)"))
(assert-false "4.1d CWE-78 rejects traversal cmd" (superopt-safe-proposer-cmd? "../evil.sh"))
(assert-false "4.1e CWE-78 rejects empty cmd" (superopt-safe-proposer-cmd? ""))
(assert-false "4.1f CWE-78 rejects nonexistent cmd" (superopt-safe-proposer-cmd? "build/no_such_proposer_1361"))

(assert-equal "4.2a max-rounds 1 valid" 1 (parse-superopt-max-rounds-str "1"))
(assert-equal "4.2b max-rounds 8 valid" 8 (parse-superopt-max-rounds-str "8"))
(assert-equal "4.2c max-rounds 64 valid" 64 (parse-superopt-max-rounds-str "64"))
(assert-false "4.2d max-rounds 0 rejected" (parse-superopt-max-rounds-str "0"))
(assert-false "4.2e max-rounds -1 rejected" (parse-superopt-max-rounds-str "-1"))
(assert-false "4.2f max-rounds 65 rejected" (parse-superopt-max-rounds-str "65"))
(assert-false "4.2g max-rounds abc rejected" (parse-superopt-max-rounds-str "abc"))

(let ((orig-suppress (car *compiler-suppress-diagnostics*))
      (orig-abort (car *compiler-abort-on-error*))
      (sample-bundle '(verified-lir-patch (fn ok) (obs-spec sysv-amd64-obs) (orig ((%return))) (opt ((%return))) (cert #f))))
  (set-car! *compiler-suppress-diagnostics* #t)
  (set-car! *compiler-abort-on-error* #f)
  (assert-false "4.3a CWE-22 rejects traversal --out-patch"
                (superopt-write-verified-patch! "../escape_1361.scm" sample-bundle))
  (assert-false "4.3b CWE-22 rejects shell metachar --out-patch"
                (superopt-write-verified-patch! "build/p;id.scm" sample-bundle))
  (set-car! *compiler-suppress-diagnostics* orig-suppress)
  (set-car! *compiler-abort-on-error* orig-abort))

(test-end)
(assert-report)
