;;; =======================================================================
;;; Proteus L7 Example Server: Minimal HTTP/1.1 Server (DSN-38 M1 / #1119 / #1133)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng / proteus --mode=tiered and compiled with proteus --target=elf.
;;; Usage: minimal_http_server [port [max-conns]]
;;; =======================================================================

(import (scheme base)
        (srfi 27)
        (proteus net http))

(define *health-resp* (http-text 200 "OK\n"))
(define *hello-resp* (http-text 200 "Hello from Proteus HTTP/1.1 Server!\n"))

(define (main)
  (random-source-randomize! default-random-source)
  (run-http-server-cli
    (http-router
      (list
        (http-route 'GET "/health"
          (lambda (req) *health-resp*))
        (http-route 'GET "/"
          (lambda (req) *hello-resp*))
        (http-route 'GET "/json"
          (lambda (req)
            (http-json 200
              (list (cons 'status "ok")
                    (cons 'server "proteus-m1")
                    (cons 'nonce (random-integer 1000000))))))))))

(main)
