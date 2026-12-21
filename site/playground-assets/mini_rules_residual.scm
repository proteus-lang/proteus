;;; Tower-Collapsed Residual Rule Program (1st Futamura Projection)
;;; Source rule: examples/dsl/mini_rules/sample.rules
;;; Positional integer args: status latency port is_external
;;; Exit code: 0=ALLOW, 1=DROP, 2=ALERT (64 on invalid/missing arguments)

(define (parse-exact-int s)
  (let ((n (string->number s)))
    (if (and n (integer? n) (exact? n)) n #f)))

(define (parse-rule-args raw-args expected-count)
  (let ((vals (make-vector (if (> expected-count 0) expected-count 1) 0)))
    (let loop ((xs raw-args) (i 0))
      (cond
        ((= i expected-count)
         (if (null? xs)
             vals
             (begin
               (display "error: too many arguments\n" (current-error-port))
               (exit 64))))
        ((null? xs)
         (display "error: missing required integer argument(s)\n" (current-error-port))
         (exit 64))
        (else
         (let ((n (parse-exact-int (car xs))))
           (if (not n)
               (begin
                 (display "error: expected exact integer argument, got: " (current-error-port))
                 (display (car xs) (current-error-port))
                 (newline (current-error-port))
                 (exit 64))
               (begin
                 (vector-set! vals i n)
                 (loop (cdr xs) (+ i 1))))))))))

(let ((vals (parse-rule-args (cdr (command-line)) 4))) (let ((status (vector-ref vals 0)) (latency (vector-ref vals 1)) (port (vector-ref vals 2)) (is_external (vector-ref vals 3))) (exit (if (and (>= status 500) (> latency 200)) 2 (if (and (= port 22) (= is_external 1)) 1 0)))))
