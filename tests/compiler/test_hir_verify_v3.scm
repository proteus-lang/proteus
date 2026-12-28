;;; =======================================================================
;;; Proteus IR Verification Phase V3: Scheme HIR Invariants, Fuel-Bounded
;;; Reference Evaluator & SRFI 252 Equivalence PBT (Issue #1295)
;;; =======================================================================

(define *hir-v3-pass* (cons 0 '()))
(define *hir-v3-fail* (cons 0 '()))

(define (hir-v3-assert name cond detail)
  (if cond
      (begin
        (set-car! *hir-v3-pass* (+ (car *hir-v3-pass*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *hir-v3-fail* (+ (car *hir-v3-fail*) 1))
        (display "  [FAIL] ") (display name) (display " detail=") (write detail) (newline))))

(define (hir-v3-section title)
  (display "\n=== ") (display title) (display " ===\n"))

;;; -----------------------------------------------------------------------
;;; 1. Fuel-Bounded Scheme HIR Reference Evaluator (CWE-400 bounded)
;;;    Evaluates 030 -> 050 -> 060 -> 070 -> 090 -> 100 -> 110 -> 120 ASTs
;;;    tracking both return value AND ordered side-effect trace.
;;; -----------------------------------------------------------------------

(define (hir-eval-make-cell v) (cons 'hir-cell v))
(define (hir-eval-cell? x) (and (pair? x) (eq? (car x) 'hir-cell)))
(define (hir-eval-cell-ref c) (cdr c))
(define (hir-eval-cell-set! c v) (set-cdr! c v))

(define (hir-eval-make-closure params body env)
  (list 'hir-clos params body env))
(define (hir-eval-clos? x)
  (and (pair? x) (eq? (car x) 'hir-clos)))

(define (hir-eval-make-lifted label env-vec)
  (list 'hir-lifted label env-vec))
(define (hir-eval-lifted? x)
  (and (pair? x) (eq? (car x) 'hir-lifted)))

(define (hir-eval-env-lookup env sym)
  (let ((hit (assq sym env)))
    (if hit (cdr hit) #f)))

(define (hir-eval-bind-params params args env)
  (cond
    ((null? params) env)
    ((symbol? params) (cons (cons params (hir-eval-make-cell args)) env))
    ((pair? params)
     (hir-eval-bind-params
      (cdr params)
      (if (pair? args) (cdr args) '())
      (cons (cons (car params) (hir-eval-make-cell (if (pair? args) (car args) #f))) env)))
    (else env)))

(define (hir-eval-step! fuel-box)
  (let ((f (car fuel-box)))
    (if (<= f 0)
        #f
        (begin
          (set-car! fuel-box (- f 1))
          #t))))

(define (hir-eval-apply-prim op args trace-box)
  (case op
    ((+ %raw-add %fadd) (if (= (length args) 2) (+ (car args) (cadr args)) 0))
    ((- %raw-sub %fsub)
     (cond
       ((= (length args) 1) (- 0 (car args)))
       ((= (length args) 2) (- (car args) (cadr args)))
       (else 0)))
    ((* %raw-mul %fmul) (if (= (length args) 2) (* (car args) (cadr args)) 1))
    ((/ %fdiv) (if (= (length args) 2) (/ (car args) (cadr args)) 0))
    ((quotient %raw-div) (quotient (car args) (cadr args)))
    ((remainder %raw-mod) (remainder (car args) (cadr args)))
    ((= %raw-eq) (= (car args) (cadr args)))
    ((< %raw-lt) (< (car args) (cadr args)))
    ((<= %raw-le) (<= (car args) (cadr args)))
    ((> %raw-gt) (> (car args) (cadr args)))
    ((>= %raw-ge) (>= (car args) (cadr args)))
    ((eq?) (eq? (car args) (cadr args)))
    ((eqv?) (eqv? (car args) (cadr args)))
    ((equal?) (equal? (car args) (cadr args)))
    ((not) (not (car args)))
    ((null?) (null? (car args)))
    ((pair?) (pair? (car args)))
    ((zero?) (zero? (car args)))
    ((number?) (number? (car args)))
    ((integer?) (integer? (car args)))
    ((boolean?) (boolean? (car args)))
    ((cons %stack-cons) (cons (car args) (cadr args)))
    ((car) (car (car args)))
    ((cdr) (cdr (car args)))
    ((set-car!)
     (set-car! (car args) (cadr args))
     (set-car! trace-box (cons (list 'set-car! (cadr args)) (car trace-box)))
     #f)
    ((set-cdr!)
     (set-cdr! (car args) (cadr args))
     (set-car! trace-box (cons (list 'set-cdr! (cadr args)) (car trace-box)))
     #f)
    ((vector %stack-vector) (list->vector args))
    ((vector-ref) (vector-ref (car args) (cadr args)))
    ((vector-set!)
     (vector-set! (car args) (cadr args) (caddr args))
     (set-car! trace-box (cons (list 'vector-set! (cadr args) (caddr args)) (car trace-box)))
     #f)
    ((%box-fixnum %unbox-fixnum %box-flonum %unbox-flonum) (car args))
    ((list) args)
    ((%trace-emit)
     (set-car! trace-box (cons (list 'emit (car args)) (car trace-box)))
     (car args))
    ((%void void) #f)
    (else (list 'hir-prim-unknown op args))))

(define (hir-eval-known-prim? op)
  (and (symbol? op)
       (memq op '(+ - * / quotient remainder = < <= > >= eq? eqv? equal?
                  %raw-add %raw-sub %raw-mul %raw-div %raw-mod
                  %raw-lt %raw-le %raw-gt %raw-ge %raw-eq
                  %fadd %fsub %fmul %fdiv
                  not null? pair? zero? number? integer? boolean?
                  cons %stack-cons car cdr set-car! set-cdr!
                  vector %stack-vector vector-ref vector-set!
                  %box-fixnum %unbox-fixnum %box-flonum %unbox-flonum
                  list %trace-emit %void void))))

(define (hir-eval-expr expr env globals-box lifted-box conts fuel-box trace-box esc)
  (if (not (hir-eval-step! fuel-box))
      (esc '(fuel-exhausted)))
  (cond
    ((symbol? expr)
     (let ((cell (hir-eval-env-lookup env expr)))
       (cond
         (cell (hir-eval-cell-ref cell))
         (else
          (let ((ghit (assq expr (car globals-box))))
            (cond
              (ghit (hir-eval-cell-ref (cdr ghit)))
              (else
               (let ((lhit (assq expr (car lifted-box))))
                 (if lhit
                     (list 'hir-lifted-fn expr (cdr lhit))
                     (esc (list 'unbound-var expr)))))))))))
    ((not (pair? expr)) expr)
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'quote) (cadr expr))
         ((eq? op 'declare) #f)
         ((eq? op 'annotate)
          (hir-eval-expr (caddr expr) env globals-box lifted-box conts fuel-box trace-box esc))
         ((eq? op '%program)
          (let ((defs (cadr expr))
                (main (caddr expr)))
            (let dloop ((ds defs))
              (if (pair? ds)
                  (let ((d (car ds)))
                    (cond
                      ((and (pair? d) (eq? (car d) '%function) (>= (length d) 4))
                       (set-car! lifted-box
                                 (cons (cons (cadr d) (list (caddr d) (cdddr d)))
                                       (car lifted-box))))
                      ((and (pair? d) (eq? (car d) 'define) (symbol? (cadr d)))
                       (let ((rhs (caddr d)))
                         (if (and (pair? rhs) (eq? (car rhs) 'lambda))
                             (set-car! lifted-box (cons (cons (cadr d) (list (cadr rhs) (cddr rhs))) (car lifted-box)))
                             (let ((v (hir-eval-expr rhs env globals-box lifted-box conts fuel-box trace-box esc)))
                               (set-car! globals-box (cons (cons (cadr d) (hir-eval-make-cell v)) (car globals-box))))))))
                    (dloop (cdr ds)))))
            (hir-eval-expr main env globals-box lifted-box conts fuel-box trace-box esc)))
         ((eq? op 'define)
          (let ((name (cadr expr))
                (rhs (caddr expr)))
            (let ((cell (let ((g (assq name (car globals-box))))
                          (if g (cdr g)
                              (let ((nc (hir-eval-make-cell #f)))
                                (set-car! globals-box (cons (cons name nc) (car globals-box)))
                                nc)))))
              (let ((val (hir-eval-expr rhs env globals-box lifted-box conts fuel-box trace-box esc)))
                (hir-eval-cell-set! cell val)
                val))))
         ((eq? op 'if)
          (let ((tv (hir-eval-expr (cadr expr) env globals-box lifted-box conts fuel-box trace-box esc)))
            (if tv
                (hir-eval-expr (caddr expr) env globals-box lifted-box conts fuel-box trace-box esc)
                (if (>= (length expr) 4)
                    (hir-eval-expr (cadddr expr) env globals-box lifted-box conts fuel-box trace-box esc)
                    #f))))
         ((eq? op 'begin)
          (let bloop ((es (cdr expr)) (last #f))
            (if (null? es)
                last
                (bloop (cdr es)
                       (hir-eval-expr (car es) env globals-box lifted-box conts fuel-box trace-box esc)))))
         ((eq? op 'set!)
          (let* ((name (cadr expr))
                 (val (hir-eval-expr (caddr expr) env globals-box lifted-box conts fuel-box trace-box esc))
                 (cell (hir-eval-env-lookup env name)))
            (if cell
                (begin
                  (hir-eval-cell-set! cell val)
                  (set-car! trace-box (cons (list 'set! name val) (car trace-box)))
                  #f)
                (let ((ghit (assq name (car globals-box))))
                  (if ghit
                      (begin
                        (hir-eval-cell-set! (cdr ghit) val)
                        (set-car! trace-box (cons (list 'set! name val) (car trace-box)))
                        #f)
                      (esc (list 'unbound-set! name)))))))
         ((eq? op 'lambda)
          (hir-eval-make-closure (cadr expr) (cddr expr) env))
         ((eq? op 'let)
          (let* ((bs (cadr expr))
                 (new-env
                  (let rloop ((rs bs) (acc env))
                    (if (null? rs)
                        acc
                        (let ((v (hir-eval-expr (cadar rs) env globals-box lifted-box conts fuel-box trace-box esc)))
                          (rloop (cdr rs) (cons (cons (caar rs) (hir-eval-make-cell v)) acc)))))))
            (let bloop ((es (cddr expr)) (last #f))
              (if (null? es)
                  last
                  (bloop (cdr es)
                         (hir-eval-expr (car es) new-env globals-box lifted-box conts fuel-box trace-box esc))))))
         ((eq? op 'letrec)
          (let* ((bs (cadr expr))
                 (new-env
                  (let rloop ((rs bs) (acc env))
                    (if (null? rs)
                        acc
                        (rloop (cdr rs) (cons (cons (caar rs) (hir-eval-make-cell #f)) acc))))))
            (let vloop ((rs bs))
              (if (pair? rs)
                  (let* ((bvar (caar rs))
                         (val (hir-eval-expr (cadar rs) new-env globals-box lifted-box conts fuel-box trace-box esc))
                         (cell (hir-eval-env-lookup new-env bvar)))
                    (hir-eval-cell-set! cell val)
                    (vloop (cdr rs)))))
            (let bloop ((es (cddr expr)) (last #f))
              (if (null? es)
                  last
                  (bloop (cdr es)
                         (hir-eval-expr (car es) new-env globals-box lifted-box conts fuel-box trace-box esc))))))
         ((eq? op '%cont-fun)
          (let* ((fname (cadr expr))
                 (params (caddr expr))
                 (fbody (cadddr expr))
                 (inbody (list-ref expr 4))
                 (nconts (cons (cons fname (list params fbody env)) conts)))
            (hir-eval-expr inbody env globals-box lifted-box nconts fuel-box trace-box esc)))
         ((eq? op '%cont-call)
          (let* ((tgt (cadr expr))
                 (args (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                            (cddr expr)))
                 (entry (assq tgt conts)))
            (if (not entry)
                (esc (list 'unbound-cont-call tgt))
                (let* ((cparams (car (cdr entry)))
                       (cfbody (cadr (cdr entry)))
                       (cenv (caddr (cdr entry)))
                       (benv (hir-eval-bind-params cparams args cenv)))
                  (hir-eval-expr cfbody benv globals-box lifted-box conts fuel-box trace-box esc)))))
         ((memq op '(%make-closure %make-closure-env %make-stack-closure))
          (let* ((lbl (cadr expr))
                 (fvals (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                             (cddr expr))))
            (hir-eval-make-lifted lbl (list->vector (cons lbl fvals)))))
         ((eq? op '%closure-ref)
          (let* ((clos (hir-eval-expr (cadr expr) env globals-box lifted-box conts fuel-box trace-box esc))
                 (idx (hir-eval-expr (caddr expr) env globals-box lifted-box conts fuel-box trace-box esc)))
            (if (hir-eval-lifted? clos)
                (vector-ref (caddr clos) idx)
                (esc (list 'bad-closure-ref clos idx)))))
         ((eq? op '%code-ref)
          (let ((lbl (cadr expr)))
            (let ((lhit (assq lbl (car lifted-box))))
              (if lhit (list 'hir-lifted-fn lbl (cdr lhit)) (esc (list 'unbound-code-ref lbl))))))
         ((eq? op '%direct-call)
          (let* ((lbl (cadr expr))
                 (args (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                            (cddr expr)))
                 (lhit (assq lbl (car lifted-box))))
            (if (not lhit)
                (esc (list 'unbound-direct-call lbl))
                (let* ((params (car (cdr lhit)))
                       (body (cadr (cdr lhit)))
                       (benv (hir-eval-bind-params params args '())))
                  (let bloop ((es body) (last #f))
                    (if (null? es)
                        last
                        (bloop (cdr es)
                               (hir-eval-expr (car es) benv globals-box lifted-box conts fuel-box trace-box esc))))))))
         ((eq? op '%call-closure)
          (let* ((clos (hir-eval-expr (cadr expr) env globals-box lifted-box conts fuel-box trace-box esc))
                 (args (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                            (cddr expr))))
            (hir-eval-apply-fn clos args globals-box lifted-box conts fuel-box trace-box esc)))
         ((hir-eval-known-prim? op)
          (let ((args (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                           (cdr expr))))
            (hir-eval-apply-prim op args trace-box)))
         (else
          (let* ((fn-val (hir-eval-expr op env globals-box lifted-box conts fuel-box trace-box esc))
                 (args (map (lambda (a) (hir-eval-expr a env globals-box lifted-box conts fuel-box trace-box esc))
                            (cdr expr))))
            (hir-eval-apply-fn fn-val args globals-box lifted-box conts fuel-box trace-box esc))))))))

(define (hir-eval-apply-fn fn-val args globals-box lifted-box conts fuel-box trace-box esc)
  (cond
    ((hir-eval-clos? fn-val)
     (let* ((params (cadr fn-val))
            (body (caddr fn-val))
            (cenv (cadddr fn-val))
            (benv (hir-eval-bind-params params args cenv)))
       (let bloop ((es body) (last #f))
         (if (null? es)
             last
             (bloop (cdr es)
                    (hir-eval-expr (car es) benv globals-box lifted-box conts fuel-box trace-box esc))))))
    ((hir-eval-lifted? fn-val)
     (let* ((lbl (cadr fn-val))
            (lhit (assq lbl (car lifted-box))))
       (if (not lhit)
           (esc (list 'unbound-lifted-fn lbl))
           (let* ((params (car (cdr lhit)))
                  (body (cadr (cdr lhit)))
                  (benv (cons (cons '%self (hir-eval-make-cell fn-val))
                              (if (= (length params) (length args))
                                  (hir-eval-bind-params params args '())
                                  (hir-eval-bind-params params (cons fn-val args) '())))))
             (let bloop ((es body) (last #f))
               (if (null? es)
                   last
                   (bloop (cdr es)
                          (hir-eval-expr (car es) benv globals-box lifted-box conts fuel-box trace-box esc))))))))
    ((and (pair? fn-val) (eq? (car fn-val) 'hir-lifted-fn))
     (let* ((params (car (caddr fn-val)))
            (body (cadr (caddr fn-val)))
            (benv (hir-eval-bind-params params args '())))
       (let bloop ((es body) (last #f))
         (if (null? es)
             last
             (bloop (cdr es)
                    (hir-eval-expr (car es) benv globals-box lifted-box conts fuel-box trace-box esc))))))
    (else (esc (list 'not-callable fn-val)))))

(define (hir-eval-program prog fuel)
  (let ((fuel-box (cons fuel '()))
        (trace-box (cons '() '()))
        (globals-box (cons '() '()))
        (lifted-box (cons '() '())))
    (let ((val (call-with-current-continuation
                (lambda (esc)
                  (if (and (pair? prog) (not (symbol? (car prog))) (list? prog))
                      (let loop ((fs prog) (last #f))
                        (if (null? fs)
                            last
                            (loop (cdr fs)
                                  (hir-eval-expr (car fs) '() globals-box lifted-box '() fuel-box trace-box esc))))
                      (hir-eval-expr prog '() globals-box lifted-box '() fuel-box trace-box esc))))))
      (cons val (reverse (car trace-box))))))

;;; -----------------------------------------------------------------------
;;; 2. Full Pipeline Driver Across 030 -> 050 -> 060 -> 070 -> 090 -> 100 -> 110 -> 120
;;; -----------------------------------------------------------------------

(define (hir-v3-run-and-check name src-expr)
  (let* ((p030 (desugar-all src-expr))
         (p050 (cp0-optimize p030))
         (p060 (lvn-all p050))
         (p070 (anf-all p060))
         (p090 (rtyper-all p070))
         (p100 (contify-all p090))
         (p110 (closure-convert p100))
         (p120 (alias-escape-all p110))
         (orig-strict (verifier-strict?))
         (orig-sup (car *compiler-suppress-diagnostics*)))
    (set-verifier-strict! #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (let ((ok030 (verify-desugared-ast p030))
          (ok050 (verify-cp0-ast p050))
          (ok060 (verify-lvn-ast p060))
          (ok070 (verify-anf-ast p070))
          (ok090 (verify-rtyper-ast p090))
          (ok100 (verify-contify-ast p100))
          (ok110 (verify-closure-ast p110))
          (ok120 (verify-alias-escape-ast p120)))
      (set-verifier-strict! orig-strict)
      (set-car! *compiler-suppress-diagnostics* orig-sup)
      (let* ((v030 (hir-eval-program p030 5000))
             (v050 (hir-eval-program p050 5000))
             (v060 (hir-eval-program p060 5000))
             (v070 (hir-eval-program p070 5000))
             (v090 (hir-eval-program p090 5000))
             (v100 (hir-eval-program p100 5000))
             (v110 (hir-eval-program p110 5000))
             (v120 (hir-eval-program p120 5000)))
        (let ((invs-ok (and ok030 ok050 ok060 ok070 ok090 ok100 ok110 ok120))
              (eq-ok (and (equal? v030 v050)
                          (equal? v030 v060)
                          (equal? v030 v070)
                          (equal? v030 v090)
                          (equal? v030 v100)
                          (equal? v030 v110)
                          (equal? v030 v120))))
          (if (not (and invs-ok eq-ok))
              (begin
                (display "    DEBUG ") (display name)
                (display " invs=") (write (list ok030 ok050 ok060 ok070 ok090 ok100 ok110 ok120))
                (display " vals=") (write (list v030 v050 v060 v070 v090 v100 v110 v120))
                (newline)))
          (and invs-ok eq-ok))))))

(display "===================================================================\n")
(display " Proteus IR Verification V3: Scheme HIR & SRFI 252 PBT (#1295)\n")
(display "===================================================================\n")

;;; -----------------------------------------------------------------------
;;; Suite 1: Deterministic HIR Corpus Across 030 -> 120
;;; -----------------------------------------------------------------------
(hir-v3-section "Suite 1: Deterministic HIR Corpus (030 -> 050 -> 060 -> 070 -> 090 -> 100 -> 110 -> 120)")

(let ((corpus
       (list
        (cons "arith-let" '(let ((x 3) (y 4)) (+ (* x 2) (- y 1))))
        (cons "nested-if" '(let ((a 7)) (if (> a 5) (+ a 10) (- a 2))))
        (cons "cse-lvn" '(let ((x 6) (y 8)) (+ (+ x y) (+ x y))))
        (cons "effect-trace" '(let ((p (cons 1 2))) (set-car! p 99) (car p)))
        (cons "local-loop-contify"
              '(letrec ((sum (lambda (n acc)
                               (if (<= n 0)
                                   acc
                                   (sum (- n 1) (+ acc n))))))
                 (sum 10 0)))
        (cons "closure-capture"
              '(let ((k 5))
                 (let ((addk (lambda (x) (+ x k))))
                   (addk 17))))
        (cons "non-escaping-pair"
              '(let ((p (cons 11 31)))
                 (+ (car p) (cdr p)))))))
  (let loop ((cs corpus))
    (if (pair? cs)
        (begin
          (hir-v3-assert (string-append "corpus/" (caar cs))
                         (hir-v3-run-and-check (caar cs) (cdar cs))
                         (cdar cs))
          (loop (cdr cs))))))

;;; -----------------------------------------------------------------------
;;; Suite 2: SRFI 252 Deterministic Equivalence PBT (24 Generated Programs)
;;; -----------------------------------------------------------------------
(hir-v3-section "Suite 2: SRFI 252 HIR Pass-Pipeline Equivalence PBT")

(define (hir-v3-gen-expr rs depth env)
  (if (<= depth 0)
      (if (and (pair? env) (= (random-integer 2) 0))
          (list-ref env (random-integer (length env)))
          (- (random-integer 21) 10))
      (let ((choice (random-integer 5)))
        (cond
          ((= choice 0)
           (let ((op (list-ref '(+ - *) (random-integer 3))))
             (list op
                   (hir-v3-gen-expr rs (- depth 1) env)
                   (hir-v3-gen-expr rs (- depth 1) env))))
          ((= choice 1)
           (let ((v (string->symbol (string-append "v_" (number->string (+ (* depth 10) (random-integer 10))))))
                 (rhs (hir-v3-gen-expr rs (- depth 1) env)))
             (if (memq v env)
                 rhs
                 (list 'let (list (list v rhs))
                       (hir-v3-gen-expr rs (- depth 1) (cons v env))))))
          ((= choice 2)
           (list 'if
                 (list '< (hir-v3-gen-expr rs (- depth 1) env)
                          (hir-v3-gen-expr rs (- depth 1) env))
                 (hir-v3-gen-expr rs (- depth 1) env)
                 (hir-v3-gen-expr rs (- depth 1) env)))
          ((= choice 3)
           (let ((pvar (string->symbol (string-append "p_" (number->string (+ (* depth 10) (random-integer 10))))))
                 (a (hir-v3-gen-expr rs (- depth 1) env))
                 (b (hir-v3-gen-expr rs (- depth 1) env)))
             (if (memq pvar env)
                 (list '+ a b)
                 (list 'let (list (list pvar (list 'cons a b)))
                       (list '+ (list 'car pvar) (list 'cdr pvar))))))
          (else
           (let ((a (hir-v3-gen-expr rs (- depth 1) env)))
             (list 'let (list (list 't_cse a))
                   (list '+ 't_cse 't_cse))))))))

(let* ((rs (make-random-source))
       (_seed (random-source-pseudo-randomize! rs 1295 2026))
       (gen (lambda () (hir-v3-gen-expr rs 2 '())))
       (res (test-property/shrink
             "hir-v3-equiv-030-to-120"
             (lambda (expr) (hir-v3-run-and-check "pbt" expr))
             (list gen)
             24)))
  (hir-v3-assert "SRFI 252 HIR equivalence PBT (24 random programs across 030->120)"
                 res
                 res))

;;; -----------------------------------------------------------------------
;;; Suite 3: 5/5 Fault-Injection Negative Tests for HIR Verifiers
;;; -----------------------------------------------------------------------
(hir-v3-section "Suite 3: Fault-Injection Negatives (All 5 HIR Checkers)")

(let ((orig-strict (verifier-strict?))
      (orig-sup (car *compiler-suppress-diagnostics*)))
  (set-verifier-strict! #f)
  (set-car! *compiler-suppress-diagnostics* #t)

  ;; 1. verify-cp0-ast
  (hir-v3-assert "cp0 rejects duplicate let binding"
                 (not (verify-cp0-ast '(let ((x 1) (x 2)) x)))
                 'dup-let)
  (hir-v3-assert "cp0 rejects residual sugar (when)"
                 (not (verify-cp0-ast '(when #t 42)))
                 'sugar-when)
  (hir-v3-assert "cp0 rejects malformed set! target"
                 (not (verify-cp0-ast '(set! 123 456)))
                 'bad-set)

  ;; 2. verify-lvn-ast
  (hir-v3-assert "lvn rejects out-of-scope %lvn temp"
                 (not (verify-lvn-ast '(+ %lvn_1 2)))
                 'lvn-scope)
  (hir-v3-assert "lvn rejects set! on %lvn temp"
                 (not (verify-lvn-ast '(let ((%lvn_1 10)) (set! %lvn_1 20))))
                 'lvn-set)
  (hir-v3-assert "lvn rejects impure mutator bound to %lvn temp"
                 (not (verify-lvn-ast '(let ((%lvn_1 (set-car! p 1))) %lvn_1)))
                 'lvn-barrier)

  ;; 3. verify-rtyper-ast
  (hir-v3-assert "rtyper rejects double %box-fixnum"
                 (not (verify-rtyper-ast '(%box-fixnum (%box-fixnum x))))
                 'double-box)
  (hir-v3-assert "rtyper rejects %unbox-fixnum of %box-flonum"
                 (not (verify-rtyper-ast '(%unbox-fixnum (%box-flonum 1.5))))
                 'fix-flo-mismatch)
  (hir-v3-assert "rtyper rejects %raw-add with %fadd operand"
                 (not (verify-rtyper-ast '(%raw-add (%fadd 1.0 2.0) 3)))
                 'raw-add-flo)

  ;; 4. verify-contify-ast
  (hir-v3-assert "contify rejects escaping %cont-fun"
                 (not (verify-contify-ast '(%cont-fun f (x) x f)))
                 'cont-escape)
  (hir-v3-assert "contify rejects arity mismatch in %cont-call"
                 (not (verify-contify-ast '(%cont-fun f (x) x (%cont-call f 1 2))))
                 'cont-arity)
  (hir-v3-assert "contify rejects non-tail %cont-call"
                 (not (verify-contify-ast '(%cont-fun f (x) x (+ 1 (%cont-call f 2)))))
                 'cont-nontail)
  (hir-v3-assert "contify rejects dangling %cont-call"
                 (not (verify-contify-ast '(%cont-call missing_fn 1)))
                 'cont-dangling)

  ;; 5. verify-alias-escape-ast
  (hir-v3-assert "alias-escape rejects %stack-cons returned in tail position"
                 (not (verify-alias-escape-ast '(let ((p (%stack-cons 1 2))) p)))
                 'stack-ret)
  (hir-v3-assert "alias-escape rejects %stack-cons stored into global set!"
                 (not (verify-alias-escape-ast '(let ((p (%stack-cons 1 2))) (set! g p) 0)))
                 'stack-global)
  (hir-v3-assert "alias-escape rejects %stack-cons stored into heap set-car!"
                 (not (verify-alias-escape-ast '(let ((p (%stack-cons 1 2))) (set-car! h p) 0)))
                 'stack-heap)
  (hir-v3-assert "alias-escape rejects %stack-cons captured in heap %make-closure-env"
                 (not (verify-alias-escape-ast '(let ((p (%stack-cons 1 2))) (%make-closure-env fn_lbl p))))
                 'stack-closure)

  (set-verifier-strict! orig-strict)
  (set-car! *compiler-suppress-diagnostics* orig-sup))

;;; -----------------------------------------------------------------------
;;; Suite 4: CWE-400 Fuel Exhaustion Guard
;;; -----------------------------------------------------------------------
(hir-v3-section "Suite 4: CWE-400 Fuel Exhaustion Guard")

(let ((inf-res (hir-eval-program
                '(letrec ((spin (lambda () (spin)))) (spin))
                200)))
  (hir-v3-assert "infinite recursion cleanly stops with (fuel-exhausted)"
                 (equal? (car inf-res) '(fuel-exhausted))
                 inf-res))

(display "\n-------------------------------------------------------------------\n")
(display " HIR Verify V3 Summary: ")
(display (car *hir-v3-pass*))
(display " passed, ")
(display (car *hir-v3-fail*))
(display " failed\n")
(display "-------------------------------------------------------------------\n")
(if (> (car *hir-v3-fail*) 0)
    (exit 1))
