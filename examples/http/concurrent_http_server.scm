;;; =======================================================================
;;; Proteus L7 Example Server: M2 Concurrent HTTP/1.1 Server (DSN-38 M2 / #1127 / #1133)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng / proteus --mode=tiered and compiled with proteus --target=elf.
;;; Usage: concurrent_http_server [port [max-conns]] [--workers N]
;;; =======================================================================

(import (scheme base)
        (srfi 27)
        (srfi 170)
        (proteus net tcp)
        (proteus net http))

(define *health-resp* (http-text 200 "OK\n"))
(define *hello-resp* (http-text 200 "Hello from Proteus Concurrent HTTP/1.1 Server!\n"))

(define (handle-info req)
  (http-json 200
    (list (cons 'status "ok")
          (cons 'server "proteus-m2")
          (cons 'worker_pid (pid))
          (cons 'active_conns (tcp-active-connections))
          (cons 'nonce (random-integer 1000000)))))

(define (main)
  (random-source-randomize! default-random-source)
  (tcp-set-worker-init-hook!
    (lambda ()
      (random-source-randomize! default-random-source)))
  (run-http-concurrent-cli
    (http-router
      (list
        (http-route 'GET "/health"
          (lambda (req) *health-resp*))
        (http-route 'GET "/"
          (lambda (req) *hello-resp*))
        (http-route 'GET "/json" handle-info)
        (http-route 'GET "/api/info" handle-info)
        (http-route 'POST "/echo"
          (lambda (req)
            (let ((body (http-request-body req)))
              (if body
                  (http-text 200 body)
                  (http-response-close 400 "text/plain; charset=utf-8" "Bad Request\n")))))))
    #f))

(main)
