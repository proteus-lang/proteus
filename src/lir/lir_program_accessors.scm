;;; =======================================================================
;;; Proteus Compiler: Pure %lir-program / %lir-function / %lir-main Accessors
;;; Split from lir_semantics.scm (Issue #1303) so slim browser Wasm builds
;;; keep SSOT IR accessors without pulling the full executable semantics.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Canonical %lir-program, %lir-function, %lir-main & %asm-* SSOT Accessors
;;; Moved here from lir_lang.scm (Issue #1269) so WASM_CC_SRCS & all slim
;;; builds share identical pure helpers with zero Nanopass dependency.
;;; -----------------------------------------------------------------------
(define (%lir-clause-list decl head)
  (if (and (pair? decl) (eq? (car decl) head) (pair? (cdr decl)) (list? (cadr decl)))
      (cadr decl)
      '()))

(define (%lir-filter-clauses clauses allowed-tags)
  (let loop ((cs clauses) (acc '()))
    (if (null? cs)
        (reverse acc)
        (let ((c (car cs)))
          (if (and (pair? c) (symbol? (car c)) (memq (car c) allowed-tags))
              (loop (cdr cs) (cons c acc))
              (loop (cdr cs) acc))))))

(define *lir-meta-clause-tags* '(weak-fns weak-data aliases top-asm))
(define *lir-func-attr-tags* '(lang abi no-callback))

;;; %lir-program accessors & constructor
(define (lir-program? x)
  (and (pair? x) (eq? (car x) '%lir-program)))

(define (lir-program-strings prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'strings (cdr prog)) 'strings)
      '()))

(define (lir-program-data prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'data (cdr prog)) 'data)
      '()))

(define (lir-program-stackmaps prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'stackmaps (cdr prog)) 'stackmaps)
      '()))

(define (lir-program-functions prog)
  (if (lir-program? prog)
      (let ((cl (assq '%lir-functions (cdr prog))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-program-main prog)
  (if (lir-program? prog)
      (assq '%lir-main (cdr prog))
      #f))

(define (lir-program-weak-fns prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'weak-fns (cdr prog)) 'weak-fns)
      '()))

(define (lir-program-weak-data prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'weak-data (cdr prog)) 'weak-data)
      '()))

(define (lir-program-aliases prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'aliases (cdr prog)) 'aliases)
      '()))

(define (lir-program-top-asm prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'top-asm (cdr prog)) 'top-asm)
      '()))

(define (lir-program-meta-clauses prog)
  (if (lir-program? prog)
      (%lir-filter-clauses (cdr prog) *lir-meta-clause-tags*)
      '()))

(define (lir-build-meta-clauses weak-fns weak-data aliases top-asm)
  (let* ((c4 (if (pair? top-asm) (list (list 'top-asm top-asm)) '()))
         (c3 (if (pair? aliases) (cons (list 'aliases aliases) c4) c4))
         (c2 (if (pair? weak-data) (cons (list 'weak-data weak-data) c3) c3)))
    (if (pair? weak-fns) (cons (list 'weak-fns weak-fns) c2) c2)))

(define lir-make-program
  (case-lambda
    ((strings stackmaps funcs main-clause)
     (list '%lir-program
           (list 'strings strings)
           (list 'stackmaps stackmaps)
           (cons '%lir-functions funcs)
           main-clause))
    ((strings data stackmaps funcs main-clause)
     (if (pair? data)
         (list '%lir-program
               (list 'strings strings)
               (list 'data data)
               (list 'stackmaps stackmaps)
               (cons '%lir-functions funcs)
               main-clause)
         (list '%lir-program
               (list 'strings strings)
               (list 'stackmaps stackmaps)
               (cons '%lir-functions funcs)
               main-clause)))
    ((strings data stackmaps funcs main-clause meta-clauses)
     (let ((base (if (pair? data)
                     (list '%lir-program
                           (list 'strings strings)
                           (list 'data data)
                           (list 'stackmaps stackmaps)
                           (cons '%lir-functions funcs)
                           main-clause)
                     (list '%lir-program
                           (list 'strings strings)
                           (list 'stackmaps stackmaps)
                           (cons '%lir-functions funcs)
                           main-clause))))
       (if (pair? meta-clauses)
           (append base meta-clauses)
           base)))))

;;; %lir-function accessors & constructors
(define (lir-func? x)
  (and (pair? x) (eq? (car x) '%lir-function) (pair? (cdr x))))

(define (lir-func-name fn)
  (if (lir-func? fn) (cadr fn) #f))

(define (lir-func-params fn)
  (if (lir-func? fn)
      (%lir-clause-list (assq 'params (cddr fn)) 'params)
      '()))

(define (lir-func-frame-size fn)
  (if (lir-func? fn)
      (let ((cl (assq 'frame-size (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 0))
      0))

(define (lir-func-body fn)
  (if (lir-func? fn)
      (let ((cl (assq 'body (cddr fn))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-func-attrs fn)
  (if (lir-func? fn)
      (%lir-filter-clauses (cddr fn) *lir-func-attr-tags*)
      '()))

(define (lir-func-lang fn)
  (if (lir-func? fn)
      (let ((cl (assq 'lang (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 'scheme))
      'scheme))

(define (lir-func-abi fn)
  (if (lir-func? fn)
      (let ((cl (assq 'abi (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 'scheme-fast))
      'scheme-fast))

(define (lir-func-no-callback? fn)
  (if (lir-func? fn)
      (let ((cl (assq 'no-callback (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (if (cadr cl) #t #f) #f))
      #f))

(define (lir-func-c99? fn)
  (eq? (lir-func-lang fn) 'c99))

(define (%lir-non-default-func-attrs attrs)
  (let loop ((as attrs) (acc '()))
    (if (null? as)
        (reverse acc)
        (let ((a (car as)))
          (cond
            ((not (pair? a)) (loop (cdr as) acc))
            ((and (eq? (car a) 'lang) (pair? (cdr a)) (eq? (cadr a) 'scheme))
             (loop (cdr as) acc))
            ((and (eq? (car a) 'abi) (pair? (cdr a)) (eq? (cadr a) 'scheme-fast))
             (loop (cdr as) acc))
            ((and (eq? (car a) 'no-callback) (pair? (cdr a)) (eq? (cadr a) #f))
             (loop (cdr as) acc))
            (else (loop (cdr as) (cons a acc))))))))

(define lir-make-function
  (case-lambda
    ((lbl params frame-size body)
     (list '%lir-function
           lbl
           (list 'params params)
           (list 'frame-size frame-size)
           (cons 'body body)))
    ((lbl params frame-size body attrs)
     (let ((base (list '%lir-function
                       lbl
                       (list 'params params)
                       (list 'frame-size frame-size)
                       (cons 'body body)))
           (eff (%lir-non-default-func-attrs attrs)))
       (if (pair? eff)
           (append base eff)
           base)))))

(define (lir-func-with-body fn new-body)
  (if (not (lir-func? fn))
      fn
      (let ((bc (assq 'body (cddr fn))))
        (if (and (pair? bc) (eq? new-body (cdr bc)))
            fn
            (cons '%lir-function
                  (cons (cadr fn)
                        (map (lambda (cl)
                               (if (and (pair? cl) (eq? (car cl) 'body))
                                   (cons 'body new-body)
                                   cl))
                             (cddr fn))))))))

(define (lir-func-with-frame-and-body fn new-frame-size new-body)
  (if (not (lir-func? fn))
      fn
      (let ((fc (assq 'frame-size (cddr fn)))
            (bc (assq 'body (cddr fn))))
        (if (and (pair? fc) (pair? (cdr fc)) (equal? new-frame-size (cadr fc))
                 (pair? bc) (eq? new-body (cdr bc)))
            fn
            (cons '%lir-function
                  (cons (cadr fn)
                        (map (lambda (cl)
                               (cond
                                 ((and (pair? cl) (eq? (car cl) 'frame-size))
                                  (list 'frame-size new-frame-size))
                                 ((and (pair? cl) (eq? (car cl) 'body))
                                  (cons 'body new-body))
                                 (else cl)))
                             (cddr fn))))))))

;;; %lir-main accessors & constructors
(define (lir-main? x)
  (and (pair? x) (eq? (car x) '%lir-main)))

(define (lir-main-frame-size m)
  (if (lir-main? m)
      (let ((cl (assq 'frame-size (cdr m))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 0))
      0))

(define (lir-main-body m)
  (if (lir-main? m)
      (let ((cl (assq 'body (cdr m))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-main-attrs m)
  (if (lir-main? m)
      (%lir-filter-clauses (cdr m) *lir-func-attr-tags*)
      '()))

(define (lir-main-with-body m new-body)
  (if (not (lir-main? m))
      m
      (let ((bc (assq 'body (cdr m))))
        (if (and (pair? bc) (eq? new-body (cdr bc)))
            m
            (cons '%lir-main
                  (map (lambda (cl)
                         (if (and (pair? cl) (eq? (car cl) 'body))
                             (cons 'body new-body)
                             cl))
                       (cdr m)))))))

(define (lir-main-with-frame-and-body m new-frame-size new-body)
  (if (not (lir-main? m))
      m
      (let ((fc (assq 'frame-size (cdr m)))
            (bc (assq 'body (cdr m))))
        (if (and (pair? fc) (pair? (cdr fc)) (equal? new-frame-size (cadr fc))
                 (pair? bc) (eq? new-body (cdr bc)))
            m
            (cons '%lir-main
                  (map (lambda (cl)
                         (cond
                           ((and (pair? cl) (eq? (car cl) 'frame-size))
                            (list 'frame-size new-frame-size))
                           ((and (pair? cl) (eq? (car cl) 'body))
                            (cons 'body new-body))
                           (else cl)))
                       (cdr m)))))))

;;; Per-function C99 / Scheme dispatch helpers (Issue #1269)
(define (lir-decl-explicit-lang decl)
  (if (not (pair? decl))
      #f
      (let ((clauses (cond
                       ((and (memq (car decl) '(%lir-function %asm-function))
                             (pair? (cdr decl)))
                        (cddr decl))
                       ((memq (car decl) '(%lir-main %asm-main))
                        (cdr decl))
                       (else #f))))
        (if (not (list? clauses))
            #f
            (let ((cl (assq 'lang clauses)))
              (if (and (pair? cl) (pair? (cdr cl)) (symbol? (cadr cl)))
                  (cadr cl)
                  #f))))))

(define (lir-decl-c99-mode decl default-c99?)
  (let ((lang (lir-decl-explicit-lang decl)))
    (cond
      ((eq? lang 'c99) #t)
      ((eq? lang 'scheme) #f)
      (else (if default-c99? #t #f)))))

(define (lir-program-has-c99-funcs? prog)
  (if (not (lir-program? prog))
      #f
      (let ((m (lir-program-main prog)))
        (if (and m (eq? (lir-decl-explicit-lang m) 'c99))
            #t
            (let loop ((fs (lir-program-functions prog)))
              (cond
                ((null? fs) #f)
                ((eq? (lir-decl-explicit-lang (car fs)) 'c99) #t)
                (else (loop (cdr fs)))))))))

(define (asm-program-has-c99-funcs? prog)
  (if (not (and (pair? prog) (eq? (car prog) '%asm-program)))
      #f
      (let ((m (assq '%asm-main (cdr prog))))
        (if (and m (eq? (lir-decl-explicit-lang m) 'c99))
            #t
            (let ((fc (assq '%asm-functions (cdr prog))))
              (if (not (pair? fc))
                  #f
                  (let loop ((fs (cdr fc)))
                    (cond
                      ((null? fs) #f)
                      ((eq? (lir-decl-explicit-lang (car fs)) 'c99) #t)
                      (else (loop (cdr fs)))))))))))

(define (lir-inst-terminates-block? inst)
  (and (pair? inst)
       (memq (car inst) '(%jump %direct-jump %jump-cond %jump-if %jump-if-false %jump-if-zero
                          %switch %indirect-br %return %raise %label %block))))

