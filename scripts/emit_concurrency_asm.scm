;;; =======================================================================
;;; Proteus Standalone AOT Generator: emit_concurrency_asm
;;; Issue #1416 — Emits Synapse concurrency runtime assembly from pure Scheme
;;;
;;; Usage: build/emit_concurrency_asm <module> <output.s>
;;;   <module>: futex | thread | io_uring | context | context_aarch64
;;;
;;; Security:
;;;   - CWE-20: strict allowlist for <module>
;;;   - CWE-22: rejects empty paths, NUL bytes, and '..' traversal segments
;;;   - CWE-755: fail-closed with non-zero exit code on any error
;;; =======================================================================

(define (%eca-err! msg)
  (let ((errp (current-error-port)))
    (display "emit_concurrency_asm: error: " errp)
    (display msg errp)
    (newline errp)
    (exit 1)))

(define (%eca-safe-out-path? p)
  (and (string? p)
       (let ((len (string-length p)))
         (and (> len 0)
              (let loop ((i 0))
                (if (>= i len)
                    #t
                    (let ((ch (string-ref p i)))
                      (cond
                        ((= (char->integer ch) 0) #f)
                        ((and (char=? ch #\.)
                              (< (+ i 1) len)
                              (char=? (string-ref p (+ i 1)) #\.))
                         #f)
                        (else (loop (+ i 1)))))))))))

(define (emit-concurrency-asm-main args)
  (if (or (null? args) (null? (cdr args)) (not (null? (cddr args))))
      (%eca-err! "Usage: emit_concurrency_asm <futex|thread|io_uring|context|context_aarch64> <output.s>"))
  (let ((mod (car args))
        (out-path (cadr args)))
    (if (not (%eca-safe-out-path? out-path))
        (%eca-err! (string-append "unsafe output path (CWE-22): " out-path)))
    (let ((buf (make-asm-buf)))
      (cond
        ((string=? mod "futex")           (emit-futex-asm! buf))
        ((string=? mod "thread")          (emit-thread-asm! buf))
        ((string=? mod "io_uring")        (emit-io-uring-asm! buf))
        ((string=? mod "context")         (emit-context-asm! buf))
        ((string=? mod "context_aarch64") (emit-context-aarch64-asm! buf))
        (else
         (%eca-err! (string-append "unknown module (CWE-20): " mod))))
      (if (file-exists? out-path)
          (delete-file out-path))
      (let ((port (open-output-file out-path)))
        (asm-write-buf! buf port)
        (close-output-port port))
      0)))

(exit (emit-concurrency-asm-main (cdr (command-line))))
