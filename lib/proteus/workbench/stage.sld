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
    stage-now-value
    stage-residual-code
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
    stage-stream-stats)
  (import
    (scheme base))
  (include "stage_impl.scm"))
