;;; =======================================================================
;;; Lua 5.4.7 E2E Performance & ELF Section Size Comparison Reporter
;;; (tests/c99/report_lua_perf.scm)
;;; Replaces inline Python reporter in tests/c99/test_lua_selfhost_e2e.sh.
;;; Intended to be loaded with:
;;;   ./bin/proteus -l benchmarks/bench_common.scm tests/c99/report_lua_perf.scm ...
;;; =======================================================================

(define (lua-perf-get-sizes path)
  (let ((m (bench-binary-metrics path)))
    (list (cons 'file_bytes (cdr (assoc 'file_size m)))
          (cons 'text_bytes (cdr (assoc 'text m)))
          (cons 'data_bytes (cdr (assoc 'data m)))
          (cons 'bss_bytes (cdr (assoc 'bss m))))))

(define (%lua-find-substr-idx hay needle start)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (let loop ((i start))
      (cond
        ((> (+ i nlen) hlen) #f)
        ((string=? (substring hay i (+ i nlen)) needle) i)
        (else (loop (+ i 1)))))))

(define (%lua-parse-float-prefix s)
  (let ((n (string-length s)))
    (let skip ((i 0))
      (cond
        ((>= i n) #f)
        ((or (char=? (string-ref s i) #\space) (char=? (string-ref s i) #\tab))
         (skip (+ i 1)))
        (else
         (let collect ((j i))
           (if (and (< j n)
                    (let ((ch (string-ref s j)))
                      (or (and (char>=? ch #\0) (char<=? ch #\9))
                          (char=? ch #\.))))
               (collect (+ j 1))
               (if (> j i)
                   (string->number (substring s i j))
                   #f))))))))

(define (lua-perf-parse-all-total path)
  (let* ((txt (bench-read-file-string path))
         (idx (%lua-find-substr-idx txt "total time:" 0)))
    (if (not idx)
        0.0
        (let* ((after (substring txt (+ idx 11) (string-length txt)))
               (v (%lua-parse-float-prefix after)))
          (if v (inexact v) 0.0)))))

(define (lua-perf-parse-all-modules path)
  (let ((lines (bench-str-split-lines (bench-read-file-string path))))
    (let loop ((xs lines) (cur-dt #f) (rev-times '()))
      (if (null? xs)
          (let ((times (reverse rev-times)))
            (if (or (null? times) (null? (cdr times)))
                '()
                (let shift ((cur times) (acc '()))
                  (if (null? (cdr cur))
                      (reverse acc)
                      (let ((mod-name (car (car cur)))
                            (next-dt (cdr (car (cdr cur)))))
                        (shift (cdr cur) (cons (cons mod-name next-dt) acc)))))))
          (let* ((ln (car xs))
                 (dt-next
                  (let ((t-idx (%lua-find-substr-idx ln "time:" 0)))
                    (if (not t-idx)
                        cur-dt
                        (let ((p-idx (%lua-find-substr-idx ln "(+" t-idx)))
                          (if (not p-idx)
                              cur-dt
                              (let ((v (%lua-parse-float-prefix
                                         (substring ln (+ p-idx 2) (string-length ln)))))
                                (if v (inexact v) cur-dt)))))))
                 (f-idx (%lua-find-substr-idx ln "***** FILE '" 0)))
            (if (and f-idx dt-next)
                (let* ((name-start (+ f-idx 12))
                       (end-idx (%lua-find-substr-idx ln "'*****" name-start)))
                  (if end-idx
                      (let ((fname (substring ln name-start end-idx)))
                        (loop (cdr xs) #f (cons (cons fname dt-next) rev-times)))
                      (loop (cdr xs) dt-next rev-times)))
                (loop (cdr xs) dt-next rev-times)))))))

(define (lua-perf-parse-bench path)
  (let loop ((lines (bench-str-split-lines (bench-read-file-string path))) (acc '()))
    (if (null? lines)
        (reverse acc)
        (let* ((t (bench-str-trim (car lines)))
               (parts (bench-str-split-char t #\|)))
          (if (and (= (length parts) 4)
                   (string=? (list-ref parts 0) "BENCH"))
              (let ((k (list-ref parts 1))
                    (v (or (string->number (list-ref parts 2)) 0.0))
                    (chk (list-ref parts 3)))
                (loop (cdr lines) (cons (list k (inexact v) chk) acc)))
              (loop (cdr lines) acc))))))

(define (%lua-ratio-str u g)
  (if (<= g 0.0)
      "N/A"
      (string-append (bench-format-fixed (/ (inexact u) (inexact g)) 2) "x")))

(define (%lua-round3 v)
  (/ (inexact (exact (round (* (inexact v) 1000.0)))) 1000.0))

(define (lua-perf-generate-report gcc-bin proteus-bin all-g all-u bench-g bench-u big-g big-u out-md out-json)
  (bench-validate-repo-output-path out-md)
  (bench-validate-repo-output-path out-json)
  (let* ((sg (lua-perf-get-sizes gcc-bin))
         (su (lua-perf-get-sizes proteus-bin))
         (all-tot-g (lua-perf-parse-all-total all-g))
         (all-tot-u (lua-perf-parse-all-total all-u))
         (mods-g (lua-perf-parse-all-modules all-g))
         (mods-u (lua-perf-parse-all-modules all-u))
         (bg (lua-perf-parse-bench bench-g))
         (bu (lua-perf-parse-bench bench-u))
         (gf (cdr (assoc 'file_bytes sg)))
         (uf (cdr (assoc 'file_bytes su)))
         (gt (cdr (assoc 'text_bytes sg)))
         (ut (cdr (assoc 'text_bytes su)))
         (gd (cdr (assoc 'data_bytes sg)))
         (ud (cdr (assoc 'data_bytes su)))
         (gb (cdr (assoc 'bss_bytes sg)))
         (ub (cdr (assoc 'bss_bytes su)))
         (md-lines
          (list
            "# Lua 5.4.7 Performance & Binary Size Comparison: `lua_gcc` (GCC -O2) vs `lua_proteus` (Proteus -O2)\n"
            "## 1. Binary & ELF Section Size Comparison\n"
            "| Metric | `lua_gcc` (GCC 13.3 -O2) | `lua_proteus` (Proteus -O2) | Ratio (`Proteus / GCC`) |"
            "| :--- | ---: | ---: | ---: |"
            (string-append "| **Total ELF File Size** | " (bench-format-int-commas gf) " B | "
                           (bench-format-int-commas uf) " B | **" (%lua-ratio-str uf gf) "** |")
            (string-append "| **`.text` (Machine Code)** | " (bench-format-int-commas gt) " B | "
                           (bench-format-int-commas ut) " B | **" (%lua-ratio-str ut gt) "** |")
            (string-append "| **`.data` (Initialized Data)** | " (bench-format-int-commas gd) " B | "
                           (bench-format-int-commas ud) " B | **" (%lua-ratio-str ud gd) "** |")
            (string-append "| **`.bss` (Zero-Init Data)** | " (bench-format-int-commas gb) " B | "
                           (bench-format-int-commas ub) " B | **" (%lua-ratio-str ub gb) "** |")
            ""
            "## 2. Official Test Suite (`all.lua` & `big.lua`) Execution Time Comparison\n"
            "| Suite / Workload | `lua_gcc` (s) | `lua_proteus` (s) | Ratio (`Proteus / GCC`) | Status |"
            "| :--- | ---: | ---: | ---: | :---: |"
            (string-append "| **Official `all.lua` (`_U=true`, 26 modules)** | "
                           (bench-format-fixed all-tot-g 3) " s | "
                           (bench-format-fixed all-tot-u 3) " s | **"
                           (%lua-ratio-str all-tot-u all-tot-g) "** | PASS (`final OK !!!`) |")))
         (big-lines
          (if (and (not (string=? big-g "N/A")) (not (string=? big-u "N/A")))
              (let ((fg (inexact (or (string->number big-g) 0.0)))
                    (fu (inexact (or (string->number big-u) 0.0))))
                (list (string-append "| **Heavy `big.lua` (Non-Soft Large Table/Coroutine)** | "
                                     (bench-format-fixed fg 3) " s | "
                                     (bench-format-fixed fu 3) " s | **"
                                     (%lua-ratio-str fu fg) "** | PASS |")))
              '()))
         (tracked-mods '("calls.lua" "locals.lua" "cstack.lua" "db.lua" "constructs.lua" "math.lua" "sort.lua" "nextvar.lua" "errors.lua"))
         (mod-lines
          (let loop ((ms tracked-mods) (rev '()))
            (if (null? ms)
                (reverse rev)
                (let* ((m (car ms))
                       (pg (assoc m mods-g))
                       (pu (assoc m mods-u)))
                  (if (and pg pu)
                      (loop (cdr ms)
                            (cons (string-append "| `all.lua` module: `" m "` | "
                                                 (bench-format-fixed (cdr pg) 4) " s | "
                                                 (bench-format-fixed (cdr pu) 4) " s | "
                                                 (%lua-ratio-str (cdr pu) (cdr pg)) " | PASS |")
                                  rev))
                      (loop (cdr ms) rev))))))
         (bench-header
          (list ""
                "## 3. Deterministic VM Micro-Benchmark Comparison (`os.clock()`)\n"
                "| Benchmark Workload | `lua_gcc` (s) | `lua_proteus` (s) | Ratio (`Proteus / GCC`) | Checksum Parity |"
                "| :--- | ---: | ---: | ---: | :---: |"))
         (bench-keys '("vm_arith_loop" "fib_recursion" "table_hash_array" "string_pattern_pack" "coroutine_gc_churn")))
    (let loop ((ks bench-keys) (rev-bmd '()) (rev-bjson '()))
      (if (null? ks)
          (let* ((all-md-lines (append md-lines big-lines mod-lines bench-header (reverse rev-bmd)))
                 (report-text (string-append (bench-str-join all-md-lines "\n") "\n"))
                 (all-ratio (if (> all-tot-g 0.0) (%lua-round3 (/ all-tot-u all-tot-g)) 'null))
                 (big-json
                  (list (cons 'gcc (if (string=? big-g "N/A") 'null (inexact (or (string->number big-g) 0.0))))
                        (cons 'proteus (if (string=? big-u "N/A") 'null (inexact (or (string->number big-u) 0.0))))))
                 (json-obj
                  (list (cons 'sizes (list (cons 'gcc sg) (cons 'proteus su)))
                        (cons 'all_lua_sec (list (cons 'gcc all-tot-g) (cons 'proteus all-tot-u) (cons 'ratio all-ratio)))
                        (cons 'big_lua_sec big-json)
                        (cons 'module_sec (list (cons 'gcc mods-g) (cons 'proteus mods-u)))
                        (cons 'microbenchmarks (reverse rev-bjson)))))
            (bench-write-file-string out-md report-text)
            (bench-write-json-file out-json json-obj)
            (display (string-append "\n" report-text))
            report-text)
          (let* ((k (car ks))
                 (eg (assoc k bg))
                 (eu (assoc k bu)))
            (if (or (not eg) (not eu))
                (error "Missing Lua benchmark workload key" k))
            (let ((tg (list-ref eg 1))
                  (cg (list-ref eg 2))
                  (tu (list-ref eu 1))
                  (cu (list-ref eu 2)))
              (if (not (string=? cg cu))
                  (error "Lua microbenchmark checksum mismatch" (list k cg cu)))
              (let* ((ratio-val (if (> tg 0.0) (%lua-round3 (/ tu tg)) 'null))
                    (row-line (string-append "| **`" k "`** | "
                                             (bench-format-fixed tg 4) " s | "
                                             (bench-format-fixed tu 4) " s | **"
                                             (%lua-ratio-str tu tg) "** | Exact Match (`" cu "`) |"))
                    (j-entry (cons k (list (cons 'gcc_sec tg)
                                           (cons 'proteus_sec tu)
                                           (cons 'ratio ratio-val)
                                           (cons 'checksum cu)))))
                (loop (cdr ks)
                      (cons row-line rev-bmd)
                      (cons j-entry rev-bjson)))))))))

(unless (equal? (get-environment-variable "PROTEUS_LIBRARY_ONLY") "1")
  (let ((args (command-line)))
    (if (not (= (length args) 11))
        (begin
          (display "Usage: report_lua_perf.scm <gcc-bin> <proteus-bin> <all-g> <all-u> <bench-g> <bench-u> <big-g> <big-u> <out-md> <out-json>\n")
          (exit 2)))
    (apply lua-perf-generate-report (cdr args))))
