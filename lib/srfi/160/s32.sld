;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 s32)
;;; Conforms to SRFI 160: s32 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 s32)
  (export
    make-s32vector
    s32vector
    s32vector?
    s32vector-length
    s32vector-ref
    s32vector-set!
    s32vector->list
    list->s32vector
    s32?
    s32vector-unfold
    s32vector-unfold-right
    s32vector-copy
    s32vector-reverse-copy
    s32vector-append
    s32vector-concatenate
    s32vector-append-subvectors
    s32vector-empty?
    s32vector=
    s32vector-take
    s32vector-take-right
    s32vector-drop
    s32vector-drop-right
    s32vector-segment
    s32vector-fold
    s32vector-fold-right
    s32vector-map
    s32vector-map!
    s32vector-for-each
    s32vector-count
    s32vector-cumulate
    s32vector-take-while
    s32vector-take-while-right
    s32vector-drop-while
    s32vector-drop-while-right
    s32vector-index
    s32vector-index-right
    s32vector-skip
    s32vector-skip-right
    s32vector-any
    s32vector-every
    s32vector-partition
    s32vector-filter
    s32vector-remove
    s32vector-swap!
    s32vector-fill!
    s32vector-reverse!
    s32vector-copy!
    s32vector-reverse-copy!
    s32vector-unfold!
    s32vector-unfold-right!
    reverse-s32vector->list
    reverse-list->s32vector
    s32vector->vector
    vector->s32vector
    make-s32vector-generator
    s32vector-comparator
    write-s32vector)
  (import (srfi 160 internal))
  (begin
    (define s32vector-unfold (%hv-make-unfold %hv-desc-s32))
    (define s32vector-unfold-right (%hv-make-unfold-right %hv-desc-s32))
    (define s32vector-copy (%hv-make-copy %hv-desc-s32))
    (define s32vector-reverse-copy (%hv-make-reverse-copy %hv-desc-s32))
    (define s32vector-append (%hv-make-append %hv-desc-s32))
    (define s32vector-concatenate (%hv-make-concatenate %hv-desc-s32))
    (define s32vector-append-subvectors (%hv-make-append-subvectors %hv-desc-s32))
    (define s32vector-empty? (%hv-make-empty? %hv-desc-s32))
    (define s32vector= (%hv-make-= %hv-desc-s32))
    (define s32vector-take (%hv-make-take %hv-desc-s32))
    (define s32vector-take-right (%hv-make-take-right %hv-desc-s32))
    (define s32vector-drop (%hv-make-drop %hv-desc-s32))
    (define s32vector-drop-right (%hv-make-drop-right %hv-desc-s32))
    (define s32vector-segment (%hv-make-segment %hv-desc-s32))
    (define s32vector-fold (%hv-make-fold %hv-desc-s32))
    (define s32vector-fold-right (%hv-make-fold-right %hv-desc-s32))
    (define s32vector-map (%hv-make-map %hv-desc-s32))
    (define s32vector-map! (%hv-make-map! %hv-desc-s32))
    (define s32vector-for-each (%hv-make-for-each %hv-desc-s32))
    (define s32vector-count (%hv-make-count %hv-desc-s32))
    (define s32vector-cumulate (%hv-make-cumulate %hv-desc-s32))
    (define s32vector-take-while (%hv-make-take-while %hv-desc-s32))
    (define s32vector-take-while-right (%hv-make-take-while-right %hv-desc-s32))
    (define s32vector-drop-while (%hv-make-drop-while %hv-desc-s32))
    (define s32vector-drop-while-right (%hv-make-drop-while-right %hv-desc-s32))
    (define s32vector-index (%hv-make-index %hv-desc-s32))
    (define s32vector-index-right (%hv-make-index-right %hv-desc-s32))
    (define s32vector-skip (%hv-make-skip %hv-desc-s32))
    (define s32vector-skip-right (%hv-make-skip-right %hv-desc-s32))
    (define s32vector-any (%hv-make-any %hv-desc-s32))
    (define s32vector-every (%hv-make-every %hv-desc-s32))
    (define s32vector-partition (%hv-make-partition %hv-desc-s32))
    (define s32vector-filter (%hv-make-filter %hv-desc-s32))
    (define s32vector-remove (%hv-make-remove %hv-desc-s32))
    (define s32vector-swap! (%hv-make-swap! %hv-desc-s32))
    (define s32vector-fill! (%hv-make-fill! %hv-desc-s32))
    (define s32vector-reverse! (%hv-make-reverse! %hv-desc-s32))
    (define s32vector-copy! (%hv-make-copy! %hv-desc-s32))
    (define s32vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-s32))
    (define s32vector-unfold! (%hv-make-unfold! %hv-desc-s32))
    (define s32vector-unfold-right! (%hv-make-unfold-right! %hv-desc-s32))
    (define reverse-s32vector->list (%hv-make-reverse->list %hv-desc-s32))
    (define reverse-list->s32vector (%hv-make-reverse-list-> %hv-desc-s32))
    (define s32vector->vector (%hv-make->vector %hv-desc-s32))
    (define vector->s32vector (%hv-make-vector-> %hv-desc-s32))
    (define make-s32vector-generator (%hv-make-generator %hv-desc-s32))
    (define s32vector-comparator (%hv-make-comparator %hv-desc-s32))
    (define write-s32vector (%hv-make-write %hv-desc-s32))))
