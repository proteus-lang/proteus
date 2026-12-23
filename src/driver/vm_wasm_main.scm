;;; =======================================================================
;;; Proteus Standalone Wasm32 Bytecode VM Entrypoint (Playground / :wasm-js)
;;; Conforms to Issue #1194 (PROTEUS_LIB_PROFILE=wasm-minimal)
;;; Zero dependency on cli_common.scm, ubc_cache.scm, or POSIX file CLI.
;;; Protocol:
;;;   stdin  : optional "#!fuel=<N>\n" (clamped [0, 10000000]; 0 = unlimited)
;;;            followed by R7RS Scheme forms
;;;   stdout : user output, then U+001F separator, then result value(s)
;;;            or "Error: <diagnostic>" on failure (return -1)
;;; =======================================================================

(define *vm-wasm-default-fuel* 100000)
(define *vm-wasm-max-fuel* 10000000)

(define (%vm-wasm-read-all-stdin)
  (let ((out (open-output-string)))
    (let loop ()
      (let ((ch (read-char)))
        (if (eof-object? ch)
            (get-output-string out)
            (begin
              (write-char ch out)
              (loop)))))))

(define (%vm-wasm-starts-with? s prefix)
  (let ((sn (string-length s))
        (pn (string-length prefix)))
    (if (< sn pn)
        #f
        (let loop ((i 0))
          (cond
            ((>= i pn) #t)
            ((not (char=? (string-ref s i) (string-ref prefix i))) #f)
            (else (loop (+ i 1))))))))

(define (%vm-wasm-parse-digits s start end)
  (if (>= start end)
      #f
      (let loop ((i start) (acc 0))
        (if (>= i end)
            acc
            (let* ((c (string-ref s i))
                   (d (- (char->integer c) 48)))
              (if (or (< d 0) (> d 9))
                  #f
                  (let ((next (+ (* acc 10) d)))
                    (if (> next *vm-wasm-max-fuel*)
                        *vm-wasm-max-fuel*
                        (loop (+ i 1) next)))))))))

;; Returns (cons fuel-or-#f rest-source-string)
(define (%vm-wasm-parse-header raw)
  (if (not (%vm-wasm-starts-with? raw "#!fuel="))
      (cons *vm-wasm-default-fuel* raw)
      (let* ((len (string-length raw))
             (nl (let find ((i 7))
                   (cond
                     ((>= i len) len)
                     ((char=? (string-ref raw i) #\newline) i)
                     (else (find (+ i 1))))))
             (parsed (%vm-wasm-parse-digits raw 7 nl))
             (clamped (cond
                        ((not parsed) *vm-wasm-default-fuel*)
                        ((< parsed 0) 0)
                        ((> parsed *vm-wasm-max-fuel*) *vm-wasm-max-fuel*)
                        (else parsed)))
             (rest (if (< nl len)
                       (substring raw (+ nl 1) len)
                       "")))
        (cons (if (= clamped 0) #f clamped) rest))))

(define (%vm-wasm-read-all-forms str)
  (let ((p (open-input-string str)))
    (let loop ((acc '()))
      (let ((form (read p)))
        (if (eof-object? form)
            (reverse acc)
            (loop (cons form acc)))))))

(define (%vm-wasm-format-exn ex)
  (cond
    ((string? ex) ex)
    ((error-object? ex)
     (let ((out (open-output-string)))
       (display (error-object-message ex) out)
       (let ((irr (error-object-irritants ex)))
         (if (pair? irr)
             (begin
               (display ":" out)
               (let loop ((xs irr))
                 (if (pair? xs)
                     (begin
                       (display " " out)
                       (write (car xs) out)
                       (loop (cdr xs))))))))
       (get-output-string out)))
    (else
     (let ((out (open-output-string)))
       (write ex out)
       (get-output-string out)))))

(define (%vm-wasm-write-values vals)
  (cond
    ((null? vals) #f)
    ((null? (cdr vals))
     (let ((v (car vals)))
       (if (not (eq? v (if #f #f)))
           (write v))))
    (else
     (let loop ((xs vals) (first? #t))
       (if (pair? xs)
           (begin
             (if (not first?) (newline))
             (write (car xs))
             (loop (cdr xs) #f)))))))

(define (%vm-wasm-make-env)
  (let ((env (%vm-make-global-env)))
    (%r7rs-env-define! env 'filter filter)
    (%r7rs-env-define! env 'fold-left fold-left)
    env))

(define (%vm-wasm-define-library! lib-name decls fuel)
  (if (not (and (pair? lib-name) (list? lib-name)))
      (error "define-library: invalid library name" lib-name))
  (let ((lib-env (%make-r7rs-env '() '() #f #t lib-name)))
    (let loop ((ds decls) (exports '()))
      (if (null? ds)
          (let ((export-alist
                 (let collect ((es (reverse exports)) (out '()))
                   (if (null? es)
                       out
                       (let* ((int-sym (caar es))
                              (ext-sym (cdar es))
                              (macro-tr (%r7rs-env-find-macro lib-env int-sym))
                              (val-cell (%r7rs-env-find-cell lib-env int-sym)))
                         (cond
                           (macro-tr
                            (collect (cdr es)
                                     (cons (cons ext-sym (list '%eval-exported-macro macro-tr))
                                           out)))
                           (val-cell
                            (collect (cdr es)
                                     (cons (cons ext-sym (cdr val-cell)) out)))
                           (else
                            (error "define-library: exported identifier is not defined" int-sym lib-name))))))))
            (%eval-register-library! lib-name (lambda () export-alist))
            (if #f #f))
          (let ((d (car ds)))
            (cond
              ((and (pair? d) (eq? (car d) 'export))
               (loop (cdr ds) (append (reverse (%eval-parse-export-specs (cdr d))) exports)))
              ((and (pair? d) (eq? (car d) 'import))
               (%eval-import-sets! (cdr d) lib-env)
               (loop (cdr ds) exports))
              ((and (pair? d) (eq? (car d) 'begin))
               (%vm-wasm-eval-body (cdr d) lib-env fuel)
               (loop (cdr ds) exports))
              (else
               (error "define-library: unsupported declaration in wasm-minimal" d))))))))

(define (%vm-wasm-eval-body forms env fuel)
  (let loop ((fs (%vm-flatten-top-begins forms)) (last-vals '()))
    (if (null? fs)
        last-vals
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'begin))
             (loop (append (%vm-flatten-top-begins (cdr f)) (cdr fs)) last-vals))
            ((and (pair? f) (eq? (car f) 'define-library) (pair? (cdr f)))
             (%vm-wasm-define-library! (cadr f) (cddr f) fuel)
             (loop (cdr fs) (list (if #f #f))))
            (else
             (let ((cur-vals
                    (call-with-values
                      (lambda () (%vm-eval-form-with-fallback f env fuel))
                      (lambda vs vs))))
               (loop (cdr fs) cur-vals))))))))

(define (%vm-wasm-eval-forms forms glob-env fuel)
  (let ((flat (%vm-flatten-top-begins forms)))
    (%vm-install-eval-hooks! glob-env fuel #f)
    (let ((vals
           (guard (ex (else
                       (%vm-clear-eval-hooks!)
                       (raise ex)))
             (%vm-wasm-eval-body flat glob-env fuel))))
      (%vm-clear-eval-hooks!)
      vals)))

(define (vm-wasm-main)
  (proteus-set-frozen-modules! #t)
  (let* ((raw (%vm-wasm-read-all-stdin))
         (hdr (%vm-wasm-parse-header raw))
         (fuel (car hdr))
         (src (cdr hdr))
         (sep (integer->char 31)))
    (guard (ex (else
                (flush-output-port)
                (write-char sep)
                (display "Error: ")
                (display (%vm-wasm-format-exn ex))
                (flush-output-port)
                -1))
      (let ((forms (%vm-wasm-read-all-forms src)))
        (if (null? forms)
            (begin
              (write-char sep)
              (flush-output-port)
              0)
            (let* ((glob-env (%vm-wasm-make-env))
                   (vals (%vm-wasm-eval-forms forms glob-env fuel)))
              (flush-output-port)
              (write-char sep)
              (%vm-wasm-write-values vals)
              (flush-output-port)
              0))))))

(vm-wasm-main)
