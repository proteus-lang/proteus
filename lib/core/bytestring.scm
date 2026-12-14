;;; =======================================================================
;;; Proteus Standard Library: Bytestrings (SRFI 207)
;;; Fast O(n) bytevector string/protocol operations (DSN-38 §4.4 / Issue #1118)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. SRFI 207 Error Type & Internal Validation Helpers
;; -----------------------------------------------------------------------

(define (%srfi207-error msg irritant)
  (list '%srfi-207-bytestring-error msg irritant))

(define (%srfi207-raise msg irritant)
  (raise (%srfi207-error msg irritant)))

(define (bytestring-error? obj)
  (and (pair? obj) (eq? (car obj) '%srfi-207-bytestring-error)))

(define (%srfi207-check-bv who bv)
  (if (not (bytevector? bv))
      (%srfi207-raise (string-append who ": expected bytevector") bv)))

(define (%srfi207-check-range who bv start end)
  (%srfi207-check-bv who bv)
  (let ((len (bytevector-length bv)))
    (if (or (not (integer? start)) (not (integer? end))
            (< start 0) (> end len) (> start end))
        (%srfi207-raise (string-append who ": index out of range") (list start end len))
        len)))

(define (%srfi207-item-byte-length who item)
  (cond
    ((integer? item)
     (if (and (>= item 0) (<= item 255))
         1
         (%srfi207-raise (string-append who ": byte integer out of range (0..255)") item)))
    ((char? item)
     (let ((cp (char->integer item)))
       (if (<= cp 127)
           1
           (%srfi207-raise (string-append who ": non-ASCII character") item))))
    ((bytevector? item)
     (bytevector-length item))
    ((string? item)
     (let ((slen (string-length item)))
       (let loop ((i 0))
         (if (>= i slen)
             slen
             (let ((cp (char->integer (string-ref item i))))
               (if (<= cp 127)
                   (loop (+ i 1))
                   (%srfi207-raise (string-append who ": non-ASCII char in string") item)))))))
    (else
     (%srfi207-raise (string-append who ": invalid bytestring item") item))))

(define (%srfi207-write-item! bv pos item)
  (cond
    ((integer? item)
     (bytevector-u8-set! bv pos item)
     (+ pos 1))
    ((char? item)
     (bytevector-u8-set! bv pos (char->integer item))
     (+ pos 1))
    ((bytevector? item)
     (let ((n (bytevector-length item)))
       (if (> n 0) (bytevector-copy! bv pos item 0 n))
       (+ pos n)))
    ((string? item)
     (let ((n (string-length item)))
       (let loop ((i 0))
         (if (>= i n)
             (+ pos n)
             (begin
               (bytevector-u8-set! bv (+ pos i) (char->integer (string-ref item i)))
               (loop (+ i 1)))))))))

;; -----------------------------------------------------------------------
;; §2. Constructors & Conversions
;; -----------------------------------------------------------------------

(define (make-bytestring lst)
  (if (not (list? lst))
      (%srfi207-raise "make-bytestring: expected proper list" lst))
  (let ((total (let loop ((xs lst) (acc 0))
                 (if (null? xs)
                     acc
                     (loop (cdr xs) (+ acc (%srfi207-item-byte-length "make-bytestring" (car xs))))))))
    (let ((out (make-bytevector total 0)))
      (let loop ((xs lst) (pos 0))
        (if (null? xs)
            out
            (loop (cdr xs) (%srfi207-write-item! out pos (car xs))))))))

(define (bytestring . args)
  (make-bytestring args))

(define (make-bytestring! bv at lst)
  (%srfi207-check-bv "make-bytestring!" bv)
  (if (or (not (integer? at)) (< at 0) (not (list? lst)))
      (%srfi207-raise "make-bytestring!: invalid arguments" (list at lst)))
  (let* ((cap (bytevector-length bv))
         (need (let loop ((xs lst) (acc 0))
                 (if (null? xs)
                     acc
                     (loop (cdr xs) (+ acc (%srfi207-item-byte-length "make-bytestring!" (car xs))))))))
    (if (> (+ at need) cap)
        (%srfi207-raise "make-bytestring!: target bytevector too small" (list at need cap)))
    (let loop ((xs lst) (pos at))
      (if (null? xs)
          bv
          (loop (cdr xs) (%srfi207-write-item! bv pos (car xs)))))))

(define (make-bytestring-generator . args)
  (let ((bv (make-bytestring args))
        (idx-cell (cons 0 '())))
    (let ((len (bytevector-length bv)))
      (lambda ()
        (let ((i (car idx-cell)))
          (if (>= i len)
              (eof-object)
              (begin
                (set-car! idx-cell (+ i 1))
                (bytevector-u8-ref bv i))))))))

(define bytestring->list
  (case-lambda
    ((bv) (bytestring->list bv 0 (bytevector-length bv)))
    ((bv start) (bytestring->list bv start (bytevector-length bv)))
    ((bv start end)
     (%srfi207-check-range "bytestring->list" bv start end)
     (let loop ((i (- end 1)) (acc '()))
       (if (< i start)
           acc
           (let ((b (bytevector-u8-ref bv i)))
             (loop (- i 1)
                   (cons (if (and (>= b 32) (<= b 126)) (integer->char b) b)
                         acc))))))))

;; -----------------------------------------------------------------------
;; §3. Hex & RFC 4648 Base64 Codecs
;; -----------------------------------------------------------------------

(define *srfi207-hex-digits* "0123456789abcdef")
(define *srfi207-b64-std* "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

(define (bytevector->hex-string bv)
  (%srfi207-check-bv "bytevector->hex-string" bv)
  (let* ((len (bytevector-length bv))
         (out (make-string (* len 2))))
    (let loop ((i 0))
      (if (>= i len)
          out
          (let ((b (bytevector-u8-ref bv i))
                (j (* i 2)))
            (string-set! out j (string-ref *srfi207-hex-digits* (quotient b 16)))
            (string-set! out (+ j 1) (string-ref *srfi207-hex-digits* (modulo b 16)))
            (loop (+ i 1)))))))

(define (%srfi207-hex-nibble ch)
  (let ((c (char->integer ch)))
    (cond
      ((and (>= c 48) (<= c 57)) (- c 48))
      ((and (>= c 65) (<= c 70)) (+ 10 (- c 65)))
      ((and (>= c 97) (<= c 102)) (+ 10 (- c 97)))
      (else #f))))

(define (hex-string->bytevector str)
  (if (not (string? str))
      (%srfi207-raise "hex-string->bytevector: expected string" str))
  (let ((len (string-length str)))
    (if (not (= (modulo len 2) 0))
        (%srfi207-raise "hex-string->bytevector: odd-length hex string" str))
    (let* ((blen (quotient len 2))
           (out (make-bytevector blen 0)))
      (let loop ((i 0))
        (if (>= i blen)
            out
            (let* ((j (* i 2))
                   (hi (%srfi207-hex-nibble (string-ref str j)))
                   (lo (%srfi207-hex-nibble (string-ref str (+ j 1)))))
              (if (or (not hi) (not lo))
                  (%srfi207-raise "hex-string->bytevector: invalid hex char" str)
                  (begin
                    (bytevector-u8-set! out i (+ (* hi 16) lo))
                    (loop (+ i 1))))))))))

(define (%srfi207-b64-char idx d0 d1)
  (cond
    ((< idx 62) (string-ref *srfi207-b64-std* idx))
    ((= idx 62) d0)
    (else d1)))

(define (%srfi207-b64-val ch d0 d1)
  (let ((c (char->integer ch)))
    (cond
      ((and (>= c 65) (<= c 90)) (- c 65))
      ((and (>= c 97) (<= c 122)) (+ 26 (- c 97)))
      ((and (>= c 48) (<= c 57)) (+ 52 (- c 48)))
      ((char=? ch d0) 62)
      ((char=? ch d1) 63)
      (else #f))))

(define bytevector->base64
  (case-lambda
    ((bv) (bytevector->base64 bv "+/"))
    ((bv digits)
     (%srfi207-check-bv "bytevector->base64" bv)
     (if (or (not (string? digits)) (not (= (string-length digits) 2)))
         (%srfi207-raise "bytevector->base64: digits must be a 2-char string" digits))
     (let* ((d0 (string-ref digits 0))
            (d1 (string-ref digits 1))
            (len (bytevector-length bv))
            (out-len (* (quotient (+ len 2) 3) 4))
            (out (make-string out-len #\=)))
       (let loop ((i 0) (j 0))
         (if (>= i len)
             out
             (let* ((rem (- len i))
                    (b0 (bytevector-u8-ref bv i))
                    (b1 (if (>= rem 2) (bytevector-u8-ref bv (+ i 1)) 0))
                    (b2 (if (>= rem 3) (bytevector-u8-ref bv (+ i 2)) 0))
                    (c0 (quotient b0 4))
                    (c1 (+ (* (modulo b0 4) 16) (quotient b1 16)))
                    (c2 (+ (* (modulo b1 16) 4) (quotient b2 64)))
                    (c3 (modulo b2 64)))
               (string-set! out j (%srfi207-b64-char c0 d0 d1))
               (string-set! out (+ j 1) (%srfi207-b64-char c1 d0 d1))
               (if (>= rem 2)
                   (string-set! out (+ j 2) (%srfi207-b64-char c2 d0 d1)))
               (if (>= rem 3)
                   (string-set! out (+ j 3) (%srfi207-b64-char c3 d0 d1)))
               (loop (+ i 3) (+ j 4)))))))))

(define base64->bytevector
  (case-lambda
    ((str) (base64->bytevector str "+/"))
    ((str digits)
     (if (not (string? str))
         (%srfi207-raise "base64->bytevector: expected string" str))
     (if (or (not (string? digits)) (not (= (string-length digits) 2)))
         (%srfi207-raise "base64->bytevector: digits must be a 2-char string" digits))
     (let ((len (string-length str))
           (d0 (string-ref digits 0))
           (d1 (string-ref digits 1)))
       (if (not (= (modulo len 4) 0))
           (%srfi207-raise "base64->bytevector: length must be multiple of 4" str))
       (if (= len 0)
           (make-bytevector 0)
           (let* ((pad (cond
                         ((and (char=? (string-ref str (- len 1)) #\=)
                               (char=? (string-ref str (- len 2)) #\=)) 2)
                         ((char=? (string-ref str (- len 1)) #\=) 1)
                         (else 0)))
                  (out-len (- (* (quotient len 4) 3) pad))
                  (out (make-bytevector out-len 0)))
             (let loop ((i 0) (j 0))
               (if (>= i len)
                   out
                   (let* ((last-blk (= (+ i 4) len))
                          (ch0 (string-ref str i))
                          (ch1 (string-ref str (+ i 1)))
                          (ch2 (string-ref str (+ i 2)))
                          (ch3 (string-ref str (+ i 3)))
                          (v0 (%srfi207-b64-val ch0 d0 d1))
                          (v1 (%srfi207-b64-val ch1 d0 d1))
                          (eq2 (char=? ch2 #\=))
                          (eq3 (char=? ch3 #\=)))
                     (if (or (not v0) (not v1)
                             (and eq2 (not eq3))
                             (and (not last-blk) (or eq2 eq3)))
                         (%srfi207-raise "base64->bytevector: malformed base64 block" str)
                         (let ((v2 (if eq2 0 (%srfi207-b64-val ch2 d0 d1)))
                               (v3 (if eq3 0 (%srfi207-b64-val ch3 d0 d1))))
                           (if (or (not v2) (not v3))
                               (%srfi207-raise "base64->bytevector: invalid base64 char" str)
                               (begin
                                 (bytevector-u8-set! out j (+ (* v0 4) (quotient v1 16)))
                                 (if (not eq2)
                                     (bytevector-u8-set! out (+ j 1) (+ (* (modulo v1 16) 16) (quotient v2 4))))
                                 (if (not eq3)
                                     (bytevector-u8-set! out (+ j 2) (+ (* (modulo v2 4) 64) v3)))
                                 (loop (+ i 4) (+ j 3)))))))))))))))

;; -----------------------------------------------------------------------
;; §4. Lexicographic Comparisons
;; -----------------------------------------------------------------------

(define (%srfi207-cmp2 a b)
  (%srfi207-check-bv "bytestring-compare" a)
  (%srfi207-check-bv "bytestring-compare" b)
  (let* ((la (bytevector-length a))
         (lb (bytevector-length b))
         (n (if (< la lb) la lb)))
    (let loop ((i 0))
      (if (>= i n)
          (cond ((< la lb) -1) ((> la lb) 1) (else 0))
          (let ((ba (bytevector-u8-ref a i))
                (bb (bytevector-u8-ref b i)))
            (cond ((< ba bb) -1)
                  ((> ba bb) 1)
                  (else (loop (+ i 1)))))))))

(define (%srfi207-chain-cmp pred args)
  (if (null? args)
      #t
      (let loop ((prev (car args)) (rest (cdr args)))
        (if (null? rest)
            #t
            (if (pred (%srfi207-cmp2 prev (car rest)))
                (loop (car rest) (cdr rest))
                #f)))))

(define (bytestring=? a b . rest) (%srfi207-chain-cmp (lambda (c) (= c 0)) (cons a (cons b rest))))
(define (bytestring<? a b . rest) (%srfi207-chain-cmp (lambda (c) (< c 0)) (cons a (cons b rest))))
(define (bytestring>? a b . rest) (%srfi207-chain-cmp (lambda (c) (> c 0)) (cons a (cons b rest))))
(define (bytestring<=? a b . rest) (%srfi207-chain-cmp (lambda (c) (<= c 0)) (cons a (cons b rest))))
(define (bytestring>=? a b . rest) (%srfi207-chain-cmp (lambda (c) (>= c 0)) (cons a (cons b rest))))

;; -----------------------------------------------------------------------
;; §5. Searching, Splitting, Joining, Replacement & Trimming
;; -----------------------------------------------------------------------

(define (%srfi207-make-matcher who spec)
  (cond
    ((procedure? spec) spec)
    ((integer? spec)
     (if (and (>= spec 0) (<= spec 255))
         (lambda (b) (= b spec))
         (%srfi207-raise (string-append who ": byte out of range") spec)))
    ((char? spec)
     (let ((cp (char->integer spec)))
       (if (<= cp 127)
           (lambda (b) (= b cp))
           (%srfi207-raise (string-append who ": non-ASCII char") spec))))
    (else
     (%srfi207-raise (string-append who ": expected predicate, byte, or ASCII char") spec))))

(define bytestring-index
  (case-lambda
    ((bv pred) (bytestring-index bv pred 0 (bytevector-length bv)))
    ((bv pred start) (bytestring-index bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (%srfi207-check-range "bytestring-index" bv start end)
     (let ((match? (%srfi207-make-matcher "bytestring-index" pred)))
       (let loop ((i start))
         (cond
           ((>= i end) #f)
           ((match? (bytevector-u8-ref bv i)) i)
           (else (loop (+ i 1)))))))))

(define bytestring-index-right
  (case-lambda
    ((bv pred) (bytestring-index-right bv pred 0 (bytevector-length bv)))
    ((bv pred start) (bytestring-index-right bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (%srfi207-check-range "bytestring-index-right" bv start end)
     (let ((match? (%srfi207-make-matcher "bytestring-index-right" pred)))
       (let loop ((i (- end 1)))
         (cond
           ((< i start) #f)
           ((match? (bytevector-u8-ref bv i)) i)
           (else (loop (- i 1)))))))))

(define bytestring-break
  (case-lambda
    ((bv pred) (bytestring-break bv pred 0 (bytevector-length bv)))
    ((bv pred start) (bytestring-break bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (%srfi207-check-range "bytestring-break" bv start end)
     (let ((idx (bytestring-index bv pred start end)))
       (if idx
           (values (bytevector-copy bv start idx) (bytevector-copy bv idx end))
           (values (bytevector-copy bv start end) (make-bytevector 0)))))))

(define bytestring-span
  (case-lambda
    ((bv pred) (bytestring-span bv pred 0 (bytevector-length bv)))
    ((bv pred start) (bytestring-span bv pred start (bytevector-length bv)))
    ((bv pred start end)
     (%srfi207-check-range "bytestring-span" bv start end)
     (let* ((match? (%srfi207-make-matcher "bytestring-span" pred))
            (idx (let loop ((i start))
                   (cond
                     ((>= i end) end)
                     ((match? (bytevector-u8-ref bv i)) (loop (+ i 1)))
                     (else i)))))
       (values (bytevector-copy bv start idx) (bytevector-copy bv idx end))))))

(define (bytestring-starts-with? bv prefix)
  (%srfi207-check-bv "bytestring-starts-with?" bv)
  (%srfi207-check-bv "bytestring-starts-with?" prefix)
  (let ((blen (bytevector-length bv))
        (plen (bytevector-length prefix)))
    (if (< blen plen)
        #f
        (let loop ((i 0))
          (cond
            ((>= i plen) #t)
            ((not (= (bytevector-u8-ref bv i) (bytevector-u8-ref prefix i))) #f)
            (else (loop (+ i 1))))))))

(define (bytestring-ends-with? bv suffix)
  (%srfi207-check-bv "bytestring-ends-with?" bv)
  (%srfi207-check-bv "bytestring-ends-with?" suffix)
  (let ((blen (bytevector-length bv))
        (slen (bytevector-length suffix)))
    (if (< blen slen)
        #f
        (let ((off (- blen slen)))
          (let loop ((i 0))
            (cond
              ((>= i slen) #t)
              ((not (= (bytevector-u8-ref bv (+ off i)) (bytevector-u8-ref suffix i))) #f)
              (else (loop (+ i 1)))))))))

(define (bytestring-contains bv needle)
  (%srfi207-check-bv "bytestring-contains" bv)
  (%srfi207-check-bv "bytestring-contains" needle)
  (let ((blen (bytevector-length bv))
        (nlen (bytevector-length needle)))
    (cond
      ((= nlen 0) 0)
      ((> nlen blen) #f)
      (else
       (let ((limit (- blen nlen)))
         (let loop ((i 0))
           (if (> i limit)
               #f
               (let match ((j 0))
                 (cond
                   ((>= j nlen) i)
                   ((= (bytevector-u8-ref bv (+ i j)) (bytevector-u8-ref needle j))
                    (match (+ j 1)))
                   (else (loop (+ i 1))))))))))))

(define (%srfi207-split-find-sep bv sep start len)
  (if (bytevector? sep)
      (let ((slen (bytevector-length sep)))
        (if (= slen 0)
            (%srfi207-raise "bytestring-split: empty separator bytevector" sep))
        (let ((limit (- len slen)))
          (let loop ((i start))
            (if (> i limit)
                #f
                (let match ((j 0))
                  (cond
                    ((>= j slen) (cons i slen))
                    ((= (bytevector-u8-ref bv (+ i j)) (bytevector-u8-ref sep j))
                     (match (+ j 1)))
                    (else (loop (+ i 1)))))))))
      (let ((idx (bytestring-index bv sep start len)))
        (if idx (cons idx 1) #f))))

(define bytestring-split
  (case-lambda
    ((bv sep) (bytestring-split bv sep 'infix))
    ((bv sep grammar)
     (%srfi207-check-bv "bytestring-split" bv)
     (let ((len (bytevector-length bv)))
       (if (= len 0)
           (if (eq? grammar 'strict-infix)
               (%srfi207-raise "bytestring-split: empty bytevector with strict-infix" bv)
               '())
           (let* ((raw-parts
                    (let loop ((start 0) (acc '()))
                      (let ((hit (%srfi207-split-find-sep bv sep start len)))
                        (if (not hit)
                            (reverse (cons (bytevector-copy bv start len) acc))
                            (let ((pos (car hit))
                                  (slen (cdr hit)))
                              (loop (+ pos slen)
                                    (cons (bytevector-copy bv start pos) acc))))))))
             (cond
               ((or (eq? grammar 'infix) (eq? grammar 'strict-infix))
                raw-parts)
               ((eq? grammar 'prefix)
                (if (and (pair? raw-parts) (= (bytevector-length (car raw-parts)) 0))
                    (cdr raw-parts)
                    raw-parts))
               ((eq? grammar 'suffix)
                (let ((r (reverse raw-parts)))
                  (if (and (pair? r) (= (bytevector-length (car r)) 0))
                      (reverse (cdr r))
                      raw-parts)))
               (else
                (%srfi207-raise "bytestring-split: invalid grammar" grammar)))))))))

(define bytestring-join
  (case-lambda
    ((bvs delim) (bytestring-join bvs delim 'infix))
    ((bvs delim grammar)
     (if (not (list? bvs))
         (%srfi207-raise "bytestring-join: expected list of bytevectors" bvs))
     (%srfi207-check-bv "bytestring-join" delim)
     (if (and (null? bvs) (eq? grammar 'strict-infix))
         (%srfi207-raise "bytestring-join: empty list with strict-infix" bvs))
     (if (null? bvs)
         (make-bytevector 0)
         (let* ((dlen (bytevector-length delim))
                (items-len (let loop ((xs bvs) (acc 0) (cnt 0))
                             (if (null? xs)
                                 (cons acc cnt)
                                 (begin
                                   (%srfi207-check-bv "bytestring-join" (car xs))
                                   (loop (cdr xs) (+ acc (bytevector-length (car xs))) (+ cnt 1))))))
                (sum-bytes (car items-len))
                (cnt (cdr items-len))
                (num-delims (cond
                              ((or (eq? grammar 'infix) (eq? grammar 'strict-infix))
                               (- cnt 1))
                              ((or (eq? grammar 'prefix) (eq? grammar 'suffix))
                               cnt)
                              (else
                               (%srfi207-raise "bytestring-join: invalid grammar" grammar))))
                (out (make-bytevector (+ sum-bytes (* num-delims dlen)) 0)))
           (let loop ((xs bvs) (pos 0) (first? #t))
             (cond
               ((null? xs)
                (if (eq? grammar 'suffix)
                    (begin (if (> dlen 0) (bytevector-copy! out pos delim 0 dlen)) out)
                    out))
               ((and (eq? grammar 'prefix))
                (let* ((cur (car xs))
                       (clen (bytevector-length cur)))
                  (if (> dlen 0) (bytevector-copy! out pos delim 0 dlen))
                  (if (> clen 0) (bytevector-copy! out (+ pos dlen) cur 0 clen))
                  (loop (cdr xs) (+ (+ pos dlen) clen) #f)))
               (else
                (let* ((cur (car xs))
                       (clen (bytevector-length cur))
                       (p0 (if (and (not first?) (or (eq? grammar 'infix) (eq? grammar 'strict-infix) (eq? grammar 'suffix)))
                               (begin
                                 (if (> dlen 0) (bytevector-copy! out pos delim 0 dlen))
                                 (+ pos dlen))
                               pos)))
                  (if (> clen 0) (bytevector-copy! out p0 cur 0 clen))
                  (loop (cdr xs) (+ p0 clen) #f))))))))))

(define bytestring-replace
  (case-lambda
    ((bv1 bv2 start1 end1)
     (bytestring-replace bv1 bv2 start1 end1 0 (bytevector-length bv2)))
    ((bv1 bv2 start1 end1 start2)
     (bytestring-replace bv1 bv2 start1 end1 start2 (bytevector-length bv2)))
    ((bv1 bv2 start1 end1 start2 end2)
     (let ((len1 (%srfi207-check-range "bytestring-replace" bv1 start1 end1)))
       (%srfi207-check-range "bytestring-replace" bv2 start2 end2)
       (let* ((sub2-len (- end2 start2))
              (tail-len (- len1 end1))
              (out (make-bytevector (+ start1 (+ sub2-len tail-len)) 0)))
         (if (> start1 0) (bytevector-copy! out 0 bv1 0 start1))
         (if (> sub2-len 0) (bytevector-copy! out start1 bv2 start2 end2))
         (if (> tail-len 0) (bytevector-copy! out (+ start1 sub2-len) bv1 end1 len1))
         out)))))

(define bytestring-pad
  (case-lambda
    ((bv len char-or-byte)
     (%srfi207-check-bv "bytestring-pad" bv)
     (let* ((blen (bytevector-length bv))
            (pad-byte (if (char? char-or-byte) (char->integer char-or-byte) char-or-byte)))
       (if (or (< pad-byte 0) (> pad-byte 255))
           (%srfi207-raise "bytestring-pad: invalid pad byte" char-or-byte))
       (if (>= blen len)
           (bytevector-copy bv (- blen len) blen)
           (let* ((need (- len blen))
                  (out (make-bytevector len pad-byte)))
             (if (> blen 0) (bytevector-copy! out need bv 0 blen))
             out))))))

(define bytestring-pad-right
  (case-lambda
    ((bv len char-or-byte)
     (%srfi207-check-bv "bytestring-pad-right" bv)
     (let* ((blen (bytevector-length bv))
            (pad-byte (if (char? char-or-byte) (char->integer char-or-byte) char-or-byte)))
       (if (or (< pad-byte 0) (> pad-byte 255))
           (%srfi207-raise "bytestring-pad-right: invalid pad byte" char-or-byte))
       (if (>= blen len)
           (bytevector-copy bv 0 len)
           (let ((out (make-bytevector len pad-byte)))
             (if (> blen 0) (bytevector-copy! out 0 bv 0 blen))
             out))))))

(define (%srfi207-default-trim-pred b)
  (or (= b 32) (= b 9) (= b 10) (= b 13)))

(define (%srfi207-trim-bounds bv pred)
  (%srfi207-check-bv "bytestring-trim" bv)
  (let* ((len (bytevector-length bv))
         (match? (%srfi207-make-matcher "bytestring-trim" pred))
         (s (let lloop ((i 0))
              (if (and (< i len) (match? (bytevector-u8-ref bv i)))
                  (lloop (+ i 1))
                  i)))
         (e (let rloop ((j len))
              (if (and (> j s) (match? (bytevector-u8-ref bv (- j 1))))
                  (rloop (- j 1))
                  j))))
    (cons s e)))

(define bytestring-trim
  (case-lambda
    ((bv) (bytestring-trim bv %srfi207-default-trim-pred))
    ((bv pred)
     (let ((se (%srfi207-trim-bounds bv pred)))
       (bytevector-copy bv (car se) (bytevector-length bv))))))

(define bytestring-trim-right
  (case-lambda
    ((bv) (bytestring-trim-right bv %srfi207-default-trim-pred))
    ((bv pred)
     (let ((se (%srfi207-trim-bounds bv pred)))
       (bytevector-copy bv 0 (cdr se))))))

(define bytestring-trim-both
  (case-lambda
    ((bv) (bytestring-trim-both bv %srfi207-default-trim-pred))
    ((bv pred)
     (let ((se (%srfi207-trim-bounds bv pred)))
       (bytevector-copy bv (car se) (cdr se))))))
