;;; =======================================================================
;;; R7RS Standard Library: (scheme show base)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (40 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme show base)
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
    joined/range)
  (import (srfi 159 base))
  (begin))
