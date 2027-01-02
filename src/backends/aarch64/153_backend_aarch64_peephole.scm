;;; =======================================================================
;;; Proteus Compiler Pass 153: AArch64 Machine Peephole Optimizer
;;; Conforms to DSN-33-13 §5.5 & Issue #1275 (Backend Phase B3)
;;; Pure Scheme transform over L_asm_aarch64 (no define-pass dependency so
;;; WASM_CODEGEN_PREVIEW_SRCS remains minimal).
;;;
;;; Rules (all soundness-guarded):
;;;   1. Redundant 64-bit mov elimination (self mov xN,xN [NOT wN!],
;;;      roundtrip mov xA,xB / mov xB,xA, dead overwrite mov xA,s1 / mov xA,s2)
;;;   2. Adjacent str/ldr -> stp/ldp pairing (8B aligned, [-512,504],
;;;      forbids sp, forbids ldp Rt==Rt2 and Rt==base)
;;;   3. cmp r, #0 + b.cc eq/ne -> cbz/cbnz fusion (forbids sp/xzr/wzr,
;;;      requires NZCV flags dead after branch)
;;;   4. Fallthrough jump elimination (b L immediately before %label L)
;;; =======================================================================

(define (arm-peep-x-gpr? r)
  (and (symbol? r)
       (memq r '(x0 x1 x2 x3 x4 x5 x6 x7 x8 x9 x10 x11 x12 x13 x14 x15
                 x16 x17 x18 x19 x20 x21 x22 x23 x24 x25 x26 x27 x28 x29 x30))))

(define (arm-peep-x-or-xzr? r)
  (or (arm-peep-x-gpr? r) (eq? r 'xzr)))

(define (arm-peep-cbz-reg? r)
  (and (symbol? r)
       (not (memq r '(sp wsp xzr wzr)))
       (or (arm-peep-x-gpr? r)
           (let ((s (symbol->string r)))
             (and (>= (string-length s) 2)
                  (char=? (string-ref s 0) #\w)
                  (let ((num (string->number (substring s 1 (string-length s)))))
                    (and (integer? num) (>= num 0) (<= num 30))))))))

(define (arm-peep-x-w-same? r1 r2)
  (cond
    ((eq? r1 r2) #t)
    ((and (symbol? r1) (symbol? r2))
     (let ((s1 (symbol->string r1))
           (s2 (symbol->string r2)))
       (and (>= (string-length s1) 2)
            (>= (string-length s2) 2)
            (or (char=? (string-ref s1 0) #\x) (char=? (string-ref s1 0) #\w))
            (or (char=? (string-ref s2 0) #\x) (char=? (string-ref s2 0) #\w))
            (string=? (substring s1 1 (string-length s1))
                      (substring s2 1 (string-length s2))))))
    (else #f)))

(define (arm-peep-opnd-uses-reg? opnd reg)
  (cond
    ((symbol? opnd) (arm-peep-x-w-same? opnd reg))
    ((pair? opnd)
     (or (arm-peep-opnd-uses-reg? (car opnd) reg)
         (arm-peep-opnd-uses-reg? (cdr opnd) reg)))
    (else #f)))

(define (arm-peep-norm-mem mem)
  (cond
    ((and (pair? mem) (eq? (car mem) '%mem) (= (length mem) 3) (integer? (caddr mem)))
     (cons (cadr mem) (caddr mem)))
    ((and (pair? mem) (eq? (car mem) '%stack) (= (length mem) 2) (integer? (cadr mem)))
     (cons 'sp (cadr mem)))
    (else #f)))

(define (arm-peep-stp-offset-ok? d)
  (and (integer? d)
       (>= d -512)
       (<= d 504)
       (= (modulo d 8) 0)))

(define (arm-peep-w-gpr? r)
  (and (symbol? r)
       (not (eq? r 'wzr))
       (not (eq? r 'wsp))
       (let ((s (symbol->string r)))
         (and (>= (string-length s) 2)
              (char=? (string-ref s 0) #\w)
              (let ((num (string->number (substring s 1 (string-length s)))))
                (and (integer? num) (>= num 0) (<= num 30)))))))

(define (arm-peep-xw-gpr? r)
  (or (arm-peep-x-gpr? r) (arm-peep-w-gpr? r)))

(define (arm-peep-imm-val opnd)
  (cond
    ((integer? opnd) opnd)
    ((and (pair? opnd) (eq? (car opnd) '%imm) (= (length opnd) 2) (integer? (cadr opnd)))
     (cadr opnd))
    (else #f)))

(define (arm-peep-imm-zero? opnd)
  (let ((v (arm-peep-imm-val opnd)))
    (and v (= v 0))))

(define (arm-peep-reg-dead-after? rest reg)
  ;; Conservative: #t only if reg is unconditionally overwritten before any read.
  (let loop ((xs rest))
    (if (null? xs)
        #f
        (let ((inst (car xs)))
          (if (not (pair? inst))
              #f
              (case (car inst)
                ((mov movz movn adrp adr)
                 (if (and (= (length inst) 3)
                          (arm-peep-x-w-same? (cadr inst) reg)
                          (not (arm-peep-opnd-uses-reg? (caddr inst) reg)))
                     #t
                     (if (arm-peep-opnd-uses-reg? (cdr inst) reg) #f (loop (cdr xs)))))
                ((ldr ldrh ldrb ldrsb ldrsh ldrsw)
                 (if (and (= (length inst) 3)
                          (arm-peep-x-w-same? (cadr inst) reg)
                          (not (arm-peep-opnd-uses-reg? (caddr inst) reg)))
                     #t
                     (if (arm-peep-opnd-uses-reg? (cdr inst) reg) #f (loop (cdr xs)))))
                ((%label b b.cc bl blr ret br-reg cbz cbnz %raw-asm)
                 #f)
                (else
                 (if (arm-peep-opnd-uses-reg? (cdr inst) reg)
                     #f
                     (loop (cdr xs))))))))))

(define (arm-peep-ldst-pair-ok? i0 i1)
  ;; True if i0 and i1 are pairable str/str or ldr/ldr with same base and +/-8B aligned offset.
  (and (pair? i0) (pair? i1)
       (eq? (car i0) (car i1))
       (memq (car i0) '(str ldr))
       (= (length i0) 3) (= (length i1) 3)
       (let ((is-load? (eq? (car i0) 'ldr))
             (m0 (arm-peep-norm-mem (caddr i0)))
             (m1 (arm-peep-norm-mem (caddr i1))))
         (and m0 m1
              (eq? (car m0) (car m1))
              (if is-load?
                  (and (arm-peep-x-gpr? (cadr i0))
                       (arm-peep-x-gpr? (cadr i1))
                       (not (eq? (cadr i0) (cadr i1)))
                       (not (eq? (cadr i0) (car m0)))
                       (not (eq? (cadr i1) (car m0))))
                  (and (arm-peep-x-or-xzr? (cadr i0))
                       (arm-peep-x-or-xzr? (cadr i1))))
              (or (and (= (cdr m1) (+ (cdr m0) 8)) (arm-peep-stp-offset-ok? (cdr m0)))
                  (and (= (cdr m0) (+ (cdr m1) 8)) (arm-peep-stp-offset-ok? (cdr m1))))))))

(define (arm-peep-make-pair i0 i1)
  (let* ((op (if (eq? (car i0) 'str) 'stp 'ldp))
         (m0 (arm-peep-norm-mem (caddr i0)))
         (m1 (arm-peep-norm-mem (caddr i1)))
         (base (car m0)))
    (if (< (cdr m0) (cdr m1))
        (list op (cadr i0) (cadr i1) (list '%mem base (cdr m0)))
        (list op (cadr i1) (cadr i0) (list '%mem base (cdr m1))))))

(define (arm-peep-intervening-safe-for-pair? inst i0-reg base is-load?)
  ;; Conservative window check for wider ldp/stp pairing (up to 4 instructions).
  (and (pair? inst)
       (memq (car inst) '(mov movz movn movk add sub and orr eor lsl lsr asr
                          sxtb sxth sxtw uxtb uxth ldr ldrh ldrb ldrsb ldrsh ldrsw str strh strb))
       (let ((op (car inst)))
         (cond
           ((memq op '(str strh strb ldr ldrh ldrb ldrsb ldrsh ldrsw))
            ;; Require disjoint constant offset off the same base (no aliasing)
            (let ((m (and (= (length inst) 3) (arm-peep-norm-mem (caddr inst)))))
              (and m (eq? (car m) base)
                   (not (arm-peep-opnd-uses-reg? (cadr inst) base))
                   (if (memq op '(ldr ldrh ldrb ldrsb ldrsh ldrsw))
                       (and (not (arm-peep-x-w-same? (cadr inst) base))
                            (not (arm-peep-x-w-same? (cadr inst) i0-reg)))
                       (not (and is-load? (arm-peep-x-w-same? (cadr inst) i0-reg)))))))
           (else
            ;; ALU/mov: must not clobber base, and must not write/read i0-reg if moving it
            (let ((dst (if (pair? (cdr inst)) (cadr inst) #f)))
              (and dst
                   (not (arm-peep-x-w-same? dst base))
                   (not (arm-peep-x-w-same? dst i0-reg))
                   (or is-load? (not (arm-peep-opnd-uses-reg? (cddr inst) i0-reg))))))))))

(define (arm-peep-try-wide-pair i0 rest max-win)
  ;; Scans up to max-win instructions ahead for a matching str/ldr to pair with i0.
  ;; Returns (cons (cons pair-inst mid-rev) tail) or #f.
  (if (not (and (pair? i0) (memq (car i0) '(str ldr)) (= (length i0) 3)
                (let ((m (arm-peep-norm-mem (caddr i0))))
                  (and m (arm-peep-x-or-xzr? (cadr i0))))))
      #f
      (let* ((is-load? (eq? (car i0) 'ldr))
             (m0 (arm-peep-norm-mem (caddr i0)))
             (base (car m0))
             (r0 (cadr i0)))
        (let loop ((xs rest) (n 0) (mid-rev '()))
          (if (or (null? xs) (>= n max-win))
              #f
              (let ((cur (car xs))
                    (tl (cdr xs)))
                (cond
                  ((and (arm-peep-ldst-pair-ok? i0 cur)
                        (let ((mc (arm-peep-norm-mem (caddr cur))))
                          (not (or (= (cdr mc) (cdr m0))))))
                   ;; Check none of the mid insts alias cur's memory offset or touch cur's reg
                   (let* ((mc (arm-peep-norm-mem (caddr cur)))
                          (rc (cadr cur))
                          (mid-ok?
                           (let ml ((ms mid-rev))
                             (if (null? ms)
                                 #t
                                 (let ((mi (car ms)))
                                   (and (not (arm-peep-x-w-same? (cadr mi) rc))
                                        (or (not is-load?)
                                            (not (arm-peep-opnd-uses-reg? (cdr mi) rc)))
                                        (or (not (memq (car mi) '(str strh strb ldr ldrh ldrb ldrsb ldrsh ldrsw)))
                                            (let ((mm (arm-peep-norm-mem (caddr mi))))
                                              (and mm (eq? (car mm) base)
                                                   (or (<= (+ (cdr mm) 8) (cdr mc))
                                                       (<= (+ (cdr mc) 8) (cdr mm))))))
                                        (or (not (memq (car mi) '(str strh strb)))
                                            (not (arm-peep-opnd-uses-reg? (cadr mi) rc)))
                                        (ml (cdr ms))))))))
                     (if mid-ok?
                         (cons (cons (arm-peep-make-pair i0 cur) mid-rev) tl)
                         #f)))
                  ((arm-peep-intervening-safe-for-pair? cur r0 base is-load?)
                   ;; Also ensure cur doesn't overlap i0's [m0, m0+8)
                   (let ((mm (and (memq (car cur) '(str strh strb ldr ldrh ldrb ldrsb ldrsh ldrsw))
                                  (arm-peep-norm-mem (caddr cur)))))
                     (if (and mm (not (or (<= (+ (cdr mm) 8) (cdr m0)) (<= (+ (cdr m0) 8) (cdr mm)))))
                         #f
                         (loop tl (+ n 1) (cons cur mid-rev)))))
                  (else #f))))))))

(define (arm-peep-flags-dead-after? rest)
  (let loop ((xs rest))
    (if (null? xs)
        #t
        (let ((inst (car xs)))
          (if (not (pair? inst))
              #f
              (case (car inst)
                ;; Instructions that read NZCV: NOT dead!
                ((b.cc cset %raw-asm) #f)
                ;; Instructions that definitely overwrite NZCV or exit/merge block: dead!
                ((cmp adds subs fcmp fcmp-zero bl blr ret b br-reg %label) #t)
                ;; Neutral instructions: keep scanning
                ((%p2align %align nop mov movz movk movn adr adrp add-lo12 add-lsl ldr-lit
                  add sub mul sdiv udiv smulh msub and orr eor mvn lsl lsr asr neg
                  sxtb sxth sxtw uxtb uxth stp ldp str ldr strh ldrh strb ldrb ldrsb ldrsh ldrsw
                  ldar ldarh ldarb stlr stlrh stlrb ldaxr ldaxrh ldaxrb stlxr stlxrh stlxrb
                  casal clrex dmb mrs msr fmov fadd fsub fmul fdiv fneg fcvt scvtf ucvtf fcvtzs fcvtzu)
                 (loop (cdr xs)))
                (else #f)))))))

(define (aarch64-peephole-pass-once insts)
  (let loop ((xs insts) (acc '()) (changed? #f))
    (if (null? xs)
        (cons (reverse acc) changed?)
        (let* ((i0 (car xs))
               (r0 (cdr xs))
               (i1 (if (pair? r0) (car r0) #f))
               (r1 (if (pair? r0) (cdr r0) '())))
          (cond
            ;; 1a. Self 64-bit mov elimination (mov xN, xN; mov sp, sp; mov xzr, xzr)
            ;;     CRITICAL: NEVER eliminate 32-bit (mov wN, wN) since it zeroes upper 32 bits!
            ((and (pair? i0)
                  (eq? (car i0) 'mov)
                  (= (length i0) 3)
                  (eq? (cadr i0) (caddr i0))
                  (or (arm-peep-x-or-xzr? (cadr i0)) (eq? (cadr i0) 'sp)))
             (loop r0 acc #t))

            ;; 1b. Self 64-bit fmov elimination (fmov dN, dN)
            ((and (pair? i0)
                  (eq? (car i0) 'fmov)
                  (= (length i0) 3)
                  (eq? (cadr i0) (caddr i0))
                  (symbol? (cadr i0))
                  (let ((s (symbol->string (cadr i0))))
                    (and (>= (string-length s) 2) (char=? (string-ref s 0) #\d))))
             (loop r0 acc #t))

            ;; 1c. Roundtrip 64-bit mov elimination: (mov xA xB) (mov xB xA) -> (mov xA xB)
            ((and i1
                  (pair? i0) (eq? (car i0) 'mov) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'mov) (= (length i1) 3)
                  (arm-peep-x-gpr? (cadr i0))
                  (arm-peep-x-gpr? (caddr i0))
                  (eq? (cadr i1) (caddr i0))
                  (eq? (caddr i1) (cadr i0)))
             (loop r1 (cons i0 acc) #t))

            ;; 1d. Dead overwrite 64-bit mov: (mov xA s1) (mov xA s2) -> (mov xA s2) when s2 doesn't read xA
            ((and i1
                  (pair? i0) (eq? (car i0) 'mov) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'mov) (= (length i1) 3)
                  (arm-peep-x-gpr? (cadr i0))
                  (eq? (cadr i1) (cadr i0))
                  (not (arm-peep-opnd-uses-reg? (caddr i1) (cadr i0))))
             (loop (cons i1 r1) acc #t))

            ;; 2a/2b. Adjacent str/ldr -> stp/ldp pairing
            ((and i1 (arm-peep-ldst-pair-ok? i0 i1))
             (loop r1 (cons (arm-peep-make-pair i0 i1) acc) #t))

            ;; 2c. Wider str/ldr -> stp/ldp pairing (window up to 4 insts)
            ((and i1 (arm-peep-try-wide-pair i0 r0 4))
             => (lambda (hit)
                  (let* ((pair-inst (caar hit))
                         (mid-rev (cdar hit))
                         (tl (cdr hit)))
                    (if (eq? (car pair-inst) 'stp)
                        (loop tl (cons pair-inst (append mid-rev acc)) #t)
                        (loop tl (append mid-rev (cons pair-inst acc)) #t)))))

            ;; 2d. madd / msub fusion:
            ;;   (mul rD rA rB) (add rD rC rD | add rD rD rC) -> (madd rD rA rB rC)
            ;;   (mul rD rA rB) (sub rD rC rD)                -> (msub rD rA rB rC)
            ((and i1
                  (pair? i0) (eq? (car i0) 'mul) (= (length i0) 4)
                  (pair? i1) (eq? (car i1) 'add) (= (length i1) 4)
                  (arm-peep-xw-gpr? (cadr i0))
                  (eq? (cadr i1) (cadr i0))
                  (or (and (eq? (caddr i1) (cadr i0)) (arm-peep-xw-gpr? (cadddr i1))
                           (not (eq? (cadddr i1) (cadr i0))))
                      (and (eq? (cadddr i1) (cadr i0)) (arm-peep-xw-gpr? (caddr i1))
                           (not (eq? (caddr i1) (cadr i0))))))
             (let ((rc (if (eq? (caddr i1) (cadr i0)) (cadddr i1) (caddr i1))))
               (loop r1 (cons (list 'madd (cadr i0) (caddr i0) (cadddr i0) rc) acc) #t)))
            ((and i1
                  (pair? i0) (eq? (car i0) 'mul) (= (length i0) 4)
                  (pair? i1) (eq? (car i1) 'sub) (= (length i1) 4)
                  (arm-peep-xw-gpr? (cadr i0))
                  (eq? (cadr i1) (cadr i0))
                  (eq? (cadddr i1) (cadr i0))
                  (arm-peep-xw-gpr? (caddr i1))
                  (not (eq? (caddr i1) (cadr i0))))
             (loop r1 (cons (list 'msub (cadr i0) (caddr i0) (cadddr i0) (caddr i1)) acc) #t))

            ;; 2e. Redundant extension & mask elimination
            ((and i1
                  (pair? i0) (memq (car i0) '(sxtb sxth sxtw uxtb uxth)) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) (car i0)) (= (length i1) 3)
                  (eq? (cadr i0) (cadr i1)) (eq? (caddr i1) (cadr i0)))
             (loop r1 (cons i0 acc) #t))
            ((and i1
                  (pair? i0) (eq? (car i0) 'ldrb) (= (length i0) 3)
                  (pair? i1) (= (length i1) 3)
                  (eq? (car i1) 'uxtb)
                  (arm-peep-x-w-same? (cadr i0) (cadr i1))
                  (arm-peep-x-w-same? (cadr i0) (caddr i1)))
             (loop r1 (cons i0 acc) #t))
            ((and i1
                  (pair? i0) (eq? (car i0) 'ldrb) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'and) (= (length i1) 4)
                  (arm-peep-x-w-same? (cadr i0) (cadr i1))
                  (arm-peep-x-w-same? (cadr i0) (caddr i1))
                  (equal? (arm-peep-imm-val (cadddr i1)) 255))
             (loop r1 (cons i0 acc) #t))
            ((and i1
                  (pair? i0) (eq? (car i0) 'ldrh) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'uxth) (= (length i1) 3)
                  (arm-peep-x-w-same? (cadr i0) (cadr i1))
                  (arm-peep-x-w-same? (cadr i0) (caddr i1)))
             (loop r1 (cons i0 acc) #t))
            ((and i1
                  (pair? i0) (eq? (car i0) 'ldrh) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'and) (= (length i1) 4)
                  (arm-peep-x-w-same? (cadr i0) (cadr i1))
                  (arm-peep-x-w-same? (cadr i0) (caddr i1))
                  (equal? (arm-peep-imm-val (cadddr i1)) 65535))
             (loop r1 (cons i0 acc) #t))
            ((and i1
                  (pair? i0) (memq (car i0) '(ldrsw ldrsb ldrsh)) (= (length i0) 3)
                  (pair? i1) (= (length i1) 3)
                  (eq? (car i1) (case (car i0) ((ldrsw) 'sxtw) ((ldrsb) 'sxtb) (else 'sxth)))
                  (arm-peep-x-w-same? (cadr i0) (cadr i1))
                  (arm-peep-x-w-same? (cadr i0) (caddr i1)))
             (loop r1 (cons i0 acc) #t))

            ;; 2f. adrp + add-lo12 + [xT, #0] folding
            ((and i1 (pair? r1)
                  (pair? i0) (eq? (car i0) 'adrp) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'add-lo12) (= (length i1) 4)
                  (eq? (cadr i1) (cadr i0)) (eq? (caddr i1) (cadr i0))
                  (eq? (cadddr i1) (caddr i0))
                  (let ((i2 (car r1)))
                    (and (pair? i2) (= (length i2) 3)
                         (pair? (caddr i2)) (eq? (caaddr i2) '%mem)
                         (= (length (caddr i2)) 3)
                         (eq? (cadr (caddr i2)) (cadr i0))
                         (equal? (caddr (caddr i2)) 0)
                         (or (and (memq (car i2) '(ldr ldrb ldrh ldrsw ldrsb ldrsh))
                                  (arm-peep-x-w-same? (cadr i2) (cadr i0)))
                             (and (memq (car i2) '(ldr str))
                                  (eq? (cadr i0) 'x9)
                                  (not (arm-peep-x-w-same? (cadr i2) 'x9))
                                  (arm-peep-reg-dead-after? (cdr r1) 'x9))))))
             (let ((i2 (car r1)))
               (loop (cdr r1)
                     (cons (list (car i2) (cadr i2) (list '%lo12 (cadr i0) (caddr i0)))
                           (cons i0 acc))
                     #t)))

            ;; 2g. movz + movk constant folding
            ((and i1
                  (pair? i0) (eq? (car i0) 'movz)
                  (or (= (length i0) 3) (= (length i0) 4))
                  (arm-peep-imm-zero? (caddr i0))
                  (pair? i1) (eq? (car i1) 'movk) (= (length i1) 4)
                  (eq? (cadr i1) (cadr i0)))
             (loop r1 (cons (list 'movz (cadr i1) (caddr i1) (cadddr i1)) acc) #t))
            ((and i1
                  (pair? i0) (eq? (car i0) 'movz)
                  (or (= (length i0) 3) (= (length i0) 4))
                  (pair? i1) (eq? (car i1) 'movk) (= (length i1) 4)
                  (eq? (cadr i1) (cadr i0))
                  (arm-peep-imm-zero? (caddr i1)))
             (loop r1 (cons i0 acc) #t))

            ;; 3. cmp r, #0 + b.cc eq/ne -> cbz/cbnz (forbids sp/xzr/wzr, requires NZCV dead)
            ((and i1
                  (pair? i0) (eq? (car i0) 'cmp) (= (length i0) 3)
                  (arm-peep-cbz-reg? (cadr i0))
                  (arm-peep-imm-zero? (caddr i0))
                  (pair? i1) (eq? (car i1) 'b.cc) (= (length i1) 3)
                  (memq (cadr i1) '(eq ne))
                  (arm-peep-flags-dead-after? r1))
             (let ((op (if (eq? (cadr i1) 'eq) 'cbz 'cbnz)))
               (loop r1 (cons (list op (cadr i0) (caddr i1)) acc) #t)))

            ;; 4. Fallthrough jump elimination: (b L) (%label L) -> (%label L)
            ((and i1
                  (pair? i0) (eq? (car i0) 'b) (= (length i0) 2)
                  (pair? i1) (eq? (car i1) '%label) (= (length i1) 2)
                  (eq? (cadr i0) (cadr i1)))
             (loop r0 acc #t))

            (else
             (loop r0 (cons i0 acc) changed?)))))))

(define (aarch64-peephole-insts insts)
  (let loop ((cur insts) (iter 0))
    (if (>= iter 4)
        cur
        (let* ((w (%aarch64-peephole-window-pass cur))
               (res (aarch64-peephole-pass-once w)))
          (if (or (cdr res) (not (eq? w cur)))
              (loop (car res) (+ iter 1))
              (car res))))))

(define (aarch64-peephole-decl decl)
  (let* ((tag (car decl))
         (body-cell (assq 'body (cdr decl))))
    (if (not body-cell)
        decl
        (let* ((p1 (aarch64-peephole-insts (cdr body-cell)))
               (sc (aarch64-dag-schedule-insts p1))
               (opt-body (if (eq? sc p1) p1 (aarch64-peephole-insts sc)))
               (new-fields
                (map (lambda (f)
                       (if (and (pair? f) (eq? (car f) 'body))
                           (cons 'body opt-body)
                           f))
                     (cdr decl))))
          (cons tag new-fields)))))

(define (optimize-aarch64-peephole asm-prog)
  (cons '%asm-program
        (map (lambda (clause)
               (cond
                 ((not (pair? clause)) clause)
                 ((eq? (car clause) '%asm-functions)
                  (cons '%asm-functions (map aarch64-peephole-decl (cdr clause))))
                 ((eq? (car clause) '%asm-main)
                  (aarch64-peephole-decl clause))
                 (else clause)))
             (cdr asm-prog))))

;;; -----------------------------------------------------------------------
;;; Shared Basic-Block DAG Scheduler Descriptor Hook (Issue #1301 Phase O5)
;;; Aligns L_asm_aarch64 with backend-dag-schedule-insts-with-desc
;;; (#(sem-fn latency-fn barrier?-fn mem-alias?-fn)) for future 153b_aarch64_sched.scm.
;;; -----------------------------------------------------------------------

(define *arm-sched-flags-bit* 4294967296)
(define *arm-sched-all-regs*  8589934591)

(define (%arm-sched-reg->mask r)
  (if (not (symbol? r))
      0
      (cond
        ((or (eq? r 'xzr) (eq? r 'wzr)) 0)
        ((or (eq? r 'sp) (eq? r 'wsp)) 2147483648)
        (else
         (let ((s (symbol->string r)))
           (if (< (string-length s) 2)
               0
               (let ((c0 (string-ref s 0))
                     (num (string->number (substring s 1 (string-length s)))))
                 (cond
                   ((and (or (char=? c0 #\x) (char=? c0 #\w))
                         (integer? num) (>= num 0) (<= num 30))
                    (let loop ((k num) (p 1))
                      (if (<= k 0) p (loop (- k 1) (* p 2)))))
                   (else 0)))))))))

(define (%arm-sched-opnd-regs opnd)
  (cond
    ((symbol? opnd) (%arm-sched-reg->mask opnd))
    ((pair? opnd)
     (case (car opnd)
       ((%mem)
        (bitwise-ior (%arm-sched-reg->mask (cadr opnd))
                     (if (and (pair? (cddr opnd)) (symbol? (caddr opnd)))
                         (%arm-sched-reg->mask (caddr opnd))
                         0)))
       ((%mem-lsl)
        (bitwise-ior (%arm-sched-reg->mask (cadr opnd))
                     (%arm-sched-reg->mask (caddr opnd))))
       ((%stack) 2147483648)
       ((%imm) 0)
       (else *arm-sched-all-regs*)))
    (else 0)))

(define (aarch64-sched-inst-semantics inst)
  ;; Fail-Closed L_asm_aarch64 semantics vector: #(reads writes mem-r mem-w cf-kind targets)
  (if (not (pair? inst))
      (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())
      (let ((op (car inst)))
        (case op
          ((%label %p2align %align %loc nop)
           (vector 0 0 #f #f 'seq '()))
          ((mov movz movn)
           (if (or (= (length inst) 3) (= (length inst) 4))
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((movk)
           (if (= (length inst) 4)
               (let ((dm (%arm-sched-reg->mask (cadr inst))))
                 (vector dm dm #f #f 'seq '()))
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((sxtb sxth sxtw uxtb uxth)
           (if (= (length inst) 3)
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((adrp)
           (if (= (length inst) 3)
               (vector 0 (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((add-lo12)
           (if (= (length inst) 4)
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((madd msub)
           (if (= (length inst) 5)
               (vector (bitwise-ior (%arm-sched-opnd-regs (caddr inst))
                                    (bitwise-ior (%arm-sched-opnd-regs (cadddr inst))
                                                 (%arm-sched-opnd-regs (car (cddddr inst)))))
                       (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((ldp)
           (if (and (= (length inst) 4)
                    (or (arm-peep-xw-gpr? (cadr inst)) (eq? (cadr inst) 'xzr) (eq? (cadr inst) 'wzr))
                    (or (arm-peep-xw-gpr? (caddr inst)) (eq? (caddr inst) 'xzr) (eq? (caddr inst) 'wzr))
                    (not (and (pair? (cadddr inst)) (memq (car (cadddr inst)) '(%pre %post)))))
               (vector (%arm-sched-opnd-regs (cadddr inst))
                       (bitwise-ior (%arm-sched-reg->mask (cadr inst)) (%arm-sched-reg->mask (caddr inst)))
                       #t #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((stp)
           (if (and (= (length inst) 4)
                    (or (arm-peep-xw-gpr? (cadr inst)) (eq? (cadr inst) 'xzr) (eq? (cadr inst) 'wzr))
                    (or (arm-peep-xw-gpr? (caddr inst)) (eq? (caddr inst) 'xzr) (eq? (caddr inst) 'wzr))
                    (not (and (pair? (cadddr inst)) (memq (car (cadddr inst)) '(%pre %post)))))
               (vector (bitwise-ior (%arm-sched-reg->mask (cadr inst))
                                    (bitwise-ior (%arm-sched-reg->mask (caddr inst))
                                                 (%arm-sched-opnd-regs (cadddr inst))))
                       0 #f #t 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((add sub mul and orr eor lsl lsr asr)
           (if (= (length inst) 4)
               (vector (bitwise-ior (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-opnd-regs (cadddr inst)))
                       (%arm-sched-reg->mask (cadr inst))
                       #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((adds subs)
           (if (= (length inst) 4)
               (vector (bitwise-ior (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-opnd-regs (cadddr inst)))
                       (bitwise-ior *arm-sched-flags-bit* (%arm-sched-reg->mask (cadr inst)))
                       #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((cmp)
           (if (= (length inst) 3)
               (vector (bitwise-ior (%arm-sched-opnd-regs (cadr inst)) (%arm-sched-opnd-regs (caddr inst)))
                       *arm-sched-flags-bit* #f #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((ldr ldrh ldrb ldrsb ldrsh ldrsw)
           (if (and (= (length inst) 3)
                    (or (arm-peep-xw-gpr? (cadr inst)) (eq? (cadr inst) 'xzr) (eq? (cadr inst) 'wzr))
                    (not (and (pair? (caddr inst)) (memq (car (caddr inst)) '(%pre %post)))))
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #t #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((str strh strb)
           (if (and (= (length inst) 3)
                    (or (arm-peep-xw-gpr? (cadr inst)) (eq? (cadr inst) 'xzr) (eq? (cadr inst) 'wzr))
                    (not (and (pair? (caddr inst)) (memq (car (caddr inst)) '(%pre %post)))))
               (vector (bitwise-ior (%arm-sched-reg->mask (cadr inst)) (%arm-sched-opnd-regs (caddr inst)))
                       0 #f #t 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          (else
           (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '()))))))

(define (aarch64-sched-inst-latency inst sem)
  (if (not (pair? inst))
      1
      (cond
        ((vector-ref sem 2) 4)
        ((memq (car inst) '(mul madd msub)) 3)
        (else 1))))

(define (aarch64-sched-is-barrier? inst sem)
  (or (not (pair? inst))
      (not (eq? (vector-ref sem 4) 'seq))
      (not (= (bitwise-and (vector-ref sem 1) 2147483648) 0))
      (if (memq (car inst) '(%label %p2align %align %raw-asm %inline-asm
                             %safepoint %safepoint-poll %managed-safepoint-poll
                             b b.cc bl blr br-reg cbz cbnz ret dmb casal clrex
                             ldar ldarh ldarb stlr stlrh stlrb sdiv udiv))
          #t
          #f)))

(define (aarch64-sched-mem-may-alias? inst-i sem-i inst-j sem-j i j ivec svec)
  ;; Fail-Closed: only same unmodified base with non-overlapping constant 8B offsets is disjoint.
  (let ((mi (and (pair? inst-i) (= (length inst-i) 3) (arm-peep-norm-mem (caddr inst-i))))
        (mj (and (pair? inst-j) (= (length inst-j) 3) (arm-peep-norm-mem (caddr inst-j)))))
    (if (not (and mi mj (eq? (car mi) (car mj))))
        #t
        (let* ((oi (cdr mi))
               (oj (cdr mj))
               (disjoint? (or (<= (+ oi 8) oj) (<= (+ oj 8) oi)))
               (bmask (%arm-sched-reg->mask (car mi))))
          (if (not disjoint?)
              #t
              (let chk ((k i))
                (if (> k j)
                    #f
                    (if (not (= (bitwise-and (vector-ref (vector-ref svec k) 1) bmask) 0))
                        #t
                        (chk (+ k 1))))))))))

(define (aarch64-sched-make-descriptor)
  (vector aarch64-sched-inst-semantics
          aarch64-sched-inst-latency
          aarch64-sched-is-barrier?
          aarch64-sched-mem-may-alias?))

(define (aarch64-dag-schedule-insts insts)
  (if (and (not (memq 'aarch64-dag-sched (pipeline-disabled-passes)))
           (x86-dag-sched-enabled?))
      (backend-dag-schedule-insts-with-desc insts (aarch64-sched-make-descriptor) 128 2)
      insts))

;;; -----------------------------------------------------------------------
;;; Declarative AArch64 Peephole Picopass Synthesis (Issue #1396)
;;; Excluded from slim browser Wasm builds (mk/sources.mk:405).
;;; -----------------------------------------------------------------------
(define *sym-save-153* (car *symbol-counter*))

(define-lir-picopass rule-arm64-self-mov-elim
  :target 'aarch64 :liveness-guard #t :reads '(mov) :writes '()
  :axiom-spec '(rule-arm64-self-mov-elim lir 1 () ((mov r0 r0)) ((nop)))
  (InstWindow
    (((mov ,rd ,rs) . ,rest)
     (guard (and (eq? rd rs) (or (arm-peep-x-or-xzr? rd) (eq? rd 'sp))))
     rest)))

(define-lir-picopass rule-arm64-roundtrip-mov-elim
  :target 'aarch64 :liveness-guard #t :reads '(mov) :writes '(mov)
  (InstWindow
    (((mov ,ra ,rb) (mov ,rc ,rd) . ,rest)
     (guard (and (arm-peep-x-gpr? ra) (arm-peep-x-gpr? rb) (eq? rc rb) (eq? rd ra)))
     (cons (list 'mov ra rb) rest))))

(define-lir-picopass rule-arm64-dead-mov-overwrite
  :target 'aarch64 :liveness-guard #t :reads '(mov) :writes '(mov)
  (InstWindow
    (((mov ,ra ,s1) (mov ,rb ,s2) . ,rest)
     (guard (and (arm-peep-x-gpr? ra) (eq? rb ra) (not (arm-peep-opnd-uses-reg? s2 ra))))
     (cons (list 'mov rb s2) rest))))

(define-lir-picopass rule-arm64-madd-fusion
  :target 'aarch64 :reads '(mul add) :writes '(madd)
  (InstWindow
    (((mul ,rd ,ra ,rb) (add ,rd2 ,rx ,ry) . ,rest)
     (guard (and (arm-peep-xw-gpr? rd) (eq? rd2 rd)
                 (or (and (eq? rx rd) (arm-peep-xw-gpr? ry) (not (eq? ry rd)))
                     (and (eq? ry rd) (arm-peep-xw-gpr? rx) (not (eq? rx rd))))))
     (let ((rc (if (eq? rx rd) ry rx)))
       (cons (list 'madd rd ra rb rc) rest)))))

(define-lir-picopass rule-arm64-msub-fusion
  :target 'aarch64 :reads '(mul sub) :writes '(msub)
  (InstWindow
    (((mul ,rd ,ra ,rb) (sub ,rd2 ,rc ,ry) . ,rest)
     (guard (and (arm-peep-xw-gpr? rd) (eq? rd2 rd) (eq? ry rd)
                 (arm-peep-xw-gpr? rc) (not (eq? rc rd))))
     (cons (list 'msub rd ra rb rc) rest))))

(define-lir-picopass rule-arm64-cmp-zero-cbz-fusion
  :target 'aarch64 :flags-guard #t :liveness-guard #t :reads '(cmp b.cc) :writes '(cbz cbnz)
  (InstWindow
    (((cmp ,r ,imm) (b.cc ,cc ,lbl) . ,rest)
     (guard (and (arm-peep-cbz-reg? r) (arm-peep-imm-zero? imm)
                 (memq cc '(eq ne)) (arm-peep-flags-dead-after? rest)))
     (cons (list (if (eq? cc 'eq) 'cbz 'cbnz) r lbl) rest))))

(define-lir-picopass rule-arm64-fallthrough-b-elim
  :target 'aarch64 :reads '(b %label) :writes '(%label)
  (InstWindow
    (((b ,l1) (%label ,l2) . ,rest)
     (guard (eq? l1 l2))
     (cons (list '%label l2) rest))))

(define-lir-picopass rule-arm64-movz-movk-fold
  :target 'aarch64 :reads '(movz movk) :writes '(movz)
  (InstWindow
    (((movz ,rd ,imm1 . ,sh1) (movk ,rd2 ,imm2 ,sh2) . ,rest)
     (guard (and (eq? rd rd2) (arm-peep-imm-zero? imm1) (<= (length sh1) 1)))
     (cons (list 'movz rd2 imm2 sh2) rest))
    (((movz ,rd ,imm1 . ,sh1) (movk ,rd2 ,imm2 ,sh2) . ,rest)
     (guard (and (eq? rd rd2) (arm-peep-imm-zero? imm2) (<= (length sh1) 1)))
     (cons (cons 'movz (cons rd (cons imm1 sh1))) rest))))

(define-pass %aarch64-peephole-window-pass : L_asm_aarch64 (ir) -> L_asm_aarch64 ()
  (fuse-window-rules
    rule-arm64-self-mov-elim
    rule-arm64-roundtrip-mov-elim
    rule-arm64-dead-mov-overwrite
    rule-arm64-madd-fusion
    rule-arm64-msub-fusion
    rule-arm64-cmp-zero-cbz-fusion
    rule-arm64-fallthrough-b-elim
    rule-arm64-movz-movk-fold))

(set-car! *symbol-counter* *sym-save-153*)
