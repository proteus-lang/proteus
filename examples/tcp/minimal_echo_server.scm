;;; =======================================================================
;;; Proteus L4 Example Server: Minimal TCP Echo Server (DSN-38 M1 / #1116)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng and compiled with proteus --target=elf.
;;; Usage: minimal_echo_server [port [max-conns]]
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme process-context)
        (srfi 106))

(define (serve-client peer)
  (guard (ex
          (else #f))
    (let loop ()
      (let ((chunk (socket-recv peer 4096)))
        (if (> (bytevector-length chunk) 0)
            (begin
              (socket-send peer chunk)
              (loop)))))))

(define (run-echo-server port-arg max-conns)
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
            (guard (ex (else (socket-close peer)))
              (serve-client peer)
              (socket-close peer))
            (accept-loop (+ handled 1)))))))

(define (main)
  (let* ((args (command-line))
         (port-arg (if (and (pair? args) (pair? (cdr args)))
                       (cadr args)
                       "8080"))
         (max-conns (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
                        (string->number (caddr args))
                        #f)))
    (run-echo-server port-arg max-conns)))

(main)
