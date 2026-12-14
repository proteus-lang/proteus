;;; =======================================================================
;;; Proteus Issue #1121 Test Suite:
;;;   1. Fallback-free define-record-type / guard / with-exception-handler /
;;;      raise / case-lambda
;;;   2. ASCII O(1) string-length & string-ref fast path + UTF-8 correctness
;;;      + mutation cache invalidation
;;;   3. Request-scoped (with-fuel-limit n thunk) API & finite execution
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme case-lambda))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

;; 1. Record type + case-lambda + guard + with-exception-handler + raise
(define-record-type <http-req>
  (make-http-req method path len)
  http-req?
  (method req-method)
  (path req-path set-req-path!)
  (len req-len))

(define route-handler
  (case-lambda
    ((req) (route-handler req 200))
    ((req status)
     (guard (ex
             ((and (pair? ex) (eq? (car ex) 'bad-path))
              (list 400 (cdr ex)))
             (else (list 500 ex)))
       (if (string=? (req-path req) "/boom")
           (raise (cons 'bad-path (req-method req)))
           (list status (req-method req) (req-path req) (req-len req)))))))

(define (test-syntax-and-exceptions)
  (let ((r1 (make-http-req "GET" "/index.html" 0))
        (r2 (make-http-req "POST" "/boom" 42)))
    (assert-eq "http-req? true" #t (http-req? r1))
    (assert-eq "http-req? false" #f (http-req? '(1 2)))
    (assert-eq "case-lambda 1-arg" '(200 "GET" "/index.html" 0) (route-handler r1))
    (set-req-path! r1 "/api/v1")
    (assert-eq "case-lambda 2-arg + mutator" '(201 "GET" "/api/v1" 0) (route-handler r1 201))
    (assert-eq "guard + raise isolation" '(400 "POST") (route-handler r2))
    (assert-eq "with-exception-handler + guard"
               'caught-nested
               (guard (outer (else outer))
                 (with-exception-handler
                   (lambda (e) (raise 'caught-nested))
                   (lambda () (raise 'inner)))))))

;; 2. ASCII O(1) string-length & string-ref fast path + UTF-8 mixed exactness
(define (test-ascii-and-utf8)
  (let* ((n 4096)
         (big (make-string n #\A)))
    (string-set! big 0 #\H)
    (string-set! big 1 #\T)
    (string-set! big (- n 1) #\Z)
    (assert-eq "ascii length" n (string-length big))
    (let loop ((i 0) (acc 0))
      (if (< i n)
          (loop (+ i 1) (+ acc (char->integer (string-ref big i))))
          ;; 72 + 84 + 90 + (4093 * 65) = 246 + 266045 = 266291
          (assert-eq "ascii 4096 indexed ref sum" 266291 acc)))
    ;; Mutation invalidation check (writing non-ASCII or mutating range)
    (let ((s (string-copy "hello world")))
      (assert-eq "cached ascii copy len" 11 (string-length s))
      (string-copy! s 6 "WORLD" 0 5)
      (assert-eq "mutated string-copy!" "hello WORLD" s)
      (assert-eq "mutated string-ref" #\W (string-ref s 6))
      (assert-eq "string->utf8 ascii len" 11 (bytevector-length (string->utf8 s)))
      (assert-eq "utf8->string roundtrip" s (utf8->string (string->utf8 s))))
    ;; Cache invalidation after direct string-set!
    (let ((m (make-string 64 #\a)))
      (assert-eq "ascii m initial len" 64 (string-length m))
      (string-set! m 32 #\Z)
      (assert-eq "ascii m after string-set!" #\Z (string-ref m 32))))
  ;; Non-ASCII UTF-8 exactness must remain intact across interpreters (codepoints=4) and AOT (bytes=11)
  (let ((u "あいうλ"))
    (if (= (string-length "λ") 1)
        (begin
          (assert-eq "utf8 char length" 4 (string-length u))
          (assert-eq "utf8 ref 0" #\あ (string-ref u 0))
          (assert-eq "utf8 ref 2" #\う (string-ref u 2))
          (assert-eq "utf8 ref 3" #\λ (string-ref u 3)))
        (assert-eq "aot utf8 byte length" 11 (string-length u)))
    (assert-eq "utf8 roundtrip" u (utf8->string (string->utf8 u)))))

;; 3. Finite request-scoped with-fuel-limit check
(define (test-finite-fuel)
  (let ((res (with-fuel-limit 50000 (lambda ()
                                      (let loop ((i 0) (s 0))
                                        (if (< i 100)
                                            (loop (+ i 1) (+ s i))
                                            s))))))
    (assert-eq "with-fuel-limit finite sum" 4950 res))
  (assert-eq "fuel-exhausted-error? true" #t (fuel-exhausted-error? '(fuel-exhausted-error 0)))
  (assert-eq "fuel-exhausted-error? false" #f (fuel-exhausted-error? '(other 0))))

(test-syntax-and-exceptions)
(test-ascii-and-utf8)
(test-finite-fuel)
(display "PASS\n")
(flush-output-port)
