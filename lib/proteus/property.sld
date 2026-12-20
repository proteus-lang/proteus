;;; =======================================================================
;;; Library: (proteus property)
;;; Specification: Proteus Practical Property-Based Testing Extensions
;;; Description: Re-exports all 31 official SRFI 252 symbols plus seed/CI
;;;              controls, boundary/combinator generators, legacy aliases,
;;;              and post-hoc structural shrinking integration.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus property)
  (export
    ;; Re-exported official SRFI 252 (31)
    test-property
    test-property-expect-fail
    test-property-skip
    test-property-error
    test-property-error-type
    property-test-runner
    boolean-generator
    bytevector-generator
    char-generator
    string-generator
    symbol-generator
    complex-generator
    integer-generator
    number-generator
    rational-generator
    real-generator
    exact-complex-generator
    exact-integer-complex-generator
    exact-integer-generator
    exact-number-generator
    exact-rational-generator
    exact-real-generator
    inexact-complex-generator
    inexact-integer-generator
    inexact-number-generator
    inexact-rational-generator
    inexact-real-generator
    list-generator-of
    pair-generator-of
    procedure-generator-of
    vector-generator-of
    ;; Seed & CI environment controls (6)
    with-property-seed
    property-random-seed-set!
    property-random-seed-get
    pbt-env-runs
    pbt-env-seed
    pbt-deep-mode?
    ;; Practical generators & combinators (12)
    exact-integer-range-generator
    fixnum-boundary-generator
    bignum-generator
    ieee754-flonum-generator
    unicode-char-generator
    sexpr-generator
    choose-from
    one-of
    weighted-generator
    pair-generator
    list-generator
    vector-generator
    ;; Post-hoc shrinking integration (2)
    current-property-shrinker
    test-property/shrink)
  (import (scheme base)
          (scheme case-lambda)
          (scheme complex)
          (scheme inexact)
          (scheme process-context)
          (scheme write)
          (srfi 27)
          (srfi 64)
          (srfi 194)
          (srfi 252)
          (proteus property shrinker))
  (include "../core/property_ext.scm"))
