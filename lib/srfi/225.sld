;;; =======================================================================
;;; Library: (srfi 225)
;;; Specification: SRFI 225 (Dictionaries)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 225)
  (export
    ;; DTO & error
    dto? make-dto dictionary-error?
    ;; Predicates & metadata
    dictionary? dict-pure? dict-empty? dict-contains? dict=?
    dict-size dict-comparator
    ;; Lookup & update
    dict-ref dict-ref/default
    dict-set! dict-adjoin! dict-delete! dict-delete-all! dict-replace!
    dict-intern! dict-update! dict-update/default! dict-find-update! dict-pop!
    ;; Whole-dictionary & iteration
    dict-map dict-filter dict-remove
    dict-count dict-any dict-every
    dict-keys dict-values dict-entries
    dict-fold dict-map->list dict->alist dict-for-each dict->generator
    ;; Built-in DTOs
    make-alist-dto eq-alist-dto eqv-alist-dto equal-alist-dto
    hash-table-dto fxmapping-dto mapping-dto hashmap-dto)
  (import
    (scheme base)
    (srfi 128)
    (srfi 125)
    (srfi 146)
    (srfi 146 hash)
    (srfi 224))
  (include "../core/dictionary.scm"))
