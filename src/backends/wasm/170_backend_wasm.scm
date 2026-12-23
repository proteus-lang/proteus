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
  (%wasm-encode-locals-list '((2 . #x7F) (3 . #x7E) (1 . #x7C)))) ; pc, p0 (i32), t0, t1, entry_sp (i64), ft0 (f64)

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

(define (%wasm-build-alloc-bump-body gc-collect-fidx)
  ;; (bytes: i64 [0], tag: i64 [1]) -> i64
  ;; local ptr: i64 [2], aligned: i64 [3], next: i64 [4]
  (let ((b (%wasm-make-buf)))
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
    (%wasm-emit-gget! b *wasm-g-hp*)
    (%wasm-emit-lset! b 2)
    (%wasm-emit-lget! b 2)
    (%wasm-emit-lget! b 3)
    (%wasm-buf-u8! b #x7C)
    (%wasm-emit-lset! b 4)
    (if gc-collect-fidx
        (begin
          (%wasm-emit-lget! b 4)
          (%wasm-emit-lget! b 2)
          (%wasm-buf-u8! b #x54) ; next < ptr
          (%wasm-emit-lget! b 4)
          (%wasm-emit-gget! b *wasm-g-gc-limit*)
          (%wasm-buf-u8! b #x56) ; next > gc_limit
          (%wasm-buf-u8! b #x72)
          (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
          (%wasm-emit-i32-const! b *wasm-rt-gc-need*)
          (%wasm-emit-lget! b 3)
          (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
          (%wasm-emit-i64-const! b 4096)
          (%wasm-emit-call! b gc-collect-fidx)
          (%wasm-emit-i32-const! b *wasm-rt-gc-need*)
          (%wasm-emit-i64-const! b 0)
          (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
          (%wasm-emit-gget! b *wasm-g-hp*)
          (%wasm-emit-lset! b 2)
          (%wasm-emit-lget! b 2)
          (%wasm-emit-lget! b 3)
          (%wasm-buf-u8! b #x7C)
          (%wasm-emit-lset! b 4)
          (%wasm-buf-u8! b #x0B)))
    ;; Guard wraparound or hard space exhaustion
    (%wasm-emit-lget! b 4)
    (%wasm-emit-lget! b 2)
    (%wasm-buf-u8! b #x54) ; next < ptr
    (%wasm-emit-lget! b 4)
    (if gc-collect-fidx
        (begin
          (%wasm-emit-gget! b *wasm-g-from-space*)
          (%wasm-emit-gget! b *wasm-g-semi-size*)
          (%wasm-buf-u8! b #x7C))
        (%wasm-emit-gget! b *wasm-g-hlim*))
    (%wasm-buf-u8! b #x56) ; next > hard_limit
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
    (%wasm-emit-i64-const! b *wasm-val-true*) ; #t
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
    (%wasm-emit-i64-const! b *wasm-val-true*) ; #t
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-write-string-body emit-byte-fidx)
  ;; () -> ()  reads tagged string from %arg0 (tag 3), writes NUL-terminated bytes
  ;; local 0: ptr (i32), local 1: ch (i32)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-arg0*)
    (%wasm-emit-i64-const! b *wasm-tag-string*)
    (%wasm-buf-u8! b #x7D) ; i64.sub
    (%wasm-buf-u8! b #xA7) ; i32.wrap_i64
    (%wasm-emit-lset! b 0)
    (%wasm-emit-lget! b 0)
    (%wasm-buf-u8! b #x45) ; i32.eqz
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b *wasm-val-true*)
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
    (%wasm-emit-i64-const! b *wasm-val-true*) ; #t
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
    (%wasm-emit-i64-const! b *wasm-tag-char*)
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
    (%wasm-emit-i64-const! b *wasm-val-eof*) ; EOF
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-buf-u8! b #x05)
    (%wasm-emit-i32-const! b *wasm-io-read-byte*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #xAD) ; i64.extend_i32_u
    (%wasm-emit-i64-const! b 8)
    (%wasm-buf-u8! b #x86)
    (%wasm-emit-i64-const! b *wasm-tag-char*)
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
    (%wasm-emit-i64-const! b *wasm-val-eof*) ; EOF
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
    (%wasm-emit-i64-const! b *wasm-tag-char*)
    (%wasm-buf-u8! b #x84)
    (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-syscall-body host-write-fidx host-read-fidx host-clock-fidx flush-fidx gc-enabled?)
  ;; (nr: i64 [0], a0: i64 [1], a1: i64 [2], a2: i64 [3]) -> i64
  ;; locals: 4=mem_bytes(i64), 5=ns(i64), 6=p(i32), 7=ch(i32), 8=prev(i32), 9=cnt(i32)
  (let* ((b (%wasm-make-buf))
         (emit-range-fail!
         (lambda (ptr-loc len-expr-fn)
           ;; Returns -14 (-EFAULT) if ptr < 0 || len < 0 || ptr + len > mem_bytes
           (%wasm-emit-lget! b ptr-loc) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x53) ; ptr < 0
           (len-expr-fn) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x53) ; len < 0
           (%wasm-buf-u8! b #x72)
           (%wasm-emit-lget! b ptr-loc) (len-expr-fn) (%wasm-buf-u8! b #x7C) ; ptr + len
           (%wasm-emit-lget! b ptr-loc) (%wasm-buf-u8! b #x54) ; overflow
           (%wasm-buf-u8! b #x72)
           (%wasm-emit-lget! b ptr-loc) (len-expr-fn) (%wasm-buf-u8! b #x7C)
           (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x56) ; > mem_bytes
           (%wasm-buf-u8! b #x72)
           (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
           (%wasm-emit-i64-const! b -14) (%wasm-buf-u8! b #x0F)
           (%wasm-buf-u8! b #x0B)))
        (emit-path-check-fail!
         (lambda (ptr-loc)
           ;; Rejects NULL, OOB, backslash, non-NUL-terminated (>4096), or ".." segment (CWE-22)
           (%wasm-emit-lget! b ptr-loc) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x57) ; <= 0
           (%wasm-emit-lget! b ptr-loc) (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x5A) ; >= mem_bytes
           (%wasm-buf-u8! b #x72)
           (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
           (%wasm-emit-i64-const! b -13) (%wasm-buf-u8! b #x0F)
           (%wasm-buf-u8! b #x0B)
           (%wasm-emit-lget! b ptr-loc) (%wasm-buf-u8! b #xA7) (%wasm-emit-lset! b 6)
           (%wasm-emit-i32-const! b 0) (%wasm-emit-lset! b 8) ; prev = 0
           (%wasm-emit-i32-const! b 0) (%wasm-emit-lset! b 9) ; cnt = 0
           (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40) ; block ok
           (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40) ; loop L
           (%wasm-emit-lget! b 9) (%wasm-emit-i32-const! b 4096) (%wasm-buf-u8! b #x4E) ; cnt >= 4096
           (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #xAD) (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x5A) ; p >= mem_bytes
           (%wasm-buf-u8! b #x72)
           (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
           (%wasm-emit-i64-const! b -13) (%wasm-buf-u8! b #x0F)
           (%wasm-buf-u8! b #x0B)
           (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
           (%wasm-emit-lset! b 7)
           (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x45) ; NUL
           (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1) ; br_if ok
           (%wasm-emit-lget! b 7) (%wasm-emit-i32-const! b 92) (%wasm-buf-u8! b #x46) ; '\\'
           (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
           (%wasm-emit-i64-const! b -13) (%wasm-buf-u8! b #x0F)
           (%wasm-buf-u8! b #x0B)
           (%wasm-emit-lget! b 8) (%wasm-emit-i32-const! b 46) (%wasm-buf-u8! b #x46) ; prev == '.'
           (%wasm-emit-lget! b 7) (%wasm-emit-i32-const! b 46) (%wasm-buf-u8! b #x46) ; ch == '.'
           (%wasm-buf-u8! b #x71)
           (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
           (%wasm-emit-i64-const! b -13) (%wasm-buf-u8! b #x0F)
           (%wasm-buf-u8! b #x0B)
           (%wasm-emit-lget! b 7) (%wasm-emit-lset! b 8)
           (%wasm-emit-lget! b 6) (%wasm-emit-i32-const! b 1) (%wasm-buf-u8! b #x6A) (%wasm-emit-lset! b 6)
           (%wasm-emit-lget! b 9) (%wasm-emit-i32-const! b 1) (%wasm-buf-u8! b #x6A) (%wasm-emit-lset! b 9)
           (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
           (%wasm-buf-u8! b #x0B)
           (%wasm-buf-u8! b #x0B)))
        (emit-vfs-probe-ret!
         (lambda (ptr-loc ret-val)
           ;; Matches optional leading "/" or "./" followed by exact "proteus/vfs-probe.txt\0"
           (let ((probe '(112 114 111 116 101 117 115 47 118 102 115 45 112 114 111 98 101 46 116 120 116 0)))
             (%wasm-emit-lget! b ptr-loc) (%wasm-buf-u8! b #xA7) (%wasm-emit-lset! b 6)
             ;; Strip leading '/' or './'
             (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
             (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
             (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #xAD) (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x5A)
             (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
             (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
             (%wasm-emit-i32-const! b 47) (%wasm-buf-u8! b #x46) ; '/'
             (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
             (%wasm-emit-lget! b 6) (%wasm-emit-i32-const! b 1) (%wasm-buf-u8! b #x6A) (%wasm-emit-lset! b 6)
             (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 1)
             (%wasm-buf-u8! b #x0B)
             (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #xAD) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x7C)
             (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x58)
             (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
             (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
             (%wasm-emit-i32-const! b 46) (%wasm-buf-u8! b #x46) ; '.'
             (%wasm-emit-lget! b 6) (%wasm-emit-i32-const! b 1) (%wasm-buf-u8! b #x6A)
             (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
             (%wasm-emit-i32-const! b 47) (%wasm-buf-u8! b #x46) ; '/'
             (%wasm-buf-u8! b #x71)
             (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
             (%wasm-emit-lget! b 6) (%wasm-emit-i32-const! b 2) (%wasm-buf-u8! b #x6A) (%wasm-emit-lset! b 6)
             (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 2)
             (%wasm-buf-u8! b #x0B)
             (%wasm-buf-u8! b #x0B)
             (%wasm-buf-u8! b #x0B)
             (%wasm-buf-u8! b #x0B)
             ;; Check p + 22 <= mem_bytes
             (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #xAD) (%wasm-emit-i64-const! b 22) (%wasm-buf-u8! b #x7C)
             (%wasm-emit-lget! b 4) (%wasm-buf-u8! b #x58)
             (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
             (%wasm-emit-i32-const! b 1) (%wasm-emit-lset! b 9) ; match = 1
             (let ploop ((bs probe) (idx 0))
               (if (pair? bs)
                   (begin
                     (%wasm-emit-lget! b 6) (%wasm-emit-i32-const! b idx) (%wasm-buf-u8! b #x6A)
                     (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
                     (%wasm-emit-i32-const! b (car bs)) (%wasm-buf-u8! b #x46)
                     (%wasm-emit-lget! b 9) (%wasm-buf-u8! b #x71)
                     (%wasm-emit-lset! b 9)
                     (ploop (cdr bs) (+ idx 1)))))
             (%wasm-emit-lget! b 9)
             (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
             (%wasm-emit-i64-const! b ret-val) (%wasm-buf-u8! b #x0F)
             (%wasm-buf-u8! b #x0B)
             (%wasm-buf-u8! b #x0B)))))
    ;; mem_bytes = i64.extend_i32_u(memory.size) * 65536
    (%wasm-buf-u8! b #x3F) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #xAD)
    (%wasm-emit-i64-const! b 65536)
    (%wasm-buf-u8! b #x7E)
    (%wasm-emit-lset! b 4)
    ;; nr == 0: read(fd=a0, buf=a1, len=a2)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (emit-range-fail! 2 (lambda () (%wasm-emit-lget! b 3)))
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x50)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x0F) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-io-has-peek*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i32-const! b *wasm-io-has-peek*) (%wasm-emit-i32-const! b 0)
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-i32-const! b *wasm-io-peek-byte*)
    (%wasm-buf-u8! b #x2D) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x3A) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b 0)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-call! b host-read-fidx)
    (%wasm-buf-u8! b #xAC) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b -9) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 1: write(fd=a0, buf=a1, len=a2)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (emit-range-fail! 2 (lambda () (%wasm-emit-lget! b 3)))
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x51)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-call! b flush-fidx)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-call! b host-write-fidx)
    (%wasm-buf-u8! b #xAC) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b -9) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 2: open(path=a0, flags=a1) -> -EROFS on write/create, CWE-22 check, else -ENOENT
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 67) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-emit-i64-const! b -30) (%wasm-buf-u8! b #x0F) (%wasm-buf-u8! b #x0B)
    (emit-path-check-fail! 1)
    (emit-vfs-probe-ret! 1 100)
    (%wasm-emit-i64-const! b -2) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 3: close -> 0
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 3) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 8: lseek -> -ESPIPE (-29)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b -29) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 21: access(path=a0, mode=a1) -> -EROFS on W_OK(2), CWE-22 check, else -ENOENT
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 21) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-emit-i64-const! b -30) (%wasm-buf-u8! b #x0F) (%wasm-buf-u8! b #x0B)
    (emit-path-check-fail! 1)
    (emit-vfs-probe-ret! 1 0)
    (%wasm-emit-i64-const! b -2) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 60 || nr == 231: exit / exit_group
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 60) (%wasm-buf-u8! b #x51)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 231) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-call! b flush-fidx)
    (if gc-enabled?
        (begin
          (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
          (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
          (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x0F))
        (%wasm-buf-u8! b #x00))
    (%wasm-buf-u8! b #x0B)
    ;; nr == 228: clock_gettime(clk=a0, tp=a1)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 228) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (emit-range-fail! 2 (lambda () (%wasm-emit-i64-const! b 16)))
    (%wasm-emit-call! b host-clock-fidx)
    (%wasm-emit-lset! b 5)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 1000000000) (%wasm-buf-u8! b #x80)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 2) (%wasm-buf-u8! b #xA7) (%wasm-emit-i32-const! b 8) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 1000000000) (%wasm-buf-u8! b #x82)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; nr == 257: openat(dirfd=a0, path=a1, flags=a2)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 257) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 67) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-emit-i64-const! b -30) (%wasm-buf-u8! b #x0F) (%wasm-buf-u8! b #x0B)
    (emit-path-check-fail! 2)
    (emit-vfs-probe-ret! 2 100)
    (%wasm-emit-i64-const! b -2) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    ;; Unsupported syscall: -ENOSYS (-38) under GC runtime, unreachable trap in bare wasm-js
    (if gc-enabled?
        (%wasm-emit-i64-const! b -38)
        (begin
          (%wasm-buf-u8! b #x00)
          (%wasm-emit-i64-const! b -38)))
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((2 . #x7E) (4 . #x7F))) (%wasm-buf->bv b))))

;; -----------------------------------------------------------------------
;; 2b. Native Wasm32 Semi-Space Copying GC Helpers (Issue #1196)
;; -----------------------------------------------------------------------

(define (%wasm-build-grow-pages-body)
  ;; (pages: i32 [0]) -> i32 (byte address of newly grown region)
  ;; locals: 1=cur(i32), 2=old(i32)
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-lget! b 0) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x48) ; pages < 0
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x3F) (%wasm-buf-u8! b #x00) (%wasm-emit-lset! b 1)
    (%wasm-emit-lget! b 1) (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-i32-const! b *wasm-max-heap-pages*) (%wasm-buf-u8! b #x4B) ; cur + pages > 2048 (u32)
    (%wasm-emit-lget! b 1) (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x6A)
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x49) ; overflow
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-emit-lset! b 2)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 0) (%wasm-buf-u8! b #x48) ; old < 0 (-1)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 2) (%wasm-emit-i32-const! b 65536) (%wasm-buf-u8! b #x6C)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((2 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-gc-init-body grow-fidx)
  ;; Allocates initial 4 MiB * 2 semi-spaces via memory.grow (128 pages)
  (let ((b (%wasm-make-buf))
        (semi-pages (quotient *wasm-gc-semi-init-bytes* 65536)))
    (%wasm-emit-i32-const! b (* semi-pages 2))
    (%wasm-emit-call! b grow-fidx)
    (%wasm-buf-u8! b #xAD) ; i64.extend_i32_u
    (%wasm-emit-gset! b *wasm-g-from-space*)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-emit-i64-const! b *wasm-gc-semi-init-bytes*)
    (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gset! b *wasm-g-to-space*)
    (%wasm-emit-i64-const! b *wasm-gc-semi-init-bytes*)
    (%wasm-emit-gset! b *wasm-g-semi-size*)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-emit-gset! b *wasm-g-hp*)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-emit-i64-const! b (- *wasm-gc-semi-init-bytes* *wasm-gc-headroom-bytes*))
    (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gset! b *wasm-g-gc-limit*)
    (%wasm-emit-i32-const! b *wasm-rt-gc-state*)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i32-const! b (+ *wasm-rt-gc-state* 8))
    (%wasm-emit-gget! b *wasm-g-to-space*)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv b))))

(define (%wasm-build-copy-if-heap-body memcpy-fidx)
  ;; (val: i64 [0]) -> i64
  ;; locals (i64): 1=tag, 2=untagged, 3=hdr, 4=ftag, 5=faddr, 6=typ, 7=tbytes, 8=dest, 9=fwd
  (let* ((b (%wasm-make-buf))
         (emit-ret-val! (lambda () (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x0F))))
    ;; tag = val & 7; if tag not in {1,3,5,7} return val
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 1)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x83) (%wasm-buf-u8! b #x50)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (emit-ret-val!) (%wasm-buf-u8! b #x0B)
    ;; untagged = val & ~7
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b -8) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 2)
    ;; Guard from_space == 0 || untagged < from_space + 8 || untagged >= hp || ((untagged - 8) & 7) != 0
    (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-buf-u8! b #x50)
    (%wasm-emit-lget! b 2) (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C) (%wasm-buf-u8! b #x54)
    (%wasm-buf-u8! b #x72)
    (%wasm-emit-lget! b 2) (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x72)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (emit-ret-val!) (%wasm-buf-u8! b #x0B)
    ;; hdr = *(i64*)(untagged - 8)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #xA7)
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00) (%wasm-emit-lset! b 3)
    ;; Forwarding check
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 4)
    (%wasm-emit-lget! b 4) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b -8) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 5)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x59)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7D) (%wasm-emit-lset! b 5)
    (%wasm-emit-lget! b 5) (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-buf-u8! b #x5A)
    (%wasm-emit-lget! b 5) (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-buf-u8! b #x54)
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x84)
    (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    ;; Validate header: (hdr & 3) == 0
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 3) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (emit-ret-val!) (%wasm-buf-u8! b #x0B)
    ;; typ = (hdr >> 2) & 0xFF
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 255) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 6)
    ;; Valid if (1 <= typ <= 7) || (typ == 0 && ((hdr >> 10) & 0xFF) >= 1)
    (%wasm-emit-lget! b 6) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x5A)
    (%wasm-emit-lget! b 6) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x58)
    (%wasm-buf-u8! b #x71)
    (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #x50)
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 10) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 255) (%wasm-buf-u8! b #x83)
    (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x71)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (emit-ret-val!) (%wasm-buf-u8! b #x0B)
    ;; tbytes = (hdr >> 18) + 8
    (%wasm-emit-lget! b 3) (%wasm-emit-i64-const! b 18) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 7)
    ;; Bounds check tbytes in [16, 100000000], aligned to 8, and (untagged - 8 + tbytes) <= hp
    (%wasm-emit-lget! b 7) (%wasm-emit-i64-const! b 16) (%wasm-buf-u8! b #x54)
    (%wasm-emit-lget! b 7) (%wasm-emit-i64-const! b 100000000) (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x72)
    (%wasm-emit-lget! b 7) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x83) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x52)
    (%wasm-buf-u8! b #x72)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (emit-ret-val!) (%wasm-buf-u8! b #x0B)
    ;; dest = to_free; guard dest + tbytes <= to_space + semi_size
    (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-emit-lset! b 8)
    (%wasm-emit-lget! b 8) (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-buf-u8! b #x7C)
    (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
    ;; memcpy(dest, untagged - 8, tbytes)
    (%wasm-emit-lget! b 8) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-call! b memcpy-fidx)
    ;; fwd = (dest + 8) | tag; store fwd at *(untagged - 8); to_free += tbytes
    (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #x84) (%wasm-emit-lset! b 9)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7D) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-lget! b 9) (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lget! b 8) (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gset! b *wasm-g-to-free*)
    (%wasm-emit-lget! b 9)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((9 . #x7E))) (%wasm-buf->bv b))))

(define (%wasm-build-gc-collect-body copy-fidx grow-fidx num-gvars)
  ;; (active_si: i64 [0]) -> ()
  ;; locals (i64): 1=scan, 2=sp_cur, 3=sp_end, 4=hdr, 5=typ, 6=tbytes, 7=fcount,
  ;;               8=fi, 9=fields, 10=live, 11=new_semi, 12=new_from, 13=new_to, 14=tmp
  ;; local  (i32): 15=grew
  (let* ((b (%wasm-make-buf))
         (copy-g! (lambda (gidx)
                   (%wasm-emit-gget! b gidx)
                   (%wasm-emit-call! b copy-fidx)
                   (%wasm-emit-gset! b gidx)))
        (copy-mem! (lambda (addr-fn)
                     (addr-fn) (%wasm-buf-u8! b #xA7)
                     (addr-fn) (%wasm-buf-u8! b #xA7)
                     (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
                     (%wasm-emit-call! b copy-fidx)
                     (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00))))
    (%wasm-emit-i32-const! b 0) (%wasm-emit-lset! b 15)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40) ; block done
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40) ; loop gc_pass
    ;; Guard initialized
    (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-buf-u8! b #x50)
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-buf-u8! b #x50) (%wasm-buf-u8! b #x72)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-buf-u8! b #x50) (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x0B)
    ;; to_free = to_space; scan = to_space
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-gset! b *wasm-g-to-free*)
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-lset! b 1)
    ;; 1. Root registers (skip hp, fp, sp; %hlim is a callee-saved register)
    (for-each copy-g! (list *wasm-g-ret* *wasm-g-arg0* *wasm-g-arg1* *wasm-g-arg2*
                            *wasm-g-arg3* *wasm-g-arg4* *wasm-g-arg5*
                            *wasm-g-tmp0* *wasm-g-tmp1* *wasm-g-tmp2* *wasm-g-tmp3*
                            *wasm-g-env* *wasm-g-hlim*))
    ;; 2. Virtual stack [max(guard, (sp - active_si - 16) & ~7), stack_top)
    (%wasm-emit-gget! b *wasm-g-sp*)
    (%wasm-emit-lget! b 0) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-i64-const! b 16) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-i64-const! b -8) (%wasm-buf-u8! b #x83)
    (%wasm-emit-lset! b 2)
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b *wasm-stack-guard*) (%wasm-buf-u8! b #x53)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b *wasm-stack-guard*) (%wasm-emit-lset! b 2)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b *wasm-stack-top*) (%wasm-emit-lset! b 3)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 2) (%wasm-emit-lget! b 3) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (copy-mem! (lambda () (%wasm-emit-lget! b 2)))
    (%wasm-emit-lget! b 2) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 2)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    ;; 3. values_buf[0 .. min(values_count, 64))
    (%wasm-emit-i64-const! b 0) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 8) (%wasm-emit-gget! b *wasm-g-values-count*) (%wasm-buf-u8! b #x5A)
    (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 64) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (copy-mem! (lambda ()
                 (%wasm-emit-i64-const! b *wasm-values-buf-addr*)
                 (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7E)
                 (%wasm-buf-u8! b #x7C)))
    (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    ;; 4. All user globals
    (let gloop ((i 0))
      (if (< i num-gvars)
          (begin
            (copy-g! (+ *wasm-g-user-base* i))
            (gloop (+ i 1)))))
    ;; 5. Cheney scan loop
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 1) (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (%wasm-emit-lget! b 1) (%wasm-buf-u8! b #xA7) (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b 4) ; hdr
    (%wasm-emit-lget! b 4) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 255) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 5) ; typ
    (%wasm-emit-lget! b 4) (%wasm-emit-i64-const! b 18) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 6) ; tbytes
    (%wasm-emit-lget! b 6) (%wasm-emit-i64-const! b 16) (%wasm-buf-u8! b #x54)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40) (%wasm-emit-i64-const! b 16) (%wasm-emit-lset! b 6) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 6) (%wasm-emit-i64-const! b 7) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b -8) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 6)
    (%wasm-emit-lget! b 1) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 9) ; fields
    ;; type == 1 (pair)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (copy-mem! (lambda () (%wasm-emit-lget! b 9)))
    (copy-mem! (lambda () (%wasm-emit-lget! b 9) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C)))
    (%wasm-buf-u8! b #x05)
    ;; type == 2 || (type == 0 && fcount >= 1) (closure/record)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x51)
    (%wasm-emit-lget! b 5) (%wasm-buf-u8! b #x50)
    (%wasm-emit-lget! b 4) (%wasm-emit-i64-const! b 10) (%wasm-buf-u8! b #x88)
    (%wasm-emit-i64-const! b 255) (%wasm-buf-u8! b #x83) (%wasm-emit-lset! b 7)
    (%wasm-emit-lget! b 7) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x71) (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b 1) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 8) (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (copy-mem! (lambda ()
                 (%wasm-emit-lget! b 9)
                 (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7E)
                 (%wasm-buf-u8! b #x7C)))
    (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x05)
    ;; type == 5 (vector)
    (%wasm-emit-lget! b 5) (%wasm-emit-i64-const! b 5) (%wasm-buf-u8! b #x51)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 9) (%wasm-buf-u8! b #xA7) (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x88) (%wasm-emit-lset! b 7)
    (%wasm-emit-i64-const! b 0) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x02) (%wasm-buf-u8! b #x40)
    (%wasm-buf-u8! b #x03) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 8) (%wasm-emit-lget! b 7) (%wasm-buf-u8! b #x5A)
    (%wasm-buf-u8! b #x0D) (%wasm-buf-uleb! b 1)
    (copy-mem! (lambda ()
                 (%wasm-emit-lget! b 9) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7C)
                 (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 8) (%wasm-buf-u8! b #x7E)
                 (%wasm-buf-u8! b #x7C)))
    (%wasm-emit-lget! b 8) (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 8)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    (%wasm-emit-lget! b 1) (%wasm-emit-lget! b 6) (%wasm-buf-u8! b #x7C) (%wasm-emit-lset! b 1)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 0)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    ;; live = to_free - to_space
    (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-lset! b 10)
    ;; Optional 2x (or gc_need-sized) growth on pass 0 when live > 75%, free < 1.5 MiB, or free < gc_need + 64 KiB
    (%wasm-emit-i32-const! b *wasm-rt-gc-need*)
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-lset! b 14) ; gc_need
    (%wasm-emit-lget! b 15) (%wasm-buf-u8! b #x45)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 10) (%wasm-emit-i64-const! b 4) (%wasm-buf-u8! b #x7E)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-emit-i64-const! b 3) (%wasm-buf-u8! b #x7E)
    (%wasm-buf-u8! b #x56)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-emit-lget! b 10) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-i64-const! b 1572864) (%wasm-buf-u8! b #x54)
    (%wasm-buf-u8! b #x72)
    (%wasm-emit-lget! b 14) (%wasm-emit-i64-const! b 65536) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-emit-lget! b 10) (%wasm-buf-u8! b #x7D)
    (%wasm-buf-u8! b #x56) ; gc_need + 64 KiB > free
    (%wasm-emit-lget! b 14) (%wasm-emit-i64-const! b *wasm-max-heap-bytes*) (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x7E)
    (%wasm-emit-lset! b 11) ; new_semi
    (%wasm-emit-lget! b 14) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 10) (%wasm-emit-lget! b 14) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b (+ *wasm-gc-headroom-bytes* 65535)) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b -65536) (%wasm-buf-u8! b #x83)
    (%wasm-emit-lset! b 14) ; min_req (page-aligned)
    (%wasm-emit-lget! b 11) (%wasm-emit-lget! b 14) (%wasm-buf-u8! b #x54) ; new_semi < min_req
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 14) (%wasm-emit-lset! b 11)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x3F) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #xAD) (%wasm-emit-i64-const! b 65536) (%wasm-buf-u8! b #x7E)
    (%wasm-emit-lget! b 11) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x7E) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b *wasm-max-heap-bytes*) (%wasm-buf-u8! b #x58) ; <= 128 MiB
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-lget! b 11) (%wasm-emit-i64-const! b 65536) (%wasm-buf-u8! b #x80) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-call! b grow-fidx) (%wasm-buf-u8! b #xAD) (%wasm-emit-lset! b 12) ; new_from
    (%wasm-emit-lget! b 11) (%wasm-emit-i64-const! b 65536) (%wasm-buf-u8! b #x80) (%wasm-buf-u8! b #xA7)
    (%wasm-emit-call! b grow-fidx) (%wasm-buf-u8! b #xAD) (%wasm-emit-lset! b 13) ; new_to
    ;; Re-root live objects from compacted to_space into new_to
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-gset! b *wasm-g-from-space*)
    (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-emit-gset! b *wasm-g-hp*)
    (%wasm-emit-lget! b 13) (%wasm-emit-gset! b *wasm-g-to-space*)
    (%wasm-emit-lget! b 11) (%wasm-emit-gset! b *wasm-g-semi-size*)
    (%wasm-emit-i32-const! b 1) (%wasm-emit-lset! b 15)
    (%wasm-buf-u8! b #x0C) (%wasm-buf-uleb! b 3) ; continue loop gc_pass
    (%wasm-buf-u8! b #x0B)
    (%wasm-buf-u8! b #x0B)
    ;; Normal swap (no grow)
    (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-emit-lset! b 14)
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-gset! b *wasm-g-from-space*)
    (%wasm-emit-lget! b 14) (%wasm-emit-gset! b *wasm-g-to-space*)
    (%wasm-buf-u8! b #x05)
    ;; Grown pass complete: from_space = to_space (new_to), to_space = new_from
    (%wasm-emit-gget! b *wasm-g-to-space*) (%wasm-emit-gset! b *wasm-g-from-space*)
    (%wasm-emit-lget! b 12) (%wasm-emit-gset! b *wasm-g-to-space*)
    (%wasm-buf-u8! b #x0B)
    ;; Update hp, gc_limit (with 1 MiB headroom), gc_state
    (%wasm-emit-gget! b *wasm-g-to-free*) (%wasm-emit-gset! b *wasm-g-hp*)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-emit-i64-const! b *wasm-gc-headroom-bytes*) (%wasm-buf-u8! b #x56)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-i64-const! b *wasm-gc-headroom-bytes*) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-gset! b *wasm-g-gc-limit*)
    (%wasm-buf-u8! b #x05)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-emit-gget! b *wasm-g-semi-size*) (%wasm-buf-u8! b #x7C)
    (%wasm-emit-gset! b *wasm-g-gc-limit*)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i32-const! b *wasm-rt-gc-state*)
    (%wasm-emit-gget! b *wasm-g-from-space*)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i32-const! b (+ *wasm-rt-gc-state* 8))
    (%wasm-emit-gget! b *wasm-g-to-space*)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i32-const! b (+ *wasm-rt-gc-state* 64))
    (%wasm-emit-i32-const! b (+ *wasm-rt-gc-state* 64))
    (%wasm-buf-u8! b #x29) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-emit-i64-const! b 1) (%wasm-buf-u8! b #x7C)
    (%wasm-buf-u8! b #x37) (%wasm-buf-u8! b #x00) (%wasm-buf-u8! b #x00)
    (%wasm-buf-u8! b #x0B) (%wasm-buf-u8! b #x0B)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((14 . #x7E) (1 . #x7F))) (%wasm-buf->bv b))))

(define (%wasm-build-gc-reclaim-if-over-body gc-collect-fidx)
  ;; () -> () reads fixnum threshold MB from %arg0
  (let ((b (%wasm-make-buf)))
    (%wasm-emit-gget! b *wasm-g-arg0*) (%wasm-emit-i64-const! b 2) (%wasm-buf-u8! b #x87)
    (%wasm-emit-lset! b 0) ; thr_mb
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 0) (%wasm-buf-u8! b #x57)
    (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-buf-u8! b #x50) (%wasm-buf-u8! b #x72)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b *wasm-val-false*) (%wasm-emit-gset! b *wasm-g-ret*) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-gget! b *wasm-g-hp*) (%wasm-emit-gget! b *wasm-g-from-space*) (%wasm-buf-u8! b #x7D)
    (%wasm-emit-lget! b 0) (%wasm-emit-i64-const! b 1048576) (%wasm-buf-u8! b #x7E)
    (%wasm-buf-u8! b #x54)
    (%wasm-buf-u8! b #x04) (%wasm-buf-u8! b #x40)
    (%wasm-emit-i64-const! b *wasm-val-false*) (%wasm-emit-gset! b *wasm-g-ret*) (%wasm-buf-u8! b #x0F)
    (%wasm-buf-u8! b #x0B)
    (%wasm-emit-i64-const! b 0) (%wasm-emit-call! b gc-collect-fidx)
    (%wasm-emit-i64-const! b *wasm-val-true*) (%wasm-emit-gset! b *wasm-g-ret*)
    (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv b))))

(define (%wasm-encode-func-import mod-name field-name type-idx)
  (%wasm-bv-concat-list
   (list (%wasm-encode-name mod-name)
         (%wasm-encode-name field-name)
         (%wasm-bytes->bv '(#x00))
         (%wasm-encode-uleb128 type-idx))))

;;; -----------------------------------------------------------------------
;;; 3. C ABI Library Runtime Wrapper Bodies (1:1 Parity with --target=wasm-via-c)
;;; -----------------------------------------------------------------------

(define (%wasm-build-wasm-alloc-body heap-base)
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
    (%wasm-emit-i32-const! b heap-base)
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
               (%wasm-emit-i64-const! b *wasm-val-true*)
               (%wasm-emit-i64-const! b *wasm-val-false*)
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
       (%wasm-emit-gget! b *wasm-g-ret*) (%wasm-emit-i64-const! b *wasm-val-false*) (%wasm-buf-u8! b #x51)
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

(define (%wasm-list-has-exn-inst? xs)
  (let loop ((cur xs))
    (if (null? cur)
        #f
        (let ((it (car cur)))
          (if (pair? it)
              (let ((op (car it)))
                (cond
                  ((or (eq? op '%push-handler) (eq? op '%raise)) #t)
                  ((eq? op '%block)
                   (if (%wasm-list-has-exn-inst? (cdddr it)) #t (loop (cdr cur))))
                  (else (loop (cdr cur)))))
              (loop (cdr cur)))))))

(define (%wasm-list-has-handler-inst? xs)
  (let loop ((cur xs))
    (if (null? cur)
        #f
        (let ((it (car cur)))
          (if (pair? it)
              (let ((op (car it)))
                (cond
                  ((eq? op '%push-handler) #t)
                  ((eq? op '%block)
                   (if (%wasm-list-has-handler-inst? (cdddr it)) #t (loop (cdr cur))))
                  (else (loop (cdr cur)))))
              (loop (cdr cur)))))))

(define (%wasm-decl-frame-size decl)
  (let ((fc (assq 'frame-size (if (eq? (car decl) '%lir-function) (cddr decl) (cdr decl)))))
    (if (and fc (pair? (cdr fc)) (integer? (cadr fc)) (> (cadr fc) 0))
        (+ (cadr fc) 64)
        256)))

(define (%wasm-pack-rodata prog-strs data-entries)
  ;; Returns (list rodata-bv data-addr-ht data-relocs symtab-addr symtab-count rodata-end)
  ;; reloc entry: (list src-addr target-lbl offset)
  (let ((buf (%wasm-make-buf))
        (addr-box (cons *wasm-rodata-start* '()))
        (map-ht (%wasm-ht-make))
        (relocs-box (cons '() '())))
    (let ((align8! (lambda ()
                     (let* ((cur (car addr-box))
                            (al (%wasm-align-up cur 8))
                            (pad (- al cur)))
                       (let ploop ((i 0))
                         (if (< i pad) (begin (%wasm-buf-u8! buf 0) (ploop (+ i 1)))))
                       (set-car! addr-box al))))
          (add-map! (lambda (key addr)
                      (%wasm-ht-set! map-ht key addr)))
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
      ;; 0. Register fixed runtime metadata buffers (0x41600..0x41760)
      (add-map! "proteus_gc_state"          *wasm-rt-gc-state*)
      (add-map! "proteus_safepoint_flag"    *wasm-rt-safepoint-flag*)
      (add-map! "proteus_environ"           *wasm-rt-environ*)
      (add-map! "proteus_symtab_bounds"     *wasm-rt-symtab-bounds*)
      (add-map! "proteus_hexp_bounds"       *wasm-rt-hexp-bounds*)
      (add-map! "proteus_host_export_table" *wasm-rt-hexp-table*)
      (add-map! "proteus_heap_limit"        *wasm-rt-heap-limit*)
      (add-map! "__proteus_stackmap_table"  *wasm-rt-stackmap-table*)
      (add-map! "proteus_initial_heap"      *wasm-rt-initial-heap*)
      ;; 1. *strings*
      (for-each (lambda (entry)
                  (align8!)
                  (add-map! (c-sanitize-label (car entry)) (car addr-box))
                  (emit-str-bytes! (cdr entry)))
                (reverse (car *strings*)))
      ;; 2. prog strings clause
      (for-each (lambda (entry)
                  (let ((key (c-sanitize-label (car entry))))
                    (if (not (%wasm-ht-get map-ht key))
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
                            (wloop (cdr ws) (+ idx 1)))))
                    (set-car! addr-box (+ base (* (length words) 8)))))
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
      ;; 5. Static symbol table ({ u64 id, u64 cstr_addr }[])
      (let* ((syms (get-all-symbols))
             (sym-count (length syms))
             (sym-str-addrs
              (let sloop ((ss syms) (acc '()))
                (if (null? ss)
                    (reverse acc)
                    (begin
                      (align8!)
                      (let ((saddr (car addr-box)))
                        (emit-str-bytes! (caddr (car ss)))
                        (sloop (cdr ss) (cons saddr acc)))))))
             (symtab-addr (begin (align8!) (car addr-box))))
        (if (null? syms)
            (begin
              (%wasm-buf-u64-le! buf 0)
              (%wasm-buf-u64-le! buf 0)
              (set-car! addr-box (+ symtab-addr 16)))
            (begin
              (let tloop ((ss syms) (addrs sym-str-addrs))
                (if (pair? ss)
                    (begin
                      (%wasm-buf-u64-le! buf (cadr (car ss)))
                      (%wasm-buf-u64-le! buf (car addrs))
                      (tloop (cdr ss) (cdr addrs)))))
              (set-car! addr-box (+ symtab-addr (* sym-count 16)))))
        (let ((rodata-end (car addr-box))
              (rodata-bv (%wasm-buf->bv buf)))
          (if (not (= (- rodata-end *wasm-rodata-start*) (bytevector-length rodata-bv)))
              (error "wasm-backend: rodata-end/bv-length mismatch"
                     (- rodata-end *wasm-rodata-start*)
                     (bytevector-length rodata-bv)))
          (if (> (- rodata-end *wasm-rodata-start*) *wasm-rodata-limit*)
              (error "wasm-backend: static rodata exceeds 16 MiB region (CWE-400)" (- rodata-end *wasm-rodata-start*)))
          (list rodata-bv map-ht (reverse (car relocs-box)) symtab-addr sym-count rodata-end))))))

;;; -----------------------------------------------------------------------
;;; 5. Full Module Builder & File Writer
;;; -----------------------------------------------------------------------

(define (%wasm-resolve-export-fn-key fn-sym funcs)
  (%c-export-resolve-fn-label fn-sym funcs))

(define (build-wasm32-module-bv-opts prog gc-mode host-mode)
  (let* ((wasm-js? (eq? host-mode 'wasm-js))
         (export-specs (c-export-specs))
         (mod-name (%c-export-sanitize-ident (c-export-module-name)))
         (lib-mode? (pair? export-specs))
         (gc-enabled? (and (not (eq? gc-mode 'none)) (not lib-mode?)))
         (enosys-unknown? (eq? gc-mode 'hybrid))
         (num-imports (if wasm-js? 4 0))
         (funcs-clause (assq '%lir-functions (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '()))
         (main-clause (assq '%lir-main (cdr prog)))
         (main-body (if main-clause (cdr (assq 'body (cdr main-clause))) '()))
         (data-clause (assq 'data (cdr prog)))
         (data-entries (if (and data-clause (pair? (cdr data-clause)) (list? (cadr data-clause))) (cadr data-clause) '()))
         (str-clause (assq 'strings (cdr prog)))
         (prog-strs (if (and str-clause (pair? (cdr str-clause))) (cadr str-clause) '()))
         (fn-syms (map cadr funcs))
         (data-syms (map cadr data-entries))
         (module-has-exn?
          (or (%wasm-list-has-exn-inst? main-body)
              (let fl ((fs funcs))
                (and (pair? fs)
                     (let ((bc (assq 'body (cddr (car fs)))))
                       (or (and bc (%wasm-list-has-exn-inst? (cdr bc)))
                           (fl (cdr fs))))))))
         (rodata-info (%wasm-pack-rodata prog-strs data-entries))
         (rodata-bv (list-ref rodata-info 0))
         (data-addr-ht (list-ref rodata-info 1))
         (data-relocs (list-ref rodata-info 2))
         (symtab-addr (list-ref rodata-info 3))
         (symtab-count (list-ref rodata-info 4))
         (rodata-end (list-ref rodata-info 5))
         (wasm-heap-base (%wasm-align-up rodata-end 65536))
         (scheme-heap-base (+ wasm-heap-base *wasm-heap-size*))
         (initial-end (if gc-enabled? scheme-heap-base (+ scheme-heap-base 1703936)))
         (initial-pages (let ((p (quotient (+ initial-end 65535) 65536)))
                          (if (> p *wasm-initial-pages*) p *wasm-initial-pages*)))
         (scheme-heap-limit (* initial-pages 65536))
         (gvars (%wasm-collect-global-vars funcs main-body))
         (num-gvars (length gvars))
         (gvar-idx-ht (%wasm-ht-make))
         (_ginit (let loop ((vs gvars) (i *wasm-g-user-base*))
                   (if (pair? vs)
                       (begin
                         (%wasm-ht-set! gvar-idx-ht (car vs) i)
                         (loop (cdr vs) (+ i 1))))))
         ;; O(1) dynamic function / table registries
         (type-bvs-box (cons '() '()))
         (type-cnt-box (cons 0 '()))
         (fn-type-idxs-box (cons '() '()))
         (code-bvs-box (cons '() '()))
         (fn-idx-ht (%wasm-ht-make))
         (fn-table-ht (%wasm-ht-make))
         (tbl-entries-box (cons '() '()))
         (tbl-cnt-box (cons 0 '()))
         (exports-box (cons '() '()))
         (next-fidx-box (cons num-imports '()))
         (add-type!
          (lambda (params results)
            (let ((idx (car type-cnt-box)))
              (set-car! type-cnt-box (+ idx 1))
              (set-car! type-bvs-box (cons (%wasm-encode-functype params results) (car type-bvs-box)))
              idx)))
         (reg-fn!
          (lambda (type-idx)
            (let ((idx (car next-fidx-box)))
              (set-car! next-fidx-box (+ idx 1))
              (set-car! fn-type-idxs-box (cons type-idx (car fn-type-idxs-box)))
              idx)))
         (reg-table!
          (lambda (key fidx)
            (let ((tidx (car tbl-cnt-box)))
              (set-car! tbl-cnt-box (+ tidx 1))
              (set-car! tbl-entries-box (cons fidx (car tbl-entries-box)))
              (if key
                  (%wasm-ht-set! fn-table-ht key tidx))
              tidx)))
         (add-export!
          (lambda (name kind idx)
            (set-car! exports-box (cons (list name kind idx) (car exports-box))))))

    ;; 1. Fixed type table (0..8 always; 9..13 when wasm-js? or gc-enabled?)
    (add-type! '() '())                        ; 0: () -> ()
    (add-type! '() '(#x7E))                    ; 1: () -> i64
    (add-type! '(#x7F) '(#x7F))                ; 2: (i32) -> i32
    (add-type! '() '(#x7F))                    ; 3: () -> i32
    (add-type! '(#x7F #x7E) '(#x7F))           ; 4: (i32, i64) -> i32
    (add-type! '(#x7F #x7F #x7E) '(#x7F))      ; 5: (i32, i32, i64) -> i32
    (add-type! '(#x7F) '())                    ; 6: (i32) -> ()
    (add-type! '(#x7F #x7F #x7F) '())          ; 7: (i32, i32, i32) -> ()
    (add-type! '(#x7E #x7E) '(#x7E))           ; 8: (i64, i64) -> i64
    (if (or wasm-js? gc-enabled?)
        (begin
          (add-type! '(#x7F #x7F #x7F) '(#x7F))       ; 9: (i32, i32, i32) -> i32
          (add-type! '(#x7F #x7F #x7F #x7F) '(#x7F))  ; 10: (i32, i32, i32, i32) -> i32
          (add-type! '(#x7E #x7E #x7E #x7E) '(#x7E))  ; 11: (i64, i64, i64, i64) -> i64
          (add-type! '(#x7E) '(#x7E))                 ; 12: (i64) -> i64
          (add-type! '(#x7E) '())))                   ; 13: (i64) -> ()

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
           (f-syscall    (if wasm-js? (reg-fn! *wasm-ty-4i64->i64*) #f))
           (f-grow-pages (if gc-enabled? (reg-fn! *wasm-ty-i32->i32*) #f))
           (f-gc-init    (if gc-enabled? (reg-fn! *wasm-ty-v->v*) #f))
           (f-copy-heap  (if gc-enabled? (reg-fn! *wasm-ty-i64->i64*) #f))
           (f-gc-collect (if gc-enabled? (reg-fn! *wasm-ty-i64->v*) #f))
           (helper-fns (vector f-trap f-memcpy f-alloc f-add-ovf f-sub-ovf f-mul-ovf
                               f-host-write f-host-read f-host-clock f-host-io
                               f-emit-byte f-flush f-flush-err f-write-char f-write-str
                               f-read-char f-peek-char f-syscall
                               f-grow-pages f-gc-init f-copy-heap f-gc-collect)))
      ;; Table slot 0 = trap
      (reg-table! #f f-trap)
      (if wasm-js?
          (begin
            (%wasm-ht-set! fn-idx-ht "proteus_flush" f-flush)
            (%wasm-ht-set! fn-idx-ht "proteus_flush_stderr" f-flush-err)
            (%wasm-ht-set! fn-idx-ht "proteus_write_char" f-write-char)
            (%wasm-ht-set! fn-idx-ht "proteus_write_string" f-write-str)
            (%wasm-ht-set! fn-idx-ht "proteus_read_char" f-read-char)
            (%wasm-ht-set! fn-idx-ht "proteus_peek_char" f-peek-char)))

      ;; 3. Pre-register all LIR functions
      (for-each (lambda (fn)
                  (let ((key (c-sanitize-label (cadr fn)))
                        (fidx (reg-fn! *wasm-ty-v->v*)))
                    (%wasm-ht-set! fn-idx-ht key fidx)
                    (reg-table! key fidx)))
                funcs)

      ;; Optional fallback gc-reclaim-if-over! (if not defined by user/compiler)
      (let ((need-gc-reclaim?
             (and gc-enabled?
                  (not (%wasm-ht-get fn-idx-ht "proteus_fn_gc_reclaim_if_over_excl")))))
        (if need-gc-reclaim?
            (let ((f-recl (reg-fn! *wasm-ty-v->v*)))
              (%wasm-ht-set! fn-idx-ht "proteus_fn_gc_reclaim_if_over_excl" f-recl)
              (reg-table! "proteus_fn_gc_reclaim_if_over_excl" f-recl)))

        ;; 4. Pre-register missing stdlib numeric fallback stubs
        (let ((missing-std-box (cons '() '())))
          (for-each (lambda (sname)
                      (if (not (%wasm-ht-get fn-idx-ht sname))
                          (let ((fidx (reg-fn! *wasm-ty-v->v*)))
                            (%wasm-ht-set! fn-idx-ht sname fidx)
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
                                     (%wasm-ht-set! fn-idx-ht n8 i8)
                                     (%wasm-ht-set! fn-idx-ht n16 i16)
                                     (reg-table! n8 i8)
                                     (reg-table! n16 i16)
                                     (loop (cdr ns) (cons (list nm i8 i16) acc)))))))
            (%wasm-ht-set! fn-idx-ht "__proteus_slow_neg" f-slow-neg)
            (reg-table! "__proteus_slow_neg" f-slow-neg)

            ;; 6. Reserve scheme_entry
            (let ((f-entry (reg-fn! *wasm-ty-v->i64*)))

              ;; Build helper code bodies (in exact registration order)
              (set-car! code-bvs-box (cons (%wasm-build-trap-body) (car code-bvs-box)))
              (set-car! code-bvs-box (cons (%wasm-build-memcpy-body) (car code-bvs-box)))
              (set-car! code-bvs-box (cons (%wasm-build-alloc-bump-body f-gc-collect) (car code-bvs-box)))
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
                    (set-car! code-bvs-box (cons (%wasm-build-peek-char-body f-host-read) (car code-bvs-box)))
                    (set-car! code-bvs-box (cons (%wasm-build-syscall-body f-host-write f-host-read f-host-clock f-flush enosys-unknown?) (car code-bvs-box)))))
              (if gc-enabled?
                  (begin
                    (set-car! code-bvs-box (cons (%wasm-build-grow-pages-body) (car code-bvs-box)))
                    (set-car! code-bvs-box (cons (%wasm-build-gc-init-body f-grow-pages) (car code-bvs-box)))
                    (set-car! code-bvs-box (cons (%wasm-build-copy-if-heap-body f-memcpy) (car code-bvs-box)))
                    (set-car! code-bvs-box (cons (%wasm-build-gc-collect-body f-copy-heap f-grow-pages num-gvars) (car code-bvs-box)))))

              ;; Emit LIR function bodies
              (for-each
               (lambda (fn)
                 (let* ((raw-body (cdr (assq 'body (cddr fn))))
                        (fn-has-h? (and module-has-exn? (%wasm-list-has-handler-inst? raw-body)))
                        (fsize (%wasm-decl-frame-size fn))
                        (flat (%wasm-flatten-insts raw-body))
                        (part (%wasm-partition-blocks flat))
                        (blocks (car part))
                        (l2i (cadr part))
                        (l2p (caddr part))
                        (ctx (%wasm-make-ctx fn-idx-ht fn-table-ht
                                             gvar-idx-ht data-addr-ht helper-fns
                                             l2i l2p 'void fn-syms data-syms host-mode
                                             gc-enabled? module-has-exn? fn-has-h? fsize #f))
                        (fb (%wasm-make-buf)))
                   (%wasm-emit-stackified-body! fb ctx blocks 'void)
                   (set-car! code-bvs-box
                             (cons (%wasm-wrap-func-body *wasm-std-locals-bv* (%wasm-buf->bv fb))
                                   (car code-bvs-box)))))
               funcs)

              ;; Emit fallback gc-reclaim-if-over!
              (if need-gc-reclaim?
                  (set-car! code-bvs-box
                            (cons (%wasm-build-gc-reclaim-if-over-body f-gc-collect)
                                  (car code-bvs-box))))

              ;; Emit missing stdlib numeric stub bodies
              (for-each (lambda (_sname)
                          (set-car! code-bvs-box (cons (%wasm-build-trap-body) (car code-bvs-box))))
                        (reverse (car missing-std-box)))

              ;; Emit slow-path trampoline bodies
              (let ((neg-target (%wasm-ht-get fn-idx-ht "proteus_fn_num_")))
                (set-car! code-bvs-box (cons (%wasm-build-slow-neg-body neg-target) (car code-bvs-box))))
              (for-each (lambda (sp)
                          (let ((tf (%wasm-ht-get fn-idx-ht (car sp))))
                            (set-car! code-bvs-box (cons (%wasm-build-slow-bin-body tf 8) (car code-bvs-box)))
                            (set-car! code-bvs-box (cons (%wasm-build-slow-bin-body tf 16) (car code-bvs-box)))))
                        slow-pairs)

              ;; Emit scheme_entry body
              (let* ((main-has-h? (and module-has-exn? (%wasm-list-has-handler-inst? main-body)))
                     (msize (if main-clause (%wasm-decl-frame-size main-clause) 256))
                     (flat (%wasm-flatten-insts main-body))
                     (part (%wasm-partition-blocks flat))
                     (blocks (car part))
                     (l2i (cadr part))
                     (l2p (caddr part))
                     (ctx (%wasm-make-ctx fn-idx-ht fn-table-ht
                                          gvar-idx-ht data-addr-ht helper-fns
                                          l2i l2p 'i64-ret fn-syms data-syms host-mode
                                          gc-enabled? module-has-exn? main-has-h? msize #f))
                     (mb (%wasm-make-buf)))
                (if gc-enabled?
                    (begin
                      (%wasm-emit-gget! mb *wasm-g-from-space*)
                      (%wasm-buf-u8! mb #x50)
                      (%wasm-buf-u8! mb #x04) (%wasm-buf-u8! mb #x40)
                      (%wasm-emit-call! mb f-gc-init)
                      (%wasm-buf-u8! mb #x0B)))
                (if (not gc-enabled?)
                    (begin
                      (%wasm-emit-i64-const! mb scheme-heap-base)
                      (%wasm-emit-gset! mb *wasm-g-hp*)
                      (%wasm-emit-i64-const! mb scheme-heap-limit)
                      (%wasm-emit-gset! mb *wasm-g-hlim*)))
                (%wasm-emit-i64-const! mb *wasm-stack-top*)
                (%wasm-emit-gset! mb *wasm-g-sp*)
                (%wasm-emit-i64-const! mb 0)
                (%wasm-emit-gset! mb *wasm-g-handler-chain*)
                (%wasm-emit-i32-const! mb 0)
                (%wasm-emit-gset! mb *wasm-g-exn-active*)
                ;; Initialize proteus_symtab_bounds = { symtab-addr, symtab-count }
                (%wasm-emit-i32-const! mb *wasm-rt-symtab-bounds*)
                (%wasm-emit-i64-const! mb symtab-addr)
                (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00)
                (%wasm-emit-i32-const! mb (+ *wasm-rt-symtab-bounds* 8))
                (%wasm-emit-i64-const! mb symtab-count)
                (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00)
                ;; Patch static/data relocations
                (for-each (lambda (rel)
                            (let* ((src-addr (list-ref rel 0))
                                   (tkey (list-ref rel 1))
                                   (off (list-ref rel 2))
                                   (taddr (or (%wasm-ht-get data-addr-ht tkey)
                                              (%wasm-ht-get fn-table-ht tkey)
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
                    (set-car! code-bvs-box (cons (%wasm-build-wasm-alloc-body wasm-heap-base) (car code-bvs-box)))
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
                              (t-hit (%wasm-ht-get fn-idx-ht t-key))
                              (t-fidx (if t-hit t-hit f-trap))
                              (exp-name (string-append mod-name "_" (%c-export-sanitize-ident fn-sym))))
                         (set-car! code-bvs-box
                                   (cons (%wasm-build-export-wrapper-body sp t-fidx f-memcpy)
                                         (car code-bvs-box)))
                         (add-export! exp-name #x00 w-fidx)))
                     export-specs))
                  ;; Mode B: Standalone
                  (let* ((f-sentry (if wasm-js?
                                       (let ((fs (reg-fn! *wasm-ty-v->i64*))
                                             (sb (%wasm-make-buf)))
                                         (%wasm-emit-call! sb f-entry)
                                         (%wasm-emit-lset! sb 0)
                                         (%wasm-emit-call! sb f-flush)
                                         (%wasm-emit-lget! sb 0)
                                         (set-car! code-bvs-box
                                                   (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv sb))
                                                         (car code-bvs-box)))
                                         fs)
                                       f-entry))
                         (f-pmain (reg-fn! *wasm-ty-v->i64*))
                         (pb (%wasm-make-buf)))
                    (%wasm-emit-call! pb f-sentry)
                    (%wasm-emit-lset! pb 0)
                    (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 3) (%wasm-buf-u8! pb #x83) (%wasm-buf-u8! pb #x50)
                    (%wasm-buf-u8! pb #x04) (%wasm-buf-u8! pb #x7E) ; if (result i64)
                    (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 2) (%wasm-buf-u8! pb #x87)
                    (%wasm-buf-u8! pb #x05)
                    (%wasm-emit-lget! pb 0)
                    (%wasm-buf-u8! pb #x0B)
                    (set-car! code-bvs-box
                              (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv pb))
                                    (car code-bvs-box)))
                    (add-export! "scheme_entry" #x00 f-sentry)
                    (add-export! "proteus_main" #x00 f-pmain)
                    ;; Zero-duplication result formatter reusing canonical lib/core/printer.scm
                    (if wasm-js?
                        (let ((pf (or (%wasm-ht-get fn-idx-ht "proteus_fn_write")
                                      (%wasm-ht-get fn-idx-ht "proteus_fn_display"))))
                          (if pf
                              (let ((f-pv (reg-fn! *wasm-ty-i64->v*))
                                    (vb (%wasm-make-buf)))
                                (%wasm-emit-lget! vb 0)
                                (%wasm-emit-gset! vb *wasm-g-arg0*)
                                (%wasm-emit-i64-const! vb 4) ; 1 arg (fixnum 1)
                                (%wasm-emit-gset! vb *wasm-g-ret*)
                                (%wasm-emit-i64-const! vb 0)
                                (%wasm-emit-gset! vb *wasm-g-env*)
                                (%wasm-emit-call! vb pf)
                                (%wasm-emit-call! vb f-flush)
                                (set-car! code-bvs-box
                                          (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv vb))
                                                (car code-bvs-box)))
                                (add-export! "proteus_print_val" #x00 f-pv)))))))

              ;; 8. Build all Wasm sections in canonical spec order (Import section only for :wasm-js)
              (let* ((type-sec (%wasm-wrap-section 1 (%wasm-encode-vec (reverse (car type-bvs-box)))))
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
                     (tbl-entries (reverse (car tbl-entries-box)))
                     (tbl-len (car tbl-cnt-box))
                     (tbl-sec (%wasm-wrap-section
                               4 (%wasm-bv-concat-list
                                  (list (%wasm-bytes->bv '(#x01 #x70 #x00))
                                        (%wasm-encode-uleb128 tbl-len)))))
                     (mem-sec (%wasm-wrap-section
                               5 (%wasm-bv-concat-list
                                  (list (%wasm-bytes->bv '(#x01 #x00))
                                        (%wasm-encode-uleb128 initial-pages)))))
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
                         (append
                          (list (mk-g #x7E init-i64-0)  ; 37: from_space
                                (mk-g #x7E init-i64-0)  ; 38: to_space
                                (mk-g #x7E init-i64-0)  ; 39: semi_size
                                (mk-g #x7E init-i64-0)  ; 40: to_free
                                (mk-g #x7E init-i64-0)  ; 41: handler_chain
                                (mk-g #x7E init-i64-0)  ; 42: exn_val
                                (mk-g #x7F init-i32-0)  ; 43: exn_active
                                (mk-g #x7E init-i64-0)) ; 44: gc_limit
                          (map (lambda (_gv) (mk-g #x7E init-i64-0)) gvars))))))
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
                                          (map %wasm-encode-uleb128 tbl-entries))))))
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
                   data-secs)))))))))))

(define (build-wasm32-module-bv prog gc-mode)
  (build-wasm32-module-bv-opts prog gc-mode 'standalone))

(define (emit-wasm32-file-opts! prog gc-mode host-mode out-path)
  (let ((bv (build-wasm32-module-bv-opts prog gc-mode host-mode)))
    (elf64-write-binary-file! out-path bv)
    bv))

(define (emit-wasm32-file! prog gc-mode out-path)
  (emit-wasm32-file-opts! prog gc-mode 'standalone out-path))

;;; -----------------------------------------------------------------------
;;; 6. Relocatable Native Wasm32 Object (.wasm.o) Emitter (Issue #1198)
;;;
;;; Emits WebAssembly Tool Conventions relocatable objects:
;;;   Section 1: Type
;;;   Section 2: Import (placeholders for undefined func/global symbols)
;;;   Section 3: Function (defined functions)
;;;   Section 10: Code (relocatable bodies using fixed-width ULEB5/SLEB64-10)
;;;   Section 11: Data (1 granular segment per named object)
;;;   Custom "linking" (v2): WASM_SEGMENT_INFO (5) + WASM_SYMBOL_TABLE (8)
;;;   Custom "reloc.CODE" / "reloc.DATA"
;;;   Custom "proteus.symtab" / "proteus.ginits" / "proteus.meta"
;;; -----------------------------------------------------------------------

(define (%wasm-obj-str->bytes s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc '()))
      (if (>= i n)
          (reverse acc)
          (loop (+ i 1) (cons (modulo (char->integer (string-ref s i)) 256) acc))))))

(define (%wasm-obj-wrap-custom name payload-bv)
  (let ((inner (%wasm-bv-concat-list (list (%wasm-encode-name name) payload-bv))))
    (%wasm-wrap-section 0 inner)))

(define (%wasm-obj-encode-reloc-sec target-sec-id relocs)
  (let ((buf (%wasm-make-buf)))
    (%wasm-buf-uleb! buf target-sec-id)
    (%wasm-buf-uleb! buf (length relocs))
    (for-each
     (lambda (r)
       (let ((rt (car r))
             (off (cadr r))
             (sidx (caddr r))
             (addend (cadddr r)))
         (%wasm-buf-u8! buf rt)
         (%wasm-buf-uleb! buf off)
         (%wasm-buf-uleb! buf sidx)
         (if (%wasm-reloc-has-addend? rt)
             (%wasm-buf-sleb64! buf addend))))
     relocs)
    (%wasm-buf->bv buf)))

(define (%wasm-obj-pack-segments prog-strs data-entries top-fns-alist rec)
  ;; Returns (list seg-list data-name-ht data-relocs)
  ;; Each seg: (list seg-idx name-str align bv)
  ;; data-relocs: ((rt abs-off-in-sec sym-idx addend) ...) built later when encoding Section 11
  (let ((segs-box (cons '() '()))
        (name-ht (%wasm-ht-make))
        (seg-relocs-box (cons '() '()))
        (seg-cnt-box (cons 0 '())))
    (let ((add-seg!
           (lambda (name align bv rel-specs)
             ;; rel-specs: list of (rt local-off sym-name sym-kind addend)
             (if (not (%wasm-ht-get name-ht name))
                 (let ((idx (car seg-cnt-box)))
                   (set-car! seg-cnt-box (+ idx 1))
                   (%wasm-ht-set! name-ht name idx)
                   (%wasm-reloc-intern-sym! rec name 'data)
                   (set-car! segs-box (cons (list idx name align bv) (car segs-box)))
                   (for-each
                    (lambda (rs)
                      (let* ((rt (list-ref rs 0))
                             (loff (list-ref rs 1))
                             (sname (list-ref rs 2))
                             (skind (list-ref rs 3))
                             (addend (list-ref rs 4))
                             (sidx (%wasm-reloc-intern-sym! rec sname skind)))
                        (set-car! seg-relocs-box
                                  (cons (list idx rt loff sidx addend) (car seg-relocs-box)))))
                    rel-specs)))))
          (str->cstr-bv
           (lambda (raw-str)
             (let ((b (%wasm-make-buf)))
               (if (and (pair? raw-str) (eq? (car raw-str) 'bytes))
                   (for-each (lambda (bt) (%wasm-buf-u8! b bt)) (cdr raw-str))
                   (let ((n (string-length raw-str)))
                     (let sloop ((i 0))
                       (if (< i n)
                           (begin
                             (%wasm-buf-u8! b (modulo (char->integer (string-ref raw-str i)) 256))
                             (sloop (+ i 1)))))))
               (%wasm-buf-u8! b 0)
               (%wasm-buf->bv b)))))
      ;; 1. *strings*
      (for-each (lambda (entry)
                  (add-seg! (c-sanitize-label (car entry)) 8 (str->cstr-bv (cdr entry)) '()))
                (reverse (car *strings*)))
      ;; 2. prog strings clause
      (for-each (lambda (entry)
                  (let ((key (c-sanitize-label (car entry))))
                    (add-seg! key 8 (str->cstr-bv (if (pair? (cdr entry)) (cadr entry) (cdr entry))) '())))
                prog-strs)
      ;; 3. *static-constants*
      (for-each (lambda (entry)
                  (let* ((key (c-sanitize-label (car entry)))
                         (words (cddr entry))
                         (b (%wasm-make-buf))
                         (rels-box (cons '() '())))
                    (let wloop ((ws words) (idx 0))
                      (if (pair? ws)
                          (let ((w (car ws)))
                            (if (pair? w)
                                (let* ((tkey (c-sanitize-label (car w)))
                                       (off (cdr w))
                                       (is-fn? (or (string-starts-with? tkey "proteus_fn_")
                                                   (string-starts-with? tkey ".L_lambda_")
                                                   (string-starts-with? tkey "proteus_L_lambda_"))))
                                  (set-car! rels-box
                                            (cons (list (if is-fn? 19 16) (* idx 8) tkey (if is-fn? 'func 'data) off)
                                                  (car rels-box)))
                                  (%wasm-buf-u64-le! b 0))
                                (%wasm-buf-u64-le! b w))
                            (wloop (cdr ws) (+ idx 1)))))
                    (add-seg! key 8 (%wasm-buf->bv b) (reverse (car rels-box)))))
                (reverse (car *static-constants*)))
      ;; 4. LIR data entries
      (for-each (lambda (de)
                  (let* ((kind (car de))
                         (lbl (cadr de))
                         (align (if (> (caddr de) 8) (caddr de) 8))
                         (key (c-sanitize-label lbl)))
                    (if (eq? kind 'bss)
                        (let ((sz (if (> (cadddr de) 0) (cadddr de) 1)))
                          (add-seg! key align (make-bytevector sz 0) '()))
                        (let* ((dr-box (cons '() '()))
                               (bs (c99-flatten-data-chunks lbl (cdddr de) dr-box))
                               (bv (%wasm-bytes->bv bs))
                               (rels (map (lambda (rel)
                                            (let* ((tkey (c-sanitize-label (list-ref rel 2)))
                                                   (is-fn? (or (string-starts-with? tkey "proteus_fn_")
                                                               (string-starts-with? tkey ".L_lambda_")
                                                               (string-starts-with? tkey "proteus_L_lambda_")
                                                               (string-starts-with? tkey "proteus_ginit_"))))
                                              (list (if is-fn? 19 16)
                                                    (list-ref rel 1)
                                                    tkey
                                                    (if is-fn? 'func 'data)
                                                    (list-ref rel 3))))
                                          (reverse (car dr-box)))))
                          (add-seg! key align bv rels)))))
                data-entries)
      ;; 5. Static closures for top-level functions (24 bytes: tag=4195336, code=fn_table_idx, env=0)
      (for-each (lambda (entry)
                  (let* ((fn-name (car entry))
                         (fn-lbl (cdr entry))
                         (fn-key (c-sanitize-label fn-lbl))
                         (sc-name (string-append ".L_static_closure_" (sanitize-label-str (symbol->raw-name fn-name))))
                         (b (%wasm-make-buf)))
                    (%wasm-buf-u64-le! b 4195336)
                    (%wasm-buf-u64-le! b 0)
                    (%wasm-buf-u64-le! b 0)
                    (add-seg! sc-name 16 (%wasm-buf->bv b)
                              (list (list 19 8 fn-key 'func 0)))))
                top-fns-alist)
      (list (reverse (car segs-box)) name-ht (reverse (car seg-relocs-box))))))

(define (%wasm-local-sym-name? name)
  (or (string-starts-with? name ".L_")
      (string-starts-with? name "proteus_L_")))

(define (%wasm-opt-get opts key default-val)
  (let ((hit (assq key opts)))
    (if hit (cdr hit) default-val)))

(define (%wasm-obj-align-exp align)
  (cond
    ((<= align 1) 0)
    ((<= align 2) 1)
    ((<= align 4) 2)
    ((<= align 8) 3)
    (else 4)))

(define (%wasm-obj-emit-placeholder-imports rec fn-def-ht glb-def-ht)
  ;; Returns (list imp-sec-bv-or-#f undef-fn-index-ht undef-glb-index-ht)
  (let* ((syms (reverse (car (vector-ref rec 1))))
         (imp-bvs-box (cons '() '()))
         (ufn-ht (%wasm-ht-make))
         (uglb-ht (%wasm-ht-make))
         (nf-box (cons 0 '()))
         (ng-box (cons 0 '())))
    (for-each
     (lambda (s)
       (let ((kind (cadr s))
             (name (caddr s)))
         (cond
           ((and (eq? kind 'func) (not (%wasm-ht-get fn-def-ht name)))
            (let ((idx (car nf-box)))
              (set-car! nf-box (+ idx 1))
              (%wasm-ht-set! ufn-ht name idx)
              (set-car! imp-bvs-box
                        (cons (%wasm-encode-func-import "env" name *wasm-ty-v->v*)
                              (car imp-bvs-box)))))
           ((and (eq? kind 'global) (not (%wasm-ht-get glb-def-ht name)))
            (let ((idx (car ng-box)))
              (set-car! ng-box (+ idx 1))
              (%wasm-ht-set! uglb-ht name idx)
              (set-car! imp-bvs-box
                        (cons (%wasm-bv-concat-list
                               (list (%wasm-encode-name "env")
                                     (%wasm-encode-name name)
                                     (%wasm-bytes->bv '(#x03 #x7E #x01))))
                              (car imp-bvs-box))))))))
     syms)
    (let ((bvs (reverse (car imp-bvs-box))))
      (list (if (null? bvs) #f (%wasm-wrap-section 2 (%wasm-encode-vec bvs)))
            ufn-ht
            uglb-ht
            (car nf-box)
            (car ng-box)))))

(define (build-wasm32-obj-bv-opts prog opts)
  (let* ((weak-defs? (%wasm-opt-get opts 'weak-defs? #f))
         (is-module? (%wasm-opt-get opts 'module? #f))
         (host-mode (%wasm-opt-get opts 'host-mode 'wasm-js))
         (gc-enabled? (not (eq? (%wasm-opt-get opts 'gc-mode 'hybrid) 'none)))
         (needs-num? (%wasm-opt-get opts 'needs-numeric-tower? #f))
         (funcs-clause (assq '%lir-functions (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '()))
         (main-clause (assq '%lir-main (cdr prog)))
         (main-body (if main-clause (cdr (assq 'body (cdr main-clause))) '()))
         (data-clause (assq 'data (cdr prog)))
         (data-entries (if (and data-clause (pair? (cdr data-clause)) (list? (cadr data-clause))) (cadr data-clause) '()))
         (str-clause (assq 'strings (cdr prog)))
         (prog-strs (if (and str-clause (pair? (cdr str-clause))) (cadr str-clause) '()))
         (fn-syms (map cadr funcs))
         (data-syms (map cadr data-entries))
         (top-fns-alist (if (pair? *top-level-fns*) (reverse (car *top-level-fns*)) '()))
         (ginits-raw (wasm-ginit-table))
         (has-entry? (and (not is-module?) (pair? main-body)))
         ;; Relocatable symbol recorder: #(sym-ht rev-syms-box sym-cnt-box cur-relocs-box)
         (rec (vector (%wasm-ht-make) (cons '() '()) (cons 0 '()) (cons '() '())))
         (seg-pack (%wasm-obj-pack-segments prog-strs data-entries top-fns-alist rec))
         (segs (list-ref seg-pack 0))
         (data-name-ht (list-ref seg-pack 1))
         (seg-rel-specs (list-ref seg-pack 2))
         (fn-def-ht (%wasm-ht-make))
         (glb-def-ht (%wasm-ht-make))
         (gvars (%wasm-collect-global-vars funcs main-body))
         (helper-fns (make-vector 22 0))
         (code-bodies-box (cons '() '()))
         (code-relocs-box (cons '() '()))
         (func-type-idxs-box (cons '() '()))
         (entry-name (if has-entry? "__proteus_user_entry" #f))
         (module-has-exn?
          (or (%wasm-list-has-exn-inst? main-body)
              (let fl ((fs funcs))
                (and (pair? fs)
                     (let ((bc (assq 'body (cddr (car fs)))))
                       (or (and bc (%wasm-list-has-exn-inst? (cdr bc)))
                           (fl (cdr fs)))))))))
    ;; Register defined functions & globals in symbol recorder
    (for-each (lambda (fn)
                (let ((key (c-sanitize-label (cadr fn))))
                  (%wasm-ht-set! fn-def-ht key #t)
                  (%wasm-reloc-intern-sym! rec key 'func)))
              funcs)
    (if has-entry?
        (begin
          (%wasm-ht-set! fn-def-ht entry-name #t)
          (%wasm-reloc-intern-sym! rec entry-name 'func)))
    ;; Mark ONLY globals DEFINED in this TU (not external %global-ref references)
    (if (pair? *top-level-vars*)
        (for-each (lambda (v)
                    (let ((gname (mangle-gvar-label v)))
                      (%wasm-ht-set! glb-def-ht gname #t)
                      (%wasm-reloc-intern-sym! rec gname 'global)))
                  (car *top-level-vars*)))
    ;; Register ginit entries (ensures symbols exist even before code emit)
    (for-each (lambda (entry)
                (let* ((fn-name (car entry))
                       (gname (mangle-gvar-label fn-name))
                       (sc-name (string-append ".L_static_closure_" (sanitize-label-str (symbol->raw-name fn-name)))))
                  (%wasm-ht-set! glb-def-ht gname #t)
                  (%wasm-reloc-intern-sym! rec gname 'global)
                  (%wasm-reloc-intern-sym! rec sc-name 'data)))
              top-fns-alist)
    (for-each (lambda (gi)
                (%wasm-ht-set! glb-def-ht (car gi) #t)
                (%wasm-reloc-intern-sym! rec (car gi) 'global)
                (%wasm-reloc-intern-sym! rec (c-sanitize-label (cdr gi)) 'func))
              ginits-raw)

    ;; Emit LIR function bodies with per-body relocs
    (let ((fn-idx-local (cons 0 '())))
      (for-each
       (lambda (fn)
         (let* ((key (c-sanitize-label (cadr fn)))
                (raw-body (cdr (assq 'body (cddr fn))))
                (fn-has-h? (%wasm-list-has-handler-inst? raw-body))
                (fsize (%wasm-decl-frame-size fn))
                (flat (%wasm-flatten-insts raw-body))
                (part (%wasm-partition-blocks flat))
                (blocks (car part))
                (l2i (cadr part))
                (l2p (caddr part))
                (ctx (%wasm-make-ctx-reloc fn-def-ht (%wasm-ht-make) glb-def-ht data-name-ht
                                           helper-fns l2i l2p 'void fn-syms data-syms host-mode
                                           gc-enabled? #t fn-has-h? fsize #f rec))
                (fb (%wasm-make-buf)))
           (set-car! (vector-ref rec 3) '())
           (%wasm-emit-stackified-body! fb ctx blocks 'void)
           (let* ((body-bv (%wasm-buf->bv fb))
                  (locals-bv *wasm-std-locals-bv*)
                  (full-bv (%wasm-bv-concat-list (list locals-bv body-bv (%wasm-bytes->bv '(#x0B)))))
                  (wrapped (%wasm-bv-concat-list (list (%wasm-encode-uleb128 (bytevector-length full-bv)) full-bv)))
                  (hdr-skip (+ (bytevector-length (%wasm-encode-uleb128 (bytevector-length full-bv)))
                               (bytevector-length locals-bv))))
             (set-car! code-bodies-box (cons wrapped (car code-bodies-box)))
             (set-car! code-relocs-box
                       (cons (cons hdr-skip (reverse (car (vector-ref rec 3))))
                             (car code-relocs-box)))
             (set-car! func-type-idxs-box (cons *wasm-ty-v->v* (car func-type-idxs-box)))
             (%wasm-ht-set! fn-def-ht key (car fn-idx-local))
             (set-car! fn-idx-local (+ (car fn-idx-local) 1)))))
       funcs)

      ;; Optional user entry function (returns i64)
      (if has-entry?
          (let* ((main-has-h? (%wasm-list-has-handler-inst? main-body))
                 (msize (if main-clause (%wasm-decl-frame-size main-clause) 256))
                 (flat (%wasm-flatten-insts main-body))
                 (part (%wasm-partition-blocks flat))
                 (blocks (car part))
                 (l2i (cadr part))
                 (l2p (caddr part))
                 (ctx (%wasm-make-ctx-reloc fn-def-ht (%wasm-ht-make) glb-def-ht data-name-ht
                                            helper-fns l2i l2p 'i64-ret fn-syms data-syms host-mode
                                            gc-enabled? #t main-has-h? msize #f rec))
                 (mb (%wasm-make-buf)))
            (set-car! (vector-ref rec 3) '())
            (%wasm-emit-stackified-body! mb ctx blocks 'i64-ret)
            (let* ((body-bv (%wasm-buf->bv mb))
                   (locals-bv *wasm-std-locals-bv*)
                   (full-bv (%wasm-bv-concat-list (list locals-bv body-bv (%wasm-bytes->bv '(#x0B)))))
                   (wrapped (%wasm-bv-concat-list (list (%wasm-encode-uleb128 (bytevector-length full-bv)) full-bv)))
                   (hdr-skip (+ (bytevector-length (%wasm-encode-uleb128 (bytevector-length full-bv)))
                                (bytevector-length locals-bv))))
              (set-car! code-bodies-box (cons wrapped (car code-bodies-box)))
              (set-car! code-relocs-box
                        (cons (cons hdr-skip (reverse (car (vector-ref rec 3))))
                              (car code-relocs-box)))
              (set-car! func-type-idxs-box (cons *wasm-ty-v->i64* (car func-type-idxs-box)))
              (%wasm-ht-set! fn-def-ht entry-name (car fn-idx-local))
              (set-car! fn-idx-local (+ (car fn-idx-local) 1))))))

    ;; Assemble Section 1 (Type), 2 (Import), 3 (Function), 10 (Code), 11 (Data)
    (let* ((type-sec (%wasm-wrap-section
                      1 (%wasm-encode-vec
                         (list (%wasm-encode-functype '() '())
                               (%wasm-encode-functype '() '(#x7E))))))
           (imp-info (%wasm-obj-emit-placeholder-imports rec fn-def-ht glb-def-ht))
           (imp-sec (list-ref imp-info 0))
           (ufn-ht (list-ref imp-info 1))
           (uglb-ht (list-ref imp-info 2))
           (n-imp-fn (list-ref imp-info 3))
           (n-imp-glb (list-ref imp-info 4))
           (func-sec (%wasm-wrap-section
                      3 (%wasm-encode-vec
                         (map %wasm-encode-uleb128 (reverse (car func-type-idxs-box))))))
           ;; Build Code section & compute section-relative reloc offsets
           (bodies (reverse (car code-bodies-box)))
           (brelocs (reverse (car code-relocs-box)))
           (code-cnt-bv (%wasm-encode-uleb128 (length bodies)))
           (code-rel-all-box (cons '() '()))
           (code-sec
            (let ((pos-box (cons (bytevector-length code-cnt-bv) '())))
              (let loop ((bs bodies) (rs brelocs))
                (if (pair? bs)
                    (let* ((b (car bs))
                           (hdr-skip (caar rs))
                           (rlist (cdar rs))
                           (base (+ (car pos-box) hdr-skip)))
                      (for-each (lambda (r)
                                  (set-car! code-rel-all-box
                                            (cons (list (car r) (+ base (cadr r)) (caddr r) (cadddr r))
                                                  (car code-rel-all-box))))
                                rlist)
                      (set-car! pos-box (+ (car pos-box) (bytevector-length b)))
                      (loop (cdr bs) (cdr rs)))))
              (%wasm-wrap-section 10 (%wasm-bv-concat-list (cons code-cnt-bv bodies)))))
           ;; Build Data section & compute section-relative reloc offsets
           (data-cnt-bv (%wasm-encode-uleb128 (length segs)))
           (seg-base-ht (make-vector (length segs) 0))
           (data-parts-box (cons '() '()))
           (data-sec
            (if (null? segs)
                #f
                (let ((pos-box (cons (bytevector-length data-cnt-bv) '())))
                  (for-each
                   (lambda (seg)
                     (let* ((sidx (list-ref seg 0))
                            (bv (list-ref seg 3))
                            (hdr (%wasm-bv-concat-list
                                  (list (%wasm-bytes->bv '(#x00 #x41 #x00 #x0B))
                                        (%wasm-encode-uleb128 (bytevector-length bv)))))
                            (dstart (+ (car pos-box) (bytevector-length hdr))))
                       (vector-set! seg-base-ht sidx dstart)
                       (set-car! data-parts-box (cons bv (cons hdr (car data-parts-box))))
                       (set-car! pos-box (+ dstart (bytevector-length bv)))))
                   segs)
                  (%wasm-wrap-section
                   11 (%wasm-bv-concat-list
                       (cons data-cnt-bv (reverse (car data-parts-box))))))))
           (data-rel-all
            (map (lambda (rs)
                   (let ((sidx (list-ref rs 0))
                         (rt (list-ref rs 1))
                         (loff (list-ref rs 2))
                         (sym-i (list-ref rs 3))
                         (addend (list-ref rs 4)))
                     (list rt (+ (vector-ref seg-base-ht sidx) loff) sym-i addend)))
                 seg-rel-specs))
           ;; Build custom "linking" v2 section (WASM_SEGMENT_INFO + WASM_SYMBOL_TABLE)
           (linking-sec
            (let* ((seg-info-buf (%wasm-make-buf))
                   (_si (begin
                          (%wasm-buf-uleb! seg-info-buf (length segs))
                          (for-each (lambda (seg)
                                      (%wasm-buf-bv! seg-info-buf (%wasm-encode-name (list-ref seg 1)))
                                      (%wasm-buf-uleb! seg-info-buf (%wasm-obj-align-exp (list-ref seg 2)))
                                      (%wasm-buf-uleb! seg-info-buf 0))
                                    segs)))
                   (seg-info-bv (%wasm-buf->bv seg-info-buf))
                   (segs-vec (list->vector segs))
                   (syms (reverse (car (vector-ref rec 1))))
                   (symtab-buf (%wasm-make-buf))
                   (weak-flag (if weak-defs? 1 0))
                   (_st (begin
                          (%wasm-buf-uleb! symtab-buf (length syms))
                          (for-each
                           (lambda (s)
                             (let* ((kind (cadr s))
                                    (name (caddr s))
                                    (is-local? (%wasm-local-sym-name? name))
                                    (def-flags (+ weak-flag (if is-local? 2 0))))
                               (cond
                                 ((eq? kind 'func)
                                  (let ((def-i (%wasm-ht-get fn-def-ht name)))
                                    (%wasm-buf-u8! symtab-buf 0) ; SYMTAB_FUNCTION
                                    (if (integer? def-i)
                                        (begin
                                          (%wasm-buf-uleb! symtab-buf def-flags)
                                          (%wasm-buf-uleb! symtab-buf (+ n-imp-fn def-i))
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name)))
                                        (begin
                                          (%wasm-buf-uleb! symtab-buf 80) ; UNDEF (16) | EXPLICIT_NAME (64)
                                          (%wasm-buf-uleb! symtab-buf (%wasm-ht-get ufn-ht name))
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name))))))
                                 ((eq? kind 'global)
                                  (let ((def-i (%wasm-ht-get glb-def-ht name)))
                                    (%wasm-buf-u8! symtab-buf 2) ; SYMTAB_GLOBAL
                                    (if def-i
                                        (begin
                                          (%wasm-buf-uleb! symtab-buf def-flags)
                                          (%wasm-buf-uleb! symtab-buf n-imp-glb)
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name)))
                                        (begin
                                          (%wasm-buf-uleb! symtab-buf 80)
                                          (%wasm-buf-uleb! symtab-buf (%wasm-ht-get uglb-ht name))
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name))))))
                                 ((eq? kind 'data)
                                  (let ((d-i (%wasm-ht-get data-name-ht name)))
                                    (%wasm-buf-u8! symtab-buf 1) ; SYMTAB_DATA
                                    (if d-i
                                        (let ((seg (vector-ref segs-vec d-i)))
                                          (%wasm-buf-uleb! symtab-buf def-flags)
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name))
                                          (%wasm-buf-uleb! symtab-buf d-i)
                                          (%wasm-buf-uleb! symtab-buf 0)
                                          (%wasm-buf-uleb! symtab-buf (bytevector-length (list-ref seg 3))))
                                        (begin
                                          (%wasm-buf-uleb! symtab-buf 80)
                                          (%wasm-buf-bv! symtab-buf (%wasm-encode-name name)))))))))
                           syms)))
                   (symtab-bv (%wasm-buf->bv symtab-buf))
                   (lb (%wasm-make-buf)))
              (%wasm-buf-uleb! lb 2) ; linking version 2
              (if (> (length segs) 0)
                  (begin
                    (%wasm-buf-u8! lb 5)
                    (%wasm-buf-uleb! lb (bytevector-length seg-info-bv))
                    (%wasm-buf-bv! lb seg-info-bv)))
              (%wasm-buf-u8! lb 8)
              (%wasm-buf-uleb! lb (bytevector-length symtab-bv))
              (%wasm-buf-bv! lb symtab-bv)
              (%wasm-obj-wrap-custom "linking" (%wasm-buf->bv lb))))
           ;; Custom "reloc.CODE" & "reloc.DATA"
           (rel-code-list (reverse (car code-rel-all-box)))
           (reloc-code-sec (if (pair? rel-code-list)
                               (%wasm-obj-wrap-custom "reloc.CODE" (%wasm-obj-encode-reloc-sec 10 rel-code-list))
                               #f))
           (reloc-data-sec (if (pair? data-rel-all)
                               (%wasm-obj-wrap-custom "reloc.DATA" (%wasm-obj-encode-reloc-sec 11 data-rel-all))
                               #f))
           ;; Custom "proteus.symtab"
           (psym-sec
            (let ((syms (get-all-symbols))
                  (b (%wasm-make-buf)))
              (%wasm-buf-uleb! b (length syms))
              (for-each (lambda (sy)
                          (%wasm-buf-u64-le! b (cadr sy))
                          (%wasm-buf-bv! b (%wasm-encode-name (caddr sy))))
                        syms)
              (%wasm-obj-wrap-custom "proteus.symtab" (%wasm-buf->bv b))))
           ;; Custom "proteus.ginits"
           (pginit-sec
            (let ((b (%wasm-make-buf))
                  (sc-cnt (length top-fns-alist))
                  (gi-cnt (length ginits-raw)))
              (%wasm-buf-uleb! b (+ sc-cnt gi-cnt))
              (for-each (lambda (entry)
                          (let* ((fn-name (car entry))
                                 (gname (mangle-gvar-label fn-name))
                                 (sc-name (string-append ".L_static_closure_" (sanitize-label-str (symbol->raw-name fn-name)))))
                            (%wasm-buf-u8! b 0) ; kind=0: static closure
                            (%wasm-buf-uleb! b (%wasm-reloc-intern-sym! rec gname 'global))
                            (%wasm-buf-uleb! b (%wasm-reloc-intern-sym! rec sc-name 'data))))
                        top-fns-alist)
              (for-each (lambda (gi)
                          (%wasm-buf-u8! b 1) ; kind=1: init fn
                          (%wasm-buf-uleb! b (%wasm-reloc-intern-sym! rec (car gi) 'global))
                          (%wasm-buf-uleb! b (%wasm-reloc-intern-sym! rec (c-sanitize-label (cdr gi)) 'func)))
                        ginits-raw)
              (%wasm-obj-wrap-custom "proteus.ginits" (%wasm-buf->bv b))))
           ;; Custom "proteus.meta"
           (pmeta-sec
            (let ((b (%wasm-make-buf))
                  (flags (+ (if module-has-exn? 1 0)
                            (+ (if needs-num? 2 0)
                               (if has-entry? 4 0)))))
              (%wasm-buf-u8! b flags)
              (%wasm-buf-uleb! b (if has-entry? (%wasm-reloc-intern-sym! rec entry-name 'func) 0))
              (%wasm-obj-wrap-custom "proteus.meta" (%wasm-buf->bv b))))
           (parts-box (cons (list (%wasm-bytes->bv '(#x00 #x61 #x73 #x6D #x01 #x00 #x00 #x00))) '())))
      (let ((push! (lambda (x) (if x (set-car! parts-box (cons x (car parts-box)))))))
        (push! type-sec)
        (push! imp-sec)
        (push! func-sec)
        (push! code-sec)
        (push! data-sec)
        (push! linking-sec)
        (push! reloc-code-sec)
        (push! reloc-data-sec)
        (push! psym-sec)
        (push! pginit-sec)
        (push! pmeta-sec)
        (%wasm-bv-concat-list (reverse (car parts-box)))))))

(define (emit-wasm32-obj-file-opts! prog opts out-path)
  (let ((bv (build-wasm32-obj-bv-opts prog opts)))
    (elf64-write-binary-file! out-path bv)
    bv))

;;; -----------------------------------------------------------------------
;;; 7. Shared Runtime Shell Synthesizer (reused by wasm_linker.scm)
;;; -----------------------------------------------------------------------

(define (%wasm-build-runtime-shell-sections
         num-gvars live-fn-bvs live-fn-type-idxs live-fn-idx-ht
         addr-taken-list rodata-bv data-relocs symtab-addr symtab-count rodata-end
         entry-fn-key ginit-plan opts)
  ;; entry-fn-key: string or #f (Mode A)
  ;; ginit-plan: list of (kind . val) where:
  ;;   (0 . sc-addr+9) -> store global[gidx] = sc-addr+9 in scheme_entry
  ;;   (1 . fn-key)    -> call fn-key in scheme_entry
  ;;   Each item is (list kind gidx val)
  (let* ((host-mode (%wasm-opt-get opts 'host-mode 'standalone))
         (wasm-js? (eq? host-mode 'wasm-js))
         (gc-mode (%wasm-opt-get opts 'gc-mode 'hybrid))
         (export-specs (%wasm-opt-get opts 'export-specs '()))
         (mod-name (%c-export-sanitize-ident (%wasm-opt-get opts 'mod-name "user_mod")))
         (lib-mode? (pair? export-specs))
         (gc-enabled? (and (not (eq? gc-mode 'none)) (not lib-mode?)))
         (enosys-unknown? (eq? gc-mode 'hybrid))
         (num-imports (if wasm-js? 4 0))
         (wasm-heap-base (%wasm-align-up rodata-end 65536))
         (scheme-heap-base (+ wasm-heap-base *wasm-heap-size*))
         (initial-end (if gc-enabled? scheme-heap-base (+ scheme-heap-base 1703936)))
         (initial-pages (let ((p (quotient (+ initial-end 65535) 65536)))
                          (if (> p *wasm-initial-pages*) p *wasm-initial-pages*)))
         (scheme-heap-limit (* initial-pages 65536))
         (type-bvs-box (cons '() '()))
         (type-cnt-box (cons 0 '()))
         (fn-type-idxs-box (cons '() '()))
         (code-bvs-box (cons '() '()))
         (exports-box (cons '() '()))
         (next-fidx-box (cons num-imports '()))
         (add-type!
          (lambda (params results)
            (let ((idx (car type-cnt-box)))
              (set-car! type-cnt-box (+ idx 1))
              (set-car! type-bvs-box (cons (%wasm-encode-functype params results) (car type-bvs-box)))
              idx)))
         (reg-fn!
          (lambda (type-idx)
            (let ((idx (car next-fidx-box)))
              (set-car! next-fidx-box (+ idx 1))
              (set-car! fn-type-idxs-box (cons type-idx (car fn-type-idxs-box)))
              idx)))
         (add-export!
          (lambda (name kind idx)
            (set-car! exports-box (cons (list name kind idx) (car exports-box))))))
    ;; Fixed types 0..13
    (add-type! '() '())
    (add-type! '() '(#x7E))
    (add-type! '(#x7F) '(#x7F))
    (add-type! '() '(#x7F))
    (add-type! '(#x7F #x7E) '(#x7F))
    (add-type! '(#x7F #x7F #x7E) '(#x7F))
    (add-type! '(#x7F) '())
    (add-type! '(#x7F #x7F #x7F) '())
    (add-type! '(#x7E #x7E) '(#x7E))
    (if (or wasm-js? gc-enabled?)
        (begin
          (add-type! '(#x7F #x7F #x7F) '(#x7F))
          (add-type! '(#x7F #x7F #x7F #x7F) '(#x7F))
          (add-type! '(#x7E #x7E #x7E #x7E) '(#x7E))
          (add-type! '(#x7E) '(#x7E))
          (add-type! '(#x7E) '())))
    (let* ((f-host-write (if wasm-js? 0 #f))
           (f-host-read  (if wasm-js? 1 #f))
           (f-host-clock (if wasm-js? 2 #f))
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
           (f-syscall    (if wasm-js? (reg-fn! *wasm-ty-4i64->i64*) #f))
           (f-grow-pages (if gc-enabled? (reg-fn! *wasm-ty-i32->i32*) #f))
           (f-gc-init    (if gc-enabled? (reg-fn! *wasm-ty-v->v*) #f))
           (f-copy-heap  (if gc-enabled? (reg-fn! *wasm-ty-i64->i64*) #f))
           (f-gc-collect (if gc-enabled? (reg-fn! *wasm-ty-i64->v*) #f))
           (f-slow-neg   (reg-fn! *wasm-ty-v->v*))
           (slow-fidxs
            (let loop ((ns *wasm-stdlib-num-fns*) (acc '()))
              (if (null? ns)
                  (reverse acc)
                  (let* ((nm (car ns))
                         (i8 (reg-fn! *wasm-ty-v->v*))
                         (i16 (reg-fn! *wasm-ty-v->v*)))
                    (loop (cdr ns) (cons (list nm i8 i16) acc))))))
           (f-recl (if (and gc-enabled?
                            (let ((hit (%wasm-ht-get live-fn-idx-ht "proteus_fn_gc_reclaim_if_over_excl")))
                              (or (not hit) (= hit (car next-fidx-box)))))
                       (reg-fn! *wasm-ty-v->v*)
                       #f))
           (user-fn-base (car next-fidx-box)))
      ;; Register live user/stdlib functions
      (for-each (lambda (ty) (reg-fn! ty)) live-fn-type-idxs)
      ;; Build helper bodies in exact order
      (set-car! code-bvs-box (cons (%wasm-build-trap-body) (car code-bvs-box)))
      (set-car! code-bvs-box (cons (%wasm-build-memcpy-body) (car code-bvs-box)))
      (set-car! code-bvs-box (cons (%wasm-build-alloc-bump-body f-gc-collect) (car code-bvs-box)))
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
            (set-car! code-bvs-box (cons (%wasm-build-peek-char-body f-host-read) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-syscall-body f-host-write f-host-read f-host-clock f-flush enosys-unknown?) (car code-bvs-box)))))
      (if gc-enabled?
          (begin
            (set-car! code-bvs-box (cons (%wasm-build-grow-pages-body) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-gc-init-body f-grow-pages) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-copy-if-heap-body f-memcpy) (car code-bvs-box)))
            (set-car! code-bvs-box (cons (%wasm-build-gc-collect-body f-copy-heap f-grow-pages num-gvars) (car code-bvs-box)))))
      ;; Slow-path trampolines (route to live target if present, else f-trap)
      (let ((neg-hit (%wasm-ht-get live-fn-idx-ht "proteus_fn_num_")))
        (set-car! code-bvs-box
                  (cons (if neg-hit (%wasm-build-slow-neg-body neg-hit) (%wasm-build-trap-body))
                        (car code-bvs-box))))
      (for-each (lambda (sp)
                  (let ((thit (%wasm-ht-get live-fn-idx-ht (car sp))))
                    (set-car! code-bvs-box
                              (cons (if thit (%wasm-build-slow-bin-body thit 8) (%wasm-build-trap-body))
                                    (car code-bvs-box)))
                    (set-car! code-bvs-box
                              (cons (if thit (%wasm-build-slow-bin-body thit 16) (%wasm-build-trap-body))
                                    (car code-bvs-box)))))
                slow-fidxs)
      (if f-recl
          (set-car! code-bvs-box (cons (%wasm-build-gc-reclaim-if-over-body f-gc-collect) (car code-bvs-box))))
      ;; Append already-patched live function bodies
      (for-each (lambda (bv) (set-car! code-bvs-box (cons bv (car code-bvs-box)))) live-fn-bvs)

      ;; Synthesize scheme_entry / exports
      (add-export! "memory" #x02 0)
      (let ((f-entry (reg-fn! *wasm-ty-v->i64*))
            (mb (%wasm-make-buf)))
        (if gc-enabled?
            (begin
              (%wasm-emit-gget! mb *wasm-g-from-space*)
              (%wasm-buf-u8! mb #x50)
              (%wasm-buf-u8! mb #x04) (%wasm-buf-u8! mb #x40)
              (%wasm-emit-call! mb f-gc-init)
              (%wasm-buf-u8! mb #x0B))
            (begin
              (%wasm-emit-i64-const! mb scheme-heap-base)
              (%wasm-emit-gset! mb *wasm-g-hp*)
              (%wasm-emit-i64-const! mb scheme-heap-limit)
              (%wasm-emit-gset! mb *wasm-g-hlim*)))
        (%wasm-emit-i64-const! mb *wasm-stack-top*)
        (%wasm-emit-gset! mb *wasm-g-sp*)
        (%wasm-emit-i64-const! mb 0)
        (%wasm-emit-gset! mb *wasm-g-handler-chain*)
        (%wasm-emit-i32-const! mb 0)
        (%wasm-emit-gset! mb *wasm-g-exn-active*)
        (%wasm-emit-i32-const! mb *wasm-rt-symtab-bounds*)
        (%wasm-emit-i64-const! mb symtab-addr)
        (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00)
        (%wasm-emit-i32-const! mb (+ *wasm-rt-symtab-bounds* 8))
        (%wasm-emit-i64-const! mb symtab-count)
        (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00)
        ;; Patch static/data relocations in linear memory
        (for-each (lambda (rel)
                    (%wasm-emit-i32-const! mb (list-ref rel 0))
                    (%wasm-emit-i64-const! mb (list-ref rel 1))
                    (%wasm-buf-u8! mb #x37) (%wasm-buf-u8! mb #x00) (%wasm-buf-u8! mb #x00))
                  data-relocs)
        ;; Initialize live globals (kind=0 static closure ptr, kind=1 ginit fn call)
        (for-each (lambda (gi)
                    (let ((k (list-ref gi 0))
                          (gidx (list-ref gi 1))
                          (val (list-ref gi 2)))
                      (if (= k 0)
                          (begin
                            (%wasm-emit-i64-const! mb val)
                            (%wasm-emit-gset! mb gidx))
                          (%wasm-emit-call! mb val))))
                  ginit-plan)
        (if entry-fn-key
            (let ((ef (%wasm-ht-get live-fn-idx-ht entry-fn-key)))
              (if ef
                  (%wasm-emit-call! mb ef)
                  (%wasm-emit-i64-const! mb *wasm-val-void*)))
            (%wasm-emit-i64-const! mb *wasm-val-void*))
        (set-car! code-bvs-box
                  (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv mb))
                        (car code-bvs-box)))
        (if lib-mode?
            (let* ((f-wa   (reg-fn! *wasm-ty-i32->i32*))
                   (f-wr   (reg-fn! *wasm-ty-v->v*))
                   (f-csz  (reg-fn! *wasm-ty-v->i32*))
                   (f-ccr  (reg-fn! *wasm-ty-i32i64->i32*))
                   (f-cis  (reg-fn! *wasm-ty-i32i32i64->i32*))
                   (f-crst (reg-fn! *wasm-ty-i32->v*))
                   (f-cdst (reg-fn! *wasm-ty-i32->v*))
                   (f-cerr (reg-fn! *wasm-ty-i32->i32*)))
              (set-car! code-bvs-box (cons (%wasm-build-wasm-alloc-body wasm-heap-base) (car code-bvs-box)))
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
                        (t-key (c-sanitize-label (mangle-fn-label fn-sym)))
                        (t-fidx (or (%wasm-ht-get live-fn-idx-ht t-key) f-trap))
                        (exp-name (string-append mod-name "_" (%c-export-sanitize-ident fn-sym))))
                   (set-car! code-bvs-box
                             (cons (%wasm-build-export-wrapper-body sp t-fidx f-memcpy)
                                   (car code-bvs-box)))
                   (add-export! exp-name #x00 w-fidx)))
               export-specs))
            (let* ((f-sentry (if wasm-js?
                                 (let ((fs (reg-fn! *wasm-ty-v->i64*))
                                       (sb (%wasm-make-buf)))
                                   (%wasm-emit-call! sb f-entry)
                                   (%wasm-emit-lset! sb 0)
                                   (%wasm-emit-call! sb f-flush)
                                   (%wasm-emit-lget! sb 0)
                                   (set-car! code-bvs-box
                                             (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv sb))
                                                   (car code-bvs-box)))
                                   fs)
                                 f-entry))
                   (f-pmain (reg-fn! *wasm-ty-v->i64*))
                   (pb (%wasm-make-buf)))
              (%wasm-emit-call! pb f-sentry)
              (%wasm-emit-lset! pb 0)
              (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 3) (%wasm-buf-u8! pb #x83) (%wasm-buf-u8! pb #x50)
              (%wasm-buf-u8! pb #x04) (%wasm-buf-u8! pb #x7E)
              (%wasm-emit-lget! pb 0) (%wasm-emit-i64-const! pb 2) (%wasm-buf-u8! pb #x87)
              (%wasm-buf-u8! pb #x05)
              (%wasm-emit-lget! pb 0)
              (%wasm-buf-u8! pb #x0B)
              (set-car! code-bvs-box
                        (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '((1 . #x7E))) (%wasm-buf->bv pb))
                              (car code-bvs-box)))
              (add-export! "scheme_entry" #x00 f-sentry)
              (add-export! "proteus_main" #x00 f-pmain)
              (if wasm-js?
                  (let ((pf (or (%wasm-ht-get live-fn-idx-ht "proteus_fn_write")
                                (%wasm-ht-get live-fn-idx-ht "proteus_fn_display"))))
                    (if pf
                        (let ((f-pv (reg-fn! *wasm-ty-i64->v*))
                              (vb (%wasm-make-buf)))
                          (%wasm-emit-lget! vb 0)
                          (%wasm-emit-gset! vb *wasm-g-arg0*)
                          (%wasm-emit-i64-const! vb 4)
                          (%wasm-emit-gset! vb *wasm-g-ret*)
                          (%wasm-emit-i64-const! vb 0)
                          (%wasm-emit-gset! vb *wasm-g-env*)
                          (%wasm-emit-call! vb pf)
                          (%wasm-emit-call! vb f-flush)
                          (set-car! code-bvs-box
                                    (cons (%wasm-wrap-func-body (%wasm-encode-locals-list '()) (%wasm-buf->bv vb))
                                          (car code-bvs-box)))
                          (add-export! "proteus_print_val" #x00 f-pv)))))))

        ;; Emit canonical Wasm module sections
        (let* ((type-sec (%wasm-wrap-section 1 (%wasm-encode-vec (reverse (car type-bvs-box)))))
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
               (tbl-entries (cons f-trap addr-taken-list))
               (tbl-sec (%wasm-wrap-section
                         4 (%wasm-bv-concat-list
                            (list (%wasm-bytes->bv '(#x01 #x70 #x00))
                                  (%wasm-encode-uleb128 (length tbl-entries))))))
               (mem-sec (%wasm-wrap-section
                         5 (%wasm-bv-concat-list
                            (list (%wasm-bytes->bv '(#x01 #x00))
                                  (%wasm-encode-uleb128 initial-pages)))))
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
                 (let gloop ((i 0) (acc '()))
                   (if (= i 15) (reverse acc) (gloop (+ i 1) (cons (mk-g #x7E init-i64-0) acc))))
                 (append
                  (list (mk-g #x7E init-sp)
                        (mk-g #x7E init-i64-0)
                        (mk-g #x7E init-i64-0)
                        (mk-g #x7F init-i32-0)
                        (mk-g #x7F init-i32-0)
                        (mk-g #x7E init-i64-1))
                  (append
                   (let floop ((i 0) (acc '()))
                     (if (= i 16) (reverse acc) (floop (+ i 1) (cons (mk-g #x7C init-f64-0) acc))))
                   (append
                    (list (mk-g #x7E init-i64-0)
                          (mk-g #x7E init-i64-0)
                          (mk-g #x7E init-i64-0)
                          (mk-g #x7E init-i64-0)
                          (mk-g #x7E init-i64-0)
                          (mk-g #x7E init-i64-0)
                          (mk-g #x7F init-i32-0)
                          (mk-g #x7E init-i64-0))
                    (let uloop ((i 0) (acc '()))
                      (if (= i num-gvars) (reverse acc) (uloop (+ i 1) (cons (mk-g #x7E init-i64-0) acc)))))))))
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
                                    (map %wasm-encode-uleb128 tbl-entries))))))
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
             data-secs))))))))

(define (%wasm-compute-rt-helper-fidxs wasm-js? gc-enabled? has-recl?)
  ;; Returns (list helper-ht user-fn-base) matching %wasm-build-runtime-shell-sections
  (let* ((num-imports (if wasm-js? 4 0))
         (idx-box (cons num-imports '()))
         (ht (%wasm-ht-make))
         (next! (lambda () (let ((i (car idx-box))) (set-car! idx-box (+ i 1)) i))))
    (%wasm-ht-set! ht "__proteus_rt_trap" (next!))
    (%wasm-ht-set! ht "__proteus_rt_memcpy" (next!))
    (%wasm-ht-set! ht "__proteus_rt_alloc_bump" (next!))
    (%wasm-ht-set! ht "__proteus_rt_add_ovf" (next!))
    (%wasm-ht-set! ht "__proteus_rt_sub_ovf" (next!))
    (%wasm-ht-set! ht "__proteus_rt_mul_ovf" (next!))
    (if wasm-js?
        (begin
          (next!) ; emit-byte
          (%wasm-ht-set! ht "__proteus_rt_flush" (next!))
          (%wasm-ht-set! ht "__proteus_rt_flush_stderr" (next!))
          (%wasm-ht-set! ht "__proteus_rt_write_char" (next!))
          (%wasm-ht-set! ht "__proteus_rt_write_string" (next!))
          (%wasm-ht-set! ht "__proteus_rt_read_char" (next!))
          (%wasm-ht-set! ht "__proteus_rt_peek_char" (next!))
          (%wasm-ht-set! ht "__proteus_rt_syscall" (next!))))
    (if gc-enabled?
        (begin
          (next!) ; grow-pages
          (next!) ; gc-init
          (next!) ; copy-heap
          (%wasm-ht-set! ht "__proteus_rt_gc_collect" (next!))))
    (%wasm-ht-set! ht "__proteus_slow_neg" (next!))
    (for-each (lambda (nm)
                (%wasm-ht-set! ht (string-append "__proteus_slow_" nm "_a8") (next!))
                (%wasm-ht-set! ht (string-append "__proteus_slow_" nm "_a16") (next!)))
              *wasm-stdlib-num-fns*)
    (if has-recl?
        (%wasm-ht-set! ht "proteus_fn_gc_reclaim_if_over_excl" (next!)))
    (list ht (car idx-box))))
