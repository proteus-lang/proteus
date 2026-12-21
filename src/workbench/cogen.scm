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
                          (make-lir-call tag compiled-args))))))))
          (else
           (make-lir-const node))))))))

;;; Derives a compiler procedure from a declarative interpreter specification
(define derive-cogen-compiler
  (case-lambda
    ((interp-spec)
     (derive-cogen-compiler interp-spec 'tagging))
    ((interp-spec runtime-model)
     (lambda (ast-or-source gfd)
       (cogen-lower-ast ast-or-source interp-spec gfd runtime-model 0)))))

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

;; Synthesizes complete Zero-Gauche pure Proteus Scheme source code for the standalone compiler CLI
(define synthesize-compiler-cli-source
  (case-lambda
    ((grammar-text interp-rules runtime-model)
     (synthesize-compiler-cli-source grammar-text interp-rules runtime-model "<interpreter>" "<grammar>" 'entry))
    ((grammar-text interp-rules runtime-model interp-path grammar-path entry-rule)
     (let* ((peg-rules (%cogen-extract-peg-rules grammar-text))
            (syntax-style (%cogen-detect-syntax-style peg-rules grammar-text))
            (safe-model (if (symbol? runtime-model) runtime-model 'tagging))
            (safe-entry (if (symbol? entry-rule) entry-rule 'entry))
            (safe-interp (if (string? interp-path) interp-path "<interpreter>"))
            (safe-gram (if (string? grammar-path) grammar-path "<grammar>")))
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
         "(define *cogen-cli-max-depth* 500)"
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
         "(define (%cg-emit-error! diag-fmt guest-file line col code msg interp-line interp-col)"
         "  (if (eq? diag-fmt 'sexpr)"
         "      (begin"
         "        (%cg-stderr"
         "          (%cg-obj->str"
         "            (list 'diagnostic"
         "                  (list 'code code)"
         "                  (list 'cwe \"CWE-20\")"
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
         "            (if (and t (eq? (%cg-tok-kind t) 'op) (memq (%cg-tok-val t) '(+ -)))"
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
         "                           (and (eq? (%cg-tok-kind t) 'ident) (eq? (%cg-tok-val t) 'and))))"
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
         "                           (and (eq? (%cg-tok-kind t) 'ident) (eq? (%cg-tok-val t) 'or))))"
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
         "(define (%cg-parse-guest src)"
         "  (let* ((head (%cg-first-nonws-pos src)) (first-ch (vector-ref head 0)))"
         "    (cond"
         "      ((not first-ch) (list 'err (vector-ref head 1) (vector-ref head 2) \"Empty guest source file\"))"
         "      ((or (char=? first-ch #\\() (char=? first-ch #\\#))"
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
         "             ((memq tag '(+ - * / % == != = < <= > >= and AND or OR))"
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
         "             (else (list 'LIR-CONST 0)))))"
         "        (else (list 'LIR-CONST 0)))))"
         ""
         ";;; --- LIR Reference Evaluator ---"
         "(define (%cg-lir-eval n frame)"
         "  (case (car n)"
         "    ((LIR-CONST) (cadr n))"
         "    ((LIR-SLOT-REF) (vector-ref frame (cadr n)))"
         "    ((LIR-SLOT-SET!) (let ((v (%cg-lir-eval (cadddr n) frame))) (vector-set! frame (cadr n) v) v))"
         "    ((LIR-UNOP) (let ((v (%cg-lir-eval (caddr n) frame))) (if (= v 0) 1 0)))"
         "    ((LIR-BINOP)"
         "     (let ((l (%cg-lir-eval (caddr n) frame)) (r (%cg-lir-eval (cadddr n) frame)))"
         "       (%cg-fold-binop (cadr n) l r)))"
         "    ((LIR-IF)"
         "     (if (not (= (%cg-lir-eval (cadr n) frame) 0))"
         "         (%cg-lir-eval (caddr n) frame)"
         "         (%cg-lir-eval (cadddr n) frame)))"
         "    ((LIR-SEQ)"
         "     (let loop ((xs (cadr n)) (last 0))"
         "       (if (null? xs) last (loop (cdr xs) (%cg-lir-eval (car xs) frame)))))"
         "    (else 0)))"
         ""
         ";;; --- Tower-Collapsed Code Emitters (Scheme / C99) ---"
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
         "         (else 0))))"
         "    ((LIR-IF) (list 'if (list 'not (list '= (%cg-lir->scheme (cadr n)) 0)) (%cg-lir->scheme (caddr n)) (%cg-lir->scheme (cadddr n))))"
         "    ((LIR-SEQ) (cons 'begin (map %cg-lir->scheme (cadr n))))"
         "    (else 0)))"
         ""
         "(define (%cg-emit-scheme-program lir slot-count)"
         "  (let ((body (%cg-lir->scheme lir)))"
         "    (string-append"
         "      \";;; Tower-Collapsed Guest Program (Pure Residual Scheme)\\n\""
         "      (if (> slot-count 0)"
         "          (%cg-obj->str (list 'let (list (list '__slots (list 'make-vector slot-count 0))) (list 'begin (list 'display body) (list 'newline))))"
         "          (%cg-obj->str (list 'begin (list 'display body) (list 'newline))))"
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
         "         (else \"0\"))))"
         "    ((LIR-IF) (string-append \"((\" (%cg-lir->c-expr (cadr n)) \" != 0) ? \" (%cg-lir->c-expr (caddr n)) \" : \" (%cg-lir->c-expr (cadddr n)) \")\"))"
         "    ((LIR-SEQ)"
         "     (let loop ((xs (cadr n)) (acc '()))"
         "       (if (null? xs)"
         "           \"0\""
         "           (if (null? (cdr xs))"
         "               (let ((parts (reverse (cons (%cg-lir->c-expr (car xs)) acc))))"
         "                 (let join ((ps parts) (s \"(\"))"
         "                   (if (null? (cdr ps)) (string-append s (car ps) \")\") (join (cdr ps) (string-append s (car ps) \", \")))))"
         "               (loop (cdr xs) (cons (%cg-lir->c-expr (car xs)) acc))))))"
         "    (else \"0\")))"
         ""
         "(define (%cg-emit-c-program lir slot-count)"
         "  (let ((nslots (if (> slot-count 0) slot-count 1)))"
         "    (string-append"
         "      \"/* Tower-Collapsed Guest Program emitted by proteus-cogen */\\n\""
         "      \"#include <stdio.h>\\n#include <stdint.h>\\n\\n\""
         "      \"int main(void) {\\n\""
         "      \"  int64_t slots[\" (number->string nslots) \"] = {0};\\n\""
         "      \"  int64_t res = \" (%cg-lir->c-expr lir) \";\\n\""
         "      \"  printf(\\\"%lld\\\\n\\\", (long long)res);\\n\""
         "      \"  return 0;\\n}\\n\")))"
         ""
         "(define (%cg-find-proteus-compiler)"
         "  (let ((env-c (get-environment-variable \"PROTEUS_COMPILER\")))"
         "    (cond"
         "      ((and (string? env-c) (file-exists? env-c)) env-c)"
         "      ((file-exists? \"./build/proteus-modular\") \"./build/proteus-modular\")"
         "      ((file-exists? \"build/proteus-modular\") \"build/proteus-modular\")"
         "      ((file-exists? \"./bin/proteus-modular\") \"./bin/proteus-modular\")"
         "      ((file-exists? \"bin/proteus-modular\") \"bin/proteus-modular\")"
         "      ((file-exists? \"./bin/proteus-boot\") \"./bin/proteus-boot\")"
         "      ((file-exists? \"bin/proteus-boot\") \"bin/proteus-boot\")"
         "      (else \"proteus-modular\"))))"
         ""
         ";;; --- CLI Main Entry Point & AOT Pipeline ---"
         "(define (cogen-cli-print-usage prog)"
         "  (display \"Standalone AOT Language Compiler (synthesized by proteus-cogen)\\n\")"
         "  (display (string-append \"Usage: \" prog \" <source-file> [-o <output>] [--target=elf|c|scheme|eval]\\n\"))"
         "  (display \"Options:\\n\")"
         "  (display \"  -o, --output <path>       Output path (default: a.out)\\n\")"
         "  (display \"  --target=<tgt>            Target: elf (default), c, scheme, eval\\n\")"
         "  (display \"  --diag-format=<fmt>       Diagnostics: human (default) or sexpr\\n\")"
         "  (display \"  --dump-lir                Dump Tower-Collapsed LIR to stderr\\n\")"
         "  (display \"  -h, --help                Display this help message\\n\"))"
         ""
         "(define (main args)"
         "  (let parse-loop ((rem (cdr args)) (src #f) (out \"a.out\") (target 'elf) (diag-fmt 'human) (dump-lir? #f))"
         "    (cond"
         "      ((null? rem)"
         "       (if (not src)"
         "           (begin (cogen-cli-print-usage (car args)) (exit 1)))"
         "       (if (or (not (%cg-valid-path? src)) (not (%cg-valid-path? out)))"
         "           (begin (%cg-emit-error! diag-fmt (if src src \"<arg>\") 1 1 'COGEN-UNSAFE-PATH \"Unsafe or invalid file path (CWE-78/CWE-22)\" 1 1) (exit 1)))"
         "       (if (not (file-exists? src))"
         "           (begin (%cg-emit-error! diag-fmt src 1 1 'COGEN-FILE-NOT-FOUND \"Guest source file does not exist\" 1 1) (exit 1)))"
         "       (let* ((src-text (%cg-read-file src))"
         "              (parsed (%cg-parse-guest src-text)))"
         "         (if (eq? (car parsed) 'err)"
         "             (begin"
         "               (%cg-emit-error! diag-fmt src (cadr parsed) (caddr parsed) 'COGEN-PARSE-ERROR (cadddr parsed) 1 1)"
         "               (exit 1))"
         "             (let* ((ast (cadr parsed))"
         "                    (slots-box (cons '() '()))"
         "                    (lir (%cg-specialize ast '() slots-box 0))"
         "                    (n-slots (length (car slots-box))))"
         "               (if dump-lir?"
         "                   (%cg-stderr (string-append (%cg-obj->str lir) \"\\n\")))"
         "               (cond"
         "                 ((eq? target 'eval)"
         "                  (let* ((frame (make-vector (if (> n-slots 0) n-slots 1) 0))"
         "                         (val (%cg-lir-eval lir frame)))"
         "                    (display val) (newline) (exit 0)))"
         "                 ((eq? target 'scheme)"
         "                  (let ((scm (%cg-emit-scheme-program lir n-slots)))"
         "                    (if (string=? out \"a.out\")"
         "                        (display scm)"
         "                        (%cg-write-file out scm))"
         "                    (exit 0)))"
         "                 ((eq? target 'c)"
         "                  (let ((c-src (%cg-emit-c-program lir n-slots)))"
         "                    (%cg-write-file out c-src)"
         "                    (exit 0)))"
         "                 (else"
         "                  (let* ((tmp-scm (string-append out \".residual.scm\"))"
         "                         (scm (%cg-emit-scheme-program lir n-slots))"
         "                         (compiler (%cg-find-proteus-compiler)))"
         "                    (%cg-write-file tmp-scm scm)"
         "                    (let ((rc (process-exec (list compiler \"--target=elf\" \"-o\" out tmp-scm))))"
         "                      (if (file-exists? tmp-scm) (guard (e (else #f)) (delete-file tmp-scm)))"
         "                      (if (= rc 0)"
         "                          (exit 0)"
         "                          (begin"
         "                            (%cg-emit-error! diag-fmt src 1 1 'COGEN-AOT-FAILED \"Native ELF64 compilation of residual code failed\" 1 1)"
         "                            (exit 1)))))))))))"
         "      ((or (string=? (car rem) \"-h\") (string=? (car rem) \"--help\"))"
         "       (cogen-cli-print-usage (car args)) (exit 0))"
         "      ((or (and (string=? (car rem) \"-o\") (pair? (cdr rem)))"
         "           (and (string=? (car rem) \"--output\") (pair? (cdr rem))))"
         "       (parse-loop (cddr rem) src (cadr rem) target diag-fmt dump-lir?))"
         "      ((%cg-str-starts-with? (car rem) \"--output=\")"
         "       (parse-loop (cdr rem) src (substring (car rem) 9 (string-length (car rem))) target diag-fmt dump-lir?))"
         "      ((string=? (car rem) \"--target=elf\")"
         "       (parse-loop (cdr rem) src out 'elf diag-fmt dump-lir?))"
         "      ((string=? (car rem) \"--target=c\")"
         "       (parse-loop (cdr rem) src out 'c diag-fmt dump-lir?))"
         "      ((string=? (car rem) \"--target=scheme\")"
         "       (parse-loop (cdr rem) src out 'scheme diag-fmt dump-lir?))"
         "      ((string=? (car rem) \"--target=eval\")"
         "       (parse-loop (cdr rem) src out 'eval diag-fmt dump-lir?))"
         "      ((string=? (car rem) \"--diag-format=sexpr\")"
         "       (parse-loop (cdr rem) src out target 'sexpr dump-lir?))"
         "      ((string=? (car rem) \"--diag-format=human\")"
         "       (parse-loop (cdr rem) src out target 'human dump-lir?))"
         "      ((string=? (car rem) \"--dump-lir\")"
         "       (parse-loop (cdr rem) src out target diag-fmt #t))"
         "      (else"
         "       (parse-loop (cdr rem) (car rem) out target diag-fmt dump-lir?)))))"
         ""
         "(main (command-line))"))))))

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
               (src-text (cogen-read-file-as-string input-path))
               (parsed (%cogen-host-parse-guest-ex src-text dbg?)))
          (if (eq? (car parsed) 'err)
              (begin
                (cogen-display-stderr
                 (string-append input-path ":" (number->string (cadr parsed)) ":" (number->string (caddr parsed))
                                ": error[COGEN-PARSE-ERROR]: " (cadddr parsed) "\n"))
                (exit 1))
              (let* ((fields-box (cons '() '()))
                     (spec-ast (%cogen-host-specialize (cadr parsed) fields-box 0))
                     (fields (car fields-box))
                     (residual-src (if dbg?
                                       (%cogen-emit-specialized-program-debug input-path interp-path fields spec-ast)
                                       (%cogen-emit-specialized-program input-path fields (%cogen-host-res->scm-val spec-ast)))))
                (cogen-display-stderr (string-append "  [2/4] Parsed AST & folded static subexpressions (Now stage)\n"))
                (cogen-display-stderr (string-append "  [3/4] Eliminated interpreter dispatch (Tower Collapse, fields="
                                                     (number->string (length fields)) ")\n"))
                (if (or emit-scheme-only? (%cogen-ends-with-scm? output-path))
                    (begin
                      (cogen-display-stderr (string-append "  [4/4] Emitting residual Scheme program to " output-path "...\n"))
                      (cogen-write-string-to-file output-path residual-src)
                      (cogen-display-stderr (string-append "[OK] Residual Scheme program emitted: " output-path "\n"))
                      #f)
                    (begin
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
         (parsed (%cogen-host-parse-guest src-text)))
    (if (eq? (car parsed) 'err)
        (begin
          (cogen-display-stderr
           (string-append input-path ":" (number->string (cadr parsed)) ":" (number->string (caddr parsed))
                          ": error[COGEN-PARSE-ERROR]: " (cadddr parsed) "\n"))
          (exit 1))
        (let* ((fields-box (cons '() '()))
               (spec-ast (%cogen-host-specialize (cadr parsed) fields-box 0))
               (residual-expr (%cogen-host-res->scm-val spec-ast))
               (fields (car fields-box))
               (residual-src (%cogen-emit-specialized-program input-path fields residual-expr))
               (wasm-src (%cogen-emit-wasm-export-program input-path fields residual-expr)))
          (list pkg-name fields residual-src wasm-src)))))

;;; -----------------------------------------------------------------------
;;; 6c. Automatic Differential Oracle (--verify-oracle, Issue #1137)
;;; -----------------------------------------------------------------------

(define (%cogen-oracle-clamp-cases n)
  (cond
    ((not (and n (integer? n))) 100)
    ((< n 1) 1)
    ((> n 1000) 1000)
    (else n)))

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

(define (%cogen-oracle-lcg-next state-box)
  (let* ((s (car state-box))
         (next (modulo (+ (* s 1103515245) 12345) 2147483648)))
    (set-car! state-box next)
    next))

(define (%cogen-oracle-gen-cases fields n-cases)
  (let ((count (%cogen-oracle-clamp-cases n-cases))
        (nfields (length fields))
        (bcount (vector-length *cogen-oracle-boundary-vals*))
        (rng-box (cons 20261220 '())))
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

(define (%cogen-oracle-make-env fields vals)
  (let loop ((fs fields) (vs vals) (acc '()))
    (if (or (null? fs) (null? vs))
        (reverse acc)
        (loop (cdr fs) (cdr vs) (cons (cons (car fs) (car vs)) acc)))))

(define (cogen-run-differential-oracle! input-path output-path is-elf? n-cases)
  (let* ((count (%cogen-oracle-clamp-cases n-cases))
         (src-text (cogen-read-file-as-string input-path))
         (parsed (%cogen-host-parse-guest src-text)))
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
                       (cand-val (if is-elf?
                                     (process-exec (cons output-path (map number->string vals)))
                                     (%cogen-host-eval-spec spec-ast env 0))))
                  (if (= ref-val cand-val)
                      (loop (cdr rem) (+ idx 1))
                      (let* ((sp (make-source-span input-path 1 1 1 1 #f 0))
                             (diag (make-diagnostic 'error 'AXIOM-ORACLE-MISMATCH sp
                                                    (string-append "Differential oracle mismatch on case #"
                                                                   (number->string idx)))))
                        (diagnostic-set-phase! diag 'cogen-oracle)
                        (diagnostic-set-counterexample!
                         diag
                         (list (list 'inputs env)
                               (list 'reference-result ref-val)
                               (list 'candidate-result cand-val)))
                        (diagnostic-set-fix-hint! diag '(patch inspect-cogen-specialization))
                        (report-diagnostic diag)
                        #f)))))))))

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
         (interp-rules (%cogen-extract-interp-rules interp-text)))
    (cogen-display-stderr (string-append "  [2/4] Reading & compiling PEG grammar from " grammar-path "...\n"))
    (let* ((grammar-text (cogen-read-file-as-string grammar-path)))
      (cogen-display-stderr (string-append "  [3/4] Synthesizing standalone AOT compiler (" (symbol->string runtime-model) ")...\n"))
      (let ((cli-source (synthesize-compiler-cli-source grammar-text interp-rules runtime-model interp-path grammar-path entry-rule)))
        (if (or emit-scheme-only? (%cogen-ends-with-scm? output-path))
            (begin
              (cogen-display-stderr (string-append "  [4/4] Emitting synthesized Scheme compiler source to " output-path "...\n"))
              (cogen-write-string-to-file output-path cli-source)
              (cogen-display-stderr (string-append "[OK] Standalone compiler Scheme source emitted: " output-path "\n"))
              #f)
            (begin
              (cogen-display-stderr (string-append "  [4/4] Compiling standalone ELF64 compiler binary to " output-path "...\n"))
              cli-source))))))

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
