;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 f32)
;;; Conforms to SRFI 160: f32 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 f32)
  (export
    make-f32vector
    f32vector
    f32vector?
    f32vector-length
    f32vector-ref
    f32vector-set!
    f32vector->list
    list->f32vector
    f32?
    f32vector-unfold
    f32vector-unfold-right
    f32vector-copy
    f32vector-reverse-copy
    f32vector-append
    f32vector-concatenate
    f32vector-append-subvectors
    f32vector-empty?
    f32vector=
    f32vector-take
    f32vector-take-right
    f32vector-drop
    f32vector-drop-right
    f32vector-segment
    f32vector-fold
    f32vector-fold-right
    f32vector-map
    f32vector-map!
    f32vector-for-each
    f32vector-count
    f32vector-cumulate
    f32vector-take-while
    f32vector-take-while-right
    f32vector-drop-while
    f32vector-drop-while-right
    f32vector-index
    f32vector-index-right
    f32vector-skip
    f32vector-skip-right
    f32vector-any
    f32vector-every
    f32vector-partition
    f32vector-filter
    f32vector-remove
    f32vector-swap!
    f32vector-fill!
    f32vector-reverse!
    f32vector-copy!
    f32vector-reverse-copy!
    f32vector-unfold!
    f32vector-unfold-right!
    reverse-f32vector->list
    reverse-list->f32vector
    f32vector->vector
    vector->f32vector
    make-f32vector-generator
    f32vector-comparator
    write-f32vector)
  (import (srfi 160 internal))
  (begin
    (define f32vector-unfold (%hv-make-unfold %hv-desc-f32))
    (define f32vector-unfold-right (%hv-make-unfold-right %hv-desc-f32))
    (define f32vector-copy (%hv-make-copy %hv-desc-f32))
    (define f32vector-reverse-copy (%hv-make-reverse-copy %hv-desc-f32))
    (define f32vector-append (%hv-make-append %hv-desc-f32))
    (define f32vector-concatenate (%hv-make-concatenate %hv-desc-f32))
    (define f32vector-append-subvectors (%hv-make-append-subvectors %hv-desc-f32))
    (define f32vector-empty? (%hv-make-empty? %hv-desc-f32))
    (define f32vector= (%hv-make-= %hv-desc-f32))
    (define f32vector-take (%hv-make-take %hv-desc-f32))
    (define f32vector-take-right (%hv-make-take-right %hv-desc-f32))
    (define f32vector-drop (%hv-make-drop %hv-desc-f32))
    (define f32vector-drop-right (%hv-make-drop-right %hv-desc-f32))
    (define f32vector-segment (%hv-make-segment %hv-desc-f32))
    (define f32vector-fold (%hv-make-fold %hv-desc-f32))
    (define f32vector-fold-right (%hv-make-fold-right %hv-desc-f32))
    (define f32vector-map (%hv-make-map %hv-desc-f32))
    (define f32vector-map! (%hv-make-map! %hv-desc-f32))
    (define f32vector-for-each (%hv-make-for-each %hv-desc-f32))
    (define f32vector-count (%hv-make-count %hv-desc-f32))
    (define f32vector-cumulate (%hv-make-cumulate %hv-desc-f32))
    (define f32vector-take-while (%hv-make-take-while %hv-desc-f32))
    (define f32vector-take-while-right (%hv-make-take-while-right %hv-desc-f32))
    (define f32vector-drop-while (%hv-make-drop-while %hv-desc-f32))
    (define f32vector-drop-while-right (%hv-make-drop-while-right %hv-desc-f32))
    (define f32vector-index (%hv-make-index %hv-desc-f32))
    (define f32vector-index-right (%hv-make-index-right %hv-desc-f32))
    (define f32vector-skip (%hv-make-skip %hv-desc-f32))
    (define f32vector-skip-right (%hv-make-skip-right %hv-desc-f32))
    (define f32vector-any (%hv-make-any %hv-desc-f32))
    (define f32vector-every (%hv-make-every %hv-desc-f32))
    (define f32vector-partition (%hv-make-partition %hv-desc-f32))
    (define f32vector-filter (%hv-make-filter %hv-desc-f32))
    (define f32vector-remove (%hv-make-remove %hv-desc-f32))
    (define f32vector-swap! (%hv-make-swap! %hv-desc-f32))
    (define f32vector-fill! (%hv-make-fill! %hv-desc-f32))
    (define f32vector-reverse! (%hv-make-reverse! %hv-desc-f32))
    (define f32vector-copy! (%hv-make-copy! %hv-desc-f32))
    (define f32vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-f32))
    (define f32vector-unfold! (%hv-make-unfold! %hv-desc-f32))
    (define f32vector-unfold-right! (%hv-make-unfold-right! %hv-desc-f32))
    (define reverse-f32vector->list (%hv-make-reverse->list %hv-desc-f32))
    (define reverse-list->f32vector (%hv-make-reverse-list-> %hv-desc-f32))
    (define f32vector->vector (%hv-make->vector %hv-desc-f32))
    (define vector->f32vector (%hv-make-vector-> %hv-desc-f32))
    (define make-f32vector-generator (%hv-make-generator %hv-desc-f32))
    (define f32vector-comparator (%hv-make-comparator %hv-desc-f32))
    (define write-f32vector (%hv-make-write %hv-desc-f32))))
