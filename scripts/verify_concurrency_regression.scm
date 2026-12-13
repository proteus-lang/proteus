;;; =======================================================================
;;; Concurrency Performance Regression Verification Script
;;; Compares benchmark results against baseline JSON to prevent performance
;;; regressions in Synapse Concurrency Runtime (Issue #1106 / #795).
;;; Requires: -l lib/core/json.scm
;;; =======================================================================

(define *max-json-chars* 5242880) ; 5 MiB CWE-400 limit

(define (error-exit msg)
  (display "Error: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 2))

;; CWE-22 path safety check: reject empty, NUL bytes, or '..' traversal components
(define (safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (let ((n (string-length path)))
         (let loop ((i 0))
           (cond
             ((>= i n) #t)
             ((= (char->integer (string-ref path i)) 0) #f)
             (else (loop (+ i 1))))))
       (let ((n (string-length path)))
         (let seg-loop ((i 0))
           (if (>= i n)
               #t
               (let ((slash
                      (let find-slash ((j i))
                        (cond
                          ((>= j n) j)
                          ((or (char=? (string-ref path j) #\/)
                               (char=? (string-ref path j) #\\)) j)
                          (else (find-slash (+ j 1)))))))
                 (let ((seg (substring path i slash)))
                   (if (string=? seg "..")
                       #f
                       (seg-loop (+ slash 1))))))))))

(define (read-file-bounded path max-chars)
  (if (not (file-exists? path))
      (error-exit (string-append "JSON file not found: " path)))
  (let ((p (open-input-file path)))
    (let loop ((chunks '()) (buf '()) (buf-len 0) (total 0))
      (let ((ch (read-char p)))
        (cond
          ((eof-object? ch)
           (close-input-port p)
           (let ((tail (list->string (reverse buf))))
             (apply string-append (reverse (cons tail chunks)))))
          ((>= total max-chars)
           (close-input-port p)
           (error-exit (string-append "JSON file exceeds size limit (CWE-400): " path)))
          (else
           (let ((next-buf (cons ch buf))
                 (next-len (+ buf-len 1)))
             (if (>= next-len 4096)
                 (loop (cons (list->string (reverse next-buf)) chunks) '() 0 (+ total 1))
                 (loop chunks next-buf next-len (+ total 1))))))))))

(define (load-json-alist path)
  (let ((text (read-file-bounded path *max-json-chars*)))
    (guard (ex (else (error-exit (string-append "Failed to parse JSON file: " path))))
      (let* ((p (open-input-string text))
             (val (json-read p)))
        (close-input-port p)
        (if (or (null? val) (pair? val))
            val
            (error-exit (string-append "Expected JSON object in: " path)))))))

(define (json-get-number obj key default-val)
  (let ((entry (assq key obj)))
    (if (and entry (number? (cdr entry)))
        (+ 0.0 (cdr entry))
        (+ 0.0 default-val))))

(define (json-get-string obj key default-val)
  (let ((entry (assq key obj)))
    (if entry
        (let ((v (cdr entry)))
          (cond
            ((string? v) v)
            ((symbol? v) (symbol->string v))
            (else default-val)))
        default-val)))

(define (parse-nonneg-float s flag-name)
  (let ((n (string->number s)))
    (if (and n (number? n) (real? n) (finite? n) (>= n 0.0))
        (+ 0.0 n)
        (error-exit (string-append "Invalid non-negative number for " flag-name ": " s)))))

(define (parse-args raw-args)
  (let ((args (if (and (pair? raw-args) (string=? (car raw-args) "--"))
                  (cdr raw-args)
                  raw-args)))
    (let loop ((xs args)
               (cur-path #f)
               (base-path #f)
               (tput-thresh 0.20)
               (spawn-thresh 0.50))
      (if (null? xs)
          (begin
            (if (not cur-path)
                (error-exit "--current is required"))
            (if (not base-path)
                (error-exit "--baseline is required"))
            (list cur-path base-path tput-thresh spawn-thresh))
          (let ((a (car xs)))
            (cond
              ((or (string=? a "-h") (string=? a "--help"))
               (display "Usage: verify_concurrency_regression.scm --current PATH --baseline PATH [--throughput-threshold F] [--spawn-threshold F]\n")
               (exit 0))
              ((string=? a "--current")
               (if (null? (cdr xs))
                   (error-exit "--current requires a value")
                   (loop (cddr xs) (cadr xs) base-path tput-thresh spawn-thresh)))
              ((string=? a "--baseline")
               (if (null? (cdr xs))
                   (error-exit "--baseline requires a value")
                   (loop (cddr xs) cur-path (cadr xs) tput-thresh spawn-thresh)))
              ((string=? a "--throughput-threshold")
               (if (null? (cdr xs))
                   (error-exit "--throughput-threshold requires a value")
                   (loop (cddr xs) cur-path base-path
                         (parse-nonneg-float (cadr xs) "--throughput-threshold")
                         spawn-thresh)))
              ((string=? a "--spawn-threshold")
               (if (null? (cdr xs))
                   (error-exit "--spawn-threshold requires a value")
                   (loop (cddr xs) cur-path base-path tput-thresh
                         (parse-nonneg-float (cadr xs) "--spawn-threshold"))))
              (else
               (error-exit (string-append "Unknown argument: " a)))))))))

(define (format-int-commas n)
  (let* ((k (inexact->exact (truncate n)))
         (neg? (< k 0))
         (s (number->string (abs k)))
         (len (string-length s)))
    (let loop ((i (- len 1)) (cnt 0) (acc '()))
      (if (< i 0)
          (let ((body (list->string acc)))
            (if neg? (string-append "-" body) body))
          (let ((ch (string-ref s i)))
            (if (and (> cnt 0) (= (modulo cnt 3) 0))
                (loop (- i 1) (+ cnt 1) (cons ch (cons #\, acc)))
                (loop (- i 1) (+ cnt 1) (cons ch acc))))))))

(define (format-int-round x)
  (number->string (inexact->exact (round x))))

(define (format-fixed-1 x signed?)
  (let* ((neg? (< x 0.0))
         (scaled (inexact->exact (round (* (abs x) 10.0))))
         (whole (quotient scaled 10))
         (frac (remainder scaled 10))
         (body (string-append (number->string whole) "." (number->string frac))))
    (cond
      (neg? (string-append "-" body))
      (signed? (string-append "+" body))
      (else body))))

(define (repeat-char ch count)
  (let loop ((i 0) (acc '()))
    (if (>= i count)
        (list->string acc)
        (loop (+ i 1) (cons ch acc)))))

(define (main)
  (let* ((parsed (parse-args (cdr (command-line))))
         (cur-path (car parsed))
         (base-path (cadr parsed))
         (tput-thresh (caddr parsed))
         (spawn-thresh (cadddr parsed)))
    (if (not (safe-path? cur-path))
        (error-exit (string-append "Unsafe path for --current (CWE-22): " cur-path)))
    (if (not (safe-path? base-path))
        (error-exit (string-append "Unsafe path for --baseline (CWE-22): " base-path)))
    (let* ((current (load-json-alist cur-path))
           (baseline (load-json-alist base-path))
           (failures '())
           (sep (repeat-char #\= 70)))
      (newline)
      (display sep) (newline)
      (display " SYNAPSE CONCURRENCY PERFORMANCE REGRESSION AUDIT (Issue #795)") (newline)
      (display sep) (newline)

      ;; 1. Throughput Audit
      (let* ((cur-tput (json-get-number current 'microtasks_throughput 0.0))
             (base-tput (json-get-number baseline 'microtasks_throughput 1000000.0))
             (min-allowable (* base-tput (- 1.0 tput-thresh)))
             (tput-ratio (if (> base-tput 0.0)
                             (* (/ (- cur-tput base-tput) base-tput) 100.0)
                             0.0)))
        (display "  Throughput:   Current = ")
        (display (format-int-commas cur-tput))
        (display " tasks/sec") (newline)
        (display "                Baseline = ")
        (display (format-int-commas base-tput))
        (display " tasks/sec (")
        (display (format-fixed-1 tput-ratio #t))
        (display "%)") (newline)
        (display "                Threshold = >= ")
        (display (format-int-commas min-allowable))
        (display " tasks/sec (-")
        (display (format-int-round (* tput-thresh 100.0)))
        (display "%)") (newline)
        (cond
          ((< cur-tput min-allowable)
           (set! failures
                 (cons (string-append "Throughput regression: "
                                      (format-int-round cur-tput)
                                      " < minimum "
                                      (format-int-round min-allowable)
                                      " tasks/sec ("
                                      (format-fixed-1 tput-ratio #f)
                                      "%)")
                       failures)))
          ((< cur-tput 1000000.0)
           (set! failures
                 (cons (string-append "DoD absolute criteria violation: throughput "
                                      (format-int-round cur-tput)
                                      " < 1,000,000 tasks/sec")
                       failures)))))

      ;; 2. Spawn Time Audit
      (let* ((cur-spawn (json-get-number current 'microtasks_spawn_ms 0.0))
             (base-spawn (json-get-number baseline 'microtasks_spawn_ms 100.0))
             (max-allowable (* base-spawn (+ 1.0 spawn-thresh)))
             (spawn-ratio (if (> base-spawn 0.0)
                              (* (/ (- cur-spawn base-spawn) base-spawn) 100.0)
                              0.0)))
        (display "  Spawn Time:   Current = ")
        (display (format-int-round cur-spawn))
        (display " ms") (newline)
        (display "                Baseline = ")
        (display (format-int-round base-spawn))
        (display " ms (")
        (display (format-fixed-1 spawn-ratio #t))
        (display "%)") (newline)
        (display "                Threshold = <= ")
        (display (format-int-round max-allowable))
        (display " ms (+")
        (display (format-int-round (* spawn-thresh 100.0)))
        (display "%)") (newline)
        (cond
          ((> cur-spawn max-allowable)
           (set! failures
                 (cons (string-append "Spawn time regression: "
                                      (format-int-round cur-spawn)
                                      " ms > maximum "
                                      (format-int-round max-allowable)
                                      " ms ("
                                      (format-fixed-1 spawn-ratio #t)
                                      "%)")
                       failures)))
          ((> cur-spawn 250.0)
           (set! failures
                 (cons (string-append "DoD absolute criteria violation: spawn time "
                                      (format-int-round cur-spawn)
                                      " ms > 250 ms")
                       failures)))))

      ;; 3. Status Audit
      (let ((cur-status (json-get-string current 'microtasks_status "UNKNOWN")))
        (if (not (string=? cur-status "PASS"))
            (set! failures
                  (cons (string-append "Benchmark self-reported status is " cur-status)
                        failures))))

      (display sep) (newline)
      (if (pair? failures)
          (begin
            (display " [REGRESSION AUDIT FAILED]") (newline)
            (for-each (lambda (msg)
                        (display "   - FAIL: ")
                        (display msg)
                        (newline))
                      (reverse failures))
            (display sep) (newline) (newline)
            (exit 1))
          (begin
            (display " [REGRESSION AUDIT PASSED] All metrics within strict DoD & baseline tolerances.")
            (newline)
            (display sep) (newline) (newline)
            (exit 0))))))

(main)
