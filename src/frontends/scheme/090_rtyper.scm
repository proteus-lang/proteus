;;; =======================================================================
;;; Proteus Compiler Pass 090: S-RTyper Facade
;;; Decomposed into 090a_rtyper_unbox.scm & 090b_tail_unroll.scm (Issue #1297)
;;; =======================================================================

(define (rtyper-all form-or-forms)
  (reset-rtyper!)
  (cond
    ((null? form-or-forms) '())
    ((not (pair? form-or-forms)) form-or-forms)
    ((eq? (car form-or-forms) '%program)
     (let* ((defs (cadr form-or-forms))
            (main (caddr form-or-forms))
            ;; 1. Collect top-level function definitions
            (top-fn-defs
             (let loop ((ds defs) (acc '()))
               (if (null? ds) (reverse acc)
                   (let ((d (car ds)))
                     (if (and (pair? d) (eq? (car d) 'define)
                              (symbol? (cadr d))
                              (pair? (caddr d)) (eq? (car (caddr d)) 'lambda)
                              (pair? (cdr (caddr d))) (pair? (cddr (caddr d))))
                         (loop (cdr ds) (cons (list (cadr d) (cadr (caddr d)) (caddr (caddr d))) acc))
                         (loop (cdr ds) acc))))))
            ;; 2. Detect pure-int top-level functions using fixed-point pruning.
            ;; In separate/modular builds (module-mode? or allow-extern-symbols?),
            ;; top-level definitions are externally callable ABI entry points and
            ;; must retain the standard tagged ABI across translation units.
            (top-pure-int-fns
             (if (or (module-mode?) (allow-extern-symbols?))
                 '()
                 (find-pure-int-fns top-fn-defs (cons main defs) '())))
            (top-pure-flonum-fns
             (if (or (not (rtyper-unboxed-flonum-enabled?)) (module-mode?) (allow-extern-symbols?))
                 '()
                 (find-pure-flonum-fns top-fn-defs))))
       ;; 3. Register unboxed top-level functions
       (for-each record-unboxed-flonum-fn! top-pure-flonum-fns)
       (for-each (lambda (fn-name)
                   (record-unboxed-fn! fn-name)
                   (record-unboxed-ret-fn! fn-name))
                 top-pure-int-fns)
       (let* ((inner-unboxed-fns top-pure-int-fns)
              (ext-unboxed-fns (map (lambda (f) (cons '%box-ret f)) top-pure-int-fns))
              (new-defs
               (map (lambda (d)
                      (if (and (pair? d) (eq? (car d) 'define))
                          (let ((var (cadr d))
                                (val (caddr d)))
                            (if (and (symbol? var) (pair? val) (eq? (car val) 'lambda) (memq var top-pure-int-fns))
                                ;; Unboxed top-level function
                                (let* ((params (cadr val))
                                       (lbody (if (= (length top-pure-int-fns) 1)
                                                  (rtyper-maybe-unroll-pure-int-body var params (caddr val))
                                                  (rtyper-strip-safepoint-polls (caddr val))))
                                       (typed-lbody (rtyper-expr-scoped lbody params (cons '%raw-return-ctx inner-unboxed-fns)))
                                       (raw-lbody (unbox-const-exit typed-lbody)))
                                  (list 'define var (list 'lambda params raw-lbody)))
                                ;; Normal define
                                (list 'define var (rtyper-expr-scoped val '() ext-unboxed-fns))))
                          (rtyper-expr-scoped d '() ext-unboxed-fns)))
                    defs))
              (new-main (rtyper-expr-scoped main '() ext-unboxed-fns)))
         (list '%program new-defs new-main))))
    ((eq? (car form-or-forms) 'define)
     (let ((head (cadr form-or-forms))
           (body (cddr form-or-forms)))
       (cons 'define
             (cons head
                   (map (lambda (e) (rtyper-expr-scoped e '() '())) body)))))
    (else
     (rtyper-expr-scoped form-or-forms '() '()))))
