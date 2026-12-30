;;; =======================================================================
;;; Proteus Network Library: (proteus net http) L7 HTTP/1.1 Protocol Layer
;;; Conforms to DSN-38 §1.2 / §5.5 & Issue #1133
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus net http)
  (export
    http-serve-seq
    http-serve-concurrent
    http-serve-concurrent-workers
    run-http-server-cli
    run-http-concurrent-cli
    http-route
    http-router
    http-request-method=?
    http-request-path=?
    http-request-path
    http-request-content-length
    http-request-chunked?
    http-request-body
    http-response
    http-response-close
    http-response-chunked
    http-static-response
    make-http-static-responder
    http-encode-chunked-body
    http-file-response
    http-static-handler
    http-text
    http-json
    get-rfc9110-date-bv)
  (import
    (scheme base)
    (scheme cxr)
    (scheme write)
    (scheme process-context)
    (scheme json)
    (srfi 19)
    (srfi 106)
    (srfi 170)
    (srfi 207)
    (proteus net tcp))
  (include "http_impl.scm"))
