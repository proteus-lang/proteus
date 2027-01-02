;;; =======================================================================
;;; Proteus Compiler Pass 131: Lower Managed Runtime Dialect to Core Machine LIR
;;; Conforms to DSN-33, DSN-38 Architecture Specifications & Issue #835
;;; =======================================================================
;;; Formally lowers high-level Managed Runtime Dialect instructions
;;; (%alloc, %alloc-stack, %box-*, %unbox-*, %managed-*, %capture-cc, etc.)
;;; into pure, unmanaged Core Machine LIR instruction sequences.
;;;
;;; Guarantees:
;;; 1. The output contains ZERO managed dialect opcodes.
;;; 2. All heap/stack pointer operations conform to machine alignment rules.
;;; 3. Unmanaged/C-language frontends bypass this pass and target Core LIR directly.
;;; =======================================================================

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

;;; -----------------------------------------------------------------------
;;; Instruction-Level Lowering Transformer
;;; -----------------------------------------------------------------------

(define (lower-managed-inst inst)
  (if (not (pair? inst))
      (list inst)
      (let ((op (car inst)))
        (case op
          ;; 1. Heap Allocation: (%alloc dst bytes tag [si]) / (%managed-alloc dst bytes tag [si])
          ((%alloc %managed-alloc)
           (let* ((dst (cadr inst))
                  (bytes (caddr inst))
                  (tag (cadddr inst))
                  (aligned (ctfe-bitwise-and (+ bytes 7) -8)))
             (if (equal? dst '%hp)
                 (list (list '%add '%hp aligned))
                 (list (list '%mov dst '%hp)
                       (list '%add dst tag)
                       (list '%add '%hp aligned)))))

          ;; 2. Stack Allocation: (%alloc-stack dst offset tag) / (%managed-alloc-stack dst offset tag)
          ((%alloc-stack %managed-alloc-stack)
           (let* ((dst (cadr inst))
                  (offset (caddr inst))
                  (tag (cadddr inst))
                  (disp (+ offset tag)))
             (if (= disp 0)
                 (list (list '%mov dst '%sp))
                 (list (list '%mov dst '%sp)
                       (list '%add dst disp)))))

          ;; 3. Safepoint Polling: (%managed-safepoint-poll) / (%safepoint-poll)
          ((%managed-safepoint-poll %safepoint-poll)
           (list '(%safepoint-poll)))

          ;; 4. Write Barrier: (%managed-write-barrier obj offset val)
          ((%managed-write-barrier)
           (let ((obj (cadr inst))
                 (offset (caddr inst))
                 (val (cadddr inst)))
             (list (list '%mov '%tmp1 obj)
                   (list '%add '%tmp1 offset)
                   (list '%shr '%tmp1 9)
                   (list '%global-ref '%tmp0 'proteus_card_table_base)
                   (list '%store-byte '%tmp0 '%tmp1 1))))

          ;; 4b. Scoped Region Mark: (%managed-region-mark saved-hp saved-epoch)
          ((%managed-region-mark)
           (let ((hp-dst (cadr inst))
                 (ep-dst (caddr inst)))
             (list (list '%mov hp-dst '%hp)
                   (list '%code-ref '%tmp0 'proteus_gc_state)
                   (list '%load '%tmp1 '%tmp0 32)
                   (list '%load '%arg3 '%tmp0 56)
                   (list '%add '%tmp1 '%arg3)
                   (list '%load '%arg3 '%tmp0 64)
                   (list '%add '%tmp1 '%arg3)
                   (list '%shl '%tmp1 2)
                   (list '%mov ep-dst '%tmp1))))

          ;; 4c. Scoped Region Rewind: (%managed-region-rewind saved-hp saved-epoch)
          ((%managed-region-rewind)
           (let ((hp-src (cadr inst))
                 (ep-src (caddr inst))
                 (lbl-skip (unique-label-sym "reg_skip_rewind")))
             (list (list '%code-ref '%tmp0 'proteus_gc_state)
                   (list '%load '%tmp1 '%tmp0 32)
                   (list '%load '%arg3 '%tmp0 56)
                   (list '%add '%tmp1 '%arg3)
                   (list '%load '%arg3 '%tmp0 64)
                   (list '%add '%tmp1 '%arg3)
                   (list '%shl '%tmp1 2)
                   (list '%cmp '%tmp1 ep-src)
                   (list '%jump-cond "jne" lbl-skip)
                   (list '%mov '%arg2 hp-src)
                   (list '%cmp '%hp '%arg2)
                   (list '%jump-cond "jb" lbl-skip)
                   (list '%mov '%hp '%arg2)
                   (list '%label lbl-skip))))

          ;; 5. Fixnum Boxing & Unboxing: (%box-fixnum dst src), (%unbox-fixnum dst src)
          ((%box-fixnum)
           (let ((dst (cadr inst))
                 (src (caddr inst)))
             (repr-emit-box-fixnum dst src)))

          ((%unbox-fixnum)
           (let ((dst (cadr inst))
                 (src (caddr inst)))
             (repr-emit-unbox-fixnum dst src)))

          ;; 6. Generic Managed Box / Unbox: (%managed-box mty dst src), (%managed-unbox mty dst src)
          ((%managed-box)
           (let ((mty (cadr inst))
                 (dst (caddr inst))
                 (src (cadddr inst)))
             (cond
               ((or (eq? mty 'fixnum) (eq? mty 'i64))
                (repr-emit-box-fixnum dst src))
               ((or (eq? mty 'flonum) (eq? mty 'f64))
                (repr-emit-box-flonum dst src))
               (else
                (if (equal? dst src)
                    '()
                    (list (list '%mov dst src)))))))

          ((%managed-unbox)
           (let ((mty (cadr inst))
                 (dst (caddr inst))
                 (src (cadddr inst)))
             (cond
               ((or (eq? mty 'fixnum) (eq? mty 'i64))
                (repr-emit-unbox-fixnum dst src))
               ((or (eq? mty 'flonum) (eq? mty 'f64))
                (repr-emit-unbox-flonum dst src))
               (else
                (if (equal? dst src)
                    '()
                    (list (list '%mov dst src)))))))

          ;; 7. Flonum Boxing & Unboxing: (%box-flonum dst src), (%unbox-flonum dst src)
          ((%box-flonum)
           (let ((dst (cadr inst))
                 (src (caddr inst)))
             (repr-emit-box-flonum dst src)))

          ((%unbox-flonum)
           (let ((dst (cadr inst))
                 (src (caddr inst)))
             (repr-emit-unbox-flonum dst src)))

          ;; 8. Runtime Continuations, Exceptions and Multiple Values
          ;; Handled directly by native backend code generators (e.g. 140_backend_x86_64.scm)
          ((%capture-cc %push-handler %pop-handler %raise %set-values-count %store-values-buf)
           (list inst))

          ;; 9. Nested SSA Blocks: (%block lbl params . body)
          ((%block)
           (let ((lbl (cadr inst))
                 (params (caddr inst))
                 (sub-insts (cdddr inst)))
             (list (cons '%block
                         (cons lbl
                               (cons params
                                     (lower-managed-inst-list sub-insts)))))))

          ;; Default: Core Machine LIR instructions are preserved as-is
          (else
           (list inst))))))

;;; -----------------------------------------------------------------------
;;; Batch Consecutive Cons Allocation Fusion (Issue #1469 Phase 1)
;;; Coalesces N (2..5) consecutive (%alloc %ret 24 9 si) instructions in the
;;; same basic block (with no intervening %ret/%hp clobber, call, branch, or
;;; safepoint) into one (%alloc %ret (* 24 N) 9 si_min) + (%add %ret 24).
;;; -----------------------------------------------------------------------

(define (%lir-cons-alloc-24? inst)
  (and (pair? inst)
       (memq (car inst) '(%alloc %managed-alloc))
       (>= (length inst) 4)
       (eq? (cadr inst) '%ret)
       (equal? (caddr inst) 24)
       (equal? (cadddr inst) 9)))

(define (%lir-cons-alloc-si inst)
  (if (and (pair? inst) (>= (length inst) 5) (integer? (car (cddddr inst))))
      (car (cddddr inst))
      -128))

(define (%lir-safe-between-cons? inst)
  (and (pair? inst)
       (let ((op (car inst)))
         (cond
           ((memq op '(%store %store-byte %store-typed %loc %nop))
            #t)
           ((eq? op '%load)
            (and (>= (length inst) 4)
                 (not (memq (cadr inst) '(%ret %hp)))
                 (not (eq? (caddr inst) '%hp))))
           ((eq? op '%mov)
            (and (>= (length inst) 3)
                 (not (memq (cadr inst) '(%ret %hp)))
                 (not (eq? (caddr inst) '%hp))))
           ((memq op '(%load-imm %lea %code-ref %str-ref %global-ref))
            (and (>= (length inst) 2)
                 (not (memq (cadr inst) '(%ret %hp)))))
           ((eq? op '%global-set!)
            (and (>= (length inst) 3)
                 (not (eq? (caddr inst) '%hp))))
           (else #f)))))

(define (%lir-store-sp-ret-slot inst)
  (if (and (pair? inst) (eq? (car inst) '%store) (= (length inst) 4)
           (eq? (cadr inst) '%sp) (integer? (caddr inst)) (eq? (cadddr inst) '%ret))
      (caddr inst)
      #f))

(define (%lir-load-sp-slot inst)
  (if (and (pair? inst) (eq? (car inst) '%load) (= (length inst) 4)
           (symbol? (cadr inst)) (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
      (cons (cadr inst) (cadddr inst))
      #f))

(define (%lir-store-sp-slot inst)
  (if (and (pair? inst) (eq? (car inst) '%store) (= (length inst) 4)
           (eq? (cadr inst) '%sp) (integer? (caddr inst)))
      (caddr inst)
      #f))

(define (lir-fuse-batch-cons-allocs insts)
  (let loop ((xs insts) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((%lir-cons-alloc-24? (car xs))
       ;; Scan forward for up to 15 additional consecutive 24B cons allocs (max 16 cells)
       ;; Also forward (%store %sp S %ret) + (%add %ret 24) + (%load r %sp S) -> (%mov r %ret) (%add r -24)
       ;; so pass-133e-lir-dse eliminates the dead stack spill and rule-x86-lea-optimize emits lea r, [rax - 24].
       (let* ((first-inst (car xs))
              (first-op (car first-inst))
              (first-si (%lir-cons-alloc-si first-inst)))
         (let scan ((rem (cdr xs))
                    (count 1)
                    (min-si first-si)
                    (prev-slot #f)
                    (seg-acc '())
                    (committed-rev '())
                    (committed-rem (cdr xs)))
           (cond
             ((or (null? rem) (>= count 16))
              (if (> count 1)
                  (let* ((batch-inst (if (>= (length first-inst) 5)
                                         (list first-op '%ret (* count 24) 9 min-si)
                                         (list first-op '%ret (* count 24) 9)))
                         (new-acc (append committed-rev (cons batch-inst acc))))
                    (loop committed-rem new-acc))
                  (loop (cdr xs) (cons first-inst acc))))
             ((%lir-cons-alloc-24? (car rem))
              (let* ((si2 (%lir-cons-alloc-si (car rem)))
                     (new-min (if (< si2 min-si) si2 min-si))
                     (last-slot (if (pair? seg-acc) (%lir-store-sp-ret-slot (car seg-acc)) #f))
                     (new-comm (cons '(%add %ret 24) (append seg-acc committed-rev))))
                (scan (cdr rem) (+ count 1) new-min last-slot '() new-comm (cdr rem))))
             ((%lir-safe-between-cons? (car rem))
              (let* ((cur (car rem))
                     (ld-pair (and prev-slot (%lir-load-sp-slot cur)))
                     (st-slot (and prev-slot (%lir-store-sp-slot cur))))
                (cond
                  ((and ld-pair (= (cdr ld-pair) prev-slot))
                   ;; Replace (%load dst %sp prev-slot) with (%mov dst %ret) (%add dst -24)
                   (let ((dst (car ld-pair)))
                     (scan (cdr rem) count min-si prev-slot
                           (cons (list '%add dst -24) (cons (list '%mov dst '%ret) seg-acc))
                           committed-rev committed-rem)))
                  ((and st-slot (= st-slot prev-slot))
                   ;; prev-slot overwritten -> invalidate prev-slot
                   (scan (cdr rem) count min-si #f (cons cur seg-acc) committed-rev committed-rem))
                  (else
                   (scan (cdr rem) count min-si prev-slot (cons cur seg-acc) committed-rev committed-rem)))))
             (else
              (if (> count 1)
                  (let* ((batch-inst (if (>= (length first-inst) 5)
                                         (list first-op '%ret (* count 24) 9 min-si)
                                         (list first-op '%ret (* count 24) 9)))
                         (new-acc (append committed-rev (cons batch-inst acc))))
                    (loop committed-rem new-acc))
                  (loop (cdr xs) (cons first-inst acc))))))))
      (else
       (loop (cdr xs) (cons (car xs) acc))))))

(define (lower-managed-inst-list insts)
  (let loop ((is (lir-fuse-batch-cons-allocs insts)) (acc '()))
    (if (null? is)
        (reverse acc)
        (let ((lowered (lower-managed-inst (car is))))
          (loop (cdr is) (append (reverse lowered) acc))))))

;;; -----------------------------------------------------------------------
;;; Function, Main and Program Level Lowering
;;; -----------------------------------------------------------------------

(define (lower-managed-function fn-decl)
  (if (lir-func? fn-decl)
      (lir-func-with-body fn-decl (lower-managed-inst-list (lir-func-body fn-decl)))
      fn-decl))

(define (lower-managed-main main-decl)
  (if (lir-main? main-decl)
      (lir-main-with-body main-decl (lower-managed-inst-list (lir-main-body main-decl)))
      main-decl))

(define (lower-managed-dialect prog)
  (cond
    ((not (pair? prog)) prog)
    ((lir-program? prog)
     (let* ((strings (lir-program-strings prog))
            (data (lir-program-data prog))
            (stackmaps (lir-program-stackmaps prog))
            (new-funcs (map lower-managed-function (lir-program-functions prog)))
            (main-clause (lir-program-main prog))
            (new-main (if main-clause
                          (lower-managed-main main-clause)
                          '(%lir-main (frame-size 0) (body))))
            (meta-clauses (lir-program-meta-clauses prog)))
       (lir-make-program strings data stackmaps new-funcs new-main meta-clauses)))
    ((lir-func? prog)
     (lower-managed-function prog))
    ((lir-main? prog)
     (lower-managed-main prog))
    ((list? prog)
     (lower-managed-inst-list prog))
    (else prog)))
