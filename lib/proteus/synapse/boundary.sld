;;; =======================================================================
;;; Library: (proteus synapse boundary)
;;; Specification: DSN-37 Section 8.1, 9.1 & Phase 4 Task 4.1 (Issue #641)
;;; Description: Host-Kernel Boundary Sanitizer & Shared-Nothing Isolation
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus synapse boundary)
  (export
    ;; Configuration Constants
    *boundary-max-depth*
    *boundary-max-bytes*

    ;; Predicates
    immediate-value?
    shared-pointer?
    collect-all-pointers

    ;; Sanitization Procedures
    sanitize-to-arena
    sanitize-from-arena)
  (import (scheme base)
          (proteus synapse arena))
  (include "src/runtime/concurrency/boundary.scm"))

