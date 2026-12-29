;;; =======================================================================
;;; Proteus Compiler: Lightweight IR Verifier & Invariant Pass Checker
;;; Conforms to DSN-33 Architecture Specification & Issue #576
;;; =======================================================================

;;; Verifier Configuration (represented as cons cells to avoid top-level set! in LIR)
;;; Levels: 0 = OFF, 1 = BOUNDARY (LIR only), 2 = STANDARD (all passes), 3 = STRICT/PARANOID
(define *verifier-level* (cons 0 '()))
(define *verifier-enabled* (cons #f '()))
(define *verifier-strict* (cons #f '()))

(define (verifier-level) (car *verifier-level*))
(define (set-verifier-level! lvl)
  (set-car! *verifier-level* lvl)
  (if (> lvl 0)
      (begin
        (set-car! *verifier-enabled* #t)
        (enable-nanopass-verifier!))
      (begin
        (set-car! *verifier-enabled* #f)
        (disable-nanopass-verifier!))))

(define (verifier-enabled?) (> (car *verifier-level*) 0))
(define (enable-verifier!)
  (set-verifier-level! 2))
(define (disable-verifier!)
  (set-verifier-level! 0))
(define (verifier-strict?) (car *verifier-strict*))
(define (set-verifier-strict! flag) (set-car! *verifier-strict* flag))

;;; Dynamic Verifier Context Tracking
(define *verifier-context-stack* (cons '() '()))

(define (current-verifier-context)
  (if (null? (car *verifier-context-stack*))
      '()
      (caar *verifier-context-stack*)))

(define (verifier-push-context! ctx)
  (set-car! *verifier-context-stack* (cons ctx (car *verifier-context-stack*))))

(define (verifier-pop-context!)
  (if (pair? (car *verifier-context-stack*))
      (set-car! *verifier-context-stack* (cdar *verifier-context-stack*))))

(define (with-verifier-context ctx thunk)
  (verifier-push-context! ctx)
  (let ((res (thunk)))
    (verifier-pop-context!)
    res))

;;; Error Reporting Procedure with Contextual Information
;;; NOTE: Fixed arity only. The self-hosted compiler (Pass 060 LVN) does not
;;; support dotted/variadic parameter lists in compiler sources.
(define (verifier-error phase message expr)
  (let* ((ctx (current-verifier-context))
         (fn-entry (and (pair? ctx) (assq 'function ctx)))
         (fn-name (and fn-entry (cdr fn-entry)))
         (blk-entry (and (pair? ctx) (assq 'block ctx)))
         (blk-name (and blk-entry (cdr blk-entry))))
    (if (not (car *compiler-suppress-diagnostics*))
        (begin
          (display "\n*** [VERIFIER ERROR] Phase: ")
          (display phase)
          (if fn-name
              (begin (display " | Function: ") (display fn-name)))
          (if blk-name
              (begin (display " | Block: ") (display blk-name)))
          (display " - ")
          (display message)
          (display "\n    Expression: ")
          (write expr)
          (newline)))
    (if (car *verifier-strict*)
        (error "IR Verifier Invariant Violation" expr)
        #f)))

;;; -----------------------------------------------------------------------
;;; Generic Attopass Invariant Walker (DSN-33-01 T4.3)
;;; -----------------------------------------------------------------------
(define (verifier-walk-attopass atto-proc ast)
  (let loop ((node ast))
    (cond
      ((not (pair? node)) #t)
      ((eq? (car node) 'quote) #t)
      ((not (atto-proc node)) #f)
      (else
       (let rec ((children (cdr node)))
         (if (null? children)
             #t
             (and (loop (car children))
                  (rec (cdr children)))))))))

;;; -----------------------------------------------------------------------
;;; 1. Pass 030 Desugar Output Verifier (define-attopass)
;;; -----------------------------------------------------------------------
;;; Invariant: No remaining macro/syntactic sugar keywords:
;;;   cond, case, and, or, let*, named-let, let-values, let*-values,
;;;   guard, parameterize, do, when, unless, define-values

(define *prohibited-desugared-keywords*
  '(cond case and or let* let-values let*-values guard parameterize do when unless define-values))

(define-attopass atto-no-desugar-sugar
  (Expr
    ((cond ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((case ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((and ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((or ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((let* ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((let-values ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((let*-values ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((guard ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((parameterize ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((do ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((when ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((unless ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((define-values ,_ ...)
     (verifier-error 'desugar "Prohibited macro/sugar keyword remaining after desugaring" ir))
    ((let ,name ,_ ...)
     (guard (symbol? name))
     (verifier-error 'desugar "Named-let remaining after desugaring" ir))))

(define (verify-desugared-ast ast)
  (verifier-walk-attopass atto-no-desugar-sugar ast))

;;; -----------------------------------------------------------------------
;;; 2. Pass 070 ANF Output Verifier (define-attopass)
;;; -----------------------------------------------------------------------
;;; Invariant: In all applications, call arguments and primitive operands
;;; must be atomic (symbols or constants), no nested compound expressions.

(define *anf-special-forms*
  '(quote if begin let letrec lambda set! define %program %values %call-with-values %raw-call/cc))

(define-attopass atto-anf-invariants
  (Expr
    ((if ,test ,then ,else-e)
     (guard (not (atomic-expr? test)))
     (verifier-error 'anf "If-condition is not atomic in ANF" ir))
    ((if ,test ,then)
     (guard (not (atomic-expr? test)))
     (verifier-error 'anf "If-condition is not atomic in ANF" ir))
    ((%values ,args ...)
     (let a-loop ((as args))
       (if (null? as)
           #t
           (if (not (atomic-expr? (car as)))
               (verifier-error 'anf "%values operand is not atomic in ANF" (car as))
               (a-loop (cdr as))))))
    ((,op ,args ...)
     (guard (and (pair? ir) (not (memq op *anf-special-forms*))))
     (if (and (not (symbol? op)) (not (atomic-expr? op)))
         (verifier-error 'anf "Application operator is not atomic in ANF" ir)
         (let a-loop ((as args))
           (if (null? as)
               #t
               (if (not (atomic-expr? (car as)))
                   (verifier-error 'anf "Application argument is not atomic in ANF" (car as))
                   (a-loop (cdr as)))))))))

(define (verify-anf-ast ast)
  (if (and (assq 'L_anf (nanopass-get-languages))
           (not (nanopass-ast-already-verified? 'L_anf ast))
           (not (nanopass-ast-valid? 'L_anf ast)))
      (verifier-error 'anf "AST violates L_anf schema invariants" ast)
      (let loop ((expr ast))
        (cond
          ((not (pair? expr)) #t)
          ((eq? (car expr) 'quote) #t)
          ((not (atto-anf-invariants expr)) #f)
          ((eq? (car expr) 'lambda)
           (loop (caddr expr)))
          ((memq (car expr) '(let letrec))
           (let ((bindings (cadr expr))
                 (body (caddr expr)))
             (and (let b-loop ((bs bindings))
                    (if (null? bs)
                        #t
                        (and (loop (cadar bs))
                             (b-loop (cdr bs)))))
                  (loop body))))
          ((eq? (car expr) '%program)
           (let ((defs (cadr expr))
                 (main (caddr expr)))
             (and (let d-loop ((ds defs))
                    (if (null? ds)
                        #t
                        (and (loop (car ds))
                             (d-loop (cdr ds)))))
                  (loop main))))
          (else
           (let rec ((children (cdr expr)))
             (if (null? children)
                 #t
                 (and (loop (car children))
                      (rec (cdr children))))))))))

;;; -----------------------------------------------------------------------
;;; 3. Pass 110 Closure Convert Output Verifier (define-attopass)
;;; -----------------------------------------------------------------------
;;; Invariant: Top-level program contains %program, closures are represented
;;; with %make-closure or lifted labels. No unlifted lambda abstractions.

(define-attopass atto-closure-invariants
  (Expr
    ((lambda ,_ ...)
     (verifier-error 'closure "Unlifted lambda remaining after closure conversion" ir))
    ((%make-closure ,label ,vars ...)
     (if (not (symbol? label))
         (verifier-error 'closure "%make-closure / %make-closure-env label must be a symbol" ir)
         (let v-loop ((vs vars))
           (if (null? vs)
               #t
               (if (not (atomic-expr? (car vs)))
                   (verifier-error 'closure "%make-closure / %make-closure-env environment variable must be atomic" (car vs))
                   (v-loop (cdr vs)))))))
    ((%make-closure-env ,label ,vars ...)
     (if (not (symbol? label))
         (verifier-error 'closure "%make-closure / %make-closure-env label must be a symbol" ir)
         (let v-loop ((vs vars))
           (if (null? vs)
               #t
               (if (not (atomic-expr? (car vs)))
                   (verifier-error 'closure "%make-closure / %make-closure-env environment variable must be atomic" (car vs))
                   (v-loop (cdr vs)))))))))

(define (verify-closure-ast ast)
  (if (and (assq 'L_lifted (nanopass-get-languages))
           (not (nanopass-ast-already-verified? 'L_lifted ast))
           (not (nanopass-ast-valid? 'L_lifted ast)))
      (verifier-error 'closure "AST violates L_lifted schema invariants (unlifted lambda or malformed structure)" ast)
      (verifier-walk-attopass atto-closure-invariants ast)))

;;; -----------------------------------------------------------------------
;;; 4. Pass 131 Safepoint / Stackmap Verifier (define-attopass)
;;; -----------------------------------------------------------------------
;;; Invariant: Stackmaps list exists, each entry is (label frame-size bitmap),
;;; frame-size is 8-byte aligned positive integer, bitmap is non-negative int.

(define-attopass atto-safepoint-invariants
  (InstructionList
    ((%lir-program (functions ,_ ...) (main ,_ ...) (stackmaps (,entries ...)))
     (let loop ((es entries))
       (if (null? es)
           #t
           (let ((entry (car es)))
             (cond
               ((not (and (pair? entry) (= (length entry) 3)))
                (verifier-error 'safepoint "Safepoint entry must be a 3-element tuple (label frame-size bitmap)" entry))
               ((not (or (symbol? (car entry)) (string? (car entry))))
                (verifier-error 'safepoint "Safepoint label must be symbol or string" entry))
               ((not (and (integer? (cadr entry)) (> (cadr entry) 0) (= (modulo (cadr entry) 8) 0)))
                (verifier-error 'safepoint "Safepoint frame-size must be positive 8-byte aligned integer" entry))
               ((not (and (integer? (caddr entry)) (>= (caddr entry) 0)))
                (verifier-error 'safepoint "Safepoint bitmap must be non-negative integer" entry))
               (else
                (loop (cdr es))))))))))

(define (verify-lir-safepoint lir)
  (if (not (and (pair? lir) (eq? (car lir) '%lir-program)))
      (verifier-error 'safepoint "LIR root tag must be %lir-program" lir)
      (let ((stackmaps-clause (assq 'stackmaps (cddr lir))))
        (if (not stackmaps-clause)
            (verifier-error 'safepoint "Missing stackmaps clause in %lir-program" lir)
            (let ((sms (cadr stackmaps-clause)))
              (let loop ((entries sms))
                (if (null? entries)
                    #t
                    (let ((entry (car entries)))
                      (cond
                        ((not (and (pair? entry) (= (length entry) 3)))
                         (verifier-error 'safepoint "Safepoint entry must be a 3-element tuple (label frame-size bitmap)" entry))
                        ((not (or (symbol? (car entry)) (string? (car entry))))
                         (verifier-error 'safepoint "Safepoint label must be symbol or string" entry))
                        ((not (and (integer? (cadr entry)) (> (cadr entry) 0) (= (modulo (cadr entry) 8) 0)))
                         (verifier-error 'safepoint "Safepoint frame-size must be positive 8-byte aligned integer" entry))
                        ((not (and (integer? (caddr entry)) (>= (caddr entry) 0)))
                         (verifier-error 'safepoint "Safepoint bitmap must be non-negative integer" entry))
                        (else
                         (loop (cdr entries))))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Pass 132 Braun SSA / Block Arguments Verifier (define-attopass)
;;; -----------------------------------------------------------------------
;;; Invariant: CFG blocks format (%block label (params ...) insts ...),
;;; jump and cjump instructions have consistent block arguments.

(define-attopass atto-ssa-invariants
  (InstructionList
    ((%block ,label ,params ,insts ...)
     (cond
       ((not (symbol? label))
        (verifier-error 'ssa "%block label must be a symbol" ir))
       ((not (list? params))
        (verifier-error 'ssa "%block parameters must be a list" ir))
       (else
        (let p-loop ((ps params))
          (if (null? ps)
              #t
              (if (not (symbol? (car ps)))
                  (verifier-error 'ssa "%block parameter must be a symbol" (car ps))
                  (p-loop (cdr ps))))))))
    ((%jump ,target ,args ...)
     (if (not (symbol? target))
         (verifier-error 'ssa "%jump target must be a label symbol" ir)
         (let a-loop ((as args))
           (if (null? as)
               #t
               (if (not (atomic-expr? (car as)))
                   (verifier-error 'ssa "%jump argument must be atomic" (car as))
                   (a-loop (cdr as)))))))))

(define (verify-ssa-ast lir)
  (verifier-walk-attopass atto-ssa-invariants lir))

;;; -----------------------------------------------------------------------
;;; 6. Scheme HIR Invariant Checkers (Phase V3 / Issue #1295)
;;;    O(N) checks for 050_cp0, 060_lvn, 090_rtyper, 100_contify, 120_alias_escape
;;; -----------------------------------------------------------------------

(define (%ver-has-dup-sym? syms)
  (let loop ((xs syms))
    (cond
      ((null? xs) #f)
      ((memq (car xs) (cdr xs)) #t)
      (else (loop (cdr xs))))))

(define (%ver-collect-lambda-params ps acc)
  (cond
    ((null? ps) (cons #t (reverse acc)))
    ((symbol? ps) (cons #t (reverse (cons ps acc))))
    ((pair? ps)
     (if (symbol? (car ps))
         (%ver-collect-lambda-params (cdr ps) (cons (car ps) acc))
         (cons #f '())))
    (else (cons #f '()))))

(define (%ver-check-binding-rib phase bs)
  (if (not (list? bs))
      (verifier-error phase "Binding list must be a proper list" bs)
      (let loop ((xs bs) (seen '()))
        (if (null? xs)
            #t
            (let ((b (car xs)))
              (cond
                ((not (and (list? b) (= (length b) 2) (symbol? (car b))))
                 (verifier-error phase "Malformed binding pair (expected (sym expr))" b))
                ((memq (car b) seen)
                 (verifier-error phase "Duplicate variable binding in same rib (capture risk)" (car b)))
                (else
                 (loop (cdr xs) (cons (car b) seen)))))))))

(define (%ver-check-cp0-node phase node)
  (cond
    ((not (pair? node)) #t)
    ((or (eq? (car node) 'quote) (eq? (car node) 'declare)) #t)
    ((not (atto-no-desugar-sugar node)) #f)
    (else
     (let ((op (car node)))
       (cond
         ((null? node) #t)
         ((eq? op 'if)
          (if (or (= (length node) 3) (= (length node) 4))
              (and (not (and (pair? (cadr node)) (eq? (caadr node) 'begin) (null? (cdadr node))))
                   (%ver-check-cp0-node phase (cadr node))
                   (%ver-check-cp0-node phase (caddr node))
                   (if (= (length node) 4)
                       (%ver-check-cp0-node phase (cadddr node))
                       #t))
              (verifier-error phase "Malformed if form (expected 3 or 4 elements)" node)))
         ((eq? op 'set!)
          (if (and (= (length node) 3) (symbol? (cadr node)))
              (%ver-check-cp0-node phase (caddr node))
              (verifier-error phase "Malformed set! form (expected (set! sym expr))" node)))
         ((eq? op 'lambda)
          (if (< (length node) 3)
              (verifier-error phase "Malformed lambda form (missing params or body)" node)
              (let ((pr (%ver-collect-lambda-params (cadr node) '())))
                (cond
                  ((not (car pr))
                   (verifier-error phase "Malformed lambda parameter list" (cadr node)))
                  ((%ver-has-dup-sym? (cdr pr))
                   (verifier-error phase "Duplicate parameter name in lambda" (cadr node)))
                  (else
                   (let bloop ((es (cddr node)))
                     (if (null? es)
                         #t
                         (and (%ver-check-cp0-node phase (car es))
                              (bloop (cdr es))))))))))
         ((memq op '(let letrec))
          (if (< (length node) 3)
              (verifier-error phase "Malformed let/letrec form" node)
              (and (%ver-check-binding-rib phase (cadr node))
                   (let rloop ((bs (cadr node)))
                     (if (null? bs)
                         #t
                         (and (%ver-check-cp0-node phase (cadar bs))
                              (rloop (cdr bs)))))
                   (let bloop ((es (cddr node)))
                     (if (null? es)
                         #t
                         (and (%ver-check-cp0-node phase (car es))
                              (bloop (cdr es))))))))
         ((eq? op 'begin)
          (let bloop ((es (cdr node)))
            (if (null? es)
                #t
                (and (%ver-check-cp0-node phase (car es))
                     (bloop (cdr es))))))
         (else
          (if (and (pair? op) (eq? (car op) 'begin) (null? (cdr op)))
              (verifier-error phase "Empty (begin) in operator position" node)
              (let loop ((xs node))
                (cond
                  ((null? xs) #t)
                  ((pair? xs)
                   (and (%ver-check-cp0-node phase (car xs))
                        (loop (cdr xs))))
                  (else #t))))))))))

(define (verify-cp0-ast ast)
  (%ver-check-cp0-node 'cp0 ast))

(define (%ver-lvn-temp-sym? s)
  (and (symbol? s)
       (let ((str (symbol->string s)))
         (let ((n (string-length str)))
           (or (and (>= n 4) (string=? (substring str 0 4) "%lvn"))
               (and (>= n 4) (string=? (substring str 0 4) "lvn_"))
               (and (>= n 5) (string=? (substring str 0 5) "_lvn_")))))))

(define (%ver-lvn-mutator-form? expr)
  (and (pair? expr)
       (memq (car expr)
             '(set! set-car! set-cdr! vector-set! bytevector-u8-set!
               %closure-set! %raw-store!))))

(define (verify-lvn-ast ast)
  (if (not (%ver-check-cp0-node 'lvn ast))
      #f
      (let walk ((node ast) (lvn-env '()))
        (cond
          ((symbol? node)
           (if (and (%ver-lvn-temp-sym? node) (not (memq node lvn-env)))
               (verifier-error 'lvn "LVN temporary referenced outside its defining scope" node)
               #t))
          ((not (pair? node)) #t)
          ((or (eq? (car node) 'quote) (eq? (car node) 'declare)) #t)
          ((eq? (car node) 'set!)
           (if (%ver-lvn-temp-sym? (cadr node))
               (verifier-error 'lvn "LVN temporary must not be mutated by set!" node)
               (walk (caddr node) lvn-env)))
          ((eq? (car node) 'lambda)
           (let ((pr (%ver-collect-lambda-params (cadr node) '())))
             (let ((new-env (append (if (car pr) (cdr pr) '()) lvn-env)))
               (let bloop ((es (cddr node)))
                 (if (null? es)
                     #t
                     (and (walk (car es) new-env) (bloop (cdr es))))))))
          ((memq (car node) '(let letrec))
           (let* ((bs (cadr node))
                  (rhs-env (if (eq? (car node) 'letrec)
                               (append (map (lambda (b) (car b)) bs) lvn-env)
                               lvn-env)))
             (and (let rloop ((rs bs))
                    (if (null? rs)
                        #t
                        (let ((bvar (caar rs))
                              (brhs (cadar rs)))
                          (if (and (%ver-lvn-temp-sym? bvar)
                                   (%ver-lvn-mutator-form? brhs))
                              (verifier-error 'lvn "Impure mutator bound to LVN temporary (barrier violation)" (car rs))
                              (and (walk brhs rhs-env)
                                   (rloop (cdr rs)))))))
                  (let ((body-env (append (map (lambda (b) (car b)) bs) lvn-env)))
                    (let bloop ((es (cddr node)))
                      (if (null? es)
                          #t
                          (and (walk (car es) body-env)
                               (bloop (cdr es)))))))))
          (else
           (let loop ((xs node))
             (cond
               ((null? xs) #t)
               ((pair? xs) (and (walk (car xs) lvn-env) (loop (cdr xs))))
               (else #t))))))))

(define *ver-rtyper-raw-fix-ops*
  '(%raw-add %raw-sub %raw-mul %raw-div %raw-mod
    %raw-lt %raw-le %raw-gt %raw-ge %raw-eq))

(define *ver-rtyper-raw-flo-ops*
  '(%fadd %fsub %fmul %fdiv))

(define (%ver-rtyper-fix-expr? e)
  (and (pair? e)
       (or (eq? (car e) '%unbox-fixnum)
           (eq? (car e) '%box-fixnum)
           (memq (car e) *ver-rtyper-raw-fix-ops*))))

(define (%ver-rtyper-flo-expr? e)
  (and (pair? e)
       (or (eq? (car e) '%unbox-flonum)
           (eq? (car e) '%box-flonum)
           (memq (car e) *ver-rtyper-raw-flo-ops*))))

(define (verify-rtyper-ast ast)
  (let walk ((node ast))
    (cond
      ((not (pair? node)) #t)
      ((or (eq? (car node) 'quote) (eq? (car node) 'declare)) #t)
      ((eq? (car node) '%box-fixnum)
       (if (not (= (length node) 2))
           (verifier-error 'rtyper "%box-fixnum expects exact arity 1" node)
           (let ((inner (cadr node)))
             (cond
               ((and (pair? inner) (eq? (car inner) '%box-fixnum))
                (verifier-error 'rtyper "Double %box-fixnum detected" node))
               ((%ver-rtyper-flo-expr? inner)
                (verifier-error 'rtyper "Representation mismatch: flonum inside %box-fixnum" node))
               (else (walk inner))))))
      ((eq? (car node) '%unbox-fixnum)
       (if (not (= (length node) 2))
           (verifier-error 'rtyper "%unbox-fixnum expects exact arity 1" node)
           (let ((inner (cadr node)))
             (cond
               ((and (pair? inner) (eq? (car inner) '%unbox-fixnum))
                (verifier-error 'rtyper "Double %unbox-fixnum detected" node))
               ((%ver-rtyper-flo-expr? inner)
                (verifier-error 'rtyper "Representation mismatch: flonum inside %unbox-fixnum" node))
               (else (walk inner))))))
      ((eq? (car node) '%box-flonum)
       (if (not (= (length node) 2))
           (verifier-error 'rtyper "%box-flonum expects exact arity 1" node)
           (let ((inner (cadr node)))
             (cond
               ((and (pair? inner) (eq? (car inner) '%box-flonum))
                (verifier-error 'rtyper "Double %box-flonum detected" node))
               ((%ver-rtyper-fix-expr? inner)
                (verifier-error 'rtyper "Representation mismatch: fixnum inside %box-flonum" node))
               (else (walk inner))))))
      ((eq? (car node) '%unbox-flonum)
       (if (not (= (length node) 2))
           (verifier-error 'rtyper "%unbox-flonum expects exact arity 1" node)
           (let ((inner (cadr node)))
             (cond
               ((and (pair? inner) (eq? (car inner) '%unbox-flonum))
                (verifier-error 'rtyper "Double %unbox-flonum detected" node))
               ((%ver-rtyper-fix-expr? inner)
                (verifier-error 'rtyper "Representation mismatch: fixnum inside %unbox-flonum" node))
               (else (walk inner))))))
      ((memq (car node) *ver-rtyper-raw-fix-ops*)
       (if (not (= (length node) 3))
           (verifier-error 'rtyper "Raw fixnum op expects exact arity 2" node)
           (let ((a (cadr node)) (b (caddr node)))
             (if (or (%ver-rtyper-flo-expr? a) (%ver-rtyper-flo-expr? b))
                 (verifier-error 'rtyper "Representation mismatch: flonum operand in raw fixnum op" node)
                 (and (walk a) (walk b))))))
      ((memq (car node) *ver-rtyper-raw-flo-ops*)
       (if (not (= (length node) 3))
           (verifier-error 'rtyper "Raw flonum op expects exact arity 2" node)
           (let ((a (cadr node)) (b (caddr node)))
             (if (or (%ver-rtyper-fix-expr? a) (%ver-rtyper-fix-expr? b))
                 (verifier-error 'rtyper "Representation mismatch: fixnum operand in raw flonum op" node)
                 (and (walk a) (walk b))))))
      ((eq? (car node) 'annotate)
       (if (and (= (length node) 3) (or (symbol? (cadr node)) (pair? (cadr node))))
           (walk (caddr node))
           (verifier-error 'rtyper "Malformed annotate form" node)))
      (else
       (let loop ((xs node))
         (cond
           ((null? xs) #t)
           ((pair? xs) (and (walk (car xs)) (loop (cdr xs))))
           (else #t)))))))

(define (%ver-conts-mark-nontail conts)
  (map (lambda (c) (list (car c) (cadr c) #f)) conts))

(define (verify-contify-ast ast)
  (let walk ((node ast) (conts '()) (tail? #t))
    (cond
      ((not (pair? node)) #t)
      ((or (eq? (car node) 'quote) (eq? (car node) 'declare)) #t)
      ((not (symbol? (car node)))
       ;; Top-level list of forms
       (let floop ((fs node))
         (if (null? fs)
             #t
             (and (walk (car fs) conts #t)
                  (if (pair? (cdr fs)) (floop (cdr fs)) #t)))))
      ((eq? (car node) '%cont-fun)
       (if (not (= (length node) 5))
           (verifier-error 'contify "Malformed %cont-fun (expected 5 elements)" node)
           (let* ((fname (cadr node))
                  (params (caddr node))
                  (fbody (cadddr node))
                  (inbody (list-ref node 4)))
             (cond
               ((not (symbol? fname))
                (verifier-error 'contify "%cont-fun name must be a symbol" node))
               ((not (and (list? params)
                          (let pl ((ps params))
                            (or (null? ps) (and (symbol? (car ps)) (pl (cdr ps)))))
                          (not (%ver-has-dup-sym? params))))
                (verifier-error 'contify "%cont-fun params must be unique symbols" node))
               ((or (residual-fn-escapes? fname fbody)
                    (residual-fn-escapes? fname inbody))
                (verifier-error 'contify "Contified function escapes its local scope" fname))
               (else
                (let* ((outer-conts (if tail? conts (%ver-conts-mark-nontail conts)))
                       (nconts (cons (list fname (length params) #t) outer-conts)))
                  (and (walk fbody nconts #t)
                       (walk inbody nconts #t))))))))
      ((eq? (car node) '%cont-call)
       (if (< (length node) 2)
           (verifier-error 'contify "Malformed %cont-call (missing target)" node)
           (let* ((tgt (cadr node))
                  (args (cddr node))
                  (entry (and (symbol? tgt) (assq tgt conts))))
             (cond
               ((not entry)
                (verifier-error 'contify "Dangling or out-of-scope %cont-call target" node))
               ((not (= (length args) (cadr entry)))
                (verifier-error 'contify "Arity mismatch in %cont-call" node))
               ((not (and tail? (caddr entry)))
                (verifier-error 'contify "%cont-call must appear in tail position" node))
               (else
                (let ((nt-conts (%ver-conts-mark-nontail conts)))
                  (let aloop ((as args))
                    (if (null? as) #t (and (walk (car as) nt-conts #f) (aloop (cdr as)))))))))))
      ((eq? (car node) 'if)
       (if (< (length node) 3)
           #t
           (let ((nt-conts (%ver-conts-mark-nontail conts)))
             (and (walk (cadr node) nt-conts #f)
                  (walk (caddr node) conts tail?)
                  (if (>= (length node) 4)
                      (walk (cadddr node) conts tail?)
                      #t)))))
      ((eq? (car node) 'begin)
       (let ((nt-conts (%ver-conts-mark-nontail conts)))
         (let bloop ((es (cdr node)))
           (cond
             ((null? es) #t)
             ((null? (cdr es)) (walk (car es) conts tail?))
             (else (and (walk (car es) nt-conts #f) (bloop (cdr es))))))))
      ((memq (car node) '(let letrec))
       (if (< (length node) 3)
           #t
           (let ((nt-conts (%ver-conts-mark-nontail conts)))
             (and (let rloop ((rs (cadr node)))
                    (if (null? rs) #t
                        (and (walk (cadar rs) nt-conts #f) (rloop (cdr rs)))))
                  (let bloop ((es (cddr node)))
                    (cond
                      ((null? es) #t)
                      ((null? (cdr es)) (walk (car es) conts tail?))
                      (else (and (walk (car es) nt-conts #f) (bloop (cdr es))))))))))
      ((eq? (car node) 'lambda)
       (if (< (length node) 3)
           #t
           (let ((nt-conts (%ver-conts-mark-nontail conts)))
             (let bloop ((es (cddr node)))
               (cond
                 ((null? es) #t)
                 ((null? (cdr es)) (walk (car es) '() #t))
                 (else (and (walk (car es) nt-conts #f) (bloop (cdr es)))))))))
      ((eq? (car node) 'define)
       (if (>= (length node) 3)
           (walk (caddr node) conts #t)
           #t))
      ((eq? (car node) '%program)
       (if (>= (length node) 3)
           (and (let dloop ((ds (cadr node)))
                  (if (null? ds) #t (and (walk (car ds) conts #t) (dloop (cdr ds)))))
                (walk (caddr node) conts #t))
           #t))
      ((eq? (car node) 'annotate)
       (if (= (length node) 3)
           (walk (caddr node) conts tail?)
           #t))
      (else
       (let ((nt-conts (%ver-conts-mark-nontail conts)))
         (let loop ((xs node))
           (cond
             ((null? xs) #t)
             ((pair? xs) (and (walk (car xs) nt-conts #f) (loop (cdr xs))))
             (else #t))))))))

(define *ver-stack-alloc-sym* (string->symbol ":stack-alloc"))

(define (%ver-stack-alloc-rhs? expr)
  (and (pair? expr)
       (or (memq (car expr) '(%stack-cons %make-stack-closure %stack-vector))
           (and (eq? (car expr) 'annotate)
                (= (length expr) 3)
                (eq? (cadr expr) *ver-stack-alloc-sym*)))))

(define (verify-alias-escape-ast ast)
  (if (not (verify-closure-ast ast))
      #f
      (let walk ((node ast) (svars '()) (tail? #t))
        (cond
          ((symbol? node)
           (if (and tail? (memq node svars))
               (verifier-error 'alias-escape "Stack-allocated variable escapes via tail return" node)
               #t))
          ((not (pair? node)) #t)
          ((or (eq? (car node) 'quote) (eq? (car node) 'declare)) #t)
          ((eq? (car node) 'annotate)
           (if (and (= (length node) 3) (eq? (cadr node) *ver-stack-alloc-sym*))
               (let ((inner (caddr node)))
                 (if (and (pair? inner)
                          (memq (car inner) '(%make-closure-env %make-closure cons %stack-cons vector)))
                     (walk inner svars #f)
                     (verifier-error 'alias-escape ":stack-alloc applied to invalid form" node)))
               (if (= (length node) 3)
                   (walk (caddr node) svars tail?)
                   #t)))
          ((eq? (car node) 'set!)
           (if (and (= (length node) 3) (symbol? (caddr node)) (memq (caddr node) svars))
               (verifier-error 'alias-escape "Stack-allocated variable escapes into global/mutated binding" node)
               (if (= (length node) 3) (walk (caddr node) svars #f) #t)))
          ((memq (car node) '(set-car! set-cdr!))
           (if (and (>= (length node) 3) (symbol? (caddr node)) (memq (caddr node) svars))
               (verifier-error 'alias-escape "Stack-allocated variable escapes into heap pair mutation" node)
               (let loop ((xs (cdr node)))
                 (if (null? xs) #t (and (walk (car xs) svars #f) (loop (cdr xs)))))))
          ((memq (car node) '(vector-set! %closure-set!))
           (if (and (>= (length node) 4) (symbol? (cadddr node)) (memq (cadddr node) svars))
               (verifier-error 'alias-escape "Stack-allocated variable escapes into heap aggregate mutation" node)
               (let loop ((xs (cdr node)))
                 (if (null? xs) #t (and (walk (car xs) svars #f) (loop (cdr xs)))))))
          ((eq? (car node) 'cons)
           (let loop ((xs (cdr node)))
             (cond
               ((null? xs) #t)
               ((and (symbol? (car xs)) (memq (car xs) svars))
                (verifier-error 'alias-escape "Stack-allocated variable escapes into heap cons cell" node))
               (else (and (walk (car xs) svars #f) (loop (cdr xs)))))))
          ((eq? (car node) '%fbip-reuse-pair!)
           (if (< (length node) 4)
               (verifier-error 'alias-escape "%fbip-reuse-pair! requires 3 arguments" node)
               (let loop ((xs (cdr node)))
                 (cond
                   ((null? xs) #t)
                   ((and (symbol? (car xs)) (memq (car xs) svars))
                    (verifier-error 'alias-escape "Stack-allocated variable used in %fbip-reuse-pair!" node))
                   (else (and (walk (car xs) svars #f) (loop (cdr xs))))))))
          ((eq? (car node) '%region-scope)
           (if (= (length node) 2)
               (walk (cadr node) svars #f)
               (verifier-error 'alias-escape "%region-scope requires 1 body expression" node)))
          ((memq (car node) '(%make-closure %make-closure-env))
           (let loop ((xs (cddr node)))
             (cond
               ((null? xs) #t)
               ((and (symbol? (car xs)) (memq (car xs) svars))
                (verifier-error 'alias-escape "Stack-allocated variable captured in heap closure" node))
               (else (and (walk (car xs) svars #f) (loop (cdr xs)))))))
          ((memq (car node) '(let letrec))
           (if (< (length node) 3)
               #t
               (let* ((bs (cadr node))
                      (new-svars
                       (let sloop ((xs bs) (acc svars))
                         (if (null? xs)
                             acc
                             (let ((b (car xs)))
                               (if (and (pair? b) (pair? (cdr b)) (%ver-stack-alloc-rhs? (cadr b)))
                                   (sloop (cdr xs) (cons (car b) acc))
                                   (sloop (cdr xs) acc)))))))
                 (and (let rloop ((rs bs))
                        (if (null? rs) #t
                            (let ((rhs (cadar rs)))
                              (and (if (%ver-stack-alloc-rhs? rhs)
                                       (if (and (pair? rhs) (eq? (car rhs) 'annotate))
                                           (walk rhs svars #f)
                                           (let cloop ((cs (cdr rhs)))
                                             (if (null? cs) #t (and (walk (car cs) svars #f) (cloop (cdr cs))))))
                                       (walk rhs svars #f))
                                   (rloop (cdr rs))))))
                      (let bloop ((es (cddr node)))
                        (cond
                          ((null? es) #t)
                          ((null? (cdr es)) (walk (car es) new-svars tail?))
                          (else (and (walk (car es) new-svars #f) (bloop (cdr es))))))))))
          ((eq? (car node) 'if)
           (if (< (length node) 3)
               #t
               (and (walk (cadr node) svars #f)
                    (walk (caddr node) svars tail?)
                    (if (>= (length node) 4)
                        (walk (cadddr node) svars tail?)
                        #t))))
          ((eq? (car node) 'begin)
           (let bloop ((es (cdr node)))
             (cond
               ((null? es) #t)
               ((null? (cdr es)) (walk (car es) svars tail?))
               (else (and (walk (car es) svars #f) (bloop (cdr es)))))))
          ((eq? (car node) 'define)
           (if (>= (length node) 3)
               (walk (caddr node) svars #t)
               #t))
          ((eq? (car node) '%program)
           (if (>= (length node) 3)
               (and (let dloop ((ds (cadr node)))
                      (if (null? ds) #t (and (walk (car ds) '() #t) (dloop (cdr ds)))))
                    (walk (caddr node) '() #t))
               #t))
          (else
           (let loop ((xs node))
             (cond
               ((null? xs) #t)
               ((pair? xs) (and (walk (car xs) svars #f) (loop (cdr xs))))
               (else #t))))))))

;;; -----------------------------------------------------------------------
;;; Unified Verifier Dispatcher
;;; -----------------------------------------------------------------------
(define (verify-pass-output phase data)
  (let ((lvl (verifier-level)))
    (if (<= lvl 0)
        #t
        (case phase
          ((desugar 030)
           (if (>= lvl 2) (verify-desugared-ast data) #t))
          ((cp0 050)
           (if (>= lvl 2) (verify-cp0-ast data) #t))
          ((lvn 060)
           (if (>= lvl 2) (verify-lvn-ast data) #t))
          ((anf 070)
           (if (>= lvl 2) (verify-anf-ast data) #t))
          ((rtyper 090)
           (if (>= lvl 2) (verify-rtyper-ast data) #t))
          ((contify 100)
           (if (>= lvl 2) (verify-contify-ast data) #t))
          ((closure 110)
           (if (>= lvl 2) (verify-closure-ast data) #t))
          ((alias-escape 120)
           (if (>= lvl 2) (verify-alias-escape-ast data) #t))
          ((safepoint 131)
           (if (>= lvl 2) (verify-lir-safepoint data) #t))
          ((ssa 132)
           (if (>= lvl 2) (verify-ssa-ast data) #t))
          ((residual-anf stage-poly-lower 075)
           (verify-residual-anf-conformance data))
          ((core-lir core-machine-lir)
           (verify-core-lir data))
          ((mir-ssa mir)
           (verify-mir-ssa data))
          ((mach-lir mach)
           (verify-mach-lir data))
          ((lir canonical-lir 130)
           ;; Level 1 (Boundary) or higher performs full LIR validation
           (validate-lir data))
          (else #t)))))

(define (nanopass-verify-pass-data pass-name lang-name data phase)
  (and (if (>= (verifier-level) 3)
           (nanopass-verify-ast pass-name lang-name data phase)
           #t)
       (verify-pass-output pass-name data)))

;;; -----------------------------------------------------------------------
;;; L-Residual-ANF Grammar Conformance & Meta-Syntax Eradication Assertion
;;; Conforms to DSN-33-03 §6.3
;;; -----------------------------------------------------------------------
(define (stage-meta-syntax-keyword? sym)
  (and (symbol? sym)
       (or (eq? sym 'stage-now)
           (eq? sym 'stage-later)
           (eq? sym 'stage-lift)
           (eq? sym 'stage-quasiquote))
       (let ((s (symbol->raw-name sym)))
         (or (string=? s "stage-now")
             (string=? s "stage-later")
             (string=? s "stage-lift")
             (string=? s "stage-quasiquote")))))

(define (find-stage-meta-syntax form)
  (cond
    ((pair? form)
     (let ((head (car form)))
       (cond
         ((eq? head 'quote) #f)
         ((and (symbol? head) (stage-meta-syntax-keyword? head))
          form)
         (else
          (let ((res-car (find-stage-meta-syntax head)))
            (if res-car
                res-car
                (find-stage-meta-syntax (cdr form))))))))
    (else #f)))

(define (verify-residual-anf-conformance ast)
  (let ((found (find-stage-meta-syntax ast)))
    (if found
        (begin
          (verifier-error 'residual-anf "Grammar Conformance Violation: residual AST contains meta-syntax" found)
          #f)
        #t)))

;;; -----------------------------------------------------------------------
;;; Residual Function Contification Guarantees Verifier
;;; Conforms to DSN-33-03 §5.4 & Issue #882
;;; -----------------------------------------------------------------------

(define (residual-fn-escapes? var form)
  (cond
    ((eq? form var) #t)
    ((not (pair? form)) #f)
    ((eq? (car form) 'quote) #f)
    ((eq? (car form) var)
     (let loop ((args (cdr form)))
       (and (pair? args)
            (or (residual-fn-escapes? var (car args))
                (loop (cdr args))))))
    ((eq? (car form) 'call-anf)
     (if (eq? (cadr form) var)
         (let loop ((args (cddr form)))
           (and (pair? args)
                (or (residual-fn-escapes? var (car args))
                    (loop (cdr args)))))
         (or (residual-fn-escapes? var (cadr form))
             (let loop ((args (cddr form)))
               (and (pair? args)
                    (or (residual-fn-escapes? var (car args))
                        (loop (cdr args))))))))
    ((eq? (car form) '%cont-call)
     (let loop ((args (cddr form)))
       (and (pair? args)
            (or (residual-fn-escapes? var (car args))
                (loop (cdr args))))))
    ((eq? (car form) 'lambda)
     (let ((params (cadr form))
           (body (caddr form)))
       (if (memq var params)
           #f
           (residual-fn-escapes? var body))))
    ((eq? (car form) 'let)
     (let ((bindings (cadr form))
           (body (caddr form)))
       (or (let loop ((bs bindings))
             (and (pair? bs)
                  (or (residual-fn-escapes? var (cadar bs))
                      (loop (cdr bs)))))
           (if (assq var bindings)
               #f
               (residual-fn-escapes? var body)))))
    (else
     (let loop ((xs form))
       (and (pair? xs)
            (or (residual-fn-escapes? var (car xs))
                (loop (cdr xs))))))))

(define (verify-residual-contification-guarantees fn-name fn-body in-body)
  (let ((escapes? (or (residual-fn-escapes? fn-name fn-body)
                      (residual-fn-escapes? fn-name in-body))))
    (if escapes?
        #f
        #t)))

(define (verify-letrec-contifiable-guarantees letrec-expr)
  (if (and (pair? letrec-expr)
           (eq? (car letrec-expr) 'letrec)
           (pair? (cdr letrec-expr))
           (pair? (cddr letrec-expr)))
      (let ((bindings (cadr letrec-expr))
            (body (caddr letrec-expr)))
        (let loop ((bs bindings))
          (if (null? bs)
              #t
              (let* ((b (car bs))
                     (var (car b))
                     (fn-val (cadr b)))
                (if (and (pair? fn-val) (eq? (car fn-val) 'lambda))
                    (let ((fn-body (caddr fn-val)))
                      (if (verify-residual-contification-guarantees var fn-body body)
                          (loop (cdr bs))
                          #f))
                    #f)))))
      #f))
