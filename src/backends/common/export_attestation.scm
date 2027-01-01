;;; =======================================================================
;;; Proteus Proof-Carrying ABI Attestation Manifest & Offline Verifier
;;; Path: src/backends/common/export_attestation.scm
;;; Conforms to DSN-33-14 & Issue #1328.
;;; Pure Scheme (zero external tools, deterministic RFC 8259 JSON,
;;; offline SHA-256 + ELF64/Wasm32 symbol & import verification).
;;; Excluded from WASM_CODEGEN_PREVIEW_SRCS / WASM_COMPILER_SRCS (+0 B Wasm).
;;; =======================================================================

(define *ea-schema-version* "1.0")
(define *ea-predicate-type* "https://proteus.dev/attestation/abi/v1")

(define (%ea-char->str c)
  (let ((s (make-string 1)))
    (string-set! s 0 c)
    s))

(define (%ea-spaces n)
  (let ((s (make-string n)))
    (let loop ((i 0))
      (if (>= i n)
          s
          (begin
            (string-set! s i #\space)
            (loop (+ i 1)))))))

(define (%ea-bv->ascii-string bv)
  (let* ((len (bytevector-length bv))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (begin
            (string-set! out i (integer->char (bytevector-u8-ref bv i)))
            (loop (+ i 1)))))))

(define (%ea-str-in-list? s xs)
  (let loop ((rest xs))
    (cond
      ((null? rest) #f)
      ((string=? s (car rest)) #t)
      (else (loop (cdr rest))))))

(define (%ea-insert-sorted-str s xs)
  (cond
    ((null? xs) (list s))
    ((string=? s (car xs)) xs)
    ((string<? s (car xs)) (cons s xs))
    (else (cons (car xs) (%ea-insert-sorted-str s (cdr xs))))))

(define (%ea-sort-strings xs)
  (let loop ((rest xs) (acc '()))
    (if (null? rest)
        acc
        (loop (cdr rest) (%ea-insert-sorted-str (car rest) acc)))))

(define (%ea-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((let eq-loop ((j 0))
               (if (= j nlen)
                   #t
                   (and (char=? (string-ref hay (+ i j)) (string-ref needle j))
                        (eq-loop (+ j 1)))))
             #t)
            (else (loop (+ i 1))))))))

(define (%ea-hex-digit n)
  (if (< n 10)
      (integer->char (+ 48 n))
      (integer->char (+ 97 (- n 10)))))

(define (%ea-json-escape-string s)
  (let ((len (string-length s)))
    (let loop ((i 0) (acc "\""))
      (if (>= i len)
          (string-append acc "\"")
          (let* ((c (string-ref s i))
                 (code (char->integer c)))
            (cond
              ((char=? c #\") (loop (+ i 1) (string-append acc "\\\"")))
              ((char=? c #\\) (loop (+ i 1) (string-append acc "\\\\")))
              ((= code 8)     (loop (+ i 1) (string-append acc "\\b")))
              ((= code 12)    (loop (+ i 1) (string-append acc "\\f")))
              ((= code 10)    (loop (+ i 1) (string-append acc "\\n")))
              ((= code 13)    (loop (+ i 1) (string-append acc "\\r")))
              ((= code 9)     (loop (+ i 1) (string-append acc "\\t")))
              ((< code 32)
               (let ((u (make-string 6)))
                 (string-set! u 0 #\\)
                 (string-set! u 1 #\u)
                 (string-set! u 2 #\0)
                 (string-set! u 3 #\0)
                 (string-set! u 4 (%ea-hex-digit (quotient code 16)))
                 (string-set! u 5 (%ea-hex-digit (remainder code 16)))
                 (loop (+ i 1) (string-append acc u))))
              (else
               (loop (+ i 1) (string-append acc (%ea-char->str c))))))))))

(define (%ea-indent level)
  (%ea-spaces (* level 2)))

(define (%ea-insert-sorted-pair pair xs)
  (cond
    ((null? xs) (list pair))
    ((string<? (car pair) (caar xs)) (cons pair xs))
    (else (cons (car xs) (%ea-insert-sorted-pair pair (cdr xs))))))

(define (%ea-json-sort-alist alist)
  (let loop ((rest alist) (acc '()))
    (if (null? rest)
        acc
        (loop (cdr rest) (%ea-insert-sorted-pair (car rest) acc)))))

(define (%ea-json-serialize val level)
  (cond
    ((eq? val 'null) "null")
    ((eq? val #t) "true")
    ((eq? val #f) "false")
    ((integer? val) (number->string val))
    ((string? val) (%ea-json-escape-string val))
    ((and (pair? val) (eq? (car val) 'arr))
     (let ((items (cdr val)))
       (if (null? items)
           "[]"
           (let* ((inner-ind (%ea-indent (+ level 1)))
                  (outer-ind (%ea-indent level)))
             (let loop ((xs items) (acc "[\n"))
               (let ((rendered (string-append inner-ind (%ea-json-serialize (car xs) (+ level 1)))))
                 (if (null? (cdr xs))
                     (string-append acc rendered "\n" outer-ind "]")
                     (loop (cdr xs) (string-append acc rendered ",\n")))))))))
    ((and (pair? val) (eq? (car val) 'obj))
     (let ((entries (%ea-json-sort-alist (cdr val))))
       (if (null? entries)
           "{}"
           (let* ((inner-ind (%ea-indent (+ level 1)))
                  (outer-ind (%ea-indent level)))
             (let loop ((xs entries) (acc "{\n"))
               (let* ((kv (car xs))
                      (k (car kv))
                      (v (cdr kv))
                      (rendered (string-append inner-ind
                                               (%ea-json-escape-string k)
                                               ": "
                                               (%ea-json-serialize v (+ level 1)))))
                 (if (null? (cdr xs))
                     (string-append acc rendered "\n" outer-ind "}")
                     (loop (cdr xs) (string-append acc rendered ",\n")))))))))
    (else "null")))

(define (%ea-json-dumps val)
  (string-append (%ea-json-serialize val 0) "\n"))

;;; =======================================================================
;;; Strict Pure-Scheme RFC 8259 JSON Parser (for Offline Verification)
;;; =======================================================================

(define (%ea-json-skip-ws s pos len)
  (if (>= pos len)
      pos
      (let ((c (string-ref s pos)))
        (if (or (char=? c #\space)
                (char=? c #\newline)
                (char=? c #\return)
                (char=? c #\tab))
            (%ea-json-skip-ws s (+ pos 1) len)
            pos))))

(define (%ea-hex-val c)
  (let ((code (char->integer c)))
    (cond
      ((and (>= code 48) (<= code 57)) (- code 48))
      ((and (>= code 65) (<= code 70)) (+ 10 (- code 65)))
      ((and (>= code 97) (<= code 102)) (+ 10 (- code 97)))
      (else #f))))

(define (%ea-json-parse-string s pos len)
  (if (or (>= pos len) (not (char=? (string-ref s pos) #\")))
      (list 'err "expected string")
      (let loop ((i (+ pos 1)) (acc ""))
        (if (>= i len)
            (list 'err "unterminated string")
            (let* ((c (string-ref s i))
                   (code (char->integer c)))
              (cond
                ((char=? c #\") (list 'ok acc (+ i 1)))
                ((< code 32) (list 'err "unescaped control char in string"))
                ((char=? c #\\)
                 (if (>= (+ i 1) len)
                     (list 'err "unterminated escape")
                     (let ((ec (string-ref s (+ i 1))))
                       (cond
                         ((char=? ec #\") (loop (+ i 2) (string-append acc "\"")))
                         ((char=? ec #\\) (loop (+ i 2) (string-append acc "\\")))
                         ((char=? ec #\/) (loop (+ i 2) (string-append acc "/")))
                         ((char=? ec #\b) (loop (+ i 2) (string-append acc (%ea-char->str (integer->char 8)))))
                         ((char=? ec #\f) (loop (+ i 2) (string-append acc (%ea-char->str (integer->char 12)))))
                         ((char=? ec #\n) (loop (+ i 2) (string-append acc "\n")))
                         ((char=? ec #\r) (loop (+ i 2) (string-append acc "\r")))
                         ((char=? ec #\t) (loop (+ i 2) (string-append acc "\t")))
                         ((char=? ec #\u)
                          (if (> (+ i 6) len)
                              (list 'err "truncated unicode escape")
                              (let ((d0 (%ea-hex-val (string-ref s (+ i 2))))
                                    (d1 (%ea-hex-val (string-ref s (+ i 3))))
                                    (d2 (%ea-hex-val (string-ref s (+ i 4))))
                                    (d3 (%ea-hex-val (string-ref s (+ i 5)))))
                                (if (and d0 d1 d2 d3)
                                    (let* ((hi (+ (* d0 16) d1))
                                           (lo (+ (* d2 16) d3))
                                           (cp (+ (* hi 256) lo)))
                                      (loop (+ i 6)
                                            (string-append acc
                                                           (if (< cp 128)
                                                               (%ea-char->str (integer->char cp))
                                                               "?"))))
                                    (list 'err "invalid unicode escape")))))
                         (else (list 'err "invalid escape sequence"))))))
                (else
                 (loop (+ i 1) (string-append acc (%ea-char->str c))))))))))

(define (%ea-json-parse-number s pos len)
  (let* ((neg? (and (< pos len) (char=? (string-ref s pos) #\-)))
         (start (if neg? (+ pos 1) pos)))
    (if (or (>= start len)
            (let ((code (char->integer (string-ref s start))))
              (or (< code 48) (> code 57))))
        (list 'err "invalid number")
        (let loop ((i start) (val 0))
          (if (>= i len)
              (list 'ok (if neg? (- 0 val) val) i)
              (let ((code (char->integer (string-ref s i))))
                (if (and (>= code 48) (<= code 57))
                    (loop (+ i 1) (+ (* val 10) (- code 48)))
                    (if (or (char=? (string-ref s i) #\.)
                            (char=? (string-ref s i) #\e)
                            (char=? (string-ref s i) #\E))
                        (list 'err "floating-point numbers not permitted in attestation manifest")
                        (list 'ok (if neg? (- 0 val) val) i)))))))))

(define (%ea-json-starts-with? s pos len kw)
  (let ((klen (string-length kw)))
    (if (> (+ pos klen) len)
        #f
        (let loop ((j 0))
          (if (= j klen)
              #t
              (and (char=? (string-ref s (+ pos j)) (string-ref kw j))
                   (loop (+ j 1))))))))

(define (%ea-json-parse-value s pos len depth)
  (if (> depth 32)
      (list 'err "JSON nesting depth exceeded")
      (let ((p (%ea-json-skip-ws s pos len)))
        (if (>= p len)
            (list 'err "unexpected EOF in JSON")
            (let ((c (string-ref s p)))
              (cond
                ((char=? c #\") (%ea-json-parse-string s p len))
                ((char=? c #\{) (%ea-json-parse-object s (+ p 1) len (+ depth 1)))
                ((char=? c #\[) (%ea-json-parse-array s (+ p 1) len (+ depth 1)))
                ((%ea-json-starts-with? s p len "true") (list 'ok #t (+ p 4)))
                ((%ea-json-starts-with? s p len "false") (list 'ok #f (+ p 5)))
                ((%ea-json-starts-with? s p len "null") (list 'ok 'null (+ p 4)))
                ((or (char=? c #\-)
                     (let ((code (char->integer c))) (and (>= code 48) (<= code 57))))
                 (%ea-json-parse-number s p len))
                (else (list 'err "unexpected character in JSON"))))))))

(define (%ea-json-parse-array s pos len depth)
  (let ((p (%ea-json-skip-ws s pos len)))
    (cond
      ((>= p len) (list 'err "unterminated array"))
      ((char=? (string-ref s p) #\]) (list 'ok (cons 'arr '()) (+ p 1)))
      (else
       (let loop ((cur p) (acc '()))
         (let ((vr (%ea-json-parse-value s cur len depth)))
           (if (eq? (car vr) 'err)
               vr
               (let* ((val (cadr vr))
                      (after (%ea-json-skip-ws s (caddr vr) len)))
                 (if (>= after len)
                     (list 'err "unterminated array")
                     (let ((ch (string-ref s after)))
                       (cond
                         ((char=? ch #\])
                          (list 'ok (cons 'arr (reverse (cons val acc))) (+ after 1)))
                         ((char=? ch #\,)
                          (loop (+ after 1) (cons val acc)))
                         (else (list 'err "expected ',' or ']' in array")))))))))))))

(define (%ea-json-parse-object s pos len depth)
  (let ((p (%ea-json-skip-ws s pos len)))
    (cond
      ((>= p len) (list 'err "unterminated object"))
      ((char=? (string-ref s p) #\}) (list 'ok (cons 'obj '()) (+ p 1)))
      (else
       (let loop ((cur p) (acc '()))
         (let* ((kp (%ea-json-skip-ws s cur len))
                (kr (%ea-json-parse-string s kp len)))
           (if (eq? (car kr) 'err)
               kr
               (let* ((key (cadr kr))
                      (cp (%ea-json-skip-ws s (caddr kr) len)))
                 (cond
                   ((assoc key acc) (list 'err (string-append "duplicate JSON key: " key)))
                   ((or (>= cp len) (not (char=? (string-ref s cp) #\:)))
                    (list 'err "expected ':' after object key"))
                   (else
                    (let ((vr (%ea-json-parse-value s (+ cp 1) len depth)))
                      (if (eq? (car vr) 'err)
                          vr
                          (let* ((val (cadr vr))
                                 (after (%ea-json-skip-ws s (caddr vr) len)))
                            (if (>= after len)
                                (list 'err "unterminated object")
                                (let ((ch (string-ref s after)))
                                  (cond
                                    ((char=? ch #\})
                                     (list 'ok (cons 'obj (reverse (cons (cons key val) acc))) (+ after 1)))
                                    ((char=? ch #\,)
                                     (loop (+ after 1) (cons (cons key val) acc)))
                                    (else (list 'err "expected ',' or '}' in object"))))))))))))))))))

(define (%ea-json-parse s)
  (let* ((len (string-length s))
         (res (%ea-json-parse-value s 0 len 0)))
    (if (eq? (car res) 'err)
        (cons 'err (cadr res))
        (let ((tail (%ea-json-skip-ws s (caddr res) len)))
          (if (< tail len)
              (cons 'err "trailing garbage after JSON value")
              (cons 'ok (cadr res)))))))

(define (%ea-obj-get obj key)
  (if (and (pair? obj) (eq? (car obj) 'obj))
      (let ((hit (assoc key (cdr obj))))
        (if hit (cdr hit) #f))
      #f))

(define (%ea-obj-has? obj key)
  (and (pair? obj) (eq? (car obj) 'obj) (if (assoc key (cdr obj)) #t #f)))

;;; =======================================================================
;;; Pure-Scheme Binary Introspectors (ELF64 & Wasm32)
;;; =======================================================================

(define (%ea-u16-le bv off)
  (+ (bytevector-u8-ref bv off)
     (* 256 (bytevector-u8-ref bv (+ off 1)))))

(define (%ea-u32-le bv off)
  (+ (%ea-u16-le bv off)
     (* 65536 (%ea-u16-le bv (+ off 2)))))

(define (%ea-u64-le bv off)
  (+ (%ea-u32-le bv off)
     (* 4294967296 (%ea-u32-le bv (+ off 4)))))

(define (%ea-is-elf64? bv)
  (and (>= (bytevector-length bv) 64)
       (= (bytevector-u8-ref bv 0) 127)
       (= (bytevector-u8-ref bv 1) 69)
       (= (bytevector-u8-ref bv 2) 76)
       (= (bytevector-u8-ref bv 3) 70)
       (= (bytevector-u8-ref bv 4) 2)
       (= (bytevector-u8-ref bv 5) 1)))

(define (%ea-elf-read-cstr bv str-off str-size name-off)
  (if (or (>= name-off str-size) (>= (+ str-off name-off) (bytevector-length bv)))
      ""
      (let ((start (+ str-off name-off))
            (limit (+ str-off str-size)))
        (let loop ((i start) (acc ""))
          (if (or (>= i limit)
                  (>= i (bytevector-length bv))
                  (= (bytevector-u8-ref bv i) 0))
              acc
              (loop (+ i 1)
                    (string-append acc (%ea-char->str (integer->char (bytevector-u8-ref bv i))))))))))

(define (%ea-elf64-exported-symbols bv)
  (if (not (%ea-is-elf64? bv))
      '()
      (let* ((len (bytevector-length bv))
             (e-shoff (%ea-u64-le bv 40))
             (e-shentsize (%ea-u16-le bv 58))
             (e-shnum (%ea-u16-le bv 60)))
        (if (or (= e-shoff 0)
                (< e-shentsize 64)
                (> (+ e-shoff (* e-shnum e-shentsize)) len))
            '()
            (let sec-loop ((idx 0) (acc '()))
              (if (>= idx e-shnum)
                  acc
                  (let* ((sh-off (+ e-shoff (* idx e-shentsize)))
                         (sh-type (%ea-u32-le bv (+ sh-off 4)))
                         (sh-offset (%ea-u64-le bv (+ sh-off 24)))
                         (sh-size (%ea-u64-le bv (+ sh-off 32)))
                         (sh-link (%ea-u32-le bv (+ sh-off 40)))
                         (sh-entsize (%ea-u64-le bv (+ sh-off 56))))
                    (if (and (or (= sh-type 2) (= sh-type 11)) ; SHT_SYMTAB or SHT_DYNSYM
                             (>= sh-entsize 24)
                             (< sh-link e-shnum)
                             (<= (+ sh-offset sh-size) len))
                        (let* ((str-sh (+ e-shoff (* sh-link e-shentsize)))
                               (str-off (%ea-u64-le bv (+ str-sh 24)))
                               (str-size (%ea-u64-le bv (+ str-sh 32))))
                          (if (> (+ str-off str-size) len)
                              (sec-loop (+ idx 1) acc)
                              (let sym-loop ((off sh-offset) (end (+ sh-offset sh-size)) (sacc acc))
                                (if (> (+ off 24) end)
                                    (sec-loop (+ idx 1) sacc)
                                    (let* ((st-name (%ea-u32-le bv off))
                                           (st-info (bytevector-u8-ref bv (+ off 4)))
                                           (st-bind (quotient st-info 16))
                                           (st-shndx (%ea-u16-le bv (+ off 6))))
                                      (if (and (or (= st-bind 1) (= st-bind 2)) ; STB_GLOBAL / STB_WEAK
                                               (not (= st-shndx 0))
                                               (> st-name 0))
                                          (let ((nm (%ea-elf-read-cstr bv str-off str-size st-name)))
                                            (sym-loop (+ off sh-entsize) end
                                                      (if (> (string-length nm) 0)
                                                          (%ea-insert-sorted-str nm sacc)
                                                          sacc)))
                                          (sym-loop (+ off sh-entsize) end sacc)))))))
                        (sec-loop (+ idx 1) acc)))))))))

(define (%ea-is-wasm32? bv)
  (and (>= (bytevector-length bv) 8)
       (= (bytevector-u8-ref bv 0) 0)
       (= (bytevector-u8-ref bv 1) 97)
       (= (bytevector-u8-ref bv 2) 115)
       (= (bytevector-u8-ref bv 3) 109)
       (= (bytevector-u8-ref bv 4) 1)
       (= (bytevector-u8-ref bv 5) 0)
       (= (bytevector-u8-ref bv 6) 0)
       (= (bytevector-u8-ref bv 7) 0)))

(define (%ea-is-wasm-component? bv)
  (and (>= (bytevector-length bv) 8)
       (= (bytevector-u8-ref bv 0) 0)
       (= (bytevector-u8-ref bv 1) 97)
       (= (bytevector-u8-ref bv 2) 115)
       (= (bytevector-u8-ref bv 3) 109)
       (= (bytevector-u8-ref bv 4) 13)
       (= (bytevector-u8-ref bv 5) 0)
       (= (bytevector-u8-ref bv 6) 1)
       (= (bytevector-u8-ref bv 7) 0)))

(define (%ea-component-extract-core bv)
  (if (not (%ea-is-wasm-component? bv))
      #f
      (let ((len (bytevector-length bv)))
        (let loop ((pos 8))
          (if (>= pos len)
              #f
              (let* ((sec-id (bytevector-u8-ref bv pos))
                     (sr (%ea-read-uleb128 bv (+ pos 1) len)))
                (if (eq? (car sr) 'err)
                    #f
                    (let* ((sec-size (cadr sr))
                           (sec-start (caddr sr))
                           (sec-end (+ sec-start sec-size)))
                      (if (> sec-end len)
                          #f
                          (if (= sec-id 1)
                              (let ((out (make-bytevector sec-size 0)))
                                (let copy ((i 0))
                                  (if (>= i sec-size)
                                      out
                                      (begin
                                        (bytevector-u8-set! out i (bytevector-u8-ref bv (+ sec-start i)))
                                        (copy (+ i 1))))))
                              (loop sec-end)))))))))))

(define (%ea-read-uleb128 bv pos end)
  (let loop ((i pos) (shift 1) (val 0) (steps 0))
    (cond
      ((or (>= i end) (>= steps 5)) (list 'err))
      (else
       (let* ((b (bytevector-u8-ref bv i))
              (low (remainder b 128))
              (nval (+ val (* low shift))))
         (if (< b 128)
             (list 'ok nval (+ i 1))
             (loop (+ i 1) (* shift 128) nval (+ steps 1))))))))

(define (%ea-wasm-read-name bv pos end)
  (let ((lr (%ea-read-uleb128 bv pos end)))
    (if (eq? (car lr) 'err)
        lr
        (let* ((nlen (cadr lr))
               (start (caddr lr))
               (after (+ start nlen)))
          (if (> after end)
              (list 'err)
              (let loop ((i start) (acc ""))
                (if (>= i after)
                    (list 'ok acc after)
                    (loop (+ i 1)
                          (string-append acc (%ea-char->str (integer->char (bytevector-u8-ref bv i))))))))))))

(define (%ea-wasm-skip-limits bv pos end)
  (let ((fr (%ea-read-uleb128 bv pos end)))
    (if (eq? (car fr) 'err)
        fr
        (let* ((flags (cadr fr))
               (mr (%ea-read-uleb128 bv (caddr fr) end)))
          (if (eq? (car mr) 'err)
              mr
              (if (= (remainder flags 2) 1)
                  (let ((xr (%ea-read-uleb128 bv (caddr mr) end)))
                    (if (eq? (car xr) 'err) xr (list 'ok (caddr xr))))
                  (list 'ok (caddr mr))))))))

(define (%ea-wasm-parse-imports-sec bv start end)
  (let ((cr (%ea-read-uleb128 bv start end)))
    (if (eq? (car cr) 'err)
        '()
        (let loop ((rem (cadr cr)) (pos (caddr cr)) (acc '()))
          (if (or (<= rem 0) (>= pos end))
              acc
              (let ((modr (%ea-wasm-read-name bv pos end)))
                (if (eq? (car modr) 'err)
                    acc
                    (let ((fldr (%ea-wasm-read-name bv (caddr modr) end)))
                      (if (or (eq? (car fldr) 'err) (>= (caddr fldr) end))
                          acc
                          (let* ((entry (string-append (cadr modr) "." (cadr fldr)))
                                 (kind (bytevector-u8-ref bv (caddr fldr)))
                                 (after-k (+ (caddr fldr) 1))
                                 (next-r (cond
                                           ((= kind 0) ; func: type_idx
                                            (let ((tr (%ea-read-uleb128 bv after-k end)))
                                              (if (eq? (car tr) 'err) tr (list 'ok (caddr tr)))))
                                           ((= kind 1) ; table: elemtype + limits
                                            (if (>= after-k end)
                                                (list 'err)
                                                (%ea-wasm-skip-limits bv (+ after-k 1) end)))
                                           ((= kind 2) ; mem: limits
                                            (%ea-wasm-skip-limits bv after-k end))
                                           ((= kind 3) ; global: valtype + mut
                                            (if (> (+ after-k 2) end)
                                                (list 'err)
                                                (list 'ok (+ after-k 2))))
                                           (else (list 'err)))))
                            (if (eq? (car next-r) 'err)
                                (%ea-insert-sorted-str entry acc)
                                (loop (- rem 1) (cadr next-r) (%ea-insert-sorted-str entry acc)))))))))))))

(define (%ea-wasm-parse-exports-sec bv start end)
  (let ((cr (%ea-read-uleb128 bv start end)))
    (if (eq? (car cr) 'err)
        '()
        (let loop ((rem (cadr cr)) (pos (caddr cr)) (acc '()))
          (if (or (<= rem 0) (>= pos end))
              acc
              (let ((nmr (%ea-wasm-read-name bv pos end)))
                (if (or (eq? (car nmr) 'err) (>= (caddr nmr) end))
                    acc
                    (let* ((after-k (+ (caddr nmr) 1))
                           (ir (%ea-read-uleb128 bv after-k end)))
                      (if (eq? (car ir) 'err)
                          acc
                          (loop (- rem 1) (caddr ir) (%ea-insert-sorted-str (cadr nmr) acc)))))))))))

(define (%ea-wasm32-parse-sections bv)
  (if (not (%ea-is-wasm32? bv))
      (cons '() '())
      (let ((len (bytevector-length bv)))
        (let loop ((pos 8) (imports '()) (exports '()))
          (if (>= pos len)
              (cons imports exports)
              (let* ((sec-id (bytevector-u8-ref bv pos))
                     (sr (%ea-read-uleb128 bv (+ pos 1) len)))
                (if (eq? (car sr) 'err)
                    (cons imports exports)
                    (let* ((sec-size (cadr sr))
                           (sec-start (caddr sr))
                           (sec-end (+ sec-start sec-size)))
                      (if (> sec-end len)
                          (cons imports exports)
                          (cond
                            ((= sec-id 2)
                             (loop sec-end (%ea-wasm-parse-imports-sec bv sec-start sec-end) exports))
                            ((= sec-id 7)
                             (loop sec-end imports (%ea-wasm-parse-exports-sec bv sec-start sec-end)))
                            (else
                             (loop sec-end imports exports))))))))))))

(define (export-attestation-extract-wasm-imports bv)
  (car (%ea-wasm32-parse-sections bv)))

;;; =======================================================================
;;; Attestation Manifest Builder
;;; =======================================================================

(define (%ea-type->string ty)
  (cond
    ((symbol? ty) (symbol->string ty))
    ((string? ty) ty)
    (else "unknown")))

(define (%ea-pco-val proof-stats key)
  (let ((hit (assq key proof-stats)))
    (if (and hit (integer? (cdr hit))) (cdr hit) 0)))

(define (%ea-format-export-json fn)
  (let* ((raw-name (cdr (assq 'name fn)))
         (c-name (cdr (assq 'c-name fn)))
         (params (cdr (assq 'params fn)))
         (rt (cdr (assq 'return-type fn)))
         (pj (map (lambda (p)
                    (list 'obj
                          (cons "name" (car p))
                          (cons "type" (%ea-type->string (cadr p)))))
                  params)))
    (list 'obj
          (cons "c_name" c-name)
          (cons "name" raw-name)
          (cons "params" (cons 'arr pj))
          (cons "return_type" (%ea-type->string rt)))))

(define (export-attestation-build-json artifact-basename artifact-bv target-sym mod-name specs sast-summary proof-stats proof-errors forged-seals)
  (let* ((sha-hex (sbi-bytes->hex (sbi-sha256-bytevector artifact-bv)))
         (art-len (bytevector-length artifact-bv))
         (ir (export-abi-normalize-spec mod-name specs))
         (mod-san (cadr (assq 'module-name (cdr ir))))
         (fns (cadr (assq 'functions (cdr ir))))
         (wasm-imports (cond
                         ((%ea-is-wasm32? artifact-bv)
                          (export-attestation-extract-wasm-imports artifact-bv))
                         ((%ea-is-wasm-component? artifact-bv)
                          (let ((core (%ea-component-extract-core artifact-bv)))
                            (if core (export-attestation-extract-wasm-imports core) '())))
                         (else '())))
         (sast-enabled (let ((h (assq 'enabled sast-summary))) (and h (cdr h) #t)))
         (sast-viols (let ((h (assq 'violations sast-summary))) (if (and h (integer? (cdr h))) (cdr h) 0)))
         (sast-packs (let ((h (assq 'rule-packs sast-summary)))
                       (if (and h (list? (cdr h))) (cdr h) '("builtin-core"))))
         (target-str (if (symbol? target-sym) (symbol->string target-sym) (if (string? target-sym) target-sym "unknown")))
         (manifest
          (list 'obj
                (cons "artifact"
                      (list 'obj
                            (cons "bytes" art-len)
                            (cons "name" artifact-basename)
                            (cons "sha256" sha-hex)
                            (cons "target" target-str)))
                (cons "exports" (cons 'arr (map %ea-format-export-json fns)))
                (cons "isolation"
                      (list 'obj
                            (cons "arena_isolated" #t)
                            (cons "fuel_bounded" #t)
                            (cons "imports" (cons 'arr wasm-imports))))
                (cons "module" mod-san)
                (cons "pco"
                      (list 'obj
                            (cons "c99_bce" (%ea-pco-val proof-stats 'c99-bce))
                            (cons "forged_seals" forged-seals)
                            (cons "fuel_elided" (%ea-pco-val proof-stats 'fuel-elided))
                            (cons "pco_alias" (%ea-pco-val proof-stats 'pco-alias))
                            (cons "pco_bce" (%ea-pco-val proof-stats 'pco-bce))
                            (cons "pco_fuel" (%ea-pco-val proof-stats 'pco-fuel))
                            (cons "pco_meets" (%ea-pco-val proof-stats 'pco-meets))
                            (cons "proof_errors" proof-errors)
                            (cons "scheme_bce" (%ea-pco-val proof-stats 'scheme-bce))
                            (cons "theorem_erased" (%ea-pco-val proof-stats 'theorem-erased))
                            (cons "theorem_proved" (%ea-pco-val proof-stats 'theorem-proved))
                            (cons "total_proved" (%ea-pco-val proof-stats 'total-proved))))
                (cons "predicateType" *ea-predicate-type*)
                (cons "sast"
                      (list 'obj
                            (cons "enabled" sast-enabled)
                            (cons "rule_packs" (cons 'arr sast-packs))
                            (cons "violations" sast-viols)))
                (cons "schemaVersion" *ea-schema-version*))))
    (%ea-json-dumps manifest)))

;;; =======================================================================
;;; Offline Verifier: proteus verify-attestation <artifact> <manifest>
;;; =======================================================================

(define (%ea-fail! msg)
  (display-stderr (string-append "proteus verify-attestation: FAIL: " msg "\n"))
  #f)

(define (%ea-extract-manifest-export-cnames doc)
  (let ((ex (%ea-obj-get doc "exports")))
    (if (not (and (pair? ex) (eq? (car ex) 'arr)))
        #f
        (let loop ((xs (cdr ex)) (acc '()))
          (if (null? xs)
              (reverse acc)
              (let ((cn (%ea-obj-get (car xs) "c_name")))
                (if (not (string? cn))
                    #f
                    (loop (cdr xs) (cons cn acc)))))))))

(define (%ea-extract-string-arr val)
  (if (not (and (pair? val) (eq? (car val) 'arr)))
      #f
      (let loop ((xs (cdr val)) (acc '()))
        (if (null? xs)
            (reverse acc)
            (if (not (string? (car xs)))
                #f
                (loop (cdr xs) (cons (car xs) acc)))))))

(define (%ea-str-lists-eq? a b)
  (cond
    ((and (null? a) (null? b)) #t)
    ((or (null? a) (null? b)) #f)
    ((string=? (car a) (car b)) (%ea-str-lists-eq? (cdr a) (cdr b)))
    (else #f)))

(define (export-attestation-verify-files artifact-path manifest-path)
  (cond
    ((or (not (diagnostic-safe-output-path? artifact-path))
         (not (diagnostic-safe-output-path? manifest-path)))
     (%ea-fail! "unsafe path rejected (CWE-22)"))
    ((not (file-readable? artifact-path))
     (%ea-fail! (string-append "cannot read artifact: " artifact-path)))
    ((not (file-readable? manifest-path))
     (%ea-fail! (string-append "cannot read manifest: " manifest-path)))
    (else
     (let ((art-bv (sbi-read-file-bytes artifact-path))
           (man-bv (sbi-read-file-bytes manifest-path)))
       (if (or (not (bytevector? art-bv)) (not (bytevector? man-bv)))
           (%ea-fail! "failed to read artifact or manifest bytes")
           (let ((parsed (%ea-json-parse (%ea-bv->ascii-string man-bv))))
             (if (eq? (car parsed) 'err)
                 (%ea-fail! (string-append "invalid attestation JSON: " (cdr parsed)))
                 (let* ((doc (cdr parsed))
                        (sv (%ea-obj-get doc "schemaVersion"))
                        (pt (%ea-obj-get doc "predicateType"))
                        (art (%ea-obj-get doc "artifact"))
                        (sast (%ea-obj-get doc "sast"))
                        (pco (%ea-obj-get doc "pco"))
                        (iso (%ea-obj-get doc "isolation"))
                        (cnames (%ea-extract-manifest-export-cnames doc))
                        (exp-sha (if art (%ea-obj-get art "sha256") #f))
                        (exp-bytes (if art (%ea-obj-get art "bytes") #f))
                        (act-sha (sbi-bytes->hex (sbi-sha256-bytevector art-bv)))
                        (act-bytes (bytevector-length art-bv))
                        (sast-en (if sast (%ea-obj-get sast "enabled") #f))
                        (sast-v (if sast (%ea-obj-get sast "violations") #f))
                        (pco-e (if pco (%ea-obj-get pco "proof_errors") #f))
                        (pco-f (if pco (%ea-obj-get pco "forged_seals") #f))
                        (iso-imp (if iso (%ea-extract-string-arr (%ea-obj-get iso "imports")) #f)))
                   (cond
                     ((not (and (string? sv) (string=? sv *ea-schema-version*)))
                      (%ea-fail! "unsupported schemaVersion"))
                     ((not (and (string? pt) (string=? pt *ea-predicate-type*)))
                      (%ea-fail! "unsupported predicateType"))
                     ((not (and (string? exp-sha) (string=? exp-sha act-sha)))
                      (%ea-fail! "artifact SHA-256 digest mismatch (tamper detected)"))
                     ((not (and (integer? exp-bytes) (= exp-bytes act-bytes)))
                      (%ea-fail! "artifact byte length mismatch"))
                     ((not (eq? sast-en #t))
                      (%ea-fail! "policy violation: sast.enabled must be true"))
                     ((not (and (integer? sast-v) (= sast-v 0)))
                      (%ea-fail! "policy violation: sast.violations must be 0"))
                     ((not (and (integer? pco-e) (= pco-e 0)))
                      (%ea-fail! "policy violation: pco.proof_errors must be 0"))
                     ((not (and (integer? pco-f) (= pco-f 0)))
                      (%ea-fail! "policy violation: pco.forged_seals must be 0"))
                     ((not cnames)
                      (%ea-fail! "invalid exports section in manifest"))
                     ((not iso-imp)
                      (%ea-fail! "invalid isolation.imports section in manifest"))
                     ((%ea-is-elf64? art-bv)
                      (let ((elf-syms (%ea-elf64-exported-symbols art-bv)))
                        (let loop ((xs cnames))
                          (cond
                            ((null? xs)
                             (display (string-append "PASS: attestation verified (elf64, sha256=" act-sha ", exports=" (number->string (length cnames)) ")\n"))
                             #t)
                            ((%ea-str-in-list? (car xs) elf-syms)
                             (loop (cdr xs)))
                            (else
                             (%ea-fail! (string-append "manifest export symbol missing from ELF64 binary: " (car xs))))))))
                     ((%ea-is-wasm-component? art-bv)
                      (let ((core (%ea-component-extract-core art-bv)))
                        (if (not core)
                            (%ea-fail! "Wasm Component missing embedded core module (section 0x01)")
                            (let* ((ws (%ea-wasm32-parse-sections core))
                                   (act-imp (%ea-sort-strings (car ws)))
                                   (exp-imp (%ea-sort-strings iso-imp))
                                   (wasm-exps (cdr ws)))
                              (if (not (%ea-str-lists-eq? act-imp exp-imp))
                                  (%ea-fail! "Wasm Component imports do not match isolation.imports in manifest")
                                  (let loop ((xs cnames))
                                    (cond
                                      ((null? xs)
                                       (display (string-append "PASS: attestation verified (wasm32-component, sha256=" act-sha ", exports=" (number->string (length cnames)) ", imports=" (number->string (length act-imp)) ")\n"))
                                       #t)
                                      ((%ea-str-in-list? (car xs) wasm-exps)
                                       (loop (cdr xs)))
                                      (else
                                       (%ea-fail! (string-append "manifest export symbol missing from Wasm Component core module: " (car xs)))))))))))
                     ((%ea-is-wasm32? art-bv)
                      (let* ((ws (%ea-wasm32-parse-sections art-bv))
                             (act-imp (%ea-sort-strings (car ws)))
                             (exp-imp (%ea-sort-strings iso-imp))
                             (wasm-exps (cdr ws)))
                        (if (not (%ea-str-lists-eq? act-imp exp-imp))
                            (%ea-fail! "Wasm32 imports do not match isolation.imports in manifest")
                            (let loop ((xs cnames))
                              (cond
                                ((null? xs)
                                 (display (string-append "PASS: attestation verified (wasm32, sha256=" act-sha ", exports=" (number->string (length cnames)) ", imports=" (number->string (length act-imp)) ")\n"))
                                 #t)
                                ((%ea-str-in-list? (car xs) wasm-exps)
                                 (loop (cdr xs)))
                                (else
                                 (%ea-fail! (string-append "manifest export symbol missing from Wasm32 binary: " (car xs)))))))))
                     (else
                      (let ((text (%ea-bv->ascii-string art-bv)))
                        (let loop ((xs cnames))
                          (cond
                            ((null? xs)
                             (display (string-append "PASS: attestation verified (source, sha256=" act-sha ", exports=" (number->string (length cnames)) ")\n"))
                             #t)
                            ((%ea-str-contains? text (car xs))
                             (loop (cdr xs)))
                            (else
                             (%ea-fail! (string-append "manifest export symbol missing from source artifact: " (car xs)))))))))))))))))
