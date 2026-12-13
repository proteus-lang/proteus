;;; =======================================================================
;;; R7RS Library: (proteus synapse passes split-planes)
;;; Conforms to DSN-37 Section 1.2, 8.1, 12.1 & Phase 3 Task 3.1 (Issue #637)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus synapse passes split-planes)
  (export
    ;; Pass Procedures & AST Predicates
    split-planes-pass
    split-planes-ast
    asc-kernel?
    boundary-bridge?
    extract-free-variables
    classify-capture-mode
    reset-asc-kernel-counter!

    ;; Boundary Warning API (Issue #811)
    *warn-untyped-boundary*
    *untyped-boundary-warnings*
    reset-untyped-boundary-warnings!
    untyped-boundary-warnings
    emit-untyped-boundary-warning

    ;; Injection API
    synapse-split-planes-descriptor
    inject-synapse-split-planes-pass!
    remove-synapse-split-planes-pass!)
  (import (scheme base))
  (include "pass_helpers.scm" "pass_split_planes.scm"))

