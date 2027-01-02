;;; =======================================================================
;;; Proteus Language Workbench Library: (proteus workbench)
;;; Unified Facade for Stage-Polymorphic Evaluators, Frames, PEG & Dual Span
;;; Conforms to DSN-33-22, DSN-33-25 §2.2 & Issue #1134
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus workbench)
  (export
    ;; Stage-polymorphic Now/Later primitives (from stage.sld)
    make-stage-now
    make-stage-later
    stage-now?
    stage-later?
    stage-psds?
    stage-psds-kind
    stage-now-value
    stage-residual-code
    make-stage-psds-record
    make-stage-psds-vector
    make-stage-psds-env
    make-stage-psds-pair
    stage-psds-has-field?
    stage-psds-ref
    stage-psds-set
    stage-psds-sra-flatten
    stage-psds-residualize
    stage-const
    stage-var
    stage-add
    stage-sub
    stage-mul
    stage-div
    stage-mod
    stage-eq
    stage-lt
    stage-le
    stage-gt
    stage-ge
    stage-and
    stage-or
    stage-not
    stage-if
    stage-let
    stage-begin
    stage-verify-tower-collapse
    make-stage-stream-sink
    stage-stream-emit!
    stage-stream-mark
    stage-stream-rewind!
    stage-stream-finalize
    stage-stream-stats
    make-stage-tensor-layout
    stage-tensor-layout?
    stage-tensor-name
    stage-tensor-dtype
    stage-tensor-shape
    stage-tensor-strides
    stage-tensor-elem-count
    stage-tensor-byte-size
    stage-tensor-align
    stage-tensor-addr-space
    stage-tensor-flat-index
    stage-gpu-map
    stage-gpu-reduce
    stage-gpu-kernel-desc?
    stage-gpu-lower-to-define-kernel
    stage-lambda
    stage-letrec
    stage-values
    stage-call-with-values
    stage-with-handler
    stage-raise
    stage-call/cc
    stage-box
    stage-unbox
    stage-set-box!
    ;; Static guest frame slots & dual source spans (from frame.sld)
    wb-frame-empty
    wb-frame-alloc-slot!
    wb-frame-lookup-slot
    wb-frame-slot-count
    wb-frame-slot-names
    wb-frame-emit-ref
    wb-frame-emit-set!
    wb-make-dual-span
    wb-dual-span?
    wb-dual-span-guest-file
    wb-dual-span-guest-line
    wb-dual-span-guest-col
    wb-dual-span-interp-file
    wb-dual-span-interp-line
    wb-dual-span-interp-col
    ;; Workbench facade API
    wb-parse-peg-rules
    wb-make-evaluator
    wb-eval-now
    wb-specialize
    wb-specialize-to-anf
    wb-stream-specialize
    wb-emit-diagnostic-sexpr
    wb-format-diagnostic-human
    define-dsl-policy
    make-dsl-security-policy
    dsl-security-policy?
    dsl-policy-secret-fields
    dsl-policy-require-const-time?
    dsl-policy-max-fuel
    dsl-policy-memory-budget
    dsl-policy-forbid-unbounded-loops?
    dsl-policy-forbid-heap-alloc?)
  (import
    (scheme base)
    (scheme cxr)
    (scheme write)
    (proteus workbench stage)
    (proteus workbench frame))
  (include "workbench/workbench_impl.scm"))
