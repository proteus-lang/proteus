;;; =======================================================================
;;; Library: (srfi 194)
;;; Specification: SRFI 194: Random data generators
;;; Description: SRFI 158-compatible uniform, nonuniform, and geometric
;;;              random data generators built on SRFI 27 random sources
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 194)
  (export
    ;; §1. Current Random Source (3)
    current-random-source
    with-random-source
    make-random-source-generator
    ;; §2. Uniform Distributions (17)
    make-random-integer-generator
    make-random-u1-generator
    make-random-u8-generator
    make-random-s8-generator
    make-random-u16-generator
    make-random-s16-generator
    make-random-u32-generator
    make-random-s32-generator
    make-random-u64-generator
    make-random-s64-generator
    clamp-real-number
    make-random-real-generator
    make-random-rectangular-generator
    make-random-polar-generator
    make-random-boolean-generator
    make-random-char-generator
    make-random-string-generator
    ;; §3. Nonuniform Distributions (8)
    make-bernoulli-generator
    make-binomial-generator
    make-categorical-generator
    make-normal-generator
    make-exponential-generator
    make-geometric-generator
    make-poisson-generator
    make-zipf-generator
    ;; §4. Geometric / Spatial Distributions (3)
    make-sphere-generator
    make-ellipsoid-generator
    make-ball-generator
    ;; §5. Generator Operations (1)
    gsampling)
  (import (scheme base)
          (scheme case-lambda)
          (scheme complex)
          (scheme inexact)
          (srfi 27))
  (include "../core/random_gen.scm"))
