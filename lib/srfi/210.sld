;;; =======================================================================
;;; Library: (srfi 210)
;;; Specification: SRFI 210 (Procedures and Syntax for Multiple Values)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 210)
  (export
    ;; Syntax
    apply/mv call/mv list/mv vector/mv box/mv value/mv
    coarity set!-values with-values case-receive bind/mv
    %apply/mv-collect %call/mv-collect %set!-values-assign
    ;; Procedures
    list-values vector-values box-values value identity
    compose-left compose-right map-values bind/list bind/box bind)
  (import (scheme base) (scheme case-lambda) (srfi 111))
  (include "../core/mv_srfi210.scm")
  (begin
    (define-syntax %apply/mv-collect
      (syntax-rules ()
        ((%apply/mv-collect proc (acc ...) producer)
         (call-with-values (lambda () producer)
           (lambda vals (apply proc (append (list acc ...) vals)))))
        ((%apply/mv-collect proc (acc ...) next rest ...)
         (%apply/mv-collect proc (acc ... next) rest ...))))

    (define-syntax apply/mv
      (syntax-rules ()
        ((apply/mv proc producer)
         (call-with-values (lambda () producer)
           (lambda vals (apply proc vals))))
        ((apply/mv proc arg1 rest ...)
         (%apply/mv-collect proc (arg1) rest ...))))

    (define-syntax %call/mv-collect
      (syntax-rules ()
        ((%call/mv-collect consumer acc)
         (apply consumer acc))
        ((%call/mv-collect consumer acc p rest ...)
         (call-with-values (lambda () p)
           (lambda vals
             (%call/mv-collect consumer (append acc vals) rest ...))))))

    (define-syntax call/mv
      (syntax-rules ()
        ((call/mv consumer)
         (consumer))
        ((call/mv consumer p rest ...)
         (call-with-values (lambda () p)
           (lambda vals
             (%call/mv-collect consumer vals rest ...))))))

    (define-syntax list/mv
      (syntax-rules ()
        ((list/mv arg ...)
         (apply/mv (lambda xs xs) arg ...))))

    (define-syntax vector/mv
      (syntax-rules ()
        ((vector/mv arg ...)
         (apply/mv (lambda xs (list->vector xs)) arg ...))))

    (define-syntax box/mv
      (syntax-rules ()
        ((box/mv arg ...)
         (apply/mv (lambda xs
                     (if (and (pair? xs) (null? (cdr xs)))
                         (cons '%box (cons (car xs) '()))
                         (cons '%mv-box xs)))
                   arg ...))))

    (define-syntax value/mv
      (syntax-rules ()
        ((value/mv k arg ...)
         (apply/mv (lambda xs (list-ref xs k)) arg ...))))

    (define-syntax coarity
      (syntax-rules ()
        ((coarity producer)
         (call-with-values (lambda () producer)
           (lambda vals (length vals))))))

    (define-syntax %set!-values-assign
      (syntax-rules ()
        ((%set!-values-assign lst ()) (if #f #f))
        ((%set!-values-assign lst (v1))
         (set! v1 (car lst)))
        ((%set!-values-assign lst (v1 . vrest))
         (begin
           (set! v1 (car lst))
           (%set!-values-assign (cdr lst) vrest)))
        ((%set!-values-assign lst rest-var)
         (set! rest-var lst))))

    (define-syntax set!-values
      (syntax-rules ()
        ((set!-values formals producer)
         (call-with-values (lambda () producer)
           (lambda vals (%set!-values-assign vals formals))))))

    (define-syntax with-values
      (syntax-rules ()
        ((with-values producer consumer)
         (call-with-values (lambda () producer) consumer))))

    (define-syntax case-receive
      (syntax-rules ()
        ((case-receive producer clause ...)
         (call-with-values (lambda () producer)
           (case-lambda clause ...)))))

    (define-syntax bind/mv
      (syntax-rules ()
        ((bind/mv producer proc ...)
         (call-with-values (lambda () producer)
           (lambda vals (apply bind/list (cons vals (list proc ...))))))))))
