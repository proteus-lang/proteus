;;; =======================================================================
;;; Proteus Wasm32 Slim Compiler Feature-Gate Stubs (Issue #1195 / #1200 / #1201)
;;; Minimal disabled-feature hooks for excluded heavy modules (Axiom solvers,
;;; nanopass/verifier, annotator/rtyper, eval_in_language). All other shared
;;; helpers are compiled directly from SSOT modules and dead-stripped via
;;; --wasm-ld --gc-sections.
;;; =======================================================================

;; Empty stdlib source bundle stubs (Issue #1198 uses precompiled stdlib.wasm.o)
(define *proteus-stdlib-bundle-blob* "")
(define *proteus-stdlib-bundle-index* '())

;; Axiom proof & pass-manager hooks (excluded COMPILER_BASE_PROOF)
(define (proof-seal-inner expr) (cadddr expr))
(define (proof-make-seal attrs expr) expr)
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

;; Typed LIR machine-type predicates (excluded lir_semantics.scm; used by 131_lir_safepoint.scm)
(define (lir-canonical-machine-type? mty)
  (if (memq mty '(bool i8 i16 i32 i64 u8 u16 u32 u64 f32 f64 f80 v128 ptr raw-bits scheme-val)) #t #f))
(define (lir-mty-gc-traced? mty) (eq? mty 'scheme-val))

;; CTFE environment & nanopass verifier hooks (excluded eval_in_language / verifier)
(define (ctfe-env-lookup env var) #f)
(define (ctfe-pure-prim? op) #f)
(define (eval-in-language lang expr) #f)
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

;; Polyglot FFI hooks (excluded 011_polyglot_ffi.scm / 124b_lir_foreign_call.scm; keep browser Wasm lean)
(define (expand-import-c-form form)
  (error "POLYGLOT-001: import-c is not available in browser Wasm build" form))
(define (polyglot-expand-define-foreign-with-helpers form)
  (error "POLYGLOT-001: define-foreign is not available in browser Wasm build" form))
(define (lir-compile-c-call expr si env tail?)
  (error "POLYGLOT-001: %c-call is not available in browser Wasm build" expr))
(define (lir-compile-foreign-call-expr expr si env tail?)
  (error "POLYGLOT-001: %call-foreign is not available in browser Wasm build" expr))

;; Excluded ELF64 frozen .rodata payload hook (Issue #1365)
(define (set-elf-frozen-rodata-payload! payload) #f)

;; Excluded nanopass_meta_extra.scm LIR picopass registry & CFG hooks (Issue #1396)
(define (nanopass-make-lir-rule-descriptor name target flags-guard liveness-guard c99-only axiom-spec rule-desc) #f)
(define (nanopass-register-lir-rule! desc) #f)
(define (nanopass-cfg-block-window-fixpoint try-match-proc blocks) blocks)
(define (nanopass-wrap-cfg-rules-input opt-proc ir) ir)
