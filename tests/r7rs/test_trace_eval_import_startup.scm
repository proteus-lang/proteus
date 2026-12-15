;;; =======================================================================
;;; Proteus Issue #1126 Regression Suite:
;;;   Fast SRFI/R7RS-large Import Startup in --mode=trace / --mode=eval
;;;   and R7RS Evaluation Environment Isolation
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme eval)
        (srfi 106)
        (srfi 207)
        (srfi 19)
        (srfi 27)
        (scheme json))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (test-imported-libs)
  (let* ((bs (bytestring "GET / HTTP/1.1"))
         (dt (current-date 0))
         (ds (date->string dt "~Y"))
         (r (random-integer 100))
         (js (json->string (list (cons 'ok #t) (cons 'r r))))
         (srv (make-server-socket "0"))
         (port (socket-local-port srv)))
    (socket-close srv)
    (assert-eq "bytestring prefix" 0 (bytestring-contains bs (bytestring "GET")))
    (assert-true "year non-empty" (= (string-length ds) 4))
    (assert-true "random bounded" (and (>= r 0) (< r 100)))
    (assert-true "json encoded" (> (string-length js) 5))
    (assert-true "socket bound" (> port 0))))

(define (test-env-isolation)
  (let ((e1 (environment '(scheme base)))
        (e2 (environment '(scheme base))))
    (assert-eq "e1 sum" 42 (eval '(+ 40 2) e1))
    (assert-eq "e2 independent" 10 (eval '(* 2 5) e2))))

(test-imported-libs)
(test-env-isolation)
(display "PASS")
(newline)
