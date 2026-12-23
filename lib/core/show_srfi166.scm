;;; =======================================================================
;;; Proteus Standard Library: SRFI 166 (Monadic Formatting Extensions)
;;; Path: lib/core/show_srfi166.scm
;;; Builds on SRFI 159 (lib/core/show*.scm) as SSOT.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Shared-Structure & Case Formatting Combinators

(define (written-shared obj)
  (displayed
    (let ((p (open-output-string)))
      (write-shared obj p)
      (get-output-string p))))

(define (pretty-shared obj)
  (pretty obj))

(define (upcase . fmts)
  (call-with-output
    (each-in-list fmts)
    (lambda (s) (displayed (string-upcase s)))))

(define (downcase . fmts)
  (call-with-output
    (each-in-list fmts)
    (lambda (s) (displayed (string-downcase s)))))

;; §2 ANSI Style & True-Color Combinators

(define (as-italic . fmts)
  (each (displayed "\x1b;[3m")
        (each-in-list fmts)
        (displayed "\x1b;[0m")))

(define (as-true-color r g b . fmts)
  (each (displayed (string-append "\x1b;[38;2;"
                                  (number->string r)
                                  ";"
                                  (number->string g)
                                  ";"
                                  (number->string b)
                                  "m"))
        (each-in-list fmts)
        (displayed "\x1b;[0m")))

;; §3 State Variable Helpers

(define (make-state-variable name default immutable?)
  (list 'srfi166-state-var name default immutable?))

(define (state-variable? x)
  (and (pair? x) (eq? (car x) 'srfi166-state-var)))

(define (state-variable-name sv)
  (car (cdr sv)))

(define (state-variable-default sv)
  (car (cdr (cdr sv))))
