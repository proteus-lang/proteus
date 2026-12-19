;;; =======================================================================
;;; SRFI Standard Library: (srfi 159 base)
;;; Conforms to SRFI 159: Combinator Formatting Base (40 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 159 base)
  (export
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
    (rename srfi159-nothing nothing)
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
    joined/range)
  (include "../../core/show.scm"))
