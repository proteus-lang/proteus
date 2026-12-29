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
          (let* ((test (alias-escape-transform-expr-in (cadr expr) escaped-set avail-loads tco-context?))
                 (then (alias-escape-transform-expr-in (caddr expr) escaped-set avail-loads tco-context?))
                 (else-part (if (null? (cdddr expr))
                                #f
                                (alias-escape-transform-expr-in (cadddr expr) escaped-set avail-loads tco-context?))))
            (list 'if test then else-part)))

         ((begin)
          (let loop ((es (cdr expr)) (cur-loads avail-loads) (acc '()))
            (if (null? es)
                (cons 'begin (reverse acc))
                (let* ((e (car es))
                       (transformed (alias-escape-transform-expr-in e escaped-set cur-loads tco-context?))
                       (next-loads
                        (if (and (pair? e) (memq (car e) '(set-car! set-cdr! %closure-set! vector-set! bytevector-u8-set! %raw-store! %atomic-cas! %memory-fence)))
                            (tbaa-invalidate-loads e cur-loads)
                            cur-loads)))
                  (loop (cdr es) next-loads (cons transformed acc))))))

         ((let)
          (let* ((bindings (cadr expr))
                 (body (caddr expr))
                 ;; Process bindings and detect Stack Allocations
                 (trans-bindings
                  (map
                   (lambda (b)
                     (let* ((var (car b))
                            (val (cadr b))
                            (escapes? (memq var escaped-set)))
                       (cond
                         ;; Non-escaping pair: promote to %stack-cons
                         ((and (not escapes?) (pair? val) (eq? (car val) 'cons))
                          (list var (cons '%stack-cons
                                          (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                                               (cdr val)))))
                         ;; Non-escaping %make-closure-env: promote to (annotate #:stack-alloc (%make-closure-env ...))
                         ((and (not escapes?) (pair? val) (eq? (car val) '%make-closure-env))
                          (list var (list 'annotate *stack-alloc-attr*
                                          (cons '%make-closure-env
                                                (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                                                     (cdr val))))))
                         ;; Non-escaping closure: promote to %make-stack-closure
                         ((and (not escapes?) (pair? val) (eq? (car val) '%make-closure))
                          (list var (cons '%make-stack-closure
                                          (map (lambda (e) (alias-escape-transform-expr-in e escaped-set avail-loads tco-context?))
                                               (cdr val)))))
                         (else
                          (list var (alias-escape-transform-expr-in val escaped-set avail-loads tco-context?))))))
                   bindings))
                 ;; Record available loads from bindings (drop any cached load shadowed by v)
                 (new-avail-loads
                  (let loop ((bs trans-bindings) (cur-loads avail-loads))
                    (if (null? bs) cur-loads
                        (let* ((b (car bs))
                               (v (car b))
                               (raw-rhs (cadr b))
                               (rhs (if (and (pair? raw-rhs) (eq? (car raw-rhs) 'annotate))
                                        (caddr raw-rhs)
                                        raw-rhs))
                               (unshadowed
                                (let filt ((ls cur-loads) (acc '()))
                                  (if (null? ls)
                                      (reverse acc)
                                      (let* ((ent (car ls))
                                             (lexp (car ent))
                                             (cvar (caddr ent)))
                                        (if (or (eq? cvar v)
                                                (and (pair? lexp) (memq v (cdr lexp))))
                                            (filt (cdr ls) acc)
                                            (filt (cdr ls) (cons ent acc))))))))
                          (if (and (pair? rhs) (memq (car rhs) '(car cdr %closure-ref)))
                              (let ((tc (tbaa-type-class rhs)))
                                (loop (cdr bs) (cons (list rhs tc v) unshadowed)))
                              (loop (cdr bs) unshadowed))))))
                 (new-body (alias-escape-transform-expr-in body escaped-set new-avail-loads tco-context?)))
            (list 'let trans-bindings new-body)))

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
