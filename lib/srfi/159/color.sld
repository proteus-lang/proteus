;;; =======================================================================
;;; SRFI Standard Library: (srfi 159 color)
;;; Conforms to SRFI 159: Combinator Formatting Color (10 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 159 color)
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
  (import (srfi 159 base))
  (include "../../core/show_color.scm"))
