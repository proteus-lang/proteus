;;; =======================================================================
;;; Test Suite: Optimization Phase O4 (Issue #1300)
;;;   Group 1: MIR SSA Generic Loop Unrolling (132c5) + #1294 SSA Verify + CWE-400
;;;   Group 2: Intra-Block SLP Auto-Vectorization (132c7) + Fail-Closed Safety
;;;   Group 3: 18 Vector LIR Opcodes across <lir-vm> & All 5 Backends
;;;   Group 4: Pass Manager Registration & DAG Contracts
;;; =======================================================================

(test-begin "Optimization Phase O4: Loop Unrolling & SLP Auto-Vectorization (#1300)")

(define (o4-tree-has-op? form op-sym)
  (cond
    ((not (pair? form)) #f)
    ((eq? (car form) op-sym) #t)
    (else (or (o4-tree-has-op? (car form) op-sym)
              (o4-tree-has-op? (cdr form) op-sym)))))

(define (o4-count-op form op-sym)
  (cond
    ((not (pair? form)) 0)
    ((eq? (car form) op-sym)
     (+ 1 (o4-count-op (cdr form) op-sym)))
    (else
     (+ (o4-count-op (car form) op-sym)
        (o4-count-op (cdr form) op-sym)))))

(define (o4-capture-emit thunk)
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

(define (o4-lines-contain? lines needle)
  (let ((nl (string-length needle)))
    (let lp ((ls lines))
      (and (pair? ls)
           (let* ((s (car ls))
                  (sl (string-length s)))
             (or (and (>= sl nl)
                      (let scan ((i 0))
                        (and (<= (+ i nl) sl)
                             (or (string=? (substring s i (+ i nl)) needle)
                                 (scan (+ i 1))))))
                 (lp (cdr ls))))))))

(define (o4-eval-vm prog)
  (let ((res (eval-lir-program-checked prog 200000)))
    (if (eq? (car res) 'ok)
        (cons 'ok (cadr res))
        res)))

;;; -----------------------------------------------------------------------
;;; Group 1: MIR SSA Generic Loop Unrolling (132c5_mir_loop_unroll.scm)
;;; -----------------------------------------------------------------------
(print-group "=== Group 1: MIR SSA Generic Loop Unrolling (132c5) ===")

;; 1.1 Constant trip count (trip = 4): full unroll, SSA verified, <lir-vm> exact match
(reset-mir-loop-unroll-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function sum_const4 (params ()) (frame-size 16)
                   (body
                     (%block L_pre ()
                       (%jump L_hdr (0 0)))
                     (%block L_hdr ((%reg i) (%reg acc))
                       (%cmp (%reg i) 4)
                       (%set-boolean (%reg c) jl)
                       (%jump-if (%reg c) L_body () L_exit ((%reg acc))))
                     (%block L_body ()
                       (%mov (%reg acc2) (%reg acc))
                       (%raw-add (%reg acc2) (%reg i))
                       (%raw-add (%reg acc2) 10)
                       (%mov (%reg i2) (%reg i))
                       (%raw-add (%reg i2) 1)
                       (%jump L_hdr ((%reg i2) (%reg acc2))))
                     (%block L_exit ((%reg out))
                       (%return (%reg out))))))
               (%lir-main (frame-size 16)
                 (body
                   (%direct-call sum_const4 0)
                   (%return %ret)))))
       (opt (mir-ssa-loop-unroll-optimize prog))
       (st (mir-loop-unroll-stats))
       (ssa-chk (verify-ssa-dominance-and-phis opt))
       (m-orig (lower-mir-ssa-to-mach-lir prog))
       (m-opt (lower-mir-ssa-to-mach-lir opt))
       (r-orig (o4-eval-vm m-orig))
       (r-opt (o4-eval-vm m-opt)))
  (assert-equal "1.1a full-unrolled stat is 1" 1 (cdr (assq 'full-unrolled st)))
  (assert-true "1.1b unrolled MIR passes verify-ssa-dominance-and-phis (#1294)" (car ssa-chk))
  (assert-true "1.1c original loop header L_hdr eliminated"
               (not (o4-tree-has-op? opt 'L_hdr)))
  (assert-equal "1.1d <lir-vm> result matches original (0+1+2+3+40=46)"
                (cons 'ok 46) r-orig)
  (assert-equal "1.1e <lir-vm> unrolled result bit-identical"
                r-orig r-opt))

;; 1.2 Constant trip count = 0: folds directly to exit
(reset-mir-loop-unroll-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function sum_const0 (params ()) (frame-size 16)
                   (body
                     (%block L_pre ()
                       (%jump L_hdr (0 77)))
                     (%block L_hdr ((%reg i) (%reg acc))
                       (%cmp (%reg i) 0)
                       (%set-boolean (%reg c) jl)
                       (%jump-if (%reg c) L_body () L_exit ((%reg acc))))
                     (%block L_body ()
                       (%mov (%reg acc2) (%reg acc))
                       (%raw-add (%reg acc2) 1)
                       (%mov (%reg i2) (%reg i))
                       (%raw-add (%reg i2) 1)
                       (%jump L_hdr ((%reg i2) (%reg acc2))))
                     (%block L_exit ((%reg out))
                       (%return (%reg out))))))
               (%lir-main (frame-size 16)
                 (body
                   (%direct-call sum_const0 0)
                   (%return %ret)))))
       (opt (mir-ssa-loop-unroll-optimize prog))
       (st (mir-loop-unroll-stats))
       (ssa-chk (verify-ssa-dominance-and-phis opt))
       (r-opt (o4-eval-vm (lower-mir-ssa-to-mach-lir opt))))
  (assert-equal "1.2a trip=0 full-unrolled" 1 (cdr (assq 'full-unrolled st)))
  (assert-true "1.2b trip=0 passes verify-ssa-dominance-and-phis" (car ssa-chk))
  (assert-equal "1.2c trip=0 returns initial accumulator 77" (cons 'ok 77) r-opt))

;; 1.3 Runtime trip count partial unroll (2x + epilogue) across edge trip counts
(reset-mir-loop-unroll-stats!)
(let* ((make-prog
        (lambda (n-val)
          (list '%lir-program
                (list '%lir-functions
                      (list '%lir-function 'sum_n '(params ()) '(frame-size 16)
                            '(body
                               (%block L_pre ()
                                 (%mov (%reg lim) %arg0)
                                 (%jump L_hdr (0 0)))
                               (%block L_hdr ((%reg i) (%reg acc))
                                 (%cmp (%reg i) (%reg lim))
                                 (%set-boolean (%reg c) jl)
                                 (%jump-if (%reg c) L_body () L_exit ((%reg acc))))
                               (%block L_body ()
                                 (%mov (%reg acc2) (%reg acc))
                                 (%raw-add (%reg acc2) (%reg i))
                                 (%raw-add (%reg acc2) 1)
                                 (%mov (%reg i2) (%reg i))
                                 (%raw-add (%reg i2) 1)
                                 (%jump L_hdr ((%reg i2) (%reg acc2))))
                               (%block L_exit ((%reg out))
                                 (%return (%reg out))))))
                (list '%lir-main '(frame-size 16)
                      (list 'body
                            (list '%mov '%arg0 n-val)
                            '(%direct-call sum_n 0)
                            '(%return %ret))))))
       (p5 (make-prog 5))
       (opt5 (mir-ssa-loop-unroll-optimize p5))
       (st (mir-loop-unroll-stats))
       (ssa-chk (verify-ssa-dominance-and-phis opt5)))
  (assert-equal "1.3a runtime trip count triggers partial unroll"
                1 (cdr (assq 'partial-unrolled st)))
  (assert-true "1.3b partial unrolled MIR passes verify-ssa-dominance-and-phis (#1294)"
               (car ssa-chk))
  (let lp ((ns '(-5 0 1 2 3 4 5 7 8 15)))
    (if (pair? ns)
        (let* ((nv (car ns))
               (pr (make-prog nv))
               (op (mir-ssa-loop-unroll-optimize pr))
               (ro (o4-eval-vm (lower-mir-ssa-to-mach-lir pr)))
               (ru (o4-eval-vm (lower-mir-ssa-to-mach-lir op))))
          (assert-equal (string-append "1.3c runtime n=" (number->string nv) " exact match")
                        ro ru)
          (lp (cdr ns))))))

;; 1.4 CWE-400 budget cutoffs: max-body-insts & max-fn-added-insts
(let ((orig-body (mir-unroll-max-body-insts))
      (orig-add (mir-unroll-max-fn-added-insts)))
  (dynamic-wind
    (lambda ()
      (reset-mir-loop-unroll-stats!)
      (set-mir-unroll-max-body-insts! 2)
      (set-mir-unroll-max-fn-added-insts! 4))
    (lambda ()
      (let* ((prog '(%lir-program
                     (%lir-functions
                       (%lir-function big_body (params ()) (frame-size 16)
                         (body
                           (%block L_pre ()
                             (%jump L_hdr (0 0)))
                           (%block L_hdr ((%reg i) (%reg acc))
                             (%cmp (%reg i) 8)
                             (%set-boolean (%reg c) jl)
                             (%jump-if (%reg c) L_body () L_exit ((%reg acc))))
                           (%block L_body ()
                             (%mov (%reg acc2) (%reg acc))
                             (%raw-add (%reg acc2) (%reg i))
                             (%raw-add (%reg acc2) 1)
                             (%raw-add (%reg acc2) 2)
                             (%mov (%reg i2) (%reg i))
                             (%raw-add (%reg i2) 1)
                             (%jump L_hdr ((%reg i2) (%reg acc2))))
                           (%block L_exit ((%reg out))
                             (%return (%reg out))))))))
             (opt (mir-ssa-loop-unroll-optimize prog))
             (st (mir-loop-unroll-stats)))
        (assert-true "1.4a CWE-400 budget cutoff triggers cleanly"
                     (> (cdr (assq 'budget-cutoffs st)) 0))
        (assert-equal "1.4b CWE-400 rejected loop stays unchanged" prog opt)))
    (lambda ()
      (set-mir-unroll-max-body-insts! orig-body)
      (set-mir-unroll-max-fn-added-insts! orig-add))))

;;; -----------------------------------------------------------------------
;;; Group 2: Intra-Block SLP Auto-Vectorization (132c7) & Fail-Closed Safety
;;; -----------------------------------------------------------------------
(print-group "=== Group 2: Intra-Block SLP Auto-Vectorization (132c7) ===")

;; 2.1 MIR SSA 2x f64 SLP with PCO verified disjoint-base seal
(reset-mir-slp-stats!)
(proof-reset-fn-disjoint-bases!)
(proof-record-fn-disjoint-bases! 'slp_f64_ssa '((%arg0 . %arg1) (%arg0 . %arg2) (%arg1 . %arg2)))
(let* ((prog '(%lir-program
               (strings ())
               (stackmaps ())
               (%lir-functions
                 (%lir-function slp_f64_ssa (params ()) (frame-size 16)
                   (body
                     (%block L0 ()
                       (%mov (%reg out) %arg0)
                       (%mov (%reg a) %arg1)
                       (%mov (%reg b) %arg2)
                       (%load-typed f64 (%freg va0) (%reg a) 0)
                       (%load-typed f64 (%freg vb0) (%reg b) 0)
                       (%fadd (%freg va0) (%freg vb0))
                       (%store-typed f64 (%reg out) 0 (%freg va0))
                       (%load-typed f64 (%freg va1) (%reg a) 8)
                       (%load-typed f64 (%freg vb1) (%reg b) 8)
                       (%fadd (%freg va1) (%freg vb1))
                       (%store-typed f64 (%reg out) 8 (%freg va1))
                       (%return 0)))))
               (%lir-main (frame-size 16)
                 (body (%return 0)))))
       (opt (mir-ssa-slp-vectorize-optimize prog))
       (st (mir-slp-stats))
       (ssa-chk (verify-ssa-dominance-and-phis opt))
       (mach (lower-mir-ssa-to-mach-lir opt)))
  (assert-equal "2.1a MIR SSA 2x f64 SLP vectorizes 1 tree"
                1 (cdr (assq 'trees-vectorized st)))
  (assert-true "2.1b emits %vadd-f64x2" (o4-tree-has-op? opt '%vadd-f64x2))
  (assert-true "2.1c emits %vload-128 & %vstore-128"
               (and (o4-tree-has-op? opt '%vload-128) (o4-tree-has-op? opt '%vstore-128)))
  (assert-true "2.1d vectorized MIR passes verify-ssa-dominance-and-phis" (car ssa-chk))
  (assert-true "2.1e vectorized MIR emits (%reg v128 ...) with zero (%freg ...) on vector ops (#1388)"
               (and (o4-tree-has-op? opt 'v128)
                    (not (let has-vop-freg? ((x opt))
                           (cond
                             ((not (pair? x)) #f)
                             ((and (memq (car x) '(%vload-128 %vadd-f64x2))
                                   (pair? (cdr x)) (pair? (cadr x))
                                   (eq? (caadr x) '%freg))
                              #t)
                             (else (or (has-vop-freg? (car x)) (has-vop-freg? (cdr x)))))))))
  (assert-true "2.1f lowered machine LIR passes validate-core-lir & validate-mach-lir"
               (and (validate-core-lir mach) (validate-mach-lir mach))))
(proof-reset-fn-disjoint-bases!)

;; 2.2 Negative Test: Unproved Alias (NO PCO disjoint-base proof) -> Fail-Closed skipped!
(reset-mir-slp-stats!)
(proof-reset-fn-disjoint-bases!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function slp_aliased_neg (params ()) (frame-size 16)
                   (body
                     (%block L0 ()
                       (%mov (%reg out) %arg0)
                       (%mov (%reg a) %arg1)
                       (%load-typed f64 (%freg va0) (%reg a) 0)
                       (%fadd (%freg va0) (%freg va0))
                       (%store-typed f64 (%reg out) 0 (%freg va0))
                       (%load-typed f64 (%freg va1) (%reg a) 8)
                       (%fadd (%freg va1) (%freg va1))
                       (%store-typed f64 (%reg out) 8 (%freg va1))
                       (%return 0)))))))
       (opt (mir-ssa-slp-vectorize-optimize prog))
       (st (mir-slp-stats)))
  (assert-equal "2.2a aliased pointers produce 0 vectorized trees"
                0 (cdr (assq 'trees-vectorized st)))
  (assert-true "2.2b aliased pointers record alias-reject"
               (> (cdr (assq 'alias-rejects st)) 0))
  (assert-equal "2.2c aliased function stays untouched (Fail-Closed)" prog opt))

;; 2.3 Positive Same-Base Non-Overlapping Offsets (no PCO needed: a[0..1] <- a[2..3] + a[4..5])
(reset-mir-slp-stats!)
(proof-reset-fn-disjoint-bases!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function slp_same_base_disjoint (params ()) (frame-size 16)
                   (body
                     (%block L0 ()
                       (%mov (%reg p) %arg0)
                       (%load-typed i32 (%reg a0) (%reg p) 16)
                       (%load-typed i32 (%reg b0) (%reg p) 32)
                       (%add (%reg a0) (%reg b0))
                       (%store-typed i32 (%reg p) 0 (%reg a0))
                       (%load-typed i32 (%reg a1) (%reg p) 20)
                       (%load-typed i32 (%reg b1) (%reg p) 36)
                       (%add (%reg a1) (%reg b1))
                       (%store-typed i32 (%reg p) 4 (%reg a1))
                       (%load-typed i32 (%reg a2) (%reg p) 24)
                       (%load-typed i32 (%reg b2) (%reg p) 40)
                       (%add (%reg a2) (%reg b2))
                       (%store-typed i32 (%reg p) 8 (%reg a2))
                       (%load-typed i32 (%reg a3) (%reg p) 28)
                       (%load-typed i32 (%reg b3) (%reg p) 44)
                       (%add (%reg a3) (%reg b3))
                       (%store-typed i32 (%reg p) 12 (%reg a3))
                       (%return 0)))))))
       (opt (mir-ssa-slp-vectorize-optimize prog))
       (st (mir-slp-stats)))
  (assert-equal "2.3a same-base disjoint 4x i32 vectorizes without PCO"
                1 (cdr (assq 'trees-vectorized st)))
  (assert-true "2.3b emits %vadd-i32x4" (o4-tree-has-op? opt '%vadd-i32x4)))

;; 2.4 Negative Test: Same-Base OVERLAPPING store->load dependence (p[4] written before p[4] read!)
(reset-mir-slp-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function slp_same_base_overlap (params ()) (frame-size 16)
                   (body
                     (%block L0 ()
                       (%mov (%reg p) %arg0)
                       (%load-typed i32 (%reg a0) (%reg p) 0)
                       (%load-typed i32 (%reg b0) (%reg p) 16)
                       (%add (%reg a0) (%reg b0))
                       (%store-typed i32 (%reg p) 4 (%reg a0))
                       (%load-typed i32 (%reg a1) (%reg p) 4)
                       (%load-typed i32 (%reg b1) (%reg p) 20)
                       (%add (%reg a1) (%reg b1))
                       (%store-typed i32 (%reg p) 8 (%reg a1))
                       (%load-typed i32 (%reg a2) (%reg p) 8)
                       (%load-typed i32 (%reg b2) (%reg p) 24)
                       (%add (%reg a2) (%reg b2))
                       (%store-typed i32 (%reg p) 12 (%reg a2))
                       (%load-typed i32 (%reg a3) (%reg p) 12)
                       (%load-typed i32 (%reg b3) (%reg p) 28)
                       (%add (%reg a3) (%reg b3))
                       (%store-typed i32 (%reg p) 16 (%reg a3))
                       (%return 0)))))))
       (opt (mir-ssa-slp-vectorize-optimize prog))
       (st (mir-slp-stats)))
  (assert-equal "2.4a loop-carried store->load overlap rejected (0 trees)"
                0 (cdr (assq 'trees-vectorized st)))
  (assert-true "2.4b overlap triggers alias-reject"
               (> (cdr (assq 'alias-rejects st)) 0)))

;; 2.5 Negative Test: %safepoint-poll in block -> Fail-Closed skipped
(reset-mir-slp-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function slp_safepoint_neg (params ()) (frame-size 16)
                   (body
                     (%block L0 ()
                       (%mov (%reg p) %arg0)
                       (%load-typed i32 (%reg a0) (%reg p) 16)
                       (%load-typed i32 (%reg b0) (%reg p) 32)
                       (%add (%reg a0) (%reg b0))
                       (%store-typed i32 (%reg p) 0 (%reg a0))
                       (%safepoint-poll)
                       (%load-typed i32 (%reg a1) (%reg p) 20)
                       (%load-typed i32 (%reg b1) (%reg p) 36)
                       (%add (%reg a1) (%reg b1))
                       (%store-typed i32 (%reg p) 4 (%reg a1))
                       (%load-typed i32 (%reg a2) (%reg p) 24)
                       (%load-typed i32 (%reg b2) (%reg p) 40)
                       (%add (%reg a2) (%reg b2))
                       (%store-typed i32 (%reg p) 8 (%reg a2))
                       (%load-typed i32 (%reg a3) (%reg p) 28)
                       (%load-typed i32 (%reg b3) (%reg p) 44)
                       (%add (%reg a3) (%reg b3))
                       (%store-typed i32 (%reg p) 12 (%reg a3))
                       (%return 0)))))))
       (opt (mir-ssa-slp-vectorize-optimize prog))
       (st (mir-slp-stats)))
  (assert-equal "2.5 safepoint-poll block skipped Fail-Closed"
                0 (cdr (assq 'trees-vectorized st))))

;; 2.6 Negative Test: Forged raw %proof-seal (CWE-807) -> Fail-Closed rejected!
(reset-mir-slp-stats!)
(let* ((forged '(%lir-program
                 (%lir-functions
                   (%lir-function slp_forged_seal (params ()) (frame-size 16)
                     (body
                       (%block L0 ()
                         (%proof-seal fake-cap ((non-overlapping? out a))
                           (%mov (%reg out) %arg0))
                         (%mov (%reg a) %arg1)
                         (%load-typed f64 (%freg va0) (%reg a) 0)
                         (%fadd (%freg va0) (%freg va0))
                         (%store-typed f64 (%reg out) 0 (%freg va0))
                         (%load-typed f64 (%freg va1) (%reg a) 8)
                         (%fadd (%freg va1) (%freg va1))
                         (%store-typed f64 (%reg out) 8 (%freg va1))
                         (%return 0)))))))
       (opt (mir-ssa-slp-vectorize-optimize forged)))
  (assert-equal "2.6 forged %proof-seal rejected Fail-Closed" forged opt))

;;; -----------------------------------------------------------------------
;;; Group 3: All 18 Vector Opcodes on <lir-vm> & All 5 Backends
;;; -----------------------------------------------------------------------
(print-group "=== Group 3: 18 Vector Opcodes across <lir-vm> & 5 Backends ===")

(let* ((vec-prog
        '(%lir-program
           (strings ())
           (stackmaps ())
           (%lir-functions
             (%lir-function vec_all_ops (params ()) (frame-size 128)
               (body
                 ;; Stack scratch at unaligned offsets -115, -99, -83 (CWE-119/125/787!)
                 ;; 1. Test i32x4 wraparound add/sub + splat: (0xFFFFFFFF, 10, -5, 100) + (1, 1, 1, 1)
                 (%mov %tmp0 4294967295)
                 (%store-typed i32 %sp -115 %tmp0)
                 (%mov %tmp0 10)
                 (%store-typed i32 %sp -111 %tmp0)
                 (%mov %tmp0 -5)
                 (%store-typed i32 %sp -107 %tmp0)
                 (%mov %tmp0 100)
                 (%store-typed i32 %sp -103 %tmp0)
                 (%vload-128 %f1 %sp -115)
                 (%mov %tmp0 1)
                 (%vsplat-i32x4 %f2 %tmp0)
                 (%vadd-i32x4 %f1 %f2)
                 (%vmov-128 %f3 %f1)
                 (%vsub-i32x4 %f3 %f2)
                 (%vstore-128 %sp -99 %f1)
                 ;; Check wrapped lane0=0, lane1=11, lane2=-4, lane3=101 -> sum = 108
                 (%load-typed i32 %arg0 %sp -99)
                 (%load-typed i32 %arg1 %sp -95)
                 (%load-typed i32 %arg2 %sp -91)
                 (%load-typed i32 %arg3 %sp -87)
                 (%add %arg0 %arg1)
                 (%add %arg0 %arg2)
                 (%add %arg0 %arg3)
                 ;; 2. Test i64x2 add/sub/xor/and/or + splat
                 (%mov %tmp0 15)
                 (%vsplat-i64x2 %f4 %tmp0)
                 (%mov %tmp0 6)
                 (%vsplat-i64x2 %f5 %tmp0)
                 (%vadd-i64x2 %f4 %f5)     ;; 21, 21
                 (%vsub-i64x2 %f4 %f5)     ;; 15, 15
                 (%vxor-128 %f4 %f5)       ;; 9, 9
                 (%vand-128 %f4 %f5)       ;; 0, 0
                 (%vor-128 %f4 %f5)        ;; 6, 6
                 (%vstore-128 %sp -83 %f4)
                 (%load %tmp1 %sp -83)
                 (%add %arg0 %tmp1)        ;; 108 + 6 = 114
                 (%load %tmp1 %sp -75)
                 (%add %arg0 %tmp1)        ;; 114 + 6 = 120
                 ;; 3. Test f64x2 pack/add/sub/mul/div/extract
                 (%mov %tmp0 10)
                 (%sitofp %f6 %tmp0)
                 (%mov %tmp0 20)
                 (%sitofp %f7 %tmp0)
                 (%vpack-f64x2 %f8 %f6 %f7)   ;; (10.0, 20.0)
                 (%mov %tmp0 2)
                 (%sitofp %f9 %tmp0)
                 (%vpack-f64x2 %f10 %f9 %f9)  ;; (2.0, 2.0)
                 (%vadd-f64x2 %f8 %f10)       ;; (12.0, 22.0)
                 (%vmul-f64x2 %f8 %f10)       ;; (24.0, 44.0)
                 (%vsub-f64x2 %f8 %f10)       ;; (22.0, 42.0)
                 (%vdiv-f64x2 %f8 %f10)       ;; (11.0, 21.0)
                 (%vextract-f64x2 %f11 %f8 0) ;; 11.0
                 (%vextract-f64x2 %f12 %f8 1) ;; 21.0
                 (%fptosi %tmp0 %f11)
                 (%add %arg0 %tmp0)           ;; 120 + 11 = 131
                 (%fptosi %tmp0 %f12)
                 (%add %arg0 %tmp0)           ;; 131 + 21 = 152
                 (%mov %ret %arg0)
                 (%return %ret))))
           (%lir-main (frame-size 16)
             (body
               (%direct-call vec_all_ops 0)
               (%return %ret)))))
       (valid? (and (L_lir_core? vec-prog) (validate-core-lir vec-prog)
                    (L_lir_mach? vec-prog) (validate-mach-lir vec-prog)))
       (vm-res (o4-eval-vm vec-prog))
       (x86-lines (o4-capture-emit (lambda () (emit-x86-64 vec-prog 'none))))
       (c-lines (o4-capture-emit (lambda () (emit-c vec-prog 'none))))
       (arm-lines (o4-capture-emit (lambda () (emit-aarch64 vec-prog 'none))))
       (scm-lines (o4-capture-emit (lambda () (emit-scheme vec-prog 'none))))
       (wasm-bv (build-wasm32-module-bv vec-prog 'none)))
  (assert-true "3.1 all 18 vector opcodes pass L_lir_core & L_lir_mach verifier" valid?)
  (assert-equal "3.2 <lir-vm> executes all 18 vector opcodes at unaligned offsets = 152"
                (cons 'ok 152) vm-res)
  (assert-true "3.3 x86-64 emits unaligned movupd (never movapd/movdqa)"
               (and (o4-lines-contain? x86-lines "movupd")
                    (not (o4-lines-contain? x86-lines "movapd"))
                    (not (o4-lines-contain? x86-lines "movdqa"))))
  (assert-true "3.4 x86-64 emits addpd/subpd/mulpd/divpd/paddd/psubd/paddq/psubq/pxor/pand/por"
               (and (o4-lines-contain? x86-lines "addpd")
                    (o4-lines-contain? x86-lines "subpd")
                    (o4-lines-contain? x86-lines "mulpd")
                    (o4-lines-contain? x86-lines "divpd")
                    (o4-lines-contain? x86-lines "paddd")
                    (o4-lines-contain? x86-lines "psubd")
                    (o4-lines-contain? x86-lines "paddq")
                    (o4-lines-contain? x86-lines "psubq")
                    (o4-lines-contain? x86-lines "pxor")
                    (o4-lines-contain? x86-lines "pand")
                    (o4-lines-contain? x86-lines "por")))
  (assert-true "3.5 Portable C emits clean UB-safe scalar lowering with reg_vhi"
               (o4-lines-contain? c-lines "reg_vhi"))
  (assert-true "3.6 AArch64 emits clean dual-D-reg scalar lowering (d17..d28)"
               (o4-lines-contain? arm-lines "d17"))
  (assert-true "3.7 Scheme backend emits clean pure-R7RS lowering"
               (o4-lines-contain? scm-lines "scm-vadd-i32x2"))
  (assert-true "3.8 Wasm32 native backend emits valid Wasm binary header"
               (and (bytevector? wasm-bv)
                    (>= (bytevector-length wasm-bv) 8)
                    (= (bytevector-u8-ref wasm-bv 0) 0)
                    (= (bytevector-u8-ref wasm-bv 1) 97)
                    (= (bytevector-u8-ref wasm-bv 2) 115)
                    (= (bytevector-u8-ref wasm-bv 3) 109))))

;;; -----------------------------------------------------------------------
;;; Group 4: Pass Manager Registration & Contracts
;;; -----------------------------------------------------------------------
(print-group "=== Group 4: Pass Manager Registration & Contracts ===")

(init-default-pass-registry!)
(assert-true "4.1 pass-132a7-mir-loop-unroll is registered"
             (pass-registered? 'pass-132a7-mir-loop-unroll))
(assert-true "4.2 pass-132a8-mir-slp-vec is registered"
             (pass-registered? 'pass-132a8-mir-slp-vec))
(assert-true "4.3 pass-registry contracts remain 100% valid"
             (and (check-pass-registry-contracts *aot-native-pipeline-passes*)
                  (check-pass-registry-contracts '(pass-132a7-mir-loop-unroll pass-132a8-mir-slp-vec))))

(test-end)
