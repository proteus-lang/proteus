;;; =======================================================================
;;; Multi-Engine R7RS Conformance Runner Core
;;; (tests/r7rs/run_r7rs_jit_cng_core.scm)
;;; Conforms to Issue #1110 and DSN-33 Architecture Specification.
;;; O(N) bytevector S-expression splitter, CWE-674 depth bounds,
;;; CWE-400 file size cap, test rewriting, result classification, and
;;; CLI/formatting helpers. Conforms strictly to lint_sexpr rules.
;;; =======================================================================

(define *r7rs-runner-max-file-bytes* 67108864) ; 64 MiB
(define *r7rs-runner-max-depth* 1024)         ; CWE-674 nesting limit
(define *r7rs-runner-read-chunk* 65536)

;;; -----------------------------------------------------------------------
;;; §1. SExprItem Record & Bytevector String Helpers
;;; -----------------------------------------------------------------------

(define (make-sexpr-item start-line raw head section)
  (vector 'sexpr-item start-line raw head section))

(define (sexpr-item-start-line it) (vector-ref it 1))
(define (sexpr-item-raw it)        (vector-ref it 2))
(define (sexpr-item-head it)       (vector-ref it 3))
(define (sexpr-item-section it)    (vector-ref it 4))

(define (%r7rs-bv-slice->string bv start end)
  (let* ((len (- end start))
         (out (make-bytevector len 0)))
    (if (> len 0)
        (bytevector-copy! out 0 bv start end))
    (utf8->string out)))

(define (%r7rs-ascii-ws-byte? b)
  (or (= b 32) (= b 9) (= b 13) (= b 10)))

(define (%r7rs-datum-delim-byte? b)
  ;; " \t\r\n();\""
  (or (= b 32) (= b 9) (= b 13) (= b 10)
      (= b 40) (= b 41) (= b 59) (= b 34)))

(define (%r7rs-char-delim-byte? b)
  ;; " \t\r\n();\"|"
  (or (%r7rs-datum-delim-byte? b) (= b 124)))

(define (%r7rs-trim-bv bv)
  (let ((n (bytevector-length bv)))
    (let loop-l ((s 0))
      (if (and (< s n) (%r7rs-ascii-ws-byte? (bytevector-u8-ref bv s)))
          (loop-l (+ s 1))
          (let loop-r ((e n))
            (if (and (> e s) (%r7rs-ascii-ws-byte? (bytevector-u8-ref bv (- e 1))))
                (loop-r (- e 1))
                (%r7rs-bv-slice->string bv s e)))))))

(define (%r7rs-trim-string s)
  (%r7rs-trim-bv (string->utf8 s)))

(define (%r7rs-bv-starts-with-at? bv idx prefix-bv)
  (let ((n (bytevector-length bv))
        (pn (bytevector-length prefix-bv)))
    (if (> (+ idx pn) n)
        #f
        (let loop ((j 0))
          (cond
            ((>= j pn) #t)
            ((= (bytevector-u8-ref bv (+ idx j))
                (bytevector-u8-ref prefix-bv j))
             (loop (+ j 1)))
            (else #f))))))

(define *r7rs-bv-block-open*  (string->utf8 "#|"))
(define *r7rs-bv-block-close* (string->utf8 "|#"))
(define *r7rs-bv-datum-comm*  (string->utf8 "#;"))
(define *r7rs-bv-char-lit*    (string->utf8 "#\\"))
(define *r7rs-bv-vec-open*    (string->utf8 "#("))
(define *r7rs-bv-u8-open*     (string->utf8 "#u8("))

(define (%r7rs-string-contains? hay needle)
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

(define (%r7rs-string-has-nul? s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((= (bytevector-u8-ref bv i) 0) #t)
        (else (loop (+ i 1)))))))

(define (%r7rs-concat-bv-chunks rev-chunks total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (clen (bytevector-length c)))
            (bytevector-copy! out off c 0 clen)
            (loop (cdr xs) (+ off clen)))))))

(define (r7rs-read-file-bv path)
  (if (or (not (string? path)) (= (string-length path) 0) (%r7rs-string-has-nul? path))
      (error "r7rs-read-file-bv: invalid file path" path))
  (let ((p (open-binary-input-file path)))
    (guard (ex
            (else
             (guard (ex2 (else #f)) (close-port p))
             (raise ex)))
      (let loop ((rev-chunks '()) (total 0))
        (let ((chunk (read-bytevector *r7rs-runner-read-chunk* p)))
          (if (eof-object? chunk)
              (begin
                (close-port p)
                (%r7rs-concat-bv-chunks rev-chunks total))
              (let ((next-total (+ total (bytevector-length chunk))))
                (if (> next-total *r7rs-runner-max-file-bytes*)
                    (begin
                      (close-port p)
                      (error "r7rs-read-file-bv: file exceeds 64 MiB limit (CWE-400)" path))
                    (loop (cons chunk rev-chunks) next-total)))))))))

;;; -----------------------------------------------------------------------
;;; §2. O(N) Bytevector S-Expression Datum Scanner (CWE-674 Bounded)
;;; -----------------------------------------------------------------------

(define (%r7rs-skip-line-comment bv idx n)
  (let loop ((i idx))
    (if (or (>= i n) (= (bytevector-u8-ref bv i) 10))
        i
        (loop (+ i 1)))))

(define (%r7rs-skip-block-comment bv idx ln n)
  (let loop ((i (+ idx 2)) (cur-ln ln) (bdepth 1))
    (if (or (>= i n) (<= bdepth 0))
        (cons i cur-ln)
        (cond
          ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-block-open*)
           (if (> (+ bdepth 1) *r7rs-runner-max-depth*)
               (error "r7rs-runner: block comment nesting exceeded (CWE-674)" bdepth))
           (loop (+ i 2) cur-ln (+ bdepth 1)))
          ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-block-close*)
           (loop (+ i 2) cur-ln (- bdepth 1)))
          (else
           (let ((next-ln (if (= (bytevector-u8-ref bv i) 10) (+ cur-ln 1) cur-ln)))
             (loop (+ i 1) next-ln bdepth)))))))

(define (%r7rs-skip-ws-and-comments bv idx ln depth)
  (if (> depth *r7rs-runner-max-depth*)
      (error "r7rs-runner: max comment/datum recursion depth exceeded (CWE-674)" depth))
  (let ((n (bytevector-length bv)))
    (let loop ((i idx) (cur-ln ln))
      (if (>= i n)
          (cons i cur-ln)
          (let ((c (bytevector-u8-ref bv i)))
            (cond
              ((%r7rs-ascii-ws-byte? c)
               (loop (+ i 1) (if (= c 10) (+ cur-ln 1) cur-ln)))
              ((= c 59) ; #\;
               (loop (%r7rs-skip-line-comment bv i n) cur-ln))
              ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-block-open*)
               (let ((res (%r7rs-skip-block-comment bv i cur-ln n)))
                 (loop (car res) (cdr res))))
              ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-datum-comm*)
               (let* ((r1 (%r7rs-skip-ws-and-comments bv (+ i 2) cur-ln (+ depth 1)))
                      (r2 (%r7rs-read-one-datum-span bv (car r1) (cdr r1) (+ depth 1))))
                 (loop (car r2) (cdr r2))))
              (else
               (cons i cur-ln))))))))

(define (%r7rs-scan-delimited bv idx ln delim-byte n)
  (let loop ((i (+ idx 1)) (cur-ln ln))
    (if (>= i n)
        (cons i cur-ln)
        (let ((ch (bytevector-u8-ref bv i)))
          (cond
            ((= ch 92) ; #\\
             (let* ((next-i (+ i 2))
                    (clamped (if (> next-i n) n next-i))
                    (next-ln (if (and (< (+ i 1) n)
                                      (= (bytevector-u8-ref bv (+ i 1)) 10))
                                 (+ cur-ln 1)
                                 cur-ln)))
               (loop clamped next-ln)))
            ((= ch delim-byte)
             (cons (+ i 1) cur-ln))
            (else
             (loop (+ i 1) (if (= ch 10) (+ cur-ln 1) cur-ln))))))))

(define (%r7rs-scan-char-literal bv idx ln n)
  (let ((i (+ idx 2)))
    (if (>= i n)
        (cons i ln)
        (let* ((cur-ln (if (= (bytevector-u8-ref bv i) 10) (+ ln 1) ln))
               (j (+ i 1)))
          (let loop ((k j))
            (if (and (< k n) (not (%r7rs-char-delim-byte? (bytevector-u8-ref bv k))))
                (loop (+ k 1))
                (cons k cur-ln)))))))

(define (%r7rs-scan-list-span bv idx ln n depth)
  (let loop ((i (+ idx 1)) (cur-ln ln) (pdepth 1))
    (if (or (>= i n) (<= pdepth 0))
        (cons i cur-ln)
        (let* ((r1 (%r7rs-skip-ws-and-comments bv i cur-ln (+ depth 1)))
               (ni (car r1))
               (nln (cdr r1)))
          (if (>= ni n)
              (cons ni nln)
              (let ((ch (bytevector-u8-ref bv ni)))
                (cond
                  ((= ch 40) ; #\(
                   (let ((next-pd (+ pdepth 1)))
                     (if (> (+ depth next-pd) *r7rs-runner-max-depth*)
                         (error "r7rs-runner: max list nesting depth exceeded (CWE-674)" (+ depth next-pd)))
                     (loop (+ ni 1) nln next-pd)))
                  ((= ch 41) ; #\)
                   (loop (+ ni 1) nln (- pdepth 1)))
                  ((or (= ch 34) (= ch 124) (%r7rs-bv-starts-with-at? bv ni *r7rs-bv-char-lit*))
                   (let ((r2 (%r7rs-read-one-datum-span bv ni nln (+ depth pdepth))))
                     (loop (car r2) (cdr r2) pdepth)))
                  (else
                   (loop (+ ni 1) (if (= ch 10) (+ nln 1) nln) pdepth)))))))))

(define (%r7rs-read-one-datum-span bv idx ln depth)
  (if (> depth *r7rs-runner-max-depth*)
      (error "r7rs-runner: max datum recursion depth exceeded (CWE-674)" depth))
  (let* ((n (bytevector-length bv))
         (r1 (%r7rs-skip-ws-and-comments bv idx ln (+ depth 1)))
         (i (car r1))
         (cur-ln (cdr r1)))
    (if (>= i n)
        (cons i cur-ln)
        (let ((c (bytevector-u8-ref bv i)))
          (cond
            ((or (= c 39) (= c 96) (= c 44)) ; ' ` ,
             (let ((ni (if (and (= c 44) (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 64))
                           (+ i 2)
                           (+ i 1))))
               (%r7rs-read-one-datum-span bv ni cur-ln (+ depth 1))))
            ((= c 34) ; #\"
             (%r7rs-scan-delimited bv i cur-ln 34 n))
            ((= c 124) ; #\|
             (%r7rs-scan-delimited bv i cur-ln 124 n))
            ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-char-lit*)
             (%r7rs-scan-char-literal bv i cur-ln n))
            ((= c 40) ; #\(
             (%r7rs-scan-list-span bv i cur-ln n depth))
            ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-vec-open*)
             (%r7rs-read-one-datum-span bv (+ i 1) cur-ln (+ depth 1)))
            ((%r7rs-bv-starts-with-at? bv i *r7rs-bv-u8-open*)
             (%r7rs-read-one-datum-span bv (+ i 3) cur-ln (+ depth 1)))
            (else
             (let loop ((k i))
               (if (and (< k n) (not (%r7rs-datum-delim-byte? (bytevector-u8-ref bv k))))
                   (loop (+ k 1))
                   (cons k cur-ln)))))))))

;;; -----------------------------------------------------------------------
;;; §3. Top-Level Form Extraction & Test Rewriting
;;; -----------------------------------------------------------------------

(define (split-list-elements raw-list)
  (let* ((trimmed (%r7rs-trim-string raw-list))
         (tbv (string->utf8 trimmed))
         (tn (bytevector-length tbv)))
    (if (not (and (>= tn 2)
                  (= (bytevector-u8-ref tbv 0) 40)
                  (= (bytevector-u8-ref tbv (- tn 1)) 41)))
        '()
        (let* ((inner-len (- tn 2))
               (inner-bv (make-bytevector inner-len 0)))
          (if (> inner-len 0)
              (bytevector-copy! inner-bv 0 tbv 1 (- tn 1)))
          (let loop ((idx 0) (ln 1) (rev-elems '()))
            (let* ((r1 (%r7rs-skip-ws-and-comments inner-bv idx ln 0))
                   (start (car r1))
                   (sln (cdr r1)))
              (if (>= start inner-len)
                  (reverse rev-elems)
                  (let* ((r2 (%r7rs-read-one-datum-span inner-bv start sln 0))
                         (end (car r2))
                         (eln (cdr r2))
                         (part (%r7rs-trim-string (%r7rs-bv-slice->string inner-bv start end))))
                    (if (> (string-length part) 0)
                        (loop end eln (cons part rev-elems))
                        (loop end eln rev-elems))))))))))

(define (%r7rs-extract-quoted-section raw)
  (let ((n (string-length raw)))
    (let find-q1 ((i 0))
      (cond
        ((>= i n) #f)
        ((char=? (string-ref raw i) #\")
         (let find-q2 ((j (+ i 1)))
           (cond
             ((>= j n) #f)
             ((char=? (string-ref raw j) #\")
              (if (> j i) (substring raw (+ i 1) j) #f))
             (else (find-q2 (+ j 1))))))
        (else (find-q1 (+ i 1)))))))

(define (extract-top-level-forms src-bv)
  (let ((n (bytevector-length src-bv)))
    (let loop ((i 0) (ln 1) (sec-stack (list "R7RS")) (rev-items '()))
      (let* ((r1 (%r7rs-skip-ws-and-comments src-bv i ln 0))
             (start-i (car r1))
             (start-line (cdr r1)))
        (if (>= start-i n)
            (reverse rev-items)
            (let* ((r2 (%r7rs-read-one-datum-span src-bv start-i start-line 0))
                   (end-i (car r2))
                   (end-ln (cdr r2))
                   (raw (%r7rs-trim-string (%r7rs-bv-slice->string src-bv start-i end-i))))
              (if (= (string-length raw) 0)
                  (loop end-i end-ln sec-stack rev-items)
                  (let* ((head
                          (if (char=? (string-ref raw 0) #\()
                              (let ((elems (split-list-elements raw)))
                                (if (pair? elems) (car elems) ""))
                              ""))
                         (next-stack
                          (cond
                            ((string=? head "test-begin")
                             (let ((sec (%r7rs-extract-quoted-section raw)))
                               (if sec (cons sec sec-stack) sec-stack)))
                            ((string=? head "test-end")
                             (if (pair? (cdr sec-stack)) (cdr sec-stack) sec-stack))
                            (else sec-stack)))
                         (item (make-sexpr-item start-line raw head (car next-stack))))
                    (loop end-i end-ln next-stack (cons item rev-items))))))))))

(define (is-bare-symbol? expr)
  (let* ((s (%r7rs-trim-string expr))
         (n (string-length s)))
    (if (= n 0)
        #f
        (let ((c0 (string-ref s 0)))
          (cond
            ((or (char=? c0 #\() (char=? c0 #\') (char=? c0 #\`)
                 (char=? c0 #\") (char=? c0 #\#))
             #f)
            ((or (and (char>=? c0 #\0) (char<=? c0 #\9))
                 (char=? c0 #\+) (char=? c0 #\-))
             #f)
            (else
             (let loop ((i 0))
               (if (>= i n)
                   #t
                   (let ((ch (string-ref s i)))
                     (if (or (char=? ch #\space) (char=? ch #\tab)
                             (char=? ch #\return) (char=? ch #\newline))
                         #f
                         (loop (+ i 1))))))))))))

(define (rewrite-test-item item prev-expr)
  (let ((head (sexpr-item-head item))
        (raw (sexpr-item-raw item)))
    (cond
      ((string=? head "test")
       (let* ((elems (split-list-elements raw))
              (len (length elems)))
         (cond
           ((= len 3)
            (let* ((expected (list-ref elems 1))
                   (expr (list-ref elems 2))
                   (core (string-append "(if (equal? " expr " " expected ") 'PASS 'FAIL)")))
              (if (and prev-expr (is-bare-symbol? expr))
                  (string-append "(begin " prev-expr " " core ")")
                  core)))
           ((>= len 4)
            (let* ((expected (list-ref elems 2))
                   (expr (list-ref elems 3))
                   (core (string-append "(if (equal? " expr " " expected ") 'PASS 'FAIL)")))
              (if (and prev-expr (is-bare-symbol? expr))
                  (string-append "(begin " prev-expr " " core ")")
                  core)))
           (else #f))))
      ((string=? head "test-assert")
       (let* ((elems (split-list-elements raw))
              (len (length elems)))
         (cond
           ((= len 2)
            (string-append "(if " (list-ref elems 1) " 'PASS 'FAIL)"))
           ((>= len 3)
            (string-append "(if " (list-ref elems 2) " 'PASS 'FAIL)"))
           (else #f))))
      (else #f))))

(define (count-rewritable-tests items)
  (let loop ((xs items) (cnt 0))
    (if (null? xs)
        cnt
        (if (rewrite-test-item (car xs) #f)
            (loop (cdr xs) (+ cnt 1))
            (loop (cdr xs) cnt)))))

;;; -----------------------------------------------------------------------
;;; §4. Result Classification, CLI Parsing & Formatting Helpers
;;; -----------------------------------------------------------------------

(define (%r7rs-split-lines-trimmed s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0) (start 0) (rev '()))
      (if (>= i n)
          (let ((tail (%r7rs-trim-string (%r7rs-bv-slice->string bv start n))))
            (reverse (if (> (string-length tail) 0) (cons tail rev) rev)))
          (if (= (bytevector-u8-ref bv i) 10)
              (let ((line (%r7rs-trim-string (%r7rs-bv-slice->string bv start i))))
                (loop (+ i 1) (+ i 1) (if (> (string-length line) 0) (cons line rev) rev)))
              (loop (+ i 1) start rev))))))

(define (%r7rs-first-error-line text)
  (let ((lines (%r7rs-split-lines-trimmed text)))
    (let loop ((xs lines))
      (cond
        ((null? xs)
         (let ((trimmed (%r7rs-trim-string text)))
           (if (> (string-length trimmed) 120)
               (substring trimmed 0 120)
               trimmed)))
        ((or (%r7rs-string-contains? (car xs) "ERROR")
             (%r7rs-string-contains? (car xs) "error"))
         (car xs))
        (else (loop (cdr xs)))))))

(define (format-ms-tenths-sec ms)
  (let* ((tenths (quotient (+ ms 50) 100))
         (whole (quotient tenths 10))
         (frac (modulo tenths 10)))
    (string-append (number->string whole) "." (number->string frac))))

(define (classify-engine-result exit-code stdout-str stderr-str timed-out? timeout-ms)
  (if timed-out?
      (cons "TIMEOUT" (string-append "exceeded " (format-ms-tenths-sec timeout-ms) "s"))
      (let ((combined (string-append stdout-str "\n" stderr-str)))
        (if (or (not (= exit-code 0))
                (%r7rs-string-contains? combined "*** ERROR")
                (%r7rs-string-contains? combined "%case-a-error")
                (%r7rs-string-contains? combined "ERROR:"))
            (cons "ERROR" (%r7rs-first-error-line combined))
            (let* ((lines (%r7rs-split-lines-trimmed stdout-str))
                   (res (if (null? lines) "" (car (reverse lines)))))
              (cond
                ((or (string=? res "PASS") (string=? res "#t"))
                 (cons "PASS" ""))
                ((or (string=? res "FAIL") (string=? res "#f"))
                 (cons "FAIL" (string-append "returned " res)))
                (else
                 (cons "ERROR" (string-append "unexpected result: '" res "'")))))))))

;; Options vector:
;; #(include-vm? include-no-jit? include-pure-aot? only-pure-aot?
;;   dump-failures? strict? workers help?)
(define (make-runner-opts)
  (vector #f #f #f #f #f #f 4 #f))

(define (runner-opt-include-vm? o)       (vector-ref o 0))
(define (runner-opt-include-no-jit? o)   (vector-ref o 1))
(define (runner-opt-include-pure-aot? o) (vector-ref o 2))
(define (runner-opt-only-pure-aot? o)    (vector-ref o 3))
(define (runner-opt-dump-failures? o)    (vector-ref o 4))
(define (runner-opt-strict? o)           (vector-ref o 5))
(define (runner-opt-workers o)           (vector-ref o 6))
(define (runner-opt-help? o)             (vector-ref o 7))

(define (parse-runner-args args)
  (let ((opts (make-runner-opts)))
    (let loop ((xs args))
      (if (null? xs)
          (cons 'ok opts)
          (let ((a (car xs)))
            (cond
              ((or (string=? a "--help") (string=? a "-h"))
               (vector-set! opts 7 #t)
               (cons 'ok opts))
              ((string=? a "--include-vm")
               (vector-set! opts 0 #t)
               (loop (cdr xs)))
              ((string=? a "--include-no-jit")
               (vector-set! opts 1 #t)
               (loop (cdr xs)))
              ((string=? a "--include-pure-aot")
               (vector-set! opts 2 #t)
               (loop (cdr xs)))
              ((string=? a "--only-pure-aot")
               (vector-set! opts 3 #t)
               (loop (cdr xs)))
              ((string=? a "--dump-failures")
               (vector-set! opts 4 #t)
               (loop (cdr xs)))
              ((string=? a "--strict")
               (vector-set! opts 5 #t)
               (loop (cdr xs)))
              ((string=? a "--workers")
               (if (null? (cdr xs))
                   (cons 'err "missing argument for --workers")
                   (let ((n (string->number (cadr xs))))
                     (if (and n (integer? n) (exact? n) (>= n 1) (<= n 64))
                         (begin
                           (vector-set! opts 6 n)
                           (loop (cddr xs)))
                         (cons 'err (string-append "invalid --workers (must be 1..64): " (cadr xs)))))))
              (else
               (cons 'err (string-append "unknown argument: " a)))))))))

(define (r7rs-repeat-char ch n)
  (if (<= n 0)
      ""
      (utf8->string (make-bytevector n (char->integer ch)))))

(define (r7rs-pad-right s width)
  (let ((len (string-length s)))
    (if (>= len width)
        s
        (string-append s (r7rs-repeat-char #\space (- width len))))))

(define (r7rs-pad-left s width)
  (let ((len (string-length s)))
    (if (>= len width)
        s
        (string-append (r7rs-repeat-char #\space (- width len)) s))))

(define (r7rs-truncate-str s max-len)
  (if (<= (string-length s) max-len)
      s
      (substring s 0 max-len)))

(define (r7rs-format-ns-sec2 ns)
  (let* ((cs (quotient (+ ns 5000000) 10000000))
         (whole (quotient cs 100))
         (frac (modulo cs 100))
         (frac-str (if (< frac 10)
                       (string-append "0" (number->string frac))
                       (number->string frac))))
    (string-append (number->string whole) "." frac-str)))

(define (r7rs-one-line-snippet s max-len)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv))
         (out (make-bytevector n 0)))
    (let loop ((i 0))
      (if (>= i n)
          (let ((flat (%r7rs-trim-string (utf8->string out))))
            (r7rs-truncate-str flat max-len))
          (let ((b (bytevector-u8-ref bv i)))
            (bytevector-u8-set! out i (if (or (= b 10) (= b 13)) 32 b))
            (loop (+ i 1)))))))
