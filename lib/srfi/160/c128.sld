;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 c128)
;;; Conforms to SRFI 160: c128 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 c128)
  (export
    make-c128vector
    c128vector
    c128vector?
    c128vector-length
    c128vector-ref
    c128vector-set!
    c128vector->list
    list->c128vector
    c128?
    c128vector-unfold
    c128vector-unfold-right
    c128vector-copy
    c128vector-reverse-copy
    c128vector-append
    c128vector-concatenate
    c128vector-append-subvectors
    c128vector-empty?
    c128vector=
    c128vector-take
    c128vector-take-right
    c128vector-drop
    c128vector-drop-right
    c128vector-segment
    c128vector-fold
    c128vector-fold-right
    c128vector-map
    c128vector-map!
    c128vector-for-each
    c128vector-count
    c128vector-cumulate
    c128vector-take-while
    c128vector-take-while-right
    c128vector-drop-while
    c128vector-drop-while-right
    c128vector-index
    c128vector-index-right
    c128vector-skip
    c128vector-skip-right
    c128vector-any
    c128vector-every
    c128vector-partition
    c128vector-filter
    c128vector-remove
    c128vector-swap!
    c128vector-fill!
    c128vector-reverse!
    c128vector-copy!
    c128vector-reverse-copy!
    c128vector-unfold!
    c128vector-unfold-right!
    reverse-c128vector->list
    reverse-list->c128vector
    c128vector->vector
    vector->c128vector
    make-c128vector-generator
    c128vector-comparator
    write-c128vector)
  (import (srfi 160 internal))
  (begin
    (define c128vector-unfold (%hv-make-unfold %hv-desc-c128))
    (define c128vector-unfold-right (%hv-make-unfold-right %hv-desc-c128))
    (define c128vector-copy (%hv-make-copy %hv-desc-c128))
    (define c128vector-reverse-copy (%hv-make-reverse-copy %hv-desc-c128))
    (define c128vector-append (%hv-make-append %hv-desc-c128))
    (define c128vector-concatenate (%hv-make-concatenate %hv-desc-c128))
    (define c128vector-append-subvectors (%hv-make-append-subvectors %hv-desc-c128))
    (define c128vector-empty? (%hv-make-empty? %hv-desc-c128))
    (define c128vector= (%hv-make-= %hv-desc-c128))
    (define c128vector-take (%hv-make-take %hv-desc-c128))
    (define c128vector-take-right (%hv-make-take-right %hv-desc-c128))
    (define c128vector-drop (%hv-make-drop %hv-desc-c128))
    (define c128vector-drop-right (%hv-make-drop-right %hv-desc-c128))
    (define c128vector-segment (%hv-make-segment %hv-desc-c128))
    (define c128vector-fold (%hv-make-fold %hv-desc-c128))
    (define c128vector-fold-right (%hv-make-fold-right %hv-desc-c128))
    (define c128vector-map (%hv-make-map %hv-desc-c128))
    (define c128vector-map! (%hv-make-map! %hv-desc-c128))
    (define c128vector-for-each (%hv-make-for-each %hv-desc-c128))
    (define c128vector-count (%hv-make-count %hv-desc-c128))
    (define c128vector-cumulate (%hv-make-cumulate %hv-desc-c128))
    (define c128vector-take-while (%hv-make-take-while %hv-desc-c128))
    (define c128vector-take-while-right (%hv-make-take-while-right %hv-desc-c128))
    (define c128vector-drop-while (%hv-make-drop-while %hv-desc-c128))
    (define c128vector-drop-while-right (%hv-make-drop-while-right %hv-desc-c128))
    (define c128vector-index (%hv-make-index %hv-desc-c128))
    (define c128vector-index-right (%hv-make-index-right %hv-desc-c128))
    (define c128vector-skip (%hv-make-skip %hv-desc-c128))
    (define c128vector-skip-right (%hv-make-skip-right %hv-desc-c128))
    (define c128vector-any (%hv-make-any %hv-desc-c128))
    (define c128vector-every (%hv-make-every %hv-desc-c128))
    (define c128vector-partition (%hv-make-partition %hv-desc-c128))
    (define c128vector-filter (%hv-make-filter %hv-desc-c128))
    (define c128vector-remove (%hv-make-remove %hv-desc-c128))
    (define c128vector-swap! (%hv-make-swap! %hv-desc-c128))
    (define c128vector-fill! (%hv-make-fill! %hv-desc-c128))
    (define c128vector-reverse! (%hv-make-reverse! %hv-desc-c128))
    (define c128vector-copy! (%hv-make-copy! %hv-desc-c128))
    (define c128vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-c128))
    (define c128vector-unfold! (%hv-make-unfold! %hv-desc-c128))
    (define c128vector-unfold-right! (%hv-make-unfold-right! %hv-desc-c128))
    (define reverse-c128vector->list (%hv-make-reverse->list %hv-desc-c128))
    (define reverse-list->c128vector (%hv-make-reverse-list-> %hv-desc-c128))
    (define c128vector->vector (%hv-make->vector %hv-desc-c128))
    (define vector->c128vector (%hv-make-vector-> %hv-desc-c128))
    (define make-c128vector-generator (%hv-make-generator %hv-desc-c128))
    (define c128vector-comparator (%hv-make-comparator %hv-desc-c128))
    (define write-c128vector (%hv-make-write %hv-desc-c128))))
