;;; =======================================================================
;;; SRFI Standard Library: (srfi 166 base)
;;; Conforms to SRFI 166: Monadic Formatting Base (re-exports SRFI 159 base)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 166 base)
  (export
    ;; SRFI 159 Base (40)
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
    ;; SRFI 166 Extensions (10)
    written-shared
    pretty-shared
    upcase
    downcase
    as-italic
    as-true-color
    make-state-variable
    state-variable?
    state-variable-name
    state-variable-default)
  (import (scheme base) (scheme char) (scheme write) (srfi 159 base))
  (include "../../core/show_srfi166.scm"))
