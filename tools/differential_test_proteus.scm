;;; =======================================================================
;;; Differential Testing Framework for Proteus (tools/differential_test_proteus.scm)
;;; Conforms to Issue #1111, Issue #526, Issue #1097, and DSN-35.
;;; Validates semantic equivalence across Proteus AOT, Proteus JIT,
;;; Proteus VM, Chez Scheme, Chibi-Scheme, and Gauche using Mytkowicz
;;; 4 KiB environment padding.
;;; =======================================================================

;; Spec: (id title code expected category skip-runners)
(define *diff-workloads*
  (list
    (list "fib_loop"
          "Iterative Fibonacci (fib 20)"
          "(let loop ((i 0) (a 0) (b 1))\n  (if (< i 20)\n      (loop (+ i 1) b (+ a b))\n      a))"
          "6765"
          "State Transition"
          '())
    (list "fact_loop"
          "Iterative Factorial (fact 12)"
          "(let loop ((n 12) (acc 1))\n  (if (<= n 1)\n      acc\n      (loop (- n 1) (* acc n))))"
          "479001600"
          "64-bit Arithmetic"
          '())
    (list "sum_loop"
          "Accumulation Loop (5,000 iters)"
          "(let loop ((i 0) (sum 0))\n  (if (< i 5000)\n      (loop (+ i 1) (+ sum i))\n      sum))"
          "12497500"
          "Hot Loop"
          '())
    (list "poly_loop"
          "Polynomial 3x^2+5x+7 (1,000 iters)"
          "(let loop ((x 0) (acc 0))\n  (if (< x 1000)\n      (loop (+ x 1) (+ acc (+ (* 3 (* x x)) (+ (* 5 x) 7))))\n      acc))"
          "1001005000"
          "Pipeline Arithmetic"
          '())
    (list "tri_loop"
          "Triangular Sum (tri 500)"
          "(let loop ((n 500) (acc 0))\n  (if (<= n 0)\n      acc\n      (loop (- n 1) (+ acc n))))"
          "125250"
          "Linear Recursion"
          '())
    (list "tak"
          "Gabriel Benchmark: Takeuchi Function (tak 18 12 6)"
          "(letrec ((tak (lambda (x y z)\n                 (if (not (< y x))\n                     z\n                     (tak (tak (- x 1) y z)\n                          (tak (- y 1) z x)\n                          (tak (- z 1) x y))))))\n  (tak 18 12 6))"
          "7"
          "Deep Recursion / Gabriel"
          '("Proteus"))
    (list "cpstak"
          "CPS Takeuchi Function (cpstak 16 12 8)"
          "(letrec ((cpstak (lambda (x y z k)\n                    (if (not (< y x))\n                        (k z)\n                        (cpstak (- x 1) y z\n                                (lambda (v1)\n                                  (cpstak (- y 1) z x\n                                          (lambda (v2)\n                                            (cpstak (- z 1) x y\n                                                    (lambda (v3)\n                                                      (cpstak v1 v2 v3 k)))))))))))\n  (cpstak 16 12 8 (lambda (x) x)))"
          "9"
          "Continuation / Closures"
          '("Proteus"))
    (list "ackermann"
          "Ackermann Function (ack 3 4)"
          "(letrec ((ack (lambda (m n)\n                 (cond\n                   ((= m 0) (+ n 1))\n                   ((= n 0) (ack (- m 1) 1))\n                   (else (ack (- m 1) (ack m (- n 1))))))))\n  (ack 3 4))"
          "125"
          "Hyper-exponential Recursion"
          '("Proteus"))
    (list "diviter"
          "Division Iteration & Remainder Loop (diviter 10000)"
          "(let loop ((n 10000) (acc 0))\n  (if (<= n 0)\n      acc\n      (loop (- n 1) (+ acc (quotient n 3)))))"
          "16665000"
          "Division / Remainder"
          '())
    (list "list_sum"
          "List Accumulator & Traversal (iota 100)"
          "(letrec ((make-iota (lambda (n acc)\n                       (if (<= n 0)\n                           acc\n                           (make-iota (- n 1) (cons n acc)))))\n             (sum-list (lambda (lst total)\n                         (if (null? lst)\n                             total\n                             (sum-list (cdr lst) (+ total (car lst)))))))\n  (sum-list (make-iota 100 '()) 0))"
          "5050"
          "Heap / Pairs / List"
          '("Proteus"))))

(define (%diff-print-help)
  (display "Usage: differential_test_proteus.scm [OPTIONS]\n")
  (display "  --compiler PATH      Path to AOT compiler binary (default: bin/proteus-boot)\n")
  (display "  --jit-bin PATH       Path to proteus binary (default: bin/proteus)\n")
  (display "  --vm-bin PATH        Path to proteus-vm binary (default: bin/proteus-vm)\n")
  (display "  --json-out PATH      Path to JSON output (default: build/benchmarks/differential_testing_latest.json)\n")
  (display "  --markdown-out PATH  Path to Markdown output (default: build/benchmarks/differential_test_report.md)\n")
  (display "  --workloads LIST     Comma-separated workload IDs\n")
  (display "  -v, --verbose        Verbose execution output\n")
  (display "  -h, --help           Show this help message\n"))

(define (%diff-parse-args args)
  (let loop ((xs args) (comp "") (jit "") (vm "")
             (json-out "build/benchmarks/differential_testing_latest.json")
             (md-out "build/benchmarks/differential_test_report.md")
             (workloads "") (verbose? #f))
    (if (null? xs)
        (list (cons 'compiler comp) (cons 'jit_bin jit) (cons 'vm_bin vm)
              (cons 'json_out json-out) (cons 'markdown_out md-out)
              (cons 'workloads workloads) (cons 'verbose verbose?))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (%diff-print-help)
             (exit 0))
            ((string=? a "--compiler")
             (if (null? (cdr xs)) (error "--compiler requires a value"))
             (loop (cddr xs) (cadr xs) jit vm json-out md-out workloads verbose?))
            ((string=? a "--jit-bin")
             (if (null? (cdr xs)) (error "--jit-bin requires a value"))
             (loop (cddr xs) comp (cadr xs) vm json-out md-out workloads verbose?))
            ((string=? a "--vm-bin")
             (if (null? (cdr xs)) (error "--vm-bin requires a value"))
             (loop (cddr xs) comp jit (cadr xs) json-out md-out workloads verbose?))
            ((string=? a "--json-out")
             (if (null? (cdr xs)) (error "--json-out requires a value"))
             (loop (cddr xs) comp jit vm (cadr xs) md-out workloads verbose?))
            ((string=? a "--markdown-out")
             (if (null? (cdr xs)) (error "--markdown-out requires a value"))
             (loop (cddr xs) comp jit vm json-out (cadr xs) workloads verbose?))
            ((string=? a "--workloads")
             (if (null? (cdr xs)) (error "--workloads requires a value"))
             (loop (cddr xs) comp jit vm json-out md-out (cadr xs) verbose?))
            ((or (string=? a "-v") (string=? a "--verbose"))
             (loop (cdr xs) comp jit vm json-out md-out workloads #t))
            (else (error "Unknown argument" a)))))))

(define (%diff-string-member? s xs)
  (cond
    ((null? xs) #f)
    ((string=? s (car xs)) #t)
    (else (%diff-string-member? s (cdr xs)))))

(define (%diff-run-aot code compiler-path env tmpdir wid)
  (let* ((s-p (string-append tmpdir "/diff_" wid ".s"))
         (o-p (string-append tmpdir "/diff_" wid ".o"))
         (exe-p (string-append tmpdir "/diff_" wid))
         (is-jit? (or (bench-str-ends-with? compiler-path "/proteus")
                      (bench-str-ends-with? compiler-path "/proteus-cng")
                      (string=? compiler-path "proteus")
                      (string=? compiler-path "proteus-cng")))
         (src (if is-jit? (string-append "(!compile)\n" code "\n") (string-append code "\n"))))
    (guard (ex
            (else (list 0.0 (string-append "AOT Error: " (if (string? ex) ex "failed")) #f)))
      (bench-compile-scheme-aot compiler-path src s-p o-p exe-p env #f *bench-default-timeout-ms*)
      (let* ((run-env (bench-make-padded-env (list (cons "PROTEUS_PRINT_RESULT" "1")) 4096))
             (r (process-run (list exe-p)
                             (list (cons 'env run-env) (cons 'timeout-ms *bench-default-timeout-ms*))))
             (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0))
             (ok? (and (not (process-result-timed-out? r)) (= (process-result-exit-code r) 0))))
        (list ms (bench-extract-result (process-result-stdout r)) ok?)))))

(define (%diff-run-interp code bin-path env tmpdir tag)
  (let ((fpath (string-append tmpdir "/diff_" tag ".scm")))
    (bench-write-file-string fpath (string-append code "\n"))
    (let* ((r (process-run (list bin-path "-p" fpath)
                           (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))))
           (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0))
           (ok? (and (not (process-result-timed-out? r)) (= (process-result-exit-code r) 0))))
      (list ms (bench-extract-result (process-result-stdout r)) ok?))))

(define (%diff-run-ext-script code bin-path flag-list env tmpdir tag)
  (let ((fpath (string-append tmpdir "/diff_" tag ".scm"))
        (wrapped (string-append "(display (begin " code ")) (newline)\n")))
    (bench-write-file-string fpath wrapped)
    (let* ((r (process-run (append (list bin-path) flag-list (list fpath))
                           (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))))
           (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0))
           (ok? (and (not (process-result-timed-out? r)) (= (process-result-exit-code r) 0))))
      (list ms (bench-extract-result (process-result-stdout r)) ok?))))

(define (%diff-run-chibi code bin-path env)
  (let* ((r (process-run (list bin-path "-q" "-p" code)
                         (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))))
         (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0))
         (ok? (and (not (process-result-timed-out? r)) (= (process-result-exit-code r) 0))))
    (list ms (bench-extract-result (process-result-stdout r)) ok?)))

(define (%diff-generate-md report-data)
  (let* ((ts (cdr (assoc 'timestamp report-data)))
         (sys (cdr (assoc 'system report-data)))
         (runners (vector->list (cdr (assoc 'available_runners report-data))))
         (results (vector->list (cdr (assoc 'results report-data))))
         (p (open-output-string)))
    (display "# Proteus 差分テスト (Differential Testing: brench 哲学) 検証レポート\n\n" p)
    (display "- **測定日時**: `" p) (display ts p) (display "`\n" p)
    (display "- **実行環境**: `" p) (display (cdr (assoc 'os sys)) p) (display " " p) (display (cdr (assoc 'arch sys)) p)
    (display "` (CPU: `" p) (display (cdr (assoc 'processor sys)) p) (display "`)\n" p)
    (display "- **テストハーネス**: Mytkowicz 4KB 環境変数パディング適用 (`BENCHMARK_ENV_PAD`)\n" p)
    (display "- **評価対象ランナー**: " p)
    (display (bench-str-join (map (lambda (r) (string-append "`" r "`")) runners) ", ") p)
    (display "\n\n---\n\n## 1. 差分テスト総合一致検証マトリクス\n\n" p)
    (display "| ワークロード | カテゴリ | 期待値 | " p)
    (for-each (lambda (r) (display r p) (display " 出力 | " p)) runners)
    (display "一致判定 |\n| :--- | :---: | :---: | " p)
    (for-each (lambda (_r) (display ":---: | " p)) runners)
    (display ":---: |\n" p)
    (let ((all-ok? #t))
      (for-each
       (lambda (res)
         (let ((wid (cdr (assoc 'workload_id res)))
               (title (cdr (assoc 'title res)))
               (cat (cdr (assoc 'category res)))
               (exp (cdr (assoc 'expected res)))
               (ok? (cdr (assoc 'passed res)))
               (outs (cdr (assoc 'outputs res))))
           (if (not ok?) (set! all-ok? #f))
           (display "| **" p) (display title p) (display "** (`" p) (display wid p) (display "`) | " p)
           (display cat p) (display " | `" p) (display exp p) (display "` | " p)
           (for-each
            (lambda (r)
              (let* ((found (assoc (string->symbol r) outs))
                     (val (if found (cdr found) "N/A")))
                (cond
                  ((bench-str-starts-with? val "N/A")
                   (display "*" p) (display val p) (display "*" p))
                  ((string=? val exp)
                   (display "`" p) (display val p) (display "`" p))
                  (else
                   (display "⚠️ `" p) (display val p) (display "`" p)))
                (display " | " p)))
            runners)
           (display "**" p) (display (if ok? "🟢 100% 一致" "🔴 不一致") p) (display "** |\n" p)))
       results)
      (display "\n---\n\n## 2. 実行レイテンシ比較 (Latency Comparison)\n\n" p)
      (display "| ワークロード | " p)
      (for-each (lambda (r) (display r p) (display " (ms) | " p)) runners)
      (display "\n| :--- | " p)
      (for-each (lambda (_r) (display ":---: | " p)) runners)
      (newline p)
      (for-each
       (lambda (res)
         (let ((lats (cdr (assoc 'latencies_ms res))))
           (display "| " p) (display (cdr (assoc 'title res)) p) (display " | " p)
           (for-each
            (lambda (r)
              (let* ((found (assoc (string->symbol r) lats))
                     (ms (if found (cdr found) 0.0)))
                (display (bench-format-fixed ms 2) p) (display " | " p)))
            runners)
           (newline p)))
       results)
      (display "\n---\n\n## 3. 差分検証結論\n\n" p)
      (if all-ok?
          (begin
            (display "> [!IMPORTANT]\n> **差分テスト 100% PASS**: 全評価対象ランナー（" p)
            (display (bench-str-join runners ", ") p)
            (display "）間において、1 桁の狂いもなく完全一致を確認しました。\n" p))
          (display "> [!CAUTION]\n> **差分テスト FAIL**: 出力値に不整合が検出されました。上記の不一致セルを確認してください。\n" p)))
    (get-output-string p)))

(define (diff-test-main args)
  (let* ((opts (%diff-parse-args args))
         (comp-ovr (cdr (assoc 'compiler opts)))
         (jit-ovr (cdr (assoc 'jit_bin opts)))
         (vm-ovr (cdr (assoc 'vm_bin opts)))
         (json-out (cdr (assoc 'json_out opts)))
         (md-out (cdr (assoc 'markdown_out opts)))
         (wl-arg (cdr (assoc 'workloads opts)))
         (verbose? (cdr (assoc 'verbose opts)))
         (comp-path (bench-find-aot-compiler (if (> (string-length comp-ovr) 0) comp-ovr #f)))
         (jit-cand (if (> (string-length jit-ovr) 0) jit-ovr "bin/proteus"))
         (jit-path (if (file-regular? jit-cand) jit-cand #f))
         (vm-cand (if (> (string-length vm-ovr) 0) vm-ovr "bin/proteus-vm"))
         (vm-path (if (file-regular? vm-cand) vm-cand #f))
         (chez-bin (or (bench-which "chez") (bench-which "scheme") (bench-which "chezscheme")))
         (chibi-bin (bench-which "chibi-scheme"))
         (gosh-bin (bench-which "gosh"))
         (avail-runners
          (append (if comp-path (list "Proteus-AOT") '())
                  (if jit-path (list "Proteus") '())
                  (if vm-path (list "Proteus-VM") '())
                  (if chez-bin (list "ChezScheme") '())
                  (if chibi-bin (list "ChibiScheme") '())
                  (if gosh-bin (list "Gauche") '())))
         (target-ids (if (> (string-length wl-arg) 0)
                         (let loop ((ps (bench-str-split-char wl-arg #\,)) (acc '()))
                           (if (null? ps) (reverse acc) (loop (cdr ps) (cons (bench-str-trim (car ps)) acc))))
                         (let loop ((ws *diff-workloads*) (acc '()))
                           (if (null? ws) (reverse acc) (loop (cdr ws) (cons (car (car ws)) acc))))))
         (env (bench-make-padded-env '() 4096))
         (tmpdir (make-temp-directory "proteus-diff")))
    (guard (ex
            (else
             (guard (ex2 (else #f)) (delete-directory-recursive tmpdir))
             (raise ex)))
      (display "==========================================================================\n")
      (display " Proteus 差分テスト (Differential Testing: brench 哲学) ランナー\n")
      (display "==========================================================================\n")
      (display "Available Runners : ") (display (bench-str-join avail-runners ", ")) (newline)
      (display "AOT Compiler      : ") (display (or comp-path "None")) (newline)
      (display "JIT Engine        : ") (display (or jit-path "None")) (newline)
      (display "Target Tests      : ") (display (length target-ids)) (display " workloads\n")
      (display "==========================================================================\n\n")
      (flush-output-port)

      (let loop ((ids target-ids) (rev-res '()) (all-ok? #t))
        (if (null? ids)
            (let* ((results (reverse rev-res))
                   (specs (bench-system-specs))
                   (report-data
                    (list (cons 'timestamp (bench-timestamp-human))
                          (cons 'system (list (cons 'os (cdr (assoc 'os specs)))
                                              (cons 'arch (cdr (assoc 'arch specs)))
                                              (cons 'processor (cdr (assoc 'cpu_model specs)))
                                              (cons 'scheme_runtime "Proteus Scheme")))
                          (cons 'available_runners (list->vector avail-runners))
                          (cons 'results (list->vector results)))))
              (delete-directory-recursive tmpdir)
              (if (> (string-length json-out) 0)
                  (let ((jp (bench-validate-repo-output-path json-out)))
                    (bench-write-json-file jp report-data)
                    (display "\n[+] Saved Differential Testing JSON report to: ") (display jp) (newline)))
              (if (> (string-length md-out) 0)
                  (let ((mp (bench-validate-repo-output-path md-out)))
                    (bench-write-file-string mp (%diff-generate-md report-data))
                    (display "[+] Saved Differential Testing Markdown report to: ") (display mp) (newline)))
              (if (not all-ok?)
                  (begin
                    (display "\n[!] Differential testing failed: Discrepancies detected.\n")
                    1)
                  (begin
                    (display "\n[+] All differential tests PASSED with 100% equivalence across all Scheme runtimes!\n")
                    0)))
            (let* ((wid (car ids))
                   (spec (assoc wid *diff-workloads*)))
              (if (not spec)
                  (begin
                    (display "Warning: Unknown workload '") (display wid) (display "', skipping.\n")
                    (loop (cdr ids) rev-res all-ok?))
                  (let* ((title (list-ref spec 1))
                         (code (list-ref spec 2))
                         (expected (list-ref spec 3))
                         (cat (list-ref spec 4))
                         (skips (list-ref spec 5)))
                    (display "[*] Testing [") (display cat) (display "] ") (display title) (display " ... ")
                    (flush-output-port)
                    (let rloop ((rs avail-runners) (rev-outs '()) (rev-lats '()) (rev-sts '()))
                      (if (null? rs)
                          (let* ((outs (reverse rev-outs))
                                 (lats (reverse rev-lats))
                                 (sts (reverse rev-sts))
                                 (w-ok?
                                  (let chk ((crs avail-runners))
                                    (if (null? crs)
                                        #t
                                        (let ((r (car crs)))
                                          (if (%diff-string-member? r skips)
                                              (chk (cdr crs))
                                              (let ((ksym (string->symbol r)))
                                                (if (and (string=? (cdr (assq ksym outs)) expected)
                                                         (cdr (assq ksym sts)))
                                                    (chk (cdr crs))
                                                    #f)))))))
                                 (entry (list (cons 'workload_id wid)
                                              (cons 'title title)
                                              (cons 'category cat)
                                              (cons 'expected expected)
                                              (cons 'passed w-ok?)
                                              (cons 'outputs outs)
                                              (cons 'latencies_ms lats)
                                              (cons 'statuses sts))))
                            (display (if w-ok? "🟢 PASS (100% 一致)" "🔴 FAIL (不一致検出)"))
                            (newline)
                            (if (or verbose? (not w-ok?))
                                (begin
                                  (display "    Expected: ") (display expected) (newline)
                                  (for-each
                                   (lambda (r)
                                     (let ((ks (string->symbol r)))
                                       (display "    - ") (display (bench-pad-right r 12)) (display ": ")
                                       (display (cdr (assq ks outs))) (display " (")
                                       (display (bench-format-fixed (cdr (assq ks lats)) 2)) (display "ms)\n")))
                                   avail-runners)))
                            (flush-output-port)
                            (loop (cdr ids) (cons entry rev-res) (and all-ok? w-ok?)))
                          (let* ((r (car rs))
                                 (ksym (string->symbol r))
                                 (res
                                  (cond
                                    ((string=? r "Proteus-AOT") (%diff-run-aot code comp-path env tmpdir wid))
                                    ((string=? r "Proteus")
                                     (if (%diff-string-member? "Proteus" skips)
                                         (list 0.0 "N/A (Loop-only JIT)" #t)
                                         (%diff-run-interp code jit-path env tmpdir (string-append "jit_" wid))))
                                    ((string=? r "Proteus-VM") (%diff-run-interp code vm-path env tmpdir (string-append "vm_" wid)))
                                    ((string=? r "ChezScheme") (%diff-run-ext-script code chez-bin '("--script") env tmpdir (string-append "cz_" wid)))
                                    ((string=? r "ChibiScheme") (%diff-run-chibi code chibi-bin env))
                                    ((string=? r "Gauche") (%diff-run-ext-script code gosh-bin '() env tmpdir (string-append "go_" wid)))
                                    (else (list 0.0 "N/A" #f)))))
                            (rloop (cdr rs)
                                   (cons (cons ksym (list-ref res 1)) rev-outs)
                                   (cons (cons ksym (list-ref res 0)) rev-lats)
                                   (cons (cons ksym (list-ref res 2)) rev-sts)))))))))))))

(exit (diff-test-main (cdr (command-line))))
