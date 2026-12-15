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
(define *srfi18-epollin* 1)
(define *srfi18-epollout* 4)
(define *srfi18-eintr* -4)

(cond-expand
  ((or aarch64 arm64)
   (define *srfi18-epoll-ev-size* 16)
   (define *srfi18-epoll-data-off* 8))
  (else
   (define *srfi18-epoll-ev-size* 12)
   (define *srfi18-epoll-data-off* 4)))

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
(define *srfi18-ready-head* (cons '() '()))
(define *srfi18-ready-tail* (cons '() '()))
(define *srfi18-sleep-queue* (cons '() '())) ; list of (wake-ns . thread)
(define *srfi18-epoll-fd* (cons -1 '()))
(define *srfi18-epoll-waiters* (cons '() '())) ; overflow list of (fd . thread) for fd >= 8192
(define *srfi18-epoll-fd-vec-cap* 8192)
(define *srfi18-epoll-fd-vec* (make-vector 8192 #f))
(define *srfi18-epoll-wait-cnt* (cons 0 '()))
(define *srfi18-epoll-max-events* 256)
(define *srfi18-epoll-ev-buf* (make-bytevector (* 256 *srfi18-epoll-ev-size*) 0))
(define *srfi18-epoll-ctl-ev* (make-bytevector *srfi18-epoll-ev-size* 0))
(define *srfi18-active-count* (cons 1 '()))
(define *srfi18-sched-k* (cons #f '()))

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
  (let ((cur (car *srfi18-cur-thread*)))
    (%gt-set-dyn! cur (%gt-capture-dyn-state))))

(define (%gt-restore-dyn! th)
  (let ((d (%gt-dyn th)))
    (if d
        (begin
          (current-input-port (vector-ref d 0))
          (current-output-port (vector-ref d 1))
          (current-error-port (vector-ref d 2))
          (set-wind-chain! (vector-ref d 3))
          (%set-exception-handlers! (vector-ref d 4))
          (%set-param-env! (vector-ref d 5))))))

;; -----------------------------------------------------------------------
;; §3. Ready Queue, Monotonic Clock & Epoll Wait Infrastructure
;; -----------------------------------------------------------------------

(define (%gt-enqueue-ready! th)
  (%gt-set-state! th 'runnable)
  (let ((cell (cons th '()))
        (tail (car *srfi18-ready-tail*)))
    (if (null? tail)
        (begin
          (set-car! *srfi18-ready-head* cell)
          (set-car! *srfi18-ready-tail* cell))
        (begin
          (set-cdr! tail cell)
          (set-car! *srfi18-ready-tail* cell)))))

(define (%gt-dequeue-ready!)
  (let ((head (car *srfi18-ready-head*)))
    (if (null? head)
        #f
        (let ((th (car head))
              (nxt (cdr head)))
          (set-car! *srfi18-ready-head* nxt)
          (if (null? nxt)
              (set-car! *srfi18-ready-tail* '()))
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

(define (%gt-epoll-add-waiter! fd th)
  (set-car! *srfi18-epoll-wait-cnt* (+ (car *srfi18-epoll-wait-cnt*) 1))
  (if (and (>= fd 0) (< fd *srfi18-epoll-fd-vec-cap*))
      (let ((cur (vector-ref *srfi18-epoll-fd-vec* fd)))
        (cond
          ((not cur) (vector-set! *srfi18-epoll-fd-vec* fd th))
          ((pair? cur) (vector-set! *srfi18-epoll-fd-vec* fd (cons th cur)))
          (else (vector-set! *srfi18-epoll-fd-vec* fd (list th cur)))))
      (set-car! *srfi18-epoll-waiters*
                (cons (cons fd th) (car *srfi18-epoll-waiters*)))))

(define (%gt-epoll-wake-fd! fd)
  (if (and (>= fd 0) (< fd *srfi18-epoll-fd-vec-cap*))
      (let ((slot (vector-ref *srfi18-epoll-fd-vec* fd)))
        (if slot
            (begin
              (vector-set! *srfi18-epoll-fd-vec* fd #f)
              (if (pair? slot)
                  (let wloop ((xs slot) (woke 0))
                    (if (null? xs)
                        (let ((rem (- (car *srfi18-epoll-wait-cnt*) woke)))
                          (set-car! *srfi18-epoll-wait-cnt* (if (< rem 0) 0 rem)))
                        (let ((th (car xs)))
                          (if (eq? (%gt-state th) 'blocked)
                              (%gt-enqueue-ready! th))
                          (wloop (cdr xs) (+ woke 1)))))
                  (begin
                    (if (eq? (%gt-state slot) 'blocked)
                        (%gt-enqueue-ready! slot))
                    (let ((rem (- (car *srfi18-epoll-wait-cnt*) 1)))
                      (set-car! *srfi18-epoll-wait-cnt* (if (< rem 0) 0 rem))))))))
      (let wloop ((ws (car *srfi18-epoll-waiters*)) (rem '()) (woke 0))
        (if (null? ws)
            (begin
              (set-car! *srfi18-epoll-waiters* (reverse rem))
              (if (> woke 0)
                  (let ((left (- (car *srfi18-epoll-wait-cnt*) woke)))
                    (set-car! *srfi18-epoll-wait-cnt* (if (< left 0) 0 left)))))
            (let ((entry (car ws)))
              (if (= (car entry) fd)
                  (begin
                    (if (eq? (%gt-state (cdr entry)) 'blocked)
                        (%gt-enqueue-ready! (cdr entry)))
                    (wloop (cdr ws) rem (+ woke 1)))
                  (wloop (cdr ws) (cons entry rem) woke)))))))

(define (%gt-poll-epoll! timeout-ms)
  (if (> (car *srfi18-epoll-wait-cnt*) 0)
      (let* ((epfd (car *srfi18-epoll-fd*))
             (ev-buf *srfi18-epoll-ev-buf*)
             (n (sys-epoll-pwait epfd ev-buf *srfi18-epoll-max-events* timeout-ms)))
        (if (> n 0)
            (let loop ((i 0))
              (if (< i n)
                  (let* ((base (* i *srfi18-epoll-ev-size*))
                         (fd (%gt-bv-read-u32-le ev-buf (+ base *srfi18-epoll-data-off*))))
                    (sys-epoll-ctl epfd *srfi18-epoll-ctl-del* fd #f)
                    (%gt-epoll-wake-fd! fd)
                    (loop (+ i 1)))))))))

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

(define (%gt-run-scheduler-loop!)
  (%raw-call/cc (lambda (sk) (set-car! *srfi18-sched-k* sk)))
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
                   (%gt-run-new-thread! next)))))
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
    (%raw-call/cc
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
          (%raw-call/cc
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
          (%raw-call/cc
            (lambda (k)
              (%gt-set-cont! cur k)
              (%gt-set-state! cur 'blocked)
              (%gt-set-waiters! th (cons cur (%gt-waiters th)))
              (%gt-dispatch-next!)))
          (loop)))))

;; -----------------------------------------------------------------------
;; §6. Epoll Automatic Fiber Park on O_NONBLOCK / -EAGAIN
;; -----------------------------------------------------------------------

(define (%gt-wait-fd-event! fd ev-mask)
  (let* ((epfd (%gt-ensure-epoll-fd!))
         (ev-bv *srfi18-epoll-ctl-ev*)
         (cur (car *srfi18-cur-thread*)))
    (%gt-bv-store-u32-le! ev-bv 0 ev-mask)
    (%gt-bv-store-u32-le! ev-bv *srfi18-epoll-data-off* fd)
    (let ((rc (sys-epoll-ctl epfd *srfi18-epoll-ctl-add* fd ev-bv)))
      (if (< rc 0)
          (thread-yield!)
          (begin
            (%gt-save-cur-dyn!)
            (%raw-call/cc
              (lambda (k)
                (%gt-set-cont! cur k)
                (%gt-set-state! cur 'blocked)
                (%gt-epoll-add-waiter! fd cur)
                (%gt-dispatch-next!))))))))

(define (green-wait-fd-readable! fd)
  (%gt-wait-fd-event! fd *srfi18-epollin*))

(define (green-wait-fd-writable! fd)
  (%gt-wait-fd-event! fd *srfi18-epollout*))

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
              (%raw-call/cc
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
