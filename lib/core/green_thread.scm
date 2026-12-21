;;; =======================================================================
;;; Proteus Standard Library: Multithreading / M:1 Green Threads (SRFI 18)
;;; Cooperative fibers over call/cc + Task-local dynamic state + epoll park
;;; Conforms to DSN-38 §4.6 / §5.2 & Issue #1120
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Kernel Constants & Scheduler State
;; -----------------------------------------------------------------------

(define *srfi18-max-fibers* 16384)
(define *srfi18-epoll-cloexec* 524288)
(define *srfi18-epoll-ctl-add* 1)
(define *srfi18-epoll-ctl-del* 2)
(define *srfi18-epoll-ctl-mod* 3)
(define *srfi18-epollin* 1)
(define *srfi18-epollout* 4)
(define *srfi18-epollerr* 8)
(define *srfi18-epollhup* 16)
(define *srfi18-epollrdhup* 8192)
(define *srfi18-epollet* 2147483648)
(define *srfi18-epoll-read-wake-mask* 8217)
(define *srfi18-epoll-write-wake-mask* 28)
(define *srfi18-enoent* -2)
(define *srfi18-eintr* -4)
(define *srfi18-ebadf* -9)
(define *srfi18-eexist* -17)
(define *srfi18-dir-read* 1)
(define *srfi18-dir-write* 2)
(define *srfi18-dir-both* 3)

(cond-expand
  ((or aarch64 arm64)
   (define *srfi18-epoll-ev-size* 16)
   (define *srfi18-epoll-data-off* 8)
   (define *srfi18-delimited-cc-supported* #f))
  (else
   (define *srfi18-epoll-ev-size* 12)
   (define *srfi18-epoll-data-off* 4)
   (define *srfi18-delimited-cc-supported* #t)))

;; Thread record (vector tag '%srfi-18-thread, 10 slots):
;; 0: tag  1: name  2: state ('new 'runnable 'blocked 'terminated)
;; 3: thunk  4: cont  5: result  6: exn?  7: waiters  8: specific  9: dyn-state
(define (%gt-make-raw-thread name state thunk dyn)
  (vector '%srfi-18-thread name state thunk #f #f #f '() (if #f #f) dyn))

(define (thread? obj)
  (and (vector? obj)
       (= (vector-length obj) 10)
       (eq? (vector-ref obj 0) '%srfi-18-thread)))

(define (%gt-check-thread who th)
  (if (not (thread? th))
      (error (string-append who ": expected thread") th)))

(define (%gt-state th)          (vector-ref th 2))
(define (%gt-set-state! th s)   (vector-set! th 2 s))
(define (%gt-thunk th)          (vector-ref th 3))
(define (%gt-cont th)           (vector-ref th 4))
(define (%gt-set-cont! th k)    (vector-set! th 4 k))
(define (%gt-result th)         (vector-ref th 5))
(define (%gt-set-result! th r)  (vector-set! th 5 r))
(define (%gt-exn? th)           (vector-ref th 6))
(define (%gt-set-exn?! th b)    (vector-set! th 6 b))
(define (%gt-waiters th)        (vector-ref th 7))
(define (%gt-set-waiters! th w) (vector-set! th 7 w))
(define (%gt-dyn th)            (vector-ref th 9))
(define (%gt-set-dyn! th d)     (vector-set! th 9 d))

;; Lazy root thread and queues stored in single-element pair cells
(define *srfi18-root-thread* (%gt-make-raw-thread 'root 'runnable (lambda () #t) #f))
(define *srfi18-cur-thread* (cons *srfi18-root-thread* '()))
(define *srfi18-ready-ring* (cons (make-vector 2048 #f) '()))
(define *srfi18-ready-head-idx* (cons 0 '()))
(define *srfi18-ready-tail-idx* (cons 0 '()))
(define *srfi18-ready-count* (cons 0 '()))
(define *srfi18-sleep-queue* (cons '() '())) ; list of (wake-ns . thread)
(define *srfi18-epoll-fd* (cons -1 '()))
(define *srfi18-epoll-fd-vec-cap* 8192)
(define *srfi18-epoll-read-vec* (make-vector 8192 #f))
(define *srfi18-epoll-read-overflow* (cons '() '()))   ; list of (fd . thread) for fd >= 8192
(define *srfi18-epoll-write-vec* (make-vector 8192 #f))
(define *srfi18-epoll-write-overflow* (cons '() '()))  ; list of (fd . thread) for fd >= 8192
(define *srfi18-epoll-reg-bv* (make-bytevector 8192 0))
(define *srfi18-epoll-reg-overflow* (cons '() '()))    ; alist of (fd . mask)
(define *srfi18-epoll-ready-bv* (make-bytevector 8192 0))
(define *srfi18-epoll-ready-overflow* (cons '() '()))  ; alist of (fd . mask)
(define *srfi18-epoll-wait-cnt* (cons 0 '()))
(define *srfi18-epoll-ctl-add-cnt* (cons 0 '()))
(define *srfi18-epoll-ctl-mod-cnt* (cons 0 '()))
(define *srfi18-epoll-ctl-del-cnt* (cons 0 '()))
(define *srfi18-epoll-reg-cnt* (cons 0 '()))
(define *srfi18-epoll-max-events* 256)
(define *srfi18-epoll-ev-buf* (make-bytevector (* 256 *srfi18-epoll-ev-size*) 0))
(define *srfi18-epoll-ctl-ev* (make-bytevector *srfi18-epoll-ev-size* 0))
(define *srfi18-active-count* (cons 1 '()))
(define *srfi18-sched-k* (cons #f '()))
(define *srfi18-sched-rsp* (cons #f '()))

;; -----------------------------------------------------------------------
;; §2. Task-Local Dynamic State Capture & Context Restoration
;; -----------------------------------------------------------------------
;; Dyn vector slots:
;; 0: in-port  1: out-port  2: err-port  3: wind-chain  4: exc-handlers  5: param-env

(define (%gt-capture-dyn-state)
  (vector (current-input-port)
          (current-output-port)
          (current-error-port)
          (get-wind-chain)
          (%get-exception-handlers)
          (%get-param-env)))

(define (%gt-make-child-dyn-state)
  (if (not (%get-param-env))
      (%set-param-env! '()))
  (vector (current-input-port)
          (current-output-port)
          (current-error-port)
          '()
          '()
          (%clone-param-env (%get-param-env))))

(define (%gt-save-cur-dyn!)
  (let* ((cur (car *srfi18-cur-thread*))
         (d (%gt-dyn cur))
         (v0 (current-input-port))
         (v1 (current-output-port))
         (v2 (current-error-port))
         (v3 (get-wind-chain))
         (v4 (%get-exception-handlers))
         (v5 (%get-param-env)))
    (if (vector? d)
        (begin
          (if (not (eq? (vector-ref d 0) v0)) (vector-set! d 0 v0))
          (if (not (eq? (vector-ref d 1) v1)) (vector-set! d 1 v1))
          (if (not (eq? (vector-ref d 2) v2)) (vector-set! d 2 v2))
          (if (not (eq? (vector-ref d 3) v3)) (vector-set! d 3 v3))
          (if (not (eq? (vector-ref d 4) v4)) (vector-set! d 4 v4))
          (if (not (eq? (vector-ref d 5) v5)) (vector-set! d 5 v5)))
        (%gt-set-dyn! cur (vector v0 v1 v2 v3 v4 v5)))))

(define (%gt-restore-dyn! th)
  (let ((d (%gt-dyn th)))
    (if d
        (let ((v0 (vector-ref d 0))
              (v1 (vector-ref d 1))
              (v2 (vector-ref d 2))
              (v3 (vector-ref d 3))
              (v4 (vector-ref d 4))
              (v5 (vector-ref d 5)))
          (if (not (eq? (current-input-port) v0)) (current-input-port v0))
          (if (not (eq? (current-output-port) v1)) (current-output-port v1))
          (if (not (eq? (current-error-port) v2)) (current-error-port v2))
          (if (not (eq? (get-wind-chain) v3)) (set-wind-chain! v3))
          (if (not (eq? (%get-exception-handlers) v4)) (%set-exception-handlers! v4))
          (if (not (eq? (%get-param-env) v5)) (%set-param-env! v5))))))

;; -----------------------------------------------------------------------
;; §3. Ready Queue, Monotonic Clock & Epoll Wait Infrastructure
;; -----------------------------------------------------------------------

(define (%gt-ready-ring-grow!)
  (let* ((old (car *srfi18-ready-ring*))
         (old-cap (vector-length old))
         (new-cap (let ((doubled (* old-cap 2)))
                    (if (> doubled *srfi18-max-fibers*) *srfi18-max-fibers* doubled)))
         (cnt (car *srfi18-ready-count*))
         (head (car *srfi18-ready-head-idx*)))
    (if (<= new-cap old-cap)
        (error "srfi-18: ready queue capacity exceeded" old-cap))
    (let ((nw (make-vector new-cap #f)))
      (let loop ((i 0))
        (if (< i cnt)
            (let* ((pos (+ head i))
                   (src (if (>= pos old-cap) (- pos old-cap) pos)))
              (vector-set! nw i (vector-ref old src))
              (loop (+ i 1)))))
      (set-car! *srfi18-ready-ring* nw)
      (set-car! *srfi18-ready-head-idx* 0)
      (set-car! *srfi18-ready-tail-idx* cnt)
      nw)))

(define (%gt-enqueue-ready! th)
  (%gt-set-state! th 'runnable)
  (let* ((ring0 (car *srfi18-ready-ring*))
         (cnt (car *srfi18-ready-count*))
         (cur-ring (if (>= cnt (vector-length ring0))
                       (%gt-ready-ring-grow!)
                       ring0))
         (cap (vector-length cur-ring))
         (tail (car *srfi18-ready-tail-idx*))
         (nxt (+ tail 1)))
    (vector-set! cur-ring tail th)
    (set-car! *srfi18-ready-tail-idx* (if (= nxt cap) 0 nxt))
    (set-car! *srfi18-ready-count* (+ cnt 1))))

(define (%gt-dequeue-ready!)
  (let ((cnt (car *srfi18-ready-count*)))
    (if (= cnt 0)
        #f
        (let* ((ring (car *srfi18-ready-ring*))
               (cap (vector-length ring))
               (head (car *srfi18-ready-head-idx*))
               (th (vector-ref ring head))
               (nxt (+ head 1)))
          (vector-set! ring head #f)
          (set-car! *srfi18-ready-head-idx* (if (= nxt cap) 0 nxt))
          (set-car! *srfi18-ready-count* (- cnt 1))
          th))))

(define (%gt-mono-now-ns)
  (let ((ts (sys-clock-gettime-monotonic)))
    (if (and (= (car ts) 0) (= (cdr ts) 0))
        (let ((rt (sys-clock-gettime-realtime)))
          (+ (* (car rt) 1000000000) (cdr rt)))
        (+ (* (car ts) 1000000000) (cdr ts)))))

(define (%gt-wake-timers! now-ns)
  (let loop ((xs (car *srfi18-sleep-queue*)) (keep '()))
    (if (null? xs)
        (set-car! *srfi18-sleep-queue* (reverse keep))
        (let* ((item (car xs))
               (wake-ns (car item))
               (th (cdr item)))
          (if (<= wake-ns now-ns)
              (begin
                (if (eq? (%gt-state th) 'blocked)
                    (%gt-enqueue-ready! th))
                (loop (cdr xs) keep))
              (loop (cdr xs) (cons item keep)))))))

(define (%gt-earliest-sleep-ms now-ns)
  (let loop ((xs (car *srfi18-sleep-queue*)) (best #f))
    (if (null? xs)
        (if (not best)
            -1
            (let ((rem (- best now-ns)))
              (if (<= rem 0) 0 (+ (quotient rem 1000000) 1))))
        (let ((w (car (car xs))))
          (loop (cdr xs) (if (or (not best) (< w best)) w best))))))

(define (%gt-ensure-epoll-fd!)
  (let ((fd (car *srfi18-epoll-fd*)))
    (if (>= fd 0)
        fd
        (let ((nfd (sys-epoll-create1 *srfi18-epoll-cloexec*)))
          (if (< nfd 0)
              (raise (list 'file-error "srfi-18: epoll_create1 failed" nfd))
              (begin
                (set-car! *srfi18-epoll-fd* nfd)
                (%posix-set-close-hook! green-epoll-unregister-fd!)
                nfd))))))

(define (%gt-sleep-ns! ns)
  (let* ((sec (quotient ns 1000000000))
         (nsec (modulo ns 1000000000))
         (req (make-bytevector 16 0))
         (rem (make-bytevector 16 0)))
    (let s0 ((i 0) (v sec))
      (if (< i 8)
          (begin
            (bytevector-u8-set! req i (modulo v 256))
            (s0 (+ i 1) (quotient v 256)))))
    (let s1 ((i 0) (v nsec))
      (if (< i 8)
          (begin
            (bytevector-u8-set! req (+ 8 i) (modulo v 256))
            (s1 (+ i 1) (quotient v 256)))))
    (let loop ()
      (let ((ret (sys-nanosleep req rem)))
        (if (= ret *srfi18-eintr*)
            (begin
              (bytevector-copy! req 0 rem 0 16)
              (loop)))))))

(define (%gt-bv-store-u32-le! bv off val)
  (bytevector-u8-set! bv off (modulo val 256))
  (bytevector-u8-set! bv (+ off 1) (modulo (quotient val 256) 256))
  (bytevector-u8-set! bv (+ off 2) (modulo (quotient val 65536) 256))
  (bytevector-u8-set! bv (+ off 3) (modulo (quotient val 16777216) 256)))

(define (%gt-bv-read-u32-le bv off)
  (+ (bytevector-u8-ref bv off)
     (+ (* (bytevector-u8-ref bv (+ off 1)) 256)
        (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
           (* (bytevector-u8-ref bv (+ off 3)) 16777216)))))

(define (%gt-alist-ref cell fd)
  (let loop ((xs (car cell)))
    (cond
      ((null? xs) 0)
      ((= (car (car xs)) fd) (cdr (car xs)))
      (else (loop (cdr xs))))))

(define (%gt-alist-set! cell fd val)
  (let loop ((xs (car cell)) (keep '()))
    (if (null? xs)
        (set-car! cell (if (= val 0) (reverse keep) (cons (cons fd val) (reverse keep))))
        (let ((entry (car xs)))
          (if (= (car entry) fd)
              (loop (cdr xs) keep)
              (loop (cdr xs) (cons entry keep)))))))

(define (%gt-epoll-reg-ref fd)
  (if (and (integer? fd) (>= fd 0))
      (if (< fd *srfi18-epoll-fd-vec-cap*)
          (bytevector-u8-ref *srfi18-epoll-reg-bv* fd)
          (%gt-alist-ref *srfi18-epoll-reg-overflow* fd))
      0))

(define (%gt-epoll-reg-set! fd val)
  (if (and (integer? fd) (>= fd 0))
      (if (< fd *srfi18-epoll-fd-vec-cap*)
          (bytevector-u8-set! *srfi18-epoll-reg-bv* fd val)
          (%gt-alist-set! *srfi18-epoll-reg-overflow* fd val))))

(define (%gt-epoll-ready-ref fd)
  (if (and (integer? fd) (>= fd 0))
      (if (< fd *srfi18-epoll-fd-vec-cap*)
          (bytevector-u8-ref *srfi18-epoll-ready-bv* fd)
          (%gt-alist-ref *srfi18-epoll-ready-overflow* fd))
      0))

(define (%gt-epoll-ready-set! fd val)
  (if (and (integer? fd) (>= fd 0))
      (if (< fd *srfi18-epoll-fd-vec-cap*)
          (bytevector-u8-set! *srfi18-epoll-ready-bv* fd val)
          (%gt-alist-set! *srfi18-epoll-ready-overflow* fd val))))

(define (%gt-epoll-add-waiter! fd dir-bit th)
  (let ((vec (if (= dir-bit *srfi18-dir-read*) *srfi18-epoll-read-vec* *srfi18-epoll-write-vec*))
        (ov (if (= dir-bit *srfi18-dir-read*) *srfi18-epoll-read-overflow* *srfi18-epoll-write-overflow*)))
    (set-car! *srfi18-epoll-wait-cnt* (+ (car *srfi18-epoll-wait-cnt*) 1))
    (if (and (>= fd 0) (< fd *srfi18-epoll-fd-vec-cap*))
        (let ((cur (vector-ref vec fd)))
          (cond
            ((not cur) (vector-set! vec fd th))
            ((pair? cur) (vector-set! vec fd (cons th cur)))
            (else (vector-set! vec fd (list th cur)))))
        (set-car! ov (cons (cons fd th) (car ov))))))

(define (%gt-epoll-wake-dir! fd dir-bit)
  (let ((vec (if (= dir-bit *srfi18-dir-read*) *srfi18-epoll-read-vec* *srfi18-epoll-write-vec*))
        (ov (if (= dir-bit *srfi18-dir-read*) *srfi18-epoll-read-overflow* *srfi18-epoll-write-overflow*)))
    (if (and (>= fd 0) (< fd *srfi18-epoll-fd-vec-cap*))
        (let ((slot (vector-ref vec fd)))
          (if (not slot)
              #f
              (begin
                (vector-set! vec fd #f)
                (if (pair? slot)
                    (let wloop ((xs slot) (woke 0))
                      (if (null? xs)
                          (let ((rem (- (car *srfi18-epoll-wait-cnt*) woke)))
                            (set-car! *srfi18-epoll-wait-cnt* (if (< rem 0) 0 rem))
                            (> woke 0))
                          (let ((th (car xs)))
                            (if (eq? (%gt-state th) 'blocked)
                                (%gt-enqueue-ready! th))
                            (wloop (cdr xs) (+ woke 1)))))
                    (begin
                      (if (eq? (%gt-state slot) 'blocked)
                          (%gt-enqueue-ready! slot))
                      (let ((rem (- (car *srfi18-epoll-wait-cnt*) 1)))
                        (set-car! *srfi18-epoll-wait-cnt* (if (< rem 0) 0 rem)))
                      #t)))))
        (let wloop ((ws (car ov)) (rem '()) (woke 0))
          (if (null? ws)
              (begin
                (set-car! ov (reverse rem))
                (if (> woke 0)
                    (let ((left (- (car *srfi18-epoll-wait-cnt*) woke)))
                      (set-car! *srfi18-epoll-wait-cnt* (if (< left 0) 0 left))
                      #t)
                    #f))
              (let ((entry (car ws)))
                (if (= (car entry) fd)
                    (begin
                      (if (eq? (%gt-state (cdr entry)) 'blocked)
                          (%gt-enqueue-ready! (cdr entry)))
                      (wloop (cdr ws) rem (+ woke 1)))
                    (wloop (cdr ws) (cons entry rem) woke))))))))

(define (%gt-poll-epoll! timeout-ms)
  (let ((epfd (car *srfi18-epoll-fd*)))
    (if (and (>= epfd 0) (> (car *srfi18-epoll-wait-cnt*) 0))
        (let* ((ev-buf *srfi18-epoll-ev-buf*)
               (n (sys-epoll-pwait epfd ev-buf *srfi18-epoll-max-events* timeout-ms)))
          (if (> n 0)
              (let loop ((i 0))
                (if (< i n)
                    (let* ((base (* i *srfi18-epoll-ev-size*))
                           (ev-mask (%gt-bv-read-u32-le ev-buf base))
                           (fd (%gt-bv-read-u32-le ev-buf (+ base *srfi18-epoll-data-off*))))
                      (if (not (= (bitwise-and ev-mask *srfi18-epoll-read-wake-mask*) 0))
                          (if (not (%gt-epoll-wake-dir! fd *srfi18-dir-read*))
                              (if (not (= (bitwise-and (%gt-epoll-reg-ref fd) *srfi18-dir-read*) 0))
                                  (%gt-epoll-ready-set! fd (bitwise-ior (%gt-epoll-ready-ref fd) *srfi18-dir-read*)))))
                      (if (not (= (bitwise-and ev-mask *srfi18-epoll-write-wake-mask*) 0))
                          (if (not (%gt-epoll-wake-dir! fd *srfi18-dir-write*))
                              (if (not (= (bitwise-and (%gt-epoll-reg-ref fd) *srfi18-dir-write*) 0))
                                  (%gt-epoll-ready-set! fd (bitwise-ior (%gt-epoll-ready-ref fd) *srfi18-dir-write*)))))
                      (loop (+ i 1))))))))))

;; -----------------------------------------------------------------------
;; §4. Core Cooperative Dispatcher & Fiber Exit Handler
;; -----------------------------------------------------------------------

(define (%gt-finish-thread! th ok? val)
  (%gt-set-state! th 'terminated)
  (%gt-set-cont! th #f)
  (%gt-set-dyn! th #f)
  (if ok?
      (begin
        (%gt-set-exn?! th #f)
        (%gt-set-result! th val))
      (begin
        (%gt-set-exn?! th #t)
        (%gt-set-result! th val)))
  (let ((cnt (car *srfi18-active-count*)))
    (if (> cnt 1)
        (set-car! *srfi18-active-count* (- cnt 1))))
  (let wake-loop ((ws (%gt-waiters th)))
    (if (pair? ws)
        (let ((w (car ws)))
          (if (eq? (%gt-state w) 'blocked)
              (%gt-enqueue-ready! w))
          (wake-loop (cdr ws)))))
  (%gt-set-waiters! th '()))

(define (%gt-run-new-thread! th)
  (set-car! *srfi18-cur-thread* th)
  (%gt-set-state! th 'runnable)
  (%gt-restore-dyn! th)
  (let ((ok? (cons #t '()))
        (res (cons #f '())))
    (guard (ex
            (else
             (set-car! ok? #f)
             (set-car! res ex)))
      (set-car! res ((%gt-thunk th))))
    (%gt-finish-thread! th (car ok?) (car res))
    (%gt-dispatch-next!)))

(define (%gt-park-cur-fiber! cur on-capture)
  (let ((sched-rsp (and *srfi18-delimited-cc-supported*
                        (not (eq? cur *srfi18-root-thread*))
                        (car *srfi18-sched-rsp*))))
    (if sched-rsp
        (%raw-store! (%get-gc-state-ptr) 256 sched-rsp))
    (%raw-call/cc
      (lambda (k)
        (if sched-rsp
            (%raw-store! (%get-gc-state-ptr) 256 0))
        (on-capture k)))
    (if sched-rsp
        (%raw-store! (%get-gc-state-ptr) 256 0))))

(define (%gt-run-scheduler-loop!)
  (%raw-call/cc
    (lambda (sk)
      (set-car! *srfi18-sched-k* sk)
      (if *srfi18-delimited-cc-supported*
          (set-car! *srfi18-sched-rsp* (%raw-load sk 15)))))
  (let loop ()
    (if (pair? (car *srfi18-sleep-queue*))
        (%gt-wake-timers! (%gt-mono-now-ns)))
    (let* ((cand (%gt-dequeue-ready!))
           (next (if cand
                     cand
                     (if (> (car *srfi18-epoll-wait-cnt*) 0)
                         (begin
                           (%gt-poll-epoll! 0)
                           (%gt-dequeue-ready!))
                         #f))))
      (cond
        (next
         (if (eq? (%gt-state next) 'terminated)
             (loop)
             (let ((k (%gt-cont next)))
               (if k
                   (begin
                     (%gt-set-cont! next #f)
                     (set-car! *srfi18-cur-thread* next)
                     (%gt-restore-dyn! next)
                     (k #t))
                   (begin
                     (%gt-run-new-thread! next)
                     (loop))))))
        ((and (null? (car *srfi18-sleep-queue*))
              (= (car *srfi18-epoll-wait-cnt*) 0))
         (error "srfi-18: deadlock (no runnable or waiting fibers)" (car *srfi18-active-count*)))
        ((> (car *srfi18-epoll-wait-cnt*) 0)
         (let* ((tm (if (pair? (car *srfi18-sleep-queue*))
                        (%gt-earliest-sleep-ms (%gt-mono-now-ns))
                        -1))
                (wait-ms (if (or (< tm 0) (> tm 50)) 50 tm)))
           (%gt-poll-epoll! wait-ms)
           (loop)))
        (else
         ;; Timer-only wait via sys-nanosleep
         (let* ((tm (%gt-earliest-sleep-ms (%gt-mono-now-ns)))
                (sleep-ns (if (<= tm 0) 100000 (* tm 1000000))))
           (%gt-sleep-ns! (if (> sleep-ns 50000000) 50000000 sleep-ns))
           (loop)))))))

(define (%gt-dispatch-next!)
  (let ((sk (car *srfi18-sched-k*)))
    (if sk
        (sk #t)
        (%gt-run-scheduler-loop!))))

;; -----------------------------------------------------------------------
;; §5. SRFI 18 Public Threading, Timer, Epoll-Park & Mutex API
;; -----------------------------------------------------------------------

(define (current-thread)
  (car *srfi18-cur-thread*))

(define make-thread
  (case-lambda
    ((thunk) (make-thread thunk #f))
    ((thunk name)
     (if (not (procedure? thunk))
         (error "make-thread: expected procedure" thunk))
     (%gt-make-raw-thread name 'new thunk (%gt-make-child-dyn-state)))))

(define (thread-name th)
  (%gt-check-thread "thread-name" th)
  (vector-ref th 1))

(define (thread-specific th)
  (%gt-check-thread "thread-specific" th)
  (vector-ref th 8))

(define (thread-specific-set! th obj)
  (%gt-check-thread "thread-specific-set!" th)
  (vector-set! th 8 obj)
  obj)

(define (thread-start! th)
  (%gt-check-thread "thread-start!" th)
  (if (not (eq? (%gt-state th) 'new))
      (error "thread-start!: thread already started" th))
  (let ((cnt (car *srfi18-active-count*)))
    (if (>= cnt *srfi18-max-fibers*)
        (error "thread-start!: active fiber limit exceeded" cnt))
    (set-car! *srfi18-active-count* (+ cnt 1)))
  (if (not (%get-param-env))
      (%set-param-env! '()))
  (%gt-enqueue-ready! th)
  th)

(define (thread-yield!)
  (let ((cur (car *srfi18-cur-thread*)))
    (%gt-save-cur-dyn!)
    (%gt-park-cur-fiber!
      cur
      (lambda (k)
        (%gt-set-cont! cur k)
        (%gt-enqueue-ready! cur)
        (%gt-dispatch-next!)))))

(define (thread-sleep! timeout)
  (let ((ns (cond
              ((and (integer? timeout) (exact? timeout)) (* timeout 1000000000))
              ((number? timeout) (exact (round (* timeout 1000000000.0))))
              (else (error "thread-sleep!: expected number timeout (seconds)" timeout)))))
    (if (<= ns 0)
        (thread-yield!)
        (let ((cur (car *srfi18-cur-thread*))
              (wake (+ (%gt-mono-now-ns) ns)))
          (%gt-save-cur-dyn!)
          (%gt-park-cur-fiber!
            cur
            (lambda (k)
              (%gt-set-cont! cur k)
              (%gt-set-state! cur 'blocked)
              (set-car! *srfi18-sleep-queue*
                        (cons (cons wake cur) (car *srfi18-sleep-queue*)))
              (%gt-dispatch-next!)))))))

(define (thread-terminate! th)
  (%gt-check-thread "thread-terminate!" th)
  (if (eq? th (car *srfi18-cur-thread*))
      (begin
        (%gt-finish-thread! th #f (list 'terminated-thread-exception th))
        (%gt-dispatch-next!))
      (if (not (eq? (%gt-state th) 'terminated))
          (%gt-finish-thread! th #f (list 'terminated-thread-exception th))))
  #t)

(define (thread-join! th)
  (%gt-check-thread "thread-join!" th)
  (if (eq? th (car *srfi18-cur-thread*))
      (error "thread-join!: cannot join self" th))
  (let loop ()
    (if (eq? (%gt-state th) 'terminated)
        (if (%gt-exn? th)
            (raise (%gt-result th))
            (%gt-result th))
        (let ((cur (car *srfi18-cur-thread*)))
          (%gt-save-cur-dyn!)
          (%gt-park-cur-fiber!
            cur
            (lambda (k)
              (%gt-set-cont! cur k)
              (%gt-set-state! cur 'blocked)
              (%gt-set-waiters! th (cons cur (%gt-waiters th)))
              (%gt-dispatch-next!)))
          (loop)))))

;; -----------------------------------------------------------------------
;; §6. Epoll Persistent Edge-Triggered Fiber Park on O_NONBLOCK / -EAGAIN
;; -----------------------------------------------------------------------

(define (%gt-epoll-ensure-registered! epfd fd dir-bit)
  (let ((cur-reg (%gt-epoll-reg-ref fd)))
    (if (not (= (bitwise-and cur-reg dir-bit) 0))
        'already
        (let* ((next-reg (bitwise-ior cur-reg dir-bit))
               (in-bit (if (= (bitwise-and next-reg *srfi18-dir-read*) 0) 0 *srfi18-epollin*))
               (out-bit (if (= (bitwise-and next-reg *srfi18-dir-write*) 0) 0 *srfi18-epollout*))
               (rw-mask (bitwise-ior in-bit out-bit))
               (ev-mask (bitwise-ior *srfi18-epollet* (bitwise-ior *srfi18-epollrdhup* rw-mask)))
               (ev-bv *srfi18-epoll-ctl-ev*))
          (%gt-bv-store-u32-le! ev-bv 0 ev-mask)
          (%gt-bv-store-u32-le! ev-bv *srfi18-epoll-data-off* fd)
          (if (= cur-reg 0)
              (let ((rc (sys-epoll-ctl epfd *srfi18-epoll-ctl-add* fd ev-bv)))
                (cond
                  ((>= rc 0)
                   (%gt-epoll-reg-set! fd next-reg)
                   (set-car! *srfi18-epoll-ctl-add-cnt* (+ (car *srfi18-epoll-ctl-add-cnt*) 1))
                   (set-car! *srfi18-epoll-reg-cnt* (+ (car *srfi18-epoll-reg-cnt*) 1))
                   (%gt-epoll-ready-set! fd (bitwise-and (%gt-epoll-ready-ref fd) (bitwise-not dir-bit)))
                   'registered)
                  ((= rc *srfi18-eexist*)
                   (let ((rc2 (sys-epoll-ctl epfd *srfi18-epoll-ctl-mod* fd ev-bv)))
                     (cond
                       ((>= rc2 0)
                        (%gt-epoll-reg-set! fd next-reg)
                        (set-car! *srfi18-epoll-ctl-mod-cnt* (+ (car *srfi18-epoll-ctl-mod-cnt*) 1))
                        (set-car! *srfi18-epoll-reg-cnt* (+ (car *srfi18-epoll-reg-cnt*) 1))
                        (%gt-epoll-ready-set! fd (bitwise-and (%gt-epoll-ready-ref fd) (bitwise-not dir-bit)))
                        'registered)
                       ((= rc2 *srfi18-ebadf*) 'ebadf)
                       (else 'fallback))))
                  ((= rc *srfi18-ebadf*) 'ebadf)
                  (else 'fallback)))
              (let ((rc (sys-epoll-ctl epfd *srfi18-epoll-ctl-mod* fd ev-bv)))
                (cond
                  ((>= rc 0)
                   (%gt-epoll-reg-set! fd next-reg)
                   (set-car! *srfi18-epoll-ctl-mod-cnt* (+ (car *srfi18-epoll-ctl-mod-cnt*) 1))
                   (%gt-epoll-ready-set! fd (bitwise-and (%gt-epoll-ready-ref fd) (bitwise-not dir-bit)))
                   'registered)
                  ((= rc *srfi18-enoent*)
                   (let ((rc2 (sys-epoll-ctl epfd *srfi18-epoll-ctl-add* fd ev-bv)))
                     (cond
                       ((>= rc2 0)
                        (%gt-epoll-reg-set! fd next-reg)
                        (set-car! *srfi18-epoll-ctl-add-cnt* (+ (car *srfi18-epoll-ctl-add-cnt*) 1))
                        (%gt-epoll-ready-set! fd (bitwise-and (%gt-epoll-ready-ref fd) (bitwise-not dir-bit)))
                        'registered)
                       ((= rc2 *srfi18-ebadf*) 'ebadf)
                       (else 'fallback))))
                  ((= rc *srfi18-ebadf*) 'ebadf)
                  (else 'fallback))))))))

(define (%gt-wait-fd-event! fd dir-bit)
  (if (and (integer? fd) (>= fd 0))
      (let* ((epfd (%gt-ensure-epoll-fd!))
             (status (%gt-epoll-ensure-registered! epfd fd dir-bit)))
        (cond
          ((eq? status 'ebadf) #f)
          ((eq? status 'fallback) (thread-yield!))
          ((and (eq? status 'already)
                (not (= (bitwise-and (%gt-epoll-ready-ref fd) dir-bit) 0)))
           (%gt-epoll-ready-set! fd (bitwise-and (%gt-epoll-ready-ref fd) (bitwise-not dir-bit)))
           #t)
          (else
           (let ((cur (car *srfi18-cur-thread*)))
             (%gt-save-cur-dyn!)
             (%gt-park-cur-fiber!
               cur
               (lambda (k)
                 (%gt-set-cont! cur k)
                 (%gt-set-state! cur 'blocked)
                 (%gt-epoll-add-waiter! fd dir-bit cur)
                 (%gt-dispatch-next!)))))))))

(define (green-wait-fd-readable! fd)
  (%gt-wait-fd-event! fd *srfi18-dir-read*))

(define (green-wait-fd-writable! fd)
  (%gt-wait-fd-event! fd *srfi18-dir-write*))

(define (green-epoll-unregister-fd! fd)
  (if (not (and (integer? fd) (>= fd 0)))
      #f
      (if (and (< fd *srfi18-epoll-fd-vec-cap*)
               (= (bytevector-u8-ref *srfi18-epoll-reg-bv* fd) 0)
               (= (bytevector-u8-ref *srfi18-epoll-ready-bv* fd) 0)
               (not (vector-ref *srfi18-epoll-read-vec* fd))
               (not (vector-ref *srfi18-epoll-write-vec* fd)))
          #f
          (let ((cur-reg (%gt-epoll-reg-ref fd)))
            (if (not (= cur-reg 0))
                (let ((epfd (car *srfi18-epoll-fd*))
                      (rem (- (car *srfi18-epoll-reg-cnt*) 1)))
                  (%gt-epoll-reg-set! fd 0)
                  (set-car! *srfi18-epoll-reg-cnt* (if (< rem 0) 0 rem))
                  (if (>= epfd 0)
                      (begin
                        (sys-epoll-ctl epfd *srfi18-epoll-ctl-del* fd #f)
                        (set-car! *srfi18-epoll-ctl-del-cnt* (+ (car *srfi18-epoll-ctl-del-cnt*) 1))))))
            (%gt-epoll-ready-set! fd 0)
            (%gt-epoll-wake-dir! fd *srfi18-dir-read*)
            (%gt-epoll-wake-dir! fd *srfi18-dir-write*)
            #t))))

(define (green-epoll-stats)
  (list (car *srfi18-epoll-ctl-add-cnt*)
        (car *srfi18-epoll-ctl-mod-cnt*)
        (car *srfi18-epoll-ctl-del-cnt*)
        (car *srfi18-epoll-reg-cnt*)))

;;; -----------------------------------------------------------------------
;;; I/O Backend Selection: epoll <-> io_uring (Issue #1145 / DSN-38 §5.1)
;;; Graceful degradation to 'epoll when seccomp/kernel blocks io_uring_setup
;;; -----------------------------------------------------------------------

(define *srfi18-io-backend* (cons 'epoll '()))

(define (green-io-uring-available?)
  (guard (ex (else #f))
    (if (sys-io-uring-probe) #t #f)))

(define (green-io-backend)
  (car *srfi18-io-backend*))

(define (green-set-io-backend! mode)
  (cond
    ((eq? mode 'epoll)
     (set-car! *srfi18-io-backend* 'epoll)
     'epoll)
    ((eq? mode 'io_uring)
     (if (green-io-uring-available?)
         (begin
           (set-car! *srfi18-io-backend* 'io_uring)
           'io_uring)
         (begin
           (set-car! *srfi18-io-backend* 'epoll)
           'io_uring-fallback-epoll)))
    ((eq? mode 'auto)
     (let ((eff (if (green-io-uring-available?) 'io_uring 'epoll)))
       (set-car! *srfi18-io-backend* eff)
       eff))
    (else
     (error "green-set-io-backend!: expected 'epoll, 'io_uring, or 'auto" mode))))

(define (green-reset-epoll-after-fork!)
  (let ((old-epfd (car *srfi18-epoll-fd*)))
    (%posix-set-close-hook! #f)
    (if (>= old-epfd 0)
        (begin
          (sys-close old-epfd)
          (set-car! *srfi18-epoll-fd* -1))))
  (let loop ((i 0))
    (if (< i *srfi18-epoll-fd-vec-cap*)
        (begin
          (bytevector-u8-set! *srfi18-epoll-reg-bv* i 0)
          (bytevector-u8-set! *srfi18-epoll-ready-bv* i 0)
          (vector-set! *srfi18-epoll-read-vec* i #f)
          (vector-set! *srfi18-epoll-write-vec* i #f)
          (loop (+ i 1)))))
  (set-car! *srfi18-epoll-read-overflow* '())
  (set-car! *srfi18-epoll-write-overflow* '())
  (set-car! *srfi18-epoll-reg-overflow* '())
  (set-car! *srfi18-epoll-ready-overflow* '())
  (set-car! *srfi18-epoll-wait-cnt* 0)
  (set-car! *srfi18-epoll-ctl-add-cnt* 0)
  (set-car! *srfi18-epoll-ctl-mod-cnt* 0)
  (set-car! *srfi18-epoll-ctl-del-cnt* 0)
  (set-car! *srfi18-epoll-reg-cnt* 0)
  (let ((ring (car *srfi18-ready-ring*)))
    (let ((rcap (vector-length ring)))
      (let rloop ((i 0))
        (if (< i rcap)
            (begin
              (vector-set! ring i #f)
              (rloop (+ i 1)))))))
  (set-car! *srfi18-ready-head-idx* 0)
  (set-car! *srfi18-ready-tail-idx* 0)
  (set-car! *srfi18-ready-count* 0)
  (set-car! *srfi18-sleep-queue* '())
  (set-car! *srfi18-cur-thread* *srfi18-root-thread*)
  (set-car! *srfi18-active-count* 1)
  (set-car! *srfi18-sched-k* #f)
  (set-car! *srfi18-sched-rsp* #f)
  #t)

;; -----------------------------------------------------------------------
;; §7. SRFI 18 Mutexes
;; -----------------------------------------------------------------------
;; Mutex slots: 0: tag  1: name  2: state ('not-owned 'owned 'not-abandoned)
;;              3: owner  4: waiters  5: specific

(define make-mutex
  (case-lambda
    (() (make-mutex #f))
    ((name)
     (vector '%srfi-18-mutex name 'not-owned #f '() (if #f #f)))))

(define (mutex? obj)
  (and (vector? obj)
       (= (vector-length obj) 6)
       (eq? (vector-ref obj 0) '%srfi-18-mutex)))

(define (%gt-check-mutex who m)
  (if (not (mutex? m))
      (error (string-append who ": expected mutex") m)))

(define (mutex-name m)
  (%gt-check-mutex "mutex-name" m)
  (vector-ref m 1))

(define (mutex-specific m)
  (%gt-check-mutex "mutex-specific" m)
  (vector-ref m 5))

(define (mutex-specific-set! m obj)
  (%gt-check-mutex "mutex-specific-set!" m)
  (vector-set! m 5 obj)
  obj)

(define (mutex-state m)
  (%gt-check-mutex "mutex-state" m)
  (let ((owner (vector-ref m 3)))
    (if owner
        (if (eq? (%gt-state owner) 'terminated) 'abandoned owner)
        (vector-ref m 2))))

(define mutex-lock!
  (case-lambda
    ((m) (mutex-lock! m #f (current-thread)))
    ((m timeout) (mutex-lock! m timeout (current-thread)))
    ((m timeout thread)
     (%gt-check-mutex "mutex-lock!" m)
     (let loop ()
       (let ((owner (vector-ref m 3)))
         (cond
           ((not owner)
            (vector-set! m 2 (if thread 'owned 'not-owned))
            (vector-set! m 3 thread)
            #t)
           ((and (not timeout) (not (number? timeout)))
            (let ((cur (car *srfi18-cur-thread*)))
              (%gt-save-cur-dyn!)
              (%gt-park-cur-fiber!
                cur
                (lambda (k)
                  (%gt-set-cont! cur k)
                  (%gt-set-state! cur 'blocked)
                  (vector-set! m 4 (append (vector-ref m 4) (list cur)))
                  (%gt-dispatch-next!)))
              (loop)))
           (else #f)))))))

(define mutex-unlock!
  (case-lambda
    ((m)
     (%gt-check-mutex "mutex-unlock!" m)
     (vector-set! m 2 'not-abandoned)
     (vector-set! m 3 #f)
     (let ((ws (vector-ref m 4)))
       (if (pair? ws)
           (let ((w (car ws)))
             (vector-set! m 4 (cdr ws))
             (if (eq? (%gt-state w) 'blocked)
                 (%gt-enqueue-ready! w)))))
     #t)
    ((m condvar)
     (mutex-unlock! m))
    ((m condvar timeout)
     (mutex-unlock! m))))
