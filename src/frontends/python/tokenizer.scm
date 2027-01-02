;;; =======================================================================
;;; Python 3.12 Spec-Faithful Tokenizer (Off-Side Rule + PEP 701 f-strings)
;;; Conforms to Python 3.12 Lexical Analysis, PEP 701, DSN-33-11 §4.5 & #1461
;;; Depends on: src/peg/token_runtime.scm (<peg-token>)
;;; Zero external dependencies. Strict Proteus self-hosting Scheme subset.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Constants, Security & Resource Limits (CWE-20 / CWE-400)
;;; -----------------------------------------------------------------------

(define *py-tok-max-tokens* 500000)
(define *py-tok-max-indent-depth* 100)
(define *py-tok-max-bracket-depth* 200)
(define *py-tok-max-fstring-depth* 32)

(define *py312-keywords*
  '("False" "None" "True" "and" "as" "assert" "async" "await"
    "break" "class" "continue" "def" "del" "elif" "else" "except"
    "finally" "for" "from" "global" "if" "import" "in" "is"
    "lambda" "nonlocal" "not" "or" "pass" "raise" "return" "try"
    "while" "with" "yield"))

(define *py312-soft-keywords*
  '("match" "case" "_" "type"))

(define (py312-keyword? s)
  (if (and (string? s) (member s *py312-keywords*)) #t #f))

(define (py312-soft-keyword? s)
  (if (and (string? s) (member s *py312-soft-keywords*)) #t #f))

;;; -----------------------------------------------------------------------
;;; 2. Character Classification Helpers
;;; -----------------------------------------------------------------------

(define (%py-digit? ch)
  (and (char>=? ch #\0) (char<=? ch #\9)))

(define (%py-hex-digit? ch)
  (or (%py-digit? ch)
      (and (char>=? ch #\a) (char<=? ch #\f))
      (and (char>=? ch #\A) (char<=? ch #\F))))

(define (%py-oct-digit? ch)
  (and (char>=? ch #\0) (char<=? ch #\7)))

(define (%py-bin-digit? ch)
  (or (char=? ch #\0) (char=? ch #\1)))

(define (%py-ascii-alpha? ch)
  (or (and (char>=? ch #\a) (char<=? ch #\z))
      (and (char>=? ch #\A) (char<=? ch #\Z))))

(define (%py-ident-start? ch)
  (or (%py-ascii-alpha? ch)
      (char=? ch #\_)
      (>= (char->integer ch) 128)))

(define (%py-ident-cont? ch)
  (or (%py-ident-start? ch)
      (%py-digit? ch)))

(define (%py-ascii-lower ch)
  (if (and (char>=? ch #\A) (char<=? ch #\Z))
      (integer->char (+ (char->integer ch) 32))
      ch))

(define (%py-string-downcase s)
  (let* ((len (string-length s))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (begin
            (string-set! out i (%py-ascii-lower (string-ref s i)))
            (loop (+ i 1)))))))

(define (%py-string-prefix-kind prefix)
  (let ((p (%py-string-downcase prefix)))
    (cond
      ((or (string=? p "f") (string=? p "rf") (string=? p "fr"))
       (if (or (string=? p "rf") (string=? p "fr")) 'fstring-raw 'fstring))
      ((or (string=? p "r") (string=? p "u") (string=? p "b")
           (string=? p "rb") (string=? p "br"))
       (if (or (string=? p "r") (string=? p "rb") (string=? p "br")) 'raw 'plain))
      (else #f))))

(define (%py-matching-close ch)
  (cond
    ((char=? ch #\() #\))
    ((char=? ch #\[) #\])
    ((char=? ch #\{) #\})
    (else #f)))

(define (%py-open-bracket? ch)
  (or (char=? ch #\() (char=? ch #\[) (char=? ch #\{)))

(define (%py-close-bracket? ch)
  (or (char=? ch #\)) (char=? ch #\]) (char=? ch #\})))

(define (%py-op-3? s)
  (if (member s '("..." "<<=" ">>=" "**=" "//=")) #t #f))

(define (%py-op-2? s)
  (if (member s '("==" "!=" "<=" ">=" ":=" "->" "**" "//" "<<" ">>"
                  "+=" "-=" "*=" "/=" "%=" "&=" "|=" "^=" "@="))
      #t
      #f))

(define (%py-op-1? ch)
  (if (member ch '(#\+ #\- #\* #\/ #\% #\@ #\& #\| #\^ #\~ #\< #\> #\=
                   #\( #\) #\[ #\] #\{ #\} #\, #\: #\. #\;))
      #t
      #f))

;;; -----------------------------------------------------------------------
;;; 3. Tokenizer Mutable State
;;; -----------------------------------------------------------------------

;; Vector layout:
;;  0: text
;;  1: length
;;  2: filename
;;  3: pos (char index)
;;  4: line (1-based)
;;  5: col (0-based, matching CPython tokenize.generate_tokens)
;;  6: rev-tokens (list of <peg-token>)
;;  7: token-count
;;  8: indent-stack (list of ints, initially '(0))
;;  9: indent-styles (list of 'none|'space|'tab|'mixed)
;; 10: bracket-stack (list of expected closing chars)
;; 11: at-bol? (#t at start of physical line when outside brackets/fstring)
;; 12: has-logical-tokens? (#t if current logical line has emitted non-trivia tokens)
;; 13: fstring-stack (list of frame vectors)
;; Frame vector layout:
;;  0: quote-char (#\' or #\")
;;  1: triple? (#t / #f)
;;  2: raw? (#t / #f)
;;  3: expr-brace-depth (int: 0 = literal middle, >= 1 = inside {expr})
;;  4: in-format-spec? (#t / #f)
;;  5: saved-bracket-depth (int)
;;  6: format-pending-buf? (#t when inside format spec scanning)
;;  7: format-expr-depth (int: brace depth inside format spec expressions)
;;  8: expr-extra-braces (int: '{' seen inside f-string expr beyond opening '{')
;;  9: expr-parens (int: '(' / '[' seen inside current f-string expr)

(define (%py-st-make text filename)
  (vector text (string-length text) filename 0 1 0 '() 0
          '(0) '(none) '() #t #f '()))

(define (%py-st-text st) (vector-ref st 0))
(define (%py-st-len st) (vector-ref st 1))
(define (%py-st-file st) (vector-ref st 2))
(define (%py-st-pos st) (vector-ref st 3))
(define (%py-st-pos-set! st v) (vector-set! st 3 v))
(define (%py-st-line st) (vector-ref st 4))
(define (%py-st-line-set! st v) (vector-set! st 4 v))
(define (%py-st-col st) (vector-ref st 5))
(define (%py-st-col-set! st v) (vector-set! st 5 v))
(define (%py-st-rev-toks st) (vector-ref st 6))
(define (%py-st-rev-toks-set! st v) (vector-set! st 6 v))
(define (%py-st-tok-count st) (vector-ref st 7))
(define (%py-st-tok-count-set! st v) (vector-set! st 7 v))
(define (%py-st-indents st) (vector-ref st 8))
(define (%py-st-indents-set! st v) (vector-set! st 8 v))
(define (%py-st-istyles st) (vector-ref st 9))
(define (%py-st-istyles-set! st v) (vector-set! st 9 v))
(define (%py-st-brackets st) (vector-ref st 10))
(define (%py-st-brackets-set! st v) (vector-set! st 10 v))
(define (%py-st-at-bol? st) (vector-ref st 11))
(define (%py-st-at-bol?-set! st v) (vector-set! st 11 v))
(define (%py-st-logical? st) (vector-ref st 12))
(define (%py-st-logical?-set! st v) (vector-set! st 12 v))
(define (%py-st-fstack st) (vector-ref st 13))
(define (%py-st-fstack-set! st v) (vector-set! st 13 v))

(define (%py-fs-make qch triple? raw? saved-bdepth)
  (vector qch triple? raw? 0 #f saved-bdepth #f 0 0 0))

(define (%py-fs-qch f) (vector-ref f 0))
(define (%py-fs-triple? f) (vector-ref f 1))
(define (%py-fs-raw? f) (vector-ref f 2))
(define (%py-fs-expr-depth f) (vector-ref f 3))
(define (%py-fs-expr-depth-set! f v) (vector-set! f 3 v))
(define (%py-fs-in-spec? f) (vector-ref f 4))
(define (%py-fs-in-spec?-set! f v) (vector-set! f 4 v))
(define (%py-fs-saved-bdepth f) (vector-ref f 5))
(define (%py-fs-spec-expr-depth f) (vector-ref f 7))
(define (%py-fs-spec-expr-depth-set! f v) (vector-set! f 7 v))

(define (%py-tok-err kind msg line col)
  (list 'err kind msg line col #f))

(define (%py-tok-emit! st kind val start end sline scol eline ecol meta)
  (let ((cnt (%py-st-tok-count st)))
    (if (>= cnt *py-tok-max-tokens*)
        (%py-tok-err 'SyntaxError "token limit exceeded (CWE-400)" sline scol)
        (let ((tok (make-peg-token kind val start end sline scol eline ecol meta)))
          (%py-st-rev-toks-set! st (cons tok (%py-st-rev-toks st)))
          (%py-st-tok-count-set! st (+ cnt 1))
          #t))))

(define (%py-in-fstring-expr? st)
  (let ((fs (%py-st-fstack st)))
    (and (pair? fs)
         (let ((top (car fs)))
           (or (> (%py-fs-spec-expr-depth top) 0)
               (and (> (%py-fs-expr-depth top) 0)
                    (not (%py-fs-in-spec? top))))))))

(define (%py-peek st offset)
  (let ((idx (+ (%py-st-pos st) offset)))
    (if (and (>= idx 0) (< idx (%py-st-len st)))
        (string-ref (%py-st-text st) idx)
        #f)))

(define (%py-advance! st)
  (let* ((pos (%py-st-pos st))
         (txt (%py-st-text st))
         (ch (string-ref txt pos)))
    (%py-st-pos-set! st (+ pos 1))
    (if (char=? ch #\newline)
        (begin
          (%py-st-line-set! st (+ (%py-st-line st) 1))
          (%py-st-col-set! st 0))
        (%py-st-col-set! st (+ (%py-st-col st) 1)))
    ch))

(define (%py-consume-newline! st)
  (let ((ch (%py-peek st 0)))
    (cond
      ((and ch (char=? ch #\return)
            (let ((ch2 (%py-peek st 1))) (and ch2 (char=? ch2 #\newline))))
       (%py-st-pos-set! st (+ (%py-st-pos st) 2))
       (%py-st-line-set! st (+ (%py-st-line st) 1))
       (%py-st-col-set! st 0)
       "\r\n")
      ((and ch (char=? ch #\newline))
       (%py-st-pos-set! st (+ (%py-st-pos st) 1))
       (%py-st-line-set! st (+ (%py-st-line st) 1))
       (%py-st-col-set! st 0)
       "\n")
      ((and ch (char=? ch #\return))
       (%py-st-pos-set! st (+ (%py-st-pos st) 1))
       (%py-st-line-set! st (+ (%py-st-line st) 1))
       (%py-st-col-set! st 0)
       "\r")
      (else ""))))

;;; -----------------------------------------------------------------------
;;; 4. Indentation Handling (Off-Side Rule)
;;; -----------------------------------------------------------------------

(define (%py-handle-bol! st)
  (let ((spos (%py-st-pos st))
        (sline (%py-st-line st)))
    (let loop ((col 0) (spaces 0) (tabs 0))
      (let ((ch (%py-peek st 0)))
        (cond
          ((and ch (char=? ch #\space))
           (%py-advance! st)
           (loop (+ col 1) (+ spaces 1) tabs))
          ((and ch (char=? ch #\tab))
           (%py-advance! st)
           (let ((next-col (* (+ (quotient col 8) 1) 8)))
             (loop next-col spaces (+ tabs 1))))
          ((and ch (= (char->integer ch) 12)) ; formfeed
           (%py-advance! st)
           (loop 0 spaces tabs))
          ;; Blank line (newline or EOF)
          ((or (not ch) (char=? ch #\newline) (char=? ch #\return))
           (%py-st-at-bol?-set! st #t)
           (if ch
               (let* ((nls (%py-st-pos st))
                      (nl (%py-consume-newline! st)))
                 (let ((r (%py-tok-emit! st 'NL nl nls (%py-st-pos st)
                                         sline col sline (+ col (string-length nl)) #f)))
                   (if (eq? r #t) #t r)))
               #t))
          ;; Comment-only line (do not change indentation stack)
          ((char=? ch #\#)
           (let ((cs (%py-st-pos st))
                 (cscol (%py-st-col st)))
             (let cloop ()
               (let ((cc (%py-peek st 0)))
                 (if (and cc (not (char=? cc #\newline)) (not (char=? cc #\return)))
                     (begin (%py-advance! st) (cloop)))))
             (let* ((ce (%py-st-pos st))
                    (cstr (substring (%py-st-text st) cs ce))
                    (r1 (%py-tok-emit! st 'COMMENT cstr cs ce sline cscol sline (%py-st-col st) #f)))
               (if (not (eq? r1 #t))
                   r1
                   (let ((nl (%py-peek st 0)))
                     (if nl
                         (let* ((cend-col (%py-st-col st))
                                (nls (%py-consume-newline! st)))
                           (let ((r2 (%py-tok-emit! st 'NL nls ce (%py-st-pos st)
                                                    sline cend-col sline (+ cend-col (string-length nls)) #f)))
                             (if (eq? r2 #t)
                                 (begin (%py-st-at-bol?-set! st #t) #t)
                                 r2)))
                         (begin (%py-st-at-bol?-set! st #t) #t)))))))
          ;; Non-blank logical line: update indentation stack
          (else
           (%py-st-at-bol?-set! st #f)
           (let* ((style (cond
                           ((and (> spaces 0) (> tabs 0)) 'mixed)
                           ((> tabs 0) 'tab)
                           ((> spaces 0) 'space)
                           (else 'none)))
                  (indents (%py-st-indents st))
                  (top (car indents))
                  (istyles (%py-st-istyles st))
                  (top-style (car istyles)))
             (cond
               ((eq? style 'mixed)
                (%py-tok-err 'TabError "inconsistent use of tabs and spaces in indentation" sline col))
               ((and (not (eq? style 'none))
                     (not (eq? top-style 'none))
                     (not (eq? style top-style))
                     (> col 0)
                     (> top 0))
                (%py-tok-err 'TabError "inconsistent use of tabs and spaces in indentation" sline col))
               ((> col top)
                (if (>= (length indents) *py-tok-max-indent-depth*)
                    (%py-tok-err 'IndentationError "too many levels of indentation (CWE-400)" sline col)
                    (let* ((lex (substring (%py-st-text st) spos (%py-st-pos st)))
                           (r (%py-tok-emit! st 'INDENT lex spos (%py-st-pos st) sline 0 sline col #f)))
                      (if (eq? r #t)
                          (begin
                            (%py-st-indents-set! st (cons col indents))
                            (%py-st-istyles-set! st (cons style istyles))
                            #t)
                          r))))
               ((< col top)
                (let pop-loop ((inds indents) (stys istyles))
                  (cond
                    ((null? inds)
                     (%py-tok-err 'IndentationError "unindent does not match any outer indentation level" sline col))
                    ((= (car inds) col)
                     (%py-st-indents-set! st inds)
                     (%py-st-istyles-set! st stys)
                     #t)
                    ((< (car inds) col)
                     (%py-tok-err 'IndentationError "unindent does not match any outer indentation level" sline col))
                    (else
                     (let ((r (%py-tok-emit! st 'DEDENT "" (%py-st-pos st) (%py-st-pos st) sline col sline col #f)))
                       (if (eq? r #t)
                           (pop-loop (cdr inds) (cdr stys))
                           r))))))
               (else #t)))))))))

;;; -----------------------------------------------------------------------
;;; 5. Number, String, Bytes & PEP 701 f-string Scanners
;;; -----------------------------------------------------------------------

(define (%py-scan-digits-underscores! st pred)
  ;; Scans pred digits separated by single underscores. Returns 'ok | 'empty | 'bad-underscore
  (let ((ch0 (%py-peek st 0)))
    (if (or (not ch0) (not (pred ch0)))
        'empty
        (begin
          (%py-advance! st)
          (let loop ((prev-us? #f))
            (let ((ch (%py-peek st 0)))
              (cond
                ((and ch (pred ch))
                 (%py-advance! st)
                 (loop #f))
                ((and ch (char=? ch #\_))
                 (if prev-us?
                     'bad-underscore
                     (begin
                       (%py-advance! st)
                       (loop #t))))
                (else
                 (if prev-us? 'bad-underscore 'ok)))))))))

(define (%py-scan-number! st)
  (let ((start (%py-st-pos st))
        (sline (%py-st-line st))
        (scol (%py-st-col st))
        (ch0 (%py-peek st 0))
        (ch1 (%py-peek st 1)))
    (cond
      ;; Hex / Oct / Bin integer literals
      ((and ch0 (char=? ch0 #\0) ch1
            (or (char=? ch1 #\x) (char=? ch1 #\X)
                (char=? ch1 #\o) (char=? ch1 #\O)
                (char=? ch1 #\b) (char=? ch1 #\B)))
       (let ((pred (cond
                     ((or (char=? ch1 #\x) (char=? ch1 #\X)) %py-hex-digit?)
                     ((or (char=? ch1 #\o) (char=? ch1 #\O)) %py-oct-digit?)
                     (else %py-bin-digit?))))
         (%py-advance! st)
         (%py-advance! st)
         (let ((res (%py-scan-digits-underscores! st pred)))
           (if (eq? res 'ok)
               (let* ((end (%py-st-pos st))
                      (lex (substring (%py-st-text st) start end)))
                 (%py-st-logical?-set! st #t)
                 (%py-tok-emit! st 'NUMBER lex start end sline scol (%py-st-line st) (%py-st-col st) #f))
               (%py-tok-err 'SyntaxError "invalid numeric literal" sline scol)))))
      ;; Decimal integer, float, or imaginary literal
      (else
       (let ((leading-dot? (and ch0 (char=? ch0 #\.)))
             (all-zero-int? #t)
             (int-ok? #t))
         (if (not leading-dot?)
             (begin
               (if (not (char=? ch0 #\0)) (set! all-zero-int? #f))
               (let loop ((prev-us? #f) (first? #t))
                 (let ((ch (%py-peek st 0)))
                   (cond
                     ((and ch (%py-digit? ch))
                      (if (not (char=? ch #\0)) (set! all-zero-int? #f))
                      (%py-advance! st)
                      (loop #f #f))
                     ((and ch (char=? ch #\_))
                      (if prev-us?
                          (set! int-ok? #f)
                          (begin (%py-advance! st) (loop #t #f))))
                     (else
                      (if prev-us? (set! int-ok? #f))))))))
         (if (not int-ok?)
             (%py-tok-err 'SyntaxError "invalid decimal literal" sline scol)
             (let ((is-float? #f)
                   (frac-ok? #t)
                   (exp-ok? #t))
               (if (let ((c (%py-peek st 0))) (and c (char=? c #\.)))
                   (begin
                     (set! is-float? #t)
                     (%py-advance! st)
                     (let ((fr (%py-scan-digits-underscores! st %py-digit?)))
                       (cond
                         ((eq? fr 'bad-underscore) (set! frac-ok? #f))
                         ((and leading-dot? (eq? fr 'empty)) (set! frac-ok? #f))))))
               (if (and frac-ok?
                        (let ((c (%py-peek st 0))) (and c (or (char=? c #\e) (char=? c #\E)))))
                   (begin
                     (set! is-float? #t)
                     (%py-advance! st)
                     (let ((sc (%py-peek st 0)))
                       (if (and sc (or (char=? sc #\+) (char=? sc #\-)))
                           (%py-advance! st)))
                     (if (not (eq? (%py-scan-digits-underscores! st %py-digit?) 'ok))
                         (set! exp-ok? #f))))
               (let ((is-imag? (let ((c (%py-peek st 0))) (and c (or (char=? c #\j) (char=? c #\J))))))
                 (if is-imag? (%py-advance! st))
                 (let* ((end (%py-st-pos st))
                        (lex (substring (%py-st-text st) start end)))
                   (cond
                     ((or (not frac-ok?) (not exp-ok?))
                      (%py-tok-err 'SyntaxError "invalid floating-point literal" sline scol))
                     ((and (not leading-dot?) (not is-float?) (not is-imag?)
                           (char=? ch0 #\0) (> (string-length lex) 1) (not all-zero-int?))
                      (%py-tok-err 'SyntaxError "leading zeros in decimal integer literals are not permitted" sline scol))
                     (else
                      (%py-st-logical?-set! st #t)
                      (%py-tok-emit! st 'NUMBER lex start end sline scol (%py-st-line st) (%py-st-col st) #f))))))))))))

(define (%py-triple-quote? st qch)
  (let ((c0 (%py-peek st 0))
        (c1 (%py-peek st 1))
        (c2 (%py-peek st 2)))
    (and c0 c1 c2 (char=? c0 qch) (char=? c1 qch) (char=? c2 qch))))

(define (%py-scan-string! st start sline scol prefix-str)
  (let* ((qch (%py-peek st 0))
         (triple? (%py-triple-quote? st qch)))
    (if triple?
        (begin (%py-advance! st) (%py-advance! st) (%py-advance! st))
        (%py-advance! st))
    (let loop ()
      (let ((ch (%py-peek st 0)))
        (cond
          ((not ch)
           (%py-tok-err 'SyntaxError "unterminated string literal" sline scol))
          ((and (not triple?) (or (char=? ch #\newline) (char=? ch #\return)))
           (%py-tok-err 'SyntaxError "unterminated string literal (newline)" sline scol))
          ((char=? ch #\\)
           (%py-advance! st)
           (let ((esc (%py-peek st 0)))
             (if esc
                 (begin
                   (if (or (char=? esc #\return) (char=? esc #\newline))
                       (%py-consume-newline! st)
                       (%py-advance! st))
                   (loop))
                 (%py-tok-err 'SyntaxError "unterminated string literal after backslash" sline scol))))
          ((char=? ch qch)
           (if triple?
               (if (%py-triple-quote? st qch)
                   (begin
                     (%py-advance! st) (%py-advance! st) (%py-advance! st)
                     (let* ((end (%py-st-pos st))
                            (lex (substring (%py-st-text st) start end)))
                       (%py-st-logical?-set! st #t)
                       (%py-tok-emit! st 'STRING lex start end sline scol (%py-st-line st) (%py-st-col st) prefix-str)))
                   (begin (%py-advance! st) (loop)))
               (begin
                 (%py-advance! st)
                 (let* ((end (%py-st-pos st))
                        (lex (substring (%py-st-text st) start end)))
                   (%py-st-logical?-set! st #t)
                   (%py-tok-emit! st 'STRING lex start end sline scol (%py-st-line st) (%py-st-col st) prefix-str)))))
          ((or (char=? ch #\return) (char=? ch #\newline))
           (%py-consume-newline! st)
           (loop))
          (else
           (%py-advance! st)
           (loop)))))))

(define (%py-start-fstring! st start sline scol prefix-str raw?)
  (let ((fs (%py-st-fstack st)))
    (if (>= (length fs) *py-tok-max-fstring-depth*)
        (%py-tok-err 'SyntaxError "f-string nesting depth exceeded (CWE-400)" sline scol)
        (let* ((qch (%py-peek st 0))
               (triple? (%py-triple-quote? st qch)))
          (if triple?
              (begin (%py-advance! st) (%py-advance! st) (%py-advance! st))
              (%py-advance! st))
          (let* ((end (%py-st-pos st))
                 (lex (substring (%py-st-text st) start end))
                 (r (%py-tok-emit! st 'FSTRING_START lex start end sline scol (%py-st-line st) (%py-st-col st) prefix-str)))
            (if (not (eq? r #t))
                r
                (begin
                  (%py-st-logical?-set! st #t)
                  (%py-st-fstack-set! st (cons (%py-fs-make qch triple? raw? (length (%py-st-brackets st))) fs))
                  #t)))))))

;; PEP 701 FSTRING_MIDDLE scanner matching CPython 3.12 tokenize.generate_tokens:
;;  - '{{' emits FSTRING_MIDDLE ending with single '{' and skips the second '{'.
;;  - '}}' emits FSTRING_MIDDLE ending with single '}' and skips the second '}'.
;;  - Single '{' flushes any non-empty middle, emits OP '{', and enters expr mode.
;;  - Inside format spec, single '}' flushes middle, emits OP '}', exits spec & expr.
;;  - Outside format spec, single '}' raises SyntaxError; matching quote emits FSTRING_END.
(define (%py-scan-fstring-middle! st)
  (let* ((frame (car (%py-st-fstack st)))
         (qch (%py-fs-qch frame))
         (triple? (%py-fs-triple? frame))
         (in-spec? (%py-fs-in-spec? frame))
         (seg-start (%py-st-pos st))
         (seg-sline (%py-st-line st))
         (seg-scol (%py-st-col st)))
    (let ((flush-seg
           (lambda (end-pos eline ecol)
             (if (> end-pos seg-start)
                 (%py-tok-emit! st 'FSTRING_MIDDLE
                                (substring (%py-st-text st) seg-start end-pos)
                                seg-start end-pos seg-sline seg-scol eline ecol #f)
                 #t))))
      (let loop ()
        (let ((ch (%py-peek st 0)))
          (cond
            ((not ch)
             (%py-tok-err 'SyntaxError "unterminated f-string literal" seg-sline seg-scol))
            ((and (not triple?) (not in-spec?) (or (char=? ch #\newline) (char=? ch #\return)))
             (%py-tok-err 'SyntaxError "unterminated f-string literal (newline)" seg-sline seg-scol))
            ((char=? ch #\{)
             (let ((next-ch (%py-peek st 1)))
               (if (and next-ch (char=? next-ch #\{))
                   ;; Escaped '{{': include first '{' in FSTRING_MIDDLE, skip second '{'
                   (begin
                     (%py-advance! st)
                     (let* ((mid-end (%py-st-pos st))
                            (mid-el (%py-st-line st))
                            (mid-ec (%py-st-col st))
                            (r (flush-seg mid-end mid-el mid-ec)))
                       (if (not (eq? r #t))
                           r
                           (begin (%py-advance! st) #t))))
                   ;; Expression start '{'
                   (let ((r (flush-seg (%py-st-pos st) (%py-st-line st) (%py-st-col st))))
                     (if (not (eq? r #t))
                         r
                         (let* ((os (%py-st-pos st))
                                (ol (%py-st-line st))
                                (oc (%py-st-col st)))
                           (%py-advance! st)
                           (let ((r2 (%py-tok-emit! st 'OP "{" os (%py-st-pos st) ol oc (%py-st-line st) (%py-st-col st) #f)))
                             (if (not (eq? r2 #t))
                                 r2
                                 (begin
                                   (if in-spec?
                                       (%py-fs-spec-expr-depth-set! frame (+ (%py-fs-spec-expr-depth frame) 1))
                                       (%py-fs-expr-depth-set! frame (+ (%py-fs-expr-depth frame) 1)))
                                   #t)))))))))
            ((char=? ch #\})
             (if in-spec?
                 (let ((r (flush-seg (%py-st-pos st) (%py-st-line st) (%py-st-col st))))
                   (if (not (eq? r #t))
                       r
                       (let* ((os (%py-st-pos st))
                              (ol (%py-st-line st))
                              (oc (%py-st-col st)))
                         (%py-advance! st)
                         (let ((r2 (%py-tok-emit! st 'OP "}" os (%py-st-pos st) ol oc (%py-st-line st) (%py-st-col st) #f)))
                           (if (not (eq? r2 #t))
                               r2
                               (begin
                                 (%py-fs-in-spec?-set! frame #f)
                                 (%py-fs-expr-depth-set! frame 0)
                                 #t))))))
                 (let ((next-ch (%py-peek st 1)))
                   (if (and next-ch (char=? next-ch #\}))
                       ;; Escaped '}}': include first '}' in FSTRING_MIDDLE, skip second '}'
                       (begin
                         (%py-advance! st)
                         (let* ((mid-end (%py-st-pos st))
                                (mid-el (%py-st-line st))
                                (mid-ec (%py-st-col st))
                                (r (flush-seg mid-end mid-el mid-ec)))
                           (if (not (eq? r #t))
                               r
                               (begin (%py-advance! st) #t))))
                       (%py-tok-err 'SyntaxError "f-string: single '}' is not allowed" (%py-st-line st) (%py-st-col st))))))
            ((char=? ch qch)
             (if (and (not in-spec?)
                      (or (not triple?) (%py-triple-quote? st qch)))
                 (let ((r (flush-seg (%py-st-pos st) (%py-st-line st) (%py-st-col st))))
                   (if (not (eq? r #t))
                       r
                       (let* ((es (%py-st-pos st))
                              (el (%py-st-line st))
                              (ec (%py-st-col st)))
                         (if triple?
                             (begin (%py-advance! st) (%py-advance! st) (%py-advance! st))
                             (%py-advance! st))
                         (let ((r2 (%py-tok-emit! st 'FSTRING_END
                                                  (substring (%py-st-text st) es (%py-st-pos st))
                                                  es (%py-st-pos st) el ec (%py-st-line st) (%py-st-col st) #f)))
                           (if (not (eq? r2 #t))
                               r2
                               (begin
                                 (%py-st-fstack-set! st (cdr (%py-st-fstack st)))
                                 #t))))))
                 (begin (%py-advance! st) (loop))))
            ((char=? ch #\\)
             (%py-advance! st)
             (let ((esc (%py-peek st 0)))
               (if esc
                   (begin
                     (if (or (char=? esc #\return) (char=? esc #\newline))
                         (%py-consume-newline! st)
                         (%py-advance! st))
                     (loop))
                   (%py-tok-err 'SyntaxError "unterminated f-string after backslash" seg-sline seg-scol))))
            ((or (char=? ch #\return) (char=? ch #\newline))
             (%py-consume-newline! st)
             (loop))
            (else
             (%py-advance! st)
             (loop))))))))

;;; -----------------------------------------------------------------------
;;; 6. Main Tokenization Loop
;;; -----------------------------------------------------------------------

(define (%py-scan-name-or-prefixed-string! st)
  (let ((start (%py-st-pos st))
        (sline (%py-st-line st))
        (scol (%py-st-col st)))
    (let loop ()
      (let ((ch (%py-peek st 0)))
        (if (and ch (%py-ident-cont? ch))
            (begin (%py-advance! st) (loop)))))
    (let* ((end (%py-st-pos st))
           (lex (substring (%py-st-text st) start end))
           (next-ch (%py-peek st 0)))
      (if (and next-ch (or (char=? next-ch #\') (char=? next-ch #\")))
          (let ((pkind (%py-string-prefix-kind lex)))
            (cond
              ((eq? pkind 'fstring)
               (%py-start-fstring! st start sline scol lex #f))
              ((eq? pkind 'fstring-raw)
               (%py-start-fstring! st start sline scol lex #t))
              ((or (eq? pkind 'plain) (eq? pkind 'raw))
               (%py-scan-string! st start sline scol lex))
              (else
               (%py-st-logical?-set! st #t)
               (%py-tok-emit! st 'NAME lex start end sline scol (%py-st-line st) (%py-st-col st) #f))))
          (begin
            (%py-st-logical?-set! st #t)
            (%py-tok-emit! st 'NAME lex start end sline scol (%py-st-line st) (%py-st-col st) #f))))))

(define (%py-scan-operator! st)
  (let* ((start (%py-st-pos st))
         (sline (%py-st-line st))
         (scol (%py-st-col st))
         (c0 (%py-peek st 0))
         (c1 (%py-peek st 1))
         (c2 (%py-peek st 2))
         (s3 (if (and c0 c1 c2) (string c0 c1 c2) ""))
         (s2 (if (and c0 c1) (string c0 c1) ""))
         (in-fexpr? (%py-in-fstring-expr? st))
         (fs (%py-st-fstack st)))
    (cond
      ((%py-op-3? s3)
       (%py-advance! st) (%py-advance! st) (%py-advance! st)
       (%py-st-logical?-set! st #t)
       (%py-tok-emit! st 'OP s3 start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f))
      ((%py-op-2? s2)
       (%py-advance! st) (%py-advance! st)
       (%py-st-logical?-set! st #t)
       (%py-tok-emit! st 'OP s2 start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f))
      ;; '!' is valid inside PEP 701 f-string expressions for !r / !s / !a conversions
      ((and (char=? c0 #\!) in-fexpr?)
       (%py-advance! st)
       (%py-tok-emit! st 'OP "!" start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f))
      ;; Handle '{', '}', ':' specially when inside an f-string expression
      ((and in-fexpr? (char=? c0 #\{))
       (let ((bstack (%py-st-brackets st)))
         (if (>= (length bstack) *py-tok-max-bracket-depth*)
             (%py-tok-err 'SyntaxError "bracket nesting depth exceeded (CWE-400)" sline scol)
             (begin
               (%py-advance! st)
               (%py-st-brackets-set! st (cons #\} bstack))
               (%py-tok-emit! st 'OP "{" start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f)))))
      ((and in-fexpr? (char=? c0 #\}))
       (let ((top (car fs))
             (bstack (%py-st-brackets st)))
         (if (> (length bstack) (%py-fs-saved-bdepth top))
             (if (char=? (car bstack) #\})
                 (begin
                   (%py-advance! st)
                   (%py-st-brackets-set! st (cdr bstack))
                   (%py-tok-emit! st 'OP "}" start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f))
                 (%py-tok-err 'SyntaxError "closing parenthesis '}' does not match opening bracket" sline scol))
             (begin
               (%py-advance! st)
               (let ((r (%py-tok-emit! st 'OP "}" start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f)))
                 (if (not (eq? r #t))
                     r
                     (begin
                       (if (> (%py-fs-spec-expr-depth top) 0)
                           (%py-fs-spec-expr-depth-set! top (- (%py-fs-spec-expr-depth top) 1))
                           (%py-fs-expr-depth-set! top (- (%py-fs-expr-depth top) 1)))
                       #t)))))))
      ((and in-fexpr? (char=? c0 #\:)
            (let ((top (car fs)))
              (and (= (%py-fs-spec-expr-depth top) 0)
                   (= (%py-fs-expr-depth top) 1)
                   (= (length (%py-st-brackets st)) (%py-fs-saved-bdepth top)))))
       (let ((top (car fs)))
         (%py-advance! st)
         (let ((r (%py-tok-emit! st 'OP ":" start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f)))
           (if (not (eq? r #t))
               r
               (begin
                 (%py-fs-in-spec?-set! top #t)
                 #t)))))
      ;; Standard open/close brackets
      ((%py-open-bracket? c0)
       (let ((bstack (%py-st-brackets st)))
         (if (>= (length bstack) *py-tok-max-bracket-depth*)
             (%py-tok-err 'SyntaxError "bracket nesting depth exceeded (CWE-400)" sline scol)
             (begin
               (%py-advance! st)
               (%py-st-brackets-set! st (cons (%py-matching-close c0) bstack))
               (%py-st-logical?-set! st #t)
               (%py-tok-emit! st 'OP (string c0) start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f)))))
      ((%py-close-bracket? c0)
       (let ((bstack (%py-st-brackets st)))
         (cond
           ((null? bstack)
            (%py-tok-err 'SyntaxError "unmatched closing bracket" sline scol))
           ((not (char=? (car bstack) c0))
            (%py-tok-err 'SyntaxError "closing bracket does not match opening bracket" sline scol))
           (else
            (%py-advance! st)
            (%py-st-brackets-set! st (cdr bstack))
            (%py-st-logical?-set! st #t)
            (%py-tok-emit! st 'OP (string c0) start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f)))))
      ((%py-op-1? c0)
       (%py-advance! st)
       (%py-st-logical?-set! st #t)
       (%py-tok-emit! st 'OP (string c0) start (%py-st-pos st) sline scol (%py-st-line st) (%py-st-col st) #f))
      (else
       (%py-tok-err 'SyntaxError "invalid character in input" sline scol)))))

(define (%py-finalize-eof! st)
  (cond
    ((pair? (%py-st-fstack st))
     (%py-tok-err 'SyntaxError "unterminated f-string literal at EOF" (%py-st-line st) (%py-st-col st)))
    ((pair? (%py-st-brackets st))
     (%py-tok-err 'SyntaxError "unclosed bracket at EOF" (%py-st-line st) (%py-st-col st)))
    (else
     (let ((r1 (if (%py-st-logical? st)
                   (%py-tok-emit! st 'NEWLINE "" (%py-st-pos st) (%py-st-pos st)
                                  (%py-st-line st) (%py-st-col st) (%py-st-line st) (%py-st-col st) #f)
                   #t)))
       (if (not (eq? r1 #t))
           r1
           (let unwind ((inds (%py-st-indents st)))
             (if (and (pair? inds) (> (car inds) 0))
                 (let ((r (%py-tok-emit! st 'DEDENT "" (%py-st-pos st) (%py-st-pos st)
                                         (%py-st-line st) 0 (%py-st-line st) 0 #f)))
                   (if (eq? r #t)
                       (unwind (cdr inds))
                       r))
                 (let ((r2 (%py-tok-emit! st 'ENDMARKER "" (%py-st-pos st) (%py-st-pos st)
                                          (%py-st-line st) 0 (%py-st-line st) 0 #f)))
                   (if (eq? r2 #t)
                       (list 'ok (list->vector (reverse (%py-st-rev-toks st))))
                       r2)))))))))

(define (%py-check-nul-byte text)
  (let ((len (string-length text)))
    (let loop ((i 0) (line 1) (col 0))
      (if (>= i len)
          #t
          (let ((ch (string-ref text i)))
            (cond
              ((= (char->integer ch) 0)
               (%py-tok-err 'SyntaxError "source code string cannot contain null bytes" line col))
              ((char=? ch #\newline)
               (loop (+ i 1) (+ line 1) 0))
              (else
               (loop (+ i 1) line (+ col 1)))))))))

(define (%py-strip-bom text)
  (let ((len (string-length text)))
    (cond
      ((and (>= len 1) (= (char->integer (string-ref text 0)) #xFEFF))
       (substring text 1 len))
      ((and (>= len 3)
            (= (char->integer (string-ref text 0)) #xEF)
            (= (char->integer (string-ref text 1)) #xBB)
            (= (char->integer (string-ref text 2)) #xBF))
       (substring text 3 len))
      (else text))))

;;; -----------------------------------------------------------------------
;;; 7. Public API
;;; -----------------------------------------------------------------------

(define (py312-tokenize-raw raw-text filename)
  (if (not (string? raw-text))
      (%py-tok-err 'SyntaxError "expected source text string" 1 0)
      (let ((nul-check (%py-check-nul-byte raw-text)))
        (if (not (eq? nul-check #t))
            nul-check
            (let* ((text (%py-strip-bom raw-text))
                   (st (%py-st-make text filename)))
              (let loop ()
                (let ((ch (%py-peek st 0)))
                  (cond
                    ((not ch)
                     (%py-finalize-eof! st))
                    ;; Inside f-string literal or format-spec text mode
                    ((and (pair? (%py-st-fstack st)) (not (%py-in-fstring-expr? st)))
                     (let ((r (%py-scan-fstring-middle! st)))
                       (if (eq? r #t) (loop) r)))
                    ;; Start of physical line outside brackets/f-string expressions
                    ((and (%py-st-at-bol? st)
                          (null? (%py-st-brackets st))
                          (null? (%py-st-fstack st)))
                     (let ((r (%py-handle-bol! st)))
                       (if (eq? r #t) (loop) r)))
                    ;; Horizontal whitespace
                    ((or (char=? ch #\space) (char=? ch #\tab) (= (char->integer ch) 12))
                     (%py-advance! st)
                     (loop))
                    ;; Explicit line continuation: backslash followed by newline
                    ((char=? ch #\\)
                     (%py-advance! st)
                     (let ((next-ch (%py-peek st 0)))
                       (if (and next-ch (or (char=? next-ch #\newline) (char=? next-ch #\return)))
                           (begin (%py-consume-newline! st) (loop))
                           (%py-tok-err 'SyntaxError "unexpected character after line continuation character"
                                        (%py-st-line st) (%py-st-col st)))))
                    ;; Comment
                    ((char=? ch #\#)
                     (let ((cs (%py-st-pos st))
                           (cl (%py-st-line st))
                           (cc (%py-st-col st)))
                       (let cloop ()
                         (let ((c (%py-peek st 0)))
                           (if (and c (not (char=? c #\newline)) (not (char=? c #\return)))
                               (begin (%py-advance! st) (cloop)))))
                       (let* ((ce (%py-st-pos st))
                              (r (%py-tok-emit! st 'COMMENT (substring text cs ce) cs ce cl cc cl (%py-st-col st) #f)))
                         (if (eq? r #t) (loop) r))))
                    ;; Newline (logical NEWLINE vs implicit NL inside brackets/f-string expr)
                    ((or (char=? ch #\newline) (char=? ch #\return))
                     (let ((ns (%py-st-pos st))
                           (nl-line (%py-st-line st))
                           (nl-col (%py-st-col st))
                           (nl-str (%py-consume-newline! st)))
                       (if (or (pair? (%py-st-brackets st)) (pair? (%py-st-fstack st)))
                           (let ((r (%py-tok-emit! st 'NL nl-str ns (%py-st-pos st)
                                                   nl-line nl-col nl-line (+ nl-col (string-length nl-str)) #f)))
                             (if (eq? r #t) (loop) r))
                           (let ((kind (if (%py-st-logical? st) 'NEWLINE 'NL)))
                             (%py-st-logical?-set! st #f)
                             (%py-st-at-bol?-set! st #t)
                             (let ((r (%py-tok-emit! st kind nl-str ns (%py-st-pos st)
                                                     nl-line nl-col nl-line (+ nl-col (string-length nl-str)) #f)))
                               (if (eq? r #t) (loop) r))))))
                    ;; String literal
                    ((or (char=? ch #\') (char=? ch #\"))
                     (let ((r (%py-scan-string! st (%py-st-pos st) (%py-st-line st) (%py-st-col st) "")))
                       (if (eq? r #t) (loop) r)))
                    ;; Number literal (or dot followed by digit)
                    ((or (%py-digit? ch)
                         (and (char=? ch #\.)
                              (let ((n (%py-peek st 1))) (and n (%py-digit? n)))))
                     (let ((r (%py-scan-number! st)))
                       (if (eq? r #t) (loop) r)))
                    ;; Identifier or prefixed string/f-string
                    ((%py-ident-start? ch)
                     (let ((r (%py-scan-name-or-prefixed-string! st)))
                       (if (eq? r #t) (loop) r)))
                    ;; Operators & delimiters
                    (else
                     (let ((r (%py-scan-operator! st)))
                       (if (eq? r #t) (loop) r)))))))))))

(define (py312-strip-trivia-tokens token-vec)
  (let* ((len (vector-length token-vec)))
    (let loop ((i 0) (acc '()))
      (if (>= i len)
          (list->vector (reverse acc))
          (let* ((tok (vector-ref token-vec i))
                 (k (peg-token-kind tok)))
            (if (or (eq? k 'NL) (eq? k 'COMMENT))
                (loop (+ i 1) acc)
                (loop (+ i 1) (cons tok acc))))))))

(define (py312-tokenize-file-text text filename)
  (let ((res (py312-tokenize-raw text filename)))
    (if (and (pair? res) (eq? (car res) 'ok))
        (list 'ok (py312-strip-trivia-tokens (cadr res)))
        res)))

(define (py312-tokenize text)
  (py312-tokenize-file-text text "<python>"))
