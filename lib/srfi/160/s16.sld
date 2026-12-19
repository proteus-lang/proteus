;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 s16)
;;; Conforms to SRFI 160: s16 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 s16)
  (export
    make-s16vector
    s16vector
    s16vector?
    s16vector-length
    s16vector-ref
    s16vector-set!
    s16vector->list
    list->s16vector
    s16?
    s16vector-unfold
    s16vector-unfold-right
    s16vector-copy
    s16vector-reverse-copy
    s16vector-append
    s16vector-concatenate
    s16vector-append-subvectors
    s16vector-empty?
    s16vector=
    s16vector-take
    s16vector-take-right
    s16vector-drop
    s16vector-drop-right
    s16vector-segment
    s16vector-fold
    s16vector-fold-right
    s16vector-map
    s16vector-map!
    s16vector-for-each
    s16vector-count
    s16vector-cumulate
    s16vector-take-while
    s16vector-take-while-right
    s16vector-drop-while
    s16vector-drop-while-right
    s16vector-index
    s16vector-index-right
    s16vector-skip
    s16vector-skip-right
    s16vector-any
    s16vector-every
    s16vector-partition
    s16vector-filter
    s16vector-remove
    s16vector-swap!
    s16vector-fill!
    s16vector-reverse!
    s16vector-copy!
    s16vector-reverse-copy!
    s16vector-unfold!
    s16vector-unfold-right!
    reverse-s16vector->list
    reverse-list->s16vector
    s16vector->vector
    vector->s16vector
    make-s16vector-generator
    s16vector-comparator
    write-s16vector)
  (import (srfi 160 internal))
  (begin
    (define s16vector-unfold (%hv-make-unfold %hv-desc-s16))
    (define s16vector-unfold-right (%hv-make-unfold-right %hv-desc-s16))
    (define s16vector-copy (%hv-make-copy %hv-desc-s16))
    (define s16vector-reverse-copy (%hv-make-reverse-copy %hv-desc-s16))
    (define s16vector-append (%hv-make-append %hv-desc-s16))
    (define s16vector-concatenate (%hv-make-concatenate %hv-desc-s16))
    (define s16vector-append-subvectors (%hv-make-append-subvectors %hv-desc-s16))
    (define s16vector-empty? (%hv-make-empty? %hv-desc-s16))
    (define s16vector= (%hv-make-= %hv-desc-s16))
    (define s16vector-take (%hv-make-take %hv-desc-s16))
    (define s16vector-take-right (%hv-make-take-right %hv-desc-s16))
    (define s16vector-drop (%hv-make-drop %hv-desc-s16))
    (define s16vector-drop-right (%hv-make-drop-right %hv-desc-s16))
    (define s16vector-segment (%hv-make-segment %hv-desc-s16))
    (define s16vector-fold (%hv-make-fold %hv-desc-s16))
    (define s16vector-fold-right (%hv-make-fold-right %hv-desc-s16))
    (define s16vector-map (%hv-make-map %hv-desc-s16))
    (define s16vector-map! (%hv-make-map! %hv-desc-s16))
    (define s16vector-for-each (%hv-make-for-each %hv-desc-s16))
    (define s16vector-count (%hv-make-count %hv-desc-s16))
    (define s16vector-cumulate (%hv-make-cumulate %hv-desc-s16))
    (define s16vector-take-while (%hv-make-take-while %hv-desc-s16))
    (define s16vector-take-while-right (%hv-make-take-while-right %hv-desc-s16))
    (define s16vector-drop-while (%hv-make-drop-while %hv-desc-s16))
    (define s16vector-drop-while-right (%hv-make-drop-while-right %hv-desc-s16))
    (define s16vector-index (%hv-make-index %hv-desc-s16))
    (define s16vector-index-right (%hv-make-index-right %hv-desc-s16))
    (define s16vector-skip (%hv-make-skip %hv-desc-s16))
    (define s16vector-skip-right (%hv-make-skip-right %hv-desc-s16))
    (define s16vector-any (%hv-make-any %hv-desc-s16))
    (define s16vector-every (%hv-make-every %hv-desc-s16))
    (define s16vector-partition (%hv-make-partition %hv-desc-s16))
    (define s16vector-filter (%hv-make-filter %hv-desc-s16))
    (define s16vector-remove (%hv-make-remove %hv-desc-s16))
    (define s16vector-swap! (%hv-make-swap! %hv-desc-s16))
    (define s16vector-fill! (%hv-make-fill! %hv-desc-s16))
    (define s16vector-reverse! (%hv-make-reverse! %hv-desc-s16))
    (define s16vector-copy! (%hv-make-copy! %hv-desc-s16))
    (define s16vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-s16))
    (define s16vector-unfold! (%hv-make-unfold! %hv-desc-s16))
    (define s16vector-unfold-right! (%hv-make-unfold-right! %hv-desc-s16))
    (define reverse-s16vector->list (%hv-make-reverse->list %hv-desc-s16))
    (define reverse-list->s16vector (%hv-make-reverse-list-> %hv-desc-s16))
    (define s16vector->vector (%hv-make->vector %hv-desc-s16))
    (define vector->s16vector (%hv-make-vector-> %hv-desc-s16))
    (define make-s16vector-generator (%hv-make-generator %hv-desc-s16))
    (define s16vector-comparator (%hv-make-comparator %hv-desc-s16))
    (define write-s16vector (%hv-make-write %hv-desc-s16))))
