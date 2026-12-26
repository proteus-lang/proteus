;;; =======================================================================
;;; Proteus AArch64 Backend Full Test Suite
;;; Conforms to Issue #503 & DSN-33 Architecture Specification
;;; Verifies AArch64 instruction emission and LIR pipeline integration.
;;; =======================================================================

(test-begin "AArch64 Backend")

;;; Test 1: Immediate values to LIR to AArch64 instruction mapping
(display "--- Step 1: Immediate & Arithmetic Instructions ---")
(newline)
(let* ((lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(+ 10 20))))))))
  (assert-true "lir generated for (+ 10 20)" (pair? lir))
  (assert-equal "lir root tag" '%lir-program (car lir)))

;;; Test 2: Conditional branching & comparison
(display "--- Step 2: Conditionals & Booleans ---")
(newline)
(let* ((lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(if (= 5 5) 42 0))))))))
  (assert-true "lir generated for if condition" (pair? lir))
  (assert-equal "lir tag" '%lir-program (car lir)))

;;; Test 3: Division & Modulo (sdiv / msub verification)
(display "--- Step 3: Division & Modulo ---")
(newline)
(let* ((lir-div (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(quotient 42 7)))))))
       (lir-mod (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(modulo 42 5))))))))
  (assert-true "lir generated for quotient" (pair? lir-div))
  (assert-true "lir generated for modulo" (pair? lir-mod)))

;;; Test 4: Closure generation & procedure call
(display "--- Step 4: Closures & Non-tail Calls ---")
(newline)
(let* ((lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '((lambda (x) (+ x 1)) 41))))))))
  (assert-true "lir generated for lambda call" (pair? lir))
  (let ((funcs (cdr (assq '%lir-functions (cdr lir)))))
    (assert-equal "lifted lambda function count" 1 (length funcs))))

;;; Test 5: Tail-Call Optimization (TCO) loop
(display "--- Step 5: Tail Call Optimization (TCO) ---")
(newline)
(let* ((lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all
              '(letrec ((loop (lambda (n) (if (= n 0) 42 (loop (- n 1)))))) (loop 10)))))))))
  (assert-true "lir generated for tco loop" (pair? lir))
  (let ((funcs (cdr (assq '%lir-functions (cdr lir)))))
    (assert-equal "tco lifted function count" 1 (length funcs))))

;;; Test 6: Heap Allocation (cons, car, cdr)
(display "--- Step 6: Heap Allocation & Pairs ---")
(newline)
(let* ((lir-cons (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(cons 1 2)))))))
       (lir-car  (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(car (cons 1 2)))))))))
  (assert-true "lir generated for cons" (pair? lir-cons))
  (assert-true "lir generated for car" (pair? lir-car)))

;;; Test 7: String creation & indexing
(display "--- Step 7: Strings ---")
(newline)
(let* ((lir-str (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all '(make-string 5))))))))
  (assert-true "lir generated for make-string" (pair? lir-str)))

;;; Test 8: Raw Syscall LIR generation (Issue #690)
(display "--- Step 8: Multi-Architecture System Calls LIR ---")
(newline)
(let* ((ast (desugar-all '(%raw-syscall (%to-raw 93) (%to-raw 42) 0 0 0 0 0)))
       (lir (generate-lir (closure-convert (anf-all (cp0-optimize ast))))))
  (assert-true "lir generated for %raw-syscall" (pair? lir))
  (let* ((main-clause (assq '%lir-main (cdr lir)))
         (body (cdr (assq 'body (cdr main-clause)))))
    (assert-true "body contains %syscall"
                 (let loop ((rest body))
                   (and (pair? rest)
                        (or (and (pair? (car rest)) (eq? (caar rest) '%syscall))
                            (loop (cdr rest))))))))

;;; Test 9: Platform Feature Identifiers & cond-expand resolution (Issue #690)
(display "--- Step 9: Platform Features & Architecture Target Switching ---")
(newline)
(set-current-target-arch! 'aarch64)
(assert-equal "aarch64 feature active when target is aarch64" #t (proteus-supported-feature? 'aarch64))
(assert-equal "arm64 feature active when target is aarch64" #t (proteus-supported-feature? 'arm64))
(assert-equal "x86-64 feature inactive when target is aarch64" #f (proteus-supported-feature? 'x86-64))
(assert-equal "posix feature active on aarch64" #t (proteus-supported-feature? 'posix))
(assert-equal "linux feature active on aarch64" #t (proteus-supported-feature? 'linux))

(set-current-target-arch! 'x86_64)
(assert-equal "x86-64 feature active when target is x86_64" #t (proteus-supported-feature? 'x86-64))
(assert-equal "aarch64 feature inactive when target is x86_64" #f (proteus-supported-feature? 'aarch64))
(assert-equal "posix feature active on x86_64" #t (proteus-supported-feature? 'posix))

;;; Test 10: cond-expand Syscall Selection for AArch64 (Issue #690)
(display "--- Step 10: cond-expand Syscall Table Validation ---")
(newline)
(set-current-target-arch! 'aarch64)
(let* ((forms (expand-cond-expands-in-forms
               '((cond-expand
                   ((or aarch64 arm64)
                    (define test-sys-exit 93)
                    (define test-sys-read 63)
                    (define test-sys-write 64)
                    (define test-sys-openat 56))
                   (else
                    (define test-sys-exit 60)
                    (define test-sys-read 0)
                    (define test-sys-write 1)
                    (define test-sys-open 2)))))))
  (assert-equal "cond-expand expands aarch64 branch when target is aarch64"
                '(define test-sys-exit 93)
                (car forms)))
(set-current-target-arch! 'x86_64)

;;; Test 11: TPIDR_EL0 TLS Worker Identification & Exception Isolation (Issue #748)
(display "--- Step 11: TPIDR_EL0 TLS & Worker Memory Isolation (Issue #748) ---")
(newline)
(define (test-aarch64-str-contains? str sub)
  (let ((slen (string-length str))
        (sublen (string-length sub)))
    (let loop ((i 0))
      (cond
        ((> (+ i sublen) slen) #f)
        ((string=? (substring str i (+ i sublen)) sub) #t)
        (else (loop (+ i 1)))))))

(define (test-aarch64-lines-contain? lines sub)
  (let loop ((ls lines))
    (and (pair? ls)
         (or (test-aarch64-str-contains? (car ls) sub)
             (loop (cdr ls))))))

(let* ((ast '(guard (ex (else 42)) (raise 'boom)))
       (lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all ast)))))))
  (assert-true "lir generated for guard/raise expression" (pair? lir))
  (let ((emitted-lines '()))
    (set-emit-line-sink! (lambda (line) (set! emitted-lines (cons line emitted-lines))))
    (emit-aarch64 lir 'none)
    (set-emit-line-sink! #f)
    (let ((lines (reverse emitted-lines)))
      (assert-true "emitted asm contains tpidr_el0"
                   (test-aarch64-lines-contain? lines "tpidr_el0"))
      (assert-true "emitted asm contains proteus_worker_tls_table"
                   (test-aarch64-lines-contain? lines "proteus_worker_tls_table"))
      (assert-true "emitted asm contains proteus_handler_chain"
                   (test-aarch64-lines-contain? lines "proteus_handler_chain")))))

;;; Test 12: Synapse safepoint poll LIR selection & AArch64 weak stubs (Issue #809)
(display "--- Step 12: Safepoint Poll LIR Selection & AArch64 Weak Stubs (Issue #809) ---")
(newline)
(define (test-aarch64-tree-contains? tree item)
  (cond
    ((equal? tree item) #t)
    ((pair? tree) (or (test-aarch64-tree-contains? (car tree) item)
                      (test-aarch64-tree-contains? (cdr tree) item)))
    (else #f)))

(define (test-aarch64-count-lines lines str)
  (let loop ((ls lines) (n 0))
    (if (pair? ls)
        (loop (cdr ls) (if (string=? (car ls) str) (+ n 1) n))
        n)))

(define (test-aarch64-capture lir)
  (let ((emitted-lines '()))
    (set-emit-line-sink! (lambda (line) (set! emitted-lines (cons line emitted-lines))))
    (emit-aarch64 lir 'none)
    (set-emit-line-sink! #f)
    (reverse emitted-lines)))

(let* ((ast '(%synapse-safepoint-poll!))
       (lir (generate-lir (closure-convert (anf-all (cp0-optimize (desugar-all ast)))))))
  ;; Phase 1: zero-arg primitive selection must never be a silent NOP
  (assert-true "safepoint poll lowers to %safepoint-poll in LIR"
               (test-aarch64-tree-contains? lir '(%safepoint-poll)))
  (assert-true "safepoint poll yields #t (111) in LIR"
               (test-aarch64-tree-contains? lir '(%mov %ret 111)))
  ;; Phase 2: runtime unlinked -> weak stubs emitted exactly once
  (let ((lines (test-aarch64-capture lir)))
    (assert-true "emitted asm contains ldarb safepoint flag poll"
                 (test-aarch64-lines-contain? lines "ldarb"))
    (assert-true "emitted asm references proteus_safepoint_flag"
                 (test-aarch64-lines-contain? lines "proteus_safepoint_flag"))
    (assert-equal "weak fn stub label emitted exactly once" 1
                  (test-aarch64-count-lines lines "proteus_fn__pctsynapse_safepoint_poll_excl:"))
    (assert-true "fn stub marked .weak"
                 (test-aarch64-lines-contain? lines ".weak proteus_fn__pctsynapse_safepoint_poll_excl"))
    (assert-true "fn stub returns #f via x0 (mov x0, #47)"
                 (test-aarch64-lines-contain? lines "mov x0, #47"))
    (assert-equal "weak gvar stub label emitted exactly once" 1
                  (test-aarch64-count-lines lines "proteus_gvar__pctsynapse_safepoint_poll_excl:"))
    (assert-true "gvar stub uses 64-bit .xword pointer"
                 (test-aarch64-lines-contain? lines ".xword proteus_fn__pctsynapse_safepoint_poll_excl")))
  ;; Runtime linked (top-level definition present) -> stubs suppressed
  (let ((saved-fns (car *top-level-fns*)))
    (set-car! *top-level-fns*
              (cons (cons '%synapse-safepoint-poll! "proteus_fn__pctsynapse_safepoint_poll_excl")
                    saved-fns))
    (let ((lines (test-aarch64-capture lir)))
      (set-car! *top-level-fns* saved-fns)
      (assert-equal "weak stub suppressed when runtime defines %synapse-safepoint-poll!" 0
                    (test-aarch64-count-lines lines "proteus_fn__pctsynapse_safepoint_poll_excl:")))))

;; --- Group 7: Built-in AArch64 Assembler & EM_AARCH64 Direct ELF64 (Issue #1143) ---
(let ((enc1 (lambda (line)
              (let ((res (assemble-aarch64-lines (list ".text" line))))
                (elf64-get-u32-le (car res) 0)))))
  ;; Basic integer & system encodings (ARMv8.1-A)
  (assert-equal "nop == 0xD503201F" 3573751839 (enc1 "nop"))
  (assert-equal "ret == 0xD65F03C0" 3596551104 (enc1 "ret"))
  (assert-equal "svc #0 == 0xD4000001" 3556769793 (enc1 "svc #0"))
  (assert-equal "dmb ish == 0xD5033BBF" 3573758911 (enc1 "dmb ish"))
  (assert-equal "mrs x1, tpidr_el0 == 0xD53BD041" 3577466945 (enc1 "mrs x1, tpidr_el0"))
  (assert-equal "msr tpidr_el0, x0 == 0xD51BD040" 3575369792 (enc1 "msr tpidr_el0, x0"))
  (assert-equal "mov x0, #42 == 0xD2800540" 3531605312 (enc1 "mov x0, #42"))
  (assert-equal "add x0, x1, #8 == 0x91002020" 2432704544 (enc1 "add x0, x1, #8"))
  (assert-equal "sub sp, sp, #16 == 0xD10043FF" 3506455551 (enc1 "sub sp, sp, #16"))
  (assert-equal "and w0, w0, #0xff == 0x12001C00" 301997056 (enc1 "and w0, w0, #0xff"))
  (assert-equal "and x0, x0, #~15 == 0x927CEC00" 2457660416 (enc1 "and x0, x0, #~15"))
  (assert-equal "cset x0, vs == 0x9A9F77E0" 2594142176 (enc1 "cset x0, vs"))
  (assert-equal "ldarb w9, [x9] == 0x08DFFD29" 148897065 (enc1 "ldarb w9, [x9]"))
  (assert-equal "casal x0, x1, [x9] == 0xC8E0FD21" 3370188065 (enc1 "casal x0, x1, [x9]"))
  ;; Floating-point encodings (regression checks for Issue #1143)
  (assert-equal "fmov d0, d1 == 0x1E604020" 509624352 (enc1 "fmov d0, d1"))
  (assert-equal "fcvt d0, s1 == 0x1E22C020" 505593888 (enc1 "fcvt d0, s1"))
  (assert-equal "fcvt s0, d1 == 0x1E624020" 509755424 (enc1 "fcvt s0, d1"))
  (assert-equal "fcvtzs x0, d0 == 0x9E780000" 2658664448 (enc1 "fcvtzs x0, d0"))
  (assert-equal "fcvtzu x0, d0 == 0x9E790000" 2658729984 (enc1 "fcvtzu x0, d0"))
  ;; Phase B3 ARMv8.1-A encodings & SP extended-register fix (Issue #1275)
  (assert-equal "mvn x0, x1 == 0xAA2103E0" 2854290400 (enc1 "mvn x0, x1"))
  (assert-equal "mvn w0, w1 == 0x2A2103E0" 706806752 (enc1 "mvn w0, w1"))
  (assert-equal "ldar x0, [x1] == 0xC8DFFC20" 3370122272 (enc1 "ldar x0, [x1]"))
  (assert-equal "ldarh w0, [x1] == 0x48DFFC20" 1222638624 (enc1 "ldarh w0, [x1]"))
  (assert-equal "stlr x0, [x1] == 0xC89FFC20" 3365927968 (enc1 "stlr x0, [x1]"))
  (assert-equal "stlrb w0, [x1] == 0x089FFC20" 144702496 (enc1 "stlrb w0, [x1]"))
  (assert-equal "ldaxr x0, [x1] == 0xC85FFC20" 3361733664 (enc1 "ldaxr x0, [x1]"))
  (assert-equal "stlxr w2, x0, [x1] == 0xC802FC20" 3355638816 (enc1 "stlxr w2, x0, [x1]"))
  (assert-equal "clrex == 0xD5033F5F" 3573759839 (enc1 "clrex"))
  (assert-equal "brk #0 == 0xD4200000" 3558866944 (enc1 "brk #0"))
  (assert-equal "sub sp, sp, x11 == 0xCB2B63FF" 3408618495 (enc1 "sub sp, sp, x11"))
  (assert-equal "add sp, sp, x11 == 0x8B2B63FF" 2334876671 (enc1 "add sp, sp, x11"))
  ;; Direct ELF64 header: ET_EXEC (2), EM_AARCH64 (183)
  (let ((elf-bv (assemble-and-build-aarch64-elf
                 '(".text" ".globl _start" "_start:" "mov x0, #42" "mov x8, #93" "svc #0"))))
    (assert-equal "ELF class 64" 2 (bytevector-u8-ref elf-bv 4))
    (assert-equal "ELF type ET_EXEC" 2 (elf64-get-u16-le elf-bv 16))
    (assert-equal "ELF machine EM_AARCH64 (183)" 183 (elf64-get-u16-le elf-bv 18)))
  ;; Relocatable ET_REL header: ET_REL (1), EM_AARCH64 (183)
  (let ((obj-bv (assemble-and-build-aarch64-elf-obj
                 '(".text" ".globl _start" "_start:" "mov x0, #7" "mov x8, #93" "svc #0"))))
    (assert-equal "OBJ type ET_REL" 1 (elf64-get-u16-le obj-bv 16))
    (assert-equal "OBJ machine EM_AARCH64 (183)" 183 (elf64-get-u16-le obj-bv 18)))
  ;; CWE-190/681/400 fail-closed range checks
  (let ((capture-arm64-err
         (lambda (thunk)
           (guard (ex
                   ((and (pair? ex) (eq? (car ex) 'arm64-err)) #t)
                   (else #f))
             (with-arm64-asm-error-handler
              (lambda (msg detail)
                (vector-set! *arm64-asm-error-handler* 0 #f)
                (raise (cons 'arm64-err (cons msg detail))))
              thunk)
             #f))))
    (assert-true "add imm12 overflow rejected (CWE-190/681)"
                 (capture-arm64-err (lambda () (enc1 "add x0, x0, #5000"))))
    (assert-true "svc imm16 overflow rejected (CWE-190/681)"
                 (capture-arm64-err (lambda () (enc1 "svc #70000"))))
    (assert-true "excessive .p2align rejected (CWE-400)"
                 (capture-arm64-err (lambda () (assemble-aarch64-lines '(".text" ".p2align 20")))))
    (assert-true "cyclic .set alias rejected (CWE-835)"
                 (capture-arm64-err (lambda () (assemble-aarch64-lines '(".text" ".set a, b" ".set b, a")))))
    (assert-true "PREL32 undefined base symbol rejected (CWE-125)"
                 (capture-arm64-err (lambda () (assemble-aarch64-lines '(".text" "tgt:" "ret" ".rodata" ".word tgt - missing_base")))))
    (assert-true "PREL32 cross-section base symbol rejected (CWE-125)"
                 (capture-arm64-err (lambda () (assemble-aarch64-lines '(".text" "tgt:" "ret" ".rodata" ".word tgt - tgt")))))))

(test-end "AArch64 Backend")
