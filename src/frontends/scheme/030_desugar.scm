;;; =======================================================================
;;; Proteus Compiler Pass 030: Core Syntax Desugaring & Normalization Pass
;;; Conforms to DSN-33 Architecture Specification & Nanopass Framework Standard
;;; Implements derived expression lowering per [R7RS §4.2] and [R7RS §7.3].
;;; Migrated to Declarative Pass Fusion (fuse-rules) per Issue #763 (DSN-33-01 T4.2).
;;; Automatically combines all 31 Picopasses/Attopasses from Passes 026-029 into
;;; a single O(1) Head-Tag dispatch traversal with local re-dispatch.
;;; =======================================================================

(define-pass %desugar-all-rules : L_src (ir) -> L_core ()
  (Program : Program (ir) -> Program ()
    ((%program (,d ...) ,e)
     (let ((map-def (lambda (def)
                      (if (and (pair? def) (eq? (car def) 'define))
                          (list 'define (cadr def) (Expr (caddr def)))
                          (Expr def)))))
       (list '%program (map map-def d) (Expr e))))
    (,e (Expr e)))
  (Expr : Expr (ir) -> Expr ()
    (fuse-rules
      ;; --- Pass 026: Composite Literals & Constructors ---
      rule-desugar-list
      rule-desugar-vector
      rule-desugar-bytevector
      rule-desugar-string-ops
      rule-desugar-vector-ops
      rule-desugar-bytevector-ops
      rule-desugar-math-variadic
      rule-desugar-format
      rule-desugar-cxr
      rule-desugar-quasiquote

      ;; --- Pass 027: Conditionals & Comparisons ---
      rule-desugar-cond-expand
      rule-desugar-cond
      rule-desugar-case
      rule-desugar-and
      rule-desugar-or
      rule-desugar-chain-cmp
      rule-desugar-when-unless
      rule-desugar-and-let*

      ;; --- Pass 028: Bindings & Internal Definitions ---
      rule-desugar-case-lambda
      rule-desugar-rest-lambda
      rule-desugar-let*
      rule-desugar-letrec*
      rule-desugar-named-let
      rule-desugar-multi-body
      rule-desugar-do
      rule-desugar-internal-define
      rule-desugar-rec
      rule-desugar-cut
      rule-desugar-cute

      ;; --- Pass 029: Dynamic Environment & Values ---
      rule-desugar-let-values
      rule-desugar-define-values
      rule-desugar-guard
      rule-desugar-parameterize
      rule-desugar-delay
      rule-desugar-parameter-ops
      rule-desugar-values
      rule-desugar-error-assume
      rule-desugar-receive
      atto-no-unexpanded-let-syntax)))

;;; -----------------------------------------------------------------------
;;; Value-Position Primitive Eta-Expansion (Issue #1064)
;;; Ensures compiler-intrinsic operators (+, *, -, /, car, procedure?, etc.)
;;; work seamlessly in first-class value position (apply, map, call-with-values)
;;; without sacrificing zero-overhead direct call inlining.
;;; -----------------------------------------------------------------------

(define (%desugar-eta-variadic-fold op id-val)
  (%desugar-all-rules
   `(lambda %eta-args
      (let loop ((xs %eta-args) (acc ,id-val))
        (if (null? xs)
            acc
            (loop (cdr xs) (,op acc (car xs))))))))

(define (%desugar-eta-variadic-sub-div op)
  (%desugar-all-rules
   `(lambda %eta-args
      (if (null? (cdr %eta-args))
          (,op (car %eta-args))
          (let loop ((xs (cdr %eta-args)) (acc (car %eta-args)))
            (if (null? xs)
                acc
                (loop (cdr xs) (,op acc (car xs)))))))))

(define (%desugar-eta-variadic-cmp op)
  (%desugar-all-rules
   `(lambda %eta-args
      (if (or (null? %eta-args) (null? (cdr %eta-args)))
          #t
          (let loop ((prev (car %eta-args)) (xs (cdr %eta-args)))
            (if (null? xs)
                #t
                (if (,op prev (car xs))
                    (loop (car xs) (cdr xs))
                    #f)))))))

(define (%desugar-eta-unary-or-binary sym)
  (cond
    ((memq sym '(zero? not null? pair? boolean? number? fixnum? integer? exact? inexact?
                 exact-integer? real? rational? complex? char? symbol? string? vector?
                 bytevector? procedure? car cdr string-length vector-length bytevector-length
                 char->integer integer->char))
     `(lambda (%ea) (,sym %ea)))
    ((memq sym '(cons eq? eqv? quotient modulo remainder string-ref vector-ref bytevector-u8-ref
                 char=? char<?))
     `(lambda (%ea %eb) (,sym %ea %eb)))
    ((eq? sym '+) (%desugar-eta-variadic-fold '+ 0))
    ((eq? sym '*) (%desugar-eta-variadic-fold '* 1))
    ((eq? sym '-) (%desugar-eta-variadic-sub-div '-))
    ((eq? sym '/) (%desugar-eta-variadic-sub-div '/))
    ((eq? sym 'list) (%desugar-all-rules '(lambda %eta-args %eta-args)))
    ((eq? sym 'values) (%desugar-all-rules '(lambda %eta-vargs (values-list %eta-vargs))))
    ((eq? sym 'call-with-values) '(lambda (%eta-p %eta-c) (%call-with-values %eta-p %eta-c)))
    ((memq sym '(= < > <= >=)) (%desugar-eta-variadic-cmp sym))
    (else #f)))

(define (%desugar-eta-walk expr env)
  (cond
    ((symbol? expr)
     (if (memq expr env)
         expr
         (or (%desugar-eta-unary-or-binary expr) expr)))
    ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (cond
         ((memq op '(quote declare define-c-struct %raw-asm %global-ref))
          expr)
         ((eq? op 'annotate)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list 'annotate (cadr expr) (%desugar-eta-walk (caddr expr) env))
              expr))
         ((eq? op '%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (list '%proof-seal (cadr expr) (caddr expr) (%desugar-eta-walk (cadddr expr) env))
              expr))
         ((eq? op 'if)
          (if (null? (cdddr expr))
              (list 'if (%desugar-eta-walk (cadr expr) env)
                    (%desugar-eta-walk (caddr expr) env))
              (list 'if (%desugar-eta-walk (cadr expr) env)
                    (%desugar-eta-walk (caddr expr) env)
                    (%desugar-eta-walk (cadddr expr) env))))
         ((eq? op 'begin)
          (cons 'begin (map (lambda (e) (%desugar-eta-walk e env)) (cdr expr))))
         ((eq? op 'set!)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list 'set! (cadr expr) (%desugar-eta-walk (caddr expr) env))
              expr))
         ((eq? op '%global-set!)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (list '%global-set! (cadr expr) (%desugar-eta-walk (caddr expr) env))
              expr))
         ((eq? op 'lambda)
          (let* ((ps (cadr expr))
                 (env2 (append (%desugar-formals->syms ps) env)))
            (cons 'lambda (cons ps (map (lambda (e) (%desugar-eta-walk e env2)) (cddr expr))))))
         ((eq? op 'let)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (new-bs (map (lambda (b) (list (car b) (%desugar-eta-walk (cadr b) env))) bs))
                 (env2 (append bvars env)))
            (cons 'let (cons new-bs (map (lambda (e) (%desugar-eta-walk e env2)) (cddr expr))))))
         ((eq? op 'letrec)
          (let* ((bs (cadr expr))
                 (bvars (map car* bs))
                 (env2 (append bvars env))
                 (new-bs (map (lambda (b) (list (car b) (%desugar-eta-walk (cadr b) env2))) bs)))
            (cons 'letrec (cons new-bs (map (lambda (e) (%desugar-eta-walk e env2)) (cddr expr))))))
         ((eq? op 'define)
          (let ((target (cadr expr)))
            (if (pair? target)
                (let ((env2 (append (%desugar-formals->syms (cdr target)) env)))
                  (cons 'define (cons target (map (lambda (e) (%desugar-eta-walk e env2)) (cddr expr)))))
                (list 'define target (%desugar-eta-walk (caddr expr) env)))))
         ((pair? op)
          (cons (%desugar-eta-walk op env)
                (map (lambda (a) (%desugar-eta-walk a env)) (cdr expr))))
         (else
          (cons op (map (lambda (a) (%desugar-eta-walk a env)) (cdr expr)))))))))

(define (desugar-eta-expand-value-prims ast)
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
             (new-defs (map (lambda (d) (%desugar-eta-walk d top-env)) defs))
             (new-main (%desugar-eta-walk (caddr ast) top-env)))
        (list '%program new-defs new-main))
      (%desugar-eta-walk ast '())))

(define (desugar-all ir)
  (desugar-box-mutated-locals
   (desugar-eta-expand-value-prims
    (%desugar-all-rules ir))))
