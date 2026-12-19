;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 u8)
;;; Conforms to SRFI 160: u8 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 u8)
  (export
    make-u8vector
    u8vector
    u8vector?
    u8vector-length
    u8vector-ref
    u8vector-set!
    u8vector->list
    list->u8vector
    u8?
    u8vector-unfold
    u8vector-unfold-right
    u8vector-copy
    u8vector-reverse-copy
    u8vector-append
    u8vector-concatenate
    u8vector-append-subvectors
    u8vector-empty?
    u8vector=
    u8vector-take
    u8vector-take-right
    u8vector-drop
    u8vector-drop-right
    u8vector-segment
    u8vector-fold
    u8vector-fold-right
    u8vector-map
    u8vector-map!
    u8vector-for-each
    u8vector-count
    u8vector-cumulate
    u8vector-take-while
    u8vector-take-while-right
    u8vector-drop-while
    u8vector-drop-while-right
    u8vector-index
    u8vector-index-right
    u8vector-skip
    u8vector-skip-right
    u8vector-any
    u8vector-every
    u8vector-partition
    u8vector-filter
    u8vector-remove
    u8vector-swap!
    u8vector-fill!
    u8vector-reverse!
    u8vector-copy!
    u8vector-reverse-copy!
    u8vector-unfold!
    u8vector-unfold-right!
    reverse-u8vector->list
    reverse-list->u8vector
    u8vector->vector
    vector->u8vector
    make-u8vector-generator
    u8vector-comparator
    write-u8vector)
  (import (srfi 160 internal))
  (begin
    (define u8vector-unfold (%hv-make-unfold %hv-desc-u8))
    (define u8vector-unfold-right (%hv-make-unfold-right %hv-desc-u8))
    (define u8vector-copy (%hv-make-copy %hv-desc-u8))
    (define u8vector-reverse-copy (%hv-make-reverse-copy %hv-desc-u8))
    (define u8vector-append (%hv-make-append %hv-desc-u8))
    (define u8vector-concatenate (%hv-make-concatenate %hv-desc-u8))
    (define u8vector-append-subvectors (%hv-make-append-subvectors %hv-desc-u8))
    (define u8vector-empty? (%hv-make-empty? %hv-desc-u8))
    (define u8vector= (%hv-make-= %hv-desc-u8))
    (define u8vector-take (%hv-make-take %hv-desc-u8))
    (define u8vector-take-right (%hv-make-take-right %hv-desc-u8))
    (define u8vector-drop (%hv-make-drop %hv-desc-u8))
    (define u8vector-drop-right (%hv-make-drop-right %hv-desc-u8))
    (define u8vector-segment (%hv-make-segment %hv-desc-u8))
    (define u8vector-fold (%hv-make-fold %hv-desc-u8))
    (define u8vector-fold-right (%hv-make-fold-right %hv-desc-u8))
    (define u8vector-map (%hv-make-map %hv-desc-u8))
    (define u8vector-map! (%hv-make-map! %hv-desc-u8))
    (define u8vector-for-each (%hv-make-for-each %hv-desc-u8))
    (define u8vector-count (%hv-make-count %hv-desc-u8))
    (define u8vector-cumulate (%hv-make-cumulate %hv-desc-u8))
    (define u8vector-take-while (%hv-make-take-while %hv-desc-u8))
    (define u8vector-take-while-right (%hv-make-take-while-right %hv-desc-u8))
    (define u8vector-drop-while (%hv-make-drop-while %hv-desc-u8))
    (define u8vector-drop-while-right (%hv-make-drop-while-right %hv-desc-u8))
    (define u8vector-index (%hv-make-index %hv-desc-u8))
    (define u8vector-index-right (%hv-make-index-right %hv-desc-u8))
    (define u8vector-skip (%hv-make-skip %hv-desc-u8))
    (define u8vector-skip-right (%hv-make-skip-right %hv-desc-u8))
    (define u8vector-any (%hv-make-any %hv-desc-u8))
    (define u8vector-every (%hv-make-every %hv-desc-u8))
    (define u8vector-partition (%hv-make-partition %hv-desc-u8))
    (define u8vector-filter (%hv-make-filter %hv-desc-u8))
    (define u8vector-remove (%hv-make-remove %hv-desc-u8))
    (define u8vector-swap! (%hv-make-swap! %hv-desc-u8))
    (define u8vector-fill! (%hv-make-fill! %hv-desc-u8))
    (define u8vector-reverse! (%hv-make-reverse! %hv-desc-u8))
    (define u8vector-copy! (%hv-make-copy! %hv-desc-u8))
    (define u8vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-u8))
    (define u8vector-unfold! (%hv-make-unfold! %hv-desc-u8))
    (define u8vector-unfold-right! (%hv-make-unfold-right! %hv-desc-u8))
    (define reverse-u8vector->list (%hv-make-reverse->list %hv-desc-u8))
    (define reverse-list->u8vector (%hv-make-reverse-list-> %hv-desc-u8))
    (define u8vector->vector (%hv-make->vector %hv-desc-u8))
    (define vector->u8vector (%hv-make-vector-> %hv-desc-u8))
    (define make-u8vector-generator (%hv-make-generator %hv-desc-u8))
    (define u8vector-comparator (%hv-make-comparator %hv-desc-u8))
    (define write-u8vector (%hv-make-write %hv-desc-u8))))
