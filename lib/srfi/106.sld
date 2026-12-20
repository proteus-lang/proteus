;;; =======================================================================
;;; SRFI Standard Library: (srfi 106)
;;; Conforms to SRFI 106: Basic Socket Interface (Zero-libc Linux)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 106)
  (export
    *af-unspec*
    *af-inet*
    *af-inet6*
    *sock-stream*
    *sock-dgram*
    *ai-passive*
    *ai-canonname*
    *ai-numerichost*
    *ai-v4mapped*
    *ai-all*
    *ai-addrconfig*
    *ai-numericserv*
    *ipproto-ip*
    *ipproto-tcp*
    *ipproto-udp*
    *so-reuseport*
    *tcp-nodelay*
    *shut-rd*
    *shut-wr*
    *shut-rdwr*
    *msg-oob*
    *msg-peek*
    *msg-waitall*
    socket?
    make-client-socket
    make-server-socket
    make-server-socket-reuseport
    socket-accept
    socket-recv
    socket-recv-into!
    socket-try-recv-into!
    socket-send
    socket-send-range
    socket-try-send-all
    socket-try-accept
    socket-fd
    socket-realtime-sec
    socket-epoll-create
    socket-epoll-ctl!
    socket-epoll-wait!
    socket-close-fd!
    socket-shutdown
    socket-close
    socket-input-port
    socket-output-port
    call-with-socket
    socket-merge-flags
    socket-purge-flags
    socket-local-port
    socket-set-nonblocking!
    socket-set-nodelay!
    socket-set-reuseport!
    socket-get-reuseport
    socket-set-wait-hooks!)
  (include "../core/socket.scm"))
