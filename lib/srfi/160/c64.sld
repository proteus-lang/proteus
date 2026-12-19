;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 c64)
;;; Conforms to SRFI 160: c64 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 c64)
  (export
    make-c64vector
    c64vector
    c64vector?
    c64vector-length
    c64vector-ref
    c64vector-set!
    c64vector->list
    list->c64vector
    c64?
    c64vector-unfold
    c64vector-unfold-right
    c64vector-copy
    c64vector-reverse-copy
    c64vector-append
    c64vector-concatenate
    c64vector-append-subvectors
    c64vector-empty?
    c64vector=
    c64vector-take
    c64vector-take-right
    c64vector-drop
    c64vector-drop-right
    c64vector-segment
    c64vector-fold
    c64vector-fold-right
    c64vector-map
    c64vector-map!
    c64vector-for-each
    c64vector-count
    c64vector-cumulate
    c64vector-take-while
    c64vector-take-while-right
    c64vector-drop-while
    c64vector-drop-while-right
    c64vector-index
    c64vector-index-right
    c64vector-skip
    c64vector-skip-right
    c64vector-any
    c64vector-every
    c64vector-partition
    c64vector-filter
    c64vector-remove
    c64vector-swap!
    c64vector-fill!
    c64vector-reverse!
    c64vector-copy!
    c64vector-reverse-copy!
    c64vector-unfold!
    c64vector-unfold-right!
    reverse-c64vector->list
    reverse-list->c64vector
    c64vector->vector
    vector->c64vector
    make-c64vector-generator
    c64vector-comparator
    write-c64vector)
  (import (srfi 160 internal))
  (begin
    (define c64vector-unfold (%hv-make-unfold %hv-desc-c64))
    (define c64vector-unfold-right (%hv-make-unfold-right %hv-desc-c64))
    (define c64vector-copy (%hv-make-copy %hv-desc-c64))
    (define c64vector-reverse-copy (%hv-make-reverse-copy %hv-desc-c64))
    (define c64vector-append (%hv-make-append %hv-desc-c64))
    (define c64vector-concatenate (%hv-make-concatenate %hv-desc-c64))
    (define c64vector-append-subvectors (%hv-make-append-subvectors %hv-desc-c64))
    (define c64vector-empty? (%hv-make-empty? %hv-desc-c64))
    (define c64vector= (%hv-make-= %hv-desc-c64))
    (define c64vector-take (%hv-make-take %hv-desc-c64))
    (define c64vector-take-right (%hv-make-take-right %hv-desc-c64))
    (define c64vector-drop (%hv-make-drop %hv-desc-c64))
    (define c64vector-drop-right (%hv-make-drop-right %hv-desc-c64))
    (define c64vector-segment (%hv-make-segment %hv-desc-c64))
    (define c64vector-fold (%hv-make-fold %hv-desc-c64))
    (define c64vector-fold-right (%hv-make-fold-right %hv-desc-c64))
    (define c64vector-map (%hv-make-map %hv-desc-c64))
    (define c64vector-map! (%hv-make-map! %hv-desc-c64))
    (define c64vector-for-each (%hv-make-for-each %hv-desc-c64))
    (define c64vector-count (%hv-make-count %hv-desc-c64))
    (define c64vector-cumulate (%hv-make-cumulate %hv-desc-c64))
    (define c64vector-take-while (%hv-make-take-while %hv-desc-c64))
    (define c64vector-take-while-right (%hv-make-take-while-right %hv-desc-c64))
    (define c64vector-drop-while (%hv-make-drop-while %hv-desc-c64))
    (define c64vector-drop-while-right (%hv-make-drop-while-right %hv-desc-c64))
    (define c64vector-index (%hv-make-index %hv-desc-c64))
    (define c64vector-index-right (%hv-make-index-right %hv-desc-c64))
    (define c64vector-skip (%hv-make-skip %hv-desc-c64))
    (define c64vector-skip-right (%hv-make-skip-right %hv-desc-c64))
    (define c64vector-any (%hv-make-any %hv-desc-c64))
    (define c64vector-every (%hv-make-every %hv-desc-c64))
    (define c64vector-partition (%hv-make-partition %hv-desc-c64))
    (define c64vector-filter (%hv-make-filter %hv-desc-c64))
    (define c64vector-remove (%hv-make-remove %hv-desc-c64))
    (define c64vector-swap! (%hv-make-swap! %hv-desc-c64))
    (define c64vector-fill! (%hv-make-fill! %hv-desc-c64))
    (define c64vector-reverse! (%hv-make-reverse! %hv-desc-c64))
    (define c64vector-copy! (%hv-make-copy! %hv-desc-c64))
    (define c64vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-c64))
    (define c64vector-unfold! (%hv-make-unfold! %hv-desc-c64))
    (define c64vector-unfold-right! (%hv-make-unfold-right! %hv-desc-c64))
    (define reverse-c64vector->list (%hv-make-reverse->list %hv-desc-c64))
    (define reverse-list->c64vector (%hv-make-reverse-list-> %hv-desc-c64))
    (define c64vector->vector (%hv-make->vector %hv-desc-c64))
    (define vector->c64vector (%hv-make-vector-> %hv-desc-c64))
    (define make-c64vector-generator (%hv-make-generator %hv-desc-c64))
    (define c64vector-comparator (%hv-make-comparator %hv-desc-c64))
    (define write-c64vector (%hv-make-write %hv-desc-c64))))
