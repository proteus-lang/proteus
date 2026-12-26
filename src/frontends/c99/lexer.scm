;;; =======================================================================
;;; Proteus C99 Frontend: PEG-Synthesized C99 Lexer & <c-token> Stream
;;; Conforms to DSN-33-11 §3.1/§3.4/§3.5, DSN-33-32 & Issue #913 / #931
;;; Synthesizes raw C99 token recognition directly from tools/grammars/c99.peg
;;; via (c99-peg-parser 'c99_raw_token) with physical <source-span> (#824)
;;; and unified diagnostics (#833).
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. <c-token> Record & Predicates / Cloners
;;; -----------------------------------------------------------------------

(define-record-type <c-token>
  (make-c-token kind lexeme value span at-bol? has-leading-space? hide-set)
  c-token?
  (kind               c-token-kind)
  (lexeme             c-token-lexeme)
  (value              c-token-value)
  (span               c-token-span)
  (at-bol?            c-token-at-bol?)
  (has-leading-space? c-token-has-leading-space?)
  (hide-set           c-token-hide-set))

(define (c-token-is-keyword? tok kw-sym)
  (and (c-token? tok)
       (eq? (c-token-kind tok) 'keyword)
       (eq? (c-token-value tok) kw-sym)))

(define (c-token-is-punct? tok punct-str)
  (and (c-token? tok)
       (eq? (c-token-kind tok) 'punct)
       (string=? (c-token-lexeme tok) punct-str)))

(define (c-token-clone-with-span tok new-span)
  (make-c-token (c-token-kind tok)
                (c-token-lexeme tok)
                (c-token-value tok)
                new-span
                (c-token-at-bol? tok)
                (c-token-has-leading-space? tok)
                (c-token-hide-set tok)))

(define (c-token-clone-with-hide-set tok new-hide-set)
  (make-c-token (c-token-kind tok)
                (c-token-lexeme tok)
                (c-token-value tok)
                (c-token-span tok)
                (c-token-at-bol? tok)
                (c-token-has-leading-space? tok)
                new-hide-set))

;;; -----------------------------------------------------------------------
;;; 2. PEG-Synthesized c99_raw_token Parser Cache & Diagnostics
;;; -----------------------------------------------------------------------

(define *c99-peg-raw-token-parser* (cons #f '()))

(define (c99-raw-token-parser)
  (or (car *c99-peg-raw-token-parser*)
      (let ((p (c99-peg-parser 'c99_raw_token)))
        (set-car! *c99-peg-raw-token-parser* p)
        p)))

(define (%c-lex-raise-error code fname s-line s-col e-line e-col msg)
  (let* ((sp (make-source-span fname s-line s-col e-line e-col #f (next-source-span-id!)))
         (diag (make-diagnostic 'error code sp msg)))
    (report-diagnostic diag)
    (raise (list 'c99-lex-error code msg sp))))

;;; -----------------------------------------------------------------------
;;; 3. Phase 1: CRLF Normalization, Line Splicing (\\\n) & Coordinate Map
;;; -----------------------------------------------------------------------

(define (%c-normalize-and-map-coords src-text)
  (let* ((n (string-length src-text))
         (cr (integer->char 13))
         (out-len
          (let cloop ((i 0) (k 0))
            (if (>= i n)
                k
                (let ((ch (string-ref src-text i)))
                  (cond
                    ((and (char=? ch #\\)
                          (< (+ i 1) n)
                          (char=? (string-ref src-text (+ i 1)) #\newline))
                     (cloop (+ i 2) k))
                    ((and (char=? ch #\\)
                          (< (+ i 2) n)
                          (char=? (string-ref src-text (+ i 1)) cr)
                          (char=? (string-ref src-text (+ i 2)) #\newline))
                     (cloop (+ i 3) k))
                    ((and (char=? ch cr)
                          (< (+ i 1) n)
                          (char=? (string-ref src-text (+ i 1)) #\newline))
                     (cloop (+ i 2) (+ k 1)))
                    (else
                     (cloop (+ i 1) (+ k 1)))))))))
    (let ((out-str (make-string out-len))
          (line-vec (make-vector (+ out-len 1) 1))
          (col-vec (make-vector (+ out-len 1) 1)))
      (let floo ((i 0) (k 0) (line 1) (col 1))
        (if (>= i n)
            (begin
              (vector-set! line-vec out-len line)
              (vector-set! col-vec out-len col)
              (list out-str line-vec col-vec))
            (let ((ch (string-ref src-text i)))
              (cond
                ((and (char=? ch #\\)
                      (< (+ i 1) n)
                      (char=? (string-ref src-text (+ i 1)) #\newline))
                 (floo (+ i 2) k (+ line 1) 1))
                ((and (char=? ch #\\)
                      (< (+ i 2) n)
                      (char=? (string-ref src-text (+ i 1)) cr)
                      (char=? (string-ref src-text (+ i 2)) #\newline))
                 (floo (+ i 3) k (+ line 1) 1))
                ((and (char=? ch cr)
                      (< (+ i 1) n)
                      (char=? (string-ref src-text (+ i 1)) #\newline))
                 (string-set! out-str k #\newline)
                 (vector-set! line-vec k line)
                 (vector-set! col-vec k col)
                 (floo (+ i 2) (+ k 1) (+ line 1) 1))
                ((char=? ch #\newline)
                 (string-set! out-str k #\newline)
                 (vector-set! line-vec k line)
                 (vector-set! col-vec k col)
                 (floo (+ i 1) (+ k 1) (+ line 1) 1))
                (else
                 (string-set! out-str k ch)
                 (vector-set! line-vec k line)
                 (vector-set! col-vec k col)
                 (floo (+ i 1) (+ k 1) line (+ col 1))))))))))

;;; -----------------------------------------------------------------------
;;; 4. Phase 2: Whitespace & Comment Scanner (at-bol? / has-leading-space?)
;;; -----------------------------------------------------------------------

(define (%c-horiz-ws? ch)
  (let ((code (char->integer ch)))
    (or (= code 32)   ; space
        (= code 9)    ; tab
        (= code 11)   ; vertical tab
        (= code 12)   ; form feed
        (= code 13))))

(define (%c-skip-trivia norm-text norm-len pos line-vec col-vec fname init-at-bol?)
  (let loop ((p pos) (at-bol? init-at-bol?) (has-ws? #f))
    (if (>= p norm-len)
        (list p at-bol? has-ws?)
        (let ((ch (string-ref norm-text p)))
          (cond
            ((%c-horiz-ws? ch)
             (loop (+ p 1) at-bol? #t))
            ((char=? ch #\newline)
             (loop (+ p 1) #t #t))
            ;; Single-line comment // ...
            ((and (char=? ch #\/)
                  (< (+ p 1) norm-len)
                  (char=? (string-ref norm-text (+ p 1)) #\/))
             (let scan-lc ((q (+ p 2)))
               (if (or (>= q norm-len)
                       (char=? (string-ref norm-text q) #\newline))
                   (loop q at-bol? #t)
                   (scan-lc (+ q 1)))))
            ;; Block comment /* ... */
            ((and (char=? ch #\/)
                  (< (+ p 1) norm-len)
                  (char=? (string-ref norm-text (+ p 1)) #\*))
             (let scan-bc ((q (+ p 2)))
               (cond
                 ((>= (+ q 1) norm-len)
                  (%c-lex-raise-error
                   "C99-LEX-001" fname
                   (vector-ref line-vec p) (vector-ref col-vec p)
                   (vector-ref line-vec (+ p 2)) (vector-ref col-vec (+ p 2))
                   "Unterminated block comment /* ... */"))
                 ((and (char=? (string-ref norm-text q) #\*)
                       (char=? (string-ref norm-text (+ q 1)) #\/))
                  (loop (+ q 2) at-bol? #t))
                 (else
                  (scan-bc (+ q 1))))))
            (else
             (list p at-bol? has-ws?)))))))

;;; -----------------------------------------------------------------------
;;; 5. Phase 3: Literal Decoding Helpers (Int, Float, Char, String Escapes)
;;; -----------------------------------------------------------------------

(define (%c-digit-val ch)
  (let ((c (char->integer ch)))
    (cond
      ((and (>= c 48) (<= c 57)) (- c 48))
      ((and (>= c 97) (<= c 102)) (+ 10 (- c 97)))
      ((and (>= c 65) (<= c 70)) (+ 10 (- c 65)))
      (else -1))))

(define (%c-parse-radix-int str start end radix)
  (let loop ((i start) (acc 0))
    (if (>= i end)
        acc
        (let ((d (%c-digit-val (string-ref str i))))
          (loop (+ i 1) (+ (* acc radix) d))))))

(define (%c-strip-int-suffix lexeme)
  (let loop ((end (string-length lexeme)))
    (if (<= end 0)
        0
        (let ((ch (string-ref lexeme (- end 1))))
          (if (or (char=? ch #\u) (char=? ch #\U)
                  (char=? ch #\l) (char=? ch #\L))
              (loop (- end 1))
              end)))))

(define (%c-decode-int-literal lexeme)
  (let ((end (%c-strip-int-suffix lexeme)))
    (cond
      ((and (>= end 2)
            (char=? (string-ref lexeme 0) #\0)
            (or (char=? (string-ref lexeme 1) #\x)
                (char=? (string-ref lexeme 1) #\X)))
       (%c-parse-radix-int lexeme 2 end 16))
      ((and (> end 1) (char=? (string-ref lexeme 0) #\0))
       (%c-parse-radix-int lexeme 1 end 8))
      (else
       (%c-parse-radix-int lexeme 0 end 10)))))

(define (%c-strip-float-suffix lexeme)
  (let ((len (string-length lexeme)))
    (let loop ((end len) (stripped 0))
      (if (or (<= end 0) (>= stripped 2))
          end
          (let ((ch (string-ref lexeme (- end 1))))
            (if (or (char=? ch #\f) (char=? ch #\F)
                    (char=? ch #\l) (char=? ch #\L)
                    (char=? ch #\i) (char=? ch #\I)
                    (char=? ch #\j) (char=? ch #\J))
                (loop (- end 1) (+ stripped 1))
                end))))))

(define (%c-find-char-in-range str ch-a ch-b start end)
  (let loop ((i start))
    (cond
      ((>= i end) #f)
      ((or (char=? (string-ref str i) ch-a)
           (char=? (string-ref str i) ch-b))
       i)
      (else (loop (+ i 1))))))

(define (%c-parse-signed-int str start end)
  (let* ((neg? (and (< start end) (char=? (string-ref str start) #\-)))
         (pos-start (if (and (< start end)
                             (or (char=? (string-ref str start) #\+)
                                 (char=? (string-ref str start) #\-)))
                        (+ start 1)
                        start))
         (mag (%c-parse-radix-int str pos-start end 10)))
    (if neg? (- mag) mag)))

(define (%c-decode-mantissa str start end base)
  (let ((dot-idx (%c-find-char-in-range str #\. #\. start end)))
    (if (not dot-idx)
        (exact->inexact (%c-parse-radix-int str start end base))
        (let* ((int-val (%c-parse-radix-int str start dot-idx base))
               (frac-len (- end (+ dot-idx 1)))
               (frac-int (if (> frac-len 0)
                             (%c-parse-radix-int str (+ dot-idx 1) end base)
                             0))
               (scale (exact->inexact (expt base frac-len))))
          (+ (exact->inexact int-val)
             (/ (exact->inexact frac-int) scale))))))

(define (%c-scale-power val base exp-val)
  (cond
    ((= val 0.0) 0.0)
    ((= exp-val 0) val)
    ((= base 10)
     (cond
       ((> exp-val 308) (* 1e308 2.0))
       ((< exp-val -350) 0.0)
       ((> exp-val 0) (* val (exact->inexact (expt 10 exp-val))))
       ((< exp-val -300)
        (let ((half (exact->inexact (expt 10 150)))
              (rem  (exact->inexact (expt 10 (- (- exp-val) 150)))))
          (/ (/ val half) rem)))
       (else (/ val (exact->inexact (expt 10 (- exp-val)))))))
    (else
     (cond
       ((> exp-val 1024) (* 1e308 2.0))
       ((< exp-val -1100) 0.0)
       ((> exp-val 0) (* val (exact->inexact (expt base exp-val))))
       ((< exp-val -1000)
        (let ((half (exact->inexact (expt base 512)))
              (rem  (exact->inexact (expt base (- (- exp-val) 512)))))
          (/ (/ val half) rem)))
       (else (/ val (exact->inexact (expt base (- exp-val)))))))))

(define (%c-decode-float-literal lexeme)
  (let ((end (%c-strip-float-suffix lexeme)))
    (if (and (>= end 2)
             (char=? (string-ref lexeme 0) #\0)
             (or (char=? (string-ref lexeme 1) #\x)
                 (char=? (string-ref lexeme 1) #\X)))
        (let* ((p-idx (%c-find-char-in-range lexeme #\p #\P 2 end))
               (mant-end (if p-idx p-idx end))
               (mant (%c-decode-mantissa lexeme 2 mant-end 16))
               (exp-val (if p-idx (%c-parse-signed-int lexeme (+ p-idx 1) end) 0)))
          (%c-scale-power mant 2 exp-val))
        (let* ((e-idx (%c-find-char-in-range lexeme #\e #\E 0 end))
               (mant-end (if e-idx e-idx end))
               (mant (%c-decode-mantissa lexeme 0 mant-end 10))
               (exp-val (if e-idx (%c-parse-signed-int lexeme (+ e-idx 1) end) 0)))
          (%c-scale-power mant 10 exp-val)))))

(define (%c-octal-digit? ch)
  (let ((c (char->integer ch)))
    (and (>= c 48) (<= c 55))))

(define (%c-hex-digit? ch)
  (let ((d (%c-digit-val ch)))
    (>= d 0)))

(define (%c-utf8-encode-cp cp)
  (cond
    ((<= cp #x7f) (list (integer->char cp)))
    ((<= cp #x7ff)
     (list (integer->char (bitwise-ior #xc0 (arithmetic-shift cp -6)))
           (integer->char (bitwise-ior #x80 (bitwise-and cp #x3f)))))
    ((<= cp #xffff)
     (list (integer->char (bitwise-ior #xe0 (arithmetic-shift cp -12)))
           (integer->char (bitwise-ior #x80 (bitwise-and (arithmetic-shift cp -6) #x3f)))
           (integer->char (bitwise-ior #x80 (bitwise-and cp #x3f)))))
    (else
     (list (integer->char (bitwise-ior #xf0 (arithmetic-shift cp -18)))
           (integer->char (bitwise-ior #x80 (bitwise-and (arithmetic-shift cp -12) #x3f)))
           (integer->char (bitwise-ior #x80 (bitwise-and (arithmetic-shift cp -6) #x3f)))
           (integer->char (bitwise-ior #x80 (bitwise-and cp #x3f)))))))

(define (%c-parse-ucn str start count end fname sl sc el sc2)
  (if (> (+ start count) end)
      (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                          "Incomplete universal character name")
      (let loop ((i start) (k 0) (acc 0))
        (if (>= k count)
            (if (or (and (>= acc #xd800) (<= acc #xdfff))
                    (> acc #x10ffff))
                (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                    "Invalid Unicode scalar value in universal character name")
                (cons acc (+ start count)))
            (let ((d (%c-digit-val (string-ref str i))))
              (if (< d 0)
                  (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                      "Invalid hex digit in universal character name")
                  (loop (+ i 1) (+ k 1) (+ (* acc 16) d))))))))

(define (%c-decode-escape str idx end fname sl sc el sc2)
  ;; idx points to character right after '\\'
  (if (>= idx end)
      (%c-lex-raise-error "C99-LEX-002" fname sl sc el sc2 "Trailing backslash in literal")
      (let ((c (string-ref str idx)))
        (case c
          ((#\n) (cons #\newline (+ idx 1)))
          ((#\t) (cons #\tab (+ idx 1)))
          ((#\r) (cons (integer->char 13) (+ idx 1)))
          ((#\a) (cons (integer->char 7) (+ idx 1)))
          ((#\b) (cons (integer->char 8) (+ idx 1)))
          ((#\f) (cons (integer->char 12) (+ idx 1)))
          ((#\v) (cons (integer->char 11) (+ idx 1)))
          ((#\\) (cons #\\ (+ idx 1)))
          ((#\') (cons #\' (+ idx 1)))
          ((#\") (cons #\" (+ idx 1)))
          ((#\?) (cons #\? (+ idx 1)))
          ((#\x)
           (if (or (>= (+ idx 1) end) (not (%c-hex-digit? (string-ref str (+ idx 1)))))
               (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                   "Hex escape sequence \\x requires at least one hex digit")
               (let loop ((j (+ idx 1)) (acc 0))
                 (if (and (< j end) (%c-hex-digit? (string-ref str j)))
                     (loop (+ j 1) (+ (* acc 16) (%c-digit-val (string-ref str j))))
                     (cons (integer->char (modulo acc 256)) j)))))
          ((#\u #\U)
           (let ((res (%c-parse-ucn str (+ idx 1) (if (char=? c #\u) 4 8) end fname sl sc el sc2)))
             (cons (list 'ucn (car res)) (cdr res))))
          (else
           (if (%c-octal-digit? c)
               (let loop ((j idx) (cnt 0) (acc 0))
                 (if (and (< j end) (< cnt 3) (%c-octal-digit? (string-ref str j)))
                     (loop (+ j 1) (+ cnt 1)
                           (+ (* acc 8) (%c-digit-val (string-ref str j))))
                     (cons (integer->char (modulo acc 256)) j)))
               (cons c (+ idx 1))))))))

(define (%c-decode-escaped-chars str start end fname sl sc el sc2)
  (let ((nul (integer->char 0)))
    (let loop ((i start) (acc '()))
      (if (>= i end)
          (reverse acc)
          (let ((ch (string-ref str i)))
            (cond
              ((char=? ch nul)
               (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                   "Unexpected NUL byte inside literal"))
              ((char=? ch #\\)
               (let* ((res (%c-decode-escape str (+ i 1) end fname sl sc el sc2))
                      (val (car res)))
                 (if (and (pair? val) (eq? (car val) 'ucn))
                     (let push ((bs (%c-utf8-encode-cp (cadr val))) (a acc))
                       (if (null? bs)
                           (loop (cdr res) a)
                           (push (cdr bs) (cons (car bs) a))))
                     (loop (cdr res) (cons val acc)))))
              (else
               (loop (+ i 1) (cons ch acc)))))))))

(define (%c-lex-char-prefix lexeme)
  (let ((len (string-length lexeme)))
    (if (and (>= len 2)
             (memv (string-ref lexeme 0) '(#\L #\u #\U))
             (char=? (string-ref lexeme 1) #\'))
        (string (string-ref lexeme 0))
        "")))

(define (%c-lex-str-prefix lexeme)
  (let ((len (string-length lexeme)))
    (cond
      ((and (>= len 4)
            (char=? (string-ref lexeme 0) #\u)
            (char=? (string-ref lexeme 1) #\8)
            (char=? (string-ref lexeme 2) #\"))
       "u8")
      ((and (>= len 3)
            (memv (string-ref lexeme 0) '(#\L #\u #\U))
            (char=? (string-ref lexeme 1) #\"))
       (string (string-ref lexeme 0)))
      (else ""))))

(define (%c-decode-char-literal lexeme fname sl sc el sc2)
  (let* ((len (string-length lexeme))
         (pref (%c-lex-char-prefix lexeme))
         (body-start (+ (string-length pref) 1))
         (body-end (- len 1)))
    (if (and (< body-start body-end)
             (char=? (string-ref lexeme body-start) #\\)
             (< (+ body-start 1) body-end)
             (memv (string-ref lexeme (+ body-start 1)) '(#\u #\U)))
        (let* ((ch (string-ref lexeme (+ body-start 1)))
               (res (%c-parse-ucn lexeme (+ body-start 2) (if (char=? ch #\u) 4 8)
                                  body-end fname sl sc el sc2))
               (cp (car res)))
          (if (and (string=? pref "u") (> cp #xffff))
              (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                  "UTF-16 character literal exceeds BMP (0xFFFF)"))
          cp)
        (let ((chars (%c-decode-escaped-chars lexeme body-start body-end fname sl sc el sc2)))
          (if (null? chars)
              0
              (let loop ((cs chars) (acc 0))
                (if (null? cs)
                    (begin
                      (if (and (string=? pref "u") (> acc #xffff))
                          (%c-lex-raise-error "C99-LEX-003" fname sl sc el sc2
                                              "UTF-16 character literal exceeds BMP (0xFFFF)"))
                      acc)
                    (loop (cdr cs) (+ (* acc 256) (char->integer (car cs)))))))))))

(define (%c-decode-string-literal lexeme fname sl sc el sc2)
  (let* ((len (string-length lexeme))
         (pref (%c-lex-str-prefix lexeme))
         (body-start (+ (string-length pref) 1))
         (body-end (- len 1))
         (chars (%c-decode-escaped-chars lexeme body-start body-end fname sl sc el sc2)))
    (list->string chars)))

(define (%c-build-token tag lexeme span at-bol? has-ws? fname)
  (let ((sl (span-start-line span))
        (sc (span-start-col span))
        (el (span-end-line span))
        (ec (span-end-col span)))
    (case tag
      ((kw)
       (make-c-token 'keyword lexeme (string->symbol lexeme) span at-bol? has-ws? '()))
      ((id)
       (make-c-token 'ident lexeme (string->symbol lexeme) span at-bol? has-ws? '()))
      ((int)
       (make-c-token 'int-lit lexeme (%c-decode-int-literal lexeme) span at-bol? has-ws? '()))
      ((flt)
       (make-c-token 'float-lit lexeme (%c-decode-float-literal lexeme) span at-bol? has-ws? '()))
      ((ch)
       (make-c-token 'char-lit lexeme
                     (%c-decode-char-literal lexeme fname sl sc el ec)
                     span at-bol? has-ws? '()))
      ((str)
       (make-c-token 'string-lit lexeme
                     (%c-decode-string-literal lexeme fname sl sc el ec)
                     span at-bol? has-ws? '()))
      ((punct)
       (make-c-token 'punct lexeme lexeme span at-bol? has-ws? '()))
      (else
       (make-c-token 'punct lexeme lexeme span at-bol? has-ws? '())))))

;;; -----------------------------------------------------------------------
;;; 6. Public Entry Points & CPP/PEG Bridge Utilities
;;; -----------------------------------------------------------------------

(define (%c-skip-trivia-inline! text len pos line col fname init-at-bol? out-vec)
  (let loop ((p pos) (ln line) (cl col) (at-bol? init-at-bol?) (has-ws? #f))
    (if (>= p len)
        (begin
          (vector-set! out-vec 0 p)
          (vector-set! out-vec 1 ln)
          (vector-set! out-vec 2 cl)
          (vector-set! out-vec 3 at-bol?)
          (vector-set! out-vec 4 has-ws?))
        (let ((ch (string-ref text p)))
          (cond
            ((%c-horiz-ws? ch)
             (loop (+ p 1) ln (+ cl 1) at-bol? #t))
            ((char=? ch #\newline)
             (loop (+ p 1) (+ ln 1) 1 #t #t))
            ((and (char=? ch #\/)
                  (< (+ p 1) len)
                  (char=? (string-ref text (+ p 1)) #\/))
             (let scan-lc ((q (+ p 2)) (qc (+ cl 2)))
               (if (or (>= q len)
                       (char=? (string-ref text q) #\newline))
                   (loop q ln qc at-bol? #t)
                   (scan-lc (+ q 1) (+ qc 1)))))
            ((and (char=? ch #\/)
                  (< (+ p 1) len)
                  (char=? (string-ref text (+ p 1)) #\*))
             (let scan-bc ((q (+ p 2)) (ql ln) (qc (+ cl 2)))
               (cond
                 ((>= (+ q 1) len)
                  (%c-lex-raise-error
                   "C99-LEX-001" fname ln cl ql qc
                   "Unterminated block comment /* ... */"))
                 ((and (char=? (string-ref text q) #\*)
                       (char=? (string-ref text (+ q 1)) #\/))
                  (loop (+ q 2) ql (+ qc 2) at-bol? #t))
                 ((char=? (string-ref text q) #\newline)
                  (scan-bc (+ q 1) (+ ql 1) 1))
                 (else
                  (scan-bc (+ q 1) ql (+ qc 1))))))
            (else
             (vector-set! out-vec 0 p)
             (vector-set! out-vec 1 ln)
             (vector-set! out-vec 2 cl)
             (vector-set! out-vec 3 at-bol?)
             (vector-set! out-vec 4 has-ws?)))))))

(define (%c-needs-coord-norm? src-text)
  (let ((n (string-length src-text))
        (cr (integer->char 13)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((ch (string-ref src-text i)))
            (cond
              ((char=? ch cr) #t)
              ((and (char=? ch #\\)
                    (< (+ i 1) n)
                    (char=? (string-ref src-text (+ i 1)) #\newline))
               #t)
              (else (loop (+ i 1)))))))))

(define *c-lex-assembler-mode* (cons #f '()))

(define (c-lex-set-assembler-mode! flag)
  (set-car! *c-lex-assembler-mode* (and flag #t)))

(define (c-tokenize-string src-text . maybe-filename)
  (let* ((fname (if (pair? maybe-filename) (car maybe-filename) "<c99-input>"))
         (nul-ch (integer->char 0)))
    (diagnostic-register-source-string! fname src-text)
    (if (not (%c-needs-coord-norm? src-text))
        (let ((norm-len (string-length src-text))
              (triv-vec (make-vector 5 #f))
              (tok-hit (cons #f 0)))
          (let loop ((pos 0) (line 1) (col 1) (init-bol? #t) (acc '()))
            (%c-skip-trivia-inline! src-text norm-len pos line col fname init-bol? triv-vec)
            (let ((tok-pos (vector-ref triv-vec 0))
                  (s-ln (vector-ref triv-vec 1))
                  (s-cl (vector-ref triv-vec 2))
                  (at-bol? (if init-bol? #t (vector-ref triv-vec 3)))
                  (has-ws? (vector-ref triv-vec 4)))
              (if (>= tok-pos norm-len)
                  (let ((eof-sp (make-source-span fname s-ln s-cl s-ln s-cl #f (next-source-span-id!))))
                    (reverse (cons (make-c-token 'eof "" 'eof eof-sp at-bol? has-ws? '()) acc)))
                  (let ((ch (string-ref src-text tok-pos)))
                    (if (char=? ch nul-ch)
                        (%c-lex-raise-error
                         "C99-LEX-003" fname s-ln s-cl s-ln (+ s-cl 1)
                         "Unexpected NUL byte in C99 source")
                        (if (not (%c-scan-raw-token-into! src-text norm-len tok-pos tok-hit))
                            (if (car *c-lex-assembler-mode*)
                                (cond
                                  ((char=? ch #\@)
                                   (let* ((e-cl (+ s-cl 1))
                                          (sp (make-source-span fname s-ln s-cl s-ln e-cl #f (next-source-span-id!)))
                                          (tok (make-c-token 'punct "@" "@" sp at-bol? has-ws? '())))
                                     (loop (+ tok-pos 1) s-ln e-cl #f (cons tok acc))))
                                  ((and (char>=? ch #\0) (char<=? ch #\9))
                                   (let alnum ((q (+ tok-pos 1)))
                                     (if (and (< q norm-len)
                                              (let ((c (string-ref src-text q)))
                                                (or (and (char>=? c #\0) (char<=? c #\9))
                                                    (and (char>=? c #\a) (char<=? c #\z))
                                                    (and (char>=? c #\A) (char<=? c #\Z))
                                                    (char=? c #\_))))
                                         (alnum (+ q 1))
                                         (let* ((e-cl (+ s-cl (- q tok-pos)))
                                                (lx (substring src-text tok-pos q))
                                                (sp (make-source-span fname s-ln s-cl s-ln e-cl #f (next-source-span-id!)))
                                                (tok (make-c-token 'ident lx (string->symbol lx) sp at-bol? has-ws? '())))
                                           (loop q s-ln e-cl #f (cons tok acc))))))
                                  (else
                                   (let ((e-cl (+ s-cl 1)))
                                     (%c-lex-raise-error
                                      "C99-LEX-003" fname s-ln s-cl s-ln e-cl
                                      (string-append "Invalid C99 token starting at '" (string ch) "'")))))
                                (let ((e-cl (+ s-cl 1)))
                                  (if (or (char=? ch #\")
                                          (char=? ch #\')
                                          (and (memv ch '(#\L #\u #\U))
                                               (< (+ tok-pos 1) norm-len)
                                               (or (char=? (string-ref src-text (+ tok-pos 1)) #\")
                                                   (char=? (string-ref src-text (+ tok-pos 1)) #\')))
                                          (and (char=? ch #\u)
                                               (< (+ tok-pos 2) norm-len)
                                               (char=? (string-ref src-text (+ tok-pos 1)) #\8)
                                               (char=? (string-ref src-text (+ tok-pos 2)) #\")))
                                      (%c-lex-raise-error
                                       "C99-LEX-002" fname s-ln s-cl s-ln e-cl
                                       "Unterminated character or string literal")
                                      (%c-lex-raise-error
                                       "C99-LEX-003" fname s-ln s-cl s-ln e-cl
                                       (string-append "Invalid C99 token starting at '" (string ch) "'")))))
                            (let* ((tag (car tok-hit))
                                   (next-pos (cdr tok-hit))
                                   (e-cl (+ s-cl (- next-pos tok-pos)))
                                   (lexeme (substring src-text tok-pos next-pos))
                                   (sp (make-source-span fname s-ln s-cl s-ln e-cl #f (next-source-span-id!)))
                                   (tok (%c-build-token tag lexeme sp at-bol? has-ws? fname)))
                              (loop next-pos s-ln e-cl #f (cons tok acc))))))))))
        (let* ((norm-info (%c-normalize-and-map-coords src-text))
               (norm-text (car norm-info))
               (line-vec  (cadr norm-info))
               (col-vec   (caddr norm-info))
               (norm-len  (string-length norm-text)))
          (let loop ((pos 0) (init-bol? #t) (acc '()))
            (let* ((triv     (%c-skip-trivia norm-text norm-len pos line-vec col-vec fname init-bol?))
                   (tok-pos  (car triv))
                   (at-bol?  (cadr triv))
                   (has-ws?  (caddr triv)))
              (if (>= tok-pos norm-len)
                  (let ((eof-sp (make-source-span fname
                                                  (vector-ref line-vec norm-len)
                                                  (vector-ref col-vec norm-len)
                                                  (vector-ref line-vec norm-len)
                                                  (vector-ref col-vec norm-len)
                                                  #f
                                                  (next-source-span-id!))))
                    (reverse (cons (make-c-token 'eof "" 'eof eof-sp at-bol? has-ws? '()) acc)))
                  (let ((ch (string-ref norm-text tok-pos)))
                    (if (char=? ch nul-ch)
                        (%c-lex-raise-error
                         "C99-LEX-003" fname
                         (vector-ref line-vec tok-pos) (vector-ref col-vec tok-pos)
                         (vector-ref line-vec (+ tok-pos 1)) (vector-ref col-vec (+ tok-pos 1))
                         "Unexpected NUL byte in C99 source")
                        (let ((hit (%c-scan-raw-token norm-text norm-len tok-pos)))
                          (if (not hit)
                              (if (car *c-lex-assembler-mode*)
                                  (cond
                                    ((char=? ch #\@)
                                     (let* ((e-idx (min norm-len (+ tok-pos 1)))
                                            (sp (make-source-span fname
                                                                  (vector-ref line-vec tok-pos)
                                                                  (vector-ref col-vec tok-pos)
                                                                  (vector-ref line-vec e-idx)
                                                                  (vector-ref col-vec e-idx)
                                                                  #f
                                                                  (next-source-span-id!)))
                                            (tok (make-c-token 'punct "@" "@" sp at-bol? has-ws? '())))
                                       (loop (+ tok-pos 1) #f (cons tok acc))))
                                    ((and (char>=? ch #\0) (char<=? ch #\9))
                                     (let alnum ((q (+ tok-pos 1)))
                                       (if (and (< q norm-len)
                                                (let ((c (string-ref norm-text q)))
                                                  (or (and (char>=? c #\0) (char<=? c #\9))
                                                      (and (char>=? c #\a) (char<=? c #\z))
                                                      (and (char>=? c #\A) (char<=? c #\Z))
                                                      (char=? c #\_))))
                                           (alnum (+ q 1))
                                           (let* ((e-idx (min norm-len q))
                                                  (lx (substring norm-text tok-pos q))
                                                  (sp (make-source-span fname
                                                                        (vector-ref line-vec tok-pos)
                                                                        (vector-ref col-vec tok-pos)
                                                                        (vector-ref line-vec e-idx)
                                                                        (vector-ref col-vec e-idx)
                                                                        #f
                                                                        (next-source-span-id!)))
                                                  (tok (make-c-token 'ident lx (string->symbol lx) sp at-bol? has-ws? '())))
                                             (loop q #f (cons tok acc))))))
                                    (else
                                     (let ((s-ln (vector-ref line-vec tok-pos))
                                           (s-cl (vector-ref col-vec tok-pos))
                                           (e-idx (min norm-len (+ tok-pos 1))))
                                       (%c-lex-raise-error
                                        "C99-LEX-003" fname s-ln s-cl
                                        (vector-ref line-vec e-idx) (vector-ref col-vec e-idx)
                                        (string-append "Invalid C99 token starting at '" (string ch) "'")))))
                                  (let ((s-ln (vector-ref line-vec tok-pos))
                                        (s-cl (vector-ref col-vec tok-pos))
                                        (e-idx (min norm-len (+ tok-pos 1))))
                                    (if (or (char=? ch #\")
                                            (char=? ch #\')
                                            (and (memv ch '(#\L #\u #\U))
                                                 (< (+ tok-pos 1) norm-len)
                                                 (or (char=? (string-ref norm-text (+ tok-pos 1)) #\")
                                                     (char=? (string-ref norm-text (+ tok-pos 1)) #\')))
                                            (and (char=? ch #\u)
                                                 (< (+ tok-pos 2) norm-len)
                                                 (char=? (string-ref norm-text (+ tok-pos 1)) #\8)
                                                 (char=? (string-ref norm-text (+ tok-pos 2)) #\")))
                                        (%c-lex-raise-error
                                         "C99-LEX-002" fname s-ln s-cl
                                         (vector-ref line-vec e-idx) (vector-ref col-vec e-idx)
                                         "Unterminated character or string literal")
                                        (%c-lex-raise-error
                                         "C99-LEX-003" fname s-ln s-cl
                                         (vector-ref line-vec e-idx) (vector-ref col-vec e-idx)
                                         (string-append "Invalid C99 token starting at '" (string ch) "'")))))
                              (let* ((tag      (car hit))
                                     (next-pos (cdr hit))
                                     (lexeme   (substring norm-text tok-pos next-pos))
                                     (sp       (make-source-span fname
                                                                 (vector-ref line-vec tok-pos)
                                                                 (vector-ref col-vec tok-pos)
                                                                 (vector-ref line-vec next-pos)
                                                                 (vector-ref col-vec next-pos)
                                                                 #f
                                                                 (next-source-span-id!)))
                                     (tok      (%c-build-token tag lexeme sp at-bol? has-ws? fname)))
                                (loop next-pos #f (cons tok acc))))))))))))))

(define (c-tokenize-file filepath)
  (c-tokenize-string (read-all-file-text filepath) filepath))

(define (%c-byte->octal3-escape code)
  (let* ((d2 (quotient code 64))
         (r2 (modulo code 64))
         (d1 (quotient r2 8))
         (d0 (modulo r2 8)))
    (string #\\
            (integer->char (+ 48 d2))
            (integer->char (+ 48 d1))
            (integer->char (+ 48 d0)))))

(define (%c-escape-byte-for-c code)
  (cond
    ((= code 10) "\\n")
    ((= code 9)  "\\t")
    ((= code 13) "\\r")
    ((= code 92) "\\\\")
    ((= code 34) "\\\"")
    ((or (< code 32) (>= code 127))
     (%c-byte->octal3-escape code))
    (else (string (integer->char code)))))

(define (%c-escape-string-for-c str)
  (let ((n (string-length str)))
    (let loop ((i 0) (parts '()))
      (if (>= i n)
          (apply string-append (reverse parts))
          (let ((code (char->integer (string-ref str i))))
            (loop (+ i 1) (cons (%c-escape-byte-for-c code) parts)))))))

(define (%c-token->decoded-chars tok)
  (let* ((lexeme (c-token-lexeme tok))
         (len (string-length lexeme))
         (pref (%c-lex-str-prefix lexeme))
         (body-start (+ (string-length pref) 1))
         (body-end (if (> len 0) (- len 1) 0))
         (sp (c-token-span tok)))
    (%c-decode-escaped-chars lexeme body-start body-end
                             (span-file sp) (span-start-line sp) (span-start-col sp)
                             (span-end-line sp) (span-end-col sp))))

(define (%c-flatten-char-lists lists-rev)
  (let outer ((ls (reverse lists-rev)) (acc '()))
    (if (null? ls)
        (reverse acc)
        (let inner ((cs (car ls)) (a acc))
          (if (null? cs)
              (outer (cdr ls) a)
              (inner (cdr cs) (cons (car cs) a)))))))

(define (%c-has-adjacent-string-tokens? tokens)
  (let loop ((xs tokens) (prev-str? #f))
    (if (null? xs)
        #f
        (let ((cur-str? (eq? (c-token-kind (car xs)) 'string-lit)))
          (if (and prev-str? cur-str?)
              #t
              (loop (cdr xs) cur-str?))))))

(define (c-concat-adjacent-string-tokens tokens)
  (if (not (%c-has-adjacent-string-tokens? tokens))
      tokens
      (let loop ((rest tokens) (acc '()))
    (cond
      ((null? rest)
       (reverse acc))
      ((eq? (c-token-kind (car rest)) 'string-lit)
       (let ((first-tok (car rest)))
         (if (or (null? (cdr rest))
                 (not (eq? (c-token-kind (cadr rest)) 'string-lit)))
             (loop (cdr rest) (cons first-tok acc))
             (let gather ((cur-rest (cdr rest))
                          (toks (list first-tok))
                          (last-tok first-tok))
               (if (and (pair? cur-rest)
                        (eq? (c-token-kind (car cur-rest)) 'string-lit))
                   (gather (cdr cur-rest)
                           (cons (car cur-rest) toks)
                           (car cur-rest))
                   (let* ((toks-fwd (reverse toks))
                          (pref-box (cons "" '()))
                          (raw-bodies
                           (map (lambda (tk)
                                  (let* ((lx (c-token-lexeme tk))
                                         (pf (%c-lex-str-prefix lx))
                                         (cur-pf (car pref-box))
                                         (sp (c-token-span tk)))
                                    (cond
                                      ((string=? cur-pf "") (set-car! pref-box pf))
                                      ((string=? pf "") #t)
                                      ((string=? cur-pf pf) #t)
                                      (else
                                       (%c-lex-raise-error
                                        "C99-LEX-003" (span-file sp)
                                        (span-start-line sp) (span-start-col sp)
                                        (span-end-line sp) (span-end-col sp)
                                        (string-append "Incompatible string literal prefixes: "
                                                       cur-pf "\"\" and " pf "\"\""))))
                                    (let ((bs (+ (string-length pf) 1))
                                          (be (- (string-length lx) 1)))
                                      (substring lx bs be))))
                                toks-fwd))
                          (char-lists (map %c-token->decoded-chars toks))
                          (merged-chars (%c-flatten-char-lists char-lists))
                          (merged-val (list->string merged-chars))
                          (merged-lex (string-append
                                       (car pref-box)
                                       "\""
                                       (apply string-append raw-bodies)
                                       "\""))
                          (s1 (c-token-span first-tok))
                          (s2 (c-token-span last-tok))
                          (merged-sp (make-source-span
                                      (span-file s1)
                                      (span-start-line s1) (span-start-col s1)
                                      (span-end-line s2) (span-end-col s2)
                                      (span-macro-origin s1)
                                      (next-source-span-id!)))
                          (merged-tok (make-c-token
                                       'string-lit
                                       merged-lex
                                       merged-val
                                       merged-sp
                                       (c-token-at-bol? first-tok)
                                       (c-token-has-leading-space? first-tok)
                                       (c-token-hide-set first-tok))))
                     (loop cur-rest (cons merged-tok acc))))))))
      (else
       (loop (cdr rest) (cons (car rest) acc)))))))

(define (%c-word-like-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 97) (<= c 122))
        (and (>= c 65) (<= c 90))
        (and (>= c 48) (<= c 57))
        (= c 95)
        (= c 36))))

(define (%c-need-token-separator? prev-lex curr-lex)
  (let ((pl (string-length prev-lex))
        (cl (string-length curr-lex)))
    (and (> pl 0)
         (> cl 0)
         (%c-word-like-char? (string-ref prev-lex (- pl 1)))
         (%c-word-like-char? (string-ref curr-lex 0)))))

(define (%c-join-strings parts)
  (let sum-loop ((xs parts) (total 0))
    (if (null? xs)
        (if (= total 0)
            ""
            (let ((out (make-string total)))
              (let copy-outer ((ys parts) (off 0))
                (if (null? ys)
                    out
                    (let* ((s (car ys))
                           (slen (string-length s)))
                      (let copy-inner ((i 0) (o off))
                        (if (< i slen)
                            (begin
                              (string-set! out o (string-ref s i))
                              (copy-inner (+ i 1) (+ o 1)))
                            (copy-outer (cdr ys) o))))))))
        (sum-loop (cdr xs) (+ total (string-length (car xs)))))))

(define (c-tokens->source-string tokens)
  (let sum-loop ((rest tokens) (first? #t) (prev-lex "") (total 0))
    (if (null? rest)
        (if (= total 0)
            ""
            (let ((out (make-string total)))
              (let fill-loop ((rs tokens) (f? #t) (plex "") (off 0))
                (if (null? rs)
                    out
                    (let ((tok (car rs)))
                      (if (eq? (c-token-kind tok) 'eof)
                          (fill-loop (cdr rs) f? plex off)
                          (let* ((lex (c-token-lexeme tok))
                                 (slen (string-length lex))
                                 (off1
                                  (cond
                                    (f? off)
                                    ((c-token-at-bol? tok)
                                     (string-set! out off #\newline)
                                     (+ off 1))
                                    ((or (c-token-has-leading-space? tok)
                                         (%c-need-token-separator? plex lex))
                                     (string-set! out off #\space)
                                     (+ off 1))
                                    (else off))))
                            (let copy-i ((i 0) (o off1))
                              (if (< i slen)
                                  (begin
                                    (string-set! out o (string-ref lex i))
                                    (copy-i (+ i 1) (+ o 1)))
                                  (fill-loop (cdr rs) #f lex o))))))))))
        (let ((tok (car rest)))
          (if (eq? (c-token-kind tok) 'eof)
              (sum-loop (cdr rest) first? prev-lex total)
              (let* ((lex (c-token-lexeme tok))
                     (sep-len (cond
                                (first? 0)
                                ((c-token-at-bol? tok) 1)
                                ((or (c-token-has-leading-space? tok)
                                     (%c-need-token-separator? prev-lex lex))
                                 1)
                                (else 0))))
                (sum-loop (cdr rest) #f lex (+ total (+ sep-len (string-length lex))))))))))
