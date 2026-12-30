;;; =======================================================================
;;; Proteus Frontend: CP0 Declarative Picopass Rules (DSN-33-01 T5.2)
;;; Path: src/frontends/scheme/050b_cp0_picopass_rules.scm
;;; Extracted from 050_cp0.scm (Issue #1409) so slim Wasm pipelines can
;;; include pure cp0-optimize without depending on nanopass.scm macros.
;;; =======================================================================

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

