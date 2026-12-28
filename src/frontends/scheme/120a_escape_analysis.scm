;;; =======================================================================
;;; Proteus Compiler Pass 120a: TBAA, Escape Analysis (Femto) & Borrow Hints
;;; Extracted from 120_alias_escape.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; =======================================================================
;;; Proteus Compiler Pass 6b: TBAA & Escape Analysis Nanopass
;;; Conforms to DSN-33 Section 8.5 & Issue #525
;;; Based on Cornell CS 6120 (Lesson 10 Alias Analysis) & Bacon's Unified Theory
;;;
;;; Features:
;;; 1. Type-Based Alias Analysis (TBAA): Proves non-interference between
;;;    disjoint Scheme type heaps (Pair, Closure, Vector, Raw memory).
;;;    Enables Redundant Load Elimination (RLE) across stores of disjoint types.
;;; 2. Flow-Sensitive Escape Analysis: Identifies local non-escaping `cons`
;;;    and `%make-closure` instances and promotes them to stack-allocated objects
;;;    (`%stack-cons`, `%make-stack-closure`), completely bypassing heap bump allocation.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Part 1: Type-Based Alias Analysis (TBAA) & Redundant Load Elimination
;;; -----------------------------------------------------------------------

;;; Returns the TBAA type class of a memory expression
;;; Returns 'pair, 'closure, 'vector, 'raw, or 'unknown
(define (tbaa-type-class expr)
  (if (not (pair? expr))
      'unknown
      (case (car expr)
        ((annotate) (tbaa-type-class (caddr expr)))
        ((car cdr set-car! set-cdr!) 'pair)
        ((%closure-ref %closure-set!) 'closure)
        ((vector-ref vector-set! %atomic-cas!) 'vector)
        ((bytevector-u8-ref bytevector-u8-set!) 'bytevector)
        ((%raw-load %raw-load-u8 %raw-store!) 'raw)
        (else 'unknown))))

;;; Predicate: Are two memory operations provably disjoint by type?
(define (tbaa-disjoint? t1 t2)
  (cond
    ((or (eq? t1 'unknown) (eq? t2 'unknown)) #f)
    ((eq? t1 t2) #f)
    (else #t)))

;;; Invalidate cached loads affected by a store expression
;;; If store is of type 'T, all cached loads of type 'T (or unknown) are invalidated,
;;; but cached loads of disjoint types are PRESERVED!
(define (tbaa-invalidate-loads store-expr avail-loads)
  (let ((st-type (tbaa-type-class store-expr)))
    (if (eq? st-type 'unknown)
        ;; Unknown store (e.g. arbitrary function call): conservative purge
        '()
        ;; Disjoint type store: retain all loads whose type class is disjoint
        (let loop ((loads avail-loads) (acc '()))
          (if (null? loads)
              (reverse acc)
              (let* ((entry (car loads))
                     (load-type (cadr entry)))
                (if (tbaa-disjoint? st-type load-type)
                    (loop (cdr loads) (cons entry acc))
                    (loop (cdr loads) acc))))))))

;;; Search for an available load matching (op target index/offset)
;;; Entry format: (load-expr type-class var-name)
(define (tbaa-find-load op-expr avail-loads)
  (let loop ((loads avail-loads))
    (if (null? loads)
        #f
        (let ((entry (car loads)))
          (if (equal? (car entry) op-expr)
              (caddr entry)
              (loop (cdr loads)))))))

;;; -----------------------------------------------------------------------
;;; Part 2: Flow-Sensitive Escape Analysis (Monotone Framework)
;;; -----------------------------------------------------------------------

(define *stack-alloc-attr* (string->symbol ":stack-alloc"))

;;; Lattice for escape analysis: Powerset of escaped variable symbols
(define *escape-lattice* (make-powerset-lattice 'escape-analysis #f))
(define (escape-lattice) *escape-lattice*)

(define (ae-unwrap-quote x)
  (if (and (pair? x) (eq? (car x) 'quote) (pair? (cdr x)) (null? (cddr x)))
      (cadr x)
      x))

(define (ae-list-ref lst idx)
  (let loop ((xs lst) (i idx))
    (cond
      ((null? xs) #f)
      ((<= i 0) (car xs))
      (else (loop (cdr xs) (- i 1))))))

(define (ae-proper-params-list? ps)
  (cond
    ((null? ps) #t)
    ((pair? ps) (and (symbol? (car ps)) (ae-proper-params-list? (cdr ps))))
    (else #f)))

;;; Collect all variables that escape a given expression context, consulting
;;; optional interprocedural callee parameter escape summary `summary-alist`.
;;; An object escapes if:
;;; - It is returned from the function (in tail position)
;;; - It is passed as an argument to an external call or an escaping callee parameter
;;; - It is stored into another escaping data structure or global
;;; Employs the Monotone Framework Lattice Join to ensure set deduplication and monotonicity.
(define (collect-escaped-vars-with-summary expr is-tail tco-context? summary-alist)
  (let ((lat (escape-lattice)))
    (cond
      ((symbol? expr)
       (if is-tail (list expr) (lattice-bottom lat)))
      ((not (pair? expr))
       (lattice-bottom lat))
      (else
       (let ((op (car expr)))
         (case op
           ((quote) (lattice-bottom lat))
           ((annotate)
            (collect-escaped-vars-with-summary (caddr expr) is-tail tco-context? summary-alist))
           ((if)
            (let ((test-esc (collect-escaped-vars-with-summary (cadr expr) #f tco-context? summary-alist))
                  (then-esc (collect-escaped-vars-with-summary (caddr expr) is-tail tco-context? summary-alist))
                  (else-esc (if (null? (cdddr expr))
                                (lattice-bottom lat)
                                (collect-escaped-vars-with-summary (cadddr expr) is-tail tco-context? summary-alist))))
              (lattice-join lat test-esc (lattice-join lat then-esc else-esc))))
           ((begin)
            (let loop ((es (cdr expr)) (acc (lattice-bottom lat)))
              (if (null? es)
                  acc
                  (let ((tail? (and is-tail (null? (cdr es)))))
                    (loop (cdr es)
                          (lattice-join lat acc
                                        (collect-escaped-vars-with-summary (car es) tail? tco-context? summary-alist)))))))
         ((let)
          (let* ((bindings (cadr expr))
                 (body (caddr expr))
                 (body-escs (collect-escaped-vars-with-summary body is-tail tco-context? summary-alist))
                 (b-escs
                  (let loop ((bs bindings) (acc (lattice-bottom lat)))
                    (if (null? bs) acc
                        (let* ((b (car bs))
                               (bvar (car b))
                               (brhs (cadr b))
                               (direct-alloc?
                                (and (pair? brhs)
                                     (memq (car brhs)
                                           '(quote annotate car cdr %closure-ref %global-ref
                                             cons %make-closure %make-closure-env))))
                               (rhs-escapes? (or (memq bvar body-escs) (not direct-alloc?))))
                          (loop (cdr bs)
                                (lattice-join lat acc
                                              (collect-escaped-vars-with-summary brhs rhs-escapes? tco-context? summary-alist))))))))
            (lattice-join lat b-escs body-escs)))
         ;; Safe local destructors: car, cdr, %closure-ref, null?, pair? do NOT cause target to escape
         ((car cdr null? pair? not zero? fixnum? integer? string? boolean?)
          (collect-escaped-vars-with-summary (cadr expr) #f tco-context? summary-alist))
         ((%closure-ref %global-ref)
          (lattice-bottom lat))
         ((%direct-call)
          (let* ((callee-sym (ae-unwrap-quote (cadr expr)))
                 (entry (if (and (symbol? callee-sym) (pair? summary-alist))
                            (assq callee-sym summary-alist)
                            #f))
                 (param-flags (if entry (cdr entry) #f))
                 (nflags (if (list? param-flags) (length param-flags) 0)))
            (let loop ((args (cddr expr)) (idx 0) (acc (lattice-bottom lat)))
              (if (null? args) acc
                  (let* ((arg (car args))
                         (arg-escapes?
                          (if (not entry)
                              #t
                              (if (< idx nflags)
                                  (ae-list-ref param-flags idx)
                                  #t)))
                         (arg-esc
                          (if arg-escapes?
                              (if (symbol? arg)
                                  (list arg)
                                  (collect-escaped-vars-with-summary arg #t tco-context? summary-alist))
                              (if (symbol? arg)
                                  (lattice-bottom lat)
                                  (collect-escaped-vars-with-summary arg #f tco-context? summary-alist)))))
                    (loop (cdr args) (+ idx 1) (lattice-join lat arg-esc acc)))))))
         ((%global-set!)
          (let ((stored-val (caddr expr)))
            (if (symbol? stored-val)
                (list stored-val)
                (collect-escaped-vars-with-summary stored-val #t tco-context? summary-alist))))
         ;; Mutations: both target (mutated container needs heap GC write barrier & survives call/cc rewind)
         ;; and stored value escape.
         ((set-car! set-cdr!)
          (let* ((target (cadr expr))
                 (stored-val (caddr expr))
                 (target-esc (if (symbol? target)
                                 (list target)
                                 (collect-escaped-vars-with-summary target #t tco-context? summary-alist)))
                 (val-esc (if (symbol? stored-val)
                              (list stored-val)
                              (collect-escaped-vars-with-summary stored-val #t tco-context? summary-alist))))
            (lattice-join lat target-esc val-esc)))
         ((vector-set!)
          (let ((stored-val (cadddr expr)))
            (if (symbol? stored-val)
                (lattice-join lat (list stored-val)
                              (lattice-join lat (collect-escaped-vars-with-summary (cadr expr) #t tco-context? summary-alist)
                                            (collect-escaped-vars-with-summary (caddr expr) #t tco-context? summary-alist)))
                (lattice-join lat (collect-escaped-vars-with-summary (cadr expr) #t tco-context? summary-alist)
                              (lattice-join lat (collect-escaped-vars-with-summary (caddr expr) #t tco-context? summary-alist)
                                            (collect-escaped-vars-with-summary stored-val #t tco-context? summary-alist))))))
         ((%cont-fun)
          (lattice-join lat
                        (collect-escaped-vars-with-summary (cadddr expr) #t tco-context? summary-alist)
                        (collect-escaped-vars-with-summary (cadr (cdddr expr)) is-tail tco-context? summary-alist)))
         ;; Standard function call or primitive: all arguments escape unless known safe
         (else
          (let ((args-esc
                 (let loop ((args (cdr expr)) (acc (lattice-bottom lat)))
                   (if (null? args) acc
                       (let ((arg (car args)))
                         (loop (cdr args)
                               (if (symbol? arg)
                                   (lattice-join lat (list arg) acc)
                                   (lattice-join lat (collect-escaped-vars-with-summary arg #t tco-context? summary-alist) acc))))))))
            (if (symbol? op)
                (if (and is-tail tco-context?)
                    (lattice-join lat (list op) args-esc)
                    args-esc)
                (lattice-join lat (collect-escaped-vars-with-summary op #t tco-context? summary-alist) args-esc))))))))))

(define (collect-escaped-vars-in expr is-tail tco-context?)
  (collect-escaped-vars-with-summary expr is-tail tco-context? '()))

(define (collect-escaped-vars expr is-tail)
  (collect-escaped-vars-with-summary expr is-tail #f '()))

;;; Compute interprocedural callee parameter escape summary over (%program functions main-expr).
;;; Returns alist: ((fn-label . (esc-param-0? esc-param-1? ...)) ...)
(define (compute-interprocedural-escape-summary program)
  (if (not (and (pair? program) (eq? (car program) '%program) (pair? (cdr program))))
      '()
      (let* ((functions (cadr program))
             (init-summary
              (let loop ((fs functions) (acc '()))
                (if (null? fs)
                    (reverse acc)
                    (let* ((fn-def (car fs))
                           (lbl (if (and (pair? fn-def) (pair? (cdr fn-def))) (cadr fn-def) #f))
                           (params (if (and (pair? fn-def) (pair? (cdr fn-def)) (pair? (cddr fn-def))) (caddr fn-def) '())))
                      (if (and lbl (ae-proper-params-list? params))
                          (loop (cdr fs) (cons (cons lbl (map (lambda (_p) #f) params)) acc))
                          (loop (cdr fs) acc)))))))
        (if (null? init-summary)
            '()
            (let iter-loop ((iter 0) (cur-summary init-summary))
              (if (>= iter 8)
                  cur-summary
                  (let* ((next-summary
                          (let loop ((fs functions) (acc '()))
                            (if (null? fs)
                                (reverse acc)
                                (let* ((fn-def (car fs))
                                       (lbl (cadr fn-def))
                                       (params (caddr fn-def))
                                       (body (cadddr fn-def)))
                                  (if (and lbl (ae-proper-params-list? params))
                                      (let* ((esc (collect-escaped-vars-with-summary body #t #t cur-summary))
                                             (flags (map (lambda (p) (if (memq p esc) #t #f)) params)))
                                        (loop (cdr fs) (cons (cons lbl flags) acc)))
                                      (loop (cdr fs) acc)))))))
                    (if (equal? next-summary cur-summary)
                        next-summary
                        (iter-loop (+ iter 1) next-summary)))))))))

;;; -----------------------------------------------------------------------
;;; Part 3: AST Transformation (Stack Promotion & Redundant Load Elimination)
;;; -----------------------------------------------------------------------



;;; -----------------------------------------------------------------------
;;; Phase N1 Borrow Hint Export (Issue #1044)
;;; -----------------------------------------------------------------------

(define (alias-export-borrow-hints fn-def)
  (if (not (and (pair? fn-def) (>= (length fn-def) 4) (eq? (car fn-def) '%function)))
      '()
      (let* ((params (caddr fn-def))
             (body (cadddr fn-def))
             (escaped (collect-escaped-vars-in body #t #t)))
        (let loop ((ps (if (list? params) params '())) (acc '()))
          (if (null? ps)
              (reverse acc)
              (let ((p (car ps)))
                (if (and (symbol? p) (not (memq p escaped)))
                    (loop (cdr ps) (cons (list p 'non-escaped-unique) acc))
                    (loop (cdr ps) acc))))))))

;;; -----------------------------------------------------------------------
;;; Declarative Escape Classification Femtopass (Issue #1297 / Phase O1)
;;; -----------------------------------------------------------------------

;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o1-sym-save-120a* (car *symbol-counter*))

(define-femtopass femto-escape-alloc-kind
  :reads '() :writes '()
  (Expr : () -> (alloc-kind)
    ((cons ,a ,d) 'pair-alloc)
    ((make-vector ,n) 'vector-alloc)
    ((make-vector ,n ,v) 'vector-alloc)
    ((%make-closure ,fn . ,env) 'closure-alloc)
    (,x 'other)))

(set-car! *symbol-counter* *o1-sym-save-120a*)
