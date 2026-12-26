;;; =======================================================================
;;; Proteus Shared Backend Driver Infrastructure (SSOT)
;;; Conforms to DSN-33-13 §5.5, DSN-33-50 & Issue #1273 (Backend Phase B1)
;;; Shared across x86-64, AArch64, Portable C, and Wasm32 backends.
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - No internal defines, no lexical set!, binary +/*, no first-class car/cdr
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 1. SSA Block-Parameter Table & Scanner
;; -----------------------------------------------------------------------

(define (backend-make-block-params)
  (cons '() '()))

(define (backend-reset-block-params! tbl)
  (set-car! tbl '()))

(define (backend-record-block-params! tbl lbl params)
  (let ((entry (assq lbl (car tbl))))
    (if entry
        (set-cdr! entry params)
        (set-car! tbl (cons (cons lbl params) (car tbl))))))

(define (backend-get-block-params tbl lbl)
  (let ((entry (assq lbl (car tbl))))
    (if entry (cdr entry) '())))

(define (backend-has-block-params? tbl lbl)
  (if (assq lbl (car tbl)) #t #f))

(define (backend-scan-blocks! tbl insts recurse? record-labels?)
  (backend-reset-block-params! tbl)
  (let loop ((is insts))
    (for-each
     (lambda (inst)
       (if (pair? inst)
           (cond
             ((eq? (car inst) '%block)
              (backend-record-block-params! tbl (cadr inst) (caddr inst))
              (if (and recurse? (pair? (cdddr inst)))
                  (loop (cdddr inst))))
             ((and record-labels? (eq? (car inst) '%label))
              (backend-record-block-params! tbl (cadr inst) '())))))
     is)))

;; -----------------------------------------------------------------------
;; 2. Exception-Safe Per-Function Mode Switching (CWE-703 / CWE-755)
;; -----------------------------------------------------------------------

(define (backend-with-box-state box next thunk)
  (let ((prev (car box)))
    (if (eq? prev next)
        (thunk)
        (begin
          (set-car! box next)
          (let ((res (guard (ex (else
                                 (set-car! box prev)
                                 (raise ex)))
                       (thunk))))
            (set-car! box prev)
            res)))))

(define (backend-with-fn-c-tu box decl thunk)
  (let ((next (lir-decl-c99-mode decl (car box))))
    (backend-with-box-state box next thunk)))

(define (backend-with-fn-gc-mode box decl thunk)
  (let* ((prev (car box))
         (prev-c-tu? (eq? prev 'c-tu))
         (want-c-tu? (lir-decl-c99-mode decl prev-c-tu?))
         (next (cond
                 ((eq? prev-c-tu? want-c-tu?) prev)
                 (want-c-tu? 'c-tu)
                 (else 'none))))
    (backend-with-box-state box next thunk)))

;; -----------------------------------------------------------------------
;; 3. Program Clause Extraction & Function Inspection
;; -----------------------------------------------------------------------

(define (backend-program-clause-val prog key default)
  (let ((clause (assq key (cdr prog))))
    (if (and clause (pair? (cdr clause)))
        (cadr clause)
        default)))

(define (backend-program-extra-clauses prog)
  (let ((body (cdr prog)))
    (let loop ((keys '(weak-fns weak-data aliases top-asm)) (acc '()))
      (if (null? keys)
          (reverse acc)
          (let ((clause (assq (car keys) body)))
            (loop (cdr keys)
                  (if clause (cons clause acc) acc)))))))

(define (backend-program-has-fn? funcs name-str label->str)
  (let loop ((fs funcs))
    (cond
      ((null? fs) #f)
      ((string=? (label->str (cadar fs)) name-str) #t)
      (else (loop (cdr fs))))))

(define (backend-collect-c99-fn-syms funcs tu-c99?)
  (let loop ((fs funcs) (acc '()))
    (cond
      ((null? fs) (reverse acc))
      ((and (pair? (car fs))
            (lir-decl-c99-mode (car fs) tu-c99?)
            (symbol? (cadar fs)))
       (loop (cdr fs) (cons (cadar fs) acc)))
      (else (loop (cdr fs) acc)))))
