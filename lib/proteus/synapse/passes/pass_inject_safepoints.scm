;;; =======================================================================
;;; Synapse Concurrency Library: Safepoint Injection Pass
;;; Path: lib/proteus/synapse/passes/pass_inject_safepoints.scm
;;; Conforms to DSN-37 Section 7.2, 12.4 & Phase 3 Task 3.4 (Issue #640)
;;;
;;; Pluggable Compiler Pass provided by (proteus synapse):
;;; Injected after pass-synapse-fbip via
;;; (inject-synapse-safepoints-pass!).
;;;
;;; Injects deterministic reduction budget decrement & preemption polling
;;; (%synapse-safepoint-poll!) into all ASC kernel function entries,
;;; lambda prologues, and loop backedges (named-let, recursion).
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Utilities & AST Predicates
;;; -----------------------------------------------------------------------

(define (safepoint-poll-form? expr)
  (and (pair? expr)
       (or (eq? (car expr) '%synapse-safepoint-poll!)
           (eq? (car expr) '%safepoint-poll!))))

(define (make-safepoint-poll)
  '(%synapse-safepoint-poll!))

(define (safepoint-string-starts-with? str prefix)
  (let ((s-len (string-length str))
        (p-len (string-length prefix)))
    (if (< s-len p-len)
        #f
        (let loop ((i 0))
          (if (= i p-len)
              #t
              (if (char=? (string-ref str i) (string-ref prefix i))
                  (loop (+ i 1))
                  #f))))))

(define *safepoint-excluded-exact-symbols*
  '(sys-poll
    task-yield!
    yield
    current-synapse-task
    check-safepoint!
    safepoint-poll!
    task-state
    task-state-set!
    task-reductions
    task-reductions-set!
    task-replenish!
    task-target-obj
    task-id
    task-initial-budget
    task-exhaustion-count
    task-exhausted?
    budgeted-task?
    task-context?
    %synapse-safepoint-poll!
    %safepoint-poll!
    synapse-safepoint-poll!))

(define (safepoint-excluded-name? sym)
  (if (not (symbol? sym))
      #f
      (let ((str (symbol->string sym)))
        (or
          ;; All low-level %-prefixed runtime primitives are strictly excluded to prevent reentrancy cycles
          (safepoint-string-starts-with? str "%")
          (if (memq sym *safepoint-excluded-exact-symbols*) #t #f)
          (if (memq sym (car *declared-no-safepoint-names*)) #t #f)))))

(define (safepoint-no-safepoint-decl? expr)
  (and (pair? expr)
       (or (and (eq? (car expr) 'declare)
                (pair? (cdr expr))
                (let ((decl (cadr expr)))
                  (or (eq? decl 'no-safepoint)
                      (eq? decl 'no-safepoints)
                      (and (pair? decl)
                           (or (eq? (car decl) 'no-safepoint)
                               (eq? (car decl) 'no-safepoints))))))
           (eq? (car expr) 'no-safepoint)
           (eq? (car expr) 'no-safepoints)
           (eq? (car expr) '%no-safepoint))))

(define (safepoint-has-decl? expr)
  (cond
    ((safepoint-no-safepoint-decl? expr) #t)
    ((and (pair? expr) (eq? (car expr) 'begin) (pair? (cdr expr)))
     (or (safepoint-no-safepoint-decl? (cadr expr))
         (safepoint-has-decl? (cadr expr))))
    (else #f)))

(define (safepoint-strip-decl expr)
  (cond
    ((safepoint-no-safepoint-decl? expr)
     '(begin))
    ((and (pair? expr) (eq? (car expr) 'begin) (pair? (cdr expr)))
     (if (safepoint-no-safepoint-decl? (cadr expr))
         (let ((rest (cddr expr)))
           (cond
             ((null? rest) '(begin))
             ((null? (cdr rest)) (car rest))
             (else (cons 'begin rest))))
         (if (safepoint-has-decl? (cadr expr))
             (let ((stripped-first (safepoint-strip-decl (cadr expr))))
               (cons 'begin (cons stripped-first (cddr expr))))
             expr)))
    (else expr)))

(define (safepoint-body-has-decl? body-list)
  (and (pair? body-list)
       (or (safepoint-no-safepoint-decl? (car body-list))
           (safepoint-has-decl? (car body-list)))))

(define (safepoint-body-strip-decl body-list)
  (cond
    ((null? body-list) '())
    ((safepoint-no-safepoint-decl? (car body-list))
     (if (null? (cdr body-list))
         '(#t)
         (cdr body-list)))
    ((safepoint-has-decl? (car body-list))
     (cons (safepoint-strip-decl (car body-list)) (cdr body-list)))
    (else body-list)))

(define *safepoint-trivial-accessors*
  '(car cdr caar cadr cdar cddr caaar caadr cadar caddr cdaar cdadr cddar cdddr
    vector-ref string-ref bytevector-u8-ref slot-ref))

(define (safepoint-trivial-atom? expr)
  (or (symbol? expr)
      (number? expr)
      (boolean? expr)
      (string? expr)
      (null? expr)
      (and (pair? expr) (eq? (car expr) 'quote))))

(define (safepoint-trivial-leaf-expr? expr)
  (and (pair? expr)
       (let ((op (car expr))
             (args (cdr expr)))
         (and (symbol? op)
              (memq op *safepoint-trivial-accessors*)
              (not (null? args))
              (let loop ((as args))
                (cond
                  ((null? as) #t)
                  ((symbol? (car as)) (loop (cdr as)))
                  ((number? (car as)) (loop (cdr as)))
                  (else #f)))))))

(define (safepoint-trivial-body? body-list)
  (and (pair? body-list)
       (null? (cdr body-list))
       (safepoint-trivial-leaf-expr? (car body-list))))

(define (lambda-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'lambda)
       (pair? (cdr expr))))

(define (named-let-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'let)
       (pair? (cdr expr))
       (symbol? (cadr expr))
       (pair? (cddr expr))))

(define (let-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'let)
       (pair? (cdr expr))
       (not (symbol? (cadr expr)))))

(define (let*-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'let*)
       (pair? (cdr expr))))

(define (begin-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'begin)))

(define (if-form? expr)
  (and (pair? expr)
       (eq? (car expr) 'if)
       (pair? (cdr expr))
       (pair? (cddr expr))))

(define (asc-kernel-form? expr)
  (and (pair? expr)
       (eq? (car expr) '%asc-kernel)
       (pair? (cdr expr))
       (pair? (cddr expr))))

;;; -----------------------------------------------------------------------
;;; 2. Body Sequence Injection Helpers
;;; -----------------------------------------------------------------------

(define (prepend-safepoint-to-list expr-list)
  (if (null? expr-list)
      (list (make-safepoint-poll))
      (if (safepoint-poll-form? (car expr-list))
          expr-list
          (cons (make-safepoint-poll) expr-list))))

(define (wrap-with-safepoint-prologue body-expr)
  (cond
    ((safepoint-poll-form? body-expr)
     body-expr)
    ((begin-form? body-expr)
     (cons 'begin (prepend-safepoint-to-list (cdr body-expr))))
    (else
     (list 'begin (make-safepoint-poll) body-expr))))

;;; -----------------------------------------------------------------------
;;; 3. Recursive AST Traversal & Loop Backedge Injection
;;; -----------------------------------------------------------------------

(define (inject-safepoints-expr expr loop-names)
  (cond
    ((not (pair? expr))
     expr)

    ;; Quoted literals: do not touch
    ((eq? (car expr) 'quote)
     expr)

    ;; Improper / dotted pairs: cannot be function applications, leave intact
    ((not (list? expr))
     expr)

    ;; Safepoint poll already present: leave intact
    ((safepoint-poll-form? expr)
     expr)

    ;; Lambda abstraction: inject safepoint into prologue (skipping explicit no-safepoint)
    ((lambda-form? expr)
     (let* ((formals (cadr expr))
            (raw-body (cddr expr))
            (has-decl? (safepoint-body-has-decl? raw-body))
            (clean-body-list (if has-decl?
                                 (safepoint-body-strip-decl raw-body)
                                 raw-body))
            (skip? (or has-decl? (safepoint-trivial-body? clean-body-list)))
            (single-body (if (null? (cdr clean-body-list))
                             (car clean-body-list)
                             (cons 'begin clean-body-list)))
            (injected-body (if skip?
                               single-body
                               (wrap-with-safepoint-prologue single-body)))
            (trans-body (inject-safepoints-expr injected-body loop-names)))
       (list 'lambda formals trans-body)))

    ;; Named let (loop construct): inject into loop entry & track loop identifier
    ((named-let-form? expr)
     (let* ((loop-name (cadr expr))
            (bindings (caddr expr))
            (raw-body (cdddr expr))
            (has-decl? (safepoint-body-has-decl? raw-body))
            (clean-body-list (if has-decl?
                                 (safepoint-body-strip-decl raw-body)
                                 raw-body))
            (skip? (or (safepoint-excluded-name? loop-name)
                       has-decl?
                       (safepoint-trivial-body? clean-body-list)))
            (single-body (if (null? (cdr clean-body-list))
                             (car clean-body-list)
                             (cons 'begin clean-body-list)))
            (new-loop-names (if (memq loop-name loop-names)
                                loop-names
                                (cons loop-name loop-names)))
            ;; Transform bindings
            (trans-bindings
              (map (lambda (b)
                     (if (pair? b)
                         (list (car b) (inject-safepoints-expr (cadr b) loop-names))
                         b))
                   bindings))
            ;; Inject safepoint at loop entry
            (injected-body (if skip?
                               single-body
                               (wrap-with-safepoint-prologue single-body)))
            (trans-body (if skip?
                            single-body
                            (inject-safepoints-expr injected-body new-loop-names))))
       (list 'let loop-name trans-bindings trans-body)))

    ;; Standard let
    ((let-form? expr)
     (let* ((bindings (cadr expr))
            (body (cddr expr))
            (trans-bindings
              (map (lambda (b)
                     (if (pair? b)
                         (list (car b) (inject-safepoints-expr (cadr b) loop-names))
                         b))
                   bindings))
            (trans-body (map (lambda (e) (inject-safepoints-expr e loop-names)) body)))
       (cons 'let (cons trans-bindings trans-body))))

    ;; Standard let*
    ((let*-form? expr)
     (let* ((bindings (cadr expr))
            (body (cddr expr))
            (trans-bindings
              (map (lambda (b)
                     (if (pair? b)
                         (list (car b) (inject-safepoints-expr (cadr b) loop-names))
                         b))
                   bindings))
            (trans-body (map (lambda (e) (inject-safepoints-expr e loop-names)) body)))
       (cons 'let* (cons trans-bindings trans-body))))

    ;; Standard letrec / letrec*
    ((or (and (pair? expr) (eq? (car expr) 'letrec) (pair? (cdr expr)))
         (and (pair? expr) (eq? (car expr) 'letrec*) (pair? (cdr expr))))
     (let* ((op (car expr))
            (bindings (cadr expr))
            (body (cddr expr))
            (trans-bindings
              (map (lambda (b)
                     (if (and (pair? b) (pair? (cdr b)))
                         (let* ((var (car b))
                                (val (cadr b))
                                (skip-binding? (safepoint-excluded-name? var)))
                           (if (and skip-binding? (pair? val) (eq? (car val) 'lambda))
                               b
                               (list var (inject-safepoints-expr val loop-names))))
                         b))
                   bindings))
            (trans-body (map (lambda (e) (inject-safepoints-expr e loop-names)) body)))
       (cons op (cons trans-bindings trans-body))))

    ;; Begin block
    ((begin-form? expr)
     (cons 'begin (map (lambda (e) (inject-safepoints-expr e loop-names)) (cdr expr))))

    ;; If conditional
    ((if-form? expr)
     (let ((test (cadr expr))
           (conseq (caddr expr))
           (alt (if (null? (cdddr expr)) #f (cadddr expr))))
       (if alt
           (list 'if
                 (inject-safepoints-expr test loop-names)
                 (inject-safepoints-expr conseq loop-names)
                 (inject-safepoints-expr alt loop-names))
           (list 'if
                 (inject-safepoints-expr test loop-names)
                 (inject-safepoints-expr conseq loop-names)))))

    ;; Loop backedge call (e.g. (loop-name arg1 arg2))
    ((and (symbol? (car expr)) (memq (car expr) loop-names))
     ;; Explicitly wrap with (%synapse-safepoint-poll!) before the recursive loop backedge
     (let ((trans-args (map (lambda (e) (inject-safepoints-expr e loop-names)) (cdr expr))))
       (list 'begin
             (make-safepoint-poll)
             (cons (car expr) trans-args))))

    ;; General application
    (else
     (map (lambda (e) (inject-safepoints-expr e loop-names)) expr))))

;;; -----------------------------------------------------------------------
;;; 4. Form & ASC Kernel Transformation (Layer 1 & Layer 2)
;;; -----------------------------------------------------------------------

(define (inject-safepoints-kernel kernel-node)
  (if (not (asc-kernel-form? kernel-node))
      kernel-node
      (let* ((header (cadr kernel-node))
             (raw-bodies (cddr kernel-node))
             (body (if (null? (cdr raw-bodies))
                       (car raw-bodies)
                       (cons 'begin raw-bodies)))
             ;; Wrap kernel prologue
             (prologue-wrapped (wrap-with-safepoint-prologue body))
             ;; Traverse and inject loop backedges
             (trans-body (inject-safepoints-expr prologue-wrapped '())))
        (list '%asc-kernel header trans-body))))

(define (inject-safepoints-named-expr name expr loop-names)
  (cond
    ;; (define name (begin (declare (no-safepoints)) value)): leave value untouched
    ((and (pair? expr) (eq? (car expr) 'begin) (pair? (cdr expr))
          (safepoint-no-safepoint-decl? (cadr expr)))
     (let ((rest (cddr expr)))
       (cond ((null? rest) #t)
             ((null? (cdr rest)) (car rest))
             (else (cons 'begin rest)))))
    ((and (lambda-form? expr) (safepoint-excluded-name? name))
     ;; Excluded by name (e.g. %-prefix or *safepoint-excluded-exact-symbols*):
     ;; Do not inject safepoint into prologue, but strip declarations and traverse body.
     (let* ((formals (cadr expr))
            (raw-body (cddr expr))
            (has-decl? (safepoint-body-has-decl? raw-body))
            (clean-body-list (if has-decl?
                                 (safepoint-body-strip-decl raw-body)
                                 raw-body))
            (single-body (if (null? (cdr clean-body-list))
                             (car clean-body-list)
                             (cons 'begin clean-body-list))))
       ;; Body is intentionally NOT traversed: nested lambdas (e.g. from case-lambda)
       ;; of excluded runtime primitives must not receive safepoints (reentrancy).
       (list 'lambda formals single-body)))
    ((safepoint-excluded-name? name)
     expr)
    (else
     (inject-safepoints-expr expr loop-names))))

(define (inject-safepoints-form form)
  (cond
    ((not (pair? form))
     form)
    ;; Quoted forms: leave intact
    ((eq? (car form) 'quote)
     form)
    ;; Improper / dotted pairs: cannot be top-level forms, leave intact
    ((not (list? form))
     form)
    ;; %program wrapper from Pass 025: (%program defs-list body-expr)
    ((and (eq? (car form) '%program)
          (pair? (cdr form))
          (pair? (cddr form)))
     (let* ((defs (cadr form))
            (body-expr (caddr form))
            (trans-defs (map inject-safepoints-form defs))
            (trans-body (inject-safepoints-expr body-expr '())))
       (list '%program trans-defs trans-body)))
    ;; ASC Kernel block: preserve %asc-kernel wrapper
    ((asc-kernel-form? form)
     (inject-safepoints-kernel form))
    ;; define procedure: (define (name . formals) body ...)
    ((and (eq? (car form) 'define)
          (pair? (cdr form))
          (pair? (cadr form)))
     (let* ((sig (cadr form))
            (proc-name (car sig))
            (raw-body (cddr form))
            (has-decl? (safepoint-body-has-decl? raw-body))
            (clean-body (if has-decl?
                            (safepoint-body-strip-decl raw-body)
                            raw-body))
            (skip? (or (safepoint-excluded-name? proc-name)
                       (safepoint-trivial-body? clean-body)
                       has-decl?))
            (injected-body (if skip?
                               clean-body
                               (prepend-safepoint-to-list clean-body)))
            (trans-body (if skip?
                            clean-body
                            (map (lambda (e) (inject-safepoints-expr e '())) injected-body))))
       (cons 'define (cons sig trans-body))))
    ;; define variable: (define name expr)
    ((and (eq? (car form) 'define)
          (pair? (cdr form))
          (symbol? (cadr form))
          (pair? (cddr form)))
     (let* ((name (cadr form))
            (val-expr (caddr form))
            (trans-val (inject-safepoints-named-expr name val-expr '())))
       (list 'define name trans-val)))
    ;; begin block: (begin form ...)
    ((begin-form? form)
     (cons 'begin (map inject-safepoints-form (cdr form))))
    ;; Generic R7RS expressions (let, named-let, lambda, calls, etc.)
    (else
     (inject-safepoints-expr form '()))))

;;; -----------------------------------------------------------------------
;;; 4b. Fail-Closed Concurrency Detection & Auto-Elision (Issue #1373)
;;; -----------------------------------------------------------------------

(define *safepoint-concurrency-symbols*
  '(%synapse-safepoint-poll!
    synapse-safepoint-poll!
    %safepoint-poll!
    %get-safepoint-flag-ptr
    %sys-set-safepoint-flag!
    set-safepoint-flag!
    proteus_safepoint_flag
    proteus_set_safepoint_flag
    %sys-thread-spawn
    thread-spawn
    proteus_thread_spawn
    make-thread
    thread-start!
    synapse-spawn
    synapse-run
    synapse-scheduler-run
    scheduler-start
    %sys-init-worker-tls
    %init-worker-tls
    proteus_init_worker_tls
    proteus_context_switch
    make-budgeted-task
    with-synapse-task-boundary
    task-handle-termination!
    http-serve-concurrent
    http-serve-concurrent-workers
    tcp-serve-concurrent
    tcp-serve-concurrent-workers
    run-http-concurrent-cli
    pthread_create
    %asc-kernel))

(define *safepoint-concurrency-extern-strings*
  '("proteus_thread_spawn"
    "proteus_init_worker_tls"
    "proteus_set_safepoint_flag"
    "proteus_safepoint_flag"
    "proteus_context_switch"
    "pthread_create"))

(define (safepoint-str-in-list? s lst)
  (cond
    ((null? lst) #f)
    ((string=? s (car lst)) #t)
    (else (safepoint-str-in-list? s (cdr lst)))))

(define (safepoint-ir-uses-concurrency? ir)
  (cond
    ((symbol? ir)
     (if (memq ir *safepoint-concurrency-symbols*) #t #f))
    ((not (pair? ir))
     #f)
    ((eq? (car ir) 'quote)
     #f)
    ((and (symbol? (car ir))
          (memq (car ir) '(foreign-call %extern extern %raw-asm)))
     (let loop ((args (cdr ir)))
       (cond
         ((null? args) #f)
         ((and (string? (car args))
               (safepoint-str-in-list? (car args) *safepoint-concurrency-extern-strings*))
          #t)
         ((and (symbol? (car args))
               (memq (car args) *safepoint-concurrency-symbols*))
          #t)
         (else (loop (cdr args))))))
    (else
     (let loop ((cur ir))
       (cond
         ((null? cur) #f)
         ((not (pair? cur))
          (safepoint-ir-uses-concurrency? cur))
         ((safepoint-ir-uses-concurrency? (car cur))
          #t)
         (else (loop (cdr cur))))))))

(define (safepoint-strip-decls-expr expr)
  (cond
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((not (list? expr)) expr)
    ((safepoint-no-safepoint-decl? expr) '(begin))
    ((lambda-form? expr)
     (let* ((formals (cadr expr))
            (raw-body (cddr expr))
            (clean-body (if (safepoint-body-has-decl? raw-body)
                            (safepoint-body-strip-decl raw-body)
                            raw-body))
            (trans-body (map safepoint-strip-decls-expr clean-body)))
       (cons 'lambda (cons formals trans-body))))
    ((named-let-form? expr)
     (let* ((loop-name (cadr expr))
            (bindings (caddr expr))
            (raw-body (cdddr expr))
            (clean-body (if (safepoint-body-has-decl? raw-body)
                            (safepoint-body-strip-decl raw-body)
                            raw-body))
            (trans-bindings
              (map (lambda (b)
                     (if (and (pair? b) (pair? (cdr b)))
                         (list (car b) (safepoint-strip-decls-expr (cadr b)))
                         b))
                   bindings))
            (trans-body (map safepoint-strip-decls-expr clean-body)))
       (cons 'let (cons loop-name (cons trans-bindings trans-body)))))
    ((and (eq? (car expr) 'define) (pair? (cdr expr)) (pair? (cadr expr)))
     (let* ((sig (cadr expr))
            (raw-body (cddr expr))
            (clean-body (if (safepoint-body-has-decl? raw-body)
                            (safepoint-body-strip-decl raw-body)
                            raw-body))
            (trans-body (map safepoint-strip-decls-expr clean-body)))
       (cons 'define (cons sig trans-body))))
    ((and (eq? (car expr) 'define) (pair? (cdr expr)) (symbol? (cadr expr)) (pair? (cddr expr)))
     (let* ((name (cadr expr))
            (val (caddr expr))
            (clean-val (if (and (pair? val) (eq? (car val) 'begin) (pair? (cdr val))
                                (safepoint-no-safepoint-decl? (cadr val)))
                           (let ((rest (cddr val)))
                             (cond ((null? rest) #t)
                                   ((null? (cdr rest)) (car rest))
                                   (else (cons 'begin rest))))
                           val)))
       (list 'define name (safepoint-strip-decls-expr clean-val))))
    (else
     (map safepoint-strip-decls-expr expr))))

(define (safepoint-strip-decls-only ir)
  (cond
    ((and (pair? ir) (eq? (car ir) '%program) (pair? (cdr ir)) (pair? (cddr ir)))
     (list '%program
           (map safepoint-strip-decls-expr (cadr ir))
           (safepoint-strip-decls-expr (caddr ir))))
    ((and (list? ir) (pair? ir) (pair? (car ir))
          (or (eq? (caar ir) 'define)
              (eq? (caar ir) '%asc-kernel)
              (eq? (caar ir) 'module)))
     (map safepoint-strip-decls-expr ir))
    (else
     (safepoint-strip-decls-expr ir))))

(define (inject-safepoints-pass-core ir)
  (cond
    ((and (pair? ir) (eq? (car ir) '%program))
     (inject-safepoints-form ir))
    ((and (list? ir) (pair? ir) (pair? (car ir))
          (or (eq? (caar ir) 'define)
              (eq? (caar ir) '%asc-kernel)
              (eq? (caar ir) 'module)))
     (map inject-safepoints-form ir))
    (else
     (inject-safepoints-form ir))))

(define (resolve-safepoint-mode-for-ir ir)
  (let ((req-mode (safepoint-mode)))
    (cond
      ((eq? req-mode 'off) 'off)
      ((eq? req-mode 'flag) 'flag)
      ((eq? req-mode 'budget) 'budget)
      (else
       ;; 'auto: Fail-Closed
       (if (or (module-mode?)
               (safepoint-fail-closed-forced?)
               (safepoint-ir-uses-concurrency? ir))
           'flag
           'off)))))

(define (inject-safepoints-pass ir)
  (if (not (safepoint-auto-resolve-active?))
      (inject-safepoints-pass-core ir)
      (let ((eff-mode (resolve-safepoint-mode-for-ir ir)))
        (set-resolved-safepoint-mode! eff-mode)
        (if (eq? eff-mode 'off)
            (safepoint-strip-decls-only ir)
            (inject-safepoints-pass-core ir)))))

;;; -----------------------------------------------------------------------
;;; 5. Pluggable Pass Injection & Registration API
;;; -----------------------------------------------------------------------

(define (synapse-safepoint-prerequisites)
  (cond
    ((pass-registered? 'pass-synapse-inline-hotpath) '(pass-synapse-inline-hotpath))
    ((pass-registered? 'pass-synapse-fbip) '(pass-synapse-fbip))
    ((pass-registered? 'pass-040-analysis) '(pass-040-analysis))
    ((pass-registered? 'pass-035-scope-resolve) '(pass-035-scope-resolve))
    (else '(pass-030-desugar))))

(define (synapse-inject-safepoints-descriptor)
  (make-pass-descriptor
    'pass-synapse-inject-safepoints
    "Synapse Reduction Safepoint Injection Pass"
    'frontend
    0
    inject-safepoints-pass
    #f
    'L_core
    'L_core
    (synapse-safepoint-prerequisites)
    #t))

(define (inject-synapse-safepoints-pass!)
  ;; Canonical order: fbip -> inline-hotpath (Issue #682) -> inject-safepoints.
  ;; When Synapse passes are absent, inject into standard frontend Core phase.
  (cond
    ((pass-registered? 'pass-synapse-inline-hotpath)
     (inject-pass-after! 'pass-synapse-inline-hotpath (synapse-inject-safepoints-descriptor)))
    ((pass-registered? 'pass-synapse-fbip)
     (inject-pass-after! 'pass-synapse-fbip (synapse-inject-safepoints-descriptor)))
    ((pass-registered? 'pass-040-analysis)
     (inject-pass-after! 'pass-040-analysis (synapse-inject-safepoints-descriptor)))
    ((pass-registered? 'pass-035-scope-resolve)
     (inject-pass-after! 'pass-035-scope-resolve (synapse-inject-safepoints-descriptor)))
    (else
     (inject-pass-after! 'pass-030-desugar (synapse-inject-safepoints-descriptor)))))

(define (remove-synapse-safepoints-pass!)
  (unregister-pass-registry-init-hook! inject-synapse-safepoints-pass!)
  (remove-injected-pass! 'pass-synapse-inject-safepoints))

;; Automatically register hook for pipeline reinitialization
(register-pass-registry-init-hook! inject-synapse-safepoints-pass!)

;; If registry is already initialized with Core passes, inject immediately
(if (pass-registered? 'pass-030-desugar)
    (inject-synapse-safepoints-pass!))


