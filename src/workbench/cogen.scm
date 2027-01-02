;;; =======================================================================
;;; Direct Cogen Engine: Second Futamura Projection for Language Workbench
;;; Conforms to DSN-33-04 §4.1 & DSN-33-03 §3, Issue #895 & #909
;;; Zero external dependencies. Pure Scheme.
;;; =======================================================================
;;; Provides:
;;; - LIR Instruction Representation (make-lir-*, lir-*)
;;; - Direct Cogen Compiler Derivation (derive-cogen-compiler, cogen-lower-ast)
;;; - Pure Scheme LIR Evaluator (lir-eval)
;;; - Standalone Compiler CLI Source Synthesis (synthesize-compiler-cli-source)
;;; - Unified Cogen Execution Engine (run-cogen-cli)
;;; - Security Path & Depth Validation (CWE-78, CWE-22, CWE-400)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Security Threat Mitigations (CWE-78, CWE-22, CWE-400)
;;; -----------------------------------------------------------------------

(define *cogen-max-recursion-depth* 500)
(define *cogen-default-fuel* 100000)

;; CWE-78: Whitelist validation for path characters: only [a-zA-Z0-9_./-]
(define (cogen-safe-path-char? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))
      (and (char>=? c #\0) (char<=? c #\9))
      (char=? c #\_)
      (char=? c #\-)
      (char=? c #\.)
      (char=? c #\/)))

(define (cogen-validate-path path)
  (if (not (string? path))
      (error "cogen-validate-path: path must be a string" 'invalid-path-type)
      (let ((len (string-length path)))
        (if (= len 0)
            (error "cogen-validate-path: empty path not allowed" 'empty-path)
            (let loop ((i 0))
              (if (= i len)
                  path
                  (let ((c (string-ref path i)))
                    (if (cogen-safe-path-char? c)
                        (loop (+ i 1))
                        (error "cogen-validate-path: unsafe character in path (CWE-78 mitigation)" 'unsafe-path-char)))))))))

;; CWE-22: Path traversal detection
(define (cogen-validate-output-path path)
  (let ((val (cogen-validate-path path)))
    (if (not (string? val))
        val
        (let ((len (string-length path)))
          (let loop ((i 0) (dot-count 0))
            (if (= i len)
                path
                (let ((c (string-ref path i)))
                  (cond
                    ((char=? c #\.)
                     (let ((new-dots (+ dot-count 1)))
                       (if (>= new-dots 2)
                           (error "cogen-validate-output-path: suspicious path sequence (CWE-22 mitigation)" 'suspicious-path-sequence)
                           (loop (+ i 1) new-dots))))
                    ((char=? c #\/)
                     (if (>= dot-count 2)
                         (error "cogen-validate-output-path: path traversal attempt (CWE-22 mitigation)" 'path-traversal-attempt)
                         (loop (+ i 1) 0)))
                    (else
                     (loop (+ i 1) 0))))))))))

;;; -----------------------------------------------------------------------
;;; 2. LIR Instruction Representation for Residual Code
;;; -----------------------------------------------------------------------

(define (make-lir-const val)
  (list 'LIR-CONST val))

(define (make-lir-slot-ref slot-idx name)
  (list 'LIR-SLOT-REF slot-idx name))

(define (make-lir-slot-set! slot-idx name expr)
  (list 'LIR-SLOT-SET! slot-idx name expr))

(define (make-lir-binop op lhs rhs)
  (list 'LIR-BINOP op lhs rhs))

(define (make-lir-unop op operand)
  (list 'LIR-UNOP op operand))

(define (make-lir-if cond-expr then-expr else-expr)
  (list 'LIR-IF cond-expr then-expr else-expr))

(define (make-lir-seq exprs)
  (list 'LIR-SEQ exprs))

(define (make-lir-call func-name args)
  (list 'LIR-CALL func-name args))

(define (make-lir-return expr)
  (list 'LIR-RETURN expr))

;; Predicates
(define (lir-node? node)
  (let ((n (if (ast-has-span? node) (ast-strip-span node) node)))
    (and (pair? n)
         (symbol? (car n))
         (memq (car n) '(LIR-CONST LIR-SLOT-REF LIR-SLOT-SET! LIR-BINOP
                           LIR-UNOP LIR-IF LIR-SEQ LIR-CALL LIR-RETURN)))))

;;; -----------------------------------------------------------------------
;;; Dual Source Span Integration (DSN-33-04 §5, Issue #896)
;;; -----------------------------------------------------------------------

(define (cogen-attach-dual-span expr guest-file g-line g-col interp-file i-line i-col)
  (let ((span (make-dual-source-span guest-file g-line g-col interp-file i-line i-col)))
    (ast-with-span expr span)))

(define (cogen-expr-span expr)
  (if (ast-has-span? expr)
      (ast-source-span expr)
      #f))

;;; -----------------------------------------------------------------------
;;; 3. Direct Cogen Specializer: Deriving Compiler from Interpreter Rules
;;; -----------------------------------------------------------------------

;;; Lowers workbench JIT annotations into explicit jit-merge-point! / jit-guard-type!
;;; forms per DSN-33-22 §6.1 & Issue #1144. Idempotent; respects quote; CWE-400 bounded.
;;;   (@loop-header pc state-expr)            -> (jit-merge-point! pc state-expr)
;;;   (@loop-header pc state-expr body ...)   -> (begin (jit-merge-point! pc state-expr) body ...)
;;;   (@guard val type-sym)                   -> (jit-guard-type! val type-sym 'deopt-bailout)
;;;   (@guard val type-sym fail-k)            -> (jit-guard-type! val type-sym fail-k)
(define cogen-lower-jit-annotations
  (case-lambda
    ((form)
     (cogen-lower-jit-annotations form 0))
    ((form depth)
     (if (> depth *cogen-max-recursion-depth*)
         (error "cogen-lower-jit-annotations: recursion depth limit exceeded (CWE-400)" 'depth-limit-exceeded)
         (cond
           ((not (pair? form)) form)
           ((eq? (car form) 'quote) form)
           ((ast-has-span? form)
            (let* ((span (ast-source-span form))
                   (inner (ast-strip-span form))
                   (res (cogen-lower-jit-annotations inner depth)))
              (cond
                ((eq? res 'depth-limit-exceeded) 'depth-limit-exceeded)
                (span (ast-with-span res span))
                (else res))))
           ((eq? (car form) '@loop-header)
            (if (and (pair? (cdr form)) (pair? (cddr form)))
                (let* ((pc-expr (cogen-lower-jit-annotations (cadr form) (+ depth 1)))
                       (st-expr (cogen-lower-jit-annotations (caddr form) (+ depth 1))))
                  (if (or (eq? pc-expr 'depth-limit-exceeded)
                          (eq? st-expr 'depth-limit-exceeded))
                      'depth-limit-exceeded
                      (let* ((jmp (list 'jit-merge-point! pc-expr st-expr))
                             (body (cdddr form)))
                        (if (null? body)
                            jmp
                            (let ((b-res (map (lambda (e) (cogen-lower-jit-annotations e (+ depth 1))) body)))
                              (if (memq 'depth-limit-exceeded b-res)
                                  'depth-limit-exceeded
                                  (cons 'begin (cons jmp b-res))))))))
                (error "cogen-lower-jit-annotations: @loop-header requires (pc state-expr [body ...])" form)))
           ((eq? (car form) '@guard)
            (if (and (pair? (cdr form)) (pair? (cddr form)))
                (let* ((val-expr (cogen-lower-jit-annotations (cadr form) (+ depth 1)))
                       (type-expr (cogen-lower-jit-annotations (caddr form) (+ depth 1)))
                       (fail-expr (if (pair? (cdddr form))
                                      (cogen-lower-jit-annotations (cadddr form) (+ depth 1))
                                      '(quote deopt-bailout))))
                  (if (or (eq? val-expr 'depth-limit-exceeded)
                          (eq? type-expr 'depth-limit-exceeded)
                          (eq? fail-expr 'depth-limit-exceeded))
                      'depth-limit-exceeded
                      (list 'jit-guard-type! val-expr type-expr fail-expr)))
                (error "cogen-lower-jit-annotations: @guard requires (val type-sym [fail-k])" form)))
           (else
            (let ((hd (cogen-lower-jit-annotations (car form) (+ depth 1)))
                  (tl (cogen-lower-jit-annotations (cdr form) (+ depth 1))))
              (if (or (eq? hd 'depth-limit-exceeded)
                      (eq? tl 'depth-limit-exceeded))
                  'depth-limit-exceeded
                  (cons hd tl)))))))))

;;; Prepares a guest evaluator specification by lowering @loop-header / @guard annotations.
(define (cogen-prepare-jit-evaluator form)
  (cogen-lower-jit-annotations form 0))

;; Compiles a guest AST node into LIR using interpreter semantic rules and GFD.
;; Includes recursion depth limit to mitigate CWE-400.
(define cogen-lower-ast
  (case-lambda
    ((node rules gfd runtime-model)
     (cogen-lower-ast node rules gfd runtime-model 0))
    ((node rules gfd runtime-model depth)
     (if (> depth *cogen-max-recursion-depth*)
         (error "cogen-lower-ast: recursion depth limit exceeded (CWE-400 mitigation)" 'depth-limit-exceeded)
         (if (ast-has-span? node)
             (let* ((span (ast-source-span node))
                    (inner (ast-strip-span node))
                    (res (cogen-lower-ast inner rules gfd runtime-model depth)))
               (if span
                   (ast-with-span res span)
                   res))
             (cond
               ((number? node)
                (make-lir-const node))
               ((boolean? node)
                (make-lir-const (if node 1 0)))
               ((string? node)
                (make-lir-const node))
               ((symbol? node)
               ;; Variable reference: resolve slot in frame descriptor
               (let ((slot-idx (gfd-lookup-slot gfd node)))
                 (if slot-idx
                     (make-lir-slot-ref slot-idx node)
                     ;; New slot allocated dynamically if not present
                     (let ((new-idx (gfd-add-slot! gfd node 'any)))
                       (make-lir-slot-ref new-idx node)))))
              ((pair? node)
               (if (not (spec-budget-try-consume! 1))
                   (make-lir-call 'cogen-budget-fallback (list (make-lir-const (car node))))
               (let* ((tag (car node))
                      (handler (assoc tag rules)))
                 (if handler
                     ((cdr handler) node rules gfd runtime-model (+ depth 1))
                     (case tag
                       ;; Standard arithmetic & comparison operations
                       ((+ - * / % == != < <= > >=)
                        (let ((lhs (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                              (rhs (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))))
                          (if (or (eq? lhs 'depth-limit-exceeded) (eq? rhs 'depth-limit-exceeded))
                              'depth-limit-exceeded
                              (make-lir-binop tag lhs rhs))))
                       ((=)
                        (let ((lhs (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                              (rhs (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))))
                          (if (or (eq? lhs 'depth-limit-exceeded) (eq? rhs 'depth-limit-exceeded))
                              'depth-limit-exceeded
                              (make-lir-binop '== lhs rhs))))
                       ((atom-value)
                        (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                       ((AND and)
                        (let ((lhs (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                              (rhs (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))))
                          (if (or (eq? lhs 'depth-limit-exceeded) (eq? rhs 'depth-limit-exceeded))
                              'depth-limit-exceeded
                              (make-lir-binop 'AND lhs rhs))))
                       ((OR or)
                        (let ((lhs (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                              (rhs (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))))
                          (if (or (eq? lhs 'depth-limit-exceeded) (eq? rhs 'depth-limit-exceeded))
                              'depth-limit-exceeded
                              (make-lir-binop 'OR lhs rhs))))
                   ((not)
                    (let ((operand (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1))))
                      (if (eq? operand 'depth-limit-exceeded)
                          'depth-limit-exceeded
                          (make-lir-unop tag operand))))
                   ((if if-anf)
                    (let ((c (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1)))
                          (t (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1)))
                          (e (if (pair? (cdddr node))
                                 (cogen-lower-ast (cadddr node) rules gfd runtime-model (+ depth 1))
                                 (make-lir-const 0))))
                      (if (or (eq? c 'depth-limit-exceeded) (eq? t 'depth-limit-exceeded) (eq? e 'depth-limit-exceeded))
                          'depth-limit-exceeded
                          (make-lir-if c t e))))
                   ((let-anf let-call)
                    (let* ((bs (cadr node))
                           (set-ops
                            (map (lambda (b)
                                   (let* ((vname (car b))
                                          (val-lir (cogen-lower-ast (cadr b) rules gfd runtime-model (+ depth 1)))
                                          (idx (gfd-add-slot! gfd vname 'any)))
                                     (if (eq? val-lir 'depth-limit-exceeded)
                                         'depth-limit-exceeded
                                         (make-lir-slot-set! idx vname val-lir))))
                                 bs))
                           (body-elts
                            (map (lambda (e) (cogen-lower-ast e rules gfd runtime-model (+ depth 1)))
                                 (cddr node))))
                      (if (or (memq 'depth-limit-exceeded set-ops)
                              (memq 'depth-limit-exceeded body-elts))
                          'depth-limit-exceeded
                          (make-lir-seq (append set-ops body-elts)))))
                   ((let)
                    (if (symbol? (cadr node))
                        (make-lir-call 'named-let-loop (list (make-lir-const (cadr node))))
                        (let* ((bs (cadr node))
                               (set-ops
                                (map (lambda (b)
                                       (let* ((vname (car b))
                                              (val-lir (cogen-lower-ast (cadr b) rules gfd runtime-model (+ depth 1)))
                                              (idx (gfd-add-slot! gfd vname 'any)))
                                         (if (eq? val-lir 'depth-limit-exceeded)
                                             'depth-limit-exceeded
                                             (make-lir-slot-set! idx vname val-lir))))
                                     bs))
                               (body-elts
                                (map (lambda (e) (cogen-lower-ast e rules gfd runtime-model (+ depth 1)))
                                     (cddr node))))
                          (if (or (memq 'depth-limit-exceeded set-ops)
                                  (memq 'depth-limit-exceeded body-elts))
                              'depth-limit-exceeded
                              (make-lir-seq (append set-ops body-elts))))))
                   ((call-anf)
                    (let ((compiled-args
                           (map (lambda (a) (cogen-lower-ast a rules gfd runtime-model (+ depth 1)))
                                (cddr node))))
                      (if (memq 'depth-limit-exceeded compiled-args)
                          'depth-limit-exceeded
                          (make-lir-call (cadr node) compiled-args))))
                   ((set! assign)
                    (let* ((var-name (cadr node))
                           (val-expr (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1)))
                           (slot-idx (gfd-add-slot! gfd var-name 'any)))
                      (if (eq? val-expr 'depth-limit-exceeded)
                          'depth-limit-exceeded
                          (make-lir-slot-set! slot-idx var-name val-expr))))
                   ((begin seq)
                    (let ((elts (map (lambda (e) (cogen-lower-ast e rules gfd runtime-model (+ depth 1)))
                                     (cdr node))))
                      (if (memq 'depth-limit-exceeded elts)
                          'depth-limit-exceeded
                          (make-lir-seq elts))))
                   ((@loop-header jit-merge-point jit-merge-point!)
                    (let* ((pc-lir (if (pair? (cdr node))
                                       (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1))
                                       (make-lir-const 'loop)))
                           (st-lir (if (and (pair? (cdr node)) (pair? (cddr node)))
                                       (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))
                                       (make-lir-const '())))
                           (jmp-lir (make-lir-call 'jit-merge-point! (list pc-lir st-lir)))
                           (body-nodes (if (and (pair? (cdr node)) (pair? (cddr node))) (cdddr node) '())))
                      (if (or (eq? pc-lir 'depth-limit-exceeded) (eq? st-lir 'depth-limit-exceeded))
                          'depth-limit-exceeded
                          (if (null? body-nodes)
                              jmp-lir
                              (let ((b-lirs (map (lambda (e) (cogen-lower-ast e rules gfd runtime-model (+ depth 1)))
                                                 body-nodes)))
                                (if (memq 'depth-limit-exceeded b-lirs)
                                    'depth-limit-exceeded
                                    (make-lir-seq (cons jmp-lir b-lirs))))))))
                   ((@guard jit-guard-type jit-guard-type!)
                    (let* ((val-lir (if (pair? (cdr node))
                                        (cogen-lower-ast (cadr node) rules gfd runtime-model (+ depth 1))
                                        (make-lir-const #f)))
                           (typ-lir (if (and (pair? (cdr node)) (pair? (cddr node)))
                                        (cogen-lower-ast (caddr node) rules gfd runtime-model (+ depth 1))
                                        (make-lir-const 'any)))
                           (fail-lir (if (and (pair? (cdr node)) (pair? (cddr node)) (pair? (cdddr node)))
                                         (cogen-lower-ast (cadddr node) rules gfd runtime-model (+ depth 1))
                                         (make-lir-const 'deopt-bailout))))
                      (if (or (eq? val-lir 'depth-limit-exceeded)
                              (eq? typ-lir 'depth-limit-exceeded)
                              (eq? fail-lir 'depth-limit-exceeded))
                          'depth-limit-exceeded
                          (make-lir-call 'jit-guard-type! (list val-lir typ-lir fail-lir)))))
                   (else
                    ;; Generic function call
                    (let ((compiled-args
                           (map (lambda (a) (cogen-lower-ast a rules gfd runtime-model (+ depth 1)))
                                (cdr node))))
                      (if (memq 'depth-limit-exceeded compiled-args)
                          'depth-limit-exceeded
                          (make-lir-call tag compiled-args)))))))))
          (else
           (make-lir-const node))))))))

;;; Production L_anf / L_mir_ssa / L_lir Host Hooks (Issue #1394)
;;; Keeps eval_in_language.scm / 132_lir_braun_ssa.scm out of slim Wasm budgets.
(define *cogen-production-anf-hook* (cons #f '()))
(define *cogen-production-lir-hook* (cons #f '()))
(define *cogen-production-mir-hook* (cons #f '()))

(define (cogen-register-production-hooks! anf-fn lir-fn mir-fn)
  (set-car! *cogen-production-anf-hook* (if (procedure? anf-fn) anf-fn #f))
  (set-car! *cogen-production-lir-hook* (if (procedure? lir-fn) lir-fn #f))
  (set-car! *cogen-production-mir-hook* (if (procedure? mir-fn) mir-fn #f)))

(define cogen-lower-to-production-anf
  (case-lambda
    ((expr) (cogen-lower-to-production-anf expr '()))
    ((expr env)
     (let ((fn (car *cogen-production-anf-hook*)))
       (if (procedure? fn)
           (fn expr env)
           (error "cogen-lower-to-production-anf: production hooks not installed" 'missing-hook))))))

(define cogen-lower-to-production-lir
  (case-lambda
    ((expr) (cogen-lower-to-production-lir expr '()))
    ((expr env)
     (let ((fn (car *cogen-production-lir-hook*)))
       (if (procedure? fn)
           (fn expr env)
           (error "cogen-lower-to-production-lir: production hooks not installed" 'missing-hook))))))

(define cogen-lower-to-production-mir
  (case-lambda
    ((expr) (cogen-lower-to-production-mir expr '()))
    ((expr env)
     (let ((fn (car *cogen-production-mir-hook*)))
       (if (procedure? fn)
           (fn expr env)
           (error "cogen-lower-to-production-mir: production hooks not installed" 'missing-hook))))))

;;; Derives a compiler procedure from a declarative interpreter specification
(define derive-cogen-compiler
  (case-lambda
    ((interp-spec)
     (derive-cogen-compiler interp-spec 'tagging))
    ((interp-spec runtime-model)
     (lambda (ast-or-source gfd)
       (cogen-lower-ast ast-or-source interp-spec gfd runtime-model 0)))
    ((interp-spec runtime-model mode)
     (cond
       ((eq? mode 'stream-cps)
        (lambda (ast-or-source gfd)
          (if (string? ast-or-source)
              (let ((res (cogen-stream-lower-infix ast-or-source gfd)))
                (if (eq? (car res) 'ok)
                    (cadr res)
                    (error "derive-cogen-compiler(stream-cps): parse error" res)))
              (cogen-lower-ast ast-or-source interp-spec gfd runtime-model 0))))
       ((eq? mode 'production-anf)
        (lambda (ast-or-source gfd)
          (cogen-lower-to-production-anf ast-or-source '())))
       ((eq? mode 'production-lir)
        (lambda (ast-or-source gfd)
          (cogen-lower-to-production-lir ast-or-source '())))
       ((eq? mode 'production-mir)
        (lambda (ast-or-source gfd)
          (cogen-lower-to-production-mir ast-or-source '())))
       ((eq? mode 'scheme-frontend)
        (lambda (forms gfd)
          ((cogen-scheme-frontend-hook) forms)))
       (else
        (lambda (ast-or-source gfd)
          (cogen-lower-ast ast-or-source interp-spec gfd runtime-model 0)))))))

;;; -----------------------------------------------------------------------
;;; 4. LIR Evaluation & Verification Engine
;;; -----------------------------------------------------------------------

;; Pure Scheme reference interpreter for LIR trees (Ground Truth for Cogen)
(define (lir-eval lir frame)
  (let ((n (if (ast-has-span? lir) (ast-strip-span lir) lir)))
    (case (car n)
      ((LIR-CONST)
       (cadr n))
      ((LIR-SLOT-REF)
       (let ((idx (cadr n)))
         (vector-ref frame idx)))
      ((LIR-SLOT-SET!)
       (let* ((idx (cadr n))
              (val (lir-eval (cadddr n) frame)))
         (vector-set! frame idx val)
         val))
      ((LIR-BINOP)
       (let ((op (cadr n))
             (lhs (lir-eval (caddr n) frame))
             (rhs (lir-eval (cadddr n) frame)))
         (case op
           ((+) (+ lhs rhs))
           ((-) (- lhs rhs))
           ((*) (* lhs rhs))
           ((/) (quotient lhs rhs))
           ((%) (modulo lhs rhs))
           ((==) (if (and (number? lhs) (number? rhs)) (= lhs rhs) (equal? lhs rhs)))
           ((!=) (if (and (number? lhs) (number? rhs)) (not (= lhs rhs)) (not (equal? lhs rhs))))
           ((<) (< lhs rhs))
           ((<=) (<= lhs rhs))
           ((>) (> lhs rhs))
           ((>=) (>= lhs rhs))
           ((AND and) (if (and (and lhs (not (eq? lhs 0)))
                               (and rhs (not (eq? rhs 0))))
                          1 0))
           ((OR or) (if (or (and lhs (not (eq? lhs 0)))
                            (and rhs (not (eq? rhs 0))))
                        1 0))
           (else (error "Unsupported LIR binop" op)))))
      ((LIR-UNOP)
       (let ((op (cadr n))
             (val (lir-eval (caddr n) frame)))
         (case op
           ((not) (if val #f #t))
           ((-) (- val))
           (else (error "Unsupported LIR unop" op)))))
      ((LIR-IF)
       (let ((cond-val (lir-eval (cadr n) frame)))
         (if (and cond-val (not (eq? cond-val 0)))
             (lir-eval (caddr n) frame)
             (lir-eval (cadddr n) frame))))
      ((LIR-SEQ)
       (let loop ((elts (cadr n)) (last-val #f))
         (if (null? elts)
             last-val
             (loop (cdr elts) (lir-eval (car elts) frame)))))
      ((LIR-RETURN)
       (lir-eval (cadr n) frame))
      (else
       (error "Unknown LIR node in lir-eval" n)))))

;;; -----------------------------------------------------------------------
;;; 5. Standalone Compiler Driver Source Synthesis & .rodata Embedding
;;; -----------------------------------------------------------------------

(define (object->string obj)
  (call-with-port (open-output-string)
    (lambda (p)
      (write obj p)
      (get-output-string p))))

;; Generates static bytecode / metadata byte representation for ELF .rodata embedding
(define (cogen-rodata-metadata-bytes text)
  (let* ((len (string-length text))
         (bv (make-bytevector len 0)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i (bitwise-and (char->integer (string-ref text i)) 255))
            (loop (+ i 1)))
          bv))))

(define (%cogen-trim-string s)
  (let* ((len (string-length s))
         (ws? (lambda (c) (or (char=? c #\space) (char=? c #\tab) (char=? c #\return)))))
    (let lskip ((i 0))
      (if (and (< i len) (ws? (string-ref s i)))
          (lskip (+ i 1))
          (let rskip ((j len))
            (if (and (> j i) (ws? (string-ref s (- j 1))))
                (rskip (- j 1))
                (substring s i j)))))))

(define (%cogen-string-find-char s ch start)
  (let ((len (string-length s)))
    (let loop ((i start))
      (cond
        ((>= i len) #f)
        ((char=? (string-ref s i) ch) i)
        (else (loop (+ i 1)))))))

(define (%cogen-split-lines text)
  (let ((len (string-length text)))
    (let loop ((i 0) (start 0) (acc '()))
      (if (>= i len)
          (reverse (if (< start len) (cons (substring text start len) acc) acc))
          (if (char=? (string-ref text i) #\newline)
              (loop (+ i 1) (+ i 1) (cons (substring text start i) acc))
              (loop (+ i 1) start acc))))))

(define (%cogen-extract-peg-rules grammar-text)
  (let ((lines (%cogen-split-lines grammar-text))
        (max-rules 512))
    (let loop ((ls lines) (cur-rule #f) (acc '()) (cnt 0))
      (cond
        ((or (null? ls) (>= cnt max-rules))
         (reverse acc))
        (else
         (let* ((line (%cogen-trim-string (car ls)))
                (len (string-length line)))
           (cond
             ((or (= len 0)
                  (char=? (string-ref line 0) #\#)
                  (char=? (string-ref line 0) #\;))
              (loop (cdr ls) cur-rule acc cnt))
             ;; PEP 617 alternative line: | body
             ((char=? (string-ref line 0) #\|)
              (let ((rhs (%cogen-trim-string (substring line 1 len))))
                (if (and cur-rule (> (string-length rhs) 0))
                    (loop (cdr ls) cur-rule (cons (cons cur-rule rhs) acc) (+ cnt 1))
                    (loop (cdr ls) cur-rule acc cnt))))
             ;; PEP 617 rule header: rule_name:
             ((char=? (string-ref line (- len 1)) #\:)
              (let ((lhs (%cogen-trim-string (substring line 0 (- len 1)))))
                (loop (cdr ls) (if (> (string-length lhs) 0) lhs cur-rule) acc cnt)))
             ;; Classic PEG rule: lhs = rhs
             (else
              (let ((eq-pos (%cogen-string-find-char line #\= 0)))
                (if (and eq-pos (> eq-pos 0))
                    (let ((lhs (%cogen-trim-string (substring line 0 eq-pos)))
                          (rhs (%cogen-trim-string (substring line (+ eq-pos 1) len))))
                      (if (> (string-length lhs) 0)
                          (loop (cdr ls)
                                #f
                                (cons (cons lhs rhs) acc)
                                (+ cnt 1))
                          (loop (cdr ls) #f acc cnt)))
                    (loop (cdr ls) cur-rule acc cnt)))))))))))

(define (%cogen-extract-interp-rules interp-text)
  (let ((port (open-input-string interp-text))
        (max-forms 1024))
    (let loop ((n 0) (rules '()))
      (if (>= n max-forms)
          (reverse rules)
          (let ((form (guard (e (else 'cogen-parse-stop))
                        (read port))))
            (cond
              ((or (eof-object? form) (eq? form 'cogen-parse-stop))
               (reverse rules))
              ((and (pair? form)
                    (eq? (car form) 'define)
                    (pair? (cdr form))
                    (symbol? (cadr form)))
               (loop (+ n 1) (cons (list 'fn (cadr form)) rules)))
              ((and (pair? form)
                    (eq? (car form) 'define)
                    (pair? (cdr form))
                    (pair? (cadr form))
                    (symbol? (caadr form)))
               (loop (+ n 1) (cons (list 'rule (caadr form)) rules)))
              (else
               (loop (+ n 1) rules))))))))

(define (%cogen-detect-syntax-style peg-rules grammar-text)
  (let loop ((rs peg-rules))
    (cond
      ((null? rs) 'auto)
      (else
       (let ((rhs (cdr (car rs))))
         (if (or (%cogen-string-find-char rhs #\( 0)
                 (%cogen-string-find-char grammar-text #\( 0))
             'auto
             'infix-or-auto))))))

(define (%cogen-lines xs)
  (let loop ((rem xs) (acc '()))
    (if (null? rem)
        (apply string-append (reverse acc))
        (loop (cdr rem) (cons "\n" (cons (car rem) acc))))))

;; Real PEG Parser Embedding Host Hooks (Issue #1455)
;; Keeps PEG_SOURCES out of proteus-codegen-preview.wasm (+0 B budget impact).
(define *cogen-peg-emitter-hook* (cons #f '()))
(define *cogen-peg-cli-ext-hook* (cons #f '()))
(define *cogen-embed-peg-parser-mode* (cons 'auto '()))

(define (cogen-register-peg-emitter-hook! fn)
  (set-car! *cogen-peg-emitter-hook* (if (procedure? fn) fn #f)))

(define (cogen-register-peg-cli-ext-hook! fn)
  (set-car! *cogen-peg-cli-ext-hook* (if (procedure? fn) fn #f)))

(define (cogen-embed-peg-parser-mode)
  (car *cogen-embed-peg-parser-mode*))

(define (set-cogen-embed-peg-parser-mode! mode)
  (if (memq mode '(auto always never))
      (begin (set-car! *cogen-embed-peg-parser-mode* mode) mode)
      (error "set-cogen-embed-peg-parser-mode!: invalid mode (expected auto, always, or never)" mode)))

;; Synthesizes complete Zero-Gauche pure Proteus Scheme source code for the standalone compiler CLI
(define (%cogen-emit-cli-source-impl grammar-text interp-rules runtime-model interp-path grammar-path entry-rule security-policy)
  (let* ((peg-rules (%cogen-extract-peg-rules grammar-text))
         (syntax-style (%cogen-detect-syntax-style peg-rules grammar-text))
         (safe-model (if (symbol? runtime-model) runtime-model 'tagging))
         (safe-entry (if (symbol? entry-rule) entry-rule 'entry))
         (safe-interp (if (string? interp-path) interp-path "<interpreter>"))
         (safe-gram (if (string? grammar-path) grammar-path "<grammar>"))
         (safe-policy (if (list? security-policy) security-policy #f))
         (peg-ext-fn (car *cogen-peg-cli-ext-hook*))
         (peg-ext (if (procedure? peg-ext-fn)
                      (peg-ext-fn grammar-text entry-rule (car *cogen-embed-peg-parser-mode*))
                      #f))
         (peg-embedded? (and (pair? peg-ext) (string? (car peg-ext))))
         (peg-prelude (if peg-embedded? (car peg-ext) "")))
       (%cogen-lines
        (list
         ";;; Generated Standalone AOT Compiler CLI by proteus-cogen"
         ";;; Conforms to DSN-33-22 §4.2, DSN-33-25 §2 & Issue #1134"
         ";;; Pure Proteus Scheme. Zero external dependencies. Standalone ELF64 ready."
         "(!allow-extern #t)"
         ""
         (string-append "(define *embedded-grammar-text* " (object->string grammar-text) ")")
         (string-append "(define *embedded-peg-rules* '" (object->string peg-rules) ")")
         (string-append "(define *embedded-interp-rules* '" (object->string interp-rules) ")")
         (string-append "(define *cogen-runtime-model* '" (symbol->string safe-model) ")")
         (string-append "(define *cogen-syntax-style* '" (symbol->string syntax-style) ")")
         (string-append "(define *cogen-interp-file* " (object->string safe-interp) ")")
         (string-append "(define *cogen-grammar-file* " (object->string safe-gram) ")")
         (string-append "(define *cogen-entry-rule* '" (symbol->string safe-entry) ")")
         (string-append "(define *cogen-embedded-security-policy* '" (object->string safe-policy) ")")
         "(define *cogen-cli-max-depth* 500)"
         "(define *cogen-max-array-elems* 4096)"
         "(define *cogen-default-loop-fuel* 10000)"
         "(define *cogen-max-loop-fuel* 1000000)"
         "(define (%cg-effective-fuel)"
         "  (let ((mf (if (list? *cogen-embedded-security-policy*)"
         "                (let ((h (assq 'max-fuel *cogen-embedded-security-policy*))) (if h (cdr h) #f))"
         "                #f)))"
         "    (cond ((not (and (integer? mf) (exact? mf) (> mf 0))) *cogen-default-loop-fuel*)"
         "          ((> mf *cogen-max-loop-fuel*) *cogen-max-loop-fuel*)"
         "          (else mf))))"
         "(define (%cg-arr-sym name)"
         "  (let ((raw (if (symbol? name) (symbol->string name) \"arr\")))"
         "    (if (not (%cg-valid-ident? raw #f))"
         "        (begin (display \"error[COGEN-INVALID-IDENT]: Unsafe array identifier (CWE-94)\\n\" (current-error-port)) (exit 2))"
         "        (string->symbol (string-append \"__arr_\" (symbol->string (%cg-c-ident name)))))))"
         ""
         ";;; --- Path & Security Guards (CWE-78, CWE-22) ---"
         "(define (%cg-safe-char? c)"
         "  (or (and (char>=? c #\\a) (char<=? c #\\z))"
         "      (and (char>=? c #\\A) (char<=? c #\\Z))"
         "      (and (char>=? c #\\0) (char<=? c #\\9))"
         "      (char=? c #\\_) (char=? c #\\-) (char=? c #\\.) (char=? c #\\/)))"
         "(define (%cg-valid-path? p)"
         "  (and (string? p) (> (string-length p) 0)"
         "       (let ((len (string-length p)))"
         "         (let loop ((i 0) (dots 0))"
         "           (if (= i len)"
         "               #t"
         "               (let ((c (string-ref p i)))"
         "                 (and (%cg-safe-char? c)"
         "                      (cond"
         "                        ((char=? c #\\.) (if (>= (+ dots 1) 2) #f (loop (+ i 1) (+ dots 1))))"
         "                        ((char=? c #\\/) (loop (+ i 1) 0))"
         "                        (else (loop (+ i 1) 0))))))))))"
         ""
         ";;; --- File I/O Helpers ---"
         "(define (%cg-read-file path)"
         "  (call-with-input-file path"
         "    (lambda (port)"
         "      (let loop ((acc '()))"
         "        (let ((c (read-char port)))"
         "          (if (eof-object? c)"
         "              (list->string (reverse acc))"
         "              (loop (cons c acc))))))))"
         "(define (%cg-write-file path content)"
         "  (call-with-output-file path"
         "    (lambda (port)"
         "      (display content port))))"
         "(define (%cg-stderr msg)"
         "  (display msg (current-error-port)))"
         "(define (%cg-str-starts-with? s prefix)"
         "  (let ((slen (string-length s)) (plen (string-length prefix)))"
         "    (and (>= slen plen)"
         "         (let loop ((i 0))"
         "           (or (= i plen)"
         "               (and (char=? (string-ref s i) (string-ref prefix i))"
         "                    (loop (+ i 1))))))))"
         "(define (%cg-obj->str obj)"
         "  (let ((p (open-output-string)))"
         "    (write obj p)"
         "    (get-output-string p)))"
         ""
         ";;; --- Dual Source Span Diagnostic Emission ---"
         "(define (%cg-code->cwe code)"
         "  (cond"
         "    ((eq? code 'AXIOM-SEC-003) \"CWE-208\")"
         "    ((eq? code 'COGEN-FUEL-EXCEEDED) \"CWE-835\")"
         "    ((eq? code 'COGEN-HEAP-FORBIDDEN) \"CWE-400\")"
         "    ((eq? code 'COGEN-POLICY-LOCKED) \"CWE-284\")"
         "    (else \"CWE-20\")))"
         "(define (%cg-emit-error! diag-fmt guest-file line col code msg interp-line interp-col)"
         "  (if (eq? diag-fmt 'sexpr)"
         "      (begin"
         "        (%cg-stderr"
         "          (%cg-obj->str"
         "            (list 'diagnostic"
         "                  (list 'code code)"
         "                  (list 'cwe (%cg-code->cwe code))"
         "                  (list 'level 'error)"
         "                  (list 'location (list 'file guest-file) (list 'line line) (list 'col col))"
         "                  (list 'dual-span (list 'interp-file *cogen-interp-file*) (list 'interp-line interp-line) (list 'interp-col interp-col))"
         "                  (list 'message msg))))"
         "        (%cg-stderr \"\\n\"))"
         "      (begin"
         "        (%cg-stderr (string-append guest-file \":\" (number->string line) \":\" (number->string col) \": error[\" (symbol->string code) \"]: \" msg \"\\n\"))"
         "        (%cg-stderr (string-append \"  note: evaluator context: \" *cogen-interp-file* \":\" (number->string interp-line) \":\" (number->string interp-col) \"\\n\")))))"
         ""
         ";;; --- Tokenizer with Exact (line, col) Span Tracking ---"
         "(define (%cg-ws? c) (or (char=? c #\\space) (char=? c #\\tab) (char=? c #\\newline) (char=? c #\\return)))"
         "(define (%cg-digit? c) (and (char>=? c #\\0) (char<=? c #\\9)))"
         "(define (%cg-ident-start? c)"
         "  (or (and (char>=? c #\\a) (char<=? c #\\z))"
         "      (and (char>=? c #\\A) (char<=? c #\\Z))"
         "      (char=? c #\\_) (char=? c #\\?) (char=? c #\\!)))"
         "(define (%cg-ident-cont? c)"
         "  (or (%cg-ident-start? c) (%cg-digit? c) (char=? c #\\-)))"
         "(define (%cg-make-tok kind val line col) (vector kind val line col))"
         "(define (%cg-tok-kind t) (vector-ref t 0))"
         "(define (%cg-tok-val t) (vector-ref t 1))"
         "(define (%cg-tok-line t) (vector-ref t 2))"
         "(define (%cg-tok-col t) (vector-ref t 3))"
         ""
         "(define (%cg-tokenize-infix src)"
         "  (let ((len (string-length src)))"
         "    (let loop ((i 0) (line 1) (col 1) (acc '()))"
         "      (if (>= i len)"
         "          (list 'ok (reverse acc))"
         "          (let ((c (string-ref src i)))"
         "            (cond"
         "              ((char=? c #\\newline) (loop (+ i 1) (+ line 1) 1 acc))"
         "              ((or (char=? c #\\space) (char=? c #\\tab) (char=? c #\\return))"
         "               (loop (+ i 1) line (+ col 1) acc))"
         "              ((char=? c #\\;) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'semi \";\" line col) acc)))"
         "              ((char=? c #\\() (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'lparen \"(\" line col) acc)))"
         "              ((char=? c #\\)) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'rparen \")\" line col) acc)))"
         "              ((char=? c #\\+) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '+ line col) acc)))"
         "              ((char=? c #\\-) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '- line col) acc)))"
         "              ((char=? c #\\*) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '* line col) acc)))"
         "              ((char=? c #\\/) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '/ line col) acc)))"
         "              ((char=? c #\\%) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '% line col) acc)))"
         "              ((char=? c #\\^) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op 'bxor line col) acc)))"
         "              ((char=? c #\\=)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\=))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op '== line col) acc))"
         "                   (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'eq \"=\" line col) acc))))"
         "              ((char=? c #\\!)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\=))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op '!= line col) acc))"
         "                   (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op 'not-op line col) acc))))"
         "              ((char=? c #\\&)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\&))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op 'and-op line col) acc))"
         "                   (list 'err line col (string-append \"Unexpected character '&' at \" (number->string line) \":\" (number->string col)))))"
         "              ((char=? c #\\|)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\|))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op 'or-op line col) acc))"
         "                   (list 'err line col (string-append \"Unexpected character '|' at \" (number->string line) \":\" (number->string col)))))"
         "              ((char=? c #\\?) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'qmark \"?\" line col) acc)))"
         "              ((char=? c #\\:) (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'colon \":\" line col) acc)))"
         "              ((char=? c #\\<)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\=))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op '<= line col) acc))"
         "                   (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '< line col) acc))))"
         "              ((char=? c #\\>)"
         "               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\=))"
         "                   (loop (+ i 2) line (+ col 2) (cons (%cg-make-tok 'op '>= line col) acc))"
         "                   (loop (+ i 1) line (+ col 1) (cons (%cg-make-tok 'op '> line col) acc))))"
         "              ((%cg-digit? c)"
         "               (let nloop ((j (+ i 1)))"
         "                 (if (and (< j len) (%cg-digit? (string-ref src j)))"
         "                     (nloop (+ j 1))"
         "                     (let ((num (string->number (substring src i j))))"
         "                       (loop j line (+ col (- j i)) (cons (%cg-make-tok 'num num line col) acc))))))"
         "              ((%cg-ident-start? c)"
         "               (let iloop ((j (+ i 1)))"
         "                 (if (and (< j len) (%cg-ident-cont? (string-ref src j)))"
         "                     (iloop (+ j 1))"
         "                     (let ((s (substring src i j)))"
         "                       (loop j line (+ col (- j i)) (cons (%cg-make-tok 'ident (string->symbol s) line col) acc))))))"
         "              (else"
         "               (list 'err line col (string-append \"Unexpected character '\" (string c) \"' in guest source\")))))))))"
         ""
         ";;; --- S-expression Span-Checked Guest Reader ---"
         "(define (%cg-first-nonws-pos src)"
         "  (let ((len (string-length src)))"
         "    (let loop ((i 0) (line 1) (col 1))"
         "      (if (>= i len)"
         "          (vector #f line col)"
         "          (let ((c (string-ref src i)))"
         "            (cond"
         "              ((char=? c #\\newline) (loop (+ i 1) (+ line 1) 1))"
         "              ((%cg-ws? c) (loop (+ i 1) line (+ col 1)))"
         "              ((char=? c #\\;)"
         "               (let skip ((j (+ i 1)))"
         "                 (if (or (>= j len) (char=? (string-ref src j) #\\newline))"
         "                     (loop j line (+ col (- j i)))"
         "                     (skip (+ j 1)))))"
         "              (else (vector c line col))))))))"
         ""
         "(define (%cg-find-sexpr-err-pos src)"
         "  (let ((len (string-length src)))"
         "    (let loop ((i 0) (line 1) (col 1) (depth 0) (open-l 1) (open-c 1))"
         "      (if (>= i len)"
         "          (if (> depth 0)"
         "              (list 'err open-l open-c \"Unclosed '(' in guest S-expression\")"
         "              (list 'err line col \"Malformed guest S-expression\"))"
         "          (let ((c (string-ref src i)))"
         "            (cond"
         "              ((char=? c #\\newline) (loop (+ i 1) (+ line 1) 1 depth open-l open-c))"
         "              ((char=? c #\\() (loop (+ i 1) line (+ col 1) (+ depth 1) (if (= depth 0) line open-l) (if (= depth 0) col open-c)))"
         "              ((char=? c #\\))"
         "               (if (= depth 0)"
         "                   (list 'err line col \"Unexpected closing ')' in guest S-expression\")"
         "                   (loop (+ i 1) line (+ col 1) (- depth 1) open-l open-c)))"
         "              (else (loop (+ i 1) line (+ col 1) depth open-l open-c))))))))"
         ""
         "(define (%cg-parse-sexpr-source src)"
         "  (let* ((port (open-input-string src))"
         "         (form (guard (e (else 'cg-read-err)) (read port))))"
         "    (if (or (eof-object? form) (eq? form 'cg-read-err))"
         "        (%cg-find-sexpr-err-pos src)"
         "        (let ((trail (guard (e (else 'cg-read-err)) (read port))))"
         "          (if (eq? trail 'cg-read-err)"
         "              (%cg-find-sexpr-err-pos src)"
         "              (if (eof-object? trail)"
         "                  (list 'ok form)"
         "                  (list 'ok (cons 'begin (cons form (list trail))))))))))"
         ""
         ";;; --- Infix/DSL Recursive-Descent Parser ---"
         "(define (%cg-peek ts) (if (null? ts) #f (car ts)))"
         "(define (%cg-parse-primary ts depth)"
         "  (if (> depth *cogen-cli-max-depth*)"
         "      (list 'err 1 1 \"Parser recursion depth limit exceeded (CWE-400)\")"
         "      (if (null? ts)"
         "          (list 'err 1 1 \"Unexpected end of input while parsing primary expression\")"
         "          (let* ((t (car ts)) (k (%cg-tok-kind t)) (v (%cg-tok-val t)))"
         "            (cond"
         "              ((eq? k 'num) (list 'ok v (cdr ts)))"
         "              ((eq? k 'ident)"
         "               (cond"
         "                 ((eq? v 'true) (list 'ok 1 (cdr ts)))"
         "                 ((eq? v 'false) (list 'ok 0 (cdr ts)))"
         "                 ((eq? v 'not)"
         "                  (let ((sub (%cg-parse-primary (cdr ts) (+ depth 1))))"
         "                    (if (eq? (car sub) 'err) sub (list 'ok (list 'not (cadr sub)) (caddr sub)))))"
         "                 ((eq? v 'let)"
         "                  (let ((r1 (cdr ts)))"
         "                    (if (or (null? r1) (not (eq? (%cg-tok-kind (car r1)) 'ident)))"
         "                        (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected identifier after 'let'\")"
         "                        (let ((var (%cg-tok-val (car r1))) (r2 (cdr r1)))"
         "                          (if (or (null? r2) (not (eq? (%cg-tok-kind (car r2)) 'eq)))"
         "                              (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected '=' after identifier in 'let'\")"
         "                              (let ((init-res (%cg-parse-expr (cdr r2) (+ depth 1))))"
         "                                (if (eq? (car init-res) 'err)"
         "                                    init-res"
         "                                    (let ((init-e (cadr init-res)) (r3 (caddr init-res)))"
         "                                      (if (or (null? r3) (not (eq? (%cg-tok-kind (car r3)) 'semi)))"
         "                                          (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected ';' after let initializer\")"
         "                                          (let ((body-res (%cg-parse-expr (cdr r3) (+ depth 1))))"
         "                                            (if (eq? (car body-res) 'err)"
         "                                                body-res"
         "                                                (list 'ok (list 'let (list (list var init-e)) (cadr body-res)) (caddr body-res)))))))))))))"
         "                 ((eq? v 'if)"
         "                  (let ((c-res (%cg-parse-expr (cdr ts) (+ depth 1))))"
         "                    (if (eq? (car c-res) 'err)"
         "                        c-res"
         "                        (let ((c-e (cadr c-res)) (r1 (caddr c-res)))"
         "                          (if (or (null? r1) (not (eq? (%cg-tok-kind (car r1)) 'ident)) (not (eq? (%cg-tok-val (car r1)) 'then)))"
         "                              (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected 'then' in if-expression\")"
         "                              (let ((t-res (%cg-parse-expr (cdr r1) (+ depth 1))))"
         "                                (if (eq? (car t-res) 'err)"
         "                                    t-res"
         "                                    (let ((t-e (cadr t-res)) (r2 (caddr t-res)))"
         "                                      (if (or (null? r2) (not (eq? (%cg-tok-kind (car r2)) 'ident)) (not (eq? (%cg-tok-val (car r2)) 'else)))"
         "                                          (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected 'else' in if-expression\")"
         "                                          (let ((e-res (%cg-parse-expr (cdr r2) (+ depth 1))))"
         "                                            (if (eq? (car e-res) 'err)"
         "                                                e-res"
         "                                                (list 'ok (list 'if c-e t-e (cadr e-res)) (caddr e-res)))))))))))))"
         "                 (else (list 'ok v (cdr ts)))))"
         "              ((and (eq? k 'op) (eq? v 'not-op))"
         "               (let ((sub (%cg-parse-primary (cdr ts) (+ depth 1))))"
         "                 (if (eq? (car sub) 'err) sub (list 'ok (list 'not (cadr sub)) (caddr sub)))))"
         "              ((and (eq? k 'op) (eq? v '-))"
         "               (let ((sub (%cg-parse-primary (cdr ts) (+ depth 1))))"
         "                 (if (eq? (car sub) 'err) sub (list 'ok (list '- 0 (cadr sub)) (caddr sub)))))"
         "              ((eq? k 'lparen)"
         "               (let ((sub (%cg-parse-expr (cdr ts) (+ depth 1))))"
         "                 (if (eq? (car sub) 'err)"
         "                     sub"
         "                     (let ((rem (caddr sub)))"
         "                       (if (and (pair? rem) (eq? (%cg-tok-kind (car rem)) 'rparen))"
         "                           (list 'ok (cadr sub) (cdr rem))"
         "                           (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected matching ')'\"))))))"
         "              (else (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Unexpected token in guest expression\")))))))"
         ""
         "(define (%cg-parse-mul ts depth)"
         "  (let ((lhs-res (%cg-parse-primary ts depth)))"
         "    (if (eq? (car lhs-res) 'err)"
         "        lhs-res"
         "        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))"
         "          (let ((t (%cg-peek rem)))"
         "            (if (and t (eq? (%cg-tok-kind t) 'op) (memq (%cg-tok-val t) '(* / %)))"
         "                (let ((op (%cg-tok-val t)) (rhs-res (%cg-parse-primary (cdr rem) depth)))"
         "                  (if (eq? (car rhs-res) 'err) rhs-res (loop (list op lhs (cadr rhs-res)) (caddr rhs-res))))"
         "                (list 'ok lhs rem)))))))"
         ""
         "(define (%cg-parse-add ts depth)"
         "  (let ((lhs-res (%cg-parse-mul ts depth)))"
         "    (if (eq? (car lhs-res) 'err)"
         "        lhs-res"
         "        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))"
         "          (let ((t (%cg-peek rem)))"
         "            (if (and t (eq? (%cg-tok-kind t) 'op) (memq (%cg-tok-val t) '(+ - bxor)))"
         "                (let ((op (%cg-tok-val t)) (rhs-res (%cg-parse-mul (cdr rem) depth)))"
         "                  (if (eq? (car rhs-res) 'err) rhs-res (loop (list op lhs (cadr rhs-res)) (caddr rhs-res))))"
         "                (list 'ok lhs rem)))))))"
         ""
         "(define (%cg-parse-cmp ts depth)"
         "  (let ((lhs-res (%cg-parse-add ts depth)))"
         "    (if (eq? (car lhs-res) 'err)"
         "        lhs-res"
         "        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))"
         "          (let ((t (%cg-peek rem)))"
         "            (if (and t (eq? (%cg-tok-kind t) 'op) (memq (%cg-tok-val t) '(== != < <= > >=)))"
         "                (let ((op (%cg-tok-val t)) (rhs-res (%cg-parse-add (cdr rem) depth)))"
         "                  (if (eq? (car rhs-res) 'err) rhs-res (loop (list op lhs (cadr rhs-res)) (caddr rhs-res))))"
         "                (list 'ok lhs rem)))))))"
         ""
         "(define (%cg-parse-and ts depth)"
         "  (let ((lhs-res (%cg-parse-cmp ts depth)))"
         "    (if (eq? (car lhs-res) 'err)"
         "        lhs-res"
         "        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))"
         "          (let ((t (%cg-peek rem)))"
         "            (if (and t (or (and (eq? (%cg-tok-kind t) 'op) (eq? (%cg-tok-val t) 'and-op))"
         "                           (and (eq? (%cg-tok-kind t) 'ident) (or (eq? (%cg-tok-val t) 'and) (eq? (%cg-tok-val t) 'AND)))))"
         "                (let ((rhs-res (%cg-parse-cmp (cdr rem) depth)))"
         "                  (if (eq? (car rhs-res) 'err) rhs-res (loop (list 'and lhs (cadr rhs-res)) (caddr rhs-res))))"
         "                (list 'ok lhs rem)))))))"
         ""
         "(define (%cg-parse-or ts depth)"
         "  (let ((lhs-res (%cg-parse-and ts depth)))"
         "    (if (eq? (car lhs-res) 'err)"
         "        lhs-res"
         "        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))"
         "          (let ((t (%cg-peek rem)))"
         "            (if (and t (or (and (eq? (%cg-tok-kind t) 'op) (eq? (%cg-tok-val t) 'or-op))"
         "                           (and (eq? (%cg-tok-kind t) 'ident) (or (eq? (%cg-tok-val t) 'or) (eq? (%cg-tok-val t) 'OR)))))"
         "                (let ((rhs-res (%cg-parse-and (cdr rem) depth)))"
         "                  (if (eq? (car rhs-res) 'err) rhs-res (loop (list 'or lhs (cadr rhs-res)) (caddr rhs-res))))"
         "                (list 'ok lhs rem)))))))"
         ""
         "(define (%cg-parse-expr ts depth)"
         "  (if (> depth *cogen-cli-max-depth*)"
         "      (list 'err 1 1 \"Parser recursion depth limit exceeded (CWE-400)\")"
         "      (let ((cond-res (%cg-parse-or ts (+ depth 1))))"
         "        (if (eq? (car cond-res) 'err)"
         "            cond-res"
         "            (let ((rem (caddr cond-res))"
         "                  (t (%cg-peek (caddr cond-res))))"
         "              (if (and t (eq? (%cg-tok-kind t) 'qmark))"
         "                  (let ((then-res (%cg-parse-expr (cdr rem) (+ depth 1))))"
         "                    (if (eq? (car then-res) 'err)"
         "                        then-res"
         "                        (let ((rem2 (caddr then-res))"
         "                              (t2 (%cg-peek (caddr then-res))))"
         "                          (if (and t2 (eq? (%cg-tok-kind t2) 'colon))"
         "                              (let ((else-res (%cg-parse-expr (cdr rem2) (+ depth 1))))"
         "                                (if (eq? (car else-res) 'err)"
         "                                    else-res"
         "                                    (list 'ok (list 'if (cadr cond-res) (cadr then-res) (cadr else-res)) (caddr else-res))))"
         "                              (list 'err (%cg-tok-line t) (%cg-tok-col t) \"Expected ':' in ternary expression\")))))"
         "                  cond-res))))))"
         ""
         "(define (%cg-looks-like-sexpr? src)"
         "  (let* ((len (string-length src))"
         "         (head (%cg-first-nonws-pos src))"
         "         (first-ch (vector-ref head 0)))"
         "    (cond"
         "      ((not first-ch) #f)"
         "      ((char=? first-ch #\\#) #t)"
         "      ((not (char=? first-ch #\\()) #f)"
         "      (else"
         "       (let find-lp ((i 0))"
         "         (cond"
         "           ((>= i len) #f)"
         "           ((char=? (string-ref src i) #\\()"
         "            (let skip ((j (+ i 1)))"
         "              (cond"
         "                ((>= j len) #f)"
         "                ((%cg-ws? (string-ref src j)) (skip (+ j 1)))"
         "                (else"
         "                 (let tok ((k j))"
         "                   (if (and (< k len)"
         "                            (not (%cg-ws? (string-ref src k)))"
         "                            (not (char=? (string-ref src k) #\\())"
         "                            (not (char=? (string-ref src k) #\\)))"
         "                            (not (char=? (string-ref src k) #\\;)))"
         "                       (tok (+ k 1))"
         "                       (let ((hd (substring src j k)))"
         "                         (if (member hd '(\"+\" \"-\" \"*\" \"/\" \"%\" \"=\" \"==\" \"!=\" \"<\" \"<=\" \">\" \">=\""
         "                                          \"and\" \"or\" \"not\" \"if\" \"let\" \"let*\" \"begin\" \"seq\""
         "                                          \"bxor\" \"band\" \"bor\" \"while\" \"letrec\" \"loop\""
         "                                          \"table-ref\" \"vector-ref\" \"cons\" \"list\" \"vector\""
         "                                          \"make-vector\" \"make-string\" \"make-bytevector\""
         "                                          \"array-alloc\" \"array-ref\" \"array-set!\" \"vector-set!\""
         "                                          \"set!\" \"assign\" \"if-anf\" \"let-anf\" \"let-call\""
         "                                          \"define\" \"lambda\" \"cond\" \"case\"))"
         "                             (let scan ((p j) (depth 1))"
         "                               (cond"
         "                                 ((>= p len) #t)"
         "                                 ((= depth 0)"
         "                                  (let tail ((q p))"
         "                                    (cond"
         "                                      ((>= q len) #t)"
         "                                      ((%cg-ws? (string-ref src q)) (tail (+ q 1)))"
         "                                      (else (let ((tc (string-ref src q)))"
         "                                              (char=? tc #\\())))))"
         "                                 ((char=? (string-ref src p) #\\() (scan (+ p 1) (+ depth 1)))"
         "                                 ((char=? (string-ref src p) #\\)) (scan (+ p 1) (- depth 1)))"
         "                                 (else (scan (+ p 1) depth))))"
         "                             #f))))))))"
         "           (else (find-lp (+ i 1)))))))))"
         ""
         "(define (%cg-parse-guest src)"
         "  (let* ((head (%cg-first-nonws-pos src)) (first-ch (vector-ref head 0)))"
         "    (cond"
         "      ((not first-ch) (list 'err (vector-ref head 1) (vector-ref head 2) \"Empty guest source file\"))"
         "      ((%cg-looks-like-sexpr? src)"
         "       (%cg-parse-sexpr-source src))"
         "      (else"
         "       (let ((tok-res (%cg-tokenize-infix src)))"
         "         (if (eq? (car tok-res) 'err)"
         "             tok-res"
         "             (let ((p-res (%cg-parse-expr (cadr tok-res) 0)))"
         "               (if (eq? (car p-res) 'err)"
         "                   p-res"
         "                   (if (null? (caddr p-res))"
         "                       (list 'ok (cadr p-res))"
         "                       (let ((bad (car (caddr p-res))))"
         "                         (list 'err (%cg-tok-line bad) (%cg-tok-col bad) \"Unexpected trailing tokens in guest source\")))))))))))"
         ""
         ";;; --- Tower Collapse Specializer (Now-stage folding + Later-stage static slots) ---"
         "(define (%cg-env-lookup env sym)"
         "  (let loop ((xs env))"
         "    (cond"
         "      ((null? xs) #f)"
         "      ((eq? (car (car xs)) sym) (car xs))"
         "      (else (loop (cdr xs))))))"
         ""
         "(define (%cg-alloc-slot! slots-box name)"
         "  (let* ((xs (car slots-box))"
         "         (idx (let find ((cur xs) (i 0))"
         "                (cond ((null? cur) #f) ((eq? (car cur) name) i) (else (find (cdr cur) (+ i 1)))))))"
         "    (if idx"
         "        idx"
         "        (let ((new-idx (length xs)))"
         "          (set-car! slots-box (append xs (list name)))"
         "          new-idx))))"
         ""
         "(define (%cg-bool-val x) (if (and x (not (eq? x 0))) 1 0))"
         "(define (%cg-fold-binop op l r)"
         "  (case op"
         "    ((+) (+ l r)) ((-) (- l r)) ((*) (* l r))"
         "    ((/) (if (= r 0) (list 'LIR-BINOP '/ (list 'LIR-CONST l) (list 'LIR-CONST r)) (quotient l r)))"
         "    ((%) (if (= r 0) (list 'LIR-BINOP '% (list 'LIR-CONST l) (list 'LIR-CONST r)) (modulo l r)))"
         "    ((== =) (if (= l r) 1 0)) ((!=) (if (= l r) 0 1))"
         "    ((<) (if (< l r) 1 0)) ((<=) (if (<= l r) 1 0))"
         "    ((>) (if (> l r) 1 0)) ((>=) (if (>= l r) 1 0))"
         "    ((and AND) (if (and (not (= l 0)) (not (= r 0))) 1 0))"
         "    ((or OR) (if (or (not (= l 0)) (not (= r 0))) 1 0))"
         "    ((bxor) (bitwise-xor l r))"
         "    ((band) (bitwise-and l r))"
         "    ((bor) (bitwise-ior l r))"
         "    (else #f)))"
         ""
         "(define (%cg-specialize node env slots-box depth)"
         "  (if (> depth *cogen-cli-max-depth*)"
         "      (error \"Direct Cogen lowering recursion limit exceeded (CWE-400)\" depth)"
         "      (cond"
         "        ((number? node) (list 'LIR-CONST node))"
         "        ((boolean? node) (list 'LIR-CONST (if node 1 0)))"
         "        ((symbol? node)"
         "         (let ((hit (%cg-env-lookup env node)))"
         "           (if hit"
         "               (cdr hit)"
         "               (let ((idx (%cg-alloc-slot! slots-box node)))"
         "                 (list 'LIR-SLOT-REF idx node)))))"
         "        ((pair? node)"
         "         (let ((tag (car node)))"
         "           (cond"
         "             ((and (eq? tag '-) (pair? (cdr node)) (null? (cddr node)))"
         "              (let ((o (%cg-specialize (cadr node) env slots-box (+ depth 1))))"
         "                (if (and (eq? (car o) 'LIR-CONST) (number? (cadr o)))"
         "                    (list 'LIR-CONST (- 0 (cadr o)))"
         "                    (list 'LIR-BINOP '- (list 'LIR-CONST 0) o))))"
         "             ((memq tag '(+ - * / % == != = < <= > >= and AND or OR bxor band bor))"
         "              (let* ((l (%cg-specialize (cadr node) env slots-box (+ depth 1)))"
         "                     (r (%cg-specialize (caddr node) env slots-box (+ depth 1))))"
         "                (if (and (eq? (car l) 'LIR-CONST) (eq? (car r) 'LIR-CONST)"
         "                         (number? (cadr l)) (number? (cadr r)))"
         "                    (let ((folded (%cg-fold-binop tag (cadr l) (cadr r))))"
         "                      (if (number? folded) (list 'LIR-CONST folded) (list 'LIR-BINOP tag l r)))"
         "                    (list 'LIR-BINOP (if (eq? tag '=) '== tag) l r))))"
         "             ((eq? tag 'not)"
         "              (let ((o (%cg-specialize (cadr node) env slots-box (+ depth 1))))"
         "                (if (and (eq? (car o) 'LIR-CONST) (number? (cadr o)))"
         "                    (list 'LIR-CONST (if (= (cadr o) 0) 1 0))"
         "                    (list 'LIR-UNOP 'not o))))"
         "             ((memq tag '(if if-anf))"
         "              (let ((c (%cg-specialize (cadr node) env slots-box (+ depth 1))))"
         "                (if (and (eq? (car c) 'LIR-CONST) (number? (cadr c)))"
         "                    (if (not (= (cadr c) 0))"
         "                        (%cg-specialize (caddr node) env slots-box (+ depth 1))"
         "                        (if (pair? (cdddr node))"
         "                            (%cg-specialize (cadddr node) env slots-box (+ depth 1))"
         "                            (list 'LIR-CONST 0)))"
         "                    (list 'LIR-IF c"
         "                          (%cg-specialize (caddr node) env slots-box (+ depth 1))"
         "                          (if (pair? (cdddr node))"
         "                              (%cg-specialize (cadddr node) env slots-box (+ depth 1))"
         "                              (list 'LIR-CONST 0))))))"
         "             ((memq tag '(let let* let-anf let-call))"
         "              (let loop ((bs (cadr node)) (cur-env env) (sets '()))"
         "                (if (null? bs)"
         "                    (let* ((body-nodes (map (lambda (e) (%cg-specialize e cur-env slots-box (+ depth 1))) (cddr node)))"
         "                           (all-elts (append (reverse sets) body-nodes)))"
         "                      (if (and (pair? all-elts) (null? (cdr all-elts)))"
         "                          (car all-elts)"
         "                          (list 'LIR-SEQ all-elts)))"
         "                    (let* ((b (car bs)) (v (car b))"
         "                           (val-lir (%cg-specialize (cadr b) (if (eq? tag 'let*) cur-env env) slots-box (+ depth 1))))"
         "                      (if (eq? (car val-lir) 'LIR-CONST)"
         "                          (loop (cdr bs) (cons (cons v val-lir) cur-env) sets)"
         "                          (let ((idx (%cg-alloc-slot! slots-box v)))"
         "                            (loop (cdr bs) (cons (cons v (list 'LIR-SLOT-REF idx v)) cur-env)"
         "                                  (cons (list 'LIR-SLOT-SET! idx v val-lir) sets))))))))"
         "             ((memq tag '(assign set!))"
         "              (let* ((v (cadr node))"
         "                     (idx (%cg-alloc-slot! slots-box v))"
         "                     (val-lir (%cg-specialize (caddr node) env slots-box (+ depth 1))))"
         "                (list 'LIR-SLOT-SET! idx v val-lir)))"
         "             ((memq tag '(begin seq))"
         "              (let ((elts (map (lambda (e) (%cg-specialize e env slots-box (+ depth 1))) (cdr node))))"
         "                (if (and (pair? elts) (null? (cdr elts)))"
         "                    (car elts)"
         "                    (list 'LIR-SEQ elts))))"
         "             ((eq? tag 'while)"
         "              (let* ((cond-lir (if (pair? (cdr node)) (%cg-specialize (cadr node) env slots-box (+ depth 1)) (list 'LIR-CONST 0)))"
         "                     (body-nodes (if (and (pair? (cdr node)) (pair? (cddr node)))"
         "                                     (map (lambda (e) (%cg-specialize e env slots-box (+ depth 1))) (cddr node))"
         "                                     (list (list 'LIR-CONST 0))))"
         "                     (body-lir (if (and (pair? body-nodes) (null? (cdr body-nodes))) (car body-nodes) (list 'LIR-SEQ body-nodes))))"
         "                (list 'LIR-LOOP cond-lir body-lir (%cg-effective-fuel))))"
         "             ((memq tag '(letrec loop))"
         "              (let* ((body-nodes (map (lambda (e) (%cg-specialize e env slots-box (+ depth 1))) (cdr node)))"
         "                     (body-lir (if (and (pair? body-nodes) (null? (cdr body-nodes))) (car body-nodes) (list 'LIR-SEQ body-nodes))))"
         "                (list 'LIR-LOOP (list 'LIR-CONST 1) body-lir (%cg-effective-fuel))))"
         "             ((eq? tag 'array-alloc)"
         "              (let* ((name (cadr node)) (sz (caddr node)))"
         "                (if (or (not (integer? sz)) (not (exact? sz)) (<= sz 0) (> sz *cogen-max-array-elems*))"
         "                    (begin (display \"error[COGEN-BOUNDS-ERROR]: Invalid array size (CWE-400)\\n\" (current-error-port)) (exit 2)))"
         "                (list 'LIR-MEM-ALLOC name sz"
         "                      (map (lambda (e) (%cg-specialize e env slots-box (+ depth 1))) (cdddr node)))))"
         "             ((memq tag '(array-ref table-ref vector-ref))"
         "              (list 'LIR-MEM-REF (cadr node) (%cg-specialize (caddr node) env slots-box (+ depth 1)) 0))"
         "             ((memq tag '(array-set! vector-set!))"
         "              (list 'LIR-MEM-SET! (cadr node)"
         "                    (%cg-specialize (caddr node) env slots-box (+ depth 1))"
         "                    (%cg-specialize (cadddr node) env slots-box (+ depth 1)) 0))"
         "             ((memq tag '(cons list vector make-vector make-string make-bytevector))"
         "              (list 'LIR-ALLOC tag (map (lambda (e) (%cg-specialize e env slots-box (+ depth 1))) (cdr node))))"
         "             (else (list 'LIR-CONST 0)))))"
         "        (else (list 'LIR-CONST 0)))))"
         ""
         ";;; --- LIR Reference Evaluator ---"
         "(define (%cg-mem-lookup mem-box name)"
         "  (let ((h (assq name (car mem-box))))"
         "    (if h (cdr h) (begin (display \"error[COGEN-BOUNDS-ERROR]: Unbound array (CWE-125)\\n\" (current-error-port)) (exit 2)))))"
         "(define (%cg-lir-eval-ex n frame mem-box)"
         "  (case (car n)"
         "    ((LIR-CONST) (cadr n))"
         "    ((LIR-SLOT-REF) (vector-ref frame (cadr n)))"
         "    ((LIR-SLOT-SET!) (let ((v (%cg-lir-eval-ex (cadddr n) frame mem-box))) (vector-set! frame (cadr n) v) v))"
         "    ((LIR-UNOP) (let ((v (%cg-lir-eval-ex (caddr n) frame mem-box))) (if (= v 0) 1 0)))"
         "    ((LIR-BINOP)"
         "     (let ((l (%cg-lir-eval-ex (caddr n) frame mem-box)) (r (%cg-lir-eval-ex (cadddr n) frame mem-box)))"
         "       (%cg-fold-binop (cadr n) l r)))"
         "    ((LIR-IF)"
         "     (if (not (= (%cg-lir-eval-ex (cadr n) frame mem-box) 0))"
         "         (%cg-lir-eval-ex (caddr n) frame mem-box)"
         "         (%cg-lir-eval-ex (cadddr n) frame mem-box)))"
         "    ((LIR-SEQ)"
         "     (let loop ((xs (cadr n)) (last 0))"
         "       (if (null? xs) last (loop (cdr xs) (%cg-lir-eval-ex (car xs) frame mem-box)))))"
         "    ((LIR-LOOP)"
         "     (if (pair? (cddr n))"
         "         (let ((cond-lir (cadr n)) (body-lir (caddr n))"
         "               (fuel (if (and (pair? (cdddr n)) (integer? (cadddr n))) (cadddr n) (%cg-effective-fuel))))"
         "           (let loop ((rem fuel))"
         "             (if (not (= (%cg-lir-eval-ex cond-lir frame mem-box) 0))"
         "                 (if (<= rem 0)"
         "                     (begin (display \"error[COGEN-FUEL-EXCEEDED]: Loop fuel limit exceeded (CWE-400)\\n\" (current-error-port)) (exit 2))"
         "                     (begin (%cg-lir-eval-ex body-lir frame mem-box) (loop (- rem 1))))"
         "                 0)))"
         "         (begin (display \"error[COGEN-FUEL-EXCEEDED]: Unbounded loop rejected (CWE-400)\\n\" (current-error-port)) (exit 2))))"
         "    ((LIR-MEM-ALLOC)"
         "     (let ((name (cadr n)) (sz (caddr n)) (inits (cadddr n)))"
         "       (if (or (not (integer? sz)) (not (exact? sz)) (<= sz 0) (> sz *cogen-max-array-elems*))"
         "           (begin (display \"error[COGEN-BOUNDS-ERROR]: Invalid array size (CWE-400)\\n\" (current-error-port)) (exit 2)))"
         "       (let ((v (make-vector sz 0)))"
         "         (let fill ((xs inits) (i 0))"
         "           (if (and (pair? xs) (< i sz))"
         "               (begin (vector-set! v i (%cg-lir-eval-ex (car xs) frame mem-box)) (fill (cdr xs) (+ i 1)))))"
         "         (set-car! mem-box (cons (cons name v) (car mem-box)))"
         "         0)))"
         "    ((LIR-MEM-REF)"
         "     (let* ((v (%cg-mem-lookup mem-box (cadr n)))"
         "            (i (%cg-lir-eval-ex (caddr n) frame mem-box)))"
         "       (if (or (< i 0) (>= i (vector-length v)))"
         "           (begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "           (vector-ref v i))))"
         "    ((LIR-MEM-SET!)"
         "     (let* ((v (%cg-mem-lookup mem-box (cadr n)))"
         "            (i (%cg-lir-eval-ex (caddr n) frame mem-box))"
         "            (val (%cg-lir-eval-ex (cadddr n) frame mem-box)))"
         "       (if (or (< i 0) (>= i (vector-length v)))"
         "           (begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "           (begin (vector-set! v i val) val))))"
         "    ((LIR-FUEL-GUARD) (%cg-lir-eval-ex (caddr n) frame mem-box))"
         "    (else 0)))"
         "(define (%cg-lir-eval n frame)"
         "  (%cg-lir-eval-ex n frame (cons '() '())))"
         ""
         ";;; --- Tower-Collapsed Code Emitters (Scheme / C99) ---"
         "(define (%cg-collect-mem-allocs n acc-box)"
         "  (if (pair? n)"
         "      (case (car n)"
         "        ((LIR-MEM-ALLOC)"
         "         (let ((name (cadr n)) (sz (caddr n)))"
         "           (if (or (not (integer? sz)) (not (exact? sz)) (<= sz 0) (> sz *cogen-max-array-elems*))"
         "               (begin (display \"error[COGEN-BOUNDS-ERROR]: Invalid array size (CWE-400)\\n\" (current-error-port)) (exit 2)))"
         "           (if (not (assq name (car acc-box)))"
         "               (set-car! acc-box (cons (cons name sz) (car acc-box))))"
         "           (for-each (lambda (e) (%cg-collect-mem-allocs e acc-box)) (cadddr n))))"
         "        ((LIR-SEQ) (for-each (lambda (e) (%cg-collect-mem-allocs e acc-box)) (cadr n)))"
         "        ((LIR-LOOP)"
         "         (if (pair? (cddr n))"
         "             (begin (%cg-collect-mem-allocs (cadr n) acc-box) (%cg-collect-mem-allocs (caddr n) acc-box))"
         "             (for-each (lambda (e) (%cg-collect-mem-allocs e acc-box)) (cadr n))))"
         "        ((LIR-IF)"
         "         (%cg-collect-mem-allocs (cadr n) acc-box) (%cg-collect-mem-allocs (caddr n) acc-box) (%cg-collect-mem-allocs (cadddr n) acc-box))"
         "        ((LIR-BINOP) (%cg-collect-mem-allocs (caddr n) acc-box) (%cg-collect-mem-allocs (cadddr n) acc-box))"
         "        ((LIR-UNOP) (%cg-collect-mem-allocs (caddr n) acc-box))"
         "        ((LIR-SLOT-SET!) (%cg-collect-mem-allocs (cadddr n) acc-box))"
         "        ((LIR-MEM-REF) (%cg-collect-mem-allocs (caddr n) acc-box))"
         "        ((LIR-MEM-SET!) (%cg-collect-mem-allocs (caddr n) acc-box) (%cg-collect-mem-allocs (cadddr n) acc-box))"
         "        ((LIR-FUEL-GUARD) (%cg-collect-mem-allocs (caddr n) acc-box))"
         "        (else #f))))"
         "(define (%cg-lir->scheme n)"
         "  (case (car n)"
         "    ((LIR-CONST) (cadr n))"
         "    ((LIR-SLOT-REF) (list 'vector-ref '__slots (cadr n)))"
         "    ((LIR-SLOT-SET!) (list 'vector-set! '__slots (cadr n) (%cg-lir->scheme (cadddr n))))"
         "    ((LIR-UNOP) (list 'if (list '= (%cg-lir->scheme (caddr n)) 0) 1 0))"
         "    ((LIR-BINOP)"
         "     (let ((op (cadr n)) (l (%cg-lir->scheme (caddr n))) (r (%cg-lir->scheme (cadddr n))))"
         "       (cond"
         "         ((memq op '(+ - *)) (list op l r))"
         "         ((eq? op '/) (list 'quotient l r))"
         "         ((eq? op '%) (list 'modulo l r))"
         "         ((eq? op '==) (list 'if (list '= l r) 1 0))"
         "         ((eq? op '!=) (list 'if (list '= l r) 0 1))"
         "         ((memq op '(< <= > >=)) (list 'if (list op l r) 1 0))"
         "         ((memq op '(and AND)) (list 'if (list 'and (list 'not (list '= l 0)) (list 'not (list '= r 0))) 1 0))"
         "         ((memq op '(or OR)) (list 'if (list 'or (list 'not (list '= l 0)) (list 'not (list '= r 0))) 1 0))"
         "         ((eq? op 'bxor) (list 'bitwise-xor l r))"
         "         ((eq? op 'band) (list 'bitwise-and l r))"
         "         ((eq? op 'bor) (list 'bitwise-ior l r))"
         "         (else 0))))"
         "    ((LIR-IF) (list 'if (list 'not (list '= (%cg-lir->scheme (cadr n)) 0)) (%cg-lir->scheme (caddr n)) (%cg-lir->scheme (cadddr n))))"
         "    ((LIR-SEQ) (cons 'begin (map %cg-lir->scheme (cadr n))))"
         "    ((LIR-LOOP)"
         "     (if (pair? (cddr n))"
         "         (let ((c (%cg-lir->scheme (cadr n))) (b (%cg-lir->scheme (caddr n)))"
         "               (fl (if (and (pair? (cdddr n)) (integer? (cadddr n))) (cadddr n) (%cg-effective-fuel))))"
         "           (list 'let '__cg_loop (list (list '__cg_fuel fl))"
         "                 (list 'if (list 'not (list '= c 0))"
         "                       (list 'if (list '<= '__cg_fuel 0)"
         "                             '(begin (display \"error[COGEN-FUEL-EXCEEDED]: Loop fuel limit exceeded (CWE-400)\\n\" (current-error-port)) (exit 2))"
         "                             (list 'begin b '(__cg_loop (- __cg_fuel 1))))"
         "                       0)))"
         "         '(begin (display \"error[COGEN-FUEL-EXCEEDED]: Unbounded loop rejected (CWE-400)\\n\" (current-error-port)) (exit 2))))"
         "    ((LIR-MEM-ALLOC)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (inits (cadddr n)))"
         "       (let lp ((xs inits) (i 0) (acc '()))"
         "         (if (null? xs)"
         "             (cons 'begin (reverse (cons 0 acc)))"
         "             (lp (cdr xs) (+ i 1) (cons (list 'vector-set! asym i (%cg-lir->scheme (car xs))) acc))))))"
         "    ((LIR-MEM-REF)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (idx (%cg-lir->scheme (caddr n))))"
         "       (list 'let (list (list '__cg_i idx))"
         "             (list 'if (list 'or (list '< '__cg_i 0) (list '>= '__cg_i (list 'vector-length asym)))"
         "                   '(begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "                   (list 'vector-ref asym '__cg_i)))))"
         "    ((LIR-MEM-SET!)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (idx (%cg-lir->scheme (caddr n))) (val (%cg-lir->scheme (cadddr n))))"
         "       (list 'let (list (list '__cg_i idx) (list '__cg_v val))"
         "             (list 'if (list 'or (list '< '__cg_i 0) (list '>= '__cg_i (list 'vector-length asym)))"
         "                   '(begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "                   (list 'begin (list 'vector-set! asym '__cg_i '__cg_v) '__cg_v)))))"
         "    ((LIR-FUEL-GUARD) (%cg-lir->scheme (caddr n)))"
         "    (else 0)))"
         ""
         "(define (%cg-emit-scheme-program lir slot-count)"
         "  (let* ((mem-box (cons '() '()))"
         "         (_m (%cg-collect-mem-allocs lir mem-box))"
         "         (mems (reverse (car mem-box)))"
         "         (body (%cg-lir->scheme lir))"
         "         (mem-binds (map (lambda (p) (list (%cg-arr-sym (car p)) (list 'make-vector (cdr p) 0))) mems))"
         "         (wrapped-body (if (null? mem-binds) body (list 'let mem-binds body))))"
         "    (string-append"
         "      \";;; Tower-Collapsed Guest Program (Pure Residual Scheme)\\n\""
         "      (if (> slot-count 0)"
         "          (%cg-obj->str"
         "            (list 'let (list (list '__slots (list 'make-vector slot-count 0)))"
         "                  (list 'let 'loop (list (list 'xs '(cdr (command-line))) (list 'i 0))"
         "                        (list 'if (list 'and '(pair? xs) (list '< 'i slot-count))"
         "                              (list 'begin"
         "                                    (list 'let (list (list 'n '(string->number (car xs))))"
         "                                          (list 'if (list 'and 'n '(integer? n)) '(vector-set! __slots i n)))"
         "                                    '(loop (cdr xs) (+ i 1)))))"
         "                  (list 'begin (list 'display wrapped-body) (list 'newline))))"
         "          (%cg-obj->str (list 'begin (list 'display wrapped-body) (list 'newline))))"
         "      \"\\n\")))"
         ""
         "(define (%cg-valid-ident? s allow-dot?)"
         "  (if (not (string? s))"
         "      #f"
         "      (let ((len (string-length s)))"
         "        (and (> len 0) (<= len 64)"
         "             (%cg-ident-start? (string-ref s 0))"
         "             (let loop ((i 1) (prev-dot? #f))"
         "               (if (>= i len)"
         "                   (not prev-dot?)"
         "                   (let ((c (string-ref s i)))"
         "                     (cond"
         "                       ((and allow-dot? (char=? c #\\.))"
         "                        (if prev-dot? #f (loop (+ i 1) #t)))"
         "                       ((%cg-ident-cont? c) (loop (+ i 1) #f))"
         "                       (else #f)))))))))"
         ""
         "(define (%cg-c-ident sym)"
         "  (let* ((s (symbol->string sym)) (len (string-length s)) (out (make-string len)))"
         "    (let loop ((i 0))"
         "      (if (>= i len)"
         "          (string->symbol out)"
         "          (let ((c (string-ref s i)))"
         "            (string-set! out i (if (char=? c #\\-) #\\_ c))"
         "            (loop (+ i 1)))))))"
         ""
         "(define (%cg-split-lib-name s)"
         "  (let ((len (string-length s)))"
         "    (let loop ((i 0) (start 0) (acc '()))"
         "      (cond"
         "        ((>= i len)"
         "         (reverse (if (> len start) (cons (string->symbol (substring s start len)) acc) acc)))"
         "        ((or (char=? (string-ref s i) #\\.) (char=? (string-ref s i) #\\/))"
         "         (loop (+ i 1) (+ i 1) (if (> i start) (cons (string->symbol (substring s start i)) acc) acc)))"
         "        (else (loop (+ i 1) start acc))))))"
         ""
         "(define (%cg-lir->scheme-params n params)"
         "  (case (car n)"
         "    ((LIR-CONST) (cadr n))"
         "    ((LIR-SLOT-REF) (list-ref params (cadr n)))"
         "    ((LIR-SLOT-SET!) (list 'set! (list-ref params (cadr n)) (%cg-lir->scheme-params (cadddr n) params)))"
         "    ((LIR-UNOP) (list 'if (list '= (%cg-lir->scheme-params (caddr n) params) 0) 1 0))"
         "    ((LIR-BINOP)"
         "     (let ((op (cadr n)) (l (%cg-lir->scheme-params (caddr n) params)) (r (%cg-lir->scheme-params (cadddr n) params)))"
         "       (cond"
         "         ((memq op '(+ - *)) (list op l r))"
         "         ((eq? op '/) (list 'quotient l r))"
         "         ((eq? op '%) (list 'modulo l r))"
         "         ((eq? op '==) (list 'if (list '= l r) 1 0))"
         "         ((eq? op '!=) (list 'if (list '= l r) 0 1))"
         "         ((memq op '(< <= > >=)) (list 'if (list op l r) 1 0))"
         "         ((memq op '(and AND)) (list 'if (list 'and (list 'not (list '= l 0)) (list 'not (list '= r 0))) 1 0))"
         "         ((memq op '(or OR)) (list 'if (list 'or (list 'not (list '= l 0)) (list 'not (list '= r 0))) 1 0))"
         "         ((eq? op 'bxor) (list 'bitwise-xor l r))"
         "         ((eq? op 'band) (list 'bitwise-and l r))"
         "         ((eq? op 'bor) (list 'bitwise-ior l r))"
         "         (else 0))))"
         "    ((LIR-IF) (list 'if (list 'not (list '= (%cg-lir->scheme-params (cadr n) params) 0))"
         "                    (%cg-lir->scheme-params (caddr n) params)"
         "                    (%cg-lir->scheme-params (cadddr n) params)))"
         "    ((LIR-SEQ) (cons 'begin (map (lambda (e) (%cg-lir->scheme-params e params)) (cadr n))))"
         "    ((LIR-LOOP)"
         "     (if (pair? (cddr n))"
         "         (let ((c (%cg-lir->scheme-params (cadr n) params)) (b (%cg-lir->scheme-params (caddr n) params))"
         "               (fl (if (and (pair? (cdddr n)) (integer? (cadddr n))) (cadddr n) (%cg-effective-fuel))))"
         "           (list 'let '__cg_loop (list (list '__cg_fuel fl))"
         "                 (list 'if (list 'not (list '= c 0))"
         "                       (list 'if (list '<= '__cg_fuel 0)"
         "                             '(begin (display \"error[COGEN-FUEL-EXCEEDED]: Loop fuel limit exceeded (CWE-400)\\n\" (current-error-port)) (exit 2))"
         "                             (list 'begin b '(__cg_loop (- __cg_fuel 1))))"
         "                       0)))"
         "         '(begin (display \"error[COGEN-FUEL-EXCEEDED]: Unbounded loop rejected (CWE-400)\\n\" (current-error-port)) (exit 2))))"
         "    ((LIR-MEM-ALLOC)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (inits (cadddr n)))"
         "       (let lp ((xs inits) (i 0) (acc '()))"
         "         (if (null? xs)"
         "             (cons 'begin (reverse (cons 0 acc)))"
         "             (lp (cdr xs) (+ i 1) (cons (list 'vector-set! asym i (%cg-lir->scheme-params (car xs) params)) acc))))))"
         "    ((LIR-MEM-REF)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (idx (%cg-lir->scheme-params (caddr n) params)))"
         "       (list 'let (list (list '__cg_i idx))"
         "             (list 'if (list 'or (list '< '__cg_i 0) (list '>= '__cg_i (list 'vector-length asym)))"
         "                   '(begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "                   (list 'vector-ref asym '__cg_i)))))"
         "    ((LIR-MEM-SET!)"
         "     (let ((asym (%cg-arr-sym (cadr n))) (idx (%cg-lir->scheme-params (caddr n) params)) (val (%cg-lir->scheme-params (cadddr n) params)))"
         "       (list 'let (list (list '__cg_i idx) (list '__cg_v val))"
         "             (list 'if (list 'or (list '< '__cg_i 0) (list '>= '__cg_i (list 'vector-length asym)))"
         "                   '(begin (display \"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\n\" (current-error-port)) (exit 2))"
         "                   (list 'begin (list 'vector-set! asym '__cg_i '__cg_v) '__cg_v)))))"
         "    ((LIR-FUEL-GUARD) (%cg-lir->scheme-params (caddr n) params))"
         "    (else 0)))"
         ""
         "(define (%cg-emit-export-scheme-program lir slots)"
         "  (let* ((params (map %cg-c-ident slots))"
         "         (typed (map (lambda (p) (list p 'i64)) params))"
         "         (body (%cg-lir->scheme-params lir params)))"
         "    (string-append"
         "      \";;; Multi-Backend Export Residual Program (Direct Cogen, Issue #1366)\\n\""
         "      (%cg-obj->str (list 'define-export (cons 'eval-rule typed) '-> 'i64 body))"
         "      \"\\n\")))"
         ""
         "(define (%cg-emit-scheme-lib-sld lir slots lib-name-str)"
         "  (let* ((params (map %cg-c-ident slots))"
         "         (body (%cg-lir->scheme-params lir params))"
         "         (lib-parts (%cg-split-lib-name lib-name-str)))"
         "    (string-append"
         "      \";;; Traceability: docs/ref_r7rs_compliance.md\\n\""
         "      \";;; Portable R7RS Library emitted by Direct Cogen (Issue #1366)\\n\""
         "      (%cg-obj->str"
         "        (list 'define-library lib-parts"
         "              (list 'export 'eval-rule)"
         "              (list 'import '(scheme base))"
         "              (list 'begin (list 'define (cons 'eval-rule params) body))))"
         "      \"\\n\")))"
         ""
         "(define (%cg-lir->c-expr n)"
         "  (case (car n)"
         "    ((LIR-CONST) (string-append \"INT64_C(\" (number->string (cadr n)) \")\"))"
         "    ((LIR-SLOT-REF) (string-append \"slots[\" (number->string (cadr n)) \"]\"))"
         "    ((LIR-SLOT-SET!) (string-append \"(slots[\" (number->string (cadr n)) \"] = \" (%cg-lir->c-expr (cadddr n)) \")\"))"
         "    ((LIR-UNOP) (string-append \"((\" (%cg-lir->c-expr (caddr n)) \" == 0) ? 1 : 0)\"))"
         "    ((LIR-BINOP)"
         "     (let ((op (cadr n)) (l (%cg-lir->c-expr (caddr n))) (r (%cg-lir->c-expr (cadddr n))))"
         "       (cond"
         "         ((memq op '(+ - * / % == != < <= > >=))"
         "          (string-append \"(\" l \" \" (symbol->string op) \" \" r \")\"))"
         "         ((memq op '(and AND)) (string-append \"((\" l \" != 0) && (\" r \" != 0) ? 1 : 0)\"))"
         "         ((memq op '(or OR)) (string-append \"((\" l \" != 0) || (\" r \" != 0) ? 1 : 0)\"))"
         "         ((eq? op 'bxor) (string-append \"(\" l \" ^ \" r \")\"))"
         "         ((eq? op 'band) (string-append \"(\" l \" & \" r \")\"))"
         "         ((eq? op 'bor) (string-append \"(\" l \" | \" r \")\"))"
         "         (else \"0\"))))"
         "    ((LIR-IF) (string-append \"((\" (%cg-lir->c-expr (cadr n)) \" != 0) ? \" (%cg-lir->c-expr (caddr n)) \" : \" (%cg-lir->c-expr (cadddr n)) \")\"))"
         "    ((LIR-MEM-REF)"
         "     (let ((an (symbol->string (%cg-arr-sym (cadr n)))))"
         "       (string-append \"__cg_arr_get(\" an \", (int64_t)(sizeof(\" an \") / sizeof(\" an \"[0])), \" (%cg-lir->c-expr (caddr n)) \")\")))"
         "    ((LIR-MEM-SET!)"
         "     (let ((an (symbol->string (%cg-arr-sym (cadr n)))))"
         "       (string-append \"__cg_arr_set(\" an \", (int64_t)(sizeof(\" an \") / sizeof(\" an \"[0])), \" (%cg-lir->c-expr (caddr n)) \", \" (%cg-lir->c-expr (cadddr n)) \")\")))"
         "    ((LIR-SEQ)"
         "     (let loop ((xs (cadr n)) (acc '()))"
         "       (if (null? xs)"
         "           \"0\""
         "           (if (null? (cdr xs))"
         "               (let ((parts (reverse (cons (%cg-lir->c-expr (car xs)) acc))))"
         "                 (let join ((ps parts) (s \"(\"))"
         "                   (if (null? (cdr ps)) (string-append s (car ps) \")\") (join (cdr ps) (string-append s (car ps) \", \")))))"
         "               (loop (cdr xs) (cons (%cg-lir->c-expr (car xs)) acc))))))"
         "    ((LIR-FUEL-GUARD) (%cg-lir->c-expr (caddr n)))"
         "    (else \"0\")))"
         "(define (%cg-lir-has-loop-or-mem? n)"
         "  (if (not (pair? n)) #f"
         "      (case (car n)"
         "        ((LIR-LOOP LIR-MEM-ALLOC LIR-MEM-REF LIR-MEM-SET!) #t)"
         "        ((LIR-SEQ) (let lp ((xs (cadr n))) (and (pair? xs) (or (%cg-lir-has-loop-or-mem? (car xs)) (lp (cdr xs))))))"
         "        ((LIR-IF) (or (%cg-lir-has-loop-or-mem? (cadr n)) (%cg-lir-has-loop-or-mem? (caddr n)) (%cg-lir-has-loop-or-mem? (cadddr n))))"
         "        ((LIR-BINOP) (or (%cg-lir-has-loop-or-mem? (caddr n)) (%cg-lir-has-loop-or-mem? (cadddr n))))"
         "        ((LIR-UNOP) (%cg-lir-has-loop-or-mem? (caddr n)))"
         "        ((LIR-SLOT-SET!) (%cg-lir-has-loop-or-mem? (cadddr n)))"
         "        ((LIR-FUEL-GUARD) (%cg-lir-has-loop-or-mem? (caddr n)))"
         "        (else #f))))"
         "(define (%cg-lir->c-stmt n out-var id-box)"
         "  (case (car n)"
         "    ((LIR-SEQ)"
         "     (let lp ((xs (cadr n)) (acc \"\"))"
         "       (cond ((null? xs) (string-append acc \"  \" out-var \" = 0;\\n\"))"
         "             ((null? (cdr xs)) (string-append acc (%cg-lir->c-stmt (car xs) out-var id-box)))"
         "             (else (lp (cdr xs) (string-append acc (%cg-lir->c-stmt (car xs) \"__cg_tmp\" id-box)))))))"
         "    ((LIR-IF)"
         "     (let* ((k (car id-box)) (_ (set-car! id-box (+ k 1))) (cv (string-append \"__cg_c\" (number->string k))))"
         "       (string-append (%cg-lir->c-stmt (cadr n) \"__cg_tmp\" id-box)"
         "                      \"  { int64_t \" cv \" = __cg_tmp;\\n\""
         "                      \"    if (\" cv \" != 0) {\\n\""
         "                      (%cg-lir->c-stmt (caddr n) out-var id-box)"
         "                      \"    } else {\\n\""
         "                      (%cg-lir->c-stmt (cadddr n) out-var id-box)"
         "                      \"    } }\\n\")))"
         "    ((LIR-LOOP)"
         "     (if (pair? (cddr n))"
         "         (let* ((k (car id-box)) (_ (set-car! id-box (+ k 1)))"
         "                (fv (string-append \"__cg_fuel\" (number->string k)))"
         "                (fl (if (and (pair? (cdddr n)) (integer? (cadddr n))) (cadddr n) (%cg-effective-fuel))))"
         "           (string-append \"  { int64_t \" fv \" = INT64_C(\" (number->string fl) \");\\n\""
         "                          \"    for (;;) {\\n\""
         "                          (%cg-lir->c-stmt (cadr n) \"__cg_tmp\" id-box)"
         "                          \"      if (__cg_tmp == 0) break;\\n\""
         "                          \"      if (\" fv \"-- <= 0) { fprintf(stderr, \\\"error[COGEN-FUEL-EXCEEDED]: Loop fuel limit exceeded (CWE-400)\\\\n\\\"); exit(2); }\\n\""
         "                          (%cg-lir->c-stmt (caddr n) \"__cg_tmp\" id-box)"
         "                          \"    } \" out-var \" = 0; }\\n\"))"
         "         \"  fprintf(stderr, \\\"error[COGEN-FUEL-EXCEEDED]: Unbounded loop rejected (CWE-400)\\\\n\\\"); exit(2);\\n\"))"
         "    ((LIR-MEM-ALLOC)"
         "     (let ((an (symbol->string (%cg-arr-sym (cadr n)))))"
         "       (let lp ((xs (cadddr n)) (i 0) (acc \"\"))"
         "         (if (null? xs)"
         "             (string-append acc \"  \" out-var \" = 0;\\n\")"
         "             (lp (cdr xs) (+ i 1)"
         "                 (string-append acc (%cg-lir->c-stmt (car xs) \"__cg_tmp\" id-box)"
         "                                \"  \" an \"[\" (number->string i) \"] = __cg_tmp;\\n\"))))))"
         "    ((LIR-FUEL-GUARD) (%cg-lir->c-stmt (caddr n) out-var id-box))"
         "    (else (string-append \"  \" out-var \" = \" (%cg-lir->c-expr n) \";\\n\"))))"
         ""
         "(define (%cg-emit-c-program lir slot-count)"
         "  (let ((nslots (if (> slot-count 0) slot-count 1)))"
         "    (if (%cg-lir-has-loop-or-mem? lir)"
         "        (let* ((mem-box (cons '() '()))"
         "               (_m (%cg-collect-mem-allocs lir mem-box))"
         "               (mems (reverse (car mem-box)))"
         "               (decls (apply string-append (map (lambda (p)"
         "                        (string-append \"  int64_t \" (symbol->string (%cg-arr-sym (car p))) \"[\" (number->string (cdr p)) \"] = {0};\\n\")) mems))))"
         "          (string-append"
         "            \"/* Tower-Collapsed Guest Program emitted by proteus-cogen */\\n\""
         "            \"#include <stdio.h>\\n#include <stdint.h>\\n#include <stdlib.h>\\n\\n\""
         "            \"static inline int64_t __cg_arr_get(const int64_t *a, int64_t len, int64_t idx) {\\n\""
         "            \"  if (idx < 0 || idx >= len) { fprintf(stderr, \\\"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\\\n\\\"); exit(2); }\\n\""
         "            \"  return a[idx];\\n}\\n\""
         "            \"static inline int64_t __cg_arr_set(int64_t *a, int64_t len, int64_t idx, int64_t val) {\\n\""
         "            \"  if (idx < 0 || idx >= len) { fprintf(stderr, \\\"error[COGEN-BOUNDS-ERROR]: Array index out of bounds (CWE-125/CWE-787)\\\\n\\\"); exit(2); }\\n\""
         "            \"  a[idx] = val; return val;\\n}\\n\\n\""
         "            \"int main(int argc, char **argv) {\\n\""
         "            \"  int64_t slots[\" (number->string nslots) \"] = {0};\\n\""
         "            \"  int64_t __cg_tmp = 0;\\n\""
         "            \"  int64_t res = 0;\\n\""
         "            \"  (void)slots; (void)__cg_tmp;\\n\""
         "            \"  for (int i = 1; i < argc && (i - 1) < \" (number->string nslots) \"; i++) slots[i - 1] = strtoll(argv[i], NULL, 10);\\n\""
         "            decls"
         "            (%cg-lir->c-stmt lir \"res\" (cons 0 '()))"
         "            \"  printf(\\\"%lld\\\\n\\\", (long long)res);\\n\""
         "            \"  return 0;\\n}\\n\"))"
         "        (string-append"
         "          \"/* Tower-Collapsed Guest Program emitted by proteus-cogen */\\n\""
         "          \"#include <stdio.h>\\n#include <stdint.h>\\n\\n\""
         "          \"int main(void) {\\n\""
         "          \"  int64_t slots[\" (number->string nslots) \"] = {0};\\n\""
         "          \"  int64_t res = \" (%cg-lir->c-expr lir) \";\\n\""
         "          \"  printf(\\\"%lld\\\\n\\\", (long long)res);\\n\""
         "          \"  return 0;\\n}\\n\"))))"
         ""
         "(define (%cg-find-proteus-compiler)"
         "  (let ((env-c (get-environment-variable \"PROTEUS_COMPILER\")))"
         "    (cond"
         "      ((and (string? env-c) (file-exists? env-c)) env-c)"
         "      ((file-exists? \"./bin/proteus\") \"./bin/proteus\")"
         "      ((file-exists? \"bin/proteus\") \"bin/proteus\")"
         "      ((file-exists? \"./build/proteus-modular\") \"./build/proteus-modular\")"
         "      ((file-exists? \"build/proteus-modular\") \"build/proteus-modular\")"
         "      ((file-exists? \"./bin/proteus-modular\") \"./bin/proteus-modular\")"
         "      ((file-exists? \"bin/proteus-modular\") \"bin/proteus-modular\")"
         "      ((file-exists? \"./bin/proteus-boot\") \"./bin/proteus-boot\")"
         "      ((file-exists? \"bin/proteus-boot\") \"bin/proteus-boot\")"
         "      (else \"proteus\"))))"
         ""
         ";;; --- CLI Main Entry Point & AOT Pipeline ---"
         "(define (cogen-cli-print-usage prog)"
         "  (display \"Standalone AOT Language Compiler (synthesized by proteus-cogen)\\n\")"
         "  (display (string-append \"Usage: \" prog \" <source-file> [-o <output>] [--target=elf|c|scheme|eval|shared|c-lib|wasm|wasm-via-c|scheme-lib]\\n\"))"
         "  (display \"Options:\\n\")"
         "  (display \"  -o, --output <path>       Output path (default: a.out)\\n\")"
         "  (display \"  --target=<tgt>            Target: elf (default), c, scheme, eval, shared, c-lib, wasm, wasm-via-c, scheme-lib\\n\")"
         "  (display \"  --module-name <name>      Export module prefix for shared/c-lib/wasm/wasm-via-c (default: dsl_rule)\\n\")"
         "  (display \"  --scheme-lib-name <name>  R7RS library name for scheme-lib (default: dsl.rule)\\n\")"
         "  (display \"  --dce-output              Enable dead-code elimination on emitted artifacts\\n\")"
         "  (display \"  --stream-cps              Single-pass zero-AST CPS lowering (default)\\n\")"
         "  (display \"  --no-stream-cps           Legacy 2-stage AST parse + specialize\\n\")"
         "  (display \"  --cng-opt=fast|opt        Compile tier: fast (O0, skip fold) or opt (O2, default)\\n\")"
         "  (display \"  --diag-format=<fmt>       Diagnostics: human (default) or sexpr\\n\")"
         "  (display \"  --dump-lir                Dump Tower-Collapsed LIR to stderr\\n\")"
         "  (display \"  -h, --help                Display this help message\\n\"))"
         ""
         ";;; --- Single-Pass Zero-AST CPS Infix Stream Lowerer (Issue #1362) ---"
         "(define (%cg-st-skip-ws src len st)"
         "  (let loop ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))"
         "    (if (>= i len)"
         "        (begin (vector-set! st 0 i) (vector-set! st 1 ln) (vector-set! st 2 cl))"
         "        (let ((c (string-ref src i)))"
         "          (cond ((char=? c #\\newline) (loop (+ i 1) (+ ln 1) 1))"
         "                ((%cg-ws? c) (loop (+ i 1) ln (+ cl 1)))"
         "                (else (vector-set! st 0 i) (vector-set! st 1 ln) (vector-set! st 2 cl)))))))"
         "(define *cg-fold* (cons #t '()))"
         "(define (%cg-st-binop op l r)"
         "  (if (and (car *cg-fold*) (eq? (car l) 'LIR-CONST) (eq? (car r) 'LIR-CONST) (number? (cadr l)) (number? (cadr r)))"
         "      (let ((f (%cg-fold-binop op (cadr l) (cadr r)))) (if (number? f) (list 'LIR-CONST f) (list 'LIR-BINOP op l r)))"
         "      (list 'LIR-BINOP op l r)))"
         "(define (%cg-st-prim src len st sb d)"
         "  (%cg-st-skip-ws src len st)"
         "  (if (> d *cogen-cli-max-depth*) (list 'err 1 1 \"Parser recursion depth limit exceeded (CWE-400)\")"
         "      (let ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))"
         "        (if (>= i len) (list 'err ln cl \"Unexpected end of input\")"
         "            (let ((c (string-ref src i)))"
         "              (cond"
         "                ((%cg-digit? c)"
         "                 (let lp ((j (+ i 1)))"
         "                   (if (and (< j len) (%cg-digit? (string-ref src j))) (lp (+ j 1))"
         "                       (begin (vector-set! st 0 j) (vector-set! st 2 (+ cl (- j i)))"
         "                              (list 'ok (list 'LIR-CONST (string->number (substring src i j))))))))"
         "                ((%cg-ident-start? c)"
         "                 (let lp ((j (+ i 1)))"
         "                   (if (and (< j len) (%cg-ident-cont? (string-ref src j))) (lp (+ j 1))"
         "                       (let ((s (substring src i j)))"
         "                         (vector-set! st 0 j) (vector-set! st 2 (+ cl (- j i)))"
         "                         (cond ((string=? s \"true\") (list 'ok (list 'LIR-CONST 1)))"
         "                               ((string=? s \"false\") (list 'ok (list 'LIR-CONST 0)))"
         "                               ((or (string=? s \"let\") (string=? s \"if\") (string=? s \"not\"))"
         "                                (list 'fallback #f))"
         "                               (else (let ((sym (string->symbol s)))"
         "                                       (list 'ok (list 'LIR-SLOT-REF (%cg-alloc-slot! sb sym) sym)))))))))"
         "                ((char=? c #\\!)"
         "                 (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ cl 1))"
         "                 (let ((r (%cg-st-prim src len st sb (+ d 1))))"
         "                   (if (not (eq? (car r) 'ok)) r"
         "                       (let ((o (cadr r)))"
         "                         (list 'ok (if (and (car *cg-fold*) (eq? (car o) 'LIR-CONST) (number? (cadr o)))"
         "                                       (list 'LIR-CONST (if (= (cadr o) 0) 1 0)) (list 'LIR-UNOP 'not o)))))))"
         "                ((char=? c #\\-)"
         "                 (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ cl 1))"
         "                 (let ((r (%cg-st-prim src len st sb (+ d 1))))"
         "                   (if (not (eq? (car r) 'ok)) r"
         "                       (let ((o (cadr r)))"
         "                         (list 'ok (if (and (car *cg-fold*) (eq? (car o) 'LIR-CONST) (number? (cadr o)))"
         "                                       (list 'LIR-CONST (- 0 (cadr o))) (list 'LIR-BINOP '- (list 'LIR-CONST 0) o)))))))"
         "                ((char=? c #\\()"
         "                 (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ cl 1))"
         "                 (let ((r (%cg-st-expr src len st sb (+ d 1))))"
         "                   (if (not (eq? (car r) 'ok)) r"
         "                       (begin (%cg-st-skip-ws src len st)"
         "                              (if (and (< (vector-ref st 0) len) (char=? (string-ref src (vector-ref st 0)) #\\)))"
         "                                  (begin (vector-set! st 0 (+ (vector-ref st 0) 1)) (vector-set! st 2 (+ (vector-ref st 2) 1)) r)"
         "                                  (list 'err ln cl \"Expected matching ')'\"))))))"
         "                (else (list 'err ln cl \"Unexpected token in guest expression\"))))))))"
         "(define (%cg-st-mul src len st sb d)"
         "  (let ((lr (%cg-st-prim src len st sb d)))"
         "    (if (not (eq? (car lr) 'ok)) lr"
         "        (let lp ((lhs (cadr lr)))"
         "          (%cg-st-skip-ws src len st)"
         "          (let ((i (vector-ref st 0)))"
         "            (if (and (< i len) (let ((c (string-ref src i))) (or (char=? c #\\*) (char=? c #\\/) (char=? c #\\%))))"
         "                (let ((op (let ((c (string-ref src i))) (cond ((char=? c #\\*) '*) ((char=? c #\\/) '/) (else '%)))))"
         "                  (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ (vector-ref st 2) 1))"
         "                  (let ((rr (%cg-st-prim src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop op lhs (cadr rr))))))"
         "                (list 'ok lhs)))))))"
         "(define (%cg-st-add src len st sb d)"
         "  (let ((lr (%cg-st-mul src len st sb d)))"
         "    (if (not (eq? (car lr) 'ok)) lr"
         "        (let lp ((lhs (cadr lr)))"
         "          (%cg-st-skip-ws src len st)"
         "          (let ((i (vector-ref st 0)))"
         "            (if (and (< i len) (let ((c (string-ref src i))) (or (char=? c #\\+) (char=? c #\\-) (char=? c #\\^))))"
         "                (let ((op (let ((c (string-ref src i))) (cond ((char=? c #\\+) '+) ((char=? c #\\-) '-) (else 'bxor)))))"
         "                  (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ (vector-ref st 2) 1))"
         "                  (let ((rr (%cg-st-mul src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop op lhs (cadr rr))))))"
         "                (list 'ok lhs)))))))"
         "(define (%cg-st-cmp src len st sb d)"
         "  (let ((lr (%cg-st-add src len st sb d)))"
         "    (if (not (eq? (car lr) 'ok)) lr"
         "        (let lp ((lhs (cadr lr)))"
         "          (%cg-st-skip-ws src len st)"
         "          (let* ((i (vector-ref st 0)) (c (if (< i len) (string-ref src i) #\\null))"
         "                 (c2 (if (< (+ i 1) len) (string-ref src (+ i 1)) #\\null)))"
         "            (let ((m (cond ((and (char=? c #\\=) (char=? c2 #\\=)) (cons '== 2))"
         "                           ((and (char=? c #\\!) (char=? c2 #\\=)) (cons '!= 2))"
         "                           ((and (char=? c #\\<) (char=? c2 #\\=)) (cons '<= 2))"
         "                           ((and (char=? c #\\>) (char=? c2 #\\=)) (cons '>= 2))"
         "                           ((char=? c #\\<) (cons '< 1)) ((char=? c #\\>) (cons '> 1)) (else #f))))"
         "              (if m (begin (vector-set! st 0 (+ i (cdr m))) (vector-set! st 2 (+ (vector-ref st 2) (cdr m)))"
         "                           (let ((rr (%cg-st-add src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop (car m) lhs (cadr rr))))))"
         "                  (list 'ok lhs))))))))"
         "(define (%cg-st-and src len st sb d)"
         "  (let ((lr (%cg-st-cmp src len st sb d)))"
         "    (if (not (eq? (car lr) 'ok)) lr"
         "        (let lp ((lhs (cadr lr)))"
         "          (%cg-st-skip-ws src len st)"
         "          (let ((i (vector-ref st 0)))"
         "            (cond"
         "              ((and (< (+ i 1) len) (char=? (string-ref src i) #\\&) (char=? (string-ref src (+ i 1)) #\\&))"
         "               (vector-set! st 0 (+ i 2)) (vector-set! st 2 (+ (vector-ref st 2) 2))"
         "               (let ((rr (%cg-st-cmp src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop 'and lhs (cadr rr))))))"
         "              ((and (<= (+ i 3) len) (string=? (substring src i (+ i 3)) \"AND\")"
         "                    (or (= (+ i 3) len) (not (%cg-ident-cont? (string-ref src (+ i 3))))))"
         "               (vector-set! st 0 (+ i 3)) (vector-set! st 2 (+ (vector-ref st 2) 3))"
         "               (let ((rr (%cg-st-cmp src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop 'and lhs (cadr rr))))))"
         "              (else (list 'ok lhs))))))))"
         "(define (%cg-st-or src len st sb d)"
         "  (let ((lr (%cg-st-and src len st sb d)))"
         "    (if (not (eq? (car lr) 'ok)) lr"
         "        (let lp ((lhs (cadr lr)))"
         "          (%cg-st-skip-ws src len st)"
         "          (let ((i (vector-ref st 0)))"
         "            (cond"
         "              ((and (< (+ i 1) len) (char=? (string-ref src i) #\\|) (char=? (string-ref src (+ i 1)) #\\|))"
         "               (vector-set! st 0 (+ i 2)) (vector-set! st 2 (+ (vector-ref st 2) 2))"
         "               (let ((rr (%cg-st-and src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop 'or lhs (cadr rr))))))"
         "              ((and (<= (+ i 2) len) (string=? (substring src i (+ i 2)) \"OR\")"
         "                    (or (= (+ i 2) len) (not (%cg-ident-cont? (string-ref src (+ i 2))))))"
         "               (vector-set! st 0 (+ i 2)) (vector-set! st 2 (+ (vector-ref st 2) 2))"
         "               (let ((rr (%cg-st-and src len st sb d))) (if (not (eq? (car rr) 'ok)) rr (lp (%cg-st-binop 'or lhs (cadr rr))))))"
         "              (else (list 'ok lhs))))))))"
         "(define (%cg-st-expr src len st sb d)"
         "  (if (> d *cogen-cli-max-depth*) (list 'err 1 1 \"Parser recursion depth limit exceeded (CWE-400)\")"
         "      (let ((cr (%cg-st-or src len st sb (+ d 1))))"
         "        (if (not (eq? (car cr) 'ok)) cr"
         "            (begin (%cg-st-skip-ws src len st)"
         "                   (let ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))"
         "                     (if (and (< i len) (char=? (string-ref src i) #\\?))"
         "                         (begin (vector-set! st 0 (+ i 1)) (vector-set! st 2 (+ cl 1))"
         "                                (let ((tr (%cg-st-expr src len st sb (+ d 1))))"
         "                                  (if (not (eq? (car tr) 'ok)) tr"
         "                                      (begin (%cg-st-skip-ws src len st)"
         "                                             (let ((j (vector-ref st 0)))"
         "                                               (if (and (< j len) (char=? (string-ref src j) #\\:))"
         "                                                   (begin (vector-set! st 0 (+ j 1)) (vector-set! st 2 (+ (vector-ref st 2) 1))"
         "                                                          (let ((er (%cg-st-expr src len st sb (+ d 1))))"
         "                                                            (if (not (eq? (car er) 'ok)) er"
         "                                                                (let ((c (cadr cr)))"
         "                                                                  (list 'ok (if (and (car *cg-fold*) (eq? (car c) 'LIR-CONST) (number? (cadr c)))"
         "                                                                                (if (not (= (cadr c) 0)) (cadr tr) (cadr er))"
         "                                                                                (list 'LIR-IF c (cadr tr) (cadr er))))))))"
         "                                                   (list 'err ln cl \"Expected ':' in ternary expression\")))))))"
         "                         cr)))))))"
         "(define (%cg-stream-parse-and-specialize src sb)"
         "  (let* ((head (%cg-first-nonws-pos src)) (first-ch (vector-ref head 0)))"
         "    (if (or (not first-ch) (%cg-looks-like-sexpr? src))"
         "        (list 'fallback #f)"
         "        (let* ((st (vector 0 1 1)) (len (string-length src)) (r (%cg-st-expr src len st sb 0)))"
         "          (if (not (eq? (car r) 'ok)) r"
         "              (begin (%cg-st-skip-ws src len st)"
         "                     (if (>= (vector-ref st 0) len) r"
         "                         (list 'err (vector-ref st 1) (vector-ref st 2) \"Unexpected trailing tokens in guest source\"))))))))"
         ""
         ";;; --- Embedded Non-Bypassable DSL Security Policy Passes (Issue #1368) ---"
         "(define (%cg-pol-ref key default)"
         "  (if (not (list? *cogen-embedded-security-policy*)) default"
         "      (let ((h (assq key *cogen-embedded-security-policy*))) (if h (cdr h) default))))"
         "(define (%cg-taint-check lir secrets taint-box)"
         "  (if (not (pair? lir)) #t"
         "      (case (car lir)"
         "        ((LIR-CONST) #f)"
         "        ((LIR-SLOT-REF) (if (or (memq (caddr lir) secrets) (memq (cadr lir) (car taint-box))) #t #f))"
         "        ((LIR-SLOT-SET!)"
         "         (let ((vt (%cg-taint-check (cadddr lir) secrets taint-box)))"
         "           (if (list? vt) vt"
         "               (begin (if vt (set-car! taint-box (cons (cadr lir) (car taint-box)))) vt))))"
         "        ((LIR-UNOP) (%cg-taint-check (caddr lir) secrets taint-box))"
         "        ((LIR-BINOP)"
         "         (let ((lt (%cg-taint-check (caddr lir) secrets taint-box)))"
         "           (if (list? lt) lt"
         "               (let ((rt (%cg-taint-check (cadddr lir) secrets taint-box)))"
         "                 (if (list? rt) rt"
         "                     (let ((op (cadr lir)) (any? (or lt rt)))"
         "                       (if (and any? (memq op '(/ % == != < <= > >= and AND or OR)))"
         "                           (list 'err 'AXIOM-SEC-003 (string-append \"Secret-dependent operator '\" (symbol->string op) \"' violates constant-time policy (CWE-208)\"))"
         "                           any?)))))))"
         "        ((LIR-IF)"
         "         (let ((ct (%cg-taint-check (cadr lir) secrets taint-box)))"
         "           (cond ((list? ct) ct)"
         "                 (ct (list 'err 'AXIOM-SEC-003 \"Secret-dependent branch violates constant-time policy (CWE-208)\"))"
         "                 (else (let ((tt (%cg-taint-check (caddr lir) secrets taint-box)))"
         "                         (if (list? tt) tt"
         "                             (let ((et (%cg-taint-check (cadddr lir) secrets taint-box)))"
         "                               (if (list? et) et (or tt et)))))))))"
         "        ((LIR-MEM-REF)"
         "         (let ((it (%cg-taint-check (caddr lir) secrets taint-box)))"
         "           (cond ((list? it) it)"
         "                 (it (list 'err 'AXIOM-SEC-003 \"Secret-indexed memory/table lookup violates constant-time policy (CWE-208)\"))"
         "                 (else #f))))"
         "        ((LIR-MEM-SET!)"
         "         (let ((it (%cg-taint-check (caddr lir) secrets taint-box)))"
         "           (cond ((list? it) it)"
         "                 (it (list 'err 'AXIOM-SEC-003 \"Secret-indexed memory store violates constant-time policy (CWE-208)\"))"
         "                 (else (%cg-taint-check (cadddr lir) secrets taint-box)))))"
         "        ((LIR-MEM-ALLOC)"
         "         (let lp ((xs (cadddr lir)) (any? #f))"
         "           (if (null? xs) any?"
         "               (let ((r (%cg-taint-check (car xs) secrets taint-box)))"
         "                 (if (list? r) r (lp (cdr xs) (or any? r)))))))"
         "        ((LIR-LOOP)"
         "         (if (pair? (cddr lir))"
         "             (let ((ct (%cg-taint-check (cadr lir) secrets taint-box)))"
         "               (cond ((list? ct) ct)"
         "                     (ct (list 'err 'AXIOM-SEC-003 \"Secret-dependent loop condition violates constant-time policy (CWE-208)\"))"
         "                     (else (%cg-taint-check (caddr lir) secrets taint-box))))"
         "             (let lp ((xs (cadr lir)) (any? #f))"
         "               (if (null? xs) any?"
         "                   (let ((r (%cg-taint-check (car xs) secrets taint-box)))"
         "                     (if (list? r) r (lp (cdr xs) (or any? r))))))))"
         "        ((LIR-SEQ)"
         "         (let lp ((xs (cadr lir)) (any? #f))"
         "           (if (null? xs) any?"
         "               (let ((r (%cg-taint-check (car xs) secrets taint-box)))"
         "                 (if (list? r) r (lp (cdr xs) (or any? r)))))))"
         "        ((LIR-ALLOC)"
         "         (let lp ((xs (caddr lir)) (any? #f))"
         "           (if (null? xs) any?"
         "               (let ((r (%cg-taint-check (car xs) secrets taint-box)))"
         "                 (if (list? r) r (lp (cdr xs) (or any? r)))))))"
         "        ((LIR-FUEL-GUARD) (%cg-taint-check (caddr lir) secrets taint-box))"
         "        (else #f))))"
         "(define (%cg-budget-scan lir stats)"
         "  (if (not (pair? lir)) #t"
         "      (case (car lir)"
         "        ((LIR-LOOP)"
         "         (vector-set! stats 0 (+ (vector-ref stats 0) 1)) (vector-set! stats 2 (+ (vector-ref stats 2) 1))"
         "         (if (pair? (cddr lir))"
         "             (begin (%cg-budget-scan (cadr lir) stats) (%cg-budget-scan (caddr lir) stats))"
         "             (for-each (lambda (e) (%cg-budget-scan e stats)) (cadr lir))))"
         "        ((LIR-ALLOC) (vector-set! stats 1 (+ (vector-ref stats 1) 1)) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (for-each (lambda (e) (%cg-budget-scan e stats)) (caddr lir)))"
         "        ((LIR-MEM-ALLOC) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (for-each (lambda (e) (%cg-budget-scan e stats)) (cadddr lir)))"
         "        ((LIR-MEM-SET!) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (caddr lir) stats) (%cg-budget-scan (cadddr lir) stats))"
         "        ((LIR-SEQ) (for-each (lambda (e) (%cg-budget-scan e stats)) (cadr lir)))"
         "        ((LIR-IF) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (cadr lir) stats) (%cg-budget-scan (caddr lir) stats) (%cg-budget-scan (cadddr lir) stats))"
         "        ((LIR-BINOP) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (caddr lir) stats) (%cg-budget-scan (cadddr lir) stats))"
         "        ((LIR-UNOP) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (caddr lir) stats))"
         "        ((LIR-SLOT-SET!) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (cadddr lir) stats))"
         "        ((LIR-MEM-REF) (vector-set! stats 2 (+ (vector-ref stats 2) 1)) (%cg-budget-scan (caddr lir) stats))"
         "        ((LIR-FUEL-GUARD) (%cg-budget-scan (caddr lir) stats))"
         "        (else (vector-set! stats 2 (+ (vector-ref stats 2) 1))))))"
         "(define (%cg-enforce-embedded-policy! lir slots diag-fmt src)"
         "  (if (list? *cogen-embedded-security-policy*)"
         "      (let* ((secrets (%cg-pol-ref 'secret-fields '()))"
         "             (req-ct? (%cg-pol-ref 'require-const-time #f))"
         "             (max-fuel (%cg-pol-ref 'max-fuel #f))"
         "             (mem-b (%cg-pol-ref 'memory-budget #f))"
         "             (no-loop? (%cg-pol-ref 'forbid-unbounded-loops #f))"
         "             (no-heap? (%cg-pol-ref 'forbid-heap-alloc #f))"
         "             (stats (vector 0 0 0)))"
         "        (%cg-budget-scan lir stats)"
         "        (if (and no-loop? (> (vector-ref stats 0) 0))"
         "            (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-FUEL-EXCEEDED \"Unbounded loop/recursion forbidden by embedded DSL policy (CWE-835)\" 1 1) (exit 2)))"
         "        (if (and no-heap? (> (vector-ref stats 1) 0))"
         "            (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-HEAP-FORBIDDEN \"Heap allocation forbidden by embedded DSL policy (CWE-400)\" 1 1) (exit 2)))"
         "        (if (and max-fuel (> (vector-ref stats 2) max-fuel))"
         "            (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-FUEL-EXCEEDED \"Guest program exceeds embedded :max-fuel budget (CWE-835)\" 1 1) (exit 2)))"
         "        (if (and mem-b (> (+ (* (length slots) 8) (* (vector-ref stats 1) 24)) mem-b))"
         "            (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-HEAP-FORBIDDEN \"Guest program exceeds embedded :memory-budget (CWE-400)\" 1 1) (exit 2)))"
         "        (if (and req-ct? (pair? secrets))"
         "            (let ((tr (%cg-taint-check lir secrets (cons '() '()))))"
         "              (if (list? tr)"
         "                  (begin (%cg-emit-error! diag-fmt src 1 1 (cadr tr) (caddr tr) 1 1) (exit 2))))))))"
         ""
         peg-prelude
         "(define (main args)"
         "  (let ((opts (vector \"dsl_rule\" \"dsl.rule\" #f)))"
         "    (let parse-loop ((rem (cdr args)) (src #f) (out \"a.out\") (target 'elf) (diag-fmt 'human) (dump-lir? #f) (stream-cps? #t) (cng-opt 'opt))"
         "      (cond"
         "        ((null? rem)"
         "         (if (not src)"
         "             (begin (cogen-cli-print-usage (car args)) (exit 1)))"
         "         (if (or (not (%cg-valid-path? src)) (not (%cg-valid-path? out)))"
         "             (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-UNSAFE-PATH \"Unsafe or invalid file path (CWE-78/CWE-22)\" 1 1) (exit 1)))"
         "         (if (not (file-exists? src))"
         "             (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-FILE-NOT-FOUND \"Guest source file does not exist\" 1 1) (exit 1)))"
         "         (set-car! *cg-fold* (eq? cng-opt 'opt))"
         "         (let* ((src-text (%cg-read-file src))"
         "                (slots-box (cons '() '()))"
         (if peg-embedded?
             "                (peg-res (if (%cg-looks-like-sexpr? src-text) (list 'fallback #f) (%cg-peg-parse-and-lower src-text slots-box)))"
             "                (peg-res (list 'fallback #f))")
         "                (stream-res (if (not (eq? (car peg-res) 'fallback))"
         "                                peg-res"
         "                                (if stream-cps? (%cg-stream-parse-and-specialize src-text slots-box) (list 'fallback #f))))"
         "                (lir-res (if (eq? (car stream-res) 'fallback)"
         "                               (let ((parsed (%cg-parse-guest src-text)))"
         "                                 (if (eq? (car parsed) 'err)"
         "                                     parsed"
         "                                     (begin (set-car! slots-box '()) (list 'ok (%cg-specialize (cadr parsed) '() slots-box 0)))))"
         "                               stream-res)))"
         "           (if (eq? (car lir-res) 'err)"
         "               (begin"
         "                 (%cg-emit-error! diag-fmt src (cadr lir-res) (caddr lir-res) 'COGEN-PARSE-ERROR (cadddr lir-res) 1 1)"
         "                 (exit 1))"
         "               (let* ((lir (cadr lir-res))"
         "                      (slots (car slots-box))"
         "                      (n-slots (length slots))"
         "                      (mod-name (vector-ref opts 0))"
         "                      (lib-name (vector-ref opts 1))"
         "                      (dce-out? (vector-ref opts 2)))"
         "                 (if dump-lir?"
         "                     (%cg-stderr (string-append (%cg-obj->str lir) \"\\n\")))"
         "                 (%cg-enforce-embedded-policy! lir slots diag-fmt src)"
         "                 (cond"
         "                   ((eq? target 'eval)"
         "                    (let* ((frame (make-vector (if (> n-slots 0) n-slots 1) 0))"
         "                           (val (%cg-lir-eval lir frame)))"
         "                      (display val) (newline) (exit 0)))"
         "                   ((eq? target 'scheme)"
         "                    (let ((scm (%cg-emit-scheme-program lir n-slots)))"
         "                      (if (string=? out \"a.out\")"
         "                          (display scm)"
         "                          (%cg-write-file out scm))"
         "                      (exit 0)))"
         "                   ((eq? target 'scheme-lib)"
         "                    (if (> n-slots 64)"
         "                        (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-ARITY-LIMIT \"Exported function arity exceeds 64 (CWE-400)\" 1 1) (exit 1)))"
         "                    (let ((sld (%cg-emit-scheme-lib-sld lir slots lib-name)))"
         "                      (if (string=? out \"a.out\")"
         "                          (display sld)"
         "                          (%cg-write-file out sld))"
         "                      (exit 0)))"
         "                   ((eq? target 'c)"
         "                    (let ((c-src (%cg-emit-c-program lir n-slots)))"
         "                      (%cg-write-file out c-src)"
         "                      (exit 0)))"
         "                   ((memq target '(shared c-lib wasm wasm-via-c))"
         "                    (if (> n-slots 64)"
         "                        (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-ARITY-LIMIT \"Exported function arity exceeds 64 (CWE-400)\" 1 1) (exit 1)))"
         "                    (let* ((tmp-scm (string-append out \".export.scm\"))"
         "                           (scm (%cg-emit-export-scheme-program lir slots))"
         "                           (compiler (%cg-find-proteus-compiler))"
         "                           (base-args (list compiler (string-append \"--target=\" (symbol->string target))"
         "                                            \"--module-name\" mod-name))"
         "                           (argv (append base-args (if dce-out? (list \"--dce-output\" \"-o\" out tmp-scm) (list \"-o\" out tmp-scm)))))"
         "                      (%cg-write-file tmp-scm scm)"
         "                      (let ((rc (guard (e (else 1)) (process-exec argv))))"
         "                        (if (file-exists? tmp-scm) (guard (e (else #f)) (delete-file tmp-scm)))"
         "                        (if (= rc 0)"
         "                            (exit 0)"
         "                            (begin"
         "                              (%cg-emit-error! diag-fmt src 1 1 'COGEN-EXPORT-FAILED \"Multi-backend export compilation failed\" 1 1)"
         "                              (exit 1))))))"
         "                   (else"
         "                    (let* ((tmp-scm (string-append out \".residual.scm\"))"
         "                           (scm (%cg-emit-scheme-program lir n-slots))"
         "                           (compiler (%cg-find-proteus-compiler))"
         "                           (olvl (if (eq? cng-opt 'fast) \"O0\" \"O2\"))"
         "                           (argv (append (list compiler \"--target=elf\" \"--opt-level\" olvl)"
         "                                         (if dce-out? (list \"--dce-output\" \"-o\" out tmp-scm) (list \"-o\" out tmp-scm)))))"
         "                      (%cg-write-file tmp-scm scm)"
         "                      (let ((rc (guard (e (else 1)) (process-exec argv))))"
         "                        (if (file-exists? tmp-scm) (guard (e (else #f)) (delete-file tmp-scm)))"
         "                        (if (= rc 0)"
         "                            (exit 0)"
         "                            (begin"
         "                              (%cg-emit-error! diag-fmt src 1 1 'COGEN-AOT-FAILED \"Native ELF64 compilation of residual code failed\" 1 1)"
         "                              (exit 1)))))))))))"
         "        ((or (string=? (car rem) \"-h\") (string=? (car rem) \"--help\"))"
         "         (cogen-cli-print-usage (car args)) (exit 0))"
         "        ((or (and (string=? (car rem) \"-o\") (pair? (cdr rem)))"
         "             (and (string=? (car rem) \"--output\") (pair? (cdr rem))))"
         "         (parse-loop (cddr rem) src (cadr rem) target diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((%cg-str-starts-with? (car rem) \"--output=\")"
         "         (parse-loop (cdr rem) src (substring (car rem) 9 (string-length (car rem))) target diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--module-name\")"
         "         (if (and (pair? (cdr rem)) (%cg-valid-ident? (cadr rem) #f))"
         "             (begin (vector-set! opts 0 (cadr rem)) (parse-loop (cddr rem) src out target diag-fmt dump-lir? stream-cps? cng-opt))"
         "             (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-ARG \"Invalid or missing --module-name (CWE-20)\" 1 1) (exit 1))))"
         "        ((%cg-str-starts-with? (car rem) \"--module-name=\")"
         "         (let ((v (substring (car rem) 14 (string-length (car rem)))))"
         "           (if (%cg-valid-ident? v #f)"
         "               (begin (vector-set! opts 0 v) (parse-loop (cdr rem) src out target diag-fmt dump-lir? stream-cps? cng-opt))"
         "               (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-ARG \"Invalid --module-name (CWE-20)\" 1 1) (exit 1)))))"
         "        ((string=? (car rem) \"--scheme-lib-name\")"
         "         (if (and (pair? (cdr rem)) (%cg-valid-ident? (cadr rem) #t))"
         "             (begin (vector-set! opts 1 (cadr rem)) (parse-loop (cddr rem) src out target diag-fmt dump-lir? stream-cps? cng-opt))"
         "             (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-ARG \"Invalid or missing --scheme-lib-name (CWE-20)\" 1 1) (exit 1))))"
         "        ((%cg-str-starts-with? (car rem) \"--scheme-lib-name=\")"
         "         (let ((v (substring (car rem) 18 (string-length (car rem)))))"
         "           (if (%cg-valid-ident? v #t)"
         "               (begin (vector-set! opts 1 v) (parse-loop (cdr rem) src out target diag-fmt dump-lir? stream-cps? cng-opt))"
         "               (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-ARG \"Invalid --scheme-lib-name (CWE-20)\" 1 1) (exit 1)))))"
         "        ((string=? (car rem) \"--dce-output\")"
         "         (vector-set! opts 2 #t)"
         "         (parse-loop (cdr rem) src out target diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=elf\")"
         "         (parse-loop (cdr rem) src out 'elf diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=c\")"
         "         (parse-loop (cdr rem) src out 'c diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=scheme\")"
         "         (parse-loop (cdr rem) src out 'scheme diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=eval\")"
         "         (parse-loop (cdr rem) src out 'eval diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=shared\")"
         "         (parse-loop (cdr rem) src out 'shared diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=c-lib\")"
         "         (parse-loop (cdr rem) src out 'c-lib diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=wasm\")"
         "         (parse-loop (cdr rem) src out 'wasm diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=wasm-via-c\")"
         "         (parse-loop (cdr rem) src out 'wasm-via-c diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--target=scheme-lib\")"
         "         (parse-loop (cdr rem) src out 'scheme-lib diag-fmt dump-lir? stream-cps? cng-opt))"
         "        ((or (%cg-str-starts-with? (car rem) \"--target=\") (string=? (car rem) \"--target\"))"
         "         (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-TARGET \"Invalid --target value (CWE-20)\" 1 1) (exit 1))"
         "        ((string=? (car rem) \"--diag-format=sexpr\")"
         "         (parse-loop (cdr rem) src out target 'sexpr dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--diag-format=human\")"
         "         (parse-loop (cdr rem) src out target 'human dump-lir? stream-cps? cng-opt))"
         "        ((string=? (car rem) \"--stream-cps\")"
         "         (parse-loop (cdr rem) src out target diag-fmt dump-lir? #t cng-opt))"
         "        ((string=? (car rem) \"--no-stream-cps\")"
         "         (parse-loop (cdr rem) src out target diag-fmt dump-lir? #f cng-opt))"
         "        ((string=? (car rem) \"--cng-opt=fast\")"
         "         (parse-loop (cdr rem) src out target diag-fmt dump-lir? stream-cps? 'fast))"
         "        ((string=? (car rem) \"--cng-opt=opt\")"
         "         (parse-loop (cdr rem) src out target diag-fmt dump-lir? stream-cps? 'opt))"
         "        ((or (%cg-str-starts-with? (car rem) \"--cng-opt=\") (string=? (car rem) \"--cng-opt\"))"
         "         (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-INVALID-OPT \"Invalid --cng-opt value (expected fast or opt, CWE-20)\" 1 1) (exit 1))"
         "        ((or (string=? (car rem) \"--no-security-policy\")"
         "             (string=? (car rem) \"--disable-security\")"
         "             (string=? (car rem) \"--unsafe\")"
         "             (string=? (car rem) \"--skip-const-time\")"
         "             (string=? (car rem) \"--no-fuel\")"
         "             (string=? (car rem) \"--unlimited-fuel\"))"
         "         (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-POLICY-LOCKED \"Embedded DSL security policy is immutable and cannot be disabled (CWE-284)\" 1 1) (exit 2))"
         "        ((string=? (car rem) \"--dump-lir\")"
         "         (parse-loop (cdr rem) src out target diag-fmt #t stream-cps? cng-opt))"
         "        (else"
         "         (parse-loop (cdr rem) (car rem) out target diag-fmt dump-lir? stream-cps? cng-opt))))))"
         ""
         "(main (command-line))"))))

(define synthesize-compiler-cli-source
  (case-lambda
    ((grammar-text interp-rules runtime-model)
     (%cogen-emit-cli-source-impl grammar-text interp-rules runtime-model "<interpreter>" "<grammar>" 'entry #f))
    ((grammar-text interp-rules runtime-model interp-path grammar-path entry-rule)
     (%cogen-emit-cli-source-impl grammar-text interp-rules runtime-model interp-path grammar-path entry-rule #f))))

(define (synthesize-compiler-cli-source-with-policy grammar-text interp-rules runtime-model meta)
  (%cogen-emit-cli-source-impl grammar-text interp-rules runtime-model
                               (list-ref meta 0) (list-ref meta 1) (list-ref meta 2) (list-ref meta 3)))

;;; -----------------------------------------------------------------------
;;; 6a. Transactional LIR Stream Sink & Zero-AST CPS Lowering (Issue #1362)
;;; -----------------------------------------------------------------------

(define *cogen-stream-max-ops* 65536)
(define *cogen-stream-max-rollbacks* 100000)
(define *cogen-stream-cps-enabled* (cons #t '()))
(define *cogen-cng-opt-tier* (cons 'opt '()))

(define (cogen-cng-opt-tier)
  (car *cogen-cng-opt-tier*))

(define (parse-cogen-cng-opt-str s)
  (cond
    ((not (string? s)) #f)
    ((string=? s "fast") 'fast)
    ((string=? s "opt") 'opt)
    (else #f)))

(define (set-cogen-cng-opt-tier! tier)
  (if (memq tier '(fast opt))
      (begin (set-car! *cogen-cng-opt-tier* tier) tier)
      (error "set-cogen-cng-opt-tier!: invalid tier (expected fast or opt, CWE-20)" 'cogen-invalid-opt)))

(define (cogen-stream-cps-enabled?)
  (car *cogen-stream-cps-enabled*))

(define (set-cogen-stream-cps-enabled! flag)
  (set-car! *cogen-stream-cps-enabled* (if flag #t #f)))

;; Sink layout: #(%lir-stream-sink rev-ops op-count rollbacks ast-allocs gfd fields-box max-ops max-rollbacks)
(define make-lir-stream-sink
  (case-lambda
    (() (make-lir-stream-sink #f #f *cogen-stream-max-ops* *cogen-stream-max-rollbacks*))
    ((gfd) (make-lir-stream-sink gfd #f *cogen-stream-max-ops* *cogen-stream-max-rollbacks*))
    ((gfd fields-box) (make-lir-stream-sink gfd fields-box *cogen-stream-max-ops* *cogen-stream-max-rollbacks*))
    ((gfd fields-box max-ops max-rollbacks)
     (let ((mo (if (and (integer? max-ops) (> max-ops 0)) max-ops *cogen-stream-max-ops*))
           (mr (if (and (integer? max-rollbacks) (>= max-rollbacks 0)) max-rollbacks *cogen-stream-max-rollbacks*)))
       (vector '%lir-stream-sink '() 0 0 0 gfd fields-box mo mr)))))

(define (lir-stream-sink? x)
  (and (vector? x) (= (vector-length x) 9) (eq? (vector-ref x 0) '%lir-stream-sink)))

(define (lir-stream-emit! sink op)
  (let ((cnt (vector-ref sink 2))
        (max-ops (vector-ref sink 7)))
    (if (>= cnt max-ops)
        (error "lir-stream-emit!: op limit exceeded (CWE-400)" 'stream-op-limit)
        (begin
          (vector-set! sink 1 (cons op (vector-ref sink 1)))
          (vector-set! sink 2 (+ cnt 1))
          op))))

(define (%cs-take-n lst n)
  (let loop ((xs lst) (rem n) (acc '()))
    (if (or (<= rem 0) (null? xs))
        (reverse acc)
        (loop (cdr xs) (- rem 1) (cons (car xs) acc)))))

(define (lir-stream-mark sink)
  (let ((gfd (vector-ref sink 5))
        (fbox (vector-ref sink 6)))
    (vector (vector-ref sink 1)
            (vector-ref sink 2)
            (if gfd (gfd-slot-count gfd) 0)
            (if (pair? fbox) (length (car fbox)) 0))))

(define (lir-stream-rewind! sink mark)
  (let ((cur-rb (vector-ref sink 3))
        (max-rb (vector-ref sink 8)))
    (if (and (>= cur-rb max-rb)
             (not (= (vector-ref sink 2) (vector-ref mark 1))))
        (error "lir-stream-rewind!: rollback limit exceeded (CWE-400)" 'stream-rollback-limit)
        (let ((gfd (vector-ref sink 5))
              (fbox (vector-ref sink 6))
              (target-ops (vector-ref mark 1))
              (target-gfd (vector-ref mark 2))
              (target-fields (vector-ref mark 3)))
          (if (or (< target-ops (vector-ref sink 2))
                  (and gfd (< target-gfd (gfd-slot-count gfd)))
                  (and (pair? fbox) (< target-fields (length (car fbox)))))
              (if (>= cur-rb max-rb)
                  (error "lir-stream-rewind!: rollback limit exceeded (CWE-400)" 'stream-rollback-limit)
                  (vector-set! sink 3 (+ cur-rb 1))))
          (vector-set! sink 1 (vector-ref mark 0))
          (vector-set! sink 2 target-ops)
          (if gfd (gfd-truncate-slots! gfd target-gfd))
          (if (and (pair? fbox) (< target-fields (length (car fbox))))
              (set-car! fbox (%cs-take-n (car fbox) target-fields)))
          #t))))

(define (lir-stream-finalize sink)
  (reverse (vector-ref sink 1)))

(define (lir-stream-stats sink)
  (list (cons 'ops (vector-ref sink 2))
        (cons 'rollbacks (vector-ref sink 3))
        (cons 'ast-allocs (vector-ref sink 4))))

(define (lir-stream-make-tx-hooks sink)
  (cons (lambda () (lir-stream-mark sink))
        (lambda (m) (lir-stream-rewind! sink m))))

;; Zero-token-list, zero-AST-allocation scanner state: #(pos line col)
(define (%cs-skip-ws src len st)
  (let loop ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))
    (if (>= i len)
        (begin (vector-set! st 0 i) (vector-set! st 1 ln) (vector-set! st 2 cl))
        (let ((c (string-ref src i)))
          (cond
            ((char=? c #\newline) (loop (+ i 1) (+ ln 1) 1))
            ((%cogen-host-ws? c) (loop (+ i 1) ln (+ cl 1)))
            ((char=? c #\#)
             (let sk ((j (+ i 1)))
               (if (or (>= j len) (char=? (string-ref src j) #\newline))
                   (loop j ln (+ cl (- j i)))
                   (sk (+ j 1)))))
            (else (vector-set! st 0 i) (vector-set! st 1 ln) (vector-set! st 2 cl)))))))

(define (%cs-wrap mode track? ln cl gfile ifile node)
  (cond
    ((eq? mode 'spec) (if track? (list '%gspan ln cl (%cogen-spec-strip node)) node))
    ((and (string? gfile) (string? ifile)) (cogen-attach-dual-span node gfile ln cl ifile 1 1))
    (else node)))

(define (%cs-emit sink node)
  (if sink (lir-stream-emit! sink node))
  node)

(define (%cs-const? mode n)
  (if (eq? mode 'spec)
      (%cogen-spec-const? n)
      (let ((u (if (ast-has-span? n) (ast-strip-span n) n)))
        (and (pair? u) (eq? (car u) 'LIR-CONST) (number? (cadr u))))))

(define (%cs-const-val mode n)
  (if (eq? mode 'spec)
      (%cogen-spec-const-val n)
      (cadr (if (ast-has-span? n) (ast-strip-span n) n))))

(define (%cs-mk-const mode sink val)
  (%cs-emit sink (if (eq? mode 'spec) (list 'const val) (make-lir-const val))))

(define (%cs-mk-var mode gfd fbox sink sym)
  (if (eq? mode 'spec)
      (begin (%cogen-record-field! fbox sym) (%cs-emit sink (list 'var sym)))
      (let* ((ex (gfd-lookup-slot gfd sym))
             (idx (if ex ex (gfd-add-slot! gfd sym 'any))))
        (%cs-emit sink (make-lir-slot-ref idx sym)))))

(define (%cs-mk-not mode sink o)
  (if (%cs-const? mode o)
      (%cs-mk-const mode sink (if (= (%cs-const-val mode o) 0) 1 0))
      (%cs-emit sink (if (eq? mode 'spec) (list 'not o) (make-lir-unop 'not o)))))

(define (%cs-mk-binop mode sink op l r)
  (if (and (%cs-const? mode l) (%cs-const? mode r))
      (let ((f (%cogen-host-fold-binop op (%cs-const-val mode l) (%cs-const-val mode r))))
        (if f
            (%cs-mk-const mode sink f)
            (%cs-emit sink (if (eq? mode 'spec) (list 'binop op l r) (make-lir-binop op l r)))))
      (%cs-emit sink (if (eq? mode 'spec) (list 'binop op l r) (make-lir-binop op l r)))))

(define (%cs-mk-bool mode sink x)
  (if (eq? mode 'spec)
      (list 'bool x)
      (make-lir-binop '!= x (make-lir-const 0))))

(define (%cs-mk-if mode sink c t e)
  (%cs-emit sink (if (eq? mode 'spec) (list 'if c t e) (make-lir-if c t e))))

(define (%cs-mark gfd fbox sink)
  (if sink
      (lir-stream-mark sink)
      (vector #f 0 (if gfd (gfd-slot-count gfd) 0) (if (pair? fbox) (length (car fbox)) 0))))

(define (%cs-rewind! gfd fbox sink mark)
  (if sink
      (lir-stream-rewind! sink mark)
      (let ((tg (vector-ref mark 2))
            (tf (vector-ref mark 3)))
        (if gfd (gfd-truncate-slots! gfd tg))
        (if (and (pair? fbox) (< tf (length (car fbox))))
            (set-car! fbox (%cs-take-n (car fbox) tf))))))

(define (%cs-parse-primary src len st mode gfd fbox track? sink gfile ifile depth)
  (%cs-skip-ws src len st)
  (let ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))
    (cond
      ((> depth *cogen-max-recursion-depth*)
       (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)"))
      ((>= i len)
       (list 'err 1 1 "Unexpected end of input while parsing primary expression"))
      (else
       (let ((c (string-ref src i)))
         (cond
           ((%cogen-host-digit? c)
            (let lp ((j (+ i 1)))
              (if (and (< j len) (%cogen-host-digit? (string-ref src j)))
                  (lp (+ j 1))
                  (let ((num (string->number (substring src i j))))
                    (vector-set! st 0 j)
                    (vector-set! st 2 (+ cl (- j i)))
                    (list 'ok (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-const mode sink num)))))))
           ((%cogen-host-ident-start? c)
            (let lp ((j (+ i 1)))
              (if (and (< j len) (%cogen-host-ident-cont? (string-ref src j)))
                  (lp (+ j 1))
                  (let ((sym (string->symbol (substring src i j))))
                    (vector-set! st 0 j)
                    (vector-set! st 2 (+ cl (- j i)))
                    (list 'ok (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-var mode gfd fbox sink sym)))))))
           ((char=? c #\()
            (vector-set! st 0 (+ i 1))
            (vector-set! st 2 (+ cl 1))
            (let ((sub (%cs-parse-ternary src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
              (if (eq? (car sub) 'err)
                  sub
                  (begin
                    (%cs-skip-ws src len st)
                    (let ((j (vector-ref st 0)))
                      (if (and (< j len) (char=? (string-ref src j) #\)))
                          (begin
                            (vector-set! st 0 (+ j 1))
                            (vector-set! st 2 (+ (vector-ref st 2) 1))
                            sub)
                          (list 'err ln cl "Expected matching ')'")))))))
           (else
            (list 'err ln cl "Unexpected token in guest expression"))))))))

(define (%cs-parse-unary src len st mode gfd fbox track? sink gfile ifile depth)
  (%cs-skip-ws src len st)
  (if (> depth *cogen-max-recursion-depth*)
      (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)")
      (let* ((i (vector-ref st 0))
             (ln (vector-ref st 1))
             (cl (vector-ref st 2))
             (c (if (< i len) (string-ref src i) #\null))
             (c2 (if (< (+ i 1) len) (string-ref src (+ i 1)) #\null)))
        (cond
          ((and (char=? c #\!) (not (char=? c2 #\=)))
           (vector-set! st 0 (+ i 1))
           (vector-set! st 2 (+ cl 1))
           (let ((sub (%cs-parse-unary src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
             (if (eq? (car sub) 'err)
                 sub
                 (list 'ok (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-not mode sink (cadr sub)))))))
          ((char=? c #\-)
           (vector-set! st 0 (+ i 1))
           (vector-set! st 2 (+ cl 1))
           (let ((sub (%cs-parse-unary src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
             (if (eq? (car sub) 'err)
                 sub
                 (list 'ok (%cs-wrap mode track? ln cl gfile ifile
                                     (%cs-mk-binop mode sink '- (%cs-mk-const mode sink 0) (cadr sub)))))))
          (else
           (%cs-parse-primary src len st mode gfd fbox track? sink gfile ifile (+ depth 1)))))))

(define (%cs-parse-mul src len st mode gfd fbox track? sink gfile ifile depth)
  (let ((lr (%cs-parse-unary src len st mode gfd fbox track? sink gfile ifile depth)))
    (if (eq? (car lr) 'err)
        lr
        (let lp ((lhs (cadr lr)))
          (%cs-skip-ws src len st)
          (let* ((i (vector-ref st 0))
                 (ln (vector-ref st 1))
                 (cl (vector-ref st 2))
                 (c (if (< i len) (string-ref src i) #\null)))
            (if (or (char=? c #\*) (char=? c #\/) (char=? c #\%))
                (let ((op (cond ((char=? c #\*) '*) ((char=? c #\/) '/) (else '%))))
                  (vector-set! st 0 (+ i 1))
                  (vector-set! st 2 (+ cl 1))
                  (let ((rr (%cs-parse-unary src len st mode gfd fbox track? sink gfile ifile depth)))
                    (if (eq? (car rr) 'err)
                        rr
                        (lp (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-binop mode sink op lhs (cadr rr)))))))
                (list 'ok lhs)))))))

(define (%cs-parse-add src len st mode gfd fbox track? sink gfile ifile depth)
  (let ((lr (%cs-parse-mul src len st mode gfd fbox track? sink gfile ifile depth)))
    (if (eq? (car lr) 'err)
        lr
        (let lp ((lhs (cadr lr)))
          (%cs-skip-ws src len st)
          (let* ((i (vector-ref st 0))
                 (ln (vector-ref st 1))
                 (cl (vector-ref st 2))
                 (c (if (< i len) (string-ref src i) #\null)))
            (if (or (char=? c #\+) (char=? c #\-))
                (let ((op (if (char=? c #\+) '+ '-)))
                  (vector-set! st 0 (+ i 1))
                  (vector-set! st 2 (+ cl 1))
                  (let ((rr (%cs-parse-mul src len st mode gfd fbox track? sink gfile ifile depth)))
                    (if (eq? (car rr) 'err)
                        rr
                        (lp (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-binop mode sink op lhs (cadr rr)))))))
                (list 'ok lhs)))))))

(define (%cs-parse-cmp src len st mode gfd fbox track? sink gfile ifile depth)
  (let ((lr (%cs-parse-add src len st mode gfd fbox track? sink gfile ifile depth)))
    (if (eq? (car lr) 'err)
        lr
        (let lp ((lhs (cadr lr)))
          (%cs-skip-ws src len st)
          (let* ((i (vector-ref st 0))
                 (ln (vector-ref st 1))
                 (cl (vector-ref st 2))
                 (c (if (< i len) (string-ref src i) #\null))
                 (c2 (if (< (+ i 1) len) (string-ref src (+ i 1)) #\null))
                 (m (cond ((and (char=? c #\=) (char=? c2 #\=)) (cons '== 2))
                          ((and (char=? c #\!) (char=? c2 #\=)) (cons '!= 2))
                          ((and (char=? c #\<) (char=? c2 #\=)) (cons '<= 2))
                          ((and (char=? c #\>) (char=? c2 #\=)) (cons '>= 2))
                          ((char=? c #\<) (cons '< 1))
                          ((char=? c #\>) (cons '> 1))
                          (else #f))))
            (if m
                (begin
                  (vector-set! st 0 (+ i (cdr m)))
                  (vector-set! st 2 (+ cl (cdr m)))
                  (let ((rr (%cs-parse-add src len st mode gfd fbox track? sink gfile ifile depth)))
                    (if (eq? (car rr) 'err)
                        rr
                        (lp (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-binop mode sink (car m) lhs (cadr rr)))))))
                (list 'ok lhs)))))))

(define (%cs-parse-and src len st mode gfd fbox track? sink gfile ifile depth)
  (let ((lr (%cs-parse-cmp src len st mode gfd fbox track? sink gfile ifile depth)))
    (if (eq? (car lr) 'err)
        lr
        (let lp ((lhs (cadr lr)))
          (%cs-skip-ws src len st)
          (let ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))
            (if (and (< (+ i 1) len) (char=? (string-ref src i) #\&) (char=? (string-ref src (+ i 1)) #\&))
                (begin
                  (vector-set! st 0 (+ i 2))
                  (vector-set! st 2 (+ cl 2))
                  (if (and (%cs-const? mode lhs) (= (%cs-const-val mode lhs) 0))
                      (let* ((mk (%cs-mark gfd fbox sink))
                             (rr (%cs-parse-cmp src len st mode gfd fbox track? sink gfile ifile depth)))
                        (%cs-rewind! gfd fbox sink mk)
                        (if (eq? (car rr) 'err) rr (lp (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-const mode sink 0)))))
                      (let ((rr (%cs-parse-cmp src len st mode gfd fbox track? sink gfile ifile depth)))
                        (if (eq? (car rr) 'err)
                            rr
                            (let* ((r (cadr rr))
                                   (node (cond
                                           ((%cs-const? mode lhs)
                                            (if (%cs-const? mode r)
                                                (%cs-mk-const mode sink (if (= (%cs-const-val mode r) 0) 0 1))
                                                (%cs-mk-bool mode sink r)))
                                           ((and (%cs-const? mode r) (= (%cs-const-val mode r) 0))
                                            (%cs-mk-const mode sink 0))
                                           ((%cs-const? mode r)
                                            (%cs-mk-bool mode sink lhs))
                                           (else
                                            (%cs-emit sink (if (eq? mode 'spec) (list 'and lhs r) (make-lir-binop 'AND lhs r)))))))
                              (lp (%cs-wrap mode track? ln cl gfile ifile node)))))))
                (list 'ok lhs)))))))

(define (%cs-parse-or src len st mode gfd fbox track? sink gfile ifile depth)
  (let ((lr (%cs-parse-and src len st mode gfd fbox track? sink gfile ifile depth)))
    (if (eq? (car lr) 'err)
        lr
        (let lp ((lhs (cadr lr)))
          (%cs-skip-ws src len st)
          (let ((i (vector-ref st 0)) (ln (vector-ref st 1)) (cl (vector-ref st 2)))
            (if (and (< (+ i 1) len) (char=? (string-ref src i) #\|) (char=? (string-ref src (+ i 1)) #\|))
                (begin
                  (vector-set! st 0 (+ i 2))
                  (vector-set! st 2 (+ cl 2))
                  (if (and (%cs-const? mode lhs) (not (= (%cs-const-val mode lhs) 0)))
                      (let* ((mk (%cs-mark gfd fbox sink))
                             (rr (%cs-parse-and src len st mode gfd fbox track? sink gfile ifile depth)))
                        (%cs-rewind! gfd fbox sink mk)
                        (if (eq? (car rr) 'err) rr (lp (%cs-wrap mode track? ln cl gfile ifile (%cs-mk-const mode sink 1)))))
                      (let ((rr (%cs-parse-and src len st mode gfd fbox track? sink gfile ifile depth)))
                        (if (eq? (car rr) 'err)
                            rr
                            (let* ((r (cadr rr))
                                   (node (cond
                                           ((%cs-const? mode lhs)
                                            (if (%cs-const? mode r)
                                                (%cs-mk-const mode sink (if (= (%cs-const-val mode r) 0) 0 1))
                                                (%cs-mk-bool mode sink r)))
                                           ((and (%cs-const? mode r) (not (= (%cs-const-val mode r) 0)))
                                            (%cs-mk-const mode sink 1))
                                           ((%cs-const? mode r)
                                            (%cs-mk-bool mode sink lhs))
                                           (else
                                            (%cs-emit sink (if (eq? mode 'spec) (list 'or lhs r) (make-lir-binop 'OR lhs r)))))))
                              (lp (%cs-wrap mode track? ln cl gfile ifile node)))))))
                (list 'ok lhs)))))))

(define (%cs-parse-ternary src len st mode gfd fbox track? sink gfile ifile depth)
  (if (> depth *cogen-max-recursion-depth*)
      (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)")
      (let ((cr (%cs-parse-or src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
        (if (eq? (car cr) 'err)
            cr
            (begin
              (%cs-skip-ws src len st)
              (let ((i (vector-ref st 0)) (qln (vector-ref st 1)) (qcl (vector-ref st 2)))
                (if (and (< i len) (char=? (string-ref src i) #\?))
                    (begin
                      (vector-set! st 0 (+ i 1))
                      (vector-set! st 2 (+ qcl 1))
                      (let* ((cnode (cadr cr))
                             (static-c? (%cs-const? mode cnode))
                             (cval (if static-c? (not (= (%cs-const-val mode cnode) 0)) #f))
                             (tmk (if (and static-c? (not cval)) (%cs-mark gfd fbox sink) #f))
                             (tr (%cs-parse-ternary src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
                        (if tmk (%cs-rewind! gfd fbox sink tmk))
                        (if (eq? (car tr) 'err)
                            tr
                            (begin
                              (%cs-skip-ws src len st)
                              (let ((j (vector-ref st 0)))
                                (if (and (< j len) (char=? (string-ref src j) #\:))
                                    (begin
                                      (vector-set! st 0 (+ j 1))
                                      (vector-set! st 2 (+ (vector-ref st 2) 1))
                                      (let* ((emk (if (and static-c? cval) (%cs-mark gfd fbox sink) #f))
                                             (er (%cs-parse-ternary src len st mode gfd fbox track? sink gfile ifile (+ depth 1))))
                                        (if emk (%cs-rewind! gfd fbox sink emk))
                                        (if (eq? (car er) 'err)
                                            er
                                            (let ((node (if static-c?
                                                            (if cval (cadr tr) (cadr er))
                                                            (%cs-mk-if mode sink cnode (cadr tr) (cadr er)))))
                                              (list 'ok (%cs-wrap mode track? qln qcl gfile ifile node))))))
                                    (list 'err qln qcl "Expected ':' in ternary expression")))))))
                    cr)))))))

(define (%cs-run-infix src mode gfd fbox track? sink gfile ifile)
  (let ((len (string-length src))
        (st (vector 0 1 1)))
    (%cs-skip-ws src len st)
    (if (>= (vector-ref st 0) len)
        (list 'err 1 1 "Empty guest rule file")
        (let ((res (%cs-parse-ternary src len st mode gfd fbox track? sink gfile ifile 0)))
          (if (eq? (car res) 'err)
              res
              (begin
                (%cs-skip-ws src len st)
                (if (>= (vector-ref st 0) len)
                    res
                    (list 'err (vector-ref st 1) (vector-ref st 2)
                          "Unexpected trailing tokens in guest rule"))))))))

(define %cogen-stream-specialize-guest
  (case-lambda
    ((src fields-box track?)
     (%cs-run-infix src 'spec #f fields-box track? #f #f #f))
    ((src fields-box track? sink)
     (%cs-run-infix src 'spec #f fields-box track? sink #f #f))))

(define cogen-stream-lower-infix
  (case-lambda
    ((src gfd)
     (%cs-run-infix src 'lir gfd #f #f #f #f #f))
    ((src gfd sink guest-file interp-file)
     (%cs-run-infix src 'lir gfd #f (and (string? guest-file) (string? interp-file)) sink guest-file interp-file))))

;;; -----------------------------------------------------------------------
;;; 6b. Host-Side 1st Futamura Specialization (--input <guest-file>, #1135)
;;; -----------------------------------------------------------------------

(define (%cogen-host-ws? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(define (%cogen-host-digit? c)
  (and (char>=? c #\0) (char<=? c #\9)))

(define (%cogen-host-ident-start? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))
      (char=? c #\_)))

(define (%cogen-host-ident-cont? c)
  (or (%cogen-host-ident-start? c) (%cogen-host-digit? c)))

(define (%cogen-host-mk-tok kind val line col)
  (vector kind val line col))

(define (%cogen-host-tok-kind t) (vector-ref t 0))
(define (%cogen-host-tok-val t)  (vector-ref t 1))
(define (%cogen-host-tok-line t) (vector-ref t 2))
(define (%cogen-host-tok-col t)  (vector-ref t 3))

(define (%cogen-host-tokenize-infix src)
  (let ((len (string-length src)))
    (let loop ((i 0) (line 1) (col 1) (acc '()))
      (if (>= i len)
          (list 'ok (reverse acc))
          (let ((c (string-ref src i)))
            (cond
              ((char=? c #\newline) (loop (+ i 1) (+ line 1) 1 acc))
              ((%cogen-host-ws? c)  (loop (+ i 1) line (+ col 1) acc))
              ((char=? c #\#)
               (let skip ((j (+ i 1)))
                 (if (or (>= j len) (char=? (string-ref src j) #\newline))
                     (loop j line (+ col (- j i)) acc)
                     (skip (+ j 1)))))
              ((char=? c #\() (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'lparen "(" line col) acc)))
              ((char=? c #\)) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'rparen ")" line col) acc)))
              ((char=? c #\?) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'qmark "?" line col) acc)))
              ((char=? c #\:) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'colon ":" line col) acc)))
              ((char=? c #\+) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '+ line col) acc)))
              ((char=? c #\-) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '- line col) acc)))
              ((char=? c #\*) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '* line col) acc)))
              ((char=? c #\/) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '/ line col) acc)))
              ((char=? c #\%) (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '% line col) acc)))
              ((char=? c #\=)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\=))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op '== line col) acc))
                   (list 'err line col "Unexpected '=' in guest rule (did you mean '=='?)")))
              ((char=? c #\!)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\=))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op '!= line col) acc))
                   (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op 'not-op line col) acc))))
              ((char=? c #\<)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\=))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op '<= line col) acc))
                   (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '< line col) acc))))
              ((char=? c #\>)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\=))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op '>= line col) acc))
                   (loop (+ i 1) line (+ col 1) (cons (%cogen-host-mk-tok 'op '> line col) acc))))
              ((char=? c #\&)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\&))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op 'and-op line col) acc))
                   (list 'err line col "Unexpected '&' in guest rule (did you mean '&&'?)")))
              ((char=? c #\|)
               (if (and (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\|))
                   (loop (+ i 2) line (+ col 2) (cons (%cogen-host-mk-tok 'op 'or-op line col) acc))
                   (list 'err line col "Unexpected '|' in guest rule (did you mean '||'?)")))
              ((%cogen-host-digit? c)
               (let nloop ((j (+ i 1)))
                 (if (and (< j len) (%cogen-host-digit? (string-ref src j)))
                     (nloop (+ j 1))
                     (let ((num (string->number (substring src i j))))
                       (loop j line (+ col (- j i)) (cons (%cogen-host-mk-tok 'num num line col) acc))))))
              ((%cogen-host-ident-start? c)
               (let iloop ((j (+ i 1)))
                 (if (and (< j len) (%cogen-host-ident-cont? (string-ref src j)))
                     (iloop (+ j 1))
                     (let ((sym (string->symbol (substring src i j))))
                       (loop j line (+ col (- j i)) (cons (%cogen-host-mk-tok 'ident sym line col) acc))))))
              (else
               (list 'err line col (string-append "Unexpected character in guest rule: " (string c))))))))))

(define (%cogen-gspan? x)
  (and (pair? x) (eq? (car x) '%gspan)
       (pair? (cdr x)) (pair? (cddr x)) (pair? (cdddr x))))
(define (%cogen-gspan-line x) (cadr x))
(define (%cogen-gspan-col x) (caddr x))
(define (%cogen-gspan-inner x) (cadddr x))
(define (%cogen-wrap-gspan track? line col node)
  (if track? (list '%gspan line col node) node))

(define (%cogen-host-parse-primary ts depth track?)
  (cond
    ((> depth *cogen-max-recursion-depth*)
     (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)"))
    ((null? ts)
     (list 'err 1 1 "Unexpected end of input while parsing primary expression"))
    (else
     (let* ((t (car ts))
            (k (%cogen-host-tok-kind t))
            (v (%cogen-host-tok-val t))
            (ln (%cogen-host-tok-line t))
            (cl (%cogen-host-tok-col t)))
       (cond
         ((eq? k 'num) (list 'ok (%cogen-wrap-gspan track? ln cl v) (cdr ts)))
         ((eq? k 'ident) (list 'ok (%cogen-wrap-gspan track? ln cl v) (cdr ts)))
         ((eq? k 'lparen)
          (let ((sub (%cogen-host-parse-ternary (cdr ts) (+ depth 1) track?)))
            (if (eq? (car sub) 'err)
                sub
                (let ((rem (caddr sub)))
                  (if (and (pair? rem) (eq? (%cogen-host-tok-kind (car rem)) 'rparen))
                      (list 'ok (cadr sub) (cdr rem))
                      (list 'err ln cl "Expected matching ')'"))))))
         (else
          (list 'err ln cl "Unexpected token in guest expression")))))))

(define (%cogen-host-parse-unary ts depth track?)
  (if (> depth *cogen-max-recursion-depth*)
      (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)")
      (if (and (pair? ts)
               (eq? (%cogen-host-tok-kind (car ts)) 'op)
               (eq? (%cogen-host-tok-val (car ts)) 'not-op))
          (let* ((ln (%cogen-host-tok-line (car ts)))
                 (cl (%cogen-host-tok-col (car ts)))
                 (sub (%cogen-host-parse-unary (cdr ts) (+ depth 1) track?)))
            (if (eq? (car sub) 'err)
                sub
                (list 'ok (%cogen-wrap-gspan track? ln cl (list 'not (cadr sub))) (caddr sub))))
          (if (and (pair? ts)
                   (eq? (%cogen-host-tok-kind (car ts)) 'op)
                   (eq? (%cogen-host-tok-val (car ts)) '-))
              (let* ((ln (%cogen-host-tok-line (car ts)))
                     (cl (%cogen-host-tok-col (car ts)))
                     (sub (%cogen-host-parse-unary (cdr ts) (+ depth 1) track?)))
                (if (eq? (car sub) 'err)
                    sub
                    (list 'ok (%cogen-wrap-gspan track? ln cl (list '- 0 (cadr sub))) (caddr sub))))
              (%cogen-host-parse-primary ts (+ depth 1) track?)))))

(define (%cogen-host-parse-mul ts depth track?)
  (let ((lhs-res (%cogen-host-parse-unary ts depth track?)))
    (if (eq? (car lhs-res) 'err)
        lhs-res
        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))
          (if (and (pair? rem)
                   (eq? (%cogen-host-tok-kind (car rem)) 'op)
                   (memq (%cogen-host-tok-val (car rem)) '(* / %)))
              (let* ((op (%cogen-host-tok-val (car rem)))
                     (ln (%cogen-host-tok-line (car rem)))
                     (cl (%cogen-host-tok-col (car rem)))
                     (rhs-res (%cogen-host-parse-unary (cdr rem) depth track?)))
                (if (eq? (car rhs-res) 'err)
                    rhs-res
                    (loop (%cogen-wrap-gspan track? ln cl (list op lhs (cadr rhs-res))) (caddr rhs-res))))
              (list 'ok lhs rem))))))

(define (%cogen-host-parse-add ts depth track?)
  (let ((lhs-res (%cogen-host-parse-mul ts depth track?)))
    (if (eq? (car lhs-res) 'err)
        lhs-res
        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))
          (if (and (pair? rem)
                   (eq? (%cogen-host-tok-kind (car rem)) 'op)
                   (memq (%cogen-host-tok-val (car rem)) '(+ -)))
              (let* ((op (%cogen-host-tok-val (car rem)))
                     (ln (%cogen-host-tok-line (car rem)))
                     (cl (%cogen-host-tok-col (car rem)))
                     (rhs-res (%cogen-host-parse-mul (cdr rem) depth track?)))
                (if (eq? (car rhs-res) 'err)
                    rhs-res
                    (loop (%cogen-wrap-gspan track? ln cl (list op lhs (cadr rhs-res))) (caddr rhs-res))))
              (list 'ok lhs rem))))))

(define (%cogen-host-parse-cmp ts depth track?)
  (let ((lhs-res (%cogen-host-parse-add ts depth track?)))
    (if (eq? (car lhs-res) 'err)
        lhs-res
        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))
          (if (and (pair? rem)
                   (eq? (%cogen-host-tok-kind (car rem)) 'op)
                   (memq (%cogen-host-tok-val (car rem)) '(== != < <= > >=)))
              (let* ((op (%cogen-host-tok-val (car rem)))
                     (ln (%cogen-host-tok-line (car rem)))
                     (cl (%cogen-host-tok-col (car rem)))
                     (rhs-res (%cogen-host-parse-add (cdr rem) depth track?)))
                (if (eq? (car rhs-res) 'err)
                    rhs-res
                    (loop (%cogen-wrap-gspan track? ln cl (list op lhs (cadr rhs-res))) (caddr rhs-res))))
              (list 'ok lhs rem))))))

(define (%cogen-host-parse-and ts depth track?)
  (let ((lhs-res (%cogen-host-parse-cmp ts depth track?)))
    (if (eq? (car lhs-res) 'err)
        lhs-res
        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))
          (if (and (pair? rem)
                   (eq? (%cogen-host-tok-kind (car rem)) 'op)
                   (eq? (%cogen-host-tok-val (car rem)) 'and-op))
              (let* ((ln (%cogen-host-tok-line (car rem)))
                     (cl (%cogen-host-tok-col (car rem)))
                     (rhs-res (%cogen-host-parse-cmp (cdr rem) depth track?)))
                (if (eq? (car rhs-res) 'err)
                    rhs-res
                    (loop (%cogen-wrap-gspan track? ln cl (list 'and lhs (cadr rhs-res))) (caddr rhs-res))))
              (list 'ok lhs rem))))))

(define (%cogen-host-parse-or ts depth track?)
  (let ((lhs-res (%cogen-host-parse-and ts depth track?)))
    (if (eq? (car lhs-res) 'err)
        lhs-res
        (let loop ((lhs (cadr lhs-res)) (rem (caddr lhs-res)))
          (if (and (pair? rem)
                   (eq? (%cogen-host-tok-kind (car rem)) 'op)
                   (eq? (%cogen-host-tok-val (car rem)) 'or-op))
              (let* ((ln (%cogen-host-tok-line (car rem)))
                     (cl (%cogen-host-tok-col (car rem)))
                     (rhs-res (%cogen-host-parse-and (cdr rem) depth track?)))
                (if (eq? (car rhs-res) 'err)
                    rhs-res
                    (loop (%cogen-wrap-gspan track? ln cl (list 'or lhs (cadr rhs-res))) (caddr rhs-res))))
              (list 'ok lhs rem))))))

(define (%cogen-host-parse-ternary ts depth track?)
  (if (> depth *cogen-max-recursion-depth*)
      (list 'err 1 1 "Parser recursion depth limit exceeded (CWE-400)")
      (let ((cond-res (%cogen-host-parse-or ts (+ depth 1) track?)))
        (if (eq? (car cond-res) 'err)
            cond-res
            (let ((rem (caddr cond-res)))
              (if (and (pair? rem) (eq? (%cogen-host-tok-kind (car rem)) 'qmark))
                  (let* ((qln (%cogen-host-tok-line (car rem)))
                         (qcl (%cogen-host-tok-col (car rem)))
                         (then-res (%cogen-host-parse-ternary (cdr rem) (+ depth 1) track?)))
                    (if (eq? (car then-res) 'err)
                        then-res
                        (let ((rem2 (caddr then-res)))
                          (if (and (pair? rem2) (eq? (%cogen-host-tok-kind (car rem2)) 'colon))
                              (let ((else-res (%cogen-host-parse-ternary (cdr rem2) (+ depth 1) track?)))
                                (if (eq? (car else-res) 'err)
                                    else-res
                                    (list 'ok (%cogen-wrap-gspan track? qln qcl
                                                                 (list 'if (cadr cond-res) (cadr then-res) (cadr else-res)))
                                          (caddr else-res))))
                              (list 'err qln qcl
                                    "Expected ':' in ternary expression")))))
                  cond-res))))))

(define (%cogen-host-parse-guest-ex src track?)
  (let ((tok-res (%cogen-host-tokenize-infix src)))
    (if (eq? (car tok-res) 'err)
        tok-res
        (let ((toks (cadr tok-res)))
          (if (null? toks)
              (list 'err 1 1 "Empty guest rule file")
              (let ((p-res (%cogen-host-parse-ternary toks 0 track?)))
                (if (eq? (car p-res) 'err)
                    p-res
                    (if (null? (caddr p-res))
                        (list 'ok (cadr p-res))
                        (let ((bad (car (caddr p-res))))
                          (list 'err (%cogen-host-tok-line bad) (%cogen-host-tok-col bad)
                                "Unexpected trailing tokens in guest rule"))))))))))

(define (%cogen-host-parse-guest src)
  (%cogen-host-parse-guest-ex src #f))

(define (%cogen-record-field! fields-box sym)
  (let ((cur (car fields-box)))
    (if (not (memq sym cur))
        (set-car! fields-box (append cur (list sym))))
    sym))

(define (%cogen-host-fold-binop op l r)
  (case op
    ((+) (+ l r))
    ((-) (- l r))
    ((*) (* l r))
    ((/) (if (= r 0) #f (quotient l r)))
    ((%) (if (= r 0) #f (modulo l r)))
    ((==) (if (= l r) 1 0))
    ((!=) (if (= l r) 0 1))
    ((<)  (if (< l r) 1 0))
    ((<=) (if (<= l r) 1 0))
    ((>)  (if (> l r) 1 0))
    ((>=) (if (>= l r) 1 0))
    (else #f)))

;; Now-stage specialization: folds constants, short-circuits static logic/branches,
;; leaves unbound field references and dynamic ops in clean residual AST.
(define (%cogen-spec-strip n)
  (if (%cogen-gspan? n) (%cogen-spec-strip (%cogen-gspan-inner n)) n))

(define (%cogen-spec-const? n)
  (let ((u (%cogen-spec-strip n)))
    (and (pair? u) (eq? (car u) 'const))))

(define (%cogen-spec-const-val n)
  (cadr (%cogen-spec-strip n)))

(define (%cogen-host-specialize node fields-box depth)
  (if (> depth *cogen-max-recursion-depth*)
      (error "cogen-specialize: recursion depth limit exceeded (CWE-400)" depth)
      (cond
        ((%cogen-gspan? node)
         (let* ((ln (%cogen-gspan-line node))
                (cl (%cogen-gspan-col node))
                (res (%cogen-host-specialize (%cogen-gspan-inner node) fields-box depth)))
           (list '%gspan ln cl (%cogen-spec-strip res))))
        ((number? node) (list 'const node))
        ((symbol? node)
         (%cogen-record-field! fields-box node)
         (list 'var node))
        ((pair? node)
         (let ((tag (car node)))
           (cond
             ((eq? tag 'not)
              (let ((o (%cogen-host-specialize (cadr node) fields-box (+ depth 1))))
                (if (%cogen-spec-const? o)
                    (list 'const (if (= (%cogen-spec-const-val o) 0) 1 0))
                    (list 'not o))))
             ((eq? tag 'and)
              (let ((l (%cogen-host-specialize (cadr node) fields-box (+ depth 1))))
                (if (and (%cogen-spec-const? l) (= (%cogen-spec-const-val l) 0))
                    (list 'const 0)
                    (let ((r (%cogen-host-specialize (caddr node) fields-box (+ depth 1))))
                      (cond
                        ((%cogen-spec-const? l)
                         (if (%cogen-spec-const? r)
                             (list 'const (if (= (%cogen-spec-const-val r) 0) 0 1))
                             (list 'bool r)))
                        ((and (%cogen-spec-const? r) (= (%cogen-spec-const-val r) 0))
                         (list 'const 0))
                        ((%cogen-spec-const? r)
                         (list 'bool l))
                        (else
                         (list 'and l r)))))))
             ((eq? tag 'or)
              (let ((l (%cogen-host-specialize (cadr node) fields-box (+ depth 1))))
                (if (and (%cogen-spec-const? l) (not (= (%cogen-spec-const-val l) 0)))
                    (list 'const 1)
                    (let ((r (%cogen-host-specialize (caddr node) fields-box (+ depth 1))))
                      (cond
                        ((%cogen-spec-const? l)
                         (if (%cogen-spec-const? r)
                             (list 'const (if (= (%cogen-spec-const-val r) 0) 0 1))
                             (list 'bool r)))
                        ((and (%cogen-spec-const? r) (not (= (%cogen-spec-const-val r) 0)))
                         (list 'const 1))
                        ((%cogen-spec-const? r)
                         (list 'bool l))
                        (else
                         (list 'or l r)))))))
             ((eq? tag 'if)
              (let ((c (%cogen-host-specialize (cadr node) fields-box (+ depth 1))))
                (if (%cogen-spec-const? c)
                    (if (not (= (%cogen-spec-const-val c) 0))
                        (%cogen-host-specialize (caddr node) fields-box (+ depth 1))
                        (%cogen-host-specialize (cadddr node) fields-box (+ depth 1)))
                    (list 'if c
                          (%cogen-host-specialize (caddr node) fields-box (+ depth 1))
                          (%cogen-host-specialize (cadddr node) fields-box (+ depth 1))))))
             ((memq tag '(+ - * / % == != < <= > >=))
              (let ((l (%cogen-host-specialize (cadr node) fields-box (+ depth 1)))
                    (r (%cogen-host-specialize (caddr node) fields-box (+ depth 1))))
                (if (and (%cogen-spec-const? l) (%cogen-spec-const? r))
                    (let ((folded (%cogen-host-fold-binop tag (%cogen-spec-const-val l) (%cogen-spec-const-val r))))
                      (if folded
                          (list 'const folded)
                          (list 'binop tag l r)))
                    (list 'binop tag l r))))
             (else
              (error "cogen-specialize: unsupported AST node" tag)))))
        (else
         (error "cogen-specialize: invalid AST node" node)))))

(define (%cogen-host-res->scm-cond n)
  (case (car n)
    ((const) (not (= (cadr n) 0)))
    ((var)   (list 'not (list '= (cadr n) 0)))
    ((bool)  (%cogen-host-res->scm-cond (cadr n)))
    ((not)   (list 'not (%cogen-host-res->scm-cond (cadr n))))
    ((and)   (list 'and (%cogen-host-res->scm-cond (cadr n))
                        (%cogen-host-res->scm-cond (caddr n))))
    ((or)    (list 'or (%cogen-host-res->scm-cond (cadr n))
                       (%cogen-host-res->scm-cond (caddr n))))
    ((binop)
     (let ((op (cadr n))
           (l (%cogen-host-res->scm-val (caddr n)))
           (r (%cogen-host-res->scm-val (cadddr n))))
       (case op
         ((==) (list '= l r))
         ((!=) (list 'not (list '= l r)))
         ((< <= > >=) (list op l r))
         (else (list 'not (list '= (%cogen-host-res->scm-val n) 0))))))
    (else (list 'not (list '= (%cogen-host-res->scm-val n) 0)))))

(define (%cogen-host-res->scm-val n)
  (case (car n)
    ((const) (cadr n))
    ((var)   (cadr n))
    ((bool)  (list 'if (%cogen-host-res->scm-cond (cadr n)) 1 0))
    ((not)   (list 'if (%cogen-host-res->scm-cond (cadr n)) 0 1))
    ((and)   (list 'if (%cogen-host-res->scm-cond n) 1 0))
    ((or)    (list 'if (%cogen-host-res->scm-cond n) 1 0))
    ((if)    (list 'if (%cogen-host-res->scm-cond (cadr n))
                       (%cogen-host-res->scm-val (caddr n))
                       (%cogen-host-res->scm-val (cadddr n))))
    ((binop)
     (let ((op (cadr n))
           (l (%cogen-host-res->scm-val (caddr n)))
           (r (%cogen-host-res->scm-val (cadddr n))))
       (case op
         ((+ - *) (list op l r))
         ((/) (list 'quotient l r))
         ((%) (list 'modulo l r))
         ((== != < <= > >=) (list 'if (%cogen-host-res->scm-cond n) 1 0))
         (else 0))))
    (else 0)))

(define (%cogen-emit-specialized-program input-path fields residual-expr)
  (let* ((field-count (length fields))
         (let-bindings
          (let loop ((fs fields) (idx 0) (acc '()))
            (if (null? fs)
                (reverse acc)
                (loop (cdr fs) (+ idx 1)
                      (cons (list (car fs) (list 'vector-ref 'vals idx)) acc)))))
         (usage-fields
          (let loop ((fs fields) (s ""))
            (if (null? fs)
                s
                (loop (cdr fs)
                      (if (= (string-length s) 0)
                          (symbol->string (car fs))
                          (string-append s " " (symbol->string (car fs))))))))
         (body-form
          (if (null? let-bindings)
              (list 'exit residual-expr)
              (list 'let let-bindings (list 'exit residual-expr)))))
    (%cogen-lines
     (list
      (string-append ";;; Tower-Collapsed Residual Rule Program (1st Futamura Projection)")
      (string-append ";;; Source rule: " input-path)
      (string-append ";;; Positional integer args: " (if (= (string-length usage-fields) 0) "(none)" usage-fields))
      ";;; Exit code: 0=ALLOW, 1=DROP, 2=ALERT (64 on invalid/missing arguments)"
      ""
      "(define (parse-exact-int s)"
      "  (let ((n (string->number s)))"
      "    (if (and n (integer? n) (exact? n)) n #f)))"
      ""
      "(define (parse-rule-args raw-args expected-count)"
      "  (let ((vals (make-vector (if (> expected-count 0) expected-count 1) 0)))"
      "    (let loop ((xs raw-args) (i 0))"
      "      (cond"
      "        ((= i expected-count)"
      "         (if (null? xs)"
      "             vals"
      "             (begin"
      "               (display \"error: too many arguments\\n\" (current-error-port))"
      "               (exit 64))))"
      "        ((null? xs)"
      "         (display \"error: missing required integer argument(s)\\n\" (current-error-port))"
      "         (exit 64))"
      "        (else"
      "         (let ((n (parse-exact-int (car xs))))"
      "           (if (not n)"
      "               (begin"
      "                 (display \"error: expected exact integer argument, got: \" (current-error-port))"
      "                 (display (car xs) (current-error-port))"
      "                 (newline (current-error-port))"
      "                 (exit 64))"
      "               (begin"
      "                 (vector-set! vals i n)"
      "                 (loop (cdr xs) (+ i 1))))))))))"
      ""
      (object->string
       (list 'let (list (list 'vals (list 'parse-rule-args '(cdr (command-line)) field-count)))
             body-form))))))

(define (%cogen-find-interp-entry-line interp-path)
  (if (not (and (string? interp-path) (file-exists? interp-path)))
      1
      (let ((txt (cogen-read-file-as-string interp-path)))
        (let ((len (string-length txt)))
          (let loop ((i 0) (line 1))
            (cond
              ((>= i len) 1)
              ((char=? (string-ref txt i) #\newline) (loop (+ i 1) (+ line 1)))
              ((and (<= (+ i 14) len)
                    (string=? (substring txt i (+ i 14)) "(define (eval-"))
               line)
              (else (loop (+ i 1) line))))))))

(define (%cogen-dbg-emit-helper! defs-box counter-box guest-file interp-file interp-line fields g-line g-col body-scm)
  (let* ((id (+ (car counter-box) 1))
         (_set (set-car! counter-box id))
         (fn-name (string->symbol
                   (string-append "eval_rule_l" (number->string g-line)
                                  "_c" (number->string g-col)
                                  "_" (number->string id))))
         (def-form (list '%dual-source-span
                         guest-file g-line g-col
                         interp-file interp-line 1
                         (list 'define (cons fn-name fields) body-scm))))
    (set-car! defs-box (cons def-form (car defs-box)))
    (cons fn-name fields)))

(define (%cogen-host-res->scm-cond-dbg n guest-file interp-file interp-line fields defs-box counter-box cur-line)
  (let ((ln (if (%cogen-gspan? n) (%cogen-gspan-line n) cur-line))
        (u (%cogen-spec-strip n)))
    (case (car u)
      ((const) (not (= (cadr u) 0)))
      ((var)   (list 'not (list '= (cadr u) 0)))
      ((bool)  (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln))
      ((not)   (list 'not (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln)))
      ((and)   (list 'and (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln)
                          (%cogen-host-res->scm-cond-dbg (caddr u) guest-file interp-file interp-line fields defs-box counter-box ln)))
      ((or)    (list 'or (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln)
                         (%cogen-host-res->scm-cond-dbg (caddr u) guest-file interp-file interp-line fields defs-box counter-box ln)))
      ((binop)
       (let ((op (cadr u))
             (l (%cogen-host-res->scm-val-dbg (caddr u) guest-file interp-file interp-line fields defs-box counter-box ln #f))
             (r (%cogen-host-res->scm-val-dbg (cadddr u) guest-file interp-file interp-line fields defs-box counter-box ln #f)))
         (case op
           ((==) (list '= l r))
           ((!=) (list 'not (list '= l r)))
           ((< <= > >=) (list op l r))
           (else (list 'not (list '= (%cogen-host-res->scm-val-dbg n guest-file interp-file interp-line fields defs-box counter-box ln #f) 0))))))
      (else (list 'not (list '= (%cogen-host-res->scm-val-dbg n guest-file interp-file interp-line fields defs-box counter-box ln #f) 0))))))

(define (%cogen-host-res->scm-val-dbg n guest-file interp-file interp-line fields defs-box counter-box cur-line wrap-branch?)
  (let* ((has-g? (%cogen-gspan? n))
         (ln (if has-g? (%cogen-gspan-line n) cur-line))
         (cl (if has-g? (%cogen-gspan-col n) 1))
         (u (%cogen-spec-strip n))
         (scm (case (car u)
                ((const) (cadr u))
                ((var)   (cadr u))
                ((bool)  (list 'if (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln) 1 0))
                ((not)   (list 'if (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln) 0 1))
                ((and)   (list 'if (%cogen-host-res->scm-cond-dbg u guest-file interp-file interp-line fields defs-box counter-box ln) 1 0))
                ((or)    (list 'if (%cogen-host-res->scm-cond-dbg u guest-file interp-file interp-line fields defs-box counter-box ln) 1 0))
                ((if)    (list 'if (%cogen-host-res->scm-cond-dbg (cadr u) guest-file interp-file interp-line fields defs-box counter-box ln)
                                   (%cogen-host-res->scm-val-dbg (caddr u) guest-file interp-file interp-line fields defs-box counter-box ln #t)
                                   (%cogen-host-res->scm-val-dbg (cadddr u) guest-file interp-file interp-line fields defs-box counter-box ln #t)))
                ((binop)
                 (let ((op (cadr u))
                       (l (%cogen-host-res->scm-val-dbg (caddr u) guest-file interp-file interp-line fields defs-box counter-box ln #f))
                       (r (%cogen-host-res->scm-val-dbg (cadddr u) guest-file interp-file interp-line fields defs-box counter-box ln #f)))
                   (case op
                     ((+ - *) (list op l r))
                     ((/) (list 'quotient l r))
                     ((%) (list 'modulo l r))
                     ((== != < <= > >=) (list 'if (%cogen-host-res->scm-cond-dbg u guest-file interp-file interp-line fields defs-box counter-box ln) 1 0))
                     (else 0))))
                (else 0))))
    (if (and (pair? fields)
             (or (and wrap-branch? (not (= ln cur-line)))
                 (and (eq? (car u) 'binop) (memq (cadr u) '(/ %)))))
        (%cogen-dbg-emit-helper! defs-box counter-box guest-file interp-file interp-line fields ln cl scm)
        scm)))

(define (%cogen-emit-specialized-program-debug input-path interp-path fields spec-ast)
  (let* ((clean-guest (sanitize-source-path input-path))
         (clean-interp (sanitize-source-path interp-path))
         (interp-line (%cogen-find-interp-entry-line interp-path))
         (root-line (if (%cogen-gspan? spec-ast) (%cogen-gspan-line spec-ast) 1))
         (root-col (if (%cogen-gspan? spec-ast) (%cogen-gspan-col spec-ast) 1))
         (defs-box (cons '() '()))
         (counter-box (cons 0 '()))
         (field-count (length fields))
         (root-body (%cogen-host-res->scm-val-dbg
                     spec-ast clean-guest clean-interp interp-line fields defs-box counter-box root-line #f))
         (eval-def (list '%dual-source-span
                         clean-guest root-line root-col
                         clean-interp interp-line 1
                         (list 'define (cons 'eval_rule fields) root-body)))
         (helper-defs (reverse (car defs-box)))
         (call-args (let loop ((fs fields) (idx 0) (acc '()))
                      (if (null? fs)
                          (reverse acc)
                          (loop (cdr fs) (+ idx 1)
                                (cons (list 'vector-ref 'vals idx) acc)))))
         (main-form (list '%dual-source-span
                          clean-guest root-line root-col
                          clean-interp interp-line 1
                          (list 'let (list (list 'vals (list 'parse-rule-args '(cdr (command-line)) field-count)))
                                (list 'exit (cons 'eval_rule call-args))))))
    (%cogen-lines
     (append
      (list
       ";;; Tower-Collapsed Residual Rule Program (1st Futamura Projection, -g Dual Source Span)"
       (string-append ";;; Source rule: " clean-guest)
       (string-append ";;; Interpreter: " clean-interp)
       ""
       "(define (parse-exact-int s)"
       "  (let ((n (string->number s)))"
       "    (if (and n (integer? n) (exact? n)) n #f)))"
       ""
       "(define (parse-rule-args raw-args expected-count)"
       "  (let ((vals (make-vector (if (> expected-count 0) expected-count 1) 0)))"
       "    (let loop ((xs raw-args) (i 0))"
       "      (cond"
       "        ((= i expected-count)"
       "         (if (null? xs)"
       "             vals"
       "             (begin"
       "               (display \"error: too many arguments\\n\" (current-error-port))"
       "               (exit 64))))"
       "        ((null? xs)"
       "         (display \"error: missing required integer argument(s)\\n\" (current-error-port))"
       "         (exit 64))"
       "        (else"
       "         (let ((n (parse-exact-int (car xs))))"
       "           (if (not n)"
       "               (begin"
       "                 (display \"error: expected exact integer argument, got: \" (current-error-port))"
       "                 (display (car xs) (current-error-port))"
       "                 (newline (current-error-port))"
       "                 (exit 64))"
       "               (begin"
       "                 (vector-set! vals i n)"
       "                 (loop (cdr xs) (+ i 1))))))))))"
       "")
      (append
       (map object->string helper-defs)
       (list (object->string eval-def)
             (object->string main-form)))))))

(define *cogen-rodata-max-bytes* 1048576)

(define (cogen-build-frozen-rodata-bv payload max-bytes)
  (let ((limit (cond
                 ((not max-bytes) *cogen-rodata-max-bytes*)
                 ((and (integer? max-bytes) (exact? max-bytes) (> max-bytes 0))
                  (if (> max-bytes *cogen-rodata-max-bytes*) *cogen-rodata-max-bytes* max-bytes))
                 (else *cogen-rodata-max-bytes*))))
    (let ((seg (freeze-serialize-to-rodata payload limit)))
      (if (and (pair? seg) (eq? (car seg) 'rodata-segment))
          (freeze-serialized->bytevector seg)
          seg))))

(define (cogen-driver-prepare-with-input! interp-path grammar-path input-path output-path runtime-model entry-rule opt-level emit-scheme-only?)
  (if (not input-path)
      (cogen-driver-prepare! interp-path grammar-path output-path runtime-model entry-rule opt-level emit-scheme-only?)
      (begin
        (if (not (and interp-path grammar-path output-path))
            (error "run-cogen-cli: interpreter, --grammar, --input, and -o/--output are required" 'missing-args))
        (cogen-validate-path interp-path)
        (cogen-validate-path grammar-path)
        (cogen-validate-path input-path)
        (cogen-validate-output-path output-path)
        (if (not (file-exists? interp-path))
            (error "run-cogen-cli: interpreter file not found" interp-path))
        (if (not (file-exists? grammar-path))
            (error "run-cogen-cli: grammar file not found" grammar-path))
        (if (not (file-exists? input-path))
            (error "run-cogen-cli: guest input file not found" input-path))
        (cogen-display-stderr "=== proteus --cogen: First Futamura Projection (Tower Collapse) ===\n")
        (cogen-display-stderr (string-append "  [1/4] Reading guest rule from " input-path "...\n"))
        (let* ((dbg? (debug-symbols-enabled?))
               (stream? (cogen-stream-cps-enabled?))
               (src-text (cogen-read-file-as-string input-path))
               (fields-box (cons '() '()))
               (spec-res (if stream?
                             (%cogen-stream-specialize-guest src-text fields-box dbg?)
                             (let ((parsed (%cogen-host-parse-guest-ex src-text dbg?)))
                               (if (eq? (car parsed) 'err)
                                   parsed
                                   (list 'ok (%cogen-host-specialize (cadr parsed) fields-box 0)))))))
          (if (eq? (car spec-res) 'err)
              (begin
                (cogen-display-stderr
                 (string-append input-path ":" (number->string (cadr spec-res)) ":" (number->string (caddr spec-res))
                                ": error[COGEN-PARSE-ERROR]: " (cadddr spec-res) "\n"))
                (exit 1))
              (let* ((spec-ast (cadr spec-res))
                     (fields (car fields-box))
                     (residual-src (if dbg?
                                       (%cogen-emit-specialized-program-debug input-path interp-path fields spec-ast)
                                       (%cogen-emit-specialized-program input-path fields (%cogen-host-res->scm-val spec-ast)))))
                (cogen-display-stderr (if stream?
                                          "  [2/4] Stream/CPS zero-AST parsed & folded static subexpressions (Now stage)\n"
                                          "  [2/4] Parsed AST & folded static subexpressions (Now stage)\n"))
                (cogen-display-stderr (string-append "  [3/4] Eliminated interpreter dispatch (Tower Collapse, fields="
                                                     (number->string (length fields)) ")\n"))
                (if (or emit-scheme-only? (%cogen-ends-with-scm? output-path))
                    (begin
                      (cogen-display-stderr (string-append "  [4/4] Emitting residual Scheme program to " output-path "...\n"))
                      (cogen-write-string-to-file output-path residual-src)
                      (cogen-display-stderr (string-append "[OK] Residual Scheme program emitted: " output-path "\n"))
                      #f)
                    (begin
                      (let* ((grammar-text (cogen-read-file-as-string grammar-path))
                             (frozen-bv (cogen-build-frozen-rodata-bv
                                         (list (%cogen-extract-peg-rules grammar-text) input-path runtime-model entry-rule)
                                         *cogen-rodata-max-bytes*)))
                        (if (bytevector? frozen-bv)
                            (set-elf-frozen-rodata-payload! frozen-bv)))
                      (cogen-display-stderr (string-append "  [4/4] Compiling standalone ELF64 binary to " output-path "...\n"))
                      residual-src))))))))

;;; -----------------------------------------------------------------------
;;; 6b. Embedded Zero-libc + Native Wasm32 DSL Package Helpers (Issue #1141)
;;; -----------------------------------------------------------------------

(define (%cogen-emit-wasm-export-program input-path fields residual-expr)
  (let* ((typed-params
          (map (lambda (f) (list f 'i64)) fields))
         (export-form
          (list 'define-export
                (cons 'eval-rule typed-params)
                '-> 'i64
                residual-expr)))
    (%cogen-lines
     (list
      ";;; Native Wasm32 C ABI Export Derived by Direct Cogen (Issue #1141)"
      (string-append ";;; Source rule: " input-path)
      (object->string export-form)))))

(define (cogen-format-package-manifest pkg-name input-path fields res-sz elf-sz wasm-sz hdr-sz)
  (%cogen-lines
   (list
    ";;; Proteus Embedded DSL Package Manifest (Issue #1141)"
    (object->string
     (list 'proteus-embedded-package
           (list 'version 1)
           (list 'name pkg-name)
           (list 'source input-path)
           (list 'fields fields)
           (list 'artifacts
                 (list 'residual-scheme (string-append pkg-name "_residual.scm") res-sz)
                 (list 'zero-libc-elf (string-append pkg-name ".elf") elf-sz)
                 (list 'wasm32-module (string-append pkg-name ".wasm") wasm-sz)
                 (list 'c-abi-header (string-append pkg-name ".h") hdr-sz))
           (list 'wasm-runtime
                 (list 'entry-symbol (string-append pkg-name "_eval_rule"))
                 (list 'imports 0)
                 (list 'initial-pages 32)
                 (list 'heap-bytes 262144)))))))

(define (cogen-prepare-embedded-package-data interp-path grammar-path input-path pkg-dir pkg-name)
  (if (not (and interp-path grammar-path input-path pkg-dir))
      (error "cogen: interpreter, --grammar, --input, and --emit-embedded-package are required" 'missing-args))
  (cogen-validate-path interp-path)
  (cogen-validate-path grammar-path)
  (cogen-validate-path input-path)
  (cogen-validate-output-path pkg-dir)
  (if (not (file-exists? interp-path))
      (error "cogen: interpreter file not found" interp-path))
  (if (not (file-exists? grammar-path))
      (error "cogen: grammar file not found" grammar-path))
  (if (not (file-exists? input-path))
      (error "cogen: guest input file not found" input-path))
  (let* ((src-text (cogen-read-file-as-string input-path))
         (spec (wasm-pipeline-specialize-guest-source input-path src-text)))
    (if (eq? (car spec) 'err)
        (begin
          (cogen-display-stderr
           (string-append input-path ":" (number->string (cadr spec)) ":" (number->string (caddr spec))
                          ": error[COGEN-PARSE-ERROR]: " (cadddr spec) "\n"))
          (exit 1))
        (list pkg-name (cadr spec) (caddr spec) (cadddr spec)))))

;;; -----------------------------------------------------------------------
;;; 6c. Automatic Differential Oracle, Grammar Fuzzing & Shrinking
;;;     (--verify-oracle, --oracle-fuzz-grammar, Issue #1137 & #1364)
;;; -----------------------------------------------------------------------

(define *cogen-oracle-max-gen-depth* 8)
(define *cogen-oracle-max-expr-len* 512)
(define *cogen-oracle-max-shrink-steps* 128)
(define *cogen-oracle-default-seed* 20261220)

(define *cogen-peg-fuzzer-hook* (cons #f '()))
(define *cogen-shrinker-hook* (cons #f '()))
(define *cogen-oracle-fault-hook* (cons #f '()))

(define (cogen-register-peg-fuzzer-hook! fn)
  (set-car! *cogen-peg-fuzzer-hook* (if (procedure? fn) fn #f)))

(define (cogen-register-shrinker-hook! fn)
  (set-car! *cogen-shrinker-hook* (if (procedure? fn) fn #f)))

(define (cogen-set-oracle-fault-hook! fn)
  (set-car! *cogen-oracle-fault-hook* (if (procedure? fn) fn #f)))

(define (%cogen-oracle-ascii-digits? s start len)
  (if (>= start len)
      #f
      (let loop ((i start))
        (if (>= i len)
            #t
            (let ((c (char->integer (string-ref s i))))
              (if (and (>= c 48) (<= c 57))
                  (loop (+ i 1))
                  #f))))))

(define (cogen-parse-oracle-seed-str s)
  (if (not (string? s))
      #f
      (let ((len (string-length s)))
        (if (or (= len 0) (> len 20))
            #f
            (let* ((neg? (char=? (string-ref s 0) #\-))
                   (start (if neg? 1 0)))
              (if (or (not (%cogen-oracle-ascii-digits? s start len))
                      (> (- len start) 18))
                  #f
                  (let ((n (string->number s)))
                    (if (and n (integer? n) (exact? n)) n #f))))))))

(define (cogen-parse-oracle-cases-str s)
  (if (not (string? s))
      #f
      (let ((len (string-length s)))
        (if (or (= len 0) (> len 8) (not (%cogen-oracle-ascii-digits? s 0 len)))
            #f
            (let ((n (string->number s)))
              (if (and n (integer? n) (exact? n) (>= n 1) (<= n 1000))
                  n
                  #f))))))

(define (%cogen-oracle-clamp-cases n)
  (cond
    ((not (and n (integer? n))) 100)
    ((< n 1) 1)
    ((> n 1000) 1000)
    (else n)))

(define (%cogen-oracle-norm-seed seed)
  (if (and (integer? seed) (exact? seed) (not (= seed 0)))
      (let ((abs-s (if (< seed 0) (- 0 seed) seed)))
        (modulo abs-s 2147483647))
      *cogen-oracle-default-seed*))

(define (%cogen-host-eval-ast node env depth)
  (if (> depth *cogen-max-recursion-depth*)
      (error "cogen-oracle: recursion depth exceeded (CWE-400)" depth)
      (cond
        ((number? node) node)
        ((symbol? node)
         (let ((hit (assq node env)))
           (if hit (cdr hit) 0)))
        ((pair? node)
         (let ((tag (car node)))
           (cond
             ((eq? tag 'not)
              (if (= (%cogen-host-eval-ast (cadr node) env (+ depth 1)) 0) 1 0))
             ((eq? tag 'and)
              (if (= (%cogen-host-eval-ast (cadr node) env (+ depth 1)) 0)
                  0
                  (if (= (%cogen-host-eval-ast (caddr node) env (+ depth 1)) 0) 0 1)))
             ((eq? tag 'or)
              (if (not (= (%cogen-host-eval-ast (cadr node) env (+ depth 1)) 0))
                  1
                  (if (= (%cogen-host-eval-ast (caddr node) env (+ depth 1)) 0) 0 1)))
             ((eq? tag 'if)
              (if (not (= (%cogen-host-eval-ast (cadr node) env (+ depth 1)) 0))
                  (%cogen-host-eval-ast (caddr node) env (+ depth 1))
                  (%cogen-host-eval-ast (cadddr node) env (+ depth 1))))
             ((memq tag '(+ - * / % == != < <= > >=))
              (let ((l (%cogen-host-eval-ast (cadr node) env (+ depth 1)))
                    (r (%cogen-host-eval-ast (caddr node) env (+ depth 1))))
                (let ((folded (%cogen-host-fold-binop tag l r)))
                  (if folded folded 0))))
             (else 0))))
        (else 0))))

(define (%cogen-host-eval-spec node env depth)
  (if (> depth *cogen-max-recursion-depth*)
      (error "cogen-oracle: spec eval depth exceeded (CWE-400)" depth)
      (case (car node)
        ((const) (cadr node))
        ((var)
         (let ((hit (assq (cadr node) env)))
           (if hit (cdr hit) 0)))
        ((bool)
         (if (= (%cogen-host-eval-spec (cadr node) env (+ depth 1)) 0) 0 1))
        ((not)
         (if (= (%cogen-host-eval-spec (cadr node) env (+ depth 1)) 0) 1 0))
        ((and)
         (if (= (%cogen-host-eval-spec (cadr node) env (+ depth 1)) 0)
             0
             (if (= (%cogen-host-eval-spec (caddr node) env (+ depth 1)) 0) 0 1)))
        ((or)
         (if (not (= (%cogen-host-eval-spec (cadr node) env (+ depth 1)) 0))
             1
             (if (= (%cogen-host-eval-spec (caddr node) env (+ depth 1)) 0) 0 1)))
        ((if)
         (if (not (= (%cogen-host-eval-spec (cadr node) env (+ depth 1)) 0))
             (%cogen-host-eval-spec (caddr node) env (+ depth 1))
             (%cogen-host-eval-spec (cadddr node) env (+ depth 1))))
        ((binop)
         (let ((l (%cogen-host-eval-spec (caddr node) env (+ depth 1)))
               (r (%cogen-host-eval-spec (cadddr node) env (+ depth 1))))
           (let ((folded (%cogen-host-fold-binop (cadr node) l r)))
             (if folded folded 0))))
        (else 0))))

(define *cogen-oracle-boundary-vals*
  (vector 0 1 -1 22 80 200 201 443 500 503))

(define *cogen-oracle-gen-vars*
  (vector "status" "latency" "port" "is_external" "x" "y"))

(define *cogen-oracle-cmp-ops*
  (vector "==" "!=" "<" "<=" ">" ">="))

(define *cogen-oracle-arith-ops*
  (vector "+" "-" "*" "/" "%"))

(define (%cogen-oracle-lcg-next state-box)
  (let* ((s (car state-box))
         (next (modulo (+ (* s 1103515245) 12345) 2147483648)))
    (set-car! state-box next)
    next))

(define (%cogen-oracle-gen-cases-seeded fields n-cases seed)
  (let ((count (%cogen-oracle-clamp-cases n-cases))
        (nfields (length fields))
        (bcount (vector-length *cogen-oracle-boundary-vals*))
        (rng-box (cons (%cogen-oracle-norm-seed seed) '())))
    (let loop ((i 0) (acc '()))
      (if (>= i count)
          (reverse acc)
          (let ((vec (let floop ((j 0) (vals '()))
                       (if (>= j nfields)
                           (reverse vals)
                           (let ((v (if (< i bcount)
                                        (vector-ref *cogen-oracle-boundary-vals*
                                                    (modulo (+ i j) bcount))
                                        (if (= (modulo (%cogen-oracle-lcg-next rng-box) 3) 0)
                                            (vector-ref *cogen-oracle-boundary-vals*
                                                        (modulo (%cogen-oracle-lcg-next rng-box) bcount))
                                            (- (modulo (%cogen-oracle-lcg-next rng-box) 1200) 100)))))
                             (floop (+ j 1) (cons v vals)))))))
            (loop (+ i 1) (cons vec acc)))))))

(define (%cogen-oracle-gen-cases fields n-cases)
  (%cogen-oracle-gen-cases-seeded fields n-cases *cogen-oracle-default-seed*))

(define (%cogen-oracle-make-env fields vals)
  (let loop ((fs fields) (vs vals) (acc '()))
    (if (or (null? fs) (null? vs))
        (reverse acc)
        (loop (cdr fs) (cdr vs) (cons (cons (car fs) (car vs)) acc)))))

(define (%cogen-oracle-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (if (= nl 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nl) hl) #f)
            ((string=? (substring hay i (+ i nl)) needle) #t)
            (else (loop (+ i 1))))))))

(define (%cogen-oracle-gen-primary rng-box)
  (let ((pick (modulo (%cogen-oracle-lcg-next rng-box) 5)))
    (if (< pick 3)
        (vector-ref *cogen-oracle-gen-vars*
                    (modulo (%cogen-oracle-lcg-next rng-box)
                            (vector-length *cogen-oracle-gen-vars*)))
        (number->string
         (vector-ref *cogen-oracle-boundary-vals*
                     (modulo (%cogen-oracle-lcg-next rng-box)
                             (vector-length *cogen-oracle-boundary-vals*)))))))

(define (%cogen-oracle-gen-expr-rec rng-box depth has-arith? has-ternary?)
  (if (<= depth 0)
      (%cogen-oracle-gen-primary rng-box)
      (let* ((d1 (- depth 1))
             (kind (modulo (%cogen-oracle-lcg-next rng-box)
                           (if has-arith? 10 8))))
        (cond
          ((= kind 0) (%cogen-oracle-gen-primary rng-box))
          ((= kind 1)
           (string-append "!" (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)))
          ((= kind 2)
           (string-append "-" (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)))
          ((or (= kind 3) (= kind 4))
           (let ((op (vector-ref *cogen-oracle-cmp-ops*
                                 (modulo (%cogen-oracle-lcg-next rng-box)
                                         (vector-length *cogen-oracle-cmp-ops*))))
                 (l (%cogen-oracle-gen-primary rng-box))
                 (r (%cogen-oracle-gen-primary rng-box)))
             (string-append "(" l " " op " " r ")")))
          ((= kind 5)
           (let ((sep (if (= (modulo (%cogen-oracle-lcg-next rng-box) 5) 0) "\n  && " " && ")))
             (string-append "(" (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)
                            sep (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?) ")")))
          ((= kind 6)
           (let ((sep (if (= (modulo (%cogen-oracle-lcg-next rng-box) 5) 0) "\n  || " " || ")))
             (string-append "(" (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)
                            sep (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?) ")")))
          ((= kind 7)
           (if has-ternary?
               (string-append "(" (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)
                              " ? " (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?)
                              " : " (%cogen-oracle-gen-expr-rec rng-box d1 has-arith? has-ternary?) ")")
               (string-append "(" (%cogen-oracle-gen-primary rng-box) " == "
                              (%cogen-oracle-gen-primary rng-box) ")")))
          (else
           (let ((op (vector-ref *cogen-oracle-arith-ops*
                                 (modulo (%cogen-oracle-lcg-next rng-box)
                                         (vector-length *cogen-oracle-arith-ops*))))
                 (l (%cogen-oracle-gen-primary rng-box))
                 (r (%cogen-oracle-gen-primary rng-box)))
             (if (or (string=? op "/") (string=? op "%"))
                 (string-append "(" l " " op " ((" r " == 0) ? 1 : " r "))")
                 (string-append "(" l " " op " " r ")"))))))))

(define (cogen-oracle-generate-from-grammar grammar-text seed n-cases)
  (let* ((count (%cogen-oracle-clamp-cases n-cases))
         (norm-seed (%cogen-oracle-norm-seed seed))
         (rules (if (string? grammar-text) (%cogen-extract-peg-rules grammar-text) '()))
         (hook (car *cogen-peg-fuzzer-hook*))
         (hook-res (if (procedure? hook)
                       (hook grammar-text norm-seed count
                             *cogen-oracle-max-gen-depth*
                             *cogen-oracle-max-expr-len*)
                       #f))
         (hook-valid (if (list? hook-res)
                         (let hloop ((xs hook-res) (acc '()) (n 0))
                           (cond
                             ((or (null? xs) (>= n count)) (reverse acc))
                             ((and (string? (car xs))
                                   (> (string-length (car xs)) 0)
                                   (<= (string-length (car xs)) *cogen-oracle-max-expr-len*)
                                   (eq? (car (%cogen-host-parse-guest (car xs))) 'ok))
                              (hloop (cdr xs) (cons (car xs) acc) (+ n 1)))
                             (else (hloop (cdr xs) acc n))))
                         '()))
         (have (length hook-valid)))
    (if (>= have count)
        hook-valid
        (let* ((gtext (if (string? grammar-text) grammar-text ""))
               (has-arith? (and (pair? rules)
                                (%cogen-oracle-str-contains? gtext "\"+\"")
                                (%cogen-oracle-str-contains? gtext "\"*\"")))
               (has-ternary? (or (null? rules)
                                 (%cogen-oracle-str-contains? gtext "\"?\"")))
               (rng-box (cons norm-seed '()))
               (need (- count have)))
          (let gloop ((i 0) (tries 0) (acc (reverse hook-valid)))
            (if (or (>= i need) (>= tries (* need 6)))
                (reverse acc)
                (let* ((target-depth (min *cogen-oracle-max-gen-depth*
                                          (+ 1 (modulo (+ i tries) 4))))
                       (cand (%cogen-oracle-gen-expr-rec rng-box target-depth has-arith? has-ternary?)))
                  (if (and (<= (string-length cand) *cogen-oracle-max-expr-len*)
                           (eq? (car (%cogen-host-parse-guest cand)) 'ok))
                      (gloop (+ i 1) (+ tries 1) (cons cand acc))
                      (gloop i (+ tries 1) acc)))))))))

(define (cogen-oracle-ast-size node)
  (cond
    ((pair? node)
     (let ((tag (car node)))
       (cond
         ((eq? tag 'not) (+ 1 (cogen-oracle-ast-size (cadr node))))
         ((eq? tag 'if)
          (+ 1 (+ (cogen-oracle-ast-size (cadr node))
                  (+ (cogen-oracle-ast-size (caddr node))
                     (cogen-oracle-ast-size (cadddr node))))))
         ((memq tag '(and or + - * / % == != < <= > >=))
          (+ 1 (+ (cogen-oracle-ast-size (cadr node))
                  (cogen-oracle-ast-size (caddr node)))))
         (else 1))))
    (else 1)))

(define (cogen-oracle-ast->infix node)
  (cond
    ((integer? node)
     (if (< node 0)
         (string-append "(" (number->string node) ")")
         (number->string node)))
    ((symbol? node) (symbol->string node))
    ((pair? node)
     (let ((tag (car node)))
       (cond
         ((eq? tag 'not)
          (string-append "!(" (cogen-oracle-ast->infix (cadr node)) ")"))
         ((and (eq? tag '-) (equal? (cadr node) 0))
          (string-append "(-" (cogen-oracle-ast->infix (caddr node)) ")"))
         ((eq? tag 'and)
          (string-append "(" (cogen-oracle-ast->infix (cadr node)) " && "
                         (cogen-oracle-ast->infix (caddr node)) ")"))
         ((eq? tag 'or)
          (string-append "(" (cogen-oracle-ast->infix (cadr node)) " || "
                         (cogen-oracle-ast->infix (caddr node)) ")"))
         ((eq? tag 'if)
          (string-append "(" (cogen-oracle-ast->infix (cadr node)) " ? "
                         (cogen-oracle-ast->infix (caddr node)) " : "
                         (cogen-oracle-ast->infix (cadddr node)) ")"))
         ((memq tag '(+ - * / % == != < <= > >=))
          (string-append "(" (cogen-oracle-ast->infix (cadr node)) " "
                         (symbol->string tag) " "
                         (cogen-oracle-ast->infix (caddr node)) ")"))
         (else "0"))))
    (else "0")))

(define (cogen-oracle-shrink-int n)
  (if (or (not (integer? n)) (= n 0))
      '()
      (let* ((base (if (< n 0) (list 0 (- 0 n)) (list 0))))
        (let loop ((cur (quotient n 2)) (acc base))
          (if (or (= cur 0) (memv cur acc) (>= (length acc) 10))
              acc
              (loop (quotient cur 2) (append acc (list cur))))))))

(define (%cogen-oracle-env-weight env)
  (let loop ((xs env) (sum 0))
    (if (null? xs)
        sum
        (let ((v (cdar xs)))
          (loop (cdr xs) (+ sum (if (integer? v) (if (< v 0) (- 0 v) v) 0)))))))

(define (%cogen-oracle-replace-binding env key new-val)
  (map (lambda (b)
         (if (eq? (car b) key)
             (cons key new-val)
             b))
       env))

(define (%cogen-oracle-first-n xs n)
  (let loop ((rem xs) (k n) (acc '()))
    (if (or (null? rem) (<= k 0))
        (reverse acc)
        (loop (cdr rem) (- k 1) (cons (car rem) acc)))))

(define (cogen-oracle-shrink-expr-candidates ast)
  (cond
    ((integer? ast)
     (cogen-oracle-shrink-int ast))
    ((symbol? ast)
     '(0 1))
    ((pair? ast)
     (let ((tag (car ast)))
       (cond
         ((eq? tag 'not)
          (let* ((sub (cadr ast))
                 (cands (cons sub (cons 0 (cons 1
                               (map (lambda (s) (list 'not s))
                                    (%cogen-oracle-first-n
                                     (cogen-oracle-shrink-expr-candidates sub) 6)))))))
            cands))
         ((eq? tag 'if)
          (let* ((c (cadr ast))
                 (t (caddr ast))
                 (e (cadddr ast))
                 (direct (list t e c 0 1))
                 (sc (map (lambda (x) (list 'if x t e))
                          (%cogen-oracle-first-n (cogen-oracle-shrink-expr-candidates c) 4)))
                 (st (map (lambda (x) (list 'if c x e))
                          (%cogen-oracle-first-n (cogen-oracle-shrink-expr-candidates t) 4)))
                 (se (map (lambda (x) (list 'if c t x))
                          (%cogen-oracle-first-n (cogen-oracle-shrink-expr-candidates e) 4))))
            (append direct (append sc (append st se)))))
         ((memq tag '(and or + - * / % == != < <= > >=))
          (let* ((l (cadr ast))
                 (r (caddr ast))
                 (direct (list l r 0 1))
                 (sl (map (lambda (x) (list tag x r))
                          (%cogen-oracle-first-n (cogen-oracle-shrink-expr-candidates l) 4)))
                 (sr (map (lambda (x) (list tag l x))
                          (%cogen-oracle-first-n (cogen-oracle-shrink-expr-candidates r) 4))))
            (append direct (append sl sr))))
         (else '()))))
    (else '())))

(define (%cogen-oracle-shrink-env-loop env fail-pred ast steps-box max-steps)
  (let outer ((cur-env env))
    (if (>= (car steps-box) max-steps)
        cur-env
        (let ((cur-w (%cogen-oracle-env-weight cur-env)))
          (let bloop ((bs cur-env))
            (if (or (null? bs) (>= (car steps-box) max-steps))
                cur-env
                (let* ((k (caar bs))
                       (v (cdar bs))
                       (cands (cogen-oracle-shrink-int v)))
                  (let vloop ((cs cands))
                    (cond
                      ((or (null? cs) (>= (car steps-box) max-steps))
                       (bloop (cdr bs)))
                      (else
                       (let ((next-env (%cogen-oracle-replace-binding cur-env k (car cs))))
                         (if (and (< (%cogen-oracle-env-weight next-env) cur-w)
                                  (begin
                                    (set-car! steps-box (+ (car steps-box) 1))
                                    (fail-pred ast next-env)))
                             (outer next-env)
                             (vloop (cdr cs))))))))))))))

(define (cogen-oracle-shrink-counterexample ast env fail-pred max-steps)
  (let* ((cap (cond
                ((not (and (integer? max-steps) (>= max-steps 0))) *cogen-oracle-max-shrink-steps*)
                ((> max-steps *cogen-oracle-max-shrink-steps*) *cogen-oracle-max-shrink-steps*)
                (else max-steps)))
         (hook (car *cogen-shrinker-hook*))
         (hook-res (if (procedure? hook)
                       (hook ast env fail-pred cap)
                       #f)))
    (if (and (list? hook-res)
             (assq 'ast hook-res)
             (assq 'env hook-res)
             (assq 'steps hook-res)
             (fail-pred (cdr (assq 'ast hook-res)) (cdr (assq 'env hook-res))))
        (let* ((h-ast (cdr (assq 'ast hook-res)))
               (h-env (cdr (assq 'env hook-res)))
               (h-steps (min cap (cdr (assq 'steps hook-res))))
               (h-expr (let ((e (assq 'expr hook-res)))
                         (if e (cdr e) (cogen-oracle-ast->infix h-ast)))))
          (list (cons 'expr h-expr)
                (cons 'ast h-ast)
                (cons 'env h-env)
                (cons 'steps h-steps)))
        (let* ((steps-box (cons 0 '()))
               (min-ast (let aloop ((cur ast))
                          (if (>= (car steps-box) cap)
                              cur
                              (let* ((cur-sz (cogen-oracle-ast-size cur))
                                     (cur-len (string-length (cogen-oracle-ast->infix cur)))
                                     (cands (cogen-oracle-shrink-expr-candidates cur)))
                                (let cloop ((cs cands))
                                  (cond
                                    ((or (null? cs) (>= (car steps-box) cap)) cur)
                                    (else
                                     (let* ((ca (car cs))
                                            (ca-sz (cogen-oracle-ast-size ca))
                                            (ca-len (string-length (cogen-oracle-ast->infix ca))))
                                       (if (and (or (< ca-sz cur-sz)
                                                    (and (= ca-sz cur-sz) (< ca-len cur-len)))
                                                (begin
                                                  (set-car! steps-box (+ (car steps-box) 1))
                                                  (fail-pred ca env)))
                                           (aloop ca)
                                           (cloop (cdr cs)))))))))))
               (min-env (%cogen-oracle-shrink-env-loop env fail-pred min-ast steps-box cap)))
          (list (cons 'expr (cogen-oracle-ast->infix min-ast))
                (cons 'ast min-ast)
                (cons 'env min-env)
                (cons 'steps (car steps-box)))))))

(define (%cogen-emit-oracle-mismatch-diag! guest-path interp-path interp-line msg guest-expr env ref-val cand-val seed shrink-steps g-line g-col)
  (let* ((safe-interp (if (and (string? interp-path) (> (string-length interp-path) 0))
                          interp-path
                          "<interpreter>"))
         (safe-i-line (if (and (integer? interp-line) (> interp-line 0)) interp-line 1))
         (dspan (make-dual-source-span guest-path g-line g-col safe-interp safe-i-line 1))
         (diag (make-diagnostic 'error 'AXIOM-ORACLE-MISMATCH dspan msg)))
    (diagnostic-set-dual-span! diag dspan)
    (diagnostic-set-phase! diag 'cogen-oracle)
    (diagnostic-set-counterexample!
     diag
     (list (list 'guest-expr guest-expr)
           (list 'inputs env)
           (list 'reference-result ref-val)
           (list 'candidate-result cand-val)
           (list 'seed seed)
           (list 'shrink-steps shrink-steps)))
    (diagnostic-set-fix-hint! diag '(patch inspect-cogen-specialization))
    (report-diagnostic diag)
    #f))

(define (%cogen-oracle-eval-pair ast env fault-hook)
  (let* ((fields-box (cons '() '()))
         (spec-ast (%cogen-host-specialize ast fields-box 0))
         (ref-val (%cogen-host-eval-ast ast env 0))
         (cand-raw (%cogen-host-eval-spec spec-ast env 0))
         (cand-val (if (procedure? fault-hook)
                       (fault-hook ast spec-ast env ref-val cand-raw)
                       cand-raw)))
    (list ref-val cand-val (car fields-box))))

(define cogen-run-differential-oracle!
  (case-lambda
    ((input-path output-path is-elf? n-cases)
     (cogen-run-differential-oracle! input-path output-path is-elf? n-cases "<interpreter>"))
    ((input-path output-path is-elf? n-cases interp-path)
     (let* ((count (%cogen-oracle-clamp-cases n-cases))
            (src-text (cogen-read-file-as-string input-path))
            (parsed (%cogen-host-parse-guest src-text))
            (interp-line (if (and (string? interp-path) (file-exists? interp-path))
                             (%cogen-find-interp-entry-line interp-path)
                             1))
            (fault-hook (car *cogen-oracle-fault-hook*)))
       (if (eq? (car parsed) 'err)
           #f
           (let* ((ast (cadr parsed))
                  (fields-box (cons '() '()))
                  (spec-ast (%cogen-host-specialize ast fields-box 0))
                  (fields (car fields-box))
                  (cases (%cogen-oracle-gen-cases fields count)))
             (let loop ((rem cases) (idx 0))
               (if (null? rem)
                   (begin
                     (cogen-display-stderr
                      (string-append "[OK] Differential oracle verified "
                                     (number->string count) "/" (number->string count)
                                     " cases (0 mismatches)\n"))
                     #t)
                   (let* ((vals (car rem))
                          (env (%cogen-oracle-make-env fields vals))
                          (ref-raw (%cogen-host-eval-ast ast env 0))
                          (ref-val (if is-elf? (modulo ref-raw 256) ref-raw))
                          (cand-raw (if is-elf?
                                        (process-exec (cons output-path (map number->string vals)))
                                        (%cogen-host-eval-spec spec-ast env 0)))
                          (cand-val (if (and (not is-elf?) (procedure? fault-hook))
                                        (fault-hook ast spec-ast env ref-val cand-raw)
                                        cand-raw)))
                     (if (= ref-val cand-val)
                         (loop (cdr rem) (+ idx 1))
                         (let* ((shrunk (if is-elf?
                                            (list (cons 'expr (cogen-oracle-ast->infix ast))
                                                  (cons 'ast ast)
                                                  (cons 'env env)
                                                  (cons 'steps 0))
                                            (cogen-oracle-shrink-counterexample
                                             ast env
                                             (lambda (a e)
                                               (let ((p (%cogen-oracle-eval-pair a e fault-hook)))
                                                 (not (= (car p) (cadr p)))))
                                             *cogen-oracle-max-shrink-steps*)))
                                (min-ast (cdr (assq 'ast shrunk)))
                                (min-env (cdr (assq 'env shrunk)))
                                (min-expr (cdr (assq 'expr shrunk)))
                                (steps (cdr (assq 'steps shrunk)))
                                (mp (if is-elf?
                                        (list ref-val cand-val)
                                        (%cogen-oracle-eval-pair min-ast min-env fault-hook))))
                           (%cogen-emit-oracle-mismatch-diag!
                            input-path interp-path interp-line
                            (string-append "Differential oracle mismatch on case #"
                                           (number->string idx))
                            min-expr min-env (car mp) (cadr mp)
                            *cogen-oracle-default-seed* steps 1 1))))))))))))

(define (cogen-run-grammar-oracle! interp-path grammar-path seed n-cases)
  (let* ((v-interp (cogen-validate-path interp-path))
         (v-grammar (cogen-validate-path grammar-path)))
    (cond
      ((or (not (string? v-interp)) (not (file-exists? v-interp)))
       (let* ((sp (make-source-span (if (string? interp-path) interp-path "<interpreter>") 1 1 1 1 #f 0))
              (d (make-diagnostic 'error 'COGEN-ORACLE-ARG sp
                                  "Grammar oracle requires an existing --interpreter file")))
         (diagnostic-set-phase! d 'cogen-oracle)
         (report-diagnostic d)
         #f))
      ((or (not (string? v-grammar)) (not (file-exists? v-grammar)))
       (let* ((sp (make-source-span (if (string? grammar-path) grammar-path "<grammar>") 1 1 1 1 #f 0))
              (d (make-diagnostic 'error 'COGEN-ORACLE-ARG sp
                                  "Grammar oracle requires an existing --grammar file")))
         (diagnostic-set-phase! d 'cogen-oracle)
         (report-diagnostic d)
         #f))
      (else
       (let* ((norm-seed (%cogen-oracle-norm-seed seed))
              (count (%cogen-oracle-clamp-cases n-cases))
              (grammar-text (cogen-read-file-as-string v-grammar))
              (interp-line (%cogen-find-interp-entry-line v-interp))
              (fault-hook (car *cogen-oracle-fault-hook*))
              (exprs (cogen-oracle-generate-from-grammar grammar-text norm-seed count))
              (rng-box (cons norm-seed '())))
         (let eloop ((rem exprs) (idx 0))
           (if (null? rem)
               (begin
                 (cogen-display-stderr
                  (string-append "[OK] Grammar differential oracle verified "
                                 (number->string idx) "/" (number->string idx)
                                 " cases (seed=" (number->string norm-seed)
                                 ", 0 mismatches)\n"))
                 #t)
               (let* ((expr-str (car rem))
                      (parsed (%cogen-host-parse-guest expr-str)))
                 (if (eq? (car parsed) 'err)
                     (eloop (cdr rem) (+ idx 1))
                     (let* ((ast (cadr parsed))
                            (fields-box (cons '() '()))
                            (spec-ast (%cogen-host-specialize ast fields-box 0))
                            (fields (car fields-box))
                            (env-seed (+ norm-seed (* (+ idx 1) 7919)))
                            (vals (car (%cogen-oracle-gen-cases-seeded fields 1 env-seed)))
                            (env (%cogen-oracle-make-env fields vals))
                            (ref-val (%cogen-host-eval-ast ast env 0))
                            (cand-raw (%cogen-host-eval-spec spec-ast env 0))
                            (cand-val (if (procedure? fault-hook)
                                          (fault-hook ast spec-ast env ref-val cand-raw)
                                          cand-raw)))
                       (if (= ref-val cand-val)
                           (eloop (cdr rem) (+ idx 1))
                           (let* ((shrunk (cogen-oracle-shrink-counterexample
                                           ast env
                                           (lambda (a e)
                                             (let ((p (%cogen-oracle-eval-pair a e fault-hook)))
                                               (not (= (car p) (cadr p)))))
                                           *cogen-oracle-max-shrink-steps*))
                                  (min-ast (cdr (assq 'ast shrunk)))
                                  (min-env (cdr (assq 'env shrunk)))
                                  (min-expr (cdr (assq 'expr shrunk)))
                                  (steps (cdr (assq 'steps shrunk)))
                                  (mp (%cogen-oracle-eval-pair min-ast min-env fault-hook))
                                  (_rng (set-car! rng-box env-seed)))
                             (%cogen-emit-oracle-mismatch-diag!
                              v-grammar v-interp interp-line
                              (string-append "Grammar differential oracle mismatch on case #"
                                             (number->string idx))
                              min-expr min-env (car mp) (cadr mp)
                              norm-seed steps 1 1)))))))))))))

;;; -----------------------------------------------------------------------
;;; 6. Unified Cogen CLI Execution Engine (Issue #909, #1134)
;;; -----------------------------------------------------------------------

(define (cogen-read-file-as-string path)
  (call-with-input-file path
    (lambda (port)
      (let loop ((acc '()))
        (let ((c (read-char port)))
          (if (eof-object? c)
              (list->string (reverse acc))
              (loop (cons c acc))))))))

(define (cogen-write-string-to-file path content)
  (call-with-output-file path
    (lambda (port)
      (display content port))))

(define (cogen-display-stderr msg)
  (cond
    ((and (procedure? current-error-port) (not (null? (current-error-port))))
     (display msg (current-error-port)))
    ((and (procedure? display-stderr) (not (null? display-stderr)))
     (display-stderr msg))
    (else
     (display msg))))

(define (%cogen-ends-with-scm? path)
  (let ((len (string-length path)))
    (and (>= len 4)
         (string=? (substring path (- len 4) len) ".scm"))))

;;; -----------------------------------------------------------------------
;;; DSL Security Policy Parsing, CT/Fuel Passes & Axiom Parity (#1368)
;;; -----------------------------------------------------------------------

(define *cogen-policy-max-secrets* 64)
(define *cogen-policy-max-fuel* 1000000)
(define *cogen-policy-max-memory* 67108864)
(define *cogen-axiom-ct-hook* (cons #f '()))

(define (cogen-register-axiom-ct-hook! fn)
  (set-car! *cogen-axiom-ct-hook* (if (procedure? fn) fn #f)))

(define (%cogen-policy-key-sym k)
  (let* ((raw (cond
                ((symbol? k) (symbol->string k))
                ((string? k) k)
                (else (let ((s (object->string k)))
                        (if (string? s) s "")))))
         (len (string-length raw))
         (norm (if (and (> len 0) (char=? (string-ref raw 0) #\:))
                   (substring raw 1 len)
                   raw)))
    (if (> (string-length norm) 0) (string->symbol norm) #f)))

(define (%cogen-policy-all-syms? xs)
  (cond
    ((null? xs) #t)
    ((pair? xs) (and (symbol? (car xs)) (%cogen-policy-all-syms? (cdr xs))))
    (else #f)))

(define (cogen-parse-dsl-policy-clauses clauses)
  (if (not (list? clauses))
      (list 'err 'COGEN-INVALID-POLICY "define-dsl-policy clauses must be a list (CWE-20)")
      (let loop ((cs clauses)
                 (secrets '())
                 (req-ct? #f)
                 (max-fuel #f)
                 (mem-b #f)
                 (no-loops? #f)
                 (no-heap? #f))
        (if (null? cs)
            (list 'ok (list (cons 'secret-fields secrets)
                            (cons 'require-const-time req-ct?)
                            (cons 'max-fuel max-fuel)
                            (cons 'memory-budget mem-b)
                            (cons 'forbid-unbounded-loops no-loops?)
                            (cons 'forbid-heap-alloc no-heap?)))
            (let ((cl (car cs)))
              (if (not (and (pair? cl) (list? cl)))
                  (list 'err 'COGEN-INVALID-POLICY "malformed policy clause (CWE-20)")
                  (let ((k (%cogen-policy-key-sym (car cl)))
                        (vals (cdr cl)))
                    (cond
                      ((eq? k 'secret-fields)
                       (if (or (not (%cogen-policy-all-syms? vals))
                               (> (length vals) *cogen-policy-max-secrets*))
                           (list 'err 'COGEN-INVALID-POLICY ":secret-fields must be <= 64 symbols (CWE-20/CWE-400)")
                           (loop (cdr cs) vals req-ct? max-fuel mem-b no-loops? no-heap?)))
                      ((eq? k 'require-const-time)
                       (if (not (and (= (length vals) 1) (boolean? (car vals))))
                           (list 'err 'COGEN-INVALID-POLICY ":require-const-time requires boolean (CWE-20)")
                           (loop (cdr cs) secrets (car vals) max-fuel mem-b no-loops? no-heap?)))
                      ((eq? k 'max-fuel)
                       (if (not (and (= (length vals) 1)
                                     (or (eq? (car vals) #f)
                                         (and (integer? (car vals)) (exact? (car vals))
                                              (>= (car vals) 1) (<= (car vals) *cogen-policy-max-fuel*)))))
                           (list 'err 'COGEN-INVALID-POLICY ":max-fuel must be exact integer 1..1000000 or #f (CWE-20)")
                           (loop (cdr cs) secrets req-ct? (car vals) mem-b no-loops? no-heap?)))
                      ((eq? k 'memory-budget)
                       (if (not (and (= (length vals) 1)
                                     (or (eq? (car vals) #f)
                                         (and (integer? (car vals)) (exact? (car vals))
                                              (>= (car vals) 0) (<= (car vals) *cogen-policy-max-memory*)))))
                           (list 'err 'COGEN-INVALID-POLICY ":memory-budget must be exact integer 0..67108864 or #f (CWE-20)")
                           (loop (cdr cs) secrets req-ct? max-fuel (car vals) no-loops? no-heap?)))
                      ((eq? k 'forbid-unbounded-loops)
                       (if (not (and (= (length vals) 1) (boolean? (car vals))))
                           (list 'err 'COGEN-INVALID-POLICY ":forbid-unbounded-loops requires boolean (CWE-20)")
                           (loop (cdr cs) secrets req-ct? max-fuel mem-b (car vals) no-heap?)))
                      ((eq? k 'forbid-heap-alloc)
                       (if (not (and (= (length vals) 1) (boolean? (car vals))))
                           (list 'err 'COGEN-INVALID-POLICY ":forbid-heap-alloc requires boolean (CWE-20)")
                           (loop (cdr cs) secrets req-ct? max-fuel mem-b no-loops? (car vals))))
                      (else
                       (list 'err 'COGEN-INVALID-POLICY
                             (string-append "unknown policy attribute '" (if k (symbol->string k) "?") "' (CWE-20)")))))))))))

(define (cogen-extract-dsl-policy interp-text)
  (let ((port (open-input-string interp-text))
        (max-forms 1024))
    (let loop ((n 0))
      (if (>= n max-forms)
          #f
          (let ((form (guard (e (else 'cogen-parse-stop))
                        (read port))))
            (cond
              ((or (eof-object? form) (eq? form 'cogen-parse-stop)) #f)
              ((and (pair? form) (eq? (car form) 'define-dsl-policy) (pair? (cdr form)))
               (cogen-parse-dsl-policy-clauses (cddr form)))
              (else (loop (+ n 1)))))))))

(define (%cogen-policy-get policy key default)
  (if (not (list? policy))
      default
      (let ((h (assq key policy)))
        (if h (cdr h) default))))

(define *cogen-axiom-arg-regs* '(%rdi %rsi %rdx %rcx %r8 %r9))

(define (%cogen-slot-reg idx)
  (if (< idx (length *cogen-axiom-arg-regs*))
      (list-ref *cogen-axiom-arg-regs* idx)
      '%r14))

(define (cogen-lir->axiom-core-insts lir slots secret-fields)
  (let* ((insts-box (cons '() '()))
         (lbl-box (cons 0 '()))
        (emit! (lambda (i) (set-car! insts-box (cons i (car insts-box)))))
        (next-lbl (lambda (pfx)
                    (let ((n (car lbl-box)))
                      (set-car! lbl-box (+ n 1))
                      (string->symbol (string-append pfx (number->string n))))))
        (secret-regs (let lp ((ss slots) (i 0) (acc '()))
                       (if (null? ss)
                           (reverse acc)
                           (lp (cdr ss) (+ i 1)
                               (if (memq (car ss) secret-fields)
                                   (cons (%cogen-slot-reg i) acc)
                                   acc))))))
    (let lower ((n lir) (dst '%r10))
      (if (not (pair? n))
          (emit! (list '%mov dst 0))
          (case (car n)
            ((LIR-CONST) (emit! (list '%mov dst (cadr n))))
            ((LIR-SLOT-REF) (emit! (list '%mov dst (%cogen-slot-reg (cadr n)))))
            ((LIR-SLOT-SET!)
             (lower (cadddr n) (%cogen-slot-reg (cadr n)))
             (if (not (eq? dst (%cogen-slot-reg (cadr n))))
                 (emit! (list '%mov dst (%cogen-slot-reg (cadr n))))))
            ((LIR-UNOP) (lower (caddr n) dst))
            ((LIR-BINOP)
             (let ((op (cadr n)))
               (lower (caddr n) dst)
               (lower (cadddr n) '%r11)
               (cond
                 ((eq? op '+) (emit! (list '%add dst '%r11)))
                 ((eq? op '-) (emit! (list '%sub dst '%r11)))
                 ((eq? op '*) (emit! (list '%mul dst '%r11)))
                 ((eq? op 'bxor) (emit! (list '%xor dst '%r11)))
                 ((eq? op 'band) (emit! (list '%and dst '%r11)))
                 ((eq? op 'bor) (emit! (list '%or dst '%r11)))
                 (else (emit! (list '%cmp dst '%r11))))))
            ((LIR-MEM-REF)
             (lower (caddr n) '%r11)
             (emit! (list '%load dst (list '%mem '%r15 '%r11))))
            ((LIR-MEM-SET!)
             (lower (caddr n) '%r11)
             (lower (cadddr n) dst)
             (emit! (list '%store (list '%mem '%r15 '%r11) dst)))
            ((LIR-MEM-ALLOC)
             (for-each (lambda (e) (lower e dst)) (cadddr n)))
            ((LIR-IF)
             (let ((l-else (next-lbl "L_ct_else_"))
                   (l-end (next-lbl "L_ct_end_")))
               (lower (cadr n) '%r10)
               (emit! (list '%cmp '%r10 0))
               (emit! (list '%jump-cond 'je l-else))
               (lower (caddr n) dst)
               (emit! (list '%jump l-end))
               (emit! (list '%label l-else))
               (lower (cadddr n) dst)
               (emit! (list '%label l-end))))
            ((LIR-LOOP)
             (if (pair? (cddr n))
                 (let ((l-top (next-lbl "L_ct_loop_"))
                       (l-end (next-lbl "L_ct_lend_")))
                   (emit! (list '%label l-top))
                   (lower (cadr n) '%r10)
                   (emit! (list '%cmp '%r10 0))
                   (emit! (list '%jump-cond 'je l-end))
                   (lower (caddr n) dst)
                   (emit! (list '%jump l-top))
                   (emit! (list '%label l-end)))
                 (for-each (lambda (e) (lower e dst)) (cadr n))))
            ((LIR-SEQ)
             (for-each (lambda (e) (lower e dst)) (cadr n)))
            ((LIR-FUEL-GUARD) (lower (caddr n) dst))
            (else (emit! (list '%mov dst 0))))))
    (emit! '(%ret))
    (cons (reverse (car insts-box)) secret-regs)))

(define (%cogen-lir-taint-walk lir secrets taint-box)
  (if (not (pair? lir))
      #f
      (case (car lir)
        ((LIR-CONST) #f)
        ((LIR-SLOT-REF)
         (if (or (memq (caddr lir) secrets) (memq (cadr lir) (car taint-box))) #t #f))
        ((LIR-SLOT-SET!)
         (let ((vt (%cogen-lir-taint-walk (cadddr lir) secrets taint-box)))
           (if (list? vt)
               vt
               (begin
                 (if vt (set-car! taint-box (cons (cadr lir) (car taint-box))))
                 vt))))
        ((LIR-UNOP) (%cogen-lir-taint-walk (caddr lir) secrets taint-box))
        ((LIR-BINOP)
         (let ((lt (%cogen-lir-taint-walk (caddr lir) secrets taint-box)))
           (if (list? lt)
               lt
               (let ((rt (%cogen-lir-taint-walk (cadddr lir) secrets taint-box)))
                 (if (list? rt)
                     rt
                     (let ((op (cadr lir)) (any? (or lt rt)))
                       (if (and any? (memq op '(/ % == != < <= > >= and AND or OR)))
                           (list 'err 'AXIOM-SEC-003
                                 (string-append "Secret-dependent operator '" (symbol->string op) "' violates constant-time policy (CWE-208)"))
                           any?)))))))
        ((LIR-IF)
         (let ((ct (%cogen-lir-taint-walk (cadr lir) secrets taint-box)))
           (cond
             ((list? ct) ct)
             (ct (list 'err 'AXIOM-SEC-003 "Secret-dependent branch violates constant-time policy (CWE-208)"))
             (else
              (let ((tt (%cogen-lir-taint-walk (caddr lir) secrets taint-box)))
                (if (list? tt)
                    tt
                    (let ((et (%cogen-lir-taint-walk (cadddr lir) secrets taint-box)))
                      (if (list? et) et (or tt et)))))))))
        ((LIR-MEM-REF)
         (let ((it (%cogen-lir-taint-walk (caddr lir) secrets taint-box)))
           (cond
             ((list? it) it)
             (it (list 'err 'AXIOM-SEC-003 "Secret-indexed memory/table lookup violates constant-time policy (CWE-208)"))
             (else #f))))
        ((LIR-MEM-SET!)
         (let ((it (%cogen-lir-taint-walk (caddr lir) secrets taint-box)))
           (cond
             ((list? it) it)
             (it (list 'err 'AXIOM-SEC-003 "Secret-indexed memory store violates constant-time policy (CWE-208)"))
             (else (%cogen-lir-taint-walk (cadddr lir) secrets taint-box)))))
        ((LIR-MEM-ALLOC)
         (let lp ((xs (cadddr lir)) (any? #f))
           (if (null? xs)
               any?
               (let ((r (%cogen-lir-taint-walk (car xs) secrets taint-box)))
                 (if (list? r) r (lp (cdr xs) (or any? r)))))))
        ((LIR-LOOP)
         (if (pair? (cddr lir))
             (let ((ct (%cogen-lir-taint-walk (cadr lir) secrets taint-box)))
               (cond
                 ((list? ct) ct)
                 (ct (list 'err 'AXIOM-SEC-003 "Secret-dependent loop condition violates constant-time policy (CWE-208)"))
                 (else (%cogen-lir-taint-walk (caddr lir) secrets taint-box))))
             (let lp ((xs (cadr lir)) (any? #f))
               (if (null? xs)
                   any?
                   (let ((r (%cogen-lir-taint-walk (car xs) secrets taint-box)))
                     (if (list? r) r (lp (cdr xs) (or any? r))))))))
        ((LIR-SEQ)
         (let lp ((xs (cadr lir)) (any? #f))
           (if (null? xs)
               any?
               (let ((r (%cogen-lir-taint-walk (car xs) secrets taint-box)))
                 (if (list? r) r (lp (cdr xs) (or any? r)))))))
        ((LIR-ALLOC)
         (let lp ((xs (caddr lir)) (any? #f))
           (if (null? xs)
               any?
               (let ((r (%cogen-lir-taint-walk (car xs) secrets taint-box)))
                 (if (list? r) r (lp (cdr xs) (or any? r)))))))
        ((LIR-FUEL-GUARD) (%cogen-lir-taint-walk (caddr lir) secrets taint-box))
        (else #f))))

(define (cogen-verify-dsl-const-time lir slots policy)
  (let ((req-ct? (%cogen-policy-get policy 'require-const-time #f))
        (secrets (%cogen-policy-get policy 'secret-fields '())))
    (if (or (not req-ct?) (null? secrets))
        (list 'ok lir)
        (let ((tr (%cogen-lir-taint-walk lir secrets (cons '() '()))))
          (if (list? tr)
              tr
              (let ((hook (car *cogen-axiom-ct-hook*)))
                (if (not hook)
                    (list 'ok lir)
                    (let* ((lowered (cogen-lir->axiom-core-insts lir slots secrets))
                           (ax-res (hook (car lowered) (cdr lowered) '() '())))
                      (if (and (pair? ax-res) (car ax-res))
                          (list 'ok lir)
                          (list 'err 'AXIOM-SEC-003
                                "Axiom constant-time check rejected secret-dependent control/memory flow (CWE-208)"))))))))))

(define (%cogen-budget-walk lir stats)
  (if (not (pair? lir))
      #t
      (case (car lir)
        ((LIR-LOOP)
         (vector-set! stats 0 (+ (vector-ref stats 0) 1))
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (if (pair? (cddr lir))
             (begin (%cogen-budget-walk (cadr lir) stats) (%cogen-budget-walk (caddr lir) stats))
             (for-each (lambda (e) (%cogen-budget-walk e stats)) (cadr lir))))
        ((LIR-ALLOC)
         (vector-set! stats 1 (+ (vector-ref stats 1) 1))
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (for-each (lambda (e) (%cogen-budget-walk e stats)) (caddr lir)))
        ((LIR-MEM-ALLOC)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (for-each (lambda (e) (%cogen-budget-walk e stats)) (cadddr lir)))
        ((LIR-MEM-SET!)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (caddr lir) stats)
         (%cogen-budget-walk (cadddr lir) stats))
        ((LIR-SEQ) (for-each (lambda (e) (%cogen-budget-walk e stats)) (cadr lir)))
        ((LIR-IF)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (cadr lir) stats)
         (%cogen-budget-walk (caddr lir) stats)
         (%cogen-budget-walk (cadddr lir) stats))
        ((LIR-BINOP)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (caddr lir) stats)
         (%cogen-budget-walk (cadddr lir) stats))
        ((LIR-UNOP)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (caddr lir) stats))
        ((LIR-SLOT-SET!)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (cadddr lir) stats))
        ((LIR-MEM-REF)
         (vector-set! stats 2 (+ (vector-ref stats 2) 1))
         (%cogen-budget-walk (caddr lir) stats))
        ((LIR-FUEL-GUARD) (%cogen-budget-walk (caddr lir) stats))
        (else (vector-set! stats 2 (+ (vector-ref stats 2) 1))))))

(define (%cogen-wrap-loops-with-fuel lir fuel)
  (if (not (pair? lir))
      lir
      (case (car lir)
        ((LIR-LOOP)
         (if (pair? (cddr lir))
             (list 'LIR-FUEL-GUARD fuel
                   (list 'LIR-LOOP (cadr lir) (%cogen-wrap-loops-with-fuel (caddr lir) fuel) fuel))
             (list 'LIR-FUEL-GUARD fuel
                   (list 'LIR-LOOP (map (lambda (e) (%cogen-wrap-loops-with-fuel e fuel)) (cadr lir))))))
        ((LIR-SEQ)
         (list 'LIR-SEQ (map (lambda (e) (%cogen-wrap-loops-with-fuel e fuel)) (cadr lir))))
        ((LIR-IF)
         (list 'LIR-IF (cadr lir)
               (%cogen-wrap-loops-with-fuel (caddr lir) fuel)
               (%cogen-wrap-loops-with-fuel (cadddr lir) fuel)))
        (else lir))))

(define (cogen-enforce-dsl-fuel-and-budget lir slots policy)
  (let* ((max-fuel (%cogen-policy-get policy 'max-fuel #f))
         (mem-b (%cogen-policy-get policy 'memory-budget #f))
         (no-loop? (%cogen-policy-get policy 'forbid-unbounded-loops #f))
         (no-heap? (%cogen-policy-get policy 'forbid-heap-alloc #f))
         (stats (vector 0 0 0)))
    (%cogen-budget-walk lir stats)
    (cond
      ((and no-loop? (> (vector-ref stats 0) 0))
       (list 'err 'COGEN-FUEL-EXCEEDED "Unbounded loop/recursion forbidden by DSL security policy (CWE-835)"))
      ((and no-heap? (> (vector-ref stats 1) 0))
       (list 'err 'COGEN-HEAP-FORBIDDEN "Heap allocation forbidden by DSL security policy (CWE-400)"))
      ((and max-fuel (> (vector-ref stats 2) max-fuel))
       (list 'err 'COGEN-FUEL-EXCEEDED "Guest program exceeds :max-fuel budget (CWE-835)"))
      ((and mem-b (> (+ (* (length slots) 8) (* (vector-ref stats 1) 24)) mem-b))
       (list 'err 'COGEN-HEAP-FORBIDDEN "Memory budget exceeded (CWE-400)"))
      (else
       (list 'ok (if (and max-fuel (> (vector-ref stats 0) 0))
                     (%cogen-wrap-loops-with-fuel lir max-fuel)
                     lir))))))

;; Shared validation + synthesis step invoked both by driver.scm (in-memory ELF)
;; and run-cogen-cli. If emit-scheme-only? or .scm output, writes .scm directly and returns #f;
;; otherwise returns synthesized Scheme source string for native AOT ELF compilation.
(define (cogen-driver-prepare! interp-path grammar-path output-path runtime-model entry-rule opt-level emit-scheme-only?)
  (if (not (and interp-path grammar-path output-path))
      (error "run-cogen-cli: --interpreter, --grammar, and -o/--output are required for --cogen" 'missing-args))
  (cogen-validate-path interp-path)
  (cogen-validate-path grammar-path)
  (cogen-validate-output-path output-path)
  (if (not (file-exists? interp-path))
      (error "run-cogen-cli: interpreter file not found" interp-path))
  (if (not (file-exists? grammar-path))
      (error "run-cogen-cli: grammar file not found" grammar-path))
  (cogen-display-stderr "=== proteus --cogen: Second Futamura Projection Engine (Zero-Gauche) ===\n")
  (cogen-display-stderr (string-append "  [1/4] Reading & inspecting interpreter rules from " interp-path "...\n"))
  (let* ((interp-text (cogen-read-file-as-string interp-path))
         (interp-rules (%cogen-extract-interp-rules interp-text))
         (pol-res (cogen-extract-dsl-policy interp-text)))
    (if (and (pair? pol-res) (eq? (car pol-res) 'err))
        (error (string-append (symbol->string (cadr pol-res)) ": " (caddr pol-res)) (cadr pol-res)))
    (let ((sec-policy (if (and (pair? pol-res) (eq? (car pol-res) 'ok)) (cadr pol-res) #f)))
      (cogen-display-stderr (string-append "  [2/4] Reading & compiling PEG grammar from " grammar-path "...\n"))
      (let* ((grammar-text (cogen-read-file-as-string grammar-path)))
        (cogen-display-stderr (string-append "  [3/4] Synthesizing standalone AOT compiler (" (symbol->string runtime-model) ")...\n"))
        (let ((cli-source (synthesize-compiler-cli-source-with-policy
                           grammar-text interp-rules runtime-model
                           (list interp-path grammar-path entry-rule sec-policy))))
          (if (or emit-scheme-only? (%cogen-ends-with-scm? output-path))
              (begin
                (cogen-display-stderr (string-append "  [4/4] Emitting synthesized Scheme compiler source to " output-path "...\n"))
                (cogen-write-string-to-file output-path cli-source)
                (cogen-display-stderr (string-append "[OK] Standalone compiler Scheme source emitted: " output-path "\n"))
                #f)
              (begin
                (let ((frozen-bv (cogen-build-frozen-rodata-bv
                                  (list (%cogen-extract-peg-rules grammar-text) interp-rules runtime-model entry-rule)
                                  *cogen-rodata-max-bytes*)))
                  (if (bytevector? frozen-bv)
                      (set-elf-frozen-rodata-payload! frozen-bv)))
                (cogen-display-stderr (string-append "  [4/4] Compiling standalone ELF64 compiler binary to " output-path "...\n"))
                cli-source)))))))

(define (run-cogen-cli interp-path grammar-path output-path runtime-model entry-rule opt-level)
  (let ((cli-source (cogen-driver-prepare! interp-path grammar-path output-path runtime-model entry-rule opt-level #f)))
    (if cli-source
        (let* ((tmp-scm (string-append output-path ".cogen.scm"))
               (env-c (sys-getenv "PROTEUS_COMPILER"))
               (compiler (cond
                           ((and (string? env-c) (file-exists? env-c)) env-c)
                           ((file-exists? "build/proteus-modular") "build/proteus-modular")
                           ((file-exists? "bin/proteus-modular") "bin/proteus-modular")
                           ((file-exists? "bin/proteus-boot") "bin/proteus-boot")
                           (else "proteus-modular"))))
          (cogen-write-string-to-file tmp-scm cli-source)
          (let ((rc (process-exec (list compiler "--target=elf" "-o" output-path tmp-scm))))
            (if (file-exists? tmp-scm)
                (guard (e (else #f)) (delete-file tmp-scm)))
            (if (not (= rc 0))
                (error "run-cogen-cli: failed to compile standalone compiler ELF64" output-path))
            (cogen-display-stderr (string-append "[OK] Standalone AOT ELF64 compiler binary generated: " output-path "\n")))))
    #t))
