;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 color)
;;; Re-exports SRFI 159 color + SRFI 166 color/style extensions
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 color)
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
    as-underline
    as-italic
    as-true-color)
  (import (srfi 159 color) (srfi 166 base))
  (begin))
