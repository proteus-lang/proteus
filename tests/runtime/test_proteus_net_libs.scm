;;; =======================================================================
;;; Proteus Network Libraries Unit & Transitive Import Suite (#1133)
;;; Verifies (proteus net tcp) and (proteus net http) across all 4
;;; interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 18)
        (srfi 106)
        (srfi 207)
        (proteus net tcp)
        (proteus net http))

(define (assert-true msg val)
  (if (not val)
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

(define (connect-with-retry host port tries)
  (let loop ((n tries))
    (let ((res (guard (ex (else #f))
                 (make-client-socket host port))))
      (if res
          res
          (if (<= n 0)
              (begin
                (assert-true "connect-with-retry timed out" #f)
                #f)
              (begin
                (thread-yield!)
                (loop (- n 1))))))))

(define (recv-until-substr sock needle)
  (let ((needle-bv (string->utf8 needle)))
    (let loop ((acc (make-bytevector 0)))
      (if (bytestring-contains acc needle-bv)
          (utf8->string acc)
          (let ((chunk (socket-recv sock 4096)))
            (if (= (bytevector-length chunk) 0)
                (utf8->string acc)
                (loop (bytevector-append acc chunk))))))))

(define (test-unit-primitives)
  (assert-true "tcp-set-worker-init-hook! exported" (procedure? tcp-set-worker-init-hook!))
  (assert-true "tcp-serve-concurrent-workers exported" (procedure? tcp-serve-concurrent-workers))
  (assert-true "http-serve-concurrent-workers exported" (procedure? http-serve-concurrent-workers))
  (assert-eq "initial active conns == 0" 0 (tcp-active-connections))
  (let ((d1 (get-rfc9110-date-bv))
        (d2 (get-rfc9110-date-bv)))
    (assert-true "date bv is bytevector" (bytevector? d1))
    (assert-eq "date bv len == 29" 29 (bytevector-length d1))
    (assert-true "date bv ends with GMT" (bytestring-ends-with? d1 (string->utf8 " GMT")))
    (assert-true "date cache returns bytevector on repeat" (bytevector? d2)))
  (let ((r1 (http-response 200 "text/plain; charset=utf-8" "hi"))
        (r2 (http-response-close 400 "text/plain; charset=utf-8" "bad"))
        (r3 (http-text 200 "ok"))
        (r4 (http-json 200 (list (cons 'k 1)))))
    (assert-true "http-response returns vector" (vector? r1))
    (assert-true "http-response-close returns vector" (vector? r2))
    (assert-true "http-text returns vector" (vector? r3))
    (assert-true "http-json returns vector" (vector? r4))))

(define (test-concurrent-router-and-req-api)
  (let* ((probe (make-server-socket "0"))
         (p (socket-local-port probe))
         (_ (socket-close probe))
         (p-str (number->string p))
         (seen-path (cons #f '()))
         (seen-clen (cons -1 '()))
         (seen-meth (cons #f '()))
         (seen-path-eq (cons #f '())))
    (let* ((handler
            (http-router
              (list
                (http-route 'GET "/ping"
                  (lambda (req)
                    (set-car! seen-meth (http-request-method=? req 'GET))
                    (set-car! seen-path-eq (http-request-path=? req "/ping"))
                    (set-car! seen-path (http-request-path req))
                    (http-text 200 "PONG\n")))
                (http-route 'POST "/echo"
                  (lambda (req)
                    (set-car! seen-clen (http-request-content-length req))
                    (let ((b (http-request-body req)))
                      (http-text 200 b))))
                (http-route 'GET "/bye"
                  (lambda (req)
                    (http-response-close 200 "text/plain; charset=utf-8" "BYE\n"))))))
           (srv-th
            (make-thread
              (lambda ()
                (http-serve-concurrent p-str handler 2 64))))
           (cli-th
            (make-thread
              (lambda ()
                ;; Conn 1: GET /ping, POST /echo, unread POST /unknown -> 404, GET /bye (close)
                (let ((s1 (connect-with-retry "127.0.0.1" p 200)))
                  (socket-set-nonblocking! s1 #t)
                  (socket-send s1 (string->utf8 "GET /ping HTTP/1.1\r\nHost: localhost\r\n\r\n"))
                  (let ((r1 (recv-until-substr s1 "PONG\n")))
                    (assert-true "GET /ping 200" (and (bytestring-contains (string->utf8 r1) (string->utf8 "200 OK"))
                                                      (bytestring-contains (string->utf8 r1) (string->utf8 "PONG\n")))))
                  (socket-send s1 (string->utf8 "POST /echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: 5\r\n\r\nHELLO"))
                  (let ((r2 (recv-until-substr s1 "HELLO")))
                    (assert-true "POST /echo 200" (bytestring-contains (string->utf8 r2) (string->utf8 "HELLO"))))
                  (socket-send s1 (string->utf8 "POST /unknown HTTP/1.1\r\nHost: localhost\r\nContent-Length: 11\r\n\r\nunread-body"))
                  (let ((r3 (recv-until-substr s1 "Not Found\n")))
                    (assert-true "POST /unknown 404" (bytestring-contains (string->utf8 r3) (string->utf8 "404 Not Found"))))
                  (socket-send s1 (string->utf8 "GET /bye HTTP/1.1\r\nHost: localhost\r\n\r\n"))
                  (let ((r4 (recv-until-substr s1 "BYE\n")))
                    (assert-true "GET /bye force-close" (bytestring-contains (string->utf8 r4) (string->utf8 "Connection: close"))))
                  (socket-close s1))
                ;; Conn 2: close immediately to finish max-conns=2
                (let ((s2 (connect-with-retry "127.0.0.1" p 200)))
                  (socket-set-nonblocking! s2 #t)
                  (socket-send s2 (string->utf8 "GET /ping HTTP/1.1\r\nConnection: close\r\n\r\n"))
                  (recv-until-substr s2 "PONG\n")
                  (socket-close s2))))))
      (thread-start! srv-th)
      (thread-start! cli-th)
      (thread-join! cli-th)
      (thread-join! srv-th)
      (socket-set-wait-hooks! #f #f #f)
      (assert-eq "http-request-method=?" #t (car seen-meth))
      (assert-eq "http-request-path=?" #t (car seen-path-eq))
      (assert-eq "http-request-path" "/ping" (car seen-path))
      (assert-eq "http-request-content-length" 5 (car seen-clen))
      (assert-eq "active conns == 0 after close" 0 (tcp-active-connections)))))

(test-unit-primitives)
(test-concurrent-router-and-req-api)
(display "PASS\n")
(flush-output-port)
