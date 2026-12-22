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

(define (%vm-wasm-fold-left proc init . lists)
  (if (null? (cdr lists))
      (let loop ((acc init) (xs (car lists)))
        (if (null? xs)
            acc
            (loop (proc acc (car xs)) (cdr xs))))
      (let loop ((acc init) (lss lists))
        (let any-null ((ls lss))
          (cond
            ((null? ls)
             (loop (apply proc (cons acc (map (lambda (l) (car l)) lss)))
                   (map (lambda (l) (cdr l)) lss)))
            ((null? (car ls)) acc)
            (else (any-null (cdr ls))))))))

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
    (%r7rs-env-define! env 'fold-left %vm-wasm-fold-left)
    env))

(define (%vm-wasm-clear-hooks!)
  (%eval-set-library-cache-hooks! #f)
  (%eval-set-library-finalize-hook! #f)
  (%eval-set-library-body-eval-hook! #f)
  (%eval-set-foreign-export-arg-hook! #f)
  (%eval-set-foreign-apply-hook! #f))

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
                      (lambda ()
                        (if (%vm-uses-dynamic-macro? f env)
                            (eval f env)
                            (let ((compiled (guard (ex (else (list '%vm-compile-fallback ex)))
                                              (list '%vm-compiled (vm-compile-form f env)))))
                              (if (eq? (car compiled) '%vm-compiled)
                                  (vm-run (cadr compiled) env fuel)
                                  (eval f env)))))
                      (lambda vs vs))))
               (loop (cdr fs) cur-vals))))))))

(define (%vm-wasm-eval-forms forms glob-env fuel)
  (let ((flat (%vm-flatten-top-begins forms)))
    (%eval-set-foreign-apply-hook!
     (lambda (proc args)
       (if (vm-closure? proc)
           (vm-apply-closure proc args glob-env (cons fuel '()))
           (error "proteus-vm: not a procedure" proc))))
    (%eval-set-foreign-export-arg-hook!
     (lambda (proc val)
       (%vm-export-arg-for-proc proc val glob-env (cons fuel '()))))
    (%eval-set-library-finalize-hook! vm-bind-env-closures!)
    (%eval-set-library-cache-hooks! #f)
    (%eval-set-library-body-eval-hook!
     (lambda (lib-forms lib-env)
       (let loop ((fs (%vm-flatten-top-begins lib-forms)) (last-v (if #f #f)))
         (if (null? fs)
             last-v
             (let ((f (car fs)))
               (if (%vm-uses-dynamic-macro? f lib-env)
                   (loop (cdr fs) (%eval-core f '() lib-env))
                   (let ((c (guard (cex (else (list '%vm-lib-fallback cex)))
                              (list '%vm-lib-compiled (vm-compile-form f lib-env)))))
                     (let ((v (if (eq? (car c) '%vm-lib-compiled)
                                  (vm-run (cadr c) lib-env fuel)
                                  (%eval-core f '() lib-env))))
                       (loop (cdr fs) v)))))))))
    (let ((vals
           (guard (ex (else
                       (%vm-wasm-clear-hooks!)
                       (raise ex)))
             (%vm-wasm-eval-body flat glob-env fuel))))
      (%vm-wasm-clear-hooks!)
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
