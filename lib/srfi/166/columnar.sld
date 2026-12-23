;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 columnar)
;;; Re-exports SRFI 159 columnar
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 columnar)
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
