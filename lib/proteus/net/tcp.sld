;;; =======================================================================
;;; Proteus Network Library: (proteus net tcp) L4 Transport Layer
;;; Conforms to DSN-38 §1.2 / §5.4 & Issue #1133
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus net tcp)
  (export
    tcp-active-connections
    tcp-send-all
    tcp-recv
    tcp-for-each-chunk
    tcp-pipe!
    tcp-serve-seq
    tcp-serve-concurrent
    run-tcp-seq-cli
    run-tcp-concurrent-cli)
  (import
    (scheme base)
    (scheme write)
    (scheme process-context)
    (srfi 18)
    (srfi 106))
  (include "tcp_impl.scm"))
