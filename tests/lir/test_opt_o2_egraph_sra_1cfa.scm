;;; =======================================================================
;;; Test Suite: Optimization Phase O2 (Issue #1298)
;;;   Group 1: Bounded Basic-Block e-graph (132c0) + CWE-400 Budget Cutoffs
;;;   Group 2: C99 Local Struct SRA (132b2) + Fail-Closed Guards
;;;   Group 3: Shared MIR Pure-Leaf Inliner (132c8) + Budgets
;;;   Group 4: Budgeted Selective 1-CFA (080b) + Multi-Site Specialization
;;;   Group 5: Pass Manager DAG Contracts & O2 Picopass/Femtopass Rules
;;; =======================================================================

(test-begin "Optimization Phase O2: e-graph, C99 SRA, MIR Inline & 1-CFA (#1298)")

;;; -----------------------------------------------------------------------
;;; Group 1: Bounded Basic-Block e-graph (132c0_mir_egraph.scm)
;;; -----------------------------------------------------------------------
(print-group "=== Group 1: Bounded Basic-Block e-graph (132c0) ===")

(reset-mir-egraph-stats!)

;; 1.1 Algebraic identity: x + 0 -> x
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_add0 (params ((%reg x)))
                   (body
                     (%block L0 ()
                       (%mov (%reg t1) (%reg x))
                       (%add (%reg t1) 0)
                       (%return (%reg t1))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (st (mir-egraph-stats)))
  (assert-true "1.1 eg_add0 rewrites x + 0 to %mov"
               (> (cdr (assq 'rewrites-applied st)) 0))
  (let* ((fn (cadr (assq '%lir-functions (cdr opt))))
         (insts (cdddr (car (cdr (assq 'body (cddr fn)))))))
    (assert-equal "1.1b eg_add0 replaces add-0 with mov copy"
                  '(%mov (%reg t1) (%reg x))
                  (car insts))))

;; 1.2 Strength reduction: x * 8 -> x << 3
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_mul8 (params ((%reg x)))
                   (body
                     (%block L0 ()
                       (%mov (%reg t1) (%reg x))
                       (%imul (%reg t1) 8)
                       (%return (%reg t1))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn)))))))
  (assert-true "1.2 eg_mul8 lowers %imul 8 to %shl 3"
               (let has-shl? ((xs insts))
                 (and (pair? xs)
                      (or (and (pair? (car xs)) (eq? (caar xs) '%shl) (= (caddar xs) 3))
                          (has-shl? (cdr xs)))))))

;; 1.3 Self-cancellation: x - x -> 0 and x ^ x -> 0
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_cancel (params ((%reg x)))
                   (body
                     (%block L0 ()
                       (%mov (%reg t1) (%reg x))
                       (%sub (%reg t1) (%reg x))
                       (%mov (%reg t2) (%reg x))
                       (%bit-xor (%reg t2) (%reg x))
                       (%return (%reg t1))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn)))))))
  (assert-equal "1.3a eg_cancel folds x - x -> 0" '(%mov (%reg t1) 0) (list-ref insts 0))
  (assert-equal "1.3b eg_cancel folds x ^ x -> 0" '(%mov (%reg t2) 0) (list-ref insts 1)))

;; 1.4 Trapping op Fail-Closed: %idiv must NOT be touched or reordered
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_div (params ((%reg x) (%reg y)))
                   (body
                     (%block L0 ()
                       (%mov (%reg t1) (%reg x))
                       (%idiv (%reg t1) (%reg y))
                       (%return (%reg t1))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (st (mir-egraph-stats)))
  (assert-equal "1.4 eg_div leaves trapping %idiv untouched (0 rewrites)"
                0
                (cdr (assq 'rewrites-applied st)))
  (assert-equal "1.4b eg_div preserves input IR exactly" prog opt))

;; 1.5 Constant-folded chain: (x + 3) + 5 -> x + 8 (associativity + constant fold)
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_fold (params ())
                   (body
                     (%block L0 ()
                       (%mov (%reg t1) 10)
                       (%add (%reg t1) 3)
                       (%mov (%reg t2) (%reg t1))
                       (%add (%reg t2) 5)
                       (%return (%reg t2))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn)))))))
  (assert-true "1.5 eg_fold evaluates constant chain to 18"
               (let has-18? ((xs insts))
                 (and (pair? xs)
                      (or (equal? (car xs) '(%mov (%reg t2) 18))
                          (has-18? (cdr xs)))))))

;; 1.6 CWE-400 adversarial budget cutoffs (enodes, fuel, iters)
(let ((orig-nodes (mir-egraph-max-enodes))
      (orig-iters (mir-egraph-max-iters))
      (orig-fuel (mir-egraph-max-fuel)))
  (dynamic-wind
    (lambda ()
      (reset-mir-egraph-stats!)
      (set-mir-egraph-max-enodes! 6)
      (set-mir-egraph-max-iters! 1)
      (set-mir-egraph-max-fuel! 8))
    (lambda ()
      (let* ((prog '(%lir-program
                     (%lir-functions
                       (%lir-function eg_cwe400 (params ((%reg a) (%reg b) (%reg c)))
                         (body
                           (%block L0 ()
                             (%mov (%reg t1) (%reg a))
                             (%add (%reg t1) (%reg b))
                             (%mov (%reg t2) (%reg t1))
                             (%add (%reg t2) (%reg c))
                             (%mov (%reg t3) (%reg t2))
                             (%imul (%reg t3) 8)
                             (%mov (%reg t4) (%reg t3))
                             (%bit-xor (%reg t4) (%reg a))
                             (%return (%reg t4))))))))
             (opt (mir-ssa-egraph-optimize prog))
             (st (mir-egraph-stats)))
        (assert-true "1.6a CWE-400 budget cutoff triggers cleanly without hang"
                     (> (cdr (assq 'budget-cutoffs st)) 0))
        (assert-true "1.6b CWE-400 cutoff returns valid %lir-program"
                     (and (pair? opt) (eq? (car opt) '%lir-program)))))
    (lambda ()
      (set-mir-egraph-max-enodes! orig-nodes)
      (set-mir-egraph-max-iters! orig-iters)
      (set-mir-egraph-max-fuel! orig-fuel))))

;; 1.7 Width-aware i32/u32 constant folding + MIR-TYPE strict verifier (#1391)
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_w32_fold (params ())
                   (body
                     (%block L0 ()
                       (%mov (%reg i32 t1) 2147483647)
                       (%add (%reg i32 t1) 1)
                       (%mov (%reg u32 t2) 4294967295)
                       (%add (%reg u32 t2) 1)
                       (%return (%reg u32 t2))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn))))))
       (st-res (verify-mir-ssa-strict-types opt)))
  (assert-true "1.7a i32 wrap-around constant fold produces -2147483648"
               (member '(%mov (%reg i32 t1) -2147483648) insts))
  (assert-true "1.7b u32 wrap-around constant fold produces 0"
               (member '(%mov (%reg u32 t2) 0) insts))
  (assert-true "1.7c i32/u32 folded MIR passes strict MIR-TYPE checker"
               (and (pair? st-res) (eq? (car st-res) #t))))

;; 1.8 (%trunc i32 (%zext u64 x_u32)) -> (%mov dst x_u32) preserving original mty
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_zext_trunc_rt (params ((%reg u32 x)))
                   (body
                     (%block L0 ()
                       (%zext u64 (%reg u64 t1) (%reg u32 x))
                       (%trunc i32 (%reg i32 t2) (%reg u64 t1))
                       (%return (%reg i32 t2))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn))))))
       (st-res (verify-mir-ssa-strict-types opt)))
  (assert-true "1.8a (%trunc i32 (%zext u64 x_u32)) eliminates to %mov preserving (%reg u32 x)"
               (member '(%mov (%reg i32 t2) (%reg u32 x)) insts))
  (assert-true "1.8b roundtrip elimination passes strict MIR-TYPE checker"
               (and (pair? st-res) (eq? (car st-res) #t))))

;; 1.9 Proven-u32 %bit-and 0xFFFFFFFF & redundant %zext u64 elimination + const fold
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_proven_u32 (params ((%reg u32 src)))
                   (body
                     (%block L0 ()
                       (%load-typed u32 (%reg u32 ld) %arg0 0)
                       (%zext u64 (%reg u64 w1) (%reg u32 ld))
                       (%mov (%reg u64 w2) (%reg u64 w1))
                       (%bit-and (%reg u64 w2) 4294967295)
                       (%zext u64 (%reg u64 w3) (%reg u64 w1))
                       (%zext u64 (%reg u64 kc) -1)
                       (%sext i64 (%reg i64 sc) -1)
                       (%return (%reg u64 w3))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn))))))
       (st-res (verify-mir-ssa-strict-types opt)))
  (assert-true "1.9a (%bit-and x_proven_u32 4294967295) eliminated to %mov"
               (and (member '(%mov (%reg u64 w2) (%reg u64 w1)) insts)
                    (not (let has-and? ((xs insts))
                           (and (pair? xs)
                                (or (eq? (caar xs) '%bit-and)
                                    (has-and? (cdr xs))))))))
  (assert-true "1.9b redundant (%zext u64 w3 w1) on proven-u32 eliminated to %mov"
               (and (member '(%mov (%reg u64 w3) (%reg u64 w1)) insts)
                    (not (member '(%zext u64 (%reg u64 w3) (%reg u64 w1)) insts))))
  (assert-true "1.9c (%zext u64 -1) folds to 4294967295 while (%sext i64 -1) folds to -1"
               (and (member '(%mov (%reg u64 kc) 4294967295) insts)
                    (member '(%mov (%reg i64 sc) -1) insts)))
  (assert-true "1.9d proven-u32 rewrites pass strict MIR-TYPE checker"
               (and (pair? st-res) (eq? (car st-res) #t))))

;; 1.10 Fail-Closed negative tests: NEVER eliminate %sext or %bit-and on unproved i32/i64
(reset-mir-egraph-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function eg_fail_closed (params ((%reg i32 sx) (%reg i64 unproved)))
                   (body
                     (%block L0 ()
                       (%sext i64 (%reg i64 s1) (%reg i32 sx))
                       (%mov (%reg i64 s2) (%reg i64 s1))
                       (%bit-and (%reg i64 s2) 4294967295)
                       (%zext u64 (%reg u64 z1) (%reg i64 unproved))
                       (%return (%reg u64 z1))))))))
       (opt (mir-ssa-egraph-optimize prog))
       (fn (cadr (assq '%lir-functions (cdr opt))))
       (insts (cdddr (car (cdr (assq 'body (cddr fn))))))
       (st (mir-egraph-stats))
       (st-res (verify-mir-ssa-strict-types opt)))
  (assert-equal "1.10a Fail-Closed leaves %sext and unproved %zext/%bit-and untouched (0 rewrites)"
                0
                (cdr (assq 'rewrites-applied st)))
  (assert-equal "1.10b Fail-Closed preserves exact input IR" prog opt)
  (assert-true "1.10c Fail-Closed preserves %sext instruction"
               (member '(%sext i64 (%reg i64 s1) (%reg i32 sx)) insts))
  (assert-true "1.10d Fail-Closed IR passes strict MIR-TYPE checker"
               (and (pair? st-res) (eq? (car st-res) #t))))

;;; -----------------------------------------------------------------------
;;; Group 2: C99 Local Struct SRA (132b2_c99_sra.scm)
;;; -----------------------------------------------------------------------
(print-group "=== Group 2: C99 Local Struct SRA (132b2) ===")

(let ((prev-c99 (car *lir-c99-mode*)))
  (dynamic-wind
    (lambda () (lir-set-c99-mode! #t) (reset-c99-sra-stats!))
    (lambda ()
      ;; 2.1 Safe local-base field folding + loop field promotion
      (let* ((prog '(%lir-program
                     (%lir-functions
                       (%lir-function sra_loop_pos (params ()) (frame-size 32)
                         (body
                           (%mov %arg0 %sp)
                           (%add %arg0 -16)
                           (%store-typed i32 %arg0 0 1)
                           (%mov %arg0 0)
                           (%store-typed i32 %sp -12 2)
                           (%store %sp -8 0)
                           (%label .L_sra_loop)
                           (%load-typed i32 %ret %sp -16)
                           (%add %ret 1)
                           (%store-typed i32 %sp -16 %ret)
                           (%load-typed i32 %arg2 %sp -12)
                           (%add %arg2 2)
                           (%store-typed i32 %sp -12 %arg2)
                           (%load %arg1 %sp -8)
                           (%add %arg1 %ret)
                           (%store %sp -8 %arg1)
                           (%cmp %ret 10)
                           (%jump-cond jl .L_sra_loop)
                           (%load %ret %sp -8)
                           (%return))))))
             (opt (c99-sra-optimize prog))
             (st (c99-sra-stats))
             (fn (cadr (assq '%lir-functions (cdr opt))))
             (obody (cdr (assq 'body (cddr fn)))))
        (assert-true "2.1a SRA folded local struct base load/store"
                     (> (cdr (assq 'base-folds st)) 0))
        (assert-true "2.1b SRA promoted hot loop struct fields to registers"
                     (>= (cdr (assq 'fields-promoted st)) 2))
        (assert-true "2.1c SRA emitted valid %lir-function body"
                     (pair? obody)))

      ;; 2.2 Fail-Closed: overlapping union / type-pun fields must NOT be promoted
      (reset-c99-sra-stats!)
      (let* ((prog '(%lir-program
                     (%lir-functions
                       (%lir-function sra_union_neg (params ()) (frame-size 16)
                         (body
                           (%store-typed i64 %sp -8 0)
                           (%label .L_u)
                           (%load-typed i32 %ret %sp -8)
                           (%add %ret 1)
                           (%store-typed i32 %sp -8 %ret)
                           (%load %arg1 %sp -8)
                           (%cmp %arg1 5)
                           (%jump-cond jl .L_u)
                           (%return))))))
             (opt (c99-sra-optimize prog))
             (st (c99-sra-stats)))
        (assert-equal "2.2 SRA Fail-Closed skips overlapping i64/i32 union slot"
                      0
                      (cdr (assq 'fields-promoted st)))
        (assert-equal "2.2b sra_union_neg preserves body unchanged" prog opt))

      ;; 2.3 Fail-Closed: %memory-fence / %inline-asm / setjmp must NOT be promoted
      (reset-c99-sra-stats!)
      (let* ((prog '(%lir-program
                     (%lir-functions
                       (%lir-function sra_fence_neg (params ()) (frame-size 16)
                         (body
                           (%store-typed i32 %sp -8 0)
                           (%memory-fence)
                           (%label .L_f)
                           (%load-typed i32 %ret %sp -8)
                           (%add %ret 1)
                           (%store-typed i32 %sp -8 %ret)
                           (%cmp %ret 5)
                           (%jump-cond jl .L_f)
                           (%return))))))
             (opt (c99-sra-optimize prog))
             (st (c99-sra-stats)))
        (assert-equal "2.3 SRA Fail-Closed skips function with %memory-fence"
                      0
                      (cdr (assq 'fields-promoted st)))
        (assert-equal "2.3b sra_fence_neg preserves body unchanged" prog opt)))
    (lambda ()
      (lir-set-c99-mode! prev-c99))))

;;; -----------------------------------------------------------------------
;;; Group 3: Shared MIR Pure-Leaf Inliner (132c8_mir_inline.scm)
;;; -----------------------------------------------------------------------
(print-group "=== Group 3: Shared MIR Pure-Leaf Inliner (132c8) ===")

(reset-mir-inline-stats!)
(let* ((prog '(%lir-program
               (%lir-functions
                 (%lir-function leaf_add1 (params ((%reg x)))
                   (body
                     (%block L0 ()
                       (%mov (%reg r) (%reg x))
                       (%add (%reg r) 1)
                       (%return (%reg r)))))
                 (%lir-function bad_sidefx (params ((%reg x)))
                   (body
                     (%block L0 ()
                       (%store %sp -8 (%reg x))
                       (%return (%reg x)))))
                 (%lir-function caller_fn (params ((%reg a)))
                   (body
                     (%block L0 ()
                       (%mov (%reg res) (%direct-call leaf_add1 (%reg a)))
                       (%mov (%reg res2) (%direct-call bad_sidefx (%reg res)))
                       (%return (%reg res2))))))))
       (opt (mir-ssa-inline-optimize prog))
       (st (mir-inline-stats)))
  (assert-equal "3.1 MIR inliner marks only leaf_add1 eligible (rejects bad_sidefx)"
                1
                (cdr (assq 'eligible-callees st)))
  (assert-equal "3.2 MIR inliner inlines exactly 1 call site"
                1
                (cdr (assq 'sites-inlined st)))
  (let* ((caller (list-ref (cdr (assq '%lir-functions (cdr opt))) 2))
         (cinsts (cdddr (car (cdr (assq 'body (cddr caller)))))))
    (assert-false "3.3 leaf_add1 direct-call removed from caller"
                  (let has? ((xs cinsts))
                    (and (pair? xs)
                         (or (equal? (car xs) '(%mov (%reg res) (%direct-call leaf_add1 (%reg a))))
                             (has? (cdr xs))))))
    (assert-true "3.4 bad_sidefx direct-call preserved (Fail-Closed)"
                 (let has? ((xs cinsts))
                   (and (pair? xs)
                        (or (equal? (car xs) '(%mov (%reg res2) (%direct-call bad_sidefx (%reg res))))
                            (has? (cdr xs))))))))

;;; -----------------------------------------------------------------------
;;; Group 4: Budgeted Selective 1-CFA (080b_cfa_monomorph.scm)
;;; -----------------------------------------------------------------------
(print-group "=== Group 4: Budgeted Selective 1-CFA (080b) ===")

(reset-cfa-state!)
(let* ((prog '(%program
               ((define my-apply-twice (lambda (f x) (f (f x)))))
               (let ((inc (lambda (n) (+ n 1)))
                     (dbl (lambda (n) (* n 2))))
                 (+ (fold inc 0 xs)
                    (fold dbl 1 ys)))))
       (sites (cfa-1cfa-analyze-program prog))
       (st (cfa-1cfa-stats)))
  (assert-equal "4.1 selective 1-CFA resolves both whitelisted fold call sites"
                2
                (cdr (assq 'sites-resolved st)))
  (assert-equal "4.2 get-cfa-1cfa-site-targets returns 2 contexts for fold"
                2
                (length (get-cfa-1cfa-site-targets 'fold))))

;; 4.3 Multi-site local HOF letrec loop specialization (where 0-CFA sees 2 distinct lambdas)
(reset-cfa-state!)
(let* ((prog '(%program
               ()
               (let ((inc (lambda (n) (+ n 1)))
                     (dbl (lambda (n) (* n 2))))
                 (letrec ((loop (lambda (f k)
                                  (if (= k 0)
                                      0
                                      (+ (f k) (loop f (- k 1)))))))
                   (+ (loop inc 5) (loop dbl 5))))))
       (_ (cfa-analyze-program prog))
       (spec (cfa-monomorphize-all prog))
       (st (cfa-1cfa-stats)))
  (assert-equal "4.3a selective 1-CFA creates 2 clones for multi-site letrec loop"
                2
                (cdr (assq 'clones-created st)))
  (assert-true "4.3b specialized program contains loop_1cfa_0 and loop_1cfa_1"
               (letrec ((has-sym? (lambda (t s)
                                    (cond ((eq? t s) #t)
                                          ((pair? t) (or (has-sym? (car t) s) (has-sym? (cdr t) s)))
                                          (else #f)))))
                 (and (has-sym? spec 'loop_1cfa_0)
                      (has-sym? spec 'loop_1cfa_1)))))

;; 4.4 Selective 1-CFA context budget cutoff
(let ((orig-max (car *cfa-1cfa-max-contexts-per-fn*)))
  (dynamic-wind
    (lambda () (set-car! *cfa-1cfa-max-contexts-per-fn* 2) (reset-cfa-state!))
    (lambda ()
      (let* ((prog '(%program
                     ()
                     (begin
                       (map (lambda (x) (+ x 1)) xs)
                       (map (lambda (x) (+ x 2)) xs)
                       (map (lambda (x) (+ x 3)) xs))))
             (_ (cfa-1cfa-analyze-program prog))
             (st (cfa-1cfa-stats)))
        (assert-equal "4.4a 1-CFA caps resolved contexts at max=2"
                      2
                      (cdr (assq 'sites-resolved st)))
        (assert-equal "4.4b 1-CFA records 1 budget cutoff"
                      1
                      (cdr (assq 'budget-cutoffs st)))))
    (lambda ()
      (set-car! *cfa-1cfa-max-contexts-per-fn* orig-max))))

;;; -----------------------------------------------------------------------
;;; Group 5: Pass Manager DAG Contracts & Phase O2 Rules
;;; -----------------------------------------------------------------------
(print-group "=== Group 5: Pass Manager DAG Contracts & O2 Rules ===")

(init-default-pass-registry!)
(init-default-analysis-properties!)
(assert-true "5.1 validate-pass-registry-contracts passes for *aot-native-pipeline-passes* (incl. O2)"
             (validate-pass-registry-contracts *aot-native-pipeline-passes*))
(assert-true "5.2 validate-pass-registry-contracts passes for pass-132b2-c99-sra"
             (validate-pass-registry-contracts '(pass-132b2-c99-sra)))

(let ((expected-o2-rules
       '((rule-egraph-add-zero . pico)
         (rule-egraph-mul-pow2 . pico)
         (rule-egraph-sub-self . pico)
         (rule-egraph-xor-cancel . pico)
         (femto-c99-sra-field-access . femto)
         (rule-c99-sra-fold-base-load . pico))))
  (for-each (lambda (p)
              (let ((desc (nanopass-lookup-rule (car p))))
                (assert-true (string-append "5.3 rule registered: " (symbol->string (car p)))
                             (and (rule-descriptor? desc)
                                  (eq? (rule-kind desc) (cdr p))))))
            expected-o2-rules))

;;; -----------------------------------------------------------------------
;;; Group 6: Self-SAST Hygiene Regression Lock (src/lir/132c0_mir_egraph.scm, #1332)
;;; -----------------------------------------------------------------------
(print-group "=== Group 6: Self-SAST Hygiene Regression Lock (132c0) ===")

(let ((prev-sast? (self-sast-enabled?))
      (prev-sup? (diagnostic-suppress-output?)))
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (enable-self-sast!)
  (let ((ok? (sast-audit-scheme-file "src/lir/132c0_mir_egraph.scm"))
        (vcount (sast-violation-count)))
    (if (not prev-sast?) (disable-self-sast!))
    (set-diagnostic-suppress-output! prev-sup?)
    (assert-true "6.1 132c0_mir_egraph.scm passes Self-SAST file audit" ok?)
    (assert-equal "6.2 132c0_mir_egraph.scm has 0 Self-SAST violations/advisories" 0 vcount)))

;;; -----------------------------------------------------------------------
;;; Group 7: Strict Typed (%reg mty x) Preservation across 132c0/132c8 (#1388)
;;; -----------------------------------------------------------------------
(print-group "=== Group 7: Typed (%reg mty x) Preservation in 132c0/132c8 (#1388) ===")

(let* ((prog-eg '(%lir-program
                  (strings ())
                  (stackmaps ())
                  (%lir-functions
                    (%lir-function eg_typed_add0 (params (p_x)) (frame-size 16)
                      (body
                        (%block L0 ((%reg i64 x))
                          (%mov (%reg i64 t1) (%reg i64 x))
                          (%add (%reg i64 t1) 0)
                          (%return (%reg i64 t1))))))
                  (%lir-main (frame-size 0) (body (%return 0)))))
       (opt-eg (mir-ssa-egraph-optimize prog-eg))
       (fn-eg (cadr (assq '%lir-functions (cdr opt-eg))))
       (insts-eg (cdddr (car (cdr (assq 'body (cddr fn-eg)))))))
  (assert-equal "7.1 132c0 preserves (%reg i64 x) mty on algebraic rewrite"
                '(%mov (%reg i64 t1) (%reg i64 x))
                (car insts-eg))
  (assert-true "7.2 132c0 typed output passes L_mir_ssa_strict?"
               (and (L_mir_ssa_strict? opt-eg)
                    (validate-mir-ssa-strict opt-eg))))

(reset-mir-inline-stats!)
(let* ((prog-inl '(%lir-program
                   (%lir-functions
                     (%lir-function inc_typed (params ((%reg i64 p)))
                       (body
                         (%block L0 ()
                           (%mov (%reg i64 r) (%reg i64 p))
                           (%add (%reg i64 r) 1)
                           (%return (%reg i64 r)))))
                     (%lir-function caller_typed (params ((%reg i64 a)))
                       (body
                         (%block L0 ()
                           (%mov (%reg i64 res) (%direct-call inc_typed (%reg i64 a)))
                           (%return (%reg i64 res))))))))
       (opt-inl (mir-ssa-inline-optimize prog-inl))
       (st-inl (mir-inline-stats))
       (caller-out (list-ref (cdr (assq '%lir-functions (cdr opt-inl))) 1))
       (cbody (cdr (assq 'body (cddr caller-out)))))
  (assert-equal "7.3a 132c8 inlines typed callee" 1 (cdr (assq 'sites-inlined st-inl)))
  (assert-true "7.3b 132c8 pure-leaf inliner preserves (%reg i64 ...) without untyped (%reg sym) or bare vreg decay"
               (let chk ((node cbody))
                 (cond
                   ((not (pair? node)) #t)
                   ((eq? (car node) '%reg)
                    (and (= (length node) 3) (eq? (cadr node) 'i64) (symbol? (caddr node))))
                   ((and (eq? (car node) '%mov) (= (length node) 3))
                    (and (pair? (cadr node)) (eq? (car (cadr node)) '%reg)
                         (chk (cadr node)) (chk (caddr node))))
                   (else (and (chk (car node)) (chk (cdr node))))))))

(test-end "Optimization Phase O2: e-graph, C99 SRA, MIR Inline & 1-CFA (#1298)")
