;;; =======================================================================
;;; Proteus Standard Library: Enums and Enum Sets (SRFI 209)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Bytevector Bitset Helpers (pure (scheme base), arbitrary enum size)

(define *enum-bit-masks* #(1 2 4 8 16 32 64 128))

(define (%enum-byte-count n)
  (quotient (+ n 7) 8))

(define (%enum-make-bits n)
  (make-bytevector (%enum-byte-count n) 0))

(define (%enum-bits-copy bv)
  (bytevector-copy bv))

(define (%enum-bit-ref bv ord)
  (let* ((byte-idx (quotient ord 8))
         (bit-idx (remainder ord 8))
         (mask (vector-ref *enum-bit-masks* bit-idx))
         (b (bytevector-u8-ref bv byte-idx)))
    (= (remainder (quotient b mask) 2) 1)))

(define (%enum-bit-set! bv ord)
  (let* ((byte-idx (quotient ord 8))
         (bit-idx (remainder ord 8))
         (mask (vector-ref *enum-bit-masks* bit-idx))
         (b (bytevector-u8-ref bv byte-idx)))
    (if (= (remainder (quotient b mask) 2) 0)
        (bytevector-u8-set! bv byte-idx (+ b mask)))))

(define (%enum-bit-clear! bv ord)
  (let* ((byte-idx (quotient ord 8))
         (bit-idx (remainder ord 8))
         (mask (vector-ref *enum-bit-masks* bit-idx))
         (b (bytevector-u8-ref bv byte-idx)))
    (if (= (remainder (quotient b mask) 2) 1)
        (bytevector-u8-set! bv byte-idx (- b mask)))))

(define (%enum-last-byte-mask n)
  (let ((r (remainder n 8)))
    (if (= r 0)
        255
        (- (vector-ref *enum-bit-masks* r) 1))))

(define (%enum-byte-and a b)
  (let loop ((i 0) (acc 0) (va a) (vb b))
    (if (= i 8)
        acc
        (let ((ba (remainder va 2))
              (bb (remainder vb 2)))
          (loop (+ i 1)
                (if (and (= ba 1) (= bb 1))
                    (+ acc (vector-ref *enum-bit-masks* i))
                    acc)
                (quotient va 2)
                (quotient vb 2))))))

(define (%enum-byte-ior a b)
  (let loop ((i 0) (acc 0) (va a) (vb b))
    (if (= i 8)
        acc
        (let ((ba (remainder va 2))
              (bb (remainder vb 2)))
          (loop (+ i 1)
                (if (or (= ba 1) (= bb 1))
                    (+ acc (vector-ref *enum-bit-masks* i))
                    acc)
                (quotient va 2)
                (quotient vb 2))))))

(define (%enum-byte-xor a b)
  (let loop ((i 0) (acc 0) (va a) (vb b))
    (if (= i 8)
        acc
        (let ((ba (remainder va 2))
              (bb (remainder vb 2)))
          (loop (+ i 1)
                (if (not (= ba bb))
                    (+ acc (vector-ref *enum-bit-masks* i))
                    acc)
                (quotient va 2)
                (quotient vb 2))))))

(define (%enum-byte-diff a b)
  (let loop ((i 0) (acc 0) (va a) (vb b))
    (if (= i 8)
        acc
        (let ((ba (remainder va 2))
              (bb (remainder vb 2)))
          (loop (+ i 1)
                (if (and (= ba 1) (= bb 0))
                    (+ acc (vector-ref *enum-bit-masks* i))
                    acc)
                (quotient va 2)
                (quotient vb 2))))))

(define (%enum-byte-popcount b)
  (let loop ((v b) (cnt 0))
    (if (= v 0)
        cnt
        (loop (quotient v 2) (+ cnt (remainder v 2))))))

;; §2 Core Record Types

(define *enum-type-next-id* (cons 0 '()))

(define-record-type <enum-type>
  (%make-enum-type id vec alist)
  enum-type?
  (id %enum-type-id)
  (vec %enum-type-vec %set-enum-type-vec!)
  (alist %enum-type-alist %set-enum-type-alist!))

(define-record-type <enum>
  (%make-enum type name ordinal value)
  enum?
  (type enum-type)
  (name enum-name)
  (ordinal enum-ordinal)
  (value enum-value))

(define-record-type <enum-set>
  (%make-enum-set type bits)
  enum-set?
  (type enum-set-type)
  (bits %enum-set-bits))

;; §3 Validation Helpers

(define (%enum-check-type who et)
  (if (not (enum-type? et))
      (error (string-append who ": expected an enum-type") et)))

(define (%enum-check-enum who e)
  (if (not (enum? e))
      (error (string-append who ": expected an enum") e)))

(define (%enum-check-set who es)
  (if (not (enum-set? es))
      (error (string-append who ": expected an enum-set") es)))

(define (%enum-check-same-type who e1 e2)
  (if (not (eq? (enum-type e1) (enum-type e2)))
      (error (string-append who ": enums have different enum-types") e1 e2)))

(define (%enum-check-same-set-type who s1 s2)
  (if (not (eq? (enum-set-type s1) (enum-set-type s2)))
      (error (string-append who ": enum-sets have different enum-types") s1 s2)))

(define (%enum-check-belongs who et e)
  (%enum-check-enum who e)
  (if (not (eq? et (enum-type e)))
      (error (string-append who ": enum does not belong to enum-type") e et)))

;; §4 Enum Type Constructors & Enum Operations

(define (make-enum-type lst)
  (if (not (list? lst))
      (error "make-enum-type: expected a list" lst))
  (let* ((len (length lst))
         (vec (make-vector len))
         (tid (car *enum-type-next-id*))
         (et (%make-enum-type tid vec '())))
    (set-car! *enum-type-next-id* (+ tid 1))
    (let loop ((xs lst) (i 0) (alist '()))
      (if (null? xs)
          (begin
            (%set-enum-type-alist! et alist)
            et)
          (let* ((item (car xs))
                 (name (cond
                         ((symbol? item) item)
                         ((and (pair? item)
                               (symbol? (car item))
                               (pair? (cdr item))
                               (null? (cdr (cdr item))))
                          (car item))
                         (else
                          (error "make-enum-type: invalid enum spec" item))))
                 (val (if (symbol? item) i (car (cdr item)))))
            (if (assq name alist)
                (error "make-enum-type: duplicate enum name" name))
            (let ((e (%make-enum et name i val)))
              (vector-set! vec i e)
              (loop (cdr xs) (+ i 1) (cons (cons name e) alist))))))))

(define (enum-type-contains? et e)
  (%enum-check-type "enum-type-contains?" et)
  (and (enum? e) (eq? (enum-type e) et)))

(define (%enum-compare-chain who cmp e1 e2 rest)
  (%enum-check-enum who e1)
  (%enum-check-enum who e2)
  (%enum-check-same-type who e1 e2)
  (let loop ((a e1) (b e2) (rs rest))
    (if (not (cmp (enum-ordinal a) (enum-ordinal b)))
        #f
        (if (null? rs)
            #t
            (let ((next (car rs)))
              (%enum-check-enum who next)
              (%enum-check-same-type who a next)
              (loop b next (cdr rs)))))))

(define (enum=? e1 e2 . rest)
  (%enum-compare-chain "enum=?" = e1 e2 rest))

(define (enum<? e1 e2 . rest)
  (%enum-compare-chain "enum<?" < e1 e2 rest))

(define (enum>? e1 e2 . rest)
  (%enum-compare-chain "enum>?" > e1 e2 rest))

(define (enum<=? e1 e2 . rest)
  (%enum-compare-chain "enum<=?" <= e1 e2 rest))

(define (enum>=? e1 e2 . rest)
  (%enum-compare-chain "enum>=?" >= e1 e2 rest))

(define (enum-name->enum et name)
  (%enum-check-type "enum-name->enum" et)
  (if (not (symbol? name))
      (error "enum-name->enum: expected a symbol" name))
  (let ((hit (assq name (%enum-type-alist et))))
    (if hit (cdr hit) #f)))

(define (enum-ordinal->enum et ord)
  (%enum-check-type "enum-ordinal->enum" et)
  (let ((vec (%enum-type-vec et)))
    (if (and (exact-integer? ord) (>= ord 0) (< ord (vector-length vec)))
        (vector-ref vec ord)
        #f)))

(define (enum-name->ordinal et name)
  (let ((e (enum-name->enum et name)))
    (if e
        (enum-ordinal e)
        (error "enum-name->ordinal: unknown enum name" name))))

(define (enum-name->value et name)
  (let ((e (enum-name->enum et name)))
    (if e
        (enum-value e)
        (error "enum-name->value: unknown enum name" name))))

(define (enum-ordinal->name et ord)
  (let ((e (enum-ordinal->enum et ord)))
    (if e
        (enum-name e)
        (error "enum-ordinal->name: ordinal out of bounds" ord))))

(define (enum-ordinal->value et ord)
  (let ((e (enum-ordinal->enum et ord)))
    (if e
        (enum-value e)
        (error "enum-ordinal->value: ordinal out of bounds" ord))))

(define (enum-type-size et)
  (%enum-check-type "enum-type-size" et)
  (vector-length (%enum-type-vec et)))

(define (enum-min et)
  (%enum-check-type "enum-min" et)
  (let ((vec (%enum-type-vec et)))
    (if (= (vector-length vec) 0)
        (error "enum-min: empty enum-type"))
    (vector-ref vec 0)))

(define (enum-max et)
  (%enum-check-type "enum-max" et)
  (let* ((vec (%enum-type-vec et))
         (len (vector-length vec)))
    (if (= len 0)
        (error "enum-max: empty enum-type"))
    (vector-ref vec (- len 1))))

(define (enum-type-enums et)
  (%enum-check-type "enum-type-enums" et)
  (let* ((vec (%enum-type-vec et))
         (len (vector-length vec)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (vector-ref vec i) acc))))))

(define (enum-type-names et)
  (%enum-check-type "enum-type-names" et)
  (let* ((vec (%enum-type-vec et))
         (len (vector-length vec)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (enum-name (vector-ref vec i)) acc))))))

(define (enum-type-values et)
  (%enum-check-type "enum-type-values" et)
  (let* ((vec (%enum-type-vec et))
         (len (vector-length vec)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (enum-value (vector-ref vec i)) acc))))))

(define (enum-next e)
  (%enum-check-enum "enum-next" e)
  (let* ((vec (%enum-type-vec (enum-type e)))
         (next (+ (enum-ordinal e) 1)))
    (if (< next (vector-length vec))
        (vector-ref vec next)
        #f)))

(define (enum-prev e)
  (%enum-check-enum "enum-prev" e)
  (let* ((vec (%enum-type-vec (enum-type e)))
         (prev (- (enum-ordinal e) 1)))
    (if (>= prev 0)
        (vector-ref vec prev)
        #f)))

;; §5 SRFI 128 Comparator Integration

(define (make-enum-comparator et)
  (%enum-check-type "make-enum-comparator" et)
  (make-comparator
   (lambda (x) (and (enum? x) (eq? (enum-type x) et)))
   (lambda (a b) (= (enum-ordinal a) (enum-ordinal b)))
   (lambda (a b) (< (enum-ordinal a) (enum-ordinal b)))
   (lambda (e) (number-hash (enum-ordinal e)))))

;; §6 Enum Set Constructors

(define (enum-empty-set et)
  (%enum-check-type "enum-empty-set" et)
  (%make-enum-set et (%enum-make-bits (enum-type-size et))))

(define (enum-type->enum-set et)
  (%enum-check-type "enum-type->enum-set" et)
  (let* ((n (enum-type-size et))
         (nb (%enum-byte-count n))
         (bv (make-bytevector nb 255)))
    (if (> nb 0)
        (bytevector-u8-set! bv (- nb 1) (%enum-last-byte-mask n)))
    (%make-enum-set et bv)))

(define (list->enum-set et enums)
  (%enum-check-type "list->enum-set" et)
  (let ((bv (%enum-make-bits (enum-type-size et))))
    (let loop ((xs enums))
      (if (null? xs)
          (%make-enum-set et bv)
          (let ((e (car xs)))
            (%enum-check-belongs "list->enum-set" et e)
            (%enum-bit-set! bv (enum-ordinal e))
            (loop (cdr xs)))))))

(define (enum-set et . enums)
  (list->enum-set et enums))

(define (enum-set-copy es)
  (%enum-check-set "enum-set-copy" es)
  (%make-enum-set (enum-set-type es) (%enum-bits-copy (%enum-set-bits es))))

(define (enum-set-projection src-type-or-set dst-set)
  (let* ((src-set (if (enum-set? src-type-or-set)
                      src-type-or-set
                      (error "enum-set-projection: expected an enum-set" src-type-or-set)))
         (dst-et (cond
                   ((enum-type? dst-set) dst-set)
                   ((enum-set? dst-set) (enum-set-type dst-set))
                   (else (error "enum-set-projection: expected enum-type or enum-set" dst-set))))
         (bv (%enum-make-bits (enum-type-size dst-et))))
    (let loop ((es (enum-set->enum-list src-set)))
      (if (null? es)
          (%make-enum-set dst-et bv)
          (let ((hit (enum-name->enum dst-et (enum-name (car es)))))
            (if hit (%enum-bit-set! bv (enum-ordinal hit)))
            (loop (cdr es)))))))

(define (make-enumeration name-list)
  (let ((et (make-enum-type name-list)))
    (enum-type->enum-set et)))

;; §7 Enum Set Predicates

(define (enum-set-contains? es e)
  (%enum-check-set "enum-set-contains?" es)
  (%enum-check-belongs "enum-set-contains?" (enum-set-type es) e)
  (%enum-bit-ref (%enum-set-bits es) (enum-ordinal e)))

(define (enum-set-empty? es)
  (%enum-check-set "enum-set-empty?" es)
  (let* ((bv (%enum-set-bits es))
         (nb (bytevector-length bv)))
    (let loop ((i 0))
      (if (= i nb)
          #t
          (if (= (bytevector-u8-ref bv i) 0)
              (loop (+ i 1))
              #f)))))

(define (enum-set-disjoint? s1 s2)
  (%enum-check-set "enum-set-disjoint?" s1)
  (%enum-check-set "enum-set-disjoint?" s2)
  (%enum-check-same-set-type "enum-set-disjoint?" s1 s2)
  (let* ((b1 (%enum-set-bits s1))
         (b2 (%enum-set-bits s2))
         (nb (bytevector-length b1)))
    (let loop ((i 0))
      (if (= i nb)
          #t
          (if (= (%enum-byte-and (bytevector-u8-ref b1 i)
                                 (bytevector-u8-ref b2 i))
                 0)
              (loop (+ i 1))
              #f)))))

(define (enum-set=? s1 s2)
  (%enum-check-set "enum-set=?" s1)
  (%enum-check-set "enum-set=?" s2)
  (%enum-check-same-set-type "enum-set=?" s1 s2)
  (let* ((b1 (%enum-set-bits s1))
         (b2 (%enum-set-bits s2))
         (nb (bytevector-length b1)))
    (let loop ((i 0))
      (if (= i nb)
          #t
          (if (= (bytevector-u8-ref b1 i) (bytevector-u8-ref b2 i))
              (loop (+ i 1))
              #f)))))

(define (enum-set<=? s1 s2)
  (%enum-check-set "enum-set<=?" s1)
  (%enum-check-set "enum-set<=?" s2)
  (%enum-check-same-set-type "enum-set<=?" s1 s2)
  (let* ((b1 (%enum-set-bits s1))
         (b2 (%enum-set-bits s2))
         (nb (bytevector-length b1)))
    (let loop ((i 0))
      (if (= i nb)
          #t
          (if (= (%enum-byte-diff (bytevector-u8-ref b1 i)
                                  (bytevector-u8-ref b2 i))
                 0)
              (loop (+ i 1))
              #f)))))

(define (enum-set<? s1 s2)
  (and (enum-set<=? s1 s2) (not (enum-set=? s1 s2))))

(define (enum-set>=? s1 s2)
  (enum-set<=? s2 s1))

(define (enum-set>? s1 s2)
  (enum-set<? s2 s1))

(define (enum-set-subset? s1 s2)
  (%enum-check-set "enum-set-subset?" s1)
  (%enum-check-set "enum-set-subset?" s2)
  (let ((t2 (enum-set-type s2))
        (b2 (%enum-set-bits s2)))
    (let loop ((es (enum-set->enum-list s1)))
      (if (null? es)
          #t
          (let ((hit (enum-name->enum t2 (enum-name (car es)))))
            (if (and hit (%enum-bit-ref b2 (enum-ordinal hit)))
                (loop (cdr es))
                #f))))))

(define (enum-set-any? pred es)
  (%enum-check-set "enum-set-any?" es)
  (let* ((et (enum-set-type es))
         (vec (%enum-type-vec et))
         (bv (%enum-set-bits es))
         (len (vector-length vec)))
    (let loop ((i 0))
      (if (= i len)
          #f
          (if (and (%enum-bit-ref bv i) (pred (vector-ref vec i)))
              #t
              (loop (+ i 1)))))))

(define (enum-set-every? pred es)
  (%enum-check-set "enum-set-every?" es)
  (let* ((et (enum-set-type es))
         (vec (%enum-type-vec et))
         (bv (%enum-set-bits es))
         (len (vector-length vec)))
    (let loop ((i 0))
      (if (= i len)
          #t
          (if (and (%enum-bit-ref bv i) (not (pred (vector-ref vec i))))
              #f
              (loop (+ i 1)))))))

;; §8 Enum Set Accessors, Iteration & Filtering

(define (enum-set-size es)
  (%enum-check-set "enum-set-size" es)
  (let* ((bv (%enum-set-bits es))
         (nb (bytevector-length bv)))
    (let loop ((i 0) (cnt 0))
      (if (= i nb)
          cnt
          (loop (+ i 1) (+ cnt (%enum-byte-popcount (bytevector-u8-ref bv i))))))))

(define (enum-set->enum-list es)
  (%enum-check-set "enum-set->enum-list" es)
  (let* ((et (enum-set-type es))
         (vec (%enum-type-vec et))
         (bv (%enum-set-bits es))
         (len (vector-length vec)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1)
                (if (%enum-bit-ref bv i)
                    (cons (vector-ref vec i) acc)
                    acc))))))

(define (enum-set->list es)
  (map enum-name (enum-set->enum-list es)))

(define (enum-set-map->list proc es)
  (%enum-check-set "enum-set-map->list" es)
  (map proc (enum-set->enum-list es)))

(define (enum-set-count pred es)
  (%enum-check-set "enum-set-count" es)
  (let loop ((xs (enum-set->enum-list es)) (cnt 0))
    (if (null? xs)
        cnt
        (loop (cdr xs) (if (pred (car xs)) (+ cnt 1) cnt)))))

(define (enum-set-filter! pred es)
  (%enum-check-set "enum-set-filter!" es)
  (let* ((et (enum-set-type es))
         (vec (%enum-type-vec et))
         (bv (%enum-set-bits es))
         (len (vector-length vec)))
    (let loop ((i 0))
      (if (= i len)
          es
          (begin
            (if (and (%enum-bit-ref bv i) (not (pred (vector-ref vec i))))
                (%enum-bit-clear! bv i))
            (loop (+ i 1)))))))

(define (enum-set-filter pred es)
  (enum-set-filter! pred (enum-set-copy es)))

(define (enum-set-remove! pred es)
  (%enum-check-set "enum-set-remove!" es)
  (let* ((et (enum-set-type es))
         (vec (%enum-type-vec et))
         (bv (%enum-set-bits es))
         (len (vector-length vec)))
    (let loop ((i 0))
      (if (= i len)
          es
          (begin
            (if (and (%enum-bit-ref bv i) (pred (vector-ref vec i)))
                (%enum-bit-clear! bv i))
            (loop (+ i 1)))))))

(define (enum-set-remove pred es)
  (enum-set-remove! pred (enum-set-copy es)))

(define (enum-set-for-each proc es)
  (%enum-check-set "enum-set-for-each" es)
  (let loop ((xs (enum-set->enum-list es)))
    (if (not (null? xs))
        (begin
          (proc (car xs))
          (loop (cdr xs))))))

(define (enum-set-fold proc nil es)
  (%enum-check-set "enum-set-fold" es)
  (let loop ((xs (enum-set->enum-list es)) (state nil))
    (if (null? xs)
        state
        (loop (cdr xs) (proc (car xs) state)))))

;; §9 Enum Set Mutators & Set Algebra

(define (enum-set-adjoin! es . enums)
  (%enum-check-set "enum-set-adjoin!" es)
  (let ((et (enum-set-type es))
        (bv (%enum-set-bits es)))
    (let loop ((xs enums))
      (if (null? xs)
          es
          (let ((e (car xs)))
            (%enum-check-belongs "enum-set-adjoin!" et e)
            (%enum-bit-set! bv (enum-ordinal e))
            (loop (cdr xs)))))))

(define (enum-set-adjoin es . enums)
  (apply enum-set-adjoin! (cons (enum-set-copy es) enums)))

(define (enum-set-delete-all! es enums)
  (%enum-check-set "enum-set-delete-all!" es)
  (let ((et (enum-set-type es))
        (bv (%enum-set-bits es)))
    (let loop ((xs enums))
      (if (null? xs)
          es
          (let ((e (car xs)))
            (%enum-check-belongs "enum-set-delete-all!" et e)
            (%enum-bit-clear! bv (enum-ordinal e))
            (loop (cdr xs)))))))

(define (enum-set-delete-all es enums)
  (enum-set-delete-all! (enum-set-copy es) enums))

(define (enum-set-delete! es . enums)
  (enum-set-delete-all! es enums))

(define (enum-set-delete es . enums)
  (enum-set-delete-all! (enum-set-copy es) enums))

(define (%enum-set-binop! who op s1 s2)
  (%enum-check-set who s1)
  (%enum-check-set who s2)
  (%enum-check-same-set-type who s1 s2)
  (let* ((b1 (%enum-set-bits s1))
         (b2 (%enum-set-bits s2))
         (nb (bytevector-length b1)))
    (let loop ((i 0))
      (if (= i nb)
          s1
          (begin
            (bytevector-u8-set! b1 i (op (bytevector-u8-ref b1 i)
                                         (bytevector-u8-ref b2 i)))
            (loop (+ i 1)))))))

(define (enum-set-union! s1 s2)
  (%enum-set-binop! "enum-set-union!" %enum-byte-ior s1 s2))

(define (enum-set-union s1 s2)
  (enum-set-union! (enum-set-copy s1) s2))

(define (enum-set-intersection! s1 s2)
  (%enum-set-binop! "enum-set-intersection!" %enum-byte-and s1 s2))

(define (enum-set-intersection s1 s2)
  (enum-set-intersection! (enum-set-copy s1) s2))

(define (enum-set-difference! s1 s2)
  (%enum-set-binop! "enum-set-difference!" %enum-byte-diff s1 s2))

(define (enum-set-difference s1 s2)
  (enum-set-difference! (enum-set-copy s1) s2))

(define (enum-set-xor! s1 s2)
  (%enum-set-binop! "enum-set-xor!" %enum-byte-xor s1 s2))

(define (enum-set-xor s1 s2)
  (enum-set-xor! (enum-set-copy s1) s2))

(define (enum-set-complement! es)
  (%enum-check-set "enum-set-complement!" es)
  (let* ((n (enum-type-size (enum-set-type es)))
         (bv (%enum-set-bits es))
         (nb (bytevector-length bv)))
    (let loop ((i 0))
      (if (= i nb)
          es
          (let* ((raw (- 255 (bytevector-u8-ref bv i)))
                 (masked (if (= i (- nb 1))
                             (%enum-byte-and raw (%enum-last-byte-mask n))
                             raw)))
            (bytevector-u8-set! bv i masked)
            (loop (+ i 1)))))))

(define (enum-set-complement es)
  (enum-set-complement! (enum-set-copy es)))

;; §10 Macro Expansion Helpers

(define *defined-enum-types* (cons '() '()))

(define (%enum-register-type! key specs)
  (let* ((et (make-enum-type specs))
         (tbl (car *defined-enum-types*))
         (hit (assq key tbl)))
    (if hit
        (set-cdr! hit et)
        (set-car! *defined-enum-types* (cons (cons key et) tbl)))
    et))

(define (%enum-get-registered-type key)
  (let ((hit (assq key (car *defined-enum-types*))))
    (if hit
        (cdr hit)
        (error "define-enum: unregistered enum type" key))))

(define (%enum-lookup-or-error et sym)
  (let ((e (enum-name->enum et sym)))
    (if e
        e
        (error "define-enum: unknown enum name" sym))))

(define (%enum-set-from-names et syms)
  (list->enum-set
   et
   (map (lambda (s) (%enum-lookup-or-error et s)) syms)))

;; §11 SRFI 128 Default Comparator Registration

(define (%enum-bv=? a b)
  (let ((la (bytevector-length a))
        (lb (bytevector-length b)))
    (and (= la lb)
         (let loop ((i 0))
           (cond
             ((>= i la) #t)
             ((= (bytevector-u8-ref a i) (bytevector-u8-ref b i))
              (loop (+ i 1)))
             (else #f))))))

(define (%enum-bv<? a b)
  (let ((la (bytevector-length a))
        (lb (bytevector-length b)))
    (cond
      ((< la lb) #t)
      ((> la lb) #f)
      (else
       (let loop ((i 0))
         (if (>= i la)
             #f
             (let ((ba (bytevector-u8-ref a i))
                   (bb (bytevector-u8-ref b i)))
               (cond
                 ((< ba bb) #t)
                 ((> ba bb) #f)
                 (else (loop (+ i 1)))))))))))

(define (%enum-bv-hash bv bound)
  (let ((len (bytevector-length bv)))
    (let loop ((i 0) (h (modulo (+ 593 len) bound)))
      (if (>= i len)
          (modulo h bound)
          (loop (+ i 1)
                (modulo (+ (* (modulo h 500000) 33) (bytevector-u8-ref bv i)) bound))))))

(define %enum-default-comparator
  (make-comparator
   enum?
   (lambda (a b)
     (and (eq? (enum-type a) (enum-type b))
          (= (enum-ordinal a) (enum-ordinal b))))
   (lambda (a b)
     (let ((ta (%enum-type-id (enum-type a)))
           (tb (%enum-type-id (enum-type b))))
       (if (= ta tb)
           (< (enum-ordinal a) (enum-ordinal b))
           (< ta tb))))
   (lambda (e)
     (let ((bound (hash-bound)))
       (modulo (+ (* (modulo (%enum-type-id (enum-type e)) 100000) 131)
                  (+ (enum-ordinal e) 613))
               bound)))))

(define %enum-set-default-comparator
  (make-comparator
   enum-set?
   (lambda (a b)
     (and (eq? (enum-set-type a) (enum-set-type b))
          (%enum-bv=? (%enum-set-bits a) (%enum-set-bits b))))
   (lambda (a b)
     (let ((ta (%enum-type-id (enum-set-type a)))
           (tb (%enum-type-id (enum-set-type b))))
       (if (= ta tb)
           (%enum-bv<? (%enum-set-bits a) (%enum-set-bits b))
           (< ta tb))))
   (lambda (es)
     (let ((bound (hash-bound)))
       (modulo (+ (* (modulo (%enum-type-id (enum-set-type es)) 100000) 137)
                  (%enum-bv-hash (%enum-set-bits es) bound))
               bound)))))

(comparator-register-default! %enum-default-comparator)
(comparator-register-default! %enum-set-default-comparator)
