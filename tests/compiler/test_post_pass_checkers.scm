;;; =======================================================================
;;; Post-Pass O(V+E) Result Checkers Test Suite (Issue #1052 / DSN-33-42 §7)
;;; Covers:
;;;   1. verify-ssa-dominance-and-phis (Cooper-Harvey-Kennedy doms, single-def, block-args)
;;;   2. verify-regalloc-equivalence    (Rideau & Leroy symbolic location map + ABI/clobber/sp)
;;;   3. verify-safepoint-stackmaps     (Backward managed slot liveness vs stackmap bitmap)
;;;   4. O(V+E) 100-block CFG scale test + unified gate + hook integration
;;; =======================================================================

(test-begin "Post-Pass O(V+E) Result Checkers (Issue #1052)")

;;; -----------------------------------------------------------------------
;;; Group 1: SSA Dominance, Single-Def & Block-Arg Parity Checker
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: verify-ssa-dominance-and-phis ---\n")

(define *ssa-valid-prog*
  '(%lir-program
    (strings ())
    (stackmaps ())
    (%lir-functions
     (%lir-function diamond_ssa (params ()) (frame-size 16)
       (body
        (%block .L_entry ()
          (%mov (%reg v0) 10)
          (%cmp (%reg v0) 5)
          (%jump-if (%flags) .L_then ((%reg v0)) .L_else ((%reg v0))))
        (%block .L_then (vt)
          (%add (%reg v1) (%reg vt) 1)
          (%jump .L_join ((%reg v1))))
        (%block .L_else (ve)
          (%sub (%reg v2) (%reg ve) 1)
          (%jump .L_join ((%reg v2))))
        (%block .L_join (vj)
          (%mov %ret (%reg vj))
          (%return)))))
    (%lir-main (frame-size 16)
      (body (%direct-call diamond_ssa 16 #f) (%return %ret)))))

(define *ssa-loop-prog*
  '(%lir-program
    (strings ())
    (stackmaps ())
    (%lir-functions
     (%lir-function loop_ssa (params ()) (frame-size 16)
       (body
        (%block .L_entry ()
          (%mov (%reg v0) 0)
          (%jump .L_hdr ((%reg v0))))
        (%block .L_hdr (vi)
          (%cmp (%reg vi) 10)
          (%jump-if (%flags) .L_body ((%reg vi)) .L_exit ((%reg vi))))
        (%block .L_body (vb)
          (%add (%reg vnext) (%reg vb) 1)
          (%jump .L_hdr ((%reg vnext))))
        (%block .L_exit (vres)
          (%mov %ret (%reg vres))
          (%return)))))
    (%lir-main (frame-size 16)
      (body (%direct-call loop_ssa 16 #f) (%return %ret)))))

(let ((r1 (verify-ssa-dominance-and-phis *ssa-valid-prog*))
      (r2 (verify-ssa-dominance-and-phis *ssa-loop-prog*)))
  (assert-equal "1.1 Valid diamond SSA passes" #t (car r1))
  (assert-equal "1.2 Diamond SSA counted 4 blocks" 4 (cdr (assq 'blocks (caddr r1))))
  (assert-equal "1.3 Valid loop SSA passes" #t (car r2)))

;; Test real C99 lowered through lir-to-mir-ssa
(let* ((c-src "
int main(void) {
  int acc = 0;
  for (int i = 0; i < 5; i++) {
    if ((i & 1) == 0) acc += i * 3; else acc += i + 1;
  }
  return acc;
}
")
       (lir (c99-compile-string-to-lir c-src "<ssa_real>" '((opt-level . 0))))
       (mir (lir-to-mir-ssa lir))
       (r3 (verify-ssa-dominance-and-phis mir)))
  (assert-equal "1.4 Real C99 lowered to MIR SSA passes checker" #t (car r3)))

;; Negative 1: Non-dominated use across diamond branches (v1 defined in .L_then used in .L_else)
(let* ((bad-dom
        '(%lir-program
          (strings ()) (stackmaps ())
          (%lir-functions
           (%lir-function bad_dom_fn (params ()) (frame-size 16)
             (body
              (%block .L_entry ()
                (%mov (%reg v0) 1)
                (%cmp (%reg v0) 0)
                (%jump-if (%flags) .L_then () .L_else ()))
              (%block .L_then ()
                (%mov (%reg v1) 42)
                (%jump .L_join ()))
              (%block .L_else ()
                (%mov (%reg v2) (%reg v1))
                (%jump .L_join ()))
              (%block .L_join ()
                (%mov %ret 0)
                (%return)))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-ssa-dominance-and-phis bad-dom)))
  (assert-equal "1.5 Rejects non-dominated vreg use" #f (car res))
  (assert-equal "1.6 Reason is ssa-dominance-violation" 'ssa-dominance-violation (cadr res)))

;; Negative 2: Block-arg arity mismatch on %jump
(let* ((bad-phi
        '(%lir-program
          (strings ()) (stackmaps ())
          (%lir-functions
           (%lir-function bad_phi_fn (params ()) (frame-size 16)
             (body
              (%block .L_entry ()
                (%mov (%reg v0) 7)
                (%jump .L_join ((%reg v0) (%reg v0))))
              (%block .L_join (x)
                (%mov %ret (%reg x))
                (%return)))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-ssa-dominance-and-phis bad-phi)))
  (assert-equal "1.7 Rejects %block edge arg arity mismatch" #f (car res))
  (assert-equal "1.8 Reason is ssa-phi-arity-mismatch" 'ssa-phi-arity-mismatch (cadr res)))

;; Negative 3: Duplicate SSA definition of same vreg
(let* ((bad-dup
        '(%lir-program
          (strings ()) (stackmaps ())
          (%lir-functions
           (%lir-function bad_dup_fn (params ()) (frame-size 16)
             (body
              (%block .L_entry ()
                (%mov (%reg v0) 1)
                (%mov (%reg v0) 2)
                (%mov %ret (%reg v0))
                (%return)))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-ssa-dominance-and-phis bad-dup)))
  (assert-equal "1.9 Rejects duplicate SSA vreg definition" #f (car res))
  (assert-equal "1.10 Reason is ssa-duplicate-def" 'ssa-duplicate-def (cadr res)))

;;; -----------------------------------------------------------------------
;;; Group 2: Regalloc Symbolic Equivalence Checker
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: verify-regalloc-equivalence ---\n")

(let* ((pre-valid
        '((%mov %arg0 42)
          (%store %sp -8 %arg0)
          (%add %arg0 1)
          (%load %arg1 %sp -8)
          (%mov %ret %arg1)
          (%return)))
       (post-valid
        '((%mov %arg0 42)
          (%mov %tmp2 %arg0)
          (%add %arg0 1)
          (%mov %arg1 %tmp2)
          (%mov %ret %arg1)
          (%return)))
       (res (verify-regalloc-equivalence pre-valid post-valid)))
  (assert-equal "2.1 Valid stack-slot -> callee-saved %tmp2 promotion passes" #t (car res)))

;; Valid reload after call
(let* ((pre-call-ok
        '((%mov %arg0 9)
          (%store %sp -8 %arg0)
          (%direct-call helper 16 #f)
          (%load %arg1 %sp -8)
          (%mov %ret %arg1)
          (%return)))
       (post-call-ok
        '((%mov %arg0 9)
          (%store %sp -8 %arg0)
          (%direct-call helper 16 #f)
          (%load %arg1 %sp -8)
          (%mov %ret %arg1)
          (%return)))
       (res (verify-regalloc-equivalence pre-call-ok post-call-ok)))
  (assert-equal "2.2 Unpromoted reload across call passes" #t (car res)))

;; Negative 1: Promoted register clobbered before read
(let* ((pre-clob
        '((%mov %arg0 11)
          (%store %sp -8 %arg0)
          (%load %arg1 %sp -8)
          (%return)))
       (post-clob
        '((%mov %arg0 11)
          (%mov %tmp2 %arg0)
          (%mov %tmp2 999)
          (%mov %arg1 %tmp2)
          (%return)))
       (res (verify-regalloc-equivalence pre-clob post-clob)))
  (assert-equal "2.3 Rejects clobbered promoted register" #f (car res))
  (assert-equal "2.4 Reason is regalloc-clobbered-value" 'regalloc-clobbered-value (cadr res)))

;; Negative 2: Caller-saved register held promoted across %direct-call without spill
(let* ((pre-call
        '((%mov %arg0 12)
          (%store %sp -8 %arg0)
          (%direct-call helper 16 #f)
          (%load %arg1 %sp -8)
          (%return)))
       (post-call
        '((%mov %arg0 12)
          (%mov %arg3 %arg0)
          (%direct-call helper 16 #f)
          (%mov %arg1 %arg3)
          (%return)))
       (res (verify-regalloc-equivalence pre-call post-call)))
  (assert-equal "2.5 Rejects caller-saved promoted reg held across call" #f (car res))
  (assert-equal "2.6 Reason is regalloc-caller-saved-across-call" 'regalloc-caller-saved-across-call (cadr res)))

;; Negative 3: %sp corrupted by arbitrary scratch arithmetic
(let* ((pre-sp '((%mov %ret 0) (%return)))
       (bad-sp '((%mov %sp 42) (%mov %ret 0) (%return)))
       (res (verify-regalloc-equivalence pre-sp bad-sp)))
  (assert-equal "2.7 Rejects %sp corruption in post-regalloc LIR" #f (car res))
  (assert-equal "2.8 Reason is regalloc-sp-corrupted" 'regalloc-sp-corrupted (cadr res)))

;;; -----------------------------------------------------------------------
;;; Group 3: GC Safepoint Stackmap Liveness Checker
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: verify-safepoint-stackmaps ---\n")

;; frame-size = 16 -> k=0 is off=-16, k=1 is off=-8 -> both live = bitmap 3
(let* ((valid-sm-prog
        '(%lir-program
          (strings ())
          (stackmaps ((__safepoint_1 16 3)))
          (%lir-functions
           (%lir-function gc_fn (params ()) (frame-size 16)
             (body
              (%label .L0)
              (%store %sp -16 %arg0)
              (%store %sp -8 %arg1)
              (%direct-call alloc_helper 16 __safepoint_1)
              (%load %arg0 %sp -16)
              (%load %arg1 %sp -8)
              (%add %arg0 %arg1)
              (%mov %ret %arg0)
              (%return))))
          (%lir-main (frame-size 16) (body (%direct-call gc_fn 16 #f) (%return %ret)))))
       (res (verify-safepoint-stackmaps valid-sm-prog)))
  (assert-equal "3.1 Valid stackmap covering live managed slots passes" #t (car res))
  (assert-equal "3.2 Audited 1 safepoint" 1 (cdr (assq 'safepoints (caddr res)))))

;; Dead slot before safepoint (or raw C99 int32 slot) need not be marked
(let* ((raw-and-dead-prog
        '(%lir-program
          (strings ())
          (stackmaps ((__safepoint_2 24 2))) ;; frame=24: -24 (k=0 raw dead/i32), -16 (k=1 live ptr bit 2)
          (%lir-functions
           (%lir-function gc_mixed (params ()) (frame-size 24)
             (body
              (%label .L0)
              (%store-typed i32 %sp -24 %arg0)
              (%store %sp -16 %arg1)
              (%direct-call alloc_helper 24 __safepoint_2)
              (%load-typed i32 %arg2 %sp -24)
              (%load %arg1 %sp -16)
              (%mov %ret %arg1)
              (%return))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-safepoint-stackmaps raw-and-dead-prog)))
  (assert-equal "3.3 Stackmap ignores raw i32 slot and validates managed slot" #t (car res)))

;; Negative 1: Live managed pointer slot (-8, bit k=1) missing from bitmap (bitmap=1 only marks -16)
(let* ((missing-bit-prog
        '(%lir-program
          (strings ())
          (stackmaps ((__safepoint_bad 16 1)))
          (%lir-functions
           (%lir-function gc_leak (params ()) (frame-size 16)
             (body
              (%label .L0)
              (%store %sp -16 %arg0)
              (%store %sp -8 %arg1)
              (%direct-call alloc_helper 16 __safepoint_bad)
              (%load %arg0 %sp -16)
              (%load %arg1 %sp -8)
              (%mov %ret %arg1)
              (%return))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-safepoint-stackmaps missing-bit-prog)))
  (assert-equal "3.4 Rejects safepoint missing live managed pointer bit in bitmap" #f (car res))
  (assert-equal "3.5 Reason is stackmap-missing-live-root" 'stackmap-missing-live-root (cadr res)))

;; Negative 2: Referenced safepoint label missing from (stackmaps ...) clause
(let* ((missing-lbl-prog
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%lir-function gc_nolbl (params ()) (frame-size 16)
             (body
              (%label .L0)
              (%store %sp -8 %arg0)
              (%direct-call alloc_helper 16 __safepoint_missing)
              (%load %arg0 %sp -8)
              (%return))))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-safepoint-stackmaps missing-lbl-prog)))
  (assert-equal "3.6 Rejects missing safepoint label in stackmaps table" #f (car res))
  (assert-equal "3.7 Reason is stackmap-label-missing" 'stackmap-label-missing (cadr res)))

;;; -----------------------------------------------------------------------
;;; Group 4: O(V+E) Scalability (100-block CFG) & Unified Gate Toggle
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: O(V+E) 100-Block CFG Scale & Pass Manager Toggle ---\n")

(let* ((n-blocks 100)
       (blocks
        (let loop ((i 0) (acc '()))
          (if (= i n-blocks)
              (reverse acc)
              (let ((lbl (string->symbol (string-append ".L_b" (number->string i))))
                    (v (string->symbol (string-append "v_" (number->string i)))))
                (cond
                  ((= i 0)
                   (loop (+ i 1)
                         (cons `(%block ,lbl ()
                                  (%mov (%reg ,v) 1)
                                  (%jump .L_b1 ((%reg ,v))))
                               acc)))
                  ((< i (- n-blocks 1))
                   (let ((nlbl (string->symbol (string-append ".L_b" (number->string (+ i 1)))))
                         (pv (string->symbol (string-append "p_" (number->string i)))))
                     (loop (+ i 1)
                           (cons `(%block ,lbl (,pv)
                                    (%add (%reg ,v) (%reg ,pv) 1)
                                    (%jump ,nlbl ((%reg ,v))))
                                 acc))))
                  (else
                   (loop (+ i 1)
                         (cons `(%block ,lbl (p_last)
                                  (%mov %ret (%reg p_last))
                                  (%return))
                               acc))))))))
       (big-ssa
        `(%lir-program
          (strings ()) (stackmaps ())
          (%lir-functions
           (%lir-function scale_100 (params ()) (frame-size 16)
             (body ,@blocks)))
          (%lir-main (frame-size 16) (body (%return)))))
       (res (verify-ssa-dominance-and-phis big-ssa))
       (res-all (verify-post-pass-invariants *ssa-valid-prog*)))
  (assert-equal "4.1 100-block SSA chain verifies cleanly in linear time" #t (car res))
  (assert-equal "4.2 100-block count matches 100" 100 (cdr (assq 'blocks (caddr res))))
  (assert-equal "4.3 Unified verify-post-pass-invariants passes" #t (car res-all))
  (assert-equal "4.4 Default post-pass-checkers-enabled? is #f" #f (post-pass-checkers-enabled?))
  (enable-post-pass-checkers!)
  (assert-equal "4.5 enable-post-pass-checkers! sets #t" #t (post-pass-checkers-enabled?))
  (assert-equal "4.6 Hook fires cleanly on valid MIR SSA" #t
                (post-pass-checkers-verify-step! 'pass-132-lir-braun-ssa *ssa-valid-prog* *ssa-valid-prog*))
  (disable-post-pass-checkers!)
  (assert-equal "4.7 disable-post-pass-checkers! restores #f" #f (post-pass-checkers-enabled?)))

;;; -----------------------------------------------------------------------
;;; Group 5: Strict MIR SSA Type Checker MIR-TYPE-001..004 (#1389)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Strict MIR SSA Type Checker MIR-TYPE-001..004 (#1389) ---\n")

(let ((strict-ok
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function strict_sum (params ()) (frame-size 16)
            (body
             (%block .L_e ()
               (%mov (%reg i64 v0) 10)
               (%trunc i32 (%reg i32 w0) (%reg i64 v0))
               (%jump .L_j ((%reg i32 w0))))
             (%block .L_j ((%reg i32 pj))
               (%sext i64 (%reg i64 res) (%reg i32 pj))
               (%mov %ret (%reg i64 res))
               (%return)))))
         (%lir-main (frame-size 16) (body (%return 0)))))
      (bad-001
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function b1 (params ()) (frame-size 16)
            (body (%block .L0 () (%mov (%reg untyped_v) 1) (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-002
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function b2 (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg i64 x) 1)
               (%add (%reg i32 x) 2)
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-003
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function b3 (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg i32 a) 5)
               (%jump .L1 ((%reg i32 a))))
             (%block .L1 ((%reg i64 p))
               (%mov %ret (%reg i64 p))
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-004
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function b4 (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg i64 k) 3)
               (%fadd (%reg i64 k2) (%reg i64 k))
               (%mov %ret (%reg i64 k2))
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-equal "5.1 Valid strict typed MIR passes verify-mir-ssa-strict-types"
                #t (car (verify-mir-ssa-strict-types strict-ok)))
  (enable-post-pass-checkers!)
  (assert-equal "5.2 Post-pass hook passes pass-132a0-mir-egraph on strict typed MIR"
                #t (post-pass-checkers-verify-step! 'pass-132a0-mir-egraph strict-ok strict-ok))
  (disable-post-pass-checkers!)
  (assert-equal "5.3 MIR-TYPE-001 rejects untyped (%reg x)"
                '(#f . mir-type-untyped-vreg)
                (let ((r (verify-mir-ssa-strict-types bad-001))) (cons (car r) (cadr r))))
  (assert-equal "5.4 MIR-TYPE-002 rejects def-use type mismatch"
                '(#f . mir-type-def-use-mismatch)
                (let ((r (verify-mir-ssa-strict-types bad-002))) (cons (car r) (cadr r))))
  (assert-equal "5.5 MIR-TYPE-003 rejects block edge arg width/type mismatch"
                '(#f . mir-type-block-arg-mismatch)
                (let ((r (verify-mir-ssa-strict-types bad-003))) (cons (car r) (cadr r))))
  (assert-equal "5.6 MIR-TYPE-004 rejects %fadd on i64 operand"
                '(#f . mir-type-opcode-mismatch)
                (let ((r (verify-mir-ssa-strict-types bad-004))) (cons (car r) (cadr r))))
  (let ((r-pp (verify-post-pass-invariants 'pass-132a2-mir-gvn bad-004 bad-004)))
    (assert-equal "5.7 verify-post-pass-invariants fails closed on MIR pass type violation"
                  #f (car r-pp))
    (assert-equal "5.8 verify-post-pass-invariants reports mir-type-opcode-mismatch"
                  'mir-type-opcode-mismatch (cadr r-pp))))

;;; -----------------------------------------------------------------------
;;; Group 6: MIR-TYPE-005 scheme-val GC Root Separation & Typed Stackmaps (#1390)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: MIR-TYPE-005 scheme-val GC Separation & Typed Stackmaps (#1390) ---\n")

(let ((gc-valid
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function gc_sep_ok (params ()) (frame-size 16)
            (body
             (%block .L_e ()
               (%mov (%reg i64 r0) 10)
               (%sitofp (%reg f64 f0) (%reg i64 r0))
               (%box-fixnum (%reg scheme-val sv_num) (%reg i64 r0))
               (%box-flonum (%reg scheme-val sv_flt) (%reg f64 f0))
               (%alloc (%reg scheme-val cell) 16 1)
               (%managed-write-barrier (%reg scheme-val cell) 8 (%reg scheme-val sv_num))
               (%mov (%reg scheme-val nilv) 63)
               (%jump .L_j ((%reg scheme-val cell) (%reg i64 r0))))
             (%block .L_j ((%reg scheme-val p_obj) (%reg i64 p_raw))
               (%unbox-fixnum (%reg i64 u0) (%reg scheme-val p_obj))
               (%add (%reg i64 sum) (%reg i64 u0))
               (%add (%reg i64 sum2) (%reg i64 p_raw))
               (%mov %ret (%reg scheme-val nilv))
               (%return)))))
         (%lir-main (frame-size 16) (body (%return 0)))))
      (bad-mov-confusion
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function bad_mv (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg i64 raw0) 7)
               (%mov (%reg scheme-val sv0) (%reg i64 raw0))
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-untagged-imm
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function bad_imm (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg scheme-val sv0) 7)
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-alu-on-sv
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function bad_alu (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg scheme-val sv0) 63)
               (%add (%reg scheme-val sv0) 4)
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-wb-raw
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function bad_wb (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%alloc (%reg scheme-val cell) 16 1)
               (%mov (%reg i64 rawv) 9)
               (%managed-write-barrier (%reg scheme-val cell) 8 (%reg i64 rawv))
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0)))))
      (bad-edge-confusion
       '(%lir-program
         (strings ()) (stackmaps ())
         (%lir-functions
          (%lir-function bad_edge (params ()) (frame-size 16)
            (body
             (%block .L0 ()
               (%mov (%reg i64 r0) 5)
               (%jump .L1 ((%reg i64 r0))))
             (%block .L1 ((%reg scheme-val sv_p))
               (%return)))))
         (%lir-main (frame-size 0) (body (%return 0))))))
  (assert-equal "6.1 Valid scheme-val vs raw separation passes verify-mir-ssa-strict-types"
                #t (car (verify-mir-ssa-strict-types gc-valid)))
  (assert-equal "6.2 MIR-TYPE-005 rejects i64 -> scheme-val %mov"
                '(#f . mir-type-gc-root-confusion)
                (let ((r (verify-mir-ssa-strict-types bad-mov-confusion))) (cons (car r) (cadr r))))
  (assert-equal "6.3 MIR-TYPE-005 rejects untagged immediate into scheme-val"
                '(#f . mir-type-gc-root-confusion)
                (let ((r (verify-mir-ssa-strict-types bad-untagged-imm))) (cons (car r) (cadr r))))
  (assert-equal "6.4 MIR-TYPE-005 rejects raw arithmetic directly on scheme-val"
                '(#f . mir-type-gc-root-confusion)
                (let ((r (verify-mir-ssa-strict-types bad-alu-on-sv))) (cons (car r) (cadr r))))
  (assert-equal "6.5 MIR-TYPE-005 rejects raw i64 passed to %managed-write-barrier"
                '(#f . mir-type-gc-root-confusion)
                (let ((r (verify-mir-ssa-strict-types bad-wb-raw))) (cons (car r) (cadr r))))
  (assert-equal "6.6 MIR-TYPE-005 rejects cross-GC block edge i64 -> scheme-val"
                '(#f . mir-type-gc-root-confusion)
                (let ((r (verify-mir-ssa-strict-types bad-edge-confusion))) (cons (car r) (cadr r)))))

;; Type-driven verify-safepoint-stackmaps: missing scheme-val (CWE-416), false-positive raw root (CWE-843), conflict
(let ((sm-typed-ok
       '(%lir-program
         (strings ())
         (stackmaps ((__sp_ok 16 2))) ;; frame=16: -16 (k=0 raw-bits=0), -8 (k=1 scheme-val=1) -> bitmap=2
         (%lir-functions
          (%lir-function gc_typed_ok (params ()) (frame-size 16)
            (body
             (%label .L0)
             (%store-typed raw-bits %sp -16 %arg0)
             (%store-typed scheme-val %sp -8 %arg1)
             (%direct-call alloc_helper 16 __sp_ok)
             (%load-typed raw-bits %arg0 %sp -16)
             (%load-typed scheme-val %arg1 %sp -8)
             (%mov %ret %arg1)
             (%return))))
         (%lir-main (frame-size 16) (body (%return)))))
      (sm-missing-sv
       '(%lir-program
         (strings ())
         (stackmaps ((__sp_uaf 16 0))) ;; missing -8 (k=1 scheme-val)
         (%lir-functions
          (%lir-function gc_typed_uaf (params ()) (frame-size 16)
            (body
             (%label .L0)
             (%store-typed scheme-val %sp -8 %arg1)
             (%direct-call alloc_helper 16 __sp_uaf)
             (%load-typed scheme-val %arg1 %sp -8)
             (%return))))
         (%lir-main (frame-size 16) (body (%return)))))
      (sm-false-pos-raw
       '(%lir-program
         (strings ())
         (stackmaps ((__sp_segv 16 3))) ;; bit k=0 (-16) falsely marked 1 on i64 raw slot!
         (%lir-functions
          (%lir-function gc_typed_fp (params ()) (frame-size 16)
            (body
             (%label .L0)
             (%store-typed i64 %sp -16 %arg0)
             (%store-typed scheme-val %sp -8 %arg1)
             (%direct-call alloc_helper 16 __sp_segv)
             (%load-typed i64 %arg0 %sp -16)
             (%load-typed scheme-val %arg1 %sp -8)
             (%return))))
         (%lir-main (frame-size 16) (body (%return)))))
      (sm-slot-conflict
       '(%lir-program
         (strings ())
         (stackmaps ((__sp_conf 16 2)))
         (%lir-functions
          (%lir-function gc_typed_conf (params ()) (frame-size 16)
            (body
             (%label .L0)
             (%store-typed raw-bits %sp -8 %arg0)
             (%store-typed scheme-val %sp -8 %arg1)
             (%direct-call alloc_helper 16 __sp_conf)
             (%load-typed scheme-val %arg1 %sp -8)
             (%return))))
         (%lir-main (frame-size 16) (body (%return))))))
  (assert-equal "6.7 Typed stackmap marking scheme-val (1) and raw-bits (0) passes"
                #t (car (verify-safepoint-stackmaps sm-typed-ok)))
  (assert-equal "6.8 Typed stackmap rejects missing live scheme-val root (CWE-416)"
                '(#f . stackmap-missing-live-root)
                (let ((r (verify-safepoint-stackmaps sm-missing-sv))) (cons (car r) (cadr r))))
  (assert-equal "6.9 Typed stackmap rejects false-positive GC bit on i64 raw slot (CWE-843)"
                '(#f . stackmap-false-positive-raw-root)
                (let ((r (verify-safepoint-stackmaps sm-false-pos-raw))) (cons (car r) (cadr r))))
  (assert-equal "6.10 Typed stackmap rejects mixed raw-bits vs scheme-val conflict on same slot"
                '(#f . stackmap-slot-type-conflict)
                (let ((r (verify-safepoint-stackmaps sm-slot-conflict))) (cons (car r) (cadr r))))
  (assert-equal "6.11 SSOT managed op predicates match %box-fixnum / %managed-write-barrier"
                #t (and (lir-managed-op-scheme-val-producer? '%box-fixnum)
                        (lir-managed-op-scheme-val-consumer? '%managed-write-barrier)
                        (lir-mty-gc-traced? 'scheme-val)
                        (not (lir-mty-gc-traced? 'ptr)))))

(test-end)
(assert-report)
