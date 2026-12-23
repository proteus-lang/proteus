;;; =======================================================================
;;; Library: (srfi 190)
;;; Specification: SRFI 190 (Coroutine Generators)
;;; Description: Coroutine generator syntax (coroutine-generator,
;;;              define-coroutine-generator) and yield built on (srfi 158)
;;;              make-coroutine-generator.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 190)
  (export
    coroutine-generator
    define-coroutine-generator
    yield
    %srfi190-make-coroutine-generator)
  (import (scheme base) (srfi 158))
  (begin
    (define *srfi190-yield-cell* (cons #f '()))

    (define (yield v)
      (let ((y (car *srfi190-yield-cell*)))
        (if y
            (y v)
            (error "yield: called outside coroutine-generator"))))

    (define (%srfi190-make-coroutine-generator thunk)
      (let* ((my-yield-cell (cons #f '()))
             (raw (make-coroutine-generator
                   (lambda (y)
                     (set-car! my-yield-cell y)
                     (set-car! *srfi190-yield-cell* y)
                     (thunk)))))
        (lambda ()
          (let ((saved (car *srfi190-yield-cell*)))
            (set-car! *srfi190-yield-cell* (car my-yield-cell))
            (let ((val (raw)))
              (set-car! *srfi190-yield-cell* saved)
              val)))))

    (define-syntax coroutine-generator
      (syntax-rules ()
        ((coroutine-generator body1 body2 ...)
         (%srfi190-make-coroutine-generator
          (lambda () body1 body2 ...)))))

    (define-syntax define-coroutine-generator
      (syntax-rules ()
        ((define-coroutine-generator ((name . args) . rest) body1 body2 ...)
         (define (name . args)
           (lambda rest
             (coroutine-generator body1 body2 ...))))
        ((define-coroutine-generator (name . args) body1 body2 ...)
         (define (name . args)
           (coroutine-generator body1 body2 ...)))))))
