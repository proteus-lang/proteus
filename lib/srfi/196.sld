;;; =======================================================================
;;; Library: (srfi 196)
;;; Specification: SRFI 196 (Range Objects)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 196)
  (export
    ;; Constructors
    range numeric-range iota-range vector-range string-range range-append
    ;; Predicates & Accessors
    range? range=? range-length range-ref range-first range-last
    ;; Slicing & Structural Operations
    subrange range-split-at range-segment
    range-take range-take-right range-drop range-drop-right range-reverse
    ;; Higher-Order Iteration & Filtering
    range-count range-map->list range-map->vector range-for-each
    range-fold range-fold-right range-any range-every
    range-filter range-filter->list range-remove range-remove->list
    ;; Searching
    range-index range-index-right
    range-take-while range-take-while-right
    range-drop-while range-drop-while-right
    ;; Conversions
    range->list range->vector range->string vector->range range->generator)
  (import (scheme base))
  (include "../core/range.scm"))
