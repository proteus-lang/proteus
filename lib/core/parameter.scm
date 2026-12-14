;;; =======================================================================
;;; Proteus Standard Library: Parameters (R7RS Section 4.2.6, SRFI-39)
;;; Conforms to DSN-33 Architecture Specification, Issue #537, #561 & #1120
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §4.2.6 Task-Local Parameter Environment (Issue #1120)
;; Default (#f) preserves zero-overhead single-thread cell access.
;; When green threads run, each thread holds an isolated shallow-cloned
;; alist of (param-key . boxed-value-cell).
;; ---------------------------------------------------------------------
(define *proteus-param-env* (cons #f '()))

(define (%get-param-env)
  (car *proteus-param-env*))

(define (%set-param-env! env)
  (set-car! *proteus-param-env* env))

(define (%clone-param-env env)
  (if (not env)
      '()
      (let loop ((xs env) (acc '()))
        (if (null? xs)
            (reverse acc)
            (let* ((entry (car xs))
                   (k (car entry))
                   (cell (cdr entry)))
              (loop (cdr xs)
                    (cons (cons k (cons (car cell) '())) acc)))))))

(define (%param-lookup-cell key default-cell)
  (let ((env (car *proteus-param-env*)))
    (if (not env)
        default-cell
        (let ((hit (assq key env)))
          (if hit
              (cdr hit)
              (let ((c (cons (car default-cell) '())))
                (set-car! *proteus-param-env* (cons (cons key c) env))
                c))))))

;; ---------------------------------------------------------------------
;; §4.2.6 Dynamic bindings: make-parameter
;; ---------------------------------------------------------------------
(define (make-parameter-1 init)
  (let ((val (cons init '()))
        (key (cons 'param '())))
    (case-lambda
      (() (car (%param-lookup-cell key val)))
      ((arg)
       (let ((c (%param-lookup-cell key val)))
         (set-car! c arg)
         arg)))))

(define (make-parameter-2 init conv)
  (let ((val (cons (conv init) '()))
        (key (cons 'param '())))
    (case-lambda
      (() (car (%param-lookup-cell key val)))
      ((arg)
       (let ((new-val (conv arg))
             (c (%param-lookup-cell key val)))
         (set-car! c new-val)
         new-val)))))
