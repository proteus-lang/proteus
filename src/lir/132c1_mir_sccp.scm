;;; =======================================================================
;;; Pass 132c1: MIR SSA Sparse Conditional Constant Propagation (SCCP)
;;; Extracted from 132c_mir_ssa_opts.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Sparse Conditional Constant Propagation (SCCP - Issue #973)
;;; -----------------------------------------------------------------------

(define (%mir-s64-norm n)
  (let ((m (modulo n 18446744073709551616)))
    (if (>= m 9223372036854775808)
        (- m 18446744073709551616)
        m)))

(define (%mir-lat-join a b)
  (cond
    ((eq? a 'top) b)
    ((eq? b 'top) a)
    ((eq? a 'bottom) 'bottom)
    ((eq? b 'bottom) 'bottom)
    ((and (pair? a) (pair? b) (eq? (car a) 'const) (eq? (car b) 'const))
     (if (= (cdr a) (cdr b)) a 'bottom))
    (else 'bottom)))

(define (%mir-lat-eval-opnd opnd env)
  (cond
    ((integer? opnd) (cons 'const opnd))
    ((eq? opnd #f) (cons 'const 47))
    ((%mir-vreg-id opnd)
     => (lambda (v)
          (let ((e (assq v env)))
            (if e (cdr e) 'top))))
    (else 'bottom)))

(define (%mir-sccp-eval-inst inst env)
  ;; Returns (def-id . new-lat) or #f
  (if (not (pair? inst))
      #f
      (let ((op (car inst))
            (len (length inst)))
        (case op
          ((%mov)
           (let ((d (and (>= len 2) (%mir-vreg-id (list-ref inst 1)))))
             (and d (cons d (%mir-lat-eval-opnd (list-ref inst 2) env)))))
          ((%neg %inc %not)
           (let* ((d (and (>= len 2) (%mir-vreg-id (list-ref inst 1))))
                  (l (and d (%mir-lat-eval-opnd (list-ref inst 1) env))))
             (and d
                  (cons d
                        (cond
                          ((and (pair? l) (eq? (car l) 'const))
                           (let ((ev (lir-semantics-eval-pure op (list (cdr l)) #t)))
                             (if (and ev (lir-concrete-val? ev))
                                 (cons 'const ev)
                                 'bottom)))
                          ((eq? l 'top) 'top)
                          (else 'bottom))))))
          ((%add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor %shl %shr %sar)
           (if (and (eq? op '%shr) (= len 4))
               (let* ((d (%mir-vreg-id (list-ref inst 1)))
                      (l1 (and d (%mir-lat-eval-opnd (list-ref inst 2) env)))
                      (l2 (and d (%mir-lat-eval-opnd (list-ref inst 3) env))))
                 (and d
                      (cons d
                            (cond
                              ((or (eq? l1 'bottom) (eq? l2 'bottom)) 'bottom)
                              ((or (eq? l1 'top) (eq? l2 'top)) 'top)
                              (else
                               (let ((ev (lir-semantics-eval-pure op (list (cdr l1) (cdr l2)) #t)))
                                 (if (and ev (lir-concrete-val? ev))
                                     (cons 'const ev)
                                     'bottom)))))))
               (let* ((d (and (>= len 3) (%mir-vreg-id (list-ref inst 1))))
                      (l1 (and d (%mir-lat-eval-opnd (list-ref inst 1) env)))
                      (l2 (and d (%mir-lat-eval-opnd (list-ref inst 2) env))))
                 (and d
                      (cons d
                            (cond
                              ((or (eq? l1 'bottom) (eq? l2 'bottom)) 'bottom)
                              ((or (eq? l1 'top) (eq? l2 'top)) 'top)
                              (else
                               (let ((ev (lir-semantics-eval-pure op (list (cdr l1) (cdr l2)) #t)))
                                 (if (and ev (lir-concrete-val? ev))
                                     (cons 'const ev)
                                     'bottom)))))))))
          ((%sext %zext %trunc)
           (let* ((d (and (>= len 4) (%mir-vreg-id (list-ref inst 2))))
                  (mty (and d (list-ref inst 1)))
                  (l (and d (%mir-lat-eval-opnd (list-ref inst 3) env))))
             (and d
                  (cons d
                        (if (and (pair? l) (eq? (car l) 'const))
                            (let ((ev (lir-semantics-eval-pure op (list mty (cdr l)) #t)))
                              (if (and ev (lir-concrete-val? ev))
                                  (cons 'const ev)
                                  'bottom))
                            (if (eq? l 'top) 'top 'bottom))))))
          ((%idiv %udiv %urem)
           ;; THREAT-973-1: Never speculate on division by 0 or INT64_MIN / -1
           (let ((d (and (>= len 2) (%mir-vreg-id (list-ref inst 1)))))
             (and d (cons d 'bottom))))
          (else
           (let* ((rw (%mir-inst-def-and-uses inst))
                  (d (car rw)))
             (and d (cons d 'bottom))))))))

(define (braun-ssa-sccp-blocks blocks)
  (if (or (not (%mir-block-list? blocks)) (null? blocks))
      blocks
      (let* ((entry-lbl (cadar blocks))
             ;; Count defs of each vreg across whole function to know single-def globals
             (order (map cadr blocks))
             (def-counts (%mir-gvn-count-defs blocks))
             (exec-blks-box (cons (list entry-lbl) '()))
             ;; Per-block incoming lattice map: ((lbl . ((param . lat) ...)) ...)
             (param-lat-box
              (cons (map (lambda (b)
                           (let ((lbl (cadr b))
                                 (ps (%mir-block-param-ids b)))
                             (cons lbl
                                   (map (lambda (p) (cons p (if (eq? lbl entry-lbl) 'bottom 'top))) ps))))
                         blocks)
                    '()))
             ;; Cross-block lattice map for single-def instruction vregs (Issue #1312)
             (global-lat-box (cons '() '()))
             ;; Base env marking multi-def and free/external vregs as 'bottom (never 'top)
             (non-single-base
              (let ((box (cons '() '())))
                (for-each
                 (lambda (e)
                   (if (not (= (cdr e) 1))
                       (set-car! box (cons (cons (car e) 'bottom) (car box)))))
                 def-counts)
                (for-each
                 (lambda (b)
                   (for-each
                    (lambda (inst)
                      (for-each
                       (lambda (u)
                         (if (and (not (assq u def-counts))
                                  (not (assq u (car box))))
                             (set-car! box (cons (cons u 'bottom) (car box)))))
                       (list-ref (%mir-inst-def-and-uses inst) 1)))
                    (cdddr b)))
                 blocks)
                (car box)))
             (make-block-init-env
              (lambda (pin)
                (let* ((with-global
                        (append (car global-lat-box)
                                (filter (lambda (p) (not (assq (car p) (car global-lat-box))))
                                        non-single-base))))
                  (append (map (lambda (x) (cons (car x) (cdr x))) pin)
                          (filter (lambda (p) (not (assq (car p) pin)))
                                  with-global)))))
             ;; Outgoing environment snapshot per block (for rewrite)
             (blk-env-box (cons '() '()))
             (term-const-box (cons '() '())))
        ;; Fixed-point iteration over reachable blocks (bounded)
        (let fix ((iter 0))
          (if (< iter 32)
              (let ((chg-box (cons #f '())))
                (let bloop ((bs blocks))
                  (if (pair? bs)
                      (let* ((bnode (car bs))
                             (nxt-node (and (pair? (cdr bs)) (cadr bs)))
                             (lbl (cadr bnode))
                             (nxt-lbl (and nxt-node (cadr nxt-node))))
                        (if (memq lbl (car exec-blks-box))
                            (let* ((pin (let ((e (assq lbl (car param-lat-box)))) (if e (cdr e) '())))
                                   (env0 (make-block-init-env pin))
                                   (env-out
                                    (let iloop ((is (cdddr bnode)) (env env0))
                                      (if (null? is)
                                          env
                                          (let* ((inst (car is))
                                                 (ev (%mir-sccp-eval-inst inst env)))
                                            (if ev
                                                (let ((k (assq (car ev) env)))
                                                  (iloop (cdr is)
                                                         (if k
                                                             (map (lambda (p)
                                                                    (if (eq? (car p) (car ev)) ev p))
                                                                  env)
                                                             (cons ev env))))
                                                (iloop (cdr is) env))))))
                                   (last-i (%mir-block-last-inst (cdddr bnode))))
                              ;; Propagate single-def instruction outputs to global-lat-box
                              (for-each
                               (lambda (inst)
                                 (let ((d (car (%mir-inst-def-and-uses inst))))
                                   (if (and d (%mir-gvn-is-single-def? d def-counts))
                                       (let ((de (assq d env-out)))
                                         (if de
                                             (let ((ge (assq d (car global-lat-box))))
                                               (if ge
                                                   (let ((joined (%mir-lat-join (cdr ge) (cdr de))))
                                                     (if (not (equal? joined (cdr ge)))
                                                         (begin
                                                           (set-cdr! ge joined)
                                                           (set-car! chg-box #t))))
                                                   (begin
                                                     (set-car! global-lat-box
                                                               (cons (cons d (cdr de)) (car global-lat-box)))
                                                     (set-car! chg-box #t)))))))))
                               (cdddr bnode))
                              (let ((be (assq lbl (car blk-env-box))))
                                (if be (set-cdr! be env-out)
                                    (set-car! blk-env-box (cons (cons lbl env-out) (car blk-env-box)))))
                              (let* ((raw-edges (%mir-extract-term-edges last-i nxt-lbl))
                                     (edges
                                      (cond
                                        ((and (pair? last-i) (memq (car last-i) '(%jump-if %jump-if-false)))
                                         (let ((clat (%mir-lat-eval-opnd (cadr last-i) env-out)))
                                           (cond
                                             ((and (pair? clat) (eq? (car clat) 'const))
                                              (let* ((is-false? (= (cdr clat) 47))
                                                     (chosen
                                                      (cond
                                                        ((eq? (car last-i) '%jump-if)
                                                         (if is-false? (list (cadr raw-edges)) (list (car raw-edges))))
                                                        ((eq? (car last-i) '%jump-if-false)
                                                         (if is-false?
                                                             (let ((hit (assq (caddr last-i) raw-edges)))
                                                               (list (or hit (cons (caddr last-i) '()))))
                                                             (if nxt-lbl (list (cons nxt-lbl '())) '())))
                                                        (else raw-edges))))
                                                (if (pair? chosen)
                                                    (let ((te (assq lbl (car term-const-box))))
                                                      (if te (set-cdr! te (cons is-false? (caar chosen)))
                                                          (set-car! term-const-box (cons (cons lbl (cons is-false? (caar chosen))) (car term-const-box))))))
                                                chosen))
                                             ((eq? clat 'top) '())
                                             (else raw-edges))))
                                        ((and (pair? last-i) (eq? (car last-i) '%switch))
                                         (let ((vlat (%mir-lat-eval-opnd (cadr last-i) env-out)))
                                           (cond
                                             ((and (pair? vlat) (eq? (car vlat) 'const))
                                              (let* ((v (cdr vlat))
                                                     (has-da? (= (length last-i) 5))
                                                     (cs (if has-da? (list-ref last-i 4) (list-ref last-i 3)))
                                                     (hit (let cloop ((xs cs))
                                                            (and (pair? xs)
                                                                 (if (eqv? (caar xs) v) (car xs) (cloop (cdr xs))))))
                                                     (tgt (if hit
                                                              (if (pair? (cdar hit)) (cadar hit) (cdar hit))
                                                              (caddr last-i)))
                                                     (e (let eloop ((es raw-edges))
                                                          (if (null? es) (cons tgt '())
                                                              (if (eq? (caar es) tgt) (car es) (eloop (cdr es)))))))
                                                (let ((te (assq lbl (car term-const-box))))
                                                  (if te (set-cdr! te (cons 'switch e))
                                                      (set-car! term-const-box (cons (cons lbl (cons 'switch e)) (car term-const-box)))))
                                                (list e)))
                                             ((eq? vlat 'top) '())
                                             (else raw-edges))))
                                        (else raw-edges))))
                                (for-each
                                 (lambda (edge)
                                   (let ((tgt (car edge))
                                         (args (cdr edge)))
                                     (if (memq tgt order)
                                         (begin
                                           (if (not (memq tgt (car exec-blks-box)))
                                               (begin
                                                 (set-car! exec-blks-box (cons tgt (car exec-blks-box)))
                                                 (set-car! chg-box #t)))
                                           (let ((pe (assq tgt (car param-lat-box))))
                                             (if pe
                                                 (let ploop ((ps (cdr pe)) (as args))
                                                   (if (and (pair? ps) (pair? as))
                                                       (let* ((pcell (car ps))
                                                              (alat (%mir-lat-eval-opnd (car as) env-out))
                                                              (joined (%mir-lat-join (cdr pcell) alat)))
                                                         (if (not (equal? joined (cdr pcell)))
                                                             (begin
                                                               (set-cdr! pcell joined)
                                                               (set-car! chg-box #t)))
                                                         (ploop (cdr ps) (cdr as)))))))))))
                                 edges))))
                        (bloop (cdr bs)))))
                (if (car chg-box) (fix (+ iter 1))))))
        ;; Fail-closed reachability closure: guarantee no surviving unfolded terminator
        ;; references a pruned block (Issue #1312).
        (let close-loop ((citer 0))
          (if (< citer 64)
              (let ((added-box (cons #f '())))
                (let bloop ((bs blocks))
                  (if (pair? bs)
                      (let* ((bnode (car bs))
                             (nxt-node (and (pair? (cdr bs)) (cadr bs)))
                             (lbl (cadr bnode))
                             (nxt-lbl (and nxt-node (cadr nxt-node))))
                        (if (and (memq lbl (car exec-blks-box))
                                 (not (assq lbl (car term-const-box))))
                            (let* ((last-i (%mir-block-last-inst (cdddr bnode)))
                                   (raw-edges (%mir-extract-term-edges last-i nxt-lbl)))
                              (for-each
                               (lambda (edge)
                                 (let ((tgt (car edge)))
                                   (if (and (memq tgt order)
                                            (not (memq tgt (car exec-blks-box))))
                                       (begin
                                         (set-car! exec-blks-box (cons tgt (car exec-blks-box)))
                                         (set-car! added-box #t)))))
                               raw-edges)))
                        (bloop (cdr bs)))))
                (if (car added-box) (close-loop (+ citer 1))))))
        ;; Rewrite blocks: filter dead unreachable blocks, fold constant defs & folded branches
        (let* ((exec-blks (car exec-blks-box))
               (new-blocks
                (let rloop ((bs blocks) (acc '()))
                  (if (null? bs)
                      (reverse acc)
                      (let* ((bnode (car bs))
                             (lbl (cadr bnode)))
                        (if (not (memq lbl exec-blks))
                            (rloop (cdr bs) acc)
                            (let* ((pin (let ((e (assq lbl (car param-lat-box)))) (if e (cdr e) '())))
                                   (init-env (make-block-init-env pin))
                                   (last-i (%mir-block-last-inst (cdddr bnode)))
                                   (tce (assq lbl (car term-const-box)))
                                   (rewritten-insts
                                    (let rw-loop ((is (cdddr bnode)) (cenv init-env) (iacc '()))
                                      (if (null? is)
                                          (reverse iacc)
                                          (let* ((inst (car is))
                                                 (op (and (pair? inst) (car inst))))
                                            (cond
                                              ((and (memq op '(%jump-if %jump-if-false %switch))
                                                    (eq? inst last-i)
                                                    tce)
                                               (let ((folded
                                                      (cond
                                                        ((eq? (cadr tce) 'switch)
                                                         (let ((edge (cddr tce)))
                                                           (list '%jump (car edge) (cdr edge))))
                                                        ((eq? op '%jump-if)
                                                         (let* ((is-f? (cadr tce))
                                                                (tgt (if is-f?
                                                                         (if (= (length inst) 4) (cadddr inst) (list-ref inst 4))
                                                                         (caddr inst)))
                                                                (args (%mir-term-args-to-target inst tgt)))
                                                           (list '%jump tgt args)))
                                                        ((eq? op '%jump-if-false)
                                                         (let ((is-f? (cadr tce)))
                                                           (if is-f?
                                                               (list '%jump (caddr inst) (if (pair? (cdddr inst)) (cadddr inst) '()))
                                                               (let ((nxt-b (let nloop ((xs (cdr bs)))
                                                                              (and (pair? xs)
                                                                                   (if (memq (cadar xs) exec-blks)
                                                                                       (cadar xs)
                                                                                       (nloop (cdr xs)))))))
                                                                 (if nxt-b (list '%jump nxt-b '()) inst)))))
                                                        (else inst))))
                                                 (rw-loop (cdr is) cenv (cons folded iacc))))
                                              (else
                                               (let* ((ev (%mir-sccp-eval-inst inst cenv))
                                                      (next-env
                                                       (if ev
                                                           (if (assq (car ev) cenv)
                                                               (map (lambda (p) (if (eq? (car p) (car ev)) ev p)) cenv)
                                                               (cons ev cenv))
                                                           cenv))
                                                      (new-inst
                                                       (if (and ev
                                                                (not (eq? op '%mov))
                                                                (pair? (cdr ev))
                                                                (eq? (car (cdr ev)) 'const))
                                                           (let* ((rw (%mir-inst-def-and-uses inst))
                                                                  (dst-opnd (if (memq op '(%trunc %zext %sext %fneg %fpext %fptrunc %load-typed))
                                                                                (list-ref inst 2)
                                                                                (list-ref inst 1))))
                                                             (if (and (not (list-ref rw 4)) (not (list-ref rw 5)))
                                                                 (list '%mov dst-opnd (cdr (cdr ev)))
                                                                 inst))
                                                           inst)))
                                                 (rw-loop (cdr is) next-env (cons new-inst iacc))))))))))
                              (rloop (cdr bs)
                                     (cons (cons '%block (cons lbl (cons (caddr bnode) rewritten-insts))) acc)))))))))
          (if (equal? new-blocks blocks) blocks new-blocks)))))

(define (mir-ssa-sccp-optimize ir)
  (%mir-transform-fn-blocks ir braun-ssa-sccp-blocks))

(define (braun-ssa-sccp ir)
  (mir-ssa-sccp-optimize ir))

