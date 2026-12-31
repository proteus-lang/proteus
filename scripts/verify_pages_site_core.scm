;;; =======================================================================
;;; Proteus GitHub Pages Static Security & Asset Integrity Verifier Core
;;; (scripts/verify_pages_site_core.scm)
;;; Conforms to Issue #1239, Issue #1267, and Issue #1413.
;;; Exact parity with scripts/verify_pages_site.py (ZERO rule relaxation).
;;; Concatenated after header with (scheme base)/(scheme file)/(scheme write)/
;;; (scheme process-context)/(srfi 180)/(proteus process),
;;; scripts/verify_sha256_core.scm, and
;;; scripts/gen_playground_r7rs_samples_core.scm.
;;; Must conform strictly to Proteus self-hosting AOT subset rules.
;;; =======================================================================

(define *vps-required-files*
  '(".nojekyll"
    "index.html"
    "playground.html"
    "404.html"
    "styles.css"
    "app.js"
    "playground.js"
    "playground-worker.js"
    "playground-sw.js"
    "proteus-wasm-host.js"
    "favicon.svg"))

(define *vps-required-csp*
  '(("default-src" "'self'")
    ("script-src" "'self'")
    ("style-src" "'self'")
    ("object-src" "'none'")
    ("base-uri" "'self'")
    ("form-action" "'none'")))

(define *vps-playground-csp*
  '(("worker-src" "'self'")
    ("frame-src" "'self'")))

(define *vps-forbidden-csp-tokens*
  '("unsafe-inline" "unsafe-eval"))

(define *vps-manifest-asset-keys*
  '(wasm wat lir residual grammar header runnerWasm runnerWat))

;;; -----------------------------------------------------------------------
;;; §1. String, Char & Path Helpers (CWE-22 / CWE-59)
;;; -----------------------------------------------------------------------

(define (%vps-ascii-lower-char c)
  (let ((b (char->integer c)))
    (if (and (>= b 65) (<= b 90))
        (integer->char (+ b 32))
        c)))

(define (%vps-str-lower s)
  (let* ((n (string-length s))
         (out (make-string n)))
    (let loop ((i 0))
      (if (= i n)
          out
          (begin
            (string-set! out i (%vps-ascii-lower-char (string-ref s i)))
            (loop (+ i 1)))))))

(define (%vps-ws-char? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(define (%vps-ident-char? c)
  (let ((b (char->integer c)))
    (or (and (>= b 48) (<= b 57))
        (and (>= b 65) (<= b 90))
        (and (>= b 97) (<= b 122))
        (= b 95) (= b 36))))

(define (%vps-word-char? c)
  (let ((b (char->integer c)))
    (or (and (>= b 48) (<= b 57))
        (and (>= b 65) (<= b 90))
        (and (>= b 97) (<= b 122))
        (= b 95))))

(define (%vps-trim s)
  (let ((n (string-length s)))
    (let l ((i 0))
      (if (and (< i n) (%vps-ws-char? (string-ref s i)))
          (l (+ i 1))
          (let r ((j n))
            (if (and (> j i) (%vps-ws-char? (string-ref s (- j 1))))
                (r (- j 1))
                (substring s i j)))))))

(define (%vps-has-prefix? s pfx)
  (let ((sn (string-length s))
        (pn (string-length pfx)))
    (and (>= sn pn)
         (let loop ((i 0))
           (cond
             ((= i pn) #t)
             ((char=? (string-ref s i) (string-ref pfx i))
              (loop (+ i 1)))
             (else #f))))))

(define (%vps-has-suffix-ci? s sfx)
  (let ((sn (string-length s))
        (xn (string-length sfx)))
    (and (>= sn xn)
         (let ((off (- sn xn)))
           (let loop ((i 0))
             (cond
               ((= i xn) #t)
               ((char=? (%vps-ascii-lower-char (string-ref s (+ off i)))
                        (%vps-ascii-lower-char (string-ref sfx i)))
                (loop (+ i 1)))
               (else #f)))))))

(define (%vps-find-substr-ci hay needle start)
  (let ((hn (string-length hay))
        (nn (string-length needle)))
    (if (= nn 0)
        start
        (let* ((ln (%vps-str-lower needle))
               (c0 (string-ref ln 0))
               (limit (- hn nn)))
          (let loop ((i start))
            (cond
              ((> i limit) -1)
              ((not (char=? (%vps-ascii-lower-char (string-ref hay i)) c0))
               (loop (+ i 1)))
              ((let eq ((k 1))
                 (cond
                   ((= k nn) #t)
                   ((char=? (%vps-ascii-lower-char (string-ref hay (+ i k)))
                            (string-ref ln k))
                    (eq (+ k 1)))
                   (else #f)))
               i)
              (else (loop (+ i 1)))))))))

(define (%vps-find-substr hay needle start)
  (let ((hn (string-length hay))
        (nn (string-length needle)))
    (if (= nn 0)
        start
        (let ((c0 (string-ref needle 0))
              (limit (- hn nn)))
          (let loop ((i start))
            (cond
              ((> i limit) -1)
              ((not (char=? (string-ref hay i) c0))
               (loop (+ i 1)))
              ((let eq ((k 1))
                 (cond
                   ((= k nn) #t)
                   ((char=? (string-ref hay (+ i k)) (string-ref needle k))
                    (eq (+ k 1)))
                   (else #f)))
               i)
              (else (loop (+ i 1)))))))))

(define (%vps-contains? hay needle)
  (>= (%vps-find-substr hay needle 0) 0))

(define (%vps-split-char s ch)
  (let ((n (string-length s)))
    (let loop ((i 0) (st 0) (acc '()))
      (cond
        ((= i n) (reverse (cons (substring s st i) acc)))
        ((char=? (string-ref s i) ch) (loop (+ i 1) (+ i 1) (cons (substring s st i) acc)))
        (else (loop (+ i 1) st acc))))))

(define (%vps-split-ws s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc '()))
      (let skip ((k i))
        (cond
          ((>= k n) (reverse acc))
          ((%vps-ws-char? (string-ref s k)) (skip (+ k 1)))
          (else
           (let scan ((j k))
             (cond
               ((>= j n) (reverse (cons (substring s k j) acc)))
               ((%vps-ws-char? (string-ref s j))
                (loop (+ j 1) (cons (substring s k j) acc)))
               (else (scan (+ j 1)))))))))))

(define (%vps-join-slash parts)
  (if (null? parts)
      ""
      (let ((p (open-output-string)))
        (display (car parts) p)
        (let loop ((xs (cdr parts)))
          (if (null? xs)
              (get-output-string p)
              (begin (write-char #\/ p) (display (car xs) p) (loop (cdr xs))))))))

(define (%vps-norm-abs p)
  (let loop ((xs (%vps-split-char p #\/)) (stack '()))
    (if (null? xs)
        (let ((rev (reverse stack)))
          (if (null? rev) "/" (string-append "/" (%vps-join-slash rev))))
        (let ((seg (car xs)))
          (cond
            ((or (string=? seg "") (string=? seg ".")) (loop (cdr xs) stack))
            ((string=? seg "..")
             (if (null? stack) #f (loop (cdr xs) (cdr stack))))
            (else (loop (cdr xs) (cons seg stack))))))))

(define (%vps-join-path dir name)
  (let ((dn (string-length dir)))
    (cond
      ((= dn 0) name)
      ((char=? (string-ref dir (- dn 1)) #\/) (string-append dir name))
      (else (string-append dir (string-append "/" name))))))

(define (%vps-dirname p)
  (let ((n (string-length p)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) ".")
        ((char=? (string-ref p i) #\/)
         (if (= i 0) "/" (substring p 0 i)))
        (else (loop (- i 1)))))))

(define (%vps-basename p)
  (let ((n (string-length p)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) p)
        ((char=? (string-ref p i) #\/) (substring p (+ i 1) n))
        (else (loop (- i 1)))))))

(define (%vps-abs-path? p)
  (and (> (string-length p) 0) (char=? (string-ref p 0) #\/)))

(define (%vps-get-cwd)
  (current-directory))

(define (%vps-make-abs p)
  (if (%vps-abs-path? p)
      (%vps-norm-abs p)
      (%vps-norm-abs (%vps-join-path (%vps-get-cwd) p))))

(define (%vps-is-inside-dir? target root)
  (let ((rn (string-length root))
        (tn (string-length target)))
    (cond
      ((string=? root "/") (%vps-abs-path? target))
      ((string=? target root) #t)
      ((and (> tn rn)
            (string=? (substring target 0 rn) root)
            (char=? (string-ref target rn) #\/))
       #t)
      (else #f))))

(define (%vps-strip-query-frag url)
  (let ((n (string-length url)))
    (let loop ((i 0))
      (cond
        ((= i n) url)
        ((or (char=? (string-ref url i) #\#)
             (char=? (string-ref url i) #\?))
         (substring url 0 i))
        (else (loop (+ i 1)))))))

(define (%vps-read-bytes path)
  (cond-expand
    (gauche
     (let ((p (open-binary-input-file path)))
       (let loop ((chunks '()) (total 0))
         (let ((c (read-bytevector 65536 p)))
           (if (eof-object? c)
               (begin
                 (close-input-port p)
                 (let ((out (make-bytevector total 0)))
                   (let copy ((xs (reverse chunks)) (off 0))
                     (if (null? xs)
                         out
                         (let* ((k (car xs))
                                (kn (bytevector-length k)))
                           (bytevector-copy! out off k 0 kn)
                           (copy (cdr xs) (+ off kn)))))))
               (loop (cons c chunks) (+ total (bytevector-length c))))))))
    (else
     (let ((p (open-binary-input-file path))
           (buf (make-bytevector 65536 0)))
       (let loop ((chunks '()) (total 0))
         (let ((n (port-read-some-bytevector! buf p 0 65536)))
           (cond
             ((eof-object? n)
              (close-input-port p)
              (cond
                ((= total 0) (make-bytevector 0 0))
                ((null? (cdr chunks)) (car chunks))
                (else
                 (let ((out (make-bytevector total 0)))
                   (let copy ((xs (reverse chunks)) (off 0))
                     (if (null? xs)
                         out
                         (let* ((k (car xs))
                                (kn (bytevector-length k)))
                           (bytevector-copy! out off k 0 kn)
                           (copy (cdr xs) (+ off kn)))))))))
             ((eq? n 'would-block) (loop chunks total))
             ((<= n 0) (loop chunks total))
             (else
              (let ((sub (make-bytevector n 0)))
                (bytevector-copy! sub 0 buf 0 n)
                (loop (cons sub chunks) (+ total n)))))))))))

(define (%vps-read-text path)
  (utf8->string (%vps-read-bytes path)))

(define (%vps-sort-strings xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let split ((slow xs) (fast xs) (left '()))
        (if (or (null? fast) (null? (cdr fast)))
            (%vps-merge-sorted (%vps-sort-strings left)
                               (%vps-sort-strings slow))
            (split (cdr slow) (cddr fast) (cons (car slow) left))))))

(define (%vps-merge-sorted a b)
  (cond
    ((null? a) b)
    ((null? b) a)
    ((string<? (car a) (car b))
     (cons (car a) (%vps-merge-sorted (cdr a) b)))
    (else
     (cons (car b) (%vps-merge-sorted a (cdr b))))))

(cond-expand
  (gauche
   (define (%vps-is-dir? p) (guard (ex (else #f)) (file-is-directory? p)))
   (define (%vps-is-file? p) (guard (ex (else #f)) (file-is-regular? p)))
   (define (%vps-is-symlink? p) (guard (ex (else #f)) (file-is-symlink? p)))
   (define (%vps-list-dir dir)
     (let ((raw (guard (ex (else '())) (sys-readdir dir))))
       (let loop ((xs raw) (acc '()))
         (if (null? xs)
             (%vps-sort-strings acc)
             (let ((e (car xs)))
               (if (or (string=? e ".") (string=? e ".."))
                   (loop (cdr xs) acc)
                   (loop (cdr xs) (cons e acc))))))))
   (define (%vps-list-top-ext dir ext)
     (let loop ((xs (%vps-list-dir dir)) (acc '()))
       (if (null? xs)
           (reverse acc)
           (let ((full (%vps-join-path dir (car xs))))
             (if (and (%vps-has-suffix-ci? (car xs) ext) (%vps-is-file? full))
                 (loop (cdr xs) (cons full acc))
                 (loop (cdr xs) acc)))))))
  (else
   (define (%vps-is-dir? p) (guard (ex (else #f)) (file-directory? p)))
   (define (%vps-is-file? p) (guard (ex (else #f)) (file-regular? p)))
   (define (%vps-is-symlink? p) (guard (ex (else #f)) (file-symlink? p)))
   (define (%vps-list-top-ext dir ext)
     (let ((raw (guard (ex (else '())) (directory-walk dir 0))))
       (let loop ((xs (%vps-sort-strings raw)) (acc '()))
         (if (null? xs)
             (reverse acc)
             (let ((full (car xs)))
               (if (and (string=? (%vps-dirname full) dir)
                        (%vps-has-suffix-ci? full ext)
                        (%vps-is-file? full))
                   (loop (cdr xs) (cons full acc))
                   (loop (cdr xs) acc)))))))))

(define (%vps-str-member? s xs)
  (cond
    ((null? xs) #f)
    ((string=? s (car xs)) #t)
    (else (%vps-str-member? s (cdr xs)))))

(define (%vps-strip-quotes tok)
  (let ((n (string-length tok)))
    (if (and (>= n 2)
             (let ((c0 (string-ref tok 0))
                   (ce (string-ref tok (- n 1))))
               (or (and (char=? c0 #\') (char=? ce #\'))
                   (and (char=? c0 #\") (char=? ce #\")))))
        (substring tok 1 (- n 1))
        tok)))

;;; -----------------------------------------------------------------------
;;; §2. CSP Parser
;;; -----------------------------------------------------------------------

(define (vps-parse-csp csp)
  (let loop ((parts (%vps-split-char csp #\;)) (acc '()))
    (if (null? parts)
        (reverse acc)
        (let ((toks (%vps-split-ws (%vps-trim (car parts)))))
          (if (null? toks)
              (loop (cdr parts) acc)
              (loop (cdr parts)
                    (cons (cons (%vps-str-lower (car toks))
                                (map %vps-str-lower (cdr toks)))
                          acc)))))))

;;; -----------------------------------------------------------------------
;;; §3. O(N) HTML State-Machine Validator
;;; -----------------------------------------------------------------------

(define (%vps-html-name-char? c)
  (let ((b (char->integer c)))
    (or (and (>= b 48) (<= b 57))
        (and (>= b 65) (<= b 90))
        (and (>= b 97) (<= b 122))
        (= b 45) (= b 95) (= b 58) (= b 46))))

(define (%vps-parse-html-attrs text start n)
  ;; Parses attributes until '>' or '/>'. Returns (list attrs next-idx)
  (let loop ((i start) (rev-attrs '()))
    (let skip ((k i))
      (if (and (< k n) (%vps-ws-char? (string-ref text k)))
          (skip (+ k 1))
          (cond
            ((>= k n) (list (reverse rev-attrs) n))
            ((char=? (string-ref text k) #\>) (list (reverse rev-attrs) (+ k 1)))
            ((and (char=? (string-ref text k) #\/)
                  (< (+ k 1) n)
                  (char=? (string-ref text (+ k 1)) #\>))
             (list (reverse rev-attrs) (+ k 2)))
            (else
             (let name-scan ((j k))
               (if (and (< j n) (%vps-html-name-char? (string-ref text j)))
                   (name-scan (+ j 1))
                   (if (= j k)
                       (loop (+ k 1) rev-attrs)
                       (let* ((aname (%vps-str-lower (substring text k j)))
                              (p (let sk2 ((m j))
                                   (if (and (< m n) (%vps-ws-char? (string-ref text m)))
                                       (sk2 (+ m 1))
                                       m))))
                         (if (and (< p n) (char=? (string-ref text p) #\=))
                             (let ((vs (let sk3 ((m (+ p 1)))
                                         (if (and (< m n) (%vps-ws-char? (string-ref text m)))
                                             (sk3 (+ m 1))
                                             m))))
                               (cond
                                 ((>= vs n)
                                  (list (reverse (cons (cons aname "") rev-attrs)) n))
                                 ((or (char=? (string-ref text vs) #\")
                                      (char=? (string-ref text vs) #\'))
                                  (let ((q (string-ref text vs)))
                                    (let qscan ((u (+ vs 1)))
                                      (cond
                                        ((>= u n)
                                         (list (reverse (cons (cons aname (substring text (+ vs 1) n)) rev-attrs)) n))
                                        ((char=? (string-ref text u) q)
                                         (loop (+ u 1) (cons (cons aname (substring text (+ vs 1) u)) rev-attrs)))
                                        (else (qscan (+ u 1)))))))
                                 (else
                                  (let uscan ((u vs))
                                    (if (or (>= u n)
                                            (%vps-ws-char? (string-ref text u))
                                            (char=? (string-ref text u) #\>))
                                        (loop u (cons (cons aname (substring text vs u)) rev-attrs))
                                        (uscan (+ u 1)))))))
                             (loop p (cons (cons aname #f) rev-attrs)))))))))))))

(define (%vps-validate-url-attr fname file-dir site-root tag aname raw-url add-err)
  (let* ((url (%vps-trim raw-url))
         (lurl (%vps-str-lower url)))
    (cond
      ((or (%vps-has-prefix? lurl "javascript:")
           (%vps-has-prefix? lurl "vbscript:"))
       (add-err (string-append fname
                               (string-append ": forbidden script URL in <"
                                              (string-append tag (string-append " " (string-append aname (string-append ">: " url))))))))
      ((%vps-has-prefix? lurl "http://")
       (add-err (string-append fname
                               (string-append ": insecure http:// URL in <"
                                              (string-append tag (string-append " " (string-append aname (string-append ">: " url))))))))
      ((or (%vps-has-prefix? lurl "https://")
           (%vps-has-prefix? url "#"))
       #t)
      ((%vps-has-prefix? url "/")
       (add-err (string-append fname
                               (string-append ": root-relative URL '"
                                              (string-append url "' breaks subpath GitHub Pages; use './'")))))
      (else
       (let* ((rel (%vps-strip-query-frag url))
              (target (if (or (string=? rel "") (string=? rel "./"))
                          (%vps-norm-abs (%vps-join-path file-dir "index.html"))
                          (%vps-norm-abs (%vps-join-path file-dir rel)))))
         (cond
           ((or (not target) (not (%vps-is-inside-dir? target site-root)))
            (add-err (string-append fname
                                    (string-append ": CWE-22 path traversal outside site/: " url))))
           ((not (file-exists? target))
            (add-err (string-append fname
                                    (string-append ": broken local asset target '"
                                                   (string-append url "'")))))))))))

(define (vps-validate-html-file html-path site-root)
  (let* ((fname (%vps-basename html-path))
         (file-dir (%vps-dirname html-path))
         (text (%vps-read-text html-path))
         (n (string-length text))
         (errs-box (cons '() '()))
         (csp-box (cons '() '()))
         (todo-box (cons #f '()))
         (add-err (lambda (m) (set-car! errs-box (cons m (car errs-box))))))
    (let loop ((i 0) (in-script? #f))
      (if (< i n)
          (cond
            ((%vps-has-prefix? (substring text i (if (< (+ i 4) n) (+ i 4) n)) "<!--")
             (let ((end-c (%vps-find-substr text "-->" (+ i 4))))
               (let ((ce (if (< end-c 0) n end-c)))
                 (if (%vps-contains? (substring text (+ i 4) ce) "TODO(security)")
                     (set-car! todo-box #t))
                 (loop (if (< end-c 0) n (+ end-c 3)) in-script?))))
            ((and (< (+ i 1) n) (char=? (string-ref text i) #\<))
             (let ((c1 (string-ref text (+ i 1))))
               (cond
                 ((char=? c1 #\!)
                  ;; DOCTYPE or other declaration
                  (let ((gt (%vps-find-substr text ">" (+ i 2))))
                    (loop (if (< gt 0) n (+ gt 1)) in-script?)))
                 ((char=? c1 #\/)
                  (let ((ns (+ i 2)))
                    (let en ((j ns))
                      (if (and (< j n) (%vps-html-name-char? (string-ref text j)))
                          (en (+ j 1))
                          (let ((tag (%vps-str-lower (substring text ns j)))
                                (gt (%vps-find-substr text ">" j)))
                            (loop (if (< gt 0) n (+ gt 1))
                                  (if (string=? tag "script") #f in-script?)))))))
                 ((%vps-html-name-char? c1)
                  (let ((ns (+ i 1)))
                    (let tn ((j ns))
                      (if (and (< j n) (%vps-html-name-char? (string-ref text j)))
                          (tn (+ j 1))
                          (let* ((tag (%vps-str-lower (substring text ns j)))
                                 (ares (%vps-parse-html-attrs text j n))
                                 (attrs (car ares))
                                 (next-i (cadr ares)))
                            (for-each
                             (lambda (ap)
                               (let ((an (car ap))
                                     (av (or (cdr ap) "")))
                                 (if (%vps-has-prefix? an "on")
                                     (add-err (string-append fname
                                                             (string-append ": forbidden inline event handler '"
                                                                            (string-append an (string-append "' on <" (string-append tag ">")))))))
                                 (if (string=? an "style")
                                     (add-err (string-append fname
                                                             (string-append ": forbidden inline style attribute on <" (string-append tag ">")))))
                                 (if (and (> (string-length av) 0)
                                          (or (string=? an "href") (string=? an "src") (string=? an "action")))
                                     (%vps-validate-url-attr fname file-dir site-root tag an av add-err))))
                             attrs)
                            (cond
                              ((string=? tag "script")
                               (if (not (assoc "src" attrs))
                                   (add-err (string-append fname ": <script> without external src is forbidden")))
                               (loop next-i #t))
                              ((string=? tag "style")
                               (add-err (string-append fname ": inline <style> block is forbidden"))
                               (loop next-i in-script?))
                              ((string=? tag "iframe")
                               (let ((sb (assoc "sandbox" attrs)))
                                 (cond
                                   ((not sb)
                                    (add-err (string-append fname ": <iframe> must specify strict empty sandbox=\"\" (Issue #1239)")))
                                   ((> (string-length (%vps-trim (or (cdr sb) ""))) 0)
                                    (add-err (string-append fname
                                                            (string-append ": <iframe> sandbox must be empty (forbidden token(s): '"
                                                                           (string-append (%vps-trim (or (cdr sb) "")) "')")))))))
                               (loop next-i in-script?))
                              ((string=? tag "meta")
                               (let ((he (assoc "http-equiv" attrs))
                                     (ct (assoc "content" attrs)))
                                 (if (and he
                                          (string=? (%vps-str-lower (%vps-trim (or (cdr he) "")))
                                                    "content-security-policy")
                                          ct
                                          (> (string-length (%vps-trim (or (cdr ct) ""))) 0))
                                     (set-car! csp-box
                                               (cons (%vps-trim (or (cdr ct) "")) (car csp-box)))))
                               (loop next-i in-script?))
                              ((string=? tag "a")
                               (let ((tg (assoc "target" attrs))
                                     (rl (assoc "rel" attrs)))
                                 (if (and tg (string=? (%vps-trim (or (cdr tg) "")) "_blank"))
                                     (let ((rtoks (%vps-split-ws (%vps-str-lower (if rl (or (cdr rl) "") "")))))
                                       (if (not (and (%vps-str-member? "noopener" rtoks)
                                                     (%vps-str-member? "noreferrer" rtoks)))
                                           (add-err (string-append fname ": external _blank link missing rel='noopener noreferrer'"))))))
                               (loop next-i in-script?))
                              (else (loop next-i in-script?))))))))
                 (else (loop (+ i 1) in-script?)))))
            (in-script?
             (let ((lt (%vps-find-substr text "<" i)))
               (let* ((end-d (if (< lt 0) n lt))
                      (body (%vps-trim (substring text i end-d))))
                 (if (> (string-length body) 0)
                     (add-err (string-append fname ": inline <script> body is forbidden")))
                 (loop end-d in-script?))))
            (else
             (let ((lt (%vps-find-substr text "<" (+ i 1))))
               (loop (if (< lt 0) n lt) in-script?))))))
    ;; CSP directive checks
    (let ((csps (reverse (car csp-box))))
      (if (null? csps)
          (add-err (string-append fname ": missing Content-Security-Policy <meta> tag"))
          (let* ((directives (vps-parse-csp (car csps)))
                 (required (if (string=? fname "playground.html")
                               (append *vps-required-csp* *vps-playground-csp*)
                               *vps-required-csp*)))
            (for-each
             (lambda (req)
               (let* ((dn (car req))
                      (toks (cdr req))
                      (ent (assoc dn directives)))
                 (if (not ent)
                     (add-err (string-append fname
                                             (string-append ": CSP missing required directive '" (string-append dn "'"))))
                     (let ((present (cdr ent)))
                       (for-each
                        (lambda (t)
                          (if (not (%vps-str-member? t present))
                              (add-err (string-append fname
                                                      (string-append ": CSP directive '"
                                                                     (string-append dn
                                                                                    (string-append "' missing token '" (string-append t "'"))))))))
                        toks)))))
             required)
            (for-each
             (lambda (ent)
               (let ((dn (car ent)))
                 (for-each
                  (lambda (tok)
                    (let ((norm (%vps-strip-quotes tok)))
                      (if (%vps-str-member? norm *vps-forbidden-csp-tokens*)
                          (add-err (string-append fname
                                                  (string-append ": CSP directive '"
                                                                 (string-append dn
                                                                                (string-append "' must not allow '" (string-append norm "'")))))))))
                  (cdr ent))))
             directives))))
    (if (not (car todo-box))
        (add-err (string-append fname ": missing TODO(security) HTTP header limitation comment")))
    (reverse (car errs-box))))

;;; -----------------------------------------------------------------------
;;; §4. CSS & JS Security Checks
;;; -----------------------------------------------------------------------

(define (%vps-word-match-at? text i n needle after-paren?)
  (let ((nn (string-length needle)))
    (if (> (+ i nn) n)
        #f
        (and (or (= i 0) (not (%vps-word-char? (string-ref text (- i 1)))))
             (string=? (substring text i (+ i nn)) needle)
             (if after-paren?
                 (let sk ((k (+ i nn)))
                   (cond
                     ((>= k n) #f)
                     ((%vps-ws-char? (string-ref text k)) (sk (+ k 1)))
                     ((char=? (string-ref text k) #\() #t)
                     (else #f)))
                 (or (= (+ i nn) n)
                     (not (%vps-word-char? (string-ref text (+ i nn))))))))))

(define (%vps-has-word? text needle after-paren?)
  (let ((n (string-length text))
        (nn (string-length needle)))
    (let loop ((i 0))
      (cond
        ((> (+ i nn) n) #f)
        ((%vps-word-match-at? text i n needle after-paren?) #t)
        (else (loop (+ i 1)))))))

(define (%vps-has-dot-prop? text prop)
  (let* ((pat (string-append "." prop))
         (n (string-length text))
         (pn (string-length pat)))
    (let loop ((i 0))
      (let ((p (%vps-find-substr text pat i)))
        (if (< p 0)
            #f
            (if (or (= (+ p pn) n)
                    (not (%vps-word-char? (string-ref text (+ p pn)))))
                #t
                (loop (+ p 1))))))))

(define (%vps-has-new-function? text)
  (let ((n (string-length text)))
    (let loop ((i 0))
      (let ((p (%vps-find-substr text "new" i)))
        (if (< p 0)
            #f
            (if (and (or (= p 0) (not (%vps-word-char? (string-ref text (- p 1)))))
                     (< (+ p 3) n)
                     (%vps-ws-char? (string-ref text (+ p 3))))
                (let sk ((k (+ p 3)))
                  (if (and (< k n) (%vps-ws-char? (string-ref text k)))
                      (sk (+ k 1))
                      (if (and (<= (+ k 8) n)
                               (string=? (substring text k (+ k 8)) "Function")
                               (or (= (+ k 8) n)
                                   (not (%vps-word-char? (string-ref text (+ k 8))))))
                          #t
                          (loop (+ p 1)))))
                (loop (+ p 1))))))))

(define (vps-verify-css site-root)
  (let ((css-path (%vps-join-path site-root "styles.css")))
    (if (not (%vps-is-file? css-path))
        '()
        (let ((txt (%vps-read-text css-path))
              (errs '()))
          (let* ((e1 (if (>= (%vps-find-substr-ci txt "@import" 0) 0)
                         (cons "styles.css: external @import is forbidden" errs)
                         errs))
                 (e2 (if (or (>= (%vps-find-substr-ci txt "http://" 0) 0)
                             (>= (%vps-find-substr-ci txt "https://" 0) 0))
                         (cons "styles.css: external HTTP/HTTPS URLs are forbidden" e1)
                         e1)))
            (reverse e2))))))

(define (vps-verify-js site-root)
  (let ((js-files (%vps-list-top-ext site-root ".js"))
        (errs-box (cons '() '())))
    (let ((add-err (lambda (m) (set-car! errs-box (cons m (car errs-box))))))
      (for-each
       (lambda (jf)
         (let ((txt (%vps-read-text jf))
               (name (%vps-basename jf)))
           (if (%vps-has-dot-prop? txt "innerHTML")
               (add-err (string-append name ": forbidden sink or unsafe API 'innerHTML'")))
           (if (%vps-has-dot-prop? txt "outerHTML")
               (add-err (string-append name ": forbidden sink or unsafe API 'outerHTML'")))
           (if (%vps-has-dot-prop? txt "insertAdjacentHTML")
               (add-err (string-append name ": forbidden sink or unsafe API 'insertAdjacentHTML'")))
           (if (or (%vps-has-word? txt "document.write" #t)
                   (%vps-has-word? txt "document.writeln" #t))
               (add-err (string-append name ": forbidden sink or unsafe API 'document.write'")))
           (if (%vps-has-word? txt "eval" #t)
               (add-err (string-append name ": forbidden sink or unsafe API 'eval('")))
           (if (%vps-has-new-function? txt)
               (add-err (string-append name ": forbidden sink or unsafe API 'new Function'")))
           (if (%vps-has-word? txt "alert" #t)
               (add-err (string-append name ": forbidden sink or unsafe API 'alert('")))
           (if (%vps-has-word? txt "confirm" #t)
               (add-err (string-append name ": forbidden sink or unsafe API 'confirm('")))
           (if (%vps-has-word? txt "prompt" #t)
               (add-err (string-append name ": forbidden sink or unsafe API 'prompt('")))
           (if (%vps-has-word? txt "console.log" #t)
               (add-err (string-append name ": forbidden sink or unsafe API 'console.log('")))
           (if (%vps-has-word? txt "localStorage" #f)
               (add-err (string-append name ": forbidden sink or unsafe API 'localStorage'")))))
       js-files)
      (reverse (car errs-box)))))

;;; -----------------------------------------------------------------------
;;; §5. Manifest & Playground Assets Integrity (CWE-22 / SHA-256 / SSOT)
;;; -----------------------------------------------------------------------

(define (%vps-jref obj sym default)
  (if (not (list? obj))
      default
      (let ((p (assq sym obj)))
        (if p (cdr p) default))))

(define (%vps-file-nonempty? path)
  (and (%vps-is-file? path)
       (guard (ex (else #f))
         (let* ((p (open-binary-input-file path))
                (b (read-u8 p)))
           (close-input-port p)
           (not (eof-object? b))))))

(define (vps-verify-playground-assets site-root is-default-site?)
  (let* ((assets-dir (%vps-join-path site-root "playground-assets"))
         (manifest-path (%vps-join-path assets-dir "manifest.json"))
         (errs-box (cons '() '()))
         (add-err (lambda (m) (set-car! errs-box (cons m (car errs-box))))))
    (if (or (not (%vps-is-dir? assets-dir)) (not (%vps-is-file? manifest-path)))
        (list "missing playground-assets/manifest.json")
        (let ((manifest (guard (ex (else 'err))
                          (string->json (%vps-read-text manifest-path)))))
          (if (or (eq? manifest 'err) (not (list? manifest)))
              (list "playground-assets/manifest.json: invalid JSON")
              (begin
                ;; compiler / codegenPreview
                (for-each
                 (lambda (tk)
                   (let ((entry (%vps-jref manifest tk #f)))
                     (if entry
                         (if (not (list? entry))
                             (add-err (string-append "playground-assets/manifest.json: "
                                                     (string-append (symbol->string tk) " entry must be an object")))
                             (let ((crel (%vps-jref entry 'wasm #f)))
                               (if (or (not (string? crel))
                                       (= (string-length crel) 0)
                                       (%vps-has-prefix? crel "/"))
                                   (add-err (string-append "manifest "
                                                           (string-append (symbol->string tk) ": invalid relative path for 'wasm'")))
                                   (let ((ctarget (%vps-norm-abs (%vps-join-path site-root crel))))
                                     (cond
                                       ((or (not ctarget) (not (%vps-is-inside-dir? ctarget assets-dir)))
                                        (add-err (string-append "manifest "
                                                                (string-append (symbol->string tk)
                                                                               (string-append ": CWE-22 path outside playground-assets/: " crel)))))
                                       ((not (%vps-file-nonempty? ctarget))
                                        (add-err (string-append "manifest "
                                                                (string-append (symbol->string tk)
                                                                               (string-append ": missing or empty asset '" (string-append crel "'"))))))))))))))
                 '(compiler codegenPreview))
                ;; presets
                (let ((presets (%vps-jref manifest 'presets #f)))
                  (if (or (not (vector? presets)) (= (vector-length presets) 0))
                      (add-err "playground-assets/manifest.json: presets must be a non-empty list")
                      (let ploop ((i 0))
                        (if (< i (vector-length presets))
                            (let ((preset (vector-ref presets i)))
                              (if (not (list? preset))
                                  (add-err "playground-assets/manifest.json: preset entry must be an object")
                                  (let ((pid (%vps-jref preset 'id "<unknown>")))
                                    (for-each
                                     (lambda (key)
                                       (let ((rel (%vps-jref preset key #f)))
                                         (if (and rel (not (eq? rel 'null)))
                                             (if (or (not (string? rel))
                                                     (= (string-length rel) 0)
                                                     (%vps-has-prefix? rel "/"))
                                                 (add-err (string-append "manifest preset '"
                                                                         (string-append pid
                                                                                        (string-append "': invalid relative path for '"
                                                                                                       (string-append (symbol->string key) "'")))))
                                                 (let ((target (%vps-norm-abs (%vps-join-path site-root rel))))
                                                   (cond
                                                     ((or (not target) (not (%vps-is-inside-dir? target assets-dir)))
                                                      (add-err (string-append "manifest preset '"
                                                                              (string-append pid
                                                                                             (string-append "': CWE-22 path outside playground-assets/: " rel)))))
                                                     ((not (%vps-file-nonempty? target))
                                                      (add-err (string-append "manifest preset '"
                                                                              (string-append pid
                                                                                             (string-append "': missing or empty asset '" (string-append rel "'"))))))))))))
                                     *vps-manifest-asset-keys*)))
                              (ploop (+ i 1)))))))
                ;; r7rsSamples
                (let ((rs (%vps-jref manifest 'r7rsSamples #f)))
                  (if (not (list? rs))
                      (add-err "playground-assets/manifest.json: missing 'r7rsSamples' object (Issue #1267)")
                      (begin
                        (for-each
                         (lambda (sk)
                           (let ((entry (%vps-jref rs sk #f)))
                             (if (not (list? entry))
                                 (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": must be an object")))
                                 (let ((rel (%vps-jref entry 'path #f)))
                                   (if (or (not (string? rel))
                                           (not (%vps-has-prefix? rel "playground-assets/"))
                                           (%vps-contains? rel "..")
                                           (not (%vps-has-suffix-ci? rel ".scm")))
                                       (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": invalid relative path (CWE-22)")))
                                       (let ((target (%vps-norm-abs (%vps-join-path site-root rel))))
                                         (cond
                                           ((or (not target) (not (%vps-is-inside-dir? target assets-dir)))
                                            (add-err (string-append "manifest r7rsSamples."
                                                                    (string-append (symbol->string sk)
                                                                                   (string-append ": CWE-22 path outside playground-assets/: " rel)))))
                                           ((not (%vps-is-file? target))
                                            (add-err (string-append "manifest r7rsSamples."
                                                                    (string-append (symbol->string sk)
                                                                                   (string-append ": missing or empty asset '" (string-append rel "'"))))))
                                           (else
                                            (let* ((raw-bv (%vps-read-bytes target))
                                                   (len (bytevector-length raw-bv))
                                                   (sha (vsha-sha256-hex raw-bv))
                                                   (exp-len (%vps-jref entry 'bytes -1))
                                                   (exp-sha (%vps-jref entry 'sha256 "")))
                                              (if (= len 0)
                                                  (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": empty asset"))))
                                              (if (not (equal? exp-len len))
                                                  (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": byte size mismatch"))))
                                              (if (not (equal? exp-sha sha))
                                                  (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": SHA-256 mismatch"))))
                                              (if (not (gpr-has-bsd-license? (utf8->string raw-bv)))
                                                  (add-err (string-append "manifest r7rsSamples." (string-append (symbol->string sk) ": missing 3-Clause BSD license header")))))))))))))
                         '(aot full))
                        (if (and is-default-site? (file-exists? "tests/r7rs/r7rs_tests.scm"))
                            (let* ((exp (gpr-build-sample-texts "tests/r7rs/r7rs_tests.scm"))
                                   (aot-exp (car exp))
                                   (full-exp (cadr exp))
                                   (aot-p (%vps-join-path assets-dir "r7rs_aot_sample.scm"))
                                   (full-p (%vps-join-path assets-dir "r7rs_full_sample.scm")))
                              (if (or (not (%vps-is-file? aot-p))
                                      (not (string=? (%vps-read-text aot-p) aot-exp)))
                                  (add-err "playground-assets/r7rs_aot_sample.scm: out-of-sync with SSOT tests/r7rs/r7rs_tests.scm"))
                              (if (or (not (%vps-is-file? full-p))
                                      (not (string=? (%vps-read-text full-p) full-exp)))
                                  (add-err "playground-assets/r7rs_full_sample.scm: out-of-sync with SSOT tests/r7rs/r7rs_tests.scm")))))))
                (reverse (car errs-box))))))))

(define (vps-verify-required-files site-root)
  (if (not (%vps-is-dir? site-root))
      (list (string-append "site directory does not exist: " site-root))
      (let ((errs-box (cons '() '())))
        (for-each
         (lambda (rel)
           (let ((cand (%vps-norm-abs (%vps-join-path site-root rel))))
             (cond
               ((or (not cand) (not (%vps-is-inside-dir? cand site-root)))
                (set-car! errs-box (cons (string-append "CWE-22 path boundary violation: " rel) (car errs-box))))
               ((not (%vps-is-file? cand))
                (set-car! errs-box (cons (string-append "missing required site file: site/" rel) (car errs-box)))))))
         *vps-required-files*)
        (reverse (car errs-box)))))

(define (vps-verify-all site-root is-default-site?)
  (let ((html-files (%vps-list-top-ext site-root ".html"))
        (js-files (%vps-list-top-ext site-root ".js"))
        (errs-box (cons '() '())))
    (let ((add-all (lambda (xs) (for-each (lambda (e) (set-car! errs-box (cons e (car errs-box)))) xs))))
      (add-all (vps-verify-required-files site-root))
      (if (null? html-files)
          (add-all '("no HTML files found in site/"))
          (for-each (lambda (hf) (add-all (vps-validate-html-file hf site-root))) html-files))
      (add-all (vps-verify-css site-root))
      (add-all (vps-verify-js site-root))
      (add-all (vps-verify-playground-assets site-root is-default-site?))
      (list (reverse (car errs-box)) (length html-files) (length js-files)))))
