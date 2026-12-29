;;; =======================================================================
;;; Proteus Compiler Pass 131: GC Safepoint & Stackmap Bitmaps
;;; =======================================================================

(define *lir-safepoints* (cons '() '()))
(define *safepoint-counter* (cons 0 '()))

(define (reset-safepoints!)
  (set-car! *lir-safepoints* '())
  (set-car! *safepoint-counter* 0))

(define (new-safepoint-label!)
  (let* ((cnt (+ (car *safepoint-counter*) 1))
         (lbl-str (string-append "__safepoint_" (number->string cnt))))
    (set-car! *safepoint-counter* cnt)
    lbl-str))

(define (record-safepoint! lbl frame-size bitmap)
  (set-car! *lir-safepoints*
            (cons (list lbl frame-size bitmap) (car *lir-safepoints*))))

(define (power-of-2 k)
  (let loop ((i 0) (acc 1))
    (if (< i k)
        (loop (+ i 1) (* acc 2))
        acc)))


(define (lir-safepoint-expr-mty expr env)
  (let ((rvars (get-raw-vars env))
        (vtypes (get-var-types env)))
    (cond
      ((and (pair? expr)
            (eq? (car expr) '%reg)
            (= (length expr) 3)
            (lir-canonical-machine-type? (cadr expr)))
       (cadr expr))
      ((and (symbol? expr) (assq expr vtypes))
       (let* ((vt (assq expr vtypes))
              (mty (cdr vt)))
         (if (lir-canonical-machine-type? mty)
             (if (and (eq? mty 'scheme-val) (memq expr rvars))
                 'raw-bits
                 mty)
             (if (raw-expr? expr rvars) 'i64 'scheme-val))))
      ((raw-expr? expr rvars) 'i64)
      (else 'scheme-val))))

(define (lir-safepoint-slot-mty slot-offset var env)
  (let* ((stypes (get-slot-types env))
         (vtypes (get-var-types env))
         (rvars (get-raw-vars env))
         (s-entry (assv slot-offset stypes))
         (v-entry (if var (assq var vtypes) #f)))
    (cond
      ((and var (memq var rvars)) 'raw-bits)
      ((and s-entry (lir-canonical-machine-type? (cdr s-entry)))
       (cdr s-entry))
      ((and v-entry (lir-canonical-machine-type? (cdr v-entry)))
       (cdr v-entry))
      (var 'scheme-val)
      (else #f))))

(define (compute-stackmap-bitmap frame-shift aligned-si args env)
  (let ((slot-count (quotient frame-shift 8)))
    (let loop ((k 0) (bitmap 0))
      (if (or (>= k slot-count) (>= k 60))
          bitmap
          (let* ((slot-offset (- (* k 8) frame-shift))
                 (slot-mty
                  (let ((arg-res
                         (let check-arg ((cur-args args) (i 0))
                           (if (null? cur-args)
                               #f
                               (let ((arg-si (- aligned-si (* i 8))))
                                 (if (= slot-offset arg-si)
                                     (lir-safepoint-expr-mty (car cur-args) env)
                                     (check-arg (cdr cur-args) (+ i 1))))))))
                    (if arg-res
                        arg-res
                        (let ((var-match
                               (let check-var ((e env))
                                 (if (null? e)
                                     #f
                                     (let ((entry (car e)))
                                       (if (and (pair? entry)
                                                (not (memq (car entry) '(%num-params %raw-vars %slot-types %var-types %stack-vars %ubits))))
                                           (let ((v (car entry))
                                                 (info (cdr entry)))
                                             (if (or (and (number? info) (= info slot-offset))
                                                     (and (pair? info) (memq (car info) '(param self)) (= (cdr info) slot-offset)))
                                                 v
                                                 (check-var (cdr e))))
                                           (check-var (cdr e))))))))
                          (lir-safepoint-slot-mty slot-offset var-match env)))))
                 (is-ptr (and slot-mty (lir-mty-gc-traced? slot-mty))))
            (loop (+ k 1)
                  (if is-ptr (+ bitmap (power-of-2 k)) bitmap)))))))

