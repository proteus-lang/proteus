;;; =======================================================================
;;; Python 3.12 Frontend: LEGB / PEP 709 / PEP 695 Scope Analyzer
;;; Conforms to Python 3.12 Execution Model, PEP 572/695/709, DSN-33-11 §4.5
;;; & Issue #1461 (Phase Py0)
;;; Reuses src/core/binding.scm (<binding>, make-binding, next-binding-id!).
;;; Zero external dependencies. Strict Proteus self-hosting Scheme subset.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. <py-scope> Data Structure
;;; -----------------------------------------------------------------------

(define *py-scope-id-counter* (cons 0 '()))

(define (py-reset-scope-counter!)
  (set-car! *py-scope-id-counter* 0))

(define (%py-next-scope-id!)
  (let ((id (car *py-scope-id-counter*)))
    (set-car! *py-scope-id-counter* (+ id 1))
    id))

(define-record-type <py-scope>
  (%make-py-scope id kind name parent children params locals globals nonlocals
                  type-params reads bindings inlined-comps first-decl-spans)
  py-scope?
  (id               py-scope-id)
  (kind             py-scope-kind)
  (name             py-scope-name)
  (parent           py-scope-parent)
  (children         py-scope-children         py-scope-children-set!)
  (params           py-scope-params           py-scope-params-set!)
  (locals           py-scope-locals           py-scope-locals-set!)
  (globals          py-scope-globals          py-scope-globals-set!)
  (nonlocals        py-scope-nonlocals        py-scope-nonlocals-set!)
  (type-params      py-scope-type-params      py-scope-type-params-set!)
  (reads            py-scope-reads            py-scope-reads-set!)
  (bindings         py-scope-bindings         py-scope-bindings-set!)
  (inlined-comps    py-scope-inlined-comps    py-scope-inlined-comps-set!)
  (first-decl-spans py-scope-decl-spans       py-scope-decl-spans-set!))

(define (make-py-scope parent kind name)
  (let ((sc (%make-py-scope (%py-next-scope-id!) kind name parent '()
                            '() '() '() '() '() '() '() 0 '())))
    (if (py-scope? parent)
        (py-scope-children-set! parent (append (py-scope-children parent) (list sc))))
    sc))

(define (py-scope-lookup-entry scope sym)
  (let ((s (if (symbol? sym) sym (string->symbol sym))))
    (assq s (py-scope-bindings scope))))

(define (py-scope-lookup-kind scope sym)
  (let ((e (py-scope-lookup-entry scope sym)))
    (if e (cddr e) #f)))

(define (py-scope-lookup-binding-id scope sym)
  (let ((e (py-scope-lookup-entry scope sym)))
    (if e (cadr e) #f)))

;;; -----------------------------------------------------------------------
;;; 2. Symbol List Helpers
;;; -----------------------------------------------------------------------

(define (%py-to-sym x)
  (cond
    ((symbol? x) x)
    ((string? x) (string->symbol x))
    (else #f)))

(define (%py-add-unique-sym lst sym)
  (if (and sym (not (memq sym lst)))
      (cons sym lst)
      lst))

(define (%py-record-span! scope sym span)
  (if (and sym span (not (assq sym (py-scope-decl-spans scope))))
      (py-scope-decl-spans-set! scope (cons (cons sym span) (py-scope-decl-spans scope)))))

(define (%py-lookup-span scope sym)
  (let ((hit (assq sym (py-scope-decl-spans scope))))
    (if hit (cdr hit) #f)))

(define (%py-add-param! scope sym span)
  (let ((s (%py-to-sym sym)))
    (if s
        (begin
          (py-scope-params-set! scope (%py-add-unique-sym (py-scope-params scope) s))
          (%py-record-span! scope s span)))))

(define (%py-add-local! scope sym span)
  (let ((s (%py-to-sym sym)))
    (if s
        (begin
          (py-scope-locals-set! scope (%py-add-unique-sym (py-scope-locals scope) s))
          (%py-record-span! scope s span)))))

(define (%py-add-global! scope sym span)
  (let ((s (%py-to-sym sym)))
    (if s
        (begin
          (py-scope-globals-set! scope (%py-add-unique-sym (py-scope-globals scope) s))
          (%py-record-span! scope s span)))))

(define (%py-add-nonlocal! scope sym span)
  (let ((s (%py-to-sym sym)))
    (if s
        (begin
          (py-scope-nonlocals-set! scope (%py-add-unique-sym (py-scope-nonlocals scope) s))
          (%py-record-span! scope s span)))))

(define (%py-add-type-param! scope sym span)
  (let ((s (%py-to-sym sym)))
    (if s
        (begin
          (py-scope-type-params-set! scope (%py-add-unique-sym (py-scope-type-params scope) s))
          (%py-record-span! scope s span)))))

(define (%py-add-read! scope sym)
  (let ((s (%py-to-sym sym)))
    (if s
        (py-scope-reads-set! scope (%py-add-unique-sym (py-scope-reads scope) s)))))

(define (%py-set-binding! scope sym kind span)
  (let* ((existing (assq sym (py-scope-bindings scope))))
    (if existing
        (set-cdr! (cdr existing) kind)
        (let* ((bid (next-binding-id!))
               (usym (string->symbol
                      (string-append "py_"
                                     (string-append (symbol->string sym)
                                                    (string-append "_" (number->string bid))))))
               (b (make-binding bid sym usym kind 'ordinary (py-scope-id scope)
                                kind #f 'local '() span)))
          (py-scope-bindings-set! scope
                                  (cons (cons sym (cons (binding-id b) kind))
                                        (py-scope-bindings scope)))))))

;;; -----------------------------------------------------------------------
;;; 3. Target Name Extraction & Scope-Walking Error Helper
;;; -----------------------------------------------------------------------

(define (%py-scope-err msg span)
  (list 'err 'SyntaxError msg span))

(define (%py-err-res? r)
  (and (pair? r) (eq? (car r) 'err)))

(define (%py-extract-target-names target)
  (if (not (pair? target))
      '()
      (let ((tag (car target)))
        (cond
          ((eq? tag 'py-name)
           (let ((s (%py-to-sym (list-ref target 2))))
             (if s (list (cons s (cadr target))) '())))
          ((or (eq? tag 'py-tuple) (eq? tag 'py-list))
           (let loop ((elts (list-ref target 2)) (acc '()))
             (if (null? elts)
                 acc
                 (loop (cdr elts) (append acc (%py-extract-target-names (car elts)))))))
          ((eq? tag 'py-starred)
           (%py-extract-target-names (list-ref target 2)))
          (else '())))))

(define (%py-add-import-alias-local! scope alias span)
  (if (and (pair? alias) (eq? (car alias) 'py-alias))
      (let ((name (list-ref alias 1))
            (asname (list-ref alias 2)))
        (cond
          ((and asname (not (equal? asname "*")))
           (%py-add-local! scope asname span))
          ((and name (not (equal? name "*")))
           (let* ((ns (if (symbol? name) (symbol->string name) name))
                  (dot-pos (let find ((i 0) (len (string-length ns)))
                             (cond
                               ((>= i len) #f)
                               ((char=? (string-ref ns i) #\.) i)
                               (else (find (+ i 1) len)))))
                  (bound (if dot-pos (substring ns 0 dot-pos) ns)))
             (%py-add-local! scope bound span)))))))

(define (%py-collect-pattern! scope pat)
  (if (pair? pat)
      (let ((tag (car pat))
            (span (cadr pat)))
        (cond
          ((eq? tag 'py-match-as)
           (let ((sub (list-ref pat 2))
                 (name (list-ref pat 3)))
             (if sub (%py-collect-pattern! scope sub))
             (if (and name (not (equal? name "_")) (not (eq? name '_)))
                 (%py-add-local! scope name span))))
          ((eq? tag 'py-match-star)
           (let ((name (list-ref pat 2)))
             (if (and name (not (equal? name "_")) (not (eq? name '_)))
                 (%py-add-local! scope name span))))
          ((eq? tag 'py-match-mapping)
           (let ((keys (list-ref pat 2))
                 (pats (list-ref pat 3))
                 (rest (list-ref pat 4)))
             (let kloop ((ks keys))
               (if (pair? ks)
                   (begin (%py-collect-expr! scope (car ks) '()) (kloop (cdr ks)))))
             (let ploop ((ps pats))
               (if (pair? ps)
                   (begin (%py-collect-pattern! scope (car ps)) (ploop (cdr ps)))))
             (if (and rest (not (equal? rest "_")) (not (eq? rest '_)))
                 (%py-add-local! scope rest span))))
          ((eq? tag 'py-match-sequence)
           (let loop ((ps (list-ref pat 2)))
             (if (pair? ps)
                 (begin (%py-collect-pattern! scope (car ps)) (loop (cdr ps))))))
          ((eq? tag 'py-match-or)
           (let loop ((ps (list-ref pat 2)))
             (if (pair? ps)
                 (begin (%py-collect-pattern! scope (car ps)) (loop (cdr ps))))))
          ((eq? tag 'py-match-class)
           (begin
             (%py-collect-expr! scope (list-ref pat 2) '())
             (let ploop ((ps (list-ref pat 3)))
               (if (pair? ps)
                   (begin (%py-collect-pattern! scope (car ps)) (ploop (cdr ps)))))
             (let kloop ((ps (list-ref pat 5)))
               (if (pair? ps)
                   (begin (%py-collect-pattern! scope (car ps)) (kloop (cdr ps)))))))
          ((eq? tag 'py-match-value)
           (%py-collect-expr! scope (list-ref pat 2) '()))
          (else #t)))))

(define (%py-collect-arguments-params! fn-scope args-node)
  (let ((add-arg (lambda (a)
                   (if (and (pair? a) (eq? (car a) 'py-arg))
                       (%py-add-param! fn-scope (list-ref a 2) (cadr a))))))
    (let loop1 ((xs (list-ref args-node 1))) (if (pair? xs) (begin (add-arg (car xs)) (loop1 (cdr xs)))))
    (let loop2 ((xs (list-ref args-node 2))) (if (pair? xs) (begin (add-arg (car xs)) (loop2 (cdr xs)))))
    (if (list-ref args-node 3) (add-arg (list-ref args-node 3)))
    (let loop4 ((xs (list-ref args-node 4))) (if (pair? xs) (begin (add-arg (car xs)) (loop4 (cdr xs)))))
    (if (list-ref args-node 6) (add-arg (list-ref args-node 6)))))

(define (%py-collect-arguments-defaults-annots! outer-scope args-node comp-vars)
  (let ((visit-ann (lambda (a)
                     (if (and (pair? a) (eq? (car a) 'py-arg) (list-ref a 3))
                         (%py-collect-expr! outer-scope (list-ref a 3) comp-vars)
                         #t))))
    (let loop ((xs (list-ref args-node 1)))
      (if (pair? xs)
          (let ((r (visit-ann (car xs))))
            (if (%py-err-res? r) r (loop (cdr xs))))
          (let loop2 ((ys (list-ref args-node 2)))
            (if (pair? ys)
                (let ((r (visit-ann (car ys))))
                  (if (%py-err-res? r) r (loop2 (cdr ys))))
                (let loop3 ((zs (list-ref args-node 5)))
                  (if (pair? zs)
                      (let ((r (if (car zs) (%py-collect-expr! outer-scope (car zs) comp-vars) #t)))
                        (if (%py-err-res? r) r (loop3 (cdr zs))))
                      (let loop4 ((ds (list-ref args-node 7)))
                        (if (pair? ds)
                            (let ((r (%py-collect-expr! outer-scope (car ds) comp-vars)))
                              (if (%py-err-res? r) r (loop4 (cdr ds))))
                            #t))))))))))

(define (%py-collect-type-params! tp-scope type-params comp-vars)
  (let loop ((tps type-params))
    (if (null? tps)
        #t
        (let* ((tp (car tps))
               (tag (car tp))
               (span (cadr tp))
               (name (list-ref tp 2)))
          (%py-add-type-param! tp-scope name span)
          (let ((r (if (and (eq? tag 'py-type-var) (list-ref tp 3))
                       (%py-collect-expr! tp-scope (list-ref tp 3) comp-vars)
                       #t)))
            (if (%py-err-res? r) r (loop (cdr tps))))))))

(define (%py-collect-target-expr! scope target comp-vars)
  (if (not (pair? target))
      #t
      (let ((tag (car target)))
        (cond
          ((eq? tag 'py-name)
           (%py-add-local! scope (list-ref target 2) (cadr target))
           #t)
          ((or (eq? tag 'py-tuple) (eq? tag 'py-list))
           (let loop ((elts (list-ref target 2)))
             (if (null? elts)
                 #t
                 (let ((r (%py-collect-target-expr! scope (car elts) comp-vars)))
                   (if (%py-err-res? r) r (loop (cdr elts)))))))
          ((eq? tag 'py-starred)
           (%py-collect-target-expr! scope (list-ref target 2) comp-vars))
          (else
           (%py-collect-expr! scope target comp-vars))))))

(define (%py-collect-expr-list! scope exprs comp-vars)
  (let loop ((es exprs))
    (if (null? es)
        #t
        (let ((r (if (car es) (%py-collect-expr! scope (car es) comp-vars) #t)))
          (if (%py-err-res? r) r (loop (cdr es)))))))

(define (%py-collect-inlined-comp! scope generators body-exprs comp-vars)
  ;; PEP 709: list/set/dict comprehensions are inlined in enclosing scope.
  ;; Iteration variables stay comprehension-local for walrus conflict checks.
  (py-scope-inlined-comps-set! scope (+ (py-scope-inlined-comps scope) 1))
  (let gen-loop ((gs generators) (active-vars comp-vars))
    (if (null? gs)
        (%py-collect-expr-list! scope body-exprs active-vars)
        (let* ((g (car gs))
               (target (list-ref g 1))
               (iter-expr (list-ref g 2))
               (ifs (list-ref g 3))
               (r-iter (%py-collect-expr! scope iter-expr active-vars)))
          (if (%py-err-res? r-iter)
              r-iter
              (let* ((tnames (%py-extract-target-names target))
                     (next-vars (let add-t ((ts tnames) (acc active-vars))
                                  (if (null? ts)
                                      acc
                                      (add-t (cdr ts) (%py-add-unique-sym acc (caar ts))))))
                     (r-ifs (%py-collect-expr-list! scope ifs next-vars)))
                (if (%py-err-res? r-ifs)
                    r-ifs
                    (gen-loop (cdr gs) next-vars))))))))

(define (%py-collect-expr! scope expr comp-vars)
  (if (not (pair? expr))
      #t
      (let ((tag (car expr))
            (span (cadr expr)))
        (cond
          ((eq? tag 'py-name)
           (let ((s (%py-to-sym (list-ref expr 2)))
                 (ctx (list-ref expr 3)))
             (cond
               ((eq? ctx 'load)
                ;; Do not mark PEP 709 inline comprehension iteration vars as outer reads
                (if (and s (not (memq s comp-vars)))
                    (%py-add-read! scope s)))
               ((or (eq? ctx 'store) (eq? ctx 'del))
                (%py-add-local! scope s span))))
           #t)
          ((eq? tag 'py-constant) #t)
          ((eq? tag 'py-named-expr)
           ;; PEP 572 walrus operator :=
           (let* ((target (list-ref expr 2))
                  (val (list-ref expr 3))
                  (tname (if (and (pair? target) (eq? (car target) 'py-name))
                             (%py-to-sym (list-ref target 2))
                             #f)))
             (cond
               ((and (pair? comp-vars) tname (memq tname comp-vars))
                (%py-scope-err "assignment expression cannot rebind comprehension iteration variable" span))
               ((and (pair? comp-vars) (eq? (py-scope-kind scope) 'py-class))
                (%py-scope-err "assignment expression within a comprehension cannot be used in a class body" span))
               (else
                (let ((r (%py-collect-expr! scope val comp-vars)))
                  (if (%py-err-res? r)
                      r
                      (begin
                        (if tname (%py-add-local! scope tname span))
                        #t)))))))
          ((or (eq? tag 'py-list-comp) (eq? tag 'py-set-comp))
           (%py-collect-inlined-comp! scope (list-ref expr 3) (list (list-ref expr 2)) comp-vars))
          ((eq? tag 'py-dict-comp)
           (%py-collect-inlined-comp! scope (list-ref expr 4) (list (list-ref expr 2) (list-ref expr 3)) comp-vars))
          ((eq? tag 'py-gen-exp)
           ;; Generator expressions are NOT inlined by PEP 709
           (let* ((gens (list-ref expr 3))
                  (elt (list-ref expr 2))
                  (gscope (make-py-scope scope 'py-genexp "<genexpr>")))
             (if (null? gens)
                 (%py-collect-expr! gscope elt '())
                 (let* ((g0 (car gens))
                        (r0 (%py-collect-expr! scope (list-ref g0 2) comp-vars)))
                   (if (%py-err-res? r0)
                       r0
                       (let* ((t0 (%py-extract-target-names (list-ref g0 1)))
                              (gvars (let add-t ((ts t0) (acc '()))
                                       (if (null? ts) acc
                                           (begin
                                             (%py-add-local! gscope (caar ts) (cdar ts))
                                             (add-t (cdr ts) (%py-add-unique-sym acc (caar ts)))))))
                              (ri0 (%py-collect-expr-list! gscope (list-ref g0 3) gvars)))
                         (if (%py-err-res? ri0)
                             ri0
                             (let gloop ((rest (cdr gens)) (av gvars))
                               (if (null? rest)
                                   (%py-collect-expr! gscope elt av)
                                   (let* ((gg (car rest))
                                          (r-it (%py-collect-expr! gscope (list-ref gg 2) av)))
                                     (if (%py-err-res? r-it)
                                         r-it
                                         (let* ((tt (%py-extract-target-names (list-ref gg 1)))
                                                (nav (let add-tt ((ts tt) (acc av))
                                                       (if (null? ts) acc
                                                           (begin
                                                             (%py-add-local! gscope (caar ts) (cdar ts))
                                                             (add-tt (cdr ts) (%py-add-unique-sym acc (caar ts)))))))
                                                (ri (%py-collect-expr-list! gscope (list-ref gg 3) nav)))
                                           (if (%py-err-res? ri) ri (gloop (cdr rest) nav))))))))))))))
          ((eq? tag 'py-lambda)
           (let* ((args-node (list-ref expr 2))
                  (body (list-ref expr 3))
                  (r-def (%py-collect-arguments-defaults-annots! scope args-node comp-vars)))
             (if (%py-err-res? r-def)
                 r-def
                 (let ((lscope (make-py-scope scope 'py-function "<lambda>")))
                   (%py-collect-arguments-params! lscope args-node)
                   (%py-collect-expr! lscope body '())))))
          ((eq? tag 'py-bin-op)
           (let ((r1 (%py-collect-expr! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1 (%py-collect-expr! scope (list-ref expr 4) comp-vars))))
          ((eq? tag 'py-unary-op)
           (%py-collect-expr! scope (list-ref expr 3) comp-vars))
          ((eq? tag 'py-bool-op)
           (%py-collect-expr-list! scope (list-ref expr 3) comp-vars))
          ((eq? tag 'py-if-exp)
           (%py-collect-expr-list! scope (list (list-ref expr 2) (list-ref expr 3) (list-ref expr 4)) comp-vars))
          ((eq? tag 'py-dict)
           (let ((r1 (%py-collect-expr-list! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1 (%py-collect-expr-list! scope (list-ref expr 3) comp-vars))))
          ((or (eq? tag 'py-set) (eq? tag 'py-joined-str) (eq? tag 'py-list) (eq? tag 'py-tuple))
           (%py-collect-expr-list! scope (list-ref expr 2) comp-vars))
          ((eq? tag 'py-compare)
           (let ((r1 (%py-collect-expr! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1 (%py-collect-expr-list! scope (list-ref expr 4) comp-vars))))
          ((eq? tag 'py-call)
           (let ((r1 (%py-collect-expr! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1
                 (let ((r2 (%py-collect-expr-list! scope (list-ref expr 3) comp-vars)))
                   (if (%py-err-res? r2) r2
                       (let kloop ((kws (list-ref expr 4)))
                         (if (null? kws) #t
                             (let ((rk (%py-collect-expr! scope (list-ref (car kws) 2) comp-vars)))
                               (if (%py-err-res? rk) rk (kloop (cdr kws)))))))))))
          ((eq? tag 'py-formatted-value)
           (let ((r1 (%py-collect-expr! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1
                 (if (list-ref expr 4)
                     (%py-collect-expr! scope (list-ref expr 4) comp-vars)
                     #t))))
          ((eq? tag 'py-attribute)
           (%py-collect-expr! scope (list-ref expr 2) comp-vars))
          ((eq? tag 'py-subscript)
           (let ((r1 (%py-collect-expr! scope (list-ref expr 2) comp-vars)))
             (if (%py-err-res? r1) r1 (%py-collect-expr! scope (list-ref expr 3) comp-vars))))
          ((eq? tag 'py-starred)
           (%py-collect-expr! scope (list-ref expr 2) comp-vars))
          ((eq? tag 'py-slice)
           (%py-collect-expr-list! scope (list (list-ref expr 2) (list-ref expr 3) (list-ref expr 4)) comp-vars))
          ((or (eq? tag 'py-await) (eq? tag 'py-yield-from))
           (%py-collect-expr! scope (list-ref expr 2) comp-vars))
          ((eq? tag 'py-yield)
           (if (list-ref expr 2) (%py-collect-expr! scope (list-ref expr 2) comp-vars) #t))
          (else #t)))))

(define (%py-collect-stmt-list! scope stmts)
  (let loop ((ss stmts))
    (if (null? ss)
        #t
        (let ((r (%py-collect-stmt! scope (car ss))))
          (if (%py-err-res? r) r (loop (cdr ss)))))))

(define (%py-collect-stmt! scope stmt)
  (if (not (pair? stmt))
      #t
      (let ((tag (car stmt))
            (span (cadr stmt)))
        (cond
          ((or (eq? tag 'py-func-def) (eq? tag 'py-async-func-def))
           (let* ((name (list-ref stmt 2))
                  (type-params (list-ref stmt 3))
                  (args-node (list-ref stmt 4))
                  (body (list-ref stmt 5))
                  (decorators (list-ref stmt 6))
                  (returns (list-ref stmt 7)))
             (%py-add-local! scope name span)
             (let ((r-dec (%py-collect-expr-list! scope decorators '())))
               (if (%py-err-res? r-dec)
                   r-dec
                   (let ((enclosing (if (pair? type-params)
                                        (make-py-scope scope 'py-type-params
                                                       (string-append "<tp:" (if (symbol? name) (symbol->string name) name)))
                                        scope)))
                     (let ((r-tp (if (pair? type-params)
                                     (%py-collect-type-params! enclosing type-params '())
                                     #t)))
                       (if (%py-err-res? r-tp)
                           r-tp
                           (let ((r-def (%py-collect-arguments-defaults-annots! enclosing args-node '())))
                             (if (%py-err-res? r-def)
                                 r-def
                                 (let ((r-ret (if returns (%py-collect-expr! enclosing returns '()) #t)))
                                   (if (%py-err-res? r-ret)
                                       r-ret
                                       (let ((fn-scope (make-py-scope enclosing 'py-function name)))
                                         (%py-collect-arguments-params! fn-scope args-node)
                                         (%py-collect-stmt-list! fn-scope body)))))))))))))
          ((eq? tag 'py-class-def)
           (let* ((name (list-ref stmt 2))
                  (type-params (list-ref stmt 3))
                  (bases (list-ref stmt 4))
                  (keywords (list-ref stmt 5))
                  (body (list-ref stmt 6))
                  (decorators (list-ref stmt 7)))
             (%py-add-local! scope name span)
             (let ((r-dec (%py-collect-expr-list! scope decorators '())))
               (if (%py-err-res? r-dec)
                   r-dec
                   (let ((enclosing (if (pair? type-params)
                                        (make-py-scope scope 'py-type-params
                                                       (string-append "<tp:" (if (symbol? name) (symbol->string name) name)))
                                        scope)))
                     (let ((r-tp (if (pair? type-params)
                                     (%py-collect-type-params! enclosing type-params '())
                                     #t)))
                       (if (%py-err-res? r-tp)
                           r-tp
                           (let ((r-b (%py-collect-expr-list! enclosing bases '())))
                             (if (%py-err-res? r-b)
                                 r-b
                                 (let ((r-k (let kloop ((kws keywords))
                                              (if (null? kws) #t
                                                  (let ((rk (%py-collect-expr! enclosing (list-ref (car kws) 2) '())))
                                                    (if (%py-err-res? rk) rk (kloop (cdr kws))))))))
                                   (if (%py-err-res? r-k)
                                       r-k
                                       (let ((cls-scope (make-py-scope enclosing 'py-class name)))
                                         (%py-collect-stmt-list! cls-scope body)))))))))))))
          ((eq? tag 'py-type-alias)
           ;; PEP 695: type Alias[T] = expr
           (let* ((alias-name-node (list-ref stmt 2))
                  (type-params (list-ref stmt 3))
                  (val-expr (list-ref stmt 4))
                  (aname (if (and (pair? alias-name-node) (eq? (car alias-name-node) 'py-name))
                             (list-ref alias-name-node 2)
                             #f)))
             (if aname (%py-add-local! scope aname span))
             (let ((tp-scope (if (pair? type-params)
                                 (make-py-scope scope 'py-type-params "<type-alias>")
                                 scope)))
               (let ((r-tp (if (pair? type-params)
                               (%py-collect-type-params! tp-scope type-params '())
                               #t)))
                 (if (%py-err-res? r-tp)
                     r-tp
                     (%py-collect-expr! tp-scope val-expr '()))))))
          ((eq? tag 'py-assign)
           (let ((r-val (%py-collect-expr! scope (list-ref stmt 3) '())))
             (if (%py-err-res? r-val) r-val
                 (let loop ((ts (list-ref stmt 2)))
                   (if (null? ts) #t
                       (let ((rt (%py-collect-target-expr! scope (car ts) '())))
                         (if (%py-err-res? rt) rt (loop (cdr ts)))))))))
          ((eq? tag 'py-aug-assign)
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 4) '())))
             (if (%py-err-res? r1) r1 (%py-collect-target-expr! scope (list-ref stmt 2) '()))))
          ((eq? tag 'py-ann-assign)
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 3) '())))
             (if (%py-err-res? r1) r1
                 (let ((r2 (if (list-ref stmt 4) (%py-collect-expr! scope (list-ref stmt 4) '()) #t)))
                   (if (%py-err-res? r2) r2
                       (%py-collect-target-expr! scope (list-ref stmt 2) '()))))))
          ((eq? tag 'py-return)
           (if (list-ref stmt 2) (%py-collect-expr! scope (list-ref stmt 2) '()) #t))
          ((eq? tag 'py-delete)
           (let loop ((ts (list-ref stmt 2)))
             (if (null? ts) #t
                 (let ((rt (%py-collect-target-expr! scope (car ts) '())))
                   (if (%py-err-res? rt) rt (loop (cdr ts)))))))
          ((or (eq? tag 'py-for) (eq? tag 'py-async-for))
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 3) '())))
             (if (%py-err-res? r1) r1
                 (let ((r2 (%py-collect-target-expr! scope (list-ref stmt 2) '())))
                   (if (%py-err-res? r2) r2
                       (let ((r3 (%py-collect-stmt-list! scope (list-ref stmt 4))))
                         (if (%py-err-res? r3) r3
                             (%py-collect-stmt-list! scope (list-ref stmt 5)))))))))
          ((or (eq? tag 'py-while) (eq? tag 'py-if))
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 2) '())))
             (if (%py-err-res? r1) r1
                 (let ((r2 (%py-collect-stmt-list! scope (list-ref stmt 3))))
                   (if (%py-err-res? r2) r2
                       (%py-collect-stmt-list! scope (list-ref stmt 4)))))))
          ((or (eq? tag 'py-with) (eq? tag 'py-async-with))
           (let iloop ((items (list-ref stmt 2)))
             (if (null? items)
                 (%py-collect-stmt-list! scope (list-ref stmt 3))
                 (let* ((it (car items))
                        (r1 (%py-collect-expr! scope (list-ref it 1) '())))
                   (if (%py-err-res? r1) r1
                       (let ((r2 (if (list-ref it 2)
                                     (%py-collect-target-expr! scope (list-ref it 2) '())
                                     #t)))
                         (if (%py-err-res? r2) r2 (iloop (cdr items)))))))))
          ((eq? tag 'py-match)
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 2) '())))
             (if (%py-err-res? r1) r1
                 (let cloop ((cases (list-ref stmt 3)))
                   (if (null? cases) #t
                       (let* ((mc (car cases))
                              (pat (list-ref mc 2))
                              (grd (list-ref mc 3))
                              (bd (list-ref mc 4)))
                         (%py-collect-pattern! scope pat)
                         (let ((rg (if grd (%py-collect-expr! scope grd '()) #t)))
                           (if (%py-err-res? rg) rg
                               (let ((rb (%py-collect-stmt-list! scope bd)))
                                 (if (%py-err-res? rb) rb (cloop (cdr cases))))))))))))
          ((or (eq? tag 'py-try) (eq? tag 'py-try-star))
           (let ((r1 (%py-collect-stmt-list! scope (list-ref stmt 2))))
             (if (%py-err-res? r1) r1
                 (let hloop ((hs (list-ref stmt 3)))
                   (if (null? hs)
                       (let ((r3 (%py-collect-stmt-list! scope (list-ref stmt 4))))
                         (if (%py-err-res? r3) r3 (%py-collect-stmt-list! scope (list-ref stmt 5))))
                       (let* ((h (car hs))
                              (rt (if (list-ref h 2) (%py-collect-expr! scope (list-ref h 2) '()) #t)))
                         (if (%py-err-res? rt) rt
                             (begin
                               (if (list-ref h 3) (%py-add-local! scope (list-ref h 3) (cadr h)))
                               (let ((rb (%py-collect-stmt-list! scope (list-ref h 4))))
                                 (if (%py-err-res? rb) rb (hloop (cdr hs))))))))))))
          ((eq? tag 'py-raise)
           (let ((r1 (if (list-ref stmt 2) (%py-collect-expr! scope (list-ref stmt 2) '()) #t)))
             (if (%py-err-res? r1) r1
                 (if (list-ref stmt 3) (%py-collect-expr! scope (list-ref stmt 3) '()) #t))))
          ((eq? tag 'py-assert)
           (let ((r1 (%py-collect-expr! scope (list-ref stmt 2) '())))
             (if (%py-err-res? r1) r1
                 (if (list-ref stmt 3) (%py-collect-expr! scope (list-ref stmt 3) '()) #t))))
          ((eq? tag 'py-import)
           (let loop ((ns (list-ref stmt 2)))
             (if (pair? ns)
                 (begin (%py-add-import-alias-local! scope (car ns) span) (loop (cdr ns)))))
           #t)
          ((eq? tag 'py-import-from)
           (let loop ((ns (list-ref stmt 3)))
             (if (pair? ns)
                 (begin (%py-add-import-alias-local! scope (car ns) span) (loop (cdr ns)))))
           #t)
          ((eq? tag 'py-global)
           (let loop ((ns (list-ref stmt 2)))
             (if (pair? ns)
                 (begin (%py-add-global! scope (car ns) span) (loop (cdr ns)))))
           #t)
          ((eq? tag 'py-nonlocal)
           (let loop ((ns (list-ref stmt 2)))
             (if (pair? ns)
                 (begin (%py-add-nonlocal! scope (car ns) span) (loop (cdr ns)))))
           #t)
          ((eq? tag 'py-expr-stmt)
           (%py-collect-expr! scope (list-ref stmt 2) '()))
          (else #t)))))

;;; -----------------------------------------------------------------------
;;; 4. Pass 2: LEGB Resolution, Cell/Free Promotion & Fail-Closed Validation
;;; -----------------------------------------------------------------------

(define (%py-defines-locally? scope sym)
  (and (not (eq? (py-scope-kind scope) 'py-class))
       (not (eq? (py-scope-kind scope) 'py-module))
       (not (memq sym (py-scope-globals scope)))
       (not (memq sym (py-scope-nonlocals scope)))
       (or (memq sym (py-scope-params scope))
           (memq sym (py-scope-locals scope))
           (memq sym (py-scope-type-params scope)))))

(define (%py-find-enclosing-definer scope sym)
  ;; Skips py-class scopes per Python LEGB scoping rules
  (let loop ((cur (py-scope-parent scope)) (inter '()))
    (cond
      ((not cur) #f)
      ((eq? (py-scope-kind cur) 'py-module) #f)
      ((eq? (py-scope-kind cur) 'py-class)
       (loop (py-scope-parent cur) inter))
      ((%py-defines-locally? cur sym)
       (cons cur inter))
      (else
       (loop (py-scope-parent cur) (cons cur inter))))))

(define (%py-mark-captured! definer inter-scopes sym span)
  ;; Upgrade defining scope binding to 'cell; mark intermediate scopes as 'free pass-through
  (%py-set-binding! definer sym 'cell (%py-lookup-span definer sym))
  (let loop ((xs inter-scopes))
    (if (pair? xs)
        (begin
          (if (not (py-scope-lookup-kind (car xs) sym))
              (%py-set-binding! (car xs) sym 'free span))
          (loop (cdr xs))))))

(define (%py-resolve-scope! scope)
  (let ((kind (py-scope-kind scope))
        (globals (py-scope-globals scope))
        (nonlocals (py-scope-nonlocals scope))
        (params (py-scope-params scope))
        (locals (py-scope-locals scope))
        (tparams (py-scope-type-params scope))
        (reads (py-scope-reads scope)))
    ;; Validate illegal declarations first (Fail-Closed)
    (if (and (eq? kind 'py-module) (pair? nonlocals))
        (%py-scope-err "nonlocal declaration not allowed at module level"
                       (%py-lookup-span scope (car nonlocals)))
        (let check-nl ((ns nonlocals))
          (if (pair? ns)
              (let ((s (car ns)))
                (cond
                  ((memq s globals)
                   (%py-scope-err "name is nonlocal and global" (%py-lookup-span scope s)))
                  ((memq s params)
                   (%py-scope-err "name is parameter and nonlocal" (%py-lookup-span scope s)))
                  ((not (%py-find-enclosing-definer scope s))
                   (%py-scope-err "no binding for nonlocal found" (%py-lookup-span scope s)))
                  (else (check-nl (cdr ns)))))
              (let check-gl ((gs globals))
                (if (pair? gs)
                    (let ((s (car gs)))
                      (if (memq s params)
                          (%py-scope-err "name is parameter and global" (%py-lookup-span scope s))
                          (check-gl (cdr gs))))
                    (begin
                      ;; Bind explicit declarations & own definitions
                      (let loop ((xs globals))
                        (if (pair? xs)
                            (begin (%py-set-binding! scope (car xs) 'global-explicit (%py-lookup-span scope (car xs)))
                                   (loop (cdr xs)))))
                      (let loop ((xs tparams))
                        (if (pair? xs)
                            (begin (%py-set-binding! scope (car xs) 'type-param (%py-lookup-span scope (car xs)))
                                   (loop (cdr xs)))))
                      (let loop ((xs params))
                        (if (pair? xs)
                            (begin (if (not (py-scope-lookup-kind scope (car xs)))
                                       (%py-set-binding! scope (car xs) 'param (%py-lookup-span scope (car xs))))
                                   (loop (cdr xs)))))
                      (let loop ((xs locals))
                        (if (pair? xs)
                            (begin (if (not (py-scope-lookup-kind scope (car xs)))
                                       (%py-set-binding! scope (car xs)
                                                         (if (eq? kind 'py-module) 'global-explicit 'local)
                                                         (%py-lookup-span scope (car xs))))
                                   (loop (cdr xs)))))
                      ;; Bind nonlocals and promote enclosing definitions to 'cell
                      (let loop ((xs nonlocals))
                        (if (pair? xs)
                            (let* ((s (car xs))
                                   (hit (%py-find-enclosing-definer scope s))
                                   (sp (%py-lookup-span scope s)))
                              (%py-set-binding! scope s 'nonlocal sp)
                              (if hit (%py-mark-captured! (car hit) (cdr hit) s sp))
                              (loop (cdr xs)))))
                      ;; Resolve reads
                      (let loop ((xs reads))
                        (if (pair? xs)
                            (let ((s (car xs)))
                              (if (not (py-scope-lookup-kind scope s))
                                  (if (eq? kind 'py-module)
                                      (%py-set-binding! scope s 'global-implicit #f)
                                      (let ((hit (%py-find-enclosing-definer scope s)))
                                        (if hit
                                            (begin
                                              (%py-set-binding! scope s 'free #f)
                                              (%py-mark-captured! (car hit) (cdr hit) s #f))
                                            (%py-set-binding! scope s 'global-implicit #f)))))
                              (loop (cdr xs)))))
                      ;; Recurse into child scopes
                      (let cloop ((cs (py-scope-children scope)))
                        (if (null? cs)
                            #t
                            (let ((rc (%py-resolve-scope! (car cs))))
                              (if (%py-err-res? rc) rc (cloop (cdr cs))))))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Public Entry Point
;;; -----------------------------------------------------------------------

(define (py312-analyze-scopes ast)
  (py-reset-scope-counter!)
  (let ((root (make-py-scope #f 'py-module "<module>")))
    (let ((r1 (cond
                ((and (pair? ast) (or (eq? (car ast) 'py-module) (eq? (car ast) 'py-interactive)))
                 (%py-collect-stmt-list! root (list-ref ast 2)))
                ((and (pair? ast) (eq? (car ast) 'py-expression))
                 (%py-collect-expr! root (list-ref ast 2) '()))
                (else
                 (%py-scope-err "expected module/interactive/expression AST" #f)))))
      (if (%py-err-res? r1)
          r1
          (let ((r2 (%py-resolve-scope! root)))
            (if (%py-err-res? r2)
                r2
                (list 'ok root)))))))
