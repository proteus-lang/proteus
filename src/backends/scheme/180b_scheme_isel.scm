;;; =======================================================================
;;; Proteus Compiler Pass 7c: R7RS-small Scheme Backend Instruction Selection
;;; Path: src/backends/scheme/180b_scheme_isel.scm
;;; Conforms to DSN-33-13 §5.6 & Issue #1285 (Scheme Backend Phase S1)
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - Binary + and * only
;;;   - Zero lexical set!, no internal define, no first-class car/cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 1. Unified Register Slot Mapping: GPR (regs) / FPR (fregs) / Local vregs
;; -----------------------------------------------------------------------

(define *scheme-blockaddr-ids* (cons '() '()))
(define *scheme-blockaddr-next* (cons 1 '()))

(define (%scheme-blockaddr-id lbl)
  (let ((hit (assq lbl (car *scheme-blockaddr-ids*))))
    (if hit
        (cdr hit)
        (let ((id (car *scheme-blockaddr-next*)))
          (set-car! *scheme-blockaddr-next* (+ id 1))
          (set-car! *scheme-blockaddr-ids* (cons (cons lbl id) (car *scheme-blockaddr-ids*)))
          id))))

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

(define (scheme-phys-fpr-slot r)
  (case r
    ((%xmm0 xmm0 %f0) 0)
    ((%xmm1 xmm1 %f1) 1)
    ((%xmm2 xmm2 %f2) 2)
    ((%xmm3 xmm3 %f3) 3)
    ((%xmm4 xmm4 %f4) 4)
    ((%xmm5 xmm5 %f5) 5)
    ((%xmm6 xmm6 %f6) 6)
    ((%xmm7 xmm7 %f7) 7)
    ((%xmm8 xmm8 %f8) 8)
    ((%xmm9 xmm9 %f9) 9)
    ((%xmm10 xmm10 %f10) 10)
    ((%xmm11 xmm11 %f11) 11)
    ((%xmm12 xmm12 %f12) 12)
    ((%xmm13 xmm13 %f13) 13)
    ((%xmm14 xmm14 %f14) 14)
    ((%xmm15 xmm15 %f15) 15)
    (else #f)))

(define (scheme-freg-index reg)
  (let* ((r (cond
              ((and (pair? reg) (eq? (car reg) '%freg)) (cadr reg))
              ((and (pair? reg) (eq? (car reg) '%reg))
               (if (and (pair? (cdr reg)) (pair? (cddr reg))) (caddr reg) (cadr reg)))
              (else reg)))
         (idx (scheme-phys-fpr-slot r)))
    (if idx idx 0)))

(define (scheme-unwrap-reg r)
  (cond
    ((and (pair? r) (eq? (car r) '%reg) (pair? (cdr r)))
     (if (pair? (cddr r)) (caddr r) (cadr r)))
    ((and (pair? r) (eq? (car r) '%freg) (pair? (cdr r)))
     (cadr r))
    (else r)))

;; Returns (vec-name . index) where vec-name is "regs", "fregs", or "vregs"
(define (scheme-reg-loc r vreg-map)
  (let* ((freg-tag? (and (pair? r) (eq? (car r) '%freg)))
         (u (scheme-unwrap-reg r))
         (gp (if (and (not freg-tag?) (symbol? u)) (scheme-phys-reg-slot u) #f))
         (fp (if (symbol? u) (scheme-phys-fpr-slot u) #f)))
    (cond
      (gp (cons "regs" (scheme-map-gpr-slot gp)))
      (fp (cons "fregs" fp))
      ((and (symbol? u) (assq u (car vreg-map)))
       (cons "vregs" (cdr (assq u (car vreg-map)))))
      ((symbol? u)
       (let ((next (cdr vreg-map)))
         (set-car! vreg-map (cons (cons u next) (car vreg-map)))
         (set-cdr! vreg-map (+ next 1))
         (cons "vregs" next)))
      (else
       (error "Invalid register in Scheme backend:" r)))))

(define (scheme-reg-slot r vreg-map)
  (cdr (scheme-reg-loc r vreg-map)))

(define (scheme-vreg-map-make)
  (cons '() 0))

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
  (let ((loc (scheme-reg-loc r vreg-map)))
    (string-append "(vector-ref " (car loc) " " (number->string (cdr loc)) ")")))

(define (scheme-reg-write r val-expr vreg-map)
  (let ((loc (scheme-reg-loc r vreg-map)))
    (string-append "(vector-set! " (car loc) " " (number->string (cdr loc)) " (scm-u64 " val-expr "))")))

(define (scheme-addr-expr base off vreg-map)
  (string-append "(+ " (scheme-reg-read base vreg-map) " " (scheme-offset-expr off vreg-map) ")"))

(define (scheme-operand-read opnd vreg-map)
  (cond
    ((integer? opnd)
     (if (< opnd 0)
         (string-append "(scm-u64 " (number->string opnd) ")")
         (number->string opnd)))
    ((number? opnd)
     (string-append "(scm-f64->u64 " (number->string opnd) ")"))
    ((symbol? opnd)
     (scheme-reg-read opnd vreg-map))
    ((pair? opnd)
     (let ((tag (car opnd)))
       (cond
         ((or (eq? tag '%reg) (eq? tag '%freg)) (scheme-reg-read opnd vreg-map))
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
         ((or (eq? tag '%reg) (eq? tag '%freg)) (scheme-reg-write dst val-expr vreg-map))
         ((eq? tag '%stack)
          (string-append "(scm-store-u64! " (scheme-addr-expr '%sp (cadr dst) vreg-map) " " val-expr ")"))
         ((eq? tag '%mem)
          (string-append "(scm-store-u64! " (scheme-addr-expr (cadr dst) (caddr dst) vreg-map) " " val-expr ")"))
         (else
          (error "Unknown destination operand in Scheme backend:" dst)))))
    (else
     (error "Invalid destination operand in Scheme backend:" dst))))

(define (scheme-param-location i p)
  (if (and (pair? p) (memq (car p) '(%stack %mem %reg %freg)))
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
;; 3. Basic-Block Partitioning & Mid-Block Continuation Splitting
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
                   (if cur-lbl cur-lbl (scheme-next-cont-label!))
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
                    (memq (caar is) '(%jump-cond %jump-if-false %jump-if-zero %push-handler %capture-cc))
                    (pair? (cdr is)))
               (let ((cont-lbl (scheme-next-cont-label!)))
                 (split (cdr is) cont-lbl '()
                        (cons (cons cur-lbl (reverse (cons (list '__scm_cbranch (car is) cont-lbl) cur))) out))))
              (else
               (split (cdr is) cur-lbl (cons (car is) cur) out))))))))

;; -----------------------------------------------------------------------
;; 4. Code Resolution & Atomic / libc Helpers
;; -----------------------------------------------------------------------

(define (scheme-fn-id sym)
  (let ((hit (assq sym (car *scheme-backend-fn-id-map*))))
    (if hit (cdr hit) 0)))

(define (scheme-fn-call-target-expr sym)
  (string-append "(" (scheme-sanitize-ident "fn_" sym) " " (scheme-fn-sig-params) ")"))

(define (scheme-mty-load-fn mty)
  (case mty
    ((u8 i8) "scm-load-u8")
    ((u16 i16) "scm-load-u16")
    ((u32 i32) "scm-load-u32")
    (else "scm-load-u64")))

(define (scheme-mty-store-fn mty)
  (case mty
    ((u8 i8) "scm-store-u8!")
    ((u16 i16) "scm-store-u16!")
    ((u32 i32) "scm-store-u32!")
    (else "scm-store-u64!")))

(define (scheme-mty-norm-fn mty)
  (case mty
    ((u8 i8) "scm-u8")
    ((u16 i16) "scm-u16")
    ((u32 i32) "scm-u32")
    (else "scm-u64")))

(define *scheme-direct-call-runtime*
  '(("proteus_fn_display" . "(vector-set! regs 0 (scm-proteus-display (vector-ref regs 5)))")
    ("proteus_fn_port_display" . "(vector-set! regs 0 (scm-proteus-display (vector-ref regs 5)))")
    ("proteus_fn_write" . "(vector-set! regs 0 (scm-proteus-write (vector-ref regs 5)))")
    ("proteus_fn_port_write" . "(vector-set! regs 0 (scm-proteus-write (vector-ref regs 5)))")
    ("proteus_fn_write_simple" . "(vector-set! regs 0 (scm-proteus-write (vector-ref regs 5)))")
    ("proteus_fn_write_shared" . "(vector-set! regs 0 (scm-proteus-write (vector-ref regs 5)))")
    ("proteus_fn_newline" . "(vector-set! regs 0 (scm-proteus-newline))")
    ("proteus_fn_port_newline" . "(vector-set! regs 0 (scm-proteus-newline))")
    ("proteus_fn_write_char" . "(vector-set! regs 0 (scm-proteus-write-char (vector-ref regs 5)))")
    ("proteus_fn_port_write_char" . "(vector-set! regs 0 (scm-proteus-write-char (vector-ref regs 5)))")
    ("proteus_write_char" . "(vector-set! regs 0 (scm-proteus-write-char (vector-ref regs 5)))")
    ("proteus_fn_write_string" . "(vector-set! regs 0 (scm-proteus-write-string (vector-ref regs 5)))")
    ("proteus_fn_port_write_string" . "(vector-set! regs 0 (scm-proteus-write-string (vector-ref regs 5)))")
    ("proteus_write_string" . "(vector-set! regs 0 (scm-proteus-write-string (vector-ref regs 5)))")
    ("proteus_fn_write_u8" . "(vector-set! regs 0 (scm-proteus-write-u8 (vector-ref regs 5)))")
    ("proteus_fn_port_write_u8" . "(vector-set! regs 0 (scm-proteus-write-u8 (vector-ref regs 5)))")
    ("proteus_fn_flush_output_port" . "(vector-set! regs 0 63)")
    ("proteus_fn_port_flush_output" . "(vector-set! regs 0 63)")
    ("proteus_flush" . "(vector-set! regs 0 63)")
    ("proteus_fn_current_output_port" . "(vector-set! regs 0 63)")
    ("proteus_fn_current_error_port" . "(vector-set! regs 0 63)")
    ("proteus_fn_error" . "(scm-proteus-error (vector-ref regs 5))")))

(define *scheme-c-call-fixed*
  '(("__proteus_san_trap" . "(scm-c-san-trap! regs)")
    ("putchar" . "(vector-set! regs 0 (scm-c-putchar (vector-ref regs 5)))")
    ("puts" . "(vector-set! regs 0 (scm-c-puts (vector-ref regs 5)))")
    ("proteus_write_char" . "(vector-set! regs 0 (scm-proteus-write-char (vector-ref regs 5)))")
    ("proteus_write_string" . "(vector-set! regs 0 (scm-proteus-write-string (vector-ref regs 5)))")
    ("proteus_flush" . "(vector-set! regs 0 63)")
    ("exit" . "(scm-c-exit (vector-ref regs 5))")
    ("abort" . "(scm-trap! \"C abort() called\")")
    ("__errno_location" . "(vector-set! regs 0 *scm-errno-addr*)")
    ("__errno" . "(vector-set! regs 0 *scm-errno-addr*)")
    ("malloc" . "(vector-set! regs 0 (scm-c-malloc regs))")
    ("calloc" . "(vector-set! regs 0 (scm-c-calloc regs))")
    ("realloc" . "(vector-set! regs 0 (scm-c-realloc regs))")
    ("free" . "(vector-set! regs 0 (scm-c-free regs))")
    ("memcpy" . "(vector-set! regs 0 (scm-c-memcpy (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("memmove" . "(vector-set! regs 0 (scm-c-memcpy (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("memset" . "(vector-set! regs 0 (scm-c-memset (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("memcmp" . "(vector-set! regs 0 (scm-c-memcmp (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("memchr" . "(vector-set! regs 0 (scm-c-memchr (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("strlen" . "(vector-set! regs 0 (scm-c-strlen (vector-ref regs 5)))")
    ("strcpy" . "(vector-set! regs 0 (scm-c-strcpy (vector-ref regs 5) (vector-ref regs 4)))")
    ("strncpy" . "(vector-set! regs 0 (scm-c-strncpy (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("strcat" . "(vector-set! regs 0 (scm-c-strcat (vector-ref regs 5) (vector-ref regs 4)))")
    ("strcmp" . "(vector-set! regs 0 (scm-c-strcmp (vector-ref regs 5) (vector-ref regs 4)))")
    ("strncmp" . "(vector-set! regs 0 (scm-c-strncmp (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3)))")
    ("strchr" . "(vector-set! regs 0 (scm-c-strchr (vector-ref regs 5) (vector-ref regs 4)))")
    ("strrchr" . "(vector-set! regs 0 (scm-c-strrchr (vector-ref regs 5) (vector-ref regs 4)))")
    ("strstr" . "(vector-set! regs 0 (scm-c-strstr (vector-ref regs 5) (vector-ref regs 4)))")
    ("strspn" . "(vector-set! regs 0 (scm-c-strspn (vector-ref regs 5) (vector-ref regs 4) #t))")
    ("strcspn" . "(vector-set! regs 0 (scm-c-strspn (vector-ref regs 5) (vector-ref regs 4) #f))")
    ("strpbrk" . "(vector-set! regs 0 (scm-c-strpbrk (vector-ref regs 5) (vector-ref regs 4)))")
    ("atoi" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) 0 10 #t #f))")
    ("atol" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) 0 10 #t #t))")
    ("strtol" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) (vector-ref regs 4) (scm-s32 (vector-ref regs 3)) #t #t))")
    ("strtoll" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) (vector-ref regs 4) (scm-s32 (vector-ref regs 3)) #t #t))")
    ("strtoul" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) (vector-ref regs 4) (scm-s32 (vector-ref regs 3)) #f #t))")
    ("strtoull" . "(vector-set! regs 0 (scm-c-strtol (vector-ref regs 5) (vector-ref regs 4) (scm-s32 (vector-ref regs 3)) #f #t))")
    ("abs" . "(let ((_v (scm-s32 (vector-ref regs 5)))) (vector-set! regs 0 (scm-u64 (scm-s32 (if (< _v 0) (- 0 _v) _v)))))")
    ("labs" . "(let ((_v (scm-s64 (vector-ref regs 5)))) (vector-set! regs 0 (scm-u64 (if (< _v 0) (- 0 _v) _v))))")
    ("llabs" . "(let ((_v (scm-s64 (vector-ref regs 5)))) (vector-set! regs 0 (scm-u64 (if (< _v 0) (- 0 _v) _v))))")
    ("vsnprintf" . "(vector-set! regs 0 (scm-c-vsnprintf regs fregs))")
    ("vsprintf" . "(vector-set! regs 0 (scm-c-vsprintf regs fregs))")
    ("qsort" . "(vector-set! regs 0 (scm-c-qsort! regs fregs flags))")
    ("bsearch" . "(vector-set! regs 0 (scm-c-bsearch regs fregs flags))")
    ("fabs" . "(scm-libm-fabs fregs)")
    ("sqrt" . "(scm-libm-sqrt fregs)")
    ("floor" . "(scm-libm-floor fregs)")
    ("ceil" . "(scm-libm-ceil fregs)")
    ("sin" . "(scm-libm-sin fregs)")
    ("cos" . "(scm-libm-cos fregs)")
    ("tan" . "(scm-libm-tan fregs)")
    ("exp" . "(scm-libm-exp fregs)")
    ("log" . "(scm-libm-log fregs)")))

(define *scheme-bin-op-fns*
  '((%add . "scm-add") (%raw-add . "scm-add")
    (%sub . "scm-sub") (%raw-sub . "scm-sub")
    (%imul . "scm-mul") (%raw-mul . "scm-mul")
    (%shl . "scm-shl") (%sar . "scm-sar")
    (%bit-and . "scm-band") (%bit-or . "scm-bor") (%bit-xor . "scm-bxor")
    (%fadd . "scm-fadd") (%fsub . "scm-fsub") (%fmul . "scm-fmul") (%fdiv . "scm-fdiv")))

(define *scheme-ovf-ops*
  '((%add-overflow "_sum" "+") (%sub-overflow "_diff" "-") (%mul-overflow "_prod" "*")))

(define *scheme-unary-op-fns*
  '((%neg . "scm-neg") (%not . "scm-bnot")
    (%sitofp . "scm-s64->f64-u64") (%uitofp . "scm-u64->f64-u64")
    (%fptosi . "scm-f64-u64->s64") (%fptoui . "scm-f64-u64->u64")))

(define *scheme-fcmp-op-fns*
  '((%fcmp-oeq . "scm-fcmp-oeq") (%fcmp-une . "scm-fcmp-une")
    (%fcmp-olt . "scm-fcmp-olt") (%fcmp-ole . "scm-fcmp-ole")
    (%fcmp-ogt . "scm-fcmp-ogt") (%fcmp-oge . "scm-fcmp-oge")))

(define *scheme-bitop-fns*
  '((clz32 . "scm-clz32") (clz64 . "scm-clz64")
    (ctz32 . "scm-ctz32") (ctz64 . "scm-ctz64")
    (popcnt32 . "scm-popcnt32") (popcnt64 . "scm-popcnt64")
    (bswap16 . "scm-bswap16") (bswap32 . "scm-bswap32") (bswap64 . "scm-bswap64")))

(define (scheme-c-call-expr func-name fshift)
  (let ((rsp-out (string-append "(scm-sub (vector-ref regs 7) " (number->string fshift) ")"))
        (fsym (string->symbol func-name))
        (fixed (assoc func-name *scheme-c-call-fixed*)))
    (cond
      (fixed (cdr fixed))
      ((memq fsym '(__proteus_setjmp setjmp _setjmp sigsetjmp __sigsetjmp))
       "(vector-set! regs 0 (call/cc (lambda (_k) (scm-c-setjmp! regs fregs _k))))")
      ((memq fsym '(__proteus_longjmp longjmp _longjmp siglongjmp))
       "(scm-c-longjmp! regs)")
      ((string=? func-name "printf")
       (string-append "(vector-set! regs 0 (scm-c-printf regs fregs " rsp-out "))"))
      ((string=? func-name "snprintf")
       (string-append "(vector-set! regs 0 (scm-c-snprintf regs fregs " rsp-out "))"))
      ((string=? func-name "sprintf")
       (string-append "(vector-set! regs 0 (scm-c-sprintf regs fregs " rsp-out "))"))
      ((memq fsym (car *scheme-backend-fn-syms*))
       (scheme-fn-call-target-expr fsym))
      ((memq fsym (car *scheme-backend-weak-fns*))
       (string-append "(scm-trap! \"Call to unresolved weak function: "
                      (scheme-escape-string func-name) "\")"))
      (else
       (string-append "(scm-unimpl-foreign! \""
                      (scheme-escape-string func-name) "\")")))))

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

(define (scheme-resolve-sym-addr var)
  (cond
    ((memq var (car *scheme-backend-data-syms*))
     (scheme-sanitize-ident "d_" var))
    ((memq var (car *scheme-backend-fn-syms*))
     (number->string (scheme-fn-id var)))
    ((assq var (car *scheme-backend-str-syms*))
     (string-append "(+ " (scheme-sanitize-ident "s_" var) " 8)"))
    ((or (memq var (car *scheme-backend-weak-fns*))
         (memq var (car *scheme-backend-weak-data*)))
     "0")
    (else "0")))

;; -----------------------------------------------------------------------
;; 5. Instruction Selection (111/120 SSOT LIR Opcodes, %inline-asm Fail-Closed)
;; -----------------------------------------------------------------------

(define (scheme-emit-nonterm-inst inst vreg-map)
  (let* ((op (car inst))
         (bin (assq op *scheme-bin-op-fns*))
         (ovf (assq op *scheme-ovf-ops*))
         (un (assq op *scheme-unary-op-fns*))
         (fcmp (assq op *scheme-fcmp-op-fns*)))
    (cond
      (bin
       (let ((dst (cadr inst)) (src (caddr inst)))
         (scheme-operand-write dst
           (string-append "(" (cdr bin) " " (scheme-operand-read dst vreg-map) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      (ovf
       (let* ((dv (cadr inst)) (df (caddr inst))
              (vn (cadr ovf)) (aop (caddr ovf))
              (s1 (scheme-operand-read (cadddr inst) vreg-map))
              (s2 (scheme-operand-read (car (cddddr inst)) vreg-map)))
         (string-append "(let* ((_a (scm-s64 " s1 ")) (_b (scm-s64 " s2 ")) (" vn " (" aop " _a _b)) "
                        "(_ov (or (> " vn " 9223372036854775807) (< " vn " -9223372036854775808)))) "
                        (scheme-operand-write df "(if _ov 1 0)" vreg-map) " "
                        (scheme-operand-write dv (string-append "(scm-u64 " vn ")") vreg-map) ")")))
      (un
       (let ((src (if (memq op '(%neg %not)) (cadr inst) (caddr inst))))
         (scheme-operand-write (cadr inst)
           (string-append "(" (cdr un) " " (scheme-operand-read src vreg-map) ")")
           vreg-map)))
      (fcmp
       (scheme-operand-write (cadr inst)
         (string-append "(" (cdr fcmp) " "
                        (scheme-operand-read (caddr inst) vreg-map) " "
                        (scheme-operand-read (cadddr inst) vreg-map) ")")
         vreg-map))
      (else
    (case op
      ((%mov %fmov %bitcast-f64-to-i64 %bitcast-i64-to-f64)
       (scheme-operand-write (cadr inst) (scheme-operand-read (caddr inst) vreg-map) vreg-map))
      ((%f80-from-f64)
       (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " " (scheme-operand-read (caddr inst) vreg-map) ")"))
      ((%f80-to-f64)
       (scheme-operand-write (cadr inst) (string-append "(scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) ")") vreg-map))
      ((%f80-from-f32)
       (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " (scm-f32-u32->f64-u64 (scm-f64-u64->f32-u32 " (scheme-operand-read (caddr inst) vreg-map) ")))"))
      ((%f80-to-f32)
       (scheme-operand-write (cadr inst) (string-append "(scm-f32-u32->f64-u64 (scm-f64-u64->f32-u32 (scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) ")))") vreg-map))
      ((%f80-from-i64)
       (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " (scm-s64->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) "))"))
      ((%f80-from-u64)
       (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " (scm-u64->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) "))"))
      ((%f80-to-i64)
       (scheme-operand-write (cadr inst) (string-append "(scm-f64-u64->s64 (scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) "))") vreg-map))
      ((%f80-to-u64)
       (scheme-operand-write (cadr inst) (string-append "(scm-f64-u64->u64 (scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) "))") vreg-map))
      ((%f80-add %f80-sub %f80-mul %f80-div)
       (let ((fn (case op ((%f80-add) "scm-fadd") ((%f80-sub) "scm-fsub") ((%f80-mul) "scm-fmul") (else "scm-fdiv"))))
         (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " (" fn " (scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) ") (scm-f80->f64-u64 " (scheme-operand-read (cadddr inst) vreg-map) ")))")))
      ((%f80-neg)
       (string-append "(scm-f64-u64->f80! " (scheme-operand-read (cadr inst) vreg-map) " (scm-fneg-f64 (scm-f80->f64-u64 " (scheme-operand-read (caddr inst) vreg-map) ")))"))
      ((%f80-cmp)
       (let ((fn (case (cadr inst) ((oeq) "scm-fcmp-oeq") ((une) "scm-fcmp-une") ((olt) "scm-fcmp-olt") ((ole) "scm-fcmp-ole") ((ogt) "scm-fcmp-ogt") (else "scm-fcmp-oge"))))
         (scheme-operand-write (caddr inst) (string-append "(" fn " (scm-f80->f64-u64 " (scheme-operand-read (cadddr inst) vreg-map) ") (scm-f80->f64-u64 " (scheme-operand-read (list-ref inst 4) vreg-map) "))") vreg-map)))
      ((%f80-ret-load)
       (string-append "(scm-f80-ret-load! " (scheme-operand-read (cadr inst) vreg-map) ")"))
      ((%f80-ret-store)
       (string-append "(scm-f80-ret-store! " (scheme-operand-read (cadr inst) vreg-map) ")"))
      ((%vload-128)
       (let* ((di (scheme-freg-index (cadr inst)))
              (hi (number->string (+ di 16)))
              (lo (number->string di))
              (ae (scheme-addr-expr (caddr inst) (cadddr inst) vreg-map)))
         (string-append "(let ((_va " ae ")) (vector-set! fregs " lo " (scm-load-u64 _va)) (vector-set! fregs " hi " (scm-load-u64 (+ _va 8))))")))
      ((%vstore-128)
       (let* ((si (scheme-freg-index (cadddr inst)))
              (lo (number->string si))
              (hi (number->string (+ si 16)))
              (ae (scheme-addr-expr (cadr inst) (caddr inst) vreg-map)))
         (string-append "(let ((_va " ae ")) (scm-store-u64! _va (vector-ref fregs " lo ")) (scm-store-u64! (+ _va 8) (vector-ref fregs " hi ")))")))
      ((%vmov-128)
       (let* ((di (scheme-freg-index (cadr inst)))
              (si (scheme-freg-index (caddr inst))))
         (string-append "(begin (vector-set! fregs " (number->string di) " (vector-ref fregs " (number->string si) ")) "
                        "(vector-set! fregs " (number->string (+ di 16)) " (vector-ref fregs " (number->string (+ si 16)) ")))")))
      ((%vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
        %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
        %vxor-128 %vand-128 %vor-128)
       (let* ((di (scheme-freg-index (cadr inst)))
              (si (scheme-freg-index (caddr inst)))
              (dl (number->string di)) (dh (number->string (+ di 16)))
              (sl (number->string si)) (sh (number->string (+ si 16)))
              (fn (case op
                    ((%vadd-f64x2) "scm-fadd") ((%vsub-f64x2) "scm-fsub")
                    ((%vmul-f64x2) "scm-fmul") ((%vdiv-f64x2) "scm-fdiv")
                    ((%vadd-i32x4) "scm-vadd-i32x2") ((%vsub-i32x4) "scm-vsub-i32x2")
                    ((%vadd-i64x2) "scm-add") ((%vsub-i64x2) "scm-sub")
                    ((%vxor-128) "scm-bxor") ((%vand-128) "scm-band")
                    (else "scm-bor"))))
         (string-append "(begin (vector-set! fregs " dl " (" fn " (vector-ref fregs " dl ") (vector-ref fregs " sl "))) "
                        "(vector-set! fregs " dh " (" fn " (vector-ref fregs " dh ") (vector-ref fregs " sh "))))")))
      ((%vpack-f64x2)
       (let* ((di (scheme-freg-index (cadr inst)))
              (li (scheme-freg-index (caddr inst)))
              (hi (scheme-freg-index (cadddr inst))))
         (string-append "(let ((_vl (vector-ref fregs " (number->string li) ")) (_vh (vector-ref fregs " (number->string hi) "))) "
                        "(vector-set! fregs " (number->string di) " _vl) (vector-set! fregs " (number->string (+ di 16)) " _vh))")))
      ((%vextract-f64x2)
       (let* ((di (scheme-freg-index (cadr inst)))
              (si (scheme-freg-index (caddr inst)))
              (lane (cadddr inst)))
         (string-append "(vector-set! fregs " (number->string di) " (vector-ref fregs " (number->string (+ si (if (= lane 0) 0 16))) "))")))
      ((%vsplat-i32x4)
       (let* ((di (scheme-freg-index (cadr inst)))
              (sv (scheme-operand-read (caddr inst) vreg-map)))
         (string-append "(let* ((_v32 (scm-u32 " sv ")) (_v64 (+ _v32 (* _v32 *scm-two32*)))) "
                        "(vector-set! fregs " (number->string di) " _v64) (vector-set! fregs " (number->string (+ di 16)) " _v64))")))
      ((%vsplat-i64x2)
       (let* ((di (scheme-freg-index (cadr inst)))
              (sv (scheme-operand-read (caddr inst) vreg-map)))
         (string-append "(let ((_v64 (scm-u64 " sv "))) "
                        "(vector-set! fregs " (number->string di) " _v64) (vector-set! fregs " (number->string (+ di 16)) " _v64))")))
      ((%push)
       (let ((src (scheme-operand-read (cadr inst) vreg-map)))
         (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) 8)) (scm-store-u64! (vector-ref regs 7) " src "))")))
      ((%pop)
       (string-append "(begin "
                      (scheme-operand-write (cadr inst) "(scm-load-u64 (vector-ref regs 7))" vreg-map)
                      " (vector-set! regs 7 (scm-add (vector-ref regs 7) 8)))"))
      ((%inc)
       (scheme-operand-write (cadr inst)
         (string-append "(scm-add " (scheme-operand-read (cadr inst) vreg-map) " 1)")
         vreg-map))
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
      ((%shr)
       (let ((a (if (= (length inst) 3) (cadr inst) (caddr inst)))
             (b (if (= (length inst) 3) (caddr inst) (cadddr inst))))
         (scheme-operand-write (cadr inst)
           (string-append "(scm-shr " (scheme-operand-read a vreg-map) " " (scheme-operand-read b vreg-map) ")")
           vreg-map)))
      ((%c-bitop)
       (let ((h (assq (cadr inst) *scheme-bitop-fns*)))
         (scheme-operand-write (caddr inst)
           (string-append "(" (if h (cdr h) "scm-clz64") " " (scheme-operand-read (cadddr inst) vreg-map) ")")
           vreg-map)))
      ((%box-fixnum %unbox-fixnum)
       (scheme-operand-write (cadr inst)
         (string-append (if (eq? op '%box-fixnum) "(scm-shl " "(scm-sar ")
                        (scheme-operand-read (caddr inst) vreg-map) " 2)")
         vreg-map))
      ((%trunc %zext)
       (let ((mty (cadr inst)) (s (scheme-operand-read (cadddr inst) vreg-map)))
         (scheme-operand-write (caddr inst)
           (if (and (eq? op '%trunc) (eq? mty 'f32))
               (string-append "(scm-f32-u32->f64-u64 (scm-f64-u64->f32-u32 " s "))")
               (string-append "(" (scheme-mty-norm-fn mty) " " s ")"))
           vreg-map)))
      ((%sext)
       (let ((mty (cadr inst)) (s (scheme-operand-read (cadddr inst) vreg-map)))
         (scheme-operand-write (caddr inst)
           (case mty
             ((i8 u8) (string-append "(scm-u64 (scm-s8 " s "))"))
             ((i16 u16) (string-append "(scm-u64 (scm-s16 " s "))"))
             ((i32 u32) (string-append "(scm-u64 (scm-s32 " s "))"))
             (else (string-append "(scm-u64 " s ")")))
           vreg-map)))
      ((%fneg)
       (scheme-operand-write (caddr inst)
         (string-append (if (eq? (cadr inst) 'f32) "(scm-fneg-f32 " "(scm-fneg-f64 ")
                        (scheme-operand-read (cadddr inst) vreg-map) ")")
         vreg-map))
      ((%fpext)
       (scheme-operand-write (caddr inst) (scheme-operand-read (cadddr inst) vreg-map) vreg-map))
      ((%fptrunc)
       (scheme-operand-write (caddr inst)
         (string-append "(scm-f32-u32->f64-u64 (scm-f64-u64->f32-u32 " (scheme-operand-read (cadddr inst) vreg-map) "))")
         vreg-map))
      ((%fcmp)
       (string-append "(scm-fcmp! flags "
                      (scheme-operand-read (cadr inst) vreg-map) " "
                      (scheme-operand-read (caddr inst) vreg-map) ")"))
      ((%box-flonum)
       (string-append "(scm-store-u64! (+ " (scheme-operand-read (cadr inst) vreg-map) " 8) "
                      (scheme-operand-read (caddr inst) vreg-map) ")"))
      ((%unbox-flonum)
       (scheme-operand-write (cadr inst)
         (string-append "(scm-load-u64 (+ " (scheme-operand-read (caddr inst) vreg-map) " 8))")
         vreg-map))
      ;; Comparisons & Flags
      ((%cmp %raw-cmp)
       (string-append "(scm-set-cmp! flags "
                      (scheme-operand-read (cadr inst) vreg-map) " "
                      (scheme-operand-read (caddr inst) vreg-map) ")"))
      ((%set-boolean)
       (let ((dst (cadr inst)) (cc (caddr inst)))
         (scheme-reg-write dst
           (string-append "(if " (scheme-emit-cc-test-expr cc) " 111 47)")
           vreg-map)))
      ((%setb %setbe %seta %setae)
       (let* ((cc (case op ((%setb) "setb") ((%setbe) "setbe") ((%seta) "seta") (else "setae"))))
         (if (= (length inst) 2)
             (scheme-reg-write (cadr inst) (string-append "(if " (scheme-emit-cc-test-expr cc) " 1 0)") vreg-map)
             (let ((a (scheme-operand-read (caddr inst) vreg-map))
                   (b (scheme-operand-read (cadddr inst) vreg-map))
                   (cmp-op (case op ((%setb) "<") ((%setbe) "<=") ((%seta) ">") (else ">="))))
               (scheme-reg-write (cadr inst)
                 (string-append "(if (" cmp-op " (scm-u64 " a ") (scm-u64 " b ")) 1 0)")
                 vreg-map)))))
      ;; Memory Access
      ((%load)
       (scheme-reg-write (cadr inst)
         (string-append "(scm-load-u64 " (scheme-addr-expr (caddr inst) (cadddr inst) vreg-map) ")")
         vreg-map))
      ((%store)
       (string-append "(scm-store-u64! " (scheme-addr-expr (cadr inst) (caddr inst) vreg-map) " "
                      (scheme-operand-read (cadddr inst) vreg-map) ")"))
      ((%load-byte-zx)
       (scheme-reg-write (cadr inst)
         (string-append "(scm-load-u8 " (scheme-addr-expr (caddr inst) (cadddr inst) vreg-map) ")")
         vreg-map))
      ((%store-byte)
       (string-append "(scm-store-u8! " (scheme-addr-expr (cadr inst) (caddr inst) vreg-map) " "
                      (scheme-operand-read (cadddr inst) vreg-map) ")"))
      ((%load-typed)
       (let* ((mty (cadr inst)) (dst (caddr inst)) (base (cadddr inst)) (off (car (cddddr inst)))
              (addr (scheme-addr-expr base off vreg-map))
              (ld (case mty
                    ((i8) "scm-load-s8") ((u8) "scm-load-u8")
                    ((i16) "scm-load-s16") ((u16) "scm-load-u16")
                    ((i32) "scm-load-s32") ((u32) "scm-load-u32")
                    ((f32) "scm-load-f32")
                    (else "scm-load-u64"))))
         (scheme-operand-write dst (string-append "(" ld " " addr ")") vreg-map)))
      ((%store-typed)
       (let* ((mty (cadr inst)) (base (caddr inst)) (off (cadddr inst)) (src (car (cddddr inst)))
              (addr (scheme-addr-expr base off vreg-map))
              (st (case mty
                    ((i8 u8) "scm-store-u8!")
                    ((i16 u16) "scm-store-u16!")
                    ((i32 u32) "scm-store-u32!")
                    ((f32) "scm-store-f32!")
                    (else "scm-store-u64!"))))
         (string-append "(" st " " addr " " (scheme-operand-read src vreg-map) ")")))
      ;; C11 Atomics (6 opcodes, sequential RMW on checked linear memory)
      ((%atomic-cas!)
       (let ((dst (cadr inst)) (box (caddr inst)) (newv (cadddr inst)))
         (string-append "(let* ((_a (+ " (scheme-reg-read box vreg-map) " 11)) "
                        "(_cur (scm-load-u64 _a)) (_exp " (scheme-reg-read dst vreg-map) ")) "
                        "(if (= _cur _exp) "
                        "(begin (scm-store-u64! _a " (scheme-reg-read newv vreg-map) ") "
                        (scheme-reg-write dst "111" vreg-map) ") "
                        (scheme-reg-write dst "47" vreg-map) "))")))
      ((%c-atomic-load)
       (let ((mty (cadr inst)) (dst (caddr inst)) (ptr (cadddr inst)))
         (scheme-reg-write dst
           (string-append "(" (scheme-mty-load-fn mty) " " (scheme-reg-read ptr vreg-map) ")")
           vreg-map)))
      ((%c-atomic-store)
       (let ((mty (cadr inst)) (ptr (caddr inst)) (val (cadddr inst)))
         (string-append "(" (scheme-mty-store-fn mty) " "
                        (scheme-reg-read ptr vreg-map) " "
                        (scheme-reg-read val vreg-map) ")")))
      ((%c-atomic-xchg)
       (let* ((mty (cadr inst)) (dst (caddr inst)) (ptr (cadddr inst)) (val (list-ref inst 4))
              (ld (scheme-mty-load-fn mty)) (st (scheme-mty-store-fn mty)))
         (string-append "(let* ((_p " (scheme-reg-read ptr vreg-map) ") "
                        "(_old (" ld " _p)) (_nv " (scheme-reg-read val vreg-map) ")) "
                        "(" st " _p _nv) " (scheme-reg-write dst "_old" vreg-map) ")")))
      ((%c-atomic-cmpxchg)
       (let* ((mty (cadr inst)) (dst (caddr inst)) (ptr (cadddr inst))
              (ep (list-ref inst 4)) (des (list-ref inst 5))
              (ld (scheme-mty-load-fn mty)) (st (scheme-mty-store-fn mty)) (nm (scheme-mty-norm-fn mty)))
         (string-append "(let* ((_p " (scheme-reg-read ptr vreg-map) ") "
                        "(_ep " (scheme-reg-read ep vreg-map) ") "
                        "(_cur (" ld " _p)) (_exp (" ld " _ep))) "
                        "(if (= _cur _exp) "
                        "(begin (" st " _p (" nm " " (scheme-reg-read des vreg-map) ")) "
                        (scheme-reg-write dst "1" vreg-map) ") "
                        "(begin (" st " _ep _cur) "
                        (scheme-reg-write dst "0" vreg-map) ")))")))
      ((%c-atomic-fetch-op)
       (let* ((aop (cadr inst)) (mty (caddr inst)) (dst (cadddr inst))
              (ptr (list-ref inst 4)) (val (list-ref inst 5))
              (ld (scheme-mty-load-fn mty)) (st (scheme-mty-store-fn mty)) (nm (scheme-mty-norm-fn mty))
              (expr (case aop
                      ((add) "(scm-add _old _v)")
                      ((sub) "(scm-sub _old _v)")
                      ((and) "(scm-band _old _v)")
                      ((or)  "(scm-bor _old _v)")
                      ((xor) "(scm-bxor _old _v)")
                      ((nand) "(scm-bnot (scm-band _old _v))")
                      (else "(scm-add _old _v)"))))
         (string-append "(let* ((_p " (scheme-reg-read ptr vreg-map) ") "
                        "(_v (" nm " " (scheme-reg-read val vreg-map) ")) "
                        "(_old (" ld " _p)) (_nv (" nm " " expr "))) "
                        "(" st " _p _nv) " (scheme-reg-write dst "_old" vreg-map) ")")))
      ;; Allocation & Stack
      ((%alloc)
       (scheme-operand-write (cadr inst)
         (string-append "(scm-alloc! " (number->string (caddr inst)) " " (number->string (cadddr inst)) " regs)")
         vreg-map))
      ((%alloc-stack)
       (scheme-operand-write (cadr inst)
         (string-append "(+ (+ (vector-ref regs 7) " (number->string (caddr inst)) ") " (number->string (cadddr inst)) ")")
         vreg-map))
      ((%c-alloca)
       (let ((s (scheme-operand-read (caddr inst) vreg-map)))
         (string-append "(let* ((_asz (* (quotient (+ " s " 15) 16) 16)) "
                        "(_nsp (scm-sub (vector-ref regs 7) _asz))) "
                        "(vector-set! regs 7 _nsp) "
                        (scheme-reg-write (cadr inst) "_nsp" vreg-map) ")")))
      ((%c-sp-adjust %safepoint-poll %memory-fence) "0")
      ((%c-unreachable) "(scm-trap! \"Reached %c-unreachable\")")
      ;; Strings / Globals / Code References (Unified Polyglot Layout)
      ((%str-ref)
       (scheme-operand-write (cadr inst)
         (string-append "(+ " (scheme-sanitize-ident "s_" (caddr inst)) " 11)")
         vreg-map))
      ((%global-addr %c-tls-addr)
       (scheme-reg-write (cadr inst) (scheme-resolve-sym-addr (caddr inst)) vreg-map))
      ((%code-ref)
       (scheme-operand-write (cadr inst) (scheme-resolve-sym-addr (caddr inst)) vreg-map))
      ((%blockaddr)
       (scheme-operand-write (cadr inst) (number->string (%scheme-blockaddr-id (caddr inst))) vreg-map))
      ((%global-ref)
       (scheme-reg-write (cadr inst)
         (string-append "(car " (scheme-sanitize-ident "gb_" (caddr inst)) ")")
         vreg-map))
      ((%global-set!)
       (if (and (backend-dce-output?)
                (memq (cadr inst) (car *scheme-backend-write-only-gvars*)))
           "0"
           (string-append "(set-car! " (scheme-sanitize-ident "gb_" (cadr inst)) " " (scheme-reg-read (caddr inst) vreg-map) ")")))
      ;; Exceptions / Multi-Values / Syscall
      ((%pop-handler)
       (string-append "(scm-pop-handler! (+ (vector-ref regs 7) " (number->string (cadr inst)) "))"))
      ((%raise)
       "(scm-raise! (vector-ref regs 0))")
      ((%set-values-count)
       (string-append "(set-car! *scm-values-count* " (number->string (cadr inst)) ")"))
      ((%store-values-buf)
       (let ((base-si (cadr inst)) (cnt (caddr inst)))
         (let loop ((i 0) (acc '()))
           (if (>= i cnt)
               (scheme-wrap-begin (reverse acc))
               (let ((off (+ base-si (* -8 i))))
                 (loop (+ i 1)
                       (cons (string-append "(vector-set! *scm-values-buf* " (number->string i)
                                            " (scm-load-u64 (+ (vector-ref regs 7) " (number->string off) ")))")
                             acc)))))))
      ((%dispatch-consumer)
       (let* ((consumer-si (cadr inst))
              (aligned-si (caddr inst))
              (fshift (if (pair? (cdddr inst)) (+ (cadddr inst) 8) 8)))
         (string-append
          "(let ((_vc (car *scm-values-count*))) "
          "(set-car! *scm-values-count* 1) "
          "(let* ((_cobj (scm-load-u64 (+ (vector-ref regs 7) " (number->string consumer-si) "))) "
          "(_cid (scm-load-u64 (scm-sub _cobj 1))) "
          "(_sp (vector-ref regs 7))) "
          "(vector-set! regs 10 _cobj) "
          "(cond "
          "((= _vc 0) (vector-set! regs 0 0)) "
          "((= _vc 1) (let ((_v0 (vector-ref regs 0))) (scm-store-u64! (+ _sp " (number->string aligned-si) ") _v0) (vector-set! regs 5 _v0) (vector-set! regs 0 4))) "
          "(else (let ((_lim (if (> _vc 64) 64 _vc))) "
          "(let _vl ((_i 0)) (if (< _i _lim) (begin (if (< _i 6) (scm-store-u64! (+ _sp (+ " (number->string aligned-si) " (* -8 _i))) (vector-ref *scm-values-buf* _i)) (scm-store-u64! (+ _sp (+ " (number->string aligned-si) " (* (- _i 6) 8))) (vector-ref *scm-values-buf* _i))) (_vl (+ _i 1))))) "
          "(if (> _lim 0) (vector-set! regs 5 (vector-ref *scm-values-buf* 0))) "
          "(if (> _lim 1) (vector-set! regs 4 (vector-ref *scm-values-buf* 1))) "
          "(if (> _lim 2) (vector-set! regs 3 (vector-ref *scm-values-buf* 2))) "
          "(if (> _lim 3) (vector-set! regs 2 (vector-ref *scm-values-buf* 3))) "
          "(if (> _lim 4) (vector-set! regs 8 (vector-ref *scm-values-buf* 4))) "
          "(if (> _lim 5) (vector-set! regs 9 (vector-ref *scm-values-buf* 5))) "
          "(vector-set! regs 0 (* _lim 4)))) "
          "(if (= _cid 0) (scm-invoke-cc! regs) "
          "(let ((_fn (vector-ref *scm-fn-table* _cid))) "
          "(if (procedure? _fn) "
          "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
          "(_fn " (scheme-fn-sig-params) ") "
          "(vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) "))) "
          "(scm-trap! \"Invalid values consumer\")))))))")))
      ((%syscall)
       (if (pair? (cdr inst))
           (let ((si (cadr inst)))
             (string-append "(vector-set! regs 0 (scm-syscall! "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string si) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 8)) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 16)) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 24)) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 32)) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 40)) ")) "
                            "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 48)) "))))"))
           "(vector-set! regs 0 (scm-syscall! (vector-ref regs 0) (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3) (vector-ref regs 10) (vector-ref regs 8) (vector-ref regs 9)))"))
      ((%osal-io-open %osal-io-read %osal-io-write %osal-io-close
        %osal-clock-mono-ns
        %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
        %osal-poll-create %osal-poll-ctl %osal-poll-wait
        %osal-mmap %osal-munmap)
       (let ((op-str (symbol->string (car inst))))
         (if (pair? (cdr inst))
             (let ((si (cadr inst)))
               (string-append "(vector-set! regs 0 (scm-osal! '" op-str " "
                              "(scm-load-u64 (+ (vector-ref regs 7) " (number->string si) ")) "
                              "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 8)) ")) "
                              "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 16)) ")) "
                              "(scm-load-u64 (+ (vector-ref regs 7) " (number->string (- si 24)) "))))"))
             (string-append "(vector-set! regs 0 (scm-osal! '" op-str
                            " (vector-ref regs 5) (vector-ref regs 4) (vector-ref regs 3) (vector-ref regs 10)))"))))
      ;; Calls
      ((%direct-call)
       (let* ((lbl (cadr inst))
              (fshift (if (pair? (cddr inst)) (+ (caddr inst) 8) 8)))
         (cond
           ((eq? lbl '__proteus_setjmp)
            "(vector-set! regs 0 (call/cc (lambda (_k) (scm-c-setjmp! regs fregs _k))))")
           ((eq? lbl '__proteus_longjmp)
            "(scm-c-longjmp! regs)")
           ((eq? lbl '__proteus_san_trap)
            "(scm-c-san-trap! regs)")
           ((memq lbl (car *scheme-backend-fn-syms*))
            (let ((rm (car *scheme-dce-reg-remap*)))
              (if (and (backend-dce-output?) rm (not (assv 7 rm)))
                  (scheme-fn-call-target-expr lbl)
                  (let ((sp-s (number->string (scheme-map-gpr-slot 7))))
                    (string-append "(begin (vector-set! regs " sp-s " (scm-sub (vector-ref regs " sp-s ") " (number->string fshift) ")) "
                                   (scheme-fn-call-target-expr lbl)
                                   " (vector-set! regs " sp-s " (scm-add (vector-ref regs " sp-s ") " (number->string fshift) ")))")))))
           ((memq lbl (car *scheme-backend-weak-fns*))
            (string-append "(scm-trap! \"Call to unresolved weak function: "
                           (scheme-escape-string (%scheme-sym-or-str->raw lbl)) "\")"))
           ((assoc (%scheme-sym-or-str->raw lbl) *scheme-direct-call-runtime*)
            (cdr (assoc (%scheme-sym-or-str->raw lbl) *scheme-direct-call-runtime*)))
           (else
            (string-append "(scm-unimpl-slow! \""
                           (scheme-escape-string (%scheme-sym-or-str->raw lbl)) "\")")))))
      ((%c-call %call-foreign)
       (let* ((fn (cadr inst))
              (fshift (if (pair? (cddr inst)) (caddr inst) 0))
              (fname (if (symbol? fn) (symbol->raw-name fn) fn))
              (call-s (scheme-c-call-expr fname fshift)))
         (if (and (> fshift 0)
                  (not (memq (string->symbol fname) '(__proteus_setjmp setjmp _setjmp sigsetjmp __sigsetjmp __proteus_longjmp longjmp _longjmp siglongjmp printf snprintf sprintf))))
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
                        "(let* ((_tid " (scheme-reg-read treg vreg-map) ") "
                        "(_fn (if (and (> _tid 0) (< _tid (vector-length *scm-fn-table*))) (vector-ref *scm-fn-table* _tid) #f))) "
                        "(if (procedure? _fn) (_fn " (scheme-fn-sig-params) ") (scm-trap! \"Invalid indirect call target\"))) "
                        "(vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")))
      ((%call-closure)
       (let ((fshift (if (pair? (cdr inst)) (+ (cadr inst) 8) 8)))
         (string-append "(begin (vector-set! regs 7 (scm-sub (vector-ref regs 7) " (number->string fshift) ")) "
                        "(let ((_id (scm-load-u64 (scm-sub (vector-ref regs 10) 1)))) "
                        "(if (= _id 0) (scm-invoke-cc! regs) "
                        "(let ((_fn (if (< _id (vector-length *scm-fn-table*)) (vector-ref *scm-fn-table* _id) #f))) "
                        "(if (procedure? _fn) (_fn " (scheme-fn-sig-params) ") (scm-trap! \"Invalid closure call target\"))))) "
                        "(vector-set! regs 7 (scm-add (vector-ref regs 7) " (number->string fshift) ")))")))
      ((%inline-asm)
       (error "Scheme backend Fail-Closed: %inline-asm is not supported" inst))
      (else
       (error "Unknown LIR opcode in Scheme backend:" inst)))))))

(define (scheme-emit-cbranch br fall-lbl vreg-map)
  (let ((bop (car br)))
    (cond
      ((eq? bop '%jump-cond)
       (let ((cc (cadr br))
             (tgt (caddr br)))
         (string-append "(if " (scheme-emit-cc-test-expr cc) " ("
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
         (string-append "(if " (scheme-emit-cc-test-expr 'je) " ("
                        (scheme-sanitize-ident "bb_" tgt) ") ("
                        (scheme-sanitize-ident "bb_" fall-lbl) "))")))
      ((eq? bop '%push-handler)
       (let ((catch-lbl (cadr br))
             (frame-si (caddr br))
             (handler-si (cadddr br)))
         (string-append
          "(let ((_p_fa (+ (vector-ref regs 7) " (number->string frame-si) ")) "
          "(_p_sp (vector-ref regs 7)) "
          "(_p_hv (scm-load-u64 (+ (vector-ref regs 7) " (number->string handler-si) ")))) "
          "(let ((_exn (call/cc (lambda (_hk) (scm-push-handler! _p_fa _hk _p_sp _p_hv) '(__scm_ok))))) "
          "(if (and (pair? _exn) (eq? (car _exn) '__scm_ok)) "
          "(" (scheme-sanitize-ident "bb_" fall-lbl) ") "
          "(begin (vector-set! regs 5 _exn) (vector-set! regs 7 _p_sp) (vector-set! regs 0 _p_hv) (vector-set! regs 10 _p_hv) "
          "(" (scheme-sanitize-ident "bb_" catch-lbl) ")))))")))
      ((eq? bop '%capture-cc)
       (let ((ret-lbl (cadr br))
             (k-si (caddr br)))
         (string-append
          "(let ((_cv (call/cc (lambda (_k) (scm-register-cc! _k regs fregs))))) "
          "(if (and (pair? _cv) (eq? (car _cv) '__scm_cc_resume)) "
          "(begin (vector-set! regs 5 (cdr _cv)) (vector-set! regs 0 (cdr _cv)) (" (scheme-sanitize-ident "bb_" ret-lbl) ")) "
          "(begin (vector-set! regs 0 _cv) (scm-store-u64! (+ (vector-ref regs 7) " (number->string k-si) ") _cv) (" (scheme-sanitize-ident "bb_" fall-lbl) "))))")))
      (else (error "Internal error: unexpected cbranch" br)))))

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
             (scheme-wrap-begin (reverse (cons (scheme-emit-cbranch (cadr inst) (caddr inst) vreg-map) stmts))))
            ((or (eq? op '%push-handler) (eq? op '%capture-cc))
             (let ((fall-lbl (if next-lbl next-lbl (scheme-next-cont-label!))))
               (scheme-wrap-begin (reverse (cons (scheme-emit-cbranch inst fall-lbl vreg-map) stmts)))))
            ((eq? op '%return)
             (scheme-wrap-begin (reverse (cons "(vector-ref regs 0)" stmts))))
            ((eq? op '%jump)
             (let* ((lbl (cadr inst))
                    (args (if (pair? (cddr inst)) (caddr inst) '()))
                    (tail (cond
                            ((memq lbl '(%arg2 %ret %arg3 %tmp1))
                             (string-append "(let* ((_tid " (scheme-reg-read lbl vreg-map) ") "
                                            "(_fn (if (and (> _tid 0) (< _tid (vector-length *scm-fn-table*))) (vector-ref *scm-fn-table* _tid) #f))) "
                                            "(if (procedure? _fn) (_fn " (scheme-fn-sig-params) ") (scm-trap! \"Invalid indirect jump target\")))"))
                            ((backend-has-block-params? *scheme-backend-block-params* lbl)
                             (scheme-wrap-target-call lbl args vreg-map))
                            (else
                             (let ((rm (car *scheme-dce-reg-remap*)))
                               (if (and (backend-dce-output?) rm (not (assv 10 rm)))
                                   (scheme-fn-call-target-expr lbl)
                                   (string-append "(begin (vector-set! regs " (number->string (scheme-map-gpr-slot 10)) " 0) "
                                                  (scheme-fn-call-target-expr lbl) ")")))))))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%direct-jump)
             (let* ((lbl (cadr inst))
                    (args (if (pair? (cddr inst)) (caddr inst) '()))
                    (tail (if (backend-has-block-params? *scheme-backend-block-params* lbl)
                              (scheme-wrap-target-call lbl args vreg-map)
                              (let ((rm (car *scheme-dce-reg-remap*)))
                                (if (and (backend-dce-output?) rm (not (assv 10 rm)))
                                    (scheme-fn-call-target-expr lbl)
                                    (string-append "(begin (vector-set! regs " (number->string (scheme-map-gpr-slot 10)) " 0) "
                                                   (scheme-fn-call-target-expr lbl) ")"))))))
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
             (let* ((cc (cadr inst))
                    (tgt (caddr inst))
                    (fall-expr (if next-lbl
                                   (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                                   "(vector-ref regs 0)"))
                    (tail (string-append "(if " (scheme-emit-cc-test-expr cc) " ("
                                         (scheme-sanitize-ident "bb_" tgt) ") " fall-expr ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%jump-if-zero)
             (let* ((tgt (cadr inst))
                    (fall-expr (if next-lbl
                                   (string-append "(" (scheme-sanitize-ident "bb_" next-lbl) ")")
                                   "(vector-ref regs 0)"))
                    (tail (string-append "(if " (scheme-emit-cc-test-expr 'je) " ("
                                         (scheme-sanitize-ident "bb_" tgt) ") " fall-expr ")")))
               (scheme-wrap-begin (reverse (cons tail stmts)))))
            ((eq? op '%indirect-br)
             (let* ((val (cadr inst))
                    (lbls (if (and (pair? (cddr inst)) (list? (caddr inst))) (caddr inst) '()))
                    (val-expr (string-append "(scm-u64 " (scheme-operand-read val vreg-map) ")"))
                    (clauses (let iloop ((ls lbls) (acc '()))
                               (if (null? ls)
                                   (reverse acc)
                                   (let* ((clbl (car ls))
                                          (cid (%scheme-blockaddr-id clbl)))
                                     (iloop (cdr ls)
                                            (cons (string-append "((" (number->string cid) ") "
                                                                 (scheme-wrap-target-call clbl '() vreg-map) ")")
                                                  acc))))))
                    (def-clause "(else (scm-trap! \"Invalid %indirect-br target\"))")
                    (tail (let join ((cs (append clauses (list def-clause)))
                                     (acc (string-append "(case " val-expr)))
                            (if (null? cs)
                                (string-append acc ")")
                                (join (cdr cs) (string-append acc " " (car cs)))))))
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

(define (%scheme-single-block-simple? blocks)
  (and (= (length blocks) 1)
       (let ((entry-lbl (caar blocks)))
         (let loop ((is (cdar blocks)))
           (if (null? is)
               #t
               (let ((inst (car is)))
                 (if (not (pair? inst))
                     (loop (cdr is))
                     (let ((op (car inst)))
                       (cond
                         ((memq op '(__scm_cbranch %push-handler %capture-cc
                                     %jump-cond %jump-if-zero %jump-if-false
                                     %jump-if %indirect-br %switch))
                          #f)
                         ((memq op '(%jump %direct-jump))
                          (and (pair? (cdr inst))
                               (not (eq? (cadr inst) entry-lbl))
                               (not (backend-has-block-params? *scheme-backend-block-params* (cadr inst)))
                               (loop (cdr is))))
                         (else (loop (cdr is))))))))))))

(define (scheme-emit-cfg-function! fn-name-str body)
  (backend-reset-block-params! *scheme-backend-block-params*)
  (let* ((vreg-map (scheme-vreg-map-make))
         (raw-blocks (scheme-flatten-body body))
         (blocks (scheme-split-mid-cond-blocks raw-blocks))
         (entry-lbl (caar blocks)))
    (if (and (backend-dce-output?) (%scheme-single-block-simple? blocks))
        (let* ((bexpr (scheme-emit-block-body (cdar blocks) #f vreg-map))
               (n-vregs (cdr vreg-map)))
          (emit (string-append "(define (" fn-name-str " " (scheme-fn-sig-params) ")"))
          (if (> n-vregs 0)
              (begin
                (emit (string-append "  (let ((vregs (make-vector " (number->string n-vregs) " 0)))"))
                (emit (string-append "    " bexpr "))")))
              (emit (string-append "  " bexpr ")")))
          (emit ""))
        ;; Emit block lines into a buffer first so exact local vreg count is known
        (let* ((block-lines (let loop ((bs blocks) (acc '()))
                              (if (null? bs)
                                  (reverse acc)
                                  (let* ((blk (car bs))
                                         (lbl (car blk))
                                         (insts (cdr blk))
                                         (next-lbl (if (pair? (cdr bs)) (caadr bs) #f))
                                         (bname (scheme-sanitize-ident "bb_" lbl))
                                         (bexpr (scheme-emit-block-body insts next-lbl vreg-map)))
                                    (loop (cdr bs)
                                          (cons (string-append "     (" bname " (lambda () " bexpr "))") acc))))))
               (n-vregs (cdr vreg-map)))
          (emit (string-append "(define (" fn-name-str " " (scheme-fn-sig-params) ")"))
          (if (> n-vregs 0)
              (emit (string-append "  (let ((vregs (make-vector " (number->string n-vregs) " 0)))")))
          (emit "  (letrec")
          (emit "    (")
          (let ploop ((ls block-lines))
            (if (pair? ls)
                (begin (emit (car ls)) (ploop (cdr ls)))))
          (emit "    )")
          (if (> n-vregs 0)
              (emit (string-append "    (" (scheme-sanitize-ident "bb_" entry-lbl) "))))"))
              (emit (string-append "    (" (scheme-sanitize-ident "bb_" entry-lbl) ")))")))
          (emit "")))))
