;;; =======================================================================
;;; Proteus Wasm32 Codegen Preview Feature-Gate Stubs (Issue #1236)
;;; Minimal disabled-feature hooks for excluded heavy modules (Axiom solvers,
;;; nanopass/verifier, annotator/rtyper, eval_in_language, pass_manager, and
;;; x86-64 peephole passes). All other shared helpers are compiled directly
;;; from SSOT modules and dead-stripped via --wasm-ld --gc-sections.
;;; =======================================================================

;; Empty stdlib source bundle stubs (text preview does not link Wasm stdlib.o)
(define *proteus-stdlib-bundle-blob* "")
(define *proteus-stdlib-bundle-index* '())

;; Axiom proof & pass-manager hooks (excluded COMPILER_BASE_PROOF)
(define (proof-seal-inner expr) (cadddr expr))
(define (proof-valid-seal? expr) #f)
(define (proof-report-forged-seal! expr) #f)
(define (proof-seal-has-attr? expr attr) #f)
(define (proof-record-scheme-bce!) #f)
(define (proof-mint-bce-site-token! tag-sym) #f)
(define (proof-valid-bce-site-token? tok) #f)
(define (proof-reset-fn-disjoint-bases!) #f)
(define (proof-record-fn-disjoint-bases! fn-name pairs) #f)
(define (proof-fn-has-disjoint-bases? fn-name) #f)
(define (frontend-dirty-mask) #f)

;; CTFE environment & nanopass verifier hooks (excluded eval_in_language / verifier)
(define (ctfe-env-lookup env var) #f)
(define (verifier-enabled?) #f)
(define (verifier-error pass msg ast) (error msg))

;; CFA & RTyper unboxed hooks (excluded 080_annotator / 090_rtyper)
(define (get-cfa-singleton-target op) #f)
(define (get-cfa-lambda-info id) #f)
(define (cfa-lam-arity info) 0)
(define (cfa-lam-owner info) #f)
(define (unboxed-fn? name) #f)
(define (unboxed-ret-fn? name) #f)
(define (record-unboxed-fn! name) #f)
(define (record-unboxed-ret-fn! name) #f)

;; Excluded pass_manager & x86-64 peephole hooks (keep preview lean)
(define (pipeline-disabled-passes) '(x86-peephole))
(define (pipeline-print-after-all?) #f)
(define (pipeline-dump-ir) #f)
(define (dump-pass-ir pass-id stage ast) #f)
(define (current-time-monotonic-us) 0)
(define (optimize-x86-peephole prog) prog)
(define (optimize-aarch64-peephole asm-ast) asm-ast)
(define (lir-func-frame-layout fn) #f)
(define (lir-frame-layout-ref layout key default) default)

;; Polyglot FFI hooks (excluded 011_polyglot_ffi.scm / 124b_lir_foreign_call.scm; keep browser Wasm lean)
(define (expand-import-c-form form)
  (error "POLYGLOT-001: import-c is not available in browser Wasm build" form))
(define (polyglot-expand-define-foreign-with-helpers form)
  (error "POLYGLOT-001: define-foreign is not available in browser Wasm build" form))
(define (lir-compile-c-call expr si env tail?)
  (error "POLYGLOT-001: %c-call is not available in browser Wasm build" expr))
(define (lir-compile-foreign-call-expr expr si env tail?)
  (error "POLYGLOT-001: %call-foreign is not available in browser Wasm build" expr))
