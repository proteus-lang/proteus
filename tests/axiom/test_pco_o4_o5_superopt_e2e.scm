;;; =======================================================================
;;; Proteus Test Suite: Axiom PCO O4 / O5 / Superopt E2E Integration (#1346)
;;; Covers:
;;;   1. Phase O4 SLP vectorization PCO non-overlapping consumption &
;;;      pco-alias counter + conservative unsealed / forged-seal fallback
;;;   2. Phase O5 declarative peephole exhaustive LRAT verification gate
;;;      (verify-all-registered-peephole-rules-axiom) + buggy-rule counterexample
;;;   3. Verified Superopt E2E pipeline (Prefilter -> TCB 4-stage + LRAT ->
;;;      seal valid patch / reject buggy & forged patches Fail-Closed)
;;; =======================================================================

(test-begin "Axiom PCO O4 (SLP) / O5 (Peephole LRAT) / Superopt E2E (#1346)")

;;; -----------------------------------------------------------------------
;;; Group 1: Phase O4 SLP Vectorization PCO Consumption & pco-alias Metric
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Phase O4 SLP PCO Consumption & Fail-Closed Guard ---\n")

(reset-proof-state!)
(axiom-reset-lir-contracts!)
(let* ((a1 '(lin-addr %rdi %idx 8 0))
       (a2 '(lin-addr %rsi %idx 8 0))
       (c-disj '(define-lir-contract slp_disj_fn
                  (:reg-types ((%rdi ptr) (%rsi ptr)))
                  (:borrow ((%rdi 64 rw) (%rsi 64 ro)))))
       (body-ok '((%load %rax %rsi 0) (%store %rdi 0 %rax) (%ret)))
       (registered (axiom-register-lir-contract! c-disj))
       (pairs (pco-fn-disjoint-base-pairs 'slp_disj_fn body-ok))
       (before-alias (cdr (assq 'pco-alias (proof-stats-summary)))))
  (assert-true  "1.1a valid non-overlapping contract registered" (and registered #t))
  (assert-true  "1.1b pco-fn-disjoint-base-pairs extracts (%rdi . %rsi)" (pair? pairs))
  (assert-false "1.1c unsealed/empty disjoint-pairs stays conservative (#f)"
                (%slp-addrs-proved-disjoint? a1 8 a2 8 '()))
  (assert-equal "1.1d conservative check does not increment pco-alias"
                before-alias (cdr (assq 'pco-alias (proof-stats-summary))))
  (assert-true  "1.2a verified PCO disjoint-pairs proves SLP non-overlap (#t)"
                (%slp-addrs-proved-disjoint? a1 8 a2 8 pairs))
  (assert-true  "1.2b verified PCO consumption increments pco-alias"
                (> (cdr (assq 'pco-alias (proof-stats-summary))) before-alias)))

;; Forged %proof-seal must be rejected Fail-Closed (CWE-807)
(let* ((forged-ir '((%proof-seal fake-cap (:restrict (non-overlapping? %rdi %rsi))
                                 (%store %rdi 0 %rax))))
       (chk (pco-validate-ir-seals forged-ir)))
  (assert-false "1.3a forged PCO seal rejected by pco-validate-ir-seals"
                (and (pair? chk) (eq? (car chk) #t)))
  (assert-equal "1.3b forged seal yields empty disjoint pairs"
                '() (pco-fn-disjoint-base-pairs 'unregistered_fn forged-ir)))

;;; -----------------------------------------------------------------------
;;; Group 2: Phase O5 Exhaustive Peephole LRAT Verification Gate
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Phase O5 Peephole Exhaustive LRAT Verification ---\n")

(let ((res (verify-all-registered-peephole-rules-axiom)))
  (assert-equal "2.1a all registered peephole rules pass W4/W8/BV64+LRAT" 'ok (car res))
  (let ((stats (cadr res)))
    (assert-true "2.1b registered rule count >= 15" (>= (cdr (assq 'count stats)) 15))
    (assert-equal "2.1c bv64 LRAT verified count matches total count"
                  (cdr (assq 'count stats))
                  (cdr (assq 'bv64-ok stats)))))

;; Intentional buggy rewrite rule MUST fail with counterexample (CWE-345)
(let* ((bad-rule '(bad_add_to_sub lir 2 () ((add r0 r0 r1)) ((sub r0 r0 r1))))
       (bres (verify-peephole-rule-bv64 bad-rule)))
  (assert-equal "2.2a intentionally buggy peephole rule rejected" 'counterexample (car bres)))

;;; -----------------------------------------------------------------------
;;; Group 3: Verified Superopt E2E Pipeline (Accept Valid / Reject Invalid)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Verified Superopt E2E Patch Pipeline ---\n")

(axiom-reset-verified-patches!)
(axiom-register-patch-prefilter! axiom-vm-prefilter)

(let* ((orig-body '((%mov %rax %rdi) (%add %rax %rdi) (%return)))
       (good-opt  '((%mov %rax %rdi) (%shl %rax 1) (%return)))
       (bad-opt   '((%mov %rax %rdi) (%add %rax 1) (%return)))
       (good-bundle `(verified-lir-patch
                       (fn hot_e2e_mul2)
                       (obs-spec sysv-amd64-obs)
                       (orig ,orig-body)
                       (opt ,good-opt)
                       (cert #f)
                       (frame-bytes 0)))
       (bad-bundle  `(verified-lir-patch
                       (fn hot_e2e_bad)
                       (obs-spec sysv-amd64-obs)
                       (orig ,orig-body)
                       (opt ,bad-opt)
                       (cert #f)
                       (frame-bytes 0)))
       (forged-bundle `(verified-lir-patch
                         (fn hot_e2e_forged)
                         (obs-spec sysv-amd64-obs)
                         (orig ,orig-body)
                         (opt ((%proof-seal fake-cap (:equiv-verified) (%mov %rax %rdi)) (%return)))
                         (cert #f)
                         (frame-bytes 0)))
       (r-good (axiom-verify-and-seal-patch-bundle good-bundle))
       (r-bad  (axiom-verify-and-seal-patch-bundle bad-bundle))
       (r-forg (axiom-verify-and-seal-patch-bundle forged-bundle)))
  (assert-equal "3.1a valid Superopt patch sealed and accepted" 'sealed (car r-good))
  (assert-true  "3.1b accepted patch carries valid *proof-seal-cap* seal"
                (proof-valid-seal? (caddr r-good)))
  (assert-equal "3.2 buggy Superopt patch rejected Fail-Closed" 'rejected (car r-bad))
  (assert-equal "3.3 forged-seal Superopt patch rejected Fail-Closed" 'rejected (car r-forg)))

(axiom-reset-verified-patches!)
(axiom-reset-lir-contracts!)
(reset-proof-state!)

(test-end)
