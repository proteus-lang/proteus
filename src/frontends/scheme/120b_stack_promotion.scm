;;; =======================================================================
;;; Proteus Compiler Pass 120b: Stack Promotion Transformation (Pico)
;;; Extracted from 120_alias_escape.scm (Issue #1297 / Phase O1)
;;; =======================================================================

(define (alias-escape-transform-expr-in expr escaped-set avail-loads tco-context?)
  (cond
    ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (case op
         ((quote) expr)
         ((annotate)
          (list 'annotate (cadr expr)
                (alias-escape-transform-expr-in (caddr expr) escaped-set avail-loads tco-context?)))

         ;; TBAA Load: (car p), (cdr p), (%closure-ref c i)
         ((car cdr %closure-ref)
          (let ((cached-var (tbaa-find-load expr avail-loads)))
            (if cached-var
                cached-var
                (cons op (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                              (cdr expr))))))

         ;; TBAA Store: invalidates only non-disjoint types
         ((set-car! set-cdr! %closure-set! vector-set! bytevector-u8-set! %raw-store! %atomic-cas! %memory-fence)
          (cons op (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                        (cdr expr))))

         ((%direct-call)
          (cons '%direct-call
                (cons (cadr expr)
                      (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                           (cddr expr)))))

         ((%global-ref)
          expr)

         ((%global-set!)
          (list '%global-set! (cadr expr)
                (alias-escape-transform-expr-in (caddr expr) escaped-set avail-loads tco-context?)))

         ((if)
          (let* ((test-raw (cadr expr))
                 (test (alias-escape-transform-expr-in test-raw escaped-set avail-loads tco-context?))
                 (post-test-loads (tbaa-invalidate-expr-loads test-raw avail-loads))
                 (then (alias-escape-transform-expr-in (caddr expr) escaped-set post-test-loads tco-context?))
                 (else-part (if (null? (cdddr expr))
                                #f
                                (alias-escape-transform-expr-in (cadddr expr) escaped-set post-test-loads tco-context?))))
            (list 'if test then else-part)))

         ((begin)
          (let loop ((es (cdr expr)) (cur-loads avail-loads) (acc '()))
            (if (null? es)
                (cons 'begin (reverse acc))
                (let* ((e (car es))
                       (transformed (alias-escape-transform-expr-in e escaped-set cur-loads tco-context?))
                       (next-loads (tbaa-invalidate-expr-loads e cur-loads)))
                  (loop (cdr es) next-loads (cons transformed acc))))))

         ((let)
          (let* ((bindings (cadr expr))
                 (body (caddr expr))
                 (unshadow (lambda (loads v)
                             (let filt ((ls loads) (acc '()))
                               (if (null? ls)
                                   (reverse acc)
                                   (let* ((ent (car ls))
                                          (lexp (car ent))
                                          (cvar (caddr ent)))
                                     (if (or (eq? cvar v)
                                             (and (pair? lexp) (memq v (cdr lexp))))
                                         (filt (cdr ls) acc)
                                         (filt (cdr ls) (cons ent acc)))))))))
            (let loop ((bs bindings)
                       (eval-loads avail-loads)
                       (body-loads avail-loads)
                       (acc-bindings '()))
              (if (null? bs)
                  (list 'let
                        (reverse acc-bindings)
                        (alias-escape-transform-expr-in body escaped-set body-loads tco-context?))
                  (let* ((b (car bs))
                         (var (car b))
                         (val (cadr b))
                         (escapes? (memq var escaped-set))
                         (trans-val
                          (cond
                            ;; Non-escaping pair: promote to %stack-cons
                            ((and (not escapes?) (pair? val) (eq? (car val) 'cons))
                             (cons '%stack-cons
                                   (map (lambda (e) (alias-escape-transform-expr-in e escaped-set eval-loads tco-context?))
                                        (cdr val))))
                            ;; Non-escaping %make-closure-env: promote to (annotate #:stack-alloc (%make-closure-env ...))
                            ((and (not escapes?) (pair? val) (eq? (car val) '%make-closure-env))
                             (list 'annotate *stack-alloc-attr*
                                   (cons '%make-closure-env
                                         (map (lambda (e) (alias-escape-transform-expr-in e escaped-set eval-loads tco-context?))
                                              (cdr val)))))
                            ;; Non-escaping closure: promote to %make-stack-closure
                            ((and (not escapes?) (pair? val) (eq? (car val) '%make-closure))
                             (cons '%make-stack-closure
                                   (map (lambda (e) (alias-escape-transform-expr-in e escaped-set eval-loads tco-context?))
                                        (cdr val))))
                            (else
                             (alias-escape-transform-expr-in val escaped-set eval-loads tco-context?))))
                         (bare-rhs (if (and (pair? trans-val) (eq? (car trans-val) 'annotate))
                                       (caddr trans-val)
                                       trans-val))
                         (eval-loads1 (unshadow (tbaa-invalidate-expr-loads val eval-loads) var))
                         (body-loads1 (unshadow (tbaa-invalidate-expr-loads val body-loads) var))
                         (body-loads2 (if (and (pair? bare-rhs) (memq (car bare-rhs) '(car cdr %closure-ref)))
                                          (cons (list bare-rhs (tbaa-type-class bare-rhs) var) body-loads1)
                                          body-loads1)))
                    (loop (cdr bs)
                          eval-loads1
                          body-loads2
                          (cons (list var trans-val) acc-bindings)))))))

         ((%cont-fun)
          (let* ((f-name (cadr expr))
                 (params (caddr expr))
                 (f-body (cadddr expr))
                 (in-body (cadr (cdddr expr)))
                 (f-esc (collect-escaped-vars-in f-body #t tco-context?))
                 (new-f-body (alias-escape-transform-expr-in f-body f-esc avail-loads tco-context?))
                 (new-in-body (alias-escape-transform-expr-in in-body escaped-set avail-loads tco-context?)))
            (list '%cont-fun f-name params new-f-body new-in-body)))

         (else
          (cons (alias-escape-transform-expr-in op escaped-set avail-loads tco-context?)
                (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                     (cdr expr)))))))))

(define (alias-escape-transform-expr expr escaped-set avail-loads)
  (alias-escape-transform-expr-in expr escaped-set avail-loads #f))

;;; Optimize a single procedure or top-level expression
(define (alias-escape-optimize-function-with-summary fn-def summary-alist)
  (let* ((label (cadr fn-def))
         (params (caddr fn-def))
         (body (cadddr fn-def))
         (escaped-set (collect-escaped-vars-with-summary body #t #t summary-alist))
         (optimized-body (alias-escape-transform-expr-in body escaped-set '() #t)))
    (list '%function label params optimized-body)))

(define (alias-escape-optimize-function fn-def)
  (alias-escape-optimize-function-with-summary fn-def '()))

;;; -----------------------------------------------------------------------
;;; Declarative Stack Promotion Picopass (Issue #1297 / Phase O1)
;;; -----------------------------------------------------------------------

;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o1-sym-save-120b* (car *symbol-counter*))

(define-picopass rule-escape-stack-promote-cons
  :reads '(cons) :writes '(%stack-cons)
  (Expr
    ((cons ,a ,d)
     (list '%stack-cons a d))))

(set-car! *symbol-counter* *o1-sym-save-120b*)
