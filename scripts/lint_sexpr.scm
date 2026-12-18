;;; =======================================================================
;;; Proteus S-Expression Linter CLI Entrypoint (scripts/lint_sexpr.scm)
;;; Conforms to Issue #1109 and DSN-33 Architecture Specification.
;;; Supports both standalone AOT ELF (build/lint_sexpr) and interpreted
;;; execution via -l scripts/lint_sexpr_core.scm scripts/lint_sexpr.scm.
;;; =======================================================================

(define (%lint-cli-has-flag? args target1 target2)
  (let loop ((xs args))
    (cond
      ((null? xs) #f)
      ((or (string=? (car xs) target1) (string=? (car xs) target2)) #t)
      (else (loop (cdr xs))))))

(define (%lint-cli-print-errors errs)
  (let ((errp (current-error-port)))
    (let loop ((xs errs))
      (if (pair? xs)
          (begin
            (display (format-lint-error (car xs)) errp)
            (newline errp)
            (loop (cdr xs)))))))

(define (lint-sexpr-main args)
  (if (or (null? args) (%lint-cli-has-flag? args "--help" "-h"))
      (begin
        (display "Usage: lint_sexpr [--quiet] <file1.scm> [file2.scm ...]\n")
        0)
      (let loop ((rest args) (quiet? #f) (rev-files '()))
        (if (pair? rest)
            (let ((a (car rest)))
              (if (or (string=? a "--quiet") (string=? a "-q"))
                  (loop (cdr rest) #t rev-files)
                  (loop (cdr rest) quiet? (cons a rev-files))))
            (let ((files (reverse rev-files)))
              (let fload ((fs files) (file-count 0) (rev-errs '()))
                (if (null? fs)
                    (let ((all-errs (reverse rev-errs)))
                      (if (pair? all-errs)
                          (begin
                            (%lint-cli-print-errors all-errs)
                            (if (not quiet?)
                                (let ((errp (current-error-port)))
                                  (display "\n[FAIL] S-expression parenthesis linter detected " errp)
                                  (display (length all-errs) errp)
                                  (display " error(s) across " errp)
                                  (display file-count errp)
                                  (display " file(s).\n" errp)))
                            1)
                          (begin
                            (if (not quiet?)
                                (begin
                                  (display "[PASS] S-expression parenthesis check passed for ")
                                  (display file-count)
                                  (display " file(s) (all balanced).\n")))
                            0)))
                    (let ((fpath (car fs)))
                      (cond
                        ((%lint-string-has-nul? fpath)
                         (fload (cdr fs) file-count
                                (cons (make-lint-error fpath 1 1 "invalid file path (contains NUL byte)" "")
                                      rev-errs)))
                        ((not (file-exists? fpath))
                         (fload (cdr fs) file-count
                                (cons (make-lint-error fpath 1 1 "file not found" "")
                                      rev-errs)))
                        (else
                         (let ((errs (lint-file fpath)))
                           (fload (cdr fs) (+ file-count 1)
                                  (let prepend ((es errs) (acc rev-errs))
                                    (if (null? es)
                                        acc
                                        (prepend (cdr es) (cons (car es) acc))))))))))))))))

(exit (lint-sexpr-main (cdr (command-line))))
