;;; =======================================================================
;;; Library: (srfi 222)
;;; Specification: SRFI 222 (Compound Objects)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 222)
  (export
    make-compound
    compound?
    compound-subobjects
    compound-length
    compound-ref
    compound-map
    compound-map->list
    compound-filter
    compound-predicate
    compound-access)
  (import (scheme base) (srfi 128))
  (include "../core/compound.scm"))
