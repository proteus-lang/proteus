;;; =======================================================================
;;; Proteus SSOT .sld Built-in Library Registry Generator Core
;;; (scripts/gen_lib_registry_core.scm)
;;; Conforms to DSN-38 & Issue #1147
;;; Zero-Gauche pure R7RS/Proteus Scheme.
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file))
  (else))

(define *gen-lib-max-exports* 4096)
(define *gen-lib-max-depth* 64)
(define *gen-lib-max-files* 128)
(define *gen-lib-max-file-chars* 5242880) ; 5 MiB CWE-400 limit

;;; -----------------------------------------------------------------------
;;; 1. Path Safety Helpers (CWE-22)
;;; -----------------------------------------------------------------------

(define (gen-lib-bv-has-nul-or-bs? bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((b (bytevector-u8-ref bv i)))
            (if (or (= b 0) (= b 92))
                #t
                (loop (+ i 1))))))))

(define (gen-lib-string-has-nul-or-bs? s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((code (char->integer (string-ref s i))))
            (if (or (= code 0) (= code 92))
                #t
                (loop (+ i 1))))))))

(define (gen-lib-safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (not (gen-lib-string-has-nul-or-bs? path))
       (let ((n (string-length path)))
         (let seg-loop ((i 0))
           (if (>= i n)
               #t
               (let ((slash
                      (let find-slash ((j i))
                        (cond
                          ((>= j n) j)
                          ((char=? (string-ref path j) #\/) j)
                          (else (find-slash (+ j 1)))))))
                 (let ((seg (substring path i slash)))
                   (if (string=? seg "..")
                       #f
                       (seg-loop (+ slash 1))))))))))

(define (gen-lib-safe-rel-include? raw-inc)
  (and (gen-lib-safe-path? raw-inc)
       (not (char=? (string-ref raw-inc 0) #\/))))

(define (gen-lib-safe-output-path? path)
  (and (gen-lib-safe-path? path)
       (> (string-length path) 6)
       (string=? (substring path 0 6) "build/")))

(define (gen-lib-dir-of-path path)
  (let loop ((i (- (string-length path) 1)))
    (cond
      ((< i 0) "")
      ((char=? (string-ref path i) #\/) (substring path 0 i))
      (else (loop (- i 1))))))

(define (gen-lib-join-path dir rel)
  (if (= (string-length dir) 0)
      rel
      (string-append dir "/" rel)))

;;; -----------------------------------------------------------------------
;;; 2. Bounded File I/O Helpers (CWE-400)
;;; -----------------------------------------------------------------------

(define (gen-lib-read-file-bounded path max-chars)
  (if (not (file-exists? path))
      (error "gen_lib_registry: file not found" path))
  (let ((p (open-input-file path)))
    (let loop ((chunks '()) (buf '()) (buf-len 0) (total 0))
      (let ((ch (read-char p)))
        (cond
          ((eof-object? ch)
           (close-input-port p)
           (let ((tail (list->string (reverse buf))))
             (apply string-append (reverse (cons tail chunks)))))
          ((>= total max-chars)
           (close-input-port p)
           (error "gen_lib_registry: file exceeds size limit (CWE-400)" path))
          (else
           (let ((next-buf (cons ch buf))
                 (next-len (+ buf-len 1)))
             (if (>= next-len 4096)
                 (loop (cons (list->string (reverse next-buf)) chunks) '() 0 (+ total 1))
                 (loop chunks next-buf next-len (+ total 1))))))))))

(define (gen-lib-read-all-forms path)
  (if (not (file-exists? path))
      (error "gen_lib_registry: file not found" path))
  (let ((p (open-input-file path)))
    (let loop ((acc '()))
      (let ((form (read p)))
        (if (eof-object? form)
            (begin
              (close-input-port p)
              (reverse acc))
            (loop (cons form acc)))))))

(define (gen-lib-write-if-changed! output-path content)
  (let ((existing (if (file-exists? output-path)
                      (gen-lib-read-file-bounded output-path *gen-lib-max-file-chars*)
                      #f)))
    (if (and existing (string=? existing content))
        #f
        (begin
          (if (file-exists? output-path)
              (delete-file output-path))
          (let ((out (open-output-file output-path)))
            (display content out)
            (close-output-port out))
          #t))))

;;; -----------------------------------------------------------------------
;;; 3. .sld Parser & Export Specifier Normalizer
;;; -----------------------------------------------------------------------

(define (gen-lib-parse-export-specs specs)
  (let loop ((xs specs) (acc '()) (seen '()) (count 0))
    (cond
      ((null? xs)
       (reverse acc))
      ((>= count *gen-lib-max-exports*)
       (error "gen_lib_registry: export count exceeds CWE-400 limit" *gen-lib-max-exports*))
      (else
       (let ((s (car xs)))
         (cond
           ((symbol? s)
            (if (memq s seen)
                (loop (cdr xs) acc seen count)
                (loop (cdr xs) (cons (cons s s) acc) (cons s seen) (+ count 1))))
           ((and (pair? s)
                 (eq? (car s) 'rename)
                 (pair? (cdr s))
                 (pair? (cddr s))
                 (null? (cdddr s))
                 (symbol? (cadr s))
                 (symbol? (caddr s)))
            (let ((int-sym (cadr s))
                  (ext-sym (caddr s)))
              (if (memq ext-sym seen)
                  (loop (cdr xs) acc seen count)
                  (loop (cdr xs)
                        (cons (cons int-sym ext-sym) acc)
                        (cons ext-sym seen)
                        (+ count 1)))))
           (else
            (error "gen_lib_registry: invalid export specifier" s))))))))

(define (gen-lib-merge-exports existing new-specs)
  (let loop ((xs new-specs)
             (acc (reverse existing))
             (seen (let sloop ((es existing) (sa '()))
                     (if (null? es)
                         sa
                         (sloop (cdr es) (cons (cdar es) sa)))))
             (count (length existing)))
    (cond
      ((null? xs)
       (reverse acc))
      ((>= count *gen-lib-max-exports*)
       (error "gen_lib_registry: export count exceeds CWE-400 limit" *gen-lib-max-exports*))
      (else
       (let ((pair (car xs)))
         (if (memq (cdr pair) seen)
             (loop (cdr xs) acc seen count)
             (loop (cdr xs) (cons pair acc) (cons (cdr pair) seen) (+ count 1))))))))

(define (gen-lib-collect-cond-expand-decls clauses)
  (let loop ((cs clauses))
    (if (null? cs)
        '()
        (let ((c (car cs)))
          (cond
            ((and (pair? c) (eq? (car c) 'else))
             (cdr c))
            ((and (pair? c) (eq? (car c) 'proteus))
             (cdr c))
            (else
             (loop (cdr cs))))))))

(define (gen-lib-parse-decls decls depth)
  (if (> depth *gen-lib-max-depth*)
      (error "gen_lib_registry: declaration nesting exceeds CWE-400 limit" depth))
  (let loop ((ds decls) (exports '()) (includes '()))
    (if (null? ds)
        (cons exports (reverse includes))
        (let ((d (car ds)))
          (cond
            ((and (pair? d) (eq? (car d) 'export))
             (let ((parsed (gen-lib-parse-export-specs (cdr d))))
               (loop (cdr ds) (gen-lib-merge-exports exports parsed) includes)))
            ((and (pair? d) (or (eq? (car d) 'include) (eq? (car d) 'include-ci)))
             (let inc-loop ((ps (cdr d)) (inc-acc includes))
               (if (null? ps)
                   (loop (cdr ds) exports inc-acc)
                   (let ((raw (car ps)))
                     (if (not (gen-lib-safe-rel-include? raw))
                         (error "gen_lib_registry: unsafe include path (CWE-22)" raw))
                     (inc-loop (cdr ps) (cons raw inc-acc))))))
            ((and (pair? d) (eq? (car d) 'cond-expand))
             (let* ((matched (gen-lib-collect-cond-expand-decls (cdr d)))
                    (sub (gen-lib-parse-decls matched (+ depth 1))))
               (loop (cdr ds)
                     (gen-lib-merge-exports exports (car sub))
                     (append (reverse (cdr sub)) includes))))
            (else
             (loop (cdr ds) exports includes)))))))

(define (gen-lib-parse-sld-forms forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (if (and (pair? f)
                   (eq? (car f) 'define-library)
                   (pair? (cdr f))
                   (pair? (cadr f)))
              (let* ((lib-name (cadr f))
                     (decls (cddr f))
                     (parsed (gen-lib-parse-decls decls 0))
                     (exports (car parsed))
                     (includes (cdr parsed)))
                (loop (cdr fs) (cons (list lib-name exports includes) acc)))
              (loop (cdr fs) acc))))))

;;; -----------------------------------------------------------------------
;;; 4. Zero-Arg Procedure Arity Collector
;;; -----------------------------------------------------------------------

(define (gen-lib-collect-zero-arg-from-forms forms acc)
  (let loop ((fs forms) (cur acc))
    (if (null? fs)
        cur
        (let ((f (car fs)))
          (cond
            ((and (pair? f)
                  (eq? (car f) 'define)
                  (pair? (cdr f))
                  (pair? (cadr f))
                  (symbol? (caadr f))
                  (null? (cdadr f)))
             (let ((sym (caadr f)))
               (loop (cdr fs) (if (memq sym cur) cur (cons sym cur)))))
            ((and (pair? f) (eq? (car f) 'begin))
             (loop (cdr fs) (gen-lib-collect-zero-arg-from-forms (cdr f) cur)))
            (else
             (loop (cdr fs) cur)))))))

(define (gen-lib-collect-zero-arg-defs sld-path includes acc)
  (let ((base-dir (gen-lib-dir-of-path sld-path)))
    (let loop ((incs includes) (cur acc))
      (if (null? incs)
          cur
          (let ((raw (car incs)))
            (if (not (gen-lib-safe-rel-include? raw))
                (error "gen_lib_registry: unsafe include path (CWE-22)" raw))
            (let ((inc-path (gen-lib-join-path base-dir raw)))
              (if (not (gen-lib-safe-path? inc-path))
                  (error "gen_lib_registry: unsafe resolved include path (CWE-22)" inc-path))
              (if (file-exists? inc-path)
                  (loop (cdr incs)
                        (gen-lib-collect-zero-arg-from-forms
                         (gen-lib-read-all-forms inc-path)
                         cur))
                  (loop (cdr incs) cur))))))))

(define (gen-lib-parse-sld-files sld-paths)
  (if (> (length sld-paths) *gen-lib-max-files*)
      (error "gen_lib_registry: too many input .sld files (CWE-400)" (length sld-paths)))
  (let loop ((ps sld-paths) (libs '()) (zargs '()))
    (if (null? ps)
        (cons (reverse libs) zargs)
        (let ((sld-path (car ps)))
          (if (not (gen-lib-safe-path? sld-path))
              (error "gen_lib_registry: unsafe .sld path (CWE-22)" sld-path))
          (let* ((forms (gen-lib-read-all-forms sld-path))
                 (parsed (gen-lib-parse-sld-forms forms)))
            (if (null? parsed)
                (error "gen_lib_registry: no (define-library ...) found in file" sld-path))
            (let zloop ((ls parsed) (cur-z zargs))
              (if (null? ls)
                  (loop (cdr ps) (append (reverse parsed) libs) cur-z)
                  (let ((entry (car ls)))
                    (zloop (cdr ls)
                           (gen-lib-collect-zero-arg-defs sld-path (caddr entry) cur-z))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Deterministic Registry & Keep-List Code Emitters
;;; -----------------------------------------------------------------------

(define (gen-lib-write-to-string obj)
  (let ((p (open-output-string)))
    (write obj p)
    (get-output-string p)))

(define (gen-lib-name->builder-name lib-name)
  (let loop ((xs lib-name) (acc "%build-gen"))
    (if (null? xs)
        (string-append acc "-bindings")
        (let* ((e (car xs))
               (part (cond
                       ((symbol? e) (symbol->string e))
                       ((number? e) (number->string e))
                       (else (error "gen_lib_registry: invalid library name element" e)))))
          (loop (cdr xs) (string-append acc "-" part))))))

(define (gen-lib-emit-registry-string parsed-libs zero-arg-syms)
  (let ((p (open-output-string)))
    (display ";;; =======================================================================\n" p)
    (display ";;; Auto-generated by scripts/gen_lib_registry.scm -- DO NOT EDIT\n" p)
    (display ";;; Source of Truth: .sld (define-library ...) declarations (Issue #1147)\n" p)
    (display ";;; =======================================================================\n\n" p)
    (let loop ((ls parsed-libs))
      (if (null? ls)
          (get-output-string p)
          (let* ((entry (car ls))
                 (lib-name (car entry))
                 (exports (cadr entry))
                 (builder (gen-lib-name->builder-name lib-name)))
            (display "(define (" p)
            (display builder p)
            (display ")\n" p)
            (if (null? exports)
                (display "  '())\n\n" p)
                (begin
                  (display "  (list\n" p)
                  (let eloop ((es exports))
                    (if (pair? es)
                        (let* ((int-sym (caar es))
                               (ext-sym (cdar es))
                               (int-str (gen-lib-write-to-string int-sym))
                               (ext-str (gen-lib-write-to-string ext-sym)))
                          (display "    (cons '" p)
                          (display ext-str p)
                          (display " " p)
                          (if (memq int-sym zero-arg-syms)
                              (begin
                                (display "(lambda () (" p)
                                (display int-str p)
                                (display "))" p))
                              (display int-str p))
                          (display ")" p)
                          (if (pair? (cdr es))
                              (display "\n" p))
                          (eloop (cdr es)))))
                  (display "))\n\n" p)))
            (display "(%eval-register-library! '" p)
            (write lib-name p)
            (display " " p)
            (display builder p)
            (display ")\n\n" p)
            (loop (cdr ls)))))))

(define (gen-lib-collect-keep-syms parsed-libs)
  (let loop ((ls parsed-libs) (acc '()) (seen '()))
    (if (null? ls)
        (reverse acc)
        (let eloop ((es (cadar ls)) (cur acc) (cur-seen seen))
          (if (null? es)
              (loop (cdr ls) cur cur-seen)
              (let ((int-sym (caar es)))
                (if (memq int-sym cur-seen)
                    (eloop (cdr es) cur cur-seen)
                    (eloop (cdr es) (cons int-sym cur) (cons int-sym cur-seen)))))))))

(define (gen-lib-emit-keep-list-string parsed-libs)
  (let ((syms (gen-lib-collect-keep-syms parsed-libs))
        (p (open-output-string)))
    (display ";;; Auto-generated keep-list by scripts/gen_lib_registry.scm -- DO NOT EDIT\n" p)
    (let loop ((xs syms))
      (if (null? xs)
          (get-output-string p)
          (begin
            (write (car xs) p)
            (display "\n" p)
            (loop (cdr xs)))))))

(define (gen-lib-safe-ident? s)
  (and (string? s)
       (> (string-length s) 0)
       (<= (string-length s) 128)
       (let loop ((i 0) (len (string-length s)))
         (if (>= i len)
             #t
             (let* ((c (string-ref s i))
                    (code (char->integer c)))
               (if (or (<= code 32)
                       (>= code 127)
                       (memv c '(#\( #\) #\[ #\] #\{ #\} #\" #\' #\` #\, #\; #\\ #\|)))
                   #f
                   (loop (+ i 1) len)))))))

(define (gen-lib-emit-keep-fn-string fn-name flag-name parsed-libs empty?)
  (if (not (gen-lib-safe-ident? fn-name))
      (error "gen_lib_registry: unsafe fn-name identifier" fn-name))
  (if (not (gen-lib-safe-ident? flag-name))
      (error "gen_lib_registry: unsafe flag-name identifier" flag-name))
  (let ((p (open-output-string)))
    (display ";;; Auto-generated static keep function by scripts/gen_lib_registry.scm -- DO NOT EDIT\n" p)
    (display "(define " p)
    (display flag-name p)
    (display (if empty? " #f)\n" " #t)\n") p)
    (display "(define (" p)
    (display fn-name p)
    (display ")\n" p)
    (if empty?
        (display "  '())\n" p)
        (let ((syms (gen-lib-collect-keep-syms parsed-libs)))
          (display "  (list\n" p)
          (let loop ((xs syms))
            (if (null? xs)
                (display "))\n" p)
                (begin
                  (display "    " p)
                  (write (car xs) p)
                  (if (pair? (cdr xs))
                      (display "\n" p))
                  (loop (cdr xs)))))))
    (get-output-string p)))

;;; -----------------------------------------------------------------------
;;; 6. jit.scm keep-list Extractor & SSOT Verifier
;;; -----------------------------------------------------------------------

(define (gen-lib-find-never-prune-list expr)
  (cond
    ((not (pair? expr)) #f)
    ((and (eq? (car expr) 'if)
          (pair? (cdr expr))
          (pair? (cadr expr))
          (equal? (cadr expr) '(eq? *cng-pc-counter* 'never-prune-stdlib))
          (pair? (cddr expr))
          (pair? (caddr expr))
          (eq? (car (caddr expr)) 'list))
     (cdr (caddr expr)))
    (else
     (let loop ((xs expr))
       (if (not (pair? xs))
           #f
           (let ((found (gen-lib-find-never-prune-list (car xs))))
             (if found
                 found
                 (loop (cdr xs)))))))))

(define (gen-lib-extract-jit-keep-list jit-forms)
  (let loop ((fs jit-forms))
    (if (null? fs)
        #f
        (let ((f (car fs)))
          (if (and (pair? f)
                   (eq? (car f) 'define)
                   (pair? (cdr f))
                   (pair? (cadr f))
                   (eq? (caadr f) 'run-cng-execute-opts))
              (let ((items (gen-lib-find-never-prune-list (cddr f))))
                (if (not items)
                    #f
                    (let sloop ((xs items) (acc '()))
                      (if (null? xs)
                          (reverse acc)
                          (sloop (cdr xs)
                                 (if (symbol? (car xs))
                                     (cons (car xs) acc)
                                     acc))))))
              (loop (cdr fs)))))))

(define (gen-lib-verify-keep-list keep-syms parsed-libs)
  (let loop ((ls parsed-libs) (missing '()))
    (if (null? ls)
        (reverse missing)
        (let* ((entry (car ls))
               (lib-name (car entry))
               (exports (cadr entry)))
          (let eloop ((es exports) (cur missing))
            (if (null? es)
                (loop (cdr ls) cur)
                (let ((int-sym (caar es)))
                  (if (memq int-sym keep-syms)
                      (eloop (cdr es) cur)
                      (eloop (cdr es) (cons (cons lib-name int-sym) cur))))))))))
