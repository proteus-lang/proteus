;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 s8)
;;; Conforms to SRFI 160: s8 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 s8)
  (export
    make-s8vector
    s8vector
    s8vector?
    s8vector-length
    s8vector-ref
    s8vector-set!
    s8vector->list
    list->s8vector
    s8?
    s8vector-unfold
    s8vector-unfold-right
    s8vector-copy
    s8vector-reverse-copy
    s8vector-append
    s8vector-concatenate
    s8vector-append-subvectors
    s8vector-empty?
    s8vector=
    s8vector-take
    s8vector-take-right
    s8vector-drop
    s8vector-drop-right
    s8vector-segment
    s8vector-fold
    s8vector-fold-right
    s8vector-map
    s8vector-map!
    s8vector-for-each
    s8vector-count
    s8vector-cumulate
    s8vector-take-while
    s8vector-take-while-right
    s8vector-drop-while
    s8vector-drop-while-right
    s8vector-index
    s8vector-index-right
    s8vector-skip
    s8vector-skip-right
    s8vector-any
    s8vector-every
    s8vector-partition
    s8vector-filter
    s8vector-remove
    s8vector-swap!
    s8vector-fill!
    s8vector-reverse!
    s8vector-copy!
    s8vector-reverse-copy!
    s8vector-unfold!
    s8vector-unfold-right!
    reverse-s8vector->list
    reverse-list->s8vector
    s8vector->vector
    vector->s8vector
    make-s8vector-generator
    s8vector-comparator
    write-s8vector)
  (import (srfi 160 internal))
  (begin
    (define s8vector-unfold (%hv-make-unfold %hv-desc-s8))
    (define s8vector-unfold-right (%hv-make-unfold-right %hv-desc-s8))
    (define s8vector-copy (%hv-make-copy %hv-desc-s8))
    (define s8vector-reverse-copy (%hv-make-reverse-copy %hv-desc-s8))
    (define s8vector-append (%hv-make-append %hv-desc-s8))
    (define s8vector-concatenate (%hv-make-concatenate %hv-desc-s8))
    (define s8vector-append-subvectors (%hv-make-append-subvectors %hv-desc-s8))
    (define s8vector-empty? (%hv-make-empty? %hv-desc-s8))
    (define s8vector= (%hv-make-= %hv-desc-s8))
    (define s8vector-take (%hv-make-take %hv-desc-s8))
    (define s8vector-take-right (%hv-make-take-right %hv-desc-s8))
    (define s8vector-drop (%hv-make-drop %hv-desc-s8))
    (define s8vector-drop-right (%hv-make-drop-right %hv-desc-s8))
    (define s8vector-segment (%hv-make-segment %hv-desc-s8))
    (define s8vector-fold (%hv-make-fold %hv-desc-s8))
    (define s8vector-fold-right (%hv-make-fold-right %hv-desc-s8))
    (define s8vector-map (%hv-make-map %hv-desc-s8))
    (define s8vector-map! (%hv-make-map! %hv-desc-s8))
    (define s8vector-for-each (%hv-make-for-each %hv-desc-s8))
    (define s8vector-count (%hv-make-count %hv-desc-s8))
    (define s8vector-cumulate (%hv-make-cumulate %hv-desc-s8))
    (define s8vector-take-while (%hv-make-take-while %hv-desc-s8))
    (define s8vector-take-while-right (%hv-make-take-while-right %hv-desc-s8))
    (define s8vector-drop-while (%hv-make-drop-while %hv-desc-s8))
    (define s8vector-drop-while-right (%hv-make-drop-while-right %hv-desc-s8))
    (define s8vector-index (%hv-make-index %hv-desc-s8))
    (define s8vector-index-right (%hv-make-index-right %hv-desc-s8))
    (define s8vector-skip (%hv-make-skip %hv-desc-s8))
    (define s8vector-skip-right (%hv-make-skip-right %hv-desc-s8))
    (define s8vector-any (%hv-make-any %hv-desc-s8))
    (define s8vector-every (%hv-make-every %hv-desc-s8))
    (define s8vector-partition (%hv-make-partition %hv-desc-s8))
    (define s8vector-filter (%hv-make-filter %hv-desc-s8))
    (define s8vector-remove (%hv-make-remove %hv-desc-s8))
    (define s8vector-swap! (%hv-make-swap! %hv-desc-s8))
    (define s8vector-fill! (%hv-make-fill! %hv-desc-s8))
    (define s8vector-reverse! (%hv-make-reverse! %hv-desc-s8))
    (define s8vector-copy! (%hv-make-copy! %hv-desc-s8))
    (define s8vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-s8))
    (define s8vector-unfold! (%hv-make-unfold! %hv-desc-s8))
    (define s8vector-unfold-right! (%hv-make-unfold-right! %hv-desc-s8))
    (define reverse-s8vector->list (%hv-make-reverse->list %hv-desc-s8))
    (define reverse-list->s8vector (%hv-make-reverse-list-> %hv-desc-s8))
    (define s8vector->vector (%hv-make->vector %hv-desc-s8))
    (define vector->s8vector (%hv-make-vector-> %hv-desc-s8))
    (define make-s8vector-generator (%hv-make-generator %hv-desc-s8))
    (define s8vector-comparator (%hv-make-comparator %hv-desc-s8))
    (define write-s8vector (%hv-make-write %hv-desc-s8))))
