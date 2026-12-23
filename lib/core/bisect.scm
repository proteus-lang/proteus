;;; =======================================================================
;;; Proteus Standard Library: Generalized Binary Search (SRFI 223)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Validation Helpers

(define (%bisect-check-args who a less-than lo hi)
  (if (not (procedure? a))
      (error (string-append who ": expected a procedure for accessor") a))
  (if (not (procedure? less-than))
      (error (string-append who ": expected a procedure for comparator") less-than))
  (if (not (and (exact-integer? lo) (exact-integer? hi)))
      (error (string-append who ": expected exact integer bounds") lo hi))
  (if (> lo hi)
      (error (string-append who ": lower bound exceeds upper bound") lo hi)))

(define (%bisect-parse-vec-bounds who vec rest)
  (if (not (vector? vec))
      (error (string-append who ": expected a vector") vec))
  (let* ((vlen (vector-length vec))
         (lo (if (null? rest) 0 (car rest)))
         (rest2 (if (null? rest) '() (cdr rest)))
         (hi (if (null? rest2) vlen (car rest2))))
    (if (not (and (exact-integer? lo) (exact-integer? hi)))
        (error (string-append who ": expected exact integer bounds") lo hi))
    (if (or (< lo 0) (> lo hi) (> hi vlen))
        (error (string-append who ": bounds out of range") lo hi vlen))
    (cons lo hi)))

;; §2 Generalized Binary Search Procedures

(define (bisect-left a value less-than lo hi)
  (%bisect-check-args "bisect-left" a less-than lo hi)
  (let loop ((l lo) (h hi))
    (if (= l h)
        l
        (let ((mid (+ l (quotient (- h l) 2))))
          (if (less-than (a mid) value)
              (loop (+ mid 1) h)
              (loop l mid))))))

(define (bisect-right a value less-than lo hi)
  (%bisect-check-args "bisect-right" a less-than lo hi)
  (let loop ((l lo) (h hi))
    (if (= l h)
        l
        (let ((mid (+ l (quotient (- h l) 2))))
          (if (less-than value (a mid))
              (loop l mid)
              (loop (+ mid 1) h))))))

;; §3 Vector Specializations

(define (vector-bisect-left vec value less-than . rest)
  (let ((bounds (%bisect-parse-vec-bounds "vector-bisect-left" vec rest)))
    (bisect-left (lambda (i) (vector-ref vec i))
                 value
                 less-than
                 (car bounds)
                 (cdr bounds))))

(define (vector-bisect-right vec value less-than . rest)
  (let ((bounds (%bisect-parse-vec-bounds "vector-bisect-right" vec rest)))
    (bisect-right (lambda (i) (vector-ref vec i))
                  value
                  less-than
                  (car bounds)
                  (cdr bounds))))
