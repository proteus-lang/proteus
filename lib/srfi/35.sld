;;; =======================================================================
;;; Library: (srfi 35)
;;; Specification: SRFI 35 (Conditions)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 35)
  (export
    ;; Core procedures
    make-condition-type condition-type?
    make-condition condition?
    condition-has-type? condition-ref
    make-compound-condition extract-condition
    ;; Syntax & internal macro helpers
    define-condition-type condition
    %make-condition-alist %make-compound-condition-list
    ;; Standard condition types
    &condition
    &message message-condition? condition-message
    &serious serious-condition?
    &error error?)
  (import (scheme base))
  (include "../core/condition.scm")
  (begin
    (define-syntax define-condition-type
      (syntax-rules ()
        ((define-condition-type name supertype predicate (field accessor) ...)
         (begin
           (define name (make-condition-type 'name supertype '(field ...)))
           (define (predicate obj)
             (and (condition? obj) (condition-has-type? obj name)))
           (define (accessor obj)
             (condition-ref (extract-condition obj name) 'field))
           ...))))

    (define-syntax condition
      (syntax-rules ()
        ((condition (type (field expr) ...))
         (%make-condition-alist type (list (cons 'field expr) ...)))
        ((condition (type (field expr) ...) rest ...)
         (%make-compound-condition-list
          (list (%make-condition-alist type (list (cons 'field expr) ...))
                (condition rest) ...)))))))
