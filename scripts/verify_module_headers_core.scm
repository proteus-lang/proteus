;;; =======================================================================
;;; Proteus Static Module Header Export Checker Core
;;; (scripts/verify_module_headers_core.scm)
;;; Conforms to Issue #1310 and DSN-33 Architecture Specification.
;;; Zero-dependency R7RS / Proteus Scheme implementation (Layer-0 kernel
;;; stdlib only). Enforces CWE-22 path validation, CWE-400/674 depth and
;;; form caps, and CWE-710 SSOT header export hygiene.
;;; Must conform strictly to Proteus self-hosting AOT subset rules:
;;;   - zero set!, zero letrec, binary +/*/append only, 1/2-arg - only
;;;   - no dotted variadics, no first-class car/cdr, zero Gauche runtime deps
;;;     (AOT/Proteus uses the empty else branch; Gauche fallback imports R7RS
;;;     scheme.base/scheme.file via cond-expand)
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file))
  (else))

;;; -----------------------------------------------------------------------
;;; §1. Constants & Core Builtin Allowlist (CWE-400 / CWE-674)
;;; -----------------------------------------------------------------------

(define *vmh-max-depth* 1024)
(define *vmh-max-forms* 200000)
(define *vmh-hash-size* 4096)
(define *vmh-hash-mod* 1048573)

;; Core special forms, syntax markers, and backend/runtime tags declared in
;; src/core/module_header.scm that have no top-level (define ...) form.
(define *vmh-core-builtin-exports*
  '(quote quasiquote unquote unquote-splicing
    vector bytevector
    ... _
    guard cons
    lambda let let* letrec if begin set! define
    %program entry %declare-extern-identifiers
    L_x86_64 L_aarch64 L_c
    proteus_fn_num_bitwise_and proteus_fn_num_bitwise_ior proteus_fn_num_bitwise_xor proteus_fn_num_arithmetic_shift
    sys-bench-passes? %file-input-port define-value-repr))

;; Special forms skipped as free references during AST reference collection.
(define *vmh-syntax-keywords*
  '(quote quasiquote unquote unquote-splicing
    lambda case-lambda let let* letrec letrec* let-values let*-values
    if cond case and or when unless begin do delay delay-force
    define define-syntax define-macro define-record-type define-values
    define-language define-pass define-value-repr define-mem-check
    define-attopass define-attopass-suite define/total define-theorem
    set! guard parameterize syntax-rules syntax-error
    cond-expand include include-ci import export declare
    define-library library
    %declare-extern-identifiers !gc !module !module-name !import-sbi
    !allow-extern !disable-pass !enable-pass
    else => _ ...))

;;; -----------------------------------------------------------------------
;;; §2. Path Security (CWE-22) & Small Utilities
;;; -----------------------------------------------------------------------

(define (%vmh-string-has-nul? s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((= (bytevector-u8-ref bv i) 0) #t)
        (else (loop (+ i 1)))))))

(define (%vmh-has-dotdot-segment? s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0) (seg-start 0))
      (if (= i n)
          (and (= (- i seg-start) 2)
               (= (bytevector-u8-ref bv seg-start) 46)
               (= (bytevector-u8-ref bv (+ seg-start 1)) 46))
          (let ((b (bytevector-u8-ref bv i)))
            (if (= b 47) ; '/'
                (if (and (= (- i seg-start) 2)
                         (= (bytevector-u8-ref bv seg-start) 46)
                         (= (bytevector-u8-ref bv (+ seg-start 1)) 46))
                    #t
                    (loop (+ i 1) (+ i 1)))
                (loop (+ i 1) seg-start)))))))

(define (%vmh-safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (not (%vmh-string-has-nul? path))
       (not (%vmh-has-dotdot-segment? path))))

(define (%vmh-append-list a b)
  (if (null? a)
      b
      (cons (car a) (%vmh-append-list (cdr a) b))))

(define (%vmh-rev-append xs acc)
  (if (null? xs)
      acc
      (%vmh-rev-append (cdr xs) (cons (car xs) acc))))

(define (%vmh-proper-list? x)
  (let loop ((cur x) (steps 0))
    (cond
      ((null? cur) #t)
      ((> steps *vmh-max-forms*) #f)
      ((pair? cur) (loop (cdr cur) (+ steps 1)))
      (else #f))))

(define (%vmh-sym-kebab-keep-case sym)
  (let* ((bv (string->utf8 (symbol->string sym)))
         (n (bytevector-length bv))
         (out (make-bytevector n 0)))
    (let loop ((i 0))
      (if (< i n)
          (let ((b (bytevector-u8-ref bv i)))
            (bytevector-u8-set! out i (if (= b 95) 45 b))
            (loop (+ i 1)))
          (utf8->string out)))))

(define (%vmh-sym-kebab-lower sym)
  (let* ((bv (string->utf8 (symbol->string sym)))
         (n (bytevector-length bv))
         (out (make-bytevector n 0)))
    (let loop ((i 0))
      (if (< i n)
          (let ((b (bytevector-u8-ref bv i)))
            (cond
              ((= b 95) (bytevector-u8-set! out i 45)) ; '_' -> '-'
              ((and (>= b 65) (<= b 90)) (bytevector-u8-set! out i (+ b 32)))
              (else (bytevector-u8-set! out i b)))
            (loop (+ i 1)))
          (utf8->string out)))))

(define (%vmh-string<? a b)
  (let* ((ba (string->utf8 a))
         (bb (string->utf8 b))
         (na (bytevector-length ba))
         (nb (bytevector-length bb))
         (n (if (< na nb) na nb)))
    (let loop ((i 0))
      (if (< i n)
          (let ((ca (bytevector-u8-ref ba i))
                (cb (bytevector-u8-ref bb i)))
            (cond
              ((< ca cb) #t)
              ((> ca cb) #f)
              (else (loop (+ i 1)))))
          (< na nb)))))

(define (%vmh-split-list xs)
  (let loop ((cur xs) (a '()) (b '()) (flip? #f))
    (if (null? cur)
        (cons a b)
        (if flip?
            (loop (cdr cur) a (cons (car cur) b) #f)
            (loop (cdr cur) (cons (car cur) a) b #t)))))

(define (%vmh-merge-syms a b)
  (let loop ((xs a) (ys b) (rev-acc '()))
    (cond
      ((null? xs) (%vmh-rev-append rev-acc ys))
      ((null? ys) (%vmh-rev-append rev-acc xs))
      ((%vmh-string<? (symbol->string (car xs)) (symbol->string (car ys)))
       (loop (cdr xs) ys (cons (car xs) rev-acc)))
      (else
       (loop xs (cdr ys) (cons (car ys) rev-acc))))))

(define (%vmh-sort-syms syms)
  (if (or (null? syms) (null? (cdr syms)))
      syms
      (let ((halves (%vmh-split-list syms)))
        (%vmh-merge-syms (%vmh-sort-syms (car halves))
                         (%vmh-sort-syms (cdr halves))))))

;;; -----------------------------------------------------------------------
;;; §3. Fixed-Bucket Hash Table (1024 Buckets, Zero-Bignum Hash)
;;; -----------------------------------------------------------------------

(define (%vmh-make-ht)
  (make-vector *vmh-hash-size* '()))

(define (%vmh-sym-hash sym)
  (let* ((s (symbol->string sym))
         (n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (< i n)
          (loop (+ i 1)
                (bitwise-and (+ (+ (arithmetic-shift h 5) h)
                                (char->integer (string-ref s i)))
                             4095))
          (bitwise-and h 4095)))))

(define (%vmh-ht-has? ht sym)
  (let ((bucket (vector-ref ht (%vmh-sym-hash sym))))
    (if (assq sym bucket) #t #f)))

(define (%vmh-ht-get ht sym default)
  (let ((entry (assq sym (vector-ref ht (%vmh-sym-hash sym)))))
    (if entry (cdr entry) default)))

(define (%vmh-ht-put! ht sym val)
  (let* ((idx (%vmh-sym-hash sym))
         (bucket (vector-ref ht idx))
         (entry (assq sym bucket)))
    (if entry
        (set-cdr! entry val)
        (vector-set! ht idx (cons (cons sym val) bucket)))))

(define (%vmh-ht-put-once! ht sym val)
  (let* ((idx (%vmh-sym-hash sym))
         (bucket (vector-ref ht idx))
         (entry (assq sym bucket)))
    (if entry
        #f
        (begin
          (vector-set! ht idx (cons (cons sym val) bucket))
          #t))))

(define (%vmh-ht-keys ht)
  (let loop ((i 0) (acc '()))
    (if (< i *vmh-hash-size*)
        (let bloop ((b (vector-ref ht i)) (a acc))
          (if (null? b)
              (loop (+ i 1) a)
              (bloop (cdr b) (cons (car (car b)) a))))
        acc)))

(define (%vmh-ht-populate-list! ht syms val)
  (let loop ((xs syms))
    (if (pair? xs)
        (begin
          (%vmh-ht-put! ht (car xs) val)
          (loop (cdr xs))))))

(define (%vmh-make-keyword-ht)
  (let ((ht (%vmh-make-ht)))
    (%vmh-ht-populate-list! ht *vmh-syntax-keywords* #t)
    ht))

(define (%vmh-make-builtin-ht)
  (let ((ht (%vmh-make-ht)))
    (%vmh-ht-populate-list! ht *vmh-core-builtin-exports* #t)
    ht))

;;; -----------------------------------------------------------------------
;;; §4. Diagnostics (error[SAST-SELFHOST-007-EXPORT] / CWE-710)
;;; -----------------------------------------------------------------------

(define (%vmh-make-err kind loc sym msg)
  (vector 'vmh-err kind loc sym msg))

(define (%vmh-err-kind e) (vector-ref e 1))
(define (%vmh-err-loc e) (vector-ref e 2))
(define (%vmh-err-sym e) (vector-ref e 3))
(define (%vmh-err-msg e) (vector-ref e 4))

(define (vmh-format-error err)
  (let ((sym (%vmh-err-sym err)))
    (string-append
      (%vmh-err-loc err)
      ": error[SAST-SELFHOST-007-EXPORT]: "
      (%vmh-err-msg err)
      (if (symbol? sym)
          (string-append " `" (symbol->string sym) "`")
          "")
      " [CWE-710]")))

;;; -----------------------------------------------------------------------
;;; §5. Safe S-Expression File Reader (CWE-22 / CWE-400)
;;; -----------------------------------------------------------------------

(define (%vmh-read-forms path)
  (cond
    ((not (%vmh-safe-path? path))
     (cons #f (list (%vmh-make-err 'unsafe-path path #f
                                   "invalid or unsafe file path (CWE-22)"))))
    ((not (file-exists? path))
     (cons #f (list (%vmh-make-err 'missing-file path #f
                                   "file not found"))))
    (else
     (let ((port-box (cons #f '())))
       (guard (ex
               (else
                (let ((p (car port-box)))
                  (if p (close-input-port p)))
                (cons #f (list (%vmh-make-err 'read-error path #f
                                              "failed to read S-expressions from file")))))
         (let ((p (open-input-file path)))
           (set-car! port-box p)
           (let loop ((acc '()) (count 0))
             (if (> count *vmh-max-forms*)
                 (begin
                   (close-input-port p)
                   (cons #f (list (%vmh-make-err 'form-limit path #f
                                                 "exceeded maximum S-expression form limit (CWE-400)"))))
                 (let ((form (read p)))
                   (if (eof-object? form)
                       (begin
                         (close-input-port p)
                         (cons #t (reverse acc)))
                       (loop (cons form acc) (+ count 1))))))))))))

;;; -----------------------------------------------------------------------
;;; §6. Header Export Collector
;;; -----------------------------------------------------------------------

(define (%vmh-collect-header-form form path exports-ht dups-box)
  (if (and (pair? form) (symbol? (car form)))
      (let ((head (car form)))
        (cond
          ((eq? head '%declare-extern-identifiers)
           (let loop ((xs (cdr form)))
             (if (pair? xs)
                 (let ((item (car xs)))
                   (if (symbol? item)
                       (if (not (%vmh-ht-put-once! exports-ht item path))
                           (set-car! dups-box
                                     (cons (%vmh-make-err 'dup-within-header path item
                                                          "duplicate export within module header")
                                           (car dups-box)))))
                   (loop (cdr xs))))))
          ((or (eq? head 'define-syntax) (eq? head 'define-macro))
           (if (and (pair? (cdr form)) (symbol? (car (cdr form))))
               (let ((mname (car (cdr form))))
                 (if (not (%vmh-ht-put-once! exports-ht mname path))
                     (set-car! dups-box
                               (cons (%vmh-make-err 'dup-within-header path mname
                                                    "duplicate macro export within module header")
                                     (car dups-box)))))))
          ((eq? head 'begin)
           (let loop ((xs (cdr form)))
             (if (pair? xs)
                 (begin
                   (%vmh-collect-header-form (car xs) path exports-ht dups-box)
                   (loop (cdr xs))))))
          (else #f)))))

(define (%vmh-load-header path)
  (let ((res (%vmh-read-forms path)))
    (if (not (car res))
        (vector 'hdr path (%vmh-make-ht) (cdr res))
        (let ((ht (%vmh-make-ht))
              (dups-box (cons '() '())))
          (let loop ((forms (cdr res)))
            (if (pair? forms)
                (begin
                  (%vmh-collect-header-form (car forms) path ht dups-box)
                  (loop (cdr forms)))))
          (vector 'hdr path ht (reverse (car dups-box)))))))

(define (%vmh-hdr-path h) (vector-ref h 1))
(define (%vmh-hdr-exports h) (vector-ref h 2))
(define (%vmh-hdr-errs h) (vector-ref h 3))

;;; -----------------------------------------------------------------------
;;; §7. Top-Level Definition Collector (incl. define-language / record)
;;; -----------------------------------------------------------------------

(define (%vmh-cond-expand-has-gauche? req)
  (cond
    ((eq? req 'gauche) #t)
    ((and (pair? req) (eq? (car req) 'and))
     (let loop ((xs (cdr req)))
       (cond
         ((null? xs) #f)
         ((%vmh-cond-expand-has-gauche? (car xs)) #t)
         (else (loop (cdr xs))))))
    (else #f)))

(define (%vmh-register-define-language! name defs-ht)
  (let ((s (symbol->string name)))
    (%vmh-ht-put! defs-ht name #t)
    (%vmh-ht-put! defs-ht (string->symbol (string-append s "?")) #t)
    (%vmh-ht-put! defs-ht (string->symbol (string-append "__lang_" s)) #t)
    (%vmh-ht-put! defs-ht (string->symbol (string-append "parse-" s)) #t)
    (%vmh-ht-put! defs-ht (string->symbol (string-append "unparse-" s)) #t)
    (%vmh-ht-put! defs-ht
                  (string->symbol (string-append "verify-" (%vmh-sym-kebab-lower name) "?"))
                  #t)
    (%vmh-ht-put! defs-ht
                  (string->symbol (string-append "verify-" (%vmh-sym-kebab-keep-case name) "?"))
                  #t)))

(define (%vmh-register-record-fields! fields defs-ht)
  (let loop ((fs fields))
    (if (pair? fs)
        (let ((f (car fs)))
          (if (pair? f)
              (let ((r1 (cdr f)))
                (if (and (pair? r1) (symbol? (car r1)))
                    (begin
                      (%vmh-ht-put! defs-ht (car r1) #t)
                      (let ((r2 (cdr r1)))
                        (if (and (pair? r2) (symbol? (car r2)))
                            (%vmh-ht-put! defs-ht (car r2) #t)))))))
          (loop (cdr fs))))))

(define (%vmh-collect-defs-form form defs-ht macros-ht all-branches? depth)
  (if (and (<= depth *vmh-max-depth*) (pair? form) (symbol? (car form)))
      (let ((head (car form))
            (rest (cdr form)))
        (cond
          ((or (eq? head 'define) (eq? head 'define/total))
           (if (pair? rest)
               (let ((sig (car rest)))
                 (cond
                   ((symbol? sig) (%vmh-ht-put! defs-ht sig #t))
                   ((and (pair? sig) (symbol? (car sig)))
                    (%vmh-ht-put! defs-ht (car sig) #t))))))
          ((or (eq? head 'define-syntax) (eq? head 'define-macro))
           (if (and (pair? rest) (symbol? (car rest)))
               (begin
                 (%vmh-ht-put! defs-ht (car rest) #t)
                 (%vmh-ht-put! macros-ht (car rest) #t))))
          ((eq? head 'define-values)
           (if (pair? rest)
               (let loop ((vs (car rest)))
                 (if (pair? vs)
                     (begin
                       (if (symbol? (car vs)) (%vmh-ht-put! defs-ht (car vs) #t))
                       (loop (cdr vs)))
                     (if (symbol? vs) (%vmh-ht-put! defs-ht vs #t))))))
          ((eq? head 'define-language)
           (if (and (pair? rest) (symbol? (car rest)))
               (%vmh-register-define-language! (car rest) defs-ht)))
          ((or (eq? head 'define-pass)
               (eq? head 'define-value-repr)
               (eq? head 'define-mem-check)
               (eq? head 'define-theorem))
           (if (and (pair? rest) (symbol? (car rest)))
               (%vmh-ht-put! defs-ht (car rest) #t)))
          ((or (eq? head 'define-attopass) (eq? head 'define-attopass-suite))
           (if (and (pair? rest) (symbol? (car rest)))
               (%vmh-ht-put! defs-ht (car rest) #t)))
          ((eq? head 'define-record-type)
           (if (and (pair? rest) (symbol? (car rest)))
               (begin
                 (%vmh-ht-put! defs-ht (car rest) #t)
                 (let ((r1 (cdr rest)))
                   (if (and (pair? r1) (pair? (car r1)) (symbol? (car (car r1))))
                       (%vmh-ht-put! defs-ht (car (car r1)) #t))
                   (if (pair? r1)
                       (let ((r2 (cdr r1)))
                         (if (and (pair? r2) (symbol? (car r2)))
                             (%vmh-ht-put! defs-ht (car r2) #t))
                         (if (pair? r2)
                             (%vmh-register-record-fields! (cdr r2) defs-ht))))))))
          ((eq? head 'begin)
           (let loop ((xs rest))
             (if (pair? xs)
                 (begin
                   (%vmh-collect-defs-form (car xs) defs-ht macros-ht all-branches? (+ depth 1))
                   (loop (cdr xs))))))
          ((eq? head 'cond-expand)
           (let loop ((clauses rest))
             (if (pair? clauses)
                 (let ((cl (car clauses)))
                   (if (pair? cl)
                       (let ((req (car cl)))
                         (if (or all-branches?
                                 (not (%vmh-cond-expand-has-gauche? req)))
                             (let bloop ((bs (cdr cl)))
                               (if (pair? bs)
                                   (begin
                                     (%vmh-collect-defs-form (car bs) defs-ht macros-ht all-branches? (+ depth 1))
                                     (bloop (cdr bs))))))))
                   (loop (cdr clauses))))))
          (else #f)))))

;;; -----------------------------------------------------------------------
;;; §8. Free-Reference Collector (with Local Binding & Quasiquote Tracking)
;;; -----------------------------------------------------------------------

(define (%vmh-formals-syms formals)
  (cond
    ((symbol? formals) (list formals))
    ((pair? formals)
     (let ((h (car formals)))
       (if (symbol? h)
           (cons h (%vmh-formals-syms (cdr formals)))
           (%vmh-formals-syms (cdr formals)))))
    (else '())))

(define (%vmh-bind-syms syms env)
  (if (null? syms)
      env
      (cons (car syms) (%vmh-bind-syms (cdr syms) env))))

(define (%vmh-bound? sym env)
  (if (memq sym env) #t #f))

(define (%vmh-internal-def-syms body)
  (let loop ((xs body) (acc '()))
    (if (pair? xs)
        (let ((f (car xs)))
          (if (and (pair? f) (symbol? (car f)))
              (let ((h (car f)))
                (cond
                  ((or (eq? h 'define) (eq? h 'define/total))
                   (if (pair? (cdr f))
                       (let ((sig (car (cdr f))))
                         (cond
                           ((symbol? sig) (loop (cdr xs) (cons sig acc)))
                           ((and (pair? sig) (symbol? (car sig)))
                            (loop (cdr xs) (cons (car sig) acc)))
                           (else (loop (cdr xs) acc))))
                       (loop (cdr xs) acc)))
                  ((or (eq? h 'define-syntax) (eq? h 'define-macro))
                   (if (and (pair? (cdr f)) (symbol? (car (cdr f))))
                       (loop (cdr xs) (cons (car (cdr f)) acc))
                       (loop (cdr xs) acc)))
                  ((eq? h 'define-values)
                   (if (pair? (cdr f))
                       (loop (cdr xs) (%vmh-append-list (%vmh-formals-syms (car (cdr f))) acc))
                       (loop (cdr xs) acc)))
                  ((eq? h 'begin)
                   (loop (cdr xs) (%vmh-append-list (%vmh-internal-def-syms (cdr f)) acc)))
                  (else acc)))
              acc))
        acc)))

(define (%vmh-pat-syms pat acc)
  (cond
    ((symbol? pat)
     (if (or (eq? pat '...) (eq? pat '_) (eq? pat 'unquote))
         acc
         (cons pat acc)))
    ((pair? pat)
     (if (eq? (car pat) 'unquote)
         (if (and (pair? (cdr pat)) (symbol? (car (cdr pat))))
             (cons (car (cdr pat)) acc)
             acc)
         (%vmh-pat-syms (car pat) (%vmh-pat-syms (cdr pat) acc))))
    (else acc)))

(define (%vmh-walk-qq expr env val-ht all-ht kw-ht macros-ht qq-depth depth)
  (if (and (<= depth *vmh-max-depth*) (pair? expr))
      (let ((head (car expr)))
        (cond
          ((eq? head 'quasiquote)
           (if (pair? (cdr expr))
               (%vmh-walk-qq (car (cdr expr)) env val-ht all-ht kw-ht macros-ht
                             (+ qq-depth 1) (+ depth 1))))
          ((or (eq? head 'unquote) (eq? head 'unquote-splicing))
           (if (pair? (cdr expr))
               (if (= qq-depth 1)
                   (%vmh-walk-expr (car (cdr expr)) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                   (%vmh-walk-qq (car (cdr expr)) env val-ht all-ht kw-ht macros-ht
                                 (- qq-depth 1) (+ depth 1)))))
          (else
           (begin
             (%vmh-walk-qq head env val-ht all-ht kw-ht macros-ht qq-depth (+ depth 1))
             (%vmh-walk-qq (cdr expr) env val-ht all-ht kw-ht macros-ht qq-depth (+ depth 1))))))))

(define (%vmh-walk-list xs env val-ht all-ht kw-ht macros-ht depth)
  (let loop ((cur xs))
    (if (pair? cur)
        (begin
          (%vmh-walk-expr (car cur) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
          (loop (cdr cur))))))

(define (%vmh-walk-body body env val-ht all-ht kw-ht macros-ht depth)
  (let* ((idefs (%vmh-internal-def-syms body))
         (env2 (%vmh-bind-syms idefs env)))
    (%vmh-walk-list body env2 val-ht all-ht kw-ht macros-ht depth)))

(define (%vmh-record-ref! sym in-call? env val-ht all-ht kw-ht macros-ht)
  (if (and (symbol? sym)
           (not (%vmh-bound? sym env))
           (not (%vmh-ht-has? kw-ht sym)))
      (begin
        (if (not (and in-call? (%vmh-ht-has? macros-ht sym)))
            (%vmh-ht-put! all-ht sym #t))
        (if (not in-call?)
            (%vmh-ht-put! val-ht sym #t)))))

(define (%vmh-walk-let-bindings bindings env val-ht all-ht kw-ht macros-ht seq? rec? depth)
  (if seq?
      (let loop ((bs bindings) (cur-env env))
        (if (pair? bs)
            (let ((b (car bs)))
              (if (and (pair? b) (symbol? (car b)) (pair? (cdr b)))
                  (begin
                    (%vmh-walk-expr (car (cdr b)) cur-env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                    (loop (cdr bs) (cons (car b) cur-env)))
                  (loop (cdr bs) cur-env)))
            cur-env))
      (let* ((names (let nloop ((bs bindings) (acc '()))
                      (if (pair? bs)
                          (let ((b (car bs)))
                            (if (and (pair? b) (symbol? (car b)))
                                (nloop (cdr bs) (cons (car b) acc))
                                (nloop (cdr bs) acc)))
                          acc)))
             (new-env (%vmh-bind-syms names env))
             (init-env (if rec? new-env env)))
        (let iloop ((bs bindings))
          (if (pair? bs)
              (let ((b (car bs)))
                (if (and (pair? b) (pair? (cdr b)))
                    (%vmh-walk-expr (car (cdr b)) init-env val-ht all-ht kw-ht macros-ht #f (+ depth 1)))
                (iloop (cdr bs)))))
        new-env)))

(define (%vmh-walk-let-values bindings env val-ht all-ht kw-ht macros-ht seq? depth)
  (if seq?
      (let loop ((bs bindings) (cur-env env))
        (if (pair? bs)
            (let ((b (car bs)))
              (if (and (pair? b) (pair? (cdr b)))
                  (begin
                    (%vmh-walk-expr (car (cdr b)) cur-env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                    (loop (cdr bs) (%vmh-bind-syms (%vmh-formals-syms (car b)) cur-env)))
                  (loop (cdr bs) cur-env)))
            cur-env))
      (let loop ((bs bindings) (acc-names '()))
        (if (pair? bs)
            (let ((b (car bs)))
              (if (and (pair? b) (pair? (cdr b)))
                  (begin
                    (%vmh-walk-expr (car (cdr b)) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                    (loop (cdr bs) (%vmh-append-list (%vmh-formals-syms (car b)) acc-names)))
                  (loop (cdr bs) acc-names)))
            (%vmh-bind-syms acc-names env)))))

(define (%vmh-walk-cond-clauses clauses env val-ht all-ht kw-ht macros-ht depth)
  (let loop ((cs clauses))
    (if (pair? cs)
        (let ((cl (car cs)))
          (if (pair? cl)
              (let ((test (car cl))
                    (body (cdr cl)))
                (if (not (eq? test 'else))
                    (%vmh-walk-expr test env val-ht all-ht kw-ht macros-ht #f (+ depth 1)))
                (if (and (pair? body) (eq? (car body) '=>) (pair? (cdr body)))
                    (%vmh-walk-expr (car (cdr body)) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                    (%vmh-walk-list body env val-ht all-ht kw-ht macros-ht depth))))
          (loop (cdr cs))))))

(define (%vmh-walk-expr expr env val-ht all-ht kw-ht macros-ht in-call? depth)
  (cond
    ((> depth *vmh-max-depth*) #f)
    ((symbol? expr)
     (%vmh-record-ref! expr in-call? env val-ht all-ht kw-ht macros-ht))
    ((not (pair? expr)) #f)
    (else
     (let ((head (car expr))
           (rest (cdr expr)))
       (if (symbol? head)
           (cond
             ((or (eq? head 'quote)
                  (eq? head 'define-syntax)
                  (eq? head 'define-macro)
                  (eq? head 'syntax-rules)
                  (eq? head 'define-language)
                  (eq? head 'define-value-repr)
                  (eq? head 'define-mem-check)
                  (eq? head 'define-record-type)
                  (eq? head 'define-attopass)
                  (eq? head 'define-attopass-suite)
                  (eq? head 'define-theorem)
                  (eq? head '%declare-extern-identifiers)
                  (eq? head 'declare)
                  (eq? head 'import)
                  (eq? head 'export)
                  (eq? head 'include)
                  (eq? head 'include-ci)
                  (eq? head '!gc)
                  (eq? head '!module)
                  (eq? head '!module-name)
                  (eq? head '!import-sbi)
                  (eq? head '!allow-extern)
                  (eq? head '!disable-pass)
                  (eq? head '!enable-pass))
              #f)
             ((eq? head 'quasiquote)
              (if (pair? rest)
                  (%vmh-walk-qq (car rest) env val-ht all-ht kw-ht macros-ht 1 (+ depth 1))))
             ((eq? head 'define-pass)
              #f)
             ((or (eq? head 'define) (eq? head 'define/total))
              (if (pair? rest)
                  (let ((sig (car rest))
                        (body (cdr rest)))
                    (cond
                      ((symbol? sig)
                       (%vmh-walk-list body env val-ht all-ht kw-ht macros-ht depth))
                      ((pair? sig)
                       (let ((env2 (%vmh-bind-syms (%vmh-formals-syms (cdr sig)) env)))
                         (%vmh-walk-body body env2 val-ht all-ht kw-ht macros-ht depth)))))))
             ((eq? head 'define-values)
              (if (and (pair? rest) (pair? (cdr rest)))
                  (%vmh-walk-list (cdr rest) env val-ht all-ht kw-ht macros-ht depth)))
             ((eq? head 'lambda)
              (if (pair? rest)
                  (let ((env2 (%vmh-bind-syms (%vmh-formals-syms (car rest)) env)))
                    (%vmh-walk-body (cdr rest) env2 val-ht all-ht kw-ht macros-ht depth))))
             ((eq? head 'case-lambda)
              (let loop ((clauses rest))
                (if (pair? clauses)
                    (let ((cl (car clauses)))
                      (if (pair? cl)
                          (let ((env2 (%vmh-bind-syms (%vmh-formals-syms (car cl)) env)))
                            (%vmh-walk-body (cdr cl) env2 val-ht all-ht kw-ht macros-ht (+ depth 1))))
                      (loop (cdr clauses))))))
             ((eq? head 'let)
              (if (pair? rest)
                  (if (symbol? (car rest))
                      ;; Named let: (let name ((v init) ...) body ...)
                      (let ((lname (car rest))
                            (r1 (cdr rest)))
                        (if (pair? r1)
                            (let* ((env-n (cons lname env))
                                   (env2 (%vmh-walk-let-bindings (car r1) env-n val-ht all-ht kw-ht macros-ht #f #f (+ depth 1))))
                              (%vmh-walk-body (cdr r1) env2 val-ht all-ht kw-ht macros-ht depth))))
                      (let ((env2 (%vmh-walk-let-bindings (car rest) env val-ht all-ht kw-ht macros-ht #f #f (+ depth 1))))
                        (%vmh-walk-body (cdr rest) env2 val-ht all-ht kw-ht macros-ht depth)))))
             ((eq? head 'let*)
              (if (pair? rest)
                  (let ((env2 (%vmh-walk-let-bindings (car rest) env val-ht all-ht kw-ht macros-ht #t #f (+ depth 1))))
                    (%vmh-walk-body (cdr rest) env2 val-ht all-ht kw-ht macros-ht depth))))
             ((or (eq? head 'letrec) (eq? head 'letrec*))
              (if (pair? rest)
                  (let ((env2 (%vmh-walk-let-bindings (car rest) env val-ht all-ht kw-ht macros-ht (eq? head 'letrec*) #t (+ depth 1))))
                    (%vmh-walk-body (cdr rest) env2 val-ht all-ht kw-ht macros-ht depth))))
             ((or (eq? head 'let-values) (eq? head 'let*-values))
              (if (pair? rest)
                  (let ((env2 (%vmh-walk-let-values (car rest) env val-ht all-ht kw-ht macros-ht (eq? head 'let*-values) (+ depth 1))))
                    (%vmh-walk-body (cdr rest) env2 val-ht all-ht kw-ht macros-ht depth))))
             ((eq? head 'set!)
              (if (pair? rest)
                  (begin
                    (%vmh-record-ref! (car rest) #f env val-ht all-ht kw-ht macros-ht)
                    (%vmh-walk-list (cdr rest) env val-ht all-ht kw-ht macros-ht depth))))
             ((eq? head 'cond)
              (%vmh-walk-cond-clauses rest env val-ht all-ht kw-ht macros-ht depth))
             ((eq? head 'case)
              (if (pair? rest)
                  (begin
                    (%vmh-walk-expr (car rest) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                    (let cloop ((cs (cdr rest)))
                      (if (pair? cs)
                          (let ((cl (car cs)))
                            (if (pair? cl)
                                (let ((body (cdr cl)))
                                  (if (and (pair? body) (eq? (car body) '=>) (pair? (cdr body)))
                                      (%vmh-walk-expr (car (cdr body)) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                                      (%vmh-walk-list body env val-ht all-ht kw-ht macros-ht depth))))
                            (cloop (cdr cs))))))))
             ((eq? head 'guard)
              (if (pair? rest)
                  (let ((gspec (car rest))
                        (body (cdr rest)))
                    (%vmh-walk-list body env val-ht all-ht kw-ht macros-ht depth)
                    (if (and (pair? gspec) (symbol? (car gspec)))
                        (%vmh-walk-cond-clauses (cdr gspec) (cons (car gspec) env)
                                                val-ht all-ht kw-ht macros-ht depth)))))
             ((eq? head 'do)
              (if (and (pair? rest) (pair? (cdr rest)))
                  (let* ((specs (car rest))
                         (exit-spec (car (cdr rest)))
                         (body (cdr (cdr rest)))
                         (names (let nloop ((ss specs) (acc '()))
                                  (if (pair? ss)
                                      (let ((s (car ss)))
                                        (if (and (pair? s) (symbol? (car s)))
                                            (nloop (cdr ss) (cons (car s) acc))
                                            (nloop (cdr ss) acc)))
                                      acc)))
                         (env2 (%vmh-bind-syms names env)))
                    (let sloop ((ss specs))
                      (if (pair? ss)
                          (let ((s (car ss)))
                            (if (and (pair? s) (pair? (cdr s)))
                                (begin
                                  (%vmh-walk-expr (car (cdr s)) env val-ht all-ht kw-ht macros-ht #f (+ depth 1))
                                  (if (pair? (cdr (cdr s)))
                                      (%vmh-walk-expr (car (cdr (cdr s))) env2 val-ht all-ht kw-ht macros-ht #f (+ depth 1)))))
                            (sloop (cdr ss)))))
                    (%vmh-walk-list exit-spec env2 val-ht all-ht kw-ht macros-ht depth)
                    (%vmh-walk-list body env2 val-ht all-ht kw-ht macros-ht depth))))
             ((eq? head 'parameterize)
              (if (pair? rest)
                  (begin
                    (let ploop ((bs (car rest)))
                      (if (pair? bs)
                          (begin
                            (if (pair? (car bs))
                                (%vmh-walk-list (car bs) env val-ht all-ht kw-ht macros-ht depth))
                            (ploop (cdr bs)))))
                    (%vmh-walk-body (cdr rest) env val-ht all-ht kw-ht macros-ht depth))))
             ((eq? head 'cond-expand)
              (let cloop ((cs rest))
                (if (pair? cs)
                    (let ((cl (car cs)))
                      (if (and (pair? cl)
                               (not (%vmh-cond-expand-has-gauche? (car cl))))
                          (%vmh-walk-list (cdr cl) env val-ht all-ht kw-ht macros-ht depth))
                      (cloop (cdr cs))))))
             ((or (eq? head 'begin)
                  (eq? head 'if)
                  (eq? head 'and)
                  (eq? head 'or)
                  (eq? head 'when)
                  (eq? head 'unless)
                  (eq? head 'delay)
                  (eq? head 'delay-force))
              (%vmh-walk-list rest env val-ht all-ht kw-ht macros-ht depth))
             (else
              (begin
                (%vmh-record-ref! head #t env val-ht all-ht kw-ht macros-ht)
                (%vmh-walk-list rest env val-ht all-ht kw-ht macros-ht depth))))
           (begin
             (%vmh-walk-expr head env val-ht all-ht kw-ht macros-ht #t (+ depth 1))
             (%vmh-walk-list rest env val-ht all-ht kw-ht macros-ht depth)))))))

;;; -----------------------------------------------------------------------
;;; §9. Manifest Parsing & 4 Fail-Closed Verification Checks
;;; -----------------------------------------------------------------------

(define (%vmh-find-section form key)
  (if (pair? form)
      (let loop ((xs (cdr form)))
        (cond
          ((null? xs) #f)
          ((and (pair? (car xs)) (eq? (car (car xs)) key)) (cdr (car xs)))
          (else (loop (cdr xs)))))
      #f))

(define (%vmh-read-file-cached path cache-ht errs-box)
  (let ((hit (%vmh-ht-get cache-ht (string->symbol path) #f)))
    (if hit
        hit
        (let ((res (%vmh-read-forms path)))
          (if (not (car res))
              (begin
                (set-car! errs-box (%vmh-rev-append (reverse (cdr res)) (car errs-box)))
                (let ((empty '()))
                  (%vmh-ht-put! cache-ht (string->symbol path) empty)
                  empty))
              (begin
                (%vmh-ht-put! cache-ht (string->symbol path) (cdr res))
                (cdr res)))))))

(define (%vmh-collect-modules-data mod-specs cache-ht kw-ht macros-ht stdlib-defs-ht errs-box)
  ;; Returns list of (mod-name defs-ht val-ht all-ht)
  (let loop ((ms mod-specs) (acc '()))
    (if (null? ms)
        (reverse acc)
        (let ((m (car ms)))
          (if (and (pair? m) (eq? (car m) 'module) (pair? (cdr m)) (pair? (cdr (cdr m))))
              (let* ((mname (car (cdr m)))
                     (files (car (cdr (cdr m))))
                     (defs-ht (%vmh-make-ht))
                     (val-ht (%vmh-make-ht))
                     (all-ht (%vmh-make-ht)))
                ;; Pass 1: collect all definitions in this module
                (let floop1 ((fs files))
                  (if (pair? fs)
                      (let ((forms (%vmh-read-file-cached (car fs) cache-ht errs-box)))
                        (let rloop1 ((rs forms))
                          (if (pair? rs)
                              (begin
                                (%vmh-collect-defs-form (car rs) defs-ht macros-ht #f 0)
                                (rloop1 (cdr rs)))))
                        (floop1 (cdr fs)))))
                ;; Pass 2: collect all free references in this module
                (let floop2 ((fs files))
                  (if (pair? fs)
                      (let ((forms (%vmh-read-file-cached (car fs) cache-ht errs-box)))
                        (let rloop2 ((rs forms))
                          (if (pair? rs)
                              (begin
                                (%vmh-walk-expr (car rs) '() val-ht all-ht kw-ht macros-ht #f 0)
                                (rloop2 (cdr rs)))))
                        (floop2 (cdr fs)))))
                (loop (cdr ms) (cons (vector mname defs-ht val-ht all-ht) acc)))
              (loop (cdr ms) acc))))))

(define (vmh-verify-manifest-form manifest)
  (let* ((hdr-specs (%vmh-find-section manifest 'headers))
         (stdlib-files (let ((s (%vmh-find-section manifest 'stdlib)))
                         (if (and s (pair? s)) (car s) '())))
         (groups (%vmh-find-section manifest 'groups))
         (kw-ht (%vmh-make-keyword-ht))
         (builtin-ht (%vmh-make-builtin-ht))
         (macros-ht (%vmh-make-ht))
         (all-defs-ht (%vmh-make-ht))
         (stdlib-defs-ht (%vmh-make-ht))
         (cache-ht (%vmh-make-ht))
         (errs-box (cons '() '())))
    (cond
      ((or (not (pair? manifest)) (not (eq? (car manifest) 'module-manifest)))
       (list (%vmh-make-err 'bad-manifest "manifest" #f
                            "expected (module-manifest ...) root form")))
      ((not hdr-specs)
       (list (%vmh-make-err 'bad-manifest "manifest" #f
                            "missing (headers ...) section in manifest")))
      (else
       (let* (;; Load headers & Check 1 (within-header duplicates)
              (comp-hdr-path (let ((h (car hdr-specs))) (if (pair? h) (car h) "")))
              (c99-hdr-path (if (pair? (cdr hdr-specs))
                                (let ((h (car (cdr hdr-specs)))) (if (pair? h) (car h) ""))
                                #f))
              (comp-hdr (%vmh-load-header comp-hdr-path))
              (c99-hdr (if c99-hdr-path (%vmh-load-header c99-hdr-path) #f))
              (comp-exp (%vmh-hdr-exports comp-hdr))
              (c99-exp (if c99-hdr (%vmh-hdr-exports c99-hdr) (%vmh-make-ht))))
         ;; Collect Check 1 errors
         (set-car! errs-box (%vmh-rev-append (%vmh-hdr-errs comp-hdr) (car errs-box)))
         (if c99-hdr
             (set-car! errs-box (%vmh-rev-append (%vmh-hdr-errs c99-hdr) (car errs-box))))
         ;; Check 2: Cross-header SSOT overlap (c99_hdr \cap comp_hdr == empty)
         (if c99-hdr
             (let loop ((ks (%vmh-sort-syms (%vmh-ht-keys c99-exp))))
               (if (pair? ks)
                   (let ((sym (car ks)))
                     (if (%vmh-ht-has? comp-exp sym)
                         (set-car! errs-box
                                   (cons (%vmh-make-err 'ssot-overlap c99-hdr-path sym
                                                        (string-append "duplicate export already declared in "
                                                                       comp-hdr-path))
                                         (car errs-box))))
                     (loop (cdr ks))))))
         ;; Populate stdlib defs (both all-branches for Check 3 and active for Check 4)
         (let sloop ((fs stdlib-files))
           (if (pair? fs)
               (let ((forms (%vmh-read-file-cached (car fs) cache-ht errs-box)))
                 (let rloop ((rs forms))
                   (if (pair? rs)
                       (begin
                         (%vmh-collect-defs-form (car rs) all-defs-ht macros-ht #t 0)
                         (%vmh-collect-defs-form (car rs) stdlib-defs-ht macros-ht #f 0)
                         (rloop (cdr rs)))))
                 (sloop (cdr fs)))))
         ;; Parse groups
         (let* ((comp-specs (let ((g (assq 'compiler (or groups '())))) (if g (cdr g) '())))
                (c99-specs (let ((g (assq 'c99 (or groups '())))) (if g (cdr g) '()))))
           ;; Collect all-branches defs across all group files for Check 3
           (let gloop ((all-ms (%vmh-append-list comp-specs c99-specs)))
             (if (pair? all-ms)
                 (let ((m (car all-ms)))
                   (if (and (pair? m) (eq? (car m) 'module) (pair? (cdr m)) (pair? (cdr (cdr m))))
                       (let floop ((fs (car (cdr (cdr m)))))
                         (if (pair? fs)
                             (let ((forms (%vmh-read-file-cached (car fs) cache-ht errs-box)))
                               (let rloop ((rs forms))
                                 (if (pair? rs)
                                     (begin
                                       (%vmh-collect-defs-form (car rs) all-defs-ht macros-ht #t 0)
                                       (rloop (cdr rs)))))
                               (floop (cdr fs))))))
                   (gloop (cdr all-ms)))))
           ;; Check 3: Undefined exports in headers
           (let chk3-comp ((ks (%vmh-sort-syms (%vmh-ht-keys comp-exp))))
             (if (pair? ks)
                 (let ((sym (car ks)))
                   (if (and (not (%vmh-ht-has? all-defs-ht sym))
                            (not (%vmh-ht-has? builtin-ht sym)))
                       (set-car! errs-box
                                 (cons (%vmh-make-err 'undef-export comp-hdr-path sym
                                                      "exported symbol has no definition")
                                       (car errs-box))))
                   (chk3-comp (cdr ks)))))
           (if c99-hdr
               (let chk3-c99 ((ks (%vmh-sort-syms (%vmh-ht-keys c99-exp))))
                 (if (pair? ks)
                     (let ((sym (car ks)))
                       (if (and (not (%vmh-ht-has? all-defs-ht sym))
                                (not (%vmh-ht-has? builtin-ht sym)))
                           (set-car! errs-box
                                     (cons (%vmh-make-err 'undef-export c99-hdr-path sym
                                                          "exported symbol has no definition")
                                           (car errs-box))))
                       (chk3-c99 (cdr ks))))))
           ;; Check 4: Cross-module missing exports
           (let* ((comp-mods (%vmh-collect-modules-data comp-specs cache-ht kw-ht macros-ht stdlib-defs-ht errs-box))
                  (c99-mods (%vmh-collect-modules-data c99-specs cache-ht kw-ht macros-ht stdlib-defs-ht errs-box))
                  (comp-defined-ht (%vmh-make-ht))
                  (c99-defined-ht (%vmh-make-ht))
                  (comp-reported-ht (%vmh-make-ht))
                  (c99-reported-ht (%vmh-make-ht)))
             ;; Build union of defined symbols per group
             (let u1 ((ms comp-mods))
               (if (pair? ms)
                   (let ((d (vector-ref (car ms) 1)))
                     (let kloop ((ks (%vmh-ht-keys d)))
                       (if (pair? ks)
                           (begin
                             (%vmh-ht-put! comp-defined-ht (car ks) (vector-ref (car ms) 0))
                             (kloop (cdr ks)))))
                     (u1 (cdr ms)))))
             (let u2 ((ms c99-mods))
               (if (pair? ms)
                   (let ((d (vector-ref (car ms) 1)))
                     (let kloop ((ks (%vmh-ht-keys d)))
                       (if (pair? ks)
                           (begin
                             (%vmh-ht-put! c99-defined-ht (car ks) (vector-ref (car ms) 0))
                             (kloop (cdr ks)))))
                     (u2 (cdr ms)))))
             ;; Compiler-14 modules: check value-position (val-ht) cross-module refs against comp-exp
             (let mloop1 ((ms comp-mods))
               (if (pair? ms)
                   (let* ((m (car ms))
                          (mname (vector-ref m 0))
                          (mdefs (vector-ref m 1))
                          (mvals (vector-ref m 2)))
                     (let rloop ((ks (%vmh-sort-syms (%vmh-ht-keys mvals))))
                       (if (pair? ks)
                           (let ((sym (car ks)))
                             (if (and (not (%vmh-ht-has? mdefs sym))
                                      (not (%vmh-ht-has? stdlib-defs-ht sym))
                                      (%vmh-ht-has? comp-defined-ht sym)
                                      (not (%vmh-ht-has? comp-exp sym))
                                      (%vmh-ht-put-once! comp-reported-ht sym #t))
                                 (let ((owner (%vmh-ht-get comp-defined-ht sym 'unknown)))
                                   (set-car! errs-box
                                             (cons (%vmh-make-err 'missing-export comp-hdr-path sym
                                                                  (string-append "cross-module value reference from "
                                                                                 (symbol->string mname)
                                                                                 " to "
                                                                                 (symbol->string owner)
                                                                                 " missing in "
                                                                                 comp-hdr-path))
                                                   (car errs-box)))))
                             (rloop (cdr ks)))))
                     (mloop1 (cdr ms)))))
             ;; C99-5 modules: check both value & call (all-ht) cross-module refs against comp-exp U c99-exp
             (let mloop2 ((ms c99-mods))
               (if (pair? ms)
                   (let* ((m (car ms))
                          (mname (vector-ref m 0))
                          (mdefs (vector-ref m 1))
                          (malls (vector-ref m 3)))
                     (let rloop ((ks (%vmh-sort-syms (%vmh-ht-keys malls))))
                       (if (pair? ks)
                           (let ((sym (car ks)))
                             (if (and (not (%vmh-ht-has? mdefs sym))
                                      (not (%vmh-ht-has? stdlib-defs-ht sym))
                                      (or (%vmh-ht-has? comp-defined-ht sym)
                                          (%vmh-ht-has? c99-defined-ht sym))
                                      (not (%vmh-ht-has? comp-exp sym))
                                      (not (%vmh-ht-has? c99-exp sym))
                                      (%vmh-ht-put-once! c99-reported-ht sym #t))
                                 (let* ((in-comp? (%vmh-ht-has? comp-defined-ht sym))
                                        (owner (if in-comp?
                                                   (%vmh-ht-get comp-defined-ht sym 'unknown)
                                                   (%vmh-ht-get c99-defined-ht sym 'unknown)))
                                        (target-hdr (if in-comp? comp-hdr-path c99-hdr-path)))
                                   (set-car! errs-box
                                             (cons (%vmh-make-err 'missing-export target-hdr sym
                                                                  (string-append "cross-module reference from "
                                                                                 (symbol->string mname)
                                                                                 " to "
                                                                                 (symbol->string owner)
                                                                                 " missing in "
                                                                                 target-hdr))
                                                   (car errs-box)))))
                             (rloop (cdr ks)))))
                     (mloop2 (cdr ms)))))
             (reverse (car errs-box)))))))))

(define (vmh-verify-manifest-file manifest-path)
  (let ((res (%vmh-read-forms manifest-path)))
    (if (not (car res))
        (cdr res)
        (if (null? (cdr res))
            (list (%vmh-make-err 'bad-manifest manifest-path #f
                                 "empty manifest file"))
            (vmh-verify-manifest-form (car (cdr res)))))))
