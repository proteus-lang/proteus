;;; =======================================================================
;;; Proteus Compiler: Canonical LIR Specification Verifier & Boundary Validator
;;; Conforms to DSN-33 Architecture Specification & Issue #589
;;; =======================================================================

(define *canonical-lir-registers*
  '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
    %tmp0 %tmp1 %tmp2 %tmp3
    %hp %hlim %env %fp %sp %ret8
    %rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
    %r8  %r9  %r10 %r11 %r12 %r13 %r14 %r15 %al))

(define *canonical-lir-float-registers*
  '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
    %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
    %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
    %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15))

;;; Machine type vocabulary is defined canonically in src/lir/lir_semantics.scm
;;; (*lir-machine-type-registry* / *canonical-lir-machine-types*) (Issue #1388).

(define *managed-dialect-opcodes*
  '(%alloc
    %alloc-stack
    %managed-alloc
    %managed-alloc-stack
    %managed-safepoint-poll
    %managed-write-barrier
    %managed-region-mark
    %managed-region-rewind
    %managed-box
    %managed-unbox
    %box-fixnum
    %unbox-fixnum
    %box-flonum
    %unbox-flonum
    %capture-cc
    %push-handler
    %pop-handler
    %raise
    %set-values-count
    %store-values-buf))

(define (managed-dialect-opcode? op)
  (if (memq op *managed-dialect-opcodes*) #t #f))

(define (lir-machine-type? ty)
  (lir-canonical-machine-type? ty))

(define (lir-symbol-starts-with-percent? sym)
  (and (symbol? sym)
       (let ((str (symbol->string sym)))
         (and (> (string-length str) 1)
              (char=? (string-ref str 0) #\%)))))

(define (lir-float-register? reg)
  (cond
    ((memq reg *canonical-lir-float-registers*) #t)
    ((and (pair? reg) (eq? (car reg) '%reg) (pair? (cdr reg))
          (memq (cadr reg) *canonical-lir-float-registers*)) #t)
    ((and (pair? reg) (eq? (car reg) '%reg) (pair? (cdr reg)) (pair? (cddr reg))
          (null? (cdddr reg))
          (lir-mty-xmm-class? (cadr reg))) #t)
    ((and (pair? reg) (eq? (car reg) '%freg) (pair? (cdr reg))) #t)
    (else #f)))

(define (lir-float-operand? opnd)
  (or (lir-float-register? opnd)
      (and (pair? opnd) (eq? (car opnd) '%mem))
      (and (pair? opnd) (eq? (car opnd) '%stack))
      (number? opnd)))

(define (lir-valid-register? reg)
  (cond
    ((memq reg *canonical-lir-registers*) #t)
    ((memq reg *canonical-lir-float-registers*) #t)
    ((and (pair? reg) (eq? (car reg) '%reg) (pair? (cdr reg)))
     (cond
       ((pair? (cddr reg))
        (and (null? (cdddr reg))
             (lir-machine-type? (cadr reg))
             (symbol? (caddr reg))))
       ((memq (cadr reg) *canonical-lir-registers*) #t)
       ((memq (cadr reg) *canonical-lir-float-registers*) #t)
       (else (symbol? (cadr reg)))))
    ((and (pair? reg) (eq? (car reg) '%freg) (pair? (cdr reg)) (null? (cddr reg)) (symbol? (cadr reg))) #t)
    (else #f)))

(define (lir-valid-sib? sib)
  (and (pair? sib)
       (eq? (car sib) '%sib)
       (= (length sib) 4)
       (lir-valid-register? (cadr sib))
       (integer? (caddr sib))
       (integer? (cadddr sib))))

(define (lir-valid-offset? off)
  (or (integer? off)
      (lir-valid-register? off)
      (lir-valid-sib? off)))

(define (lir-valid-lvalue? opnd)
  (cond
    ((lir-valid-register? opnd) #t)
    ((and (pair? opnd) (eq? (car opnd) '%stack) (pair? (cdr opnd))
          (integer? (cadr opnd))) #t)
    ((and (pair? opnd) (eq? (car opnd) '%mem) (pair? (cdr opnd)) (pair? (cddr opnd)))
     (and (lir-valid-register? (cadr opnd))
          (lir-valid-offset? (caddr opnd))))
    ((and (symbol? opnd) (not (lir-symbol-starts-with-percent? opnd))) #t)
    (else #f)))

(define (lir-valid-operand? opnd)
  (cond
    ((lir-valid-register? opnd) #t)
    ((integer? opnd) #t)
    ((and (symbol? opnd) (not (lir-symbol-starts-with-percent? opnd))) #t)
    ((and (pair? opnd) (eq? (car opnd) '%stack) (pair? (cdr opnd))
          (integer? (cadr opnd))) #t)
    ((and (pair? opnd) (eq? (car opnd) '%mem) (pair? (cdr opnd)) (pair? (cddr opnd)))
     (and (lir-valid-register? (cadr opnd))
          (lir-valid-offset? (caddr opnd))))
    (else #f)))

(define (lir-atomic-operand? opnd)
  (or (integer? opnd)
      (and (symbol? opnd) (not (lir-symbol-starts-with-percent? opnd)))
      (lir-valid-register? opnd)
      (and (pair? opnd) (eq? (car opnd) '%stack) (pair? (cdr opnd)) (integer? (cadr opnd)))))

(define (lir-report-error msg expr)
  (verifier-error 'canonical-lir msg expr))

;;; -----------------------------------------------------------------------
;;; %inline-asm Verification Helpers (Issue #838, THREAT-838-1..3)
;;; -----------------------------------------------------------------------
(define (lir-inline-asm-digit? ch)
  (let ((c (char->integer ch)))
    (and (>= c 48) (<= c 57))))

(define (lir-verify-inline-asm-template template total-opnds declared-names inst)
  (let ((len (string-length template)))
    (let loop ((i 0))
      (if (>= i len)
          #t
          (let ((ch (string-ref template i)))
            (if (not (char=? ch #\%))
                (loop (+ i 1))
                (if (>= (+ i 1) len)
                    (lir-report-error "Trailing '%' in %inline-asm template" inst)
                    (let ((c1 (string-ref template (+ i 1))))
                      (cond
                        ((char=? c1 #\%)
                         (loop (+ i 2)))
                        ((char=? c1 #\[)
                         (let find-close ((j (+ i 2)))
                           (cond
                             ((>= j len)
                              (lir-report-error "Unclosed '%[' named operand in %inline-asm template" inst))
                             ((char=? (string-ref template j) #\])
                              (if (= j (+ i 2))
                                  (lir-report-error "Empty '%[]' named operand in %inline-asm template" inst)
                                  (let ((nm (string->symbol (substring template (+ i 2) j))))
                                    (if (memq nm declared-names)
                                        (loop (+ j 1))
                                        (lir-report-error "Undefined named operand %[...] in %inline-asm template (THREAT-838-3)" inst)))))
                             (else (find-close (+ j 1))))))
                        ((lir-inline-asm-digit? c1)
                         (let scan-num ((j (+ i 1)) (idx 0))
                           (if (and (< j len) (lir-inline-asm-digit? (string-ref template j)))
                               (scan-num (+ j 1) (+ (* idx 10) (- (char->integer (string-ref template j)) 48)))
                               (if (< idx total-opnds)
                                   (loop j)
                                   (lir-report-error "Out-of-bounds %N operand reference in %inline-asm template (THREAT-838-3)" inst)))))
                        ((and (< (+ i 2) len)
                              (memv c1 '(#\b #\w #\k #\q #\h #\l #\c #\n))
                              (char=? (string-ref template (+ i 2)) #\[))
                         (let find-close2 ((j (+ i 3)))
                           (cond
                             ((>= j len)
                              (lir-report-error "Unclosed '%[' named operand in %inline-asm template" inst))
                             ((char=? (string-ref template j) #\])
                              (if (= j (+ i 3))
                                  (lir-report-error "Empty '%[]' named operand in %inline-asm template" inst)
                                  (let ((nm (string->symbol (substring template (+ i 3) j))))
                                    (if (memq nm declared-names)
                                        (loop (+ j 1))
                                        (lir-report-error "Undefined named operand %[...] in %inline-asm template (THREAT-838-3)" inst)))))
                             (else (find-close2 (+ j 1))))))
                        ((and (< (+ i 2) len)
                              (memv c1 '(#\b #\w #\k #\q #\h #\l #\c #\n))
                              (lir-inline-asm-digit? (string-ref template (+ i 2))))
                         (let scan-mod ((j (+ i 2)) (idx 0))
                           (if (and (< j len) (lir-inline-asm-digit? (string-ref template j)))
                               (scan-mod (+ j 1) (+ (* idx 10) (- (char->integer (string-ref template j)) 48)))
                               (if (< idx total-opnds)
                                   (loop j)
                                   (lir-report-error "Out-of-bounds modified %N operand reference in %inline-asm template (THREAT-838-3)" inst)))))
                        (else
                         (loop (+ i 2))))))))))))

(define (lir-verify-inline-asm-clauses-syntax clauses inst)
  (let loop ((cs clauses) (seen-keys '()))
    (if (null? cs)
        #t
        (let ((c (car cs)))
          (cond
            ((not (pair? c))
             (lir-report-error "%inline-asm clause must be a pair" inst))
            ((not (memq (car c) '(:outputs :inputs :clobbers :volatile?)))
             (lir-report-error "Unknown %inline-asm clause keyword" c))
            ((memq (car c) seen-keys)
             (lir-report-error "Duplicate %inline-asm clause keyword" c))
            ((eq? (car c) ':volatile?)
             (if (and (= (length c) 2) (boolean? (cadr c)))
                 (loop (cdr cs) (cons (car c) seen-keys))
                 (lir-report-error "%inline-asm :volatile? clause must be (:volatile? <bool>)" c)))
            (else
             (if (and (= (length c) 2) (list? (cadr c)))
                 (loop (cdr cs) (cons (car c) seen-keys))
                 (lir-report-error "%inline-asm list clause must be (:key (<entry> ...))" c))))))))

(define (lir-verify-inline-asm-outputs outs inst)
  (let loop ((os outs) (seen-regs '()) (names '()))
    (if (null? os)
        (cons seen-regs names)
        (let ((no (inline-asm-normalize-out-entry (car os))))
          (if (not no)
              (lir-report-error "%inline-asm output spec must be (<dst> <constraint>) or (<name> <constraint> <dst>)" (car os))
              (let ((name (car no))
                    (dst (cadr no))
                    (cstr (caddr no)))
                (cond
                  ((not (or (lir-valid-register? dst)
                            (and (symbol? dst) (not (lir-symbol-starts-with-percent? dst)))
                            (and (pair? dst) (eq? (car dst) '%stack)
                                 (pair? (cdr dst)) (integer? (cadr dst)))
                            (and (pair? dst) (eq? (car dst) '%mem) (lir-valid-operand? dst))))
                   (lir-report-error "%inline-asm output destination must be writable location or virtual register" (car os)))
                  ((eq? (inline-asm-normalize-reg-sym dst) '%rsp)
                   (lir-report-error "%inline-asm cannot write directly to stack pointer %rsp (THREAT-838-1)" (car os)))
                  (else
                   (let ((oc (inline-asm-parse-output-constraint cstr)))
                     (cond
                       ((not oc)
                        (lir-report-error "Invalid %inline-asm output constraint (THREAT-838-3)" (car os)))
                       ((and (eq? (car oc) '=reg) (eq? (cadr oc) '%rsp))
                        (lir-report-error "%inline-asm cannot constrain output to reserved %rsp (THREAT-838-1)" (car os)))
                       ((and (eq? (car oc) '=reg) (memq (cadr oc) seen-regs))
                        (lir-report-error "Duplicate fixed physical register in %inline-asm :outputs (THREAT-838-3)" (car os)))
                       (else
                        (let ((new-regs (if (eq? (car oc) '=reg) (cons (cadr oc) seen-regs) seen-regs))
                              (new-names (if (symbol? name) (cons name names) names)))
                          (loop (cdr os) new-regs new-names)))))))))))))

(define (lir-verify-inline-asm-inputs ins num-outs init-names inst)
  (let loop ((is ins) (seen-regs '()) (names init-names))
    (if (null? is)
        names
        (let ((ni (inline-asm-normalize-in-entry (car is))))
          (if (not ni)
              (lir-report-error "%inline-asm input spec must be (<src> <constraint>) or (<name> <constraint> <src>)" (car is))
              (let ((name (car ni))
                    (src (cadr ni))
                    (cstr (caddr ni)))
                (if (not (lir-valid-operand? src))
                    (lir-report-error "Invalid %inline-asm input operand" (car is))
                    (let ((ic (inline-asm-parse-input-constraint-ex cstr num-outs init-names)))
                      (cond
                        ((not ic)
                         (lir-report-error "Invalid or out-of-range %inline-asm input constraint (THREAT-838-3)" (car is)))
                        ((and (eq? (car ic) 'imm) (not (integer? src)))
                         (lir-report-error "%inline-asm immediate constraint ('i'/'n') requires integer operand" (car is)))
                        ((and (eq? (car ic) 'reg) (eq? (cadr ic) '%rsp) (not (memq src '(%sp %rsp))))
                         (lir-report-error "%inline-asm cannot bind non-%rsp value to %rsp (THREAT-838-1)" (car is)))
                        ((and (eq? (car ic) 'reg) (memq (cadr ic) seen-regs))
                         (lir-report-error "Duplicate fixed physical register in %inline-asm :inputs (THREAT-838-3)" (car is)))
                        (else
                         (let ((new-regs (if (eq? (car ic) 'reg) (cons (cadr ic) seen-regs) seen-regs))
                               (new-names (if (symbol? name) (cons name names) names)))
                           (loop (cdr is) new-regs new-names))))))))))))

(define (lir-verify-inline-asm-clobbers clobs inst)
  (let loop ((cs clobs))
    (if (null? cs)
        #t
        (let ((cp (inline-asm-parse-clobber (car cs))))
          (cond
            ((not cp)
             (lir-report-error "Invalid %inline-asm :clobbers entry (THREAT-838-3)" (car cs)))
            ((eq? cp '%rsp)
             (lir-report-error "%inline-asm cannot clobber stack pointer %rsp (THREAT-838-1)" (car cs)))
            (else
             (loop (cdr cs))))))))

(define (lir-verify-inline-asm inst)
  (cond
    ((not (and (pair? (cdr inst)) (string? (cadr inst))))
     (lir-report-error "%inline-asm requires a template string as first operand" inst))
    ((not (lir-verify-inline-asm-clauses-syntax (cddr inst) inst))
     #f)
    (else
     (let* ((parsed (inline-asm-extract-clauses inst))
            (template (car parsed))
            (outs (cadr parsed))
            (ins (caddr parsed))
            (clobs (cadddr parsed))
            (out-res (lir-verify-inline-asm-outputs outs inst)))
       (if (not out-res)
           #f
           (let ((all-names (lir-verify-inline-asm-inputs ins (length outs) (cdr out-res) inst)))
             (if (not all-names)
                 #f
                 (and (lir-verify-inline-asm-clobbers clobs inst)
                      (lir-verify-inline-asm-template
                       template (+ (length outs) (length ins)) all-names inst)))))))))

;;; -----------------------------------------------------------------------
;;; Instruction-Level Validation
;;; -----------------------------------------------------------------------
(define (lir-valid-inst? inst)
  (if (not (pair? inst))
      (lir-report-error "Instruction must be a non-empty pair" inst)
      (let ((op (car inst)))
        (cond
          ((not (lir-op-registered? op))
           (lir-report-error (string-append "Unknown Canonical LIR opcode: "
                                            (if (symbol? op) (symbol->string op) "?"))
                             inst))
          ((not (lir-op-arity-ok? inst))
           (lir-report-error (string-append "Instruction arity mismatch against define-lir-op for "
                                            (symbol->string op))
                             inst))
          (else
           (case op
          ;; Control Flow
          ((%label)
           (if (and (= (length inst) 2) (symbol? (cadr inst)))
               #t
               (lir-report-error "%label must have exactly 1 symbol operand" inst)))

          ((%block)
           (if (and (>= (length inst) 3)
                    (symbol? (cadr inst))
                    (list? (caddr inst)))
               (and (lir-sp-check-block-params (caddr inst))
                    (let b-loop ((body (cdddr inst)))
                      (if (null? body)
                          #t
                          (and (lir-valid-inst? (car body))
                               (b-loop (cdr body))))))
               (lir-report-error "%block must be (%block <label-sym> (<params>...) <insts>...)" inst)))

          ((%jump)
           (cond
             ((= (length inst) 2)
              (if (symbol? (cadr inst)) #t
                  (lir-report-error "%jump target must be a label symbol" inst)))
             ((= (length inst) 3)
              (if (and (symbol? (cadr inst)) (list? (caddr inst)))
                  (let a-loop ((as (caddr inst)))
                    (if (null? as) #t
                        (if (lir-atomic-operand? (car as))
                            (a-loop (cdr as))
                            (lir-report-error "%jump argument must be an atomic operand" (car as)))))
                  (lir-report-error "%jump format must be (%jump <lbl> (<args>...))" inst)))
             (else
              (lir-report-error "Invalid %jump arity" inst))))

          ((%jump-if-false)
           (cond
             ((= (length inst) 3)
              (if (and (lir-valid-register? (cadr inst)) (symbol? (caddr inst))) #t
                  (lir-report-error "%jump-if-false must have register and label symbol" inst)))
             ((= (length inst) 4)
              (if (and (lir-valid-register? (cadr inst))
                       (symbol? (caddr inst))
                       (list? (cadddr inst)))
                  (let a-loop ((as (cadddr inst)))
                    (if (null? as) #t
                        (if (lir-atomic-operand? (car as))
                            (a-loop (cdr as))
                            (lir-report-error "%jump-if-false argument must be atomic" (car as)))))
                  (lir-report-error "%jump-if-false format must be (%jump-if-false <reg> <lbl> (<args>...))" inst)))
             (else
              (lir-report-error "Invalid %jump-if-false arity" inst))))

          ((%jump-if)
           ;; Format: (%jump-if <reg> <then-lbl> (<then-args>...) <else-lbl> (<else-args>...))
           (if (and (= (length inst) 6)
                    (lir-valid-register? (cadr inst))
                    (symbol? (caddr inst))
                    (list? (cadddr inst))
                    (symbol? (car (cddddr inst)))
                    (list? (cadr (cddddr inst))))
               (and (let a-loop ((as (cadddr inst)))
                      (if (null? as) #t
                          (if (lir-atomic-operand? (car as))
                              (a-loop (cdr as))
                              (lir-report-error "%jump-if then-argument must be atomic" (car as)))))
                    (let b-loop ((as (cadr (cddddr inst))))
                      (if (null? as) #t
                          (if (lir-atomic-operand? (car as))
                              (b-loop (cdr as))
                              (lir-report-error "%jump-if else-argument must be atomic" (car as))))))
               (lir-report-error "%jump-if format must be (%jump-if <reg> <t_lbl> (<ta>...) <e_lbl> (<ea>...))" inst)))

          ((%jump-cond)
           (if (and (= (length inst) 3)
                    (or (symbol? (cadr inst)) (string? (cadr inst)))
                    (symbol? (caddr inst)))
               #t
               (lir-report-error "%jump-cond format must be (%jump-cond <cond-op> <lbl>)" inst)))

          ((%jump-if-zero)
           (if (and (= (length inst) 2) (symbol? (cadr inst)))
               #t
               (lir-report-error "%jump-if-zero format must be (%jump-if-zero <lbl>)" inst)))

          ((%direct-jump)
           (if (and (= (length inst) 2) (symbol? (cadr inst)))
               #t
               (lir-report-error "%direct-jump format must be (%direct-jump <lbl>)" inst)))

          ((%switch)
           ;; Format: (%switch <val> <def-lbl> (<def-args>...) ((<case-val> <case-lbl> (<case-args>...))...))
           ;; or:     (%switch <val> <def-lbl> ((<case-val> <case-lbl>)...))
           (cond
             ((= (length inst) 4)
              (if (and (lir-valid-operand? (cadr inst))
                       (symbol? (caddr inst))
                       (list? (cadddr inst)))
                  (let c-loop ((cs (cadddr inst)))
                    (if (null? cs) #t
                        (let ((c (car cs)))
                          (if (and (list? c) (= (length c) 2)
                                   (lir-valid-operand? (car c))
                                   (symbol? (cadr c)))
                              (c-loop (cdr cs))
                              (lir-report-error "Invalid switch case format in %switch" c)))))
                  (lir-report-error "Invalid 4-argument %switch format" inst)))
             ((= (length inst) 5)
              (if (and (lir-valid-operand? (cadr inst))
                       (symbol? (caddr inst))
                       (list? (cadddr inst))
                       (list? (car (cddddr inst))))
                  (and (let a-loop ((as (cadddr inst)))
                         (if (null? as) #t
                             (if (lir-atomic-operand? (car as))
                                 (a-loop (cdr as))
                                 (lir-report-error "%switch default argument must be atomic" (car as)))))
                       (let c-loop ((cs (car (cddddr inst))))
                         (if (null? cs) #t
                             (let ((c (car cs)))
                               (if (and (list? c) (= (length c) 3)
                                        (lir-valid-operand? (car c))
                                        (symbol? (cadr c))
                                        (list? (caddr c)))
                                   (let ca-loop ((cas (caddr c)))
                                     (if (null? cas)
                                         (c-loop (cdr cs))
                                         (if (lir-atomic-operand? (car cas))
                                             (ca-loop (cdr cas))
                                             (lir-report-error "%switch case argument must be atomic" (car cas)))))
                                   (lir-report-error "Invalid switch case with arguments format in %switch" c))))))
                  (lir-report-error "Invalid 5-argument %switch format" inst)))
             (else
              (lir-report-error "Invalid %switch arity" inst))))

          ((%indirect-br)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (list? (caddr inst)))
               (let iloop ((ls (caddr inst)))
                 (if (null? ls)
                     #t
                     (if (symbol? (car ls))
                         (iloop (cdr ls))
                         (lir-report-error "%indirect-br target list must contain label symbols" (car ls)))))
               (lir-report-error "%indirect-br format must be (%indirect-br <target> (<lbl> ...))" inst)))

          ((%return)
           (if (or (= (length inst) 1)
                   (and (= (length inst) 2) (lir-valid-operand? (cadr inst))))
               #t
               (lir-report-error "Invalid %return instruction format" inst)))

          ;; Calls & ABI
          ((%c-call %call-foreign)
           (let ((len (length inst)))
             (if (or (and (= len 3)
                          (or (symbol? (cadr inst)) (string? (cadr inst)))
                          (integer? (caddr inst)))
                     (and (or (= len 4) (= len 5))
                          (or (symbol? (cadr inst)) (string? (cadr inst)))
                          (integer? (caddr inst))
                          (or (integer? (cadddr inst)) (not (cadddr inst)))
                          (or (= len 4)
                              (let ((ai (list-ref inst 4)))
                                (or (and (integer? ai) (>= ai 0) (<= ai 511) (<= (modulo ai 16) 6) (<= (quotient ai 32) 8))
                                    (and (pair? ai) (eq? (car ai) 'cb-sync) (or (symbol? (cdr ai)) (string? (cdr ai)))))))))
                 #t
                 (lir-report-error "%c-call / %call-foreign format must be (%c-call <fn-name> <shift> [<al-val> [<abi-info>]])" inst))))

          ((%call-indirect)
           (let ((len (length inst)))
             (if (or (and (= len 3)
                          (lir-valid-register? (cadr inst))
                          (integer? (caddr inst)))
                     (and (or (= len 4) (= len 5))
                          (lir-valid-register? (cadr inst))
                          (integer? (caddr inst))
                          (or (integer? (cadddr inst)) (not (cadddr inst)))
                          (or (= len 4)
                              (let ((ai (list-ref inst 4)))
                                (and (integer? ai) (>= ai 0) (<= ai 511) (<= (modulo ai 16) 6) (<= (quotient ai 32) 8))))))
                 #t
                 (lir-report-error "%call-indirect format must be (%call-indirect <reg> <shift> [<al-val> [<abi-info>]])" inst))))

          ((%call-closure)
           (if (or (and (= (length inst) 2) (integer? (cadr inst)))
                   (and (= (length inst) 3) (integer? (cadr inst))
                        (or (symbol? (caddr inst)) (string? (caddr inst)) (not (caddr inst)))))
               #t
               (lir-report-error "%call-closure format must be (%call-closure <shift> [<safepoint>])" inst)))

          ((%direct-call)
           (let ((len (length inst)))
             (if (or (and (= len 3) (or (symbol? (cadr inst)) (string? (cadr inst))) (integer? (caddr inst)))
                     (and (or (= len 4) (= len 5))
                          (or (symbol? (cadr inst)) (string? (cadr inst)))
                          (integer? (caddr inst))
                          (or (symbol? (cadddr inst)) (string? (cadddr inst)) (not (cadddr inst)))
                          (or (= len 4)
                              (let ((ai (list-ref inst 4)))
                                (and (integer? ai) (>= ai 0) (<= ai 511) (<= (modulo ai 16) 6) (<= (quotient ai 32) 8))))))
                 #t
                 (lir-report-error "%direct-call format must be (%direct-call <lbl> <shift> [<safepoint> [<abi-info>]])" inst))))

          ((%dispatch-consumer)
           (if (and (= (length inst) 4)
                    (integer? (cadr inst))
                    (integer? (caddr inst))
                    (integer? (cadddr inst)))
               #t
               (lir-report-error "%dispatch-consumer format must be (%dispatch-consumer <c-si> <a-si> <shift>)" inst)))

          ;; Memory & Data Transfer
          ((%mov)
           (if (and (= (length inst) 3)
                    (lir-valid-lvalue? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error "%mov format must be (%mov <dst> <src>)" inst)))

          ((%load)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-offset? (cadddr inst)))
               #t
               (lir-report-error "%load format must be (%load <dst-reg> <base-reg> <offset>)" inst)))

          ((%store)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (lir-valid-offset? (caddr inst))
                    (lir-valid-operand? (cadddr inst)))
               #t
               (lir-report-error "%store format must be (%store <base-reg> <offset> <src>)" inst)))

          ((%load-byte-zx)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-offset? (cadddr inst)))
               #t
               (lir-report-error "%load-byte-zx format must be (%load-byte-zx <dst> <base> <offset>)" inst)))

          ((%store-byte)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (lir-valid-offset? (caddr inst))
                    (or (lir-valid-register? (cadddr inst)) (integer? (cadddr inst))))
               #t
               (lir-report-error "%store-byte format must be (%store-byte <base> <offset> <src>)" inst)))

          ((%push)
           (if (and (= (length inst) 2) (lir-valid-register? (cadr inst)))
               #t
               (lir-report-error "%push format must be (%push <reg>)" inst)))

          ((%pop)
           (if (and (= (length inst) 2) (lir-valid-register? (cadr inst)))
               #t
               (lir-report-error "%pop format must be (%pop <reg>)" inst)))

          ((%code-ref)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (or (symbol? (caddr inst)) (string? (caddr inst))))
               #t
               (lir-report-error "%code-ref format must be (%code-ref <dst> <lbl>)" inst)))

          ((%str-ref)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (or (symbol? (caddr inst)) (string? (caddr inst))))
               #t
               (lir-report-error "%str-ref format must be (%str-ref <dst> <lbl>)" inst)))

          ((%global-ref)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (symbol? (caddr inst)))
               #t
               (lir-report-error "%global-ref format must be (%global-ref <reg> <var-sym>)" inst)))

          ((%global-addr)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (symbol? (caddr inst)))
               #t
               (lir-report-error "%global-addr format must be (%global-addr <reg> <var-sym>)" inst)))

          ((%c-tls-addr)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (symbol? (caddr inst)))
               #t
               (lir-report-error "%c-tls-addr format must be (%c-tls-addr <reg> <var-sym>)" inst)))

          ((%blockaddr)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (symbol? (caddr inst)))
               #t
               (lir-report-error "%blockaddr format must be (%blockaddr <reg> <lbl>)" inst)))

          ((%global-set!)
           (if (and (= (length inst) 3)
                    (symbol? (cadr inst))
                    (lir-valid-register? (caddr inst)))
               #t
               (lir-report-error "%global-set! format must be (%global-set! <var-sym> <reg>)" inst)))

          ;; Arithmetic / Logic / Primitives
          ((%add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor %cmp %raw-cmp)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " must have exactly 2 valid operands") inst)))

          ((%neg %inc %not)
           (if (and (= (length inst) 2) (lir-valid-operand? (cadr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " must have 1 operand") inst)))

          ((%shl %sar)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (or (integer? (caddr inst)) (memq (caddr inst) '(%arg3 %rcx))))
               #t
               (lir-report-error (string-append (symbol->string op) " shift count must be an integer or %arg3/%rcx") inst)))

          ((%shr)
           (cond
             ((and (= (length inst) 3)
                   (lir-valid-operand? (cadr inst))
                   (not (lir-float-register? (cadr inst)))
                   (or (integer? (caddr inst)) (memq (caddr inst) '(%arg3 %rcx))))
              #t)
             ((and (= (length inst) 4)
                   (lir-valid-register? (cadr inst))
                   (not (lir-float-register? (cadr inst)))
                   (lir-valid-operand? (caddr inst))
                   (not (lir-float-register? (caddr inst)))
                   (or (integer? (cadddr inst)) (memq (cadddr inst) '(%arg3 %rcx))))
              #t)
             ((or (lir-float-register? (cadr inst))
                  (and (= (length inst) 4) (lir-float-register? (caddr inst))))
              (lir-report-error "%shr operands cannot be float registers (CWE-843 defense)" inst))
             (else
              (lir-report-error "%shr format must be (%shr <opnd> <count>) or (%shr <dst-reg> <src-opnd> <count>)" inst))))

          ((%cqo %raise %memory-fence %safepoint-poll)
           (if (= (length inst) 1)
               #t
               (lir-report-error (string-append (symbol->string op) " takes zero operands") inst)))

          ((%syscall %osal-io-open %osal-io-read %osal-io-write %osal-io-close
            %osal-clock-mono-ns
            %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
            %osal-poll-create %osal-poll-ctl %osal-poll-wait
            %osal-mmap %osal-munmap)
           (if (or (= (length inst) 1)
                   (and (= (length inst) 2) (integer? (cadr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op) or (op <si>)") inst)))

          ((%atomic-cas!)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-register? (cadddr inst)))
               #t
               (lir-report-error "%atomic-cas! format must be (%atomic-cas! <dst-reg> <box-reg> <new-reg>)" inst)))

          ((%c-atomic-load)
           (if (and (= (length inst) 4)
                    (memq (cadr inst) '(u8 u16 u32 u64))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst))))
               #t
               (lir-report-error "%c-atomic-load format must be (%c-atomic-load <u8|u16|u32|u64> <dst-reg> <ptr-reg>)" inst)))

          ((%c-atomic-store)
           (if (and (= (length inst) 5)
                    (memq (cadr inst) '(u8 u16 u32 u64))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst)))
                    (integer? (list-ref inst 4)))
               #t
               (lir-report-error "%c-atomic-store format must be (%c-atomic-store <u8|u16|u32|u64> <ptr-reg> <val-reg> <order>)" inst)))

          ((%c-atomic-xchg)
           (if (and (= (length inst) 5)
                    (memq (cadr inst) '(u8 u16 u32 u64))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst)))
                    (lir-valid-register? (list-ref inst 4))
                    (not (lir-float-register? (list-ref inst 4))))
               #t
               (lir-report-error "%c-atomic-xchg format must be (%c-atomic-xchg <u8|u16|u32|u64> <dst-reg> <ptr-reg> <val-reg>)" inst)))

          ((%c-atomic-cmpxchg)
           (if (and (= (length inst) 6)
                    (memq (cadr inst) '(u8 u16 u32 u64))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst)))
                    (lir-valid-register? (list-ref inst 4))
                    (not (lir-float-register? (list-ref inst 4)))
                    (lir-valid-register? (list-ref inst 5))
                    (not (lir-float-register? (list-ref inst 5))))
               #t
               (lir-report-error "%c-atomic-cmpxchg format must be (%c-atomic-cmpxchg <u8|u16|u32|u64> <dst-reg> <ptr-reg> <exp-ptr-reg> <desired-reg>)" inst)))

          ((%c-atomic-fetch-op)
           (if (and (= (length inst) 6)
                    (memq (cadr inst) '(add sub or and xor))
                    (memq (caddr inst) '(u8 u16 u32 u64))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst)))
                    (lir-valid-register? (list-ref inst 4))
                    (not (lir-float-register? (list-ref inst 4)))
                    (lir-valid-register? (list-ref inst 5))
                    (not (lir-float-register? (list-ref inst 5))))
               #t
               (lir-report-error "%c-atomic-fetch-op format must be (%c-atomic-fetch-op <add|sub|or|and|xor> <u8|u16|u32|u64> <dst-reg> <ptr-reg> <val-reg>)" inst)))

          ((%c-alloca)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst))))
               #t
               (lir-report-error "%c-alloca format must be (%c-alloca <dst-reg> <size-reg>)" inst)))

          ((%c-sp-adjust)
           (if (and (= (length inst) 2)
                    (integer? (cadr inst)))
               #t
               (lir-report-error "%c-sp-adjust format must be (%c-sp-adjust <int-delta>)" inst)))

          ((%c-bitop)
           (if (and (= (length inst) 4)
                    (memq (cadr inst) '(clz32 clz64 ctz32 ctz64 popcnt32 popcnt64 bswap16 bswap32 bswap64))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-operand? (cadddr inst)))
               #t
               (lir-report-error "%c-bitop format must be (%c-bitop <opkind> <dst-reg> <src-opnd>)" inst)))

          ((%c-unreachable)
           (if (= (length inst) 1)
               #t
               (lir-report-error "%c-unreachable takes no operands" inst)))

          ((%inline-asm)
           (lir-verify-inline-asm inst))

          ((%idiv)
           (if (and (= (length inst) 2) (lir-valid-operand? (cadr inst)))
               #t
               (lir-report-error "%idiv takes 1 operand" inst)))

          ((%udiv %urem)
           (cond
             ((and (= (length inst) 2)
                   (lir-valid-operand? (cadr inst))
                   (not (lir-float-register? (cadr inst))))
              #t)
             ((and (= (length inst) 4)
                   (lir-valid-register? (cadr inst))
                   (not (lir-float-register? (cadr inst)))
                   (lir-valid-operand? (caddr inst))
                   (not (lir-float-register? (caddr inst)))
                   (lir-valid-operand? (cadddr inst))
                   (not (lir-float-register? (cadddr inst))))
              #t)
             ((or (and (>= (length inst) 2) (lir-float-register? (cadr inst)))
                  (and (>= (length inst) 3) (lir-float-register? (caddr inst)))
                  (and (>= (length inst) 4) (lir-float-register? (cadddr inst))))
              (lir-report-error (string-append (symbol->string op) " operands must be integer operands (CWE-843 defense)") inst))
             (else
              (lir-report-error (string-append (symbol->string op) " format must be (op <src>) or (op <dst> <src1> <src2>)") inst))))

          ((%add-overflow %sub-overflow %mul-overflow)
           (if (not (= (length inst) 5))
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-val> <dst-flag> <src1> <src2>)") inst)
               (let ((dst-val (cadr inst))
                     (dst-flag (caddr inst))
                     (src1 (cadddr inst))
                     (src2 (car (cddddr inst))))
                 (cond
                   ((or (lir-float-register? dst-val) (lir-float-register? dst-flag)
                        (lir-float-register? src1) (lir-float-register? src2))
                    (lir-report-error (string-append (symbol->string op) " operands must be general-purpose integer registers/operands (CWE-843 defense)") inst))
                   ((not (lir-valid-register? dst-val))
                    (lir-report-error (string-append (symbol->string op) " dst-val must be a valid general-purpose register") inst))
                   ((not (lir-valid-register? dst-flag))
                    (lir-report-error (string-append (symbol->string op) " dst-flag must be a valid general-purpose register") inst))
                   ((equal? dst-val dst-flag)
                    (lir-report-error (string-append (symbol->string op) " dst-val and dst-flag registers must be distinct (non-destructive flag output)") inst))
                   ((not (lir-valid-operand? src1))
                    (lir-report-error (string-append (symbol->string op) " src1 must be a valid operand") inst))
                   ((not (lir-valid-operand? src2))
                    (lir-report-error (string-append (symbol->string op) " src2 must be a valid operand") inst))
                   (else #t)))))

          ((%setb %setbe %seta %setae)
           (cond
             ((and (= (length inst) 2)
                   (lir-valid-register? (cadr inst))
                   (not (lir-float-register? (cadr inst))))
              #t)
             ((and (= (length inst) 4)
                   (lir-valid-register? (cadr inst))
                   (not (lir-float-register? (cadr inst)))
                   (lir-valid-operand? (caddr inst))
                   (not (lir-float-register? (caddr inst)))
                   (lir-valid-operand? (cadddr inst))
                   (not (lir-float-register? (cadddr inst))))
              #t)
             ((or (and (>= (length inst) 2) (lir-float-register? (cadr inst)))
                  (and (>= (length inst) 3) (lir-float-register? (caddr inst)))
                  (and (>= (length inst) 4) (lir-float-register? (cadddr inst))))
              (lir-report-error (string-append (symbol->string op) " operands must be general-purpose registers/operands (CWE-843 defense)") inst))
             (else
              (lir-report-error (string-append (symbol->string op) " format must be (op <dst-reg>) or (op <dst-reg> <src1> <src2>)") inst))))

          ((%set-boolean)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (or (symbol? (caddr inst)) (string? (caddr inst))))
               #t
               (lir-report-error "%set-boolean format must be (%set-boolean <dst> <cc>)" inst)))

          ((%box-fixnum %unbox-fixnum)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst> <src>)") inst)))

          ;; Typed Machine LIR: Memory & Conversions (Issue #826)
          ((%load-typed)
           (if (and (= (length inst) 5)
                    (lir-machine-type? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-register? (cadddr inst))
                    (lir-valid-offset? (car (cddddr inst))))
               (if (and (memq (cadr inst) '(f32 f64))
                        (not (lir-float-register? (caddr inst))))
                   (lir-report-error "%load-typed float type requires float destination register" inst)
                   #t)
               (lir-report-error "%load-typed format must be (%load-typed <mty> <dst-reg> <base-reg> <offset>)" inst)))

          ((%store-typed)
           (if (and (= (length inst) 5)
                    (lir-machine-type? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-offset? (cadddr inst))
                    (lir-valid-operand? (car (cddddr inst))))
               (if (and (memq (cadr inst) '(f32 f64))
                        (not (lir-float-operand? (car (cddddr inst)))))
                   (lir-report-error "%store-typed float type requires float source operand" inst)
                   #t)
               (lir-report-error "%store-typed format must be (%store-typed <mty> <base-reg> <offset> <src-opnd>)" inst)))

          ((%fmov)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-float-operand? (caddr inst)))
               #t
               (lir-report-error "%fmov format must be (%fmov <dst-freg> <src-fopnd>)" inst)))

          ((%fadd %fsub %fmul %fdiv %fcmp)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-float-operand? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " operands must be floating-point registers/operands (CWE-843 defense)") inst)))

          ((%box-flonum %unbox-flonum)
           (if (and (= (length inst) 3)
                    (lir-valid-operand? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst> <src>)") inst)))

          ((%fneg)
           (if (and (= (length inst) 4)
                    (memq (cadr inst) '(f32 f64))
                    (lir-float-register? (caddr inst))
                    (lir-float-operand? (cadddr inst)))
               #t
               (lir-report-error "%fneg format must be (%fneg <f32|f64> <dst-freg> <src-fopnd>)" inst)))

          ((%fpext)
           (if (and (= (length inst) 4)
                    (eq? (cadr inst) 'f64)
                    (lir-float-register? (caddr inst))
                    (lir-float-operand? (cadddr inst)))
               #t
               (lir-report-error "%fpext format must be (%fpext f64 <dst-freg> <src-fopnd>)" inst)))

          ((%fptrunc)
           (if (and (= (length inst) 4)
                    (eq? (cadr inst) 'f32)
                    (lir-float-register? (caddr inst))
                    (lir-float-operand? (cadddr inst)))
               #t
               (lir-report-error "%fptrunc format must be (%fptrunc f32 <dst-freg> <src-fopnd>)" inst)))

          ((%sitofp)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error "%sitofp format must be (%sitofp <dst-freg> <src-gpr>)" inst)))

          ((%uitofp)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-valid-operand? (caddr inst))
                    (not (lir-float-register? (caddr inst))))
               #t
               (lir-report-error "%uitofp format must be (%uitofp <dst-freg> <src-gpr>)" inst)))

          ((%fptosi)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-float-operand? (caddr inst)))
               #t
               (lir-report-error "%fptosi format must be (%fptosi <dst-gpr> <src-freg>)" inst)))

          ((%fptoui)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-float-operand? (caddr inst)))
               #t
               (lir-report-error "%fptoui format must be (%fptoui <dst-gpr> <src-freg>)" inst)))

          ((%fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-float-register? (caddr inst))
                    (lir-float-operand? (cadddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-gpr> <lhs-freg> <rhs-fopnd>)") inst)))

          ((%trunc %zext %sext)
           (if (and (= (length inst) 4)
                    (lir-machine-type? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (lir-valid-operand? (cadddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <mty> <dst> <src>)") inst)))

          ;; Runtime / GC / CC / Values
          ((%alloc)
           (if (and (or (= (length inst) 4) (= (length inst) 5))
                    (lir-valid-operand? (cadr inst))
                    (integer? (caddr inst))
                    (integer? (cadddr inst)))
               #t
               (lir-report-error "%alloc format must be (%alloc <dst> <bytes> <tag> [<si>])" inst)))

          ((%alloc-stack)
           (if (and (= (length inst) 4)
                    (lir-valid-operand? (cadr inst))
                    (integer? (caddr inst))
                    (integer? (cadddr inst)))
               #t
               (lir-report-error "%alloc-stack format must be (%alloc-stack <dst> <offset> <tag>)" inst)))

          ((%capture-cc)
           (if (and (= (length inst) 3)
                    (symbol? (cadr inst))
                    (integer? (caddr inst)))
               #t
               (lir-report-error "%capture-cc format must be (%capture-cc <ret-lbl> <k-si>)" inst)))

          ((%push-handler)
           (if (and (= (length inst) 4)
                    (symbol? (cadr inst))
                    (integer? (caddr inst))
                    (integer? (cadddr inst)))
               #t
               (lir-report-error "%push-handler format must be (%push-handler <catch-lbl> <f-si> <h-si>)" inst)))

          ((%pop-handler)
           (if (and (= (length inst) 2) (integer? (cadr inst)))
               #t
               (lir-report-error "%pop-handler format must be (%pop-handler <f-si>)" inst)))

          ((%set-values-count)
           (if (and (= (length inst) 2) (integer? (cadr inst)))
               #t
               (lir-report-error "%set-values-count takes 1 integer operand" inst)))

          ((%store-values-buf)
           (if (and (= (length inst) 3) (integer? (cadr inst)) (integer? (caddr inst)))
               #t
               (lir-report-error "%store-values-buf takes base-si and count integers" inst)))

          ((%bitcast-f64-to-i64)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (lir-float-register? (caddr inst)))
               #t
               (lir-report-error "%bitcast-f64-to-i64 format must be (%bitcast-f64-to-i64 <dst-gpr> <src-freg>)" inst)))

          ((%bitcast-i64-to-f64)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-valid-operand? (caddr inst)))
               #t
               (lir-report-error "%bitcast-i64-to-f64 format must be (%bitcast-i64-to-f64 <dst-freg> <src-gpr>)" inst)))

          ((%f80-from-f64 %f80-from-f32)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-float-register? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-ptr-gpr> <src-freg>)") inst)))

          ((%f80-to-f64 %f80-to-f32)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-freg> <src-ptr-gpr>)") inst)))

          ((%f80-from-i64 %f80-from-u64 %f80-to-i64 %f80-to-u64 %f80-neg)
           (if (and (= (length inst) 3)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <gpr1> <gpr2>)") inst)))

          ((%f80-add %f80-sub %f80-mul %f80-div)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-ptr-gpr> <lhs-ptr-gpr> <rhs-ptr-gpr>)") inst)))

          ((%f80-cmp)
           (if (and (= (length inst) 5)
                    (memq (cadr inst) '(oeq une olt ole ogt oge))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-register? (cadddr inst))
                    (not (lir-float-register? (cadddr inst)))
                    (lir-valid-register? (list-ref inst 4))
                    (not (lir-float-register? (list-ref inst 4))))
               #t
               (lir-report-error "%f80-cmp format must be (%f80-cmp <oeq|une|olt|ole|ogt|oge> <dst-gpr> <lhs-ptr-gpr> <rhs-ptr-gpr>)" inst)))

          ((%f80-ret-load %f80-ret-store)
           (if (and (= (length inst) 2)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <ptr-gpr>)") inst)))

          ((%vload-128)
           (if (and (= (length inst) 4)
                    (lir-float-register? (cadr inst))
                    (lir-valid-register? (caddr inst))
                    (not (lir-float-register? (caddr inst)))
                    (lir-valid-offset? (cadddr inst)))
               #t
               (lir-report-error "%vload-128 format must be (%vload-128 <dst-freg> <base-gpr> <offset>)" inst)))

          ((%vstore-128)
           (if (and (= (length inst) 4)
                    (lir-valid-register? (cadr inst))
                    (not (lir-float-register? (cadr inst)))
                    (lir-valid-offset? (caddr inst))
                    (lir-float-register? (cadddr inst)))
               #t
               (lir-report-error "%vstore-128 format must be (%vstore-128 <base-gpr> <offset> <src-freg>)" inst)))

          ((%vmov-128 %vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
            %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
            %vxor-128 %vand-128 %vor-128)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-float-register? (caddr inst)))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-freg> <src-freg>)") inst)))

          ((%vpack-f64x2)
           (if (and (= (length inst) 4)
                    (lir-float-register? (cadr inst))
                    (lir-float-register? (caddr inst))
                    (lir-float-register? (cadddr inst)))
               #t
               (lir-report-error "%vpack-f64x2 format must be (%vpack-f64x2 <dst-freg> <lo-freg> <hi-freg>)" inst)))

          ((%vextract-f64x2)
           (if (and (= (length inst) 4)
                    (lir-float-register? (cadr inst))
                    (lir-float-register? (caddr inst))
                    (integer? (cadddr inst))
                    (or (= (cadddr inst) 0) (= (cadddr inst) 1)))
               #t
               (lir-report-error "%vextract-f64x2 format must be (%vextract-f64x2 <dst-freg> <src-freg> <0|1>)" inst)))

          ((%vsplat-i32x4 %vsplat-i64x2)
           (if (and (= (length inst) 3)
                    (lir-float-register? (cadr inst))
                    (lir-valid-operand? (caddr inst))
                    (not (lir-float-register? (caddr inst))))
               #t
               (lir-report-error (string-append (symbol->string op) " format must be (op <dst-freg> <src-gpr>)") inst)))

          ((%loc)
           (if (and (= (length inst) 4)
                    (integer? (cadr inst))
                    (integer? (caddr inst))
                    (integer? (cadddr inst)))
               #t
               (lir-report-error "%loc format must be (%loc <file-id> <line> <col>)" inst)))

          (else
           (lir-report-error (string-append "Unknown Canonical LIR opcode: "
                                            (if (symbol? op) (symbol->string op) "?"))
                             inst))))))))

;;; -----------------------------------------------------------------------
;;; Lightweight Symbol Hash Set & Hash Table for O(1) Fast CFG Verification
;;; -----------------------------------------------------------------------
;;; NOTE (self-hosting constraints): this file is compiled by the proteus
;;; compiler itself during bootstrap, so it must avoid variadic parameter
;;; lists, internal defines, `max`, and the 2-argument form of `make-vector`.
(define (lir-max2 a b) (if (> a b) a b))

(define (lir-symbol-hash-str str)
  (let ((len (string-length str)))
    (let loop ((i 0) (h 5381))
      (if (= i len)
          (modulo h 16777213)
          (let ((c (char->integer (string-ref str i))))
            (loop (+ i 1)
                  (modulo (+ (* h 33) c) 16777213)))))))

(define (lir-make-bucket-vector size)
  (let* ((n (lir-max2 16 size))
         (v (make-vector n)))
    (let loop ((i 0))
      (if (= i n)
          v
          (begin
            (vector-set! v i '())
            (loop (+ i 1)))))))

(define (make-symbol-hash-set size)
  (lir-make-bucket-vector size))

(define (symbol-hash-bucket-index sym size)
  (let ((str (if (symbol? sym) (symbol->string sym) "")))
    (modulo (lir-symbol-hash-str str) size)))

(define (symbol-hash-set-add! set sym)
  (let* ((idx (symbol-hash-bucket-index sym (vector-length set)))
         (bucket (vector-ref set idx)))
    (if (memq sym bucket)
        #f
        (begin
          (vector-set! set idx (cons sym bucket))
          #t))))

(define (symbol-hash-set-contains? set sym)
  (let* ((idx (symbol-hash-bucket-index sym (vector-length set)))
         (bucket (vector-ref set idx)))
    (if (memq sym bucket) #t #f)))

(define (make-symbol-hash-table size)
  (lir-make-bucket-vector size))

(define (symbol-hash-table-put! tbl sym val)
  (let* ((idx (symbol-hash-bucket-index sym (vector-length tbl)))
         (bucket (vector-ref tbl idx))
         (entry (assq sym bucket)))
    (if entry
        (set-cdr! entry val)
        (vector-set! tbl idx (cons (cons sym val) bucket)))))

(define (symbol-hash-table-ref tbl sym default)
  (let* ((idx (symbol-hash-bucket-index sym (vector-length tbl)))
         (bucket (vector-ref tbl idx))
         (entry (assq sym bucket)))
    (if entry (cdr entry) default)))

;;; -----------------------------------------------------------------------
;;; Single-Pass Instruction Verification and CFG Target Resolution (O(N))
;;; -----------------------------------------------------------------------
;;; state = (label-set block-arity-tbl pending-jumps-cell fn-name)

(define (lir-sp-push-jump! pending entry)
  (set-car! pending (cons entry (car pending))))

(define (lir-sp-queue-jump! inst pending)
  (case (car inst)
    ((%jump)
     (let ((args (if (pair? (cddr inst)) (caddr inst) '())))
       (lir-sp-push-jump! pending (list '%jump (cadr inst) (length args) inst))))
    ((%jump-if-false)
     (let ((args (if (pair? (cdddr inst)) (cadddr inst) '())))
       (lir-sp-push-jump! pending (list '%jump-if-false (caddr inst)
                                        (if (pair? args) (length args) #f) inst))))
    ((%jump-if)
     (let ((then-args (cadddr inst))
           (else-args (cadr (cddddr inst))))
       (lir-sp-push-jump! pending (list '%jump-if (caddr inst)
                                        (if (pair? then-args) (length then-args) #f)
                                        inst
                                        (car (cddddr inst))
                                        (if (pair? else-args) (length else-args) #f)))))
    ((%jump-cond)
     (lir-sp-push-jump! pending (list '%jump-cond (caddr inst) #f inst)))
    ((%jump-if-zero)
     (lir-sp-push-jump! pending (list '%jump-if-zero (cadr inst) #f inst)))
    ((%direct-jump)
     (lir-sp-push-jump! pending (list '%direct-jump (cadr inst) #f inst)))
    ((%switch)
     (let* ((def-lbl (caddr inst))
            (def-args (if (and (= (length inst) 5) (list? (cadddr inst))) (cadddr inst) '()))
            (cases (if (= (length inst) 5) (car (cddddr inst)) (cadddr inst))))
       (lir-sp-push-jump! pending (list '%jump def-lbl (if (list? def-args) (length def-args) #f) inst))
       (for-each
        (lambda (c)
          (let ((c-lbl (cadr c))
                (c-args (if (and (= (length c) 3) (list? (caddr c))) (caddr c) '())))
            (lir-sp-push-jump! pending (list '%jump c-lbl (if (list? c-args) (length c-args) #f) inst))))
        cases)))
    (else #t)))

(define (lir-valid-block-param? p)
  (or (symbol? p)
      (lir-valid-register? p)
      (and (pair? p)
           (eq? (car p) '%stack)
           (pair? (cdr p))
           (integer? (cadr p))
           (null? (cddr p)))))

(define (lir-sp-check-block-params params)
  (let p-loop ((ps params) (seen '()))
    (if (null? ps)
        #t
        (let ((p (car ps)))
          (cond
            ((not (lir-valid-block-param? p))
             (lir-report-error "%block parameter must be a symbol, (%reg <mty> <sym>), or (%stack <offset>)" p))
            ((or (memq p '(%sp %rsp rsp sp))
                 (and (pair? p) (eq? (car p) '%reg) (pair? (cdr p))
                      (memq (if (pair? (cddr p)) (caddr p) (cadr p)) '(%sp %rsp rsp sp))))
             (lir-report-error "%block parameter cannot be stack pointer %sp/%rsp" p))
            ((let dup? ((ss seen))
               (and (pair? ss) (or (equal? p (car ss)) (dup? (cdr ss)))))
             (lir-report-error "Duplicate %block parameter" p))
            (else
             (p-loop (cdr ps) (cons p seen))))))))

;; Step 1: single traversal validating syntax, collecting labels & arities,
;; and queuing jump targets for post-pass resolution.
(define (lir-sp-scan insts label-set arity-tbl pending fn-name)
  (if (null? insts)
      #t
      (let ((inst (car insts)))
        (cond
          ((not (pair? inst))
           (lir-report-error "Instruction must be a non-empty pair" inst))
          ((eq? (car inst) '%label)
           (cond
             ((not (and (= (length inst) 2) (symbol? (cadr inst))))
              (lir-report-error "%label must have exactly 1 symbol operand" inst))
             ((not (symbol-hash-set-add! label-set (cadr inst)))
              (lir-report-error "Duplicate label definition within function" (cadr inst)))
             (else
              (lir-sp-scan (cdr insts) label-set arity-tbl pending fn-name))))
          ((eq? (car inst) '%block)
           (cond
             ((not (and (>= (length inst) 3) (symbol? (cadr inst)) (list? (caddr inst))))
              (lir-report-error "%block must be (%block <label-sym> (<param-syms>...) <insts>...)" inst))
             ((not (symbol-hash-set-add! label-set (cadr inst)))
              (lir-report-error "Duplicate block label definition within function" (cadr inst)))
             ((not (lir-sp-check-block-params (caddr inst))) #f)
             (else
              (let ((lbl (cadr inst)))
                (symbol-hash-table-put! arity-tbl lbl (length (caddr inst)))
                (and (with-verifier-context
                      (list (cons 'phase 'canonical-lir) (cons 'function fn-name) (cons 'block lbl))
                      (lambda () (lir-sp-scan (cdddr inst) label-set arity-tbl pending fn-name)))
                     (lir-sp-scan (cdr insts) label-set arity-tbl pending fn-name))))))
          ((not (lir-valid-inst? inst)) #f)
          (else
           (lir-sp-queue-jump! inst pending)
           (lir-sp-scan (cdr insts) label-set arity-tbl pending fn-name))))))

(define (lir-sp-target-known? target label-set known-fn-set)
  (or (lir-valid-register? target)
      (symbol-hash-set-contains? label-set target)
      (symbol-hash-set-contains? known-fn-set target)))

(define (lir-sp-arity-mismatch? target argc arity-tbl)
  (and argc
       (let ((expected (symbol-hash-table-ref arity-tbl target #f)))
         (and expected (not (= argc expected))))))

;; Step 2: post-pass target resolution in O(1) per jump.
(define (lir-sp-resolve jumps label-set known-fn-set arity-tbl)
  (if (null? jumps)
      #t
      (let* ((j (car jumps))
             (kind (car j))
             (target (cadr j))
             (argc (caddr j))
             (inst (cadddr j)))
        (cond
          ((not (lir-sp-target-known? target label-set known-fn-set))
           (cond
             ((eq? kind '%jump)
              (lir-report-error "Undefined jump target label" target))
             ((eq? kind '%jump-if-false)
              (lir-report-error "Undefined jump target in %jump-if-false" target))
             ((eq? kind '%jump-if)
              (lir-report-error "Undefined then-target in %jump-if" target))
             (else
              (lir-report-error "Undefined jump condition target" target))))
          ((lir-sp-arity-mismatch? target argc arity-tbl)
           (cond
             ((eq? kind '%jump-if-false)
              (lir-report-error "%jump-if-false argument count mismatch with %block" inst))
             ((eq? kind '%jump-if)
              (lir-report-error "%jump-if then-argument count mismatch with %block" inst))
             (else
              (lir-report-error "Jump argument count does not match %block parameter count" inst))))
          ((eq? kind '%jump-if)
           (let ((else-target (car (cddddr j)))
                 (else-argc (cadr (cddddr j))))
             (cond
               ((not (lir-sp-target-known? else-target label-set known-fn-set))
                (lir-report-error "Undefined else-target in %jump-if" else-target))
               ((lir-sp-arity-mismatch? else-target else-argc arity-tbl)
                (lir-report-error "%jump-if else-argument count mismatch with %block" inst))
               (else
                (lir-sp-resolve (cdr jumps) label-set known-fn-set arity-tbl)))))
          (else
           (lir-sp-resolve (cdr jumps) label-set known-fn-set arity-tbl))))))

(define (lir-verify-insts-single-pass insts known-fn-set fn-name)
  (let ((label-set (make-symbol-hash-set 128))
        (arity-tbl (make-symbol-hash-table 128))
        (pending (cons '() '())))
    (and (lir-sp-scan insts label-set arity-tbl pending fn-name)
         (lir-sp-resolve (reverse (car pending)) label-set known-fn-set arity-tbl))))

;;; Backward-compatibility wrappers for tests and legacy callers
(define (lir-collect-labels-and-params insts)
  (let loop ((is insts) (labels '()) (block-params '()))
    (if (null? is)
        (cons labels block-params)
        (let ((inst (car is)))
          (cond
            ((and (pair? inst) (eq? (car inst) '%label))
             (let ((lbl (cadr inst)))
               (if (memq lbl labels)
                   (begin
                     (lir-report-error "Duplicate label definition within function" lbl)
                     #f)
                   (loop (cdr is) (cons lbl labels) block-params))))
            ((and (pair? inst) (eq? (car inst) '%block))
             (let ((lbl (cadr inst))
                   (params (caddr inst))
                   (sub-insts (cdddr inst)))
               (if (memq lbl labels)
                   (begin
                     (lir-report-error "Duplicate block label definition within function" lbl)
                     #f)
                   (let ((sub-res (lir-collect-labels-and-params sub-insts)))
                     (if (not sub-res)
                         #f
                         (loop (cdr is)
                               (cons lbl (append (car sub-res) labels))
                               (cons (cons lbl (length params))
                                     (append (cdr sub-res) block-params))))))))
            (else
             (loop (cdr is) labels block-params)))))))

(define (lir-verify-cfg-targets insts defined-labels block-params known-fn-labels)
  (let ((label-set (make-symbol-hash-set (lir-max2 16 (* 2 (length defined-labels)))))
        (known-set (make-symbol-hash-set (lir-max2 16 (* 2 (length known-fn-labels)))))
        (arity-tbl (make-symbol-hash-table (lir-max2 16 (* 2 (length block-params))))))
    (for-each (lambda (l) (symbol-hash-set-add! label-set l)) defined-labels)
    (for-each (lambda (k) (symbol-hash-set-add! known-set k)) known-fn-labels)
    (for-each (lambda (bp) (symbol-hash-table-put! arity-tbl (car bp) (cdr bp))) block-params)
    (let loop ((is insts))
      (if (null? is) #t
          (let ((inst (car is)))
            (cond
              ((not (pair? inst)) (loop (cdr is)))
              ((eq? (car inst) '%block)
               (and (loop (cdddr inst))
                    (loop (cdr is))))
              ((eq? (car inst) '%jump)
               (let* ((target (cadr inst))
                      (args (if (pair? (cddr inst)) (caddr inst) '()))
                      (expected-arity (symbol-hash-table-ref arity-tbl target #f)))
                 (cond
                   ((and (not (lir-valid-register? target))
                         (not (symbol-hash-set-contains? label-set target))
                         (not (symbol-hash-set-contains? known-set target)))
                    (lir-report-error "Undefined jump target label" target))
                   ((and expected-arity (not (= (length args) expected-arity)))
                    (lir-report-error "Jump argument count does not match %block parameter count" inst))
                   (else
                    (loop (cdr is))))))
              ((eq? (car inst) '%jump-if-false)
               (let* ((target (caddr inst))
                      (args (if (pair? (cdddr inst)) (cadddr inst) '()))
                      (expected-arity (symbol-hash-table-ref arity-tbl target #f)))
                 (cond
                   ((and (not (symbol-hash-set-contains? label-set target))
                         (not (symbol-hash-set-contains? known-set target)))
                    (lir-report-error "Undefined jump target in %jump-if-false" target))
                   ((and expected-arity (pair? args) (not (= (length args) expected-arity)))
                    (lir-report-error "%jump-if-false argument count mismatch with %block" inst))
                   (else
                    (loop (cdr is))))))
              ((eq? (car inst) '%jump-if)
               (let* ((then-target (caddr inst))
                      (then-args (cadddr inst))
                      (else-target (car (cddddr inst)))
                      (else-args (cadr (cddddr inst)))
                      (then-expected (symbol-hash-table-ref arity-tbl then-target #f))
                      (else-expected (symbol-hash-table-ref arity-tbl else-target #f)))
                 (cond
                   ((and (not (symbol-hash-set-contains? label-set then-target))
                         (not (symbol-hash-set-contains? known-set then-target)))
                    (lir-report-error "Undefined then-target in %jump-if" then-target))
                   ((and (not (symbol-hash-set-contains? label-set else-target))
                         (not (symbol-hash-set-contains? known-set else-target)))
                    (lir-report-error "Undefined else-target in %jump-if" else-target))
                   ((and then-expected (pair? then-args) (not (= (length then-args) then-expected)))
                    (lir-report-error "%jump-if then-argument count mismatch with %block" inst))
                   ((and else-expected (pair? else-args) (not (= (length else-args) else-expected)))
                    (lir-report-error "%jump-if else-argument count mismatch with %block" inst))
                   (else
                    (loop (cdr is))))))
              ((or (eq? (car inst) '%jump-cond)
                   (eq? (car inst) '%jump-if-zero)
                   (eq? (car inst) '%direct-jump))
               (let ((target (if (eq? (car inst) '%jump-cond) (caddr inst) (cadr inst))))
                 (if (and (not (symbol-hash-set-contains? label-set target))
                          (not (symbol-hash-set-contains? known-set target)))
                     (lir-report-error "Undefined jump condition target" target)
                     (loop (cdr is)))))
              ((eq? (car inst) '%switch)
               (let* ((def-lbl (caddr inst))
                      (def-args (if (and (= (length inst) 5) (list? (cadddr inst))) (cadddr inst) '()))
                      (cases (if (= (length inst) 5) (car (cddddr inst)) (cadddr inst)))
                      (def-expected (symbol-hash-table-ref arity-tbl def-lbl #f)))
                 (cond
                   ((and (not (symbol-hash-set-contains? label-set def-lbl))
                         (not (symbol-hash-set-contains? known-set def-lbl)))
                    (lir-report-error "Undefined switch default target" def-lbl))
                   ((and def-expected (pair? def-args) (not (= (length def-args) def-expected)))
                    (lir-report-error "%switch default argument count mismatch with %block" inst))
                   (else
                    (for-each
                     (lambda (c)
                       (let* ((c-lbl (cadr c))
                              (c-args (if (and (= (length c) 3) (list? (caddr c))) (caddr c) '()))
                              (c-expected (symbol-hash-table-ref arity-tbl c-lbl #f)))
                         (cond
                           ((and (not (symbol-hash-set-contains? label-set c-lbl))
                                 (not (symbol-hash-set-contains? known-set c-lbl)))
                            (lir-report-error "Undefined switch case target" c-lbl))
                           ((and c-expected (pair? c-args) (not (= (length c-args) c-expected)))
                            (lir-report-error "%switch case argument count mismatch with %block" inst)))))
                     cases)
                    (loop (cdr is))))))
              (else
               (loop (cdr is)))))))))

(define (lir-verify-insts-and-cfg insts known-fn-labels)
  (let ((known-set (make-symbol-hash-set (lir-max2 16 (* 2 (length known-fn-labels))))))
    (for-each (lambda (k) (symbol-hash-set-add! known-set k)) known-fn-labels)
    (lir-verify-insts-single-pass insts known-set '%unnamed-fn)))

;;; -----------------------------------------------------------------------
;;; Function-Level and Program-Level Validation
;;; -----------------------------------------------------------------------
(define (%lir-valid-slot-flags? flags)
  (and (list? flags)
       (let loop ((fs flags))
         (if (null? fs)
             #t
             (let ((f (car fs)))
               (and (symbol? f)
                    (memq f '(safe-int safe-float escaped zext32 frozen))
                    (loop (cdr fs))))))))

(define (%lir-valid-frame-obj? obj)
  (and (list? obj)
       (or (= (length obj) 5)
           (= (length obj) 6)
           (= (length obj) 7))
       (integer? (car obj)) (>= (car obj) 0)
       (symbol? (cadr obj))
       (memq (cadr obj) '(local spill aggregate sret va-area out-arg))
       (integer? (caddr obj)) (> (caddr obj) 0)
       (integer? (cadddr obj)) (> (cadddr obj) 0)
       (boolean? (car (cddddr obj)))
       (or (= (length obj) 5)
           (let ((tail (cdr (cddddr obj))))
             (and (symbol? (car tail))
                  (lir-canonical-machine-type? (car tail))
                  (or (null? (cdr tail))
                      (%lir-valid-slot-flags? (cadr tail))))))))

(define (%lir-valid-slot-types? slot-types)
  (and (list? slot-types)
       (let loop ((es slot-types))
         (if (null? es)
             #t
             (let ((e (car es)))
               (and (list? e)
                    (or (= (length e) 2) (= (length e) 3))
                    (integer? (car e)) (< (car e) 0)
                    (symbol? (cadr e))
                    (lir-canonical-machine-type? (cadr e))
                    (or (= (length e) 2)
                        (%lir-valid-slot-flags? (caddr e)))
                    (loop (cdr es))))))))

(define (%lir-valid-frame-layout? layout)
  (and (list? layout)
       (let loop ((es layout))
         (if (null? es)
             #t
             (let ((e (car es)))
               (and (list? e) (= (length e) 2) (symbol? (car e))
                    (or (and (integer? (cadr e)) (>= (cadr e) 0))
                        (boolean? (cadr e)))
                    (loop (cdr es))))))))

(define (%lir-valid-func-attrs? clauses known-required-tags context-node)
  (let loop ((cs clauses) (seen-attrs '()))
    (if (null? cs)
        #t
        (let ((c (car cs)))
          (cond
            ((not (pair? c))
             (lir-report-error "Malformed clause in LIR function/main declaration" context-node))
            ((memq (car c) known-required-tags)
             (loop (cdr cs) seen-attrs))
            ((not (memq (car c) '(lang abi no-callback frame-objects slot-types frame-layout)))
             (lir-report-error "Unknown clause/attribute in LIR function/main declaration" c))
            ((memq (car c) seen-attrs)
             (lir-report-error "Duplicate FuncAttr clause in LIR function/main declaration" c))
            ((not (and (pair? (cdr c)) (null? (cddr c))))
             (lir-report-error "FuncAttr clause must have exactly one value" c))
            ((eq? (car c) 'lang)
             (if (memq (cadr c) '(scheme c99))
                 (loop (cdr cs) (cons 'lang seen-attrs))
                 (lir-report-error "Invalid (lang ...) FuncAttr value (expected scheme or c99)" c)))
            ((eq? (car c) 'abi)
             (if (memq (cadr c) '(scheme-fast sysv-abi))
                 (loop (cdr cs) (cons 'abi seen-attrs))
                 (lir-report-error "Invalid (abi ...) FuncAttr value (expected scheme-fast or sysv-abi)" c)))
            ((eq? (car c) 'no-callback)
             (if (boolean? (cadr c))
                 (loop (cdr cs) (cons 'no-callback seen-attrs))
                 (lir-report-error "Invalid (no-callback ...) FuncAttr value (expected boolean)" c)))
            ((eq? (car c) 'frame-objects)
             (if (and (list? (cadr c))
                      (let fchk ((os (cadr c)))
                        (or (null? os) (and (%lir-valid-frame-obj? (car os)) (fchk (cdr os))))))
                 (loop (cdr cs) (cons 'frame-objects seen-attrs))
                 (lir-report-error "[LIR-FRAME-001] Invalid (frame-objects ...) entry format" c)))
            ((eq? (car c) 'slot-types)
             (if (%lir-valid-slot-types? (cadr c))
                 (loop (cdr cs) (cons 'slot-types seen-attrs))
                 (lir-report-error "[LIR-FRAME-001] Invalid (slot-types ...) entry format" c)))
            ((eq? (car c) 'frame-layout)
             (if (%lir-valid-frame-layout? (cadr c))
                 (loop (cdr cs) (cons 'frame-layout seen-attrs))
                 (lir-report-error "[LIR-FRAME-001] Invalid (frame-layout ...) entry format" c)))
            (else
             (lir-report-error "Invalid FuncAttr clause" c)))))))

(define (lir-valid-function? fn known-fn-set)
  (cond
    ((not (and (pair? fn) (eq? (car fn) '%lir-function)))
     (lir-report-error "Function node must start with %lir-function" fn))
    ((not (symbol? (cadr fn)))
     (lir-report-error "%lir-function name must be a symbol" fn))
    (else
     (let ((fn-name (cadr fn))
           (params-clause (assq 'params (cddr fn)))
           (frame-clause (assq 'frame-size (cddr fn)))
           (body-clause (assq 'body (cddr fn))))
       (with-verifier-context (list (cons 'phase 'canonical-lir) (cons 'function fn-name))
         (lambda ()
           (cond
             ((not (and params-clause (list? (cadr params-clause))))
              (lir-report-error "%lir-function must have valid (params (...)) clause" fn))
             ((not (and frame-clause (integer? (cadr frame-clause))
                        (>= (cadr frame-clause) 0)
                        (= (modulo (cadr frame-clause) 8) 0)))
              (lir-report-error "%lir-function frame-size must be a non-negative multiple of 8" fn))
             ((not (and body-clause (list? (cdr body-clause))))
              (lir-report-error "%lir-function must have valid (body <insts>...) clause" fn))
             ((not (%lir-valid-func-attrs? (cddr fn) '(params frame-size body) fn))
              #f)
             (else
              (lir-verify-insts-single-pass (cdr body-clause) known-fn-set fn-name)))))))))

(define (lir-valid-main? main-clause known-fn-set)
  (cond
    ((not (and (pair? main-clause) (eq? (car main-clause) '%lir-main)))
     (lir-report-error "%lir-main node must start with %lir-main" main-clause))
    (else
     (let ((frame-clause (assq 'frame-size (cdr main-clause)))
           (body-clause (assq 'body (cdr main-clause))))
       (with-verifier-context (list (cons 'phase 'canonical-lir) (cons 'function '%lir-main))
         (lambda ()
           (cond
             ((not (and frame-clause (integer? (cadr frame-clause))
                        (>= (cadr frame-clause) 0)
                        (= (modulo (cadr frame-clause) 8) 0)))
              (lir-report-error "%lir-main frame-size must be a non-negative multiple of 8" main-clause))
             ((not (and body-clause (list? (cdr body-clause))))
              (lir-report-error "%lir-main must have valid (body <insts>...) clause" main-clause))
             ((not (%lir-valid-func-attrs? (cdr main-clause) '(frame-size body) main-clause))
              #f)
             (else
              (lir-verify-insts-single-pass (cdr body-clause) known-fn-set '%lir-main)))))))))

;;; -----------------------------------------------------------------------
;;; Public API: validate-lir / verify-lir / validate-core-lir / verify-core-lir
;;; Conforms to DSN-33, DSN-38 & Issue #835 (Core Machine LIR vs Managed Dialect)
;;; -----------------------------------------------------------------------

(define (lir-check-no-managed-insts insts fn-name)
  (let loop ((is insts))
    (if (null? is)
        #t
        (let ((inst (car is)))
          (cond
            ((not (pair? inst))
             (loop (cdr is)))
            ((eq? (car inst) '%block)
             (and (lir-check-no-managed-insts (cdddr inst) fn-name)
                  (loop (cdr is))))
            ((managed-dialect-opcode? (car inst))
             (lir-report-error
              (string-append "Managed runtime dialect opcode forbidden in Core Machine LIR: "
                             (symbol->string (car inst)))
              inst)
             #f)
            (else
             (loop (cdr is))))))))

(define (lir-verify-core-purity prog)
  (let* ((funcs-clause (assq '%lir-functions (cdr prog)))
         (main-clause (assq '%lir-main (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '())))
    (and
     (let f-loop ((fs funcs))
       (if (null? fs)
           #t
           (let* ((fn (car fs))
                  (lbl (if (pair? (cdr fn)) (cadr fn) '%unknown-fn))
                  (body-clause (assq 'body (cdr fn)))
                  (body-insts (if body-clause (cdr body-clause) '())))
             (and (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function lbl))
                    (lambda () (lir-check-no-managed-insts body-insts lbl)))
                  (f-loop (cdr fs))))))
     (if main-clause
         (let* ((body-clause (assq 'body (cdr main-clause)))
                (body-insts (if body-clause (cdr body-clause) '())))
           (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function '%lir-main))
             (lambda () (lir-check-no-managed-insts body-insts '%lir-main))))
         #t))))

(define (lir-tree-has-x86-physical-reg? tree)
  (cond
    ((symbol? tree) (lir-x86-physical-register? tree))
    ((pair? tree)
     (or (lir-tree-has-x86-physical-reg? (car tree))
         (lir-tree-has-x86-physical-reg? (cdr tree))))
    (else #f)))

(define (lir-check-no-x86-physical-regs insts fn-name)
  (let loop ((is insts))
    (if (null? is)
        #t
        (let ((inst (car is)))
          (cond
            ((not (pair? inst))
             (loop (cdr is)))
            ((eq? (car inst) '%block)
             (let ((params (if (and (pair? (cdr inst)) (pair? (cddr inst)) (list? (caddr inst)))
                               (caddr inst)
                               '()))
                   (body (if (and (pair? (cdr inst)) (pair? (cddr inst))) (cdddr inst) '())))
               (if (lir-tree-has-x86-physical-reg? params)
                   (begin
                     (lir-report-error "x86-64 physical register forbidden in %block params of target-neutral L_lir_core" inst)
                     #f)
                   (and (lir-check-no-x86-physical-regs body fn-name)
                        (loop (cdr is))))))
            ((lir-tree-has-x86-physical-reg? inst)
             (lir-report-error "x86-64 physical register forbidden in target-neutral L_lir_core / L_mir_ssa" inst)
             #f)
            (else
             (loop (cdr is))))))))

(define (lir-verify-no-x86-physical-regs prog)
  (let* ((funcs-clause (assq '%lir-functions (cdr prog)))
         (main-clause (assq '%lir-main (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '())))
    (and
     (let f-loop ((fs funcs))
       (if (null? fs)
           #t
           (let* ((fn (car fs))
                  (lbl (if (pair? (cdr fn)) (cadr fn) '%unknown-fn))
                  (body-clause (assq 'body (cdr fn)))
                  (body-insts (if body-clause (cdr body-clause) '())))
             (and (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function lbl))
                    (lambda () (lir-check-no-x86-physical-regs body-insts lbl)))
                  (f-loop (cdr fs))))))
     (if main-clause
         (let* ((body-clause (assq 'body (cdr main-clause)))
                (body-insts (if body-clause (cdr body-clause) '())))
           (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function '%lir-main))
             (lambda () (lir-check-no-x86-physical-regs body-insts '%lir-main))))
         #t))))

(define (lir-physical-register-sym? sym)
  (and (symbol? sym)
       (or (memq sym *canonical-lir-registers*)
           (memq sym *canonical-lir-float-registers*)
           (eq? sym '%cl))))

(define (lir-virtual-register? x)
  (and (pair? x)
       (or (eq? (car x) '%reg)
           (eq? (car x) '%freg))))

(define (lir-tree-has-virtual-reg? tree)
  (cond
    ((not (pair? tree)) #f)
    ((lir-virtual-register? tree) #t)
    (else (or (lir-tree-has-virtual-reg? (car tree))
              (lir-tree-has-virtual-reg? (cdr tree))))))

(define (lir-block-param-physical? p)
  (or (lir-physical-register-sym? p)
      (and (pair? p) (eq? (car p) '%stack) (pair? (cdr p)) (integer? (cadr p)))))

(define (lir-check-no-virtual-regs insts fn-name)
  (let loop ((is insts))
    (if (null? is)
        #t
        (let ((inst (car is)))
          (cond
            ((not (pair? inst))
             (loop (cdr is)))
            ((eq? (car inst) '%block)
             (let ((params (if (and (pair? (cdr inst)) (pair? (cddr inst)) (list? (caddr inst)))
                               (caddr inst)
                               '()))
                   (body (if (and (pair? (cdr inst)) (pair? (cddr inst))) (cdddr inst) '())))
               (let pchk ((ps params))
                 (cond
                   ((null? ps)
                    (and (lir-check-no-virtual-regs body fn-name)
                         (loop (cdr is))))
                   ((lir-block-param-physical? (car ps))
                    (pchk (cdr ps)))
                   (else
                    (lir-report-error
                     (string-append "Virtual %block parameter forbidden in Machine LIR (L_lir_mach): "
                                    (if (symbol? (car ps)) (symbol->string (car ps)) "non-symbol"))
                     inst)
                    #f)))))
            ((lir-tree-has-virtual-reg? inst)
             (lir-report-error "Unallocated virtual register forbidden in Machine LIR (L_lir_mach)" inst)
             #f)
            (else
             (loop (cdr is))))))))

(define (lir-verify-mach-purity prog)
  (let* ((funcs-clause (assq '%lir-functions (cdr prog)))
         (main-clause (assq '%lir-main (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '())))
    (and
     (let f-loop ((fs funcs))
       (if (null? fs)
           #t
           (let* ((fn (car fs))
                  (lbl (if (pair? (cdr fn)) (cadr fn) '%unknown-fn))
                  (body-clause (assq 'body (cdr fn)))
                  (body-insts (if body-clause (cdr body-clause) '())))
             (and (with-verifier-context (list (cons 'phase 'mach-lir) (cons 'function lbl))
                    (lambda () (lir-check-no-virtual-regs body-insts lbl)))
                  (f-loop (cdr fs))))))
     (if main-clause
         (let* ((body-clause (assq 'body (cdr main-clause)))
                (body-insts (if body-clause (cdr body-clause) '())))
           (with-verifier-context (list (cons 'phase 'mach-lir) (cons 'function '%lir-main))
             (lambda () (lir-check-no-virtual-regs body-insts '%lir-main))))
         #t))))

(define (validate-core-lir prog)
  (and (validate-lir prog)
       (lir-verify-core-purity prog)
       (lir-verify-no-x86-physical-regs prog)
       (if (and (>= (verifier-level) 3)
                (assq 'L_lir_core (nanopass-get-languages)))
           (if (not (nanopass-ast-valid? 'L_lir_core prog))
               (begin
                 (lir-report-error "Program violates L_lir_core schema invariants" prog)
                 #f)
               #t)
           #t)))

(define *lowered-managed-dialect-opcodes*
  '(%alloc
    %alloc-stack
    %managed-alloc
    %managed-alloc-stack
    %managed-safepoint-poll
    %managed-write-barrier
    %managed-region-mark
    %managed-region-rewind
    %managed-box
    %managed-unbox
    %box-fixnum
    %unbox-fixnum
    %box-flonum
    %unbox-flonum))

(define (lowered-managed-dialect-opcode? op)
  (if (memq op *lowered-managed-dialect-opcodes*) #t #f))

(define (lir-check-no-lowered-managed-insts insts fn-name)
  (let loop ((is insts))
    (if (null? is)
        #t
        (let ((inst (car is)))
          (cond
            ((not (pair? inst))
             (loop (cdr is)))
            ((eq? (car inst) '%block)
             (and (lir-check-no-lowered-managed-insts (cdddr inst) fn-name)
                  (loop (cdr is))))
            ((lowered-managed-dialect-opcode? (car inst))
             (lir-report-error
              (string-append "Managed runtime dialect opcode forbidden in Core Machine LIR: "
                             (symbol->string (car inst)))
              inst)
             #f)
            (else
             (loop (cdr is))))))))

(define (lir-verify-lowered-core-purity prog)
  (let* ((funcs-clause (assq '%lir-functions (cdr prog)))
         (main-clause (assq '%lir-main (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '())))
    (and
     (let f-loop ((fs funcs))
       (if (null? fs)
           #t
           (let* ((fn (car fs))
                  (lbl (if (pair? (cdr fn)) (cadr fn) '%unknown-fn))
                  (body-clause (assq 'body (cdr fn)))
                  (body-insts (if body-clause (cdr body-clause) '())))
             (and (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function lbl))
                    (lambda () (lir-check-no-lowered-managed-insts body-insts lbl)))
                  (f-loop (cdr fs))))))
     (if main-clause
         (let* ((body-clause (assq 'body (cdr main-clause)))
                (body-insts (if body-clause (cdr body-clause) '())))
           (with-verifier-context (list (cons 'phase 'core-lir) (cons 'function '%lir-main))
             (lambda () (lir-check-no-lowered-managed-insts body-insts '%lir-main))))
         #t))))

(define (verify-core-lir prog)
  (if (not (verifier-enabled?))
      #t
      (and (validate-lir prog)
           (lir-verify-lowered-core-purity prog)
           (lir-verify-no-x86-physical-regs prog)
           (if (and (>= (verifier-level) 3)
                    (assq 'L_lir_core (nanopass-get-languages)))
               (if (not (nanopass-ast-valid? 'L_lir_core prog))
                   (begin
                     (lir-report-error "Program violates L_lir_core schema invariants" prog)
                     #f)
                   #t)
               #t))))

(define (validate-mir-ssa prog)
  (and (validate-lir-general prog)
       (lir-verify-core-purity prog)
       (lir-verify-no-x86-physical-regs prog)
       (if (and (>= (verifier-level) 3)
                (assq 'L_mir_ssa (nanopass-get-languages)))
           (if (not (nanopass-ast-valid? 'L_mir_ssa prog))
               (begin
                 (lir-report-error "Program violates L_mir_ssa schema invariants" prog)
                 #f)
               #t)
           #t)))

(define (validate-mir-ssa-strict prog)
  (and (validate-mir-ssa prog)
       (if (assq 'L_mir_ssa_strict (nanopass-get-languages))
           (if (not (nanopass-ast-valid? 'L_mir_ssa_strict prog))
               (begin
                 (lir-report-error "Program violates L_mir_ssa_strict strict-typed SSA schema" prog)
                 #f)
               #t)
           #t)))

(define (verify-mir-ssa prog)
  (if (not (verifier-enabled?))
      #t
      (and (validate-lir-general prog)
           (lir-verify-lowered-core-purity prog)
           (lir-verify-no-x86-physical-regs prog)
           (if (and (>= (verifier-level) 3)
                    (assq 'L_mir_ssa (nanopass-get-languages)))
               (if (not (nanopass-ast-valid? 'L_mir_ssa prog))
                   (begin
                     (lir-report-error "Program violates L_mir_ssa schema invariants" prog)
                     #f)
                   #t)
               #t)
           (let ((ts (verify-mir-ssa-strict-types prog)))
             (if (car ts)
                 #t
                 (begin
                   (lir-report-error
                    (string-append "[" (symbol->string (cadr ts)) "] Strict MIR SSA type violation")
                    (caddr ts))
                   #f))))))

;;; -----------------------------------------------------------------------
;;; Stack Frame Invariant Verifier (Issue #1280, LIR-FRAME-001..005)
;;; Fail-Closed checks executed on finalized C99 LIR functions:
;;;   LIR-FRAME-001: unfinalized (%fi ...) or malformed frame-objects/layout
;;;   LIR-FRAME-002: call-shift / live-slot overlap (#1259 symtable_visit_stmt)
;;;   LIR-FRAME-003: 16B stack alignment violation (call shift / frame / sp-adj)
;;;   LIR-FRAME-004: red-zone / out-of-frame negative %sp access (#1243)
;;;   LIR-FRAME-005: unbalanced %c-sp-adjust across returns or CFG merges
;;; -----------------------------------------------------------------------

(define (%lir-frame-tree-has-fi? x)
  (cond
    ((not (pair? x)) #f)
    ((eq? (car x) '%fi) #t)
    (else (or (%lir-frame-tree-has-fi? (car x))
              (%lir-frame-tree-has-fi? (cdr x))))))

(define (%lir-frame-neg-sp-off inst)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (memq op '(%store %store-byte)) (>= (length inst) 4)
                (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) 0))
           (caddr inst))
          ((and (eq? op '%store-typed) (>= (length inst) 5)
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (cadddr inst))
          ((and (memq op '(%load %load-byte-zx)) (>= (length inst) 4)
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (cadddr inst))
          ((and (eq? op '%load-typed) (>= (length inst) 5)
                (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)) (< (list-ref inst 4) 0))
           (list-ref inst 4))
          (else #f)))))

(define (%lir-frame-type-width ty)
  (or (lir-mty-byte-size ty) 8))

(define (%lir-frame-sp-load-range inst)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (eq? op '%load) (>= (length inst) 4)
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (cons (cadddr inst) (+ (cadddr inst) 8)))
          ((and (eq? op '%load-byte-zx) (>= (length inst) 4)
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (cons (cadddr inst) (+ (cadddr inst) 1)))
          ((and (eq? op '%load-typed) (>= (length inst) 5)
                (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)) (< (list-ref inst 4) 0))
           (let ((off (list-ref inst 4)))
             (cons off (+ off (%lir-frame-type-width (cadr inst))))))
          (else #f)))))

(define (%lir-frame-sp-store-range inst)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (eq? op '%store) (>= (length inst) 4)
                (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) 0))
           (cons (caddr inst) (+ (caddr inst) 8)))
          ((and (eq? op '%store-byte) (>= (length inst) 4)
                (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) 0))
           (cons (caddr inst) (+ (caddr inst) 1)))
          ((and (eq? op '%store-typed) (>= (length inst) 5)
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (let ((off (cadddr inst)))
             (cons off (+ off (%lir-frame-type-width (cadr inst))))))
          (else #f)))))

(define (%lir-frame-sym-prefix? sym pfx)
  (if (not (symbol? sym))
      #f
      (let ((s (symbol->string sym))
            (plen (string-length pfx)))
        (and (>= (string-length s) plen)
             (string=? (substring s 0 plen) pfx)))))

(define (%lir-frame-is-uncond-term? op)
  (memq op '(%return %ret %raise %jump %direct-jump %switch %tail-call %indirect-jump)))

(define (%lir-frame-is-term? op)
  (or (%lir-frame-is-uncond-term? op)
      (memq op '(%jump-cond %jump-if-false %jump-if %jump-if-zero %jump-if-not-zero))
      (%lir-frame-sym-prefix? op "%jump-")
      (%lir-frame-sym-prefix? op "%c-br-")))

(define (%lir-frame-range-mem? r xs)
  (and (pair? xs)
       (or (and (= (car r) (caar xs)) (= (cdr r) (cdar xs)))
           (%lir-frame-range-mem? r (cdr xs)))))

(define (%lir-frame-range-add r xs)
  (cond
    ((%lir-frame-range-mem? r xs) xs)
    ((>= (length xs) 256) xs)
    (else (cons r xs))))

(define (%lir-frame-range-kill st-r xs)
  (let ((st-lo (car st-r))
        (st-hi (cdr st-r)))
    (let loop ((rem xs) (acc '()))
      (if (null? rem)
          (reverse acc)
          (let* ((r (car rem))
                 (lo (car r))
                 (hi (cdr r)))
            (cond
              ((or (<= st-hi lo) (<= hi st-lo))
               (loop (cdr rem) (cons r acc)))
              (else
               (let* ((acc1 (if (< lo st-lo) (cons (cons lo st-lo) acc) acc))
                      (acc2 (if (< st-hi hi) (cons (cons st-hi hi) acc1) acc1)))
                 (loop (cdr rem) acc2)))))))))

(define (%lir-frame-range-same? a b)
  (and (= (length a) (length b))
       (let loop ((xs a))
         (or (null? xs)
             (and (%lir-frame-range-mem? (car xs) b)
                  (loop (cdr xs)))))))

(define (%lir-frame-range-union a b)
  (let loop ((rem b) (acc a))
    (if (null? rem)
        acc
        (loop (cdr rem) (%lir-frame-range-add (car rem) acc)))))

(define (%lir-frame-collect-lbls x lbl-map acc)
  (cond
    ((symbol? x)
     (let ((hit (assq x lbl-map)))
       (if (and hit (not (memv (cdr hit) acc)))
           (cons (cdr hit) acc)
           acc)))
    ((pair? x)
     (%lir-frame-collect-lbls (cdr x) lbl-map
                              (%lir-frame-collect-lbls (car x) lbl-map acc)))
    (else acc)))

(define (%lir-frame-xfer-rev rblk live-in thresh)
  (let loop ((xs rblk) (live live-in))
    (if (null? xs)
        live
        (let* ((inst (car xs))
               (st (%lir-frame-sp-store-range inst))
               (live1 (if st (%lir-frame-range-kill st live) live))
               (ld (%lir-frame-sp-load-range inst))
               (live2 (if (and ld (< (car ld) thresh))
                          (%lir-frame-range-add ld live1)
                          live1)))
          (loop (cdr xs) live2)))))

(define (%lir-frame-check-call-overlap body min-call-sh)
  ;; Exact per-slot CFG backward liveness check for LIR-FRAME-002.
  ;; Avoids false positives on dead outgoing stack-arg stores that are later
  ;; killed and reused, while catching live slots carried across calls or loops.
  (let ((thresh (- 0 min-call-sh)))
    (let ((has-deep-load?
           (let scan-ld ((xs body))
             (and (pair? xs)
                  (let ((ld (%lir-frame-sp-load-range (car xs))))
                    (or (and ld (< (car ld) thresh))
                        (scan-ld (cdr xs))))))))
      (if (not has-deep-load?)
          #t
          (let* ((blocks
                  (let split ((xs body) (cur '()) (prev-term? #f) (blks '()))
                    (if (null? xs)
                        (reverse (if (null? cur) blks (cons (reverse cur) blks)))
                        (let* ((inst (car xs))
                               (is-lbl? (and (pair? inst) (eq? (car inst) '%label)))
                               (is-term? (and (pair? inst) (not is-lbl?)
                                              (%lir-frame-is-term? (car inst)))))
                          (if (and (pair? cur) (or prev-term? is-lbl?))
                              (split (cdr xs) (list inst) is-term? (cons (reverse cur) blks))
                              (split (cdr xs) (cons inst cur) is-term? blks))))))
                 (num-blks (length blocks)))
            (if (or (= num-blks 0) (> num-blks 4096))
                #t
                (let* ((bvec (list->vector blocks))
                       (rbvec (make-vector num-blks '()))
                       (lbl-map-box (cons '() '()))
                       (has-indjmp-box (cons #f '())))
                  (let init ((b 0))
                    (if (< b num-blks)
                        (let ((blk (vector-ref bvec b)))
                          (vector-set! rbvec b (reverse blk))
                          (let lscan ((xs blk))
                            (if (pair? xs)
                                (let ((inst (car xs)))
                                  (if (pair? inst)
                                      (cond
                                        ((and (eq? (car inst) '%label) (pair? (cdr inst)))
                                         (set-car! lbl-map-box (cons (cons (cadr inst) b) (car lbl-map-box))))
                                        ((eq? (car inst) '%indirect-jump)
                                         (set-car! has-indjmp-box #t))))
                                  (lscan (cdr xs)))))
                          (init (+ b 1)))))
                  (if (car has-indjmp-box)
                      #t
                      (let ((lbl-map (car lbl-map-box))
                            (succs-vec (make-vector num-blks '()))
                            (in-vec (make-vector num-blks '()))
                            (out-vec (make-vector num-blks '())))
                        (let bsucc ((b 0))
                          (if (< b num-blks)
                              (let ((rblk (vector-ref rbvec b)))
                                (if (null? rblk)
                                    (if (< (+ b 1) num-blks)
                                        (vector-set! succs-vec b (list (+ b 1))))
                                    (let* ((last (car rblk))
                                           (op (if (pair? last) (car last) #f))
                                           (t0 (if (pair? last)
                                                   (%lir-frame-collect-lbls (cdr last) lbl-map '())
                                                   '()))
                                           (t1 (if (and (not (and op (%lir-frame-is-uncond-term? op)))
                                                        (< (+ b 1) num-blks)
                                                        (not (memv (+ b 1) t0)))
                                                   (cons (+ b 1) t0)
                                                   t0)))
                                      (vector-set! succs-vec b t1)))
                                (bsucc (+ b 1)))))
                        (let fix ((iter 0))
                          (if (< iter 16)
                              (let ((changed-box (cons #f '())))
                                (let bloop ((b (- num-blks 1)))
                                  (if (>= b 0)
                                      (let* ((new-out
                                              (let sloop ((ss (vector-ref succs-vec b)) (acc '()))
                                                (if (null? ss)
                                                    acc
                                                    (sloop (cdr ss)
                                                           (%lir-frame-range-union acc (vector-ref in-vec (car ss)))))))
                                             (old-out (vector-ref out-vec b))
                                             (old-in (vector-ref in-vec b))
                                             (new-in (%lir-frame-xfer-rev (vector-ref rbvec b) new-out thresh)))
                                        (if (not (%lir-frame-range-same? new-out old-out))
                                            (begin
                                              (vector-set! out-vec b new-out)
                                              (set-car! changed-box #t)))
                                        (if (not (%lir-frame-range-same? new-in old-in))
                                            (begin
                                              (vector-set! in-vec b new-in)
                                              (set-car! changed-box #t)))
                                        (bloop (- b 1)))))
                                (if (car changed-box)
                                    (fix (+ iter 1))))))
                        (let chk-blk ((b 0))
                          (if (>= b num-blks)
                              #t
                              (let chk-inst ((xs (vector-ref rbvec b)) (live (vector-ref out-vec b)))
                                (if (null? xs)
                                    (chk-blk (+ b 1))
                                    (let* ((inst (car xs))
                                           (op (if (pair? inst) (car inst) #f)))
                                      (if (and (memq op '(%direct-call %c-call %call-foreign %call-indirect))
                                               (pair? (cddr inst))
                                               (integer? (caddr inst))
                                               (> (caddr inst) 0)
                                               (let ((sh-lim (- 0 (caddr inst))))
                                                 (let hit? ((ls live))
                                                   (and (pair? ls)
                                                        (or (< (caar ls) sh-lim)
                                                            (hit? (cdr ls)))))))
                                          (begin
                                            (lir-report-error "[LIR-FRAME-002] Call shift overlaps live local/spill slot below -shift" inst)
                                            #f)
                                          (let* ((st (%lir-frame-sp-store-range inst))
                                                 (live1 (if st (%lir-frame-range-kill st live) live))
                                                 (ld (%lir-frame-sp-load-range inst))
                                                 (live2 (if (and ld (< (car ld) thresh))
                                                            (%lir-frame-range-add ld live1)
                                                            live1)))
                                            (chk-inst (cdr xs) live2)))))))))))))))))

(define (lir-verify-stack-frame-invariants fn)
  (if (not (and (pair? fn) (eq? (car fn) '%lir-function)))
      #t
      (let* ((fn-name (cadr fn))
             (tail (cddr fn))
             (fs-cl (assq 'frame-size tail))
             (frame-size (if (and (pair? fs-cl) (pair? (cdr fs-cl))) (cadr fs-cl) 0))
             (fl-cl (assq 'frame-layout tail))
             (layout (if (and (pair? fl-cl) (pair? (cdr fl-cl)) (list? (cadr fl-cl))) (cadr fl-cl) #f))
             (st-cl (assq 'slot-types tail))
             (body-cl (assq 'body tail))
             (body (if (pair? body-cl) (cdr body-cl) '())))
        (with-verifier-context (list (cons 'phase 'canonical-lir) (cons 'function fn-name))
          (lambda ()
            ;; LIR-FRAME-001: no unfinalized %fi allowed in finalized LIR
            (cond
              ((and layout (not (%lir-valid-frame-layout? layout)))
               (lir-report-error "[LIR-FRAME-001] Malformed (frame-layout ...) metadata" fl-cl))
              ((and st-cl
                    (not (and (pair? (cdr st-cl)) (null? (cddr st-cl))
                              (%lir-valid-slot-types? (cadr st-cl)))))
               (lir-report-error "[LIR-FRAME-001] Invalid (slot-types ...) metadata" st-cl))
              ((%lir-frame-tree-has-fi? body)
               (lir-report-error "[LIR-FRAME-001] Unfinalized (%fi id off) operand remains in post-finalization LIR" fn-name))
              ((or (not (integer? frame-size)) (< frame-size 0) (not (= (modulo frame-size 8) 0)))
               (lir-report-error "[LIR-FRAME-003] frame-size must be a non-negative multiple of 8" fs-cl))
              (else
               (let* ((has-alloca? (let achk ((xs body))
                                     (and (pair? xs)
                                          (or (and (pair? (car xs)) (memq (caar xs) '(%c-alloca %c-sp-adjust)))
                                              (achk (cdr xs))))))
                      (has-calls? (let cchk ((xs body))
                                    (and (pair? xs)
                                         (or (and (pair? (car xs))
                                                  (or (memq (caar xs) '(%direct-call %c-call %call-foreign %call-indirect %call-closure %syscall))
                                                      (lir-osal-op? (caar xs))))
                                             (cchk (cdr xs))))))
                      (has-asm? (let mchk ((xs body))
                                  (and (pair? xs)
                                       (or (and (pair? (car xs)) (eq? (caar xs) '%inline-asm))
                                           (mchk (cdr xs))))))
                      (rz-safe? (if layout
                                    (let ((e (assq 'red-zone-safe? layout)))
                                      (if (and e (pair? (cdr e))) (cadr e) #f))
                                    (and (not has-calls?) (not has-asm?) (not has-alloca?) (<= frame-size 128))))
                      (lay-local-end (if layout
                                         (let ((e (assq 'local-end layout)))
                                           (if (and e (pair? (cdr e)) (integer? (cadr e))) (cadr e) 0))
                                         0))
                      (lay-max-sh (if layout
                                      (let ((e (assq 'max-call-shift layout)))
                                        (if (and e (pair? (cdr e)) (integer? (cadr e))) (cadr e) 0))
                                      0))
                      (lbl-deltas (cons '() '()))
                      (max-sh-box (cons lay-max-sh '()))
                      (min-call-sh-box (cons #f '())))
                 ;; Check layout self-consistency (LIR-FRAME-002)
                 (if (and (not has-alloca?) (> lay-max-sh 0) (> lay-local-end lay-max-sh))
                     (lir-report-error "[LIR-FRAME-002] frame-layout local-end exceeds max-call-shift (call overwrites live local)" layout)
                     ;; Single-pass O(N) instruction scan (CWE-400 safe)
                     (let scan ((xs body) (idx 0) (cur-d 0) (after-term? #f) (min-neg 0) (ok? #t))
                       (if (or (not ok?) (null? xs))
                           (if ok?
                               (let ((bound (if (> frame-size 0)
                                                (max frame-size (car max-sh-box))
                                                (if rz-safe? 128 0))))
                                 (if (and (not has-alloca?) (< min-neg (- 0 bound)))
                                     (lir-report-error
                                      (if (= frame-size 0)
                                          "[LIR-FRAME-004] Red-zone violation: negative %sp access without allocated frame"
                                          "[LIR-FRAME-004] Stack access below allocated frame-size/call-shift bound")
                                      (list 'min-neg min-neg 'frame-size frame-size 'bound bound))
                                     (if (and (not has-alloca?)
                                              (car min-call-sh-box)
                                              (< min-neg (- 0 (car min-call-sh-box))))
                                         (%lir-frame-check-call-overlap body (car min-call-sh-box))
                                         #t)))
                               #f)
                           (let ((inst (car xs)))
                             (if (not (pair? inst))
                                 (scan (cdr xs) (+ idx 1) cur-d #f min-neg ok?)
                                 (let ((op (car inst)))
                                   (cond
                                     ((eq? op '%label)
                                      (let* ((lbl (cadr inst))
                                             (hit (assq lbl (car lbl-deltas))))
                                        (cond
                                          ((and hit (not after-term?) (not (= (cdr hit) cur-d)))
                                           (lir-report-error "[LIR-FRAME-005] Conflicting %c-sp-adjust delta at label merge" inst))
                                          (hit
                                           (scan (cdr xs) (+ idx 1) (if after-term? (cdr hit) cur-d) #f min-neg #t))
                                          (else
                                           (if (not after-term?)
                                               (set-car! lbl-deltas (cons (cons lbl cur-d) (car lbl-deltas))))
                                           (scan (cdr xs) (+ idx 1) (if after-term? 0 cur-d) #f min-neg #t)))))
                                     ((eq? op '%c-sp-adjust)
                                      (let ((delta (if (pair? (cdr inst)) (cadr inst) #f)))
                                        (cond
                                          ((not (integer? delta))
                                           (lir-report-error "[LIR-FRAME-005] Non-integer %c-sp-adjust delta" inst))
                                          ((not (= (modulo delta 16) 0))
                                           (lir-report-error "[LIR-FRAME-003] %c-sp-adjust delta must be a multiple of 16" inst))
                                          (else
                                           (scan (cdr xs) (+ idx 1) (+ cur-d delta) #f min-neg #t)))))
                                     ((memq op '(%direct-call %c-call %call-foreign %call-indirect))
                                      (let ((sh (if (pair? (cddr inst)) (caddr inst) #f)))
                                        (cond
                                          ((not (integer? sh))
                                           (scan (cdr xs) (+ idx 1) cur-d #f min-neg #t))
                                          ((and (not has-alloca?) (> sh 0) (not (= (modulo sh 16) 8)))
                                           (lir-report-error "[LIR-FRAME-003] Non-alloca call shift must satisfy shift % 16 == 8 (SysV 16B alignment)" inst))
                                          (else
                                           (if (> sh 0)
                                               (begin
                                                 (if (> sh (car max-sh-box)) (set-car! max-sh-box sh))
                                                 (if (or (not (car min-call-sh-box)) (< sh (car min-call-sh-box)))
                                                     (set-car! min-call-sh-box sh))))
                                           (scan (cdr xs) (+ idx 1) cur-d #f min-neg #t)))))
                                     ((eq? op '%jump)
                                      (let* ((lbl (cadr inst))
                                             (hit (assq lbl (car lbl-deltas))))
                                        (if (and hit (not (= (cdr hit) cur-d)))
                                            (lir-report-error "[LIR-FRAME-005] Conflicting %c-sp-adjust delta on %jump edge" inst)
                                            (begin
                                              (if (not hit)
                                                  (set-car! lbl-deltas (cons (cons lbl cur-d) (car lbl-deltas))))
                                              (scan (cdr xs) (+ idx 1) cur-d #t min-neg #t)))))
                                     ((eq? op '%direct-jump)
                                      (let* ((lbl (cadr inst))
                                             (hit (assq lbl (car lbl-deltas))))
                                        (if (and hit (not (= (cdr hit) cur-d)))
                                            (lir-report-error "[LIR-FRAME-005] Conflicting %c-sp-adjust delta on %direct-jump edge" inst)
                                            (begin
                                              (if (not hit)
                                                  (set-car! lbl-deltas (cons (cons lbl cur-d) (car lbl-deltas))))
                                              (scan (cdr xs) (+ idx 1) cur-d #t min-neg #t)))))
                                     ((eq? op '%return)
                                      (if (not (= cur-d 0))
                                          (lir-report-error "[LIR-FRAME-005] Unbalanced %c-sp-adjust delta at %return" (list inst 'delta cur-d))
                                          (scan (cdr xs) (+ idx 1) 0 #t min-neg #t)))
                                     (else
                                      (let ((neg-off (%lir-frame-neg-sp-off inst)))
                                        (scan (cdr xs)
                                              (+ idx 1)
                                              cur-d
                                              #f
                                              (if (and neg-off (< neg-off min-neg)) neg-off min-neg)
                                              #t))))))))))))))))))

(define (lir-verify-program-stack-frames prog)
  (if (not (and (pair? prog) (eq? (car prog) '%lir-program)))
      #t
      (let ((fc (assq '%lir-functions (cdr prog))))
        (if (not (pair? fc))
            #t
            (let loop ((fns (cdr fc)))
              (if (null? fns)
                  #t
                  (let ((fn (car fns)))
                    (if (and (pair? fn) (eq? (car fn) '%lir-function)
                             (let ((lc (assq 'lang (cddr fn))))
                               (and (pair? lc) (pair? (cdr lc)) (eq? (cadr lc) 'c99))))
                        (and (lir-verify-stack-frame-invariants fn)
                             (loop (cdr fns)))
                        (loop (cdr fns))))))))))

(define (validate-mach-lir prog)
  (and (validate-lir-general prog)
       (lir-verify-core-purity prog)
       (lir-verify-mach-purity prog)
       (lir-verify-program-stack-frames prog)
       (if (and (>= (verifier-level) 3)
                (assq 'L_lir_mach (nanopass-get-languages)))
           (if (not (nanopass-ast-valid? 'L_lir_mach prog))
               (begin
                 (lir-report-error "Program violates L_lir_mach schema invariants" prog)
                 #f)
               #t)
           #t)))

(define (verify-mach-lir prog)
  (if (not (verifier-enabled?))
      #t
      (and (validate-lir-general prog)
           (lir-verify-lowered-core-purity prog)
           (lir-verify-mach-purity prog)
           (lir-verify-program-stack-frames prog)
           (if (and (>= (verifier-level) 3)
                    (assq 'L_lir_mach (nanopass-get-languages)))
               (if (not (nanopass-ast-valid? 'L_lir_mach prog))
                   (begin
                     (lir-report-error "Program violates L_lir_mach schema invariants" prog)
                     #f)
                   #t)
               #t))))

(define validate-lir
  (case-lambda
    ((prog) (validate-lir-general prog))
    ((prog dialect)
     (cond
       ((eq? dialect 'core) (validate-core-lir prog))
       ((or (eq? dialect 'mir-ssa) (eq? dialect 'mir)) (validate-mir-ssa prog))
       ((or (eq? dialect 'mach) (eq? dialect 'mach-lir)) (validate-mach-lir prog))
       (else (validate-lir-general prog))))))

(define (lir-valid-data-chunk? dc)
  (cond
    ((integer? dc)
     (and (>= dc 0) (<= dc 255)))
    ((and (pair? dc) (eq? (car dc) 'zero))
     (and (= (length dc) 2)
          (integer? (cadr dc))
          (>= (cadr dc) 0)))
    ((and (pair? dc) (eq? (car dc) 'reloc))
     (and (= (length dc) 3)
          (symbol? (cadr dc))
          (integer? (caddr dc))))
    (else #f)))

(define (lir-valid-data-entry? de)
  (and (pair? de)
       (case (car de)
         ((bss tbss)
          (and (= (length de) 4)
               (symbol? (cadr de))
               (integer? (caddr de))
               (>= (caddr de) 1)
               (integer? (cadddr de))
               (>= (cadddr de) 0)))
         ((bytes tdata)
          (and (>= (length de) 3)
               (symbol? (cadr de))
               (integer? (caddr de))
               (>= (caddr de) 1)
               (let loop ((cs (cdddr de)))
                 (if (null? cs)
                     #t
                     (and (lir-valid-data-chunk? (car cs))
                          (loop (cdr cs)))))))
         (else #f))))

(define (lir-valid-data-clause? data-clause)
  (and (pair? data-clause)
       (eq? (car data-clause) 'data)
       (pair? (cdr data-clause))
       (null? (cddr data-clause))
       (list? (cadr data-clause))
       (let loop ((des (cadr data-clause)))
         (if (null? des)
             #t
             (and (lir-valid-data-entry? (car des))
                  (loop (cdr des)))))))

(define (validate-lir-general prog)
  (cond
    ((not (lir-program? prog))
     (lir-report-error "Root of LIR AST must be %lir-program" prog))
    (else
     (let* ((strings-clause (assq 'strings (cdr prog)))
            (data-clause (assq 'data (cdr prog)))
            (stackmaps-clause (assq 'stackmaps (cdr prog)))
            (funcs-clause (assq '%lir-functions (cdr prog)))
            (main-clause (lir-program-main prog)))
       (cond
         ((not strings-clause)
          (lir-report-error "%lir-program missing (strings ...) clause" prog))
         ((and data-clause (not (lir-valid-data-clause? data-clause)))
          (lir-report-error "Invalid (data ...) clause in %lir-program" data-clause))
         ((not stackmaps-clause)
          (lir-report-error "%lir-program missing (stackmaps ...) clause" prog))
         ((not funcs-clause)
          (lir-report-error "%lir-program missing (%lir-functions ...) clause" prog))
         ((not main-clause)
          (lir-report-error "%lir-program missing (%lir-main ...) clause" prog))
         (else
          (let* ((funcs (lir-program-functions prog))
                 (known-fn-set (make-symbol-hash-set (lir-max2 32 (* 2 (length funcs))))))
            ;; Populate known function labels in O(1)
            (let extract ((fs funcs))
              (if (null? fs)
                  #t
                  (begin
                    (if (and (lir-func? (car fs)) (symbol? (lir-func-name (car fs))))
                        (symbol-hash-set-add! known-fn-set (lir-func-name (car fs))))
                    (extract (cdr fs)))))
            (and (verify-lir-safepoint prog)
                 (let f-loop ((fs funcs))
                   (if (null? fs) #t
                       (and (lir-valid-function? (car fs) known-fn-set)
                            (f-loop (cdr fs)))))
                 (lir-valid-main? main-clause known-fn-set)
                 (if (and (>= (verifier-level) 3)
                          (assq 'L_lir_core (nanopass-get-languages)))
                     (if (not (or (nanopass-ast-valid? 'L_lir_core prog)
                                  (nanopass-ast-valid? 'L_lir_mach prog)
                                  (nanopass-ast-valid? 'L_lir_managed prog)))
                         (lir-report-error "Program violates L_lir_core/L_lir_mach/L_lir_managed schema invariants" prog)
                         #t)
                     #t)))))))))

(define (verify-lir prog)
  (if (not (verifier-enabled?))
      #t
      (validate-lir prog)))

;;; -----------------------------------------------------------------------
;;; Symbolic-Execution Equivalence Verifier for Parallel Move Plans (#969)
;;; -----------------------------------------------------------------------
(define (lir-ver-pmov-unwrap x)
  (cond
    ((and (pair? x) (eq? (car x) '%reg) (pair? (cdr x)))
     (let ((inner (if (pair? (cddr x)) (caddr x) (cadr x))))
       (if (or (lir-physical-register-sym? inner)
               (memq inner '(rax rbx rcx rdx rsi rdi rbp rsp
                             r8 r9 r10 r11 r12 r13 r14 r15
                             al bl cl dl sil dil bpl spl
                             r8b r9b r10b r11b r12b r13b r14b r15b
                             eax ebx ecx edx esi edi ebp esp
                             r8d r9d r10d r11d r12d r13d r14d r15d
                             xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7
                             xmm8 xmm9 xmm10 xmm11 xmm12 xmm13 xmm14 xmm15)))
           inner
           x)))
    ((and (pair? x) (eq? (car x) '%freg) (pair? (cdr x)))
     (if (memq (cadr x) *canonical-lir-float-registers*) (cadr x) x))
    (else x)))

(define (lir-ver-pmov-norm-sym s)
  (case s
    ((rax %ret) '%rax) ((rbx %tmp2) '%rbx) ((rcx %arg3) '%rcx) ((rdx %arg2) '%rdx)
    ((rsi %arg1) '%rsi) ((rdi %arg0) '%rdi) ((rbp %fp) '%rbp) ((rsp %sp) '%rsp)
    ((r8 %arg4)  '%r8)  ((r9 %arg5)  '%r9)  ((r10 %tmp0) '%r10) ((r11 %tmp1) '%r11)
    ((r12 %hp)   '%r12) ((r13 %env)  '%r13) ((r14 %hlim) '%r14) ((r15 %tmp3) '%r15)
    ((al %ret8)  '%al)  ((bl)  '%bl)  ((cl)  '%cl)  ((dl)  '%dl)
    ((xmm0 %f0) '%xmm0) ((xmm1 %f1) '%xmm1) ((xmm2 %f2) '%xmm2) ((xmm3 %f3) '%xmm3)
    ((xmm4 %f4) '%xmm4) ((xmm5 %f5) '%xmm5) ((xmm6 %f6) '%xmm6) ((xmm7 %f7) '%xmm7)
    ((xmm8 %f8) '%xmm8) ((xmm9 %f9) '%xmm9) ((xmm10 %f10) '%xmm10) ((xmm11 %f11) '%xmm11)
    ((xmm12 %f12) '%xmm12) ((xmm13 %f13) '%xmm13) ((xmm14 %f14) '%xmm14) ((xmm15 %f15) '%xmm15)
    (else s)))

(define (lir-ver-pmov-gpr-fam s)
  (case (lir-ver-pmov-norm-sym (lir-ver-pmov-unwrap-reg-or-id s))
    ((%rax %eax %al) '%rax) ((%rbx %ebx %bl) '%rbx)
    ((%rcx %ecx %cl) '%rcx) ((%rdx %edx %dl) '%rdx)
    ((%rsi %esi %sil) '%rsi) ((%rdi %edi %dil) '%rdi)
    ((%rbp %ebp %bpl) '%rbp) ((%rsp %esp %spl) '%rsp)
    ((%r8 %r8d %r8b) '%r8) ((%r9 %r9d %r9b) '%r9)
    ((%r10 %r10d %r10b) '%r10) ((%r11 %r11d %r11b) '%r11)
    ((%r12 %r12d %r12b) '%r12) ((%r13 %r13d %r13b) '%r13)
    ((%r14 %r14d %r14b) '%r14) ((%r15 %r15d %r15b) '%r15)
    (else (lir-ver-pmov-norm-sym (lir-ver-pmov-unwrap-reg-or-id s)))))

(define (lir-ver-pmov-unwrap-reg-or-id x)
  (let ((u (lir-ver-pmov-unwrap x)))
    (if (symbol? u) (lir-ver-pmov-norm-sym u) u)))

(define (lir-ver-pmov-rsp? x)
  (eq? (lir-ver-pmov-gpr-fam x) '%rsp))

(define (lir-ver-pmov-loc? x)
  (let ((u (lir-ver-pmov-unwrap-reg-or-id x)))
    (or (symbol? u)
        (and (pair? u) (memq (car u) '(%stack %mem %disp %reg %freg))))))

(define (lir-ver-pmov-norm-loc x)
  (let ((u (lir-ver-pmov-unwrap-reg-or-id x)))
    (cond
      ((symbol? u) u)
      ((and (pair? u) (eq? (car u) '%stack) (pair? (cdr u)))
       (list '%stack (cadr u)))
      ((and (pair? u) (eq? (car u) '%mem) (pair? (cdr u)) (pair? (cddr u)))
       (list '%mem (lir-ver-pmov-norm-loc (cadr u)) (lir-ver-pmov-norm-loc (caddr u))))
      ((and (pair? u) (eq? (car u) '%disp) (pair? (cdr u)) (pair? (cddr u)))
       (list '%disp (lir-ver-pmov-norm-loc (cadr u)) (lir-ver-pmov-norm-loc (caddr u))))
      (else u))))

(define (lir-ver-pmov-is-reg-sym? s)
  (and (symbol? s)
       (or (lir-physical-register-sym? s)
           (memq s '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
                     %tmp0 %tmp1 %tmp2 %tmp3 %hp %hlim %env %fp %sp %ret8
                     %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                     %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
                     %rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
                     %r8 %r9 %r10 %r11 %r12 %r13 %r14 %r15
                     %al %bl %cl %dl %sil %dil %bpl %spl
                     %r8b %r9b %r10b %r11b %r12b %r13b %r14b %r15b
                     %eax %ebx %ecx %edx %esi %edi %ebp %esp
                     %r8d %r9d %r10d %r11d %r12d %r13d %r14d %r15d
                     %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
                     %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15)))))

(define (lir-ver-pmov-is-stor-loc? x)
  (let ((n (lir-ver-pmov-norm-loc x)))
    (or (lir-ver-pmov-is-reg-sym? n)
        (and (pair? n) (memq (car n) '(%stack %mem %disp %reg %freg))))))

(define (lir-ver-pmov-env-ref env loc)
  (let ((n (lir-ver-pmov-norm-loc loc)))
    (let ((hit (assoc n env)))
      (if hit (cdr hit) (cons 'init n)))))

(define (lir-ver-pmov-env-set env loc val)
  (let ((n (lir-ver-pmov-norm-loc loc)))
    (let loop ((xs env) (acc '()) (found? #f))
      (if (null? xs)
          (if found? (reverse acc) (cons (cons n val) (reverse acc)))
          (if (equal? (caar xs) n)
              (loop (cdr xs) (cons (cons n val) acc) #t)
              (loop (cdr xs) (cons (car xs) acc) found?))))))

(define (lir-ver-pmov-eval expr env)
  (let ((n (lir-ver-pmov-norm-loc expr)))
    (cond
      ((integer? n) (cons 'imm n))
      ((and (pair? n) (eq? (car n) '%mem) (pair? (cdr n)) (pair? (cddr n)))
       (list 'mem-val
             (lir-ver-pmov-eval (cadr n) env)
             (lir-ver-pmov-eval (caddr n) env)
             (lir-ver-pmov-env-ref env n)))
      ((and (pair? n) (eq? (car n) '%disp) (pair? (cdr n)) (pair? (cddr n)))
       (list 'disp-val
             (lir-ver-pmov-eval (cadr n) env)
             (lir-ver-pmov-eval (caddr n) env)
             (lir-ver-pmov-env-ref env n)))
      ((lir-ver-pmov-is-stor-loc? n)
       (lir-ver-pmov-env-ref env n))
      (else (cons 'imm n)))))

(define (lir-ver-pmov-collect-sources expr acc)
  (let ((n (lir-ver-pmov-norm-loc expr)))
    (cond
      ((and (pair? n) (memq (car n) '(%mem %disp)) (pair? (cdr n)) (pair? (cddr n)))
       (let* ((a1 (lir-ver-pmov-collect-sources (cadr n) acc))
              (a2 (lir-ver-pmov-collect-sources (caddr n) a1)))
         (if (member n a2) a2 (cons n a2))))
      ((lir-ver-pmov-is-stor-loc? n)
       (if (member n acc) acc (cons n acc)))
      (else acc))))

(define (lir-verify-parallel-move-plan pairs plan allowed-scratches)
  (let ((norm-scratches (map lir-ver-pmov-norm-loc allowed-scratches)))
    (let chk-pairs ((ps pairs) (seen-dsts '()))
      (cond
        ((null? ps)
         (let chk-plan ((st plan))
           (cond
             ((null? st)
              (let* ((expected
                      (map (lambda (p)
                             (cons (lir-ver-pmov-norm-loc (car p))
                                   (lir-ver-pmov-eval (cdr p) '())))
                           pairs))
                     (dst-locs (map car* expected))
                     (final-env
                      (let sim ((steps plan) (env '()))
                        (if (null? steps)
                            env
                            (let* ((md (caar steps))
                                   (ms (cdar steps))
                                   (val (lir-ver-pmov-eval ms env))
                                   (nmd (lir-ver-pmov-norm-loc md)))
                              (sim (cdr steps) (lir-ver-pmov-env-set env nmd val)))))))
                (and
                 ;; 1. Every dst_i equals initial symbolic value of src_i
                 (let check-exp ((es expected))
                   (if (null? es)
                       #t
                       (and (equal? (lir-ver-pmov-env-ref final-env (caar es)) (cdar es))
                            (check-exp (cdr es)))))
                 ;; 2. Every write in plan targets a declared dst or allowed scratch
                 (let check-writes ((steps plan))
                   (if (null? steps)
                       #t
                       (let* ((wloc (lir-ver-pmov-norm-loc (caar steps)))
                              (wfam (lir-ver-pmov-gpr-fam wloc))
                              (allowed-w?
                               (or (member wloc dst-locs)
                                   (member wloc norm-scratches)
                                   (and (lir-ver-pmov-is-reg-sym? wloc)
                                        (let chk-fam ((xs (append dst-locs norm-scratches)))
                                          (and (pair? xs)
                                               (or (and (lir-ver-pmov-is-reg-sym? (car xs))
                                                        (eq? wfam (lir-ver-pmov-gpr-fam (car xs))))
                                                   (chk-fam (cdr xs)))))))))
                         (and allowed-w? (check-writes (cdr steps))))))
                 ;; 3. Every non-dst, non-scratch live source preserves its initial value
                 (let* ((all-srcs
                         (let gather ((ps2 pairs) (acc '()))
                           (if (null? ps2)
                               acc
                               (let* ((a1 (lir-ver-pmov-collect-sources (cdar ps2) acc))
                                      (d (caar ps2)))
                                 (gather (cdr ps2)
                                         (if (and (pair? d) (memq (car d) '(%mem %disp)))
                                             (lir-ver-pmov-collect-sources (cadr d)
                                               (lir-ver-pmov-collect-sources (caddr d) a1))
                                             a1)))))))
                   (let check-live ((ls all-srcs))
                     (if (null? ls)
                         #t
                         (let ((loc (car ls)))
                           (if (or (member loc dst-locs)
                                   (member loc norm-scratches))
                               (check-live (cdr ls))
                               (and (equal? (lir-ver-pmov-env-ref final-env loc) (cons 'init loc))
                                    (check-live (cdr ls)))))))))))
             ((not (pair? (car st))) #f)
             ((lir-ver-pmov-rsp? (caar st)) #f)
             ((equal? (lir-ver-pmov-norm-loc (caar st)) (lir-ver-pmov-norm-loc (cdar st))) #f)
             (else (chk-plan (cdr st))))))
        ((not (pair? (car ps))) #f)
        ((lir-ver-pmov-rsp? (caar ps)) #f)
        (else
         (let ((nd (lir-ver-pmov-norm-loc (caar ps)))
               (nfam (lir-ver-pmov-gpr-fam (caar ps))))
           (if (let dup? ((ds seen-dsts))
                 (and (pair? ds)
                      (or (equal? nd (car ds))
                          (and (lir-ver-pmov-is-reg-sym? nd)
                               (lir-ver-pmov-is-reg-sym? (car ds))
                               (eq? nfam (lir-ver-pmov-gpr-fam (car ds))))
                          (dup? (cdr ds)))))
               #f
               (chk-pairs (cdr ps) (cons nd seen-dsts)))))))))


;;; -----------------------------------------------------------------------
;;; Phase N1 Typed LIR Contract Verification Hook (Issue #1044)
;;; -----------------------------------------------------------------------

(define (lir-verify-function-contract fn-name body-insts)
  (let ((c (axiom-lookup-lir-contract fn-name)))
    (if (not c)
        #t
        (let ((res (axiom-check-lir-meets fn-name body-insts c '())))
          (if (car res) #t #f)))))

;;; =======================================================================
;;; O(V+E) Post-Pass Result Checkers (Issue #1052 / DSN-33-42 §7)
;;; Checkers:
;;;   1. verify-ssa-dominance-and-phis (Cooper-Harvey-Kennedy dominators + SSA defs + block args)
;;;   2. verify-regalloc-equivalence    (Rideau & Leroy symbolic location-map check)
;;;   3. verify-safepoint-stackmaps     (Backward stack-slot liveness vs bitmap coverage)
;;; All helpers maintain Zero Local `set!` and bounded O(V+E) complexity (CWE-400).
;;; =======================================================================

(define (ppc-function-list prog)
  (cond
    ((not (pair? prog)) '())
    ((eq? (car prog) '%lir-program)
     (let* ((fc (assq '%lir-functions (cdr prog)))
            (fns (if fc (cdr fc) '()))
            (mc (assq '%lir-main (cdr prog))))
       (if mc (append fns (list mc)) fns)))
    ((memq (car prog) '(%lir-function %lir-main %func))
     (list prog))
    (else '())))

(define (ppc-fn-name fn)
  (if (and (pair? fn) (eq? (car fn) '%lir-main))
      '%lir-main
      (if (and (pair? fn) (pair? (cdr fn))) (cadr fn) '%unnamed)))

(define (ppc-fn-params fn)
  (if (and (pair? fn) (eq? (car fn) '%lir-function))
      (let ((pc (assq 'params (cddr fn))))
        (if pc (cadr pc) '()))
      '()))

(define (ppc-fn-body fn)
  (let ((bc (assq 'body (if (eq? (car fn) '%lir-main) (cdr fn) (cddr fn)))))
    (if bc (cdr bc) '())))

(define (ppc-normalize-phys-reg s)
  (case s
    ((rax eax ax al ah %ret %ret8) '%ret)
    ((rbx ebx bx bl bh %tmp2) '%tmp2)
    ((rcx ecx cx cl ch %arg3) '%arg3)
    ((rdx edx dx dl dh %arg2) '%arg2)
    ((rsi esi si sil %arg1) '%arg1)
    ((rdi edi di dil %arg0) '%arg0)
    ((rbp ebp bp bpl %fp) '%fp)
    ((rsp esp sp spl %sp) '%sp)
    ((r8 r8d r8w r8b %arg4) '%arg4)
    ((r9 r9d r9w r9b %arg5) '%arg5)
    ((r10 r10d r10w r10b %tmp0) '%tmp0)
    ((r11 r11d r11w r11b %tmp1) '%tmp1)
    ((r12 r12d r12w r12b %hp) '%hp)
    ((r13 r13d r13w r13b %env) '%env)
    ((r14 r14d r14w r14b %hlim) '%hlim)
    ((r15 r15d r15w r15b %tmp3) '%tmp3)
    ((xmm0 %f0) '%f0) ((xmm1 %f1) '%f1) ((xmm2 %f2) '%f2) ((xmm3 %f3) '%f3)
    ((xmm4 %f4) '%f4) ((xmm5 %f5) '%f5) ((xmm6 %f6) '%f6) ((xmm7 %f7) '%f7)
    ((xmm8 %f8) '%f8) ((xmm9 %f9) '%f9) ((xmm10 %f10) '%f10) ((xmm11 %f11) '%f11)
    ((xmm12 %f12) '%f12) ((xmm13 %f13) '%f13) ((xmm14 %f14) '%f14) ((xmm15 %f15) '%f15)
    (else #f)))

(define (ppc-caller-saved-phys? reg)
  (memq (ppc-normalize-phys-reg reg)
        '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5 %tmp0 %tmp1
          %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
          %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15)))

;;; --- SSA Bit-Width / Type-Class Helpers (Issue #1294) ---

(define (ppc-ssa-norm-ty ty)
  (case ty
    ((bool) 'bool)
    ((i8 u8) 'i8)
    ((i16 u16) 'i16)
    ((i32 u32) 'i32)
    ((i64 u64 ptr raw-bits) 'i64)
    ((f32) 'f32)
    ((f64) 'f64)
    ((f80) 'f80)
    ((v128) 'v128)
    ((scheme-val) 'scheme-val)
    (else #f)))

(define (ppc-ssa-param-type p)
  (cond
    ((and (pair? p) (eq? (car p) '%reg) (>= (length p) 3))
     (ppc-ssa-norm-ty (cadr p)))
    ((and (pair? p) (eq? (car p) '%freg))
     'f64)
    (else #f)))

(define (ppc-ssa-operand-type opnd vreg-tbl)
  (cond
    ((and (pair? opnd) (eq? (car opnd) '%reg))
     (cond
       ((>= (length opnd) 3)
        (let ((nt (ppc-ssa-norm-ty (cadr opnd))))
          (if nt nt
              (if (symbol? (caddr opnd))
                  (symbol-hash-table-ref vreg-tbl (caddr opnd) #f)
                  #f))))
       ((pair? (cdr opnd))
        (if (symbol? (cadr opnd))
            (symbol-hash-table-ref vreg-tbl (cadr opnd) #f)
            #f))
       (else #f)))
    ((and (pair? opnd) (eq? (car opnd) '%freg))
     'f64)
    ((and (pair? opnd) (eq? (car opnd) '%vreg) (pair? (cdr opnd)) (symbol? (cadr opnd)))
     (symbol-hash-table-ref vreg-tbl (cadr opnd) #f))
    ((symbol? opnd)
     (let ((pr (ppc-normalize-phys-reg opnd)))
       (if pr
           (if (memq pr '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                          %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))
               'f64
               'gpr)
           (symbol-hash-table-ref vreg-tbl opnd #f))))
    ((and (real? opnd) (inexact? opnd))
     'f64)
    (else #f)))

(define (ppc-ssa-types-compatible? aty pty)
  (cond
    ((or (not aty) (not pty)) #t)
    ((eq? aty pty) #t)
    ((eq? aty 'gpr) (not (memq pty '(f32 f64))))
    ((eq? pty 'gpr) (not (memq aty '(f32 f64))))
    (else #f)))

(define (ppc-ssa-inst-def-type inst vreg-tbl)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((memq op '(%load-typed %sext %zext %trunc %fpext %fptrunc))
           (if (>= (length inst) 4)
               (ppc-ssa-norm-ty (cadr inst))
               #f))
          ((memq op '(%fadd %fsub %fmul %fdiv))
           (if (and (>= (length inst) 4) (symbol? (cadr inst)) (ppc-ssa-norm-ty (cadr inst)))
               (ppc-ssa-norm-ty (cadr inst))
               'f64))
          ((memq op '(%fmov %sitofp %uitofp %bitcast-i64-to-f64 %f80-to-f64 %f80-to-f32
                      %vload-128 %vmov-128 %vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
                      %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
                      %vxor-128 %vand-128 %vor-128 %vpack-f64x2 %vextract-f64x2
                      %vsplat-i32x4 %vsplat-i64x2))
           'f64)
          ((memq op '(%fptosi %fptoui %bitcast-f64-to-i64 %f80-to-i64 %f80-to-u64 %f80-cmp))
           'i64)
          ((and (eq? op '%mov) (>= (length inst) 3))
           (ppc-ssa-operand-type (caddr inst) vreg-tbl))
          ((and (eq? op '%copy) (>= (length inst) 3))
           (ppc-ssa-operand-type (caddr inst) vreg-tbl))
          (else #f)))))

(define (ppc-inst-jump-edge-args inst)
  ;; Returns list of (target-lbl arg-list-or-#f) for block-arg type parity checking
  (if (not (pair? inst))
      '()
      (let ((op (car inst)))
        (cond
          ((or (eq? op '%jump) (eq? op '%jmp))
           (list (list (cadr inst)
                       (if (and (>= (length inst) 3) (list? (caddr inst))) (caddr inst) '()))))
          ((eq? op '%jump-if-false)
           (list (list (caddr inst)
                       (if (and (>= (length inst) 4) (list? (cadddr inst))) (cadddr inst) #f))))
          ((eq? op '%jump-if)
           (list (list (caddr inst) (cadddr inst))
                 (list (car (cddddr inst)) (cadr (cddddr inst)))))
          ((and (eq? op '%br) (>= (length inst) 6))
           (list (list (caddr inst) (if (list? (cadddr inst)) (cadddr inst) #f))
                 (list (car (cddddr inst))
                       (if (list? (cadr (cddddr inst))) (cadr (cddddr inst)) #f))))
          ((eq? op '%switch)
           (let* ((def-lbl (caddr inst))
                  (def-args (if (and (= (length inst) 5) (list? (cadddr inst))) (cadddr inst) #f))
                  (cases (if (= (length inst) 5) (car (cddddr inst)) (cadddr inst))))
             (cons (list def-lbl def-args)
                   (map (lambda (c)
                          (list (cadr c)
                                (if (and (= (length c) 3) (list? (caddr c))) (caddr c) #f)))
                        cases))))
          (else '())))))

;;; --- Virtual Register Extraction (SSA Dominance & Phis) ---

(define (ppc-operand-vreg opnd)
  (cond
    ((and (pair? opnd) (memq (car opnd) '(%reg %vreg %freg)) (pair? (cdr opnd)))
     (let ((inner (if (pair? (cddr opnd)) (caddr opnd) (cadr opnd))))
       (if (and (symbol? inner) (not (ppc-normalize-phys-reg inner)))
           inner
           #f)))
    ((and (symbol? opnd)
          (not (memq opnd '(%ret %ret8 %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
                            %tmp0 %tmp1 %tmp2 %tmp3 %hp %hlim %env %fp %sp %flags
                            %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                            %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
                            i8 i16 i32 i64 u8 u16 u32 u64 f32 f64 ptr raw-bits scheme-val)))
          (not (ppc-normalize-phys-reg opnd)))
     ;; Symbols with %v* / v* / t* in %block params or (%reg sym) forms are handled explicitly;
     ;; bare symbols inside (%reg v0) are extracted by the pair branch above.
     #f)
    (else #f)))

(define (ppc-param-vreg p)
  (let ((v (ppc-operand-vreg p)))
    (if v v (if (and (symbol? p) (not (ppc-normalize-phys-reg p))) p #f))))

(define (ppc-collect-vregs-in-expr x acc)
  (cond
    ((null? x) acc)
    ((pair? x)
     (let ((v (ppc-operand-vreg x)))
       (if v
           (if (memq v acc) acc (cons v acc))
           (ppc-collect-vregs-in-expr (car x) (ppc-collect-vregs-in-expr (cdr x) acc)))))
    (else acc)))

(define (ppc-inst-ssa-def-vreg inst)
  ;; Returns defined vreg symbol or #f (supporting both (op dst ...) and (op ty dst ...))
  (if (not (and (pair? inst) (pair? (cdr inst))))
      #f
      (let ((op (car inst)))
        (cond
          ((memq op '(%mov %fmov %add %sub %imul %div %idiv %udiv %urem
                      %bit-and %bit-or %bit-xor %shl %shr %sar
                      %load %load-byte-zx %alloc %alloc-stack
                      %managed-alloc %managed-alloc-stack
                      %box-fixnum %unbox-fixnum %box-flonum %unbox-flonum
                      %managed-box %managed-unbox %phi %copy
                      %set-boolean %setb %setbe %seta %setae %code-ref %blockaddr %str-ref
                      %global-ref %global-addr %c-tls-addr %sitofp %uitofp %fptosi %fptoui
                      %bitcast-f64-to-i64 %bitcast-i64-to-f64
                      %f80-to-f64 %f80-to-f32 %f80-to-i64 %f80-to-u64
                      %vload-128 %vmov-128 %vpack-f64x2 %vextract-f64x2
                      %vsplat-i32x4 %vsplat-i64x2))
           (ppc-operand-vreg (cadr inst)))
          ((eq? op '%f80-cmp)
           (if (>= (length inst) 3) (ppc-operand-vreg (caddr inst)) #f))
          ((memq op '(%sext %zext %trunc %load-typed %fadd %fsub %fmul %fdiv))
           (if (and (>= (length inst) 4) (symbol? (cadr inst)) (not (ppc-operand-vreg (cadr inst))))
               (ppc-operand-vreg (caddr inst))
               (ppc-operand-vreg (cadr inst))))
          (else #f)))))

(define (ppc-inst-ssa-use-vregs inst)
  (if (not (pair? inst))
      '()
      (let ((op (car inst))
            (def (ppc-inst-ssa-def-vreg inst)))
        (cond
          ((memq op '(%block %label %loc %nop)) '())
          ((memq op '(%jump %jmp))
           (if (and (>= (length inst) 3) (list? (caddr inst)))
               (ppc-collect-vregs-in-expr (caddr inst) '())
               '()))
          ((eq? op '%jump-if-false)
           (ppc-collect-vregs-in-expr
            (list (cadr inst) (if (and (>= (length inst) 4) (list? (cadddr inst))) (cadddr inst) '()))
            '()))
          ((eq? op '%jump-if)
           (ppc-collect-vregs-in-expr
            (list (cadr inst) (cadddr inst)
                  (if (>= (length inst) 6) (cadr (cddddr inst)) '()))
            '()))
          ((eq? op '%switch)
           (ppc-collect-vregs-in-expr (cdr inst) '()))
          (else
           (let* ((rest (if def
                            (if (and (memq op '(%sext %zext %trunc %load-typed %fadd %fsub %fmul %fdiv))
                                     (>= (length inst) 4)
                                     (symbol? (cadr inst))
                                     (not (ppc-operand-vreg (cadr inst))))
                                (cdddr inst)
                                (cddr inst))
                            (cdr inst))))
             (ppc-collect-vregs-in-expr rest '())))))))

;;; Extract jump edges for a block: list of (target-lbl arg-count-or-#f raw-inst)
(define (ppc-inst-jump-edges inst)
  (if (not (pair? inst))
      '()
      (let ((op (car inst)))
        (cond
          ((or (eq? op '%jump) (eq? op '%jmp))
           (list (list (cadr inst)
                       (if (and (>= (length inst) 3) (list? (caddr inst))) (length (caddr inst)) 0)
                       inst)))
          ((eq? op '%direct-jump)
           (list (list (cadr inst) #f inst)))
          ((or (eq? op '%jump-cond) (eq? op '%jump-if-zero))
           (list (list (if (eq? op '%jump-cond) (caddr inst) (cadr inst)) #f inst)))
          ((eq? op '%jump-if-false)
           (list (list (caddr inst)
                       (if (and (>= (length inst) 4) (list? (cadddr inst))) (length (cadddr inst)) #f)
                       inst)))
          ((eq? op '%jump-if)
           (list (list (caddr inst) (length (cadddr inst)) inst)
                 (list (car (cddddr inst)) (length (cadr (cddddr inst))) inst)))
          ((eq? op '%br)
           (cond
             ((>= (length inst) 6)
              (list (list (caddr inst) (if (list? (cadddr inst)) (length (cadddr inst)) #f) inst)
                    (list (car (cddddr inst))
                          (if (list? (cadr (cddddr inst))) (length (cadr (cddddr inst))) #f)
                          inst)))
             ((>= (length inst) 4)
              (list (list (caddr inst) #f inst)
                    (list (cadddr inst) #f inst)))
             (else '())))
          ((eq? op '%switch)
           (let* ((def-lbl (caddr inst))
                  (def-args (if (and (= (length inst) 5) (list? (cadddr inst))) (cadddr inst) #f))
                  (cases (if (= (length inst) 5) (car (cddddr inst)) (cadddr inst))))
             (cons (list def-lbl (if def-args (length def-args) #f) inst)
                   (map (lambda (c)
                          (list (cadr c)
                                (if (and (= (length c) 3) (list? (caddr c))) (length (caddr c)) #f)
                                inst))
                        cases))))
          (else '())))))

(define (ppc-inst-unconditional-term? inst)
  (and (pair? inst)
       (memq (car inst) '(%jump %jmp %direct-jump %jump-if %br %return %ret %raise %switch))))

(define (ppc-chk-intersect idom-vec rpo-num-vec b1 b2)
  (let loop ((f1 b1) (f2 b2))
    (if (= f1 f2)
        f1
        (cond
          ((> (vector-ref rpo-num-vec f1) (vector-ref rpo-num-vec f2))
           (let ((nxt (vector-ref idom-vec f1)))
             (if nxt (loop nxt f2) f2)))
          ((> (vector-ref rpo-num-vec f2) (vector-ref rpo-num-vec f1))
           (let ((nxt (vector-ref idom-vec f2)))
             (if nxt (loop f1 nxt) f1)))
          (else f1)))))

(define (ppc-dominates? idom-vec d u max-steps)
  (let loop ((cur u) (steps 0))
    (cond
      ((= cur d) #t)
      ((or (= cur 0) (> steps max-steps)) #f)
      (else
       (let ((nxt (vector-ref idom-vec cur)))
         (if (and nxt (not (= nxt cur)))
             (loop nxt (+ steps 1))
             #f))))))

(define (ppc-verify-fn-ssa fn total-blocks-box total-defs-box)
  (let* ((fname (ppc-fn-name fn))
         (body (ppc-fn-body fn))
         (blocks
          (let collect ((xs body) (acc '()))
            (if (null? xs)
                (reverse acc)
                (let ((inst (car xs)))
                  (if (and (pair? inst) (eq? (car inst) '%block) (>= (length inst) 3))
                      (collect (cdr xs) (cons (list (cadr inst) (caddr inst) (cdddr inst)) acc))
                      (collect (cdr xs) acc)))))))
    (if (null? blocks)
        #t
        (let* ((n (length blocks))
               (blk-vec (list->vector blocks))
               (lbl->idx (make-symbol-hash-table (lir-max2 16 (* 2 n))))
               (arity-vec (make-vector n 0))
               (preds-vec (make-vector n '()))
               (succs-vec (make-vector n '()))
               (err-box (cons #f '())))
          (set-car! total-blocks-box (+ (car total-blocks-box) n))
          ;; Step 1: O(V) index table
          (let init-i ((i 0))
            (if (< i n)
                (let ((blk (vector-ref blk-vec i)))
                  (symbol-hash-table-put! lbl->idx (car blk) i)
                  (vector-set! arity-vec i (length (cadr blk)))
                  (init-i (+ i 1)))))
          ;; Step 2: O(V+E) CFG edges + block-arg arity parity
          (let edge-loop ((i 0))
            (if (and (< i n) (not (car err-box)))
                (let* ((insts (caddr (vector-ref blk-vec i)))
                       (has-term-box (cons #f '())))
                  (let scan-insts ((is insts))
                    (if (and (pair? is) (not (car err-box)))
                        (let ((inst (car is)))
                          (if (ppc-inst-unconditional-term? inst)
                              (set-car! has-term-box #t))
                          (for-each
                           (lambda (edge)
                             (if (not (car err-box))
                                 (let* ((tlbl (car edge))
                                        (argc (cadr edge))
                                        (tidx (symbol-hash-table-ref lbl->idx tlbl #f)))
                                   (if tidx
                                       (begin
                                         (if (and argc (not (= argc (vector-ref arity-vec tidx))))
                                             (set-car! err-box
                                                       (list 'ssa-phi-arity-mismatch
                                                             (list fname (car (vector-ref blk-vec i)) tlbl
                                                                   'expected (vector-ref arity-vec tidx) 'got argc))))
                                         (if (not (memq tidx (vector-ref succs-vec i)))
                                             (vector-set! succs-vec i (cons tidx (vector-ref succs-vec i))))
                                         (if (not (memq i (vector-ref preds-vec tidx)))
                                             (vector-set! preds-vec tidx (cons i (vector-ref preds-vec tidx)))))))))
                           (ppc-inst-jump-edges inst))
                          (scan-insts (cdr is)))))
                  (if (and (not (car err-box))
                           (not (car has-term-box))
                           (< (+ i 1) n))
                      (let ((nxt (+ i 1)))
                        (if (not (memq nxt (vector-ref succs-vec i)))
                            (vector-set! succs-vec i (cons nxt (vector-ref succs-vec i))))
                        (if (not (memq i (vector-ref preds-vec nxt)))
                            (vector-set! preds-vec nxt (cons i (vector-ref preds-vec nxt))))))
                  (edge-loop (+ i 1)))))
          (if (car err-box)
              (car err-box)
              ;; Step 3: DFS RPO + Cooper-Harvey-Kennedy immediate dominators in O(V+E)
              (let* ((visited (make-vector n #f))
                     (post-box (cons '() '()))
                     (rpo-num-vec (make-vector n #f))
                     (idom-vec (make-vector n #f)))
                (define (dfs b)
                  (vector-set! visited b #t)
                  (for-each (lambda (s)
                              (if (not (vector-ref visited s))
                                  (dfs s)))
                            (reverse (vector-ref succs-vec b)))
                  (set-car! post-box (cons b (car post-box))))
                (dfs 0)
                (let* ((rpo-list (car post-box))
                       (rpo-len (length rpo-list)))
                  (let mark ((rs rpo-list) (k 0))
                    (if (pair? rs)
                        (begin
                          (vector-set! rpo-num-vec (car rs) k)
                          (mark (cdr rs) (+ k 1)))))
                  (vector-set! idom-vec 0 0)
                  (let ((max-iter (+ 16 (* 4 n))))
                    (let fix ((iter 0))
                      (if (< iter max-iter)
                          (let ((chg-box (cons #f '())))
                            (for-each
                             (lambda (b)
                               (if (not (= b 0))
                                   (let ((new-idom-box (cons #f '())))
                                     (for-each
                                      (lambda (p)
                                        (if (vector-ref idom-vec p)
                                            (if (not (car new-idom-box))
                                                (set-car! new-idom-box p)
                                                (set-car! new-idom-box
                                                          (ppc-chk-intersect idom-vec rpo-num-vec p (car new-idom-box))))))
                                      (vector-ref preds-vec b))
                                     (if (and (car new-idom-box)
                                              (not (eqv? (car new-idom-box) (vector-ref idom-vec b))))
                                         (begin
                                           (vector-set! idom-vec b (car new-idom-box))
                                           (set-car! chg-box #t))))))
                             (cdr rpo-list))
                            (if (car chg-box) (fix (+ iter 1)))))))
                  ;; Step 4: Single-def, strict dominance & block-arg width/type parity in O(V + |insts|)
                  (let ((def-tbl (make-symbol-hash-table (lir-max2 32 (* 4 n))))
                        (type-tbl (make-symbol-hash-table (lir-max2 32 (* 4 n)))))
                    (for-each
                     (lambda (p)
                       (let ((pv (ppc-param-vreg p))
                             (pt (ppc-ssa-param-type p)))
                         (if pv
                             (begin
                               (set-car! total-defs-box (+ (car total-defs-box) 1))
                               (symbol-hash-table-put! def-tbl pv (cons 0 -2))
                               (if pt (symbol-hash-table-put! type-tbl pv pt))))))
                     (ppc-fn-params fn))
                    ;; Pass A: record definitions, types & reject duplicate defs
                    (let def-blk ((i 0))
                      (if (and (< i n) (not (car err-box)))
                          (let* ((blk (vector-ref blk-vec i))
                                 (params (cadr blk))
                                 (insts (caddr blk)))
                            (for-each
                             (lambda (p)
                               (let ((pv (ppc-param-vreg p))
                                     (pt (ppc-ssa-param-type p)))
                                 (if (and pv (not (car err-box)))
                                     (if (symbol-hash-table-ref def-tbl pv #f)
                                         (set-car! err-box (list 'ssa-duplicate-def (list fname (car blk) pv)))
                                         (begin
                                           (set-car! total-defs-box (+ (car total-defs-box) 1))
                                           (symbol-hash-table-put! def-tbl pv (cons i -1))
                                           (if pt (symbol-hash-table-put! type-tbl pv pt)))))))
                             params)
                            (let def-inst ((is insts) (step 0))
                              (if (and (pair? is) (not (car err-box)))
                                  (let* ((inst (car is))
                                         (dv (ppc-inst-ssa-def-vreg inst)))
                                    (if dv
                                        (if (symbol-hash-table-ref def-tbl dv #f)
                                            (set-car! err-box (list 'ssa-duplicate-def (list fname (car blk) dv)))
                                            (let ((dt (ppc-ssa-inst-def-type inst type-tbl)))
                                              (set-car! total-defs-box (+ (car total-defs-box) 1))
                                              (symbol-hash-table-put! def-tbl dv (cons i step))
                                              (if dt (symbol-hash-table-put! type-tbl dv dt)))))
                                    (def-inst (cdr is) (+ step 1)))))
                            (def-blk (+ i 1)))))
                    (if (car err-box)
                        (car err-box)
                        ;; Pass B: check strict dominance & block-arg bit-width/type-class parity
                        (begin
                          (let use-blk ((i 0))
                            (if (and (< i n) (not (car err-box)))
                                (if (vector-ref rpo-num-vec i)
                                    (let* ((blk (vector-ref blk-vec i))
                                           (insts (caddr blk)))
                                      (let use-inst ((is insts) (step 0))
                                        (if (and (pair? is) (not (car err-box)))
                                            (let ((inst (car is)))
                                              (for-each
                                               (lambda (uv)
                                                 (if (not (car err-box))
                                                     (let ((dinfo (symbol-hash-table-ref def-tbl uv #f)))
                                                       (cond
                                                         ((not dinfo)
                                                          (set-car! err-box
                                                                    (list 'ssa-dominance-violation
                                                                          (list fname (car blk) uv 'undefined))))
                                                         ((= (car dinfo) i)
                                                          (if (>= (cdr dinfo) step)
                                                              (set-car! err-box
                                                                        (list 'ssa-dominance-violation
                                                                              (list fname (car blk) uv 'use-before-def)))))
                                                         ((not (ppc-dominates? idom-vec (car dinfo) i rpo-len))
                                                          (set-car! err-box
                                                                    (list 'ssa-dominance-violation
                                                                          (list fname (car blk) uv 'def-block
                                                                                (car (vector-ref blk-vec (car dinfo)))
                                                                                'does-not-dominate (car blk)))))))))
                                               (ppc-inst-ssa-use-vregs inst))
                                              ;; Check block-arg bit-width / type-class parity on jump edges
                                              (if (not (car err-box))
                                                  (for-each
                                                   (lambda (ea)
                                                     (if (and (not (car err-box)) (list? (cadr ea)))
                                                         (let ((tidx (symbol-hash-table-ref lbl->idx (car ea) #f)))
                                                           (if tidx
                                                               (let ((tparams (cadr (vector-ref blk-vec tidx))))
                                                                 (let ploop ((as (cadr ea)) (ps tparams))
                                                                   (if (and (pair? as) (pair? ps) (not (car err-box)))
                                                                       (let ((aty (ppc-ssa-operand-type (car as) type-tbl))
                                                                             (pty (ppc-ssa-param-type (car ps))))
                                                                         (if (not (ppc-ssa-types-compatible? aty pty))
                                                                             (set-car! err-box
                                                                                       (list 'ssa-phi-width-mismatch
                                                                                             (list fname (car blk) (car ea)
                                                                                                   (car as) aty pty)))
                                                                             (ploop (cdr as) (cdr ps)))))))))))
                                                   (ppc-inst-jump-edge-args inst)))
                                              (use-inst (cdr is) (+ step 1)))))
                                      (use-blk (+ i 1)))
                                    (use-blk (+ i 1)))))
                          (if (car err-box) (car err-box) #t)))))))))))

(define (verify-ssa-dominance-and-phis prog)
  (let* ((fns (ppc-function-list prog))
         (total-blocks-box (cons 0 '()))
         (total-defs-box (cons 0 '())))
    (let loop ((fs fns))
      (if (null? fs)
          (list #t 'ok (list (cons 'blocks (car total-blocks-box))
                             (cons 'defs (car total-defs-box))))
          (let ((res (ppc-verify-fn-ssa (car fs) total-blocks-box total-defs-box)))
            (if (eq? res #t)
                (loop (cdr fs))
                (list #f (car res) (cadr res))))))))

;;; --- 1b. mem2reg Non-Escaped Scalar Promotion Checker (Issue #1294) ---

(define (ppc-m2r-collect-expr-escapes expr acc)
  (cond
    ((not (pair? expr)) acc)
    ((and (eq? (car expr) '%stack) (>= (length expr) 2)
          (integer? (cadr expr)) (< (cadr expr) 0))
     (if (memv (cadr expr) acc) acc (cons (cadr expr) acc)))
    ((and (memq (car expr) '(%disp %mem)) (>= (length expr) 3)
          (eq? (ppc-normalize-phys-reg (cadr expr)) '%sp)
          (integer? (caddr expr)) (< (caddr expr) 0))
     (if (memv (caddr expr) acc) acc (cons (caddr expr) acc)))
    (else
     (ppc-m2r-collect-expr-escapes (car expr)
       (ppc-m2r-collect-expr-escapes (cdr expr) acc)))))

(define (ppc-m2r-inst-sp-slot inst)
  (cond
    ((not (pair? inst)) #f)
    ((and (memq (car inst) '(%store %store-byte)) (>= (length inst) 4)
          (eq? (ppc-normalize-phys-reg (cadr inst)) '%sp)
          (integer? (caddr inst)) (< (caddr inst) 0))
     (caddr inst))
    ((and (eq? (car inst) '%store-typed) (>= (length inst) 5)
          (eq? (ppc-normalize-phys-reg (caddr inst)) '%sp)
          (integer? (cadddr inst)) (< (cadddr inst) 0))
     (cadddr inst))
    ((and (memq (car inst) '(%load %load-byte-zx)) (>= (length inst) 4)
          (eq? (ppc-normalize-phys-reg (caddr inst)) '%sp)
          (integer? (cadddr inst)) (< (cadddr inst) 0))
     (cadddr inst))
    ((and (eq? (car inst) '%load-typed) (>= (length inst) 5)
          (eq? (ppc-normalize-phys-reg (cadddr inst)) '%sp)
          (integer? (list-ref inst 4)) (< (list-ref inst 4) 0))
     (list-ref inst 4))
    (else #f)))

(define (ppc-m2r-collect-escaped-slots body)
  (let loop ((xs body) (acc '()))
    (if (null? xs)
        acc
        (let ((inst (car xs)))
          (cond
            ((and (pair? inst) (eq? (car inst) '%lea) (>= (length inst) 4)
                  (eq? (ppc-normalize-phys-reg (caddr inst)) '%sp)
                  (integer? (cadddr inst)) (< (cadddr inst) 0))
             (let ((off (cadddr inst)))
               (loop (cdr xs) (if (memv off acc) acc (cons off acc)))))
            ((and (pair? inst) (eq? (car inst) '%mov) (= (length inst) 3)
                  (eq? (ppc-normalize-phys-reg (caddr inst)) '%sp)
                  (not (eq? (ppc-normalize-phys-reg (cadr inst)) '%sp))
                  (pair? (cdr xs))
                  (let ((nxt (cadr xs)))
                    (and (pair? nxt)
                         (memq (car nxt) '(%add %sub %raw-add %raw-sub))
                         (= (length nxt) 3)
                         (equal? (cadr nxt) (cadr inst))
                         (integer? (caddr nxt)))))
             (let* ((nxt (cadr xs))
                    (off (if (memq (car nxt) '(%sub %raw-sub))
                             (- 0 (caddr nxt))
                             (caddr nxt)))
                    (nacc (if (and (< off 0) (not (memv off acc))) (cons off acc) acc)))
               (loop (cddr xs) nacc)))
            (else
             (let ((nacc (if (pair? inst)
                             (ppc-m2r-collect-expr-escapes (cdr inst) acc)
                             acc)))
               (loop (cdr xs) nacc))))))))

(define (ppc-m2r-collect-sp-access-slots body)
  (let loop ((xs body) (acc '()))
    (if (null? xs)
        acc
        (let ((slot (ppc-m2r-inst-sp-slot (car xs))))
          (loop (cdr xs)
                (if (and slot (not (memv slot acc))) (cons slot acc) acc))))))

(define (verify-mem2reg-no-escaped-promotion pre-prog post-prog)
  (if (not (and (pair? pre-prog) (eq? (car pre-prog) '%lir-program)
                (pair? post-prog) (eq? (car post-prog) '%lir-program)))
      (list #t 'ok (list (cons 'checked-escaped 0)))
      (let* ((pre-fns (ppc-function-list pre-prog))
             (post-fns (ppc-function-list post-prog))
             (checked-box (cons 0 '())))
        (let flist ((pfs pre-fns))
          (if (null? pfs)
              (list #t 'ok (list (cons 'checked-escaped (car checked-box))))
              (let* ((prefn (car pfs))
                     (fname (ppc-fn-name prefn))
                     (postfn (let find-fn ((xs post-fns))
                               (and (pair? xs)
                                    (if (eq? (ppc-fn-name (car xs)) fname)
                                        (car xs)
                                        (find-fn (cdr xs)))))))
                (if (not postfn)
                    (flist (cdr pfs))
                    (let* ((pre-body (ppc-fn-body prefn))
                           (post-body (ppc-fn-body postfn))
                           (esc (ppc-m2r-collect-escaped-slots pre-body)))
                      (if (null? esc)
                          (flist (cdr pfs))
                          (let ((pre-mem (ppc-m2r-collect-sp-access-slots pre-body))
                                (post-mem (ppc-m2r-collect-sp-access-slots post-body)))
                            (let sloop ((es esc))
                              (if (null? es)
                                  (flist (cdr pfs))
                                  (let ((off (car es)))
                                    (if (memv off pre-mem)
                                        (begin
                                          (set-car! checked-box (+ (car checked-box) 1))
                                          (if (not (memv off post-mem))
                                              (list #f 'mem2reg-escaped-slot-promoted
                                                    (list fname off))
                                              (sloop (cdr es))))
                                        (sloop (cdr es))))))))))))))))

;;; --- 2. Regalloc Post-Pass Equivalence Checker (Rideau & Leroy CC 2010 + Issue #1294) ---

(define (ppc-fn-managed-mode? pre-insts post-insts)
  (if (car *lir-c99-mode*)
      #f
      (let ((has-typed-box (cons #f '()))
            (has-managed-box (cons #f '())))
        (let scan ((xs (append pre-insts post-insts)))
          (if (pair? xs)
              (let ((inst (car xs)))
                (if (pair? inst)
                    (cond
                      ((memq (car inst) '(%load-typed %store-typed))
                       (set-car! has-typed-box #t))
                      ((memq (car inst) '(%alloc %managed-alloc %call-closure %safepoint %safepoint-poll %managed-safepoint-poll))
                       (set-car! has-managed-box #t))))
                (scan (cdr xs)))))
        (or (car has-managed-box) (not (car has-typed-box))))))

(define (ppc-gc-wb-clobber-regs inst managed?)
  ;; Issue #989 / #1294: In managed mode, (%store base off src) with non-integer src
  ;; emits proteus_gc_write_barrier slow path when off is -1/7/%arg3/(%sib ...).
  (if (or (not managed?)
          (not (pair? inst))
          (not (eq? (car inst) '%store))
          (< (length inst) 4))
      '()
      (let* ((base-pr (ppc-normalize-phys-reg (cadr inst)))
             (off (caddr inst))
             (src (cadddr inst)))
        (if (or (not base-pr)
                (memq base-pr '(%sp %fp))
                (integer? src))
            '()
            (cond
              ((or (equal? off -1) (equal? off 7))
               '(%arg2))
              ((or (eq? (ppc-normalize-phys-reg off) '%arg3)
                   (and (pair? off) (eq? (car off) '%sib)))
               '(%arg2 %ret))
              (else '()))))))

(define (ppc-take-n xs n)
  (let loop ((cur xs) (k n) (acc '()))
    (if (or (null? cur) (<= k 0))
        (reverse acc)
        (loop (cdr cur) (- k 1) (cons (car cur) acc)))))

(define (ppc-call-abi-live-arg-regs inst)
  ;; Decodes 5th operand abi_info bitmask: bits 0..3 GPR argc, bit 4 al-live?, bits 5..8 XMM fargc.
  (if (not (and (pair? inst)
                (memq (car inst) '(%direct-call %c-call %call-foreign %call-indirect))
                (>= (length inst) 5)
                (integer? (list-ref inst 4))))
      '()
      (let* ((abi (list-ref inst 4))
             (argc (let ((a (modulo abi 16))) (if (> a 6) 6 a)))
             (al-live? (= (modulo (quotient abi 16) 2) 1))
             (fargc (let ((f (modulo (quotient abi 32) 16))) (if (> f 8) 8 f)))
             (gpr-args (ppc-take-n '(%arg0 %arg1 %arg2 %arg3 %arg4 %arg5) argc))
             (xmm-args (ppc-take-n '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7) fargc))
             (al-list (if al-live? '(%ret) '())))
        (append gpr-args (append al-list xmm-args)))))

(define (ppc-remove-regs xs drop-rs)
  (let loop ((cur xs) (acc '()))
    (if (null? cur)
        (reverse acc)
        (loop (cdr cur)
              (if (memq (car cur) drop-rs) acc (cons (car cur) acc))))))

(define (ppc-sp-store-match inst)
  ;; Matches (%store %sp off src) or (%store-typed ty %sp off src) -> (cons off src) or #f
  (and (pair? inst)
       (cond
         ((and (eq? (car inst) '%store) (= (length inst) 4)
               (eq? (cadr inst) '%sp) (integer? (caddr inst)))
          (cons (caddr inst) (cadddr inst)))
         ((and (eq? (car inst) '%store-typed) (= (length inst) 5)
               (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
          (cons (cadddr inst) (list-ref inst 4)))
         (else #f))))

(define (ppc-sp-load-match inst)
  ;; Matches (%load dst %sp off) or (%load-typed ty dst %sp off) -> (cons off dst) or #f
  (and (pair? inst)
       (cond
         ((and (eq? (car inst) '%load) (= (length inst) 4)
               (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
          (cons (cadddr inst) (cadr inst)))
         ((and (eq? (car inst) '%load-typed) (= (length inst) 5)
               (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)))
          (cons (list-ref inst 4) (cadr (cdr inst))))
         (else #f))))

(define (ppc-call-or-gc-inst? inst)
  (and (pair? inst)
       (or (memq (car inst) '(%direct-call %call-closure %c-call %syscall %alloc %managed-alloc))
           (lir-osal-op? (car inst)))))

(define (ppc-inst-write-regs inst)
  (if (not (pair? inst))
      '()
      (let ((op (car inst)))
        (cond
          ((memq op '(%label %block %loc %nop %store %store-typed %store-byte
                      %cmp %raw-cmp %test %jump %jmp %direct-jump %jump-cond
                      %jump-if-zero %jump-if-false %jump-if %br %switch %indirect-br %return %ret %cqo))
           '())
          ((ppc-call-or-gc-inst? inst)
           '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5 %tmp0 %tmp1))
          ((and (memq op '(%mov %fmov %add %sub %imul %bit-and %bit-or %bit-xor
                          %shl %shr %sar %load %load-byte-zx %global-ref %global-addr %c-tls-addr %blockaddr))
                (pair? (cdr inst)))
           (let ((r (ppc-normalize-phys-reg (cadr inst))))
             (if r (list r) '())))
          ((and (memq op '(%sext %zext %trunc %load-typed)) (>= (length inst) 4))
           (let ((r (ppc-normalize-phys-reg (caddr inst))))
             (if r (list r) '())))
          (else '())))))

(define (ppc-inst-read-regs inst)
  (if (not (pair? inst))
      '()
      (let* ((op (car inst))
             (args (cond
                     ((memq op '(%mov %fmov %load %load-byte-zx %global-ref %global-addr %c-tls-addr %blockaddr))
                      (if (>= (length inst) 3) (cddr inst) '()))
                     ((memq op '(%sext %zext %trunc %load-typed))
                      (if (>= (length inst) 4) (cdddr inst) '()))
                     ((memq op '(%add %sub %imul %bit-and %bit-or %bit-xor %shl %shr %sar))
                      (cdr inst))
                     ((memq op '(%store %store-typed %store-byte %cmp %raw-cmp %test))
                      (cdr inst))
                     (else (cdr inst)))))
        (let walk ((x args) (acc '()))
          (cond
            ((symbol? x)
             (let ((pr (ppc-normalize-phys-reg x)))
               (if (and pr (not (memq pr acc))) (cons pr acc) acc)))
            ((pair? x) (walk (car x) (walk (cdr x) acc)))
            (else acc))))))

(define (ppc-sp-corruption? inst)
  (and (pair? inst)
       (pair? (cdr inst))
       (eq? (ppc-normalize-phys-reg (cadr inst)) '%sp)
       (not (memq (car inst) '(%store %store-typed %store-byte)))
       (cond
         ((and (memq (car inst) '(%add %sub)) (= (length inst) 3) (integer? (caddr inst))) #f)
         ((and (eq? (car inst) '%mov) (= (length inst) 3)
               (memq (ppc-normalize-phys-reg (caddr inst)) '(%fp %sp)))
          #f)
         ((memq (car inst) '(%cmp %raw-cmp %test %jump %jmp %jump-if-zero %jump-if-false %label %block %loc)) #f)
         (else #t))))

(define (ppc-post-write-info inst)
  ;; Checks if post inst is a rewritten promoted register def: (%mov preg val) or (%sext/%zext ty preg val)
  (and (pair? inst)
       (cond
         ((and (eq? (car inst) '%mov) (= (length inst) 3))
          (let ((pr (ppc-normalize-phys-reg (cadr inst))))
            (if pr (cons pr (caddr inst)) #f)))
         ((and (memq (car inst) '(%sext %zext %trunc)) (= (length inst) 4))
          (let ((pr (ppc-normalize-phys-reg (caddr inst))))
            (if pr (cons pr (cadddr inst)) #f)))
         ((and (eq? (car inst) '%fmov) (= (length inst) 3))
          (let ((pr (ppc-normalize-phys-reg (cadr inst))))
            (if pr (cons pr (caddr inst)) #f)))
         (else #f))))

(define (ppc-verify-regalloc-insts pre-insts post-insts)
  (let ((count-box (cons 0 '()))
        (managed? (ppc-fn-managed-mode? pre-insts post-insts)))
    (define (step-post post-env pin)
      ;; Returns (list ok? new-env err-pair)
      (set-car! count-box (+ (car count-box) 1))
      (cond
        ((ppc-sp-corruption? pin)
         (list #f 'regalloc-sp-corrupted pin))
        ((and (pair? pin) (memq (car pin) '(%label %block)))
         ;; Reset intra-block symbolic location cache and promoted reg set at block boundary
         (list #t (list '() (list-ref post-env 1) '()) #f))
        ((ppc-call-or-gc-inst? pin)
         (let* ((slot-map (car post-env))
                (reg-ver (cadr post-env))
                (promoted (caddr post-env))
                (abi-args (ppc-call-abi-live-arg-regs pin))
                (abi-hit (let chk-a ((as abi-args))
                           (and (pair? as)
                                (if (memq (car as) promoted)
                                    (car as)
                                    (chk-a (cdr as)))))))
           (if abi-hit
               (list #f 'regalloc-abi-arg-clobber (list 'reg abi-hit 'at pin))
               (let* ((new-sm
                       (map (lambda (e)
                              (let ((off (car e)) (preg (cadr e)))
                                (if (ppc-caller-saved-phys? preg)
                                    (list off preg 'clobbered-across-call (list-ref e 3))
                                    e)))
                            slot-map))
                      (new-rv
                       (let bump ((rs '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5 %tmp0 %tmp1
                                        %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                                        %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))
                                  (rv reg-ver))
                         (if (null? rs) rv
                             (let* ((r (car rs))
                                    (old (let ((a (assq r rv))) (if a (cdr a) 0))))
                               (bump (cdr rs) (cons (cons r (+ old 1)) rv)))))))
                 (list #t (list new-sm new-rv '()) #f)))))
        (else
         (let* ((slot-map (car post-env))
                (reg-ver (cadr post-env))
                (promoted (caddr post-env))
                (wb-clobbers (ppc-gc-wb-clobber-regs pin managed?))
                (wregs (ppc-inst-write-regs pin))
                (all-clobbers (if (null? wb-clobbers) wregs (append wb-clobbers wregs)))
                (new-rv
                 (let bump ((rs all-clobbers) (rv reg-ver))
                   (if (null? rs) rv
                       (let* ((r (car rs))
                              (old (let ((a (assq r rv))) (if a (cdr a) 0))))
                         (bump (cdr rs) (cons (cons r (+ old 1)) rv))))))
                (new-sm
                 (map (lambda (e)
                        (let ((off (car e)) (preg (cadr e)) (st (caddr e)) (sv (list-ref e 3)))
                          (cond
                            ((and (eq? st 'valid) (memq preg wb-clobbers))
                             (list off preg 'clobbered-by-wb sv))
                            ((and (eq? st 'valid) (memq preg wregs))
                             (list off preg 'clobbered sv))
                            (else e))))
                      slot-map)))
           (list #t (list new-sm new-rv promoted) #f)))))
    ;; Align pre/post sequences cleanly while handling eliminated stores/loads
    (let loop ((pre pre-insts)
               (post post-insts)
               (env (list '() '() '())))
      (cond
        ((null? post)
         (list #t 'ok (list (cons 'checked-insts (car count-box)))))
        ((null? pre)
         (let ((res (step-post env (car post))))
           (if (car res)
               (loop '() (cdr post) (cadr res))
               (list #f (cadr res) (caddr res)))))
        (else
         (let* ((pre-inst (car pre))
                (post-inst (car post))
                (st-m (ppc-sp-store-match pre-inst))
                (ld-m (ppc-sp-load-match pre-inst)))
           (cond
             ;; Skip meta/noop differences
             ((and (pair? pre-inst) (eq? (car pre-inst) '%loc)
                   (not (and (pair? post-inst) (eq? (car post-inst) '%loc))))
              (loop (cdr pre) post env))
             ;; Case A: pre has (%store %sp off src)
             (st-m
              (let* ((off (car st-m))
                     (pw (ppc-post-write-info post-inst)))
                (cond
                  ;; Identical unpromoted store kept in post
                  ((equal? pre-inst post-inst)
                   (let ((res (step-post env post-inst)))
                     (if (car res) (loop (cdr pre) (cdr post) (cadr res))
                         (list #f (cadr res) (caddr res)))))
                  ;; Promoted to (%mov preg src) / (%sext ty preg src)
                  ((and pw (not (eq? (car pw) '%sp)))
                   (let* ((preg (car pw))
                          (res (step-post env post-inst)))
                     (if (not (car res))
                         (list #f (cadr res) (caddr res))
                         (let* ((nenv (cadr res))
                                (cur-v (let ((a (assq preg (cadr nenv)))) (if a (cdr a) 0)))
                                (nsm (cons (list off preg 'valid cur-v)
                                           (car nenv)))
                                (nprom (if (memq preg (caddr nenv))
                                           (caddr nenv)
                                           (cons preg (caddr nenv)))))
                           (loop (cdr pre) (cdr post) (list nsm (cadr nenv) nprom))))))
                  ;; Eliminated redundant self-store (%store %sp off cand) where post skipped store
                  (else
                   (let* ((src-pr (ppc-normalize-phys-reg (cdr st-m)))
                          (sm (car env))
                          (rv (cadr env))
                          (cur-v (if src-pr (let ((a (assq src-pr rv))) (if a (cdr a) 0)) 0))
                          (nsm (if src-pr (cons (list off src-pr 'valid cur-v) sm) sm)))
                     (loop (cdr pre) post (list nsm rv (caddr env))))))))
             ;; Case B: pre has (%load dst %sp off)
             (ld-m
              (let* ((off (car ld-m))
                     (dst-pr (ppc-normalize-phys-reg (cdr ld-m)))
                     (entry (assv off (car env))))
                (cond
                  ;; Unpromoted load still present
                  ((equal? pre-inst post-inst)
                   (let* ((nsm (if entry
                                   ;; Reload from stack restores validity for preg if same reg
                                   (map (lambda (e)
                                          (if (eqv? (car e) off)
                                              (list off (cadr e) 'restored (list-ref e 3))
                                              e))
                                        (car env))
                                   (car env)))
                          (res (step-post (list nsm (cadr env) (caddr env)) post-inst)))
                     (if (car res) (loop (cdr pre) (cdr post) (cadr res))
                         (list #f (cadr res) (caddr res)))))
                  ;; Promoted read -> verify promoted register wasn't clobbered or invalidated across call / WB!
                  ((and entry (eq? (caddr entry) 'clobbered-by-wb))
                   (list #f 'regalloc-wb-clobber
                         (list 'slot off 'reg (cadr entry) 'at post-inst)))
                  ((and entry (eq? (caddr entry) 'clobbered-across-call))
                   (list #f 'regalloc-caller-saved-across-call
                         (list 'slot off 'reg (cadr entry) 'at post-inst)))
                  ((and entry (eq? (caddr entry) 'clobbered))
                   (list #f 'regalloc-clobbered-value
                         (list 'slot off 'reg (cadr entry) 'at post-inst)))
                  ;; Rewritten to (%mov dst preg) or (%sext/%zext ty dst preg)
                  (else
                   (let ((pw (ppc-post-write-info post-inst)))
                     (if (and pw dst-pr (eq? (car pw) dst-pr))
                         (let* ((r-src (ppc-normalize-phys-reg (cdr pw)))
                                (se (and r-src
                                         (let find-r ((xs (car env)))
                                           (and (pair? xs)
                                                (if (eq? (cadar xs) r-src) (car xs) (find-r (cdr xs))))))))
                           (cond
                             ((and se (eq? (caddr se) 'clobbered-by-wb))
                              (list #f 'regalloc-wb-clobber
                                    (list 'slot off 'reg r-src 'at post-inst)))
                             ((and se (eq? (caddr se) 'clobbered-across-call))
                              (list #f 'regalloc-caller-saved-across-call
                                    (list 'slot off 'reg r-src 'at post-inst)))
                             ((and se (eq? (caddr se) 'clobbered))
                              (list #f 'regalloc-clobbered-value
                                    (list 'slot off 'reg r-src 'at post-inst)))
                             (else
                              (let ((res (step-post env post-inst)))
                                (if (car res) (loop (cdr pre) (cdr post) (cadr res))
                                    (list #f (cadr res) (caddr res)))))))
                         ;; Load elided because dst already held promoted value
                         (loop (cdr pre) post env)))))))
             ;; Case C: general instruction step in lockstep
             (else
              (let* ((pre-reads (ppc-inst-read-regs pre-inst))
                     (post-reads (ppc-inst-read-regs post-inst))
                     ;; Check if post reads any clobbered promoted register that wasn't read in pre
                     (bad-read
                      (let chk ((prs post-reads))
                        (and (pair? prs)
                             (let* ((r (car prs))
                                    (se (let find-r ((xs (car env)))
                                          (and (pair? xs)
                                               (if (eq? (cadar xs) r) (car xs) (find-r (cdr xs)))))))
                               (if (and se
                                        (not (memq r pre-reads))
                                        (memq (caddr se) '(clobbered clobbered-across-call clobbered-by-wb)))
                                   se
                                   (chk (cdr prs))))))))
                (if bad-read
                    (list #f (cond
                               ((eq? (caddr bad-read) 'clobbered-by-wb) 'regalloc-wb-clobber)
                               ((eq? (caddr bad-read) 'clobbered-across-call) 'regalloc-caller-saved-across-call)
                               (else 'regalloc-clobbered-value))
                          (list 'slot (car bad-read) 'reg (cadr bad-read) 'at post-inst))
                    (let ((res (step-post env post-inst)))
                      (if (car res)
                          (let* ((nenv (cadr res))
                                 (pre-w (if (equal? (car pre-inst) (car post-inst))
                                            (ppc-inst-write-regs pre-inst)
                                            '()))
                                 (nenv2 (if (pair? pre-w)
                                            (list (car nenv) (cadr nenv) (ppc-remove-regs (caddr nenv) pre-w))
                                            nenv)))
                            (if (equal? (car pre-inst) (car post-inst))
                                (loop (cdr pre) (cdr post) nenv2)
                                (loop pre (cdr post) nenv2)))
                          (list #f (cadr res) (caddr res))))))))))))))

(define (verify-regalloc-equivalence pre post)
  (if (and (pair? pre) (eq? (car pre) '%lir-program)
           (pair? post) (eq? (car post) '%lir-program))
      (let* ((pre-fns (ppc-function-list pre))
             (post-fns (ppc-function-list post))
             (total-box (cons 0 '())))
        (let loop ((pfs post-fns))
          (if (null? pfs)
              (list #t 'ok (list (cons 'checked-insts (car total-box))))
              (let* ((pfn (car pfs))
                     (pname (ppc-fn-name pfn))
                     (mfn (let find-fn ((xs pre-fns))
                            (and (pair? xs)
                                 (if (eq? (ppc-fn-name (car xs)) pname)
                                     (car xs)
                                     (find-fn (cdr xs))))))
                     (res (ppc-verify-regalloc-insts
                           (if mfn (ppc-fn-body mfn) '())
                           (ppc-fn-body pfn))))
                (if (car res)
                    (begin
                      (set-car! total-box (+ (car total-box) (cdar (caddr res))))
                      (loop (cdr pfs)))
                    res)))))
      (ppc-verify-regalloc-insts pre post)))

;;; --- 3. Safepoint Stackmap Liveness Checker (O(V+E)) ---

(define (ppc-pow2 k)
  (let loop ((i 0) (acc 1))
    (if (< i k) (loop (+ i 1) (* acc 2)) acc)))

(define (ppc-bitmap-has-bit? bitmap k)
  (and (>= k 0)
       (= (modulo (quotient bitmap (ppc-pow2 k)) 2) 1)))

(define (ppc-raw-slot-store? inst)
  ;; Typed non-GC stores (all canonical machine types except scheme-val) are raw slots
  (and (pair? inst)
       (eq? (car inst) '%store-typed)
       (= (length inst) 5)
       (lir-canonical-machine-type? (cadr inst))
       (not (lir-mty-gc-traced? (cadr inst)))))

(define (ppc-inst-slot-mty-hint inst)
  ;; Extracts (cons stack-offset mty) when inst accesses %sp + offset with explicit type
  (and (pair? inst)
       (cond
         ((and (eq? (car inst) '%store-typed) (= (length inst) 5)
               (lir-canonical-machine-type? (cadr inst))
               (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
          (cons (cadddr inst) (cadr inst)))
         ((and (eq? (car inst) '%load-typed) (= (length inst) 5)
               (lir-canonical-machine-type? (cadr inst))
               (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)))
          (cons (list-ref inst 4) (cadr inst)))
         ((and (eq? (car inst) '%store) (= (length inst) 4)
               (eq? (cadr inst) '%sp) (integer? (caddr inst))
               (let ((src (cadddr inst)))
                 (and (pair? src) (eq? (car src) '%reg) (= (length src) 3)
                      (lir-canonical-machine-type? (cadr src)))))
          (cons (caddr inst) (cadr (cadddr inst))))
         ((and (eq? (car inst) '%load) (= (length inst) 4)
               (eq? (caddr inst) '%sp) (integer? (cadddr inst))
               (let ((dst (cadr inst)))
                 (and (pair? dst) (eq? (car dst) '%reg) (= (length dst) 3)
                      (lir-canonical-machine-type? (cadr dst)))))
          (cons (cadddr inst) (cadr (cadr inst))))
         (else #f))))

(define (ppc-inst-safepoint-label inst)
  ;; Returns safepoint label symbol referenced by a call/alloc/safepoint inst, or #f
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (memq op '(%safepoint %safepoint-poll %managed-safepoint-poll))
                (pair? (cdr inst))
                (symbol? (cadr inst)))
           (cadr inst))
          ((and (eq? op '%direct-call) (>= (length inst) 4) (symbol? (cadddr inst)))
           (cadddr inst))
          ((and (eq? op '%call-closure) (>= (length inst) 3) (symbol? (caddr inst)))
           (caddr inst))
          ((and (memq op '(%c-call %call-foreign))
                (>= (length inst) 5)
                (pair? (list-ref inst 4))
                (eq? (car (list-ref inst 4)) 'cb-sync))
           (let ((lbl (cdr (list-ref inst 4))))
             (cond
               ((symbol? lbl) lbl)
               ((and (string? lbl) (> (string-length lbl) 0)) (string->symbol lbl))
               (else '__invalid_cb_sync_label__))))
          ((and (memq op '(%alloc %managed-alloc)) (>= (length inst) 4) (symbol? (list-ref inst 3)))
           (list-ref inst 3))
          (else #f)))))

(define (ppc-slot-set-add off s)
  (if (memv off s) s (cons off s)))

(define (ppc-slot-set-remove off s)
  (let loop ((xs s) (acc '()))
    (if (null? xs) (reverse acc)
        (loop (cdr xs) (if (= (car xs) off) acc (cons (car xs) acc))))))

(define (ppc-slot-set-union a b)
  (let loop ((xs a) (acc b))
    (if (null? xs) acc
        (loop (cdr xs) (ppc-slot-set-add (car xs) acc)))))

(define (ppc-slot-set-equal? a b)
  (and (= (length a) (length b))
       (let loop ((xs a))
         (or (null? xs)
             (and (memv (car xs) b) (loop (cdr xs)))))))

(define (ppc-split-flat-blocks body)
  ;; Groups body into basic blocks ((lbl insts) ...) for backward liveness
  (cond
    ((null? body) '())
    ((and (pair? (car body)) (eq? (caar body) '%block))
     (map (lambda (b) (list (cadr b) (cdddr b))) body))
    (else
     (let loop ((xs body) (cur-lbl '%entry) (cur-insts '()) (acc '()))
       (if (null? xs)
           (reverse (if (or (pair? cur-insts) (null? acc))
                        (cons (list cur-lbl (reverse cur-insts)) acc)
                        acc))
           (let ((inst (car xs)))
             (if (and (pair? inst) (eq? (car inst) '%label) (pair? (cdr inst)))
                 (let ((nacc (if (or (pair? cur-insts) (not (eq? cur-lbl '%entry)))
                                 (cons (list cur-lbl (reverse cur-insts)) acc)
                                 acc)))
                   (loop (cdr xs) (cadr inst) '() nacc))
                 (loop (cdr xs) cur-lbl (cons inst cur-insts) acc))))))))

(define (ppc-verify-fn-stackmaps fn sm-tbl sp-count-box)
  (let* ((fname (ppc-fn-name fn))
         (body (ppc-fn-body fn))
         (blks (ppc-split-flat-blocks body))
         (n (length blks)))
    (if (= n 0)
        #t
        (let* ((blk-vec (list->vector blks))
               (lbl->idx (make-symbol-hash-table (lir-max2 16 (* 2 n))))
               (succs-vec (make-vector n '()))
               (live-in-vec (make-vector n '()))
               (live-out-vec (make-vector n '()))
               (raw-slots-box (cons '() '()))
               (slot-kinds-box (cons '() '()))
               (err-box (cons #f '())))
          (let init ((i 0))
            (if (< i n)
                (begin
                  (symbol-hash-table-put! lbl->idx (car (vector-ref blk-vec i)) i)
                  (for-each
                   (lambda (inst)
                     (if (ppc-raw-slot-store? inst)
                         (let ((sm (ppc-sp-store-match inst)))
                           (if sm (set-car! raw-slots-box (ppc-slot-set-add (car sm) (car raw-slots-box))))))
                     (let ((hint (ppc-inst-slot-mty-hint inst)))
                       (if hint
                           (let* ((off (car hint))
                                  (mty (cdr hint))
                                  (cls (if (lir-mty-gc-traced? mty) 'scheme-val 'raw))
                                  (cur (car slot-kinds-box))
                                  (prev (assv off cur)))
                             (if prev
                                 (if (not (eq? (cdr prev) cls))
                                     (set-car! slot-kinds-box (cons (cons off 'conflict) cur)))
                                 (set-car! slot-kinds-box (cons (cons off cls) cur)))
                             (if (eq? cls 'raw)
                                 (set-car! raw-slots-box (ppc-slot-set-add off (car raw-slots-box))))))))
                   (cadr (vector-ref blk-vec i)))
                  (init (+ i 1)))))
          ;; Build CFG succs in O(V+E)
          (let e-loop ((i 0))
            (if (< i n)
                (let* ((insts (cadr (vector-ref blk-vec i)))
                       (term-box (cons #f '())))
                  (for-each
                   (lambda (inst)
                     (if (ppc-inst-unconditional-term? inst) (set-car! term-box #t))
                     (for-each
                      (lambda (edge)
                        (let ((tidx (symbol-hash-table-ref lbl->idx (car edge) #f)))
                          (if (and tidx (not (memq tidx (vector-ref succs-vec i))))
                              (vector-set! succs-vec i (cons tidx (vector-ref succs-vec i))))))
                      (ppc-inst-jump-edges inst)))
                   insts)
                  (if (and (not (car term-box)) (< (+ i 1) n))
                      (let ((nxt (+ i 1)))
                        (if (not (memq nxt (vector-ref succs-vec i)))
                            (vector-set! succs-vec i (cons nxt (vector-ref succs-vec i))))))
                  (e-loop (+ i 1)))))
          ;; Backward liveness fixed point over managed stack slots
          (let fix ((iter 0))
            (if (< iter (+ 16 (* 2 n)))
                (let ((chg-box (cons #f '())))
                  (let b-loop ((b (- n 1)))
                    (if (>= b 0)
                        (let* ((lo (let uloop ((ss (vector-ref succs-vec b)) (acc '()))
                                     (if (null? ss) acc
                                         (uloop (cdr ss) (ppc-slot-set-union (vector-ref live-in-vec (car ss)) acc)))))
                               (rinsts (reverse (cadr (vector-ref blk-vec b))))
                               (li (let sloop ((is rinsts) (cur lo))
                                     (if (null? is)
                                         cur
                                         (let* ((inst (car is))
                                                (st-m (ppc-sp-store-match inst))
                                                (ld-m (ppc-sp-load-match inst))
                                                (cur1 (if st-m (ppc-slot-set-remove (car st-m) cur) cur))
                                                (cur2 (if (and ld-m (not (memv (car ld-m) (car raw-slots-box))))
                                                          (ppc-slot-set-add (car ld-m) cur1)
                                                          cur1)))
                                           (sloop (cdr is) cur2))))))
                          (vector-set! live-out-vec b lo)
                          (if (not (ppc-slot-set-equal? li (vector-ref live-in-vec b)))
                              (begin
                                (vector-set! live-in-vec b li)
                                (set-car! chg-box #t)))
                          (b-loop (- b 1)))))
                  (if (car chg-box) (fix (+ iter 1))))))
          ;; Validate every safepoint against live managed stack slots
          (let chk-b ((b 0))
            (if (and (< b n) (not (car err-box)))
                (let* ((rinsts (reverse (cadr (vector-ref blk-vec b))))
                       (init-lo (vector-ref live-out-vec b)))
                  (let chk-is ((is rinsts) (live init-lo))
                    (if (and (pair? is) (not (car err-box)))
                        (let* ((inst (car is))
                               (sp-lbl (ppc-inst-safepoint-label inst)))
                          (if sp-lbl
                              (let ((entry (symbol-hash-table-ref sm-tbl sp-lbl #f)))
                                (if (not entry)
                                    (set-car! err-box (list 'stackmap-label-missing (list fname sp-lbl)))
                                    (let ((fsize (car entry))
                                          (bitmap (cdr entry))
                                          (slots (quotient (car entry) 8)))
                                      (set-car! sp-count-box (+ (car sp-count-box) 1))
                                      ;; 1. Live managed / scheme-val slots must have bit = 1 (CWE-416 guard)
                                      (for-each
                                       (lambda (off)
                                         (if (not (car err-box))
                                             (let* ((k (quotient (+ off fsize) 8))
                                                    (sk (assv off (car slot-kinds-box)))
                                                    (kind (if sk (cdr sk) #f)))
                                               (cond
                                                 ((eq? kind 'conflict)
                                                  (set-car! err-box
                                                            (list 'stackmap-slot-type-conflict
                                                                  (list fname sp-lbl 'slot-offset off
                                                                        'bit k 'frame-size fsize))))
                                                 ((or (< k 0) (>= k slots)
                                                      (not (ppc-bitmap-has-bit? bitmap k)))
                                                  (set-car! err-box
                                                            (list 'stackmap-missing-live-root
                                                                  (list fname sp-lbl 'slot-offset off
                                                                        'bit k 'frame-size fsize 'bitmap bitmap))))))))
                                       live)
                                      ;; 2. Typed raw slots (i64/ptr/raw-bits/f64/...) and conflicting slots
                                      ;; must NEVER be marked 1 in bitmap (CWE-843 false-positive GC trace guard)
                                      (if (not (car err-box))
                                          (for-each
                                           (lambda (sk)
                                             (if (not (car err-box))
                                                 (let* ((off (car sk))
                                                        (kind (cdr sk))
                                                        (k (quotient (+ off fsize) 8)))
                                                   (if (and (>= k 0) (< k slots)
                                                            (ppc-bitmap-has-bit? bitmap k))
                                                       (cond
                                                         ((eq? kind 'raw)
                                                          (set-car! err-box
                                                                    (list 'stackmap-false-positive-raw-root
                                                                          (list fname sp-lbl 'slot-offset off
                                                                                'bit k 'frame-size fsize 'bitmap bitmap))))
                                                         ((eq? kind 'conflict)
                                                          (set-car! err-box
                                                                    (list 'stackmap-slot-type-conflict
                                                                          (list fname sp-lbl 'slot-offset off
                                                                                'bit k 'frame-size fsize 'bitmap bitmap)))))))))
                                           (car slot-kinds-box)))))))
                          (let* ((st-m (ppc-sp-store-match inst))
                                 (ld-m (ppc-sp-load-match inst))
                                 (l1 (if st-m (ppc-slot-set-remove (car st-m) live) live))
                                 (l2 (if (and ld-m (not (memv (car ld-m) (car raw-slots-box))))
                                         (ppc-slot-set-add (car ld-m) l1)
                                         l1)))
                            (chk-is (cdr is) l2)))))
                  (chk-b (+ b 1)))))
          (if (car err-box) (car err-box) #t)))))

(define (verify-safepoint-stackmaps prog)
  (if (not (and (pair? prog) (eq? (car prog) '%lir-program)))
      (list #f 'stackmap-invalid-frame (list 'not-lir-program prog))
      (let* ((sm-clause (assq 'stackmaps (cdr prog)))
             (entries (if (and sm-clause (pair? (cdr sm-clause))) (cadr sm-clause) '()))
             (sm-tbl (make-symbol-hash-table (lir-max2 16 (* 2 (length entries)))))
             (err-box (cons #f '()))
             (sp-count-box (cons 0 '())))
        (for-each
         (lambda (e)
           (if (not (car err-box))
               (let ((lbl (if (and (list? e) (= (length e) 3))
                              (cond
                                ((symbol? (car e)) (car e))
                                ((and (string? (car e)) (> (string-length (car e)) 0))
                                 (string->symbol (car e)))
                                (else #f))
                              #f)))
                 (if (and lbl
                          (integer? (cadr e)) (>= (cadr e) 0) (= (modulo (cadr e) 8) 0)
                          (integer? (caddr e)) (>= (caddr e) 0))
                     (symbol-hash-table-put! sm-tbl lbl (cons (cadr e) (caddr e)))
                     (set-car! err-box (list 'stackmap-invalid-frame e))))))
         entries)
        (if (car err-box)
            (list #f (caar err-box) (cadar err-box))
            (let loop ((fns (ppc-function-list prog)))
              (if (null? fns)
                  (list #t 'ok (list (cons 'safepoints (car sp-count-box))))
                  (let ((res (ppc-verify-fn-stackmaps (car fns) sm-tbl sp-count-box)))
                    (if (eq? res #t)
                        (loop (cdr fns))
                        (list #f (car res) (cadr res))))))))))

;;; -----------------------------------------------------------------------
;;; Strict MIR SSA Type Checker: MIR-TYPE-001..004 (Issue #1389)
;;;   MIR-TYPE-001: Reject untyped (%reg x) / (%freg x) / bare %block params
;;;   MIR-TYPE-002: Enforce def-use mty consistency per SSA vreg (O(1) hash)
;;;   MIR-TYPE-003: Strict block-arg <-> block-param edge mty match (Fail-Closed)
;;;   MIR-TYPE-004: Enforce opcode <-> operand/result mty conformance
;;; -----------------------------------------------------------------------

(define (%mir-ty-phys-fpr? sym)
  (and (symbol? sym)
       (let ((nr (ppc-normalize-phys-reg sym)))
         (and nr
              (memq nr '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                         %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))))))

(define (%mir-ty-phys-gpr? sym)
  (and (symbol? sym)
       (let ((nr (ppc-normalize-phys-reg sym)))
         (and nr (not (%mir-ty-phys-fpr? sym))))))

(define (%mir-ty-vreg? x)
  (and (pair? x)
       (eq? (car x) '%reg)
       (pair? (cdr x))
       (pair? (cddr x))
       (null? (cdddr x))
       (lir-canonical-machine-type? (cadr x))
       (symbol? (caddr x))
       (not (lir-physical-register-sym? (caddr x)))))

(define (%mir-ty-vreg-mty x)
  (if (%mir-ty-vreg? x) (cadr x) #f))

(define (%mir-ty-vreg-sym x)
  (if (%mir-ty-vreg? x) (caddr x) #f))

(define (%mir-ty-int-fits-mty? n mty)
  (case mty
    ((bool) (or (= n 0) (= n 1)))
    ((i8)   (and (>= n -128) (<= n 127)))
    ((u8)   (and (>= n -128) (<= n 255)))
    ((i16)  (and (>= n -32768) (<= n 32767)))
    ((u16)  (and (>= n -32768) (<= n 65535)))
    ((i32)  (and (>= n -2147483648) (<= n 2147483647)))
    ((u32)  (and (>= n -2147483648) (<= n 4294967295)))
    ((i64 u64 ptr raw-bits) #t)
    (else #f)))

(define (%mir-ty-flat-phys-block-marker? inst)
  (and (pair? inst)
       (eq? (car inst) '%block)
       (= (length inst) 3)
       (list? (caddr inst))
       (let chk ((ps (caddr inst)))
         (or (null? ps)
             (and (let ((p (car ps)))
                    (or (lir-physical-register-sym? p)
                        (and (pair? p) (eq? (car p) '%stack))))
                  (chk (cdr ps)))))))

(define (%mir-ty-body-uses-mir-ssa? insts)
  (let walk ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst)
                    (eq? (car inst) '%block)
                    (not (%mir-ty-flat-phys-block-marker? inst)))
               (and (pair? inst)
                    (not (eq? (car inst) '%inline-asm))
                    (lir-tree-has-virtual-reg? inst))
               (walk (cdr xs)))))))

(define (%mir-ty-check-untyped-tree tree fname blk-lbl inst)
  (cond
    ((not (pair? tree)) #t)
    ((or (eq? (car tree) '%freg) (eq? (car tree) '%vreg))
     (list #f 'mir-type-untyped-vreg (list fname blk-lbl inst tree)))
    ((eq? (car tree) '%reg)
     (if (%mir-ty-vreg? tree)
         #t
         (list #f 'mir-type-untyped-vreg (list fname blk-lbl inst tree))))
    (else
     (let ((r1 (%mir-ty-check-untyped-tree (car tree) fname blk-lbl inst)))
       (if (not (eq? r1 #t))
           r1
           (%mir-ty-check-untyped-tree (cdr tree) fname blk-lbl inst))))))

(define (%mir-ty-inst-def-vreg-opnd inst)
  (if (not (and (pair? inst) (pair? (cdr inst))))
      #f
      (let ((op (car inst))
            (len (length inst)))
        (cond
          ((memq op '(%mov %fmov %add %raw-add %sub %raw-sub %imul %raw-mul
                      %neg %not %inc %idiv %udiv %urem
                      %bit-and %bit-or %bit-xor %shl %shr %sar
                      %load %load-byte-zx %sitofp %uitofp %fptosi %fptoui
                      %bitcast-f64-to-i64 %bitcast-i64-to-f64
                      %f80-to-f64 %f80-to-f32 %f80-to-i64 %f80-to-u64
                      %vload-128 %vmov-128 %vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
                      %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
                      %vxor-128 %vand-128 %vor-128 %vpack-f64x2 %vextract-f64x2
                      %vsplat-i32x4 %vsplat-i64x2
                      %set-boolean %setb %setbe %seta %setae
                      %fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge
                      %code-ref %blockaddr %str-ref %global-ref %global-addr %c-tls-addr
                      %pop %c-alloca %c-bitop %c-atomic-load %c-atomic-xchg %c-atomic-cmpxchg
                      %alloc %alloc-stack %managed-alloc %managed-alloc-stack
                      %box-fixnum %box-flonum %unbox-fixnum %unbox-flonum))
           (let ((cand (cadr inst)))
             (if (%mir-ty-vreg? cand) cand #f)))
          ((memq op '(%load-typed %trunc %zext %sext %fneg %fpext %fptrunc %managed-box %managed-unbox))
           (if (>= len 4)
               (let ((cand (caddr inst)))
                 (if (%mir-ty-vreg? cand) cand #f))
               #f))
          ((memq op '(%fadd %fsub %fmul %fdiv))
           (let ((cand (if (and (>= len 4) (symbol? (cadr inst)) (lir-canonical-machine-type? (cadr inst)))
                           (caddr inst)
                           (cadr inst))))
             (if (%mir-ty-vreg? cand) cand #f)))
          ((and (eq? op '%f80-cmp) (>= len 4))
           (let ((cand (caddr inst)))
             (if (%mir-ty-vreg? cand) cand #f)))
          (else #f)))))

(define (%mir-ty-collect-def-uses-tree x def-tbl fname blk-lbl inst err-box)
  (cond
    ((not (pair? x)) #t)
    ((%mir-ty-vreg? x)
     (let* ((sym (caddr x))
            (mty (cadr x))
            (prev (symbol-hash-table-ref def-tbl sym #f)))
       (if (and prev (not (eq? prev mty)))
           (set-car! err-box
                     (list #f 'mir-type-def-use-mismatch
                           (list fname blk-lbl inst sym 'expected prev 'got mty))))))
    ((not (car err-box))
     (%mir-ty-collect-def-uses-tree (car x) def-tbl fname blk-lbl inst err-box)
     (if (not (car err-box))
         (%mir-ty-collect-def-uses-tree (cdr x) def-tbl fname blk-lbl inst err-box)))))

(define (%mir-ty-scheme-val-vreg? x)
  (and (%mir-ty-vreg? x) (lir-mty-gc-traced? (cadr x))))

(define (%mir-ty-tagged-scheme-imm? n)
  (and (integer? n)
       (exact? n)
       (or (= (modulo n 4) 0)
           (memv n '(47 63 79 111))
           (= (modulo n 256) 14))))

(define (%mir-ty-edge-arg-check arg param-mty)
  (let ((param-gc? (lir-mty-gc-traced? param-mty)))
    (cond
      ((%mir-ty-vreg? arg)
       (let ((arg-mty (%mir-ty-vreg-mty arg)))
         (cond
           ((not (eq? (lir-mty-gc-traced? arg-mty) param-gc?)) 'gc-confusion)
           ((eq? arg-mty param-mty) #t)
           (else #f))))
      (param-gc?
       (cond
         ((integer? arg) (if (%mir-ty-tagged-scheme-imm? arg) #t 'gc-confusion))
         ((%mir-ty-phys-gpr? arg) #t)
         (else 'gc-confusion)))
      ((integer? arg)
       (%mir-ty-int-fits-mty? arg param-mty))
      ((and (real? arg) (inexact? arg))
       (or (eq? param-mty 'f32) (eq? param-mty 'f64)))
      ((%mir-ty-phys-fpr? arg)
       (lir-mty-xmm-class? param-mty))
      ((%mir-ty-phys-gpr? arg)
       (lir-mty-gpr? param-mty))
      ((symbol? arg)
       (memq param-mty '(ptr raw-bits i64 u64)))
      (else #f))))

(define (%mir-ty-edge-arg-ok? arg param-mty)
  (eq? (%mir-ty-edge-arg-check arg param-mty) #t))

(define (%mir-ty-gpr-opnd-ok? opnd)
  (cond
    ((%mir-ty-vreg? opnd) (lir-mty-gpr? (cadr opnd)))
    ((and (real? opnd) (inexact? opnd)) #f)
    ((%mir-ty-phys-fpr? opnd) #f)
    (else #t)))

(define (%mir-ty-raw-gpr-opnd-ok? opnd)
  (and (%mir-ty-gpr-opnd-ok? opnd)
       (not (%mir-ty-scheme-val-vreg? opnd))))

(define (%mir-ty-fpr-opnd-ok? opnd expected-mty)
  (cond
    ((%mir-ty-vreg? opnd)
     (let ((m (cadr opnd)))
       (if expected-mty
           (eq? m expected-mty)
           (lir-mty-fpr? m))))
    ((%mir-ty-phys-gpr? opnd) #f)
    ((integer? opnd) #f)
    ((or (%mir-ty-phys-fpr? opnd)
         (and (real? opnd) (inexact? opnd))
         (and (pair? opnd) (memq (car opnd) '(%mem %stack))))
     #t)
    (else #f)))

(define (%mir-ty-v128-opnd-ok? opnd)
  (cond
    ((%mir-ty-vreg? opnd) (lir-mty-v128? (cadr opnd)))
    ((%mir-ty-phys-fpr? opnd) #t)
    (else #f)))

(define (%mir-ty-check-inst-types inst fname blk-lbl)
  (if (not (pair? inst))
      #t
      (let* ((op (car inst))
             (len (length inst))
             (fail (lambda (reason)
                     (list #f 'mir-type-opcode-mismatch (list fname blk-lbl inst reason))))
             (fail-gc (lambda (reason)
                        (list #f 'mir-type-gc-root-confusion (list fname blk-lbl inst reason)))))
        (cond
          ((memq op '(%block %label %loc %nop %inline-asm)) #t)
          ((and (memq op '(%alloc %alloc-stack %managed-alloc %managed-alloc-stack)) (>= len 4))
           (let ((dst (cadr inst)))
             (if (or (not (%mir-ty-vreg? dst)) (lir-mty-gc-traced? (cadr dst)))
                 #t (fail-gc 'alloc-dst-must-be-scheme-val))))
          ((and (eq? op '%box-fixnum) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (cond
               ((and (%mir-ty-vreg? dst) (not (lir-mty-gc-traced? (cadr dst))))
                (fail-gc 'box-fixnum-dst-must-be-scheme-val))
               ((not (%mir-ty-raw-gpr-opnd-ok? src))
                (fail-gc 'box-fixnum-src-must-be-raw-gpr))
               (else #t))))
          ((and (eq? op '%unbox-fixnum) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (cond
               ((not (%mir-ty-raw-gpr-opnd-ok? dst))
                (fail-gc 'unbox-fixnum-dst-must-be-raw-gpr))
               ((and (%mir-ty-vreg? src) (not (lir-mty-gc-traced? (cadr src))))
                (fail-gc 'unbox-fixnum-src-must-be-scheme-val))
               (else #t))))
          ((and (eq? op '%box-flonum) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (cond
               ((and (%mir-ty-vreg? dst) (not (lir-mty-gc-traced? (cadr dst))))
                (fail-gc 'box-flonum-dst-must-be-scheme-val))
               ((not (%mir-ty-fpr-opnd-ok? src 'f64))
                (fail-gc 'box-flonum-src-must-be-f64))
               (else #t))))
          ((and (eq? op '%unbox-flonum) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (cond
               ((not (%mir-ty-fpr-opnd-ok? dst 'f64))
                (fail-gc 'unbox-flonum-dst-must-be-f64))
               ((and (%mir-ty-vreg? src) (not (lir-mty-gc-traced? (cadr src))))
                (fail-gc 'unbox-flonum-src-must-be-scheme-val))
               (else #t))))
          ((and (eq? op '%managed-box) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (cond
               ((and (%mir-ty-vreg? dst) (not (lir-mty-gc-traced? (cadr dst))))
                (fail-gc 'managed-box-dst-must-be-scheme-val))
               ((memq mty '(f64 flonum))
                (if (%mir-ty-fpr-opnd-ok? src 'f64) #t (fail-gc 'managed-box-float-src)))
               ((eq? mty 'scheme-val)
                (if (or (not (%mir-ty-vreg? src)) (lir-mty-gc-traced? (cadr src)))
                    #t (fail-gc 'managed-box-scheme-val-src)))
               ((not (%mir-ty-raw-gpr-opnd-ok? src))
                (fail-gc 'managed-box-src-confusion))
               (else #t))))
          ((and (eq? op '%managed-unbox) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (cond
               ((and (%mir-ty-vreg? src) (not (lir-mty-gc-traced? (cadr src))))
                (fail-gc 'managed-unbox-src-must-be-scheme-val))
               ((memq mty '(f64 flonum))
                (if (%mir-ty-fpr-opnd-ok? dst 'f64) #t (fail-gc 'managed-unbox-float-dst)))
               ((eq? mty 'scheme-val)
                (if (or (not (%mir-ty-vreg? dst)) (lir-mty-gc-traced? (cadr dst)))
                    #t (fail-gc 'managed-unbox-scheme-val-dst)))
               ((not (%mir-ty-raw-gpr-opnd-ok? dst))
                (fail-gc 'managed-unbox-dst-confusion))
               (else #t))))
          ((and (eq? op '%managed-write-barrier) (= len 4))
           (let ((obj (cadr inst)) (val (cadddr inst)))
             (cond
               ((and (%mir-ty-vreg? obj) (not (lir-mty-gc-traced? (cadr obj))))
                (fail-gc 'write-barrier-obj-must-be-scheme-val))
               ((and (%mir-ty-vreg? val) (not (lir-mty-gc-traced? (cadr val))))
                (fail-gc 'write-barrier-val-must-be-scheme-val))
               ((and (integer? val) (not (%mir-ty-tagged-scheme-imm? val)))
                (fail-gc 'write-barrier-untagged-imm))
               (else #t))))
          ((and (eq? op '%load-typed) (= len 5))
           (let ((mty (cadr inst)) (dst (caddr inst)) (base (cadddr inst)))
             (cond
               ((not (lir-canonical-machine-type? mty)) (fail 'invalid-load-mty))
               ((not (%mir-ty-gpr-opnd-ok? base)) (fail 'non-gpr-load-base))
               ((%mir-ty-vreg? dst)
                (cond
                  ((not (eq? (lir-mty-gc-traced? mty) (lir-mty-gc-traced? (cadr dst))))
                   (fail-gc 'load-typed-gc-root-confusion))
                  ((eq? (cadr dst) mty) #t)
                  (else (fail 'load-dst-mty-mismatch))))
               ((lir-mty-fpr? mty)
                (if (%mir-ty-phys-fpr? dst) #t (fail 'load-float-needs-fpr)))
               ((lir-mty-v128? mty)
                (if (%mir-ty-phys-fpr? dst) #t (fail 'load-v128-needs-xmm)))
               (else
                (if (%mir-ty-phys-gpr? dst) #t (fail 'load-gpr-mismatch))))))
          ((and (eq? op '%store-typed) (= len 5))
           (let ((mty (cadr inst)) (base (caddr inst)) (src (list-ref inst 4)))
             (cond
               ((not (lir-canonical-machine-type? mty)) (fail 'invalid-store-mty))
               ((not (%mir-ty-gpr-opnd-ok? base)) (fail 'non-gpr-store-base))
               ((%mir-ty-vreg? src)
                (cond
                  ((not (eq? (lir-mty-gc-traced? mty) (lir-mty-gc-traced? (cadr src))))
                   (fail-gc 'store-typed-gc-root-confusion))
                  ((eq? (cadr src) mty) #t)
                  (else (fail 'store-src-mty-mismatch))))
               ((lir-mty-gc-traced? mty)
                (cond
                  ((and (integer? src) (not (%mir-ty-tagged-scheme-imm? src)))
                   (fail-gc 'store-untagged-imm-to-scheme-val))
                  ((%mir-ty-phys-fpr? src) (fail-gc 'store-fpr-to-scheme-val))
                  (else #t)))
               ((lir-mty-fpr? mty)
                (if (%mir-ty-fpr-opnd-ok? src mty) #t (fail 'store-float-needs-fopnd)))
               ((lir-mty-v128? mty)
                (if (%mir-ty-v128-opnd-ok? src) #t (fail 'store-v128-mismatch)))
               ((integer? src)
                (if (%mir-ty-int-fits-mty? src mty) #t (fail 'store-imm-out-of-range)))
               ((%mir-ty-phys-fpr? src) (fail 'store-gpr-got-fpr))
               (else #t))))
          ((and (memq op '(%trunc %zext %sext)) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (cond
               ((or (eq? mty 'scheme-val) (%mir-ty-scheme-val-vreg? dst) (%mir-ty-scheme-val-vreg? src))
                (fail-gc 'int-cast-forbids-scheme-val))
               ((not (lir-mty-gpr? mty)) (fail 'int-cast-target-not-gpr))
               ((and (%mir-ty-vreg? dst) (not (eq? (cadr dst) mty))) (fail 'cast-dst-mty-mismatch))
               ((and (%mir-ty-vreg? src) (not (lir-mty-gpr? (cadr src)))) (fail 'cast-src-not-gpr))
               ((and (eq? op '%trunc)
                     (%mir-ty-vreg? src)
                     (< (lir-mty-bit-width (cadr src)) (lir-mty-bit-width mty)))
                (fail 'trunc-widening-invalid))
               ((not (%mir-ty-gpr-opnd-ok? src)) (fail 'cast-src-non-gpr))
               (else #t))))
          ((and (eq? op '%fpext) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (if (and (eq? mty 'f64)
                      (or (not (%mir-ty-vreg? dst)) (eq? (cadr dst) 'f64))
                      (%mir-ty-fpr-opnd-ok? src 'f32))
                 #t (fail 'fpext-type-mismatch))))
          ((and (eq? op '%fptrunc) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (if (and (eq? mty 'f32)
                      (or (not (%mir-ty-vreg? dst)) (eq? (cadr dst) 'f32))
                      (%mir-ty-fpr-opnd-ok? src 'f64))
                 #t (fail 'fptrunc-type-mismatch))))
          ((and (eq? op '%fneg) (= len 4))
           (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
             (if (and (lir-mty-fpr? mty)
                      (%mir-ty-fpr-opnd-ok? dst mty)
                      (%mir-ty-fpr-opnd-ok? src mty))
                 #t (fail 'fneg-type-mismatch))))
          ((and (memq op '(%fmov %fadd %fsub %fmul %fdiv %fcmp)) (>= len 3))
           (if (and (= len 4) (symbol? (cadr inst)) (lir-mty-fpr? (cadr inst)))
               (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
                 (if (and (%mir-ty-fpr-opnd-ok? dst mty)
                          (%mir-ty-fpr-opnd-ok? src mty))
                     #t (fail 'float-typed-op-mismatch)))
               (let ((dst (cadr inst)) (src (caddr inst)))
                 (cond
                   ((not (and (%mir-ty-fpr-opnd-ok? dst #f)
                              (%mir-ty-fpr-opnd-ok? src #f)))
                    (fail 'float-op-requires-fpr))
                   ((and (%mir-ty-vreg? dst) (%mir-ty-vreg? src)
                         (not (eq? (cadr dst) (cadr src))))
                    (fail 'float-width-mismatch))
                   (else #t)))))
          ((and (memq op '(%fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge)) (= len 4))
           (let ((dst (cadr inst)) (lhs (caddr inst)) (rhs (cadddr inst)))
             (cond
               ((not (%mir-ty-gpr-opnd-ok? dst)) (fail 'fcmp-dst-must-be-gpr))
               ((not (and (%mir-ty-fpr-opnd-ok? lhs #f) (%mir-ty-fpr-opnd-ok? rhs #f)))
                (fail 'fcmp-args-must-be-fpr))
               ((and (%mir-ty-vreg? lhs) (%mir-ty-vreg? rhs) (not (eq? (cadr lhs) (cadr rhs))))
                (fail 'fcmp-width-mismatch))
               (else #t))))
          ((and (memq op '(%sitofp %uitofp)) (= len 3))
           (cond
             ((%mir-ty-scheme-val-vreg? (caddr inst)) (fail-gc 'int-to-fp-forbids-scheme-val))
             ((and (%mir-ty-fpr-opnd-ok? (cadr inst) #f)
                   (%mir-ty-raw-gpr-opnd-ok? (caddr inst)))
              #t)
             (else (fail 'int-to-fp-mismatch))))
          ((and (memq op '(%fptosi %fptoui)) (= len 3))
           (cond
             ((%mir-ty-scheme-val-vreg? (cadr inst)) (fail-gc 'fp-to-int-forbids-scheme-val))
             ((and (%mir-ty-raw-gpr-opnd-ok? (cadr inst))
                   (%mir-ty-fpr-opnd-ok? (caddr inst) #f))
              #t)
             (else (fail 'fp-to-int-mismatch))))
          ((and (eq? op '%bitcast-f64-to-i64) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (if (and (if (%mir-ty-vreg? dst) (memq (cadr dst) '(i64 u64 raw-bits)) (%mir-ty-phys-gpr? dst))
                      (%mir-ty-fpr-opnd-ok? src 'f64))
                 #t (fail 'bitcast-f64-to-i64-mismatch))))
          ((and (eq? op '%bitcast-i64-to-f64) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (if (and (%mir-ty-fpr-opnd-ok? dst 'f64)
                      (if (%mir-ty-vreg? src) (memq (cadr src) '(i64 u64 raw-bits)) (%mir-ty-gpr-opnd-ok? src)))
                 #t (fail 'bitcast-i64-to-f64-mismatch))))
          ((and (eq? op '%vload-128) (= len 4))
           (if (and (%mir-ty-v128-opnd-ok? (cadr inst)) (%mir-ty-gpr-opnd-ok? (caddr inst)))
               #t (fail 'vload-128-mismatch)))
          ((and (eq? op '%vstore-128) (= len 4))
           (if (and (%mir-ty-gpr-opnd-ok? (cadr inst)) (%mir-ty-v128-opnd-ok? (cadddr inst)))
               #t (fail 'vstore-128-mismatch)))
          ((and (memq op '(%vmov-128 %vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
                           %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
                           %vxor-128 %vand-128 %vor-128))
                (= len 3))
           (if (and (%mir-ty-v128-opnd-ok? (cadr inst)) (%mir-ty-v128-opnd-ok? (caddr inst)))
               #t (fail 'v128-op-mismatch)))
          ((and (eq? op '%vpack-f64x2) (= len 4))
           (if (and (%mir-ty-v128-opnd-ok? (cadr inst))
                    (%mir-ty-fpr-opnd-ok? (caddr inst) 'f64)
                    (%mir-ty-fpr-opnd-ok? (cadddr inst) 'f64))
               #t (fail 'vpack-f64x2-mismatch)))
          ((and (eq? op '%vextract-f64x2) (= len 4))
           (if (and (%mir-ty-fpr-opnd-ok? (cadr inst) 'f64)
                    (%mir-ty-v128-opnd-ok? (caddr inst)))
               #t (fail 'vextract-f64x2-mismatch)))
          ((and (memq op '(%vsplat-i32x4 %vsplat-i64x2)) (= len 3))
           (cond
             ((%mir-ty-scheme-val-vreg? (caddr inst)) (fail-gc 'vsplat-forbids-scheme-val))
             ((and (%mir-ty-v128-opnd-ok? (cadr inst)) (%mir-ty-raw-gpr-opnd-ok? (caddr inst)))
              #t)
             (else (fail 'vsplat-mismatch))))
          ((and (memq op '(%f80-from-f64 %f80-from-f32)) (= len 3))
           (let ((exp (if (eq? op '%f80-from-f64) 'f64 'f32)))
             (if (and (%mir-ty-gpr-opnd-ok? (cadr inst)) (%mir-ty-fpr-opnd-ok? (caddr inst) exp))
                 #t (fail 'f80-from-fp-mismatch))))
          ((and (memq op '(%f80-to-f64 %f80-to-f32)) (= len 3))
           (let ((exp (if (eq? op '%f80-to-f64) 'f64 'f32)))
             (if (and (%mir-ty-fpr-opnd-ok? (cadr inst) exp) (%mir-ty-gpr-opnd-ok? (caddr inst)))
                 #t (fail 'f80-to-fp-mismatch))))
          ((memq op '(%f80-from-i64 %f80-from-u64 %f80-to-i64 %f80-to-u64
                      %f80-add %f80-sub %f80-mul %f80-div %f80-neg %f80-cmp
                      %f80-ret-load %f80-ret-store))
           (let chk-f80 ((xs (if (eq? op '%f80-cmp) (cddr inst) (cdr inst))))
             (if (null? xs)
                 #t
                 (if (or (%mir-ty-phys-fpr? (car xs))
                         (and (%mir-ty-vreg? (car xs))
                              (or (lir-mty-fpr? (cadr (car xs)))
                                  (lir-mty-v128? (cadr (car xs))))))
                     (fail 'f80-ptr-got-fp-or-v128)
                     (chk-f80 (cdr xs))))))
          ((and (eq? op '%mov) (= len 3))
           (let ((dst (cadr inst)) (src (caddr inst)))
             (cond
               ((or (and (%mir-ty-vreg? dst) (not (lir-mty-gpr? (cadr dst))))
                    (and (%mir-ty-vreg? src) (not (lir-mty-gpr? (cadr src)))))
                (fail 'mov-non-gpr-vreg))
               ((and (%mir-ty-scheme-val-vreg? dst) (%mir-ty-vreg? src) (not (lir-mty-gc-traced? (cadr src))))
                (fail-gc 'mov-raw-vreg-to-scheme-val))
               ((and (%mir-ty-vreg? dst) (not (lir-mty-gc-traced? (cadr dst))) (%mir-ty-scheme-val-vreg? src))
                (fail-gc 'mov-scheme-val-to-raw-vreg))
               ((and (%mir-ty-scheme-val-vreg? dst)
                     (or (%mir-ty-phys-fpr? src) (and (real? src) (inexact? src))))
                (fail-gc 'mov-fpr-to-scheme-val))
               ((and (%mir-ty-scheme-val-vreg? dst)
                     (integer? src)
                     (not (%mir-ty-tagged-scheme-imm? src)))
                (fail-gc 'mov-untagged-imm-to-scheme-val))
               ((and (%mir-ty-vreg? dst) (%mir-ty-vreg? src)
                     (not (= (lir-mty-bit-width (cadr dst)) (lir-mty-bit-width (cadr src)))))
                (fail 'mov-width-mismatch))
               ((and (%mir-ty-vreg? dst) (or (%mir-ty-phys-fpr? src) (and (real? src) (inexact? src))))
                (fail 'mov-gpr-got-float))
               ((and (%mir-ty-vreg? dst) (integer? src) (not (%mir-ty-scheme-val-vreg? dst))
                     (not (%mir-ty-int-fits-mty? src (cadr dst))))
                (fail 'mov-imm-out-of-range))
               (else #t))))
          ((and (memq op '(%cmp %raw-cmp)) (= len 3))
           (let ((lhs (cadr inst)) (rhs (caddr inst)))
             (cond
               ((not (and (%mir-ty-gpr-opnd-ok? lhs) (%mir-ty-gpr-opnd-ok? rhs)))
                (fail 'int-cmp-non-gpr-operand))
               ((and (%mir-ty-vreg? lhs) (%mir-ty-vreg? rhs)
                     (not (eq? (lir-mty-gc-traced? (cadr lhs)) (lir-mty-gc-traced? (cadr rhs)))))
                (fail-gc 'cmp-scheme-val-vs-raw))
               ((and (%mir-ty-vreg? lhs) (%mir-ty-vreg? rhs)
                     (not (= (lir-mty-bit-width (cadr lhs)) (lir-mty-bit-width (cadr rhs)))))
                (fail 'int-cmp-width-mismatch))
               (else #t))))
          ((and (memq op '(%add %raw-add %sub %raw-sub %imul %raw-mul
                           %bit-and %bit-or %bit-xor))
                (= len 3))
           (let ((lhs (cadr inst)) (rhs (caddr inst)))
             (cond
               ((or (%mir-ty-scheme-val-vreg? lhs) (%mir-ty-scheme-val-vreg? rhs))
                (fail-gc 'alu-forbids-scheme-val))
               ((not (and (%mir-ty-raw-gpr-opnd-ok? lhs) (%mir-ty-raw-gpr-opnd-ok? rhs)))
                (fail 'int-alu-non-gpr-operand))
               ((and (%mir-ty-vreg? lhs) (%mir-ty-vreg? rhs)
                     (not (= (lir-mty-bit-width (cadr lhs)) (lir-mty-bit-width (cadr rhs)))))
                (fail 'int-alu-width-mismatch))
               (else #t))))
          ((and (memq op '(%shl %shr %sar)) (>= len 3))
           (let ((a1 (cadr inst)) (a2 (caddr inst)) (a3 (if (= len 4) (cadddr inst) #f)))
             (cond
               ((or (%mir-ty-scheme-val-vreg? a1) (%mir-ty-scheme-val-vreg? a2)
                    (and a3 (%mir-ty-scheme-val-vreg? a3)))
                (fail-gc 'shift-forbids-scheme-val))
               ((and (%mir-ty-raw-gpr-opnd-ok? a1)
                     (%mir-ty-raw-gpr-opnd-ok? a2)
                     (or (not a3) (%mir-ty-raw-gpr-opnd-ok? a3)))
                #t)
               (else (fail 'shift-non-gpr-operand)))))
          ((memq op '(%neg %not %inc %idiv %udiv %urem))
           (let chk-g ((xs (cdr inst)))
             (if (null? xs)
                 #t
                 (cond
                   ((%mir-ty-scheme-val-vreg? (car xs)) (fail-gc 'int-op-forbids-scheme-val))
                   ((%mir-ty-raw-gpr-opnd-ok? (car xs)) (chk-g (cdr xs)))
                   (else (fail 'int-op-non-gpr))))))
          ((and (memq op '(%set-boolean %setb %setbe %seta %setae)) (>= len 2))
           (if (%mir-ty-gpr-opnd-ok? (cadr inst))
               #t (fail 'setcc-dst-non-gpr)))
          ((and (memq op '(%jump-if %jump-if-false)) (>= len 2))
           (if (%mir-ty-gpr-opnd-ok? (cadr inst))
               #t (fail 'branch-cond-non-gpr)))
          (else #t)))))

(define (%mir-ty-verify-fn fn checked-defs-box)
  (let* ((fname (ppc-fn-name fn))
         (body (ppc-fn-body fn)))
    (if (not (%mir-ty-body-uses-mir-ssa? body))
        #t
        (let* ((blocks (ppc-split-flat-blocks body))
               (def-tbl (make-symbol-hash-table (lir-max2 32 (* 4 (length body)))))
               (blk-params-tbl (make-symbol-hash-table (lir-max2 16 (* 2 (length blocks)))))
               (err-box (cons #f '())))
          ;; Register function-level params if any
          (for-each
           (lambda (p)
             (if (%mir-ty-vreg? p)
                 (symbol-hash-table-put! def-tbl (caddr p) (cadr p))))
           (ppc-fn-params fn))
          ;; Pass 1: MIR-TYPE-001 (untyped rejection) + collect block params & def types
          (let b1 ((bs body))
            (if (and (pair? bs) (not (car err-box)))
                (let ((inst (car bs)))
                  (if (and (pair? inst) (eq? (car inst) '%block) (>= (length inst) 3))
                      (let ((blbl (cadr inst))
                            (bparams (caddr inst))
                            (binsts (cdddr inst)))
                        ;; Reject untyped / bare symbol %block params (MIR-TYPE-001)
                        (let ploop ((ps bparams) (ptys '()))
                          (cond
                            ((car err-box) #f)
                            ((null? ps)
                             (symbol-hash-table-put! blk-params-tbl blbl (reverse ptys)))
                            ((%mir-ty-vreg? (car ps))
                             (let ((pmty (cadr (car ps)))
                                   (psym (caddr (car ps))))
                               (set-car! checked-defs-box (+ (car checked-defs-box) 1))
                               (let ((prev (symbol-hash-table-ref def-tbl psym #f)))
                                 (if (and prev (not (eq? prev pmty)))
                                     (set-car! err-box
                                               (list #f 'mir-type-def-use-mismatch
                                                     (list fname blbl inst psym prev pmty)))
                                     (symbol-hash-table-put! def-tbl psym pmty)))
                               (ploop (cdr ps) (cons pmty ptys))))
                            (else
                             (set-car! err-box
                                       (list #f 'mir-type-untyped-vreg
                                             (list fname blbl inst (car ps)))))))
                        ;; Scan block instructions for MIR-TYPE-001 + defs
                        (let iloop ((is binsts))
                          (if (and (pair? is) (not (car err-box)))
                              (let ((sub (car is)))
                                (if (and (pair? sub) (not (eq? (car sub) '%inline-asm)))
                                    (let ((ur (%mir-ty-check-untyped-tree sub fname blbl sub)))
                                      (if (not (eq? ur #t))
                                          (set-car! err-box ur)
                                          (let ((dv (%mir-ty-inst-def-vreg-opnd sub)))
                                            (if dv
                                                (let* ((dsym (caddr dv))
                                                       (dmty (cadr dv))
                                                       (prev (symbol-hash-table-ref def-tbl dsym #f)))
                                                  (set-car! checked-defs-box (+ (car checked-defs-box) 1))
                                                  (if (and prev (not (eq? prev dmty)))
                                                      (set-car! err-box
                                                                (list #f 'mir-type-def-use-mismatch
                                                                      (list fname blbl sub dsym prev dmty)))
                                                      (symbol-hash-table-put! def-tbl dsym dmty))))))))
                                (iloop (cdr is))))))
                      (if (and (pair? inst) (not (eq? (car inst) '%inline-asm)))
                          (let ((ur (%mir-ty-check-untyped-tree inst fname '%entry inst)))
                            (if (not (eq? ur #t))
                                (set-car! err-box ur)
                                (let ((dv (%mir-ty-inst-def-vreg-opnd inst)))
                                  (if dv
                                      (let* ((dsym (caddr dv))
                                             (dmty (cadr dv))
                                             (prev (symbol-hash-table-ref def-tbl dsym #f)))
                                        (set-car! checked-defs-box (+ (car checked-defs-box) 1))
                                        (if (and prev (not (eq? prev dmty)))
                                            (set-car! err-box
                                                      (list #f 'mir-type-def-use-mismatch
                                                            (list fname '%entry inst dsym prev dmty)))
                                            (symbol-hash-table-put! def-tbl dsym dmty)))))))))
                  (b1 (cdr bs)))))
          ;; Pass 2: MIR-TYPE-002 (def-use parity) + MIR-TYPE-003 (CFG edge args) + MIR-TYPE-004 (opcode types)
          (if (not (car err-box))
              (let b2 ((bs blocks))
                (if (and (pair? bs) (not (car err-box)))
                    (let* ((blk (car bs))
                           (blbl (car blk))
                           (binsts (cadr blk)))
                      (let il2 ((is binsts))
                        (if (and (pair? is) (not (car err-box)))
                            (let ((sub (car is)))
                              (if (and (pair? sub) (not (eq? (car sub) '%inline-asm)))
                                  (begin
                                    (%mir-ty-collect-def-uses-tree sub def-tbl fname blbl sub err-box)
                                    (if (not (car err-box))
                                        (let ((ot (%mir-ty-check-inst-types sub fname blbl)))
                                          (if (not (eq? ot #t))
                                              (set-car! err-box ot))))
                                    (if (not (car err-box))
                                        (for-each
                                         (lambda (ea)
                                           (if (not (car err-box))
                                               (let* ((tlbl (car ea))
                                                      (args (cadr ea))
                                                      (ptys (symbol-hash-table-ref blk-params-tbl tlbl #f)))
                                                 (if ptys
                                                     (if (not args)
                                                         (if (pair? ptys)
                                                             (set-car! err-box
                                                                       (list #f 'mir-type-block-arg-mismatch
                                                                             (list fname blbl tlbl 'missing-args ptys))))
                                                         (if (not (= (length args) (length ptys)))
                                                             (set-car! err-box
                                                                       (list #f 'mir-type-block-arg-mismatch
                                                                             (list fname blbl tlbl 'arity (length ptys) (length args))))
                                                             (let aloop ((as args) (ps ptys) (aidx 0))
                                                               (if (and (pair? as) (not (car err-box)))
                                                                   (let ((er (%mir-ty-edge-arg-check (car as) (car ps))))
                                                                     (cond
                                                                       ((eq? er #t)
                                                                        (aloop (cdr as) (cdr ps) (+ aidx 1)))
                                                                       ((eq? er 'gc-confusion)
                                                                        (set-car! err-box
                                                                                  (list #f 'mir-type-gc-root-confusion
                                                                                        (list fname blbl tlbl aidx (car as) (car ps)))))
                                                                       (else
                                                                        (set-car! err-box
                                                                                  (list #f 'mir-type-block-arg-mismatch
                                                                                        (list fname blbl tlbl aidx (car as) (car ps)))))))))))))))
                                         (ppc-inst-jump-edge-args sub)))))
                              (il2 (cdr is)))))
                      (b2 (cdr bs))))))
          (if (car err-box) (car err-box) #t)))))

(define (verify-mir-ssa-strict-types prog)
  (if (not (and (pair? prog) (eq? (car prog) '%lir-program)))
      (list #f 'mir-type-invalid-program prog)
      (let ((checked-defs-box (cons 0 '())))
        (let loop ((fns (ppc-function-list prog)))
          (if (null? fns)
              (list #t 'ok (list (cons 'checked-defs (car checked-defs-box))))
              (let ((res (%mir-ty-verify-fn (car fns) checked-defs-box)))
                (if (eq? res #t)
                    (loop (cdr fns))
                    res)))))))

(define (verify-post-pass-invariants-impl pass-id prog pre-prog)
  (let ((r-ssa (verify-ssa-dominance-and-phis prog)))
    (if (not (car r-ssa))
        r-ssa
        (let ((r-mty (if (memq pass-id '(pass-132a0-mir-egraph pass-132a-mir-sccp
                                          pass-132a2-mir-gvn pass-132a4-mir-licm
                                          pass-132a5-mir-loop-unswitch-bce
                                          pass-132a7-mir-loop-unroll pass-132a3-mir-adce
                                          pass-132a8-mir-slp-vec pass-132a6-mir-inline))
                         (verify-mir-ssa-strict-types prog)
                         (list #t 'ok '()))))
          (if (not (car r-mty))
              r-mty
              (let ((r-m2r (if (and pre-prog
                                    (memq pass-id '(pass-132-c99-mem2reg pass-132-braun-ssa)))
                               (verify-mem2reg-no-escaped-promotion pre-prog prog)
                               (list #t 'ok '()))))
                (if (not (car r-m2r))
                    r-m2r
                    (let ((r-sm (verify-safepoint-stackmaps prog)))
                      (if (not (car r-sm))
                          r-sm
                          (if (and pre-prog
                                   (or (not pass-id)
                                       (memq pass-id '(pass-133f-lir-linear-scan
                                                       pass-133c2-regalloc-coloring
                                                       pass-133g-lir-reg-coalesce))))
                              (verify-regalloc-equivalence pre-prog prog)
                              (list #t 'ok (append (caddr r-ssa) (caddr r-sm)))))))))))))

(define verify-post-pass-invariants
  (case-lambda
    ((prog) (verify-post-pass-invariants-impl #f prog #f))
    ((a b)
     (if (symbol? a)
         (verify-post-pass-invariants-impl a b #f)
         (verify-post-pass-invariants-impl #f a b)))
    ((pass-id prog pre-prog)
     (verify-post-pass-invariants-impl pass-id prog pre-prog))))

(register-post-pass-checkers-hook! verify-post-pass-invariants)
