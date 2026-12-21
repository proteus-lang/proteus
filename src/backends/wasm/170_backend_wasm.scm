;;; =======================================================================
;;; Proteus Backend: Native Wasm32 Binary Module Emitter
;;; Path: src/backends/wasm/170_backend_wasm.scm
;;; Conforms to DSN-33-14 §4.2 & Issue #1141
;;;
;;; Emits a standalone, zero-import WebAssembly binary (.wasm) directly
;;; from %lir-program with zero external toolchain dependencies.
;;; =======================================================================

(define *wasm-stdlib-num-fns*
  '("proteus_fn_num_plus" "proteus_fn_num_" "proteus_fn_num_star"
    "proteus_fn_num_slash" "proteus_fn_num_eq" "proteus_fn_num_lt"
    "proteus_fn_num_lt_eq" "proteus_fn_num_gt" "proteus_fn_num_gt_eq"
    "proteus_fn_num_quotient" "proteus_fn_num_modulo"
    "proteus_fn_num_bitwise_and" "proteus_fn_num_bitwise_ior"))

(define *wasm-ctx-sizeof-bytes* 40) ; 8 fields: 3*i32(4) + align(4) + 2*i64(8) + 3*i32(4) -> 40 bytes
;; Field offsets inside proteus_ctx (all little-endian):
;;   0: i32 arena_base
;;   4: i32 arena_cap
;;   8: i32 arena_used
;;  12: i32 pad
;;  16: i64 fuel_limit
;;  24: i64 fuel_used
;;  32: i32 last_error
;;  36: i32 initialized

;;; -----------------------------------------------------------------------
;;; 1. Code-Body & Type Section Encoders
;;; -----------------------------------------------------------------------

(define (%wasm-encode-locals-list pairs)
  ;; pairs: ((count . valtype) ...)
  (let ((buf (%wasm-make-buf)))
    (%wasm-buf-uleb! buf (length pairs))
    (for-each (lambda (p)
                (%wasm-buf-uleb! buf (car p))
                (%wasm-buf-u8! buf (cdr p)))
              pairs)
    (%wasm-buf->bv buf)))

(define *wasm-std-locals-bv*
  (%wasm-encode-locals-list '((2 . #x7F) (2 . #x7E) (1 . #x7C)))) ; pc, p0 (i32), t0, t1 (i64), ft0 (f64)

(define (%wasm-wrap-func-body locals-bv body-bv)
  (let ((full (%wasm-bv-concat-list (list locals-bv body-bv (%wasm-bytes->bv '(#x0B))))))
    (%wasm-bv-concat-list (list (%wasm-encode-uleb128 (bytevector-length full)) full))))

(define (%wasm-encode-functype params results)
  (%wasm-bv-concat-list
   (list (%wasm-bytes->bv '(#x60))
         (%wasm-encode-vec (map (lambda (t) (%wasm-bytes->bv (list t))) params))
         (%wasm-encode-vec (map (lambda (t) (%wasm-bytes->bv (list t))) results)))))

;;; -----------------------------------------------------------------------
;;; 2. Internal Helper Function Bodies
;;; -----------------------------------------------------------------------

(define (%wasm-build-trap-body)
  (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-bytes->bv '(#x00))))

(define (%wasm-build-memcpy-body)
  ;; (dst: i32 [0], src: i32 [1], len: i32 [2]) -> ()
  ;; local i: i32 [3]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b 0)
    (%wasm-emit-lset! b 3)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40) ; block done
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40) ; loop L
    (%wasm-emit-lget! b 3)
    (%wasm-emit-lget! b 2)
    (%wasm-buf-u8! b #x4F) ; i32.ge_u
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (%wasm-emit-lget! b 0) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lget! b 1) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.load8_u
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.store8
    (%wasm-emit-lget! b 3) (%wasm-emit-i32-const! b 1) (%wasm-buf-u8! b #x6A) (%wasm-emit-lset! b 3)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-alloc-bump-body)
  ;; (bytes: i64 [0], tag: i64 [1]) -> i64
  ;; local ptr: i64 [2], aligned: i64 [3], next: i64 [4]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-hp*)
    (%wasm-emit-lset! b 2)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i64-const! b 7)
    (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b -8)
    (%wasm-buf-u8! b #x83)
    (%wasm-emit-lset! b 3)
    ;; Guard negative / overflow align
    (%wasm-emit-lget! b 3)
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x54) ; i64.lt_u
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 2)
    (%wasm-emit-lget! b 3)
    (%wasm-buf-u8! b #x7C)
    (%wasm-emit-lset! b 4)
    ;; Guard wraparound or hlim exhaustion
    (%wasm-emit-lget! b 4)
    (%wasm-emit-lget! b 2)
    (%wasm-buf-u8! b #x54) ; next < ptr
    (%wasm-emit-lget! b 4)
    (%wasm-emit-gget! b *wasm-g-hlim*)
    (%wasm-buf-u8! b #x56) ; next > hlim
    (%wasm-buf-u8! b #x72) ; i32.or
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x00) ; unreachable (OOM trap, CWE-400/787)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 4)
    (%wasm-emit-gset! b *wasm-g-hp*)
    (%wasm-emit-lget! b 2)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x7C) ; ptr + tag
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((3 . #x7E))) (%wasm-buf->bv b))))

(define (%wasm-build-add-ovf-body)
  ;; (a: i64 [0], b: i64 [1]) -> i64 (0 or 1)
  (let ((b (%wasm-make-buf)))
    ;; (b > 0 && a > INT64_MAX - b) || (b < 0 && a < INT64_MIN - b)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x55)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 9223372036854775807) (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #x55)
    (%wasm-buf-u8! b #x71)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x53)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b -9223372036854775808) (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #x53)
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #xAD)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-sub-ovf-body)
  ;; (a: i64 [0], b: i64 [1]) -> i64 (0 or 1)
  (let ((b (%wasm-make-buf)))
    ;; (b < 0 && a > INT64_MAX + b) || (b > 0 && a < INT64_MIN + b)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x53)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 9223372036854775807) (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x7C) (%wasm-buf-u8! b #x55)
    (%wasm-buf-u8! b #x71)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x55)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b -9223372036854775808) (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x7C) (%wasm-buf-u8! b #x53)
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #xAD)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-mul-ovf-body)
  ;; (a: i64 [0], b: i64 [1]) -> i64 (0 or 1)
  ;; Avoids i64.div_s trap on b==0 or INT64_MIN / -1
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x50) ; a == 0
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x50) ; b == 0
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; Special case a == -1 -> overflow iff b == INT64_MIN
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b -1) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b -9223372036854775808) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; Special case b == -1 -> overflow iff a == INT64_MIN
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b -1) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b -9223372036854775808) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; General case: check (a * b) / b != a (exact, safe since b != 0 and b != -1)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x7E) ; a * b
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x7F) ; (a * b) / b
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x52) ; != a
    (%wasm-buf-u8! b #xAD)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-slow-neg-body neg-fidx)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-ret*)
    (%wasm-emit-gset! b *wasm-g-arg0*)
    (%wasm-emit-i64-const! b 4)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-emit-i64-const! b 0)
    (%wasm-emit-gset! b *wasm-g-tmp0*)
    (%wasm-emit-call! b neg-fidx)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-slow-bin-body target-fidx sp-off)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-addr-offset-i32! b '%sp sp-off)
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-gset! b *wasm-g-arg0*)
    (%wasm-emit-gget! b *wasm-g-ret*)
    (%wasm-emit-gset! b *wasm-g-arg1*)
    (%wasm-emit-i64-const! b 8)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-emit-i64-const! b 0)
    (%wasm-emit-gset! b *wasm-g-tmp0*)
    (%wasm-emit-call! b target-fidx)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

;;; -----------------------------------------------------------------------
;;; 2b. :wasm-js Host-Abstracted Standard I/O Stub Bodies (Issue #1188)
;;; -----------------------------------------------------------------------

(define (%wasm-build-flush-body host-write-fidx fd buf-addr len-addr)
  ;; () -> ()  [local 0: len (i32)]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b len-addr)
    (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.load
    (%wasm-emit-lset! b 0)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x4A) ; i32.gt_s
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b len-addr)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; clear len first
    (%wasm-emit-i32-const! b fd)
    (%wasm-emit-i32-const! b buf-addr)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-call! b host-write-fidx)
    (%wasm-buf-u8! b #x1A) ; drop
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b 111) ; #t
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-emit-byte-body flush-fidx)
  ;; (byte: i32 [0]) -> ()  [local 1: len (i32)]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b *wasm-io-out-len*)
    (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b 1)
    (%wasm-emit-i32-const! b *wasm-io-out-buf*)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x6A) ; i32.add
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.store8
    (%wasm-emit-lget! b 1)
    (%wasm-emit-i32-const! b 1)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lset! b 1)
    (%wasm-emit-i32-const! b *wasm-io-out-len*)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.store
    (%wasm-emit-lget! b 1)
    (%wasm-emit-i32-const! b *wasm-io-out-cap*)
    (%wasm-buf-u8! b #x4F) ; i32.ge_u
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-call! b flush-fidx)
    (%wasm-buf-u8! b #x0B)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-write-char-body emit-byte-fidx)
  ;; () -> ()  reads tagged char from %arg0, emits low byte
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-arg0*)
    (%wasm-emit-i64-const! b 8)
    (%wasm-buf-u8! b #x87) ; i64.shr_s
    (%wasm-buf-u8! b #xA7) ; i32.wrap_i64
    (%wasm-emit-i32-const! b 255)
    (%wasm-buf-u8! b #x71) ; i32.and
    (%wasm-emit-call! b emit-byte-fidx)
    (%wasm-emit-i64-const! b 111) ; #t
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-write-string-body emit-byte-fidx)
  ;; () -> ()  reads tagged string from %arg0 (tag 3), writes NUL-terminated bytes
  ;; local 0: ptr (i32), local 1: ch (i32)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-arg0*)
    (%wasm-emit-i64-const! b 3)
    (%wasm-buf-u8! b #x7D) ; i64.sub
    (%wasm-buf-u8! b #xA7) ; i32.wrap_i64
    (%wasm-emit-lset! b 0)
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x45) ; i32.eqz
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 111)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40) ; block done
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40) ; loop L
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) ; i32.load8_u
    (%wasm-emit-lset! b 1)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x45) ; i32.eqz
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1) ; br_if done
    (%wasm-emit-lget! b 1)
    (%wasm-emit-call! b emit-byte-fidx)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 1)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lset! b 0)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0) ; br L
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b 111) ; #t
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((2 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-read-char-body host-read-fidx)
  ;; () -> ()  reads 1 byte from stdin via peek buffer or env.proteus_host_read
  ;; local 0: n (i32)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b *wasm-io-has-peek*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b *wasm-io-has-peek*)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i32-const! b *wasm-io-peek-byte*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #xAD) ; i64.extend_i32_u
    (%wasm-emit-i64-const! b 8)
    (%wasm-buf-u8! b #x86) ; i64.shl
    (%wasm-emit-i64-const! b 14)
    (%wasm-buf-u8! b #x84) ; i64.or
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b 0)
    (%wasm-emit-i32-const! b *wasm-io-read-byte*)
    (%wasm-emit-i32-const! b 1)
    (%wasm-emit-call! b host-read-fidx)
    (%wasm-emit-lset! b 0)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x4C) ; i32.le_s
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 79) ; EOF
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x05)
    (%wasm-emit-i32-const! b *wasm-io-read-byte*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #xAD) ; i64.extend_i32_u
    (%wasm-emit-i64-const! b 8)
    (%wasm-buf-u8! b #x86)
    (%wasm-emit-i64-const! b 14)
    (%wasm-buf-u8! b #x84)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x0B)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-peek-char-body host-read-fidx)
  ;; () -> ()  peeks 1 byte from stdin via env.proteus_host_read
  ;; local 0: n (i32)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b *wasm-io-has-peek*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x45) ; i32.eqz
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0)
    (%wasm-emit-i32-const! b *wasm-io-peek-byte*)
    (%wasm-emit-i32-const! b 1)
    (%wasm-emit-call! b host-read-fidx)
    (%wasm-emit-lset! b 0)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x4C) ; i32.le_s
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 79) ; EOF
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-io-has-peek*)
    (%wasm-emit-i32-const! b 1)
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-io-peek-byte*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #xAD) ; i64.extend_i32_u
    (%wasm-emit-i64-const! b 8)
    (%wasm-buf-u8! b #x86)
    (%wasm-emit-i64-const! b 14)
    (%wasm-buf-u8! b #x84)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-encode-func-import mod-name field-name type-idx)
  (%wasm-bv-concat-list
   (list (%wasm-encode-name mod-name)
         (%wasm-encode-name field-name)
         (%wasm-bytes->bv '(#x00))
         (%wasm-encode-uleb128 type-idx))))

;;; -----------------------------------------------------------------------
;;; 3. C ABI Library Runtime Wrapper Bodies (1:1 Parity with --target=wasm-via-c)
;;; -----------------------------------------------------------------------

(define (%wasm-build-wasm-alloc-body)
  ;; (n: i32 [0]) -> i32; local aligned: i32 [1], ptr: i32 [2]
  ;; Bounds check against negative n, align overflow, and 256 KB heap (CWE-125/787)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x48) ; i32.lt_s
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-i32-const! b 7)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-i32-const! b -8)
    (%wasm-buf-u8! b #x71)
    (%wasm-emit-lset! b 1)
    (%wasm-emit-lget! b 1)
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x49) ; aligned < n
    (%wasm-emit-gget! b *wasm-g-heap-used*)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-i32-const! b *wasm-heap-size*)
    (%wasm-buf-u8! b #x4B) ; used + aligned > heap_size (u32)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-heap-base*)
    (%wasm-emit-gget! b *wasm-g-heap-used*)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lset! b 2)
    (%wasm-emit-gget! b *wasm-g-heap-used*)
    (%wasm-emit-lget! b 1)
    (%wasm-buf-u8! b #x6A)
    (%wasm-emit-gset! b *wasm-g-heap-used*)
    (%wasm-emit-lget! b 2)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((2 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-wasm-reset-body)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b 0)
    (%wasm-emit-gset! b *wasm-g-heap-used*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-ctx-sizeof-body)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-i32-const! b *wasm-ctx-sizeof-bytes*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-ctx-create-body wasm-alloc-fidx)
  ;; (arena_bytes: i32 [0], fuel_limit: i64 [1]) -> i32; local ctx: i32 [2], base: i32 [3]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 4096) (%wasm-buf-u8! b #x49)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 4096) (%wasm-emit-lset! b 0)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-ctx-sizeof-bytes*)
    (%wasm-emit-call! b wasm-alloc-fidx)
    (%wasm-emit-lset! b 2)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0)
    (%wasm-emit-call! b wasm-alloc-fidx)
    (%wasm-emit-lset! b 3)
    (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; Initialize fields
    (%wasm-emit-lget! b 2) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 4) (%wasm-buf-u8! b #x6A) (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 16) (%wasm-buf-u8! b #x6A) (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 24) (%wasm-buf-u8! b #x6A) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 36) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((2 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-ctx-init-static-body)
  ;; (buf: i32 [0], cap: i32 [1], fuel_limit: i64 [2]) -> i32; local hdr: i32 [3]
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x45)
    (%wasm-emit-lget! b 1) (%wasm-emit-i32-const! b (+ *wasm-ctx-sizeof-bytes* 64)) (%wasm-buf-u8! b #x4D)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b (%wasm-align-up *wasm-ctx-sizeof-bytes* 16))
    (%wasm-emit-lset! b 3)
    (%wasm-emit-lget! b 0) (%wasm-emit-lget! b 0) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x6A) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 4) (%wasm-buf-u8! b #x6A) (%wasm-emit-lget! b 1) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x6B) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 16) (%wasm-buf-u8! b #x6A) (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 24) (%wasm-buf-u8! b #x6A) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 36) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-ctx-reset-body)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x0F) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 24) (%wasm-buf-u8! b #x6A) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-ctx-destroy-body)
  (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-bytes->bv '())))

(define (%wasm-build-ctx-last-error-body)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b -1) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-export-param-types params)
  (let loop ((ps params) (acc '(#x7F))) ; ctx: i32
    (if (null? ps)
        (reverse acc)
        (let ((pt (cadar ps)))
          (cond
            ((or (eq? pt 'i32) (eq? pt 'bool))
             (loop (cdr ps) (cons #x7F acc)))
            ((eq? pt 'f64)
             (loop (cdr ps) (cons #x7C acc)))
            ((eq? pt 'bytes-slice)
             (loop (cdr ps) (cons #x7F (cons #x7F acc)))) ; ptr, len (i32, i32)
            ((eq? pt 'bytes-out)
             (loop (cdr ps) (cons #x7F (cons #x7F (cons #x7F acc))))) ; ptr, cap, out_len_ptr
            (else
             (loop (cdr ps) (cons #x7E acc)))))))) ; i64 / u64

(define (%wasm-export-ret-type rt)
  (cond
    ((or (eq? rt 'i32) (eq? rt 'status-i32) (eq? rt 'bool)) #x7F)
    ((eq? rt 'f64) #x7C)
    (else #x7E)))

(define (%wasm-emit-ret-err! b ret-ty err-code)
  (if (= ret-ty #x7F)
      (%wasm-emit-i32-const! b err-code)
      (%wasm-emit-i64-const! b err-code))
  (%wasm-buf-u8! b #x0F))

(define (%wasm-build-export-wrapper-body sp target-fidx memcpy-fidx)
  ;; Matches src/backends/c/160_backend_c.scm %c-export-emit-runtime-and-wrappers! 1:1
  (let* ((params (cadr sp))
         (rt (caddr sp))
         (ret-ty (%wasm-export-ret-type rt))
         (param-tys (%wasm-export-param-types params))
         (nparams (length param-tys))
         (loc-arena-base nparams)        ; i32
         (loc-arena-cap  (+ nparams 1))  ; i32
         (loc-need       (+ nparams 2))  ; i32
         (loc-rbv        (+ nparams 3))  ; i32
         (loc-rlen       (+ nparams 4))  ; i32
         (loc-fuel-lim   (+ nparams 5))  ; i64
         (loc-fuel-used  (+ nparams 6))  ; i64
         (arg-count (length params))
         (out-info (let find ((ps params) (li 1))
                     (cond
                       ((null? ps) #f)
                       ((eq? (cadar ps) 'bytes-out) (list li (+ li 1) (+ li 2))) ; ptr, cap, len_ptr
                       ((eq? (cadar ps) 'bytes-slice) (find (cdr ps) (+ li 2)))
                       (else (find (cdr ps) (+ li 1))))))
         (b (%wasm-make-buf)))
    ;; Validate ctx != NULL
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-ret-err! b ret-ty -1)
    (%wasm-buf-u8! b #x0B)
    ;; Load arena_base & arena_cap
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b loc-arena-base)
    (%wasm-emit-lget! b loc-arena-base) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-ret-err! b ret-ty -1)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 4) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b loc-arena-cap)
    ;; Fuel check
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 16) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b loc-fuel-lim)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 24) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b loc-fuel-used)
    (%wasm-emit-lget! b loc-fuel-lim) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x56) ; > 0
    (%wasm-emit-lget! b loc-fuel-used) (%wasm-emit-lget! b loc-fuel-lim) (%wasm-buf-u8! b #x5A) ; >= lim
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -3) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-ret-err! b ret-ty -3)
    (%wasm-buf-u8! b #x0B)
    ;; fuel_used++, last_error = 0
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 24) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lget! b loc-fuel-used) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x7C)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    ;; Validate slice / bytes-out params
    (let vloop ((ps params) (li 1))
      (if (pair? ps)
          (let ((pt (cadar ps)))
            (cond
              ((eq? pt 'bytes-slice)
               ;; if (!ptr && len > 0) return -1
               (%wasm-emit-lget! b li) (%wasm-buf-u8! b #x45)
               (%wasm-emit-lget! b (+ li 1)) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x4B)
               (%wasm-buf-u8! b #x71)
               (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
               (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -1) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
               (%wasm-emit-ret-err! b ret-ty -1)
               (%wasm-buf-u8! b #x0B)
               ;; if (len > 16MB) return -2
               (%wasm-emit-lget! b (+ li 1)) (%wasm-emit-i32-const! b 16777216) (%wasm-buf-u8! b #x4B)
               (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
               (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -2) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
               (%wasm-emit-ret-err! b ret-ty -2)
               (%wasm-buf-u8! b #x0B)
               (vloop (cdr ps) (+ li 2)))
              ((eq? pt 'bytes-out)
               ;; if (!ptr || !len_ptr) return -1
               (%wasm-emit-lget! b li) (%wasm-buf-u8! b #x45)
               (%wasm-emit-lget! b (+ li 2)) (%wasm-buf-u8! b #x45)
               (%wasm-buf-u8! b #x72)
               (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
               (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -1) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
               (%wasm-emit-ret-err! b ret-ty -1)
               (%wasm-buf-u8! b #x0B)
               (vloop (cdr ps) (+ li 3)))
              (else
               (vloop (cdr ps) (+ li 1)))))))
    ;; Setup %hp = arena_base + arena_used, %hlim = arena_base + arena_cap, %sp = stack_top
    (%wasm-emit-lget! b loc-arena-base)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #x28) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #xAD)
    (%wasm-emit-gset! b *wasm-g-hp*)
    (%wasm-emit-lget! b loc-arena-base) (%wasm-emit-lget! b loc-arena-cap) (%wasm-buf-u8! b #x6A)
    (%wasm-buf-u8! b #xAD)
    (%wasm-emit-gset! b *wasm-g-hlim*)
    (%wasm-emit-i64-const! b *wasm-stack-top*)
    (%wasm-emit-gset! b *wasm-g-sp*)
    ;; Marshal args into %arg0..%arg5
    (let mloop ((ps params) (ai 0) (li 1))
      (if (pair? ps)
          (let ((pt (cadar ps)))
            (cond
              ((eq? pt 'bool)
               (%wasm-emit-i64-const! b 111)
               (%wasm-emit-i64-const! b 47)
               (%wasm-emit-lget! b li)
               (%wasm-buf-u8! b #x1B)
               (%wasm-emit-gset! b (+ *wasm-g-arg0* ai))
               (mloop (cdr ps) (+ ai 1) (+ li 1)))
              ((eq? pt 'i32)
               (%wasm-emit-lget! b li)
               (%wasm-buf-u8! b #xAC) ; i64.extend_i32_s
               (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x86)
               (%wasm-emit-gset! b (+ *wasm-g-arg0* ai))
               (mloop (cdr ps) (+ ai 1) (+ li 1)))
              ((eq? pt 'bytes-slice)
               ;; _need = 8 + ((len + 7) & ~7)
               (%wasm-emit-lget! b (+ li 1)) (%wasm-emit-i32-const! b 7) (%wasm-buf-u8! b #x6A)
               (%wasm-emit-i32-const! b -8) (%wasm-buf-u8! b #x71)
               (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
               (%wasm-emit-lset! b loc-need)
               ;; if (hp + need > hlim) return -4
               (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-emit-lget! b loc-need) (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x7C)
               (%wasm-emit-gget! b *wasm-g-hlim*) (%wasm-buf-u8! b #x56)
               (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
               (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -4) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
               (%wasm-emit-ret-err! b ret-ty -4)
               (%wasm-buf-u8! b #x0B)
               ;; _bv[0] = len << 2
               (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-buf-u8! b #xA7)
               (%wasm-emit-lget! b (+ li 1)) (%wasm-buf-u8! b #xAD)
               (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x86)
               (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
               ;; memcpy(_bv + 8, ptr, len)
               (%wasm-emit-lget! b (+ li 1)) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x4B)
               (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
               (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-buf-u8! b #xA7) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
               (%wasm-emit-lget! b li)
               (%wasm-emit-lget! b (+ li 1))
               (%wasm-emit-call! b memcpy-fidx)
               (%wasm-buf-u8! b #x0B)
               ;; reg_arg_i = hp | 7
               (%wasm-emit-gget! b *wasm-g-hp*)
               (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x84)
               (%wasm-emit-gset! b (+ *wasm-g-arg0* ai))
               (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-emit-lget! b loc-need) (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x7C)
               (%wasm-emit-gset! b *wasm-g-hp*)
               (mloop (cdr ps) (+ ai 1) (+ li 2)))
              ((eq? pt 'bytes-out)
               (%wasm-emit-lget! b (+ li 1)) (%wasm-buf-u8! b #xAD)
               (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x86)
               (%wasm-emit-gset! b (+ *wasm-g-arg0* ai))
               (mloop (cdr ps) (+ ai 1) (+ li 3)))
              (else ; i64 / u64
               (%wasm-emit-lget! b li)
               (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x86)
               (%wasm-emit-gset! b (+ *wasm-g-arg0* ai))
               (mloop (cdr ps) (+ ai 1) (+ li 1)))))))
    ;; reg_tmp0 = arg_count * 8; call target_fn()
    (%wasm-emit-i64-const! b (* arg-count 8))
    (%wasm-emit-gset! b *wasm-g-tmp0*)
    (%wasm-emit-call! b target-fidx)
    ;; Update ctx->arena_used
    (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-emit-lget! b loc-arena-base) (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x5A)
    (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-emit-lget! b loc-arena-base) (%wasm-emit-lget! b loc-arena-cap) (%wasm-buf-u8! b #x6A) (%wasm-buf-u8! b #xAD) (%wasm-buf-u8! b #x58)
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-buf-u8! b #xA7) (%wasm-emit-lget! b loc-arena-base) (%wasm-buf-u8! b #x6B)
    (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x0B)
    ;; Unmarshal return value
    (cond
      (out-info
       (let ((o-ptr (car out-info))
             (o-cap (cadr out-info))
             (o-len (caddr out-info)))
         (%wasm-emit-gget! b *wasm-g-ret*) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x83)
         (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x51)
         (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
         (%wasm-emit-gget! b *wasm-g-ret*) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #xA7)
         (%wasm-emit-lset! b loc-rbv)
         (%wasm-emit-lget! b loc-rbv) (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
         (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x88) (%wasm-buf-u8! b #xA7)
         (%wasm-emit-lset! b loc-rlen)
         (%wasm-emit-lget! b loc-rlen) (%wasm-emit-lget! b o-cap) (%wasm-buf-u8! b #x4B)
         (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
         (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -5) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
         (%wasm-emit-ret-err! b ret-ty -5)
         (%wasm-buf-u8! b #x0B)
         (%wasm-emit-lget! b loc-rlen) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x4B)
         (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
         (%wasm-emit-lget! b o-ptr)
         (%wasm-emit-lget! b loc-rbv) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
         (%wasm-emit-lget! b loc-rlen)
         (%wasm-emit-call! b memcpy-fidx)
         (%wasm-buf-u8! b #x0B)
         (%wasm-emit-lget! b o-len) (%wasm-emit-lget! b loc-rlen) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
         (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x0F)
         (%wasm-buf-u8! b #x0B)
         (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 32) (%wasm-buf-u8! b #x6A) (%wasm-emit-i32-const! b -1) (%wasm-buf-u8! b #x36) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
         (%wasm-emit-ret-err! b ret-ty -1)))
      ((eq? rt 'bool)
       (%wasm-emit-i32-const! b 0)
       (%wasm-emit-i32-const! b 1)
       (%wasm-emit-gget! b *wasm-g-ret*) (%wasm-emit-i64-const! b 47) (%wasm-buf-u8! b #x51)
       (%wasm-emit-gget! b *wasm-g-ret*) (%wasm-buf-u8! b #x50)
       (%wasm-buf-u8! b #x72)
       (%wasm-buf-u8! b #x1B))
      ((or (eq? rt 'i32) (eq? rt 'status-i32))
       (%wasm-emit-gget! b *wasm-g-ret*)
       (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x87)
       (%wasm-buf-u8! b #xA7))
      ((eq? rt 'u64)
       (%wasm-emit-gget! b *wasm-g-ret*)
       (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x88))
      (else
       (%wasm-emit-gget! b *wasm-g-ret*)
       (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x87)))
    (%wasm-wrap-func-body
     (%wasm-encode-locals-list '((5 . #x7F) (2 . #x7E)))
     (%wasm-buf->bv b))))

;;; -----------------------------------------------------------------------
;;; 4. Pre-Pass Collectors (Globals & Rodata / Static Constants)
;;; -----------------------------------------------------------------------

(define (%wasm-collect-global-vars funcs main-body)
  (let ((seen-box (cons '() '())))
    (let ((add-v! (lambda (v)
                    (let ((m (mangle-gvar-label v)))
                      (if (not (member m (car seen-box)))
                          (set-car! seen-box (cons m (car seen-box))))))))
      (let ((scan (lambda (insts)
                    (let walk ((xs insts))
                      (if (pair? xs)
                          (let ((inst (car xs)))
                            (if (pair? inst)
                                (cond
                                  ((eq? (car inst) '%block) (walk (cdddr inst)))
                                  ((eq? (car inst) '%global-ref) (add-v! (caddr inst)))
                                  ((eq? (car inst) '%global-set!) (add-v! (cadr inst)))))
                            (walk (cdr xs))))))))
        (for-each (lambda (fn)
                    (let ((b (assq 'body (cddr fn))))
                      (if b (scan (cdr b)))))
                  funcs)
        (scan main-body)
        (reverse (car seen-box))))))

(define (%wasm-pack-rodata prog-strs data-entries)
  ;; Returns (list rodata-bv data-addr-map data-relocs)
  ;; reloc entry: (list src-addr target-lbl offset)
  (let ((buf (%wasm-make-buf))
        (addr-box (cons *wasm-rodata-start* '()))
        (map-box (cons '() '()))
        (relocs-box (cons '() '())))
    (let ((align8! (lambda ()
                     (let* ((cur (car addr-box))
                            (al (%wasm-align-up cur 8))
                            (pad (- al cur)))
                       (let ploop ((i 0))
                         (if (< i pad) (begin (%wasm-buf-u8! buf 0) (ploop (+ i 1)))))
                       (set-car! addr-box al))))
          (add-map! (lambda (key addr)
                      (set-car! map-box (cons (cons key addr) (car map-box)))))
          (emit-str-bytes! (lambda (raw-str)
                             (if (and (pair? raw-str) (eq? (car raw-str) 'bytes))
                                 (begin
                                   (for-each (lambda (bt) (%wasm-buf-u8! buf bt)) (cdr raw-str))
                                   (%wasm-buf-u8! buf 0)
                                   (set-car! addr-box (+ (car addr-box) (+ (length (cdr raw-str)) 1))))
                                 (let ((n (string-length raw-str)))
                                   (let sloop ((i 0))
                                     (if (< i n)
                                         (begin
                                           (%wasm-buf-u8! buf (modulo (char->integer (string-ref raw-str i)) 256))
                                           (sloop (+ i 1)))))
                                   (%wasm-buf-u8! buf 0)
                                   (set-car! addr-box (+ (car addr-box) (+ n 1))))))))
      ;; 1. *strings*
      (for-each (lambda (entry)
                  (align8!)
                  (add-map! (c-sanitize-label (car entry)) (car addr-box))
                  (emit-str-bytes! (cdr entry)))
                (reverse (car *strings*)))
      ;; 2. prog strings clause
      (for-each (lambda (entry)
                  (let ((key (c-sanitize-label (car entry))))
                    (if (not (assoc key (car map-box)))
                        (begin
                          (align8!)
                          (add-map! key (car addr-box))
                          (emit-str-bytes! (if (pair? (cdr entry)) (cadr entry) (cdr entry)))))))
                prog-strs)
      ;; 3. *static-constants*
      (for-each (lambda (entry)
                  (align8!)
                  (let ((base (car addr-box))
                        (words (cddr entry)))
                    (add-map! (c-sanitize-label (car entry)) base)
                    (let wloop ((ws words) (idx 0))
                      (if (pair? ws)
                          (let ((w (car ws)))
                            (if (pair? w)
                                (begin
                                  (set-car! relocs-box
                                            (cons (list (+ base (* idx 8))
                                                        (c-sanitize-label (car w))
                                                        (cdr w))
                                                  (car relocs-box)))
                                  (%wasm-buf-u64-le! buf 0))
                                (%wasm-buf-u64-le! buf w))
                            (set-car! addr-box (+ (car addr-box) 8))
                            (wloop (cdr ws) (+ idx 1)))))))
                (reverse (car *static-constants*)))
      ;; 4. LIR data entries
      (for-each (lambda (de)
                  (let* ((kind (car de))
                         (lbl (cadr de))
                         (align (caddr de))
                         (cur (car addr-box))
                         (al (%wasm-align-up cur (if (> align 8) align 8)))
                         (pad (- al cur)))
                    (let ploop ((i 0))
                      (if (< i pad) (begin (%wasm-buf-u8! buf 0) (ploop (+ i 1)))))
                    (set-car! addr-box al)
                    (add-map! (c-sanitize-label lbl) al)
                    (if (eq? kind 'bss)
                        (let ((sz (if (> (cadddr de) 0) (cadddr de) 1)))
                          (let zloop ((i 0))
                            (if (< i sz) (begin (%wasm-buf-u8! buf 0) (zloop (+ i 1)))))
                          (set-car! addr-box (+ (car addr-box) sz)))
                        (let ((dr-box (cons '() '())))
                          (let ((bs (c99-flatten-data-chunks lbl (cdddr de) dr-box)))
                            (for-each (lambda (bt) (%wasm-buf-u8! buf bt)) bs)
                            (for-each (lambda (rel)
                                        (set-car! relocs-box
                                                  (cons (list (+ al (list-ref rel 1))
                                                              (c-sanitize-label (list-ref rel 2))
                                                              (list-ref rel 3))
                                                        (car relocs-box))))
                                      (reverse (car dr-box)))
                            (set-car! addr-box (+ (car addr-box) (length bs))))))))
                data-entries)
      (if (> (car addr-box) *wasm-rodata-limit*)
          (error "wasm-backend: static rodata exceeds 64 KB region (CWE-400)" (car addr-box)))
      (list (%wasm-buf->bv buf) (reverse (car map-box)) (reverse (car relocs-box))))))

;;; -----------------------------------------------------------------------
;;; 5. Full Module Builder & File Writer
;;; -----------------------------------------------------------------------

(define (%wasm-resolve-export-fn-key fn-sym funcs)
  (%c-export-resolve-fn-label fn-sym funcs))

(define (build-wasm32-module-bv-opts prog gc-mode host-mode)
  (let* ((wasm-js? (eq? host-mode 'wasm-js))
         (num-imports (if wasm-js? 4 0))
         (funcs-clause (assq '%lir-functions (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '()))
         (main-clause (assq '%lir-main (cdr prog)))
         (main-body (if main-clause (cdr (assq 'body (cdr main-clause))) '()))
         (data-clause (assq 'data (cdr prog)))
         (data-entries (if (and data-clause (pair? (cdr data-clause))) (cdr data-clause) '()))
         (str-clause (assq 'strings (cdr prog)))
         (prog-strs (if (and str-clause (pair? (cdr str-clause))) (cadr str-clause) '()))
         (fn-syms (map cadr funcs))
         (data-syms (map cadr data-entries))
         (rodata-info (%wasm-pack-rodata prog-strs data-entries))
         (rodata-bv (car rodata-info))
         (data-addr-map (cadr rodata-info))
         (data-relocs (caddr rodata-info))
         (gvars (%wasm-collect-global-vars funcs main-body))
         (gvar-idx-map (let loop ((vs gvars) (i *wasm-g-user-base*) (acc '()))
                         (if (null? vs) (reverse acc)
                             (loop (cdr vs) (+ i 1) (cons (cons (car vs) i) acc)))))
         (export-specs (c-export-specs))
         (mod-name (%c-export-sanitize-ident (c-export-module-name)))
         (lib-mode? (pair? export-specs))
         ;; Dynamic function / table registries (function index space starts after imports)
         (type-bvs-box (cons '() '()))
         (fn-type-idxs-box (cons '() '()))
         (code-bvs-box (cons '() '()))
         (fn-idx-map-box (cons '() '()))
         (fn-table-map-box (cons '() '()))
         (tbl-entries-box (cons '() '()))
         (exports-box (cons '() '()))
         (next-fidx-box (cons num-imports '()))
         (add-type!
          (lambda (params results)
            (let ((idx (length (car type-bvs-box))))
              (set-car! type-bvs-box (append (car type-bvs-box) (list (%wasm-encode-functype params results))))
              idx)))
         (reg-fn!
          (lambda (type-idx)
            (let ((idx (car next-fidx-box)))
              (set-car! next-fidx-box (+ idx 1))
              (set-car! fn-type-idxs-box (cons type-idx (car fn-type-idxs-box)))
              idx)))
         (reg-table!
          (lambda (key fidx)
            (let ((tidx (length (car tbl-entries-box))))
              (set-car! tbl-entries-box (append (car tbl-entries-box) (list fidx)))
              (if key
                  (set-car! fn-table-map-box (cons (cons key tidx) (car fn-table-map-box))))
              tidx)))
         (add-export!
          (lambda (name kind idx)
            (set-car! exports-box (cons (list name kind idx) (car exports-box))))))

    ;; 1. Fixed type table (indices 0..8; plus 9..10 for :wasm-js only)
    (add-type! '() '())                        ; 0: () -> ()
    (add-type! '() '(#x7E))                    ; 1: () -> i64
    (add-type! '(#x7F) '(#x7F))                ; 2: (i32) -> i32
    (add-type! '() '(#x7F))                    ; 3: () -> i32
    (add-type! '(#x7F #x7E) '(#x7F))           ; 4: (i32, i64) -> i32
    (add-type! '(#x7F #x7F #x7E) '(#x7F))      ; 5: (i32, i32, i64) -> i32
    (add-type! '(#x7F) '())                    ; 6: (i32) -> ()
    (add-type! '(#x7F #x7F #x7F) '())          ; 7: (i32, i32, i32) -> ()
    (add-type! '(#x7E #x7E) '(#x7E))           ; 8: (i64, i64) -> i64
    (if wasm-js?
        (begin
          (add-type! '(#x7F #x7F #x7F) '(#x7F))       ; 9: (i32, i32, i32) -> i32
          (add-type! '(#x7F #x7F #x7F #x7F) '(#x7F)))) ; 10: (i32, i32, i32, i32) -> i32

    ;; 2. Reserve internal helper functions (offset by num-imports)
    (let* ((f-host-write (if wasm-js? 0 #f))
           (f-host-read  (if wasm-js? 1 #f))
           (f-host-clock (if wasm-js? 2 #f))
           (f-host-io    (if wasm-js? 3 #f))
           (f-trap       (reg-fn! *wasm-ty-v->v*))
           (f-memcpy     (reg-fn! *wasm-ty-3i32->v*))
           (f-alloc      (reg-fn! *wasm-ty-2i64->i64*))
           (f-add-ovf    (reg-fn! *wasm-ty-2i64->i64*))
           (f-sub-ovf    (reg-fn! *wasm-ty-2i64->i64*))
           (f-mul-ovf    (reg-fn! *wasm-ty-2i64->i64*))
           (f-emit-byte  (if wasm-js? (reg-fn! *wasm-ty-i32->v*) #f))
           (f-flush      (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (f-flush-err  (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (f-write-char (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (f-write-str  (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (f-read-char  (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (f-peek-char  (if wasm-js? (reg-fn! *wasm-ty-v->v*) #f))
           (helper-fns (vector f-trap f-memcpy f-alloc f-add-ovf f-sub-ovf f-mul-ovf
                               f-host-write f-host-read f-host-clock f-host-io
                               f-emit-byte f-flush f-flush-err f-write-char f-write-str
                               f-read-char f-peek-char)))
      ;; Table slot 0 = trap
      (reg-table! #f f-trap)
      (if wasm-js?
          (begin
            (set-car! fn-idx-map-box (cons (cons "proteus_flush" f-flush) (car fn-idx-map-box)))
            (set-car! fn-idx-map-box (cons (cons "proteus_flush_stderr" f-flush-err) (car fn-idx-map-box)))
            (set-car! fn-idx-map-box (cons (cons "proteus_write_char" f-write-char) (car fn-idx-map-box)))
            (set-car! fn-idx-map-box (cons (cons "proteus_write_string" f-write-str) (car fn-idx-map-box)))
            (set-car! fn-idx-map-box (cons (cons "proteus_read_char" f-read-char) (car fn-idx-map-box)))
            (set-car! fn-idx-map-box (cons (cons "proteus_peek_char" f-peek-char) (car fn-idx-map-box)))))

      ;; 3. Pre-register all LIR functions
      (for-each (lambda (fn)
                  (let ((key (c-sanitize-label (cadr fn)))
                        (fidx (reg-fn! *wasm-ty-v->v*)))
                    (set-car! fn-idx-map-box (cons (cons key fidx) (car fn-idx-map-box)))
                    (reg-table! key fidx)))
                funcs)

      ;; 4. Pre-register missing stdlib numeric fallback stubs
      (let ((missing-std-box (cons '() '())))
        (for-each (lambda (sname)
                    (if (not (assoc sname (car fn-idx-map-box)))
                        (let ((fidx (reg-fn! *wasm-ty-v->v*)))
                          (set-car! fn-idx-map-box (cons (cons sname fidx) (car fn-idx-map-box)))
                          (reg-table! sname fidx)
                          (set-car! missing-std-box (cons sname (car missing-std-box))))))
                  *wasm-stdlib-num-fns*)

        ;; 5. Pre-register slow-path trampolines
        (let* ((f-slow-neg (reg-fn! *wasm-ty-v->v*))
               (slow-pairs (let loop ((ns *wasm-stdlib-num-fns*) (acc '()))
                             (if (null? ns)
                                 (reverse acc)
                                 (let* ((nm (car ns))
                                        (n8 (string-append "__proteus_slow_" nm "_a8"))
                                        (n16 (string-append "__proteus_slow_" nm "_a16"))
                                        (i8 (reg-fn! *wasm-ty-v->v*))
                                        (i16 (reg-fn! *wasm-ty-v->v*)))
                                   (set-car! fn-idx-map-box (cons (cons n8 i8) (car fn-idx-map-box)))
                                   (set-car! fn-idx-map-box (cons (cons n16 i16) (car fn-idx-map-box)))
                                   (reg-table! n8 i8)
                                   (reg-table! n16 i16)
                                   (loop (cdr ns) (cons (list nm i8 i16) acc)))))))
          (set-car! fn-idx-map-box (cons (cons "__proteus_slow_neg" f-slow-neg) (car fn-idx-map-box)))
          (reg-table! "__proteus_slow_neg" f-slow-neg)

          ;; 6. Reserve scheme_entry
          (let ((f-entry (reg-fn! *wasm-ty-v->i64*)))

            ;; Build helper code bodies (in exact registration order)
            (set-car! code-bvs-box (cons (%wasm-build-trap-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-memcpy-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-alloc-bump-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-add-ovf-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-sub-ovf-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-mul-ovf-body) (car code-bvs-box)))
            (if wasm-js?
                (begin
                  (set-car! code-bvs-box (cons (%wasm-build-emit-byte-body f-flush) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-flush-body f-host-write 1 *wasm-io-out-buf* *wasm-io-out-len*) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-flush-body f-host-write 2 *wasm-io-err-buf* *wasm-io-err-len*) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-write-char-body f-emit-byte) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-write-string-body f-emit-byte) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-read-char-body f-host-read) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-peek-char-body f-host-read) (car code-bvs-box)))))

            ;; Emit LIR function bodies
            (for-each
             (lambda (fn)
               (let* ((raw-body (cdr (assq 'body (cddr fn))))
                      (flat (%wasm-flatten-insts raw-body))
                      (part (%wasm-partition-blocks flat))
                      (blocks (car part))
                      (l2i (cadr part))
                      (l2p (caddr part))
                      (ctx (%wasm-make-ctx (car fn-idx-map-box) (car fn-table-map-box)
                                           gvar-idx-map data-addr-map helper-fns
                                           l2i l2p 'void fn-syms data-syms host-mode))
                      (fb (%wasm-make-buf)))
                 (%wasm-emit-stackified-body! fb ctx blocks 'void)
                 (set-car! code-bvs-box
                           (cons (%wasm-wrap-func-body *wasm-std-locals-bv* (%wasm-buf->bv fb))
                                 (car code-bvs-box)))))
             funcs)

            ;; Emit missing stdlib numeric stub bodies
            (for-each (lambda (_sname)
                        (set-car! code-bvs-box (cons (%wasm-build-trap-body) (car code-bvs-box))))
                      (reverse (car missing-std-box)))

            ;; Emit slow-path trampoline bodies
            (let ((neg-target (cdr (assoc "proteus_fn_num_" (car fn-idx-map-box)))))
              (set-car! code-bvs-box (cons (%wasm-build-slow-neg-body neg-target) (car code-bvs-box))))
            (for-each (lambda (sp)
                        (let ((tf (cdr (assoc (car sp) (car fn-idx-map-box)))))
                          (set-car! code-bvs-box (cons (%wasm-build-slow-bin-body tf 8) (car code-bvs-box)))
                          (set-car! code-bvs-box (cons (%wasm-build-slow-bin-body tf 16) (car code-bvs-box)))))
                      slow-pairs)

            ;; Emit scheme_entry body
            (let* ((flat (%wasm-flatten-insts main-body))
                   (part (%wasm-partition-blocks flat))
                   (blocks (car part))
                   (l2i (cadr part))
                   (l2p (caddr part))
                   (ctx (%wasm-make-ctx (car fn-idx-map-box) (car fn-table-map-box)
                                        gvar-idx-map data-addr-map helper-fns
                                        l2i l2p 'i64-ret fn-syms data-syms host-mode))
                   (mb (%wasm-make-buf)))
              (%wasm-emit-i64-const! mb *wasm-scheme-heap-base*)
              (%wasm-emit-gset! mb *wasm-g-hp*)
              (%wasm-emit-i64-const! mb *wasm-scheme-heap-limit*)
              (%wasm-emit-gset! mb *wasm-g-hlim*)
              (%wasm-emit-i64-const! mb *wasm-stack-top*)
              (%wasm-emit-gset! mb *wasm-g-sp*)
              ;; Patch static/data relocations
              (for-each (lambda (rel)
                          (let* ((src-addr (list-ref rel 0))
                                 (tkey (list-ref rel 1))
                                 (off (list-ref rel 2))
                                 (taddr (or (let ((d (assoc tkey data-addr-map))) (if d (cdr d) #f))
                                            (let ((t (assoc tkey (car fn-table-map-box)))) (if t (cdr t) #f))
                                            0)))
                            (%wasm-emit-i32-const! mb src-addr)
                            (%wasm-emit-i64-const! mb (+ taddr off))
                            (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00)))
                        data-relocs)
              (%wasm-emit-stackified-body! mb ctx blocks 'i64-ret)
              (set-car! code-bvs-box
                        (cons (%wasm-wrap-func-body *wasm-std-locals-bv* (%wasm-buf->bv mb))
                              (car code-bvs-box))))

            ;; 7. Exports: Memory + Mode A (C ABI) or Mode B (Standalone)
            (add-export! "memory" #x02 0)
            (if lib-mode?
                (let* ((f-wa   (reg-fn! *wasm-ty-i32->i32*))
                       (f-wr   (reg-fn! *wasm-ty-v->v*))
                       (f-csz  (reg-fn! *wasm-ty-v->i32*))
                       (f-ccr  (reg-fn! *wasm-ty-i32i64->i32*))
                       (f-cis  (reg-fn! *wasm-ty-i32i32i64->i32*))
                       (f-crst (reg-fn! *wasm-ty-i32->v*))
                       (f-cdst (reg-fn! *wasm-ty-i32->v*))
                       (f-cerr (reg-fn! *wasm-ty-i32->i32*)))
                  (set-car! code-bvs-box (cons (%wasm-build-wasm-alloc-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-wasm-reset-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-sizeof-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-create-body f-wa) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-init-static-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-reset-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-destroy-body) (car code-bvs-box)))
                  (set-car! code-bvs-box (cons (%wasm-build-ctx-last-error-body) (car code-bvs-box)))
                  (add-export! (string-append mod-name "_wasm_alloc") #x00 f-wa)
                  (add-export! (string-append mod-name "_wasm_reset") #x00 f-wr)
                  (add-export! (string-append mod-name "_ctx_sizeof") #x00 f-csz)
                  (add-export! (string-append mod-name "_ctx_create") #x00 f-ccr)
                  (add-export! (string-append mod-name "_ctx_init_static") #x00 f-cis)
                  (add-export! (string-append mod-name "_ctx_reset") #x00 f-crst)
                  (add-export! (string-append mod-name "_ctx_destroy") #x00 f-cdst)
                  (add-export! (string-append mod-name "_ctx_last_error") #x00 f-cerr)
                  (for-each
                   (lambda (sp)
                     (let* ((fn-sym (car sp))
                            (params (cadr sp))
                            (rt (caddr sp))
                            (ty-idx (add-type! (%wasm-export-param-types params)
                                               (list (%wasm-export-ret-type rt))))
                            (w-fidx (reg-fn! ty-idx))
                            (t-key (%wasm-resolve-export-fn-key fn-sym funcs))
                            (t-hit (assoc t-key (car fn-idx-map-box)))
                            (t-fidx (if t-hit (cdr t-hit) f-trap))
                            (exp-name (string-append mod-name "_" (%c-export-sanitize-ident fn-sym))))
                       (set-car! code-bvs-box
                                 (cons (%wasm-build-export-wrapper-body sp t-fidx f-memcpy)
                                       (car code-bvs-box)))
                       (add-export! exp-name #x00 w-fidx)))
                   export-specs))
                ;; Mode B: Standalone
                (let ((f-pmain (reg-fn! *wasm-ty-v->i64*))
                      (pb (%wasm-make-buf)))
                  (%wasm-emit-call! pb f-entry)
                  (%wasm-emit-lset! pb 0)
                  (if wasm-js?
                      (%wasm-emit-call! pb f-flush))
                  (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 3) (%wasm-buf-u8! pb #x83) (%wasm-buf-u8! pb #x50)
                  (%wasm-buf-u8! pb #x04) (%wasm-buf-u8! pb #x7E) ; if (result i64)
                  (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 2) (%wasm-buf-u8! pb #x87)
                  (%wasm-buf-u8! pb #x05)
                  (%wasm-emit-lget! pb 0)
                  (%wasm-buf-u8! pb #x0B)
                  (set-car! code-bvs-box
                            (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv pb))
                                  (car code-bvs-box)))
                  (add-export! "scheme_entry" #x00 f-entry)
                  (add-export! "proteus_main" #x00 f-pmain)))

            ;; 8. Build all Wasm sections in canonical spec order (Import section only for :wasm-js)
            (let* ((type-sec (%wasm-wrap-section 1 (%wasm-encode-vec (car type-bvs-box))))
                   (imp-secs (if wasm-js?
                                 (list (%wasm-wrap-section
                                        2 (%wasm-encode-vec
                                           (list (%wasm-encode-func-import "env" "proteus_host_write" *wasm-ty-3i32->i32*)
                                                 (%wasm-encode-func-import "env" "proteus_host_read" *wasm-ty-3i32->i32*)
                                                 (%wasm-encode-func-import "env" "proteus_host_clock_ns" *wasm-ty-v->i64*)
                                                 (%wasm-encode-func-import "env" "proteus_host_io" *wasm-ty-4i32->i32*)))))
                                 '()))
                   (func-sec (%wasm-wrap-section
                              3 (%wasm-encode-vec
                                 (map %wasm-encode-uleb128 (reverse (car fn-type-idxs-box))))))
                   (tbl-len (length (car tbl-entries-box)))
                   (tbl-sec (%wasm-wrap-section
                             4 (%wasm-bv-concat-list
                                (list (%wasm-bytes->bv '(#x01 #x70 #x00))
                                      (%wasm-encode-uleb128 tbl-len)))))
                   (mem-sec (%wasm-wrap-section
                             5 (%wasm-bv-concat-list
                                (list (%wasm-bytes->bv '(#x01 #x00))
                                      (%wasm-encode-uleb128 *wasm-initial-pages*)))))
                   (mk-g (lambda (vt init-bytes)
                           (%wasm-bv-concat-list
                            (list (%wasm-bytes->bv (list vt #x01))
                                  init-bytes
                                  (%wasm-bytes->bv '(#x0B))))))
                   (init-i64-0 (%wasm-bv-concat-list (list (%wasm-bytes->bv '(#x42)) (%wasm-encode-sleb128-i64 0))))
                   (init-i64-1 (%wasm-bv-concat-list (list (%wasm-bytes->bv '(#x42)) (%wasm-encode-sleb128-i64 1))))
                   (init-sp    (%wasm-bv-concat-list (list (%wasm-bytes->bv '(#x42)) (%wasm-encode-sleb128-i64 *wasm-stack-top*))))
                   (init-i32-0 (%wasm-bytes->bv '(#x41 #x00)))
                   (init-f64-0 (%wasm-bytes->bv '(#x44 #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00)))
                   (fixed-globals
                    (append
                     (let gloop ((i 0) (acc '())) ; 0..14 i64 = 0
                       (if (= i 15) (reverse acc)
                           (gloop (+ i 1) (cons (mk-g #x7E init-i64-0) acc))))
                     (append
                      (list (mk-g #x7E init-sp)     ; 15: %sp
                            (mk-g #x7E init-i64-0)  ; 16: cmp_s1
                            (mk-g #x7E init-i64-0)  ; 17: cmp_s2
                            (mk-g #x7F init-i32-0)  ; 18: cmp_pf
                            (mk-g #x7F init-i32-0)  ; 19: wasm_heap_used
                            (mk-g #x7E init-i64-1)) ; 20: values_count
                      (append
                       (let floop ((i 0) (acc '())) ; 21..36 f64 = 0.0
                         (if (= i 16) (reverse acc)
                             (floop (+ i 1) (cons (mk-g #x7C init-f64-0) acc))))
                       (map (lambda (_gv) (mk-g #x7E init-i64-0)) gvars)))))
                   (glob-sec (%wasm-wrap-section 6 (%wasm-encode-vec fixed-globals)))
                   (exp-sec (%wasm-wrap-section
                             7 (%wasm-encode-vec
                                (map (lambda (e)
                                       (%wasm-bv-concat-list
                                        (list (%wasm-encode-name (car e))
                                              (%wasm-bytes->bv (list (cadr e)))
                                              (%wasm-encode-uleb128 (caddr e)))))
                                     (reverse (car exports-box))))))
                   (elem-sec (%wasm-wrap-section
                              9 (%wasm-bv-concat-list
                                 (list (%wasm-bytes->bv '(#x01 #x00 #x41 #x00 #x0B))
                                       (%wasm-encode-vec
                                        (map %wasm-encode-uleb128 (car tbl-entries-box)))))))
                   (code-sec (%wasm-wrap-section
                              10 (%wasm-encode-vec (reverse (car code-bvs-box)))))
                   (data-secs (if (> (bytevector-length rodata-bv) 0)
                                  (list (%wasm-wrap-section
                                         11 (%wasm-bv-concat-list
                                             (list (%wasm-bytes->bv '(#x01 #x00 #x41))
                                                   (%wasm-encode-sleb128-i32 *wasm-rodata-start*)
                                                   (%wasm-bytes->bv '(#x0B))
                                                   (%wasm-encode-uleb128 (bytevector-length rodata-bv))
                                                   rodata-bv))))
                                  '())))
              (%wasm-bv-concat-list
               (append
                (cons (%wasm-bytes->bv '(#x00 #x61 #x73 #x6D #x01 #x00 #x00 #x00))
                      (cons type-sec imp-secs))
                (append
                 (list func-sec tbl-sec mem-sec glob-sec exp-sec elem-sec code-sec)
                 data-secs))))))))))

(define (build-wasm32-module-bv prog gc-mode)
  (build-wasm32-module-bv-opts prog gc-mode 'standalone))

(define (emit-wasm32-file-opts! prog gc-mode host-mode out-path)
  (let ((bv (build-wasm32-module-bv-opts prog gc-mode host-mode)))
    (elf64-write-binary-file! out-path bv)
    bv))

(define (emit-wasm32-file! prog gc-mode out-path)
  (emit-wasm32-file-opts! prog gc-mode 'standalone out-path))
