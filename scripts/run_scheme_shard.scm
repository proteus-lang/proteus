;;; =======================================================================
;;; Proteus Copy-on-Write Preload+Fork Shard Runner for RUN_SCHEME Suites (#1054)
;;; Usage:
;;;   gosh -r7 scripts/run_scheme_shard.scm --name S1 [--jobs N] \
;;;        --prelude f1 f2 ... --tests t1 t2 ...
;;; Preloads prelude files (including ~4.3MB compiler_passes.scm) ONCE in the
;;; parent process, then runs each test file in an isolated `sys-fork`
;;; Copy-on-Write child process:
;;;   - Zero cross-suite global state pollution (100% OS memory isolation)
;;;   - Zero duplicate compiler_passes.scm reload overhead
;;;   - Optional bounded parallelism via --jobs N (clamped to [1, 8]) with
;;;     private build/ log files replayed deterministically in test order
;;;   - CWE-22 path safety & existence validation
;;;   - Handles both numeric and boxed '(0) counters safely
;;; =======================================================================

(cond-expand
  (gauche
   (define (process-exec argv)
     (let ((p (run-process argv :wait #t)))
       (sys-wait-exit-status (process-exit-status p)))))
  (else))

(define (%shard-safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (let ((has-nul-or-meta?
              (let loop ((i 0) (n (string-length path)))
                (if (>= i n)
                    #f
                    (let ((ch (string-ref path i)))
                      (if (or (= (char->integer ch) 0)
                              (char=? ch #\;)
                              (char=? ch #\|)
                              (char=? ch #\&)
                              (char=? ch #\$)
                              (char=? ch #\`))
                          #t
                          (loop (+ i 1) n))))))
             (sub (if (and (>= (string-length path) 9)
                           (string=? (substring path 0 9) "../tests/"))
                      (substring path 9 (string-length path))
                      path)))
         (and (not has-nul-or-meta?)
              (let dotdot ((i 0) (sn (string-length sub)))
                (cond
                  ((> (+ i 2) sn) #t)
                  ((and (char=? (string-ref sub i) #\.)
                        (char=? (string-ref sub (+ i 1)) #\.))
                   #f)
                  (else (dotdot (+ i 1) sn))))))))

(define (%shard-clamp-jobs raw)
  (let ((n (if (string? raw) (string->number raw) #f)))
    (cond
      ((or (not n) (not (integer? n)) (not (exact? n))) 1)
      ((< n 1) 1)
      ((> n 8) 8)
      (else n))))

(define (%shard-parse-args argv)
  (let loop ((xs argv) (mode #f) (name "shard") (jobs 1) (preludes '()) (tests '()))
    (if (null? xs)
        (list name jobs (reverse preludes) (reverse tests))
        (let ((a (car xs)))
          (cond
            ((string=? a "--name")
             (if (pair? (cdr xs))
                 (loop (cddr xs) mode (cadr xs) jobs preludes tests)
                 (loop (cdr xs) mode name jobs preludes tests)))
            ((string=? a "--jobs")
             (if (pair? (cdr xs))
                 (loop (cddr xs) mode name (%shard-clamp-jobs (cadr xs)) preludes tests)
                 (loop (cdr xs) mode name jobs preludes tests)))
            ((string=? a "--prelude")
             (loop (cdr xs) 'prelude name jobs preludes tests))
            ((string=? a "--tests")
             (loop (cdr xs) 'tests name jobs preludes tests))
            ((eq? mode 'prelude)
             (loop (cdr xs) mode name jobs (cons a preludes) tests))
            ((eq? mode 'tests)
             (loop (cdr xs) mode name jobs preludes (cons a tests)))
            (else
             (loop (cdr xs) mode name jobs preludes tests)))))))

(define (%shard-counter-zero? v)
  (cond
    ((number? v) (= v 0))
    ((and (pair? v) (number? (car v))) (= (car v) 0))
    (else #t)))

(define (%shard-counters-ok?)
  (let ((sf (guard (ex (else 0)) *suite-tests-failed*))
        (pf (guard (ex (else 0)) *pass-tests-failed*))
        (tf (guard (ex (else 0)) *tests-failed*)))
    (and (%shard-counter-zero? sf)
         (%shard-counter-zero? pf)
         (%shard-counter-zero? tf))))

(define (%shard-run-one tf)
  (if (or (not (%shard-safe-path? tf)) (not (file-exists? tf)))
      (list 'fail (string-append "Unsafe or missing test file (CWE-22): " tf))
      (begin
        (flush-all-ports)
        (let ((pid (sys-fork)))
          (if (= pid 0)
              ;; Copy-on-Write isolated child process
              (begin
                (guard (ex
                        (else
                         (display "  [SHARD EXCEPTION] ")
                         (display tf)
                         (display ": ")
                         (write ex)
                         (newline)
                         (flush-all-ports)
                         (sys-exit 1)))
                  (load tf)
                  (flush-all-ports)
                  (if (%shard-counters-ok?)
                      (sys-exit 0)
                      (sys-exit 1))))
              ;; Parent waits strictly for child completion
              (let-values (((wpid status) (sys-waitpid pid)))
                (if (and (sys-wait-exited? status)
                         (= (sys-wait-exit-status status) 0))
                    'ok
                    (list 'fail (list 'exit-code (sys-wait-exit-status status)
                                      'wait-status status)))))))))

(define (%shard-take-batch xs k)
  (let loop ((rest xs) (n k) (acc '()))
    (if (or (null? rest) (<= n 0))
        (cons (reverse acc) rest)
        (loop (cdr rest) (- n 1) (cons (car rest) acc)))))

(define (%shard-fork-one-logged tf idx parent-pid)
  (if (or (not (%shard-safe-path? tf)) (not (file-exists? tf)))
      (list idx tf #f #f (list 'fail (string-append "Unsafe or missing test file (CWE-22): " tf)))
      (let ((log-path (string-append "build/.shard_log_"
                                     (number->string parent-pid)
                                     "_"
                                     (number->string idx)
                                     ".tmp")))
        (flush-all-ports)
        (let ((pid (sys-fork)))
          (if (= pid 0)
              (let ((p (open-output-file log-path)))
                (guard (ex
                        (else
                         (with-output-to-port p
                           (lambda ()
                             (display "  [SHARD EXCEPTION] ")
                             (display tf)
                             (display ": ")
                             (write ex)
                             (newline)))
                         (flush-all-ports)
                         (close-output-port p)
                         (sys-exit 1)))
                  (with-output-to-port p
                    (lambda ()
                      (with-error-to-port p
                        (lambda ()
                          (load tf)
                          (flush-all-ports)))))
                  (close-output-port p)
                  (if (%shard-counters-ok?)
                      (sys-exit 0)
                      (sys-exit 1))))
              (list idx tf pid log-path #f))))))

(define (%shard-replay-and-remove-log! log-path)
  (if (and (string? log-path) (file-exists? log-path))
      (begin
        (guard (ex (else #f))
          (let ((txt (call-with-input-file log-path port->string)))
            (if (> (string-length txt) 0)
                (display txt))))
        (guard (ex (else #f))
          (sys-unlink log-path)))))

(define (%shard-wait-logged entry)
  (let ((tf (list-ref entry 1))
        (pid (list-ref entry 2))
        (log-path (list-ref entry 3))
        (preset-res (list-ref entry 4)))
    (if (not pid)
        (cons tf preset-res)
        (let-values (((wpid status) (sys-waitpid pid)))
          (let ((res (if (and (sys-wait-exited? status)
                              (= (sys-wait-exit-status status) 0))
                         'ok
                         (list 'fail (list 'exit-code (sys-wait-exit-status status)
                                           'wait-status status)))))
            (list tf res log-path))))))

(define (%shard-run-batch-parallel batch start-idx parent-pid)
  (let ((entries
         (let loop ((xs batch) (i start-idx) (acc '()))
           (if (null? xs)
               (reverse acc)
               (loop (cdr xs) (+ i 1)
                     (cons (%shard-fork-one-logged (car xs) i parent-pid) acc))))))
    (map %shard-wait-logged entries)))

(let* ((parsed (%shard-parse-args (cdr (command-line))))
       (shard-name (list-ref parsed 0))
       (jobs (list-ref parsed 1))
       (preludes (list-ref parsed 2))
       (tests (list-ref parsed 3))
       (parent-pid (sys-getpid)))
  (if (null? tests)
      (begin
        (display "run_scheme_shard: error: no --tests specified\n")
        (sys-exit 1)))
  (for-each
   (lambda (pf)
     (if (or (not (%shard-safe-path? pf)) (not (file-exists? pf)))
         (begin
           (display "run_scheme_shard: error: unsafe or missing prelude: ")
           (display pf)
           (newline)
           (sys-exit 1)))
     (load pf))
   preludes)
  (display "\n=== [Scheme Shard ")
  (display shard-name)
  (display ": running ")
  (display (length tests))
  (display " CoW-isolated suites")
  (if (> jobs 1)
      (begin
        (display " (jobs=")
        (display jobs)
        (display ")")))
  (display "] ===\n")
  (flush-all-ports)
  (let ((finish
         (lambda (passed failed)
           (let ((nf (length failed)))
             (display "=== [Shard ")
             (display shard-name)
             (display "] Passed: ")
             (display passed)
             (display " / ")
             (display (length tests))
             (display " (Failed: ")
             (display nf)
             (display ") ===\n")
             (flush-all-ports)
             (if (> nf 0)
                 (begin
                   (for-each
                    (lambda (f)
                      (display "  [SHARD FAIL] ")
                      (display (car f))
                      (display " -> ")
                      (write (cdr f))
                      (newline))
                    (reverse failed))
                   (flush-all-ports)
                   (sys-exit 1))
                 (sys-exit 0))))))
    (if (<= jobs 1)
        (let loop ((xs tests) (passed 0) (failed '()))
          (if (null? xs)
              (finish passed failed)
              (let* ((tf (car xs))
                     (r (%shard-run-one tf)))
                (if (eq? r 'ok)
                    (begin
                      (display "  [SHARD PASS] ")
                      (display tf)
                      (newline)
                      (flush-all-ports)
                      (loop (cdr xs) (+ passed 1) failed))
                    (begin
                      (display "  [SHARD FAIL] ")
                      (display tf)
                      (display " -> ")
                      (write (cdr r))
                      (newline)
                      (flush-all-ports)
                      (loop (cdr xs) passed (cons (cons tf (cdr r)) failed)))))))
        (let outer ((xs tests) (idx 0) (passed 0) (failed '()))
          (if (null? xs)
              (finish passed failed)
              (let* ((split (%shard-take-batch xs jobs))
                     (batch (car split))
                     (rest (cdr split))
                     (results (%shard-run-batch-parallel batch idx parent-pid)))
                (let inner ((rs results) (p passed) (fl failed))
                  (if (null? rs)
                      (outer rest (+ idx (length batch)) p fl)
                      (let* ((item (car rs))
                             (tf (list-ref item 0))
                             (r (list-ref item 1))
                             (log-path (if (pair? (cddr item)) (list-ref item 2) #f)))
                        (%shard-replay-and-remove-log! log-path)
                        (if (eq? r 'ok)
                            (begin
                              (display "  [SHARD PASS] ")
                              (display tf)
                              (newline)
                              (flush-all-ports)
                              (inner (cdr rs) (+ p 1) fl))
                            (begin
                              (display "  [SHARD FAIL] ")
                              (display tf)
                              (display " -> ")
                              (write (cdr r))
                              (newline)
                              (flush-all-ports)
                              (inner (cdr rs) p (cons (cons tf (cdr r)) fl)))))))))))))
