;;; =======================================================================
;;; Proteus Core Library: SRFI 213 (Identifier Properties)
;;; Path: lib/core/id_props.scm
;;; Provides identifier property registry for (srfi 213).
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Identifier Property Registry & Mutator

(define *srfi213-prop-table* (cons '() '()))

(define (%id-prop-set! id key val)
  (if (not (symbol? id))
      (error "define-property: identifier must be a symbol" id))
  (if (not (symbol? key))
      (error "define-property: property key must be a symbol" key))
  (let* ((tbl (car *srfi213-prop-table*))
         (id-entry (assq id tbl)))
    (if id-entry
        (let ((key-entry (assq key (cdr id-entry))))
          (if key-entry
              (set-cdr! key-entry val)
              (set-cdr! id-entry (cons (cons key val) (cdr id-entry)))))
        (set-car! *srfi213-prop-table*
                  (cons (cons id (list (cons key val))) tbl)))
    val))

;; §2 Property Query Procedures

(define (identifier-property id key . default)
  (let* ((id-entry (assq id (car *srfi213-prop-table*)))
         (key-entry (if id-entry (assq key (cdr id-entry)) #f)))
    (if key-entry
        (cdr key-entry)
        (if (pair? default) (car default) #f))))

(define (identifier-property? id key)
  (let ((id-entry (assq id (car *srfi213-prop-table*))))
    (if (and id-entry (assq key (cdr id-entry))) #t #f)))

(define (identifier-properties id)
  (let ((id-entry (assq id (car *srfi213-prop-table*))))
    (if id-entry
        (let loop ((xs (cdr id-entry)) (acc '()))
          (if (null? xs)
              (reverse acc)
              (loop (cdr xs) (cons (cons (caar xs) (cdar xs)) acc))))
        '())))
