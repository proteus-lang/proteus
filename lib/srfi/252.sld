;;; =======================================================================
;;; Library: (srfi 252)
;;; Specification: SRFI 252: Property Testing
;;; Description: Property-based testing framework with all 31 official
;;;              SRFI 252 exports, SRFI 194 random source integration,
;;;              deterministic leading edge cases, and SRFI 64 runner
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 252)
  (export
    ;; Test execution & runner (6)
    test-property
    test-property-expect-fail
    test-property-skip
    test-property-error
    test-property-error-type
    property-test-runner
    ;; Basic type generators (5)
    boolean-generator
    bytevector-generator
    char-generator
    string-generator
    symbol-generator
    ;; General numeric generators (5)
    complex-generator
    integer-generator
    number-generator
    rational-generator
    real-generator
    ;; Exact numeric generators (6)
    exact-complex-generator
    exact-integer-complex-generator
    exact-integer-generator
    exact-number-generator
    exact-rational-generator
    exact-real-generator
    ;; Inexact numeric generators (5)
    inexact-complex-generator
    inexact-integer-generator
    inexact-number-generator
    inexact-rational-generator
    inexact-real-generator
    ;; Compound & higher-order generators (4)
    list-generator-of
    pair-generator-of
    procedure-generator-of
    vector-generator-of)
  (import (scheme base)
          (scheme case-lambda)
          (scheme complex)
          (scheme inexact)
          (scheme write)
          (srfi 27)
          (srfi 64)
          (srfi 194))
  (include "../core/property.scm"))
