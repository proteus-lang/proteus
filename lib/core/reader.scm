;;; =======================================================================
;;; Proteus Standard Library: reader.scm
;;; Hand-written recursive descent S-expression reader in pure Scheme
;;; Extended with R7RS Port Specification & Issue #534
;;; =======================================================================

;; §6.13.2 Input procedures: Lexical and character classification helpers

(define (proteus-char=? c expected)
  (and (not (eof-object? c))
       (char=? c expected)))

(define (proteus-is-whitespace? c)
  (or (proteus-char=? c #\space)
      (or (proteus-char=? c #\newline)
          (or (proteus-char=? c #\tab)
              (proteus-char=? c (integer->char 13))))))

(define (proteus-is-delimiter? c)
  (or (eof-object? c)
      (or (proteus-is-whitespace? c)
          (or (proteus-char=? c #\()
              (or (proteus-char=? c #\))
                  (or (proteus-char=? c #\;)
                      (or (proteus-char=? c #\")
                          (proteus-char=? c #\|))))))))

(define (proteus-is-digit? c)
  (and (not (eof-object? c))
       (let ((code (char->integer c)))
         (and (>= code 48) (<= code 57)))))

;;; -----------------------------------------------------------------------
;;; R7RS §6.2.6 string->number and Radix Support (CWE-190 Overflow Hardened)
;;; -----------------------------------------------------------------------

(define *proteus-fixnum-max* 288230376151711743)
(define *proteus-fixnum-min-abs* (+ *proteus-fixnum-max* 1))

(define (proteus-digit-value c radix)
  (if (eof-object? c)
      #f
      (let ((code (char->integer c)))
        (cond
          ;; '0' - '9'
          ((and (>= code 48) (<= code 57))
           (let ((val (- code 48)))
             (if (< val radix) val #f)))
          ;; 'a' - 'f'
          ((and (>= code 97) (<= code 102))
           (if (= radix 16)
               (+ (- code 97) 10)
               #f))
          ;; 'A' - 'F'
          ((and (>= code 65) (<= code 70))
           (if (= radix 16)
               (+ (- code 65) 10)
               #f))
          (else #f)))))

(define (%char-downcase-ascii c)
  (let ((code (char->integer c)))
    (if (and (>= code 65) (<= code 90))
        (integer->char (+ code 32))
        c)))

(define (%str-ci-eq-range? str start end target)
  (let ((tlen (string-length target)))
    (if (not (= (- end start) tlen))
        #f
        (let loop ((i 0))
          (if (= i tlen)
              #t
              (if (char=? (%char-downcase-ascii (string-ref str (+ start i)))
                          (string-ref target i))
                  (loop (+ i 1))
                  #f))))))

(define (%find-char-in-range str start end ch)
  (let loop ((i start))
    (cond
      ((>= i end) #f)
      ((char=? (string-ref str i) ch) i)
      (else (loop (+ i 1))))))

(define (%find-exp-in-range str start end)
  (let loop ((i start))
    (if (>= i end)
        #f
        (let ((c (%char-downcase-ascii (string-ref str i))))
          (if (or (char=? c #\e) (char=? c #\s) (char=? c #\f)
                  (char=? c #\d) (char=? c #\l))
              i
              (loop (+ i 1)))))))

(define (%parse-bignum-tail str pos end radix acc-bn)
  (let ((b-rad (fixnum->bignum radix)))
    (let loop ((i pos) (acc acc-bn))
      (if (>= i end)
          acc
          (let ((d (proteus-digit-value (string-ref str i) radix)))
            (if (not d)
                #f
                (loop (+ i 1)
                      (bignum-add (bignum-mul acc b-rad)
                                  (fixnum->bignum d)))))))))

(define (%parse-uint-range str start end radix limit)
  (if (>= start end)
      #f
      (let loop ((pos start) (acc 0) (count 0))
        (if (>= pos end)
            (if (= count 0) #f acc)
            (let ((d (proteus-digit-value (string-ref str pos) radix)))
              (if (not d)
                  #f
                  (let ((q (quotient limit radix))
                        (r (modulo limit radix)))
                    (if (or (> acc q) (and (= acc q) (> d r)))
                        (%parse-bignum-tail str pos end radix (fixnum->bignum acc))
                        (loop (+ pos 1)
                              (+ (* acc radix) d)
                              (+ count 1))))))))))

(define (%parse-signed-int-range str start end radix)
  (if (>= start end)
      #f
      (let* ((c0 (string-ref str start))
             (has-sign? (or (char=? c0 #\+) (char=? c0 #\-)))
             (neg? (char=? c0 #\-))
             (dstart (if has-sign? (+ start 1) start))
             (limit (if neg? *proteus-fixnum-min-abs* *proteus-fixnum-max*))
             (uval (%parse-uint-range str dstart end radix limit)))
        (if (not uval)
            #f
            (if (bignum? uval)
                (if neg?
                    (bignum-demote (bignum-negate uval))
                    (bignum-demote uval))
                (if neg? (- 0 uval) uval))))))

(define (%strip-decimal-zeros mant exp10)
  (let ((ten (fixnum->bignum 10)))
    (let loop ((m (if (bignum? mant) (bignum-demote mant) mant)) (e exp10))
      (if (or (and (fixnum? m) (= m 0))
              (and (bignum? m) (bignum-zero? m)))
          (cons 0 0)
          (if (bignum? m)
              (call-with-values
                  (lambda () (bignum-div-rem m ten))
                (lambda (q r)
                  (if (= (bignum->fixnum r) 0)
                      (loop (bignum-demote q) (+ e 1))
                      (cons m e))))
              (if (= (modulo m 10) 0)
                  (loop (quotient m 10) (+ e 1))
                  (cons m e)))))))

(define (%decimal-digit-count m)
  (let ((am (if (bignum? m) (bignum-abs m) (if (< m 0) (- 0 m) m)))
        (ten (fixnum->bignum 10)))
    (if (and (fixnum? am) (= am 0))
        1
        (let loop ((v am) (n 0))
          (if (or (and (fixnum? v) (= v 0))
                  (and (bignum? v) (bignum-zero? v)))
              n
              (if (bignum? v)
                  (call-with-values
                      (lambda () (bignum-div-rem v ten))
                    (lambda (q r)
                      (loop (bignum-demote q) (+ n 1))))
                  (loop (quotient v 10) (+ n 1))))))))

(define (%make-inexact-hp-or-rat neg? mant-abs exp10 exactness-pref)
  (let* ((signed-m (if neg?
                       (if (bignum? mant-abs)
                           (bignum-demote (bignum-negate mant-abs))
                           (- 0 mant-abs))
                       (if (bignum? mant-abs)
                           (bignum-demote mant-abs)
                           mant-abs)))
         (norm (%strip-decimal-zeros signed-m exp10))
         (m (car norm))
         (e (cdr norm))
         (dlen (%decimal-digit-count m))
         (sci-exp (+ (- dlen 1) e)))
    (cond
      ((eq? exactness-pref 'exact)
       (cond
         ((= e 0) m)
         ((> e 0) (bignum-demote (bignum-mul (%ensure-bignum m) (bignum-expt-10 e))))
         (else (make-rational m (bignum-demote (bignum-expt-10 (- 0 e)))))))
      ((or (< e -6) (>= sci-exp 15))
       (let* ((shift (+ e 6))
              (micros (cond
                        ((= shift 0) m)
                        ((> shift 0)
                         (bignum-demote (bignum-mul (%ensure-bignum m) (bignum-expt-10 shift))))
                        (else
                         (let ((den (bignum-demote (bignum-expt-10 (- 0 shift)))))
                           (if (or (bignum? m) (bignum? den))
                               (call-with-values
                                   (lambda () (bignum-div-rem (%ensure-bignum m) (%ensure-bignum den)))
                                 (lambda (q r) (bignum-demote q)))
                               (round-quotient m den)))))))
         (make-flonum-hp micros m e)))
      (else
       (let ((exact-rat
              (cond
                ((= e 0) m)
                ((> e 0) (* m (%int-expt 10 e)))
                (else (make-rational m (%int-expt 10 (- 0 e)))))))
         (inexact exact-rat))))))

(define (%parse-decimal-or-exp-range str start end)
  (if (>= start end)
      #f
      (let* ((c0 (string-ref str start))
             (has-sign? (or (char=? c0 #\+) (char=? c0 #\-)))
             (neg? (char=? c0 #\-))
             (mstart (if has-sign? (+ start 1) start))
             (exp-idx (%find-exp-in-range str mstart end))
             (mend (if exp-idx exp-idx end))
             (exp-val (if exp-idx
                          (%parse-signed-int-range str (+ exp-idx 1) end 10)
                          0)))
        (if (or (not exp-val) (>= mstart mend) (> exp-val 1024) (< exp-val -1024))
            #f
            (let ((dot-idx (%find-char-in-range str mstart mend #\.)))
              (if dot-idx
                  (let* ((ilen (- dot-idx mstart))
                         (flen (- mend (+ dot-idx 1)))
                         (ipart (if (= ilen 0)
                                    0
                                    (%parse-uint-range str mstart dot-idx 10 *proteus-fixnum-max*)))
                         (fpart-all (if (= flen 0)
                                        0
                                        (%parse-uint-range str (+ dot-idx 1) mend 10 *proteus-fixnum-max*))))
                    (if (or (and (= ilen 0) (= flen 0))
                            (not ipart)
                            (not fpart-all))
                        #f
                        (cond
                          ((and (equal? ipart 0) (equal? fpart-all 0))
                           (cons (if neg? 'inexact-neg-zero 'inexact-dec) (cons 0 0)))
                          ((> exp-val 308)
                           (cons 'inexact-inf (vector 'proteus-flonum-tag (if neg? 'neg-inf 'pos-inf))))
                          ((< exp-val -15)
                           (cons (if neg? 'inexact-neg-zero 'inexact-dec) (cons 0 0)))
                          (else
                           (let* ((fscale (if (= flen 0)
                                              1
                                              (bignum-demote (bignum-expt-10 flen))))
                                  (mant-abs (if (= flen 0)
                                                ipart
                                                (bignum-demote
                                                 (bignum-add (bignum-mul (%ensure-bignum ipart) (%ensure-bignum fscale))
                                                             (%ensure-bignum fpart-all))))))
                             (cons (if neg? 'inexact-dec-neg 'inexact-dec)
                                   (cons mant-abs (- exp-val flen))))))))
                  ;; No dot, must have exp-idx
                  (let ((ipart (%parse-uint-range str mstart mend 10 *proteus-fixnum-max*)))
                    (if (not ipart)
                        #f
                        (cond
                          ((equal? ipart 0)
                           (cons (if neg? 'inexact-neg-zero 'inexact-dec) (cons 0 0)))
                          ((> exp-val 308)
                           (cons 'inexact-inf (vector 'proteus-flonum-tag (if neg? 'neg-inf 'pos-inf))))
                          ((< exp-val -15)
                           (cons (if neg? 'inexact-neg-zero 'inexact-dec) (cons 0 0)))
                          (else
                           (cons (if neg? 'inexact-dec-neg 'inexact-dec)
                                 (cons ipart exp-val))))))))))))

(define (%parse-real-token str start end radix exactness-pref)
  (cond
    ((>= start end) #f)
    ((%str-ci-eq-range? str start end "+inf.0")
     (if (eq? exactness-pref 'exact) #f (vector 'proteus-flonum-tag 'pos-inf)))
    ((%str-ci-eq-range? str start end "-inf.0")
     (if (eq? exactness-pref 'exact) #f (vector 'proteus-flonum-tag 'neg-inf)))
    ((or (%str-ci-eq-range? str start end "+nan.0")
         (%str-ci-eq-range? str start end "-nan.0"))
     (if (eq? exactness-pref 'exact) #f (vector 'proteus-flonum-tag 'nan)))
    (else
     (let ((slash-idx (%find-char-in-range str start end #\/)))
       (if slash-idx
           (let ((n (%parse-signed-int-range str start slash-idx radix))
                 (d (%parse-uint-range str (+ slash-idx 1) end radix *proteus-fixnum-max*)))
             (if (and n d (or (and (fixnum? d) (> d 0))
                              (and (bignum? d) (bignum-positive? d))))
                 (let ((r (make-rational n d)))
                   (if (eq? exactness-pref 'inexact)
                       (inexact r)
                       r))
                 #f))
           (if (and (= radix 10)
                    (or (%find-char-in-range str start end #\.)
                        (%find-exp-in-range str start end)))
               (let ((dec-res (%parse-decimal-or-exp-range str start end)))
                 (if (not dec-res)
                     #f
                     (cond
                       ((eq? (car dec-res) 'inexact-inf)
                        (if (eq? exactness-pref 'exact) #f (cdr dec-res)))
                       ((eq? (car dec-res) 'inexact-neg-zero)
                        (if (eq? exactness-pref 'exact) 0 (make-flonum-micros 'neg-zero)))
                       (else
                        (%make-inexact-hp-or-rat
                         (eq? (car dec-res) 'inexact-dec-neg)
                         (car (cdr dec-res))
                         (cdr (cdr dec-res))
                         exactness-pref)))))
               (let ((ival (%parse-signed-int-range str start end radix)))
                 (if (not ival)
                     #f
                     (if (eq? exactness-pref 'inexact)
                         (inexact ival)
                         ival)))))))))

(define (%find-complex-split-sign str start end)
  (let loop ((i (- end 2)))
    (if (<= i start)
        #f
        (let ((c (string-ref str i))
              (prev (%char-downcase-ascii (string-ref str (- i 1)))))
          (if (and (or (char=? c #\+) (char=? c #\-))
                   (not (or (char=? prev #\e) (char=? prev #\s)
                            (char=? prev #\f) (char=? prev #\d)
                            (char=? prev #\l))))
              i
              (loop (- i 1)))))))

(define (%parse-complex-or-real str start end radix exactness-pref)
  (if (>= start end)
      #f
      (let ((at-idx (%find-char-in-range str start end #\@)))
        (if at-idx
            (let ((r (%parse-real-token str start at-idx radix exactness-pref))
                  (theta (%parse-real-token str (+ at-idx 1) end radix exactness-pref)))
              (if (and r theta)
                  (let ((z (make-polar r theta)))
                    (cond
                      ((eq? exactness-pref 'exact) (exact z))
                      ((eq? exactness-pref 'inexact) (inexact z))
                      (else z)))
                  #f))
            (let ((last-ch (%char-downcase-ascii (string-ref str (- end 1)))))
              (if (and (char=? last-ch #\i)
                       (not (%str-ci-eq-range? str start end "+inf.0"))
                       (not (%str-ci-eq-range? str start end "-inf.0")))
                  (cond
                    ((%str-ci-eq-range? str start end "+i")
                     (let ((one (if (eq? exactness-pref 'inexact) (inexact 1) 1))
                           (zero (if (eq? exactness-pref 'inexact) (inexact 0) 0)))
                       (make-rectangular zero one)))
                    ((%str-ci-eq-range? str start end "-i")
                     (let ((neg-one (if (eq? exactness-pref 'inexact) (inexact -1) -1))
                           (zero (if (eq? exactness-pref 'inexact) (inexact 0) 0)))
                       (make-rectangular zero neg-one)))
                    (else
                     (let ((split-idx (%find-complex-split-sign str start end)))
                       (if split-idx
                           (let* ((re (%parse-real-token str start split-idx radix exactness-pref))
                                  (im (cond
                                        ((= (+ split-idx 1) (- end 1))
                                         (let ((s (if (char=? (string-ref str split-idx) #\-) -1 1)))
                                           (if (eq? exactness-pref 'inexact) (inexact s) s)))
                                        (else
                                         (%parse-real-token str split-idx (- end 1) radix exactness-pref)))))
                             (if (and re im)
                                 (make-rectangular re im)
                                 #f))
                           ;; Pure imaginary with sign at start: +4i, -2.5i
                           (let ((c0 (string-ref str start)))
                             (if (or (char=? c0 #\+) (char=? c0 #\-))
                                 (let ((im (%parse-real-token str start (- end 1) radix exactness-pref)))
                                   (if im
                                       (let ((zero (if (inexact? im) (inexact 0) 0)))
                                         (make-rectangular zero im))
                                       #f))
                                 #f))))))
                  (%parse-real-token str start end radix exactness-pref)))))))

(define (string->number-core str radix explicit-radix?)
  (if (not (string? str))
      #f
      (let ((len (string-length str)))
        (if (= len 0)
            #f
            (let* ((lead-sign? (and (>= len 3)
                                    (or (char=? (string-ref str 0) #\+)
                                        (char=? (string-ref str 0) #\-))
                                    (char=? (string-ref str 1) #\#)))
                   (start-idx (if lead-sign? 1 0)))
              (let parse-prefix ((i start-idx)
                                 (radix-found #f)
                                 (exactness-found #f))
                (if (and (< (+ i 1) len)
                         (char=? (string-ref str i) #\#))
                    (let ((c (%char-downcase-ascii (string-ref str (+ i 1)))))
                      (cond
                        ((char=? c #\b)
                         (if radix-found #f (parse-prefix (+ i 2) 2 exactness-found)))
                        ((char=? c #\o)
                         (if radix-found #f (parse-prefix (+ i 2) 8 exactness-found)))
                        ((char=? c #\d)
                         (if radix-found #f (parse-prefix (+ i 2) 10 exactness-found)))
                        ((char=? c #\x)
                         (if radix-found #f (parse-prefix (+ i 2) 16 exactness-found)))
                        ((char=? c #\e)
                         (if exactness-found #f (parse-prefix (+ i 2) radix-found 'exact)))
                        ((char=? c #\i)
                         (if exactness-found #f (parse-prefix (+ i 2) radix-found 'inexact)))
                        (else #f)))
                    (let ((effective-radix
                           (cond
                             ((and radix-found explicit-radix?)
                              (if (= radix-found radix) radix #f))
                             (radix-found radix-found)
                             (else radix))))
                      (if (or (not effective-radix)
                              (not (or (= effective-radix 2)
                                       (= effective-radix 8)
                                       (= effective-radix 10)
                                       (= effective-radix 16))))
                          #f
                          (if lead-sign?
                              (if (or (>= i len)
                                      (char=? (string-ref str i) #\+)
                                      (char=? (string-ref str i) #\-))
                                  #f
                                  (let ((s2 (string-append (string (string-ref str 0))
                                                           (substring str i len))))
                                    (%parse-complex-or-real s2 0 (string-length s2) effective-radix exactness-found)))
                              (%parse-complex-or-real str i len effective-radix exactness-found)))))))))))

(define (string->number-radix s r)
  (string->number-core s r #t))

(define-syntax string->number
  (syntax-rules ()
    ((string->number s) (string->number-core s 10 #f))
    ((string->number s r) (string->number-core s r #t))))

(define (proteus-skip-ws-port p)
  (let ((c (port-peek-char p)))
    (cond
      ((eof-object? c) c)
      ((proteus-is-whitespace? c)
       (port-read-char p)
       (proteus-skip-ws-port p))
      ((proteus-char=? c #\;)
       (let skip-comment ()
         (let ((ch (port-read-char p)))
           (cond
             ((eof-object? ch) ch)
             ((proteus-char=? ch #\newline) (proteus-skip-ws-port p))
             (else (skip-comment))))))
      (else c))))

(define (proteus-chars->string chars)
  (let* ((len (length chars))
         (res (make-string len)))
    (let loop ((i 0) (cs chars))
      (if (null? cs)
          res
          (begin
            (string-set! res i (car cs))
            (loop (+ i 1) (cdr cs)))))))

(define (%proteus-read-symbol-or-keyword p tok)
  (let* ((s (if (%proteus-port-fold-case? p) (string-foldcase tok) tok))
         (len (string-length s)))
    (if (and (> len 1) (proteus-char=? (string-ref s (- len 1)) #\:))
        (string->keyword (substring s 0 (- len 1)))
        (string->symbol s))))

;;; Read the rest of a symbol whose leading '.' has already been consumed
(define (proteus-read-dot-symbol p)
  (let loop ((acc (list #\.)))
    (let ((next (port-peek-char p)))
      (if (or (eof-object? next) (proteus-is-delimiter? next))
          (let* ((tok (proteus-chars->string (reverse acc)))
                 (n (string->number-core tok 10 #f)))
            (if n
                n
                (%proteus-read-symbol-or-keyword p tok)))
          (begin
            (port-read-char p)
            (loop (cons next acc)))))))

(define (proteus-skip-block-comment! p)
  (let loop ((depth 1))
    (if (= depth 0)
        #t
        (let ((ch (port-read-char p)))
          (cond
            ((eof-object? ch)
             (error "read: unexpected EOF inside block comment" (port-filename p)))
            ((and (proteus-char=? ch #\#) (proteus-char=? (port-peek-char p) #\|))
             (port-read-char p)
             (loop (+ depth 1)))
            ((and (proteus-char=? ch #\|) (proteus-char=? (port-peek-char p) #\#))
             (port-read-char p)
             (loop (- depth 1)))
            (else
             (loop depth)))))))

(define (%proteus-valid-scalar? cp)
  (and (>= cp 0)
       (<= cp #x10FFFF)
       (not (and (>= cp #xD800) (<= cp #xDFFF)))))

(define (%proteus-read-hex-escape-rev p acc)
  (let loop ((val 0) (count 0))
    (let ((ch (port-read-char p)))
      (cond
        ((eof-object? ch)
         (error "read: unexpected EOF in \\x hex escape" (port-filename p)))
        ((proteus-char=? ch #\;)
         (if (= count 0)
             (error "read: empty \\x hex escape" (port-filename p)))
         (if (not (%proteus-valid-scalar? val))
             (error "read: invalid unicode scalar value in \\x escape" val))
         (%utf8-push-cp val acc))
        (else
         (let ((d (proteus-digit-value ch 16)))
           (if d
               (let ((nv (+ (* val 16) d)))
                 (if (> nv #x10FFFF)
                     (error "read: \\x hex escape exceeds #x10FFFF" nv)
                     (loop nv (+ count 1))))
               (error "read: invalid hex digit in \\x escape" ch))))))))

(define (%proteus-parse-hex-string str start end)
  (if (>= start end)
      (error "read: empty hex character literal" str))
  (let loop ((i start) (val 0))
    (if (= i end)
        (if (%proteus-valid-scalar? val)
            val
            (error "read: invalid unicode scalar value" val))
        (let ((d (proteus-digit-value (string-ref str i) 16)))
          (if d
              (let ((nv (+ (* val 16) d)))
                (if (> nv #x10FFFF)
                    (error "read: hex character literal exceeds #x10FFFF" nv)
                    (loop (+ i 1) nv)))
              (error "read: invalid hex digit in character literal" str))))))

(define (%proteus-intraline-ws? ch)
  (or (proteus-char=? ch #\space) (proteus-char=? ch #\tab)))

(define (%proteus-skip-str-continuation p)
  (let skip-pre ()
    (let ((nx (port-peek-char p)))
      (if (%proteus-intraline-ws? nx)
          (begin (port-read-char p) (skip-pre))
          (cond
            ((proteus-char=? nx #\newline)
             (port-read-char p))
            ((proteus-char=? nx (integer->char 13))
             (port-read-char p)
             (if (proteus-char=? (port-peek-char p) #\newline)
                 (port-read-char p)))
            (else
             (error "read: expected line ending after backslash in string" (port-filename p)))))))
  (let skip-post ()
    (if (%proteus-intraline-ws? (port-peek-char p))
        (begin (port-read-char p) (skip-post)))))

(define *proteus-port-fold-case-box* (cons '() '()))

(define (%proteus-port-fold-case? p)
  (let ((cell (assq p (car *proteus-port-fold-case-box*))))
    (if cell (cdr cell) #f)))

(define (%proteus-set-port-fold-case! p flag)
  (let* ((entries (car *proteus-port-fold-case-box*))
         (cell (assq p entries)))
    (if cell
        (set-cdr! cell flag)
        (if (>= (length entries) 256)
            (set-car! *proteus-port-fold-case-box* (list (cons p flag)))
            (set-car! *proteus-port-fold-case-box* (cons (cons p flag) entries))))))

(define *proteus-reader-labels-box* (cons '() '()))
(define *proteus-datum-placeholder-tag* (cons '%proteus-datum-placeholder '()))

(define (%proteus-placeholder? x)
  (and (vector? x)
       (= (vector-length x) 2)
       (eq? (vector-ref x 0) *proteus-datum-placeholder-tag*)))

(define (%proteus-patch-datum! root placeholder target)
  (let ((visited (cons '() '())))
    (let walk ((node root))
      (cond
        ((pair? node)
         (if (not (memq node (car visited)))
             (begin
               (set-car! visited (cons node (car visited)))
               (if (eq? (car node) placeholder)
                   (set-car! node target)
                   (walk (car node)))
               (if (eq? (cdr node) placeholder)
                   (set-cdr! node target)
                   (walk (cdr node))))))
        ((vector? node)
         (if (not (memq node (car visited)))
             (begin
               (set-car! visited (cons node (car visited)))
               (let ((len (vector-length node)))
                 (let loop ((i 0))
                   (if (< i len)
                       (let ((el (vector-ref node i)))
                         (if (eq? el placeholder)
                             (vector-set! node i target)
                             (walk el))
                         (loop (+ i 1)))))))))))))

(define (proteus-read-pipe-symbol p)
  (port-read-char p) ; consume opening '|'
  (let loop ((acc '()))
    (let ((ch (port-read-char p)))
      (cond
        ((eof-object? ch)
         (error "read: unexpected EOF while reading pipe symbol" (port-filename p)))
        ((proteus-char=? ch #\|)
         (string->symbol (proteus-chars->string (reverse acc))))
        ((proteus-char=? ch #\\)
         (let ((esc (port-read-char p)))
           (cond
             ((eof-object? esc)
              (error "read: unexpected EOF after backslash in pipe symbol" (port-filename p)))
             ((proteus-char=? esc #\a) (loop (cons (integer->char 7) acc)))
             ((proteus-char=? esc #\b) (loop (cons (integer->char 8) acc)))
             ((proteus-char=? esc #\t) (loop (cons #\tab acc)))
             ((proteus-char=? esc #\n) (loop (cons #\newline acc)))
             ((proteus-char=? esc #\r) (loop (cons (integer->char 13) acc)))
             ((proteus-char=? esc #\x) (loop (%proteus-read-hex-escape-rev p acc)))
             (else (loop (cons esc acc))))))
        (else
         (loop (cons ch acc)))))))

(define *proteus-reader-skip* (cons '%proteus-reader-skip '()))

(define (%proteus-read-error msg . irrs)
  (raise (cons 'read-error (cons msg irrs))))

(define (proteus-read-seq-elems p close-err)
  (let loop ((acc '()))
    (let ((c (proteus-skip-ws-port p)))
      (cond
        ((eof-object? c)
         (%proteus-read-error close-err (port-filename p)))
        ((proteus-char=? c #\))
         (port-read-char p)
         (reverse acc))
        (else
         (let ((elem (port-read-or-skip p)))
           (if (eq? elem *proteus-reader-skip*)
               (loop acc)
               (loop (cons elem acc)))))))))

(define (port-read-top-datum p)
  (let ((v (port-read-or-skip p)))
    (if (eq? v *proteus-reader-skip*)
        (port-read-top-datum p)
        v)))

(define (port-read p)
  (let ((prev (car *proteus-reader-labels-box*)))
    (set-car! *proteus-reader-labels-box* '())
    (let ((res (port-read-top-datum p)))
      (set-car! *proteus-reader-labels-box* prev)
      res)))

(define (port-read-or-skip p)
  (let ((c (proteus-skip-ws-port p)))
    (cond
      ((eof-object? c) c)

      ;; Pipe-delimited R7RS symbol: |...|
      ((proteus-char=? c #\|)
       (proteus-read-pipe-symbol p))

      ;; List or Empty list: ( ... )
      ((proteus-char=? c #\()
       (port-read-char p) ; consume '('
       (let read-list ((has-elem? #f))
         (let ((c2 (proteus-skip-ws-port p)))
           (cond
             ((eof-object? c2)
              (%proteus-read-error "read: unexpected EOF while reading list" (port-filename p)))
             ((proteus-char=? c2 #\))
              (port-read-char p) ; consume ')'
              '())
             ((proteus-char=? c2 #\.)
              (port-read-char p) ; consume '.'
              (if (proteus-is-delimiter? (port-peek-char p))
                  ;; Lone '.': dotted pair tail (must follow at least one datum, R7RS §7.1.2)
                  (if (not has-elem?)
                      (%proteus-read-error "read: unexpected '.' at start of list" (port-filename p))
                      (let ((cdr-val (port-read-top-datum p)))
                        (if (eof-object? cdr-val)
                            (%proteus-read-error "read: unexpected EOF while reading dotted pair tail" (port-filename p))
                            (let wait-close ()
                              (let ((c3 (proteus-skip-ws-port p)))
                                (cond
                                  ((eof-object? c3)
                                   (%proteus-read-error "read: unexpected EOF expecting ')' after dotted pair" (port-filename p)))
                                  ((proteus-char=? c3 #\))
                                   (port-read-char p) ; consume ')'
                                   cdr-val)
                                  ((proteus-char=? c3 #\#)
                                   (port-read-char p) ; consume '#'
                                   (let ((c4 (port-read-char p)))
                                     (cond
                                       ((proteus-char=? c4 #\|)
                                        (proteus-skip-block-comment! p)
                                        (wait-close))
                                       ((proteus-char=? c4 #\;)
                                        (let ((sk (port-read-top-datum p)))
                                          (if (eof-object? sk)
                                              (%proteus-read-error "read: unexpected EOF after #; comment" (port-filename p))))
                                        (wait-close))
                                       (else
                                        (%proteus-read-error "read: expected ')' after dotted pair value" (port-filename p))))))
                                  (else
                                   (%proteus-read-error "read: expected ')' after dotted pair value" (port-filename p)))))))))
                  ;; Token starting with '.' (e.g. the ellipsis '...')
                  (let ((elem (proteus-read-dot-symbol p)))
                    (cons elem (read-list #t)))))
             (else
              (let ((elem (port-read-or-skip p)))
                (if (eq? elem *proteus-reader-skip*)
                    (read-list has-elem?)
                    (cons elem (read-list #t)))))))))

      ;; Quote: 'datum => (quote datum)
      ((proteus-char=? c #\')
       (port-read-char p) ; consume '\''
       (let ((datum (port-read-top-datum p)))
         (if (eof-object? datum)
             (error "read: unexpected EOF after quote" (port-filename p))
             (list 'quote datum))))

      ;; Quasiquote: `datum => (quasiquote datum)
      ((proteus-char=? c #\`)
       (port-read-char p) ; consume '`'
       (let ((datum (port-read-top-datum p)))
         (if (eof-object? datum)
             (error "read: unexpected EOF after quasiquote" (port-filename p))
             (list 'quasiquote datum))))

      ;; Unquote: ,datum => (unquote datum), ,@datum => (unquote-splicing datum)
      ((proteus-char=? c #\,)
       (port-read-char p) ; consume ','
       (if (proteus-char=? (port-peek-char p) #\@)
           (begin
             (port-read-char p) ; consume '@'
             (let ((datum (port-read-top-datum p)))
               (if (eof-object? datum)
                   (error "read: unexpected EOF after unquote-splicing" (port-filename p))
                   (list 'unquote-splicing datum))))
           (let ((datum (port-read-top-datum p)))
             (if (eof-object? datum)
                 (error "read: unexpected EOF after unquote" (port-filename p))
                 (list 'unquote datum)))))

      ;; String: "..."
      ((proteus-char=? c #\")
       (port-read-char p) ; consume '"'
       (let read-str ((acc '()))
         (let ((ch (port-read-char p)))
           (cond
             ((eof-object? ch)
              (%proteus-read-error "read: unexpected EOF while reading string literal" (port-filename p)))
             ((proteus-char=? ch #\")
              (proteus-chars->string (reverse acc)))
             ((proteus-char=? ch #\\)
              (let ((escaped (port-read-char p)))
                (cond
                  ((eof-object? escaped)
                   (%proteus-read-error "read: unexpected EOF after backslash in string" (port-filename p)))
                  ((proteus-char=? escaped #\a) (read-str (cons (integer->char 7) acc)))
                  ((proteus-char=? escaped #\b) (read-str (cons (integer->char 8) acc)))
                  ((proteus-char=? escaped #\t) (read-str (cons #\tab acc)))
                  ((proteus-char=? escaped #\n) (read-str (cons #\newline acc)))
                  ((proteus-char=? escaped #\r) (read-str (cons (integer->char 13) acc)))
                  ((proteus-char=? escaped #\x) (read-str (%proteus-read-hex-escape-rev p acc)))
                  ((or (proteus-char=? escaped #\space) (proteus-char=? escaped #\tab))
                   (%proteus-skip-str-continuation p)
                   (read-str acc))
                  ((proteus-char=? escaped #\newline)
                   (let skip-post ()
                     (if (%proteus-intraline-ws? (port-peek-char p))
                         (begin (port-read-char p) (skip-post))))
                   (read-str acc))
                  ((proteus-char=? escaped (integer->char 13))
                   (if (proteus-char=? (port-peek-char p) #\newline)
                       (port-read-char p))
                   (let skip-post ()
                     (if (%proteus-intraline-ws? (port-peek-char p))
                         (begin (port-read-char p) (skip-post))))
                   (read-str acc))
                  (else (read-str (cons escaped acc))))))
             (else
              (read-str (cons ch acc)))))))

      ;; Boolean, Character, Vector, Bytevector, Directives, or Datum Labels
      ((proteus-char=? c #\#)
       (port-read-char p) ; consume '#'
       (let ((c2 (port-read-char p)))
         (cond
           ((proteus-char=? c2 #\|)
            (proteus-skip-block-comment! p)
            *proteus-reader-skip*)
           ((proteus-char=? c2 #\;)
            (let ((sk (port-read-top-datum p)))
              (if (eof-object? sk)
                  (%proteus-read-error "read: unexpected EOF after #; comment" (port-filename p))))
            *proteus-reader-skip*)
           ((proteus-char=? c2 #\!)
            (let read-dir ((acc '()))
              (let ((next (port-peek-char p)))
                (if (or (proteus-is-delimiter? next) (eof-object? next))
                    (let ((dir (proteus-chars->string (reverse acc))))
                      (cond
                        ((string=? dir "fold-case")
                         (%proteus-set-port-fold-case! p #t)
                         *proteus-reader-skip*)
                        ((string=? dir "no-fold-case")
                         (%proteus-set-port-fold-case! p #f)
                         *proteus-reader-skip*)
                        (else
                         (error "read: unsupported #! directive" dir))))
                    (begin
                      (port-read-char p)
                      (read-dir (cons next acc)))))))
           ((proteus-is-digit? c2)
            (let read-lbl ((id (proteus-digit-value c2 10)))
              (let ((nx (port-read-char p)))
                (cond
                  ((eof-object? nx)
                   (error "read: unexpected EOF in datum label" (port-filename p)))
                  ((proteus-is-digit? nx)
                   (let ((nid (+ (* id 10) (proteus-digit-value nx 10))))
                     (if (> nid 1000000)
                         (error "read: datum label id exceeds maximum" nid)
                         (read-lbl nid))))
                  ((proteus-char=? nx #\=)
                   (let ((tbl (car *proteus-reader-labels-box*)))
                     (if (>= (length tbl) 256)
                         (error "read: too many datum labels in single read" id))
                     (let* ((placeholder (vector *proteus-datum-placeholder-tag* id))
                            (cell (cons id placeholder)))
                       (set-car! *proteus-reader-labels-box* (cons cell tbl))
                       (let ((val (port-read-top-datum p)))
                         (if (eof-object? val)
                             (error "read: unexpected EOF after datum label definition" id))
                         (if (eq? val placeholder)
                             (error "read: self-referential direct datum label" id))
                         (set-cdr! cell val)
                         (%proteus-patch-datum! val placeholder val)
                         val))))
                  ((proteus-char=? nx #\#)
                   (let ((found (assv id (car *proteus-reader-labels-box*))))
                     (if found
                         (cdr found)
                         (error "read: undefined datum label" id))))
                  (else
                   (error "read: invalid datum label terminator" nx))))))
           ((proteus-char=? c2 #\:)
            (let read-kw ((acc (list #\:)))
              (let ((next (port-peek-char p)))
                (if (or (proteus-is-delimiter? next) (eof-object? next))
                    (string->symbol (proteus-chars->string (reverse acc)))
                    (begin
                      (port-read-char p)
                      (read-kw (cons next acc)))))))
           ((or (proteus-char=? c2 #\t) (proteus-char=? c2 #\T))
            (let ((next (port-peek-char p)))
              (if (or (proteus-is-delimiter? next) (eof-object? next))
                  #t
                  (let read-true ((acc (list c2)))
                    (let ((nx (port-peek-char p)))
                      (if (or (proteus-is-delimiter? nx) (eof-object? nx))
                          (let ((s (proteus-chars->string (reverse acc))))
                            (if (%str-ci-eq-range? s 0 (string-length s) "true")
                                #t
                                (error "read: invalid # syntax" s)))
                          (begin
                            (port-read-char p)
                            (read-true (cons nx acc)))))))))
           ((or (proteus-char=? c2 #\f) (proteus-char=? c2 #\F))
            (let ((next (port-peek-char p)))
              (if (or (proteus-is-delimiter? next) (eof-object? next))
                  #f
                  (let read-false ((acc (list c2)))
                    (let ((nx (port-peek-char p)))
                      (if (or (proteus-is-delimiter? nx) (eof-object? nx))
                          (let ((s (proteus-chars->string (reverse acc))))
                            (if (%str-ci-eq-range? s 0 (string-length s) "false")
                                #f
                                (error "read: invalid # syntax" s)))
                          (begin
                            (port-read-char p)
                            (read-false (cons nx acc)))))))))
           ;; R7RS Radix & Exactness Prefixes for numbers: #b, #o, #d, #x, #e, #i
           ((or (proteus-char=? c2 #\b) (proteus-char=? c2 #\B)
                (proteus-char=? c2 #\o) (proteus-char=? c2 #\O)
                (proteus-char=? c2 #\d) (proteus-char=? c2 #\D)
                (proteus-char=? c2 #\x) (proteus-char=? c2 #\X)
                (proteus-char=? c2 #\e) (proteus-char=? c2 #\E)
                (proteus-char=? c2 #\i) (proteus-char=? c2 #\I))
            (let read-num-token ((acc (list c2 #\#)))
              (let ((next (port-peek-char p)))
                (if (or (proteus-is-delimiter? next) (eof-object? next))
                    (let* ((num-str (proteus-chars->string (reverse acc)))
                           (n (string->number-core num-str 10 #f)))
                      (if n
                          n
                          (error "read: invalid number syntax" num-str)))
                    (begin
                      (port-read-char p)
                      (read-num-token (cons next acc)))))))
           ((proteus-char=? c2 #\() ; Vector literal #( ... )
            (let* ((elems (proteus-read-seq-elems p "read: unexpected EOF while reading vector literal"))
                   (n (let count-lp ((xs elems) (k 0))
                        (if (null? xs) k (count-lp (cdr xs) (+ k 1)))))
                   (v (make-vector n)))
              (let fill-lp ((xs elems) (i 0))
                (if (null? xs)
                    v
                    (begin
                      (vector-set! v i (car xs))
                      (fill-lp (cdr xs) (+ i 1)))))))
           ((and (or (proteus-char=? c2 #\u) (proteus-char=? c2 #\U))
                 (proteus-char=? (port-peek-char p) #\8))
            (port-read-char p) ; consume '8'
            (let ((c3 (proteus-skip-ws-port p)))
              (if (proteus-char=? c3 #\()
                  (begin
                    (port-read-char p) ; consume '('
                    (let* ((elems (proteus-read-seq-elems p "read: unexpected EOF while reading bytevector literal"))
                           (n (length elems))
                           (bv (%make-bytevector n)))
                      (let fill-bv ((xs elems) (i 0))
                        (if (null? xs)
                            bv
                            (let ((b (car xs)))
                              (if (and (integer? b) (exact? b) (>= b 0) (<= b 255))
                                  (begin
                                    (bytevector-u8-set! bv i b)
                                    (fill-bv (cdr xs) (+ i 1)))
                                  (error "read: bytevector element must be exact integer 0..255" b)))))))
                  (error "read: expected '(' after #u8" (port-filename p)))))
           ((proteus-char=? c2 #\\)
            (let ((c3 (port-read-char p)))
              (if (eof-object? c3)
                  (error "read: unexpected EOF in character literal" (port-filename p)))
              (let read-char-name ((acc (list c3)))
                (let ((next (port-peek-char p)))
                  (if (or (proteus-is-delimiter? next) (eof-object? next))
                      (let* ((name (proteus-chars->string (reverse acc)))
                             (len (string-length name)))
                        (if (= len 1)
                            c3
                            (let ((dec (%utf8-decode-at name 0 len)))
                              (if (= (cdr dec) len)
                                  (integer->char (car dec))
                                  (cond
                                    ((or (proteus-char=? c3 #\x) (proteus-char=? c3 #\X))
                                     (integer->char (%proteus-parse-hex-string name 1 len)))
                                    ((%str-ci-eq-range? name 0 len "null")      (integer->char 0))
                                    ((%str-ci-eq-range? name 0 len "alarm")     (integer->char 7))
                                    ((%str-ci-eq-range? name 0 len "backspace") (integer->char 8))
                                    ((%str-ci-eq-range? name 0 len "tab")       #\tab)
                                    ((%str-ci-eq-range? name 0 len "newline")   #\newline)
                                    ((%str-ci-eq-range? name 0 len "return")    (integer->char 13))
                                    ((%str-ci-eq-range? name 0 len "escape")    (integer->char 27))
                                    ((%str-ci-eq-range? name 0 len "space")     #\space)
                                    ((%str-ci-eq-range? name 0 len "delete")    (integer->char 127))
                                    (else (error "read: unknown character name" name)))))))
                      (begin
                        (port-read-char p)
                        (read-char-name (cons next acc))))))))
           (else #f))))

      ;; Numbers and Symbols / Identifiers
      (else
       (let read-token ((acc '()))
         (let ((next (port-peek-char p)))
           (if (or (proteus-is-delimiter? next) (eof-object? next))
               (let* ((chars (reverse acc))
                      (len (length chars)))
                 (cond
                   ((= len 0)
                    (if (not (eof-object? next))
                        (begin
                          (port-read-char p)
                          (%proteus-read-error "read: unexpected delimiter" next)))
                    #f)
                   ((and (= len 1) (proteus-char=? (car chars) #\.))
                    (%proteus-read-error "read: unexpected '.'" (port-filename p)))
                   ;; Check if number
                   ((and (>= len 1)
                         (or (proteus-is-digit? (car chars))
                             (and (or (proteus-char=? (car chars) #\-)
                                      (proteus-char=? (car chars) #\+)
                                      (proteus-char=? (car chars) #\.))
                                  (> len 1))))
                    (let* ((num-str (proteus-chars->string chars))
                           (n (string->number-core num-str 10 #f)))
                      (if n
                          n
                          (%proteus-read-symbol-or-keyword p num-str))))
                   ;; Otherwise, Symbol or Keyword (SRFI 88)
                   (else
                    (let ((tok (proteus-chars->string chars)))
                      (%proteus-read-symbol-or-keyword p tok)))))
               (begin
                 (port-read-char p)
                 (read-token (cons next acc))))))))))

;;; -----------------------------------------------------------------------
;;; §6.13.2 R7RS Standard Macros and Compatibility Wrappers: read
;;; -----------------------------------------------------------------------

(define (read-from-port p)
  (port-read p))

(define (port-read-with-source-info p)
  (let ((c (proteus-skip-ws-port p)))
    (if (eof-object? c)
        c
        (let ((fn (port-filename p))
              (line (port-line p))
              (col (port-col p))
              (datum (port-read p)))
          (if (eof-object? datum)
              datum
              (list '%source-loc fn line col datum))))))

(define (read-with-source-info p)
  (port-read-with-source-info p))

(define-syntax read
  (syntax-rules ()
    ((read) (port-read (current-input-port)))
    ((read p) (port-read p))))
