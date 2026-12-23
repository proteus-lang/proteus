;;; =======================================================================
;;; Proteus Standard Library: SICP Prerequisites (SRFI 216)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Constants & Stream Predicates

(define true #t)
(define false #f)
(define nil '())
(define the-empty-stream '())

(define (stream-null? s)
  (null? s))

;; §2 Timing (microseconds via scheme time)

(define (runtime)
  (let ((jps (jiffies-per-second)))
    (if (= jps 1000000)
        (current-jiffy)
        (quotient (* (current-jiffy) 1000000) jps))))

;; §3 Random Numbers (SRFI 27 wrapper with CWE-20 validation)

(define (random n)
  (cond
    ((not (real? n))
     (error "random [SRFI 216]: expected positive real number" n))
    ((<= n 0)
     (error "random [SRFI 216]: bound must be positive" n))
    ((exact-integer? n)
     (random-integer n))
    (else
     (* (random-real) (inexact n)))))

;; §4 Concurrency (SRFI 18 green threads & atomic test-and-set!)

(define *sicp-tas-mutex* (make-mutex 'sicp-test-and-set))

(define (test-and-set! cell)
  (if (not (pair? cell))
      (error "test-and-set! [SRFI 216]: expected pair" cell))
  (mutex-lock! *sicp-tas-mutex*)
  (let ((was (car cell)))
    (if was
        (begin
          (mutex-unlock! *sicp-tas-mutex*)
          #t)
        (begin
          (set-car! cell #t)
          (mutex-unlock! *sicp-tas-mutex*)
          #f))))

(define (parallel-execute . thunks)
  (let check ((xs thunks))
    (if (pair? xs)
        (begin
          (if (not (procedure? (car xs)))
              (error "parallel-execute [SRFI 216]: expected procedure" (car xs)))
          (check (cdr xs)))))
  (let ((threads (map (lambda (thunk) (make-thread thunk)) thunks)))
    (let start ((ts threads))
      (if (pair? ts)
          (begin
            (thread-start! (car ts))
            (start (cdr ts)))))
    (let join ((ts threads))
      (if (pair? ts)
          (begin
            (thread-join! (car ts))
            (join (cdr ts)))))
    (if #f #f)))

;; §5 Non-deterministic Choice (amb backtracking runtime stack)

(define *sicp-amb-fail-box*
  (cons (list (lambda () (error "amb [SRFI 216]: tree exhausted"))) '()))

(define (%sicp-amb-push! fn)
  (set-car! *sicp-amb-fail-box* (cons fn (car *sicp-amb-fail-box*))))

(define (%sicp-amb-fail)
  (let ((stack (car *sicp-amb-fail-box*)))
    (if (null? (cdr stack))
        ((car stack))
        (let ((fn (car stack)))
          (set-car! *sicp-amb-fail-box* (cdr stack))
          (fn)))))
