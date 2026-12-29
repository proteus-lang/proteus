;;; =======================================================================
;;; Proteus Compiler Pass 122: GC-Compatible FBIP Drop-Reuse & Region Rewind
;;; Conforms to DSN-33-12, DSN-33-31, DSN-33-42 & Issue #1299 (Phase O3)
;;;
;;; Rewrites L_lifted ((%program (fn ...) main-expr)) using Phase O3 static
;;; uniqueness & lexical region closure analysis (120c_uniqueness_region.scm):
;;;   1. GC-compatible FBIP Drop-Reuse: rewrites dead-after fresh (cons e1 e2)
;;;      into (%fbip-reuse-pair! p e1 e2) for statically unique immutable pairs
;;;      and %cont-fun loop-owned pair parameters. Generational GC write barriers
;;;      are emitted automatically on the lowered (%store %arg2 -1/7 %ret).
;;;   2. Scoped Region Rewind: wraps pure, hazard-free, scalar-returning
;;;      allocating (let ...) scopes in (%region-scope ...), lowered to
;;;      epoch-guarded O(1) %hp mark & rewind.
;;;   3. Strictly Fail-Closed: any mutation, aliasing, closure capture,
;;;      call/cc, dynamic-wind, raise/%with-handler, or escape disables
;;;      transformation cleanly.
;;;
;;; Self-hosting constraints:
;;;   - Zero local or top-level set! (boxed state with cons + set-car!)
;;;   - Explicit fuel counter on every recursive traversal loop
;;;   - Binary +, *, append only; no first-class car/cdr; no dotted variadics
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Boxed Telemetry State
;;; -----------------------------------------------------------------------

;; stats vector: #(fbip-reuses-applied region-scopes-inserted hazard-skips)
(define *fbip-reuse-stats* (make-vector 3 0))

(define (reset-fbip-reuse-stats!)
  (vector-set! *fbip-reuse-stats* 0 0)
  (vector-set! *fbip-reuse-stats* 1 0)
  (vector-set! *fbip-reuse-stats* 2 0)
  #t)

(define (fbip-reuse-stats)
  (list (cons 'fbip-reuses-applied (vector-ref *fbip-reuse-stats* 0))
        (cons 'region-scopes-inserted (vector-ref *fbip-reuse-stats* 1))
        (cons 'hazard-skips (vector-ref *fbip-reuse-stats* 2))))

(define (%fbip-stat-inc! idx)
  (vector-set! *fbip-reuse-stats* idx
               (+ (vector-ref *fbip-reuse-stats* idx) 1)))

;;; -----------------------------------------------------------------------
;;; 2. GC-Compatible FBIP Drop-Reuse Transformation
;;; -----------------------------------------------------------------------

;; Rewrite a fresh (cons e1 e2) in tail/dead-after position using unique pair `p`.
;; Returns (rewritten? . new-expr).
(define (%fbip-rewrite-dead-cons p expr fuel)
  (cond
    ((<= fuel 0) (cons #f expr))
    ((not (pair? expr)) (cons #f expr))
    ((eq? (car expr) 'quote) (cons #f expr))
    ((%ur-direct-cons-form? expr)
     (let ((c (%ur-unwrap-annotate expr)))
       (%fbip-stat-inc! 0)
       (cons #t (list '%fbip-reuse-pair! p (cadr c) (caddr c)))))
    ((and (eq? (car expr) 'if) (>= (length expr) 3))
     (let* ((test (cadr expr))
            (then-e (caddr expr))
            (has-else? (pair? (cdddr expr)))
            (else-e (if has-else? (cadddr expr) #f))
            (r-then (%fbip-rewrite-dead-cons p then-e (- fuel 1)))
            (r-else (if has-else? (%fbip-rewrite-dead-cons p else-e (- fuel 1)) (cons #f #f))))
       (if (or (car r-then) (car r-else))
           (cons #t (if has-else?
                        (list 'if test (cdr r-then) (cdr r-else))
                        (list 'if test (cdr r-then))))
           (cons #f expr))))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let* ((bs (cadr expr))
            (body-forms (cddr expr))
            (body-expr (if (null? (cdr body-forms)) (car body-forms) (cons 'begin body-forms))))
       (if (memq p (%ur-binding-names bs))
           (cons #f expr)
           ;; First check if one binding RHS is a fresh cons after which `p` is completely dead
           (let scan-bs ((rem bs) (prefix '()))
             (if (null? rem)
                 ;; No binding replaced p: try rewriting in tail of body
                 (let ((r-body (%fbip-rewrite-dead-cons p body-expr (- fuel 1))))
                   (if (car r-body)
                       (cons #t (list 'let bs (cdr r-body)))
                       (cons #f expr)))
                 (let* ((b (car rem))
                        (rest (cdr rem))
                        (rhs (if (and (pair? b) (pair? (cdr b))) (cadr b) #f))
                        (rest-dead?
                         (and (%ur-tail-fresh-cons? rhs 32)
                              (not (let rchk ((rs rest))
                                     (and (pair? rs)
                                          (or (%ur-expr-uses-var? p (cadr (car rs)) (cons (car *uniqueness-max-fuel*) '()))
                                              (rchk (cdr rs))))))
                              (not (%ur-expr-uses-var? p body-expr (cons (car *uniqueness-max-fuel*) '()))))))
                   (if rest-dead?
                       (let ((r-rhs (%fbip-rewrite-dead-cons p rhs (- fuel 1))))
                         (if (car r-rhs)
                             (let* ((new-b (list (car b) (cdr r-rhs)))
                                    (new-bs (append (reverse prefix) (cons new-b rest))))
                               (cons #t (cons 'let (cons new-bs body-forms))))
                             (scan-bs rest (cons b prefix))))
                       (scan-bs rest (cons b prefix)))))))))
    ((and (eq? (car expr) 'begin) (pair? (cdr expr)))
     (let loop ((es (cdr expr)) (prefix '()))
       (if (null? (cdr es))
           (let ((r-last (%fbip-rewrite-dead-cons p (car es) (- fuel 1))))
             (if (car r-last)
                 (cons #t (cons 'begin (append (reverse prefix) (list (cdr r-last)))))
                 (cons #f expr)))
           (loop (cdr es) (cons (car es) prefix)))))
    ((and (eq? (car expr) '%cont-call) (pair? (cdr expr)))
     ;; Check for inline (cons ...) argument when `p` is unused in all other args
     (let ((cname (cadr expr))
           (args (cddr expr)))
       (let scan-as ((rem args) (prefix '()))
         (if (null? rem)
             (cons #f expr)
             (let* ((arg (car rem))
                    (rest (cdr rem))
                    (others-dead?
                     (and (%ur-direct-cons-form? arg)
                          (not (let ochk ((os prefix))
                                 (and (pair? os)
                                      (or (%ur-expr-uses-var? p (car os) (cons (car *uniqueness-max-fuel*) '()))
                                          (ochk (cdr os))))))
                          (not (let ochk ((os rest))
                                 (and (pair? os)
                                      (or (%ur-expr-uses-var? p (car os) (cons (car *uniqueness-max-fuel*) '()))
                                          (ochk (cdr os)))))))))
               (if others-dead?
                   (let* ((c (%ur-unwrap-annotate arg))
                          (new-arg (list '%fbip-reuse-pair! p (cadr c) (caddr c)))
                          (new-args (append (reverse prefix) (cons new-arg rest))))
                     (%fbip-stat-inc! 0)
                     (cons #t (cons '%cont-call (cons cname new-args))))
                   (scan-as rest (cons arg prefix))))))))
    (else (cons #f expr))))

;; Apply FBIP Drop-Reuse across an expression (handles local unique pairs & %cont-fun loop params).
(define (%fbip-transform-expr expr fuel)
  (cond
    ((<= fuel 0) expr)
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((eq? (car expr) '%region-scope)
     (if (= (length expr) 2)
         (list '%region-scope (%fbip-transform-expr (cadr expr) (- fuel 1)))
         expr))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let* ((bs (cadr expr))
            (body-forms (cddr expr))
            (raw-body (if (null? (cdr body-forms)) (car body-forms) (cons 'begin body-forms)))
            (new-bs (map (lambda (b)
                           (if (and (pair? b) (pair? (cdr b)))
                               (list (car b) (%fbip-transform-expr (cadr b) (- fuel 1)))
                               b))
                         bs))
            (t-body (%fbip-transform-expr raw-body (- fuel 1)))
            ;; Try local unique pair reuse for each fresh (cons ...) binding in this let
            (rew-body
             (let bloop ((rem new-bs) (cur-body t-body))
               (if (null? rem)
                   cur-body
                   (let* ((b (car rem))
                          (v (and (pair? b) (car b)))
                          (rhs (and (pair? b) (pair? (cdr b)) (cadr b))))
                     (if (and (symbol? v) (%ur-direct-cons-form? rhs))
                         (let* ((fb-s (cons (car *uniqueness-max-fuel*) '()))
                                (fb-h (cons (car *uniqueness-max-fuel*) '())))
                           (if (and (not (%ur-expr-has-hazard? cur-body fb-h))
                                    (%ur-var-safe-pair-only? v cur-body fb-s))
                               (let ((r (%fbip-rewrite-dead-cons v cur-body (- fuel 1))))
                                 (bloop (cdr rem) (cdr r)))
                               (bloop (cdr rem) cur-body)))
                         (bloop (cdr rem) cur-body)))))))
       (list 'let new-bs rew-body)))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (let* ((cname (cadr expr))
            (params (caddr expr))
            (f-body (%fbip-transform-expr (cadddr expr) (- fuel 1)))
            (in-body (%fbip-transform-expr (cadr (cdddr expr)) (- fuel 1)))
            (ups (%ur-unique-cont-params-for cname params f-body in-body))
            (rew-f-body
             (let ploop ((rem ups) (cur f-body))
               (if (null? rem)
                   cur
                   (let* ((p (cadr (car rem)))
                          (r (%fbip-rewrite-dead-cons p cur (- fuel 1))))
                     (ploop (cdr rem) (cdr r)))))))
       (list '%cont-fun cname params rew-f-body in-body)))
    (else
     (cons (car expr)
           (map (lambda (sub) (%fbip-transform-expr sub (- fuel 1))) (cdr expr))))))

;;; -----------------------------------------------------------------------
;;; 3. Scoped Region Rewind Wrapping
;;; -----------------------------------------------------------------------

(define (%region-wrap-let-if-eligible expr fn-summaries)
  (if (%ur-region-eligible-let? expr fn-summaries)
      (begin
        (%fbip-stat-inc! 1)
        (list '%region-scope expr))
      expr))

(define (%region-transform-expr expr fn-summaries shape-env fuel)
  (cond
    ((<= fuel 0) expr)
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((eq? (car expr) '%region-scope) expr)
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (if (%ur-region-eligible-let-in? expr fn-summaries shape-env)
         (begin
           (%fbip-stat-inc! 1)
           (list '%region-scope expr))
         (let* ((bs (cadr expr))
                (body-forms (cddr expr))
                (body-expr (if (null? (cdr body-forms)) (car body-forms) (cons 'begin body-forms)))
                (new-shape-env
                 (let bloop ((xs bs) (acc shape-env))
                   (if (null? xs)
                       acc
                       (let* ((b (car xs))
                              (v (and (pair? b) (car b)))
                              (rhs (and (pair? b) (pair? (cdr b)) (cadr b)))
                              (fb (cons (car *uniqueness-max-fuel*) '())))
                         (if (symbol? v)
                             (bloop (cdr xs)
                                    (cons (cons v (%ur-expr-shape rhs fn-summaries shape-env '() fb)) acc))
                             (bloop (cdr xs) acc)))))))
           ;; Case B: binding-local region sink for (let ((tmp alloc-rhs)) (let ((s scalar-use)) rest))
           ;; where tmp is dead in rest and (let ((tmp alloc-rhs)) (let ((s scalar-use)) s)) is region-eligible.
           (if (and (= (length bs) 1)
                    (pair? (car bs))
                    (symbol? (caar bs))
                    (pair? (cdar bs))
                    (pair? body-expr)
                    (eq? (car body-expr) 'let)
                    (pair? (cdr body-expr))
                    (= (length (cadr body-expr)) 1)
                    (pair? (cddr body-expr)))
               (let* ((b1 (car bs))
                      (tmp (car b1))
                      (b2 (car (cadr body-expr)))
                      (s-var (car b2))
                      (s-rhs (cadr b2))
                      (rest (if (null? (cdddr body-expr)) (caddr body-expr) (cons 'begin (cddr body-expr))))
                      (candidate (list 'let (list b1) (list 'let (list b2) s-var)))
                      (fb-d (cons (car *uniqueness-max-fuel*) '())))
                 (if (and (not (eq? tmp s-var))
                          (not (%ur-expr-uses-var? tmp rest fb-d))
                          (%ur-region-eligible-let-in? candidate fn-summaries shape-env))
                     (begin
                       (%fbip-stat-inc! 1)
                       (list 'let
                             (list (list s-var (list '%region-scope (list 'let (list b1) s-rhs))))
                             (%region-transform-expr rest fn-summaries new-shape-env (- fuel 1))))
                     (let ((new-bs (map (lambda (b)
                                          (if (and (pair? b) (pair? (cdr b)))
                                              (list (car b) (%region-transform-expr (cadr b) fn-summaries shape-env (- fuel 1)))
                                              b))
                                        bs)))
                       (list 'let new-bs (%region-transform-expr body-expr fn-summaries new-shape-env (- fuel 1))))))
               (let ((new-bs (map (lambda (b)
                                    (if (and (pair? b) (pair? (cdr b)))
                                        (list (car b) (%region-transform-expr (cadr b) fn-summaries shape-env (- fuel 1)))
                                        b))
                                  bs)))
                 (list 'let new-bs (%region-transform-expr body-expr fn-summaries new-shape-env (- fuel 1))))))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (let ((cont-shape-env (%ur-infer-cont-scalar-env (cadr expr) (caddr expr) (cadddr expr) (cadr (cdddr expr)) fn-summaries shape-env)))
       (list '%cont-fun (cadr expr) (caddr expr)
             (%region-transform-expr (cadddr expr) fn-summaries cont-shape-env (- fuel 1))
             (%region-transform-expr (cadr (cdddr expr)) fn-summaries shape-env (- fuel 1)))))
    (else
     (cons (car expr)
           (map (lambda (sub) (%region-transform-expr sub fn-summaries shape-env (- fuel 1))) (cdr expr))))))

;;; -----------------------------------------------------------------------
;;; 4. Top-Level Pass Entrypoint
;;; -----------------------------------------------------------------------

(define (fbip-reuse-transform-expr expr fn-summaries)
  (let* ((fb-haz (cons (car *uniqueness-max-fuel*) '()))
         (haz? (%ur-expr-has-hazard? expr fb-haz)))
    (if haz?
        (begin
          (%fbip-stat-inc! 2)
          expr)
        (let* ((after-fbip (%fbip-transform-expr expr (car *uniqueness-max-fuel*)))
               (after-reg (%region-transform-expr after-fbip fn-summaries '() (car *uniqueness-max-fuel*))))
          after-reg))))

(define (fbip-reuse-all program)
  (if (and (pair? program) (eq? (car program) '%program) (pair? (cdr program)))
      (let* ((fns (cadr program))
             (main-expr (caddr program))
             (fn-summaries (%ur-compute-fn-summaries program))
             (opt-fns (map (lambda (fn)
                             (if (and (pair? fn) (eq? (car fn) '%function) (>= (length fn) 4))
                                 (list '%function (cadr fn) (caddr fn)
                                       (fbip-reuse-transform-expr (cadddr fn) fn-summaries))
                                 fn))
                           fns))
             (opt-main (fbip-reuse-transform-expr main-expr fn-summaries)))
        (list '%program opt-fns opt-main))
      (fbip-reuse-transform-expr program '())))

;;; -----------------------------------------------------------------------
;;; 5. Declarative Picopass Descriptors (Issue #1299 / Phase O3)
;;; -----------------------------------------------------------------------
;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o3-sym-save-122* (car *symbol-counter*))

(define-picopass rule-fbip-drop-reuse-pair
  :reads '(cons) :writes '(%fbip-reuse-pair!)
  (Expr
    ((cons ,a ,d)
     (list 'cons a d))))

(define-picopass rule-region-wrap-scope
  :reads '(let) :writes '(%region-scope)
  (Expr
    ((let ,bs ,body)
     (list '%region-scope (list 'let bs body)))))

(set-car! *symbol-counter* *o3-sym-save-122*)
