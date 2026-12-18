;;; =======================================================================
;;; Proteus Multi-Implementation Benchmark Suite
;;; Compares Proteus (x86-64 Native & Portable C) against Chez Scheme,
;;; GNU Guile 3.0, Chibi-Scheme, and Gauche.
;;; (benchmarks/run_bench_multi_scheme.scm)
;;; Conforms to Issue #1111 and DSN-33 Architecture Specification.
;;; =======================================================================

(define *multi-workloads*
  (list
    (list "fib_30" "Recursive Fibonacci (fib 30)" 3
          "(letrec ((fib (lambda (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))))) (fib 30))"
          "832040")
    (list "loop_10m" "Tail-Recursive Loop (10,000,000)" 5
          "(letrec ((loop (lambda (i acc) (if (= i 10000000) acc (loop (+ i 1) (+ acc i)))))) (loop 0 0))"
          "49999995000000")
    (list "closure_1m" "Higher-Order Closure (1,000,000)" 5
          "(letrec ((iter (lambda (n f acc) (if (= n 0) acc (iter (- n 1) f (f acc)))))) (iter 1000000 (lambda (x) (+ x 1)) 0))"
          "1000000")
    (list "list_100k" "List Alloc & Traverse (100,000)" 5
          "(letrec ((iota (lambda (n acc) (if (= n 0) acc (iota (- n 1) (cons n acc))))) (sum (lambda (lst acc) (if (pair? lst) (sum (cdr lst) (+ acc (car lst))) acc)))) (sum (iota 100000 '()) 0))"
          "5000050000")))

(define (%multi-print-help)
  (display "Usage: run_bench_multi_scheme.scm [OPTIONS]\n")
  (display "  --iterations N   Override iteration count for all workloads (1..100)\n")
  (display "  -h, --help       Show this help message\n"))

(define (%multi-parse-args args)
  (let loop ((xs args) (iters-ovr #f))
    (if (null? xs)
        iters-ovr
        (let ((a (car xs)))
          (cond
            ((or (string=? a "-h") (string=? a "--help"))
             (%multi-print-help)
             (exit 0))
            ((string=? a "--iterations")
             (if (null? (cdr xs)) (error "--iterations requires a value"))
             (loop (cddr xs) (bench-parse-bounded-int (cadr xs) "--iterations" 1 100)))
            (else (error "Unknown argument" a)))))))

(define (%multi-compile-to-out compiler-bin gosh-bin expr out-path tmpdir)
  (let ((env (list (cons "PROTEUS_QUIET" "1")
                   (cons "PROTEUS_GC_PROFILE" "compiler"))))
    (cond
      (compiler-bin
       (let ((r (bench-run-checked (list compiler-bin)
                                   (list (cons 'stdin expr)
                                         (cons 'env env)
                                         (cons 'timeout-ms *bench-default-timeout-ms*))
                                   "Proteus compiler")))
         (bench-write-file-string out-path (process-result-stdout r))))
      (gosh-bin
       (let ((r (bench-run-checked (list gosh-bin "build/compiler.scm")
                                   (list (cons 'stdin expr)
                                         (cons 'env env)
                                         (cons 'timeout-ms *bench-default-timeout-ms*))
                                   "gosh compiler.scm")))
         (bench-write-file-string out-path (process-result-stdout r))))
      (else
       (error "No Proteus compiler or gosh found for build/compiler.scm")))))

(define (%multi-measure-cmd argv iters)
  (let loop ((i 0) (rev-ms '()) (last-out ""))
    (if (>= i iters)
        (list (bench-mean (reverse rev-ms))
              (bench-min (reverse rev-ms))
              last-out)
        (let* ((r (process-run argv (list (cons 'env (list (cons "PROTEUS_PRINT_RESULT" "1")))
                                          (cons 'timeout-ms *bench-default-timeout-ms*))))
               (ms (/ (inexact (process-result-elapsed-ns r)) 1000000.0)))
          (if (or (process-result-timed-out? r) (not (= (process-result-exit-code r) 0)))
              (error "Benchmark command failed" (list argv (process-result-stderr r))))
          (loop (+ i 1)
                (cons ms rev-ms)
                (bench-str-trim (process-result-stdout r)))))))

(define (%multi-measure-script bin-path build-argv-fn script-text suffix iters tmpdir)
  (if (not bin-path)
      #f
      (let ((fpath (string-append tmpdir "/bench_ext" suffix)))
        (bench-write-file-string fpath script-text)
        (guard (ex
                (else
                 (if (file-exists? fpath) (delete-file fpath))
                 (list #f #f (string-append "ERROR: " (if (string? ex) ex "exec failed")))))
          (let ((res (%multi-measure-cmd (build-argv-fn bin-path fpath) iters)))
            (if (file-exists? fpath) (delete-file fpath))
            res)))))

(define (%multi-fmt-ms val)
  (if val
      (string-append (bench-format-fixed val 2) " ms")
      "N/A"))

(define (run-bench-multi-main args)
  (let* ((iters-ovr (%multi-parse-args args))
         (compiler-bin (bench-find-aot-compiler #f))
         (chez-bin (or (bench-which "chezscheme") (bench-which "scheme")))
         (guile-bin (bench-which "guile"))
         (chibi-bin (bench-which "chibi-scheme"))
         (gosh-bin (bench-which "gosh"))
         (specs (bench-system-specs))
         (build-dir "build/bench_multi")
         (tmpdir (make-temp-directory "proteus-multi")))
    (create-directory-parents build-dir)
    (guard (ex
            (else
             (guard (ex2 (else #f)) (delete-directory-recursive tmpdir))
             (raise ex)))
      (display "===============================================================================================\n")
      (display " Proteus Comprehensive Benchmark: Proteus (x86 & C) vs Chez Scheme vs Guile vs Chibi vs Gauche\n")
      (display " Environment: ")
      (display (cdr (assoc 'os specs)))
      (display " ")
      (display (cdr (assoc 'arch specs)))
      (display ", GCC ")
      (display (cdr (assoc 'gcc specs)))
      (newline)
      (display "===============================================================================================\n")
      (flush-output-port)

      (let loop ((ws *multi-workloads*) (rev-rows '()))
        (if (null? ws)
            (let ((rows (reverse rev-rows)))
              (delete-directory-recursive tmpdir)
              (display "\n=========================================================================================================\n")
              (display " COMPREHENSIVE PERFORMANCE SUMMARY TABLE (Execution Time in milliseconds, lower is faster)\n")
              (display "=========================================================================================================\n")
              (display (bench-pad-right "Workload" 34))
              (display " | ")
              (display (bench-pad-right "Proteus x86" 11))
              (display " | ")
              (display (bench-pad-right "Proteus C (-O2)" 15))
              (display " | ")
              (display (bench-pad-right "Chez Scheme" 11))
              (display " | ")
              (display (bench-pad-right "Guile 3.0" 10))
              (display " | ")
              (display (bench-pad-right "Chibi-Scheme" 12))
              (display " | ")
              (display (bench-pad-right "Gauche" 10))
              (newline)
              (display (bench-repeat-char #\- 115))
              (newline)
              (for-each
               (lambda (r)
                 (display (bench-pad-right (list-ref r 0) 34))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 1)) 11))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 2)) 15))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 3)) 11))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 4)) 10))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 5)) 12))
                 (display " | ")
                 (display (bench-pad-left (%multi-fmt-ms (list-ref r 6)) 10))
                 (newline))
               rows)
              (display "=========================================================================================================\n")
              0)
            (let* ((w (car ws))
                   (wid (list-ref w 0))
                   (wname (list-ref w 1))
                   (iters (or iters-ovr (list-ref w 2)))
                   (expr (list-ref w 3))
                   (expected (list-ref w 4))
                   (s-path (string-append build-dir "/" wid ".s"))
                   (o-path (string-append build-dir "/" wid ".o"))
                   (x86-bin (string-append build-dir "/" wid "_x86"))
                   (c-path (string-append build-dir "/" wid ".c"))
                   (c-bin (string-append build-dir "/" wid "_c")))
              (display "\n--- Workload: ")
              (display wname)
              (display " (iters=")
              (display iters)
              (display ") ---\n")
              (flush-output-port)

              ;; 1. Proteus x86-64
              (%multi-compile-to-out compiler-bin gosh-bin expr s-path tmpdir)
              (bench-run-checked (list "as" "--64" s-path "-o" o-path)
                                 (list (cons 'timeout-ms *bench-default-timeout-ms*)) "as")
              (bench-run-checked (list "ld" "-m" "elf_x86_64" "-static" o-path "-o" x86-bin)
                                 (list (cons 'timeout-ms *bench-default-timeout-ms*)) "ld")
              (let* ((rx86 (%multi-measure-cmd (list x86-bin) iters))
                     (mx86 (list-ref rx86 0))
                     (ox86 (list-ref rx86 2)))
                (if (not (string=? ox86 expected))
                    (error "Output mismatch in Proteus x86-64" (list wid expected ox86)))
                (display "  [Proteus x86-64] : ")
                (display (bench-pad-left (bench-format-fixed mx86 2) 7))
                (display " ms (out: ")
                (display ox86)
                (display ")\n")

                ;; 2. Proteus C (-O2)
                (%multi-compile-to-out compiler-bin gosh-bin (string-append "(!target c)\n" expr) c-path tmpdir)
                (bench-run-checked (list "gcc" "-Wall" "-Wextra" "-Werror" "-Wno-unused-label" "-O2" c-path "-o" c-bin)
                                   (list (cons 'timeout-ms *bench-default-timeout-ms*)) "gcc")
                (let* ((rc (%multi-measure-cmd (list c-bin) iters))
                       (mc (list-ref rc 0))
                       (oc (list-ref rc 2)))
                  (if (not (string=? oc expected))
                      (error "Output mismatch in Proteus C" (list wid expected oc)))
                  (display "  [Proteus C -O2]  : ")
                  (display (bench-pad-left (bench-format-fixed mc 2) 7))
                  (display " ms (out: ")
                  (display oc)
                  (display ")\n")

                  ;; 3. Chez Scheme
                  (let* ((chez-res (%multi-measure-script chez-bin
                                                          (lambda (b p) (list b "--script" p))
                                                          (string-append "(display " expr ") (newline)\n")
                                                          ".ss" iters tmpdir))
                         (mchez (and chez-res (list-ref chez-res 0)))
                         (ochez (and chez-res (list-ref chez-res 2)))
                         ;; 4. Guile 3.0
                         (guile-res (%multi-measure-script guile-bin
                                                           (lambda (b p) (list b "--no-auto-compile" "-s" p))
                                                           (string-append "(display " expr ") (newline)\n")
                                                           ".scm" iters tmpdir))
                         (mguile (and guile-res (list-ref guile-res 0)))
                         (oguile (and guile-res (list-ref guile-res 2)))
                         ;; 5. Chibi-Scheme
                         (chibi-res (if chibi-bin
                                        (guard (ex (else (list #f #f "ERROR")))
                                          (%multi-measure-cmd (list chibi-bin "-p" expr) iters))
                                        #f))
                         (mchibi (and chibi-res (list-ref chibi-res 0)))
                         (ochibi (and chibi-res (list-ref chibi-res 2)))
                         ;; 6. Gauche
                         (gosh-res (%multi-measure-script gosh-bin
                                                          (lambda (b p) (list b p))
                                                          (string-append "(display (begin " expr ")) (newline)\n")
                                                          ".gosh.scm" iters tmpdir))
                         (mgosh (and gosh-res (list-ref gosh-res 0)))
                         (ogosh (and gosh-res (list-ref gosh-res 2))))
                    (display "  [Chez Scheme]    : ") (display (%multi-fmt-ms mchez)) (display " (out: ") (display (or ochez "N/A")) (display ")\n")
                    (display "  [Guile 3.0]      : ") (display (%multi-fmt-ms mguile)) (display " (out: ") (display (or oguile "N/A")) (display ")\n")
                    (display "  [Chibi-Scheme]   : ") (display (%multi-fmt-ms mchibi)) (display " (out: ") (display (or ochibi "N/A")) (display ")\n")
                    (display "  [Gauche]         : ") (display (%multi-fmt-ms mgosh)) (display " (out: ") (display (or ogosh "N/A")) (display ")\n")
                    (flush-output-port)
                    (loop (cdr ws)
                          (cons (list wname mx86 mc mchez mguile mchibi mgosh) rev-rows)))))))))))

(exit (run-bench-multi-main (cdr (command-line))))
