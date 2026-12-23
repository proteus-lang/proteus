;;; =======================================================================
;;; Proteus Core Library: SRFI 178 (Bitvectors)
;;; Path: lib/core/bitvector.scm
;;; Packed bytevector + bit-length representation:
;;;   (vector 'srfi178-bitvector len buf)
;;; Pure (scheme base) subset: 2-arg +/*, car/cdr only, no first-class prims.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; §1. Internal Helpers & Bit Conversions
;;; -----------------------------------------------------------------------

(define *bv-pow2-table* '#(1 2 4 8 16 32 64 128))

(define (%bv-byte-count bit-len)
  (quotient (+ bit-len 7) 8))

(define (bit->integer bit)
  (cond
    ((or (eqv? bit 0) (eq? bit #f)) 0)
    ((or (eqv? bit 1) (eq? bit #t)) 1)
    (else (error "bit->integer: invalid bit" bit))))

(define (bit->boolean bit)
  (cond
    ((or (eqv? bit 0) (eq? bit #f)) #f)
    ((or (eqv? bit 1) (eq? bit #t)) #t)
    (else (error "bit->boolean: invalid bit" bit))))

(define (bitvector? obj)
  (and (vector? obj)
       (= (vector-length obj) 3)
       (eq? (vector-ref obj 0) 'srfi178-bitvector)))

(define (%bv-assert bv who)
  (if (not (bitvector? bv))
      (error (string-append who ": expected bitvector") bv)))

(define (%bv-assert-index bv idx who)
  (let ((len (vector-ref bv 1)))
    (if (or (not (and (integer? idx) (exact? idx)))
            (< idx 0)
            (>= idx len))
        (error (string-append who ": index out of range") idx))))

(define (%bv-assert-range bv start end who)
  (let ((len (vector-ref bv 1)))
    (if (or (not (and (integer? start) (exact? start)))
            (not (and (integer? end) (exact? end)))
            (< start 0)
            (> end len)
            (> start end))
        (error (string-append who ": invalid range") start end))))

(define (%bv-get-raw bv idx)
  (let* ((buf (vector-ref bv 2))
         (byte (bytevector-u8-ref buf (quotient idx 8)))
         (mask (vector-ref *bv-pow2-table* (modulo idx 8))))
    (modulo (quotient byte mask) 2)))

(define (%bv-set-raw! bv idx bit-int)
  (let* ((buf (vector-ref bv 2))
         (bi (quotient idx 8))
         (mask (vector-ref *bv-pow2-table* (modulo idx 8)))
         (byte (bytevector-u8-ref buf bi))
         (cur (modulo (quotient byte mask) 2)))
    (if (not (= cur bit-int))
        (if (= bit-int 1)
            (bytevector-u8-set! buf bi (+ byte mask))
            (bytevector-u8-set! buf bi (- byte mask))))))

(define (%bv-make-raw len fill-int)
  (if (or (not (and (integer? len) (exact? len))) (< len 0))
      (error "make-bitvector: invalid length" len))
  (let* ((nbytes (%bv-byte-count len))
         (fill-byte (if (= fill-int 1) 255 0))
         (buf (make-bytevector nbytes fill-byte)))
    (if (and (= fill-int 1) (> (modulo len 8) 0))
        (let* ((rem (modulo len 8))
               (valid-mask (- (vector-ref *bv-pow2-table* rem) 1)))
          (bytevector-u8-set! buf (- nbytes 1) valid-mask)))
    (vector 'srfi178-bitvector len buf)))

(define (%bv-range-args bv rest who)
  (let ((len (vector-ref bv 1)))
    (cond
      ((null? rest) (cons 0 len))
      ((null? (cdr rest))
       (let ((s (car rest)))
         (%bv-assert-range bv s len who)
         (cons s len)))
      (else
       (let ((s (car rest))
             (e (car (cdr rest))))
         (%bv-assert-range bv s e who)
         (cons s e))))))

;;; -----------------------------------------------------------------------
;;; §2. Constructors
;;; -----------------------------------------------------------------------

(define (make-bitvector len . rest)
  (let ((fill-int (if (null? rest) 0 (bit->integer (car rest)))))
    (%bv-make-raw len fill-int)))

(define (bitvector . bits)
  (list->bitvector bits))

(define (bitvector-unfold f len . seeds)
  (let ((bv (%bv-make-raw len 0)))
    (let loop ((i 0) (st seeds))
      (if (< i len)
          (call-with-values
            (lambda () (apply f (cons i st)))
            (lambda vals
              (%bv-set-raw! bv i (bit->integer (car vals)))
              (loop (+ i 1) (cdr vals))))
          bv))))

(define (bitvector-unfold-right f len . seeds)
  (let ((bv (%bv-make-raw len 0)))
    (let loop ((i (- len 1)) (st seeds))
      (if (>= i 0)
          (call-with-values
            (lambda () (apply f (cons i st)))
            (lambda vals
              (%bv-set-raw! bv i (bit->integer (car vals)))
              (loop (- i 1) (cdr vals))))
          bv))))

(define (bitvector-copy bv . rest)
  (%bv-assert bv "bitvector-copy")
  (let* ((rng (%bv-range-args bv rest "bitvector-copy"))
         (s (car rng))
         (e (cdr rng))
         (n (- e s))
         (out (%bv-make-raw n 0)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (%bv-set-raw! out i (%bv-get-raw bv (+ s i)))
            (loop (+ i 1)))
          out))))

(define (bitvector-reverse-copy bv . rest)
  (%bv-assert bv "bitvector-reverse-copy")
  (let* ((rng (%bv-range-args bv rest "bitvector-reverse-copy"))
         (s (car rng))
         (e (cdr rng))
         (n (- e s))
         (out (%bv-make-raw n 0)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (%bv-set-raw! out i (%bv-get-raw bv (- e (+ i 1))))
            (loop (+ i 1)))
          out))))

(define (bitvector-concatenate bvs)
  (let* ((total (let loop ((xs bvs) (acc 0))
                  (if (null? xs)
                      acc
                      (begin
                        (%bv-assert (car xs) "bitvector-concatenate")
                        (loop (cdr xs) (+ acc (vector-ref (car xs) 1)))))))
         (out (%bv-make-raw total 0)))
    (let oloop ((xs bvs) (off 0))
      (if (null? xs)
          out
          (let* ((b (car xs))
                 (n (vector-ref b 1)))
            (let iloop ((i 0))
              (if (< i n)
                  (begin
                    (%bv-set-raw! out (+ off i) (%bv-get-raw b i))
                    (iloop (+ i 1)))))
            (oloop (cdr xs) (+ off n)))))))

(define (bitvector-append . bvs)
  (bitvector-concatenate bvs))

;;; -----------------------------------------------------------------------
;;; §3. Predicates, Selectors & Mutators
;;; -----------------------------------------------------------------------

(define (bitvector-length bv)
  (%bv-assert bv "bitvector-length")
  (vector-ref bv 1))

(define (bitvector-empty? bv)
  (%bv-assert bv "bitvector-empty?")
  (= (vector-ref bv 1) 0))

(define (bitvector= . bvs)
  (if (or (null? bvs) (null? (cdr bvs)))
      (begin
        (if (pair? bvs) (%bv-assert (car bvs) "bitvector="))
        #t)
      (let* ((first (car bvs))
             (len (begin (%bv-assert first "bitvector=") (vector-ref first 1)))
             (fbuf (vector-ref first 2))
             (nbytes (%bv-byte-count len)))
        (let oloop ((xs (cdr bvs)))
          (if (null? xs)
              #t
              (let ((cur (car xs)))
                (%bv-assert cur "bitvector=")
                (if (not (= (vector-ref cur 1) len))
                    #f
                    (let ((cbuf (vector-ref cur 2)))
                      (let bloop ((i 0))
                        (cond
                          ((>= i nbytes) (oloop (cdr xs)))
                          ((not (= (bytevector-u8-ref fbuf i) (bytevector-u8-ref cbuf i))) #f)
                          (else (bloop (+ i 1)))))))))))))

(define (bitvector-ref/int bv idx)
  (%bv-assert bv "bitvector-ref/int")
  (%bv-assert-index bv idx "bitvector-ref/int")
  (%bv-get-raw bv idx))

(define (bitvector-ref/bool bv idx)
  (%bv-assert bv "bitvector-ref/bool")
  (%bv-assert-index bv idx "bitvector-ref/bool")
  (= (%bv-get-raw bv idx) 1))

(define (bitvector-set! bv idx bit)
  (%bv-assert bv "bitvector-set!")
  (%bv-assert-index bv idx "bitvector-set!")
  (%bv-set-raw! bv idx (bit->integer bit)))

(define (bitvector-swap! bv i j)
  (%bv-assert bv "bitvector-swap!")
  (%bv-assert-index bv i "bitvector-swap!")
  (%bv-assert-index bv j "bitvector-swap!")
  (let ((bi (%bv-get-raw bv i))
        (bj (%bv-get-raw bv j)))
    (%bv-set-raw! bv i bj)
    (%bv-set-raw! bv j bi)))

(define (bitvector-reverse! bv . rest)
  (%bv-assert bv "bitvector-reverse!")
  (let* ((rng (%bv-range-args bv rest "bitvector-reverse!"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((lo s) (hi (- e 1)))
      (if (< lo hi)
          (begin
            (let ((tmp (%bv-get-raw bv lo)))
              (%bv-set-raw! bv lo (%bv-get-raw bv hi))
              (%bv-set-raw! bv hi tmp))
            (loop (+ lo 1) (- hi 1)))))))

(define (bitvector-copy! to at from . rest)
  (%bv-assert to "bitvector-copy!")
  (%bv-assert from "bitvector-copy!")
  (let* ((rng (%bv-range-args from rest "bitvector-copy!"))
         (s (car rng))
         (e (cdr rng))
         (n (- e s)))
    (%bv-assert-range to at (+ at n) "bitvector-copy!")
    (if (and (eq? to from) (> at s))
        (let loop ((i (- n 1)))
          (if (>= i 0)
              (begin
                (%bv-set-raw! to (+ at i) (%bv-get-raw from (+ s i)))
                (loop (- i 1)))))
        (let loop ((i 0))
          (if (< i n)
              (begin
                (%bv-set-raw! to (+ at i) (%bv-get-raw from (+ s i)))
                (loop (+ i 1))))))))

(define (bitvector-reverse-copy! to at from . rest)
  (%bv-assert to "bitvector-reverse-copy!")
  (%bv-assert from "bitvector-reverse-copy!")
  (let* ((rng (%bv-range-args from rest "bitvector-reverse-copy!"))
         (s (car rng))
         (e (cdr rng))
         (n (- e s))
         (snap (bitvector-reverse-copy from s e)))
    (bitvector-copy! to at snap 0 n)))

(define (bitvector-fill! bv fill . rest)
  (%bv-assert bv "bitvector-fill!")
  (let* ((bit-int (bit->integer fill))
         (rng (%bv-range-args bv rest "bitvector-fill!"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((i s))
      (if (< i e)
          (begin
            (%bv-set-raw! bv i bit-int)
            (loop (+ i 1)))))))

;;; -----------------------------------------------------------------------
;;; §4. Conversions
;;; -----------------------------------------------------------------------

(define (bitvector->list/int bv . rest)
  (%bv-assert bv "bitvector->list/int")
  (let* ((rng (%bv-range-args bv rest "bitvector->list/int"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((i (- e 1)) (acc '()))
      (if (< i s)
          acc
          (loop (- i 1) (cons (%bv-get-raw bv i) acc))))))

(define (bitvector->list/bool bv . rest)
  (%bv-assert bv "bitvector->list/bool")
  (let* ((rng (%bv-range-args bv rest "bitvector->list/bool"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((i (- e 1)) (acc '()))
      (if (< i s)
          acc
          (loop (- i 1) (cons (= (%bv-get-raw bv i) 1) acc))))))

(define (reverse-bitvector->list/int bv . rest)
  (%bv-assert bv "reverse-bitvector->list/int")
  (let* ((rng (%bv-range-args bv rest "reverse-bitvector->list/int"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((i s) (acc '()))
      (if (>= i e)
          acc
          (loop (+ i 1) (cons (%bv-get-raw bv i) acc))))))

(define (reverse-bitvector->list/bool bv . rest)
  (%bv-assert bv "reverse-bitvector->list/bool")
  (let* ((rng (%bv-range-args bv rest "reverse-bitvector->list/bool"))
         (s (car rng))
         (e (cdr rng)))
    (let loop ((i s) (acc '()))
      (if (>= i e)
          acc
          (loop (+ i 1) (cons (= (%bv-get-raw bv i) 1) acc))))))

(define (list->bitvector lst)
  (let* ((len (length lst))
         (bv (%bv-make-raw len 0)))
    (let loop ((i 0) (xs lst))
      (if (null? xs)
          bv
          (begin
            (%bv-set-raw! bv i (bit->integer (car xs)))
            (loop (+ i 1) (cdr xs)))))))

(define (reverse-list->bitvector lst)
  (let* ((len (length lst))
         (bv (%bv-make-raw len 0)))
    (let loop ((i (- len 1)) (xs lst))
      (if (null? xs)
          bv
          (begin
            (%bv-set-raw! bv i (bit->integer (car xs)))
            (loop (- i 1) (cdr xs)))))))

(define (bitvector->vector/int bv . rest)
  (%bv-assert bv "bitvector->vector/int")
  (list->vector (apply bitvector->list/int (cons bv rest))))

(define (bitvector->vector/bool bv . rest)
  (%bv-assert bv "bitvector->vector/bool")
  (list->vector (apply bitvector->list/bool (cons bv rest))))

(define (vector->bitvector vec . rest)
  (let* ((vlen (vector-length vec))
         (s (if (pair? rest) (car rest) 0))
         (e (if (and (pair? rest) (pair? (cdr rest))) (car (cdr rest)) vlen))
         (n (- e s))
         (bv (%bv-make-raw n 0)))
    (if (or (< s 0) (> e vlen) (> s e))
        (error "vector->bitvector: invalid range" s e))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (%bv-set-raw! bv i (bit->integer (vector-ref vec (+ s i))))
            (loop (+ i 1)))
          bv))))

(define (bitvector->string bv)
  (%bv-assert bv "bitvector->string")
  (let* ((len (vector-ref bv 1))
         (s (make-string (+ len 2))))
    (string-set! s 0 #\#)
    (string-set! s 1 #\*)
    (let loop ((i 0))
      (if (< i len)
          (begin
            (string-set! s (+ i 2) (if (= (%bv-get-raw bv i) 1) #\1 #\0))
            (loop (+ i 1)))
          s))))

(define (string->bitvector str)
  (if (not (string? str))
      #f
      (let ((slen (string-length str)))
        (if (or (< slen 2)
                (not (char=? (string-ref str 0) #\#))
                (not (char=? (string-ref str 1) #\*)))
            #f
            (let* ((n (- slen 2))
                   (bv (%bv-make-raw n 0)))
              (let loop ((i 0))
                (if (>= i n)
                    bv
                    (let ((ch (string-ref str (+ i 2))))
                      (cond
                        ((char=? ch #\0) (loop (+ i 1)))
                        ((char=? ch #\1)
                         (%bv-set-raw! bv i 1)
                         (loop (+ i 1)))
                        (else #f))))))))))

(define (bitvector->integer bv)
  (%bv-assert bv "bitvector->integer")
  (let ((len (vector-ref bv 1)))
    (let loop ((i (- len 1)) (acc 0))
      (if (< i 0)
          acc
          (loop (- i 1) (+ (* acc 2) (%bv-get-raw bv i)))))))

(define (integer->bitvector n . rest)
  (if (or (not (and (integer? n) (exact? n))) (< n 0))
      (error "integer->bitvector: expected non-negative exact integer" n))
  (let ((len (if (pair? rest)
                 (car rest)
                 (let cloop ((x n) (c 0))
                   (if (= x 0)
                       c
                       (cloop (quotient x 2) (+ c 1)))))))
    (let ((bv (%bv-make-raw len 0)))
      (let loop ((i 0) (x n))
        (if (or (>= i len) (= x 0))
            bv
            (begin
              (%bv-set-raw! bv i (modulo x 2))
              (loop (+ i 1) (quotient x 2))))))))

;;; -----------------------------------------------------------------------
;;; §5. Higher-Order, Scanning, Bitwise & Field Operations
;;; -----------------------------------------------------------------------

(define (%bv-min-length bvs who)
  (if (null? bvs)
      (error (string-append who ": expected at least one bitvector")))
  (%bv-assert (car bvs) who)
  (let loop ((xs (cdr bvs)) (m (vector-ref (car bvs) 1)))
    (if (null? xs)
        m
        (begin
          (%bv-assert (car xs) who)
          (let ((k (vector-ref (car xs) 1)))
            (loop (cdr xs) (if (< k m) k m)))))))

(define (bitvector-fold/int kons knil . bvs)
  (let ((len (%bv-min-length bvs "bitvector-fold/int")))
    (let loop ((i 0) (acc knil))
      (if (>= i len)
          acc
          (let ((bits (map (lambda (b) (%bv-get-raw b i)) bvs)))
            (loop (+ i 1) (apply kons (cons acc bits))))))))

(define (bitvector-fold/bool kons knil . bvs)
  (let ((len (%bv-min-length bvs "bitvector-fold/bool")))
    (let loop ((i 0) (acc knil))
      (if (>= i len)
          acc
          (let ((bits (map (lambda (b) (= (%bv-get-raw b i) 1)) bvs)))
            (loop (+ i 1) (apply kons (cons acc bits))))))))

(define (bitvector-fold-right/int kons knil . bvs)
  (let ((len (%bv-min-length bvs "bitvector-fold-right/int")))
    (let loop ((i (- len 1)) (acc knil))
      (if (< i 0)
          acc
          (let ((bits (map (lambda (b) (%bv-get-raw b i)) bvs)))
            (loop (- i 1) (apply kons (cons acc bits))))))))

(define (bitvector-fold-right/bool kons knil . bvs)
  (let ((len (%bv-min-length bvs "bitvector-fold-right/bool")))
    (let loop ((i (- len 1)) (acc knil))
      (if (< i 0)
          acc
          (let ((bits (map (lambda (b) (= (%bv-get-raw b i) 1)) bvs)))
            (loop (- i 1) (apply kons (cons acc bits))))))))

(define (bitvector-map/int proc . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-map/int"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((bits (map (lambda (b) (%bv-get-raw b i)) bvs)))
            (%bv-set-raw! out i (bit->integer (apply proc bits)))
            (loop (+ i 1)))
          out))))

(define (bitvector-map/bool proc . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-map/bool"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((bits (map (lambda (b) (= (%bv-get-raw b i) 1)) bvs)))
            (%bv-set-raw! out i (bit->integer (apply proc bits)))
            (loop (+ i 1)))
          out))))

(define (bitvector-for-each/int proc . bvs)
  (let ((len (%bv-min-length bvs "bitvector-for-each/int")))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (apply proc (map (lambda (b) (%bv-get-raw b i)) bvs))
            (loop (+ i 1)))))))

(define (bitvector-for-each/bool proc . bvs)
  (let ((len (%bv-min-length bvs "bitvector-for-each/bool")))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (apply proc (map (lambda (b) (= (%bv-get-raw b i) 1)) bvs))
            (loop (+ i 1)))))))

(define (bitvector-count bit bv)
  (%bv-assert bv "bitvector-count")
  (let ((target (bit->integer bit))
        (len (vector-ref bv 1)))
    (let loop ((i 0) (acc 0))
      (if (>= i len)
          acc
          (loop (+ i 1) (if (= (%bv-get-raw bv i) target) (+ acc 1) acc))))))

(define (bitvector-count-run bit bv idx)
  (%bv-assert bv "bitvector-count-run")
  (%bv-assert-range bv idx (vector-ref bv 1) "bitvector-count-run")
  (let ((target (bit->integer bit))
        (len (vector-ref bv 1)))
    (let loop ((i idx) (acc 0))
      (cond
        ((>= i len) acc)
        ((= (%bv-get-raw bv i) target) (loop (+ i 1) (+ acc 1)))
        (else acc)))))

(define (bitvector-if if-bv then-bv else-bv)
  (let* ((len (%bv-min-length (list if-bv then-bv else-bv) "bitvector-if"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (%bv-set-raw! out i (if (= (%bv-get-raw if-bv i) 1)
                                    (%bv-get-raw then-bv i)
                                    (%bv-get-raw else-bv i)))
            (loop (+ i 1)))
          out))))

(define (bitvector-first-bit bit bv)
  (%bv-assert bv "bitvector-first-bit")
  (let ((target (bit->integer bit))
        (len (vector-ref bv 1)))
    (let loop ((i 0))
      (cond
        ((>= i len) -1)
        ((= (%bv-get-raw bv i) target) i)
        (else (loop (+ i 1)))))))

(define (bitvector-not bv)
  (%bv-assert bv "bitvector-not")
  (let* ((len (vector-ref bv 1))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (%bv-set-raw! out i (- 1 (%bv-get-raw bv i)))
            (loop (+ i 1)))
          out))))

(define (bitvector-not! bv)
  (%bv-assert bv "bitvector-not!")
  (let ((len (vector-ref bv 1)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (%bv-set-raw! bv i (- 1 (%bv-get-raw bv i)))
            (loop (+ i 1)))
          bv))))

(define (%bv-binop op bvs who)
  (let* ((len (%bv-min-length bvs who))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (%bv-set-raw! out i (apply op (map (lambda (b) (%bv-get-raw b i)) bvs)))
            (loop (+ i 1)))
          out))))

(define (bitvector-and . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-and"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((v (let aloop ((xs bvs))
                     (cond
                       ((null? xs) 1)
                       ((= (%bv-get-raw (car xs) i) 0) 0)
                       (else (aloop (cdr xs)))))))
            (%bv-set-raw! out i v)
            (loop (+ i 1)))
          out))))

(define (bitvector-ior . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-ior"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((v (let oloop ((xs bvs))
                     (cond
                       ((null? xs) 0)
                       ((= (%bv-get-raw (car xs) i) 1) 1)
                       (else (oloop (cdr xs)))))))
            (%bv-set-raw! out i v)
            (loop (+ i 1)))
          out))))

(define (bitvector-xor . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-xor"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((v (let xloop ((xs bvs) (acc 0))
                     (if (null? xs)
                         acc
                         (xloop (cdr xs) (modulo (+ acc (%bv-get-raw (car xs) i)) 2))))))
            (%bv-set-raw! out i v)
            (loop (+ i 1)))
          out))))

(define (bitvector-eqv . bvs)
  (let* ((len (%bv-min-length bvs "bitvector-eqv"))
         (out (%bv-make-raw len 0)))
    (let loop ((i 0))
      (if (< i len)
          (let ((v (let eloop ((xs bvs) (acc 1))
                     (if (null? xs)
                         acc
                         (eloop (cdr xs) (if (= acc (%bv-get-raw (car xs) i)) 1 0))))))
            (%bv-set-raw! out i v)
            (loop (+ i 1)))
          out))))

(define (bitvector-nand bv1 bv2)
  (%bv-binop (lambda (a b) (if (and (= a 1) (= b 1)) 0 1)) (list bv1 bv2) "bitvector-nand"))

(define (bitvector-nor bv1 bv2)
  (%bv-binop (lambda (a b) (if (and (= a 0) (= b 0)) 1 0)) (list bv1 bv2) "bitvector-nor"))

(define (bitvector-andc1 bv1 bv2)
  (%bv-binop (lambda (a b) (if (and (= a 0) (= b 1)) 1 0)) (list bv1 bv2) "bitvector-andc1"))

(define (bitvector-andc2 bv1 bv2)
  (%bv-binop (lambda (a b) (if (and (= a 1) (= b 0)) 1 0)) (list bv1 bv2) "bitvector-andc2"))

(define (bitvector-orc1 bv1 bv2)
  (%bv-binop (lambda (a b) (if (or (= a 0) (= b 1)) 1 0)) (list bv1 bv2) "bitvector-orc1"))

(define (bitvector-orc2 bv1 bv2)
  (%bv-binop (lambda (a b) (if (or (= a 1) (= b 0)) 1 0)) (list bv1 bv2) "bitvector-orc2"))

(define (bitvector-logical-shift bv count bit)
  (%bv-assert bv "bitvector-logical-shift")
  (let* ((len (vector-ref bv 1))
         (fill (bit->integer bit))
         (out (%bv-make-raw len fill)))
    (let loop ((i 0))
      (if (< i len)
          (let ((src (- i count)))
            (if (and (>= src 0) (< src len))
                (%bv-set-raw! out i (%bv-get-raw bv src)))
            (loop (+ i 1)))
          out))))

(define (bitvector-field-any? bv start end)
  (%bv-assert bv "bitvector-field-any?")
  (%bv-assert-range bv start end "bitvector-field-any?")
  (let loop ((i start))
    (cond
      ((>= i end) #f)
      ((= (%bv-get-raw bv i) 1) #t)
      (else (loop (+ i 1))))))

(define (bitvector-field-every? bv start end)
  (%bv-assert bv "bitvector-field-every?")
  (%bv-assert-range bv start end "bitvector-field-every?")
  (let loop ((i start))
    (cond
      ((>= i end) #t)
      ((= (%bv-get-raw bv i) 0) #f)
      (else (loop (+ i 1))))))

(define (bitvector-field-clear bv start end)
  (%bv-assert bv "bitvector-field-clear")
  (%bv-assert-range bv start end "bitvector-field-clear")
  (let ((out (bitvector-copy bv)))
    (bitvector-fill! out 0 start end)
    out))

(define (bitvector-field-set bv start end)
  (%bv-assert bv "bitvector-field-set")
  (%bv-assert-range bv start end "bitvector-field-set")
  (let ((out (bitvector-copy bv)))
    (bitvector-fill! out 1 start end)
    out))

(define (bitvector-field-replace dest source start end)
  (%bv-assert dest "bitvector-field-replace")
  (%bv-assert source "bitvector-field-replace")
  (%bv-assert-range dest start end "bitvector-field-replace")
  (let ((out (bitvector-copy dest))
        (n (- end start)))
    (if (> n (vector-ref source 1))
        (error "bitvector-field-replace: source too short" n (vector-ref source 1)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (%bv-set-raw! out (+ start i) (%bv-get-raw source i))
            (loop (+ i 1)))
          out))))

(define (bitvector-field-rotate bv count start end)
  (%bv-assert bv "bitvector-field-rotate")
  (%bv-assert-range bv start end "bitvector-field-rotate")
  (let ((out (bitvector-copy bv))
        (width (- end start)))
    (if (> width 0)
        (let ((shift (modulo count width)))
          (let loop ((i 0))
            (if (< i width)
                (begin
                  (%bv-set-raw! out
                                (+ start (modulo (+ i shift) width))
                                (%bv-get-raw bv (+ start i)))
                  (loop (+ i 1)))))))
    out))

(define (bitvector-field-flip bv start end)
  (%bv-assert bv "bitvector-field-flip")
  (%bv-assert-range bv start end "bitvector-field-flip")
  (let ((out (bitvector-copy bv)))
    (let loop ((i start))
      (if (< i end)
          (begin
            (%bv-set-raw! out i (- 1 (%bv-get-raw out i)))
            (loop (+ i 1)))
          out))))
