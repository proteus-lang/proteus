;;; =======================================================================
;;; Proteus Language Workbench: (proteus workbench frame) Implementation
;;; Static Guest Frame Slots & Dual Source Span Tracking
;;; Conforms to DSN-33-22 §2 / §5, DSN-33-25 §2.2 & Issue #1134
;;; =======================================================================

;; Frame descriptor: #(%wb-frame count names)
(define (wb-frame-empty)
  (vector '%wb-frame 0 '()))

(define (wb-frame-slot-count fr)
  (vector-ref fr 1))

(define (wb-frame-slot-names fr)
  (vector-ref fr 2))

(define (wb-frame-lookup-slot fr name)
  (let loop ((xs (vector-ref fr 2)) (i 0))
    (cond
      ((null? xs) #f)
      ((eq? (car xs) name) i)
      (else (loop (cdr xs) (+ i 1))))))

(define (wb-frame-alloc-slot! fr name)
  (let ((hit (wb-frame-lookup-slot fr name)))
    (if hit
        hit
        (let ((idx (vector-ref fr 1)))
          (vector-set! fr 1 (+ idx 1))
          (vector-set! fr 2 (append (vector-ref fr 2) (list name)))
          idx))))

(define (wb-frame-emit-ref frame-sym idx)
  (list 'vector-ref frame-sym idx))

(define (wb-frame-emit-set! frame-sym idx val-expr)
  (list 'vector-set! frame-sym idx val-expr))

;; Dual Source Span: #(%wb-dual-span guest-file guest-line guest-col interp-file interp-line interp-col)
(define (wb-make-dual-span gfile gline gcol ifile iline icol)
  (vector '%wb-dual-span
          (if (string? gfile) gfile "<guest>")
          (if (integer? gline) gline 1)
          (if (integer? gcol) gcol 1)
          (if (string? ifile) ifile "<interpreter>")
          (if (integer? iline) iline 1)
          (if (integer? icol) icol 1)))

(define (wb-dual-span? x)
  (and (vector? x)
       (= (vector-length x) 7)
       (eq? (vector-ref x 0) '%wb-dual-span)))

(define (wb-dual-span-guest-file s)  (vector-ref s 1))
(define (wb-dual-span-guest-line s)  (vector-ref s 2))
(define (wb-dual-span-guest-col s)   (vector-ref s 3))
(define (wb-dual-span-interp-file s) (vector-ref s 4))
(define (wb-dual-span-interp-line s) (vector-ref s 5))
(define (wb-dual-span-interp-col s)  (vector-ref s 6))
