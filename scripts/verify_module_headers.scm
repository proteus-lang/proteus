;;; =======================================================================
;;; Proteus Static Module Header Export Checker CLI Entrypoint
;;; (scripts/verify_module_headers.scm)
;;; Conforms to Issue #1310 and DSN-33 Architecture Specification.
;;; Supports both standalone AOT ELF (build/verify_module_headers) and
;;; interpreted execution via -l scripts/verify_module_headers_core.scm.
;;; =======================================================================

(define (%vmh-cli-has-flag? args f1 f2)
  (let loop ((xs args))
    (cond
      ((null? xs) #f)
      ((or (string=? (car xs) f1) (string=? (car xs) f2)) #t)
      (else (loop (cdr xs))))))

(define (%vmh-cli-print-errors errs)
  (let ((errp (current-error-port)))
    (let loop ((xs errs))
      (if (pair? xs)
          (begin
            (display (vmh-format-error (car xs)) errp)
            (newline errp)
            (loop (cdr xs)))))))

(define (verify-module-headers-main args)
  (if (or (null? args) (%vmh-cli-has-flag? args "--help" "-h"))
      (begin
        (display "Usage: verify_module_headers [--quiet] <manifest.scm>\n")
        0)
      (let loop ((rest args) (quiet? #f) (manifest-path #f))
        (cond
          ((pair? rest)
           (let ((a (car rest)))
             (if (or (string=? a "--quiet") (string=? a "-q"))
                 (loop (cdr rest) #t manifest-path)
                 (if manifest-path
                     (begin
                       (display "error[SAST-SELFHOST-007-EXPORT]: expected exactly one manifest path [CWE-710]\n"
                                (current-error-port))
                       1)
                     (loop (cdr rest) quiet? a)))))
          ((not manifest-path)
           (display "error[SAST-SELFHOST-007-EXPORT]: missing manifest path [CWE-710]\n"
                    (current-error-port))
           1)
          (else
           (let ((errs (vmh-verify-manifest-file manifest-path)))
             (if (pair? errs)
                 (begin
                   (%vmh-cli-print-errors errs)
                   (if (not quiet?)
                       (let ((errp (current-error-port)))
                         (display "\n[FAIL] Module header verification detected " errp)
                         (display (length errs) errp)
                         (display " error(s).\n" errp)))
                   1)
                 (begin
                   (if (not quiet?)
                       (display "[PASS] Module header verification passed (0 errors).\n"))
                   0))))))))

(exit (verify-module-headers-main (cdr (command-line))))
