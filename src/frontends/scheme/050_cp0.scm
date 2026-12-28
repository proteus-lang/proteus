;;; =======================================================================
;;; Proteus Compiler Pass 3: CP0 Source-Level Optimization Nanopass
;;; Conforms to DSN-33 Architecture Specification
;;; Note: Performs Constant Folding, Dead Branch Pruning, and Dead Let
;;;       Elimination on Canonical Core AST.
;;; =======================================================================

;;; Note: extract-const-val, val->ast-const, pure-expr?, and fold-const-op
;;;       are provided canonically by passes/00_helpers.scm.

;;; Top-level & nested letrec Dead Code Elimination (DCE) based on Reachability Call Graph
(define (dce-letrec bindings body)
  (let* ((rec-vars (map car* bindings))
         (rec-filter (lambda (vars)
                       (filter (lambda (v) (memq v rec-vars)) vars)))
         ;; Map each binding var to its immediate dependencies within rec-vars
         (dep-alist (map (lambda (b)
                           (cons (car b) (rec-filter (free-vars (cadr b) '()))))
                         bindings))
         ;; Root variables:
         ;; 1. Variables in rec-vars that appear free in the body
         (body-roots (rec-filter (free-vars body '())))
         ;; 2. Variables in rec-vars whose initialization is impure (has side effects)
         (impure-roots (let loop ((bs bindings) (acc '()))
                         (cond
                           ((null? bs) acc)
                           ((not (pure-expr? (cadar bs)))
                            (loop (cdr bs) (cons (caar bs) acc)))
                           (else
                            (loop (cdr bs) acc)))))
         (initial-roots (set-union body-roots impure-roots)))
    ;; Transitive closure via worklist
    (let ((reachable
           (let loop ((worklist initial-roots) (visited '()))
             (if (null? worklist)
                 visited
                 (let ((v (car worklist))
                       (rest (cdr worklist)))
                   (if (memq v visited)
                       (loop rest visited)
                       (let* ((v-deps (let ((entry (assq v dep-alist)))
                                        (if entry (cdr entry) '())))
                              (new-worklist (append v-deps rest)))
                         (loop new-worklist (cons v visited)))))))))
      ;; Retain only bindings in reachable set
      (let ((kept-bindings (filter (lambda (b) (memq (car b) reachable)) bindings)))
        (if (null? kept-bindings)
            body
            (list 'letrec kept-bindings body))))))

;;; -----------------------------------------------------------------------
;;; Top-level helpers for CP0 optimization
;;; -----------------------------------------------------------------------
(define (cp0-flatten-begin-list es)
  (let loop ((rest es) (acc '()))
    (cond
      ((null? rest) (reverse acc))
      ((and (pair? (car rest)) (eq? (caar rest) 'begin))
       (loop (append (cdar rest) (cdr rest)) acc))
      (else (loop (cdr rest) (cons (car rest) acc))))))

(define (cp0-zip-bindings xs es)
  (let loop ((x xs) (e es) (acc '()))
    (if (or (null? x) (null? e))
        (reverse acc)
        (loop (cdr x) (cdr e) (cons (list (car x) (car e)) acc)))))

;;; -----------------------------------------------------------------------
;;; Guard predicates for CP0 Picopass rules (preserving eq? sharing)
;;; -----------------------------------------------------------------------
(define (cp0-can-flatten-begin? es)
  (and (pair? es)
       (or (null? (cdr es))
           (let loop ((rest es))
             (and (pair? rest)
                  (or (and (pair? (car rest)) (eq? (caar rest) 'begin))
                      (loop (cdr rest))))))))

(define (cp0-has-dead-let-binding? x* e* body)
  (or (null? x*)
      (and (let has-pure? ((es e*))
             (and (pair? es)
                  (or (pure-expr? (car es))
                      (has-pure? (cdr es)))))
           (let ((body-frees (free-vars body '())))
             (let loop ((xs x*) (es e*))
               (and (pair? xs) (pair? es)
                    (or (and (pure-expr? (car es))
                             (not (memq (car xs) body-frees)))
                        (loop (cdr xs) (cdr es)))))))))

(define (cp0-has-dead-letrec-binding? x* e* body)
  (if (and (pair? x*)
           (null? (cdr x*))
           (pair? body)
           (eq? (car body) (car x*)))
      #f
      (let* ((bindings (cp0-zip-bindings x* e*))
             (reduced (dce-letrec bindings body)))
        (not (and (pair? reduced)
                  (eq? (car reduced) 'letrec)
                  (eq? (caddr reduced) body)
                  (= (length (cadr reduced)) (length bindings)))))))

(define (cp0-inlineable-unary-lambda? fn)
  (and (pair? fn)
       (eq? (car fn) 'lambda)
       (pair? (cdr fn))
       (pair? (cadr fn))
       (symbol? (caadr fn))
       (null? (cdadr fn))
       (pair? (cddr fn))
       (null? (cdddr fn))))

(define (cp0-call-values-reducible? p c)
  (or (and (pair? p) (eq? (car p) 'lambda) (null? (cadr p))
           (pair? (caddr p)) (memq (car (caddr p)) '(%values values))
           (pair? c) (eq? (car c) 'lambda) (list? (cadr c))
           (= (length (cdr (caddr p))) (length (cadr c))))
      (and (pair? p) (eq? (car p) 'lambda) (null? (cadr p))
           (not (and (pair? (caddr p)) (memq (car (caddr p)) '(%values values))))
           (pair? c) (eq? (car c) 'lambda) (list? (cadr c))
           (= (length (cadr c)) 1))))

;;; -----------------------------------------------------------------------
;;; First-Class Picopass Rules for CP0 Optimization (DSN-33-01 T5.2)
;;; -----------------------------------------------------------------------

(define-picopass rule-cp0-prune-if-3
  :reads '(if) :writes '(if)
  (Expr
    ((if ,test ,then ,else-val) (guard (const? test))
     (let ((v (extract-const-val test)))
       (if (eq? v #f) else-val then)))))

(define-picopass rule-cp0-prune-if-2
  :reads '(if) :writes '(if)
  (Expr
    ((if ,test ,then)
     (if (const? test)
         (let ((v (extract-const-val test)))
           (if (eq? v #f) #f then))
         (list 'if test then #f)))))

(define (cp0-eq-testable-const-list? lst)
  (let loop ((xs lst) (n 0))
    (cond
      ((null? xs) #t)
      ((> n 256) #f)
      ((not (pair? xs)) #f)
      (else
       (let ((k (car xs)))
         (and (or (symbol? k) (boolean? k) (null? k))
              (loop (cdr xs) (+ n 1))))))))

(define (cp0-build-eq-chain var lst)
  (let loop ((xs lst))
    (cond
      ((null? xs) #f)
      ((null? (cdr xs))
       (list 'eq? var (val->ast-const (car xs))))
      (else
       (list 'if
             (list 'eq? var (val->ast-const (car xs)))
             #t
             (loop (cdr xs)))))))

(define (cp0-lower-memq-bool expr lst then-expr else-expr)
  (cond
    ((const? expr)
     (if (memq (extract-const-val expr) lst)
         then-expr
         else-expr))
    ((null? lst)
     (if (pure-expr? expr)
         else-expr
         (list 'begin expr else-expr)))
    ((symbol? expr)
     (if (and (eq? then-expr #t) (eq? else-expr #f))
         (cp0-build-eq-chain expr lst)
         (list 'if (cp0-build-eq-chain expr lst) then-expr else-expr)))
    (else
     (let ((tmp (unique-symbol "__cp0_mq_")))
       (list 'let (list (list tmp expr))
             (if (and (eq? then-expr #t) (eq? else-expr #f))
                 (cp0-build-eq-chain tmp lst)
                 (list 'if (cp0-build-eq-chain tmp lst) then-expr else-expr)))))))

(define-picopass rule-cp0-memq-quoted-bool
  :reads '(if not memq) :writes '(if let begin eq?)
  (Expr
    ((if (memq ,expr (quote ,lst)) ,then ,else-val)
     (guard (cp0-eq-testable-const-list? lst))
     (cp0-lower-memq-bool expr lst then else-val))
    ((if (memq ,expr (quote ,lst)) ,then)
     (guard (cp0-eq-testable-const-list? lst))
     (cp0-lower-memq-bool expr lst then #f))
    ((not (memq ,expr (quote ,lst)))
     (guard (cp0-eq-testable-const-list? lst))
     (cp0-lower-memq-bool expr lst #f #t))))

(define-picopass rule-cp0-flatten-begin
  :reads '(begin) :writes '(begin)
  (Expr
    ((begin ,es ...) (guard (cp0-can-flatten-begin? es))
     (let ((flat (cp0-flatten-begin-list es)))
       (cond
         ((null? flat) '(begin))
         ((null? (cdr flat)) (car flat))
         (else (cons 'begin flat)))))))

(define-picopass rule-cp0-dead-let
  :reads '(let) :writes '(let)
  (Expr
    ((let ((,x* ,e*) ...) ,body) (guard (cp0-has-dead-let-binding? x* e* body))
     (let* ((bindings (cp0-zip-bindings x* e*))
            (body-frees (free-vars body '()))
            (kept (filter (lambda (b)
                            (or (not (pure-expr? (cadr b)))
                                (memq (car b) body-frees)))
                          bindings)))
       (if (null? kept)
           body
           (list 'let kept body))))))

(define-picopass rule-cp0-dead-letrec
  :reads '(letrec) :writes '(letrec)
  (Expr
    ((letrec ((,x* ,e*) ...) ,body) (guard (cp0-has-dead-letrec-binding? x* e* body))
     (let ((bindings (cp0-zip-bindings x* e*)))
       (dce-letrec bindings body)))))

(define-picopass rule-cp0-call-values
  :reads '(%call-with-values) :writes '(let)
  (Expr
    ((%call-with-values ,producer ,consumer) (guard (cp0-call-values-reducible? producer consumer))
     (let ((p producer) (c consumer))
       (if (and (pair? (caddr p)) (memq (car (caddr p)) '(%values values)))
           (let* ((vals (cdr (caddr p)))
                  (vars (cadr c))
                  (cbody (caddr c))
                  (bindings (cp0-zip-bindings vars vals)))
             (list 'let bindings cbody))
           (let ((val (caddr p))
                 (var (car (cadr c)))
                 (cbody (caddr c)))
             (list 'let (list (list var val)) cbody)))))))

(define (cp0-all-const-args? args)
  (let loop ((as args))
    (if (null? as)
        #t
        (and (const? (car as)) (loop (cdr as))))))

(define (cp0-fold-expr-boxed op args)
  (let ((boxed (fold-const-op-boxed op args)))
    (if boxed
        boxed
        (if (and (symbol? op) (cp0-all-const-args? args) (ctfe-pure-prim? op))
            (let ((r (eval-in-language 'L_core (cons op args))))
              (if r (list r) #f))
            #f))))

(define (cp0-fold-expr op args)
  (let ((boxed (cp0-fold-expr-boxed op args)))
    (if boxed (car boxed) #f)))

(define-picopass rule-cp0-const-fold
  :reads '() :writes '()
  (Expr
    ((,op ,args ...) (guard (and (symbol? op) (cp0-fold-expr-boxed op args)))
     (car (cp0-fold-expr-boxed op args)))))

(define-picopass rule-cp0-inline-map-for-each
  :reads '(map for-each lambda) :writes '(letrec lambda if let begin)
  (Expr
    ((map ,fn ,ls) (guard (cp0-inlineable-unary-lambda? fn))
     (let ((param (caadr fn))
           (fbody (caddr fn))
           (loop-sym (unique-symbol "__cp0_map_loop_"))
           (cur-sym (unique-symbol "__cp0_map_cur_"))
           (acc-sym (unique-symbol "__cp0_map_acc_"))
           (val-sym (unique-symbol "__cp0_map_val_")))
       (list 'letrec
             (list (list loop-sym
                         (list 'lambda (list cur-sym acc-sym)
                               (list 'if (list 'pair? cur-sym)
                                     (list 'let (list (list val-sym (list 'let (list (list param (list 'car cur-sym))) fbody)))
                                           (list loop-sym (list 'cdr cur-sym) (list 'cons val-sym acc-sym)))
                                     (list 'reverse acc-sym)))))
             (list loop-sym ls ''()))))
    ((for-each ,fn ,ls) (guard (cp0-inlineable-unary-lambda? fn))
     (let ((param (caadr fn))
           (fbody (caddr fn))
           (loop-sym (unique-symbol "__cp0_fe_loop_"))
           (cur-sym (unique-symbol "__cp0_fe_cur_")))
       (list 'letrec
             (list (list loop-sym
                         (list 'lambda (list cur-sym)
                               (list 'if (list 'pair? cur-sym)
                                     (list 'begin
                                           (list 'let (list (list param (list 'car cur-sym))) fbody)
                                           (list loop-sym (list 'cdr cur-sym)))
                                     #f))))
             (list loop-sym ls))))))

;;; -----------------------------------------------------------------------
;;; Zero-Allocation Bottom-Up CP0 Driver: cp0-opt (Issue #998)
;;; Replaces nanopass-match-clause generic wildcard dispatch with direct
;;; tag-switched Copy-on-Change traversal while keeping rule-cp0-* intact.
;;; -----------------------------------------------------------------------

(define (cp0-sym-in-formals? var formals)
  (let loop ((f formals))
    (cond
      ((null? f) #f)
      ((symbol? f) (eq? f var))
      ((pair? f) (or (eq? (car f) var) (loop (cdr f))))
      (else #f))))

(define (cp0-sym-in-binding-cars? var bindings)
  (let loop ((bs bindings))
    (and (pair? bs)
         (or (and (pair? (car bs)) (eq? (caar bs) var))
             (loop (cdr bs))))))

(define (cp0-var-free-in? var expr)
  (cond
    ((symbol? expr) (eq? expr var))
    ((not (pair? expr)) #f)
    (else
     (case (car expr)
       ((quote declare) #f)
       ((lambda)
        (if (and (pair? (cdr expr)) (cp0-sym-in-formals? var (cadr expr)))
            #f
            (and (pair? (cdr expr))
                 (let loop ((es (cddr expr)))
                   (and (pair? es)
                        (or (cp0-var-free-in? var (car es))
                            (loop (cdr es))))))))
       ((let)
        (and (pair? (cdr expr))
             (list? (cadr expr))
             (or (let bloop ((bs (cadr expr)))
                   (and (pair? bs)
                        (or (and (pair? (car bs)) (pair? (cdar bs))
                                 (cp0-var-free-in? var (cadar bs)))
                            (bloop (cdr bs)))))
                 (and (not (cp0-sym-in-binding-cars? var (cadr expr)))
                      (let eloop ((es (cddr expr)))
                        (and (pair? es)
                             (or (cp0-var-free-in? var (car es))
                                 (eloop (cdr es)))))))))
       ((letrec)
        (and (pair? (cdr expr))
             (list? (cadr expr))
             (not (cp0-sym-in-binding-cars? var (cadr expr)))
             (or (let bloop ((bs (cadr expr)))
                   (and (pair? bs)
                        (or (and (pair? (car bs)) (pair? (cdar bs))
                                 (cp0-var-free-in? var (cadar bs)))
                            (bloop (cdr bs)))))
                 (let eloop ((es (cddr expr)))
                   (and (pair? es)
                        (or (cp0-var-free-in? var (car es))
                            (eloop (cdr es))))))))
       ((%cont-fun)
        (and (>= (length expr) 5)
             (or (and (not (cp0-sym-in-formals? var (caddr expr)))
                      (cp0-var-free-in? var (cadddr expr)))
                 (cp0-var-free-in? var (car (cddddr expr))))))
       (else
        (or (cp0-var-free-in? var (car expr))
            (let loop ((es (cdr expr)))
              (cond
                ((null? es) #f)
                ((pair? es)
                 (or (cp0-var-free-in? var (car es))
                     (loop (cdr es))))
                (else (cp0-var-free-in? var es))))))))))

(define (cp0-memq-const-call? expr)
  (and (pair? expr)
       (eq? (car expr) 'memq)
       (pair? (cdr expr))
       (pair? (cddr expr))
       (null? (cdddr expr))
       (let ((q (caddr expr)))
         (and (pair? q)
              (eq? (car q) 'quote)
              (pair? (cdr q))
              (null? (cddr q))
              (cp0-eq-testable-const-list? (cadr q))))))

(define (cp0-opt-walk-let bindings body orig-expr orig-bindings orig-body)
  (cond
    ((null? bindings) body)
    ((and (list? bindings)
          (let loop ((bs bindings))
            (or (null? bs)
                (and (pair? (car bs)) (symbol? (caar bs))
                     (pair? (cdar bs)) (null? (cddar bs))
                     (loop (cdr bs))))))
     (let ((has-dead?
            (let check ((bs bindings))
              (and (pair? bs)
                   (or (and (pure-expr? (cadar bs))
                            (not (cp0-var-free-in? (caar bs) body)))
                       (check (cdr bs)))))))
       (if (not has-dead?)
           (if (and (eq? bindings orig-bindings) (eq? body orig-body)
                    (pair? orig-expr) (eq? (car orig-expr) 'let)
                    (pair? (cdr orig-expr)) (pair? (cddr orig-expr)) (null? (cdddr orig-expr)))
               orig-expr
               (list 'let bindings body))
           (let ((kept (let flt ((bs bindings) (acc '()))
                         (if (null? bs)
                             (reverse acc)
                             (let ((b (car bs)))
                               (if (or (not (pure-expr? (cadr b)))
                                       (cp0-var-free-in? (car b) body))
                                   (flt (cdr bs) (cons b acc))
                                   (flt (cdr bs) acc)))))))
             (if (null? kept)
                 body
                 (list 'let kept body))))))
    (else
     (if (and (eq? bindings orig-bindings) (eq? body orig-body))
         orig-expr
         (list 'let bindings body)))))

(define (cp0-opt-walk expr)
  (cond
    ((not (pair? expr)) expr)
    ((const? expr) expr)
    (else
     (let ((head (car expr)))
       (case head
         ((quote declare) expr)
         ((%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (let* ((inner (cadddr expr))
                     (ninner (cp0-opt-walk inner)))
                (if (eq? ninner inner)
                    expr
                    (list '%proof-seal (cadr expr) (caddr expr) ninner)))
              expr))
         ((%program)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((defs (cadr expr))
                     (main (caddr expr))
                     (mask-pair (frontend-dirty-mask))
                     (mask-vec (and (pair? mask-pair) (car mask-pair)))
                     (main-dirty? (if (pair? mask-pair) (cdr mask-pair) #t))
                     (ndefs
                      (if (and (vector? mask-vec) (= (vector-length mask-vec) (length defs)))
                          (let dloop ((ds defs) (i 0) (rev '()) (changed? #f))
                            (if (null? ds)
                                (if changed? (reverse rev) defs)
                                (let* ((d (car ds))
                                       (nd (if (vector-ref mask-vec i) (cp0-opt-walk d) d)))
                                  (dloop (cdr ds) (+ i 1) (cons nd rev) (or changed? (not (eq? nd d)))))))
                          (cp0-map-preserve-eq cp0-opt-walk defs)))
                     (nmain (if main-dirty? (cp0-opt-walk main) main)))
                (if (and (eq? ndefs defs) (eq? nmain main))
                    expr
                    (list '%program ndefs nmain)))
              expr))
         ((define)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((rhs (caddr expr))
                     (nrhs (cp0-opt-walk rhs)))
                (if (eq? nrhs rhs)
                    expr
                    (list 'define (cadr expr) nrhs)))
              (let ((nrest (cp0-map-preserve-eq cp0-opt-walk (cdr expr))))
                (if (eq? nrest (cdr expr)) expr (cons 'define nrest)))))
         ((lambda)
          (if (pair? (cdr expr))
              (let* ((bodies (cddr expr))
                     (nbodies (cp0-map-preserve-eq cp0-opt-walk bodies)))
                (if (eq? nbodies bodies)
                    expr
                    (cons 'lambda (cons (cadr expr) nbodies))))
              expr))
         ((set!)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((val (caddr expr))
                     (nval (cp0-opt-walk val)))
                (if (eq? nval val)
                    expr
                    (list 'set! (cadr expr) nval)))
              expr))
         ((if)
          (cond
            ((and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)) (null? (cddddr expr)))
             (let* ((test (cadr expr))
                    (then (caddr expr))
                    (else-val (cadddr expr))
                    (ntest (cp0-opt-walk test))
                    (nthen (cp0-opt-walk then))
                    (nelse (cp0-opt-walk else-val)))
               (cond
                 ((const? ntest)
                  (if (eq? (extract-const-val ntest) #f) nelse nthen))
                 ((cp0-memq-const-call? ntest)
                  (cp0-lower-memq-bool (cadr ntest) (cadr (caddr ntest)) nthen nelse))
                 ((and (eq? ntest test) (eq? nthen then) (eq? nelse else-val))
                  expr)
                 (else
                  (list 'if ntest nthen nelse)))))
            ((and (pair? (cdr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
             (let* ((ntest (cp0-opt-walk (cadr expr)))
                    (nthen (cp0-opt-walk (caddr expr))))
               (cond
                 ((const? ntest)
                  (if (eq? (extract-const-val ntest) #f) #f nthen))
                 ((cp0-memq-const-call? ntest)
                  (cp0-lower-memq-bool (cadr ntest) (cadr (caddr ntest)) nthen #f))
                 (else
                  (list 'if ntest nthen #f)))))
            (else expr)))
         ((begin)
          (let* ((es (cdr expr))
                 (nes (cp0-map-preserve-eq cp0-opt-walk es)))
            (if (cp0-can-flatten-begin? nes)
                (let ((flat (cp0-flatten-begin-list nes)))
                  (cond
                    ((null? flat) '(begin))
                    ((null? (cdr flat)) (car flat))
                    (else (cons 'begin flat))))
                (if (eq? nes es)
                    expr
                    (cons 'begin nes)))))
         ((let)
          (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((bindings (cadr expr))
                     (body (caddr expr))
                     (nbs (cp0-map-preserve-eq
                           (lambda (b)
                             (if (and (pair? b) (pair? (cdr b)) (null? (cddr b)))
                                 (let* ((v (cadr b))
                                        (nv (cp0-opt-walk v)))
                                   (if (eq? nv v) b (list (car b) nv)))
                                 b))
                           bindings))
                     (nbody (cp0-opt-walk body)))
                (cp0-opt-walk-let nbs nbody expr bindings body))
              (let ((nrest (cp0-map-preserve-eq cp0-opt-walk (cdr expr))))
                (if (eq? nrest (cdr expr)) expr (cons 'let nrest)))))
         ((letrec)
          (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((bindings (cadr expr))
                     (body (caddr expr))
                     (nbs (cp0-map-preserve-eq
                           (lambda (b)
                             (if (and (pair? b) (pair? (cdr b)) (null? (cddr b)))
                                 (let* ((v (cadr b))
                                        (nv (cp0-opt-walk v)))
                                   (if (eq? nv v) b (list (car b) nv)))
                                 b))
                           bindings))
                     (nbody (cp0-opt-walk body)))
                (if (and (pair? nbs)
                         (null? (cdr nbs))
                         (pair? (car nbs))
                         (pair? nbody)
                         (eq? (car nbody) (caar nbs)))
                    (if (and (eq? nbs bindings) (eq? nbody body))
                        expr
                        (list 'letrec nbs nbody))
                    (let ((reduced (dce-letrec nbs nbody)))
                      (if (and (pair? reduced)
                               (eq? (car reduced) 'letrec)
                               (eq? (caddr reduced) nbody)
                               (= (length (cadr reduced)) (length nbs)))
                          (if (and (eq? nbs bindings) (eq? nbody body))
                              expr
                              (list 'letrec nbs nbody))
                          reduced))))
              (let ((nrest (cp0-map-preserve-eq cp0-opt-walk (cdr expr))))
                (if (eq? nrest (cdr expr)) expr (cons 'letrec nrest)))))
         ((%call-with-values)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (null? (cdddr expr)))
              (let* ((prod (cadr expr))
                     (cons-fn (caddr expr))
                     (nprod (cp0-opt-walk prod))
                     (ncons (cp0-opt-walk cons-fn)))
                (if (cp0-call-values-reducible? nprod ncons)
                    (let ((reduced
                           (if (and (pair? (caddr nprod)) (memq (car (caddr nprod)) '(%values values)))
                               (let* ((vals (cdr (caddr nprod)))
                                      (vars (cadr ncons))
                                      (cbody (caddr ncons))
                                      (bindings (cp0-zip-bindings vars vals)))
                                 (list 'let bindings cbody))
                               (let ((val (caddr nprod))
                                     (var (car (cadr ncons)))
                                     (cbody (caddr ncons)))
                                 (list 'let (list (list var val)) cbody)))))
                      (cp0-opt-walk reduced))
                    (if (and (eq? nprod prod) (eq? ncons cons-fn))
                        expr
                        (list '%call-with-values nprod ncons))))
              expr))
         ((not)
          (if (and (pair? (cdr expr)) (null? (cddr expr)))
              (let* ((arg (cadr expr))
                     (narg (cp0-opt-walk arg)))
                (cond
                  ((cp0-memq-const-call? narg)
                   (cp0-lower-memq-bool (cadr narg) (cadr (caddr narg)) #f #t))
                  ((const? narg)
                   (let ((boxed (cp0-fold-expr-boxed 'not (list narg))))
                     (if boxed
                         (car boxed)
                         (if (eq? narg arg) expr (list 'not narg)))))
                  ((eq? narg arg) expr)
                  (else (list 'not narg))))
              expr))
         ((map for-each)
          (let* ((nop head)
                 (args (cdr expr))
                 (nargs (cp0-map-preserve-eq cp0-opt-walk args)))
            (if (and (pair? nargs) (pair? (cdr nargs)) (null? (cddr nargs))
                     (cp0-inlineable-unary-lambda? (car nargs)))
                (let* ((fn (car nargs))
                       (ls (cadr nargs))
                       (param (caadr fn))
                       (fbody (caddr fn)))
                  (if (eq? nop 'map)
                      (let ((loop-sym (unique-symbol "__cp0_map_loop_"))
                            (cur-sym (unique-symbol "__cp0_map_cur_"))
                            (acc-sym (unique-symbol "__cp0_map_acc_"))
                            (val-sym (unique-symbol "__cp0_map_val_")))
                        (cp0-opt-walk
                         (list 'letrec
                               (list (list loop-sym
                                           (list 'lambda (list cur-sym acc-sym)
                                                 (list 'if (list 'pair? cur-sym)
                                                       (list 'let (list (list val-sym (list 'let (list (list param (list 'car cur-sym))) fbody)))
                                                             (list loop-sym (list 'cdr cur-sym) (list 'cons val-sym acc-sym)))
                                                       (list 'reverse acc-sym)))))
                               (list loop-sym ls ''()))))
                      (let ((loop-sym (unique-symbol "__cp0_fe_loop_"))
                            (cur-sym (unique-symbol "__cp0_fe_cur_")))
                        (cp0-opt-walk
                         (list 'letrec
                               (list (list loop-sym
                                           (list 'lambda (list cur-sym)
                                                 (list 'if (list 'pair? cur-sym)
                                                       (list 'begin
                                                             (list 'let (list (list param (list 'car cur-sym))) fbody)
                                                             (list loop-sym (list 'cdr cur-sym)))
                                                       #f))))
                               (list loop-sym ls))))))
                (if (eq? nargs args)
                    expr
                    (cons nop nargs)))))
         (else
          (let* ((nop (if (symbol? head) head (cp0-opt-walk head)))
                 (args (cdr expr))
                 (nargs (if (pair? args) (cp0-map-preserve-eq cp0-opt-walk args) args)))
            (if (and (symbol? nop) (cp0-all-const-args? nargs))
                (let ((boxed (cp0-fold-expr-boxed nop nargs)))
                  (if boxed
                      (car boxed)
                      (if (and (eq? nop head) (eq? nargs args))
                          expr
                          (cons nop nargs))))
                (if (and (eq? nop head) (eq? nargs args))
                    expr
                    (cons nop nargs))))))))))

(define (cp0-opt ir)
  (cp0-opt-walk ir))

;;; -----------------------------------------------------------------------
;;; Small Accessor & Leaf Primitive Inlining (Issue #958)
;;; -----------------------------------------------------------------------

(define (cp0-collect-set!-vars expr acc)
  (cond
    ((not (pair? expr)) acc)
    ((eq? (car expr) 'quote) acc)
    ((and (eq? (car expr) 'set!) (pair? (cdr expr)) (symbol? (cadr expr)))
     (let ((acc1 (if (memq (cadr expr) acc) acc (cons (cadr expr) acc))))
       (if (pair? (cddr expr))
           (cp0-collect-set!-vars (caddr expr) acc1)
           acc1)))
    (else
     (cp0-collect-set!-vars (cdr expr) (cp0-collect-set!-vars (car expr) acc)))))

(define (cp0-collect-duplicate-defs defs)
  (cp0-collect-dup-defs-ht defs))

(define (cp0-declare-form? e)
  (and (pair? e) (eq? (car e) 'declare)))

(define (cp0-unwrap-accessor-body expr)
  (cond
    ((and (pair? expr) (eq? (car expr) 'begin) (pair? (cdr expr)))
     (let loop ((es (cdr expr)))
       (cond
         ((null? es) '(begin))
         ((cp0-declare-form? (car es)) (loop (cdr es)))
         ((null? (cdr es)) (cp0-unwrap-accessor-body (car es)))
         (else expr))))
    (else expr)))

(define (cp0-safe-accessor-prim? op)
  (case op
    ((car cdr caar cadr cdar cddr
      vector-ref vector-length string-length bytevector-length bytevector-u8-ref
      eq? eqv? pair? null? symbol? number? integer? fixnum? boolean?
      string? vector? bytevector? procedure? char? eof-object?
      not zero?)
     #t)
    (else #f)))

(define (cp0-proper-param-list? params)
  (and (list? params)
       (let ((n (length params)))
         (and (>= n 1) (<= n 2)))
       (let loop ((ps params))
         (or (null? ps)
             (and (symbol? (car ps))
                  (loop (cdr ps)))))))

(define (cp0-accessor-cost expr params self-name)
  (cond
    ((const? expr) 0)
    ((symbol? expr)
     (if (memq expr params) 0 #f))
    ((and (pair? expr) (list? expr))
     (let ((op (car expr)))
       (if (and (symbol? op)
                (not (eq? op self-name))
                (not (memq op params))
                (cp0-safe-accessor-prim? op))
           (let loop ((args (cdr expr)) (total 1))
             (cond
               ((> total 2) #f)
               ((null? args) total)
               (else
                (let ((c (cp0-accessor-cost (car args) params self-name)))
                  (if (or (not c) (> (+ total c) 2))
                      #f
                      (loop (cdr args) (+ total c)))))))
           #f)))
    (else #f)))

(define (cp0-collect-expr-ops expr acc)
  (cond
    ((const? expr) acc)
    ((symbol? expr) acc)
    ((pair? expr)
     (let ((op (car expr)))
       (let loop ((args (cdr expr))
                  (cur (if (and (symbol? op) (not (memq op acc)))
                           (cons op acc)
                           acc)))
         (if (null? args)
             cur
             (loop (cdr args) (cp0-collect-expr-ops (car args) cur))))))
    (else acc)))

(define (cp0-str-has-substr? str sub)
  (let ((slen (string-length str))
        (sublen (string-length sub)))
    (if (> sublen slen)
        #f
        (let loop ((i 0))
          (if (> (+ i sublen) slen)
              #f
              (let cmp ((j 0))
                (cond
                  ((= j sublen) #t)
                  ((char=? (string-ref str (+ i j)) (string-ref sub j)) (cmp (+ j 1)))
                  (else (loop (+ i 1))))))))))

(define (cp0-asm-or-runtime-stub-name? sym)
  (if (not (symbol? sym))
      #f
      (or (memq sym '(sys-clock-gettime-monotonic gc-current-heap-bytes gc-reclaim-if-over! sys-getenv current-jiffy jiffies-per-second))
          (let ((s (symbol->string sym)))
            (or (cp0-str-has-substr? s "%asm-")
                (cp0-str-has-substr? s "%sys-")
                (cp0-str-has-substr? s "%init-worker-tls")
                (cp0-str-has-substr? s "%synapse-safepoint-poll!")
                (cp0-str-has-substr? s "%safepoint-poll!"))))))

(define (cp0-inlineable-lambda? name rhs mutated-vars dup-defs)
  (and (symbol? name)
       (not (cp0-asm-or-runtime-stub-name? name))
       (not (memq name mutated-vars))
       (not (memq name dup-defs))
       (pair? rhs)
       (eq? (car rhs) 'lambda)
       (pair? (cdr rhs))
       (cp0-proper-param-list? (cadr rhs))
       (pair? (cddr rhs))
       (let* ((params (cadr rhs))
              (raw-body (cddr rhs))
              (clean-list (let strip ((es raw-body))
                            (if (and (pair? es) (cp0-declare-form? (car es)))
                                (strip (cdr es))
                                es)))
              (single-body (if (and (pair? clean-list) (null? (cdr clean-list)))
                               (cp0-unwrap-accessor-body (car clean-list))
                               #f))
              (cost (and single-body
                         (pair? single-body)
                         (cp0-accessor-cost single-body params name))))
         (and cost
              (<= cost 2)
              (list name params single-body (cp0-collect-expr-ops single-body '()))))))

(define (cp0-any-memq? needles haystack)
  (let loop ((ns needles))
    (and (pair? ns)
         (or (memq (car ns) haystack)
             (loop (cdr ns))))))

(define (cp0-filter-shadowed-env env names)
  (cond
    ((null? env) '())
    ((null? names) env)
    (else
     (let loop ((es env) (acc '()) (changed? #f))
       (cond
         ((null? es) (if changed? (reverse acc) env))
         ((memq (caar es) names) (loop (cdr es) acc #t))
         (else (loop (cdr es) (cons (car es) acc) changed?)))))))

(define (cp0-lambda-formal-syms formals)
  (let loop ((f formals) (acc '()))
    (cond
      ((null? f) acc)
      ((symbol? f) (cons f acc))
      ((pair? f)
       (if (symbol? (car f))
           (loop (cdr f) (cons (car f) acc))
           (loop (cdr f) acc)))
      (else acc))))

(define (cp0-subst-params expr subst)
  (cond
    ((const? expr) expr)
    ((symbol? expr)
     (let ((entry (assq expr subst)))
       (if entry (cdr entry) expr)))
    ((pair? expr)
     (cons (car expr)
           (map (lambda (a) (cp0-subst-params a subst)) (cdr expr))))
    (else expr)))

(define (cp0-all-atomic-exprs? args)
  (let loop ((as args))
    (or (null? as)
        (and (atomic-expr? (car as))
             (loop (cdr as))))))

(define (cp0-expand-accessor-call entry args shadowed)
  (let ((params (cadr entry))
        (body (caddr entry))
        (ops (cadddr entry)))
    (if (and (= (length args) (length params))
             (not (cp0-any-memq? ops shadowed)))
        (if (cp0-all-atomic-exprs? args)
            (cp0-subst-params body (let loop ((ps params) (as args) (acc '()))
                                     (if (null? ps)
                                         (reverse acc)
                                         (loop (cdr ps) (cdr as) (cons (cons (car ps) (car as)) acc)))))
            (let loop ((ps params) (as args) (bindings '()) (subst '()))
              (if (null? ps)
                  (let ((body-sub (cp0-subst-params body subst)))
                    (if (null? bindings)
                        body-sub
                        (list 'let (reverse bindings) body-sub)))
                  (let ((p (car ps))
                        (a (car as)))
                    (if (const? a)
                        (loop (cdr ps) (cdr as) bindings (cons (cons p a) subst))
                        (let ((tmp (unique-symbol "__cp0_inl_")))
                          (loop (cdr ps) (cdr as)
                                (cons (list tmp a) bindings)
                                (cons (cons p tmp) subst))))))))
        #f)))

(define (cp0-inline-walk-list es inline-env shadowed)
  (let loop ((rem es) (rev '()) (changed? #f))
    (if (null? rem)
        (if changed? (reverse rev) es)
        (let* ((e (car rem))
               (ne (cp0-inline-walk e inline-env shadowed)))
          (loop (cdr rem) (cons ne rev) (or changed? (not (eq? ne e))))))))

(define (cp0-harvest-defs defs base-env mutated-vars dup-defs shadowed)
  (let round-loop ((round 0) (cur-env base-env))
    (if (>= round 2)
        cur-env
        (let def-loop ((ds defs) (acc cur-env) (added? #f))
          (if (null? ds)
              (if added?
                  (round-loop (+ round 1) acc)
                  acc)
              (let ((d (car ds)))
                (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)) (symbol? (cadr d)))
                    (let ((name (cadr d))
                          (rhs (caddr d)))
                      (if (or (assq name acc)
                              (cp0-asm-or-runtime-stub-name? name)
                              (memq name mutated-vars)
                              (memq name dup-defs)
                              (not (and (pair? rhs)
                                        (eq? (car rhs) 'lambda)
                                        (pair? (cdr rhs))
                                        (cp0-proper-param-list? (cadr rhs)))))
                          (def-loop (cdr ds) acc added?)
                          (let* ((opt-rhs (cp0-inline-walk rhs acc shadowed))
                                 (info (cp0-inlineable-lambda? name opt-rhs mutated-vars dup-defs)))
                            (if info
                                (def-loop (cdr ds) (cons info acc) #t)
                                (def-loop (cdr ds) acc added?)))))
                    (def-loop (cdr ds) acc added?))))))))

(define (cp0-harvest-letrec-defs bindings base-env mutated-vars shadowed)
  (let loop ((bs bindings) (acc base-env))
    (if (null? bs)
        acc
        (let* ((b (car bs))
               (name (car b))
               (rhs (cadr b)))
          (if (or (memq name mutated-vars) (assq name acc))
              (loop (cdr bs) acc)
              (let* ((opt-rhs (cp0-inline-walk rhs acc shadowed))
                     (info (cp0-inlineable-lambda? name opt-rhs mutated-vars '())))
                (if info
                    (loop (cdr bs) (cons info acc))
                    (loop (cdr bs) acc))))))))

(define (cp0-inline-walk expr inline-env shadowed)
  (cond
    ((not (pair? expr)) expr)
    ((const? expr) expr)
    (else
     (let ((head (car expr)))
       (cond
         ((or (eq? head 'quote) (eq? head 'declare))
          expr)
         ((and (eq? head '%program) (pair? (cdr expr)) (pair? (cddr expr)))
          (let* ((defs (cadr expr))
                 (main-body (caddr expr))
                 (mutated (cp0-collect-set!-vars main-body (cp0-collect-set!-vars defs '())))
                 (dups (cp0-collect-duplicate-defs defs))
                 (prog-env (cp0-harvest-defs defs inline-env mutated dups shadowed))
                 (mask-pair (frontend-dirty-mask))
                 (mask-vec (and (pair? mask-pair) (car mask-pair)))
                 (main-dirty? (if (pair? mask-pair) (cdr mask-pair) #t))
                 (use-mask? (and (vector? mask-vec) (= (vector-length mask-vec) (length defs))))
                 (new-defs
                  (let dloop ((ds defs) (i 0) (rev '()) (changed? #f))
                    (if (null? ds)
                        (if changed? (reverse rev) defs)
                        (let ((d (car ds)))
                          (if (and use-mask? (not (vector-ref mask-vec i)))
                              (dloop (cdr ds) (+ i 1) (cons d rev) changed?)
                              (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)))
                                  (let* ((name (cadr d))
                                         (rhs (caddr d))
                                         (nrhs (cp0-inline-walk rhs prog-env shadowed))
                                         (nd (if (eq? nrhs rhs) d (list 'define name nrhs))))
                                    (dloop (cdr ds) (+ i 1) (cons nd rev) (or changed? (not (eq? nd d)))))
                                  (let ((nd (cp0-inline-walk d prog-env shadowed)))
                                    (dloop (cdr ds) (+ i 1) (cons nd rev) (or changed? (not (eq? nd d)))))))))))
                 (new-main (if main-dirty? (cp0-inline-walk main-body prog-env shadowed) main-body)))
            (if (and (eq? new-defs defs) (eq? new-main main-body))
                expr
                (list '%program new-defs new-main))))
         ((and (eq? head 'lambda) (pair? (cdr expr)))
          (let* ((formals (cadr expr))
                 (bodies (cddr expr))
                 (f-syms (cp0-lambda-formal-syms formals))
                 (inner-env (cp0-filter-shadowed-env inline-env f-syms))
                 (inner-shadow (append f-syms shadowed))
                 (new-bodies (cp0-inline-walk-list bodies inner-env inner-shadow)))
            (if (eq? new-bodies bodies)
                expr
                (cons 'lambda (cons formals new-bodies)))))
         ((and (eq? head 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
          (let* ((bindings (cadr expr))
                 (bodies (cddr expr))
                 (new-bindings
                  (let bloop ((bs bindings) (rev '()) (changed? #f))
                    (if (null? bs)
                        (if changed? (reverse rev) bindings)
                        (let* ((b (car bs))
                               (nrhs (cp0-inline-walk (cadr b) inline-env shadowed))
                               (nb (if (eq? nrhs (cadr b)) b (list (car b) nrhs))))
                          (bloop (cdr bs) (cons nb rev) (or changed? (not (eq? nb b))))))))
                 (bound-vars (map car* bindings))
                 (inner-env (cp0-filter-shadowed-env inline-env bound-vars))
                 (inner-shadow (append bound-vars shadowed))
                 (new-bodies (cp0-inline-walk-list bodies inner-env inner-shadow)))
            (if (and (eq? new-bindings bindings) (eq? new-bodies bodies))
                expr
                (cons 'let (cons new-bindings new-bodies)))))
         ((and (eq? head 'letrec) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
          (let* ((bindings (cadr expr))
                 (bodies (cddr expr))
                 (bound-vars (map car* bindings))
                 (mutated (cp0-collect-set!-vars bodies (cp0-collect-set!-vars bindings '())))
                 (base-env (cp0-filter-shadowed-env inline-env bound-vars))
                 (inner-shadow (append bound-vars shadowed))
                 (rec-env (cp0-harvest-letrec-defs bindings base-env mutated inner-shadow))
                 (new-bindings
                  (let bloop ((bs bindings) (rev '()) (changed? #f))
                    (if (null? bs)
                        (if changed? (reverse rev) bindings)
                        (let* ((b (car bs))
                               (nrhs (cp0-inline-walk (cadr b) rec-env inner-shadow))
                               (nb (if (eq? nrhs (cadr b)) b (list (car b) nrhs))))
                          (bloop (cdr bs) (cons nb rev) (or changed? (not (eq? nb b))))))))
                 (new-bodies (cp0-inline-walk-list bodies rec-env inner-shadow)))
            (if (and (eq? new-bindings bindings) (eq? new-bodies bodies))
                expr
                (cons 'letrec (cons new-bindings new-bodies)))))
         ((and (eq? head 'set!) (pair? (cdr expr)) (pair? (cddr expr)))
          (let ((nval (cp0-inline-walk (caddr expr) inline-env shadowed)))
            (if (eq? nval (caddr expr))
                expr
                (list 'set! (cadr expr) nval))))
         ((memq head '(if begin))
          (let ((new-rest (cp0-inline-walk-list (cdr expr) inline-env shadowed)))
            (if (eq? new-rest (cdr expr))
                expr
                (cons head new-rest))))
         (else
          (let* ((new-op (if (symbol? head) head (cp0-inline-walk head inline-env shadowed)))
                 (new-args (cp0-inline-walk-list (cdr expr) inline-env shadowed))
                 (entry (and (symbol? head)
                             (assq head inline-env)))
                 (expanded (and entry (cp0-expand-accessor-call entry new-args shadowed))))
            (cond
              (expanded expanded)
              ((and (eq? new-op head) (eq? new-args (cdr expr))) expr)
              (else (cons new-op new-args))))))))))

(define (cp0-inline-accessors form)
  (cp0-inline-walk form '() '()))

(define (cp0-expr expr)
  (cp0-opt (cp0-inline-accessors expr)))

;;; Top-level entrypoint for CP0 optimization
(define (cp0-optimize form)
  (cp0-opt (cp0-inline-accessors form)))

