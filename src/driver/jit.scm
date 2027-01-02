;;; =======================================================================
;;; MLisp Standalone Native JIT Binary Driver: proteus (proteus_jit.scm)
;;; Conforms to DSN-34 & Issue #511
;;;
;;; 100% Pure Scheme Standalone JIT-Embedded Scheme VM:
;;; - Proteus S-expression Reader (standard input reader)
;;; - MLisp Auto-Instrumentation (zero-invasive loop detection & jit-merge-point injection)
;;; - Endogenous Meta-Tracing JIT (tracer, PE optimizer, LIR bridge, JIT buffer)
;;; - Complete Scheme Evaluator supporting named let, recursive define, environments, and primitives
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Standard Pure Scheme Helpers
;;; -----------------------------------------------------------------------

(define (display-string s) (display s))
;; NOTE: Standard equal?, list?, list-ref, cddddr, caadr, cdadr are provided by lib/*.scm.
(define (equal? a b) (%eval-equal? a b))

;;; -----------------------------------------------------------------------
;;; 2. MLisp Meta-Tracer (Boxed Mutable Cells for AOT)
;;; -----------------------------------------------------------------------
;;; Tracer states: 0 = IDLE, 1 = RECORDING, 2 = COMPILED

(define *tracer-hot-threshold* (cons 3 '()))
(define *tracer-state* (cons 0 '()))
(define *loop-counters* (cons '() '()))
(define *current-recording-pc* (cons #f '()))
(define *current-trace-buffer* (cons '() '()))
(define *compiled-traces* (cons '() '()))

(define (tracer-reset!)
  (set-car! *tracer-state* 0)
  (set-car! *loop-counters* '())
  (set-car! *current-recording-pc* #f)
  (set-car! *current-trace-buffer* '())
  (set-car! *compiled-traces* '()))

(define (set-hot-threshold! n)
  (set-car! *tracer-hot-threshold* n))

(define (get-loop-count pc)
  (let ((entry (assq pc (car *loop-counters*))))
    (if entry (cdr entry) 0)))

(define (inc-loop-count! pc)
  (let ((entry (assq pc (car *loop-counters*))))
    (if entry
        (begin
          (set-cdr! entry (+ (cdr entry) 1))
          (cdr entry))
        (begin
          (set-car! *loop-counters* (cons (cons pc 1) (car *loop-counters*)))
          1))))

(define *jit-max-trace-length* 1000)
(define *jit-max-guard-count* 256)

(define (trace-record! op dst a1 a2)
  (if (= (car *tracer-state*) 1)
      (if (>= (length (car *current-trace-buffer*)) *jit-max-trace-length*)
          (begin
            (tracer-reset!)
            #f)
          (let ((inst (if (null? a2)
                          (if (null? a1)
                              (list op dst)
                              (list op dst a1))
                          (list op dst a1 a2))))
            (set-car! *current-trace-buffer* (cons inst (car *current-trace-buffer*)))))))

(define (trace-guard! cond-type var expected fail-k)
  (if (= (car *tracer-state*) 1)
      (let ((guard-count
             (let loop ((buf (car *current-trace-buffer*)) (c 0))
               (cond
                 ((null? buf) c)
                 ((and (pair? (car buf)) (eq? (caar buf) '%guard))
                  (loop (cdr buf) (+ c 1)))
                 (else (loop (cdr buf) c))))))
        (if (>= guard-count *jit-max-guard-count*)
            (begin
              (tracer-reset!)
              #f)
            (let ((inst (list '%guard cond-type var expected fail-k)))
              (set-car! *current-trace-buffer* (cons inst (car *current-trace-buffer*))))))))

(define (start-recording! pc)
  (set-car! *tracer-state* 1)
  (set-car! *current-recording-pc* pc)
  (set-car! *current-trace-buffer* (list (list '%trace-loop-entry pc))))

(define (finish-recording! pc)
  (let* ((insts (reverse (cons (list '%trace-loop-jump pc) (car *current-trace-buffer*))))
         (trace (list '%trace-loop
                      (list '%pc pc)
                      (list '%body insts))))
    (set-car! *compiled-traces* (cons (cons pc trace) (car *compiled-traces*)))
    (set-car! *tracer-state* 2)
    (set-car! *current-recording-pc* #f)
    (set-car! *current-trace-buffer* '())
    trace))

(define (lookup-compiled-trace pc)
  (let ((entry (assq pc (car *compiled-traces*))))
    (if entry (cdr entry) #f)))

;;; -----------------------------------------------------------------------
;;; 3. MLisp Pure Scheme Trace Optimizations (PE + Virtuals)
;;; -----------------------------------------------------------------------

(define (constant? x)
  (or (number? x) (boolean? x) (string? x)))

(define (pe-eval-op op v1 v2)
  (case op
    ((%add) (if (and (number? v1) (number? v2)) (+ v1 v2) #f))
    ((%sub) (if (and (number? v1) (number? v2)) (- v1 v2) #f))
    ((%mul) (if (and (number? v1) (number? v2)) (* v1 v2) #f))
    (else #f)))

(define (pe-find-known var env)
  (let ((entry (assq var env)))
    (if entry (cdr entry) #f)))

(define (pe-find-type var tenv)
  (cond
    ((number? var) 'fixnum)
    ((symbol? var)
     (let ((entry (assq var tenv)))
       (if entry (cdr entry) #f)))
    (else #f)))

(define (optimize-pe-pure trace)
  (let* ((body (cadr (caddr trace)))
         (opt-body
          (let loop ((insts body) (known '()) (tenv '()) (acc '()))
            (if (null? insts)
                (reverse acc)
                (let* ((inst (car insts))
                       (op (car inst)))
                   (case op
                    ((%mov)
                     (let* ((dst (cadr inst))
                            (src (caddr inst))
                            (k-src (if (constant? src) src (pe-find-known src known)))
                            (t-src (if k-src (pe-find-type k-src tenv) (pe-find-type src tenv)))
                            (new-tenv (if t-src
                                          (cons (cons dst t-src) (filter (lambda (e) (not (eq? (car e) dst))) tenv))
                                          (filter (lambda (e) (not (eq? (car e) dst))) tenv))))
                       (if k-src
                           (loop (cdr insts)
                                 (cons (cons dst k-src) (filter (lambda (e) (not (eq? (car e) dst))) known))
                                 new-tenv
                                 (cons (list '%mov dst k-src) acc))
                           (loop (cdr insts)
                                 (filter (lambda (e) (not (eq? (car e) dst))) known)
                                 new-tenv
                                 (cons inst acc)))))

                    ((%add %sub %mul)
                     (let* ((dst (cadr inst))
                            (a1 (caddr inst))
                            (a2 (cadddr inst))
                            (v1 (if (constant? a1) a1 (pe-find-known a1 known)))
                            (v2 (if (constant? a2) a2 (pe-find-known a2 known)))
                            (t1 (or (if v1 (pe-find-type v1 tenv) #f) (pe-find-type a1 tenv)))
                            (t2 (or (if v2 (pe-find-type v2 tenv) #f) (pe-find-type a2 tenv)))
                            (res (if (and v1 v2) (pe-eval-op op v1 v2) #f))
                            (is-fixnum (or (number? res)
                                           (and (or (number? a1) (eq? t1 'fixnum))
                                                (or (number? a2) (eq? t2 'fixnum)))))
                            (new-tenv (if is-fixnum
                                          (cons (cons dst 'fixnum) (filter (lambda (e) (not (eq? (car e) dst))) tenv))
                                          (filter (lambda (e) (not (eq? (car e) dst))) tenv))))
                       (if res
                           (loop (cdr insts)
                                 (cons (cons dst res) (filter (lambda (e) (not (eq? (car e) dst))) known))
                                 new-tenv
                                 (cons (list '%mov dst res) acc))
                           (loop (cdr insts)
                                 (filter (lambda (e) (not (eq? (car e) dst))) known)
                                 new-tenv
                                 (cons inst acc)))))

                    ((%guard)
                     (let* ((cond-type (cadr inst))
                            (arg1 (caddr inst))
                            (v1 (if (symbol? arg1) (pe-find-known arg1 known) arg1))
                            (t1 (pe-find-type (if v1 v1 arg1) tenv)))
                       (cond
                         ;; Type guard elimination (Issue #520)
                         ((memq cond-type '(type-fixnum fixnum-check))
                          (if (or (number? arg1) (number? v1) (eq? t1 'fixnum))
                              ;; Statically guaranteed to be fixnum -> ELIMINATE guard!
                              (loop (cdr insts) known (if (symbol? arg1) (cons (cons arg1 'fixnum) tenv) tenv) acc)
                              ;; First-time guard: keep guard, bind type for future instructions
                              (loop (cdr insts) known (if (symbol? arg1) (cons (cons arg1 'fixnum) tenv) tenv) (cons inst acc))))
                         (else
                          (loop (cdr insts) known tenv (cons inst acc))))))

                    (else
                     (loop (cdr insts) known tenv (cons inst acc)))))))))
    (list '%trace-loop (cadr trace) (list '%body opt-body))))

(define (optimize-virtuals-pure trace)
  (let* ((body (cadr (caddr trace)))
         (writes
          (let loop ((insts body) (acc '()))
            (if (null? insts)
                acc
                (let ((op (caar insts)))
                  (if (or (eq? op '%mov) (eq? op '%add) (eq? op '%sub) (eq? op '%mul))
                      (loop (cdr insts) (cons (cadar insts) acc))
                      (loop (cdr insts) acc))))))
         (reads
          (let loop ((insts body) (acc '()))
            (if (null? insts)
                acc
                (let* ((inst (car insts))
                       (op (car inst)))
                  (case op
                    ((%mov)
                     (let ((src (caddr inst)))
                       (loop (cdr insts) (if (symbol? src) (cons src acc) acc))))
                    ((%add %sub %mul)
                     (let ((a1 (caddr inst)) (a2 (cadddr inst)))
                       (loop (cdr insts)
                             (let ((ac1 (if (symbol? a1) (cons a1 acc) acc)))
                               (if (symbol? a2) (cons a2 ac1) ac1)))))
                    ((%guard)
                     (let ((v (caddr inst)))
                       (loop (cdr insts) (if (symbol? v) (cons v acc) acc))))
                    (else (loop (cdr insts) acc)))))))
         (dead-writes
          (filter (lambda (w) (not (memq w reads))) writes))
         (opt-body
          (filter (lambda (inst)
                    (let ((op (car inst)))
                      (if (or (eq? op '%mov) (eq? op '%add) (eq? op '%sub) (eq? op '%mul))
                          (not (memq (cadr inst) dead-writes))
                          #t)))
                  body)))
    (list '%trace-loop (cadr trace) (list '%body opt-body))))

(define (optimize-trace-full trace)
  (let* ((t1 (optimize-pe-pure trace))
         (t2 (optimize-virtuals-pure t1)))
    t2))

;;; -----------------------------------------------------------------------
;;; 4. MLisp Pure Scheme Bridge: Trace to Proteus Canonical Pass 6 LIR
;;; -----------------------------------------------------------------------

(define (trace-inst->lir inst)
  (let ((op (car inst)))
    (case op
      ((%trace-loop-entry)
       (list (list 'label (string-append "trace_loop_" (if (symbol? (cadr inst)) (symbol->string (cadr inst)) (number->string (cadr inst)))))))

      ((%trace-loop-jump)
       (list (list 'jmp (string-append "trace_loop_" (if (symbol? (cadr inst)) (symbol->string (cadr inst)) (number->string (cadr inst)))))))

      ((%mov)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (list (list 'mov (list 'reg dst) (if (number? src) (list 'imm src) (list 'reg src))))))

      ((%add)
       (let ((dst (cadr inst)) (a1 (caddr inst)) (a2 (cadddr inst)))
         (list (list 'mov (list 'reg dst) (if (number? a1) (list 'imm a1) (list 'reg a1)))
               (list 'add (list 'reg dst) (if (number? a2) (list 'imm a2) (list 'reg a2))))))

      ((%sub)
       (let ((dst (cadr inst)) (a1 (caddr inst)) (a2 (cadddr inst)))
         (list (list 'mov (list 'reg dst) (if (number? a1) (list 'imm a1) (list 'reg a1)))
               (list 'sub (list 'reg dst) (if (number? a2) (list 'imm a2) (list 'reg a2))))))

      ((%guard)
       (let ((cond-type (cadr inst)) (var (caddr inst)) (fail-k (list-ref inst 4)))
         (list (list 'cmp (list 'reg var) (list 'imm 0))
               (list 'jne (string-append "bailout_" (if (symbol? fail-k) (symbol->string fail-k) (number->string fail-k)))))))

      (else '()))))

(define (trace->lir-program trace)
  (let* ((pc (cadr (cadr trace)))
         (body (cadr (caddr trace)))
         (lir-insts
          (let loop ((insts body) (acc '()))
            (if (null? insts)
                (reverse acc)
                (let ((lowered (trace-inst->lir (car insts))))
                  (loop (cdr insts) (append (reverse lowered) acc)))))))
    (list 'lir-module
          (list 'entry (string-append "jit_loop_" (if (symbol? pc) (symbol->string pc) (number->string pc))))
          (list 'instructions lir-insts))))

;;; -----------------------------------------------------------------------
;;; 5. MLisp JIT Execution Buffer & Dispatch
;;; -----------------------------------------------------------------------

(define *jit-buffer-table* (cons '() '()))
(define *jit-stats-executed* (cons 0 '()))
(define *jit-stats-bailouts* (cons 0 '()))

(define (jit-runtime-reset!)
  (set-car! *jit-buffer-table* '())
  (set-car! *jit-stats-executed* 0)
  (set-car! *jit-stats-bailouts* 0))

(define (make-jit-buffer pc lir-prog)
  (let ((pc-str (if (symbol? pc) (symbol->string pc) (number->string pc))))
    (list 'jit-buffer
          (cons 'pc pc)
          (cons 'status 'WRITABLE)
          (cons 'lir-prog lir-prog)
          (cons 'entry-point (string-append "jit_entry_" pc-str)))))

(define (jit-buffer-make-executable! buf)
  (let ((status-entry (assq 'status (cdr buf))))
    (if status-entry
        (set-cdr! status-entry 'EXECUTABLE))))

(define (install-jit-code! pc lir-prog)
  (let ((buf (make-jit-buffer pc lir-prog)))
    (jit-buffer-make-executable! buf)
    (set-car! *jit-buffer-table* (cons (cons pc buf) (car *jit-buffer-table*)))
    buf))

(define (lookup-jit-buffer pc)
  (let ((entry (assq pc (car *jit-buffer-table*))))
    (if entry (cdr entry) #f)))

(define (dispatch-jit-loop pc initial-state)
  (let ((buf (lookup-jit-buffer pc)))
    (if (not buf)
        #f
        (begin
          (set-car! *jit-stats-executed* (+ (car *jit-stats-executed*) 1))
          (list 'jit-executed pc initial-state)))))

;;; -----------------------------------------------------------------------
;;; 6. MLisp Auto-Instrumentation (Zero-Invasive)
;;; -----------------------------------------------------------------------

(define *auto-loop-counter* (cons 0 '()))

(define (reset-auto-loop-counter!)
  (set-car! *auto-loop-counter* 0))

(define (next-auto-loop-tag prefix)
  (let* ((cnt (car *auto-loop-counter*))
         (tag (string->symbol (string-append (symbol->string prefix)
                                             "_"
                                             (number->string cnt)))))
    (set-car! *auto-loop-counter* (+ cnt 1))
    tag))

(define (already-instrumented? body)
  (and (pair? body)
       (pair? (car body))
       (eq? (caar body) 'jit-merge-point)))

(define (last-element ls)
  (if (null? (cdr ls))
      (car ls)
      (last-element (cdr ls))))

(define (tail-calls? expr target-name)
  (cond
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((eq? (car expr) target-name) #t)
    ((eq? (car expr) 'if)
     (let ((then-part (caddr expr))
           (else-part (if (pair? (cdddr expr)) (cadddr expr) #f)))
       (or (tail-calls? then-part target-name)
           (and else-part (tail-calls? else-part target-name)))))
    ((eq? (car expr) 'if-anf)
     (let ((then-part (caddr expr))
           (else-part (if (pair? (cdddr expr)) (cadddr expr) #f)))
       (or (tail-calls? then-part target-name)
           (and else-part (tail-calls? else-part target-name)))))
    ((eq? (car expr) 'call-anf)
     (and (pair? (cdr expr)) (eq? (cadr expr) target-name)))
    ((eq? (car expr) 'begin)
     (let ((forms (cdr expr)))
       (and (pair? forms)
            (tail-calls? (last-element forms) target-name))))
    ((eq? (car expr) 'cond)
     (let loop ((clauses (cdr expr)))
       (if (null? clauses)
           #f
           (let ((clause (car clauses)))
             (or (and (pair? (cdr clause))
                      (tail-calls? (last-element (cdr clause)) target-name))
                 (loop (cdr clauses)))))))
    ((memq (car expr) '(let let* letrec let-anf let-call))
     (if (and (eq? (car expr) 'let)
              (pair? (cdr expr))
              (symbol? (cadr expr)))
         (let ((body (cdddr expr)))
           (and (pair? body)
                (tail-calls? (last-element body) target-name)))
         (let ((body (cddr expr)))
           (and (pair? body)
                (tail-calls? (last-element body) target-name)))))
    (else #f)))

(define (jit-extract-binding-vars bindings)
  (if (null? bindings)
      '()
      (let ((b (car bindings)))
        (cons (if (pair? b) (car b) b)
              (jit-extract-binding-vars (cdr bindings))))))

(define (auto-instrument-form form)
  (cond
    ((not (pair? form)) form)
    ((eq? (car form) 'quote) form)

    ;; Named let
    ((and (eq? (car form) 'let)
          (pair? (cdr form))
          (symbol? (cadr form))
          (pair? (cddr form))
          (list? (caddr form)))
     (let* ((loop-name (cadr form))
            (raw-bindings (caddr form))
            (raw-body (cdddr form))
            (vars (jit-extract-binding-vars raw-bindings))
            (inst-bindings
             (map (lambda (b)
                    (if (and (pair? b) (pair? (cdr b)))
                        (list (car b) (auto-instrument-form (cadr b)))
                        b))
                  raw-bindings))
            (inst-body (map (lambda (e) (auto-instrument-form e)) raw-body)))
       (if (already-instrumented? inst-body)
           (cons 'let (cons loop-name (cons inst-bindings inst-body)))
           (let* ((tag (next-auto-loop-tag loop-name))
                  (jmp (list 'jit-merge-point (list 'quote tag) (cons 'list vars))))
             (cons 'let (cons loop-name (cons inst-bindings (cons jmp inst-body))))))))

    ;; Standard let / let* / letrec
    ((memq (car form) '(let let* letrec))
     (let* ((op (car form))
            (raw-bindings (cadr form))
            (raw-body (cddr form))
            (inst-bindings
             (map (lambda (b)
                    (if (and (pair? b) (pair? (cdr b)))
                        (list (car b) (auto-instrument-form (cadr b)))
                        b))
                  raw-bindings))
            (inst-body (map (lambda (e) (auto-instrument-form e)) raw-body)))
       (cons op (cons inst-bindings inst-body))))

    ;; Tail-recursive define
    ((and (eq? (car form) 'define)
          (pair? (cdr form))
          (pair? (cadr form))
          (symbol? (caadr form)))
     (let* ((func-name (caadr form))
            (params (cdadr form))
            (raw-body (cddr form))
            (inst-body (map (lambda (e) (auto-instrument-form e)) raw-body))
            (is-tail-rec? (tail-calls? (if (= (length raw-body) 1)
                                           (car raw-body)
                                           (cons 'begin raw-body))
                                       func-name)))
       (if (and is-tail-rec? (not (already-instrumented? inst-body)))
           (let* ((head (cons func-name params))
                  (jmp (list 'jit-merge-point (list 'quote func-name) (cons 'list params))))
             (cons 'define (cons head (cons jmp inst-body))))
           (cons 'define (cons (cons func-name params) inst-body)))))

    ;; lambda
    ((eq? (car form) 'lambda)
     (let ((params (cadr form))
           (body (cddr form)))
       (cons 'lambda (cons params (map (lambda (e) (auto-instrument-form e)) body)))))

    ;; if
    ((eq? (car form) 'if)
     (let ((test (auto-instrument-form (cadr form)))
           (then (auto-instrument-form (caddr form)))
           (else (if (pair? (cdddr form))
                     (list (auto-instrument-form (cadddr form)))
                     '())))
       (if (null? else)
           (list 'if test then)
           (list 'if test then (car else)))))

    ;; cond
    ((eq? (car form) 'cond)
     (let ((clauses
            (map (lambda (cl)
                   (cons (auto-instrument-form (car cl))
                         (map (lambda (e) (auto-instrument-form e)) (cdr cl))))
                 (cdr form))))
       (cons 'cond clauses)))

    ;; begin
    ((eq? (car form) 'begin)
     (cons 'begin (map (lambda (e) (auto-instrument-form e)) (cdr form))))

    ;; set!
    ((eq? (car form) 'set!)
     (list 'set! (cadr form) (auto-instrument-form (caddr form))))

    (else
     (map (lambda (e) (auto-instrument-form e)) form))))

(define (auto-instrument-forms forms)
  (map (lambda (f) (auto-instrument-form f)) forms))

;;; -----------------------------------------------------------------------
;;; 7. JIT Merge Point Hook & Core ANF SSOT Integration (#1027 — mini-eval retired)
;;; -----------------------------------------------------------------------

(define *jit-quiet-mode* (cons #t '()))

(define (jit-merge-point-hook tag state-vals)
  (let ((compiled (lookup-compiled-trace tag)))
    (if compiled
        (dispatch-jit-loop tag state-vals)
        (let ((cnt (inc-loop-count! tag)))
          (if (>= cnt (car *tracer-hot-threshold*))
              (cond
                ((= (car *tracer-state*) 0)
                 (if (not (car *jit-quiet-mode*))
                     (let ((ep (current-error-port)))
                       (display "[JIT] Hot loop detected! Recording trace: " ep)
                       (display tag ep)
                       (newline ep)
                       (flush-output-port ep)))
                 (start-recording! tag))

                ((and (= (car *tracer-state*) 1)
                      (eq? (car *current-recording-pc*) tag))
                 (let* ((raw-trace (finish-recording! tag))
                        (opt-trace (optimize-trace-full raw-trace))
                        (lir-prog (trace->lir-program opt-trace)))
                   (install-jit-code! tag lir-prog)
                   (if (not (car *jit-quiet-mode*))
                       (let ((ep (current-error-port)))
                         (display "[JIT] Compiled and installed native trace for loop: " ep)
                         (display tag ep)
                         (newline ep)
                         (flush-output-port ep)))
                   (dispatch-jit-loop tag state-vals))))
              #f)))))

(define (jit-core-anf-trace-hook event a1 a2 a3)
  (cond
    ((eq? event 'merge-point)
     (jit-merge-point-hook a1 a2))
    ((eq? event 'guard-type)
     (trace-guard! 'type-check a1 a2 a3))
    ((eq? event 'prim-op)
     (if (= (car *tracer-state*) 1)
         (cond
           ((and (memq a1 '(+ fx+)) (= (length a2) 2))
            (trace-record! '%add 'res (car a2) (cadr a2)))
           ((and (memq a1 '(- fx-)) (= (length a2) 2))
            (trace-record! '%sub 'res (car a2) (cadr a2)))
           ((and (memq a1 '(* fx*)) (= (length a2) 2))
            (trace-record! '%mul 'res (car a2) (cadr a2)))
           ((and (eq? a1 '<) (= (length a2) 2))
            (trace-guard! 'cmp-lt (car a2) (cadr a2) 'exit-guard))
           ((and (eq? a1 '<=) (= (length a2) 2))
            (trace-guard! 'cmp-le (car a2) (cadr a2) 'exit-guard))
           ((and (eq? a1 '>) (= (length a2) 2))
            (trace-guard! 'cmp-gt (car a2) (cadr a2) 'exit-guard))
           ((and (eq? a1 '>=) (= (length a2) 2))
            (trace-guard! 'cmp-ge (car a2) (cadr a2) 'exit-guard))
           ((and (eq? a1 '=) (= (length a2) 2))
            (trace-guard! 'cmp-eq (car a2) (cadr a2) 'exit-guard))
           (else #f))))
    ((eq? event 'deopt-callcc)
     (if (not (= (car *tracer-state*) 0))
         (begin
           (set-car! *jit-stats-bailouts* (+ (car *jit-stats-bailouts*) 1))
           (tracer-reset!)))
     #f)
    (else #f)))

;; Core ANF Loop Instrumentation (inserts jit-merge-point into self-tail-recursive Core ANF lambdas)
(define (jit-instrument-core-anf expr)
  (cond
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((eq? (car expr) '%program)
     (list '%program
           (map jit-instrument-core-anf (cadr expr))
           (jit-instrument-core-anf (caddr expr))))
    ((and (eq? (car expr) 'define)
          (pair? (cdr expr))
          (symbol? (cadr expr))
          (pair? (cddr expr))
          (pair? (caddr expr))
          (eq? (caaddr expr) 'lambda)
          (pair? (cdaddr expr))
          (list? (cadr (caddr expr)))
          (pair? (cddr (caddr expr))))
     (let* ((fn-name (cadr expr))
            (lam (caddr expr))
            (params (cadr lam))
            (body-forms (cddr lam))
            (inst-body (map jit-instrument-core-anf body-forms))
            (body-single (if (= (length inst-body) 1) (car inst-body) (cons 'begin inst-body))))
       (if (and (tail-calls? body-single fn-name)
                (not (already-instrumented? inst-body)))
           (let ((jmp (list 'jit-merge-point (list 'quote fn-name) (cons 'list params))))
             (list 'define fn-name (cons 'lambda (cons params (cons jmp inst-body)))))
           (list 'define fn-name (cons 'lambda (cons params inst-body))))))
    ((and (eq? (car expr) 'letrec)
          (pair? (cdr expr))
          (list? (cadr expr))
          (pair? (cddr expr)))
     (let* ((bindings (cadr expr))
            (body (cddr expr))
            (inst-bindings
             (map (lambda (b)
                    (if (and (pair? b) (pair? (cdr b))
                             (pair? (cadr b)) (eq? (caadr b) 'lambda)
                             (pair? (cdadr b)) (list? (cadadr b)) (pair? (cddr (cadr b))))
                        (let* ((fn-name (car b))
                               (lam (cadr b))
                               (params (cadr lam))
                               (lbody (map jit-instrument-core-anf (cddr lam)))
                               (body-single (if (= (length lbody) 1) (car lbody) (cons 'begin lbody))))
                          (if (and (tail-calls? body-single fn-name)
                                   (not (already-instrumented? lbody)))
                              (let ((jmp (list 'jit-merge-point (list 'quote fn-name) (cons 'list params))))
                                (list fn-name (cons 'lambda (cons params (cons jmp lbody)))))
                              (list fn-name (cons 'lambda (cons params lbody)))))
                        (list (car b) (jit-instrument-core-anf (cadr b)))))
                  bindings)))
       (cons 'letrec (cons inst-bindings (map jit-instrument-core-anf body)))))
    (else
     (map jit-instrument-core-anf expr))))

;;; -----------------------------------------------------------------------
;;; 8. Unified CNG Support & CLI Entry Point (#1028)
;;; -----------------------------------------------------------------------

(define (cng-flatten-begins forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'begin))
             (let ((inner (cng-flatten-begins (cdr f))))
               (loop (cdr fs) (append (reverse inner) acc))))
            ((and (pair? f) (eq? (car f) 'cond-expand))
             (let ((inner (cng-flatten-begins (%eval-expand-cond-expand (cdr f)))))
               (loop (cdr fs) (append (reverse inner) acc))))
            (else
             (loop (cdr fs) (cons f acc))))))))

(define *cng-aot-stdlib-macros*
  '((define-syntax newline
      (syntax-rules ()
        ((newline) (port-newline *stdout-port*))
        ((newline p) (port-newline p))))
    (define-syntax display
      (syntax-rules ()
        ((display val) (port-display val *stdout-port*))
        ((display val p) (port-display val p))))
    (define-syntax write
      (syntax-rules ()
        ((write val) (port-write val *stdout-port*))
        ((write val p) (port-write val p))))
    (define-syntax write-char
      (syntax-rules ()
        ((write-char c) (port-write-char c (current-output-port)))
        ((write-char c p) (port-write-char c p))))
    (define-syntax write-u8
      (syntax-rules ()
        ((write-u8 byte) (port-write-u8 byte (current-output-port)))
        ((write-u8 byte p) (port-write-u8 byte p))))
    (define-syntax write-string
      (syntax-rules ()
        ((write-string s) (port-write-string s (current-output-port)))
        ((write-string s p) (port-write-string s p))
        ((write-string s p start)
         (let ((str s))
           (port-write-string-range str p start (string-length str))))
        ((write-string s p start end)
         (port-write-string-range s p start end))))
    (define-syntax write-bytevector
      (syntax-rules ()
        ((write-bytevector bv)
         (let ((b bv))
           (port-write-bytevector-range b (current-output-port) 0 (bytevector-length b))))
        ((write-bytevector bv p)
         (let ((b bv))
           (port-write-bytevector-range b p 0 (bytevector-length b))))
        ((write-bytevector bv p start)
         (let ((b bv))
           (port-write-bytevector-range b p start (bytevector-length b))))
        ((write-bytevector bv p start end)
         (port-write-bytevector-range bv p start end))))
    (define-syntax flush-output-port
      (syntax-rules ()
        ((flush-output-port) (port-flush-output (current-output-port)))
        ((flush-output-port p) (port-flush-output p))))
    (define-syntax read
      (syntax-rules ()
        ((read) (port-read *stdin-port*))
        ((read p) (port-read p))))
    (define-syntax read-char
      (syntax-rules ()
        ((read-char) (port-read-char (current-input-port)))
        ((read-char p) (port-read-char p))))
    (define-syntax peek-char
      (syntax-rules ()
        ((peek-char) (port-peek-char (current-input-port)))
        ((peek-char p) (port-peek-char p))))
    (define-syntax read-line
      (syntax-rules ()
        ((read-line) (port-read-line (current-input-port)))
        ((read-line p) (port-read-line p))))
    (define-syntax read-string
      (syntax-rules ()
        ((read-string k) (port-read-string k (current-input-port)))
        ((read-string k p) (port-read-string k p))))
    (define-syntax read-u8
      (syntax-rules ()
        ((read-u8) (port-read-u8 (current-input-port)))
        ((read-u8 p) (port-read-u8 p))))
    (define-syntax peek-u8
      (syntax-rules ()
        ((peek-u8) (port-peek-u8 (current-input-port)))
        ((peek-u8 p) (port-peek-u8 p))))
    (define-syntax read-bytevector
      (syntax-rules ()
        ((read-bytevector k) (port-read-bytevector k (current-input-port)))
        ((read-bytevector k p) (port-read-bytevector k p))))
    (define-syntax read-bytevector!
      (syntax-rules ()
        ((read-bytevector! bv)
         (let ((b bv))
           (port-read-bytevector! b (current-input-port) 0 (bytevector-length b))))
        ((read-bytevector! bv p)
         (let ((b bv))
           (port-read-bytevector! b p 0 (bytevector-length b))))
        ((read-bytevector! bv p start)
         (let ((b bv))
           (port-read-bytevector! b p start (bytevector-length b))))
        ((read-bytevector! bv p start end)
         (port-read-bytevector! bv p start end))))
    (define-syntax char-ready?
      (syntax-rules ()
        ((char-ready?) (port-char-ready? (current-input-port)))
        ((char-ready? p) (port-char-ready? p))))
    (define-syntax u8-ready?
      (syntax-rules ()
        ((u8-ready?) (port-u8-ready? (current-input-port)))
        ((u8-ready? p) (port-u8-ready? p))))
    (define-syntax string->number
      (syntax-rules ()
        ((string->number s) (string->number-core s 10 #f))
        ((string->number s r) (string->number-core s r #t))))
    (define-syntax eqv?
      (syntax-rules ()
        ((_ a b) (%eqv? a b))))
    (define-syntax number?
      (syntax-rules ()
        ((_ x) (%number? x))))
    (define-syntax complex?
      (syntax-rules ()
        ((_ x) (%complex? x))))
    (define-syntax real?
      (syntax-rules ()
        ((_ x) (%real? x))))
    (define-syntax rational?
      (syntax-rules ()
        ((_ x) (%rational? x))))
    (define-syntax integer?
      (syntax-rules ()
        ((_ x) (%integer? x))))
    (define-syntax exact?
      (syntax-rules ()
        ((_ x) (%exact? x))))
    (define-syntax inexact?
      (syntax-rules ()
        ((_ x) (%inexact? x))))
    (define-syntax exact-integer?
      (syntax-rules ()
        ((_ x) (%exact-integer? x))))))

(define *cng-r7rs-core-prelude*
  (append
   *cng-aot-stdlib-macros*
   '((define-syntax equal?
       (syntax-rules ()
         ((_ a b) (%eval-equal? a b))))
     (define-syntax with-exception-handler
       (syntax-rules ()
         ((_ h t) (%r7rs-with-exception-handler h t))))
     (define-syntax string-length
       (syntax-rules ()
         ((_ s) (%utf8-string-length s))))
     (define-syntax string-ref
       (syntax-rules ()
         ((_ s i) (%utf8-string-ref s i))))
     (define-syntax string-copy!
       (syntax-rules ()
         ((_ to at from)
          (let ((f from)) (string-copy-range! to at f 0 (%utf8-string-length f))))
         ((_ to at from start)
          (let ((f from)) (string-copy-range! to at f start (%utf8-string-length f))))
         ((_ to at from start end)
          (string-copy-range! to at from start end))))
     (define-syntax map
       (syntax-rules ()
         ((_ f l1) (%r7rs-map f l1))
         ((_ f l1 l2) (%r7rs-map f l1 l2))
         ((_ f l1 l2 l3 ...) (%r7rs-map f l1 l2 l3 ...))))
     (define-syntax for-each
       (syntax-rules ()
         ((_ f l1) (%r7rs-for-each f l1))
         ((_ f l1 l2) (%r7rs-for-each f l1 l2))
         ((_ f l1 l2 l3 ...) (%r7rs-for-each f l1 l2 l3 ...))))
     (define (test-begin . o) #t)
     (define (test-end . o) #t))))

(define (%cng-raw-cstr=? ptr str)
  (let ((n (string-length str)))
    (let loop ((i 0))
      (if (< i n)
          (if (= (%raw-load-u8 ptr i) (char->integer (string-ref str i)))
              (loop (+ i 1))
              #f)
          (= (%raw-load-u8 ptr n) 0)))))

(define *cng-host-export-map-singleton* (cons #f '()))

(define (%cng-raw-cstr->string ptr)
  (let loop ((n 0))
    (if (or (= n 512) (= (%raw-load-u8 ptr n) 0))
        (let ((out (make-string n)))
          (let cpy ((i 0))
            (if (< i n)
                (begin
                  (string-set! out i (integer->char (%raw-load-u8 ptr i)))
                  (cpy (+ i 1)))))
          out)
        (loop (+ n 1)))))

(define (cng-load-host-export-map!)
  (or (car *cng-host-export-map-singleton*)
      (let* ((bounds-ptr (%get-hexp-bounds))
             (sec-ptr (if (not (= bounds-ptr 0)) (%raw-load bounds-ptr 0) 0))
             (sec-cnt (if (not (= bounds-ptr 0)) (%to-fixnum (%raw-load bounds-ptr 8)) 0))
             (use-sec? (and (not (= sec-ptr 0)) (> sec-cnt 0) (<= sec-cnt 65536)))
             (tbl (if use-sec? sec-ptr (%get-host-export-table)))
             (cnt (if use-sec?
                      sec-cnt
                      (if (= tbl 0) 0 (%to-fixnum (%raw-load tbl 0)))))
             (base-off (if use-sec? 0 8)))
        (if (or (= tbl 0) (<= cnt 0) (> cnt 65536))
            #f
            (let ((cache (make-symbol-map (if (> cnt 1024) 2048 512))))
              (let loop ((i 0))
                (if (< i cnt)
                    (let* ((off (+ base-off (* i 16)))
                           (name-ptr (%raw-load tbl off)))
                      (if (not (= name-ptr 0))
                          (let ((addr (%to-fixnum (%raw-load tbl (+ off 8)))))
                            (if (not (= addr 0))
                                (symbol-map-set! cache (%cng-raw-cstr->string name-ptr) addr))))
                      (loop (+ i 1)))))
              (let ((fn (lambda (sym-str) (symbol-map-get cache sym-str))))
                (set-car! *cng-host-export-map-singleton* fn)
                fn))))))

(define (cng-seed-r7rs-core! sess)
  (let ((env (%cng-session-env sess))
        (fenv (%cng-session-fenv sess)))
    (if fenv
        (frontend-env-seed-macros! fenv *cng-r7rs-core-prelude*))
    (let loop ((fs *cng-r7rs-core-prelude*))
      (if (pair? fs)
          (begin
            (case-a-handle-mutable-top-form
             (car fs) env 'tier3-vm *ctfe-default-step-limit* *ctfe-default-depth-limit*)
            (loop (cdr fs)))))))

(define (read-all-forms-from-port p)
  (let loop ((acc '()))
    (let ((form (read p)))
      (if (eof-object? form)
          (reverse acc)
          (loop (cons form acc))))))

(define (is-compile-request? forms)
  (and (pair? forms)
       (pair? (car forms))
       (or (eq? (caar forms) '!target)
           (eq? (caar forms) '!compile))))

(define (run-aot-compile forms)
  (let* ((first (car forms))
         (target (if (eq? (car first) '!target)
                     (cadar forms)
                     'x86_64))
         (clean-forms (if (or (eq? (car first) '!target)
                              (eq? (car first) '!compile))
                          (cdr forms)
                          forms)))
    (if (null? clean-forms)
        0
        (let* ((ast3 (compile-forms-to-core-anf clean-forms))
               (ast4 (closure-convert ast3))
               (lir  (generate-lir ast4)))
          (cond
            ((eq? target 'c) (emit-c lir 'all))
            ((eq? target 'aarch64) (emit-aarch64 lir 'all))
            (else (emit-x86-64 lir 'all)))
          (flush-output-port)))))

(define (%cng-has-include-form? fs)
  (let loop ((xs fs))
    (if (null? xs)
        #f
        (let ((f (car xs)))
          (if (and (pair? f)
                   (or (eq? (car f) 'include)
                       (eq? (car f) 'include-ci)))
              #t
              (loop (cdr xs)))))))

(define (%cng-has-ext-import-for-whole-module? forms)
  (let ((has-imp? #f)
        (has-dyn? #f))
    (let scan-top ((fs forms))
      (if (pair? fs)
          (let ((f (car fs)))
            (if (and (pair? f) (eq? (car f) 'import))
                (let scan-imp ((is (cdr f)))
                  (if (pair? is)
                      (begin
                        (if (not (%cng-r7rs-small-builtin-import? (car is)))
                            (set! has-imp? #t))
                        (scan-imp (cdr is))))))
            (if (let scan-dyn ((x f))
                  (cond
                    ((not (pair? x)) #f)
                    ((eq? (car x) 'quote) #f)
                    ((memq (car x) '(define-syntax let-syntax letrec-syntax syntax-rules
                                      eval load environment interaction-environment
                                      define-library))
                     #t)
                    (else (or (scan-dyn (car x)) (scan-dyn (cdr x))))))
                (set! has-dyn? #t))
            (scan-top (cdr fs)))))
    (and has-imp? (not has-dyn?))))

(define (run-cng-execute-opts forms print-result? show-stats? pure-aot?)
  (if (eq? *cng-pc-counter* 'never-prune-stdlib)
      (list (interaction-environment)
            (scheme-report-environment 5)
            port-newline port-display port-write port-write-simple port-write-shared
            port-write-char port-write-u8 port-write-string port-write-string-range
            port-write-bytevector-range port-write-bytevector port-flush-output
            port-read port-read-char port-peek-char port-read-line port-read-string
            port-read-u8 port-peek-u8 port-char-ready? port-u8-ready?
            port-read-bytevector port-read-bytevector! port-read-some-bytevector!
            read-some-bytevector! %open-fd-input-port %open-fd-output-port port-open?
            sys-socket sys-bind sys-listen sys-accept sys-accept4 sys-connect
            sys-sendto sys-recvfrom sys-shutdown sys-setsockopt sys-getsockopt
            sys-getsockname sys-getpeername sys-fcntl sys-open sys-close
            sys-newfstatat sys-fstat sys-getdents64 sys-mkdir sys-mkdirat
            sys-unlinkat sys-getcwd sys-chdir sys-getpid sys-getppid
            sys-fork sys-wait4 sys-waitpid sys-waitpid-status sys-kill sys-setpgid sys-prctl
            sys-rt-sigprocmask sys-rt-sigaction sys-ignore-sigpipe! sys-signalfd4
            sys-sendfile sys-lseek sys-io-uring-setup sys-io-uring-enter sys-io-uring-register sys-io-uring-probe sys-mmap-fd-rw
            sys-read-bv sys-write-bv sys-write-bv-offset sys-nanosleep
            sys-rename sys-renameat process-exec %posix-spawn-with-fds
            sys-pipe sys-pipe2 sys-getrandom sys-epoll-create1 sys-epoll-ctl sys-epoll-pwait
            %posix-set-close-hook!
            get-wind-chain set-wind-chain! %get-exception-handlers %set-exception-handlers!
            %get-param-env %set-param-env! %clone-param-env
            sys-clock-gettime-realtime sys-clock-gettime-monotonic %posix-monotonic-ns
            string->number-core %number? %complex? %real? %rational? %integer?
            %exact? %inexact? %exact-integer? %eqv? %eval-equal? equal?
            cadddr cddddr caaar caadr cadar cdaar cdadr cddar list? symbol->string
            bytevector-copy-range bytevector-copy-range! bytevector-append2
            bytevector-index-u8 bytevector-find-crlf2
            string-copy-range string-copy-range! string-fill-range!
            vector-copy-range vector-copy-range! make-vector-fill make-bytevector-fill
            string-downcase string-upcase string-foldcase
            string-ci=? string-ci<? string-ci<=? string-ci>? string-ci>=?
            string>? string<=? string>=? string-map string-for-each
            %utf8-string-length %utf8-string-ref %utf8-invalidate-ascii-cache!
            with-fuel-limit fuel-exhausted-error? *proteus-fuel-limit*
            char>? char<=? char>=? char-ci=? char-ci<? char-ci>? char-ci<=? char-ci>=?
            positive? negative? odd? even? abs
            vector-map vector-for-each make-list-fill string->utf8-range utf8->string-range
            member-with-pred assoc-with-pred %cng-env-ref %r7rs-map %r7rs-for-each
            %vm-tier1-upcall-0 %vm-tier1-upcall-1 %vm-tier1-upcall-2 %vm-tier1-upcall-3 %vm-tier1-upcall-n
            %r7rs-with-exception-handler raise-continuable file-error? %r7rs-open-input-file
            exact-integer-sqrt digit-value nan? infinite? finite?
            make-polar make-rectangular real-part imag-part magnitude angle rationalize square
            port-display-string open-input-file open-output-file open-binary-input-file open-binary-output-file
            call-with-port close-port close-input-port close-output-port delete-file
            vector->list list->vector list->string
            caaaar caaadr caadar caaddr cadaar cadadr caddar
            cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar
            bitwise-not bitwise-eqv make-list sort sort!
            string-copy string-fill! string->utf8 utf8->string
            bytevector-copy bytevector-append vector-copy vector-append format
            %r7rs-env-mutable? string bytevector-copy! vector-copy!
            sys-open sys-close sys-dup2 sys-chmod sys-unlink
            ;; Large R7RS/SRFI conditional keep-list (Issue #1184)
            (proteus-large-static-keep-list)
            ;; (proteus net tcp/http) conditional SSOT keep-list (Issue #1149)
            (proteus-net-static-keep-list)
            ;; (proteus workbench ...) conditional SSOT keep-list (Issue #1151)
            (proteus-workbench-static-keep-list)))
  (set-car! *cng-native-exec-enabled* #t)
  (register-core-anf-trace-hook! #f)
  (cng-set-host-export-map! (cng-load-host-export-map!))
  (%cng-install-host-heap-hooks!)
  (%r7rs-set-eval-backend!
   (make-r7rs-core-anf-eval-backend
    (lambda (e env) (%eval-core e '() env))))
  (let* ((flat0 (cng-flatten-begins forms))
         (flat-forms
          (if (%cng-has-include-form? flat0)
              (cng-flatten-begins (map ast-strip-span-all (expand-includes-in-forms flat0)))
              flat0))
         (wm-res
          (if (and (not pure-aot?) (%cng-has-ext-import-for-whole-module? flat-forms))
              (let ((wm-sess (cng-make-session)))
                (if (%cng-session-fenv wm-sess)
                    (frontend-env-seed-macros! (%cng-session-fenv wm-sess) *cng-aot-stdlib-macros*))
                (set-helpers-extra-baked-library-pred! %cng-r7rs-small-builtin-import?)
                (let ((t0 (%cng-realtime-us))
                      (compiled (guard (ex (else
                                            (set-helpers-extra-baked-library-pred! #f)
                                            (list '%cng-error ex)))
                                  (cng-compile-whole-module-slab wm-sess flat-forms)))
                      (t1 (%cng-realtime-us)))
                  (set-helpers-extra-baked-library-pred! #f)
                  (if (and (pair? compiled) (not (eq? (car compiled) '%cng-error)))
                      (list 'ok wm-sess compiled (- t1 t0))
                      (begin
                        (cng-close-session! wm-sess)
                        #f))))
              #f)))
    (if (and (pair? wm-res) (eq? (car wm-res) 'ok))
        (let ((rc (guard (ex (else
                              (cng-set-host-heap-hooks! #f)
                              (raise ex)))
                    (run-cng-whole-module-with-prep!
                     (cadr wm-res) (caddr wm-res) (cadddr wm-res) print-result? show-stats? #f))))
          (cng-set-host-heap-hooks! #f)
          rc)
        (let* ((sess (cng-make-session))
         (ssot-env-box (cons #f '()))
         (synced-box (cons '() '()))
         (synced-imports-box (cons '() '()))
         (fallback-fn
          (lambda (s expr raw-env-alist)
            (let ((senv (or (car ssot-env-box)
                            (let ((e (make-interaction-environment)))
                              (eval '(define (test-begin . o) #t) e)
                              (eval '(define (test-end . o) #t) e)
                              (set-car! ssot-env-box e)
                              e))))
              (let* ((fenv (%cng-session-fenv s))
                     (imps (if fenv (reverse (frontend-env-imports fenv)) '())))
                (let sync-imp ((is imps))
                  (if (pair? is)
                      (let ((imp (car is)))
                        (if (not (member imp (car synced-imports-box)))
                            (begin
                              (set-car! synced-imports-box (cons imp (car synced-imports-box)))
                              (if (not (and (pair? expr) (eq? (car expr) 'import) (member imp (cdr expr))))
                                  (eval (list 'import imp) senv))))
                        (sync-imp (cdr is))))))
              (let sync ((bs raw-env-alist))
                (if (pair? bs)
                    (let* ((sym (caar bs))
                           (val (cdar bs)))
                      (if (not (memq sym '(test-begin test-end)))
                          (let ((prev (assq sym (car synced-box))))
                            (if (not (and prev (eq? (cdr prev) val)))
                                (begin
                                  (if (and (pair? val) (eq? (car val) '%case-a-lambda))
                                      (eval (list 'define sym (list 'lambda (cadr val) (caddr val))) senv)
                                      (%r7rs-env-define! senv sym val))
                                  (set-car! synced-box (cons (cons sym val) (car synced-box)))))))
                      (sync (cdr bs)))))
              (eval expr senv))))
         (_seed (cng-seed-r7rs-core! sess)))
    (set-car! *cng-ssot-session-sticky* #f)
    (cng-set-ssot-fallback-hook! (if pure-aot? #f fallback-fn))
    (let* ((res (guard (ex (else
                            (set-car! *cng-ssot-session-sticky* #f)
                            (cng-set-ssot-fallback-hook! #f)
                            (cng-set-host-heap-hooks! #f)
                            (cng-close-session! sess)
                            (raise ex)))
                  (cng-eval-program! sess flat-forms)))
           (err? (case-a-error? res))
           (stats (cng-session-stats sess)))
      (set-car! *cng-ssot-session-sticky* #f)
      (cng-set-ssot-fallback-hook! #f)
      (cng-set-host-heap-hooks! #f)
      (if print-result?
          (begin
            (write res)
            (newline)))
      (if show-stats?
          (let ((ep (current-error-port)))
            (display " [CNG Native Stats] hits=" ep)
            (display (cdr (assq 'cache-hits stats)) ep)
            (display " misses=" ep)
            (display (cdr (assq 'cache-misses stats)) ep)
            (display " code-bytes=" ep)
            (display (cdr (assq 'total-code-bytes stats)) ep)
            (newline ep)
            (flush-output-port ep)))
      (flush-output-port)
      (cng-close-session! sess)
      (if err?
          (exit 1)
          0))))))

(define *ssot-fuel-exhausted-token* (cons '%ssot-fuel-exhausted '()))

(define (%ssot-fuel-exhausted? v)
  (and (pair? v) (eq? (car v) *ssot-fuel-exhausted-token*)))

(define (%ssot-r7rs-small-import? iset)
  (and (pair? iset)
       (eq? (car iset) 'scheme)
       (pair? (cdr iset))
       (null? (cddr iset))
       (memq (cadr iset)
             '(base write read time file process-context cxr
               inexact complex char lazy case-lambda eval repl r5rs load))))

(define (%ssot-uses-dynamic-macro-or-record? x)
  (cond
    ((not (pair? x)) #f)
    ((eq? (car x) 'quote) #f)
    ((memq (car x) '(lambda* define* define-syntax define-syntax-parameter let-syntax letrec-syntax syntax-parameterize splicing-let-syntax splicing-letrec-syntax alias syntax-rules
                      define-library delay delay-force rationalize))
     #t)
    ((and (eq? (car x) 'import) (list? (cdr x)))
     (let loop ((is (cdr x)))
       (and (pair? is)
            (or (not (%ssot-r7rs-small-import? (car is)))
                (loop (cdr is))))))
    ((and (memq (car x) '(let let* letrec letrec*))
          (pair? (cdr x))
          (list? (cadr x))
          (let loop ((bs (cadr x)))
            (and (pair? bs)
                 (or (and (pair? (car bs))
                          (memq (caar bs) '(=> else)))
                     (loop (cdr bs))))))
     #t)
    (else
     (or (%ssot-uses-dynamic-macro-or-record? (car x))
         (%ssot-uses-dynamic-macro-or-record? (cdr x))))))

(define (%eval-forms-ssot forms instrument? fuel-limit)
  (let* ((skip-core-anf? (%ssot-uses-dynamic-macro-or-record? forms))
         (fenv (if skip-core-anf? #f (make-frontend-env 'dynamic-incremental)))
         (ssot-res
          (if skip-core-anf?
              (list '%jit-fallback)
              (guard (ex (else (list '%jit-fallback)))
                (let* ((core-anf (r7rs-frontend-compile-to-core-anf forms fenv))
                       (target-anf (if instrument?
                                       (jit-instrument-core-anf core-anf)
                                       core-anf))
                       (res (with-core-anf-dynamic-eval
                             (lambda ()
                               (eval-core-anf target-anf
                                              '()
                                              (make-now-dict)
                                              fuel-limit
                                              *core-anf-dynamic-depth-limit*)))))
                  (cond
                    ((and (car *core-anf-dynamic-eval-mode*)
                          (stage-csp-error? res)
                          (eq? (stage-csp-error-reason res) 'ctfe-fuel-exhausted)
                          (car *proteus-fuel-limit*)
                          (<= (car *proteus-fuel-limit*) 0))
                     (list '%jit-req-fuel-exhausted))
                    ((and fuel-limit
                          (stage-csp-error? res)
                          (eq? (stage-csp-error-reason res) 'ctfe-fuel-exhausted))
                     (list '%jit-fuel-exhausted fuel-limit))
                    ((stage-val? res)
                     (list '%jit-ok (stage-val-payload res)))
                    (else
                     (list '%jit-fallback))))))))
    (cond
      ((and (pair? ssot-res) (eq? (car ssot-res) '%jit-req-fuel-exhausted))
       (set-car! *proteus-fuel-limit* #f)
       (%r7rs-raise (list 'fuel-exhausted-error 0)))
      ((and (pair? ssot-res) (eq? (car ssot-res) '%jit-fuel-exhausted))
       (cons *ssot-fuel-exhausted-token* (cadr ssot-res)))
      ((and (pair? ssot-res) (eq? (car ssot-res) '%jit-ok))
       (cadr ssot-res))
      (else
       (let ((r7rs-env (make-interaction-environment)))
         (eval '(define (test-begin . o) #t) r7rs-env)
         (eval '(define (test-end . o) #t) r7rs-env)
         (let loop ((fs forms) (res #f))
           (if (null? fs)
               res
               (let ((v (eval (car fs) r7rs-env)))
                 (loop (cdr fs) v)))))))))

(define (%cng-realtime-us)
  (let ((ts (sys-clock-gettime-realtime)))
    (if (pair? ts)
        (+ (* (car ts) 1000000) (quotient (cdr ts) 1000))
        0)))

(define (%cng-parse-worker-arena-bytes)
  (let ((s (get-environment-variable "PROTEUS_CNG_WORKER_ARENA_MB")))
    (if (not (and (string? s) (> (string-length s) 0)))
        (* 1536 (* 1024 1024))
        (let ((n (string->number s)))
          (if (and n (integer? n) (exact? n) (>= n 64) (<= n 2048))
              (* n (* 1024 1024))
              (error "proteus-cng: invalid PROTEUS_CNG_WORKER_ARENA_MB (expected 64..2048)" s))))))

(define (%cng-install-host-heap-hooks!)
  (cng-set-host-heap-hooks!
   (list (lambda () (%get-heap-ptr))
         (lambda (p) (%set-heap-ptr! p))
         (lambda () (%raw-load (%get-heap-limit-ptr) 0)))))

(define (%cng-prepare-whole-module-forms forms)
  (let ((flat0 (cng-flatten-begins forms)))
    (if (%cng-has-include-form? flat0)
        (cng-flatten-begins (map ast-strip-span-all (expand-includes-in-forms flat0)))
        flat0)))

(define (%cng-prepare-session-runtime!)
  (set-car! *cng-native-exec-enabled* #t)
  (register-core-anf-trace-hook! #f)
  (cng-set-host-export-map! (cng-load-host-export-map!))
  (%cng-install-host-heap-hooks!)
  (set-car! *cng-ssot-session-sticky* #f)
  (cng-set-ssot-fallback-hook! #f)
  (cng-apply-env-limits!))

(define (%cng-abort-whole-module-error! sess compiled)
  (let* ((err (cadr compiled))
         (msg (if (case-a-error? err) (caddr err) "compile error"))
         (det (if (case-a-error? err) (case-a-error-detail err) err))
         (ep (current-error-port)))
    (cng-close-session! sess)
    (display "proteus-cng: whole-module compile failed: " ep)
    (display msg ep)
    (if det
        (begin
          (display " -> " ep)
          (write det ep)))
    (newline ep)
    (flush-output-port ep)
    (exit 1)))

(define (%cng-init-whole-module-session forms)
  (%cng-prepare-session-runtime!)
  (let* ((flat-forms (%cng-prepare-whole-module-forms forms))
         (sess (cng-make-session))
         (_seed (if (%cng-session-fenv sess)
                    (frontend-env-seed-macros! (%cng-session-fenv sess) *cng-aot-stdlib-macros*)
                    #f))
         (t0 (%cng-realtime-us))
         (compiled (guard (ex (else
                               (cng-close-session! sess)
                               (raise ex)))
                     (cng-compile-whole-module-slab sess flat-forms)))
         (t1 (%cng-realtime-us)))
    (if (and (pair? compiled) (eq? (car compiled) '%cng-error))
        (%cng-abort-whole-module-error! sess compiled)
        (list sess compiled (- t1 t0)))))

(define (%cng-init-whole-module-session-with-relocs forms)
  (%cng-prepare-session-runtime!)
  (let* ((flat-forms (%cng-prepare-whole-module-forms forms))
         (sess (cng-make-session))
         (_seed (if (%cng-session-fenv sess)
                    (frontend-env-seed-macros! (%cng-session-fenv sess) *cng-aot-stdlib-macros*)
                    #f))
         (t0 (%cng-realtime-us))
         (out (begin
                (set-helpers-extra-baked-library-pred! %cng-r7rs-small-builtin-import?)
                (guard (ex (else
                            (set-helpers-extra-baked-library-pred! #f)
                            (cng-close-session! sess)
                            (raise ex)))
                  (let ((r (cng-compile-whole-module-slab-with-relocs sess flat-forms)))
                    (set-helpers-extra-baked-library-pred! #f)
                    r))))
         (t1 (%cng-realtime-us)))
    (if (and (pair? out) (eq? (car out) '%cng-error))
        (%cng-abort-whole-module-error! sess out)
        (list sess (cadr out) (caddr out) (- t1 t0)))))

(define (%cng-init-ucng-session ucng-path expected-src-sha auto-cache?)
  (if (not auto-cache?)
      (%cng-prepare-session-runtime!))
  (let* ((t0 (%cng-realtime-us))
         (sres (ucng-reintern-symbols-sidecar! ucng-path)))
    (if (not (eq? (car sres) 'ok))
        sres
        (let* ((lres (ucng-load-and-verify! ucng-path expected-src-sha auto-cache?))
               (t1 (%cng-realtime-us)))
          (if (not (eq? (car lres) 'ok))
              lres
              (let* ((compiled (cadr lres))
                     (sess (cng-make-session)))
                (cng-register-precompiled-slab! sess ucng-path compiled)
                (list 'ok sess compiled (- t1 t0))))))))

(define (run-cng-whole-module-with-prep! sess compiled comp-us print-result? show-stats? cache-status)
  (let* ((_arena (guard (ex (else
                             (cng-close-session! sess)
                             (raise ex)))
                   (%cng-parse-worker-arena-bytes)))
         (code-bytes (cng-compiled-code-bytes compiled))
         (total-len (list-ref compiled 2))
         (res (guard (ex (else
                          (cng-close-session! sess)
                          (raise ex)))
                (cng-exec-whole-module-slab! sess compiled)))
         (err? (case-a-error? res)))
    (if print-result?
        (begin
          (write res)
          (newline)))
    (if show-stats?
        (let ((ep (current-error-port)))
          (display " [CNG Whole-Module Stats] compile-ms=" ep)
          (display (quotient (if (< comp-us 0) 0 comp-us) 1000) ep)
          (display " code-bytes=" ep)
          (display code-bytes ep)
          (display " slab-bytes=" ep)
          (display total-len ep)
          (display " tier=" ep)
          (display (cng-compile-tier) ep)
          (if (string? cache-status)
              (begin
                (display " ucng-cache=" ep)
                (display cache-status ep)))
          (newline ep)
          (flush-output-port ep)))
    (flush-output-port)
    (cng-close-session! sess)
    (if err?
        (exit 1)
        0)))

(define (run-cng-whole-module-execute forms print-result? show-stats?)
  (let ((prep (%cng-init-whole-module-session forms)))
    (run-cng-whole-module-with-prep!
     (car prep) (cadr prep) (caddr prep) print-result? show-stats? #f)))

(define (run-cng-emit-ucng! forms raw-src-bv emit-path show-stats?)
  (%cng-prepare-session-runtime!)
  (let* ((flat-forms (%cng-prepare-whole-module-forms forms))
         (sess (cng-make-session))
         (_seed (if (%cng-session-fenv sess)
                    (frontend-env-seed-macros! (%cng-session-fenv sess) *cng-aot-stdlib-macros*)
                    #f))
         (t0 (%cng-realtime-us))
         (out (guard (ex (else
                          (cng-close-session! sess)
                          (raise ex)))
                (cng-compile-whole-module-relocatable-only sess flat-forms)))
         (t1 (%cng-realtime-us)))
    (if (and (pair? out) (eq? (car out) '%cng-error))
        (%cng-abort-whole-module-error! sess out)
        (let* ((asm-res (cadr out))
               (tier (cng-compile-tier))
               (src-sha (if (bytevector? raw-src-bv)
                            (ucng-compute-source-key-sha256-with-tier raw-src-bv (features) tier)
                            (make-bytevector 32 0)))
               (deps (guard (ex (else
                                 (cng-close-session! sess)
                                 (raise ex)))
                       (ucng-collect-include-deps forms read-all-forms-from-port)))
               (ucng-flags (if (eq? tier 'fast) (+ 3 *ucng-flag-fast-tier*) 3))
               (ucng-bv (guard (ex (else
                                    (cng-close-session! sess)
                                    (raise ex)))
                          (ucng-encode-slab asm-res src-sha deps ucng-flags)))
               (wr (ucng-write-file-atomic! emit-path ucng-bv))
               (_sw (if (eq? (car wr) 'ok)
                        (ucng-write-symbols-sidecar! emit-path forms)
                        #f))
               (code-bytes (bytevector-length (list-ref asm-res 0)))
               (comp-us (- t1 t0)))
          (cng-close-session! sess)
          (if (not (eq? (car wr) 'ok))
              (begin
                (let ((ep (current-error-port)))
                  (display "proteus-cng: failed to emit .ucng slab: " ep)
                  (write (cdr wr) ep)
                  (newline ep)
                  (flush-output-port ep))
                (exit 1)))
          (if show-stats?
              (let ((ep (current-error-port)))
                (display " [CNG Whole-Module Stats] emit-ucng=" ep)
                (display emit-path ep)
                (display " compile-ms=" ep)
                (display (quotient (if (< comp-us 0) 0 comp-us) 1000) ep)
                (display " code-bytes=" ep)
                (display code-bytes ep)
                (display " ucng-bytes=" ep)
                (display (bytevector-length ucng-bv) ep)
                (display " tier=" ep)
                (display tier ep)
                (newline ep)
                (flush-output-port ep)))
          0))))

(define (%cng-valid-batch-str-list? xs)
  (let loop ((cur xs))
    (if (null? cur)
        #t
        (if (cli-safe-path-str? (car cur))
            (loop (cdr cur))
            #f))))

(define (%cng-load-batch-jobs manifest-path)
  (if (not (file-exists? manifest-path))
      (begin
        (cli-stderr-line (string-append "proteus-cng: batch manifest not found: " manifest-path))
        (exit 1)))
  (let ((p (guard (ex (else #f)) (open-input-file manifest-path))))
    (if (not p)
        (begin
          (cli-stderr-line (string-append "proteus-cng: failed to open batch manifest: " manifest-path))
          (exit 1)))
    (let ((jobs (read-all-forms-from-port p)))
      (close-port p)
      (cond
        ((or (not (list? jobs)) (null? jobs))
         (cli-stderr-line "proteus-cng: batch manifest must contain at least one job")
         (exit 1))
        ((> (length jobs) 256)
         (cli-stderr-line "proteus-cng: batch job count exceeds limit (256)")
         (exit 1))
        (else
         (let loop ((rem jobs))
           (if (null? rem)
               jobs
               (let ((job (car rem)))
                 (if (and (list? job)
                          (>= (length job) 2)
                          (%cng-valid-batch-str-list? job))
                     (loop (cdr rem))
                     (begin
                       (cli-stderr-line "proteus-cng: invalid batch job entry (expected (in-path out-path ...))")
                       (exit 1)))))))))))

(define (%cng-wait-any-child)
  (let* ((st-cell (cons 0 0))
         (st-ptr (%ptr-untag st-cell)))
    (%raw-store! st-ptr 0 0)
    (let loop ()
      (let ((ret (sys-wait4 -1 st-ptr 0 0)))
        (cond
          ((= ret -4) (loop))
          ((< ret 0) (cons ret 1))
          (else
           (let* ((lo (%raw-load-u8 st-ptr 0))
                  (hi (%raw-load-u8 st-ptr 1))
                  (termsig (bitwise-and lo 127))
                  (status (if (= termsig 0) hi (+ 128 termsig))))
             (cons ret status))))))))

(define (%cng-remove-pid pids target)
  (let loop ((xs pids) (rev-out '()))
    (if (null? xs)
        (reverse rev-out)
        (if (= (car xs) target)
            (append (reverse rev-out) (cdr xs))
            (loop (cdr xs) (cons (car xs) rev-out))))))

(define (%cng-run-batch-worker! sess compiled job arena-bytes prog-name)
  (guard (ex (else
              (let ((ep (current-error-port)))
                (display "proteus-cng: worker exception: " ep)
                (write ex ep)
                (newline ep)
                (flush-output-port ep))
              (sys-exit 1)))
    (let* ((in-path (car job))
           (out-path (cadr job))
           (extra-args (cddr job))
           (in-fd (sys-open in-path 0 0)))
      (if (< in-fd 0)
          (begin
            (cli-stderr-line (string-append "proteus-cng: failed to open batch input: " in-path))
            (sys-exit 1)))
      (if (not (= in-fd 0))
          (begin
            (if (< (sys-dup2 in-fd 0) 0)
                (begin
                  (sys-close in-fd)
                  (cli-stderr-line (string-append "proteus-cng: dup2 stdin failed: " in-path))
                  (sys-exit 1)))
            (sys-close in-fd)))
      (let ((out-fd (sys-open out-path 577 420)))
        (if (< out-fd 0)
            (begin
              (cli-stderr-line (string-append "proteus-cng: failed to open batch output: " out-path))
              (sys-exit 1)))
        (if (not (= out-fd 1))
            (begin
              (if (< (sys-dup2 out-fd 1) 0)
                  (begin
                    (sys-close out-fd)
                    (cli-stderr-line (string-append "proteus-cng: dup2 stdout failed: " out-path))
                    (sys-exit 1)))
              (sys-close out-fd))))
      (command-line (if (null? extra-args)
                        (list prog-name)
                        (cons prog-name extra-args)))
      (let ((res (cng-exec-whole-module-slab! sess compiled)))
        (flush-output-port)
        (flush-output-port (current-error-port))
        (if (case-a-error? res)
            (sys-exit 1)
            (sys-exit 0))))))

(define (run-cng-batch-with-prep! sess compiled comp-us jobs max-jobs prog-name show-stats? cache-status)
  (let* ((arena-bytes (%cng-parse-worker-arena-bytes))
         (total-jobs (length jobs))
         (code-bytes (cng-compiled-code-bytes compiled))
         (total-len (list-ref compiled 2))
         (t-run0 (%cng-realtime-us))
         (fail-box (cons #f '())))
    (flush-output-port)
    (flush-output-port (current-error-port))
    (guard (ex (else
                (cng-close-session! sess)
                (raise ex)))
      (let loop ((rem jobs) (active-pids '()))
        (cond
          ((and (null? rem) (null? active-pids))
           #t)
          ((or (null? rem) (>= (length active-pids) max-jobs))
           (let* ((w (%cng-wait-any-child))
                  (wpid (car w))
                  (wstat (cdr w)))
             (if (not (= wstat 0))
                 (set-car! fail-box #t))
             (loop rem (if (> wpid 0)
                           (%cng-remove-pid active-pids wpid)
                           '()))))
          ((car fail-box)
           ;; Stop launching new jobs after a worker error, drain active workers
           (loop '() active-pids))
          (else
           (let ((pid (sys-fork)))
             (cond
               ((= pid 0)
                (%cng-run-batch-worker! sess compiled (car rem) arena-bytes prog-name))
               ((< pid 0)
                (cli-stderr-line "proteus-cng: sys-fork failed in batch worker launcher")
                (set-car! fail-box #t)
                (loop '() active-pids))
               (else
                (loop (cdr rem) (cons pid active-pids)))))))))
    (let ((t-run1 (%cng-realtime-us)))
      (if show-stats?
          (let ((ep (current-error-port))
                (run-us (let ((d (- t-run1 t-run0))) (if (< d 0) 0 d))))
            (display " [CNG Batch Stats] jobs=" ep)
            (display total-jobs ep)
            (display " workers=" ep)
            (display max-jobs ep)
            (display " compile-ms=" ep)
            (display (quotient (if (< comp-us 0) 0 comp-us) 1000) ep)
            (display " exec-ms=" ep)
            (display (quotient run-us 1000) ep)
            (display " code-bytes=" ep)
            (display code-bytes ep)
            (display " slab-bytes=" ep)
            (display total-len ep)
            (display " tier=" ep)
            (display (cng-compile-tier) ep)
            (if (string? cache-status)
                (begin
                  (display " ucng-cache=" ep)
                  (display cache-status ep)))
            (newline ep)
            (flush-output-port ep)))
      (cng-close-session! sess)
      (if (car fail-box)
          (exit 1)
          0))))

(define (run-cng-batch-execute forms manifest-path max-jobs prog-name show-stats?)
  (let* ((jobs (%cng-load-batch-jobs manifest-path))
         (prep (%cng-init-whole-module-session forms)))
    (run-cng-batch-with-prep!
     (car prep) (cadr prep) (caddr prep) jobs max-jobs prog-name show-stats? #f)))

(define (run-cng-execute forms print-result? show-stats?)
  (run-cng-execute-opts forms print-result? show-stats? #f))

(define (run-trace-jit-execute forms print-result? show-stats? fuel-limit)
  (set-car! *cng-native-exec-enabled* #f)
  (set-car! *jit-quiet-mode* (not show-stats?))
  (if show-stats?
      (let ((ep (current-error-port)))
        (display "==================================================================\n" ep)
        (display "       Proteus: Standalone Scheme VM with Automatic JIT         \n" ep)
        (display "        Powered by Shared Frontend & Core ANF SSOT (#1028)        \n" ep)
        (display "==================================================================\n" ep)
        (flush-output-port ep)))
  (tracer-reset!)
  (set-hot-threshold! 3)
  (jit-runtime-reset!)
  (reset-auto-loop-counter!)
  (register-core-anf-trace-hook! jit-core-anf-trace-hook)
  (%r7rs-set-eval-backend!
   (make-r7rs-core-anf-eval-backend
    (lambda (e env) (%eval-core e '() env))))
  (let ((last-res (%eval-forms-ssot forms #t fuel-limit)))
    (if (%ssot-fuel-exhausted? last-res)
        (begin
          (let ((ep (current-error-port)))
            (display "proteus: evaluation halted: fuel exhausted (limit=" ep)
            (display (cdr last-res) ep)
            (display ")\n" ep)
            (flush-output-port ep))
          (exit 1))
        (begin
          (if print-result?
              (begin
                (write last-res)
                (newline)))
          (if show-stats?
              (let ((ep (current-error-port)))
                (display "==================================================================\n" ep)
                (display " [JIT Stats] Dispatched Native JIT Loops: " ep)
                (display (car *jit-stats-executed*) ep)
                (newline ep)
                (display "==================================================================\n" ep)
                (flush-output-port ep)))
          (flush-output-port)
          0))))

(define (run-eval-no-jit-execute forms print-result? show-stats? fuel-limit)
  (set-car! *cng-native-exec-enabled* #f)
  (set-car! *vm-tier1-promoter* #f)
  (register-core-anf-trace-hook! #f)
  (%r7rs-set-eval-backend!
   (make-r7rs-core-anf-eval-backend
    (lambda (e env) (%eval-core e '() env))))
  (let ((last-res (%eval-forms-ssot forms #f fuel-limit)))
    (if (%ssot-fuel-exhausted? last-res)
        (begin
          (let ((ep (current-error-port)))
            (display "proteus: evaluation halted: fuel exhausted (limit=" ep)
            (display (cdr last-res) ep)
            (display ")\n" ep)
            (flush-output-port ep))
          (exit 1))
        (begin
          (if print-result?
              (begin
                (write last-res)
                (newline)))
          (if show-stats?
              (let ((ep (current-error-port)))
                (display " [No-JIT Stats] Pure Core ANF Interpreter (JIT disabled, mmap=0)\n" ep)
                (flush-output-port ep)))
          (flush-output-port)
          0))))

(define (%tiered-flatten-begins forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (if (and (pair? f) (eq? (car f) 'begin))
              (loop (append (cdr f) (cdr fs)) acc)
              (loop (cdr fs) (cons f acc)))))))

(define (run-tiered-jit-execute-ubc load-ubc forms print-result? show-stats? fuel-limit tier1-threshold tier2-threshold)
  (set-car! *cng-native-exec-enabled* #t)
  (register-core-anf-trace-hook! #f)
  (vm-tier1-reset-stats!)
  (set-car! *vm-tier1-threshold* tier1-threshold)
  (set-car! *vm-tier2-threshold* tier2-threshold)
  (set-car! *vm-tier1-track-stats* (if show-stats? #t #f))
  (let* ((sess-box (cons #f '()))
         (ensure-sess
          (lambda ()
            (or (car sess-box)
                (begin
                  (cng-set-host-export-map! (cng-load-host-export-map!))
                  (let ((s (cng-make-session)))
                    (set-car! sess-box s)
                    s)))))
         (vm-fuel (if (eq? fuel-limit 'default) *vm-default-fuel* fuel-limit))
         (glob-env (%vm-make-global-env))
         (stats-emitted-box (cons #f '()))
         (emit-stats!
          (lambda ()
            (if (and show-stats? (not (car stats-emitted-box)))
                (let* ((sess (car sess-box))
                       (stats (if sess (cng-session-stats sess) #f))
                       (code-bytes (if stats (cdr (assq 'total-code-bytes stats)) 0))
                       (ep (current-error-port)))
                  (set-car! stats-emitted-box #t)
                  (display " [Tiered JIT Stats] tier=" ep)
                  (display (cng-compile-tier) ep)
                  (display " promotions=" ep)
                  (display (car *vm-tier1-promotions*) ep)
                  (display " dispatches=" ep)
                  (display (car *vm-tier1-dispatches*) ep)
                  (display " tier2-promotions=" ep)
                  (display (car *vm-tier2-promotions*) ep)
                  (display " tier2-dispatches=" ep)
                  (display (car *vm-tier2-dispatches*) ep)
                  (display " code-bytes=" ep)
                  (display code-bytes ep)
                  (display " upcalls=" ep)
                  (display (car *vm-tier1-upcalls*) ep)
                  (display " demotions=" ep)
                  (display (car *vm-tier1-demotions*) ep)
                  (display " osr-promotions=" ep)
                  (display (car *vm-osr-promotions*) ep)
                  (display " osr-dispatches=" ep)
                  (display (car *vm-osr-dispatches*) ep)
                  (newline ep)
                  (let* ((rnames (vm-tier1-reject-names))
                         (rcounts (vm-tier1-reject-counts))
                         (rn (vector-length rcounts))
                         (rtotal (let sum-loop ((i 0) (acc 0))
                                   (if (< i rn)
                                       (sum-loop (+ i 1) (+ acc (vector-ref rcounts i)))
                                       acc))))
                    (display " [Tiered JIT Rejects] total=" ep)
                    (display rtotal ep)
                    (let pr-loop ((i 0))
                      (if (< i rn)
                          (let ((c (vector-ref rcounts i)))
                            (if (> c 0)
                                (begin
                                  (display " " ep)
                                  (display (vector-ref rnames i) ep)
                                  (display "=" ep)
                                  (display c ep)))
                            (pr-loop (+ i 1)))))
                    (newline ep))
                  (flush-output-port ep)))))
         (promoter
          (lambda (proto)
            (%cng-promote-vm-proto! (ensure-sess) proto glob-env)))
         (promoter2
          (if (eq? (cng-compile-tier) 'fast)
              (lambda (proto)
                (%cng-promote-vm-proto-tier2! (ensure-sess) proto glob-env))
              #f))
         (osr-promoter
          (lambda (osr-desc)
            (%cng-promote-vm-osr-loop! (ensure-sess) osr-desc glob-env)))
         (ubc-entries
          (if load-ubc
              (guard (ex (else
                          (cli-stderr-line "proteus: .ubc verification failed (CWE-502/CWE-829)")
                          (exit 1)))
                (%vm-load-ubc-entries load-ubc))
              #f))
         (flat0 (%tiered-flatten-begins forms))
         (flat (if (%cng-has-include-form? flat0)
                   (%tiered-flatten-begins (map ast-strip-span-all (expand-includes-in-forms flat0)))
                   flat0)))
    (set-car! *vm-tier1-promoter* promoter)
    (set-car! *vm-tier2-promoter* promoter2)
    (set-car! *vm-osr-promoter* osr-promoter)
    (set-car! *vm-tier1-upcall-glob-env* glob-env)
    (set-car! *vm-tier1-upcall-fuel-box* (cons vm-fuel '()))
    (set-car! *vm-tier1-upcall-has-fuel?* (if vm-fuel #t #f))
    (if show-stats?
        (%r7rs-env-define! glob-env 'exit
          (case-lambda
            (() (emit-stats!) (flush-output-port) (exit))
            ((code) (emit-stats!) (flush-output-port) (exit code)))))
    (let ((eval-res
           (guard (ex (else
                       (%eval-set-library-cache-hooks! #f)
                       (%eval-set-library-finalize-hook! #f)
                       (%eval-set-library-body-eval-hook! #f)
                       (%eval-set-foreign-export-arg-hook! #f)
                       (%eval-set-foreign-apply-hook! #f)
                       (%eval-set-scheme-base-overrides! '())
                       (set-car! *vm-tier1-promoter* #f)
                       (set-car! *vm-tier2-promoter* #f)
                       (set-car! *vm-osr-promoter* #f)
                       (set-car! *vm-tier1-track-stats* #f)
                       (set-car! *vm-tier1-upcall-glob-env* #f)
                       (set-car! *vm-tier1-upcall-has-fuel?* #f)
                       (set-car! *vm-tier1-active-proto* #f)
                       (if (car sess-box) (cng-close-session! (car sess-box)))
                       (cng-free-tier1-arg-buf!)
                       (raise ex)))
             (let ((ubc-res (if ubc-entries
                                (%vm-exec-ubc-entries! ubc-entries glob-env vm-fuel #f)
                                (if #f #f))))
               (if (null? flat)
                   ubc-res
                   (begin
                     (let ((lcache (ubc-get-lib-cache-dir)))
                       (%vm-install-eval-hooks!
                        glob-env
                        vm-fuel
                        (if lcache (ubc-make-lib-cache-hooks lcache vm-fuel) #f)))
                     (%vm-eval-forms-batched flat glob-env vm-fuel #f #f #f)))))))
      (%eval-set-library-cache-hooks! #f)
      (%eval-set-library-finalize-hook! #f)
      (%eval-set-library-body-eval-hook! #f)
      (%eval-set-foreign-export-arg-hook! #f)
      (%eval-set-foreign-apply-hook! #f)
      (%eval-set-scheme-base-overrides! '())
      (set-car! *vm-tier1-promoter* #f)
      (set-car! *vm-tier2-promoter* #f)
      (set-car! *vm-osr-promoter* #f)
      (set-car! *vm-tier1-track-stats* #f)
      (set-car! *vm-tier1-upcall-glob-env* #f)
      (set-car! *vm-tier1-upcall-has-fuel?* #f)
      (set-car! *vm-tier1-active-proto* #f)
      (let ((sess (car sess-box)))
        (if print-result?
            (begin
              (write eval-res)
              (newline)))
        (emit-stats!)
        (if sess (cng-close-session! sess))
        (cng-free-tier1-arg-buf!)
        (flush-output-port)
        0))))

(define (run-tiered-jit-execute forms print-result? show-stats? fuel-limit tier1-threshold tier2-threshold)
  (run-tiered-jit-execute-ubc #f forms print-result? show-stats? fuel-limit tier1-threshold tier2-threshold))

(define (%cng-read-main-forms input-mode target load-ubc)
  (cond
    ((eq? input-mode 'actions) '())
    ((eq? input-mode 'file)
     (let ((p (guard (ex (else #f)) (open-input-file target))))
       (if (not p)
           (begin
             (cli-stderr-line (string-append "proteus: failed to open file: " target))
             (exit 1)))
       (let ((fs (read-all-forms-from-port p)))
         (close-port p)
         fs)))
    (load-ubc '())
    (else
     (read-all-forms-from-port (current-input-port)))))

(define (%cng-try-persist-ucng-cache! cache-dir cache-file forms src-sha asm-res show-stats?)
  (guard (ex (else
              (if show-stats?
                  (let ((ep (current-error-port)))
                    (display "proteus-cng: warning: failed to write .ucng auto-cache: " ep)
                    (write ex ep)
                    (newline ep)
                    (flush-output-port ep)))
              #f))
    (let ((dres (ucng-ensure-cache-dir! cache-dir)))
      (if (not (eq? (car dres) 'ok))
          (begin
            (if show-stats?
                (let ((ep (current-error-port)))
                  (display "proteus-cng: warning: invalid .ucng cache dir: " ep)
                  (write (cdr dres) ep)
                  (newline ep)
                  (flush-output-port ep)))
            #f)
          (let* ((deps (ucng-collect-include-deps forms read-all-forms-from-port))
                 (ucng-flags (if (eq? (cng-compile-tier) 'fast)
                                 (+ 3 *ucng-flag-fast-tier*)
                                 3))
                 (ucng-bv (ucng-encode-slab asm-res src-sha deps ucng-flags))
                 (wres (ucng-write-file-atomic! cache-file ucng-bv)))
            (if (not (eq? (car wres) 'ok))
                (begin
                  (if show-stats?
                      (let ((ep (current-error-port)))
                        (display "proteus-cng: warning: atomic .ucng cache write failed: " ep)
                        (write (cdr wres) ep)
                        (newline ep)
                        (flush-output-port ep)))
                  #f)
                (begin
                  (ucng-write-symbols-sidecar! cache-file forms)
                  #t)))))))

(define (%proteus-exe-dir argv0)
  (let ((exe (if (and (string? argv0) (> (string-length argv0) 0))
                 (proteus-capture-exe-path! argv0)
                 #f)))
    (if (not (string? exe))
        "."
        (let ((len (string-length exe)))
          (let loop ((i (- len 1)))
            (cond
              ((< i 0) ".")
              ((char=? (string-ref exe i) #\/)
               (if (= i 0) "/" (substring exe 0 i)))
              (else (loop (- i 1)))))))))

(define (%proteus-first-existing-bin candidates)
  (let loop ((cs candidates))
    (if (null? cs)
        #f
        (let ((c (car cs)))
          (if (and (string? c) (cli-safe-path-str? c) (file-exists? c))
              c
              (loop (cdr cs)))))))

(define (%proteus-find-compiler-bin exe-dir)
  (let ((env-c (get-environment-variable "PROTEUS_COMPILER")))
    (%proteus-first-existing-bin
     (list env-c
           (string-append exe-dir "/proteus-modular")
           "bin/proteus-modular"
           "build/proteus-modular"
           (string-append exe-dir "/proteus-boot")
           "bin/proteus-boot"))))

(define (%proteus-find-cc-bin exe-dir)
  (let ((env-cc (get-environment-variable "PROTEUS_CC")))
    (%proteus-first-existing-bin
     (list env-cc
           (string-append exe-dir "/proteus-cc")
           "bin/proteus-cc"))))

(define (%proteus-has-target-flag? args)
  (let loop ((xs args))
    (if (null? xs)
        #f
        (let ((a (car xs)))
          (if (or (string=? a "-b")
                  (string=? a "-t")
                  (string=? a "--target")
                  (string=? a "-S")
                  (string=? a "-c")
                  (string=? a "--emit-obj")
                  (string=? a "--emit-pch")
                  (string=? a "--emit-wat")
                  (string=? a "--as")
                  (string=? a "--ld")
                  (string=? a "--strip")
                  (string=? a "--ar")
                  (string=? a "--build-dylib")
                  (string=? a "--build-dll")
                  (string=? a "--wasm-ld")
                  (string=? a "--module-mode")
                  (string=? a "--verify-ir")
                  (cli-str-starts-with? a "--verify-ir=")
                  (string=? a "--sast-only")
                  (string=? a "--sast-rules")
                  (cli-str-starts-with? a "--sast-rules=")
                  (cli-str-starts-with? a "--wasm-stdlib-mode=")
                  (cli-str-starts-with? a "--emit-wat=")
                  (cli-str-starts-with? a "--target=")
                  (cli-str-starts-with? a "--target-")
                  (cli-str-ends-with? a ".wasm")
                  (cli-str-ends-with? a ".wat"))
              #t
              (loop (cdr xs)))))))

(define (%proteus-has-verify-flag? args)
  (let loop ((xs args))
    (if (null? xs)
        #f
        (let ((a (car xs)))
          (if (or (string=? a "--audit-only")
                  (string=? a "--sast-only")
                  (string=? a "--sast-rules")
                  (cli-str-starts-with? a "--sast-rules=")
                  (string=? a "--verify-equiv")
                  (string=? a "--superopt-verify")
                  (cli-str-starts-with? a "--superopt-verify=")
                  (string=? a "--superopt")
                  (string=? a "--verify-proofs")
                  (string=? a "--audit-axioms")
                  (string=? a "--model-boundary")
                  (string=? a "--apply-verified-patch")
                  (string=? a "--verify-text")
                  (string=? a "--safe-skeleton")
                  (string=? a "--analyze-diff")
                  (string=? a "--export-lean4")
                  (string=? a "--emit-smt2")
                  (cli-str-starts-with? a "--emit-smt2=")
                  (string=? a "-h")
                  (string=? a "--help"))
              #t
              (loop (cdr xs)))))))

(define (%proteus-has-help-flag? args)
  (let loop ((xs args))
    (if (null? xs)
        #f
        (let ((a (car xs)))
          (if (or (string=? a "-h") (string=? a "--help"))
              #t
              (loop (cdr xs)))))))

(define (%proteus-exec-exit! bin args)
  (let ((rc (process-exec (cons bin args))))
    (exit (if (< rc 0) 1 rc))))

(define (%proteus-regular-file? path)
  (if (not (and (string? path) (cli-safe-path-str? path)))
      #f
      (let ((buf (make-bytevector 144 0)))
        (if (< (sys-newfstatat -100 path buf 0) 0)
            #f
            (let ((off (cond-expand ((or aarch64 arm64) 16) (else 24))))
              (let ((mode (+ (bytevector-u8-ref buf off)
                             (+ (* (bytevector-u8-ref buf (+ off 1)) 256)
                                (+ (* (bytevector-u8-ref buf (+ off 2)) 65536)
                                   (* (bytevector-u8-ref buf (+ off 3)) 16777216))))))
                (= (bitwise-and mode 61440) 32768)))))))

(define (%proteus-has-incr-flag? args)
  (let loop ((xs args))
    (if (null? xs)
        #f
        (let ((a (car xs)))
          (if (or (string=? a "--incremental")
                  (string=? a "--separate")
                  (string=? a "--no-incremental")
                  (string=? a "--monolithic"))
              #t
              (loop (cdr xs)))))))

(define (%proteus-dispatch-subcommand argv)
  (if (or (null? argv)
          (null? (cdr argv))
          (cli-str-ends-with? (car argv) "proteus-cng"))
      #f
      (let* ((prog (car argv))
             (sub (cadr argv))
             (rest (cddr argv)))
        (if (%proteus-regular-file? sub)
            #f
            (cond
              ((string=? sub "guide")
               (exit (proteus-run-guide-cli rest)))
              ((string=? sub "run")
               (cons 'run (cons prog rest)))
              ((string=? sub "build")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus build: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (let ((fwd (cond
                              ((or (null? rest) (%proteus-has-help-flag? rest))
                               rest)
                              ((%proteus-has-target-flag? rest)
                               rest)
                              ((%proteus-has-incr-flag? rest)
                               (cons "--target=elf" rest))
                              (else
                               (cons "--target=elf" (cons "--incremental" rest))))))
                   (%proteus-exec-exit! bin fwd))))
              ((string=? sub "cogen")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus cogen: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (%proteus-exec-exit! bin (cons "--cogen" rest))))
              ((string=? sub "verify")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus verify: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (let ((fwd (cond
                              ((null? rest) '("--help"))
                              ((string=? (car rest) "superopt")
                               (cons "--superopt-verify" (cdr rest)))
                              ((string=? (car rest) "attestation")
                               (cons "--verify-attestation" (cdr rest)))
                              ((%proteus-has-verify-flag? rest) rest)
                              (else (cons "--audit-only" rest)))))
                   (%proteus-exec-exit! bin fwd))))
              ((string=? sub "verify-attestation")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus verify-attestation: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (%proteus-exec-exit! bin (cons "--verify-attestation" rest))))
              ((string=? sub "superopt")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus superopt: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (%proteus-exec-exit! bin (cons "--superopt" rest))))
              ((string=? sub "superopt-verify")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus superopt-verify: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (%proteus-exec-exit! bin (cons "--superopt-verify" rest))))
              ((string=? sub "cc")
               (let ((cc-bin (%proteus-find-cc-bin (%proteus-exe-dir prog))))
                 (if (not cc-bin)
                     (begin
                       (cli-stderr-line "proteus cc: error: cannot locate proteus-cc (bin/proteus-cc)")
                       (exit 1)))
                 (%proteus-exec-exit! cc-bin rest)))
              ((string=? sub "export")
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus export: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (let ((fwd (if (or (null? rest)
                                    (%proteus-has-help-flag? rest)
                                    (%proteus-has-target-flag? rest))
                                rest
                                (cons "--target=c" rest))))
                   (%proteus-exec-exit! bin fwd))))
              ((%proteus-has-target-flag? (cdr argv))
               (let ((bin (%proteus-find-compiler-bin (%proteus-exe-dir prog))))
                 (if (not bin)
                     (begin
                       (cli-stderr-line "proteus: error: cannot locate native compiler (build/proteus-modular or bin/proteus-boot)")
                       (exit 1)))
                 (%proteus-exec-exit! bin (cdr argv))))
              (else #f))))))

(define (%cng-all-load-actions? actions)
  (let loop ((xs actions))
    (cond
      ((null? xs) #t)
      ((and (pair? (car xs))
            (eq? (caar xs) 'load)
            (string? (cdar xs)))
       (loop (cdr xs)))
      (else #f))))

(define (%cng-load-action-paths actions)
  (let loop ((xs actions) (rev '()))
    (if (null? xs)
        (reverse rev)
        (loop (cdr xs) (cons (cdar xs) rev)))))

(define (run-cng-split-modules-execute! file-paths cache-dir cache-feats tier print-result? show-stats?)
  (let ((n-files (length file-paths)))
    (if (> n-files *cng-max-chained-slabs*)
        (begin
          (cli-stderr-line "proteus-cng: CWE-400: --cng-split-modules slab count exceeds bound")
          (exit 1)))
    (cng-reset-slab-exports!)
    (%cng-prepare-session-runtime!)
    (let* ((abi-fp (ucng-host-abi-fingerprint))
           (cleanup! (lambda (sessions)
                       (for-each (lambda (s)
                                   (guard (ex (else #f)) (cng-close-session! s)))
                                 sessions)
                       (cng-reset-slab-exports!)
                       (cng-set-host-heap-hooks! #f))))
      (let loop ((rem file-paths) (seen '()) (sessions '()) (cum-bytes 0) (hits 0) (misses 0))
        (let* ((cur (car rem))
               (is-last? (null? (cdr rem)))
               (chain (append seen (list cur)))
               (sres (ucng-compute-source-key-sha256-files-with-tier chain cache-feats tier)))
          (if (not (eq? (car sres) 'ok))
              (begin
                (cleanup! sessions)
                (cli-stderr-line (string-append "proteus-cng: failed to hash module: " cur))
                (exit 1)))
          (let* ((src-sha (cdr sres))
                 (cache-file (string-append cache-dir
                                            (string-append "/"
                                                           (string-append (ucng-compute-cache-filename-hex src-sha abi-fp)
                                                                          ".ucng"))))
                 (lres (%cng-init-ucng-session cache-file src-sha #t))
                 (exp-hit (if (and (eq? (car lres) 'ok) (not is-last?))
                              (let ((c (caddr lres)))
                                (ucng-read-exports-sidecar cache-file (list-ref c 2)))
                              (cons 'ok '())))
                 (hit? (and (eq? (car lres) 'ok) (eq? (car exp-hit) 'ok)))
                 (loaded
                  (if hit?
                      (list (cadr lres) (caddr lres) (cdr exp-hit) (cadddr lres) #t)
                      (begin
                        (if (eq? (car lres) 'ok)
                            (guard (ex (else #f)) (cng-close-session! (cadr lres))))
                        (let* ((forms (%cng-read-main-forms 'file cur #f))
                               (prep (%cng-init-whole-module-session-with-relocs forms))
                               (sess (car prep))
                               (compiled (cadr prep))
                               (asm-res (caddr prep))
                               (comp-us (cadddr prep))
                               (exports (cng-last-slab-exports)))
                          (%cng-try-persist-ucng-cache! cache-dir cache-file forms src-sha asm-res show-stats?)
                          (if (not is-last?)
                              (ucng-write-exports-sidecar! cache-file exports))
                          (list sess compiled exports comp-us #f)))))
                 (sess (car loaded))
                 (compiled (cadr loaded))
                 (exports (caddr loaded))
                 (comp-us (cadddr loaded))
                 (was-hit? (list-ref loaded 4))
                 (total-len (list-ref compiled 2))
                 (new-cum (+ cum-bytes total-len))
                 (new-sessions (cons sess sessions))
                 (new-hits (if was-hit? (+ hits 1) hits))
                 (new-misses (if was-hit? misses (+ misses 1))))
            (if (> new-cum *cng-max-chained-bytes*)
                (begin
                  (cleanup! new-sessions)
                  (cli-stderr-line "proteus-cng: CWE-400: --cng-split-modules cumulative slab size exceeds bound")
                  (exit 1)))
            (if (not is-last?)
                (let ((slab-addr (%to-fixnum (list-ref compiled 1))))
                  (cng-register-slab-exports! (cng-slab-exports-for-base exports slab-addr))))
            (let* ((res (guard (ex (else
                                    (cleanup! new-sessions)
                                    (raise ex)))
                          (cng-exec-whole-module-slab! sess compiled)))
                   (err? (case-a-error? res)))
              (if err?
                  (begin
                    (if show-stats?
                        (let ((ep (current-error-port)))
                          (display "proteus-cng: split-module execution error in " ep)
                          (display cur ep)
                          (newline ep)
                          (flush-output-port ep)))
                    (cleanup! new-sessions)
                    (exit 1)))
              (if is-last?
                  (begin
                    (if print-result?
                        (begin (write res) (newline)))
                    (if show-stats?
                        (let ((ep (current-error-port)))
                          (display " [CNG Split-Modules Stats] modules=" ep)
                          (display n-files ep)
                          (display " hits=" ep)
                          (display new-hits ep)
                          (display " misses=" ep)
                          (display new-misses ep)
                          (display " total-slab-bytes=" ep)
                          (display new-cum ep)
                          (newline ep)
                          (flush-output-port ep)))
                    (flush-output-port)
                    (cleanup! new-sessions)
                    0)
                  (loop (cdr rem) chain new-sessions new-cum new-hits new-misses)))))))))

(define (main)
  (let* ((raw-argv (command-line))
         (sub-res (%proteus-dispatch-subcommand raw-argv))
         (argv (if (and (pair? sub-res) (eq? (car sub-res) 'run))
                   (cdr sub-res)
                   raw-argv))
         (parsed (cli-parse-interpreter-args argv 'unified (cli-default-unified-mode argv)))
         (input-mode (cli-opts-input-mode parsed))
         (target (cli-opts-target parsed))
         (print-result? (cli-opts-print-result? parsed))
         (show-stats? (cli-opts-show-stats? parsed))
         (exec-mode (cli-opts-exec-mode parsed))
         (fuel-limit (cli-opts-fuel-limit parsed))
         (tier1-threshold (cli-opts-tier1-threshold parsed))
         (max-stack (cli-opts-max-stack parsed))
         (emit-ubc (cli-opts-emit-ubc parsed))
         (load-ubc (cli-opts-load-ubc parsed))
         (cng-whole? (cli-opts-cng-whole-module? parsed))
         (cng-split? (cli-opts-cng-split-modules? parsed))
         (cng-batch (cli-opts-cng-batch parsed))
         (cng-jobs (cli-opts-cng-jobs parsed))
         (emit-ucng (cli-opts-emit-ucng parsed))
         (load-ucng (cli-opts-load-ucng parsed))
         (ucng-cache-dir (cli-opts-ucng-cache-dir parsed))
         (no-ucng-cache? (cli-opts-no-ucng-cache? parsed))
         (lib-cache-dir (cli-opts-lib-cache-dir parsed))
         (no-lib-cache? (cli-opts-no-lib-cache? parsed))
         (cng-tier-opt (cli-opts-cng-tier parsed))
         (tier2-threshold (cli-opts-tier2-threshold parsed))
         (eff-cng-tier (if (eq? cng-tier-opt 'opt) 'opt 'fast))
         (eff-lib-cache (if no-lib-cache? #f lib-cache-dir))
         (eff-ucng-cache (if (or no-ucng-cache? no-lib-cache?) #f (or ucng-cache-dir eff-lib-cache)))
         (ssot-fuel (if (eq? fuel-limit 'default) #f fuel-limit)))
    (set-cng-compile-tier! eff-cng-tier)
    (ubc-set-lib-cache-dir! eff-lib-cache)
    (ubc-set-sha256-hook! ucng-sha256-bytevector)
    (cond
      ((eq? input-mode 'help)
       (cli-print-unified-help))
      ((eq? input-mode 'version)
       (cli-print-version "Proteus JIT/CNG 2.0 (x86-64)"))
      ((eq? input-mode 'error)
       (cli-stderr-line target)
       (exit 1))
      ((and (or emit-ucng load-ucng) (memq exec-mode '(eval trace)))
       (cli-stderr-line "proteus: --emit-ucng/--load-ucng are incompatible with --no-jit/--mode=eval/--mode=trace")
       (exit 1))
      ((and emit-ucng cng-batch)
       (cli-stderr-line "proteus: --emit-ucng cannot be combined with --cng-batch")
       (exit 1))
      (else
       (if max-stack
           (vm-set-max-stack-size! max-stack))
       (cli-apply-runtime-env! parsed)
       (set-helpers-feature-hook! (lambda (feat) (if (memq feat (features)) #t #f)))
       (set-helpers-include-path-hook! proteus-resolve-load-path)
       (set-helpers-include-path-with-root-hook! proteus-resolve-load-path-with-root)
       (set-helpers-frozen-modules-hook! proteus-frozen-modules?)
       (cond
         (load-ucng
          (let ((lres (%cng-init-ucng-session load-ucng #f #f)))
            (if (not (eq? (car lres) 'ok))
                (begin
                  (let ((ep (current-error-port)))
                    (display "proteus-cng: failed to load .ucng slab: " ep)
                    (write lres ep)
                    (newline ep)
                    (flush-output-port ep))
                  (exit 1))
                (let ((sess (cadr lres))
                      (compiled (caddr lres))
                      (comp-us (cadddr lres)))
                  (if cng-batch
                      (run-cng-batch-with-prep!
                       sess compiled comp-us (%cng-load-batch-jobs cng-batch)
                       cng-jobs (if (string? target) target "proteus-cng") show-stats? "load")
                      (run-cng-whole-module-with-prep!
                       sess compiled comp-us print-result? show-stats? "load"))))))
         ((and cng-split?
               eff-ucng-cache
               (eq? input-mode 'file)
               (%cng-all-load-actions? (cli-opts-actions parsed))
               (not emit-ucng)
               (not emit-ubc)
               (not load-ubc)
               (not cng-batch))
          (run-cng-split-modules-execute!
           (append (%cng-load-action-paths (cli-opts-actions parsed)) (list target))
           eff-ucng-cache
           (let* ((env-lp (get-environment-variable "PROTEUS_LIB_PATH")))
             (cons (if (proteus-frozen-modules?) '%frozen-on '%frozen-off)
                   (cons (string->symbol (string-append "%lp=" (if (string? env-lp) env-lp "")))
                         (features))))
           eff-cng-tier
           print-result?
           show-stats?))
         ((and eff-ucng-cache
               (or cng-whole? cng-batch (eq? exec-mode 'cng))
               (eq? input-mode 'file)
               (%cng-all-load-actions? (cli-opts-actions parsed))
               (not emit-ucng)
               (not emit-ubc)
               (not load-ubc))
          (let* ((env-lp (get-environment-variable "PROTEUS_LIB_PATH"))
                 (cache-feats (cons (if (proteus-frozen-modules?) '%frozen-on '%frozen-off)
                                    (cons (string->symbol (string-append "%lp=" (if (string? env-lp) env-lp "")))
                                          (features))))
                 (load-actions (cli-opts-actions parsed))
                 (cache-paths (append (%cng-load-action-paths load-actions) (list target)))
                 (sres (ucng-compute-source-key-sha256-files-with-tier cache-paths cache-feats eff-cng-tier)))
            (if (not (eq? (car sres) 'ok))
                (let ((forms (append (cli-collect-action-forms load-actions read-all-forms-from-port "proteus")
                                     (%cng-read-main-forms input-mode target #f))))
                  (cond
                    ((null? forms)
                     (if show-stats?
                         (cli-stderr-line "proteus: No input expressions provided."))
                     0)
                    ((is-compile-request? forms)
                     (run-aot-compile forms))
                    (cng-batch
                     (run-cng-batch-execute forms cng-batch cng-jobs (if (string? target) target "proteus-cng") show-stats?))
                    (cng-whole?
                     (run-cng-whole-module-execute forms print-result? show-stats?))
                    (else
                     (run-cng-execute forms print-result? show-stats?))))
                (let ((src-sha (cdr sres)))
                  (%cng-prepare-session-runtime!)
                  (let* ((abi-fp (ucng-host-abi-fingerprint))
                         (cache-file (string-append eff-ucng-cache
                                                    (string-append "/"
                                                                   (string-append (ucng-compute-cache-filename-hex src-sha abi-fp)
                                                                                  ".ucng"))))
                         (lres (%cng-init-ucng-session cache-file src-sha #t)))
                    (if (eq? (car lres) 'ok)
                        (let ((sess (cadr lres))
                              (compiled (caddr lres))
                              (comp-us (cadddr lres)))
                          (if cng-batch
                              (run-cng-batch-with-prep!
                               sess compiled comp-us (%cng-load-batch-jobs cng-batch)
                               cng-jobs (if (string? target) target "proteus-cng") show-stats? "hit")
                              (let ((rc (guard (ex (else
                                                    (cng-set-host-heap-hooks! #f)
                                                    (raise ex)))
                                          (run-cng-whole-module-with-prep!
                                           sess compiled comp-us print-result? show-stats? "hit"))))
                                (cng-set-host-heap-hooks! #f)
                                rc)))
                        (let* ((cache-status (if (eq? (car lres) 'stale) "stale" "miss"))
                               (forms (append (cli-collect-action-forms load-actions read-all-forms-from-port "proteus")
                                              (%cng-read-main-forms input-mode target #f))))
                          (cond
                            ((null? forms)
                             (if show-stats?
                                 (cli-stderr-line "proteus: No input expressions provided."))
                             0)
                            ((is-compile-request? forms)
                             (run-aot-compile forms))
                            ((or cng-whole? cng-batch (%cng-has-ext-import-for-whole-module? forms))
                             (let* ((prep (%cng-init-whole-module-session-with-relocs forms))
                                    (sess (car prep))
                                    (compiled (cadr prep))
                                    (asm-res (caddr prep))
                                    (comp-us (cadddr prep)))
                               (%cng-try-persist-ucng-cache! eff-ucng-cache cache-file forms src-sha asm-res show-stats?)
                               (if cng-batch
                                   (run-cng-batch-with-prep!
                                    sess compiled comp-us (%cng-load-batch-jobs cng-batch)
                                    cng-jobs (if (string? target) target "proteus-cng") show-stats? cache-status)
                                   (let ((rc (guard (ex (else
                                                         (cng-set-host-heap-hooks! #f)
                                                         (raise ex)))
                                               (run-cng-whole-module-with-prep!
                                                sess compiled comp-us print-result? show-stats? cache-status))))
                                     (cng-set-host-heap-hooks! #f)
                                     rc))))
                            (else
                             (cng-set-host-heap-hooks! #f)
                             (run-cng-execute forms print-result? show-stats?))))))))))
         (else
          (let* ((action-forms
                  (cli-collect-action-forms (cli-opts-actions parsed) read-all-forms-from-port "proteus"))
                 (raw-src-bv (if (and emit-ucng (eq? input-mode 'file) (null? action-forms))
                                 (let ((rd (ucng-read-file-bytes-bounded target *ucng-max-source-bytes* #f)))
                                   (if (eq? (car rd) 'ok) (cdr rd) #f))
                                 #f))
                 (main-forms (%cng-read-main-forms input-mode target load-ubc))
                 (forms (append action-forms main-forms)))
            (cond
              (emit-ucng
               (if (null? forms)
                   (begin
                     (cli-stderr-line "proteus: --emit-ucng requires non-empty input forms")
                     (exit 1)))
               (run-cng-emit-ucng! forms raw-src-bv emit-ucng show-stats?))
              (emit-ubc
               (if (null? forms)
                   (begin
                     (cli-stderr-line "proteus: --emit-ubc requires non-empty input forms")
                     (exit 1)))
               (%vm-emit-ubc! forms emit-ubc (%vm-make-global-env))
               (if show-stats?
                   (let ((ep (current-error-port)))
                     (display " [Tiered JIT Stats] emitted ubc cache\n" ep)
                     (flush-output-port ep)))
               0)
              (load-ubc
               (run-tiered-jit-execute-ubc load-ubc forms print-result? show-stats? fuel-limit tier1-threshold tier2-threshold))
              ((null? forms)
               (if show-stats?
                   (cli-stderr-line "proteus: No input expressions provided."))
               0)
              ((is-compile-request? forms)
               (run-aot-compile forms))
              (cng-batch
               (run-cng-batch-execute forms cng-batch cng-jobs (if (string? target) target "proteus-cng") show-stats?))
              (cng-whole?
               (run-cng-whole-module-execute forms print-result? show-stats?))
              (else
               (cond
                 ((eq? exec-mode 'cng) (run-cng-execute forms print-result? show-stats?))
                 ((eq? exec-mode 'cng-pure) (run-cng-execute-opts forms print-result? show-stats? #t))
                 ((eq? exec-mode 'eval) (run-eval-no-jit-execute forms print-result? show-stats? ssot-fuel))
                 ((eq? exec-mode 'tiered) (run-tiered-jit-execute forms print-result? show-stats? fuel-limit tier1-threshold tier2-threshold))
                 (else (run-trace-jit-execute forms print-result? show-stats? ssot-fuel))))))))))))

(main)

