;;; =======================================================================
;;; Pass 132c5: MIR SSA Generic Loop Unrolling (Budgeted, CWE-400 Guarded)
;;; Path: src/lir/132c5_mir_loop_unroll.scm
;;; Conforms to DSN-33-12 Phase O4 & Issue #1300
;;;
;;; Capabilities:
;;;   1. Generic MIR SSA (%block CFG) innermost natural-loop unrolling:
;;;      - Constant trip count full unrolling (small loops <= max-full-trip)
;;;      - Budgeted 2x / 4x partial unrolling with remainder epilogue loop
;;;      - Reuses braun-detect-natural-loops & braun-ensure-loop-preheader
;;;      - Preserves SSA dominance & block-arg phi invariants (#1294)
;;;   2. C99 flat-label LIR innermost counted-loop unrolling:
;;;      - Constant trip count full unrolling & runtime 2x/4x + epilogue
;;;      - Overflow-safe 64-bit limit guard (limit <= 0 -> epilogue)
;;;   3. Strict CWE-400 budgets & explicit fuel guards (SAST-SELFHOST-008-FUEL):
;;;      - Max unroll factor (default 4, tiny full-unroll max 8)
;;;      - Max body inst count (default 32)
;;;      - Max added insts per function (default 256)
;;;      - Innermost loops only (no nested exponential blowup)
;;;
;;; Self-hosting constraints:
;;;   - Binary + and * only, zero lexical set!, zero first-class car/cdr
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Budgets & Statistics
;;; -----------------------------------------------------------------------

(define *mir-unroll-max-factor* (cons 4 '()))
(define *mir-unroll-max-full-trip* (cons 8 '()))
(define *mir-unroll-max-body-insts* (cons 32 '()))
(define *mir-unroll-max-fn-added-insts* (cons 256 '()))
(define *mir-unroll-max-fuel* (cons 512 '()))

(define (mir-unroll-max-factor) (car *mir-unroll-max-factor*))
(define (set-mir-unroll-max-factor! n) (set-car! *mir-unroll-max-factor* n))
(define (mir-unroll-max-full-trip) (car *mir-unroll-max-full-trip*))
(define (set-mir-unroll-max-full-trip! n) (set-car! *mir-unroll-max-full-trip* n))
(define (mir-unroll-max-body-insts) (car *mir-unroll-max-body-insts*))
(define (set-mir-unroll-max-body-insts! n) (set-car! *mir-unroll-max-body-insts* n))
(define (mir-unroll-max-fn-added-insts) (car *mir-unroll-max-fn-added-insts*))
(define (set-mir-unroll-max-fn-added-insts! n) (set-car! *mir-unroll-max-fn-added-insts* n))
(define (mir-unroll-max-fuel) (car *mir-unroll-max-fuel*))
(define (set-mir-unroll-max-fuel! n) (set-car! *mir-unroll-max-fuel* n))

;; Stats vector: #(loops-visited full-unrolled partial-unrolled budget-cutoffs)
(define *mir-unroll-stats* (make-vector 4 0))

(define (reset-mir-loop-unroll-stats!)
  (vector-set! *mir-unroll-stats* 0 0)
  (vector-set! *mir-unroll-stats* 1 0)
  (vector-set! *mir-unroll-stats* 2 0)
  (vector-set! *mir-unroll-stats* 3 0)
  #t)

(define (mir-loop-unroll-stats)
  (list (cons 'loops-visited (vector-ref *mir-unroll-stats* 0))
        (cons 'full-unrolled (vector-ref *mir-unroll-stats* 1))
        (cons 'partial-unrolled (vector-ref *mir-unroll-stats* 2))
        (cons 'budget-cutoffs (vector-ref *mir-unroll-stats* 3))))

(define (%mir-unroll-stat-inc! idx)
  (vector-set! *mir-unroll-stats* idx (+ (vector-ref *mir-unroll-stats* idx) 1)))

(define *mir-unroll-forbidden-ops*
  '(%call %direct-call %c-call %call-foreign %call-indirect %call-closure
    %tail-call-closure %syscall %inline-asm %capture-cc %push-handler
    %pop-handler %raise %indirect-br %switch %c-alloca %c-sp-adjust
    %atomic-cas! %c-atomic-load %c-atomic-store %c-atomic-xchg
    %c-atomic-cmpxchg %c-atomic-fetch-op %safepoint-poll %managed-safepoint-poll
    %alloc %alloc-stack %managed-alloc %managed-alloc-stack))

;;; -----------------------------------------------------------------------
;;; 2. Shared Helpers
;;; -----------------------------------------------------------------------

(define (%mir-unroll-list-subset? sub sup)
  (let loop ((xs sub))
    (or (null? xs)
        (and (memq (car xs) sup)
             (loop (cdr xs))))))

(define (%mir-unroll-innermost-loops loops)
  ;; Filter natural loops to strictly innermost loops (no nested exponential blowup)
  (let loop ((ls loops) (acc '()))
    (if (null? ls)
        (reverse acc)
        (let* ((lp (car ls))
               (hdr (cdr (assq 'header lp)))
               (body (cdr (assq 'body lp)))
               (has-inner?
                (let chk ((others loops))
                  (and (pair? others)
                       (let* ((o (car others))
                              (oh (cdr (assq 'header o)))
                              (ob (cdr (assq 'body o))))
                         (or (and (not (eq? oh hdr))
                                  (%mir-unroll-list-subset? ob body))
                             (chk (cdr others))))))))
          (loop (cdr ls) (if has-inner? acc (cons lp acc)))))))

(define (%mir-unroll-body-has-forbidden-op? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst) (memq (car inst) *mir-unroll-forbidden-ops*))
               (loop (cdr xs)))))))

(define (%mir-unroll-preferred-factor insts max-f)
  ;; Prefer 4x for 32-bit element loops (matches 4x i32 SSE2), 2x for 64-bit/f64 loops
  (let loop ((xs insts) (has32? #f) (has64? #f))
    (if (null? xs)
        (let ((want (if (and has32? (not has64?)) 4 2)))
          (if (> want max-f) max-f want))
        (let ((inst (car xs)))
          (if (and (pair? inst)
                   (memq (car inst) '(%load-typed %store-typed))
                   (pair? (cdr inst)))
              (let ((ty (cadr inst)))
                (cond
                  ((memq ty '(i32 u32)) (loop (cdr xs) #t has64?))
                  ((memq ty '(f64 i64 u64 ptr)) (loop (cdr xs) has32? #t))
                  (else (loop (cdr xs) has32? has64?))))
              (loop (cdr xs) has32? has64?))))))

;;; -----------------------------------------------------------------------
;;; 3. Part A: Generic MIR SSA (%block CFG) Loop Unrolling
;;; -----------------------------------------------------------------------

(define (%mir-unroll-tree-has-any-vreg? node vset)
  (cond
    ((%mir-vreg-id node)
     => (lambda (v) (if (memq v vset) #t #f)))
    ((pair? node)
     (or (%mir-unroll-tree-has-any-vreg? (car node) vset)
         (%mir-unroll-tree-has-any-vreg? (cdr node) vset)))
    (else #f)))

(define (%mir-unroll-body-vregs-escape? blocks body-lbls hdr-lbl)
  ;; Fail-Closed: return #t if any vreg defined inside non-header body blocks
  ;; is referenced outside body-lbls (which would break SSA dominance on cloning).
  (let* ((non-hdr-lbls (let lp ((xs body-lbls) (acc '()))
                         (cond ((null? xs) acc)
                               ((eq? (car xs) hdr-lbl) (lp (cdr xs) acc))
                               (else (lp (cdr xs) (cons (car xs) acc))))))
         (body-defs (%mir-loop-collect-defs blocks non-hdr-lbls)))
    (if (null? body-defs)
        #f
        (let chk ((bs blocks))
          (and (pair? bs)
               (let ((b (car bs)))
                 (or (and (not (memq (cadr b) body-lbls))
                          (%mir-unroll-tree-has-any-vreg? (cdddr b) body-defs))
                     (chk (cdr bs)))))))))

(define (%mir-unroll-analyze-ssa-loop blocks lp)
  ;; Analyzes a single-entry, single-latch, header-exiting MIR SSA loop.
  ;; Returns descriptor alist or #f (Fail-Closed).
  (let* ((hdr (cdr (assq 'header lp)))
         (body-lbls (cdr (assq 'body lp)))
         (latches (cdr (assq 'latches lp)))
         (outside-preds (cdr (assq 'outside-preds lp))))
    (if (or (not (= (length latches) 1))
            (not (= (length outside-preds) 1))
            (< (length body-lbls) 2))
        #f
        (let* ((latch-lbl (car latches))
               (pre-lbl (car outside-preds))
               (hdr-blk (%mir-loop-find-block blocks hdr))
               (pre-blk (%mir-loop-find-block blocks pre-lbl))
               (latch-blk (%mir-loop-find-block blocks latch-lbl)))
          (if (not (and hdr-blk pre-blk latch-blk (not (eq? latch-lbl hdr))))
              #f
              (let* ((hdr-params (caddr hdr-blk))
                     (hdr-insts (cdddr hdr-blk))
                     (hdr-last (%mir-block-last-inst hdr-insts))
                     (pre-term (%mir-block-last-inst (cdddr pre-blk)))
                     (pre-args (and pre-term (%mir-term-args-to-target pre-term hdr)))
                     (lt-insts (cdddr latch-blk))
                     (lt-term (%mir-block-last-inst lt-insts))
                     (lt-args (and lt-term (%mir-term-args-to-target lt-term hdr))))
                (if (not (and (pair? hdr-params)
                              pre-args lt-args
                              (= (length pre-args) (length hdr-params))
                              (= (length lt-args) (length hdr-params))
                              (pair? hdr-last) (eq? (car hdr-last) '%jump-if)
                              (= (length hdr-last) 6)
                              (pair? lt-term) (eq? (car lt-term) '%jump)
                              (eq? (cadr lt-term) hdr)))
                    #f
                    (let* ((t-lbl (caddr hdr-last))
                           (t-args (cadddr hdr-last))
                           (e-lbl (car (cddddr hdr-last)))
                           (e-args (cadr (cddddr hdr-last)))
                           (t-in? (and (memq t-lbl body-lbls) (not (eq? t-lbl hdr))))
                           (e-out? (not (memq e-lbl body-lbls))))
                      (if (not (and t-in? e-out?))
                          #f
                          ;; Verify single exit: no other block in body-lbls exits outside body-lbls
                          (let ((single-exit-ok?
                                 (let chk ((lbls body-lbls))
                                   (or (null? lbls)
                                       (let* ((l (car lbls))
                                              (bn (%mir-loop-find-block blocks l)))
                                         (and bn
                                              (not (%mir-unroll-body-has-forbidden-op? (cdddr bn)))
                                              (or (eq? l hdr)
                                                  (let* ((all-lbls (map cadr blocks))
                                                         (succs (%mir-term-succs (%mir-block-last-inst (cdddr bn)) #f all-lbls)))
                                                    (let sc ((ss succs))
                                                      (or (null? ss)
                                                          (and (memq (car ss) body-lbls)
                                                               (sc (cdr ss)))))))
                                              (chk (cdr lbls))))))))
                            (if (not single-exit-ok?)
                                #f
                                (let* ((loop-defs (%mir-loop-collect-defs blocks body-lbls))
                                       (hdr-cmps (%mir-bce-find-cmp-map hdr-insts))
                                       (cond-id (%mir-vreg-id (cadr hdr-last)))
                                       (cmp-entry (and cond-id (assq cond-id hdr-cmps)))
                                       (add1-map (%mir-bce-find-add1-src-map lt-insts)))
                                  (if (not (and cmp-entry (%mir-bce-lt-cc? (cadr cmp-entry))))
                                      #f
                                      (let* ((lhs (caddr cmp-entry))
                                             (rhs (cadddr cmp-entry))
                                             (lhs-id (%mir-vreg-id lhs))
                                             (rhs-id (%mir-vreg-id rhs))
                                             (iv-idx
                                              (let find ((ps hdr-params) (ois pre-args) (lis lt-args) (idx 0))
                                                (if (null? ps)
                                                    #f
                                                    (let* ((pv (%mir-vreg-id (car ps)))
                                                           (init-v (car ois))
                                                           (next-id (%mir-vreg-id (car lis)))
                                                           (step-src (and next-id (assq next-id add1-map))))
                                                      (if (and pv
                                                               (eq? pv lhs-id)
                                                               (integer? init-v)
                                                               step-src (eq? (cdr step-src) pv)
                                                               (or (integer? rhs)
                                                                   (and rhs-id (not (memq rhs-id loop-defs)))))
                                                          idx
                                                          (find (cdr ps) (cdr ois) (cdr lis) (+ idx 1))))))))
                                        (if (not iv-idx)
                                            #f
                                            (let ((inner-lbls
                                                   (let lp ((xs body-lbls) (acc '()))
                                                     (cond ((null? xs) (reverse acc))
                                                           ((eq? (car xs) hdr) (lp (cdr xs) acc))
                                                           (else (lp (cdr xs) (cons (car xs) acc)))))))
                                              (if (%mir-unroll-body-vregs-escape? blocks body-lbls hdr)
                                                  #f
                                                  (list (cons 'header hdr)
                                                        (cons 'preheader pre-lbl)
                                                        (cons 'latch latch-lbl)
                                                        (cons 'entry-body t-lbl)
                                                        (cons 'entry-args t-args)
                                                        (cons 'exit-lbl e-lbl)
                                                        (cons 'exit-args e-args)
                                                        (cons 'body-lbls body-lbls)
                                                        (cons 'inner-lbls inner-lbls)
                                                        (cons 'hdr-params hdr-params)
                                                        (cons 'pre-args pre-args)
                                                        (cons 'lt-args lt-args)
                                                        (cons 'iv-idx iv-idx)
                                                        (cons 'iv-param (list-ref hdr-params iv-idx))
                                                        (cons 'iv-sym (%mir-vreg-id (list-ref hdr-params iv-idx)))
                                                        (cons 'init-val (list-ref pre-args iv-idx))
                                                        (cons 'limit-opnd rhs)
                                                        (cons 'cmp-cc (cadr cmp-entry))
                                                        (cons 'inst-count (%mir-loop-inst-count blocks inner-lbls))))))))))))))))))))

(define (%mir-unroll-build-vreg-rename-map vregs suffix)
  (map (lambda (v) (cons v (unique-label-sym (string-append "unr_" suffix "_")))) vregs))

(define (%mir-unroll-subst-vregs-and-params node vmap param-map)
  ;; Substitutes vregs using vmap first, then param-map (for header params bound to concrete operands)
  (let ((vid (%mir-vreg-id node)))
    (cond
      (vid
       (let ((vh (assq vid vmap)))
         (if vh
             (%mir-rename-vreg-opnd node vmap)
             (let ((ph (assq vid param-map)))
               (if ph (cdr ph) node)))))
      ((pair? node)
       (cons (%mir-unroll-subst-vregs-and-params (car node) vmap param-map)
             (%mir-unroll-subst-vregs-and-params (cdr node) vmap param-map)))
      (else node))))

(define (%mir-unroll-clone-ssa-iter blocks inner-lbls latch-lbl hdr-lbl next-tgt-lbl hdr-param-ids param-vals iter-idx)
  ;; Clones inner-lbls once for iteration iter-idx, binding hdr-param-ids -> param-vals.
  ;; Rewrites latch's (%jump hdr-lbl (lt-args...)) to (%jump next-tgt-lbl (renamed-lt-args...)).
  ;; Returns (entry-clone-lbl cloned-blocks next-param-vals).
  (let* ((sfx (number->string iter-idx))
         (lbl-map (map (lambda (l) (cons l (unique-label-sym (string-append "L_unr_" sfx "_")))) inner-lbls))
         (inner-defs (%mir-loop-collect-defs blocks inner-lbls))
         (vmap (%mir-unroll-build-vreg-rename-map inner-defs sfx))
         (pmap (let mk ((ps hdr-param-ids) (vs param-vals) (acc '()))
                 (if (or (null? ps) (null? vs))
                     acc
                     (mk (cdr ps) (cdr vs) (cons (cons (car ps) (car vs)) acc)))))
         (lt-blk (%mir-loop-find-block blocks latch-lbl))
         (lt-term (%mir-block-last-inst (cdddr lt-blk)))
         (raw-lt-args (if (and (pair? lt-term) (>= (length lt-term) 3)) (caddr lt-term) '()))
         (next-vals (map (lambda (a) (%mir-unroll-subst-vregs-and-params a vmap pmap)) raw-lt-args))
         (full-lbl-map (cons (cons hdr-lbl next-tgt-lbl) lbl-map))
         (cloned
          (map (lambda (l)
                 (let* ((orig (%mir-loop-find-block blocks l))
                        (new-l (cdr (assq l lbl-map)))
                        (new-ps (map (lambda (p) (%mir-rename-vreg-opnd p vmap)) (caddr orig)))
                        (orig-insts (cdddr orig))
                        (last-i (%mir-block-last-inst orig-insts))
                        (prefix (%mir-block-drop-last orig-insts))
                        (new-prefix (map (lambda (i) (%mir-unroll-subst-vregs-and-params i vmap pmap)) prefix))
                        (new-last
                         (if (eq? l latch-lbl)
                             (if next-tgt-lbl
                                 (list '%jump next-tgt-lbl next-vals)
                                 (list '%jump next-tgt-lbl '()))
                             (%mir-rewrite-term-edges-by-map
                              (%mir-unroll-subst-vregs-and-params last-i vmap pmap)
                              full-lbl-map))))
                   (cons '%block (cons new-l (cons new-ps (append new-prefix (list new-last)))))))
               inner-lbls)))
    (list lbl-map cloned next-vals)))

(define (%mir-unroll-full-ssa blocks info trip)
  ;; Full unroll of constant-trip MIR SSA loop (0 <= trip <= max-full-trip).
  (let* ((hdr (cdr (assq 'header info)))
         (pre-lbl (cdr (assq 'preheader info)))
         (latch-lbl (cdr (assq 'latch info)))
         (entry-body (cdr (assq 'entry-body info)))
         (exit-lbl (cdr (assq 'exit-lbl info)))
         (exit-args (cdr (assq 'exit-args info)))
         (body-lbls (cdr (assq 'body-lbls info)))
         (inner-lbls (cdr (assq 'inner-lbls info)))
         (hdr-params (cdr (assq 'hdr-params info)))
         (hdr-param-ids (map %mir-vreg-id hdr-params))
         (pre-args (cdr (assq 'pre-args info)))
         (entry-args (cdr (assq 'entry-args info))))
    (cond
      ((<= trip 0)
       ;; Trip count 0: rewrite preheader jump hdr -> exit with exit-args bound to pre-args
       (let* ((pmap (let mk ((ps hdr-param-ids) (vs pre-args) (acc '()))
                      (if (or (null? ps) (null? vs)) acc (mk (cdr ps) (cdr vs) (cons (cons (car ps) (car vs)) acc)))))
              (final-exit-args (map (lambda (a) (%mir-unroll-subst-vregs-and-params a '() pmap)) exit-args))
              (kept (let lp ((bs blocks) (acc '()))
                      (if (null? bs)
                          (reverse acc)
                          (let ((b (car bs)))
                            (cond
                              ((memq (cadr b) body-lbls) (lp (cdr bs) acc))
                              ((eq? (cadr b) pre-lbl)
                               (let* ((is (cdddr b))
                                      (last-i (%mir-block-last-inst is))
                                      (new-last (if (and (pair? last-i) (eq? (car last-i) '%jump) (eq? (cadr last-i) hdr))
                                                    (list '%jump exit-lbl final-exit-args)
                                                    (%mir-rewrite-term-edge last-i hdr exit-lbl))))
                                 (lp (cdr bs)
                                     (cons (cons '%block (cons (cadr b) (cons (caddr b) (append (%mir-block-drop-last is) (list new-last)))))
                                           acc))))
                              (else (lp (cdr bs) (cons b acc)))))))))
         kept))
      (else
       ;; Build trip chained copies of inner-lbls:
       ;; Each copy k has a trampoline block L_step_k (hdr-params_k) -> (%jump entry_k (entry-args_k))
       ;; Last copy's latch jumps to L_done (hdr-params_final) -> (%jump exit-lbl (exit-args_final)).
       (let* ((step-lbls (let mk ((k 0) (acc '()))
                           (if (>= k trip)
                               (reverse acc)
                               (mk (+ k 1) (cons (unique-label-sym (string-append "L_unr_st_" (number->string k) "_")) acc)))))
              (done-lbl (unique-label-sym "L_unr_done_"))
              (first-step (car step-lbls))
              (all-new-blocks-box (cons '() '())))
         (let iloop ((k 0) (fuel (+ trip 4)))
           (if (and (< k trip) (> fuel 0))
               (let* ((st-lbl (list-ref step-lbls k))
                      (next-lbl (if (= (+ k 1) trip) done-lbl (list-ref step-lbls (+ k 1))))
                      (st-vmap (%mir-unroll-build-vreg-rename-map hdr-param-ids (string-append "p" (number->string k))))
                      (st-params (map (lambda (p) (%mir-rename-vreg-opnd p st-vmap)) hdr-params))
                      (pmap (let mk ((ps hdr-param-ids) (vs st-params) (acc '()))
                              (if (or (null? ps) (null? vs)) acc (mk (cdr ps) (cdr vs) (cons (cons (car ps) (car vs)) acc)))))
                      (cloned-res (%mir-unroll-clone-ssa-iter blocks inner-lbls latch-lbl hdr next-lbl hdr-param-ids st-params k))
                      (lbl-map (car cloned-res))
                      (cloned-bs (cadr cloned-res))
                      (entry-clone (cdr (assq entry-body lbl-map)))
                      (step-entry-args (map (lambda (a) (%mir-unroll-subst-vregs-and-params a '() pmap)) entry-args))
                      (step-blk (list '%block st-lbl st-params (list '%jump entry-clone step-entry-args))))
                 (set-car! all-new-blocks-box
                           (append (reverse cloned-bs) (cons step-blk (car all-new-blocks-box))))
                 (iloop (+ k 1) (- fuel 1)))))
         ;; Final exit bridge block
         (let* ((done-vmap (%mir-unroll-build-vreg-rename-map hdr-param-ids "done"))
                (done-params (map (lambda (p) (%mir-rename-vreg-opnd p done-vmap)) hdr-params))
                (done-pmap (let mk ((ps hdr-param-ids) (vs done-params) (acc '()))
                             (if (or (null? ps) (null? vs)) acc (mk (cdr ps) (cdr vs) (cons (cons (car ps) (car vs)) acc)))))
                (done-exit-args (map (lambda (a) (%mir-unroll-subst-vregs-and-params a '() done-pmap)) exit-args))
                (done-blk (list '%block done-lbl done-params (list '%jump exit-lbl done-exit-args)))
                (new-bs (append (reverse (car all-new-blocks-box)) (list done-blk))))
           ;; Replace original loop blocks and redirect preheader -> first-step
           (let rebuild ((bs blocks) (inserted? #f) (acc '()))
             (if (null? bs)
                 (if inserted? (reverse acc) (append (reverse acc) new-bs))
                 (let ((b (car bs)))
                   (cond
                     ((memq (cadr b) body-lbls)
                      (if (not inserted?)
                          (rebuild (cdr bs) #t (append (reverse new-bs) acc))
                          (rebuild (cdr bs) #t acc)))
                     ((eq? (cadr b) pre-lbl)
                      (let* ((is (cdddr b))
                             (new-last (%mir-rewrite-term-edge (%mir-block-last-inst is) hdr first-step))
                             (nb (cons '%block (cons (cadr b) (cons (caddr b) (append (%mir-block-drop-last is) (list new-last)))))))
                        (rebuild (cdr bs) inserted? (cons nb acc))))
                     (else (rebuild (cdr bs) inserted? (cons b acc)))))))))))))

(define (%mir-unroll-partial-ssa blocks info uf)
  ;; Partial unrolling (2x or 4x) of MIR SSA loop + remainder epilogue loop.
  ;; Preheader -> guard(limit <= 0 -> epilogue hdr, else compute vec_lim = limit - (uf-1) -> main hdr)
  ;; Main hdr (iv < vec_lim): runs uf chained clones -> jumps back to main hdr; else jumps to epilogue hdr.
  ;; Epilogue hdr is the untouched original loop handling 0..(uf-1) tail iterations & limit <= 0.
  (let* ((hdr (cdr (assq 'header info)))
         (pre-lbl (cdr (assq 'preheader info)))
         (latch-lbl (cdr (assq 'latch info)))
         (entry-body (cdr (assq 'entry-body info)))
         (inner-lbls (cdr (assq 'inner-lbls info)))
         (hdr-params (cdr (assq 'hdr-params info)))
         (hdr-param-ids (map %mir-vreg-id hdr-params))
         (pre-args (cdr (assq 'pre-args info)))
         (entry-args (cdr (assq 'entry-args info)))
         (iv-idx (cdr (assq 'iv-idx info)))
         (limit-opnd (cdr (assq 'limit-opnd info)))
         (cmp-cc (cdr (assq 'cmp-cc info)))
         (guard-lbl (unique-label-sym "L_unr_grd_"))
         (main-hdr-lbl (unique-label-sym "L_unr_mh_"))
         (vlim-mty (or (%mir-vreg-mty limit-opnd) 'i64))
         (vlim-reg (list '%reg vlim-mty (unique-label-sym "unr_vlim_")))
         (gcmp-reg (list '%reg 'bool (unique-label-sym "unr_gc_")))
         (mcmp-reg (list '%reg 'bool (unique-label-sym "unr_mc_")))
         (mh-vmap (%mir-unroll-build-vreg-rename-map hdr-param-ids "mh"))
         (mh-params (map (lambda (p) (%mir-rename-vreg-opnd p mh-vmap)) hdr-params))
         (mh-iv (list-ref mh-params iv-idx))
         (step-lbls (let mk ((k 0) (acc '()))
                      (if (>= k uf)
                          (reverse acc)
                          (mk (+ k 1) (cons (unique-label-sym (string-append "L_unr_ms_" (number->string k) "_")) acc)))))
         (first-step (car step-lbls))
         ;; Guard block: if limit <= 0 goto hdr(pre-args), else vlim = limit - (uf - 1); goto main-hdr(pre-args)
         (g-vmap (%mir-unroll-build-vreg-rename-map hdr-param-ids "gd"))
         (g-params (map (lambda (p) (%mir-rename-vreg-opnd p g-vmap)) hdr-params))
         (guard-blk
          (if (integer? limit-opnd)
              (if (<= limit-opnd 0)
                  (list '%block guard-lbl g-params (list '%jump hdr g-params))
                  (list '%block guard-lbl g-params
                        (list '%mov vlim-reg (- limit-opnd (- uf 1)))
                        (list '%jump main-hdr-lbl g-params)))
              (let ((prep-lbl (unique-label-sym "L_unr_prep_")))
                (list (list '%block guard-lbl g-params
                            (list '%cmp limit-opnd 0)
                            (list '%set-boolean gcmp-reg 'jg)
                            (list '%jump-if gcmp-reg prep-lbl '() hdr g-params))
                      (list '%block prep-lbl '()
                            (list '%mov vlim-reg limit-opnd)
                            (list '%raw-sub vlim-reg (- uf 1))
                            (list '%jump main-hdr-lbl g-params))))))
         (guard-blks (if (and (pair? guard-blk) (eq? (car guard-blk) '%block)) (list guard-blk) guard-blk))
         ;; Main unrolled loop header: compare mh-iv < vlim-reg -> first-step(mh-params) else hdr(mh-params)
         (main-hdr-blk
          (list '%block main-hdr-lbl mh-params
                (list '%cmp mh-iv vlim-reg)
                (list '%set-boolean mcmp-reg cmp-cc)
                (list '%jump-if mcmp-reg first-step mh-params hdr mh-params)))
         (body-clones-box (cons '() '())))
    (let iloop ((k 0) (fuel (+ uf 4)))
      (if (and (< k uf) (> fuel 0))
          (let* ((st-lbl (list-ref step-lbls k))
                 (next-lbl (if (= (+ k 1) uf) main-hdr-lbl (list-ref step-lbls (+ k 1))))
                 (st-vmap (%mir-unroll-build-vreg-rename-map hdr-param-ids (string-append "mp" (number->string k))))
                 (st-params (map (lambda (p) (%mir-rename-vreg-opnd p st-vmap)) hdr-params))
                 (pmap (let mk ((ps hdr-param-ids) (vs st-params) (acc '()))
                         (if (or (null? ps) (null? vs)) acc (mk (cdr ps) (cdr vs) (cons (cons (car ps) (car vs)) acc)))))
                 (cloned-res (%mir-unroll-clone-ssa-iter blocks inner-lbls latch-lbl hdr next-lbl hdr-param-ids st-params k))
                 (lbl-map (car cloned-res))
                 (cloned-bs (cadr cloned-res))
                 (entry-clone (cdr (assq entry-body lbl-map)))
                 (step-entry-args (map (lambda (a) (%mir-unroll-subst-vregs-and-params a '() pmap)) entry-args))
                 (step-blk (list '%block st-lbl st-params (list '%jump entry-clone step-entry-args))))
            (set-car! body-clones-box
                      (append (reverse cloned-bs) (cons step-blk (car body-clones-box))))
            (iloop (+ k 1) (- fuel 1)))))
    (let ((new-prefix-blks (append guard-blks (cons main-hdr-blk (reverse (car body-clones-box))))))
      ;; Redirect preheader -> guard-lbl, insert new-prefix-blks right before original header (epilogue)
      (let rebuild ((bs blocks) (inserted? #f) (acc '()))
        (if (null? bs)
            (if inserted? (reverse acc) (append (reverse acc) new-prefix-blks))
            (let ((b (car bs)))
              (cond
                ((eq? (cadr b) pre-lbl)
                 (let* ((is (cdddr b))
                        (new-last (%mir-rewrite-term-edge (%mir-block-last-inst is) hdr guard-lbl))
                        (nb (cons '%block (cons (cadr b) (cons (caddr b) (append (%mir-block-drop-last is) (list new-last)))))))
                   (rebuild (cdr bs) inserted? (cons nb acc))))
                ((and (eq? (cadr b) hdr) (not inserted?))
                 (rebuild (cdr bs) #t (cons b (append (reverse new-prefix-blks) acc))))
                (else
                 (rebuild (cdr bs) inserted? (cons b acc))))))))))

(define (%mir-ssa-loop-unroll-blocks blocks)
  (let* ((raw-loops (braun-detect-natural-loops blocks))
         (inner-loops (%mir-unroll-innermost-loops raw-loops))
         (max-body (mir-unroll-max-body-insts))
         (max-fn-add (mir-unroll-max-fn-added-insts))
         (max-full (mir-unroll-max-full-trip))
         (max-fac (mir-unroll-max-factor)))
    (let loop ((ls inner-loops) (cur blocks) (added 0) (fuel (mir-unroll-max-fuel)))
      (if (or (null? ls) (<= fuel 0))
          cur
          (let* ((lp (car ls))
                 (hdr (cdr (assq 'header lp)))
                 (cur-loops (braun-detect-natural-loops cur))
                 (cur-lp (let find ((xs cur-loops))
                           (cond ((null? xs) #f)
                                 ((eq? (cdr (assq 'header (car xs))) hdr) (car xs))
                                 (else (find (cdr xs)))))))
            (if (not cur-lp)
                (loop (cdr ls) cur added (- fuel 1))
                (let* ((with-pre (if (= (length (cdr (assq 'outside-preds cur-lp))) 1)
                                     cur
                                     (braun-ensure-loop-preheader cur cur-lp)))
                       (cur-lp2 (let find ((xs (braun-detect-natural-loops with-pre)))
                                  (cond ((null? xs) #f)
                                        ((eq? (cdr (assq 'header (car xs))) hdr) (car xs))
                                        (else (find (cdr xs))))))
                       (info (and cur-lp2 (%mir-unroll-analyze-ssa-loop with-pre cur-lp2))))
                  (%mir-unroll-stat-inc! 0)
                  (if (not info)
                      (loop (cdr ls) cur added (- fuel 1))
                      (let* ((icount (cdr (assq 'inst-count info)))
                             (rem-budget (- max-fn-add added))
                             (init-v (cdr (assq 'init-val info)))
                             (lim (cdr (assq 'limit-opnd info)))
                             (inner-insts
                              (let collect ((lbls (cdr (assq 'inner-lbls info))) (acc '()))
                                (if (null? lbls)
                                    acc
                                    (let ((bn (%mir-loop-find-block with-pre (car lbls))))
                                      (collect (cdr lbls) (if bn (append (cdddr bn) acc) acc)))))))
                        (cond
                          ((or (> icount max-body) (<= icount 0))
                           (%mir-unroll-stat-inc! 3)
                           (loop (cdr ls) cur added (- fuel 1)))
                          ;; Constant trip count -> full unroll if small & within budget
                          ((and (integer? lim) (integer? init-v))
                           (let ((trip (if (<= lim init-v) 0 (- lim init-v))))
                             (cond
                               ((and (<= trip max-full)
                                     (<= (* trip icount) rem-budget))
                                (%mir-unroll-stat-inc! 1)
                                (let ((next-bs (%mir-unroll-full-ssa with-pre info trip)))
                                  (loop (cdr ls) next-bs (+ added (* trip icount)) (- fuel 1))))
                               ((>= trip 2)
                                (let* ((pref (%mir-unroll-preferred-factor inner-insts max-fac))
                                       (uf (cond
                                             ((and (>= trip pref) (<= (* pref icount) rem-budget)) pref)
                                             ((and (>= trip 2) (<= (* 2 icount) rem-budget)) 2)
                                             (else 1))))
                                  (if (> uf 1)
                                      (begin
                                        (%mir-unroll-stat-inc! 2)
                                        (let ((next-bs (%mir-unroll-partial-ssa with-pre info uf)))
                                          (loop (cdr ls) next-bs (+ added (* uf icount)) (- fuel 1))))
                                      (begin
                                        (%mir-unroll-stat-inc! 3)
                                        (loop (cdr ls) cur added (- fuel 1))))))
                               (else
                                (loop (cdr ls) cur added (- fuel 1))))))
                          ;; Runtime trip count -> budgeted 2x/4x partial unroll + epilogue
                          (else
                           (let* ((pref (%mir-unroll-preferred-factor inner-insts max-fac))
                                  (uf (cond
                                        ((<= (* pref icount) rem-budget) pref)
                                        ((<= (* 2 icount) rem-budget) 2)
                                        (else 1))))
                             (if (> uf 1)
                                 (begin
                                   (%mir-unroll-stat-inc! 2)
                                   (let ((next-bs (%mir-unroll-partial-ssa with-pre info uf)))
                                     (loop (cdr ls) next-bs (+ added (* uf icount)) (- fuel 1))))
                                 (begin
                                   (%mir-unroll-stat-inc! 3)
                                   (loop (cdr ls) cur added (- fuel 1))))))))))))))))

;;; -----------------------------------------------------------------------
;;; 4. Part B: C99 Flat-Label LIR Counted-Loop Unrolling
;;; -----------------------------------------------------------------------

(define (%mir-flat-gpr? r)
  (and (symbol? r)
       (if (memq r '(%ret %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
                     %tmp0 %tmp1 %tmp2 %tmp3 %hp %hlim %env))
           #t #f)))

(define (%mir-flat-inst-writes-reg? inst reg)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((memq op '(%mov %load %load-byte-zx %add %raw-add %sub %raw-sub
                      %imul %raw-mul %bit-and %bit-or %bit-xor %shl %shr %sar
                      %neg %not %inc %setb %setbe %seta %setae %set-boolean
                      %fptosi %fptoui %bitcast-f64-to-i64 %pop
                      %code-ref %blockaddr %str-ref %global-ref %global-addr %c-tls-addr))
           (and (pair? (cdr inst)) (eq? (cadr inst) reg)))
          ((memq op '(%load-typed %trunc %zext %sext %c-bitop))
           (and (pair? (cdr inst)) (pair? (cddr inst)) (eq? (caddr inst) reg)))
          ((memq op '(%cqo %idiv %udiv %urem))
           (or (eq? reg '%ret) (eq? reg '%arg2)))
          ((memq op '(%add-overflow %sub-overflow %mul-overflow))
           (and (>= (length inst) 3) (or (eq? (cadr inst) reg) (eq? (caddr inst) reg))))
          (else #f)))))

(define (%mir-flat-inst-reads-reg? inst reg)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (letrec ((has? (lambda (x)
                         (cond
                           ((eq? x reg) #t)
                           ((pair? x) (or (has? (car x)) (has? (cdr x))))
                           (else #f)))))
          (cond
            ((memq op '(%mov %load %load-byte-zx %fptosi %fptoui %bitcast-f64-to-i64
                        %set-boolean %setb %setbe %seta %setae))
             (has? (cddr inst)))
            ((memq op '(%load-typed %trunc %zext %sext %c-bitop))
             (has? (cdddr inst)))
            ((memq op '(%label %loc)) #f)
            (else (has? (cdr inst))))))))

(define (%mir-flat-any-writes-reg? insts reg)
  (let lp ((xs insts))
    (and (pair? xs)
         (or (%mir-flat-inst-writes-reg? (car xs) reg)
             (lp (cdr xs))))))

(define (%mir-flat-collect-jump-targets insts)
  (let lp ((xs insts) (acc '()))
    (if (null? xs)
        acc
        (let ((i (car xs)))
          (if (not (pair? i))
              (lp (cdr xs) acc)
              (let ((op (car i)))
                (cond
                  ((and (memq op '(%jump %direct-jump %jump-if-zero)) (>= (length i) 2) (symbol? (cadr i)))
                   (lp (cdr xs) (cons (cadr i) acc)))
                  ((and (memq op '(%jump-cond %jump-if-false)) (>= (length i) 3) (symbol? (caddr i)))
                   (lp (cdr xs) (cons (caddr i) acc)))
                  ((and (eq? op '%jump-if) (>= (length i) 6))
                   (lp (cdr xs) (cons (caddr i) (cons (car (cddddr i)) acc))))
                  ((and (eq? op '%blockaddr) (>= (length i) 3) (symbol? (caddr i)))
                   (lp (cdr xs) (cons (caddr i) acc)))
                  ((and (eq? op '%indirect-br) (>= (length i) 3) (list? (caddr i)))
                   (lp (cdr xs) (append (caddr i) acc)))
                  (else (lp (cdr xs) acc)))))))))

(define (%mir-flat-match-iv-step rev-tail iv-reg)
  ;; Matches trailing induction-variable step right before (%direct-jump L_hdr).
  ;; Recognizes:
  ;;   Pattern 1: (%mov tmp iv) (%add tmp 1) (%sext i32 iv tmp)   [optionally preceded by (%label L_step)]
  ;;   Pattern 2: (%mov tmp iv) (%add tmp 1) (%mov iv tmp)
  ;;   Pattern 3: (%add iv 1) or (%inc iv)
  ;; Returns (step-insts body-rev-rest step-lbl-or-#f sext32?) or #f.
  (let ((drop-locs
         (lambda (xs)
           (let lp ((ys xs))
             (if (and (pair? ys) (pair? (car ys)) (eq? (caar ys) '%loc))
                 (lp (cdr ys))
                 ys)))))
    (let ((t0 (drop-locs rev-tail)))
      (cond
        ;; Pattern 1: (%sext i32 iv tmp) <- (%add tmp 1) <- (%mov tmp iv)
        ((and (pair? t0) (pair? (car t0))
              (eq? (caar t0) '%sext) (= (length (car t0)) 4)
              (eq? (cadar t0) 'i32) (eq? (caddar t0) iv-reg))
         (let* ((sext-i (car t0))
                (tmp (list-ref sext-i 3))
                (t1 (drop-locs (cdr t0))))
           (if (and (pair? t1) (pair? (car t1))
                    (memq (caar t1) '(%add %raw-add)) (= (length (car t1)) 3)
                    (eq? (cadar t1) tmp) (eqv? (caddar t1) 1))
               (let* ((add-i (car t1))
                      (t2 (drop-locs (cdr t1))))
                 (cond
                   ((and (pair? t2) (pair? (car t2))
                         (eq? (caar t2) '%mov) (= (length (car t2)) 3)
                         (eq? (cadar t2) tmp) (eq? (caddar t2) iv-reg))
                    (let* ((mov-i (car t2))
                           (t3 (drop-locs (cdr t2)))
                           (has-lbl? (and (pair? t3) (pair? (car t3)) (eq? (caar t3) '%label)))
                           (slbl (if has-lbl? (cadar t3) #f))
                           (rest (if has-lbl? (cdr t3) t3)))
                      (list (list mov-i add-i sext-i) rest slbl #t)))
                   ((eq? tmp iv-reg)
                    (let* ((has-lbl? (and (pair? t2) (pair? (car t2)) (eq? (caar t2) '%label)))
                           (slbl (if has-lbl? (cadar t2) #f))
                           (rest (if has-lbl? (cdr t2) t2)))
                      (list (list add-i sext-i) rest slbl #t)))
                   (else #f)))
               #f)))
        ;; Pattern 2: (%mov iv tmp) <- (%add tmp 1) <- (%mov tmp iv)
        ((and (pair? t0) (pair? (car t0))
              (eq? (caar t0) '%mov) (= (length (car t0)) 3)
              (eq? (cadar t0) iv-reg))
         (let* ((mov2 (car t0))
                (tmp (caddr mov2))
                (t1 (drop-locs (cdr t0))))
           (if (and (pair? t1) (pair? (car t1))
                    (memq (caar t1) '(%add %raw-add)) (= (length (car t1)) 3)
                    (eq? (cadar t1) tmp) (eqv? (caddar t1) 1))
               (let* ((add-i (car t1))
                      (t2 (drop-locs (cdr t1))))
                 (if (and (pair? t2) (pair? (car t2))
                          (eq? (caar t2) '%mov) (= (length (car t2)) 3)
                          (eq? (cadar t2) tmp) (eq? (caddar t2) iv-reg))
                     (let* ((mov1 (car t2))
                            (t3 (drop-locs (cdr t2)))
                            (has-lbl? (and (pair? t3) (pair? (car t3)) (eq? (caar t3) '%label)))
                            (slbl (if has-lbl? (cadar t3) #f))
                            (rest (if has-lbl? (cdr t3) t3)))
                       (list (list mov1 add-i mov2) rest slbl #f))
                     #f))
               #f)))
        ;; Pattern 3: (%add iv 1) or (%inc iv)
        ((and (pair? t0) (pair? (car t0))
              (or (and (memq (caar t0) '(%add %raw-add)) (= (length (car t0)) 3)
                       (eq? (cadar t0) iv-reg) (eqv? (caddar t0) 1))
                  (and (eq? (caar t0) '%inc) (= (length (car t0)) 2)
                       (eq? (cadar t0) iv-reg))))
         (let* ((step-i (car t0))
                (t1 (drop-locs (cdr t0)))
                (has-lbl? (and (pair? t1) (pair? (car t1)) (eq? (caar t1) '%label)))
                (slbl (if has-lbl? (cadar t1) #f))
                (rest (if has-lbl? (cdr t1) t1)))
           (list (list step-i) rest slbl #f)))
        (else #f)))))

(define (%mir-flat-ret-dead-at-start? insts)
  ;; True if %ret is written before any read (or never read) in straight-line insts
  (let lp ((xs insts))
    (cond
      ((null? xs) #t)
      ((not (pair? (car xs))) (lp (cdr xs)))
      ((%mir-flat-inst-reads-reg? (car xs) '%ret) #f)
      ((%mir-flat-inst-writes-reg? (car xs) '%ret) #t)
      (else (lp (cdr xs))))))

(define (%mir-flat-find-init-before-hdr rev-prefix iv-reg)
  ;; Looks backward in current straight-line block before L_hdr for (%mov iv const)
  (let lp ((xs rev-prefix) (steps 0))
    (cond
      ((or (null? xs) (>= steps 12)) #f)
      ((not (pair? (car xs))) (lp (cdr xs) (+ steps 1)))
      ((memq (caar xs) '(%label %jump %direct-jump %jump-cond %jump-if-zero %jump-if %jump-if-false %return %direct-call %c-call))
       #f)
      ((and (eq? (caar xs) '%mov) (= (length (car xs)) 3)
            (eq? (cadar xs) iv-reg) (integer? (caddar xs)))
       (caddar xs))
      ((%mir-flat-inst-writes-reg? (car xs) iv-reg) #f)
      (else (lp (cdr xs) (+ steps 1))))))

(define (%mir-flat-count-target targets lbl)
  (let lp ((xs targets) (n 0))
    (cond ((null? xs) n)
          ((eq? (car xs) lbl) (lp (cdr xs) (+ n 1)))
          (else (lp (cdr xs) n)))))

(define (%mir-flat-try-unroll-at hdr-lbl after-hdr rev-prefix all-targets rem-budget)
  ;; Attempts to match & unroll a single innermost flat C99 counted loop starting at hdr-lbl.
  ;; Returns (new-insts-list rest-after-loop added-count kind-sym) or #f.
  (let* ((skip-loc (lambda (xs)
                     (let lp ((ys xs))
                       (if (and (pair? ys) (pair? (car ys)) (eq? (caar ys) '%loc))
                           (lp (cdr ys))
                           ys))))
         (s0 (skip-loc after-hdr))
         ;; Optional (%mov %ret iv) before (%cmp iv limit)
         (opt-mov-ret? (and (pair? s0) (pair? (car s0))
                            (eq? (caar s0) '%mov) (= (length (car s0)) 3)
                            (eq? (cadar s0) '%ret) (%mir-flat-gpr? (caddar s0))))
         (s1 (if opt-mov-ret? (skip-loc (cdr s0)) s0)))
    (if (not (and (pair? s1) (pair? (car s1))
                  (memq (caar s1) '(%cmp %raw-cmp)) (= (length (car s1)) 3)))
        #f
        (let* ((cmp-i (car s1))
               (iv-reg (cadr cmp-i))
               (lim-op (caddr cmp-i))
               (s2 (skip-loc (cdr s1))))
          (if (not (and (%mir-flat-gpr? iv-reg)
                        (not (eq? iv-reg '%ret))
                        (or (integer? lim-op)
                            (and (%mir-flat-gpr? lim-op)
                                 (not (eq? lim-op iv-reg))
                                 (not (eq? lim-op '%ret))))
                        (pair? s2) (pair? (car s2))
                        (eq? (caar s2) '%jump-cond) (= (length (car s2)) 3)
                        (memq (cadar s2) '(jge ge))))
              #f
              (let* ((jge-i (car s2))
                     (exit-lbl (caddr jge-i))
                     (after-hdr-cond (cdr s2)))
                ;; Collect straight-line body up to (%direct-jump hdr-lbl)
                (let scan ((xs after-hdr-cond) (rev-body '()) (fuel (+ (mir-unroll-max-body-insts) 16)))
                  (cond
                    ((or (null? xs) (<= fuel 0)) #f)
                    ((and (pair? (car xs))
                          (memq (caar xs) '(%direct-jump %jump))
                          (= (length (car xs)) 2)
                          (eq? (cadar xs) hdr-lbl))
                     (let* ((rest-after (cdr xs))
                            (step-match (%mir-flat-match-iv-step rev-body iv-reg)))
                       (if (not step-match)
                           #f
                           (let* ((step-insts (list-ref step-match 0))
                                  (body-only (reverse (list-ref step-match 1)))
                                  (step-lbl (list-ref step-match 2))
                                  (bcount (length body-only))
                                  (has-bad-lbl?
                                   (or (and step-lbl (memq step-lbl all-targets))
                                       (let chk ((ys body-only))
                                         (and (pair? ys)
                                              (let ((y (car ys)))
                                                (or (and (pair? y)
                                                         (or (eq? (car y) '%label)
                                                             (memq (car y) '(%jump %direct-jump %jump-cond %jump-if-zero %jump-if %jump-if-false %return))
                                                             (memq (car y) *mir-unroll-forbidden-ops*)))
                                                    (chk (cdr ys))))))))
                                  (modifies-iv-or-lim?
                                   (or (%mir-flat-any-writes-reg? body-only iv-reg)
                                       (and (symbol? lim-op)
                                            (or (%mir-flat-any-writes-reg? body-only lim-op)
                                                (%mir-flat-any-writes-reg? step-insts lim-op)))))
                                  (hdr-uses (%mir-flat-count-target all-targets hdr-lbl))
                                  (ret-safe? (%mir-flat-ret-dead-at-start? body-only)))
                             (%mir-unroll-stat-inc! 0)
                             (cond
                               ((or has-bad-lbl? modifies-iv-or-lim? (not ret-safe?) (= bcount 0) (> hdr-uses 1))
                                #f)
                               ((> bcount (mir-unroll-max-body-insts))
                                (%mir-unroll-stat-inc! 3)
                                #f)
                               (else
                                (let* ((init-v (%mir-flat-find-init-before-hdr rev-prefix iv-reg))
                                       (full-loop-orig
                                        (append (list (list '%label hdr-lbl))
                                                (append (if opt-mov-ret? (list (car s0)) '())
                                                        (append (list cmp-i jge-i)
                                                                (append body-only
                                                                        (append (if step-lbl (list (list '%label step-lbl)) '())
                                                                                (append step-insts
                                                                                        (list (list '%direct-jump hdr-lbl))))))))))
                                  (cond
                                    ;; Constant trip count -> full unroll when small and within budget
                                    ((and (integer? init-v)
                                          (integer? lim-op)
                                          (>= lim-op init-v)
                                          (<= (- lim-op init-v) (mir-unroll-max-full-trip))
                                          (<= (* (- lim-op init-v) (+ bcount (length step-insts))) rem-budget))
                                     (let* ((trip (- lim-op init-v))
                                            (mid-step (list (list '%add iv-reg 1)))
                                            (unrolled0
                                             (let build ((k 0) (acc '()))
                                               (if (>= k trip)
                                                   acc
                                                   (build (+ k 1)
                                                          (append acc
                                                                  (append body-only
                                                                          (if (< (+ k 1) trip) mid-step step-insts)))))))
                                            (unrolled (if opt-mov-ret?
                                                          (append unrolled0 (list (list '%mov '%ret iv-reg)))
                                                          unrolled0)))
                                       (%mir-unroll-stat-inc! 1)
                                       (list unrolled rest-after (* trip (+ bcount (length step-insts))) 'full)))
                                    ;; Budgeted 2x/4x partial unroll + epilogue
                                    (else
                                     (let* ((pref (%mir-unroll-preferred-factor body-only (mir-unroll-max-factor)))
                                            (unit (+ bcount (length step-insts)))
                                            (uf (cond
                                                  ((and (integer? lim-op) (integer? init-v) (< (- lim-op init-v) 2)) 1)
                                                  ((and (<= (* pref unit) rem-budget)
                                                        (or (not (and (integer? lim-op) (integer? init-v)))
                                                            (>= (- lim-op init-v) pref)))
                                                   pref)
                                                  ((<= (* 2 unit) rem-budget) 2)
                                                  (else 1))))
                                       (if (<= uf 1)
                                           (begin
                                             (%mir-unroll-stat-inc! 3)
                                             #f)
                                           (let* ((u-hdr (unique-label-sym "L_unr_c99_"))
                                                  (mid-step (list (list '%add iv-reg 1)))
                                                  (copies
                                                   (let build ((k 0) (acc '()))
                                                     (if (>= k uf)
                                                         acc
                                                         (build (+ k 1)
                                                                (append acc
                                                                        (append body-only
                                                                                (if (< (+ k 1) uf) mid-step step-insts)))))))
                                                  (guard-and-main
                                                   (if (integer? lim-op)
                                                       (let ((vlim (- lim-op (- uf 1))))
                                                         (if (<= lim-op 0)
                                                             full-loop-orig
                                                             (append
                                                              (list (list '%label u-hdr)
                                                                    (list '%cmp iv-reg vlim)
                                                                    (list '%jump-cond 'jge hdr-lbl))
                                                              (append copies
                                                                      (append (list (list '%direct-jump u-hdr))
                                                                              full-loop-orig)))))
                                                       (append
                                                        (list (list '%cmp lim-op 0)
                                                              (list '%jump-cond 'jle hdr-lbl)
                                                              (list '%label u-hdr)
                                                              (list '%mov '%ret lim-op)
                                                              (list '%sub '%ret (- uf 1))
                                                              (list '%cmp iv-reg '%ret)
                                                              (list '%jump-cond 'jge hdr-lbl))
                                                        (append copies
                                                                (append (list (list '%direct-jump u-hdr))
                                                                        full-loop-orig))))))
                                             (%mir-unroll-stat-inc! 2)
                                             (list guard-and-main rest-after (* uf unit) 'partial)))))))))))))
                    (else
                     (scan (cdr xs) (cons (car xs) rev-body) (- fuel 1)))))))))))

(define (%mir-c99-flat-loop-unroll-body insts)
  (if (or (null? insts) (< (length insts) 6))
      insts
      (let* ((all-targets (%mir-flat-collect-jump-targets insts))
             (max-fn-add (mir-unroll-max-fn-added-insts)))
        (let loop ((xs insts) (rev-acc '()) (added 0) (changed? #f) (fuel (mir-unroll-max-fuel)))
          (cond
            ((null? xs)
             (if changed? (reverse rev-acc) insts))
            ((<= fuel 0)
             (if changed? (append (reverse rev-acc) xs) insts))
            (else
             (let ((inst (car xs)))
               (if (and (pair? inst) (eq? (car inst) '%label) (= (length inst) 2) (symbol? (cadr inst)))
                   (let ((res (%mir-flat-try-unroll-at (cadr inst) (cdr xs) rev-acc all-targets (- max-fn-add added))))
                     (if res
                         (let ((new-insts (list-ref res 0))
                               (rest (list-ref res 1))
                               (add-n (list-ref res 2)))
                           (loop rest
                                 (append (reverse new-insts) rev-acc)
                                 (+ added add-n)
                                 #t
                                 (- fuel 1)))
                         (loop (cdr xs) (cons inst rev-acc) added changed? fuel)))
                   (loop (cdr xs) (cons inst rev-acc) added changed? fuel)))))))))

;;; -----------------------------------------------------------------------
;;; 5. Pass Entrypoints
;;; -----------------------------------------------------------------------

(define (mir-ssa-loop-unroll-optimize ir)
  (let ((chk (pco-validate-ir-seals ir)))
    (if (not (car chk))
        ir
        (%mir-transform-fn-bodies-with-name
         ir
         (lambda (fn-name blocks) (%mir-ssa-loop-unroll-blocks blocks))
         (lambda (fn-name flat)
           (if (car *lir-c99-mode*)
               (%mir-c99-flat-loop-unroll-body flat)
               flat))))))

(define (braun-ssa-loop-unroll ir)
  (mir-ssa-loop-unroll-optimize ir))
