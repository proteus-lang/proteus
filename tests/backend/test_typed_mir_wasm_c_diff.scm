;;; =======================================================================
;;; Typed L_mir_ssa -> Wasm32 (MVP & SIMD128) / Portable C / x86-64 / VM
;;; Differential Oracle & Structural Codegen Test Suite (Issue #1392)
;;;
;;; Conforms strictly to Proteus self-hosting Scheme subset (lint_sexpr):
;;;   - Binary + and * only
;;;   - No first-class car / cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Typed L_mir_ssa Wasm32/C Lowering Suite (#1392)\n")
(display "=======================================================\n")

(define *tm-total* (cons 0 '()))
(define *tm-passed* (cons 0 '()))

(define (tm-assert name cond)
  (set-car! *tm-total* (+ (car *tm-total*) 1))
  (if cond
      (begin
        (set-car! *tm-passed* (+ (car *tm-passed*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (display "  [FAIL] ") (display name) (newline)
        (error "test_typed_mir_wasm_c_diff assertion failed" name))))

(define (tm-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (if (> nl hl)
        #f
        (let ((limit (- hl nl)))
          (let loop ((i 0))
            (cond
              ((> i limit) #f)
              ((string=? (substring hay i (+ i nl)) needle) #t)
              (else (loop (+ i 1)))))))))

(define (tm-extract-c-fn src marker)
  (let* ((ml (string-length marker))
         (sl (string-length src)))
    (let find ((i 0))
      (cond
        ((> (+ i ml) sl) src)
        ((string=? (substring src i (+ i ml)) marker)
         (let find-end ((j (+ i ml)))
           (cond
             ((> (+ j 2) sl) (substring src i sl))
             ((string=? (substring src j (+ j 2)) "\n}")
              (substring src i (+ j 2)))
             (else (find-end (+ j 1))))))
        (else (find (+ i 1)))))))

(define (tm-extract-func6-wat wat)
  (let* ((marker "(func (;6;)")
         (ml (string-length marker))
         (wl (string-length wat)))
    (let find ((i 0))
      (cond
        ((> (+ i ml) wl) wat)
        ((string=? (substring wat i (+ i ml)) marker)
         (let find-end ((j (+ i ml)))
           (cond
             ((> (+ j 6) wl) (substring wat i wl))
             ((string=? (substring wat j (+ j 6)) "(func ")
              (substring wat i j))
             (else (find-end (+ j 1))))))
        (else (find (+ i 1)))))))

(define (tm-capture-lines thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*)))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (let ((err-box (cons #f '())))
      (guard (ex (else (set-car! err-box ex)))
        (thunk))
      (set-emit-line-sink! prev)
      (if (car err-box)
          (raise (car err-box))
          (reverse (car lines))))))

(define (tm-lines->string lines)
  (let ((p (open-output-string)))
    (let loop ((ls lines))
      (if (pair? ls)
          (begin
            (write-string (car ls) p)
            (write-char #\newline p)
            (loop (cdr ls)))))
    (get-output-string p)))

(define (tm-write-text path text)
  (let ((p (open-output-file path)))
    (write-string text p)
    (close-output-port p)))

(define (tm-write-bv path bv)
  (let ((p (open-binary-output-file path)))
    (write-bytevector bv p)
    (close-output-port p)))

(define (tm-expect-error name thunk)
  (let ((prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-diag compiler-diagnostic-report)
        (failed? (cons #f '())))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (set! compiler-diagnostic-report
          (lambda (msg val)
            (set-car! *compiler-in-error* #f)
            (raise (list 'compiler-error msg val))))
    (guard (ex (else (set-car! failed? #t)))
      (thunk))
    (set-car! *compiler-abort-on-error* prev-abort)
    (set-car! *compiler-suppress-diagnostics* prev-suppress)
    (set! compiler-diagnostic-report prev-diag)
    (set-car! *compiler-in-error* #f)
    (tm-assert name (car failed?))))

(define (tm-emit-case! out-dir cid prog c-tu?)
  (let ((base (string-append out-dir "/" cid))
        (gc-mode (if c-tu? 'c-tu 'none)))
    (display "  [EMIT] ") (display cid) (newline)
    ;; 1. Reference LIR VM
    (let* ((vm-res (c99-eval-lir-program-checked prog 2000000))
           (vm-val (if (eq? (car vm-res) 'ok) (cadr vm-res) (error "LIR VM failed" (list cid vm-res))))
           (vm-u64 (lir-sem-u64 vm-val)))
      (tm-write-text (string-append base ".vm.out") (string-append (number->string vm-u64) "\n"))
      ;; 2. Typed Wasm32 MVP
      (disable-wasm-simd!)
      (let* ((mvp-bv (build-wasm32-module-bv-opts prog 'none 'standalone))
             (mvp-wat (wasm32-bv->wat-string mvp-bv)))
        (tm-write-bv (string-append base ".mvp.wasm") mvp-bv)
        (tm-write-text (string-append base ".mvp.wat") mvp-wat)
        ;; 3. Typed Wasm32 SIMD128 (opt-in)
        (enable-wasm-simd!)
        (let* ((simd-bv (guard (ex (else (disable-wasm-simd!) (raise ex)))
                          (build-wasm32-module-bv-opts prog 'none 'standalone)))
               (simd-wat (guard (ex (else (disable-wasm-simd!) (raise ex)))
                           (wasm32-bv->wat-string simd-bv))))
          (disable-wasm-simd!)
          (tm-write-bv (string-append base ".simd.wasm") simd-bv)
          (tm-write-text (string-append base ".simd.wat") simd-wat)
          ;; 4. Typed Portable C
          (let* ((c-lines (tm-capture-lines (lambda () (emit-c prog gc-mode))))
                 (c-src (tm-lines->string c-lines)))
            (tm-write-text (string-append base ".c") c-src)
            ;; 5. x86-64 via lower-mir-ssa-to-mach-lir
            (let* ((mach-lir (lower-mir-ssa-to-mach-lir prog))
                   (x86-lines (tm-capture-lines (lambda () (emit-x86-64 mach-lir gc-mode))))
                   (x86-src (tm-lines->string x86-lines)))
              (tm-write-text (string-append base ".x86.s") x86-src)
              (list mvp-wat simd-wat c-src vm-u64))))))))

;; Helper to build a single-function typed LIR program whose main calls fn_sym
(define (tm-make-prog fn-sym body frame-size)
  (list '%lir-program
        (list '%lir-functions
              (lir-make-function fn-sym '() frame-size body))
        (list '%lir-main
              (list 'frame-size 64)
              (cons 'body (list (list '%direct-call fn-sym 0)
                                '(%return))))))

;;; -----------------------------------------------------------------------
;;; Out-dir from env
;;; -----------------------------------------------------------------------
(define *tm-out-dir* (get-environment-variable "PROTEUS_TYPED_MIR_OUT_DIR"))
(if (not (and (string? *tm-out-dir*) (> (string-length *tm-out-dir*) 0)))
    (set! *tm-out-dir* "build/typed_mir_wasm_c_diff"))

;;; -----------------------------------------------------------------------
;;; Case 1: Integer & Narrow-Width Typed Locals (with signed i32 wrap)
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Integer & Narrow-Width Typed Locals ---\n")
(let* ((prog
        (tm-make-prog
         'tm_int_wrap_narrow
         '((%mov (%reg ptr p_buf) %sp)
           (%add (%reg ptr p_buf) -64)
           (%mov (%reg i32 a) 2147483647)
           (%add (%reg i32 a) 1)            ; wraps to -2147483648 (UB-safe)
           (%store-typed i32 (%reg ptr p_buf) 0 (%reg i32 a))
           (%load-typed i32 (%reg i32 a2) (%reg ptr p_buf) 0)
           (%sext i32 (%reg i64 s_wrap) (%reg i32 a2))
           (%mov (%reg u32 u) 4000000000)
           (%add (%reg u32 u) 500000000)
           (%zext u32 (%reg u64 u_ext) (%reg u32 u))
           (%mov (%reg i8 b8) -5)
           (%store-typed i8 (%reg ptr p_buf) 8 (%reg i8 b8))
           (%load-typed i8 (%reg i8 b8l) (%reg ptr p_buf) 8)
           (%sext i8 (%reg i64 b8s) (%reg i8 b8l))
           (%mov (%reg u16 h16) 65530)
           (%add (%reg u16 h16) 10)
           (%zext u16 (%reg u64 h16z) (%reg u16 h16))
           (%mov (%reg bool fl) 1)
           (%zext bool (%reg u64 flz) (%reg bool fl))
           (%mov (%reg i32 shv) -16)
           (%sar (%reg i32 shv) 2)
           (%shl (%reg i32 shv) 1)
           (%sext i32 (%reg i64 sh_ext) (%reg i32 shv))
           (%mov (%reg u32 lsh) 128)
           (%shr (%reg u32 lsh) 3)
           (%bit-xor (%reg u32 lsh) 15)
           (%zext u32 (%reg u64 lsh_ext) (%reg u32 lsh))
           (%mov (%reg i64 acc) (%reg i64 s_wrap))
           (%bit-xor (%reg i64 acc) (%reg u64 u_ext))
           (%add (%reg i64 acc) (%reg i64 b8s))
           (%add (%reg i64 acc) (%reg u64 h16z))
           (%add (%reg i64 acc) (%reg u64 flz))
           (%add (%reg i64 acc) (%reg i64 sh_ext))
           (%add (%reg i64 acc) (%reg u64 lsh_ext))
           (%mov %ret (%reg i64 acc))
           (%return))
         128))
       (res (tm-emit-case! *tm-out-dir* "int_wrap_narrow" prog #f))
       (mvp-wat (list-ref res 0))
       (c-src (list-ref res 2)))
  (tm-assert "1.1 Wasm MVP emits native i32 locals" (tm-str-contains? mvp-wat "(local i32 i32 i32"))
  (tm-assert "1.2 Wasm MVP emits native i32.add" (tm-str-contains? mvp-wat "i32.add"))
  (tm-assert "1.3 Wasm MVP emits native i32.load/store"
             (and (tm-str-contains? mvp-wat "i32.load")
                  (tm-str-contains? mvp-wat "i32.store")))
  (tm-assert "1.4 Portable C emits int32_t / uint32_t / int8_t / uint16_t locals"
             (and (tm-str-contains? c-src "int32_t v_a = 0;")
                  (tm-str-contains? c-src "uint32_t v_u = 0;")
                  (tm-str-contains? c-src "int8_t v_b8 = 0;")
                  (tm-str-contains? c-src "uint16_t v_h16 = 0;")))
  (tm-assert "1.5 Portable C wraps signed i32 add via uint32_t (UB-safe)"
             (tm-str-contains? c-src "(int32_t)((uint32_t)v_a + (uint32_t)(1LL))")))

;;; -----------------------------------------------------------------------
;;; Case 2: Float f32 / f64 Typed Locals & Comparisons
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Float f32/f64 Typed Locals ---\n")
(let* ((prog
        (tm-make-prog
         'tm_float_f32_f64
         '((%mov (%reg ptr p_fp) %sp)
           (%add (%reg ptr p_fp) -64)
           (%mov (%reg i32 n1) 3)
           (%mov (%reg i32 n2) 2)
           (%sitofp (%reg f32 fx) (%reg i32 n1))
           (%sitofp (%reg f32 fy) (%reg i32 n2))
           (%fdiv (%reg f32 fx) (%reg f32 fy))      ; 1.5f
           (%store-typed f32 (%reg ptr p_fp) 0 (%reg f32 fx))
           (%load-typed f32 (%reg f32 fx2) (%reg ptr p_fp) 0)
           (%fadd (%reg f32 fx2) (%reg f32 fy))     ; 3.5f
           (%fmul (%reg f32 fx2) (%reg f32 fy))     ; 7.0f
           (%fneg f32 (%reg f32 fneg) (%reg f32 fx2)) ; -7.0f
           (%fpext f64 (%reg f64 fd) (%reg f32 fneg))
           (%fneg f64 (%reg f64 fd2) (%reg f64 fd)) ; 7.0
           (%sitofp (%reg f64 fthree) (%reg i32 n1))
           (%fadd (%reg f64 fd2) (%reg f64 fthree)) ; 10.0
           (%fsub (%reg f64 fd2) (%reg f64 fthree)) ; 7.0
           (%fcmp-olt (%reg i32 cmp1) (%reg f32 fx) (%reg f32 fy)) ; 1.5 < 2.0 => 1
           (%fcmp-oeq (%reg i32 cmp2) (%reg f64 fd2) (%reg f64 fd2)) ; 7 == 7 => 1
           (%fptosi (%reg i32 ri) (%reg f64 fd2))
           (%add (%reg i32 ri) (%reg i32 cmp1))
           (%add (%reg i32 ri) (%reg i32 cmp2))
           (%sext i32 (%reg i64 r64) (%reg i32 ri))
           (%mov %ret (%reg i64 r64))
           (%return))
         128))
       (res (tm-emit-case! *tm-out-dir* "float_f32_f64" prog #f))
       (mvp-wat (list-ref res 0))
       (c-src (list-ref res 2)))
  (tm-assert "2.1 Wasm MVP emits native f32 and f64 locals"
             (and (tm-str-contains? mvp-wat "(local f32")
                  (tm-str-contains? mvp-wat "(local f64")))
  (tm-assert "2.2 Wasm MVP emits native f32.add/mul/div/load/store"
             (and (tm-str-contains? mvp-wat "f32.add")
                  (tm-str-contains? mvp-wat "f32.mul")
                  (tm-str-contains? mvp-wat "f32.div")
                  (tm-str-contains? mvp-wat "f32.load")
                  (tm-str-contains? mvp-wat "f32.store")))
  (tm-assert "2.3 Portable C emits float and double locals cleanly"
             (and (tm-str-contains? c-src "float v_fx = 0.0f;")
                  (tm-str-contains? c-src "double v_fd = 0.0;")
                  (tm-str-contains? c-src "v_fx2 += v_fy;"))))

;;; -----------------------------------------------------------------------
;;; Case 3: Typed %block Parameter Parallel Copy & Cycle Swap
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Typed %block Parameter Cycle Swap ---\n")
(let* ((prog
        (tm-make-prog
         'tm_block_param_cycle
         '((%mov (%reg i32 i0) 0)
           (%mov (%reg i32 a0) 1)
           (%mov (%reg i32 b0) 2)
           (%mov (%reg i64 acc0) 0)
           (%jump L_loop ((%reg i32 i0) (%reg i32 a0) (%reg i32 b0) (%reg i64 acc0)))
           (%block L_loop ((%reg i32 li) (%reg i32 la) (%reg i32 lb) (%reg i64 lacc))
             (%cmp (%reg i32 li) 10)
             (%jump-cond jge L_done)
             (%mov (%reg i32 ni) (%reg i32 li))
             (%add (%reg i32 ni) 1)
             (%sext i32 (%reg i64 ax) (%reg i32 la))
             (%mov (%reg i64 nacc) (%reg i64 lacc))
             (%add (%reg i64 nacc) (%reg i64 ax))
             ;; Cyclic swap (la, lb) <- (lb, la)
             (%jump L_loop ((%reg i32 ni) (%reg i32 lb) (%reg i32 la) (%reg i64 nacc))))
           (%block L_done ()
             (%mov %ret (%reg i64 lacc))
             (%return)))
         64))
       (res (tm-emit-case! *tm-out-dir* "block_param_cycle" prog #f))
       (mvp-wat (list-ref res 0))
       (c-src (list-ref res 2)))
  (let ((f6-wat (tm-extract-func6-wat mvp-wat)))
    (tm-assert "3.1 Wasm MVP emits cycle-safe stack parallel copy without %sp spill"
               (and (tm-str-contains? f6-wat "i32.add")
                    (not (tm-str-contains? f6-wat "global.set 15"))
                    (not (tm-str-contains? f6-wat "i64.store")))))
  (tm-assert "3.2 Portable C emits typed _pc_ parallel copy block"
             (and (tm-str-contains? c-src "int32_t _pc_")
                  (tm-str-contains? c-src "int64_t _pc_"))))

;;; -----------------------------------------------------------------------
;;; Case 4: Two Simultaneous Virtual v128 Locals (MVP pair & SIMD128)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Virtual v128 SIMD Locals (MVP & SIMD128) ---\n")
(let* ((prog
        (tm-make-prog
         'tm_v128_simd_pair
         '((%mov (%reg ptr p_v) %sp)
           (%add (%reg ptr p_v) -64)
           (%mov (%reg i32 c3) 3)
           (%mov (%reg i32 c5) 5)
           (%vsplat-i32x4 (%reg v128 va) (%reg i32 c3))
           (%vsplat-i32x4 (%reg v128 vb) (%reg i32 c5))
           (%vadd-i32x4 (%reg v128 va) (%reg v128 vb))   ; all lanes = 8
           (%vsub-i32x4 (%reg v128 va) (%reg v128 vb))   ; all lanes = 3
           (%vstore-128 (%reg ptr p_v) 0 (%reg v128 va))
           (%vload-128 (%reg v128 vc) (%reg ptr p_v) 0)
           (%vxor-128 (%reg v128 vc) (%reg v128 vb))
           (%vmov-128 (%reg v128 vd) (%reg v128 vc))
           (%vand-128 (%reg v128 vd) (%reg v128 va))
           (%vor-128 (%reg v128 vd) (%reg v128 vb))
           (%vstore-128 (%reg ptr p_v) 16 (%reg v128 vd))
           (%load-typed u32 (%reg u32 out_i) (%reg ptr p_v) 16)
           ;; f64x2 pack / add / extract
           (%sitofp (%reg f64 f_lo) (%reg i32 c3))
           (%sitofp (%reg f64 f_hi) (%reg i32 c5))
           (%vpack-f64x2 (%reg v128 vf0) (%reg f64 f_lo) (%reg f64 f_hi))
           (%vpack-f64x2 (%reg v128 vf1) (%reg f64 f_hi) (%reg f64 f_lo))
           (%vadd-f64x2 (%reg v128 vf0) (%reg v128 vf1)) ; (8.0, 8.0)
           (%vextract-f64x2 (%reg f64 ex0) (%reg v128 vf0) 0)
           (%vextract-f64x2 (%reg f64 ex1) (%reg v128 vf0) 1)
           (%fadd (%reg f64 ex0) (%reg f64 ex1))         ; 16.0
           (%fptosi (%reg i32 fsum) (%reg f64 ex0))
           (%add (%reg i32 fsum) (%reg u32 out_i))
           (%sext i32 (%reg i64 r64) (%reg i32 fsum))
           (%mov %ret (%reg i64 r64))
           (%return))
         128))
       (res (tm-emit-case! *tm-out-dir* "v128_simd_pair" prog #f))
       (mvp-wat (list-ref res 0))
       (simd-wat (list-ref res 1))
       (c-src (list-ref res 2)))
  (tm-assert "4.1 Wasm MVP virtual v128 has ZERO *wasm-rt-xmm-hi-base* (267136) refs"
             (not (tm-str-contains? (tm-extract-func6-wat mvp-wat) "267136")))
  (tm-assert "4.2 Wasm SIMD128 emits native (local v128) and 0xFD ops"
             (and (tm-str-contains? simd-wat "(local v128")
                  (tm-str-contains? simd-wat "v128.load")
                  (tm-str-contains? simd-wat "v128.store")
                  (tm-str-contains? simd-wat "f64x2.add")
                  (tm-str-contains? simd-wat "i32x4.add")
                  (tm-str-contains? simd-wat "v128.xor")))
  (let ((c-fn (tm-extract-c-fn c-src "static void tm_v128_simd_pair(void) {")))
    (tm-assert "4.3 Portable C emits proteus_v128_t locals with ZERO reg_vhi[ refs"
               (and (tm-str-contains? c-fn "proteus_v128_t v_va = {0, 0};")
                    (tm-str-contains? c-fn "proteus_v128_t v_vb = {0, 0};")
                    (not (tm-str-contains? c-fn "reg_vhi["))))))

;;; -----------------------------------------------------------------------
;;; Case 5: Real C99 Braun SSA (c99-compile-file-to-mir-ssa) E2E
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Real C99 Braun SSA (opt-lir) E2E ---\n")
(let* ((c-file (string-append *tm-out-dir* "/real_c99_input.c"))
       (c-code (string-append
                "static int compute(int n) {\n"
                "    int acc = 0;\n"
                "    unsigned int u = 7U;\n"
                "    for (int i = 1; i <= n; i++) {\n"
                "        acc += (i * 3);\n"
                "        u ^= (unsigned int)i;\n"
                "    }\n"
                "    return acc + (int)(u & 15U);\n"
                "}\n"
                "int main(void) {\n"
                "    volatile int n = 10;\n"
                "    return compute(n);\n"
                "}\n")))
  (tm-write-text c-file c-code)
  (let ((opts (make-default-c-driver-options)))
    (c-drv-opt-level-set! opts 1)
    (let* ((mir-prog (c99-compile-file-to-mir-ssa c-file opts))
           (res (tm-emit-case! *tm-out-dir* "real_c99_mir_ssa" mir-prog #t))
           (vm-u64 (list-ref res 3)))
      (tm-assert "5.1 Real C99 MIR SSA computes exact expected value" (= vm-u64 177)))))

;;; -----------------------------------------------------------------------
;;; Group 6: Fail-Closed Negative Tests (unknown mty & conflicting mty)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: Fail-Closed Negative Tests ---\n")
(let ((bad-mty-prog
       (tm-make-prog
        'tm_bad_mty
        '((%mov (%reg bogus v0) 1)
          (%return))
        32))
      (conflict-mty-prog
       (tm-make-prog
        'tm_conflict_mty
        '((%mov (%reg i32 x) 1)
          (%fmov (%reg f64 x) (%reg i32 x))
          (%return))
        32)))
  (disable-wasm-simd!)
  (tm-expect-error "6.1 Wasm32 rejects unknown mty (bogus)"
                   (lambda () (build-wasm32-module-bv-opts bad-mty-prog 'none 'standalone)))
  (tm-expect-error "6.2 Wasm32 rejects conflicting mty for same vreg"
                   (lambda () (build-wasm32-module-bv-opts conflict-mty-prog 'none 'standalone)))
  (tm-expect-error "6.3 Portable C rejects unknown mty (bogus)"
                   (lambda () (tm-capture-lines (lambda () (emit-c bad-mty-prog 'none)))))
  (tm-expect-error "6.4 Portable C rejects conflicting mty for same vreg"
                   (lambda () (tm-capture-lines (lambda () (emit-c conflict-mty-prog 'none))))))

(display "\n=======================================================\n")
(display " Typed MIR Wasm/C Emitter Summary: ")
(display (car *tm-passed*)) (display "/") (display (car *tm-total*)) (display " passed\n")
(display "=======================================================\n")
