;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 u16)
;;; Conforms to SRFI 160: u16 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 u16)
  (export
    make-u16vector
    u16vector
    u16vector?
    u16vector-length
    u16vector-ref
    u16vector-set!
    u16vector->list
    list->u16vector
    u16?
    u16vector-unfold
    u16vector-unfold-right
    u16vector-copy
    u16vector-reverse-copy
    u16vector-append
    u16vector-concatenate
    u16vector-append-subvectors
    u16vector-empty?
    u16vector=
    u16vector-take
    u16vector-take-right
    u16vector-drop
    u16vector-drop-right
    u16vector-segment
    u16vector-fold
    u16vector-fold-right
    u16vector-map
    u16vector-map!
    u16vector-for-each
    u16vector-count
    u16vector-cumulate
    u16vector-take-while
    u16vector-take-while-right
    u16vector-drop-while
    u16vector-drop-while-right
    u16vector-index
    u16vector-index-right
    u16vector-skip
    u16vector-skip-right
    u16vector-any
    u16vector-every
    u16vector-partition
    u16vector-filter
    u16vector-remove
    u16vector-swap!
    u16vector-fill!
    u16vector-reverse!
    u16vector-copy!
    u16vector-reverse-copy!
    u16vector-unfold!
    u16vector-unfold-right!
    reverse-u16vector->list
    reverse-list->u16vector
    u16vector->vector
    vector->u16vector
    make-u16vector-generator
    u16vector-comparator
    write-u16vector)
  (import (srfi 160 internal))
  (begin
    (define u16vector-unfold (%hv-make-unfold %hv-desc-u16))
    (define u16vector-unfold-right (%hv-make-unfold-right %hv-desc-u16))
    (define u16vector-copy (%hv-make-copy %hv-desc-u16))
    (define u16vector-reverse-copy (%hv-make-reverse-copy %hv-desc-u16))
    (define u16vector-append (%hv-make-append %hv-desc-u16))
    (define u16vector-concatenate (%hv-make-concatenate %hv-desc-u16))
    (define u16vector-append-subvectors (%hv-make-append-subvectors %hv-desc-u16))
    (define u16vector-empty? (%hv-make-empty? %hv-desc-u16))
    (define u16vector= (%hv-make-= %hv-desc-u16))
    (define u16vector-take (%hv-make-take %hv-desc-u16))
    (define u16vector-take-right (%hv-make-take-right %hv-desc-u16))
    (define u16vector-drop (%hv-make-drop %hv-desc-u16))
    (define u16vector-drop-right (%hv-make-drop-right %hv-desc-u16))
    (define u16vector-segment (%hv-make-segment %hv-desc-u16))
    (define u16vector-fold (%hv-make-fold %hv-desc-u16))
    (define u16vector-fold-right (%hv-make-fold-right %hv-desc-u16))
    (define u16vector-map (%hv-make-map %hv-desc-u16))
    (define u16vector-map! (%hv-make-map! %hv-desc-u16))
    (define u16vector-for-each (%hv-make-for-each %hv-desc-u16))
    (define u16vector-count (%hv-make-count %hv-desc-u16))
    (define u16vector-cumulate (%hv-make-cumulate %hv-desc-u16))
    (define u16vector-take-while (%hv-make-take-while %hv-desc-u16))
    (define u16vector-take-while-right (%hv-make-take-while-right %hv-desc-u16))
    (define u16vector-drop-while (%hv-make-drop-while %hv-desc-u16))
    (define u16vector-drop-while-right (%hv-make-drop-while-right %hv-desc-u16))
    (define u16vector-index (%hv-make-index %hv-desc-u16))
    (define u16vector-index-right (%hv-make-index-right %hv-desc-u16))
    (define u16vector-skip (%hv-make-skip %hv-desc-u16))
    (define u16vector-skip-right (%hv-make-skip-right %hv-desc-u16))
    (define u16vector-any (%hv-make-any %hv-desc-u16))
    (define u16vector-every (%hv-make-every %hv-desc-u16))
    (define u16vector-partition (%hv-make-partition %hv-desc-u16))
    (define u16vector-filter (%hv-make-filter %hv-desc-u16))
    (define u16vector-remove (%hv-make-remove %hv-desc-u16))
    (define u16vector-swap! (%hv-make-swap! %hv-desc-u16))
    (define u16vector-fill! (%hv-make-fill! %hv-desc-u16))
    (define u16vector-reverse! (%hv-make-reverse! %hv-desc-u16))
    (define u16vector-copy! (%hv-make-copy! %hv-desc-u16))
    (define u16vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-u16))
    (define u16vector-unfold! (%hv-make-unfold! %hv-desc-u16))
    (define u16vector-unfold-right! (%hv-make-unfold-right! %hv-desc-u16))
    (define reverse-u16vector->list (%hv-make-reverse->list %hv-desc-u16))
    (define reverse-list->u16vector (%hv-make-reverse-list-> %hv-desc-u16))
    (define u16vector->vector (%hv-make->vector %hv-desc-u16))
    (define vector->u16vector (%hv-make-vector-> %hv-desc-u16))
    (define make-u16vector-generator (%hv-make-generator %hv-desc-u16))
    (define u16vector-comparator (%hv-make-comparator %hv-desc-u16))
    (define write-u16vector (%hv-make-write %hv-desc-u16))))
