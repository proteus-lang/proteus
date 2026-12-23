;;; =======================================================================
;;; Proteus Core Library: SRFI 179 (Nonempty Intervals and Arrays)
;;; Path: lib/core/array.scm
;;; Provides nonempty intervals, storage classes (generic + SRFI 160),
;;; general/specialized multidimensional arrays, views, and conversions.
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; §1. Internal Utilities
;;; -----------------------------------------------------------------------

(define (%arr-every pred xs)
  (cond
    ((null? xs) #t)
    ((pred (car xs)) (%arr-every pred (cdr xs)))
    (else #f)))

(define (%arr-vector-copy v)
  (let* ((n (vector-length v))
         (out (make-vector n)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (vector-set! out i (vector-ref v i))
            (loop (+ i 1)))
          out))))

(define (%arr-vector-fold kons knil v)
  (let ((n (vector-length v)))
    (let loop ((i 0) (acc knil))
      (if (< i n)
          (loop (+ i 1) (kons acc (vector-ref v i)))
          acc))))

(define (%arr-vector-equal? a b)
  (let ((na (vector-length a))
        (nb (vector-length b)))
    (if (not (= na nb))
        #f
        (let loop ((i 0))
          (cond
            ((>= i na) #t)
            ((not (= (vector-ref a i) (vector-ref b i))) #f)
            (else (loop (+ i 1))))))))

(define (%arr-list->exact-int-vector lst)
  (let* ((n (length lst))
         (v (make-vector n 0)))
    (let loop ((i 0) (xs lst))
      (if (null? xs)
          v
          (let ((x (car xs)))
            (if (not (and (integer? x) (exact? x)))
                (error "SRFI 179: expected exact integer" x))
            (vector-set! v i x)
            (loop (+ i 1) (cdr xs)))))))

(define (%arr-check-exact-int-vector v who)
  (if (not (vector? v))
      (error (string-append who ": expected vector") v))
  (let ((n (vector-length v)))
    (let loop ((i 0))
      (if (< i n)
          (let ((x (vector-ref v i)))
            (if (not (and (integer? x) (exact? x)))
                (error (string-append who ": expected exact integer element") x))
            (loop (+ i 1)))
          v))))

;;; -----------------------------------------------------------------------
;;; §2. Nonempty Intervals
;;; Representation: (vector 'srfi179-interval lower-vec upper-vec)
;;; -----------------------------------------------------------------------

(define (interval? x)
  (and (vector? x)
       (= (vector-length x) 3)
       (eq? (vector-ref x 0) 'srfi179-interval)))

(define (make-interval arg1 . rest)
  (let* ((lower-raw (if (null? rest)
                        (make-vector (vector-length arg1) 0)
                        arg1))
         (upper-raw (if (null? rest) arg1 (car rest)))
         (lb (%arr-vector-copy (%arr-check-exact-int-vector lower-raw "make-interval")))
         (ub (%arr-vector-copy (%arr-check-exact-int-vector upper-raw "make-interval")))
         (dim (vector-length lb)))
    (if (not (= dim (vector-length ub)))
        (error "make-interval: lower and upper bound dimensions differ" dim (vector-length ub)))
    (let loop ((i 0))
      (if (< i dim)
          (if (not (< (vector-ref lb i) (vector-ref ub i)))
              (error "make-interval: interval must be nonempty (lower < upper)" i (vector-ref lb i) (vector-ref ub i))
              (loop (+ i 1)))))
    (vector 'srfi179-interval lb ub)))

(define (%arr-assert-interval iv who)
  (if (not (interval? iv))
      (error (string-append who ": expected interval") iv)))

(define (interval-dimension iv)
  (%arr-assert-interval iv "interval-dimension")
  (vector-length (vector-ref iv 1)))

(define (interval-lower-bound iv i)
  (%arr-assert-interval iv "interval-lower-bound")
  (let ((lb (vector-ref iv 1)))
    (if (or (< i 0) (>= i (vector-length lb)))
        (error "interval-lower-bound: axis out of range" i))
    (vector-ref lb i)))

(define (interval-upper-bound iv i)
  (%arr-assert-interval iv "interval-upper-bound")
  (let ((ub (vector-ref iv 2)))
    (if (or (< i 0) (>= i (vector-length ub)))
        (error "interval-upper-bound: axis out of range" i))
    (vector-ref ub i)))

(define (interval-lower-bounds->list iv)
  (%arr-assert-interval iv "interval-lower-bounds->list")
  (vector->list (vector-ref iv 1)))

(define (interval-upper-bounds->list iv)
  (%arr-assert-interval iv "interval-upper-bounds->list")
  (vector->list (vector-ref iv 2)))

(define (interval-lower-bounds->vector iv)
  (%arr-assert-interval iv "interval-lower-bounds->vector")
  (%arr-vector-copy (vector-ref iv 1)))

(define (interval-upper-bounds->vector iv)
  (%arr-assert-interval iv "interval-upper-bounds->vector")
  (%arr-vector-copy (vector-ref iv 2)))

(define (interval-volume iv)
  (%arr-assert-interval iv "interval-volume")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (dim (vector-length lb)))
    (let loop ((i 0) (acc 1))
      (if (>= i dim)
          acc
          (loop (+ i 1) (* acc (- (vector-ref ub i) (vector-ref lb i))))))))

(define (interval= iv1 iv2)
  (%arr-assert-interval iv1 "interval=")
  (%arr-assert-interval iv2 "interval=")
  (and (%arr-vector-equal? (vector-ref iv1 1) (vector-ref iv2 1))
       (%arr-vector-equal? (vector-ref iv1 2) (vector-ref iv2 2))))

(define (interval-subset? iv1 iv2)
  (%arr-assert-interval iv1 "interval-subset?")
  (%arr-assert-interval iv2 "interval-subset?")
  (let ((lb1 (vector-ref iv1 1))
        (ub1 (vector-ref iv1 2))
        (lb2 (vector-ref iv2 1))
        (ub2 (vector-ref iv2 2)))
    (if (not (= (vector-length lb1) (vector-length lb2)))
        #f
        (let loop ((i 0))
          (cond
            ((>= i (vector-length lb1)) #t)
            ((or (< (vector-ref lb1 i) (vector-ref lb2 i))
                 (> (vector-ref ub1 i) (vector-ref ub2 i)))
             #f)
            (else (loop (+ i 1))))))))

(define (interval-contains-multi-index? iv . indices)
  (%arr-assert-interval iv "interval-contains-multi-index?")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (dim (vector-length lb)))
    (if (not (= (length indices) dim))
        #f
        (let loop ((i 0) (xs indices))
          (cond
            ((null? xs) #t)
            ((not (and (integer? (car xs)) (exact? (car xs)))) #f)
            ((or (< (car xs) (vector-ref lb i))
                 (>= (car xs) (vector-ref ub i)))
             #f)
            (else (loop (+ i 1) (cdr xs))))))))

(define (interval-for-each f iv)
  (%arr-assert-interval iv "interval-for-each")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (dim (vector-length lb)))
    (if (= dim 0)
        (f)
        (let axis-loop ((axis 0) (acc-rev '()))
          (if (= axis dim)
              (apply f (reverse acc-rev))
              (let ((hi (vector-ref ub axis)))
                (let loop ((k (vector-ref lb axis)))
                  (if (< k hi)
                      (begin
                        (axis-loop (+ axis 1) (cons k acc-rev))
                        (loop (+ k 1)))))))))))

(define (interval-translate iv translation)
  (%arr-assert-interval iv "interval-translate")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (t (%arr-check-exact-int-vector translation "interval-translate"))
         (dim (vector-length lb)))
    (if (not (= dim (vector-length t)))
        (error "interval-translate: dimension mismatch" dim (vector-length t)))
    (let ((nlb (make-vector dim 0))
          (nub (make-vector dim 0)))
      (let loop ((i 0))
        (if (< i dim)
            (begin
              (vector-set! nlb i (+ (vector-ref lb i) (vector-ref t i)))
              (vector-set! nub i (+ (vector-ref ub i) (vector-ref t i)))
              (loop (+ i 1)))))
      (vector 'srfi179-interval nlb nub))))

(define (interval-permute iv perm)
  (%arr-assert-interval iv "interval-permute")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (p (%arr-check-exact-int-vector perm "interval-permute"))
         (dim (vector-length lb)))
    (if (not (= dim (vector-length p)))
        (error "interval-permute: dimension mismatch" dim (vector-length p)))
    (let ((nlb (make-vector dim 0))
          (nub (make-vector dim 0))
          (seen (make-vector dim #f)))
      (let loop ((i 0))
        (if (< i dim)
            (let ((ax (vector-ref p i)))
              (if (or (< ax 0) (>= ax dim) (vector-ref seen ax))
                  (error "interval-permute: invalid permutation" perm))
              (vector-set! seen ax #t)
              (vector-set! nlb i (vector-ref lb ax))
              (vector-set! nub i (vector-ref ub ax))
              (loop (+ i 1)))))
      (vector 'srfi179-interval nlb nub))))

(define (interval-dilate iv lower-diffs upper-diffs)
  (%arr-assert-interval iv "interval-dilate")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (ld (%arr-check-exact-int-vector lower-diffs "interval-dilate"))
         (ud (%arr-check-exact-int-vector upper-diffs "interval-dilate"))
         (dim (vector-length lb)))
    (if (or (not (= dim (vector-length ld))) (not (= dim (vector-length ud))))
        (error "interval-dilate: dimension mismatch" dim))
    (let ((nlb (make-vector dim 0))
          (nub (make-vector dim 0)))
      (let loop ((i 0))
        (if (< i dim)
            (begin
              (vector-set! nlb i (+ (vector-ref lb i) (vector-ref ld i)))
              (vector-set! nub i (+ (vector-ref ub i) (vector-ref ud i)))
              (loop (+ i 1)))))
      (make-interval nlb nub))))

(define (interval-intersect iv1 . rest)
  (%arr-assert-interval iv1 "interval-intersect")
  (let* ((dim (interval-dimension iv1))
         (nlb (%arr-vector-copy (vector-ref iv1 1)))
         (nub (%arr-vector-copy (vector-ref iv1 2))))
    (let oloop ((ivs rest))
      (if (null? ivs)
          (let check ((i 0))
            (if (>= i dim)
                (vector 'srfi179-interval nlb nub)
                (if (>= (vector-ref nlb i) (vector-ref nub i))
                    #f
                    (check (+ i 1)))))
          (let ((iv (car ivs)))
            (%arr-assert-interval iv "interval-intersect")
            (if (not (= (interval-dimension iv) dim))
                (error "interval-intersect: dimension mismatch" dim (interval-dimension iv)))
            (let iloop ((i 0))
              (if (< i dim)
                  (begin
                    (if (> (vector-ref (vector-ref iv 1) i) (vector-ref nlb i))
                        (vector-set! nlb i (vector-ref (vector-ref iv 1) i)))
                    (if (< (vector-ref (vector-ref iv 2) i) (vector-ref nub i))
                        (vector-set! nub i (vector-ref (vector-ref iv 2) i)))
                    (iloop (+ i 1)))))
            (oloop (cdr ivs)))))))

(define (interval-scale iv scales)
  (%arr-assert-interval iv "interval-scale")
  (let* ((lb (vector-ref iv 1))
         (ub (vector-ref iv 2))
         (sc (%arr-check-exact-int-vector scales "interval-scale"))
         (dim (vector-length lb)))
    (if (not (= dim (vector-length sc)))
        (error "interval-scale: dimension mismatch" dim (vector-length sc)))
    (let ((nlb (make-vector dim 0))
          (nub (make-vector dim 0)))
      (let loop ((i 0))
        (if (< i dim)
            (let ((s (vector-ref sc i)))
              (if (<= s 0)
                  (error "interval-scale: scale must be positive" s))
              (vector-set! nlb i (ceiling (/ (vector-ref lb i) s)))
              (vector-set! nub i (ceiling (/ (vector-ref ub i) s)))
              (loop (+ i 1)))))
      (make-interval nlb nub))))

(define (interval-cartesian-product iv1 . rest)
  (%arr-assert-interval iv1 "interval-cartesian-product")
  (let* ((all (cons iv1 rest))
         (total-dim (let loop ((xs all) (acc 0))
                      (if (null? xs)
                          acc
                          (begin
                            (%arr-assert-interval (car xs) "interval-cartesian-product")
                            (loop (cdr xs) (+ acc (interval-dimension (car xs))))))))
         (nlb (make-vector total-dim 0))
         (nub (make-vector total-dim 0)))
    (let oloop ((xs all) (off 0))
      (if (null? xs)
          (vector 'srfi179-interval nlb nub)
          (let* ((iv (car xs))
                 (lb (vector-ref iv 1))
                 (ub (vector-ref iv 2))
                 (d (vector-length lb)))
            (let iloop ((i 0))
              (if (< i d)
                  (begin
                    (vector-set! nlb (+ off i) (vector-ref lb i))
                    (vector-set! nub (+ off i) (vector-ref ub i))
                    (iloop (+ i 1)))))
            (oloop (cdr xs) (+ off d)))))))

(define (interval-projections iv right-dimension)
  (%arr-assert-interval iv "interval-projections")
  (let ((dim (interval-dimension iv)))
    (if (or (< right-dimension 0) (> right-dimension dim))
        (error "interval-projections: invalid right-dimension" right-dimension dim))
    (let* ((left-dim (- dim right-dimension))
           (lb (vector-ref iv 1))
           (ub (vector-ref iv 2))
           (llb (make-vector left-dim 0))
           (lub (make-vector left-dim 0))
           (rlb (make-vector right-dimension 0))
           (rub (make-vector right-dimension 0)))
      (let lloop ((i 0))
        (if (< i left-dim)
            (begin
              (vector-set! llb i (vector-ref lb i))
              (vector-set! lub i (vector-ref ub i))
              (lloop (+ i 1)))))
      (let rloop ((i 0))
        (if (< i right-dimension)
            (begin
              (vector-set! rlb i (vector-ref lb (+ left-dim i)))
              (vector-set! rub i (vector-ref ub (+ left-dim i)))
              (rloop (+ i 1)))))
      (values (vector 'srfi179-interval llb lub)
              (vector 'srfi179-interval rlb rub)))))

;;; -----------------------------------------------------------------------
;;; §3. Storage Classes (Generic + SRFI 160 Integration)
;;; Representation:
;;;   (vector 'srfi179-storage getter setter checker maker copier length default)
;;; -----------------------------------------------------------------------

(define (storage-class? x)
  (and (vector? x)
       (= (vector-length x) 8)
       (eq? (vector-ref x 0) 'srfi179-storage)))

(define (make-storage-class getter setter checker maker copier len default)
  (vector 'srfi179-storage getter setter checker maker copier len default))

(define (storage-class-getter sc)  (vector-ref sc 1))
(define (storage-class-setter sc)  (vector-ref sc 2))
(define (storage-class-checker sc) (vector-ref sc 3))
(define (storage-class-maker sc)   (vector-ref sc 4))
(define (storage-class-copier sc)  (vector-ref sc 5))
(define (storage-class-length sc)  (vector-ref sc 6))
(define (storage-class-default sc) (vector-ref sc 7))

(define (%arr-generic-copier to at from start end)
  (let loop ((i start) (j at))
    (if (< i end)
        (begin
          (vector-set! to j (vector-ref from i))
          (loop (+ i 1) (+ j 1))))))

(define generic-storage-class
  (make-storage-class
   (lambda (v i) (vector-ref v i))
   (lambda (v i x) (vector-set! v i x))
   (lambda (x) #t)
   (lambda (n init) (make-vector n init))
   %arr-generic-copier
   (lambda (v) (vector-length v))
   #f))

(define (%arr-make-u8-copier to at from start end)
  (bytevector-copy! to at from start end))

(define u8-storage-class
  (make-storage-class
   (lambda (bv i) (bytevector-u8-ref bv i))
   (lambda (bv i x) (bytevector-u8-set! bv i x))
   (lambda (x) (and (integer? x) (exact? x) (>= x 0) (<= x 255)))
   (lambda (n init) (make-bytevector n init))
   %arr-make-u8-copier
   (lambda (bv) (bytevector-length bv))
   0))

;;; -----------------------------------------------------------------------
;;; §4. Arrays (General & Specialized)
;;; Representation:
;;;   (vector 'srfi179-array domain getter setter storage-class body indexer safe?)
;;; -----------------------------------------------------------------------

(define *specialized-array-default-safe?* (cons #f '()))
(define *specialized-array-default-mutable?* (cons #t '()))

(define (specialized-array-default-safe? . rest)
  (if (null? rest)
      (car *specialized-array-default-safe?*)
      (set-car! *specialized-array-default-safe?* (if (car rest) #t #f))))

(define (specialized-array-default-mutable? . rest)
  (if (null? rest)
      (car *specialized-array-default-mutable?*)
      (set-car! *specialized-array-default-mutable?* (if (car rest) #t #f))))

(define (array? x)
  (and (vector? x)
       (= (vector-length x) 8)
       (eq? (vector-ref x 0) 'srfi179-array)))

(define (make-array domain getter . rest)
  (%arr-assert-interval domain "make-array")
  (let ((setter (if (null? rest) #f (car rest))))
    (vector 'srfi179-array domain getter setter #f #f #f #f)))

(define (array-domain arr)    (vector-ref arr 1))
(define (array-getter arr)    (vector-ref arr 2))
(define (array-setter arr)    (vector-ref arr 3))
(define (array-dimension arr) (interval-dimension (vector-ref arr 1)))
(define (mutable-array? arr)  (and (array? arr) (if (vector-ref arr 3) #t #f)))

(define (specialized-array? x)
  (and (array? x)
       (if (vector-ref x 4) #t #f)))

(define (array-storage-class arr) (vector-ref arr 4))
(define (array-body arr)          (vector-ref arr 5))
(define (array-indexer arr)       (vector-ref arr 6))
(define (array-safe? arr)         (vector-ref arr 7))

(define (array-ref arr . indices)
  (if (not (apply interval-contains-multi-index? (cons (array-domain arr) indices)))
      (error "array-ref: multi-index out of bounds" indices))
  (apply (array-getter arr) indices))

(define (array-set! arr val . indices)
  (if (not (mutable-array? arr))
      (error "array-set!: array is immutable"))
  (if (not (apply interval-contains-multi-index? (cons (array-domain arr) indices)))
      (error "array-set!: multi-index out of bounds" indices))
  (apply (array-setter arr) (cons val indices)))

(define (array-freeze! arr)
  (vector 'srfi179-array
          (vector-ref arr 1)
          (vector-ref arr 2)
          #f
          (vector-ref arr 4)
          (vector-ref arr 5)
          (vector-ref arr 6)
          (vector-ref arr 7)))

(define (%arr-make-default-indexer domain)
  (let* ((lb (vector-ref domain 1))
         (ub (vector-ref domain 2))
         (dim (vector-length lb))
         (coeffs (make-vector dim 1)))
    (let loop ((i (- dim 2)))
      (if (>= i 0)
          (begin
            (let ((next-len (- (vector-ref ub (+ i 1)) (vector-ref lb (+ i 1)))))
              (vector-set! coeffs i (* (vector-ref coeffs (+ i 1)) next-len)))
            (loop (- i 1)))))
    (lambda indices
      (let loop ((i 0) (xs indices) (acc 0))
        (if (null? xs)
            acc
            (loop (+ i 1)
                  (cdr xs)
                  (+ acc (* (- (car xs) (vector-ref lb i))
                            (vector-ref coeffs i)))))))))

(define (make-specialized-array domain . rest)
  (%arr-assert-interval domain "make-specialized-array")
  (let* ((sc (if (pair? rest) (car rest) generic-storage-class))
         (rest2 (if (pair? rest) (cdr rest) '()))
         (init (if (pair? rest2) (car rest2) (storage-class-default sc)))
         (rest3 (if (pair? rest2) (cdr rest2) '()))
         (safe? (if (pair? rest3) (car rest3) (specialized-array-default-safe?)))
         (vol (interval-volume domain))
         (body ((storage-class-maker sc) vol init))
         (indexer (%arr-make-default-indexer domain))
         (sget (storage-class-getter sc))
         (sset (storage-class-setter sc))
         (chk (storage-class-checker sc))
         (getter (lambda indices
                   (sget body (apply indexer indices))))
         (setter (if (specialized-array-default-mutable?)
                     (lambda (val . indices)
                       (if (and safe? (not (chk val)))
                           (error "array-set!: value fails storage-class check" val))
                       (sset body (apply indexer indices) val))
                     #f)))
    (vector 'srfi179-array domain getter setter sc body indexer safe?)))

(define (array-copy arr . rest)
  (let* ((sc (if (pair? rest) (car rest) generic-storage-class))
         (dom (array-domain arr))
         (res (make-specialized-array dom sc)))
    (interval-for-each
     (lambda indices
       (apply array-set! (cons res (cons (apply (array-getter arr) indices) indices))))
     dom)
    res))

;;; -----------------------------------------------------------------------
;;; §5. Views, Transformations, Mapping, Folding & Conversions
;;; -----------------------------------------------------------------------

(define (array-translate arr translation)
  (let* ((dom (interval-translate (array-domain arr) translation))
         (getter (array-getter arr))
         (setter (array-setter arr))
         (dim (vector-length translation))
         (unshift (lambda (indices)
                    (let loop ((i 0) (xs indices) (acc '()))
                      (if (null? xs)
                          (reverse acc)
                          (loop (+ i 1)
                                (cdr xs)
                                (cons (- (car xs) (vector-ref translation i)) acc)))))))
    (make-array dom
                (lambda indices (apply getter (unshift indices)))
                (if setter
                    (lambda (val . indices) (apply setter (cons val (unshift indices))))
                    #f))))

(define (array-permute arr perm)
  (let* ((dom (interval-permute (array-domain arr) perm))
         (dim (vector-length perm))
         (inv (make-vector dim 0)))
    (let loop ((i 0))
      (if (< i dim)
          (begin
            (vector-set! inv (vector-ref perm i) i)
            (loop (+ i 1)))))
    (let ((unperm (lambda (indices)
                    (let ((v (list->vector indices)))
                      (let loop ((i 0) (acc '()))
                        (if (>= i dim)
                            (reverse acc)
                            (loop (+ i 1) (cons (vector-ref v (vector-ref inv i)) acc))))))))
      (make-array dom
                  (lambda indices (apply (array-getter arr) (unperm indices)))
                  (if (array-setter arr)
                      (lambda (val . indices) (apply (array-setter arr) (cons val (unperm indices))))
                      #f)))))

(define (array-extract arr sub-domain)
  (if (not (interval-subset? sub-domain (array-domain arr)))
      (error "array-extract: sub-domain is not a subset of array domain"))
  (make-array sub-domain (array-getter arr) (array-setter arr)))

(define (array-map f arr1 . rest)
  (let* ((dom (array-domain arr1))
         (all (cons arr1 rest)))
    (make-array dom
                (lambda indices
                  (apply f (map (lambda (a) (apply (array-getter a) indices)) all))))))

(define (array-for-each f arr1 . rest)
  (let ((dom (array-domain arr1))
        (all (cons arr1 rest)))
    (interval-for-each
     (lambda indices
       (apply f (map (lambda (a) (apply (array-getter a) indices)) all)))
     dom)))

(define (array-fold kons knil arr)
  (let ((acc (cons knil '())))
    (interval-for-each
     (lambda indices
       (set-car! acc (kons (apply (array-getter arr) indices) (car acc))))
     (array-domain arr))
    (car acc)))

(define (array-fold-right kons knil arr)
  (let ((lst (array->list arr)))
    (let loop ((xs lst))
      (if (null? xs)
          knil
          (kons (car xs) (loop (cdr xs)))))))

(define (array->list arr)
  (let ((acc (cons '() '())))
    (interval-for-each
     (lambda indices
       (set-car! acc (cons (apply (array-getter arr) indices) (car acc))))
     (array-domain arr))
    (reverse (car acc))))

(define (list->array domain lst . rest)
  (let* ((sc (if (pair? rest) (car rest) generic-storage-class))
         (arr (make-specialized-array domain sc))
         (cur (cons lst '())))
    (interval-for-each
     (lambda indices
       (if (null? (car cur))
           (error "list->array: list too short for domain"))
       (apply array-set! (cons arr (cons (caar cur) indices)))
       (set-car! cur (cdar cur)))
     domain)
    arr))

(define (array->vector arr)
  (list->vector (array->list arr)))

(define (vector->array domain vec . rest)
  (apply list->array (cons domain (cons (vector->list vec) rest))))

(define (array-assign! dest src)
  (if (not (interval= (array-domain dest) (array-domain src)))
      (error "array-assign!: domains must be equal"))
  (interval-for-each
   (lambda indices
     (apply array-set! (cons dest (cons (apply (array-getter src) indices) indices))))
   (array-domain dest))
  dest)

(define (array-every pred arr)
  (call-with-current-continuation
   (lambda (exit)
     (interval-for-each
      (lambda indices
        (if (not (pred (apply (array-getter arr) indices)))
            (exit #f)))
      (array-domain arr))
     #t)))

(define (array-any pred arr)
  (call-with-current-continuation
   (lambda (exit)
     (interval-for-each
      (lambda indices
        (let ((v (pred (apply (array-getter arr) indices))))
          (if v (exit v))))
      (array-domain arr))
     #f)))

(define (array-reduce op arr)
  (let ((lst (array->list arr)))
    (if (null? lst)
        (error "array-reduce: empty array")
        (let loop ((acc (car lst)) (xs (cdr lst)))
          (if (null? xs)
              acc
              (loop (op acc (car xs)) (cdr xs)))))))
