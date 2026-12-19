;;; =======================================================================
;;; SRFI Standard Library: (srfi 159 unicode)
;;; Conforms to SRFI 159: Combinator Formatting Unicode (2 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 159 unicode)
  (export
    as-unicode
    unicode-terminal-width)
  (import (srfi 159 base))
  (include "../../core/show_unicode.scm"))
