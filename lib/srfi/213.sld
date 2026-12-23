;;; =======================================================================
;;; Library: (srfi 213)
;;; Specification: SRFI 213 (Identifier Properties)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 213)
  (export
    define-property
    %id-prop-set!
    identifier-property
    identifier-property?
    identifier-properties)
  (import (scheme base))
  (include "../core/id_props.scm")
  (begin
    (define-syntax define-property
      (syntax-rules ()
        ((define-property id key expr)
         (define-values ()
           (begin
             (%id-prop-set! 'id 'key expr)
             (values))))))))
