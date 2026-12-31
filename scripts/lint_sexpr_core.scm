;;; =======================================================================
;;; Proteus S-Expression Parenthesis Depth & Self-Hosting Syntax Linter Core
;;; Conforms to Issue #1109, Issue #628, and DSN-33 Architecture Specification.
;;; Zero-dependency R7RS / Proteus Scheme implementation using O(N) bytevector
;;; scanning, CWE-22 path normalization, CWE-400 size caps, and CWE-674 depth
;;; bounds. Must conform strictly to Proteus self-hosting AOT subset rules.
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file))
  (else))

;;; -----------------------------------------------------------------------
;;; §1. Constants & Limits (CWE-400 / CWE-674)
;;; -----------------------------------------------------------------------

(define *lint-max-file-bytes* 67108864)   ; 64 MiB per-file safety limit
(define *lint-max-nesting-depth* 1024)    ; CWE-674 max paren/AST recursion depth

(define *compiler-path-prefixes*
  '("src/core/"
    "src/frontends/scheme/"
    "src/lir/"
    "src/backends/"
    "compiler/"
    "frontend/"
    "middleend/"
    "lir/"
    "backend/"
    "lib/proteus/synapse/passes/"))

(define *opaque-special-heads*
  '("quote"
    "define-syntax"
    "syntax-rules"
    "define-language"
    "define-value-repr"
    "define-mem-check"
    "define-record-type"
    "define-attopass-suite"
    "define/total"
    "define-theorem"
    "%declare-extern-identifiers"
    "declare"
    "import"
    "export"))

;;; -----------------------------------------------------------------------
;;; §2. LintError Representation & Formatting
;;; -----------------------------------------------------------------------

(define (make-lint-error filepath line col message line-text)
  (vector 'lint-error filepath line col message line-text))

(define (lint-error? obj)
  (and (vector? obj)
       (= (vector-length obj) 6)
       (eq? (vector-ref obj 0) 'lint-error)))

(define (lint-error-filepath e) (vector-ref e 1))
(define (lint-error-line e) (vector-ref e 2))
(define (lint-error-col e) (vector-ref e 3))
(define (lint-error-message e) (vector-ref e 4))
(define (lint-error-line-text e) (vector-ref e 5))

(define (%lint-ws-rstrip-byte? b)
  (or (= b 32) (= b 9) (= b 10) (= b 13) (= b 11) (= b 12)))

(define (%lint-rstrip str)
  (let* ((bv (string->utf8 str))
         (n (bytevector-length bv)))
    (let loop ((end n))
      (if (and (> end 0) (%lint-ws-rstrip-byte? (bytevector-u8-ref bv (- end 1))))
          (loop (- end 1))
          (if (= end n)
              str
              (utf8->string (bytevector-copy bv 0 end)))))))

(define (%lint-spaces count)
  (if (<= count 0)
      ""
      (utf8->string (make-bytevector count 32))))

(define (format-lint-error err)
  (let* ((base (string-append
                 (lint-error-filepath err)
                 ":"
                 (number->string (lint-error-line err))
                 ":"
                 (number->string (lint-error-col err))
                 ": error: "
                 (lint-error-message err)))
         (ltxt (lint-error-line-text err)))
    (if (and (string? ltxt) (> (string-length ltxt) 0))
        (let* ((trimmed (%lint-rstrip ltxt))
               (col (lint-error-col err))
               (pad (if (> col 1) (- col 1) 0)))
          (string-append base "\n    " trimmed "\n    " (%lint-spaces pad) "^"))
        base)))

;;; -----------------------------------------------------------------------
;;; §3. Small String / Bytevector Utilities (O(N), Binary Arith Only)
;;; -----------------------------------------------------------------------

(define (%lint-string-has-nul? s)
  (let* ((bv (string->utf8 s))
         (n (bytevector-length bv)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((= (bytevector-u8-ref bv i) 0) #t)
        (else (loop (+ i 1)))))))

(define (%lint-bv-startswith? bv prefix-str)
  (let* ((p (string->utf8 prefix-str))
         (pn (bytevector-length p))
         (bn (bytevector-length bv)))
    (if (< bn pn)
        #f
        (let loop ((i 0))
          (cond
            ((>= i pn) #t)
            ((not (= (bytevector-u8-ref bv i) (bytevector-u8-ref p i))) #f)
            (else (loop (+ i 1))))))))

(define (%lint-bv-endswith? bv suffix-str)
  (let* ((s (string->utf8 suffix-str))
         (sn (bytevector-length s))
         (bn (bytevector-length bv)))
    (if (< bn sn)
        #f
        (let ((off (- bn sn)))
          (let loop ((i 0))
            (cond
              ((>= i sn) #t)
              ((not (= (bytevector-u8-ref bv (+ off i)) (bytevector-u8-ref s i))) #f)
              (else (loop (+ i 1)))))))))

(define (%lint-safe-utf8->string bv start end)
  (if (>= start end)
      ""
      (let ((slice (bytevector-copy bv start end)))
        (guard (ex
                (else
                 ;; Replace invalid UTF-8 bytes >= 128 with '?' (63)
                 (let* ((n (bytevector-length slice))
                        (clean (make-bytevector n 63)))
                   (let loop ((i 0))
                     (if (< i n)
                         (let ((b (bytevector-u8-ref slice i)))
                           (if (< b 128)
                               (bytevector-u8-set! clean i b))
                           (loop (+ i 1)))
                         (utf8->string clean))))))
          (utf8->string slice)))))

(define (%lint-get-line-text bv l-num)
  (if (<= l-num 0)
      ""
      (let ((n (bytevector-length bv)))
        (let loop ((i 0) (cur-line 1) (line-start 0))
          (cond
            ((>= i n)
             (if (= cur-line l-num)
                 (%lint-safe-utf8->string bv line-start n)
                 ""))
            ((= (bytevector-u8-ref bv i) 10)
             (if (= cur-line l-num)
                 (%lint-safe-utf8->string bv line-start (+ i 1))
                 (loop (+ i 1) (+ cur-line 1) (+ i 1))))
            (else
             (loop (+ i 1) cur-line line-start)))))))

(define (%lint-string-member? s lst)
  (let loop ((xs lst))
    (cond
      ((null? xs) #f)
      ((string=? s (car xs)) #t)
      (else (loop (cdr xs))))))

;;; -----------------------------------------------------------------------
;;; §4. CWE-22 Safe Path Normalization & Compiler Source Classifier
;;; -----------------------------------------------------------------------

(define (%lint-split-slash-norm path)
  ;; Convert '\' to '/' and normalize '.' and '..' segments cleanly.
  (let* ((bv (string->utf8 path))
         (n (bytevector-length bv))
         (abs? (and (> n 0)
                    (or (= (bytevector-u8-ref bv 0) 47)
                        (= (bytevector-u8-ref bv 0) 92)))))
    (let loop ((i 0) (seg-start 0) (rev-parts '()))
      (if (> i n)
          (let ((final-parts
                  (let collapse ((xs (reverse rev-parts)) (acc '()))
                    (if (null? xs)
                        (reverse acc)
                        (let ((seg (car xs)))
                          (cond
                            ((or (string=? seg "") (string=? seg "."))
                             (collapse (cdr xs) acc))
                            ((string=? seg "..")
                             (if (and (pair? acc) (not (string=? (car acc) "..")))
                                 (collapse (cdr xs) (cdr acc))
                                 (if abs?
                                     (collapse (cdr xs) acc)
                                     (collapse (cdr xs) (cons ".." acc)))))
                            (else
                             (collapse (cdr xs) (cons seg acc)))))))))
            (list abs? final-parts))
          (let ((b (if (< i n) (bytevector-u8-ref bv i) 47)))
            (if (or (= b 47) (= b 92))
                (let ((seg (if (> i seg-start)
                               (%lint-safe-utf8->string bv seg-start i)
                               "")))
                  (loop (+ i 1) (+ i 1) (cons seg rev-parts)))
                (loop (+ i 1) seg-start rev-parts)))))))

(define (%lint-join-slash parts)
  (if (null? parts)
      ""
      (let loop ((xs (cdr parts)) (acc (car parts)))
        (if (null? xs)
            acc
            (loop (cdr xs) (string-append acc "/" (car xs)))))))

(define (%lint-last-elem xs)
  (let loop ((cur xs))
    (if (null? (cdr cur))
        (car cur)
        (loop (cdr cur)))))

(define (%lint-has-tests-dir? parts)
  ;; Return #t if "tests" appears in parts[:-1]
  (if (or (null? parts) (null? (cdr parts)))
      #f
      (let loop ((xs parts))
        (if (null? (cdr xs))
            #f
            (if (string=? (car xs) "tests")
                #t
                (loop (cdr xs)))))))

(define (%lint-any-prefix-match? bv prefixes)
  (let loop ((ps prefixes))
    (cond
      ((null? ps) #f)
      ((%lint-bv-startswith? bv (car ps)) #t)
      (else (loop (cdr ps))))))

(define (is-compiler-source-path? filepath)
  (if (string=? filepath "<test>")
      #f
      (let* ((norm-info (%lint-split-slash-norm filepath))
             (parts (car (cdr norm-info))))
        (if (null? parts)
            #f
            (let* ((basename (%lint-last-elem parts))
                   (base-bv (string->utf8 basename)))
              (cond
                ((not (%lint-bv-endswith? base-bv ".scm")) #f)
                ((string=? basename "compiler_entry.scm") #t)
                ((%lint-has-tests-dir? parts) #f)
                (else
                 (let loop ((cur parts))
                   (if (null? cur)
                       #f
                       (let* ((sub (%lint-join-slash cur))
                              (sub-bv (string->utf8 sub)))
                         (if (%lint-any-prefix-match? sub-bv *compiler-path-prefixes*)
                             #t
                             (loop (cdr cur)))))))))))))

;;; -----------------------------------------------------------------------
;;; §5. Delimiter & Character Classification (O(1) Byte Checks)
;;; -----------------------------------------------------------------------

(define (%lint-pass1-delim? b)
  ;; ' ', '\t', '\r', '\n', '(', ')', ';', '"'
  (or (= b 32) (= b 9) (= b 13) (= b 10) (= b 40) (= b 41) (= b 59) (= b 34)))

(define (%lint-tok-delim? b)
  ;; ()";'`, \t\r\n
  (or (= b 40) (= b 41) (= b 34) (= b 59) (= b 39) (= b 96) (= b 44)
      (= b 32) (= b 9) (= b 13) (= b 10)))

(define (%lint-ws-horiz? b)
  (or (= b 32) (= b 9) (= b 13)))

(define (%lint-utf8-cont? b)
  (and (>= b 128) (<= b 191)))

(define (%lint-col-step col b)
  (if (%lint-utf8-cont? b) col (+ col 1)))

;;; -----------------------------------------------------------------------
;;; §6. Pass 1: Parenthesis, String, Char & Block-Comment Scanner (O(N))
;;; -----------------------------------------------------------------------

(define (%lint-pass1-skip-string bv n start-i line col filepath)
  ;; Returns (list ok? next-i next-line next-col err-or-false)
  (let ((str-line line)
        (str-col col))
    (let loop ((i (+ start-i 1)) (l line) (c (%lint-col-step col 34)))
      (if (>= i n)
          (list #f i l c
                (make-lint-error filepath str-line str-col
                                 "unclosed string literal starting here"
                                 (%lint-get-line-text bv str-line)))
          (let ((sc (bytevector-u8-ref bv i)))
            (cond
              ((= sc 92) ; '\'
               (let ((i1 (+ i 1))
                     (c1 (+ c 1)))
                 (if (< i1 n)
                     (let ((nb (bytevector-u8-ref bv i1)))
                       (if (= nb 10)
                           (loop (+ i1 1) (+ l 1) 1)
                           (loop (+ i1 1) l (%lint-col-step c1 nb))))
                     (loop i1 l c1))))
              ((= sc 34) ; '"'
               (list #t (+ i 1) l (+ c 1) #f))
              ((= sc 10) ; '\n'
               (loop (+ i 1) (+ l 1) 1))
              (else
               (loop (+ i 1) l (%lint-col-step c sc)))))))))

(define (%lint-pass1-skip-char bv n i l c)
  ;; Entered on '#' followed by '\'; skip "#\\" then literal body.
  (let ((i2 (+ i 2))
        (c2 (+ c 2)))
    (if (>= i2 n)
        (list i2 l c2)
        (let ((ch (bytevector-u8-ref bv i2)))
          (cond
            ((or (= ch 40) (= ch 41))
             (list (+ i2 1) l (+ c2 1)))
            ((or (= ch 32) (= ch 9) (= ch 13) (= ch 10) (= ch 59) (= ch 34))
             (if (= ch 10)
                 (list (+ i2 1) (+ l 1) 1)
                 (list (+ i2 1) l (+ c2 1))))
            (else
             (let loop ((k i2) (kc c2))
               (if (and (< k n) (not (%lint-pass1-delim? (bytevector-u8-ref bv k))))
                   (loop (+ k 1) (%lint-col-step kc (bytevector-u8-ref bv k)))
                   (list k l kc)))))))))

(define (%lint-pass1-skip-block-comment bv n i line col filepath)
  ;; Entered on '#' followed by '|'. Returns (list ok? next-i next-line next-col err-or-false)
  (let ((blk-line line)
        (blk-col col))
    (let loop ((k (+ i 2)) (l line) (c (+ col 2)) (depth 1))
      (cond
        ((<= depth 0)
         (list #t k l c #f))
        ((>= k n)
         (list #f k l c
               (make-lint-error filepath blk-line blk-col
                                "unclosed block comment '#|' starting here"
                                (%lint-get-line-text bv blk-line))))
        (else
         (let ((b (bytevector-u8-ref bv k)))
           (cond
             ((= b 10)
              (loop (+ k 1) (+ l 1) 1 depth))
             ((and (= b 35) (< (+ k 1) n) (= (bytevector-u8-ref bv (+ k 1)) 124))
              (loop (+ k 2) l (+ c 2) (+ depth 1)))
             ((and (= b 124) (< (+ k 1) n) (= (bytevector-u8-ref bv (+ k 1)) 35))
              (loop (+ k 2) l (+ c 2) (- depth 1)))
             (else
              (loop (+ k 1) l (%lint-col-step c b) depth)))))))))

(define (%lint-pass1-check-leading-dot bv n start-i line col filepath)
  ;; Entered right after '('. Returns lint-error if first datum is standalone '.' (R7RS §7.1.2).
  (let loop ((k start-i) (l line) (c col))
    (if (>= k n)
        #f
        (let ((b (bytevector-u8-ref bv k)))
          (cond
            ((= b 10) ; '\n'
             (loop (+ k 1) (+ l 1) 1))
            ((or (= b 32) (= b 9) (= b 11) (= b 12) (= b 13))
             (loop (+ k 1) l (+ c 1)))
            ((= b 59) ; ';' line comment
             (let cloop ((ck (+ k 1)) (cc (+ c 1)))
               (cond
                 ((>= ck n) #f)
                 ((= (bytevector-u8-ref bv ck) 10)
                  (loop (+ ck 1) (+ l 1) 1))
                 (else
                  (cloop (+ ck 1) (%lint-col-step cc (bytevector-u8-ref bv ck)))))))
            ((and (= b 35) (< (+ k 1) n) (= (bytevector-u8-ref bv (+ k 1)) 124)) ; '#|' block comment
             (let ((res (%lint-pass1-skip-block-comment bv n k l c filepath)))
               (if (car res)
                   (loop (car (cdr res))
                         (car (cdr (cdr res)))
                         (car (cdr (cdr (cdr res)))))
                   #f)))
            ((and (= b 46)
                  (or (>= (+ k 1) n)
                      (%lint-tok-delim? (bytevector-u8-ref bv (+ k 1)))))
             (make-lint-error filepath l c
                              "unexpected '.' at start of list"
                              (%lint-get-line-text bv l)))
            (else #f))))))

(define (%lint-pass1-bv filepath bv)
  (let ((n (bytevector-length bv))
        (cap *lint-max-nesting-depth*)
        (line-vec (make-vector *lint-max-nesting-depth* 0))
        (col-vec (make-vector *lint-max-nesting-depth* 0)))
    (let loop ((i 0) (line 1) (col 1) (depth 0) (overflow '()))
      (if (>= i n)
          (if (= depth 0)
              '()
              (let* ((p-line (if (pair? overflow)
                                 (car (car overflow))
                                 (vector-ref line-vec (- depth 1))))
                     (p-col (if (pair? overflow)
                                (cdr (car overflow))
                                (vector-ref col-vec (- depth 1))))
                     (depth-str (number->string depth))
                     (msg (string-append "unclosed '(' (depth " depth-str " remaining at EOF)")))
                (list (make-lint-error filepath p-line p-col msg (%lint-get-line-text bv p-line)))))
          (let ((c (bytevector-u8-ref bv i)))
            (cond
              ((= c 10) ; '\n'
               (loop (+ i 1) (+ line 1) 1 depth overflow))
              ((= c 59) ; ';'
               (let cloop ((k (+ i 1)) (kc (+ col 1)))
                 (if (and (< k n) (not (= (bytevector-u8-ref bv k) 10)))
                     (cloop (+ k 1) (%lint-col-step kc (bytevector-u8-ref bv k)))
                     (loop k line kc depth overflow))))
              ((= c 34) ; '"'
               (let ((res (%lint-pass1-skip-string bv n i line col filepath)))
                 (if (car res)
                     (loop (car (cdr res))
                           (car (cdr (cdr res)))
                           (car (cdr (cdr (cdr res))))
                           depth
                           overflow)
                     (list (car (cdr (cdr (cdr (cdr res)))))))))
              ((and (= c 35) (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 92)) ; '#\'
               (let ((res (%lint-pass1-skip-char bv n i line col)))
                 (loop (car res) (car (cdr res)) (car (cdr (cdr res))) depth overflow)))
              ((and (= c 35) (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 124)) ; '#|'
               (let ((res (%lint-pass1-skip-block-comment bv n i line col filepath)))
                 (if (car res)
                     (loop (car (cdr res))
                           (car (cdr (cdr res)))
                           (car (cdr (cdr (cdr res))))
                           depth
                           overflow)
                     (list (car (cdr (cdr (cdr (cdr res)))))))))
              ((= c 40) ; '('
               (let ((dot-err (%lint-pass1-check-leading-dot bv n (+ i 1) line (+ col 1) filepath)))
                 (if dot-err
                     (list dot-err)
                     (if (< depth cap)
                         (begin
                           (vector-set! line-vec depth line)
                           (vector-set! col-vec depth col)
                           (loop (+ i 1) line (+ col 1) (+ depth 1) overflow))
                         (loop (+ i 1) line (+ col 1) (+ depth 1) (cons (cons line col) overflow))))))
              ((= c 41) ; ')'
               (if (= depth 0)
                   (list (make-lint-error filepath line col
                                          "unexpected closing ')' without matching opening parenthesis"
                                          (%lint-get-line-text bv line)))
                   (if (pair? overflow)
                       (loop (+ i 1) line (+ col 1) (- depth 1) (cdr overflow))
                       (loop (+ i 1) line (+ col 1) (- depth 1) overflow))))
              (else
               (loop (+ i 1) line (%lint-col-step col c) depth overflow))))))))


;;; -----------------------------------------------------------------------
;;; §7. Pass 2: Scheme Tokenizer (O(N) Bytevector Scan)
;;; -----------------------------------------------------------------------

(define (%tok-make kind val line col)
  (vector kind val line col))

(define (%tok-kind t) (vector-ref t 0))
(define (%tok-val t)  (vector-ref t 1))
(define (%tok-line t) (vector-ref t 2))
(define (%tok-col t)  (vector-ref t 3))

(define (%tok-skip-string bv n i line col)
  ;; Entered on '"'; returns (list next-i next-line next-col)
  (let loop ((k (+ i 1)) (l line) (c (%lint-col-step col 34)))
    (if (>= k n)
        (list k l c)
        (let ((sc (bytevector-u8-ref bv k)))
          (cond
            ((= sc 92)
             (let ((k1 (+ k 1))
                   (c1 (+ c 1)))
               (if (< k1 n)
                   (let ((nb (bytevector-u8-ref bv k1)))
                     (if (= nb 10)
                         (loop (+ k1 1) (+ l 1) 1)
                         (loop (+ k1 1) l (%lint-col-step c1 nb))))
                   (list k1 l c1))))
            ((= sc 34)
             (list (+ k 1) l (+ c 1)))
            ((= sc 10)
             (loop (+ k 1) (+ l 1) 1))
            (else
             (loop (+ k 1) l (%lint-col-step c sc))))))))

(define (%tok-skip-block bv n i line col)
  ;; Entered on '#|'; returns (list next-i next-line next-col)
  (let loop ((k (+ i 2)) (l line) (c (+ col 2)) (depth 1))
    (cond
      ((or (<= depth 0) (>= k n))
       (list k l c))
      (else
       (let ((b (bytevector-u8-ref bv k)))
         (cond
           ((= b 10)
            (loop (+ k 1) (+ l 1) 1 depth))
           ((and (= b 35) (< (+ k 1) n) (= (bytevector-u8-ref bv (+ k 1)) 124))
            (loop (+ k 2) l (+ c 2) (+ depth 1)))
           ((and (= b 124) (< (+ k 1) n) (= (bytevector-u8-ref bv (+ k 1)) 35))
            (loop (+ k 2) l (+ c 2) (- depth 1)))
           (else
            (loop (+ k 1) l (%lint-col-step c b) depth))))))))

(define (%tok-skip-char bv n i line col)
  ;; Entered on '#\'; returns (list next-i next-line next-col)
  (let ((i2 (+ i 2))
        (c2 (+ col 2)))
    (if (>= i2 n)
        (list i2 line c2)
        (let ((b (bytevector-u8-ref bv i2)))
          (if (= b 10)
              (list (+ i2 1) (+ line 1) 1)
              (let loop ((k (+ i2 1)) (c (%lint-col-step c2 b)))
                (if (and (< k n) (not (%lint-tok-delim? (bytevector-u8-ref bv k))))
                    (loop (+ k 1) (%lint-col-step c (bytevector-u8-ref bv k)))
                    (list k line c))))))))

(define (%tok-scan-pipe-sym bv n i line col)
  ;; Entered on '|'; returns (list val next-i next-line next-col)
  (let ((start i))
    (let loop ((k (+ i 1)) (l line) (c (+ col 1)))
      (if (or (>= k n) (= (bytevector-u8-ref bv k) 124))
          (let ((end-info
                  (if (and (< k n) (= (bytevector-u8-ref bv k) 124))
                      (list (+ k 1) l (+ c 1))
                      (list k l c))))
            (list (%lint-safe-utf8->string bv start (car end-info))
                  (car end-info)
                  (car (cdr end-info))
                  (car (cdr (cdr end-info)))))
          (let ((b (bytevector-u8-ref bv k)))
            (if (= b 92)
                (let ((k1 (+ k 1))
                      (c1 (+ c 1)))
                  (if (< k1 n)
                      (let ((nb (bytevector-u8-ref bv k1)))
                        (if (= nb 10)
                            (loop (+ k1 1) (+ l 1) 1)
                            (loop (+ k1 1) l (%lint-col-step c1 nb))))
                      (loop k1 l c1)))
                (if (= b 10)
                    (loop (+ k 1) (+ l 1) 1)
                    (loop (+ k 1) l (%lint-col-step c b)))))))))

(define (%tokenize-bv bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0) (line 1) (col 1) (rev-toks '()))
      (if (>= i n)
          (list->vector (reverse rev-toks))
          (let ((c (bytevector-u8-ref bv i)))
            (cond
              ((= c 10) ; '\n'
               (loop (+ i 1) (+ line 1) 1 rev-toks))
              ((%lint-ws-horiz? c)
               (loop (+ i 1) line (+ col 1) rev-toks))
              ((= c 59) ; ';'
               (let cloop ((k i) (kc col))
                 (if (and (< k n) (not (= (bytevector-u8-ref bv k) 10)))
                     (cloop (+ k 1) (%lint-col-step kc (bytevector-u8-ref bv k)))
                     (loop k line kc rev-toks))))
              ((= c 34) ; '"'
               (let ((res (%tok-skip-string bv n i line col)))
                 (loop (car res) (car (cdr res)) (car (cdr (cdr res)))
                       (cons (%tok-make 'ATOM #f line col) rev-toks))))
              ((= c 35) ; '#'
               (let ((has1 (< (+ i 1) n)))
                 (cond
                   ((and has1 (= (bytevector-u8-ref bv (+ i 1)) 124)) ; '#|'
                    (let ((res (%tok-skip-block bv n i line col)))
                      (loop (car res) (car (cdr res)) (car (cdr (cdr res))) rev-toks)))
                   ((and has1 (= (bytevector-u8-ref bv (+ i 1)) 59)) ; '#;'
                    (loop (+ i 2) line (+ col 2)
                          (cons (%tok-make 'DATUM_COMMENT #f line col) rev-toks)))
                   ((and has1 (= (bytevector-u8-ref bv (+ i 1)) 92)) ; '#\'
                    (let ((res (%tok-skip-char bv n i line col)))
                      (loop (car res) (car (cdr res)) (car (cdr (cdr res)))
                            (cons (%tok-make 'ATOM #f line col) rev-toks))))
                   ((and has1 (= (bytevector-u8-ref bv (+ i 1)) 40)) ; '#('
                    (loop (+ i 2) line (+ col 2)
                          (cons (%tok-make 'VEC_OPEN #f line col) rev-toks)))
                   ((and (< (+ i 3) n)
                         (= (bytevector-u8-ref bv (+ i 1)) 117)
                         (= (bytevector-u8-ref bv (+ i 2)) 56)
                         (= (bytevector-u8-ref bv (+ i 3)) 40)) ; '#u8('
                    (loop (+ i 4) line (+ col 4)
                          (cons (%tok-make 'BV_OPEN #f line col) rev-toks)))
                   (else
                    (let aloop ((k (+ i 1)) (kc (+ col 1)))
                      (if (and (< k n) (not (%lint-tok-delim? (bytevector-u8-ref bv k))))
                          (aloop (+ k 1) (%lint-col-step kc (bytevector-u8-ref bv k)))
                          (loop k line kc
                                (cons (%tok-make 'ATOM #f line col) rev-toks))))))))
              ((= c 40) ; '('
               (loop (+ i 1) line (+ col 1) (cons (%tok-make 'LPAREN #f line col) rev-toks)))
              ((= c 41) ; ')'
               (loop (+ i 1) line (+ col 1) (cons (%tok-make 'RPAREN #f line col) rev-toks)))
              ((= c 39) ; '''
               (loop (+ i 1) line (+ col 1) (cons (%tok-make 'QUOTE #f line col) rev-toks)))
              ((= c 96) ; '`'
               (loop (+ i 1) line (+ col 1) (cons (%tok-make 'QUASIQUOTE #f line col) rev-toks)))
              ((= c 44) ; ',' or ',@'
               (if (and (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 64))
                   (loop (+ i 2) line (+ col 2)
                         (cons (%tok-make 'UNQUOTE_SPLICING #f line col) rev-toks))
                   (loop (+ i 1) line (+ col 1)
                         (cons (%tok-make 'UNQUOTE #f line col) rev-toks))))
              ((= c 124) ; '|'
               (let ((res (%tok-scan-pipe-sym bv n i line col)))
                 (loop (car (cdr res))
                       (car (cdr (cdr res)))
                       (car (cdr (cdr (cdr res))))
                       (cons (%tok-make 'SYM (car res) line col) rev-toks))))
              (else
               (let sloop ((k i) (kc col))
                 (if (and (< k n) (not (%lint-tok-delim? (bytevector-u8-ref bv k))))
                     (sloop (+ k 1) (%lint-col-step kc (bytevector-u8-ref bv k)))
                     (let ((val (%lint-safe-utf8->string bv i k)))
                       (if (string=? val ".")
                           (loop k line kc (cons (%tok-make 'DOT val line col) rev-toks))
                           (loop k line kc (cons (%tok-make 'SYM_OR_NUM val line col) rev-toks)))))))))))))

;;; -----------------------------------------------------------------------
;;; §8. Number Literal Classifier & Depth-Bounded S-Expression Parser
;;; -----------------------------------------------------------------------

(define (%lint-ascii-digit? b)
  (and (>= b 48) (<= b 57)))

(define (%lint-is-number-literal? text)
  (let* ((bv (string->utf8 text))
         (n (bytevector-length bv)))
    (if (= n 0)
        #f
        (let* ((b0 (bytevector-u8-ref bv 0))
               (i (if (and (> n 1) (or (= b0 43) (= b0 45))) 1 0)))
          (if (or (>= i n) (not (%lint-ascii-digit? (bytevector-u8-ref bv i))))
              #f
              ;; Match [0-9]+ ('.' [0-9]*)? ([eE] [+-]? [0-9]+)?
              (let int-loop ((k (+ i 1)))
                (if (and (< k n) (%lint-ascii-digit? (bytevector-u8-ref bv k)))
                    (int-loop (+ k 1))
                    (let ((after-frac
                            (if (and (< k n) (= (bytevector-u8-ref bv k) 46))
                                (let frac-loop ((fk (+ k 1)))
                                  (if (and (< fk n) (%lint-ascii-digit? (bytevector-u8-ref bv fk)))
                                      (frac-loop (+ fk 1))
                                      fk))
                                k)))
                      (if (= after-frac n)
                          #t
                          (let ((eb (bytevector-u8-ref bv after-frac)))
                            (if (or (= eb 101) (= eb 69))
                                (let* ((e1 (+ after-frac 1))
                                       (e2 (if (and (< e1 n)
                                                    (let ((sb (bytevector-u8-ref bv e1)))
                                                      (or (= sb 43) (= sb 45))))
                                               (+ e1 1)
                                               e1)))
                                  (if (or (>= e2 n) (not (%lint-ascii-digit? (bytevector-u8-ref bv e2))))
                                      #f
                                      (let exp-loop ((ek (+ e2 1)))
                                        (cond
                                          ((>= ek n) #t)
                                          ((%lint-ascii-digit? (bytevector-u8-ref bv ek))
                                           (exp-loop (+ ek 1)))
                                          (else #f)))))
                                #f)))))))))))

;; AST node constructors (vectors)
(define (%ast-sym name line col)
  (vector 'sym name line col))

(define (%ast-sym? x)
  (and (vector? x) (eq? (vector-ref x 0) 'sym)))

(define (%ast-sym-name x) (vector-ref x 1))
(define (%ast-node-line x)
  (cond
    ((%ast-sym? x) (vector-ref x 2))
    ((%ast-list? x) (vector-ref x 3))
    ((%ast-quote? x) (vector-ref x 3))
    (else (vector-ref x 1))))
(define (%ast-node-col x)
  (cond
    ((%ast-sym? x) (vector-ref x 3))
    ((%ast-list? x) (vector-ref x 4))
    ((%ast-quote? x) (vector-ref x 4))
    (else (vector-ref x 2))))

(define (%ast-list elems dotted-tail line col kind)
  (vector 'list-expr elems dotted-tail line col kind))

(define (%ast-list? x)
  (and (vector? x) (eq? (vector-ref x 0) 'list-expr)))

(define (%ast-list-elems x) (vector-ref x 1))
(define (%ast-list-dotted x) (vector-ref x 2))
(define (%ast-list-line x) (vector-ref x 3))
(define (%ast-list-col x) (vector-ref x 4))
(define (%ast-list-kind x) (vector-ref x 5))

(define (%ast-quote kind datum line col)
  (vector 'quote-expr kind datum line col))

(define (%ast-quote? x)
  (and (vector? x) (eq? (vector-ref x 0) 'quote-expr)))

(define (%ast-quote-kind x) (vector-ref x 1))
(define (%ast-quote-datum x) (vector-ref x 2))

(define (%ast-atom line col)
  (vector 'atom line col))

(define (%parse-tokens toks filepath bv)
  ;; State vector: #(pos depth-err-or-false)
  (let* ((total (vector-length toks))
         (st (vector 0 #f)))
    (define (cur-pos) (vector-ref st 0))
    (define (set-pos! p) (vector-set! st 0 p))
    (define (aborted?) (vector-ref st 1))
    (define (abort-depth! line col)
      (if (not (vector-ref st 1))
          (vector-set! st 1
                       (make-lint-error
                         filepath line col
                         (string-append "maximum nesting depth ("
                                        (number->string *lint-max-nesting-depth*)
                                        ") exceeded")
                         (%lint-get-line-text bv line)))))
    (define (read-expr depth)
      (if (aborted?)
          #f
          (begin
            (let dloop ()
              (if (and (not (aborted?))
                       (< (cur-pos) total)
                       (eq? (%tok-kind (vector-ref toks (cur-pos))) 'DATUM_COMMENT))
                  (let ((tok (vector-ref toks (cur-pos))))
                    (if (> depth *lint-max-nesting-depth*)
                        (abort-depth! (%tok-line tok) (%tok-col tok))
                        (begin
                          (set-pos! (+ (cur-pos) 1))
                          (if (< (cur-pos) total)
                              (read-expr (+ depth 1)))
                          (dloop))))))
            (if (or (aborted?) (>= (cur-pos) total))
                #f
                (let* ((tok (vector-ref toks (cur-pos)))
                       (kind (%tok-kind tok))
                       (val (%tok-val tok))
                       (line (%tok-line tok))
                       (col (%tok-col tok)))
                  (if (> depth *lint-max-nesting-depth*)
                      (begin
                        (abort-depth! line col)
                        #f)
                      (cond
                        ((or (eq? kind 'LPAREN)
                             (eq? kind 'VEC_OPEN)
                             (eq? kind 'BV_OPEN))
                         (set-pos! (+ (cur-pos) 1))
                         (read-list kind line col (+ depth 1)))
                        ((eq? kind 'RPAREN)
                         (set-pos! (+ (cur-pos) 1))
                         #f)
                        ((or (eq? kind 'QUOTE)
                             (eq? kind 'QUASIQUOTE)
                             (eq? kind 'UNQUOTE)
                             (eq? kind 'UNQUOTE_SPLICING))
                         (set-pos! (+ (cur-pos) 1))
                         (let ((datum (read-expr (+ depth 1)))
                               (qkind (cond
                                        ((eq? kind 'QUOTE) "quote")
                                        ((eq? kind 'QUASIQUOTE) "quasiquote")
                                        ((eq? kind 'UNQUOTE) "unquote")
                                        (else "unquote-splicing"))))
                           (%ast-quote qkind datum line col)))
                        (else
                         (set-pos! (+ (cur-pos) 1))
                         (cond
                           ((eq? kind 'SYM) (%ast-sym val line col))
                           ((and (eq? kind 'SYM_OR_NUM)
                                 (not (%lint-is-number-literal? val)))
                            (%ast-sym val line col))
                           (else (%ast-atom line col)))))))))))
    (define (read-list open-kind line col depth)
      (let loop ((rev-elems '()) (dotted-tail #f))
        (if (or (aborted?) (>= (cur-pos) total))
            (let ((lkind (cond
                           ((eq? open-kind 'VEC_OPEN) 'vector)
                           ((eq? open-kind 'BV_OPEN) 'bytevector)
                           (else 'list))))
              (%ast-list (reverse rev-elems) dotted-tail line col lkind))
            (let ((k (%tok-kind (vector-ref toks (cur-pos)))))
              (cond
                ((eq? k 'DATUM_COMMENT)
                 (set-pos! (+ (cur-pos) 1))
                 (if (< (cur-pos) total)
                     (read-expr (+ depth 1)))
                 (loop rev-elems dotted-tail))
                ((eq? k 'RPAREN)
                 (set-pos! (+ (cur-pos) 1))
                 (let ((lkind (cond
                                ((eq? open-kind 'VEC_OPEN) 'vector)
                                ((eq? open-kind 'BV_OPEN) 'bytevector)
                                (else 'list))))
                   (%ast-list (reverse rev-elems) dotted-tail line col lkind)))
                ((and (eq? k 'DOT) (eq? open-kind 'LPAREN))
                 (let ((dtok (vector-ref toks (cur-pos))))
                   (if (and (null? rev-elems) (not (vector-ref st 1)))
                       (vector-set! st 1
                                    (make-lint-error
                                      filepath
                                      (%tok-line dtok)
                                      (%tok-col dtok)
                                      "unexpected '.' at start of list"
                                      (%lint-get-line-text bv (%tok-line dtok))))))
                 (set-pos! (+ (cur-pos) 1))
                 (let ((dtail (read-expr depth)))
                   (let skip-tail ()
                     (if (and (not (aborted?))
                              (< (cur-pos) total)
                              (not (eq? (%tok-kind (vector-ref toks (cur-pos))) 'RPAREN)))
                         (begin
                           (read-expr depth)
                           (skip-tail))))
                   (if (and (not (aborted?))
                            (< (cur-pos) total)
                            (eq? (%tok-kind (vector-ref toks (cur-pos))) 'RPAREN))
                       (set-pos! (+ (cur-pos) 1)))
                   (let ((lkind 'list))
                     (%ast-list (reverse rev-elems) dtail line col lkind))))
                (else
                 (let ((item (read-expr depth)))
                   (if item
                       (loop (cons item rev-elems) dotted-tail)
                       (loop rev-elems dotted-tail)))))))))
    (let top-loop ((rev-forms '()))
      (if (or (aborted?) (>= (cur-pos) total))
          (list (reverse rev-forms) (vector-ref st 1))
          (let ((expr (read-expr 0)))
            (if expr
                (top-loop (cons expr rev-forms))
                (top-loop rev-forms)))))))

;;; -----------------------------------------------------------------------
;;; §9. Proteus Self-Hosting Compatibility Checks
;;; -----------------------------------------------------------------------

(define (%compat-sym-name=? node target-name)
  (and (%ast-sym? node) (string=? (%ast-sym-name node) target-name)))

(define (%compat-declare-form? node)
  (and (%ast-list? node)
       (pair? (%ast-list-elems node))
       (%compat-sym-name=? (car (%ast-list-elems node)) "declare")))

(define (%compat-add-err! ctx line col msg)
  (let ((filepath (vector-ref ctx 0))
        (bv (vector-ref ctx 1)))
    (vector-set! ctx 2
                 (cons (make-lint-error filepath line col msg (%lint-get-line-text bv line))
                       (vector-ref ctx 2)))))

(define (%compat-depth-overflow! ctx line col)
  (if (not (vector-ref ctx 3))
      (begin
        (vector-set! ctx 3 #t)
        (%compat-add-err! ctx line col
                          (string-append "maximum nesting depth ("
                                         (number->string *lint-max-nesting-depth*)
                                         ") exceeded")))))

(define (%compat-check-first-class-args! ctx args)
  (let loop ((xs args))
    (if (pair? xs)
        (let ((arg (car xs)))
          (if (and (%ast-sym? arg)
                   (or (string=? (%ast-sym-name arg) "car")
                       (string=? (%ast-sym-name arg) "cdr")))
              (let ((nm (%ast-sym-name arg)))
                (%compat-add-err! ctx
                                  (%ast-node-line arg)
                                  (%ast-node-col arg)
                                  (string-append "first-class primitive '" nm
                                                 "' cannot be referenced as a value in proteus; use '"
                                                 nm "*' instead"))))
          (loop (cdr xs))))))

(define (%compat-check-all! ctx xs qq-depth depth)
  (let loop ((cur xs))
    (if (pair? cur)
        (begin
          (%compat-check-expr! ctx (car cur) qq-depth depth)
          (loop (cdr cur))))))

(define (%compat-check-cond-expand! ctx args depth)
  (let ((has-proteus
          (let find-loop ((bs args) (found #f))
            (if (null? bs)
                found
                (let ((br (car bs)))
                  (if (and (%ast-list? br)
                           (pair? (%ast-list-elems br))
                           (%compat-sym-name=? (car (%ast-list-elems br)) "proteus"))
                      (begin
                        (%compat-check-all! ctx (cdr (%ast-list-elems br)) 0 (+ depth 1))
                        (find-loop (cdr bs) #t))
                      (find-loop (cdr bs) found)))))))
    (if (not has-proteus)
        (let else-loop ((bs args))
          (if (pair? bs)
              (let ((br (car bs)))
                (if (and (%ast-list? br)
                         (pair? (%ast-list-elems br))
                         (%compat-sym-name=? (car (%ast-list-elems br)) "else"))
                    (%compat-check-all! ctx (cdr (%ast-list-elems br)) 0 (+ depth 1)))
                (else-loop (cdr bs))))))))

(define (%compat-check-define! ctx args head depth)
  (if (pair? args)
      (let ((target (car args)))
        (if (and (%ast-list? target)
                 (not (eq? (%ast-list-dotted target) #f))
                 (string=? head "define"))
            (%compat-add-err! ctx
                              (%ast-list-line target)
                              (%ast-list-col target)
                              "dotted variadic (define (... . rest) ...) is incompatible with bin/proteus-boot ABI; use fixed-arity helpers or case-lambda (<= 6 params)"))
        (let bloop ((bs (cdr args)))
          (if (pair? bs)
              (begin
                (if (not (%compat-declare-form? (car bs)))
                    (%compat-check-expr! ctx (car bs) 0 (+ depth 1)))
                (bloop (cdr bs))))))))

(define (%compat-check-lambda! ctx args depth)
  (if (and (pair? args) (pair? (cdr args)))
      (let ((formals (car args)))
        (if (and (%ast-list? formals)
                 (not (eq? (%ast-list-dotted formals) #f)))
            (%compat-add-err! ctx
                              (%ast-list-line formals)
                              (%ast-list-col formals)
                              "dotted variadic (lambda (... . rest) ...) is incompatible with bin/proteus-boot ABI; use fixed-arity helpers or case-lambda (<= 6 params)"))
        (%compat-check-all! ctx (cdr args) 0 (+ depth 1)))))

(define (%compat-check-case-lambda! ctx args depth)
  (let cloop ((cs args))
    (if (pair? cs)
        (let ((cl (car cs)))
          (if (and (%ast-list? cl)
                   (pair? (%ast-list-elems cl))
                   (pair? (cdr (%ast-list-elems cl))))
              (let* ((celems (%ast-list-elems cl))
                     (formals (car celems)))
                (if (and (%ast-list? formals)
                         (> (length (%ast-list-elems formals)) 6))
                    (%compat-add-err! ctx
                                      (%ast-list-line formals)
                                      (%ast-list-col formals)
                                      (string-append "case-lambda clause with "
                                                     (number->string (length (%ast-list-elems formals)))
                                                     " (> 6) fixed parameters corrupts stack arguments in bin/proteus-boot; split into helper or pass an options list")))
                (%compat-check-all! ctx (cdr celems) 0 (+ depth 1))))
          (cloop (cdr cs))))))

(define (%compat-check-let! ctx args depth)
  (if (pair? args)
      (let* ((rest (if (%ast-sym? (car args)) (cdr args) args)))
        (if (pair? rest)
            (let ((bindings (car rest)))
              (if (%ast-list? bindings)
                  (let bloop ((bs (%ast-list-elems bindings)))
                    (if (pair? bs)
                        (let ((b (car bs)))
                          (if (and (%ast-list? b)
                                   (pair? (%ast-list-elems b))
                                   (pair? (cdr (%ast-list-elems b))))
                              (%compat-check-all! ctx (cdr (%ast-list-elems b)) 0 (+ depth 1)))
                          (bloop (cdr bs))))))
              (%compat-check-all! ctx (cdr rest) 0 (+ depth 1)))))))

(define (%compat-check-do! ctx args depth)
  (if (and (pair? args) (pair? (cdr args)))
      (let ((inits (car args))
            (test-cl (car (cdr args)))
            (cmds (cdr (cdr args))))
        (if (%ast-list? inits)
            (let bloop ((bs (%ast-list-elems inits)))
              (if (pair? bs)
                  (begin
                    (if (and (%ast-list? (car bs)) (pair? (%ast-list-elems (car bs))))
                        (%compat-check-all! ctx (cdr (%ast-list-elems (car bs))) 0 (+ depth 1)))
                    (bloop (cdr bs))))))
        (if (%ast-list? test-cl)
            (%compat-check-all! ctx (%ast-list-elems test-cl) 0 (+ depth 1)))
        (%compat-check-all! ctx cmds 0 (+ depth 1)))))

(define (%compat-check-cond! ctx args depth)
  (let cloop ((cs args))
    (if (pair? cs)
        (let ((cl (car cs)))
          (if (and (%ast-list? cl) (pair? (%ast-list-elems cl)))
              (let ((celems (%ast-list-elems cl)))
                (if (not (%compat-sym-name=? (car celems) "else"))
                    (%compat-check-expr! ctx (car celems) 0 (+ depth 1)))
                (let sloop ((subs (cdr celems)))
                  (if (pair? subs)
                      (begin
                        (if (not (%compat-sym-name=? (car subs) "=>"))
                            (%compat-check-expr! ctx (car subs) 0 (+ depth 1)))
                        (sloop (cdr subs)))))))
          (cloop (cdr cs))))))

(define (%compat-check-case! ctx args depth)
  (if (pair? args)
      (begin
        (%compat-check-expr! ctx (car args) 0 (+ depth 1))
        (let cloop ((cs (cdr args)))
          (if (pair? cs)
              (let ((cl (car cs)))
                (if (and (%ast-list? cl)
                         (pair? (%ast-list-elems cl))
                         (pair? (cdr (%ast-list-elems cl))))
                    (let ((celems (%ast-list-elems cl)))
                      (if (and (pair? (cdr (cdr celems)))
                               (%compat-sym-name=? (car (cdr celems)) "=>"))
                          (%compat-check-all! ctx (cdr (cdr celems)) 0 (+ depth 1))
                          (%compat-check-all! ctx (cdr celems) 0 (+ depth 1)))))
                (cloop (cdr cs))))))))

(define (%compat-check-guard! ctx args depth)
  (if (pair? args)
      (begin
        (let ((clauses (car args)))
          (if (and (%ast-list? clauses)
                   (pair? (%ast-list-elems clauses))
                   (pair? (cdr (%ast-list-elems clauses))))
              (let cloop ((cs (cdr (%ast-list-elems clauses))))
                (if (pair? cs)
                    (let ((cl (car cs)))
                      (if (and (%ast-list? cl) (pair? (%ast-list-elems cl)))
                          (let ((celems (%ast-list-elems cl)))
                            (if (not (%compat-sym-name=? (car celems) "else"))
                                (%compat-check-expr! ctx (car celems) 0 (+ depth 1)))
                            (%compat-check-all! ctx (cdr celems) 0 (+ depth 1))))
                      (cloop (cdr cs)))))))
        (%compat-check-all! ctx (cdr args) 0 (+ depth 1)))))

(define (%compat-check-picopass-action! ctx sub depth)
  (if (and (%ast-list? sub)
           (pair? (%ast-list-elems sub))
           (%compat-sym-name=? (car (%ast-list-elems sub)) "guard"))
      (%compat-check-all! ctx (cdr (%ast-list-elems sub)) 0 (+ depth 1))
      (%compat-check-expr! ctx sub 0 (+ depth 1))))

(define (%compat-check-define-picopass! ctx args depth)
  (if (pair? args)
      (let ntloop ((nts (cdr args)))
        (if (pair? nts)
            (let ((nt (car nts)))
              (if (and (%ast-list? nt)
                       (pair? (%ast-list-elems nt))
                       (pair? (cdr (%ast-list-elems nt))))
                  (let rloop ((rs (cdr (%ast-list-elems nt))))
                    (if (pair? rs)
                        (let ((rule (car rs)))
                          (if (and (%ast-list? rule)
                                   (pair? (%ast-list-elems rule))
                                   (pair? (cdr (%ast-list-elems rule))))
                              (let sloop ((subs (cdr (%ast-list-elems rule))))
                                (if (pair? subs)
                                    (begin
                                      (%compat-check-picopass-action! ctx (car subs) depth)
                                      (sloop (cdr subs))))))
                          (rloop (cdr rs))))))
              (ntloop (cdr nts)))))))

(define (%compat-check-define-pass! ctx args depth)
  (let iloop ((items args))
    (if (pair? items)
        (let ((item (car items)))
          (if (and (%ast-list? item)
                   (pair? (%ast-list-elems item))
                   (%ast-sym? (car (%ast-list-elems item))))
              (let* ((elems (%ast-list-elems item))
                     (nt-head (%ast-sym-name (car elems))))
                (cond
                  ((or (string=? nt-head "fuse-rules") (string=? nt-head "begin"))
                   (%compat-check-expr! ctx item 0 (+ depth 1)))
                  ((and (>= (length elems) 4)
                        (%compat-sym-name=? (car (cdr elems)) ":"))
                   (let sloop ((subs elems) (saw-arrow #f))
                     (if (pair? subs)
                         (let ((sub (car subs)))
                           (cond
                             ((%compat-sym-name=? sub "->")
                              (sloop (cdr subs) #t))
                             ((and saw-arrow
                                   (%ast-list? sub)
                                   (pair? (%ast-list-elems sub))
                                   (pair? (cdr (%ast-list-elems sub))))
                              (let aloop ((acts (cdr (%ast-list-elems sub))))
                                (if (pair? acts)
                                    (begin
                                      (%compat-check-picopass-action! ctx (car acts) depth)
                                      (aloop (cdr acts)))))
                              (sloop (cdr subs) #t))
                             (else
                              (sloop (cdr subs) saw-arrow))))))))))
          (iloop (cdr items))))))

(define (%compat-check-call-arity! ctx expr head-node head args)
  (let ((argc (length args))
        (has-dot? (not (eq? (%ast-list-dotted expr) #f))))
    (cond
      ((and (or (string=? head "+") (string=? head "*"))
            (not has-dot?)
            (not (= argc 2)))
       (%compat-add-err! ctx
                         (%ast-node-line head-node)
                         (%ast-node-col head-node)
                         (string-append "builtin '" head
                                        "' expects 2 arguments in bin/proteus-boot, got "
                                        (number->string argc))))
      ((and (string=? head "-")
            (not has-dot?)
            (or (= argc 0) (>= argc 3)))
       (%compat-add-err! ctx
                         (%ast-node-line head-node)
                         (%ast-node-col head-node)
                         (string-append "builtin '-' expects 1 or 2 arguments in bin/proteus-boot, got "
                                        (number->string argc))))
      ((and (string=? head "make-string")
            (not has-dot?)
            (= argc 2))
       (%compat-add-err! ctx
                         (%ast-node-line head-node)
                         (%ast-node-col head-node)
                         "builtin 'make-string' with 2 args (k ch) is unsupported by bin/proteus-boot; use 1-arg (make-string k) or loop/string")))))

(define (%compat-check-expr! ctx expr qq-depth depth)
  (cond
    ((not expr) #f)
    ((> depth *lint-max-nesting-depth*)
     (%compat-depth-overflow! ctx (%ast-node-line expr) (%ast-node-col expr)))
    ((%ast-quote? expr)
     (let ((qk (%ast-quote-kind expr))
           (qd (%ast-quote-datum expr)))
       (cond
         ((string=? qk "quote") #f)
         ((string=? qk "quasiquote")
          (%compat-check-expr! ctx qd (+ qq-depth 1) (+ depth 1)))
         ((or (string=? qk "unquote") (string=? qk "unquote-splicing"))
          (if (> qq-depth 0)
              (%compat-check-expr! ctx qd (- qq-depth 1) (+ depth 1)))))))
    ((not (%ast-list? expr)) #f)
    ((not (eq? (%ast-list-kind expr) 'list)) #f)
    ((> qq-depth 0)
     (let ((elems (%ast-list-elems expr))
           (dtail (%ast-list-dotted expr)))
       (if (and (= (length elems) 2)
                (not dtail)
                (%ast-sym? (car elems))
                (or (string=? (%ast-sym-name (car elems)) "unquote")
                    (string=? (%ast-sym-name (car elems)) "unquote-splicing")))
           (%compat-check-expr! ctx (car (cdr elems)) (- qq-depth 1) (+ depth 1))
           (begin
             (%compat-check-all! ctx elems qq-depth (+ depth 1))
             (if dtail
                 (%compat-check-expr! ctx dtail qq-depth (+ depth 1)))))))
    ((null? (%ast-list-elems expr)) #f)
    (else
     (let* ((elems (%ast-list-elems expr))
            (head-node (car elems))
            (args (cdr elems)))
       (if (%ast-sym? head-node)
           (let ((head (%ast-sym-name head-node)))
             (cond
               ((%lint-string-member? head *opaque-special-heads*) #f)
               ((string=? head "quasiquote")
                (if (pair? args)
                    (%compat-check-expr! ctx (car args) (+ qq-depth 1) (+ depth 1))))
               ((or (string=? head "unquote") (string=? head "unquote-splicing"))
                (if (and (> qq-depth 0) (pair? args))
                    (%compat-check-expr! ctx (car args) (- qq-depth 1) (+ depth 1))))
               ((string=? head "cond-expand")
                (%compat-check-cond-expand! ctx args depth))
               ((or (string=? head "define") (string=? head "define-macro"))
                (%compat-check-define! ctx args head depth))
               ((string=? head "lambda")
                (%compat-check-lambda! ctx args depth))
               ((string=? head "case-lambda")
                (%compat-check-case-lambda! ctx args depth))
               ((or (string=? head "let")
                    (string=? head "let*")
                    (string=? head "letrec")
                    (string=? head "letrec*"))
                (%compat-check-let! ctx args depth))
               ((string=? head "do")
                (%compat-check-do! ctx args depth))
               ((string=? head "cond")
                (%compat-check-cond! ctx args depth))
               ((string=? head "case")
                (%compat-check-case! ctx args depth))
               ((string=? head "guard")
                (%compat-check-guard! ctx args depth))
               ((string=? head "define-picopass")
                (%compat-check-define-picopass! ctx args depth))
               ((string=? head "define-pass")
                (%compat-check-define-pass! ctx args depth))
               ((and (string=? head "set!") (>= (length args) 2))
                (%compat-check-expr! ctx (car (cdr args)) 0 (+ depth 1)))
               (else
                (%compat-check-call-arity! ctx expr head-node head args)
                (%compat-check-first-class-args! ctx args)
                (%compat-check-all! ctx args 0 (+ depth 1)))))
           (begin
             (%compat-check-expr! ctx head-node 0 (+ depth 1))
             (%compat-check-first-class-args! ctx args)
             (%compat-check-all! ctx args 0 (+ depth 1))))))))

(define (check-proteus-compat-bv filepath bv)
  (let* ((toks (%tokenize-bv bv))
         (parsed (%parse-tokens toks filepath bv))
         (forms (car parsed))
         (parse-err (car (cdr parsed))))
    (if parse-err
        (list parse-err)
        (let ((ctx (vector filepath bv '() #f)))
          (%compat-check-all! ctx forms 0 0)
          (reverse (vector-ref ctx 2))))))

;;; -----------------------------------------------------------------------
;;; §10. Public Entry Points & Safe Binary File Reader
;;; -----------------------------------------------------------------------

(define (lint-scheme-source-opts filepath content check-compat-mode)
  ;; check-compat-mode: 'auto | #t | #f
  (let* ((bv (if (bytevector? content) content (string->utf8 content)))
         (p1-errs (%lint-pass1-bv filepath bv)))
    (if (pair? p1-errs)
        p1-errs
        (let ((do-compat?
                (cond
                  ((eq? check-compat-mode 'auto) (is-compiler-source-path? filepath))
                  (else (if check-compat-mode #t #f)))))
          (if do-compat?
              (check-proteus-compat-bv filepath bv)
              '())))))

(define (lint-scheme-source filepath content)
  (lint-scheme-source-opts filepath content 'auto))

(define (%lint-concat-bv-chunks rev-chunks total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs (reverse rev-chunks)) (off 0))
      (if (null? xs)
          out
          (let* ((c (car xs))
                 (cn (bytevector-length c)))
            (bytevector-copy! out off c 0 cn)
            (loop (cdr xs) (+ off cn)))))))

(define (%lint-read-file-bytes filepath)
  ;; Returns (list ok? bv-or-err-msg)
  (if (%lint-string-has-nul? filepath)
      (list #f "invalid file path (contains NUL byte)")
      (guard (ex (else (list #f "failed to read file")))
        (let ((p (open-binary-input-file filepath)))
          (guard (ex2
                  (else
                   (guard (ex3 (else #f)) (close-input-port p))
                   (list #f "failed to read file")))
            (cond-expand
              (gauche
               (let loop ((chunks '()) (total 0))
                 (let ((chunk (read-bytevector 65536 p)))
                   (cond
                     ((eof-object? chunk)
                      (close-input-port p)
                      (list #t (%lint-concat-bv-chunks chunks total)))
                     (else
                      (let ((new-total (+ total (bytevector-length chunk))))
                        (if (> new-total *lint-max-file-bytes*)
                            (begin
                              (close-input-port p)
                              (list #f "file exceeds maximum size limit (64 MiB)"))
                            (loop (cons chunk chunks) new-total))))))))
              (else
               (let ((buf (make-bytevector 65536 0)))
                 (let loop ((chunks '()) (total 0))
                   (let ((n (port-read-some-bytevector! buf p 0 65536)))
                     (cond
                       ((eof-object? n)
                        (close-input-port p)
                        (cond
                          ((= total 0) (list #t (make-bytevector 0 0)))
                          ((null? (cdr chunks)) (list #t (car chunks)))
                          (else (list #t (%lint-concat-bv-chunks chunks total)))))
                       ((eq? n 'would-block) (loop chunks total))
                       ((<= n 0) (loop chunks total))
                       (else
                        (let ((new-total (+ total n)))
                          (if (> new-total *lint-max-file-bytes*)
                              (begin
                                (close-input-port p)
                                (list #f "file exceeds maximum size limit (64 MiB)"))
                              (let ((sub (make-bytevector n 0)))
                                (bytevector-copy! sub 0 buf 0 n)
                                (loop (cons sub chunks) new-total))))))))))))))))

(define (lint-file-opts filepath check-compat-mode)
  (let ((res (%lint-read-file-bytes filepath)))
    (if (car res)
        (lint-scheme-source-opts filepath (car (cdr res)) check-compat-mode)
        (list (make-lint-error filepath 1 1 (car (cdr res)) "")))))

(define (lint-file filepath)
  (lint-file-opts filepath 'auto))
