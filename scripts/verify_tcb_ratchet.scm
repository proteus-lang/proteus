;;; =======================================================================
;;; Proteus Axiom TCB Ratchet Gate: Line-Count & Forbidden-Symbol Auditor
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1347
;;; =======================================================================
;;; Self-hosting constraints:
;;;   - Zero local set!, 2-arg arithmetic only, no Gauche branches
;;; =======================================================================

(define *tcb-ratchet-total-max-lines* 1600)

(define *tcb-ratchet-targets*
  '(("src/axiom/equiv/lrat_checker.scm"   . 420)
    ("src/axiom/equiv/obs_spec.scm"       . 420)
    ("src/axiom/equiv/kernel.scm"         . 360)
    ("src/axiom/equiv/security_check.scm" . 480)))

(define *tcb-forbidden-symbols*
  '(eval system process-run process-run-parallel
    open-output-file open-input-file
    call-with-output-file call-with-input-file
    delete-file exit bv-search-solve))

(define (%tcb-find-forbidden node acc)
  (cond
    ((symbol? node)
     (if (and (memq node *tcb-forbidden-symbols*) (not (memq node acc)))
         (cons node acc)
         acc))
    ((not (pair? node)) acc)
    ((eq? (car node) 'quote) acc)
    (else
     (%tcb-find-forbidden (cdr node) (%tcb-find-forbidden (car node) acc)))))

(define (tcb-audit-forms forms file-label line-count max-lines)
  (let ((bad-syms (let loop ((fs forms) (acc '()))
                    (if (null? fs)
                        (reverse acc)
                        (loop (cdr fs) (%tcb-find-forbidden (car fs) acc))))))
    (cond
      ((pair? bad-syms)
       (list 'fail 'forbidden-tcb-symbol file-label bad-syms))
      ((> line-count max-lines)
       (list 'fail 'tcb-line-cap-exceeded file-label line-count max-lines))
      (else
       (list 'ok file-label line-count max-lines)))))

(define (%tcb-count-file-lines path)
  (let ((port (open-input-file path)))
    (let loop ((cnt 0))
      (let ((ch (read-char port)))
        (if (eof-object? ch)
            (begin
              (close-input-port port)
              cnt)
            (loop (if (char=? ch #\newline) (+ cnt 1) cnt)))))))

(define (%tcb-read-file-forms path)
  (let ((port (open-input-file path)))
    (let loop ((acc '()))
      (let ((f (read port)))
        (if (eof-object? f)
            (begin
              (close-input-port port)
              (reverse acc))
            (loop (cons f acc)))))))

(define (tcb-ratchet-verify-all)
  (let loop ((ts *tcb-ratchet-targets*) (total 0) (reports '()))
    (if (null? ts)
        (if (> total *tcb-ratchet-total-max-lines*)
            (list 'fail 'tcb-total-cap-exceeded total *tcb-ratchet-total-max-lines*)
            (list 'ok total *tcb-ratchet-total-max-lines* (reverse reports)))
        (let* ((path (caar ts))
               (cap (cdar ts))
               (lines (%tcb-count-file-lines path))
               (forms (%tcb-read-file-forms path))
               (res (tcb-audit-forms forms path lines cap)))
          (if (not (eq? (car res) 'ok))
              res
              (loop (cdr ts) (+ total lines) (cons res reports)))))))
