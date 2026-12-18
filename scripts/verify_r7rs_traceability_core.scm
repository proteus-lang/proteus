;;; =======================================================================
;;; R7RS Specification Traceability & Diagnostic Tag Verifier Core
;;; (scripts/verify_r7rs_traceability_core.scm)
;;; Conforms to Issue #1110, Issue #1094, and DSN-33 Architecture.
;;; Zero-dependency R7RS / Proteus Scheme implementation using O(N)
;;; bytevector scanning, CWE-22 path validation, CWE-59 symlink-safe
;;; traversal, CWE-400 file size caps, and CWE-1333 ReDoS-free matching.
;;; Must conform strictly to Proteus self-hosting AOT subset rules.
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file)
   (use scheme.write)
   (use scheme.process-context)
   (use file.util))
  (else
   (import (scheme base)
           (scheme file)
           (scheme write)
           (scheme process-context)
           (proteus process))))

;;; -----------------------------------------------------------------------
;;; §1. Constants & Limits (CWE-400 / CWE-59)
;;; -----------------------------------------------------------------------

(define *trace-max-file-bytes* 67108864) ; 64 MiB per-file safety limit
(define *trace-max-walk-depth* 64)       ; CWE-59/674 directory walk limit
(define *trace-read-chunk-size* 16384)

(define *trace-expected-sld-marker* "Traceability: docs/ref_r7rs_compliance.md")

(define *trace-required-compliance-sections*
  (list
    "## 3. R7RS 仕様トレーサビリティとライブラリメタデータ管理規約"
    "Issue #658"
    "Issue #659"
    "Issue #660"
    "Issue #661"
    "Issue #662"
    "Issue #663"
    "Issue #664"
    "Issue #665"))

(define *trace-banner-line*
  "======================================================================")

;;; -----------------------------------------------------------------------
;;; §2. Path Security, String & Sort Utilities (CWE-22 / CWE-59)
;;; -----------------------------------------------------------------------

(define (%trace-string-has-nul? s)
  (if (not (string? s))
      #t
      (let* ((bv (string->utf8 s))
             (n (bytevector-length bv)))
        (let loop ((i 0))
          (cond
            ((>= i n) #f)
            ((= (bytevector-u8-ref bv i) 0) #t)
            (else (loop (+ i 1))))))))

(define (%trace-path-has-dotdot? path)
  (let ((n (string-length path)))
    (let seg-loop ((i 0))
      (if (>= i n)
          #f
          (let ((slash
                 (let find-slash ((j i))
                   (cond
                     ((>= j n) j)
                     ((or (char=? (string-ref path j) #\/)
                          (char=? (string-ref path j) #\\)) j)
                     (else (find-slash (+ j 1)))))))
            (let ((seg (substring path i slash)))
              (if (string=? seg "..")
                  #t
                  (seg-loop (+ slash 1)))))))))

(define (%trace-invalid-root? root-dir)
  (or (not (string? root-dir))
      (= (string-length root-dir) 0)
      (%trace-string-has-nul? root-dir)
      (%trace-path-has-dotdot? root-dir)))

(define (%trace-strip-trailing-slashes path)
  (let ((n (string-length path)))
    (if (<= n 1)
        path
        (let loop ((end n))
          (if (and (> end 1)
                   (char=? (string-ref path (- end 1)) #\/))
              (loop (- end 1))
              (if (= end n)
                  path
                  (substring path 0 end)))))))

(define (%trace-join-path dir name)
  (let ((clean (%trace-strip-trailing-slashes dir)))
    (if (string=? clean "/")
        (string-append "/" name)
        (string-append clean "/" name))))

(define (%trace-join-root root sub)
  (if (string=? root ".")
      sub
      (%trace-join-path root sub)))

(define (%trace-relative-path root full)
  (if (string=? root ".")
      full
      (let* ((clean (%trace-strip-trailing-slashes root))
             (prefix (if (string=? clean "/") "/" (string-append clean "/")))
             (plen (string-length prefix))
             (flen (string-length full)))
        (if (and (>= flen plen)
                 (string=? (substring full 0 plen) prefix))
            (substring full plen flen)
            full))))

(define (%trace-ends-with? s suffix)
  (let ((slen (string-length s))
        (xlen (string-length suffix)))
    (and (>= slen xlen)
         (string=? (substring s (- slen xlen) slen) suffix))))

(define (%trace-merge-sorted a b)
  (cond
    ((null? a) b)
    ((null? b) a)
    ((string<? (car a) (car b))
     (cons (car a) (%trace-merge-sorted (cdr a) b)))
    (else
     (cons (car b) (%trace-merge-sorted a (cdr b))))))

(define (%trace-sort-strings xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let split ((slow xs) (fast (cdr xs)) (left '()))
        (if (or (null? fast) (null? (cdr fast)))
            (let ((l (reverse (cons (car slow) left)))
                  (r (cdr slow)))
              (%trace-merge-sorted (%trace-sort-strings l)
                                   (%trace-sort-strings r)))
            (split (cdr slow) (cddr fast) (cons (car slow) left))))))

(cond-expand
  (gauche
   (define (%trace-file-directory? path)
     (and (not (%trace-string-has-nul? path))
          (guard (ex (else #f))
            (file-is-directory? path))))

   (define (%trace-file-regular? path)
     (and (not (%trace-string-has-nul? path))
          (guard (ex (else #f))
            (file-is-regular? path))))

   (define (%trace-walk-gauche-rec dir depth max-depth rev-acc)
     (if (> depth max-depth)
         rev-acc
         (let* ((raw-entries (guard (ex (else '())) (sys-readdir dir)))
                (filtered
                 (let loop ((xs raw-entries) (acc '()))
                   (if (null? xs)
                       acc
                       (let ((e (car xs)))
                         (if (or (string=? e ".") (string=? e ".."))
                             (loop (cdr xs) acc)
                             (loop (cdr xs) (cons e acc)))))))
                (sorted (%trace-sort-strings filtered)))
           (let loop ((xs sorted) (acc rev-acc))
             (if (null? xs)
                 acc
                 (let* ((full (%trace-join-path dir (car xs)))
                        (is-sym? (guard (ex (else #t)) (file-is-symlink? full)))
                        (is-dir? (and (not is-sym?)
                                      (guard (ex (else #f)) (file-is-directory? full))))
                        (next-acc (cons full acc)))
                   (if is-dir?
                       (loop (cdr xs)
                             (%trace-walk-gauche-rec full (+ depth 1) max-depth next-acc))
                       (loop (cdr xs) next-acc))))))))

   (define (%trace-directory-walk root-dir max-depth)
     (if (or (%trace-string-has-nul? root-dir)
             (not (%trace-file-directory? root-dir)))
         '()
         (reverse (%trace-walk-gauche-rec root-dir 0 max-depth '())))))
  (else
   (define (%trace-file-directory? path)
     (and (not (%trace-string-has-nul? path))
          (file-directory? path)))

   (define (%trace-file-regular? path)
     (and (not (%trace-string-has-nul? path))
          (file-regular? path)))

   (define (%trace-directory-walk root-dir max-depth)
     (if (or (%trace-string-has-nul? root-dir)
             (not (file-directory? root-dir)))
         '()
         (guard (ex (else '()))
           (directory-walk root-dir max-depth))))))

;;; -----------------------------------------------------------------------
;;; §3. O(N) Bytevector File Reading & Deterministic Pattern Scanners
;;; -----------------------------------------------------------------------

(define (%trace-concat-chunks rev-chunks total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (clen (bytevector-length c)))
            (bytevector-copy! out off c 0 clen)
            (loop (cdr xs) (+ off clen)))))))

(define (%trace-read-file-bv path)
  (if (or (%trace-string-has-nul? path)
          (not (%trace-file-regular? path)))
      #f
      (let ((port (guard (ex (else #f)) (open-binary-input-file path))))
        (if (not port)
            #f
            (guard (ex
                    (else
                     (guard (ex2 (else #f)) (close-port port))
                     #f))
              (let loop ((rev-chunks '()) (total 0))
                (let ((chunk (read-bytevector *trace-read-chunk-size* port)))
                  (if (eof-object? chunk)
                      (begin
                        (close-port port)
                        (%trace-concat-chunks rev-chunks total))
                      (let* ((clen (bytevector-length chunk))
                             (next-total (+ total clen)))
                        (if (> next-total *trace-max-file-bytes*)
                            (begin
                              (close-port port)
                              'too-large)
                            (loop (cons chunk rev-chunks) next-total)))))))))))

(define (%trace-bv-contains? hay-bv needle-str)
  (let* ((needle-bv (string->utf8 needle-str))
         (hn (bytevector-length hay-bv))
         (nn (bytevector-length needle-bv)))
    (cond
      ((= nn 0) #t)
      ((< hn nn) #f)
      (else
       (let ((limit (- hn nn))
             (first (bytevector-u8-ref needle-bv 0)))
         (let loop ((i 0))
           (if (> i limit)
               #f
               (if (= (bytevector-u8-ref hay-bv i) first)
                   (let match ((j 1))
                     (cond
                       ((>= j nn) #t)
                       ((= (bytevector-u8-ref hay-bv (+ i j))
                           (bytevector-u8-ref needle-bv j))
                        (match (+ j 1)))
                       (else (loop (+ i 1)))))
                   (loop (+ i 1))))))))))

;; Matches Python: re.compile(r";;+.*§") (single-line match without DOTALL)
;; UTF-8 encoding of '§' (U+00A7) is #xC2 #xA7.
(define (%trace-bv-has-section-comment? bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (saw-semis? #f) (prev-semi? #f))
      (if (>= i n)
          #f
          (let ((b (bytevector-u8-ref bv i)))
            (cond
              ((= b 10) ; #\newline resets line state
               (loop (+ i 1) #f #f))
              ((and saw-semis?
                    (= b 194)
                    (< (+ i 1) n)
                    (= (bytevector-u8-ref bv (+ i 1)) 167))
               #t)
              ((= b 59) ; #\;
               (loop (+ i 1) (or saw-semis? prev-semi?) #t))
              (else
               (loop (+ i 1) saw-semis? #f))))))))

(define (%trace-ascii-ws? b)
  (or (= b 32) (= b 9) (= b 10) (= b 13) (= b 11) (= b 12)))

;; Matches Python: re.compile(r"\[R7RS\s+§[^\]]+\]").findall(content)
;; Prefix bytes: '[' (91), 'R' (82), '7' (55), 'R' (82), 'S' (83).
;; Followed by 1+ whitespace, UTF-8 '§' (194 167), 1+ non-']' (93), and ']' (93).
(define (%trace-bv-match-r7rs-tag-at bv i n)
  (if (> (+ i 8) n)
      #f
      (if (and (= (bytevector-u8-ref bv i) 91)
               (= (bytevector-u8-ref bv (+ i 1)) 82)
               (= (bytevector-u8-ref bv (+ i 2)) 55)
               (= (bytevector-u8-ref bv (+ i 3)) 82)
               (= (bytevector-u8-ref bv (+ i 4)) 83)
               (%trace-ascii-ws? (bytevector-u8-ref bv (+ i 5))))
          (let skip-ws ((j (+ i 6)))
            (cond
              ((>= j n) #f)
              ((%trace-ascii-ws? (bytevector-u8-ref bv j))
               (skip-ws (+ j 1)))
              ((and (< (+ j 1) n)
                    (= (bytevector-u8-ref bv j) 194)
                    (= (bytevector-u8-ref bv (+ j 1)) 167))
               (let scan-body ((k (+ j 2)) (body-len 0))
                 (if (>= k n)
                     #f
                     (let ((bk (bytevector-u8-ref bv k)))
                       (if (= bk 93) ; #\]
                           (if (> body-len 0) (+ k 1) #f)
                           (scan-body (+ k 1) (+ body-len 1)))))))
              (else #f)))
          #f)))

(define (%trace-bv-count-r7rs-tags bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (cnt 0))
      (if (>= i n)
          cnt
          (let ((next-i (%trace-bv-match-r7rs-tag-at bv i n)))
            (if next-i
                (loop next-i (+ cnt 1))
                (loop (+ i 1) cnt)))))))

;;; -----------------------------------------------------------------------
;;; §4. Traceability Auditing Procedures
;;; -----------------------------------------------------------------------

(define (%trace-collect-files dir suffix max-depth)
  (let* ((entries (%trace-directory-walk dir max-depth))
         (matched
          (let loop ((xs entries) (acc '()))
            (if (null? xs)
                acc
                (let ((p (car xs)))
                  (if (and (%trace-ends-with? p suffix)
                           (%trace-file-regular? p))
                      (loop (cdr xs) (cons p acc))
                      (loop (cdr xs) acc)))))))
    (%trace-sort-strings matched)))

(define (verify-sld-traceability-headers root-dir)
  (if (%trace-invalid-root? root-dir)
      (cons 0 (list "Invalid root path (empty, NUL, or '..' segment)"))
      (let* ((lib-dir (%trace-join-root root-dir "lib"))
             (sld-files (%trace-collect-files lib-dir ".sld" *trace-max-walk-depth*)))
        (if (null? sld-files)
            (cons 0 (list "No .sld library definition files found in lib/"))
            (let loop ((xs sld-files) (cnt 0) (rev-errs '()))
              (if (null? xs)
                  (cons cnt (reverse rev-errs))
                  (let* ((sld (car xs))
                         (bv (%trace-read-file-bv sld))
                         (rel (%trace-relative-path root-dir sld)))
                    (cond
                      ((eq? bv 'too-large)
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": File exceeds 64 MiB safety limit") rev-errs)))
                      ((not bv)
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": Failed to read file") rev-errs)))
                      ((not (%trace-bv-contains? bv *trace-expected-sld-marker*))
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": Missing '" *trace-expected-sld-marker* "' in header")
                                   rev-errs)))
                      (else
                       (loop (cdr xs) (+ cnt 1) rev-errs))))))))))

(define (verify-scm-section-comments root-dir)
  (if (%trace-invalid-root? root-dir)
      (cons 0 (list "Invalid root path (empty, NUL, or '..' segment)"))
      (let* ((lib-core-dir (%trace-join-root root-dir "lib/core"))
             (scm-files (%trace-collect-files lib-core-dir ".scm" 0)))
        (if (null? scm-files)
            (cons 0 (list "No .scm implementation files found in lib/core/"))
            (let loop ((xs scm-files) (cnt 0) (rev-errs '()))
              (if (null? xs)
                  (cons cnt (reverse rev-errs))
                  (let* ((scm (car xs))
                         (bv (%trace-read-file-bv scm))
                         (rel (%trace-relative-path root-dir scm)))
                    (cond
                      ((eq? bv 'too-large)
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": File exceeds 64 MiB safety limit") rev-errs)))
                      ((not bv)
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": Failed to read file") rev-errs)))
                      ((not (%trace-bv-has-section-comment? bv))
                       (loop (cdr xs) (+ cnt 1)
                             (cons (string-append rel ": Missing R7RS section comments (;; §...)")
                                   rev-errs)))
                      (else
                       (loop (cdr xs) (+ cnt 1) rev-errs))))))))))

(define (verify-frontend-diagnostic-tags root-dir)
  (if (%trace-invalid-root? root-dir)
      (list "Invalid root path (empty, NUL, or '..' segment)")
      (let ((pass-rel-paths
             (list "src/frontends/scheme/020_macro_expander.scm"
                   "src/frontends/scheme/030_desugar.scm")))
        (let loop ((xs pass-rel-paths) (rev-errs '()))
          (if (null? xs)
              (reverse rev-errs)
              (let* ((rel (car xs))
                     (full (%trace-join-root root-dir rel)))
                (if (not (file-exists? full))
                    (loop (cdr xs)
                          (cons (string-append "Missing frontend pass: " rel) rev-errs))
                    (let ((bv (%trace-read-file-bv full)))
                      (cond
                        ((eq? bv 'too-large)
                         (loop (cdr xs)
                               (cons (string-append rel ": File exceeds 64 MiB safety limit") rev-errs)))
                        ((not bv)
                         (loop (cdr xs)
                               (cons (string-append rel ": Failed to read file") rev-errs)))
                        (else
                         (let ((cnt (%trace-bv-count-r7rs-tags bv)))
                           (if (< cnt 2)
                               (loop (cdr xs)
                                     (cons (string-append rel
                                                          ": Expected at least 2 [R7RS §...] diagnostic tags, found "
                                                          (number->string cnt))
                                           rev-errs))
                               (loop (cdr xs) rev-errs)))))))))))))

(define (verify-compliance-doc root-dir)
  (if (%trace-invalid-root? root-dir)
      (list "Invalid root path (empty, NUL, or '..' segment)")
      (let* ((rel "docs/ref_r7rs_compliance.md")
             (full (%trace-join-root root-dir rel)))
        (if (not (file-exists? full))
            (list (string-append "Missing compliance doc: " rel))
            (let ((bv (%trace-read-file-bv full)))
              (cond
                ((eq? bv 'too-large)
                 (list (string-append rel ": File exceeds 64 MiB safety limit")))
                ((not bv)
                 (list (string-append rel ": Failed to read file")))
                (else
                 (let loop ((reqs *trace-required-compliance-sections*) (rev-errs '()))
                   (if (null? reqs)
                       (reverse rev-errs)
                       (let ((req (car reqs)))
                         (if (%trace-bv-contains? bv req)
                             (loop (cdr reqs) rev-errs)
                             (loop (cdr reqs)
                                   (cons (string-append "docs/ref_r7rs_compliance.md: Missing required section/reference '"
                                                        req "'")
                                         rev-errs)))))))))))))

;;; -----------------------------------------------------------------------
;;; §5. Audit Runner & Output Formatting
;;; -----------------------------------------------------------------------

(define (%trace-print-line s)
  (display s)
  (newline))

(define (%trace-print-failures errs)
  (let loop ((xs errs))
    (if (pair? xs)
        (begin
          (display "  [FAIL] ")
          (display (car xs))
          (newline)
          (loop (cdr xs))))))

(define (run-r7rs-traceability-audit root-dir)
  (if (%trace-invalid-root? root-dir)
      (begin
        (display "verify_r7rs_traceability: error: invalid root path (empty, NUL, or '..' segment)\n"
                 (current-error-port))
        1)
      (begin
        (%trace-print-line *trace-banner-line*)
        (%trace-print-line " Verifying R7RS Specification Traceability and Diagnostic Tags")
        (%trace-print-line *trace-banner-line*)

        (%trace-print-line "[1/4] Auditing lib/**/*.sld Traceability headers...")
        (let* ((sld-res (verify-sld-traceability-headers root-dir))
               (sld-count (car sld-res))
               (sld-errs (cdr sld-res)))
          (if (pair? sld-errs)
              (%trace-print-failures sld-errs)
              (begin
                (display "  [PASS] All ")
                (display sld-count)
                (display " .sld files contain valid Traceability headers.\n")))

          (%trace-print-line "[2/4] Auditing lib/core/*.scm section comments...")
          (let* ((scm-res (verify-scm-section-comments root-dir))
                 (scm-count (car scm-res))
                 (scm-errs (cdr scm-res)))
            (if (pair? scm-errs)
                (%trace-print-failures scm-errs)
                (begin
                  (display "  [PASS] All ")
                  (display scm-count)
                  (display " .scm files contain R7RS section comments (;; §...).\n")))

            (%trace-print-line "[3/4] Auditing frontend compiler diagnostic tags...")
            (let ((diag-errs (verify-frontend-diagnostic-tags root-dir)))
              (if (pair? diag-errs)
                  (%trace-print-failures diag-errs)
                  (%trace-print-line "  [PASS] Frontend compiler diagnostics contain [R7RS §...] tags."))

              (%trace-print-line "[4/4] Auditing docs/ref_r7rs_compliance.md coverage...")
              (let ((doc-errs (verify-compliance-doc root-dir)))
                (if (pair? doc-errs)
                    (%trace-print-failures doc-errs)
                    (%trace-print-line "  [PASS] docs/ref_r7rs_compliance.md contains §3 and all recent issue references."))

                (%trace-print-line *trace-banner-line*)
                (let ((err-total (+ (+ (length sld-errs) (length scm-errs))
                                    (+ (length diag-errs) (length doc-errs)))))
                  (if (> err-total 0)
                      (begin
                        (display " RESULT: FAILED (")
                        (display err-total)
                        (display " errors detected)\n")
                        (%trace-print-line *trace-banner-line*)
                        1)
                      (begin
                        (%trace-print-line " RESULT: 100% PASS (All Traceability & Diagnostic Criteria Met)")
                        (%trace-print-line *trace-banner-line*)
                        0))))))))))
