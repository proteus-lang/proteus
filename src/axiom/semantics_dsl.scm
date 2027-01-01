;;; =======================================================================
;;; Axiom Declarative Operational Semantics DSL (define-semantics ...)
;;; Path: src/axiom/semantics_dsl.scm
;;; Conforms to DSN-33-22, DSN-33-42 & Issue #1340.
;;;
;;; Single Source of Truth (SSOT) deriving:
;;;   1. Concrete reference evaluator (<sem>-eval-op) for differential oracle
;;;   2. Symbolic execution step (<sem>-sym-step) compatible with symexec.scm
;;;      and bv_solver.scm (sym-add, sym-sub, sym-mul, sym-and, sym-or,
;;;      sym-xor, sym-shl, sym-shr, sym-eq, sym-lt, sym-load, sym-store)
;;;   3. Static exhaustiveness checker (missing / duplicate / unknown opcodes)
;;;
;;; Kept strictly outside the Axiom TCB kernel (verify_kernel_boundary OK).
;;; CWE-400 bounded depth (*sem-max-depth* = 256).
;;; Proteus self-hosting Scheme subset: binary +/*, no first-class car/cdr.
;;; =======================================================================

(define *sem-max-depth* 256)
(define *sem-lang-opcodes-registry* (cons '() '()))

(define (semantics-register-lang-opcodes! lang-name opcodes)
  (set-car! *sem-lang-opcodes-registry*
            (cons (cons lang-name opcodes)
                  (car *sem-lang-opcodes-registry*)))
  lang-name)

(define (semantics-lookup-lang-opcodes lang-name)
  (let ((hit (assq lang-name (car *sem-lang-opcodes-registry*))))
    (if hit (cdr hit) '())))

;;; -----------------------------------------------------------------------
;;; 1. Concrete 64-bit Modular Primitives & Symbolic Concretizer
;;; -----------------------------------------------------------------------

(define (%sem-shl64 a sh)
  (let ((k (modulo (lir-sem-u64 sh) 64)))
    (lir-sem-u64 (* (lir-sem-u64 a) (lir-sem-pow2 k)))))

(define (%sem-shr64 a sh)
  (let ((k (modulo (lir-sem-u64 sh) 64)))
    (quotient (lir-sem-u64 a) (lir-sem-pow2 k))))

(define (%sem-eval-prim op args mem-alist)
  (case op
    ((add64) (lir-sem-u64 (+ (car args) (cadr args))))
    ((sub64) (lir-sem-u64 (- (car args) (cadr args))))
    ((mul64) (lir-sem-u64 (* (car args) (cadr args))))
    ((and64) (lir-sem-u64-and (car args) (cadr args)))
    ((or64)  (lir-sem-u64-ior (car args) (cadr args)))
    ((xor64) (lir-sem-u64-xor (car args) (cadr args)))
    ((shl64) (%sem-shl64 (car args) (cadr args)))
    ((shr64) (%sem-shr64 (car args) (cadr args)))
    ((eq64)  (if (= (lir-sem-u64 (car args)) (lir-sem-u64 (cadr args))) 1 0))
    ((lt64)  (if (< (lir-sem-u64 (car args)) (lir-sem-u64 (cadr args))) 1 0))
    ((mem-load)
     (let* ((addr (lir-sem-u64 (car args)))
            (hit (assoc addr mem-alist)))
       (if hit (cdr hit) 0)))
    ((mem-store)
     (let ((addr (lir-sem-u64 (car args)))
           (val (lir-sem-u64 (cadr args))))
       (cons (cons addr val) mem-alist)))
    (else 0)))

(define (%sem-sym-prim-name op)
  (case op
    ((add64) 'sym-add)
    ((sub64) 'sym-sub)
    ((mul64) 'sym-mul)
    ((and64) 'sym-and)
    ((or64)  'sym-or)
    ((xor64) 'sym-xor)
    ((shl64) 'sym-shl)
    ((shr64) 'sym-shr)
    ((eq64)  'sym-eq)
    ((lt64)  'sym-lt)
    ((mem-load)  'sym-load)
    ((mem-store) 'sym-store)
    (else op)))

(define (%sem-eval-body expr env mem-alist depth)
  (if (<= depth 0)
      (list 'err 'SEM-DEPTH-LIMIT)
      (cond
        ((integer? expr) (lir-sem-u64 expr))
        ((symbol? expr)
         (let ((hit (assq expr env)))
           (if hit (cdr hit) 0)))
        ((not (pair? expr)) 0)
        (else
         (let ((op (car expr))
               (args (cdr expr)))
           (if (eq? op 'mem-store)
               (let ((addr (%sem-eval-body (car args) env mem-alist (- depth 1)))
                     (val (%sem-eval-body (cadr args) env mem-alist (- depth 1))))
                 (%sem-eval-prim 'mem-store (list addr val) mem-alist))
               (let ((vals (let loop ((xs args) (acc '()))
                             (if (null? xs)
                                 (reverse acc)
                                 (loop (cdr xs)
                                       (cons (%sem-eval-body (car xs) env mem-alist (- depth 1))
                                             acc))))))
                 (%sem-eval-prim op vals mem-alist))))))))

(define (%sem-sym-body expr env mem-sym depth)
  (if (<= depth 0)
      (list 'err 'SEM-DEPTH-LIMIT)
      (cond
        ((integer? expr) (lir-sem-u64 expr))
        ((symbol? expr)
         (let ((hit (assq expr env)))
           (if hit (cdr hit) (list 'sym-in expr))))
        ((not (pair? expr)) expr)
        (else
         (let ((op (car expr))
               (args (cdr expr)))
           (let ((sargs (let loop ((xs args) (acc '()))
                          (if (null? xs)
                              (reverse acc)
                              (loop (cdr xs)
                                    (cons (%sem-sym-body (car xs) env mem-sym (- depth 1))
                                          acc))))))
             (cond
               ((eq? op 'mem-load)
                (list 'sym-load mem-sym (car sargs)))
               ((eq? op 'mem-store)
                (list 'sym-store mem-sym (car sargs) (cadr sargs)))
               (else
                (cons (%sem-sym-prim-name op) sargs)))))))))

(define (semantics-concretize-sym-expr sym-expr env mem-alist depth)
  ;; Concretizes a symbolic term produced by <sem>-sym-step under (env, mem-alist).
  ;; Enforces CWE-400 depth bound.
  (if (<= depth 0)
      (list 'err 'SEM-DEPTH-LIMIT)
      (cond
        ((integer? sym-expr) (lir-sem-u64 sym-expr))
        ((symbol? sym-expr)
         (let ((hit (assq sym-expr env)))
           (if hit (cdr hit) 0)))
        ((not (pair? sym-expr)) sym-expr)
        (else
         (let ((hd (car sym-expr))
               (rest (cdr sym-expr)))
           (cond
             ((eq? hd 'sym-in)
              (let ((hit (assq (car rest) env)))
                (if hit (lir-sem-u64 (cdr hit)) 0)))
             ((eq? hd 'sym-mem) mem-alist)
             ((eq? hd 'sym-load)
              (let ((m (semantics-concretize-sym-expr (car rest) env mem-alist (- depth 1)))
                    (a (semantics-concretize-sym-expr (cadr rest) env mem-alist (- depth 1))))
                (if (and (pair? m) (eq? (car m) 'err))
                    m
                    (if (and (pair? a) (eq? (car a) 'err))
                        a
                        (let ((hit (if (list? m) (assoc (lir-sem-u64 a) m) #f)))
                          (if hit (cdr hit) 0))))))
             ((eq? hd 'sym-store)
              (let ((m (semantics-concretize-sym-expr (car rest) env mem-alist (- depth 1)))
                    (a (semantics-concretize-sym-expr (cadr rest) env mem-alist (- depth 1)))
                    (v (semantics-concretize-sym-expr (caddr rest) env mem-alist (- depth 1))))
                (cond
                  ((and (pair? m) (eq? (car m) 'err)) m)
                  ((and (pair? a) (eq? (car a) 'err)) a)
                  ((and (pair? v) (eq? (car v) 'err)) v)
                  (else (cons (cons (lir-sem-u64 a) (lir-sem-u64 v))
                              (if (list? m) m '()))))))
             ((memq hd '(sym-add sym-sub sym-mul sym-and sym-or sym-xor
                         sym-shl sym-shr sym-eq sym-lt))
              (let ((a (semantics-concretize-sym-expr (car rest) env mem-alist (- depth 1)))
                    (b (semantics-concretize-sym-expr (cadr rest) env mem-alist (- depth 1))))
                (cond
                  ((and (pair? a) (eq? (car a) 'err)) a)
                  ((and (pair? b) (eq? (car b) 'err)) b)
                  ((eq? hd 'sym-add) (lir-sem-u64 (+ a b)))
                  ((eq? hd 'sym-sub) (lir-sem-u64 (- a b)))
                  ((eq? hd 'sym-mul) (lir-sem-u64 (* a b)))
                  ((eq? hd 'sym-and) (lir-sem-u64-and a b))
                  ((eq? hd 'sym-or)  (lir-sem-u64-ior a b))
                  ((eq? hd 'sym-xor) (lir-sem-u64-xor a b))
                  ((eq? hd 'sym-shl) (%sem-shl64 a b))
                  ((eq? hd 'sym-shr) (%sem-shr64 a b))
                  ((eq? hd 'sym-eq)  (if (= (lir-sem-u64 a) (lir-sem-u64 b)) 1 0))
                  ((eq? hd 'sym-lt)  (if (< (lir-sem-u64 a) (lir-sem-u64 b)) 1 0))
                  (else 0))))
             (else
              (list 'err 'SEM-UNKNOWN-TERM hd))))))))

;;; -----------------------------------------------------------------------
;;; 2. define-semantics Parser & Static Exhaustiveness Checker
;;; -----------------------------------------------------------------------

(define (%sem-is-kw? x sym)
  (or (eq? x sym)
      (and (symbol? x) (string=? (symbol->string x) (symbol->string sym)))))

(define (%sem-parse-rule r)
  ;; (rule (<op> arg ...) => <expr>)
  (let ((plain (ast-strip-span-all r)))
    (if (and (pair? plain)
             (eq? (car plain) 'rule)
             (pair? (cdr plain))
             (pair? (cadr plain))
             (symbol? (car (cadr plain)))
             (pair? (cddr plain))
             (eq? (caddr plain) '=>)
             (pair? (cdddr plain))
             (null? (cddddr plain)))
        (list (car (cadr plain)) (cdr (cadr plain)) (cadddr plain))
        #f)))

(define (semantics-parse-define-semantics raw-form)
  ;; Returns (list sem-name lang-name state-spec exhaustive? opcodes rules) or #f.
  (let ((form (ast-strip-span-all raw-form)))
    (if (not (and (pair? form) (eq? (car form) 'define-semantics)
                  (pair? (cdr form)) (symbol? (cadr form))))
        #f
        (let ((sem-name (cadr form)))
          (let loop ((rest (cddr form))
                     (lang-name #f)
                     (state-spec '((regs) (mem)))
                     (exhaustive? #t)
                     (opcodes #f)
                     (rules '()))
            (cond
              ((null? rest)
               (if (null? rules)
                   #f
                   (let ((eff-ops (if opcodes
                                      opcodes
                                      (if lang-name
                                          (semantics-lookup-lang-opcodes lang-name)
                                          '()))))
                     (list sem-name lang-name state-spec exhaustive? eff-ops (reverse rules)))))
              ((and (%sem-is-kw? (car rest) ':for) (pair? (cdr rest)))
               (loop (cddr rest) (cadr rest) state-spec exhaustive? opcodes rules))
              ((and (%sem-is-kw? (car rest) ':exhaustive) (pair? (cdr rest)))
               (loop (cddr rest) lang-name state-spec (if (cadr rest) #t #f) opcodes rules))
              ((and (%sem-is-kw? (car rest) ':opcodes) (pair? (cdr rest)) (list? (cadr rest)))
               (loop (cddr rest) lang-name state-spec exhaustive? (cadr rest) rules))
              ((and (pair? (car rest)) (eq? (caar rest) 'state))
               (loop (cdr rest) lang-name (cdar rest) exhaustive? opcodes rules))
              ((and (pair? (car rest)) (eq? (caar rest) 'rule))
               (let ((pr (%sem-parse-rule (car rest))))
                 (if (not pr)
                     #f
                     (loop (cdr rest) lang-name state-spec exhaustive? opcodes (cons pr rules)))))
              (else #f)))))))

(define (semantics-check-exhaustiveness target-opcodes rules)
  ;; Returns (list 'ok) or (list 'err missing dups unknown).
  (let* ((rule-ops (let loop ((rs rules) (seen '()) (dups '()))
                     (if (null? rs)
                         (cons (reverse seen) (reverse dups))
                         (let ((op (caar rs)))
                           (if (memq op seen)
                               (loop (cdr rs) seen (if (memq op dups) dups (cons op dups)))
                               (loop (cdr rs) (cons op seen) dups))))))
         (seen (car rule-ops))
         (dups (cdr rule-ops))
         (missing (if (null? target-opcodes)
                      '()
                      (let mloop ((ts target-opcodes) (acc '()))
                        (if (null? ts)
                            (reverse acc)
                            (mloop (cdr ts)
                                   (if (memq (car ts) seen) acc (cons (car ts) acc)))))))
         (unknown (if (null? target-opcodes)
                      '()
                      (let uloop ((ss seen) (acc '()))
                        (if (null? ss)
                            (reverse acc)
                            (uloop (cdr ss)
                                   (if (memq (car ss) target-opcodes) acc (cons (car ss) acc))))))))
    (if (and (null? missing) (null? dups) (null? unknown))
        (list 'ok)
        (list 'err missing dups unknown))))

;;; -----------------------------------------------------------------------
;;; 3. Dual-Mode Code Derivation (Concrete Oracle & Symbolic Step)
;;; -----------------------------------------------------------------------

(define (%sem-bind-args params args)
  (let loop ((ps params) (as args) (acc '()))
    (if (or (null? ps) (null? as))
        (reverse acc)
        (loop (cdr ps) (cdr as) (cons (cons (car ps) (car as)) acc)))))

(define (%sem-rule-eval-op rules op mem-alist args)
  (let ((hit (assq op rules)))
    (if (not hit)
        (list 'err 'SEM-UNKNOWN-OP op)
        (let ((params (cadr hit))
              (body (caddr hit)))
          (%sem-eval-body body (%sem-bind-args params args) mem-alist *sem-max-depth*)))))

(define (%sem-rule-sym-step rules op mem-sym args)
  (let ((hit (assq op rules)))
    (if (not hit)
        (list 'err 'SEM-UNKNOWN-OP op)
        (let ((params (cadr hit))
              (body (caddr hit)))
          (%sem-sym-body body (%sem-bind-args params args) mem-sym *sem-max-depth*)))))

(define (%sem-sym-append a b)
  (string->symbol (string-append (symbol->string a) b)))

(define (semantics-expand-define-semantics form)
  (let ((parsed (semantics-parse-define-semantics form)))
    (if (not parsed)
        (begin
          (proof-report-error! 'SEM-MALFORMED-001 form
                               "Malformed define-semantics syntax."
                               "Expected (define-semantics name :for lang (state ...) [:exhaustive #t] [:opcodes (...)] (rule (op arg ...) => expr) ...)")
          '(begin))
        (let* ((sem-name (list-ref parsed 0))
               (exhaustive? (list-ref parsed 3))
               (target-ops (list-ref parsed 4))
               (rules (list-ref parsed 5))
               (chk (semantics-check-exhaustiveness target-ops rules)))
          (if (and exhaustive? (eq? (car chk) 'err))
              (begin
                (proof-report-error! 'SEM-EXHAUSTIVE-001 form
                                     (string-append "Non-exhaustive or invalid define-semantics: "
                                                    (symbol->string sem-name))
                                     "Add rules for every missing opcode, remove duplicate rules, and ensure all rules belong to #:opcodes.")
                '(begin))
              (let ((rules-sym (%sem-sym-append sem-name "-rules"))
                    (eval-sym (%sem-sym-append sem-name "-eval-op"))
                    (sym-sym (%sem-sym-append sem-name "-sym-step"))
                    (ops-sym (%sem-sym-append sem-name "-opcodes"))
                    (op-list (if (null? target-ops)
                                 (map (lambda (r) (car r)) rules)
                                 target-ops)))
                (list 'begin
                      (list 'define rules-sym (list 'quote rules))
                      (list 'define (list ops-sym) (list 'quote op-list))
                      (list 'define (list eval-sym 'op 'mem-alist 'args)
                            (list '%sem-rule-eval-op rules-sym 'op 'mem-alist 'args))
                      (list 'define (list sym-sym 'op 'mem-sym 'args)
                            (list '%sem-rule-sym-step rules-sym 'op 'mem-sym 'args)))))))))

;;; -----------------------------------------------------------------------
;;; 4. Pilot LIR Core Opcode Semantics (12 Core Opcodes, SSOT)
;;; -----------------------------------------------------------------------

(define *pilot-lir-core-opcodes*
  '(add sub mul and or xor shl shr eq lt load store))

(semantics-register-lang-opcodes! 'pilot-lir-core *pilot-lir-core-opcodes*)

(define *pilot-lir-core-rules*
  '((add   (a b)   (add64 a b))
    (sub   (a b)   (sub64 a b))
    (mul   (a b)   (mul64 a b))
    (and   (a b)   (and64 a b))
    (or    (a b)   (or64 a b))
    (xor   (a b)   (xor64 a b))
    (shl   (a b)   (shl64 a b))
    (shr   (a b)   (shr64 a b))
    (eq    (a b)   (eq64 a b))
    (lt    (a b)   (lt64 a b))
    (load  (addr)  (mem-load addr))
    (store (addr v) (mem-store addr v))))

(define (pilot-lir-core-eval-op op mem-alist args)
  (%sem-rule-eval-op *pilot-lir-core-rules* op mem-alist args))

(define (pilot-lir-core-sym-step op mem-sym args)
  (%sem-rule-sym-step *pilot-lir-core-rules* op mem-sym args))
