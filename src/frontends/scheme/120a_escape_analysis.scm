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

;;; Conservatively invalidate cached TBAA loads across arbitrary expressions
;;; (handles nested stores, calls, global writes, control flow, and let bindings, #1453).
(define (tbaa-invalidate-expr-list-loads exprs avail-loads)
  (let loop ((es exprs) (loads avail-loads))
    (if (or (null? loads) (null? es))
        loads
        (loop (cdr es) (tbaa-invalidate-expr-loads (car es) loads)))))

(define (tbaa-invalidate-expr-loads expr avail-loads)
  (if (or (null? avail-loads) (not (pair? expr)))
      avail-loads
      (let ((op (car expr)))
        (cond
          ((or (eq? op 'quote) (eq? op '%global-ref))
           avail-loads)
          ((eq? op 'annotate)
           (if (and (pair? (cdr expr)) (pair? (cddr expr)))
               (tbaa-invalidate-expr-loads (caddr expr) avail-loads)
               avail-loads))
          ((memq op '(set-car! set-cdr! %closure-set! vector-set! bytevector-u8-set! %raw-store! %atomic-cas! %memory-fence))
           (let ((after-args (tbaa-invalidate-expr-list-loads (cdr expr) avail-loads)))
             (tbaa-invalidate-loads expr after-args)))
          ((memq op '(car cdr %closure-ref cons %stack-cons %make-closure %make-stack-closure %make-closure-env
                      not eq? eqv? null? pair? number? boolean? symbol? string? vector? zero? fixnum? integer?
                      + - * < <= > >= =
                      vector-ref vector-length bytevector-u8-ref bytevector-length string-ref string-length
                      fx+ fx- fx* fxadd1 fxsub1))
           (tbaa-invalidate-expr-list-loads (cdr expr) avail-loads))
          ((or (eq? op 'begin) (eq? op 'if))
           (tbaa-invalidate-expr-list-loads (cdr expr) avail-loads))
          ((eq? op 'let)
           (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
               (let* ((after-rhs (let loop ((bs (cadr expr)) (loads avail-loads))
                                   (if (or (null? loads) (null? bs))
                                       loads
                                       (let ((b (car bs)))
                                         (loop (cdr bs)
                                               (if (and (pair? b) (pair? (cdr b)))
                                                   (tbaa-invalidate-expr-loads (cadr b) loads)
                                                   '())))))))
                 (tbaa-invalidate-expr-loads (caddr expr) after-rhs))
               '()))
          ((eq? op '%cont-fun)
           (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)) (pair? (cddddr expr)))
               (let ((after-fn (tbaa-invalidate-expr-loads (cadddr expr) avail-loads)))
                 (tbaa-invalidate-expr-loads (cadr (cdddr expr)) after-fn))
               '()))
          (else
           ;; Calls (%direct-call, general calls), %global-set!, or unknown ops: purge conservatively
           '())))))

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

(define (%ae-summary->ht summary)
  (if (or (null? summary) (vector? summary))
      summary
      (let ((ht (make-vector 256 '())))
        (let loop ((xs summary))
          (if (null? xs)
              ht
              (let* ((e (car xs))
                     (k (car e)))
                (if (symbol? k)
                    (let ((b (bitwise-and (symbol->hash-idx k) 255)))
                      (vector-set! ht b (cons e (vector-ref ht b)))))
                (loop (cdr xs))))))))

(define (%ae-summary-ref summary key)
  (cond
    ((not (symbol? key)) #f)
    ((vector? summary)
     (assq key (vector-ref summary (bitwise-and (symbol->hash-idx key) 255))))
    ((pair? summary)
     (assq key summary))
    (else #f)))

(define (%ae-symset-add! vec list-box sym)
  (if (symbol? sym)
      (let* ((b (bitwise-and (symbol->hash-idx sym) 63))
             (cur (vector-ref vec b)))
        (if (not (memq sym cur))
            (begin
              (vector-set! vec b (cons sym cur))
              (set-car! list-box (cons sym (car list-box))))))))

;;; Collect all variables that escape a given expression context, consulting
;;; optional interprocedural callee parameter escape summary `summary-alist` (alist or hash vector).
;;; Uses a mutable 64-bucket hash set accumulator to avoid O(N^2) lattice-join (Issue #1431).
(define (collect-escaped-vars-into! expr is-tail tco-context? summary vec list-box)
  (cond
    ((symbol? expr)
     (if is-tail (%ae-symset-add! vec list-box expr)))
    ((not (pair? expr)) #f)
    (else
     (let ((op (car expr)))
       (case op
         ((quote %closure-ref %global-ref) #f)
         ((annotate)
          (collect-escaped-vars-into! (caddr expr) is-tail tco-context? summary vec list-box))
         ((if)
          (collect-escaped-vars-into! (cadr expr) #f tco-context? summary vec list-box)
          (collect-escaped-vars-into! (caddr expr) is-tail tco-context? summary vec list-box)
          (if (not (null? (cdddr expr)))
              (collect-escaped-vars-into! (cadddr expr) is-tail tco-context? summary vec list-box)))
         ((begin)
          (let loop ((es (cdr expr)))
            (if (pair? es)
                (begin
                  (collect-escaped-vars-into! (car es) (and is-tail (null? (cdr es))) tco-context? summary vec list-box)
                  (loop (cdr es))))))
         ((let)
          (let* ((bindings (cadr expr))
                 (body (caddr expr)))
            (collect-escaped-vars-into! body is-tail tco-context? summary vec list-box)
            (let loop ((bs bindings))
              (if (pair? bs)
                  (let* ((b (car bs))
                         (bvar (car b))
                         (brhs (cadr b))
                         (direct-alloc?
                          (and (pair? brhs)
                               (memq (car brhs)
                                     '(quote annotate car cdr %closure-ref %global-ref
                                       cons %make-closure %make-closure-env))))
                         (rhs-escapes?
                          (or (not direct-alloc?)
                              (and (symbol? bvar)
                                   (memq bvar (vector-ref vec (bitwise-and (symbol->hash-idx bvar) 63)))
                                   #t))))
                    (collect-escaped-vars-into! brhs rhs-escapes? tco-context? summary vec list-box)
                    (loop (cdr bs)))))))
         ;; Safe local destructors: car, cdr, %closure-ref, null?, pair? do NOT cause target to escape
         ((car cdr null? pair? not zero? fixnum? integer? string? boolean?)
          (collect-escaped-vars-into! (cadr expr) #f tco-context? summary vec list-box))
         ((%direct-call)
          (let* ((callee-sym (ae-unwrap-quote (cadr expr)))
                 (entry (%ae-summary-ref summary callee-sym))
                 (param-flags (if entry (cdr entry) #f))
                 (nflags (if (list? param-flags) (length param-flags) 0)))
            (let loop ((args (cddr expr)) (idx 0))
              (if (pair? args)
                  (let* ((arg (car args))
                         (arg-escapes?
                          (if (not entry)
                              #t
                              (if (< idx nflags)
                                  (ae-list-ref param-flags idx)
                                  #t))))
                    (if arg-escapes?
                        (if (symbol? arg)
                            (%ae-symset-add! vec list-box arg)
                            (collect-escaped-vars-into! arg #t tco-context? summary vec list-box))
                        (if (not (symbol? arg))
                            (collect-escaped-vars-into! arg #f tco-context? summary vec list-box)))
                    (loop (cdr args) (+ idx 1)))))))
         ((%global-set!)
          (let ((stored-val (caddr expr)))
            (if (symbol? stored-val)
                (%ae-symset-add! vec list-box stored-val)
                (collect-escaped-vars-into! stored-val #t tco-context? summary vec list-box))))
         ;; Mutations: both target (mutated container needs heap GC write barrier & survives call/cc rewind)
         ;; and stored value escape.
         ((set-car! set-cdr!)
          (let* ((target (cadr expr))
                 (stored-val (caddr expr)))
            (if (symbol? target)
                (%ae-symset-add! vec list-box target)
                (collect-escaped-vars-into! target #t tco-context? summary vec list-box))
            (if (symbol? stored-val)
                (%ae-symset-add! vec list-box stored-val)
                (collect-escaped-vars-into! stored-val #t tco-context? summary vec list-box))))
         ((vector-set!)
          (let ((stored-val (cadddr expr)))
            (if (symbol? stored-val)
                (%ae-symset-add! vec list-box stored-val)
                (collect-escaped-vars-into! stored-val #t tco-context? summary vec list-box))
            (collect-escaped-vars-into! (cadr expr) #t tco-context? summary vec list-box)
            (collect-escaped-vars-into! (caddr expr) #t tco-context? summary vec list-box)))
         ((%cont-fun)
          (collect-escaped-vars-into! (cadddr expr) #t tco-context? summary vec list-box)
          (collect-escaped-vars-into! (cadr (cdddr expr)) is-tail tco-context? summary vec list-box))
         ;; Standard function call or primitive: all arguments escape unless known safe
         (else
          (let loop ((args (cdr expr)))
            (if (pair? args)
                (let ((arg (car args)))
                  (if (symbol? arg)
                      (%ae-symset-add! vec list-box arg)
                      (collect-escaped-vars-into! arg #t tco-context? summary vec list-box))
                  (loop (cdr args)))))
          (if (symbol? op)
              (if (and is-tail tco-context?)
                  (%ae-symset-add! vec list-box op))
              (collect-escaped-vars-into! op #t tco-context? summary vec list-box))))))))

(define (collect-escaped-vars-with-summary expr is-tail tco-context? summary-alist)
  (let ((vec (make-vector 64 '()))
        (list-box (cons '() '())))
    (collect-escaped-vars-into! expr is-tail tco-context? summary-alist vec list-box)
    (car list-box)))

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
                  (let* ((cur-ht (%ae-summary->ht cur-summary))
                         (next-summary
                          (let loop ((fs functions) (acc '()))
                            (if (null? fs)
                                (reverse acc)
                                (let* ((fn-def (car fs))
                                       (lbl (cadr fn-def))
                                       (params (caddr fn-def))
                                       (body (cadddr fn-def)))
                                  (if (and lbl (ae-proper-params-list? params))
                                      (let* ((esc (collect-escaped-vars-with-summary body #t #t cur-ht))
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
