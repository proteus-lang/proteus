;;; =======================================================================
;;; Axiom Phase N1 Typed LIR Contracts & Meets Verifier Test Suite (#1044)
;;; Conforms to DSN-33-46 §3.1, §3.6, §5.1
;;; Covers:
;;;   1. Valid define-lir-contract (ro/rw borrow, reg-types, decreases k) -> Meets PASS
;;;   2. AXIOM-MEETS-001 (CWE-125/787): ro write, borrow OOB, mutable borrow alias
;;;   3. AXIOM-MEETS-002 (CWE-835): non-decreasing loop rank / missing decreases
;;;   4. AXIOM-MEETS-003 (CWE-807): forged :meets-verified / %proof-seal rejection
;;;   5. Proven bounds-check elimination (BCE) + :bounds-checked seal
;;;   6. Integration with kernel.scm Meets hook, lir_verifier, & 120_alias_escape
;;; =======================================================================

(test-begin "Axiom Phase N1 Typed LIR Capability Contracts & Meets (#1044)")

;;; -----------------------------------------------------------------------
;;; Group 1: Valid Typed LIR Contracts, Borrow Capabilities & Decreases Rank
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Valid Typed LIR Contracts & Meets Verification ---\n")

(let* ((contract-copy
        '(define-lir-contract safe_buf_copy
           (:reg-types ((%rdi ptr) (%rsi ptr) (%rcx u64)))
           (:borrow ((%rdi 64 rw) (%rsi 32 ro)))
           (:decreases %rcx)))
       (valid-loop
        '((%label L_loop)
          (%cmp %rcx 0)
          (%jump-cond je L_done)
          (%load %rax %rsi 8)
          (%store %rdi 16 %rax)
          (%sub %rcx 1)
          (%jump L_loop)
          (%label L_done)
          (%ret)))
       (res (axiom-check-lir-meets 'safe_buf_copy valid-loop contract-copy '())))
  (assert-true  "1.1a valid contract schema passes axiom-valid-lir-contract?"
                (axiom-valid-lir-contract? contract-copy))
  (assert-true  "1.1b valid rw/ro borrow + decreases loop passes Meets" (car res))
  (assert-true  "1.1c genuine *proof-seal-cap* with :meets-verified emitted"
                (and (proof-valid-seal? (list-ref (cadr res) 2))
                     (proof-seal-has-attr? (list-ref (cadr res) 2) ':meets-verified))))

;;; -----------------------------------------------------------------------
;;; Group 2: Security Rejections (AXIOM-MEETS-001 / 002 / 003)
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Borrow, Decreases Rank & Forged Seal Rejections ---\n")

(let ((c-base '(define-lir-contract buf_chk
                 (:reg-types ((%rdi ptr) (%rsi ptr) (%rcx u64)))
                 (:borrow ((%rdi 64 rw) (%rsi 32 ro)))
                 (:decreases %rcx))))
  ;; 2.1 Write to read-only borrow (%rsi is ro)
  (let ((r-ro (axiom-check-lir-meets
               'buf_chk
               '((%store %rsi 0 %rax) (%ret))
               c-base '())))
    (assert-false "2.1a write to ro borrow rejected" (car r-ro))
    (assert-equal "2.1b code is AXIOM-MEETS-001" 'AXIOM-MEETS-001 (car (cadr r-ro)))
    (assert-equal "2.1c reason is write-to-ro-borrow" 'write-to-ro-borrow (cadr (cadr r-ro))))

  ;; 2.2 Borrow out-of-bounds positive (32 + 8 > 32) and negative (-8 < 0)
  (let ((r-oob-hi (axiom-check-lir-meets 'buf_chk '((%load %rax %rsi 32) (%ret)) c-base '()))
        (r-oob-lo (axiom-check-lir-meets 'buf_chk '((%store %rdi -8 %rax) (%ret)) c-base '())))
    (assert-false "2.2a borrow upper OOB (32+8 > 32) rejected" (car r-oob-hi))
    (assert-equal "2.2b reason is borrow-oob-access" 'borrow-oob-access (cadr (cadr r-oob-hi)))
    (assert-false "2.2c borrow negative offset (-8 < 0) rejected" (car r-oob-lo)))

  ;; 2.3 Mutable borrow aliasing ((%rdi 64 rw) (%rdi 32 ro))
  (let* ((c-alias '(define-lir-contract bad_alias
                     (:reg-types ((%rdi ptr)))
                     (:borrow ((%rdi 64 rw) (%rdi 32 ro)))))
         (r-al (axiom-check-lir-meets 'bad_alias '((%mov %rax 0) (%ret)) c-alias '())))
    (assert-false "2.3a mutable borrow alias rejected" (car r-al))
    (assert-equal "2.3b reason is mutable-borrow-alias" 'mutable-borrow-alias (cadr (cadr r-al))))

  ;; 2.4 Non-decreasing rank (%add %rcx 1 instead of %sub) & missing decreases on loop
  (let* ((r-inc (axiom-check-lir-meets
                 'buf_chk
                 '((%label L_inf) (%cmp %rcx 0) (%jump-cond je L_exit) (%add %rcx 1) (%jump L_inf) (%label L_exit) (%ret))
                 c-base '()))
         (c-nodec '(define-lir-contract no_dec
                     (:reg-types ((%rdi ptr)))
                     (:borrow ((%rdi 64 rw)))))
         (r-missing (axiom-check-lir-meets
                     'no_dec
                     '((%label L_l) (%sub %rcx 1) (%jump L_l) (%ret))
                     c-nodec '())))
    (assert-false "2.4a non-decreasing rank rejected" (car r-inc))
    (assert-equal "2.4b code is AXIOM-MEETS-002" 'AXIOM-MEETS-002 (car (cadr r-inc)))
    (assert-equal "2.4c reason is non-decreasing-rank" 'non-decreasing-rank (cadr (cadr r-inc)))
    (assert-false "2.4d loop missing :decreases rejected" (car r-missing))
    (assert-equal "2.4e reason is missing-decreases-rank" 'missing-decreases-rank (cadr (cadr r-missing))))

  ;; 2.5 Forged :meets-verified / %proof-seal in instructions rejected (CWE-807)
  (let* ((fake-cap (make-vector 1 '%proof-seal-cap))
         (r-forged (axiom-check-lir-meets
                    'buf_chk
                    (list '(%mov %rax 0) (list '%proof-seal fake-cap '(:meets-verified) '(%nop)) '(%ret))
                    c-base '())))
    (assert-false "2.5a forged %proof-seal rejected" (car r-forged))
    (assert-equal "2.5b code is AXIOM-MEETS-003" 'AXIOM-MEETS-003 (car (cadr r-forged)))))

;;; -----------------------------------------------------------------------
;;; Group 3: Proven Bounds-Check Elimination (BCE) & Sealing
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Proven Bounds-Check Elimination (BCE) ---\n")

(let* ((c-bce '(define-lir-contract safe_bce
                 (:reg-types ((%rdi ptr)))
                 (:borrow ((%rdi 64 rw)))))
       (insts-ok '((%bounds-check %rdi 16 64 L_trap)
                   (%store %rdi 16 42)
                   (%ret)))
       (res-ok (axiom-eliminate-proven-bounds-checks insts-ok c-bce))
       (insts-oob '((%bounds-check %rdi 60 64 L_trap)
                    (%store %rdi 16 42)
                    (%ret)))
       (res-oob (axiom-eliminate-proven-bounds-checks insts-oob c-bce)))
  (assert-equal "3.1a proven bounds check eliminated" 'eliminated (car res-ok))
  (assert-equal "3.1b 1 check removed" 1 (list-ref res-ok 2))
  (assert-true  "3.1c sealed with :meets-verified & :bounds-checked"
                (and (proof-seal-has-attr? (list-ref res-ok 3) ':meets-verified)
                     (proof-seal-has-attr? (list-ref res-ok 3) ':bounds-checked)))
  (assert-equal "3.2 unprovable bounds check at off=60 NOT removed" 0 (list-ref res-oob 2)))

;;; -----------------------------------------------------------------------
;;; Group 4: Kernel Meets Hook, LIR Verifier & 120_alias_escape Integration
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Kernel Meets Hook, LIR Verifier & Alias Escape Integration ---\n")

(axiom-reset-lir-contracts!)
(axiom-meets-hooks-clear!)

(let ((c-reg '(define-lir-contract safe_fn_n1
                (:reg-types ((%rdi ptr) (%rsi ptr)))
                (:borrow ((%rdi 64 rw) (%rsi 64 ro))))))
  (assert-true "4.1 contract registration succeeds" (and (axiom-register-lir-contract! c-reg) #t))
  (assert-true "4.2 lir-verify-function-contract accepts safe body"
               (lir-verify-function-contract 'safe_fn_n1 '((%load %rax %rsi 0) (%store %rdi 0 %rax))))
  (assert-false "4.3 lir-verify-function-contract rejects ro write"
                (lir-verify-function-contract 'safe_fn_n1 '((%store %rsi 0 1))))

  (axiom-install-typed-lir-meets-hook!)
  (let ((tot-ok (axiom-equiv-verify-total
                 'safe_fn_n1
                 '((%load %rax %rsi 0) (%store %rdi 0 %rax))
                 '((%load %rax %rsi 0) (%store %rdi 0 %rax))
                 'sysv-amd64-obs 64 #f '()))
        (tot-bad (axiom-equiv-verify-total
                  'safe_fn_n1
                  '((%store %rsi 0 1))
                  '((%store %rsi 0 1))
                  'sysv-amd64-obs 64 #f '())))
    (assert-equal "4.4 TotalEquiv accepts when registered Meets contract holds" 'proved (car tot-ok))
    (assert-equal "4.5a TotalEquiv rejects when registered Meets contract violated" 'rejected (car tot-bad))
    (assert-equal "4.5b rejection reason is meets-failed" 'meets-failed (cadr tot-bad))))

;; 4.6 FBIP / escape analysis borrow hints from 120_alias_escape.scm
(let ((hints (alias-export-borrow-hints '(%function leaf_sum (buf idx) (if (pair? buf) (zero? idx) #f))))
      (hints-esc (alias-export-borrow-hints '(%function esc_fn (buf idx) (begin (set-car! buf 1) (zero? idx))))))
  (assert-true "4.6a alias-export-borrow-hints identifies non-escaped params"
               (and (assq 'buf hints) (assq 'idx hints) #t))
  (assert-true "4.6b escaped buf excluded while non-escaped idx kept"
               (and (not (assq 'buf hints-esc)) (assq 'idx hints-esc) #t)))

;; 4.7 SAST rule catalog registration
(assert-true "4.7a AXIOM-MEETS-001 registered" (and (lookup-sast-rule 'AXIOM-MEETS-001) #t))
(assert-true "4.7b AXIOM-MEETS-002 registered" (and (lookup-sast-rule 'AXIOM-MEETS-002) #t))
(assert-true "4.7c AXIOM-MEETS-003 registered" (and (lookup-sast-rule 'AXIOM-MEETS-003) #t))
(assert-equal "4.8a *tl-valid-reg-types* shares exact SSOT list with *canonical-lir-machine-types*"
              *canonical-lir-machine-types*
              *tl-valid-reg-types*)
(assert-true "4.8b define-lir-contract accepts v128, f80, scheme-val, and bool via SSOT (#1388)"
             (axiom-valid-lir-contract?
              '(define-lir-contract ssot_ext_fn
                 (:reg-types ((%arg0 v128) (%arg1 f80) (%arg2 scheme-val) (%arg3 bool))))))

(axiom-meets-hooks-clear!)
(axiom-reset-lir-contracts!)

;;; -----------------------------------------------------------------------
;;; Group 5: Separation Logic Frame Rule (:modifies / :preserves) (#1062)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Separation Logic Frame Rule (:modifies / :preserves) (#1062) ---\n")

(let* ((frame-ok-c
        '(define-lir-contract frame_fn_ok
           (:reg-types ((%rdi ptr) (%rsi ptr)))
           (:borrow ((%rdi 64 rw) (%rsi 64 ro)))
           (:modifies ((%rdi 0 32)))
           (:preserves ((%rsi 0 64) (%rdi 32 64)))))
       (frame-bad-disj-c
        '(define-lir-contract frame_fn_overlap
           (:modifies ((%rdi 0 32)))
           (:preserves ((%rdi 16 48)))))
       (ok-body  '((%load %rax %rsi 0) (%store %rdi 0 %rax) (%store %rdi 8 77) (%ret)))
       (bad-pres '((%store %rsi 8 99) (%ret)))
       (bad-undec '((%store %rdi 40 99) (%ret)))
       (bad-other '((%store %rdx 0 11) (%ret)))
       (res-ok    (axiom-check-lir-meets 'frame_fn_ok ok-body frame-ok-c '()))
       (res-disj  (axiom-check-lir-meets 'frame_fn_overlap ok-body frame-bad-disj-c '()))
       (res-pres  (axiom-check-lir-meets 'frame_fn_ok bad-pres frame-ok-c '()))
       (res-undec (axiom-check-lir-meets 'frame_fn_ok bad-undec frame-ok-c '()))
       (res-other (axiom-check-lir-meets 'frame_fn_ok bad-other frame-ok-c '())))
  (assert-true  "5.1a valid :modifies / :preserves contract accepted" (axiom-valid-lir-contract? frame-ok-c))
  (assert-equal "5.1b extracted modifies region count" 1 (length (lir-contract-modifies frame-ok-c)))
  (assert-equal "5.1c extracted preserves region count" 2 (length (lir-contract-preserves frame-ok-c)))
  (assert-true  "5.1d writes strictly within :modifies pass axiom-check-lir-meets" (car res-ok))
  (assert-false "5.2a overlapping :modifies / :preserves rejected" (car res-disj))
  (assert-equal "5.2b reason is AXIOM-FRAME-001" 'AXIOM-FRAME-001 (car (cadr res-disj)))
  (assert-false "5.3a write to :preserves base (%rsi) rejected" (car res-pres))
  (assert-false "5.3b write to split-preserved tail (%rdi+40 in [32,64)) rejected" (car res-undec))
  (assert-equal "5.3c reason for :preserves tail write is AXIOM-FRAME-002" 'AXIOM-FRAME-002 (car (cadr res-undec)))
  (assert-false "5.4a undeclared base (%rdx) write rejected" (car res-other))

  ;; DAG Read-over-Write simplification driven by frame-preserved unary facts
  (let* ((facts (axiom-contract->unary-facts frame-ok-c))
         (fuel (cons 256 '()))
         (st-orig '((%load %rax %rsi 8) (%store %rdi 0 99) (%load %rcx %rsi 8)))
         (sym-expr '(sym-load
                      (sym-store
                        (sym-store (sym-mem init) (sym-addr (sym-in %rdi) 0) 99)
                        (sym-addr (sym-in %rdi) 16) 55)
                      (sym-addr (sym-in %rsi) 8)))
         (sym-tail '(sym-load
                      (sym-store (sym-mem init) (sym-addr (sym-in %rdi) 0) 99)
                      (sym-addr (sym-in %rdi) 40)))
         (norm-rsi (equiv-norm-expr sym-expr '() facts fuel))
         (norm-tail (equiv-norm-expr sym-tail '() facts fuel)))
    (assert-true  "5.5a axiom-contract->unary-facts emits frame-preserved facts"
                  (and (member '(frame-preserved %rsi 0 64) facts)
                       (member '(frame-preserved %rdi 32 64) facts)
                       #t))
    (assert-equal "5.5b Read-over-Write eliminates store to %rdi when reading preserved %rsi"
                  '(sym-load (sym-mem init) (sym-addr (sym-in %rsi) 8))
                  norm-rsi)
    (assert-equal "5.5c Read-over-Write eliminates store to [0,32) when reading preserved [32,64)"
                  '(sym-load (sym-mem init) (sym-addr (sym-in %rdi) 40))
                  norm-tail)))

;;; -----------------------------------------------------------------------
;;; Group 6: Phase V4 Positive PCO Consumption & [proof-stats] (#1296)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: Phase V4 Positive PCO Consumption & [proof-stats] (#1296) ---\n")

(reset-proof-state!)
(axiom-reset-lir-contracts!)
(axiom-meets-hooks-clear!)

;; 6.1 :bounds-checked BCE in MIR (132c) and LIR (133d)
(let* ((bc-seal-inst (proof-make-seal '(:bounds-checked) '(%bounds-check %rdi 0 64 L_oob)))
       (mir-bc (list '%lir-program '(strings ()) '(stackmaps ())
                     (list '%lir-functions
                           (list '%lir-function 'pco_bc_mir
                                 (cons 'body
                                       (list (list '%block 'L_entry '()
                                                   bc-seal-inst
                                                   '(%store %rdi 0 42)
                                                   '(%return))))))))
       (mir-bc-out (mir-ssa-loop-unswitch-bce-optimize mir-bc))
       (mir-bc-body (cdr (assq 'body (cddr (cadr (cadddr mir-bc-out))))))
       (lir-bc-out (lir-pco-optimize
                    (list '%lir-program '(strings ()) '(stackmaps ())
                          (list '%lir-functions
                                (list '%lir-function 'pco_bc_lir
                                      (cons 'body
                                            (list bc-seal-inst
                                                  '(%store %rdi 0 42)
                                                  '(%return))))))))
       (lir-bc-body (cdr (assq 'body (cddr (cadr (cadddr lir-bc-out)))))))
  (assert-false "6.1a MIR :bounds-checked seal eliminates %bounds-check"
                (and (assq '%bounds-check (cdddr (car mir-bc-body))) #t))
  (assert-false "6.1b LIR :bounds-checked seal eliminates %bounds-check"
                (and (assq '%bounds-check lir-bc-body) #t))
  (assert-equal "6.1c pco-bce counter incremented to 2"
                2 (cdr (assq 'pco-bce (proof-stats-summary)))))

;; 6.2 non-overlapping? borrow contract -> LICM load hoist past disjoint store (132c)
;;     & EBB load forwarding past disjoint store (133d)
(let* ((disj-c '(define-lir-contract pco_disjoint_licm
                  (:reg-types ((%rdi ptr) (%rsi ptr) (%rcx u64)))
                  (:borrow ((%rdi 64 rw) (%rsi 64 ro)))
                  (:decreases %rcx)))
       (disj-ebb-c '(define-lir-contract pco_disjoint_ebb
                      (:reg-types ((%rdi ptr) (%rsi ptr)))
                      (:borrow ((%rdi 64 rw) (%rsi 64 ro)))))
       (licm-blocks
        '((%block L_entry ()
                  (%mov %rcx 4)
                  (%jump L_hdr ()))
          (%block L_hdr ()
                  (%load v_val %rsi 0)
                  (%store %rdi 0 v_val)
                  (%sub %rcx 1)
                  (%cmp %rcx 0)
                  (%jump-if %rcx L_hdr L_exit))
          (%block L_exit ()
                  (%return))))
       (licm-ir-with (list '%lir-program '(strings ()) '(stackmaps ())
                           (list '%lir-functions
                                 (list '%lir-function 'pco_disjoint_licm
                                       (cons 'body licm-blocks)))))
       (licm-ir-without (list '%lir-program '(strings ()) '(stackmaps ())
                              (list '%lir-functions
                                    (list '%lir-function 'pco_alias_unknown
                                          (cons 'body licm-blocks)))))
       (ebb-body '((%load %rax %rsi 8)
                   (%store %rdi 0 99)
                   (%load %rdx %rsi 8)
                   (%return)))
       (ebb-ir-with (list '%lir-program '(strings ()) '(stackmaps ())
                          (list '%lir-functions
                                (list '%lir-function 'pco_disjoint_ebb
                                      (cons 'body ebb-body)))))
       (ebb-ir-without (list '%lir-program '(strings ()) '(stackmaps ())
                             (list '%lir-functions
                                   (list '%lir-function 'pco_ebb_unknown
                                         (cons 'body ebb-body))))))
  (axiom-register-lir-contract! disj-c)
  (axiom-register-lir-contract! disj-ebb-c)
  (let* ((licm-no-res (mir-ssa-licm-optimize licm-ir-without))
         (licm-no-body (cdr (assq 'body (cddr (cadr (cadddr licm-no-res))))))
         (licm-no-hdr (assq 'L_hdr (map (lambda (b) (cons (cadr b) b)) licm-no-body)))
         (licm-ok-res (mir-ssa-licm-optimize licm-ir-with))
         (licm-ok-body (cdr (assq 'body (cddr (cadr (cadddr licm-ok-res))))))
         (licm-ok-hdr (assq 'L_hdr (map (lambda (b) (cons (cadr b) b)) licm-ok-body)))
         (ebb-no-res (lir-ebb-heap-cse ebb-ir-without))
         (ebb-no-body (cdr (assq 'body (cddr (cadr (cadddr ebb-no-res))))))
         (ebb-ok-res (lir-ebb-heap-cse ebb-ir-with))
         (ebb-ok-body (cdr (assq 'body (cddr (cadr (cadddr ebb-ok-res)))))))
    (assert-true "6.2a negative control: LICM without contract keeps %load inside loop header"
                 (and licm-no-hdr (assq '%load (cdddr (cdr licm-no-hdr))) #t))
    (assert-false "6.2b PCO LICM with disjoint borrow contract hoists %load out of loop header"
                  (and licm-ok-hdr (assq '%load (cdddr (cdr licm-ok-hdr))) #t))
    (assert-equal "6.2c negative control: EBB CSE without contract does NOT forward %load across store"
                  ebb-body ebb-no-body)
    (assert-equal "6.2d PCO EBB CSE with disjoint borrow contract forwards %load as %mov"
                  '((%load %rax %rsi 8)
                    (%store %rdi 0 99)
                    (%mov %rdx %rax)
                    (%return))
                  ebb-ok-body)
    (assert-true "6.2e pco-alias counter >= 2"
                 (>= (cdr (assq 'pco-alias (proof-stats-summary))) 2))))

;; 6.3 :terminating -> leaf-loop Fuel / safepoint elision (non-leaf loop preserves %safepoint)
(let* ((term-leaf-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'pco_term_leaf
                          (cons 'body
                                (list (list '%block 'L_entry '()
                                            (proof-make-seal '(:terminating) '(%mov %rcx 10))
                                            '(%jump L_loop ()))
                                      (list '%block 'L_loop '()
                                            '(%safepoint)
                                            '(%sub %rcx 1)
                                            '(%cmp %rcx 0)
                                            '(%jump-if %rcx L_loop L_done))
                                      (list '%block 'L_done '()
                                            '(%return))))))))
       (term-nonleaf-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'pco_term_nonleaf
                          (cons 'body
                                (list (list '%block 'L_entry '()
                                            (proof-make-seal '(:terminating) '(%mov %rcx 10))
                                            '(%jump L_loop ()))
                                      (list '%block 'L_loop '()
                                            '(%safepoint)
                                            '(%c-call helper 0)
                                            '(%sub %rcx 1)
                                            '(%cmp %rcx 0)
                                            '(%jump-if %rcx L_loop L_done))
                                      (list '%block 'L_done '()
                                            '(%return))))))))
       (term-leaf-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'pco_term_leaf_lir
                          (cons 'body
                                (list (proof-make-seal '(:terminating) '(%label L_l))
                                      '(%fuel-check)
                                      '(%sub %rcx 1)
                                      '(%cmp %rcx 0)
                                      '(%jump-cond jne L_l)
                                      '(%return)))))))
       (leaf-mir-out (mir-pco-optimize term-leaf-mir))
       (leaf-mir-loop (cadr (cdr (assq 'body (cddr (cadr (cadddr leaf-mir-out)))))))
       (nonleaf-mir-out (mir-pco-optimize term-nonleaf-mir))
       (nonleaf-mir-loop (cadr (cdr (assq 'body (cddr (cadr (cadddr nonleaf-mir-out)))))))
       (leaf-lir-out (lir-pco-optimize term-leaf-lir))
       (leaf-lir-body (cdr (assq 'body (cddr (cadr (cadddr leaf-lir-out)))))))
  (assert-false "6.3a MIR :terminating elides %safepoint in leaf loop"
                (and (assq '%safepoint (cdddr leaf-mir-loop)) #t))
  (assert-true "6.3b MIR :terminating preserves %safepoint in non-leaf loop with %c-call"
               (and (assq '%safepoint (cdddr nonleaf-mir-loop)) #t))
  (assert-false "6.3c LIR :terminating elides %fuel-check in leaf loop"
                (and (assq '%fuel-check leaf-lir-body) #t))
  (assert-equal "6.3d pco-fuel counter == 2"
                2 (cdr (assq 'pco-fuel (proof-stats-summary))))
  (assert-equal "6.3e fuel-elided counter == 2"
                2 (cdr (assq 'fuel-elided (proof-stats-summary)))))

;; 6.4 :meets-verified -> algebraic identity, box/unbox, redundant tag-check simplification
(let* ((meets-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'pco_meets_mir
                          (cons 'body
                                (list (list '%block 'L_entry '()
                                            (proof-make-seal '(:meets-verified) '(%add %rax 0))
                                            '(%tag-check %rax fixnum)
                                            '(%box-fixnum %tmp %rax)
                                            '(%unbox-fixnum %rax %tmp)
                                            '(%return))))))))
       (meets-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'pco_meets_lir
                          (cons 'body
                                (list (proof-make-seal '(:meets-verified) '(%imul %rax 1))
                                      '(%check-fixnum %rax)
                                      '(%return)))))))
       (mm-out (mir-pco-optimize meets-mir))
       (mm-body (cdddr (car (cdr (assq 'body (cddr (cadr (cadddr mm-out))))))))
       (ml-out (lir-pco-optimize meets-lir))
       (ml-body (cdr (assq 'body (cddr (cadr (cadddr ml-out)))))))
  (assert-equal "6.4a MIR :meets-verified simplifies +0, tag-check, box/unbox"
                '((%return)) mm-body)
  (assert-equal "6.4b LIR :meets-verified simplifies *1 and %check-fixnum"
                '((%return)) ml-body)
  (assert-equal "6.4c pco-meets counter == 5"
                5 (cdr (assq 'pco-meets (proof-stats-summary))))
  (assert-true "6.4d proof-stats-summary exposes all 4 PCO counters"
               (let ((s (proof-stats-summary)))
                 (and (assq 'pco-bce s)
                      (assq 'pco-alias s)
                      (assq 'pco-fuel s)
                      (assq 'pco-meets s)
                      #t))))

;;; -----------------------------------------------------------------------
;;; Group 7: Phase V4 CWE-807 Forged/Unsealed PCO Fail-Closed Suite (#1296)
;;; -----------------------------------------------------------------------
(display "\n--- Group 7: Phase V4 CWE-807 Forged/Unsealed PCO Fail-Closed Suite (#1296) ---\n")

(reset-proof-state!)
(axiom-reset-lir-contracts!)

(let* ((fake-cap (make-vector 1 '%proof-seal-cap))
       (forged-bc-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_forged_bc
                          (cons 'body
                                (list (list '%block 'L_entry '()
                                            (list '%proof-seal fake-cap '(:bounds-checked) '(%bounds-check %rdi 0 64 L_oob))
                                            '(%store %rdi 0 1)
                                            '(%return))))))))
       (forged-bc-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_forged_bc_lir
                          (cons 'body
                                (list (list '%proof-seal fake-cap '(:bounds-checked) '(%bounds-check %rdi 0 64 L_oob))
                                      '(%store %rdi 0 1)
                                      '(%return)))))))
       (forged-alias-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_forged_alias
                          (cons 'body
                                (list (list '%proof-seal fake-cap '((non-overlapping? %rdi %rsi)) '(%load %rax %rsi 8))
                                      '(%store %rdi 0 99)
                                      '(%load %rdx %rsi 8)
                                      '(%return)))))))
       (raw-bc-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_raw_bc
                          (cons 'body
                                (list (list '%block 'L_entry '()
                                            '(:bounds-checked (%bounds-check %rdi 0 64 L_oob))
                                            '(%return))))))))
       (raw-nonoverlap-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_raw_alias
                          (cons 'body
                                '((non-overlapping? %rdi %rsi)
                                  (%load %rax %rsi 8)
                                  (%store %rdi 0 99)
                                  (%load %rdx %rsi 8)
                                  (%return)))))))
       (raw-term-mir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_raw_term
                          (cons 'body
                                (list (list '%block 'L_loop '()
                                            ':terminating
                                            '(%safepoint)
                                            '(%return))))))))
       (raw-meets-lir
        (list '%lir-program '(strings ()) '(stackmaps ())
              (list '%lir-functions
                    (list '%lir-function 'evil_raw_meets
                          (cons 'body
                                '(:meets-verified (%add %rax 0) (%return))))))))
  (let* ((r1 (pco-validate-ir-seals forged-bc-mir))
         (m1 (mir-ssa-loop-unswitch-bce-optimize forged-bc-mir))
         (l1 (lir-pco-optimize forged-bc-lir))
         (l2 (lir-ebb-heap-cse forged-alias-lir))
         (m2 (mir-ssa-loop-unswitch-bce-optimize raw-bc-mir))
         (l3 (lir-ebb-heap-cse raw-nonoverlap-lir))
         (m3 (mir-pco-optimize raw-term-mir))
         (l4 (lir-pco-optimize raw-meets-lir)))
    (assert-false "7.1a forged %proof-seal rejected by pco-validate-ir-seals" (car r1))
    (assert-equal "7.1b rejection emits PROOF-CWE-807" 'PROOF-CWE-807 (cadr r1))
    (assert-equal "7.1c rejection carries AXIOM-MEETS-003" 'AXIOM-MEETS-003 (caddr r1))
    (assert-equal "7.2a MIR BCE leaves forged %proof-seal IR untouched (fail-closed)" forged-bc-mir m1)
    (assert-equal "7.2b LIR PCO leaves forged %proof-seal IR untouched (fail-closed)" forged-bc-lir l1)
    (assert-equal "7.2c LIR EBB CSE leaves forged non-overlapping? seal untouched" forged-alias-lir l2)
    (assert-equal "7.3a MIR BCE rejects raw unsealed :bounds-checked attr" raw-bc-mir m2)
    (assert-equal "7.3b LIR EBB CSE rejects raw unsealed non-overlapping? attr" raw-nonoverlap-lir l3)
    (assert-equal "7.3c MIR PCO rejects raw unsealed :terminating attr" raw-term-mir m3)
    (assert-equal "7.3d LIR PCO rejects raw unsealed :meets-verified attr" raw-meets-lir l4)
    (assert-equal "7.4a pco-bce remains 0 after all forged/unsealed rejections"
                  0 (cdr (assq 'pco-bce (proof-stats-summary))))
    (assert-equal "7.4b pco-alias remains 0 after all forged/unsealed rejections"
                  0 (cdr (assq 'pco-alias (proof-stats-summary))))
    (assert-equal "7.4c pco-fuel remains 0 after all forged/unsealed rejections"
                  0 (cdr (assq 'pco-fuel (proof-stats-summary))))
    (assert-equal "7.4d pco-meets remains 0 after all forged/unsealed rejections"
                  0 (cdr (assq 'pco-meets (proof-stats-summary))))
    (assert-true "7.5 *proof-error-count* incremented for every fail-closed rejection"
                 (>= (proof-error-count) 8))))

(display "\n--- Group 8: Issue #1311 PCO Auto-Seal Registries, Mangled Lookup & Flat-LIR PCO ---\n")

(reset-proof-state!)
(proof-reset-fn-disjoint-bases!)
(axiom-reset-lir-contracts!)

;; 8.1 Mangled LIR function lookup for define/total :terminating
(proof-record-verified-fn! 'spin-total '(:terminating) 'n)
(assert-true "8.1a unmangled spin-total is terminating-sealed"
             (proof-fn-terminating-sealed? 'spin-total))
(assert-true "8.1b mangled proteus_fn_spin_total is terminating-sealed"
             (proof-fn-terminating-sealed? (mangle-fn-label 'spin-total)))

;; 8.2 Authenticated %pco-bce-site token & forged token rejection (PROOF-CWE-807)
(let ((tok (proof-mint-bce-site-token! 'vector-ref)))
  (assert-true "8.2a minted BCE site token is valid"
               (proof-valid-bce-site-token? tok))
  (assert-false "8.2b forged integer token rejected"
                (proof-valid-bce-site-token? (+ tok 999)))
  (assert-false "8.2c raw (%pco-bce-site 999) rejected by proof-scan-for-forged-seal!"
                (proof-scan-for-forged-seal! (list '(%pco-bce-site 999)))))

;; 8.3 Disjoint base registry + entry-prologue single-def copy closure + reset
(proof-record-fn-disjoint-bases! 'copy_fn (list (cons '%arg0 '%arg1)))
(assert-true "8.3a proof-fn-has-disjoint-bases? sees recorded pair"
             (proof-fn-has-disjoint-bases? 'copy_fn))
(let* ((copy-body '((%mov %tmp2 %arg0)
                    (%mov %hp %arg1)
                    (%load-typed i32 %ret %hp 0)
                    (%store-typed i32 %tmp2 0 %ret)
                    (%return)))
       (dp (pco-fn-disjoint-base-pairs 'copy_fn copy-body)))
  (assert-true "8.3b prologue copy closure derives (%tmp2 . %hp) from (%arg0 . %arg1)"
               (pco-bases-non-overlapping? '%tmp2 '%hp dp)))
(proof-reset-fn-disjoint-bases!)
(assert-false "8.3c proof-reset-fn-disjoint-bases! clears registry"
              (proof-fn-has-disjoint-bases? 'copy_fn))

;; 8.4 mir-pco-optimize on flat LIR body (pco-bce + pco-fuel on %safepoint-poll + pco-meets)
(reset-proof-state!)
(let* ((bc-inst (proof-make-seal '(:bounds-checked) '(%bounds-check %ret %tmp0 0)))
       (flat-prog (list '%lir-program
                        (list '%lir-functions
                              (list '%lir-function
                                    (mangle-fn-label 'spin-total)
                                    '(params (n acc))
                                    '(frame-size 16)
                                    (list 'body
                                          bc-inst
                                          '(%label .L_spin_hdr)
                                          '(%safepoint-poll)
                                          '(%sub %arg0 1)
                                          '(%cmp %arg0 0)
                                          '(%jump-cond jg .L_spin_hdr)
                                          '(%return))))
                        '(%lir-main (frame-size 16) (body (%return))))))
  (proof-record-verified-fn! 'spin-total '(:terminating) 'n)
  (let* ((opt (mir-pco-optimize flat-prog))
         (fns (assq '%lir-functions (cdr opt)))
         (fn-body (cdr (assq 'body (cddr (cadr fns)))))
         (stats (proof-stats-summary)))
    (assert-false "8.4a flat-LIR %bounds-check eliminated"
                  (assq '%bounds-check fn-body))
    (assert-false "8.4b flat-LIR leaf-loop %safepoint-poll eliminated"
                  (assq '%safepoint-poll fn-body))
    (assert-true "8.4c pco-bce incremented on flat LIR"
                 (>= (cdr (assq 'pco-bce stats)) 1))
    (assert-true "8.4d pco-fuel incremented on flat LIR %safepoint-poll"
                 (>= (cdr (assq 'pco-fuel stats)) 1))))

;;; -----------------------------------------------------------------------
;;; Group 9: Phase O3 FBIP Uniqueness :borrow Contract Integration (#1299)
;;; -----------------------------------------------------------------------
(display "\n--- Group 9: Phase O3 FBIP :borrow Contract Integration (#1299) ---\n")

(let* ((c-fbip (uniqueness-export-fbip-contracts 'fbip_pair_update '%arg2))
       (r-ok (axiom-check-lir-meets
              'fbip_pair_update
              '((%store %arg2 0 %ret) (%store %arg2 8 %ret) (%ret))
              c-fbip '()))
       (c-bad '(define-lir-contract fbip_pair_alias
                 (:reg-types ((%arg2 ptr)))
                 (:borrow ((%arg2 24 rw) (%arg2 24 ro)))))
       (r-bad (axiom-check-lir-meets
               'fbip_pair_alias
               '((%store %arg2 0 %ret) (%ret))
               c-bad '())))
  (assert-true "9.1a uniqueness-export-fbip-contracts emits valid contract"
               (axiom-valid-lir-contract? c-fbip))
  (assert-true "9.1b exclusive 24B rw borrow passes AXIOM-MEETS-001" (car r-ok))
  (assert-false "9.1c aliased rw/ro borrow rejected by AXIOM-MEETS-001" (car r-bad))
  (assert-equal "9.1d rejection code is AXIOM-MEETS-001"
                'AXIOM-MEETS-001 (car (cadr r-bad))))

(reset-proof-state!)
(proof-reset-fn-disjoint-bases!)
(axiom-reset-lir-contracts!)

;;; -----------------------------------------------------------------------
;;; Group 10: Dynamic Slice Bounds (bytes[len_reg]) & Concurrent Meets (#1345)
;;; -----------------------------------------------------------------------
(display "\n--- Group 10: Dynamic Slice Bounds & Concurrent Atomic/Owned Meets (#1345) ---\n")

(let* ((c-dyn-ok '(define-lir-contract dyn_slice_copy
                    (:reg-types ((%rdi ptr) (%rsi ptr) (%rdx u64) (%rcx u64)))
                    (:borrow ((%rdi %rdx rw) (%rsi %rdx ro)))
                    (:pre ((>= %rcx 0) (<= (+ %rcx 8) %rdx)))))
       (c-dyn-oob '(define-lir-contract dyn_slice_oob
                     (:reg-types ((%rdi ptr) (%rsi ptr) (%rdx u64) (%rcx u64)))
                     (:borrow ((%rdi %rdx rw)))))
       (dyn-body '((%load %rax %rsi %rcx) (%store %rdi %rcx %rax) (%ret)))
       (dyn-oob-body '((%store %rdi %rcx 99) (%ret)))
       (dyn-neg-body '((%store %rdi -8 99) (%ret)))
       (r-dyn-ok (axiom-check-lir-meets 'dyn_slice_copy dyn-body c-dyn-ok '()))
       (r-dyn-oob (axiom-check-lir-meets 'dyn_slice_oob dyn-oob-body c-dyn-oob '()))
       (r-dyn-neg (axiom-check-lir-meets 'dyn_slice_copy dyn-neg-body c-dyn-ok '()))
       (dyn-facts (axiom-contract->unary-facts c-dyn-ok)))
  (assert-true  "10.1a dynamic slice bytes[len_reg] contract valid" (axiom-valid-lir-contract? c-dyn-ok))
  (assert-true  "10.1b proved dynamic slice load/store passes Meets" (car r-dyn-ok))
  (assert-false "10.1c unproved dynamic slice index rejected Fail-Closed" (car r-dyn-oob))
  (assert-equal "10.1d unproved dynamic slice code is AXIOM-MEETS-001" 'AXIOM-MEETS-001 (car (cadr r-dyn-oob)))
  (assert-false "10.1e negative dynamic slice offset rejected Fail-Closed" (car r-dyn-neg))
  (assert-equal "10.1f negative dynamic slice code is AXIOM-MEETS-001" 'AXIOM-MEETS-001 (car (cadr r-dyn-neg)))
  (assert-true  "10.1g axiom-contract->unary-facts emits disjoint-base for dynamic slices"
                (and (member '(disjoint-base %rdi %rsi) dyn-facts) #t)))

(let* ((c-atom '(define-lir-contract atomic_counter
                  (:reg-types ((%rdi ptr)))
                  (:borrow ((%rdi 8 atomic)))))
       (ok-atom '((%c-atomic-load %rax %rdi acquire)
                  (%add %rax 1)
                  (%c-atomic-store %rdi %rax release)
                  (%ret)))
       (bad-nonatomic '((%store %rdi 0 42) (%ret)))
       (bad-order '((%c-atomic-load %rax %rdi bogus-order) (%ret)))
       (r-atom-ok (axiom-check-lir-meets 'atomic_counter ok-atom c-atom '()))
       (r-atom-na (axiom-check-lir-meets 'atomic_counter bad-nonatomic c-atom '()))
       (r-atom-ord (axiom-check-lir-meets 'atomic_counter bad-order c-atom '())))
  (assert-true  "10.2a C11 _Atomic acquire/release accesses pass Meets" (car r-atom-ok))
  (assert-false "10.2b non-atomic store to :atomic borrow rejected" (car r-atom-na))
  (assert-equal "10.2c non-atomic race code is AXIOM-MEETS-004" 'AXIOM-MEETS-004 (car (cadr r-atom-na)))
  (assert-false "10.2d invalid atomic memory order rejected" (car r-atom-ord))
  (assert-equal "10.2e invalid order code is AXIOM-MEETS-004" 'AXIOM-MEETS-004 (car (cadr r-atom-ord))))

(let* ((c-own '(define-lir-contract synapse_send_buf
                 (:reg-types ((%rdi ptr) (%rsi u64)))
                 (:borrow ((%rdi %rsi owned)))
                 (:pre ((>= %rsi 8)))))
       (ok-own '((%store %rdi 0 42)
                 (%channel-send %ch %rdi)
                 (%ret)))
       (bad-uas '((%store %rdi 0 42)
                  (%channel-send %ch %rdi)
                  (%store %rdi 0 99)
                  (%ret)))
       (bad-dbl '((%channel-send %ch %rdi)
                  (%channel-send %ch %rdi)
                  (%ret)))
       (r-own-ok (axiom-check-lir-meets 'synapse_send_buf ok-own c-own '()))
       (r-own-uas (axiom-check-lir-meets 'synapse_send_buf bad-uas c-own '()))
       (r-own-dbl (axiom-check-lir-meets 'synapse_send_buf bad-dbl c-own '())))
  (assert-true  "10.3a single write then %channel-send of :owned passes Meets" (car r-own-ok))
  (assert-false "10.3b use-after-send store rejected Fail-Closed" (car r-own-uas))
  (assert-equal "10.3c use-after-send code is AXIOM-MEETS-004" 'AXIOM-MEETS-004 (car (cadr r-own-uas)))
  (assert-false "10.3d double %channel-send rejected Fail-Closed" (car r-own-dbl))
  (assert-equal "10.3e double send code is AXIOM-MEETS-004" 'AXIOM-MEETS-004 (car (cadr r-own-dbl))))

;;; -----------------------------------------------------------------------
;;; Group 11: Typed L_mir_ssa :reg-types Auto-Synthesis & AXIOM-MEETS-005 (#1393)
;;; -----------------------------------------------------------------------
(display "\n--- Group 11: Typed L_mir_ssa Auto-Synthesis & AXIOM-MEETS-005 (#1393) ---\n")

(let* ((mir-body
        '((%block L_entry ((%reg ptr %rdi) (%reg ptr %rsi) (%reg u32 %rcx))
            (%jump L_loop))
          (%block L_loop ()
            (%cmp (%reg u32 %rcx) 0)
            (%jump-cond je L_done)
            (%load-typed u32 (%reg u32 %v) (%reg ptr %rsi) 0)
            (%store-typed u32 (%reg ptr %rdi) 0 (%reg u32 %v))
            (%sub (%reg u32 %rcx) (%reg u32 %rcx) 1)
            (%jump L_loop))
          (%block L_done ()
            (%ret))))
       (synth-rt (axiom-synthesize-reg-types-from-mir mir-body))
       (synth-c (axiom-synthesize-lir-contract
                 'mir_copy_u32
                 mir-body
                 '((:borrow ((%rdi 16 rw) (%rsi 16 ro)))
                   (:decreases %rcx))))
       (omitted-c '(define-lir-contract mir_copy_u32_omit
                     (:borrow ((%rdi 16 rw) (%rsi 16 ro)))
                     (:decreases %rcx)))
       (r-omit (axiom-check-lir-meets 'mir_copy_u32_omit mir-body omitted-c '())))
  (assert-true  "11.1a synthesize-reg-types-from-mir succeeds" (car synth-rt))
  (assert-equal "11.1b %rdi synthesized as ptr" '(ptr) (let ((h (assq '%rdi (cadr synth-rt)))) (if h (cdr h) #f)))
  (assert-equal "11.1c %rcx synthesized as u32" '(u32) (let ((h (assq '%rcx (cadr synth-rt)))) (if h (cdr h) #f)))
  (assert-equal "11.1d %v synthesized as u32" '(u32) (let ((h (assq '%v (cadr synth-rt)))) (if h (cdr h) #f)))
  (assert-true  "11.1e axiom-synthesize-lir-contract emits valid contract"
                (and (car synth-c) (axiom-valid-lir-contract? (cadr synth-c))))
  (assert-true  "11.1f omitted :reg-types contract passes Meets on Typed L_mir_ssa" (car r-omit))
  (assert-true  "11.1g genuine *proof-seal-cap* with :meets-verified minted"
                (and (proof-valid-seal? (list-ref (cadr r-omit) 2))
                     (proof-seal-has-attr? (list-ref (cadr r-omit) 2) ':meets-verified)))
  ;; 11.2 unary-facts emits (reg-type ...) and (bv-width ...) only for narrow/GPR integer types
  (let ((uf (axiom-contract->unary-facts (cadr synth-c))))
    (assert-true  "11.2a unary-facts emits (reg-type %rdi ptr)" (and (member '(reg-type %rdi ptr) uf) #t))
    (assert-true  "11.2b unary-facts emits (reg-type %rcx u32)" (and (member '(reg-type %rcx u32) uf) #t))
    (assert-true  "11.2c unary-facts emits (bv-width %rcx 32 #f)" (and (member '(bv-width %rcx 32 #f) uf) #t))
    (assert-false "11.2d unary-facts omits bv-width for ptr %rdi"
                  (and (let loop ((xs uf))
                         (and (pair? xs)
                              (or (and (pair? (car xs)) (eq? (caar xs) 'bv-width) (eq? (cadar xs) '%rdi))
                                  (loop (cdr xs)))))
                       #t))))

;; 11.3 Fail-Closed AXIOM-MEETS-005 on explicit-vs-IR conflict, inconsistent SSA reg type, unknown mty
(let* ((conflict-body '((%block L0 ((%reg ptr %rdi)) (%load-typed i32 (%reg i32 %a) (%reg ptr %rdi) 0) (%ret))))
       (conflict-c '(define-lir-contract bad_conflict
                      (:reg-types ((%rdi i32)))
                      (:borrow ((%rdi 16 ro)))))
       (r-conf (axiom-check-lir-meets 'bad_conflict conflict-body conflict-c '()))
       (incons-body '((%block L0 ((%reg i32 %x)) (%mov (%reg i64 %x) 0) (%ret))))
       (r-incons (axiom-synthesize-reg-types-from-mir incons-body))
       (unk-body '((%block L0 ((%reg bogus_mty %x)) (%ret))))
       (r-unk (axiom-synthesize-reg-types-from-mir unk-body))
       (c-f64 '(define-lir-contract fp_reg_check (:reg-types ((%x f64) (%y i16)))))
       (uf-f64 (axiom-contract->unary-facts c-f64)))
  (assert-false "11.3a explicit-vs-IR type conflict rejected" (car r-conf))
  (assert-equal "11.3b conflict code is AXIOM-MEETS-005" 'AXIOM-MEETS-005 (car (cadr r-conf)))
  (assert-equal "11.3c conflict reason is reg-type-contract-conflict"
                'reg-type-contract-conflict (cadr (cadr r-conf)))
  (assert-false "11.3d inconsistent SSA reg type rejected" (car r-incons))
  (assert-equal "11.3e inconsistent code is AXIOM-MEETS-005" 'AXIOM-MEETS-005 (car (cadr r-incons)))
  (assert-equal "11.3f inconsistent reason is inconsistent-mir-reg-type"
                'inconsistent-mir-reg-type (cadr (cadr r-incons)))
  (assert-false "11.3g unknown machine type rejected" (car r-unk))
  (assert-equal "11.3h unknown mty code is AXIOM-MEETS-005" 'AXIOM-MEETS-005 (car (cadr r-unk)))
  (assert-equal "11.3i unknown mty reason is unknown-mir-reg-type"
                'unknown-mir-reg-type (cadr (cadr r-unk)))
  (assert-true  "11.3j f64 emits (reg-type %x f64)" (and (member '(reg-type %x f64) uf-f64) #t))
  (assert-false "11.3k f64 omits bv-width"
                (and (let loop ((xs uf-f64))
                       (and (pair? xs)
                            (or (and (pair? (car xs)) (eq? (caar xs) 'bv-width) (eq? (cadar xs) '%x))
                                (loop (cdr xs)))))
                     #t))
  (assert-true  "11.3l i16 emits (bv-width %y 16 #t)" (and (member '(bv-width %y 16 #t) uf-f64) #t)))

;; 11.4 PCO integration on Typed L_mir_ssa (pass on omitted :reg-types, fail closed on conflict)
(axiom-reset-lir-contracts!)
(let* ((pco-body '((%block L0 ((%reg ptr %rdi) (%reg ptr %rsi))
                     (%load-typed u64 (%reg u64 %a) (%reg ptr %rsi) 0)
                     (%store-typed u64 (%reg ptr %rdi) 0 (%reg u64 %a))
                     (%ret))))
       (pco-ok-c '(define-lir-contract pco_mir_ok
                    (:borrow ((%rdi 16 rw) (%rsi 16 ro)))))
       (pco-bad-c '(define-lir-contract pco_mir_bad
                     (:reg-types ((%rdi u32)))
                     (:borrow ((%rdi 16 rw) (%rsi 16 ro))))))
  (axiom-register-lir-contract! pco-ok-c)
  (axiom-register-lir-contract! pco-bad-c)
  (assert-true  "11.4a pco-fn-has-verified-meets? true for omitted :reg-types MIR"
                (pco-fn-has-verified-meets? 'pco_mir_ok pco-body))
  (assert-true  "11.4b pco-fn-disjoint-base-pairs derives (%rdi . %rsi)"
                (pco-bases-non-overlapping? '%rdi '%rsi (pco-fn-disjoint-base-pairs 'pco_mir_ok pco-body)))
  (assert-false "11.4c pco-fn-has-verified-meets? false on AXIOM-MEETS-005 conflict"
                (pco-fn-has-verified-meets? 'pco_mir_bad pco-body))
  (assert-false "11.4d pco-fn-disjoint-base-pairs empty on conflict"
                (pco-bases-non-overlapping? '%rdi '%rsi (pco-fn-disjoint-base-pairs 'pco_mir_bad pco-body))))

(axiom-reset-lir-contracts!)

(test-end)
