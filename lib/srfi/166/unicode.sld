;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 unicode)
;;; Re-exports SRFI 159 unicode
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 unicode)
  (export
    as-unicode
    unicode-terminal-width)
  (import (srfi 159 unicode))
  (begin))
