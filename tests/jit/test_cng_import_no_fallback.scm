;;; =======================================================================
;;; Proteus Issue #1123 Regression Suite:
;;;   CNG Native Slab Execution Without Sticky Eval Fallback After Builtin
;;;   SRFI / R7RS-large Imports
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 106)
        (srfi 207)
        (srfi 19)
        (srfi 27)
        (scheme json))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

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

(define (test-bytestrings)
  (let* ((bs (bytestring "GET /json HTTP/1.1\r\nHost: localhost\r\n\r\n"))
         (needle (bytestring "/json"))
         (delim (bytestring "\r\n"))
         (pos (bytestring-contains bs needle))
         (parts (bytestring-split bs delim)))
    (assert-true "bytestring? and non-empty" (> (bytevector-length bs) 10))
    (assert-eq "bytestring-contains offset" 4 pos)
    (assert-true "bytestring-split returns multiple chunks" (>= (length parts) 2))
    (assert-eq "first request line"
               (bytestring "GET /json HTTP/1.1")
               (car parts))))

(define (test-time-random-json)
  (let* ((d (current-date 0))
         (ds (date->string d))
         (r (random-integer 1000))
         (j (json->string (list (cons 'status "ok") (cons 'nonce r)))))
    (assert-true "date->string non-empty" (and (string? ds) (> (string-length ds) 10)))
    (assert-true "random-integer range" (and (integer? r) (>= r 0) (< r 1000)))
    (assert-true "json->string non-empty" (and (string? j) (> (string-length j) 10)))))

(define (test-socket-open-close)
  (let* ((srv (make-server-socket "0"))
         (port (socket-local-port srv)))
    (assert-true "ephemeral port allocated" (and (integer? port) (> port 0)))
    (socket-close srv)))

(test-bytestrings)
(test-time-random-json)
(test-socket-open-close)
(display "PASS")
(newline)
