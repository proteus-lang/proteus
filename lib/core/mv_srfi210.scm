;;; =======================================================================
;;; Proteus Core Library: SRFI 210 (Procedures and Syntax for Multiple Values)
;;; Path: lib/core/mv_srfi210.scm
;;; Provides runtime procedures for SRFI 210. Hygienic syntax macros are
;;; exported by lib/srfi/210.sld.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Internal Multiple-Value Helpers

(define (%mv-apply-values lst)
  (if (null? lst)
      (values)
      (let ((a (car lst)) (r1 (cdr lst)))
        (if (null? r1)
            a
            (let ((b (car r1)) (r2 (cdr r1)))
              (if (null? r2)
                  (values a b)
                  (let ((c (car r2)) (r3 (cdr r2)))
                    (if (null? r3)
                        (values a b c)
                        (let ((d (car r3)) (r4 (cdr r3)))
                          (if (null? r4)
                              (values a b c d)
                              (let ((e (car r4)) (r5 (cdr r4)))
                                (if (null? r5)
                                    (values a b c d e)
                                    (let ((f (car r5)) (r6 (cdr r5)))
                                      (if (null? r6)
                                          (values a b c d e f)
                                          (let ((g (car r6)) (r7 (cdr r6)))
                                            (if (null? r7)
                                                (values a b c d e f g)
                                                (let ((h (car r7)) (r8 (cdr r7)))
                                                  (if (null? r8)
                                                      (values a b c d e f g h)
                                                      (error "%mv-apply-values: too many values (> 8)" (length lst))))))))))))))))))))

(define (%mv-pack-box vals)
  (if (and (pair? vals) (null? (cdr vals)))
      (box (car vals))
      (cons '%mv-box vals)))

;; §2 Value Extraction & Selection Procedures

(define (list-values lst)
  (%mv-apply-values lst))

(define (vector-values vec)
  (%mv-apply-values (vector->list vec)))

(define (box-values b)
  (if (and (pair? b) (eq? (car b) '%mv-box))
      (%mv-apply-values (cdr b))
      (unbox b)))

(define (value k . objs)
  (if (or (< k 0) (>= k (length objs)))
      (error "value: index out of range" k)
      (list-ref objs k)))

(define (identity . objs)
  (%mv-apply-values objs))

;; §3 Composition, Mapping & Binding Procedures

(define (compose-left . procs)
  (if (null? procs)
      identity
      (let loop ((ps procs) (acc (lambda args (%mv-apply-values args))))
        (if (null? ps)
            acc
            (let ((f acc) (g (car ps)))
              (loop (cdr ps)
                    (lambda args
                      (call-with-values (lambda () (apply f args)) g))))))))

(define (compose-right . procs)
  (apply compose-left (reverse procs)))

(define (map-values proc)
  (lambda args
    (%mv-apply-values (map proc args))))

(define (bind/list lis . procs)
  (let loop ((cur lis) (ps procs))
    (if (null? ps)
        (%mv-apply-values cur)
        (call-with-values
          (lambda () (apply (car ps) cur))
          (lambda next (loop next (cdr ps)))))))

(define (bind/box b . procs)
  (call-with-values
    (lambda () (box-values b))
    (lambda vals (apply bind/list (cons vals procs)))))

(define (bind obj . procs)
  (apply bind/list (cons (list obj) procs)))
