;;; =======================================================================
;;; Proteus Network Library Implementation: (proteus net tcp)
;;; L4 Transport Lifecycle, Sequential & SRFI-18 Concurrent Accept Loops
;;; Conforms to DSN-38 §5.4 & Issue #1133
;;; =======================================================================

(define *tcp-active-conns* (cons 0 '()))
(define *tcp-default-max-active* 4096)
(define *tcp-max-workers* 64)
(define *tcp-chunk-size* 4096)
(define *tcp-worker-init-hook* (cons #f '()))

(define (tcp-set-worker-init-hook! fn)
  (if (and fn (not (procedure? fn)))
      (error "tcp-set-worker-init-hook!: expected procedure or #f" fn))
  (set-car! *tcp-worker-init-hook* fn)
  #t)

(define (tcp-active-connections)
  (car *tcp-active-conns*))

(define (%tcp-inc-active!)
  (set-car! *tcp-active-conns* (+ (car *tcp-active-conns*) 1)))

(define (%tcp-dec-active!)
  (let ((rem (- (car *tcp-active-conns*) 1)))
    (set-car! *tcp-active-conns* (if (< rem 0) 0 rem))))

(define (tcp-inc-active!) (%tcp-inc-active!))
(define (tcp-dec-active!) (%tcp-dec-active!))
(define (tcp-print-listening! actual-port) (%tcp-print-listening! actual-port))
(define (tcp-parse-cli-args) (%tcp-parse-cli-args))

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

(define (tcp-send-range peer bv offset len)
  (socket-send-range peer bv offset len))

(define (tcp-recv peer size)
  (socket-recv peer size))

(define (tcp-recv-into! peer buf offset maxlen)
  (socket-recv-into! peer buf offset maxlen))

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

(define (%tcp-parse-pos-int s)
  (let ((n (string->number s)))
    (if (and n (integer? n) (exact? n) (> n 0))
        n
        #f)))

(define (%tcp-cli-fail msg)
  (let ((ep (current-error-port)))
    (display msg ep)
    (newline ep)
    (flush-output-port ep))
  (exit 1))

(define (%tcp-str-prefix? s prefix)
  (let ((ls (string-length s))
        (lp (string-length prefix)))
    (and (>= ls lp)
         (string=? (substring s 0 lp) prefix))))

(define (%tcp-parse-workers-val raw)
  (let ((w (%tcp-parse-pos-int raw)))
    (if (or (not w) (> w *tcp-max-workers*))
        (%tcp-cli-fail (string-append "proteus net: --workers must be an integer between 1 and "
                                      (number->string *tcp-max-workers*)))
        w)))

;; Returns #(port-arg max-conns workers)
(define (%tcp-parse-cli-args)
  (let ((args (command-line)))
    (let loop ((xs (if (pair? args) (cdr args) '()))
               (pos '())
               (workers 1))
      (if (null? xs)
          (let* ((ps (reverse pos))
                 (npos (length ps)))
            (if (> npos 2)
                (%tcp-cli-fail "proteus net: unexpected extra positional arguments")
                (let* ((port-arg (if (>= npos 1) (car ps) "8080"))
                       (max-conns (if (= npos 2)
                                      (let ((m (%tcp-parse-pos-int (cadr ps))))
                                        (if m
                                            m
                                            (%tcp-cli-fail (string-append "proteus net: invalid max-conns: " (cadr ps)))))
                                      #f)))
                  (vector port-arg max-conns workers))))
          (let ((a (car xs)))
            (cond
              ((string=? a "--workers")
               (if (not (pair? (cdr xs)))
                   (%tcp-cli-fail "proteus net: --workers requires a numeric argument")
                   (loop (cddr xs) pos (%tcp-parse-workers-val (cadr xs)))))
              ((%tcp-str-prefix? a "--workers=")
               (loop (cdr xs) pos (%tcp-parse-workers-val (substring a 10 (string-length a)))))
              ((and (> (string-length a) 0) (char=? (string-ref a 0) #\-))
               (%tcp-cli-fail (string-append "proteus net: unknown option: " a)))
              (else
               (loop (cdr xs) (cons a pos) workers))))))))

(define (%tcp-bv-u32-le bv off)
  (+ (bytevector-u8-ref bv off)
     (+ (* (bytevector-u8-ref bv (+ off 1)) 256)
        (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
           (* (bytevector-u8-ref bv (+ off 3)) 16777216)))))

(define (%tcp-make-sigmask include-sigchld?)
  ;; 8-byte LE sigset_t: SIGINT(2)->byte0=2, SIGTERM(15)->byte1=64, SIGCHLD(17)->byte2=1
  (let ((bv (make-bytevector 8 0)))
    (bytevector-u8-set! bv 0 2)
    (bytevector-u8-set! bv 1 64)
    (if include-sigchld?
        (bytevector-u8-set! bv 2 1))
    bv))

(define (%tcp-sleep-ms ms)
  (let ((req (make-bytevector 16 0))
        (rem (make-bytevector 16 0))
        (nsec (* ms 1000000)))
    (bytevector-u8-set! req 8 (modulo nsec 256))
    (bytevector-u8-set! req 9 (modulo (quotient nsec 256) 256))
    (bytevector-u8-set! req 10 (modulo (quotient nsec 65536) 256))
    (bytevector-u8-set! req 11 (modulo (quotient nsec 16777216) 256))
    (sys-nanosleep req rem)))

(define (%tcp-remove-pid pid-val pids)
  (let loop ((xs pids) (acc '()))
    (if (null? xs)
        (reverse acc)
        (if (= (car xs) pid-val)
            (loop (cdr xs) acc)
            (loop (cdr xs) (cons (car xs) acc))))))

(define (%tcp-terminate-workers! live-pids)
  (let sig-loop ((ps live-pids))
    (if (pair? ps)
        (begin
          (guard (ex (else #f))
            (process-kill (car ps) *sigterm*))
          (sig-loop (cdr ps)))))
  (let wait-loop ((rem live-pids) (tries 0))
    (if (null? rem)
        #t
        (let ((r (guard (ex (else (cons -1 #f)))
                   (process-waitpid -1 *wnohang*))))
          (let ((rpid (car r)))
            (cond
              ((> rpid 0)
               (wait-loop (%tcp-remove-pid rpid rem) tries))
              ((< tries 200)
               (%tcp-sleep-ms 10)
               (wait-loop rem (+ tries 1)))
              (else
               (let kill-loop ((ks rem))
                 (if (pair? ks)
                     (begin
                       (guard (ex (else #f))
                         (process-kill (car ks) *sigkill*))
                       (kill-loop (cdr ks)))))
               (let reap-loop ((rs rem))
                 (if (pair? rs)
                     (begin
                       (guard (ex (else #f))
                         (process-waitpid (car rs)))
                       (reap-loop (cdr rs))))))))))))

(define (%tcp-run-worker-accept-loop srv handler max-conns cap stop-flag w-sigfd)
  (let accept-loop ((handled 0) (threads '()))
    (cond
      ((car stop-flag)
       (let wait-inflight ((i 0))
         (if (and (> (car *tcp-active-conns*) 0) (< i 50))
             (begin
               (guard (ex (else #f)) (%tcp-sleep-ms 10))
               (wait-inflight (+ i 1)))))
       (guard (ex (else #f)) (socket-close srv))
       (guard (ex (else #f)) (sys-close w-sigfd))
       #t)
      ((and max-conns (>= handled max-conns))
       (for-each (lambda (th) (guard (ex (else #f)) (thread-join! th))) threads)
       (set-car! stop-flag #t)
       (guard (ex (else #f)) (sys-close w-sigfd))
       (guard (ex (else #f)) (socket-close srv))
       #t)
      (else
       (let ((peer (guard (ex (else #f)) (socket-accept srv))))
         (cond
           ((or (car stop-flag) (not peer))
            (if (not (car stop-flag))
                (if (guard (ex (else #t)) (begin (socket-local-port srv) #f))
                    (set-car! stop-flag #t)))
            (accept-loop handled threads))
           ((>= (car *tcp-active-conns*) cap)
            (guard (ex (else #f)) (socket-close peer))
            (accept-loop (if max-conns (+ handled 1) 0) threads))
           (else
            (let ((th (%tcp-spawn-fiber peer handler)))
              (if max-conns
                  (accept-loop (+ handled 1) (cons th threads))
                  (accept-loop 0 '()))))))))))

(define (%tcp-worker-main master-pid actual-port handler max-conns cap srv0 rfd wfd worker-mask)
  (let ((ok?
         (guard (ex
                 (else
                  (let ((err-bv (make-bytevector 1 69)))
                    (guard (ex2 (else #f)) (sys-write-bv wfd err-bv 1))
                    (guard (ex2 (else #f)) (sys-close wfd)))
                  (exit 1)
                  #f))
           ;; PR_SET_PDEATHSIG = 1, SIGTERM = 15 (atomic parent-death guard)
           (sys-prctl 1 *sigterm* 0 0 0)
           (if (not (= (parent-pid) master-pid))
               (exit 0))
           (sys-close rfd)
           (guard (ex (else #f)) (socket-close srv0))
           (sys-rt-sigprocmask 2 worker-mask #f 8) ; SIG_SETMASK = 2
           (green-reset-epoll-after-fork!)
           (set-car! *tcp-active-conns* 0)
           (let ((hk (car *tcp-worker-init-hook*)))
             (if (procedure? hk) (hk)))
           (let* ((w-sigfd (sys-signalfd4 -1 worker-mask 8 526336)) ; SFD_CLOEXEC | SFD_NONBLOCK
                  (_ (if (< w-sigfd 0) (error "worker signalfd4 failed" w-sigfd)))
                  (srv (make-server-socket-reuseport (number->string actual-port)))
                  (_ (socket-set-nonblocking! srv #t))
                  (_ (socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!))
                  (stop-flag (cons #f '()))
                  (sbuf (make-bytevector 128 0))
                  (watcher
                   (make-thread
                     (lambda ()
                       (let wloop ()
                         (if (not (car stop-flag))
                             (let ((n (sys-read-bv w-sigfd sbuf 128)))
                               (cond
                                 ((> n 0)
                                  (set-car! stop-flag #t)
                                  (guard (ex (else #f)) (socket-close srv)))
                                 ((= n -4)
                                  (wloop))
                                 ((= n -11)
                                  (green-wait-fd-readable! w-sigfd)
                                  (wloop))
                                 (else
                                  (set-car! stop-flag #t)))))))))
                  (ready-bv (make-bytevector 1 82))) ; 'R'
             (thread-start! watcher)
             (sys-write-bv wfd ready-bv 1)
             (sys-close wfd)
             (%tcp-run-worker-accept-loop srv handler max-conns cap stop-flag w-sigfd)
             #t))))
    (exit (if ok? 0 1))))

(define (%tcp-wait-workers-ready! rfd live-pids workers)
  (sys-fcntl rfd 4 2048) ; F_SETFL O_NONBLOCK
  (let ((ch-bv (make-bytevector 1 0)))
    (let loop ((ready 0) (rem live-pids) (spins 0))
      (cond
        ((= ready workers)
         (cons #t rem))
        ((null? rem)
         (cons #f rem))
        ((>= spins 4000)
         (cons #f rem))
        (else
         (let ((n (sys-read-bv rfd ch-bv 1)))
           (cond
             ((= n 1)
              (if (= (bytevector-u8-ref ch-bv 0) 82)
                  (loop (+ ready 1) rem spins)
                  (cons #f rem)))
             ((= n -4)
              (loop ready rem spins))
             ((= n -11)
              (let ((st (guard (ex (else (cons 0 #f))) (process-waitpid -1 *wnohang*))))
                (if (> (car st) 0)
                    (cons #f (%tcp-remove-pid (car st) rem))
                    (begin
                      (%tcp-sleep-ms 5)
                      (loop ready rem (+ spins 1))))))
             (else
              (cons #f rem)))))))))

(define (tcp-serve-concurrent-workers port-arg handler max-conns max-active workers)
  (if (or (not (integer? workers)) (not (exact? workers)) (< workers 1) (> workers *tcp-max-workers*))
      (error "tcp-serve-concurrent-workers: workers must be exact integer 1..64" workers))
  (if (= workers 1)
      (tcp-serve-concurrent port-arg handler max-conns max-active)
      (let* ((cap (if max-active max-active *tcp-default-max-active*))
             (master-mask (%tcp-make-sigmask #t))
             (worker-mask (%tcp-make-sigmask #f))
             (old-mask (make-bytevector 8 0))
             (mask-rc (sys-rt-sigprocmask 0 master-mask old-mask 8))) ; SIG_BLOCK = 0
        (if (< mask-rc 0)
            (raise (list 'file-error "tcp-serve-concurrent-workers: sigprocmask failed" mask-rc)))
        (let* ((master-pid (pid))
               (srv0 (make-server-socket-reuseport port-arg))
               (actual-port (socket-local-port srv0))
               (pfd-bv (make-bytevector 8 0))
               (prc (sys-pipe2 pfd-bv 524288))) ; O_CLOEXEC
          (if (< prc 0)
              (begin
                (guard (ex (else #f)) (socket-close srv0))
                (sys-rt-sigprocmask 2 old-mask #f 8)
                (raise (list 'file-error "tcp-serve-concurrent-workers: pipe2 failed" prc))))
          (let ((rfd (%tcp-bv-u32-le pfd-bv 0))
                (wfd (%tcp-bv-u32-le pfd-bv 4)))
            (let spawn-loop ((i 0) (pids '()))
              (if (< i workers)
                  (let ((cpid (guard (ex (else -1)) (process-fork))))
                    (cond
                      ((< cpid 0)
                       (sys-close rfd)
                       (sys-close wfd)
                       (guard (ex (else #f)) (socket-close srv0))
                       (%tcp-terminate-workers! (reverse pids))
                       (sys-rt-sigprocmask 2 old-mask #f 8)
                       (raise (list 'file-error "tcp-serve-concurrent-workers: fork failed" i)))
                      ((= cpid 0)
                       (%tcp-worker-main master-pid actual-port handler max-conns cap srv0 rfd wfd worker-mask))
                      (else
                       (spawn-loop (+ i 1) (cons cpid pids)))))
                  (let ((spawned (reverse pids)))
                    (sys-close wfd)
                    (let* ((res (%tcp-wait-workers-ready! rfd spawned workers))
                           (ok? (car res))
                           (live0 (cdr res)))
                      (sys-close rfd)
                      (guard (ex (else #f)) (socket-close srv0))
                      (if (not ok?)
                          (begin
                            (%tcp-terminate-workers! live0)
                            (sys-rt-sigprocmask 2 old-mask #f 8)
                            (exit 1)))
                      (%tcp-print-listening! actual-port)
                      (let ((m-sigfd (sys-signalfd4 -1 master-mask 8 524288)) ; SFD_CLOEXEC blocking
                            (sbuf (make-bytevector 128 0)))
                        (if (< m-sigfd 0)
                            (begin
                              (%tcp-terminate-workers! live0)
                              (sys-rt-sigprocmask 2 old-mask #f 8)
                              (exit 1)))
                        (let super-loop ((live live0) (exit-code 0))
                          (if (null? live)
                              (begin
                                (sys-close m-sigfd)
                                (sys-rt-sigprocmask 2 old-mask #f 8)
                                (if (= exit-code 0) #t (exit exit-code)))
                              (let ((n (sys-read-bv m-sigfd sbuf 128)))
                                (cond
                                  ((= n -4)
                                   (super-loop live exit-code))
                                  ((< n 0)
                                   (%tcp-terminate-workers! live)
                                   (sys-close m-sigfd)
                                   (sys-rt-sigprocmask 2 old-mask #f 8)
                                   (exit 1))
                                  (else
                                   (let ((signo (%tcp-bv-u32-le sbuf 0)))
                                     (cond
                                       ((or (= signo *sigint*) (= signo *sigterm*))
                                        (%tcp-terminate-workers! live)
                                        (sys-close m-sigfd)
                                        (sys-rt-sigprocmask 2 old-mask #f 8)
                                        (exit 0))
                                       ((= signo *sigchld*)
                                        (let reap-all ((cur-live live) (cur-code exit-code))
                                          (let ((st (guard (ex (else (cons -1 #f)))
                                                      (process-waitpid -1 *wnohang*))))
                                            (let ((rpid (car st))
                                                  (rcode (cdr st)))
                                              (if (> rpid 0)
                                                  (let ((next-live (%tcp-remove-pid rpid cur-live))
                                                        (next-code (if (and (integer? rcode) (not (= rcode 0))) 1 cur-code)))
                                                    (if (not (= next-code 0))
                                                        (begin
                                                          (%tcp-terminate-workers! next-live)
                                                          (sys-close m-sigfd)
                                                          (sys-rt-sigprocmask 2 old-mask #f 8)
                                                          (exit next-code))
                                                        (reap-all next-live next-code)))
                                                  (super-loop cur-live cur-code))))))
                                       (else
                                        (super-loop live exit-code)))))))))))))))))))

(define (run-tcp-seq-cli handler)
  (let ((cfg (%tcp-parse-cli-args)))
    (tcp-serve-seq (vector-ref cfg 0) handler (vector-ref cfg 1))))

(define (run-tcp-concurrent-cli handler max-active)
  (let ((cfg (%tcp-parse-cli-args)))
    (tcp-serve-concurrent-workers (vector-ref cfg 0) handler (vector-ref cfg 1) max-active (vector-ref cfg 2))))
