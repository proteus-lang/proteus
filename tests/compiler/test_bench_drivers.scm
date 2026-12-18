;;; =======================================================================
;;; Unit & Integration Tests for Migrated Scheme Benchmark/Profiler/Diff
;;; Drivers and C99 Helpers (Issue #1111)
;;; Loaded via PROTEUS_LIBRARY_ONLY=1 with -l libs in mk/bench.mk.
;;; =======================================================================

(define *bd-pass* 0)
(define *bd-fail* 0)

(define (bd-assert-true name cond?)
  (if cond?
      (set! *bd-pass* (+ *bd-pass* 1))
      (begin
        (set! *bd-fail* (+ *bd-fail* 1))
        (display (string-append "[FAIL] " name "\n") (current-error-port)))))

(define (bd-assert-equal name actual expected)
  (if (equal? actual expected)
      (set! *bd-pass* (+ *bd-pass* 1))
      (begin
        (set! *bd-fail* (+ *bd-fail* 1))
        (display (string-append "[FAIL] " name ": expected ") (current-error-port))
        (write expected (current-error-port))
        (display ", got " (current-error-port))
        (write actual (current-error-port))
        (newline (current-error-port)))))

(define (bd-assert-raises name thunk)
  (let ((raised? (guard (ex (else #t)) (thunk) #f)))
    (bd-assert-true name raised?)))

(define (%bd-parse-tmp-dir args)
  (let loop ((xs args) (dir "build/test_bench_drivers_tmp"))
    (cond
      ((null? xs) dir)
      ((and (string=? (car xs) "--tmp-dir") (pair? (cdr xs)))
       (loop (cddr xs) (cadr xs)))
      (else (loop (cdr xs) dir)))))

(define (%bd-test-common tmp-dir)
  ;; Formatting & strings
  (bd-assert-equal "format-fixed 1.256 -> 1.26" (bench-format-fixed 1.256 2) "1.26")
  (bd-assert-equal "format-fixed -0.05 -> -0.05" (bench-format-fixed (- 0.0 0.05) 2) "-0.05")
  (bd-assert-equal "format-signed-fixed +2.50" (bench-format-signed-fixed 2.5 2) "+2.50")
  (bd-assert-equal "format-int-commas" (bench-format-int-commas 1234567) "1,234,567")
  (bd-assert-equal "str-trim" (bench-str-trim "  \tabc \r\n") "abc")
  (bd-assert-equal "str-split-char" (bench-str-split-char "a|b||c" #\|) '("a" "b" "" "c"))
  (bd-assert-equal "str-split-ws" (bench-str-split-ws "  x\t y   z ") '("x" "y" "z"))
  (bd-assert-equal "str-replace" (bench-str-replace "foo-bar-foo" "foo" "baz") "baz-bar-baz")
  (bd-assert-true "str-contains?" (bench-str-contains? "hello world" "lo wo"))
  (bd-assert-equal "truncate" (bench-truncate "abcdefgh" 5) "abcde")

  ;; Stats & CWE-369 safe division
  (bd-assert-equal "safe-div zero" (bench-safe-div 10.0 0.0 -1.0) -1.0)
  (bd-assert-equal "mean" (bench-mean '(1.0 2.0 3.0 4.0)) 2.5)
  (bd-assert-equal "median odd" (bench-median '(5.0 1.0 3.0)) 3.0)
  (bd-assert-equal "median even" (bench-median '(10.0 2.0 4.0 6.0)) 5.0)
  (bd-assert-equal "min" (bench-min '(5.0 1.0 3.0)) 1.0)
  (bd-assert-equal "max" (bench-max '(5.0 1.0 3.0)) 5.0)
  (bd-assert-true "stdev" (< (abs (- (bench-stdev '(2.0 4.0 4.0 4.0 5.0 5.0 7.0 9.0)) 2.1380899)) 0.001))

  ;; Parsers
  (bd-assert-equal "extract-result"
                   (bench-extract-result "boot\n=> Result: 832040\n")
                   "832040")
  (bd-assert-equal "parse-size"
                   (bench-parse-size-output "   text\t   data\t    bss\n  12345\t    678\t     90\n")
                   '(12345 678 90))
  (let ((perf (bench-parse-perf-csv "1000000,,cycles,10,100.00\n2000000,,instructions,10,100.00\n500,,branches,10,100.00\n25,,branch-misses,10,100.00\n")))
    (bd-assert-true "parse-perf non-false" (pair? perf))
    (bd-assert-equal "parse-perf cycles" (cdr (assoc 'cycles perf)) 1000000)
    (bd-assert-equal "parse-perf insns" (cdr (assoc 'instructions perf)) 2000000))
  (let ((gc (bench-parse-gc-stats "[PROTEUS GC STATS] Collections: 4, Peak_Live_Bytes: 16384\n")))
    (bd-assert-equal "parse-gc collections" (cdr (assoc 'collections gc)) "4")
    (bd-assert-equal "parse-gc peak" (cdr (assoc 'peak_live_bytes gc)) "16384"))

  ;; Mytkowicz 4 KiB stack alignment env padding
  (let ((padded (bench-make-padded-env '(("FOO" . "BAR")) 4096)))
    (bd-assert-true "padded env has BENCHMARK_ENV_PAD" (pair? (assoc "BENCHMARK_ENV_PAD" padded))))

  ;; Security negatives (CWE-22 / CWE-73 / CWE-20)
  (bd-assert-raises "reject empty path" (lambda () (bench-validate-repo-output-path "")))
  (bd-assert-raises "reject parent traversal" (lambda () (bench-validate-repo-output-path "../etc/passwd")))
  (bd-assert-raises "reject mid traversal" (lambda () (bench-validate-repo-output-path "build/../../evil.json")))
  (bd-assert-raises "reject outside abs path" (lambda () (bench-validate-repo-output-path "/tmp/outside.json")))
  (bd-assert-raises "reject ctrl char path" (lambda () (bench-validate-repo-output-path (string-append "build/a" (string (integer->char 1)) "b.json"))))
  (bd-assert-true "accept valid rel path" (bench-str-ends-with? (bench-validate-repo-output-path "build/ok.json") "/build/ok.json"))

  (bd-assert-raises "bounded-int below min" (lambda () (bench-parse-bounded-int "0" "n" 1 100)))
  (bd-assert-raises "bounded-int above max" (lambda () (bench-parse-bounded-int "101" "n" 1 100)))
  (bd-assert-raises "bounded-int non-int" (lambda () (bench-parse-bounded-int "abc" "n" 1 100)))
  (bd-assert-equal "bounded-int ok" (bench-parse-bounded-int "42" "n" 1 100) 42)
  (bd-assert-raises "pos-real zero" (lambda () (bench-parse-pos-real "0" "r")))
  (bd-assert-raises "pos-real negative" (lambda () (bench-parse-pos-real "-2.5" "r")))
  (bd-assert-true "pos-real ok" (= (bench-parse-pos-real "2.5" "r") 2.5))

  ;; JSON round-trip
  (let* ((jpath (string-append tmp-dir "/sample.json"))
         (obj (list (cons 'a 1) (cons 'arr (vector 10 20)) (cons 'empty (vector)) (cons 'nil 'null))))
    (bench-write-json-file jpath obj)
    (let ((loaded (string->json (bench-read-file-string jpath))))
      (bd-assert-equal "json roundtrip a" (cdr (assoc 'a loaded)) 1)
      (bd-assert-equal "json roundtrip empty" (cdr (assoc 'empty loaded)) (vector)))))

(define (%bd-test-profiler)
  (let* ((tsv (string-append
                "[c99-profile] kind=tu file=lapi.c pch_load_us=12 cpp_us=4 parse_us=20 sema_us=10 lower_us=5 opt_us=8 lir_verify_us=1 isel_us=6 x86_peephole_us=1 asm_emit_us=2 asm_pass1_us=1 asm_pass2_us=1 elf_build_us=1 obj_write_us=1 total_us=37500 asm_lines=100 asm_bytes=500 obj_bytes=600\n"
                "[c99-profile] kind=tu file=lapi.c pch_load_us=10 cpp_us=3 parse_us=18 sema_us=9 lower_us=5 opt_us=7 lir_verify_us=1 isel_us=5 x86_peephole_us=1 asm_emit_us=2 asm_pass1_us=1 asm_pass2_us=1 elf_build_us=1 obj_write_us=1 total_us=30000 asm_lines=100 asm_bytes=500 obj_bytes=600\n"
                "[c99-profile] kind=tu file=lparser.c pch_load_us=22 cpp_us=8 parse_us=30 sema_us=15 lower_us=8 opt_us=12 lir_verify_us=2 isel_us=10 x86_peephole_us=2 asm_emit_us=4 asm_pass1_us=2 asm_pass2_us=2 elf_build_us=2 obj_write_us=2 total_us=60000 asm_lines=200 asm_bytes=1000 obj_bytes=1200\n"))
         (recs (profile-parse-records tsv))
         (tus (cdr (assq 'tu recs))))
    (bd-assert-equal "profile-parse-records tu count" (length tus) 3)
    (bd-assert-equal "profile-select-hot-tus"
                     (profile-select-hot-tus tus 1)
                     '("lparser.c")))
  (let ((elf-txt "  [ 1] .text             PROGBITS         0000000000000000 000040 001a20 00  AX  0   0 16\n"))
    (bd-assert-equal "profile-parse-text-section-bytes" (profile-parse-text-section-bytes elf-txt) 6688)))

(define (%bd-test-c99-helpers tmp-dir)
  (bd-assert-equal "c99-quote-scheme-arg plain" (c99-quote-scheme-arg "hello") "\"hello\"")
  (bd-assert-equal "c99-quote-scheme-arg escaped"
                   (c99-quote-scheme-arg "a\"b\\c\nd")
                   "\"a\\\"b\\\\c\\nd\"")
  (let ((p1 (string-append tmp-dir "/flip1.bin"))
        (p2 (string-append tmp-dir "/flip2.bin")))
    (c99-write-all-bytes p1 (bytevector 10 20 30 0))
    (c99-flip-last-byte p1 p2)
    (let ((bv (c99-read-all-bytes p2)))
      (bd-assert-equal "c99-flip-last-byte 0 -> 255" (bytevector-u8-ref bv 3) 255))
    (c99-flip-last-byte p2 p1)
    (let ((bv2 (c99-read-all-bytes p1)))
      (bd-assert-equal "c99-flip-last-byte 255 -> 0" (bytevector-u8-ref bv2 3) 0)))
  (let ((ratios (c99-check-cc-speedup "0" "6000000000" "0" "1000000000" "0" "5000000000" "0" "1000000000")))
    (bd-assert-true "check-cc-speedup >= 5.0" (and (>= (car ratios) 5.0) (>= (cadr ratios) 5.0))))
  (bd-assert-raises "check-cc-speedup < 5.0 fails"
                    (lambda () (c99-check-cc-speedup "0" "2000000000" "0" "1000000000" "0" "5000000000" "0" "1000000000"))))

(define (%bd-test-lua-reporter tmp-dir)
  (let ((all-g (string-append tmp-dir "/all_g.out"))
        (all-u (string-append tmp-dir "/all_u.out"))
        (b-g (string-append tmp-dir "/bench_g.out"))
        (b-u (string-append tmp-dir "/bench_u.out"))
        (out-md (string-append tmp-dir "/lua_perf.md"))
        (out-json (string-append tmp-dir "/lua_perf.json")))
    (bench-write-file-string all-g
      "***** FILE 'calls.lua'*****\ntime: 0.100 (+0.100)\n***** FILE 'locals.lua'*****\ntime: 0.250 (+0.150)\ntotal time: 1.250s\nfinal OK !!!\n")
    (bench-write-file-string all-u
      "***** FILE 'calls.lua'*****\ntime: 0.120 (+0.120)\n***** FILE 'locals.lua'*****\ntime: 0.300 (+0.180)\ntotal time: 1.500s\nfinal OK !!!\n")
    (bench-write-file-string b-g
      (string-append
        "BENCH|vm_arith_loop|0.1000|chk1\n"
        "BENCH|fib_recursion|0.2000|chk2\n"
        "BENCH|table_hash_array|0.3000|chk3\n"
        "BENCH|string_pattern_pack|0.4000|chk4\n"
        "BENCH|coroutine_gc_churn|0.5000|chk5\n"))
    (bench-write-file-string b-u
      (string-append
        "BENCH|vm_arith_loop|0.1200|chk1\n"
        "BENCH|fib_recursion|0.2200|chk2\n"
        "BENCH|table_hash_array|0.3300|chk3\n"
        "BENCH|string_pattern_pack|0.4400|chk4\n"
        "BENCH|coroutine_gc_churn|0.5500|chk5\n"))
    (lua-perf-generate-report "bin/proteus" "bin/proteus" all-g all-u b-g b-u "1.0" "1.2" out-md out-json)
    (bd-assert-true "lua report md exists" (file-exists? out-md))
    (bd-assert-true "lua report json exists" (file-exists? out-json))
    (let ((parsed (string->json (bench-read-file-string out-json))))
      (bd-assert-equal "lua report all_lua ratio"
                       (cdr (assoc 'ratio (cdr (assoc 'all_lua_sec parsed))))
                       1.2))))

(define (%bd-test-sse2-verifier tmp-dir)
  (let ((bv (sse2-hex->bytevector "48 89 e5\nc3")))
    (bd-assert-equal "sse2-hex->bytevector len" (bytevector-length bv) 4)
    (bd-assert-equal "sse2-hex->bytevector byte0" (bytevector-u8-ref bv 0) #x48)
    (bd-assert-equal "sse2-hex->bytevector byte3" (bytevector-u8-ref bv 3) #xc3))
  (bd-assert-raises "sse2 odd hex fails" (lambda () (sse2-hex->bytevector "abc")))
  (let ((bin-p (string-append tmp-dir "/ret.bin"))
        (asm-p (string-append tmp-dir "/ret.s")))
    (bench-write-file-bv bin-p (bytevector #xc3))
    (bench-write-file-string asm-p ".text\n.global _start\n_start:\n  ret\n")
    (verify-sse2-disasm bin-p "c3" asm-p)
    (bd-assert-true "verify-sse2-disasm ret ok" #t)))

(define (%bd-test-cli-help)
  (let ((drivers
         (list (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "benchmarks/benchmark_stage2_vs_proteus.scm" "--help")
               (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "benchmarks/run_bench_multi_scheme.scm" "--help")
               (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "benchmarks/benchmark_proteus.scm" "--help")
               (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "benchmarks/benchmark_c_vs_x86.scm" "--help")
               (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "scripts/profile_lua_build.scm" "--help")
               (list "bin/proteus" "-l" "benchmarks/bench_common.scm" "tools/differential_test_proteus.scm" "--help"))))
    (for-each
      (lambda (argv)
        (let* ((prog (list-ref argv 3))
               (r (process-run argv (list (cons 'env (list (cons "PROTEUS_LIBRARY_ONLY" "0")))
                                          (cons 'timeout-ms 15000)))))
          (bd-assert-equal (string-append "CLI --help exit 0: " prog)
                           (process-result-exit-code r)
                           0)
          (bd-assert-true (string-append "CLI --help non-empty: " prog)
                          (> (string-length (process-result-stdout r)) 10))))
      drivers)))

(define (run-all-bench-driver-tests)
  (let ((tmp-dir (%bd-parse-tmp-dir (command-line))))
    (%bd-test-common tmp-dir)
    (%bd-test-profiler)
    (%bd-test-c99-helpers tmp-dir)
    (%bd-test-lua-reporter tmp-dir)
    (%bd-test-sse2-verifier tmp-dir)
    (%bd-test-cli-help)
    (display (string-append "[TEST] test_bench_drivers: "
                            (number->string *bd-pass*) " passed, "
                            (number->string *bd-fail*) " failed\n"))
    (if (> *bd-fail* 0)
        (exit 1))))

(run-all-bench-driver-tests)
