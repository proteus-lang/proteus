;;; =======================================================================
;;; Optimization Phase O5 Verification Suite (Issue #1301)
;;; Covers:
;;;   Group 1: Adaptive Chaitin-Briggs Graph Coloring (133c2_regalloc_coloring.scm)
;;;            - Disjoint-phase multi-slot register sharing & spill reduction
;;;            - Conservative Briggs/George move coalescing
;;;            - Loop-depth weighted spill priority
;;;            - #1294 verify-regalloc-equivalence & verify-safepoint-stackmaps
;;;            - CWE-400 budget fallbacks (max-vregs, max-edges) & -O1 dispatch
;;;   Group 2: Basic-Block DAG Instruction Scheduler (143e_x86_sched.scm)
;;;            - Load-to-use latency hiding
;;;            - Fail-Closed CWE-362 barrier negative tests:
;;;              RFLAGS/CF, %raw-asm/%inline-asm, unproved memory aliasing,
;;;              %safepoint-poll/call/push/pop/rsp-write/idiv
;;;            - Disjoint same-base stack reordering, %loc preservation, CWE-400 cap
;;;            - Reusable DAG core on AArch64 descriptor (153_backend_aarch64_peephole.scm)
;;;   Group 3: Declarative Picopass Peephole Migration & Zero-Z3 Axiom Closure
;;;            - x86-peephole-c99-picopass rules (Rules 21..32)
;;;            - Negative live-flags & 32-bit zero-ext safety guards
;;;            - verify-all-registered-peephole-rules-axiom (Zero-Z3 W4/W8/BV64)
;;;            - Stage-3 *peephole-trace-bridge* strict verification
;;;   Group 4: Pass Manager Registration & Disable-Pass Controls
;;; =======================================================================

(test-begin "Optimization Phase O5: Graph Coloring, DAG Scheduling & Declarative Peepholes (#1301)")

(define (%o5-count-sp-accesses insts)
  (let loop ((xs insts) (cnt 0))
    (if (null? xs)
        cnt
        (let ((inst (car xs)))
          (loop (cdr xs)
                (if (and (pair? inst)
                         (or (and (memq (car inst) '(%load %store))
                                  (= (length inst) 4)
                                  (or (eq? (cadr inst) '%sp) (eq? (caddr inst) '%sp)))
                             (and (memq (car inst) '(%load-typed %store-typed))
                                  (= (length inst) 5)
                                  (or (eq? (caddr inst) '%sp) (eq? (cadddr inst) '%sp)))))
                    (+ cnt 1)
                    cnt))))))

(define (%o5-index-of target lst)
  (let loop ((xs lst) (i 0))
    (cond
      ((null? xs) #f)
      ((equal? (car xs) target) i)
      (else (loop (cdr xs) (+ i 1))))))

;;; =======================================================================
;;; Group 1: Adaptive Chaitin-Briggs Graph Coloring Register Allocator
;;; =======================================================================
(display "\n--- Group 1: Adaptive Chaitin-Briggs Graph Coloring (#1301) ---\n")

;; 1.1 Pure Chaitin-Briggs solver: 4-node diamond with 2-color palette + move coalescing
(let* ((weights (vector 10 10 10 10))
       (forbid  (vector 0 0 0 0))
       (pal     '((%arg4 . 1) (%arg5 . 2)))
       (pals    (vector pal pal pal pal))
       (classes (vector 'gpr 'gpr 'gpr 'gpr))
       ;; 0--1, 1--2, 2--3 (path of length 4; 0 and 2 do not interfere, move-linked!)
       (adj     (vector '(1) '(0 2) '(1 3) '(2)))
       (moves   '((0 . 2) (1 . 3)))
       (sol     (lir-coloring-solve-graph 4 weights forbid pals classes adj moves 4 1024))
       (cvec    (car sol))
       (coal    (cadr sol))
       (colored (caddr sol))
       (spilled (cadddr sol)))
  (assert-equal "1.1a Chaitin-Briggs colors all 4 nodes with K=2" 4 colored)
  (assert-equal "1.1b Zero spills on 2-colorable path graph" 0 spilled)
  (assert-true  "1.1c Conservative Briggs/George coalesced move-linked nodes" (>= coal 1))
  (assert-equal "1.1d Coalesced pair (0,2) shares identical physical reg"
                (car (vector-ref cvec 0)) (car (vector-ref cvec 2)))
  (assert-true  "1.1e Interfering neighbors (0,1) have distinct colors"
                (not (eq? (car (vector-ref cvec 0)) (car (vector-ref cvec 1))))))

;; 1.2 Loop-depth weighted spill priority: K=1, 2 interfering nodes -> high-weight wins!
(let* ((weights (vector 5 1000))
       (forbid  (vector 0 0))
       (pal     '((%arg4 . 1)))
       (pals    (vector pal pal))
       (classes (vector 'gpr 'gpr))
       (adj     (vector '(1) '(0)))
       (sol     (lir-coloring-solve-graph 2 weights forbid pals classes adj '() 4 256))
       (cvec    (car sol)))
  (assert-equal "1.2a High-weight inner-loop node (1) receives the sole register"
                '%arg4 (car (vector-ref cvec 1)))
  (assert-equal "1.2b Low-weight outer node (0) takes the spill"
                #f (vector-ref cvec 0)))

;; 1.3 Disjoint-phase multi-slot register sharing across calls + spill reduction vs Linear Scan
;; Construct a C99 LIR body with 2 disjoint sequential call-spanning phases (4 slots each = 8 slots total),
;; each accessed inside its own loop (total 18 stack accesses pre-regalloc).
;; Graph Coloring shares 4 callee-saved regs across BOTH disjoint phases (4 saves + 4 restores = 8 total
;; stack accesses, 0 loop spills, 8/8 slots colored!), strictly cutting spills vs pre (18) & Linear Scan!
(let ((prev-c99 (car *lir-c99-mode*)))
  (dynamic-wind
    (lambda () (lir-set-c99-mode! #t))
    (lambda ()
      (let* ((body-phases
              '(;; Phase 1 loop: 4 live slots (-24..-48) across call
                (%store %sp -24 %arg0)
                (%store %sp -32 %arg1)
                (%store %sp -40 %arg2)
                (%store %sp -48 %arg3)
                (%label .L_p1)
                (%c-call "helper" 0 #f 0)
                (%load %tmp0 %sp -24)
                (%load %tmp1 %sp -32)
                (%add %tmp0 %tmp1)
                (%store %sp -24 %tmp0)
                (%load %tmp1 %sp -40)
                (%add %tmp0 %tmp1)
                (%load %tmp1 %sp -48)
                (%add %tmp0 %tmp1)
                (%cmp %tmp0 0)
                (%jump-cond jne .L_p1)
                ;; Phase 2 loop: 4 fresh live slots (-56..-80) across second call (disjoint from -24..-48!)
                (%store %sp -56 %tmp0)
                (%store %sp -64 %ret)
                (%store %sp -72 %tmp0)
                (%store %sp -80 %ret)
                (%label .L_p2)
                (%c-call "helper" 0 #f 0)
                (%load %ret %sp -56)
                (%load %tmp0 %sp -64)
                (%add %ret %tmp0)
                (%store %sp -56 %ret)
                (%load %tmp0 %sp -72)
                (%add %ret %tmp0)
                (%load %tmp0 %sp -80)
                (%add %ret %tmp0)
                (%cmp %ret 0)
                (%jump-cond jne .L_p2)
                (%return)))
             (pre-prog (list '%lir-program
                             (list '%functions
                                   (list (list '%func 'test_phases '() body-phases)))))
             (_reset (lir-coloring-reset-stats!))
             (u (lir-regalloc-collect-unsafe-ivs-with-mode body-phases #t))
             (ls-body (lir-regalloc-global-callfree body-phases u))
             (gc-body (lir-regalloc-graph-color body-phases u))
             (gc-clean (if (pair? gc-body) (lir-regalloc-cleanup-movs gc-body) body-phases))
             (post-prog (list '%lir-program
                              (list '%functions
                                    (list (list '%func 'test_phases '() gc-clean)))))
             (sp-pre (%o5-count-sp-accesses body-phases))
             (sp-ls  (%o5-count-sp-accesses ls-body))
             (sp-gc  (%o5-count-sp-accesses gc-clean))
             (eq-res (verify-regalloc-equivalence pre-prog post-prog))
             (stats  (lir-coloring-stats)))
        (assert-true  "1.3a Graph Coloring returns transformed body (not 'fallback)" (pair? gc-body))
        (assert-true  "1.3b Graph Coloring cuts stack accesses (>50% vs pre and <= Linear Scan)"
                      (and (< sp-gc (quotient sp-pre 2)) (<= sp-gc sp-ls)))
        (assert-equal "1.3c All 8 call-spanning slots colored via callee-saved sharing (4 regs <= 6)"
                      8 (cdr (assq 'slots-colored stats)))
        (assert-equal "1.3d #1294 verify-regalloc-equivalence 100% PASS on multi-phase coloring"
                      #t (car eq-res)))

      ;; 1.4 Slot-to-slot copy coalescing + 10-XMM float register coloring (exceeds Linear Scan's 6-XMM pool!)
      (let* ((body-f64
              '((%store-typed f64 %sp -8 %f0)
                (%store-typed f64 %sp -16 %f1)
                (%store-typed f64 %sp -24 %f0)
                (%store-typed f64 %sp -32 %f1)
                (%store-typed f64 %sp -40 %f0)
                (%store-typed f64 %sp -48 %f1)
                (%store-typed f64 %sp -56 %f0)
                (%store-typed f64 %sp -64 %f1)
                (%load-typed f64 %f0 %sp -8)
                (%load-typed f64 %f1 %sp -16)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -24)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -32)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -40)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -48)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -56)
                (%fadd %f0 %f1)
                (%load-typed f64 %f1 %sp -64)
                (%fadd %f0 %f1)
                (%return)))
             (u (lir-regalloc-collect-unsafe-ivs-with-mode body-f64 #t))
             (ls-body (lir-regalloc-global-callfree body-f64 u))
             (gc-body (lir-regalloc-graph-color body-f64 u))
             (sp-ls (%o5-count-sp-accesses ls-body))
             (sp-gc (%o5-count-sp-accesses gc-body))
             (pre-p (list '%lir-program (list '%functions (list (list '%func 'f64_8 '() body-f64)))))
             (post-p (list '%lir-program (list '%functions (list (list '%func 'f64_8 '() gc-body)))))
             (eq-res (verify-regalloc-equivalence pre-p post-p)))
        (assert-true  "1.4a Graph Coloring strictly reduces spills vs Linear Scan on 8 live f64 slots"
                      (< sp-gc sp-ls))
        (assert-equal "1.4b Graph Coloring achieves ZERO stack spills on 8 live f64 slots"
                      0 sp-gc)
        (assert-equal "1.4c #1294 verify-regalloc-equivalence PASS on f64 coloring"
                      #t (car eq-res))))
    (lambda () (lir-set-c99-mode! prev-c99))))

;; 1.5 #1294 verify-safepoint-stackmaps PASS on managed LIR with %safepoint
(let* ((sp-body
        '((%store %sp -8 %arg0)
          (%store %sp -16 %arg1)
          (%load %ret %sp -16)
          (%add %ret 4)
          (%safepoint sp_o5_0)
          (%load %tmp0 %sp -8)
          (%add %ret %tmp0)
          (%return)))
       (sp-prog
        (list '%lir-program
              '(stackmaps ((sp_o5_0 16 3)))
              (list '%functions
                    (list (list '%func 'managed_sp '() sp-body)))))
       (opt-prog (lir-pass-133c2-regalloc-coloring sp-prog))
       (sm-res (verify-safepoint-stackmaps opt-prog))
       (eq-res (verify-regalloc-equivalence sp-prog opt-prog)))
  (assert-equal "1.5a #1294 verify-safepoint-stackmaps 100% PASS after Graph Coloring"
                #t (car sm-res))
  (assert-equal "1.5b #1294 verify-regalloc-equivalence 100% PASS on safepoint function"
                #t (car eq-res)))

;; 1.6 CWE-400 budget cutoff fallback & -O1 adaptive Linear Scan dispatch
(let ((saved-max-v (lir-coloring-max-vregs))
      (saved-max-e (lir-coloring-max-edges))
      (saved-opt   (pipeline-opt-level))
      (saved-c99   (car *lir-c99-mode*))
      (body-4
       '((%store %sp -8 %arg0)
         (%store %sp -16 %arg1)
         (%store %sp -24 %arg2)
         (%store %sp -32 %arg3)
         (%load %ret %sp -8)
         (%load %tmp0 %sp -16)
         (%add %ret %tmp0)
         (%load %tmp0 %sp -24)
         (%add %ret %tmp0)
         (%load %tmp0 %sp -32)
         (%add %ret %tmp0)
         (%return))))
  (dynamic-wind
    (lambda () (lir-set-c99-mode! #t))
    (lambda ()
      (let ((u (lir-regalloc-collect-unsafe-ivs-with-mode body-4 #t)))
        ;; Max-vregs budget exceeded -> 'fallback
        (lir-coloring-reset-stats!)
        (set-lir-coloring-max-vregs! 2)
        (assert-equal "1.6a CWE-400 max-vregs overflow returns 'fallback"
                      'fallback (lir-regalloc-graph-color body-4 u))
        (assert-true  "1.6b CWE-400 budget-cutoffs counter incremented"
                      (>= (cdr (assq 'budget-cutoffs (lir-coloring-stats))) 1))
        ;; Max-edges budget exceeded -> 'fallback
        (set-lir-coloring-max-vregs! 128)
        (set-lir-coloring-max-edges! 1)
        (assert-equal "1.6c CWE-400 max-edges overflow returns 'fallback"
                      'fallback (lir-regalloc-graph-color body-4 u))
        ;; -O1 dispatches to Linear Scan (not Graph Coloring)
        (set-lir-coloring-max-edges! 2048)
        (lir-coloring-reset-stats!)
        (set-pipeline-opt-level! 1)
        (let ((r-o1 (lir-regalloc-adaptive-global body-4 u)))
          (assert-true  "1.6d -O1 adaptive dispatch returns valid body" (pair? r-o1))
          (assert-equal "1.6e -O1 records 0 functions-colored and >=1 linear-scan-fallbacks"
                        (list 0 1)
                        (list (cdr (assq 'functions-colored (lir-coloring-stats)))
                              (cdr (assq 'linear-scan-fallbacks (lir-coloring-stats))))))))
    (lambda ()
      (set-lir-coloring-max-vregs! saved-max-v)
      (set-lir-coloring-max-edges! saved-max-e)
      (set-pipeline-opt-level! saved-opt)
      (lir-set-c99-mode! saved-c99))))

;;; =======================================================================
;;; Group 2: Basic-Block DAG Instruction Scheduler (143e_x86_sched.scm)
;;; =======================================================================
(display "\n--- Group 2: Basic-Block DAG Instruction Scheduler (#1301) ---\n")

;; 2.1 Latency hiding: two independent load-use chains hoist both loads first
(let* ((_rst (x86-dag-sched-reset-stats!))
       (insts '((mov rax (%disp 0 rdi))
                (lea r8 (%disp 1 rax))
                (mov rcx (%disp 0 rsi))
                (imul rcx 3)
                (ret)))
       (sched (x86-dag-schedule-insts insts))
       (idx-ld1 (%o5-index-of '(mov rax (%disp 0 rdi)) sched))
       (idx-ld2 (%o5-index-of '(mov rcx (%disp 0 rsi)) sched))
       (idx-use1 (%o5-index-of '(lea r8 (%disp 1 rax)) sched))
       (idx-use2 (%o5-index-of '(imul rcx 3) sched))
       (idx-ret (%o5-index-of '(ret) sched)))
  (assert-equal "2.1a Scheduled length preserved (exact permutation)" (length insts) (length sched))
  (assert-true  "2.1b Both high-latency loads scheduled before both dependent ALU ops"
                (and (< idx-ld1 idx-use1)
                     (< idx-ld2 idx-use2)
                     (< idx-ld2 idx-use1)))
  (assert-equal "2.1c ret stays anchored at end" 4 idx-ret)
  (assert-true  "2.1d Stats record >= 1 reordered instruction"
                (> (cdr (assq 'insts-reordered (x86-dag-sched-stats))) 0)))

;; 2.2 Negative Barrier Test: RFLAGS & CF preservation (CWE-362)
(let* ((rflags-seq '((add rax rbx)
                     (cmp rcx rdx)
                     (jcc je .L_eq)))
       (cf-seq     '((add rax 1)
                     (inc rbx)
                     (jcc jb .L_carry)))
       (s-rf (x86-dag-schedule-insts rflags-seq))
       (s-cf (x86-dag-schedule-insts cf-seq)))
  (assert-equal "2.2a RFLAGS WAW/RAW order preserved before jcc (cmp stays right before jcc)"
                rflags-seq s-rf)
  (assert-equal "2.2b inc preserves CF dependency on preceding add (never reordered)"
                cf-seq s-cf))

;; 2.3 Negative Barrier Test: %raw-asm / %inline-asm / mfence / atomics Fail-Closed (CWE-362)
(let* ((asm-seq '((mov rax (%disp 0 rdi))
                  (%raw-asm "    mfence")
                  (mov rcx (%disp 8 rdi))
                  (imul rcx 5)
                  (ret)))
       (inline-seq '((mov rax (%disp 0 rdi))
                     (%raw-asm "    /* inline asm */ lock xadd qword ptr [rdi], rbx")
                     (mov rcx (%disp 0 rsi))
                     (imul rcx 7)
                     (ret)))
       (s-asm (x86-dag-schedule-insts asm-seq))
       (s-inl (x86-dag-schedule-insts inline-seq)))
  (assert-equal "2.3a No instruction crosses %raw-asm mfence barrier"
                asm-seq s-asm)
  (assert-equal "2.3b No instruction crosses %raw-asm inline-asm/lock barrier"
                inline-seq s-inl))

;; 2.4 Negative Barrier Test: Unproved Memory Aliasing vs Disjoint Constant Stack Slots (CWE-362)
(let* ((alias-diff-base '((mov (%disp 0 rdi) rax)
                          (mov rcx (%disp 0 rsi))
                          (imul rcx 3)
                          (ret)))
       (alias-overlap   '((mov (%disp 0 rdi) rax)
                          (mov rcx (%disp 4 rdi))
                          (imul rcx 3)
                          (ret)))
       (disjoint-stack  '((mov (%disp 8 rsp) rax)
                          (mov rcx (%disp 24 rsp))
                          (imul rcx 3)
                          (ret)))
       (s-diff (x86-dag-schedule-insts alias-diff-base))
       (s-ovlp (x86-dag-schedule-insts alias-overlap))
       (s-disj (x86-dag-schedule-insts disjoint-stack)))
  (assert-equal "2.4a Unproved [rdi] store vs [rsi] load NEVER reordered (CWE-362 Fail-Closed)"
                alias-diff-base s-diff)
  (assert-equal "2.4b Overlapping [rdi+0] store vs [rdi+4] load NEVER reordered"
                alias-overlap s-ovlp)
  (assert-true  "2.4c Provably disjoint [rsp+24] load hoists past [rsp+8] store to hide latency"
                (< (%o5-index-of '(mov rcx (%disp 24 rsp)) s-disj)
                   (%o5-index-of '(mov (%disp 8 rsp) rax) s-disj))))

;; 2.5 Negative Barrier Test: %safepoint-poll, call, push/pop, rsp-write, idiv (CWE-362)
(let* ((sp-seq '((mov rax (%disp 0 rdi))
                 (%safepoint-poll sp_0)
                 (mov rcx (%disp 0 rsi))
                 (imul rcx 3)
                 (ret)))
       (call-seq '((mov rax (%disp 0 rdi))
                   (call helper_fn)
                   (mov rcx (%disp 0 rsi))
                   (imul rcx 3)
                   (ret)))
       (rsp-seq '((mov rax (%disp 0 rdi))
                  (sub rsp 16)
                  (mov rcx (%disp 0 rsp))
                  (imul rcx 3)
                  (ret)))
       (div-seq '((mov rax (%disp 0 rdi))
                  (idiv r8)
                  (mov rcx (%disp 0 rsi))
                  (imul rcx 3)
                  (ret))))
  (assert-equal "2.5a No instruction crosses %safepoint-poll barrier" sp-seq (x86-dag-schedule-insts sp-seq))
  (assert-equal "2.5b No instruction crosses call barrier" call-seq (x86-dag-schedule-insts call-seq))
  (assert-equal "2.5c No instruction crosses rsp-modifying sub barrier" rsp-seq (x86-dag-schedule-insts rsp-seq))
  (assert-equal "2.5d No instruction crosses trapping idiv barrier" div-seq (x86-dag-schedule-insts div-seq)))

;; 2.6 %loc bundling preservation & CWE-400 max-region budget cutoff
(let* ((loc-seq '((%loc 1 10 1)
                  (mov rax (%disp 0 rdi))
                  (%loc 1 11 1)
                  (lea r8 (%disp 1 rax))
                  (%loc 1 12 1)
                  (mov rcx (%disp 0 rsi))
                  (%loc 1 13 1)
                  (imul rcx 3)
                  (ret)))
       (s-loc (x86-dag-schedule-insts loc-seq))
       (saved-mr (x86-dag-sched-max-region)))
  (assert-equal "2.6a All %loc annotations preserved 1:1 through scheduling"
                (length loc-seq) (length s-loc))
  (assert-true  "2.6b %loc 1 12 1 stays immediately before (mov rcx (%disp 0 rsi))"
                (= (+ (%o5-index-of '(%loc 1 12 1) s-loc) 1)
                   (%o5-index-of '(mov rcx (%disp 0 rsi)) s-loc)))
  (dynamic-wind
    (lambda () (set-x86-dag-sched-max-region! 2) (x86-dag-sched-reset-stats!))
    (lambda ()
      (let ((s-cap (x86-dag-schedule-insts '((mov rax (%disp 0 rdi))
                                             (lea r8 (%disp 1 rax))
                                             (mov rcx (%disp 0 rsi))
                                             (imul rcx 3)))))
        (assert-equal "2.6c Region > max-region passes through untouched (CWE-400)"
                      '((mov rax (%disp 0 rdi)) (lea r8 (%disp 1 rax)) (mov rcx (%disp 0 rsi)) (imul rcx 3))
                      s-cap)
        (assert-true  "2.6d CWE-400 scheduler budget-cutoffs counter incremented"
                      (>= (cdr (assq 'budget-cutoffs (x86-dag-sched-stats))) 1))))
    (lambda () (set-x86-dag-sched-max-region! saved-mr))))

;; 2.7 Shared target-agnostic DAG core on AArch64 descriptor (153_backend_aarch64_peephole.scm)
(let* ((arm-desc (aarch64-sched-make-descriptor))
       (arm-seq  '((ldr x0 (%mem x1 0))
                   (add x2 x0 1)
                   (ldr x3 (%mem x4 0))
                   (mul x5 x3 x6)
                   (ret)))
       (arm-bar  '((ldr x0 (%mem x1 0))
                   (dmb ish)
                   (ldr x3 (%mem x4 0))
                   (mul x5 x3 x6)
                   (ret)))
       (arm-s    (backend-dag-schedule-insts-with-desc arm-seq arm-desc 128 2))
       (arm-bs   (backend-dag-schedule-insts-with-desc arm-bar arm-desc 128 2)))
  (assert-true  "2.7a Shared DAG core schedules AArch64 loads ahead of dependent ALU"
                (< (%o5-index-of '(ldr x3 (%mem x4 0)) arm-s)
                   (%o5-index-of '(add x2 x0 1) arm-s)))
  (assert-equal "2.7b Shared DAG core respects AArch64 dmb memory barrier (Fail-Closed)"
                arm-bar arm-bs))

;;; =======================================================================
;;; Group 3: Declarative Picopass Peephole Migration & Zero-Z3 Axiom Closure
;;; =======================================================================
(display "\n--- Group 3: Declarative Picopass Rules & Zero-Z3 Axiom Closure (#1301) ---\n")

(define (%o5-run-c99-picopass insts)
  (let* ((prog (list '%asm-program
                     '(strings ())
                     '(stackmaps ())
                     '(%asm-functions)
                     (list '%asm-main '(frame-size 0) (cons 'body insts))))
         (out  (x86-peephole-c99-picopass prog))
         (main (assq '%asm-main (cdr out))))
    (cdr (assq 'body (cdr main)))))

;; 3.1 Positive rewrites for migrated declarative Picopass rules (Rules 21..32)
(assert-equal "3.1a rule-x86-sub-self-to-xor"
              '((xor rax rax) (ret))
              (%o5-run-c99-picopass '((sub rax rax) (ret))))
(assert-equal "3.1b rule-x86-and-zero-to-xor"
              '((xor rcx rcx) (ret))
              (%o5-run-c99-picopass '((and rcx 0) (ret))))
(assert-equal "3.1c rule-x86-and-neg1-elim (dead flags)"
              '((ret))
              (%o5-run-c99-picopass '((and rax -1) (ret))))
(assert-equal "3.1d rule-x86-xor-zero-elim (dead flags)"
              '((ret))
              (%o5-run-c99-picopass '((xor rax 0) (ret))))
(assert-equal "3.1e rule-x86-shift-zero-elim (preserves flags!)"
              '((jcc je .L1) (ret))
              (%o5-run-c99-picopass '((shl rax 0) (shr rbx 0) (sar rcx 0) (jcc je .L1) (ret))))
(assert-equal "3.1f rule-x86-double-neg-not-elim (neg dead flags + not live flags)"
              '((jcc je .L1) (ret))
              (%o5-run-c99-picopass '((not rbx) (not rbx) (jcc je .L1) (neg rax) (neg rax) (ret))))
(assert-equal "3.1g rule-x86-imul-const-fold (imul 1 -> empty, imul 0 -> xor)"
              '((xor rcx rcx) (ret))
              (%o5-run-c99-picopass '((imul rax 1) (imul rcx 0) (ret))))
(assert-equal "3.1h rule-x86-xmm-mov-elim (self + roundtrip)"
              '((movsd xmm0 xmm1) (ret))
              (%o5-run-c99-picopass '((movsd xmm2 xmm2) (movsd xmm0 xmm1) (movsd xmm1 xmm0) (ret))))
(assert-equal "3.1i rule-x86-shift-combine (shl/shr/sar)"
              '((shl rax 5) (shr rbx 7) (sar rcx 4) (ret))
              (%o5-run-c99-picopass '((shl rax 2) (shl rax 3) (shr rbx 3) (shr rbx 4) (sar rcx 1) (sar rcx 3) (ret))))
(assert-equal "3.1j rule-x86-bitop-idemp-cancel"
              '((and rax 15) (or rbx 7) (ret))
              (%o5-run-c99-picopass '((and rdx rdx) (or rsi rsi) (and rax 15) (and rax 15) (or rbx 7) (or rbx 7) (xor r8 9) (xor r8 9) (ret))))
(assert-equal "3.1k rule-x86-shl-add-to-lea (dead flags & dead temp)"
              '((%raw-asm "    lea rdi, [rdi + rsi*4]") (ret))
              (%o5-run-c99-picopass '((mov rcx rsi) (shl rcx 2) (add rdi rcx) (ret))))

;; 3.2 Negative safety tests: live flags & 32-bit zero-extension preservation
(assert-equal "3.2a and r64, -1 NOT dropped when flags live before jcc"
              '((and rax -1) (jcc je .L1) (ret))
              (%o5-run-c99-picopass '((and rax -1) (jcc je .L1) (ret))))
(assert-equal "3.2b neg+neg NOT dropped when flags live before jcc"
              '((neg rax) (neg rax) (jcc je .L1) (ret))
              (%o5-run-c99-picopass '((neg rax) (neg rax) (jcc je .L1) (ret))))
(assert-equal "3.2c 32-bit and eax, eax NOT dropped (preserves upper-32 zero extension)"
              '((and eax eax) (ret))
              (%o5-run-c99-picopass '((and eax eax) (ret))))
(assert-equal "3.2d shl+add NOT folded to lea when flags live before jcc"
              '((shl rcx 2) (add rdi rcx) (jcc je .L1) (ret))
              (%o5-run-c99-picopass '((shl rcx 2) (add rdi rcx) (jcc je .L1) (ret))))

;; 3.3 Full Zero-Z3 Axiom Equivalence Closure + Stage-3 Trace Bridge Strict Verification
(let ((ax-res (verify-all-registered-peephole-rules-axiom)))
  (assert-equal "3.3a verify-all-registered-peephole-rules-axiom PASS (Zero-Z3 W4/W8/BV64)"
                'ok (car ax-res))
  (assert-true  "3.3b >= 34 rules verified with Zero-Z3 built-in Axiom LRAT BV64"
                (and (eq? (car ax-res) 'ok)
                     (>= (cdr (assq 'bv64-ok (cadr ax-res))) 34))))

(let ((prev-gc (car *backend-gc-mode*)))
  (dynamic-wind
    (lambda ()
      (set-car! *backend-gc-mode* 'c-tu)
      (peephole-trace-reset!)
      (peephole-trace-enable!))
    (lambda ()
      (let* ((prog (list '%asm-program
                         '(strings ())
                         '(stackmaps ())
                         '(%asm-functions)
                         (list '%asm-main '(frame-size 0)
                               (cons 'body '((sub rax rax)
                                             (and rbx 0)
                                             (not rcx)
                                             (not rcx)
                                             (shl rdx 1)
                                             (shl rdx 2)
                                             (ret))))))
             (_opt (optimize-x86-peephole prog))
             (entries (car *peephole-trace-entries*))
             (rep (verify-peephole-trace-bridge-strict! entries)))
        (assert-true  "3.3c Stage-3 *peephole-trace-bridge* captured rewrites" (> (length entries) 0))
        (assert-equal "3.3d verify-peephole-trace-bridge-strict! 100% PASS (0 unsound)" #t (car rep))))
    (lambda ()
      (peephole-trace-disable!)
      (set-car! *backend-gc-mode* prev-gc))))

;;; =======================================================================
;;; Group 4: Pass Manager Registration & Contract Verification
;;; =======================================================================
(display "\n--- Group 4: Pass Manager Registration & Controls (#1301) ---\n")

(init-default-pass-registry!)
(let ((d-gc (lookup-pass 'pass-133c2-regalloc-coloring))
      (d-sc (lookup-pass 'pass-143e-x86-sched)))
  (assert-true  "4.1 pass-133c2-regalloc-coloring registered in pass_manager" (and d-gc #t))
  (assert-true  "4.2 pass-143e-x86-sched registered in pass_manager" (and d-sc #t))
  (assert-equal "4.3 pass-133c2-regalloc-coloring has :requires (variable-liveness)"
                '(variable-liveness) (pass-requires-analyses d-gc))
  (assert-equal "4.4 pass-143e-x86-sched has :preserves (cfg-dominators loop-info)"
                '(cfg-dominators loop-info) (pass-preserves-analyses d-sc)))

;; 4.5 #1390 / #1301 Regression: %mem/%disp %sib index register read tracked by 143d+143e scheduler
(let* ((sem-mem (x86-inst-semantics '(mov r8 (%mem rdx (%sib rax 2 3)))))
       (sem-disp (x86-inst-semantics '(mov r8 (%disp (%sib rax 2 3) rdx))))
       (sib-seq '((mov rdx (%disp -32 rsp))
                  (mov rax (%disp -80 rsp))
                  (mov r8 (%mem rdx (%sib rax 2 3)))
                  (mov rax (%disp -72 rsp))
                  (ret)))
       (sched-seq (x86-dag-schedule-insts sib-seq)))
  ;; rax=bit0(1), rdx=bit2(4) => (bitwise-and reads 5) == 5
  (assert-equal "4.5a x86-inst-semantics includes rax+rdx in reads for (%mem rdx (%sib rax 2 3))"
                5 (bitwise-and (vector-ref sem-mem 0) 5))
  (assert-equal "4.5b x86-inst-semantics includes rax+rdx in reads for (%disp (%sib rax 2 3) rdx)"
                5 (bitwise-and (vector-ref sem-disp 0) 5))
  (assert-true  "4.5c x86-dag-schedule-insts never hoists rax overwrite before %sib indexed load"
                (let ((m-load (member '(mov r8 (%mem rdx (%sib rax 2 3))) sched-seq)))
                  (and m-load
                       (not (null? (member '(mov rax (%disp -72 rsp)) (cdr m-load))))))))

(test-end)
