;;; =======================================================================
;;; Proteus Standard Library: Subprocess Output Capture, Parallel Runner
;;; & Safe Filesystem Helpers ((proteus process))
;;; Conforms to Issue #1108 & DSN-38 Zero-libc Architecture
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Kernel Constants & Binary Layout Helpers
;; -----------------------------------------------------------------------

(define *proc-o-rdonly* 0)
(define *proc-o-cloexec* 524288)
(define *proc-o-nonblock* 2048)
(define *proc-f-getfl* 3)
(define *proc-f-setfl* 4)
(define *proc-epoll-cloexec* 524288)
(define *proc-epoll-ctl-add* 1)
(define *proc-epoll-ctl-del* 2)
(define *proc-epollin* 1)
(define *proc-epollout* 4)
(define *proc-epollerr* 8)
(define *proc-epollhup* 16)
(define *proc-epollrdhup* 8192)
(define *proc-eintr* -4)
(define *proc-eagain* -11)
(define *proc-epipe* -32)
(define *proc-eexist* -17)
(define *proc-sigkill* 9)
(define *proc-sigterm* 15)
(define *proc-sigpipe-bit* 16) ; byte 1 bit 4 = signal 13 (SIGPIPE)
(define *proc-sfd-cloexec-nonblock* 526336)
(define *proc-default-max-output* 16777216) ; 16 MiB
(define *proc-max-workers* 64)
(define *proc-default-max-depth* 64)
(define *proc-read-chunk-size* 16384)

(cond-expand
  ((or aarch64 arm64)
   (define *proc-epoll-ev-size* 16)
   (define *proc-epoll-data-off* 8))
  (else
   (define *proc-epoll-ev-size* 12)
   (define *proc-epoll-data-off* 4)))

(define (%proc-bv-u32-le bv off)
  (let ((b0 (bytevector-u8-ref bv off))
        (b1 (bytevector-u8-ref bv (+ off 1)))
        (b2 (bytevector-u8-ref bv (+ off 2)))
        (b3 (bytevector-u8-ref bv (+ off 3))))
    (+ (+ b0 (* b1 256))
       (+ (* b2 65536) (* b3 16777216)))))

(define (%proc-bv-u32-le-set! bv off val)
  (bytevector-u8-set! bv off (modulo val 256))
  (bytevector-u8-set! bv (+ off 1) (modulo (quotient val 256) 256))
  (bytevector-u8-set! bv (+ off 2) (modulo (quotient val 65536) 256))
  (bytevector-u8-set! bv (+ off 3) (modulo (quotient val 16777216) 256)))

(define (%proc-bv-u64-le bv off)
  (+ (%proc-bv-u32-le bv off)
     (* (%proc-bv-u32-le bv (+ off 4)) 4294967296)))

(define (%proc-bv-u64-le-set! bv off val)
  (let ((lo (modulo val 4294967296))
        (hi (quotient val 4294967296)))
    (%proc-bv-u32-le-set! bv off lo)
    (%proc-bv-u32-le-set! bv (+ off 4) hi)))

(define (%proc-now-ns)
  (%posix-monotonic-ns))

(define (%proc-set-nonblock! fd)
  (let ((flags (sys-fcntl fd *proc-f-getfl* 0)))
    (if (< flags 0)
        flags
        (sys-fcntl fd *proc-f-setfl* (bitwise-ior flags *proc-o-nonblock*)))))

(define (%proc-make-pipe)
  (let* ((fds (make-bytevector 8 0))
         (rc (sys-pipe2 fds *proc-o-cloexec*)))
    (if (< rc 0)
        (error "process-run: sys-pipe2 failed" rc)
        (cons (%proc-bv-u32-le fds 0) (%proc-bv-u32-le fds 4)))))

(define (%proc-safe-close! fd)
  (if (and (integer? fd) (>= fd 0))
      (guard (ex (else #f))
        (sys-close fd))))

(define (%proc-epoll-ctl! epfd op fd events)
  (let ((ev (make-bytevector *proc-epoll-ev-size* 0)))
    (%proc-bv-u32-le-set! ev 0 events)
    (%proc-bv-u64-le-set! ev *proc-epoll-data-off* fd)
    (sys-epoll-ctl epfd op fd ev)))

;; -----------------------------------------------------------------------
;; §2. Process Result Type & Accessors
;; -----------------------------------------------------------------------

;; Record vector:
;; 0: '%proteus-process-result
;; 1: exit-code (exact integer)
;; 2: stdout-bv (bytevector)
;; 3: stderr-bv (bytevector)
;; 4: timed-out? (boolean)
;; 5: truncated? (boolean)
;; 6: elapsed-ns (exact integer)
(define (%make-process-result exit-code stdout-bv stderr-bv timed-out? truncated? elapsed-ns)
  (vector '%proteus-process-result exit-code stdout-bv stderr-bv timed-out? truncated? elapsed-ns))

(define (process-result? obj)
  (and (vector? obj)
       (= (vector-length obj) 7)
       (eq? (vector-ref obj 0) '%proteus-process-result)))

(define (%check-process-result who obj)
  (if (not (process-result? obj))
      (error (string-append who ": expected process-result") obj)))

(define (process-result-exit-code res)
  (%check-process-result "process-result-exit-code" res)
  (vector-ref res 1))

(define (process-result-stdout-bytes res)
  (%check-process-result "process-result-stdout-bytes" res)
  (vector-ref res 2))

(define (process-result-stderr-bytes res)
  (%check-process-result "process-result-stderr-bytes" res)
  (vector-ref res 3))

(define (process-result-stdout res)
  (%check-process-result "process-result-stdout" res)
  (utf8->string (vector-ref res 2)))

(define (process-result-stderr res)
  (%check-process-result "process-result-stderr" res)
  (utf8->string (vector-ref res 3)))

(define (process-result-timed-out? res)
  (%check-process-result "process-result-timed-out?" res)
  (vector-ref res 4))

(define (process-result-truncated? res)
  (%check-process-result "process-result-truncated?" res)
  (vector-ref res 5))

(define (process-result-elapsed-ns res)
  (%check-process-result "process-result-elapsed-ns" res)
  (vector-ref res 6))

;; -----------------------------------------------------------------------
;; §3. Buffer Accumulation & SIGPIPE Guard Helpers
;; -----------------------------------------------------------------------

;; Chunk accumulator: (vector chunks-rev total-kept truncated?)
(define (%make-cap-buf)
  (vector '() 0 #f))

(define (%cap-buf-append! cap chunk len max-bytes)
  (let* ((kept (vector-ref cap 1))
         (rem (- max-bytes kept)))
    (cond
      ((<= len 0) #f)
      ((<= rem 0)
       (vector-set! cap 2 #t))
      ((<= len rem)
       (let ((copy (make-bytevector len 0)))
         (bytevector-copy! copy 0 chunk 0 len)
         (vector-set! cap 0 (cons copy (vector-ref cap 0)))
         (vector-set! cap 1 (+ kept len))))
      (else
       (let ((copy (make-bytevector rem 0)))
         (bytevector-copy! copy 0 chunk 0 rem)
         (vector-set! cap 0 (cons copy (vector-ref cap 0)))
         (vector-set! cap 1 max-bytes)
         (vector-set! cap 2 #t))))))

(define (%cap-buf->bytevector cap)
  (let* ((total (vector-ref cap 1))
         (out (make-bytevector total 0))
         (chunks (reverse (vector-ref cap 0))))
    (let loop ((xs chunks) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (clen (bytevector-length c)))
            (bytevector-copy! out off c 0 clen)
            (loop (cdr xs) (+ off clen)))))))

(define (%proc-block-sigpipe)
  (let ((mask (make-bytevector 8 0))
        (old-mask (make-bytevector 8 0)))
    (bytevector-u8-set! mask 1 *proc-sigpipe-bit*)
    (sys-rt-sigprocmask 0 mask old-mask 8)
    old-mask))

(define (%proc-restore-sigmask old-mask saw-epipe?)
  (if (and saw-epipe?
           (= (bitwise-and (bytevector-u8-ref old-mask 1) *proc-sigpipe-bit*) 0))
      (let* ((mask (make-bytevector 8 0))
             (sfd (begin
                    (bytevector-u8-set! mask 1 *proc-sigpipe-bit*)
                    (sys-signalfd4 -1 mask 8 *proc-sfd-cloexec-nonblock*))))
        (if (>= sfd 0)
            (let ((tmp (make-bytevector 128 0)))
              (sys-read-bv sfd tmp 128)
              (%proc-safe-close! sfd)))))
  (sys-rt-sigprocmask 2 old-mask #f 8))

;; -----------------------------------------------------------------------
;; §4. Process Slot State Machine & Multiplexed epoll Event Loop
;; -----------------------------------------------------------------------

;; Slot layout (vector length 16):
;; 0: pid            1: out-r         2: err-r          3: in-w
;; 4: stdin-bv       5: stdin-off     6: out-cap        7: err-cap
;; 8: max-bytes      9: deadline-ns   10: start-ns      11: timed-out?
;; 12: done?         13: exit-code    14: saw-epipe?    15: job-index
(define (%make-proc-slot idx)
  (let ((v (make-vector 16 #f)))
    (vector-set! v 0 -1)
    (vector-set! v 1 -1)
    (vector-set! v 2 -1)
    (vector-set! v 3 -1)
    (vector-set! v 5 0)
    (vector-set! v 6 (%make-cap-buf))
    (vector-set! v 7 (%make-cap-buf))
    (vector-set! v 8 *proc-default-max-output*)
    (vector-set! v 11 #f)
    (vector-set! v 12 #f)
    (vector-set! v 13 0)
    (vector-set! v 14 #f)
    (vector-set! v 15 idx)
    v))

(define (%slot-pid s)         (vector-ref s 0))
(define (%slot-out-r s)       (vector-ref s 1))
(define (%slot-err-r s)       (vector-ref s 2))
(define (%slot-in-w s)        (vector-ref s 3))
(define (%slot-stdin-bv s)    (vector-ref s 4))
(define (%slot-stdin-off s)   (vector-ref s 5))
(define (%slot-out-cap s)     (vector-ref s 6))
(define (%slot-err-cap s)     (vector-ref s 7))
(define (%slot-max-bytes s)   (vector-ref s 8))
(define (%slot-deadline s)    (vector-ref s 9))
(define (%slot-start-ns s)    (vector-ref s 10))
(define (%slot-timed-out? s)  (vector-ref s 11))
(define (%slot-done? s)       (vector-ref s 12))
(define (%slot-exit-code s)   (vector-ref s 13))
(define (%slot-saw-epipe? s)  (vector-ref s 14))
(define (%slot-job-idx s)     (vector-ref s 15))

(define (%proc-opt-ref opts key default-val)
  (let loop ((cur opts))
    (cond
      ((null? cur) default-val)
      ((and (pair? cur) (pair? (car cur)) (eq? (car (car cur)) key))
       (cdr (car cur)))
      ((pair? cur) (loop (cdr cur)))
      (else (error "process-run: opts must be proper alist" opts)))))

(define (%proc-validate-opts opts)
  (if (not (list? opts))
      (error "process-run: opts must be alist" opts))
  (let* ((stdin-raw (%proc-opt-ref opts 'stdin #f))
         (stdin-bv (cond
                     ((not stdin-raw) #f)
                     ((bytevector? stdin-raw) stdin-raw)
                     ((string? stdin-raw) (string->utf8 stdin-raw))
                     (else (error "process-run: stdin must be string, bytevector, or #f" stdin-raw))))
         (cwd (%proc-opt-ref opts 'cwd #f))
         (env (%proc-opt-ref opts 'env #f))
         (timeout-ms (%proc-opt-ref opts 'timeout-ms #f))
         (max-bytes (%proc-opt-ref opts 'max-output-bytes *proc-default-max-output*))
         (merge-stderr? (if (%proc-opt-ref opts 'merge-stderr? #f) #t #f)))
    (if (and timeout-ms (or (not (integer? timeout-ms)) (not (exact? timeout-ms)) (<= timeout-ms 0)))
        (error "process-run: timeout-ms must be positive exact integer" timeout-ms))
    (if (or (not (integer? max-bytes)) (not (exact? max-bytes)) (<= max-bytes 0))
        (error "process-run: max-output-bytes must be positive exact integer" max-bytes))
    (list stdin-bv cwd env timeout-ms max-bytes merge-stderr?)))

(define (%proc-close-slot-fds! epfd slot)
  (let ((out-r (%slot-out-r slot))
        (err-r (%slot-err-r slot))
        (in-w (%slot-in-w slot)))
    (if (>= out-r 0)
        (begin
          (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* out-r 0))
          (%proc-safe-close! out-r)
          (vector-set! slot 1 -1)))
    (if (>= err-r 0)
        (begin
          (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* err-r 0))
          (%proc-safe-close! err-r)
          (vector-set! slot 2 -1)))
    (if (>= in-w 0)
        (begin
          (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* in-w 0))
          (%proc-safe-close! in-w)
          (vector-set! slot 3 -1)))))

(define (%proc-kill-and-reap! epfd slot)
  (%proc-close-slot-fds! epfd slot)
  (let ((pid (%slot-pid slot)))
    (if (> pid 0)
        (begin
          (sys-kill (- 0 pid) *proc-sigterm*)
          (sys-kill pid *proc-sigterm*)
          ;; Brief 10ms grace period before SIGKILL
          (let ((w0 (sys-waitpid-status pid 1)))
            (if (> (car w0) 0)
                (begin
                  (vector-set! slot 13 (cdr w0))
                  (vector-set! slot 0 -1)
                  (vector-set! slot 12 #t))
                (begin
                  (sleep-nanoseconds 10000000)
                  (let ((w1 (sys-waitpid-status pid 1)))
                    (if (> (car w1) 0)
                        (begin
                          (vector-set! slot 13 (cdr w1))
                          (vector-set! slot 0 -1)
                          (vector-set! slot 12 #t))
                        (begin
                          (sys-kill (- 0 pid) *proc-sigkill*)
                          (sys-kill pid *proc-sigkill*)
                          (let ((w2 (sys-waitpid-status pid 0)))
                            (vector-set! slot 13 (cdr w2))
                            (vector-set! slot 0 -1)
                            (vector-set! slot 12 #t))))))))))))

(define (%proc-drain-read-fd! epfd slot fd-idx cap scratch)
  (let ((fd (vector-ref slot fd-idx))
        (max-b (%slot-max-bytes slot)))
    (if (>= fd 0)
        (let loop ()
          (let ((n (sys-read-bv fd scratch *proc-read-chunk-size*)))
            (cond
              ((> n 0)
               (%cap-buf-append! cap scratch n max-b)
               (loop))
              ((= n *proc-eintr*)
               (loop))
              ((= n *proc-eagain*)
               #f)
              (else
               ;; EOF or read error -> close fd
               (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* fd 0))
               (%proc-safe-close! fd)
               (vector-set! slot fd-idx -1))))))))

(define (%proc-pump-stdin! epfd slot)
  (let ((fd (%slot-in-w slot))
        (bv (%slot-stdin-bv slot)))
    (if (and (>= fd 0) bv)
        (let ((total (bytevector-length bv)))
          (let loop ((off (%slot-stdin-off slot)))
            (if (>= off total)
                (begin
                  (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* fd 0))
                  (%proc-safe-close! fd)
                  (vector-set! slot 3 -1))
                (let ((w (sys-write-bv-offset fd bv off (- total off))))
                  (cond
                    ((> w 0)
                     (let ((next (+ off w)))
                       (vector-set! slot 5 next)
                       (loop next)))
                    ((= w *proc-eintr*)
                     (loop off))
                    ((= w *proc-eagain*)
                     #f)
                    (else
                     (if (= w *proc-epipe*)
                         (vector-set! slot 14 #t))
                     (if (>= epfd 0) (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* fd 0))
                     (%proc-safe-close! fd)
                     (vector-set! slot 3 -1))))))))))

(define (%proc-slot-to-result slot)
  (let* ((end-ns (%proc-now-ns))
         (elapsed (- end-ns (%slot-start-ns slot)))
         (out-cap (%slot-out-cap slot))
         (err-cap (%slot-err-cap slot))
         (trunc? (or (vector-ref out-cap 2) (vector-ref err-cap 2))))
    (%make-process-result
     (%slot-exit-code slot)
     (%cap-buf->bytevector out-cap)
     (%cap-buf->bytevector err-cap)
     (%slot-timed-out? slot)
     trunc?
     (if (< elapsed 0) 0 elapsed))))

(define (%proc-spawn-into-slot! epfd slot argv opts)
  (let* ((parsed (%proc-validate-opts opts))
         (stdin-bv (list-ref parsed 0))
         (cwd (list-ref parsed 1))
         (env (list-ref parsed 2))
         (timeout-ms (list-ref parsed 3))
         (max-bytes (list-ref parsed 4))
         (merge-stderr? (list-ref parsed 5))
         (now-ns (%proc-now-ns)))
    (vector-set! slot 4 stdin-bv)
    (vector-set! slot 5 0)
    (vector-set! slot 8 max-bytes)
    (vector-set! slot 10 now-ns)
    (vector-set! slot 9 (if timeout-ms (+ now-ns (* timeout-ms 1000000)) #f))
    (let* ((out-p (%proc-make-pipe))
           (err-p (if merge-stderr? #f (%proc-make-pipe)))
           (in-p (if stdin-bv (%proc-make-pipe) #f))
           (devnull-fd (if stdin-bv -1 (sys-open "/dev/null" *proc-o-cloexec* 0)))
           (in-r (if in-p (car in-p) devnull-fd))
           (in-w (if in-p (cdr in-p) -1))
           (out-r (car out-p))
           (out-w (cdr out-p))
           (err-r (if err-p (car err-p) -1))
           (err-w (if err-p (cdr err-p) out-w))
           (close-fds (let* ((l0 (list out-r out-w))
                             (l1 (if err-p (cons err-r (cons err-w l0)) l0))
                             (l2 (if in-p (cons in-r (cons in-w l1)) l1)))
                        (if (>= devnull-fd 0) (cons devnull-fd l2) l2)))
           (spawn-res
            (guard (ex
                    (else
                     (%proc-safe-close! out-r)
                     (%proc-safe-close! out-w)
                     (if err-p (begin (%proc-safe-close! err-r) (%proc-safe-close! err-w)))
                     (if in-p (begin (%proc-safe-close! in-r) (%proc-safe-close! in-w)))
                     (%proc-safe-close! devnull-fd)
                     (raise ex)))
              (%posix-spawn-with-fds argv env cwd in-r out-w err-w close-fds))))
      ;; Close child ends in parent immediately
      (%proc-safe-close! out-w)
      (if err-p (%proc-safe-close! err-w))
      (if in-p (%proc-safe-close! in-r))
      (%proc-safe-close! devnull-fd)
      (cond
        ((eq? (car spawn-res) 'not-found)
         (%proc-safe-close! out-r)
         (if err-p (%proc-safe-close! err-r))
         (if in-p (%proc-safe-close! in-w))
         (vector-set! slot 0 -1)
         (vector-set! slot 13 127)
         (vector-set! slot 12 #t)
         #f)
        ((eq? (car spawn-res) 'error)
         (%proc-safe-close! out-r)
         (if err-p (%proc-safe-close! err-r))
         (if in-p (%proc-safe-close! in-w))
         (error "process-run: sys-fork failed" (cdr spawn-res)))
        (else
         (let ((pid (cdr spawn-res)))
           (vector-set! slot 0 pid)
           (vector-set! slot 1 out-r)
           (vector-set! slot 2 (if err-p err-r -1))
           (vector-set! slot 3 (if in-p in-w -1))
           (%proc-set-nonblock! out-r)
           (%proc-epoll-ctl! epfd *proc-epoll-ctl-add* out-r
                             (bitwise-ior *proc-epollin* (bitwise-ior *proc-epollerr* *proc-epollhup*)))
           (if err-p
               (begin
                 (%proc-set-nonblock! err-r)
                 (%proc-epoll-ctl! epfd *proc-epoll-ctl-add* err-r
                                   (bitwise-ior *proc-epollin* (bitwise-ior *proc-epollerr* *proc-epollhup*)))))
           (if in-p
               (if (= (bytevector-length stdin-bv) 0)
                   (begin
                     (%proc-safe-close! in-w)
                     (vector-set! slot 3 -1))
                   (begin
                     (%proc-set-nonblock! in-w)
                     (%proc-epoll-ctl! epfd *proc-epoll-ctl-add* in-w
                                       (bitwise-ior *proc-epollout* (bitwise-ior *proc-epollerr* *proc-epollhup*)))
                     (%proc-pump-stdin! epfd slot))))
           #t))))))

(define (%proc-find-slot-by-fd active-slots fd)
  (let loop ((xs active-slots))
    (if (null? xs)
        #f
        (let ((s (car xs)))
          (if (or (= (%slot-out-r s) fd)
                  (= (%slot-err-r s) fd)
                  (= (%slot-in-w s) fd))
              s
              (loop (cdr xs)))))))

(define (%proc-step-epoll! epfd active-slots events-bv max-events timeout-ms scratch)
  (let ((nev (sys-epoll-pwait epfd events-bv max-events timeout-ms)))
    (if (> nev 0)
        (let ev-loop ((i 0))
          (if (< i nev)
              (let* ((off (* i *proc-epoll-ev-size*))
                     (ev-mask (%proc-bv-u32-le events-bv off))
                     (fd (%proc-bv-u64-le events-bv (+ off *proc-epoll-data-off*)))
                     (slot (%proc-find-slot-by-fd active-slots fd)))
                (if slot
                    (cond
                      ((= fd (%slot-out-r slot))
                       (%proc-drain-read-fd! epfd slot 1 (%slot-out-cap slot) scratch))
                      ((= fd (%slot-err-r slot))
                       (%proc-drain-read-fd! epfd slot 2 (%slot-err-cap slot) scratch))
                      ((= fd (%slot-in-w slot))
                       (if (not (= (bitwise-and ev-mask (bitwise-ior *proc-epollerr* *proc-epollhup*)) 0))
                           (begin
                             (vector-set! slot 14 #t)
                             (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* fd 0)
                             (%proc-safe-close! fd)
                             (vector-set! slot 3 -1))
                           (%proc-pump-stdin! epfd slot)))))
                (ev-loop (+ i 1))))))))

(define (%proc-check-slot-completion! epfd slot)
  (let ((now-ns (%proc-now-ns))
        (dl (%slot-deadline slot)))
    (cond
      ((%slot-done? slot) #t)
      ((and dl (>= now-ns dl))
       (vector-set! slot 11 #t)
       (%proc-kill-and-reap! epfd slot)
       #t)
      ((and (< (%slot-out-r slot) 0)
            (< (%slot-err-r slot) 0))
       ;; All output pipes closed -> close stdin if still open and reap child
       (if (>= (%slot-in-w slot) 0)
           (let ((iw (%slot-in-w slot)))
             (%proc-epoll-ctl! epfd *proc-epoll-ctl-del* iw 0)
             (%proc-safe-close! iw)
             (vector-set! slot 3 -1)))
       (let ((w (sys-waitpid-status (%slot-pid slot) 0)))
         (vector-set! slot 13 (cdr w))
         (vector-set! slot 0 -1)
         (vector-set! slot 12 #t))
       #t)
      (else #f))))

(define (%proc-compute-wait-ms active-slots)
  (let ((now-ns (%proc-now-ns)))
    (let loop ((xs active-slots) (min-ms #f))
      (if (null? xs)
          (if min-ms (if (< min-ms 1) 1 min-ms) -1)
          (let ((dl (%slot-deadline (car xs))))
            (if (not dl)
                (loop (cdr xs) min-ms)
                (let* ((rem-ns (- dl now-ns))
                       (rem-ms (if (<= rem-ns 0) 0 (+ (quotient rem-ns 1000000) 1)))
                       (capped (if (> rem-ms 25) 25 rem-ms)))
                  (loop (cdr xs) (if (or (not min-ms) (< capped min-ms)) capped min-ms)))))))))

;; -----------------------------------------------------------------------
;; §5. Public Subprocess Execution APIs
;; -----------------------------------------------------------------------

(define process-run
  (case-lambda
    ((argv) (process-run argv '()))
    ((argv opts)
     (let ((epfd (sys-epoll-create1 *proc-epoll-cloexec*)))
       (if (< epfd 0)
           (error "process-run: sys-epoll-create1 failed" epfd))
       (let ((slot (%make-proc-slot 0))
             (events-bv (make-bytevector (* 8 *proc-epoll-ev-size*) 0))
             (scratch (make-bytevector *proc-read-chunk-size* 0))
             (old-mask (%proc-block-sigpipe)))
         (guard (ex
                 (else
                  (if (> (%slot-pid slot) 0)
                      (%proc-kill-and-reap! epfd slot)
                      (%proc-close-slot-fds! epfd slot))
                  (%proc-safe-close! epfd)
                  (%proc-restore-sigmask old-mask (%slot-saw-epipe? slot))
                  (raise ex)))
           (%proc-spawn-into-slot! epfd slot argv opts)
           (let loop ()
             (if (%proc-check-slot-completion! epfd slot)
                 (let ((res (%proc-slot-to-result slot)))
                   (%proc-safe-close! epfd)
                   (%proc-restore-sigmask old-mask (%slot-saw-epipe? slot))
                   res)
                 (let ((wait-ms (%proc-compute-wait-ms (list slot))))
                   (%proc-step-epoll! epfd (list slot) events-bv 8 wait-ms scratch)
                   (loop))))))))))

(define process-capture
  (case-lambda
    ((argv) (process-run argv '()))
    ((argv timeout-ms)
     (process-run argv (list (cons 'timeout-ms timeout-ms))))))

(define (process-run-parallel jobs max-workers)
  (if (or (not (integer? max-workers)) (not (exact? max-workers))
          (< max-workers 1) (> max-workers *proc-max-workers*))
      (error "process-run-parallel: max-workers must be exact integer 1..64" max-workers))
  (if (not (list? jobs))
      (error "process-run-parallel: jobs must be proper list" jobs))
  (let validate-jobs ((xs jobs))
    (if (pair? xs)
        (let ((j (car xs)))
          (if (not (and (pair? j) (list? j)))
              (error "process-run-parallel: each job must be (argv) or (argv opts)" j))
          (validate-jobs (cdr xs)))))
  (if (null? jobs)
      '()
      (let ((epfd (sys-epoll-create1 *proc-epoll-cloexec*)))
        (if (< epfd 0)
            (error "process-run-parallel: sys-epoll-create1 failed" epfd))
        (let* ((total (length jobs))
               (results-vec (make-vector total #f))
               (events-bv (make-bytevector (* 32 *proc-epoll-ev-size*) 0))
               (scratch (make-bytevector *proc-read-chunk-size* 0))
               (old-mask (%proc-block-sigpipe))
               (active-box (cons '() '()))
               (epipe-box (cons #f '())))
          (guard (ex
                  (else
                   (for-each
                    (lambda (s)
                      (if (%slot-saw-epipe? s) (set-car! epipe-box #t))
                      (if (> (%slot-pid s) 0)
                          (%proc-kill-and-reap! epfd s)
                          (%proc-close-slot-fds! epfd s)))
                    (car active-box))
                   (%proc-safe-close! epfd)
                   (%proc-restore-sigmask old-mask (car epipe-box))
                   (raise ex)))
            (let loop ((pending jobs) (next-idx 0) (active '()))
              (set-car! active-box active)
              (cond
                ((and (pair? pending) (< (length active) max-workers))
                 (let* ((job (car pending))
                        (argv (car job))
                        (opts (if (pair? (cdr job)) (cadr job) '()))
                        (slot (%make-proc-slot next-idx)))
                   (%proc-spawn-into-slot! epfd slot argv opts)
                   (if (%slot-done? slot)
                       (begin
                         (vector-set! results-vec next-idx (%proc-slot-to-result slot))
                         (loop (cdr pending) (+ next-idx 1) active))
                       (loop (cdr pending) (+ next-idx 1) (cons slot active)))))
                ((null? active)
                 (%proc-safe-close! epfd)
                 (%proc-restore-sigmask old-mask (car epipe-box))
                 (vector->list results-vec))
                (else
                 (let ((wait-ms (%proc-compute-wait-ms active)))
                   (%proc-step-epoll! epfd active events-bv 32 wait-ms scratch)
                   (let split ((xs active) (still-active '()))
                     (if (null? xs)
                         (loop pending next-idx (reverse still-active))
                         (let ((s (car xs)))
                           (if (%proc-check-slot-completion! epfd s)
                               (begin
                                 (if (%slot-saw-epipe? s) (set-car! epipe-box #t))
                                 (vector-set! results-vec (%slot-job-idx s) (%proc-slot-to-result s))
                                 (split (cdr xs) still-active))
                               (split (cdr xs) (cons s still-active)))))))))))))))

;; -----------------------------------------------------------------------
;; §6. Safe Filesystem Helpers (CWE-22 / CWE-59 / CWE-377 / CWE-674)
;; -----------------------------------------------------------------------

(define (%proc-string-has-nul? s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((= (char->integer (string-ref s i)) 0) #t)
        (else (loop (+ i 1)))))))

(define (%proc-path-has-dotdot? path)
  (let ((n (string-length path)))
    (let seg-loop ((i 0))
      (if (>= i n)
          #f
          (let ((slash
                 (let find-slash ((j i))
                   (cond
                     ((>= j n) j)
                     ((or (char=? (string-ref path j) #\/)
                          (char=? (string-ref path j) #\\)) j)
                     (else (find-slash (+ j 1)))))))
            (let ((seg (substring path i slash)))
              (if (string=? seg "..")
                  #t
                  (seg-loop (+ slash 1)))))))))

(define (file-size path)
  (file-info:size (file-info path)))

(define (file-regular? path)
  (guard (ex (else #f))
    (file-info:regular? (file-info path))))

(define (file-directory? path)
  (guard (ex (else #f))
    (file-info:directory? (file-info path))))

(define (file-symlink? path)
  (guard (ex (else #f))
    (file-info:symlink? (file-info path #f))))

(define create-directory-parents
  (case-lambda
    ((path) (create-directory-parents path 493)) ; #o755
    ((path mode)
     (if (or (not (string? path)) (= (string-length path) 0)
             (%proc-string-has-nul? path) (%proc-path-has-dotdot? path))
         (error "create-directory-parents: invalid path" path))
     (let* ((n (string-length path))
            (abs? (char=? (string-ref path 0) #\/)))
       (let loop ((i (if abs? 1 0)))
         (if (>= i n)
             #t
             (let* ((slash
                     (let find-slash ((j i))
                       (cond
                         ((>= j n) j)
                         ((char=? (string-ref path j) #\/) j)
                         (else (find-slash (+ j 1))))))
                    (prefix (substring path 0 slash)))
               (if (> (string-length prefix) 0)
                   (guard (ex
                           (else
                            (if (not (file-directory? prefix))
                                (raise ex))))
                     (create-directory prefix mode)))
               (loop (+ slash 1)))))))))

(define (%proc-join-path dir name)
  (let ((n (string-length dir)))
    (if (and (> n 0) (char=? (string-ref dir (- n 1)) #\/))
        (string-append dir name)
        (string-append dir "/" name))))

(define (%proc-delete-rec path depth)
  (if (> depth *proc-default-max-depth*)
      (error "delete-directory-recursive: max depth exceeded (CWE-674)" path))
  (let ((fi (guard (ex (else #f)) (file-info path #f))))
    (if (not fi)
        #f
        (cond
          ((file-info:symlink? fi)
           (delete-file path))
          ((file-info:directory? fi)
           (let ((entries (directory-files path #t)))
             (for-each
              (lambda (name)
                (%proc-delete-rec (%proc-join-path path name) (+ depth 1)))
              entries))
           (delete-directory path))
          (else
           (delete-file path))))))

(define (delete-directory-recursive path)
  (if (or (not (string? path))
          (= (string-length path) 0)
          (string=? path "/")
          (string=? path ".")
          (string=? path "..")
          (%proc-string-has-nul? path)
          (%proc-path-has-dotdot? path))
      (error "delete-directory-recursive: unsafe path rejected (CWE-22)" path))
  (%proc-delete-rec path 0)
  #t)

(define (%proc-merge-sorted-strings a b)
  (cond
    ((null? a) b)
    ((null? b) a)
    ((string<? (car a) (car b))
     (cons (car a) (%proc-merge-sorted-strings (cdr a) b)))
    (else
     (cons (car b) (%proc-merge-sorted-strings a (cdr b))))))

(define (%proc-sort-strings xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let split ((slow xs) (fast (cdr xs)) (left '()))
        (if (or (null? fast) (null? (cdr fast)))
            (let ((l (reverse (cons (car slow) left)))
                  (r (cdr slow)))
              (%proc-merge-sorted-strings (%proc-sort-strings l)
                                          (%proc-sort-strings r)))
            (split (cdr slow) (cddr fast) (cons (car slow) left))))))

(define directory-walk
  (case-lambda
    ((root-dir) (directory-walk root-dir *proc-default-max-depth*))
    ((root-dir max-depth)
     (if (or (not (string? root-dir)) (= (string-length root-dir) 0)
             (%proc-string-has-nul? root-dir))
         (error "directory-walk: invalid root directory" root-dir))
     (if (or (not (integer? max-depth)) (not (exact? max-depth)) (< max-depth 0))
         (error "directory-walk: invalid max-depth" max-depth))
     (let ((acc-box (cons '() '())))
       (define (walk dir depth)
         (if (<= depth max-depth)
             (let ((entries (%proc-sort-strings (directory-files dir #t))))
               (for-each
                (lambda (name)
                  (let* ((full (%proc-join-path dir name))
                         (fi (guard (ex (else #f)) (file-info full #f))))
                    (if fi
                        (begin
                          (set-car! acc-box (cons full (car acc-box)))
                          (if (and (file-info:directory? fi)
                                   (not (file-info:symlink? fi)))
                              (walk full (+ depth 1)))))))
                entries))))
       (walk root-dir 0)
       (reverse (car acc-box))))))

(define (%proc-random-hex-16)
  (let ((bv (make-bytevector 8 0))
        (digits "0123456789abcdef")
        (out (make-string 16)))
    (sys-getrandom bv 8 0)
    (let loop ((i 0))
      (if (< i 8)
          (let* ((b (bytevector-u8-ref bv i))
                 (hi (quotient b 16))
                 (lo (modulo b 16)))
            (string-set! out (* i 2) (string-ref digits hi))
            (string-set! out (+ (* i 2) 1) (string-ref digits lo))
            (loop (+ i 1)))
          out))))

(define make-temp-directory
  (case-lambda
    (() (make-temp-directory "proteus-tmp"))
    ((prefix)
     (if (or (not (string? prefix)) (= (string-length prefix) 0)
             (%proc-string-has-nul? prefix) (%proc-path-has-dotdot? prefix))
         (error "make-temp-directory: invalid prefix" prefix))
     (let ((n (string-length prefix)))
       (let chk ((i 0))
         (if (< i n)
             (let ((ch (string-ref prefix i)))
               (if (or (char=? ch #\/) (char=? ch #\\))
                   (error "make-temp-directory: prefix must not contain path separators" prefix)
                   (chk (+ i 1)))))))
     (let retry ((attempt 0))
       (if (>= attempt 32)
           (error "make-temp-directory: failed to create unique temp directory" prefix)
           (let* ((cand (string-append "/tmp/" prefix "-" (%proc-random-hex-16)))
                  (rc (sys-mkdir cand 448))) ; #o700
             (cond
               ((= rc 0) cand)
               ((= rc *proc-eexist*) (retry (+ attempt 1)))
               (else (error "make-temp-directory: sys-mkdir failed" (list cand rc))))))))))
