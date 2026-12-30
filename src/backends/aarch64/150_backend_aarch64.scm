;;; =======================================================================
;;; Proteus Compiler Pass 150: Native AArch64 Backend Orchestrator
;;; Conforms to DSN-33-13 §5.5, DSN-33-31 & Issue #1275 (Backend Phase B3)
;;;
;;; Structured L_asm_aarch64 pipeline coordinating:
;;;   - 150a_aarch64_isel.scm          : LIR -> L_asm_aarch64 AST
;;;   - 153_backend_aarch64_peephole.scm : L_asm_aarch64 peephole optimizer
;;;   - 150b_aarch64_emit.scm          : L_asm_aarch64 -> GNU AArch64 GAS
;;;   - 150c_aarch64_runtime_stubs.scm : Freestanding runtime stubs & BSS
;;; =======================================================================

(define (compile-aarch64-ir prog gc-mode)
  (let ((prev-c-tu (car *arm-c-tu-mode*))
        (prev-alloca (car *arm-c-tu-has-alloca*))
        (prev-weak-fns (car *arm-weak-fns*))
        (prev-weak-data (car *arm-weak-data*))
        (prev-fs (car *arm-current-frame-size*)))
    (guard (ex (else
                (set-car! *arm-c-tu-mode* prev-c-tu)
                (set-car! *arm-c-tu-has-alloca* prev-alloca)
                (set-car! *arm-weak-fns* prev-weak-fns)
                (set-car! *arm-weak-data* prev-weak-data)
                (set-car! *arm-current-frame-size* prev-fs)
                (raise ex)))
      (set-car! *arm-c-tu-mode* (eq? gc-mode 'c-tu))
      (set-car! *arm-c-tu-has-alloca* #f)
      (reset-arm-switch-tables!)
      (let* ((asm-ast (select-instructions-aarch64 prog))
             (asm-opt (if (memq 'aarch64-peephole (pipeline-disabled-passes))
                          asm-ast
                          (optimize-aarch64-peephole asm-ast))))
        (if (or (pipeline-print-after-all?)
                (eq? (pipeline-dump-ir) 'aarch64-peephole)
                (eq? (pipeline-dump-ir) 'all))
            (dump-pass-ir 'aarch64-peephole 'output asm-opt))
        (set-car! *arm-c-tu-mode* prev-c-tu)
        (set-car! *arm-c-tu-has-alloca* prev-alloca)
        (set-car! *arm-weak-fns* prev-weak-fns)
        (set-car! *arm-weak-data* prev-weak-data)
        (set-car! *arm-current-frame-size* prev-fs)
        asm-opt))))

(define (emit-aarch64 prog gc-mode)
  (let ((prev-c-tu (car *arm-c-tu-mode*))
        (prev-alloca (car *arm-c-tu-has-alloca*))
        (prev-weak-fns (car *arm-weak-fns*))
        (prev-weak-data (car *arm-weak-data*))
        (prev-fs (car *arm-current-frame-size*)))
    (guard (ex (else
                (set-car! *arm-c-tu-mode* prev-c-tu)
                (set-car! *arm-c-tu-has-alloca* prev-alloca)
                (set-car! *arm-weak-fns* prev-weak-fns)
                (set-car! *arm-weak-data* prev-weak-data)
                (set-car! *arm-current-frame-size* prev-fs)
                (raise ex)))
      (let ((asm-opt (compile-aarch64-ir prog gc-mode))
            (dce-ok? (and (backend-dce-output?)
                          (not (pf-has-asm? (backend-analyze-program-facts prog))))))
        (backend-with-dce-asm-active dce-ok?
          (lambda () (emit-aarch64-asm-program asm-opt gc-mode)))
        (set-car! *arm-c-tu-mode* prev-c-tu)
        (set-car! *arm-c-tu-has-alloca* prev-alloca)
        (set-car! *arm-weak-fns* prev-weak-fns)
        (set-car! *arm-weak-data* prev-weak-data)
        (set-car! *arm-current-frame-size* prev-fs)
        asm-opt))))
