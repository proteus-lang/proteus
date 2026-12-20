;;; =======================================================================
;;; Proteus Kernel ABI Contract & Static JIT Hint Verifier (Issue #1151)
;;; Layer 0 SSOT: Version constant, primitive safety classes, and
;;; fail-closed static call-graph verifier for (proteus-jit-hints ...).
;;; =======================================================================
;; §5.6 Libraries — Kernel ABI Compatibility & Verified Intrinsics

(define *proteus-kernel-abi-version* 1)

(define (proteus-kernel-abi-version)
  *proteus-kernel-abi-version*)

(define (proteus-kernel-abi-compatible? min-ver max-ver)
  (and (integer? min-ver)
       (exact? min-ver)
       (>= min-ver 1)
       (<= min-ver *proteus-kernel-abi-version*)
       (or (not max-ver)
           (and (integer? max-ver)
                (exact? max-ver)
                (>= max-ver min-ver)
                (<= *proteus-kernel-abi-version* max-ver)))))

(define (proteus-validate-abi-decl! lib-name args)
  (cond
    ((or (not (list? args))
         (null? args)
         (> (length args) 2))
     (error "proteus-abi: malformed (proteus-abi <min> [<max>]) declaration (CWE-829)"
            (list (cons 'library lib-name)
                  (cons 'required args)
                  (cons 'host-abi *proteus-kernel-abi-version*))))
    (else
     (let ((min-ver (car args))
           (max-ver (if (pair? (cdr args)) (cadr args) #f)))
       (if (not (proteus-kernel-abi-compatible? min-ver max-ver))
           (error "proteus-abi: incompatible kernel ABI version (CWE-829)"
                  (list (cons 'library lib-name)
                        (cons 'required args)
                        (cons 'host-abi *proteus-kernel-abi-version*))))
       #t))))

;;; -----------------------------------------------------------------------
;;; §1. Kernel Primitive Safety Classification (SSOT)
;;;     Classes: 'pure | 'alloc-gc-safe | 'unsafe-io-or-control
;;;     Unknown symbols fail closed in the static JIT hint verifier.
;;; -----------------------------------------------------------------------

(define *proteus-kernel-pure-prims*
  '(+ - * / quotient remainder modulo abs min max
    = < <= > >= zero? positive? negative? odd? even?
    number? complex? real? rational? integer? exact? inexact? exact-integer?
    boolean? not pair? null? list? symbol? char? string? vector? bytevector? procedure?
    car cdr caar cadr cdar cddr caaar caadr cadar cdaar cdadr cddar cdddr
    length list-ref list-tail memq memv member assq assv assoc
    eq? eqv? equal?
    vector-ref vector-length
    string-ref string-length string=? string<? string<=? string>? string>=?
    bytevector-length bytevector-u8-ref
    char->integer integer->char char=? char<? char<=? char>? char>=?
    bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift
    fx+ fx- fx* symbol->integer))

(define *proteus-kernel-alloc-gc-safe-prims*
  '(cons list symbol->string
    make-bytevector bytevector bytevector-u8-set! bytevector-copy bytevector-copy!
    bytevector-append utf8->string string->utf8
    make-string string string-set! string-append substring string-copy
    number->string string->number list->string string->list
    append reverse make-vector vector vector-set! vector-copy
    list->vector vector->list))

(define *proteus-kernel-unsafe-prims*
  '(eval apply load call/cc call-with-current-continuation dynamic-wind
    raise raise-continuable with-exception-handler error
    map for-each string-map string-for-each vector-map vector-for-each
    call-with-port call-with-input-file call-with-output-file
    with-input-from-file with-output-to-file with-fuel-limit
    open-input-file open-output-file close-port close-input-port close-output-port
    read write display newline read-char write-char peek-char
    display-to-string write-to-string
    process-fork process-waitpid process-kill process-exec
    process-run process-capture process-run-parallel
    sys-open sys-close sys-read sys-write sys-dup2 sys-setpgid sys-fork
    sys-kill sys-prctl sys-rename sys-unlink sys-mkdir sys-chmod
    sys-socket sys-connect sys-bind sys-listen sys-accept sys-recv sys-send
    %posix-spawn-with-fds))

(define (proteus-kernel-prim-class sym)
  (cond
    ((not (symbol? sym)) #f)
    ((memq sym *proteus-kernel-pure-prims*) 'pure)
    ((memq sym *proteus-kernel-alloc-gc-safe-prims*) 'alloc-gc-safe)
    ((memq sym *proteus-kernel-unsafe-prims*) 'unsafe-io-or-control)
    (else #f)))

;;; -----------------------------------------------------------------------
;;; §2. Fail-Closed Static Call-Graph Verifier for (proteus-jit-hints ...)
;;; -----------------------------------------------------------------------

(define *proteus-jit-hint-max-depth* 64)
(define *proteus-verified-jit-safe-syms* (cons '() '()))
(define *proteus-rejected-jit-hints* (cons '() '()))

(define (proteus-verified-jit-safe? sym)
  (and (symbol? sym)
       (if (memq sym (car *proteus-verified-jit-safe-syms*)) #t #f)))

(define (proteus-jit-hint-rejections)
  (car *proteus-rejected-jit-hints*))

(define (proteus-clear-jit-hint-state!)
  (set-car! *proteus-verified-jit-safe-syms* '())
  (set-car! *proteus-rejected-jit-hints* '())
  #t)

(define (%kabi-formals-names formals)
  (cond
    ((null? formals) '())
    ((symbol? formals) (list formals))
    ((pair? formals)
     (if (symbol? (car formals))
         (cons (car formals) (%kabi-formals-names (cdr formals)))
         (%kabi-formals-names (cdr formals))))
    (else '())))

(define (%kabi-extract-defs forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        acc
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'begin))
             (loop (append (cdr f) (cdr fs)) acc))
            ((and (pair? f) (eq? (car f) 'define) (pair? (cdr f)))
             (let ((head (cadr f))
                   (tail (cddr f)))
               (cond
                 ((and (pair? head) (symbol? (car head)))
                  (loop (cdr fs)
                        (cons (cons (car head) (cons (%kabi-formals-names (cdr head)) tail)) acc)))
                 ((and (symbol? head) (pair? tail) (null? (cdr tail))
                       (pair? (car tail)) (eq? (caar tail) 'lambda) (pair? (cdar tail)))
                  (loop (cdr fs)
                        (cons (cons head (cons (%kabi-formals-names (cadar tail)) (cddar tail))) acc)))
                 (else
                  (loop (cdr fs) acc)))))
            (else
             (loop (cdr fs) acc)))))))

(define (%kabi-binding-names bindings)
  (let loop ((bs bindings) (acc '()))
    (if (null? bs)
        acc
        (let ((b (car bs)))
          (if (and (pair? b) (symbol? (car b)))
              (loop (cdr bs) (cons (car b) acc))
              (loop (cdr bs) acc))))))

(define (%kabi-collect-safe-hint-syms hint-decls)
  (let loop ((ds hint-decls) (acc '()))
    (if (null? ds)
        (reverse acc)
        (let ((d (car ds)))
          (if (and (pair? d) (eq? (car d) 'safe))
              (let sloop ((ss (cdr d)) (sacc acc))
                (if (null? ss)
                    (loop (cdr ds) sacc)
                    (if (symbol? (car ss))
                        (sloop (cdr ss) (cons (car ss) sacc))
                        (sloop (cdr ss) sacc))))
              (loop (cdr ds) acc))))))

(define (%kabi-verify-expr expr lex-env def-map visiting depth)
  (cond
    ((> depth *proteus-jit-hint-max-depth*)
     (cons #f 'max-depth-exceeded))
    ((symbol? expr)
     (if (memq expr lex-env)
         (cons #t #f)
         (let ((cls (proteus-kernel-prim-class expr)))
           (cond
             ((or (eq? cls 'pure) (eq? cls 'alloc-gc-safe))
              (cons #t #f))
             ((proteus-verified-jit-safe? expr)
              (cons #t #f))
             ((assq expr def-map)
              (if (memq expr visiting)
                  (cons #t #f)
                  (%kabi-verify-fn expr def-map (cons expr visiting) (+ depth 1))))
             (else
              (cons #f (cons 'unsafe-callee expr)))))))
    ((not (pair? expr))
     (cons #t #f))
    (else
     (let ((hd (car expr))
           (tl (cdr expr)))
       (cond
         ((eq? hd 'quote)
          (cons #t #f))
         ((memq hd '(set! define-syntax let-syntax letrec-syntax eval load include include-ci))
          (cons #f (cons 'unsafe-form hd)))
         ((eq? hd 'if)
          (%kabi-verify-seq tl lex-env def-map visiting (+ depth 1)))
         ((memq hd '(begin and or))
          (%kabi-verify-seq tl lex-env def-map visiting (+ depth 1)))
         ((eq? hd 'cond)
          (let cloop ((cs tl))
            (if (null? cs)
                (cons #t #f)
                (let ((c (car cs)))
                  (if (not (pair? c))
                      (cons #f (cons 'malformed-cond c))
                      (let* ((test-ok (if (eq? (car c) 'else)
                                          (cons #t #f)
                                          (%kabi-verify-expr (car c) lex-env def-map visiting (+ depth 1)))))
                        (if (not (car test-ok))
                            test-ok
                            (let ((body-ok (%kabi-verify-seq (cdr c) lex-env def-map visiting (+ depth 1))))
                              (if (not (car body-ok))
                                  body-ok
                                  (cloop (cdr cs)))))))))))
         ((eq? hd 'case)
          (if (null? tl)
              (cons #f (cons 'malformed-case expr))
              (let ((k-ok (%kabi-verify-expr (car tl) lex-env def-map visiting (+ depth 1))))
                (if (not (car k-ok))
                    k-ok
                    (let cloop ((cs (cdr tl)))
                      (if (null? cs)
                          (cons #t #f)
                          (let ((c (car cs)))
                            (if (not (pair? c))
                                (cons #f (cons 'malformed-case c))
                                (let ((b-ok (%kabi-verify-seq (cdr c) lex-env def-map visiting (+ depth 1))))
                                  (if (not (car b-ok))
                                      b-ok
                                      (cloop (cdr cs))))))))))))
         ((eq? hd 'lambda)
          (if (not (pair? tl))
              (cons #f (cons 'malformed-lambda expr))
              (let ((new-lex (append (%kabi-formals-names (car tl)) lex-env)))
                (%kabi-verify-body (cdr tl) new-lex def-map visiting (+ depth 1)))))
         ((eq? hd 'let)
          (cond
            ((and (pair? tl) (symbol? (car tl)) (pair? (cdr tl)) (list? (cadr tl)))
             ;; Named let
             (let* ((lname (car tl))
                    (bs (cadr tl))
                    (init-ok (%kabi-verify-bindings bs lex-env def-map visiting (+ depth 1))))
               (if (not (car init-ok))
                   init-ok
                   (let ((new-lex (cons lname (append (%kabi-binding-names bs) lex-env))))
                     (%kabi-verify-body (cddr tl) new-lex def-map visiting (+ depth 1))))))
            ((and (pair? tl) (list? (car tl)))
             (let* ((bs (car tl))
                    (init-ok (%kabi-verify-bindings bs lex-env def-map visiting (+ depth 1))))
               (if (not (car init-ok))
                   init-ok
                   (let ((new-lex (append (%kabi-binding-names bs) lex-env)))
                     (%kabi-verify-body (cdr tl) new-lex def-map visiting (+ depth 1))))))
            (else
             (cons #f (cons 'malformed-let expr)))))
         ((eq? hd 'let*)
          (if (not (and (pair? tl) (list? (car tl))))
              (cons #f (cons 'malformed-let* expr))
              (let bloop ((bs (car tl)) (cur-lex lex-env))
                (if (null? bs)
                    (%kabi-verify-body (cdr tl) cur-lex def-map visiting (+ depth 1))
                    (let ((b (car bs)))
                      (if (not (and (pair? b) (symbol? (car b)) (pair? (cdr b))))
                          (cons #f (cons 'malformed-binding b))
                          (let ((v-ok (%kabi-verify-expr (cadr b) cur-lex def-map visiting (+ depth 1))))
                            (if (not (car v-ok))
                                v-ok
                                (bloop (cdr bs) (cons (car b) cur-lex))))))))))
         ((eq? hd 'letrec)
          (if (not (and (pair? tl) (list? (car tl))))
              (cons #f (cons 'malformed-letrec expr))
              (let* ((bs (car tl))
                     (new-lex (append (%kabi-binding-names bs) lex-env))
                     (init-ok (%kabi-verify-bindings bs new-lex def-map visiting (+ depth 1))))
                (if (not (car init-ok))
                    init-ok
                    (%kabi-verify-body (cdr tl) new-lex def-map visiting (+ depth 1))))))
         (else
          ;; Function application: verify operator AND all arguments
          (%kabi-verify-seq expr lex-env def-map visiting (+ depth 1))))))))

(define (%kabi-verify-bindings bs lex-env def-map visiting depth)
  (let loop ((xs bs))
    (if (null? xs)
        (cons #t #f)
        (let ((b (car xs)))
          (if (not (and (pair? b) (symbol? (car b)) (pair? (cdr b))))
              (cons #f (cons 'malformed-binding b))
              (let ((ok (%kabi-verify-expr (cadr b) lex-env def-map visiting depth)))
                (if (not (car ok))
                    ok
                    (loop (cdr xs)))))))))

(define (%kabi-verify-seq exprs lex-env def-map visiting depth)
  (let loop ((xs exprs))
    (if (null? xs)
        (cons #t #f)
        (let ((ok (%kabi-verify-expr (car xs) lex-env def-map visiting depth)))
          (if (not (car ok))
              ok
              (loop (cdr xs)))))))

(define (%kabi-verify-body forms lex-env def-map visiting depth)
  ;; First gather internal (define ...) names into lex-env
  (let* ((ext-lex
          (let dloop ((fs forms) (acc lex-env))
            (if (and (pair? fs) (pair? (car fs)) (eq? (caar fs) 'define) (pair? (cdar fs)))
                (let ((h (cadar fs)))
                  (cond
                    ((and (pair? h) (symbol? (car h))) (dloop (cdr fs) (cons (car h) acc)))
                    ((symbol? h) (dloop (cdr fs) (cons h acc)))
                    (else (dloop (cdr fs) acc))))
                acc))))
    (let loop ((fs forms))
      (if (null? fs)
          (cons #t #f)
          (let ((f (car fs)))
            (if (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)))
                (let ((h (cadr f))
                      (t (cddr f)))
                  (let ((ok (if (pair? h)
                                (%kabi-verify-body t (append (%kabi-formals-names (cdr h)) ext-lex)
                                                   def-map visiting (+ depth 1))
                                (%kabi-verify-seq t ext-lex def-map visiting (+ depth 1)))))
                    (if (not (car ok)) ok (loop (cdr fs)))))
                (let ((ok (%kabi-verify-expr f ext-lex def-map visiting depth)))
                  (if (not (car ok)) ok (loop (cdr fs))))))))))

(define (%kabi-verify-fn sym def-map visiting depth)
  (if (> depth *proteus-jit-hint-max-depth*)
      (cons #f 'max-depth-exceeded)
      (let ((ent (assq sym def-map)))
        (if (not ent)
            (cons #f 'not-defined)
            (let* ((params (cadr ent))
                   (body (cddr ent)))
              (%kabi-verify-body body params def-map visiting depth))))))

(define (proteus-verify-and-register-jit-hints! lib-name hint-decls body-forms)
  (let ((syms (%kabi-collect-safe-hint-syms hint-decls))
        (def-map (%kabi-extract-defs body-forms)))
    (let loop ((xs syms))
      (if (null? xs)
          #t
          (let* ((sym (car xs))
                 (vres (if (not (assq sym def-map))
                           (cons #f 'not-defined)
                           (%kabi-verify-fn sym def-map (list sym) 0))))
            (if (car vres)
                (if (not (memq sym (car *proteus-verified-jit-safe-syms*)))
                    (set-car! *proteus-verified-jit-safe-syms*
                              (cons sym (car *proteus-verified-jit-safe-syms*))))
                (set-car! *proteus-rejected-jit-hints*
                          (cons (list lib-name sym (cdr vres))
                                (car *proteus-rejected-jit-hints*))))
            (loop (cdr xs)))))))
