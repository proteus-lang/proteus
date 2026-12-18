;;; =======================================================================
;;; Proteus Shared Benchmark, Profiler & Differential Test Common Library
;;; (benchmarks/bench_common.scm)
;;; Conforms to Issue #1111, Issue #1108, and DSN-33 Architecture.
;;; Provides O(N) bytevector/string utilities, CWE-22/73 path validation,
;;; Mytkowicz 4 KiB stack alignment env padding, statistics, Linux perf
;;; & GC stats parsers, ELF size/SHA-256 helpers, and pretty JSON I/O.
;;; Must conform strictly to lint_sexpr self-hosting subset rules.
;;; =======================================================================

(import (scheme base)
        (scheme file)
        (scheme write)
        (scheme process-context)
        (scheme inexact)
        (scheme json)
        (srfi 19)
        (proteus process))

(define *bench-default-timeout-ms* 60000)
(define *bench-lua-timeout-ms* 300000)
(define *bench-max-file-bytes* 67108864)   ; 64 MiB (CWE-400)
(define *bench-max-output-bytes* 16777216) ; 16 MiB (CWE-400)
(define *bench-read-chunk-size* 65536)

;;; -----------------------------------------------------------------------
;;; §1. O(N) Bytevector & String Utilities
;;; -----------------------------------------------------------------------

(define (bench-bv-slice->string bv start end)
  (let* ((len (- end start))
         (out (make-bytevector (if (> len 0) len 0) 0)))
    (if (> len 0)
        (bytevector-copy! out 0 bv start end))
    (utf8->string out)))

(define (%bench-concat-bv-chunks rev-chunks total)
  (let ((out (make-bytevector total 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (clen (bytevector-length c)))
            (if (> clen 0)
                (bytevector-copy! out off c 0 clen))
            (loop (cdr xs) (+ off clen)))))))

(define (bench-str-has-nul? s)
  (if (not (string? s))
      #t
      (let* ((bv (string->utf8 s))
             (n (bytevector-length bv)))
        (let loop ((i 0))
          (cond
            ((>= i n) #f)
            ((= (bytevector-u8-ref bv i) 0) #t)
            (else (loop (+ i 1))))))))

(define (bench-read-file-bv path)
  (if (or (not (string? path)) (= (string-length path) 0) (bench-str-has-nul? path))
      (error "bench-read-file-bv: invalid path" path))
  (let ((p (open-binary-input-file path)))
    (guard (ex
            (else
             (guard (ex2 (else #f)) (close-port p))
             (raise ex)))
      (let loop ((rev-chunks '()) (total 0))
        (let ((chunk (read-bytevector *bench-read-chunk-size* p)))
          (if (eof-object? chunk)
              (begin
                (close-port p)
                (%bench-concat-bv-chunks rev-chunks total))
              (let ((next-total (+ total (bytevector-length chunk))))
                (if (> next-total *bench-max-file-bytes*)
                    (begin
                      (close-port p)
                      (error "bench-read-file-bv: file exceeds 64 MiB safety limit (CWE-400)" path))
                    (loop (cons chunk rev-chunks) next-total)))))))))

(define (bench-read-file-string path)
  (utf8->string (bench-read-file-bv path)))

(define (%bench-parent-dir path)
  (let ((n (string-length path)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) #f)
        ((char=? (string-ref path i) #\/)
         (if (= i 0) "/" (substring path 0 i)))
        (else (loop (- i 1)))))))

(define (bench-ensure-parent-dir path)
  (let ((pdir (%bench-parent-dir path)))
    (if (and pdir (> (string-length pdir) 0) (not (string=? pdir "/")))
        (create-directory-parents pdir))))

(define (bench-write-file-string path content)
  (if (or (not (string? path)) (= (string-length path) 0) (bench-str-has-nul? path))
      (error "bench-write-file-string: invalid path" path))
  (bench-ensure-parent-dir path)
  (if (file-exists? path)
      (delete-file path))
  (let ((p (open-output-file path)))
    (guard (ex
            (else
             (guard (ex2 (else #f)) (close-output-port p))
             (raise ex)))
      (display content p)
      (close-output-port p))))

(define (bench-write-file-bv path bv)
  (if (or (not (string? path)) (= (string-length path) 0) (bench-str-has-nul? path))
      (error "bench-write-file-bv: invalid path" path))
  (bench-ensure-parent-dir path)
  (if (file-exists? path)
      (delete-file path))
  (let ((p (open-binary-output-file path)))
    (guard (ex
            (else
             (guard (ex2 (else #f)) (close-port p))
             (raise ex)))
      (write-bytevector bv p)
      (close-port p))))

(define (%bench-ascii-ws-byte? b)
  (or (= b 32) (= b 9) (= b 13) (= b 10)))

(define (bench-str-trim s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop-l ((l 0))
      (if (and (< l n) (%bench-ascii-ws-byte? (bytevector-u8-ref bv l)))
          (loop-l (+ l 1))
          (let loop-r ((r n))
            (if (and (> r l) (%bench-ascii-ws-byte? (bytevector-u8-ref bv (- r 1))))
                (loop-r (- r 1))
                (bench-bv-slice->string bv l r)))))))

(define (bench-str-split-lines s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0) (start 0) (rev '()))
      (if (>= i n)
          (let ((tail (bench-bv-slice->string bv start n)))
            (if (= start n)
                (reverse rev)
                (reverse (cons tail rev))))
          (let ((b (bytevector-u8-ref bv i)))
            (if (= b 10)
                (let ((end (if (and (> i start) (= (bytevector-u8-ref bv (- i 1)) 13))
                               (- i 1)
                               i)))
                  (loop (+ i 1) (+ i 1) (cons (bench-bv-slice->string bv start end) rev)))
                (loop (+ i 1) start rev)))))))

(define (bench-str-split-ws s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0) (rev '()))
      (let skip ((k i))
        (if (and (< k n) (%bench-ascii-ws-byte? (bytevector-u8-ref bv k)))
            (skip (+ k 1))
            (if (>= k n)
                (reverse rev)
                (let scan ((m k))
                  (if (and (< m n) (not (%bench-ascii-ws-byte? (bytevector-u8-ref bv m))))
                      (scan (+ m 1))
                      (loop m (cons (bench-bv-slice->string bv k m) rev))))))))))

(define (bench-str-split-char s ch)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv))
         (sep (char->integer ch)))
    (let loop ((i 0) (start 0) (rev '()))
      (if (>= i n)
          (reverse (cons (bench-bv-slice->string bv start n) rev))
          (if (= (bytevector-u8-ref bv i) sep)
              (loop (+ i 1) (+ i 1) (cons (bench-bv-slice->string bv start i) rev))
              (loop (+ i 1) start rev))))))

(define (bench-str-contains? hay needle)
  (let* ((hb (string->utf8 hay))
         (nb (string->utf8 needle))
         (hn (bytevector-length hb))
         (nn (bytevector-length nb)))
    (cond
      ((= nn 0) #t)
      ((< hn nn) #f)
      (else
       (let ((limit (- hn nn))
             (first (bytevector-u8-ref nb 0)))
         (let loop ((i 0))
           (if (> i limit)
               #f
               (if (= (bytevector-u8-ref hb i) first)
                   (let match ((j 1))
                     (cond
                       ((>= j nn) #t)
                       ((= (bytevector-u8-ref hb (+ i j))
                           (bytevector-u8-ref nb j))
                        (match (+ j 1)))
                       (else (loop (+ i 1)))))
                   (loop (+ i 1))))))))))

(define (bench-str-starts-with? s prefix)
  (let* ((sb (string->utf8 s))
         (pb (string->utf8 prefix))
         (sn (bytevector-length sb))
         (pn (bytevector-length pb)))
    (and (>= sn pn)
         (let loop ((i 0))
           (cond
             ((>= i pn) #t)
             ((= (bytevector-u8-ref sb i) (bytevector-u8-ref pb i))
              (loop (+ i 1)))
             (else #f))))))

(define (bench-str-ends-with? s suffix)
  (let* ((sb (string->utf8 s))
         (xb (string->utf8 suffix))
         (sn (bytevector-length sb))
         (xn (bytevector-length xb)))
    (and (>= sn xn)
         (let ((off (- sn xn)))
           (let loop ((i 0))
             (cond
               ((>= i xn) #t)
               ((= (bytevector-u8-ref sb (+ off i)) (bytevector-u8-ref xb i))
                (loop (+ i 1)))
               (else #f)))))))

(define (bench-str-replace s old new)
  (let* ((sb (string->utf8 s))
         (ob (string->utf8 old))
         (sn (bytevector-length sb))
         (on (bytevector-length ob)))
    (if (= on 0)
        s
        (let loop ((i 0) (start 0) (rev '()))
          (if (> (+ i on) sn)
              (let ((tail (bench-bv-slice->string sb start sn)))
                (apply string-append (reverse (cons tail rev))))
              (let match ((j 0))
                (cond
                  ((>= j on)
                   (let ((seg (bench-bv-slice->string sb start i)))
                     (loop (+ i on) (+ i on) (cons new (cons seg rev)))))
                  ((= (bytevector-u8-ref sb (+ i j)) (bytevector-u8-ref ob j))
                   (match (+ j 1)))
                  (else (loop (+ i 1) start rev)))))))))

(define (bench-str-join xs sep)
  (if (null? xs)
      ""
      (let loop ((rest (cdr xs)) (rev (list (car xs))))
        (if (null? rest)
            (apply string-append (reverse rev))
            (loop (cdr rest) (cons (car rest) (cons sep rev)))))))

(define (bench-repeat-char ch n)
  (if (<= n 0)
      ""
      (utf8->string (make-bytevector n (char->integer ch)))))

(define (bench-pad-right s width)
  (let ((len (string-length s)))
    (if (>= len width)
        s
        (string-append s (bench-repeat-char #\space (- width len))))))

(define (bench-pad-left s width)
  (let ((len (string-length s)))
    (if (>= len width)
        s
        (string-append (bench-repeat-char #\space (- width len)) s))))

(define (bench-truncate s max-len)
  (if (<= (string-length s) max-len)
      s
      (substring s 0 max-len)))

(define (bench-safe-div num den default-val)
  (if (or (not (number? den)) (<= den 0))
      default-val
      (/ (inexact num) (inexact den))))

(define (bench-format-fixed num decimals)
  (if (or (not (number? num)) (not (real? num)) (not (finite? num)))
      "N/A"
      (let* ((neg? (< num 0))
             (abs-val (if neg? (- 0 (inexact num)) (inexact num)))
             (scale (expt 10 decimals))
             (scaled (exact (round (* abs-val scale))))
             (whole (quotient scaled scale))
             (frac (modulo scaled scale))
             (sign-str (if (and neg? (> scaled 0)) "-" "")))
        (if (= decimals 0)
            (string-append sign-str (number->string whole))
            (let* ((fraw (number->string frac))
                   (flen (string-length fraw))
                   (fpad (if (< flen decimals)
                             (string-append (bench-repeat-char #\0 (- decimals flen)) fraw)
                             fraw)))
              (string-append sign-str (number->string whole) "." fpad))))))

(define (bench-format-signed-fixed num decimals)
  (if (or (not (number? num)) (not (real? num)) (not (finite? num)))
      "N/A"
      (let ((s (bench-format-fixed num decimals)))
        (if (and (> (string-length s) 0) (char=? (string-ref s 0) #\-))
            s
            (string-append "+" s)))))

(define (bench-format-int-commas n)
  (let* ((en (exact (round n)))
         (neg? (< en 0))
         (abs-n (if neg? (- 0 en) en))
         (raw (number->string abs-n))
         (len (string-length raw)))
    (let loop ((i (- len 1)) (cnt 0) (rev '()))
      (if (< i 0)
          (let ((body (list->string rev)))
            (if neg? (string-append "-" body) body))
          (let ((ch (string-ref raw i)))
            (if (and (> cnt 0) (= (modulo cnt 3) 0))
                (loop (- i 1) (+ cnt 1) (cons ch (cons #\, rev)))
                (loop (- i 1) (+ cnt 1) (cons ch rev))))))))

;;; -----------------------------------------------------------------------
;;; §2. CWE-22 / CWE-73 Path Security & CLI Validation
;;; -----------------------------------------------------------------------

(define (bench-path-has-dotdot-or-ctrl? path)
  (if (or (not (string? path)) (= (string-length path) 0))
      #t
      (let* ((bv (string->utf8 path))
             (n (bytevector-length bv)))
        (let chk-ctrl ((i 0))
          (if (< i n)
              (if (< (bytevector-u8-ref bv i) 32)
                  #t
                  (chk-ctrl (+ i 1)))
              (let ((slen (string-length path)))
                (let seg-loop ((k 0))
                  (if (>= k slen)
                      #f
                      (let ((slash
                             (let find-slash ((j k))
                               (cond
                                 ((>= j slen) j)
                                 ((or (char=? (string-ref path j) #\/)
                                      (char=? (string-ref path j) #\\)) j)
                                 (else (find-slash (+ j 1)))))))
                        (let ((seg (substring path k slash)))
                          (if (string=? seg "..")
                              #t
                              (seg-loop (+ slash 1)))))))))))))

(define (bench-strip-trailing-slashes path)
  (let ((n (string-length path)))
    (if (<= n 1)
        path
        (let loop ((e n))
          (if (and (> e 1) (char=? (string-ref path (- e 1)) #\/))
              (loop (- e 1))
              (if (= e n) path (substring path 0 e)))))))

(define (bench-get-repo-root)
  (let ((r (get-environment-variable "PROTEUS_ROOT_DIR")))
    (if (and r (> (string-length r) 0))
        (bench-strip-trailing-slashes r)
        (let ((pwd (get-environment-variable "PWD")))
          (if (and pwd (> (string-length pwd) 0))
              (bench-strip-trailing-slashes pwd)
              ".")))))

(define (bench-validate-repo-output-path path-str)
  (if (bench-path-has-dotdot-or-ctrl? path-str)
      (error "Security Alert: Unsafe output path rejected (CWE-22/73)" path-str))
  (let* ((root (bench-get-repo-root))
         (root-prefix (if (string=? root "/") "/" (string-append root "/"))))
    (if (char=? (string-ref path-str 0) #\/)
        (if (or (string=? path-str root)
                (bench-str-starts-with? path-str root-prefix))
            path-str
            (error "Security Alert: Output path traverses outside repository root (CWE-22)" path-str))
        (if (string=? root ".")
            path-str
            (string-append root-prefix path-str)))))

(define (bench-relative-to-repo path)
  (let* ((root (bench-get-repo-root))
         (root-prefix (if (string=? root "/") "/" (string-append root "/"))))
    (if (bench-str-starts-with? path root-prefix)
        (substring path (string-length root-prefix) (string-length path))
        path)))

(define (bench-parse-bounded-int s flag min-val max-val)
  (let ((n (string->number s)))
    (if (and n (integer? n) (exact? n) (>= n min-val) (<= n max-val))
        n
        (error (string-append "Invalid integer for " flag) s))))

(define (bench-parse-pos-real s flag)
  (let ((n (string->number s)))
    (if (and n (number? n) (real? n) (finite? n) (> n 0))
        (inexact n)
        (error (string-append "Invalid positive number for " flag) s))))

;;; -----------------------------------------------------------------------
;;; §3. Toolchain, OS Metadata & Timestamps
;;; -----------------------------------------------------------------------

(define (bench-which cmd)
  (if (or (not (string? cmd)) (= (string-length cmd) 0) (bench-str-has-nul? cmd))
      #f
      (if (bench-str-contains? cmd "/")
          (if (file-regular? cmd) cmd #f)
          (let ((path-env (or (get-environment-variable "PATH") "")))
            (let loop ((dirs (bench-str-split-char path-env #\:)))
              (if (null? dirs)
                  #f
                  (let* ((d (car dirs))
                         (cand (if (or (= (string-length d) 0) (string=? d "."))
                                   cmd
                                   (if (bench-str-ends-with? d "/")
                                       (string-append d cmd)
                                       (string-append d "/" cmd)))))
                    (if (file-regular? cand)
                        cand
                        (loop (cdr dirs))))))))))

(define (bench-find-aot-compiler override)
  (if (and override (> (string-length override) 0))
      (if (file-regular? override)
          override
          (error "AOT compiler binary not found" override))
      (let ((env-c (get-environment-variable "PROTEUS_COMPILER")))
        (cond
          ((and env-c (> (string-length env-c) 0) (file-regular? env-c)) env-c)
          ((file-regular? "bin/proteus-boot") "bin/proteus-boot")
          ((file-regular? "build/proteus-modular") "build/proteus-modular")
          ((file-regular? "build/scheme-stage2") "build/scheme-stage2")
          (else #f)))))

(define (bench-utc-iso8601)
  (date->string (current-date 0) "~Y-~m-~dT~H:~M:~SZ"))

(define (bench-timestamp-compact)
  (date->string (current-date 0) "~Y~m~d_~H~M~S"))

(define (bench-timestamp-human)
  (date->string (current-date 0) "~Y-~m-~d ~H:~M:~S"))

(define (%bench-cmd-stdout-trim argv default-val)
  (guard (ex (else default-val))
    (let ((r (process-run argv (list (cons 'timeout-ms 5000)))))
      (if (= (process-result-exit-code r) 0)
          (let ((out (bench-str-trim (process-result-stdout r))))
            (if (> (string-length out) 0) out default-val))
          default-val))))

(define (bench-read-cpu-model)
  (if (not (file-regular? "/proc/cpuinfo"))
      "Unknown CPU"
      (guard (ex (else "Unknown CPU"))
        (let loop ((lines (bench-str-split-lines (bench-read-file-string "/proc/cpuinfo"))))
          (if (null? lines)
              "Unknown CPU"
              (let ((ln (car lines)))
                (if (bench-str-starts-with? ln "model name")
                    (let ((parts (bench-str-split-char ln #\:)))
                      (if (pair? (cdr parts))
                          (bench-str-trim (bench-str-join (cdr parts) ":"))
                          "Unknown CPU"))
                    (loop (cdr lines)))))))))

(define (bench-read-mem-total)
  (if (not (file-regular? "/proc/meminfo"))
      "Unknown RAM"
      (guard (ex (else "Unknown RAM"))
        (let loop ((lines (bench-str-split-lines (bench-read-file-string "/proc/meminfo"))))
          (if (null? lines)
              "Unknown RAM"
              (let ((ln (car lines)))
                (if (bench-str-starts-with? ln "MemTotal:")
                    (let ((parts (bench-str-split-char ln #\:)))
                      (if (pair? (cdr parts))
                          (bench-str-trim (bench-str-join (cdr parts) ":"))
                          "Unknown RAM"))
                    (loop (cdr lines)))))))))

(define (bench-system-specs)
  (let* ((os (%bench-cmd-stdout-trim (list "uname" "-s") "Linux"))
         (arch (%bench-cmd-stdout-trim (list "uname" "-m") "x86_64"))
         (kernel (%bench-cmd-stdout-trim (list "uname" "-r") "unknown"))
         (nproc-s (%bench-cmd-stdout-trim (list "nproc") "1"))
         (nproc-n (or (string->number nproc-s) 1))
         (gcc-ver (%bench-cmd-stdout-trim (list "gcc" "-dumpversion") "unknown")))
    (list (cons 'os os)
          (cons 'arch arch)
          (cons 'kernel kernel)
          (cons 'platform (string-append os "-" kernel "-" arch))
          (cons 'cpu_count nproc-n)
          (cons 'cpu_model (bench-read-cpu-model))
          (cons 'mem_total (bench-read-mem-total))
          (cons 'gcc gcc-ver))))

;;; -----------------------------------------------------------------------
;;; §4. Mytkowicz 4 KiB Stack Alignment Environment Padding
;;; -----------------------------------------------------------------------

(define (bench-make-padded-env extra-alist target-bytes)
  (let* ((base (get-environment-variables))
         (filtered
          (let loop ((xs base) (acc '()))
            (if (null? xs)
                acc
                (let ((e (car xs)))
                  (if (or (string=? (car e) "BENCHMARK_ENV_PAD")
                          (assoc (car e) extra-alist))
                      (loop (cdr xs) acc)
                      (loop (cdr xs) (cons e acc)))))))
         (cur-bytes
          (let sum-loop ((xs (append filtered extra-alist)) (acc 0))
            (if (null? xs)
                acc
                (let* ((e (car xs))
                       (eb (+ (+ (bytevector-length (string->utf8 (car e)))
                                 (bytevector-length (string->utf8 (cdr e))))
                              2)))
                  (sum-loop (cdr xs) (+ acc eb))))))
         (prefix-len 19) ; "BENCHMARK_ENV_PAD=" (18) + NUL (1)
         (used (+ cur-bytes prefix-len))
         (target (if (< used target-bytes)
                     target-bytes
                     (* (+ (quotient (+ used 4095) 4096)) 4096)))
         (pad-len (if (> target used) (- target used) 0))
         (pad-val (utf8->string (make-bytevector pad-len 88))))
    (cons (cons "BENCHMARK_ENV_PAD" pad-val) extra-alist)))

;;; -----------------------------------------------------------------------
;;; §5. Statistical Summary Functions
;;; -----------------------------------------------------------------------

(define (%bench-merge-nums a b)
  (cond
    ((null? a) b)
    ((null? b) a)
    ((< (car a) (car b))
     (cons (car a) (%bench-merge-nums (cdr a) b)))
    (else
     (cons (car b) (%bench-merge-nums a (cdr b))))))

(define (bench-sort-numbers xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let split ((slow xs) (fast (cdr xs)) (left '()))
        (if (or (null? fast) (null? (cdr fast)))
            (let ((l (reverse (cons (car slow) left)))
                  (r (cdr slow)))
              (%bench-merge-nums (bench-sort-numbers l)
                                 (bench-sort-numbers r)))
            (split (cdr slow) (cddr fast) (cons (car slow) left))))))

(define (bench-mean xs)
  (if (null? xs)
      0.0
      (let loop ((cur xs) (acc 0.0) (cnt 0))
        (if (null? cur)
            (/ acc (inexact cnt))
            (loop (cdr cur) (+ acc (inexact (car cur))) (+ cnt 1))))))

(define (bench-median xs)
  (if (null? xs)
      0.0
      (let* ((sorted (bench-sort-numbers xs))
             (n (length sorted))
             (mid (quotient n 2)))
        (if (= (modulo n 2) 1)
            (inexact (list-ref sorted mid))
            (/ (+ (inexact (list-ref sorted (- mid 1)))
                  (inexact (list-ref sorted mid)))
               2.0)))))

(define (bench-min xs)
  (if (null? xs)
      0.0
      (let loop ((cur (cdr xs)) (m (inexact (car xs))))
        (if (null? cur)
            m
            (let ((v (inexact (car cur))))
              (loop (cdr cur) (if (< v m) v m)))))))

(define (bench-max xs)
  (if (null? xs)
      0.0
      (let loop ((cur (cdr xs)) (m (inexact (car xs))))
        (if (null? cur)
            m
            (let ((v (inexact (car cur))))
              (loop (cdr cur) (if (> v m) v m)))))))

(define (bench-stdev xs)
  (let ((n (length xs)))
    (if (<= n 1)
        0.0
        (let ((mu (bench-mean xs)))
          (let loop ((cur xs) (ss 0.0))
            (if (null? cur)
                (sqrt (/ ss (inexact (- n 1))))
                (let ((d (- (inexact (car cur)) mu)))
                  (loop (cdr cur) (+ ss (* d d))))))))))

;;; -----------------------------------------------------------------------
;;; §6. Output, ELF, perf stat, GC Stats & Compilation Helpers
;;; -----------------------------------------------------------------------

(define (bench-extract-result text)
  (let ((lines
         (let loop ((xs (bench-str-split-lines text)) (rev '()))
           (if (null? xs)
               (reverse rev)
               (let ((t (bench-str-trim (car xs))))
                 (if (> (string-length t) 0)
                     (loop (cdr xs) (cons t rev))
                     (loop (cdr xs) rev)))))))
    (let find-res ((xs lines))
      (cond
        ((null? xs)
         (if (null? lines) "" (car (reverse lines))))
        ((bench-str-starts-with? (car xs) "=> Result:")
         (bench-str-trim (substring (car xs) 10 (string-length (car xs)))))
        (else (find-res (cdr xs)))))))

(define (bench-parse-size-output text)
  (let ((lines (bench-str-split-lines text)))
    (if (and (pair? lines) (pair? (cdr lines)))
        (let ((parts (bench-str-split-ws (cadr lines))))
          (if (>= (length parts) 3)
              (list (or (string->number (list-ref parts 0)) 0)
                    (or (string->number (list-ref parts 1)) 0)
                    (or (string->number (list-ref parts 2)) 0))
              (list 0 0 0)))
        (list 0 0 0))))

(define (bench-binary-metrics bin-path)
  (let* ((fsize (file-size bin-path))
         (r (process-run (list "size" bin-path) (list (cons 'timeout-ms 10000))))
         (segs (if (= (process-result-exit-code r) 0)
                   (bench-parse-size-output (process-result-stdout r))
                   (list 0 0 0))))
    (list (cons 'file_size fsize)
          (cons 'text (list-ref segs 0))
          (cons 'data (list-ref segs 1))
          (cons 'bss (list-ref segs 2)))))

(define (bench-parse-perf-csv stderr-text)
  (let ((events '()))
    (let loop ((lines (bench-str-split-lines stderr-text)) (ev '()))
      (if (null? lines)
          (if (null? ev)
              #f
              (let* ((cycles (let ((p (assoc "cycles" ev))) (if p (cdr p) 0)))
                     (insns (let ((p (assoc "instructions" ev))) (if p (cdr p) 0)))
                     (branches (let ((p (assoc "branches" ev))) (if p (cdr p) 0)))
                     (br-miss (let ((p (assoc "branch-misses" ev))) (if p (cdr p) 0)))
                     (cref (let ((p (assoc "cache-references" ev))) (if p (cdr p) 0)))
                     (cmiss (let ((p (assoc "cache-misses" ev))) (if p (cdr p) 0)))
                     (pfault (let ((p (assoc "page-faults" ev))) (if p (cdr p) #f)))
                     (ipc (bench-safe-div insns cycles 0.0))
                     (br-pct (* (bench-safe-div br-miss branches 0.0) 100.0))
                     (c-pct (* (bench-safe-div cmiss cref 0.0) 100.0)))
                (list (cons 'cycles cycles)
                      (cons 'instructions insns)
                      (cons 'branches branches)
                      (cons 'branch_misses br-miss)
                      (cons 'cache_references cref)
                      (cons 'cache_misses cmiss)
                      (cons 'page_faults (or pfault 'null))
                      (cons 'ipc ipc)
                      (cons 'branch_miss_pct br-pct)
                      (cons 'cache_miss_pct c-pct))))
          (let* ((parts (bench-str-split-char (car lines) #\,)))
            (if (>= (length parts) 3)
                (let* ((val-s (bench-str-trim (list-ref parts 0)))
                       (ev-name (bench-str-trim (list-ref parts 2)))
                       (num (string->number val-s)))
                  (if (and num (real? num) (finite? num))
                      (loop (cdr lines) (cons (cons ev-name (exact (round num))) ev))
                      (loop (cdr lines) ev)))
                (loop (cdr lines) ev)))))))

(define (bench-run-with-perf argv env-alist timeout-ms)
  (if (not (bench-which "perf"))
      #f
      (guard (ex (else #f))
        (let* ((perf-argv (append (list "perf" "stat" "-x,"
                                        "-e" "cycles,instructions,branches,branch-misses,cache-references,cache-misses,page-faults"
                                        "--")
                                  argv))
               (r (process-run perf-argv
                               (list (cons 'env env-alist)
                                     (cons 'timeout-ms timeout-ms)))))
          (if (or (process-result-timed-out? r) (= (process-result-exit-code r) 127))
              #f
              (bench-parse-perf-csv (process-result-stderr r)))))))

(define (bench-parse-gc-stats stderr-text)
  (let loop ((lines (bench-str-split-lines stderr-text)))
    (if (null? lines)
        #f
        (let ((ln (car lines)))
          (if (bench-str-contains? ln "[PROTEUS GC STATS]")
              (let* ((clean (bench-str-trim (bench-str-replace ln "[PROTEUS GC STATS]" "")))
                     (parts (bench-str-split-char clean #\,)))
                (let ploop ((ps parts) (acc '()))
                  (if (null? ps)
                      (reverse acc)
                      (let ((kv (bench-str-split-char (bench-str-trim (car ps)) #\:)))
                        (if (>= (length kv) 2)
                            (let ((k (string->symbol (bench-str-ascii-downcase (bench-str-trim (car kv)))))
                                  (v (bench-str-trim (bench-str-join (cdr kv) ":"))))
                              (ploop (cdr ps) (cons (cons k v) acc)))
                            (ploop (cdr ps) acc))))))
              (loop (cdr lines)))))))

(define (bench-str-ascii-downcase s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv))
         (out (make-bytevector n 0)))
    (let loop ((i 0))
      (if (>= i n)
          (utf8->string out)
          (let ((b (bytevector-u8-ref bv i)))
            (bytevector-u8-set! out i (if (and (>= b 65) (<= b 90)) (+ b 32) b))
            (loop (+ i 1)))))))

(define (bench-sha256-file path)
  (let ((r (process-run (list "sha256sum" path) (list (cons 'timeout-ms 15000)))))
    (if (not (= (process-result-exit-code r) 0))
        (error "sha256sum failed" (list path (process-result-stderr r)))
        (let ((toks (bench-str-split-ws (process-result-stdout r))))
          (if (pair? toks)
              (car toks)
              (error "sha256sum produced empty output" path))))))

(define (bench-run-checked argv opts who)
  (let ((r (process-run argv opts)))
    (if (or (process-result-timed-out? r) (not (= (process-result-exit-code r) 0)))
        (error (string-append who " failed")
               (list (process-result-exit-code r)
                     (process-result-timed-out? r)
                     (process-result-stderr r)))
        r)))

(define (bench-compile-scheme-aot compiler-path src-text s-path o-path exe-path env-alist gc-sections? timeout-ms)
  (let* ((comp-env (append env-alist (list (cons "PROTEUS_GC_PROFILE" "compiler")
                                           (cons "PROTEUS_QUIET" "1"))))
         (r (bench-run-checked (list compiler-path)
                               (list (cons 'stdin src-text)
                                     (cons 'env comp-env)
                                     (cons 'timeout-ms timeout-ms))
                               "AOT compiler")))
    (bench-write-file-string s-path (process-result-stdout r))
    (bench-run-checked (list "as" "--64" s-path "-o" o-path)
                       (list (cons 'timeout-ms timeout-ms))
                       "GNU as")
    (let ((ld-argv (if gc-sections?
                       (list "ld" "-m" "elf_x86_64" "-static" "--gc-sections" o-path "-o" exe-path)
                       (list "ld" "-m" "elf_x86_64" "-static" o-path "-o" exe-path))))
      (bench-run-checked ld-argv (list (cons 'timeout-ms timeout-ms)) "GNU ld"))))

;;; -----------------------------------------------------------------------
;;; §7. Pretty JSON Serializer (Compatible with (scheme json))
;;; -----------------------------------------------------------------------

(define (%bench-write-json-string s port)
  (write-char #\" port)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (< i n)
          (let* ((ch (string-ref s i))
                 (code (char->integer ch)))
            (cond
              ((char=? ch #\") (display "\\\"" port))
              ((char=? ch #\\) (display "\\\\" port))
              ((char=? ch #\newline) (display "\\n" port))
              ((char=? ch #\return) (display "\\r" port))
              ((char=? ch #\tab) (display "\\t" port))
              ((< code 32)
               (let* ((hex "0123456789abcdef")
                      (hi (quotient code 16))
                      (lo (modulo code 16)))
                 (display "\\u00" port)
                 (write-char (string-ref hex hi) port)
                 (write-char (string-ref hex lo) port)))
              (else (write-char ch port)))
            (loop (+ i 1))))))
  (write-char #\" port))

(define (%bench-write-indent n port)
  (let loop ((i 0))
    (if (< i n)
        (begin
          (display "  " port)
          (loop (+ i 1))))))

(define (%bench-write-json-val val port depth)
  (cond
    ((eq? val 'null)
     (display "null" port))
    ((eq? val #t)
     (display "true" port))
    ((eq? val #f)
     (display "false" port))
    ((number? val)
     (cond
       ((not (finite? val)) (display "null" port))
       ((and (exact? val) (integer? val))
        (display (number->string val) port))
       (else
        (display (number->string (inexact val)) port))))
    ((string? val)
     (%bench-write-json-string val port))
    ((symbol? val)
     (%bench-write-json-string (symbol->string val) port))
    ((vector? val)
     (let ((len (vector-length val)))
       (if (= len 0)
           (display "[]" port)
           (begin
             (display "[\n" port)
             (let loop ((i 0))
               (if (< i len)
                   (begin
                     (%bench-write-indent (+ depth 1) port)
                     (%bench-write-json-val (vector-ref val i) port (+ depth 1))
                     (if (< (+ i 1) len)
                         (display ",\n" port)
                         (newline port))
                     (loop (+ i 1)))))
             (%bench-write-indent depth port)
             (write-char #\] port)))))
    ((null? val)
     (display "{}" port))
    ((pair? val)
     (display "{\n" port)
     (let loop ((xs val))
       (if (pair? xs)
           (let* ((entry (car xs))
                  (k (car entry))
                  (v (cdr entry))
                  (kstr (if (symbol? k) (symbol->string k) k)))
             (%bench-write-indent (+ depth 1) port)
             (%bench-write-json-string kstr port)
             (display ": " port)
             (%bench-write-json-val v port (+ depth 1))
             (if (pair? (cdr xs))
                 (display ",\n" port)
                 (newline port))
             (loop (cdr xs)))))
     (%bench-write-indent depth port)
     (write-char #\} port))
    (else
     (error "bench-json-write-pretty: unsupported JSON value" val))))

(define (bench-json->pretty-string obj)
  (let ((p (open-output-string)))
    (%bench-write-json-val obj p 0)
    (newline p)
    (get-output-string p)))

(define (bench-write-json-file path obj)
  (bench-write-file-string path (bench-json->pretty-string obj)))
