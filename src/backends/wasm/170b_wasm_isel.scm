;;; =======================================================================
;;; Proteus Backend: Native Wasm32 LIR Instruction Selector
;;; Path: src/backends/wasm/170b_wasm_isel.scm
;;; Conforms to DSN-33-14 §4.2 & Issue #1141
;;;
;;; Emits pure WebAssembly MVP bytecode from Canonical Machine LIR.
;;; Negative memory offsets are materialized explicitly with i32.add so
;;; Wasm unsigned memarg offsets stay 0.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Fixed Global / Local / Helper Index Constants
;;; -----------------------------------------------------------------------

(define *wasm-blockaddr-ids* (cons '() '()))
(define *wasm-blockaddr-next* (cons 1 '()))
(define *wasm-shadow-globals* (cons #f '()))
(define *wasm-shadow-check-active* (cons #f '()))
(define *wasm-simd-v128-enabled* (cons #f '()))
(define *wasm-cur-vregs* (cons #f '()))
(define *wasm-cur-simd* (cons #f '()))

(define (enable-wasm-simd!)  (set-car! *wasm-simd-v128-enabled* #t))
(define (disable-wasm-simd!) (set-car! *wasm-simd-v128-enabled* #f))
(define (wasm-simd-enabled?) (car *wasm-simd-v128-enabled*))

(define (%wasm-emit-shadow-addr-check! buf base offset width)
  ;; When compiling a C99 function under --ffi-shadow-guard, verify every
  ;; non-%sp memory access [eff, eff+width):
  ;;   1. Must not touch active Scheme GC semi-space [from_space, hlim)
  ;;   2. If inside shadow region [shadow_base, shadow_limit), must lie
  ;;      strictly within [shadow_lo, shadow_hi] (traps 1-byte OOB R/W).
  (let ((sg (car *wasm-shadow-globals*)))
    (if (and sg (car *wasm-shadow-check-active*) (not (eq? base '%sp)))
        (let ((g-base (vector-ref sg 0))
              (g-lim  (vector-ref sg 1))
              (g-lo   (vector-ref sg 2))
              (g-hi   (vector-ref sg 3))
              (inl-off (if (%wasm-inline-memarg-offset? offset) offset 0)))
          (%wasm-emit-lset! buf *wasm-loc-p0*)
          (%wasm-emit-gget! buf g-hi)
          (%wasm-emit-i64-const! buf 0)
          (%wasm-buf-u8! buf #x52) ; i64.ne
          (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if
          ;; t0 = u64(p0 + inl-off)
          (%wasm-emit-lget! buf *wasm-loc-p0*)
          (if (not (= inl-off 0))
              (begin
                (%wasm-emit-i32-const! buf inl-off)
                (%wasm-buf-u8! buf #x6A)))
          (%wasm-buf-u8! buf #xAD) ; i64.extend_i32_u
          (%wasm-emit-lset! buf *wasm-loc-t0*)
          ;; 1. Forbid C99 touching Scheme GC semi-space [from_space, hlim)
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-gget! buf *wasm-g-from-space*)
          (%wasm-buf-u8! buf #x5A) ; i64.ge_u
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-gget! buf *wasm-g-hlim*)
          (%wasm-buf-u8! buf #x54) ; i64.lt_u
          (%wasm-buf-u8! buf #x71) ; i32.and
          (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
          (%wasm-buf-u8! buf #x00) ; unreachable
          (%wasm-buf-u8! buf #x0B)
          ;; 2. If inside shadow region [g_base, g_lim), enforce [g_lo, g_hi]
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-gget! buf g-base)
          (%wasm-buf-u8! buf #x5A) ; i64.ge_u
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-gget! buf g-lim)
          (%wasm-buf-u8! buf #x54) ; i64.lt_u
          (%wasm-buf-u8! buf #x71) ; i32.and
          (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-gget! buf g-lo)
          (%wasm-buf-u8! buf #x54) ; i64.lt_u
          (%wasm-emit-lget! buf *wasm-loc-t0*)
          (%wasm-emit-i64-const! buf width)
          (%wasm-buf-u8! buf #x7C) ; i64.add
          (%wasm-emit-gget! buf g-hi)
          (%wasm-buf-u8! buf #x56) ; i64.gt_u
          (%wasm-buf-u8! buf #x72) ; i32.or
          (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
          (%wasm-buf-u8! buf #x00) ; unreachable
          (%wasm-buf-u8! buf #x0B)
          (%wasm-buf-u8! buf #x0B)
          (%wasm-buf-u8! buf #x0B)
          (%wasm-emit-lget! buf *wasm-loc-p0*)))))

(define (%wasm-blockaddr-id lbl)
  (let ((hit (assq lbl (car *wasm-blockaddr-ids*))))
    (if hit
        (cdr hit)
        (let ((id (car *wasm-blockaddr-next*)))
          (set-car! *wasm-blockaddr-next* (+ id 1))
          (set-car! *wasm-blockaddr-ids* (cons (cons lbl id) (car *wasm-blockaddr-ids*)))
          id))))

(define *wasm-g-ret*          0)
(define *wasm-g-arg0*         1)
(define *wasm-g-arg1*         2)
(define *wasm-g-arg2*         3)
(define *wasm-g-arg3*         4)
(define *wasm-g-arg4*         5)
(define *wasm-g-arg5*         6)
(define *wasm-g-tmp0*         7)
(define *wasm-g-tmp1*         8)
(define *wasm-g-tmp2*         9)
(define *wasm-g-tmp3*         10)
(define *wasm-g-hp*           11)
(define *wasm-g-hlim*         12)
(define *wasm-g-env*          13)
(define *wasm-g-fp*           14)
(define *wasm-g-sp*           15)
(define *wasm-g-cmp-s1*       16)
(define *wasm-g-cmp-s2*       17)
(define *wasm-g-cmp-pf*       18) ; i32
(define *wasm-g-heap-used*    19) ; i32
(define *wasm-g-values-count* 20) ; i64
(define *wasm-g-f0-base*      21) ; 21..36: f64 %f0..%f15
(define *wasm-g-from-space*   37) ; i64 GC from-space base
(define *wasm-g-to-space*     38) ; i64 GC to-space base
(define *wasm-g-semi-size*    39) ; i64 GC semi-space size in bytes
(define *wasm-g-to-free*      40) ; i64 GC Cheney free cursor
(define *wasm-g-handler-chain* 41) ; i64 cooperative exception handler chain head
(define *wasm-g-exn-val*      42) ; i64 active raised exception value
(define *wasm-g-exn-active*   43) ; i32 1 when unwinding an active exception
(define *wasm-g-gc-limit*     44) ; i64 GC soft limit (from_space + semi_size - headroom)
(define *wasm-g-user-base*    45) ; program %global-ref / %global-set! vars

;; Standard per-function scratch locals
(define *wasm-loc-pc*       0) ; i32
(define *wasm-loc-p0*       1) ; i32
(define *wasm-loc-t0*       2) ; i64
(define *wasm-loc-t1*       3) ; i64
(define *wasm-loc-entry-sp* 4) ; i64
(define *wasm-loc-ft0*      5) ; f64

;; Dynamic linear memory layout (Issue #1196):
;;   0x00000..0x01000 (4 KiB):   NULL guard region
;;   0x01000..0x41000 (256 KiB): virtual stack (grows down from 0x41000)
;;   0x41000..0x42000 (4 KiB):   I/O scratch, values_buf, runtime metadata buffers
;;   0x42000..rodata_end:        variable .rodata (up to 16 MiB, CWE-400 cap)
;;   align64k(rodata_end)..:     C ABI heap (256 KiB) / dynamic GC semi-spaces
(define *wasm-stack-guard*        4096)      ; 0x01000
(define *wasm-stack-top*          266240)    ; 0x41000 (256 KiB stack)
(define *wasm-io-out-buf*         266240)    ; 0x41000 (512 bytes stdout buffer)
(define *wasm-io-out-cap*         512)
(define *wasm-io-err-buf*         266752)    ; 0x41200 (256 bytes stderr buffer)
(define *wasm-io-err-cap*         256)
(define *wasm-io-read-byte*       267008)    ; 0x41300 (1 byte read scratch)
(define *wasm-io-peek-byte*       267012)    ; 0x41304 (1 byte peek buffer)
(define *wasm-io-has-peek*        267016)    ; 0x41308 (1 byte flag: 0|1)
(define *wasm-io-out-len*         267020)    ; 0x4130C (i32 stdout buffered length)
(define *wasm-io-err-len*         267024)    ; 0x41310 (i32 stderr buffered length)
(define *wasm-io-vfs-pos*         267028)    ; 0x41314 (i32 embedded VFS probe fd=100 offset)
(define *wasm-io-vfs-open*        267032)    ; 0x41318 (i32 embedded VFS probe fd=100 open flag)
(define *wasm-values-buf-addr*    267264)    ; 0x41400 (512 bytes, 64 * i64)
(define *wasm-rt-gc-state*        267776)    ; 0x41600 (256 bytes, 32 * i64)
(define *wasm-rt-safepoint-flag*  268032)    ; 0x41700 (8 bytes)
(define *wasm-rt-environ*         268040)    ; 0x41708 (24 bytes)
(define *wasm-rt-symtab-bounds*   268064)    ; 0x41720 (16 bytes: [ptr, count])
(define *wasm-rt-hexp-bounds*     268080)    ; 0x41730 (16 bytes: [ptr, count])
(define *wasm-rt-hexp-table*      268096)    ; 0x41740 (8 bytes)
(define *wasm-rt-heap-limit*      268104)    ; 0x41748 (8 bytes)
(define *wasm-rt-stackmap-table*  268112)    ; 0x41750 (8 bytes)
(define *wasm-rt-initial-heap*    268120)    ; 0x41758 (8 bytes)
(define *wasm-rt-gc-need*         268128)    ; 0x41760 (8 bytes: requested bytes for dynamic GC growth)
(define *wasm-rt-xmm-hi-base*     268288)    ; 0x41800 (128 bytes: 16 * i64 high halves of XMM0..15)
(define *wasm-rt-f80-sp*          268416)    ; 0x41880 (4 bytes: i32 x87 return stack index)
(define *wasm-rt-f80-st*          268432)    ; 0x41890 (64 bytes: 4 * 16B f80 return stack)
(define *wasm-rodata-start*       270336)    ; 0x42000
(define *wasm-rodata-limit*       16777216)  ; 16 MiB CWE-400 cap
(define *wasm-heap-size*          262144)    ; 256 KiB C ABI proteus_wasm_heap
(define *wasm-initial-pages*      32)        ; minimum 2 MiB
(define *wasm-max-heap-bytes*     134217728) ; 128 MiB CWE-400/787 cap
(define *wasm-max-heap-pages*     2048)      ; 128 MiB / 65536
(define *wasm-gc-semi-init-bytes* 4194304)   ; 4 MiB default semi-space (64 pages)
(define *wasm-gc-headroom-bytes*  1048576)   ; 1 MiB margin past %hlim for var-size allocs

;; Helper function slot indices inside ctx helper-fns vector
(define *wasm-h-trap*         0)
(define *wasm-h-memcpy*       1)
(define *wasm-h-alloc-bump*   2)
(define *wasm-h-add-ovf*      3)
(define *wasm-h-sub-ovf*      4)
(define *wasm-h-mul-ovf*      5)
(define *wasm-h-host-write*   6)
(define *wasm-h-host-read*    7)
(define *wasm-h-host-clock*   8)
(define *wasm-h-host-io*      9)
(define *wasm-h-emit-byte*    10)
(define *wasm-h-flush*        11)
(define *wasm-h-flush-stderr* 12)
(define *wasm-h-write-char*   13)
(define *wasm-h-write-string* 14)
(define *wasm-h-read-char*    15)
(define *wasm-h-peek-char*    16)
(define *wasm-h-syscall*      17)
(define *wasm-h-grow-pages*   18)
(define *wasm-h-gc-init*      19)
(define *wasm-h-copy-if-heap* 20)
(define *wasm-h-gc-collect*   21)

;; Common type indices in module Type Section
(define *wasm-ty-v->v*          0)  ; () -> ()
(define *wasm-ty-v->i64*        1)  ; () -> i64
(define *wasm-ty-i32->i32*      2)  ; (i32) -> i32
(define *wasm-ty-v->i32*        3)  ; () -> i32
(define *wasm-ty-i32i64->i32*   4)  ; (i32, i64) -> i32
(define *wasm-ty-i32i32i64->i32* 5) ; (i32, i32, i64) -> i32
(define *wasm-ty-i32->v*        6)  ; (i32) -> ()
(define *wasm-ty-3i32->v*       7)  ; (i32, i32, i32) -> ()
(define *wasm-ty-2i64->i64*     8)  ; (i64, i64) -> i64
(define *wasm-ty-3i32->i32*     9)  ; (i32, i32, i32) -> i32 (:wasm-js only)
(define *wasm-ty-4i32->i32*     10) ; (i32, i32, i32, i32) -> i32 (:wasm-js only)
(define *wasm-ty-4i64->i64*     11) ; (i64, i64, i64, i64) -> i64 (:wasm-js only)
(define *wasm-ty-i64->i64*      12) ; (i64) -> i64 (GC copy_if_heap)
(define *wasm-ty-i64->v*        13) ; (i64) -> () (GC collect)

;;; -----------------------------------------------------------------------
;;; 2. Register & Context Helpers
;;; -----------------------------------------------------------------------

(define (%wasm-float-reg? reg)
  (let ((r (cond
             ((and (pair? reg) (eq? (car reg) '%freg)) (cadr reg))
             ((and (pair? reg) (eq? (car reg) '%reg))
              (if (and (pair? (cdr reg)) (pair? (cddr reg))) (caddr reg) (cadr reg)))
             (else reg))))
    (and (symbol? r)
         (if (memq r '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                       %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))
             #t #f))))

(define (%wasm-reg->global-idx reg)
  (cond
    ((symbol? reg)
     (case reg
       ((%ret)  *wasm-g-ret*)
       ((%ret8) *wasm-g-ret*)
       ((%arg0) *wasm-g-arg0*)
       ((%arg1) *wasm-g-arg1*)
       ((%arg2) *wasm-g-arg2*)
       ((%arg3) *wasm-g-arg3*)
       ((%arg4) *wasm-g-arg4*)
       ((%arg5) *wasm-g-arg5*)
       ((%tmp0) *wasm-g-tmp0*)
       ((%tmp1) *wasm-g-tmp1*)
       ((%tmp2) *wasm-g-tmp2*)
       ((%tmp3) *wasm-g-tmp3*)
       ((%hp)   *wasm-g-hp*)
       ((%hlim) *wasm-g-hlim*)
       ((%env)  *wasm-g-env*)
       ((%fp)   *wasm-g-fp*)
       ((%sp)   *wasm-g-sp*)
       ((%f0)   (+ *wasm-g-f0-base* 0))
       ((%f1)   (+ *wasm-g-f0-base* 1))
       ((%f2)   (+ *wasm-g-f0-base* 2))
       ((%f3)   (+ *wasm-g-f0-base* 3))
       ((%f4)   (+ *wasm-g-f0-base* 4))
       ((%f5)   (+ *wasm-g-f0-base* 5))
       ((%f6)   (+ *wasm-g-f0-base* 6))
       ((%f7)   (+ *wasm-g-f0-base* 7))
       ((%f8)   (+ *wasm-g-f0-base* 8))
       ((%f9)   (+ *wasm-g-f0-base* 9))
       ((%f10)  (+ *wasm-g-f0-base* 10))
       ((%f11)  (+ *wasm-g-f0-base* 11))
       ((%f12)  (+ *wasm-g-f0-base* 12))
       ((%f13)  (+ *wasm-g-f0-base* 13))
       ((%f14)  (+ *wasm-g-f0-base* 14))
       ((%f15)  (+ *wasm-g-f0-base* 15))
       (else #f)))
    ((and (pair? reg) (eq? (car reg) '%reg))
     (if (and (pair? (cdr reg)) (pair? (cddr reg)))
         (%wasm-reg->global-idx (caddr reg))
         (%wasm-reg->global-idx (cadr reg))))
    ((and (pair? reg) (eq? (car reg) '%freg))
     (%wasm-reg->global-idx (cadr reg)))
    (else #f)))

(define (%wasm-freg-hi-addr reg)
  (let ((g (%wasm-reg->global-idx reg)))
    (if (and g (>= g *wasm-g-f0-base*) (< g (+ *wasm-g-f0-base* 16)))
        (+ *wasm-rt-xmm-hi-base* (* (- g *wasm-g-f0-base*) 8))
        *wasm-rt-xmm-hi-base*)))

(define (%wasm-emit-vhi-load-i64! buf reg)
  (%wasm-emit-i32-const! buf (%wasm-freg-hi-addr reg))
  (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x00))

(define (%wasm-emit-vhi-store-i64-begin! buf reg)
  (%wasm-emit-i32-const! buf (%wasm-freg-hi-addr reg)))

(define (%wasm-emit-vhi-store-i64-end! buf)
  (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x00))

;;; -----------------------------------------------------------------------
;;; 2b. Typed L_mir_ssa Virtual Local Allocator & Helpers (Issue #1392)
;;; -----------------------------------------------------------------------

(define (%wasm-mty->valtype mty simd?)
  (case mty
    ((bool i8 u8 i16 u16 i32 u32) #x7F)
    ((i64 u64 ptr raw-bits scheme-val f80) #x7E)
    ((f32) #x7D)
    ((f64) #x7C)
    ((v128) (if simd? #x7B 'v128-pair))
    (else (error "wasm-backend: unknown machine type in typed vreg (CWE-843)" mty))))

(define (%wasm-mty-signed? mty)
  (if (memq mty '(i8 i16 i32 i64)) #t #f))

(define (%wasm-vreg-lookup opnd)
  (let ((tbl (car *wasm-cur-vregs*)))
    (if (and tbl (pair? opnd) (eq? (car opnd) '%reg)
             (pair? (cdr opnd)) (pair? (cddr opnd)))
        (let ((sym (caddr opnd)))
          (if (and (symbol? sym) (not (%wasm-reg->global-idx sym)))
              (%wasm-ht-get tbl (symbol->string sym))
              #f))
        #f)))

(define (%wasm-scan-typed-vregs blocks simd?)
  (let ((seen-ht (%wasm-ht-make))
        (i32-box (cons '() '()))
        (i64-box (cons '() '()))
        (f32-box (cons '() '()))
        (f64-box (cons '() '()))
        (v128-box (cons '() '()))
        (pair-box (cons '() '())))
    (letrec ((visit
              (lambda (x)
                (if (pair? x)
                    (if (and (eq? (car x) '%reg) (pair? (cdr x)) (pair? (cddr x)))
                        (let* ((mty (cadr x))
                               (sym (caddr x))
                               (vt (%wasm-mty->valtype mty simd?)))
                          (if (and (symbol? sym) (not (%wasm-reg->global-idx sym)))
                              (let* ((k (symbol->string sym))
                                     (prev (%wasm-ht-get seen-ht k)))
                                (if prev
                                    (if (not (eq? prev mty))
                                        (error "wasm-backend: conflicting mty for virtual register (CWE-843)"
                                               (list sym prev mty)))
                                    (begin
                                      (%wasm-ht-set! seen-ht k mty)
                                      (cond
                                        ((eq? vt 'v128-pair)
                                         (set-car! pair-box (cons (cons sym mty) (car pair-box))))
                                        ((= vt #x7F)
                                         (set-car! i32-box (cons (cons sym mty) (car i32-box))))
                                        ((= vt #x7E)
                                         (set-car! i64-box (cons (cons sym mty) (car i64-box))))
                                        ((= vt #x7D)
                                         (set-car! f32-box (cons (cons sym mty) (car f32-box))))
                                        ((= vt #x7C)
                                         (set-car! f64-box (cons (cons sym mty) (car f64-box))))
                                        (else
                                         (set-car! v128-box (cons (cons sym mty) (car v128-box))))))))))
                        (begin
                          (visit (car x))
                          (visit (cdr x))))))))
      (let bloop ((bs blocks))
        (if (pair? bs)
            (let ((blk (car bs)))
              (visit (caddr blk))
              (visit (cadddr blk))
              (bloop (cdr bs)))))
      (let* ((i32s (reverse (car i32-box)))
             (i64s (reverse (car i64-box)))
             (pairs (reverse (car pair-box)))
             (f32s (reverse (car f32-box)))
             (f64s (reverse (car f64-box)))
             (v128s (reverse (car v128-box)))
             (total (+ (+ (length i32s) (length i64s))
                       (+ (+ (length pairs) (length f32s))
                          (+ (length f64s) (length v128s))))))
        (if (= total 0)
            (cons *wasm-std-locals-bv* #f)
            (let* ((vreg-ht (%wasm-ht-make))
                   (next-box (cons 6 '()))
                   (alloc! (lambda () (let ((i (car next-box))) (set-car! next-box (+ i 1)) i)))
                   (extra-box (cons '() '()))
                   (add-group!
                    (lambda (xs vt)
                      (if (pair? xs)
                          (begin
                            (set-car! extra-box (cons (cons (length xs) vt) (car extra-box)))
                            (for-each (lambda (p)
                                        (%wasm-ht-set! vreg-ht
                                                       (symbol->string (car p))
                                                       (vector (car p) (cdr p) vt (alloc!))))
                                      xs))))))
              (add-group! i32s #x7F)
              (let ((n-i64 (+ (length i64s) (* 2 (length pairs)))))
                (if (> n-i64 0)
                    (begin
                      (set-car! extra-box (cons (cons n-i64 #x7E) (car extra-box)))
                      (for-each (lambda (p)
                                  (%wasm-ht-set! vreg-ht
                                                 (symbol->string (car p))
                                                 (vector (car p) (cdr p) #x7E (alloc!))))
                                i64s)
                      (for-each (lambda (p)
                                  (let* ((lo (alloc!))
                                         (hi (alloc!)))
                                    (%wasm-ht-set! vreg-ht
                                                   (symbol->string (car p))
                                                   (vector (car p) (cdr p) 'v128-pair (cons lo hi)))))
                                pairs))))
              (add-group! f32s #x7D)
              (add-group! f64s #x7C)
              (add-group! v128s #x7B)
              (cons (%wasm-encode-locals-list
                     (append '((2 . #x7F) (3 . #x7E) (1 . #x7C))
                             (reverse (car extra-box))))
                    vreg-ht)))))))

(define (%wasm-emit-i32-norm! buf mty)
  (case mty
    ((bool)
     (%wasm-emit-i32-const! buf 1)
     (%wasm-buf-u8! buf #x71))
    ((u8)
     (%wasm-emit-i32-const! buf 255)
     (%wasm-buf-u8! buf #x71))
    ((i8)
     (%wasm-emit-i32-const! buf 24)
     (%wasm-buf-u8! buf #x74)
     (%wasm-emit-i32-const! buf 24)
     (%wasm-buf-u8! buf #x75))
    ((u16)
     (%wasm-emit-i32-const! buf 65535)
     (%wasm-buf-u8! buf #x71))
    ((i16)
     (%wasm-emit-i32-const! buf 16)
     (%wasm-buf-u8! buf #x74)
     (%wasm-emit-i32-const! buf 16)
     (%wasm-buf-u8! buf #x75))))

(define (%wasm-emit-v128-read-lo-i64! buf opnd)
  (let ((vi (%wasm-vreg-lookup opnd)))
    (if (and vi (eq? (vector-ref vi 2) 'v128-pair))
        (%wasm-emit-lget! buf (car (vector-ref vi 3)))
        (begin
          (%wasm-emit-read-f64! buf opnd)
          (%wasm-buf-u8! buf #xBD)))))

(define (%wasm-emit-v128-read-hi-i64! buf opnd)
  (let ((vi (%wasm-vreg-lookup opnd)))
    (if (and vi (eq? (vector-ref vi 2) 'v128-pair))
        (%wasm-emit-lget! buf (cdr (vector-ref vi 3)))
        (%wasm-emit-vhi-load-i64! buf opnd))))

(define (%wasm-emit-v128-store-lo-i64-begin! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (if (not (and vi (eq? (vector-ref vi 2) 'v128-pair)))
        (%wasm-emit-fdst-begin! buf dst))))

(define (%wasm-emit-v128-store-lo-i64-end! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (if (and vi (eq? (vector-ref vi 2) 'v128-pair))
        (%wasm-emit-lset! buf (car (vector-ref vi 3)))
        (begin
          (%wasm-buf-u8! buf #xBF)
          (%wasm-emit-fdst-end! buf dst)))))

(define (%wasm-emit-v128-store-hi-i64-begin! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (if (not (and vi (eq? (vector-ref vi 2) 'v128-pair)))
        (%wasm-emit-vhi-store-i64-begin! buf dst))))

(define (%wasm-emit-v128-store-hi-i64-end! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (if (and vi (eq? (vector-ref vi 2) 'v128-pair))
        (%wasm-emit-lset! buf (cdr (vector-ref vi 3)))
        (%wasm-emit-vhi-store-i64-end! buf))))

(define (%wasm-emit-simd-op! buf subop)
  (%wasm-buf-u8! buf #xFD)
  (%wasm-buf-uleb! buf subop))

(define (%wasm-v128-simd-opnd? opnd)
  (let ((vi (%wasm-vreg-lookup opnd)))
    (and vi (equal? (vector-ref vi 2) #x7B))))

(define (%wasm-emit-v128-i32x2-op! buf sub?)
  ;; Expects two i64 values in *wasm-loc-t0* (dst) and *wasm-loc-t1* (src); pushes combined i64 result
  (let ((op32 (if sub? #x6B #x6A)))
    ;; lo32 = (i64.extend_i32_u (i32.add/sub (i32.wrap_i64 t0) (i32.wrap_i64 t1)))
    (%wasm-emit-lget! buf *wasm-loc-t0*)
    (%wasm-buf-u8! buf #xA7)
    (%wasm-emit-lget! buf *wasm-loc-t1*)
    (%wasm-buf-u8! buf #xA7)
    (%wasm-buf-u8! buf op32)
    (%wasm-buf-u8! buf #xAD)
    ;; hi32 = (i64.shl (i64.extend_i32_u (i32.add/sub (i32.wrap_i64 (t0 >> 32)) (i32.wrap_i64 (t1 >> 32)))) 32)
    (%wasm-emit-lget! buf *wasm-loc-t0*)
    (%wasm-emit-i64-const! buf 32)
    (%wasm-buf-u8! buf #x88)
    (%wasm-buf-u8! buf #xA7)
    (%wasm-emit-lget! buf *wasm-loc-t1*)
    (%wasm-emit-i64-const! buf 32)
    (%wasm-buf-u8! buf #x88)
    (%wasm-buf-u8! buf #xA7)
    (%wasm-buf-u8! buf op32)
    (%wasm-buf-u8! buf #xAD)
    (%wasm-emit-i64-const! buf 32)
    (%wasm-buf-u8! buf #x86)
    (%wasm-buf-u8! buf #x84)))

;; O(1) string-keyed hash table (1024 buckets) for large modules (Issue #1196)
(define (%wasm-str-hash s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 0))
      (if (>= i n)
          (modulo h 1024)
          (loop (+ i 1)
                (modulo (+ (* h 31) (char->integer (string-ref s i))) 1048576))))))

(define (%wasm-ht-make)
  (make-vector 1024 '()))

(define (%wasm-ht-set! ht k v)
  (let* ((idx (%wasm-str-hash k))
         (b (vector-ref ht idx)))
    (vector-set! ht idx (cons (cons k v) b))))

(define (%wasm-ht-get ht k)
  (let ((hit (assoc k (vector-ref ht (%wasm-str-hash k)))))
    (if hit (cdr hit) #f)))

;; ctx vector (length 17):
;;  0: fn-idx-ht       hash table (sanitized-lbl -> func-idx)
;;  1: fn-table-ht     hash table (sanitized-lbl -> table-idx)
;;  2: gvar-idx-ht     hash table (mangled-var -> global-idx)
;;  3: data-addr-ht    hash table (sanitized-lbl -> addr-i32)
;;  4: helper-fns      vector of helper func indices
;;  5: label->idx      ((lbl . bb-idx) ...)
;;  6: label->params   ((lbl . params) ...)
;;  7: return-mode     'void | 'i64-ret
;;  8: fn-syms         list of LIR function raw symbols
;;  9: data-syms       list of LIR data raw symbols
;; 10: host-mode       'standalone | 'wasm-js
;; 11: gc-enabled?     boolean
;; 12: has-exn?        boolean (module uses %push-handler or %raise)
;; 13: fn-has-handlers boolean (current function uses %push-handler)
;; 14: frame-size      non-negative integer frame size for GC root scan
;; 15: is-gc-helper?   boolean
;; 16: reloc-rec       #f (direct module) or #(sym-ht rev-syms-box sym-cnt-box cur-relocs-box)

(define (%wasm-make-ctx-reloc fn-idx-ht fn-table-ht gvar-idx-ht data-addr-ht helper-fns
                              label->idx label->params return-mode fn-syms data-syms host-mode
                              gc-enabled? has-exn? fn-has-handlers? frame-size is-gc-helper? reloc-rec)
  (vector fn-idx-ht fn-table-ht gvar-idx-ht data-addr-ht helper-fns
          label->idx label->params return-mode fn-syms data-syms host-mode
          gc-enabled? has-exn? fn-has-handlers? frame-size is-gc-helper? reloc-rec))

(define (%wasm-make-ctx fn-idx-ht fn-table-ht gvar-idx-ht data-addr-ht helper-fns
                        label->idx label->params return-mode fn-syms data-syms host-mode
                        gc-enabled? has-exn? fn-has-handlers? frame-size is-gc-helper?)
  (%wasm-make-ctx-reloc fn-idx-ht fn-table-ht gvar-idx-ht data-addr-ht helper-fns
                        label->idx label->params return-mode fn-syms data-syms host-mode
                        gc-enabled? has-exn? fn-has-handlers? frame-size is-gc-helper? #f))

(define (%wasm-ctx-reloc-rec ctx)
  (vector-ref ctx 16))

(define (%wasm-reloc-intern-sym! rec key kind)
  ;; key: string, kind: 'func | 'data | 'global
  ;; Returns sym-idx (integer)
  (let* ((sym-ht (vector-ref rec 0))
         (full-key (string-append (symbol->string kind) ":" key))
         (hit (%wasm-ht-get sym-ht full-key)))
    (if hit
        hit
        (let ((idx (car (vector-ref rec 2))))
          (set-car! (vector-ref rec 2) (+ idx 1))
          (%wasm-ht-set! sym-ht full-key idx)
          (set-car! (vector-ref rec 1) (cons (list idx kind key) (car (vector-ref rec 1))))
          idx))))

(define (%wasm-reloc-record! rec rt off sym-idx addend)
  (set-car! (vector-ref rec 3) (cons (list rt off sym-idx addend) (car (vector-ref rec 3)))))

(define (%wasm-helper-slot->sym-name h-slot)
  (cond
    ((= h-slot *wasm-h-trap*)         "__proteus_rt_trap")
    ((= h-slot *wasm-h-memcpy*)       "__proteus_rt_memcpy")
    ((= h-slot *wasm-h-alloc-bump*)   "__proteus_rt_alloc_bump")
    ((= h-slot *wasm-h-add-ovf*)      "__proteus_rt_add_ovf")
    ((= h-slot *wasm-h-sub-ovf*)      "__proteus_rt_sub_ovf")
    ((= h-slot *wasm-h-mul-ovf*)      "__proteus_rt_mul_ovf")
    ((= h-slot *wasm-h-flush*)        "__proteus_rt_flush")
    ((= h-slot *wasm-h-flush-stderr*) "__proteus_rt_flush_stderr")
    ((= h-slot *wasm-h-write-char*)   "__proteus_rt_write_char")
    ((= h-slot *wasm-h-write-string*) "__proteus_rt_write_string")
    ((= h-slot *wasm-h-read-char*)    "__proteus_rt_read_char")
    ((= h-slot *wasm-h-peek-char*)    "__proteus_rt_peek_char")
    ((= h-slot *wasm-h-syscall*)      "__proteus_rt_syscall")
    ((= h-slot *wasm-h-gc-collect*)   "__proteus_rt_gc_collect")
    (else (error "wasm-backend: unknown helper slot for relocation" h-slot))))

(define (%wasm-rt-meta-addr key)
  (cond
    ((string=? key "proteus_gc_state")          *wasm-rt-gc-state*)
    ((string=? key "proteus_safepoint_flag")    *wasm-rt-safepoint-flag*)
    ((string=? key "proteus_environ")           *wasm-rt-environ*)
    ((string=? key "proteus_symtab_bounds")     *wasm-rt-symtab-bounds*)
    ((string=? key "proteus_hexp_bounds")       *wasm-rt-hexp-bounds*)
    ((string=? key "proteus_host_export_table") *wasm-rt-hexp-table*)
    ((string=? key "proteus_heap_limit")        *wasm-rt-heap-limit*)
    ((string=? key "__proteus_stackmap_table")  *wasm-rt-stackmap-table*)
    ((string=? key "proteus_initial_heap")      *wasm-rt-initial-heap*)
    (else #f)))

(define (%wasm-emit-call-sym! buf ctx sym-name)
  (let ((rec (%wasm-ctx-reloc-rec ctx)))
    (if rec
        (let ((sidx (%wasm-reloc-intern-sym! rec sym-name 'func)))
          (%wasm-buf-u8! buf #x10)
          (%wasm-reloc-record! rec 0 (%wasm-buf-len buf) sidx 0)
          (%wasm-buf-uleb5! buf 0))
        (let ((fidx (%wasm-ctx-fn-idx ctx sym-name)))
          (if (not fidx)
              (error "wasm-backend: unresolved call target" sym-name))
          (%wasm-emit-call! buf fidx)))))

(define (%wasm-emit-helper-call! buf ctx h-slot)
  (let ((rec (%wasm-ctx-reloc-rec ctx)))
    (if rec
        (%wasm-emit-call-sym! buf ctx (%wasm-helper-slot->sym-name h-slot))
        (%wasm-emit-call! buf (%wasm-ctx-helper ctx h-slot)))))

(define (%wasm-emit-gget-sym! buf ctx gname)
  (let ((rec (%wasm-ctx-reloc-rec ctx)))
    (if rec
        (let ((sidx (%wasm-reloc-intern-sym! rec gname 'global)))
          (%wasm-buf-u8! buf #x23)
          (%wasm-reloc-record! rec 7 (%wasm-buf-len buf) sidx 0)
          (%wasm-buf-uleb5! buf 0))
        (let ((gidx (%wasm-ctx-gvar-idx ctx gname)))
          (if (not gidx)
              (error "wasm-backend: unresolved %global-ref" gname))
          (%wasm-emit-gget! buf gidx)))))

(define (%wasm-emit-gset-sym! buf ctx gname)
  (let ((rec (%wasm-ctx-reloc-rec ctx)))
    (if rec
        (let ((sidx (%wasm-reloc-intern-sym! rec gname 'global)))
          (%wasm-buf-u8! buf #x24)
          (%wasm-reloc-record! rec 7 (%wasm-buf-len buf) sidx 0)
          (%wasm-buf-uleb5! buf 0))
        (let ((gidx (%wasm-ctx-gvar-idx ctx gname)))
          (if (not gidx)
              (error "wasm-backend: unresolved %global-set!" gname))
          (%wasm-emit-gset! buf gidx)))))

(define (%wasm-emit-i64-reloc! buf ctx rt sym-name sym-kind addend)
  (let* ((rec (%wasm-ctx-reloc-rec ctx))
         (sidx (%wasm-reloc-intern-sym! rec sym-name sym-kind)))
    (%wasm-buf-u8! buf #x42)
    (%wasm-reloc-record! rec rt (%wasm-buf-len buf) sidx addend)
    (%wasm-buf-sleb64-10! buf 0)))

(define (%wasm-emit-fn-table-or-data-ref! buf ctx key tag-off rt-data rt-func)
  (cond
    ((%wasm-rt-meta-addr key)
     (%wasm-emit-i64-const! buf (+ (%wasm-rt-meta-addr key) tag-off)))
    ((%wasm-ctx-data-addr ctx key)
     (%wasm-emit-i64-reloc! buf ctx rt-data key 'data tag-off))
    ((and (or (string-starts-with? key ".L_qpair_")
              (string-starts-with? key "proteus_L_qpair_")
              (string-starts-with? key ".L_qvec_")
              (string-starts-with? key "proteus_L_qvec_"))
          (not (%wasm-ctx-fn-idx ctx key)))
     (%wasm-emit-i64-reloc! buf ctx rt-data key 'data tag-off))
    (else
     (%wasm-emit-i64-reloc! buf ctx rt-func key 'func 0))))

(define (%wasm-ctx-fn-idx ctx sname)
  (%wasm-ht-get (vector-ref ctx 0) sname))

(define (%wasm-ctx-fn-table ctx sname)
  (%wasm-ht-get (vector-ref ctx 1) sname))

(define (%wasm-ctx-gvar-idx ctx mname)
  (%wasm-ht-get (vector-ref ctx 2) mname))

(define (%wasm-ctx-data-addr ctx sname)
  (%wasm-ht-get (vector-ref ctx 3) sname))

(define (%wasm-ctx-helper ctx slot)
  (vector-ref (vector-ref ctx 4) slot))

(define (%wasm-ctx-lbl-idx ctx lbl)
  (let ((hit (assq lbl (vector-ref ctx 5))))
    (if hit (cdr hit) #f)))

(define (%wasm-ctx-lbl-params ctx lbl)
  (let ((hit (assq lbl (vector-ref ctx 6))))
    (if hit (cdr hit) '())))

(define (%wasm-ctx-return-mode ctx) (vector-ref ctx 7))
(define (%wasm-ctx-fn-syms ctx) (vector-ref ctx 8))
(define (%wasm-ctx-data-syms ctx) (vector-ref ctx 9))
(define (%wasm-ctx-host-mode ctx) (vector-ref ctx 10))
(define (%wasm-ctx-gc-enabled? ctx) (vector-ref ctx 11))
(define (%wasm-ctx-has-exn? ctx) (vector-ref ctx 12))
(define (%wasm-ctx-fn-has-handlers? ctx) (vector-ref ctx 13))
(define (%wasm-ctx-frame-size ctx) (vector-ref ctx 14))
(define (%wasm-ctx-is-gc-helper? ctx) (vector-ref ctx 15))
(define (%wasm-ctx-gc-collect-fidx ctx)
  (if (vector-ref ctx 11)
      (vector-ref (vector-ref ctx 4) *wasm-h-gc-collect*)
      #f))

(define (%wasm-lbl-key lbl)
  (c-sanitize-label lbl))

;;; -----------------------------------------------------------------------
;;; 3. Low-Level Emit Helpers
;;; -----------------------------------------------------------------------

(define (%wasm-emit-gget! buf gidx)
  (%wasm-buf-u8! buf #x23) (%wasm-buf-uleb! buf gidx))

(define (%wasm-emit-gset! buf gidx)
  (%wasm-buf-u8! buf #x24) (%wasm-buf-uleb! buf gidx))

(define (%wasm-emit-lget! buf lidx)
  (%wasm-buf-u8! buf #x20) (%wasm-buf-uleb! buf lidx))

(define (%wasm-emit-lset! buf lidx)
  (%wasm-buf-u8! buf #x21) (%wasm-buf-uleb! buf lidx))

(define (%wasm-emit-i32-const! buf n)
  (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf n))

(define (%wasm-emit-i64-const! buf n)
  (%wasm-buf-u8! buf #x42) (%wasm-buf-sleb64! buf n))

(define (%wasm-emit-call! buf fidx)
  (%wasm-buf-u8! buf #x10) (%wasm-buf-uleb! buf fidx))

(define (%wasm-emit-call-indirect-v! buf)
  (%wasm-buf-u8! buf #x11)
  (%wasm-buf-uleb! buf *wasm-ty-v->v*)
  (%wasm-buf-u8! buf #x00))

(define (%wasm-inline-memarg-offset? offset)
  (and (integer? offset) (>= offset 0) (<= offset 65535)))

(define (%wasm-emit-memop! buf opcode offset)
  (%wasm-buf-u8! buf opcode)
  (%wasm-buf-u8! buf #x00)
  (%wasm-buf-uleb! buf (if (%wasm-inline-memarg-offset? offset) offset 0)))

(define (%wasm-emit-addr-base-i32! buf base offset)
  (if (%wasm-inline-memarg-offset? offset)
      (%wasm-emit-addr-offset-i32! buf base 0)
      (%wasm-emit-addr-offset-i32! buf base offset)))

(define (%wasm-emit-addr-offset-i32! buf base offset)
  ;; Pushes i32 effective address of (base + offset) onto stack
  (%wasm-emit-read-i32! buf base)
  (cond
    ((and (pair? offset) (eq? (car offset) '%sib))
     (let ((idx (cadr offset))
           (scale (caddr offset))
           (disp (cadddr offset)))
       (%wasm-emit-read-i32! buf idx)
       (if (not (= scale 1))
           (begin
             (%wasm-emit-i32-const! buf scale)
             (%wasm-buf-u8! buf #x6C))) ; i32.mul
       (%wasm-buf-u8! buf #x6A) ; i32.add
       (if (not (= disp 0))
           (begin
             (%wasm-emit-i32-const! buf disp)
             (%wasm-buf-u8! buf #x6A)))))
    ((integer? offset)
     (if (not (= offset 0))
         (begin
           (%wasm-emit-i32-const! buf offset)
           (%wasm-buf-u8! buf #x6A)))) ; i32.add
    (else
     (%wasm-emit-read-i32! buf offset)
     (%wasm-buf-u8! buf #x6A))))

(define (%wasm-emit-read-i32! buf opnd)
  (cond
    ((integer? opnd)
     (%wasm-emit-i32-const! buf opnd))
    ((%wasm-vreg-lookup opnd)
     => (lambda (vi)
          (let ((vt (vector-ref vi 2))
                (idx (vector-ref vi 3)))
            (if (equal? vt #x7F)
                (%wasm-emit-lget! buf idx)
                (begin
                  (%wasm-emit-read-opnd! buf opnd)
                  (%wasm-buf-u8! buf #xA7))))))
    (else
     (%wasm-emit-read-opnd! buf opnd)
     (%wasm-buf-u8! buf #xA7))))

(define (%wasm-emit-read-f32! buf opnd)
  (let ((vi (%wasm-vreg-lookup opnd)))
    (if (and vi (equal? (vector-ref vi 2) #x7D))
        (%wasm-emit-lget! buf (vector-ref vi 3))
        (begin
          (%wasm-emit-read-f64! buf opnd)
          (%wasm-buf-u8! buf #xB6)))))

(define (%wasm-emit-read-opnd! buf opnd)
  (cond
    ((eq? opnd '%ret8)
     (%wasm-emit-gget! buf *wasm-g-ret*)
     (%wasm-emit-i64-const! buf 255)
     (%wasm-buf-u8! buf #x83)) ; i64.and
    ((symbol? opnd)
     (let ((g (%wasm-reg->global-idx opnd)))
       (if (not g)
           (error "wasm-backend: unknown register operand" opnd))
       (%wasm-emit-gget! buf g)))
    ((integer? opnd)
     (%wasm-emit-i64-const! buf opnd))
    ((pair? opnd)
     (case (car opnd)
       ((%reg %freg)
        (let ((vi (%wasm-vreg-lookup opnd)))
          (if vi
              (let ((mty (vector-ref vi 1))
                    (vt (vector-ref vi 2))
                    (idx (vector-ref vi 3)))
                (cond
                  ((equal? vt #x7E)
                   (%wasm-emit-lget! buf idx))
                  ((equal? vt #x7F)
                   (%wasm-emit-lget! buf idx)
                   (%wasm-buf-u8! buf (if (%wasm-mty-signed? mty) #xAC #xAD)))
                  ((equal? vt #x7C)
                   (%wasm-emit-lget! buf idx)
                   (%wasm-buf-u8! buf #xBD))
                  ((equal? vt #x7D)
                   (%wasm-emit-lget! buf idx)
                   (%wasm-buf-u8! buf #xBC)
                   (%wasm-buf-u8! buf #xAD))
                  (else
                   (error "wasm-backend: cannot read v128 as scalar i64" opnd))))
              (let ((g (%wasm-reg->global-idx opnd)))
                (if (not g)
                    (error "wasm-backend: unknown wrapped register operand" opnd))
                (%wasm-emit-gget! buf g)))))
       ((%stack)
        (%wasm-emit-addr-base-i32! buf '%sp (cadr opnd))
        (%wasm-emit-memop! buf #x29 (cadr opnd))) ; i64.load
       ((%mem)
        (%wasm-emit-addr-base-i32! buf (cadr opnd) (caddr opnd))
        (%wasm-emit-memop! buf #x29 (caddr opnd))) ; i64.load
       (else
        (error "wasm-backend: unknown operand form" opnd))))
    (else
     (error "wasm-backend: invalid operand" opnd))))

(define (%wasm-emit-dst-begin! buf dst)
  (cond
    ((eq? dst '%ret8)
     (%wasm-emit-gget! buf *wasm-g-ret*)
     (%wasm-emit-i64-const! buf -256)
     (%wasm-buf-u8! buf #x83)) ; i64.and
    ((symbol? dst)
     (if (not (%wasm-reg->global-idx dst))
         (error "wasm-backend: unknown destination register" dst)))
    ((pair? dst)
     (case (car dst)
       ((%reg %freg)
        (if (and (not (%wasm-vreg-lookup dst)) (not (%wasm-reg->global-idx dst)))
            (error "wasm-backend: unknown wrapped destination register" dst)))
       ((%stack)
        (%wasm-emit-addr-base-i32! buf '%sp (cadr dst)))
       ((%mem)
        (%wasm-emit-addr-base-i32! buf (cadr dst) (caddr dst)))
       (else
        (error "wasm-backend: unknown destination operand" dst))))
    (else
     (error "wasm-backend: invalid destination operand" dst))))

(define (%wasm-emit-dst-end! buf dst)
  (cond
    ((eq? dst '%ret8)
     (%wasm-emit-i64-const! buf 255)
     (%wasm-buf-u8! buf #x83) ; i64.and
     (%wasm-buf-u8! buf #x84) ; i64.or
     (%wasm-emit-gset! buf *wasm-g-ret*))
    ((symbol? dst)
     (let ((g (%wasm-reg->global-idx dst)))
       (if (not g)
           (error "wasm-backend: unknown destination register" dst))
       (%wasm-emit-gset! buf g)))
    ((pair? dst)
     (case (car dst)
       ((%reg %freg)
        (let ((vi (%wasm-vreg-lookup dst)))
          (if vi
              (let ((mty (vector-ref vi 1))
                    (vt (vector-ref vi 2))
                    (idx (vector-ref vi 3)))
                (cond
                  ((equal? vt #x7E)
                   (%wasm-emit-lset! buf idx))
                  ((equal? vt #x7F)
                   (%wasm-buf-u8! buf #xA7)
                   (%wasm-emit-i32-norm! buf mty)
                   (%wasm-emit-lset! buf idx))
                  ((equal? vt #x7C)
                   (%wasm-buf-u8! buf #xBF)
                   (%wasm-emit-lset! buf idx))
                  ((equal? vt #x7D)
                   (%wasm-buf-u8! buf #xA7)
                   (%wasm-buf-u8! buf #xBE)
                   (%wasm-emit-lset! buf idx))
                  (else
                   (error "wasm-backend: cannot write scalar i64 to v128" dst))))
              (let ((g (%wasm-reg->global-idx dst)))
                (if (not g)
                    (error "wasm-backend: unknown wrapped destination register" dst))
                (%wasm-emit-gset! buf g)))))
       ((%stack)
        (%wasm-emit-memop! buf #x37 (cadr dst))) ; i64.store
       ((%mem)
        (%wasm-emit-memop! buf #x37 (caddr dst))) ; i64.store
       (else
        (error "wasm-backend: unknown destination operand" dst))))
    (else
     (error "wasm-backend: invalid destination operand" dst))))

(define (%wasm-emit-read-f64! buf opnd)
  (let ((vi (%wasm-vreg-lookup opnd)))
    (cond
      ((and vi (equal? (vector-ref vi 2) #x7C))
       (%wasm-emit-lget! buf (vector-ref vi 3)))
      ((and vi (equal? (vector-ref vi 2) #x7D))
       (%wasm-emit-lget! buf (vector-ref vi 3))
       (%wasm-buf-u8! buf #xBB)) ; f64.promote_f32
      ((%wasm-float-reg? opnd)
       (%wasm-emit-read-opnd! buf opnd))
      (else
       (%wasm-emit-read-opnd! buf opnd)
       (%wasm-buf-u8! buf #xBF))))) ; f64.reinterpret_i64

(define (%wasm-emit-fdst-begin! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (cond
      (vi #f)
      ((%wasm-float-reg? dst)
       (if (not (%wasm-reg->global-idx dst))
           (error "wasm-backend: unknown destination float register" dst)))
      (else (%wasm-emit-dst-begin! buf dst)))))

(define (%wasm-emit-fdst-end! buf dst)
  (let ((vi (%wasm-vreg-lookup dst)))
    (cond
      (vi
       (let ((vt (vector-ref vi 2))
             (idx (vector-ref vi 3)))
         (cond
           ((equal? vt #x7C)
            (%wasm-emit-lset! buf idx))
           ((equal? vt #x7D)
            (%wasm-buf-u8! buf #xB6) ; f32.demote_f64
            (%wasm-emit-lset! buf idx))
           ((equal? vt #x7E)
            (%wasm-buf-u8! buf #xBD) ; i64.reinterpret_f64
            (%wasm-emit-lset! buf idx))
           (else
            (%wasm-buf-u8! buf #xBD)
            (%wasm-emit-dst-end! buf dst)))))
      ((%wasm-float-reg? dst)
       (let ((g (%wasm-reg->global-idx dst)))
         (if (not g)
             (error "wasm-backend: unknown destination float register" dst))
         (%wasm-emit-gset! buf g)))
      (else
       (%wasm-buf-u8! buf #xBD) ; i64.reinterpret_f64
       (%wasm-emit-dst-end! buf dst)))))

(define (%wasm-emit-i32-binop! buf vi src op32)
  (let ((mty (vector-ref vi 1))
        (idx (vector-ref vi 3)))
    (%wasm-emit-lget! buf idx)
    (%wasm-emit-read-i32! buf src)
    (%wasm-buf-u8! buf op32)
    (%wasm-emit-i32-norm! buf mty)
    (%wasm-emit-lset! buf idx)))

(define (%wasm-emit-binop! buf dst src opcode)
  (%wasm-emit-dst-begin! buf dst)
  (%wasm-emit-read-opnd! buf dst)
  (%wasm-emit-read-opnd! buf src)
  (%wasm-buf-u8! buf opcode)
  (%wasm-emit-dst-end! buf dst))

(define (%wasm-cc-cmp-opcode cc-raw)
  (let ((cc (if (symbol? cc-raw) (symbol->string cc-raw) cc-raw)))
    (cond
      ((or (string=? cc "je")  (string=? cc "sete"))  #x51) ; i64.eq
      ((or (string=? cc "jne") (string=? cc "setne")) #x52) ; i64.ne
      ((or (string=? cc "jl")  (string=? cc "setl"))  #x53) ; i64.lt_s
      ((or (string=? cc "jb")  (string=? cc "setb"))  #x54) ; i64.lt_u
      ((or (string=? cc "jg")  (string=? cc "setg"))  #x55) ; i64.gt_s
      ((or (string=? cc "ja")  (string=? cc "seta"))  #x56) ; i64.gt_u
      ((or (string=? cc "jle") (string=? cc "setle")) #x57) ; i64.le_s
      ((or (string=? cc "jbe") (string=? cc "setbe")) #x58) ; i64.le_u
      ((or (string=? cc "jge") (string=? cc "setge")) #x59) ; i64.ge_s
      ((or (string=? cc "jae") (string=? cc "setae")) #x5A) ; i64.ge_u
      (else #f))))

(define (%wasm-emit-cond-i32! buf cc-raw)
  (let ((cc (if (symbol? cc-raw) (symbol->string cc-raw) cc-raw)))
    (cond
      ((or (string=? cc "jp") (string=? cc "jpe"))
       (%wasm-emit-gget! buf *wasm-g-cmp-pf*))
      ((or (string=? cc "jnp") (string=? cc "jpo"))
       (%wasm-emit-gget! buf *wasm-g-cmp-pf*)
       (%wasm-buf-u8! buf #x45)) ; i32.eqz
      (else
       (let ((op (%wasm-cc-cmp-opcode cc)))
         (if (not op)
             (error "wasm-backend: unknown condition code" cc))
         (%wasm-emit-gget! buf *wasm-g-cmp-s1*)
         (%wasm-emit-gget! buf *wasm-g-cmp-s2*)
         (%wasm-buf-u8! buf op))))))

(define (%wasm-emit-fused-cmp! buf ctx cmp-inst use-inst dispatch-depth extra-depth)
  (let ((lhs (cadr cmp-inst))
        (rhs (caddr cmp-inst))
        (uop (car use-inst)))
    (case uop
      ((%jump-cond)
       (%wasm-emit-read-opnd! buf lhs)
       (%wasm-emit-read-opnd! buf rhs)
       (%wasm-buf-u8! buf (%wasm-cc-cmp-opcode (cadr use-inst)))
       (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-branch-to-target! buf (caddr use-inst) '() ctx dispatch-depth (+ extra-depth 1))
       (%wasm-buf-u8! buf #x0B))
      ((%jump-if-zero)
       (%wasm-emit-read-opnd! buf lhs)
       (%wasm-emit-read-opnd! buf rhs)
       (%wasm-buf-u8! buf #x51) ; i64.eq
       (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-branch-to-target! buf (cadr use-inst) '() ctx dispatch-depth (+ extra-depth 1))
       (%wasm-buf-u8! buf #x0B))
      ((%set-boolean)
       (let ((dst (cadr use-inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf *wasm-val-true*)
         (%wasm-emit-i64-const! buf *wasm-val-false*)
         (%wasm-emit-read-opnd! buf lhs)
         (%wasm-emit-read-opnd! buf rhs)
         (%wasm-buf-u8! buf (%wasm-cc-cmp-opcode (caddr use-inst)))
         (%wasm-buf-u8! buf #x1B) ; select
         (%wasm-emit-dst-end! buf dst)))
      ((%setb %setbe %seta %setae)
       (let ((dst (cadr use-inst))
             (cmp-op (case uop ((%setb) #x54) ((%setbe) #x58) ((%seta) #x56) (else #x5A))))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf lhs)
         (%wasm-emit-read-opnd! buf rhs)
         (%wasm-buf-u8! buf cmp-op)
         (%wasm-buf-u8! buf #xAD) ; i64.extend_i32_u
         (%wasm-emit-dst-end! buf dst)))
      (else
       (error "wasm-backend: invalid fused cmp consumer" uop)))))

(define (%wasm-emit-parallel-copy! buf target-lbl args ctx)
  (let* ((params (%wasm-ctx-lbl-params ctx target-lbl))
         (has-virt?
          (let ploop ((ps params))
            (and (pair? ps)
                 (or (if (%wasm-vreg-lookup (car ps)) #t #f)
                     (ploop (cdr ps)))))))
    (if (not has-virt?)
        (let ((plan (lir-parallel-copy-plan-for-params
                     params args c-param-location #f
                     *lir-pmov-gpr-scratch-pool* *lir-pmov-fpr-scratch-pool* #f)))
          (let sloop ((ss plan))
            (if (pair? ss)
                (let* ((step (car ss))
                       (loc (car step))
                       (arg (cdr step)))
                  (cond
                    ((or (lir-pmov-float-loc? loc) (lir-pmov-float-loc? arg))
                     (cond
                       ((and (lir-pmov-float-loc? loc) (lir-pmov-float-loc? arg))
                        (%wasm-emit-fdst-begin! buf loc)
                        (%wasm-emit-read-f64! buf arg)
                        (%wasm-emit-fdst-end! buf loc))
                       ((lir-pmov-float-loc? loc)
                        (%wasm-emit-fdst-begin! buf loc)
                        (%wasm-emit-addr-base-i32! buf '%sp (cadr arg))
                        (%wasm-emit-memop! buf #x2B (cadr arg))
                        (%wasm-emit-fdst-end! buf loc))
                       (else
                        (%wasm-emit-addr-base-i32! buf '%sp (cadr loc))
                        (%wasm-emit-read-f64! buf arg)
                        (%wasm-emit-memop! buf #x39 (cadr loc)))))
                    (else
                     (%wasm-emit-dst-begin! buf loc)
                     (%wasm-emit-read-opnd! buf arg)
                     (%wasm-emit-dst-end! buf loc)))
                  (sloop (cdr ss))))))
        ;; Cycle-safe stack-based parallel copy for typed virtual locals (Issue #1392)
        (let ((pairs
               (let collect ((ps params) (as args) (acc '()))
                 (if (or (null? ps) (null? as))
                     (reverse acc)
                     (let* ((p (car ps))
                            (a (car as))
                            (pvi (%wasm-vreg-lookup p))
                            (avi (%wasm-vreg-lookup a))
                            (same? (cond
                                     ((and pvi avi)
                                      (and (eq? (vector-ref pvi 0) (vector-ref avi 0))
                                           (eq? (vector-ref pvi 1) (vector-ref avi 1))))
                                     ((and (not pvi) (not avi) (symbol? p) (symbol? a))
                                      (eq? p a))
                                     (else #f))))
                       (collect (cdr ps) (cdr as)
                                (if same? acc (cons (cons p a) acc))))))))
          ;; Phase 1: push all RHS values
          (for-each
           (lambda (pa)
             (let* ((p (car pa))
                    (a (cdr pa))
                    (pvi (%wasm-vreg-lookup p)))
               (cond
                 (pvi
                  (let ((vt (vector-ref pvi 2)))
                    (cond
                      ((eq? vt 'v128-pair)
                       (%wasm-emit-v128-read-lo-i64! buf a)
                       (%wasm-emit-v128-read-hi-i64! buf a))
                      ((equal? vt #x7B)
                       (let ((avi (%wasm-vreg-lookup a)))
                         (if (and avi (equal? (vector-ref avi 2) #x7B))
                             (%wasm-emit-lget! buf (vector-ref avi 3))
                             (error "wasm-backend: non-v128 arg to v128 block param" a))))
                      ((equal? vt #x7F) (%wasm-emit-read-i32! buf a))
                      ((equal? vt #x7D) (%wasm-emit-read-f32! buf a))
                      ((equal? vt #x7C) (%wasm-emit-read-f64! buf a))
                      (else (%wasm-emit-read-opnd! buf a)))))
                 ((%wasm-float-reg? p) (%wasm-emit-read-f64! buf a))
                 (else (%wasm-emit-read-opnd! buf a)))))
           pairs)
          ;; Phase 2: pop into all LHS destinations in reverse order
          (for-each
           (lambda (pa)
             (let* ((p (car pa))
                    (pvi (%wasm-vreg-lookup p)))
               (cond
                 (pvi
                  (let ((mty (vector-ref pvi 1))
                        (vt (vector-ref pvi 2))
                        (idx (vector-ref pvi 3)))
                    (cond
                      ((eq? vt 'v128-pair)
                       (%wasm-emit-lset! buf (cdr idx))
                       (%wasm-emit-lset! buf (car idx)))
                      ((equal? vt #x7F)
                       (%wasm-emit-i32-norm! buf mty)
                       (%wasm-emit-lset! buf idx))
                      (else
                       (%wasm-emit-lset! buf idx)))))
                 ((%wasm-float-reg? p) (%wasm-emit-fdst-end! buf p))
                 (else (%wasm-emit-dst-end! buf p)))))
           (reverse pairs))))))

(define (%wasm-emit-branch-to-target! buf lbl args ctx dispatch-depth extra-depth)
  (if (pair? args)
      (%wasm-emit-parallel-copy! buf lbl args ctx))
  (let ((bb-idx (%wasm-ctx-lbl-idx ctx lbl)))
    (cond
      ((or (eq? lbl '%arg2) (eq? lbl '%ret) (eq? lbl '%arg3) (eq? lbl '%tmp1))
       (%wasm-emit-read-opnd! buf lbl)
       (%wasm-buf-u8! buf #xA7)
       (%wasm-emit-call-indirect-v! buf)
       (if (eq? (%wasm-ctx-return-mode ctx) 'i64-ret)
           (%wasm-emit-gget! buf *wasm-g-ret*))
       (%wasm-buf-u8! buf #x0F))
      (bb-idx
       (if (not dispatch-depth)
           (error "wasm-backend: internal error: local jump in non-loop block" lbl))
       (%wasm-emit-i32-const! buf bb-idx)
       (%wasm-emit-lset! buf *wasm-loc-pc*)
       (%wasm-buf-u8! buf #x0C)
       (%wasm-buf-uleb! buf (+ dispatch-depth extra-depth)))
      (else
       (let ((key (%wasm-lbl-key lbl)))
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-call-sym! buf ctx key)
         (if (eq? (%wasm-ctx-return-mode ctx) 'i64-ret)
             (%wasm-emit-gget! buf *wasm-g-ret*))
         (%wasm-buf-u8! buf #x0F))))))

(define (%wasm-emit-sp-adjust! buf delta)
  (if (not (= delta 0))
      (begin
        (%wasm-emit-gget! buf *wasm-g-sp*)
        (%wasm-emit-i64-const! buf delta)
        (%wasm-buf-u8! buf #x7C) ; i64.add
        (%wasm-emit-gset! buf *wasm-g-sp*))))

(define (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)
  (if (%wasm-ctx-has-exn? ctx)
      (begin
        (%wasm-emit-gget! buf *wasm-g-exn-active*)
        (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if (exn_active != 0)
        (if (and (%wasm-ctx-fn-has-handlers? ctx) dispatch-depth)
            (begin
              ;; Check if top handler belongs to this frame (chain != 0 && *(chain+8) == entry_sp)
              (%wasm-emit-gget! buf *wasm-g-handler-chain*)
              (%wasm-emit-i64-const! buf 0)
              (%wasm-buf-u8! buf #x52) ; i64.ne
              (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
              (%wasm-emit-gget! buf *wasm-g-handler-chain*)
              (%wasm-buf-u8! buf #xA7) ; i32.wrap_i64
              (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x08) ; i64.load offset=8
              (%wasm-emit-lget! buf *wasm-loc-entry-sp*)
              (%wasm-buf-u8! buf #x51) ; i64.eq
              (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
              ;; Restore frame and dispatch to catch basic block
              (%wasm-emit-gget! buf *wasm-g-handler-chain*)
              (%wasm-emit-lset! buf *wasm-loc-t0*)
              (%wasm-emit-lget! buf *wasm-loc-entry-sp*)
              (%wasm-emit-gset! buf *wasm-g-sp*)
              (%wasm-emit-gget! buf *wasm-g-exn-val*)
              (%wasm-emit-gset! buf *wasm-g-arg0*)
              (%wasm-emit-lget! buf *wasm-loc-t0*)
              (%wasm-buf-u8! buf #xA7)
              (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x20) ; i64.load offset=32 (handler closure)
              (%wasm-emit-lset! buf *wasm-loc-t1*)
              (%wasm-emit-lget! buf *wasm-loc-t1*)
              (%wasm-emit-gset! buf *wasm-g-ret*)
              (%wasm-emit-lget! buf *wasm-loc-t1*)
              (%wasm-emit-gset! buf *wasm-g-tmp0*)
              (%wasm-emit-lget! buf *wasm-loc-t0*)
              (%wasm-buf-u8! buf #xA7)
              (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00) ; i64.load offset=0 (prev chain)
              (%wasm-emit-gset! buf *wasm-g-handler-chain*)
              (%wasm-emit-i32-const! buf 0)
              (%wasm-emit-gset! buf *wasm-g-exn-active*)
              (%wasm-emit-lget! buf *wasm-loc-t0*)
              (%wasm-buf-u8! buf #xA7)
              (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x18) ; i64.load offset=24 (catch bb-idx)
              (%wasm-buf-u8! buf #xA7) ; i32.wrap_i64
              (%wasm-emit-lset! buf *wasm-loc-pc*)
              (%wasm-buf-u8! buf #x0C) (%wasm-buf-uleb! buf (+ dispatch-depth (+ extra-depth 3)))
              (%wasm-buf-u8! buf #x0B)
              (%wasm-buf-u8! buf #x0B)))
        ;; Otherwise unwind out to caller
        (if (eq? (%wasm-ctx-return-mode ctx) 'i64-ret)
            (%wasm-emit-i64-const! buf 0))
        (%wasm-buf-u8! buf #x0F)
        (%wasm-buf-u8! buf #x0B))))

;;; -----------------------------------------------------------------------
;;; 4. Main LIR Instruction Emitter
;;; -----------------------------------------------------------------------

(define (%wasm-emit-lir-inst! buf ctx inst dispatch-depth exit-depth extra-depth)
  (let ((op (car inst)))
    (case op
      ((%loc %cqo %memory-fence %safepoint-poll)
       #f)

      ((%jump %direct-jump)
       (let ((lbl (cadr inst))
             (args (if (pair? (cddr inst)) (caddr inst) '())))
         (%wasm-emit-branch-to-target! buf lbl args ctx dispatch-depth extra-depth)))

      ((%jump-if-false)
       (let ((reg (cadr inst))
             (lbl (caddr inst))
             (args (if (pair? (cdddr inst)) (cadddr inst) '())))
         (%wasm-emit-read-opnd! buf reg)
         (%wasm-emit-i64-const! buf *wasm-val-false*) ; #f
         (%wasm-buf-u8! buf #x51)       ; i64.eq
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if
         (%wasm-emit-branch-to-target! buf lbl args ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x0B)))     ; end

      ((%jump-cond)
       (let ((cc (cadr inst))
             (lbl (caddr inst)))
         (%wasm-emit-cond-i32! buf cc)
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-branch-to-target! buf lbl '() ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x0B)))

      ((%jump-if-zero)
       (let ((lbl (cadr inst)))
         (%wasm-emit-gget! buf *wasm-g-cmp-s1*)
         (%wasm-emit-gget! buf *wasm-g-cmp-s2*)
         (%wasm-buf-u8! buf #x51) ; i64.eq
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-branch-to-target! buf lbl '() ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x0B)))

      ((%jump-if)
       (let* ((reg (cadr inst))
              (then-lbl (caddr inst))
              (then-args (cadddr inst))
              (rest-else (cdr (cdddr inst)))
              (else-lbl (car rest-else))
              (else-args (cadr rest-else)))
         (%wasm-emit-read-opnd! buf reg)
         (%wasm-emit-i64-const! buf *wasm-val-false*)
         (%wasm-buf-u8! buf #x52) ; i64.ne
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-branch-to-target! buf then-lbl then-args ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x05) ; else
         (%wasm-emit-branch-to-target! buf else-lbl else-args ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x0B)))

      ((%indirect-br)
       (let* ((val (cadr inst))
              (lbls (if (and (pair? (cddr inst)) (list? (caddr inst))) (caddr inst) '())))
         (%wasm-emit-read-opnd! buf val)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (let iloop ((ls lbls) (ed extra-depth) (depth-opened 0))
           (if (null? ls)
               (begin
                 (%wasm-buf-u8! buf #x00) ;; unreachable (Fail-Closed invalid target)
                 (let end-loop ((i 0))
                   (if (< i depth-opened)
                       (begin (%wasm-buf-u8! buf #x0B) (end-loop (+ i 1))))))
               (let* ((c-lbl (car ls))
                      (c-id (%wasm-blockaddr-id c-lbl)))
                 (%wasm-emit-lget! buf *wasm-loc-t0*)
                 (%wasm-emit-i64-const! buf c-id)
                 (%wasm-buf-u8! buf #x51)
                 (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
                 (%wasm-emit-branch-to-target! buf c-lbl '() ctx dispatch-depth (+ ed 1))
                 (%wasm-buf-u8! buf #x05)
                 (iloop (cdr ls) (+ ed 1) (+ depth-opened 1)))))))

      ((%switch)
       (let* ((val (cadr inst))
              (def-lbl (caddr inst))
              (has-def-args? (= (length inst) 5))
              (def-args (if (and has-def-args? (list? (cadddr inst))) (cadddr inst) '()))
              (cases (cond (has-def-args? (car (cddddr inst)))
                           ((pair? (cdddr inst)) (cadddr inst))
                           (else '()))))
         (%wasm-emit-read-opnd! buf val)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (let cloop ((cs cases) (ed extra-depth) (depth-opened 0))
           (if (null? cs)
               (begin
                 (%wasm-emit-branch-to-target! buf def-lbl def-args ctx dispatch-depth ed)
                 (let end-loop ((i 0))
                   (if (< i depth-opened)
                       (begin (%wasm-buf-u8! buf #x0B) (end-loop (+ i 1))))))
               (let* ((c (car cs))
                      (c-val (%wasm-normalize-i64 (car c)))
                      (c-lbl (cadr c))
                      (c-args (if (and (pair? (cddr c)) (list? (caddr c))) (caddr c) '())))
                 (%wasm-emit-lget! buf *wasm-loc-t0*)
                 (%wasm-emit-i64-const! buf c-val)
                 (%wasm-buf-u8! buf #x51)
                 (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
                 (%wasm-emit-branch-to-target! buf c-lbl c-args ctx dispatch-depth (+ ed 1))
                 (%wasm-buf-u8! buf #x05)
                 (cloop (cdr cs) (+ ed 1) (+ depth-opened 1)))))))

      ((%return)
       (if (eq? (%wasm-ctx-return-mode ctx) 'i64-ret)
           (%wasm-emit-gget! buf *wasm-g-ret*))
       (%wasm-buf-u8! buf #x0F))

      ((%push)
       (%wasm-emit-sp-adjust! buf -8)
       (%wasm-emit-addr-offset-i32! buf '%sp 0)
       (%wasm-emit-read-opnd! buf (cadr inst))
       (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))

      ((%pop)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-addr-offset-i32! buf '%sp 0)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-dst-end! buf dst))
       (%wasm-emit-sp-adjust! buf 8))

      ((%mov)
       (let* ((dst (cadr inst))
              (src (caddr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (begin
               (%wasm-emit-read-i32! buf src)
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (%wasm-emit-read-opnd! buf src)
               (%wasm-emit-dst-end! buf dst)))))

      ((%load)
       (let ((dst (cadr inst)) (base (caddr inst)) (offset (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-addr-base-i32! buf base offset)
         (%wasm-emit-shadow-addr-check! buf base offset 8)
         (%wasm-emit-memop! buf #x29 offset)
         (%wasm-emit-dst-end! buf dst)))

      ((%store)
       (let ((base (cadr inst)) (offset (caddr inst)) (src (cadddr inst)))
         (%wasm-emit-addr-base-i32! buf base offset)
         (%wasm-emit-shadow-addr-check! buf base offset 8)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-memop! buf #x37 offset)))

      ((%load-byte-zx)
       (let ((dst (cadr inst)) (base (caddr inst)) (offset (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-addr-base-i32! buf base offset)
         (%wasm-emit-shadow-addr-check! buf base offset 1)
         (%wasm-emit-memop! buf #x31 offset) ; i64.load8_u
         (%wasm-emit-dst-end! buf dst)))

      ((%store-byte)
       (let ((base (cadr inst)) (offset (caddr inst)) (src (cadddr inst)))
         (%wasm-emit-addr-base-i32! buf base offset)
         (%wasm-emit-shadow-addr-check! buf base offset 1)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-memop! buf #x3C offset))) ; i64.store8

      ((%load-typed)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (base (cadddr inst))
              (offset (car (cddddr inst)))
              (dvi (%wasm-vreg-lookup dst)))
         (case mty
           ((f32)
            (if (and dvi (equal? (vector-ref dvi 2) #x7D))
                (begin
                  (%wasm-emit-addr-base-i32! buf base offset)
                  (%wasm-emit-shadow-addr-check! buf base offset 4)
                  (%wasm-emit-memop! buf #x2A offset)
                  (%wasm-emit-lset! buf (vector-ref dvi 3)))
                (begin
                  (%wasm-emit-fdst-begin! buf dst)
                  (%wasm-emit-addr-base-i32! buf base offset)
                  (%wasm-emit-shadow-addr-check! buf base offset 4)
                  (%wasm-emit-memop! buf #x2A offset)
                  (%wasm-buf-u8! buf #xBB) ; f64.promote_f32
                  (%wasm-emit-fdst-end! buf dst))))
           ((f64)
            (%wasm-emit-fdst-begin! buf dst)
            (%wasm-emit-addr-base-i32! buf base offset)
            (%wasm-emit-shadow-addr-check! buf base offset 8)
            (%wasm-emit-memop! buf #x2B offset)
            (%wasm-emit-fdst-end! buf dst))
           (else
            (let ((wid (case mty
                         ((bool i8 u8) 1) ((i16 u16) 2) ((i32 u32) 4) (else 8))))
              (if (and dvi (equal? (vector-ref dvi 2) #x7F) (<= wid 4))
                  (let ((lop32 (case mty
                                 ((i8)  #x2C) ((bool u8) #x2D)
                                 ((i16) #x2E) ((u16) #x2F)
                                 (else  #x28))))
                    (%wasm-emit-addr-base-i32! buf base offset)
                    (%wasm-emit-shadow-addr-check! buf base offset wid)
                    (%wasm-emit-memop! buf lop32 offset)
                    (%wasm-emit-lset! buf (vector-ref dvi 3)))
                  (let ((lop (case mty
                               ((i8)  #x30) ((bool u8) #x31)
                               ((i16) #x32) ((u16) #x33)
                               ((i32) #x34) ((u32) #x35)
                               (else  #x29))))
                    (%wasm-emit-dst-begin! buf dst)
                    (%wasm-emit-addr-base-i32! buf base offset)
                    (%wasm-emit-shadow-addr-check! buf base offset wid)
                    (%wasm-emit-memop! buf lop offset)
                    (%wasm-emit-dst-end! buf dst))))))))

      ((%store-typed)
       (let* ((mty (cadr inst))
              (base (caddr inst))
              (offset (cadddr inst))
              (src (car (cddddr inst)))
              (svi (%wasm-vreg-lookup src)))
         (case mty
           ((f32)
            (%wasm-emit-addr-base-i32! buf base offset)
            (%wasm-emit-shadow-addr-check! buf base offset 4)
            (%wasm-emit-read-f32! buf src)
            (%wasm-emit-memop! buf #x38 offset))
           ((f64)
            (%wasm-emit-addr-base-i32! buf base offset)
            (%wasm-emit-shadow-addr-check! buf base offset 8)
            (%wasm-emit-read-f64! buf src)
            (%wasm-emit-memop! buf #x39 offset))
           (else
            (let ((wid (case mty
                         ((bool i8 u8) 1) ((i16 u16) 2) ((i32 u32) 4) (else 8))))
              (if (and (<= wid 4) (or (integer? src) (and svi (equal? (vector-ref svi 2) #x7F))))
                  (let ((sop32 (case mty
                                 ((bool i8 u8) #x3A)
                                 ((i16 u16)    #x3B)
                                 (else         #x36))))
                    (%wasm-emit-addr-base-i32! buf base offset)
                    (%wasm-emit-shadow-addr-check! buf base offset wid)
                    (%wasm-emit-read-i32! buf src)
                    (%wasm-emit-memop! buf sop32 offset))
                  (let ((sop (case mty
                               ((bool i8 u8) #x3C)
                               ((i16 u16)    #x3D)
                               ((i32 u32)    #x3E)
                               (else         #x37))))
                    (%wasm-emit-addr-base-i32! buf base offset)
                    (%wasm-emit-shadow-addr-check! buf base offset wid)
                    (%wasm-emit-read-opnd! buf src)
                    (%wasm-emit-memop! buf sop offset))))))))

      ((%add %raw-add)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x6A)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7C))))
      ((%sub %raw-sub)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x6B)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7D))))
      ((%imul %raw-mul)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x6C)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7E))))
      ((%bit-and)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x71)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x83))))
      ((%bit-or)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x72)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x84))))
      ((%bit-xor)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x73)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x85))))

      ((%neg)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (let ((idx (vector-ref dvi 3)))
               (%wasm-emit-i32-const! buf 0)
               (%wasm-emit-lget! buf idx)
               (%wasm-buf-u8! buf #x6B)
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf idx))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (%wasm-emit-i64-const! buf 0)
               (%wasm-emit-read-opnd! buf dst)
               (%wasm-buf-u8! buf #x7D)
               (%wasm-emit-dst-end! buf dst)))))

      ((%not)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (let ((idx (vector-ref dvi 3)))
               (%wasm-emit-lget! buf idx)
               (%wasm-emit-i32-const! buf -1)
               (%wasm-buf-u8! buf #x73)
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf idx))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (%wasm-emit-read-opnd! buf dst)
               (%wasm-emit-i64-const! buf -1)
               (%wasm-buf-u8! buf #x85)
               (%wasm-emit-dst-end! buf dst)))))

      ((%inc)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (let ((idx (vector-ref dvi 3)))
               (%wasm-emit-lget! buf idx)
               (%wasm-emit-i32-const! buf 1)
               (%wasm-buf-u8! buf #x6A)
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf idx))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (%wasm-emit-read-opnd! buf dst)
               (%wasm-emit-i64-const! buf 1)
               (%wasm-buf-u8! buf #x7C)
               (%wasm-emit-dst-end! buf dst)))))

      ((%box-fixnum)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-i64-const! buf 2)
         (%wasm-buf-u8! buf #x86)
         (%wasm-emit-dst-end! buf dst)))

      ((%unbox-fixnum)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-i64-const! buf 2)
         (%wasm-buf-u8! buf #x87)
         (%wasm-emit-dst-end! buf dst)))

      ((%shl)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x74)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x86))))
      ((%sar)
       (let ((dvi (%wasm-vreg-lookup (cadr inst))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (%wasm-emit-i32-binop! buf dvi (caddr inst) #x75)
             (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x87))))
      ((%shr)
       (if (= (length inst) 3)
           (let ((dvi (%wasm-vreg-lookup (cadr inst))))
             (if (and dvi (equal? (vector-ref dvi 2) #x7F))
                 (%wasm-emit-i32-binop! buf dvi (caddr inst) #x76)
                 (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x88)))
           (let* ((dst (cadr inst))
                  (dvi (%wasm-vreg-lookup dst)))
             (if (and dvi (equal? (vector-ref dvi 2) #x7F))
                 (begin
                   (%wasm-emit-read-i32! buf (caddr inst))
                   (%wasm-emit-read-i32! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x76)
                   (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
                   (%wasm-emit-lset! buf (vector-ref dvi 3)))
                 (begin
                   (%wasm-emit-dst-begin! buf dst)
                   (%wasm-emit-read-opnd! buf (caddr inst))
                   (%wasm-emit-read-opnd! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x88)
                   (%wasm-emit-dst-end! buf dst))))))

      ((%idiv)
       (let ((src (cadr inst)))
         (%wasm-emit-gget! buf *wasm-g-ret*)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-lset! buf *wasm-loc-t1*)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf #x81) ; i64.rem_s
         (%wasm-emit-gset! buf *wasm-g-arg2*)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf #x7F) ; i64.div_s
         (%wasm-emit-gset! buf *wasm-g-ret*)))

      ((%udiv)
       (if (= (length inst) 2)
           (begin
             (%wasm-emit-gget! buf *wasm-g-ret*)
             (%wasm-emit-lset! buf *wasm-loc-t0*)
             (%wasm-emit-read-opnd! buf (cadr inst))
             (%wasm-emit-lset! buf *wasm-loc-t1*)
             (%wasm-emit-lget! buf *wasm-loc-t0*)
             (%wasm-emit-lget! buf *wasm-loc-t1*)
             (%wasm-buf-u8! buf #x82) ; i64.rem_u
             (%wasm-emit-gset! buf *wasm-g-arg2*)
             (%wasm-emit-lget! buf *wasm-loc-t0*)
             (%wasm-emit-lget! buf *wasm-loc-t1*)
             (%wasm-buf-u8! buf #x80) ; i64.div_u
             (%wasm-emit-gset! buf *wasm-g-ret*))
           (let* ((dst (cadr inst))
                  (dvi (%wasm-vreg-lookup dst)))
             (if (and dvi (equal? (vector-ref dvi 2) #x7F))
                 (begin
                   (%wasm-emit-read-i32! buf (caddr inst))
                   (%wasm-emit-read-i32! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x6E) ; i32.div_u
                   (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
                   (%wasm-emit-lset! buf (vector-ref dvi 3)))
                 (begin
                   (%wasm-emit-dst-begin! buf dst)
                   (%wasm-emit-read-opnd! buf (caddr inst))
                   (%wasm-emit-read-opnd! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x80)
                   (%wasm-emit-dst-end! buf dst))))))

      ((%urem)
       (if (= (length inst) 2)
           (begin
             (%wasm-emit-gget! buf *wasm-g-ret*)
             (%wasm-emit-lset! buf *wasm-loc-t0*)
             (%wasm-emit-read-opnd! buf (cadr inst))
             (%wasm-emit-lset! buf *wasm-loc-t1*)
             (%wasm-emit-lget! buf *wasm-loc-t0*)
             (%wasm-emit-lget! buf *wasm-loc-t1*)
             (%wasm-buf-u8! buf #x82)
             (%wasm-emit-gset! buf *wasm-g-arg2*)
             (%wasm-emit-gget! buf *wasm-g-arg2*)
             (%wasm-emit-gset! buf *wasm-g-ret*))
           (let* ((dst (cadr inst))
                  (dvi (%wasm-vreg-lookup dst)))
             (if (and dvi (equal? (vector-ref dvi 2) #x7F))
                 (begin
                   (%wasm-emit-read-i32! buf (caddr inst))
                   (%wasm-emit-read-i32! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x70) ; i32.rem_u
                   (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
                   (%wasm-emit-lset! buf (vector-ref dvi 3)))
                 (begin
                   (%wasm-emit-dst-begin! buf dst)
                   (%wasm-emit-read-opnd! buf (caddr inst))
                   (%wasm-emit-read-opnd! buf (cadddr inst))
                   (%wasm-buf-u8! buf #x82)
                   (%wasm-emit-dst-end! buf dst))))))

      ((%add-overflow %sub-overflow %mul-overflow)
       (let ((dst-val (cadr inst))
             (dst-flag (caddr inst))
             (s1 (cadddr inst))
             (s2 (car (cddddr inst)))
             (h-slot (case op
                       ((%add-overflow) *wasm-h-add-ovf*)
                       ((%sub-overflow) *wasm-h-sub-ovf*)
                       (else *wasm-h-mul-ovf*)))
             (arith-op (case op
                         ((%add-overflow) #x7C)
                         ((%sub-overflow) #x7D)
                         (else #x7E))))
         (%wasm-emit-read-opnd! buf s1)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-emit-read-opnd! buf s2)
         (%wasm-emit-lset! buf *wasm-loc-t1*)
         (%wasm-emit-dst-begin! buf dst-flag)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-helper-call! buf ctx h-slot)
         (%wasm-emit-dst-end! buf dst-flag)
         (%wasm-emit-dst-begin! buf dst-val)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf arith-op)
         (%wasm-emit-dst-end! buf dst-val)))

      ((%c-unreachable)
       (%wasm-buf-u8! buf #x00))

      ((%c-bitop)
       (let ((opk (cadr inst))
             (dst (caddr inst))
             (src (cadddr inst)))
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-emit-dst-begin! buf dst)
         (case opk
           ((clz32)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #xA7) (%wasm-buf-u8! buf #x67) (%wasm-buf-u8! buf #xAD))
           ((clz64)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #x79))
           ((ctz32)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #xA7) (%wasm-buf-u8! buf #x68) (%wasm-buf-u8! buf #xAD))
           ((ctz64)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #x7A))
           ((popcnt32)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #xA7) (%wasm-buf-u8! buf #x69) (%wasm-buf-u8! buf #xAD))
           ((popcnt64)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-buf-u8! buf #x7B))
           ((bswap16)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 8) (%wasm-buf-u8! buf #x88)
            (%wasm-emit-i64-const! buf #xFF) (%wasm-buf-u8! buf #x83)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 8) (%wasm-buf-u8! buf #x86)
            (%wasm-emit-i64-const! buf #xFF00) (%wasm-buf-u8! buf #x83)
            (%wasm-buf-u8! buf #x84))
           ((bswap32)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 24) (%wasm-buf-u8! buf #x88)
            (%wasm-emit-i64-const! buf #xFF) (%wasm-buf-u8! buf #x83)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 8) (%wasm-buf-u8! buf #x88)
            (%wasm-emit-i64-const! buf #xFF00) (%wasm-buf-u8! buf #x83)
            (%wasm-buf-u8! buf #x84)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 8) (%wasm-buf-u8! buf #x86)
            (%wasm-emit-i64-const! buf #xFF0000) (%wasm-buf-u8! buf #x83)
            (%wasm-buf-u8! buf #x84)
            (%wasm-emit-lget! buf *wasm-loc-t0*)
            (%wasm-emit-i64-const! buf 24) (%wasm-buf-u8! buf #x86)
            (%wasm-emit-i64-const! buf #xFF000000) (%wasm-buf-u8! buf #x83)
            (%wasm-buf-u8! buf #x84))
           ((bswap64)
            (let ((emit-sh-mask
                   (lambda (sh-op sh-amt mask)
                     (%wasm-emit-lget! buf *wasm-loc-t0*)
                     (%wasm-emit-i64-const! buf sh-amt) (%wasm-buf-u8! buf sh-op)
                     (%wasm-emit-i64-const! buf mask) (%wasm-buf-u8! buf #x83))))
              (emit-sh-mask #x88 56 #xFF)
              (emit-sh-mask #x88 40 #xFF00) (%wasm-buf-u8! buf #x84)
              (emit-sh-mask #x88 24 #xFF0000) (%wasm-buf-u8! buf #x84)
              (emit-sh-mask #x88 8 #xFF000000) (%wasm-buf-u8! buf #x84)
              (emit-sh-mask #x86 8 #xFF00000000) (%wasm-buf-u8! buf #x84)
              (emit-sh-mask #x86 24 #xFF0000000000) (%wasm-buf-u8! buf #x84)
              (emit-sh-mask #x86 40 #xFF000000000000) (%wasm-buf-u8! buf #x84)
              (%wasm-emit-lget! buf *wasm-loc-t0*)
              (%wasm-emit-i64-const! buf 56) (%wasm-buf-u8! buf #x86)
              (%wasm-buf-u8! buf #x84)))
           (else
            (%wasm-buf-u8! buf #x00)))
         (%wasm-emit-dst-end! buf dst)))

      ((%cmp %raw-cmp)
       (%wasm-emit-read-opnd! buf (cadr inst))
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-emit-read-opnd! buf (caddr inst))
       (%wasm-emit-gset! buf *wasm-g-cmp-s2*))

      ((%setb %setbe %seta %setae)
       (let ((dst (cadr inst))
             (uop (case op ((%setb) #x54) ((%setbe) #x58) ((%seta) #x56) (else #x5A))))
         (%wasm-emit-dst-begin! buf dst)
         (if (= (length inst) 2)
             (begin
               (%wasm-emit-gget! buf *wasm-g-cmp-s1*)
               (%wasm-emit-gget! buf *wasm-g-cmp-s2*))
             (begin
               (%wasm-emit-read-opnd! buf (caddr inst))
               (%wasm-emit-read-opnd! buf (cadddr inst))))
         (%wasm-buf-u8! buf uop)
         (%wasm-buf-u8! buf #xAD) ; i64.extend_i32_u
         (%wasm-emit-dst-end! buf dst)))

      ((%set-boolean)
       (let ((dst (cadr inst)) (cc (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf *wasm-val-true*) ; #t
         (%wasm-emit-i64-const! buf *wasm-val-false*)  ; #f
         (%wasm-emit-cond-i32! buf cc)
         (%wasm-buf-u8! buf #x1B)        ; select
         (%wasm-emit-dst-end! buf dst)))

      ((%trunc %zext)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (src (cadddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (cond
           ((or (eq? mty 'f32) (eq? mty 'f64))
            (if (and dvi (equal? (vector-ref dvi 2) #x7D))
                (begin
                  (%wasm-emit-read-f32! buf src)
                  (%wasm-emit-lset! buf (vector-ref dvi 3)))
                (begin
                  (%wasm-emit-fdst-begin! buf dst)
                  (%wasm-emit-read-f64! buf src)
                  (%wasm-buf-u8! buf #xB6)
                  (%wasm-buf-u8! buf #xBB)
                  (%wasm-emit-fdst-end! buf dst))))
           ((and dvi (equal? (vector-ref dvi 2) #x7F))
            (%wasm-emit-read-i32! buf src)
            (let ((mask (case mty
                          ((bool)    1)
                          ((i8 u8)   255)
                          ((i16 u16) 65535)
                          (else      #f))))
              (if mask
                  (begin
                    (%wasm-emit-i32-const! buf mask)
                    (%wasm-buf-u8! buf #x71))))
            (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
            (%wasm-emit-lset! buf (vector-ref dvi 3)))
           ((and (eq? op '%zext) dvi (equal? (vector-ref dvi 2) #x7E)
                 svi (equal? (vector-ref svi 2) #x7F))
            (%wasm-emit-lget! buf (vector-ref svi 3))
            (let ((mask (case mty
                          ((bool)    1)
                          ((i8 u8)   255)
                          ((i16 u16) 65535)
                          (else      #f))))
              (if mask
                  (begin
                    (%wasm-emit-i32-const! buf mask)
                    (%wasm-buf-u8! buf #x71))))
            (%wasm-buf-u8! buf #xAD) ; i64.extend_i32_u
            (%wasm-emit-lset! buf (vector-ref dvi 3)))
           (else
            (let ((mask (case mty
                          ((bool)    1)
                          ((i8 u8)   255)
                          ((i16 u16) 65535)
                          ((i32 u32) 4294967295)
                          (else #f))))
              (%wasm-emit-dst-begin! buf dst)
              (%wasm-emit-read-opnd! buf src)
              (if mask
                  (begin
                    (%wasm-emit-i64-const! buf mask)
                    (%wasm-buf-u8! buf #x83)))
              (%wasm-emit-dst-end! buf dst))))))

      ((%sext)
       (let* ((mty (cadr inst))
              (dst (caddr inst))
              (src (cadddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (cond
           ((and dvi (equal? (vector-ref dvi 2) #x7F))
            (let ((sh (case mty ((i8 u8) 24) ((i16 u16) 16) (else 0))))
              (%wasm-emit-read-i32! buf src)
              (if (> sh 0)
                  (begin
                    (%wasm-emit-i32-const! buf sh)
                    (%wasm-buf-u8! buf #x74)
                    (%wasm-emit-i32-const! buf sh)
                    (%wasm-buf-u8! buf #x75)))
              (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
              (%wasm-emit-lset! buf (vector-ref dvi 3))))
           ((and dvi (equal? (vector-ref dvi 2) #x7E)
                 svi (equal? (vector-ref svi 2) #x7F)
                 (memq mty '(i32 u32 i64 u64)))
            (%wasm-emit-lget! buf (vector-ref svi 3))
            (%wasm-buf-u8! buf #xAC) ; i64.extend_i32_s
            (%wasm-emit-lset! buf (vector-ref dvi 3)))
           (else
            (let ((sh (case mty
                        ((i8 u8)   56)
                        ((i16 u16) 48)
                        ((i32 u32) 32)
                        (else 0))))
              (%wasm-emit-dst-begin! buf dst)
              (%wasm-emit-read-opnd! buf src)
              (if (> sh 0)
                  (begin
                    (%wasm-emit-i64-const! buf sh)
                    (%wasm-buf-u8! buf #x86)
                    (%wasm-emit-i64-const! buf sh)
                    (%wasm-buf-u8! buf #x87)))
              (%wasm-emit-dst-end! buf dst))))))

      ;; Floating-point instructions (f32 / f64)
      ((%fmov)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-read-f32! buf (caddr inst))
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf (caddr inst))
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fadd)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-lget! buf (vector-ref dvi 3))
               (%wasm-emit-read-f32! buf (caddr inst))
               (%wasm-buf-u8! buf #x92) ; f32.add
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf dst)
               (%wasm-emit-read-f64! buf (caddr inst))
               (%wasm-buf-u8! buf #xA0)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fsub)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-lget! buf (vector-ref dvi 3))
               (%wasm-emit-read-f32! buf (caddr inst))
               (%wasm-buf-u8! buf #x93) ; f32.sub
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf dst)
               (%wasm-emit-read-f64! buf (caddr inst))
               (%wasm-buf-u8! buf #xA1)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fmul)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-lget! buf (vector-ref dvi 3))
               (%wasm-emit-read-f32! buf (caddr inst))
               (%wasm-buf-u8! buf #x94) ; f32.mul
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf dst)
               (%wasm-emit-read-f64! buf (caddr inst))
               (%wasm-buf-u8! buf #xA2)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fdiv)
       (let* ((dst (cadr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-lget! buf (vector-ref dvi 3))
               (%wasm-emit-read-f32! buf (caddr inst))
               (%wasm-buf-u8! buf #x95) ; f32.div
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf dst)
               (%wasm-emit-read-f64! buf (caddr inst))
               (%wasm-buf-u8! buf #xA3)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fneg)
       (let* ((dst (caddr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-read-f32! buf (cadddr inst))
               (%wasm-buf-u8! buf #x8C) ; f32.neg
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf (cadddr inst))
               (%wasm-buf-u8! buf #x9A)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fpext)
       (let* ((dst (caddr inst))
              (src (cadddr inst))
              (svi (%wasm-vreg-lookup src)))
         (%wasm-emit-fdst-begin! buf dst)
         (if (and svi (equal? (vector-ref svi 2) #x7D))
             (begin
               (%wasm-emit-lget! buf (vector-ref svi 3))
               (%wasm-buf-u8! buf #xBB)) ; f64.promote_f32
             (begin
               (%wasm-emit-read-f64! buf src)
               (%wasm-buf-u8! buf #xB6)
               (%wasm-buf-u8! buf #xBB)))
         (%wasm-emit-fdst-end! buf dst)))
      ((%fptrunc)
       (let* ((dst (caddr inst))
              (src (cadddr inst))
              (dvi (%wasm-vreg-lookup dst)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (%wasm-emit-read-f32! buf src)
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf src)
               (%wasm-buf-u8! buf #xB6)
               (%wasm-buf-u8! buf #xBB)
               (%wasm-emit-fdst-end! buf dst)))))
      ((%sitofp)
       (let* ((dst (cadr inst))
              (src (caddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (if (and svi (equal? (vector-ref svi 2) #x7F))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xB2)) ; f32.convert_i32_s
                   (begin (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xB4)))         ; f32.convert_i64_s
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (if (and svi (equal? (vector-ref svi 2) #x7F))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xB7)) ; f64.convert_i32_s
                   (begin (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xB9)))
               (%wasm-emit-fdst-end! buf dst)))))
      ((%uitofp)
       (let* ((dst (cadr inst))
              (src (caddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7D))
             (begin
               (if (and svi (equal? (vector-ref svi 2) #x7F))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xB3)) ; f32.convert_i32_u
                   (begin (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xB5)))         ; f32.convert_i64_u
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (if (and svi (equal? (vector-ref svi 2) #x7F))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xB8)) ; f64.convert_i32_u
                   (begin (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xBA)))
               (%wasm-emit-fdst-end! buf dst)))))
      ((%fptosi)
       (let* ((dst (cadr inst))
              (src (caddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (begin
               (if (and svi (equal? (vector-ref svi 2) #x7D))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xA8)) ; i32.trunc_f32_s
                   (begin (%wasm-emit-read-f64! buf src) (%wasm-buf-u8! buf #xAA)))          ; i32.trunc_f64_s
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (if (and svi (equal? (vector-ref svi 2) #x7D))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xAE)) ; i64.trunc_f32_s
                   (begin (%wasm-emit-read-f64! buf src) (%wasm-buf-u8! buf #xB0)))
               (%wasm-emit-dst-end! buf dst)))))
      ((%fptoui)
       (let* ((dst (cadr inst))
              (src (caddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (svi (%wasm-vreg-lookup src)))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (begin
               (if (and svi (equal? (vector-ref svi 2) #x7D))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xA9)) ; i32.trunc_f32_u
                   (begin (%wasm-emit-read-f64! buf src) (%wasm-buf-u8! buf #xAB)))          ; i32.trunc_f64_u
               (%wasm-emit-i32-norm! buf (vector-ref dvi 1))
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (if (and svi (equal? (vector-ref svi 2) #x7D))
                   (begin (%wasm-emit-lget! buf (vector-ref svi 3)) (%wasm-buf-u8! buf #xAF)) ; i64.trunc_f32_u
                   (begin (%wasm-emit-read-f64! buf src) (%wasm-buf-u8! buf #xB1)))
               (%wasm-emit-dst-end! buf dst)))))
      ((%bitcast-f64-to-i64)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xBD)
         (%wasm-emit-dst-end! buf dst)))
      ((%bitcast-i64-to-f64)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-opnd! buf (caddr inst))
         (%wasm-buf-u8! buf #xBF)
         (%wasm-emit-fdst-end! buf dst)))

      ;; --- 80-bit Extended Precision long double (Wasm32 MVP Fallback, Issue #1386) ---
      ((%f80-from-f64 %f80-from-f32 %f80-from-i64 %f80-from-u64)
       (let ((dst-p (cadr inst))
             (src (caddr inst)))
         (%wasm-emit-read-opnd! buf dst-p) (%wasm-buf-u8! buf #xA7) (%wasm-emit-lset! buf *wasm-loc-p0*)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (case op
           ((%f80-from-f64) (%wasm-emit-read-f64! buf src))
           ((%f80-from-f32) (%wasm-emit-read-f64! buf src) (%wasm-buf-u8! buf #xB6) (%wasm-buf-u8! buf #xBB))
           ((%f80-from-i64) (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xB9))
           (else            (%wasm-emit-read-opnd! buf src) (%wasm-buf-u8! buf #xBA)))
         (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-lget! buf *wasm-loc-p0*) (%wasm-emit-i32-const! buf 8) (%wasm-buf-u8! buf #x6A)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)))

      ((%f80-to-f64 %f80-to-f32)
       (let ((dst (cadr inst))
             (src-p (caddr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-opnd! buf src-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (if (eq? op '%f80-to-f32)
             (begin (%wasm-buf-u8! buf #xB6) (%wasm-buf-u8! buf #xBB)))
         (%wasm-emit-fdst-end! buf dst)))

      ((%f80-to-i64 %f80-to-u64)
       (let ((dst (cadr inst))
             (src-p (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf src-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf (if (eq? op '%f80-to-i64) #xB0 #xB1))
         (%wasm-emit-dst-end! buf dst)))

      ((%f80-add %f80-sub %f80-mul %f80-div)
       (let ((dst-p (cadr inst)) (lhs-p (caddr inst)) (rhs-p (cadddr inst))
             (fop (case op ((%f80-add) #xA0) ((%f80-sub) #xA1) ((%f80-mul) #xA2) (else #xA3))))
         (%wasm-emit-read-opnd! buf dst-p) (%wasm-buf-u8! buf #xA7) (%wasm-emit-lset! buf *wasm-loc-p0*)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (%wasm-emit-read-opnd! buf lhs-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-read-opnd! buf rhs-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf fop)
         (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-lget! buf *wasm-loc-p0*) (%wasm-emit-i32-const! buf 8) (%wasm-buf-u8! buf #x6A)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)))

      ((%f80-neg)
       (let ((dst-p (cadr inst)) (src-p (caddr inst)))
         (%wasm-emit-read-opnd! buf dst-p) (%wasm-buf-u8! buf #xA7) (%wasm-emit-lset! buf *wasm-loc-p0*)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (%wasm-emit-read-opnd! buf src-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf #x9A)
         (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-lget! buf *wasm-loc-p0*) (%wasm-emit-i32-const! buf 8) (%wasm-buf-u8! buf #x6A)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)))

      ((%f80-cmp)
       (let ((cc (cadr inst)) (dst (caddr inst)) (lhs-p (cadddr inst)) (rhs-p (list-ref inst 4)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf lhs-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-read-opnd! buf rhs-p) (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf (case cc ((oeq) #x61) ((une) #x62) ((olt) #x63) ((ogt) #x64) ((ole) #x65) (else #x66)))
         (%wasm-buf-u8! buf #xAD)
         (%wasm-emit-dst-end! buf dst)))

      ((%f80-ret-load)
       ;; Push 16B from [src] onto *wasm-rt-f80-st*
       (%wasm-emit-read-opnd! buf (cadr inst)) (%wasm-buf-u8! buf #xA7) (%wasm-emit-lset! buf *wasm-loc-p0*)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-buf-u8! buf #x28) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-i32-const! buf 3) (%wasm-buf-u8! buf #x71)
       (%wasm-emit-i32-const! buf 16) (%wasm-buf-u8! buf #x6C)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-st*) (%wasm-buf-u8! buf #x6A)
       (%wasm-emit-lget! buf *wasm-loc-p0*)
       (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
       (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-buf-u8! buf #x28) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-i32-const! buf 1) (%wasm-buf-u8! buf #x6A)
       (%wasm-buf-u8! buf #x36) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00))

      ((%f80-ret-store)
       ;; Pop 16B from *wasm-rt-f80-st* into [dst]
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-buf-u8! buf #x28) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-i32-const! buf 1) (%wasm-buf-u8! buf #x6B)
       (%wasm-buf-u8! buf #x36) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-read-opnd! buf (cadr inst)) (%wasm-buf-u8! buf #xA7) (%wasm-emit-lset! buf *wasm-loc-p0*)
       (%wasm-emit-lget! buf *wasm-loc-p0*)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-sp*)
       (%wasm-buf-u8! buf #x28) (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-i32-const! buf 3) (%wasm-buf-u8! buf #x71)
       (%wasm-emit-i32-const! buf 16) (%wasm-buf-u8! buf #x6C)
       (%wasm-emit-i32-const! buf *wasm-rt-f80-st*) (%wasm-buf-u8! buf #x6A)
       (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
       (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
       (%wasm-emit-lget! buf *wasm-loc-p0*) (%wasm-emit-i32-const! buf 8) (%wasm-buf-u8! buf #x6A)
       (%wasm-emit-i64-const! buf 0)
       (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))

      ;; --- 128-bit Packed Vector SIMD (Native SIMD128 opt-in or MVP local/scalar, #1300/#1392) ---
      ((%vload-128)
       (let ((dst (cadr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst))
             (let ((di (%wasm-vreg-lookup dst)))
               (%wasm-emit-addr-offset-i32! buf (caddr inst) (cadddr inst))
               (%wasm-emit-simd-op! buf 0) ; v128.load
               (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (begin
               (%wasm-emit-addr-offset-i32! buf (caddr inst) (cadddr inst))
               (%wasm-emit-lset! buf *wasm-loc-p0*)
               ;; lo64
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-p0*)
               (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               ;; hi64
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-p0*)
               (%wasm-emit-i32-const! buf 8)
               (%wasm-buf-u8! buf #x6A)
               (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vstore-128)
       (let ((src (cadddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? src))
             (let ((si (%wasm-vreg-lookup src)))
               (%wasm-emit-addr-offset-i32! buf (cadr inst) (caddr inst))
               (%wasm-emit-lget! buf (vector-ref si 3))
               (%wasm-emit-simd-op! buf 11) ; v128.store
               (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
             (begin
               (%wasm-emit-addr-offset-i32! buf (cadr inst) (caddr inst))
               (%wasm-emit-lset! buf *wasm-loc-p0*)
               ;; store lo64
               (%wasm-emit-lget! buf *wasm-loc-p0*)
               (%wasm-emit-v128-read-lo-i64! buf src)
               (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
               ;; store hi64
               (%wasm-emit-lget! buf *wasm-loc-p0*)
               (%wasm-emit-i32-const! buf 8)
               (%wasm-buf-u8! buf #x6A)
               (%wasm-emit-v128-read-hi-i64! buf src)
               (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)))))

      ((%vmov-128)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst) (%wasm-v128-simd-opnd? src))
             (begin
               (%wasm-emit-lget! buf (vector-ref (%wasm-vreg-lookup src) 3))
               (%wasm-emit-lset! buf (vector-ref (%wasm-vreg-lookup dst) 3)))
             (begin
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-v128-read-lo-i64! buf src)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-v128-read-hi-i64! buf src)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst) (%wasm-v128-simd-opnd? src))
             (let ((di (%wasm-vreg-lookup dst))
                   (si (%wasm-vreg-lookup src))
                   (sop (case op ((%vadd-f64x2) 240) ((%vsub-f64x2) 241) ((%vmul-f64x2) 242) (else 243))))
               (%wasm-emit-lget! buf (vector-ref di 3))
               (%wasm-emit-lget! buf (vector-ref si 3))
               (%wasm-emit-simd-op! buf sop)
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (let ((fop (case op ((%vadd-f64x2) #xA0) ((%vsub-f64x2) #xA1) ((%vmul-f64x2) #xA2) (else #xA3))))
               ;; lo64 f64
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-v128-read-lo-i64! buf dst) (%wasm-buf-u8! buf #xBF)
               (%wasm-emit-v128-read-lo-i64! buf src) (%wasm-buf-u8! buf #xBF)
               (%wasm-buf-u8! buf fop) (%wasm-buf-u8! buf #xBD)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               ;; hi64 f64
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-v128-read-hi-i64! buf dst) (%wasm-buf-u8! buf #xBF)
               (%wasm-emit-v128-read-hi-i64! buf src) (%wasm-buf-u8! buf #xBF)
               (%wasm-buf-u8! buf fop) (%wasm-buf-u8! buf #xBD)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vadd-i32x4 %vsub-i32x4)
       (let ((dst (cadr inst)) (src (caddr inst))
             (sub? (eq? op '%vsub-i32x4)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst) (%wasm-v128-simd-opnd? src))
             (let ((di (%wasm-vreg-lookup dst))
                   (si (%wasm-vreg-lookup src)))
               (%wasm-emit-lget! buf (vector-ref di 3))
               (%wasm-emit-lget! buf (vector-ref si 3))
               (%wasm-emit-simd-op! buf (if sub? 177 174))
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (begin
               ;; lo64 (2 x i32)
               (%wasm-emit-v128-read-lo-i64! buf dst) (%wasm-emit-lset! buf *wasm-loc-t0*)
               (%wasm-emit-v128-read-lo-i64! buf src) (%wasm-emit-lset! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-v128-i32x2-op! buf sub?)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               ;; hi64 (2 x i32)
               (%wasm-emit-v128-read-hi-i64! buf dst) (%wasm-emit-lset! buf *wasm-loc-t0*)
               (%wasm-emit-v128-read-hi-i64! buf src) (%wasm-emit-lset! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-v128-i32x2-op! buf sub?)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vadd-i64x2 %vsub-i64x2 %vxor-128 %vand-128 %vor-128)
       (let ((dst (cadr inst)) (src (caddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst) (%wasm-v128-simd-opnd? src))
             (let ((di (%wasm-vreg-lookup dst))
                   (si (%wasm-vreg-lookup src))
                   (sop (case op
                          ((%vadd-i64x2) 206) ((%vsub-i64x2) 209)
                          ((%vand-128) 78) ((%vor-128) 80) (else 81))))
               (%wasm-emit-lget! buf (vector-ref di 3))
               (%wasm-emit-lget! buf (vector-ref si 3))
               (%wasm-emit-simd-op! buf sop)
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (let ((iop (case op ((%vadd-i64x2) #x7C) ((%vsub-i64x2) #x7D) ((%vxor-128) #x85) ((%vand-128) #x83) (else #x84))))
               ;; lo64
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-v128-read-lo-i64! buf dst)
               (%wasm-emit-v128-read-lo-i64! buf src)
               (%wasm-buf-u8! buf iop)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               ;; hi64
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-v128-read-hi-i64! buf dst)
               (%wasm-emit-v128-read-hi-i64! buf src)
               (%wasm-buf-u8! buf iop)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vpack-f64x2)
       (let ((dst (cadr inst)) (lo (caddr inst)) (hi (cadddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst))
             (let ((di (%wasm-vreg-lookup dst)))
               (%wasm-emit-read-f64! buf lo)
               (%wasm-emit-simd-op! buf 20) ; f64x2.splat
               (%wasm-emit-read-f64! buf hi)
               (%wasm-emit-simd-op! buf 34) ; f64x2.replace_lane 1
               (%wasm-buf-u8! buf #x01)
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (begin
               (%wasm-emit-read-f64! buf lo) (%wasm-buf-u8! buf #xBD) (%wasm-emit-lset! buf *wasm-loc-t0*)
               (%wasm-emit-read-f64! buf hi) (%wasm-buf-u8! buf #xBD) (%wasm-emit-lset! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t0*)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vextract-f64x2)
       (let ((dst (cadr inst)) (src (caddr inst)) (lane (cadddr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? src))
             (let ((si (%wasm-vreg-lookup src)))
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-lget! buf (vector-ref si 3))
               (%wasm-emit-simd-op! buf 33) ; f64x2.extract_lane
               (%wasm-buf-u8! buf lane)
               (%wasm-emit-fdst-end! buf dst))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (if (= lane 0)
                   (%wasm-emit-v128-read-lo-i64! buf src)
                   (%wasm-emit-v128-read-hi-i64! buf src))
               (%wasm-buf-u8! buf #xBF)
               (%wasm-emit-fdst-end! buf dst)))))

      ((%vsplat-i32x4)
       (let ((dst (cadr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst))
             (let ((di (%wasm-vreg-lookup dst)))
               (%wasm-emit-read-i32! buf (caddr inst))
               (%wasm-emit-simd-op! buf 17) ; i32x4.splat
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (begin
               (%wasm-emit-read-i32! buf (caddr inst))
               (%wasm-buf-u8! buf #xAD) ; mask to u32 in i64
               (%wasm-emit-lset! buf *wasm-loc-t0*)
               (%wasm-emit-lget! buf *wasm-loc-t0*)
               (%wasm-emit-lget! buf *wasm-loc-t0*)
               (%wasm-emit-i64-const! buf 32)
               (%wasm-buf-u8! buf #x86)
               (%wasm-buf-u8! buf #x84)
               (%wasm-emit-lset! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t1*)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))

      ((%vsplat-i64x2)
       (let ((dst (cadr inst)))
         (if (and (car *wasm-cur-simd*) (%wasm-v128-simd-opnd? dst))
             (let ((di (%wasm-vreg-lookup dst)))
               (%wasm-emit-read-opnd! buf (caddr inst))
               (%wasm-emit-simd-op! buf 18) ; i64x2.splat
               (%wasm-emit-lset! buf (vector-ref di 3)))
             (begin
               (%wasm-emit-read-opnd! buf (caddr inst))
               (%wasm-emit-lset! buf *wasm-loc-t0*)
               (%wasm-emit-v128-store-lo-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t0*)
               (%wasm-emit-v128-store-lo-i64-end! buf dst)
               (%wasm-emit-v128-store-hi-i64-begin! buf dst)
               (%wasm-emit-lget! buf *wasm-loc-t0*)
               (%wasm-emit-v128-store-hi-i64-end! buf dst)))))
      ((%fcmp)
       (%wasm-emit-read-f64! buf (cadr inst))
       (%wasm-emit-lset! buf *wasm-loc-ft0*)
       ;; cmp_pf = isnan(f1) || isnan(f2)
       (%wasm-emit-lget! buf *wasm-loc-ft0*)
       (%wasm-emit-lget! buf *wasm-loc-ft0*)
       (%wasm-buf-u8! buf #x62) ; f64.ne
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-buf-u8! buf #x62)
       (%wasm-buf-u8! buf #x72) ; i32.or
       (%wasm-emit-gset! buf *wasm-g-cmp-pf*)
       (%wasm-emit-i64-const! buf 1)
       (%wasm-emit-gset! buf *wasm-g-cmp-s2*)
       (%wasm-emit-gget! buf *wasm-g-cmp-pf*)
       (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-i64-const! buf 0)
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-buf-u8! buf #x05)
       (%wasm-emit-lget! buf *wasm-loc-ft0*)
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-buf-u8! buf #x63) ; f64.lt
       (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-i64-const! buf 0)
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-buf-u8! buf #x05)
       (%wasm-emit-lget! buf *wasm-loc-ft0*)
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-buf-u8! buf #x64) ; f64.gt
       (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-i64-const! buf 2)
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-buf-u8! buf #x05)
       (%wasm-emit-i64-const! buf 1)
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-buf-u8! buf #x0B)
       (%wasm-buf-u8! buf #x0B)
       (%wasm-buf-u8! buf #x0B))
      ((%fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge)
       (let* ((dst (cadr inst))
              (lhs (caddr inst))
              (rhs (cadddr inst))
              (dvi (%wasm-vreg-lookup dst))
              (lvi (%wasm-vreg-lookup lhs))
              (rvi (%wasm-vreg-lookup rhs))
              (both-f32? (and lvi (equal? (vector-ref lvi 2) #x7D)
                              rvi (equal? (vector-ref rvi 2) #x7D)))
              (fop (if both-f32?
                       (case op
                         ((%fcmp-oeq) #x5B) ((%fcmp-une) #x5C)
                         ((%fcmp-olt) #x5D) ((%fcmp-ole) #x5F)
                         ((%fcmp-ogt) #x5E) (else #x60))
                       (case op
                         ((%fcmp-oeq) #x61) ((%fcmp-une) #x62)
                         ((%fcmp-olt) #x63) ((%fcmp-ole) #x65)
                         ((%fcmp-ogt) #x64) (else #x66)))))
         (if (and dvi (equal? (vector-ref dvi 2) #x7F))
             (begin
               (if both-f32?
                   (begin (%wasm-emit-lget! buf (vector-ref lvi 3))
                          (%wasm-emit-lget! buf (vector-ref rvi 3)))
                   (begin (%wasm-emit-read-f64! buf lhs)
                          (%wasm-emit-read-f64! buf rhs)))
               (%wasm-buf-u8! buf fop)
               (%wasm-emit-lset! buf (vector-ref dvi 3)))
             (begin
               (%wasm-emit-dst-begin! buf dst)
               (if both-f32?
                   (begin (%wasm-emit-lget! buf (vector-ref lvi 3))
                          (%wasm-emit-lget! buf (vector-ref rvi 3)))
                   (begin (%wasm-emit-read-f64! buf lhs)
                          (%wasm-emit-read-f64! buf rhs)))
               (%wasm-buf-u8! buf fop)
               (%wasm-buf-u8! buf #xAD)
               (%wasm-emit-dst-end! buf dst)))))
      ((%box-flonum)
       (%wasm-emit-addr-base-i32! buf (cadr inst) 8)
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-emit-memop! buf #x39 8))
      ((%unbox-flonum)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-addr-base-i32! buf (caddr inst) 8)
         (%wasm-emit-memop! buf #x2B 8)
         (%wasm-emit-fdst-end! buf dst)))

      ;; Allocation & references
      ((%alloc)
       (let ((dst (cadr inst))
             (bytes (caddr inst))
             (tag (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf bytes)
         (%wasm-emit-i64-const! buf tag)
         (%wasm-emit-helper-call! buf ctx *wasm-h-alloc-bump*)
         (%wasm-emit-dst-end! buf dst)))

      ((%alloc-stack)
       (let ((dst (cadr inst)) (offset (caddr inst)) (tag (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-gget! buf *wasm-g-sp*)
         (%wasm-emit-i64-const! buf (+ offset tag))
         (%wasm-buf-u8! buf #x7C)
         (%wasm-emit-dst-end! buf dst)))

      ((%code-ref)
       (let* ((dst (cadr inst))
              (lbl (caddr inst))
              (key (%wasm-lbl-key lbl))
              (raw-str (if (symbol? lbl) (symbol->raw-name lbl) (if (string? lbl) lbl "")))
              (tag-off (cond
                         ((string-starts-with? raw-str ".L_qpair_") 9)
                         ((string-starts-with? raw-str ".L_qvec_") 13)
                         (else 0)))
              (rec (%wasm-ctx-reloc-rec ctx)))
         (%wasm-emit-dst-begin! buf dst)
         (if rec
             (%wasm-emit-fn-table-or-data-ref! buf ctx key tag-off 14 18)
             (let* ((tbl-idx (%wasm-ctx-fn-table ctx key))
                    (data-addr (%wasm-ctx-data-addr ctx key))
                    (val (cond
                           (tbl-idx tbl-idx)
                           (data-addr (+ data-addr tag-off))
                           (else (error "wasm-backend: unresolved %code-ref label" lbl)))))
               (%wasm-emit-i64-const! buf val)))
         (%wasm-emit-dst-end! buf dst)))

      ((%str-ref)
       (let* ((dst (cadr inst))
              (lbl (caddr inst))
              (key (%wasm-lbl-key lbl))
              (rec (%wasm-ctx-reloc-rec ctx)))
         (%wasm-emit-dst-begin! buf dst)
         (if rec
             (%wasm-emit-i64-reloc! buf ctx 14 key 'data 3)
             (let ((addr (%wasm-ctx-data-addr ctx key)))
               (if (not addr)
                   (error "wasm-backend: unresolved %str-ref label" lbl))
               (%wasm-emit-i64-const! buf (+ addr *wasm-tag-string*))))
         (%wasm-emit-dst-end! buf dst)))

      ((%global-ref)
       (let* ((reg (cadr inst))
              (gname (mangle-gvar-label (caddr inst))))
         (%wasm-emit-dst-begin! buf reg)
         (%wasm-emit-gget-sym! buf ctx gname)
         (%wasm-emit-dst-end! buf reg)))

      ((%global-set!)
       (let* ((gname (mangle-gvar-label (cadr inst)))
              (reg (caddr inst)))
         (%wasm-emit-read-opnd! buf reg)
         (%wasm-emit-gset-sym! buf ctx gname)))

      ((%blockaddr)
       (let* ((dst (cadr inst))
              (lbl (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf (%wasm-blockaddr-id lbl))
         (%wasm-emit-dst-end! buf dst)))

      ((%global-addr %c-tls-addr)
       (let* ((dst (cadr inst))
              (var (caddr inst))
              (key (%wasm-lbl-key var))
              (rec (%wasm-ctx-reloc-rec ctx)))
         (%wasm-emit-dst-begin! buf dst)
         (if rec
             (let ((rt-meta (%wasm-rt-meta-addr key)))
               (cond
                 (rt-meta (%wasm-emit-i64-const! buf rt-meta))
                 ((%wasm-ctx-data-addr ctx key)
                  (%wasm-emit-i64-reloc! buf ctx 14 key 'data 0))
                 (else
                  (%wasm-emit-i64-reloc! buf ctx 18 key 'func 0))))
             (let* ((daddr (%wasm-ctx-data-addr ctx key))
                    (tidx (%wasm-ctx-fn-table ctx key))
                    (val (or daddr tidx)))
               (if (not val)
                   (error "wasm-backend: unresolved %global-addr" var))
               (%wasm-emit-i64-const! buf val)))
         (%wasm-emit-dst-end! buf dst)))

      ;; Calls
      ((%direct-call)
       (let* ((lbl (cadr inst))
              (frame-shift (caddr inst))
              (key (%wasm-lbl-key lbl)))
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-call-sym! buf ctx key)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))
         (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)))

      ((%call-indirect)
       (let ((target-reg (cadr inst))
             (frame-shift (caddr inst))
             (al-val (if (pair? (cdddr inst)) (cadddr inst) #f)))
         (if (number? al-val)
             (begin
               (%wasm-emit-i64-const! buf al-val)
               (%wasm-emit-gset! buf *wasm-g-ret*)))
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-read-opnd! buf target-reg)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call-indirect-v! buf)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))
         (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)))

      ((%call-closure)
       (let ((frame-shift (cadr inst)))
         (%wasm-emit-addr-offset-i32! buf '%tmp0 -1)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp1*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-gget! buf *wasm-g-tmp1*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call-indirect-v! buf)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))
         (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)))

      ;; Multi-values
      ((%set-values-count)
       (%wasm-emit-i64-const! buf (cadr inst))
       (%wasm-emit-gset! buf *wasm-g-values-count*))

      ((%store-values-buf)
       (let ((base-si (cadr inst)) (count (caddr inst)))
         (let loop ((i 0))
           (if (< i count)
               (begin
                 (%wasm-emit-i32-const! buf (+ *wasm-values-buf-addr* (* i 8)))
                 (%wasm-emit-addr-offset-i32! buf '%sp (+ base-si (* -8 i)))
                 (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
                 (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
                 (loop (+ i 1)))))))

      ((%dispatch-consumer)
       (let ((consumer-si (cadr inst))
             (aligned-si (caddr inst))
             (frame-shift (cadddr inst)))
         ;; Save & reset values_count BEFORE calling consumer (Issue #1232) and clamp <= 64
         (%wasm-emit-gget! buf *wasm-g-values-count*)
         (%wasm-emit-lset! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 1)
         (%wasm-emit-gset! buf *wasm-g-values-count*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 64)
         (%wasm-buf-u8! buf #x56) ; i64.gt_u
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-i64-const! buf 64)
         (%wasm-emit-lset! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf #x0B)
         ;; Load closure & code index
         (%wasm-emit-addr-offset-i32! buf '%sp consumer-si)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-addr-offset-i32! buf '%tmp0 -1)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp1*)
         ;; For single-value returns (vc == 1), value lives in %ret, not values_buf[0]
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 1)
         (%wasm-buf-u8! buf #x51) ; i64.eq
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-i32-const! buf *wasm-values-buf-addr*)
         (%wasm-emit-gget! buf *wasm-g-ret*)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf #x0B)
         ;; Copy values_buf[6..vc-1] in ascending order into [%sp + aligned_si + (vi - 6)*8]
         (%wasm-emit-i64-const! buf 6)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40) ; block done
         (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x40) ; loop vi
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf #x59) ; i64.ge_s
         (%wasm-buf-u8! buf #x0D) (%wasm-buf-uleb! buf 1) ; br_if done
         (%wasm-emit-addr-offset-i32! buf '%sp aligned-si)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 6)
         (%wasm-buf-u8! buf #x7D) ; i64.sub
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-i32-const! buf 8)
         (%wasm-buf-u8! buf #x6C)
         (%wasm-buf-u8! buf #x6A) ; i32.add (ascending!)
         (%wasm-emit-i32-const! buf *wasm-values-buf-addr*)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-i32-const! buf 8)
         (%wasm-buf-u8! buf #x6C)
         (%wasm-buf-u8! buf #x6A) ; i32.add
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 1)
         (%wasm-buf-u8! buf #x7C)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-buf-u8! buf #x0C) (%wasm-buf-uleb! buf 0)
         (%wasm-buf-u8! buf #x0B)
         (%wasm-buf-u8! buf #x0B)
         ;; Populate %arg0..%arg5 for counts > k
         (let aloop ((k 0))
           (if (< k 6)
               (begin
                 (%wasm-emit-lget! buf *wasm-loc-t1*)
                 (%wasm-emit-i64-const! buf k)
                 (%wasm-buf-u8! buf #x55) ; i64.gt_s
                 (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
                 (%wasm-emit-i32-const! buf (+ *wasm-values-buf-addr* (* k 8)))
                 (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
                 (%wasm-emit-gset! buf (+ *wasm-g-arg0* k))
                 (%wasm-buf-u8! buf #x0B)
                 (aloop (+ k 1)))))
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 4)
         (%wasm-buf-u8! buf #x7E)
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-gget! buf *wasm-g-tmp1*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call-indirect-v! buf)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))
         (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)))

      ;; Host-abstracted runtime I/O & minimal POSIX syscall virtualization (:wasm-js)
      ;; Issue #1291: If target is defined in the merged polyglot module, emit direct Wasm call!
      ((%c-call %call-foreign)
       (let* ((func (cadr inst))
              (frame-shift (if (pair? (cddr inst)) (caddr inst) 0))
              (fname (if (symbol? func) (symbol->raw-name func) func))
              (merged-idx (if (not (%wasm-ctx-reloc-rec ctx))
                              (%wasm-ctx-fn-idx ctx fname)
                              #f)))
         (cond
           (merged-idx
            (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
            (%wasm-emit-call! buf merged-idx)
            (%wasm-emit-sp-adjust! buf (+ frame-shift 8)))
           ((not (eq? (%wasm-ctx-host-mode ctx) 'wasm-js))
            (error "wasm-backend: %c-call requires --target=wasm-js" func))
           (else
            (let ((slot (cond
                          ((string=? fname "proteus_write_char")   *wasm-h-write-char*)
                          ((string=? fname "proteus_write_string") *wasm-h-write-string*)
                          ((string=? fname "proteus_flush")        *wasm-h-flush*)
                          ((string=? fname "proteus_flush_stderr") *wasm-h-flush-stderr*)
                          ((string=? fname "proteus_read_char")    *wasm-h-read-char*)
                          ((string=? fname "proteus_peek_char")    *wasm-h-peek-char*)
                          (else (error "wasm-backend: unsupported %c-call target in wasm-js" fname)))))
              (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
              (%wasm-emit-helper-call! buf ctx slot)
              (%wasm-emit-sp-adjust! buf (+ frame-shift 8)))))))

      ((%syscall)
       (if (not (eq? (%wasm-ctx-host-mode ctx) 'wasm-js))
           (error "wasm-backend: %syscall requires --target=wasm-js"))
       (let* ((has-si? (pair? (cdr inst)))
              (si (if has-si? (cadr inst) 0))
              (load-arg!
               (lambda (k)
                 (if has-si?
                     (begin
                       (%wasm-emit-addr-offset-i32! buf '%sp (- si (* k 8)))
                       (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
                     (let ((g (case k
                                ((0) *wasm-g-ret*)
                                ((1) *wasm-g-arg0*)
                                ((2) *wasm-g-arg1*)
                                ((3) *wasm-g-arg2*)
                                (else *wasm-g-tmp0*))))
                       (%wasm-emit-gget! buf g))))))
         (load-arg! 0)
         (load-arg! 1)
         (load-arg! 2)
         (load-arg! 3)
         (%wasm-emit-helper-call! buf ctx *wasm-h-syscall*)
         (%wasm-emit-gset! buf *wasm-g-ret*)))

      ((%osal-io-open %osal-io-read %osal-io-write %osal-io-close
        %osal-clock-mono-ns
        %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
        %osal-poll-create %osal-poll-ctl %osal-poll-wait
        %osal-mmap %osal-munmap)
       (let* ((op (car inst))
              (has-si? (pair? (cdr inst)))
              (si (if has-si? (cadr inst) 0))
              (nr (case op
                    ((%osal-io-open)  2)
                    ((%osal-io-read)  0)
                    ((%osal-io-write) 1)
                    ((%osal-io-close) 3)
                    (else #f)))
              (load-arg!
               (lambda (k)
                 (if has-si?
                     (begin
                       (%wasm-emit-addr-offset-i32! buf '%sp (- si (* k 8)))
                       (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
                     (let ((g (case k
                                ((0) *wasm-g-arg0*)
                                ((1) *wasm-g-arg1*)
                                ((2) *wasm-g-arg2*)
                                (else *wasm-g-tmp0*))))
                       (%wasm-emit-gget! buf g))))))
         (cond
           ((and nr (eq? (%wasm-ctx-host-mode ctx) 'wasm-js))
            (%wasm-emit-i64-const! buf nr)
            (load-arg! 0)
            (load-arg! 1)
            (load-arg! 2)
            (%wasm-emit-helper-call! buf ctx *wasm-h-syscall*)
            (%wasm-emit-gset! buf *wasm-g-ret*))
           (else
            ;; Unsupported OSAL ops fail closed with -ENOSYS (-38) on Wasm32
            (%wasm-emit-i64-const! buf -38)
            (%wasm-emit-gset! buf *wasm-g-ret*)))))

      ;; Cooperative Wasm32 MVP exception handling (no setjmp/EH proposal)
      ((%push-handler)
       (if (%wasm-ctx-has-exn? ctx)
           (let* ((catch-lbl (cadr inst))
                  (frame-si (caddr inst))
                  (handler-si (cadddr inst))
                  (catch-idx (%wasm-ctx-lbl-idx ctx catch-lbl)))
             (if (not catch-idx)
                 (error "wasm-backend: unresolved %push-handler catch label" catch-lbl))
             ;; t0 = sp + frame-si
             (%wasm-emit-gget! buf *wasm-g-sp*)
             (%wasm-emit-i64-const! buf frame-si)
             (%wasm-buf-u8! buf #x7C)
             (%wasm-emit-lset! buf *wasm-loc-t0*)
             ;; [t0 + 0] = prev handler_chain
             (%wasm-emit-lget! buf *wasm-loc-t0*) (%wasm-buf-u8! buf #xA7)
             (%wasm-emit-gget! buf *wasm-g-handler-chain*)
             (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
             ;; [t0 + 8] = entry_sp
             (%wasm-emit-lget! buf *wasm-loc-t0*) (%wasm-buf-u8! buf #xA7)
             (%wasm-emit-lget! buf *wasm-loc-entry-sp*)
             (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x08)
             ;; [t0 + 24] = catch basic block index
             (%wasm-emit-lget! buf *wasm-loc-t0*) (%wasm-buf-u8! buf #xA7)
             (%wasm-emit-i64-const! buf catch-idx)
             (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x18)
             ;; [t0 + 32] = handler closure *(sp + handler-si)
             (%wasm-emit-lget! buf *wasm-loc-t0*) (%wasm-buf-u8! buf #xA7)
             (%wasm-emit-addr-offset-i32! buf '%sp handler-si)
             (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
             (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x20)
             ;; handler_chain = t0
             (%wasm-emit-lget! buf *wasm-loc-t0*)
             (%wasm-emit-gset! buf *wasm-g-handler-chain*))))

      ((%pop-handler)
       (if (%wasm-ctx-has-exn? ctx)
           (let ((frame-si (cadr inst)))
             (%wasm-emit-addr-offset-i32! buf '%sp frame-si)
             (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
             (%wasm-emit-gset! buf *wasm-g-handler-chain*))))

      ((%raise)
       (if (%wasm-ctx-has-exn? ctx)
           (begin
             ;; Unhandled exception -> trap
             (%wasm-emit-gget! buf *wasm-g-handler-chain*)
             (%wasm-emit-i64-const! buf 0)
             (%wasm-buf-u8! buf #x51) ; i64.eq
             (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
             (%wasm-buf-u8! buf #x00) ; unreachable
             (%wasm-buf-u8! buf #x0B)
             (%wasm-emit-gget! buf *wasm-g-ret*)
             (%wasm-emit-gset! buf *wasm-g-exn-val*)
             (%wasm-emit-i32-const! buf 1)
             (%wasm-emit-gset! buf *wasm-g-exn-active*)
             (%wasm-emit-exn-unwind-check! buf ctx dispatch-depth extra-depth)
             (%wasm-buf-u8! buf #x00))
           (%wasm-buf-u8! buf #x00)))

      ((%capture-cc)
       (%wasm-buf-u8! buf #x00)) ; unreachable (call/cc not supported in Wasm32 MVP)

      ;; Explicit fail-closed rejection for host-only or unsupported opcodes
      (else
       (error "wasm-backend: unsupported LIR opcode" op)))))
