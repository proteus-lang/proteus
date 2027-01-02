;;; =======================================================================
;;; Test Suite: Engineering Third Futamura Projection (Issue #1396)
;;;   - define-lir-picopass metadata registration & target filtering
;;;   - CWE-20 invalid :target / unknown keyword rejection
;;;   - fuse-window-rules & fuse-cfg-rules single-pass synthesis
;;;     (L_lir_core, L_mir_ssa, L_asm_x86_64, L_asm_aarch64)
;;;   - CWE-400 bounded convergence on oscillating rewrite rules
;;;   - picopass-enabled? bisection toggling
;;;   - Axiom verify-synthesized-lir-picopass-rules (W=4/8 exhaustive)
;;; =======================================================================

(define *lp-pass* (cons 0 '()))
(define *lp-fail* (cons 0 '()))

(define (lp-assert! name ok detail)
  (if ok
      (begin
        (set-car! *lp-pass* (+ (car *lp-pass*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (set-car! *lp-fail* (+ (car *lp-fail*) 1))
        (display "  [FAIL] ")
        (display name)
        (display " -- ")
        (write detail)
        (newline))))

(display "=== Test Suite: LIR/Backend Picopass Synthesis (Issue #1396) ===\n")

;;; -----------------------------------------------------------------------
;;; Group 1: *nanopass-lir-rules* Registry & Target Filtering
;;; -----------------------------------------------------------------------
(display "--- Group 1: define-lir-picopass Metadata Registry ---\n")

(let ((all-rules (nanopass-list-lir-rules)))
  (lp-assert! "1.1 all-rules non-empty (>= 19 synthesized rules)"
              (>= (length all-rules) 19)
              (length all-rules)))

(let ((lir-rules (nanopass-filter-lir-rules-by-target 'lir))
      (mir-rules (nanopass-filter-lir-rules-by-target 'mir-ssa))
      (x86-rules (nanopass-filter-lir-rules-by-target 'x86-64))
      (arm-rules (nanopass-filter-lir-rules-by-target 'aarch64)))
  (lp-assert! "1.2 target=lir contains branch fusion + dse + c99 rules"
              (>= (length lir-rules) 7)
              (length lir-rules))
  (lp-assert! "1.3 target=mir-ssa contains 6 algebraic/move rules"
              (= (length mir-rules) 6)
              (length mir-rules))
  (lp-assert! "1.4 target=x86-64 contains 3 regmem rules"
              (>= (length x86-rules) 3)
              (length x86-rules))
  (lp-assert! "1.5 target=aarch64 contains 8 peephole rules"
              (>= (length arm-rules) 8)
              (length arm-rules)))

(let ((d-c99 (nanopass-lookup-lir-rule 'rule-c99-local-addr-self-lea-load))
      (d-arm (nanopass-lookup-lir-rule 'rule-arm64-cmp-zero-cbz-fusion)))
  (lp-assert! "1.6 c99-only metadata preserved"
              (and (nanopass-lir-rule-descriptor? d-c99)
                   (nanopass-lir-rule-c99-only d-c99)
                   (nanopass-lir-rule-liveness-guard d-c99))
              d-c99)
  (lp-assert! "1.7 flags-guard & liveness-guard metadata preserved"
              (and (nanopass-lir-rule-descriptor? d-arm)
                   (nanopass-lir-rule-flags-guard d-arm)
                   (nanopass-lir-rule-liveness-guard d-arm))
              d-arm))

;;; -----------------------------------------------------------------------
;;; Group 2: CWE-20 Invalid :target & Keyword Rejection
;;; -----------------------------------------------------------------------
(display "--- Group 2: CWE-20 DSL Validation ---\n")

(lp-assert! "2.1 nanopass-lir-valid-target? whitelist"
            (and (nanopass-lir-valid-target? 'lir)
                 (nanopass-lir-valid-target? 'mir-ssa)
                 (nanopass-lir-valid-target? 'x86-64)
                 (nanopass-lir-valid-target? 'aarch64)
                 (not (nanopass-lir-valid-target? 'riscv))
                 (not (nanopass-lir-valid-target? "lir")))
            'valid-target)

(let ((bad-target-res
       (nanopass-validate-lir-picopass-form
        '(define-lir-picopass rule-bad-t :target 'mips (InstWindow (((nop) . ,r) r)))))
      (bad-kw-res
       (nanopass-validate-lir-picopass-form
        '(define-lir-picopass rule-bad-k :target 'lir :bogus #t (InstWindow (((nop) . ,r) r)))))
      (bad-form-res
       (nanopass-validate-lir-picopass-form '(define-lir-picopass)))
      (ok-res
       (nanopass-validate-lir-picopass-form
        '(define-lir-picopass rule-ok :target 'mir-ssa :flags-guard #t (InstWindow (((nop) . ,r) r))))))
  (lp-assert! "2.2 rejects invalid :target (LIR-PICO-001)"
              (and (pair? bad-target-res)
                   (eq? (car bad-target-res) 'err)
                   (eq? (cadr bad-target-res) 'LIR-PICO-001))
              bad-target-res)
  (lp-assert! "2.3 rejects unknown keyword (LIR-PICO-003)"
              (and (pair? bad-kw-res)
                   (eq? (car bad-kw-res) 'err)
                   (eq? (cadr bad-kw-res) 'LIR-PICO-003))
              bad-kw-res)
  (lp-assert! "2.4 rejects malformed form (LIR-PICO-002) & accepts valid form"
              (and (pair? bad-form-res)
                   (eq? (car bad-form-res) 'err)
                   (eq? (cadr bad-form-res) 'LIR-PICO-002)
                   (pair? ok-res)
                   (eq? (car ok-res) 'ok)
                   (eq? (cadr ok-res) 'rule-ok)
                   (eq? (caddr ok-res) 'mir-ssa))
              (list bad-form-res ok-res)))

;;; -----------------------------------------------------------------------
;;; Group 3: fuse-cfg-rules Synthesis over L_mir_ssa %block Lists
;;; -----------------------------------------------------------------------
(display "--- Group 3: fuse-cfg-rules Basic-Block CFG Synthesis ---\n")

(let* ((mir-prog
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%lir-function foo (params x) (frame-size 0)
             (body
              (%block .L0 ()
                (%mov (%reg v1) (%reg v1))
                (%add (%reg v2) (%reg v2) 0)
                (%sub (%reg v3) (%reg v3) 0)
                (%mul (%reg v4) (%reg v4) 1)
                (%bit-xor (%reg v5) (%reg v5) 0)
                (%bit-or (%reg v6) (%reg v6) 0)
                (%add (%reg v7) (%reg v1) 0)
                (%return (%reg v7))))))
          (%lir-main (frame-size 0) (body))))
       (opt (mir-ssa-declarative-peephole mir-prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (blk (cadr (assq 'body (cddr fn))))
       (insts (cdddr blk)))
  (lp-assert! "3.1 preserves %block label and params header"
              (and (eq? (car blk) '%block)
                   (eq? (cadr blk) '.L0)
                   (equal? (caddr blk) '()))
              blk)
  (lp-assert! "3.2 eliminates all 6 identity ops & rewrites v7 add->mov"
              (equal? insts
                      '((%mov (%reg v7) (%reg v1))
                        (%return (%reg v7))))
              insts))

;; Malformed / non-block input falls through safely (CWE-20)
(let ((raw '(not-a-cfg 1 2 3)))
  (lp-assert! "3.3 non-CFG input preserved unchanged"
              (eq? (mir-ssa-declarative-peephole raw) raw)
              raw))

;;; -----------------------------------------------------------------------
;;; Group 4: fuse-window-rules Synthesis (128 / 133a / 133d2 / 143c5 / 153)
;;; -----------------------------------------------------------------------
(display "--- Group 4: Synthesized Window Passes ---\n")

(let ((res-dse (%lir-window-dse-declarative
                '((%store %sp -8 %rax)
                  (%load %rax %sp -8)
                  (%mov %rbx %rbx)
                  (%return)))))
  (lp-assert! "4.1 Pass 133a declarative window eliminates self store-load & self-mov"
              (equal? res-dse '((%store %sp -8 %rax) (%return)))
              res-dse))

(let ((res-c99 (%c99-local-addr-declarative-window
                '((%lea-stack %rax -16)
                  (%load %rax %rax 0)
                  (%mov %rcx %rdx)
                  (%mov %rcx %r8)
                  (%return)))))
  (lp-assert! "4.2 Pass 133d2 C99 declarative window folds lea+load & dead mov"
              (equal? res-c99 '((%load %rax %sp -16) (%mov %rcx %r8) (%return)))
              res-c99))

(let ((res-x86 (%x86-regmem-declarative-window
                '((mov rax rbx)
                  (test rax rax)
                  (mov rcx rdx)
                  (mov rcx rcx)
                  (add r8 0)
                  (ret)))))
  (lp-assert! "4.3 Pass 143c5 declarative x86-64 window folds copy-test, zext32, add-0"
              (equal? res-x86 '((mov rax rbx) (test rbx rbx) (mov rcx rdx) (ret)))
              res-x86))

(let ((res-arm (%aarch64-peephole-window-pass
                '((mov x1 x1)
                  (mov w1 w1)
                  (mov x2 x3)
                  (mov x3 x2)
                  (mul x4 x5 x6)
                  (add x4 x4 x7)
                  (cmp x4 0)
                  (b.cc eq .L_done)
                  (b .L_next)
                  (%label .L_next)
                  (ret)))))
  (lp-assert! "4.4 Pass 153 declarative AArch64 window preserves mov w1 w1 & fuses madd/cbz/b"
              (equal? res-arm
                      '((mov w1 w1)
                        (mov x2 x3)
                        (madd x4 x5 x6 x7)
                        (cbz x4 .L_done)
                        (%label .L_next)
                        (ret)))
              res-arm))

;;; -----------------------------------------------------------------------
;;; Group 5: CWE-400 Bounded Convergence & Picopass Bisection Toggle
;;; -----------------------------------------------------------------------
(display "--- Group 5: CWE-400 Fuel Bound & Bisection Toggle ---\n")

(let ((osc-res (nanopass-sliding-window-fixpoint
                (lambda (xs)
                  (if (and (pair? xs) (pair? (car xs)))
                      (cond
                        ((eq? (caar xs) 'A) (cons #t (cons '(B) (cdr xs))))
                        ((eq? (caar xs) 'B) (cons #t (cons '(A) (cdr xs))))
                        (else #f))
                      #f))
                '((A)))))
  (lp-assert! "5.1 oscillating rewrite terminates within bounded fuel"
              (and (pair? osc-res) (pair? (car osc-res)) (memq (caar osc-res) '(A B)))
              osc-res))

(disable-picopass! 'rule-arm64-self-mov-elim)
(let ((dis-res (%aarch64-peephole-window-pass '((mov x1 x1) (ret)))))
  (enable-picopass! 'rule-arm64-self-mov-elim)
  (lp-assert! "5.2 picopass-enabled? bisection disables rule cleanly"
              (equal? dis-res '((mov x1 x1) (ret)))
              dis-res))

;;; -----------------------------------------------------------------------
;;; Group 6: Axiom Equivalence Verification Bridge
;;; -----------------------------------------------------------------------
(display "--- Group 6: Axiom verify-synthesized-lir-picopass-rules ---\n")

(let* ((exported (nanopass-export-lir-rules-for-axiom))
       (res4 (verify-synthesized-lir-picopass-rules 4))
       (res8 (verify-synthesized-lir-picopass-rules 8)))
  (lp-assert! "6.1 exported >= 9 Axiom-checkable rules"
              (>= (length exported) 9)
              (length exported))
  (lp-assert! "6.2 W=4 exhaustive Axiom verification 100% PASS"
              (and (pair? res4) (eq? (car res4) 'ok))
              res4)
  (lp-assert! "6.3 W=8 exhaustive Axiom verification 100% PASS"
              (and (pair? res8) (eq? (car res8) 'ok))
              res8))

(display "=== Result: ")
(display (car *lp-pass*))
(display " passed, ")
(display (car *lp-fail*))
(display " failed ===\n")

(if (> (car *lp-fail*) 0)
    (exit 1))
