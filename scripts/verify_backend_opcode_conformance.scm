;;; =======================================================================
;;; Backend LIR Opcode Conformance Verifier CLI
;;; (scripts/verify_backend_opcode_conformance.scm)
;;; Conforms to Issue #1272 and Issue #1413.
;;; =======================================================================

(define (vboc-main args)
  (let loop ((xs args) (self-test? #f))
    (if (null? xs)
        (if self-test? (vboc-run-self-test) (vboc-run-conformance))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (display "Usage: verify_backend_opcode_conformance [--self-test]\n")
             0)
            ((string=? a "--self-test") (loop (cdr xs) #t))
            (else
             (display "Unknown option: " (current-error-port))
             (display a (current-error-port))
             (newline (current-error-port))
             1))))))

(exit (vboc-main (cdr (command-line))))
