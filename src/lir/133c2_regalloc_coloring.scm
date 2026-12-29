;;; =======================================================================
;;; Pass 133c2: Selective Adaptive Chaitin-Briggs Graph Coloring Regalloc
;;; Conforms to DSN-33-12 Phase O5 & Issue #1301
;;;
;;; Features:
;;;   - Exact CFG backward slot liveness via 3-word 48-bit fixnum bitsets
;;;     (supports up to 144 slots with O(1) bitwise set ops, zero bignums)
;;;   - Loop-depth weighted Chaitin-Briggs spill heuristic (10^min(3, depth))
;;;   - Conservative Briggs/George move coalescing for slot-to-slot copies
;;;   - Optimistic Simplify / Select coloring with multi-slot register
;;;     sharing (including callee-saved sharing across calls) & expanded
;;;     C99 x86-64 XMM pool (%f2..%f11)
;;;   - CWE-400 Fail-Closed budgets (max-vregs <= 128, max-edges <= 2048,
;;;     max-rounds <= 4, explicit fuel per SAST-SELFHOST-008-FUEL) with
;;;     instant fallback to Linear Scan on -O1 or budget overflow
;;;   - CWE-758 safety: SysV AMD64 / AAPCS64 ABI preservation, safepoint
;;;     stackmap preservation, and #1294 verify-regalloc-equivalence parity
;;;
;;; Self-hosting constraints:
;;;   - Binary + / * / append only, zero local set!, explicit fuel,
;;;     no first-class car/cdr, no dotted variadics
;;; =======================================================================

(define *lir-graph-coloring-enabled* (cons #t '()))
(define *lir-coloring-max-vregs*     (cons 128 '()))
(define *lir-coloring-max-edges*     (cons 2048 '()))
(define *lir-coloring-max-rounds*    (cons 4 '()))

;; Stats vector:
;;   [0] functions-colored
;;   [1] linear-scan-fallbacks
;;   [2] slots-colored
;;   [3] coalesced-moves
;;   [4] spills-avoided
;;   [5] budget-cutoffs
(define *lir-coloring-stats* (vector 0 0 0 0 0 0))

(define (lir-graph-coloring-enabled?)
  (car *lir-graph-coloring-enabled*))

(define (set-lir-graph-coloring-enabled! v)
  (set-car! *lir-graph-coloring-enabled* (if v #t #f)))

(define (lir-coloring-max-vregs)
  (car *lir-coloring-max-vregs*))

(define (set-lir-coloring-max-vregs! n)
  (if (and (integer? n) (> n 0) (<= n 144))
      (set-car! *lir-coloring-max-vregs* n)))

(define (lir-coloring-max-edges)
  (car *lir-coloring-max-edges*))

(define (set-lir-coloring-max-edges! n)
  (if (and (integer? n) (> n 0))
      (set-car! *lir-coloring-max-edges* n)))

(define (lir-coloring-max-rounds)
  (car *lir-coloring-max-rounds*))

(define (set-lir-coloring-max-rounds! n)
  (if (and (integer? n) (> n 0))
      (set-car! *lir-coloring-max-rounds* n)))

(define (lir-coloring-reset-stats!)
  (vector-set! *lir-coloring-stats* 0 0)
  (vector-set! *lir-coloring-stats* 1 0)
  (vector-set! *lir-coloring-stats* 2 0)
  (vector-set! *lir-coloring-stats* 3 0)
  (vector-set! *lir-coloring-stats* 4 0)
  (vector-set! *lir-coloring-stats* 5 0)
  #t)

(define (lir-coloring-stats)
  (list
    (cons 'functions-colored     (vector-ref *lir-coloring-stats* 0))
    (cons 'linear-scan-fallbacks (vector-ref *lir-coloring-stats* 1))
    (cons 'slots-colored         (vector-ref *lir-coloring-stats* 2))
    (cons 'coalesced-moves       (vector-ref *lir-coloring-stats* 3))
    (cons 'spills-avoided        (vector-ref *lir-coloring-stats* 4))
    (cons 'budget-cutoffs        (vector-ref *lir-coloring-stats* 5))))

(define (%lrc-bump-stat! idx delta)
  (vector-set! *lir-coloring-stats* idx
               (+ (vector-ref *lir-coloring-stats* idx) delta)))

;;; -----------------------------------------------------------------------
;;; 1. 3-Word 48-Bit Fixnum Bitset (Capacity: 144 Slots, Zero Bignums)
;;; -----------------------------------------------------------------------

(define *lrc-pow2-48*
  (let ((v (make-vector 48 1)))
    (let loop ((i 1) (p 2))
      (if (< i 48)
          (begin
            (vector-set! v i p)
            (loop (+ i 1) (* p 2)))))
    v))

(define *lrc-mask-48* (- (* (vector-ref *lrc-pow2-48* 47) 2) 1))

(define (%lrc-bs-make)
  (vector 0 0 0))

(define (%lrc-bs-copy bs)
  (vector (vector-ref bs 0) (vector-ref bs 1) (vector-ref bs 2)))

(define (%lrc-bs-clear-all! bs)
  (vector-set! bs 0 0)
  (vector-set! bs 1 0)
  (vector-set! bs 2 0))

(define (%lrc-bs-set! bs idx)
  (let ((w (quotient idx 48))
        (b (remainder idx 48)))
    (vector-set! bs w (bitwise-ior (vector-ref bs w) (vector-ref *lrc-pow2-48* b)))))

(define (%lrc-bs-clear! bs idx)
  (let ((w (quotient idx 48))
        (b (remainder idx 48)))
    (vector-set! bs w
                 (bitwise-and (vector-ref bs w)
                              (- *lrc-mask-48* (vector-ref *lrc-pow2-48* b))))))

(define (%lrc-bs-has? bs idx)
  (let ((w (quotient idx 48))
        (b (remainder idx 48)))
    (not (= (bitwise-and (vector-ref bs w) (vector-ref *lrc-pow2-48* b)) 0))))

(define (%lrc-bs-union! dst src)
  (vector-set! dst 0 (bitwise-ior (vector-ref dst 0) (vector-ref src 0)))
  (vector-set! dst 1 (bitwise-ior (vector-ref dst 1) (vector-ref src 1)))
  (vector-set! dst 2 (bitwise-ior (vector-ref dst 2) (vector-ref src 2))))

(define (%lrc-bs-equal? a b)
  (and (= (vector-ref a 0) (vector-ref b 0))
       (= (vector-ref a 1) (vector-ref b 1))
       (= (vector-ref a 2) (vector-ref b 2))))

(define (%lrc-bs-list bs n-slots)
  (let loop ((i 0) (acc '()))
    (if (>= i n-slots)
        (reverse acc)
        (let ((w (quotient i 48)))
          (if (= (vector-ref bs w) 0)
              (loop (* (+ w 1) 48) acc)
              (loop (+ i 1) (if (%lrc-bs-has? bs i) (cons i acc) acc)))))))

;;; -----------------------------------------------------------------------
;;; 2. Reusable Chaitin-Briggs Interference Graph Coloring Core
;;;    (Simplify + Conservative Briggs/George Coalesce + Optimistic Select)
;;; -----------------------------------------------------------------------

(define (%lrc-palette-k palette forbid-mask)
  (let loop ((ps palette) (k 0))
    (if (null? ps)
        k
        (let ((bit (cdar ps)))
          (loop (cdr ps)
                (if (= (bitwise-and forbid-mask bit) 0) (+ k 1) k))))))

(define (%lrc-uf-find alias u)
  (let loop ((cur u) (fuel 256))
    (if (<= fuel 0)
        cur
        (let ((p (vector-ref alias cur)))
          (if (= p cur)
              cur
              (loop p (- fuel 1)))))))

(define (%lrc-list-add-unique lst x)
  (if (memv x lst) lst (cons x lst)))

(define (%lrc-adj-has? adj u v)
  (if (memv v (vector-ref adj u)) #t #f))

(define (%lrc-adj-add-edge! adj u v edge-cnt-box max-edges)
  (cond
    ((= u v) #t)
    ((%lrc-adj-has? adj u v) #t)
    ((>= (car edge-cnt-box) max-edges) #f)
    (else
     (vector-set! adj u (cons v (vector-ref adj u)))
     (vector-set! adj v (cons u (vector-ref adj v)))
     (set-car! edge-cnt-box (+ (car edge-cnt-box) 1))
     #t)))

(define (%lrc-can-coalesce-briggs? u v adj active-vec k-vec palette-u forbid-u forbid-v)
  ;; Conservative Briggs criterion: combined node has < K_merged neighbors of high degree.
  (let* ((merged-forbid (bitwise-ior forbid-u forbid-v))
         (k-merged (%lrc-palette-k palette-u merged-forbid)))
    (if (<= k-merged 0)
        #f
        (let* ((nu (vector-ref adj u))
               (nv (vector-ref adj v))
               (seen-box (cons '() '()))
               (hi-box (cons 0 '())))
          (let walk ((xs nu))
            (if (pair? xs)
                (let ((t (car xs)))
                  (if (and (vector-ref active-vec t) (not (memv t (car seen-box))))
                      (begin
                        (set-car! seen-box (cons t (car seen-box)))
                        (let* ((deg-t (let dloop ((ns (vector-ref adj t)) (d 0))
                                        (if (null? ns) d
                                            (dloop (cdr ns)
                                                   (if (vector-ref active-vec (car ns)) (+ d 1) d)))))
                               (adj-both? (and (memv t nv) #t))
                               (eff-deg (if adj-both? (- deg-t 1) deg-t)))
                          (if (>= eff-deg (vector-ref k-vec t))
                              (set-car! hi-box (+ (car hi-box) 1))))))
                  (walk (cdr xs)))))
          (let walk2 ((xs nv))
            (if (pair? xs)
                (let ((t (car xs)))
                  (if (and (vector-ref active-vec t) (not (memv t (car seen-box))))
                      (begin
                        (set-car! seen-box (cons t (car seen-box)))
                        (let ((deg-t (let dloop ((ns (vector-ref adj t)) (d 0))
                                       (if (null? ns) d
                                           (dloop (cdr ns)
                                                  (if (vector-ref active-vec (car ns)) (+ d 1) d))))))
                          (if (>= deg-t (vector-ref k-vec t))
                              (set-car! hi-box (+ (car hi-box) 1))))))
                  (walk2 (cdr xs)))))
          (< (car hi-box) k-merged)))))

(define (%lrc-can-coalesce-george? u v adj active-vec k-vec)
  ;; Conservative George criterion: every active neighbor t of v either interferes with u
  ;; or has active degree < K(t).
  (let loop ((xs (vector-ref adj v)))
    (if (null? xs)
        #t
        (let ((t (car xs)))
          (if (not (vector-ref active-vec t))
              (loop (cdr xs))
              (if (%lrc-adj-has? adj u t)
                  (loop (cdr xs))
                  (let ((deg-t (let dloop ((ns (vector-ref adj t)) (d 0))
                                 (if (null? ns) d
                                     (dloop (cdr ns)
                                            (if (vector-ref active-vec (car ns)) (+ d 1) d))))))
                    (if (< deg-t (vector-ref k-vec t))
                        (loop (cdr xs))
                        #f))))))))

(define (%lrc-merge-nodes! u v alias active-vec adj weights forbid k-vec palettes)
  ;; Merges v into representative u in-place.
  (vector-set! alias v u)
  (vector-set! active-vec v #f)
  (vector-set! weights u (+ (vector-ref weights u) (vector-ref weights v)))
  (let ((nf (bitwise-ior (vector-ref forbid u) (vector-ref forbid v))))
    (vector-set! forbid u nf)
    (vector-set! k-vec u (%lrc-palette-k (vector-ref palettes u) nf)))
  ;; Redirect edges of v to u
  (let loop ((ns (vector-ref adj v)))
    (if (pair? ns)
        (let ((t (car ns)))
          (if (and (not (= t u)) (vector-ref active-vec t))
              (begin
                (if (not (%lrc-adj-has? adj u t))
                    (vector-set! adj u (cons t (vector-ref adj u))))
                (if (not (%lrc-adj-has? adj t u))
                    (vector-set! adj t (cons u (vector-ref adj t))))))
          (loop (cdr ns)))))
  (vector-set! adj v '()))

(define (lir-coloring-solve-graph n-nodes node-weights node-forbid node-palettes node-classes adj-in move-edges max-rounds fuel-init)
  ;; Pure Chaitin-Briggs graph coloring solver with conservative Briggs/George coalescing.
  ;; Inputs:
  ;;   n-nodes      : int (0..max-vregs)
  ;;   node-weights : vector of positive int weights (loop-depth weighted)
  ;;   node-forbid  : vector of physical register bitmasks forbidden for each node
  ;;   node-palettes: vector of ordered lists of (reg-sym . reg-bit)
  ;;   node-classes : vector of class symbols (only same-class nodes may coalesce)
  ;;   adj-in       : vector of neighbor index lists
  ;;   move-edges   : list of (u . v) move-affinity pairs
  ;;   max-rounds   : int CWE-400 coalescing round cap (<= 4)
  ;;   fuel-init    : int explicit fuel cap (SAST-SELFHOST-008-FUEL)
  ;; Returns:
  ;;   (list color-vec coalesced-count colored-count spilled-count)
  ;;   where color-vec[i] is (reg-sym . reg-bit) or #f (spilled).
  (let* ((alias (make-vector n-nodes 0))
         (active (make-vector n-nodes #t))
         (weights (make-vector n-nodes 1))
         (forbid (make-vector n-nodes 0))
         (k-vec (make-vector n-nodes 0))
         (adj (make-vector n-nodes '()))
         (coalesced-box (cons 0 '()))
         (fuel-box (cons (if (and (integer? fuel-init) (> fuel-init 0)) fuel-init 4096) '())))
    (let init ((i 0))
      (if (< i n-nodes)
          (begin
            (vector-set! alias i i)
            (vector-set! weights i (vector-ref node-weights i))
            (vector-set! forbid i (vector-ref node-forbid i))
            (vector-set! k-vec i (%lrc-palette-k (vector-ref node-palettes i) (vector-ref node-forbid i)))
            (vector-set! adj i (vector-ref adj-in i))
            (init (+ i 1)))))
    ;; Phase A: Conservative Briggs/George Move Coalescing (bounded by max-rounds & fuel)
    (let rloop ((round 0))
      (if (and (< round max-rounds) (> (car fuel-box) 0) (pair? move-edges))
          (let ((changed-box (cons #f '())))
            (let mloop ((ms move-edges))
              (if (and (pair? ms) (> (car fuel-box) 0))
                  (begin
                    (set-car! fuel-box (- (car fuel-box) 1))
                    (let* ((u (%lrc-uf-find alias (caar ms)))
                           (v (%lrc-uf-find alias (cdar ms))))
                      (if (and (not (= u v))
                               (vector-ref active u)
                               (vector-ref active v)
                               (eq? (vector-ref node-classes u) (vector-ref node-classes v))
                               (not (%lrc-adj-has? adj u v)))
                          (let* ((pal-u (vector-ref node-palettes u))
                                 (fu (vector-ref forbid u))
                                 (fv (vector-ref forbid v))
                                 (merged-k (%lrc-palette-k pal-u (bitwise-ior fu fv))))
                            (if (and (> merged-k 0)
                                     (or (%lrc-can-coalesce-briggs? u v adj active k-vec pal-u fu fv)
                                         (%lrc-can-coalesce-george? u v adj active k-vec)))
                                (begin
                                  (%lrc-merge-nodes! u v alias active adj weights forbid k-vec node-palettes)
                                  (set-car! coalesced-box (+ (car coalesced-box) 1))
                                  (set-car! changed-box #t))))))
                    (mloop (cdr ms)))))
            (if (car changed-box)
                (rloop (+ round 1))))))
    ;; Phase B: Simplify & Potential-Spill Stack Construction
    (let* ((in-graph (make-vector n-nodes #f))
           (deg (make-vector n-nodes 0))
           (rem-box (cons 0 '()))
           (select-stack-box (cons '() '())))
      (let init-g ((i 0))
        (if (< i n-nodes)
            (begin
              (if (vector-ref active i)
                  (begin
                    (vector-set! in-graph i #t)
                    (set-car! rem-box (+ (car rem-box) 1))
                    (vector-set! deg i
                                 (let dl ((ns (vector-ref adj i)) (d 0))
                                   (if (null? ns) d
                                       (dl (cdr ns)
                                           (if (vector-ref active (car ns)) (+ d 1) d)))))))
              (init-g (+ i 1)))))
      (let sloop ()
        (if (and (> (car rem-box) 0) (> (car fuel-box) 0))
            (begin
              (set-car! fuel-box (- (car fuel-box) 1))
              ;; Try Simplify: pick active node with deg < K_eff (prefer highest K_eff - deg, i.e., easiest node)
              (let ((simp-cand
                     (let find-s ((i 0) (best #f) (best-deg 999999) (best-w 999999999))
                       (if (>= i n-nodes)
                           best
                           (if (and (vector-ref in-graph i)
                                    (< (vector-ref deg i) (vector-ref k-vec i)))
                               (let ((di (vector-ref deg i))
                                     (wi (vector-ref weights i)))
                                 (if (or (not best)
                                         (< di best-deg)
                                         (and (= di best-deg) (< wi best-w)))
                                     (find-s (+ i 1) i di wi)
                                     (find-s (+ i 1) best best-deg best-w)))
                               (find-s (+ i 1) best best-deg best-w))))))
                (let ((pick
                       (if simp-cand
                           simp-cand
                           ;; Potential spill: pick node minimizing weight / max(1, deg)
                           ;; using integer cross-multiplication w_i * d_best < w_best * d_i
                           ;; so inner-loop high-weight nodes stay at the bottom of the stack
                           ;; and get colored FIRST during Select!
                           (let find-sp ((i 0) (best #f) (best-w 0) (best-d 1))
                             (if (>= i n-nodes)
                                 best
                                 (if (vector-ref in-graph i)
                                     (let* ((wi (vector-ref weights i))
                                            (di0 (vector-ref deg i))
                                            (di (if (> di0 0) di0 1)))
                                       (if (or (not best)
                                               (< (* wi best-d) (* best-w di)))
                                           (find-sp (+ i 1) i wi di)
                                           (find-sp (+ i 1) best best-w best-d)))
                                     (find-sp (+ i 1) best best-w best-d)))))))
                  (if pick
                      (begin
                        (vector-set! in-graph pick #f)
                        (set-car! rem-box (- (car rem-box) 1))
                        (set-car! select-stack-box (cons pick (car select-stack-box)))
                        (let ddec ((ns (vector-ref adj pick)))
                          (if (pair? ns)
                              (let ((t (car ns)))
                                (if (vector-ref in-graph t)
                                    (vector-set! deg t (- (vector-ref deg t) 1)))
                                (ddec (cdr ns)))))
                        (sloop))))))))
      ;; Phase C: Optimistic Select (Pop stack & assign physical register from palette)
      (let ((rep-color (make-vector n-nodes #f))
            (colored-box (cons 0 '()))
            (spilled-box (cons 0 '())))
        (let ploop ((stk (car select-stack-box)))
          (if (pair? stk)
              (let* ((u (car stk))
                     (used-mask
                      (let uloop ((ns (vector-ref adj u)) (m (vector-ref forbid u)))
                        (if (null? ns)
                            m
                            (let* ((t (%lrc-uf-find alias (car ns)))
                                   (tc (vector-ref rep-color t)))
                              (uloop (cdr ns) (if tc (bitwise-ior m (cdr tc)) m))))))
                     (chosen
                      (let cloop ((ps (vector-ref node-palettes u)))
                        (if (null? ps)
                            #f
                            (if (= (bitwise-and used-mask (cdar ps)) 0)
                                (car ps)
                                (cloop (cdr ps)))))))
                (if chosen
                    (vector-set! rep-color u chosen))
                (ploop (cdr stk)))))
        ;; Expand colors from representatives to all original nodes
        (let ((final-color (make-vector n-nodes #f)))
          (let eloop ((i 0))
            (if (< i n-nodes)
                (let* ((rep (%lrc-uf-find alias i))
                       (col (vector-ref rep-color rep)))
                  (vector-set! final-color i col)
                  (if col
                      (set-car! colored-box (+ (car colored-box) 1))
                      (set-car! spilled-box (+ (car spilled-box) 1)))
                  (eloop (+ i 1)))))
          (list final-color (car coalesced-box) (car colored-box) (car spilled-box)))))))

;;; -----------------------------------------------------------------------
;;; 3. CFG Basic-Block Slot Liveness, Loop Depth & Interference Builder
;;; -----------------------------------------------------------------------

(define (%lrc-body-has-safepoint? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst)
                    (memq (car inst)
                          '(%safepoint %safepoint-poll %managed-safepoint-poll
                            %alloc %managed-alloc %box-flonum %capture-cc
                            %push-handler %pop-handler)))
               (loop (cdr xs)))))))

(define (%lrc-compute-loop-depth-vec n jump-edges)
  ;; Computes natural back-edge nesting depth per instruction (capped at 3 -> weight 1..1000).
  (let ((dvec (make-vector n 0)))
    (let eloop ((es jump-edges))
      (if (pair? es)
          (let ((j (caar es)) (hdr (cdar es)))
            (if (<= hdr j)
                (let iloop ((k hdr))
                  (if (<= k j)
                      (begin
                        (let ((cur (vector-ref dvec k)))
                          (if (< cur 3)
                              (vector-set! dvec k (+ cur 1))))
                        (iloop (+ k 1))))))
            (eloop (cdr es)))))
    dvec))

(define (%lrc-depth->weight d)
  (cond
    ((<= d 0) 1)
    ((= d 1) 10)
    ((= d 2) 100)
    (else 1000)))

(define (%lrc-build-flat-cfg ivec n lbl-idx)
  ;; Splits flat instruction vector [0..n-1] into basic blocks.
  ;; Returns (list num-blks start-vec end-vec succ-vec) or #f on Fail-Closed unknown CFG.
  (let ((lbl-ht (%lir-ra-build-lbl-ht lbl-idx))
        (starts-box (cons '() '()))
        (ends-box (cons '() '())))
    (let scan ((i 0) (cur-start 0))
      (if (>= i n)
          (if (< cur-start n)
              (begin
                (set-car! starts-box (cons cur-start (car starts-box)))
                (set-car! ends-box (cons (- n 1) (car ends-box)))))
          (let* ((inst (vector-ref ivec i))
                 (is-lbl? (lir-label-inst? inst))
                 (op (and (pair? inst) (car inst)))
                 (is-term? (and op
                                (memq op '(%jump %direct-jump %jump-cond %jump-if-false
                                           %jump-if-zero %jump-if %switch %indirect-br
                                           %return %ret %raise %tail-call-closure)))))
            (cond
              ((and is-lbl? (> i cur-start))
               (set-car! starts-box (cons cur-start (car starts-box)))
               (set-car! ends-box (cons (- i 1) (car ends-box)))
               (scan (+ i 1) i))
              (is-term?
               (set-car! starts-box (cons cur-start (car starts-box)))
               (set-car! ends-box (cons i (car ends-box)))
               (scan (+ i 1) (+ i 1)))
              (else
               (scan (+ i 1) cur-start))))))
    (let* ((starts (reverse (car starts-box)))
           (ends (reverse (car ends-box)))
           (num-blks (length starts)))
      (if (= num-blks 0)
          #f
          (let* ((start-vec (list->vector starts))
                 (end-vec (list->vector ends))
                 (succ-vec (make-vector num-blks '()))
                 (inst->blk (make-vector n 0))
                 (bad-box (cons #f '())))
            (let map-b ((b 0))
              (if (< b num-blks)
                  (let ((lo (vector-ref start-vec b))
                        (hi (vector-ref end-vec b)))
                    (let mi ((k lo))
                      (if (<= k hi)
                          (begin
                            (vector-set! inst->blk k b)
                            (mi (+ k 1)))))
                    (map-b (+ b 1)))))
            (let edge-b ((b 0))
              (if (and (< b num-blks) (not (car bad-box)))
                  (let* ((hi (vector-ref end-vec b))
                         (last (vector-ref ivec hi))
                         (op (and (pair? last) (car last)))
                         (fall? (and (< (+ b 1) num-blks)
                                     (not (memq op '(%jump %direct-jump %jump-if %switch
                                                     %indirect-br %return %ret %raise
                                                     %tail-call-closure)))))
                         (s-box (cons (if fall? (list (+ b 1)) '()) '()))
                         (add-lbl!
                          (lambda (lbl allow-external?)
                            (let ((hit (%lir-ra-lbl-lookup lbl-ht lbl)))
                              (if hit
                                  (let ((tb (vector-ref inst->blk (cdr hit))))
                                    (if (not (memv tb (car s-box)))
                                        (set-car! s-box (cons tb (car s-box)))))
                                  (if (not allow-external?)
                                      (set-car! bad-box #t)))))))
                    (cond
                      ((eq? op '%jump)
                       (if (pair? (cdr last)) (add-lbl! (cadr last) #f) (set-car! bad-box #t)))
                      ((eq? op '%direct-jump)
                       (if (pair? (cdr last)) (add-lbl! (cadr last) #t) (set-car! bad-box #t)))
                      ((or (eq? op '%jump-cond) (eq? op '%jump-if-false))
                       (if (and (pair? (cdr last)) (pair? (cddr last)))
                           (add-lbl! (caddr last) #f)
                           (set-car! bad-box #t)))
                      ((eq? op '%jump-if-zero)
                       (if (pair? (cdr last)) (add-lbl! (cadr last) #f) (set-car! bad-box #t)))
                      ((eq? op '%jump-if)
                       (let ((t1 (and (pair? (cdr last)) (pair? (cddr last)) (caddr last)))
                             (t2 (cond ((= (length last) 4) (cadddr last))
                                       ((pair? (cddddr last)) (car (cddddr last)))
                                       (else #f))))
                         (if (and t1 t2)
                             (begin (add-lbl! t1 #f) (add-lbl! t2 #f))
                             (set-car! bad-box #t))))
                      ((eq? op '%switch)
                       (if (and (pair? (cdr last)) (pair? (cddr last)))
                           (begin
                             (add-lbl! (caddr last) #f)
                             (let cs-loop ((cs (lir-extract-switch-cases last)))
                               (if (pair? cs)
                                   (let ((cl (lir-extract-switch-case-label (car cs))))
                                     (if cl (add-lbl! cl #f) (set-car! bad-box #t))
                                     (cs-loop (cdr cs))))))
                           (set-car! bad-box #t)))
                      ((eq? op '%indirect-br)
                       (let ((lbls (and (pair? (cdr last)) (pair? (cddr last))
                                        (list? (caddr last)) (caddr last))))
                         (if (and lbls (pair? lbls) (<= (length lbls) 32))
                             (let il ((ls lbls))
                               (if (pair? ls)
                                   (begin (add-lbl! (car ls) #f) (il (cdr ls)))))
                             (set-car! bad-box #t))))
                      (else #f))
                    (vector-set! succ-vec b (car s-box))
                    (edge-b (+ b 1)))))
            (if (car bad-box)
                #f
                (list num-blks start-vec end-vec succ-vec)))))))

(define (%lrc-make-palette-pairs reg-list)
  (let loop ((rs reg-list) (acc '()))
    (if (null? rs)
        (reverse acc)
        (let* ((r (car rs))
               (b (lir-regalloc-reg-bit r)))
          (loop (cdr rs) (if (> b 0) (cons (cons r b) acc) acc))))))

(define (%lrc-reorder-cs-palette cs-pool already-saved-cs)
  ;; Put already-saved callee-saved registers first (zero extra save/restore cost).
  (let loop ((xs cs-pool) (saved '()) (fresh '()))
    (if (null? xs)
        (append (reverse saved) (reverse fresh))
        (if (memq (car xs) already-saved-cs)
            (loop (cdr xs) (cons (car xs) saved) fresh)
            (loop (cdr xs) saved (cons (car xs) fresh))))))

(define (%lrc-detect-move-reg-of-load inst x86-c99? safe-float-slots)
  ;; Returns (dst-reg off is-float? ty) if inst is a simple load from candidate slot off.
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (eq? op '%load) (= (length inst) 4)
                (lir-peephole-reg? (cadr inst)) (not (eq? (cadr inst) '%sp))
                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
           (list (cadr inst) (cadddr inst) #f 'i64))
          ((and x86-c99? (eq? op '%load-typed) (= (length inst) 5)
                (memq (cadr inst) '(f64 f32))
                (lir-regalloc-xmm-reg? (caddr inst))
                (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4))
                (assv (list-ref inst 4) safe-float-slots))
           (list (caddr inst) (list-ref inst 4) #t (cadr inst)))
          ((and x86-c99? (eq? op '%load-typed) (= (length inst) 5)
                (memq (cadr inst) '(i32 u32 i16 u16 i8 u8))
                (lir-peephole-reg? (caddr inst)) (not (eq? (caddr inst) '%sp))
                (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)))
           (list (caddr inst) (list-ref inst 4) #f (cadr inst)))
          (else #f)))))

(define (%lrc-detect-move-reg-of-store inst x86-c99? safe-float-slots)
  ;; Returns (src-reg off is-float? ty) if inst is a simple store of a reg to candidate slot off.
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (eq? op '%store) (= (length inst) 4)
                (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) 0)
                (lir-peephole-reg? (cadddr inst)) (not (eq? (cadddr inst) '%sp)))
           (list (cadddr inst) (caddr inst) #f 'i64))
          ((and x86-c99? (eq? op '%store-typed) (= (length inst) 5)
                (memq (cadr inst) '(f64 f32))
                (eq? (caddr inst) '%sp) (integer? (cadddr inst))
                (assv (cadddr inst) safe-float-slots)
                (lir-regalloc-xmm-reg? (list-ref inst 4)))
           (list (list-ref inst 4) (cadddr inst) #t (cadr inst)))
          ((and x86-c99? (eq? op '%store-typed) (= (length inst) 5)
                (memq (cadr inst) '(i32 u32 i16 u16 i8 u8))
                (eq? (caddr inst) '%sp) (integer? (cadddr inst))
                (lir-peephole-reg? (list-ref inst 4)) (not (eq? (list-ref inst 4) '%sp)))
           (list (list-ref inst 4) (cadddr inst) #f (cadr inst)))
          (else #f)))))

(define (lir-regalloc-graph-color insts unsafe-ivs)
  ;; Selective Chaitin-Briggs graph coloring stack-slot allocator.
  ;; Returns:
  ;;   'fallback  -> budget exceeded or unsupported CFG (caller falls back to Linear Scan)
  ;;   insts-out  -> colored instruction list (may be eq? insts if 0 slots colored)
  (let ((n (length insts)))
    (if (or (< n 2)
            (> n 16000)
            (let check-alloca ((xs insts))
              (and (pair? xs)
                   (or (and (pair? (car xs))
                            (memq (caar xs) '(%c-alloca %c-sp-adjust %block)))
                       (check-alloca (cdr xs))))))
        'fallback
        (let* ((scheme-lir? (lir-body-scheme-lir? insts))
               (c99? (not scheme-lir?))
               (aarch64? (eq? (current-target-arch) 'aarch64))
               (sbi? (eq? (current-target-arch) 'sbi))
               (x86-c99? (and c99? (not aarch64?) (not sbi?)))
               (has-sp? (or scheme-lir? (%lrc-body-has-safepoint? insts)))
               (safe-float-slots (if x86-c99? (lir-c99-safe-typed-float-slots insts unsafe-ivs) '()))
               (ivec (%lir-make-filled-vector n '()))
               (lbl-idx-box (cons '() '()))
               (raw-slots-box (cons '() '()))
               (has-any-call-box (cons #f '()))
               (has-rt-box (cons #f '())))
          ;; 1. Index instructions, labels, and candidate slots
          (let init ((xs insts) (i 0))
            (if (pair? xs)
                (let ((inst (car xs)))
                  (vector-set! ivec i inst)
                  (if (and (lir-label-inst? inst) (pair? (cdr inst)))
                      (set-car! lbl-idx-box (cons (cons (cadr inst) i) (car lbl-idx-box))))
                  (if (lir-regalloc-any-call-or-gc? inst)
                      (set-car! has-any-call-box #t))
                  (if (and c99? (lir-peephole-inst-returns-twice? inst))
                      (set-car! has-rt-box #t))
                  (let ((mat (lir-regalloc-slot-match-with-float inst x86-c99? safe-float-slots)))
                    (if (and mat (lir-regalloc-slot-safe? (cadr mat) unsafe-ivs))
                        (let* ((kind (car mat))
                               (off (cadr mat))
                               (is-st? (if (memq kind '(store fstore)) #t #f))
                               (is-fl? (if (memq kind '(fstore fload)) #t #f))
                               (e (assv off (car raw-slots-box))))
                          (if e
                              (begin
                                (set-car! (cddr e) i)
                                (set-car! (cdddr e) (+ (cadddr e) 1))
                                (if is-st? (set-car! (cddddr e) #t)))
                              ;; (off first last count has-store? first-is-store? is-float?)
                              (set-car! raw-slots-box
                                        (cons (list off i i 1 is-st? is-st? is-fl?)
                                              (car raw-slots-box)))))))
                  (init (cdr xs) (+ i 1)))))
          (let ((raw-slots (car raw-slots-box))
                (lbl-idx (car lbl-idx-box))
                (has-any-call? (car has-any-call-box))
                (has-rt? (car has-rt-box)))
            (if (null? raw-slots)
                insts
                (let* ((arg-ivs (if x86-c99? (lir-collect-call-arg-ivs insts) '()))
                       (min-call-sh
                        (let mloop ((k 0) (m #f))
                          (if (>= k n)
                              m
                              (let ((ki (vector-ref ivec k)))
                                (if (and (pair? ki)
                                         (memq (car ki) '(%direct-call %c-call %call-foreign %call-indirect))
                                         (pair? (cddr ki))
                                         (integer? (caddr ki))
                                         (> (caddr ki) 0))
                                    (mloop (+ k 1) (if m (min m (caddr ki)) (caddr ki)))
                                    (mloop (+ k 1) m))))))
                       ;; Filter eligible slots (exclude callee-saved save slots & 1-use slots)
                       (cand-slots
                        (let floop ((ss (reverse raw-slots)) (acc '()))
                          (if (null? ss)
                              (reverse acc)
                              (let* ((s (car ss))
                                     (off (car s))
                                     (fst (cadr s))
                                     (lst (caddr s))
                                     (cnt (cadddr s))
                                     (first-store? (list-ref s 5))
                                     (is-fl? (list-ref s 6))
                                     (is-cs-save?
                                      (and x86-c99? (>= cnt 2)
                                           (let ((fi (vector-ref ivec fst))
                                                 (li (vector-ref ivec lst)))
                                             (and (pair? fi) (eq? (car fi) '%store) (= (length fi) 4)
                                                  (lir-fwd-callee-saved-gpr? (cadddr fi))
                                                  (pair? li) (eq? (car li) '%load) (= (length li) 4)
                                                  (eq? (cadr li) (cadddr fi))
                                                  (let ((cs (cadddr fi)))
                                                    (or (= cnt 2)
                                                        (let rchk ((k (+ fst 1)))
                                                          (or (> k lst)
                                                              (let* ((ki (vector-ref ivec k))
                                                                     (km (lir-regalloc-slot-match-with-float ki x86-c99? safe-float-slots)))
                                                                (if (and km (eqv? (cadr km) off))
                                                                    (and (pair? ki) (eq? (car ki) '%load) (= (length ki) 4)
                                                                         (eq? (cadr ki) cs) (rchk (+ k 1)))
                                                                    (rchk (+ k 1)))))))))))))
                                (floop (cdr ss)
                                       (if (and first-store? (not is-cs-save?) (>= cnt 2))
                                           (cons s acc)
                                           acc)))))))
                  (let ((v-count (length cand-slots)))
                    (cond
                      ((= v-count 0) insts)
                      ((> v-count (lir-coloring-max-vregs))
                       (%lrc-bump-stat! 5 1)
                       (%lrc-bump-stat! 1 1)
                       'fallback)
                      (else
                       (let ((cfg (%lrc-build-flat-cfg ivec n lbl-idx)))
                         (if (not cfg)
                             (begin
                               (%lrc-bump-stat! 1 1)
                               'fallback)
                             (let* ((num-blks (car cfg))
                                    (start-vec (cadr cfg))
                                    (end-vec (caddr cfg))
                                    (succ-vec (cadddr cfg))
                                    (slot-vec (list->vector cand-slots))
                                    (off->id (let mloop ((i 0) (acc '()))
                                               (if (>= i v-count) acc
                                                   (mloop (+ i 1)
                                                          (cons (cons (car (vector-ref slot-vec i)) i) acc)))))
                                    (jump-edges (lir-collect-jump-edges ivec n lbl-idx))
                                    (depth-vec (%lrc-compute-loop-depth-vec n jump-edges))
                                    ;; Pre-decode each instruction's slot match to (kind . sid) or #f
                                    (inst-smat (make-vector n #f))
                                    (node-weights (make-vector v-count 1)))
                               (let dloop ((i 0))
                                 (if (< i n)
                                     (let ((mat (lir-regalloc-slot-match-with-float
                                                 (vector-ref ivec i) x86-c99? safe-float-slots)))
                                       (if mat
                                           (let ((hit (assv (cadr mat) off->id)))
                                             (if hit
                                                 (let ((sid (cdr hit))
                                                       (w (%lrc-depth->weight (vector-ref depth-vec i))))
                                                   (vector-set! inst-smat i (cons (car mat) sid))
                                                   (vector-set! node-weights sid
                                                                (+ (vector-ref node-weights sid) w))))))
                                       (dloop (+ i 1)))))
                               ;; 2. Compute block-level slot use/def bitsets & backward CFG liveness
                               (let ((blk-use (make-vector num-blks #f))
                                     (blk-def (make-vector num-blks #f))
                                     (live-in (make-vector num-blks #f))
                                     (live-out (make-vector num-blks #f)))
                                 (let binit ((b 0))
                                   (if (< b num-blks)
                                       (let ((ub (%lrc-bs-make))
                                             (db (%lrc-bs-make))
                                             (lo (vector-ref start-vec b))
                                             (hi (vector-ref end-vec b)))
                                         (let il ((k lo))
                                           (if (<= k hi)
                                               (let ((sm (vector-ref inst-smat k)))
                                                 (if sm
                                                     (let ((kind (car sm))
                                                           (sid (cdr sm)))
                                                       (if (memq kind '(store fstore))
                                                           (%lrc-bs-set! db sid)
                                                           (if (not (%lrc-bs-has? db sid))
                                                               (%lrc-bs-set! ub sid)))))
                                                 (il (+ k 1)))))
                                         (vector-set! blk-use b ub)
                                         (vector-set! blk-def b db)
                                         (vector-set! live-in b (%lrc-bs-copy ub))
                                         (vector-set! live-out b (%lrc-bs-make))
                                         (binit (+ b 1)))))
                                 ;; Bounded backward fixpoint (explicit fuel per SAST-SELFHOST-008-FUEL)
                                 (let* ((max-iters (+ 32 (* 4 num-blks)))
                                        (converged?
                                         (let fix ((iter 0))
                                           (if (>= iter max-iters)
                                               #f
                                               (let ((chg-box (cons #f '())))
                                                 (let bl ((b (- num-blks 1)))
                                                   (if (>= b 0)
                                                       (let ((new-out (%lrc-bs-make)))
                                                         (let sl ((ss (vector-ref succ-vec b)))
                                                           (if (pair? ss)
                                                               (begin
                                                                 (%lrc-bs-union! new-out (vector-ref live-in (car ss)))
                                                                 (sl (cdr ss)))))
                                                         (vector-set! live-out b new-out)
                                                         ;; new-in = blk-use[b] U (new-out \ blk-def[b])
                                                         (let ((new-in (%lrc-bs-make))
                                                               (ub (vector-ref blk-use b))
                                                               (db (vector-ref blk-def b)))
                                                           (let wl ((w 0))
                                                             (if (< w 3)
                                                                 (begin
                                                                   (vector-set! new-in w
                                                                                (bitwise-ior
                                                                                  (vector-ref ub w)
                                                                                  (bitwise-and
                                                                                    (vector-ref new-out w)
                                                                                    (- *lrc-mask-48* (vector-ref db w)))))
                                                                   (wl (+ w 1)))))
                                                           (if (not (%lrc-bs-equal? new-in (vector-ref live-in b)))
                                                               (begin
                                                                 (vector-set! live-in b new-in)
                                                                 (set-car! chg-box #t))))
                                                         (bl (- b 1)))))
                                                 (if (car chg-box)
                                                     (fix (+ iter 1))
                                                     #t))))))
                                   (if (not converged?)
                                       (begin
                                         (%lrc-bump-stat! 5 1)
                                         (%lrc-bump-stat! 1 1)
                                         'fallback)
                                       ;; 3. Build physical register masks, interference graph & move edges
                                       (let* ((mpair (lir-regalloc-compute-masks-pair ivec n lbl-idx))
                                              (mvec (car mpair))
                                              (avec (cdr mpair))
                                              (func-all-m
                                               (let fl ((i 0) (acc 0))
                                                 (if (>= i n) acc
                                                     (fl (+ i 1) (bitwise-ior acc (vector-ref mvec i))))))
                                              (adj (make-vector v-count '()))
                                              (edge-cnt-box (cons 0 '()))
                                              (max-edges (lir-coloring-max-edges))
                                              (edge-ovf-box (cons #f '()))
                                              (forbid (make-vector v-count 0))
                                              (live-call (make-vector v-count #f))
                                              (entry-live (vector-ref live-in 0)))
                                         ;; Walk every block backward to collect exact interference,
                                         ;; physical reg constraints, and live-across-call flags.
                                         (let bl ((b 0))
                                           (if (and (< b num-blks) (not (car edge-ovf-box)))
                                               (let ((cur-live (%lrc-bs-copy (vector-ref live-out b)))
                                                     (lo (vector-ref start-vec b))
                                                     (hi (vector-ref end-vec b)))
                                                 ;; Pairwise interference for all slots live at block exit
                                                 (let ((exit-ids (%lrc-bs-list cur-live v-count)))
                                                   (let p1 ((xs exit-ids))
                                                     (if (and (pair? xs) (not (car edge-ovf-box)))
                                                         (begin
                                                           (let p2 ((ys (cdr xs)))
                                                             (if (and (pair? ys) (not (car edge-ovf-box)))
                                                                 (begin
                                                                   (if (not (%lrc-adj-add-edge! adj (car xs) (car ys) edge-cnt-box max-edges))
                                                                       (set-car! edge-ovf-box #t))
                                                                   (p2 (cdr ys)))))
                                                           (p1 (cdr xs))))))
                                                 (let kl ((k hi))
                                                   (if (and (>= k lo) (not (car edge-ovf-box)))
                                                       (let* ((inst (vector-ref ivec k))
                                                              (sm (vector-ref inst-smat k))
                                                              (is-call? (lir-regalloc-any-call-or-gc? inst))
                                                              (mk (vector-ref mvec k))
                                                              (ak (vector-ref avec k)))
                                                         ;; Slots live AFTER k: cannot use any reg in mvec[k],
                                                         ;; and if k is a call/GC they are live-across-call.
                                                         (let ((live-ids (%lrc-bs-list cur-live v-count)))
                                                           (let sl ((ls live-ids))
                                                             (if (pair? ls)
                                                                 (let ((sid (car ls)))
                                                                   (vector-set! forbid sid (bitwise-ior (vector-ref forbid sid) mk))
                                                                   (if is-call? (vector-set! live-call sid #t))
                                                                   (sl (cdr ls))))))
                                                         ;; Handle slot access at k
                                                         (if sm
                                                             (let ((kind (car sm))
                                                                   (sid (cdr sm)))
                                                               (if (memq kind '(store fstore))
                                                                   (begin
                                                                     ;; Store writes sid -> interferes with all slots live after k
                                                                     (let ((live-ids (%lrc-bs-list cur-live v-count)))
                                                                       (let il ((ls live-ids))
                                                                         (if (and (pair? ls) (not (car edge-ovf-box)))
                                                                             (begin
                                                                               (if (not (%lrc-adj-add-edge! adj sid (car ls) edge-cnt-box max-edges))
                                                                                   (set-car! edge-ovf-box #t))
                                                                               (il (cdr ls))))))
                                                                     ;; Written register cannot clobber anything live after k
                                                                     (vector-set! forbid sid (bitwise-ior (vector-ref forbid sid) ak))
                                                                     (%lrc-bs-clear! cur-live sid))
                                                                   (begin
                                                                     ;; Load/stack-read reads sid -> now live before k
                                                                     (if (not (%lrc-bs-has? cur-live sid))
                                                                         (begin
                                                                           (let ((live-ids (%lrc-bs-list cur-live v-count)))
                                                                             (let il ((ls live-ids))
                                                                               (if (and (pair? ls) (not (car edge-ovf-box)))
                                                                                   (begin
                                                                                     (if (not (%lrc-adj-add-edge! adj sid (car ls) edge-cnt-box max-edges))
                                                                                         (set-car! edge-ovf-box #t))
                                                                                     (il (cdr ls))))))
                                                                           (%lrc-bs-set! cur-live sid)))
                                                                     ;; Stack-operand reads cannot collide with instruction's written/used regs
                                                                     (if (eq? kind 'stack)
                                                                         (vector-set! forbid sid (bitwise-ior (vector-ref forbid sid) mk)))))))
                                                         (kl (- k 1)))))
                                                 (bl (+ b 1)))))
                                         (if (car edge-ovf-box)
                                             (begin
                                               (%lrc-bump-stat! 5 1)
                                               (%lrc-bump-stat! 1 1)
                                               'fallback)
                                             ;; 4. Collect slot-to-slot copy move-affinity edges & build palettes
                                             (let* ((move-edges
                                                     (let mscan ((k 0) (acc '()))
                                                       (if (>= (+ k 1) n)
                                                           (reverse acc)
                                                           (let* ((lm (%lrc-detect-move-reg-of-load (vector-ref ivec k) x86-c99? safe-float-slots))
                                                                  (next-k (if lm
                                                                              (let sk ((j (+ k 1)))
                                                                                (if (and (< j n) (pair? (vector-ref ivec j))
                                                                                         (eq? (car (vector-ref ivec j)) '%loc))
                                                                                    (sk (+ j 1))
                                                                                    j))
                                                                              n))
                                                                  (sm (and lm (< next-k n)
                                                                           (%lrc-detect-move-reg-of-store (vector-ref ivec next-k) x86-c99? safe-float-slots))))
                                                             (if (and lm sm
                                                                      (eq? (car lm) (car sm))
                                                                      (eq? (caddr lm) (caddr sm))
                                                                      (eq? (cadddr lm) (cadddr sm)))
                                                                 (let ((h1 (assv (cadr lm) off->id))
                                                                       (h2 (assv (cadr sm) off->id)))
                                                                   (if (and h1 h2 (not (= (cdr h1) (cdr h2))))
                                                                       (mscan (+ k 1) (cons (cons (cdr h1) (cdr h2)) acc))
                                                                       (mscan (+ k 1) acc)))
                                                                 (mscan (+ k 1) acc))))))
                                                    (already-saved-cs
                                                     (if x86-c99?
                                                         (lir-regalloc-find-already-saved-cs
                                                          ivec n lbl-idx (lir-collect-escaped-stack-ivs insts))
                                                         '()))
                                                    (caller-pool (lir-regalloc-caller-pool))
                                                    (base-callee-pool
                                                     (if (or has-sp? has-rt?)
                                                         '()
                                                         (if x86-c99?
                                                             '(%tmp2 %fp %hp %env %hlim %tmp3)
                                                             (if (not has-any-call?) '(%env %hlim %tmp3) '()))))
                                                    ;; Filter out any unsaved callee-saved reg touched anywhere in the body
                                                    (safe-callee-pool
                                                     (let cp ((rs (%lrc-reorder-cs-palette base-callee-pool already-saved-cs)) (acc '()))
                                                       (if (null? rs)
                                                           (reverse acc)
                                                           (let* ((r (car rs))
                                                                  (b (lir-regalloc-reg-bit r))
                                                                  (ok? (or (memq r already-saved-cs)
                                                                           (= (bitwise-and func-all-m b) 0))))
                                                             (cp (cdr rs) (if ok? (cons r acc) acc))))))
                                                    (xmm-pool
                                                     (if x86-c99?
                                                         '(%f8 %f9 %f10 %f11 %f6 %f7 %f4 %f5 %f2 %f3)
                                                         '()))
                                                    (pal-caller-only (%lrc-make-palette-pairs caller-pool))
                                                    (pal-callee-only (%lrc-make-palette-pairs safe-callee-pool))
                                                    (pal-unified (%lrc-make-palette-pairs (append caller-pool safe-callee-pool)))
                                                    (pal-xmm (%lrc-make-palette-pairs xmm-pool))
                                                    (node-palettes (make-vector v-count '()))
                                                    (node-classes (make-vector v-count 'gpr-callfree)))
                                               ;; Assign per-node palette & class; Fail-Closed disable entry-live slots
                                               (let pinit ((i 0))
                                                 (if (< i v-count)
                                                     (let* ((s (vector-ref slot-vec i))
                                                            (off (car s))
                                                            (is-fl? (list-ref s 6))
                                                            (lcall? (vector-ref live-call i))
                                                            (arg-free?
                                                             (if x86-c99?
                                                                 (and (not (eq? arg-ivs 'all))
                                                                      (not (lir-iv-overlaps? arg-ivs off (+ off 8))))
                                                                 (or (not min-call-sh) (> off (- 0 min-call-sh))))))
                                                       (cond
                                                         ;; Entry-live slot may be uninitialized on some path -> keep on stack
                                                         ((%lrc-bs-has? entry-live i)
                                                          (vector-set! node-palettes i '())
                                                          (vector-set! node-classes i 'disabled))
                                                         (is-fl?
                                                          (if lcall?
                                                              (begin
                                                                (vector-set! node-palettes i '())
                                                                (vector-set! node-classes i 'disabled))
                                                              (begin
                                                                (vector-set! node-palettes i pal-xmm)
                                                                (vector-set! node-classes i 'xmm))))
                                                         (lcall?
                                                          (if (and arg-free? (pair? pal-callee-only))
                                                              (begin
                                                                (vector-set! node-palettes i pal-callee-only)
                                                                (vector-set! node-classes i 'gpr-callee))
                                                              (begin
                                                                (vector-set! node-palettes i '())
                                                                (vector-set! node-classes i 'disabled))))
                                                         (else
                                                          (if (and arg-free? (pair? pal-callee-only))
                                                              (begin
                                                                (vector-set! node-palettes i pal-unified)
                                                                (vector-set! node-classes i 'gpr-unified))
                                                              (begin
                                                                (vector-set! node-palettes i pal-caller-only)
                                                                (vector-set! node-classes i 'gpr-callfree)))))
                                                       (pinit (+ i 1)))))
                                               ;; 5. Solve Chaitin-Briggs Coloring!
                                               (let* ((fuel (+ 1024 (* 32 (+ v-count (car edge-cnt-box)))))
                                                      (sol (lir-coloring-solve-graph
                                                            v-count node-weights forbid node-palettes node-classes
                                                            adj move-edges (lir-coloring-max-rounds) fuel))
                                                      (color-vec (car sol))
                                                      (coal-cnt (cadr sol))
                                                      (col-cnt (caddr sol))
                                                      (sp-cnt (cadddr sol)))
                                                 (%lrc-bump-stat! 0 1)
                                                 (%lrc-bump-stat! 2 col-cnt)
                                                 (%lrc-bump-stat! 3 coal-cnt)
                                                 (%lrc-bump-stat! 4 col-cnt)
                                                 (if (= col-cnt 0)
                                                     insts
                                                     ;; 6. Build slot-reg-map & callee-saves-used, then rewrite body
                                                     (let ((slot-reg-map-box (cons '() '()))
                                                           (callee-saves-box (cons '() '())))
                                                       (let mbuild ((i 0))
                                                         (if (< i v-count)
                                                             (let ((col (vector-ref color-vec i)))
                                                               (if col
                                                                   (let ((off (car (vector-ref slot-vec i)))
                                                                         (reg (car col)))
                                                                     (set-car! slot-reg-map-box
                                                                               (cons (cons off reg) (car slot-reg-map-box)))
                                                                     (if (and (memq reg safe-callee-pool)
                                                                              (not (memq reg already-saved-cs))
                                                                              (not (assq reg (car callee-saves-box))))
                                                                         (set-car! callee-saves-box
                                                                                   (cons (cons reg off) (car callee-saves-box))))))
                                                               (mbuild (+ i 1)))))
                                                       (let* ((slot-reg-map (car slot-reg-map-box))
                                                              (callee-saves-used (car callee-saves-box))
                                                              (lbl-ht (and (pair? callee-saves-used)
                                                                           (%lir-ra-build-lbl-ht lbl-idx)))
                                                              (rewritten
                                                               (let rloop ((k (- n 1)) (acc '()))
                                                                 (if (< k 0)
                                                                     acc
                                                                     (let* ((inst (vector-ref ivec k))
                                                                            (mat (lir-regalloc-slot-match-with-float inst x86-c99? safe-float-slots))
                                                                            (hit (and mat (assv (cadr mat) slot-reg-map))))
                                                                       (cond
                                                                         (hit
                                                                          (rloop (- k 1)
                                                                                 (append (lir-regalloc-rewrite-inst inst (car hit) (cdr hit)) acc)))
                                                                         ((and (pair? callee-saves-used)
                                                                               (pair? inst)
                                                                               (or (eq? (car inst) '%return)
                                                                                   (and (eq? (car inst) '%direct-jump)
                                                                                        (pair? (cdr inst))
                                                                                        (not (%lir-ra-lbl-lookup lbl-ht (cadr inst))))))
                                                                          (let ((restores (map (lambda (cs) (list '%load (car cs) '%sp (cdr cs)))
                                                                                               callee-saves-used)))
                                                                            (rloop (- k 1) (append restores (cons inst acc)))))
                                                                         (else
                                                                          (rloop (- k 1) (cons inst acc)))))))))
                                                         (if (null? callee-saves-used)
                                                             rewritten
                                                             (let ((saves (map (lambda (cs) (list '%store '%sp (cdr cs) (car cs)))
                                                                               callee-saves-used)))
                                                               (let ploop ((xs rewritten) (head '()))
                                                                 (if (or (null? xs)
                                                                         (and (pair? (car xs))
                                                                              (not (eq? (caar xs) '%loc))
                                                                              (not (lir-label-inst? (car xs)))))
                                                                     (append (reverse head) (append saves xs))
                                                                     (ploop (cdr xs) (cons (car xs) head)))))))))))))))))))))))))))))

;;; -----------------------------------------------------------------------
;;; 4. Adaptive Global Dispatcher & Pass Manager Entrypoint
;;; -----------------------------------------------------------------------

(define (lir-regalloc-adaptive-global insts unsafe-ivs)
  ;; Selective adaptive register allocation dispatcher:
  ;;   - Scheme LIR: Linear Scan (preserves check_scheme_no_diff = 0 diff)
  ;;   - -O1 or coloring disabled: fast Linear Scan
  ;;   - C99 -O2 within CWE-400 budget: Chaitin-Briggs Graph Coloring
  ;;     (plus residual cold-call wrap if any spills remain)
  (let ((c99? (not (lir-body-scheme-lir? insts))))
    (if (and c99?
             (lir-graph-coloring-enabled?)
             (>= (pipeline-opt-level) 2)
             (not (memq 'pass-133c2-regalloc-coloring (pipeline-disabled-passes))))
        (let ((gc-res (lir-regalloc-graph-color insts unsafe-ivs)))
          (if (eq? gc-res 'fallback)
              (lir-regalloc-global-callfree insts unsafe-ivs)
              ;; Residual pass catches cold-diamond/cold-call wrappers on any remaining spilled slots
              (let ((u-rem (lir-regalloc-collect-unsafe-ivs-with-mode gc-res #t)))
                (if (eq? u-rem 'all)
                    gc-res
                    (lir-regalloc-global-callfree gc-res u-rem)))))
        (begin
          (if c99? (%lrc-bump-stat! 1 1))
          (lir-regalloc-global-callfree insts unsafe-ivs)))))

(define (lir-regalloc-graph-color-body insts)
  ;; Direct single-body entrypoint (used by pass-133c2-regalloc-coloring & unit tests).
  (if (or (null? insts) (lir-has-nested-blocks? insts))
      insts
      (let ((u (lir-regalloc-collect-unsafe-ivs-with-mode insts #t)))
        (if (eq? u 'all)
            insts
            (let ((res (lir-regalloc-graph-color insts u)))
              (if (eq? res 'fallback)
                  (lir-regalloc-global-callfree insts u)
                  (lir-regalloc-cleanup-movs res)))))))

(define (lir-pass-133c2-regalloc-coloring ir)
  (if (lir-graph-coloring-enabled?)
      (%lir-transform-ir-bodies ir lir-regalloc-graph-color-body #f)
      ir))
