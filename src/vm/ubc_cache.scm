;;; =======================================================================
;;; Proteus Per-Library Bytecode Cache (.ubc lib v2 binary) & Fast SHA-256
;;; Conforms to Issue #1150 & CWE-22/CWE-59/CWE-125/CWE-345/CWE-377/CWE-400/CWE-502
;;; Zero dependencies on src/core/sbi.scm or Gauche (59-bit fixnum safe).
;;; =======================================================================

(define *ubc-lib-max-file-bytes* 16777216) ; 16 MiB hard cap (CWE-400)
(define *ubc-lib-max-source-bytes* 16777216) ; 16 MiB per .sld / include
(define *ubc-lib-hdr-size* 84) ; "UBCLIB02"(8) + opmax(4) + primcnt(4) + cnt(4) + key(32) + paysha(32)

(cond-expand
  ((or aarch64 arm64)
   (define *ubc-o-nofollow* 65536)
   (define *ubc-stat-mode-off* 16)
   (define *ubc-stat-size-off* 48))
  (else
   (define *ubc-o-nofollow* 131072)
   (define *ubc-stat-mode-off* 24)
   (define *ubc-stat-size-off* 48)))

;; O_WRONLY(1) | O_CREAT(64) | O_EXCL(128) = 193
(define *ubc-o-wronly-creat-excl* 193)
(define *ubc-o-nonblock* 2048)
(define *ubc-at-symlink-nofollow* 256)
(define *ubc-s-ifmt* 61440)
(define *ubc-s-ifreg* 32768)
(define *ubc-s-ifdir* 16384)

;;; -----------------------------------------------------------------------
;;; 1. Inline-Accelerated Pure-Scheme FIPS 180-4 SHA-256 (59-bit fixnum)
;;;    Uses ONLY inline LIR primitives (arithmetic-shift, bitwise-and,
;;;    bitwise-ior, +, -) — zero idiv / imul in SHA-256 hot loop (#1370).
;;; -----------------------------------------------------------------------

(define *ubc-sha256-k*
  (vector
   #x428a2f98 #x71374491 #xb5c0fbcf #xe9b5dba5
   #x3956c25b #x59f111f1 #x923f82a4 #xab1c5ed5
   #xd807aa98 #x12835b01 #x243185be #x550c7dc3
   #x72be5d74 #x80deb1fe #x9bdc06a7 #xc19bf174
   #xe49b69c1 #xefbe4786 #x0fc19dc6 #x240ca1cc
   #x2de92c6f #x4a7484aa #x5cb0a9dc #x76f988da
   #x983e5152 #xa831c66d #xb00327c8 #xbf597fc7
   #xc6e00bf3 #xd5a79147 #x06ca6351 #x14292967
   #x27b70a85 #x2e1b2138 #x4d2c6dfc #x53380d13
   #x650a7354 #x766a0abb #x81c2c92e #x92722c85
   #xa2bfe8a1 #xa81a664b #xc24b8b70 #xc76c51a3
   #xd192e819 #xd6990624 #xf40e3585 #x106aa070
   #x19a4c116 #x1e376c08 #x2748774c #x34b0bcb5
   #x391c0cb3 #x4ed8aa4a #x5b9cca4f #x682e6ff3
   #x748f82ee #x78a5636f #x84c87814 #x8cc70208
   #x90befffa #xa4506ceb #xbef9a3f7 #xc67178f2))

(define-syntax %ubc-u32-m
  (syntax-rules ()
    ((_ x) (bitwise-and x 4294967295))))

(define-syntax %ubc-xor32-m
  (syntax-rules ()
    ((_ a b)
     (bitwise-xor a b))))

(define-syntax %ubc-rotr-c
  (syntax-rules ()
    ((_ x rshift mask lshift)
     (bitwise-ior (arithmetic-shift x rshift)
                  (arithmetic-shift (bitwise-and x mask) lshift)))))

(define-syntax %ubc-u32-be-set-m!
  (syntax-rules ()
    ((_ bv off val)
     (let ((%uv (bitwise-and val 4294967295)))
       (bytevector-u8-set! bv off (bitwise-and (arithmetic-shift %uv -24) 255))
       (bytevector-u8-set! bv (+ off 1) (bitwise-and (arithmetic-shift %uv -16) 255))
       (bytevector-u8-set! bv (+ off 2) (bitwise-and (arithmetic-shift %uv -8) 255))
       (bytevector-u8-set! bv (+ off 3) (bitwise-and %uv 255))))))

(define *ubc-sha256-hook* (cons #f '()))

(define (ubc-set-sha256-hook! fn)
  (set-car! *ubc-sha256-hook* fn))

(define (ubc-sha256-bv src-bv)
  (let ((hk (car *ubc-sha256-hook*)))
    (if (procedure? hk)
        (hk src-bv)
        (let* ((len (bytevector-length src-bv))
               (bit-len (arithmetic-shift len 3))
               (rem (bitwise-and (+ len 9) 63))
               (pad-len (if (= rem 0) 0 (- 64 rem)))
               (total-len (+ (+ len 9) pad-len))
               (buf (make-bytevector total-len 0))
               (w (make-vector 64 0))
               (kvec *ubc-sha256-k*))
          (if (> len 0)
              (bytevector-copy-range! buf 0 src-bv 0 len))
          (bytevector-u8-set! buf len #x80)
          (%ubc-u32-be-set-m! buf (- total-len 8) (arithmetic-shift bit-len -32))
          (%ubc-u32-be-set-m! buf (- total-len 4) (bitwise-and bit-len 4294967295))
          (let block-loop ((boff 0)
                           (g0 #x6a09e667) (g1 #xbb67ae85) (g2 #x3c6ef372) (g3 #xa54ff53a)
                           (g4 #x510e527f) (g5 #x9b05688c) (g6 #x1f83d9ab) (g7 #x5be0cd19))
            (if (= boff total-len)
                (let ((out (make-bytevector 32 0)))
                  (%ubc-u32-be-set-m! out 0 g0)
                  (%ubc-u32-be-set-m! out 4 g1)
                  (%ubc-u32-be-set-m! out 8 g2)
                  (%ubc-u32-be-set-m! out 12 g3)
                  (%ubc-u32-be-set-m! out 16 g4)
                  (%ubc-u32-be-set-m! out 20 g5)
                  (%ubc-u32-be-set-m! out 24 g6)
                  (%ubc-u32-be-set-m! out 28 g7)
                  out)
                (begin
                  (let winit ((i 0))
                    (if (< i 16)
                        (let ((p (+ boff (arithmetic-shift i 2))))
                          (vector-set! w i
                            (bitwise-ior
                              (bitwise-ior (arithmetic-shift (bytevector-u8-ref buf p) 24)
                                           (arithmetic-shift (bytevector-u8-ref buf (+ p 1)) 16))
                              (bitwise-ior (arithmetic-shift (bytevector-u8-ref buf (+ p 2)) 8)
                                           (bytevector-u8-ref buf (+ p 3)))))
                          (winit (+ i 1)))))
                  (let wext ((i 16))
                    (if (< i 64)
                        (let* ((w15 (%ubc-u32-m (vector-ref w (- i 15))))
                               (w2 (%ubc-u32-m (vector-ref w (- i 2))))
                               (w16 (%ubc-u32-m (vector-ref w (- i 16))))
                               (w7 (%ubc-u32-m (vector-ref w (- i 7))))
                               (s0 (%ubc-xor32-m
                                    (%ubc-xor32-m (%ubc-rotr-c w15 -7 127 25)
                                                  (%ubc-rotr-c w15 -18 262143 14))
                                    (arithmetic-shift w15 -3)))
                               (s1 (%ubc-xor32-m
                                    (%ubc-xor32-m (%ubc-rotr-c w2 -17 131071 15)
                                                  (%ubc-rotr-c w2 -19 524287 13))
                                    (arithmetic-shift w2 -10)))
                               (v (%ubc-u32-m (+ (+ w16 s0) (+ w7 s1)))))
                          (vector-set! w i v)
                          (wext (+ i 1)))))
                  (let round ((i 0)
                              (a g0) (b g1) (c g2) (d g3)
                              (e g4) (f g5) (g g6) (h g7))
                    (if (= i 64)
                        (block-loop (+ boff 64)
                                    (%ubc-u32-m (+ g0 a)) (%ubc-u32-m (+ g1 b))
                                    (%ubc-u32-m (+ g2 c)) (%ubc-u32-m (+ g3 d))
                                    (%ubc-u32-m (+ g4 e)) (%ubc-u32-m (+ g5 f))
                                    (%ubc-u32-m (+ g6 g)) (%ubc-u32-m (+ g7 h)))
                        (let* ((ki (%ubc-u32-m (vector-ref kvec i)))
                               (wi (%ubc-u32-m (vector-ref w i)))
                               (big-s1 (%ubc-xor32-m
                                        (%ubc-xor32-m (%ubc-rotr-c e -6 63 26)
                                                      (%ubc-rotr-c e -11 2047 21))
                                        (%ubc-rotr-c e -25 33554431 7)))
                               (ch (bitwise-xor g (bitwise-and e (bitwise-xor f g))))
                               (t1 (%ubc-u32-m (+ (+ (+ h big-s1) (+ ch ki)) wi)))
                               (big-s0 (%ubc-xor32-m
                                        (%ubc-xor32-m (%ubc-rotr-c a -2 3 30)
                                                      (%ubc-rotr-c a -13 8191 19))
                                        (%ubc-rotr-c a -22 4194303 10)))
                               (maj (bitwise-ior (bitwise-and a b)
                                                 (bitwise-and (bitwise-xor a b) c)))
                               (t2 (%ubc-u32-m (+ big-s0 maj))))
                          (round (+ i 1)
                                 (%ubc-u32-m (+ t1 t2)) a b c
                                 (%ubc-u32-m (+ d t1)) e f g)))))))))))

(define (%ubc-hex-nibble n)
  (if (< n 10)
      (integer->char (+ 48 n))
      (integer->char (+ 87 n))))

(define (ubc-bytes->hex bv)
  (let* ((len (bytevector-length bv))
         (s (make-string (arithmetic-shift len 1))))
    (let loop ((i 0))
      (if (= i len)
          s
          (let ((b (bytevector-u8-ref bv i))
                (pos (arithmetic-shift i 1)))
            (string-set! s pos (%ubc-hex-nibble (arithmetic-shift b -4)))
            (string-set! s (+ pos 1) (%ubc-hex-nibble (bitwise-and b 15)))
            (loop (+ i 1)))))))

(define (ubc-sha256-hex bv)
  (ubc-bytes->hex (ubc-sha256-bv bv)))

(define (ubc-sha256-string-hex s)
  (ubc-sha256-hex (string->utf8-range s 0 (string-length s))))

(define (%ubc-hex64? s)
  (and (string? s)
       (= (string-length s) 64)
       (let loop ((i 0))
         (if (= i 64)
             #t
             (let ((c (char->integer (string-ref s i))))
               (if (or (and (>= c 48) (<= c 57))
                       (and (>= c 97) (<= c 102)))
                   (loop (+ i 1))
                   #f))))))

(define (%ubc-hex-val c)
  (if (<= c 57) (- c 48) (- c 87)))

(define (%ubc-hex64->bv s)
  (let ((out (make-bytevector 32 0)))
    (let loop ((i 0))
      (if (= i 32)
          out
          (let* ((p (arithmetic-shift i 1))
                 (hi (%ubc-hex-val (char->integer (string-ref s p))))
                 (lo (%ubc-hex-val (char->integer (string-ref s (+ p 1))))))
            (bytevector-u8-set! out i (bitwise-ior (arithmetic-shift hi 4) lo))
            (loop (+ i 1)))))))

(define (%ubc-bv-slice-eq? bv off expected-bv len)
  (let loop ((i 0))
    (cond
      ((= i len) #t)
      ((= (bytevector-u8-ref bv (+ off i)) (bytevector-u8-ref expected-bv i))
       (loop (+ i 1)))
      (else #f))))

;;; -----------------------------------------------------------------------
;;; 2. CWE-22 / CWE-59 / CWE-377 Safe Filesystem Helpers
;;; -----------------------------------------------------------------------

(define-syntax %ubc-read-u32-le-m
  (syntax-rules ()
    ((_ bv off)
     (bitwise-ior
       (bitwise-ior (bytevector-u8-ref bv off)
                    (arithmetic-shift (bytevector-u8-ref bv (+ off 1)) 8))
       (bitwise-ior (arithmetic-shift (bytevector-u8-ref bv (+ off 2)) 16)
                    (arithmetic-shift (bytevector-u8-ref bv (+ off 3)) 24))))))

(define-syntax %ubc-read-s32-le-m
  (syntax-rules ()
    ((_ bv off)
     (let ((%u (%ubc-read-u32-le-m bv off)))
       (if (>= %u 2147483648) (- %u 4294967296) %u)))))

(define (%ubc-read-u32-le bv off)
  (%ubc-read-u32-le-m bv off))

(define (%ubc-read-s32-le bv off)
  (%ubc-read-s32-le-m bv off))

(define (%ubc-read-u64-le bv off)
  (let ((lo (%ubc-read-u32-le-m bv off))
        (hi (%ubc-read-u32-le-m bv (+ off 4))))
    (+ lo (arithmetic-shift hi 32))))

(define (%ubc-read-s64-le bv off)
  (let ((lo (%ubc-read-u32-le-m bv off))
        (hi (%ubc-read-u32-le-m bv (+ off 4))))
    (if (< hi 2147483648)
        (+ lo (arithmetic-shift hi 32))
        (+ lo (arithmetic-shift (- hi 4294967296) 32)))))

(define (%ubc-write-u32-le! bv off val)
  (let ((u (bitwise-and val 4294967295)))
    (bytevector-u8-set! bv off (bitwise-and u 255))
    (bytevector-u8-set! bv (+ off 1) (bitwise-and (arithmetic-shift u -8) 255))
    (bytevector-u8-set! bv (+ off 2) (bitwise-and (arithmetic-shift u -16) 255))
    (bytevector-u8-set! bv (+ off 3) (bitwise-and (arithmetic-shift u -24) 255))))

(define (%ubc-write-s64-le! bv off val)
  (%ubc-write-u32-le! bv off (bitwise-and val 4294967295))
  (%ubc-write-u32-le! bv (+ off 4) (bitwise-and (arithmetic-shift val -32) 4294967295)))

(define (ubc-safe-cache-dir-path? s)
  (if (or (not (string? s))
          (= (string-length s) 0)
          (string=? s "off"))
      #f
      (let ((len (string-length s)))
        (let loop ((i 0) (seg-start 0))
          (cond
            ((= i len)
             (not (string=? (substring s seg-start len) "..")))
            ((char=? (string-ref s i) (integer->char 0))
             #f)
            ((char=? (string-ref s i) #\/)
             (if (string=? (substring s seg-start i) "..")
                 #f
                 (loop (+ i 1) (+ i 1))))
            (else
             (loop (+ i 1) seg-start)))))))

(define (ubc-ensure-cache-dir! dir-path)
  (if (not (ubc-safe-cache-dir-path? dir-path))
      (cons 'error "invalid cache directory path (CWE-22)")
      (let* ((statbuf (make-bytevector 160 0))
             (ret (sys-newfstatat *sys-at-fdcwd* dir-path statbuf *ubc-at-symlink-nofollow*)))
        (if (= ret -2)
            (let ((mret (sys-mkdir dir-path 448))) ; 0700
              (if (and (< mret 0) (not (= mret -17)))
                  (cons 'error (list "sys-mkdir failed" mret dir-path))
                  (let ((ret2 (sys-newfstatat *sys-at-fdcwd* dir-path statbuf *ubc-at-symlink-nofollow*)))
                    (if (< ret2 0)
                        (cons 'error (list "sys-newfstatat failed after mkdir" ret2 dir-path))
                        (let ((mode (%ubc-read-u32-le statbuf *ubc-stat-mode-off*)))
                          (if (= (bitwise-and mode *ubc-s-ifmt*) *ubc-s-ifdir*)
                              (cons 'ok dir-path)
                              (cons 'error (list "cache dir is not a real directory (CWE-59)" mode dir-path))))))))
            (if (< ret 0)
                (cons 'error (list "sys-newfstatat failed on cache dir" ret dir-path))
                (let ((mode (%ubc-read-u32-le statbuf *ubc-stat-mode-off*)))
                  (if (= (bitwise-and mode *ubc-s-ifmt*) *ubc-s-ifdir*)
                      (cons 'ok dir-path)
                      (cons 'error (list "cache dir is not a real directory (CWE-59)" mode dir-path)))))))))

(define (%ubc-open-reg-fstat path max-bytes nofollow?)
  (if (not (ubc-safe-cache-dir-path? path))
      (cons 'error "invalid path (CWE-22)")
      (let* ((flags (if nofollow?
                        (+ *ubc-o-nofollow* *ubc-o-nonblock*)
                        *ubc-o-nonblock*))
             (fd (sys-open path flags 0)))
        (if (< fd 0)
            (if (= fd -2)
                (cons 'not-found path)
                (cons 'error (list "sys-open failed" fd path)))
            (let* ((statbuf (make-bytevector 160 0))
                   (st (sys-fstat fd statbuf)))
              (if (< st 0)
                  (begin
                    (sys-close fd)
                    (cons 'error (list "sys-fstat failed" st path)))
                  (let ((mode (%ubc-read-u32-le statbuf *ubc-stat-mode-off*))
                        (size (%ubc-read-u64-le statbuf *ubc-stat-size-off*)))
                    (if (not (= (bitwise-and mode *ubc-s-ifmt*) *ubc-s-ifreg*))
                        (begin
                          (sys-close fd)
                          (cons 'error (list "not a regular file (CWE-59)" mode path)))
                        (if (or (< size 0) (> size max-bytes))
                            (begin
                              (sys-close fd)
                              (cons 'error (list "file exceeds size cap (CWE-400)" size path)))
                            (list 'ok fd size))))))))))

(define (ubc-read-file-bytes-bounded path max-bytes nofollow?)
  (let ((st (%ubc-open-reg-fstat path max-bytes nofollow?)))
    (if (not (eq? (car st) 'ok))
        st
        (let ((fd (cadr st))
              (size (caddr st)))
          (guard (ex (else
                      (guard (ex2 (else #f)) (sys-close fd))
                      (cons 'error ex)))
            (let ((bv (make-bytevector size 0)))
              (let loop ((pos 0))
                (if (< pos size)
                    (let* ((rem (- size pos))
                           (chunk (if (> rem 1048576) 1048576 rem))
                           (n (sys-read fd (%ptr-add (%ptr-untag bv) (+ 8 pos)) chunk)))
                      (cond
                        ((= n -4) (loop pos))
                        ((<= n 0)
                         (sys-close fd)
                         (cons 'error (list "unexpected EOF or sys-read failure" n pos size)))
                        (else (loop (+ pos n)))))
                    (let* ((probe (make-bytevector 1 0))
                           (extra (let e-loop ()
                                    (let ((r (sys-read fd (%ptr-add (%ptr-untag probe) 8) 1)))
                                      (if (= r -4) (e-loop) r)))))
                      (sys-close fd)
                      (if (= extra 0)
                          (cons 'ok bv)
                          (cons 'error (list "file grew concurrently during read" extra path))))))))))))

(define (%ubc-random-hex-suffix)
  (let ((rb (make-bytevector 8 0)))
    (let ((r (sys-getrandom rb 8 0)))
      (if (< r 8)
          (let ((ts (sys-clock-gettime-monotonic)))
            (if (pair? ts)
                (string-append (number->string (car ts)) "_" (number->string (cdr ts)))
                "0"))
          (ubc-bytes->hex rb)))))

(define (ubc-write-file-atomic! dest-path bv)
  (if (not (ubc-safe-cache-dir-path? dest-path))
      (cons 'error "invalid output path (CWE-22)")
      (let* ((pid (sys-getpid))
             (rand-hex (%ubc-random-hex-suffix))
             (tmp-path (string-append dest-path
                                      (string-append ".tmp."
                                                     (string-append (number->string pid)
                                                                    (string-append "." rand-hex)))))
             (flags (+ *ubc-o-wronly-creat-excl* *ubc-o-nofollow*))
             (fd (sys-open tmp-path flags 384))) ; mode 0600
        (if (< fd 0)
            (cons 'error (list "failed to open temp cache file" fd tmp-path))
            (guard (ex (else
                        (guard (ex2 (else #f)) (sys-close fd))
                        (guard (ex3 (else #f)) (sys-unlink tmp-path))
                        (cons 'error ex)))
              (let ((total (bytevector-length bv)))
                (let loop ((pos 0))
                  (if (< pos total)
                      (let* ((rem (- total pos))
                             (chunk (if (> rem 65536) 65536 rem))
                             (n (sys-write fd (%ptr-add (%ptr-untag bv) (+ 8 pos)) chunk)))
                        (cond
                          ((= n -4) (loop pos))
                          ((<= n 0)
                           (sys-close fd)
                           (sys-unlink tmp-path)
                           (cons 'error (list "sys-write failed" n pos total)))
                          (else (loop (+ pos n)))))
                      (let ((cret (sys-close fd)))
                        (if (< cret 0)
                            (begin
                              (sys-unlink tmp-path)
                              (cons 'error (list "sys-close failed" cret tmp-path)))
                            (let ((rret (sys-rename tmp-path dest-path)))
                              (if (< rret 0)
                                  (begin
                                    (sys-unlink tmp-path)
                                    (cons 'error (list "sys-rename failed" rret tmp-path dest-path)))
                                  (cons 'ok dest-path)))))))))))))

;;; -----------------------------------------------------------------------
;;; 3. Compact Binary Bytecode Codec (UBCLIB02) — Zero S-expr Parsing!
;;; -----------------------------------------------------------------------

(define (%ubc-bw-make init-cap)
  (vector (make-bytevector init-cap 0) 0))

(define (%ubc-bw-reserve! bw need)
  (let* ((buf (vector-ref bw 0))
         (pos (vector-ref bw 1))
         (cap (bytevector-length buf))
         (target (+ pos need)))
    (if (> target cap)
        (let grow ((ncap (* cap 2)))
          (if (< ncap target)
              (grow (* ncap 2))
              (let ((nbuf (make-bytevector ncap 0)))
                (if (> pos 0)
                    (bytevector-copy-range! nbuf 0 buf 0 pos))
                (vector-set! bw 0 nbuf)))))))

(define (%ubc-bw-u8! bw b)
  (%ubc-bw-reserve! bw 1)
  (let ((pos (vector-ref bw 1)))
    (bytevector-u8-set! (vector-ref bw 0) pos (bitwise-and b 255))
    (vector-set! bw 1 (+ pos 1))))

(define (%ubc-bw-u32! bw v)
  (%ubc-bw-reserve! bw 4)
  (let ((pos (vector-ref bw 1)))
    (%ubc-write-u32-le! (vector-ref bw 0) pos v)
    (vector-set! bw 1 (+ pos 4))))

(define (%ubc-bw-s64! bw v)
  (%ubc-bw-reserve! bw 8)
  (let ((pos (vector-ref bw 1)))
    (%ubc-write-s64-le! (vector-ref bw 0) pos v)
    (vector-set! bw 1 (+ pos 8))))

(define (%ubc-bw-bytes! bw src-bv)
  (let ((len (bytevector-length src-bv)))
    (%ubc-bw-u32! bw len)
    (if (> len 0)
        (begin
          (%ubc-bw-reserve! bw len)
          (let ((pos (vector-ref bw 1)))
            (bytevector-copy-range! (vector-ref bw 0) pos src-bv 0 len)
            (vector-set! bw 1 (+ pos len)))))))

(define (%ubc-bw-str! bw s)
  (let ((len (string-length s)))
    (%ubc-bw-u32! bw len)
    (if (> len 0)
        (begin
          (%ubc-bw-reserve! bw len)
          (let ((buf (vector-ref bw 0))
                (pos (vector-ref bw 1)))
            (let loop ((i 0))
              (if (< i len)
                  (let ((c (char->integer (string-ref s i))))
                    (if (> c 255)
                        (error "ubc-lib: non-byte char in raw string" c))
                    (bytevector-u8-set! buf (+ pos i) c)
                    (loop (+ i 1)))))
            (vector-set! bw 1 (+ pos len)))))))

(define (%ubc-bw-encode-proto! bw proto depth)
  (if (> depth *ubc-max-depth*)
      (error "ubc-lib: depth exceeded (CWE-400)" depth))
  (let* ((code (vm-proto-code proto))
         (clen (vector-length code))
         (consts (vm-proto-consts proto))
         (klen (vector-length consts))
         (t1 (vm-proto-tier1-meta proto)))
    (if (> clen *ubc-max-code-len*)
        (error "ubc-lib: code len exceeded (CWE-400)" clen))
    (%ubc-bw-encode-datum! bw (vm-proto-name proto) (+ depth 1))
    (%ubc-bw-u32! bw (vm-proto-arity proto))
    (%ubc-bw-u8! bw (if (vm-proto-rest? proto) 1 0))
    (%ubc-bw-u32! bw (vm-proto-num-locals proto))
    (%ubc-bw-u32! bw (vm-proto-max-stack proto))
    (%ubc-bw-u8! bw (if t1 1 0))
    (%ubc-bw-u32! bw clen)
    (let ((cbytes (arithmetic-shift clen 2)))
      (%ubc-bw-reserve! bw cbytes)
      (let ((buf (vector-ref bw 0))
            (base (vector-ref bw 1)))
        (let cloop ((i 0) (p base))
          (if (< i clen)
              (begin
                (%ubc-write-u32-le! buf p (vector-ref code i))
                (cloop (+ i 1) (+ p 4)))))
        (vector-set! bw 1 (+ base cbytes))))
    (%ubc-bw-u32! bw klen)
    (let kloop ((i 0))
      (if (< i klen)
          (begin
            (%ubc-bw-encode-datum! bw (vector-ref consts i) (+ depth 1))
            (kloop (+ i 1)))))
    (if t1
        (%ubc-bw-encode-datum! bw t1 (+ depth 1)))))

(define (%ubc-bw-encode-datum! bw x depth)
  (if (> depth *ubc-max-depth*)
      (error "ubc-lib: depth exceeded (CWE-400)" depth))
  (cond
    ((eq? x (%ubc-unspecified)) (%ubc-bw-u8! bw 3))
    ((null? x) (%ubc-bw-u8! bw 0))
    ((eq? x #f) (%ubc-bw-u8! bw 1))
    ((eq? x #t) (%ubc-bw-u8! bw 2))
    ((and (integer? x) (exact? x)
          (>= x -144115188075855872) (<= x 144115188075855871))
     (%ubc-bw-u8! bw 4)
     (%ubc-bw-s64! bw x))
    ((number? x)
     (%ubc-bw-u8! bw 13)
     (%ubc-bw-str! bw (number->string x)))
    ((char? x)
     (%ubc-bw-u8! bw 5)
     (%ubc-bw-u32! bw (char->integer x)))
    ((symbol? x)
     (%ubc-bw-u8! bw 6)
     (%ubc-bw-str! bw (symbol->string x)))
    ((keyword? x)
     (%ubc-bw-u8! bw 14)
     (%ubc-bw-str! bw (keyword->string x)))
    ((string? x)
     (%ubc-bw-u8! bw 7)
     (%ubc-bw-bytes! bw (string->utf8-range x 0 (string-length x))))
    ((bytevector? x)
     (%ubc-bw-u8! bw 8)
     (%ubc-bw-bytes! bw x))
    ((vm-proto? x)
     (%ubc-bw-u8! bw 12)
     (%ubc-bw-encode-proto! bw x (+ depth 1)))
    ((vector? x)
     (let ((len (vector-length x)))
       (%ubc-bw-u8! bw 11)
       (%ubc-bw-u32! bw len)
       (let loop ((i 0))
         (if (< i len)
             (begin
               (%ubc-bw-encode-datum! bw (vector-ref x i) (+ depth 1))
               (loop (+ i 1)))))))
    ((pair? x)
     (let check ((cur x) (n 0))
       (cond
         ((null? cur)
          (%ubc-bw-u8! bw 9)
          (%ubc-bw-u32! bw n)
          (let emit ((p x))
            (if (pair? p)
                (begin
                  (%ubc-bw-encode-datum! bw (car p) (+ depth 1))
                  (emit (cdr p))))))
         ((pair? cur)
          (check (cdr cur) (+ n 1)))
         (else
          (%ubc-bw-u8! bw 10)
          (%ubc-bw-encode-datum! bw (car x) (+ depth 1))
          (%ubc-bw-encode-datum! bw (cdr x) (+ depth 1))))))
    (else
     (error "ubc-lib: unsupported datum in binary cache" x))))

;; Bounds-checked binary cursor reader: (vector bv pos end)
(define (%ubc-br-u8! br)
  (let ((pos (vector-ref br 1))
        (end (vector-ref br 2)))
    (if (>= pos end) (error "ubc-lib: truncated u8 (CWE-125)"))
    (vector-set! br 1 (+ pos 1))
    (bytevector-u8-ref (vector-ref br 0) pos)))

(define (%ubc-br-u32! br)
  (let ((pos (vector-ref br 1))
        (end (vector-ref br 2)))
    (if (> (+ pos 4) end) (error "ubc-lib: truncated u32 (CWE-125)"))
    (vector-set! br 1 (+ pos 4))
    (%ubc-read-u32-le (vector-ref br 0) pos)))

(define (%ubc-br-s32! br)
  (let ((pos (vector-ref br 1))
        (end (vector-ref br 2)))
    (if (> (+ pos 4) end) (error "ubc-lib: truncated s32 (CWE-125)"))
    (vector-set! br 1 (+ pos 4))
    (%ubc-read-s32-le (vector-ref br 0) pos)))

(define (%ubc-br-s64! br)
  (let ((pos (vector-ref br 1))
        (end (vector-ref br 2)))
    (if (> (+ pos 8) end) (error "ubc-lib: truncated s64 (CWE-125)"))
    (vector-set! br 1 (+ pos 8))
    (%ubc-read-s64-le (vector-ref br 0) pos)))

(define (%ubc-br-bytes! br)
  (let* ((len (%ubc-br-u32! br))
         (pos (vector-ref br 1))
         (end (vector-ref br 2)))
    (if (or (< len 0) (> (+ pos len) end)) (error "ubc-lib: truncated bytes (CWE-125)"))
    (let ((out (make-bytevector len 0)))
      (if (> len 0)
          (bytevector-copy-range! out 0 (vector-ref br 0) pos (+ pos len)))
      (vector-set! br 1 (+ pos len))
      out)))

(define (%ubc-br-str! br)
  (let* ((len (%ubc-br-u32! br))
         (pos (vector-ref br 1))
         (end (vector-ref br 2)))
    (if (or (< len 0) (> (+ pos len) end)) (error "ubc-lib: truncated string (CWE-125)"))
    (let ((s (utf8->string-range (vector-ref br 0) pos (+ pos len))))
      (vector-set! br 1 (+ pos len))
      s)))

(define (%ubc-br-decode-proto! br depth)
  (if (> depth *ubc-max-depth*)
      (error "ubc-lib: decode depth exceeded (CWE-400)" depth))
  (let* ((name (%ubc-br-decode-datum! br (+ depth 1)))
         (arity (%ubc-br-s32! br))
         (rest-b (%ubc-br-u8! br))
         (rest? (cond ((= rest-b 0) #f) ((= rest-b 1) #t) (else (error "ubc-lib: bad rest flag"))))
         (num-locals (%ubc-br-u32! br))
         (max-stack (%ubc-br-u32! br))
         (has-t1 (%ubc-br-u8! br))
         (clen (%ubc-br-u32! br)))
    (if (or (< clen 0) (> clen *ubc-max-code-len*))
        (error "ubc-lib: code len limit exceeded (CWE-400)" clen))
    (let ((pos (vector-ref br 1))
          (end (vector-ref br 2))
          (bv (vector-ref br 0))
          (cbytes (arithmetic-shift clen 2)))
      (if (> (+ pos cbytes) end)
          (error "ubc-lib: truncated code array (CWE-125)"))
      (let ((code (make-vector clen 0)))
        (let cloop ((i 0) (p pos))
          (if (< i clen)
              (begin
                (vector-set! code i (%ubc-read-s32-le-m bv p))
                (cloop (+ i 1) (+ p 4)))))
        (vector-set! br 1 (+ pos cbytes))
        (let* ((klen (%ubc-br-u32! br))
               (consts (if (or (< klen 0) (> klen *ubc-max-entries*))
                           (error "ubc-lib: consts len limit exceeded (CWE-400)" klen)
                           (make-vector klen #f))))
          (let kloop ((i 0))
            (if (< i klen)
                (begin
                  (vector-set! consts i (%ubc-br-decode-datum! br (+ depth 1)))
                  (kloop (+ i 1)))))
          (let* ((t1 (cond
                       ((= has-t1 0) #f)
                       ((= has-t1 1) (%ubc-br-decode-datum! br (+ depth 1)))
                       (else (error "ubc-lib: bad t1 flag"))))
                 (proto (vm-make-proto name code consts arity rest? num-locals max-stack))
                 (chk (verify-bytecode-proto proto)))
            (if (not (car chk))
                (error (cadr chk) name))
            (if t1
                (vm-proto-set-tier1-meta! proto t1))
            proto))))))

(define (%ubc-br-decode-datum! br depth)
  (if (> depth *ubc-max-depth*)
      (error "ubc-lib: decode depth exceeded (CWE-400)" depth))
  (let ((tag (%ubc-br-u8! br)))
    (cond
      ((= tag 0) '())
      ((= tag 1) #f)
      ((= tag 2) #t)
      ((= tag 3) (%ubc-unspecified))
      ((= tag 4) (%ubc-br-s64! br))
      ((= tag 5)
       (let ((cp (%ubc-br-u32! br)))
         (if (or (< cp 0) (> cp 1114111)) (error "ubc-lib: invalid char cp" cp))
         (integer->char cp)))
      ((= tag 6) (string->symbol (%ubc-br-str! br)))
      ((= tag 7) (%ubc-br-str! br))
      ((= tag 8) (%ubc-br-bytes! br))
      ((= tag 9)
       (let ((n (%ubc-br-u32! br)))
         (if (or (< n 0) (> n *ubc-max-entries*)) (error "ubc-lib: list len cap" n))
         (let loop ((i 0) (acc '()))
           (if (= i n)
               (reverse acc)
               (loop (+ i 1) (cons (%ubc-br-decode-datum! br (+ depth 1)) acc))))))
      ((= tag 10)
       (let* ((a (%ubc-br-decode-datum! br (+ depth 1)))
              (b (%ubc-br-decode-datum! br (+ depth 1))))
         (cons a b)))
      ((= tag 11)
       (let ((n (%ubc-br-u32! br)))
         (if (or (< n 0) (> n *ubc-max-entries*)) (error "ubc-lib: vec len cap" n))
         (let ((v (make-vector n #f)))
           (let loop ((i 0))
             (if (= i n)
                 v
                 (begin
                   (vector-set! v i (%ubc-br-decode-datum! br (+ depth 1)))
                   (loop (+ i 1))))))))
      ((= tag 12) (%ubc-br-decode-proto! br (+ depth 1)))
      ((= tag 13)
       (let ((num (string->number (%ubc-br-str! br))))
         (if (not num) (error "ubc-lib: invalid number literal"))
         num))
      ((= tag 14) (string->keyword (%ubc-br-str! br)))
      (else (error "ubc-lib: unknown binary datum tag" tag)))))

;;; -----------------------------------------------------------------------
;;; 4. Deterministic Per-Library Cache Key & Binary Load / Store API
;;; -----------------------------------------------------------------------

(define (%ubc-lib-name->str lib-name)
  (let ((p (open-output-string)))
    (port-write-simple lib-name p)
    (get-output-string p)))

(define (ubc-compute-lib-cache-key-hex lib-name sld-path body-items imported-keys)
  (let ((sld-rd (ubc-read-file-bytes-bounded sld-path *ubc-lib-max-source-bytes* #f)))
    (if (not (eq? (car sld-rd) 'ok))
        #f
        (let ((p (open-output-string))
              (sep (string (integer->char 0))))
          (display "proteus-lib-cache-v2" p)
          (display sep p)
          (display (number->string (proteus-kernel-abi-version)) p)
          (display sep p)
          (display (number->string *vm-op-max*) p)
          (display sep p)
          (display (number->string (vm-prim-count)) p)
          (display sep p)
          (display (%ubc-lib-name->str lib-name) p)
          (display sep p)
          (display sld-path p)
          (display sep p)
          (display (ubc-sha256-hex (cdr sld-rd)) p)
          (display sep p)
          (let ((items-ok?
                 (let iloop ((xs body-items))
                   (if (null? xs)
                       #t
                       (let ((item (car xs)))
                         (cond
                           ((and (pair? item) (eq? (car item) 'include))
                            (let* ((ipath (cdr item))
                                   (ird (ubc-read-file-bytes-bounded ipath *ubc-lib-max-source-bytes* #f)))
                              (if (not (eq? (car ird) 'ok))
                                  #f
                                  (begin
                                    (display "INC:" p)
                                    (display ipath p)
                                    (display "=" p)
                                    (display (ubc-sha256-hex (cdr ird)) p)
                                    (display sep p)
                                    (iloop (cdr xs))))))
                           ((and (pair? item) (eq? (car item) 'begin))
                            (display "BEG:" p)
                            (port-write-simple (cdr item) p)
                            (display sep p)
                            (iloop (cdr xs)))
                           (else
                            (iloop (cdr xs)))))))))
            (if (not items-ok?)
                #f
                (begin
                  (let kloop ((ks imported-keys))
                    (if (pair? ks)
                        (begin
                          (display "IMP:" p)
                          (display (%ubc-lib-name->str (caar ks)) p)
                          (display "=" p)
                          (display (cdar ks) p)
                          (display sep p)
                          (kloop (cdr ks)))))
                  (ubc-sha256-string-hex (get-output-string p)))))))))

(define (%ubc-lib-cache-file cache-dir key-hex)
  (string-append cache-dir (string-append "/" (string-append key-hex ".ubc"))))

(define (%ubc-magic-ok? bv)
  (and (>= (bytevector-length bv) *ubc-lib-hdr-size*)
       (= (bytevector-u8-ref bv 0) 85) ; 'U'
       (= (bytevector-u8-ref bv 1) 66) ; 'B'
       (= (bytevector-u8-ref bv 2) 67) ; 'C'
       (= (bytevector-u8-ref bv 3) 76) ; 'L'
       (= (bytevector-u8-ref bv 4) 73) ; 'I'
       (= (bytevector-u8-ref bv 5) 66) ; 'B'
       (= (bytevector-u8-ref bv 6) 48) ; '0'
       (= (bytevector-u8-ref bv 7) 50))) ; '2'

(define (ubc-lib-cache-try-load cache-dir key-hex)
  (if (or (not (string? cache-dir)) (not (%ubc-hex64? key-hex)))
      #f
      (let ((dres (ubc-ensure-cache-dir! cache-dir)))
        (if (not (eq? (car dres) 'ok))
            #f
            (let* ((path (%ubc-lib-cache-file cache-dir key-hex))
                   (rd (ubc-read-file-bytes-bounded path *ubc-lib-max-file-bytes* #t)))
              (if (not (eq? (car rd) 'ok))
                  #f
                  (guard (ex (else #f))
                    (let* ((bv (cdr rd))
                           (total (bytevector-length bv)))
                      (if (not (%ubc-magic-ok? bv))
                          #f
                          (let ((op-max (%ubc-read-u32-le bv 8))
                                (prim-cnt (%ubc-read-u32-le bv 12))
                                (expected-cnt (%ubc-read-u32-le bv 16))
                                (key-bv (%ubc-hex64->bv key-hex)))
                            (if (or (not (= op-max *vm-op-max*))
                                    (not (= prim-cnt (vm-prim-count)))
                                    (> expected-cnt *ubc-max-entries*)
                                    (not (%ubc-bv-slice-eq? bv 20 key-bv 32)))
                                #f
                                (let* ((pay-len (- total *ubc-lib-hdr-size*))
                                       (pay-bv (make-bytevector pay-len 0)))
                                  (if (> pay-len 0)
                                      (bytevector-copy-range! pay-bv 0 bv *ubc-lib-hdr-size* total))
                                  ;; Verify payload SHA-256 BEFORE decoding (CWE-345 / CWE-502)
                                  (let ((actual-sha (ubc-sha256-bv pay-bv)))
                                    (if (not (%ubc-bv-slice-eq? bv 52 actual-sha 32))
                                        #f
                                        (let ((br (vector pay-bv 0 pay-len)))
                                          (let loop ((cnt 0) (acc '()))
                                            (if (= cnt expected-cnt)
                                                (if (= (vector-ref br 1) pay-len)
                                                    (reverse acc)
                                                    #f)
                                                (let ((kind (%ubc-br-u8! br)))
                                                  (cond
                                                    ((= kind 1)
                                                     (loop (+ cnt 1) (cons (cons 'bc (%ubc-br-decode-proto! br 0)) acc)))
                                                    ((= kind 2)
                                                     (loop (+ cnt 1) (cons (cons 'ev (%ubc-br-decode-datum! br 0)) acc)))
                                                    (else #f))))))))))))))))))))

(define (ubc-lib-cache-store! cache-dir key-hex raw-entries)
  (if (or (not (string? cache-dir)) (not (%ubc-hex64? key-hex)) (not (list? raw-entries)))
      #f
      (let ((cnt (length raw-entries)))
        (if (> cnt *ubc-max-entries*)
            #f
            (guard (ex (else #f))
              (let ((dres (ubc-ensure-cache-dir! cache-dir)))
                (if (not (eq? (car dres) 'ok))
                    #f
                    (let ((bw (%ubc-bw-make 4096)))
                      (let loop ((es raw-entries))
                        (if (pair? es)
                            (let ((e (car es)))
                              (if (eq? (car e) 'bc)
                                  (begin
                                    (%ubc-bw-u8! bw 1)
                                    (%ubc-bw-encode-proto! bw (cdr e) 0))
                                  (begin
                                    (%ubc-bw-u8! bw 2)
                                    (%ubc-bw-encode-datum! bw (cdr e) 0)))
                              (loop (cdr es)))))
                      (let* ((pay-len (vector-ref bw 1))
                             (total (+ *ubc-lib-hdr-size* pay-len)))
                        (if (> total *ubc-lib-max-file-bytes*)
                            #f
                            (let* ((pay-bv (make-bytevector pay-len 0))
                                   (_cp (if (> pay-len 0)
                                            (bytevector-copy-range! pay-bv 0 (vector-ref bw 0) 0 pay-len)))
                                   (pay-sha (ubc-sha256-bv pay-bv))
                                   (key-bv (%ubc-hex64->bv key-hex))
                                   (full (make-bytevector total 0)))
                              (bytevector-u8-set! full 0 85) ; 'U'
                              (bytevector-u8-set! full 1 66) ; 'B'
                              (bytevector-u8-set! full 2 67) ; 'C'
                              (bytevector-u8-set! full 3 76) ; 'L'
                              (bytevector-u8-set! full 4 73) ; 'I'
                              (bytevector-u8-set! full 5 66) ; 'B'
                              (bytevector-u8-set! full 6 48) ; '0'
                              (bytevector-u8-set! full 7 50) ; '2'
                              (%ubc-write-u32-le! full 8 *vm-op-max*)
                              (%ubc-write-u32-le! full 12 (vm-prim-count))
                              (%ubc-write-u32-le! full 16 cnt)
                              (bytevector-copy-range! full 20 key-bv 0 32)
                              (bytevector-copy-range! full 52 pay-sha 0 32)
                              (if (> pay-len 0)
                                  (bytevector-copy-range! full *ubc-lib-hdr-size* pay-bv 0 pay-len))
                              (let ((wr (ubc-write-file-atomic! (%ubc-lib-cache-file cache-dir key-hex) full)))
                                (eq? (car wr) 'ok)))))))))))))

(define *ubc-lib-cache-dir-box* (cons #f '()))

(define (ubc-set-lib-cache-dir! dir)
  (set-car! *ubc-lib-cache-dir-box*
            (if (and (string? dir) (ubc-safe-cache-dir-path? dir)) dir #f)))

(define (ubc-get-lib-cache-dir)
  (car *ubc-lib-cache-dir-box*))

(define (ubc-make-lib-cache-hooks cache-dir fuel)
  (if (not (and (string? cache-dir) (ubc-safe-cache-dir-path? cache-dir)))
      #f
      (let ((lookup-fn
             (lambda (lib-name sld-path body-items imported-keys lib-env)
               (let ((key-hex (ubc-compute-lib-cache-key-hex lib-name sld-path body-items imported-keys)))
                 (if (not key-hex)
                     #f
                     (let ((entries (ubc-lib-cache-try-load cache-dir key-hex)))
                       (if entries
                           (let ((ok? (guard (ex (else #f))
                                        (let loop ((es entries))
                                          (if (null? es)
                                              #t
                                              (let ((e (car es)))
                                                (if (eq? (car e) 'bc)
                                                    (vm-run (cdr e) lib-env fuel)
                                                    (%eval-core (cdr e) '() lib-env))
                                                (loop (cdr es))))))))
                             (if ok?
                                 (cons 'hit key-hex)
                                 (cons 'miss key-hex)))
                           (cons 'miss key-hex)))))))
            (miss-fn
             (lambda (key-hex body-items lib-env read-all-fn)
               (let ((rev-raw-box (cons '() '())))
                 (let bloop ((bs body-items))
                   (if (pair? bs)
                       (let* ((item (car bs))
                              (raw-forms (if (eq? (car item) 'include)
                                             (read-all-fn (cdr item))
                                             (cdr item)))
                              (flat (%vm-flatten-top-begins raw-forms)))
                         (let floop ((fs flat))
                           (if (pair? fs)
                               (let ((f (car fs)))
                                 (if (%vm-uses-dynamic-macro? f lib-env)
                                     (begin
                                       (%eval-core f '() lib-env)
                                       (set-car! rev-raw-box (cons (cons 'ev f) (car rev-raw-box))))
                                     (let ((c (guard (cex (else (list '%vm-lib-fallback cex)))
                                                (list '%vm-lib-compiled (vm-compile-form f lib-env)))))
                                       (if (eq? (car c) '%vm-lib-compiled)
                                           (begin
                                             (vm-run (cadr c) lib-env fuel)
                                             (set-car! rev-raw-box (cons (cons 'bc (cadr c)) (car rev-raw-box))))
                                           (begin
                                             (%eval-core f '() lib-env)
                                             (set-car! rev-raw-box (cons (cons 'ev f) (car rev-raw-box)))))))
                                 (floop (cdr fs)))))
                         (bloop (cdr bs)))))
                 (ubc-lib-cache-store! cache-dir key-hex (reverse (car rev-raw-box)))))))
        (cons lookup-fn miss-fn))))
