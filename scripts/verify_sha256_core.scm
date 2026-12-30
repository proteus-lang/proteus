;;; =======================================================================
;;; Shared Pure-Scheme FIPS 180-4 SHA-256 Core (Streaming & In-Memory)
;;; (scripts/verify_sha256_core.scm)
;;; Conforms to Issue #1413 and DSN-33 Architecture.
;;; Derived from src/vm/ubc_cache.scm. Designed to be concatenated after
;;; a tool's (cond-expand (gauche ...) (else (import ...))) header so
;;; there are zero duplicate imports. Requires bitwise-and/ior/xor and
;;; arithmetic-shift.
;;; Must conform strictly to Proteus self-hosting AOT subset rules:
;;;   - zero set!, zero letrec, binary +/*/append only, 1/2-arg - only
;;;   - no dotted variadics, no first-class car/cdr, zero Gauche deps
;;; =======================================================================

(define *vsha-k*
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

(define (%vsha-u32 x)
  (bitwise-and x 4294967295))

(define (%vsha-rotr x n)
  (let ((ux (bitwise-and x 4294967295)))
    (bitwise-and
     (bitwise-ior (arithmetic-shift ux (- n))
                  (arithmetic-shift ux (- 32 n)))
     4294967295)))

(define (%vsha-u32-be-set! bv off val)
  (let ((uv (bitwise-and val 4294967295)))
    (bytevector-u8-set! bv off (bitwise-and (arithmetic-shift uv -24) 255))
    (bytevector-u8-set! bv (+ off 1) (bitwise-and (arithmetic-shift uv -16) 255))
    (bytevector-u8-set! bv (+ off 2) (bitwise-and (arithmetic-shift uv -8) 255))
    (bytevector-u8-set! bv (+ off 3) (bitwise-and uv 255))))

(define (%vsha-compress-block! state block boff w)
  (let ((kvec *vsha-k*))
    (let winit ((i 0))
      (if (< i 16)
          (let ((p (+ boff (arithmetic-shift i 2))))
            (vector-set! w i
              (bitwise-ior
               (bitwise-ior (arithmetic-shift (bytevector-u8-ref block p) 24)
                            (arithmetic-shift (bytevector-u8-ref block (+ p 1)) 16))
               (bitwise-ior (arithmetic-shift (bytevector-u8-ref block (+ p 2)) 8)
                            (bytevector-u8-ref block (+ p 3)))))
            (winit (+ i 1)))))
    (let wext ((i 16))
      (if (< i 64)
          (let* ((w15 (vector-ref w (- i 15)))
                 (w2  (vector-ref w (- i 2)))
                 (w16 (vector-ref w (- i 16)))
                 (w7  (vector-ref w (- i 7)))
                 (s0 (bitwise-xor
                      (bitwise-xor (%vsha-rotr w15 7) (%vsha-rotr w15 18))
                      (arithmetic-shift w15 -3)))
                 (s1 (bitwise-xor
                      (bitwise-xor (%vsha-rotr w2 17) (%vsha-rotr w2 19))
                      (arithmetic-shift w2 -10)))
                 (v (%vsha-u32 (+ (+ w16 s0) (+ w7 s1)))))
            (vector-set! w i v)
            (wext (+ i 1)))))
    (let ((g0 (vector-ref state 0))
          (g1 (vector-ref state 1))
          (g2 (vector-ref state 2))
          (g3 (vector-ref state 3))
          (g4 (vector-ref state 4))
          (g5 (vector-ref state 5))
          (g6 (vector-ref state 6))
          (g7 (vector-ref state 7)))
      (let round ((i 0)
                  (a g0) (b g1) (c g2) (d g3)
                  (e g4) (f g5) (g g6) (h g7))
        (if (= i 64)
            (begin
              (vector-set! state 0 (%vsha-u32 (+ g0 a)))
              (vector-set! state 1 (%vsha-u32 (+ g1 b)))
              (vector-set! state 2 (%vsha-u32 (+ g2 c)))
              (vector-set! state 3 (%vsha-u32 (+ g3 d)))
              (vector-set! state 4 (%vsha-u32 (+ g4 e)))
              (vector-set! state 5 (%vsha-u32 (+ g5 f)))
              (vector-set! state 6 (%vsha-u32 (+ g6 g)))
              (vector-set! state 7 (%vsha-u32 (+ g7 h))))
            (let* ((ki (vector-ref kvec i))
                   (wi (vector-ref w i))
                   (big-s1 (bitwise-xor
                            (bitwise-xor (%vsha-rotr e 6) (%vsha-rotr e 11))
                            (%vsha-rotr e 25)))
                   (ch (bitwise-xor g (bitwise-and e (bitwise-xor f g))))
                   (t1 (%vsha-u32 (+ (+ (+ h big-s1) (+ ch ki)) wi)))
                   (big-s0 (bitwise-xor
                            (bitwise-xor (%vsha-rotr a 2) (%vsha-rotr a 13))
                            (%vsha-rotr a 22)))
                   (maj (bitwise-ior (bitwise-and a b)
                                     (bitwise-and (bitwise-xor a b) c)))
                   (t2 (%vsha-u32 (+ big-s0 maj))))
              (round (+ i 1)
                     (%vsha-u32 (+ t1 t2)) a b c
                     (%vsha-u32 (+ d t1)) e f g)))))))

(define (%vsha-make-ctx)
  ;; (vector state-vec buf-64-bv buf-len-box total-bytes-box w-vec)
  (vector
   (vector #x6a09e667 #xbb67ae85 #x3c6ef372 #xa54ff53a
           #x510e527f #x9b05688c #x1f83d9ab #x5be0cd19)
   (make-bytevector 64 0)
   (cons 0 '())
   (cons 0 '())
   (make-vector 64 0)))

(define (%vsha-update! ctx src-bv)
  (let* ((state (vector-ref ctx 0))
         (buf (vector-ref ctx 1))
         (blen-box (vector-ref ctx 2))
         (tot-box (vector-ref ctx 3))
         (w (vector-ref ctx 4))
         (slen (bytevector-length src-bv)))
    (set-car! tot-box (+ (car tot-box) slen))
    (let loop ((off 0))
      (if (< off slen)
          (let* ((blen (car blen-box))
                 (rem (- slen off))
                 (need (- 64 blen)))
            (if (and (= blen 0) (>= rem 64))
                (begin
                  (%vsha-compress-block! state src-bv off w)
                  (loop (+ off 64)))
                (let ((take (if (< rem need) rem need)))
                  (bytevector-copy! buf blen src-bv off (+ off take))
                  (let ((nb (+ blen take)))
                    (if (= nb 64)
                        (begin
                          (%vsha-compress-block! state buf 0 w)
                          (set-car! blen-box 0))
                        (set-car! blen-box nb)))
                  (loop (+ off take)))))))))

(define (%vsha-finalize! ctx)
  (let* ((state (vector-ref ctx 0))
         (buf (vector-ref ctx 1))
         (blen (car (vector-ref ctx 2)))
         (total (car (vector-ref ctx 3)))
         (w (vector-ref ctx 4))
         (bit-len (arithmetic-shift total 3)))
    (bytevector-u8-set! buf blen #x80)
    (let ((p (+ blen 1)))
      (if (> p 56)
          (begin
            (let z1 ((i p))
              (if (< i 64)
                  (begin (bytevector-u8-set! buf i 0) (z1 (+ i 1)))))
            (%vsha-compress-block! state buf 0 w)
            (let z2 ((i 0))
              (if (< i 56)
                  (begin (bytevector-u8-set! buf i 0) (z2 (+ i 1))))))
          (let z3 ((i p))
            (if (< i 56)
                (begin (bytevector-u8-set! buf i 0) (z3 (+ i 1)))))))
    (%vsha-u32-be-set! buf 56 (arithmetic-shift bit-len -32))
    (%vsha-u32-be-set! buf 60 (bitwise-and bit-len 4294967295))
    (%vsha-compress-block! state buf 0 w)
    (let ((out (make-bytevector 32 0)))
      (let oloop ((i 0))
        (if (= i 8)
            out
            (begin
              (%vsha-u32-be-set! out (arithmetic-shift i 2) (vector-ref state i))
              (oloop (+ i 1))))))))

(define (%vsha-hex-nibble n)
  (if (< n 10)
      (integer->char (+ 48 n))
      (integer->char (+ 87 n))))

(define (vsha-bytes->hex bv)
  (let* ((len (bytevector-length bv))
         (s (make-string (arithmetic-shift len 1))))
    (let loop ((i 0))
      (if (= i len)
          s
          (let ((b (bytevector-u8-ref bv i))
                (pos (arithmetic-shift i 1)))
            (string-set! s pos (%vsha-hex-nibble (arithmetic-shift b -4)))
            (string-set! s (+ pos 1) (%vsha-hex-nibble (bitwise-and b 15)))
            (loop (+ i 1)))))))

(define (vsha-sha256-bv src-bv)
  (let ((ctx (%vsha-make-ctx)))
    (%vsha-update! ctx src-bv)
    (%vsha-finalize! ctx)))

(define (vsha-sha256-hex src-bv)
  (vsha-bytes->hex (vsha-sha256-bv src-bv)))

(define (vsha-sha256-string-hex s)
  (vsha-sha256-hex (string->utf8 s)))

(define (vsha-sha256-file-hex+size path)
  (let ((ctx (%vsha-make-ctx))
        (p (open-binary-input-file path)))
    (let loop ((total 0))
      (let ((chunk (read-bytevector 65536 p)))
        (if (eof-object? chunk)
            (begin
              (close-input-port p)
              (cons (vsha-bytes->hex (%vsha-finalize! ctx)) total))
            (begin
              (%vsha-update! ctx chunk)
              (loop (+ total (bytevector-length chunk)))))))))
