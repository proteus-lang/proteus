;;; =======================================================================
;;; Proteus Compiler Pass 140: Native x86-64 Backend Driver
;;; Modularized top-level entrypoint (Issue #968) coordinating:
;;;   140a_x86_isel.scm, 140c_x86_layout.scm, 140d_x86_emit.scm,
;;;   140e_x86_runtime_stubs.scm.
;;; =======================================================================
;;; -----------------------------------------------------------------------
;;; Pass 140 Entrypoint: Pipeline from LIR to Optimized x86 Assembly
;;; -----------------------------------------------------------------------

(define (compile-x86-64-ir prog gc-mode)
  (set-car! *backend-gc-mode* gc-mode)
  (set-car! *alloc-counter* 0)
  (let* ((mach-prog (lir-lower-abstract-regs-to-x86 prog))
         (asm-ast (select-instructions-x86 mach-prog))
         (asm-opt (if (memq 'x86-peephole (pipeline-disabled-passes))
                      asm-ast
                      (optimize-x86-peephole asm-ast))))
    (if (or (pipeline-print-after-all?)
            (eq? (pipeline-dump-ir) 'x86-peephole)
            (eq? (pipeline-dump-ir) 'x86-post-peephole)
            (eq? (pipeline-dump-ir) 'all))
        (dump-pass-ir (if (eq? (pipeline-dump-ir) 'x86-post-peephole)
                          'x86-post-peephole
                          'x86-peephole)
                      'output
                      asm-opt))
    asm-opt))

(define (emit-x86-64 prog gc-mode)
  (let ((asm-opt (compile-x86-64-ir prog gc-mode))
        (dce-ok? (and (backend-dce-output?)
                      (not (pf-has-asm? (backend-analyze-program-facts prog))))))
    (backend-with-dce-asm-active dce-ok?
      (lambda () (emit-x86-asm-program asm-opt gc-mode)))
    asm-opt))

(define (emit-x86-64-streaming prog gc-mode)
  (if (or (eq? gc-mode 'c-tu)
          (not (memq 'x86-peephole (pipeline-disabled-passes))))
      (emit-x86-64 prog gc-mode)
      (begin
        (set-car! *backend-gc-mode* gc-mode)
        (set-car! *alloc-counter* 0)
        (reset-x86-switch-tables!)
        (set-car! *x86-cold-asm-insts* #f)
        (set-car! *x86-c-tu-hoist-frame* 0)
        (set-car! *x86-c-tu-push-bytes* 0)
        (set-car! *x86-c-tu-push-regs* '())
        (set-car! *x86-c-tu-delta-calls* '())
        (set-car! *x86-c-tu-call-ordinal* 0)
        (set-car! *x86-c-tu-has-alloca* #f)
        (set-car! *c-tu-weak-fns* '())
        (set-car! *c-tu-weak-data* '())
        (set-car! *c-tu-globals* '())
        (let* ((stackmaps-clause (assq 'stackmaps (cdr prog)))
               (safepoints (if stackmaps-clause (cadr stackmaps-clause) '()))
               (funcs-clause (assq '%lir-functions (cdr prog)))
               (lir-funcs (if funcs-clause (cdr funcs-clause) '()))
               (main-clause (assq '%lir-main (cdr prog))))
          (emit-x86-asm-program-prologue gc-mode)
          (let* ((mach-main (%lir-lower-fn-abstract-to-x86 main-clause))
                 (asm-main (select-instructions-main mach-main))
                 (main-body (cdr (assq 'body (cdr asm-main)))))
            (for-each emit-x86-asm-inst main-body))
          (for-each
            (lambda (lir-fn)
              (let* ((mach-fn (%lir-lower-fn-abstract-to-x86 lir-fn))
                     (asm-fn (select-instructions-function mach-fn)))
                (emit-x86-asm-function asm-fn)))
            lir-funcs)
          (emit-x86-asm-program-epilogue lir-funcs safepoints gc-mode)
          #t))))

(define (emit-x86-64-profiled prog gc-mode)
  (set-car! *backend-gc-mode* gc-mode)
  (set-car! *alloc-counter* 0)
  (let* ((mach-prog (lir-lower-abstract-regs-to-x86 prog))
         (t0 (current-time-monotonic-us))
         (asm-ast (select-instructions-x86 mach-prog))
         (t1 (current-time-monotonic-us))
         (asm-opt (if (memq 'x86-peephole (pipeline-disabled-passes))
                      asm-ast
                      (optimize-x86-peephole asm-ast)))
         (t2 (current-time-monotonic-us)))
    (if (or (pipeline-print-after-all?)
            (eq? (pipeline-dump-ir) 'x86-peephole)
            (eq? (pipeline-dump-ir) 'x86-post-peephole)
            (eq? (pipeline-dump-ir) 'all))
        (dump-pass-ir (if (eq? (pipeline-dump-ir) 'x86-post-peephole)
                          'x86-post-peephole
                          'x86-peephole)
                      'output
                      asm-opt))
    (let ((dce-ok? (and (backend-dce-output?)
                        (not (pf-has-asm? (backend-analyze-program-facts prog))))))
      (backend-with-dce-asm-active dce-ok?
        (lambda () (emit-x86-asm-program asm-opt gc-mode))))
    (let* ((t3 (current-time-monotonic-us))
           (d-isel (- t1 t0))
           (d-peep (- t2 t1))
           (d-emit (- t3 t2)))
      (list asm-opt
            (if (< d-isel 0) 0 d-isel)
            (if (< d-peep 0) 0 d-peep)
            (if (< d-emit 0) 0 d-emit)))))
