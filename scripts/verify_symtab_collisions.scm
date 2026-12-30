;;; =======================================================================
;;; Proteus Symbol Hash Collision & Canonical 47-Bit Audit CLI
;;; (scripts/verify_symtab_collisions.scm)
;;; Conforms to Issue #1302 and Issue #1413.
;;; =======================================================================

(define (vsc-main args)
  (let loop ((xs args) (self-test? #f) (no-canon? #f) (allow-missing? #f) (rev-paths '()))
    (if (null? xs)
        (let ((paths (reverse rev-paths)))
          (let ((rc (if self-test? (vsc-run-self-test) 0)))
            (cond
              ((not (= rc 0)) rc)
              ((and (null? paths) self-test?) 0)
              ((null? paths)
               (display "Error: specify at least one ELF file or --self-test\n" (current-error-port))
               1)
              (else (vsc-audit-paths paths (not no-canon?) allow-missing?)))))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (display "Usage: verify_symtab_collisions [--self-test] [--no-canonical] [--allow-missing] <elf...>\n")
             0)
            ((string=? a "--self-test") (loop (cdr xs) #t no-canon? allow-missing? rev-paths))
            ((string=? a "--no-canonical") (loop (cdr xs) self-test? #t allow-missing? rev-paths))
            ((string=? a "--allow-missing") (loop (cdr xs) self-test? no-canon? #t rev-paths))
            ((and (> (string-length a) 0) (char=? (string-ref a 0) #\-))
             (display "Unknown option: " (current-error-port))
             (display a (current-error-port))
             (newline (current-error-port))
             1)
            (else (loop (cdr xs) self-test? no-canon? allow-missing? (cons a rev-paths))))))))

(exit (vsc-main (cdr (command-line))))
