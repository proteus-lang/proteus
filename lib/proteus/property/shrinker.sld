;;; =======================================================================
;;; Library: (proteus property shrinker)
;;; Specification: Proteus Property-Based Testing Structural Shrinker
;;; Description: Monotonic, budget-bounded shrinkers for integers, lists,
;;;              vectors, strings, bytevectors, S-expressions, and arg tuples
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus property shrinker)
  (export
    shrink-sexpr-size
    shrink-scalar-int
    shrink-ddmin-list
    shrink-vector
    shrink-string
    shrink-bytevector
    shrink-sexpr
    shrink-value
    shrink-args-tuple
    shrink-failing-case
    shrink-failing-args)
  (import (scheme base))
  (include "../../core/shrink.scm"))
