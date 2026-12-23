;;; =======================================================================
;;; Library: (srfi 228)
;;; Specification: SRFI 228 (Composing Comparators)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 228)
  (export
    make-wrapper-comparator
    make-product-comparator
    make-sum-comparator
    comparator-one
    comparator-zero)
  (import (scheme base) (srfi 128))
  (include "../core/comparator_srfi228.scm"))
