;;; =======================================================================
;;; Unit Test Suite for Multi-Engine R7RS Runner Core
;;; (tests/r7rs/test_run_r7rs_jit_cng.scm)
;;; Conforms to Issue #1110 and DSN-33 Architecture Specification.
;;; Invoke via: ./bin/proteus -l tests/r7rs/run_r7rs_jit_cng_core.scm
;;;             tests/r7rs/test_run_r7rs_jit_cng.scm
;;; =======================================================================

(define *runner-test-pass-count* 0)

(define (runner-test-fail msg)
  (display "FAIL: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

(define (assert-true msg val)
  (if (not val)
      (runner-test-fail msg)))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: " (current-error-port))
        (display msg (current-error-port))
        (display " expected=" (current-error-port))
        (write expected (current-error-port))
        (display " actual=" (current-error-port))
        (write actual (current-error-port))
        (newline (current-error-port))
        (exit 1))))

(define (run-runner-test name thunk)
  (thunk)
  (set! *runner-test-pass-count* (+ *runner-test-pass-count* 1)))

;; 1. Nested block comments, datum comments, strings, |...| symbols, char literals, vectors
(define (test-sexpr-splitter-edge-cases)
  (let* ((src (string-append
               ";; line comment (ignored)\n"
               "#| outer #| inner (unclosed) |# outer |#\n"
               "#; (skipped (datum \"(\"))\n"
               "(test \"ok\" '|escaped \\| bar|)\n"
               "(test #\\( (car '(#\\( #\\) #\\newline #\\\")))\n"
               "(test #(1 2) '#(1 2))\n"
               "(test #u8(1 2) '#u8(1 2))\n"))
         (items (extract-top-level-forms (string->utf8 src))))
    (assert-eq "edge items count" 4 (length items))
    (assert-eq "item 0 head" "test" (sexpr-item-head (list-ref items 0)))
    (assert-eq "item 0 line" 4 (sexpr-item-start-line (list-ref items 0)))
    (let ((elems0 (split-list-elements (sexpr-item-raw (list-ref items 0)))))
      (assert-eq "elems0 len" 3 (length elems0))
      (assert-eq "elems0 bar" "'|escaped \\| bar|" (list-ref elems0 2)))
    (let ((elems2 (split-list-elements (sexpr-item-raw (list-ref items 2)))))
      (assert-eq "elems2 vec" "#(1 2)" (list-ref elems2 1)))
    (let ((elems3 (split-list-elements (sexpr-item-raw (list-ref items 3)))))
      (assert-eq "elems3 u8" "#u8(1 2)" (list-ref elems3 1)))))

;; 2. Section stack via test-begin / test-end
(define (test-section-stack)
  (let* ((src (string-append
               "(test 1 1)\n"
               "(test-begin \"6.2 Numbers\")\n"
               "(test 2 (+ 1 1))\n"
               "(test-begin \"Nested Sub\")\n"
               "(test-assert #t)\n"
               "(test-end \"Nested Sub\")\n"
               "(test 3 3)\n"
               "(test-end \"6.2 Numbers\")\n"
               "(test 4 4)\n"))
         (items (extract-top-level-forms (string->utf8 src))))
    (assert-eq "sec 0" "R7RS" (sexpr-item-section (list-ref items 0)))
    (assert-eq "sec 1" "6.2 Numbers" (sexpr-item-section (list-ref items 1)))
    (assert-eq "sec 2" "6.2 Numbers" (sexpr-item-section (list-ref items 2)))
    (assert-eq "sec 3" "Nested Sub" (sexpr-item-section (list-ref items 3)))
    (assert-eq "sec 4" "Nested Sub" (sexpr-item-section (list-ref items 4)))
    (assert-eq "sec 5" "6.2 Numbers" (sexpr-item-section (list-ref items 5)))
    (assert-eq "sec 6" "6.2 Numbers" (sexpr-item-section (list-ref items 6)))
    (assert-eq "sec 7" "R7RS" (sexpr-item-section (list-ref items 7)))
    (assert-eq "sec 8" "R7RS" (sexpr-item-section (list-ref items 8)))))

;; 3. rewrite-test-item (3-arg, 4-arg, bare-symbol prev-expr chaining, test-assert)
(define (test-rewrite-items)
  (let ((i3 (make-sexpr-item 1 "(test 5 (+ 2 3))" "test" "S"))
        (i4 (make-sexpr-item 2 "(test \"name\" 5 x)" "test" "S"))
        (i-num (make-sexpr-item 3 "(test 5 5)" "test" "S"))
        (ia2 (make-sexpr-item 4 "(test-assert (pair? '(1)))" "test-assert" "S"))
        (ia3 (make-sexpr-item 5 "(test-assert \"desc\" (= 1 1))" "test-assert" "S"))
        (i-def (make-sexpr-item 6 "(define x 5)" "define" "S")))
    (assert-eq "rewrite 3-arg" "(if (equal? (+ 2 3) 5) 'PASS 'FAIL)"
               (rewrite-test-item i3 #f))
    (assert-eq "rewrite 4-arg bare-sym chained"
               "(begin (set! x 5) (if (equal? x 5) 'PASS 'FAIL))"
               (rewrite-test-item i4 "(set! x 5)"))
    (assert-eq "rewrite num not chained"
               "(if (equal? 5 5) 'PASS 'FAIL)"
               (rewrite-test-item i-num "(set! x 5)"))
    (assert-eq "rewrite test-assert 2" "(if (pair? '(1)) 'PASS 'FAIL)"
               (rewrite-test-item ia2 #f))
    (assert-eq "rewrite test-assert 3" "(if (= 1 1) 'PASS 'FAIL)"
               (rewrite-test-item ia3 #f))
    (assert-eq "rewrite non-test" #f (rewrite-test-item i-def #f))
    (assert-true "bare symbol foo" (is-bare-symbol? "foo"))
    (assert-eq "not bare symbol +1" #f (is-bare-symbol? "+1"))
    (assert-eq "not bare symbol (f)" #f (is-bare-symbol? "(f)"))))

;; 4. classify-engine-result across PASS, FAIL, ERROR, TIMEOUT
(define (test-result-classification)
  (assert-eq "pass PASS" (cons "PASS" "")
             (classify-engine-result 0 "line1\nPASS\n" "" #f 1500))
  (assert-eq "pass #t" (cons "PASS" "")
             (classify-engine-result 0 "#t\n" "" #f 1500))
  (assert-eq "fail FAIL" (cons "FAIL" "returned FAIL")
             (classify-engine-result 0 "FAIL\n" "" #f 1500))
  (assert-eq "fail #f" (cons "FAIL" "returned #f")
             (classify-engine-result 0 "#f\n" "" #f 1500))
  (assert-eq "timeout 1.5s" (cons "TIMEOUT" "exceeded 1.5s")
             (classify-engine-result -1 "" "" #t 1500))
  (let ((e1 (classify-engine-result 1 "" "*** ERROR: boom\n" #f 1500))
        (e2 (classify-engine-result 0 "PASS\n" "%case-a-error bad" #f 1500))
        (e3 (classify-engine-result 0 "42\n" "" #f 1500)))
    (assert-eq "err nonzero" "ERROR" (car e1))
    (assert-eq "err case-a" "ERROR" (car e2))
    (assert-eq "err unexpected" "ERROR" (car e3))))

;; 5. CLI option parsing & worker bounds validation
(define (test-cli-arg-parsing)
  (let ((p1 (parse-runner-args (list "--include-vm" "--include-no-jit" "--strict" "--workers" "8"))))
    (assert-eq "cli valid ok" 'ok (car p1))
    (assert-eq "cli vm" #t (runner-opt-include-vm? (cdr p1)))
    (assert-eq "cli no-jit" #t (runner-opt-include-no-jit? (cdr p1)))
    (assert-eq "cli strict" #t (runner-opt-strict? (cdr p1)))
    (assert-eq "cli workers" 8 (runner-opt-workers (cdr p1))))
  (let ((p2 (parse-runner-args (list "--workers" "0")))
        (p3 (parse-runner-args (list "--workers" "65")))
        (p4 (parse-runner-args (list "--unknown-flag"))))
    (assert-eq "cli workers 0 err" 'err (car p2))
    (assert-eq "cli workers 65 err" 'err (car p3))
    (assert-eq "cli unknown err" 'err (car p4))))

;; 6. CWE-674 deep nesting guard stops safely without crash
(define (test-cwe674-depth-guard)
  (let* ((depth 1100)
         (opens (utf8->string (make-bytevector depth 40)))
         (closes (utf8->string (make-bytevector depth 41)))
         (deep-bv (string->utf8 (string-append opens "1" closes)))
         (caught? (guard (ex (else #t))
                    (extract-top-level-forms deep-bv)
                    #f)))
    (assert-true "cwe674 deep nesting caught" caught?)))

;; 7. Real tests/r7rs/r7rs_tests.scm parses exact 923 test cases
(define (test-real-r7rs-suite-count)
  (let* ((bv (r7rs-read-file-bv "tests/r7rs/r7rs_tests.scm"))
         (items (extract-top-level-forms bv))
         (cnt (count-rewritable-tests items)))
    (assert-eq "real r7rs_tests.scm count" 923 cnt)))

(run-runner-test "sexpr-splitter-edge-cases" test-sexpr-splitter-edge-cases)
(run-runner-test "section-stack" test-section-stack)
(run-runner-test "rewrite-items" test-rewrite-items)
(run-runner-test "result-classification" test-result-classification)
(run-runner-test "cli-arg-parsing" test-cli-arg-parsing)
(run-runner-test "cwe674-depth-guard" test-cwe674-depth-guard)
(run-runner-test "real-r7rs-suite-count" test-real-r7rs-suite-count)

(display "[PASS] test_run_r7rs_jit_cng: ")
(display *runner-test-pass-count*)
(display " unit tests passed.\n")
(exit 0)
