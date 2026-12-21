;;; =======================================================================
;;; Proteus Network Library Implementation: (proteus net tcp)
;;; L4 Transport Lifecycle, Sequential & SRFI-18 Concurrent Accept Loops
;;; Conforms to DSN-38 §5.4 & Issue #1133
;;; =======================================================================

(define *tcp-active-conns* (make-vector 1 0))
(define *tcp-default-max-active* 4096)
(define *tcp-max-workers* 64)
(define *tcp-chunk-size* 4096)
(define *tcp-worker-init-hook* (make-vector 1 #f))
(define *tcp-shutdown-flag* (make-vector 1 #f))
(define *tcp-tls-wrapper* (make-vector 1 #f))

(cond-expand
  (aarch64
   (define *tcp-ep-ev-size* 16)
   (define *tcp-ep-data-off* 8))
  (else
   (define *tcp-ep-ev-size* 12)
   (define *tcp-ep-data-off* 4)))

(define (tcp-request-shutdown!)
  (vector-set! *tcp-shutdown-flag* 0 #t)
  #t)

(define (tcp-shutdown-requested?)
  (vector-ref *tcp-shutdown-flag* 0))

(define (tcp-reset-shutdown!)
  (vector-set! *tcp-shutdown-flag* 0 #f)
  #t)

;; -----------------------------------------------------------------------
;; L4.5 TLS Stream Abstraction (DSN-38 §5.6 / Issue #1145)
;; Vector: #(%tls-stream inner-peer recv-fn recv-into-fn send-fn close-fn)
;; -----------------------------------------------------------------------

(define (make-tls-stream inner recv-fn recv-into-fn send-fn close-fn)
  (if (not (and (procedure? recv-fn)
                (procedure? recv-into-fn)
                (procedure? send-fn)
                (procedure? close-fn)))
      (error "make-tls-stream: recv/recv-into/send/close must be procedures (CWE-843)" recv-fn))
  (let ((v (make-vector 6 #f)))
    (vector-set! v 0 '%tls-stream)
    (vector-set! v 1 inner)
    (vector-set! v 2 recv-fn)
    (vector-set! v 3 recv-into-fn)
    (vector-set! v 4 send-fn)
    (vector-set! v 5 close-fn)
    v))

(define (tls-stream? x)
  (and (vector? x)
       (= (vector-length x) 6)
       (eq? (vector-ref x 0) '%tls-stream)))

(define (tls-wrap-connection peer hooks)
  (cond
    ((procedure? hooks)
     (let ((wrapped (hooks peer)))
       (if (not (tls-stream? wrapped))
           (error "tls-wrap-connection: wrapper procedure must return a tls-stream (CWE-843)" wrapped))
       wrapped))
    ((and (vector? hooks) (= (vector-length hooks) 4))
     (make-tls-stream peer
                      (vector-ref hooks 0)
                      (vector-ref hooks 1)
                      (vector-ref hooks 2)
                      (vector-ref hooks 3)))
    ((and (list? hooks) (= (length hooks) 4))
     (make-tls-stream peer
                      (car hooks)
                      (cadr hooks)
                      (caddr hooks)
                      (cadddr hooks)))
    (else
     (error "tls-wrap-connection: expected wrapper procedure or 4-element hooks" hooks))))

(define (tcp-set-tls-wrapper! fn)
  (if (and fn (not (procedure? fn)))
      (error "tcp-set-tls-wrapper!: expected procedure or #f (CWE-843)" fn))
  (vector-set! *tcp-tls-wrapper* 0 fn)
  #t)

(define (tcp-tls-wrapper)
  (vector-ref *tcp-tls-wrapper* 0))

(define (%tcp-maybe-wrap-peer peer)
  (let ((w (vector-ref *tcp-tls-wrapper* 0)))
    (if w (w peer) peer)))

(define (tcp-stream-close! peer)
  (if (tls-stream? peer)
      ((vector-ref peer 5))
      (socket-close peer)))

(define (tcp-io-backend)
  (green-io-backend))

(define (tcp-set-io-backend! mode)
  (green-set-io-backend! mode))

(define (%tcp-write-u64-le! bv off val)
  (let loop ((i 0) (v val))
    (if (< i 8)
        (begin
          (bytevector-u8-set! bv (+ off i) (modulo v 256))
          (loop (+ i 1) (quotient v 256))))))

(define (%tcp-sendfile-fallback peer in-fd offset count)
  (if (> offset 0)
      (guard (ex (else #f))
        (sys-lseek in-fd offset 0)))
  (let ((buf (make-bytevector *tcp-chunk-size* 0)))
    (let loop ((sent 0))
      (if (>= sent count)
          sent
          (let* ((rem (- count sent))
                 (want (if (< rem *tcp-chunk-size*) rem *tcp-chunk-size*))
                 (n (sys-read-bv in-fd buf want)))
            (cond
              ((= n -4) (loop sent))
              ((<= n 0) sent)
              (else
               (let* ((chunk (if (= n (bytevector-length buf))
                                 buf
                                 (bytevector-copy buf 0 n)))
                      (w (tcp-send-all peer chunk)))
                 (if (<= w 0)
                     sent
                     (loop (+ sent w)))))))))))

(define (tcp-sendfile peer in-fd offset count)
  (if (or (not (integer? in-fd)) (< in-fd 0))
      (error "tcp-sendfile: invalid input fd" in-fd))
  (if (or (not (integer? offset)) (< offset 0))
      (error "tcp-sendfile: invalid offset" offset))
  (if (or (not (integer? count)) (< count 0))
      (error "tcp-sendfile: invalid count" count))
  (cond
    ((= count 0) 0)
    ((tls-stream? peer)
     (%tcp-sendfile-fallback peer in-fd offset count))
    (else
     (let ((out-fd (socket-fd peer))
           (off-bv (make-bytevector 8 0)))
       (%tcp-write-u64-le! off-bv 0 offset)
       (let loop ((sent 0))
         (if (>= sent count)
             sent
             (let* ((rem (- count sent))
                    (n (sys-sendfile out-fd in-fd off-bv rem)))
               (cond
                 ((> n 0) (loop (+ sent n)))
                 ((= n -4) (loop sent)) ; EINTR
                 ((= n -11) ; EAGAIN
                  (guard (ex (else #f))
                    (green-wait-fd-writable! out-fd))
                  (loop sent))
                 ((and (= sent 0) (or (= n -22) (= n -38))) ; EINVAL / ENOSYS
                  (%tcp-sendfile-fallback peer in-fd offset count))
                 ((= sent 0) n)
                 (else sent)))))))))

(define (tcp-set-worker-init-hook! fn)
  (if (and fn (not (procedure? fn)))
      (error "tcp-set-worker-init-hook!: expected procedure or #f" fn))
  (vector-set! *tcp-worker-init-hook* 0 fn)
  #t)

(define (tcp-active-connections)
  (vector-ref *tcp-active-conns* 0))

(define (%tcp-inc-active!)
  (vector-set! *tcp-active-conns* 0 (+ (vector-ref *tcp-active-conns* 0) 1)))

(define (%tcp-dec-active!)
  (let ((rem (- (vector-ref *tcp-active-conns* 0) 1)))
    (vector-set! *tcp-active-conns* 0 (if (< rem 0) 0 rem))))

(define (tcp-inc-active!) (%tcp-inc-active!))
(define (tcp-dec-active!) (%tcp-dec-active!))
(define (tcp-print-listening! actual-port) (%tcp-print-listening! actual-port))
(define (tcp-parse-cli-args) (%tcp-parse-cli-args))

(define (tcp-send-all peer bv)
  (let ((total (bytevector-length bv)))
    (if (= total 0)
        0
        (if (tls-stream? peer)
            ((vector-ref peer 4) bv 0 total)
            (let loop ((sent 0))
              (if (>= sent total)
                  sent
                  (let* ((slice (if (= sent 0) bv (bytevector-copy bv sent total)))
                         (n (socket-send peer slice)))
                    (if (<= n 0)
                        sent
                        (loop (+ sent n))))))))))

(define (tcp-send-range peer bv offset len)
  (if (tls-stream? peer)
      ((vector-ref peer 4) bv offset len)
      (socket-send-range peer bv offset len)))

(define (tcp-recv peer size)
  (if (tls-stream? peer)
      ((vector-ref peer 2) size)
      (socket-recv peer size)))

(define (tcp-recv-into! peer buf offset maxlen)
  (if (tls-stream? peer)
      ((vector-ref peer 3) buf offset maxlen)
      (socket-recv-into! peer buf offset maxlen)))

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

(define (%tcp-put-u32-le! bv off val)
  (bytevector-u8-set! bv off (modulo val 256))
  (bytevector-u8-set! bv (+ off 1) (modulo (quotient val 256) 256))
  (bytevector-u8-set! bv (+ off 2) (modulo (quotient val 65536) 256))
  (bytevector-u8-set! bv (+ off 3) (modulo (quotient val 16777216) 256)))

(define (%tcp-drain-signal? sigfd sbuf)
  (if (< sigfd 0)
      #f
      (let ((n (sys-read-bv sigfd sbuf 128)))
        (if (> n 0)
            (let ((signo (%tcp-bv-u32-le sbuf 0)))
              (or (= signo *sigint*) (= signo *sigterm*)))
            #f))))

(define (tcp-serve-seq port-arg handler max-conns)
  (guard (ex (else #f)) (sys-ignore-sigpipe!))
  (tcp-reset-shutdown!)
  (let* ((mask (%tcp-make-sigmask #f))
         (old-mask (make-bytevector 8 0))
         (mask-rc (guard (ex (else -1)) (sys-rt-sigprocmask 0 mask old-mask 8)))
         (sigfd (if (>= mask-rc 0)
                    (guard (ex (else -1)) (sys-signalfd4 -1 mask 8 526336)) ; SFD_CLOEXEC | SFD_NONBLOCK
                    -1))
         (epfd (guard (ex (else -1)) (socket-epoll-create)))
         (srv (make-server-socket port-arg))
         (srv-fd (socket-fd srv))
         (actual-port (socket-local-port srv))
         (sbuf (make-bytevector 128 0))
         (ev-bv (make-bytevector *tcp-ep-ev-size* 0))
         (events-bv (make-bytevector (* 4 *tcp-ep-ev-size*) 0)))
    (if (>= epfd 0)
        (begin
          (socket-set-nonblocking! srv #t)
          (%tcp-put-u32-le! ev-bv 0 1) ; EPOLLIN
          (%tcp-put-u32-le! ev-bv *tcp-ep-data-off* srv-fd)
          (socket-epoll-ctl! epfd 1 srv-fd ev-bv)
          (if (>= sigfd 0)
              (begin
                (%tcp-put-u32-le! ev-bv 0 1)
                (%tcp-put-u32-le! ev-bv *tcp-ep-data-off* sigfd)
                (socket-epoll-ctl! epfd 1 sigfd ev-bv)))))
    (%tcp-print-listening! actual-port)
    (dynamic-wind
      (lambda () #f)
      (lambda ()
        (let accept-loop ((handled 0))
          (cond
            ((vector-ref *tcp-shutdown-flag* 0) #t)
            ((and max-conns (>= handled max-conns)) #t)
            ((>= epfd 0)
             (let ((nev (socket-epoll-wait! epfd events-bv 4 100)))
               (cond
                 ((< nev 0)
                  (if (= nev -4)
                      (accept-loop handled)
                      #t))
                 ((= nev 0)
                  (if (%tcp-drain-signal? sigfd sbuf)
                      (begin (tcp-request-shutdown!) #t)
                      (accept-loop handled)))
                 (else
                  (let ev-scan ((i 0) (saw-srv? #f) (saw-sig? #f))
                    (if (>= i nev)
                        (if (or saw-sig? (vector-ref *tcp-shutdown-flag* 0))
                            (begin (tcp-request-shutdown!) #t)
                            (if saw-srv?
                                (let ((peer (socket-try-accept srv)))
                                  (if (not peer)
                                      (accept-loop handled)
                                      (begin
                                        (guard (ex (else #f))
                                          (socket-set-nonblocking! peer #f))
                                        (guard (ex (else #f))
                                          (socket-set-nodelay! peer #t))
                                        (let ((stream (%tcp-maybe-wrap-peer peer)))
                                          (dynamic-wind
                                            (lambda () (%tcp-inc-active!))
                                            (lambda ()
                                              (guard (ex (else #f))
                                                (handler stream)))
                                            (lambda ()
                                              (guard (ex (else #f))
                                                (tcp-stream-close! stream))
                                              (%tcp-dec-active!))))
                                        (accept-loop (+ handled 1)))))
                                (accept-loop handled)))
                        (let ((cfd (%tcp-bv-u32-le events-bv (+ (* i *tcp-ep-ev-size*) *tcp-ep-data-off*))))
                          (cond
                            ((and (>= sigfd 0) (= cfd sigfd))
                             (%tcp-drain-signal? sigfd sbuf)
                             (tcp-request-shutdown!)
                             (ev-scan (+ i 1) saw-srv? #t))
                            ((= cfd srv-fd)
                             (ev-scan (+ i 1) #t saw-sig?))
                            (else
                             (ev-scan (+ i 1) saw-srv? saw-sig?))))))))))
            (else
             (if (%tcp-drain-signal? sigfd sbuf)
                 (begin (tcp-request-shutdown!) #t)
                 (let ((peer (socket-accept srv)))
                   (guard (ex (else #f))
                     (socket-set-nodelay! peer #t))
                   (let ((stream (%tcp-maybe-wrap-peer peer)))
                     (dynamic-wind
                       (lambda () (%tcp-inc-active!))
                       (lambda ()
                         (guard (ex (else #f))
                           (handler stream)))
                       (lambda ()
                         (guard (ex (else #f))
                           (tcp-stream-close! stream))
                         (%tcp-dec-active!))))
                   (accept-loop (+ handled 1))))))))
      (lambda ()
        (if (>= epfd 0) (guard (ex (else #f)) (socket-close-fd! epfd)))
        (if (>= sigfd 0) (guard (ex (else #f)) (sys-close sigfd)))
        (if (>= mask-rc 0) (guard (ex (else #f)) (sys-rt-sigprocmask 2 old-mask #f 8)))
        (guard (ex (else #f)) (socket-close srv))))))

(define (%tcp-spawn-fiber peer handler)
  (%tcp-inc-active!)
  (socket-set-nonblocking! peer #t)
  (guard (ex (else #f))
    (socket-set-nodelay! peer #t))
  (let ((stream (%tcp-maybe-wrap-peer peer)))
    (let ((th (make-thread
                (lambda ()
                  (guard (ex (else #f))
                    (handler stream))
                  (guard (ex (else #f))
                    (tcp-stream-close! stream))
                  (%tcp-dec-active!)
                  #t))))
      (thread-start! th)
      th)))

(define (tcp-serve-concurrent port-arg handler max-conns max-active)
  (guard (ex (else #f)) (sys-ignore-sigpipe!))
  (tcp-reset-shutdown!)
  (let ((cap (if max-active max-active *tcp-default-max-active*)))
    (socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!)
    (let* ((mask (%tcp-make-sigmask #f))
           (old-mask (make-bytevector 8 0))
           (mask-rc (guard (ex (else -1)) (sys-rt-sigprocmask 0 mask old-mask 8)))
           (sigfd (if (>= mask-rc 0)
                      (guard (ex (else -1)) (sys-signalfd4 -1 mask 8 526336)) ; SFD_CLOEXEC | SFD_NONBLOCK
                      -1))
           (srv (make-server-socket port-arg))
           (actual-port (socket-local-port srv))
           (stop-flag (make-vector 1 #f))
           (sbuf (make-bytevector 128 0)))
      (socket-set-nonblocking! srv #t)
      (let ((watcher-th
             (if (>= sigfd 0)
                 (let ((watcher
                        (make-thread
                          (lambda ()
                            (let wloop ()
                              (if (not (vector-ref stop-flag 0))
                                  (let ((n (sys-read-bv sigfd sbuf 128)))
                                    (cond
                                      ((> n 0)
                                       (vector-set! stop-flag 0 #t)
                                       (tcp-request-shutdown!)
                                       (guard (ex (else #f)) (socket-close srv)))
                                      ((= n -4) (wloop))
                                      ((= n -11)
                                       (guard (ex (else #f)) (green-wait-fd-readable! sigfd))
                                       (wloop))
                                      (else
                                       (vector-set! stop-flag 0 #t))))))))))
                   (thread-start! watcher)
                   watcher)
                 #f)))
        (%tcp-print-listening! actual-port)
        (dynamic-wind
          (lambda () #f)
          (lambda ()
            (let accept-loop ((handled 0) (threads '()))
              (cond
                ((or (vector-ref stop-flag 0) (vector-ref *tcp-shutdown-flag* 0))
                 (vector-set! stop-flag 0 #t)
                 (guard (ex (else #f)) (socket-close srv))
                 (let drain ((i 0))
                   (if (and (> (vector-ref *tcp-active-conns* 0) 0) (< i 500))
                       (begin
                         (guard (ex (else #f)) (thread-yield!))
                         (guard (ex (else #f)) (%tcp-sleep-ms 10))
                         (drain (+ i 1)))))
                 #t)
                ((and max-conns (>= handled max-conns))
                 (vector-set! stop-flag 0 #t)
                 (for-each (lambda (th) (guard (ex (else #f)) (thread-join! th))) threads)
                 (guard (ex (else #f)) (socket-close srv))
                 #t)
                (else
                 (let ((peer (guard (ex (else #f)) (socket-accept srv))))
                   (cond
                     ((or (vector-ref stop-flag 0) (vector-ref *tcp-shutdown-flag* 0) (not peer))
                      (accept-loop handled threads))
                     ((>= (vector-ref *tcp-active-conns* 0) cap)
                      (guard (ex (else #f)) (socket-close peer))
                      (accept-loop (if max-conns (+ handled 1) 0) threads))
                     (else
                      (let ((th (%tcp-spawn-fiber peer handler)))
                        (if max-conns
                            (accept-loop (+ handled 1) (cons th threads))
                            (accept-loop 0 '()))))))))))
          (lambda ()
            (vector-set! stop-flag 0 #t)
            (if (>= sigfd 0) (guard (ex (else #f)) (sys-close sigfd)))
            (if watcher-th (guard (ex (else #f)) (thread-join! watcher-th)))
            (if (>= mask-rc 0) (guard (ex (else #f)) (sys-rt-sigprocmask 2 old-mask #f 8)))
            (guard (ex (else #f)) (socket-close srv))))))))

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
      ((vector-ref stop-flag 0)
       (let wait-inflight ((i 0))
         (if (and (> (vector-ref *tcp-active-conns* 0) 0) (< i 50))
             (begin
               (guard (ex (else #f)) (%tcp-sleep-ms 10))
               (wait-inflight (+ i 1)))))
       (guard (ex (else #f)) (socket-close srv))
       (guard (ex (else #f)) (sys-close w-sigfd))
       #t)
      ((and max-conns (>= handled max-conns))
       (for-each (lambda (th) (guard (ex (else #f)) (thread-join! th))) threads)
       (vector-set! stop-flag 0 #t)
       (guard (ex (else #f)) (sys-close w-sigfd))
       (guard (ex (else #f)) (socket-close srv))
       #t)
      (else
       (let ((peer (guard (ex (else #f)) (socket-accept srv))))
         (cond
           ((or (vector-ref stop-flag 0) (not peer))
            (if (not (vector-ref stop-flag 0))
                (if (guard (ex (else #t)) (begin (socket-local-port srv) #f))
                    (vector-set! stop-flag 0 #t)))
            (accept-loop handled threads))
           ((>= (vector-ref *tcp-active-conns* 0) cap)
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
           (vector-set! *tcp-active-conns* 0 0)
           (let ((hk (vector-ref *tcp-worker-init-hook* 0)))
             (if (procedure? hk) (hk)))
           (let* ((w-sigfd (sys-signalfd4 -1 worker-mask 8 526336)) ; SFD_CLOEXEC | SFD_NONBLOCK
                  (_ (if (< w-sigfd 0) (error "worker signalfd4 failed" w-sigfd)))
                  (srv (make-server-socket-reuseport (number->string actual-port)))
                  (_ (socket-set-nonblocking! srv #t))
                  (_ (socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!))
                  (stop-flag (make-vector 1 #f))
                  (sbuf (make-bytevector 128 0))
                  (watcher
                   (make-thread
                     (lambda ()
                       (let wloop ()
                         (if (not (vector-ref stop-flag 0))
                             (let ((n (sys-read-bv w-sigfd sbuf 128)))
                               (cond
                                 ((> n 0)
                                  (vector-set! stop-flag 0 #t)
                                  (guard (ex (else #f)) (socket-close srv)))
                                 ((= n -4)
                                  (wloop))
                                 ((= n -11)
                                  (green-wait-fd-readable! w-sigfd)
                                  (wloop))
                                 (else
                                  (vector-set! stop-flag 0 #t)))))))))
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
  (guard (ex (else #f)) (sys-ignore-sigpipe!))
  (tcp-reset-shutdown!)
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
