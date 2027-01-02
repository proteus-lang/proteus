;;; =======================================================================
;;; Proteus Language Workbench Library: (proteus workbench stage)
;;; Conforms to DSN-33-21, DSN-33-25 §2.2 & Issue #1134
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus workbench stage)
  (export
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
    stage-set-box!)
  (import
    (scheme base))
  (include "stage_impl.scm"))
