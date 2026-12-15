;;; =======================================================================
;;; Proteus L7 Example Server: Minimal HTTP/1.1 Server (DSN-38 M1 / #1119)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng and compiled with proteus --target=elf.
;;; Zero-copy header parser, 1-second RFC 9110 Date cache & single-buffer
;;; response assembly (#1125).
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
(define *empty-bv* (make-bytevector 0))
(define *crlf2* (bytestring 13 10 13 10))

;; 1-second RFC 9110 Date bytevector cache: #(epoch-sec date-utf8-bv)
(define *http-date-cache*
  (let ((v (make-vector 2 #f)))
    (vector-set! v 0 -1)
    (vector-set! v 1 (string->utf8 "Thu, 01 Jan 1970 00:00:00 GMT"))
    v))

(define (get-rfc9110-date-bv)
  (let ((sec (time-second (current-time time-utc))))
    (if (= sec (vector-ref *http-date-cache* 0))
        (vector-ref *http-date-cache* 1)
        (let* ((dt (time-utc->date (make-time time-utc 0 sec) 0))
               (bv (string->utf8 (date->string dt "~a, ~d ~b ~Y ~H:~M:~S GMT"))))
          (vector-set! *http-date-cache* 0 sec)
          (vector-set! *http-date-cache* 1 bv)
          bv))))

;; Pre-encoded HTTP/1.1 static fragments
(define *http-proto-bv* (string->utf8 "HTTP/1.1 "))
(define *http-date-hdr-bv* (string->utf8 "\r\nDate: "))
(define *http-server-ct-bv* (string->utf8 "\r\nServer: Proteus-M1/0.1\r\nContent-Type: "))
(define *http-clen-hdr-bv* (string->utf8 "\r\nContent-Length: "))
(define *http-conn-ka-end-bv* (string->utf8 "\r\nConnection: keep-alive\r\n\r\n"))
(define *http-conn-close-end-bv* (string->utf8 "\r\nConnection: close\r\n\r\n"))

(define *http-200-status-bv* (string->utf8 "200 OK"))
(define *http-400-status-bv* (string->utf8 "400 Bad Request"))
(define *http-404-status-bv* (string->utf8 "404 Not Found"))
(define *http-431-status-bv* (string->utf8 "431 Request Header Fields Too Large"))

(define *http-ct-text-bv* (string->utf8 "text/plain; charset=utf-8"))
(define *http-ct-json-bv* (string->utf8 "application/json"))

(define *http-body-hello-bv* (string->utf8 "Hello from Proteus HTTP/1.1 Server!\n"))
(define *http-body-ok-bv* (string->utf8 "OK\n"))
(define *http-body-not-found-bv* (string->utf8 "Not Found\n"))
(define *http-body-bad-req-bv* (string->utf8 "Bad Request\n"))
(define *http-body-too-large-bv* (string->utf8 "Header Too Large\n"))

(define *http-health-prefix-bv* (string->utf8 "HTTP/1.1 200 OK\r\nDate: "))
(define *http-health-suffix-ka-bv*
  (string->utf8 "\r\nServer: Proteus-M1/0.1\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: 3\r\nConnection: keep-alive\r\n\r\nOK\n"))

(define *http-get-bv* (string->utf8 "GET"))
(define *http-root-bv* (string->utf8 "/"))
(define *http-health-path-bv* (string->utf8 "/health"))
(define *http-json-path-bv* (string->utf8 "/json"))
(define *http-v10-bv* (string->utf8 "HTTP/1.0"))
(define *http-hdr-conn-close-bv* (string->utf8 "connection: close"))
(define *http-hdr-conn-ka-bv* (string->utf8 "connection: keep-alive"))

;; Zero-copy bounds-checked bytevector range helpers (CWE-125 safe)
(define (bv-index-u8 bv byte start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> start end))
        #f
        (let loop ((i start))
          (cond
            ((>= i end) #f)
            ((= (bytevector-u8-ref bv i) byte) i)
            (else (loop (+ i 1))))))))

(define (bv-index-crlf bv start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> (+ start 2) end))
        #f
        (let ((limit (- end 1)))
          (let loop ((i start))
            (cond
              ((>= i limit) #f)
              ((and (= (bytevector-u8-ref bv i) 13)
                    (= (bytevector-u8-ref bv (+ i 1)) 10))
               i)
              (else (loop (+ i 1)))))))))

(define (bv-eq-range? bv start end target)
  (let ((tlen (bytevector-length target))
        (blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (not (= (- end start) tlen)))
        #f
        (let loop ((i 0))
          (cond
            ((>= i tlen) #t)
            ((= (bytevector-u8-ref bv (+ start i)) (bytevector-u8-ref target i))
             (loop (+ i 1)))
            (else #f))))))

(define (bv-ascii-ci-eq? bv start end lower-target)
  (let ((tlen (bytevector-length lower-target))
        (blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (not (= (- end start) tlen)))
        #f
        (let loop ((i 0))
          (cond
            ((>= i tlen) #t)
            (else
             (let* ((b (bytevector-u8-ref bv (+ start i)))
                    (lb (if (and (>= b 65) (<= b 90)) (+ b 32) b)))
               (if (= lb (bytevector-u8-ref lower-target i))
                   (loop (+ i 1))
                   #f))))))))

(define (read-http-head peer leftover)
  (if (> (bytevector-length leftover) 0)
      (let loop ((buf leftover))
        (let ((hit (bytestring-contains buf *crlf2*))
              (blen (bytevector-length buf)))
          (cond
            ((and hit (<= hit *http-max-header-bytes*))
             (let ((rest-start (+ hit 4)))
               (list 'ok buf hit (if (= rest-start blen)
                                     *empty-bv*
                                     (bytevector-copy buf rest-start blen)))))
            ((> blen *http-max-header-bytes*)
             'too-large)
            (else
             (let ((chunk (socket-recv peer 4096)))
               (if (= (bytevector-length chunk) 0)
                   'bad-request
                   (loop (bytevector-append buf chunk))))))))
      (let ((first (socket-recv peer 4096)))
        (if (= (bytevector-length first) 0)
            'eof
            (let loop ((buf first))
              (let ((hit (bytestring-contains buf *crlf2*))
                    (blen (bytevector-length buf)))
                (cond
                  ((and hit (<= hit *http-max-header-bytes*))
                   (let ((rest-start (+ hit 4)))
                     (list 'ok buf hit (if (= rest-start blen)
                                           *empty-bv*
                                           (bytevector-copy buf rest-start blen)))))
                  ((> blen *http-max-header-bytes*)
                   'too-large)
                  (else
                   (let ((chunk (socket-recv peer 4096)))
                     (if (= (bytevector-length chunk) 0)
                         'bad-request
                         (loop (bytevector-append buf chunk))))))))))))

(define (header-wants-close-range? bv start end is-http10?)
  (let loop ((pos start) (close? is-http10?))
    (if (>= pos end)
        close?
        (let* ((eol (bv-index-crlf bv pos end))
               (line-end (if eol eol end))
               (next-pos (if eol (+ eol 2) end))
               (next-close?
                (cond
                  ((bv-ascii-ci-eq? bv pos line-end *http-hdr-conn-close-bv*) #t)
                  ((bv-ascii-ci-eq? bv pos line-end *http-hdr-conn-ka-bv*) #f)
                  (else close?))))
          (loop next-pos next-close?)))))

(define (build-http-response-bv status-bv ct-bv body-bv keep-alive?)
  (let* ((date-bv (get-rfc9110-date-bv))
         (clen-bv (string->utf8 (number->string (bytevector-length body-bv))))
         (conn-bv (if keep-alive? *http-conn-ka-end-bv* *http-conn-close-end-bv*))
         (n-proto (bytevector-length *http-proto-bv*))
         (n-stat (bytevector-length status-bv))
         (n-dhdr (bytevector-length *http-date-hdr-bv*))
         (n-date (bytevector-length date-bv))
         (n-srv (bytevector-length *http-server-ct-bv*))
         (n-ct (bytevector-length ct-bv))
         (n-chdr (bytevector-length *http-clen-hdr-bv*))
         (n-clen (bytevector-length clen-bv))
         (n-conn (bytevector-length conn-bv))
         (n-body (bytevector-length body-bv))
         (o0 0)
         (o1 (+ o0 n-proto))
         (o2 (+ o1 n-stat))
         (o3 (+ o2 n-dhdr))
         (o4 (+ o3 n-date))
         (o5 (+ o4 n-srv))
         (o6 (+ o5 n-ct))
         (o7 (+ o6 n-chdr))
         (o8 (+ o7 n-clen))
         (o9 (+ o8 n-conn))
         (total (+ o9 n-body))
         (out (make-bytevector total)))
    (bytevector-copy! out o0 *http-proto-bv*)
    (bytevector-copy! out o1 status-bv)
    (bytevector-copy! out o2 *http-date-hdr-bv*)
    (bytevector-copy! out o3 date-bv)
    (bytevector-copy! out o4 *http-server-ct-bv*)
    (bytevector-copy! out o5 ct-bv)
    (bytevector-copy! out o6 *http-clen-hdr-bv*)
    (bytevector-copy! out o7 clen-bv)
    (bytevector-copy! out o8 conn-bv)
    (bytevector-copy! out o9 body-bv)
    out))

(define (build-health-response keep-alive?)
  (if keep-alive?
      (let* ((date-bv (get-rfc9110-date-bv))
             (n-pre (bytevector-length *http-health-prefix-bv*))
             (n-date (bytevector-length date-bv))
             (n-suf (bytevector-length *http-health-suffix-ka-bv*))
             (out (make-bytevector (+ n-pre (+ n-date n-suf)))))
        (bytevector-copy! out 0 *http-health-prefix-bv*)
        (bytevector-copy! out n-pre date-bv)
        (bytevector-copy! out (+ n-pre n-date) *http-health-suffix-ka-bv*)
        out)
      (build-http-response-bv *http-200-status-bv* *http-ct-text-bv* *http-body-ok-bv* #f)))

(define (handle-http-request head-bv head-len)
  (let* ((first-eol (bv-index-crlf head-bv 0 head-len))
         (line-end (if first-eol first-eol head-len)))
    (if (<= line-end 0)
        (cons (build-http-response-bv *http-400-status-bv* *http-ct-text-bv* *http-body-bad-req-bv* #f) #f)
        (let ((sp1 (bv-index-u8 head-bv 32 0 line-end)))
          (if (not sp1)
              (cons (build-http-response-bv *http-400-status-bv* *http-ct-text-bv* *http-body-bad-req-bv* #f) #f)
              (let ((sp2 (bv-index-u8 head-bv 32 (+ sp1 1) line-end)))
                (if (not sp2)
                    (cons (build-http-response-bv *http-400-status-bv* *http-ct-text-bv* *http-body-bad-req-bv* #f) #f)
                    (let* ((hdr-start (if first-eol (+ first-eol 2) head-len))
                           (is-get? (bv-eq-range? head-bv 0 sp1 *http-get-bv*))
                           (pstart (+ sp1 1))
                           (pend sp2)
                           (vstart (+ sp2 1))
                           (is-v10? (bv-eq-range? head-bv vstart line-end *http-v10-bv*))
                           (close? (header-wants-close-range? head-bv hdr-start head-len is-v10?))
                           (ka? (not close?)))
                      (cond
                        ((and is-get? (bv-eq-range? head-bv pstart pend *http-health-path-bv*))
                         (cons (build-health-response ka?) ka?))
                        ((and is-get? (bv-eq-range? head-bv pstart pend *http-root-bv*))
                         (cons (build-http-response-bv *http-200-status-bv* *http-ct-text-bv* *http-body-hello-bv* ka?) ka?))
                        ((and is-get? (bv-eq-range? head-bv pstart pend *http-json-path-bv*))
                         (let ((payload (string->utf8
                                          (json->string
                                            (list (cons 'status "ok")
                                                  (cons 'server "proteus-m1")
                                                  (cons 'nonce (random-integer 1000000)))))))
                           (cons (build-http-response-bv *http-200-status-bv* *http-ct-json-bv* payload ka?) ka?)))
                        (else
                         (cons (build-http-response-bv *http-404-status-bv* *http-ct-text-bv* *http-body-not-found-bv* ka?) ka?)))))))))))

(define (serve-http-connection peer)
  (guard (ex (else #f))
    (let loop ((leftover *empty-bv*))
      (let ((res (read-http-head peer leftover)))
        (cond
          ((eq? res 'eof) #t)
          ((eq? res 'too-large)
           (socket-send peer (build-http-response-bv *http-431-status-bv* *http-ct-text-bv* *http-body-too-large-bv* #f))
           #t)
          ((eq? res 'bad-request)
           (socket-send peer (build-http-response-bv *http-400-status-bv* *http-ct-text-bv* *http-body-bad-req-bv* #f))
           #t)
          (else
           (let* ((head-bv (cadr res))
                  (head-len (caddr res))
                  (next-leftover (cadddr res))
                  (reply (handle-http-request head-bv head-len))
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
