;;; =======================================================================
;;; Proteus Compiler Pass 154a: Built-in Pure-Scheme AArch64 Assembler
;;; Conforms to DSN-33-13, DSN-33-31 & Issue #1143
;;;
;;; Encodes ARMv8.1-A (AAPCS64) fixed-width 32-bit instructions directly
;;; into bytevectors without GNU binutils (aarch64-linux-gnu-as / ld).
;;; Supports:
;;; - All 65 mnemonics and 13 directives emitted by 150_backend_aarch64.scm
;;; - Numeric local labels (1:, 1b, 1f)
;;; - Logical bitmask immediates (32-bit & 64-bit, incl. #~N and #0x..)
;;; - Pseudo-loads: ldr Rd, =imm64 (movz/movn+movk) & ldr Rd, =sym (.rodata pool)
;;; - Standalone ET_EXEC resolution (assemble-aarch64-lines)
;;; - Relocatable ET_REL output with R_AARCH64_* (assemble-aarch64-relocatable)
;;; - CWE-190/681/125/400 range, alignment & size guards (fail-closed)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Portable 62-bit-Fixnum-Safe Bit & Encoding Helpers
;;; -----------------------------------------------------------------------

(define *arm64-max-section-size* 67108864) ; 64MB (CWE-400)
(define *arm64-max-align* 65536)           ; 2^16 (CWE-400)

(define *arm64-pow2-vec*
  (vector
   1 2 4 8 16 32 64 128
   256 512 1024 2048 4096 8192 16384 32768
   65536 131072 262144 524288 1048576 2097152 4194967296
   8388608 16777216 33554432 67108864 134217728 268435456 536870912
   1073741824 2147483648 4294967296))

;; Fix index 22 (was typo 2^32 instead of 2^22 = 4194304) via exact table:
(vector-set! *arm64-pow2-vec* 22 4194304)

(define (arm64-pow2 n)
  (cond
    ((and (>= n 0) (<= n 32)) (vector-ref *arm64-pow2-vec* n))
    ((and (> n 32) (<= n 64))
     (let ((half (quotient n 2)))
       (* (arm64-pow2 half) (arm64-pow2 (- n half)))))
    (else 0)))

(define (arm64-u32 v)
  (modulo v 4294967296))

(define (arm64-u64 v)
  (if (>= v 0)
      (modulo v 18446744073709551616)
      (let* ((p (- 0 (+ v 1)))
             (lo (modulo p 4294967296))
             (hi (modulo (quotient p 4294967296) 4294967296)))
        (+ (- 4294967295 lo) (* (- 4294967295 hi) 4294967296)))))

(define (arm64-shl v n)
  (* v (arm64-pow2 n)))

(define (arm64-shr v n)
  (quotient v (arm64-pow2 n)))

(define (arm64-bits v lo width)
  (modulo (quotient v (arm64-pow2 lo)) (arm64-pow2 width)))

(define (arm64-u32->bytes w)
  (let ((u (arm64-u32 w)))
    (list (modulo u 256)
          (modulo (quotient u 256) 256)
          (modulo (quotient u 65536) 256)
          (modulo (quotient u 16777216) 256))))

(define (arm64-s64->bytes v)
  (let* ((bv (make-bytevector 8 0)))
    (elf64-set-s64-le! bv 0 v)
    (list (bytevector-u8-ref bv 0) (bytevector-u8-ref bv 1)
          (bytevector-u8-ref bv 2) (bytevector-u8-ref bv 3)
          (bytevector-u8-ref bv 4) (bytevector-u8-ref bv 5)
          (bytevector-u8-ref bv 6) (bytevector-u8-ref bv 7))))

(define (arm64-u16->bytes v)
  (let ((u (modulo v 65536)))
    (list (modulo u 256) (modulo (quotient u 256) 256))))

(define (arm64-u32-le->bytes v)
  (arm64-u32->bytes v))

(define *arm64-asm-error-handler* (vector #f))

(define (with-arm64-asm-error-handler handler thunk)
  (let ((saved (vector-ref *arm64-asm-error-handler* 0)))
    (vector-set! *arm64-asm-error-handler* 0 handler)
    (let ((res (thunk)))
      (vector-set! *arm64-asm-error-handler* 0 saved)
      res)))

(define (arm64-asm-error msg detail)
  (let ((h (vector-ref *arm64-asm-error-handler* 0)))
    (if h
        (h msg detail)
        (error msg detail))))

(define (arm64-check-signed-range! val lo hi ctx)
  (if (or (not (integer? val)) (< val lo) (> val hi))
      (arm64-asm-error "AArch64 assembler: immediate/displacement out of range (CWE-190/681)" (list ctx val))))

(define (arm64-check-unsigned-range! val hi ctx)
  (if (or (not (integer? val)) (< val 0) (> val hi))
      (arm64-asm-error "AArch64 assembler: unsigned immediate out of range (CWE-190/681)" (list ctx val))))

;;; -----------------------------------------------------------------------
;;; 2. Register, Condition Code & Immediate Parsing
;;; -----------------------------------------------------------------------

(define (arm64-trim s)
  (let ((n (string-length s)))
    (let l1 ((i 0))
      (if (and (< i n)
               (let ((c (string-ref s i)))
                 (or (char=? c #\space) (char=? c #\tab) (char=? c (integer->char 13)))))
          (l1 (+ i 1))
          (let l2 ((j n))
            (if (and (> j i)
                     (let ((c (string-ref s (- j 1))))
                       (or (char=? c #\space) (char=? c #\tab) (char=? c (integer->char 13)))))
                (l2 (- j 1))
                (substring s i j)))))))

(define (arm64-downcase s)
  (let ((n (string-length s)))
    (let loop ((i (- n 1)) (acc '()))
      (if (< i 0)
          (list->string acc)
          (let* ((c (string-ref s i))
                 (k (char->integer c)))
            (loop (- i 1)
                  (cons (if (and (>= k 65) (<= k 90)) (integer->char (+ k 32)) c)
                        acc)))))))

(define (arm64-strip-comment line)
  (let ((n (string-length line)))
    (let loop ((i 0) (in-str? #f) (esc? #f))
      (if (>= i n)
          line
          (let ((c (string-ref line i)))
            (cond
              (in-str?
               (cond
                 (esc? (loop (+ i 1) #t #f))
                 ((char=? c #\\) (loop (+ i 1) #t #t))
                 ((char=? c #\") (loop (+ i 1) #f #f))
                 (else (loop (+ i 1) #t #f))))
              ((char=? c #\") (loop (+ i 1) #t #f))
              ((char=? c #\;) (substring line 0 i))
              ((and (char=? c #\/) (< (+ i 1) n) (char=? (string-ref line (+ i 1)) #\/))
               (substring line 0 i))
              (else (loop (+ i 1) #f #f))))))))

(define (arm64-split-operands s)
  ;; Splits operand string on top-level commas (outside [...] and "...")
  (let ((n (string-length s)))
    (let loop ((i 0) (start 0) (brack 0) (in-str? #f) (esc? #f) (acc '()))
      (if (>= i n)
          (let ((part (arm64-trim (substring s start n))))
            (if (> (string-length part) 0)
                (reverse (cons part acc))
                (reverse acc)))
          (let ((c (string-ref s i)))
            (cond
              (in-str?
               (cond
                 (esc? (loop (+ i 1) start brack #t #f acc))
                 ((char=? c #\\) (loop (+ i 1) start brack #t #t acc))
                 ((char=? c #\") (loop (+ i 1) start brack #f #f acc))
                 (else (loop (+ i 1) start brack #t #f acc))))
              ((char=? c #\") (loop (+ i 1) start brack #t #f acc))
              ((char=? c #\[) (loop (+ i 1) start (+ brack 1) #f #f acc))
              ((char=? c #\]) (loop (+ i 1) start (if (> brack 0) (- brack 1) 0) #f #f acc))
              ((and (char=? c #\,) (= brack 0))
               (let ((part (arm64-trim (substring s start i))))
                 (loop (+ i 1) (+ i 1) 0 #f #f (cons part acc))))
              (else (loop (+ i 1) start brack #f #f acc))))))))

(define (arm64-split-first-ws s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (>= i n)
          (cons s "")
          (let ((c (string-ref s i)))
            (if (or (char=? c #\space) (char=? c #\tab))
                (cons (substring s 0 i) (arm64-trim (substring s (+ i 1) n)))
                (loop (+ i 1))))))))

(define (arm64-parse-int-str s)
  (let ((t (arm64-trim s)))
    (if (= (string-length t) 0)
        #f
        (cond
          ((char=? (string-ref t 0) #\~)
           (let ((inner (arm64-parse-int-str (substring t 1 (string-length t)))))
             (if inner (- 0 (+ inner 1)) #f)))
          ((char=? (string-ref t 0) #\-)
           (let ((inner (arm64-parse-int-str (substring t 1 (string-length t)))))
             (if inner (- 0 inner) #f)))
          ((char=? (string-ref t 0) #\+)
           (arm64-parse-int-str (substring t 1 (string-length t))))
          ((and (> (string-length t) 2)
                (char=? (string-ref t 0) #\0)
                (let ((c1 (string-ref t 1))) (or (char=? c1 #\x) (char=? c1 #\X))))
           (let ((len (string-length t)))
             (let loop ((i 2) (acc 0))
               (if (>= i len)
                   acc
                   (let* ((c (string-ref t i))
                          (k (char->integer c))
                          (d (cond
                               ((and (>= k 48) (<= k 57)) (- k 48))
                               ((and (>= k 65) (<= k 70)) (- k 55))
                               ((and (>= k 97) (<= k 102)) (- k 87))
                               (else -1))))
                     (if (< d 0) #f (loop (+ i 1) (+ (* acc 16) d))))))))
          (else
           (let ((len (string-length t)))
             (let loop ((i 0) (acc 0))
               (if (>= i len)
                   acc
                   (let ((k (char->integer (string-ref t i))))
                     (if (and (>= k 48) (<= k 57))
                         (loop (+ i 1) (+ (* acc 10) (- k 48)))
                         #f))))))))))

(define (arm64-parse-imm s)
  (let ((t (arm64-trim s)))
    (if (and (> (string-length t) 0) (char=? (string-ref t 0) #\#))
        (arm64-parse-int-str (substring t 1 (string-length t)))
        (arm64-parse-int-str t))))

;; Returns (list kind num sp?) where kind is 'x | 'w | 'd | 's, num is 0..31, sp? is boolean
(define (arm64-parse-reg s)
  (let* ((t (arm64-downcase (arm64-trim s)))
         (n (string-length t)))
    (cond
      ((string=? t "sp")  '(x 31 #t))
      ((string=? t "wsp") '(w 31 #t))
      ((string=? t "xzr") '(x 31 #f))
      ((string=? t "wzr") '(w 31 #f))
      ((string=? t "lr")  '(x 30 #f))
      ((string=? t "fp")  '(x 29 #f))
      ((and (>= n 2) (<= n 3))
       (let* ((c0 (string-ref t 0))
              (kind (cond ((char=? c0 #\x) 'x)
                          ((char=? c0 #\w) 'w)
                          ((char=? c0 #\d) 'd)
                          ((char=? c0 #\s) 's)
                          ((char=? c0 #\q) 'q)
                          (else #f)))
              (num (and kind (arm64-parse-int-str (substring t 1 n)))))
         (if (and kind (integer? num) (>= num 0) (<= num 31))
             (list kind num #f)
             #f)))
      (else #f))))

(define (arm64-reg-kind r) (car r))
(define (arm64-reg-num r)  (cadr r))
(define (arm64-reg-sp? r)  (caddr r))
(define (arm64-reg-sf r)   (if (eq? (car r) 'x) 1 0))

(define (arm64-cond-code s)
  (let ((c (arm64-downcase (arm64-trim s))))
    (cond
      ((string=? c "eq") 0)
      ((string=? c "ne") 1)
      ((or (string=? c "cs") (string=? c "hs")) 2)
      ((or (string=? c "cc") (string=? c "lo")) 3)
      ((string=? c "mi") 4)
      ((string=? c "pl") 5)
      ((string=? c "vs") 6)
      ((string=? c "vc") 7)
      ((string=? c "hi") 8)
      ((string=? c "ls") 9)
      ((string=? c "ge") 10)
      ((string=? c "lt") 11)
      ((string=? c "gt") 12)
      ((string=? c "le") 13)
      ((string=? c "al") 14)
      (else #f))))

;; Parse "sym", "sym + 8", "sym - 4" -> (cons sym-str addend)
(define (arm64-parse-sym-addend s)
  (let* ((t (arm64-trim s))
         (n (string-length t)))
    (let loop ((i 1))
      (cond
        ((>= i n) (cons t 0))
        ((char=? (string-ref t i) #\+)
         (let ((sym (arm64-trim (substring t 0 i)))
               (off (arm64-parse-int-str (substring t (+ i 1) n))))
           (if off (cons sym off) (cons t 0))))
        ((and (char=? (string-ref t i) #\-)
              (let ((cprev (string-ref t (- i 1))))
                (or (char=? cprev #\space) (char=? cprev #\tab))))
         (let ((sym (arm64-trim (substring t 0 i)))
               (off (arm64-parse-int-str (substring t (+ i 1) n))))
           (if off (cons sym (- 0 off)) (cons t 0))))
        (else (loop (+ i 1)))))))

;; Parse NEON vector register: "vN.16b" | "vN.4s" | "vN.2d" | "vN.d[0]" | "vN.d[1]"
;; Returns (list num arr lane-or-false) or #f.
(define (arm64-parse-vreg s)
  (let* ((t (arm64-downcase (arm64-trim s)))
         (n (string-length t)))
    (if (or (< n 4) (not (char=? (string-ref t 0) #\v)))
        #f
        (let ((dot (let fl ((i 1))
                     (cond ((>= i n) -1)
                           ((char=? (string-ref t i) #\.) i)
                           (else (fl (+ i 1)))))))
          (if (< dot 2)
              #f
              (let ((num (arm64-parse-int-str (substring t 1 dot)))
                    (sfx (substring t (+ dot 1) n)))
                (if (not (and (integer? num) (>= num 0) (<= num 31)))
                    #f
                    (cond
                      ((string=? sfx "16b")  (list num '16b #f))
                      ((string=? sfx "4s")   (list num '4s #f))
                      ((string=? sfx "2d")   (list num '2d #f))
                      ((string=? sfx "d[0]") (list num 'd 0))
                      ((string=? sfx "d[1]") (list num 'd 1))
                      (else #f)))))))))

;; Parse AArch64 relocation modifier with optional leading '#':
;;   ":lo12:sym[+off]", ":got:sym", ":got_lo12:sym",
;;   ":gottprel:sym", ":gottprel_lo12:sym",
;;   ":tlsdesc:sym", ":tlsdesc_lo12:sym",
;;   "#:tprel_hi12:sym", "#:tprel_lo12:sym", "#:tprel_lo12_nc:sym"
;; Returns (cons mod-sym (cons sym-str addend)) or #f.
(define (arm64-parse-reloc-mod s)
  (let* ((t0 (arm64-trim s))
         (t (if (and (> (string-length t0) 1) (char=? (string-ref t0 0) #\#))
                (arm64-trim (substring t0 1 (string-length t0)))
                t0))
         (tl (arm64-downcase t))
         (try-pfx (lambda (pfx mod)
                    (let ((pl (string-length pfx)))
                      (if (and (> (string-length tl) pl)
                               (string=? (substring tl 0 pl) pfx))
                          (cons mod (arm64-parse-sym-addend (substring t pl (string-length t))))
                          #f)))))
    (or (try-pfx ":lo12:" 'lo12)
        (try-pfx ":got:" 'got)
        (try-pfx ":got_lo12:" 'got-lo12)
        (try-pfx ":gottprel:" 'gottprel)
        (try-pfx ":gottprel_lo12:" 'gottprel-lo12)
        (try-pfx ":tlsdesc:" 'tlsdesc)
        (try-pfx ":tlsdesc_lo12:" 'tlsdesc-lo12)
        (try-pfx ":tprel_hi12:" 'tprel-hi12)
        (try-pfx ":tprel_lo12_nc:" 'tprel-lo12-nc)
        (try-pfx ":tprel_lo12:" 'tprel-lo12))))

;; Parse ":lo12:sym[+off]" -> (cons sym-str addend) or #f
(define (arm64-parse-lo12 s)
  (let ((rm (arm64-parse-reloc-mod s)))
    (if (and rm (eq? (car rm) 'lo12)) (cdr rm) #f)))

;; Parse memory operand: "[...]" / "[...]!" / "[...], #imm"
;; Returns vector:
;;   #(base-reg 'none 0 #f 0)            -> [Xn]
;;   #(base-reg 'imm imm #f 0)           -> [Xn, #imm]
;;   #(base-reg 'pre imm #f 0)           -> [Xn, #imm]!
;;   #(base-reg 'post imm #f 0)          -> [Xn], #imm
;;   #(base-reg 'lo12 sym addend 0)      -> [Xn, :lo12:sym]
;;   #(base-reg 'reg rm-reg shift 0)     -> [Xn, Xm{, lsl #s}]
(define (arm64-parse-mem ops)
  (let* ((op0 (arm64-trim (car ops)))
         (n0 (string-length op0)))
    (if (or (< n0 2) (not (char=? (string-ref op0 0) #\[)))
        #f
        (let ((bang? (char=? (string-ref op0 (- n0 1)) #\!))
              (rbrack (let fl ((i 0))
                        (cond ((>= i n0) -1)
                              ((char=? (string-ref op0 i) #\]) i)
                              (else (fl (+ i 1)))))))
          (if (< rbrack 1)
              #f
              (let* ((inner (arm64-trim (substring op0 1 rbrack)))
                     (parts (arm64-split-operands inner))
                     (base (and (pair? parts) (arm64-parse-reg (car parts)))))
                (if (not base)
                    #f
                    (cond
                      ((and (= (length parts) 1) (= (length ops) 2))
                       (let ((imm (arm64-parse-imm (cadr ops))))
                         (if imm (vector base 'post imm #f 0) #f)))
                      ((= (length parts) 1)
                       (vector base 'none 0 #f 0))
                      ((= (length parts) 2)
                       (let* ((p1 (arm64-trim (cadr parts)))
                              (rmod (arm64-parse-reloc-mod p1))
                              (rm (arm64-parse-reg p1))
                              (imm (arm64-parse-imm p1)))
                         (cond
                           ((and rmod (memq (car rmod) '(lo12 got-lo12 gottprel-lo12 tlsdesc-lo12)))
                            (vector base (car rmod) (cadr rmod) (cddr rmod) 0))
                           (rm   (vector base 'reg rm 0 0))
                           (imm  (vector base (if bang? 'pre 'imm) imm #f 0))
                           (else #f))))
                      ((= (length parts) 3)
                       (let* ((rm (arm64-parse-reg (cadr parts)))
                              (ext (arm64-downcase (arm64-trim (caddr parts))))
                              (shift (cond
                                       ((and (> (string-length ext) 4)
                                             (string=? (substring ext 0 3) "lsl"))
                                        (arm64-parse-imm (substring ext 3 (string-length ext))))
                                       (else #f))))
                         (if (and rm shift)
                             (vector base 'reg rm shift 1)
                             #f)))
                      (else #f)))))))))

;;; -----------------------------------------------------------------------
;;; 3. ARMv8 Logical Bitmask Immediate Encoder (sf=0 32-bit / sf=1 64-bit)
;;; -----------------------------------------------------------------------

(define (arm64-is-ones-mask? v e)
  ;; True if v (in [1, 2^e - 2]) is a contiguous run of s ones starting at bit 0. Returns s or #f.
  (let loop ((s 1) (m 1))
    (cond
      ((>= s e) #f)
      ((= v m) s)
      ((> m v) #f)
      (else (loop (+ s 1) (+ (* m 2) 1))))))

(define (arm64-check-period u width e)
  (let ((mod-e (arm64-pow2 e)))
    (let ((pat (modulo u mod-e)))
      (let loop ((pos e) (cur (quotient u mod-e)))
        (cond
          ((>= pos width) pat)
          ((= (modulo cur mod-e) pat) (loop (+ pos e) (quotient cur mod-e)))
          (else #f))))))

(define (arm64-encode-bitmask-imm val sf)
  (let* ((width (if (= sf 1) 64 32))
         (u (if (= sf 1)
                (arm64-u64 val)
                (arm64-u32 val)))
         (all-ones (if (= sf 1) 18446744073709551615 4294967295)))
    (if (or (= u 0) (= u all-ones))
        #f
        (let eloop ((es (if (= sf 1) '(2 4 8 16 32 64) '(2 4 8 16 32))))
          (if (null? es)
              #f
              (let* ((e (car es))
                     (pat (if (= e width) u (arm64-check-period u width e))))
                (if (not pat)
                    (eloop (cdr es))
                    (let ((mod-e (arm64-pow2 e)))
                      (let rloop ((r 0))
                        (if (>= r e)
                            (eloop (cdr es))
                            (let* ((lo (quotient pat (arm64-pow2 r)))
                                   (hi (modulo pat (arm64-pow2 r)))
                                   (rot (+ lo (* hi (arm64-pow2 (- e r)))))
                                   (s (arm64-is-ones-mask? rot e)))
                              (if s
                                  (let ((N (if (= e 64) 1 0))
                                        (immr (modulo (- e r) e))
                                        (imms (if (= e 64)
                                                  (- s 1)
                                                  (+ (- 64 (* 2 e)) (- s 1)))))
                                    (list N immr imms))
                                  (rloop (+ r 1))))))))))))))

;;; -----------------------------------------------------------------------
;;; 4. ARMv8.1-A 32-bit Instruction Encoders
;;; -----------------------------------------------------------------------

(define (arm64-enc-nop) 3573751839) ; 0xD503201F

(define (arm64-enc-movz sf hw imm16 rd)
  (+ (+ (+ (+ (arm64-shl sf 31) 1384120320) ; 0x52800000
           (arm64-shl hw 21))
        (arm64-shl imm16 5))
     rd))

(define (arm64-enc-movn sf hw imm16 rd)
  (+ (+ (+ (+ (arm64-shl sf 31) 310378496) ; 0x12800000
           (arm64-shl hw 21))
        (arm64-shl imm16 5))
     rd))

(define (arm64-enc-movk sf hw imm16 rd)
  (+ (+ (+ (+ (arm64-shl sf 31) 1920991232) ; 0x72800000
           (arm64-shl hw 21))
        (arm64-shl imm16 5))
     rd))

(define (arm64-enc-load-imm64 rd imm)
  (let* ((u (arm64-u64 imm))
         (c0 (modulo u 65536))
         (u1 (quotient u 65536))
         (c1 (modulo u1 65536))
         (u2 (quotient u1 65536))
         (c2 (modulo u2 65536))
         (c3 (modulo (quotient u2 65536) 65536))
         (chunks (list (cons 0 c0) (cons 1 c1) (cons 2 c2) (cons 3 c3)))
         (n-zero (let lp ((xs chunks) (c 0))
                   (if (null? xs) c (lp (cdr xs) (if (= (cdar xs) 0) (+ c 1) c)))))
         (n-ffff (let lp ((xs chunks) (c 0))
                   (if (null? xs) c (lp (cdr xs) (if (= (cdar xs) 65535) (+ c 1) c))))))
    (cond
      ((= n-zero 4)
       (list (arm64-enc-movz 1 0 0 rd)))
      ((= n-ffff 4)
       (list (arm64-enc-movn 1 0 0 rd)))
      ((> n-ffff n-zero)
       ;; Use movn for first non-0xFFFF chunk, movk for others != 0xFFFF
       (let lp ((xs chunks) (first? #t) (acc '()))
         (if (null? xs)
             (reverse acc)
             (let ((hw (caar xs)) (val (cdar xs)))
               (cond
                 ((= val 65535) (lp (cdr xs) first? acc))
                 (first? (lp (cdr xs) #f (cons (arm64-enc-movn 1 hw (- 65535 val) rd) acc)))
                 (else (lp (cdr xs) #f (cons (arm64-enc-movk 1 hw val rd) acc))))))))
      (else
       (let lp ((xs chunks) (first? #t) (acc '()))
         (if (null? xs)
             (reverse acc)
             (let ((hw (caar xs)) (val (cdar xs)))
               (cond
                 ((= val 0) (lp (cdr xs) first? acc))
                 (first? (lp (cdr xs) #f (cons (arm64-enc-movz 1 hw val rd) acc)))
                 (else (lp (cdr xs) #f (cons (arm64-enc-movk 1 hw val rd) acc)))))))))))

(define (arm64-enc-addsub-imm sf op-sub S rd rn imm)
  (let* ((eff-sub (if (< imm 0) (if (= op-sub 1) 0 1) op-sub))
         (mag (if (< imm 0) (- 0 imm) imm))
         (base (+ (+ (arm64-shl sf 31)
                     (arm64-shl eff-sub 30))
                  (+ (arm64-shl S 29) 285212672)))) ; 0x11000000
    (cond
      ((and (>= mag 0) (<= mag 4095))
       (+ base (+ (arm64-shl mag 10) (+ (arm64-shl rn 5) rd))))
      ((and (>= mag 0) (= (modulo mag 4096) 0) (<= (quotient mag 4096) 4095))
       (+ base (+ (arm64-shl 1 22)
                  (+ (arm64-shl (quotient mag 4096) 10) (+ (arm64-shl rn 5) rd)))))
      (else
       (arm64-asm-error "AArch64 assembler: add/sub immediate out of 12-bit range (CWE-190/681)" imm)))))

(define (arm64-enc-addsub-reg sf op-sub S rd rn rm shift-amt)
  (arm64-check-unsigned-range! shift-amt 63 "add/sub shift")
  (+ (+ (+ (arm64-shl sf 31) (arm64-shl op-sub 30))
        (+ (arm64-shl S 29) 184549376)) ; 0x0B000000
     (+ (arm64-shl rm 16)
        (+ (arm64-shl shift-amt 10)
           (+ (arm64-shl rn 5) rd)))))

(define (arm64-enc-logic-reg sf opc rd rn rm shift-amt)
  ;; opc: 0=and, 1=orr, 2=eor
  (arm64-check-unsigned-range! shift-amt 63 "logic shift")
  (+ (+ (+ (arm64-shl sf 31) (arm64-shl opc 29))
        167772160) ; 0x0A000000
     (+ (arm64-shl rm 16)
        (+ (arm64-shl shift-amt 10)
           (+ (arm64-shl rn 5) rd)))))

(define (arm64-enc-logic-imm sf opc rd rn imm)
  (let ((bm (arm64-encode-bitmask-imm imm sf)))
    (if (not bm)
        (arm64-asm-error "AArch64 assembler: invalid logical bitmask immediate (CWE-190/681)" imm)
        (let ((N (car bm)) (immr (cadr bm)) (imms (caddr bm)))
          (+ (+ (+ (arm64-shl sf 31) (arm64-shl opc 29))
                301989888) ; 0x12000000
             (+ (arm64-shl N 22)
                (+ (arm64-shl immr 16)
                   (+ (arm64-shl imms 10)
                      (+ (arm64-shl rn 5) rd)))))))))

(define (arm64-enc-bfm sf opc N rd rn immr imms)
  ;; opc: 0=sbfm (sxt/asr), 2=ubfm (uxt/lsl/lsr)
  (+ (+ (+ (arm64-shl sf 31) (arm64-shl opc 29))
        318767104) ; 0x13000000
     (+ (arm64-shl N 22)
        (+ (arm64-shl immr 16)
           (+ (arm64-shl imms 10)
              (+ (arm64-shl rn 5) rd))))))

(define (arm64-enc-ldst-unsigned scale-opc rd rn imm)
  ;; scale-opc: e.g. 0xF9400000 (ldr x), 0xF9000000 (str x), 0xB9400000 (ldr w), ...
  (+ scale-opc (+ (arm64-shl imm 10) (+ (arm64-shl rn 5) rd))))

(define (arm64-enc-ldst-unscaled base-opc rd rn imm9)
  (arm64-check-signed-range! imm9 -256 255 "ldur/stur imm9")
  (let ((u9 (modulo (if (< imm9 0) (+ imm9 512) imm9) 512)))
    (+ base-opc (+ (arm64-shl u9 12) (+ (arm64-shl rn 5) rd)))))

(define (arm64-enc-ldst-prepost base-opc rd rn imm9)
  (arm64-check-signed-range! imm9 -256 255 "ldr/str pre/post imm9")
  (let ((u9 (modulo (if (< imm9 0) (+ imm9 512) imm9) 512)))
    (+ base-opc (+ (arm64-shl u9 12) (+ (arm64-shl rn 5) rd)))))

(define (arm64-enc-ldst-reg base-opc rd rn rm s-bit)
  (+ base-opc (+ (arm64-shl rm 16) (+ (arm64-shl s-bit 12) (+ (arm64-shl rn 5) rd)))))

(define (arm64-ldst-info mnem rt-kind)
  ;; Returns (list scale uimm-opc unscaled-opc pre-opc post-opc reg-opc lo12-reloc)
  (cond
    ((and (string=? mnem "ldr") (eq? rt-kind 'x))
     (list 8 4181721088 4164943872 4164946944 4164944896 4167067648 286)) ; F9400000 F8400000 F8400C00 F8400400 F8606800
    ((and (string=? mnem "str") (eq? rt-kind 'x))
     (list 8 4177526784 4160749568 4160752640 4160750592 4162873344 286)) ; F9000000 F8000000 F8000C00 F8000400 F8206800
    ((and (string=? mnem "ldr") (eq? rt-kind 'w))
     (list 4 3107979264 3091202048 3091205120 3091203072 3093325824 285)) ; B9400000 B8400000 B8400C00 B8400400 B8606800
    ((and (string=? mnem "str") (eq? rt-kind 'w))
     (list 4 3103784960 3087007744 3087010816 3087008768 3089131520 285)) ; B9000000 B8000000 B8000C00 B8000400 B8206800
    ((and (string=? mnem "ldr") (eq? rt-kind 'd))
     (list 8 4248829952 4232052736 4232055808 4232053760 4234176512 286)) ; FD400000 FC400000 FC400C00 FC400400 FC606800
    ((and (string=? mnem "str") (eq? rt-kind 'd))
     (list 8 4244635648 4227858432 4227861504 4227859456 4229982208 286)) ; FD000000 FC000000 FC000C00 FC000400 FC206800
    ((and (string=? mnem "ldr") (eq? rt-kind 's))
     (list 4 3175088128 3158310912 3158313984 3158311936 3160434688 285)) ; BD400000 BC400000 BC400C00 BC400400 BC606800
    ((and (string=? mnem "str") (eq? rt-kind 's))
     (list 4 3170893824 3154116608 3154119680 3154117632 3156240384 285)) ; BD000000 BC000000 BC000C00 BC000400 BC206800
    ((and (string=? mnem "ldr") (eq? rt-kind 'q))
     (list 16 1035993088 1019215872 1019218944 1019216896 1021339648 299)) ; 3DC00000 3CC00000 3CC00C00 3CC00400 3CE06800
    ((and (string=? mnem "str") (eq? rt-kind 'q))
     (list 16 1031798784 1015021568 1015024640 1015022592 1017145344 299)) ; 3D800000 3C800000 3C800C00 3C800400 3CA06800
    ((string=? mnem "ldrb")
     (list 1 960495616 943718400 943721472 943719424 945842176 278))       ; 39400000 38400000 38400C00 38400400 38606800
    ((string=? mnem "strb")
     (list 1 956301312 939524096 939527168 939525120 941647872 278))       ; 39000000 38000000 38000C00 38000400 38206800
    ((string=? mnem "ldrh")
     (list 2 2034237440 2017460224 2017463296 2017461248 2019584000 284))  ; 79400000 78400000 78400C00 78400400 78606800
    ((string=? mnem "strh")
     (list 2 2030043136 2013265920 2013268992 2013266944 2015389696 284))  ; 79000000 78000000 78000C00 78000400 78206800
    ((string=? mnem "ldrsb")
     (if (eq? rt-kind 'x)
         (list 1 964689920 947912704 947915776 947913728 950036480 278)    ; 39800000 38800000 ...
         (list 1 968884224 952107008 952110080 952108032 954230784 278)))  ; 39C00000 38C00000 ...
    ((string=? mnem "ldrsh")
     (if (eq? rt-kind 'x)
         (list 2 2038431744 2021654528 2021657600 2021655552 2023778304 284)  ; 79800000
         (list 2 2042626048 2025848832 2025851904 2025849856 2027972608 284))) ; 79C00000
    ((string=? mnem "ldrsw")
     (list 4 3112173568 3095396352 3095399424 3095397376 3097520128 285))  ; B9800000
    (else #f)))

(define (arm64-enc-pair is-load? mode sf rt rt2 rn imm)
  ;; mode: 'offset | 'pre | 'post
  (let* ((scale (if (= sf 1) 8 4))
         (rem (modulo imm scale)))
    (if (not (= rem 0))
        (arm64-asm-error "AArch64 assembler: ldp/stp offset not aligned (CWE-125)" imm)
        (let ((imm7 (quotient imm scale)))
          (arm64-check-signed-range! imm7 -64 63 "ldp/stp imm7")
          (let* ((u7 (modulo (if (< imm7 0) (+ imm7 128) imm7) 128))
                 (opc (if (= sf 1) 2 0))
                 (mb (case mode ((post) 679477248) ((pre) 696254464) (else 687865856))))
            (+ (+ (+ (arm64-shl opc 30) mb)
                  (arm64-shl (if is-load? 1 0) 22))
               (+ (arm64-shl u7 15)
                  (+ (arm64-shl rt2 10)
                     (+ (arm64-shl rn 5) rt)))))))))

;;; -----------------------------------------------------------------------
;;; 5. Relocation Patchers (shared by direct ET_EXEC and elf64_builder.scm)
;;; -----------------------------------------------------------------------

(define (arm64-patch-reloc-word insn r-type S A P)
  (case r-type
    ((275 311 541 562) ;; ADRP / ADR_GOT_PAGE / TLSIE_ADR_GOTTPREL_PAGE21 / TLSDESC_ADR_PAGE21
     (let* ((s-page (quotient (+ S A) 4096))
            (p-page (quotient P 4096))
            (page-diff (- s-page p-page)))
       (arm64-check-signed-range! page-diff -1048576 1048575 "R_AARCH64_ADR_PAGE21")
       (let* ((u21 (modulo (if (< page-diff 0) (+ page-diff 2097152) page-diff) 2097152))
              (immlo (modulo u21 4))
              (immhi (quotient u21 4))
              (base (+ (arm64-shl (quotient insn 2147483648) 31)
                       (+ 268435456 (modulo insn 32))))) ; 0x10000000 | op(bit31) | Rd
         (+ base (+ (arm64-shl immlo 29) (arm64-shl immhi 5))))))
    ((277 564) ;; R_AARCH64_ADD_ABS_LO12_NC / R_AARCH64_TLSDESC_ADD_LO12
     (let* ((imm12 (modulo (+ S A) 4096))
            (hi (quotient insn 4194304)) ; clear bits [21:10]
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((549) ;; R_AARCH64_TLSLE_ADD_TPREL_HI12
     (let ((tpoff (+ S A)))
       (arm64-check-unsigned-range! tpoff 16777215 "R_AARCH64_TLSLE_ADD_TPREL_HI12")
       (let* ((imm12 (quotient tpoff 4096))
              (hi (quotient insn 4194304))
              (lo (modulo insn 1024)))
         (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo))))
    ((550) ;; R_AARCH64_TLSLE_ADD_TPREL_LO12
     (let ((tpoff (+ S A)))
       (arm64-check-unsigned-range! tpoff 4095 "R_AARCH64_TLSLE_ADD_TPREL_LO12")
       (let* ((hi (quotient insn 4194304))
              (lo (modulo insn 1024)))
         (+ (+ (arm64-shl hi 22) (arm64-shl tpoff 10)) lo))))
    ((551) ;; R_AARCH64_TLSLE_ADD_TPREL_LO12_NC
     (let* ((imm12 (modulo (+ S A) 4096))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((569) ;; R_AARCH64_TLSDESC_CALL (no-op marker on blr)
     insn)
    ((299) ;; R_AARCH64_LDST128_ABS_LO12_NC
     (let* ((off12 (modulo (+ S A) 4096))
            (_chk (if (not (= (modulo off12 16) 0))
                      (arm64-asm-error "AArch64 reloc: LDST128 offset misaligned (CWE-125)" off12)))
            (imm12 (quotient off12 16))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((278) ;; R_AARCH64_LDST8_ABS_LO12_NC
     (let* ((imm12 (modulo (+ S A) 4096))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((284) ;; R_AARCH64_LDST16_ABS_LO12_NC
     (let* ((off12 (modulo (+ S A) 4096))
            (_chk (if (not (= (modulo off12 2) 0))
                      (arm64-asm-error "AArch64 reloc: LDST16 offset misaligned (CWE-125)" off12)))
            (imm12 (quotient off12 2))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((285) ;; R_AARCH64_LDST32_ABS_LO12_NC
     (let* ((off12 (modulo (+ S A) 4096))
            (_chk (if (not (= (modulo off12 4) 0))
                      (arm64-asm-error "AArch64 reloc: LDST32 offset misaligned (CWE-125)" off12)))
            (imm12 (quotient off12 4))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((286 312 542 563) ;; R_AARCH64_LDST64_ABS_LO12_NC / GOT / GOTTPREL / TLSDESC_LD64_LO12
     (let* ((off12 (modulo (+ S A) 4096))
            (_chk (if (not (= (modulo off12 8) 0))
                      (arm64-asm-error "AArch64 reloc: LDST64 offset misaligned (CWE-125)" off12)))
            (imm12 (quotient off12 8))
            (hi (quotient insn 4194304))
            (lo (modulo insn 1024)))
       (+ (+ (arm64-shl hi 22) (arm64-shl imm12 10)) lo)))
    ((280) ;; R_AARCH64_CONDBR19 (b.cond, cbz, cbnz)
     (let ((diff (- (+ S A) P)))
       (if (not (= (modulo diff 4) 0))
           (arm64-asm-error "AArch64 reloc: CONDBR19 target misaligned (CWE-125)" diff))
       (let ((imm19 (quotient diff 4)))
         (arm64-check-signed-range! imm19 -262144 262143 "R_AARCH64_CONDBR19")
         (let* ((u19 (modulo (if (< imm19 0) (+ imm19 524288) imm19) 524288))
                (hi (quotient insn 16777216)) ; clear bits [23:5]
                (lo (modulo insn 32)))
           (+ (+ (arm64-shl hi 24) (arm64-shl u19 5)) lo)))))
    ((282 283) ;; R_AARCH64_JUMP26 (282) / R_AARCH64_CALL26 (283)
     (let ((diff (- (+ S A) P)))
       (if (not (= (modulo diff 4) 0))
           (arm64-asm-error "AArch64 reloc: BRANCH26 target misaligned (CWE-125)" diff))
       (let ((imm26 (quotient diff 4)))
         (arm64-check-signed-range! imm26 -33554432 33554431 "R_AARCH64_BRANCH26")
         (let* ((u26 (modulo (if (< imm26 0) (+ imm26 67108864) imm26) 67108864))
                (op (quotient insn 67108864)))
           (+ (arm64-shl op 26) u26)))))
    (else
     (arm64-asm-error "AArch64 reloc: unsupported relocation type" r-type))))

;;; -----------------------------------------------------------------------
;;; 6. Numeric Local Label Expansion (1:, 1b, 1f)
;;; -----------------------------------------------------------------------

(define (arm64-all-digits? s)
  (let ((n (string-length s)))
    (and (> n 0)
         (let loop ((i 0))
           (if (>= i n) #t
               (let ((k (char->integer (string-ref s i))))
                 (if (and (>= k 48) (<= k 57)) (loop (+ i 1)) #f)))))))

(define (arm64-numeric-ref? s)
  (let ((n (string-length s)))
    (and (>= n 2)
         (let ((last (string-ref s (- n 1))))
           (or (char=? last #\b) (char=? last #\f)))
         (arm64-all-digits? (substring s 0 (- n 1))))))

(define (arm64-expand-numeric-local-labels raw-lines)
  ;; Check quickly if any line even has a numeric label def
  (let* ((lines (if (list? raw-lines) raw-lines '()))
         (has-num?
          (let chk ((xs lines))
            (if (null? xs) #f
                (let* ((clean (arm64-trim (arm64-strip-comment (car xs))))
                       (n (string-length clean)))
                  (if (and (> n 1)
                           (let cp ((i 0))
                             (cond ((>= i n) #f)
                                   ((char=? (string-ref clean i) #\:)
                                    (arm64-all-digits? (substring clean 0 i)))
                                   (else (cp (+ i 1))))))
                      #t
                      (chk (cdr xs))))))))
    (if (not has-num?)
        lines
        ;; Pass A: assign unique names to each numeric label definition
        (let* ((defs-box (vector '()))
               (id-box (vector 0))
               (pass-a
                (let lp ((xs lines) (acc '()))
                  (if (null? xs)
                      (reverse acc)
                      (let* ((orig (car xs))
                             (clean (arm64-trim (arm64-strip-comment orig)))
                             (n (string-length clean))
                             (colon (let fl ((i 0))
                                      (cond ((>= i n) -1)
                                            ((char=? (string-ref clean i) #\:) i)
                                            ((char=? (string-ref clean i) #\") -1)
                                            (else (fl (+ i 1)))))))
                        (if (and (> colon 0)
                                 (arm64-all-digits? (substring clean 0 colon)))
                            (let* ((num-str (substring clean 0 colon))
                                   (rest (arm64-trim (substring clean (+ colon 1) n)))
                                   (nid (+ (vector-ref id-box 0) 1))
                                   (_s (vector-set! id-box 0 nid))
                                   (uniq (string-append ".L_arm_num_" num-str "_" (number->string nid)))
                                   (new-line (if (> (string-length rest) 0)
                                                 (string-append uniq ": " rest)
                                                 (string-append uniq ":"))))
                              (vector-set! defs-box 0 (cons (cons num-str uniq) (vector-ref defs-box 0)))
                              (lp (cdr xs) (cons (cons 'def (cons num-str (cons uniq new-line))) acc)))
                            (lp (cdr xs) (cons (cons 'txt orig) acc)))))))
               ;; Build forward/backward lookup per line index
               (def-count (length (vector-ref defs-box 0)))
               (total (length pass-a))
               (all-vec (list->vector pass-a))
               ;; Pass B: rewrite 1b/1f references in branch operands
               (find-back
                (lambda (idx num-str)
                  (let bl ((j (- idx 1)))
                    (if (< j 0) #f
                        (let ((it (vector-ref all-vec j)))
                          (if (and (eq? (car it) 'def) (string=? (cadr it) num-str))
                              (caddr it)
                              (bl (- j 1))))))))
               (find-fwd
                (lambda (idx num-str)
                  (let fl ((j (+ idx 1)))
                    (if (>= j total) #f
                        (let ((it (vector-ref all-vec j)))
                          (if (and (eq? (car it) 'def) (string=? (cadr it) num-str))
                              (caddr it)
                              (fl (+ j 1))))))))
               (rewrite-line
                (lambda (idx line)
                  (let* ((clean (arm64-trim (arm64-strip-comment line)))
                         (sp (arm64-split-first-ws clean))
                         (mnem (arm64-downcase (car sp)))
                         (rest (cdr sp)))
                    (if (or (= (string-length rest) 0)
                            (not (or (string=? mnem "b") (string=? mnem "bl")
                                     (string=? mnem "cbz") (string=? mnem "cbnz")
                                     (and (>= (string-length mnem) 3)
                                          (char=? (string-ref mnem 0) #\b)
                                          (char=? (string-ref mnem 1) #\.)))))
                        line
                        (let* ((ops (arm64-split-operands rest))
                               (new-ops
                                (map (lambda (op)
                                       (let ((t (arm64-trim op)))
                                         (if (arm64-numeric-ref? t)
                                             (let* ((num-s (substring t 0 (- (string-length t) 1)))
                                                    (dir (string-ref t (- (string-length t) 1)))
                                                    (hit (if (char=? dir #\b)
                                                             (find-back idx num-s)
                                                             (find-fwd idx num-s))))
                                               (if hit hit t))
                                             op)))
                                     ops)))
                          (string-append "    " mnem " "
                                         (let jl ((os new-ops) (s ""))
                                           (if (null? os) s
                                               (jl (cdr os)
                                                   (if (= (string-length s) 0)
                                                       (car os)
                                                       (string-append s ", " (car os)))))))))))))
          (let lp ((i 0) (acc '()))
            (if (>= i total)
                (reverse acc)
                (let ((it (vector-ref all-vec i)))
                  (if (eq? (car it) 'def)
                      (lp (+ i 1) (cons (cdddr it) acc))
                      (lp (+ i 1) (cons (rewrite-line i (cdr it)) acc))))))))))

;;; -----------------------------------------------------------------------
;;; 7. Single-Instruction Encoder
;;; -----------------------------------------------------------------------
;; Returns list of items, each either:
;;   (vector 'insn word)                     - fixed 32-bit word
;;   (vector 'reloc word r-type sym addend)  - 32-bit word + R_AARCH64_* reloc
;;   (vector 'lit-pool rd sym addend)        - pseudo ldr rd, =sym (expands to 2 insns + .rodata .quad)

(define (arm64-encode-instruction mnem ops)
  (cond
    ;; nop / ret / barriers / svc
    ((string=? mnem "nop")
     (list (vector 'insn (arm64-enc-nop))))
    ((string=? mnem "ret")
     (let ((rn (if (pair? ops)
                   (let ((r (arm64-parse-reg (car ops)))) (if r (arm64-reg-num r) 30))
                   30)))
       (list (vector 'insn (+ 3596550144 (arm64-shl rn 5)))))) ; 0xD65F0000
    ((string=? mnem "br")
     (let ((r (arm64-parse-reg (car ops))))
       (list (vector 'insn (+ 3592355840 (arm64-shl (arm64-reg-num r) 5)))))) ; 0xD61F0000
    ((string=? mnem "blr")
     (let ((r (arm64-parse-reg (car ops))))
       (list (vector 'insn (+ 3594452992 (arm64-shl (arm64-reg-num r) 5)))))) ; 0xD63F0000
    ((string=? mnem "svc")
     (let ((imm (if (pair? ops) (arm64-parse-imm (car ops)) 0)))
       (arm64-check-unsigned-range! imm 65535 "svc imm16")
       (list (vector 'insn (+ 3556769793 (arm64-shl imm 5)))))) ; 0xD4000001
    ((string=? mnem "dmb")
     (let ((opt (if (pair? ops) (arm64-downcase (arm64-trim (car ops))) "ish")))
       (let ((w (cond ((string=? opt "ish") 3573758911)     ; 0xD5033BBF
                      ((string=? opt "ishld") 3573758399)   ; 0xD50339BF
                      ((string=? opt "ishst") 3573758655)   ; 0xD5033ABF
                      ((string=? opt "sy") 3573759935)      ; 0xD5033FBF
                      (else (arm64-asm-error "AArch64 assembler: unsupported dmb option" opt)))))
         (list (vector 'insn w)))))
    ((string=? mnem "mrs")
     (let ((rd (arm64-parse-reg (car ops)))
           (sr (arm64-downcase (arm64-trim (cadr ops)))))
       (if (string=? sr "tpidr_el0")
           (list (vector 'insn (+ 3577466944 (arm64-reg-num rd)))) ; 0xD53BD040
           (arm64-asm-error "AArch64 assembler: unsupported mrs sysreg" sr))))
    ((string=? mnem "msr")
     (let ((sr (arm64-downcase (arm64-trim (car ops))))
           (rt (arm64-parse-reg (cadr ops))))
       (if (string=? sr "tpidr_el0")
           (list (vector 'insn (+ 3575369792 (arm64-reg-num rt)))) ; 0xD51BD040
           (arm64-asm-error "AArch64 assembler: unsupported msr sysreg" sr))))

    ;; Atomics (ARMv8.0 LL/SC + ARMv8.1-A LSE) & Traps
    ((or (string=? mnem "ldar") (string=? mnem "ldarh") (string=? mnem "ldarb"))
     (let* ((rt (arm64-parse-reg (car ops)))
            (mem (arm64-parse-mem (cdr ops)))
            (base (cond ((string=? mnem "ldarb") 148896768) ; 0x08DFFC00
                        ((string=? mnem "ldarh") 1222638592) ; 0x48DFFC00
                        ((eq? (arm64-reg-kind rt) 'x) 3370122240) ; 0xC8DFFC00
                        (else 2296380416)))) ; 0x88DFFC00
       (list (vector 'insn (+ base (+ (arm64-shl (arm64-reg-num (vector-ref mem 0)) 5)
                                      (arm64-reg-num rt)))))))
    ((or (string=? mnem "stlr") (string=? mnem "stlrh") (string=? mnem "stlrb"))
     (let* ((rt (arm64-parse-reg (car ops)))
            (mem (arm64-parse-mem (cdr ops)))
            (base (cond ((string=? mnem "stlrb") 144702464) ; 0x089FFC00
                        ((string=? mnem "stlrh") 1218444288) ; 0x489FFC00
                        ((eq? (arm64-reg-kind rt) 'x) 3365927936) ; 0xC89FFC00
                        (else 2292186112)))) ; 0x889FFC00
       (list (vector 'insn (+ base (+ (arm64-shl (arm64-reg-num (vector-ref mem 0)) 5)
                                      (arm64-reg-num rt)))))))
    ((or (string=? mnem "ldaxr") (string=? mnem "ldaxrh") (string=? mnem "ldaxrb"))
     (let* ((rt (arm64-parse-reg (car ops)))
            (mem (arm64-parse-mem (cdr ops)))
            (base (cond ((string=? mnem "ldaxrb") 140508160) ; 0x085FFC00
                        ((string=? mnem "ldaxrh") 1214249984) ; 0x485FFC00
                        ((eq? (arm64-reg-kind rt) 'x) 3361733632) ; 0xC85FFC00
                        (else 2287991808)))) ; 0x885FFC00
       (list (vector 'insn (+ base (+ (arm64-shl (arm64-reg-num (vector-ref mem 0)) 5)
                                      (arm64-reg-num rt)))))))
    ((or (string=? mnem "stlxr") (string=? mnem "stlxrh") (string=? mnem "stlxrb"))
     (let* ((rs (arm64-parse-reg (car ops)))
            (rt (arm64-parse-reg (cadr ops)))
            (mem (arm64-parse-mem (cddr ops)))
            (base (cond ((string=? mnem "stlxrb") 134282240) ; 0x0800FC00
                        ((string=? mnem "stlxrh") 1208024064) ; 0x4800FC00
                        ((eq? (arm64-reg-kind rt) 'x) 3355507712) ; 0xC800FC00
                        (else 2281765888)))) ; 0x8800FC00
       (list (vector 'insn (+ base (+ (arm64-shl (arm64-reg-num rs) 16)
                                      (+ (arm64-shl (arm64-reg-num (vector-ref mem 0)) 5)
                                         (arm64-reg-num rt))))))))
    ((string=? mnem "clrex")
     (let ((crm (if (pair? ops) (arm64-parse-imm (car ops)) 15)))
       (arm64-check-unsigned-range! crm 15 "clrex imm4")
       (list (vector 'insn (+ 3573755999 (arm64-shl crm 8)))))) ; 0xD503305F | crm<<8
    ((string=? mnem "brk")
     (let ((imm (if (pair? ops) (arm64-parse-imm (car ops)) 0)))
       (arm64-check-unsigned-range! imm 65535 "brk imm16")
       (list (vector 'insn (+ 3558866944 (arm64-shl imm 5)))))) ; 0xD4200000 | imm16<<5
    ((string=? mnem "casal")
     (let* ((rs (arm64-parse-reg (car ops)))
            (rt (arm64-parse-reg (cadr ops)))
            (mem (arm64-parse-mem (cddr ops)))
            (sf (arm64-reg-sf rs))
            (base (if (= sf 1) 3370187776 2296445952))) ; 0xC8E0FC00 / 0x88E0FC00
       (list (vector 'insn (+ base (+ (arm64-shl (arm64-reg-num rs) 16)
                                      (+ (arm64-shl (arm64-reg-num (vector-ref mem 0)) 5)
                                         (arm64-reg-num rt))))))))

    ;; Branches & PC-relative
    ((string=? mnem "b")
     (let ((sa (arm64-parse-sym-addend (car ops))))
       (list (vector 'reloc 335544320 282 (car sa) (cdr sa))))) ; 0x14000000 JUMP26
    ((string=? mnem "bl")
     (let ((sa (arm64-parse-sym-addend (car ops))))
       (list (vector 'reloc 2483027968 283 (car sa) (cdr sa))))) ; 0x94000000 CALL26
    ((and (>= (string-length mnem) 3) (string=? (substring mnem 0 2) "b."))
     (let* ((cc (arm64-cond-code (substring mnem 2 (string-length mnem))))
            (sa (arm64-parse-sym-addend (car ops))))
       (if (not cc)
           (arm64-asm-error "AArch64 assembler: unknown condition code" mnem)
           (list (vector 'reloc (+ 1409286144 cc) 280 (car sa) (cdr sa)))))) ; 0x54000000 CONDBR19
    ((or (string=? mnem "cbz") (string=? mnem "cbnz"))
     (let* ((rt (arm64-parse-reg (car ops)))
            (sf (arm64-reg-sf rt))
            (nz (if (string=? mnem "cbnz") 1 0))
            (sa (arm64-parse-sym-addend (cadr ops)))
            (base (+ (+ (arm64-shl sf 31) 872415232) ; 0x34000000
                     (+ (arm64-shl nz 24) (arm64-reg-num rt)))))
       (list (vector 'reloc base 280 (car sa) (cdr sa)))))
    ((string=? mnem "adrp")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rmod (arm64-parse-reloc-mod (cadr ops))))
       (if rmod
           (let ((rtype (case (car rmod)
                          ((got) 311)
                          ((gottprel) 541)
                          ((tlsdesc) 562)
                          (else (arm64-asm-error "AArch64 assembler: unsupported adrp modifier" (cadr ops))))))
             (list (vector 'reloc (+ 2415919104 (arm64-reg-num rd)) rtype (cadr rmod) (cddr rmod))))
           (let ((sa (arm64-parse-sym-addend (cadr ops))))
             (list (vector 'reloc (+ 2415919104 (arm64-reg-num rd)) 275 (car sa) (cdr sa)))))))

    ;; Data processing: add / adds / sub / subs
    ((or (string=? mnem "add") (string=? mnem "adds")
         (string=? mnem "sub") (string=? mnem "subs"))
     (let* ((v0 (and (or (string=? mnem "add") (string=? mnem "sub"))
                     (arm64-parse-vreg (car ops)))))
       (if v0
           ;; NEON vector add/sub: add/sub vD.4s/2d, vN.4s/2d, vM.4s/2d
           (let* ((v1 (arm64-parse-vreg (cadr ops)))
                  (v2 (arm64-parse-vreg (caddr ops)))
                  (base (cond
                          ((and (string=? mnem "add") (eq? (cadr v0) '2d)) 1323336704)
                          ((string=? mnem "add") 1319142400)
                          ((eq? (cadr v0) '2d) 1860207616)
                          (else 1856013312))))
             (list (vector 'insn (+ base (+ (arm64-shl (car v2) 16) (+ (arm64-shl (car v1) 5) (car v0)))))))
           (let* ((rd (arm64-parse-reg (car ops)))
                  (rn (arm64-parse-reg (cadr ops)))
                  (sf (arm64-reg-sf rd))
                  (op-sub (if (or (string=? mnem "sub") (string=? mnem "subs")) 1 0))
                  (S (if (or (string=? mnem "adds") (string=? mnem "subs")) 1 0))
                  (s2 (arm64-trim (caddr ops)))
                  (rmod (arm64-parse-reloc-mod s2))
                  (rm (arm64-parse-reg s2))
                  (imm (arm64-parse-imm s2)))
             (cond
               (rmod
                (let* ((m (car rmod))
                       (rtype (case m
                                ((lo12) 277)
                                ((tprel-hi12) 549)
                                ((tprel-lo12) 550)
                                ((tprel-lo12-nc) 551)
                                ((tlsdesc-lo12) 564)
                                (else (arm64-asm-error "AArch64 assembler: unsupported add modifier" s2))))
                       (base (if (eq? m 'tprel-hi12)
                                 (+ (+ (arm64-shl sf 31) 289406976) ;; 0x11400000 (shift=lsl #12)
                                    (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))
                                 (+ (+ (arm64-shl sf 31) 285212672) ;; 0x11000000
                                    (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))
                  (list (vector 'reloc base rtype (cadr rmod) (cddr rmod)))))
               (rm
                (let ((sh (if (and (>= (length ops) 4)
                                   (string-starts-with? (arm64-downcase (arm64-trim (cadddr ops))) "lsl"))
                              (let ((n (arm64-parse-imm (substring (arm64-trim (cadddr ops)) 3 (string-length (arm64-trim (cadddr ops)))))))
                                (if n n 0))
                              0)))
                  (if (or (arm64-reg-sp? rd) (arm64-reg-sp? rn))
                      (begin
                        (arm64-check-unsigned-range! sh 4 "add/sub extended shift")
                        (let ((opt (if (eq? (arm64-reg-kind rm) 'x) 3 2))) ; UXTX=3, UXTW=2
                          (list (vector 'insn (+ (+ (+ (arm64-shl sf 31) (arm64-shl op-sub 30))
                                                    (+ (arm64-shl S 29) 186646528))
                                                 (+ (arm64-shl (arm64-reg-num rm) 16)
                                                    (+ (arm64-shl opt 13)
                                                       (+ (arm64-shl sh 10)
                                                          (+ (arm64-shl (arm64-reg-num rn) 5)
                                                             (arm64-reg-num rd))))))))))
                      (list (vector 'insn (arm64-enc-addsub-reg sf op-sub S (arm64-reg-num rd) (arm64-reg-num rn) (arm64-reg-num rm) sh))))))
               (imm
                (list (vector 'insn (arm64-enc-addsub-imm sf op-sub S (arm64-reg-num rd) (arm64-reg-num rn) imm))))
               (else
                (arm64-asm-error "AArch64 assembler: bad add/sub operands" (list mnem ops))))))))

    ;; cmp / neg / cset
    ((string=? mnem "cmp")
     (let* ((rn (arm64-parse-reg (car ops)))
            (sf (arm64-reg-sf rn))
            (rm (arm64-parse-reg (cadr ops)))
            (imm (arm64-parse-imm (cadr ops))))
       (cond
         (rm (list (vector 'insn (arm64-enc-addsub-reg sf 1 1 31 (arm64-reg-num rn) (arm64-reg-num rm) 0))))
         (imm (list (vector 'insn (arm64-enc-addsub-imm sf 1 1 31 (arm64-reg-num rn) imm))))
         (else (arm64-asm-error "AArch64 assembler: bad cmp operands" ops)))))
    ((string=? mnem "neg")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rm (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd)))
       (list (vector 'insn (arm64-enc-addsub-reg sf 1 0 (arm64-reg-num rd) 31 (arm64-reg-num rm) 0)))))
    ((string=? mnem "mvn")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rm (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd)))
       ;; ORN Rd, XZR/WZR, Rm: sf<<31 | 0x2A2003E0 | Rm<<16 | Rd
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 706741216)
                              (+ (arm64-shl (arm64-reg-num rm) 16)
                                 (arm64-reg-num rd)))))))
    ((or (string=? mnem "movz") (string=? mnem "movn") (string=? mnem "movk"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (sf (arm64-reg-sf rd))
            (imm (arm64-parse-imm (cadr ops)))
            (shift (if (and (>= (length ops) 3)
                            (string-starts-with? (arm64-downcase (arm64-trim (caddr ops))) "lsl"))
                       (arm64-parse-imm (substring (arm64-trim (caddr ops)) 3 (string-length (arm64-trim (caddr ops)))))
                       0)))
       (arm64-check-unsigned-range! imm 65535 "movz/movn/movk imm16")
       (if (or (not (integer? shift))
               (not (= (modulo shift 16) 0))
               (< shift 0)
               (> shift (if (= sf 1) 48 16)))
           (arm64-asm-error "AArch64 assembler: invalid movz/movn/movk shift (CWE-190/681)" shift))
       (let ((hw (quotient shift 16)))
         (cond
           ((string=? mnem "movz") (list (vector 'insn (arm64-enc-movz sf hw imm (arm64-reg-num rd)))))
           ((string=? mnem "movn") (list (vector 'insn (arm64-enc-movn sf hw imm (arm64-reg-num rd)))))
           (else (list (vector 'insn (arm64-enc-movk sf hw imm (arm64-reg-num rd)))))))))
    ((string=? mnem "cset")
     (let* ((rd (arm64-parse-reg (car ops)))
            (sf (arm64-reg-sf rd))
            (cc (arm64-cond-code (cadr ops))))
       (if (not cc)
           (arm64-asm-error "AArch64 assembler: unknown cset cond" (cadr ops))
           ;; CSINC Rd, XZR, XZR, invert(cond)
           (let ((inv (if (= (modulo cc 2) 0) (+ cc 1) (- cc 1))))
             (list (vector 'insn (+ (+ (arm64-shl sf 31) 446629856) ; 0x1A9F07E0 | sf<<31 | inv<<12 | Rd
                                    (+ (arm64-shl inv 12) (arm64-reg-num rd)))))))))

    ;; mov / movz / movn / movk (incl. NEON mov vD.16b, vN.16b & mov dD, vN.d[idx])
    ((and (string=? mnem "mov") (pair? ops) (arm64-parse-vreg (car ops)))
     (let* ((vd (arm64-parse-vreg (car ops)))
            (vn (arm64-parse-vreg (cadr ops))))
       (if (and vn (eq? (cadr vd) '16b) (eq? (cadr vn) '16b))
           ;; ORR vD.16b, vN.16b, vN.16b
           (list (vector 'insn (+ 1319115776 (+ (arm64-shl (car vn) 16) (+ (arm64-shl (car vn) 5) (car vd))))))
           (arm64-asm-error "AArch64 assembler: bad NEON mov operands" ops))))
    ((and (string=? mnem "mov") (>= (length ops) 2) (arm64-parse-vreg (cadr ops)))
     (let* ((rd (arm64-parse-reg (car ops)))
            (vn (arm64-parse-vreg (cadr ops))))
       (if (and rd (eq? (arm64-reg-kind rd) 'd) (eq? (cadr vn) 'd) (integer? (caddr vn)))
           (let ((base (if (= (caddr vn) 0) 1577583616 1578632192)))
             (list (vector 'insn (+ base (+ (arm64-shl (car vn) 5) (arm64-reg-num rd))))))
           (arm64-asm-error "AArch64 assembler: bad NEON element mov operands" ops))))
    ((string=? mnem "ins")
     (let* ((vd (arm64-parse-vreg (car ops)))
            (vn (arm64-parse-vreg (cadr ops))))
       (if (and vd vn (eq? (cadr vd) 'd) (integer? (caddr vd)) (eq? (cadr vn) 'd) (equal? (caddr vn) 0))
           (let ((base (if (= (caddr vd) 0) 1846019072 1847067648)))
             (list (vector 'insn (+ base (+ (arm64-shl (car vn) 5) (car vd))))))
           (arm64-asm-error "AArch64 assembler: bad NEON ins operands" ops))))
    ((string=? mnem "dup")
     (let* ((vd (arm64-parse-vreg (car ops)))
            (rn (arm64-parse-reg (cadr ops))))
       (cond
         ((and vd rn (eq? (cadr vd) '4s) (eq? (arm64-reg-kind rn) 'w))
          (list (vector 'insn (+ 1308888064 (+ (arm64-shl (arm64-reg-num rn) 5) (car vd))))))
         ((and vd rn (eq? (cadr vd) '2d) (eq? (arm64-reg-kind rn) 'x))
          (list (vector 'insn (+ 1309150208 (+ (arm64-shl (arm64-reg-num rn) 5) (car vd))))))
         (else (arm64-asm-error "AArch64 assembler: bad NEON dup operands" ops)))))
    ((string=? mnem "mov")
     (let* ((rd (arm64-parse-reg (car ops)))
            (sf (arm64-reg-sf rd))
            (rm (arm64-parse-reg (cadr ops)))
            (imm (arm64-parse-imm (cadr ops))))
       (cond
         (rm
          (if (or (arm64-reg-sp? rd) (arm64-reg-sp? rm))
              (list (vector 'insn (arm64-enc-addsub-imm sf 0 0 (arm64-reg-num rd) (arm64-reg-num rm) 0)))
              (list (vector 'insn (arm64-enc-logic-reg sf 1 (arm64-reg-num rd) 31 (arm64-reg-num rm) 0)))))
         (imm
          (if (= sf 1)
              (map (lambda (w) (vector 'insn w)) (arm64-enc-load-imm64 (arm64-reg-num rd) imm))
              (let ((u (arm64-u32 imm)))
                (cond
                  ((<= u 65535) (list (vector 'insn (arm64-enc-movz 0 0 u (arm64-reg-num rd)))))
                  ((<= (- 4294967295 u) 65535)
                   (list (vector 'insn (arm64-enc-movn 0 0 (- 4294967295 u) (arm64-reg-num rd)))))
                  (else
                   (list (vector 'insn (arm64-enc-movz 0 0 (modulo u 65536) (arm64-reg-num rd)))
                         (vector 'insn (arm64-enc-movk 0 1 (quotient u 65536) (arm64-reg-num rd)))))))))
         (else
          (arm64-asm-error "AArch64 assembler: bad mov operands" ops)))))

    ;; Logical: and / orr / eor (incl. NEON v*.16b)
    ((and (or (string=? mnem "and") (string=? mnem "orr") (string=? mnem "eor"))
          (pair? ops) (arm64-parse-vreg (car ops)))
     (let* ((vd (arm64-parse-vreg (car ops)))
            (vn (arm64-parse-vreg (cadr ops)))
            (vm (arm64-parse-vreg (caddr ops)))
            (base (cond ((string=? mnem "eor") 1847598080)
                        ((string=? mnem "and") 1310727168)
                        (else 1319115776))))
       (list (vector 'insn (+ base (+ (arm64-shl (car vm) 16) (+ (arm64-shl (car vn) 5) (car vd))))))))
    ((or (string=? mnem "and") (string=? mnem "orr") (string=? mnem "eor"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd))
            (opc (cond ((string=? mnem "and") 0) ((string=? mnem "orr") 1) (else 2)))
            (rm (arm64-parse-reg (caddr ops)))
            (imm (arm64-parse-imm (caddr ops))))
       (cond
         (rm (list (vector 'insn (arm64-enc-logic-reg sf opc (arm64-reg-num rd) (arm64-reg-num rn) (arm64-reg-num rm) 0))))
         (imm (list (vector 'insn (arm64-enc-logic-imm sf opc (arm64-reg-num rd) (arm64-reg-num rn) imm))))
         (else (arm64-asm-error "AArch64 assembler: bad logical operands" (list mnem ops))))))

    ;; Shifts: lsl / lsr / asr
    ((or (string=? mnem "lsl") (string=? mnem "lsr") (string=? mnem "asr"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd))
            (width (if (= sf 1) 64 32))
            (rm (arm64-parse-reg (caddr ops)))
            (imm (arm64-parse-imm (caddr ops))))
       (cond
         (rm
          (let ((op2 (cond ((string=? mnem "lsl") 8) ((string=? mnem "lsr") 9) (else 10))))
            ;; LSLV/LSRV/ASRV: sf<<31 | 0x1AC00000 | Rm<<16 | op2<<10 | Rn<<5 | Rd
            (list (vector 'insn (+ (+ (arm64-shl sf 31) 448790528)
                                   (+ (arm64-shl (arm64-reg-num rm) 16)
                                      (+ (arm64-shl op2 10)
                                         (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))))
         (imm
          (arm64-check-unsigned-range! imm (- width 1) "shift imm")
          (cond
            ((string=? mnem "lsl")
             (let ((immr (modulo (- width imm) width))
                   (imms (- (- width 1) imm)))
               (list (vector 'insn (arm64-enc-bfm sf 2 sf (arm64-reg-num rd) (arm64-reg-num rn) immr imms)))))
            ((string=? mnem "lsr")
             (list (vector 'insn (arm64-enc-bfm sf 2 sf (arm64-reg-num rd) (arm64-reg-num rn) imm (- width 1)))))
            (else
             (list (vector 'insn (arm64-enc-bfm sf 0 sf (arm64-reg-num rd) (arm64-reg-num rn) imm (- width 1)))))))
         (else (arm64-asm-error "AArch64 assembler: bad shift operands" (list mnem ops))))))

    ;; Multiply / Divide / Extend (incl. NEON mul v*.4s, madd)
    ((and (string=? mnem "mul") (pair? ops) (arm64-parse-vreg (car ops)))
     (let* ((vd (arm64-parse-vreg (car ops)))
            (vn (arm64-parse-vreg (cadr ops)))
            (vm (arm64-parse-vreg (caddr ops))))
       (if (eq? (cadr vd) '4s)
           (list (vector 'insn (+ 1319148544 (+ (arm64-shl (car vm) 16) (+ (arm64-shl (car vn) 5) (car vd))))))
           (arm64-asm-error "AArch64 assembler: unsupported NEON mul arrangement" ops))))
    ((string=? mnem "mul")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops)))
            (sf (arm64-reg-sf rd)))
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 452984832) ; 0x1B007C00 | Rm<<16 | 31<<10 | Rn<<5 | Rd
                              (+ 31744 (+ (arm64-shl (arm64-reg-num rm) 16)
                                          (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))))
    ((string=? mnem "madd")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops)))
            (ra (arm64-parse-reg (cadddr ops)))
            (sf (arm64-reg-sf rd)))
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 452984832) ; 0x1B000000 | Rm<<16 | Ra<<10 | Rn<<5 | Rd
                              (+ (arm64-shl (arm64-reg-num rm) 16)
                                 (+ (arm64-shl (arm64-reg-num ra) 10)
                                    (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))))
    ((string=? mnem "msub")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops)))
            (ra (arm64-parse-reg (cadddr ops)))
            (sf (arm64-reg-sf rd)))
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 453017600) ; 0x1B008000 | Rm<<16 | Ra<<10 | Rn<<5 | Rd
                              (+ (arm64-shl (arm64-reg-num rm) 16)
                                 (+ (arm64-shl (arm64-reg-num ra) 10)
                                    (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))))
    ((string=? mnem "smulh")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops))))
       (list (vector 'insn (+ 2604694528 (+ (arm64-shl (arm64-reg-num rm) 16) ; 0x9B407C00
                                            (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))))
    ((or (string=? mnem "sdiv") (string=? mnem "udiv"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops)))
            (sf (arm64-reg-sf rd))
            (op (if (string=? mnem "sdiv") 3072 2048))) ; 3<<10 / 2<<10
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 448790528) ; 0x1AC00800/0C00
                              (+ op (+ (arm64-shl (arm64-reg-num rm) 16)
                                       (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))))
    ((string=? mnem "sxtb")
     (let ((rd (arm64-parse-reg (car ops))) (rn (arm64-parse-reg (cadr ops))))
       (list (vector 'insn (arm64-enc-bfm (arm64-reg-sf rd) 0 (arm64-reg-sf rd) (arm64-reg-num rd) (arm64-reg-num rn) 0 7)))))
    ((string=? mnem "sxth")
     (let ((rd (arm64-parse-reg (car ops))) (rn (arm64-parse-reg (cadr ops))))
       (list (vector 'insn (arm64-enc-bfm (arm64-reg-sf rd) 0 (arm64-reg-sf rd) (arm64-reg-num rd) (arm64-reg-num rn) 0 15)))))
    ((string=? mnem "sxtw")
     (let ((rd (arm64-parse-reg (car ops))) (rn (arm64-parse-reg (cadr ops))))
       (list (vector 'insn (arm64-enc-bfm 1 0 1 (arm64-reg-num rd) (arm64-reg-num rn) 0 31)))))
    ((string=? mnem "uxtb")
     (let ((rd (arm64-parse-reg (car ops))) (rn (arm64-parse-reg (cadr ops))))
       (list (vector 'insn (arm64-enc-bfm 0 2 0 (arm64-reg-num rd) (arm64-reg-num rn) 0 7)))))
    ((string=? mnem "uxth")
     (let ((rd (arm64-parse-reg (car ops))) (rn (arm64-parse-reg (cadr ops))))
       (list (vector 'insn (arm64-enc-bfm 0 2 0 (arm64-reg-num rd) (arm64-reg-num rn) 0 15)))))
    ((or (string=? mnem "rbit") (string=? mnem "clz")
         (string=? mnem "rev16") (string=? mnem "rev32") (string=? mnem "rev"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd))
            (opc (cond
                   ((string=? mnem "rbit") 0)
                   ((string=? mnem "rev16") 1024)
                   ((string=? mnem "rev32") 2048)
                   ((string=? mnem "rev") (if (= sf 1) 3072 2048))
                   (else 4096))))
       (list (vector 'insn (+ (+ (arm64-shl sf 31) 1522532352) ; 0x5AC00000
                              (+ opc (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))))

    ;; Load / Store Pair
    ((or (string=? mnem "ldp") (string=? mnem "stp"))
     (let* ((is-load? (string=? mnem "ldp"))
            (rt (arm64-parse-reg (car ops)))
            (rt2 (arm64-parse-reg (cadr ops)))
            (mem (arm64-parse-mem (cddr ops)))
            (mode (vector-ref mem 1))
            (imm (vector-ref mem 2)))
       (list (vector 'insn (arm64-enc-pair is-load? mode (arm64-reg-sf rt)
                                           (arm64-reg-num rt) (arm64-reg-num rt2)
                                           (arm64-reg-num (vector-ref mem 0)) imm)))))

    ;; Loads & Stores (incl. ldr Rd, =imm64 and ldr Rd, =sym)
    ((let ((rt (and (pair? ops) (arm64-parse-reg (car ops)))))
       (and rt (arm64-ldst-info mnem (arm64-reg-kind rt))))
     (let* ((rt (arm64-parse-reg (car ops)))
            (info (arm64-ldst-info mnem (arm64-reg-kind rt)))
            (scale (car info))
            (uimm-opc (cadr info))
            (unsc-opc (caddr info))
            (pre-opc (cadddr info))
            (r4 (cddddr info))
            (post-opc (car r4))
            (reg-opc (cadr r4))
            (lo12-rel (caddr r4))
            (op1 (arm64-trim (cadr ops))))
       (cond
         ;; Pseudo-load: ldr Rd, =imm64 | =sym
         ((and (string=? mnem "ldr") (> (string-length op1) 1) (char=? (string-ref op1 0) #\=))
          (let* ((rhs (arm64-trim (substring op1 1 (string-length op1))))
                 (imm (arm64-parse-int-str rhs)))
            (if imm
                (map (lambda (w) (vector 'insn w)) (arm64-enc-load-imm64 (arm64-reg-num rt) imm))
                (let ((sa (arm64-parse-sym-addend rhs)))
                  (list (vector 'lit-pool (arm64-reg-num rt) (car sa) (cdr sa)))))))
         (else
          (let ((mem (arm64-parse-mem (cdr ops))))
            (if (not mem)
                (arm64-asm-error "AArch64 assembler: bad memory operand" (list mnem ops))
                (let ((rn (arm64-reg-num (vector-ref mem 0)))
                      (kind (vector-ref mem 1)))
                  (case kind
                    ((none)
                     (list (vector 'insn (arm64-enc-ldst-unsigned uimm-opc (arm64-reg-num rt) rn 0))))
                    ((imm)
                     (let ((imm (vector-ref mem 2)))
                       (cond
                         ((and (>= imm 0) (= (modulo imm scale) 0) (<= (quotient imm scale) 4095))
                          (list (vector 'insn (arm64-enc-ldst-unsigned uimm-opc (arm64-reg-num rt) rn (quotient imm scale)))))
                         ((and (>= imm -256) (<= imm 255))
                          (list (vector 'insn (arm64-enc-ldst-unscaled unsc-opc (arm64-reg-num rt) rn imm))))
                         (else
                          (arm64-asm-error "AArch64 assembler: load/store offset out of range (CWE-190/681)" (list mnem imm))))))
                    ((pre)
                     (list (vector 'insn (arm64-enc-ldst-prepost pre-opc (arm64-reg-num rt) rn (vector-ref mem 2)))))
                    ((post)
                     (list (vector 'insn (arm64-enc-ldst-prepost post-opc (arm64-reg-num rt) rn (vector-ref mem 2)))))
                    ((lo12)
                     (list (vector 'reloc (+ uimm-opc (+ (arm64-shl rn 5) (arm64-reg-num rt)))
                                   lo12-rel (vector-ref mem 2) (vector-ref mem 3))))
                    ((got-lo12)
                     (list (vector 'reloc (+ uimm-opc (+ (arm64-shl rn 5) (arm64-reg-num rt)))
                                   312 (vector-ref mem 2) (vector-ref mem 3))))
                    ((gottprel-lo12)
                     (list (vector 'reloc (+ uimm-opc (+ (arm64-shl rn 5) (arm64-reg-num rt)))
                                   542 (vector-ref mem 2) (vector-ref mem 3))))
                    ((tlsdesc-lo12)
                     (list (vector 'reloc (+ uimm-opc (+ (arm64-shl rn 5) (arm64-reg-num rt)))
                                   563 (vector-ref mem 2) (vector-ref mem 3))))
                    ((reg)
                     (let ((rm (arm64-reg-num (vector-ref mem 2)))
                           (s-bit (if (= (vector-ref mem 4) 1) 1 0)))
                       (list (vector 'insn (arm64-enc-ldst-reg reg-opc (arm64-reg-num rt) rn rm s-bit)))))
                    (else
                     (arm64-asm-error "AArch64 assembler: unsupported addressing mode" (list mnem ops)))))))))))

    ;; Scalar Floating Point
    ((string=? mnem "fmov")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (dk (arm64-reg-kind rd))
            (sk (arm64-reg-kind rn)))
       (cond
         ((and (eq? dk 'd) (eq? sk 'd))
          (list (vector 'insn (+ 509624320 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E604000
         ((and (eq? dk 's) (eq? sk 's))
          (list (vector 'insn (+ 505430016 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E204000
         ((and (eq? dk 'd) (eq? sk 'x))
          (list (vector 'insn (+ 2657550336 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x9E670000
         ((and (eq? dk 'x) (eq? sk 'd))
          (list (vector 'insn (+ 2657484800 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x9E660000
         ((and (eq? dk 's) (eq? sk 'w))
          (list (vector 'insn (+ 505872384 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E270000
         ((and (eq? dk 'w) (eq? sk 's))
          (list (vector 'insn (+ 505806848 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E260000
         (else (arm64-asm-error "AArch64 assembler: unsupported fmov operands" ops)))))
    ((and (or (string=? mnem "fadd") (string=? mnem "fsub") (string=? mnem "fmul") (string=? mnem "fdiv"))
          (pair? ops) (arm64-parse-vreg (car ops)))
     (let* ((vd (arm64-parse-vreg (car ops)))
            (vn (arm64-parse-vreg (cadr ops)))
            (vm (arm64-parse-vreg (caddr ops)))
            (base (cond ((string=? mnem "fadd") 1314968576)
                        ((string=? mnem "fsub") 1323357184)
                        ((string=? mnem "fmul") 1851841536)
                        (else 1851849728))))
       (list (vector 'insn (+ base (+ (arm64-shl (car vm) 16) (+ (arm64-shl (car vn) 5) (car vd))))))))
    ((or (string=? mnem "fadd") (string=? mnem "fsub") (string=? mnem "fmul") (string=? mnem "fdiv"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (rm (arm64-parse-reg (caddr ops)))
            (ft (if (eq? (arm64-reg-kind rd) 'd) 4194304 0))
            (op (cond ((string=? mnem "fadd") 505423872)  ; 0x1E202800
                      ((string=? mnem "fsub") 505427968)  ; 0x1E203800
                      ((string=? mnem "fmul") 505415680)  ; 0x1E200800
                      (else 505419776))))                 ; 0x1E201800
       (list (vector 'insn (+ (+ op ft)
                              (+ (arm64-shl (arm64-reg-num rm) 16)
                                 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))))
    ((string=? mnem "fneg")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (ft (if (eq? (arm64-reg-kind rd) 'd) 4194304 0)))
       (list (vector 'insn (+ (+ 505495552 ft) ; 0x1E214000
                              (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))))
    ((string=? mnem "fcmp")
     (let* ((rn (arm64-parse-reg (car ops)))
            (ft (if (eq? (arm64-reg-kind rn) 'd) 4194304 0))
            (rm (arm64-parse-reg (cadr ops))))
       (if rm
           (list (vector 'insn (+ (+ 505421824 ft) ; 0x1E202000
                                  (+ (arm64-shl (arm64-reg-num rm) 16) (arm64-shl (arm64-reg-num rn) 5)))))
           (list (vector 'insn (+ (+ 505421832 ft) ; 0x1E202008 (fcmp rn, #0.0)
                                  (arm64-shl (arm64-reg-num rn) 5)))))))
    ((string=? mnem "fcvt")
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops))))
       (cond
         ((and (eq? (arm64-reg-kind rd) 'd) (eq? (arm64-reg-kind rn) 's))
          (list (vector 'insn (+ 505593856 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E22C000
         ((and (eq? (arm64-reg-kind rd) 's) (eq? (arm64-reg-kind rn) 'd))
          (list (vector 'insn (+ 509755392 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd)))))) ; 0x1E624000
         (else (arm64-asm-error "AArch64 assembler: unsupported fcvt operands" ops)))))
    ((or (string=? mnem "scvtf") (string=? mnem "ucvtf"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rn))
            (ft (if (eq? (arm64-reg-kind rd) 'd) 4194304 0))
            (op (if (string=? mnem "scvtf") 505544704 505610240))) ; 0x1E220000 / 0x1E230000
       (list (vector 'insn (+ (+ op ft)
                              (+ (arm64-shl sf 31)
                                 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))))
    ((or (string=? mnem "fcvtzs") (string=? mnem "fcvtzu"))
     (let* ((rd (arm64-parse-reg (car ops)))
            (rn (arm64-parse-reg (cadr ops)))
            (sf (arm64-reg-sf rd))
            (ft (if (eq? (arm64-reg-kind rn) 'd) 4194304 0))
            (op (if (string=? mnem "fcvtzs") 506986496 507052032))) ; 0x1E380000 / 0x1E390000
       (list (vector 'insn (+ (+ op ft)
                              (+ (arm64-shl sf 31)
                                 (+ (arm64-shl (arm64-reg-num rn) 5) (arm64-reg-num rd))))))))
    (else
     (arm64-asm-error "AArch64 assembler: unsupported instruction" (list mnem ops)))))

;;; -----------------------------------------------------------------------
;;; 8. Two-Pass Assembler Core (ET_EXEC Direct & ET_REL Relocatable)
;;; -----------------------------------------------------------------------

(define (arm64-parse-string-literal s null-term?)
  (let* ((t (arm64-trim s))
         (n (string-length t))
         (inner (if (and (>= n 2) (char=? (string-ref t 0) #\") (char=? (string-ref t (- n 1)) #\"))
                    (substring t 1 (- n 1))
                    t))
         (ilen (string-length inner)))
    (let loop ((i 0) (acc '()))
      (if (>= i ilen)
          (reverse (if null-term? (cons 0 acc) acc))
          (let ((c (string-ref inner i)))
            (if (and (char=? c #\\) (< (+ i 1) ilen))
                (let ((nx (string-ref inner (+ i 1))))
                  (cond
                    ((char=? nx #\n) (loop (+ i 2) (cons 10 acc)))
                    ((char=? nx #\t) (loop (+ i 2) (cons 9 acc)))
                    ((char=? nx #\r) (loop (+ i 2) (cons 13 acc)))
                    ((char=? nx #\\) (loop (+ i 2) (cons 92 acc)))
                    ((char=? nx #\") (loop (+ i 2) (cons 34 acc)))
                    ((char=? nx #\0) (loop (+ i 2) (cons 0 acc)))
                    (else (loop (+ i 2) (cons (char->integer nx) acc)))))
                (loop (+ i 1) (cons (char->integer c) acc))))))))

(define (arm64-align-up val align)
  (if (<= align 1)
      val
      (let ((rem (modulo val align)))
        (if (= rem 0) val (+ val (- align rem))))))

(define (arm64-copy-ops! bv ops)
  (let loop ((xs (reverse ops)) (off 0))
    (if (pair? xs)
        (let ((op (car xs)))
          (cond
            ((and (pair? op) (eq? (car op) 'pad-zero))
             (loop (cdr xs) (+ off (cdr op))))
            ((and (pair? op) (eq? (car op) 'pad-nop))
             (let fill ((k 0) (cnt (cdr op)))
               (if (< k cnt)
                   (begin
                     (elf64-set-u32-le! bv (+ off k) (arm64-enc-nop))
                     (fill (+ k 4) cnt))
                   (loop (cdr xs) (+ off cnt)))))
            (else
             (let copy ((bs op) (p off))
               (if (null? bs)
                   (loop (cdr xs) p)
                   (begin
                     (bytevector-u8-set! bv p (car bs))
                     (copy (cdr bs) (+ p 1)))))))))))

(define (arm64-parse-sym-diff s)
  ;; Parses "symA - symB" (excluding negative integers or single symbols). Returns (cons symA symB) or #f.
  (let* ((t (arm64-trim s))
         (n (string-length t)))
    (let loop ((i 1))
      (cond
        ((>= i n) #f)
        ((and (char=? (string-ref t i) #\-)
              (let ((prev (string-ref t (- i 1))))
                (or (char=? prev #\space) (char=? prev #\tab))))
         (let ((lhs (arm64-trim (substring t 0 i)))
               (rhs (arm64-trim (substring t (+ i 1) n))))
           (if (and (> (string-length lhs) 0)
                    (> (string-length rhs) 0)
                    (not (arm64-parse-int-str lhs))
                    (not (arm64-parse-int-str rhs)))
               (cons lhs rhs)
               #f)))
        (else (loop (+ i 1)))))))

(define (arm64-resolve-aliases! aliases sym-map sym-table-add!)
  ;; Build alias->target map for cycle detection (CWE-835)
  (let ((amap (make-symbol-map 256)))
    (for-each (lambda (p) (symbol-map-set! amap (car p) (cdr p))) aliases)
    (let resolve-one ((alias (if (pair? aliases) (caar aliases) #f)) (rest aliases))
      (if (pair? rest)
          (let* ((a (caar rest))
                 (t (cdar rest))
                 (target-val
                  (let walk ((cur t) (visited (list a)))
                    (if (member cur visited)
                        (arm64-asm-error "AArch64 assembler: cyclic .set/.equiv alias (CWE-835)" (list a cur))
                        (let ((next-alias (symbol-map-get amap cur)))
                          (if next-alias
                              (walk (cdr next-alias) (cons cur visited))
                              (let ((hit (symbol-map-get sym-map cur)))
                                (if hit
                                    (cdr hit)
                                    (arm64-asm-error "AArch64 assembler: unresolved .set/.equiv alias target" (list a cur))))))))))
            (symbol-map-set! sym-map a target-val)
            (sym-table-add! a target-val)
            (resolve-one #f (cdr rest)))))))

(define (%assemble-aarch64-core raw-lines relocatable?)
  (let* ((lines (arm64-expand-numeric-local-labels raw-lines))
         (sym-map (make-symbol-map 4096))
         (sym-table-box (vector '()))
         (aliases-box (vector '()))
         (prel32-box (vector '()))
         (globl-box (vector '()))
         (weak-box (vector '()))
         (types-box (vector '()))
         (globl-map (make-symbol-map 1024))
         (weak-map (make-symbol-map 256))
         (types-map (make-symbol-map 1024))
         (relocs-box (vector '()))       ; (sec patch-off sym r-type addend)
         (lit-count-box (vector 0))
         (sec-ops (vector '() '() '() '() '() '() '() '() '()))
         ;; 0:text 1:rodata 2:data 3:bss 4:init_array 5:proteus_globals_sec 6:proteus_symtab_sec 7:tdata 8:tbss
         (sec-lens (vector 0 0 0 0 0 0 0 0 0))
         (sec-idx (lambda (s)
                    (case s
                      ((text) 0) ((rodata) 1) ((data) 2) ((bss) 3)
                      ((init_array) 4) ((proteus_globals_sec) 5) ((proteus_symtab_sec) 6)
                      ((tdata) 7) ((tbss) 8)
                      (else 0))))
         (add-bytes! (lambda (s bs)
                       (let* ((idx (sec-idx s))
                              (blen (length bs))
                              (next (+ (vector-ref sec-lens idx) blen)))
                         (if (> next *arm64-max-section-size*)
                             (arm64-asm-error "AArch64 assembler: section size limit exceeded (CWE-400)" (list s next)))
                         (if (and (not (eq? s 'bss)) (not (eq? s 'tbss)))
                             (vector-set! sec-ops idx (cons bs (vector-ref sec-ops idx))))
                         (vector-set! sec-lens idx next))))
         (add-pad! (lambda (s pad)
                     (if (> pad 0)
                         (let* ((idx (sec-idx s))
                                (next (+ (vector-ref sec-lens idx) pad)))
                           (if (> next *arm64-max-section-size*)
                               (arm64-asm-error "AArch64 assembler: section size limit exceeded (CWE-400)" (list s next)))
                           (if (eq? s 'text)
                               (if (= (modulo pad 4) 0)
                                   (vector-set! sec-ops idx (cons (cons 'pad-nop pad) (vector-ref sec-ops idx)))
                                   (vector-set! sec-ops idx (cons (cons 'pad-zero pad) (vector-ref sec-ops idx))))
                               (if (and (not (eq? s 'bss)) (not (eq? s 'tbss)))
                                   (vector-set! sec-ops idx (cons (cons 'pad-zero pad) (vector-ref sec-ops idx)))))
                           (vector-set! sec-lens idx next)))))
         (emit-items! (lambda (items)
                        (let lp ((xs items))
                          (if (pair? xs)
                              (let ((it (car xs)))
                                (case (vector-ref it 0)
                                  ((insn)
                                   (add-bytes! 'text (arm64-u32->bytes (vector-ref it 1))))
                                  ((reloc)
                                   (let ((off (vector-ref sec-lens 0)))
                                     (vector-set! relocs-box 0
                                                  (cons (list 'text off (vector-ref it 3) (vector-ref it 2) (vector-ref it 4))
                                                        (vector-ref relocs-box 0)))
                                     (add-bytes! 'text (arm64-u32->bytes (vector-ref it 1)))))
                                  ((lit-pool)
                                   (let* ((rd (vector-ref it 1))
                                          (sym (vector-ref it 2))
                                          (addend (vector-ref it 3))
                                          (lid (vector-ref lit-count-box 0))
                                          (_c (vector-set! lit-count-box 0 (+ lid 1)))
                                          (lbl (string-append ".L_arm_lit_" (number->string lid)))
                                          ;; Emit 8-byte aligned literal slot into .rodata
                                          (rlen (vector-ref sec-lens 1))
                                          (rpad (- (arm64-align-up rlen 8) rlen))
                                          (_rp (add-pad! 'rodata rpad))
                                          (roff (vector-ref sec-lens 1))
                                          (scell (cons lbl (list 'rodata roff))))
                                     (symbol-map-set! sym-map lbl (list 'rodata roff))
                                     (vector-set! sym-table-box 0 (cons scell (vector-ref sym-table-box 0)))
                                     (vector-set! relocs-box 0
                                                  (cons (list 'rodata roff sym 257 addend) (vector-ref relocs-box 0)))
                                     (add-bytes! 'rodata '(0 0 0 0 0 0 0 0))
                                     ;; adrp rd, lbl ; ldr rd, [rd, :lo12:lbl]
                                     (let ((off1 (vector-ref sec-lens 0)))
                                       (vector-set! relocs-box 0 (cons (list 'text off1 lbl 275 0) (vector-ref relocs-box 0)))
                                       (add-bytes! 'text (arm64-u32->bytes (+ 2415919104 rd))))
                                     (let ((off2 (vector-ref sec-lens 0)))
                                       (vector-set! relocs-box 0 (cons (list 'text off2 lbl 286 0) (vector-ref relocs-box 0)))
                                       (add-bytes! 'text (arm64-u32->bytes (+ 4181721088 (+ (arm64-shl rd 5) rd))))))))
                                (lp (cdr xs))))))))
    ;; Pass 1: parse all lines & emit raw section byte lists + relocations
    (let pass1 ((xs lines) (cur-sec 'text))
      (if (pair? xs)
          (let* ((clean (arm64-trim (arm64-strip-comment (car xs))))
                 (n (string-length clean)))
            (if (= n 0)
                (pass1 (cdr xs) cur-sec)
                ;; Check for label prefix
                (let ((colon (let fl ((i 0))
                               (cond ((>= i n) -1)
                                     ((char=? (string-ref clean i) #\") -1)
                                     ((char=? (string-ref clean i) #\:) i)
                                     ((or (char=? (string-ref clean i) #\space) (char=? (string-ref clean i) #\tab)) -1)
                                     (else (fl (+ i 1)))))))
                  (if (> colon 0)
                      (let* ((lbl (arm64-trim (substring clean 0 colon)))
                             (rest (arm64-trim (substring clean (+ colon 1) n)))
                             (off (vector-ref sec-lens (sec-idx cur-sec)))
                             (scell (cons lbl (list cur-sec off))))
                        (symbol-map-set! sym-map lbl (list cur-sec off))
                        (vector-set! sym-table-box 0 (cons scell (vector-ref sym-table-box 0)))
                        (if (> (string-length rest) 0)
                            (pass1 (cons rest (cdr xs)) cur-sec)
                            (pass1 (cdr xs) cur-sec)))
                      (let* ((sp (arm64-split-first-ws clean))
                             (first (arm64-downcase (car sp)))
                             (rest (cdr sp)))
                        (cond
                          ((string=? first ".text") (pass1 (cdr xs) 'text))
                          ((string=? first ".rodata") (pass1 (cdr xs) 'rodata))
                          ((string=? first ".data") (pass1 (cdr xs) 'data))
                          ((string=? first ".bss") (pass1 (cdr xs) 'bss))
                          ((string=? first ".section")
                           (let* ((ops (arm64-split-operands rest))
                                  (sn (if (pair? ops) (car ops) ".text"))
                                  (sn2 (if (and (>= (string-length sn) 2) (char=? (string-ref sn 0) #\"))
                                           (substring sn 1 (- (string-length sn) 1))
                                           sn)))
                             (cond
                               ((or (string=? sn2 ".text") (string-starts-with? sn2 ".text."))
                                (pass1 (cdr xs) 'text))
                               ((or (string=? sn2 ".rodata") (string-starts-with? sn2 ".rodata."))
                                (pass1 (cdr xs) 'rodata))
                               ((or (string=? sn2 ".data") (string-starts-with? sn2 ".data."))
                                (pass1 (cdr xs) 'data))
                               ((or (string=? sn2 ".bss") (string-starts-with? sn2 ".bss."))
                                (pass1 (cdr xs) 'bss))
                               ((or (string=? sn2 ".tdata") (string-starts-with? sn2 ".tdata."))
                                (pass1 (cdr xs) 'tdata))
                               ((or (string=? sn2 ".tbss") (string-starts-with? sn2 ".tbss."))
                                (pass1 (cdr xs) 'tbss))
                               ((string-starts-with? sn2 ".init_array")
                                (pass1 (cdr xs) 'init_array))
                               ((string=? sn2 "proteus_globals_sec")
                                (pass1 (cdr xs) 'proteus_globals_sec))
                               ((string=? sn2 "proteus_symtab_sec")
                                (pass1 (cdr xs) 'proteus_symtab_sec))
                               (else (pass1 (cdr xs) cur-sec)))))
                          ((or (string=? first ".globl") (string=? first ".global"))
                           (for-each (lambda (s)
                                       (let ((t (arm64-trim s)))
                                         (if (not (symbol-map-contains? globl-map t))
                                             (begin
                                               (symbol-map-set! globl-map t #t)
                                               (vector-set! globl-box 0 (cons t (vector-ref globl-box 0)))))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((string=? first ".weak")
                           (for-each (lambda (s)
                                       (let ((t (arm64-trim s)))
                                         (if (not (symbol-map-contains? weak-map t))
                                             (begin
                                               (symbol-map-set! weak-map t #t)
                                               (vector-set! weak-box 0 (cons t (vector-ref weak-box 0)))))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".set") (string=? first ".equiv") (string=? first ".equ"))
                           (let ((ops (arm64-split-operands rest)))
                             (if (>= (length ops) 2)
                                 (let ((a (arm64-trim (car ops)))
                                       (t (arm64-trim (cadr ops))))
                                   (vector-set! aliases-box 0 (cons (cons a t) (vector-ref aliases-box 0))))
                                 (arm64-asm-error "AArch64 assembler: malformed .set/.equiv directive" rest)))
                           (pass1 (cdr xs) cur-sec))
                          ((string=? first ".type")
                           (let ((ops (arm64-split-operands rest)))
                             (if (>= (length ops) 2)
                                 (let* ((sym (arm64-trim (car ops)))
                                        (tt (arm64-downcase (arm64-trim (cadr ops))))
                                        (stt (cond ((or (string=? tt "%function") (string=? tt "@function")) 2)
                                                   ((or (string=? tt "%object") (string=? tt "@object")) 1)
                                                   ((or (string=? tt "%tls_object") (string=? tt "@tls_object")) 6)
                                                   (else 0))))
                                   (symbol-map-set! types-map sym stt)
                                   (vector-set! types-box 0 (cons (cons sym stt) (vector-ref types-box 0))))))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".align") (string=? first ".p2align") (string=? first ".balign"))
                           (let* ((ops (arm64-split-operands rest))
                                  (raw (if (pair? ops) (arm64-parse-int-str (car ops)) 0))
                                  (align (if (string=? first ".balign")
                                             (if (and raw (> raw 0)) raw 1)
                                             (if (and raw (>= raw 0) (<= raw 16))
                                                 (arm64-pow2 raw)
                                                 (arm64-asm-error "AArch64 assembler: alignment exponent out of bounds (CWE-400)" raw)))))
                             (if (> align *arm64-max-align*)
                                 (arm64-asm-error "AArch64 assembler: alignment exceeds 64KB cap (CWE-400)" align))
                             (let* ((cur-len (vector-ref sec-lens (sec-idx cur-sec)))
                                    (pad (- (arm64-align-up cur-len align) cur-len)))
                               (add-pad! cur-sec pad)))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".asciz") (string=? first ".string") (string=? first ".ascii"))
                           (add-bytes! cur-sec (arm64-parse-string-literal rest (not (string=? first ".ascii"))))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".quad") (string=? first ".xword") (string=? first ".8byte"))
                           (for-each (lambda (g)
                                       (let ((iv (arm64-parse-int-str g)))
                                         (if iv
                                             (add-bytes! cur-sec (arm64-s64->bytes iv))
                                             (let ((sa (arm64-parse-sym-addend g))
                                                   (off (vector-ref sec-lens (sec-idx cur-sec))))
                                               (vector-set! relocs-box 0
                                                            (cons (list cur-sec off (car sa) 257 (cdr sa))
                                                                  (vector-ref relocs-box 0)))
                                               (add-bytes! cur-sec '(0 0 0 0 0 0 0 0))))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".word") (string=? first ".long") (string=? first ".4byte"))
                           (for-each (lambda (g)
                                       (let ((diff (arm64-parse-sym-diff g))
                                             (iv (arm64-parse-int-str g)))
                                         (cond
                                           (diff
                                            (let ((off (vector-ref sec-lens (sec-idx cur-sec))))
                                              (vector-set! prel32-box 0
                                                           (cons (list cur-sec off (car diff) (cdr diff))
                                                                 (vector-ref prel32-box 0)))
                                              (add-bytes! cur-sec '(0 0 0 0))))
                                           (iv
                                            (add-bytes! cur-sec (arm64-u32-le->bytes iv)))
                                           (else
                                            (let ((sa (arm64-parse-sym-addend g))
                                                  (off (vector-ref sec-lens (sec-idx cur-sec))))
                                              (vector-set! relocs-box 0
                                                           (cons (list cur-sec off (car sa) 261 (cdr sa))
                                                                 (vector-ref relocs-box 0)))
                                              (add-bytes! cur-sec '(0 0 0 0)))))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".short") (string=? first ".hword") (string=? first ".2byte"))
                           (for-each (lambda (g)
                                       (let ((iv (arm64-parse-int-str g)))
                                         (add-bytes! cur-sec (arm64-u16->bytes (if iv iv 0)))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((string=? first ".byte")
                           (for-each (lambda (g)
                                       (let ((iv (arm64-parse-int-str g)))
                                         (add-bytes! cur-sec (list (modulo (if iv iv 0) 256)))))
                                     (arm64-split-operands rest))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".zero") (string=? first ".space"))
                           (let* ((ops (arm64-split-operands rest))
                                  (cnt (if (pair? ops) (arm64-parse-int-str (car ops)) 0)))
                             (if (or (not cnt) (< cnt 0) (> cnt *arm64-max-section-size*))
                                 (arm64-asm-error "AArch64 assembler: .zero/.space size out of bounds (CWE-400)" cnt))
                             (add-pad! cur-sec cnt))
                           (pass1 (cdr xs) cur-sec))
                          ((string=? first ".tlsdesccall")
                           (let ((sym (arm64-trim rest)))
                             (if (> (string-length sym) 0)
                                 (vector-set! relocs-box 0
                                              (cons (list 'text (vector-ref sec-lens 0) sym 569 0)
                                                    (vector-ref relocs-box 0)))))
                           (pass1 (cdr xs) cur-sec))
                          ((or (string=? first ".size") (string=? first ".file") (string=? first ".loc")
                               (string=? first ".ident") (string=? first ".arch"))
                           (pass1 (cdr xs) cur-sec))
                          (else
                           ;; Instruction: enforce 4-byte alignment in .text
                           (if (not (eq? cur-sec 'text))
                               (arm64-asm-error "AArch64 assembler: instruction outside .text section" first))
                           (let ((tlen (vector-ref sec-lens 0)))
                             (if (not (= (modulo tlen 4) 0))
                                 (add-pad! 'text (- 4 (modulo tlen 4)))))
                           (emit-items! (arm64-encode-instruction first (arm64-split-operands rest)))
                           (pass1 (cdr xs) cur-sec))))))))))
    ;; Resolve .set/.equiv aliases (CWE-835 cycle check) & deferred PREL32 diffs before Pass 2
    (arm64-resolve-aliases! (reverse (vector-ref aliases-box 0))
                            sym-map
                            (lambda (a v)
                              (vector-set! sym-table-box 0 (cons (cons a v) (vector-ref sym-table-box 0)))))
    (let resolve-prel ((ps (reverse (vector-ref prel32-box 0))))
      (if (pair? ps)
          (let* ((p (car ps))
                 (sec (car p))
                 (off (cadr p))
                 (sym-a (caddr p))
                 (sym-b (cadddr p))
                 (hit-b (symbol-map-get sym-map sym-b)))
            (if (not hit-b)
                (arm64-asm-error "AArch64 assembler: undefined base symbol in PREL32 diff" sym-b))
            (if (not (eq? (cadr hit-b) sec))
                (arm64-asm-error "AArch64 assembler: PREL32 base symbol in different section" (list sec sym-b)))
            (vector-set! relocs-box 0
                         (cons (list sec off sym-a 261 (- off (caddr hit-b)))
                               (vector-ref relocs-box 0)))
            (resolve-prel (cdr ps)))))
    ;; Pass 2: materialize section bytevectors
    (let* ((text-len (vector-ref sec-lens 0))
           (rodata-len (vector-ref sec-lens 1))
           (data-len (vector-ref sec-lens 2))
           (bss-len (vector-ref sec-lens 3))
           (init-len (vector-ref sec-lens 4))
           (globals-len (vector-ref sec-lens 5))
           (symtab-len (vector-ref sec-lens 6))
           (tdata-len (vector-ref sec-lens 7))
           (tbss-len (vector-ref sec-lens 8))
           (text-bv (make-bytevector text-len 0))
           (rodata-bv (make-bytevector rodata-len 0))
           (data-bv (make-bytevector data-len 0))
           (init-bv (make-bytevector init-len 0))
           (globals-bv (make-bytevector globals-len 0))
           (symtab-bv (make-bytevector symtab-len 0))
           (tdata-bv (make-bytevector tdata-len 0))
           (get-bv (lambda (s)
                     (case s
                       ((text) text-bv) ((rodata) rodata-bv) ((data) data-bv)
                       ((init_array) init-bv) ((proteus_globals_sec) globals-bv)
                       ((proteus_symtab_sec) symtab-bv) ((tdata) tdata-bv)
                       (else text-bv)))))
      (arm64-copy-ops! text-bv (vector-ref sec-ops 0))
      (arm64-copy-ops! rodata-bv (vector-ref sec-ops 1))
      (arm64-copy-ops! data-bv (vector-ref sec-ops 2))
      (arm64-copy-ops! init-bv (vector-ref sec-ops 4))
      (arm64-copy-ops! globals-bv (vector-ref sec-ops 5))
      (arm64-copy-ops! symtab-bv (vector-ref sec-ops 6))
      (arm64-copy-ops! tdata-bv (vector-ref sec-ops 7))
      (if relocatable?
          ;; Return ET_REL tuple compatible with build-elf64-relocatable-aarch64
          (let* ((tdata-shndx (if (> tdata-len 0) 8 #f))
                 (tbss-shndx  (if (> tbss-len 0) (if tdata-shndx 9 8) #f))
                 (extra-secs
                  (append
                   (if tdata-shndx (list (vector tdata-shndx ".tdata" 'data 1 1027 8 tdata-bv 0)) '())
                   (if tbss-shndx  (list (vector tbss-shndx  ".tbss"  'bss  8 1027 8 tbss-len 0)) '())))
                 (sec->shndx (lambda (s)
                               (case s
                                 ((text) 1) ((rodata) 2) ((data) 3) ((bss) 4)
                                 ((init_array) 5) ((proteus_globals_sec) 6)
                                 ((proteus_symtab_sec) 7)
                                 ((tdata) (if tdata-shndx tdata-shndx 3))
                                 ((tbss)  (if tbss-shndx tbss-shndx 4))
                                 (else 1))))
                 (norm-sym-table
                  (map (lambda (e)
                         (let ((s (cadr e)))
                           (if (or (eq? s 'tdata) (eq? s 'tbss))
                               (list (car e) (sec->shndx s) (caddr e))
                               e)))
                       (vector-ref sym-table-box 0)))
                 (rela-list
                  (let lp ((rs (reverse (vector-ref relocs-box 0))) (acc '()))
                    (if (null? rs)
                        (reverse acc)
                        (let* ((r (car rs))
                               (sec (car r))
                               (off (cadr r))
                               (sym (caddr r))
                               (rtype (cadddr r))
                               (addend (car (cddddr r)))
                               (keep-sym? (memq rtype '(311 312 541 542 549 550 551 562 563 564 569)))
                               (hit (symbol-map-get sym-map sym))
                               (exported? (or (symbol-map-contains? globl-map sym)
                                              (symbol-map-contains? weak-map sym))))
                          (if (and hit (not exported?) (not keep-sym?))
                              (let ((tsec (cadr hit))
                                    (toff (caddr hit)))
                                (lp (cdr rs)
                                    (cons (list sec off (sec->shndx tsec) rtype (+ toff addend)) acc)))
                              (lp (cdr rs)
                                  (cons (list sec off sym rtype addend) acc))))))))
            (list text-bv rodata-bv data-bv bss-len init-bv globals-bv
                  norm-sym-table
                  (reverse (vector-ref globl-box 0))
                  (reverse (vector-ref weak-box 0))
                  (vector-ref types-box 0)
                  rela-list
                  symtab-bv
                  extra-secs))
          ;; Direct standalone ET_EXEC resolution
          (let* ((text-file-off 176)
                 (base-vaddr 4194304)
                 (text-vaddr (+ base-vaddr text-file-off))
                 (rodata-off-in-seg (arm64-align-up (+ text-file-off text-len) 16))
                 (rodata-vaddr (+ base-vaddr rodata-off-in-seg))
                 (data-vaddr 6291456)
                 (bss-vaddr (+ data-vaddr data-len))
                 (sec-base (lambda (s)
                             (case s
                               ((text) text-vaddr)
                               ((rodata) rodata-vaddr)
                               ((data) data-vaddr)
                               ((bss) bss-vaddr)
                               (else data-vaddr))))
                 (entry-hit (symbol-map-get sym-map "_start"))
                 (entry-off (if entry-hit (caddr entry-hit) 0))
                 (pad-rodata (- rodata-off-in-seg (+ text-file-off text-len))))
            ;; Patch all relocations directly in memory BEFORE padding final-rodata
            (let ploop ((rs (reverse (vector-ref relocs-box 0))))
              (if (pair? rs)
                  (let* ((r (car rs))
                         (sec (car r))
                         (off (cadr r))
                         (sym (caddr r))
                         (rtype (cadddr r))
                         (addend (car (cddddr r)))
                         (tbv (get-bv sec))
                         (P (+ (sec-base sec) off))
                         (hit (symbol-map-get sym-map sym))
                         (S (cond
                              (hit (+ (sec-base (cadr hit)) (caddr hit)))
                              ((symbol-map-contains? weak-map sym) 0)
                              (else
                               (arm64-asm-error "AArch64 assembler: undefined symbol in direct ELF" sym)))))
                    (cond
                      ((= rtype 257)
                       (begin
                         (if (> (+ off 8) (bytevector-length tbv))
                             (arm64-asm-error "AArch64 assembler: ABS64 patch out of bounds (CWE-125)" off))
                         (elf64-set-s64-le! tbv off (+ S addend))))
                      ((= rtype 261) ;; R_AARCH64_PREL32
                       (let ((disp (- (+ S addend) P)))
                         (if (or (> (+ off 4) (bytevector-length tbv))
                                 (< disp -2147483648)
                                 (> disp 2147483647))
                             (arm64-asm-error "AArch64 assembler: PREL32 out of range or OOB (CWE-190/125)" (list sym disp)))
                         (elf64-set-u32-le! tbv off disp)))
                      (else
                       (begin
                         (if (or (not (= (modulo off 4) 0)) (> (+ off 4) (bytevector-length tbv)))
                             (arm64-asm-error "AArch64 assembler: insn patch misaligned/OOB (CWE-125)" off))
                         (let* ((old (elf64-get-u32-le tbv off))
                                (patched (arm64-patch-reloc-word old rtype S addend P)))
                           (elf64-set-u32-le! tbv off patched)))))
                    (ploop (cdr rs)))))
            (let ((final-rodata (if (> pad-rodata 0)
                                    (let ((nb (make-bytevector (+ pad-rodata rodata-len) 0)))
                                      (if (> rodata-len 0) (elf64-copy-bytes! nb pad-rodata rodata-bv 0 rodata-len))
                                      nb)
                                    rodata-bv)))
              (list text-bv final-rodata data-bv bss-len entry-off)))))))

(define (assemble-aarch64-lines raw-lines)
  (%assemble-aarch64-core raw-lines #f))

(define (assemble-aarch64-relocatable raw-lines)
  (%assemble-aarch64-core raw-lines #t))
