;;; =======================================================================
;;; Proteus Compiler: Self-SAST Security Audit Gate & Fused Attopass Suites
;;; Conforms to DSN-33-12, DSN-33-13, DSN-33-42 & Issue #993
;;; =======================================================================
;;; Provides single-walk O(N) non-destructive Self-SAST auditing over:
;;;   1. Common IR (L_mir_ssa / L_lir_core): CWE-119, CWE-843, CWE-400
;;;   2. Scheme CST/Source (L_cst / L_src): Self-Hosting Subset + Stage-Poly CSP
;;;   3. Dual machine-readable emission: S-expression & OASIS SARIF 2.1.0
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Rule Catalog Registration & Boxed State
;;; -----------------------------------------------------------------------

(register-sast-rule! 'SAST-CWE-119      "CWE-119" "Static Stack/Heap Bounds or NULL Pointer Audit" "")
(register-sast-rule! 'SAST-CWE-843      "CWE-843" "Register Domain, LIR Opcode Arity & Call ABI Type Audit" "")
(register-sast-rule! 'SAST-CWE-400      "CWE-400" "Excessive Stack Frame or Unsafepointed Loop Audit" "")
(register-sast-rule! 'SAST-SELFHOST-001 "CWE-704" "Dotted Variadic Form Unsupported in Self-Host ABI" "")
(register-sast-rule! 'SAST-SELFHOST-002 "CWE-628" "case-lambda Clause Exceeds 6 Fixed Parameters" "")
(register-sast-rule! 'SAST-SELFHOST-003 "CWE-628" "Builtin Arithmetic/Constructor Arity Incompatible with Self-Host" "")
(register-sast-rule! 'SAST-SELFHOST-004 "CWE-704" "First-Class Primitive Reference Unsupported in Self-Host" "")
(register-sast-rule! 'SAST-SELFHOST-005 "CWE-843" "Mutable Local set! Prohibited in Self-Host Compiler" "")
(register-sast-rule! 'SAST-SELFHOST-006 "CWE-843" "procedure? Checked Before pair?/list? Under Shared Tag 0x1" "")
(register-sast-rule! 'SAST-CSP-001      "CWE-704" "Cross-Stage Lift of Closure/Box/Continuation Across CSP" "")
(register-sast-rule! 'SAST-CWE-134      "CWE-134" "Non-Literal Format String in C99 Call" "")
(register-sast-rule! 'SAST-CWE-190      "CWE-190" "Implicit Narrowing or Unchecked Integer Overflow" "")
(register-sast-rule! 'SAST-CWE-195      "CWE-195" "Signed-to-Unsigned Implicit Conversion" "")
(register-sast-rule! 'SAST-CWE-20       "CWE-20"  "Cross-Language FFI Tainted Sink Without Proof Seal" "")
(register-sast-rule! 'SAST-MACRO-001    "CWE-676" "Dangerous Unsafe C99 Function or Macro Expansion" "")
(register-sast-rule! 'SAST-CWE-787-LOOP-OOB "CWE-125/CWE-787" "Loop Induction Variable Array Index Out of Bounds" "")

(define *self-sast-enabled* (cons #f '()))
(define *sast-violation-count* (cons 0 '()))
(define *sast-forged-seal-count* (cons 0 '()))
(define *sast-current-file* (cons "<unknown>" '()))
(define *sast-current-fn* (cons '%main '()))
(define *sast-current-frame-size* (cons 0 '()))
(define *sast-managed-mode* (cons #t '()))
(define *sast-max-frame-bytes* 1048576)
(define *sast-verified-seal-map* (cons '() '()))
(define *sast-current-tainted-regs* (cons '() '()))
(define *sast-current-secret-regs* (cons '() '()))
(define *sast-current-checked-regs* (cons '() '()))
(define *sast-current-lir-node-facts* (cons '() '()))

(define (enable-self-sast!)
  (set-car! *self-sast-enabled* #t))

(define (disable-self-sast!)
  (set-car! *self-sast-enabled* #f))

(define (self-sast-enabled?)
  (car *self-sast-enabled*))

(define (sast-reset-violations!)
  (set-car! *sast-violation-count* 0)
  (set-car! *sast-forged-seal-count* 0))

(define (sast-violation-count)
  (car *sast-violation-count*))

(define (sast-forged-seal-count)
  (car *sast-forged-seal-count*))

(define (%sast-path-basename p)
  (if (not (string? p))
      "pack"
      (let ((len (string-length p)))
        (let loop ((i (- len 1)))
          (cond
            ((< i 0) p)
            ((or (char=? (string-ref p i) #\/)
                 (char=? (string-ref p i) #\\))
             (substring p (+ i 1) len))
            (else (loop (- i 1))))))))

(define (%sast-insert-sorted-str s xs)
  (cond
    ((null? xs) (list s))
    ((string=? s (car xs)) xs)
    ((string<? s (car xs)) (cons s xs))
    (else (cons (car xs) (%sast-insert-sorted-str s (cdr xs))))))

(define (%sast-active-rule-packs)
  (let ((packs (car *sast-rule-loaded-packs*)))
    (let loop ((xs (if (list? packs) packs '()))
               (acc '("builtin-core")))
      (if (null? xs)
          acc
          (let* ((item (car xs))
                 (raw (cond ((string? item) item)
                            ((and (pair? item) (string? (car item))) (car item))
                            ((symbol? item) (symbol->string item))
                            (else #f))))
            (if raw
                (loop (cdr xs) (%sast-insert-sorted-str (%sast-path-basename raw) acc))
                (loop (cdr xs) acc)))))))

(define (sast-audit-summary)
  (list (cons 'enabled (self-sast-enabled?))
        (cons 'violations (sast-violation-count))
        (cons 'forged-seals (car *sast-forged-seal-count*))
        (cons 'rule-packs (%sast-active-rule-packs))))

(define (%sast-make-span form)
  (let ((sp (ast-source-span form)))
    (cond
      ((source-span? sp) sp)
      ((dual-source-span? sp) (dual-source-span->source-span sp))
      (else
       (make-source-span (car *sast-current-file*) 1 1 1 1 #f 0)))))

(define (sast-report-violation! code level form message help-str)
  (if (or (eq? code 'PROOF-CWE-807) (eq? code 'AXIOM-MEETS-003))
      (set-car! *sast-forged-seal-count* (+ (car *sast-forged-seal-count*) 1)))
  (if (or (eq? level 'error) (eq? level 'warning))
      (set-car! *sast-violation-count* (+ (car *sast-violation-count*) 1)))
  (let* ((sp (%sast-make-span form))
         (diag (make-diagnostic level code sp message)))
    (if (not (eq? (car *sast-current-fn*) '%main))
        (diagnostic-add-note! diag
                              (string-append "function: "
                                             (if (symbol? (car *sast-current-fn*))
                                                 (symbol->string (car *sast-current-fn*))
                                                 "?"))))
    (if (and (string? help-str) (> (string-length help-str) 0))
        (diagnostic-add-help! diag help-str))
    (report-diagnostic diag)
    #f))

(define (sast-report-violation-with-patch! code level form message help-str ast-path patch-sexpr)
  (if (or (eq? code 'PROOF-CWE-807) (eq? code 'AXIOM-MEETS-003))
      (set-car! *sast-forged-seal-count* (+ (car *sast-forged-seal-count*) 1)))
  (if (or (eq? level 'error) (eq? level 'warning))
      (set-car! *sast-violation-count* (+ (car *sast-violation-count*) 1)))
  (let* ((sp (%sast-make-span form))
         (diag (make-diagnostic level code sp message)))
    (if (not (eq? (car *sast-current-fn*) '%main))
        (diagnostic-add-note! diag
                              (string-append "function: "
                                             (if (symbol? (car *sast-current-fn*))
                                                 (symbol->string (car *sast-current-fn*))
                                                 "?"))))
    (if (and (string? help-str) (> (string-length help-str) 0))
        (diagnostic-add-help! diag help-str))
    (if ast-path
        (diagnostic-set-ast-path! diag ast-path))
    (if patch-sexpr
        (diagnostic-set-fix-hint! diag patch-sexpr))
    (report-diagnostic diag)
    #f))

;;; -----------------------------------------------------------------------
;;; 2. Common IR (L_mir_ssa / L_lir_core) Helper Predicates
;;; -----------------------------------------------------------------------

(define *sast-gpr-syms*
  '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
    %tmp0 %tmp1 %tmp2 %tmp3 %hp %hlim %env %fp %sp %ret8
    %rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
    %r8 %r9 %r10 %r11 %r12 %r13 %r14 %r15 %al))

(define *sast-xmm-syms*
  '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
    %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
    %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
    %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15))

(define (%sast-gpr-operand? x)
  (or (memq x *sast-gpr-syms*)
      (and (pair? x) (eq? (car x) '%reg) (pair? (cdr x))
           (not (memq (cadr x) '(f32 f64)))
           (not (memq (cadr x) *sast-xmm-syms*)))))

(define (%sast-xmm-operand? x)
  (or (memq x *sast-xmm-syms*)
      (and (pair? x) (eq? (car x) '%freg))
      (and (pair? x) (eq? (car x) '%reg) (pair? (cdr x))
           (memq (cadr x) '(f32 f64)))))

(define (%sast-check-stack-offset-oob off fsize form)
  (if (and (> fsize 0)
           (integer? off)
           (or (< off (- 0 fsize))
               (and (> off 0)
                    (not (and (= (modulo off 8) 0) (<= off 4096))))))
      (sast-report-violation!
       'SAST-CWE-119 'error form
       (string-append "Static stack offset " (number->string off)
                      " falls outside function frame-size " (number->string fsize))
       "Keep static %rsp/%stack offsets within [-frame-size, 0].")
      #t))

;;; -----------------------------------------------------------------------
;;; 3. Common IR Fused Attopass Rules (CWE-119, CWE-843, CWE-400)
;;; -----------------------------------------------------------------------

(define-attopass atto-sast-cwe119-bounds
  :head-tags (%alloc %alloc-stack %managed-alloc %load %store %load-byte-zx %store-byte %load-typed %store-typed %stack)
  (Expr
    ((%stack ,off)
     (%sast-check-stack-offset-oob off (car *sast-current-frame-size*) ir))
    ((%alloc ,dst ,bytes . ,rest)
     (if (and (integer? bytes) (< bytes 0))
         (sast-report-violation!
          'SAST-CWE-119 'error ir
          "Negative static allocation byte size in %alloc"
          "Pass a non-negative integer allocation size.")
         #t))
    ((%managed-alloc ,dst ,bytes . ,rest)
     (if (and (integer? bytes) (< bytes 0))
         (sast-report-violation!
          'SAST-CWE-119 'error ir
          "Negative static allocation byte size in %managed-alloc"
          "Pass a non-negative integer allocation size.")
         #t))
    ((%alloc-stack ,dst ,off . ,rest)
     (let ((fsize (car *sast-current-frame-size*)))
       (if (and (integer? off) (> fsize 0) (or (> off 0) (< off (- 0 fsize))))
           (sast-report-violation!
            'SAST-CWE-119 'error ir
            "Stack allocation %alloc-stack offset exceeds declared frame-size"
            "Ensure %alloc-stack slot offset lies within [-frame-size, 0].")
           #t)))
    ((%load ,dst ,base ,off)
     (cond
       ((and (integer? base) (= base 0))
        (sast-report-violation!
         'SAST-CWE-119 'error ir
         "Static NULL pointer dereference in %load"
         "Guard pointer before dereferencing address 0."))
       ((or (eq? base '%sp) (eq? base '%rsp))
        (%sast-check-stack-offset-oob off (car *sast-current-frame-size*) ir))
       (else #t)))
    ((%store ,base ,off ,val)
     (cond
       ((and (integer? base) (= base 0))
        (sast-report-violation!
         'SAST-CWE-119 'error ir
         "Static NULL pointer write in %store"
         "Guard pointer before writing to address 0."))
       ((or (eq? base '%sp) (eq? base '%rsp))
        (%sast-check-stack-offset-oob off (car *sast-current-frame-size*) ir))
       (else #t)))
    ((%load-byte-zx ,dst ,base ,off)
     (if (and (integer? base) (= base 0))
         (sast-report-violation!
          'SAST-CWE-119 'error ir
          "Static NULL pointer dereference in %load-byte-zx"
          "Guard pointer before dereferencing address 0.")
         #t))
    ((%store-byte ,base ,off ,val)
     (if (and (integer? base) (= base 0))
         (sast-report-violation!
          'SAST-CWE-119 'error ir
          "Static NULL pointer write in %store-byte"
          "Guard pointer before writing to address 0.")
         #t))
    ((%load-typed ,mty ,dst ,base ,off)
     (cond
       ((and (integer? base) (= base 0))
        (sast-report-violation!
         'SAST-CWE-119 'error ir
         "Static NULL pointer dereference in %load-typed"
         "Guard pointer before dereferencing address 0."))
       ((or (eq? base '%sp) (eq? base '%rsp))
        (%sast-check-stack-offset-oob off (car *sast-current-frame-size*) ir))
       (else #t)))
    ((%store-typed ,mty ,base ,off ,val)
     (cond
       ((and (integer? base) (= base 0))
        (sast-report-violation!
         'SAST-CWE-119 'error ir
         "Static NULL pointer write in %store-typed"
         "Guard pointer before writing to address 0."))
       ((or (eq? base '%sp) (eq? base '%rsp))
        (%sast-check-stack-offset-oob off (car *sast-current-frame-size*) ir))
       (else #t)))))

(define (%sast-check-cwe843-inst ir)
  (let* ((op (car ir))
         (len (length ir)))
    (cond
      ((memq op '(%fadd %fsub %fmul %fdiv %fcmp))
       (let ((o1 (if (>= len 2) (list-ref ir 1) #f))
             (o2 (if (>= len 3) (list-ref ir 2) #f)))
         (if (or (%sast-gpr-operand? o1) (%sast-gpr-operand? o2))
             (sast-report-violation!
              'SAST-CWE-843 'error ir
              (string-append "Floating-point SSE2 instruction " (symbol->string op)
                             " used with GPR integer operand")
              "Use XMM/%freg operands for floating-point instructions.")
             #t)))
      ((memq op '(%box-fixnum %unbox-fixnum %add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor))
       (let ((o1 (if (>= len 2) (list-ref ir 1) #f))
             (o2 (if (>= len 3) (list-ref ir 2) #f)))
         (if (or (%sast-xmm-operand? o1) (%sast-xmm-operand? o2))
             (sast-report-violation!
              'SAST-CWE-843 'error ir
              (string-append "Integer/Tag ALU instruction " (symbol->string op)
                             " used with XMM floating-point operand")
              "Use %fadd/%fsub/%fmul/%fdiv or %bitcast-f64-to-i64 instead.")
             #t)))
      ((memq op '(%c-call %call-foreign %call-indirect %direct-call))
       (let ((al-val (if (>= len 4) (list-ref ir 3) #f))
             (abi-info (if (>= len 5) (list-ref ir 4) #f)))
         (cond
           ((and (integer? al-val) (or (< al-val 0) (> al-val 8)))
            (sast-report-violation!
             'SAST-CWE-843 'error ir
             "Invalid SysV ABI XMM %al argument count (must be 0..8)"
             "Clamp %al vector register count to [0, 8]."))
           ((and (integer? abi-info) (or (< abi-info 0) (> abi-info 511)))
            (sast-report-violation!
             'SAST-CWE-843 'error ir
             "Corrupted 5th-operand abi_info bitmask on LIR call (#988)"
             "Encode abi_info within [0, 511] (bits 0..5 GPR args, 6..8 meta flags)."))
           (else #t))))
      (else
       (if (and (symbol? op)
                (> (string-length (symbol->string op)) 0)
                (char=? (string-ref (symbol->string op) 0) #\%)
                (not (memq op '(%lir-program %lir-functions %lir-function %lir-main)))
                (lir-op-registered? op)
                (not (lir-op-arity-ok? ir)))
           (sast-report-violation!
            'SAST-CWE-843 'error ir
            (string-append "LIR instruction arity violates define-lir-op SSOT for "
                           (symbol->string op))
            "Fix operand count to match define-lir-op specification.")
           #t)))))

(define-attopass atto-sast-cwe843-type-abi
  :head-tags *
  (Expr
    ((,op . ,args)
     (guard (symbol? op))
     (%sast-check-cwe843-inst ir))))

(define (%sast-body-has-tight-unsafepointed-loop? insts)
  (if (not (car *sast-managed-mode*))
      #f
      (let loop ((xs insts) (labels-seen '()) (idx 0) (last-sfp-idx -1))
        (if (null? xs)
            #f
            (let ((inst (car xs)))
              (cond
                ((and (pair? inst) (eq? (car inst) '%label) (pair? (cdr inst)))
                 (loop (cdr xs) (cons (cons (cadr inst) idx) labels-seen) (+ idx 1) last-sfp-idx))
                ((and (pair? inst)
                      (memq (car inst) '(%safepoint-poll %managed-safepoint-poll %c-call %call-closure %direct-call %call-foreign %call %tailcall %call-indirect %syscall %alloc %managed-alloc %jump-if-zero %jump-if-false %jump-if %jump-cond %cjump %br-cond %return %ret)))
                 (loop (cdr xs) labels-seen (+ idx 1) idx))
                ((and (pair? inst)
                      (memq (car inst) '(%jump %direct-jump))
                      (pair? (cdr inst)))
                 (let ((hit (assq (cadr inst) labels-seen)))
                   (if (and hit (> (cdr hit) last-sfp-idx))
                       inst
                       (loop (cdr xs) labels-seen (+ idx 1) last-sfp-idx))))
                (else
                 (loop (cdr xs) labels-seen (+ idx 1) last-sfp-idx))))))))

(define-attopass atto-sast-cwe400-resource
  :head-tags (frame-size body)
  (Expr
    ((frame-size ,sz)
     (if (and (integer? sz) (or (< sz 0) (> sz *sast-max-frame-bytes*)))
         (sast-report-violation!
          'SAST-CWE-400 'error ir
          (string-append "Excessive or negative stack frame-size: " (number->string sz))
          "Keep stack frame-size within [0, 1048576] bytes.")
         #t))
    ((body . ,insts)
     (let ((bad (%sast-body-has-tight-unsafepointed-loop? insts)))
       (if bad
           (sast-report-violation!
            'SAST-CWE-400 'error bad
            "Tight self-loop without safepoint poll or call in managed LIR (CWE-400)"
            "Insert %safepoint-poll or disable managed GC mode via (!gc none).")
           #t)))))

(define (%sast-lir-seals-for node)
  (let ((hit (assq node (car *sast-verified-seal-map*))))
    (if hit (cdr hit) '())))

(define (%sast-lir-node-fact-lookup node)
  (let ((tbl (car *sast-current-lir-node-facts*)))
    (if (null? tbl)
        #f
        (let ((hit (assq node tbl)))
          (if hit (cdr hit) #f)))))

(define (%sast-extract-secret-facts clauses)
  (if (not (list? clauses))
      '()
      (let loop ((cs clauses) (acc '()))
        (if (null? cs)
            (reverse acc)
            (let ((c (car cs)))
              (cond
                ((and (pair? c) (memq (car c) '(:secret secret)))
                 (loop (cdr cs) (cons c acc)))
                ((and (pair? c) (eq? (car c) 'unary-facts) (pair? (cdr c)))
                 (loop (cdr cs) (append (reverse (cdr c)) acc)))
                (else
                 (loop (cdr cs) acc))))))))

(define-attopass atto-sast-declarative-lir
  :head-tags *
  (Expr
    ((,op . ,args)
     (guard (symbol? op))
     (cond
       ((eq? op '%proof-seal)
        (if (proof-valid-seal? ir)
            (let* ((inner (proof-seal-inner ir))
                   (parent-seals (%sast-lir-seals-for ir))
                   (new-seals (cons ir parent-seals)))
              (set-car! *sast-verified-seal-map*
                        (cons (cons inner new-seals) (car *sast-verified-seal-map*)))
              #t)
            (begin
              (sast-report-violation!
               'PROOF-CWE-807 'error ir
               "Untrusted or forged %proof-seal attribute detected in LIR (CWE-807)."
               "Remove manual %proof-seal forms; only genuine *proof-seal-cap* seals are accepted.")
              #f)))
       ((not (sast-has-rules-for-lir-or-mir?)) #t)
       ((and (null? (sast-rules-for-head-tag 'lir op))
             (null? (sast-rules-for-head-tag 'mir op)))
        #t)
       (else
        (let* ((seals (%sast-lir-seals-for ir))
               (nf (%sast-lir-node-fact-lookup ir))
               (t-regs (if nf (list-ref nf 0) (car *sast-current-tainted-regs*)))
               (s-regs (if nf (list-ref nf 1) (car *sast-current-secret-regs*)))
               (c-regs (if nf (list-ref nf 2) (car *sast-current-checked-regs*)))
               (fl-s? (if nf (list-ref nf 3) #f))
               (ctx (list (cons 'seals seals)
                          (cons 'tainted-regs t-regs)
                          (cons 'secret-regs s-regs)
                          (cons 'checked-regs c-regs)
                          (cons 'flags-secret? fl-s?)))
               (lir-ok? (sast-eval-node-rules! 'lir ir (list '%lir-function (car *sast-current-fn*)) ctx))
               (mir-ok? (sast-eval-node-rules! 'mir ir (list '%lir-function (car *sast-current-fn*)) ctx)))
          (and lir-ok? mir-ok?)))))))

(define-attopass-suite sast-lir-suite
  (atto-sast-cwe119-bounds atto-sast-cwe843-type-abi atto-sast-cwe400-resource atto-sast-declarative-lir))

(define (%sast-extract-frame-size clause)
  (let ((fs (and (list? clause) (assq 'frame-size clause))))
    (if (and fs (pair? (cdr fs)) (integer? (cadr fs))) (cadr fs) 0)))

(define (%sast-extract-body clause)
  (and (list? clause) (assq 'body clause)))

(define (sast-audit-lir-program lir)
  (if (not (and (pair? lir) (eq? (car lir) '%lir-program)))
      #t
      (let* ((fns-clause (assq '%lir-functions (cdr lir)))
             (main-clause (assq '%lir-main (cdr lir)))
             (prev-fn (car *sast-current-fn*))
             (prev-fs (car *sast-current-frame-size*))
             (prev-seals (car *sast-verified-seal-map*))
             (prev-taint (car *sast-current-tainted-regs*))
             (prev-secret (car *sast-current-secret-regs*))
             (prev-checked (car *sast-current-checked-regs*))
             (prev-nf (car *sast-current-lir-node-facts*))
             (ok-box (cons #t '())))
        (if (sast-mir-taint-rules-enabled?)
            (sast-ensure-mir-taint-rules!))
        (set-car! *sast-verified-seal-map* '())
        (sast-reset-eval-fuel!)
        (if (and fns-clause (pair? (cdr fns-clause)))
            (for-each
             (lambda (fn)
               (if (and (pair? fn) (eq? (car fn) '%lir-function) (pair? (cdr fn)))
                   (let* ((fn-name (cadr fn))
                          (rest (if (pair? (cdddr fn)) (cdddr fn) (cdr fn)))
                          (body-clause (%sast-extract-body rest))
                          (insts (if (and body-clause (pair? (cdr body-clause)))
                                     (cdr body-clause)
                                     '()))
                          (secret-facts (%sast-extract-secret-facts rest))
                          (taint-res (sast-analyze-mir-taint-full insts secret-facts))
                          (tainted-regs (list-ref taint-res 0))
                          (taint-sinks (list-ref taint-res 1))
                          (secret-regs (list-ref taint-res 2))
                          (checked-regs (list-ref taint-res 3))
                          (node-facts (list-ref taint-res 4)))
                     (set-car! *sast-current-fn* fn-name)
                     (set-car! *sast-current-frame-size* (%sast-extract-frame-size rest))
                     (set-car! *sast-current-tainted-regs* tainted-regs)
                     (set-car! *sast-current-secret-regs* secret-regs)
                     (set-car! *sast-current-checked-regs* checked-regs)
                     (set-car! *sast-current-lir-node-facts* node-facts)
                     (set-car! *sast-verified-seal-map* '())
                     (if (not (run-fused-attopass-suite sast-lir-suite fn))
                         (set-car! ok-box #f))
                     (for-each
                      (lambda (sink)
                        (if (sast-needs-instrumentation? sink fn-name tainted-regs)
                            (begin
                              (set-car! ok-box #f)
                              (sast-report-violation-with-patch!
                               'SAST-CWE-20 'error sink
                               "Tainted value reaches memory or C-call sink without proof seal"
                               "Validate bounds/sanitize FFI input or compile with --emit-hardened-c99."
                               (list '%lir-function fn-name (car sink))
                               (list 'patch 'wrap-bounds-check (car sink))))))
                      taint-sinks))))
             (cdr fns-clause)))
        (if (and main-clause (pair? (cdr main-clause)))
            (let* ((main-rest (cdr main-clause))
                   (main-body (%sast-extract-body main-rest))
                   (main-insts (if (and main-body (pair? (cdr main-body)))
                                   (cdr main-body)
                                   main-rest))
                   (secret-facts (%sast-extract-secret-facts main-rest))
                   (taint-res (sast-analyze-mir-taint-full main-insts secret-facts))
                   (tainted-regs (list-ref taint-res 0))
                   (taint-sinks (list-ref taint-res 1))
                   (secret-regs (list-ref taint-res 2))
                   (checked-regs (list-ref taint-res 3))
                   (node-facts (list-ref taint-res 4)))
              (set-car! *sast-current-fn* '%main)
              (set-car! *sast-current-frame-size* (%sast-extract-frame-size main-rest))
              (set-car! *sast-current-tainted-regs* tainted-regs)
              (set-car! *sast-current-secret-regs* secret-regs)
              (set-car! *sast-current-checked-regs* checked-regs)
              (set-car! *sast-current-lir-node-facts* node-facts)
              (set-car! *sast-verified-seal-map* '())
              (if (not (run-fused-attopass-suite sast-lir-suite main-clause))
                  (set-car! ok-box #f))
              (for-each
               (lambda (sink)
                 (if (sast-needs-instrumentation? sink '%main tainted-regs)
                     (begin
                       (set-car! ok-box #f)
                       (sast-report-violation-with-patch!
                        'SAST-CWE-20 'error sink
                        "Tainted value reaches memory or C-call sink in main without proof seal"
                        "Validate bounds/sanitize FFI input or compile with --emit-hardened-c99."
                        (list '%lir-main (car sink))
                        (list 'patch 'wrap-bounds-check (car sink))))))
               taint-sinks)))
        (set-car! *sast-current-fn* prev-fn)
        (set-car! *sast-current-frame-size* prev-fs)
        (set-car! *sast-verified-seal-map* prev-seals)
        (set-car! *sast-current-tainted-regs* prev-taint)
        (set-car! *sast-current-secret-regs* prev-secret)
        (set-car! *sast-current-checked-regs* prev-checked)
        (set-car! *sast-current-lir-node-facts* prev-nf)
        (car ok-box))))

;;; -----------------------------------------------------------------------
;;; 4. Scheme CST/Source Attopass Rules (Self-Host Subset & Stage-Poly CSP)
;;; -----------------------------------------------------------------------

(define (%sast-dotted-pair? xs)
  (and (pair? xs)
       (let loop ((cur (cdr xs)))
         (cond
           ((null? cur) #f)
           ((pair? cur) (loop (cdr cur)))
           (else #t)))))

(define (%sast-cond-proc-test-var clause)
  (and (pair? clause)
       (pair? (car clause))
       (eq? (caar clause) 'procedure?)
       (pair? (cdar clause))
       (symbol? (cadar clause))
       (null? (cddar clause))
       (cadar clause)))

(define (%sast-clauses-check-pair-for? clauses var)
  (let loop ((cs clauses))
    (if (null? cs)
        #f
        (let ((c (car cs)))
          (if (and (pair? c)
                   (pair? (car c))
                   (memq (caar c) '(pair? list?))
                   (pair? (cdar c))
                   (eq? (cadar c) var))
              #t
              (loop (cdr cs)))))))

(define-attopass atto-selfhost-subset
  :head-tags (define lambda case-lambda + * - make-string set! cond)
  (Expr
    ((define . ,rest)
     (if (and (pair? rest) (%sast-dotted-pair? (car rest)))
         (sast-report-violation!
          'SAST-SELFHOST-001 'error ir
          "Dotted variadic (define (f . args) ...) is unsupported by bin/proteus-boot ABI"
          "Use fixed-arity helpers or case-lambda (<= 6 fixed params).")
         #t))
    ((lambda . ,rest)
     (if (and (pair? rest) (%sast-dotted-pair? (car rest)))
         (sast-report-violation!
          'SAST-SELFHOST-001 'error ir
          "Dotted variadic (lambda (. args) ...) is unsupported by bin/proteus-boot ABI"
          "Use fixed-arity parameters or case-lambda (<= 6 params).")
         #t))
    ((case-lambda . ,clauses)
     (let loop ((cs clauses) (ok? #t))
       (if (null? cs)
           ok?
           (let ((c (car cs)))
             (if (and (pair? c) (list? (car c)) (> (length (car c)) 6))
                 (begin
                   (sast-report-violation!
                    'SAST-SELFHOST-002 'error ir
                    "case-lambda clause exceeds 6 fixed parameters in bin/proteus-boot"
                    "Split helper or pack options in a list.")
                   (loop (cdr cs) #f))
                 (loop (cdr cs) ok?))))))
    ((+ . ,args)
     (if (not (= (length args) 2))
         (sast-report-violation!
          'SAST-SELFHOST-003 'error ir
          "Builtin '+' requires exactly 2 arguments in bin/proteus-boot"
          "Nest binary (+ a (+ b c)) calls.")
         #t))
    ((* . ,args)
     (if (not (= (length args) 2))
         (sast-report-violation!
          'SAST-SELFHOST-003 'error ir
          "Builtin '*' requires exactly 2 arguments in bin/proteus-boot"
          "Nest binary (* a (* b c)) calls.")
         #t))
    ((- . ,args)
     (if (or (= (length args) 0) (>= (length args) 3))
         (sast-report-violation!
          'SAST-SELFHOST-003 'error ir
          "Builtin '-' expects 1 or 2 arguments in bin/proteus-boot"
          "Use (- 0 x) or nested binary (- (- a b) c).")
         #t))
    ((make-string . ,args)
     (if (= (length args) 2)
         (sast-report-violation!
          'SAST-SELFHOST-003 'error ir
          "2-argument (make-string k ch) is unsupported in bin/proteus-boot"
          "Use 1-arg (make-string k) with explicit fill loop.")
         #t))
    ((set! . ,rest)
     (sast-report-violation!
      'SAST-SELFHOST-005 'error ir
      "Mutable local/top-level set! is disallowed in self-hosting compiler subset"
      "Use boxed state (cons init '()) and set-car!.")
     #f)
    ((cond . ,clauses)
     (let loop ((cs clauses) (ok? #t))
       (if (null? cs)
           ok?
           (let ((pvar (%sast-cond-proc-test-var (car cs))))
             (if (and pvar (%sast-clauses-check-pair-for? (cdr cs) pvar))
                 (begin
                   (sast-report-violation!
                    'SAST-SELFHOST-006 'error ir
                    (string-append "procedure? tested before pair?/list? on variable "
                                   (symbol->string pvar)
                                   " (native Proteus closures and pairs share tag 0x1)")
                    "Test pair?/list? before procedure? on polymorphic datums.")
                   (loop (cdr cs) #f))
                 (loop (cdr cs) ok?))))))))

(define-attopass atto-stage-poly-csp
  :head-tags (stage-lift)
  (Expr
    ((stage-lift ,e)
     (if (and (pair? e)
              (or (eq? (car e) 'lambda)
                  (and (eq? (car e) 'cons)
                       (pair? (cdr e))
                       (pair? (cadr e))
                       (eq? (caadr e) 'quote)
                       (memq (cadadr e) '(%box %continuation)))))
         (sast-report-violation!
          'SAST-CSP-001 'error ir
          "Static cross-stage lift of closure, mutable box, or continuation violates CSP boundary"
          "Lift pure values/symbols or define residual lambda expressions cleanly.")
         #t))))

(define-attopass-suite sast-scheme-suite
  (atto-selfhost-subset atto-stage-poly-csp))

;;; -----------------------------------------------------------------------
;;; 5. Scope-Aware Scheme Fused Walker (Matches Compiler Self-Host Semantics)
;;; -----------------------------------------------------------------------

(define *sast-skip-forms*
  '(quote define-syntax syntax-rules define-language define-value-repr
    define-mem-check define-record-type define-attopass-suite define-macro
    define-lir-op define-peg define-c99-grammar
    %declare-extern-identifiers declare import export))

(define (%sast-check-first-class-prims args full-form)
  (let loop ((as args) (ok? #t))
    (if (null? as)
        ok?
        (if (memq (car as) '(car cdr))
            (begin
              (sast-report-violation!
               'SAST-SELFHOST-004 'error full-form
               (string-append "First-class primitive '" (symbol->string (car as))
                              "' cannot be passed as a value in bin/proteus-boot")
               "Wrap with explicit (lambda (x) (car x)) / (lambda (x) (cdr x)).")
              (loop (cdr as) #f))
            (loop (cdr as) ok?)))))

(define (%sast-eval-scheme-decl! e seals bfacts hfacts)
  (if (<= (sast-rule-count-for-ir 'scheme) 0)
      #t
      (let* ((bf (sast-boundary-node-facts-lookup bfacts e))
             (hf (if (null? hfacts) #f (sast-hygiene-node-facts-lookup hfacts e)))
             (nf (cond
                   ((and bf hf) (append bf hf))
                   (bf bf)
                   (hf hf)
                   (else #f)))
             (ctx (if nf
                      (list (cons 'seals seals)
                            (cons 'facts nf))
                      (list (cons 'seals seals)))))
        (sast-eval-node-rules! 'scheme e '() ctx))))

(define (sast-audit-scheme-expr expr)
  (if (sast-boundary-rules-enabled?)
      (sast-ensure-boundary-rules!))
  (if (sast-hygiene-rules-enabled?)
      (sast-ensure-hygiene-rules!))
  (let ((bfacts (if (sast-boundary-rules-enabled?)
                    (sast-analyze-scheme-boundary-facts expr)
                    '()))
        (hfacts (if (sast-hygiene-rules-enabled?)
                    (sast-analyze-scheme-hygiene-facts expr)
                    '())))
    (let walk ((e expr) (qq-depth 0) (seals '()) (ok? #t))
      (cond
        ((not (pair? e)) ok?)
        ((ast-has-span? e)
         (walk (ast-strip-span e) qq-depth seals ok?))
        ((eq? (car e) '%source-loc)
         (if (and (pair? (cdr e)) (pair? (cdddr e)) (pair? (cddddr e)))
             (walk (car (cddddr e)) qq-depth seals ok?)
             ok?))
        ((> qq-depth 0)
         (cond
           ((eq? (car e) 'quasiquote)
            (if (pair? (cdr e)) (walk (cadr e) (+ qq-depth 1) seals ok?) ok?))
           ((memq (car e) '(unquote unquote-splicing))
            (if (pair? (cdr e)) (walk (cadr e) (- qq-depth 1) seals ok?) ok?))
           (else
            (let qloop ((xs e) (acc ok?))
              (if (null? xs)
                  acc
                  (if (pair? xs)
                      (qloop (cdr xs) (walk (car xs) qq-depth seals acc))
                      acc))))))
        (else
         (let ((head (car e))
               (args (cdr e)))
           (cond
             ((memq head *sast-skip-forms*) ok?)
             ((eq? head 'define-library)
              (if (pair? args)
                  (let dlib-loop ((ds (cdr args)) (acc ok?))
                    (if (null? ds)
                        acc
                        (let ((d (car ds)))
                          (cond
                            ((and (pair? d) (eq? (car d) 'begin))
                             (let bl ((bs (cdr d)) (bacc acc))
                               (if (null? bs)
                                   (dlib-loop (cdr ds) bacc)
                                   (bl (cdr bs) (walk (car bs) 0 seals bacc)))))
                            ((and (pair? d) (eq? (car d) 'import-c))
                             (dlib-loop (cdr ds) acc))
                            ((and (pair? d) (eq? (car d) 'cond-expand))
                             (dlib-loop (cdr ds) (walk d 0 seals acc)))
                            (else
                             (dlib-loop (cdr ds) acc))))))
                  ok?))
             ((eq? head '%proof-seal)
              (let ((inner (proof-seal-inner e)))
                (if (proof-valid-seal? e)
                    (if (eq? inner e) ok? (walk inner 0 (cons e seals) ok?))
                    (begin
                      (sast-report-violation!
                       'PROOF-CWE-807 'error e
                       "Untrusted or forged %proof-seal attribute detected by Self-SAST (CWE-807)."
                       "Remove manual %proof-seal forms and use define/total or define-theorem.")
                      (if (eq? inner e) #f (walk inner 0 seals #f))))))
             ((eq? head 'quasiquote)
              (if (pair? args) (walk (car args) (+ qq-depth 1) seals ok?) ok?))
             ((eq? head 'cond-expand)
              (let ((proteus-br (let find-u ((bs args))
                                (cond
                                  ((null? bs) #f)
                                  ((and (pair? (car bs)) (eq? (caar bs) 'proteus)) (cdar bs))
                                  (else (find-u (cdr bs)))))))
                (if proteus-br
                    (let bloop ((fs proteus-br) (acc ok?))
                      (if (null? fs) acc (bloop (cdr fs) (walk (car fs) 0 seals acc))))
                    (let ((else-br (let find-e ((bs args))
                                     (cond
                                       ((null? bs) #f)
                                       ((and (pair? (car bs)) (eq? (caar bs) 'else)) (cdar bs))
                                       (else (find-e (cdr bs)))))))
                      (if else-br
                          (let eloop ((fs else-br) (acc ok?))
                            (if (null? fs) acc (eloop (cdr fs) (walk (car fs) 0 seals acc))))
                          ok?)))))
             ((eq? head 'define)
              (let* ((node-ok? (fused-attopass-suite-check-node sast-scheme-suite e))
                     (decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts))
                     (body-ok? (if (pair? args)
                                   (let dloop ((bs (cdr args)) (acc (and ok? node-ok? decl-ok?)))
                                     (if (null? bs)
                                         acc
                                         (if (and (pair? (car bs)) (eq? (caar bs) 'declare))
                                             (dloop (cdr bs) acc)
                                             (dloop (cdr bs) (walk (car bs) 0 seals acc)))))
                                   (and ok? node-ok? decl-ok?))))
                body-ok?))
             ((eq? head 'lambda)
              (let* ((node-ok? (fused-attopass-suite-check-node sast-scheme-suite e))
                     (decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts)))
                (if (and (pair? args) (pair? (cdr args)))
                    (let lloop ((bs (cdr args)) (acc (and ok? node-ok? decl-ok?)))
                      (if (null? bs) acc (lloop (cdr bs) (walk (car bs) 0 seals acc))))
                    (and ok? node-ok? decl-ok?))))
             ((eq? head 'case-lambda)
              (let* ((node-ok? (fused-attopass-suite-check-node sast-scheme-suite e))
                     (decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts)))
                (let cloop ((cs args) (acc (and ok? node-ok? decl-ok?)))
                  (if (null? cs)
                      acc
                      (if (and (pair? (car cs)) (pair? (cdar cs)))
                          (let bloop ((bs (cdar cs)) (bacc acc))
                            (if (null? bs) (cloop (cdr cs) bacc) (bloop (cdr bs) (walk (car bs) 0 seals bacc))))
                          (cloop (cdr cs) acc))))))
             ((memq head '(let let* letrec letrec*))
              (if (null? args)
                  ok?
                  (let* ((decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts))
                         (b-idx (if (symbol? (car args)) 1 0))
                         (tail (if (= b-idx 1) (cdr args) args)))
                    (if (null? tail)
                        (and ok? decl-ok?)
                        (let* ((bindings (car tail))
                               (body (cdr tail))
                               (b-ok? (if (list? bindings)
                                          (let bloop ((bs bindings) (acc (and ok? decl-ok?)))
                                            (if (null? bs)
                                                acc
                                                (if (pair? (car bs))
                                                    (let iloop ((es (cdar bs)) (iacc acc))
                                                      (if (null? es)
                                                          (bloop (cdr bs) iacc)
                                                          (iloop (cdr es) (walk (car es) 0 seals iacc))))
                                                    (bloop (cdr bs) acc))))
                                          (and ok? decl-ok?))))
                          (let body-loop ((fs body) (acc b-ok?))
                            (if (null? fs) acc (body-loop (cdr fs) (walk (car fs) 0 seals acc)))))))))
             ((eq? head 'do)
              (if (or (null? args) (null? (cdr args)))
                  ok?
                  (let* ((decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts))
                       (inits (car args))
                       (term (cadr args))
                       (cmds (cddr args))
                       (i-ok? (if (list? inits)
                                  (let iloop ((bs inits) (acc (and ok? decl-ok?)))
                                    (if (null? bs)
                                        acc
                                        (if (pair? (car bs))
                                            (let sloop ((es (cdar bs)) (sacc acc))
                                              (if (null? es)
                                                  (iloop (cdr bs) sacc)
                                                  (sloop (cdr es) (walk (car es) 0 seals sacc))))
                                            (iloop (cdr bs) acc))))
                                  (and ok? decl-ok?)))
                       (t-ok? (if (list? term)
                                  (let tloop ((es term) (acc i-ok?))
                                    (if (null? es) acc (tloop (cdr es) (walk (car es) 0 seals acc))))
                                  i-ok?)))
                  (let cloop ((cs cmds) (acc t-ok?))
                    (if (null? cs) acc (cloop (cdr cs) (walk (car cs) 0 seals acc)))))))
           ((eq? head 'define-pass)
            (let ploop ((items args) (acc ok?))
              (if (null? items)
                  acc
                  (let ((it (car items)))
                    (cond
                      ((and (pair? it) (memq (car it) '(fuse-rules begin)))
                       (ploop (cdr items) (walk it 0 seals acc)))
                      ((and (pair? it) (pair? (cdr it)) (eq? (cadr it) ':))
                       (let ((saw-arrow-box (cons #f '())))
                         (let sloop ((subs (cdr it)) (sacc acc))
                           (if (null? subs)
                               (ploop (cdr items) sacc)
                               (let ((sub (car subs)))
                                 (cond
                                   ((eq? sub '->)
                                    (set-car! saw-arrow-box #t)
                                    (sloop (cdr subs) sacc))
                                   ((and (car saw-arrow-box) (pair? sub) (pair? (cdr sub)))
                                    (let aloop ((acts (cdr sub)) (aacc sacc))
                                      (if (null? acts)
                                          (sloop (cdr subs) aacc)
                                          (let ((act (car acts)))
                                            (if (and (pair? act) (eq? (car act) 'guard))
                                                (let gloop ((gs (cdr act)) (gacc aacc))
                                                  (if (null? gs)
                                                      (aloop (cdr acts) gacc)
                                                      (gloop (cdr gs) (walk (car gs) 0 seals gacc))))
                                                (aloop (cdr acts) (walk act 0 seals aacc)))))))
                                   (else
                                    (sloop (cdr subs) sacc))))))))
                      (else
                       (ploop (cdr items) acc)))))))
           ((eq? head 'define-attopass)
            (let ploop ((items (if (pair? args) (cdr args) '())) (acc ok?))
              (if (null? items)
                  acc
                  (let ((it (car items)))
                    (cond
                      ((eq? it ':head-tags)
                       (if (pair? (cdr items))
                           (ploop (cddr items) acc)
                           acc))
                      ((and (pair? it) (pair? (cdr it)))
                       (let rloop ((rs (cdr it)) (racc acc))
                         (if (null? rs)
                             (ploop (cdr items) racc)
                             (let ((r (car rs)))
                               (if (and (pair? r) (pair? (cdr r)))
                                   (let sloop ((subs (cdr r)) (sacc racc))
                                     (if (null? subs)
                                         (rloop (cdr rs) sacc)
                                         (let ((sub (car subs)))
                                           (if (and (pair? sub) (eq? (car sub) 'guard))
                                               (let gloop ((gs (cdr sub)) (gacc sacc))
                                                 (if (null? gs)
                                                     (sloop (cdr subs) gacc)
                                                     (gloop (cdr gs) (walk (car gs) 0 seals gacc))))
                                               (sloop (cdr subs) (walk sub 0 seals sacc))))))
                                   (rloop (cdr rs) racc))))))
                      (else
                       (ploop (cdr items) acc)))))))
           ((eq? head 'define-picopass)
            (let ploop ((nts (if (pair? args) (cdr args) '())) (acc ok?))
              (if (null? nts)
                  acc
                  (let ((nt (car nts)))
                    (if (and (pair? nt) (pair? (cdr nt)))
                        (let rloop ((rs (cdr nt)) (racc acc))
                          (if (null? rs)
                              (ploop (cdr nts) racc)
                              (let ((r (car rs)))
                                (if (and (pair? r) (pair? (cdr r)))
                                    (let sloop ((subs (cdr r)) (sacc racc))
                                      (if (null? subs)
                                          (rloop (cdr rs) sacc)
                                          (let ((sub (car subs)))
                                            (if (and (pair? sub) (eq? (car sub) 'guard))
                                                (let gloop ((gs (cdr sub)) (gacc sacc))
                                                  (if (null? gs)
                                                      (sloop (cdr subs) gacc)
                                                      (gloop (cdr gs) (walk (car gs) 0 seals gacc))))
                                                (sloop (cdr subs) (walk sub 0 seals sacc))))))
                                    (rloop (cdr rs) racc)))))
                        (ploop (cdr nts) acc))))))
           ((eq? head 'case)
            (if (null? args)
                ok?
                (let ((key-ok? (walk (car args) 0 seals ok?)))
                  (let cloop ((cs (cdr args)) (acc key-ok?))
                    (if (null? cs)
                        acc
                        (let ((c (car cs)))
                          (if (and (pair? c) (pair? (cdr c)))
                              (let* ((raw-body (cdr c))
                                     (body (if (and (eq? (car raw-body) '=>) (pair? (cdr raw-body)))
                                               (cdr raw-body)
                                               raw-body)))
                                (let bloop ((bs body) (bacc acc))
                                  (if (null? bs)
                                      (cloop (cdr cs) bacc)
                                      (bloop (cdr bs) (walk (car bs) 0 seals bacc)))))
                              (cloop (cdr cs) acc))))))))
           (else
            (let* ((node-ok? (fused-attopass-suite-check-node sast-scheme-suite e))
                   (decl-ok? (%sast-eval-scheme-decl! e seals bfacts hfacts))
                   (prim-ok? (%sast-check-first-class-prims args e))
                   (head-ok? (if (symbol? head)
                                 (and ok? node-ok? decl-ok? prim-ok?)
                                 (walk head 0 seals (and ok? node-ok? decl-ok? prim-ok?)))))
              (let aloop ((as args) (acc head-ok?))
                (if (null? as)
                    acc
                    (if (pair? as)
                        (aloop (cdr as) (walk (car as) 0 seals acc))
                        acc))))))))))))

(define (sast-audit-scheme-forms forms filename)
  (let ((prev-file (car *sast-current-file*))
        (ok-box (cons #t '())))
    (if (string? filename)
        (set-car! *sast-current-file* filename))
    (sast-reset-eval-fuel!)
    (for-each
     (lambda (f)
       (if (not (sast-audit-scheme-expr f))
           (set-car! ok-box #f)))
     forms)
    (set-car! *sast-current-file* prev-file)
    (car ok-box)))

(define (sast-audit-scheme-file path)
  (let* ((p (open-input-file path))
         (forms (let loop ((acc '()))
                  (let ((x (read p)))
                    (if (eof-object? x)
                        (reverse acc)
                        (loop (cons x acc)))))))
    (close-input-port p)
    (sast-audit-scheme-forms forms path)))

;;; =======================================================================
;;; 5. Proof-Guided Selective Instrumentation & C99 Surface CST Attopass
;;;    Conforms to DSN-33-45 §2.2/§2.3 & Issue #1015
;;; =======================================================================

(define (%sast-form-uses-tainted? form tainted-regs)
  (if (null? tainted-regs)
      #f
      (let walk ((node form))
        (cond
          ((%taint-opnd-tainted? node tainted-regs) #t)
          ((pair? node) (or (walk (car node)) (walk (cdr node))))
          (else #f)))))

(define (sast-needs-instrumentation? form fn-name tainted-regs)
  ;; Check forged capability seal unconditionally (CWE-345 / CWE-807 defense, fail-closed)
  (if (not (proof-scan-for-forged-seal! (list form)))
      #t
      (let ((tainted-hit? (%sast-form-uses-tainted? form tainted-regs)))
        (if tainted-hit?
            #t
            (let ((sealed? (or (proof-valid-seal? form)
                               (and (symbol? fn-name) (proof-fn-terminating-sealed? fn-name)))))
              (not sealed?))))))

(define (%sast-c99-unwrap node)
  (cond
    ((not (pair? node)) node)
    ((and (eq? (car node) 'c-typed) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-c99-unwrap (caddr node)))
    ((and (eq? (car node) 'c-span) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-c99-unwrap (caddr node)))
    (else node)))

(define (%sast-c99-node-type node)
  (cond
    ((not (pair? node)) #f)
    ((and (eq? (car node) 'c-typed) (pair? (cdr node)))
     (cadr node))
    ((and (eq? (car node) 'c-span) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-c99-node-type (caddr node)))
    (else #f)))

(define (%sast-c99-const-int node)
  (let ((u (%sast-c99-unwrap node)))
    (cond
      ((integer? u) u)
      ((and (pair? u) (eq? (car u) 'c-const-val) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-int) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-unop) (pair? (cdr u)) (memq (cadr u) '(- neg)) (pair? (cddr u)))
       (let ((inner (%sast-c99-const-int (caddr u))))
         (if (integer? inner) (- 0 inner) #f)))
      ((and (pair? u) (memq (car u) '(c-cast c-implicit-cast)) (pair? (cdr u)) (pair? (cddr u)))
       (%sast-c99-const-int (caddr u)))
      (else #f))))

(define (%sast-c99-var-name node)
  (let ((u (%sast-c99-unwrap node)))
    (cond
      ((not (pair? u)) #f)
      ((and (memq (car u) '(c-var-ref c-fn-ref)) (pair? (cdr u)) (symbol? (cadr u)))
       (cadr u))
      (else #f))))

(define (%sast-c99-str-literal? node)
  (let ((u (%sast-c99-unwrap node)))
    (and (pair? u) (memq (car u) '(c-str c-str-val)))))

(define (%sast-c99-negative-expr? node)
  (let ((u (%sast-c99-unwrap node)))
    (cond
      ((not (pair? u)) #f)
      ((and (eq? (car u) 'c-unop) (pair? (cdr u)) (memq (cadr u) '(- neg))) #t)
      (else
       (let ((iv (%sast-c99-const-int u)))
         (and (integer? iv) (< iv 0)))))))

(define (%sast-c99-unsigned-type? ty)
  (or (memq ty '(u8 u16 u32 u64 bool))
      (and (pair? ty)
           (or (memq 'unsigned ty)
               (memq 'size_t ty)
               (memq 'uint8_t ty)
               (memq 'uint16_t ty)
               (memq 'uint32_t ty)
               (memq 'uint64_t ty)))))

(define (%sast-c99-int-width ty)
  (cond
    ((memq ty '(i8 u8 bool)) 8)
    ((memq ty '(i16 u16)) 16)
    ((memq ty '(i32 u32)) 32)
    ((memq ty '(i64 u64)) 64)
    (else #f)))

(define (%sast-c99-unwrap-casts node)
  (cond
    ((not (pair? node)) node)
    ((and (memq (car node) '(c-typed c-span c-loc-stmt c-implicit-cast c-cast))
          (pair? (cdr node))
          (pair? (cddr node)))
     (%sast-c99-unwrap-casts (caddr node)))
    (else node)))

(define (%sast-c99-fam-member? node len)
  (and (integer? len)
       (<= len 1)
       (let ((u (%sast-c99-unwrap-casts node)))
         (and (pair? u) (eq? (car u) 'c-member)))))

(define (%sast-c99-array-length-d node depth)
  (if (or (> depth 8) (not (pair? node)))
      #f
      (let ((ty (%sast-c99-node-type node)))
        (cond
          ((and (pair? ty) (memq (car ty) '(c-array array)) (>= (length ty) 3) (integer? (caddr ty)))
           (let ((len (caddr ty)))
             (cond
               ((%sast-c99-fam-member? node len) #f)
               ((> len 0) len)
               (else #f))))
          (else
           (let ((u (%sast-c99-unwrap node)))
             (if (and (pair? u) (memq (car u) '(c-implicit-cast c-cast)) (>= (length u) 3))
                 (%sast-c99-array-length-d (caddr u) (+ depth 1))
                 #f)))))))

(define (%sast-c99-array-length node)
  (%sast-c99-array-length-d node 0))

(define (%sast-c99-seals-have? seals attr)
  (let sloop ((ss seals))
    (cond
      ((null? ss) #f)
      ((proof-seal-has-attr? (car ss) attr) #t)
      (else (sloop (cdr ss))))))

(define (%sast-c99-alist-rem alist key)
  (let rloop ((xs alist) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((and (pair? (car xs)) (eq? (caar xs) key)) (rloop (cdr xs) acc))
      (else (rloop (cdr xs) (cons (car xs) acc))))))

(define (%sast-c99-alist-set alist key val)
  (cons (cons key val) (%sast-c99-alist-rem alist key)))

(define (%sast-c99-lookup-exact-const var fn-facts node local-consts)
  (let* ((nf (sast-c99-node-facts-lookup fn-facts node))
         (bn (if (and nf (pair? (car nf))) (assq ':bounds (car nf)) #f))
         (hit (if (and bn (list? (cdr bn))) (assq var (cdr bn)) #f)))
    (if hit
        (let ((iv (cdr hit)))
          (if (and (pair? iv) (integer? (car iv)) (integer? (cdr iv)) (= (car iv) (cdr iv)))
              (car iv)
              #f))
        (let ((lhit (assq var local-consts)))
          (if (and lhit (integer? (cdr lhit))) (cdr lhit) #f)))))

(define (%sast-c99-noreturn-call? node)
  (let ((u (%sast-c99-unwrap-casts node)))
    (and (pair? u)
         (eq? (car u) 'c-call)
         (pair? (cdr u))
         (let ((cs (%sast-c99-var-name (cadr u))))
           (and cs (memq cs '(exit _exit _Exit abort __assert_fail longjmp luaL_error luaG_runerror)) #t)))))

(define (%sast-c99-loop-var-mutated? node ivar depth)
  (cond
    ((or (not (pair? node)) (> depth 32)) #f)
    (else
     (let ((tag (car node)))
       (cond
         ((and (eq? tag 'c-assign) (>= (length node) 4))
          (or (eq? (%sast-c99-var-name (caddr node)) ivar)
              (%sast-c99-loop-var-mutated? (caddr node) ivar (+ depth 1))
              (%sast-c99-loop-var-mutated? (cadddr node) ivar (+ depth 1))))
         ((and (eq? tag 'c-unop) (>= (length node) 3))
          (let ((op (cadr node))
                (sub (caddr node)))
            (or (and (memq op '(addr pre++ post++ pre-- post--))
                     (eq? (%sast-c99-var-name sub) ivar))
                (%sast-c99-loop-var-mutated? sub ivar (+ depth 1)))))
         (else
          (let mloop ((xs (cdr node)))
            (cond
              ((not (pair? xs)) #f)
              ((%sast-c99-loop-var-mutated? (car xs) ivar (+ depth 1)) #t)
              (else (mloop (cdr xs)))))))))))

(define (%sast-c99-collect-mutated-vars node acc depth)
  (cond
    ((or (not (pair? node)) (> depth 32)) acc)
    (else
     (let ((tag (car node)))
       (cond
         ((and (eq? tag 'c-assign) (>= (length node) 4))
          (let* ((v (%sast-c99-var-name (caddr node)))
                 (a1 (if (and v (not (memq v acc))) (cons v acc) acc))
                 (a2 (%sast-c99-collect-mutated-vars (caddr node) a1 (+ depth 1))))
            (%sast-c99-collect-mutated-vars (cadddr node) a2 (+ depth 1))))
         ((and (eq? tag 'c-unop) (>= (length node) 3))
          (let* ((op (cadr node))
                 (sub (caddr node))
                 (v (if (memq op '(addr pre++ post++ pre-- post--))
                        (%sast-c99-var-name sub)
                        #f))
                 (a1 (if (and v (not (memq v acc))) (cons v acc) acc)))
            (%sast-c99-collect-mutated-vars sub a1 (+ depth 1))))
         (else
          (let cloop ((xs (cdr node)) (cur acc))
            (if (pair? xs)
                (cloop (cdr xs) (%sast-c99-collect-mutated-vars (car xs) cur (+ depth 1)))
                cur))))))))

(define (%sast-c99-stmt-has-early-exit? stmt depth)
  (cond
    ((or (not (pair? stmt)) (> depth 32)) #f)
    (else
     (let ((tag (car stmt)))
       (cond
         ((memq tag '(c-break c-return c-goto c-continue)) #t)
         ((and (eq? tag 'c-expr-stmt) (pair? (cdr stmt)) (%sast-c99-noreturn-call? (cadr stmt))) #t)
         ((memq tag '(c-loc-stmt c-span))
          (and (pair? (cddr stmt)) (%sast-c99-stmt-has-early-exit? (caddr stmt) (+ depth 1))))
         ((eq? tag 'c-block)
          (let bloop ((xs (cdr stmt)))
            (cond
              ((null? xs) #f)
              ((%sast-c99-stmt-has-early-exit? (car xs) (+ depth 1)) #t)
              (else (bloop (cdr xs))))))
         ((and (eq? tag 'c-if) (>= (length stmt) 3))
          (or (%sast-c99-stmt-has-early-exit? (caddr stmt) (+ depth 1))
              (and (>= (length stmt) 4)
                   (%sast-c99-stmt-has-early-exit? (cadddr stmt) (+ depth 1)))))
         ((and (eq? tag 'c-switch) (>= (length stmt) 3))
          (%sast-c99-stmt-has-early-exit? (caddr stmt) (+ depth 1)))
         (else #f))))))

(define (%sast-c99-parse-unit-step expr ivar)
  (let ((u (%sast-c99-unwrap-casts expr)))
    (cond
      ((not (pair? u)) #f)
      ((and (eq? (car u) 'c-unop) (>= (length u) 3))
       (let ((op (cadr u))
             (sub (caddr u)))
         (if (eq? (%sast-c99-var-name sub) ivar)
             (cond
               ((memq op '(pre++ post++)) 1)
               ((memq op '(pre-- post--)) -1)
               (else #f))
             #f)))
      ((and (eq? (car u) 'c-assign) (>= (length u) 4))
       (let ((op (cadr u))
             (lhs (caddr u))
             (rhs (cadddr u)))
         (if (not (eq? (%sast-c99-var-name lhs) ivar))
             #f
             (cond
               ((eq? op '+=)
                (let ((k (%sast-c99-const-int rhs)))
                  (if (and (integer? k) (= k 1)) 1 #f)))
               ((eq? op '-=)
                (let ((k (%sast-c99-const-int rhs)))
                  (if (and (integer? k) (= k 1)) -1 #f)))
               ((eq? op '=)
                (let ((ru (%sast-c99-unwrap-casts rhs)))
                  (if (and (pair? ru) (eq? (car ru) 'c-binop) (>= (length ru) 4))
                      (let* ((bop (cadr ru))
                             (bl (caddr ru))
                             (br (cadddr ru))
                             (lv (%sast-c99-var-name bl))
                             (rv (%sast-c99-var-name br))
                             (lc (%sast-c99-const-int bl))
                             (rc (%sast-c99-const-int br)))
                        (cond
                          ((and (eq? bop '+) (eq? lv ivar) (integer? rc) (= rc 1)) 1)
                          ((and (eq? bop '+) (eq? rv ivar) (integer? lc) (= lc 1)) 1)
                          ((and (eq? bop '-) (eq? lv ivar) (integer? rc) (= rc 1)) -1)
                          (else #f)))
                      #f)))
               (else #f)))))
      (else #f))))

(define (%sast-c99-parse-for-init finit fn-facts for-node local-consts)
  (let ((u (%sast-c99-unwrap finit)))
    (cond
      ((not (pair? u)) #f)
      ((and (eq? (car u) 'c-typed-decls) (= (length u) 2))
       (let ((d (cadr u)))
         (if (and (pair? d) (eq? (car d) 'c-typed-decl) (>= (length d) 6) (symbol? (cadr d)) (list-ref d 5))
             (let* ((ivar (cadr d))
                    (init-e (list-ref d 5))
                    (cv (or (%sast-c99-const-int init-e)
                            (let ((sv (%sast-c99-var-name init-e)))
                              (and sv (%sast-c99-lookup-exact-const sv fn-facts for-node local-consts))))))
               (if (integer? cv) (cons ivar cv) #f))
             #f)))
      ((and (eq? (car u) 'c-assign) (>= (length u) 4) (eq? (cadr u) '=))
       (let ((ivar (%sast-c99-var-name (caddr u)))
             (rhs (cadddr u)))
         (if ivar
             (let ((cv (or (%sast-c99-const-int rhs)
                           (let ((sv (%sast-c99-var-name rhs)))
                             (and sv (%sast-c99-lookup-exact-const sv fn-facts for-node local-consts))))))
               (if (integer? cv) (cons ivar cv) #f))
             #f)))
      (else #f))))

(define (%sast-c99-flip-relop op)
  (cond
    ((eq? op '<) '>)
    ((eq? op '<=) '>=)
    ((eq? op '>) '<)
    ((eq? op '>=) '<=)
    ((eq? op '!=) '!=)
    (else #f)))

(define (%sast-c99-parse-loop-cond cnd ivar fn-facts loop-node local-consts)
  (let ((u (%sast-c99-unwrap-casts cnd)))
    (if (and (pair? u) (eq? (car u) 'c-binop) (>= (length u) 4))
        (let ((op (cadr u))
              (lhs (caddr u))
              (rhs (cadddr u)))
          (if (memq op '(< <= > >= !=))
              (let ((lv (%sast-c99-var-name lhs))
                    (rv (%sast-c99-var-name rhs)))
                (cond
                  ((and ivar (eq? lv ivar))
                   (let ((bc (or (%sast-c99-const-int rhs)
                                 (and rv (%sast-c99-lookup-exact-const rv fn-facts loop-node local-consts)))))
                     (if (integer? bc) (cons op bc) #f)))
                  ((and ivar (eq? rv ivar))
                   (let ((bc (or (%sast-c99-const-int lhs)
                                 (and lv (%sast-c99-lookup-exact-const lv fn-facts loop-node local-consts))))
                         (fop (%sast-c99-flip-relop op)))
                     (if (and (integer? bc) fop) (cons fop bc) #f)))
                  (else #f)))
              #f))
        #f)))

(define (%sast-c99-while-cond-var cnd)
  (let ((u (%sast-c99-unwrap-casts cnd)))
    (if (and (pair? u) (eq? (car u) 'c-binop) (>= (length u) 4) (memq (cadr u) '(< <= > >= !=)))
        (let ((lv (%sast-c99-var-name (caddr u)))
              (rv (%sast-c99-var-name (cadddr u))))
          (cond
            ((and lv (integer? (%sast-c99-const-int (cadddr u)))) lv)
            ((and rv (integer? (%sast-c99-const-int (caddr u)))) rv)
            (else (or lv rv))))
        #f)))

(define (%sast-c99-compute-loop-range init-val step op bound)
  (cond
    ((and (= step 1) (eq? op '<))
     (let ((hi (- bound 1)))
       (if (<= init-val hi) (cons init-val hi) #f)))
    ((and (= step 1) (eq? op '<=))
     (if (<= init-val bound) (cons init-val bound) #f))
    ((and (= step 1) (eq? op '!=))
     (if (< init-val bound) (cons init-val (- bound 1)) #f))
    ((and (= step -1) (eq? op '>=))
     (if (<= bound init-val) (cons bound init-val) #f))
    ((and (= step -1) (eq? op '>))
     (let ((lo (+ bound 1)))
       (if (<= lo init-val) (cons lo init-val) #f)))
    ((and (= step -1) (eq? op '!=))
     (if (> init-val bound) (cons (+ bound 1) init-val) #f))
    (else #f)))

(define (%sast-c99-idx-var-offset idx-expr ivar)
  (let ((u (%sast-c99-unwrap-casts idx-expr)))
    (cond
      ((eq? (%sast-c99-var-name u) ivar) 0)
      ((and (pair? u) (eq? (car u) 'c-binop) (>= (length u) 4))
       (let* ((op (cadr u))
              (lhs (caddr u))
              (rhs (cadddr u))
              (lv (%sast-c99-var-name lhs))
              (rv (%sast-c99-var-name rhs))
              (lc (%sast-c99-const-int lhs))
              (rc (%sast-c99-const-int rhs)))
         (cond
           ((and (eq? op '+) (eq? lv ivar) (integer? rc)) rc)
           ((and (eq? op '+) (eq? rv ivar) (integer? lc)) lc)
           ((and (eq? op '-) (eq? lv ivar) (integer? rc)) (- 0 rc))
           (else #f))))
      (else #f))))

(define (%sast-c99-scan-loop-expr! expr ivar lo hi path seals ok-box in-addr? depth)
  (if (and (pair? expr) (<= depth 32))
      (let ((head (car expr)))
        (cond
          ((memq head '(c-typed c-span))
           (if (>= (length expr) 3)
               (%sast-c99-scan-loop-expr! (caddr expr) ivar lo hi path seals ok-box in-addr? (+ depth 1))))
          ((and (eq? head 'c-unop) (>= (length expr) 3) (eq? (cadr expr) 'addr))
           (%sast-c99-scan-loop-expr! (caddr expr) ivar lo hi path seals ok-box #t (+ depth 1)))
          ((and (eq? head 'c-binop) (>= (length expr) 4) (memq (cadr expr) '(land lor)))
           ;; Skip short-circuit RHS
           (%sast-c99-scan-loop-expr! (caddr expr) ivar lo hi path seals ok-box #f (+ depth 1)))
          ((and (eq? head 'c-ternary) (>= (length expr) 4))
           ;; Skip conditional branches
           (%sast-c99-scan-loop-expr! (cadr expr) ivar lo hi path seals ok-box #f (+ depth 1)))
          ((and (eq? head 'c-index) (>= (length expr) 3))
           (let* ((base (cadr expr))
                  (idx-expr (caddr expr))
                  (alen (%sast-c99-array-length base))
                  (off (%sast-c99-idx-var-offset idx-expr ivar)))
             (if (and (integer? alen) (integer? off))
                 (let ((min-i (+ lo off))
                       (max-i (+ hi off)))
                   (if (and (or (< min-i 0)
                                (if in-addr? (> max-i alen) (>= max-i alen)))
                            (not (%sast-c99-seals-have? seals ':bounds-checked)))
                       (begin
                         (set-car! ok-box #f)
                         (sast-report-violation-with-patch!
                          'SAST-CWE-787-LOOP-OOB 'error expr
                          (string-append "Loop index " (symbol->string ivar)
                                         " range [" (number->string min-i) ", " (number->string max-i)
                                         "] exceeds array length " (number->string alen))
                          "Tighten the loop bound (e.g. use '<' instead of '<=' or guard index within [0, length))."
                          (append path (list (list 'c-loop-index ivar min-i max-i alen)))
                          (list 'patch 'loop-bounds-check ivar alen))))))
             (%sast-c99-scan-loop-expr! base ivar lo hi path seals ok-box #f (+ depth 1))
             (%sast-c99-scan-loop-expr! idx-expr ivar lo hi path seals ok-box #f (+ depth 1))))
          (else
           (let sloop ((xs (cdr expr)))
             (if (pair? xs)
                 (begin
                   (%sast-c99-scan-loop-expr! (car xs) ivar lo hi path seals ok-box #f (+ depth 1))
                   (sloop (cdr xs))))))))))

(define (%sast-c99-audit-loop-uncond! body-stmts ivar lo hi path seals ok-box depth)
  (if (<= depth 32)
      (let sloop ((stmts body-stmts))
        (if (pair? stmts)
            (let* ((st (%sast-c99-unwrap (car stmts)))
                   (tag (if (pair? st) (car st) #f)))
              (cond
                ((eq? tag 'c-block)
                 (if (not (%sast-c99-audit-loop-uncond! (cdr st) ivar lo hi path seals ok-box (+ depth 1)))
                     (sloop (cdr stmts))
                     #t))
                ((eq? tag 'c-expr-stmt)
                 (if (and (pair? (cdr st)) (cadr st))
                     (%sast-c99-scan-loop-expr! (cadr st) ivar lo hi path seals ok-box #f (+ depth 1)))
                 (if (%sast-c99-stmt-has-early-exit? st 0)
                     #t
                     (sloop (cdr stmts))))
                ((eq? tag 'c-typed-decls)
                 (let dloop ((ds (cdr st)))
                   (if (pair? ds)
                       (let ((d (car ds)))
                         (if (and (pair? d) (eq? (car d) 'c-typed-decl) (>= (length d) 6) (list-ref d 5))
                             (%sast-c99-scan-loop-expr! (list-ref d 5) ivar lo hi path seals ok-box #f (+ depth 1)))
                         (dloop (cdr ds)))))
                 (sloop (cdr stmts)))
                ((eq? tag 'c-return)
                 (if (and (pair? (cdr st)) (cadr st))
                     (%sast-c99-scan-loop-expr! (cadr st) ivar lo hi path seals ok-box #f (+ depth 1)))
                 #t)
                ((memq tag '(c-break c-continue c-goto))
                 #t)
                ((memq tag '(c-if c-switch c-while c-for c-do-while))
                 (if (%sast-c99-stmt-has-early-exit? st 0)
                     #t
                     (sloop (cdr stmts))))
                (else
                 (sloop (cdr stmts)))))
            #f))
      #f))

(define (%sast-c99-update-local-consts stmt cur-consts)
  (let ((u (%sast-c99-unwrap stmt)))
    (if (not (pair? u))
        cur-consts
        (let ((tag (car u)))
          (cond
            ((eq? tag 'c-typed-decls)
             (let dloop ((ds (cdr u)) (acc cur-consts))
               (if (null? ds)
                   acc
                   (let ((d (car ds)))
                     (if (and (pair? d) (eq? (car d) 'c-typed-decl) (>= (length d) 6) (symbol? (cadr d)))
                         (let* ((sym (cadr d))
                                (init (list-ref d 5))
                                (cv (if init (%sast-c99-const-int init) #f)))
                           (if (integer? cv)
                               (dloop (cdr ds) (%sast-c99-alist-set acc sym cv))
                               (dloop (cdr ds) (%sast-c99-alist-rem acc sym))))
                         (dloop (cdr ds) acc))))))
            ((and (eq? tag 'c-expr-stmt) (pair? (cdr u)) (pair? (cadr u)))
             (let ((eu (%sast-c99-unwrap-casts (cadr u))))
               (if (and (pair? eu) (eq? (car eu) 'c-assign) (>= (length eu) 4) (eq? (cadr eu) '=))
                   (let ((lv (%sast-c99-var-name (caddr eu)))
                         (rv (%sast-c99-const-int (cadddr eu))))
                     (cond
                       ((and lv (integer? rv))
                        (%sast-c99-alist-set cur-consts lv rv))
                       (else
                        (let ((mut (%sast-c99-collect-mutated-vars eu '() 0)))
                          (let rloop ((ms mut) (acc cur-consts))
                            (if (null? ms) acc (rloop (cdr ms) (%sast-c99-alist-rem acc (car ms)))))))))
                   (let ((mut (%sast-c99-collect-mutated-vars u '() 0)))
                     (let rloop ((ms mut) (acc cur-consts))
                       (if (null? ms) acc (rloop (cdr ms) (%sast-c99-alist-rem acc (car ms)))))))))
            (else
             (let ((mut (%sast-c99-collect-mutated-vars u '() 0)))
               (let rloop ((ms mut) (acc cur-consts))
                 (if (null? ms) acc (rloop (cdr ms) (%sast-c99-alist-rem acc (car ms))))))))))))

(define (%sast-c99-fmt-arg-index sym)
  (cond
    ((memq sym '(printf)) 0)
    ((memq sym '(fprintf sprintf syslog)) 1)
    ((memq sym '(snprintf)) 2)
    (else #f)))

(define (%sast-c99-size-arg-indices sym)
  (cond
    ((memq sym '(malloc)) '(0))
    ((memq sym '(calloc)) '(0 1))
    ((memq sym '(realloc snprintf)) '(1))
    ((memq sym '(memcpy memmove memset strncpy read write)) '(2))
    (else '())))

(define (sast-audit-c99-ast ast filename)
  (let ((prev-file (car *sast-current-file*))
        (ok-box (cons #t '())))
    (if (string? filename)
        (set-car! *sast-current-file* filename))
    (sast-reset-eval-fuel!)
    (if (sast-c99-builtin-rules-enabled?)
        (sast-ensure-c99-security-rules!))
    (let walk ((node ast) (path '(tu)) (seals '()) (in-loop? #f) (fn-facts '()) (in-addr? #f) (local-consts '()))
      (if (pair? node)
          (let ((head (car node)))
            (if (eq? head '%proof-seal)
                (let ((inner (proof-seal-inner node)))
                  (if (proof-valid-seal? node)
                      (if (eq? inner node) #t (walk inner path (cons node seals) in-loop? fn-facts in-addr? local-consts))
                      (begin
                        (set-car! ok-box #f)
                        (sast-report-violation!
                         'PROOF-CWE-807 'error node
                         "Untrusted or forged %proof-seal attribute detected in C99 AST (CWE-807)."
                         "Remove manual %proof-seal forms; only genuine *proof-seal-cap* seals are accepted.")
                        (if (eq? inner node) #f (walk inner path seals in-loop? fn-facts in-addr? local-consts)))))
                (begin
                  (if (> (sast-rule-count-for-ir 'c99-typed) 0)
                      (let* ((nf (sast-c99-node-facts-lookup fn-facts node))
                             (ctx (if nf
                                      (list (cons 'seals seals)
                                            (cons 'in-loop? in-loop?)
                                            (cons 'facts (car nf))
                                            (cons 'tainted-vars (cdr nf)))
                                      (list (cons 'seals seals)
                                            (cons 'in-loop? in-loop?)))))
                        (if (not (sast-eval-node-rules! 'c99-typed node path ctx))
                            (set-car! ok-box #f))))
                  (cond
                    ((eq? head 'c-typed-unit)
                     (if (>= (length node) 3)
                         (walk (caddr node) path seals in-loop? '() #f '())))
                    ((or (eq? head 'c-fn-def) (eq? head 'c-typed-fn))
                     (let ((fname (if (pair? (cdr node)) (cadr node) 'fn))
                           (sub (if (eq? head 'c-typed-fn)
                                    (if (>= (length node) 6) (list-ref node 5) '())
                                    (cddr node)))
                           (new-facts (if (and (eq? head 'c-typed-fn)
                                               (> (sast-rule-count-for-ir 'c99-typed) 0))
                                          (sast-analyze-c99-fn-facts node)
                                          '())))
                       (walk sub (append path (list (list head fname))) seals #f new-facts #f '())))
                    ((memq head '(c-typed c-span))
                     (if (>= (length node) 3)
                         (walk (caddr node) path seals in-loop? fn-facts in-addr? local-consts)))
                    ((and (eq? head 'c-unop) (>= (length node) 3) (eq? (cadr node) 'addr))
                     (walk (caddr node) path seals in-loop? fn-facts #t local-consts))
                    ((eq? head 'c-block)
                     (let bloop ((xs (cdr node)) (cur-consts local-consts))
                       (if (pair? xs)
                           (begin
                             (walk (car xs) path seals in-loop? fn-facts #f cur-consts)
                             (bloop (cdr xs) (%sast-c99-update-local-consts (car xs) cur-consts))))))
                    ((memq head '(c-while c-for c-do-while))
                     (let ((lpath (append path (list head))))
                       (cond
                         ((and (eq? head 'c-for) (>= (length node) 5))
                          (let* ((finit (cadr node))
                                 (fcnd (caddr node))
                                 (fstep (cadddr node))
                                 (lbody (list-ref node 4))
                                 (parsed-init (and finit (%sast-c99-parse-for-init finit fn-facts node local-consts)))
                                 (ivar (and parsed-init (car parsed-init)))
                                 (init-val (and parsed-init (cdr parsed-init)))
                                 (step (and ivar fstep (%sast-c99-parse-unit-step fstep ivar)))
                                 (parsed-cnd (and ivar step fcnd
                                                  (%sast-c99-parse-loop-cond fcnd ivar fn-facts node local-consts)))
                                 (rng (and parsed-cnd
                                           (not (%sast-c99-loop-var-mutated? lbody ivar 0))
                                           (%sast-c99-compute-loop-range init-val step (car parsed-cnd) (cdr parsed-cnd)))))
                            (if rng
                                (%sast-c99-audit-loop-uncond! (list lbody) ivar (car rng) (cdr rng) lpath seals ok-box 0))))
                         ((and (eq? head 'c-while) (>= (length node) 3))
                          (let* ((cnd (cadr node))
                                 (lbody (%sast-c99-unwrap (caddr node)))
                                 (items (if (and (pair? lbody) (eq? (car lbody) 'c-block)) (cdr lbody) '())))
                            (if (>= (length items) 2)
                                (let* ((rev-items (reverse items))
                                       (last-st (%sast-c99-unwrap (car rev-items)))
                                       (lead-stmts (reverse (cdr rev-items)))
                                       (ivar (%sast-c99-while-cond-var cnd))
                                       (step-expr (if (and (pair? last-st) (eq? (car last-st) 'c-expr-stmt) (pair? (cdr last-st)))
                                                      (cadr last-st)
                                                      #f))
                                       (step (and ivar step-expr (%sast-c99-parse-unit-step step-expr ivar)))
                                       (init-val (and ivar step (%sast-c99-lookup-exact-const ivar fn-facts node local-consts)))
                                       (parsed-cnd (and (integer? init-val) step
                                                        (%sast-c99-parse-loop-cond cnd ivar fn-facts node local-consts)))
                                       (rng (and parsed-cnd
                                                 (not (%sast-c99-loop-var-mutated? lead-stmts ivar 0))
                                                 (%sast-c99-compute-loop-range init-val step (car parsed-cnd) (cdr parsed-cnd)))))
                                  (if rng
                                      (%sast-c99-audit-loop-uncond! lead-stmts ivar (car rng) (cdr rng) lpath seals ok-box 0)))))))
                       (let ((mut (%sast-c99-collect-mutated-vars node '() 0)))
                         (let ((body-consts (let rloop ((ms mut) (acc local-consts))
                                              (if (null? ms) acc (rloop (cdr ms) (%sast-c99-alist-rem acc (car ms)))))))
                           (let loop ((xs (cdr node)))
                             (if (pair? xs)
                                 (begin
                                   (walk (car xs) lpath seals #t fn-facts #f body-consts)
                                   (loop (cdr xs)))))))))
                    ((eq? head 'c-call)
                     (let* ((fn-expr (if (pair? (cdr node)) (cadr node) #f))
                            (raw-args (if (pair? (cddr node))
                                          (if (and (= (length node) 3) (list? (caddr node))
                                                   (or (null? (caddr node)) (pair? (car (caddr node)))))
                                              (caddr node)
                                              (cddr node))
                                          '()))
                            (args (let strip-sp ((xs raw-args) (acc '()))
                                    (cond
                                      ((null? xs) (reverse acc))
                                      ((and (null? (cdr xs)) (source-span? (car xs)))
                                       (reverse acc))
                                      (else (strip-sp (cdr xs) (cons (car xs) acc))))))
                            (callee (%sast-c99-var-name fn-expr))
                            (fmt-idx (and callee (%sast-c99-fmt-arg-index callee)))
                            (sz-idxs (if callee (%sast-c99-size-arg-indices callee) '())))
                       ;; Rule 1: CWE-134 Non-literal format string
                       (if (and fmt-idx (< fmt-idx (length args)))
                           (let ((fmt-arg (list-ref args fmt-idx)))
                             (if (not (%sast-c99-str-literal? fmt-arg))
                                 (begin
                                   (set-car! ok-box #f)
                                   (sast-report-violation-with-patch!
                                    'SAST-CWE-134 'error node
                                    (string-append "Non-literal format string passed to " (symbol->string callee))
                                    "Pass a constant string literal format such as \"%s\"."
                                    (append path (list (list 'c-call callee 'format-arg)))
                                    (list 'patch 'replace (list 'c-call callee fmt-arg)
                                          (list 'c-call callee '(c-str "%s") fmt-arg)))))))
                       ;; Rule 2: CWE-676 Dangerous unsafe C library calls
                       (if (memq callee '(gets strcpy strcat sprintf))
                           (begin
                             (set-car! ok-box #f)
                             (sast-report-violation-with-patch!
                              'SAST-MACRO-001 'error node
                              (string-append "Dangerous unsafe C function call: " (symbol->string callee))
                              "Replace gets/strcpy/strcat/sprintf with bounds-checked fgets/snprintf."
                              (append path (list (list 'c-call callee)))
                              (list 'patch 'replace callee 'snprintf))))
                       ;; Rule 3: CWE-20 Negative constant size/count argument
                       (let sloop ((si sz-idxs))
                         (if (pair? si)
                             (let ((idx (car si)))
                               (if (< idx (length args))
                                   (let ((cv (%sast-c99-const-int (list-ref args idx))))
                                     (if (and (integer? cv) (< cv 0))
                                         (begin
                                           (set-car! ok-box #f)
                                           (sast-report-violation-with-patch!
                                            'SAST-CWE-20 'error node
                                            (string-append "Negative constant size/count argument passed to " (symbol->string callee))
                                            "Validate that buffer sizes and counts are non-negative before calling memory/alloc functions."
                                            (append path (list (list 'c-call callee 'size-arg idx)))
                                            (list 'patch 'guard-nonneg (list-ref args idx)))))))
                               (sloop (cdr si)))))
                       (let loop ((xs args) (idx 0))
                         (if (pair? xs)
                             (begin
                               (walk (car xs) (append path (list (list 'arg idx))) seals in-loop? fn-facts #f local-consts)
                               (loop (cdr xs) (+ idx 1)))))))
                    ((eq? head 'c-index)
                     (if (>= (length node) 3)
                         (let* ((base (cadr node))
                                (idx-expr (caddr node))
                                (alen (%sast-c99-array-length base))
                                (ival (%sast-c99-const-int idx-expr)))
                           (if (and (integer? alen) (integer? ival)
                                    (or (< ival 0)
                                        (if in-addr? (> ival alen) (>= ival alen)))
                                    (not (%sast-c99-seals-have? seals ':bounds-checked)))
                               (begin
                                 (set-car! ok-box #f)
                                 (sast-report-violation-with-patch!
                                  'SAST-CWE-20 'error node
                                  "Constant array index out of bounds"
                                  "Ensure array subscript is within [0, length)."
                                  (append path (list (list 'c-index ival alen)))
                                  (list 'patch 'bounds-check idx-expr alen))))
                           (walk base path seals in-loop? fn-facts #f local-consts)
                           (walk idx-expr path seals in-loop? fn-facts #f local-consts))))
                    ((or (eq? head 'c-cast) (eq? head 'c-implicit-cast))
                     (let* ((ty (if (pair? (cdr node)) (cadr node) #f))
                            (inner (if (pair? (cddr node)) (caddr node) #f))
                            (inner-u (%sast-c99-unwrap inner))
                            (src-w (%sast-c99-int-width (%sast-c99-node-type inner)))
                            (dst-w (%sast-c99-int-width ty)))
                       (if (and (%sast-c99-unsigned-type? ty)
                                (%sast-c99-negative-expr? inner))
                           (begin
                             (set-car! ok-box #f)
                             (sast-report-violation-with-patch!
                              'SAST-CWE-195 'error node
                              "Signed negative expression converted implicitly or explicitly to unsigned type"
                              "Check signed value >= 0 before casting to unsigned/size_t."
                              (append path (list head))
                              (list 'patch 'guard-nonneg inner ty))))
                       (if (and (pair? inner-u)
                                (eq? (car inner-u) 'c-binop)
                                (pair? (cdr inner-u))
                                (memq (cadr inner-u) '(* + <<))
                                (memq ty '(i8 u8 i16 u16 i32 u32))
                                (or (eq? head 'c-cast)
                                    (and src-w dst-w (> src-w dst-w))))
                           (begin
                             (set-car! ok-box #f)
                             (sast-report-violation-with-patch!
                              'SAST-CWE-190 'warning node
                              "Potential integer overflow or narrowing cast on arithmetic expression"
                              "Use checked arithmetic (__builtin_add_overflow / --emit-hardened-c99)."
                              (append path (list head 'c-binop))
                              (list 'patch 'wrap-checked-arith inner-u ty))))
                       (walk inner (append path (list head)) seals in-loop? fn-facts #f local-consts)))
                    (else
                     (let loop ((xs node) (idx 0))
                       (if (pair? xs)
                           (begin
                             (walk (car xs) (if (= idx 0) path path) seals in-loop? fn-facts #f local-consts)
                             (loop (cdr xs) (+ idx 1))))))))))))
    (set-car! *sast-current-file* prev-file)
    (car ok-box)))
