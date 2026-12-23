;;; =======================================================================
;;; Proteus Wasm32 Slim Compiler Stubs (Issue #1195, wasm-compiler profile)
;;; Cuts heavy Axiom solvers (COMPILER_BASE_PROOF), x86-64/AArch64/C99
;;; backends, C99-only MIR SSA/peephole passes, and eval_in_language.
;;; =======================================================================

;; Empty stdlib source bundle stubs (Issue #1198 uses precompiled stdlib.wasm.o)
(define *proteus-stdlib-bundle-blob* "")
(define *proteus-stdlib-bundle-index* '())

;; -----------------------------------------------------------------------
;; 1. Axiom Proof & Self-SAST Stubs (12 fns)
;; -----------------------------------------------------------------------
(define (reset-proof-state!) #t)
(define (frontend-dirty-mask) #f)
(define (proof-scan-for-forged-seal! forms) #t)
(define (proof-record-and-seal-form form) form)
(define (proof-expand-define-total form) form)
(define (proof-expand-define-theorem form) #f)
(define (proof-seal-inner expr) (cadddr expr))
(define (proof-valid-seal? expr) #f)
(define (proof-report-forged-seal! expr) #f)
(define (proof-seal-has-attr? expr attr) #f)
(define (proof-record-scheme-bce!) #f)
(define (proof-stats-enabled?) #f)
(define (proof-error-count) 0)
(define (proof-fn-terminating-sealed? fn-name) #f)
(define (current-pass-vm-tv-hook) #f)

(define (axiom-lookup-lir-contract fn-name) #f)
(define (axiom-contract->unary-facts contract) '())
(define (axiom-check-lir-meets fn-name insts contract unary-facts) #t)

;; LIR semantics / SAST helper stubs (excluded src/lir/lir_semantics.scm)
(define (lir-op-registered? op) #t)
(define (lir-op-arity-ok? inst) #t)
(define (lir-op-defines-reg? inst reg reg-alias-fn inline-asm-def-fn arch) #f)
(define (lir-op-memory-barrier? inst inline-asm-barrier-fn) #f)

;; CTFE / BTA / Case-A stubs (excluded src/core/eval_in_language.scm)
(define (ctfe-pure-prim? op) #f)
(define (ctfe-env-lookup env var) #f)
(define (ctfe-arithmetic-shift n count)
  (cond
    ((= count 0) n)
    ((> count 0)
     (let loop ((val n) (c count))
       (if (<= c 0) val (loop (* val 2) (- c 1)))))
    (else
     (let loop ((val n) (c (- count)))
       (if (<= c 0)
           val
           (let ((next (if (>= val 0)
                           (quotient val 2)
                           (let ((q (quotient val 2)))
                             (if (= (* q 2) val) q (- q 1))))))
             (loop next (- c 1))))))))
(define (ctfe-bitwise-and a b) (bitwise-and a b))
(define (ctfe-bitwise-ior a b) (bitwise-ior a b))
(define (bta-annotate-ast-recursive expr env) expr)
(define (bta-extract-static-env bta-env runtime-env) '())
(define (bta-hybrid-stage-lower expr runtime-env bta-initial-env) expr)
(define (case-a-r7rs-env? x) #f)
(define (case-a-r7rs-env-collect-macro-tables env) '())
(define (case-a-r7rs-env-expand-macros expr env) expr)
(define eval-in-language
  (case-lambda
    ((lang expr) #f)
    ((lang expr env) #f)))

;; -----------------------------------------------------------------------
;; 2. Excluded Stage-Poly / C99 MIR SSA / Peephole Identity Stubs
;; -----------------------------------------------------------------------
(define (contains-stage-meta-syntax? forms) #f)
(define (stage-poly-lower-all forms) forms)

(define (lir-to-mir-ssa ir) ir)
(define (mir-ssa-sccp-optimize mir) mir)
(define (mir-ssa-gvn-optimize mir) mir)
(define (mir-ssa-licm-optimize mir) mir)
(define (mir-ssa-loop-unswitch-bce-optimize mir) mir)
(define (mir-ssa-adce-optimize mir) mir)
(define (lower-mir-ssa-to-mach-lir mir) mir)
(define (c99-lir-mem2reg-optimize lir) lir)

(define (lir-peephole-optimize lir) lir)
(define (lir-pass-133a-const-fold lir) lir)
(define (lir-pass-133b-window-peephole lir) lir)
(define (lir-pass-133c-ext-fold lir) lir)
(define (lir-pass-133d-stack-forward lir) lir)
(define (lir-pass-133e-dse lir) lir)
(define (lir-pass-133f-linear-scan lir) lir)
(define (lir-pass-133g-reg-coalesce lir) lir)
(define (lir-fold-local-stack-addr-derefs ir) ir)
(define (lir-inline-static-c99-functions ir) ir)
(define (lir-elim-diamond-slot-joins ir) ir)
(define (lir-ebb-heap-cse ir) ir)
(define (lir-color-stack-slots-in-ir ir) ir)
(define (lir-forward-stack-slots-in-ir ir) ir)
(define (lir-eliminate-dead-stack-stores-in-ir ir) ir)
(define (lir-dedup-immutable-slot-copies-in-ir ir) ir)
(define (pm-compute-loop-info ast) '())

;; -----------------------------------------------------------------------
;; 3. Slim Pipeline Stubs (excluded nanopass/verifier/annotator/rtyper/sbi)
;;    Shared export ABI / label / data helpers live in
;;    src/backends/common/export_abi.scm and local set! boxing / non-fused
;;    desugar live in src/frontends/scheme/029b_desugar_boxing.scm (Issue #1200).
;; -----------------------------------------------------------------------
(define (verifier-enabled?) #f)
(define (verifier-error pass msg ast) (error msg))
(define (display-stderr msg) #f)
(define (get-cfa-singleton-target op) #f)
(define (get-cfa-lambda-info id) #f)
(define (cfa-lam-arity info) 0)
(define (cfa-lam-owner info) #f)
(define (unboxed-fn? name) #f)
(define (unboxed-ret-fn? name) #f)
(define (record-unboxed-fn! name) #f)
(define (record-unboxed-ret-fn! name) #f)
(define (sbi-read-file-bytes path) #f)
(define (sbi-write-file-bytes path bv) #f)
(define (inline-asm-extract-clauses expr) '())
(define (inline-asm-normalize-in-entry x) x)
(define (inline-asm-normalize-out-entry x) x)
(define (inline-asm-normalize-reg-sym x) x)
