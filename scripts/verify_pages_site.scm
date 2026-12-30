;;; =======================================================================
;;; Proteus GitHub Pages Static Security & Asset Integrity Verifier CLI
;;; (scripts/verify_pages_site.scm)
;;; Conforms to Issue #1239, Issue #1267, and Issue #1413.
;;; =======================================================================

(define (%vps-cli-fail! msg)
  (let ((errp (current-error-port)))
    (display msg errp)
    (newline errp)
    (exit 1)))

(define (verify-pages-site-main raw-args)
  (let loop ((xs raw-args) (site-arg #f))
    (if (null? xs)
        (let* ((default-root (%vps-make-abs "site"))
               (site-root (if site-arg (%vps-make-abs site-arg) default-root))
               (is-default? (and site-root default-root (string=? site-root default-root))))
          (if (not site-root)
              (%vps-cli-fail! "Pages static verification FAILED:\n  - invalid --site-dir path"))
          (let* ((res (vps-verify-all site-root is-default?))
                 (errs (car res))
                 (html-cnt (cadr res))
                 (js-cnt (caddr res)))
            (if (pair? errs)
                (let ((errp (current-error-port)))
                  (display "Pages static verification FAILED:\n" errp)
                  (for-each (lambda (e) (display "  - " errp) (display e errp) (newline errp)) errs)
                  1)
                (begin
                  (display "Pages static verification PASSED (")
                  (display html-cnt) (display " HTML files, ")
                  (display js-cnt) (display " JS files, ")
                  (display (length *vps-required-files*))
                  (display " required assets, playground manifest verified).\n")
                  0))))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (display "Usage: verify_pages_site [--site-dir DIR]\n")
             0)
            ((string=? a "--site-dir")
             (if (null? (cdr xs)) (%vps-cli-fail! "--site-dir requires a value"))
             (loop (cddr xs) (cadr xs)))
            (else (%vps-cli-fail! (string-append "Unknown option: " a))))))))

(exit (verify-pages-site-main (cdr (command-line))))
