;;; =======================================================================
;;; R7RS Standard Library: (scheme show color)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (10 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme show color)
  (export
    as-red
    as-blue
    as-green
    as-cyan
    as-yellow
    as-magenta
    as-white
    as-black
    as-bold
    as-underline)
  (import (srfi 159 color))
  (begin))
