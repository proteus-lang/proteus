;;; =======================================================================
;;; Unit & Negative Test Suite: Pass 143d Shared x86-64 CFG / Liveness &
;;; Strict Allow-List (Fail-Closed) Verification (Issue #1279)
;;; Covers:
;;;   1. Gauche #1244: jmp-ind / raw jmp r11 preserves preceding [rsp+off] stores
;;;   2. CPython #1259: fall-through edge blocks x86-fold-copy-test-jcc-insts
;;;   3. CPython #1259: jump-table spill preservation, unresolved jmp-jt Fail-Closed,
;;;      and jmp-jt r11 clobber visibility across helpers
;;;   4. Opaque %raw-asm / inline-asm / unknown opcode Fail-Closed barriers
;;;   5. Structured L_asm_x86 opcode semantics accuracy (mov-sized, movzx-sized,
;;;      movsx, movsxd, movsd, addsd, ucomisd, ud2, call-ind)
;;;   6. CWE-400 liveness convergence & unknown-cf all-regs propagation
;;; =======================================================================

(test-begin "Pass 143d (x86-64 Shared CFG & Fail-Closed Allow-List)")

(let ((prev-gc (car *backend-gc-mode*))
      (prev-jts (car *x86-switch-jump-tables*)))
  (dynamic-wind
    (lambda ()
      (set-car! *backend-gc-mode* 'c-tu))
    (lambda ()
      ;; ------------------------------------------------------------------
      ;; 1. Gauche #1244: indirect jmp (jmp-ind & raw jmp r11) Fail-Closed
      ;; ------------------------------------------------------------------
      (let* ((insts-ind '((%label fn_va)
                          (mov (%disp 16 rsp) rsi)
                          (jmp-ind r11)
                          (mov (%disp 16 rsp) rax)
                          (ret)))
             (cfg-ind (x86-cfg-build-and-live insts-ind))
             (sem-ind (x86-inst-semantics '(jmp-ind r11))))
        (assert-equal "1.1 jmp-ind has cf-kind unknown-cf"
                      'unknown-cf
                      (vector-ref sem-ind 4))
        (assert-equal "1.2 jmp-ind reads all registers (Fail-Closed)"
                      *x86-cfg-all-regs*
                      (vector-ref sem-ind 0))
        (assert-equal "1.3 jmp-ind preserves [rsp+16] store in CFG slot-dead check"
                      #f
                      (x86-cfg-slot-dead-after? cfg-ind 0 1 16 8))
        (assert-equal "1.4 jmp-ind preserves [rsp+16] store in tail-DFS"
                      #f
                      (car (x86-cfg-slot-dead-tail-dfs 16 #f (cddr insts-ind) '() '() 64 #f)))
        (assert-equal "1.5 x86-forward-rsp-spills-insts preserves [rsp+16] before jmp-ind"
                      #t
                      (and (member '(mov (%disp 16 rsp) rsi)
                                   (x86-forward-rsp-spills-insts insts-ind))
                           #t)))

      (let* ((insts-raw '((%label fn_va_raw)
                          (mov (%disp 24 rsp) rdi)
                          (%raw-asm "    jmp r11")
                          (mov (%disp 24 rsp) rax)
                          (ret)))
             (cfg-raw (x86-cfg-build-and-live insts-raw)))
        (assert-equal "1.6 raw jmp r11 fails closed as unknown-cf"
                      'unknown-cf
                      (vector-ref (x86-inst-semantics '(%raw-asm "    jmp r11")) 4))
        (assert-equal "1.7 raw jmp r11 preserves [rsp+24] store in CFG slot-dead check"
                      #f
                      (x86-cfg-slot-dead-after? cfg-raw 0 1 24 8))
        (assert-equal "1.8 raw jmp r11 preserves [rsp+24] store in x86-forward-rsp-spills-insts"
                      #t
                      (and (member '(mov (%disp 24 rsp) rdi)
                                   (x86-forward-rsp-spills-insts insts-raw))
                           #t)))

      ;; ------------------------------------------------------------------
      ;; 2. CPython #1259: fall-through edge pred count blocks fold-copy-test-jcc
      ;; ------------------------------------------------------------------
      (let* ((ft-insts '((%label fn_ft)
                         (mov rcx rdx)
                         (test rdx rdx)
                         (jcc jne .L_join)
                         (mov rcx 1)
                         (%label .L_join)
                         (mov rax rcx)
                         (ret)))
             (cfg-ft (x86-cfg-build-and-live ft-insts))
             (folded (x86-fold-copy-test-jcc-insts ft-insts)))
        (assert-equal "2.1 .L_join has 2 predecessors (jcc + fall-through)"
                      2
                      (x86-cfg-total-pred-count cfg-ft '.L_join))
        (assert-equal "2.2 x86-fold-copy-test-jcc-insts does NOT forward rcx->rdx across fall-through merge"
                      ft-insts
                      folded))

      ;; ------------------------------------------------------------------
      ;; 3. CPython #1259: jump-table spill preservation, unresolved jmp-jt,
      ;;    and jmp-jt r11 clobber visibility
      ;; ------------------------------------------------------------------
      (set-car! *x86-switch-jump-tables*
                '((.L_jt_test 0 (.L_case_a .L_case_b))))
      (let* ((jt-insts '((%label fn_jt)
                         (mov (%disp 16 rsp) r8)
                         (jmp-jt rax .L_jt_test rip)
                         (%label .L_case_a)
                         (mov rax (%disp 16 rsp))
                         (ret)
                         (%label .L_case_b)
                         (mov (%disp 16 rsp) r9)
                         (ret)))
             (cfg-jt (x86-cfg-build-and-live jt-insts))
             (sem-jt (x86-inst-semantics '(jmp-jt rax .L_jt_test rip)))
             (sem-jt-unk (x86-inst-semantics '(jmp-jt rax .L_jt_missing rip))))
        (assert-equal "3.1 resolved jmp-jt has cf-kind jt"
                      'jt
                      (vector-ref sem-jt 4))
        (assert-equal "3.2 resolved jmp-jt preserves [rsp+16] store when case_a reads it"
                      #f
                      (x86-cfg-slot-dead-after? cfg-jt 0 2 16 8))
        (assert-equal "3.3 resolved jmp-jt marks targets with jt-pred (pred-count 999 Fail-Closed)"
                      999
                      (x86-cfg-total-pred-count cfg-jt '.L_case_a))
        (assert-equal "3.4 unresolved jmp-jt fails closed as unknown-cf"
                      'unknown-cf
                      (vector-ref sem-jt-unk 4))
        (assert-equal "3.5 jmp-jt rip reports r11 clobber in x86-inst-writes-canon?"
                      #t
                      (x86-inst-writes-canon? '(jmp-jt rax .L_jt_test rip) 'r11))
        (assert-equal "3.6 jmp-jt rip reports r11 in x86-sw-inst-uses-any-canon?"
                      #t
                      (x86-sw-inst-uses-any-canon? '(jmp-jt rax .L_jt_test rip) '(r11)))
        (assert-equal "3.7 jmp-jt rip reports r11 in x86-insts-mention-reg?"
                      #t
                      (x86-insts-mention-reg? '((jmp-jt rax .L_jt_test rip)) 'r11)))

      (let* ((jt-unk-insts '((%label fn_jt_unk)
                             (mov (%disp 16 rsp) r8)
                             (jmp-jt rax .L_jt_unknown rip)
                             (mov (%disp 16 rsp) r9)
                             (ret)))
             (cfg-jt-unk (x86-cfg-build-and-live jt-unk-insts)))
        (assert-equal "3.8 unresolved jmp-jt returns pred-count 999 (Fail-Closed)"
                      999
                      (x86-cfg-total-pred-count cfg-jt-unk '.L_jt_unknown))
        (assert-equal "3.9 unresolved jmp-jt preserves [rsp+16] store"
                      #f
                      (x86-cfg-slot-dead-after? cfg-jt-unk 0 1 16 8)))

      ;; ------------------------------------------------------------------
      ;; 4. Opaque %raw-asm / inline-asm / unknown opcode Fail-Closed barriers
      ;; ------------------------------------------------------------------
      (let ((sem-raw (x86-inst-semantics '(%raw-asm "    nop")))
            (sem-asm (x86-inst-semantics '(%raw-asm "    /* inline asm */ mov rax, rbx")))
            (sem-unk (x86-inst-semantics '(totally-unknown-opcode rax rbx))))
        (assert-equal "4.1 %raw-asm fails closed (cf=unknown-cf)" 'unknown-cf (vector-ref sem-raw 4))
        (assert-equal "4.2 %raw-asm marks mem-r & mem-w #t" '(#t #t) (list (vector-ref sem-raw 2) (vector-ref sem-raw 3)))
        (assert-equal "4.3 inline-asm %raw-asm marks reads/writes all-regs"
                      (list *x86-cfg-all-regs* *x86-cfg-all-regs*)
                      (list (vector-ref sem-asm 0) (vector-ref sem-asm 1)))
        (assert-equal "4.4 unknown opcode fails closed (cf=unknown-cf)" 'unknown-cf (vector-ref sem-unk 4))
        (assert-equal "4.5 x86-cfg-reg-dead-next? returns #f before unknown opcode"
                      #f
                      (x86-cfg-reg-dead-next? 'rcx '((totally-unknown-opcode rax rbx) (mov rcx 0) (ret)) 16 #f))
        (assert-equal "4.6 x86-cfg-flags-dead-tail? returns #f before %raw-asm"
                      #f
                      (x86-cfg-flags-dead-tail? '((%raw-asm "    test eax, eax") (ret)) '() 16)))

      ;; ------------------------------------------------------------------
      ;; 5. Structured L_asm_x86 opcode semantics accuracy
      ;; ------------------------------------------------------------------
      (let ((s-ms (x86-inst-semantics '(mov-sized dword (%mem-typed dword rsp 8) eax)))
            (s-mz (x86-inst-semantics '(movzx-sized byte eax (%mem-typed byte rdi 4))))
            (s-sx (x86-inst-semantics '(movsx byte rax (%mem-typed byte rsi 0))))
            (s-sxd (x86-inst-semantics '(movsxd rbx (%mem-typed dword rdx 12))))
            (s-sd (x86-inst-semantics '(movsd xmm0 xmm1)))
            (s-asd (x86-inst-semantics '(addsd xmm0 xmm2)))
            (s-uc (x86-inst-semantics '(ucomisd xmm0 xmm1)))
            (s-ud2 (x86-inst-semantics '(ud2)))
            (s-ci (x86-inst-semantics '(call-ind r11))))
        (assert-equal "5.1 mov-sized store sets mem-w=#t, writes=0" '(#t 0 seq) (list (vector-ref s-ms 3) (vector-ref s-ms 1) (vector-ref s-ms 4)))
        (assert-equal "5.2 movzx-sized load sets mem-r=#t, writes rax" '(#t 1 seq) (list (vector-ref s-mz 2) (vector-ref s-mz 1) (vector-ref s-mz 4)))
        (assert-equal "5.3 movsx load sets mem-r=#t, writes rax" '(#t 1 seq) (list (vector-ref s-sx 2) (vector-ref s-sx 1) (vector-ref s-sx 4)))
        (assert-equal "5.4 movsxd load sets mem-r=#t, writes rbx" '(#t 8 seq) (list (vector-ref s-sxd 2) (vector-ref s-sxd 1) (vector-ref s-sxd 4)))
        (assert-equal "5.5 movsd writes xmm0, reads xmm1" (list 131072 65536) (list (vector-ref s-sd 0) (vector-ref s-sd 1)))
        (assert-equal "5.6 addsd reads xmm0|xmm2, writes xmm0" (list (+ 65536 262144) 65536) (list (vector-ref s-asd 0) (vector-ref s-asd 1)))
        (assert-equal "5.7 ucomisd writes FLAGS" *x86-cfg-flags-bit* (vector-ref s-uc 1))
        (assert-equal "5.8 ud2 has cf-kind trap" 'trap (vector-ref s-ud2 4))
        (assert-equal "5.9 call-ind has cf-kind call & reads r11"
                      (list 'call #t)
                      (list (vector-ref s-ci 4)
                            (not (= (bitwise-and (vector-ref s-ci 0) (x86-cfg-reg->mask 'r11)) 0)))))

      ;; ------------------------------------------------------------------
      ;; 6. CWE-400 liveness termination & unknown-cf live-out propagation
      ;; ------------------------------------------------------------------
      (let* ((loop-insts '((%label fn_loop)
                           (mov rcx 10)
                           (%label .L_hdr)
                           (%raw-asm "    nop")
                           (dec rcx)
                           (jcc jne .L_hdr)
                           (ret)))
             (cfg-loop (x86-cfg-build-and-live loop-insts))
             (live-out (vector-ref cfg-loop 7)))
        (assert-equal "6.1 x86-compute-liveness propagates all-regs on block with %raw-asm"
                      *x86-cfg-all-regs*
                      (vector-ref live-out 1))
        (assert-equal "6.2 x86-cfg-reg-dead-after? returns #f for block with unknown-cf"
                      #f
                      (x86-cfg-reg-dead-after? cfg-loop 0 1 'rcx))))
    (lambda ()
      (set-car! *backend-gc-mode* prev-gc)
      (set-car! *x86-switch-jump-tables* prev-jts))))

(test-end "Pass 143d (x86-64 Shared CFG & Fail-Closed Allow-List)")
