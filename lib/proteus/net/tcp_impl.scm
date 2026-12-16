;;; =======================================================================
;;; Proteus Network Library Implementation: (proteus net tcp)
;;; L4 Transport Lifecycle, Sequential & SRFI-18 Concurrent Accept Loops
;;; Conforms to DSN-38 §5.4 & Issue #1133
;;; =======================================================================

(define *tcp-active-conns* (cons 0 '()))
(define *tcp-default-max-active* 4096)
(define *tcp-chunk-size* 4096)

(define (tcp-active-connections)
  (car *tcp-active-conns*))

(define (%tcp-inc-active!)
  (set-car! *tcp-active-conns* (+ (car *tcp-active-conns*) 1)))

(define (%tcp-dec-active!)
  (let ((rem (- (car *tcp-active-conns*) 1)))
    (set-car! *tcp-active-conns* (if (< rem 0) 0 rem))))

(define (tcp-send-all peer bv)
  (let ((total (bytevector-length bv)))
    (if (= total 0)
        0
        (let loop ((sent 0))
          (if (>= sent total)
              sent
              (let* ((slice (if (= sent 0) bv (bytevector-copy bv sent total)))
                     (n (socket-send peer slice)))
                (if (<= n 0)
                    sent
                    (loop (+ sent n)))))))))

(define (tcp-recv peer size)
  (socket-recv peer size))

(define (tcp-for-each-chunk peer proc)
  (guard (ex (else #f))
    (let loop ()
      (let ((chunk (socket-recv peer *tcp-chunk-size*)))
        (if (> (bytevector-length chunk) 0)
            (begin
              (proc chunk)
              (loop)))))))

(define (tcp-pipe! in-peer out-peer)
  (tcp-for-each-chunk
    in-peer
    (lambda (chunk)
      (tcp-send-all out-peer chunk))))

(define (%tcp-print-listening! actual-port)
  (display "LISTENING ")
  (display actual-port)
  (newline)
  (flush-output-port))

(define (tcp-serve-seq port-arg handler max-conns)
  (let* ((srv (make-server-socket port-arg))
         (actual-port (socket-local-port srv)))
    (%tcp-print-listening! actual-port)
    (dynamic-wind
      (lambda () #f)
      (lambda ()
        (let accept-loop ((handled 0))
          (if (and max-conns (>= handled max-conns))
              #t
              (let ((peer (socket-accept srv)))
                (guard (ex (else #f))
                  (socket-set-nodelay! peer #t))
                (dynamic-wind
                  (lambda () (%tcp-inc-active!))
                  (lambda ()
                    (guard (ex (else #f))
                      (handler peer)))
                  (lambda ()
                    (guard (ex (else #f))
                      (socket-close peer))
                    (%tcp-dec-active!)))
                (accept-loop (+ handled 1))))))
      (lambda ()
        (guard (ex (else #f))
          (socket-close srv))))))

(define (%tcp-spawn-fiber peer handler)
  (%tcp-inc-active!)
  (socket-set-nonblocking! peer #t)
  (guard (ex (else #f))
    (socket-set-nodelay! peer #t))
  (let ((th (make-thread
              (lambda ()
                (guard (ex (else #f))
                  (handler peer))
                (guard (ex (else #f))
                  (socket-close peer))
                (%tcp-dec-active!)
                #t))))
    (thread-start! th)
    th))

(define (tcp-serve-concurrent port-arg handler max-conns max-active)
  (let ((cap (if max-active max-active *tcp-default-max-active*)))
    (socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!)
    (let* ((srv (make-server-socket port-arg))
           (actual-port (socket-local-port srv)))
      (socket-set-nonblocking! srv #t)
      (%tcp-print-listening! actual-port)
      (let accept-loop ((handled 0) (threads '()))
        (if (and max-conns (>= handled max-conns))
            (begin
              (for-each (lambda (th) (guard (ex (else #f)) (thread-join! th))) threads)
              (guard (ex (else #f)) (socket-close srv))
              #t)
            (let ((peer (socket-accept srv)))
              (if (>= (car *tcp-active-conns*) cap)
                  (begin
                    (guard (ex (else #f)) (socket-close peer))
                    (accept-loop (if max-conns (+ handled 1) 0) threads))
                  (let ((th (%tcp-spawn-fiber peer handler)))
                    (if max-conns
                        (accept-loop (+ handled 1) (cons th threads))
                        (accept-loop 0 '()))))))))))

(define (%tcp-parse-cli-args)
  (let* ((args (command-line))
         (port-arg (if (and (pair? args) (pair? (cdr args)))
                       (cadr args)
                       "8080"))
         (max-conns (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
                        (string->number (caddr args))
                        #f)))
    (cons port-arg max-conns)))

(define (run-tcp-seq-cli handler)
  (let ((cfg (%tcp-parse-cli-args)))
    (tcp-serve-seq (car cfg) handler (cdr cfg))))

(define (run-tcp-concurrent-cli handler max-active)
  (let ((cfg (%tcp-parse-cli-args)))
    (tcp-serve-concurrent (car cfg) handler (cdr cfg) max-active)))
