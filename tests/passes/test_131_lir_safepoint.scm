;;; =======================================================================
;;; Unit Test Suite: Proteus Pass 131 (GC Safepoint & Stackmap Bitmaps)
;;; Conforms to Issue #572 & Nanopass Architecture Quality Standard
;;; =======================================================================




(test-begin "Pass 131 (LIR Safepoint & Stackmap)")

;; 1. power-of-2 helper
(assert-equal "power-of-2 0" 1 (power-of-2 0))
(assert-equal "power-of-2 1" 2 (power-of-2 1))
(assert-equal "power-of-2 3" 8 (power-of-2 3))
(assert-equal "power-of-2 8" 256 (power-of-2 8))

;; 2. safepoint label generator & reset
(reset-safepoints!)
(let ((lbl1 (new-safepoint-label!))
      (lbl2 (new-safepoint-label!)))
  (assert-equal "first safepoint label" "__safepoint_1" lbl1)
  (assert-equal "second safepoint label" "__safepoint_2" lbl2)
  (record-safepoint! lbl1 32 3)
  (assert-true "safepoints recorded" (pair? (car *lir-safepoints*))))

;; 3. compute-stackmap-bitmap for empty env (slot -8 is NOT marked live without %self)
(let ((bm (compute-stackmap-bitmap 32 -16 '() '())))
  (assert-true "bitmap is an integer" (integer? bm))
  (assert-equal "empty env marks no pointer roots (including -8)" 0 bm))

;; 4. compute-stackmap-bitmap marks [rsp - 8] only when %self is present in env
(let* ((env-with-self (list (cons '%self (cons 'self -8))))
       ;; frame-shift 32: k=3 -> slot-offset = 24 - 32 = -8 -> bit 3 = 8
       (bm-self (compute-stackmap-bitmap 32 -24 '() env-with-self))
       ;; frame-shift 32: %self in raw-vars must not be marked live
       (bm-raw (compute-stackmap-bitmap 32 -24 '() (cons '(%raw-vars %self) env-with-self))))
  (assert-equal "env with %self marks [rsp - 8] root bit" 8 bm-self)
  (assert-equal "raw-vars %self clears [rsp - 8] root bit" 0 bm-raw))

;; 5. #1390 Type-driven compute-stackmap-bitmap via (%slot-types ...) & (%var-types ...)
(let* ((typed-env
        (list (cons '%slot-types '((-24 . i64) (-16 . ptr) (-8 . scheme-val)))
              (cons '%var-types '((raw_n . i64) (c_ptr . ptr) (obj . scheme-val)))
              (cons 'raw_n -24)
              (cons 'c_ptr -16)
              (cons 'obj -8)))
       ;; frame-shift 32: -24 -> k=0, -16 -> k=1, -8 -> k=3; ONLY -8 is scheme-val -> bit 3 = 8
       (bm-typed (compute-stackmap-bitmap 32 -32 '() typed-env)))
  (assert-equal "typed env marks ONLY scheme-val slot [rsp - 8] (raw i64/ptr cleared)" 8 bm-typed)
  (assert-equal "lir-safepoint-slot-mty returns ptr for -16" 'ptr (lir-safepoint-slot-mty -16 'c_ptr typed-env))
  (assert-equal "lir-safepoint-slot-mty returns scheme-val for -8" 'scheme-val (lir-safepoint-slot-mty -8 'obj typed-env)))

;; 6. #1390 Type-driven active outgoing args with (%reg mty x)
(let* ((args (list '(%reg scheme-val a0)
                   '(%reg i64 raw1)
                   '(%reg raw-bits raw2)
                   '(%reg scheme-val a3)))
       ;; frame-shift 48, aligned-si -16:
       ;; arg0 @ -16 -> k=4 (16), arg1 @ -24 -> k=3 (raw=0), arg2 @ -32 -> k=2 (raw=0), arg3 @ -40 -> k=1 (2)
       (bm-args (compute-stackmap-bitmap 48 -16 args '())))
  (assert-equal "compute-stackmap-bitmap marks ONLY scheme-val active args (16 + 2 = 18)" 18 bm-args))

(test-end "Pass 131 (LIR Safepoint & Stackmap)")
