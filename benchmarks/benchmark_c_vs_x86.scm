;;; =======================================================================
;;; Proteus Canonical Benchmark Suite:
;;;   x86-64 Native Bare-Metal (Freestanding) vs Proteus Portable C vs Pure C (-O2)
;;; (benchmarks/benchmark_c_vs_x86.scm)
;;; Conforms to Issue #1111, DSN-33, Issue #620, Issue #622, and Issue #623.
;;; =======================================================================

(define *canon-build-dir* "build/bench_c_x86")
(define *canon-baselines-dir* "benchmarks/baselines")
(define *canon-baseline-md* "benchmarks/BASELINE.md")
(define *canon-baseline-json* "benchmarks/baselines/canonical_baseline.json")
(define *canon-latest-json* "benchmarks/baselines/latest.json")
(define *canon-report-md* "build/benchmark_c_vs_x86.md")

(define *canon-workloads*
  (list
    (list "fib_30"
          "Fibonacci (fib 30)"
          "Recursive branching, call frame creation, and 64-bit integer addition"
          "(letrec ((fib (lambda (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))))) (fib 30))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "static int64_t fib(int64_t n) {\n"
           "    if (n < 2) return n;\n"
           "    return fib(n - 1) + fib(n - 2);\n}\n"
           "int main(void) {\n"
           "    int64_t res = fib(30);\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)res);\n    }\n    return 0;\n}\n")
          "832040")
    (list "loop_10m"
          "Tail-Recursive Loop (10M)"
          "TCO (Tail Call Optimization), loop counter register pinning, and backward jumps"
          "(letrec ((loop (lambda (i acc) (if (= i 10000000) acc (loop (+ i 1) (+ acc i)))))) (loop 0 0))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "static int64_t loop(int64_t i, int64_t acc) {\n"
           "    while (i < 10000000) {\n        acc += i;\n        i += 1;\n    }\n"
           "    return acc;\n}\n"
           "int main(void) {\n"
           "    int64_t res = loop(0, 0);\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)res);\n    }\n    return 0;\n}\n")
          "49999995000000")
    (list "ack_3_7"
          "Ackermann (ack 3 7)"
          "Deep stack frames and multi-recursive call overhead"
          "(letrec ((ack (lambda (m n) (if (= m 0) (+ n 1) (if (= n 0) (ack (- m 1) 1) (ack (- m 1) (ack m (- n 1)))))))) (ack 3 7))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "static int64_t ack(int64_t m, int64_t n) {\n"
           "    if (m == 0) return n + 1;\n"
           "    if (n == 0) return ack(m - 1, 1);\n"
           "    return ack(m - 1, ack(m, n - 1));\n}\n"
           "int main(void) {\n"
           "    int64_t res = ack(3, 7);\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)res);\n    }\n    return 0;\n}\n")
          "1021")
    (list "closure_1m"
          "Higher-Order Closure (1M)"
          "First-class closure invocation, environment reference, and indirect dispatch"
          "(letrec ((iter (lambda (n f acc) (if (= n 0) acc (iter (- n 1) f (f acc)))))) (iter 1000000 (lambda (x) (+ x 1)) 0))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "typedef int64_t (*func_t)(void *, int64_t);\n"
           "typedef struct {\n    func_t fn;\n    void *env;\n} closure_t;\n"
           "static int64_t add1(void *env, int64_t x) {\n    (void)env;\n    return x + 1;\n}\n"
           "static int64_t iter(int64_t n, closure_t f, int64_t acc) {\n"
           "    while (n > 0) {\n        acc = f.fn(f.env, acc);\n        n--;\n    }\n"
           "    return acc;\n}\n"
           "int main(void) {\n"
           "    closure_t c = { add1, NULL };\n"
           "    int64_t res = iter(1000000, c, 0);\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)res);\n    }\n    return 0;\n}\n")
          "1000000")
    (list "list_100k"
          "List Alloc & Traverse (100k)"
          "Linear heap bump allocation, GC pointer retention, and linked-pair traversal"
          "(letrec ((iota (lambda (n acc) (if (= n 0) acc (iota (- n 1) (cons n acc))))) (sum (lambda (lst acc) (if (pair? lst) (sum (cdr lst) (+ acc (car lst))) acc)))) (sum (iota 100000 '()) 0))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "typedef struct node {\n    int64_t val;\n    struct node *next;\n} node_t;\n"
           "int main(void) {\n"
           "    node_t *pool = (node_t *)malloc(100000 * sizeof(node_t));\n"
           "    if (!pool) return 1;\n"
           "    node_t *head = NULL;\n"
           "    for (int64_t n = 100000; n > 0; n--) {\n"
           "        node_t *new_node = &pool[100000 - n];\n"
           "        new_node->val = n;\n"
           "        new_node->next = head;\n"
           "        head = new_node;\n    }\n"
           "    int64_t acc = 0;\n"
           "    for (node_t *curr = head; curr != NULL; curr = curr->next) {\n"
           "        acc += curr->val;\n    }\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)acc);\n    }\n"
           "    free(pool);\n    return 0;\n}\n")
          "5000050000")
    (list "vector_100k"
          "Vector Indexing & Traverse (100k)"
          "Contiguous memory allocation, element mutation, and indexed array traversal"
          "(letrec ((v (make-vector 100000)) (init (lambda (i) (if (= i 100000) 0 (begin (vector-set! v i 42) (init (+ i 1)))))) (traverse (lambda (i acc) (if (= i 100000) acc (traverse (+ i 1) (+ acc (vector-ref v i))))))) (begin (init 0) (traverse 0 0)))"
          (string-append
           "#include <stdio.h>\n#include <stdlib.h>\n#include <stdint.h>\n"
           "int main(void) {\n"
           "    int64_t *v = (int64_t *)malloc(100000 * sizeof(int64_t));\n"
           "    if (!v) return 1;\n"
           "    for (int64_t i = 0; i < 100000; i++) {\n        v[i] = 42;\n    }\n"
           "    int64_t acc = 0;\n"
           "    for (int64_t i = 0; i < 100000; i++) {\n        acc += v[i];\n    }\n"
           "    if (getenv(\"PROTEUS_QUIET\") == NULL) {\n"
           "        printf(\"%lld\\n\", (long long)acc);\n    }\n"
           "    free(v);\n    return 0;\n}\n")
          "4200000")))

(define (%canon-print-help)
  (display "Usage: benchmark_c_vs_x86.scm [OPTIONS]\n")
  (display "  --perf               Enable Linux perf hardware counters & GC stats\n")
  (display "  --baseline           Record as canonical baseline in BASELINE.md and canonical_baseline.json\n")
  (display "  --iterations N       Override trial iterations per workload (default: 10 or 30 in baseline)\n")
  (display "  --warmup N           Override warmup runs per workload (default: 3 or 5 in baseline)\n")
  (display "  --include-nanopass   Include compiler Nanopass profile\n")
  (display "  --include-schemes    Include external Scheme benchmarks (Chez, Gauche) [default]\n")
  (display "  --no-schemes         Skip external Scheme benchmarks\n")
  (display "  -h, --help           Show this help message\n"))

(define (%canon-parse-args args)
  (let loop ((xs args) (perf? #f) (baseline? #f) (iters #f) (warmup #f) (nano? #f) (schemes? #t))
    (if (null? xs)
        (list (cons 'perf perf?)
              (cons 'baseline baseline?)
              (cons 'iterations iters)
              (cons 'warmup warmup)
              (cons 'include_nanopass nano?)
              (cons 'include_schemes schemes?))
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (%canon-print-help)
             (exit 0))
            ((string=? a "--perf")
             (loop (cdr xs) #t baseline? iters warmup nano? schemes?))
            ((string=? a "--baseline")
             (loop (cdr xs) perf? #t iters warmup nano? schemes?))
            ((string=? a "--iterations")
             (if (null? (cdr xs)) (error "--iterations requires a value"))
             (loop (cddr xs) perf? baseline? (bench-parse-bounded-int (cadr xs) "--iterations" 1 1000) warmup nano? schemes?))
            ((string=? a "--warmup")
             (if (null? (cdr xs)) (error "--warmup requires a value"))
             (loop (cddr xs) perf? baseline? iters (bench-parse-bounded-int (cadr xs) "--warmup" 0 100) nano? schemes?))
            ((string=? a "--include-nanopass")
             (loop (cdr xs) perf? baseline? iters warmup #t schemes?))
            ((string=? a "--include-schemes")
             (loop (cdr xs) perf? baseline? iters warmup nano? #t))
            ((string=? a "--no-schemes")
             (loop (cdr xs) perf? baseline? iters warmup nano? #f))
            (else (error "Unknown argument" a)))))))

(define (%canon-compile-scheme in-code out-path compiler-bin gosh-bin)
  (let ((env (list (cons "PROTEUS_QUIET" "1")
                   (cons "PROTEUS_GC_PROFILE" "compiler"))))
    (cond
      ((and (get-environment-variable "PROTEUS_COMPILER")
            (> (string-length (get-environment-variable "PROTEUS_COMPILER")) 0))
       (let* ((toks (bench-str-split-ws (get-environment-variable "PROTEUS_COMPILER")))
              (r (bench-run-checked toks (list (cons 'stdin in-code)
                                              (cons 'env env)
                                              (cons 'timeout-ms *bench-default-timeout-ms*))
                                    "PROTEUS_COMPILER")))
         (bench-write-file-string out-path (process-result-stdout r))))
      (compiler-bin
       (let ((tmp-scm (string-append *canon-build-dir* "/tmp_bench_in.scm")))
         (bench-write-file-string tmp-scm in-code)
         (let ((r (bench-run-checked (list compiler-bin tmp-scm)
                                     (list (cons 'env env)
                                           (cons 'timeout-ms *bench-default-timeout-ms*))
                                     "proteus-boot")))
           (bench-write-file-string out-path (process-result-stdout r)))))
      (gosh-bin
       (let ((r (bench-run-checked (list gosh-bin "-usrfi.9" "-ugauche.uvector" "-ugauche.process"
                                         "-uscheme.file" "-uscheme.bitwise" "-uscheme.process-context"
                                         "-I" "." "build/compiler.scm")
                                   (list (cons 'stdin in-code)
                                         (cons 'env env)
                                         (cons 'timeout-ms *bench-default-timeout-ms*))
                                   "gosh compiler.scm")))
         (bench-write-file-string out-path (process-result-stdout r))))
      (else
       (error "No Proteus compiler or gosh found for build/compiler.scm")))))

(define (%canon-compile-x86 wid expr compiler-bin gosh-bin)
  (let ((s-path (string-append *canon-build-dir* "/" wid ".s"))
        (o-path (string-append *canon-build-dir* "/" wid ".o"))
        (bin-path (string-append *canon-build-dir* "/" wid "_x86")))
    (%canon-compile-scheme expr s-path compiler-bin gosh-bin)
    (bench-run-checked (list "as" "--64" s-path "-o" o-path)
                       (list (cons 'timeout-ms *bench-default-timeout-ms*)) "as")
    (bench-run-checked (list "ld" "-m" "elf_x86_64" "-static" "--gc-sections" o-path "-o" bin-path)
                       (list (cons 'timeout-ms *bench-default-timeout-ms*)) "ld")
    bin-path))

(define (%canon-compile-proteus-c wid expr compiler-bin gosh-bin)
  (let ((c-path (string-append *canon-build-dir* "/" wid "_proteus.c"))
        (bin-path (string-append *canon-build-dir* "/" wid "_proteus_c")))
    (%canon-compile-scheme (string-append "(!target c)\n" expr) c-path compiler-bin gosh-bin)
    (bench-run-checked (list "gcc" "-Wall" "-Wextra" "-Werror" "-Wno-unused-label" "-O2" c-path "-o" bin-path)
                       (list (cons 'timeout-ms *bench-default-timeout-ms*)) "gcc")
    bin-path))

(define (%canon-compile-pure-c wid c-source)
  (let ((c-path (string-append *canon-build-dir* "/" wid "_pure.c"))
        (bin-path (string-append *canon-build-dir* "/" wid "_pure_c")))
    (bench-write-file-string c-path c-source)
    (bench-run-checked (list "gcc" "-Wall" "-Wextra" "-Werror" "-O2" c-path "-o" bin-path)
                       (list (cons 'timeout-ms *bench-default-timeout-ms*)) "gcc")
    bin-path))

(define (%canon-verify-output bin-path)
  ;; Unset PROTEUS_QUIET so Pure C getenv("PROTEUS_QUIET") == NULL prints result
  (let ((r (bench-run-checked (list "env" "-u" "PROTEUS_QUIET" bin-path)
                              (list (cons 'env (list (cons "PROTEUS_PRINT_RESULT" "1")))
                                    (cons 'timeout-ms *bench-default-timeout-ms*))
                              bin-path)))
    (bench-str-trim (process-result-stdout r))))

(define (%canon-measure-exec bin-path iters warmup)
  (let ((env (list (cons "PROTEUS_QUIET" "1"))))
    (let wloop ((w 0))
      (if (< w warmup)
          (begin
            (bench-run-checked (list bin-path)
                               (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))
                               bin-path)
            (wloop (+ w 1)))))
    (let loop ((i 0) (rev '()))
      (if (>= i iters)
          (let ((samples (reverse rev)))
            (list (cons 'mean_ms (bench-mean samples))
                  (cons 'median_ms (bench-median samples))
                  (cons 'min_ms (bench-min samples))
                  (cons 'max_ms (bench-max samples))
                  (cons 'std_ms (bench-stdev samples))
                  (cons 'iterations (length samples))
                  (cons 'raw_samples_ms (list->vector samples))))
          (let* ((r (bench-run-checked (list bin-path)
                                       (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))
                                       bin-path))
                 (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0)))
            (loop (+ i 1) (cons ms rev)))))))

(define (%canon-measure-ext cmd-base expr iters warmup tmpdir tag)
  (let* ((script-path (string-append tmpdir "/ext_" tag ".scm"))
         (code (string-append "(display (begin " expr ")) (newline)\n")))
    (bench-write-file-string script-path code)
    (guard (ex (else #f))
      (let wloop ((w 0))
        (if (< w warmup)
            (let ((r (process-run (append cmd-base (list script-path))
                                  (list (cons 'timeout-ms *bench-default-timeout-ms*)))))
              (if (not (= (process-result-exit-code r) 0))
                  (error "ext warmup failed"))
              (wloop (+ w 1)))))
      (let loop ((i 0) (rev '()))
        (if (>= i iters)
            (let ((samples (reverse rev)))
              (list (cons 'mean_ms (bench-mean samples))
                    (cons 'median_ms (bench-median samples))
                    (cons 'min_ms (bench-min samples))
                    (cons 'max_ms (bench-max samples))
                    (cons 'std_ms (bench-stdev samples))))
            (let ((r (process-run (append cmd-base (list script-path))
                                  (list (cons 'timeout-ms *bench-default-timeout-ms*)))))
              (if (not (= (process-result-exit-code r) 0))
                  (error "ext measure failed"))
              (let ((ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0)))
                (loop (+ i 1) (cons ms rev)))))))))

(define (%canon-measure-gc bin-path)
  (guard (ex (else #f))
    (let ((r (process-run (list bin-path)
                          (list (cons 'env (list (cons "PROTEUS_QUIET" "1")
                                                 (cons "PROTEUS_GC_STATS" "1")))
                                (cons 'timeout-ms *bench-default-timeout-ms*)))))
      (bench-parse-gc-stats (process-result-stderr r)))))

(define (%canon-measure-nanopass compiler-bin gosh-bin tmpdir)
  (let* ((test-expr "(!time-passes)\n(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))\n(fib 30)\n")
         (in-path (string-append tmpdir "/nanopass_prof.scm")))
    (bench-write-file-string in-path test-expr)
    (guard (ex
            (else
             (list (cons 'total_time_ms 0.0)
                   (cons 'total_alloc_bytes 0)
                   (cons 'passes '#()))))
      (let* ((env (list (cons "PROTEUS_QUIET" "1")
                        (cons "PROTEUS_GC_PROFILE" "compiler")))
             (r (cond
                  (compiler-bin
                   (process-run (list compiler-bin in-path)
                                (list (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))))
                  (gosh-bin
                   (process-run (list gosh-bin "-usrfi.9" "-ugauche.uvector" "-ugauche.process"
                                      "-uscheme.file" "-uscheme.bitwise" "-uscheme.process-context"
                                      "-I" "." "build/compiler.scm")
                                (list (cons 'stdin test-expr) (cons 'env env) (cons 'timeout-ms *bench-default-timeout-ms*))))
                  (else #f))))
        (if (not r)
            (list (cons 'total_time_ms 0.0) (cons 'total_alloc_bytes 0) (cons 'passes '#()))
            (let loop ((lines (bench-str-split-lines (process-result-stderr r)))
                       (tot-ms 0.0) (tot-alloc 0) (rev-passes '()))
              (if (null? lines)
                  (list (cons 'total_time_ms tot-ms)
                        (cons 'total_alloc_bytes tot-alloc)
                        (cons 'passes (list->vector (reverse rev-passes))))
                  (let ((ln (bench-str-trim (car lines))))
                    (cond
                      ((bench-str-contains? ln "Total Compilation Time :")
                       (let* ((parts (bench-str-split-char ln #\:))
                              (vstr (if (pair? (cdr parts))
                                        (bench-str-trim (bench-str-replace (cadr parts) "ms" ""))
                                        "0"))
                              (v (or (string->number vstr) 0.0)))
                         (loop (cdr lines) (inexact v) tot-alloc rev-passes)))
                      ((bench-str-contains? ln "Total Heap Allocation  :")
                       (let* ((parts (bench-str-split-char ln #\:))
                              (vstr (if (pair? (cdr parts))
                                        (bench-str-trim
                                         (bench-str-replace
                                          (bench-str-replace (cadr parts) "bytes" "")
                                          "," ""))
                                        "0"))
                              (v (or (string->number vstr) 0)))
                         (loop (cdr lines) tot-ms (exact (round v)) rev-passes)))
                      ((or (bench-str-starts-with? ln "[PASS]")
                           (and (bench-str-contains? ln "pass-") (bench-str-contains? ln "ms")))
                       (let* ((clean (bench-str-trim (bench-str-replace ln "[PASS]" "")))
                              (parts (bench-str-split-char clean #\:)))
                         (if (= (length parts) 2)
                             (let* ((pname (bench-str-trim (car parts)))
                                    (tstr (bench-str-trim (cadr parts)))
                                    (t-ms (if (bench-str-contains? tstr "ms")
                                              (or (string->number (bench-str-trim (car (bench-str-split-char tstr #\m)))) 0.0)
                                              0.0))
                                    (pct (if (and (bench-str-contains? tstr "(") (bench-str-contains? tstr "%"))
                                             (let ((after-l (cadr (bench-str-split-char tstr #\())))
                                               (or (string->number (bench-str-trim (car (bench-str-split-char after-l #\%)))) 0.0))
                                             0.0)))
                               (loop (cdr lines) tot-ms tot-alloc
                                     (cons (list (cons 'pass pname)
                                                 (cons 'time_ms (inexact t-ms))
                                                 (cons 'pct (inexact pct)))
                                           rev-passes)))
                             (loop (cdr lines) tot-ms tot-alloc rev-passes))))
                      (else
                       (loop (cdr lines) tot-ms tot-alloc rev-passes)))))))))))

(define (%canon-build-std-md timestamp specs results perf?)
  (let ((p (open-output-string)))
    (display "# Proteus Canonical Benchmark Report: x86-64 vs Proteus C vs Pure C\n\n" p)
    (display "- **Timestamp**: `" p) (display timestamp p) (display "`\n" p)
    (display "- **Environment**: `" p) (display (cdr (assoc 'os specs)) p) (display " " p) (display (cdr (assoc 'arch specs)) p)
    (display " (" p) (display (cdr (assoc 'kernel specs)) p) (display ")`, `GCC " p) (display (cdr (assoc 'gcc specs)) p) (display "`\n" p)
    (display "- **CPU**: `" p) (display (cdr (assoc 'cpu_model specs)) p) (display "` (" p) (display (cdr (assoc 'cpu_count specs)) p) (display " cores)\n" p)
    (display "- **Memory**: `" p) (display (cdr (assoc 'mem_total specs)) p) (display "`\n" p)
    (display "- **Conforms to**: DSN-33, Issue #620, Issue #622, Issue #623\n\n" p)
    (display "## 1. 実行時間比較（Execution Latency）\n\n" p)
    (display "| ワークロード | x86-64 Native (ms) | Proteus C -O2 (ms) | Pure C -O2 (ms) | 対 Pure C 比率 (x86 / Pure) | 対 Proteus C 比率 (x86 / Proteus C) |\n" p)
    (display "|---|---|---|---|---|---|\n" p)
    (for-each
     (lambda (r)
       (let ((x (cdr (assoc 'x86 r)))
             (c (cdr (assoc 'proteus_c r)))
             (u (cdr (assoc 'pure_c r))))
         (display "| **" p) (display (cdr (assoc 'name r)) p)
         (display "** | " p) (display (bench-format-fixed (cdr (assoc 'mean_ms x)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms x)) 2) p)
         (display " (min: " p) (display (bench-format-fixed (cdr (assoc 'min_ms x)) 2) p) (display ") | " p)
         (display (bench-format-fixed (cdr (assoc 'mean_ms c)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms c)) 2) p)
         (display " (min: " p) (display (bench-format-fixed (cdr (assoc 'min_ms c)) 2) p) (display ") | " p)
         (display (bench-format-fixed (cdr (assoc 'mean_ms u)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms u)) 2) p)
         (display " (min: " p) (display (bench-format-fixed (cdr (assoc 'min_ms u)) 2) p) (display ") | **" p)
         (display (bench-format-fixed (cdr (assoc 'ratio_x86_to_pure_c r)) 2) p) (display "x** | **" p)
         (display (bench-format-fixed (cdr (assoc 'ratio_x86_to_proteus_c r)) 2) p) (display "x** |\n" p)))
     results)
    (display "\n## 2. バイナリフットプリント（Binary Size）\n\n" p)
    (display "| ワークロード | x86-64 Native (Bytes) | Proteus C -O2 (Bytes) | Pure C -O2 (Bytes) |\n|---|---|---|---|\n" p)
    (for-each
     (lambda (r)
       (display "| **" p) (display (cdr (assoc 'name r)) p)
       (display "** | " p) (display (bench-format-int-commas (cdr (assoc 'size_bytes (cdr (assoc 'x86 r))))) p) (display " B | " p)
       (display (bench-format-int-commas (cdr (assoc 'size_bytes (cdr (assoc 'proteus_c r))))) p) (display " B | " p)
       (display (bench-format-int-commas (cdr (assoc 'size_bytes (cdr (assoc 'pure_c r))))) p) (display " B |\n" p))
     results)
    (get-output-string p)))

(define (%canon-build-baseline-md timestamp specs results nanopass perf? iters)
  (let ((p (open-output-string)))
    (display "# Proteus Canonical Performance Baseline Report (BASELINE.md)\n\n" p)
    (display "- **Measurement Timestamp**: `" p) (display timestamp p) (display "`\n" p)
    (display "- **Execution Architecture**: `x86-64 Native (Freestanding / libc-free)` vs `Proteus C Backend (-O2)` vs `Pure C Baseline (-O2)`\n" p)
    (display "- **System Platform**: `" p) (display (cdr (assoc 'os specs)) p) (display " " p) (display (cdr (assoc 'arch specs)) p)
    (display " (" p) (display (cdr (assoc 'kernel specs)) p) (display ")`\n" p)
    (display "- **CPU Architecture**: `" p) (display (cdr (assoc 'cpu_model specs)) p) (display "` (" p) (display (cdr (assoc 'cpu_count specs)) p) (display " Cores)\n" p)
    (display "- **Total Physical Memory**: `" p) (display (cdr (assoc 'mem_total specs)) p) (display "`\n" p)
    (display "- **C Toolchain**: `GCC " p) (display (cdr (assoc 'gcc specs)) p) (display "` (`-O2 -Wall -Wextra`)\n" p)
    (display "- **Statistical Parameters**: `" p) (display iters p) (display " 反復試行` による平均値 (Mean) ± 標準偏差 (StdDev) および中央値 (Median)\n" p)
    (display "- **Conforms to**: **DSN-33 (Proteus 統合仕様書)**, **Issue #620**, **Issue #622**, **Issue #623**\n\n---\n\n" p)
    (display "## 2. 実行時間ベンチマーク結果（Execution Latency）\n\n" p)
    (display "| ワークロード | x86-64 Native (ms) | Proteus C -O2 (ms) | Pure C -O2 (ms) | Chez Scheme (ms) | Gauche (ms) | 対 Pure C 比率 (x86/Pure) | 対 Chez 比率 (x86/Chez) |\n" p)
    (display "|---|---|---|---|---|---|:---:|:---:|\n" p)
    (for-each
     (lambda (r)
       (let* ((x (cdr (assoc 'x86 r)))
              (c (cdr (assoc 'proteus_c r)))
              (u (cdr (assoc 'pure_c r)))
              (cz (assoc 'chez r))
              (go (assoc 'gauche r))
              (rcz (assoc 'ratio_x86_to_chez r)))
         (display "| **" p) (display (cdr (assoc 'name r)) p)
         (display "** | " p) (display (bench-format-fixed (cdr (assoc 'mean_ms x)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms x)) 2) p)
         (display " (med: " p) (display (bench-format-fixed (cdr (assoc 'median_ms x)) 2) p) (display ") | " p)
         (display (bench-format-fixed (cdr (assoc 'mean_ms c)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms c)) 2) p) (display " | " p)
         (display (bench-format-fixed (cdr (assoc 'mean_ms u)) 2) p) (display " ± " p) (display (bench-format-fixed (cdr (assoc 'std_ms u)) 2) p) (display " | " p)
         (display (if cz (string-append (bench-format-fixed (cdr (assoc 'mean_ms (cdr cz))) 2) " ± " (bench-format-fixed (cdr (assoc 'std_ms (cdr cz))) 2)) "N/A") p) (display " | " p)
         (display (if go (string-append (bench-format-fixed (cdr (assoc 'mean_ms (cdr go))) 2) " ± " (bench-format-fixed (cdr (assoc 'std_ms (cdr go))) 2)) "N/A") p) (display " | **" p)
         (display (bench-format-fixed (cdr (assoc 'ratio_x86_to_pure_c r)) 2) p) (display "x** | " p)
         (display (if (and rcz (cdr rcz)) (string-append "**" (bench-format-fixed (cdr rcz) 2) "x**") "N/A") p) (display " |\n" p)))
     results)
    (get-output-string p)))

(define (benchmark-c-vs-x86-main args)
  (let* ((opts (%canon-parse-args args))
         (perf? (cdr (assoc 'perf opts)))
         (baseline? (cdr (assoc 'baseline opts)))
         (iters (or (cdr (assoc 'iterations opts)) (if baseline? 30 10)))
         (warmup (or (cdr (assoc 'warmup opts)) (if baseline? 5 3)))
         (nano? (or baseline? (cdr (assoc 'include_nanopass opts))))
         (schemes? (cdr (assoc 'include_schemes opts)))
         (specs (bench-system-specs))
         (ts (bench-utc-iso8601))
         (compiler-bin (bench-find-aot-compiler #f))
         (chez-bin (or (bench-which "chezscheme") (bench-which "scheme")))
         (gosh-bin (bench-which "gosh"))
         (tmpdir (make-temp-directory "proteus-cx86")))
    (create-directory-parents *canon-build-dir*)
    (create-directory-parents *canon-baselines-dir*)
    (guard (ex
            (else
             (guard (ex2 (else #f)) (delete-directory-recursive tmpdir))
             (raise ex)))
      (display "================================================================================================\n")
      (display " Proteus Canonical Performance Benchmark: x86-64 Freestanding vs Proteus C vs Pure C\n")
      (display " Platform : ") (display (cdr (assoc 'platform specs))) (display " (") (display (cdr (assoc 'cpu_model specs)))
      (display ", ") (display (cdr (assoc 'cpu_count specs))) (display " cores)\n")
      (display " Toolchain: GCC ") (display (cdr (assoc 'gcc specs)))
      (display ", Engine: ") (display (if (file-regular? "bin/proteus-boot") "proteus-boot" "gosh")) (newline)
      (display " Mode     : ") (display (if baseline? "Canonical Baseline Recording" "Standard Evaluation"))
      (display " (") (display iters) (display " iters, ") (display warmup) (display " warmup)\n")
      (if perf? (display " Profiling: Linux perf hardware counters & GC stats enabled (--perf)\n"))
      (display "================================================================================================\n")
      (flush-output-port)

      (let loop ((ws *canon-workloads*) (idx 1) (rev-res '()))
        (if (null? ws)
            (let* ((results (reverse rev-res))
                   (nano-prof (if nano? (%canon-measure-nanopass compiler-bin gosh-bin tmpdir) '()))
                   (md-content (%canon-build-std-md ts specs results perf?))
                   (md-file (string-append *canon-build-dir* "/bench_results.md"))
                   (json-file (string-append *canon-build-dir* "/bench_results.json"))
                   (json-data
                    (append
                     (list (cons 'timestamp ts)
                           (cons 'os (cdr (assoc 'os specs)))
                           (cons 'arch (cdr (assoc 'arch specs)))
                           (cons 'kernel (cdr (assoc 'kernel specs)))
                           (cons 'cpu_model (cdr (assoc 'cpu_model specs)))
                           (cons 'cpu_count (cdr (assoc 'cpu_count specs)))
                           (cons 'mem_total (cdr (assoc 'mem_total specs)))
                           (cons 'gcc (cdr (assoc 'gcc specs)))
                           (cons 'perf_enabled perf?)
                           (cons 'results (list->vector results)))
                     (if (pair? nano-prof) (list (cons 'nanopass_profile nano-prof)) '()))))
              (delete-directory-recursive tmpdir)
              (display "\n==================================================================================================\n")
              (display " PROTEUS CANONICAL BENCHMARK SUMMARY (Execution Time in milliseconds; lower is faster)\n")
              (display "==================================================================================================\n")
              (display (bench-pad-right "Workload" 32)) (display " | ")
              (display (bench-pad-right "x86-64 Native" 14)) (display " | ")
              (display (bench-pad-right "Proteus C (-O2)" 14)) (display " | ")
              (display (bench-pad-right "Pure C (-O2)" 13)) (display " | ")
              (display (bench-pad-right "x86 / Pure C" 12)) (newline)
              (display (bench-repeat-char #\- 98)) (newline)
              (for-each
               (lambda (r)
                 (display (bench-pad-right (cdr (assoc 'name r)) 32)) (display " | ")
                 (display (bench-pad-left (string-append (bench-format-fixed (cdr (assoc 'mean_ms (cdr (assoc 'x86 r)))) 2) " ms") 14)) (display " | ")
                 (display (bench-pad-left (string-append (bench-format-fixed (cdr (assoc 'mean_ms (cdr (assoc 'proteus_c r)))) 2) " ms") 14)) (display " | ")
                 (display (bench-pad-left (string-append (bench-format-fixed (cdr (assoc 'mean_ms (cdr (assoc 'pure_c r)))) 2) " ms") 13)) (display " | ")
                 (display (bench-pad-left (string-append (bench-format-fixed (cdr (assoc 'ratio_x86_to_pure_c r)) 2) "x") 12)) (newline))
               results)
              (display "==================================================================================================\n")

              (bench-write-file-string md-file md-content)
              (bench-write-file-string *canon-report-md* md-content)
              (bench-write-json-file json-file json-data)
              (bench-write-json-file *canon-latest-json* json-data)
              (display "\n[INFO] Reports successfully written to:\n")
              (display "  - ") (display md-file) (newline)
              (display "  - ") (display *canon-report-md*) (newline)
              (display "  - ") (display json-file) (newline)
              (display "  - ") (display *canon-latest-json*) (newline)
              (if baseline?
                  (begin
                    (bench-write-json-file *canon-baseline-json* json-data)
                    (bench-write-file-string *canon-baseline-md* (%canon-build-baseline-md ts specs results nano-prof perf? iters))
                    (display "\n[CANONICAL BASELINE ESTABLISHED]\n")
                    (display "  - Data: ") (display *canon-baseline-json*) (newline)
                    (display "  - Document: ") (display *canon-baseline-md*) (newline)))
              0)
            (let* ((w (car ws))
                   (wid (list-ref w 0))
                   (wname (list-ref w 1))
                   (wdesc (list-ref w 2))
                   (expr (list-ref w 3))
                   (pure-c-src (list-ref w 4))
                   (expected (list-ref w 5)))
              (display "\n[") (display idx) (display "/") (display (length *canon-workloads*))
              (display "] Workload: ") (display wname) (display " (") (display wdesc) (display ")\n")
              (flush-output-port)

              ;; 1. Proteus x86-64
              (display "  [1/3] Compiling Proteus x86-64 (freestanding)...") (flush-output-port)
              (let* ((t0 (%posix-monotonic-ns))
                     (x86-bin (%canon-compile-x86 wid expr compiler-bin gosh-bin))
                     (dt0 (/ (inexact (- (%posix-monotonic-ns) t0)) 1000000000.0))
                     (x86-size (file-size x86-bin))
                     (x86-out (%canon-verify-output x86-bin)))
                (display " done (") (display (bench-format-fixed dt0 2)) (display "s)\n")
                (if (not (string=? x86-out expected))
                    (error "Output mismatch for x86-64" (list wname expected x86-out)))
                (let* ((x86-m (%canon-measure-exec x86-bin iters warmup))
                       (x86-p (if perf? (bench-run-with-perf (list x86-bin) (list (cons "PROTEUS_QUIET" "1")) *bench-default-timeout-ms*) #f))
                       (x86-gc (if perf? (%canon-measure-gc x86-bin) #f)))
                  (display "        Execution: ") (display (bench-format-fixed (cdr (assoc 'mean_ms x86-m)) 2))
                  (display " ms (med: ") (display (bench-format-fixed (cdr (assoc 'median_ms x86-m)) 2))
                  (display " ms, std: ") (display (bench-format-fixed (cdr (assoc 'std_ms x86-m)) 2))
                  (display " ms) | Size: ") (display x86-size) (display " B\n")

                  ;; 2. Proteus C (-O2)
                  (display "  [2/3] Compiling Proteus C backend (-O2)...") (flush-output-port)
                  (let* ((t1 (%posix-monotonic-ns))
                         (c-bin (%canon-compile-proteus-c wid expr compiler-bin gosh-bin))
                         (dt1 (/ (inexact (- (%posix-monotonic-ns) t1)) 1000000000.0))
                         (c-size (file-size c-bin))
                         (c-out (%canon-verify-output c-bin)))
                    (display " done (") (display (bench-format-fixed dt1 2)) (display "s)\n")
                    (if (not (string=? c-out expected))
                        (error "Output mismatch for Proteus C" (list wname expected c-out)))
                    (let* ((c-m (%canon-measure-exec c-bin iters warmup))
                           (c-p (if perf? (bench-run-with-perf (list c-bin) (list (cons "PROTEUS_QUIET" "1")) *bench-default-timeout-ms*) #f))
                           (c-gc (if perf? (%canon-measure-gc c-bin) #f)))
                      (display "        Execution: ") (display (bench-format-fixed (cdr (assoc 'mean_ms c-m)) 2))
                      (display " ms (med: ") (display (bench-format-fixed (cdr (assoc 'median_ms c-m)) 2))
                      (display " ms, std: ") (display (bench-format-fixed (cdr (assoc 'std_ms c-m)) 2))
                      (display " ms) | Size: ") (display c-size) (display " B\n")

                      ;; 3. Pure C (-O2)
                      (display "  [3/3] Compiling Pure C baseline (-O2)...") (flush-output-port)
                      (let* ((t2 (%posix-monotonic-ns))
                             (pc-bin (%canon-compile-pure-c wid pure-c-src))
                             (dt2 (/ (inexact (- (%posix-monotonic-ns) t2)) 1000000000.0))
                             (pc-size (file-size pc-bin))
                             (pc-out (%canon-verify-output pc-bin)))
                        (display " done (") (display (bench-format-fixed dt2 2)) (display "s)\n")
                        (if (not (string=? pc-out expected))
                            (error "Output mismatch for Pure C" (list wname expected pc-out)))
                        (let* ((pc-m (%canon-measure-exec pc-bin iters warmup))
                               (pc-p (if perf? (bench-run-with-perf (list pc-bin) (list (cons "PROTEUS_QUIET" "1")) *bench-default-timeout-ms*) #f))
                               (ext-iters (if (< iters 10) iters 10))
                               (chez-m (if (and schemes? chez-bin) (%canon-measure-ext (list chez-bin "-q") expr ext-iters warmup tmpdir (string-append wid "_cz")) #f))
                               (gosh-m (if (and schemes? gosh-bin) (%canon-measure-ext (list gosh-bin) expr ext-iters warmup tmpdir (string-append wid "_go")) #f))
                               (xm (cdr (assoc 'mean_ms x86-m)))
                               (cm (cdr (assoc 'mean_ms c-m)))
                               (pm (cdr (assoc 'mean_ms pc-m)))
                               (rx-pure (bench-safe-div xm pm 1.0))
                               (rx-prot (bench-safe-div xm cm 1.0))
                               (rx-chez (if chez-m (bench-safe-div xm (cdr (assoc 'mean_ms chez-m)) #f) #f))
                               (item
                                (append
                                 (list (cons 'id wid)
                                       (cons 'name wname)
                                       (cons 'expected expected)
                                       (cons 'x86 (append x86-m (list (cons 'size_bytes x86-size))))
                                       (cons 'proteus_c (append c-m (list (cons 'size_bytes c-size))))
                                       (cons 'pure_c (append pc-m (list (cons 'size_bytes pc-size))))
                                       (cons 'ratio_x86_to_pure_c rx-pure)
                                       (cons 'ratio_x86_to_proteus_c rx-prot))
                                 (if chez-m
                                     (append (list (cons 'chez chez-m))
                                             (if rx-chez (list (cons 'ratio_x86_to_chez rx-chez)) '()))
                                     '())
                                 (if gosh-m (list (cons 'gauche gosh-m)) '())
                                 (if perf?
                                     (list (cons 'perf (list (cons 'x86 (or x86-p '()))
                                                             (cons 'proteus_c (or c-p '()))
                                                             (cons 'pure_c (or pc-p '()))))
                                           (cons 'gc_stats (list (cons 'x86 (or x86-gc '()))
                                                                 (cons 'proteus_c (or c-gc '())))))
                                     '()))))
                          (display "        Execution: ") (display (bench-format-fixed pm 2))
                          (display " ms (med: ") (display (bench-format-fixed (cdr (assoc 'median_ms pc-m)) 2))
                          (display " ms, std: ") (display (bench-format-fixed (cdr (assoc 'std_ms pc-m)) 2))
                          (display " ms) | Size: ") (display pc-size) (display " B\n")
                          (if chez-m
                              (begin (display "        ChezScheme: ") (display (bench-format-fixed (cdr (assoc 'mean_ms chez-m)) 2)) (display " ms\n")))
                          (if gosh-m
                              (begin (display "        Gauche    : ") (display (bench-format-fixed (cdr (assoc 'mean_ms gosh-m)) 2)) (display " ms\n")))
                          (display "  => Output Verified: ") (display expected) (display " [All implementations match 100%]\n")
                          (flush-output-port)
                          (loop (cdr ws) (+ idx 1) (cons item rev-res))))))))))))))

(exit (benchmark-c-vs-x86-main (cdr (command-line))))
