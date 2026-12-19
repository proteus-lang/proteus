;;; =======================================================================
;;; SRFI Standard Library: (srfi 159)
;;; Conforms to SRFI 159: Combinator Formatting (all 64 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 159)
  (export
    ;; Base (40)
    show
    each
    each-in-list
    fn
    with
    with!
    forked
    call-with-output
    displayed
    written
    written-simply
    pretty
    pretty-simply
    escaped
    maybe-escaped
    numeric
    numeric/comma
    numeric/si
    numeric/fitted
    nothing
    nl
    fl
    space-to
    tab-to
    padded
    padded/right
    padded/both
    trimmed
    trimmed/right
    trimmed/both
    trimmed/lazy
    fitted
    fitted/right
    fitted/both
    joined
    joined/prefix
    joined/suffix
    joined/last
    joined/dot
    joined/range

    ;; Color (10)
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

    ;; Columnar (12)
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
    string->line-generator

    ;; Unicode (2)
    as-unicode
    unicode-terminal-width)
  (import (srfi 159 base)
          (srfi 159 color)
          (srfi 159 columnar)
          (srfi 159 unicode))
  (begin))
