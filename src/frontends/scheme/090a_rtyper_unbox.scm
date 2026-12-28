;;; =======================================================================
;;; Proteus Compiler Pass 090a: Representation Typer & Unboxing Core
;;; Extracted from 090_rtyper.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; =======================================================================
;;; Proteus Compiler Pass 5b: S-RTyper (Representation Typer & Unboxing Lowering)
;;; Conforms to DSN-33 Architecture Specification & Issue #518
;;; Note: Lowers high-level abstract types (inferred by S-Annotator Pass 4b)
;;;       to concrete hardware representations (%raw-i64, untagged registers).
;;;       Eliminates sar/sal tagging overhead in pure arithmetic loops and
;;;       inserts explicit boxing/unboxing boundaries at Scheme dynamic edges.
;;; =======================================================================

(define *unboxed-functions* (cons '() '()))
(define *unboxed-ret-functions* (cons '() '()))
(define *unboxed-flonum-functions* (cons '() '()))
(define *rtyper-unboxed-flonum-enabled* (cons #f '()))
(define (rtyper-unboxed-flonum-enabled?) (car *rtyper-unboxed-flonum-enabled*))
(define (set-rtyper-unboxed-flonum-enabled! val)
  (set-car! *rtyper-unboxed-flonum-enabled* (if val #t #f)))
(define *rtyper-fact-bucket-count* 256)
(define *rtyper-facts* (make-vector 256 '()))

(define (rtyper-fact-bucket-idx sym)
  (modulo (symbol->hash-idx sym) *rtyper-fact-bucket-count*))

(define (reset-rtyper!)
  (set-car! *unboxed-functions* '())
  (set-car! *unboxed-ret-functions* '())
  (set-car! *unboxed-flonum-functions* '())
  (let loop ((i 0))
    (if (< i *rtyper-fact-bucket-count*)
        (begin
          (vector-set! *rtyper-facts* i '())
          (loop (+ i 1))))))

(define (rtyper-current-repr-requires-boxing?)
  (repr-requires-boxing? (current-value-repr)))

(define (rtyper-wrap-box-fixnum expr)
  (if (rtyper-current-repr-requires-boxing?)
      (list '%box-fixnum expr)
      expr))

(define (rtyper-wrap-unbox-fixnum expr)
  (if (rtyper-current-repr-requires-boxing?)
      (list '%unbox-fixnum expr)
      expr))

(define (record-rtyper-fact! var fact)
  (let ((idx (rtyper-fact-bucket-idx var)))
    (vector-set! *rtyper-facts* idx
                 (cons (cons var fact) (vector-ref *rtyper-facts* idx)))))

(define (get-rtyper-fact var)
  (let ((e (assq var (vector-ref *rtyper-facts* (rtyper-fact-bucket-idx var)))))
    (if e (cdr e) #f)))

(define (record-unboxed-fn! name)
  (set-car! *unboxed-functions* (cons name (car *unboxed-functions*))))

(define (unboxed-fn? name)
  (memq name (car *unboxed-functions*)))

(define (record-unboxed-ret-fn! name)
  (set-car! *unboxed-ret-functions* (cons name (car *unboxed-ret-functions*))))

(define (unboxed-ret-fn? name)
  (memq name (car *unboxed-ret-functions*)))

(define (record-unboxed-flonum-fn! name)
  (if (not (memq name (car *unboxed-flonum-functions*)))
      (set-car! *unboxed-flonum-functions* (cons name (car *unboxed-flonum-functions*)))))

(define (unboxed-flonum-fn? name)
  (if (memq name (car *unboxed-flonum-functions*)) #t #f))

(define (rtyper-wrap-box-flonum expr)
  (if (and (pair? expr) (eq? (car expr) '%unbox-flonum) (pair? (cdr expr)))
      (cadr expr)
      (list '%box-flonum expr)))

(define (rtyper-wrap-unbox-flonum expr)
  (if (and (pair? expr) (eq? (car expr) '%box-flonum) (pair? (cdr expr)))
      (cadr expr)
      (list '%unbox-flonum expr)))

(define (rtyper-raw-flonum-expr? expr)
  (and (pair? expr)
       (memq (car expr) '(%fadd %fsub %fmul %fdiv %unbox-flonum))
       #t))

(define (rtyper-flonum-op->raw op)
  (case op
    ((fl+) '%fadd)
    ((fl-) '%fsub)
    ((fl*) '%fmul)
    ((fl/) '%fdiv)
    (else #f)))

(define (rtyper-flonum-binop op e1 e2)
  (let ((raw-op (rtyper-flonum-op->raw op)))
    (if raw-op
        (rtyper-wrap-box-flonum
          (list raw-op
                (rtyper-wrap-unbox-flonum e1)
                (rtyper-wrap-unbox-flonum e2)))
        (list op e1 e2))))

(define (rtyper-pure-flonum-expr? expr allowed-fns depth)
  (cond
    ((> depth 32) #f)
    ((and (number? expr) (inexact? expr)) #t)
    ((symbol? expr) #t)
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'if)
     (and (= (length expr) 4)
          (rtyper-pure-flonum-expr? (caddr expr) allowed-fns (+ depth 1))
          (rtyper-pure-flonum-expr? (cadddr expr) allowed-fns (+ depth 1))))
    ((eq? (car expr) 'let)
     (and (list? (cadr expr))
          (let loop ((bs (cadr expr)))
            (or (null? bs)
                (and (rtyper-pure-flonum-expr? (cadr (car bs)) allowed-fns (+ depth 1))
                     (loop (cdr bs)))))
          (rtyper-pure-flonum-expr? (caddr expr) allowed-fns (+ depth 1))))
    ((memq (car expr) '(fl+ fl- fl* fl/ %fadd %fsub %fmul %fdiv %box-flonum %unbox-flonum))
     (let loop ((as (cdr expr)))
       (or (null? as)
           (and (rtyper-pure-flonum-expr? (car as) allowed-fns (+ depth 1))
                (loop (cdr as))))))
    ((memq (car expr) allowed-fns)
     (let loop ((as (cdr expr)))
       (or (null? as)
           (and (rtyper-pure-flonum-expr? (car as) allowed-fns (+ depth 1))
                (loop (cdr as))))))
    (else #f)))

(define (rtyper-has-flonum-op? expr)
  (cond
    ((not (pair? expr)) #f)
    ((memq (car expr) '(fl+ fl- fl* fl/ %fadd %fsub %fmul %fdiv)) #t)
    (else (or (rtyper-has-flonum-op? (car expr))
              (rtyper-has-flonum-op? (cdr expr))))))

(define (find-pure-flonum-fns candidate-defs)
  (let* ((cand-names (map car* candidate-defs)))
    (let loop ((cs candidate-defs) (acc '()))
      (if (null? cs)
          (reverse acc)
          (let* ((c (car cs))
                 (fn-name (car c))
                 (lbody (caddr c)))
            (if (and (rtyper-has-flonum-op? lbody)
                     (rtyper-pure-flonum-expr? lbody cand-names 0))
                (loop (cdr cs) (cons fn-name acc))
                (loop (cdr cs) acc)))))))

(define (unboxed-box-ret-call? op unboxed-fns)
  (let loop ((fs unboxed-fns))
    (cond
      ((null? fs) #f)
      ((and (pair? (car fs)) (eq? (caar fs) '%box-ret) (eq? (cdar fs) op)) #t)
      (else (loop (cdr fs))))))

(define (rtyper-raw-value-expr? expr raw-env)
  (cond
    ((symbol? expr) (raw-var? expr raw-env))
    ((not (pair? expr)) #f)
    ((memq (car expr) '(%raw-add %raw-sub %raw-mul %unbox-fixnum)) #t)
    ((and (symbol? (car expr)) (unboxed-ret-fn? (car expr))) #t)
    ((eq? (car expr) 'let)
     (rtyper-raw-value-expr? (caddr expr) raw-env))
    ((eq? (car expr) 'if)
     (and (rtyper-raw-value-expr? (caddr expr) raw-env)
          (pair? (cdddr expr))
          (rtyper-raw-value-expr? (cadddr expr) raw-env)))
    ((eq? (car expr) 'begin)
     (let loop ((es (cdr expr)))
       (if (null? (cdr es))
           (rtyper-raw-value-expr? (car es) raw-env)
           (loop (cdr es)))))
    (else #f)))

(define (raw-var? var raw-env)
  (memq var raw-env))

(define (fixnum-test-var test)
  (cond
    ((symbol? test)
     (let ((fact (get-rtyper-fact test)))
       (if fact (fixnum-test-var fact) #f)))
    ((and (pair? test) (memq (car test) '(fixnum? integer? number?)) (pair? (cdr test)) (symbol? (cadr test)))
     (cadr test))
    (else #f)))

(define (%rtyper-exact-fixnum? x)
  (and (integer? x)
       (exact? x)
       (let ((q (quotient x 1073741824)))
         (and (<= q 2147483647)
              (or (> q -2147483648)
                  (and (= q -2147483648) (= (remainder x 1073741824) 0)))))))

(define (fold-type-pred op arg)
  (case op
    ((fixnum? integer? number?)
     (cond ((%rtyper-exact-fixnum? arg) #t)
           ((or (string? arg) (boolean? arg) (null? arg) (pair? arg)) #f)
           (else 'unknown)))
    ((string?)
     (cond ((string? arg) #t)
           ((or (%rtyper-exact-fixnum? arg) (boolean? arg) (null? arg) (pair? arg)) #f)
           (else 'unknown)))
    ((boolean?)
     (cond ((boolean? arg) #t)
           ((or (%rtyper-exact-fixnum? arg) (string? arg) (null? arg) (pair? arg)) #f)
           (else 'unknown)))
    ((null?)
     (cond ((null? arg) #t)
           ((or (%rtyper-exact-fixnum? arg) (string? arg) (boolean? arg) (pair? arg)) #f)
           (else 'unknown)))
    ((pair?)
     (cond ((pair? arg) #t)
           ((or (%rtyper-exact-fixnum? arg) (string? arg) (boolean? arg) (null? arg)) #f)
           (else 'unknown)))
    ((zero?)
     (cond ((%rtyper-exact-fixnum? arg) (if (= arg 0) #t #f))
           (else 'unknown)))
    (else 'unknown)))

(define (specialize-var-in-body body var val)
  (cond
    ((eq? body var) val)
    ((not (pair? body)) body)
    ((eq? (car body) 'quote) body)
    ;; Type predicate test on var
    ((and (memq (car body) '(fixnum? integer? number? string? boolean? null? pair? zero?))
          (pair? (cdr body))
          (eq? (cadr body) var))
     (let ((folded (fold-type-pred (car body) val)))
       (if (eq? folded 'unknown)
           (list (car body) (specialize-var-in-body (cadr body) var val))
           folded)))
    ;; Conditional branch pruning
    ((eq? (car body) 'if)
     (let* ((test (specialize-var-in-body (cadr body) var val))
            (then (specialize-var-in-body (caddr body) var val))
            (else-part (if (null? (cdddr body)) #f (specialize-var-in-body (cadddr body) var val))))
       (cond
         ((eq? test #t) then)
         ((eq? test #f) else-part)
         (else (list 'if test then else-part)))))
    (else
     (cons (specialize-var-in-body (car body) var val)
           (specialize-var-in-body (cdr body) var val)))))


(define (pure-int-expr? expr fn-name-or-names int-vars bool-vars depth)
  (cond
    ((> depth 40) #f)
    ((%rtyper-exact-fixnum? expr) (and (<= expr 536870911) (>= expr -536870911)))
    ((symbol? expr) (memq expr int-vars))
    ((not (pair? expr)) #f)
    ((rtyper-safepoint-poll-form? expr) #t)
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'begin)
          (let loop ((es (cdr expr)))
            (if (null? es)
                #t
                (and (pure-int-expr? (car es) fn-name-or-names int-vars bool-vars (+ depth 1))
                     (loop (cdr es))))))
         ((eq? op 'if)
          (let ((test (cadr expr))
                (then (caddr expr))
                (else-opt (cdddr expr)))
            (and (pair? else-opt)
                 (or (and (symbol? test) (memq test bool-vars))
                     (pure-int-cmp-expr? test int-vars))
                 (pure-int-expr? then fn-name-or-names int-vars bool-vars (+ depth 1))
                 (pure-int-expr? (car else-opt) fn-name-or-names int-vars bool-vars (+ depth 1)))))
         ((eq? op 'let)
          (let ((bindings (cadr expr))
                (body (caddr expr)))
            (let loop ((bs bindings) (ivs int-vars) (bvs bool-vars))
              (if (null? bs)
                  (pure-int-expr? body fn-name-or-names ivs bvs (+ depth 1))
                  (let* ((b (car bs))
                         (v (car b))
                         (rhs (cadr b)))
                    (cond
                      ((rtyper-safepoint-poll-form? rhs)
                       (loop (cdr bs) ivs bvs))
                      ((pure-int-cmp-expr? rhs ivs)
                       (loop (cdr bs) ivs (cons v bvs)))
                      ((pure-int-expr? rhs fn-name-or-names ivs bvs (+ depth 1))
                       (loop (cdr bs) (cons v ivs) bvs))
                      (else #f)))))))
         ((memq op '(+ - * %raw-add %raw-sub %raw-mul))
          (and (= (length expr) 3)
               (pure-int-expr? (cadr expr) fn-name-or-names int-vars bool-vars (+ depth 1))
               (pure-int-expr? (caddr expr) fn-name-or-names int-vars bool-vars (+ depth 1))))
         ((if (pair? fn-name-or-names) (memq op fn-name-or-names) (eq? op fn-name-or-names))
          (let loop ((as (cdr expr)))
            (if (null? as)
                #t
                (and (pure-int-expr? (car as) fn-name-or-names int-vars bool-vars (+ depth 1))
                     (loop (cdr as))))))
         (else #f))))))

(define (rtyper-let-binds-var? name bindings)
  (let loop ((bs bindings))
    (cond
      ((null? bs) #f)
      ((and (pair? (car bs)) (eq? (caar bs) name)) #t)
      (else (loop (cdr bs))))))

(define (fn-escapes-in-expr? fn-name expr)
  (cond
    ((symbol? expr) (eq? expr fn-name))
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((eq? (car expr) 'define)
     (let ((body (cddr expr)))
       (let loop ((es body))
         (if (null? es) #f
             (or (fn-escapes-in-expr? fn-name (car es))
                 (loop (cdr es)))))))
    ((eq? (car expr) 'let)
     (or (let loop ((bs (cadr expr)))
           (if (null? bs) #f
               (or (fn-escapes-in-expr? fn-name (cadar bs))
                   (loop (cdr bs)))))
         (if (rtyper-let-binds-var? fn-name (cadr expr))
             #f
             (fn-escapes-in-expr? fn-name (caddr expr)))))
    ((eq? (car expr) 'if)
     (or (fn-escapes-in-expr? fn-name (cadr expr))
         (fn-escapes-in-expr? fn-name (caddr expr))
         (if (null? (cdddr expr)) #f (fn-escapes-in-expr? fn-name (cadddr expr)))))
    ((eq? (car expr) 'begin)
     (let loop ((es (cdr expr)))
       (if (null? es) #f
           (or (fn-escapes-in-expr? fn-name (car es))
               (loop (cdr es))))))
    ((eq? (car expr) 'lambda)
     (if (memq fn-name (cadr expr))
         #f
         (occurs-in? fn-name (caddr expr))))
    (else
     (if (eq? (car expr) fn-name)
         (let loop ((as (cdr expr)))
           (if (null? as) #f
               (or (fn-escapes-in-expr? fn-name (car as))
                   (loop (cdr as)))))
         (or (fn-escapes-in-expr? fn-name (car expr))
             (let loop ((as (cdr expr)))
               (if (null? as) #f
                   (or (fn-escapes-in-expr? fn-name (car as))
                       (loop (cdr as))))))))))

(define (pure-int-known-fn? fn-name params lbody body-or-env known-fns)
  (and (pair? params)
       (let loop ((ps params))
         (if (null? ps) #t
             (and (occurs-in? (car ps) lbody)
                  (loop (cdr ps)))))
       (not (fn-escapes-in-expr? fn-name lbody))
       (not (fn-escapes-in-expr? fn-name body-or-env))
       (pure-int-expr? lbody (if (pair? known-fns) (cons fn-name known-fns) fn-name) params '() 0)))

(define (pure-int-recursive-fn? fn-name params lbody body)
  (pure-int-known-fn? fn-name params lbody body '()))

(define (rtyper-valid-int-params? params)
  (and (pair? params)
       (let loop ((ps params))
         (cond
           ((null? ps) #t)
           ((and (pair? ps) (symbol? (car ps))) (loop (cdr ps)))
           (else #f)))))

(define (rtyper-all-params-occur? params lbody)
  (let loop ((ps params))
    (if (null? ps) #t
        (and (occurs-in? (car ps) lbody)
             (loop (cdr ps))))))

(define (rtyper-prune-pure-cands active-cands known-pure-fns)
  (let prune-loop ((cands active-cands))
    (if (null? cands)
        '()
        (let* ((active-names (map car* cands))
               (allowed-fns (append active-names known-pure-fns))
               (survivors
                (let filter-loop ((cs cands) (acc '()))
                  (if (null? cs) (reverse acc)
                      (let* ((c (car cs))
                             (fn-name (car c))
                             (params (cadr c))
                             (lbody (caddr c)))
                        (if (pure-int-expr? lbody (cons fn-name allowed-fns) params '() 0)
                            (filter-loop (cdr cs) (cons c acc))
                            (filter-loop (cdr cs) acc)))))))
          (cond
            ((null? survivors) '())
            ((= (length survivors) (length cands)) survivors)
            (else (prune-loop survivors)))))))

;;; Fixed-Point Iterative Pruning for Interprocedural Unboxing
;;; Check local purity & self-escape BEFORE O(F*N) full-program escape scan.
(define (find-pure-int-fns candidate-defs scope-exprs known-pure-fns)
  (let* ((param-cands
          (let loop ((cs candidate-defs) (acc '()))
            (if (null? cs) (reverse acc)
                (let ((c (car cs)))
                  (if (rtyper-valid-int-params? (cadr c))
                      (loop (cdr cs) (cons c acc))
                      (loop (cdr cs) acc))))))
         (init-allowed (append (map car* param-cands) known-pure-fns))
         (local-cands
          (let loop ((cs param-cands) (acc '()))
            (if (null? cs) (reverse acc)
                (let* ((c (car cs))
                       (fn-name (car c))
                       (params (cadr c))
                       (lbody (caddr c)))
                  (if (and (pure-int-expr? lbody (cons fn-name init-allowed) params '() 0)
                           (rtyper-all-params-occur? params lbody)
                           (not (fn-escapes-in-expr? fn-name lbody))
                           (not (expr-has-non-fixnum-number? lbody))
                           (not (expr-has-non-fixnum-number? scope-exprs))
                           (or (not (occurs-in? '* lbody))
                               (and (not (expr-has-int-gt? lbody 20))
                                    (not (expr-has-int-gt? scope-exprs 20)))))
                      (loop (cdr cs) (cons c acc))
                      (loop (cdr cs) acc))))))
         (local-survivors (rtyper-prune-pure-cands local-cands known-pure-fns)))
    (if (null? local-survivors)
        '()
        (let ((non-escaping
               (let loop ((cs local-survivors) (acc '()))
                 (if (null? cs) (reverse acc)
                     (let* ((c (car cs))
                            (fn-name (car c)))
                       (if (let esc-loop ((es scope-exprs))
                             (if (null? es) #f
                                 (or (fn-escapes-in-expr? fn-name (car es))
                                     (esc-loop (cdr es)))))
                           (loop (cdr cs) acc)
                           (loop (cdr cs) (cons c acc))))))))
          (cond
            ((null? non-escaping) '())
            ((= (length non-escaping) (length local-survivors))
             (map car* non-escaping))
            (else
             (map car* (rtyper-prune-pure-cands non-escaping known-pure-fns))))))))

;;; Ensures integer constants at exit branches of an unboxed-return function are raw
(define (unbox-const-exit expr)
  (cond
    ((%rtyper-exact-fixnum? expr)
     (list '%unbox-fixnum expr))
    ((not (pair? expr))
     expr)
    ((eq? (car expr) 'if)
     (let ((test (cadr expr))
           (then (caddr expr))
           (else-part (if (null? (cdddr expr)) '() (cadddr expr))))
       (list 'if test
             (unbox-const-exit then)
             (if (null? else-part) '() (unbox-const-exit else-part)))))
    ((eq? (car expr) 'let)
     (list 'let (cadr expr) (unbox-const-exit (caddr expr))))
    ((eq? (car expr) 'begin)
     (let loop ((rest (cdr expr)) (acc '()))
       (if (null? (cdr rest))
           (cons 'begin (append (reverse acc) (list (unbox-const-exit (car rest)))))
           (loop (cdr rest) (cons (car rest) acc)))))
    (else expr)))

;;; Traverses loop body to box any raw loop-variable returned at loop exit boundaries
(define (box-raw-exit expr raw-vars fn-name)
  (cond
    ((not (pair? expr))
     (if (and (symbol? expr) (memq expr raw-vars))
         (list '%box-fixnum expr)
         expr))
    ((eq? (car expr) fn-name)
     ;; Tail-recursive loop jump: keep unboxed raw integers
     expr)
    ((eq? (car expr) '%box-fixnum)
     expr)
    ((memq (car expr) '(%raw-add %raw-sub %raw-mul))
     (list '%box-fixnum expr))
    ((eq? (car expr) 'if)
     (let ((test (cadr expr))
           (then (caddr expr))
           (else-part (if (null? (cdddr expr)) '() (cadddr expr))))
       (list 'if test
             (box-raw-exit then raw-vars fn-name)
             (if (null? else-part) '() (box-raw-exit else-part raw-vars fn-name)))))
    ((eq? (car expr) 'let)
     (let* ((bindings (cadr expr))
            (body (caddr expr))
            (ext-raw (let loop ((bs bindings) (acc raw-vars))
                       (if (null? bs) acc
                           (let ((b (car bs)))
                             (if (rtyper-raw-value-expr? (cadr b) acc)
                                 (loop (cdr bs) (cons (car b) acc))
                                 (loop (cdr bs) acc)))))))
       (list 'let bindings (box-raw-exit body ext-raw fn-name))))
    ((eq? (car expr) 'begin)
     (let ((stmts (cdr expr)))
       (let loop ((rest stmts) (acc '()))
         (if (null? (cdr rest))
             (cons 'begin (append (reverse acc) (list (box-raw-exit (car rest) raw-vars fn-name))))
             (loop (cdr rest) (cons (car rest) acc))))))
    (else
     expr)))

(define (rtyper-box-if-raw expr raw-env)
  (if (rtyper-raw-value-expr? expr raw-env)
      (list '%box-fixnum expr)
      expr))

;;; Lowers binary arithmetic operators to raw integer primitives when operands are raw
(define (rtyper-binop op e1 e2 raw-env)
  (cond
    ((memq op '(+ - *))
     (let ((raw1? (or (and (%rtyper-exact-fixnum? e1) (<= e1 536870911) (>= e1 -536870911))
                      (rtyper-raw-value-expr? e1 raw-env)))
           (raw2? (or (and (%rtyper-exact-fixnum? e2) (<= e2 536870911) (>= e2 -536870911))
                      (rtyper-raw-value-expr? e2 raw-env))))
       (if (and raw1? raw2?)
           (case op
             ((+) (list '%raw-add e1 e2))
             ((-) (list '%raw-sub e1 e2))
             ((*) (list '%raw-mul e1 e2)))
           (list op (rtyper-box-if-raw e1 raw-env) (rtyper-box-if-raw e2 raw-env)))))
    ((memq op '(= < <= > >=))
     (let ((raw1? (rtyper-raw-value-expr? e1 raw-env))
           (raw2? (rtyper-raw-value-expr? e2 raw-env)))
       (cond
         ((and raw1? raw2?)
          (list op e1 e2))
         ((and raw1? (%rtyper-exact-fixnum? e2))
          (list op e1 (list '%unbox-fixnum e2)))
         ((and (%rtyper-exact-fixnum? e1) raw2?)
          (list op (list '%unbox-fixnum e1) e2))
         ((or raw1? raw2?)
          (list op (rtyper-box-if-raw e1 raw-env) (rtyper-box-if-raw e2 raw-env)))
         (else
          (list op e1 e2)))))
    (else
     (list op (rtyper-box-if-raw e1 raw-env) (rtyper-box-if-raw e2 raw-env)))))

(define (rtyper-standard-let-bindings op bindings body raw-env unboxed-fns)
  (let* ((new-bindings
          (map (lambda (b)
                 (let ((v (car b)) (rhs (cadr b)))
                   (if (and (pair? rhs) (memq (car rhs) '(fixnum? integer? number?))
                            (pair? (cdr rhs)) (symbol? (cadr rhs)))
                       (record-rtyper-fact! v (cadr rhs)))
                   (list v (rtyper-expr-scoped rhs raw-env unboxed-fns))))
               bindings))
         ;; Extend raw-env with newly bound variables that hold raw values
         (extended-raw-env
          (let loop ((bs new-bindings) (acc raw-env))
            (if (null? bs) acc
                (let* ((b (car bs))
                       (var (car b))
                       (val (cadr b)))
                  (if (rtyper-raw-value-expr? val acc)
                      (loop (cdr bs) (cons var acc))
                      (loop (cdr bs) acc))))))
         (new-body (rtyper-expr-scoped body extended-raw-env unboxed-fns)))
    (list op new-bindings new-body)))

;;; Recursively rewrites ANF AST to Typed LIR representation
(define (rtyper-expr-scoped expr raw-env unboxed-fns)
    (cond
      ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'quote) expr)
         ((eq? op '%proof-seal)
          (let ((inner (proof-seal-inner expr)))
            (if (not (proof-valid-seal? expr))
                ;; CWE-807: Never elide checks on forged or deserialized seals
                (begin
                  (proof-report-forged-seal! expr)
                  (rtyper-expr-scoped inner raw-env unboxed-fns))
                (let ((uop (if (and (proof-seal-has-attr? expr ':bounds-checked)
                                    (pair? inner))
                               (case (car inner)
                                 ((vector-ref/checked) 'vector-ref)
                                 ((vector-set!/checked) 'vector-set!)
                                 ((string-ref/checked) 'string-ref)
                                 ((bytevector-u8-ref/checked) 'bytevector-u8-ref)
                                 (else #f))
                               #f)))
                  (if uop
                      (begin
                        (proof-record-scheme-bce!)
                        (let ((tok (proof-mint-bce-site-token! uop))
                              (lowered (rtyper-expr-scoped (cons uop (cdr inner)) raw-env unboxed-fns)))
                          (if (integer? tok)
                              (list 'begin (list '%pco-bce-site tok) lowered)
                              lowered)))
                      (rtyper-expr-scoped inner raw-env unboxed-fns))))))
         ((eq? op 'if)
          (let* ((test (cadr expr))
                 (then (caddr expr))
                 (else-expr (if (null? (cdddr expr)) '() (cadddr expr)))
                 (fvar (fixnum-test-var test)))
            (if (and fvar (not (raw-var? fvar raw-env)) (expr-has-arithmetic-on-var? then fvar))
                ;; Flow-sensitive narrowing: fvar is proven to be Fixnum in then-branch!
                ;; Unbox fvar at the then-branch boundary and lower internal arithmetic to raw ops.
                (let* ((then-raw-env (cons fvar raw-env))
                       (lowered-then (rtyper-expr-scoped then then-raw-env unboxed-fns))
                       (boxed-then (if (and (pair? lowered-then)
                                            (memq (car lowered-then) '(%raw-add %raw-sub %raw-mul)))
                                       (list '%box-fixnum lowered-then)
                                       (box-raw-exit lowered-then (list fvar) '%no-fn)))
                       (unboxed-then (list 'let (list (list fvar (list '%unbox-fixnum fvar))) boxed-then))
                       (r-test (rtyper-expr-scoped test raw-env unboxed-fns))
                       (r-else (if (null? else-expr) '() (rtyper-expr-scoped else-expr raw-env unboxed-fns))))
                  (if (null? r-else)
                      (list 'if r-test unboxed-then)
                      (list 'if r-test unboxed-then r-else)))
                ;; Standard if
                (let ((r-test (rtyper-expr-scoped test raw-env unboxed-fns))
                      (r-then (rtyper-expr-scoped then raw-env unboxed-fns))
                      (r-else (if (null? else-expr) '() (rtyper-expr-scoped else-expr raw-env unboxed-fns))))
                  (if (null? r-else)
                      (list 'if r-test r-then)
                      (list 'if r-test r-then r-else))))))
         ((eq? op 'begin)
          (cons 'begin (map (lambda (e) (rtyper-expr-scoped e raw-env unboxed-fns)) (cdr expr))))
         ((memq op '(let letrec))
          (let* ((bindings (cadr expr))
                 (body (caddr expr)))
            (cond
              ;; Path Splitting (合流点メッセージ分割 / Chambers & Ungar 1989):
              ;; When single binding is (v (if cond e1 e2)) and body has conditional/pred on v:
              ((and (eq? op 'let)
                    (= (length bindings) 1)
                    (pair? (cadar bindings))
                    (eq? (car (cadar bindings)) 'if)
                    (expr-size-le? body 40)
                    (let ((var (caar bindings)))
                      (expr-has-conditional-or-pred-on-var? body var)))
               (let* ((b (car bindings))
                      (var (car b))
                      (if-expr (cadr b))
                      (cond-part (cadr if-expr))
                      (e1 (caddr if-expr))
                      (e2 (if (null? (cdddr if-expr)) #f (cadddr if-expr)))
                      ;; Specialize body along both paths
                      (spec-then (specialize-var-in-body body var e1))
                      (spec-else (specialize-var-in-body body var e2))
                      (split-then (rtyper-expr-scoped (list 'let (list (list var e1)) spec-then) raw-env unboxed-fns))
                      (split-else (rtyper-expr-scoped (list 'let (list (list var e2)) spec-else) raw-env unboxed-fns)))
                 (list 'if (rtyper-expr-scoped cond-part raw-env unboxed-fns) split-then split-else)))
              ((and (= (length bindings) 1)
                    (let* ((b (car bindings))
                           (val (cadr b)))
                      (and (pair? val)
                           (eq? (car val) 'lambda)
                           (pair? (cadr val))
                           (all-fixnum-params? (cadr val))
                           (pure-tail-loop? (car b) (caddr val))
                           (or (not (occurs-in? '* (caddr val)))
                               (and (not (expr-has-int-gt? (caddr val) 20))
                                    (not (expr-has-int-gt? body 20)))))))
               ;; Named-let loop with 100% fixnum parameters and pure tail-recursion:
               ;; Lower all loop variables to raw %raw-i64 hardware representation.
               ;; Lexically scope fn-name to its definition body and continuation.
               (let* ((b (car bindings))
                      (fn-name (car b))
                      (fn-val (cadr b))
                      (params (cadr fn-val))
                      (lbody (caddr fn-val))
                      (loop-raw-env (append params raw-env))
                      (inner-unboxed-fns (cons fn-name unboxed-fns))
                      (clean-lbody (if (pure-int-expr? lbody inner-unboxed-fns params '() 0)
                                       (rtyper-strip-safepoint-polls lbody)
                                       lbody)))
                 (record-unboxed-fn! fn-name)
                 (let* ((typed-lbody (rtyper-expr-scoped clean-lbody loop-raw-env inner-unboxed-fns))
                        (boxed-lbody (box-raw-exit typed-lbody params fn-name))
                        (new-fn-val (list 'lambda params boxed-lbody))
                        (new-body (rtyper-expr-scoped body raw-env inner-unboxed-fns)))
                   (list op (list (list fn-name new-fn-val)) new-body))))
              ((and (eq? op 'letrec) (pair? bindings))
               ;; Interprocedural Unboxing (int64_t -> int64_t) for pure integer functions in letrec
               (let* ((cand-defs
                       (let loop ((bs bindings) (acc '()))
                         (if (null? bs) (reverse acc)
                             (let* ((b (car bs))
                                    (fn-name (car b))
                                    (val (cadr b)))
                               (if (and (pair? val) (eq? (car val) 'lambda)
                                        (pair? (cdr val)) (pair? (cddr val)))
                                   (loop (cdr bs) (cons (list fn-name (cadr val) (caddr val)) acc))
                                   (loop (cdr bs) acc))))))
                      (unboxed-names
                       (if (null? cand-defs)
                           '()
                           (find-pure-int-fns cand-defs (list body) unboxed-fns)))
                      (flonum-names
                       (if (or (not (rtyper-unboxed-flonum-enabled?)) (null? cand-defs))
                           '()
                           (find-pure-flonum-fns cand-defs))))
                 (if (pair? flonum-names)
                     (for-each record-unboxed-flonum-fn! flonum-names))
                 (if (pair? unboxed-names)
                     (let* ((raw-ctx? (memq '%raw-return-ctx unboxed-fns))
                            (inner-unboxed-fns (append unboxed-names unboxed-fns))
                            (ext-unboxed-fns (if raw-ctx?
                                                 inner-unboxed-fns
                                                 (append (map (lambda (f) (cons '%box-ret f)) unboxed-names) unboxed-fns))))
                       (for-each (lambda (f)
                                   (record-unboxed-fn! f)
                                   (record-unboxed-ret-fn! f))
                                 unboxed-names)
                       (let* ((new-bindings
                               (map (lambda (b)
                                      (let* ((fn-name (car b))
                                             (fn-val (cadr b)))
                                        (if (memq fn-name unboxed-names)
                                            (let* ((params (cadr fn-val))
                                                   (lbody (if (= (length unboxed-names) 1)
                                                              (rtyper-maybe-unroll-pure-int-body fn-name params (caddr fn-val))
                                                              (rtyper-strip-safepoint-polls (caddr fn-val))))
                                                   (loop-raw-env (append params raw-env))
                                                   (body-unboxed-fns (if (memq '%raw-return-ctx inner-unboxed-fns)
                                                                         inner-unboxed-fns
                                                                         (cons '%raw-return-ctx inner-unboxed-fns)))
                                                   (typed-lbody (rtyper-expr-scoped lbody loop-raw-env body-unboxed-fns))
                                                   (raw-lbody (unbox-const-exit typed-lbody)))
                                              (list fn-name (list 'lambda params raw-lbody)))
                                            (list fn-name (rtyper-expr-scoped fn-val raw-env ext-unboxed-fns)))))
                                    bindings))
                              (new-body (rtyper-expr-scoped body raw-env ext-unboxed-fns)))
                         (list op new-bindings new-body)))
                     (rtyper-standard-let-bindings op bindings body raw-env unboxed-fns))))
              (else
               (rtyper-standard-let-bindings op bindings body raw-env unboxed-fns)))))
         ((eq? op '-)
          (if (null? (cddr expr))
              (list '- (rtyper-box-if-raw (rtyper-expr-scoped (cadr expr) raw-env unboxed-fns) raw-env))
              (rtyper-binop op (rtyper-expr-scoped (cadr expr) raw-env unboxed-fns) (rtyper-expr-scoped (caddr expr) raw-env unboxed-fns) raw-env)))
         ((memq op '(vector-ref/checked vector-set!/checked string-ref/checked bytevector-u8-ref/checked))
          ;; Unsealed checked primitive: emit explicit ANF bounds check
          (let* ((args (map (lambda (a) (rtyper-box-if-raw (rtyper-expr-scoped a raw-env unboxed-fns) raw-env)) (cdr expr)))
                 (coll (car args))
                 (idx (cadr args))
                 (len-op (case op
                           ((vector-ref/checked vector-set!/checked) 'vector-length)
                           ((string-ref/checked) 'string-length)
                           (else 'bytevector-length)))
                 (uop (case op
                        ((vector-ref/checked) 'vector-ref)
                        ((vector-set!/checked) 'vector-set!)
                        ((string-ref/checked) 'string-ref)
                        (else 'bytevector-u8-ref)))
                 (t-coll (unique-label-sym "chk_c"))
                 (t-idx (unique-label-sym "chk_i"))
                 (t-len (unique-label-sym "chk_n"))
                 (t-neg (unique-label-sym "chk_neg"))
                 (t-lt (unique-label-sym "chk_lt"))
                 (u-call (if (eq? op 'vector-set!/checked)
                             (list uop t-coll t-idx (caddr args))
                             (list uop t-coll t-idx))))
            (list 'let (list (list t-coll coll) (list t-idx idx))
                  (list 'let (list (list t-len (list len-op t-coll))
                                   (list t-neg (list '< t-idx 0)))
                        (list 'if t-neg
                              '(raise (quote bounds-error))
                              (list 'let (list (list t-lt (list '< t-idx t-len)))
                                    (list 'if t-lt
                                          u-call
                                          '(raise (quote bounds-error)))))))))
         ((eq? op 'annotate)
          (let ((ann-ty (cadr expr))
                (inner (caddr expr)))
            (if (and (rtyper-unboxed-flonum-enabled?)
                     (eq? ann-ty 'flonum)
                     (pair? inner)
                     (rtyper-flonum-op->raw (car inner))
                     (= (length (cdr inner)) 2))
                (rtyper-flonum-binop (car inner)
                                     (rtyper-expr-scoped (cadr inner) raw-env unboxed-fns)
                                     (rtyper-expr-scoped (caddr inner) raw-env unboxed-fns))
                (list 'annotate ann-ty (rtyper-expr-scoped inner raw-env unboxed-fns)))))
         ((and (rtyper-unboxed-flonum-enabled?) (rtyper-flonum-op->raw op) (= (length (cdr expr)) 2))
          (rtyper-flonum-binop op
                               (rtyper-expr-scoped (cadr expr) raw-env unboxed-fns)
                               (rtyper-expr-scoped (caddr expr) raw-env unboxed-fns)))
         ((binop-prim? op)
          (rtyper-binop op (rtyper-expr-scoped (cadr expr) raw-env unboxed-fns) (rtyper-expr-scoped (caddr expr) raw-env unboxed-fns) raw-env))
         ((unboxed-box-ret-call? op unboxed-fns)
          ;; External boundary call into an unboxed-return function: unbox args and box result
          (let ((args (cdr expr)))
            (list '%box-fixnum
                  (cons op
                        (map (lambda (arg)
                               (let ((c-arg (rtyper-expr-scoped arg raw-env unboxed-fns)))
                                 (if (rtyper-raw-value-expr? c-arg raw-env)
                                     c-arg
                                     (list '%unbox-fixnum c-arg))))
                             args)))))
         ((memq op unboxed-fns)
          ;; Boundary call into an unboxed loop: unbox non-raw arguments at entry
          (let ((args (cdr expr)))
            (cons op
                  (map (lambda (arg)
                         (let ((c-arg (rtyper-expr-scoped arg raw-env unboxed-fns)))
                           (if (rtyper-raw-value-expr? c-arg raw-env)
                               c-arg
                               (list '%unbox-fixnum c-arg))))
                       args))))
         (else
          ;; General procedure call or primitive: ensure any raw values passed to tagged callees are boxed
          (let ((compiled-args (map (lambda (e) (rtyper-expr-scoped e raw-env unboxed-fns)) (cdr expr))))
            (cond
              ((memq op '(%box-fixnum %unbox-fixnum %raw-add %raw-sub %raw-mul
                          %box-flonum %unbox-flonum %fadd %fsub %fmul %fdiv %direct-call))
               (cons op compiled-args))
              ((and (memq op '(vector-ref string-ref bytevector-u8-ref))
                    (pair? compiled-args)
                    (pair? (cdr compiled-args)))
               (list op (rtyper-box-if-raw (car compiled-args) raw-env) (cadr compiled-args)))
              (else
               (cons op (map (lambda (a) (rtyper-box-if-raw a raw-env)) compiled-args)))))))))))


(define (rtyper-expr expr raw-env)
  (rtyper-expr-scoped expr raw-env '()))

;;; Pass 5b Entrypoint: Transforms S-Annotated AST into Lowered Typed AST
