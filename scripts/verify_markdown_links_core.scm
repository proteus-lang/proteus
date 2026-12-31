;;; =======================================================================
;;; Proteus Markdown Relative Link & Absolute Path Auditor Core
;;; (scripts/verify_markdown_links_core.scm)
;;; Conforms to Issue #1313, Issue #1413, and AGENTS.md §5.
;;; Enforces MD-ABS-001, MD-CWE-22, MD-LINK-001, MD-CWE-400, CWE-59, and
;;; CWE-1333 (zero backtracking regex; pure O(N) scanning).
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
           (srfi 170)
           (proteus process))))

(define *vml-max-file-bytes* 8388608)  ; 8 MiB per-file safety cap (CWE-400)
(define *vml-max-walk-depth* 64)       ; CWE-59/674 dir traversal cap
(define *vml-read-chunk-size* 65536)
(define *vml-active-root-files* '("README.md" "SECURITY.md"))
(define *vml-active-dirs* '("docs" "benchmarks" ".agents"))
(define *vml-closed-prefix* "docs/issues/closed/")
(define *vml-ignore-marker* "<!-- link-audit-ignore -->")

;;; -----------------------------------------------------------------------
;;; §1. Small String & Path Normalization Helpers (CWE-22 / CWE-59)
;;; -----------------------------------------------------------------------

(define (%vml-ascii-lower b)
  (if (and (>= b 65) (<= b 90)) (+ b 32) b))

(define (%vml-has-prefix? s prefix)
  (let ((sn (string-length s))
        (pn (string-length prefix)))
    (and (>= sn pn)
         (string=? (substring s 0 pn) prefix))))

(define (%vml-has-suffix-ci? s suffix)
  (let* ((sb (string->utf8 s))
         (xb (string->utf8 suffix))
         (sn (bytevector-length sb))
         (xn (bytevector-length xb)))
    (if (< sn xn)
        #f
        (let ((off (- sn xn)))
          (let loop ((i 0))
            (cond
              ((= i xn) #t)
              ((= (%vml-ascii-lower (bytevector-u8-ref sb (+ off i)))
                  (%vml-ascii-lower (bytevector-u8-ref xb i)))
               (loop (+ i 1)))
              (else #f)))))))

(define (%vml-contains-substr-at? bv i n pat-bv)
  (let ((pn (bytevector-length pat-bv)))
    (if (> (+ i pn) n)
        #f
        (let loop ((k 0))
          (cond
            ((= k pn) #t)
            ((= (bytevector-u8-ref bv (+ i k)) (bytevector-u8-ref pat-bv k))
             (loop (+ k 1)))
            (else #f))))))

(define (%vml-find-substr bv start end pat-str)
  (let* ((pbv (string->utf8 pat-str))
         (pn (bytevector-length pbv)))
    (if (= pn 0)
        start
        (let loop ((i start))
          (cond
            ((> (+ i pn) end) -1)
            ((%vml-contains-substr-at? bv i end pbv) i)
            (else (loop (+ i 1))))))))

(define (%vml-string-has-nul? s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((= (bytevector-u8-ref bv i) 0) #t)
        (else (loop (+ i 1)))))))

(define (%vml-split-char s ch)
  (let ((n (string-length s)))
    (let loop ((i 0) (start 0) (acc '()))
      (cond
        ((= i n)
         (reverse (cons (substring s start i) acc)))
        ((char=? (string-ref s i) ch)
         (loop (+ i 1) (+ i 1) (cons (substring s start i) acc)))
        (else (loop (+ i 1) start acc))))))

(define (%vml-join-slash parts)
  (if (null? parts)
      ""
      (let ((p (open-output-string)))
        (display (car parts) p)
        (let loop ((xs (cdr parts)))
          (if (null? xs)
              (get-output-string p)
              (begin
                (write-char #\/ p)
                (display (car xs) p)
                (loop (cdr xs))))))))

(define (%vml-normalize-rel-parts parts)
  ;; Pure lexical path normalization; returns #f if '..' escapes above root.
  (let loop ((xs parts) (stack '()))
    (if (null? xs)
        (reverse stack)
        (let ((seg (car xs)))
          (cond
            ((or (string=? seg "") (string=? seg "."))
             (loop (cdr xs) stack))
            ((string=? seg "..")
             (if (null? stack)
                 #f
                 (loop (cdr xs) (cdr stack))))
            (else
             (loop (cdr xs) (cons seg stack))))))))

(define (%vml-normalize-abs-path p)
  (let ((norm (%vml-normalize-rel-parts (%vml-split-char p #\/))))
    (if (not norm)
        #f
        (if (null? norm)
            "/"
            (string-append "/" (%vml-join-slash norm))))))

(define (%vml-join-path dir name)
  (let ((dn (string-length dir)))
    (cond
      ((= dn 0) name)
      ((char=? (string-ref dir (- dn 1)) #\/) (string-append dir name))
      (else (string-append dir (string-append "/" name))))))

(define (%vml-path-dirname p)
  (let ((n (string-length p)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) ".")
        ((char=? (string-ref p i) #\/)
         (if (= i 0) "/" (substring p 0 i)))
        (else (loop (- i 1)))))))

(define (%vml-abs-path? p)
  (and (> (string-length p) 0) (char=? (string-ref p 0) #\/)))

(define (%vml-resolve-against-root root rel-or-abs)
  (if (%vml-abs-path? rel-or-abs)
      (%vml-normalize-abs-path rel-or-abs)
      (%vml-normalize-abs-path (%vml-join-path root rel-or-abs))))

(define (%vml-relative-to-root abs-path repo-root)
  ;; Returns relative posix string or #f if outside repo-root.
  (let ((rn (string-length repo-root))
        (an (string-length abs-path)))
    (cond
      ((string=? repo-root "/")
       (if (and (> an 0) (char=? (string-ref abs-path 0) #\/))
           (substring abs-path 1 an)
           #f))
      ((string=? abs-path repo-root) "")
      ((and (> an rn)
            (string=? (substring abs-path 0 rn) repo-root)
            (char=? (string-ref abs-path rn) #\/))
       (substring abs-path (+ rn 1) an))
      (else #f))))

(define (%vml-get-cwd)
  (current-directory))

(define (%vml-make-abs path)
  (if (%vml-abs-path? path)
      (%vml-normalize-abs-path path)
      (%vml-normalize-abs-path (%vml-join-path (%vml-get-cwd) path))))

(define (%vml-sort-strings xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let split ((slow xs) (fast xs) (left '()))
        (if (or (null? fast) (null? (cdr fast)))
            (%vml-merge-sorted (%vml-sort-strings left)
                               (%vml-sort-strings slow))
            (split (cdr slow) (cddr fast) (cons (car slow) left))))))

(define (%vml-merge-sorted a b)
  (cond
    ((null? a) b)
    ((null? b) a)
    ((string<? (car a) (car b))
     (cons (car a) (%vml-merge-sorted (cdr a) b)))
    (else
     (cons (car b) (%vml-merge-sorted a (cdr b))))))

;;; -----------------------------------------------------------------------
;;; §2. Platform-Safe Filesystem Wrappers (CWE-59 Symlink Skipping)
;;; -----------------------------------------------------------------------

(cond-expand
  (gauche
   (define (%vml-is-symlink? path)
     (and (not (%vml-string-has-nul? path))
          (guard (ex (else #t)) (file-is-symlink? path))))
   (define (%vml-is-dir? path)
     (and (not (%vml-string-has-nul? path))
          (not (%vml-is-symlink? path))
          (guard (ex (else #f)) (file-is-directory? path))))
   (define (%vml-is-file? path)
     (and (not (%vml-string-has-nul? path))
          (not (%vml-is-symlink? path))
          (guard (ex (else #f)) (file-is-regular? path))))
   (define (%vml-path-exists? path)
     (and (not (%vml-string-has-nul? path))
          (guard (ex (else #f)) (file-exists? path))))
   (define (%vml-list-dir dir)
     (let ((raw (guard (ex (else '())) (sys-readdir dir))))
       (let loop ((xs raw) (acc '()))
         (if (null? xs)
             (%vml-sort-strings acc)
             (let ((e (car xs)))
               (if (or (string=? e ".") (string=? e ".."))
                   (loop (cdr xs) acc)
                   (loop (cdr xs) (cons e acc))))))))
   (define (%vml-git-staged-closed repo-root) '())
   (define (%vml-git-tracked-files repo-root) #f))
  (else
   (define (%vml-is-symlink? path)
     (and (not (%vml-string-has-nul? path))
          (guard (ex (else #t)) (file-symlink? path))))
   (define (%vml-is-dir? path)
     (and (not (%vml-string-has-nul? path))
          (not (%vml-is-symlink? path))
          (guard (ex (else #f)) (file-directory? path))))
   (define (%vml-is-file? path)
     (and (not (%vml-string-has-nul? path))
          (not (%vml-is-symlink? path))
          (guard (ex (else #f)) (file-regular? path))))
   (define (%vml-path-exists? path)
     (and (not (%vml-string-has-nul? path))
          (guard (ex (else #f)) (file-exists? path))))
   (define (%vml-list-dir dir)
     ;; Derive direct children from (directory-walk dir 0) or direct list.
     ;; Fallback: use directory-walk on the subtree directly in %vml-walk-md-files.
     '())
   (define (%vml-git-staged-closed repo-root)
     (let ((res (guard (ex (else #f))
                  (process-capture
                   (list "git" "-C" repo-root "diff" "--cached" "--name-only" "--diff-filter=ACMR")))))
       (if (and res (= (process-result-exit-code res) 0))
           (let ((lines (%vml-split-char (process-result-stdout res) #\newline)))
             (let loop ((xs lines) (acc '()))
               (if (null? xs)
                   (reverse acc)
                   (let* ((raw (car xs))
                          (rel (%vml-trim-ws raw)))
                     (if (and (> (string-length rel) 0)
                              (%vml-has-suffix-ci? rel ".md")
                              (%vml-has-prefix? rel *vml-closed-prefix*))
                         (let ((cand (%vml-join-path repo-root rel)))
                           (if (%vml-is-file? cand)
                               (loop (cdr xs) (cons cand acc))
                               (loop (cdr xs) acc)))
                         (loop (cdr xs) acc))))))
           '())))
   (define (%vml-git-tracked-files repo-root)
     ;; Returns sorted vector of tracked repo-relative paths, #f if non-git dir
     ;; (e.g. `git archive` export without .git), or 'git-error on git failure (CWE-755).
     (if (not (%vml-path-exists? (%vml-join-path repo-root ".git")))
         #f
         (let ((res (guard (ex (else #f))
                      (process-capture
                       (list "git" "-C" repo-root "-c" "core.quotepath=false" "ls-files")))))
           (if (and res (= (process-result-exit-code res) 0))
               (let ((lines (%vml-split-char (process-result-stdout res) #\newline)))
                 (let loop ((xs lines) (acc '()))
                   (if (null? xs)
                       (list->vector (%vml-sort-strings acc))
                       (let ((rel (%vml-trim-ws (car xs))))
                         (if (> (string-length rel) 0)
                             (loop (cdr xs) (cons rel acc))
                             (loop (cdr xs) acc))))))
               'git-error))))))

(define (%vml-trim-ws s)
  (let ((n (string-length s)))
    (let l ((i 0))
      (if (and (< i n)
               (let ((c (string-ref s i)))
                 (or (char=? c #\space) (char=? c #\tab) (char=? c #\return))))
          (l (+ i 1))
          (let r ((j n))
            (if (and (> j i)
                     (let ((c (string-ref s (- j 1))))
                       (or (char=? c #\space) (char=? c #\tab) (char=? c #\return))))
                (r (- j 1))
                (substring s i j)))))))

(define (%vml-walk-md-files-rec-gauche dir repo-root include-closed? depth rev-acc)
  (if (> depth *vml-max-walk-depth*)
      rev-acc
      (let ((entries (%vml-list-dir dir)))
        (let loop ((xs entries) (acc rev-acc))
          (if (null? xs)
              acc
              (let* ((name (car xs))
                     (full (%vml-join-path dir name)))
                (cond
                  ((%vml-is-symlink? full) (loop (cdr xs) acc))
                  ((%vml-is-dir? full)
                   (let ((rel (%vml-relative-to-root full repo-root)))
                     (if (and (not include-closed?)
                              rel
                              (string=? (string-append rel "/") *vml-closed-prefix*))
                         (loop (cdr xs) acc)
                         (loop (cdr xs)
                               (%vml-walk-md-files-rec-gauche full repo-root include-closed? (+ depth 1) acc)))))
                  ((and (%vml-has-suffix-ci? name ".md") (%vml-is-file? full))
                   (loop (cdr xs) (cons full acc)))
                  (else (loop (cdr xs) acc)))))))))

(define (vml-walk-md-files base-path repo-root include-closed?)
  (cond
    ((or (not (%vml-path-exists? base-path)) (%vml-is-symlink? base-path)) '())
    ((%vml-is-file? base-path)
     (if (%vml-has-suffix-ci? base-path ".md") (list base-path) '()))
    ((not (%vml-is-dir? base-path)) '())
    (else
     (cond-expand
       (gauche
        (reverse (%vml-walk-md-files-rec-gauche base-path repo-root include-closed? 0 '())))
       (else
        ;; Proteus (proteus process) directory-walk skips symlinks and caps depth.
        (let ((raw (guard (ex (else '())) (directory-walk base-path *vml-max-walk-depth*))))
          (let loop ((xs (%vml-sort-strings raw)) (acc '()))
            (if (null? xs)
                (reverse acc)
                (let* ((full (car xs))
                       (rel (%vml-relative-to-root full repo-root)))
                  (cond
                    ((not (%vml-has-suffix-ci? full ".md")) (loop (cdr xs) acc))
                    ((and (not include-closed?)
                          rel
                          (%vml-has-prefix? rel *vml-closed-prefix*))
                     (loop (cdr xs) acc))
                    ((%vml-is-symlink? full) (loop (cdr xs) acc))
                    ((%vml-is-file? full) (loop (cdr xs) (cons full acc)))
                    (else (loop (cdr xs) acc))))))))))))

;;; -----------------------------------------------------------------------
;;; §3. Bounded File Read & O(N) Markdown Line Auditor
;;; -----------------------------------------------------------------------

(define (%vml-concat-bv-chunks rev-chunks total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (cn (bytevector-length c)))
            (bytevector-copy! out off c 0 cn)
            (loop (cdr xs) (+ off cn)))))))

(define (%vml-read-file-bounded path)
  (let ((p (open-binary-input-file path)))
    (let loop ((chunks '()) (total 0))
      (let ((chunk (read-bytevector *vml-read-chunk-size* p)))
        (cond
          ((eof-object? chunk)
           (close-input-port p)
           (cons #t (%vml-concat-bv-chunks chunks total)))
          (else
           (let ((nt (+ total (bytevector-length chunk))))
             (if (> nt *vml-max-file-bytes*)
                 (begin
                   (close-input-port p)
                   (cons #f nt))
                 (loop (cons chunk chunks) nt)))))))))

(define (%vml-strip-inline-code line)
  (let ((n (string-length line)))
    (if (not (let has-bt ((i 0))
               (cond ((= i n) #f)
                     ((char=? (string-ref line i) #\`) #t)
                     (else (has-bt (+ i 1))))))
        line
        (let ((p (open-output-string)))
          (let loop ((i 0))
            (if (>= i n)
                (get-output-string p)
                (let ((ch (string-ref line i)))
                  (if (char=? ch #\`)
                      (let find-end ((j (+ i 1)))
                        (cond
                          ((>= j n)
                           ;; unmatched backtick: preserve remainder verbatim
                           (display (substring line i n) p)
                           (get-output-string p))
                          ((char=? (string-ref line j) #\`)
                           (loop (+ j 1)))
                          (else (find-end (+ j 1)))))
                      (begin
                        (write-char ch p)
                        (loop (+ i 1)))))))))))

(define (%vml-find-abs-hit line)
  (let* ((bv (string->utf8 line))
         (n (bytevector-length bv)))
    (cond
      ((>= (%vml-find-substr bv 0 n "/root/") 0) "/root/")
      ((>= (%vml-find-substr bv 0 n "/workspace/") 0) "/workspace/")
      ((>= (%vml-find-substr bv 0 n "file:///") 0) "file:///")
      (else #f))))

(define (%vml-strip-fragment url)
  (let ((n (string-length url)))
    (let loop ((i 0))
      (cond
        ((= i n) url)
        ((char=? (string-ref url i) #\#) (substring url 0 i))
        (else (loop (+ i 1)))))))

(define (%vml-has-open-bracket-before? line close-idx)
  ;; Matches \[[^\]]*\] — ensures '[' precedes ']' with no intervening ']'.
  (let loop ((k (- close-idx 1)))
    (cond
      ((< k 0) #f)
      ((char=? (string-ref line k) #\]) #f)
      ((char=? (string-ref line k) #\[) #t)
      (else (loop (- k 1))))))

(define (%vml-extract-links line)
  ;; Linear O(N) scanner matching: !?\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)
  (let ((n (string-length line)))
    (let loop ((i 0) (acc '()))
      (if (>= (+ i 2) n)
          (reverse acc)
          (if (and (char=? (string-ref line i) #\])
                   (char=? (string-ref line (+ i 1)) #\()
                   (%vml-has-open-bracket-before? line i))
              (let ((us (+ i 2)))
                (let scan-url ((j us))
                  (if (or (>= j n)
                          (let ((c (string-ref line j)))
                            (or (char=? c #\)) (char=? c #\space) (char=? c #\tab))))
                      (if (and (> j us) (< j n))
                          (let ((raw (substring line us j))
                                (end-c (string-ref line j)))
                            (if (char=? end-c #\))
                                (loop (+ j 1) (cons raw acc))
                                ;; Optional title: \s+"[^"]*"\)
                                (let skip-sp ((k j))
                                  (if (and (< k n) (or (char=? (string-ref line k) #\space)
                                                       (char=? (string-ref line k) #\tab)))
                                      (skip-sp (+ k 1))
                                      (if (and (< k n) (char=? (string-ref line k) #\"))
                                          (let scan-t ((t (+ k 1)))
                                            (cond
                                              ((>= t n) (loop t acc))
                                              ((char=? (string-ref line t) #\")
                                               (if (and (< (+ t 1) n)
                                                        (char=? (string-ref line (+ t 1)) #\)))
                                                   (loop (+ t 2) (cons raw acc))
                                                   (loop (+ t 1) acc)))
                                              (else (scan-t (+ t 1)))))
                                          (loop k acc))))))
                          (loop (+ j 1) acc))
                      (scan-url (+ j 1)))))
              (loop (+ i 1) acc))))))

(define (%vml-split-lines-bv bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (start 0) (acc '()))
      (cond
        ((= i n)
         (if (> i start)
             (reverse (cons (utf8->string (bytevector-copy bv start i)) acc))
             (reverse acc)))
        ((= (bytevector-u8-ref bv i) 10)
         (let ((end (if (and (> i start) (= (bytevector-u8-ref bv (- i 1)) 13))
                        (- i 1)
                        i)))
           (loop (+ i 1) (+ i 1)
                 (cons (utf8->string (bytevector-copy bv start end)) acc))))
        (else (loop (+ i 1) start acc))))))

(define (%vml-lstrip line)
  (let ((n (string-length line)))
    (let loop ((i 0))
      (if (and (< i n)
               (let ((c (string-ref line i)))
                 (or (char=? c #\space) (char=? c #\tab))))
          (loop (+ i 1))
          (substring line i n)))))

(define (%vml-contains-ignore-marker? line)
  (let* ((bv (string->utf8 line))
         (n (bytevector-length bv)))
    (>= (%vml-find-substr bv 0 n *vml-ignore-marker*) 0)))

(define (%vml-external-or-anchor? raw)
  (or (%vml-has-prefix? raw "http://")
      (%vml-has-prefix? raw "https://")
      (%vml-has-prefix? raw "mailto:")
      (%vml-has-prefix? raw "#")))

(define (%vml-strip-trailing-slash s)
  (let ((n (string-length s)))
    (if (and (> n 0) (char=? (string-ref s (- n 1)) #\/))
        (%vml-strip-trailing-slash (substring s 0 (- n 1)))
        s)))

(define (%vml-vec-lower-bound vec key)
  ;; Binary search O(log N) over sorted string vector.
  (let loop ((lo 0) (hi (vector-length vec)))
    (if (>= lo hi)
        lo
        (let ((mid (+ lo (quotient (- hi lo) 2))))
          (if (string<? (vector-ref vec mid) key)
              (loop (+ mid 1) hi)
              (loop lo mid))))))

(define (%vml-vec-tracked-path? vec rel-path)
  ;; True if rel-path matches a tracked file exactly or is a directory prefix
  ;; containing at least one tracked file (handles '-' < '/' ordering correctly).
  (let ((clean (%vml-strip-trailing-slash rel-path))
        (n (vector-length vec)))
    (if (string=? clean "")
        (> n 0)
        (let ((i1 (%vml-vec-lower-bound vec clean)))
          (if (and (< i1 n) (string=? (vector-ref vec i1) clean))
              #t
              (let* ((pfx (string-append clean "/"))
                     (i2 (%vml-vec-lower-bound vec pfx)))
                (and (< i2 n)
                     (%vml-has-prefix? (vector-ref vec i2) pfx))))))))

(define (vml-audit-file-opts md-file repo-root tracked-vec)
  ;; Returns list of (list rel-str lineno code msg)
  (let ((abs-md (%vml-make-abs md-file)))
    (let ((rel-str (if abs-md (%vml-relative-to-root abs-md repo-root) #f)))
      (if (not rel-str)
          (list (list md-file 1 "MD-CWE-22" "file resolves outside repository root"))
          (let ((src-tracked? (and (vector? tracked-vec)
                                   (%vml-vec-tracked-path? tracked-vec rel-str)))
                (rd (guard (ex (else (cons 'err ex))) (%vml-read-file-bounded abs-md))))
            (cond
              ((eq? (car rd) 'err)
               (list (list rel-str 1 "MD-LINK-001" "cannot read file")))
              ((not (car rd))
               (list (list rel-str 1 "MD-CWE-400" "file exceeds 8388608 bytes cap")))
              (else
               (let ((lines (%vml-split-lines-bv (cdr rd)))
                     (parent (%vml-path-dirname abs-md)))
                 (let loop ((ls lines) (lineno 1) (in-fence? #f) (fence-ch #\null) (rev-errs '()))
                   (if (null? ls)
                       (reverse rev-errs)
                       (let* ((line (car ls))
                              (stripped (%vml-lstrip line)))
                         (cond
                           ((or (%vml-has-prefix? stripped "```")
                                (%vml-has-prefix? stripped "~~~"))
                            (let ((fch (string-ref stripped 0)))
                              (cond
                                ((not in-fence?)
                                 (loop (cdr ls) (+ lineno 1) #t fch rev-errs))
                                ((char=? fch fence-ch)
                                 (loop (cdr ls) (+ lineno 1) #f #\null rev-errs))
                                (else
                                 (loop (cdr ls) (+ lineno 1) in-fence? fence-ch rev-errs)))))
                           (in-fence?
                            (loop (cdr ls) (+ lineno 1) in-fence? fence-ch rev-errs))
                           ((%vml-contains-ignore-marker? line)
                            (loop (cdr ls) (+ lineno 1) in-fence? fence-ch rev-errs))
                           (else
                            (let* ((no-code (%vml-strip-inline-code line))
                                   (abs-hit (%vml-find-abs-hit no-code))
                                   (errs1 (if abs-hit
                                              (cons (list rel-str lineno "MD-ABS-001"
                                                          (string-append "forbidden absolute path '"
                                                                         (string-append abs-hit "'")))
                                                    rev-errs)
                                              rev-errs))
                                   (links (%vml-extract-links no-code)))
                              (let lloop ((lks links) (eacc errs1))
                                (if (null? lks)
                                    (loop (cdr ls) (+ lineno 1) in-fence? fence-ch eacc)
                                    (let ((raw (car lks)))
                                      (if (%vml-external-or-anchor? raw)
                                          (lloop (cdr lks) eacc)
                                          (let ((target (%vml-strip-fragment raw)))
                                            (if (= (string-length target) 0)
                                                (lloop (cdr lks) eacc)
                                                (let ((dest (if (%vml-abs-path? target)
                                                                (%vml-normalize-abs-path target)
                                                                (%vml-normalize-abs-path (%vml-join-path parent target)))))
                                                  (cond
                                                    ((or (not dest)
                                                         (not (%vml-relative-to-root dest repo-root)))
                                                     (lloop (cdr lks)
                                                            (cons (list rel-str lineno "MD-CWE-22"
                                                                        (string-append "link escapes repository root: '"
                                                                                       (string-append raw "'")))
                                                                  eacc)))
                                                    ((not (%vml-path-exists? dest))
                                                     (lloop (cdr lks)
                                                            (cons (list rel-str lineno "MD-LINK-001"
                                                                        (string-append "broken relative link: '"
                                                                                       (string-append raw "'")))
                                                                  eacc)))
                                                    ((and src-tracked?
                                                          (let ((dest-rel (%vml-relative-to-root dest repo-root)))
                                                            (and dest-rel
                                                                 (not (%vml-vec-tracked-path? tracked-vec dest-rel)))))
                                                     (lloop (cdr lks)
                                                            (cons (list rel-str lineno "MD-GIT-001"
                                                                        (string-append "link from tracked file points to untracked/unstaged path: '"
                                                                                       (string-append raw "' (stage with 'git add' or remove link before committing)")))
                                                                  eacc)))
                                                    (else (lloop (cdr lks) eacc))))))))))))))))))))))))

(define (vml-audit-file md-file repo-root)
  (vml-audit-file-opts md-file repo-root #f))

(define (vml-collect-targets repo-root include-closed? staged-closed? explicit-paths)
  (let ((seen-box (cons '() '()))
        (rev-out-box (cons '() '())))
    (let ((add-one
           (lambda (p)
             (if (not (member p (car seen-box)))
                 (begin
                   (set-car! seen-box (cons p (car seen-box)))
                   (set-car! rev-out-box (cons p (car rev-out-box))))))))
      (if (pair? explicit-paths)
          (let ploop ((ps explicit-paths))
            (if (null? ps)
                (cons #t (reverse (car rev-out-box)))
                (let* ((raw-p (car ps))
                       (cand (if (%vml-abs-path? raw-p)
                                 (%vml-normalize-abs-path raw-p)
                                 (%vml-normalize-abs-path (%vml-join-path repo-root raw-p)))))
                  (if (or (not cand) (not (%vml-path-exists? cand)))
                      (cons #f (list (list raw-p 1 "MD-LINK-001" "target path not found")))
                      (let ((found (vml-walk-md-files cand repo-root #t)))
                        (for-each add-one found)
                        (ploop (cdr ps)))))))
          (begin
            (let rloop ((rs *vml-active-root-files*))
              (if (pair? rs)
                  (let ((cand (%vml-join-path repo-root (car rs))))
                    (if (%vml-is-file? cand) (add-one cand))
                    (rloop (cdr rs)))))
            (let dloop ((ds *vml-active-dirs*))
              (if (pair? ds)
                  (let ((found (vml-walk-md-files (%vml-join-path repo-root (car ds))
                                                  repo-root include-closed?)))
                    (for-each add-one found)
                    (dloop (cdr ds)))))
            (if (and staged-closed? (not include-closed?))
                (for-each add-one (%vml-git-staged-closed repo-root)))
            (cons #t (reverse (car rev-out-box))))))))

(define (vml-format-error err)
  (let ((rel (car err))
        (ln (cadr err))
        (code (caddr err))
        (msg (cadddr err)))
    (string-append rel
                   (string-append ":"
                                  (string-append (number->string ln)
                                                 (string-append ": error["
                                                                (string-append code
                                                                               (string-append "]: " msg))))))))
