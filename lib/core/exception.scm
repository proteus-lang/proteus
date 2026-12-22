;;; =======================================================================
;;; Proteus Standard Library: Exception Handling Substrate (R7RS Section 6.11)
;;; Conforms to DSN-33 Architecture Specification, Issue #531 & Issue #561
;;; Traceability: docs/r7rs_specification_compliance.md
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: error-object?
;; ---------------------------------------------------------------------
(define (error-object? obj)
  (and (pair? obj)
       (or (eq? (car obj) 'error-object)
           (eq? (car obj) 'read-error)
           (eq? (car obj) 'file-error)
           (eq? (car obj) 'json-error))))

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: error-object-message
;; ---------------------------------------------------------------------
(define (error-object-message obj)
  (if (error-object? obj)
      (cadr obj)
      (raise (list 'error-object "error-object-message: expected error-object" obj))))

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: error-object-irritants
;; ---------------------------------------------------------------------
(define (error-object-irritants obj)
  (if (error-object? obj)
      (cddr obj)
      (raise (list 'error-object "error-object-irritants: expected error-object" obj))))

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: error-object-traceback (Issue #604)
;; ---------------------------------------------------------------------
(define (error-object-traceback obj)
  '())

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: file-error?
;; ---------------------------------------------------------------------
(define (file-error? obj)
  (and (pair? obj) (eq? (car obj) 'file-error)))

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: read-error?
;; ---------------------------------------------------------------------
(define (read-error? obj)
  (and (pair? obj)
       (or (eq? (car obj) 'read-error)
           (eq? (car obj) 'json-error))))

;; ---------------------------------------------------------------------
;; §6.11 Exceptions: with-exception-handler, raise-continuable & raise
;;   Supports dynamic continuable resumption AND non-continuable handler
;;   return secondary-exception semantics (CWE-755).
;; ---------------------------------------------------------------------
(define *r7rs-handler-stack* (cons '() '()))
(define *r7rs-guard-escape-tag* (cons 'guard-escape '()))

(define (%get-exception-handlers)
  (car *r7rs-handler-stack*))

(define (%set-exception-handlers! h)
  (set-car! *r7rs-handler-stack* h))

(define (%r7rs-with-exception-handler handler thunk)
  (let* ((saved (car *r7rs-handler-stack*))
         (wrapped-handler
          (lambda (exn)
            (if (and (pair? exn) (eq? (car exn) *r7rs-guard-escape-tag*))
                (raise exn)
                (begin
                  (set-car! *r7rs-handler-stack* saved)
                  (let ((res (handler exn)))
                    (raise (list 'error-object "exception handler returned from non-continuable raise" res))))))))
    (dynamic-wind
      (lambda ()
        (set-car! *r7rs-handler-stack* (cons handler saved)))
      (lambda ()
        (%with-handler wrapped-handler thunk))
      (lambda ()
        (set-car! *r7rs-handler-stack* saved)))))

;; Wasm32 MVP & native call/cc-free R7RS guard substrate (Issue #1194).
;; matcher: (lambda (exn miss-proc) ...) returning matched value or (miss-proc).
(define (%r7rs-guard-call matcher thunk)
  (let* ((saved (car *r7rs-handler-stack*))
         (esc-tag (cons 'guard-esc '()))
         (miss-tag (cons 'guard-miss '()))
         (handled-box (cons #f '()))
         (h-box (cons #f '()))
         (guard-h
          (lambda (exn)
            (set-car! *r7rs-handler-stack* saved)
            (set-car! handled-box #t)
            (let ((res (matcher exn (lambda () miss-tag))))
              (if (eq? res miss-tag)
                  (begin
                    (set-car! handled-box #f)
                    (let ((rv (raise-continuable exn)))
                      (set-car! *r7rs-handler-stack* (cons (car h-box) saved))
                      rv))
                  (raise (cons *r7rs-guard-escape-tag* (cons esc-tag res))))))))
    (set-car! h-box guard-h)
    (guard (caught
            ((and (pair? caught) (eq? (car caught) *r7rs-guard-escape-tag*))
             (if (and (pair? (cdr caught)) (eq? (cadr caught) esc-tag))
                 (cddr caught)
                 (begin
                   (set-car! *r7rs-handler-stack* saved)
                   (raise caught))))
            (else
             (set-car! *r7rs-handler-stack* saved)
             (if (car handled-box)
                 (raise caught)
                 (let ((res (matcher caught (lambda () miss-tag))))
                   (if (eq? res miss-tag)
                       (raise caught)
                       res)))))
      (set-car! *r7rs-handler-stack* (cons guard-h saved))
      (let ((res (thunk)))
        (set-car! *r7rs-handler-stack* saved)
        res))))

(define (with-exception-handler handler thunk)
  (%r7rs-with-exception-handler handler thunk))

(define (raise-continuable obj)
  (let ((cur (car *r7rs-handler-stack*)))
    (if (pair? cur)
        (let ((h (car cur))
              (rest (cdr cur)))
          (dynamic-wind
            (lambda ()
              (set-car! *r7rs-handler-stack* rest))
            (lambda ()
              (h obj))
            (lambda ()
              (set-car! *r7rs-handler-stack* cur))))
        (raise obj))))

(define (%r7rs-raise obj)
  (let ((cur (car *r7rs-handler-stack*)))
    (if (pair? cur)
        (let ((h (car cur))
              (rest (cdr cur)))
          (let ((res
                 (dynamic-wind
                   (lambda ()
                     (set-car! *r7rs-handler-stack* rest))
                   (lambda ()
                     (h obj))
                   (lambda ()
                     (set-car! *r7rs-handler-stack* cur)))))
            (raise (list 'error-object "exception handler returned from non-continuable raise" res))))
        (raise obj))))

;; Per-request execution fuel isolation cell (#f = unlimited; integer > 0 = remaining steps)
(define *proteus-fuel-limit* (cons #f '()))

(define (fuel-exhausted-error? obj)
  (and (pair? obj) (eq? (car obj) 'fuel-exhausted-error)))

(define (with-fuel-limit n thunk)
  (if (and n (or (not (integer? n)) (< n 0)))
      (error "with-fuel-limit: expected #f or non-negative integer" n))
  (let ((outer (car *proteus-fuel-limit*)))
    (dynamic-wind
      (lambda () (set-car! *proteus-fuel-limit* (if n n #f)))
      thunk
      (lambda () (set-car! *proteus-fuel-limit* outer)))))
