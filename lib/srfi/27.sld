;;; =======================================================================
;;; SRFI Standard Library: (srfi 27)
;;; Conforms to SRFI 27: Sources of Random Bits (Linux getrandom)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 27)
  (export
    default-random-source
    make-random-source
    random-source?
    random-source-state-ref
    random-source-state-set!
    random-source-randomize!
    random-source-pseudo-randomize!
    random-source-make-integers
    random-source-make-reals
    random-integer
    random-real)
  (include "../core/random.scm"))
