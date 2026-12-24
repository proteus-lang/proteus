;;; =======================================================================
;;; Proteus Interpreter Module Interface (.sbi) Generator (Issue #1184)
;;; Pure R7RS Scheme (Zero-Gauche): extracts top-level defined identifiers
;;; from a list of .scm files and emits (%declare-extern-identifiers ...).
;;; =======================================================================

(define (%gis-read-all path)
  (let ((p (guard (ex (else #f)) (open-input-file path))))
    (if (not p)
        (begin
          (display (string-append "gen_interp_sbi: cannot open " path "\n") (current-error-port))
          (exit 1)))
    (let loop ((acc '()))
      (let ((form (read p)))
        (if (eof-object? form)
            (begin
              (close-input-port p)
              (reverse acc))
            (loop (cons form acc)))))))

(define (%gis-seen-has? tbl key)
  (let* ((n (vector-length tbl))
         (h (let loop ((i 0) (acc 5381))
              (if (>= i (string-length key))
                  (modulo acc n)
                  (loop (+ i 1) (modulo (+ (* acc 33) (char->integer (string-ref key i))) 1073741823))))))
    (let bloop ((b (vector-ref tbl h)))
      (cond
        ((null? b) #f)
        ((string=? (car b) key) #t)
        (else (bloop (cdr b)))))))

(define (%gis-seen-add! tbl key)
  (let* ((n (vector-length tbl))
         (h (let loop ((i 0) (acc 5381))
              (if (>= i (string-length key))
                  (modulo acc n)
                  (loop (+ i 1) (modulo (+ (* acc 33) (char->integer (string-ref key i))) 1073741823)))))
         (b (vector-ref tbl h)))
    (let bloop ((xs b))
      (cond
        ((null? xs)
         (vector-set! tbl h (cons key b))
         #t)
        ((string=? (car xs) key) #f)
        (else (bloop (cdr xs)))))))

(define (%gis-add-sym! tbl out-box sym)
  (if (symbol? sym)
      (let ((s (symbol->string sym)))
        (if (and (> (string-length s) 0)
                 (%gis-seen-add! tbl s))
            (vector-set! out-box 0 (cons sym (vector-ref out-box 0)))))))

(define (%gis-collect-form! tbl out-box syntax-box form)
  (if (pair? form)
      (let ((head (car form)))
        (cond
          ((eq? head 'begin)
           (let loop ((fs (cdr form)))
             (if (pair? fs)
                 (begin
                   (%gis-collect-form! tbl out-box syntax-box (car fs))
                   (loop (cdr fs))))))
          ((and (eq? head 'define) (pair? (cdr form)))
           (let ((sig (cadr form)))
             (cond
               ((symbol? sig) (%gis-add-sym! tbl out-box sig))
               ((and (pair? sig) (symbol? (car sig))) (%gis-add-sym! tbl out-box (car sig))))))
          ((and (eq? head 'define-values) (pair? (cdr form)))
           (let vloop ((vs (cadr form)))
             (cond
               ((symbol? vs) (%gis-add-sym! tbl out-box vs))
               ((pair? vs)
                (%gis-add-sym! tbl out-box (car vs))
                (vloop (cdr vs))))))
          ((and (eq? head 'define-record-type) (pair? (cdr form)))
           ;; Emit record constructor/predicate/accessors as externs (do NOT emit type-name as global var)
           (if (and (pair? (cddr form)) (pair? (caddr form)) (symbol? (car (caddr form))))
               (%gis-add-sym! tbl out-box (car (caddr form))))
           (if (and (pair? (cddr form)) (pair? (cdddr form)) (symbol? (cadddr form)))
               (%gis-add-sym! tbl out-box (cadddr form)))
           (if (and (pair? (cddr form)) (pair? (cdddr form)) (pair? (cddddr form)))
               (let floop ((fs (cddddr form)))
                 (if (pair? fs)
                     (let ((fld (car fs)))
                       (if (pair? fld)
                           (begin
                             (if (and (pair? (cdr fld)) (symbol? (cadr fld)))
                                 (%gis-add-sym! tbl out-box (cadr fld)))
                             (if (and (pair? (cdr fld)) (pair? (cddr fld)) (symbol? (caddr fld)))
                                 (%gis-add-sym! tbl out-box (caddr fld)))))
                       (floop (cdr fs)))))))
          ((and (eq? head 'define-syntax) (pair? (cdr form)) (symbol? (cadr form)))
           ;; Emit define-syntax verbatim into SBI (macros cannot be extern globals)
           (vector-set! syntax-box 0 (cons form (vector-ref syntax-box 0))))
          ((eq? head '%declare-extern-identifiers)
           (let eloop ((es (cdr form)))
             (if (pair? es)
                 (begin
                   (%gis-add-sym! tbl out-box (car es))
                   (eloop (cdr es))))))))))

(define (%gis-collect-file! tbl out-box syntax-box path)
  (let ((forms (%gis-read-all path)))
    (let loop ((fs forms))
      (if (pair? fs)
          (begin
            (%gis-collect-form! tbl out-box syntax-box (car fs))
            (loop (cdr fs)))))))

(define (%gis-write-sbi out-path syms syntax-forms)
  (if (file-exists? out-path)
      (delete-file out-path))
  (let ((p (open-output-file out-path)))
    (if (not p)
        (begin
          (display (string-append "gen_interp_sbi: cannot write " out-path "\n") (current-error-port))
          (exit 1)))
    (display ";;; Auto-generated by scripts/gen_interp_sbi.scm (Issue #1184)\n" p)
    (display "(%declare-extern-identifiers\n" p)
    (let loop ((ss syms))
      (if (pair? ss)
          (begin
            (display "  " p)
            (write (car ss) p)
            (newline p)
            (loop (cdr ss)))))
    (display ")\n" p)
    (close-output-port p)))

(define (%gis-main args)
  (let loop ((as args) (out-path #f) (inputs '()))
    (cond
      ((null? as)
       (if (or (not out-path) (null? inputs))
           (begin
             (display "Usage: gen_interp_sbi.scm --output <file.sbi> <src.scm>...\n" (current-error-port))
             (exit 1)))
       (let ((tbl (make-vector 2048 '()))
             (out-box (vector '()))
             (syntax-box (vector '())))
         (let floop ((fs (reverse inputs)))
           (if (pair? fs)
               (begin
                 (%gis-collect-file! tbl out-box syntax-box (car fs))
                 (floop (cdr fs)))))
         (%gis-write-sbi out-path (reverse (vector-ref out-box 0)) (reverse (vector-ref syntax-box 0)))))
      ((and (string=? (car as) "--output") (pair? (cdr as)))
       (loop (cddr as) (cadr as) inputs))
      (else
       (loop (cdr as) out-path (cons (car as) inputs))))))

(%gis-main (cdr (command-line)))
