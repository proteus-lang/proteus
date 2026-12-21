;;; =======================================================================
;;; SRFI Standard Library: (srfi 18)
;;; Conforms to SRFI 18: Multithreading Support (M:1 Green Threads + epoll)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 18)
  (export
    current-thread
    thread?
    make-thread
    thread-name
    thread-specific
    thread-specific-set!
    thread-start!
    thread-yield!
    thread-sleep!
    thread-terminate!
    thread-join!
    make-mutex
    mutex?
    mutex-name
    mutex-specific
    mutex-specific-set!
    mutex-state
    mutex-lock!
    mutex-unlock!
    green-wait-fd-readable!
    green-wait-fd-writable!
    green-epoll-unregister-fd!
    green-epoll-stats
    green-reset-epoll-after-fork!
    green-io-backend
    green-set-io-backend!
    green-io-uring-available?)
  (include "../core/green_thread.scm"))
