;;; =======================================================================
;;; Advanced Embedded SAST/DAST Test Suite (Issue #1015 / DSN-33-45)
;;; Covers:
;;;   1. C99 CST Audit (CWE-134, CWE-190, CWE-195, CWE-676) & (ast-path / fix-hint)
;;;   2. MIR SSA Cross-Language Taint Tracking & Proof-Guided Instrumentation
;;;   3. Pass 160 --emit-hardened-c99 & --emit-libfuzzer-harness Compilation
;;;   4. 4-Way Differential Oracle (Now == LIR VM == Native ELF == Pass 160 C99)
;;;      with Metamorphic Mutations (Issue #1015 Phase 2A..3B)
;;; =======================================================================

(test-begin "Advanced Embedded SAST/DAST, Taint, Hardened C99 & 4-Way Oracle (#1015)")

(define *adv-tmp-dir* "build/adv_sast_dast_tmp")
(process-exec (list "mkdir" "-p" *adv-tmp-dir*))

(define *adv-seq* (cons 0 '()))
(define (adv-next-seq!)
  (let ((n (+ (car *adv-seq*) 1)))
    (set-car! *adv-seq* n)
    n))

(define (adv-tmp-path leaf)
  (let ((p (string-append *adv-tmp-dir* "/" leaf)))
    (if (not (diagnostic-safe-output-path? p))
        (error "Unsafe temp path" p))
    p))

(define (adv-write-lines path lines)
  (call-with-output-file path
    (lambda (p)
      (for-each (lambda (ln) (display ln p) (newline p)) lines))
    :if-exists :supersede))

(define (adv-string-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

;;; -----------------------------------------------------------------------
;;; Group 1: C99 Surface CST Audit (frontend-attopass) & Structured Diagnostics
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: C99 Surface CST Audit & Structured (ast-path / fix-hint) ---\n")

(reset-diagnostic-state!)
(sast-reset-violations!)
(set-diagnostic-format-mode! 'sexpr)
(if (not (%pass-verbose?))
    (set-diagnostic-suppress-output! #t))

;; Construct representative L_c_ast containing CWE-134, CWE-676, CWE-195, CWE-190
(let ((vuln-ast
       '(c-translation-unit
         (c-fn-def vuln_fn () (c-decl-id vuln_fn) ()
           (c-block
             ;; CWE-134: non-literal format string
             (c-expr-stmt (c-call (c-var-ref printf 0) (c-var-ref user_fmt 1)))
             ;; CWE-676: dangerous strcpy call
             (c-expr-stmt (c-call (c-var-ref strcpy 0) (c-var-ref dst 2) (c-var-ref src 3)))
             ;; CWE-195: signed negative cast to unsigned u32
             (c-expr-stmt (c-implicit-cast u32 (c-unop - (c-const "1"))))
             ;; CWE-190: narrowing cast on multiplication
             (c-expr-stmt (c-cast i32 (c-binop * (c-var-ref a 4) (c-var-ref b 5)))))))))
  (assert-equal "1.1 sast-audit-c99-ast returns #f on vulnerable AST"
                #f
                (sast-audit-c99-ast vuln-ast "tests/vuln_sample.c"))
  (assert-true "1.2 All 4 CWE categories reported (violations >= 4)"
               (>= (sast-violation-count) 4))
  (let* ((diags (reverse (diagnostic-collected-list)))
         (first-sexpr (format-diagnostic-sexpr (car diags)))
         (pretty-sexpr (format-diagnostic-sexpr-pretty (car diags)))
         (sarif-json (format-diagnostics-sarif-json)))
    (assert-true "1.3 First S-expr diagnostic includes ast-path"
                 (adv-string-contains? first-sexpr "(ast-path"))
    (assert-true "1.4 First S-expr diagnostic includes (fix-hint (patch ...))"
                 (and (adv-string-contains? first-sexpr "(fix-hint")
                      (adv-string-contains? first-sexpr "(patch")))
    (assert-true "1.4b Pretty S-expr indents fields across lines and round-trips identically"
                 (and (adv-string-contains? pretty-sexpr "\n  (code ")
                      (equal? (read (open-input-string first-sexpr))
                              (read (open-input-string pretty-sexpr)))))
    (assert-true "1.5 SARIF 2.1.0 includes SAST-CWE-134, SAST-CWE-195, SAST-CWE-190, SAST-MACRO-001"
                 (and (adv-string-contains? sarif-json "SAST-CWE-134")
                      (adv-string-contains? sarif-json "SAST-CWE-195")
                      (adv-string-contains? sarif-json "SAST-CWE-190")
                      (adv-string-contains? sarif-json "SAST-MACRO-001")))))

;; Clean C99 AST passes with 0 violations
(reset-diagnostic-state!)
(sast-reset-violations!)
(let ((clean-ast
       '(c-translation-unit
         (c-fn-def safe_fn () (c-decl-id safe_fn) ()
           (c-block
             (c-expr-stmt (c-call (c-var-ref printf 0) (c-str "%d\n") (c-const "42")))
             (c-return (c-const "0")))))))
  (assert-equal "1.6 Clean C99 AST passes sast-audit-c99-ast"
                #t
                (sast-audit-c99-ast clean-ast "tests/safe_sample.c"))
  (assert-equal "1.7 Clean C99 AST produces 0 violations"
                0
                (sast-violation-count)))

;;; -----------------------------------------------------------------------
;;; Group 2: MIR SSA Cross-Language Taint & Proof-Guided Instrumentation
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: MIR SSA Taint Tracking & Proof-Guided Selective Instrumentation ---\n")

(let* ((tainted-insts
        '((%c-call "gets" 0)
          (%add %tmp2 %ret 8)
          (%store (%mem %arg0 0) %tmp2)))
       (res (sast-analyze-mir-taint tainted-insts))
       (tainted-regs (car res))
       (sinks (cadr res)))
  (assert-true "2.1 %rax tainted by %c-call gets"
               (pair? (memq '%ret tainted-regs)))
  (assert-true "2.2 %rbx tainted via %add propagation"
               (pair? (memq '%tmp2 tainted-regs)))
  (assert-equal "2.3 Tainted %store sink captured"
                1
                (length sinks))
  (assert-equal "2.4 Proof-Guided predicate requires instrumentation on tainted sink"
                #t
                (sast-needs-instrumentation? (car sinks) 'unsafe_fn tainted-regs)))

;; Clean untainted sealed form needs zero instrumentation (CWE-345 check passes)
(let* ((inner '(%store (%mem %arg0 0) %arg4))
       (sealed (proof-make-seal '(bounds-safe) inner)))
  (assert-equal "2.5 Untainted proof-sealed op gets zero-overhead instrumentation=#f"
                #f
                (sast-needs-instrumentation? sealed 'safe_sealed_fn '())))

;; Forged %proof-seal must fail-closed (instrumentation=#t) & increment proof-error-count (CWE-345/807)
(let* ((prev-errs (proof-error-count))
       (forged-form (list '%proof-seal (vector '%proof-seal-cap) '(bounds-safe) '(%store (%mem %arg0 0) %arg4)))
       (needs-inst? (sast-needs-instrumentation? forged-form 'forged_fn '())))
  (assert-equal "2.6a Forged *proof-seal-cap* fails closed (instrumentation=#t)"
                #t
                needs-inst?)
  (assert-true "2.6b Forged *proof-seal-cap* recorded PROOF-CWE-807 error"
               (> (proof-error-count) prev-errs)))

;; Full LIR program audit reports SAST-CWE-20 on tainted FFI path and 0 on clean path
(reset-diagnostic-state!)
(sast-reset-violations!)
(let ((tainted-lir
       '(%lir-program
         (%lir-functions
          (%lir-function ffi_taint_sink ()
            (frame-size 32)
            (body
              (%c-call "getenv" 0)
              (%mov %arg1 %ret)
              (%store (%mem %arg0 0) %arg1)
              (%return 0))))
         (%lir-main (frame-size 0) (%return 0)))))
  (assert-equal "2.7 sast-audit-lir-program rejects tainted FFI sink"
                #f
                (sast-audit-lir-program tainted-lir))
  (assert-true "2.8 SAST-CWE-20 diagnostic recorded"
               (adv-string-contains? (format-diagnostics-sarif-json) "SAST-CWE-20")))

(reset-diagnostic-state!)
(sast-reset-violations!)
(let ((clean-lir
       '(%lir-program
         (%lir-functions
          (%lir-function safe_add ()
            (frame-size 16)
            (body
              (%mov %ret %arg0)
              (%add %ret %arg1)
              (%return %ret))))
         (%lir-main (frame-size 0) (%return 0)))))
  (assert-equal "2.9 Clean LIR passes sast-audit-lir-program with 0 false positives"
                #t
                (sast-audit-lir-program clean-lir))
  (assert-equal "2.10 Clean LIR violation count is 0"
                0
                (sast-violation-count)))

;;; -----------------------------------------------------------------------
;;; Group 3: Pass 160 --emit-hardened-c99 & --emit-libfuzzer-harness
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Pass 160 Hardened C99 & libFuzzer Harness Compilation ---\n")

(let* ((seq (adv-next-seq!))
       (c-path (adv-tmp-path (string-append "hardened_" (number->string seq) ".c")))
       (bin-path (adv-tmp-path (string-append "hardened_" (number->string seq) ".bin")))
       (obj-path (adv-tmp-path (string-append "hardened_" (number->string seq) "_fuzz.o")))
       (out-path (adv-tmp-path (string-append "hardened_" (number->string seq) ".out")))
       (lir (run-pass-pipeline '((let ((x 20) (y 22)) (+ x y))) #f #f))
       (lines-box (cons '() '())))
  (enable-c-hardened-mode!)
  (enable-c-libfuzzer-mode!)
  (with-emit-line-sink
   (lambda (line) (set-car! lines-box (cons line (car lines-box))))
   (lambda () (emit-c lir 'none)))
  (disable-c-libfuzzer-mode!)
  (disable-c-hardened-mode!)
  (let* ((lines (reverse (car lines-box)))
         (c-text (apply string-append (map (lambda (s) (string-append s "\n")) lines))))
    (assert-true "3.1 Hardened C99 contains PROTEUS_HARDENED_C99 and fuel/bounds helpers"
                 (and (adv-string-contains? c-text "#define PROTEUS_HARDENED_C99 1")
                      (adv-string-contains? c-text "proteus_fuel_tick")
                      (adv-string-contains? c-text "proteus_bounds_check")
                      (adv-string-contains? c-text "proteus_checked_add_i64")))
    (assert-true "3.2 libFuzzer harness mode emits PROTEUS_LIBFUZZER_HARNESS and LLVMFuzzerTestOneInput"
                 (and (adv-string-contains? c-text "#ifndef PROTEUS_LIBFUZZER_HARNESS")
                      (adv-string-contains? c-text "int LLVMFuzzerTestOneInput(")))
    (adv-write-lines c-path lines)
    (let ((cc-rc (process-exec (list "gcc" "-O1" "-Wall" c-path "-lm" "-o" bin-path))))
      (assert-equal "3.3 Hardened C99 compiles cleanly with gcc" 0 cc-rc))
    (let ((run-rc (process-exec (list "sh" "-c" (string-append "PROTEUS_PRINT_RESULT=1 " bin-path " > " out-path)))))
      (assert-equal "3.4 Hardened binary runs cleanly" 0 run-rc))
    (let ((res-val (call-with-input-file out-path (lambda (in) (read in)))))
      (assert-equal "3.5 Hardened binary outputs exact Scheme result 42" 42 res-val))
    (let ((fuzz-rc (process-exec (list "gcc" "-O1" "-Wall" "-DPROTEUS_LIBFUZZER_HARNESS" "-c" c-path "-o" obj-path))))
      (assert-equal "3.6 libFuzzer harness object compiles cleanly (-DPROTEUS_LIBFUZZER_HARNESS)" 0 fuzz-rc))))

;;; -----------------------------------------------------------------------
;;; Group 4: 4-Way Differential Oracle (Now == LIR VM == Native ELF == Pass 160 C99)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: 4-Way Differential Oracle + Metamorphic Mutations ---\n")

(define (adv-run-pass160-c99 expr)
  (let* ((seq (adv-next-seq!))
         (c-path (adv-tmp-path (string-append "o4_" (number->string seq) ".c")))
         (bin-path (adv-tmp-path (string-append "o4_" (number->string seq) ".bin")))
         (out-path (adv-tmp-path (string-append "o4_" (number->string seq) ".out")))
         (lir (run-pass-pipeline (list expr) #f #f))
         (lines-box (cons '() '())))
    (with-emit-line-sink
     (lambda (line) (set-car! lines-box (cons line (car lines-box))))
     (lambda () (emit-c lir 'none)))
    (adv-write-lines c-path (reverse (car lines-box)))
    (let ((cc-rc (process-exec (list "gcc" "-O1" c-path "-lm" "-o" bin-path))))
      (if (not (= cc-rc 0))
          (list 'trap 'gcc-failed)
          (let ((rc (process-exec (list "sh" "-c" (string-append "PROTEUS_PRINT_RESULT=1 " bin-path " > " out-path)))))
            (if (not (= rc 0))
                (list 'trap 'exec-failed)
                (list 'ok (call-with-input-file out-path (lambda (p) (read p))))))))))

(define (adv-run-native-x86 expr)
  (let* ((seq (adv-next-seq!))
         (s-path (adv-tmp-path (string-append "x4_" (number->string seq) ".s")))
         (o-path (adv-tmp-path (string-append "x4_" (number->string seq) ".o")))
         (bin-path (adv-tmp-path (string-append "x4_" (number->string seq) ".bin")))
         (out-path (adv-tmp-path (string-append "x4_" (number->string seq) ".out")))
         (lir (run-pass-pipeline (list expr) #f #f))
         (lines-box (cons '() '())))
    (with-emit-line-sink
     (lambda (line) (set-car! lines-box (cons line (car lines-box))))
     (lambda () (emit-x86-64 lir 'none)))
    (adv-write-lines s-path (reverse (car lines-box)))
    (let ((as-rc (process-exec (list "as" "--64" s-path "-o" o-path))))
      (if (not (= as-rc 0))
          (list 'trap 'as-failed)
          (let ((ld-rc (process-exec (list "ld" "-m" "elf_x86_64" "-static" o-path "-o" bin-path))))
            (if (not (= ld-rc 0))
                (list 'trap 'ld-failed)
                (let ((rc (process-exec (list "sh" "-c" (string-append "PROTEUS_PRINT_RESULT=1 " bin-path " > " out-path)))))
                  (if (not (= rc 0))
                      (list 'trap 'exec-failed)
                      (list 'ok (call-with-input-file out-path (lambda (p) (read p))))))))))))

(define (adv-run-4way-check label expr)
  (let* ((raw1 (eval-in-language 'L_core expr))
         (leg1 (if (ctfe-failure? raw1) (list 'trap raw1) (list 'ok raw1)))
         (lir (run-pass-pipeline (list expr) #f #f))
         (vm-res (eval-lir-dast-oracle lir 200000))
         (leg2 (if (eq? (car vm-res) 'ok)
                   (list 'ok (quotient (lir-vm-s64 (cadr vm-res)) 4))
                   (list 'trap vm-res)))
         (leg3 (adv-run-native-x86 expr))
         (leg4 (adv-run-pass160-c99 expr)))
    (assert-equal (string-append label " [Now == LIR VM]") leg1 leg2)
    (assert-equal (string-append label " [Now == Native ELF]") leg1 leg3)
    (assert-equal (string-append label " [Now == Pass 160 C99]") leg1 leg4)))

(let ((rng (make-peg-rng 101501))
      (seeds '((+ 17 25)
               (- (* 9 8) 30)
               (let ((a 6) (b 7)) (+ (* a b) (- b a)))
               (if (< 2 5) (+ (* 3 4) 5) 999))))
  (for-each
   (lambda (seed)
     (adv-run-4way-check "4.1 Base 4-way oracle" seed)
     ;; Strip stage-now wrapper when metamorphic chooses k>=4, keeping pure Scheme expression
     (let* ((mut (peg-fuzz-metamorphic-scheme seed rng))
            (clean-mut (if (and (pair? mut) (memq (car mut) '(stage-now)))
                           (list '+ seed 0)
                           (if (and (pair? mut) (eq? (car mut) 'begin))
                               seed
                               (if (and (pair? mut) (eq? (car mut) 'if) (pair? (cadr mut)) (eq? (caadr mut) 'stage-now))
                                   (list 'if '(< 1 2) seed '(+ 1 2))
                                   mut)))))
       (adv-run-4way-check "4.2 Metamorphic 4-way oracle" clean-mut)))
   seeds))

;;; -----------------------------------------------------------------------
;;; Group 5: Common MIR/LIR Taint & Constant-Time SAST Rule Pack (#1319)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Common MIR/LIR Taint & Constant-Time SAST Rule Pack (#1319) ---\n")

(define (adv-has-diag-code? code)
  (let loop ((ds (diagnostic-collected-list)))
    (and (pair? ds)
         (or (eq? (diagnostic-code (car ds)) code)
             (loop (cdr ds))))))

(define (adv-reset-sast!)
  (sast-rule-engine-reset!)
  (sast-enable-mir-taint-rules!)
  (sast-ensure-mir-taint-rules!)
  (reset-diagnostic-state!)
  (sast-reset-violations!))

;; 5.1 sast-analyze-mir-taint-ext 4-tuple API & backward compat
(let* ((insts '((%taint-source %tmp0)
                (%secret-source %rdi)
                (%cmp %tmp0 64)
                (%jump-cond jae L_ok)
                (%label L_ok)
                (%return 0)))
       (old-res (sast-analyze-mir-taint insts))
       (ext-res (sast-analyze-mir-taint-ext insts)))
  (assert-equal "5.1a Legacy sast-analyze-mir-taint keeps 2-element return" 2 (length old-res))
  (assert-equal "5.1b Extended sast-analyze-mir-taint-ext returns 4-tuple" 4 (length ext-res))
  (assert-true "5.1c ext-res reports tainted %tmp0" (pair? (memq '%tmp0 (list-ref ext-res 0))))
  (assert-true "5.1d ext-res reports secret %rdi" (pair? (memq '%rdi (list-ref ext-res 2))))
  (assert-true "5.1e ext-res reports bounds-checked %tmp0" (pair? (memq '%tmp0 (list-ref ext-res 3)))))

;; 5.2 SAST-TAINT-001-ALLOC-SIZE (CWE-789)
(adv-reset-sast!)
(let ((bad-alloc
       '(%lir-program
         (%lir-functions
          (%lir-function bad_alloc ()
            (frame-size 16)
            (body
              (%taint-source %tmp0)
              (%alloc %ret %tmp0 1)
              (%managed-alloc %tmp1 %tmp0 1)
              (%mov %arg0 %tmp0)
              (%c-call "malloc" 0)
              (%return %ret))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.2a Unchecked tainted %alloc/%managed-alloc/malloc rejected"
                (sast-audit-lir-program bad-alloc))
  (assert-true "5.2b Emits SAST-TAINT-001-ALLOC-SIZE"
               (adv-has-diag-code? 'SAST-TAINT-001-ALLOC-SIZE)))

(adv-reset-sast!)
(let ((good-alloc
       (list '%lir-program
             (list '%lir-functions
                   (list '%lir-function 'good_alloc '()
                         '(frame-size 16)
                         (list 'body
                               '(%taint-source %tmp0)
                               '(%cmp %tmp0 1024)
                               '(%jump-cond jae L_err)
                               '(%alloc %ret %tmp0 1)
                               '(%mov %arg0 %tmp0)
                               '(%c-call "malloc" 0)
                               '(%label L_err)
                               '(%return %ret)))
                   (list '%lir-function 'good_alloc_scheme_bool '()
                         '(frame-size 16)
                         (list 'body
                               '(%taint-source %tmp0)
                               '(%cmp %tmp0 1024)
                               '(%set-boolean %tmp1 lt)
                               '(%jump-if-false %tmp1 L_err2)
                               '(%managed-alloc %ret %tmp0 1)
                               '(%label L_err2)
                               '(%return %ret)))
                   (list '%lir-function 'good_alloc_sealed '()
                         '(frame-size 16)
                         (list 'body
                               '(%taint-source %tmp0)
                               (proof-make-seal '(:bounds-checked) '(%alloc %ret %tmp0 1))
                               '(%return %ret))))
             '(%lir-main (frame-size 0) (body (%return 0))))))
  (assert-true "5.2c Bounds-checked and genuinely sealed allocs pass"
               (sast-audit-lir-program good-alloc))
  (assert-false "5.2d Zero SAST-TAINT-001-ALLOC-SIZE false positives"
                (adv-has-diag-code? 'SAST-TAINT-001-ALLOC-SIZE)))

;; 5.3 SAST-TAINT-002-INDEX (CWE-129)
(adv-reset-sast!)
(let ((bad-idx
       '(%lir-program
         (%lir-functions
          (%lir-function bad_idx ()
            (frame-size 32)
            (body
              (%taint-source %tmp0)
              (%load %ret %arg0 %tmp0)
              (%store-typed i64 %arg0 %tmp0 %tmp1)
              (%return %ret))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.3a Unchecked tainted memory index rejected"
                (sast-audit-lir-program bad-idx))
  (assert-true "5.3b Emits SAST-TAINT-002-INDEX"
               (adv-has-diag-code? 'SAST-TAINT-002-INDEX)))

(adv-reset-sast!)
(let ((good-idx
       (list '%lir-program
             (list '%lir-functions
                   (list '%lir-function 'good_idx '()
                         '(frame-size 32)
                         (list 'body
                               '(%taint-source %tmp0)
                               '(%store-typed i64 %sp -8 %tmp0)
                               '(%load-typed i64 %tmp1 %sp -8)
                               '(%cmp %tmp1 16)
                               '(%jump-cond jae L_oob)
                               '(%load %ret %arg0 %tmp1)
                               (proof-make-seal '(:bounds-checked) '(%store %arg0 %tmp0 %ret))
                               '(%label L_oob)
                               '(%return %ret))))
             '(%lir-main (frame-size 0) (body (%return 0))))))
  (assert-true "5.3c Stack spill, checked index, and sealed store pass"
               (sast-audit-lir-program good-idx))
  (assert-false "5.3d Zero SAST-TAINT-002-INDEX false positives"
                (adv-has-diag-code? 'SAST-TAINT-002-INDEX)))

;; 5.4 SAST-TAINT-003-IND-CALL (CWE-94)
(adv-reset-sast!)
(let ((bad-icall
       '(%lir-program
         (%lir-functions
          (%lir-function bad_icall ()
            (frame-size 16)
            (body
              (%taint-source %tmp1)
              (%call-indirect %tmp1 0)
              (%return %ret))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.4a Tainted %call-indirect target rejected"
                (sast-audit-lir-program bad-icall))
  (assert-true "5.4b Emits SAST-TAINT-003-IND-CALL"
               (adv-has-diag-code? 'SAST-TAINT-003-IND-CALL)))

(adv-reset-sast!)
(let ((good-icall
       '(%lir-program
         (%lir-functions
          (%lir-function good_icall ()
            (frame-size 16)
            (body
              (%call-indirect %tmp1 0)
              (%taint-source %tmp2)
              (%cmp %tmp2 4096)
              (%jump-cond jne L_deny)
              (%call-indirect %tmp2 0)
              (%label L_deny)
              (%return %ret))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-true "5.4c Untainted & allowlist-checked %call-indirect pass"
               (sast-audit-lir-program good-icall))
  (assert-false "5.4d Zero SAST-TAINT-003-IND-CALL false positives"
                (adv-has-diag-code? 'SAST-TAINT-003-IND-CALL)))

;; 5.5 SAST-CRYPTO-001-TIMING (CWE-208)
(adv-reset-sast!)
(let ((bad-ct-branch
       '(%lir-program
         (%lir-functions
          (%lir-function bad_ct_branch ()
            (frame-size 16)
            (body
              (%secret-source %rdi)
              (%cmp %rdi %rsi)
              (%jump-cond jne L_leak)
              (%return 0)
              (%label L_leak)
              (%return 1))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.5a Secret-dependent %jump-cond rejected"
                (sast-audit-lir-program bad-ct-branch))
  (assert-true "5.5b Emits SAST-CRYPTO-001-TIMING on branch"
               (adv-has-diag-code? 'SAST-CRYPTO-001-TIMING)))

(adv-reset-sast!)
(let ((bad-ct-sbox
       '(%lir-program
         (%lir-functions
          (%lir-function bad_ct_sbox ()
            (frame-size 16)
            (:secret %rdi)
            (body
              (%mov %r8 %rdx)
              (%add %r8 %rdi)
              (%load %ret %r8 0)
              (%return %ret))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.5c Secret-indexed S-box %load (via :secret fact) rejected"
                (sast-audit-lir-program bad-ct-sbox))
  (assert-true "5.5d Emits SAST-CRYPTO-001-TIMING on S-box lookup"
               (adv-has-diag-code? 'SAST-CRYPTO-001-TIMING)))

(adv-reset-sast!)
(let ((bad-ct-cmov-branch
       '(%lir-program
         (%lir-functions
          (%lir-function bad_ct_cmov_branch ()
            (frame-size 16)
            (body
              (%secret-source %rdi)
              (%cmp %rdi 0)
              (%mov %rax 0)
              (%mov %r9 1)
              (%cmovne %rax %r9)
              (%cmp %rax 0)
              (%jump-cond jne L_leak)
              (%return 0)
              (%label L_leak)
              (%return 1))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-false "5.5e Secret-tainted %cmovne flowing into branch rejected"
                (sast-audit-lir-program bad-ct-cmov-branch))
  (assert-true "5.5f Emits SAST-CRYPTO-001-TIMING on cmov->branch leak"
               (adv-has-diag-code? 'SAST-CRYPTO-001-TIMING)))

(adv-reset-sast!)
(let ((good-ct
       (list '%lir-program
             (list '%lir-functions
                   (list '%lir-function 'good_ct_cmov '()
                         '(frame-size 16)
                         '(:secret %rdi %rsi)
                         (list 'body
                               '(%store-typed i64 %sp -8 %rdi)
                               '(%load-typed i64 %r10 %sp -8)
                               '(%xor %r10 %rsi)
                               '(%cmp %r10 0)
                               '(%mov %rax 0)
                               '(%mov %r9 1)
                               '(%cmovne %rax %r9)
                               '(%xor %r11 %rdi %rdi)
                               '(%cmp %r11 0)
                               '(%jump-cond jne L_never)
                               (proof-make-seal '(:constant-time) '(%load %tmp0 %arg0 %rdi))
                               '(%label L_never)
                               '(%return %rax))))
             '(%lir-main (frame-size 0) (body (%return 0))))))
  (assert-true "5.5g Branchless xor/cmov, self-cancel, stack spill, and sealed :constant-time pass"
               (sast-audit-lir-program good-ct))
  (assert-false "5.5h Zero SAST-CRYPTO-001-TIMING false positives"
                (adv-has-diag-code? 'SAST-CRYPTO-001-TIMING)))

;; 5.6 Cross-Frontend E2E: C99 Lowering & Scheme Lowering
(adv-reset-sast!)
(let ((c99-bad-alloc
       (c99-compile-string-to-lir
        "char *getenv(const char *k); int atoi(const char *s); void *malloc(unsigned long n);
         void *vuln(void) {
             char *s = getenv(\"SZ\");
             int n = atoi(s);
             return malloc((unsigned long)n);
         }"
        "<taint_c99_bad_alloc>"
        '((opt-level . 0)))))
  (assert-false "5.6a C99 E2E getenv->atoi->malloc without guard rejected"
                (sast-audit-lir-program c99-bad-alloc))
  (assert-true "5.6b C99 E2E emits SAST-TAINT-001-ALLOC-SIZE"
               (adv-has-diag-code? 'SAST-TAINT-001-ALLOC-SIZE)))

(adv-reset-sast!)
(let ((c99-good-alloc
       (c99-compile-string-to-lir
        "char *getenv(const char *k); int atoi(const char *s); void *malloc(unsigned long n);
         void *safe_alloc(void) {
             char *s = getenv(\"SZ\");
             int n = atoi(s);
             if (n <= 0 || n > 1024) return 0;
             return malloc((unsigned long)n);
         }"
        "<taint_c99_good_alloc>"
        '((opt-level . 0)))))
  (sast-audit-lir-program c99-good-alloc)
  (assert-false "5.6c C99 E2E guarded getenv->atoi->malloc produces 0 SAST-TAINT-001-ALLOC-SIZE"
                (adv-has-diag-code? 'SAST-TAINT-001-ALLOC-SIZE)))

(adv-reset-sast!)
(let* ((scheme-clean-lir (run-pass-pipeline '((define (add1 x) (+ x 1)) (add1 41)) #f #f))
       (scheme-bad-lir
        (list '%lir-program
              (list '%lir-functions
                    (list '%lir-function 'scheme_tainted_alloc '()
                          '(frame-size 32)
                          (list 'body
                                '(%taint-source %tmp0)
                                '(%alloc %ret %tmp0 1)
                                '(%load %tmp1 %arg0 %tmp0)
                                '(%return %tmp1))))
              '(%lir-main (frame-size 0) (body (%return 0))))))
  (assert-true "5.6d Scheme E2E lowered clean program passes sast-audit-lir-program"
               (sast-audit-lir-program scheme-clean-lir))
  (assert-equal "5.6e Scheme E2E clean program has 0 violations"
                0 (sast-violation-count))
  (assert-false "5.6f Scheme E2E tainted %alloc/%load rejected"
                (sast-audit-lir-program scheme-bad-lir))
  (assert-true "5.6g Scheme E2E emits SAST-TAINT-001-ALLOC-SIZE and SAST-TAINT-002-INDEX"
               (and (adv-has-diag-code? 'SAST-TAINT-001-ALLOC-SIZE)
                    (adv-has-diag-code? 'SAST-TAINT-002-INDEX))))

;; 5.7 Combined SARIF 2.1.0 check covering all 4 rules & CWEs
(adv-reset-sast!)
(let ((all4-lir
       '(%lir-program
         (%lir-functions
          (%lir-function all4_vuln ()
            (frame-size 32)
            (body
              (%taint-source %tmp0)
              (%secret-source %rdi)
              (%alloc %ret %tmp0 1)
              (%load %tmp1 %arg0 %tmp0)
              (%call-indirect %tmp0 0)
              (%cmp %rdi 0)
              (%jump-cond jne L_end)
              (%label L_end)
              (%return 0))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (sast-audit-lir-program all4-lir)
  (let ((sarif (format-diagnostics-sarif-json)))
    (assert-true "5.7a SARIF contains all 4 ruleIds"
                 (and (adv-string-contains? sarif "SAST-TAINT-001-ALLOC-SIZE")
                      (adv-string-contains? sarif "SAST-TAINT-002-INDEX")
                      (adv-string-contains? sarif "SAST-TAINT-003-IND-CALL")
                      (adv-string-contains? sarif "SAST-CRYPTO-001-TIMING")))
    (assert-true "5.7b SARIF contains all 4 CWE tags (789, 129, 94, 208)"
                 (and (adv-string-contains? sarif "\"cwe\":\"CWE-789\"")
                      (adv-string-contains? sarif "\"cwe\":\"CWE-129\"")
                      (adv-string-contains? sarif "\"cwe\":\"CWE-94\"")
                      (adv-string-contains? sarif "\"cwe\":\"CWE-208\"")))))

(set-diagnostic-suppress-output! #f)
(process-exec (list "rm" "-rf" *adv-tmp-dir*))
(test-end)
