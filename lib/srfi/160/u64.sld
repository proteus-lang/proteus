;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 u64)
;;; Conforms to SRFI 160: u64 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 u64)
  (export
    make-u64vector
    u64vector
    u64vector?
    u64vector-length
    u64vector-ref
    u64vector-set!
    u64vector->list
    list->u64vector
    u64?
    u64vector-unfold
    u64vector-unfold-right
    u64vector-copy
    u64vector-reverse-copy
    u64vector-append
    u64vector-concatenate
    u64vector-append-subvectors
    u64vector-empty?
    u64vector=
    u64vector-take
    u64vector-take-right
    u64vector-drop
    u64vector-drop-right
    u64vector-segment
    u64vector-fold
    u64vector-fold-right
    u64vector-map
    u64vector-map!
    u64vector-for-each
    u64vector-count
    u64vector-cumulate
    u64vector-take-while
    u64vector-take-while-right
    u64vector-drop-while
    u64vector-drop-while-right
    u64vector-index
    u64vector-index-right
    u64vector-skip
    u64vector-skip-right
    u64vector-any
    u64vector-every
    u64vector-partition
    u64vector-filter
    u64vector-remove
    u64vector-swap!
    u64vector-fill!
    u64vector-reverse!
    u64vector-copy!
    u64vector-reverse-copy!
    u64vector-unfold!
    u64vector-unfold-right!
    reverse-u64vector->list
    reverse-list->u64vector
    u64vector->vector
    vector->u64vector
    make-u64vector-generator
    u64vector-comparator
    write-u64vector)
  (import (srfi 160 internal))
  (begin
    (define u64vector-unfold (%hv-make-unfold %hv-desc-u64))
    (define u64vector-unfold-right (%hv-make-unfold-right %hv-desc-u64))
    (define u64vector-copy (%hv-make-copy %hv-desc-u64))
    (define u64vector-reverse-copy (%hv-make-reverse-copy %hv-desc-u64))
    (define u64vector-append (%hv-make-append %hv-desc-u64))
    (define u64vector-concatenate (%hv-make-concatenate %hv-desc-u64))
    (define u64vector-append-subvectors (%hv-make-append-subvectors %hv-desc-u64))
    (define u64vector-empty? (%hv-make-empty? %hv-desc-u64))
    (define u64vector= (%hv-make-= %hv-desc-u64))
    (define u64vector-take (%hv-make-take %hv-desc-u64))
    (define u64vector-take-right (%hv-make-take-right %hv-desc-u64))
    (define u64vector-drop (%hv-make-drop %hv-desc-u64))
    (define u64vector-drop-right (%hv-make-drop-right %hv-desc-u64))
    (define u64vector-segment (%hv-make-segment %hv-desc-u64))
    (define u64vector-fold (%hv-make-fold %hv-desc-u64))
    (define u64vector-fold-right (%hv-make-fold-right %hv-desc-u64))
    (define u64vector-map (%hv-make-map %hv-desc-u64))
    (define u64vector-map! (%hv-make-map! %hv-desc-u64))
    (define u64vector-for-each (%hv-make-for-each %hv-desc-u64))
    (define u64vector-count (%hv-make-count %hv-desc-u64))
    (define u64vector-cumulate (%hv-make-cumulate %hv-desc-u64))
    (define u64vector-take-while (%hv-make-take-while %hv-desc-u64))
    (define u64vector-take-while-right (%hv-make-take-while-right %hv-desc-u64))
    (define u64vector-drop-while (%hv-make-drop-while %hv-desc-u64))
    (define u64vector-drop-while-right (%hv-make-drop-while-right %hv-desc-u64))
    (define u64vector-index (%hv-make-index %hv-desc-u64))
    (define u64vector-index-right (%hv-make-index-right %hv-desc-u64))
    (define u64vector-skip (%hv-make-skip %hv-desc-u64))
    (define u64vector-skip-right (%hv-make-skip-right %hv-desc-u64))
    (define u64vector-any (%hv-make-any %hv-desc-u64))
    (define u64vector-every (%hv-make-every %hv-desc-u64))
    (define u64vector-partition (%hv-make-partition %hv-desc-u64))
    (define u64vector-filter (%hv-make-filter %hv-desc-u64))
    (define u64vector-remove (%hv-make-remove %hv-desc-u64))
    (define u64vector-swap! (%hv-make-swap! %hv-desc-u64))
    (define u64vector-fill! (%hv-make-fill! %hv-desc-u64))
    (define u64vector-reverse! (%hv-make-reverse! %hv-desc-u64))
    (define u64vector-copy! (%hv-make-copy! %hv-desc-u64))
    (define u64vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-u64))
    (define u64vector-unfold! (%hv-make-unfold! %hv-desc-u64))
    (define u64vector-unfold-right! (%hv-make-unfold-right! %hv-desc-u64))
    (define reverse-u64vector->list (%hv-make-reverse->list %hv-desc-u64))
    (define reverse-list->u64vector (%hv-make-reverse-list-> %hv-desc-u64))
    (define u64vector->vector (%hv-make->vector %hv-desc-u64))
    (define vector->u64vector (%hv-make-vector-> %hv-desc-u64))
    (define make-u64vector-generator (%hv-make-generator %hv-desc-u64))
    (define u64vector-comparator (%hv-make-comparator %hv-desc-u64))
    (define write-u64vector (%hv-make-write %hv-desc-u64))))
