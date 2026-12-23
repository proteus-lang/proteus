;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 show)
;;; Unified SRFI 166 Monadic Formatting entry library
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 show)
  (export
    ;; Base (40)
    show each each-in-list fn with with! forked call-with-output
    displayed written written-simply pretty pretty-simply
    escaped maybe-escaped numeric numeric/comma numeric/si numeric/fitted
    nothing nl fl space-to tab-to
    padded padded/right padded/both
    trimmed trimmed/right trimmed/both trimmed/lazy
    fitted fitted/right fitted/both
    joined joined/prefix joined/suffix joined/last joined/dot joined/range
    ;; Color (12)
    as-red as-blue as-green as-cyan as-yellow as-magenta as-white as-black
    as-bold as-underline as-italic as-true-color
    ;; Columnar (12)
    columnar tabular show-columns wrapped wrapped/list wrapped/char
    justified from-file line-numbers
    call-with-output-generator call-with-output-generators string->line-generator
    ;; Unicode (2)
    as-unicode unicode-terminal-width
    ;; SRFI 166 Extensions (8)
    written-shared pretty-shared upcase downcase
    make-state-variable state-variable? state-variable-name state-variable-default)
  (import (srfi 166 base)
          (srfi 166 color)
          (srfi 166 columnar)
          (srfi 166 unicode)
          (srfi 166 pretty))
  (begin))
