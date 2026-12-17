;;; =======================================================================
;;; Proteus Network Libraries Registry: (proteus net tcp) & (proteus net http)
;;; Strictly separated from R7RS/SRFI registry (interpreter_large_libs.scm).
;;; Conforms to Issue #1133
;;; =======================================================================

(define (%build-proteus-net-tcp-bindings)
  (list
    (cons 'tcp-active-connections (lambda () (tcp-active-connections)))
    (cons 'tcp-send-all tcp-send-all)
    (cons 'tcp-recv tcp-recv)
    (cons 'tcp-for-each-chunk tcp-for-each-chunk)
    (cons 'tcp-pipe! tcp-pipe!)
    (cons 'tcp-serve-seq tcp-serve-seq)
    (cons 'tcp-serve-concurrent tcp-serve-concurrent)
    (cons 'tcp-serve-concurrent-workers tcp-serve-concurrent-workers)
    (cons 'tcp-set-worker-init-hook! (lambda (fn) (tcp-set-worker-init-hook! fn)))
    (cons 'run-tcp-seq-cli run-tcp-seq-cli)
    (cons 'run-tcp-concurrent-cli run-tcp-concurrent-cli)))

(%eval-register-library! '(proteus net tcp) %build-proteus-net-tcp-bindings)

(define (%build-proteus-net-http-bindings)
  (list
    (cons 'http-serve-seq http-serve-seq)
    (cons 'http-serve-concurrent http-serve-concurrent)
    (cons 'http-serve-concurrent-workers http-serve-concurrent-workers)
    (cons 'run-http-server-cli run-http-server-cli)
    (cons 'run-http-concurrent-cli run-http-concurrent-cli)
    (cons 'http-route http-route)
    (cons 'http-router http-router)
    (cons 'http-request-method=? http-request-method=?)
    (cons 'http-request-path=? http-request-path=?)
    (cons 'http-request-path http-request-path)
    (cons 'http-request-content-length http-request-content-length)
    (cons 'http-request-body http-request-body)
    (cons 'http-response http-response)
    (cons 'http-response-close http-response-close)
    (cons 'http-text http-text)
    (cons 'http-json http-json)
    (cons 'get-rfc9110-date-bv (lambda () (get-rfc9110-date-bv)))))

(%eval-register-library! '(proteus net http) %build-proteus-net-http-bindings)
