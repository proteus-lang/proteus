;;; =======================================================================
;;; Proteus SRFI 106 Test Suite (Basic Socket Interface - Issue #1116)
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 106))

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

(define (run-srfi-106-tests)
  ;; 1. Constants & Flag helpers
  (assert-true "af-inet constant" (= *af-inet* 2))
  (assert-true "sock-stream constant" (= *sock-stream* 1))
  (assert-true "so-reuseport constant" (= *so-reuseport* 15))
  (assert-true "tcp-nodelay constant" (= *tcp-nodelay* 1))
  (assert-eq "socket-merge-flags" 3 (socket-merge-flags *ai-passive* *ai-canonname*))
  (assert-eq "socket-purge-flags" *ai-canonname*
             (socket-purge-flags (socket-merge-flags *ai-passive* *ai-canonname*) *ai-passive*))

  ;; 2. Negative validation tests (CWE-20 / malformed addr / out-of-range port / size)
  (assert-true "reject invalid IPv4"
               (guard (ex (else #t))
                 (make-client-socket "999.0.0.1" 80)
                 #f))
  (assert-true "reject out-of-range port"
               (guard (ex (else #t))
                 (make-client-socket "127.0.0.1" 70000)
                 #f))

  ;; 3. Ephemeral port 0 bind, loopback connect/accept, Keep-Alive multi-chunk send/recv
  (let* ((srv (make-server-socket "0"))
         (port (socket-local-port srv)))
    (assert-true "srv is socket?" (socket? srv))
    (assert-true "ephemeral port > 0" (> port 0))

    (let* ((cli (make-client-socket "127.0.0.1" port))
           (peer (socket-accept srv)))
      (assert-true "cli is socket?" (socket? cli))
      (assert-true "peer is socket?" (socket? peer))
      (assert-true "tcp-nodelay enable cli" (socket-set-nodelay! cli #t))
      (assert-true "tcp-nodelay disable cli" (socket-set-nodelay! cli #f))
      (assert-true "tcp-nodelay re-enable cli" (socket-set-nodelay! cli #t))
      (assert-true "tcp-nodelay enable peer" (socket-set-nodelay! peer #t))

      (assert-true "reject negative recv size"
                   (guard (ex (else #t))
                     (socket-recv peer -1)
                     #f))

      ;; Keep-Alive Ping 1
      (let* ((msg1 (string->utf8 "PING-1\n"))
             (sent1 (socket-send cli msg1))
             (got1 (socket-recv peer 64)))
        (assert-eq "sent1 length" (bytevector-length msg1) sent1)
        (assert-eq "got1 payload" "PING-1\n" (utf8->string got1))
        (socket-send peer got1)
        (assert-eq "echo1 back" "PING-1\n" (utf8->string (socket-recv cli 64))))

      ;; Keep-Alive Ping 2 on the same TCP connection
      (let* ((msg2 (string->utf8 "KEEPALIVE-2\n"))
             (sent2 (socket-send cli msg2))
             (got2 (socket-recv peer 64)))
        (assert-eq "sent2 length" (bytevector-length msg2) sent2)
        (assert-eq "got2 payload" "KEEPALIVE-2\n" (utf8->string got2))
        (socket-send peer got2)
        (assert-eq "echo2 back" "KEEPALIVE-2\n" (utf8->string (socket-recv cli 64))))

      ;; 4. R7RS socket-input-port / socket-output-port & shared close-refcount cell (CWE-416/CWE-675)
      (let ((out (socket-output-port cli))
            (in (socket-input-port peer)))
        (assert-true "socket-output-port is output-port?" (output-port? out))
        (assert-true "socket-input-port is input-port?" (input-port? in))
        (write-bytevector (string->utf8 "PORT-STREAM") out)
        (flush-output-port out)
        (let ((pbuf (make-bytevector 32 0)))
          (let ((nr (read-some-bytevector! pbuf in 0 32)))
            (assert-eq "port-stream len" 11 nr)
            (assert-eq "port-stream data" "PORT-STREAM"
                       (utf8->string (bytevector-copy pbuf 0 nr)))))
        ;; Shutdown write side -> peer sees clean EOF (empty bytevector)
        (socket-shutdown cli *shut-wr*)
        (assert-eq "recv after SHUT_WR returns empty bv"
                   0 (bytevector-length (socket-recv peer 64)))
        ;; Close sockets and ports in interleaved order without double-close failure
        (close-output-port out)
        (socket-close cli)
        (close-input-port in)
        (socket-close peer)))

    ;; 5. Abrupt peer RST/FIN disconnect + MSG_NOSIGNAL resilience (no SIGPIPE crash)
    (let* ((cli2 (make-client-socket "localhost" port))
           (peer2 (socket-accept srv)))
      (socket-close peer2)
      ;; Writing to closed peer must not kill process via SIGPIPE; either sends RST probe or raises file-error
      (guard (ex
              ((and (pair? ex) (eq? (car ex) 'file-error)) #t)
              (else #t))
        (socket-send cli2 (string->utf8 "AFTER-CLOSE-1"))
        (socket-send cli2 (string->utf8 "AFTER-CLOSE-2")))
      (socket-close cli2))

    ;; 6. call-with-socket lifecycle & exception close guarantee
    (let ((captured #f))
      (call-with-socket (make-client-socket "127.0.0.1" port)
        (lambda (s)
          (set! captured s)
          (let ((p (socket-accept srv)))
            (socket-close p))))
      (assert-true "closed socket after call-with-socket raises file-error"
                   (guard (ex ((and (pair? ex) (eq? (car ex) 'file-error)) #t) (else #f))
                     (socket-send captured (string->utf8 "X"))
                     #f))
      (assert-true "socket-set-nodelay! on closed socket raises"
                   (guard (ex ((and (pair? ex) (eq? (car ex) 'file-error)) #t) (else #f))
                     (socket-set-nodelay! captured #t)
                     #f)))

    ;; 7. SO_REUSEPORT pre-bind & default-off security contract (CWE-605, #1131)
    (assert-eq "default make-server-socket has reuseport off" #f (socket-get-reuseport srv))
    (assert-true "socket-set-reuseport! toggle on open socket"
                 (and (socket-set-reuseport! srv #t)
                      (socket-get-reuseport srv)
                      (socket-set-reuseport! srv #f)
                      (not (socket-get-reuseport srv))))
    (let* ((rs1 (make-server-socket-reuseport "0"))
           (rport (socket-local-port rs1))
           (rs2 (make-server-socket-reuseport (number->string rport))))
      (assert-eq "rs1 reuseport enabled" #t (socket-get-reuseport rs1))
      (assert-eq "rs2 reuseport enabled" #t (socket-get-reuseport rs2))
      ;; Close rs1 so remaining socket rs2 unambiguously accepts client connections
      (socket-close rs1)
      (let* ((rcli (make-client-socket "127.0.0.1" rport))
             (rpeer (socket-accept rs2)))
        (socket-send rcli (string->utf8 "RP-OK"))
        (assert-eq "rs2 accepted after rs1 closed" "RP-OK" (utf8->string (socket-recv rpeer 16)))
        (socket-close rcli)
        (socket-close rpeer))
      (assert-true "socket-get-reuseport on closed socket raises"
                   (guard (ex ((and (pair? ex) (eq? (car ex) 'file-error)) #t) (else #f))
                     (socket-get-reuseport rs1)
                     #f))
      (socket-close rs2))

    (socket-close srv)))

(run-srfi-106-tests)
(display "PASS\n")
(flush-output-port)
