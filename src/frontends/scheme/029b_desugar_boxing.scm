;;; =======================================================================
;;; Proteus Frontend Pass: Local set! Boxing & Non-Fused Desugar Driver
;;; Conforms to DSN-33-25 & Issue #1064 / #1200 (SSOT)
;;; Transforms local set! targets into single-element pair cells (cons v '()),
;;; (car v), and (set-car! v rhs) before scope-resolve/CP0/ANF, and provides
;;; the bounded non-fused 026..029 fixed-point driver for slim profiles.
;;; =======================================================================

(define (%desugar-formals->syms ps)
  (cond
    ((null? ps) '())
    ((symbol? ps) (list ps))
    ((pair? ps) (cons (car ps) (%desugar-formals->syms (cdr ps))))
    (else '())))

(define (%desugar-sym-diff xs ys)
  (let loop ((cur xs) (acc '()))
    (if (null? cur)
        (reverse acc)
        (loop (cdr cur)
              (if (memq (car cur) ys) acc (cons (car cur) acc))))))

(define (%desugar-collect-set-targets expr)
  (cond
    ((not (pair? expr)) '())
    ((memq (car expr) '(quote declare define-c-struct %raw-asm %global-ref)) '())
    ((eq? (car expr) 'set!)
     (let ((rhs-t (if (pair? (cddr expr)) (%desugar-collect-set-targets (caddr expr)) '())))
       (if (and (pair? (cdr expr)) (symbol? (cadr expr)) (not (memq (cadr expr) rhs-t)))
           (cons (cadr expr) rhs-t)
           rhs-t)))
    ((eq? (car expr) 'lambda)
     (let ((ps (%desugar-formals->syms (cadr expr))))
       (%desugar-sym-diff (%desugar-collect-set-targets (cddr expr)) ps)))
    ((eq? (car expr) 'let)
     (let* ((bs (cadr expr))
            (bvars (map car* bs))
            (rhs-ts (let loop ((cur bs) (acc '()))
                      (if (null? cur) acc
                          (loop (cdr cur) (append (%desugar-collect-set-targets (cadar cur)) acc)))))
            (body-ts (%desugar-sym-diff (%desugar-collect-set-targets (cddr expr)) bvars)))
       (append rhs-ts body-ts)))
    ((eq? (car expr) 'letrec)
     (let* ((bs (cadr expr))
            (bvars (map car* bs))
            (all-ts (append
                     (let loop ((cur bs) (acc '()))
                       (if (null? cur) acc
                           (loop (cdr cur) (append (%desugar-collect-set-targets (cadar cur)) acc))))
                     (%desugar-collect-set-targets (cddr expr)))))
       (%desugar-sym-diff all-ts bvars)))
    (else
     (append (%desugar-collect-set-targets (car expr))
             (%desugar-collect-set-targets (cdr expr))))))

(define (%desugar-box-walk expr boxed)
  (cond
    ((symbol? expr)
     (if (memq expr boxed)
         (list 'car expr)
         expr))
    ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (cond
         ((memq op '(quote declare define-c-struct %raw-asm %global-ref))
          expr)
         ((eq? op 'annotate)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list 'annotate (cadr expr) (%desugar-box-walk (caddr expr) boxed))
              expr))
         ((eq? op '%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (list '%proof-seal (cadr expr) (caddr expr) (%desugar-box-walk (cadddr expr) boxed))
              expr))
         ((eq? op 'set!)
          (let ((v (cadr expr))
                (new-rhs (%desugar-box-walk (caddr expr) boxed)))
            (if (memq v boxed)
                (list 'set-car! v new-rhs)
                (list 'set! v new-rhs))))
         ((eq? op 'lambda)
          (let* ((ps (cadr expr))
                 (p-syms (%desugar-formals->syms ps))
                 (body-ts (%desugar-collect-set-targets (cddr expr)))
                 (muts (let loop ((cur p-syms) (acc '()))
                         (if (null? cur) (reverse acc)
                             (loop (cdr cur)
                                   (if (memq (car cur) body-ts) (cons (car cur) acc) acc)))))
                 (outer-unshadowed (%desugar-sym-diff boxed p-syms))
                 (boxed2 (append muts outer-unshadowed))
                 (new-bodies (map (lambda (e) (%desugar-box-walk e boxed2)) (cddr expr)))
                 (wrapped-bodies
                  (if (null? muts)
                      new-bodies
                      (let ((box-bs (map (lambda (m) (list m (list 'cons m ''()))) muts)))
                        (list (cons 'let (cons box-bs new-bodies)))))))
            (cons 'lambda (cons ps wrapped-bodies))))
         ((eq? op 'let)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (body-ts (%desugar-collect-set-targets (cddr expr)))
                 (muts (let loop ((cur bvars) (acc '()))
                         (if (null? cur) (reverse acc)
                             (loop (cdr cur)
                                   (if (memq (car cur) body-ts) (cons (car cur) acc) acc)))))
                 (new-bs (map (lambda (b)
                                (let* ((v (car b))
                                       (nv (%desugar-box-walk (cadr b) boxed)))
                                  (list v (if (memq v muts) (list 'cons nv ''()) nv))))
                              bs))
                 (boxed2 (append muts (%desugar-sym-diff boxed bvars)))
                 (new-bodies (map (lambda (e) (%desugar-box-walk e boxed2)) (cddr expr))))
            (cons 'let (cons new-bs new-bodies))))
         ((eq? op 'letrec)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (lr-ts (append
                         (let loop ((cur bs) (acc '()))
                           (if (null? cur) acc
                               (loop (cdr cur) (append (%desugar-collect-set-targets (cadar cur)) acc))))
                         (%desugar-collect-set-targets (cddr expr))))
                 (muts (let loop ((cur bvars) (acc '()))
                         (if (null? cur) (reverse acc)
                             (loop (cdr cur)
                                   (if (memq (car cur) lr-ts) (cons (car cur) acc) acc)))))
                 (boxed2 (append muts (%desugar-sym-diff boxed bvars))))
            (if (null? muts)
                (let ((new-bs (map (lambda (b) (list (car b) (%desugar-box-walk (cadr b) boxed2))) bs))
                      (new-bodies (map (lambda (e) (%desugar-box-walk e boxed2)) (cddr expr))))
                  (cons 'letrec (cons new-bs new-bodies)))
                (let* ((box-bs (map (lambda (m) (list m (list 'cons #f ''()))) muts))
                       (unmut-bs (let loop ((cur bs) (acc '()))
                                   (if (null? cur) (reverse acc)
                                       (if (memq (caar cur) muts)
                                           (loop (cdr cur) acc)
                                           (loop (cdr cur) (cons (list (caar cur) (%desugar-box-walk (cadar cur) boxed2)) acc))))))
                       (init-sets (let loop ((cur bs) (acc '()))
                                    (if (null? cur) (reverse acc)
                                        (if (memq (caar cur) muts)
                                            (loop (cdr cur) (cons (list 'set-car! (caar cur) (%desugar-box-walk (cadar cur) boxed2)) acc))
                                            (loop (cdr cur) acc)))))
                       (new-bodies (map (lambda (e) (%desugar-box-walk e boxed2)) (cddr expr)))
                       (inner-seq (cons 'begin (append init-sets new-bodies)))
                       (mid-expr (if (null? unmut-bs) inner-seq (list 'letrec unmut-bs inner-seq))))
                  (list 'let box-bs mid-expr)))))
         ((eq? op '%program)
          (list '%program
                (map (lambda (d) (%desugar-box-walk d '())) (cadr expr))
                (%desugar-box-walk (caddr expr) '())))
         ((eq? op 'define)
          (if (pair? (cadr expr))
              (cons 'define (cons (cadr expr) (map (lambda (e) (%desugar-box-walk e '())) (cddr expr))))
              (list 'define (cadr expr) (%desugar-box-walk (caddr expr) '()))))
         (else
          (map (lambda (e) (%desugar-box-walk e boxed)) expr)))))))

(define (desugar-box-mutated-locals ast)
  (if (not (occurs-in? 'set! ast))
      ast
      (%desugar-box-walk ast '())))

(define (%desugar-nonfused-once ast)
  (desugar-constructors
   (desugar-conditionals
    (desugar-bindings
     (desugar-dynamic ast)))))

(define (%desugar-nonfused-rules ast)
  (let loop ((cur ast) (iter 0))
    (if (>= iter 6)
        cur
        (let ((next (%desugar-nonfused-once cur)))
          (if (equal? next cur)
              next
              (loop next (+ iter 1)))))))

;;; -----------------------------------------------------------------------
;;; First-Class Value-Position Primitive Eta-Expansion (SSOT for 029b & 030)
;;; Ensures compiler-intrinsic operators (+, *, -, /, car, procedure?, etc.)
;;; work seamlessly in first-class value position (apply, map, call-with-values)
;;; without sacrificing zero-overhead direct call inlining.
;;; -----------------------------------------------------------------------

(define (%desugar-eta-variadic-fold op id-val lower-fn)
  (lower-fn
   `(lambda %eta-args
      (let loop ((xs %eta-args) (acc ,id-val))
        (if (null? xs)
            acc
            (loop (cdr xs) (,op acc (car xs))))))))

(define (%desugar-eta-variadic-sub-div op lower-fn)
  (lower-fn
   `(lambda %eta-args
      (if (null? (cdr %eta-args))
          (,op (car %eta-args))
          (let loop ((xs (cdr %eta-args)) (acc (car %eta-args)))
            (if (null? xs)
                acc
                (loop (cdr xs) (,op acc (car xs)))))))))

(define (%desugar-eta-variadic-cmp op lower-fn)
  (lower-fn
   `(lambda %eta-args
      (if (or (null? %eta-args) (null? (cdr %eta-args)))
          #t
          (let loop ((prev (car %eta-args)) (xs (cdr %eta-args)))
            (if (null? xs)
                #t
                (if (,op prev (car xs))
                    (loop (car xs) (cdr xs))
                    #f)))))))

(define (%desugar-eta-unary-or-binary sym lower-fn)
  (cond
    ((memq sym '(zero? not null? pair? boolean? number? fixnum? integer? exact? inexact?
                 exact-integer? real? rational? complex? char? symbol? string? vector?
                 bytevector? procedure? car cdr string-length vector-length bytevector-length
                 char->integer integer->char))
     `(lambda (%ea) (,sym %ea)))
    ((memq sym '(cons eq? eqv? quotient modulo remainder string-ref vector-ref bytevector-u8-ref
                 char=? char<? arithmetic-shift bitwise-arithmetic-shift))
     `(lambda (%ea %eb) (,sym %ea %eb)))
    ((eq? sym '+) (%desugar-eta-variadic-fold '+ 0 lower-fn))
    ((eq? sym '*) (%desugar-eta-variadic-fold '* 1 lower-fn))
    ((eq? sym '-) (%desugar-eta-variadic-sub-div '- lower-fn))
    ((eq? sym '/) (%desugar-eta-variadic-sub-div '/ lower-fn))
    ((eq? sym 'list) (lower-fn '(lambda %eta-args %eta-args)))
    ((eq? sym 'values) (lower-fn '(lambda %eta-vargs (values-list %eta-vargs))))
    ((eq? sym 'call-with-values) '(lambda (%eta-p %eta-c) (%call-with-values %eta-p %eta-c)))
    ((memq sym '(= < > <= >=)) (%desugar-eta-variadic-cmp sym lower-fn))
    (else #f)))

(define (%desugar-eta-walk expr env lower-fn)
  (cond
    ((symbol? expr)
     (if (memq expr env)
         expr
         (or (%desugar-eta-unary-or-binary expr lower-fn) expr)))
    ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (cond
         ((memq op '(quote declare define-c-struct %raw-asm %global-ref))
          expr)
         ((eq? op 'annotate)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list 'annotate (cadr expr) (%desugar-eta-walk (caddr expr) env lower-fn))
              expr))
         ((eq? op '%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (list '%proof-seal (cadr expr) (caddr expr) (%desugar-eta-walk (cadddr expr) env lower-fn))
              expr))
         ((eq? op 'if)
          (if (null? (cdddr expr))
              (list 'if (%desugar-eta-walk (cadr expr) env lower-fn)
                    (%desugar-eta-walk (caddr expr) env lower-fn))
              (list 'if (%desugar-eta-walk (cadr expr) env lower-fn)
                    (%desugar-eta-walk (caddr expr) env lower-fn)
                    (%desugar-eta-walk (cadddr expr) env lower-fn))))
         ((eq? op 'begin)
          (cons 'begin (map (lambda (e) (%desugar-eta-walk e env lower-fn)) (cdr expr))))
         ((eq? op 'set!)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list 'set! (cadr expr) (%desugar-eta-walk (caddr expr) env lower-fn))
              expr))
         ((eq? op '%global-set!)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list '%global-set! (cadr expr) (%desugar-eta-walk (caddr expr) env lower-fn))
              expr))
         ((eq? op 'lambda)
          (let* ((ps (cadr expr))
                 (env2 (append (%desugar-formals->syms ps) env)))
            (cons 'lambda (cons ps (map (lambda (e) (%desugar-eta-walk e env2 lower-fn)) (cddr expr))))))
         ((eq? op 'let)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (new-bs (map (lambda (b) (list (car b) (%desugar-eta-walk (cadr b) env lower-fn))) bs))
                 (env2 (append bvars env)))
            (cons 'let (cons new-bs (map (lambda (e) (%desugar-eta-walk e env2 lower-fn)) (cddr expr))))))
         ((eq? op 'letrec)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (env2 (append bvars env))
                 (new-bs (map (lambda (b) (list (car b) (%desugar-eta-walk (cadr b) env2 lower-fn))) bs)))
            (cons 'letrec (cons new-bs (map (lambda (e) (%desugar-eta-walk e env2 lower-fn)) (cddr expr))))))
         ((eq? op 'define)
          (let ((target (cadr expr)))
            (if (pair? target)
                (let ((env2 (append (%desugar-formals->syms (cdr target)) env)))
                  (cons 'define (cons target (map (lambda (e) (%desugar-eta-walk e env2 lower-fn)) (cddr expr)))))
                (list 'define target (%desugar-eta-walk (caddr expr) env lower-fn)))))
         ((pair? op)
          (cons (%desugar-eta-walk op env lower-fn)
                (map (lambda (a) (%desugar-eta-walk a env lower-fn)) (cdr expr))))
         (else
          (cons op (map (lambda (a) (%desugar-eta-walk a env lower-fn)) (cdr expr)))))))))

(define (desugar-eta-expand-value-prims-with ast lower-fn)
  (if (and (pair? ast) (eq? (car ast) '%program) (pair? (cdr ast)) (pair? (cddr ast)))
      (let* ((defs (cadr ast))
             (top-env
              (let loop ((ds defs) (acc '()))
                (if (null? ds)
                    acc
                    (let ((d (car ds)))
                      (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)))
                          (let ((t (cadr d)))
                            (cond
                              ((symbol? t) (loop (cdr ds) (cons t acc)))
                              ((pair? t) (loop (cdr ds) (cons (car t) acc)))
                              (else (loop (cdr ds) acc))))
                          (loop (cdr ds) acc))))))
             (new-defs (map (lambda (d) (%desugar-eta-walk d top-env lower-fn)) defs))
             (new-main (%desugar-eta-walk (caddr ast) top-env lower-fn)))
        (list '%program new-defs new-main))
      (%desugar-eta-walk ast '() lower-fn)))

(define (desugar-nonfused-all ast)
  (desugar-box-mutated-locals
   (desugar-eta-expand-value-prims-with
    (%desugar-nonfused-rules ast)
    %desugar-nonfused-rules)))

;;; -----------------------------------------------------------------------
;;; Single-Step Extended Syntax Hook for Second-Futamura Frontend (#1395)
;;; Handles Pass 029 dynamic forms and delegates Pass 026..028 to core hook.
;;; -----------------------------------------------------------------------

(define (scheme-fe-expand-extended-head expr)
  (if (not (pair? expr))
      #f
      (let ((op (car expr))
            (args (cdr expr)))
        (case op
          ((parameterize)
           (if (pair? args) (cons #t (desugar-parameterize (car args) (cdr args))) #f))
          ((make-parameter)
           (cons #t (desugar-make-parameter args)))
          ((delay)
           (cons #t (desugar-delay expr)))
          ((delay-force)
           (cons #t (desugar-delay-force expr)))
          ((receive)
           (if (and (pair? args) (pair? (cdr args)))
               (cons #t (desugar-receive (car args) (cadr args) (cddr args)))
               #f))
          ((assume assert)
           (cons #t (desugar-assume expr)))
          ((syntax-error)
           (cons #t (desugar-syntax-error expr)))
          ((define-values)
           (if (= (length args) 2)
               (cons #t (desugar-define-values (car args) (cadr args) '()))
               #f))
          ((let-syntax letrec-syntax)
           (error "syntax-error [R7RS §4.3.1]: unexpanded let-syntax encountered in cogen frontend" args))
          (else
           (scheme-fe-expand-core-sugar-head expr))))))
