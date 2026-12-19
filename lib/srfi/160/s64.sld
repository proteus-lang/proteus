;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 s64)
;;; Conforms to SRFI 160: s64 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 s64)
  (export
    make-s64vector
    s64vector
    s64vector?
    s64vector-length
    s64vector-ref
    s64vector-set!
    s64vector->list
    list->s64vector
    s64?
    s64vector-unfold
    s64vector-unfold-right
    s64vector-copy
    s64vector-reverse-copy
    s64vector-append
    s64vector-concatenate
    s64vector-append-subvectors
    s64vector-empty?
    s64vector=
    s64vector-take
    s64vector-take-right
    s64vector-drop
    s64vector-drop-right
    s64vector-segment
    s64vector-fold
    s64vector-fold-right
    s64vector-map
    s64vector-map!
    s64vector-for-each
    s64vector-count
    s64vector-cumulate
    s64vector-take-while
    s64vector-take-while-right
    s64vector-drop-while
    s64vector-drop-while-right
    s64vector-index
    s64vector-index-right
    s64vector-skip
    s64vector-skip-right
    s64vector-any
    s64vector-every
    s64vector-partition
    s64vector-filter
    s64vector-remove
    s64vector-swap!
    s64vector-fill!
    s64vector-reverse!
    s64vector-copy!
    s64vector-reverse-copy!
    s64vector-unfold!
    s64vector-unfold-right!
    reverse-s64vector->list
    reverse-list->s64vector
    s64vector->vector
    vector->s64vector
    make-s64vector-generator
    s64vector-comparator
    write-s64vector)
  (import (srfi 160 internal))
  (begin
    (define s64vector-unfold (%hv-make-unfold %hv-desc-s64))
    (define s64vector-unfold-right (%hv-make-unfold-right %hv-desc-s64))
    (define s64vector-copy (%hv-make-copy %hv-desc-s64))
    (define s64vector-reverse-copy (%hv-make-reverse-copy %hv-desc-s64))
    (define s64vector-append (%hv-make-append %hv-desc-s64))
    (define s64vector-concatenate (%hv-make-concatenate %hv-desc-s64))
    (define s64vector-append-subvectors (%hv-make-append-subvectors %hv-desc-s64))
    (define s64vector-empty? (%hv-make-empty? %hv-desc-s64))
    (define s64vector= (%hv-make-= %hv-desc-s64))
    (define s64vector-take (%hv-make-take %hv-desc-s64))
    (define s64vector-take-right (%hv-make-take-right %hv-desc-s64))
    (define s64vector-drop (%hv-make-drop %hv-desc-s64))
    (define s64vector-drop-right (%hv-make-drop-right %hv-desc-s64))
    (define s64vector-segment (%hv-make-segment %hv-desc-s64))
    (define s64vector-fold (%hv-make-fold %hv-desc-s64))
    (define s64vector-fold-right (%hv-make-fold-right %hv-desc-s64))
    (define s64vector-map (%hv-make-map %hv-desc-s64))
    (define s64vector-map! (%hv-make-map! %hv-desc-s64))
    (define s64vector-for-each (%hv-make-for-each %hv-desc-s64))
    (define s64vector-count (%hv-make-count %hv-desc-s64))
    (define s64vector-cumulate (%hv-make-cumulate %hv-desc-s64))
    (define s64vector-take-while (%hv-make-take-while %hv-desc-s64))
    (define s64vector-take-while-right (%hv-make-take-while-right %hv-desc-s64))
    (define s64vector-drop-while (%hv-make-drop-while %hv-desc-s64))
    (define s64vector-drop-while-right (%hv-make-drop-while-right %hv-desc-s64))
    (define s64vector-index (%hv-make-index %hv-desc-s64))
    (define s64vector-index-right (%hv-make-index-right %hv-desc-s64))
    (define s64vector-skip (%hv-make-skip %hv-desc-s64))
    (define s64vector-skip-right (%hv-make-skip-right %hv-desc-s64))
    (define s64vector-any (%hv-make-any %hv-desc-s64))
    (define s64vector-every (%hv-make-every %hv-desc-s64))
    (define s64vector-partition (%hv-make-partition %hv-desc-s64))
    (define s64vector-filter (%hv-make-filter %hv-desc-s64))
    (define s64vector-remove (%hv-make-remove %hv-desc-s64))
    (define s64vector-swap! (%hv-make-swap! %hv-desc-s64))
    (define s64vector-fill! (%hv-make-fill! %hv-desc-s64))
    (define s64vector-reverse! (%hv-make-reverse! %hv-desc-s64))
    (define s64vector-copy! (%hv-make-copy! %hv-desc-s64))
    (define s64vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-s64))
    (define s64vector-unfold! (%hv-make-unfold! %hv-desc-s64))
    (define s64vector-unfold-right! (%hv-make-unfold-right! %hv-desc-s64))
    (define reverse-s64vector->list (%hv-make-reverse->list %hv-desc-s64))
    (define reverse-list->s64vector (%hv-make-reverse-list-> %hv-desc-s64))
    (define s64vector->vector (%hv-make->vector %hv-desc-s64))
    (define vector->s64vector (%hv-make-vector-> %hv-desc-s64))
    (define make-s64vector-generator (%hv-make-generator %hv-desc-s64))
    (define s64vector-comparator (%hv-make-comparator %hv-desc-s64))
    (define write-s64vector (%hv-make-write %hv-desc-s64))))
