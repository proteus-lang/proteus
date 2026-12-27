;;; =======================================================================
;;; Proteus Compiler Pass 7c: R7RS-small Scheme Backend Instruction Selection
;;; Path: src/backends/scheme/180b_scheme_isel.scm
;;; Conforms to DSN-33-13 §5.6 & Issue #1284 (Scheme Backend Phase S0)
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - Binary + and * only
;;;   - Zero lexical set!, no internal define, no first-class car/cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 1. Unified Register Slot Mapping (SSOT matching lir_parallel_move.scm)
;; -----------------------------------------------------------------------

(define (scheme-phys-reg-slot r)
  (case r
    ((%rax rax %ret %al %ret8 %eax eax) 0)
    ((%rbx rbx %tmp2 %ebx ebx %bl bl) 1)
    ((%rcx rcx %arg3 %ecx ecx %cl cl) 2)
    ((%rdx rdx %arg2 %edx edx %dl dl) 3)
    ((%rsi rsi %arg1 %esi esi %sil sil) 4)
    ((%rdi rdi %arg0 %edi edi %dil dil) 5)
    ((%rbp rbp %fp %ebp ebp %bpl bpl) 6)
    ((%rsp rsp %sp %esp esp %spl spl) 7)
    ((%r8 r8 %arg4 %r8d r8d %r8b r8b) 8)
    ((%r9 r9 %arg5 %r9d r9d %r9b r9b) 9)
    ((%r10 r10 %tmp0 %r10d r10d %r10b r10b) 10)
    ((%r11 r11 %tmp1 %r11d r11d %r11b r11b) 11)
    ((%r12 r12 %hp %r12d r12d %r12b r12b) 12)
    ((%r13 r13 %env %r13d r13d %r13b r13b) 13)
    ((%r14 r14 %hlim %r14d r14d %r14b r14b) 14)
    ((%r15 r15 %tmp3 %r15d r15d %r15b r15b) 15)
    (else #f)))

(define (scheme-unwrap-reg r)
  (if (and (pair? r) (eq? (car r) '%reg) (pair? (cdr r)))
      (if (pair? (cddr r)) (caddr r) (cadr r))
      r))

(define (scheme-reg-slot r vreg-map)
  (let* ((u (scheme-unwrap-reg r))
         (p (if (symbol? u) (scheme-phys-reg-slot u) #f)))
    (cond
      (p p)
      ((and (symbol? u) (assq u (car vreg-map)))
       (cdr (assq u (car vreg-map))))
      ((symbol? u)
       (let ((next (cdr vreg-map)))
         (set-car! vreg-map (cons (cons u next) (car vreg-map)))
         (set-cdr! vreg-map (+ next 1))
         next))
      (else
       (error "Invalid register in Scheme backend:" r)))))

(define (scheme-vreg-map-make)
  (cons '() 16))

;; -----------------------------------------------------------------------
;; 2. Operand Read / Write Expressions
;; -----------------------------------------------------------------------

(define (scheme-offset-expr off vreg-map)
  (cond
    ((integer? off) (number->string off))
    ((and (pair? off) (eq? (car off) '%sib))
     (let ((idx (scheme-reg-read (cadr off) vreg-map))
           (scale (number->string (caddr off)))
           (disp (number->string (cadddr off))))
       (string-append "(+ (* " idx " " scale ") " disp ")")))
    (else (scheme-reg-read off vreg-map))))

(define (scheme-reg-read r vreg-map)
  (let ((idx (scheme-reg-slot r vreg-map)))
    (string-append "(vector-ref regs " (number->string idx) ")")))

(define (scheme-reg-write r val-expr vreg-map)
  (let ((idx (scheme-reg-slot r vreg-map)))
    (string-append "(vector-set! regs " (number->string idx) " (scm-u64 " val-expr "))")))

(define (scheme-addr-expr base off vreg-map)
  (string-append "(+ " (scheme-reg-read base vreg-map) " " (scheme-offset-expr off vreg-map) ")"))

(define (scheme-operand-read opnd vreg-map)
  (cond
    ((integer? opnd)
     (if (< opnd 0)
         (string-append "(scm-u64 " (number->string opnd) ")")
         (number->string opnd)))
    ((symbol? opnd)
     (scheme-reg-read opnd vreg-map))
    ((pair? opnd)
     (let ((tag (car opnd)))
       (cond
         ((eq? tag '%reg) (scheme-reg-read opnd vreg-map))
         ((eq? tag '%stack)
          (string-append "(scm-load-u64 " (scheme-addr-expr '%sp (cadr opnd) vreg-map) ")"))
         ((eq? tag '%mem)
          (string-append "(scm-load-u64 " (scheme-addr-expr (cadr opnd) (caddr opnd) vreg-map) ")"))
         (else
          (error "Unknown operand in Scheme backend:" opnd)))))
    (else
     (error "Invalid operand type in Scheme backend:" opnd))))

(define (scheme-operand-write dst val-expr vreg-map)
  (cond
    ((symbol? dst)
     (scheme-reg-write dst val-expr vreg-map))
    ((pair? dst)
     (let ((tag (car dst)))
       (cond
         ((eq? tag '%reg) (scheme-reg-write dst val-expr vreg-map))
         ((eq? tag '%stack)
          (string-append "(scm-store-u64! " (scheme-addr-expr '%sp (cadr dst) vreg-map) " " val-expr ")"))
         ((eq? tag '%mem)
          (string-append "(scm-store-u64! " (scheme-addr-expr (cadr dst) (caddr dst) vreg-map) " " val-expr ")"))
         (else
          (error "Unknown destination operand in Scheme backend:" dst)))))
    (else
     (error "Invalid destination operand in Scheme backend:" dst))))

(define (scheme-param-location i p)
  (if (and (pair? p) (memq (car p) '(%stack %mem %reg)))
      p
      (if (symbol? p) p (cons '%stack (list 0)))))

(define (scheme-parallel-copy-exprs target-lbl args vreg-map)
  (let* ((params (backend-get-block-params *scheme-backend-block-params* target-lbl))
         (plan (if (and (pair? params) (pair? args))
                   (lir-parallel-copy-plan-for-params
                    params args scheme-param-location #f
                    *lir-pmov-gpr-scratch-pool* *lir-pmov-fpr-scratch-pool* #f)
                   '())))
    (let loop ((ps plan) (acc '()))
      (if (null? ps)
          (reverse acc)
          (let* ((step (car ps))
                 (loc (car step))
                 (arg (cdr step)))
            (loop (cdr ps)
                  (cons (scheme-operand-write loc (scheme-operand-read arg vreg-map) vreg-map)
                        acc)))))))

;; -----------------------------------------------------------------------
;; 3. Basic-Block Partitioning & Implicit Continuation Splitting
;; -----------------------------------------------------------------------

(define (scheme-next-cont-label!)
  (let ((n (car *scheme-backend-cont-seq*)))
    (set-car! *scheme-backend-cont-seq* (+ n 1))
    (string->symbol (string-append "__scm_cont_" (number->string n)))))

(define (scheme-flatten-body insts)
  (let loop ((xs insts) (cur-lbl #f) (cur-insts '()) (blocks '()))
    (if (null? xs)
        (let ((final-blocks (if (or cur-lbl (pair? cur-insts))
                                (cons (cons (if cur-lbl cur-lbl (scheme-next-cont-label!)) (reverse cur-insts))
                                      blocks)
                                (if (null? blocks)
                                    (list (cons (scheme-next-cont-label!) '()))
                                    blocks))))
          (reverse final-blocks))
        (let ((inst (car xs)))
          (cond
            ((not (pair? inst))
             (loop (cdr xs) cur-lbl cur-insts blocks))
            ((eq? (car inst) '%label)
             (backend-record-block-params! *scheme-backend-block-params* (cadr inst) '())
             (let ((next-blocks (if (or cur-lbl (pair? cur-insts))
                                    (cons (cons (if cur-lbl cur-lbl (scheme-next-cont-label!)) (reverse cur-insts))
                                          blocks)
                                    blocks)))
               (loop (cdr xs) (cadr inst) '() next-blocks)))
            ((eq? (car inst) '%block)
             (let* ((lbl (cadr inst))
                    (params (caddr inst))
                    (body (cdddr inst))
                    (next-blocks (if (or cur-lbl (pair? cur-insts))
                                     (cons (cons (if cur-lbl cur-lbl (scheme-next-cont-label!)) (reverse cur-insts))
                                           blocks)
                                     blocks)))
               (backend-record-block-params! *scheme-backend-block-params* lbl params)
               (if (null? body)
                   (loop (cdr xs) lbl '() next-blocks)
                   (let ((inner (scheme-flatten-subblock lbl body)))
                     (loop (cdr xs) #f '() (append (reverse inner) next-blocks))))))
            (else
             (loop (cdr xs)
                   (if cur-lbl
                       cur-lbl
                       (scheme-next-cont-label!))
                   (cons inst cur-insts) blocks)))))))

(define (scheme-flatten-subblock lbl body)
  (let loop ((xs body) (cur-lbl lbl) (cur-insts '()) (blocks '()))
    (if (null? xs)
        (reverse (cons (cons cur-lbl (reverse cur-insts)) blocks))
        (let ((inst (car xs)))
          (cond
            ((not (pair? inst))
             (loop (cdr xs) cur-lbl cur-insts blocks))
            ((eq? (car inst) '%label)
             (backend-record-block-params! *scheme-backend-block-params* (cadr inst) '())
             (loop (cdr xs) (cadr inst) '()
                   (cons (cons cur-lbl (reverse cur-insts)) blocks)))
            ((eq? (car inst) '%block)
             (let* ((sub-lbl (cadr inst))
                    (sub-params (caddr inst))
                    (sub-body (cdddr inst)))
               (backend-record-block-params! *scheme-backend-block-params* sub-lbl sub-params)
               (if (null? sub-body)
                   (loop (cdr xs) sub-lbl '()
                         (cons (cons cur-lbl (reverse cur-insts)) blocks))
                   (let ((inner (scheme-flatten-subblock sub-lbl sub-body)))
                     (loop (cdr xs) #f '()
                           (append (reverse inner)
                                   (cons (cons cur-lbl (reverse cur-insts)) blocks)))))))
            (else
             (loop (cdr xs) (if cur-lbl cur-lbl (scheme-next-cont-label!))
                   (cons inst cur-insts) blocks)))))))

(define (scheme-split-mid-cond-blocks raw-blocks)
  (let loop ((bs raw-blocks) (acc '()))
    (if (null? bs)
        (reverse acc)
        (let* ((blk (car bs))
               (lbl (car blk))
               (insts (cdr blk)))
          (let split ((is insts) (cur-lbl lbl) (cur '()) (out '()))
            (cond
              ((null? is)
               (loop (cdr bs) (append (cons (cons cur-lbl (reverse cur)) out) acc)))
              ((and (pair? (car is))
                    (memq (caar is) '(%jump-cond %jump-if-false %jump-if-zero))
                    (pair? (cdr is)))
               (let ((cont-lbl (scheme-next-cont-label!)))
                 (split (cdr is) cont-lbl '()
                        (cons (cons cur-lbl (reverse (cons (list '__scm_cbranch (car is) cont-lbl) cur))) out))))
              (else
               (split (cdr is) cur-lbl (cons (car is) cur) out))))))))

;; -----------------------------------------------------------------------
;; 4. Code Resolution Helpers
;; -----------------------------------------------------------------------

(define (scheme-fn-id sym)
  (let ((hit (assq sym (car *scheme-backend-fn-id-map*))))
    (if hit (cdr hit) 0)))

(define (scheme-fn-call-target-expr sym)
  (string-append "(" (scheme-sanitize-ident "fn_" sym) " regs flags)"))

(define (scheme-c-call-expr func-name)
  (cond
    ((or (string=? func-name "putchar") (string=? func-name "proteus_write_char"))
     (if (string=? func-name "putchar")
         "(vector-set! regs 0 (scm-c-putchar (vector-ref regs 5)))"
         "(vector-set! regs 0 (scm-proteus-write-char (vector-ref regs 5)))"))
    ((string=? func-name "puts")
     "(vector-set! regs 0 (scm-c-puts (vector-ref regs 5)))")
    ((string=? func-name "proteus_write_string")
     "(vector-set! regs 0 (scm-proteus-write-string (vector-ref regs 5)))")
    ((string=? func-name "proteus_flush")
     "(vector-set! regs 0 63)")
    ((string=? func-name "exit")
     "(scm-c-exit (vector-ref regs 5))")
    ((memq (string->symbol func-name) (car *scheme-backend-fn-syms*))
     (scheme-fn-call-target-expr (string->symbol func-name)))
    (else
     (string-append "(scm-unimpl-foreign! \""
                    (scheme-escape-string func-name) "\")"))))

(define (scheme-wrap-begin exprs)
  (cond
    ((null? exprs) "0")
    ((null? (cdr exprs)) (car exprs))
    (else
     (let loop ((xs exprs) (acc "(begin"))
       (if (null? xs)
           (string-append acc ")")
           (loop (cdr xs) (string-append acc " " (car xs))))))))

(define (scheme-wrap-target-call target-lbl args vreg-map)
  (let* ((pcopy (if (pair? args) (scheme-parallel-copy-exprs target-lbl args vreg-map) '()))
         (call-expr (string-append "(" (scheme-sanitize-ident "bb_" target-lbl) ")")))
    (scheme-wrap-begin (append pcopy (list call-expr)))))

(define (scheme-emit-nonterm-inst inst vreg-map)
  (let ((op (car inst)))
    (case op
      ((%mov)
       (scheme-operand-write (cadr inst) (scheme-operand-read (caddr inst) vreg-map) vreg-map))
      ((%push)
       (let ((src (scheme-operand-read (cadr inst) vreg-map)))
         (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) 8)) (scm-store-u64! (vector-ref regs 7) " src "))")))
      ((%pop)
       (let ((dst (cadr inst)))
         (string-append "(begin "
                        (scheme-operand-write dst "(scm-load-u64 (vector-ref regs 7))" vreg-map)
                        " (vector-set! regs 7 (scm-add (vector-ref regs 7) 8)))")))
      ((%add %raw-add)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-add " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%sub %raw-sub)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-sub " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%imul %raw-mul)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-mul " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%neg)
       (let ((dst (cadr inst)))
         (scheme-operand-write dst
           (string-append "(scm-neg " (scheme-operand-read dst vreg-map) ")")
           vreg-map)))
      ((%not)
       (let ((dst (cadr inst)))
         (scheme-operand-write dst
           (string-append "(scm-bnot " (scheme-operand-read dst vreg-map) ")")
           vreg-map)))
      ((%inc)
       (let ((dst (cadr inst)))
         (scheme-operand-write dst
           (string-append "(scm-add " (scheme-operand-read dst vreg-map) " 1)")
           vreg-map)))
      ((%add-overflow)
       (let* ((dv (cadr inst)) (df (caddr inst))
              (s1 (scheme-operand-read (cadddr inst) vreg-map))
              (s2 (scheme-operand-read (car (cddddr inst)) vreg-map)))
         (string-append "(let* ((_a (scm-s64 " s1 ")) (_b (scm-s64 " s2 ")) (_sum (+ _a _b)) "
                        "(_ov (or (> _sum 9223372036854775807) (< _sum -9223372036854775808)))) "
                        (scheme-operand-write df "(if _ov 1 0)" vreg-map) " "
                        (scheme-operand-write dv "(scm-u64 _sum)" vreg-map) ")")))
      ((%sub-overflow)
       (let* ((dv (cadr inst)) (df (caddr inst))
              (s1 (scheme-operand-read (cadddr inst) vreg-map))
              (s2 (scheme-operand-read (car (cddddr inst)) vreg-map)))
         (string-append "(let* ((_a (scm-s64 " s1 ")) (_b (scm-s64 " s2 ")) (_diff (- _a _b)) "
                        "(_ov (or (> _diff 9223372036854775807) (< _diff -9223372036854775808)))) "
                        (scheme-operand-write df "(if _ov 1 0)" vreg-map) " "
                        (scheme-operand-write dv "(scm-u64 _diff)" vreg-map) ")")))
      ((%mul-overflow)
       (let* ((dv (cadr inst)) (df (caddr inst))
              (s1 (scheme-operand-read (cadddr inst) vreg-map))
              (s2 (scheme-operand-read (car (cddddr inst)) vreg-map)))
         (string-append "(let* ((_a (scm-s64 " s1 ")) (_b (scm-s64 " s2 ")) (_prod (* _a _b)) "
                        "(_ov (or (> _prod 9223372036854775807) (< _prod -9223372036854775808)))) "
                        (scheme-operand-write df "(if _ov 1 0)" vreg-map) " "
                        (scheme-operand-write dv "(scm-u64 _prod)" vreg-map) ")")))
      ((%cqo) "0")
      ((%idiv)
       (let ((d (scheme-operand-read (cadr inst) vreg-map)))
         (string-append "(let ((_d " d ") (_a (vector-ref regs 0))) "
                        "(vector-set! regs 3 (scm-irem64 _a _d)) "
                        "(vector-set! regs 0 (scm-idiv64 _a _d)))")))
      ((%udiv)
       (if (= (length inst) 2)
           (let ((d (scheme-operand-read (cadr inst) vreg-map)))
             (string-append "(let ((_d " d ") (_a (vector-ref regs 0))) "
                            "(vector-set! regs 3 (scm-urem64 _a _d)) "
                            "(vector-set! regs 0 (scm-udiv64 _a _d)))"))
           (scheme-operand-write (cadr inst)
             (string-append "(scm-udiv64 " (scheme-operand-read (caddr inst) vreg-map) " " (scheme-operand-read (cadddr inst) vreg-map) ")")
             vreg-map)))
      ((%urem)
       (if (= (length inst) 2)
           (let ((d (scheme-operand-read (cadr inst) vreg-map)))
             (string-append "(let ((_r (scm-urem64 (vector-ref regs 0) " d "))) "
                            "(vector-set! regs 3 _r) (vector-set! regs 0 _r))"))
           (scheme-operand-write (cadr inst)
             (string-append "(scm-urem64 " (scheme-operand-read (caddr inst) vreg-map) " " (scheme-operand-read (cadddr inst) vreg-map) ")")
             vreg-map)))
      ((%shl)
       (let ((dst (cadr inst)) (cnt (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-shl " (scheme-operand-read dst vreg-map) " " (scheme-operand-read cnt vreg-map) ")")
           vreg-map)))
      ((%shr)
       (if (= (length inst) 3)
           (let ((dst (cadr inst)) (cnt (caddr inst)))
             (scheme-operand-write dst
               (string-append "(scm-shr " (scheme-operand-read dst vreg-map) " " (scheme-operand-read cnt vreg-map) ")")
               vreg-map))
           (scheme-operand-write (cadr inst)
             (string-append "(scm-shr " (scheme-operand-read (caddr inst) vreg-map) " " (scheme-operand-read (cadddr inst) vreg-map) ")")
             vreg-map)))
      ((%sar)
       (let ((dst (cadr inst)) (cnt (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-sar " (scheme-operand-read dst vreg-map) " " (scheme-operand-read cnt vreg-map) ")")
           vreg-map)))
      ((%bit-and)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-band " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%bit-or)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-bor " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%bit-xor)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-bxor " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      ((%box-fixnum)
       (scheme-operand-write (cadr inst)
         (string-append "(scm-shl " (scheme-operand-read (caddr inst) vreg-map) " 2)")
         vreg-map))
      ((%unbox-fixnum)
       (scheme-operand-write (cadr inst)
         (string-append "(scm-sar " (scheme-operand-read (caddr inst) vreg-map) " 2)")
         vreg-map))
      ((%trunc %zext)
       (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
         (let ((s (scheme-operand-read src vreg-map)))
           (scheme-operand-write dst
             (case mty
               ((i8 u8) (string-append "(scm-u8 " s ")"))
               ((i16 u16) (string-append "(scm-u16 " s ")"))
               ((i32 u32) (string-append "(scm-u32 " s ")"))
               (else (string-append "(scm-u64 " s ")")))
             vreg-map))))
      ((%sext)
       (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
         (let ((s (scheme-operand-read src vreg-map)))
           (scheme-operand-write dst
             (case mty
               ((i8 u8) (string-append "(scm-u64 (scm-s8 " s "))"))
               ((i16 u16) (string-append "(scm-u64 (scm-s16 " s "))"))
               ((i32 u32) (string-append "(scm-u64 (scm-s32 " s "))"))
               (else (string-append "(scm-u64 " s ")")))
             vreg-map))))
      ((%cmp %raw-cmp)
       (string-append "(scm-set-cmp! flags "
                      (scheme-operand-read (cadr inst) vreg-map) " "
                      (scheme-operand-read (caddr inst) vreg-map) ")"))
      ((%set-boolean)
       (let ((dst (cadr inst)) (cc (caddr inst)))
         (scheme-reg-write dst
           (string-append "(if (scm-cc? flags '" (if (symbol? cc) (symbol->string cc) cc) ") 111 47)")
           vreg-map)))
      ((%setb %setbe %seta %setae)
       (let* ((cc (case op ((%setb) "setb") ((%setbe) "setbe") ((%seta) "seta") (else "setae"))))
         (if (= (length inst) 2)
             (scheme-reg-write (cadr inst) (string-append "(if (scm-cc? flags '" cc ") 1 0)") vreg-map)
             (let ((a (scheme-operand-read (caddr inst) vreg-map))
                   (b (scheme-operand-read (cadddr inst) vreg-map))
                   (cmp-op (case op ((%setb) "<") ((%setbe) "<=") ((%seta) ">") (else ">="))))
               (scheme-reg-write (cadr inst)
                 (string-append "(if (" cmp-op " (scm-u64 " a ") (scm-u64 " b ")) 1 0)")
                 vreg-map)))))
      ((%load)
       (let ((dst (cadr inst)) (base (caddr inst)) (off (cadddr inst)))
         (scheme-reg-write dst
           (string-append "(scm-load-u64 " (scheme-addr-expr base off vreg-map) ")")
           vreg-map)))
      ((%store)
       (let ((base (cadr inst)) (off (caddr inst)) (src (cadddr inst)))
         (string-append "(scm-store-u64! " (scheme-addr-expr base off vreg-map) " " (scheme-operand-read src vreg-map) ")")))
      ((%load-byte-zx)
       (let ((dst (cadr inst)) (base (caddr inst)) (off (cadddr inst)))
         (scheme-reg-write dst
           (string-append "(scm-load-u8 " (scheme-addr-expr base off vreg-map) ")")
           vreg-map)))
      ((%store-byte)
       (let ((base (cadr inst)) (off (caddr inst)) (src (cadddr inst)))
         (string-append "(scm-store-u8! " (scheme-addr-expr base off vreg-map) " " (scheme-operand-read src vreg-map) ")")))
      ((%load-typed)
       (let* ((mty (cadr inst)) (dst (caddr inst)) (base (cadddr inst)) (off (car (cddddr inst)))
              (addr (scheme-addr-expr base off vreg-map))
              (ld (case mty
                    ((i8) "scm-load-s8") ((u8) "scm-load-u8")
                    ((i16) "scm-load-s16") ((u16) "scm-load-u16")
                    ((i32) "scm-load-s32") ((u32) "scm-load-u32")
                    (else "scm-load-u64"))))
         (scheme-operand-write dst (string-append "(" ld " " addr ")") vreg-map)))
      ((%store-typed)
       (let* ((mty (cadr inst)) (base (caddr inst)) (off (cadddr inst)) (src (car (cddddr inst)))
              (addr (scheme-addr-expr base off vreg-map))
              (st (case mty
                    ((i8 u8) "scm-store-u8!")
                    ((i16 u16) "scm-store-u16!")
                    ((i32 u32) "scm-store-u32!")
                    (else "scm-store-u64!"))))
         (string-append "(" st " " addr " " (scheme-operand-read src vreg-map) ")")))
      ((%alloc)
       (let ((dst (cadr inst)) (bytes (caddr inst)) (tag (cadddr inst)))
         (scheme-operand-write dst
           (string-append "(scm-alloc! " (number->string bytes) " " (number->string tag) " regs)")
           vreg-map)))
      ((%alloc-stack)
       (let ((dst (cadr inst)) (off (caddr inst)) (tag (cadddr inst)))
         (scheme-operand-write dst
           (string-append "(+ (+ (vector-ref regs 7) " (number->string off) ") " (number->string tag) ")")
           vreg-map)))
      ((%c-alloca)
       (let ((dst (cadr inst)) (sz (caddr inst)))
         (let ((s (scheme-operand-read sz vreg-map)))
           (string-append "(let* ((_asz (* (quotient (+ " s " 15) 16) 16)) "
                          "(_nsp (scm-sub (vector-ref regs 7) _asz))) "
                          "(vector-set! regs 7 _nsp) "
                          (scheme-reg-write dst "_nsp" vreg-map) ")"))))
      ((%c-sp-adjust %safepoint-poll %memory-fence) "0")
      ((%c-unreachable) "(scm-trap! \"Reached %c-unreachable\")")
      ((%str-ref)
       (scheme-operand-write (cadr inst)
         (string-append "(+ " (scheme-sanitize-ident "s_" (caddr inst)) " 3)")
         vreg-map))
      ((%global-addr %c-tls-addr)
       (let ((dst (cadr inst)) (var (caddr inst)))
         (cond
           ((memq var (car *scheme-backend-data-syms*))
            (scheme-reg-write dst (scheme-sanitize-ident "d_" var) vreg-map))
           ((memq var (car *scheme-backend-fn-syms*))
            (scheme-reg-write dst (number->string (scheme-fn-id var)) vreg-map))
           ((assq var (car *scheme-backend-str-syms*))
            (scheme-reg-write dst (scheme-sanitize-ident "s_" var) vreg-map))
           (else
            (scheme-reg-write dst "0" vreg-map)))))
      ((%code-ref)
       (let ((dst (cadr inst)) (lbl (caddr inst)))
         (cond
           ((memq lbl (car *scheme-backend-fn-syms*))
            (scheme-operand-write dst (number->string (scheme-fn-id lbl)) vreg-map))
           ((memq lbl (car *scheme-backend-data-syms*))
            (scheme-operand-write dst (scheme-sanitize-ident "d_" lbl) vreg-map))
           ((assq lbl (car *scheme-backend-str-syms*))
            (scheme-operand-write dst (scheme-sanitize-ident "s_" lbl) vreg-map))
           (else
            (scheme-operand-write dst "0" vreg-map)))))
      ((%global-ref)
       (scheme-reg-write (cadr inst)
         (string-append "(car " (scheme-sanitize-ident "gb_" (caddr inst)) ")")
         vreg-map))
      ((%global-set!)
       (string-append "(set-car! " (scheme-sanitize-ident "gb_" (cadr inst)) " " (scheme-reg-read (caddr inst) vreg-map) ")"))
      ((%direct-call)
       (let* ((lbl (cadr inst))
              (fshift (if (pair? (cddr inst)) (+ (caddr inst) 8) 8)))
         (if (memq lbl (car *scheme-backend-fn-syms*))
             (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
                            (scheme-fn-call-target-expr lbl)
                            " (vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")
             (string-append "(scm-unimpl-slow! \""
                            (scheme-escape-string (%scheme-sym-or-str->raw lbl)) "\")"))))
      ((%c-call %call-foreign)
       (let* ((fn (cadr inst))
              (fshift (if (pair? (cddr inst)) (caddr inst) 0))
              (fname (if (symbol? fn) (symbol->raw-name fn) fn))
              (call-s (scheme-c-call-expr fname)))
         (if (> fshift 0)
             (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
                            call-s
                            " (vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")
             call-s)))
      ((%call-indirect)
       (let* ((treg (cadr inst))
              (fshift (if (pair? (cddr inst)) (+ (caddr inst) 8) 8))
              (al-val (if (pair? (cdddr inst)) (cadddr inst) #f))
              (al-expr (if (number? al-val) (string-append "(vector-set! regs 0 " (number->string al-val) ") ") "")))
         (string-append "(begin " al-expr
                        "(vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
                        "(let ((_fn (vector-ref *scm-fn-table* " (scheme-reg-read treg vreg-map) "))) "
                        "(if (procedure? _fn) (_fn regs flags) (error \"Invalid indirect call target\"))) "
                        "(vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")))
      ((%call-closure)
       (let ((fshift (if (pair? (cdr inst)) (+ (cadr inst) 8) 8)))
         (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
                        "(let ((_id (scm-load-u64 (scm-sub (vector-ref regs 10) 1)))) "
                        "(let ((_fn (vector-ref *scm-fn-table* _id))) "
                        "(if (procedure? _fn) (_fn regs flags) (error \"Invalid closure call target\")))) "
                        "(vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")))
      ((%inline-asm)
       (error "Scheme backend Fail-Closed: %inline-asm is not supported" inst))
      (else
       (error "Unknown LIR opcode in Scheme backend:" inst)))))

(define (scheme-emit-block-body insts next-lbl vreg-map)
  (let loop ((is insts) (stmts '()))
    (if (null? is)
        (let ((tail (if next-lbl
                        (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                        "(vector-ref regs 0)")))
          (scheme-wrap-begin (reverse (cons tail stmts))))
        (let* ((inst (car is))
               (op (car inst)))
          (cond
            ((eq? op '__scm_cbranch)
             (let* ((br (cadr inst))
                    (fall-lbl (caddr inst))
                    (bop (car br))
                    (tail
                     (cond
                       ((eq? bop '%jump-cond)
                        (let ((cc (if (symbol? (cadr br)) (symbol->string (cadr br)) (cadr br)))
                              (tgt (caddr br)))
                          (string-append "(if (scm-cc? flags '" cc ") ("
                                         (scheme-sanitize-ident "bb_" tgt) ") ("
                                         (scheme-sanitize-ident "bb_" fall-lbl) "))")))
                       ((eq? bop '%jump-if-false)
                        (let ((reg (cadr br))
                              (tgt (caddr br))
                              (args (if (pair? (cdddr br)) (cadddr br) '())))
                          (string-append "(if (= " (scheme-reg-read reg vreg-map) " 47) "
                                         (scheme-wrap-target-call tgt args vreg-map)
                                         " (" (scheme-sanitize-ident "bb_" fall-lbl) "))")))
                       ((eq? bop '%jump-if-zero)
                        (let ((tgt (cadr br)))
                          (string-append "(if (scm-cc? flags 'je) ("
                                         (scheme-sanitize-ident "bb_" tgt) ") ("
                                         (scheme-sanitize-ident "bb_" fall-lbl) "))")))
                       (else (error "Internal error: unexpected cbranch" br)))))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%return)
             (scheme-wrap-begin (reverse (cons "(vector-ref regs 0)" stmts))))
            ((eq? op '%jump)
             (let* ((lbl (cadr inst))
                    (args (if (pair? (cddr inst)) (caddr inst) '()))
                    (tail (cond
                            ((memq lbl '(%arg2 %ret %arg3 %tmp1))
                             (string-append "(let ((_fn (vector-ref *scm-fn-table* " (scheme-reg-read lbl vreg-map) "))) (_fn regs flags))"))
                            ((backend-has-block-params? *scheme-backend-block-params* lbl)
                             (scheme-wrap-target-call lbl args vreg-map))
                            (else
                             (string-append "(begin (vector-set! regs 10 0) " (scheme-fn-call-target-expr lbl) ")")))))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%direct-jump)
             (let* ((lbl (cadr inst))
                    (args (if (pair? (cddr inst)) (caddr inst) '()))
                    (tail (if (backend-has-block-params? *scheme-backend-block-params* lbl)
                              (scheme-wrap-target-call lbl args vreg-map)
                              (string-append "(begin (vector-set! regs 10 0) " (scheme-fn-call-target-expr lbl) ")"))))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%jump-if)
             (let* ((reg (cadr inst))
                    (then-lbl (caddr inst))
                    (then-args (cadddr inst))
                    (rest-else (cdr (cdddr inst)))
                    (else-lbl (car rest-else))
                    (else-args (cadr rest-else))
                    (tail (string-append "(if (not (= " (scheme-reg-read reg vreg-map) " 47)) "
                                         (scheme-wrap-target-call then-lbl then-args vreg-map)
                                         " "
                                         (scheme-wrap-target-call else-lbl else-args vreg-map)
                                         ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%jump-if-false)
             (let* ((reg (cadr inst))
                    (tgt (caddr inst))
                    (args (if (pair? (cdddr inst)) (cadddr inst) '()))
                    (fall-expr (if next-lbl
                                   (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                                   "(vector-ref regs 0)"))
                    (tail (string-append "(if (= " (scheme-reg-read reg vreg-map) " 47) "
                                         (scheme-wrap-target-call tgt args vreg-map)
                                         " " fall-expr ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%jump-cond)
             (let* ((cc (if (symbol? (cadr inst)) (symbol->string (cadr inst)) (cadr inst)))
                    (tgt (caddr inst))
                    (fall-expr (if next-lbl
                                   (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                                   "(vector-ref regs 0)"))
                    (tail (string-append "(if (scm-cc? flags '" cc ") ("
                                         (scheme-sanitize-ident "bb_" tgt) ") " fall-expr ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%jump-if-zero)
             (let* ((tgt (cadr inst))
                    (fall-expr (if next-lbl
                                   (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                                   "(vector-ref regs 0)"))
                    (tail (string-append "(if (scm-cc? flags 'je) ("
                                         (scheme-sanitize-ident "bb_" tgt) ") " fall-expr ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%switch)
             (let* ((val (cadr inst))
                    (def-lbl (caddr inst))
                    (has-def-args? (= (length inst) 5))
                    (def-args (if (and has-def-args? (list? (cadddr inst))) (cadddr inst) '()))
                    (cases (cond (has-def-args? (car (cddddr inst)))
                                 ((pair? (cdddr inst)) (cadddr inst))
                                 (else '())))
                    (val-expr (string-append "(scm-s64 " (scheme-operand-read val vreg-map) ")"))
                    (clauses (let cloop ((cs cases) (acc '()))
                               (if (null? cs)
                                   (reverse acc)
                                   (let* ((c (car cs))
                                          (raw-v (car c))
                                          (cv (if (and (integer? raw-v) (> raw-v 9223372036854775807))
                                                  (- raw-v 18446744073709551616)
                                                  raw-v))
                                          (clbl (cadr c))
                                          (cargs (if (and (pair? (cddr c)) (list? (caddr c))) (caddr c) '())))
                                     (cloop (cdr cs)
                                            (cons (string-append "((" (number->string cv) ") "
                                                                 (scheme-wrap-target-call clbl cargs vreg-map) ")")
                                                  acc))))))
                    (def-clause (string-append "(else " (scheme-wrap-target-call def-lbl def-args vreg-map) ")"))
                    (tail (let join ((cs (append clauses (list def-clause)))
                                     (acc (string-append "(case " val-expr)))
                            (if (null? cs)
                                (string-append acc ")")
                                (join (cdr cs) (string-append acc " " (car cs)))))))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            (else
             (loop (cdr is) (cons (scheme-emit-nonterm-inst inst vreg-map) stmts))))))))

(define (scheme-emit-cfg-function! fn-name-str body)
  (backend-reset-block-params! *scheme-backend-block-params*)
  (let* ((vreg-map (scheme-vreg-map-make))
         (raw-blocks (scheme-flatten-body body))
         (blocks (scheme-split-mid-cond-blocks raw-blocks))
         (entry-lbl (caar blocks)))
    (emit (string-append "(define (" fn-name-str " regs flags)"))
    (emit "  (letrec")
    (emit "    (")
    (let loop ((bs blocks))
      (if (pair? bs)
          (let* ((blk (car bs))
                 (lbl (car blk))
                 (insts (cdr blk))
                 (next-lbl (if (pair? (cdr bs)) (caadr bs) #f))
                 (bname (scheme-sanitize-ident "bb_" lbl))
                 (bexpr (scheme-emit-block-body insts next-lbl vreg-map)))
            (emit (string-append "     (" bname " (lambda () " bexpr "))"))
            (loop (cdr bs)))))
    (emit "    )")
    (emit (string-append "    (" (scheme-sanitize-ident "bb_" entry-lbl) ")))"))
    (emit "")))
