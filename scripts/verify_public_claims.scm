;;; =======================================================================
;;; Proteus Public Claims & VERIFIED_MANIFEST.md Verifier CLI
;;; (scripts/verify_public_claims.scm)
;;; Conforms to Issue #1413.
;;; =======================================================================

(define (%vpc-cli-fail! msg)
  (let ((errp (current-error-port)))
    (display msg errp)
    (newline errp)
    (exit 1)))

(define (verify-public-claims-main args)
  (let loop ((xs args) (mode 'check))
    (if (null? xs)
        (if (eq? mode 'sync) (vpc-sync-all) (vpc-check-all))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (display "Usage: verify_public_claims [--check|--sync]\n")
             0)
            ((string=? a "--check") (loop (cdr xs) 'check))
            ((string=? a "--sync") (loop (cdr xs) 'sync))
            (else (%vpc-cli-fail! (string-append "Unknown option: " a))))))))

(exit (verify-public-claims-main (cdr (command-line))))
