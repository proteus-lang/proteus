;;; =======================================================================
;;; Proteus Compiler Pass 120c: Static Uniqueness & Region Closure Analysis
;;; Conforms to DSN-33-12, DSN-33-31, DSN-33-42 & Issue #1299 (Phase O3)
;;;
;;; Pure, non-destructive static analysis (define-femtopass compatible) on
;;; L_lifted ((%program (fn ...) main-expr)):
;;;   1. Identifies statically unique (single-owner) immutable pair bindings
;;;      and %cont-fun loop-owned pair parameters safe for GC-compatible FBIP
;;;      in-place drop-reuse (%fbip-reuse-pair!).
;;;   2. Infers pure, hazard-free, scalar-returning lexical regions enclosing
;;;      at least one heap allocation safe for O(1) epoch-guarded %hp rewind.
;;;   3. Strictly Fail-Closed on: aliasing, mutation (set!/set-car!/set-cdr!/
;;;      vector-set!/%closure-set!/%global-set!), closure capture, unknown or
;;;      indirect calls, call/cc, dynamic-wind, raise/%with-handler, and
;;;      %stack-cons promotion targets.
;;;   4. Exports Axiom define-lir-contract :borrow (exclusive 24-byte rw)
;;;      for AXIOM-MEETS-001 verification.
;;;
;;; Self-hosting constraints:
;;;   - Zero local or top-level set! (boxed state with cons + set-car!)
;;;   - Explicit fuel counter on every recursive fixpoint/traversal loop
;;;   - Binary +, *, append only; no first-class car/cdr; no dotted variadics
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Budgets & Boxed Telemetry State
;;; -----------------------------------------------------------------------

(define *uniqueness-max-fuel* (cons 4096 '()))
(define *uniqueness-max-iters* (cons 8 '()))

;; stats vector: #(unique-vars-found fbip-candidates region-candidates hazard-rejects fuel-cutoffs)
(define *uniqueness-region-stats* (make-vector 5 0))

(define (uniqueness-max-fuel) (car *uniqueness-max-fuel*))
(define (set-uniqueness-max-fuel! n)
  (set-car! *uniqueness-max-fuel* (if (and (integer? n) (> n 0)) n 4096))
  (car *uniqueness-max-fuel*))

(define (reset-uniqueness-region-stats!)
  (vector-set! *uniqueness-region-stats* 0 0)
  (vector-set! *uniqueness-region-stats* 1 0)
  (vector-set! *uniqueness-region-stats* 2 0)
  (vector-set! *uniqueness-region-stats* 3 0)
  (vector-set! *uniqueness-region-stats* 4 0)
  #t)

(define (uniqueness-region-stats)
  (list (cons 'unique-vars-found (vector-ref *uniqueness-region-stats* 0))
        (cons 'fbip-candidates (vector-ref *uniqueness-region-stats* 1))
        (cons 'region-candidates (vector-ref *uniqueness-region-stats* 2))
        (cons 'hazard-rejects (vector-ref *uniqueness-region-stats* 3))
        (cons 'fuel-cutoffs (vector-ref *uniqueness-region-stats* 4))))

(define (%ur-stat-inc! idx)
  (vector-set! *uniqueness-region-stats* idx
               (+ (vector-ref *uniqueness-region-stats* idx) 1)))

(define (%ur-burn-fuel! fuel-box)
  (let ((f (car fuel-box)))
    (if (<= f 0)
        (begin (%ur-stat-inc! 4) #f)
        (begin (set-car! fuel-box (- f 1)) #t))))

;;; -----------------------------------------------------------------------
;;; 2. Fail-Closed Control-Effect, Mutation & Prim Classification Predicates
;;; -----------------------------------------------------------------------

(define (%ur-control-hazard-op? op)
  (if (memq op '(call/cc call-with-current-continuation %raw-call/cc
                 dynamic-wind %with-handler with-exception-handler
                 raise %raise %capture-cc %push-handler %pop-handler))
      #t
      #f))

(define (%ur-mutation-op? op)
  (if (memq op '(set! set-car! set-cdr! vector-set! string-set!
                 bytevector-u8-set! %global-set! %closure-set!
                 %raw-store! %store-typed %atomic-cas!))
      #t
      #f))

(define (%ur-alloc-op? op)
  (if (memq op '(cons list vector make-vector make-string make-bytevector
                 %make-closure %make-closure-env))
      #t
      #f))

(define (%ur-pure-scalar-prim? op)
  (if (memq op '(+ - * quotient remainder modulo
                 = < <= > >= not null? pair? zero?
                 fixnum? integer? boolean? char? symbol? eq? eqv?
                 vector-length string-length bytevector-length
                 %raw-add %raw-sub %raw-mul %unbox-fixnum %box-fixnum
                 fxadd1 fxsub1))
      #t
      #f))

(define (%ur-pure-reader-prim? op)
  (if (memq op '(car cdr vector-ref string-ref bytevector-u8-ref
                 %stack-cons %fbip-reuse-pair!))
      #t
      #f))

(define (%ur-pure-region-prim? op)
  (or (%ur-pure-scalar-prim? op)
      (%ur-alloc-op? op)
      (%ur-pure-reader-prim? op)
      (if (memq op '(%synapse-safepoint-poll! %safepoint-poll!)) #t #f)))

(define (%ur-safe-pair-reader-op? op)
  (if (memq op '(car cdr pair? null?)) #t #f))

(define (%ur-unwrap-annotate expr)
  (let loop ((e expr) (fuel 32))
    (if (and (> fuel 0) (pair? e) (eq? (car e) 'annotate) (= (length e) 3))
        (loop (caddr e) (- fuel 1))
        e)))

(define (%ur-direct-cons-form? expr)
  (let ((e (%ur-unwrap-annotate expr)))
    (and (pair? e)
         (eq? (car e) 'cons)
         (= (length e) 3))))

(define (%ur-tail-fresh-cons? expr fuel)
  (if (<= fuel 0)
      #f
      (let ((e (%ur-unwrap-annotate expr)))
        (cond
          ((not (pair? e)) #f)
          ((and (eq? (car e) 'cons) (= (length e) 3)) #t)
          ((and (eq? (car e) 'let) (pair? (cdr e)) (list? (cadr e)) (pair? (cddr e)))
           (let ((last-body (let lp ((es (cddr e)))
                              (if (null? (cdr es)) (car es) (lp (cdr es))))))
             (%ur-tail-fresh-cons? last-body (- fuel 1))))
          ((and (eq? (car e) 'begin) (pair? (cdr e)))
           (let ((last-e (let lp ((es (cdr e)))
                           (if (null? (cdr es)) (car es) (lp (cdr es))))))
             (%ur-tail-fresh-cons? last-e (- fuel 1))))
          (else #f)))))

(define (%ur-tail-fresh-or-reuse? expr reuse-var fuel)
  (if (<= fuel 0)
      #f
      (let ((e (%ur-unwrap-annotate expr)))
        (cond
          ((not (pair? e)) #f)
          ((and (eq? (car e) 'cons) (= (length e) 3)) #t)
          ((and (eq? (car e) '%fbip-reuse-pair!) (= (length e) 4)
                reuse-var (eq? (cadr e) reuse-var))
           #t)
          ((and (eq? (car e) 'let) (pair? (cdr e)) (list? (cadr e)) (pair? (cddr e)))
           (let ((last-body (let lp ((es (cddr e)))
                              (if (null? (cdr es)) (car es) (lp (cdr es))))))
             (%ur-tail-fresh-or-reuse? last-body reuse-var (- fuel 1))))
          ((and (eq? (car e) 'begin) (pair? (cdr e)))
           (let ((last-e (let lp ((es (cdr e)))
                           (if (null? (cdr es)) (car es) (lp (cdr es))))))
             (%ur-tail-fresh-or-reuse? last-e reuse-var (- fuel 1))))
          (else #f)))))

(define (%ur-scalar-immediate? expr)
  (or (integer? expr)
      (boolean? expr)
      (char? expr)
      (null? expr)
      (and (pair? expr) (eq? (car expr) 'quote) (pair? (cdr expr))
           (let ((d (cadr expr)))
             (or (integer? d) (boolean? d) (char? d) (null? d) (symbol? d))))))

(define (%ur-binding-names bs)
  (let loop ((xs bs) (acc '()))
    (if (null? xs)
        acc
        (let ((b (car xs)))
          (if (and (pair? b) (symbol? (car b)))
              (loop (cdr xs) (cons (car b) acc))
              (loop (cdr xs) acc))))))

(define (%ur-list-ref lst idx)
  (let loop ((xs lst) (i idx))
    (cond
      ((null? xs) #f)
      ((<= i 0) (car xs))
      (else (loop (cdr xs) (- i 1))))))

(define (%ur-subst-list-nth lst idx val)
  (let loop ((xs lst) (i 0) (acc '()))
    (if (null? xs)
        (reverse acc)
        (loop (cdr xs) (+ i 1)
              (cons (if (= i idx) val (car xs)) acc)))))

(define (%ur-expr-has-hazard? expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #t)
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    (else
     (let ((op (car expr)))
       (if (or (%ur-control-hazard-op? op) (%ur-mutation-op? op))
           #t
           (cond
             ((eq? op 'annotate)
              (if (= (length expr) 3)
                  (%ur-expr-has-hazard? (caddr expr) fuel-box)
                  #t))
             ((eq? op 'let)
              (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
                  (or (let bloop ((bs (cadr expr)))
                        (if (null? bs)
                            #f
                            (or (not (pair? (car bs)))
                                (not (pair? (cdar bs)))
                                (%ur-expr-has-hazard? (cadr (car bs)) fuel-box)
                                (bloop (cdr bs)))))
                      (let eloop ((es (cddr expr)))
                        (if (null? es)
                            #f
                            (or (%ur-expr-has-hazard? (car es) fuel-box)
                                (eloop (cdr es))))))
                  #t))
             ((eq? op '%cont-fun)
              (if (>= (length expr) 5)
                  (or (%ur-expr-has-hazard? (cadddr expr) fuel-box)
                      (%ur-expr-has-hazard? (cadr (cdddr expr)) fuel-box))
                  #t))
             ((eq? op '%region-scope)
              (if (= (length expr) 2)
                  (%ur-expr-has-hazard? (cadr expr) fuel-box)
                  #t))
             (else
              (let loop ((xs (cdr expr)))
                (if (null? xs)
                    #f
                    (or (%ur-expr-has-hazard? (car xs) fuel-box)
                        (loop (cdr xs))))))))))))

(define (%ur-expr-has-alloc? expr fn-summaries fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #f)
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    (else
     (let ((op (car expr)))
       (cond
         ((%ur-alloc-op? op) #t)
         ((eq? op '%direct-call)
          (let* ((lbl (ae-unwrap-quote (cadr expr)))
                 (sum (and (symbol? lbl) (assq lbl fn-summaries))))
            (or (and sum (list-ref sum 2))
                (let loop ((xs (cddr expr)))
                  (and (pair? xs)
                       (or (%ur-expr-has-alloc? (car xs) fn-summaries fuel-box)
                           (loop (cdr xs))))))))
         ((eq? op 'let)
          (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr))
               (or (let bloop ((bs (cadr expr)))
                     (and (pair? bs)
                          (pair? (car bs))
                          (pair? (cdar bs))
                          (or (%ur-expr-has-alloc? (cadr (car bs)) fn-summaries fuel-box)
                              (bloop (cdr bs)))))
                   (let eloop ((es (cddr expr)))
                     (and (pair? es)
                          (or (%ur-expr-has-alloc? (car es) fn-summaries fuel-box)
                              (eloop (cdr es))))))))
         ((eq? op '%cont-fun)
          (and (>= (length expr) 5)
               (or (%ur-expr-has-alloc? (cadddr expr) fn-summaries fuel-box)
                   (%ur-expr-has-alloc? (cadr (cdddr expr)) fn-summaries fuel-box))))
         (else
          (let loop ((xs (cdr expr)))
            (and (pair? xs)
                 (or (%ur-expr-has-alloc? (car xs) fn-summaries fuel-box)
                     (loop (cdr xs)))))))))))

(define (%ur-expr-has-cont-call? expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #t)
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((eq? (car expr) '%cont-call) #t)
    ((eq? (car expr) 'let)
     (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
         (or (let bloop ((bs (cadr expr)))
               (and (pair? bs)
                    (or (and (pair? (car bs)) (pair? (cdar bs))
                             (%ur-expr-has-cont-call? (cadr (car bs)) fuel-box))
                        (bloop (cdr bs)))))
             (let eloop ((es (cddr expr)))
               (and (pair? es)
                    (or (%ur-expr-has-cont-call? (car es) fuel-box)
                        (eloop (cdr es))))))
         #t))
    ((eq? (car expr) '%cont-fun)
     (if (>= (length expr) 5)
         (or (%ur-expr-has-cont-call? (cadddr expr) fuel-box)
             (%ur-expr-has-cont-call? (cadr (cdddr expr)) fuel-box))
         #t))
    (else
     (let loop ((xs (cdr expr)))
       (and (pair? xs)
            (or (%ur-expr-has-cont-call? (car xs) fuel-box)
                (loop (cdr xs))))))))

;;; -----------------------------------------------------------------------
;;; 3. Interprocedural Purity, Allocation & Scalar/Tree-Shape Summary
;;; -----------------------------------------------------------------------

;; Abstract value shape lattice (sound for Region-Rewind escape check):
;;   'scalar : immediate (fixnum, bool, char, null, symbol) - NEVER a heap ptr
;;   'tree   : strictly cons cells whose car/cdr are 'scalar or 'tree (no vec/clo/str)
;;   'any    : arbitrary value (may hold heap ptr or non-pair heap object)
(define (%ur-shape-join a b)
  (cond
    ((eq? a b) a)
    ((eq? a 'bot) b)
    ((eq? b 'bot) a)
    ((or (eq? a 'any) (eq? b 'any)) 'any)
    (else 'tree)))

(define (%ur-shape-is-scalar? s)
  (or (eq? s 'bot) (eq? s 'scalar)))

(define (%ur-shape-is-tree-or-scalar? s)
  (or (eq? s 'bot) (eq? s 'scalar) (eq? s 'tree)))

(define (%ur-env-lookup-shape var env)
  (let ((hit (assq var env)))
    (if hit (cdr hit) 'any)))

(define (%ur-expr-shape expr fn-summaries env cont-shape-alist fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) 'any)
    ((%ur-scalar-immediate? expr) 'scalar)
    ((symbol? expr) (%ur-env-lookup-shape expr env))
    ((not (pair? expr)) 'any)
    ((eq? (car expr) 'quote) 'any)
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'annotate)
          (if (= (length expr) 3)
              (%ur-expr-shape (caddr expr) fn-summaries env cont-shape-alist fuel-box)
              'any))
         ((eq? op '%box-fixnum) 'scalar)
         ((eq? op '%unbox-fixnum) 'scalar)
         ((%ur-pure-scalar-prim? op) 'scalar)
         ((and (eq? op 'cons) (= (length expr) 3))
          (let ((s1 (%ur-expr-shape (cadr expr) fn-summaries env cont-shape-alist fuel-box))
                (s2 (%ur-expr-shape (caddr expr) fn-summaries env cont-shape-alist fuel-box)))
            (if (and (%ur-shape-is-tree-or-scalar? s1)
                     (%ur-shape-is-tree-or-scalar? s2))
                'tree
                'any)))
         ((and (eq? op 'car) (= (length expr) 2))
          (let ((s (%ur-expr-shape (cadr expr) fn-summaries env cont-shape-alist fuel-box)))
            (if (%ur-shape-is-tree-or-scalar? s) 'tree 'any)))
         ((and (eq? op 'cdr) (= (length expr) 2))
          (let ((s (%ur-expr-shape (cadr expr) fn-summaries env cont-shape-alist fuel-box)))
            (if (%ur-shape-is-tree-or-scalar? s) 'tree 'any)))
         ((eq? op 'if)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (let ((s1 (%ur-expr-shape (caddr expr) fn-summaries env cont-shape-alist fuel-box))
                    (s2 (if (pair? (cdddr expr))
                            (%ur-expr-shape (cadddr expr) fn-summaries env cont-shape-alist fuel-box)
                            'scalar)))
                (%ur-shape-join s1 s2))
              'any))
         ((eq? op 'begin)
          (if (null? (cdr expr))
              'scalar
              (let loop ((es (cdr expr)))
                (if (null? (cdr es))
                    (%ur-expr-shape (car es) fn-summaries env cont-shape-alist fuel-box)
                    (loop (cdr es))))))
         ((eq? op 'let)
          (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
              (let ((new-env
                     (let bloop ((bs (cadr expr)) (acc env))
                       (if (null? bs)
                           acc
                           (let* ((b (car bs))
                                  (v (and (pair? b) (car b)))
                                  (rhs (and (pair? b) (pair? (cdr b)) (cadr b))))
                             (if (symbol? v)
                                 (bloop (cdr bs)
                                        (cons (cons v (%ur-expr-shape rhs fn-summaries env cont-shape-alist fuel-box)) acc))
                                 (bloop (cdr bs) acc)))))))
                (let eloop ((es (cddr expr)))
                  (if (null? (cdr es))
                      (%ur-expr-shape (car es) fn-summaries new-env cont-shape-alist fuel-box)
                      (eloop (cdr es)))))
              'any))
         ((eq? op '%region-scope)
          (if (= (length expr) 2)
              (%ur-expr-shape (cadr expr) fn-summaries env cont-shape-alist fuel-box)
              'any))
         ((eq? op '%direct-call)
          (let* ((lbl (ae-unwrap-quote (cadr expr)))
                 (sum (and (symbol? lbl) (assq lbl fn-summaries))))
            (if (not sum)
                'any
                (let* ((arg-shapes
                        (let aloop ((as (cddr expr)) (acc '()))
                          (if (null? as)
                              (reverse acc)
                              (aloop (cdr as)
                                     (cons (%ur-expr-shape (car as) fn-summaries env cont-shape-alist fuel-box) acc)))))
                       (all-scalar?
                        (let sl ((xs arg-shapes))
                          (or (null? xs) (and (%ur-shape-is-scalar? (car xs)) (sl (cdr xs))))))
                       (all-tree?
                        (let tl ((xs arg-shapes))
                          (or (null? xs) (and (%ur-shape-is-tree-or-scalar? (car xs)) (tl (cdr xs))))))
                       (mode (if (>= (length sum) 6) (list-ref sum 5) 'any)))
                  (cond
                    ((list-ref sum 3) 'scalar)
                    ((and (eq? mode 'tree->scalar)
                          (= (length arg-shapes) 1)
                          (%ur-shape-is-tree-or-scalar? (car arg-shapes)))
                     'scalar)
                    ((and (pair? mode) (eq? (car mode) 'param-scalar)
                          (let ((idx (cadr mode)))
                            (and (< idx (length arg-shapes))
                                 (%ur-shape-is-scalar? (%ur-list-ref arg-shapes idx)))))
                     'scalar)
                    ((and (eq? mode 'args->tree) all-tree?)
                     'tree)
                    ((and all-scalar? (eq? mode 'args->tree)) 'tree)
                    (else 'any))))))
         (else 'any))))))

;; Infer polymorphic scalar/tree return mode for a pure function:
;;   'scalar          : always immediate
;;   'tree->scalar    : 1-arg function returning scalar when arg0 is 'scalar or 'tree (e.g. sum-tree)
;;   (param-scalar i) : returns scalar when param i is 'scalar (e.g. sum-list)
;;   'args->tree      : returns 'tree when all args are 'scalar or 'tree (e.g. build-tree, build-range)
;;   'any             : unknown
(define (%ur-infer-fn-ret-mode fn-name params body fn-summaries)
  (let* ((n (length params))
         (fb1 (cons (car *uniqueness-max-fuel*) '()))
         ;; Test always-scalar
         (s-any (%ur-expr-shape body fn-summaries
                                (map (lambda (p) (cons p 'any)) params)
                                '() fb1)))
    (if (%ur-shape-is-scalar? s-any)
        'scalar
        (let* ((is-tree-fn?
                ;; Check tree->scalar for 1-arg recursive pure function: (if (pair? p) scalar p)
                (and (= n 1)
                     (let ((p0 (car params))
                           (fb-t (cons (car *uniqueness-max-fuel*) '())))
                       ;; Under p0='scalar and self-call returning 'scalar:
                       (let ((self-s (cons (list fn-name #t #f #t #f 'scalar) fn-summaries)))
                         (and (%ur-shape-is-scalar?
                               (%ur-expr-shape body self-s (list (cons p0 'scalar)) '() fb-t)))))))
               ;; Check (param-scalar idx): when param idx is 'scalar (others 'any) and self returns 'scalar
               (p-dep
                (let ploop ((ps params) (idx 0))
                  (if (null? ps)
                      #f
                      (let* ((fb-p (cons (car *uniqueness-max-fuel*) '()))
                             (env (let el ((qs params) (j 0) (acc '()))
                                    (if (null? qs)
                                        acc
                                        (el (cdr qs) (+ j 1)
                                            (cons (cons (car qs) (if (= j idx) 'scalar 'any)) acc)))))
                             (self-s (cons (list fn-name #t #f #t #f 'scalar) fn-summaries)))
                        (if (%ur-shape-is-scalar? (%ur-expr-shape body self-s env '() fb-p))
                            idx
                            (ploop (cdr ps) (+ idx 1))))))))
          (cond
            (is-tree-fn? 'tree->scalar)
            (p-dep (list 'param-scalar p-dep))
            (else
             ;; Check args->tree: when all params are 'tree and self returns 'tree
             (let* ((fb-tr (cons (car *uniqueness-max-fuel*) '()))
                    (env (map (lambda (p) (cons p 'tree)) params))
                    (self-s (cons (list fn-name #t #f #f #f 'args->tree) fn-summaries)))
               (if (%ur-shape-is-tree-or-scalar? (%ur-expr-shape body self-s env '() fb-tr))
                   'args->tree
                   'any))))))))

;; Entry format: (label pure? has-alloc? scalar-return? has-hazard? ret-mode)
(define (%ur-expr-pure-and-hazard-free? expr fn-summaries fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #f)
    ((not (pair? expr)) #t)
    ((eq? (car expr) 'quote) #t)
    (else
     (let ((op (car expr)))
       (cond
         ((or (%ur-control-hazard-op? op) (%ur-mutation-op? op)) #f)
         ((eq? op 'annotate)
          (and (= (length expr) 3)
               (%ur-expr-pure-and-hazard-free? (caddr expr) fn-summaries fuel-box)))
         ((eq? op 'if)
          (and (pair? (cdr expr)) (pair? (cddr expr))
               (%ur-expr-pure-and-hazard-free? (cadr expr) fn-summaries fuel-box)
               (%ur-expr-pure-and-hazard-free? (caddr expr) fn-summaries fuel-box)
               (or (null? (cdddr expr))
                   (%ur-expr-pure-and-hazard-free? (cadddr expr) fn-summaries fuel-box))))
         ((eq? op 'begin)
          (let loop ((es (cdr expr)))
            (or (null? es)
                (and (%ur-expr-pure-and-hazard-free? (car es) fn-summaries fuel-box)
                     (loop (cdr es))))))
         ((eq? op 'let)
          (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr))
               (let bloop ((bs (cadr expr)))
                 (or (null? bs)
                     (and (pair? (car bs)) (pair? (cdar bs))
                          (%ur-expr-pure-and-hazard-free? (cadr (car bs)) fn-summaries fuel-box)
                          (bloop (cdr bs)))))
               (let eloop ((es (cddr expr)))
                 (or (null? es)
                     (and (%ur-expr-pure-and-hazard-free? (car es) fn-summaries fuel-box)
                          (eloop (cdr es)))))))
         ((eq? op '%cont-fun)
          (and (>= (length expr) 5)
               (%ur-expr-pure-and-hazard-free? (cadddr expr) fn-summaries fuel-box)
               (%ur-expr-pure-and-hazard-free? (cadr (cdddr expr)) fn-summaries fuel-box)))
         ((eq? op '%cont-call)
          (and (pair? (cdr expr))
               (let loop ((as (cddr expr)))
                 (or (null? as)
                     (and (%ur-expr-pure-and-hazard-free? (car as) fn-summaries fuel-box)
                          (loop (cdr as)))))))
         ((eq? op '%direct-call)
          (if (not (pair? (cdr expr)))
              #f
              (let* ((lbl (ae-unwrap-quote (cadr expr)))
                     (sum (and (symbol? lbl) (assq lbl fn-summaries))))
                (and sum
                     (list-ref sum 1)
                     (not (list-ref sum 4))
                     (let loop ((as (cddr expr)))
                       (or (null? as)
                           (and (%ur-expr-pure-and-hazard-free? (car as) fn-summaries fuel-box)
                                (loop (cdr as)))))))))
         ((eq? op '%region-scope)
          (and (= (length expr) 2)
               (%ur-expr-pure-and-hazard-free? (cadr expr) fn-summaries fuel-box)))
         ((%ur-pure-region-prim? op)
          (let loop ((as (cdr expr)))
            (or (null? as)
                (and (%ur-expr-pure-and-hazard-free? (car as) fn-summaries fuel-box)
                     (loop (cdr as))))))
         (else #f))))))

(define (%ur-expr-scalar-return? expr fn-summaries scalar-vars cont-scalar-alist fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #f)
    ((%ur-scalar-immediate? expr) #t)
    ((symbol? expr) (if (memq expr scalar-vars) #t #f))
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'annotate)
          (and (= (length expr) 3)
               (%ur-expr-scalar-return? (caddr expr) fn-summaries scalar-vars cont-scalar-alist fuel-box)))
         ((eq? op 'if)
          (and (pair? (cdr expr)) (pair? (cddr expr))
               (%ur-expr-scalar-return? (caddr expr) fn-summaries scalar-vars cont-scalar-alist fuel-box)
               (or (null? (cdddr expr))
                   (%ur-expr-scalar-return? (cadddr expr) fn-summaries scalar-vars cont-scalar-alist fuel-box))))
         ((eq? op 'begin)
          (if (null? (cdr expr))
              #t
              (let loop ((es (cdr expr)))
                (if (null? (cdr es))
                    (%ur-expr-scalar-return? (car es) fn-summaries scalar-vars cont-scalar-alist fuel-box)
                    (loop (cdr es))))))
         ((eq? op 'let)
          (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
              (let* ((bs (cadr expr))
                     (new-sv (let bloop ((xs bs) (acc scalar-vars))
                               (if (null? xs)
                                   acc
                                   (let* ((b (car xs))
                                          (v (and (pair? b) (car b)))
                                          (rhs (and (pair? b) (pair? (cdr b)) (cadr b))))
                                     (if (and (symbol? v)
                                              (%ur-expr-scalar-return? rhs fn-summaries scalar-vars cont-scalar-alist fuel-box))
                                         (bloop (cdr xs) (cons v acc))
                                         (bloop (cdr xs) acc)))))))
                (let eloop ((es (cddr expr)))
                  (if (null? (cdr es))
                      (%ur-expr-scalar-return? (car es) fn-summaries new-sv cont-scalar-alist fuel-box)
                      (eloop (cdr es)))))
              #f))
         ((eq? op '%cont-fun)
          (if (>= (length expr) 5)
              (let* ((cname (cadr expr))
                     (fbody (cadddr expr))
                     (inbody (cadr (cdddr expr)))
                     (next-ca (cons (cons cname #t) cont-scalar-alist)))
                (and (%ur-expr-scalar-return? fbody fn-summaries scalar-vars next-ca fuel-box)
                     (%ur-expr-scalar-return? inbody fn-summaries scalar-vars next-ca fuel-box)))
              #f))
         ((eq? op '%cont-call)
          (let ((hit (and (pair? (cdr expr)) (assq (cadr expr) cont-scalar-alist))))
            (if hit (cdr hit) #f)))
         ((eq? op '%direct-call)
          (let* ((lbl (ae-unwrap-quote (cadr expr)))
                 (sum (and (symbol? lbl) (assq lbl fn-summaries))))
            (if (not sum)
                #f
                (or (list-ref sum 3)
                    (%ur-shape-is-scalar?
                     (%ur-expr-shape expr fn-summaries
                                     (map (lambda (v) (cons v 'scalar)) scalar-vars)
                                     cont-scalar-alist fuel-box))))))
         ((eq? op '%region-scope)
          (and (= (length expr) 2)
               (%ur-expr-scalar-return? (cadr expr) fn-summaries scalar-vars cont-scalar-alist fuel-box)))
         ((%ur-pure-scalar-prim? op) #t)
         (else #f))))))

(define (%ur-compute-fn-summaries program)
  (if (not (and (pair? program) (eq? (car program) '%program) (pair? (cdr program))))
      '()
      (let* ((fns (cadr program))
             (init-sums
              (let loop ((fs fns) (acc '()))
                (if (null? fs)
                    (reverse acc)
                    (let ((fn (car fs)))
                      (if (and (pair? fn) (eq? (car fn) '%function) (>= (length fn) 4) (symbol? (cadr fn)))
                          (loop (cdr fs) (cons (list (cadr fn) #t #f #t #f 'scalar) acc))
                          (loop (cdr fs) acc)))))))
        (let iter ((it 0) (cur init-sums))
          (if (>= it (car *uniqueness-max-iters*))
              cur
              (let ((next
                     (let loop ((fs fns) (acc '()))
                       (if (null? fs)
                           (reverse acc)
                           (let ((fn (car fs)))
                             (if (and (pair? fn) (eq? (car fn) '%function) (>= (length fn) 4) (symbol? (cadr fn)))
                                 (let* ((lbl (cadr fn))
                                        (params (if (list? (caddr fn)) (caddr fn) '()))
                                        (body (cadddr fn))
                                        (fb1 (cons (car *uniqueness-max-fuel*) '()))
                                        (fb2 (cons (car *uniqueness-max-fuel*) '()))
                                        (fb3 (cons (car *uniqueness-max-fuel*) '()))
                                        (fb4 (cons (car *uniqueness-max-fuel*) '()))
                                        (haz? (%ur-expr-has-hazard? body fb1))
                                        (pure? (and (not haz?)
                                                    (%ur-expr-pure-and-hazard-free? body cur fb2)))
                                        (alloc? (%ur-expr-has-alloc? body cur fb3))
                                        (mode (if pure?
                                                  (%ur-infer-fn-ret-mode lbl params body cur)
                                                  'any))
                                        (scal? (and pure?
                                                    (or (eq? mode 'scalar)
                                                        (%ur-expr-scalar-return? body cur '() '() fb4)))))
                                   (loop (cdr fs) (cons (list lbl pure? alloc? scal? haz? mode) acc)))
                                 (loop (cdr fs) acc)))))))
                (if (equal? next cur)
                    cur
                    (iter (+ it 1) next))))))))

;;; -----------------------------------------------------------------------
;;; 4. Var Occurrence & Safe-Pair-Only Analysis (Fail-Closed)
;;; -----------------------------------------------------------------------

(define (%ur-expr-uses-var? var expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #t)
    ((eq? expr var) #t)
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (or (let bloop ((bs (cadr expr)))
           (and (pair? bs)
                (or (and (pair? (car bs)) (pair? (cdar bs))
                         (%ur-expr-uses-var? var (cadr (car bs)) fuel-box))
                    (bloop (cdr bs)))))
         (if (memq var (%ur-binding-names (cadr expr)))
             #f
             (let eloop ((es (cddr expr)))
               (and (pair? es)
                    (or (%ur-expr-uses-var? var (car es) fuel-box)
                        (eloop (cdr es))))))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (let ((ps (caddr expr)))
       (or (if (and (list? ps) (memq var ps))
               #f
               (%ur-expr-uses-var? var (cadddr expr) fuel-box))
           (%ur-expr-uses-var? var (cadr (cdddr expr)) fuel-box))))
    (else
     (let loop ((xs (cdr expr)))
       (and (pair? xs)
            (or (%ur-expr-uses-var? var (car xs) fuel-box)
                (loop (cdr xs))))))))

;; Returns #t strictly iff EVERY occurrence of `var` in `expr` is (car var),
;; (cdr var), (pair? var), or (null? var). Never bare, never stored, never
;; passed to a call, never captured in a closure, never mutated.
(define (%ur-var-safe-pair-only? var expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) #f)
    ((eq? expr var) #f)
    ((not (pair? expr)) #t)
    ((eq? (car expr) 'quote) #t)
    ((and (memq (car expr) '(car cdr pair? null?))
          (= (length expr) 2)
          (eq? (cadr expr) var))
     #t)
    ((or (%ur-control-hazard-op? (car expr)) (%ur-mutation-op? (car expr)))
     #f)
    ((and (eq? (car expr) 'annotate) (= (length expr) 3))
     (%ur-var-safe-pair-only? var (caddr expr) fuel-box))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (and (let bloop ((bs (cadr expr)))
            (or (null? bs)
                (and (pair? (car bs)) (pair? (cdar bs))
                     (%ur-var-safe-pair-only? var (cadr (car bs)) fuel-box)
                     (bloop (cdr bs)))))
          (if (memq var (%ur-binding-names (cadr expr)))
              #t
              (let eloop ((es (cddr expr)))
                (or (null? es)
                    (and (%ur-var-safe-pair-only? var (car es) fuel-box)
                         (eloop (cdr es))))))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (let ((ps (caddr expr)))
       (and (if (and (list? ps) (memq var ps))
                #t
                (%ur-var-safe-pair-only? var (cadddr expr) fuel-box))
            (%ur-var-safe-pair-only? var (cadr (cdddr expr)) fuel-box))))
    (else
     (and (%ur-var-safe-pair-only? var (car expr) fuel-box)
          (let loop ((xs (cdr expr)))
            (or (null? xs)
                (and (%ur-var-safe-pair-only? var (car xs) fuel-box)
                     (loop (cdr xs)))))))))

(define (%ur-count-var-refs var expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) 999)
    ((eq? expr var) 1)
    ((not (pair? expr)) 0)
    ((eq? (car expr) 'quote) 0)
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let ((brefs (let bloop ((bs (cadr expr)) (acc 0))
                    (if (null? bs)
                        acc
                        (bloop (cdr bs)
                               (+ acc (if (and (pair? (car bs)) (pair? (cdar bs)))
                                          (%ur-count-var-refs var (cadr (car bs)) fuel-box)
                                          0)))))))
       (if (memq var (%ur-binding-names (cadr expr)))
           brefs
           (+ brefs (let eloop ((es (cddr expr)) (acc 0))
                      (if (null? es)
                          acc
                          (eloop (cdr es) (+ acc (%ur-count-var-refs var (car es) fuel-box)))))))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (let* ((ps (caddr expr))
            (fb (if (and (list? ps) (memq var ps))
                    0
                    (%ur-count-var-refs var (cadddr expr) fuel-box)))
            (ib (%ur-count-var-refs var (cadr (cdddr expr)) fuel-box)))
       (+ fb ib)))
    (else
     (let loop ((xs expr) (acc 0))
       (if (not (pair? xs))
           acc
           (loop (cdr xs) (+ acc (%ur-count-var-refs var (car xs) fuel-box))))))))

;;; -----------------------------------------------------------------------
;;; 5. Static Uniqueness Analysis (%cont-fun Loop Params + Local Let Pairs)
;;; -----------------------------------------------------------------------

(define (%ur-arg-is-fresh-pair? arg fresh-let-vars reuse-var)
  (cond
    ((%ur-tail-fresh-or-reuse? arg reuse-var 32) #t)
    ((and (symbol? arg) (memq arg fresh-let-vars)) #t)
    (else #f)))

;; Collect all (%cont-call cname ...) sites in expr; tracks single-use fresh-cons let bindings.
;; Returns (ok? . call-args-list).
(define (%ur-collect-cont-calls cname expr fresh-let-vars top-expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) (cons #f '()))
    ((not (pair? expr)) (cons #t '()))
    ((eq? (car expr) 'quote) (cons #t '()))
    ((and (eq? (car expr) '%cont-call) (pair? (cdr expr)) (eq? (cadr expr) cname))
     (cons #t (list (cddr expr))))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let* ((bs (cadr expr))
            (new-fresh
             (let bloop ((xs bs) (acc fresh-let-vars))
               (if (null? xs)
                   acc
                   (let* ((b (car xs))
                          (v (and (pair? b) (car b)))
                          (rhs (and (pair? b) (pair? (cdr b)) (cadr b)))
                          (fb (cons (car *uniqueness-max-fuel*) '())))
                     (if (and (symbol? v)
                              (%ur-tail-fresh-cons? rhs 32)
                              (= (%ur-count-var-refs v (cons 'begin (cddr expr)) fb) 1))
                         (bloop (cdr xs) (cons v acc))
                         (bloop (cdr xs) acc)))))))
       (let* ((r-bs
               (let bloop ((xs bs) (acc '()))
                 (if (null? xs)
                     (cons #t acc)
                     (let ((r (%ur-collect-cont-calls cname (cadr (car xs)) fresh-let-vars top-expr fuel-box)))
                       (if (not (car r))
                           (cons #f '())
                           (bloop (cdr xs) (append (cdr r) acc)))))))
              (r-bd
               (if (not (car r-bs))
                   (cons #f '())
                   (let eloop ((es (cddr expr)) (acc '()))
                     (if (null? es)
                         (cons #t acc)
                         (let ((r (%ur-collect-cont-calls cname (car es) new-fresh top-expr fuel-box)))
                           (if (not (car r))
                               (cons #f '())
                               (eloop (cdr es) (append (cdr r) acc)))))))))
         (if (and (car r-bs) (car r-bd))
             (cons #t (append (cdr r-bs) (cdr r-bd)))
             (cons #f '())))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (if (eq? (cadr expr) cname)
         (cons #t '())
         (let ((r1 (%ur-collect-cont-calls cname (cadddr expr) fresh-let-vars top-expr fuel-box))
               (r2 (%ur-collect-cont-calls cname (cadr (cdddr expr)) fresh-let-vars top-expr fuel-box)))
           (if (and (car r1) (car r2))
               (cons #t (append (cdr r1) (cdr r2)))
               (cons #f '())))))
    (else
     (let loop ((xs (cdr expr)) (acc '()))
       (if (null? xs)
           (cons #t acc)
           (let ((r (%ur-collect-cont-calls cname (car xs) fresh-let-vars top-expr fuel-box)))
             (if (not (car r))
                 (cons #f '())
                 (loop (cdr xs) (append (cdr r) acc)))))))))

(define (%ur-collect-single-use-fresh-vars expr fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) '())
    ((not (pair? expr)) '())
    ((eq? (car expr) 'quote) '())
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let* ((bs (cadr expr))
            (body-form (cons 'begin (cddr expr)))
            (here
             (let bloop ((xs bs) (acc '()))
               (if (null? xs)
                   acc
                   (let* ((b (car xs))
                          (v (and (pair? b) (car b)))
                          (rhs (and (pair? b) (pair? (cdr b)) (cadr b)))
                          (fb (cons (car *uniqueness-max-fuel*) '())))
                     (if (and (symbol? v)
                              (%ur-tail-fresh-cons? rhs 32)
                              (= (%ur-count-var-refs v body-form fb) 1))
                         (bloop (cdr xs) (cons v acc))
                         (bloop (cdr xs) acc)))))))
       (append here (%ur-collect-single-use-fresh-vars body-form fuel-box))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (append (%ur-collect-single-use-fresh-vars (cadddr expr) fuel-box)
             (%ur-collect-single-use-fresh-vars (cadr (cdddr expr)) fuel-box)))
    (else
     (let loop ((xs (cdr expr)) (acc '()))
       (if (null? xs)
           acc
           (loop (cdr xs) (append (%ur-collect-single-use-fresh-vars (car xs) fuel-box) acc)))))))

(define (%ur-unique-cont-params-for cname params f-body in-body)
  (let* ((fb-haz (cons (car *uniqueness-max-fuel*) '()))
         (haz? (or (%ur-expr-has-hazard? f-body fb-haz)
                   (%ur-expr-has-hazard? in-body fb-haz))))
    (if (or haz? (not (list? params)) (null? params))
        '()
        (let* ((fb-e (cons (car *uniqueness-max-fuel*) '()))
               (fb-f (cons (car *uniqueness-max-fuel*) '()))
               (entry-res (%ur-collect-cont-calls cname in-body '() in-body fb-e))
               (self-res (%ur-collect-cont-calls cname f-body '() f-body fb-f))
               (entry-fresh (%ur-collect-single-use-fresh-vars in-body (cons (car *uniqueness-max-fuel*) '())))
               (self-fresh (%ur-collect-single-use-fresh-vars f-body (cons (car *uniqueness-max-fuel*) '())))
               (nparams (length params)))
          (if (or (not (car entry-res)) (null? (cdr entry-res))
                  (not (car self-res)) (null? (cdr self-res)))
              '()
              (let ploop ((ps params) (idx 0) (acc '()))
                (if (null? ps)
                    (reverse acc)
                    (let ((p (car ps)))
                      (if (not (symbol? p))
                          (ploop (cdr ps) (+ idx 1) acc)
                          (let* ((fb-safe (cons (car *uniqueness-max-fuel*) '()))
                                 (safe-uses? (%ur-var-safe-pair-only? p f-body fb-safe))
                                 (entries-ok?
                                  (let eloop ((cs (cdr entry-res)))
                                    (or (null? cs)
                                        (let ((args (car cs)))
                                          (and (= (length args) nparams)
                                               (%ur-arg-is-fresh-pair? (%ur-list-ref args idx) entry-fresh #f)
                                               (eloop (cdr cs)))))))
                                 (selfs-ok?
                                  (let sloop ((cs (cdr self-res)))
                                    (or (null? cs)
                                        (let ((args (car cs)))
                                          (and (= (length args) nparams)
                                               (%ur-arg-is-fresh-pair? (%ur-list-ref args idx) self-fresh p)
                                               (sloop (cdr cs))))))))
                            (if (and safe-uses? entries-ok? selfs-ok?)
                                (begin
                                  (%ur-stat-inc! 0)
                                  (%ur-stat-inc! 1)
                                  (ploop (cdr ps) (+ idx 1) (cons (list idx p) acc)))
                                (ploop (cdr ps) (+ idx 1) acc))))))))))))

(define (analyze-uniqueness-expr expr)
  (let* ((fb-haz (cons (car *uniqueness-max-fuel*) '()))
         (haz? (%ur-expr-has-hazard? expr fb-haz))
         (let-vars-box (cons '() '()))
         (cont-params-box (cons '() '())))
    (if haz?
        (begin
          (%ur-stat-inc! 3)
          (list (cons 'unique-let-vars '())
                (cons 'unique-cont-params '())
                (cons 'hazard? #t)))
        (begin
          (let walk ((e expr) (fuel (car *uniqueness-max-fuel*)))
            (cond
              ((<= fuel 0) (%ur-stat-inc! 4) #t)
              ((not (pair? e)) #t)
              ((eq? (car e) 'quote) #t)
              ((and (eq? (car e) 'let) (pair? (cdr e)) (list? (cadr e)) (pair? (cddr e)))
               (let ((bs (cadr e))
                     (body-form (if (null? (cdddr e)) (caddr e) (cons 'begin (cddr e)))))
                 (for-each
                  (lambda (b)
                    (if (and (pair? b) (symbol? (car b)) (pair? (cdr b))
                             (%ur-direct-cons-form? (cadr b)))
                        (let ((fb-s (cons (car *uniqueness-max-fuel*) '())))
                          (if (%ur-var-safe-pair-only? (car b) body-form fb-s)
                              (begin
                                (%ur-stat-inc! 0)
                                (%ur-stat-inc! 1)
                                (set-car! let-vars-box (cons (car b) (car let-vars-box))))))))
                  bs)
                 (for-each (lambda (b) (if (and (pair? b) (pair? (cdr b))) (walk (cadr b) (- fuel 1)))) bs)
                 (walk body-form (- fuel 1))))
              ((and (eq? (car e) '%cont-fun) (>= (length e) 5))
               (let ((ups (%ur-unique-cont-params-for (cadr e) (caddr e) (cadddr e) (cadr (cdddr e)))))
                 (if (pair? ups)
                     (set-car! cont-params-box (cons (cons (cadr e) ups) (car cont-params-box))))
                 (walk (cadddr e) (- fuel 1))
                 (walk (cadr (cdddr e)) (- fuel 1))))
              (else
               (let loop ((xs (cdr e)))
                 (if (pair? xs)
                     (begin (walk (car xs) (- fuel 1)) (loop (cdr xs))))))))
          (list (cons 'unique-let-vars (reverse (car let-vars-box)))
                (cons 'unique-cont-params (reverse (car cont-params-box)))
                (cons 'hazard? #f))))))

(define (analyze-uniqueness-fn fn-def)
  (if (and (pair? fn-def) (eq? (car fn-def) '%function) (>= (length fn-def) 4))
      (cons (cadr fn-def) (analyze-uniqueness-expr (cadddr fn-def)))
      #f))

(define (analyze-uniqueness-program program)
  (if (not (and (pair? program) (eq? (car program) '%program) (pair? (cdr program))))
      (list (cons 'functions '())
            (cons 'main (analyze-uniqueness-expr program)))
      (let* ((fns (cadr program))
             (main-expr (caddr program))
             (fn-res
              (let loop ((fs fns) (acc '()))
                (if (null? fs)
                    (reverse acc)
                    (let ((r (analyze-uniqueness-fn (car fs))))
                      (loop (cdr fs) (if r (cons r acc) acc)))))))
        (list (cons 'functions fn-res)
              (cons 'main (analyze-uniqueness-expr main-expr))))))

;;; -----------------------------------------------------------------------
;;; 6. Lexical Region Closure Inference
;;; -----------------------------------------------------------------------

(define (%ur-collect-cont-call-shapes cname expr fn-summaries cur-env fuel-box)
  (cond
    ((not (%ur-burn-fuel! fuel-box)) (cons #f '()))
    ((not (pair? expr)) (cons #t '()))
    ((eq? (car expr) 'quote) (cons #t '()))
    ((and (eq? (car expr) '%cont-call) (pair? (cdr expr)) (eq? (cadr expr) cname))
     (let ((arg-shapes
            (let aloop ((as (cddr expr)) (acc '()))
              (if (null? as)
                  (reverse acc)
                  (aloop (cdr as)
                         (cons (%ur-expr-shape (car as) fn-summaries cur-env '() fuel-box) acc))))))
       (cons #t (list arg-shapes))))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (let* ((bs (cadr expr))
            (new-env
             (let bloop ((xs bs) (acc cur-env))
               (if (null? xs)
                   acc
                   (let* ((b (car xs))
                          (v (and (pair? b) (car b)))
                          (rhs (and (pair? b) (pair? (cdr b)) (cadr b))))
                     (if (symbol? v)
                         (bloop (cdr xs)
                                (cons (cons v (%ur-expr-shape rhs fn-summaries cur-env '() fuel-box)) acc))
                         (bloop (cdr xs) acc))))))
            (r-bs
             (let bloop ((xs bs) (acc '()))
               (if (null? xs)
                   (cons #t acc)
                   (let ((r (%ur-collect-cont-call-shapes cname (cadr (car xs)) fn-summaries cur-env fuel-box)))
                     (if (not (car r))
                         (cons #f '())
                         (bloop (cdr xs) (append (cdr r) acc)))))))
            (r-bd
             (if (not (car r-bs))
                 (cons #f '())
                 (let eloop ((es (cddr expr)) (acc '()))
                   (if (null? es)
                       (cons #t acc)
                       (let ((r (%ur-collect-cont-call-shapes cname (car es) fn-summaries new-env fuel-box)))
                         (if (not (car r))
                             (cons #f '())
                             (eloop (cdr es) (append (cdr r) acc)))))))))
       (if (and (car r-bs) (car r-bd))
           (cons #t (append (cdr r-bs) (cdr r-bd)))
           (cons #f '()))))
    ((and (eq? (car expr) '%cont-fun) (>= (length expr) 5))
     (if (eq? (cadr expr) cname)
         (cons #t '())
         (let ((r1 (%ur-collect-cont-call-shapes cname (cadddr expr) fn-summaries cur-env fuel-box))
               (r2 (%ur-collect-cont-call-shapes cname (cadr (cdddr expr)) fn-summaries cur-env fuel-box)))
           (if (and (car r1) (car r2))
               (cons #t (append (cdr r1) (cdr r2)))
               (cons #f '())))))
    (else
     (let loop ((xs (cdr expr)) (acc '()))
       (if (null? xs)
           (cons #t acc)
           (let ((r (%ur-collect-cont-call-shapes cname (car xs) fn-summaries cur-env fuel-box)))
             (if (not (car r))
                 (cons #f '())
                 (loop (cdr xs) (append (cdr r) acc)))))))))

;; Infer which %cont-fun formal params are provably 'scalar across all entry + self calls.
(define (%ur-infer-cont-scalar-env cname params f-body in-body fn-summaries shape-env)
  (if (or (not (list? params)) (null? params))
      shape-env
      (let* ((test-env (append (map (lambda (p) (cons p 'scalar)) params) shape-env))
             (fb-e (cons (car *uniqueness-max-fuel*) '()))
             (fb-f (cons (car *uniqueness-max-fuel*) '()))
             (entry-res (%ur-collect-cont-call-shapes cname in-body fn-summaries shape-env fb-e))
             (self-res (%ur-collect-cont-call-shapes cname f-body fn-summaries test-env fb-f))
             (nparams (length params)))
        (if (or (not (car entry-res)) (null? (cdr entry-res)) (not (car self-res)))
            shape-env
            (let ploop ((ps params) (idx 0) (acc shape-env))
              (if (null? ps)
                  acc
                  (let* ((p (car ps))
                         (all-cs (append (cdr entry-res) (cdr self-res)))
                         (all-sc?
                          (and (symbol? p)
                               (let cl ((cs all-cs))
                                 (or (null? cs)
                                     (and (= (length (car cs)) nparams)
                                          (%ur-shape-is-scalar? (%ur-list-ref (car cs) idx))
                                          (cl (cdr cs))))))))
                    (ploop (cdr ps) (+ idx 1)
                           (if all-sc? (cons (cons p 'scalar) acc) acc)))))))))

(define (%ur-region-eligible-let-in? expr fn-summaries shape-env)
  (if (not (and (pair? expr) (eq? (car expr) 'let)
                (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr))))
      #f
      (let* ((fb1 (cons (car *uniqueness-max-fuel*) '()))
             (fb2 (cons (car *uniqueness-max-fuel*) '()))
             (fb3 (cons (car *uniqueness-max-fuel*) '()))
             (fb4 (cons (car *uniqueness-max-fuel*) '()))
             (fb5 (cons (car *uniqueness-max-fuel*) '())))
        (and (not (%ur-expr-has-hazard? expr fb1))
             (not (%ur-expr-has-cont-call? expr fb2))
             (%ur-expr-pure-and-hazard-free? expr fn-summaries fb3)
             (%ur-expr-has-alloc? expr fn-summaries fb4)
             (%ur-shape-is-scalar? (%ur-expr-shape expr fn-summaries shape-env '() fb5))))))

(define (%ur-region-eligible-let? expr fn-summaries)
  (%ur-region-eligible-let-in? expr fn-summaries '()))

(define (analyze-regions-expr expr fn-summaries)
  (let ((cands-box (cons '() '())))
    (let walk ((e expr) (senv '()) (fuel (car *uniqueness-max-fuel*)))
      (cond
        ((<= fuel 0) (%ur-stat-inc! 4) #t)
        ((not (pair? e)) #t)
        ((eq? (car e) 'quote) #t)
        ((eq? (car e) '%region-scope) #t)
        ((and (eq? (car e) 'let) (pair? (cdr e)) (list? (cadr e)) (pair? (cddr e)))
         (if (%ur-region-eligible-let-in? e fn-summaries senv)
             (begin
               (%ur-stat-inc! 2)
               (set-car! cands-box (cons e (car cands-box))))
             (let ((new-senv
                    (let bloop ((bs (cadr e)) (acc senv))
                      (if (null? bs)
                          acc
                          (let* ((b (car bs))
                                 (v (and (pair? b) (car b)))
                                 (rhs (and (pair? b) (pair? (cdr b)) (cadr b)))
                                 (fb (cons (car *uniqueness-max-fuel*) '())))
                            (if (symbol? v)
                                (bloop (cdr bs)
                                       (cons (cons v (%ur-expr-shape rhs fn-summaries senv '() fb)) acc))
                                (bloop (cdr bs) acc)))))))
               (for-each (lambda (b) (if (and (pair? b) (pair? (cdr b))) (walk (cadr b) senv (- fuel 1))))
                         (cadr e))
               (let eloop ((es (cddr e)))
                 (if (pair? es)
                     (begin (walk (car es) new-senv (- fuel 1)) (eloop (cdr es))))))))
        ((and (eq? (car e) '%cont-fun) (>= (length e) 5))
         (let ((cont-senv (%ur-infer-cont-scalar-env (cadr e) (caddr e) (cadddr e) (cadr (cdddr e)) fn-summaries senv)))
           (walk (cadddr e) cont-senv (- fuel 1))
           (walk (cadr (cdddr e)) senv (- fuel 1))))
        (else
         (let loop ((xs (cdr e)))
           (if (pair? xs)
               (begin (walk (car xs) senv (- fuel 1)) (loop (cdr xs))))))))
    (reverse (car cands-box))))

(define (analyze-regions-program program)
  (let ((fn-summaries (%ur-compute-fn-summaries program)))
    (if (not (and (pair? program) (eq? (car program) '%program) (pair? (cdr program))))
        (list (cons 'fn-summaries fn-summaries)
              (cons 'main-regions (analyze-regions-expr program fn-summaries)))
        (let* ((fns (cadr program))
               (main-expr (caddr program))
               (fn-regions
                (let loop ((fs fns) (acc '()))
                  (if (null? fs)
                      (reverse acc)
                      (let ((fn (car fs)))
                        (if (and (pair? fn) (eq? (car fn) '%function) (>= (length fn) 4))
                            (loop (cdr fs)
                                  (cons (cons (cadr fn) (analyze-regions-expr (cadddr fn) fn-summaries)) acc))
                            (loop (cdr fs) acc)))))))
          (list (cons 'fn-summaries fn-summaries)
                (cons 'fn-regions fn-regions)
                (cons 'main-regions (analyze-regions-expr main-expr fn-summaries)))))))

;;; -----------------------------------------------------------------------
;;; 7. Axiom :borrow Contract Exporter (AXIOM-MEETS-001 Compatibility)
;;; -----------------------------------------------------------------------

(define uniqueness-export-fbip-contracts
  (case-lambda
    ((fn-name)
     (uniqueness-export-fbip-contracts fn-name '%arg2))
    ((fn-name reg)
     (list 'define-lir-contract fn-name
           (list ':reg-types (list (list reg 'ptr)))
           (list ':borrow (list (list reg 24 'rw)))))))

;;; -----------------------------------------------------------------------
;;; 8. Declarative Femtopass Descriptors (Issue #1299 / Phase O3)
;;; -----------------------------------------------------------------------
;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o3-sym-save-120c* (car *symbol-counter*))

(define-femtopass femto-uniqueness-classify-expr
  :reads '() :writes '()
  (Expr : () -> (uniqueness-class)
    ((cons ,a ,d) 'fresh-pair)
    ((car ,x) 'safe-pair-read)
    ((cdr ,x) 'safe-pair-read)
    ((set-car! ,p ,v) 'mutation-hazard)
    ((set-cdr! ,p ,v) 'mutation-hazard)
    ((call/cc ,k) 'control-hazard)
    ((dynamic-wind ,b ,t ,a) 'control-hazard)
    ((raise ,v) 'control-hazard)
    (,x 'other)))

(define-femtopass femto-region-safety-check
  :reads '() :writes '()
  (Expr : () -> (region-safety)
    ((call/cc ,k) 'unsafe-control)
    ((dynamic-wind ,b ,t ,a) 'unsafe-control)
    ((%with-handler ,h ,t) 'unsafe-control)
    ((raise ,v) 'unsafe-control)
    ((set-car! ,p ,v) 'unsafe-mutation)
    ((set-cdr! ,p ,v) 'unsafe-mutation)
    ((vector-set! ,v ,i ,x) 'unsafe-mutation)
    ((%global-set! ,g ,x) 'unsafe-mutation)
    (,x 'safe)))

(set-car! *symbol-counter* *o3-sym-save-120c*)

;;; Read-only helper for Direct Cogen PSDS SRA-flattened scalar frames (#1363).
;;; Returns #t iff expr is pure, hazard-free, and uses only scalar/reader/vector-ref
;;; ops within bounded fuel (zero side effect on standard Scheme pass pipeline).
(define (uniqueness-psds-scalar-frame-safe? expr)
  (let ((fuel-box (cons 512 '())))
    (let walk ((e expr))
      (if (not (%ur-burn-fuel! fuel-box))
          #f
          (cond
            ((or (number? e) (boolean? e) (char? e) (string? e) (symbol? e) (null? e)) #t)
            ((not (pair? e)) #f)
            ((eq? (car e) 'quote) #t)
            ((or (%ur-control-hazard-op? (car e)) (%ur-mutation-op? (car e))) #f)
            ((eq? (car e) 'let)
             (and (pair? (cdr e)) (list? (cadr e))
                  (let blp ((bs (cadr e)))
                    (if (null? bs) #t
                        (and (pair? (car bs)) (pair? (cdar bs))
                             (walk (cadar bs)) (blp (cdr bs)))))
                  (let elp ((es (cddr e)))
                    (if (null? es) #t (and (walk (car es)) (elp (cdr es)))))))
            ((eq? (car e) 'if)
             (let elp ((es (cdr e)))
               (if (null? es) #t (and (walk (car es)) (elp (cdr es))))))
            ((or (%ur-pure-scalar-prim? (car e))
                 (memq (car e) '(vector-ref car cdr begin)))
             (let elp ((es (cdr e)))
               (if (null? es) #t (and (walk (car es)) (elp (cdr es))))))
            (else #f))))))
