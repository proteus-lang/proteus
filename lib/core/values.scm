;;; =======================================================================
;;; Proteus Standard Library: Multiple Values (R7RS Section 6.10, SRFI-11)
;;; Conforms to DSN-33 Architecture Specification, Issue #538, #561 & #1232
;;; Traceability: docs/r7rs_specification_compliance.md
;;; =======================================================================

;; Standard multiple values interface.
;; In Proteus, (values ...) and (call-with-values ...) are compiled
;; into zero-heap-allocation native register & sliding buffer ABI.
;; This library provides runtime support and compatibility definitions.

;; ---------------------------------------------------------------------
;; §6.10 Control features: values-list (0..12 values; Fail-Closed >12)
;; ---------------------------------------------------------------------
(define (values-list lst)
  (let ((n (length lst)))
    (cond
      ((= n 0) (values))
      ((= n 1) (car lst))
      ((= n 2) (values (car lst) (cadr lst)))
      ((= n 3) (values (car lst) (cadr lst) (caddr lst)))
      ((= n 4) (values (car lst) (cadr lst) (caddr lst) (cadddr lst)))
      ((= n 5)
       (let ((r4 (cddddr lst)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4))))
      ((= n 6)
       (let ((r4 (cddddr lst)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4))))
      ((= n 7)
       (let ((r4 (cddddr lst)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4))))
      ((= n 8)
       (let ((r4 (cddddr lst)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4) (cadddr r4))))
      ((= n 9)
       (let* ((r4 (cddddr lst))
              (r8 (cddddr r4)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4) (cadddr r4)
                 (car r8))))
      ((= n 10)
       (let* ((r4 (cddddr lst))
              (r8 (cddddr r4)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4) (cadddr r4)
                 (car r8) (cadr r8))))
      ((= n 11)
       (let* ((r4 (cddddr lst))
              (r8 (cddddr r4)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4) (cadddr r4)
                 (car r8) (cadr r8) (caddr r8))))
      ((= n 12)
       (let* ((r4 (cddddr lst))
              (r8 (cddddr r4)))
         (values (car lst) (cadr lst) (caddr lst) (cadddr lst)
                 (car r4) (cadr r4) (caddr r4) (cadddr r4)
                 (car r8) (cadr r8) (caddr r8) (cadddr r8))))
      (else
       (error "values-list: maximum supported values count exceeded" n)))))
