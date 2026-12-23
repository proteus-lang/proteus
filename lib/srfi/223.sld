;;; =======================================================================
;;; Library: (srfi 223)
;;; Specification: SRFI 223 (Generalized Binary Search)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 223)
  (export
    bisect-left
    bisect-right
    vector-bisect-left
    vector-bisect-right)
  (import (scheme base))
  (include "../core/bisect.scm"))
