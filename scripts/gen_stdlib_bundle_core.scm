;;; =======================================================================
;;; Proteus Canonical lib/core/ Stdlib Bundle Generator Core
;;; (scripts/gen_stdlib_bundle_core.scm)
;;; Conforms to Issue #1197, Issue #1198, Issue #1412, and DSN-33.
;;; Zero-dependency pure R7RS / Proteus Scheme implementation (Layer-0
;;; kernel stdlib only). Replaces scripts/gen_stdlib_bundle.py with
;;; byte-exact body parity, O(N) bytevector scanning, pure-Scheme RFC 4648
;;; Base64, CWE-22 path validation, CWE-94 symbol validation, and
;;; CWE-400/674 resource/depth caps.
;;; Must conform strictly to Proteus self-hosting AOT subset rules:
;;;   - zero set!, zero letrec, binary +/*/append only, 1/2-arg - only
;;;   - no dotted variadics, no first-class car/cdr, zero Gauche runtime deps
;;;     (AOT/Proteus uses the empty else branch; Gauche fallback imports R7RS
;;;     scheme.base/scheme.file via cond-expand)
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file))
  (else))

;;; -----------------------------------------------------------------------
;;; §1. Constants & Limits (CWE-400 / CWE-674)
;;; -----------------------------------------------------------------------

(define *gsb-max-file-bytes* 67108864)  ; 64 MiB per-file safety limit
(define *gsb-max-depth* 1024)         ; CWE-674 max paren nesting depth
(define *gsb-max-forms* 200000)       ; CWE-400 max top-level forms
(define *gsb-chunk-size* 4096)        ; Bounded .ascii chunk length
(define *gsb-read-chunk-size* 65536)
(define *gsb-hash-size* 4096)
(define *gsb-hash-mod* 1048573)

(define *gsb-b64-alphabet*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

(define *gsb-ignored-dep-keywords*
  '("define" "define-syntax" "lambda" "let" "let*" "letrec"
    "letrec*" "if" "cond" "case" "and" "or" "begin" "set!"
    "quote" "quasiquote" "unquote" "unquote-splicing" "else"
    "=>" "..." "syntax-rules" "case-lambda" "do" "when"
    "unless" "guard" "raise" "values" "call-with-values"
    "." "" "(" ")" "'" "`" "," ",@"))

;;; -----------------------------------------------------------------------
;;; §2. Byte & Character Class Helpers
;;; -----------------------------------------------------------------------

(define (%gsb-ws-byte? b)
  (or (= b 32) (= b 9) (= b 10) (= b 13)))

(define (%gsb-re-ws-byte? b)
  (or (= b 32) (= b 9) (= b 10) (= b 13) (= b 11) (= b 12)))

(define (%gsb-alnum-byte? b)
  (or (and (>= b 48) (<= b 57))
      (and (>= b 65) (<= b 90))
      (and (>= b 97) (<= b 122))))

(define (%gsb-digit-byte? b)
  (and (>= b 48) (<= b 57)))

(define (%gsb-tok-delim-byte? b)
  (or (= b 32) (= b 9) (= b 13) (= b 10)
      (= b 40) (= b 41) (= b 91) (= b 93)
      (= b 39) (= b 96) (= b 44) (= b 34) (= b 59)))

(define (%gsb-bv-starts-with-at? bv i n pat)
  (let* ((pbv (string->utf8 pat))
         (pn (bytevector-length pbv)))
    (if (> (+ i pn) n)
        #f
        (let loop ((k 0))
          (cond
            ((= k pn) #t)
            ((= (bytevector-u8-ref bv (+ i k)) (bytevector-u8-ref pbv k))
             (loop (+ k 1)))
            (else #f))))))

(define (%gsb-bv-sub-string bv start end)
  (utf8->string (bytevector-copy bv start end)))

(define (%gsb-hex-digit d)
  (if (< d 10)
      (integer->char (+ 48 d))
      (integer->char (+ 87 d))))

(define (%gsb-u8->hex-esc b)
  (if (< b 16)
      (string #\\ #\x (%gsb-hex-digit b) #\;)
      (string #\\ #\x
              (%gsb-hex-digit (quotient b 16))
              (%gsb-hex-digit (remainder b 16))
              #\;)))

;;; -----------------------------------------------------------------------
;;; §3. Security Validators (CWE-22 / CWE-94) & Bounded File I/O
;;; -----------------------------------------------------------------------

(define (%gsb-bv-has-nul-or-bs? bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((b (bytevector-u8-ref bv i)))
            (if (or (= b 0) (= b 92))
                #t
                (loop (+ i 1))))))))

(define (%gsb-bv-has-dotdot? bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (seg-start 0))
      (if (= i n)
          (and (= (- i seg-start) 2)
               (= (bytevector-u8-ref bv seg-start) 46)
               (= (bytevector-u8-ref bv (+ seg-start 1)) 46))
          (if (= (bytevector-u8-ref bv i) 47) ; '/'
              (if (and (= (- i seg-start) 2)
                       (= (bytevector-u8-ref bv seg-start) 46)
                       (= (bytevector-u8-ref bv (+ seg-start 1)) 46))
                  #t
                  (loop (+ i 1) (+ i 1)))
              (loop (+ i 1) seg-start))))))

(define (gsb-safe-path? path)
  (if (or (not (string? path)) (= (string-length path) 0))
      #f
      (let ((bv (string->utf8 path)))
        (and (not (%gsb-bv-has-nul-or-bs? bv))
             (not (%gsb-bv-has-dotdot? bv))))))

(define (gsb-safe-symbol? sym)
  (if (or (not (string? sym)) (= (string-length sym) 0))
      #f
      (let* ((bv (string->utf8 sym))
             (n (bytevector-length bv)))
        (if (> n 256)
            #f
            (let loop ((i 0))
              (if (>= i n)
                  #t
                  (let ((b (bytevector-u8-ref bv i)))
                    (if (or (< b 33) (> b 126)
                            (= b 40) (= b 41)   ; ( )
                            (= b 91) (= b 93)   ; [ ]
                            (= b 34) (= b 39)   ; " '
                            (= b 96) (= b 44)   ; ` ,
                            (= b 59) (= b 35)   ; ; #
                            (= b 92))           ; \
                        #f
                        (loop (+ i 1))))))))))

(define (%gsb-concat-bv-chunks rev-chunks total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (cn (bytevector-length c)))
            (bytevector-copy! out off c 0 cn)
            (loop (cdr xs) (+ off cn)))))))

(define (gsb-read-file-bytes path)
  (if (not (gsb-safe-path? path))
      (error "Unsafe input path (CWE-22)" path))
  (if (not (file-exists? path))
      (error "Missing input file" path))
  (let ((p (open-binary-input-file path)))
    (let loop ((chunks '()) (total 0))
      (let ((chunk (read-bytevector *gsb-read-chunk-size* p)))
        (cond
          ((eof-object? chunk)
           (close-input-port p)
           (%gsb-concat-bv-chunks chunks total))
          (else
           (let ((new-total (+ total (bytevector-length chunk))))
             (if (> new-total *gsb-max-file-bytes*)
                 (begin
                   (close-input-port p)
                   (error "Input file exceeds 64 MiB safety cap (CWE-400)" path)))
             (loop (cons chunk chunks) new-total))))))))

;;; -----------------------------------------------------------------------
;;; §4. Growable Bytevector Buffer & String-Set Hash Table (O(N))
;;; -----------------------------------------------------------------------

(define (%gsb-make-buf init-cap)
  (let ((cap (if (< init-cap 16) 16 init-cap)))
    (vector (make-bytevector cap 0) 0)))

(define (%gsb-buf-len buf) (vector-ref buf 1))

(define (%gsb-buf-ensure! buf extra)
  (let* ((bv (vector-ref buf 0))
         (len (vector-ref buf 1))
         (need (+ len extra))
         (cap (bytevector-length bv)))
    (if (> need cap)
        (let loop ((new-cap (* cap 2)))
          (if (< new-cap need)
              (loop (* new-cap 2))
              (let ((nbv (make-bytevector new-cap 0)))
                (bytevector-copy! nbv 0 bv 0 len)
                (vector-set! buf 0 nbv)
                nbv)))
        bv)))

(define (%gsb-buf-push-u8! buf b)
  (let* ((bv (%gsb-buf-ensure! buf 1))
         (len (vector-ref buf 1)))
    (bytevector-u8-set! bv len b)
    (vector-set! buf 1 (+ len 1))))

(define (%gsb-buf-push-range! buf src start end)
  (let ((cnt (- end start)))
    (if (> cnt 0)
        (let* ((bv (%gsb-buf-ensure! buf cnt))
               (len (vector-ref buf 1)))
          (bytevector-copy! bv len src start end)
          (vector-set! buf 1 (+ len cnt))))))

(define (%gsb-buf-last-u8 buf)
  (let ((len (vector-ref buf 1)))
    (if (= len 0)
        -1
        (bytevector-u8-ref (vector-ref buf 0) (- len 1)))))

(define (%gsb-buf-pop! buf)
  (let ((len (vector-ref buf 1)))
    (if (> len 0)
        (vector-set! buf 1 (- len 1)))))

(define (%gsb-buf->bv buf)
  (bytevector-copy (vector-ref buf 0) 0 (vector-ref buf 1)))

(define (%gsb-str-hash s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0) (h 0))
      (if (>= i n)
          (remainder h *gsb-hash-size*)
          (loop (+ i 1)
                (remainder (+ (* h 31) (bytevector-u8-ref bv i))
                           *gsb-hash-mod*))))))

(define (%gsb-make-str-set)
  (make-vector *gsb-hash-size* '()))

(define (%gsb-str-in-list? s xs)
  (cond
    ((null? xs) #f)
    ((string=? s (car xs)) #t)
    (else (%gsb-str-in-list? s (cdr xs)))))

(define (%gsb-str-set-has? tbl s)
  (%gsb-str-in-list? s (vector-ref tbl (%gsb-str-hash s))))

(define (%gsb-str-set-add! tbl s)
  (let* ((idx (%gsb-str-hash s))
         (bucket (vector-ref tbl idx)))
    (if (not (%gsb-str-in-list? s bucket))
        (vector-set! tbl idx (cons s bucket)))))

(define (%gsb-string-split-space s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc '()))
      (let skip ((k i))
        (cond
          ((>= k n) (reverse acc))
          ((char=? (string-ref s k) #\space) (skip (+ k 1)))
          (else
           (let scan ((j k))
             (cond
               ((>= j n)
                (reverse (cons (substring s k j) acc)))
               ((char=? (string-ref s j) #\space)
                (loop (+ j 1) (cons (substring s k j) acc)))
               (else (scan (+ j 1)))))))))))

(define (%gsb-join-space xs)
  (if (null? xs)
      ""
      (let ((p (open-output-string)))
        (display (car xs) p)
        (let loop ((rest (cdr xs)))
          (if (null? rest)
              (get-output-string p)
              (begin
                (write-char #\space p)
                (display (car rest) p)
                (loop (cdr rest))))))))

;;; -----------------------------------------------------------------------
;;; §5. O(N) Lexer & Top-Level Form Parser
;;; -----------------------------------------------------------------------

(define (%gsb-skip-line-comment bv i end)
  (let loop ((k i))
    (if (or (>= k end) (= (bytevector-u8-ref bv k) 10))
        k
        (loop (+ k 1)))))

(define (%gsb-skip-block-comment bv i end)
  ;; Starts right after opening '#|'
  (let loop ((k i) (lvl 1))
    (cond
      ((or (>= k end) (= lvl 0)) k)
      ((and (< (+ k 1) end)
            (= (bytevector-u8-ref bv k) 35)
            (= (bytevector-u8-ref bv (+ k 1)) 124))
       (loop (+ k 2) (+ lvl 1)))
      ((and (< (+ k 1) end)
            (= (bytevector-u8-ref bv k) 124)
            (= (bytevector-u8-ref bv (+ k 1)) 35))
       (loop (+ k 2) (- lvl 1)))
      (else (loop (+ k 1) lvl)))))

(define (%gsb-skip-char-lit bv i end)
  ;; Starts right after '#\'
  (let ((k (if (< i end) (+ i 1) i)))
    (let loop ((j k))
      (if (and (< j end) (%gsb-alnum-byte? (bytevector-u8-ref bv j)))
          (loop (+ j 1))
          j))))

(define (%gsb-skip-delimited bv i end delim)
  ;; Starts right after opening '"' or '|'
  (let loop ((k i))
    (cond
      ((>= k end) k)
      ((= (bytevector-u8-ref bv k) 92) (loop (+ k 2))) ; '\'
      ((= (bytevector-u8-ref bv k) delim) (+ k 1))
      (else (loop (+ k 1))))))

(define (gsb-parse-top-forms-bv bv start-off end-off source-name)
  (let loop ((i start-off) (rev-forms '()) (count 0))
    (if (>= i end-off)
        (reverse rev-forms)
        (let ((c (bytevector-u8-ref bv i)))
          (cond
            ((%gsb-ws-byte? c) (loop (+ i 1) rev-forms count))
            ((= c 59) ; ';'
             (loop (%gsb-skip-line-comment bv i end-off) rev-forms count))
            ((and (= c 35) (< (+ i 1) end-off) (= (bytevector-u8-ref bv (+ i 1)) 124))
             (loop (%gsb-skip-block-comment bv (+ i 2) end-off) rev-forms count))
            ((= c 40) ; '('
             (let ((form-start i))
               (if (>= count *gsb-max-forms*)
                   (error "Form count exceeds safety cap (CWE-400)" source-name))
               (let scan ((k i) (depth 0))
                 (cond
                   ((>= k end-off)
                    (error "Unbalanced parentheses" source-name form-start))
                   (else
                    (let ((ch (bytevector-u8-ref bv k)))
                      (cond
                        ((= ch 59)
                         (scan (%gsb-skip-line-comment bv k end-off) depth))
                        ((and (= ch 35) (< (+ k 1) end-off) (= (bytevector-u8-ref bv (+ k 1)) 124))
                         (scan (%gsb-skip-block-comment bv (+ k 2) end-off) depth))
                        ((and (= ch 35) (< (+ k 1) end-off) (= (bytevector-u8-ref bv (+ k 1)) 92))
                         (scan (%gsb-skip-char-lit bv (+ k 2) end-off) depth))
                        ((= ch 34)
                         (scan (%gsb-skip-delimited bv (+ k 1) end-off 34) depth))
                        ((= ch 124)
                         (scan (%gsb-skip-delimited bv (+ k 1) end-off 124) depth))
                        ((= ch 40)
                         (let ((nd (+ depth 1)))
                           (if (> nd *gsb-max-depth*)
                               (error "Parenthesis nesting exceeds safety cap (CWE-674)" source-name form-start))
                           (scan (+ k 1) nd)))
                        ((= ch 41)
                         (let ((nd (- depth 1)))
                           (if (= nd 0)
                               (loop (+ k 1)
                                     (cons (cons form-start (+ k 1)) rev-forms)
                                     (+ count 1))
                               (scan (+ k 1) nd))))
                        (else (scan (+ k 1) depth)))))))))
            (else (loop (+ i 1) rev-forms count)))))))

(define (gsb-parse-top-forms text source-name)
  (let* ((bv (string->utf8 text))
         (spans (gsb-parse-top-forms-bv bv 0 (bytevector-length bv) source-name)))
    (map (lambda (sp) (%gsb-bv-sub-string bv (car sp) (cdr sp))) spans)))

(define (gsb-strip-comments-and-indent-bv bv start-off end-off)
  (let ((buf (%gsb-make-buf (+ (- end-off start-off) 16))))
    (let loop ((i start-off) (at-line-start #f))
      (if (>= i end-off)
          (let* ((raw-bv (vector-ref buf 0))
                 (raw-len (%gsb-buf-len buf)))
            (let trim-l ((s 0))
              (if (and (< s raw-len) (%gsb-re-ws-byte? (bytevector-u8-ref raw-bv s)))
                  (trim-l (+ s 1))
                  (let trim-r ((e raw-len))
                    (if (and (> e s) (%gsb-re-ws-byte? (bytevector-u8-ref raw-bv (- e 1))))
                        (trim-r (- e 1))
                        (bytevector-copy raw-bv s e))))))
          (let ((ch (bytevector-u8-ref bv i)))
            (cond
              ((= ch 59) ; ';'
               (loop (%gsb-skip-line-comment bv i end-off) at-line-start))
              ((and (= ch 35) (< (+ i 1) end-off) (= (bytevector-u8-ref bv (+ i 1)) 124))
               (let ((next (%gsb-skip-block-comment bv (+ i 2) end-off)))
                 (%gsb-buf-push-u8! buf 32)
                 (loop next at-line-start)))
              ((and (= ch 35) (< (+ i 1) end-off) (= (bytevector-u8-ref bv (+ i 1)) 92))
               (let ((next (%gsb-skip-char-lit bv (+ i 2) end-off)))
                 (%gsb-buf-push-range! buf bv i next)
                 (loop next #f)))
              ((= ch 34)
               (let ((next (%gsb-skip-delimited bv (+ i 1) end-off 34)))
                 (%gsb-buf-push-range! buf bv i next)
                 (loop next #f)))
              ((= ch 124)
               (let ((next (%gsb-skip-delimited bv (+ i 1) end-off 124)))
                 (%gsb-buf-push-range! buf bv i next)
                 (loop next #f)))
              ((= ch 10)
               (let pop-ws ()
                 (let ((last (%gsb-buf-last-u8 buf)))
                   (if (or (= last 32) (= last 9))
                       (begin (%gsb-buf-pop! buf) (pop-ws)))))
               (let ((last (%gsb-buf-last-u8 buf)))
                 (if (and (>= last 0) (not (= last 10)))
                     (%gsb-buf-push-u8! buf 10)))
               (loop (+ i 1) #t))
              ((and at-line-start (or (= ch 32) (= ch 9)))
               (loop (+ i 1) #t))
              (else
               (%gsb-buf-push-u8! buf ch)
               (loop (+ i 1) #f))))))))

(define (gsb-strip-comments-and-indent s)
  (let ((bv (string->utf8 s)))
    (utf8->string (gsb-strip-comments-and-indent-bv bv 0 (bytevector-length bv)))))

;;; -----------------------------------------------------------------------
;;; §6. (cond-expand ... (else ...)) & (define / define-syntax) Matching
;;; -----------------------------------------------------------------------

(define (%gsb-skip-re-ws bv i end)
  (let loop ((k i))
    (if (and (< k end) (%gsb-re-ws-byte? (bytevector-u8-ref bv k)))
        (loop (+ k 1))
        k)))

(define (%gsb-match-else-clause bv start-off end-off)
  ;; Matches ^\(\s*else\b([\s\S]*)\)$ and returns body-start index or #f
  (if (or (>= start-off end-off)
          (not (= (bytevector-u8-ref bv start-off) 40))
          (not (= (bytevector-u8-ref bv (- end-off 1)) 41)))
      #f
      (let ((k (%gsb-skip-re-ws bv (+ start-off 1) (- end-off 1))))
        (if (and (%gsb-bv-starts-with-at? bv k (- end-off 1) "else")
                 (let ((after (+ k 4)))
                   (or (>= after (- end-off 1))
                       (let ((nb (bytevector-u8-ref bv after)))
                         (not (or (%gsb-alnum-byte? nb) (= nb 95)))))))
            (+ k 4)
            #f))))

(define (gsb-extract-cond-expand-else-spans bv start-off end-off source-name)
  ;; Starts inside (cond-expand ...), matching raw_form.startswith("(cond-expand")
  (let ((inner-start (+ start-off 12))
        (inner-end (- end-off 1)))
    (let ((clauses (gsb-parse-top-forms-bv bv inner-start inner-end source-name)))
      (let loop ((cs clauses))
        (if (null? cs)
            '()
            (let* ((sp (car cs))
                   (body-start (%gsb-match-else-clause bv (car sp) (cdr sp))))
              (if body-start
                  (gsb-parse-top-forms-bv bv body-start (- (cdr sp) 1) source-name)
                  (loop (cdr cs)))))))))

(define (gsb-extract-def-info-bv bv start-off end-off)
  ;; Exact match for: ^\(\s*(define|define-syntax)\s+(?:\(\s*([^\s()]+)|([^\s()]+))
  ;; Returns (cons kind-str name-str) or #f
  (if (or (>= start-off end-off) (not (= (bytevector-u8-ref bv start-off) 40)))
      #f
      (let* ((k (%gsb-skip-re-ws bv (+ start-off 1) end-off))
             (kind
              (cond
                ((%gsb-bv-starts-with-at? bv k end-off "define-syntax") "define-syntax")
                ((%gsb-bv-starts-with-at? bv k end-off "define") "define")
                (else #f))))
        (if (not kind)
            #f
            (let ((after-kw (+ k (string-length kind))))
              (if (or (>= after-kw end-off)
                      (not (%gsb-re-ws-byte? (bytevector-u8-ref bv after-kw))))
                  #f
                  (let ((p (%gsb-skip-re-ws bv after-kw end-off)))
                    (if (>= p end-off)
                        #f
                        (let ((ns (if (= (bytevector-u8-ref bv p) 40)
                                      (%gsb-skip-re-ws bv (+ p 1) end-off)
                                      p)))
                          (let scan ((j ns))
                            (if (or (>= j end-off)
                                    (%gsb-re-ws-byte? (bytevector-u8-ref bv j))
                                    (= (bytevector-u8-ref bv j) 40)
                                    (= (bytevector-u8-ref bv j) 41))
                                (if (> j ns)
                                    (cons kind (%gsb-bv-sub-string bv ns j))
                                    #f)
                                (scan (+ j 1)))))))))))))

;;; -----------------------------------------------------------------------
;;; §7. S-Expression Tokenizer & Free-Symbol Dependency Extractor
;;; -----------------------------------------------------------------------

(define (%gsb-tokenize-bv bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (rev-toks '()))
      (if (>= i n)
          (list->vector (reverse rev-toks))
          (let ((c (bytevector-u8-ref bv i)))
            (cond
              ((%gsb-ws-byte? c) (loop (+ i 1) rev-toks))
              ((= c 59)
               (loop (%gsb-skip-line-comment bv i n) rev-toks))
              ((= c 34)
               (loop (%gsb-skip-delimited bv (+ i 1) n 34) rev-toks))
              ((= c 124)
               (loop (%gsb-skip-delimited bv (+ i 1) n 124) rev-toks))
              ((and (= c 35) (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 92))
               (loop (%gsb-skip-char-lit bv (+ i 2) n) rev-toks))
              ((= c 35)
               (cond
                 ((and (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 40))
                  (loop (+ i 2) (cons "(" rev-toks)))
                 ((%gsb-bv-starts-with-at? bv i n "#u8(")
                  (loop (+ i 4) (cons "(" rev-toks)))
                 (else
                  (let skip ((j (+ i 1)))
                    (if (or (>= j n) (%gsb-tok-delim-byte? (bytevector-u8-ref bv j)))
                        (loop j rev-toks)
                        (skip (+ j 1)))))))
              ((= c 40) (loop (+ i 1) (cons "(" rev-toks)))
              ((= c 41) (loop (+ i 1) (cons ")" rev-toks)))
              ((= c 39) (loop (+ i 1) (cons "'" rev-toks)))
              ((= c 96) (loop (+ i 1) (cons "`" rev-toks)))
              ((= c 44)
               (if (and (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 64))
                   (loop (+ i 2) (cons ",@" rev-toks))
                   (loop (+ i 1) (cons "," rev-toks))))
              (else
               (let scan ((j i))
                 (if (or (>= j n) (%gsb-tok-delim-byte? (bytevector-u8-ref bv j)))
                     (loop j (cons (%gsb-bv-sub-string bv i j) rev-toks))
                     (scan (+ j 1)))))))))))

(define (%gsb-skip-datum toks i n)
  (if (>= i n)
      n
      (let ((t (vector-ref toks i)))
        (cond
          ((or (string=? t "'") (string=? t "`")
               (string=? t ",") (string=? t ",@"))
           (%gsb-skip-datum toks (+ i 1) n))
          ((string=? t "(")
           (let loop ((k (+ i 1)) (depth 1))
             (if (or (>= k n) (= depth 0))
                 k
                 (let ((tk (vector-ref toks k)))
                   (cond
                     ((string=? tk "(") (loop (+ k 1) (+ depth 1)))
                     ((string=? tk ")") (loop (+ k 1) (- depth 1)))
                     (else (loop (+ k 1) depth)))))))
          (else (+ i 1))))))

(define (%gsb-numeric-token? tok)
  ;; Exact parity with ^[+-]?(?:\d+|\d+\.\d+|\d+/\d+)$
  (let* ((bv (string->utf8 tok))
         (n (bytevector-length bv)))
    (if (= n 0)
        #f
        (let ((s (let ((b0 (bytevector-u8-ref bv 0)))
                   (if (or (= b0 43) (= b0 45)) 1 0))))
          (let scan-d1 ((i s))
            (if (and (< i n) (%gsb-digit-byte? (bytevector-u8-ref bv i)))
                (scan-d1 (+ i 1))
                (cond
                  ((= i s) #f)
                  ((= i n) #t)
                  ((or (= (bytevector-u8-ref bv i) 46)
                       (= (bytevector-u8-ref bv i) 47))
                   (let ((d2 (+ i 1)))
                     (let scan-d2 ((j d2))
                       (if (and (< j n) (%gsb-digit-byte? (bytevector-u8-ref bv j)))
                           (scan-d2 (+ j 1))
                           (and (> j d2) (= j n))))))
                  (else #f))))))))

(define (%gsb-record-dep! tok self-name seen rev-deps-box)
  (if (and (not (string=? tok self-name))
           (not (%gsb-str-set-has? seen tok))
           (not (%gsb-str-in-list? tok *gsb-ignored-dep-keywords*))
           (not (%gsb-numeric-token? tok)))
      (begin
        (%gsb-str-set-add! seen tok)
        (set-car! rev-deps-box (cons tok (car rev-deps-box))))))

(define (%gsb-walk-deps toks i n in-qq self-name seen rev-deps-box)
  (if (>= i n)
      n
      (let ((t (vector-ref toks i)))
        (cond
          ((string=? t "'")
           (%gsb-skip-datum toks (+ i 1) n))
          ((string=? t "`")
           (%gsb-walk-deps toks (+ i 1) n (+ in-qq 1) self-name seen rev-deps-box))
          ((or (string=? t ",") (string=? t ",@"))
           (%gsb-walk-deps toks (+ i 1) n (if (> in-qq 0) (- in-qq 1) 0)
                           self-name seen rev-deps-box))
          ((string=? t "(")
           (let ((next-t (if (< (+ i 1) n) (vector-ref toks (+ i 1)) "")))
             (cond
               ((and (string=? next-t "quote") (= in-qq 0))
                (%gsb-skip-datum toks i n))
               ((string=? next-t "quasiquote")
                (let loop ((k (+ i 2)))
                  (if (or (>= k n) (string=? (vector-ref toks k) ")"))
                      (if (< k n) (+ k 1) n)
                      (loop (%gsb-walk-deps toks k n (+ in-qq 1) self-name seen rev-deps-box)))))
               ((or (string=? next-t "unquote") (string=? next-t "unquote-splicing"))
                (let ((nq (if (> in-qq 0) (- in-qq 1) 0)))
                  (let loop ((k (+ i 2)))
                    (if (or (>= k n) (string=? (vector-ref toks k) ")"))
                        (if (< k n) (+ k 1) n)
                        (loop (%gsb-walk-deps toks k n nq self-name seen rev-deps-box))))))
               ((and (string=? next-t "case") (= in-qq 0))
                (let* ((k0 (+ i 2))
                       (k1 (if (and (< k0 n) (not (string=? (vector-ref toks k0) ")")))
                               (%gsb-walk-deps toks k0 n 0 self-name seen rev-deps-box)
                               k0)))
                  (let cloop ((k k1))
                    (if (or (>= k n) (string=? (vector-ref toks k) ")"))
                        (if (< k n) (+ k 1) n)
                        (if (string=? (vector-ref toks k) "(")
                            (let* ((c1 (+ k 1))
                                   (c2 (cond
                                         ((>= c1 n) c1)
                                         ((string=? (vector-ref toks c1) ")") c1)
                                         ((string=? (vector-ref toks c1) "else") (+ c1 1))
                                         (else (%gsb-skip-datum toks c1 n)))))
                              (let bloop ((bk c2))
                                (if (or (>= bk n) (string=? (vector-ref toks bk) ")"))
                                    (cloop (if (< bk n) (+ bk 1) n))
                                    (bloop (%gsb-walk-deps toks bk n 0 self-name seen rev-deps-box)))))
                            (cloop (+ k 1)))))))
               (else
                (let loop ((k (+ i 1)))
                  (if (or (>= k n) (string=? (vector-ref toks k) ")"))
                      (if (< k n) (+ k 1) n)
                      (loop (%gsb-walk-deps toks k n in-qq self-name seen rev-deps-box))))))))
          (else
           (if (= in-qq 0)
               (%gsb-record-dep! t self-name seen rev-deps-box))
           (+ i 1))))))

(define (gsb-extract-deps-bv bv self-name)
  (let* ((toks (%gsb-tokenize-bv bv))
         (n (vector-length toks))
         (seen (%gsb-make-str-set))
         (rev-deps-box (cons '() '())))
    (let loop ((idx 0))
      (if (>= idx n)
          (reverse (car rev-deps-box))
          (loop (%gsb-walk-deps toks idx n 0 self-name seen rev-deps-box))))))

(define (gsb-extract-deps stripped self-name)
  (gsb-extract-deps-bv (string->utf8 stripped) self-name))

;;; -----------------------------------------------------------------------
;;; §8. Emitters: Escaped String, Chunked Vector & RFC 4648 Base64
;;; -----------------------------------------------------------------------

(define (gsb-write-scheme-string-literal-bv bv start end port)
  (write-char #\" port)
  (let loop ((i start) (run-start start))
    (if (>= i end)
        (begin
          (if (> i run-start)
              (display (%gsb-bv-sub-string bv run-start i) port))
          (write-char #\" port))
        (let ((b (bytevector-u8-ref bv i)))
          (cond
            ((or (= b 92) (= b 34) (= b 10) (= b 9) (= b 13) (< b 32))
             (if (> i run-start)
                 (display (%gsb-bv-sub-string bv run-start i) port))
             (cond
               ((= b 92) (display "\\\\" port))
               ((= b 34) (display "\\\"" port))
               ((= b 10) (display "\\n" port))
               ((= b 9)  (display "\\t" port))
               ((= b 13) (display "\\r" port))
               (else     (display (%gsb-u8->hex-esc b) port)))
             (loop (+ i 1) (+ i 1)))
            (else (loop (+ i 1) run-start)))))))

(define (gsb-scheme-string-literal s)
  (let ((p (open-output-string))
        (bv (string->utf8 s)))
    (gsb-write-scheme-string-literal-bv bv 0 (bytevector-length bv) p)
    (get-output-string p)))

(define (gsb-write-chunked-vector-bv bv port)
  (let ((n (bytevector-length bv)))
    (if (= n 0)
        (display "(vector)" port)
        (begin
          (display "(vector\n  " port)
          (let loop ((i 0))
            (let ((end (if (< (+ i *gsb-chunk-size*) n) (+ i *gsb-chunk-size*) n)))
              (gsb-write-scheme-string-literal-bv bv i end port)
              (if (< end n)
                  (begin
                    (display "\n  " port)
                    (loop end))
                  (write-char #\) port))))))))

(define (gsb-chunked-vector-literal s)
  (let ((p (open-output-string))
        (bv (string->utf8 s)))
    (gsb-write-chunked-vector-bv bv p)
    (get-output-string p)))

(define (gsb-base64-encode-bv bv)
  (let* ((n (bytevector-length bv))
         (out-len (* (quotient (+ n 2) 3) 4))
         (out (make-bytevector out-len 61)) ; '=' padding
         (alpha (string->utf8 *gsb-b64-alphabet*)))
    (let loop ((i 0) (j 0))
      (if (>= i n)
          out
          (let* ((b0 (bytevector-u8-ref bv i))
                 (has1 (< (+ i 1) n))
                 (has2 (< (+ i 2) n))
                 (b1 (if has1 (bytevector-u8-ref bv (+ i 1)) 0))
                 (b2 (if has2 (bytevector-u8-ref bv (+ i 2)) 0))
                 (t (+ (* (+ (* b0 256) b1) 256) b2))
                 (c0 (quotient t 262144))
                 (r0 (remainder t 262144))
                 (c1 (quotient r0 4096))
                 (r1 (remainder r0 4096))
                 (c2 (quotient r1 64))
                 (c3 (remainder r1 64)))
            (bytevector-u8-set! out j (bytevector-u8-ref alpha c0))
            (bytevector-u8-set! out (+ j 1) (bytevector-u8-ref alpha c1))
            (if has1 (bytevector-u8-set! out (+ j 2) (bytevector-u8-ref alpha c2)))
            (if has2 (bytevector-u8-set! out (+ j 3) (bytevector-u8-ref alpha c3)))
            (loop (+ i 3) (+ j 4)))))))

;;; -----------------------------------------------------------------------
;;; §9. Bundle, Macro & Binary Embed Collectors
;;; -----------------------------------------------------------------------

(define (%gsb-collect-entry-form! bv start-off end-off src-name blob-buf pos-box rev-entries-box count-box)
  (if (%gsb-bv-starts-with-at? bv start-off end-off "(cond-expand")
      (let ((subs (gsb-extract-cond-expand-else-spans bv start-off end-off src-name)))
        (let loop ((xs subs))
          (if (pair? xs)
              (let ((sp (car xs)))
                (%gsb-collect-entry-form! bv (car sp) (cdr sp) src-name
                                          blob-buf pos-box rev-entries-box count-box)
                (loop (cdr xs))))))
      (let ((info (gsb-extract-def-info-bv bv start-off end-off)))
        (if info
            (let* ((name (cdr info))
                   (cleaned (gsb-strip-comments-and-indent-bv bv start-off end-off))
                   (clen (bytevector-length cleaned)))
              (if (or (= clen 0)
                      (not (= (bytevector-u8-ref cleaned 0) 40))
                      (not (= (bytevector-u8-ref cleaned (- clen 1)) 41)))
                  (error "Invalid cleaned form" name src-name))
              (let* ((start (car pos-box))
                     (end (+ start clen))
                     (deps (gsb-extract-deps-bv cleaned name)))
                (%gsb-buf-push-range! blob-buf cleaned 0 clen)
                (%gsb-buf-push-u8! blob-buf 10)
                (set-car! pos-box (+ end 1))
                (set-car! rev-entries-box
                          (cons (list name start end deps) (car rev-entries-box)))
                (set-car! count-box (+ (car count-box) 1))))))))

(define (gsb-collect-entries sources)
  (let ((blob-buf (%gsb-make-buf 32768))
        (pos-box (cons 0 '()))
        (rev-entries-box (cons '() '()))
        (count-box (cons 0 '())))
    (let sloop ((ss sources))
      (if (pair? ss)
          (let* ((fp (car ss))
                 (bv (gsb-read-file-bytes fp))
                 (spans (gsb-parse-top-forms-bv bv 0 (bytevector-length bv) fp)))
            (let floop ((fs spans))
              (if (pair? fs)
                  (let ((sp (car fs)))
                    (%gsb-collect-entry-form! bv (car sp) (cdr sp) fp
                                              blob-buf pos-box rev-entries-box count-box)
                    (floop (cdr fs)))))
            (sloop (cdr ss)))))
    (let* ((entries (reverse (car rev-entries-box)))
           (known (%gsb-make-str-set))
           (idx-buf (%gsb-make-buf 16384)))
      (let kloop ((es entries))
        (if (pair? es)
            (begin
              (%gsb-str-set-add! known (car (car es)))
              (kloop (cdr es)))))
      (let iloop ((es entries))
        (if (pair? es)
            (let* ((e (car es))
                   (name (car e))
                   (start (cadr e))
                   (end (caddr e))
                   (deps (cadddr e))
                   (kept
                    (let dloop ((ds deps) (acc '()))
                      (cond
                        ((null? ds) (reverse acc))
                        ((%gsb-str-set-has? known (car ds))
                         (dloop (cdr ds) (cons (car ds) acc)))
                        (else (dloop (cdr ds) acc)))))
                   (line (string-append
                          name "\t"
                          (string-append
                           (number->string start) "\t"
                           (string-append
                            (number->string end) "\t"
                            (string-append (%gsb-join-space kept) "\n")))))
                   (lbv (string->utf8 line)))
              (%gsb-buf-push-range! idx-buf lbv 0 (bytevector-length lbv))
              (iloop (cdr es)))))
      (list (%gsb-buf->bv blob-buf)
            (%gsb-buf->bv idx-buf)
            (car count-box)))))

(define (%gsb-collect-macro-form! bv start-off end-off src-name out-buf seen rev-count-box)
  (if (%gsb-bv-starts-with-at? bv start-off end-off "(cond-expand")
      (let ((subs (gsb-extract-cond-expand-else-spans bv start-off end-off src-name)))
        (let loop ((xs subs))
          (if (pair? xs)
              (let ((sp (car xs)))
                (%gsb-collect-macro-form! bv (car sp) (cdr sp) src-name
                                          out-buf seen rev-count-box)
                (loop (cdr xs))))))
      (let ((info (gsb-extract-def-info-bv bv start-off end-off)))
        (if (and info (string=? (car info) "define-syntax"))
            (let ((name (cdr info)))
              (if (not (%gsb-str-set-has? seen name))
                  (let* ((cleaned (gsb-strip-comments-and-indent-bv bv start-off end-off))
                         (clen (bytevector-length cleaned)))
                    (if (or (= clen 0)
                            (not (= (bytevector-u8-ref cleaned 0) 40))
                            (not (= (bytevector-u8-ref cleaned (- clen 1)) 41)))
                        (error "Invalid cleaned macro form" name src-name))
                    (%gsb-str-set-add! seen name)
                    (%gsb-buf-push-range! out-buf cleaned 0 clen)
                    (%gsb-buf-push-u8! out-buf 10)
                    (set-car! rev-count-box (+ (car rev-count-box) 1)))))))))

(define (gsb-collect-macro-forms sources)
  (let ((out-buf (%gsb-make-buf 8192))
        (seen (%gsb-make-str-set))
        (count-box (cons 0 '())))
    (let sloop ((ss sources))
      (if (pair? ss)
          (let* ((fp (car ss))
                 (bv (gsb-read-file-bytes fp))
                 (spans (gsb-parse-top-forms-bv bv 0 (bytevector-length bv) fp)))
            (let floop ((fs spans))
              (if (pair? fs)
                  (let ((sp (car fs)))
                    (%gsb-collect-macro-form! bv (car sp) (cdr sp) fp
                                              out-buf seen count-box)
                    (floop (cdr fs)))))
            (sloop (cdr ss)))))
    (list (%gsb-buf->bv out-buf) (car count-box))))
