;;; =======================================================================
;;; Proteus Compiler: Low-Level IR (LIR) Language Specifications
;;; Active Pipeline Dialects: L_lir_managed -> L_lir_core -> L_mir_ssa -> L_lir_mach (Issues #835, #966, #979, #1017, #1021)
;;; Conforms to DSN-33, DSN-38 Architecture Specifications & Issues #753, #826, #835, #966, #979, #1017, #1021
;;; =======================================================================
;;; Formal intermediate language definitions using Nanopass DSL (define-language):
;;; - L_lir_core:      Active Pure Core Machine LIR without GC, tagging, or managed
;;;                    runtime opcodes or x86 physical register names. Target for C
;;;                    frontends and Pass 131 output, and the common IR for Pass 132/128/133.
;;; - L_lir_managed:   Active Managed Runtime Dialect LIR extending L_lir_core with
;;;                    GC allocation (%alloc / %managed-alloc), boxing (%box-*),
;;;                    write barriers, and continuation opcodes (Pass 130 output -> Pass 131 input).
;;; - L_mir_ssa:       Virtual-Register Braun SSA Middle-End IR (Issue #966).
;;; - L_lir_mach:      Physical-Register Machine LIR extending L_mir_ssa (Issues #966, #1017).
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 0. Target-Neutral Abstract Role Registers & x86-64 Machine Mapping (Issue #1017)
;;; -----------------------------------------------------------------------
(define *abstract-lir-registers*
  '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
    %tmp0 %tmp1 %tmp2 %tmp3
    %hp %hlim %env %fp %sp %ret8))

(define *abstract-lir-float-registers*
  '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
    %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))

(define *x86-mach-registers*
  '(%rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
    %r8  %r9  %r10 %r11 %r12 %r13 %r14 %r15 %al))

(define *x86-mach-float-registers*
  '(%xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
    %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15))

(define (lir-abstract-register? reg)
  (and (symbol? reg)
       (if (or (memq reg *abstract-lir-registers*)
               (memq reg *abstract-lir-float-registers*))
           #t
           #f)))

(define (lir-x86-physical-register? reg)
  (and (symbol? reg)
       (if (or (memq reg *x86-mach-registers*)
               (memq reg *x86-mach-float-registers*))
           #t
           #f)))

(define (lir-abstract-reg->x86 reg)
  (case reg
    ((%ret)  '%rax)
    ((%arg0) '%rdi)
    ((%arg1) '%rsi)
    ((%arg2) '%rdx)
    ((%arg3) '%rcx)
    ((%arg4) '%r8)
    ((%arg5) '%r9)
    ((%tmp0) '%r10)
    ((%tmp1) '%r11)
    ((%tmp2) '%rbx)
    ((%hp)   '%r12)
    ((%env)  '%r13)
    ((%hlim) '%r14)
    ((%tmp3) '%r15)
    ((%fp)   '%rbp)
    ((%sp)   '%rsp)
    ((%ret8) '%al)
    ((%f0)   '%xmm0)
    ((%f1)   '%xmm1)
    ((%f2)   '%xmm2)
    ((%f3)   '%xmm3)
    ((%f4)   '%xmm4)
    ((%f5)   '%xmm5)
    ((%f6)   '%xmm6)
    ((%f7)   '%xmm7)
    ((%f8)   '%xmm8)
    ((%f9)   '%xmm9)
    ((%f10)  '%xmm10)
    ((%f11)  '%xmm11)
    ((%f12)  '%xmm12)
    ((%f13)  '%xmm13)
    ((%f14)  '%xmm14)
    ((%f15)  '%xmm15)
    (else reg)))

(define (%lir-rewrite-abstract-tree tree)
  (cond
    ((symbol? tree) (lir-abstract-reg->x86 tree))
    ((pair? tree)
     (let loop ((cur tree) (rev '()) (changed? #f))
       (cond
         ((pair? cur)
          (let* ((orig (car cur))
                 (a (%lir-rewrite-abstract-tree orig)))
            (loop (cdr cur)
                  (cons a rev)
                  (or changed? (not (eq? a orig))))))
         (else
          (let ((tail (%lir-rewrite-abstract-tree cur)))
            (if (and (not changed?) (eq? tail cur))
                tree
                (let rev-loop ((r rev) (acc tail))
                  (if (null? r)
                      acc
                      (rev-loop (cdr r) (cons (car r) acc))))))))))
    (else tree)))

(define (%lir-lower-fn-abstract-to-x86 fn)
  (if (not (pair? fn))
      fn
      (let ((new-clauses
             (map (lambda (c)
                    (if (and (pair? c) (eq? (car c) 'body))
                        (cons 'body (%lir-rewrite-abstract-tree (cdr c)))
                        c))
                  (cdr fn))))
        (cons (car fn) new-clauses))))

(define (lir-lower-abstract-regs-to-x86 ir)
  (cond
    ((and (pair? ir) (eq? (car ir) '%lir-program))
     (cons '%lir-program
           (map (lambda (clause)
                  (if (not (pair? clause))
                      clause
                      (case (car clause)
                        ((%lir-functions)
                         (cons '%lir-functions (map %lir-lower-fn-abstract-to-x86 (cdr clause))))
                        ((%lir-main)
                         (%lir-lower-fn-abstract-to-x86 clause))
                        (else clause))))
                (cdr ir))))
    ((and (pair? ir) (memq (car ir) '(%lir-function %lir-main)))
     (%lir-lower-fn-abstract-to-x86 ir))
    (else (%lir-rewrite-abstract-tree ir))))

;;; -----------------------------------------------------------------------
;;; 0b. Canonical %lir-program, %lir-function & %lir-main SSOT Accessors (Issue #1268)
;;; -----------------------------------------------------------------------
(define (%lir-clause-list decl head)
  (if (and (pair? decl) (eq? (car decl) head) (pair? (cdr decl)) (list? (cadr decl)))
      (cadr decl)
      '()))

(define (%lir-filter-clauses clauses allowed-tags)
  (let loop ((cs clauses) (acc '()))
    (if (null? cs)
        (reverse acc)
        (let ((c (car cs)))
          (if (and (pair? c) (symbol? (car c)) (memq (car c) allowed-tags))
              (loop (cdr cs) (cons c acc))
              (loop (cdr cs) acc))))))

(define *lir-meta-clause-tags* '(weak-fns weak-data aliases top-asm))
(define *lir-func-attr-tags* '(lang abi no-callback))

;;; %lir-program accessors & constructor
(define (lir-program? x)
  (and (pair? x) (eq? (car x) '%lir-program)))

(define (lir-program-strings prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'strings (cdr prog)) 'strings)
      '()))

(define (lir-program-data prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'data (cdr prog)) 'data)
      '()))

(define (lir-program-stackmaps prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'stackmaps (cdr prog)) 'stackmaps)
      '()))

(define (lir-program-functions prog)
  (if (lir-program? prog)
      (let ((cl (assq '%lir-functions (cdr prog))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-program-main prog)
  (if (lir-program? prog)
      (assq '%lir-main (cdr prog))
      #f))

(define (lir-program-weak-fns prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'weak-fns (cdr prog)) 'weak-fns)
      '()))

(define (lir-program-weak-data prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'weak-data (cdr prog)) 'weak-data)
      '()))

(define (lir-program-aliases prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'aliases (cdr prog)) 'aliases)
      '()))

(define (lir-program-top-asm prog)
  (if (lir-program? prog)
      (%lir-clause-list (assq 'top-asm (cdr prog)) 'top-asm)
      '()))

(define (lir-program-meta-clauses prog)
  (if (lir-program? prog)
      (%lir-filter-clauses (cdr prog) *lir-meta-clause-tags*)
      '()))

(define (lir-build-meta-clauses weak-fns weak-data aliases top-asm)
  (let* ((c4 (if (pair? top-asm) (list (list 'top-asm top-asm)) '()))
         (c3 (if (pair? aliases) (cons (list 'aliases aliases) c4) c4))
         (c2 (if (pair? weak-data) (cons (list 'weak-data weak-data) c3) c3)))
    (if (pair? weak-fns) (cons (list 'weak-fns weak-fns) c2) c2)))

(define lir-make-program
  (case-lambda
    ((strings stackmaps funcs main-clause)
     (list '%lir-program
           (list 'strings strings)
           (list 'stackmaps stackmaps)
           (cons '%lir-functions funcs)
           main-clause))
    ((strings data stackmaps funcs main-clause)
     (if (pair? data)
         (list '%lir-program
               (list 'strings strings)
               (list 'data data)
               (list 'stackmaps stackmaps)
               (cons '%lir-functions funcs)
               main-clause)
         (list '%lir-program
               (list 'strings strings)
               (list 'stackmaps stackmaps)
               (cons '%lir-functions funcs)
               main-clause)))
    ((strings data stackmaps funcs main-clause meta-clauses)
     (let ((base (if (pair? data)
                     (list '%lir-program
                           (list 'strings strings)
                           (list 'data data)
                           (list 'stackmaps stackmaps)
                           (cons '%lir-functions funcs)
                           main-clause)
                     (list '%lir-program
                           (list 'strings strings)
                           (list 'stackmaps stackmaps)
                           (cons '%lir-functions funcs)
                           main-clause))))
       (if (pair? meta-clauses)
           (append base meta-clauses)
           base)))))

;;; %lir-function accessors & constructors
(define (lir-func? x)
  (and (pair? x) (eq? (car x) '%lir-function) (pair? (cdr x))))

(define (lir-func-name fn)
  (if (lir-func? fn) (cadr fn) #f))

(define (lir-func-params fn)
  (if (lir-func? fn)
      (%lir-clause-list (assq 'params (cddr fn)) 'params)
      '()))

(define (lir-func-frame-size fn)
  (if (lir-func? fn)
      (let ((cl (assq 'frame-size (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 0))
      0))

(define (lir-func-body fn)
  (if (lir-func? fn)
      (let ((cl (assq 'body (cddr fn))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-func-attrs fn)
  (if (lir-func? fn)
      (%lir-filter-clauses (cddr fn) *lir-func-attr-tags*)
      '()))

(define (lir-func-lang fn)
  (if (lir-func? fn)
      (let ((cl (assq 'lang (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 'scheme))
      'scheme))

(define (lir-func-abi fn)
  (if (lir-func? fn)
      (let ((cl (assq 'abi (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 'scheme-fast))
      'scheme-fast))

(define (lir-func-no-callback? fn)
  (if (lir-func? fn)
      (let ((cl (assq 'no-callback (cddr fn))))
        (if (and (pair? cl) (pair? (cdr cl))) (if (cadr cl) #t #f) #f))
      #f))

(define (lir-func-c99? fn)
  (eq? (lir-func-lang fn) 'c99))

(define (%lir-non-default-func-attrs attrs)
  (let loop ((as attrs) (acc '()))
    (if (null? as)
        (reverse acc)
        (let ((a (car as)))
          (cond
            ((not (pair? a)) (loop (cdr as) acc))
            ((and (eq? (car a) 'lang) (pair? (cdr a)) (eq? (cadr a) 'scheme))
             (loop (cdr as) acc))
            ((and (eq? (car a) 'abi) (pair? (cdr a)) (eq? (cadr a) 'scheme-fast))
             (loop (cdr as) acc))
            ((and (eq? (car a) 'no-callback) (pair? (cdr a)) (eq? (cadr a) #f))
             (loop (cdr as) acc))
            (else (loop (cdr as) (cons a acc))))))))

(define lir-make-function
  (case-lambda
    ((lbl params frame-size body)
     (list '%lir-function
           lbl
           (list 'params params)
           (list 'frame-size frame-size)
           (cons 'body body)))
    ((lbl params frame-size body attrs)
     (let ((base (list '%lir-function
                       lbl
                       (list 'params params)
                       (list 'frame-size frame-size)
                       (cons 'body body)))
           (eff (%lir-non-default-func-attrs attrs)))
       (if (pair? eff)
           (append base eff)
           base)))))

(define (lir-func-with-body fn new-body)
  (if (not (lir-func? fn))
      fn
      (let ((bc (assq 'body (cddr fn))))
        (if (and (pair? bc) (eq? new-body (cdr bc)))
            fn
            (cons '%lir-function
                  (cons (cadr fn)
                        (map (lambda (cl)
                               (if (and (pair? cl) (eq? (car cl) 'body))
                                   (cons 'body new-body)
                                   cl))
                             (cddr fn))))))))

(define (lir-func-with-frame-and-body fn new-frame-size new-body)
  (if (not (lir-func? fn))
      fn
      (let ((fc (assq 'frame-size (cddr fn)))
            (bc (assq 'body (cddr fn))))
        (if (and (pair? fc) (pair? (cdr fc)) (equal? new-frame-size (cadr fc))
                 (pair? bc) (eq? new-body (cdr bc)))
            fn
            (cons '%lir-function
                  (cons (cadr fn)
                        (map (lambda (cl)
                               (cond
                                 ((and (pair? cl) (eq? (car cl) 'frame-size))
                                  (list 'frame-size new-frame-size))
                                 ((and (pair? cl) (eq? (car cl) 'body))
                                  (cons 'body new-body))
                                 (else cl)))
                             (cddr fn))))))))

;;; %lir-main accessors & constructors
(define (lir-main? x)
  (and (pair? x) (eq? (car x) '%lir-main)))

(define (lir-main-frame-size m)
  (if (lir-main? m)
      (let ((cl (assq 'frame-size (cdr m))))
        (if (and (pair? cl) (pair? (cdr cl))) (cadr cl) 0))
      0))

(define (lir-main-body m)
  (if (lir-main? m)
      (let ((cl (assq 'body (cdr m))))
        (if (pair? cl) (cdr cl) '()))
      '()))

(define (lir-main-attrs m)
  (if (lir-main? m)
      (%lir-filter-clauses (cdr m) *lir-func-attr-tags*)
      '()))

(define (lir-main-with-body m new-body)
  (if (not (lir-main? m))
      m
      (let ((bc (assq 'body (cdr m))))
        (if (and (pair? bc) (eq? new-body (cdr bc)))
            m
            (cons '%lir-main
                  (map (lambda (cl)
                         (if (and (pair? cl) (eq? (car cl) 'body))
                             (cons 'body new-body)
                             cl))
                       (cdr m)))))))

(define (lir-main-with-frame-and-body m new-frame-size new-body)
  (if (not (lir-main? m))
      m
      (let ((fc (assq 'frame-size (cdr m)))
            (bc (assq 'body (cdr m))))
        (if (and (pair? fc) (pair? (cdr fc)) (equal? new-frame-size (cadr fc))
                 (pair? bc) (eq? new-body (cdr bc)))
            m
            (cons '%lir-main
                  (map (lambda (cl)
                         (cond
                           ((and (pair? cl) (eq? (car cl) 'frame-size))
                            (list 'frame-size new-frame-size))
                           ((and (pair? cl) (eq? (car cl) 'body))
                            (cons 'body new-body))
                           (else cl)))
                       (cdr m)))))))

;;; -----------------------------------------------------------------------
;;; 1. L_lir_core: Pure Core Machine LIR (Issue #835, #1017)
;;; -----------------------------------------------------------------------
(define-language L_lir_core
  (entry Program)
  (terminals
    (symbol (x lbl var cond_op sp_lbl mty))
    (integer (n offset shift frame_size tag si cnt bitmap line col al_val abi_info))
    (string (str fn_name))
    (boolean (bool_val)))
  (Register (reg)
    %ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
    %tmp0 %tmp1 %tmp2 %tmp3
    %hp %hlim %env %fp %sp %ret8
    %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
    %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
    (%reg x)
    (%reg mty x)
    (%freg x))
  (StackSlot (stk)
    (%stack offset))
  (MemRef (mem)
    (%mem reg offset)
    (%mem reg reg))
  (LValue (lval)
    reg
    stk
    mem)
  (Operand (opnd)
    lval
    n
    lbl)
  (AsmOutSpec (asm_out)
    (lval str)
    (x str)
    (x str lval))
  (AsmInSpec (asm_in)
    (opnd str)
    (x str opnd))
  (AsmClobber (asm_clob)
    str
    x)
  (AsmClause (asm_clause)
    (:outputs (asm_out ...))
    (:inputs (asm_in ...))
    (:clobbers (asm_clob ...))
    (:volatile? bool_val))
  (Inst (inst)
    ;; Debug & Source Location
    (%loc n line col)

    ;; Control Flow
    (%label lbl)
    (%block lbl (x ...) inst ...)
    (%jump lbl)
    (%jump lbl (opnd ...))
    (%jump-if-false reg lbl)
    (%jump-if-false reg lbl (opnd ...))
    (%jump-if reg lbl1 (opnd1 ...) lbl2 (opnd2 ...))
    (%jump-cond cond_op lbl)
    (%jump-cond str lbl)
    (%jump-if-zero lbl)
    (%direct-jump lbl)
    (%switch opnd lbl (opnd ...) (sc ...))
    (%switch opnd lbl (sc ...))
    (%return)
    (%return opnd)

    ;; Calls & ABI
    (%c-call fn_name shift)
    (%c-call fn_name shift al_val)
    (%c-call fn_name shift al_val abi_info)
    (%c-call fn_name shift bool_val abi_info)
    (%call-foreign fn_name shift)
    (%call-foreign fn_name shift al_val)
    (%call-foreign fn_name shift al_val abi_info)
    (%call-foreign fn_name shift bool_val abi_info)
    (%call-indirect reg shift)
    (%call-indirect reg shift al_val)
    (%call-indirect reg shift al_val abi_info)
    (%call-indirect reg shift bool_val abi_info)
    (%call-closure shift)
    (%call-closure shift sp_lbl)
    (%call-closure shift str)
    (%direct-call lbl shift)
    (%direct-call lbl shift sp_lbl)
    (%direct-call lbl shift str)
    (%direct-call lbl shift sp_lbl abi_info)
    (%direct-call lbl shift str abi_info)
    (%direct-call lbl shift bool_val abi_info)
    (%dispatch-consumer si1 si2 shift)

    ;; Memory & Data Transfer
    (%mov lval opnd)
    (%load reg1 reg2 offset)
    (%store reg1 offset opnd)
    (%load-byte-zx reg1 reg2 offset)
    (%store-byte reg1 offset opnd)
    (%push reg)
    (%pop reg)
    (%code-ref reg lbl)
    (%code-ref reg str)
    (%str-ref reg lbl)
    (%str-ref reg str)
    (%global-ref reg var)
    (%global-addr reg var)
    (%global-set! var reg)

    ;; Arithmetic / Logic / Primitives
    (%add opnd1 opnd2)
    (%raw-add opnd1 opnd2)
    (%sub opnd1 opnd2)
    (%raw-sub opnd1 opnd2)
    (%imul opnd1 opnd2)
    (%raw-mul opnd1 opnd2)
    (%neg opnd)
    (%inc opnd)
    (%cqo)
    (%idiv opnd)
    (%shl opnd shift)
    (%shl opnd %arg3)
    (%shr opnd shift)
    (%shr opnd %arg3)
    (%shr reg opnd shift)
    (%shr reg opnd %arg3)
    (%sar opnd shift)
    (%sar opnd %arg3)
    (%bit-and opnd1 opnd2)
    (%bit-or opnd1 opnd2)
    (%bit-xor opnd1 opnd2)
    (%cmp opnd1 opnd2)
    (%raw-cmp opnd1 opnd2)
    (%set-boolean opnd cond_op)

    ;; Overflow-Checked Arithmetic & Unsigned Operations (Issue #828)
    (%add-overflow reg1 reg2 opnd1 opnd2)
    (%sub-overflow reg1 reg2 opnd1 opnd2)
    (%mul-overflow reg1 reg2 opnd1 opnd2)
    (%udiv opnd)
    (%udiv reg opnd1 opnd2)
    (%urem opnd)
    (%urem reg opnd1 opnd2)
    (%setb reg)
    (%setb reg opnd1 opnd2)
    (%setbe reg)
    (%setbe reg opnd1 opnd2)
    (%seta reg)
    (%seta reg opnd1 opnd2)
    (%setae reg)
    (%setae reg opnd1 opnd2)
    (%load-typed mty reg1 reg2 offset)
    (%store-typed mty reg1 offset opnd)
    (%fmov reg1 reg2)
    (%fadd opnd1 opnd2)
    (%fsub opnd1 opnd2)
    (%fmul opnd1 opnd2)
    (%fdiv opnd1 opnd2)
    (%fcmp opnd1 opnd2)
    (%fneg mty reg1 opnd2)
    (%fpext mty reg1 opnd2)
    (%fptrunc mty reg1 opnd2)
    (%sitofp reg1 opnd2)
    (%uitofp reg1 opnd2)
    (%fptosi reg1 opnd2)
    (%fptoui reg1 opnd2)
    (%bitcast-f64-to-i64 reg1 opnd2)
    (%bitcast-i64-to-f64 reg1 opnd2)
    (%fcmp-oeq reg1 opnd2 opnd3)
    (%fcmp-une reg1 opnd2 opnd3)
    (%fcmp-olt reg1 opnd2 opnd3)
    (%fcmp-ole reg1 opnd2 opnd3)
    (%fcmp-ogt reg1 opnd2 opnd3)
    (%fcmp-oge reg1 opnd2 opnd3)
    (%trunc mty reg1 opnd2)
    (%zext mty reg1 opnd2)
    (%sext mty reg1 opnd2)
    (%syscall)
    (%syscall si)
    (%memory-fence)
    (%safepoint-poll)
    (%atomic-cas! reg1 reg2 reg3)
    (%c-atomic-load mty reg1 reg2)
    (%c-atomic-store mty reg1 reg2 n)
    (%c-atomic-xchg mty reg1 reg2 reg3)
    (%c-atomic-cmpxchg mty reg1 reg2 reg3 reg4)
    (%c-atomic-fetch-op cond_op mty reg1 reg2 reg3)
    (%c-alloca reg1 reg2)
    (%c-sp-adjust n)
    (%inline-asm str asm_clause ...))
  (StringEntry (se)
    (lbl str)
    (lbl (bytes n ...))
    (str1 str2))
  (DataChunk (dc)
    n
    (zero n)
    (reloc lbl offset))
  (DataEntry (de)
    (bss lbl al_val n)
    (bytes lbl al_val dc ...))
  (SafepointEntry (sm)
    (lbl frame_size bitmap)
    (str frame_size bitmap))
  (SwitchCase (sc)
    (opnd lbl)
    (opnd lbl (opnd ...)))
  (AliasEntry (ae)
    (lbl1 lbl2 bool_val))
  (MetaClause (mc)
    (weak-fns (lbl ...))
    (weak-data (lbl ...))
    (aliases (ae ...))
    (top-asm (str ...)))
  (FuncAttr (fa)
    (lang x)
    (abi x)
    (no-callback bool_val))
  (FunctionDecl (f)
    (%lir-function lbl (params (x ...)) (frame-size frame_size) (body inst ...) fa ...))
  (MainDecl (m)
    (%lir-main (frame-size frame_size) (body inst ...) fa ...))
  (Program (p)
    (%lir-program (strings (se ...)) (stackmaps (sm ...)) (%lir-functions f ...) m mc ...)
    (%lir-program (strings (se ...)) (data (de ...)) (stackmaps (sm ...)) (%lir-functions f ...) m mc ...)))

;;; -----------------------------------------------------------------------
;;; 2. L_lir_managed: Managed Runtime Dialect LIR (Issue #835)
;;; -----------------------------------------------------------------------
(define-language L_lir_managed
  (extends L_lir_core)
  (entry Program)
  (Inst (inst)
    (+ (%alloc opnd n tag)
       (%alloc opnd n tag si)
       (%alloc-stack opnd offset tag)
       (%managed-alloc opnd n tag)
       (%managed-alloc opnd n tag si)
       (%managed-alloc-stack opnd offset tag)
       (%managed-safepoint-poll)
       (%managed-write-barrier opnd1 offset opnd2)
       (%managed-box mty opnd1 opnd2)
       (%managed-unbox mty opnd1 opnd2)
       (%box-fixnum opnd1 opnd2)
       (%unbox-fixnum opnd1 opnd2)
       (%box-flonum opnd1 opnd2)
       (%unbox-flonum opnd1 opnd2)
       (%capture-cc lbl si)
       (%push-handler lbl si1 si2)
       (%pop-handler si)
       (%raise)
       (%set-values-count cnt)
       (%store-values-buf si cnt))))

;;; -----------------------------------------------------------------------
;;; 2b. L_mir_ssa: Virtual-Register Braun SSA Middle-End IR (Issue #966)
;;; -----------------------------------------------------------------------
(define-language L_mir_ssa
  (extends L_lir_core)
  (entry Program))

;;; -----------------------------------------------------------------------
;;; 2c. L_lir_mach: Physical-Register Machine LIR (Issue #966)
;;; -----------------------------------------------------------------------
(define-language L_lir_mach
  (extends L_mir_ssa)
  (entry Program)
  (Register (reg)
    (- (%reg x)
       (%reg mty x)
       (%freg x))
    (+ %rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
       %r8  %r9  %r10 %r11 %r12 %r13 %r14 %r15 %al
       %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
       %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15))
  (Inst (inst)
    (+ (%shl opnd %rcx)
       (%shr opnd %rcx)
       (%shr reg opnd %rcx)
       (%sar opnd %rcx))))

;;; -----------------------------------------------------------------------
