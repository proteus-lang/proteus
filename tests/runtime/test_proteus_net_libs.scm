;;; =======================================================================
;;; Proteus Network Libraries Unit & Transitive Import Suite (#1133)
;;; Verifies (proteus net tcp) and (proteus net http) across all 4
;;; interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme file)
        (scheme write)
        (srfi 18)
        (srfi 106)
        (srfi 170)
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

(define (test-resilience-features)
  ;; 1. SIGPIPE ignore & I/O backend switch (epoll <-> io_uring fallback)
  (let ((sig-rc (sys-ignore-sigpipe!)))
    (assert-eq "sys-ignore-sigpipe! returns 0" 0 sig-rc))
  (assert-eq "tcp-set-io-backend! 'epoll" 'epoll (tcp-set-io-backend! 'epoll))
  (assert-eq "tcp-io-backend == 'epoll" 'epoll (tcp-io-backend))
  (let ((b-auto (tcp-set-io-backend! 'auto)))
    (assert-true "tcp-set-io-backend! 'auto returns epoll or io_uring"
                 (or (eq? b-auto 'epoll) (eq? b-auto 'io_uring))))
  (let ((b-uring (tcp-set-io-backend! 'io_uring)))
    (assert-true "tcp-set-io-backend! 'io_uring succeeds or falls back cleanly"
                 (or (eq? b-uring 'io_uring) (eq? b-uring 'io_uring-fallback-epoll))))
  (tcp-set-io-backend! 'epoll)

  ;; 2. Chunked encoding & CWE-113 CRLF injection guard
  (let ((enc (utf8->string (http-encode-chunked-body (list "Hello" ", " "World!")))))
    (assert-eq "http-encode-chunked-body RFC 9112 wire format"
               "5\r\nHello\r\n2\r\n, \r\n6\r\nWorld!\r\n0\r\n\r\n" enc))
  (let ((crlf-err? (guard (ex (else #t))
                     (http-response 200 "text/plain\r\nX-Injected: evil" "x")
                     #f)))
    (assert-true "CWE-113 CRLF in content-type rejected" crlf-err?))

  ;; 3. Live chunked POST, chunked response, CWE-444 smuggling, CWE-400 header lines,
  ;;    sendfile static file delivery & CWE-22 traversal defense
  (let* ((tmp-dir (string-append "/tmp/proteus_net_1145_" (number->string (pid))))
         (_ (guard (ex (else #f)) (create-directory tmp-dir 448)))
         (hello-path (string-append tmp-dir "/hello.txt"))
         (_ (call-with-output-file hello-path
              (lambda (p) (display "SENDFILE-OK-1145\n" p))))
         (static-h (http-static-handler tmp-dir "/static"))
         (probe (make-server-socket "0"))
         (p (socket-local-port probe))
         (_ (socket-close probe))
         (p-str (number->string p))
         (handler
          (http-router
            (list
              (http-route 'POST "/chunk-echo"
                (lambda (req)
                  (if (not (http-request-chunked? req))
                      (http-text 400 "expected chunked")
                      (let ((b (http-request-body req)))
                        (if b (http-text 200 b) (http-text 400 "bad chunk"))))))
              (http-route 'GET "/stream"
                (lambda (req)
                  (http-response-chunked 200 "text/plain; charset=utf-8"
                                         (list "AA" "BBBB" "C"))))
              (http-route 'GET "/static/hello.txt" static-h)
              (http-route 'GET "/static/../etc/passwd" static-h)
              (http-route 'GET "/ping" (lambda (req) (http-text 200 "PONG\n"))))))
         (srv-th (make-thread (lambda () (http-serve-concurrent p-str handler 5 64))))
         (cli-th
          (make-thread
            (lambda ()
              ;; Conn 1: chunked POST with extension + chunked response + static sendfile + keep-alive
              (let ((s1 (connect-with-retry "127.0.0.1" p 200)))
                (socket-set-nonblocking! s1 #t)
                (socket-send s1 (string->utf8
                  (string-append
                    "POST /chunk-echo HTTP/1.1\r\nHost: localhost\r\n"
                    "Transfer-Encoding: chunked\r\n\r\n"
                    "5;ext=1\r\nHELLO\r\n6\r\n-CHUNK\r\n0\r\n\r\n")))
                (let ((r1 (recv-until-substr s1 "HELLO-CHUNK")))
                  (assert-true "chunked POST decoded & echoed"
                               (bytestring-contains (string->utf8 r1) (string->utf8 "HELLO-CHUNK"))))
                (socket-send s1 (string->utf8 "GET /stream HTTP/1.1\r\nHost: localhost\r\n\r\n"))
                (let ((r2 (recv-until-substr s1 "0\r\n\r\n")))
                  (assert-true "chunked GET has Transfer-Encoding: chunked"
                               (bytestring-contains (string->utf8 r2) (string->utf8 "Transfer-Encoding: chunked")))
                  (assert-true "chunked GET body matches"
                               (bytestring-contains (string->utf8 r2) (string->utf8 "2\r\nAA\r\n4\r\nBBBB\r\n1\r\nC\r\n0\r\n\r\n"))))
                (socket-send s1 (string->utf8 "GET /static/hello.txt HTTP/1.1\r\nHost: localhost\r\n\r\n"))
                (let ((r3 (recv-until-substr s1 "SENDFILE-OK-1145\n")))
                  (assert-true "sendfile static 200 OK"
                               (bytestring-contains (string->utf8 r3) (string->utf8 "200 OK")))
                  (assert-true "sendfile static body exact"
                               (bytestring-contains (string->utf8 r3) (string->utf8 "SENDFILE-OK-1145\n"))))
                (socket-send s1 (string->utf8 "GET /static/../etc/passwd HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"))
                (let ((r4 (recv-until-substr s1 "Bad Request\n")))
                  (assert-true "CWE-22 traversal rejected with 400"
                               (bytestring-contains (string->utf8 r4) (string->utf8 "400 Bad Request"))))
                (socket-close s1))
              ;; Conn 2: CWE-444 Content-Length + Transfer-Encoding coexistence -> 400
              (let ((s2 (connect-with-retry "127.0.0.1" p 200)))
                (socket-set-nonblocking! s2 #t)
                (socket-send s2 (string->utf8
                  "POST /chunk-echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: 5\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"))
                (let ((r (recv-until-substr s2 "Bad Request\n")))
                  (assert-true "CWE-444 CL+TE rejected with 400"
                               (bytestring-contains (string->utf8 r) (string->utf8 "400 Bad Request"))))
                (socket-close s2))
              ;; Conn 3: CWE-444 unknown Transfer-Encoding -> 400
              (let ((s3 (connect-with-retry "127.0.0.1" p 200)))
                (socket-set-nonblocking! s3 #t)
                (socket-send s3 (string->utf8
                  "POST /chunk-echo HTTP/1.1\r\nHost: localhost\r\nTransfer-Encoding: gzip\r\n\r\n"))
                (let ((r (recv-until-substr s3 "Bad Request\n")))
                  (assert-true "CWE-444 unknown TE rejected with 400"
                               (bytestring-contains (string->utf8 r) (string->utf8 "400 Bad Request"))))
                (socket-close s3))
              ;; Conn 4: CWE-400 >128 header lines -> 431
              (let ((s4 (connect-with-retry "127.0.0.1" p 200)))
                (socket-set-nonblocking! s4 #t)
                (let ((hdrs (let hloop ((i 0) (acc "GET /ping HTTP/1.1\r\n"))
                              (if (>= i 135)
                                  (string-append acc "\r\n")
                                  (hloop (+ i 1) (string-append acc "X-H: 1\r\n"))))))
                  (socket-send s4 (string->utf8 hdrs))
                  (let ((r (recv-until-substr s4 "431")))
                    (assert-true "CWE-400 >128 header lines rejected with 431"
                                 (bytestring-contains (string->utf8 r) (string->utf8 "431 Request Header Fields Too Large")))))
                (socket-close s4))
              ;; Conn 5: trailing clean ping
              (let ((s5 (connect-with-retry "127.0.0.1" p 200)))
                (socket-set-nonblocking! s5 #t)
                (socket-send s5 (string->utf8 "GET /ping HTTP/1.1\r\nConnection: close\r\n\r\n"))
                (recv-until-substr s5 "PONG\n")
                (socket-close s5))))))
    (thread-start! srv-th)
    (thread-start! cli-th)
    (thread-join! cli-th)
    (thread-join! srv-th)
    (socket-set-wait-hooks! #f #f #f)
    (guard (ex (else #f)) (delete-file hello-path))
    (guard (ex (else #f)) (delete-directory tmp-dir)))

  ;; 4. L4.5 TLS stream abstraction (in-process byte-shift cipher mock wrapper)
  (let* ((enc-bv (lambda (bv start len)
                   (let ((out (make-bytevector len 0)))
                     (let lp ((i 0))
                       (if (< i len)
                           (begin
                             (bytevector-u8-set! out i (modulo (+ (bytevector-u8-ref bv (+ start i)) 17) 256))
                             (lp (+ i 1)))
                           out)))))
         (dec-byte (lambda (b) (modulo (+ b 239) 256)))
         (wrap-tls (lambda (sock)
                     (make-tls-stream
                       sock
                       (lambda (sz)
                         (let ((c (socket-recv sock sz)))
                           (let ((n (bytevector-length c)))
                             (let lp ((i 0))
                               (if (< i n)
                                   (begin
                                     (bytevector-u8-set! c i (dec-byte (bytevector-u8-ref c i)))
                                     (lp (+ i 1))))))
                           c))
                       (lambda (buf off maxl)
                         (let ((n (socket-recv-into! sock buf off maxl)))
                           (if (> n 0)
                               (let lp ((i 0))
                                 (if (< i n)
                                     (begin
                                       (bytevector-u8-set! buf (+ off i) (dec-byte (bytevector-u8-ref buf (+ off i))))
                                       (lp (+ i 1))))))
                           n))
                       (lambda (bv off len)
                         (let ((enc (enc-bv bv off len)))
                           (socket-send sock enc)))
                       (lambda () (socket-close sock)))))
         (probe (make-server-socket "0"))
         (p (socket-local-port probe))
         (_ (socket-close probe))
         (p-str (number->string p))
         (_w (tcp-set-tls-wrapper! wrap-tls))
         (srv-th (make-thread
                   (lambda ()
                     (http-serve-concurrent p-str (lambda (req) (http-text 200 "TLS-OK\n")) 1 16))))
         (cli-th (make-thread
                   (lambda ()
                     (let* ((raw (connect-with-retry "127.0.0.1" p 200))
                            (_nb (socket-set-nonblocking! raw #t))
                            (tls (tls-wrap-connection raw wrap-tls)))
                       (assert-true "tls-stream? returns #t" (tls-stream? tls))
                       (tcp-send-all tls (string->utf8 "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"))
                       (let ((resp-s
                              (let rloop ((acc (make-bytevector 0)))
                                (if (bytestring-contains acc (string->utf8 "TLS-OK\n"))
                                    (utf8->string acc)
                                    (let ((c (tcp-recv tls 4096)))
                                      (if (= (bytevector-length c) 0)
                                          (utf8->string acc)
                                          (rloop (bytevector-append acc c))))))))
                         (assert-true "L4.5 TLS-wrapped HTTP 200 OK"
                                      (bytestring-contains (string->utf8 resp-s) (string->utf8 "TLS-OK\n"))))
                       (tcp-stream-close! tls))))))
    (thread-start! srv-th)
    (thread-start! cli-th)
    (thread-join! cli-th)
    (thread-join! srv-th)
    (tcp-set-tls-wrapper! #f)
    (socket-set-wait-hooks! #f #f #f)))

(test-unit-primitives)
(test-concurrent-router-and-req-api)
(test-resilience-features)
(display "PASS\n")
(flush-output-port)
