;;; =======================================================================
;;; R7RS Standard Library: (scheme show columnar)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (12 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme show columnar)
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
  (import (srfi 159 columnar))
  (begin))
