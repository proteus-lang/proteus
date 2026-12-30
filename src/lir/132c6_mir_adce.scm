;;; =======================================================================
;;; Pass 132c6: MIR SSA Aggressive Dead Code Elimination (ADCE)
;;; Extracted from 132c_mir_ssa_opts.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Aggressive Dead Code Elimination (ADCE - Issue #973)
;;; -----------------------------------------------------------------------

(define (braun-ssa-adce-blocks blocks)
  (if (or (not (%mir-block-list? blocks)) (null? blocks))
      blocks
      (let* ((entry-lbl (cadar blocks))
             (num-blks (length blocks))
             ;; Collect defs of every vreg id: (vreg-id -> list of (blk-lbl . inst-idx))
             (def-sites-box (cons '() '()))
             ;; Collect block params: (blk-lbl -> (p_0 p_1 ...))
             (blk-params-map (map (lambda (b) (cons (cadr b) (caddr b))) blocks))
             (param-origin-box (cons '() '())) ;; (vreg-id -> (blk-lbl . param-idx))
             ;; Critical instruction tags: (blk-lbl . inst-idx)
             (live-insts-box (cons '() '()))
             (live-params-box (cons '() '())) ;; (blk-lbl . param-idx)
             (wl-vregs-box (cons '() '()))
             (seen-vregs-box (cons '() '())))
        (define (enqueue-vreg! v)
          (if (and v (not (memq v (car seen-vregs-box))))
              (begin
                (set-car! seen-vregs-box (cons v (car seen-vregs-box)))
                (set-car! wl-vregs-box (cons v (car wl-vregs-box))))))
        ;; 1. Index defs & seed critical instructions (THREAT-973-3)
        (for-each
         (lambda (bnode)
           (let ((lbl (cadr bnode))
                 (params (caddr bnode)))
             (let ploop ((ps params) (pi 0))
               (if (pair? ps)
                   (let ((pv (%mir-vreg-id (car ps))))
                     (if pv
                         (begin
                           (set-car! param-origin-box (cons (cons pv (cons lbl pi)) (car param-origin-box)))
                           (if (eq? lbl entry-lbl)
                               (begin
                                 (set-car! live-params-box (cons (cons lbl pi) (car live-params-box)))
                                 (enqueue-vreg! pv)))))
                     (ploop (cdr ps) (+ pi 1)))))
             (let iloop ((is (cdddr bnode)) (idx 0))
               (if (pair? is)
                   (let* ((inst (car is))
                          (rw (%mir-inst-def-and-uses inst))
                          (d (list-ref rw 0))
                          (us (list-ref rw 1))
                          (side? (list-ref rw 5))
                          (tag (cons lbl idx)))
                     (if d
                         (let ((de (assq d (car def-sites-box))))
                           (if de
                               (set-cdr! de (cons tag (cdr de)))
                               (set-car! def-sites-box (cons (list d tag) (car def-sites-box))))))
                     (if side?
                         (begin
                           (set-car! live-insts-box (cons tag (car live-insts-box)))
                           (for-each enqueue-vreg! us)))
                     (iloop (cdr is) (+ idx 1)))))))
         blocks)
        ;; Also seed operands of conditional branches / switch / return / jump args to entry or live params
        ;; Note: terminators have side? = #t EXCEPT (%jump ...) args are only needed if receiver param is live!
        ;; Re-scan terminators accurately: only enqueue terminator cond/val directly, not dead %jump args.
        ;; Because generic else clause in %mir-inst-def-and-uses scanned all vregs in terminators,
        ;; refine worklist by tracking only cond/val of terminators + lazy param-arg edges!
        (let* ((inst-map
                (let ml ((bs blocks) (acc '()))
                  (if (null? bs) acc
                      (let ((lbl (cadar bs)))
                        (ml (cdr bs)
                            (let il ((is (cdddar bs)) (idx 0) (a2 acc))
                              (if (null? is) a2
                                  (il (cdr is) (+ idx 1) (cons (cons (cons lbl idx) (car is)) a2)))))))))
               ;; Incoming edges list: (target-lbl . (args1 args2 ...))
               (in-edges-box (cons '() '())))
          (for-each
           (lambda (bnode)
             (let ((last-i (%mir-block-last-inst (cdddr bnode))))
               (for-each
                (lambda (e)
                  (let ((tlbl (car e)) (args (cdr e)))
                    (if (pair? args)
                        (let ((ee (assq tlbl (car in-edges-box))))
                          (if ee
                              (set-cdr! ee (cons args (cdr ee)))
                              (set-car! in-edges-box (cons (list tlbl args) (car in-edges-box))))))))
                (%mir-extract-term-edges last-i #f))))
           blocks)
          ;; Worklist closure over def-use & live block params via generic SSOT Mark-and-Sweep (#1402)
          (lir-dce-mark-sweep-worklist
           (car wl-vregs-box)
           (lambda (v)
             (let ((next-box (cons '() '())))
               ;; 1. Mark all defs of v live
               (let ((de (assq v (car def-sites-box))))
                 (if de
                     (for-each
                      (lambda (tag)
                        (if (not (member tag (car live-insts-box)))
                            (let* ((inst (cdr (assoc tag inst-map)))
                                   (us (list-ref (%mir-inst-def-and-uses inst) 1)))
                              (set-car! live-insts-box (cons tag (car live-insts-box)))
                              (for-each
                               (lambda (u)
                                 (if u (set-car! next-box (cons u (car next-box)))))
                               us))))
                      (cdr de))))
               ;; 2. If v is a block parameter (lbl . pi), mark corresponding incoming jump args live
               (let ((po (assq v (car param-origin-box))))
                 (if po
                     (let ((pblk (cadr po))
                           (pidx (cddr po)))
                       (if (not (member (cdr po) (car live-params-box)))
                           (set-car! live-params-box (cons (cdr po) (car live-params-box))))
                       (let ((ie (assq pblk (car in-edges-box))))
                         (if ie
                             (for-each
                              (lambda (args)
                                (if (< pidx (length args))
                                    (let ((av (%mir-vreg-id (list-ref args pidx))))
                                      (if av (set-car! next-box (cons av (car next-box)))))))
                              (cdr ie)))))))
               (car next-box))))
          ;; Sweep: keep only live instructions, and prune dead non-entry block params & matching edge args
          (let* ((live-tags (car live-insts-box))
                 (live-ps (car live-params-box))
                 (filter-by-live-params
                  (lambda (target-lbl vals)
                    (let* ((pe (assq target-lbl blk-params-map))
                           (ps (if pe (cdr pe) '())))
                      (if (or (eq? target-lbl entry-lbl) (not (= (length ps) (length vals))))
                          vals
                          (let loop ((xs vals) (pi 0) (acc '()))
                            (if (null? xs)
                                (reverse acc)
                                (loop (cdr xs) (+ pi 1)
                                      (if (member (cons target-lbl pi) live-ps)
                                          (cons (car xs) acc)
                                          acc))))))))
                 (prune-term-args
                  (lambda (term)
                    (if (not (pair? term))
                        term
                        (case (car term)
                          ((%jump)
                           (if (pair? (cddr term))
                               (list '%jump (cadr term) (filter-by-live-params (cadr term) (caddr term)))
                               term))
                          ((%jump-if)
                           (if (> (length term) 4)
                               (list '%jump-if (cadr term)
                                     (caddr term) (filter-by-live-params (caddr term) (list-ref term 3))
                                     (list-ref term 4) (filter-by-live-params (list-ref term 4) (list-ref term 5)))
                               term))
                          ((%jump-if-false)
                           (if (pair? (cdddr term))
                               (list '%jump-if-false (cadr term) (caddr term)
                                     (filter-by-live-params (caddr term) (cadddr term)))
                               term))
                          ((%switch)
                           (let ((has-da? (= (length term) 5)))
                             (if has-da?
                                 (list '%switch (cadr term) (caddr term)
                                       (filter-by-live-params (caddr term) (list-ref term 3))
                                       (map (lambda (c)
                                              (if (and (pair? c) (pair? (cdr c)) (pair? (cddr c)))
                                                  (list (car c) (cadr c) (filter-by-live-params (cadr c) (caddr c)))
                                                  c))
                                            (list-ref term 4)))
                                 term)))
                          (else term)))))
                 (swept
                  (map (lambda (bnode)
                         (let* ((lbl (cadr bnode))
                                (new-params (filter-by-live-params lbl (caddr bnode)))
                                (new-insts
                                 (let flt ((xs (cdddr bnode)) (idx 0) (acc '()))
                                   (if (null? xs)
                                       (reverse acc)
                                       (let ((inst (car xs)))
                                         (flt (cdr xs) (+ idx 1)
                                              (if (member (cons lbl idx) live-tags)
                                                  (cons (prune-term-args inst) acc)
                                                  acc)))))))
                           (cons '%block (cons lbl (cons new-params new-insts)))))
                       blocks)))
            (if (equal? swept blocks) blocks swept))))))

(define (mir-ssa-adce-optimize ir)
  (%mir-transform-fn-blocks ir braun-ssa-adce-blocks))

(define (braun-ssa-adce ir)
  (mir-ssa-adce-optimize ir))

