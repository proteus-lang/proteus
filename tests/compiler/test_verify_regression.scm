;;; =======================================================================
;;; Unit & Integration Tests for Statistical Regression Verifier (Issue #1107)
;;; Covers: incbeta, student-t-sf, welch-t-test, evaluate-latency-regression,
;;;         canonical vs latest E2E, synthetic regressions, trio check, and
;;;         CWE-22 / CWE-400 / malformed JSON security guards.
;;; Requires: -l lib/core/json.scm -l benchmarks/stats_regression.scm
;;; =======================================================================

(define *test-pass-count* 0)
(define *test-fail-count* 0)

(define (assert-true name cond?)
  (if cond?
      (set! *test-pass-count* (+ *test-pass-count* 1))
      (begin
        (set! *test-fail-count* (+ *test-fail-count* 1))
        (display (string-append "[FAIL] " name "\n") (current-error-port)))))

(define (assert-equal name actual expected)
  (if (equal? actual expected)
      (set! *test-pass-count* (+ *test-pass-count* 1))
      (begin
        (set! *test-fail-count* (+ *test-fail-count* 1))
        (display (string-append "[FAIL] " name ": expected ") (current-error-port))
        (write expected (current-error-port))
        (display ", got " (current-error-port))
        (write actual (current-error-port))
        (newline (current-error-port)))))

(define (assert-approx name actual expected tol)
  (let ((ea (exact-from-real actual))
        (ee (exact-from-real expected))
        (et (exact-from-real tol)))
    (if (<= (abs (- ea ee)) et)
        (set! *test-pass-count* (+ *test-pass-count* 1))
        (begin
          (set! *test-fail-count* (+ *test-fail-count* 1))
          (display (string-append "[FAIL] " name ": expected ~"
                                  (format-fixed ee 8) ", got "
                                  (format-fixed ea 8) "\n")
                   (current-error-port))))))

(define (assert-raises name thunk)
  (let ((raised? (guard (ex (else #t))
                   (thunk)
                   #f)))
    (assert-true name raised?)))

(define (string-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? needle (substring hay i (+ i nlen))) #t)
            (else (loop (+ i 1))))))))

(define (parse-tmp-dir-arg raw-args)
  (let ((args (if (and (pair? raw-args) (string=? (car raw-args) "--"))
                  (cdr raw-args)
                  raw-args)))
    (let loop ((xs args))
      (cond
        ((null? xs) "build/test_verify_regression_tmp")
        ((and (string=? (car xs) "--tmp-dir") (pair? (cdr xs)))
         (cadr xs))
        (else (loop (cdr xs)))))))

(define (write-bench-pair dir-path prefix base-x86 curr-x86)
  (let ((bfile (string-append dir-path "/" prefix "_base.json"))
        (cfile (string-append dir-path "/" prefix "_curr.json")))
    (write-text-file
      bfile
      (json->string
        (list (cons 'results
                    (vector (list (cons 'id "w1")
                                  (cons 'name "Workload 1")
                                  (cons 'x86 base-x86)))))))
    (write-text-file
      cfile
      (json->string
        (list (cons 'results
                    (vector (list (cons 'id "w1")
                                  (cons 'name "Workload 1")
                                  (cons 'x86 curr-x86)))))))
    (cons bfile cfile)))

(define (test-incbeta-and-student-t-sf)
  (display "test_incbeta_and_student_t_sf_symmetry_and_tails ... ")
  (assert-equal "incbeta(2,3,0)" (incbeta 2 3 0) 0)
  (assert-equal "incbeta(2,3,1)" (incbeta 2 3 1) 1)
  (assert-approx "student-t-sf(0, 10)" (student-t-sf 0 10) 1/2 1/1000000)
  (assert-true "student-t-sf(8, 10) < 1e-4" (< (student-t-sf 8 10) 1/10000))
  (assert-true "student-t-sf(-3, 10) > 0.99" (> (student-t-sf -3 10) 99/100))
  (let ((p-large (student-t-sf 196/100 150)))
    (assert-true "student-t-sf(1.96, 150) > 0.02" (> p-large 2/100))
    (assert-true "student-t-sf(1.96, 150) < 0.03" (< p-large 3/100)))
  (assert-equal "student-t-sf(1, 0) guard" (student-t-sf 1 0) 1)
  (display "ok\n"))

(define (test-welch-t-test)
  (display "test_welch_t_test_samples_and_summary ... ")
  ;; Clear regression in raw samples
  (let* ((r1 (welch-t-test-opts
               (list 10 102/10 98/10 101/10 99/10 10)
               (list 15 151/10 149/10 152/10 148/10 15)
               '()))
         (t1 (car r1))
         (df1 (cadr r1))
         (p1 (caddr r1)))
    (assert-true "welch samples t > 20" (> t1 20))
    (assert-true "welch samples df > 1" (> df1 1))
    (assert-true "welch samples p < 0.001" (< p1 1/1000)))
  ;; Identical distributions
  (let* ((r2 (welch-t-test-opts '() '()
               (list (cons 'mean1 5) (cons 'std1 1/2) (cons 'n1 10)
                     (cons 'mean2 5) (cons 'std2 1/2) (cons 'n2 10))))
         (t2 (car r2))
         (p2 (caddr r2)))
    (assert-approx "welch equal t == 0" t2 0 1/1000000)
    (assert-approx "welch equal p == 0.5" p2 1/2 1/1000000))
  ;; Zero variance and n <= 1 guards (CWE-369)
  (let ((r3 (welch-t-test-opts '() '()
              (list (cons 'mean1 1) (cons 'std1 0) (cons 'n1 5)
                    (cons 'mean2 2) (cons 'std2 0) (cons 'n2 5)))))
    (assert-equal "welch zero-var t == 999" (car r3) 999)
    (assert-equal "welch zero-var p == 0" (caddr r3) 0))
  (let ((r4 (welch-t-test-opts (list 1) (list 2)
              (list (cons 'mean1 1) (cons 'std1 1/10) (cons 'n1 1)
                    (cons 'mean2 2) (cons 'std2 1/10) (cons 'n2 1)))))
    (assert-equal "welch n=1 df == 1" (cadr r4) 1)
    (assert-true "welch n=1 p < 0.01" (< (caddr r4) 1/100)))
  ;; Small std (0.226324, n=30 vs 0.107768, n=10) must NOT underflow denom -> df must remain > 25
  (let ((r5 (welch-t-test-opts '() '()
              (list (cons 'mean1 4174575/1000000) (cons 'std1 226324/1000000) (cons 'n1 30)
                    (cons 'mean2 1812887/1000000) (cons 'std2 107768/1000000) (cons 'n2 10)))))
    (assert-true "welch small std df > 25" (> (cadr r5) 25))
    (assert-approx "welch fib_30 t ~ -44.09" (car r5) -4409/100 1/10))
  (display "ok\n"))

(define (test-evaluate-latency-regression)
  (display "test_evaluate_latency_regression_classifications ... ")
  ;; 1. Speedup -> PASS
  (let ((res-fast (evaluate-latency-regression
                    (list (cons 'mean_ms 10) (cons 'std_ms 1/5))
                    (list (cons 'mean_ms 5) (cons 'std_ms 1/10))
                    15 1/20 30 10 #t)))
    (assert-equal "speedup PASS" (json-get-string res-fast 'status "") "PASS"))
  ;; 2. Within threshold -> PASS
  (let ((res-ok (evaluate-latency-regression
                  (list (cons 'mean_ms 10) (cons 'std_ms 1/5))
                  (list (cons 'mean_ms 105/10) (cons 'std_ms 1/5))
                  15 1/20 30 10 #t)))
    (assert-equal "within threshold PASS" (json-get-string res-ok 'status "") "PASS"))
  ;; 3. Significant slowdown -> FAIL
  (let ((res-fail (evaluate-latency-regression
                    (list (cons 'mean_ms 10) (cons 'std_ms 1/5))
                    (list (cons 'mean_ms 14) (cons 'std_ms 1/5))
                    15 1/20 30 10 #t)))
    (assert-equal "significant slowdown FAIL" (json-get-string res-fail 'status "") "FAIL")
    (assert-true "significant slowdown has_stats" (json-alist-ref res-fail 'has_stats #f))
    (assert-true "significant slowdown p < 0.05" (< (json-alist-ref res-fail 'p_value 1) 1/20)))
  ;; 4. High variance noisy slowdown -> WARN
  (let ((res-warn (evaluate-latency-regression
                    (list (cons 'mean_ms 10) (cons 'std_ms 1/2))
                    (list (cons 'mean_ms 13) (cons 'std_ms 8))
                    15 1/20 30 5 #t)))
    (assert-equal "noisy slowdown WARN" (json-get-string res-warn 'status "") "WARN")
    (assert-true "noisy slowdown p >= 0.05" (>= (json-alist-ref res-warn 'p_value 0) 1/20)))
  ;; 5. Disabled stats (--no-stats) -> FAIL regardless of variance
  (let ((res-no-stats (evaluate-latency-regression
                        (list (cons 'mean_ms 10) (cons 'std_ms 1/2))
                        (list (cons 'mean_ms 13) (cons 'std_ms 8))
                        15 1/20 30 5 #f)))
    (assert-equal "no-stats FAIL" (json-get-string res-no-stats 'status "") "FAIL")
    (assert-equal "no-stats has_stats=#f" (json-alist-ref res-no-stats 'has_stats #t) #f))
  (display "ok\n"))

(define (test-canonical-vs-latest-e2e tmp-dir)
  (display "test_ported_canonical_vs_latest_baselines ... ")
  (let* ((md-path (string-append tmp-dir "/report.md"))
         (json-path (string-append tmp-dir "/report.json"))
         (rc (verify-regression-opts
               (list (cons 'baseline "benchmarks/baselines/canonical_baseline.json")
                     (cons 'current "benchmarks/baselines/latest.json")
                     (cons 'report md-path)
                     (cons 'json_out json-path)))))
    (assert-equal "canonical vs latest rc=0" rc 0)
    (assert-true "markdown report exists" (file-exists? md-path))
    (assert-true "json report exists" (file-exists? json-path))
    (let* ((payload (load-json-safe json-path))
           (checks (vector->list (json-get-vector payload 'checks)))
           (failures (vector->list (json-get-vector payload 'failures)))
           (lat-checks (let loop ((xs checks) (acc '()))
                         (if (null? xs)
                             (reverse acc)
                             (let ((c (car xs)))
                               (if (string=? (json-get-string c 'metric "") "Latency (mean_ms)")
                                   (loop (cdr xs) (cons c acc))
                                   (loop (cdr xs) acc)))))))
      (assert-equal "payload status PASS" (json-get-string payload 'status "") "PASS")
      (assert-equal "payload failures == 0" (length failures) 0)
      (assert-equal "6 latency checks" (length lat-checks) 6)
      (for-each
       (lambda (chk)
         (let ((w (json-get-string chk 'welch "")))
           (assert-true "welch has t=" (string-contains? w "t="))
           (assert-true "welch has p=" (string-contains? w "p="))))
       lat-checks)
      ;; Verify exact Python reference parity on fib_30 and vector_100k
      (let ((fib (car lat-checks))
            (vec (car (reverse lat-checks))))
        (assert-equal "fib_30 welch string" (json-get-string fib 'welch "") "t=-44.09, p=1.0000")
        (assert-equal "vector_100k welch string" (json-get-string vec 'welch "") "t=-1.70, p=0.9500"))))
  (display "ok\n"))

(define (test-synthetic-regressions tmp-dir)
  (display "test_synthetic_significant_and_noisy_and_size_and_instructions_regressions ... ")
  ;; 1. Significant regression -> exit 1
  (let* ((p1 (write-bench-pair tmp-dir "sig"
               (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2) (cons 'size_bytes 10000))
               (list (cons 'mean_ms 15.0) (cons 'std_ms 0.2) (cons 'size_bytes 10000))))
         (rc1 (verify-regression-opts
                (list (cons 'baseline (car p1))
                      (cons 'current (cdr p1))
                      (cons 'report (string-append tmp-dir "/r1.md"))))))
    (assert-equal "synthetic significant regression rc=1" rc1 1))
  ;; 2. Noisy slowdown -> exit 0 default, exit 1 strict
  (let* ((p2 (write-bench-pair tmp-dir "noisy"
               (list (cons 'mean_ms 10.0) (cons 'std_ms 0.5) (cons 'size_bytes 10000))
               (list (cons 'mean_ms 13.0) (cons 'std_ms 8.0) (cons 'size_bytes 10000))))
         (rc2d (verify-regression-opts
                 (list (cons 'baseline (car p2))
                       (cons 'current (cdr p2))
                       (cons 'current_iters 5)
                       (cons 'report (string-append tmp-dir "/r2.md"))
                       (cons 'strict #f))))
         (rc2s (verify-regression-opts
                 (list (cons 'baseline (car p2))
                       (cons 'current (cdr p2))
                       (cons 'current_iters 5)
                       (cons 'report (string-append tmp-dir "/r2s.md"))
                       (cons 'strict #t)))))
    (assert-equal "synthetic noisy rc=0" rc2d 0)
    (assert-equal "synthetic noisy strict rc=1" rc2s 1))
  ;; 3. Binary bloat -> exit 1
  (let* ((p3 (write-bench-pair tmp-dir "bloat"
               (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2) (cons 'size_bytes 10000))
               (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2) (cons 'size_bytes 11000))))
         (rc3 (verify-regression-opts
                (list (cons 'baseline (car p3))
                      (cons 'current (cdr p3))
                      (cons 'report (string-append tmp-dir "/r3.md"))))))
    (assert-equal "synthetic binary bloat rc=1" rc3 1))
  ;; 4. Instruction count growth -> WARN + exit 0
  (let ((b4 (string-append tmp-dir "/ins_base.json"))
        (c4 (string-append tmp-dir "/ins_curr.json"))
        (j4 (string-append tmp-dir "/ins_out.json")))
    (write-text-file b4
      (json->string
        (list (cons 'results
                    (vector (list (cons 'id "w1") (cons 'name "Workload 1")
                                  (cons 'x86 (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2) (cons 'size_bytes 10000)))
                                  (cons 'perf (list (cons 'x86 (list (cons 'instructions 100000)))))))))))
    (write-text-file c4
      (json->string
        (list (cons 'results
                    (vector (list (cons 'id "w1") (cons 'name "Workload 1")
                                  (cons 'x86 (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2) (cons 'size_bytes 10000)))
                                  (cons 'perf (list (cons 'x86 (list (cons 'instructions 120000)))))))))))
    (let ((rc4 (verify-regression-opts
                 (list (cons 'baseline b4)
                       (cons 'current c4)
                       (cons 'report #f)
                       (cons 'json_out j4)))))
      (assert-equal "instruction growth rc=0" rc4 0)
      (let ((p4 (load-json-safe j4)))
        (assert-equal "instruction growth overall WARNING" (json-get-string p4 'status "") "WARNING")
        (assert-equal "instruction growth 1 warning" (vector-length (json-get-vector p4 'warnings)) 1))))
  (display "ok\n"))

(define (test-trio-check tmp-dir)
  (display "test_trio_check_regression ... ")
  (let ((base-file (string-append tmp-dir "/trio_base.json")))
    (write-text-file base-file
      (json->string
        (list (cons 'results
                    (vector (list (cons 'workload_id "fib_loop")
                                  (cons 'proteus_aot
                                        (list (cons 'mean_ms 10.0) (cons 'std_ms 0.2)
                                              (cons 'raw_samples_ms (vector 9.8 10.0 10.2 9.9 10.1))))
                                  (cons 'proteus_jit
                                        (list (cons 'mean_ms 20.0) (cons 'std_ms 0.5)
                                              (cons 'raw_samples_ms (vector 19.5 20.0 20.5 19.8 20.2))))))))))
    (let* ((curr-sig
            (list (list (cons 'workload_id "fib_loop")
                        (cons 'proteus_aot
                              (list (cons 'mean_ms 18) (cons 'std_ms 1/5)
                                    (cons 'raw_samples_ms (vector 178/10 18 182/10 179/10 181/10))))
                        (cons 'proteus_jit
                              (list (cons 'mean_ms 201/10) (cons 'std_ms 1/2)
                                    (cons 'raw_samples_ms (vector 196/10 201/10 206/10 199/10 203/10)))))))
           (res1 (check-trio-regression curr-sig base-file 3/2 1/20 #f))
           (f1 (car res1))
           (w1 (cadr res1)))
      (assert-equal "trio sig 1 failure" (length f1) 1)
      (assert-true "trio sig mentions Proteus AOT" (string-contains? (car f1) "REGRESSION in fib_loop (Proteus AOT)"))
      (assert-true "trio sig mentions t=" (string-contains? (car f1) "t="))
      (assert-equal "trio sig 0 warnings" (length w1) 0)
      ;; High-variance slowdown
      (let* ((curr-noisy
              (list (list (cons 'workload_id "fib_loop")
                          (cons 'proteus_aot
                                (list (cons 'mean_ms 16) (cons 'std_ms 10)
                                      (cons 'raw_samples_ms (vector 5 10 20 29))))
                          (cons 'proteus_jit
                                (list (cons 'mean_ms 20) (cons 'std_ms 1/2)
                                      (cons 'raw_samples_ms (vector 195/10 20 205/10 198/10 202/10)))))))
             (res-n (check-trio-regression curr-noisy base-file 3/2 1/20 #f))
             (res-s (check-trio-regression curr-noisy base-file 3/2 1/20 #t))
             (res-incompat (check-trio-regression curr-sig "benchmarks/baselines/canonical_baseline.json" 3/2 1/20 #f)))
        (assert-equal "trio noisy 0 failures" (length (car res-n)) 0)
        (assert-equal "trio noisy 1 warning" (length (cadr res-n)) 1)
        (assert-equal "trio strict 1 failure" (length (car res-s)) 1)
        (assert-equal "trio incompat 0 failures" (length (car res-incompat)) 0)
        (assert-equal "trio incompat 1 warning" (length (cadr res-incompat)) 1))))
  (display "ok\n"))

(define (test-security-guards tmp-dir)
  (display "test_security_cwe22_cwe400_and_malformed_json ... ")
  ;; CWE-22 path traversal & out-of-root absolute paths
  (assert-raises "CWE-22 dotdot" (lambda () (validate-safe-path "../etc/passwd")))
  (assert-raises "CWE-22 nested dotdot" (lambda () (validate-safe-path "benchmarks/../../etc/passwd")))
  (assert-raises "CWE-22 /etc/passwd" (lambda () (validate-safe-path "/etc/passwd")))
  (assert-raises "CWE-22 /tmp_evil" (lambda () (validate-safe-path "/tmp_evil/foo.json")))
  (assert-raises "CWE-22 empty" (lambda () (validate-safe-path "")))
  (assert-raises "CWE-22 ctrl byte" (lambda () (validate-safe-path (string-append "/tmp/a" (string (integer->char 10)) "b"))))
  ;; Malformed JSON & CWE-400 bounded read
  (let ((bad-json (string-append tmp-dir "/malformed.json"))
        (big-json (string-append tmp-dir "/toobig.json")))
    (write-text-file bad-json "{broken json")
    (assert-raises "malformed JSON rejected" (lambda () (load-json-safe bad-json)))
    (write-text-file big-json "{\"a\": 12345678901234567890}")
    (assert-raises "CWE-400 size limit enforced" (lambda () (load-json-safe-bounded big-json 10)))
    (assert-equal "missing baseline returns rc=1"
                  (verify-regression-opts
                    (list (cons 'baseline (string-append tmp-dir "/nonexistent.json"))
                          (cons 'current "benchmarks/baselines/latest.json")))
                  1))
  (display "ok\n"))

(define (main)
  (let ((tmp-dir (parse-tmp-dir-arg (cdr (command-line)))))
    (test-incbeta-and-student-t-sf)
    (test-welch-t-test)
    (test-evaluate-latency-regression)
    (test-canonical-vs-latest-e2e tmp-dir)
    (test-synthetic-regressions tmp-dir)
    (test-trio-check tmp-dir)
    (test-security-guards tmp-dir)
    (display "----------------------------------------------------------------------\n")
    (display (string-append "Ran " (number->string (+ *test-pass-count* *test-fail-count*))
                            " assertions: " (number->string *test-pass-count*) " passed, "
                            (number->string *test-fail-count*) " failed.\n"))
    (if (> *test-fail-count* 0)
        (exit 1)
        (exit 0))))

(main)
