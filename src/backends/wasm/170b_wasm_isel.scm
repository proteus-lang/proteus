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
(define *wasm-g-user-base*    37) ; program %global-ref / %global-set! vars

;; Standard per-function scratch locals
(define *wasm-loc-pc*  0) ; i32
(define *wasm-loc-p0*  1) ; i32
(define *wasm-loc-t0*  2) ; i64
(define *wasm-loc-t1*  3) ; i64
(define *wasm-loc-ft0* 4) ; f64

;; Memory layout constants (initial 32 pages = 2,097,152 bytes)
(define *wasm-stack-top*         64512)   ; 0x0FC00
;; :wasm-js I/O scratch buffers sit strictly between stack_top (0x0FC00) and values_buf (0x10000)
(define *wasm-io-out-buf*        64512)   ; 0x0FC00 (512 bytes stdout buffer)
(define *wasm-io-out-cap*        512)
(define *wasm-io-err-buf*        65024)   ; 0x0FE00 (256 bytes stderr buffer)
(define *wasm-io-err-cap*        256)
(define *wasm-io-read-byte*      65280)   ; 0x0FF00 (1 byte read scratch)
(define *wasm-io-peek-byte*      65284)   ; 0x0FF04 (1 byte peek buffer)
(define *wasm-io-has-peek*       65288)   ; 0x0FF08 (1 byte flag: 0|1)
(define *wasm-io-out-len*        65292)   ; 0x0FF0C (i32 stdout buffered length)
(define *wasm-io-err-len*        65296)   ; 0x0FF10 (i32 stderr buffered length)
(define *wasm-values-buf-addr*   65536)   ; 0x10000 (512 bytes)
(define *wasm-rodata-start*      66048)   ; 0x10200
(define *wasm-rodata-limit*      131072)  ; 0x20000
(define *wasm-heap-base*         131072)  ; 0x20000 (256 KB proteus_wasm_heap)
(define *wasm-heap-size*         262144)  ; 0x40000
(define *wasm-scheme-heap-base*  393216)  ; 0x60000
(define *wasm-initial-pages*     32)      ; 32 * 64KB = 2 MB
(define *wasm-scheme-heap-limit* 2097152) ; 0x200000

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

;; Common type indices in module Type Section
(define *wasm-ty-v->v*     0) ; () -> ()
(define *wasm-ty-v->i64*   1) ; () -> i64
(define *wasm-ty-i32->i32* 2) ; (i32) -> i32
(define *wasm-ty-v->i32*   3) ; () -> i32
(define *wasm-ty-i32i64->i32* 4) ; (i32, i64) -> i32
(define *wasm-ty-i32i32i64->i32* 5) ; (i32, i32, i64) -> i32
(define *wasm-ty-i32->v*   6) ; (i32) -> ()
(define *wasm-ty-3i32->v*  7) ; (i32, i32, i32) -> ()
(define *wasm-ty-2i64->i64* 8) ; (i64, i64) -> i64
(define *wasm-ty-3i32->i32* 9) ; (i32, i32, i32) -> i32 (:wasm-js only)
(define *wasm-ty-4i32->i32* 10) ; (i32, i32, i32, i32) -> i32 (:wasm-js only)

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

;; ctx vector:
;;  0: fn-idx-map    ((sanitized-lbl . func-idx) ...)
;;  1: fn-table-map  ((sanitized-lbl . table-idx) ...)
;;  2: gvar-idx-map  ((mangled-var . global-idx) ...)
;;  3: data-addr-map ((sanitized-lbl . addr-i32) ...)
;;  4: helper-fns    (vector trap memcpy alloc-bump add-ovf sub-ovf mul-ovf)
;;  5: label->idx    ((lbl . bb-idx) ...)
;;  6: label->params ((lbl . params) ...)
;;  7: return-mode   'void | 'i64-ret
;;  8: fn-syms       list of LIR function raw symbols
;;  9: data-syms     list of LIR data raw symbols
;; 10: host-mode     'standalone | 'wasm-js

(define (%wasm-make-ctx fn-idx-map fn-table-map gvar-idx-map data-addr-map helper-fns
                        label->idx label->params return-mode fn-syms data-syms host-mode)
  (vector fn-idx-map fn-table-map gvar-idx-map data-addr-map helper-fns
          label->idx label->params return-mode fn-syms data-syms host-mode))

(define (%wasm-ctx-fn-idx ctx sname)
  (let ((hit (assoc sname (vector-ref ctx 0))))
    (if hit (cdr hit) #f)))

(define (%wasm-ctx-fn-table ctx sname)
  (let ((hit (assoc sname (vector-ref ctx 1))))
    (if hit (cdr hit) #f)))

(define (%wasm-ctx-gvar-idx ctx mname)
  (let ((hit (assoc mname (vector-ref ctx 2))))
    (if hit (cdr hit) #f)))

(define (%wasm-ctx-data-addr ctx sname)
  (let ((hit (assoc sname (vector-ref ctx 3))))
    (if hit (cdr hit) #f)))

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

(define (%wasm-emit-addr-offset-i32! buf base offset)
  ;; Pushes i32 effective address of (base + offset) onto stack
  (let ((bg (%wasm-reg->global-idx base)))
    (if (not bg)
        (error "wasm-backend: invalid base register in memory ref" base))
    (%wasm-emit-gget! buf bg)
    (%wasm-buf-u8! buf #xA7) ; i32.wrap_i64
    (cond
      ((and (pair? offset) (eq? (car offset) '%sib))
       (let ((ig (%wasm-reg->global-idx (cadr offset)))
             (scale (caddr offset))
             (disp (cadddr offset)))
         (if (not ig)
             (error "wasm-backend: invalid index register in %sib" offset))
         (%wasm-emit-gget! buf ig)
         (%wasm-buf-u8! buf #xA7) ; i32.wrap_i64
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
       (let ((og (%wasm-reg->global-idx offset)))
         (if (not og)
             (error "wasm-backend: invalid offset operand in memory ref" offset))
         (%wasm-emit-gget! buf og)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-buf-u8! buf #x6A))))))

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
        (let ((g (%wasm-reg->global-idx opnd)))
          (if (not g)
              (error "wasm-backend: unknown wrapped register operand" opnd))
          (%wasm-emit-gget! buf g)))
       ((%stack)
        (%wasm-emit-addr-offset-i32! buf '%sp (cadr opnd))
        (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)) ; i64.load
       ((%mem)
        (%wasm-emit-addr-offset-i32! buf (cadr opnd) (caddr opnd))
        (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)) ; i64.load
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
        (if (not (%wasm-reg->global-idx dst))
            (error "wasm-backend: unknown wrapped destination register" dst)))
       ((%stack)
        (%wasm-emit-addr-offset-i32! buf '%sp (cadr dst)))
       ((%mem)
        (%wasm-emit-addr-offset-i32! buf (cadr dst) (caddr dst)))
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
        (let ((g (%wasm-reg->global-idx dst)))
          (if (not g)
              (error "wasm-backend: unknown wrapped destination register" dst))
          (%wasm-emit-gset! buf g)))
       ((%stack %mem)
        (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)) ; i64.store
       (else
        (error "wasm-backend: unknown destination operand" dst))))
    (else
     (error "wasm-backend: invalid destination operand" dst))))

(define (%wasm-emit-read-f64! buf opnd)
  (if (%wasm-float-reg? opnd)
      (%wasm-emit-read-opnd! buf opnd)
      (begin
        (%wasm-emit-read-opnd! buf opnd)
        (%wasm-buf-u8! buf #xBF)))) ; f64.reinterpret_i64

(define (%wasm-emit-fdst-begin! buf dst)
  (if (%wasm-float-reg? dst)
      (if (not (%wasm-reg->global-idx dst))
          (error "wasm-backend: unknown destination float register" dst))
      (%wasm-emit-dst-begin! buf dst)))

(define (%wasm-emit-fdst-end! buf dst)
  (if (%wasm-float-reg? dst)
      (let ((g (%wasm-reg->global-idx dst)))
        (if (not g)
            (error "wasm-backend: unknown destination float register" dst))
        (%wasm-emit-gset! buf g))
      (begin
        (%wasm-buf-u8! buf #xBD) ; i64.reinterpret_f64
        (%wasm-emit-dst-end! buf dst))))

(define (%wasm-emit-binop! buf dst src opcode)
  (%wasm-emit-dst-begin! buf dst)
  (%wasm-emit-read-opnd! buf dst)
  (%wasm-emit-read-opnd! buf src)
  (%wasm-buf-u8! buf opcode)
  (%wasm-emit-dst-end! buf dst))

(define (%wasm-emit-cond-i32! buf cc-raw)
  (let ((cc (if (symbol? cc-raw) (symbol->string cc-raw) cc-raw)))
    (cond
      ((or (string=? cc "jp") (string=? cc "jpe"))
       (%wasm-emit-gget! buf *wasm-g-cmp-pf*))
      ((or (string=? cc "jnp") (string=? cc "jpo"))
       (%wasm-emit-gget! buf *wasm-g-cmp-pf*)
       (%wasm-buf-u8! buf #x45)) ; i32.eqz
      (else
       (%wasm-emit-gget! buf *wasm-g-cmp-s1*)
       (%wasm-emit-gget! buf *wasm-g-cmp-s2*)
       (cond
         ((or (string=? cc "je")  (string=? cc "sete"))  (%wasm-buf-u8! buf #x51)) ; i64.eq
         ((or (string=? cc "jne") (string=? cc "setne")) (%wasm-buf-u8! buf #x52)) ; i64.ne
         ((or (string=? cc "jl")  (string=? cc "setl"))  (%wasm-buf-u8! buf #x53)) ; i64.lt_s
         ((or (string=? cc "jb")  (string=? cc "setb"))  (%wasm-buf-u8! buf #x54)) ; i64.lt_u
         ((or (string=? cc "jg")  (string=? cc "setg"))  (%wasm-buf-u8! buf #x55)) ; i64.gt_s
         ((or (string=? cc "ja")  (string=? cc "seta"))  (%wasm-buf-u8! buf #x56)) ; i64.gt_u
         ((or (string=? cc "jle") (string=? cc "setle")) (%wasm-buf-u8! buf #x57)) ; i64.le_s
         ((or (string=? cc "jbe") (string=? cc "setbe")) (%wasm-buf-u8! buf #x58)) ; i64.le_u
         ((or (string=? cc "jge") (string=? cc "setge")) (%wasm-buf-u8! buf #x59)) ; i64.ge_s
         ((or (string=? cc "jae") (string=? cc "setae")) (%wasm-buf-u8! buf #x5A)) ; i64.ge_u
         (else
          (error "wasm-backend: unknown condition code" cc)))))))

(define (%wasm-emit-parallel-copy! buf target-lbl args ctx)
  (let* ((params (%wasm-ctx-lbl-params ctx target-lbl))
         (pairs (let collect ((ps params) (as args) (i 0) (acc '()))
                  (if (and (pair? ps) (pair? as))
                      (collect (cdr ps) (cdr as) (+ i 1)
                               (cons (cons (c-param-location i (car ps)) (car as)) acc))
                      (reverse acc))))
         (plan (lir-parallel-move-plan pairs *lir-pmov-gpr-scratch-pool* *lir-pmov-fpr-scratch-pool* #f)))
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
                  (%wasm-emit-addr-offset-i32! buf '%sp (cadr arg))
                  (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
                  (%wasm-emit-fdst-end! buf loc))
                 (else
                  (%wasm-emit-addr-offset-i32! buf '%sp (cadr loc))
                  (%wasm-emit-read-f64! buf arg)
                  (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))))
              (else
               (%wasm-emit-dst-begin! buf loc)
               (%wasm-emit-read-opnd! buf arg)
               (%wasm-emit-dst-end! buf loc)))
            (sloop (cdr ss)))))))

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
       (let ((fidx (%wasm-ctx-fn-idx ctx (%wasm-lbl-key lbl))))
         (if (not fidx)
             (error "wasm-backend: unresolved jump/call target label" lbl))
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-call! buf fidx)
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
         (%wasm-emit-i64-const! buf 47) ; #f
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
         (%wasm-emit-i64-const! buf 47)
         (%wasm-buf-u8! buf #x52) ; i64.ne
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-branch-to-target! buf then-lbl then-args ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x05) ; else
         (%wasm-emit-branch-to-target! buf else-lbl else-args ctx dispatch-depth (+ extra-depth 1))
         (%wasm-buf-u8! buf #x0B)))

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
       (let ((dst (cadr inst)) (src (caddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-emit-dst-end! buf dst)))

      ((%load)
       (let ((dst (cadr inst)) (base (caddr inst)) (offset (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-addr-offset-i32! buf base offset)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-dst-end! buf dst)))

      ((%store)
       (let ((base (cadr inst)) (offset (caddr inst)) (src (cadddr inst)))
         (%wasm-emit-addr-offset-i32! buf base offset)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)))

      ((%load-byte-zx)
       (let ((dst (cadr inst)) (base (caddr inst)) (offset (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-addr-offset-i32! buf base offset)
         (%wasm-buf-u8! buf #x31) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00) ; i64.load8_u
         (%wasm-emit-dst-end! buf dst)))

      ((%store-byte)
       (let ((base (cadr inst)) (offset (caddr inst)) (src (cadddr inst)))
         (%wasm-emit-addr-offset-i32! buf base offset)
         (%wasm-emit-read-opnd! buf src)
         (%wasm-buf-u8! buf #x3C) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))) ; i64.store8

      ((%load-typed)
       (let ((mty (cadr inst)) (dst (caddr inst)) (base (cadddr inst)) (offset (car (cddddr inst))))
         (case mty
           ((f32)
            (%wasm-emit-fdst-begin! buf dst)
            (%wasm-emit-addr-offset-i32! buf base offset)
            (%wasm-buf-u8! buf #x2A) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
            (%wasm-buf-u8! buf #xBB) ; f64.promote_f32
            (%wasm-emit-fdst-end! buf dst))
           ((f64)
            (%wasm-emit-fdst-begin! buf dst)
            (%wasm-emit-addr-offset-i32! buf base offset)
            (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
            (%wasm-emit-fdst-end! buf dst))
           (else
            (let ((lop (case mty
                         ((i8)  #x30) ((u8)  #x31)
                         ((i16) #x32) ((u16) #x33)
                         ((i32) #x34) ((u32) #x35)
                         (else  #x29))))
              (%wasm-emit-dst-begin! buf dst)
              (%wasm-emit-addr-offset-i32! buf base offset)
              (%wasm-buf-u8! buf lop) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
              (%wasm-emit-dst-end! buf dst))))))

      ((%store-typed)
       (let ((mty (cadr inst)) (base (caddr inst)) (offset (cadddr inst)) (src (car (cddddr inst))))
         (case mty
           ((f32)
            (%wasm-emit-addr-offset-i32! buf base offset)
            (%wasm-emit-read-f64! buf src)
            (%wasm-buf-u8! buf #xB6) ; f32.demote_f64
            (%wasm-buf-u8! buf #x38) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
           ((f64)
            (%wasm-emit-addr-offset-i32! buf base offset)
            (%wasm-emit-read-f64! buf src)
            (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
           (else
            (let ((sop (case mty
                         ((i8 u8)   #x3C)
                         ((i16 u16) #x3D)
                         ((i32 u32) #x3E)
                         (else      #x37))))
              (%wasm-emit-addr-offset-i32! buf base offset)
              (%wasm-emit-read-opnd! buf src)
              (%wasm-buf-u8! buf sop) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))))))

      ((%add %raw-add) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7C))
      ((%sub %raw-sub) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7D))
      ((%imul %raw-mul) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x7E))
      ((%bit-and) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x83))
      ((%bit-or)  (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x84))
      ((%bit-xor) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x85))

      ((%neg)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-read-opnd! buf dst)
         (%wasm-buf-u8! buf #x7D)
         (%wasm-emit-dst-end! buf dst)))

      ((%not)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf dst)
         (%wasm-emit-i64-const! buf -1)
         (%wasm-buf-u8! buf #x85)
         (%wasm-emit-dst-end! buf dst)))

      ((%inc)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-opnd! buf dst)
         (%wasm-emit-i64-const! buf 1)
         (%wasm-buf-u8! buf #x7C)
         (%wasm-emit-dst-end! buf dst)))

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

      ((%shl) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x86))
      ((%sar) (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x87))
      ((%shr)
       (if (= (length inst) 3)
           (%wasm-emit-binop! buf (cadr inst) (caddr inst) #x88)
           (let ((dst (cadr inst)))
             (%wasm-emit-dst-begin! buf dst)
             (%wasm-emit-read-opnd! buf (caddr inst))
             (%wasm-emit-read-opnd! buf (cadddr inst))
             (%wasm-buf-u8! buf #x88)
             (%wasm-emit-dst-end! buf dst))))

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
           (let ((dst (cadr inst)))
             (%wasm-emit-dst-begin! buf dst)
             (%wasm-emit-read-opnd! buf (caddr inst))
             (%wasm-emit-read-opnd! buf (cadddr inst))
             (%wasm-buf-u8! buf #x80)
             (%wasm-emit-dst-end! buf dst))))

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
           (let ((dst (cadr inst)))
             (%wasm-emit-dst-begin! buf dst)
             (%wasm-emit-read-opnd! buf (caddr inst))
             (%wasm-emit-read-opnd! buf (cadddr inst))
             (%wasm-buf-u8! buf #x82)
             (%wasm-emit-dst-end! buf dst))))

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
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx h-slot))
         (%wasm-emit-dst-end! buf dst-flag)
         (%wasm-emit-dst-begin! buf dst-val)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-buf-u8! buf arith-op)
         (%wasm-emit-dst-end! buf dst-val)))

      ((%cmp %raw-cmp)
       (%wasm-emit-read-opnd! buf (cadr inst))
       (%wasm-emit-lset! buf *wasm-loc-t0*)
       (%wasm-emit-read-opnd! buf (caddr inst))
       (%wasm-emit-lset! buf *wasm-loc-t1*)
       (%wasm-emit-lget! buf *wasm-loc-t0*)
       (%wasm-emit-gset! buf *wasm-g-cmp-s1*)
       (%wasm-emit-lget! buf *wasm-loc-t1*)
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
         (%wasm-emit-i64-const! buf 111) ; #t
         (%wasm-emit-i64-const! buf 47)  ; #f
         (%wasm-emit-cond-i32! buf cc)
         (%wasm-buf-u8! buf #x1B)        ; select
         (%wasm-emit-dst-end! buf dst)))

      ((%trunc %zext)
       (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
         (if (or (eq? mty 'f32) (eq? mty 'f64))
             (begin
               (%wasm-emit-fdst-begin! buf dst)
               (%wasm-emit-read-f64! buf src)
               (%wasm-buf-u8! buf #xB6)
               (%wasm-buf-u8! buf #xBB)
               (%wasm-emit-fdst-end! buf dst))
             (let ((mask (case mty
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
               (%wasm-emit-dst-end! buf dst)))))

      ((%sext)
       (let ((mty (cadr inst)) (dst (caddr inst)) (src (cadddr inst)))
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
           (%wasm-emit-dst-end! buf dst))))

      ;; Floating-point instructions (f64)
      ((%fmov)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-emit-fdst-end! buf dst)))
      ((%fadd)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xA0)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fsub)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xA1)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fmul)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xA2)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fdiv)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xA3)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fneg)
       (let ((dst (caddr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf (cadddr inst))
         (%wasm-buf-u8! buf #x9A)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fpext %fptrunc)
       (let ((dst (caddr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-f64! buf (cadddr inst))
         (%wasm-buf-u8! buf #xB6)
         (%wasm-buf-u8! buf #xBB)
         (%wasm-emit-fdst-end! buf dst)))
      ((%sitofp)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-opnd! buf (caddr inst))
         (%wasm-buf-u8! buf #xB9)
         (%wasm-emit-fdst-end! buf dst)))
      ((%uitofp)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-read-opnd! buf (caddr inst))
         (%wasm-buf-u8! buf #xBA)
         (%wasm-emit-fdst-end! buf dst)))
      ((%fptosi)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xB0)
         (%wasm-emit-dst-end! buf dst)))
      ((%fptoui)
       (let ((dst (cadr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-buf-u8! buf #xB1)
         (%wasm-emit-dst-end! buf dst)))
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
       (let ((dst (cadr inst))
             (fop (case op
                    ((%fcmp-oeq) #x61) ((%fcmp-une) #x62)
                    ((%fcmp-olt) #x63) ((%fcmp-ole) #x65)
                    ((%fcmp-ogt) #x64) (else #x66))))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-read-f64! buf (caddr inst))
         (%wasm-emit-read-f64! buf (cadddr inst))
         (%wasm-buf-u8! buf fop)
         (%wasm-buf-u8! buf #xAD)
         (%wasm-emit-dst-end! buf dst)))
      ((%box-flonum)
       (%wasm-emit-addr-offset-i32! buf (cadr inst) 8)
       (%wasm-emit-read-f64! buf (caddr inst))
       (%wasm-buf-u8! buf #x39) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00))
      ((%unbox-flonum)
       (let ((dst (cadr inst)))
         (%wasm-emit-fdst-begin! buf dst)
         (%wasm-emit-addr-offset-i32! buf (caddr inst) 8)
         (%wasm-buf-u8! buf #x2B) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-fdst-end! buf dst)))

      ;; Allocation & references
      ((%alloc)
       (let ((dst (cadr inst))
             (bytes (caddr inst))
             (tag (cadddr inst)))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf bytes)
         (%wasm-emit-i64-const! buf tag)
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx *wasm-h-alloc-bump*))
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
              (tbl-idx (%wasm-ctx-fn-table ctx key))
              (data-addr (%wasm-ctx-data-addr ctx key))
              (val (cond
                     (tbl-idx tbl-idx)
                     (data-addr (+ data-addr tag-off))
                     (else (error "wasm-backend: unresolved %code-ref label" lbl)))))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf val)
         (%wasm-emit-dst-end! buf dst)))

      ((%str-ref)
       (let* ((dst (cadr inst))
              (lbl (caddr inst))
              (key (%wasm-lbl-key lbl))
              (addr (%wasm-ctx-data-addr ctx key)))
         (if (not addr)
             (error "wasm-backend: unresolved %str-ref label" lbl))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf (+ addr 3))
         (%wasm-emit-dst-end! buf dst)))

      ((%global-ref)
       (let* ((reg (cadr inst))
              (gname (mangle-gvar-label (caddr inst)))
              (gidx (%wasm-ctx-gvar-idx ctx gname)))
         (if (not gidx)
             (error "wasm-backend: unresolved %global-ref" (caddr inst)))
         (%wasm-emit-dst-begin! buf reg)
         (%wasm-emit-gget! buf gidx)
         (%wasm-emit-dst-end! buf reg)))

      ((%global-set!)
       (let* ((gname (mangle-gvar-label (cadr inst)))
              (reg (caddr inst))
              (gidx (%wasm-ctx-gvar-idx ctx gname)))
         (if (not gidx)
             (error "wasm-backend: unresolved %global-set!" (cadr inst)))
         (%wasm-emit-read-opnd! buf reg)
         (%wasm-emit-gset! buf gidx)))

      ((%global-addr)
       (let* ((dst (cadr inst))
              (var (caddr inst))
              (key (%wasm-lbl-key var))
              (daddr (%wasm-ctx-data-addr ctx key))
              (tidx (%wasm-ctx-fn-table ctx key))
              (val (or daddr tidx)))
         (if (not val)
             (error "wasm-backend: unresolved %global-addr" var))
         (%wasm-emit-dst-begin! buf dst)
         (%wasm-emit-i64-const! buf val)
         (%wasm-emit-dst-end! buf dst)))

      ;; Calls
      ((%direct-call)
       (let* ((lbl (cadr inst))
              (frame-shift (caddr inst))
              (fidx (%wasm-ctx-fn-idx ctx (%wasm-lbl-key lbl))))
         (if (not fidx)
             (error "wasm-backend: unresolved %direct-call target" lbl))
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-call! buf fidx)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))))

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
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))))

      ((%call-closure)
       (let ((frame-shift (cadr inst)))
         (%wasm-emit-addr-offset-i32! buf '%tmp0 -1)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp1*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-gget! buf *wasm-g-tmp1*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call-indirect-v! buf)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))))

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
         ;; Load closure & code index
         (%wasm-emit-addr-offset-i32! buf '%sp consumer-si)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp0*)
         (%wasm-emit-addr-offset-i32! buf '%tmp0 -1)
         (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-gset! buf *wasm-g-tmp1*)
         ;; Copy values_count entries from values_buf into stack slots
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40) ; block done
         (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x40) ; loop vi
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-gget! buf *wasm-g-values-count*)
         (%wasm-buf-u8! buf #x59) ; i64.ge_s
         (%wasm-buf-u8! buf #x0D) (%wasm-buf-uleb! buf 1) ; br_if done
         (%wasm-emit-addr-offset-i32! buf '%sp aligned-si)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-i32-const! buf 8)
         (%wasm-buf-u8! buf #x6C)
         (%wasm-buf-u8! buf #x6B) ; i32.sub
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
                 (%wasm-emit-gget! buf *wasm-g-values-count*)
                 (%wasm-emit-i64-const! buf k)
                 (%wasm-buf-u8! buf #x55) ; i64.gt_s
                 (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
                 (%wasm-emit-i32-const! buf (+ *wasm-values-buf-addr* (* k 8)))
                 (%wasm-buf-u8! buf #x29) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
                 (%wasm-emit-gset! buf (+ *wasm-g-arg0* k))
                 (%wasm-buf-u8! buf #x0B)
                 (aloop (+ k 1)))))
         (%wasm-emit-gget! buf *wasm-g-values-count*)
         (%wasm-emit-i64-const! buf 4)
         (%wasm-buf-u8! buf #x7E)
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
         (%wasm-emit-gget! buf *wasm-g-tmp1*)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call-indirect-v! buf)
         (%wasm-emit-sp-adjust! buf (+ frame-shift 8))
         (%wasm-emit-i64-const! buf 1)
         (%wasm-emit-gset! buf *wasm-g-values-count*)))

      ;; Host-abstracted runtime I/O & minimal POSIX syscall virtualization (:wasm-js)
      ((%c-call %call-foreign)
       (let* ((func (cadr inst))
              (frame-shift (if (pair? (cddr inst)) (caddr inst) 0))
              (fname (if (symbol? func) (symbol->raw-name func) func)))
         (if (not (eq? (%wasm-ctx-host-mode ctx) 'wasm-js))
             (error "wasm-backend: %c-call requires --target=wasm-js" func))
         (let ((slot (cond
                       ((string=? fname "proteus_write_char")   *wasm-h-write-char*)
                       ((string=? fname "proteus_write_string") *wasm-h-write-string*)
                       ((string=? fname "proteus_flush")        *wasm-h-flush*)
                       ((string=? fname "proteus_flush_stderr") *wasm-h-flush-stderr*)
                       ((string=? fname "proteus_read_char")    *wasm-h-read-char*)
                       ((string=? fname "proteus_peek_char")    *wasm-h-peek-char*)
                       (else (error "wasm-backend: unsupported %c-call target in wasm-js" fname)))))
           (%wasm-emit-sp-adjust! buf (- 0 (+ frame-shift 8)))
           (%wasm-emit-call! buf (%wasm-ctx-helper ctx slot))
           (%wasm-emit-sp-adjust! buf (+ frame-shift 8)))))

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
         ;; t0 = raw syscall number
         (load-arg! 0)
         (%wasm-emit-lset! buf *wasm-loc-t0*)
         ;; nr == 0 (read): env.proteus_host_read(fd, ptr, len)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-buf-u8! buf #x51) ; i64.eq
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (load-arg! 1) (%wasm-buf-u8! buf #xA7)
         (load-arg! 2) (%wasm-buf-u8! buf #xA7)
         (load-arg! 3) (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx *wasm-h-host-read*))
         (%wasm-buf-u8! buf #xAC) ; i64.extend_i32_s
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-buf-u8! buf #x05)
         ;; nr == 1 (write): env.proteus_host_write(fd, ptr, len)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 1)
         (%wasm-buf-u8! buf #x51)
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (load-arg! 1) (%wasm-buf-u8! buf #xA7)
         (load-arg! 2) (%wasm-buf-u8! buf #xA7)
         (load-arg! 3) (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx *wasm-h-host-write*))
         (%wasm-buf-u8! buf #xAC)
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-buf-u8! buf #x05)
         ;; nr == 60 (exit) || nr == 231 (exit_group): flush then trap
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 60)
         (%wasm-buf-u8! buf #x51)
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 231)
         (%wasm-buf-u8! buf #x51)
         (%wasm-buf-u8! buf #x72) ; i32.or
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx *wasm-h-flush*))
         (%wasm-buf-u8! buf #x00) ; unreachable
         (%wasm-buf-u8! buf #x05)
         ;; nr == 228 (clock_gettime): write timespec { sec: i64, nsec: i64 } at a2
         (%wasm-emit-lget! buf *wasm-loc-t0*)
         (%wasm-emit-i64-const! buf 228)
         (%wasm-buf-u8! buf #x51)
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-call! buf (%wasm-ctx-helper ctx *wasm-h-host-clock*))
         (%wasm-emit-lset! buf *wasm-loc-t1*)
         (load-arg! 2)
         (%wasm-buf-u8! buf #xA7)
         (%wasm-emit-lset! buf *wasm-loc-p0*)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (%wasm-buf-u8! buf #x45) ; i32.eqz
         (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
         (%wasm-emit-i64-const! buf -14) ; -EFAULT
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-buf-u8! buf #x05)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 1000000000)
         (%wasm-buf-u8! buf #x80) ; i64.div_u
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-lget! buf *wasm-loc-p0*)
         (%wasm-emit-i32-const! buf 8)
         (%wasm-buf-u8! buf #x6A)
         (%wasm-emit-lget! buf *wasm-loc-t1*)
         (%wasm-emit-i64-const! buf 1000000000)
         (%wasm-buf-u8! buf #x82) ; i64.rem_u
         (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00)
         (%wasm-emit-i64-const! buf 0)
         (%wasm-emit-gset! buf *wasm-g-ret*)
         (%wasm-buf-u8! buf #x0B)
         (%wasm-buf-u8! buf #x05)
         ;; Unsupported syscall number: Fail-Closed unreachable trap
         (%wasm-buf-u8! buf #x00)
         (%wasm-buf-u8! buf #x0B)
         (%wasm-buf-u8! buf #x0B)
         (%wasm-buf-u8! buf #x0B)
         (%wasm-buf-u8! buf #x0B)))

      ;; Exception / continuation stubs under freestanding Wasm
      ((%push-handler %pop-handler) #f)
      ((%raise %capture-cc)
       (%wasm-buf-u8! buf #x00)) ; unreachable (trap)

      ;; Explicit fail-closed rejection for host-only or unsupported opcodes
      (else
       (error "wasm-backend: unsupported LIR opcode" op)))))
