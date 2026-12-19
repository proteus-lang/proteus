;;; =======================================================================
;;; R7RS Standard Library: (scheme show unicode)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (2 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme show unicode)
  (export
    as-unicode
    unicode-terminal-width)
  (import (srfi 159 unicode))
  (begin))
