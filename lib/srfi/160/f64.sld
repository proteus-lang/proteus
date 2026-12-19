;;; =======================================================================
;;; SRFI Standard Library: (srfi 160 f64)
;;; Conforms to SRFI 160: f64 Homogeneous Numeric Vectors (57 identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 160 f64)
  (export
    make-f64vector
    f64vector
    f64vector?
    f64vector-length
    f64vector-ref
    f64vector-set!
    f64vector->list
    list->f64vector
    f64?
    f64vector-unfold
    f64vector-unfold-right
    f64vector-copy
    f64vector-reverse-copy
    f64vector-append
    f64vector-concatenate
    f64vector-append-subvectors
    f64vector-empty?
    f64vector=
    f64vector-take
    f64vector-take-right
    f64vector-drop
    f64vector-drop-right
    f64vector-segment
    f64vector-fold
    f64vector-fold-right
    f64vector-map
    f64vector-map!
    f64vector-for-each
    f64vector-count
    f64vector-cumulate
    f64vector-take-while
    f64vector-take-while-right
    f64vector-drop-while
    f64vector-drop-while-right
    f64vector-index
    f64vector-index-right
    f64vector-skip
    f64vector-skip-right
    f64vector-any
    f64vector-every
    f64vector-partition
    f64vector-filter
    f64vector-remove
    f64vector-swap!
    f64vector-fill!
    f64vector-reverse!
    f64vector-copy!
    f64vector-reverse-copy!
    f64vector-unfold!
    f64vector-unfold-right!
    reverse-f64vector->list
    reverse-list->f64vector
    f64vector->vector
    vector->f64vector
    make-f64vector-generator
    f64vector-comparator
    write-f64vector)
  (import (srfi 160 internal))
  (begin
    (define f64vector-unfold (%hv-make-unfold %hv-desc-f64))
    (define f64vector-unfold-right (%hv-make-unfold-right %hv-desc-f64))
    (define f64vector-copy (%hv-make-copy %hv-desc-f64))
    (define f64vector-reverse-copy (%hv-make-reverse-copy %hv-desc-f64))
    (define f64vector-append (%hv-make-append %hv-desc-f64))
    (define f64vector-concatenate (%hv-make-concatenate %hv-desc-f64))
    (define f64vector-append-subvectors (%hv-make-append-subvectors %hv-desc-f64))
    (define f64vector-empty? (%hv-make-empty? %hv-desc-f64))
    (define f64vector= (%hv-make-= %hv-desc-f64))
    (define f64vector-take (%hv-make-take %hv-desc-f64))
    (define f64vector-take-right (%hv-make-take-right %hv-desc-f64))
    (define f64vector-drop (%hv-make-drop %hv-desc-f64))
    (define f64vector-drop-right (%hv-make-drop-right %hv-desc-f64))
    (define f64vector-segment (%hv-make-segment %hv-desc-f64))
    (define f64vector-fold (%hv-make-fold %hv-desc-f64))
    (define f64vector-fold-right (%hv-make-fold-right %hv-desc-f64))
    (define f64vector-map (%hv-make-map %hv-desc-f64))
    (define f64vector-map! (%hv-make-map! %hv-desc-f64))
    (define f64vector-for-each (%hv-make-for-each %hv-desc-f64))
    (define f64vector-count (%hv-make-count %hv-desc-f64))
    (define f64vector-cumulate (%hv-make-cumulate %hv-desc-f64))
    (define f64vector-take-while (%hv-make-take-while %hv-desc-f64))
    (define f64vector-take-while-right (%hv-make-take-while-right %hv-desc-f64))
    (define f64vector-drop-while (%hv-make-drop-while %hv-desc-f64))
    (define f64vector-drop-while-right (%hv-make-drop-while-right %hv-desc-f64))
    (define f64vector-index (%hv-make-index %hv-desc-f64))
    (define f64vector-index-right (%hv-make-index-right %hv-desc-f64))
    (define f64vector-skip (%hv-make-skip %hv-desc-f64))
    (define f64vector-skip-right (%hv-make-skip-right %hv-desc-f64))
    (define f64vector-any (%hv-make-any %hv-desc-f64))
    (define f64vector-every (%hv-make-every %hv-desc-f64))
    (define f64vector-partition (%hv-make-partition %hv-desc-f64))
    (define f64vector-filter (%hv-make-filter %hv-desc-f64))
    (define f64vector-remove (%hv-make-remove %hv-desc-f64))
    (define f64vector-swap! (%hv-make-swap! %hv-desc-f64))
    (define f64vector-fill! (%hv-make-fill! %hv-desc-f64))
    (define f64vector-reverse! (%hv-make-reverse! %hv-desc-f64))
    (define f64vector-copy! (%hv-make-copy! %hv-desc-f64))
    (define f64vector-reverse-copy! (%hv-make-reverse-copy! %hv-desc-f64))
    (define f64vector-unfold! (%hv-make-unfold! %hv-desc-f64))
    (define f64vector-unfold-right! (%hv-make-unfold-right! %hv-desc-f64))
    (define reverse-f64vector->list (%hv-make-reverse->list %hv-desc-f64))
    (define reverse-list->f64vector (%hv-make-reverse-list-> %hv-desc-f64))
    (define f64vector->vector (%hv-make->vector %hv-desc-f64))
    (define vector->f64vector (%hv-make-vector-> %hv-desc-f64))
    (define make-f64vector-generator (%hv-make-generator %hv-desc-f64))
    (define f64vector-comparator (%hv-make-comparator %hv-desc-f64))
    (define write-f64vector (%hv-make-write %hv-desc-f64))))
