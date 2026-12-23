;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 pretty)
;;; Re-exports pretty-printing combinators
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 pretty)
  (export
    pretty
    pretty-simply
    pretty-shared)
  (import (srfi 159 base) (srfi 166 base))
  (begin))
