;;; =======================================================================
;;; Proteus R7RS Library: (proteus axiom equiv)
;;; Standalone Formal Equivalence Verification & Oracle Repair API
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1356
;;; Traceability: docs/ref_r7rs_compliance.md
;;;
;;; Security (CWE-807 / CWE-269):
;;;   Internal TCB capabilities (*proof-seal-cap*, proof-make-seal,
;;;   axiom-equiv-seal!) are intentionally NOT exported.
;;; =======================================================================

(define-library (proteus axiom equiv)
  (export
    ;; High-level facade API
    verify-lir-equiv
    optimize-with-oracle
    make-equiv-certificate
    ;; ABI Observability specs
    axiom-make-obs-spec
    axiom-register-obs-spec!
    lookup-obs-spec
    axiom-valid-obs-spec?
    obs-spec-name
    obs-spec-outs
    obs-spec-callee-saved
    obs-spec-stack-reg
    obs-spec-scratch-frame-bytes
    obs-spec-trace-ops
    ;; Read-only seal verification predicates (NO minting / cap export)
    proof-valid-seal?
    proof-seal-has-attr?
    proof-seal-inner
    ;; Core equivalence, prefilter, BV & LRAT verification APIs
    axiom-equiv-verify
    axiom-equiv-verify-total
    axiom-vm-prefilter
    axiom-vm-prefilter-with-fuel
    axiom-bv-check-formula
    axiom-bv-prove-implication
    lrat-verify-unsat-detailed
    ;; Guarded rewrite lemma DSL & path-sensitive normalizer (#1358)
    axiom-define-rewrite-lemma!
    proof-register-guarded-rewrite-lemma!
    proof-register-rewrite-lemma!
    axiom-clear-rewrite-lemmas!
    axiom-registered-rewrite-lemmas
    equiv-norm-expr
    equiv-norm-expr-with-assumptions)
  (import (scheme base) (scheme write) (scheme cxr))
  (include "equiv_compat.scm")
  (include "src/axiom/equiv/obs_spec.scm")
  (include "src/axiom/equiv/normalize.scm")
  (include "src/axiom/equiv/lrat_checker.scm")
  (include "src/axiom/equiv/bv_search.scm")
  (include "src/axiom/equiv/bv_solver.scm")
  (include "src/axiom/equiv/symexec.scm")
  (include "src/axiom/equiv/security_check.scm")
  (include "src/axiom/equiv/kernel.scm")
  (include "src/axiom/equiv/prefilter.scm")
  (include "equiv_api.scm"))
