;;; =======================================================================
;;; SRFI Standard Library: (srfi 159 columnar)
;;; Conforms to SRFI 159: Combinator Formatting Columnar (12 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 159 columnar)
  (export
    columnar
    tabular
    show-columns
    wrapped
    wrapped/list
    wrapped/char
    justified
    from-file
    line-numbers
    call-with-output-generator
    call-with-output-generators
    string->line-generator)
  (import (srfi 159 base))
  (include "../../core/show_columnar.scm"))
