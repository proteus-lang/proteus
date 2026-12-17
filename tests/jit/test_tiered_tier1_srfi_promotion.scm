;;; =======================================================================
;;; Proteus Issue #1124 Regression Suite:
;;;   Tier-1 JIT Promotion for Bytevector, String & Safe SRFI Host Externs
;;;   and Global Redefinition Invalidation
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 207)
        (srfi 19)
        (srfi 27)
        (scheme json)
        (proteus net tcp)
        (proteus net http))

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

(define *delim* (bytestring 13 10))
(define *crlf2* (bytestring 13 10 13 10))

(define (hot-http-like-parse buf n)
  (let* ((hit (bytestring-contains buf *crlf2*))
         (head (bytevector-copy buf 0 hit))
         (parts (bytestring-split head *delim*))
         (s (utf8->string (car parts)))
         (resp (string-append "HTTP/1.1 200 OK " (number->string n))))
    (list hit (length parts) s (bytevector-length (string->utf8 resp)))))

(define (hot-srfi-compose tag k)
  (let* ((d (current-date 0))
         (ds (date->string d "~Y-~m-~d"))
         (r (random-integer 100))
         (j (json->string (list (cons 'tag tag) (cons 'k k)))))
    (list (string-length ds) (>= r 0) (< r 100) (string? j) (substring tag 0 2))))

(define (hot-redef-helper x)
  (+ x 1))

(define (hot-redef-caller x)
  (+ (hot-redef-helper x) 10))

(define *cb-resp* (http-text 200 "CB-OK\n"))

(define (hot-cb-named-handler req)
  (http-json 200
    (list (cons 'path (http-request-path req))
          (cons 'conns (tcp-active-connections)))))

(define (make-capturing-cb k)
  (lambda (x) (+ x k)))

(define (run-tests)
  (let ((sample (bytestring "GET /health HTTP/1.1\r\nHost: localhost\r\n\r\nOK")))
    (let loop ((i 0))
      (if (< i 64)
          (let ((r1 (hot-http-like-parse sample i))
                (r2 (hot-srfi-compose "ok" i))
                (r3 (hot-redef-caller i)))
            (assert-eq "parse result" (list 37 2 "GET /health HTTP/1.1" (+ 16 (string-length (number->string i)))) r1)
            (assert-eq "srfi compose result" '(10 #t #t #t "ok") r2)
            (assert-eq "transitive helper result" (+ i 11) r3)
            (loop (+ i 1))))))
  ;; Issue #1130: Host-callback (http-router -> VM closure) Tier-1 promotion + capturing lambda correctness
  (let* ((router (http-router
                   (list
                     (http-route 'GET "/health" (lambda (req) *cb-resp*))
                     (http-route 'GET "/info" hot-cb-named-handler))))
         (req-health (vector (string->utf8 "GET /health HTTP/1.1\r\n\r\n") 0 3 4 11 24 24 0 #f (make-bytevector 0) 'read (make-bytevector 0)))
         (req-info (vector (string->utf8 "GET /info HTTP/1.1\r\n\r\n") 0 3 4 9 22 22 0 #f (make-bytevector 0) 'read (make-bytevector 0)))
         (cap-cb (make-capturing-cb 7)))
    (let loop ((i 0))
      (if (< i 48)
          (let ((rh (router req-health))
                (ri (router req-info))
                (rc (map cap-cb (list i (+ i 1)))))
            (assert-eq "router health body" (string->utf8 "CB-OK\n") (vector-ref rh 3))
            (assert-eq "router info status" (string->utf8 "200 OK") (vector-ref ri 1))
            (assert-eq "capturing lambda map" (list (+ i 7) (+ i 8)) rc)
            (loop (+ i 1)))))))

(run-tests)
(display "PASS")
(newline)
