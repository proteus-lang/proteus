;;; =======================================================================
;;; Proteus Compiler Pass 154: Direct AArch64 ELF64 Executable/Object Emitter
;;; Conforms to DSN-33-13, DSN-33-31 & Issue #1143
;;;
;;; Combines Pass 150 (AArch64 code generation), Pass 154a (built-in pure
;;; Scheme ARMv8.1-A assembler), and Layer 2 (ELF64 EM_AARCH64 builder) to
;;; emit standalone ET_EXEC and relocatable ET_REL binaries without GNU
;;; binutils (aarch64-linux-gnu-as / ld).
;;; =======================================================================

(define (assemble-and-build-aarch64-elf lines)
  (let* ((assembled (assemble-aarch64-lines lines))
         (text-bv (car assembled))
         (rodata-bv (cadr assembled))
         (data-bv (caddr assembled))
         (bss-size (cadddr assembled))
         (entry-off (car (cddddr assembled))))
    (build-elf64-aarch64-executable text-bv rodata-bv data-bv bss-size entry-off)))

(define (emit-aarch64-elf prog gc-mode)
  (let ((lines-box (vector '())))
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0))))
      (lambda ()
        (emit-aarch64 prog gc-mode)))
    (let* ((asm-lines (reverse (vector-ref lines-box 0)))
           (elf-bv (assemble-and-build-aarch64-elf asm-lines)))
      (write-elf64-bytevector elf-bv)
      elf-bv)))

(define (build-aarch64-elf-to-file prog gc-mode out-path)
  (let ((lines-box (vector '())))
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0))))
      (lambda ()
        (emit-aarch64 prog gc-mode)))
    (let* ((asm-lines (reverse (vector-ref lines-box 0)))
           (elf-bv (assemble-and-build-aarch64-elf asm-lines)))
      (if (and (string? out-path) (> (string-length out-path) 0) (not (string=? out-path "-")))
          (begin
            (elf64-write-binary-file! out-path elf-bv)
            (if (procedure? sys-chmod)
                (sys-chmod out-path 493)))
          (write-elf64-bytevector elf-bv))
      elf-bv)))

(define (assemble-and-build-aarch64-elf-obj lines)
  (let ((assembled (native-obj-filter-elf-visibility (assemble-aarch64-relocatable lines))))
    (build-elf64-relocatable-aarch64 assembled)))

(define (build-aarch64-elf-obj prog gc-mode)
  (let ((lines-box (vector '())))
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0))))
      (lambda ()
        (emit-aarch64 prog gc-mode)))
    (assemble-and-build-aarch64-elf-obj (reverse (vector-ref lines-box 0)))))

(define (emit-aarch64-elf-obj prog gc-mode)
  (let ((elf-bv (build-aarch64-elf-obj prog gc-mode)))
    (write-elf64-bytevector elf-bv)
    elf-bv))
