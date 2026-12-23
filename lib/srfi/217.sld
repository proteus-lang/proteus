;;; =======================================================================
;;; Library: (srfi 217)
;;; Specification: SRFI 217 (Integer Sets)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 217)
  (export
    ;; Constructors
    iset iset-unfold make-range-iset iset-copy list->iset list->iset!
    ;; Predicates
    iset? iset-contains? iset-empty? iset-disjoint?
    iset=? iset<? iset>? iset<=? iset>=?
    ;; Accessors
    iset-member iset-min iset-max iset-size
    ;; Updaters
    iset-adjoin iset-adjoin! iset-delete iset-delete!
    iset-delete-all iset-delete-all! iset-search iset-search!
    iset-delete-min iset-delete-min! iset-delete-max iset-delete-max!
    ;; Set theory
    iset-union iset-union! iset-intersection iset-intersection!
    iset-difference iset-difference! iset-xor iset-xor!
    ;; Intervals & subranges
    iset-open-interval iset-closed-interval
    iset-open-closed-interval iset-closed-open-interval
    isubset= isubset< isubset<= isubset> isubset>=
    ;; Iteration, mapping & filtering
    iset-find iset-count iset-any? iset-every?
    iset-map iset-for-each iset-fold iset-fold-right
    iset-filter iset-filter! iset-remove iset-remove!
    iset-partition iset-partition!
    ;; Conversions & cursors
    iset->list iset->generator
    iset-cursor iset-cursor-next iset-ref end-of-iset?)
  (import (scheme base))
  (include "../core/iset.scm"))
