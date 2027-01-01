;;; =======================================================================
;;; Proteus R7RS Library: (proteus axiom) Declarative Verification DSL
;;; Conforms to DSN-33-11, DSN-33-21 & Issue #994
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus axiom)
  (export
    *proof-max-vars*
    *proof-max-edges*
    *proof-max-tactic-steps*
    *proof-lia-max-vars*
    *proof-lia-max-constraints*
    *proof-bv-max-vars*
    *proof-safe-int-bound*
    proof-safe-int?
    proof-normalize-affine
    proof-affine-equal?
    proof-dl-empty
    proof-dl-add-edge
    proof-dl-add-formula
    proof-dl-unsat?
    proof-dl-entails?
    proof-register-bv-decide-hook!
    proof-run-tactics)
  (import (scheme base))
  (include "diff_logic.scm")
  (include "tactics.scm"))
