;;; =======================================================================
;;; Library: (srfi 209)
;;; Specification: SRFI 209 (Enums and Enum Sets)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 209)
  (export
    ;; Predicates
    enum-type? enum? enum-type-contains?
    enum=? enum<? enum>? enum<=? enum>=?
    ;; Enum type constructor & accessors
    make-enum-type enum-type enum-name enum-ordinal enum-value
    enum-name->enum enum-ordinal->enum
    enum-name->ordinal enum-name->value enum-ordinal->name enum-ordinal->value
    ;; Enum type inspection
    enum-type-size enum-min enum-max
    enum-type-enums enum-type-names enum-type-values
    enum-next enum-prev
    ;; Comparator
    make-enum-comparator
    ;; Enum set constructors
    enum-empty-set enum-type->enum-set enum-set list->enum-set
    enum-set-projection enum-set-copy make-enumeration
    ;; Enum set predicates
    enum-set? enum-set-contains? enum-set-empty? enum-set-disjoint?
    enum-set=? enum-set<? enum-set>? enum-set<=? enum-set>=?
    enum-set-subset? enum-set-any? enum-set-every?
    ;; Enum set accessors, iteration & filtering
    enum-set-type enum-set-size enum-set->enum-list enum-set->list
    enum-set-map->list enum-set-count
    enum-set-filter enum-set-filter! enum-set-remove enum-set-remove!
    enum-set-for-each enum-set-fold
    ;; Enum set mutators & set algebra
    enum-set-adjoin enum-set-adjoin!
    enum-set-delete enum-set-delete! enum-set-delete-all enum-set-delete-all!
    enum-set-union enum-set-union!
    enum-set-intersection enum-set-intersection!
    enum-set-difference enum-set-difference!
    enum-set-xor enum-set-xor!
    enum-set-complement enum-set-complement!
    ;; Syntax & macro helpers
    define-enum define-enumeration
    %enum-register-type! %enum-get-registered-type
    %enum-lookup-or-error %enum-set-from-names)
  (import (scheme base) (srfi 128))
  (include "../core/enum.scm")
  (begin
    (define-syntax define-enum
      (syntax-rules ()
        ((define-enum type-name (elem ...) constructor)
         (begin
           (define-values ()
             (begin (%enum-register-type! 'type-name '(elem ...)) (values)))
           (define-syntax type-name
             (syntax-rules ()
               ((_ sym) (%enum-lookup-or-error (%enum-get-registered-type 'type-name) 'sym))))
           (define-syntax constructor
             (syntax-rules ()
               ((_ . syms) (%enum-set-from-names (%enum-get-registered-type 'type-name) 'syms))))))))

    (define-syntax define-enumeration
      (syntax-rules ()
        ((define-enumeration type-name (elem ...) constructor)
         (define-enum type-name (elem ...) constructor))))))
