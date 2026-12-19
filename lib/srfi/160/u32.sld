;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 u32)
;;; Conforms to SRFI 160: u32 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 u32)
  (export
    make-u32vector
    u32vector
    u32vector?
    u32vector-length
    u32vector-ref
    u32vector-set!
    u32vector->list
    list->u32vector
    u32?
    u32vector-unfold
    u32vector-unfold-right
    u32vector-copy
    u32vector-reverse-copy
    u32vector-append
    u32vector-concatenate
    u32vector-append-subvectors
    u32vector-empty?
    u32vector=
    u32vector-take
    u32vector-take-right
    u32vector-drop
    u32vector-drop-right
    u32vector-segment
    u32vector-fold
    u32vector-fold-right
    u32vector-map
    u32vector-map!
    u32vector-for-each
    u32vector-count
    u32vector-cumulate
    u32vector-take-while
    u32vector-take-while-right
    u32vector-drop-while
    u32vector-drop-while-right
    u32vector-index
    u32vector-index-right
    u32vector-skip
    u32vector-skip-right
    u32vector-any
    u32vector-every
    u32vector-partition
    u32vector-filter
    u32vector-remove
    u32vector-swap!
    u32vector-fill!
    u32vector-reverse!
    u32vector-copy!
    u32vector-reverse-copy!
    u32vector-unfold!
    u32vector-unfold-right!
    reverse-u32vector->list
    reverse-list->u32vector
    u32vector->vector
    vector->u32vector
    make-u32vector-generator
    u32vector-comparator
    write-u32vector)
  (import (srfi 160 internal))
  (begin
    (define u32vector-unfold (%hv-make-unfold %hv-desc-u32))
    (define u32vector-unfold-right (%hv-make-unfold-right %hv-desc-u32))
    (define u32vector-copy (%hv-make-copy %hv-desc-u32))
    (define u32vector-reverse-copy (%hv-make-reverse-copy %hv-desc-u32))
    (define u32vector-append (%hv-make-append %hv-desc-u32))
    (define u32vector-concatenate (%hv-make-concatenate %hv-desc-u32))
    (define u32vector-append-subvectors (%hv-make-append-subvectors %hv-desc-u32))
    (define u32vector-empty? (%hv-make-empty? %hv-desc-u32))
    (define u32vector= (%hv-make-= %hv-desc-u32))
    (define u32vector-take (%hv-make-take %hv-desc-u32))
    (define u32vector-take-right (%hv-make-take-right %hv-desc-u32))
    (define u32vector-drop (%hv-make-drop %hv-desc-u32))
    (define u32vector-drop-right (%hv-make-drop-right %hv-desc-u32))
    (define u32vector-segment (%hv-make-segment %hv-desc-u32))
    (define u32vector-fold (%hv-make-fold %hv-desc-u32))
    (define u32vector-fold-right (%hv-make-fold-right %hv-desc-u32))
    (define u32vector-map (%hv-make-map %hv-desc-u32))
    (define u32vector-map! (%hv-make-map! %hv-desc-u32))
    (define u32vector-for-each (%hv-make-for-each %hv-desc-u32))
    (define u32vector-count (%hv-make-count %hv-desc-u32))
    (define u32vector-cumulate (%hv-make-cumulate %hv-desc-u32))
    (define u32vector-take-while (%hv-make-take-while %hv-desc-u32))
    (define u32vector-take-while-right (%hv-make-take-while-right %hv-desc-u32))
    (define u32vector-drop-while (%hv-make-drop-while %hv-desc-u32))
    (define u32vector-drop-while-right (%hv-make-drop-while-right %hv-desc-u32))
    (define u32vector-index (%hv-make-index %hv-desc-u32))
    (define u32vector-index-right (%hv-make-index-right %hv-desc-u32))
    (define u32vector-skip (%hv-make-skip %hv-desc-u32))
    (define u32vector-skip-right (%hv-make-skip-right %hv-desc-u32))
    (define u32vector-any (%hv-make-any %hv-desc-u32))
    (define u32vector-every (%hv-make-every %hv-desc-u32))
    (define u32vector-partition (%hv-make-partition %hv-desc-u32))
    (define u32vector-filter (%hv-make-filter %hv-desc-u32))
    (define u32vector-remove (%hv-make-remove %hv-desc-u32))
    (define u32vector-swap! (%hv-make-swap! %hv-desc-u32))
    (define u32vector-fill! (%hv-make-fill! %hv-desc-u32))
    (define u32vector-reverse! (%hv-make-reverse! %hv-desc-u32))
    (define u32vector-copy! (%hv-make-copy! %hv-desc-u32))
    (define u32vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-u32))
    (define u32vector-unfold! (%hv-make-unfold! %hv-desc-u32))
    (define u32vector-unfold-right! (%hv-make-unfold-right! %hv-desc-u32))
    (define reverse-u32vector->list (%hv-make-reverse->list %hv-desc-u32))
    (define reverse-list->u32vector (%hv-make-reverse-list-> %hv-desc-u32))
    (define u32vector->vector (%hv-make->vector %hv-desc-u32))
    (define vector->u32vector (%hv-make-vector-> %hv-desc-u32))
    (define make-u32vector-generator (%hv-make-generator %hv-desc-u32))
    (define u32vector-comparator (%hv-make-comparator %hv-desc-u32))
    (define write-u32vector (%hv-make-write %hv-desc-u32))))
