;;; =======================================================================
;;; Axiom Phase N4 ELF Disassembler, CFG & `analyze diff` Test Suite (#1047)
;;; Conforms to DSN-33-46 §4.1, §5.1, §6
;;; Covers:
;;;   1. Shared ELF64 .text function enumeration (elf64-list-text-functions)
;;;   2. Pure-Scheme x86-64 instruction decoder (x86-decode-inst, x86-disasm-slice)
;;;   3. Multi-block CFG recovery (cfg-build-from-disasm) on real .o code
;;;   4. Semantic diff engine (elf-analyze-diff): identical vs changed inst/reg
;;;      plus target-fn filtering & normalized PC-relative offset handling
;;;   5. Security guards: malformed ELF64 (CWE-125/20), truncated opcode tails
;;;      (CWE-125/835), and --analyze-diff CWE-22/78 path validation
;;; =======================================================================

(test-begin "Axiom Phase N4 ELF Disasm, CFG & analyze-diff Toolkit (#1047)")

(define (%ad-test-make-prog add-imm extra-fn?)
  (let* ((fn-branch
          (list '%lir-function 'fn_branch '(params (%rdi)) '(frame-size 0)
                (cons 'body
                      '((%jump-if-false %rdi L_else_1047)
                        (%mov %rax 10)
                        (%return)
                        (%label L_else_1047)
                        (%mov %rax 20)
                        (%return)))))
         (fn-add
          (list '%lir-function 'fn_add '(params (%rdi)) '(frame-size 0)
                (cons 'body
                      (list '(%mov %rax %rdi)
                            (list '%add '%rax add-imm)
                            '(%return)))))
         (fn-extra
          (list '%lir-function 'fn_extra '(params ()) '(frame-size 0)
                (cons 'body '((%mov %rax 99) (%return)))))
         (fns (if extra-fn?
                  (list '%lir-functions fn-branch fn-add fn-extra)
                  (list '%lir-functions fn-branch fn-add))))
    (list '%lir-program
          '(strings ())
          '(stackmaps ())
          fns
          '(%lir-main (frame-size 0) (body (%mov %rax 0) (%return))))))

;;; -----------------------------------------------------------------------
;;; Group 1: ELF64 Enumeration, x86-64 Disassembly & CFG Recovery
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: ELF64 Enumeration, x86-64 Disasm & CFG Recovery ---\n")

(let* ((obj1 (build-x86-64-elf-obj (%ad-test-make-prog 1 #f) 'c-tu))
       (obj2 (build-x86-64-elf-obj (%ad-test-make-prog 2 #f) 'c-tu))
       (obj3 (build-x86-64-elf-obj (%ad-test-make-prog 1 #t) 'c-tu))
       (list-res (elf64-list-text-functions obj1)))
  (assert-equal "1.1a elf64-list-text-functions succeeds" 'ok (car list-res))
  (let* ((fns (cadr list-res))
         (e-branch (assoc "fn_branch" fns))
         (e-add (assoc "fn_add" fns)))
    (assert-true "1.1b finds both fn_branch and fn_add" (and e-branch e-add))
    (let* ((ins-branch (x86-disasm-slice (list-ref e-branch 3) 4096))
           (ins-add    (x86-disasm-slice (list-ref e-add 3) 4096))
           (cfg-branch (cfg-build-from-disasm ins-branch))
           (cfg-add    (cfg-build-from-disasm ins-add))
           (bbs-branch (cadr cfg-branch))
           (bbs-add    (cadr cfg-add)))
      (assert-true "1.2a fn_branch disassembles to >= 4 instructions" (>= (length ins-branch) 4))
      (assert-true "1.2b fn_add ends with ret instruction"
                   (eq? (list-ref (car (reverse ins-add)) 2) 'ret))
      (assert-true "1.3a fn_branch has >= 2 CFG basic blocks" (>= (length bbs-branch) 2))
      (assert-true "1.3b entry block bb0 of fn_branch has successors"
                   (pair? (cadr (assq 'succs (cdr (car bbs-branch))))))
      (assert-equal "1.3c single-block fn_add has 1 basic block with no succs"
                    1 (length bbs-add)))

    ;;; -------------------------------------------------------------------
    ;;; Group 2: Semantic Diff Engine (identical, changed, added, filtered)
    ;;; -------------------------------------------------------------------
    (display "\n--- Group 2: Structural & Semantic ELF Diff Reporting ---\n")
    (let ((d-same   (elf-analyze-diff obj1 obj1 #f))
          (d-mod    (elf-analyze-diff obj1 obj2 #f))
          (d-branch (elf-analyze-diff obj1 obj2 'fn_branch))
          (d-add    (elf-analyze-diff obj1 obj2 'fn_add))
          (d-added  (elf-analyze-diff obj1 obj3 #f)))
      (assert-equal "2.1 identical ELFs return 'identical" 'identical (car d-same))
      (assert-equal "2.2 modified ELF returns 'diff" 'diff (car d-mod))
      (let* ((mods (cadr (assq 'modified (cdr d-mod))))
             (fd (car mods))
             (fn-nm (cadr (assq 'fn (cdr fd))))
             (ds (cadr (assq 'diffs (cdr fd)))))
        (assert-equal "2.3a only 1 modified function reported" 1 (length mods))
        (assert-equal "2.3b pinpoints fn_add as modified function" "fn_add" fn-nm)
        (assert-true  "2.3c reports exact bb0 instruction diff"
                      (and (pair? ds) (eq? (car (car ds)) 'bb0) (eq? (cadr (car ds)) 'changed))))
      (assert-equal "2.4a target-fn filter on unchanged fn_branch returns 'identical"
                    'identical (car d-branch))
      (assert-equal "2.4b target-fn filter on changed fn_add returns 'diff"
                    'diff (car d-add))
      (let ((added (cadr (assq 'added (cdr d-added)))))
        (assert-true "2.5 added function fn_extra detected"
                     (pair? (member "fn_extra" added))))

      ;;; -----------------------------------------------------------------
      ;;; Group 3: Security & Fail-Closed Guards (CWE-125, CWE-20, CWE-22)
      ;;; -----------------------------------------------------------------
      (display "\n--- Group 3: Malformed ELF, Truncated Opcodes & CWE-22 File CLI ---\n")
      (let* ((bad-elf (elf-analyze-diff (bytevector 1 2 3 4) obj1 #f))
             (trunc-rex (x86-disasm-slice (bytevector 72) 100))
             (trunc-0f  (x86-disasm-slice (bytevector 15 132 1) 100))
             (trunc-e8  (x86-disasm-slice (bytevector 232 1) 100))
             (p1 "build/test_1047_a.o")
             (p2 "build/test_1047_b.o"))
        (assert-equal "3.1 malformed ELF rejected fail-closed (CWE-125/20)" 'error (car bad-elf))
        (assert-equal "3.2a lone REX 0x48 falls back safely to (db 72)" 'db (list-ref (car trunc-rex) 2))
        (assert-equal "3.2b truncated 0F jcc falls back safely to db without OOB" 'db (list-ref (car trunc-0f) 2))
        (assert-equal "3.2c truncated E8 call falls back safely to db without OOB" 'db (list-ref (car trunc-e8) 2))
        (assert-equal "3.3a CWE-22 parent traversal path rejected"
                      #f (analyze-diff-files "../escape.o" "build/test_1047_a.o" #f))
        (assert-equal "3.3b CWE-78 shell metacharacter path rejected"
                      #f (analyze-diff-files "build/test_1047_a.o" "foo;rm.o" #f))
        (elf64-write-binary-file! p1 obj1)
        (elf64-write-binary-file! p2 obj2)
        (assert-equal "3.4a analyze-diff-files on identical real .o files returns #t"
                      #t (analyze-diff-files p1 p1 #f))
        (assert-equal "3.4b analyze-diff-files on differing real .o files returns #f"
                      #f (analyze-diff-files p1 p2 #f))
        (assert-equal "3.4c analyze-diff-files scoped to unchanged fn_branch returns #t"
                      #t (analyze-diff-files p1 p2 'fn_branch))))))

;; -----------------------------------------------------------------------
;; Group 4: Fixed-Width 32-Bit AArch64 Decoder & CFG Reconstruction (#1344)
;; -----------------------------------------------------------------------
(let* ((emit-u32 (lambda (bv off val)
                   (bytevector-u8-set! bv off (modulo val 256))
                   (bytevector-u8-set! bv (+ off 1) (modulo (quotient val 256) 256))
                   (bytevector-u8-set! bv (+ off 2) (modulo (quotient val 65536) 256))
                   (bytevector-u8-set! bv (+ off 3) (modulo (quotient val 16777216) 256))))
       ;; Build tiny AArch64 function:
       ;;   0: cbz x0, +12  (target = 12)  0xb4000060
       ;;   4: movz x0, #1                 0xd2800020
       ;;   8: b +8         (target = 16)  0x14000002
       ;;  12: nop                         0xd503201f
       ;;  16: ret                         0xd65f03c0
       (a64-code (make-bytevector 20 0)))
  (emit-u32 a64-code 0  3019898976) ; 0xb4000060 cbz x0, 12
  (emit-u32 a64-code 4  3531604000) ; 0xd2800020 movz x0, #1
  (emit-u32 a64-code 8  335544322)  ; 0x14000002 b 16
  (emit-u32 a64-code 12 3573751839) ; 0xd503201f nop
  (emit-u32 a64-code 16 3596551104) ; 0xd65f03c0 ret
  (let* ((ins (aarch64-disasm-slice a64-code 16))
         (cfg (cfg-build-from-disasm ins)))
    (assert-equal "4.1a AArch64 decoded 5 instructions" 5 (length ins))
    (assert-equal "4.1b ins[0] is cbz targeting 12" 'cbz (list-ref (list-ref ins 0) 2))
    (assert-equal "4.1c ins[0] branch target == 12" 12 (list-ref (list-ref ins 0) 4))
    (assert-equal "4.1d ins[1] is movz" 'movz (list-ref (list-ref ins 1) 2))
    (assert-equal "4.1e ins[2] is b targeting 16" 'b (list-ref (list-ref ins 2) 2))
    (assert-equal "4.1f ins[2] branch target == 16" 16 (list-ref (list-ref ins 2) 4))
    (assert-equal "4.1g ins[3] is nop" 'nop (list-ref (list-ref ins 3) 2))
    (assert-equal "4.1h ins[4] is ret" 'ret (list-ref (list-ref ins 4) 2))
    (assert-equal "4.2a AArch64 CFG reconstructed 4 basic blocks" 4 (length (cadr cfg)))))

(let ((trunc-a64 (bytevector 1 2 3)))
  (assert-equal "4.3 truncated AArch64 (<4 bytes) returns empty list safely"
                '() (aarch64-disasm-slice trunc-a64 10)))

(test-end)
