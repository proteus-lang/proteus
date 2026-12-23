;;; =======================================================================
;;; SRFI Standard Library: (srfi 178)
;;; Conforms to SRFI 178: Bitvector library
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 178)
  (export
    ;; Bit conversions
    bit->integer bit->boolean
    ;; Constructors
    make-bitvector bitvector bitvector-unfold bitvector-unfold-right
    bitvector-copy bitvector-reverse-copy bitvector-append bitvector-concatenate
    ;; Predicates, selectors, mutators
    bitvector? bitvector-length bitvector-empty? bitvector=
    bitvector-ref/int bitvector-ref/bool bitvector-set!
    bitvector-swap! bitvector-reverse! bitvector-copy! bitvector-reverse-copy!
    bitvector-fill!
    ;; Conversions
    bitvector->list/int bitvector->list/bool
    reverse-bitvector->list/int reverse-bitvector->list/bool
    list->bitvector reverse-list->bitvector
    bitvector->vector/int bitvector->vector/bool vector->bitvector
    bitvector->string string->bitvector
    bitvector->integer integer->bitvector
    ;; Higher-order, scanning, bitwise & field operations
    bitvector-fold/int bitvector-fold/bool
    bitvector-fold-right/int bitvector-fold-right/bool
    bitvector-map/int bitvector-map/bool
    bitvector-for-each/int bitvector-for-each/bool
    bitvector-count bitvector-count-run bitvector-if bitvector-first-bit
    bitvector-not bitvector-not!
    bitvector-and bitvector-ior bitvector-xor bitvector-eqv
    bitvector-nand bitvector-nor bitvector-andc1 bitvector-andc2
    bitvector-orc1 bitvector-orc2
    bitvector-logical-shift
    bitvector-field-any? bitvector-field-every?
    bitvector-field-clear bitvector-field-set bitvector-field-replace
    bitvector-field-rotate bitvector-field-flip)
  (import (scheme base))
  (include "../core/bitvector.scm"))
