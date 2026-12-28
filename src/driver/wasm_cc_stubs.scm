;;; =======================================================================
;;; Proteus Wasm32 C99 Compiler & LIR VM Feature-Gate Stubs (Issue #1237)
;;; Minimal disabled-feature hooks for excluded compiler modules
;;; (eval_in_language, Braun SSA pass, and pass-level TV registry).
;;; All arities verified by scripts/verify_wasm_stubs_parity.py.
;;; =======================================================================

(define (register-case-a-lir-vm-runner! runner-proc) #f)
(define (lir-to-mir-ssa ir) ir)
(define (proof-mint-c99-bce-seal!) #f)
(define (proof-make-seal attrs expr) expr)
(define (proof-reset-fn-disjoint-bases!) #f)
(define (proof-record-fn-disjoint-bases! fn-name pairs) #f)
(define (proof-fn-has-disjoint-bases? fn-name) #f)

;; Excluded pass_manager hook cells populated by c99_lower_{mir,abi,inline_asm}.scm
(define *c99-lower-mir-hook* (cons (lambda (ir) ir) '()))
(define *c99-lower-abi-hook* (cons (lambda (ir) ir) '()))
(define *c99-lower-inline-asm-hook* (cons (lambda (ir) ir) '()))

;; Metadata cells populated by c99_lower_abi.scm for excluded 133a_lir_window_dse.scm
(define *c99-fn-gpr-args* (cons '() '()))
(define *c99-i32-ret-fns* (cons '() '()))
(define *c99-ret-rdx-fns* (cons '() '()))
(define *c99-void-fns* (cons '() '()))
(define *proof-seal-cap* (make-vector 1 '%proof-seal-cap))
