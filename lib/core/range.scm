;;; =======================================================================
;;; Proteus Standard Library: Range Objects (SRFI 196)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Core Record Type & Complexity Management

(define *range-max-complexity* 16)

(define-record-type <range>
  (%make-raw-range start-index length indexer complexity)
  range?
  (start-index %range-start-index)
  (length range-length)
  (indexer %range-indexer)
  (complexity %range-complexity))

(define (%range-raw-ref r n)
  ((%range-indexer r) (+ (%range-start-index r) n)))

(define (%range-check-range who r)
  (if (not (range? r))
      (error (string-append who ": expected a range") r)))

(define (%range-check-exact-nonneg who n)
  (if (not (and (exact-integer? n) (>= n 0)))
      (error (string-append who ": expected a non-negative exact integer") n)))

(define (%range-materialize r)
  (let* ((len (range-length r))
         (vec (make-vector len)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (vector-set! vec i (%range-raw-ref r i))
            (loop (+ i 1)))
          (%make-raw-range 0 len (lambda (n) (vector-ref vec n)) 0)))))

(define (%range-maybe-compact start len indexer complexity)
  (let ((r (%make-raw-range start len indexer complexity)))
    (if (> complexity *range-max-complexity*)
        (%range-materialize r)
        r)))

(define (%range-min-length rs)
  (let loop ((rest (cdr rs)) (m (range-length (car rs))))
    (if (null? rest)
        m
        (let ((l (range-length (car rest))))
          (loop (cdr rest) (if (< l m) l m))))))

(define (%range-elems-at rs i)
  (let loop ((rest rs) (acc '()))
    (if (null? rest)
        (reverse acc)
        (loop (cdr rest) (cons (%range-raw-ref (car rest) i) acc)))))

(define (%range-list->vector xs)
  (let* ((len (length xs))
         (vec (make-vector len)))
    (let loop ((i 0) (rest xs))
      (if (null? rest)
          vec
          (begin
            (vector-set! vec i (car rest))
            (loop (+ i 1) (cdr rest)))))))

(define (%range-vector->raw vec)
  (let ((len (vector-length vec)))
    (%make-raw-range 0 len (lambda (n) (vector-ref vec n)) 0)))

(define %range-empty
  (%make-raw-range 0 0 (lambda (n) (error "range-ref: empty range" n)) 0))

;; §2 Constructors

(define (range len indexer)
  (%range-check-exact-nonneg "range" len)
  (if (not (procedure? indexer))
      (error "range: expected a procedure" indexer))
  (%make-raw-range 0 len indexer 0))

(define (numeric-range start end . rest)
  (let ((step (if (null? rest) 1 (car rest))))
    (if (not (and (real? start) (real? end) (real? step)))
        (error "numeric-range: expected real numbers" start end step))
    (if (zero? step)
        (error "numeric-range: step cannot be zero"))
    (let ((diff (- end start)))
      (if (or (and (> step 0) (<= end start))
              (and (< step 0) (>= end start)))
          %range-empty
          (let* ((q (/ diff step))
                 (len (exact (ceiling q))))
            (%make-raw-range
             0
             (if (< len 0) 0 len)
             (lambda (n) (+ start (* n step)))
             0))))))

(define (iota-range len . rest)
  (%range-check-exact-nonneg "iota-range" len)
  (let* ((start (if (null? rest) 0 (car rest)))
         (rest2 (if (null? rest) '() (cdr rest)))
         (step (if (null? rest2) 1 (car rest2))))
    (if (= len 0)
        %range-empty
        (%make-raw-range
         0
         len
         (lambda (n) (+ start (* n step)))
         0))))

(define (vector-range vec)
  (if (not (vector? vec))
      (error "vector-range: expected a vector" vec))
  (%range-vector->raw vec))

(define (string-range str)
  (if (not (string? str))
      (error "string-range: expected a string" str))
  (let ((len (string-length str)))
    (%make-raw-range 0 len (lambda (n) (string-ref str n)) 0)))

(define (%range-bsearch-segment ends total-segs idx)
  (let loop ((lo 0) (hi (- total-segs 1)))
    (if (= lo hi)
        lo
        (let ((mid (quotient (+ lo hi) 2)))
          (if (< idx (vector-ref ends mid))
              (loop lo mid)
              (loop (+ mid 1) hi))))))

(define (range-append . ranges)
  (let loop ((rs ranges) (kept '()) (total 0) (max-c 0))
    (if (null? rs)
        (cond
          ((null? kept) %range-empty)
          ((null? (cdr kept)) (car kept))
          (else
           (let* ((ordered (reverse kept))
                  (n-segs (length ordered))
                  (seg-vec (%range-list->vector ordered))
                  (starts (make-vector n-segs))
                  (ends (make-vector n-segs)))
             (let build ((i 0) (acc 0))
               (if (< i n-segs)
                   (let ((l (range-length (vector-ref seg-vec i))))
                     (vector-set! starts i acc)
                     (vector-set! ends i (+ acc l))
                     (build (+ i 1) (+ acc l)))))
             (%range-maybe-compact
              0
              total
              (lambda (idx)
                (let ((si (%range-bsearch-segment ends n-segs idx)))
                  (%range-raw-ref
                   (vector-ref seg-vec si)
                   (- idx (vector-ref starts si)))))
              (+ max-c 1)))))
        (let ((r (car rs)))
          (%range-check-range "range-append" r)
          (let ((l (range-length r)))
            (if (= l 0)
                (loop (cdr rs) kept total max-c)
                (let ((c (%range-complexity r)))
                  (loop (cdr rs)
                        (cons r kept)
                        (+ total l)
                        (if (> c max-c) c max-c)))))))))

;; §3 Predicates & Accessors

(define (range=? equal r1 . rest)
  (%range-check-range "range=?" r1)
  (if (null? rest)
      #t
      (let ((len (range-length r1)))
        (let check-ranges ((rs rest))
          (if (null? rs)
              #t
              (let ((r2 (car rs)))
                (%range-check-range "range=?" r2)
                (if (not (= len (range-length r2)))
                    #f
                    (let check-elems ((i 0))
                      (if (= i len)
                          (check-ranges (cdr rs))
                          (if (equal (%range-raw-ref r1 i)
                                     (%range-raw-ref r2 i))
                              (check-elems (+ i 1))
                              #f))))))))))

(define (range-ref r n)
  (%range-check-range "range-ref" r)
  (%range-check-exact-nonneg "range-ref" n)
  (if (>= n (range-length r))
      (error "range-ref: index out of bounds" n (range-length r)))
  (%range-raw-ref r n))

(define (range-first r)
  (%range-check-range "range-first" r)
  (if (= (range-length r) 0)
      (error "range-first: empty range"))
  (%range-raw-ref r 0))

(define (range-last r)
  (%range-check-range "range-last" r)
  (let ((len (range-length r)))
    (if (= len 0)
        (error "range-last: empty range"))
    (%range-raw-ref r (- len 1))))

;; §4 Slicing & Structural Operations

(define (subrange r start end)
  (%range-check-range "subrange" r)
  (%range-check-exact-nonneg "subrange" start)
  (%range-check-exact-nonneg "subrange" end)
  (let ((len (range-length r)))
    (if (or (> start end) (> end len))
        (error "subrange: invalid bounds" start end len))
    (if (and (= start 0) (= end len))
        r
        (%make-raw-range
         (+ (%range-start-index r) start)
         (- end start)
         (%range-indexer r)
         (%range-complexity r)))))

(define (range-split-at r index)
  (%range-check-range "range-split-at" r)
  (%range-check-exact-nonneg "range-split-at" index)
  (let ((len (range-length r)))
    (if (> index len)
        (error "range-split-at: index out of bounds" index len))
    (values (subrange r 0 index)
            (subrange r index len))))

(define (range-segment r k)
  (%range-check-range "range-segment" r)
  (if (not (and (exact-integer? k) (> k 0)))
      (error "range-segment: expected a positive exact integer" k))
  (let ((len (range-length r)))
    (let loop ((i 0) (acc '()))
      (if (>= i len)
          (reverse acc)
          (let ((end (let ((next (+ i k)))
                       (if (> next len) len next))))
            (loop end (cons (subrange r i end) acc)))))))

(define (range-take r count)
  (%range-check-range "range-take" r)
  (%range-check-exact-nonneg "range-take" count)
  (subrange r 0 count))

(define (range-take-right r count)
  (%range-check-range "range-take-right" r)
  (%range-check-exact-nonneg "range-take-right" count)
  (let ((len (range-length r)))
    (if (> count len)
        (error "range-take-right: count out of bounds" count len))
    (subrange r (- len count) len)))

(define (range-drop r count)
  (%range-check-range "range-drop" r)
  (%range-check-exact-nonneg "range-drop" count)
  (subrange r count (range-length r)))

(define (range-drop-right r count)
  (%range-check-range "range-drop-right" r)
  (%range-check-exact-nonneg "range-drop-right" count)
  (let ((len (range-length r)))
    (if (> count len)
        (error "range-drop-right: count out of bounds" count len))
    (subrange r 0 (- len count))))

(define (range-reverse r)
  (%range-check-range "range-reverse" r)
  (let ((len (range-length r)))
    (if (<= len 1)
        r
        (%range-maybe-compact
         0
         len
         (lambda (n) (%range-raw-ref r (- (- len 1) n)))
         (+ (%range-complexity r) 1)))))

;; §5 Higher-Order Iteration & Filtering

(define (range-count pred r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0) (cnt 0))
          (if (= i len)
              cnt
              (loop (+ i 1)
                    (if (pred (%range-raw-ref r1 i)) (+ cnt 1) cnt))))
        (let loop ((i 0) (cnt 0))
          (if (= i len)
              cnt
              (loop (+ i 1)
                    (if (apply pred (%range-elems-at rs i)) (+ cnt 1) cnt)))))))

(define (range-map->list proc r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i (- len 1)) (acc '()))
          (if (< i 0)
              acc
              (loop (- i 1) (cons (proc (%range-raw-ref r1 i)) acc))))
        (let loop ((i (- len 1)) (acc '()))
          (if (< i 0)
              acc
              (loop (- i 1) (cons (apply proc (%range-elems-at rs i)) acc)))))))

(define (range-map->vector proc r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs))
         (vec (make-vector len)))
    (if (null? rest)
        (let loop ((i 0))
          (if (= i len)
              vec
              (begin
                (vector-set! vec i (proc (%range-raw-ref r1 i)))
                (loop (+ i 1)))))
        (let loop ((i 0))
          (if (= i len)
              vec
              (begin
                (vector-set! vec i (apply proc (%range-elems-at rs i)))
                (loop (+ i 1))))))))

(define (range-for-each proc r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0))
          (if (< i len)
              (begin
                (proc (%range-raw-ref r1 i))
                (loop (+ i 1)))))
        (let loop ((i 0))
          (if (< i len)
              (begin
                (apply proc (%range-elems-at rs i))
                (loop (+ i 1))))))))

(define (range-fold kons knil r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0) (acc knil))
          (if (= i len)
              acc
              (loop (+ i 1) (kons acc (%range-raw-ref r1 i)))))
        (let loop ((i 0) (acc knil))
          (if (= i len)
              acc
              (loop (+ i 1) (apply kons (cons acc (%range-elems-at rs i)))))))))

(define (range-fold-right kons knil r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i (- len 1)) (acc knil))
          (if (< i 0)
              acc
              (loop (- i 1) (kons acc (%range-raw-ref r1 i)))))
        (let loop ((i (- len 1)) (acc knil))
          (if (< i 0)
              acc
              (loop (- i 1) (apply kons (cons acc (%range-elems-at rs i)))))))))

(define (range-any pred r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0))
          (if (= i len)
              #f
              (let ((res (pred (%range-raw-ref r1 i))))
                (if res res (loop (+ i 1))))))
        (let loop ((i 0))
          (if (= i len)
              #f
              (let ((res (apply pred (%range-elems-at rs i))))
                (if res res (loop (+ i 1)))))))))

(define (range-every pred r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0) (last #t))
          (if (= i len)
              last
              (let ((res (pred (%range-raw-ref r1 i))))
                (if res (loop (+ i 1) res) #f))))
        (let loop ((i 0) (last #t))
          (if (= i len)
              last
              (let ((res (apply pred (%range-elems-at rs i))))
                (if res (loop (+ i 1) res) #f)))))))

(define (range-filter->list pred r)
  (%range-check-range "range-filter->list" r)
  (let ((len (range-length r)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (let ((x (%range-raw-ref r i)))
            (loop (- i 1) (if (pred x) (cons x acc) acc)))))))

(define (range-filter pred r)
  (%range-check-range "range-filter" r)
  (%range-vector->raw (%range-list->vector (range-filter->list pred r))))

(define (range-remove->list pred r)
  (%range-check-range "range-remove->list" r)
  (let ((len (range-length r)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (let ((x (%range-raw-ref r i)))
            (loop (- i 1) (if (pred x) acc (cons x acc))))))))

(define (range-remove pred r)
  (%range-check-range "range-remove" r)
  (%range-vector->raw (%range-list->vector (range-remove->list pred r))))

;; §6 Searching

(define (range-index pred r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i 0))
          (if (= i len)
              #f
              (if (pred (%range-raw-ref r1 i)) i (loop (+ i 1)))))
        (let loop ((i 0))
          (if (= i len)
              #f
              (if (apply pred (%range-elems-at rs i)) i (loop (+ i 1))))))))

(define (range-index-right pred r1 . rest)
  (let* ((rs (cons r1 rest))
         (len (%range-min-length rs)))
    (if (null? rest)
        (let loop ((i (- len 1)))
          (if (< i 0)
              #f
              (if (pred (%range-raw-ref r1 i)) i (loop (- i 1)))))
        (let loop ((i (- len 1)))
          (if (< i 0)
              #f
              (if (apply pred (%range-elems-at rs i)) i (loop (- i 1))))))))

(define (range-take-while pred r)
  (%range-check-range "range-take-while" r)
  (let ((len (range-length r)))
    (let loop ((i 0))
      (if (or (= i len) (not (pred (%range-raw-ref r i))))
          (subrange r 0 i)
          (loop (+ i 1))))))

(define (range-take-while-right pred r)
  (%range-check-range "range-take-while-right" r)
  (let ((len (range-length r)))
    (let loop ((i (- len 1)))
      (if (or (< i 0) (not (pred (%range-raw-ref r i))))
          (subrange r (+ i 1) len)
          (loop (- i 1))))))

(define (range-drop-while pred r)
  (%range-check-range "range-drop-while" r)
  (let ((len (range-length r)))
    (let loop ((i 0))
      (if (or (= i len) (not (pred (%range-raw-ref r i))))
          (subrange r i len)
          (loop (+ i 1))))))

(define (range-drop-while-right pred r)
  (%range-check-range "range-drop-while-right" r)
  (let ((len (range-length r)))
    (let loop ((i (- len 1)))
      (if (or (< i 0) (not (pred (%range-raw-ref r i))))
          (subrange r 0 (+ i 1))
          (loop (- i 1))))))

;; §7 Conversions

(define (range->list r)
  (%range-check-range "range->list" r)
  (let ((len (range-length r)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (%range-raw-ref r i) acc))))))

(define (range->vector r)
  (%range-check-range "range->vector" r)
  (let* ((len (range-length r))
         (vec (make-vector len)))
    (let loop ((i 0))
      (if (= i len)
          vec
          (begin
            (vector-set! vec i (%range-raw-ref r i))
            (loop (+ i 1)))))))

(define (range->string r)
  (%range-check-range "range->string" r)
  (let* ((len (range-length r))
         (str (make-string len)))
    (let loop ((i 0))
      (if (= i len)
          str
          (begin
            (string-set! str i (%range-raw-ref r i))
            (loop (+ i 1)))))))

(define (vector->range vec)
  (if (not (vector? vec))
      (error "vector->range: expected a vector" vec))
  (%range-vector->raw (vector-copy vec)))

(define (range->generator r)
  (%range-check-range "range->generator" r)
  (let ((len (range-length r))
        (idx-cell (cons 0 '())))
    (lambda ()
      (let ((i (car idx-cell)))
        (if (= i len)
            (eof-object)
            (begin
              (set-car! idx-cell (+ i 1))
              (%range-raw-ref r i)))))))
