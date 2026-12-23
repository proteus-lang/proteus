;;; =======================================================================
;;; Proteus Standard Library: Compound Objects (SRFI 222)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Core Record Type & Internal Helpers

(define-record-type <compound>
  (%make-compound vec)
  compound?
  (vec %compound-vec))

(define (%compound-list->vector xs)
  (let* ((len (length xs))
         (vec (make-vector len)))
    (let loop ((i 0) (rest xs))
      (if (null? rest)
          vec
          (begin
            (vector-set! vec i (car rest))
            (loop (+ i 1) (cdr rest)))))))

(define (%compound-vector->list vec)
  (let loop ((i (- (vector-length vec) 1)) (acc '()))
    (if (< i 0)
        acc
        (loop (- i 1) (cons (vector-ref vec i) acc)))))

;; §2 Constructors & Basic Accessors

(define (make-compound . objs)
  (let loop ((xs objs) (rev '()))
    (if (null? xs)
        (%make-compound (%compound-list->vector (reverse rev)))
        (let ((x (car xs)))
          (if (compound? x)
              (let* ((vec (%compound-vec x))
                     (len (vector-length vec)))
                (let inner ((i 0) (acc rev))
                  (if (= i len)
                      (loop (cdr xs) acc)
                      (inner (+ i 1) (cons (vector-ref vec i) acc)))))
              (loop (cdr xs) (cons x rev)))))))

(define (compound-subobjects obj)
  (if (compound? obj)
      (%compound-vector->list (%compound-vec obj))
      (list obj)))

(define (compound-length obj)
  (if (compound? obj)
      (vector-length (%compound-vec obj))
      1))

(define (compound-ref obj k)
  (if (not (and (exact-integer? k) (>= k 0)))
      (error "compound-ref: expected a non-negative exact integer" k))
  (if (compound? obj)
      (let ((vec (%compound-vec obj)))
        (if (>= k (vector-length vec))
            (error "compound-ref: index out of bounds" k (vector-length vec)))
        (vector-ref vec k))
      (if (= k 0)
          obj
          (error "compound-ref: index out of bounds" k 1))))

;; §3 Mapping, Filtering & Predicates

(define (compound-map proc obj)
  (apply make-compound (map proc (compound-subobjects obj))))

(define (compound-map->list proc obj)
  (map proc (compound-subobjects obj)))

(define (compound-filter pred obj)
  (let loop ((xs (compound-subobjects obj)) (acc '()))
    (if (null? xs)
        (apply make-compound (reverse acc))
        (let ((x (car xs)))
          (loop (cdr xs) (if (pred x) (cons x acc) acc))))))

(define (compound-predicate pred)
  (lambda (obj)
    (if (pred obj)
        #t
        (if (compound? obj)
            (let* ((vec (%compound-vec obj))
                   (len (vector-length vec)))
              (let loop ((i 0))
                (if (= i len)
                    #f
                    (if (pred (vector-ref vec i))
                        #t
                        (loop (+ i 1))))))
            #f))))

(define (compound-access pred accessor default)
  (lambda (obj)
    (if (compound? obj)
        (let* ((vec (%compound-vec obj))
               (len (vector-length vec)))
          (let loop ((i 0))
            (if (= i len)
                default
                (let ((sub (vector-ref vec i)))
                  (if (pred sub)
                      (accessor sub)
                      (loop (+ i 1)))))))
        (if (pred obj)
            (accessor obj)
            default))))
