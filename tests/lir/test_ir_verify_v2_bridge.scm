;;; =======================================================================
;;; Proteus IR Verification Phase V2 Regression & Fault-Injection Suite
;;; Issue #1294: MIR/LIR O(V+E) Post-Pass Checkers & Real-Pass Axiom Bridge
;;; =======================================================================

(define *v2-pass-count* (cons 0 '()))
(define *v2-fail-count* (cons 0 '()))

(define (v2-assert name cond detail)
  (if cond
      (begin
        (set-car! *v2-pass-count* (+ (car *v2-pass-count*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *v2-fail-count* (+ (car *v2-fail-count*) 1))
        (display "  [FAIL] ") (display name) (display " detail=") (write detail) (newline))))

(define (v2-section title)
  (display "\n=== ") (display title) (display " ===\n"))

(define (v2-make-lir-fn name params body)
  (list '%lir-program
        '(strings ())
        '(stackmaps ())
        (list '%lir-functions
              (append (list '%lir-function name (list 'params params))
                      (list (cons 'body body))))))

(define (v2-make-lir-fn-with-stackmaps name params body stackmaps)
  (list '%lir-program
        '(strings ())
        (list 'stackmaps stackmaps)
        (list '%lir-functions
              (append (list '%lir-function name (list 'params params))
                      (list (cons 'body body))))))

(display "===================================================================\n")
(display " Proteus IR Verification V2 Test Suite (Issue #1294)\n")
(display "===================================================================\n")

;;; -----------------------------------------------------------------------
;;; Suite 1: Default Post-Pass Checker Wiring (--verify-ir=fast|full)
;;; -----------------------------------------------------------------------
(v2-section "Suite 1: Post-Pass Checker Hook Wiring & Profile Control")

(set-verify-ir-profile! 'off)
(v2-assert "verify-ir=off disables post-pass checkers"
           (not (post-pass-checkers-enabled?))
           (post-pass-checkers-enabled?))

(set-verify-ir-profile! 'fast)
(register-post-pass-checkers-hook! verify-post-pass-invariants)
(v2-assert "verify-ir=fast enables post-pass checkers"
           (post-pass-checkers-enabled?)
           (post-pass-checkers-enabled?))

(let ((good-prog (v2-make-lir-fn 'fn_wire_ok '()
                   '((%block entry ()
                       (%mov %ret 42)
                       (%return))))))
  (v2-assert "post-pass-checkers-verify-step! passes valid program"
             (eq? (post-pass-checkers-verify-step! 'pass-133-lir-peephole good-prog good-prog) #t)
             'ok))

(set-verify-ir-profile! 'off)

;;; -----------------------------------------------------------------------
;;; Suite 2: mem2reg Non-Escape & SSA Block-Arg Width/Type-Class Parity
;;; -----------------------------------------------------------------------
(v2-section "Suite 2: mem2reg Non-Escape & Block-Arg Width/Type Parity")

(let ((pre-esc
       (v2-make-lir-fn 'fn_esc_kept '()
         '((%store-typed i64 %sp -8 42)
           (%lea %arg0 %sp -8)
           (%direct-call ext_take_ptr 16 0 1)
           (%load-typed i64 %ret %sp -8)
           (%return))))
      (post-esc-good
       (v2-make-lir-fn 'fn_esc_kept '()
         '((%store-typed i64 %sp -8 42)
           (%lea %arg0 %sp -8)
           (%direct-call ext_take_ptr 16 0 1)
           (%load-typed i64 %ret %sp -8)
           (%return))))
      (post-esc-bad
       (v2-make-lir-fn 'fn_esc_kept '()
         '((%mov %s0 42)
           (%lea %arg0 %sp -8)
           (%direct-call ext_take_ptr 16 0 1)
           (%mov %ret %s0)
           (%return)))))
  (let ((r-ok (verify-mem2reg-no-escaped-promotion pre-esc post-esc-good))
        (r-bad (verify-mem2reg-no-escaped-promotion pre-esc post-esc-bad))
        (r-hook (verify-post-pass-invariants 'pass-132-c99-mem2reg post-esc-bad pre-esc)))
    (v2-assert "mem2reg preserves escaped slot (-8)"
               (car r-ok) r-ok)
    (v2-assert "mem2reg rejects promoted escaped slot (direct)"
               (and (not (car r-bad)) (eq? (cadr r-bad) 'mem2reg-escaped-slot-promoted))
               r-bad)
    (v2-assert "mem2reg rejects promoted escaped slot via verify-post-pass-invariants"
               (and (not (car r-hook)) (eq? (cadr r-hook) 'mem2reg-escaped-slot-promoted))
               r-hook)))

(let ((pre-mov-sp
       (v2-make-lir-fn 'fn_esc_mov_sp '()
         '((%store %sp -16 7)
           (%mov %arg0 %sp)
           (%sub %arg0 16)
           (%direct-call ext_take_ptr 16 0 1)
           (%load %ret %sp -16)
           (%return))))
      (post-mov-sp-bad
       (v2-make-lir-fn 'fn_esc_mov_sp '()
         '((%mov %tmp2 7)
           (%mov %arg0 %sp)
           (%sub %arg0 16)
           (%direct-call ext_take_ptr 16 0 1)
           (%mov %ret %tmp2)
           (%return)))))
  (let ((r-bad (verify-mem2reg-no-escaped-promotion pre-mov-sp post-mov-sp-bad)))
    (v2-assert "mem2reg rejects promoted (%mov r %sp; %sub r 16) escaped slot"
               (and (not (car r-bad)) (eq? (cadr r-bad) 'mem2reg-escaped-slot-promoted))
               r-bad)))

(let ((ssa-width-ok
       (v2-make-lir-fn 'fn_ssa_w_ok '()
         '((%block entry ()
             (%load-typed i32 (%reg i32 v0) %sp -8)
             (%jump join ((%reg i32 v0))))
           (%block join ((%reg i32 v1))
             (%mov %ret (%reg i32 v1))
             (%return)))))
      (ssa-width-mismatch
       (v2-make-lir-fn 'fn_ssa_w_bad '()
         '((%block entry ()
             (%load-typed i32 (%reg i32 v0) %sp -8)
             (%jump join ((%reg i32 v0))))
           (%block join ((%reg i64 v1))
             (%mov %ret (%reg i64 v1))
             (%return)))))
      (ssa-class-mismatch
       (v2-make-lir-fn 'fn_ssa_cls_bad '()
         '((%block entry ()
             (%fmov (%freg vf0) %f0)
             (%jump join ((%freg vf0))))
           (%block join ((%reg i64 v1))
             (%mov %ret (%reg i64 v1))
             (%return)))))
      (ssa-float-width-mismatch
       (v2-make-lir-fn 'fn_ssa_fw_bad '()
         '((%block entry ()
             (%load-typed f32 (%reg f32 vf0) %sp -8)
             (%jump join ((%reg f32 vf0))))
           (%block join ((%reg f64 vf1))
             (%fmov %f0 (%reg f64 vf1))
             (%return))))))
  (v2-assert "SSA block-arg width parity passes matching i32 -> i32"
             (car (verify-ssa-dominance-and-phis ssa-width-ok))
             (verify-ssa-dominance-and-phis ssa-width-ok))
  (let ((r1 (verify-ssa-dominance-and-phis ssa-width-mismatch))
        (r2 (verify-ssa-dominance-and-phis ssa-class-mismatch))
        (r3 (verify-ssa-dominance-and-phis ssa-float-width-mismatch)))
    (v2-assert "SSA rejects i32 -> i64 block-arg width mismatch"
               (and (not (car r1)) (eq? (cadr r1) 'ssa-phi-width-mismatch))
               r1)
    (v2-assert "SSA rejects float -> i64 block-arg type-class mismatch"
               (and (not (car r2)) (eq? (cadr r2) 'ssa-phi-width-mismatch))
               r2)
    (v2-assert "SSA rejects f32 -> f64 block-arg width mismatch"
               (and (not (car r3)) (eq? (cadr r3) 'ssa-phi-width-mismatch))
               r3)))

;;; -----------------------------------------------------------------------
;;; Suite 3: Regalloc %store WB Clobber (#989) & C99 abi_info Interference
;;; -----------------------------------------------------------------------
(v2-section "Suite 3: Regalloc WB Clobber & C99 abi_info Interference")

(lir-set-c99-mode! #f)

(let ((pre-wb-ok
       (v2-make-lir-fn 'fn_wb_ok '()
         '((%store %sp -8 %arg0)
           (%store %arg0 -1 %arg1)
           (%load %ret %sp -8)
           (%return))))
      (post-wb-ok
       (v2-make-lir-fn 'fn_wb_ok '()
         '((%mov %tmp2 %arg0)
           (%store %arg0 -1 %arg1)
           (%mov %ret %tmp2)
           (%return))))
      (post-wb-bad-m1
       (v2-make-lir-fn 'fn_wb_ok '()
         '((%mov %arg2 %arg0)
           (%store %arg0 -1 %arg1)
           (%mov %ret %arg2)
           (%return)))))
  (v2-assert "regalloc WB allows callee-saved %tmp2 across (%store %arg0 -1 %arg1)"
             (car (verify-regalloc-equivalence pre-wb-ok post-wb-ok))
             (verify-regalloc-equivalence pre-wb-ok post-wb-ok))
  (let ((r-bad (verify-regalloc-equivalence pre-wb-ok post-wb-bad-m1)))
    (v2-assert "regalloc WB rejects %arg2 live across (%store %arg0 -1 %arg1)"
               (and (not (car r-bad)) (eq? (cadr r-bad) 'regalloc-wb-clobber))
               r-bad)))

(let ((pre-wb-7
       (v2-make-lir-fn 'fn_wb_7 '()
         '((%store %sp -8 %arg0)
           (%store %arg0 7 %arg1)
           (%load %ret %sp -8)
           (%return))))
      (post-wb-7-bad
       (v2-make-lir-fn 'fn_wb_7 '()
         '((%mov %arg2 %arg0)
           (%store %arg0 7 %arg1)
           (%mov %ret %arg2)
           (%return))))
      (pre-wb-sib
       (v2-make-lir-fn 'fn_wb_sib '()
         '((%store %sp -8 %arg0)
           (%store %arg0 (%sib %arg0 %arg1 8 0) %arg1)
           (%load %ret %sp -8)
           (%return))))
      (post-wb-sib-bad
       (v2-make-lir-fn 'fn_wb_sib '()
         '((%mov %ret %arg0)
           (%store %arg0 (%sib %arg0 %arg1 8 0) %arg1)
           (%mov %ret %ret)
           (%return))))
      (pre-wb-rcx
       (v2-make-lir-fn 'fn_wb_rcx '()
         '((%store %sp -8 %arg0)
           (%store %arg0 %arg3 %arg1)
           (%load %ret %sp -8)
           (%return))))
      (post-wb-rcx-bad
       (v2-make-lir-fn 'fn_wb_rcx '()
         '((%mov %ret %arg0)
           (%store %arg0 %arg3 %arg1)
           (%mov %ret %ret)
           (%return)))))
  (let ((r7 (verify-regalloc-equivalence pre-wb-7 post-wb-7-bad))
        (rsib (verify-regalloc-equivalence pre-wb-sib post-wb-sib-bad))
        (rrcx (verify-regalloc-equivalence pre-wb-rcx post-wb-rcx-bad)))
    (v2-assert "regalloc WB rejects %arg2 live across offset 7 store"
               (and (not (car r7)) (eq? (cadr r7) 'regalloc-wb-clobber)) r7)
    (v2-assert "regalloc WB rejects %ret live across (%sib ...) store"
               (and (not (car rsib)) (eq? (cadr rsib) 'regalloc-wb-clobber)) rsib)
    (v2-assert "regalloc WB rejects %ret live across %arg3/%rcx indexed store"
               (and (not (car rrcx)) (eq? (cadr rrcx) 'regalloc-wb-clobber)) rrcx)))

(let ((pre-abi-gpr
       (v2-make-lir-fn 'fn_abi_gpr '()
         '((%store %sp -8 42)
           (%direct-call ext_f 16 0 1)
           (%return))))
      (post-abi-gpr-bad
       (v2-make-lir-fn 'fn_abi_gpr '()
         '((%mov %arg0 42)
           (%direct-call ext_f 16 0 1)
           (%return))))
      (post-abi-gpr-ok
       (v2-make-lir-fn 'fn_abi_gpr '()
         '((%mov %tmp2 42)
           (%direct-call ext_f 16 0 1)
           (%return))))
      (pre-abi-xmm
       (v2-make-lir-fn 'fn_abi_xmm '()
         '((%store-typed f64 %sp -8 %f1)
           (%direct-call ext_d 16 0 32)
           (%return))))
      (post-abi-xmm-bad
       (v2-make-lir-fn 'fn_abi_xmm '()
         '((%fmov %f0 %f1)
           (%direct-call ext_d 16 0 32)
           (%return)))))
  (let ((rg-ok (verify-regalloc-equivalence pre-abi-gpr post-abi-gpr-ok))
        (rg-bad (verify-regalloc-equivalence pre-abi-gpr post-abi-gpr-bad))
        (rx-bad (verify-regalloc-equivalence pre-abi-xmm post-abi-xmm-bad)))
    (v2-assert "regalloc abi_info allows non-arg %tmp2 across GPR argc=1 call"
               (car rg-ok) rg-ok)
    (v2-assert "regalloc abi_info rejects promoted %arg0 colliding with GPR argc=1"
               (and (not (car rg-bad)) (eq? (cadr rg-bad) 'regalloc-abi-arg-clobber)) rg-bad)
    (v2-assert "regalloc abi_info rejects promoted %f0 colliding with XMM fargc=1"
               (and (not (car rx-bad)) (eq? (cadr rx-bad) 'regalloc-abi-arg-clobber)) rx-bad)))

;;; -----------------------------------------------------------------------
;;; Suite 4: Safepoint Stackmaps for %c-call (cb-sync . sp-lbl) (#1306)
;;; -----------------------------------------------------------------------
(v2-section "Suite 4: Safepoint Stackmaps for %c-call cb-sync")

(let ((sm-ok-sym
       (v2-make-lir-fn-with-stackmaps 'fn_cb_sym '()
         '((%store %sp -8 %arg0)
           (%c-call ext_cb 16 0 (cb-sync . .L_cb_sp_1))
           (%load %ret %sp -8)
           (%return))
         '((.L_cb_sp_1 16 2))))
      (sm-ok-str
       (v2-make-lir-fn-with-stackmaps 'fn_cb_str '()
         '((%store %sp -8 %arg0)
           (%c-call ext_cb 16 0 (cb-sync . ".L_cb_sp_2"))
           (%load %ret %sp -8)
           (%return))
         '((.L_cb_sp_2 16 2))))
      (sm-missing-lbl
       (v2-make-lir-fn-with-stackmaps 'fn_cb_nolbl '()
         '((%store %sp -8 %arg0)
           (%c-call ext_cb 16 0 (cb-sync . .L_cb_missing))
           (%load %ret %sp -8)
           (%return))
         '()))
      (sm-missing-root
       (v2-make-lir-fn-with-stackmaps 'fn_cb_noroot '()
         '((%store %sp -8 %arg0)
           (%c-call ext_cb 16 0 (cb-sync . .L_cb_sp_bad))
           (%load %ret %sp -8)
           (%return))
         '((.L_cb_sp_bad 16 0))))
      (sm-malformed
       (v2-make-lir-fn-with-stackmaps 'fn_cb_malformed '()
         '((%store %sp -8 %arg0)
           (%c-call ext_cb 16 0 (cb-sync . ""))
           (%load %ret %sp -8)
           (%return))
         '())))
  (v2-assert "cb-sync stackmap passes valid symbol label covering slot -8"
             (car (verify-safepoint-stackmaps sm-ok-sym))
             (verify-safepoint-stackmaps sm-ok-sym))
  (v2-assert "cb-sync stackmap passes valid string label covering slot -8"
             (car (verify-safepoint-stackmaps sm-ok-str))
             (verify-safepoint-stackmaps sm-ok-str))
  (let ((r1 (verify-safepoint-stackmaps sm-missing-lbl))
        (r2 (verify-safepoint-stackmaps sm-missing-root))
        (r3 (verify-safepoint-stackmaps sm-malformed)))
    (v2-assert "cb-sync rejects missing stackmap label"
               (and (not (car r1)) (eq? (cadr r1) 'stackmap-label-missing)) r1)
    (v2-assert "cb-sync rejects missing live managed root bit"
               (and (not (car r2)) (eq? (cadr r2) 'stackmap-missing-live-root)) r2)
    (v2-assert "cb-sync rejects empty malformed label (fail-closed)"
               (and (not (car r3)) (eq? (cadr r3) 'stackmap-label-missing)) r3)))

;;; -----------------------------------------------------------------------
;;; Suite 5: Opt-in Real-Pass -> Axiom Auto-Verification Bridge
;;; -----------------------------------------------------------------------
(v2-section "Suite 5: Real-Pass -> Axiom Auto-Verification Bridge")

(v2-assert "peephole trace bridge is disabled by default"
           (not (peephole-trace-enabled?))
           (peephole-trace-enabled?))

(peephole-trace-reset!)
(let ((tiny-ir (v2-make-lir-fn 'fn_trace_off '()
                 '((%mov %ret 10)
                   (%add %ret 0)
                   (%return)))))
  (lir-peephole-fold-consts-in-ir tiny-ir)
  (v2-assert "disabled trace bridge records 0 entries"
             (= (peephole-trace-count) 0)
             (peephole-trace-count)))

;; CWE-400 cap enforcement
(peephole-trace-reset!)
(peephole-trace-set-cap! 3)
(peephole-trace-enable!)
(peephole-trace-record! 'cap-test '((%mov %ret 1)) '((%mov %ret 2)))
(peephole-trace-record! 'cap-test '((%mov %ret 2)) '((%mov %ret 3)))
(peephole-trace-record! 'cap-test '((%mov %ret 3)) '((%mov %ret 4)))
(peephole-trace-record! 'cap-test '((%mov %ret 4)) '((%mov %ret 5)))
(v2-assert "CWE-400 trace bridge cap stops capture at 3"
           (= (peephole-trace-count) 3)
           (peephole-trace-count))
(peephole-trace-set-cap! 256)
(peephole-trace-reset!)

;; Real pass capture across 133 / 133d / 143 / 143c
(let ((real-lir
       (v2-make-lir-fn 'fn_real_peep '()
         '((%mov %ret %arg0)
           (%add %ret 0)
           (%xor %arg1 %arg1)
           (%sub %ret 0)
           (%return))))
      (real-ext-body
       '((%zext i32 %ret %arg0)
         (%store-typed i16 %sp -8 %ret)
         (%return)))
      (real-x86-prog
       '((%asm-function fn_x86_peep
           (body
             (mov rax 0)
             (cmp rdi 0)
             (ret)))))
      (real-x86-shift
       '((mov rcx rdi)
         (shr rcx 8)
         (movzx eax cl)
         (shl rax 4)
         (ret)))
      (real-x86-copy-alu
       '((mov rcx rdi)
         (shl rcx 3)
         (add rax rcx)
         (ret))))
  (lir-set-c99-mode! #t)
  (let ((prev-mode (car *backend-gc-mode*)))
    (set-car! *backend-gc-mode* 'c-tu)
    (lir-peephole-fold-consts-in-ir real-lir)
    (lir-peephole-window-pass real-lir)
    (lir-elim-dead-ext-before-store real-ext-body)
    (optimize-x86-peephole real-x86-prog)
    (x86-fold-shift-copy-alu-insts real-x86-copy-alu)
    (x86-fuse-bitfield-shift-insts real-x86-shift)
    ;; Also compile a real C99 function through O2 + x86-64 codegen/peephole
    (let* ((c-src "int v2_bridge_fn(int x, int y) { int z = x + 0; int w = (y << 2) >> 1; return z + w - 0; }")
           (c-lir (c99-compile-string-to-lir c-src "<v2_bridge_c99>" '((opt-level . 2)))))
      (if (and (pair? c-lir) (eq? (car c-lir) '%lir-program))
          (let ((c-opt (lir-peephole-optimize c-lir)))
            (v2-assert "real C99 O2 LIR compiled cleanly under trace bridge"
                       (and (pair? c-opt) (eq? (car c-opt) '%lir-program))
                       'ok))))
    (set-car! *backend-gc-mode* prev-mode))
  (lir-set-c99-mode! #f))

(peephole-trace-disable!)

(let ((entries (peephole-trace-entries)))
  (v2-assert "real passes captured >= 1 rewrite fragment"
             (>= (length entries) 1)
             (length entries))
  (let ((report (verify-peephole-trace-bridge! entries)))
    (v2-assert "all captured real-pass rewrites pass Axiom 3-stage bridge (0 unsound)"
               (car report)
               report)))

;; Fault-injection tests for all 3 Axiom bridge stages
(let ((bad-s1 (verify-peephole-trace-entry
               '(inj-s1 ((add rax 0)) ((add rax 1)) ())))
      (bad-s1-flags (verify-peephole-trace-entry
                     '(inj-s1-flags ((cmp rax 0)) ((nop)) ())))
      (bad-s2-oob (verify-peephole-trace-entry
                   '(inj-s2-oob ((%mov %ret 0)) ((%store %rsp -16 %ret)) ())))
      (bad-s2-managed (verify-peephole-trace-entry
                       '(inj-s2-managed ((%mov %ret 0)) ((%alloc %ret 16)) ())))
      (bad-s3-bv (verify-peephole-trace-entry
                  '(inj-s3-bv ((%bit-and %ret 255)) ((%bit-and %ret 127)) ()))))
  (v2-assert "Stage 1 (verify-peephole-rule-w) catches unsound add 0 -> add 1"
             (and (eq? (car bad-s1) 'unsound)
                  (eq? (list-ref bad-s1 4) 'stage1-exhaustive))
             bad-s1)
  (v2-assert "Stage 1 catches unsound flags-dropping cmp 0 -> nop"
             (and (eq? (car bad-s1-flags) 'unsound)
                  (eq? (list-ref bad-s1-flags 4) 'stage1-exhaustive))
             bad-s1-flags)
  (v2-assert "Stage 2 (AXIOM-SEC-001) catches OOB stack write (%store %rsp -16 %ret)"
             (and (eq? (car bad-s2-oob) 'unsound)
                  (eq? (list-ref bad-s2-oob 4) 'stage2-security-check))
             bad-s2-oob)
  (v2-assert "Stage 2 (AXIOM-SEC-002) catches managed opcode (%alloc %ret 16)"
             (and (eq? (car bad-s2-managed) 'unsound)
                  (eq? (list-ref bad-s2-managed 4) 'stage2-security-check))
             bad-s2-managed)
  (v2-assert "Stage 3 (bv_solver 64-bit) catches unsound bitmask rewrite"
             (and (eq? (car bad-s3-bv) 'unsound)
                  (eq? (list-ref bad-s3-bv 4) 'stage3-bv64-solver))
             bad-s3-bv))

;;; -----------------------------------------------------------------------
;;; Suite 6: --verify-each-pass-vm=8 Corpus & Fault Localization
;;; -----------------------------------------------------------------------
(v2-section "Suite 6: --verify-each-pass-vm=8 Corpus & Fault Isolation")

(enable-verify-each-pass-vm! 8)
(let ((scheme-corpus-lir
       '(%lir-program
         (strings ())
         (stackmaps ())
         (%lir-functions
          (%lir-function .v2_calc (%arg0 %arg1)
            (frame-size 16)
            (body
             (%mov %ret %arg0)
             (%add %ret %arg1)
             (%add %ret 0)
             (%sub %ret 3)
             (%return %ret))))
         (%lir-main
          (frame-size 0)
          (body
           (%mov %arg0 10)
           (%mov %arg1 5)
           (%direct-call .v2_calc 0 0)
           (%return %ret)))))
      (broken-lir
       '(%lir-program
         (strings ())
         (stackmaps ())
         (%lir-functions
          (%lir-function .v2_calc (%arg0 %arg1)
            (frame-size 16)
            (body
             (%mov %ret %arg0)
             (%add %ret 999)
             (%return %ret))))
         (%lir-main
          (frame-size 0)
          (body
           (%mov %arg0 10)
           (%mov %arg1 5)
           (%direct-call .v2_calc 0 0)
           (%return %ret)))))
      (c99-corpus-lir
       (c99-compile-string-to-lir
        "int v2_tv_sum(int a, int b) { int t = a + b; return t + 0; } int main(void) { return v2_tv_sum(7, 5); }"
        "<v2_tv_c99>"
        '((opt-level . 0)))))
  (let ((ok-tv (pass-vm-tv-verify-step! 'pass-133a-lir-const-fold
                                        scheme-corpus-lir
                                        (lir-peephole-fold-consts-in-ir scheme-corpus-lir))))
    (v2-assert "pass-vm-tv=8 passes Scheme Core LIR const-fold corpus"
               (eq? ok-tv #t)
               ok-tv))
  (let ((c99-opt (lir-peephole-fold-consts-in-ir c99-corpus-lir)))
    (v2-assert "pass-vm-tv=8 passes C99-lowered LIR const-fold corpus"
               (eq? (pass-vm-tv-verify-step! 'pass-133a-lir-const-fold c99-corpus-lir c99-opt) #t)
               'ok))
  (let ((orig-abort (car *compiler-abort-on-error*))
        (orig-suppress (car *compiler-suppress-diagnostics*)))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (let* ((vecs (lir-vm-generate-tv-vectors 8))
           (err (lir-vm-verify-entry-vectors! 'pass-fault-injected-bad
                                              scheme-corpus-lir
                                              broken-lir
                                              '%main
                                              vecs
                                              100000)))
      (set-car! *compiler-abort-on-error* orig-abort)
      (set-car! *compiler-suppress-diagnostics* orig-suppress)
      (v2-assert "pass-vm-tv=8 isolates fault-injected offending pass ID"
                 (and (pair? err)
                      (eq? (car err) 'pass-fault-injected-bad)
                      (eq? (list-ref err 3) 'return-value-mismatch))
                 err))))
(disable-verify-each-pass-vm!)

(display "\n-------------------------------------------------------------------\n")
(display " IR Verify V2 Summary: ")
(display (car *v2-pass-count*))
(display " passed, ")
(display (car *v2-fail-count*))
(display " failed\n")
(display "-------------------------------------------------------------------\n")
(if (> (car *v2-fail-count*) 0)
    (exit 1))
