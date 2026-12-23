;;; =======================================================================
;;; Library: (srfi 179)
;;; Specification: SRFI 179 (Nonempty Intervals and Arrays)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 179)
  (export
    ;; Intervals
    make-interval interval? interval-dimension
    interval-lower-bound interval-upper-bound
    interval-lower-bounds->list interval-upper-bounds->list
    interval-lower-bounds->vector interval-upper-bounds->vector
    interval-volume interval= interval-subset?
    interval-contains-multi-index? interval-for-each
    interval-translate interval-permute interval-dilate
    interval-intersect interval-scale interval-cartesian-product
    interval-projections
    ;; Storage classes
    make-storage-class storage-class?
    storage-class-getter storage-class-setter storage-class-checker
    storage-class-maker storage-class-copier storage-class-length
    storage-class-default generic-storage-class u8-storage-class
    ;; Arrays
    make-array array? array-domain array-getter array-setter
    array-dimension mutable-array? array-ref array-set! array-freeze!
    specialized-array-default-safe? specialized-array-default-mutable?
    make-specialized-array specialized-array?
    array-storage-class array-body array-indexer array-safe?
    array-copy array-translate array-permute array-extract
    array-map array-for-each array-fold array-fold-right
    array-reduce array-any array-every
    array->list list->array array->vector vector->array
    array-assign!)
  (import (scheme base))
  (include "../core/array.scm"))
