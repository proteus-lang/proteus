;;; =======================================================================
;;; Proteus Standard Library: R6RS / R7RS-large (scheme bytevector)
;;; Endianness-aware multi-byte integer codecs & list conversions (#1118)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Endianness Syntax & Native Endianness
;; -----------------------------------------------------------------------

(define-syntax endianness
  (syntax-rules (big little)
    ((endianness big) 'big)
    ((endianness little) 'little)))

(define (native-endianness)
  (cond-expand
    (big-endian 'big)
    (else 'little)))

;; -----------------------------------------------------------------------
;; §2. Bounds Validation & Core Arbitrary-Width Integer Codecs
;; -----------------------------------------------------------------------

(define (%r6rs-bv-check-endianness! who endn)
  (if (not (or (eq? endn 'big) (eq? endn 'little)))
      (error (string-append who ": expected 'big or 'little endianness") endn)))

(define (%r6rs-bv-check-span! who bv idx width)
  (if (not (bytevector? bv))
      (error (string-append who ": expected bytevector") bv))
  (if (or (not (integer? idx)) (not (integer? width))
          (< idx 0) (<= width 0)
          (> (+ idx width) (bytevector-length bv)))
      (error (string-append who ": index/size out of range")
             (list idx width (bytevector-length bv)))))

(define (%r6rs-bv-pow256 size)
  (let loop ((i 0) (acc 1))
    (if (>= i size) acc (loop (+ i 1) (* acc 256)))))

(define (bytevector-uint-ref bv idx endn size)
  (%r6rs-bv-check-endianness! "bytevector-uint-ref" endn)
  (%r6rs-bv-check-span! "bytevector-uint-ref" bv idx size)
  (if (eq? endn 'big)
      (let loop ((k 0) (acc 0))
        (if (>= k size)
            acc
            (loop (+ k 1) (+ (* acc 256) (bytevector-u8-ref bv (+ idx k))))))
      (let loop ((k (- size 1)) (acc 0))
        (if (< k 0)
            acc
            (loop (- k 1) (+ (* acc 256) (bytevector-u8-ref bv (+ idx k))))))))

(define (bytevector-sint-ref bv idx endn size)
  (let* ((u (bytevector-uint-ref bv idx endn size))
         (msb-off (if (eq? endn 'big) idx (+ idx (- size 1))))
         (msb (bytevector-u8-ref bv msb-off)))
    (if (< msb 128)
        u
        (- u (%r6rs-bv-pow256 size)))))

(define (%r6rs-bv-write-uint! who bv idx val endn size)
  (let loop ((k 0) (v val))
    (if (< k size)
        (let ((byte (modulo v 256))
              (pos (if (eq? endn 'little) (+ idx k) (+ idx (- (- size 1) k)))))
          (bytevector-u8-set! bv pos byte)
          (loop (+ k 1) (quotient v 256)))
        (if (not (= v 0))
            (error (string-append who ": integer out of range for size") (list val size))))))

(define (bytevector-uint-set! bv idx val endn size)
  (%r6rs-bv-check-endianness! "bytevector-uint-set!" endn)
  (%r6rs-bv-check-span! "bytevector-uint-set!" bv idx size)
  (if (or (not (integer? val)) (< val 0))
      (error "bytevector-uint-set!: expected non-negative integer" val))
  (let ((limit (%r6rs-bv-pow256 size)))
    (if (>= val limit)
        (error "bytevector-uint-set!: integer exceeds width" (list val size)))
    (%r6rs-bv-write-uint! "bytevector-uint-set!" bv idx val endn size)))

(define (bytevector-sint-set! bv idx val endn size)
  (%r6rs-bv-check-endianness! "bytevector-sint-set!" endn)
  (%r6rs-bv-check-span! "bytevector-sint-set!" bv idx size)
  (if (not (integer? val))
      (error "bytevector-sint-set!: expected exact integer" val))
  (let* ((limit (%r6rs-bv-pow256 size))
         (half (quotient limit 2)))
    (if (or (< val (- 0 half)) (>= val half))
        (error "bytevector-sint-set!: signed integer out of range" (list val size)))
    (%r6rs-bv-write-uint! "bytevector-sint-set!" bv idx
                          (if (< val 0) (+ val limit) val)
                          endn size)))

;; -----------------------------------------------------------------------
;; §3. Fixed-Width Endianness Accessors (8 / 16 / 32 / 64-bit)
;; -----------------------------------------------------------------------

(define (bytevector-s8-ref bv idx)
  (bytevector-sint-ref bv idx 'big 1))

(define (bytevector-s8-set! bv idx val)
  (bytevector-sint-set! bv idx val 'big 1))

(define (bytevector-u16-ref bv idx endn)
  (bytevector-uint-ref bv idx endn 2))

(define (bytevector-s16-ref bv idx endn)
  (bytevector-sint-ref bv idx endn 2))

(define (bytevector-u16-set! bv idx val endn)
  (bytevector-uint-set! bv idx val endn 2))

(define (bytevector-s16-set! bv idx val endn)
  (bytevector-sint-set! bv idx val endn 2))

(define (bytevector-u16-native-ref bv idx)
  (bytevector-uint-ref bv idx (native-endianness) 2))

(define (bytevector-s16-native-ref bv idx)
  (bytevector-sint-ref bv idx (native-endianness) 2))

(define (bytevector-u16-native-set! bv idx val)
  (bytevector-uint-set! bv idx val (native-endianness) 2))

(define (bytevector-s16-native-set! bv idx val)
  (bytevector-sint-set! bv idx val (native-endianness) 2))

(define (bytevector-u32-ref bv idx endn)
  (bytevector-uint-ref bv idx endn 4))

(define (bytevector-s32-ref bv idx endn)
  (bytevector-sint-ref bv idx endn 4))

(define (bytevector-u32-set! bv idx val endn)
  (bytevector-uint-set! bv idx val endn 4))

(define (bytevector-s32-set! bv idx val endn)
  (bytevector-sint-set! bv idx val endn 4))

(define (bytevector-u32-native-ref bv idx)
  (bytevector-uint-ref bv idx (native-endianness) 4))

(define (bytevector-s32-native-ref bv idx)
  (bytevector-sint-ref bv idx (native-endianness) 4))

(define (bytevector-u32-native-set! bv idx val)
  (bytevector-uint-set! bv idx val (native-endianness) 4))

(define (bytevector-s32-native-set! bv idx val)
  (bytevector-sint-set! bv idx val (native-endianness) 4))

(define (bytevector-u64-ref bv idx endn)
  (bytevector-uint-ref bv idx endn 8))

(define (bytevector-s64-ref bv idx endn)
  (bytevector-sint-ref bv idx endn 8))

(define (bytevector-u64-set! bv idx val endn)
  (bytevector-uint-set! bv idx val endn 8))

(define (bytevector-s64-set! bv idx val endn)
  (bytevector-sint-set! bv idx val endn 8))

(define (bytevector-u64-native-ref bv idx)
  (bytevector-uint-ref bv idx (native-endianness) 8))

(define (bytevector-s64-native-ref bv idx)
  (bytevector-sint-ref bv idx (native-endianness) 8))

(define (bytevector-u64-native-set! bv idx val)
  (bytevector-uint-set! bv idx val (native-endianness) 8))

(define (bytevector-s64-native-set! bv idx val)
  (bytevector-sint-set! bv idx val (native-endianness) 8))

;; -----------------------------------------------------------------------
;; §4. List Conversions & Fill
;; -----------------------------------------------------------------------

(define (bytevector->u8-list bv)
  (if (not (bytevector? bv))
      (error "bytevector->u8-list: expected bytevector" bv))
  (let loop ((i (- (bytevector-length bv) 1)) (acc '()))
    (if (< i 0)
        acc
        (loop (- i 1) (cons (bytevector-u8-ref bv i) acc)))))

(define (u8-list->bytevector lst)
  (if (not (list? lst))
      (error "u8-list->bytevector: expected proper list" lst))
  (let* ((len (length lst))
         (out (make-bytevector len 0)))
    (let loop ((xs lst) (i 0))
      (if (null? xs)
          out
          (let ((b (car xs)))
            (if (or (not (integer? b)) (< b 0) (> b 255))
                (error "u8-list->bytevector: byte out of range (0..255)" b))
            (bytevector-u8-set! out i b)
            (loop (cdr xs) (+ i 1)))))))

(define (bytevector-fill! bv fill)
  (if (not (bytevector? bv))
      (error "bytevector-fill!: expected bytevector" bv))
  (let ((u (cond
             ((and (integer? fill) (>= fill 0) (<= fill 255)) fill)
             ((and (integer? fill) (>= fill -128) (< fill 0)) (+ fill 256))
             (else (error "bytevector-fill!: fill out of range (-128..255)" fill))))
        (len (bytevector-length bv)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i u)
            (loop (+ i 1)))
          bv))))
