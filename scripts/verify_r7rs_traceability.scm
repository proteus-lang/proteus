;;; =======================================================================
;;; R7RS Specification Traceability Verifier CLI Entrypoint
;;; (scripts/verify_r7rs_traceability.scm)
;;; Conforms to Issue #1110 and DSN-33 Architecture Specification.
;;; Supports both standalone AOT ELF (build/verify_r7rs_traceability) and
;;; interpreted execution via -l scripts/verify_r7rs_traceability_core.scm.
;;; =======================================================================

(define (%trace-cli-usage)
  (display "Usage: verify_r7rs_traceability [--root <dir>] [--help]\n"))

(define (%trace-cli-err msg)
  (display "verify_r7rs_traceability: error: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  1)

(define (verify-r7rs-traceability-main args)
  (let loop ((xs args) (root-dir "."))
    (cond
      ((null? xs)
       (if (%trace-invalid-root? root-dir)
           (%trace-cli-err "invalid --root path (empty, NUL, or '..' segment)")
           (run-r7rs-traceability-audit root-dir)))
      ((or (string=? (car xs) "--help") (string=? (car xs) "-h"))
       (%trace-cli-usage)
       0)
      ((string=? (car xs) "--root")
       (if (null? (cdr xs))
           (%trace-cli-err "missing argument for --root")
           (let ((cand (cadr xs)))
             (if (%trace-invalid-root? cand)
                 (%trace-cli-err "invalid --root path")
                 (loop (cddr xs) cand)))))
      (else
       (%trace-cli-err (string-append "unknown argument: " (car xs)))))))

(exit (verify-r7rs-traceability-main (cdr (command-line))))
