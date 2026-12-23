;;; =======================================================================
;;; Proteus Standard Library: Composing Comparators (SRFI 228)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Identity & Zero Comparators

(define comparator-one
  (make-comparator
   (lambda (_x) #t)
   (lambda (_a _b) #t)
   (lambda (_a _b) #f)
   (lambda (_x) 0)))

(define comparator-zero
  (make-comparator
   (lambda (_x) #f)
   (lambda (a b) (error "comparator-zero: cannot compare" a b))
   (lambda (a b) (error "comparator-zero: cannot order" a b))
   (lambda (x) (error "comparator-zero: cannot hash" x))))

;; §2 Internal Validation & Combination Helpers

(define (%cmp228-check-all who cmps)
  (let loop ((xs cmps))
    (if (not (null? xs))
        (begin
          (if (not (comparator? (car xs)))
              (error (string-append who ": expected a comparator") (car xs)))
          (loop (cdr xs))))))

(define (%cmp228-all-ordered? cmps)
  (let loop ((xs cmps))
    (if (null? xs)
        #t
        (if (comparator-ordered? (car xs))
            (loop (cdr xs))
            #f))))

(define (%cmp228-all-hashable? cmps)
  (let loop ((xs cmps))
    (if (null? xs)
        #t
        (if (comparator-hashable? (car xs))
            (loop (cdr xs))
            #f))))

(define (%cmp228-sum-find cmps x)
  (let loop ((xs cmps) (i 0))
    (if (null? xs)
        #f
        (let ((c (car xs)))
          (if (comparator-test-type c x)
              (cons i c)
              (loop (cdr xs) (+ i 1)))))))

;; §3 Wrapper, Product & Sum Comparators

(define (make-wrapper-comparator type-test unwrap contents-comparator)
  (if (not (procedure? type-test))
      (error "make-wrapper-comparator: expected procedure for type-test" type-test))
  (if (not (procedure? unwrap))
      (error "make-wrapper-comparator: expected procedure for unwrap" unwrap))
  (if (not (comparator? contents-comparator))
      (error "make-wrapper-comparator: expected comparator" contents-comparator))
  (make-comparator
   (lambda (x)
     (and (type-test x)
          (comparator-test-type contents-comparator (unwrap x))))
   (lambda (a b)
     (=? contents-comparator (unwrap a) (unwrap b)))
   (if (comparator-ordered? contents-comparator)
       (lambda (a b)
         (<? contents-comparator (unwrap a) (unwrap b)))
       #f)
   (if (comparator-hashable? contents-comparator)
       (lambda (x)
         (comparator-hash contents-comparator (unwrap x)))
       #f)))

(define (make-product-comparator . comparators)
  (if (null? comparators)
      comparator-one
      (begin
        (%cmp228-check-all "make-product-comparator" comparators)
        (let ((ordered? (%cmp228-all-ordered? comparators))
              (hashable? (%cmp228-all-hashable? comparators)))
          (make-comparator
           (lambda (x)
             (let loop ((xs comparators))
               (if (null? xs)
                   #t
                   (if (comparator-test-type (car xs) x)
                       (loop (cdr xs))
                       #f))))
           (lambda (a b)
             (let loop ((xs comparators))
               (if (null? xs)
                   #t
                   (if (=? (car xs) a b)
                       (loop (cdr xs))
                       #f))))
           (if ordered?
               (lambda (a b)
                 (let loop ((xs comparators))
                   (if (null? xs)
                       #f
                       (let ((c (car xs)))
                         (if (=? c a b)
                             (loop (cdr xs))
                             (<? c a b))))))
               #f)
           (if hashable?
               (lambda (x)
                 (let ((bound (hash-bound)))
                   (let loop ((xs comparators) (acc 0))
                     (if (null? xs)
                         acc
                         (loop (cdr xs)
                               (remainder (+ (* acc 31)
                                             (comparator-hash (car xs) x))
                                          bound))))))
               #f))))))

(define (make-sum-comparator . comparators)
  (if (null? comparators)
      comparator-zero
      (begin
        (%cmp228-check-all "make-sum-comparator" comparators)
        (let ((ordered? (%cmp228-all-ordered? comparators))
              (hashable? (%cmp228-all-hashable? comparators)))
          (make-comparator
           (lambda (x)
             (not (not (%cmp228-sum-find comparators x))))
           (lambda (a b)
             (let ((fa (%cmp228-sum-find comparators a))
                   (fb (%cmp228-sum-find comparators b)))
               (if (or (not fa) (not fb))
                   (error "sum-comparator: value does not match any variant" a b))
               (and (= (car fa) (car fb))
                    (=? (cdr fa) a b))))
           (if ordered?
               (lambda (a b)
                 (let ((fa (%cmp228-sum-find comparators a))
                       (fb (%cmp228-sum-find comparators b)))
                   (if (or (not fa) (not fb))
                       (error "sum-comparator: value does not match any variant" a b))
                   (or (< (car fa) (car fb))
                       (and (= (car fa) (car fb))
                            (<? (cdr fa) a b)))))
               #f)
           (if hashable?
               (lambda (x)
                 (let ((fx (%cmp228-sum-find comparators x)))
                   (if (not fx)
                       (error "sum-comparator: value does not match any variant" x))
                   (remainder (+ (* (car fx) 31)
                                 (comparator-hash (cdr fx) x))
                              (hash-bound))))
               #f))))))
