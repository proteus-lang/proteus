;;; =======================================================================
;;; Library: (srfi 188)
;;; Specification: SRFI 188 (Splicing Binding Constructs for Syntactic Keywords)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 188)
  (export
    splicing-let-syntax
    splicing-letrec-syntax)
  (import (scheme base)))
