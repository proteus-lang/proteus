;;; =======================================================================
;;; Proteus Shared Static Data Serialization & Runtime Stub Catalog (SSOT)
;;; Conforms to DSN-33-13 §5.5 & Issue #1273 (Backend Phase B1)
;;; Shared across x86-64, AArch64, Portable C, and Wasm32 backends.
;;;
;;; Note: c99-flatten-data-chunks intentionally remains in export_abi.scm
;;; to preserve test_wasm_pipeline_parity_e2e.sh invariants.
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - No internal defines, no lexical set!, binary +/*, no first-class car/cdr
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 1. Stdlib Numeric Runtime & Slow-Path Trampoline Stub Catalog (SSOT)
;; -----------------------------------------------------------------------

(define *backend-stdlib-num-fns*
  '("proteus_fn_num_plus"
    "proteus_fn_num_"
    "proteus_fn_num_star"
    "proteus_fn_num_slash"
    "proteus_fn_num_eq"
    "proteus_fn_num_lt"
    "proteus_fn_num_lt_eq"
    "proteus_fn_num_gt"
    "proteus_fn_num_gt_eq"
    "proteus_fn_num_quotient"
    "proteus_fn_num_modulo"
    "proteus_fn_num_bitwise_and"
    "proteus_fn_num_bitwise_ior"
    "proteus_fn_num_bitwise_xor"
    "proteus_fn_num_arithmetic_shift"))

(define *backend-stdlib-num-pred-fns*
  '("proteus_fn_num_eq"
    "proteus_fn_num_lt"
    "proteus_fn_num_lt_eq"
    "proteus_fn_num_gt"
    "proteus_fn_num_gt_eq"))

(define (backend-num-pred-fn? name)
  (if (member name *backend-stdlib-num-pred-fns*) #t #f))

(define (backend-slow-stub-name name suffix)
  (string-append "__proteus_slow_" name "_" suffix))

(define *backend-slow-stub-names*
  (cons "__proteus_slow_neg"
        (let loop ((fns *backend-stdlib-num-fns*) (acc '()))
          (if (null? fns)
              (reverse acc)
              (let ((nm (car fns)))
                (loop (cdr fns)
                      (cons (backend-slow-stub-name nm "a16")
                            (cons (backend-slow-stub-name nm "a8")
                                  acc))))))))

;; -----------------------------------------------------------------------
;; 2. Static Data Partitioning & Raw-Byte String Helpers
;; -----------------------------------------------------------------------

(define (backend-c99-fp-label? lbl-str)
  (and (string? lbl-str)
       (>= (string-length lbl-str) 9)
       (string=? (substring lbl-str 0 9) ".L_c99_fp")))

(define (backend-c99-ro-label? lbl-str)
  (and (string? lbl-str)
       (>= (string-length lbl-str) 9)
       (or (string=? (substring lbl-str 0 9) ".L_c99_fp")
           (string=? (substring lbl-str 0 9) ".L_c99_ro"))))

(define (backend-partition-tls-data-entries data-entries)
  (let loop ((es data-entries) (tdata '()) (tbss '()))
    (if (null? es)
        (list (reverse tdata) (reverse tbss))
        (let ((de (car es)))
          (cond
            ((and (pair? de) (eq? (car de) 'tdata))
             (loop (cdr es) (cons de tdata) tbss))
            ((and (pair? de) (eq? (car de) 'tbss))
             (loop (cdr es) tdata (cons de tbss)))
            (else
             (loop (cdr es) tdata tbss)))))))

(define (backend-data-chunks-have-reloc? chunks)
  (let loop ((cs chunks))
    (cond
      ((null? cs) #f)
      ((and (pair? (car cs)) (eq? (caar cs) 'reloc)) #t)
      (else (loop (cdr cs))))))

(define (backend-partition-data-entries data-entries label->str)
  (let loop ((es data-entries) (ro '()) (rw '()) (bss '()))
    (if (null? es)
        (list (reverse ro) (reverse rw) (reverse bss))
        (let ((de (car es)))
          (cond
            ((and (pair? de) (eq? (car de) 'bytes))
             (if (and (backend-c99-ro-label? (label->str (cadr de)))
                      (not (backend-data-chunks-have-reloc? (cdddr de))))
                 (loop (cdr es) (cons de ro) rw bss)
                 (loop (cdr es) ro (cons de rw) bss)))
            ((and (pair? de) (eq? (car de) 'bss))
             (loop (cdr es) ro rw (cons de bss)))
            (else
             (loop (cdr es) ro rw bss)))))))

(define (backend-string-needs-raw-bytes? s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((c (char->integer (string-ref s i))))
            (if (or (< c 32) (>= c 127))
                #t
                (loop (+ i 1))))))))

(define (backend-string->cstr-bytes s)
  (let loop ((i (- (string-length s) 1)) (bs '(0)))
    (if (< i 0)
        bs
        (loop (- i 1) (cons (modulo (char->integer (string-ref s i)) 256) bs)))))

;; -----------------------------------------------------------------------
;; 3. Parameterized GAS Data Chunk Emitter (CWE-20 Bounded & Masked)
;; -----------------------------------------------------------------------

(define (backend-emit-gas-byte-group emit-fn bs)
  (if (pair? bs)
      (let loop ((xs (cdr bs))
                 (s (string-append "    .byte " (number->string (modulo (car bs) 256)))))
        (if (null? xs)
            (emit-fn s)
            (loop (cdr xs)
                  (string-append s ", " (number->string (modulo (car xs) 256))))))))

(define (backend-emit-gas-data-chunks emit-fn word-dir label->str chunks)
  (let loop ((cs chunks) (pending '()))
    (cond
      ((null? cs)
       (if (pair? pending) (backend-emit-gas-byte-group emit-fn (reverse pending))))
      ((integer? (car cs))
       (let ((next (cons (modulo (car cs) 256) pending)))
         (if (>= (length next) 16)
             (begin
               (backend-emit-gas-byte-group emit-fn (reverse next))
               (loop (cdr cs) '()))
             (loop (cdr cs) next))))
      (else
       (if (pair? pending) (backend-emit-gas-byte-group emit-fn (reverse pending)))
       (let ((c (car cs)))
         (cond
           ((and (pair? c) (eq? (car c) 'zero))
            (if (> (cadr c) 0)
                (emit-fn (string-append "    .zero " (number->string (cadr c))))))
           ((and (pair? c) (or (eq? (car c) 'reloc) (eq? (car c) 'addr)))
            (let ((t-str (label->str (cadr c)))
                  (off (if (pair? (cddr c)) (caddr c) 0)))
              (emit-fn (cond
                         ((= off 0) (string-append word-dir t-str))
                         ((> off 0) (string-append word-dir t-str " + " (number->string off)))
                         (else (string-append word-dir t-str " - " (number->string (- 0 off))))))))
           ((and (pair? c) (eq? (car c) 'sym))
            (emit-fn (string-append word-dir (label->str (cadr c)))))
           ((and (pair? c) (eq? (car c) 'str))
            (emit-fn (string-append "    .asciz \"" (escape-gas-string (cadr c)) "\"")))))
       (loop (cdr cs) '())))))
