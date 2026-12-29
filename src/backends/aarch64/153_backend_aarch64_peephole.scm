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

(define (arm-peep-imm-zero? opnd)
  (or (and (integer? opnd) (= opnd 0))
      (and (pair? opnd) (eq? (car opnd) '%imm) (= (length opnd) 2) (integer? (cadr opnd)) (= (cadr opnd) 0))))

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

            ;; 2a. Adjacent str -> stp pairing (same base, +8B contiguous, aligned [-512,504], non-sp)
            ((and i1
                  (pair? i0) (eq? (car i0) 'str) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'str) (= (length i1) 3)
                  (arm-peep-x-or-xzr? (cadr i0))
                  (arm-peep-x-or-xzr? (cadr i1))
                  (let ((m0 (arm-peep-norm-mem (caddr i0)))
                        (m1 (arm-peep-norm-mem (caddr i1))))
                    (and m0 m1
                         (eq? (car m0) (car m1))
                         (or (and (= (cdr m1) (+ (cdr m0) 8))
                                  (arm-peep-stp-offset-ok? (cdr m0)))
                             (and (= (cdr m0) (+ (cdr m1) 8))
                                  (arm-peep-stp-offset-ok? (cdr m1)))))))
             (let* ((m0 (arm-peep-norm-mem (caddr i0)))
                    (m1 (arm-peep-norm-mem (caddr i1)))
                    (base (car m0))
                    (stp-inst (if (< (cdr m0) (cdr m1))
                                  (list 'stp (cadr i0) (cadr i1) (list '%mem base (cdr m0)))
                                  (list 'stp (cadr i1) (cadr i0) (list '%mem base (cdr m1))))))
               (loop r1 (cons stp-inst acc) #t)))

            ;; 2b. Adjacent ldr -> ldp pairing (forbids Rt==Rt2, Rt==base, sp, xzr)
            ((and i1
                  (pair? i0) (eq? (car i0) 'ldr) (= (length i0) 3)
                  (pair? i1) (eq? (car i1) 'ldr) (= (length i1) 3)
                  (arm-peep-x-gpr? (cadr i0))
                  (arm-peep-x-gpr? (cadr i1))
                  (not (eq? (cadr i0) (cadr i1)))
                  (let ((m0 (arm-peep-norm-mem (caddr i0)))
                        (m1 (arm-peep-norm-mem (caddr i1))))
                    (and m0 m1
                         (eq? (car m0) (car m1))
                         (not (eq? (cadr i0) (car m0)))
                         (or (and (= (cdr m1) (+ (cdr m0) 8))
                                  (arm-peep-stp-offset-ok? (cdr m0)))
                             (and (= (cdr m0) (+ (cdr m1) 8))
                                  (arm-peep-stp-offset-ok? (cdr m1)))))))
             (let* ((m0 (arm-peep-norm-mem (caddr i0)))
                    (m1 (arm-peep-norm-mem (caddr i1)))
                    (base (car m0))
                    (ldp-inst (if (< (cdr m0) (cdr m1))
                                  (list 'ldp (cadr i0) (cadr i1) (list '%mem base (cdr m0)))
                                  (list 'ldp (cadr i1) (cadr i0) (list '%mem base (cdr m1))))))
               (loop r1 (cons ldp-inst acc) #t)))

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
        (let ((res (aarch64-peephole-pass-once cur)))
          (if (cdr res)
              (loop (car res) (+ iter 1))
              (car res))))))

(define (aarch64-peephole-decl decl)
  (let* ((tag (car decl))
         (body-cell (assq 'body (cdr decl))))
    (if (not body-cell)
        decl
        (let* ((opt-body (aarch64-peephole-insts (cdr body-cell)))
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
       ((%mem) (%arm-sched-reg->mask (cadr opnd)))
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
          ((mov)
           (if (= (length inst) 3)
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #f #f 'seq '())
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
           (if (= (length inst) 3)
               (vector (%arm-sched-opnd-regs (caddr inst)) (%arm-sched-reg->mask (cadr inst)) #t #f 'seq '())
               (vector *arm-sched-all-regs* *arm-sched-all-regs* #t #t 'unknown-cf '())))
          ((str strh strb)
           (if (= (length inst) 3)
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
        ((eq? (car inst) 'mul) 3)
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
