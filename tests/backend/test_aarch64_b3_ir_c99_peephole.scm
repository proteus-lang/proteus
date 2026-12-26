;;; =======================================================================
;;; Backend Phase B3 Unit Tests: L_asm_aarch64, 12 C99 Opcodes, Meta Clauses,
;;; Dense PC-Relative Switch Jump Table, Peephole & Security Guards
;;; Issue #1275 / DSN-33-13 §5.5
;;; =======================================================================

(display "=======================================================\n")
(display " Starting AArch64 Phase B3 Unit Test Suite (#1275)\n")
(display "=======================================================\n")

(define *ab3-total* (cons 0 '()))
(define *ab3-passed* (cons 0 '()))

(define (ab3-assert name cond)
  (set-car! *ab3-total* (+ (car *ab3-total*) 1))
  (if cond
      (begin
        (set-car! *ab3-passed* (+ (car *ab3-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_aarch64_b3 assertion failed" name))))

(define (ab3-capture-lines thunk)
  (let ((lines (cons '() '())))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (guard (ex (else (set-emit-line-sink! #f) (raise ex)))
      (thunk))
    (set-emit-line-sink! #f)
    (reverse (car lines))))

(define (ab3-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (if (> nl hl)
        #f
        (let ((limit (- hl nl)))
          (let loop ((i 0))
            (cond
              ((> i limit) #f)
              ((string=? (substring hay i (+ i nl)) needle) #t)
              (else (loop (+ i 1)))))))))

(define (ab3-lines-contain? lines needle)
  (let loop ((ls lines))
    (cond
      ((null? ls) #f)
      ((ab3-str-contains? (car ls) needle) #t)
      (else (loop (cdr ls))))))

(define (ab3-raises? thunk)
  (guard (ex (else #t))
    (thunk)
    #f))

;;; -----------------------------------------------------------------------
;;; Group 1: L_asm_aarch64? Schema Validation (Scheme & C99 c-tu)
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: L_asm_aarch64? Schema Validation ---\n")

(let* ((scm-lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(+ 10 32)))))))
       (scm-pre (begin
                  (set-car! *arm-c-tu-mode* #f)
                  (reset-arm-switch-tables!)
                  (select-instructions-aarch64 scm-lir)))
       (scm-post (compile-aarch64-ir scm-lir 'none))
       (c99-fn (lir-make-function
                'ab3_c99_fn '(a b) 32
                '((%mov %ret %arg0)
                  (%not %ret)
                  (%push %ret)
                  (%pop %tmp0)
                  (%bitcast-i64-to-f64 %f0 %ret)
                  (%bitcast-f64-to-i64 %ret %f0)
                  (%fadd %f0 %f1)
                  (%c-atomic-load u64 %ret %arg0)
                  (%c-atomic-load u32 %arg2 %arg0)
                  (%c-atomic-load u16 %arg3 %arg0)
                  (%c-atomic-load u8 %arg4 %arg0)
                  (%c-atomic-store u64 %arg0 %arg1 5)
                  (%c-atomic-store u32 %arg0 %arg1 3)
                  (%c-atomic-store u16 %arg0 %arg1 0)
                  (%c-atomic-store u8 %arg0 %arg1 0)
                  (%c-atomic-xchg u64 %ret %arg0 %arg1)
                  (%c-atomic-cmpxchg u32 %ret %arg0 %arg1 %arg3)
                  (%c-atomic-fetch-op add u64 %ret %arg0 %arg1)
                  (%c-atomic-fetch-op sub u32 %ret %arg0 %arg1)
                  (%c-atomic-fetch-op or u16 %ret %arg0 %arg1)
                  (%c-atomic-fetch-op and u8 %ret %arg0 %arg1)
                  (%c-atomic-fetch-op xor u64 %ret %arg0 %arg1)
                  (%c-alloca %arg2 %arg1)
                  (%inline-asm "add %0, %1, #1"
                               (:outputs ((r "={x0}" %ret)))
                               (:inputs ((x "{x1}" %arg1)))
                               (:clobbers ("cc"))
                               (:volatile? #t))
                  (%return %ret))
                '((lang c99) (abi sysv-abi))))
       (c99-prog (lir-make-program
                  '((.L_s0 "ok"))
                  '((bytes ab3_data 8 1 2 3 4))
                  '()
                  (list c99-fn)
                  '(%lir-main (frame-size 16) (body (%mov %ret 0) (%return %ret)))
                  (lir-build-meta-clauses
                   '(ab3_c99_fn ab3_ext_weak)
                   '(ab3_data)
                   '((ab3_alias ab3_c99_fn #t))
                   '("    // ab3 top-asm marker"))))
       (c99-pre (begin
                  (set-car! *arm-c-tu-mode* #t)
                  (reset-arm-switch-tables!)
                  (let ((r (select-instructions-aarch64 c99-prog)))
                    (set-car! *arm-c-tu-mode* #f)
                    r)))
       (c99-post (compile-aarch64-ir c99-prog 'c-tu)))
  (ab3-assert "1.1 Scheme pre-peephole satisfies L_asm_aarch64?" (L_asm_aarch64? scm-pre))
  (ab3-assert "1.2 Scheme post-peephole satisfies L_asm_aarch64?" (L_asm_aarch64? scm-post))
  (ab3-assert "1.3 C99 c-tu pre-peephole satisfies L_asm_aarch64?" (L_asm_aarch64? c99-pre))
  (ab3-assert "1.4 C99 c-tu post-peephole satisfies L_asm_aarch64?" (L_asm_aarch64? c99-post))

  ;; Group 2: All 12 newly supported opcodes & meta clauses in emitted GAS
  (display "\n--- Group 2: 12 C99 Opcodes & Meta Clauses Emission ---\n")
  (let ((lines (ab3-capture-lines (lambda () (emit-aarch64 c99-prog 'c-tu)))))
    (ab3-assert "2.1 %not emits mvn" (ab3-lines-contain? lines "mvn "))
    (ab3-assert "2.2 %push emits str [sp, #-16]!" (ab3-lines-contain? lines "[sp, #-16]!"))
    (ab3-assert "2.3 %pop emits ldr [sp], #16" (ab3-lines-contain? lines "[sp], #16"))
    (ab3-assert "2.4 %bitcast-i64-to-f64 emits fmov d0, x6" (ab3-lines-contain? lines "fmov d0, x6"))
    (ab3-assert "2.5 %bitcast-f64-to-i64 emits fmov x6, d0" (ab3-lines-contain? lines "fmov x6, d0"))
    (ab3-assert "2.6 %c-atomic-load emits ldar/ldarh/ldarb"
                (and (ab3-lines-contain? lines "ldar x6,")
                     (ab3-lines-contain? lines "ldar w2,")
                     (ab3-lines-contain? lines "ldarh w3,")
                     (ab3-lines-contain? lines "ldarb w4,")))
    (ab3-assert "2.7 %c-atomic-store emits stlr/stlrh/stlrb"
                (and (ab3-lines-contain? lines "stlr x1,")
                     (ab3-lines-contain? lines "stlr w1,")
                     (ab3-lines-contain? lines "stlrh w1,")
                     (ab3-lines-contain? lines "stlrb w1,")))
    (ab3-assert "2.8 %c-atomic-xchg/%c-atomic-fetch-op/%c-atomic-cmpxchg emit ldaxr/stlxr/clrex"
                (and (ab3-lines-contain? lines "ldaxr ")
                     (ab3-lines-contain? lines "stlxr w12,")
                     (ab3-lines-contain? lines "clrex")))
    (ab3-assert "2.9 %c-alloca emits overflow-guarded adds + b.cc + brk #0 + and #~15 + sub sp, sp, x11 + fp prologue"
                (and (ab3-lines-contain? lines "adds x11, x11, #15")
                     (ab3-lines-contain? lines "b.cc ")
                     (ab3-lines-contain? lines "brk #0")
                     (ab3-lines-contain? lines "and x11, x11, #~15")
                     (ab3-lines-contain? lines "sub sp, sp, x11")
                     (ab3-lines-contain? lines "stp x29, x30, [sp, #-16]!")
                     (ab3-lines-contain? lines "mov x29, sp")))
    (ab3-assert "2.10 %inline-asm expands %0/%1" (ab3-lines-contain? lines "add x0, x1, #1"))
    (ab3-assert "2.11 top-asm emitted" (ab3-lines-contain? lines "// ab3 top-asm marker"))
    (ab3-assert "2.12 weak-fns/weak-data emitted"
                (and (ab3-lines-contain? lines ".weak ab3_c99_fn")
                     (ab3-lines-contain? lines ".weak ab3_ext_weak")
                     (ab3-lines-contain? lines ".weak ab3_data")))
    (ab3-assert "2.13 aliases emitted as .weak + .set"
                (and (ab3-lines-contain? lines ".weak ab3_alias")
                     (ab3-lines-contain? lines ".set ab3_alias, ab3_c99_fn")))))

;;; -----------------------------------------------------------------------
;;; Group 3: Dense PC-Relative Switch Jump Table
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Dense PC-Relative Switch Jump Table ---\n")

(let* ((sw-fn (lir-make-function
               'ab3_switch_fn '(x) 16
               '((%switch %arg0 .L_def
                   ((0 .L_c0) (1 .L_c1) (2 .L_c2) (3 .L_c3) (4 .L_c4) (5 .L_c5)))
                 (%label .L_c0) (%mov %ret 10) (%return %ret)
                 (%label .L_c1) (%mov %ret 20) (%return %ret)
                 (%label .L_c2) (%mov %ret 30) (%return %ret)
                 (%label .L_c3) (%mov %ret 40) (%return %ret)
                 (%label .L_c4) (%mov %ret 50) (%return %ret)
                 (%label .L_c5) (%mov %ret 60) (%return %ret)
                 (%label .L_def) (%mov %ret 99) (%return %ret))
               '((lang c99) (abi sysv-abi))))
       (sw-prog (lir-make-program
                 '() '() '() (list sw-fn)
                 '(%lir-main (frame-size 16) (body (%mov %ret 0) (%return %ret)))))
       (sw-ir (compile-aarch64-ir sw-prog 'c-tu))
       (lines (ab3-capture-lines (lambda () (emit-aarch64 sw-prog 'c-tu)))))
  (ab3-assert "3.1 switch jump table IR satisfies L_asm_aarch64?" (L_asm_aarch64? sw-ir))
  (ab3-assert "3.2 emits adrp/add-lo12/ldrsw lsl #2/add/br"
              (and (ab3-lines-contain? lines "adrp x9, .L_arm_jt_0")
                   (ab3-lines-contain? lines "add x9, x9, :lo12:.L_arm_jt_0")
                   (ab3-lines-contain? lines "ldrsw x11, [x9, x10, lsl #2]")
                   (ab3-lines-contain? lines "add x9, x9, x11")
                   (ab3-lines-contain? lines "br x9")))
  (ab3-assert "3.3 emits .rodata .p2align 2 and .word tgt - base"
              (and (ab3-lines-contain? lines ".section .rodata")
                   (ab3-lines-contain? lines ".p2align 2")
                   (ab3-lines-contain? lines ".word .L_c0 - .L_arm_jt_0")
                   (ab3-lines-contain? lines ".word .L_c5 - .L_arm_jt_0"))))

;;; -----------------------------------------------------------------------
;;; Group 4: Peephole Positive & Negative Soundness Tests
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: AArch64 Peephole Soundness ---\n")

(ab3-assert "4.1 self mov x0, x0 eliminated"
            (equal? '((ret)) (aarch64-peephole-insts '((mov x0 x0) (ret)))))
(ab3-assert "4.2 self mov w0, w0 PRESERVED (zero-extends upper 32 bits)"
            (equal? '((mov w0 w0) (ret)) (aarch64-peephole-insts '((mov w0 w0) (ret)))))
(ab3-assert "4.3 roundtrip mov x0, x1; mov x1, x0 eliminated"
            (equal? '((mov x0 x1) (ret)) (aarch64-peephole-insts '((mov x0 x1) (mov x1 x0) (ret)))))
(ab3-assert "4.4 dead overwrite mov x0, x1; mov x0, x2 eliminated"
            (equal? '((mov x0 x2) (ret)) (aarch64-peephole-insts '((mov x0 x1) (mov x0 x2) (ret)))))
(ab3-assert "4.5 str+str -> stp paired"
            (equal? '((stp x0 x1 (%mem sp 16)) (ret))
                    (aarch64-peephole-insts '((str x0 (%mem sp 16)) (str x1 (%mem sp 24)) (ret)))))
(ab3-assert "4.6 ldr+ldr -> ldp paired"
            (equal? '((ldp x0 x1 (%mem sp 16)) (ret))
                    (aarch64-peephole-insts '((ldr x0 (%mem sp 16)) (ldr x1 (%mem sp 24)) (ret)))))
(ab3-assert "4.7 ldp with Rt == Rt2 NOT paired (UNPREDICTABLE)"
            (equal? '((ldr x0 (%mem sp 16)) (ldr x0 (%mem sp 24)) (ret))
                    (aarch64-peephole-insts '((ldr x0 (%mem sp 16)) (ldr x0 (%mem sp 24)) (ret)))))
(ab3-assert "4.8 ldp with Rt == base NOT paired"
            (equal? '((ldr x9 (%mem x9 0)) (ldr x10 (%mem x9 8)) (ret))
                    (aarch64-peephole-insts '((ldr x9 (%mem x9 0)) (ldr x10 (%mem x9 8)) (ret)))))
(ab3-assert "4.9 str with sp operand NOT paired"
            (equal? '((str sp (%mem x9 0)) (str x10 (%mem x9 8)) (ret))
                    (aarch64-peephole-insts '((str sp (%mem x9 0)) (str x10 (%mem x9 8)) (ret)))))
(ab3-assert "4.10 str out-of-range offset (>504) NOT paired"
            (equal? '((str x0 (%mem sp 512)) (str x1 (%mem sp 520)) (ret))
                    (aarch64-peephole-insts '((str x0 (%mem sp 512)) (str x1 (%mem sp 520)) (ret)))))
(ab3-assert "4.11 cmp x0, #0 + b.cc eq -> cbz (NZCV dead)"
            (equal? '((cbz x0 L1) (ret))
                    (aarch64-peephole-insts '((cmp x0 (%imm 0)) (b.cc eq L1) (ret)))))
(ab3-assert "4.12 cmp sp, #0 + b.cc eq NOT fused"
            (equal? '((cmp sp (%imm 0)) (b.cc eq L1) (ret))
                    (aarch64-peephole-insts '((cmp sp (%imm 0)) (b.cc eq L1) (ret)))))
(ab3-assert "4.13 cmp x0, #0 + b.cc eq with live NZCV (cset) NOT fused"
            (equal? '((cmp x0 (%imm 0)) (b.cc eq L1) (cset x1 lt) (ret))
                    (aarch64-peephole-insts '((cmp x0 (%imm 0)) (b.cc eq L1) (cset x1 lt) (ret)))))
(ab3-assert "4.14 fallthrough b L; %label L eliminated"
            (equal? '((%label L1) (ret))
                    (aarch64-peephole-insts '((b L1) (%label L1) (ret)))))

;;; -----------------------------------------------------------------------
;;; Group 5: Security Fail-Closed Guards (CWE-94 / CWE-116 / CWE-835)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Security Fail-Closed Guards ---\n")

(let ((nul-str (string #\n #\o #\p (integer->char 0) #\x)))
  (ab3-assert "5.1 %inline-asm rejects NUL byte (CWE-116)"
              (ab3-raises? (lambda ()
                             (arm-lower-inline-asm
                              (list '%inline-asm nul-str)))))
  (ab3-assert "5.2 %inline-asm rejects invalid constraint (CWE-94)"
              (ab3-raises? (lambda ()
                             (arm-lower-inline-asm
                              '(%inline-asm "nop" (:outputs ((r "=INVALID" %ret))))))))
  (ab3-assert "5.3 unsafe alias symbol rejected (CWE-116)"
              (ab3-raises? (lambda ()
                             (let ((bad-prog (lir-make-program
                                              '() '() '() '()
                                              '(%lir-main (frame-size 16) (body (%mov %ret 0) (%return %ret)))
                                              (lir-build-meta-clauses '() '() (list (list (string->symbol "bad;alias") 'tgt #t)) '()))))
                               (ab3-capture-lines (lambda () (emit-aarch64 bad-prog 'c-tu)))))))
  (ab3-assert "5.4 top-asm rejects NUL byte (CWE-116)"
              (ab3-raises? (lambda ()
                             (let ((bad-prog (lir-make-program
                                              '() '() '() '()
                                              '(%lir-main (frame-size 16) (body (%mov %ret 0) (%return %ret)))
                                              (lir-build-meta-clauses '() '() '() (list nul-str)))))
                               (ab3-capture-lines (lambda () (emit-aarch64 bad-prog 'c-tu))))))))

(display "\n=======================================================\n")
(display " AArch64 Phase B3 Summary: ")
(display (car *ab3-passed*))
(display "/")
(display (car *ab3-total*))
(display " passed.\n")
(display "=======================================================\n")
(if (not (= (car *ab3-passed*) (car *ab3-total*)))
    (exit 1))
