;;; =======================================================================
;;; Proteus L7 Example Server: Minimal HTTP/1.1 Server (DSN-38 M1 / #1119)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng and compiled with proteus --target=elf.
;;; Usage: minimal_http_server [port [max-conns]]
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme process-context)
        (srfi 106)
        (srfi 207)
        (srfi 19)
        (srfi 27)
        (scheme json))

(define *http-max-header-bytes* 8192)
(define *crlf* (bytestring 13 10))
(define *crlf2* (bytestring 13 10 13 10))

(define (ascii-downcase str)
  (let* ((len (string-length str))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (let* ((ch (string-ref str i))
                 (c (char->integer ch)))
            (string-set! out i (if (and (>= c 65) (<= c 90))
                                   (integer->char (+ c 32))
                                   ch))
            (loop (+ i 1)))))))

(define (read-http-head peer leftover)
  (let loop ((buf leftover))
    (let ((hit (bytestring-contains buf *crlf2*)))
      (cond
        (hit
         (let ((head (bytevector-copy buf 0 hit))
               (rest (bytevector-copy buf (+ hit 4) (bytevector-length buf))))
           (list 'ok head rest)))
        ((> (bytevector-length buf) *http-max-header-bytes*)
         'too-large)
        (else
         (let ((chunk (socket-recv peer 4096)))
           (if (= (bytevector-length chunk) 0)
               (if (= (bytevector-length buf) 0) 'eof 'bad-request)
               (loop (bytevector-append buf chunk)))))))))

(define (header-wants-close? header-lines is-http10?)
  (let loop ((lines header-lines) (close? is-http10?))
    (if (null? lines)
        close?
        (let* ((line (ascii-downcase (utf8->string (car lines)))))
          (cond
            ((string=? line "connection: close") (loop (cdr lines) #t))
            ((string=? line "connection: keep-alive") (loop (cdr lines) #f))
            (else (loop (cdr lines) close?)))))))

(define (build-http-response status-line content-type body-str keep-alive?)
  (let* ((body-bv (string->utf8 body-str))
         (date-str (date->string (current-date 0) "~a, ~d ~b ~Y ~H:~M:~S GMT"))
         (conn-str (if keep-alive? "keep-alive" "close"))
         (hdr (string-append
                "HTTP/1.1 " status-line "\r\n"
                "Date: " date-str "\r\n"
                "Server: Proteus-M1/0.1\r\n"
                "Content-Type: " content-type "\r\n"
                "Content-Length: " (number->string (bytevector-length body-bv)) "\r\n"
                "Connection: " conn-str "\r\n\r\n")))
    (bytevector-append (string->utf8 hdr) body-bv)))

(define (handle-http-request head-bv)
  (let ((lines (bytestring-split head-bv *crlf*)))
    (if (null? lines)
        (cons (build-http-response "400 Bad Request" "text/plain; charset=utf-8" "Bad Request\n" #f) #f)
        (let* ((req-parts (bytestring-split (car lines) #\space 'strict-infix)))
          (if (< (length req-parts) 3)
              (cons (build-http-response "400 Bad Request" "text/plain; charset=utf-8" "Bad Request\n" #f) #f)
              (let* ((method (utf8->string (car req-parts)))
                     (target (utf8->string (cadr req-parts)))
                     (version (utf8->string (caddr req-parts)))
                     (close? (header-wants-close? (cdr lines) (string=? version "HTTP/1.0")))
                     (ka? (not close?)))
                (cond
                  ((and (string=? method "GET") (string=? target "/"))
                   (cons (build-http-response "200 OK" "text/plain; charset=utf-8"
                                              "Hello from Proteus HTTP/1.1 Server!\n" ka?)
                         ka?))
                  ((and (string=? method "GET") (string=? target "/health"))
                   (cons (build-http-response "200 OK" "text/plain; charset=utf-8" "OK\n" ka?)
                         ka?))
                  ((and (string=? method "GET") (string=? target "/json"))
                   (let ((payload (json->string
                                    (list (cons 'status "ok")
                                          (cons 'server "proteus-m1")
                                          (cons 'nonce (random-integer 1000000))))))
                     (cons (build-http-response "200 OK" "application/json" payload ka?)
                           ka?)))
                  (else
                   (cons (build-http-response "404 Not Found" "text/plain; charset=utf-8"
                                              "Not Found\n" ka?)
                         ka?)))))))))

(define (serve-http-connection peer)
  (guard (ex (else #f))
    (let loop ((leftover (make-bytevector 0)))
      (let ((res (read-http-head peer leftover)))
        (cond
          ((eq? res 'eof) #t)
          ((eq? res 'too-large)
           (socket-send peer (build-http-response "431 Request Header Fields Too Large"
                                                  "text/plain; charset=utf-8"
                                                  "Header Too Large\n" #f))
           #t)
          ((eq? res 'bad-request)
           (socket-send peer (build-http-response "400 Bad Request"
                                                  "text/plain; charset=utf-8"
                                                  "Bad Request\n" #f))
           #t)
          (else
           (let* ((head-bv (cadr res))
                  (next-leftover (caddr res))
                  (reply (handle-http-request head-bv))
                  (resp-bv (car reply))
                  (keep-alive? (cdr reply)))
             (socket-send peer resp-bv)
             (if keep-alive?
                 (loop next-leftover)
                 #t))))))))

(define (run-http-server port-arg max-conns)
  (random-source-randomize! default-random-source)
  (let* ((srv (make-server-socket port-arg))
         (actual-port (socket-local-port srv)))
    (display "LISTENING ")
    (display actual-port)
    (newline)
    (flush-output-port)
    (let accept-loop ((handled 0))
      (if (and max-conns (>= handled max-conns))
          (socket-close srv)
          (let ((peer (socket-accept srv)))
            (serve-http-connection peer)
            (socket-close peer)
            (accept-loop (+ handled 1)))))))

(define (main)
  (let* ((args (command-line))
         (port-arg (if (and (pair? args) (pair? (cdr args)))
                       (cadr args)
                       "8080"))
         (max-conns (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
                        (string->number (caddr args))
                        #f)))
    (run-http-server port-arg max-conns)))

(main)
