;;; =======================================================================
;;; Library: (srfi 224)
;;; Specification: SRFI 224 (Integer Mappings / fxmapping)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 224)
  (export
    ;; Constructors
    fxmapping fxmapping-unfold fxmapping-accumulate
    alist->fxmapping alist->fxmapping/combinator
    ;; Predicates
    fxmapping? fxmapping-contains? fxmapping-empty? fxmapping-disjoint?
    fxmapping=? fxmapping<? fxmapping>? fxmapping<=? fxmapping>=?
    ;; Accessors
    fxmapping-ref fxmapping-ref/default fxmapping-min fxmapping-max fxmapping-size
    ;; Updaters
    fxmapping-adjoin fxmapping-adjoin/combinator fxmapping-set fxmapping-adjust
    fxmapping-delete fxmapping-delete-all fxmapping-update fxmapping-alter
    fxmapping-delete-min fxmapping-delete-max fxmapping-pop-min fxmapping-pop-max
    ;; Iteration, mapping & filtering
    fxmapping-count fxmapping-any? fxmapping-every? fxmapping-find
    fxmapping-keys fxmapping-values fxmapping-entries
    (rename fxmapping-map-wrap fxmapping-map)
    fxmapping-for-each fxmapping-fold fxmapping-fold-right fxmapping-map->list
    fxmapping-filter fxmapping-remove fxmapping-partition fxmapping-relation-map
    ;; Conversions & generators
    fxmapping->alist fxmapping->decreasing-alist
    fxmapping->generator fxmapping->decreasing-generator
    ;; Set operations
    fxmapping-union fxmapping-union/combinator
    fxmapping-intersection fxmapping-intersection/combinator
    fxmapping-difference fxmapping-xor
    ;; Submappings, intervals & split
    fxmapping-open-interval fxmapping-closed-interval
    fxmapping-open-closed-interval fxmapping-closed-open-interval
    fxsubmapping= fxsubmapping< fxsubmapping<= fxsubmapping> fxsubmapping>=
    fxmapping-split)
  (import (scheme base) (srfi 128))
  (include "../core/fxmapping.scm"))
