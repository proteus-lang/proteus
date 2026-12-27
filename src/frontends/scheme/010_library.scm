;;; =======================================================================
;;; Proteus Compiler Pass 0a: R7RS define-library & import Desugaring Pass
;;; Conforms to DSN-33 Architecture Specification & Issue #548 (R7RS 5.6)
;;;
;;; Transforms R7RS-small modular library definitions and import sets
;;; into a flat, deterministic sequence of top-level definitions and expressions.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Library Identification & Built-in Predicates
;;; -----------------------------------------------------------------------

(define (define-library-form? form)
  (and (pair? form) (eq? (car form) 'define-library)))

(define (import-form? form)
  (and (pair? form) (eq? (car form) 'import)))

;;; Built-in R7RS standard libraries that are inherently supported by Proteus runtime
(define (builtin-library-name? name)
  (and (pair? name)
       (or (and (eq? (car name) 'scheme)
                (memq (cadr name) '(base write read time file process-context cxr inexact complex char lazy case-lambda eval repl r5rs load)))
           (and (eq? (car name) 'proteus)
                (memq (cadr name) '(base core native proof)))
           (and (eq? (car name) 'srfi)
                (pair? (cdr name))
                (null? (cddr name))
                (memq (cadr name) '(88 89))))))

;;; Libraries whose core implementations are already baked into proteus_stdlib*.o
(define (aot-stdlib-baked-library-name? name)
  (or (helpers-extra-baked-library? name)
      (and (helpers-frozen-modules?)
           (pair? name)
           (pair? (cdr name))
           (null? (cddr name))
           (or (and (eq? (car name) 'scheme)
                    (memq (cadr name) '(hash-table list comparator format sort bitwise box ephemeron)))
               (and (eq? (car name) 'srfi)
                    (memq (cadr name) '(1 28 48 64 69 88 89 95 111 124 125 128 132 151)))))))

;;; Convert library name list e.g. (math matrix) to prefix string "math_matrix__"
(define (library-name->prefix-str lib-name)
  (let loop ((rest lib-name) (acc "__lib_"))
    (if (null? rest)
        (string-append acc "_")
        (let* ((elem (car rest))
               (part (cond
                       ((symbol? elem) (symbol->string elem))
                       ((number? elem) (number->string elem))
                       (else "sub"))))
          (loop (cdr rest) (string-append acc part "_"))))))

;;; -----------------------------------------------------------------------
;;; 2. Library Record Representation
;;; -----------------------------------------------------------------------

;;; Record: (list 'library-rec name exports imports body-forms)
(define (make-library-rec name exports imports body-forms)
  (list 'library-rec name exports imports body-forms))

(define (lib-rec? r)
  (and (pair? r) (eq? (car r) 'library-rec)))

(define (lib-rec-name r) (cadr r))
(define (lib-rec-exports r) (caddr r))
(define (lib-rec-imports r) (cadddr r))
(define (lib-rec-body r) (car (cddddr r)))

;;; Parse (export <export-spec> ...)
;;; Each export-spec is <identifier> or (rename <orig> <new>)
;;; Returns list of (cons <internal-name> <exported-public-name>)
(define (parse-export-specs specs)
  (let loop ((rest specs) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let ((spec (car rest)))
          (cond
            ((symbol? spec)
             (loop (cdr rest) (cons (cons spec spec) acc)))
            ((and (pair? spec)
                  (eq? (car spec) 'rename)
                  (pair? (cdr spec))
                  (pair? (cddr spec)))
             (loop (cdr rest) (cons (cons (cadr spec) (caddr spec)) acc)))
            (else
             (loop (cdr rest) acc)))))))

;;; Parse a complete define-library form into a library-rec
(define (parse-define-library-form form)
  (let* ((name (cadr form))
         (decls (cddr form)))
    (let loop ((rest decls)
               (exports '())
               (imports '())
               (body-forms '()))
      (if (null? rest)
          (make-library-rec name (reverse exports) (reverse imports) (reverse body-forms))
          (let ((d (car rest)))
            (cond
              ;; (export spec ...)
              ((and (pair? d) (eq? (car d) 'export))
               (loop (cdr rest)
                     (append (reverse (parse-export-specs (cdr d))) exports)
                     imports
                     body-forms))

              ;; (import iset ...)
              ((and (pair? d) (eq? (car d) 'import))
               (loop (cdr rest)
                     exports
                     (append (reverse (cdr d)) imports)
                     body-forms))

              ;; (begin expr ...)
              ((and (pair? d) (eq? (car d) 'begin))
               (loop (cdr rest)
                     exports
                     imports
                     (append (reverse (expand-cond-expands-in-forms (cdr d))) body-forms)))

              ;; (include "path" ...) or (include-ci "path" ...)
              ((and (pair? d) (or (eq? (car d) 'include) (eq? (car d) 'include-ci)))
               (let* ((case-fold? (eq? (car d) 'include-ci))
                      (included-forms (slurp-included-files-mode (cdr d) case-fold?))
                      (clean-included (map strip-source-loc included-forms)))
                 (loop (cdr rest)
                       exports
                       imports
                       (append (reverse clean-included) body-forms))))

              ;; (include-library-declarations "path" ...) (R7RS §5.6.1, Issue #706)
              ((and (pair? d) (eq? (car d) 'include-library-declarations))
               (let* ((included-decls (slurp-included-files-mode (cdr d) #f))
                      (clean-decls (map strip-source-loc included-decls)))
                 (loop (append clean-decls (cdr rest))
                       exports
                       imports
                       body-forms)))

              ;; (cond-expand <ce-clause> ...)
              ((and (pair? d) (eq? (car d) 'cond-expand))
               (let ((matched-decls (expand-cond-expand (cdr d))))
                 (loop (append matched-decls (cdr rest))
                       exports
                       imports
                       body-forms)))

              ;; (proteus-abi <min> [<max>]) (Issue #1151)
              ((and (pair? d) (eq? (car d) 'proteus-abi))
               (proteus-validate-abi-decl! name (cdr d))
               (loop (cdr rest) exports imports body-forms))

              ;; (proteus-jit-hints ...) (Issue #1151)
              ((and (pair? d) (eq? (car d) 'proteus-jit-hints))
               (loop (cdr rest) exports imports body-forms))

              ;; (import-c "foo.h" ...) at library declaration level (Issue #1291)
              ((and (pair? d) (eq? (car d) 'import-c))
               (let ((gen-forms (expand-import-c-form d)))
                 (loop (cdr rest)
                       exports
                       imports
                       (append (reverse gen-forms) body-forms))))

              (else
               ;; Skip unrecognized or unsupported declaration silently
               (loop (cdr rest) exports imports body-forms))))))))

;;; -----------------------------------------------------------------------
;;; 2.5 File Inclusion & Path Resolution (R7RS Section 4.1.7 & 5.6.1)
;;; -----------------------------------------------------------------------

(define (include-form? form)
  (and (pair? form)
       (or (eq? (car form) 'include)
           (eq? (car form) 'include-ci)
           (and (eq? (car form) 'load)
                (pair? (cdr form))
                (string? (cadr form))))))

(define *include-path-stack* (cons '() '()))
(define *include-root-floor-stack* (cons '() '()))
(define *lib-read-files-hook* (cons #f '()))

(define (current-include-root-floor)
  (let ((fs (car *include-root-floor-stack*)))
    (if (pair? fs) (car fs) 0)))

(define (aot-safe-include-str? p)
  (and (string? p)
       (let ((len (string-length p)))
         (and (> len 0)
              (let loop ((i 0))
                (if (>= i len)
                    #t
                    (let* ((ch (string-ref p i))
                           (code (char->integer ch)))
                      (if (or (= code 0) (char=? ch #\\))
                          #f
                          (loop (+ i 1))))))))))

(define (member-string? s ls)
  (cond
    ((null? ls) #f)
    ((not (pair? ls)) #f)
    ((string=? s (car ls)) #t)
    (else (member-string? s (cdr ls)))))

(define (extract-dir-path path)
  (let loop ((i (- (string-length path) 1)))
    (cond
      ((< i 0) "")
      ((char=? (string-ref path i) #\/)
       (substring path 0 (+ i 1)))
      (else (loop (- i 1))))))

(define (path-has-dotdot-segment? p)
  (let loop ((segs (aot-split-slash-segments p)))
    (cond
      ((null? segs) #f)
      ((string=? (car segs) "..") #t)
      (else (loop (cdr segs))))))

(define (path-traversal? p)
  (if (not (aot-safe-include-str? p))
      #t
      (if (string-ends-with? p "stdlib_macros.scm")
          #f
          (if (char=? (string-ref p 0) #\/)
              #t
              (path-has-dotdot-segment? p)))))

(define (find-included-file path)
  (let ((try-file (lambda (p) (if (file-exists? p) p #f)))
        (hook (car *helpers-include-path-hook*)))
    (or (and hook
             (let ((cand (hook path)))
               (and cand (file-exists? cand) cand)))
        (try-file path)
        (try-file (string-append "proteus/" path))
        (if (string-starts-with? path "proteus/")
            (try-file (substring path 8 (string-length path)))
            #f)
        path)))

(define (aot-split-slash-segments s)
  (let ((len (string-length s)))
    (let loop ((start 0) (i 0) (acc '()))
      (cond
        ((>= i len)
         (let ((seg (substring s start len)))
           (reverse (if (= (string-length seg) 0) acc (cons seg acc)))))
        ((char=? (string-ref s i) #\/)
         (let ((seg (substring s start i)))
           (loop (+ i 1) (+ i 1) (if (= (string-length seg) 0) acc (cons seg acc)))))
        (else
         (loop start (+ i 1) acc))))))

(define (aot-join-slash-segments segs)
  (let loop ((xs segs) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs)
              (if (= (string-length acc) 0)
                  (car xs)
                  (string-append acc "/" (car xs)))))))

(define (aot-normalize-relative-join-with-floor parent-dir rel-path root-floor)
  (if (or (not (aot-safe-include-str? rel-path))
          (char=? (string-ref rel-path 0) #\/))
      #f
      (let* ((is-abs? (and (string? parent-dir)
                           (> (string-length parent-dir) 0)
                           (char=? (string-ref parent-dir 0) #\/)))
             (base-segs (aot-split-slash-segments parent-dir))
             (rel-segs (aot-split-slash-segments rel-path)))
        (let loop ((cur (reverse base-segs)) (rem rel-segs))
          (cond
            ((null? rem)
             (let ((joined (aot-join-slash-segments (reverse cur))))
               (if is-abs?
                   (if (= (string-length joined) 0)
                       "/"
                       (string-append "/" joined))
                   joined)))
            ((string=? (car rem) ".")
             (loop cur (cdr rem)))
            ((string=? (car rem) "..")
             (if (<= (length cur) root-floor)
                 #f
                 (loop (cdr cur) (cdr rem))))
            (else
             (loop (cons (car rem) cur) (cdr rem))))))))

(define (aot-normalize-relative-join parent-dir rel-path)
  (aot-normalize-relative-join-with-floor parent-dir rel-path 0))

(define (resolve-include-path path)
  (if (not (aot-safe-include-str? path))
      (error "include: invalid include path (CWE-22)" path))
  (if (and (char=? (string-ref path 0) #\/)
           (not (string-ends-with? path "stdlib_macros.scm")))
      (error "include: absolute include path rejected (CWE-22)" path))
  (let ((stack (car *include-path-stack*))
        (floor (current-include-root-floor)))
    (if (path-traversal? path)
        (if (and (pair? stack)
                 (not (string=? (extract-dir-path (car stack)) "")))
            (let* ((parent-dir (extract-dir-path (car stack)))
                   (norm (aot-normalize-relative-join-with-floor parent-dir path floor)))
              (if (and norm (file-exists? norm))
                  norm
                  (error "include: path traversal outside allowed directory rejected (CWE-22)" path)))
            (if (string-ends-with? path "stdlib_macros.scm")
                path
                (error "include: path traversal outside allowed directory rejected (CWE-22)" path)))
        (if (and (pair? stack) (not (string=? (extract-dir-path (car stack)) "")))
            (let* ((parent-dir (extract-dir-path (car stack)))
                   (relative-path (string-append parent-dir path)))
              (if (file-exists? relative-path)
                  relative-path
                  (let ((cand (find-included-file path)))
                    (if (file-exists? cand)
                        cand
                        (if (string-starts-with? path "lib/")
                            (let ((cand2 (find-included-file (substring path 4 (string-length path)))))
                              (if (file-exists? cand2) cand2 cand))
                            cand)))))
            (let ((cand (find-included-file path)))
              (if (file-exists? cand)
                  cand
                  (if (string-starts-with? path "lib/")
                      (let ((cand2 (find-included-file (substring path 4 (string-length path)))))
                        (if (file-exists? cand2) cand2 cand))
                      cand)))))))

;;; Case-Folding helper for include-ci (R7RS Section 4.1.7)
(define (char-downcase-ascii c)
  (let ((n (char->integer c)))
    (if (and (>= n 65) (<= n 90))
        (integer->char (+ n 32))
        c)))

(define (string-downcase-ascii s)
  (let* ((len (string-length s))
         (res (make-string len)))
    (let loop ((i 0))
      (if (= i len)
          res
          (begin
            (string-set! res i (char-downcase-ascii (string-ref s i)))
            (loop (+ i 1)))))))

(define (fold-case-datum x)
  (cond
    ((symbol? x)
     (string->symbol (string-downcase-ascii (symbol->string x))))
    ((pair? x)
     (cond
       ((eq? (car x) '%source-loc)
        (list '%source-loc (cadr x) (caddr x) (cadddr x) (fold-case-datum (car (cddddr x)))))
       ((eq? (car x) '%source-span)
        (list '%source-span (cadr x) (fold-case-datum (caddr x))))
       (else
        (cons (fold-case-datum (car x)) (fold-case-datum (cdr x))))))
    ((vector? x)
     (let* ((len (vector-length x))
            (v (make-vector len)))
       (let loop ((i 0))
         (if (= i len)
             v
             (begin
               (vector-set! v i (fold-case-datum (vector-ref x i)))
               (loop (+ i 1)))))))
    (else x)))

(define (expand-includes-in-forms forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (cond
            ((include-form? f)
             (let* ((case-fold? (eq? (car f) 'include-ci))
                    (included (slurp-included-files-mode (cdr f) case-fold?)))
               (loop (append included (cdr fs)) acc)))
            ((and (source-loc? f) (include-form? (source-loc-form f)))
             (let* ((inner (source-loc-form f))
                    (case-fold? (eq? (car inner) 'include-ci))
                    (included (slurp-included-files-mode (cdr inner) case-fold?)))
               (loop (append included (cdr fs)) acc)))
            ((and (ast-has-span? f) (include-form? (ast-strip-span f)))
             (let* ((inner (ast-strip-span f))
                    (case-fold? (eq? (car inner) 'include-ci))
                    (included (slurp-included-files-mode (cdr inner) case-fold?)))
               (loop (append included (cdr fs)) acc)))
            (else
             (loop (cdr fs) (cons f acc))))))))

(define (expand-cond-expands-in-forms forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'cond-expand))
             (let ((matched (expand-cond-expand (cdr f))))
               (loop (append matched (cdr fs)) acc)))
            ((and (source-loc? f) (pair? (source-loc-form f)) (eq? (car (source-loc-form f)) 'cond-expand))
             (let ((matched (expand-cond-expand (cdr (source-loc-form f)))))
               (loop (append matched (cdr fs)) acc)))
            ((and (ast-has-span? f) (pair? (ast-strip-span f)) (eq? (car (ast-strip-span f)) 'cond-expand))
             (let ((matched (expand-cond-expand (cdr (ast-strip-span f)))))
               (loop (append matched (cdr fs)) acc)))
            (else
             (loop (cdr fs) (cons f acc))))))))

;;; File inclusion helper: safely read forms from given files
(define (slurp-included-files paths)
  (slurp-included-files-mode paths #f))

(define (slurp-included-files-mode paths case-fold?)
  (let loop ((ps paths) (acc '()))
    (if (null? ps)
        (reverse acc)
        (let ((forms (slurp-single-file-mode (car ps) case-fold?)))
          (loop (cdr ps) (append (reverse forms) acc))))))

(define (read-datum-or-source-loc p path line)
  (let ((cur-line (if (file-input-port? p) (port-line p) line))
        (cur-col (if (file-input-port? p) (port-col p) 1))
        (expr (sanitize-reader-form (read p))))
    (if (eof-object? expr)
        expr
        (let* ((end-line (if (file-input-port? p) (port-line p) cur-line))
               (end-col (if (file-input-port? p) (port-col p) cur-col))
               (span (make-source-span path cur-line cur-col end-line end-col #f (next-source-span-id!))))
          (list '%source-span span expr)))))

(define (slurp-resolved-file-with-floor path root-floor case-fold?)
  (if (member-string? path (car *include-path-stack*))
      (error "include: circular dependency detected" path)
      (let ((p (guard (ex (else #f)) (open-input-file path))))
        (if (not p)
            (error "include: failed to open source file" path)
            (begin
              (let ((hk (car *lib-read-files-hook*)))
                (if (procedure? hk) (hk path)))
              (set-car! *include-path-stack* (cons path (car *include-path-stack*)))
              (set-car! *include-root-floor-stack* (cons root-floor (car *include-root-floor-stack*)))
              (let loop ((acc '()) (line 1))
                (let ((expr (read-datum-or-source-loc p path line)))
                  (if (eof-object? expr)
                      (begin
                        (close-input-port p)
                        (set-car! *include-path-stack* (cdr (car *include-path-stack*)))
                        (set-car! *include-root-floor-stack* (cdr (car *include-root-floor-stack*)))
                        (let ((expanded (expand-includes-in-forms (reverse acc))))
                          (if case-fold?
                              (map fold-case-datum expanded)
                              expanded)))
                      (loop (cons expr acc) (+ line 1))))))))))

(define (slurp-single-file raw-path)
  (slurp-single-file-mode raw-path #f))

(define (slurp-single-file-mode raw-path case-fold?)
  (let ((path (resolve-include-path raw-path)))
    (slurp-resolved-file-with-floor path (current-include-root-floor) case-fold?)))

;;; -----------------------------------------------------------------------
;;; 3. Import-Set Resolution & Name Mapping
;;; -----------------------------------------------------------------------

;;; Convert library name list e.g. (math custom) to "math/custom.sld"
(define (library-name->rel-sld-path lib-name)
  (let loop ((rest lib-name) (acc ""))
    (if (null? rest)
        (string-append acc ".sld")
        (let* ((elem (car rest))
               (part (cond
                       ((symbol? elem) (symbol->string elem))
                       ((number? elem) (number->string elem))
                       (else "sub"))))
          (loop (cdr rest)
                (if (= (string-length acc) 0)
                    part
                    (string-append acc "/" part)))))))

;;; Convert library name list e.g. (proteus synapse arena) to "lib/proteus/synapse/arena.sld"
(define (library-name->sld-path lib-name)
  (let loop ((rest lib-name) (acc "lib"))
    (if (null? rest)
        (string-append acc ".sld")
        (let* ((elem (car rest))
               (part (cond
                       ((symbol? elem) (symbol->string elem))
                       ((number? elem) (number->string elem))
                       (else "sub"))))
          (loop (cdr rest) (string-append acc "/" part))))))

;;; Attempt to locate and parse an external .sld file for lib-name
(define (try-load-external-library lib-name)
  (let* ((rel-direct (library-name->rel-sld-path lib-name))
         (found-direct (helpers-resolve-include-path-with-root rel-direct))
         (found (if found-direct
                    found-direct
                    (helpers-resolve-include-path-with-root (library-name->sld-path lib-name)))))
    (if (not found)
        #f
        (let* ((resolved (car found))
               (root-floor (cdr found))
               (forms (slurp-resolved-file-with-floor resolved root-floor #f)))
          (set-car! *include-path-stack* (cons resolved (car *include-path-stack*)))
          (set-car! *include-root-floor-stack* (cons root-floor (car *include-root-floor-stack*)))
          (let loop ((fs forms))
            (if (null? fs)
                (begin
                  (set-car! *include-path-stack* (cdr (car *include-path-stack*)))
                  (set-car! *include-root-floor-stack* (cdr (car *include-root-floor-stack*)))
                  #f)
                (let ((f (strip-source-loc (car fs))))
                  (if (and (define-library-form? f)
                           (equal? (cadr f) lib-name))
                      (let ((rec (parse-define-library-form f)))
                        (set-car! *include-path-stack* (cdr (car *include-path-stack*)))
                        (set-car! *include-root-floor-stack* (cdr (car *include-root-floor-stack*)))
                        rec)
                      (loop (cdr fs))))))))))

;;; Lookup library record in registry, or lazily load from .sld if available
(define (lookup-or-load-library lib-name lib-registry)
  (let ((entry (assoc lib-name lib-registry)))
    (if entry
        (cdr entry)
        (try-load-external-library lib-name))))

(define (%import-prefix->string p)
  (if (keyword? p)
      (string-append (keyword->string p) ":")
      (symbol->string p)))

;;; Given an import-set and the library registry alist:
;;; Returns (cons <library-name> <symbol-mapping>)
;;; where symbol-mapping is ((<exported-name> . <local-bound-name>) ...)
(define (resolve-import-set iset lib-registry)
  (cond
    ((null? iset) (cons '() '()))
    ((not (pair? iset)) (cons '() '()))

    ;; (only <import-set> <id> ...)
    ((eq? (car iset) 'only)
     (let* ((sub (resolve-import-set (cadr iset) lib-registry))
            (lib-name (car sub))
            (sub-map (cdr sub))
            (only-ids (cddr iset)))
       (cons lib-name
             (filter (lambda (entry) (memq (car entry) only-ids)) sub-map))))

    ;; (except <import-set> <id> ...)
    ((eq? (car iset) 'except)
     (let* ((sub (resolve-import-set (cadr iset) lib-registry))
            (lib-name (car sub))
            (sub-map (cdr sub))
            (except-ids (cddr iset)))
       (cons lib-name
             (filter (lambda (entry) (not (memq (car entry) except-ids))) sub-map))))

    ;; (prefix <import-set> <prefix-id>)
    ((eq? (car iset) 'prefix)
     (let* ((sub (resolve-import-set (cadr iset) lib-registry))
            (lib-name (car sub))
            (sub-map (cdr sub))
            (pfx-sym (caddr iset))
            (pfx-str (%import-prefix->string pfx-sym)))
       (cons lib-name
             (map (lambda (entry)
                    (let* ((exp-name (car entry))
                           (loc-name (cdr entry))
                           (new-loc (string->symbol (string-append pfx-str (symbol->string loc-name)))))
                      (cons exp-name new-loc)))
                  sub-map))))

    ;; (rename <import-set> (<orig> <new>) ...)
    ((eq? (car iset) 'rename)
     (let* ((sub (resolve-import-set (cadr iset) lib-registry))
            (lib-name (car sub))
            (sub-map (cdr sub))
            (renames (cddr iset)))
       (cons lib-name
             (map (lambda (entry)
                    (let* ((exp-name (car entry))
                           (loc-name (cdr entry))
                           (rn (assoc loc-name renames)))
                      (if rn
                          (cons exp-name (cadr rn))
                          entry)))
                  sub-map))))

    ;; Library name: (ident ...)
    (else
     (let ((lib-name iset))
       (if (builtin-library-name? lib-name)
           (cons lib-name '())
           (let ((rec (lookup-or-load-library lib-name lib-registry)))
             (if rec
                 (let* ((exports (lib-rec-exports rec))
                        (mapping (map (lambda (e) (cons (cdr e) (cdr e))) exports)))
                   (cons lib-name mapping))
                 ;; Library not found in current compilation unit
                 (cons lib-name '()))))))))

;;; -----------------------------------------------------------------------
;;; 4. Library Alpha-Renaming & Static Flattening
;;; -----------------------------------------------------------------------

;;; Rename symbols in an expression based on a substitution alist: ((orig . new) ...)
(define (alpha-rename-expr expr subst)
  (cond
    ((null? expr) '())
    ((symbol? expr)
     (let ((entry (assq expr subst)))
       (if entry (cdr entry) expr)))
    ((not (pair? expr))
     expr)
    ((eq? (car expr) 'quote)
     expr)
    ((or (eq? (car expr) 'define-syntax)
         (eq? (car expr) 'define-syntax-parameter))
     ;; Do not rename the syntax-rules keyword/pattern structure, only the defined macro name
     (if (and (pair? (cdr expr)) (symbol? (cadr expr)))
         (let* ((orig-name (cadr expr))
                (entry (assq orig-name subst))
                (new-name (if entry (cdr entry) orig-name)))
           (cons (car expr) (cons new-name (cddr expr))))
         expr))
    ((eq? (car expr) 'define-record-type)
     ;; (define-record-type <name> (<ctor> <ctor-args> ...) <pred> (<f> <getter> [<setter>]) ...)
     (let* ((type-name (cadr expr))
            (ctor-spec (caddr expr))
            (ctor-name (if (pair? ctor-spec) (car ctor-spec) ctor-spec))
            (ctor-args (if (pair? ctor-spec) (cdr ctor-spec) '()))
            (new-ctor-name (let ((e (assq ctor-name subst))) (if e (cdr e) ctor-name)))
            (pred-name (cadddr expr))
            (new-pred-name (let ((e (assq pred-name subst))) (if e (cdr e) pred-name)))
            (field-specs (cddddr expr))
            (new-field-specs
             (map (lambda (spec)
                    (let* ((fname (car spec))
                           (getter (cadr spec))
                           (new-getter (let ((e (assq getter subst))) (if e (cdr e) getter)))
                           (has-setter? (pair? (cddr spec))))
                      (if has-setter?
                          (let* ((setter (caddr spec))
                                 (new-setter (let ((e (assq setter subst))) (if e (cdr e) setter))))
                            (list fname new-getter new-setter))
                          (list fname new-getter))))
                  field-specs)))
       (cons 'define-record-type
             (cons type-name
                   (cons (cons new-ctor-name ctor-args)
                         (cons new-pred-name new-field-specs))))))
    ((eq? (car expr) 'define-values)
     (let* ((formals (cadr expr))
            (body-expr (caddr expr))
            (new-formals (alpha-rename-expr formals subst))
            (new-body (alpha-rename-expr body-expr subst)))
       (list 'define-values new-formals new-body)))
    (else
     (cons (alpha-rename-expr (car expr) subst)
           (alpha-rename-expr (cdr expr) subst)))))

;;; Extract all defined variable/macro names from a body of definitions
(define (extract-defined-names-in-body body-forms)
  (let loop ((rest body-forms) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let ((form (car rest)))
          (cond
            ((and (pair? form) (eq? (car form) 'define) (pair? (cdr form)))
             (let ((def-target (cadr form)))
               (if (pair? def-target)
                   (loop (cdr rest) (cons (car def-target) acc))
                   (loop (cdr rest) (cons def-target acc)))))
            ((and (pair? form) (eq? (car form) 'define-values) (pair? (cdr form)))
             (let ((formals (cadr form)))
               (let formal-loop ((fs formals) (f-acc acc))
                 (cond
                   ((null? fs) (loop (cdr rest) f-acc))
                   ((pair? fs) (formal-loop (cdr fs) (cons (car fs) f-acc)))
                   ((symbol? fs) (loop (cdr rest) (cons fs f-acc)))
                   (else (loop (cdr rest) f-acc))))))
            ((and (pair? form) (eq? (car form) 'define-foreign) (pair? (cdr form)) (pair? (cadr form)))
             (loop (cdr rest) (cons (car (cadr form)) acc)))
            ((and (pair? form)
                  (or (eq? (car form) 'define-syntax)
                      (eq? (car form) 'define-syntax-parameter))
                  (pair? (cdr form)))
             (loop (cdr rest) (cons (cadr form) acc)))
            ((and (pair? form) (eq? (car form) 'define-record-type) (pair? (cdr form)))
             (let* ((ctor-spec (caddr form))
                    (ctor-name (if (pair? ctor-spec) (car ctor-spec) ctor-spec))
                    (pred-name (cadddr form))
                    (field-specs (cddddr form))
                    (acc1 (cons pred-name (cons ctor-name acc))))
               (let field-loop ((specs field-specs) (acc2 acc1))
                 (if (null? specs)
                     (loop (cdr rest) acc2)
                     (let* ((spec (car specs))
                            (getter (cadr spec))
                            (has-setter? (pair? (cddr spec)))
                            (acc3 (cons getter acc2))
                            (acc4 (if has-setter? (cons (caddr spec) acc3) acc3)))
                       (field-loop (cdr specs) acc4))))))
            (else
             (loop (cdr rest) acc)))))))

(define (extract-syntax-names-in-body body-forms)
  (let loop ((rest body-forms) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let ((form (strip-source-loc (car rest))))
          (if (and (pair? form)
                   (or (eq? (car form) 'define-syntax)
                       (eq? (car form) 'define-syntax-parameter))
                   (pair? (cdr form))
                   (symbol? (cadr form)))
              (loop (cdr rest) (cons (cadr form) acc))
              (loop (cdr rest) acc))))))

;;; Flatten a library definition into a sequence of namespaced top-level forms
;;; Returns (values internal-defs export-aliases)
;;; where export-aliases is ((<exported-public-name> . <namespaced-internal-name>) ...)
(define (instantiate-library-with-imports lib-rec import-subst)
  (let* ((lib-name (lib-rec-name lib-rec))
         (prefix-str (library-name->prefix-str lib-name))
         (exports (lib-rec-exports lib-rec)) ; list of (internal-orig . exported-public)
         (body (lib-rec-body lib-rec))
         (syntax-names (extract-syntax-names-in-body body))
         (defined-names
          (filter (lambda (name) (not (memq name syntax-names)))
                  (extract-defined-names-in-body body))))

    ;; Build substitution mapping for ALL defined value names + imported dependencies:
    ;; orig-name -> <prefix-str>_orig-name (own definitions shadow imports)
    (let* ((own-subst
            (map (lambda (name)
                   (cons name (string->symbol (string-append prefix-str (symbol->string name)))))
                 defined-names))
           (full-subst (append own-subst import-subst))
           (value-subst
            (let loop-vs ((xs full-subst) (acc '()))
              (if (null? xs)
                  (reverse acc)
                  (let ((p (car xs)))
                    (if (and (pair? (cdr p)) (eq? (cadr p) '%syntax-export))
                        (if (eq? (car p) (cddr p))
                            (loop-vs (cdr xs) acc)
                            (loop-vs (cdr xs) (cons (cons (car p) (cddr p)) acc)))
                        (loop-vs (cdr xs) (cons p acc)))))))
           ;; Transform the body forms with the value/syntax-alias substitution mapping
           (renamed-body
            (map (lambda (f) (alpha-rename-expr f value-subst)) body))
           ;; Build export alias mapping:
           ;;   value:  (exported-public . namespaced-internal-name)
           ;;   syntax: (exported-public . (%syntax-export . orig-syntax-name))
           (export-aliases
            (map (lambda (e)
                   (let* ((internal-orig (car e))
                          (exported-public (cdr e)))
                     (if (memq internal-orig syntax-names)
                         (cons exported-public (cons '%syntax-export internal-orig))
                         (let ((entry (assq internal-orig full-subst)))
                           (if (and entry (pair? (cdr entry)) (eq? (cadr entry) '%syntax-export))
                               (cons exported-public (cdr entry))
                               (cons exported-public (if entry (cdr entry) internal-orig)))))))
                 exports)))
      (cons renamed-body export-aliases))))

(define (instantiate-library lib-rec)
  (instantiate-library-with-imports lib-rec '()))

(define (instantiate-library-with-deps lib-name registry cur-inst cur-aliases acc-forms loading-stack)
  (cond
    ((or (null? lib-name)
         (builtin-library-name? lib-name)
         (aot-stdlib-baked-library-name? lib-name))
     (list cur-inst cur-aliases acc-forms))
    ((assoc lib-name cur-aliases)
     (list cur-inst cur-aliases acc-forms))
    ((member lib-name loading-stack)
     (error "[R7RS §5.6.1] circular library import detected" lib-name))
    (else
     (let ((rec (lookup-or-load-library lib-name registry)))
       (if (not rec)
           (list cur-inst cur-aliases acc-forms)
           (let loop-deps ((deps (lib-rec-imports rec))
                           (st-inst cur-inst)
                           (st-aliases cur-aliases)
                           (st-forms acc-forms)
                           (dep-subst '()))
             (if (null? deps)
                 (let* ((inst-res (instantiate-library-with-imports rec dep-subst))
                        (lib-defs (car inst-res))
                        (aliases (cdr inst-res))
                        (next-inst (if (member lib-name st-inst) st-inst (cons lib-name st-inst)))
                        (next-aliases (cons (cons lib-name aliases) st-aliases))
                        (next-forms (append (reverse lib-defs) st-forms)))
                   (list next-inst next-aliases next-forms))
                 (let* ((dep-iset (car deps))
                        (dep-res (resolve-import-set dep-iset registry))
                        (dep-name (car dep-res))
                        (dep-sym-map (cdr dep-res)))
                   (cond
                     ((or (null? dep-name) (builtin-library-name? dep-name))
                      (loop-deps (cdr deps) st-inst st-aliases st-forms dep-subst))
                     ((aot-stdlib-baked-library-name? dep-name)
                      (let ren-loop ((sm dep-sym-map) (ds dep-subst))
                        (if (null? sm)
                            (loop-deps (cdr deps) st-inst st-aliases st-forms ds)
                            (let* ((entry (car sm))
                                   (exp-name (car entry))
                                   (loc-name (cdr entry)))
                              (if (eq? exp-name loc-name)
                                  (ren-loop (cdr sm) ds)
                                  (ren-loop (cdr sm) (cons (cons loc-name exp-name) ds)))))))
                     (else
                      (let* ((sub-res (instantiate-library-with-deps
                                       dep-name registry st-inst st-aliases st-forms
                                       (cons lib-name loading-stack)))
                             (next-inst (car sub-res))
                             (next-aliases (cadr sub-res))
                             (next-forms (caddr sub-res))
                             (dep-ea (assoc dep-name next-aliases)))
                        (if (not dep-ea)
                            (loop-deps (cdr deps) next-inst next-aliases next-forms dep-subst)
                            (let map-loop ((sm dep-sym-map) (ds dep-subst))
                              (if (null? sm)
                                  (loop-deps (cdr deps) next-inst next-aliases next-forms ds)
                                  (let* ((entry (car sm))
                                         (exp-name (car entry))
                                         (loc-name (cdr entry))
                                         (found (assq exp-name (cdr dep-ea))))
                                    (if found
                                        (map-loop (cdr sm) (cons (cons loc-name (cdr found)) ds))
                                        (map-loop (cdr sm) ds)))))))))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Main Desugaring Entrypoint: desugar-libraries-and-imports
;;; -----------------------------------------------------------------------

;;; Traverses raw top-level forms:
;;; 1. Collects all (define-library ...) declarations into a registry
;;; 2. Instantiates imported libraries on demand, deduplicating them
;;; 3. Emits namespaced definitions and local binding aliases
;;; Returns a flat list of Scheme forms ready for macro expansion (Pass 00b).
(define (desugar-libraries-and-imports forms)
      ;; Pre-Step: Expand top-level cond-expand, include, and import-c forms (Issue #1291)
      (let* ((pre-forms (expand-includes-in-forms (expand-cond-expands-in-forms forms)))
             (all-forms
              (let ic-lp ((fs pre-forms) (acc '()))
                (cond
                  ((null? fs) (reverse acc))
                  ((and (pair? (car fs)) (eq? (car (car fs)) 'import-c))
                   (ic-lp (cdr fs) (append (reverse (expand-import-c-form (car fs))) acc)))
                  (else (ic-lp (cdr fs) (cons (car fs) acc)))))))
    ;; Step 1: Extract all library definitions into an alist: ((name . lib-rec) ...)
    (let loop-collect ((rest all-forms) (registry '()) (non-lib-forms '()))
      (if (not (null? rest))
          (let ((f (car rest)))
            (if (define-library-form? (strip-source-loc f))
                (let* ((actual-f (strip-source-loc f))
                       (rec (parse-define-library-form actual-f))
                       (name (lib-rec-name rec)))
                  (loop-collect (cdr rest) (cons (cons name rec) registry) non-lib-forms))
                (loop-collect (cdr rest) registry (cons f non-lib-forms))))

        ;; Step 2: Expand all imports and emit flat forms
        (let ((clean-forms (reverse non-lib-forms)))
          (let loop-expand ((fs clean-forms)
                            (instantiated-libs '())
                            (lib-aliases '())
                            (out-forms '()))
            (if (null? fs)
                (reverse out-forms)
                (let ((f (car fs)))
                  (if (import-form? f)
                      ;; Process (import iset ...)
                      (let loop-isets ((isets (cdr f))
                                       (cur-inst instantiated-libs)
                                       (cur-aliases lib-aliases)
                                       (acc-forms out-forms))
                        (if (null? isets)
                            (loop-expand (cdr fs) cur-inst cur-aliases acc-forms)
                            (let* ((iset (car isets))
                                   (res (resolve-import-set iset registry))
                                   (lib-name (car res))
                                   (sym-map (cdr res)))
                              (if (or (null? lib-name) (builtin-library-name? lib-name))
                                  (loop-isets (cdr isets) cur-inst cur-aliases acc-forms)
                                  (if (aot-stdlib-baked-library-name? lib-name)
                                      (let* ((ren-bindings
                                              (filter (lambda (b) (pair? b))
                                                      (map (lambda (entry)
                                                             (let ((exp-name (car entry))
                                                                   (loc-name (cdr entry)))
                                                               (if (eq? exp-name loc-name)
                                                                   #f
                                                                   (list 'define loc-name exp-name))))
                                                           sym-map))))
                                        (loop-isets (cdr isets)
                                                    cur-inst
                                                    cur-aliases
                                                    (append (reverse ren-bindings) acc-forms)))
                                      (let* ((inst-res (instantiate-library-with-deps
                                                        lib-name registry cur-inst cur-aliases acc-forms '()))
                                             (updated-inst (car inst-res))
                                             (updated-aliases (cadr inst-res))
                                             (next-acc-forms (caddr inst-res))
                                             (lib-ea (assoc lib-name updated-aliases))
                                             (export-aliases (if lib-ea (cdr lib-ea) '()))
                                             (alias-bindings
                                              (map (lambda (entry)
                                                     (let* ((exp-name (car entry))
                                                            (loc-name (cdr entry))
                                                            (ea (assq exp-name export-aliases)))
                                                       (if ea
                                                           (let ((target (cdr ea)))
                                                             (if (and (pair? target) (eq? (car target) '%syntax-export))
                                                                 (let ((orig-syn (cdr target)))
                                                                   (if (eq? loc-name orig-syn)
                                                                       #f
                                                                       (list 'define-syntax loc-name
                                                                             (list 'syntax-rules '()
                                                                                   (list (list '_ 'args '...)
                                                                                         (list orig-syn 'args '...))))))
                                                                 (list 'define loc-name target)))
                                                           #f)))
                                                   sym-map))
                                             (valid-bindings (filter (lambda (b) (pair? b)) alias-bindings)))
                                        (loop-isets (cdr isets)
                                                    updated-inst
                                                    updated-aliases
                                                    (append (reverse valid-bindings) next-acc-forms))))))))
                      ;; Normal non-import form
                      (loop-expand (cdr fs)
                                   instantiated-libs
                                   lib-aliases
                                   (cons f out-forms)))))))))))

;;; -----------------------------------------------------------------------
;;; 6. Separate Compilation & Dependency DAG Helpers (Issue #1146)
;;;    Monolithic desugar-libraries-and-imports above stays unchanged.
;;; -----------------------------------------------------------------------

(define *lib-dag-max-depth* 64)
(define *lib-dag-max-count* 256)

(define (import-set->lib-name iset)
  (cond
    ((or (null? iset) (not (pair? iset))) '())
    ((memq (car iset) '(only except prefix rename))
     (if (pair? (cdr iset))
         (import-set->lib-name (cadr iset))
         '()))
    (else iset)))

(define (lib-collect-pattern-vars pat lits acc)
  (cond
    ((null? pat) acc)
    ((symbol? pat)
     (if (or (eq? pat '...) (eq? pat '_) (memq pat lits) (memq pat acc))
         acc
         (cons pat acc)))
    ((pair? pat)
     (lib-collect-pattern-vars
      (cdr pat) lits (lib-collect-pattern-vars (car pat) lits acc)))
    ((vector? pat)
     (let ((n (vector-length pat)))
       (let lp ((i 0) (a acc))
         (if (>= i n)
             a
             (lp (+ i 1) (lib-collect-pattern-vars (vector-ref pat i) lits a))))))
    (else acc)))

(define (lib-rename-syntax-template tmpl value-subst lits pvars)
  (cond
    ((null? tmpl) '())
    ((symbol? tmpl)
     (if (or (eq? tmpl '...) (memq tmpl lits) (memq tmpl pvars))
         tmpl
         (let ((e (assq tmpl value-subst)))
           (if e (cdr e) tmpl))))
    ((not (pair? tmpl))
     (if (vector? tmpl)
         (let* ((n (vector-length tmpl))
                (v (make-vector n)))
           (let lp ((i 0))
             (if (>= i n)
                 v
                 (begin
                   (vector-set! v i (lib-rename-syntax-template (vector-ref tmpl i) value-subst lits pvars))
                   (lp (+ i 1))))))
         tmpl))
    ((eq? (car tmpl) 'quote) tmpl)
    (else
     (cons (lib-rename-syntax-template (car tmpl) value-subst lits pvars)
           (lib-rename-syntax-template (cdr tmpl) value-subst lits pvars)))))

(define (lib-rename-syntax-rules-form form value-subst)
  (let ((clean (strip-source-loc form)))
    (if (and (pair? clean)
             (or (eq? (car clean) 'define-syntax)
                 (eq? (car clean) 'define-syntax-parameter))
             (pair? (cdr clean))
             (pair? (cddr clean)))
        (let ((syn-name (cadr clean))
              (transformer (caddr clean)))
          (if (and (pair? transformer)
                   (eq? (car transformer) 'syntax-rules)
                   (pair? (cdr transformer)))
              (let ((lits (if (list? (cadr transformer)) (cadr transformer) '()))
                    (rules (cddr transformer)))
                (let ((new-rules
                       (map (lambda (rule)
                              (if (and (pair? rule) (pair? (cdr rule)))
                                  (let* ((pat (car rule))
                                         (tmpl (cadr rule))
                                         (pvars (if (pair? pat)
                                                    (lib-collect-pattern-vars (cdr pat) lits '())
                                                    '()))
                                         (new-tmpl (lib-rename-syntax-template tmpl value-subst lits pvars)))
                                    (list pat new-tmpl))
                                  rule))
                            rules)))
                  (list (car clean) syn-name
                        (cons 'syntax-rules (cons lits new-rules)))))
              clean))
        clean)))

(define (lib-iface-assoc iface key default-val)
  (if (list? iface)
      (let ((e (assq key iface)))
        (if e (cdr e) default-val))
      default-val))

(define (lib-dedup-push-str s acc)
  (if (member-string? s acc) acc (cons s acc)))

(define (lib-load-external-with-deps lib-name)
  (let* ((rel-direct (library-name->rel-sld-path lib-name))
         (found-direct (helpers-resolve-include-path-with-root rel-direct))
         (found (if found-direct
                    found-direct
                    (helpers-resolve-include-path-with-root (library-name->sld-path lib-name)))))
    (if (not found)
        #f
        (let* ((resolved (car found))
               (root-floor (cdr found))
               (files-box (cons '() '()))
               (prev-hook (car *lib-read-files-hook*))
               (rec-hook (lambda (p)
                           (set-car! files-box (lib-dedup-push-str p (car files-box)))
                           (if (procedure? prev-hook) (prev-hook p))))
               (prev-stack (car *include-path-stack*))
               (prev-floor (car *include-root-floor-stack*)))
          (let ((result
                 (guard (ex
                         (else
                          (set-car! *lib-read-files-hook* prev-hook)
                          (set-car! *include-path-stack* prev-stack)
                          (set-car! *include-root-floor-stack* prev-floor)
                          (raise ex)))
                   (set-car! *lib-read-files-hook* rec-hook)
                   (let ((forms (slurp-resolved-file-with-floor resolved root-floor #f)))
                     (set-car! *include-path-stack* (cons resolved (car *include-path-stack*)))
                     (set-car! *include-root-floor-stack* (cons root-floor (car *include-root-floor-stack*)))
                     (let loop ((fs forms))
                       (if (null? fs)
                           #f
                           (let ((f (strip-source-loc (car fs))))
                             (if (and (define-library-form? f)
                                      (equal? (cadr f) lib-name))
                                 (parse-define-library-form f)
                                 (loop (cdr fs))))))))))
            (set-car! *lib-read-files-hook* prev-hook)
            (set-car! *include-path-stack* prev-stack)
            (set-car! *include-root-floor-stack* prev-floor)
            (if result
                (list result resolved (reverse (car files-box)))
                #f))))))

(define (lib-extract-direct-user-deps imports inline-names)
  (let loop ((isets imports) (acc '()))
    (if (null? isets)
        (reverse acc)
        (let ((dep-name (import-set->lib-name (car isets))))
          (if (or (null? dep-name)
                  (builtin-library-name? dep-name)
                  (aot-stdlib-baked-library-name? dep-name)
                  (member dep-name inline-names)
                  (member dep-name acc))
              (loop (cdr isets) acc)
              (loop (cdr isets) (cons dep-name acc)))))))

(define (collect-user-library-dag root-forms)
  (let* ((expanded (expand-includes-in-forms (expand-cond-expands-in-forms root-forms)))
         (inline-names
          (let lp ((fs expanded) (acc '()))
            (if (null? fs)
                acc
                (let ((f (strip-source-loc (car fs))))
                  (if (and (define-library-form? f) (pair? (cdr f)))
                      (lp (cdr fs) (cons (cadr f) acc))
                      (lp (cdr fs) acc))))))
         (root-imports
          (let lp ((fs expanded) (acc '()))
            (if (null? fs)
                (reverse acc)
                (let ((f (strip-source-loc (car fs))))
                  (if (import-form? f)
                      (lp (cdr fs) (append (reverse (cdr f)) acc))
                      (lp (cdr fs) acc))))))
         (root-deps (lib-extract-direct-user-deps root-imports inline-names))
         (visited-box (cons '() '()))
         (nodes-rev-box (cons '() '()))
         (count-box (cons 0 '())))
    (letrec ((visit
              (lambda (lib-name visiting depth)
                (cond
                  ((or (null? lib-name)
                       (builtin-library-name? lib-name)
                       (aot-stdlib-baked-library-name? lib-name)
                       (member lib-name inline-names))
                   #t)
                  ((member lib-name visiting)
                   (error "[R7RS §5.6.1] circular library import detected" lib-name))
                  ((member lib-name (car visited-box))
                   #t)
                  ((> depth *lib-dag-max-depth*)
                   (error "incremental build: library dependency depth exceeds limit (CWE-674)" lib-name))
                  ((>= (car count-box) *lib-dag-max-count*)
                   (error "incremental build: library dependency count exceeds limit (CWE-400)" lib-name))
                  (else
                   (let ((loaded (lib-load-external-with-deps lib-name)))
                     (if (not loaded)
                         #f
                         (let* ((rec (car loaded))
                                (sld-path (cadr loaded))
                                (source-files (caddr loaded))
                                (deps (lib-extract-direct-user-deps (lib-rec-imports rec) inline-names))
                                (next-visiting (cons lib-name visiting))
                                (real-deps
                                 (let dloop ((ds deps) (racc '()))
                                   (if (null? ds)
                                       (reverse racc)
                                       (let* ((d (car ds))
                                              (ok? (visit d next-visiting (+ depth 1))))
                                         (if ok?
                                             (dloop (cdr ds) (cons d racc))
                                             (dloop (cdr ds) racc)))))))
                           (set-car! visited-box (cons lib-name (car visited-box)))
                           (set-car! count-box (+ (car count-box) 1))
                           (set-car! nodes-rev-box
                                     (cons (list 'lib-dag-node lib-name sld-path source-files rec real-deps)
                                           (car nodes-rev-box)))
                           #t))))))))
      (let rloop ((ds root-deps))
        (if (null? ds)
            (reverse (car nodes-rev-box))
            (begin
              (visit (car ds) '() 0)
              (rloop (cdr ds))))))))

(define (resolve-import-set-with-ifaces iset iface-map)
  (cond
    ((or (null? iset) (not (pair? iset))) (cons '() '()))
    ((eq? (car iset) 'only)
     (let* ((sub (resolve-import-set-with-ifaces (cadr iset) iface-map))
            (only-ids (cddr iset)))
       (cons (car sub) (filter (lambda (e) (memq (car e) only-ids)) (cdr sub)))))
    ((eq? (car iset) 'except)
     (let* ((sub (resolve-import-set-with-ifaces (cadr iset) iface-map))
            (except-ids (cddr iset)))
       (cons (car sub) (filter (lambda (e) (not (memq (car e) except-ids))) (cdr sub)))))
    ((eq? (car iset) 'prefix)
     (let* ((sub (resolve-import-set-with-ifaces (cadr iset) iface-map))
            (pfx-str (%import-prefix->string (caddr iset))))
       (cons (car sub)
             (map (lambda (e)
                    (cons (car e) (string->symbol (string-append pfx-str (symbol->string (cdr e))))))
                  (cdr sub)))))
    ((eq? (car iset) 'rename)
     (let* ((sub (resolve-import-set-with-ifaces (cadr iset) iface-map))
            (renames (cddr iset)))
       (cons (car sub)
             (map (lambda (e)
                    (let ((rn (assoc (cdr e) renames)))
                      (if rn (cons (car e) (cadr rn)) e)))
                  (cdr sub)))))
    (else
     (let ((entry (assoc iset iface-map)))
       (if entry
           (let ((exports (lib-iface-assoc (cdr entry) 'exports '())))
             (cons iset (map (lambda (e) (cons (car e) (car e))) exports)))
           (cons iset '()))))))

(define (lib-syntax-form-name form)
  (if (and (pair? form)
           (or (eq? (car form) 'define-syntax)
               (eq? (car form) 'define-syntax-parameter))
           (pair? (cdr form))
           (symbol? (cadr form)))
      (cadr form)
      #f))

(define (lib-find-syntax-form name syn-forms)
  (let loop ((xs syn-forms))
    (cond
      ((null? xs) #f)
      ((eq? (lib-syntax-form-name (car xs)) name) (car xs))
      (else (loop (cdr xs))))))

(define (lib-dedup-syntax-forms forms)
  (let loop ((xs forms) (seen '()) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let* ((f (car xs))
               (nm (lib-syntax-form-name f)))
          (if (and nm (memq nm seen))
              (loop (cdr xs) seen acc)
              (loop (cdr xs) (if nm (cons nm seen) seen) (cons f acc)))))))

(define (lib-syntax-alias-wrapper loc-name orig-syn)
  (list 'define-syntax loc-name
        (list 'syntax-rules '()
              (list (list '_ 'args '...)
                    (list orig-syn 'args '...)))))

(define (desugar-single-library-with-ifaces lib-rec iface-map)
  (let* ((lib-name (lib-rec-name lib-rec))
         (prefix-str (library-name->prefix-str lib-name))
         (exports (lib-rec-exports lib-rec))
         (body (lib-rec-body lib-rec))
         (syntax-names (extract-syntax-names-in-body body))
         (defined-names
          (filter (lambda (name) (not (memq name syntax-names)))
                  (extract-defined-names-in-body body)))
         (own-subst
          (map (lambda (name)
                 (cons name (string->symbol (string-append prefix-str (symbol->string name)))))
               defined-names)))
    ;; Gather dependency substitutions & imported syntax forms from iface-map
    (let loop-deps ((deps (lib-rec-imports lib-rec))
                    (dep-subst '())
                    (imp-syn-rev '())
                    (dep-syn-pool '()))
      (if (null? deps)
          (let* ((full-subst (append own-subst dep-subst))
                 (value-subst
                  (let lvs ((xs full-subst) (acc '()))
                    (if (null? xs)
                        (reverse acc)
                        (let ((p (car xs)))
                          (if (and (pair? (cdr p)) (eq? (cadr p) '%syntax-export))
                              (if (eq? (car p) (cddr p))
                                  (lvs (cdr xs) acc)
                                  (lvs (cdr xs) (cons (cons (car p) (cddr p)) acc)))
                              (lvs (cdr xs) (cons p acc)))))))
                 (renamed-body
                  (map (lambda (f)
                         (let ((clean (strip-source-loc f)))
                           (if (and (pair? clean)
                                    (or (eq? (car clean) 'define-syntax)
                                        (eq? (car clean) 'define-syntax-parameter)))
                               (lib-rename-syntax-rules-form clean value-subst)
                               (alpha-rename-expr f value-subst))))
                       body))
                 (export-aliases
                  (map (lambda (e)
                         (let* ((internal-orig (car e))
                                (exported-public (cdr e)))
                           (if (memq internal-orig syntax-names)
                               (cons exported-public (cons '%syntax-export internal-orig))
                               (let ((entry (assq internal-orig full-subst)))
                                 (if (and entry (pair? (cdr entry)) (eq? (cadr entry) '%syntax-export))
                                     (cons exported-public (cdr entry))
                                     (cons exported-public (if entry (cdr entry) internal-orig)))))))
                       exports))
                 (own-syn-forms
                  (let lsf ((fs body) (acc '()))
                    (if (null? fs)
                        (reverse acc)
                        (let ((clean (strip-source-loc (car fs))))
                          (if (and (pair? clean)
                                   (or (eq? (car clean) 'define-syntax)
                                       (eq? (car clean) 'define-syntax-parameter)))
                              (lsf (cdr fs) (cons (lib-rename-syntax-rules-form clean value-subst) acc))
                              (lsf (cdr fs) acc))))))
                 (all-syn-pool (append own-syn-forms dep-syn-pool))
                 (exported-syn-forms
                  (lib-dedup-syntax-forms
                   (let les ((eas export-aliases) (acc '()))
                     (if (null? eas)
                         (reverse acc)
                         (let ((ea (car eas)))
                           (if (and (pair? (cdr ea)) (eq? (cadr ea) '%syntax-export))
                               (let* ((orig-syn (cddr ea))
                                      (sf (lib-find-syntax-form orig-syn all-syn-pool)))
                                 (if sf
                                     (les (cdr eas) (cons sf acc))
                                     (les (cdr eas) acc)))
                               (les (cdr eas) acc)))))))
                 (mod-forms (append (lib-dedup-syntax-forms (reverse imp-syn-rev)) renamed-body)))
            (list mod-forms export-aliases exported-syn-forms))
          (let* ((iset (car deps))
                 (dep-name (import-set->lib-name iset))
                 (iface-entry (assoc dep-name iface-map)))
            (cond
              ((or (null? dep-name) (builtin-library-name? dep-name))
               (loop-deps (cdr deps) dep-subst imp-syn-rev dep-syn-pool))
              ((not iface-entry)
               (let* ((baked-res (resolve-import-set iset '()))
                      (sm (cdr baked-res)))
                 (let ren-lp ((xs sm) (ds dep-subst))
                   (if (null? xs)
                       (loop-deps (cdr deps) ds imp-syn-rev dep-syn-pool)
                       (let ((en (car xs)))
                         (if (eq? (car en) (cdr en))
                             (ren-lp (cdr xs) ds)
                             (ren-lp (cdr xs) (cons (cons (cdr en) (car en)) ds))))))))
              (else
               (let* ((iface (cdr iface-entry))
                      (dep-exports (lib-iface-assoc iface 'exports '()))
                      (dep-syn-forms (lib-iface-assoc iface 'exported-syntax-forms '()))
                      (res (resolve-import-set-with-ifaces iset iface-map))
                      (sym-map (cdr res)))
                 (let mloop ((sm sym-map) (ds dep-subst) (isr imp-syn-rev))
                   (if (null? sm)
                       (loop-deps (cdr deps) ds isr (append dep-syn-forms dep-syn-pool))
                       (let* ((en (car sm))
                              (exp-name (car en))
                              (loc-name (cdr en))
                              (ea (assq exp-name dep-exports)))
                         (if (not ea)
                             (mloop (cdr sm) ds isr)
                             (let ((target (cdr ea)))
                               (if (and (pair? target) (eq? (car target) '%syntax-export))
                                   (let* ((orig-syn (cdr target))
                                          (sf (lib-find-syntax-form orig-syn dep-syn-forms))
                                          (isr1 (if sf (cons sf isr) isr))
                                          (isr2 (if (eq? loc-name orig-syn)
                                                    isr1
                                                    (cons (lib-syntax-alias-wrapper loc-name orig-syn) isr1))))
                                     (mloop (cdr sm) (cons (cons loc-name target) ds) isr2))
                                   (mloop (cdr sm) (cons (cons loc-name target) ds) isr)))))))))))))))

(define (desugar-main-with-ifaces root-forms iface-map)
  (let* ((expanded (expand-includes-in-forms (expand-cond-expands-in-forms root-forms)))
         (syn-seen-box (cons '() '())))
    (let loop ((fs expanded) (out-rev '()))
      (if (null? fs)
          (reverse out-rev)
          (let* ((f (car fs))
                 (clean (strip-source-loc f)))
            (if (not (import-form? clean))
                (loop (cdr fs) (cons f out-rev))
                (let loop-isets ((isets (cdr clean)) (rem-rev '()) (acc out-rev))
                  (if (null? isets)
                      (let ((final-acc (if (null? rem-rev)
                                           acc
                                           (cons (cons 'import (reverse rem-rev)) acc))))
                        (loop (cdr fs) final-acc))
                      (let* ((iset (car isets))
                             (lib-name (import-set->lib-name iset))
                             (iface-entry (assoc lib-name iface-map)))
                        (if (not iface-entry)
                            (loop-isets (cdr isets) (cons iset rem-rev) acc)
                            (let* ((iface (cdr iface-entry))
                                   (exports (lib-iface-assoc iface 'exports '()))
                                   (syn-forms (lib-iface-assoc iface 'exported-syntax-forms '()))
                                   (res (resolve-import-set-with-ifaces iset iface-map))
                                   (sym-map (cdr res)))
                              (let mloop ((sm sym-map) (a acc))
                                (if (null? sm)
                                    (loop-isets (cdr isets) rem-rev a)
                                    (let* ((en (car sm))
                                           (exp-name (car en))
                                           (loc-name (cdr en))
                                           (ea (assq exp-name exports)))
                                      (if (not ea)
                                          (mloop (cdr sm) a)
                                          (let ((target (cdr ea)))
                                            (if (and (pair? target) (eq? (car target) '%syntax-export))
                                                (let* ((orig-syn (cdr target))
                                                       (sf (lib-find-syntax-form orig-syn syn-forms))
                                                       (a1 (if (and sf (not (memq orig-syn (car syn-seen-box))))
                                                               (begin
                                                                 (set-car! syn-seen-box (cons orig-syn (car syn-seen-box)))
                                                                 (cons sf a))
                                                               a))
                                                       (a2 (if (eq? loc-name orig-syn)
                                                               a1
                                                               (cons (lib-syntax-alias-wrapper loc-name orig-syn) a1))))
                                                  (mloop (cdr sm) a2))
                                                (mloop (cdr sm) (cons (list 'define loc-name target) a)))))))))))))))))))
