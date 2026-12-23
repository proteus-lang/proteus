;;; =======================================================================
;;; Proteus Standard Library: Keyword Objects (SRFI 88)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Interned Keyword Representation (disjoint from symbol? and string?)

(define *proteus-keyword-table* (cons '() '()))

(define (keyword? obj)
  (and (vector? obj)
       (= (vector-length obj) 2)
       (eq? (vector-ref obj 0) '%proteus-keyword-tag)))

(define (keyword->string kw)
  (if (not (keyword? kw))
      (error "keyword->string: expected a keyword" kw))
  (vector-ref kw 1))

(define (string->keyword str)
  (if (not (string? str))
      (error "string->keyword: expected a string" str))
  (if (not (pair? *proteus-keyword-table*))
      (set! *proteus-keyword-table* (cons '() '())))
  (let loop ((xs (car *proteus-keyword-table*)))
    (if (null? xs)
        (let ((kw (make-vector 2)))
          (vector-set! kw 0 '%proteus-keyword-tag)
          (vector-set! kw 1 str)
          (set-car! *proteus-keyword-table*
                    (cons (cons str kw) (car *proteus-keyword-table*)))
          kw)
        (if (string=? (car (car xs)) str)
            (cdr (car xs))
            (loop (cdr xs))))))
