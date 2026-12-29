;;; =======================================================================
;;; Proteus Compiler Pass 048: General Cost/Use-Count Inliner & Beta-Reduction
;;; Extracted from 050_cp0.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; General Cost/Use-Count Inliner & Hygienic Beta-Reduction (Issue #971)
;;; -----------------------------------------------------------------------

(define *cp0-inline-forced-max-cost* 4)
(define *cp0-inline-max-cost* 12)
(define *cp0-inline-single-use-max-cost* 36)
(define *cp0-inline-max-total-growth* 24)
(define *cp0-inline-unroll-max-cost* 16)

(define (cp0-proper-formal-list? params)
  (and (list? params)
       (<= (length params) 8)
       (let loop ((ps params) (seen '()))
         (cond
           ((null? ps) #t)
           ((and (symbol? (car ps)) (not (memq (car ps) seen)))
            (loop (cdr ps) (cons (car ps) seen)))
           (else #f)))))

(define (cp0-has-unsafe-inline-op? expr)
  (cond
    ((symbol? expr)
     (or (eq? expr '%num-args)
         (eq? expr '%get-rsp)
         (eq? expr '%get-rbp)
         (cp0-asm-or-runtime-stub-name? expr)))
    ((not (pair? expr)) #f)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) #f)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (cp0-has-unsafe-inline-op? (cadddr expr))
         #f))
    ((memq (car expr)
           '(set! %num-args %get-rsp %get-rbp gc-collect! gc-minor-collect!
             call/cc %raw-call/cc dynamic-wind %with-handler
             with-exception-handler guard %cont-fun %cont-call
             %make-closure %make-closure-env %inline-asm %call-foreign error raise))
     #t)
    ((and (symbol? (car expr)) (cp0-asm-or-runtime-stub-name? (car expr)))
     #t)
    (else
     (or (cp0-has-unsafe-inline-op? (car expr))
         (cp0-has-unsafe-inline-op? (cdr expr))))))

(define (cp0-expr-cost-acc expr acc max-budget)
  (cond
    ((not acc) #f)
    ((> acc max-budget) #f)
    ((symbol? expr) acc)
    ((not (pair? expr)) acc)
    ((eq? (car expr) 'declare) acc)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (cp0-expr-cost-acc (cadddr expr) acc max-budget)
         acc))
    ((eq? (car expr) 'quote)
     (if (and (pair? (cdr expr))
              (or (null? (cadr expr))
                  (symbol? (cadr expr))
                  (boolean? (cadr expr))
                  (number? (cadr expr))
                  (char? (cadr expr))))
         acc
         (let ((na (+ acc 1)))
           (if (> na max-budget) #f na))))
    ((eq? (car expr) 'if)
     (let ((c1 (cp0-expr-cost-acc (cadr expr) (+ acc 1) max-budget)))
       (if (not c1)
           #f
           (let ((c2 (cp0-expr-cost-acc (caddr expr) c1 max-budget)))
             (if (not c2)
                 #f
                 (if (null? (cdddr expr))
                     c2
                     (cp0-expr-cost-acc (cadddr expr) c2 max-budget)))))))
    ((eq? (car expr) 'begin)
     (let loop ((es (cdr expr)) (cur acc))
       (cond
         ((not cur) #f)
         ((null? es) cur)
         (else (loop (cdr es) (cp0-expr-cost-acc (car es) cur max-budget))))))
    ((memq (car expr) '(let letrec))
     (if (and (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
         (let* ((bs (cadr expr))
                (base (+ acc (length bs))))
           (if (> base max-budget)
               #f
               (let loop ((rem bs) (cur base))
                 (cond
                   ((not cur) #f)
                   ((null? rem)
                    (cp0-expr-cost-acc (caddr expr) cur max-budget))
                   (else
                    (loop (cdr rem)
                          (cp0-expr-cost-acc (cadar rem) cur max-budget)))))))
         #f))
    ((eq? (car expr) 'lambda)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)))
         (let ((base (+ acc 4)))
           (if (> base max-budget)
               #f
               (cp0-expr-cost-acc (caddr expr) base max-budget)))
         #f))
    (else
     (let loop ((xs expr) (cur (+ acc 1)))
       (cond
         ((not cur) #f)
         ((> cur max-budget) #f)
         ((null? xs) cur)
         ((pair? xs)
          (loop (cdr xs) (cp0-expr-cost-acc (car xs) cur max-budget)))
         (else cur))))))

(define (cp0-expr-cost expr max-budget)
  (cp0-expr-cost-acc expr 0 max-budget))

(define (cp0-make-hash-table)
  (make-vector 512 '()))

(define (cp0-ht-idx sym)
  (modulo (symbol->hash-idx sym) 512))

(define (cp0-ht-ref ht sym)
  (let ((entry (assq sym (vector-ref ht (cp0-ht-idx sym)))))
    (if entry (cdr entry) #f)))

(define (cp0-ht-set! ht sym val)
  (let* ((idx (cp0-ht-idx sym))
         (bucket (vector-ref ht idx))
         (entry (assq sym bucket)))
    (if entry
        (set-cdr! entry val)
        (vector-set! ht idx (cons (cons sym val) bucket)))))

(define (cp0-ht-inc-stat! ht sym call-pos?)
  (let* ((idx (cp0-ht-idx sym))
         (bucket (vector-ref ht idx))
         (entry (assq sym bucket)))
    (if entry
        (let ((pair-val (cdr entry)))
          (set-car! pair-val (+ (car pair-val) 1))
          (if call-pos?
              (set-cdr! pair-val (+ (cdr pair-val) 1))))
        (vector-set! ht idx (cons (cons sym (cons 1 (if call-pos? 1 0))) bucket)))))

(define (cp0-collect-use-stats-walk expr ht call-pos?)
  (cond
    ((symbol? expr)
     (cp0-ht-inc-stat! ht expr call-pos?))
    ((not (pair? expr)) #f)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) #f)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (cp0-collect-use-stats-walk (cadddr expr) ht call-pos?)
         #f))
    ((and (eq? (car expr) '%program) (pair? (cdr expr)) (pair? (cddr expr)))
     (for-each
       (lambda (d)
         (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)))
             (cp0-collect-use-stats-walk (caddr d) ht #f)
             (cp0-collect-use-stats-walk d ht #f)))
       (cadr expr))
     (cp0-collect-use-stats-walk (caddr expr) ht #f))
    ((and (eq? (car expr) 'lambda) (pair? (cdr expr)))
     (for-each (lambda (e) (cp0-collect-use-stats-walk e ht #f)) (cddr expr)))
    ((and (memq (car expr) '(let letrec)) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
     (for-each (lambda (b) (cp0-collect-use-stats-walk (cadr b) ht #f)) (cadr expr))
     (for-each (lambda (e) (cp0-collect-use-stats-walk e ht #f)) (cddr expr)))
    ((and (eq? (car expr) 'set!) (pair? (cdr expr)) (pair? (cddr expr)))
     (cp0-ht-inc-stat! ht (cadr expr) #f)
     (cp0-collect-use-stats-walk (caddr expr) ht #f))
    ((memq (car expr) '(if begin))
     (for-each (lambda (e) (cp0-collect-use-stats-walk e ht #f)) (cdr expr)))
    (else
     (if (symbol? (car expr))
         (cp0-ht-inc-stat! ht (car expr) #t)
         (cp0-collect-use-stats-walk (car expr) ht #f))
     (for-each (lambda (e) (cp0-collect-use-stats-walk e ht #f)) (cdr expr)))))

(define (cp0-collect-use-counts expr)
  (let ((ht (cp0-make-hash-table)))
    (cp0-collect-use-stats-walk expr ht #f)
    ht))

(define (cp0-use-stat-total ht sym)
  (let ((p (cp0-ht-ref ht sym)))
    (if p (car p) 0)))

(define (cp0-use-stat-calls ht sym)
  (let ((p (cp0-ht-ref ht sym)))
    (if p (cdr p) 0)))

(define (cp0-collect-dup-defs-ht defs)
  (let ((seen (cp0-make-hash-table)))
    (let loop ((ds defs) (dups '()))
      (if (null? ds)
          dups
          (let ((d (car ds)))
            (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (symbol? (cadr d)))
                (let ((name (cadr d)))
                  (if (cp0-ht-ref seen name)
                      (loop (cdr ds) (if (memq name dups) dups (cons name dups)))
                      (begin
                        (cp0-ht-set! seen name #t)
                        (loop (cdr ds) dups))))
                (loop (cdr ds) dups)))))))

(define (cp0-count-var-occurrences var expr)
  (cond
    ((symbol? expr) (if (eq? expr var) 1 0))
    ((not (pair? expr)) 0)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) 0)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (cp0-count-var-occurrences var (cadddr expr))
         0))
    (else
     (+ (cp0-count-var-occurrences var (car expr))
        (cp0-count-var-occurrences var (cdr expr))))))

(define (cp0-collect-free-syms expr bound acc)
  (cond
    ((symbol? expr)
     (if (or (memq expr bound) (memq expr acc))
         acc
         (cons expr acc)))
    ((not (pair? expr)) acc)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) acc)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (cp0-collect-free-syms (cadddr expr) bound acc)
         acc))
    ((and (eq? (car expr) 'lambda) (pair? (cdr expr)))
     (let ((nb (append (cp0-lambda-formal-syms (cadr expr)) bound)))
       (let loop ((es (cddr expr)) (cur acc))
         (if (null? es)
             cur
             (loop (cdr es) (cp0-collect-free-syms (car es) nb cur))))))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((bs (cadr expr))
            (cur1 (let loop ((xs bs) (cur acc))
                    (if (null? xs)
                        cur
                        (loop (cdr xs) (cp0-collect-free-syms (cadar xs) bound cur)))))
            (nb (append (map car* bs) bound)))
       (let loop ((es (cddr expr)) (cur cur1))
         (if (null? es)
             cur
             (loop (cdr es) (cp0-collect-free-syms (car es) nb cur))))))
    ((and (eq? (car expr) 'letrec) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((bs (cadr expr))
            (nb (append (map car* bs) bound))
            (cur1 (let loop ((xs bs) (cur acc))
                    (if (null? xs)
                        cur
                        (loop (cdr xs) (cp0-collect-free-syms (cadar xs) nb cur))))))
       (let loop ((es (cddr expr)) (cur cur1))
         (if (null? es)
             cur
             (loop (cdr es) (cp0-collect-free-syms (car es) nb cur))))))
    (else
     (let loop ((xs expr) (cur acc))
       (cond
         ((null? xs) cur)
         ((pair? xs)
          (loop (cdr xs) (cp0-collect-free-syms (car xs) bound cur)))
         (else
          (cp0-collect-free-syms xs bound cur)))))))

(define (cp0-fresh-inl-sym orig)
  (unique-symbol "__inl_v_"))

(define (cp0-alpha-rename-expr expr env)
  (cond
    ((symbol? expr)
     (let ((e (assq expr env)))
       (if e (cdr e) expr)))
    ((not (pair? expr)) expr)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) expr)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (list '%proof-seal (cadr expr) (caddr expr) (cp0-alpha-rename-expr (cadddr expr) env))
         expr))
    ((and (eq? (car expr) 'lambda) (pair? (cdr expr)))
     (let* ((formals (cadr expr))
            (bodies (cddr expr))
            (ext-cell (cons env '()))
            (new-formals
             (let walk-f ((f formals))
               (cond
                 ((null? f) '())
                 ((symbol? f)
                  (let ((nf (cp0-fresh-inl-sym f)))
                    (set-car! ext-cell (cons (cons f nf) (car ext-cell)))
                    nf))
                 ((pair? f)
                  (let* ((p (car f))
                         (np (if (symbol? p) (cp0-fresh-inl-sym p) p)))
                    (if (symbol? p)
                        (set-car! ext-cell (cons (cons p np) (car ext-cell))))
                    (cons np (walk-f (cdr f)))))
                 (else f))))
            (nenv (car ext-cell))
            (new-bodies (map (lambda (e) (cp0-alpha-rename-expr e nenv)) bodies)))
       (cons 'lambda (cons new-formals new-bodies))))
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((bindings (cadr expr))
            (bodies (cddr expr))
            (renamed-rhs (map (lambda (b) (cp0-alpha-rename-expr (cadr b) env)) bindings))
            (new-pairs (map (lambda (b) (cons (car b) (cp0-fresh-inl-sym (car b)))) bindings))
            (nenv (append new-pairs env))
            (new-bs (let bzip ((ps new-pairs) (rs renamed-rhs) (acc '()))
                      (if (null? ps)
                          (reverse acc)
                          (bzip (cdr ps) (cdr rs)
                                (cons (list (cdar ps) (car rs)) acc)))))
            (new-bodies (map (lambda (e) (cp0-alpha-rename-expr e nenv)) bodies)))
       (cons 'let (cons new-bs new-bodies))))
    ((and (eq? (car expr) 'letrec) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((bindings (cadr expr))
            (bodies (cddr expr))
            (new-pairs (map (lambda (b) (cons (car b) (cp0-fresh-inl-sym (car b)))) bindings))
            (nenv (append new-pairs env))
            (new-bs (let bzip ((ps new-pairs) (bs bindings) (acc '()))
                      (if (null? ps)
                          (reverse acc)
                          (bzip (cdr ps) (cdr bs)
                                (cons (list (cdar ps) (cp0-alpha-rename-expr (cadar bs) nenv)) acc)))))
            (new-bodies (map (lambda (e) (cp0-alpha-rename-expr e nenv)) bodies)))
       (cons 'letrec (cons new-bs new-bodies))))
    ((and (eq? (car expr) 'set!) (pair? (cdr expr)) (pair? (cddr expr)))
     (let* ((v (cadr expr))
            (e (assq v env))
            (nv (if e (cdr e) v)))
       (list 'set! nv (cp0-alpha-rename-expr (caddr expr) env))))
    (else
     (cons (cp0-alpha-rename-expr (car expr) env)
           (cp0-alpha-rename-expr (cdr expr) env)))))

(define (cp0-subst-expr expr subst)
  (if (null? subst)
      expr
      (cond
        ((symbol? expr)
         (let ((e (assq expr subst)))
           (if e (cdr e) expr)))
        ((not (pair? expr)) expr)
        ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) expr)
        ((eq? (car expr) '%proof-seal)
         (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
             (list '%proof-seal (cadr expr) (caddr expr) (cp0-subst-expr (cadddr expr) subst))
             expr))
        (else
         (cons (cp0-subst-expr (car expr) subst)
               (cp0-subst-expr (cdr expr) subst))))))

(define (cp0-expand-beta-call params body args)
  (if (or (not (cp0-proper-formal-list? params))
          (not (= (length params) (length args)))
          (cp0-has-unsafe-inline-op? body))
      #f
      (let* ((param-map (map (lambda (p) (cons p (cp0-fresh-inl-sym p))) params))
             (renamed-body (cp0-alpha-rename-expr body param-map))
             (atomic-all? (cp0-all-atomic-exprs? args)))
        (let loop ((pm param-map) (as args) (subst '()) (bindings '()))
          (if (null? pm)
              (let ((body-sub (cp0-subst-expr renamed-body subst)))
                (if (null? bindings)
                    body-sub
                    (list 'let (reverse bindings) body-sub)))
              (let ((fp (cdar pm))
                    (arg (car as)))
                (cond
                  ((const? arg)
                   (loop (cdr pm) (cdr as) (cons (cons fp arg) subst) bindings))
                  ((and atomic-all?
                        (symbol? arg)
                        (<= (cp0-count-var-occurrences fp renamed-body) 1))
                   (loop (cdr pm) (cdr as) (cons (cons fp arg) subst) bindings))
                  (else
                   (loop (cdr pm) (cdr as) subst (cons (list fp arg) bindings))))))))))

(define (cp0-beta-reduce-walk expr)
  (cond
    ((not (pair? expr)) expr)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) expr)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (let* ((inner (cadddr expr))
                (ninner (cp0-beta-reduce-walk inner)))
           (if (eq? ninner inner)
               expr
               (list '%proof-seal (cadr expr) (caddr expr) ninner)))
         expr))
    ((and (eq? (car expr) 'lambda) (pair? (cdr expr)))
     (let* ((formals (cadr expr))
            (bodies (cddr expr))
            (nbodies (cp0-map-preserve-eq cp0-beta-reduce-walk bodies)))
       (if (eq? nbodies bodies)
           expr
           (cons 'lambda (cons formals nbodies)))))
    ((and (memq (car expr) '(let letrec)) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((tag (car expr))
            (bs (cadr expr))
            (bodies (cddr expr))
            (nbs (cp0-map-preserve-eq
                   (lambda (b)
                     (let ((nv (cp0-beta-reduce-walk (cadr b))))
                       (if (eq? nv (cadr b)) b (list (car b) nv))))
                   bs))
            (nbodies (cp0-map-preserve-eq cp0-beta-reduce-walk bodies)))
       (if (and (eq? nbs bs) (eq? nbodies bodies))
           expr
           (cons tag (cons nbs nbodies)))))
    ((and (eq? (car expr) 'define) (pair? (cdr expr)) (pair? (cddr expr)))
     (let ((nv (cp0-beta-reduce-walk (caddr expr))))
       (if (eq? nv (caddr expr))
           expr
           (list 'define (cadr expr) nv))))
    ((and (eq? (car expr) '%program) (pair? (cdr expr)) (pair? (cddr expr)))
     (let* ((defs (cadr expr))
            (main (caddr expr))
            (ndefs (cp0-map-preserve-eq cp0-beta-reduce-walk defs))
            (nmain (cp0-beta-reduce-walk main)))
       (if (and (eq? ndefs defs) (eq? nmain main))
           expr
           (list '%program ndefs nmain))))
    (else
     (let* ((nop (cp0-beta-reduce-walk (car expr)))
            (nargs (cp0-map-preserve-eq cp0-beta-reduce-walk (cdr expr))))
       (if (and (pair? nop)
                (eq? (car nop) 'lambda)
                (pair? (cdr nop))
                (cp0-proper-formal-list? (cadr nop))
                (pair? (cddr nop))
                (null? (cdddr nop)))
           (let ((reduced (cp0-expand-beta-call (cadr nop) (caddr nop) nargs)))
             (if reduced
                 (cp0-beta-reduce-walk reduced)
                 (if (and (eq? nop (car expr)) (eq? nargs (cdr expr)))
                     expr
                     (cons nop nargs))))
           (if (and (eq? nop (car expr)) (eq? nargs (cdr expr)))
               expr
               (cons nop nargs)))))))

(define (cp0-map-preserve-eq fn lst)
  (let loop ((rem lst) (rev '()) (changed? #f))
    (if (null? rem)
        (if changed? (reverse rev) lst)
        (let* ((item (car rem))
               (nitem (fn item)))
          (loop (cdr rem) (cons nitem rev) (or changed? (not (eq? nitem item))))))))

(define (cp0-beta-reduce form)
  (cp0-beta-reduce-walk form))

(define (cp0-strip-body-declares raw-body)
  (let strip ((es raw-body))
    (if (and (pair? es) (cp0-declare-form? (car es)))
        (strip (cdr es))
        es)))

(define (cp0-self-tail-only-loop? fn-name params expr)
  (let ((body-expr (if (and (pair? expr) (null? (cdr expr))) (car expr) expr)))
    (and (occurs-in? fn-name expr)
         (let loop-check ((e expr) (tail? #t))
           (cond
             ((symbol? e) (not (eq? e fn-name)))
             ((not (pair? e)) #t)
             ((or (eq? (car e) 'quote) (eq? (car e) 'declare)) #t)
             ((eq? (car e) 'if)
              (and (loop-check (cadr e) #f)
                   (loop-check (caddr e) tail?)
                   (if (null? (cdddr e)) #t (loop-check (cadddr e) tail?))))
             ((eq? (car e) 'begin)
              (let bl ((es (cdr e)))
                (cond
                  ((null? es) #t)
                  ((null? (cdr es)) (loop-check (car es) tail?))
                  (else (and (loop-check (car es) #f) (bl (cdr es)))))))
             ((eq? (car e) 'let)
              (and (let bl ((bs (cadr e)))
                     (or (null? bs)
                         (and (loop-check (cadar bs) #f) (bl (cdr bs)))))
                   (if (memq fn-name (map car* (cadr e)))
                       #t
                       (loop-check (caddr e) tail?))))
             ((eq? (car e) 'lambda)
              (if (memq fn-name (cp0-lambda-formal-syms (cadr e)))
                  #t
                  (not (occurs-in? fn-name (cddr e)))))
             ((eq? (car e) fn-name)
              (and tail?
                   (let al ((as (cdr e)))
                     (or (null? as)
                         (and (loop-check (car as) #f) (al (cdr as)))))))
             (else
              (and (loop-check (car e) #f)
                   (let al ((as (cdr e)))
                     (or (null? as)
                         (and (loop-check (car as) #f) (al (cdr as))))))))))))

(define (cp0-general-inline-candidate name rhs mutated-vars dup-defs use-table local-scope?)
  (and (symbol? name)
       (not (cp0-asm-or-runtime-stub-name? name))
       (not (memq name mutated-vars))
       (not (memq name dup-defs))
       (pair? rhs)
       (eq? (car rhs) 'lambda)
       (pair? (cdr rhs))
       (cp0-proper-formal-list? (cadr rhs))
       (pair? (cddr rhs))
       (let* ((params (cadr rhs))
              (clean-list (cp0-strip-body-declares (cddr rhs)))
              (single-body (if (and (pair? clean-list) (null? (cdr clean-list)))
                               (cp0-unwrap-accessor-body (car clean-list))
                               #f)))
         (and single-body
              ;; Avoid inlining bare constant/identity placeholder stubs at top-level
              (or local-scope? (pair? single-body))
              (not (cp0-has-unsafe-inline-op? single-body))
              (let ((cost (cp0-expr-cost single-body *cp0-inline-single-use-max-cost*)))
                (and cost
                     (let* ((self-rec? (occurs-in? name single-body))
                            (u-total (cp0-use-stat-total use-table name))
                            (u-calls (cp0-use-stat-calls use-table name))
                            (frees (cp0-collect-free-syms single-body
                                                         (if self-rec? (cons name params) params)
                                                         '())))
                       (cond
                         (self-rec?
                          (and (<= cost *cp0-inline-unroll-max-cost*)
                               (not (and local-scope? (cp0-self-tail-only-loop? name params single-body)))
                               (list name params single-body frees 'recursive-1step cost)))
                         ((or (<= cost *cp0-inline-forced-max-cost*)
                              (and (= u-total 1) (= u-calls 1)
                                   (<= cost *cp0-inline-single-use-max-cost*))
                              (and (= u-calls 1) (not local-scope?)
                                   (<= cost *cp0-inline-single-use-max-cost*))
                              (and (>= u-calls 1)
                                   (<= u-calls 4)
                                   (<= cost *cp0-inline-max-cost*)
                                   (<= (* (- u-calls 1) cost) *cp0-inline-max-total-growth*)))
                          (list name params single-body frees 'normal cost))
                         (else #f)))))))))

(define (cp0-harvest-general-top-env defs mutated-vars dup-defs use-table)
  (let ((ht (cp0-make-hash-table)))
    (for-each
      (lambda (d)
        (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)) (symbol? (cadr d)))
            (let ((info (cp0-general-inline-candidate (cadr d) (caddr d) mutated-vars dup-defs use-table #f)))
              (if info
                  (cp0-ht-set! ht (cadr d) info)))))
      defs)
    ht))

(define (cp0-has-any-const-arg? args)
  (let loop ((as args))
    (and (pair? as)
         (or (const? (car as))
             (loop (cdr as))))))

(define (cp0-try-expand-general-entry entry args shadowed expanding-stack)
  (let ((name (car entry))
        (params (cadr entry))
        (body (caddr entry))
        (frees (cadddr entry))
        (mode (car (cddddr entry)))
        (cost (car (cdr (cddddr entry)))))
    (cond
      ((memq name expanding-stack) #f)
      ((cp0-any-memq? frees shadowed) #f)
      ((eq? mode 'normal)
       (if (spec-budget-try-consume! cost)
           (cp0-expand-beta-call params body args)
           #f))
      ((and (eq? mode 'recursive-1step)
            (cp0-has-any-const-arg? args))
       (let ((trial (cp0-expand-beta-call params body args)))
         (if trial
             (let* ((simplified (cp0-opt trial))
                    (rec-count (cp0-count-var-occurrences name simplified)))
               (cond
                 ((= rec-count 0)
                  (if (spec-budget-try-consume! cost) simplified #f))
                 ((and (= rec-count 1) (cp0-all-const-args? args))
                  (if (spec-budget-try-consume! cost) simplified #f))
                 (else #f)))
             #f)))
      (else #f))))

(define (cp0-general-lookup name local-env prog-ht shadowed)
  (and (symbol? name)
       (or (let ((loc (assq name local-env)))
             (and loc (cdr loc)))
           (and (not (memq name shadowed))
                prog-ht
                (cp0-ht-ref prog-ht name)))))

(define (cp0-general-inline-walk-list es local-env prog-ht shadowed use-table expanding)
  (cp0-map-preserve-eq
    (lambda (e) (cp0-general-inline-walk e local-env prog-ht shadowed use-table expanding))
    es))

(define (cp0-general-inline-walk expr local-env prog-ht shadowed use-table expanding)
  (cond
    ((not (pair? expr)) expr)
    ((const? expr) expr)
    (else
     (let ((head (car expr)))
       (cond
         ((or (eq? head 'quote) (eq? head 'declare)) expr)
         ((eq? head '%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (let* ((inner (cadddr expr))
                     (ninner (cp0-general-inline-walk inner local-env prog-ht shadowed use-table expanding)))
                (if (eq? ninner inner)
                    expr
                    (list '%proof-seal (cadr expr) (caddr expr) ninner)))
              expr))
         ((and (eq? head '%program) (pair? (cdr expr)) (pair? (cddr expr)))
          (let* ((defs (cadr expr))
                 (main-body (caddr expr))
                 (mutated (cp0-collect-set!-vars main-body (cp0-collect-set!-vars defs '())))
                 (dups (cp0-collect-dup-defs-ht defs))
                 (cur-use-table (cp0-collect-use-counts expr))
                 (cur-prog-ht (cp0-harvest-general-top-env defs mutated dups cur-use-table))
                 (new-defs
                  (cp0-map-preserve-eq
                    (lambda (d)
                      (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)))
                          (let* ((name (cadr d))
                                 (rhs (caddr d))
                                 ;; Conservative stack-root GC boundaries (%get-rsp) rely on callee stack frame deallocation
                                 (rhs-prog-ht (if (occurs-in? '%get-rsp rhs) #f cur-prog-ht))
                                 (rhs-loc-env (if (occurs-in? '%get-rsp rhs) '() local-env))
                                 (nrhs (cp0-general-inline-walk rhs rhs-loc-env rhs-prog-ht shadowed cur-use-table (list name))))
                            (if (eq? nrhs rhs) d (list 'define name nrhs)))
                          (cp0-general-inline-walk d local-env cur-prog-ht shadowed cur-use-table expanding)))
                    defs))
                 (new-main (cp0-general-inline-walk main-body local-env cur-prog-ht shadowed cur-use-table expanding)))
            (if (and (eq? new-defs defs) (eq? new-main main-body))
                expr
                (list '%program new-defs new-main))))
         ((and (eq? head 'lambda) (pair? (cdr expr)))
          (let* ((formals (cadr expr))
                 (bodies (cddr expr))
                 (f-syms (cp0-lambda-formal-syms formals))
                 (inner-loc-env (cp0-filter-shadowed-env local-env f-syms))
                 (inner-shadow (append f-syms shadowed))
                 (new-bodies (cp0-general-inline-walk-list bodies inner-loc-env prog-ht inner-shadow use-table expanding)))
            (if (eq? new-bodies bodies)
                expr
                (cons 'lambda (cons formals new-bodies)))))
         ((and (eq? head 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
          (let* ((bindings (cadr expr))
                 (bodies (cddr expr))
                 (new-bindings
                  (cp0-map-preserve-eq
                    (lambda (b)
                      (let ((nrhs (cp0-general-inline-walk (cadr b) local-env prog-ht shadowed use-table expanding)))
                        (if (eq? nrhs (cadr b)) b (list (car b) nrhs))))
                    bindings))
                 (bound-vars (map car* bindings))
                 (inner-shadow (append bound-vars shadowed))
                 (mutated (cp0-collect-set!-vars bodies '()))
                 (loc-use-table (if use-table use-table (cp0-collect-use-counts expr)))
                 (new-loc-entries
                  (let loop ((bs new-bindings) (acc '()))
                    (if (null? bs)
                        acc
                        (let* ((b (car bs))
                               (info (cp0-general-inline-candidate (car b) (cadr b) mutated '() loc-use-table #t)))
                          (if info
                              (loop (cdr bs) (cons (cons (car b) info) acc))
                              (loop (cdr bs) acc))))))
                 (inner-loc-env (append new-loc-entries (cp0-filter-shadowed-env local-env bound-vars)))
                 (new-bodies (cp0-general-inline-walk-list bodies inner-loc-env prog-ht inner-shadow loc-use-table expanding)))
            (if (and (eq? new-bindings bindings) (eq? new-bodies bodies))
                expr
                (cons 'let (cons new-bindings new-bodies)))))
         ((and (eq? head 'letrec) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
          (let* ((bindings (cadr expr))
                 (bodies (cddr expr))
                 (bound-vars (map car* bindings))
                 (inner-shadow (append bound-vars shadowed))
                 (mutated (cp0-collect-set!-vars bodies (cp0-collect-set!-vars bindings '())))
                 (loc-use-table (if use-table use-table (cp0-collect-use-counts expr)))
                 (new-loc-entries
                  (let loop ((bs bindings) (acc '()))
                    (if (null? bs)
                        acc
                        (let* ((b (car bs))
                               (info (cp0-general-inline-candidate (car b) (cadr b) mutated '() loc-use-table #t)))
                          (if info
                              (loop (cdr bs) (cons (cons (car b) info) acc))
                              (loop (cdr bs) acc))))))
                 (inner-loc-env (append new-loc-entries (cp0-filter-shadowed-env local-env bound-vars)))
                 (new-bindings
                  (cp0-map-preserve-eq
                    (lambda (b)
                      (let* ((bname (car b))
                             (nrhs (cp0-general-inline-walk (cadr b) inner-loc-env prog-ht inner-shadow loc-use-table (cons bname expanding))))
                        (if (eq? nrhs (cadr b)) b (list bname nrhs))))
                    bindings))
                 (new-bodies (cp0-general-inline-walk-list bodies inner-loc-env prog-ht inner-shadow loc-use-table expanding)))
            (if (and (eq? new-bindings bindings) (eq? new-bodies bodies))
                expr
                (cons 'letrec (cons new-bindings new-bodies)))))
         ((and (eq? head 'set!) (pair? (cdr expr)) (pair? (cddr expr)))
          (let ((nval (cp0-general-inline-walk (caddr expr) local-env prog-ht shadowed use-table expanding)))
            (if (eq? nval (caddr expr))
                expr
                (list 'set! (cadr expr) nval))))
         ((memq head '(if begin))
          (let ((new-rest (cp0-general-inline-walk-list (cdr expr) local-env prog-ht shadowed use-table expanding)))
            (if (eq? new-rest (cdr expr))
                expr
                (cons head new-rest))))
         (else
          (let* ((new-op (if (symbol? head) head (cp0-general-inline-walk head local-env prog-ht shadowed use-table expanding)))
                 (new-args (cp0-general-inline-walk-list (cdr expr) local-env prog-ht shadowed use-table expanding)))
            (cond
              ;; Direct lambda beta-reduction: ((lambda (p ...) body) arg ...)
              ((and (pair? new-op)
                    (eq? (car new-op) 'lambda)
                    (pair? (cdr new-op))
                    (cp0-proper-formal-list? (cadr new-op))
                    (pair? (cddr new-op))
                    (null? (cdddr new-op)))
               (let ((reduced (cp0-expand-beta-call (cadr new-op) (caddr new-op) new-args)))
                 (if reduced
                     (cp0-general-inline-walk reduced local-env prog-ht shadowed use-table expanding)
                     (if (and (eq? new-op head) (eq? new-args (cdr expr)))
                         expr
                         (cons new-op new-args)))))
              ;; Named procedure inlining / 1-step constant recursion unroll
              ((symbol? head)
               (let* ((entry (cp0-general-lookup head local-env prog-ht shadowed))
                      (expanded (and entry (cp0-try-expand-general-entry entry new-args shadowed expanding))))
                 (cond
                   (expanded
                    (cp0-general-inline-walk expanded local-env prog-ht shadowed use-table (cons head expanding)))
                   ((and (eq? new-op head) (eq? new-args (cdr expr))) expr)
                   (else (cons new-op new-args)))))
              ((and (eq? new-op head) (eq? new-args (cdr expr))) expr)
              (else (cons new-op new-args))))))))))

(define (frontend-inline-pass form)
  (if (or (not (pair? form)) (const? form))
      form
      (let ((use-table (if (eq? (car form) '%program) #f (cp0-collect-use-counts form))))
        (cp0-general-inline-walk form '() #f '() use-table '()))))

