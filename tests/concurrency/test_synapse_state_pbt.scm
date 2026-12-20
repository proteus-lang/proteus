;;; =======================================================================
;;; Proteus Property-Based Test Suite: Synapse State Transitions (Issue #1180)
;;; AOT Harness testing:
;;;   1. Lock-Free Queue (FIFO linearizability vs reference list model)
;;;   2. Chase-Lev Deque (bottom LIFO & top FIFO steal vs reference model)
;;;   3. Bounded Channel (capacity, close transitions, FIFO, deadlock-free)
;;;   4. Work-Stealing Scheduler (bounded spawn/step completion accounting)
;;;   5. shrink-ddmin-list operation-sequence minimization
;;; (Task-local current-random-source isolation across SRFI 18 threads is
;;;  verified separately under ./bin/proteus-vm in make test_synapse_state_pbt.)
;;; =======================================================================

(load "src/runtime/concurrency/channel.scm")
(load "src/runtime/concurrency/context.scm")
(load "src/runtime/concurrency/deque.scm")
(load "src/runtime/concurrency/thread.scm")
(load "src/runtime/concurrency/scheduler.scm")

(define (%syn-resolve-seed default-seed deep?)
  (let ((env-s (pbt-env-seed #f)))
    (cond
      ((and (integer? env-s) (exact? env-s))
       (if (= env-s 0) default-seed (if (< env-s 0) (- 0 env-s) env-s)))
      (deep?
       (guard (ex (else default-seed))
         (let* ((bv (make-bytevector 4))
                (n (sys-getrandom bv 4 0)))
           (if (= n 4)
               (let* ((b0 (bytevector-u8-ref bv 0))
                      (b1 (bytevector-u8-ref bv 1))
                      (b2 (bytevector-u8-ref bv 2))
                      (b3 (bytevector-u8-ref bv 3))
                      (raw (+ (+ b0 (* b1 256))
                              (+ (* b2 65536) (* (remainder b3 128) 16777216)))))
                 (if (= raw 0) default-seed raw))
               default-seed))))
      (else default-seed))))

(define *syn-deep?* (pbt-deep-mode?))
(define *syn-runs* (pbt-env-runs (if *syn-deep?* 500 40)))
(define *syn-max-ops* (if *syn-deep?* 256 64))
(define *syn-seed* (%syn-resolve-seed 118004 *syn-deep?*))

(define (%syn-gen-ops op-maker max-len)
  (let ((lgen (exact-integer-range-generator 0 max-len)))
    (lambda ()
      (let ((len (lgen)))
        (let loop ((i 0) (acc '()))
          (if (< i len)
              (loop (+ i 1) (cons (op-maker i) acc))
              (reverse acc)))))))

;; -----------------------------------------------------------------------
;; 1. Lock-Free Queue Reference Model (FIFO)
;; -----------------------------------------------------------------------

(define (%syn-check-queue-ops ops)
  (let ((q (make-lock-free-queue)))
    (let loop ((xs ops) (model '()))
      (if (null? xs)
          (and (= (queue-size q) (length model))
               (equal? (queue->list q) model)
               (if (null? model) (queue-empty? q) (not (queue-empty? q))))
          (let ((op (car xs)))
            (cond
              ((eq? (car op) 'enq)
               (queue-enqueue! q (cdr op))
               (loop (cdr xs) (append model (list (cdr op)))))
              ((eq? (car op) 'deq)
               (let ((res (dequeue-lockfree-with-status! q)))
                 (if (null? model)
                     (and (not (car res))
                          (loop (cdr xs) '()))
                     (and (car res)
                          (equal? (cdr res) (car model))
                          (loop (cdr xs) (cdr model))))))
              (else #f)))))))

(define (make-queue-op-gen)
  (let ((kgen (exact-integer-range-generator 0 2))
        (vgen (exact-integer-range-generator -1000 1000)))
    (%syn-gen-ops
     (lambda (i)
       (if (= (kgen) 0)
           (cons 'deq #f)
           (cons 'enq (if (= (remainder i 7) 0) #f (vgen)))))
     *syn-max-ops*)))

;; -----------------------------------------------------------------------
;; 2. Chase-Lev Deque Reference Model (LIFO bottom pop / FIFO top steal)
;; -----------------------------------------------------------------------

(define (%syn-drop-last xs)
  (if (or (null? xs) (null? (cdr xs)))
      '()
      (cons (car xs) (%syn-drop-last (cdr xs)))))

(define (%syn-last xs)
  (if (null? (cdr xs))
      (car xs)
      (%syn-last (cdr xs))))

(define (%syn-check-deque-ops ops)
  (let ((dq (make-chase-lev-deque 8)))
    (let loop ((xs ops) (model '()))
      (if (null? xs)
          (and (= (deque-count dq) (length model))
               (if (null? model) (deque-empty? dq) (not (deque-empty? dq))))
          (let ((op (car xs)))
            (cond
              ((eq? (car op) 'push)
               (deque-push! dq (cdr op))
               (loop (cdr xs) (append model (list (cdr op)))))
              ((eq? (car op) 'pop)
               (let ((val (deque-pop! dq)))
                 (if (null? model)
                     (and (not val) (loop (cdr xs) '()))
                     (let ((exp (%syn-last model)))
                       (and (equal? val exp)
                            (loop (cdr xs) (%syn-drop-last model)))))))
              ((eq? (car op) 'steal)
               (let ((val (deque-steal! dq)))
                 (if (null? model)
                     (and (eq? val 'empty) (loop (cdr xs) '()))
                     (and (equal? val (car model))
                          (loop (cdr xs) (cdr model))))))
              (else #f)))))))

(define (make-deque-op-gen)
  (let ((kgen (exact-integer-range-generator 0 3))
        (vgen (exact-integer-range-generator 1 10000)))
    (%syn-gen-ops
     (lambda (i)
       (let ((k (kgen)))
         (cond
           ((<= k 1) (cons 'push (vgen)))
           ((= k 2) (cons 'pop #f))
           (else (cons 'steal #f)))))
     *syn-max-ops*)))

;; -----------------------------------------------------------------------
;; 3. Bounded Channel Reference Model (capacity, close, FIFO, no deadlock)
;; -----------------------------------------------------------------------

(define (%syn-check-channel-ops cap ops)
  (let ((ch (make-channel cap)))
    (let loop ((xs ops) (model '()) (closed? #f))
      (if (null? xs)
          (and (= (channel-count ch) (length model))
               (if closed? (channel-closed? ch) (not (channel-closed? ch))))
          (let ((op (car xs)))
            (cond
              ((eq? (car op) 'send)
               (if closed?
                   ;; Contract: sending on a closed channel raises an error
                   (let ((raised? (guard (ex (else #t))
                                    (channel-try-send! ch (cdr op))
                                    #f)))
                     (and raised? (loop (cdr xs) model #t)))
                   (let ((ok (channel-try-send! ch (cdr op))))
                     (if (>= (length model) cap)
                         (and (not ok) (loop (cdr xs) model #f))
                         (and ok (loop (cdr xs) (append model (list (cdr op))) #f))))))
              ((eq? (car op) 'recv)
               (let ((res (channel-try-recv-with-status! ch)))
                 (if (null? model)
                     (and (not (car res)) (loop (cdr xs) '() closed?))
                     (and (car res)
                          (equal? (cdr res) (car model))
                          (loop (cdr xs) (cdr model) closed?)))))
              ((eq? (car op) 'close)
               (channel-close! ch)
               (loop (cdr xs) model #t))
              (else #f)))))))

(define (make-channel-op-gen)
  (let ((kgen (exact-integer-range-generator 0 11))
        (vgen (exact-integer-range-generator -500 500)))
    (%syn-gen-ops
     (lambda (i)
       (let ((k (kgen)))
         (cond
           ((< k 5) (cons 'send (if (= (remainder i 9) 0) #f (vgen))))
           ((< k 10) (cons 'recv #f))
           (else (cons 'close #f)))))
     *syn-max-ops*)))

;; -----------------------------------------------------------------------
;; 4. Work-Stealing Scheduler Bounded Spawn / Complete Accounting
;; -----------------------------------------------------------------------

(define (%syn-check-scheduler-ops n-workers n-tasks)
  (let* ((sched (make-work-stealing-scheduler n-workers))
         (done-box (vector 0))
         (limit-steps (+ (* n-tasks 4) (* n-workers 8))))
    (let spawn-loop ((i 0))
      (if (< i n-tasks)
          (begin
            (scheduler-spawn!
             sched
             (lambda ()
               (vector-set! done-box 0 (+ (vector-ref done-box 0) 1))))
            (spawn-loop (+ i 1)))))
    (let run-loop ((step 0))
      (if (and (< step limit-steps)
               (< (scheduler-total-completed sched) n-tasks))
          (begin
            (scheduler-worker-step! sched (remainder step n-workers))
            (run-loop (+ step 1)))))
    (and (= (scheduler-total-spawned sched) n-tasks)
         (= (scheduler-total-completed sched) n-tasks)
         (= (vector-ref done-box 0) n-tasks))))

;; -----------------------------------------------------------------------
;; 5. Suite Runner & shrink-ddmin-list Verification
;; -----------------------------------------------------------------------

(define (run-synapse-state-pbt!)
  (display "=== [Test Suite: synapse-state-pbt (#1180)] ===\n")
  (display "  [PBT] suite=synapse seed=")
  (display *syn-seed*)
  (display " runs=")
  (display *syn-runs*)
  (display " max-ops=")
  (display *syn-max-ops*)
  (display " deep=")
  (display (if *syn-deep?* "true" "false"))
  (newline)
  (let ((pass-box (cons 0 '()))
        (fail-box (cons 0 '())))
    (let ((check! (lambda (name ok)
                    (if ok
                        (set-car! pass-box (+ (car pass-box) 1))
                        (begin
                          (set-car! fail-box (+ (car fail-box) 1))
                          (display "  [FAIL] ") (display name) (newline))))))
      (with-property-seed
       *syn-seed*
       (lambda ()
         (check!
          "queue-fifo-linearizability"
          (parameterize
              ((current-property-shrinker
                (lambda (args fail? valid? steps-box max-steps)
                  (list (shrink-ddmin-list
                         (car args)
                         (lambda (ops) (fail? (list ops)))
                         (lambda (ops) (valid? (list ops)))
                         steps-box
                         max-steps)))))
            (test-property/shrink
             "queue-fifo-linearizability"
             %syn-check-queue-ops
             (list (make-queue-op-gen))
             *syn-runs*)))

         (check!
          "deque-lifo-fifo-steal-linearizability"
          (parameterize
              ((current-property-shrinker
                (lambda (args fail? valid? steps-box max-steps)
                  (list (shrink-ddmin-list
                         (car args)
                         (lambda (ops) (fail? (list ops)))
                         (lambda (ops) (valid? (list ops)))
                         steps-box
                         max-steps)))))
            (test-property/shrink
             "deque-lifo-fifo-steal-linearizability"
             %syn-check-deque-ops
             (list (make-deque-op-gen))
             *syn-runs*)))

         (check!
          "channel-bounded-fifo-close-state"
          (test-property/shrink
           "channel-bounded-fifo-close-state"
           %syn-check-channel-ops
           (list (exact-integer-range-generator 1 16)
                 (make-channel-op-gen))
           *syn-runs*))

         (check!
          "scheduler-bounded-spawn-complete"
          (test-property/shrink
           "scheduler-bounded-spawn-complete"
           %syn-check-scheduler-ops
           (list (exact-integer-range-generator 1 4)
                 (exact-integer-range-generator 0 (if *syn-deep?* 128 32)))
           *syn-runs*))

         ;; Verify shrink-ddmin-list minimizes a failing op trace cleanly
         (let* ((trace '((enq . 1) (enq . 2) (deq . #f) (enq . 99) (deq . #f) (enq . 3)))
                (steps-box (cons 0 '()))
                (has-99? (lambda (ops)
                           (let loop ((xs ops))
                             (cond
                               ((null? xs) #f)
                               ((and (eq? (caar xs) 'enq) (= (cdar xs) 99)) #t)
                               (else (loop (cdr xs)))))))
                (mini (shrink-ddmin-list trace has-99? (lambda (xs) #t) steps-box 200)))
           (check!
            "shrink-ddmin-list-minimizes-op-trace"
            (equal? mini '((enq . 99))))))))
    (let ((p (car pass-box))
          (f (car fail-box)))
      (display "-------------------------------------------------------\n")
      (display " [RESULT] synapse-state-pbt: ")
      (display p) (display " passed, ") (display f) (display " failed (Total: ")
      (display (+ p f)) (display ")\n")
      (display "-------------------------------------------------------\n")
      (if (> f 0)
          (begin
            (display "  Reproduce with: PROTEUS_PBT_SEED=") (display *syn-seed*)
            (display " PROTEUS_PBT_RUNS=") (display *syn-runs*) (newline)
            (exit 1))))))

(run-synapse-state-pbt!)
