;;; =======================================================================
;;; Proteus Network Library: (proteus net tcp) L4 Transport Layer
;;; Conforms to DSN-38 §1.2 / §5.4 & Issue #1133
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus net tcp)
  (export
    tcp-active-connections
    tcp-inc-active!
    tcp-dec-active!
    tcp-print-listening!
    tcp-parse-cli-args
    tcp-send-all
    tcp-send-range
    tcp-recv
    tcp-recv-into!
    tcp-for-each-chunk
    tcp-pipe!
    tcp-serve-seq
    tcp-serve-concurrent
    tcp-serve-concurrent-workers
    tcp-set-worker-init-hook!
    tcp-request-shutdown!
    tcp-shutdown-requested?
    tcp-reset-shutdown!
    tcp-sendfile
    make-tls-stream
    tls-stream?
    tls-wrap-connection
    tcp-set-tls-wrapper!
    tcp-tls-wrapper
    tcp-stream-close!
    tcp-io-backend
    tcp-set-io-backend!
    run-tcp-seq-cli
    run-tcp-concurrent-cli)
  (import
    (scheme base)
    (scheme write)
    (scheme process-context)
    (srfi 18)
    (srfi 106)
    (srfi 170))
  (include "tcp_impl.scm"))
