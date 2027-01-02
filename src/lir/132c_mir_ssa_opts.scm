;;; =======================================================================
;;; Pass 132c: L_mir_ssa Optimizations - Loop/LICM/SCCP/GVN/ADCE/BCE
;;; Extracted from 132_lir_braun_ssa.scm (Issue #1019)
;;; =======================================================================
;;; =======================================================================
;;; Step 3 / Issues #976 & #973:
;;; L_mir_ssa Loop Analysis, Preheader Normalization, LICM, SCCP, GVN, ADCE
;;; =======================================================================

(define (%mir-block-list? xs)
  (and (pair? xs)
       (pair? (car xs))
       (eq? (caar xs) '%block)
       (pair? (cdar xs))
       (pair? (cddar xs))))

(define (%mir-map-keep-eq proc xs)
  (let loop ((rem xs) (acc '()) (changed? #f))
    (if (null? rem)
        (if changed? (reverse acc) xs)
        (let* ((orig (car rem))
               (mapped (proc orig)))
          (if (eq? mapped orig)
              (loop (cdr rem) (cons orig acc) changed?)
              (loop (cdr rem) (cons mapped acc) #t))))))

(define (%mir-transform-fn-blocks ir blocks-fn)
  (letrec ((tx-fn
            (lambda (form)
              (if (not (pair? form))
                  form
                  (case (car form)
                    ((%lir-function %lir-main)
                     (let ((new-rest
                            (%mir-map-keep-eq
                             (lambda (sub)
                               (if (and (pair? sub) (eq? (car sub) 'body) (%mir-block-list? (cdr sub)))
                                   (let* ((ob (cdr sub))
                                          (nb (blocks-fn ob)))
                                     (if (eq? nb ob) sub (cons 'body nb)))
                                   sub))
                             (cdr form))))
                       (if (eq? new-rest (cdr form))
                           form
                           (cons (car form) new-rest))))
                    ((%lir-functions)
                     (let ((nfs (%mir-map-keep-eq tx-fn (cdr form))))
                       (if (eq? nfs (cdr form)) form (cons '%lir-functions nfs))))
                    (else form))))))
    (cond
      ((null? ir) '())
      ((%mir-block-list? ir) (blocks-fn ir))
      ((and (pair? ir) (eq? (car ir) '%lir-program))
       (let ((nc (%mir-map-keep-eq tx-fn (cdr ir))))
         (if (eq? nc (cdr ir)) ir (cons '%lir-program nc))))
      ((and (pair? ir) (memq (car ir) '(%lir-function %lir-main)))
       (tx-fn ir))
      (else ir))))

(define (%mir-vreg-id x)
  (cond
    ((pair? x)
     (cond
       ((and (eq? (car x) '%reg) (pair? (cdr x)))
        (let ((sym (if (pair? (cddr x)) (caddr x) (cadr x))))
          (if (and (symbol? sym) (not (lir-physical-register-sym? sym))) sym #f)))
       ((and (eq? (car x) '%freg) (pair? (cdr x)))
        (let ((sym (cadr x)))
          (if (and (symbol? sym) (not (memq sym *canonical-lir-float-registers*))) sym #f)))
       (else #f)))
    ((symbol? x)
     (if (or (lir-physical-register-sym? x)
             (memq x *canonical-lir-float-registers*)
             (eq? x '%ret8))
         #f
         x))
    (else #f)))

(define (%mir-vreg-mty x)
  (cond
    ((and (pair? x) (eq? (car x) '%reg) (pair? (cdr x)) (pair? (cddr x))
          (lir-canonical-machine-type? (cadr x)))
     (cadr x))
    ((and (pair? x) (eq? (car x) '%freg) (pair? (cdr x)))
     'f64)
    (else #f)))

(define (%mir-make-vreg mty sym)
  (if (and mty (lir-canonical-machine-type? mty))
      (list '%reg mty sym)
      (list '%reg sym)))

(define (%mir-vreg-with-sym template sym)
  (cond
    ((and (pair? template) (eq? (car template) '%reg) (pair? (cdr template)))
     (if (and (pair? (cddr template)) (lir-canonical-machine-type? (cadr template)))
         (list '%reg (cadr template) sym)
         (list '%reg sym)))
    ((and (pair? template) (eq? (car template) '%freg) (pair? (cdr template)))
     (list '%reg 'f64 sym))
    ((symbol? template) sym)
    (else (list '%reg sym))))

(define (%mir-vreg-as-opnd p)
  (cond
    ((and (pair? p) (memq (car p) '(%reg %freg))) p)
    ((symbol? p) (list '%reg p))
    (else p)))

(define (%mir-phys-reg-opnd? x)
  (cond
    ((pair? x)
     (cond
       ((and (eq? (car x) '%reg) (pair? (cdr x)))
        (let ((sym (if (pair? (cddr x)) (caddr x) (cadr x))))
          (and (symbol? sym)
               (or (lir-physical-register-sym? sym)
                   (eq? sym '%ret8)))))
       ((and (eq? (car x) '%freg) (pair? (cdr x)))
        (let ((sym (cadr x)))
          (and (symbol? sym) (memq sym *canonical-lir-float-registers*))))
       (else #f)))
    ((symbol? x)
     (or (lir-physical-register-sym? x)
         (memq x *canonical-lir-float-registers*)
         (eq? x '%ret8)))
    (else #f)))

(define (%mir-block-last-inst insts)
  (if (null? insts)
      #f
      (let loop ((xs insts))
        (if (null? (cdr xs)) (car xs) (loop (cdr xs))))))

(define (%mir-block-drop-last insts)
  (if (or (null? insts) (null? (cdr insts)))
      '()
      (cons (car insts) (%mir-block-drop-last (cdr insts)))))

(define (%mir-term-opcode? op)
  (memq op '(%jump %direct-jump %jump-if %jump-if-false %jump-cond %jump-if-zero %switch %indirect-br %return %ret %raise %tail-call-closure)))

(define (%mir-term-succs term next-lbl valid-lbls)
  (if (not (pair? term))
      (if next-lbl (list next-lbl) '())
      (let ((op (car term)))
        (case op
          ((%jump %direct-jump)
           (let ((t (and (pair? (cdr term)) (cadr term))))
             (if (and t (memq t valid-lbls)) (list t) '())))
          ((%jump-if)
           (let* ((t1 (and (>= (length term) 3) (caddr term)))
                  (t2 (cond ((= (length term) 4) (cadddr term))
                            ((>= (length term) 5) (list-ref term 4))
                            (else #f)))
                  (s0 (if (and t1 (memq t1 valid-lbls)) (list t1) '())))
             (if (and t2 (memq t2 valid-lbls) (not (memq t2 s0)))
                 (append s0 (list t2))
                 s0)))
          ((%jump-if-false %jump-cond)
           (let* ((t1 (and (>= (length term) 3) (caddr term)))
                  (s0 (if (and t1 (memq t1 valid-lbls)) (list t1) '())))
             (if (and next-lbl (not (memq next-lbl s0)))
                 (append s0 (list next-lbl))
                 s0)))
          ((%jump-if-zero)
           (let* ((t1 (and (pair? (cdr term)) (cadr term)))
                  (s0 (if (and t1 (memq t1 valid-lbls)) (list t1) '())))
             (if (and next-lbl (not (memq next-lbl s0)))
                 (append s0 (list next-lbl))
                 s0)))
          ((%switch)
           (let* ((def-lbl (and (>= (length term) 3) (caddr term)))
                  (raw-cases (cond ((= (length term) 5) (list-ref term 4))
                                   ((>= (length term) 4) (list-ref term 3))
                                   (else '())))
                  (s0 (if (and def-lbl (memq def-lbl valid-lbls)) (list def-lbl) '())))
             (let loop ((cs (if (list? raw-cases) raw-cases '())) (acc s0))
               (if (null? cs)
                   acc
                   (let* ((c (car cs))
                          (clbl (if (pair? c) (if (pair? (cdr c)) (cadr c) (cdr c)) #f)))
                     (loop (cdr cs)
                           (if (and clbl (memq clbl valid-lbls) (not (memq clbl acc)))
                               (append acc (list clbl))
                               acc)))))))
          ((%indirect-br)
           (let ((lbls (if (and (>= (length term) 3) (list? (caddr term))) (caddr term) '())))
             (if (> (length lbls) 32)
                 '()
                 (let loop ((ls lbls) (acc '()))
                   (if (null? ls)
                       (reverse acc)
                       (let ((l (car ls)))
                         (loop (cdr ls)
                               (if (and (memq l valid-lbls) (not (memq l acc)))
                                   (cons l acc)
                                   acc))))))))
          ((%return %ret %raise %tail-call-closure)
           '())
          (else
           (if next-lbl (list next-lbl) '()))))))

(define (%mir-build-cfg-graph blocks)
  ;; Returns (order preds succs idoms) from a list of %block forms.
  (let* ((order (map cadr blocks))
         (succs-box (cons '() '()))
         (preds-box (cons (map (lambda (l) (cons l '())) order) '())))
    (let loop ((bs blocks))
      (if (pair? bs)
          (let* ((b (car bs))
                 (lbl (cadr b))
                 (insts (cdddr b))
                 (last-i (%mir-block-last-inst insts))
                 (nxt (and (pair? (cdr bs)) (cadadr bs)))
                 (bsuccs (%mir-term-succs last-i nxt order)))
            (set-car! succs-box (cons (cons lbl bsuccs) (car succs-box)))
            (for-each
             (lambda (s)
               (let ((pe (assq s (car preds-box))))
                 (if (and pe (not (memq lbl (cdr pe))))
                     (set-cdr! pe (append (cdr pe) (list lbl))))))
             bsuccs)
            (loop (cdr bs)))))
    ;; Reverse postorder ordering from entry for Cooper-Harvey-Kennedy dominators
    (let* ((succs (reverse (car succs-box)))
           (preds (car preds-box))
           (visited-box (cons '() '()))
           (post-box (cons '() '())))
      (letrec ((dfs
                (lambda (u)
                  (if (not (memq u (car visited-box)))
                      (begin
                        (set-car! visited-box (cons u (car visited-box)))
                        (let ((se (assq u succs)))
                          (if se (for-each dfs (cdr se))))
                        (set-car! post-box (cons u (car post-box))))))))
        (if (pair? order) (dfs (car order)))
        (let* ((rpo (car post-box))
               (idom (map (lambda (b) (cons b (if (and (pair? rpo) (eq? b (car rpo))) b #f))) rpo)))
          (let outer ((changed? #t))
            (if changed?
                (let inner ((bs (if (pair? rpo) (cdr rpo) '())) (any? #f))
                  (if (null? bs)
                      (outer any?)
                      (let* ((b (car bs))
                             (ps (let ((pe (assq b preds))) (if pe (cdr pe) '())))
                             (pps (filter (lambda (p) (let ((c (assq p idom))) (and c (cdr c)))) ps)))
                        (if (null? pps)
                            (inner (cdr bs) any?)
                            (let* ((new-id
                                    (let foldp ((xs (cdr pps)) (acc (car pps)))
                                      (if (null? xs) acc
                                          (foldp (cdr xs) (braun-intersect-doms rpo idom (car xs) acc)))))
                                   (cur (assq b idom)))
                              (if (not (eq? (cdr cur) new-id))
                                  (begin (set-cdr! cur new-id) (inner (cdr bs) #t))
                                  (inner (cdr bs) any?)))))))
                (list order preds succs (filter (lambda (e) (cdr e)) idom) rpo))))))))

(define (braun-dominates? idoms a b)
  (if (eq? a b)
      #t
      (let ((limit (+ 1 (length idoms))))
        (let loop ((cur b) (steps 0))
          (cond
            ((eq? cur a) #t)
            ((>= steps limit) #f)
            (else
             (let ((e (assq cur idoms)))
               (if (or (not e) (not (cdr e)) (eq? (cdr e) cur))
                   #f
                   (loop (cdr e) (+ steps 1))))))))))

(define (braun-detect-natural-loops cfg-or-blocks)
  (let ((graph
         (cond
           ((%mir-block-list? cfg-or-blocks)
            (%mir-build-cfg-graph cfg-or-blocks))
           ((and (pair? cfg-or-blocks) (assq 'order cfg-or-blocks) (assq 'preds cfg-or-blocks))
            (let ((order (braun-cfg-ref cfg-or-blocks 'order))
                  (preds (braun-cfg-ref cfg-or-blocks 'preds))
                  (succs (braun-cfg-ref cfg-or-blocks 'succs))
                  (idoms (braun-compute-dominators cfg-or-blocks)))
              (list order preds succs idoms order)))
           (else #f))))
    (if (not graph)
        '()
        (let* ((order (list-ref graph 0))
               (preds (list-ref graph 1))
               (succs (list-ref graph 2))
               (idoms (list-ref graph 3))
               (back-edges-box (cons '() '())))
          ;; 1. Collect all back-edges grouped by header
          (for-each
           (lambda (tail)
             (let ((se (assq tail succs)))
               (if se
                   (for-each
                    (lambda (hdr)
                      (if (and (assq hdr idoms) (assq tail idoms)
                               (braun-dominates? idoms hdr tail))
                          (let ((he (assq hdr (car back-edges-box))))
                            (if he
                                (if (not (memq tail (cdr he)))
                                    (set-cdr! he (append (cdr he) (list tail))))
                                (set-car! back-edges-box (cons (list hdr tail) (car back-edges-box)))))))
                    (cdr se)))))
           order)
          ;; 2. Build natural loop body for each header
          (let* ((raw-loops
                  (map
                   (lambda (he)
                     (let* ((hdr (car he))
                            (latches (cdr he))
                            (body
                             (let bfs ((wl (filter (lambda (t) (not (eq? t hdr))) latches))
                                       (bset (list hdr)))
                               (if (null? wl)
                                   (filter (lambda (lbl) (memq lbl bset)) order)
                                   (let ((u (car wl)))
                                     (if (memq u bset)
                                         (bfs (cdr wl) bset)
                                         (let* ((ps (let ((pe (assq u preds))) (if pe (cdr pe) '())))
                                                (new-wl (append ps (cdr wl))))
                                           (bfs new-wl (cons u bset))))))))
                            (reducible?
                             (let chk ((bs body))
                               (or (null? bs)
                                   (let ((b (car bs)))
                                     (and (or (eq? b hdr)
                                              (let ((ps (let ((pe (assq b preds))) (if pe (cdr pe) '()))))
                                                (let pchk ((xs ps))
                                                  (or (null? xs)
                                                      (and (memq (car xs) body) (pchk (cdr xs)))))))
                                          (chk (cdr bs)))))))
                            (outside-preds
                             (filter (lambda (p) (not (memq p body)))
                                     (let ((pe (assq hdr preds))) (if pe (cdr pe) '()))))
                            (exits
                             (let eloop ((bs body) (acc '()))
                               (if (null? bs)
                                   (reverse acc)
                                   (let* ((b (car bs))
                                          (se (assq b succs))
                                          (bsuccs (if se (cdr se) '())))
                                     (eloop (cdr bs)
                                            (let sloop ((ss bsuccs) (a2 acc))
                                              (if (null? ss)
                                                  a2
                                                  (if (memq (car ss) body)
                                                      (sloop (cdr ss) a2)
                                                      (sloop (cdr ss) (cons (cons b (car ss)) a2))))))))))
                            (preheader
                             (if (and (= (length outside-preds) 1)
                                      (let* ((op (car outside-preds))
                                             (ose (assq op succs)))
                                        (and ose (= (length (cdr ose)) 1)
                                             (eq? (cadr ose) hdr))))
                                 (car outside-preds)
                                 #f)))
                       (list (cons 'header hdr)
                             (cons 'latches latches)
                             (cons 'body body)
                             (cons 'outside-preds outside-preds)
                             (cons 'exits exits)
                             (cons 'reducible? reducible?)
                             (cons 'preheader preheader))))
                   (reverse (car back-edges-box))))
                 ;; 3. Compute nesting depth (number of strict enclosing loops + 1)
                 (with-depth
                  (map
                   (lambda (lp)
                     (let* ((hdr (cdr (assq 'header lp)))
                            (bset (cdr (assq 'body lp)))
                            (depth
                             (+ 1
                                (let dloop ((others raw-loops) (d 0))
                                  (if (null? others)
                                      d
                                      (let* ((o (car others))
                                             (oh (cdr (assq 'header o)))
                                             (ob (cdr (assq 'body o))))
                                        (dloop (cdr others)
                                               (if (and (not (eq? oh hdr))
                                                        (memq hdr ob)
                                                        (<= (length bset) (length ob)))
                                                   (+ d 1)
                                                   d))))))))
                       (cons (cons 'depth depth) lp)))
                   raw-loops)))
            ;; 4. Sort innermost-first (descending depth, then reverse order index)
            (let sloop ((xs with-depth) (sorted '()))
              (if (null? xs)
                  sorted
                  (let* ((cur (car xs))
                         (cd (cdr (assq 'depth cur)))
                         (ch (braun-block-rpo-index order (cdr (assq 'header cur)))))
                    (let ins ((ys sorted) (hd '()))
                      (if (null? ys)
                          (sloop (cdr xs) (reverse (cons cur hd)))
                          (let* ((yd (cdr (assq 'depth (car ys))))
                                 (yh (braun-block-rpo-index order (cdr (assq 'header (car ys))))))
                            (if (or (> cd yd) (and (= cd yd) (> ch yh)))
                                (sloop (cdr xs) (append (reverse hd) (cons cur ys)))
                                (ins (cdr ys) (cons (car ys) hd))))))))))))))

(define (pm-compute-loop-info ast)
  (cond
    ((%mir-block-list? ast) (braun-detect-natural-loops ast))
    ((and (pair? ast) (assq 'order ast) (assq 'preds ast))
     (braun-detect-natural-loops ast))
    ((and (pair? ast) (eq? (car ast) '%lir-program))
     (let ((fns-c (assq '%lir-functions (cdr ast)))
           (main-c (assq '%lir-main (cdr ast))))
       (let ((acc-box (cons '() '())))
         (if fns-c
             (for-each
              (lambda (fn)
                (let ((bc (assq 'body (cddr fn))))
                  (if (and bc (%mir-block-list? (cdr bc)))
                      (set-car! acc-box (cons (cons (cadr fn) (braun-detect-natural-loops (cdr bc))) (car acc-box))))))
              (cdr fns-c)))
         (if (and main-c (assq 'body (cdr main-c)) (%mir-block-list? (cdr (assq 'body (cdr main-c)))))
             (set-car! acc-box (cons (cons 'main (braun-detect-natural-loops (cdr (assq 'body (cdr main-c))))) (car acc-box))))
         (reverse (car acc-box)))))
    ((and (pair? ast) (memq (car ast) '(%lir-function %lir-main)))
     (let ((bc (assq 'body (cdr ast))))
       (if (and bc (%mir-block-list? (cdr bc)))
           (braun-detect-natural-loops (cdr bc))
           '())))
    (else '())))

;;; -----------------------------------------------------------------------
;;; L_mir_ssa Structural Def/Use Inspector & Rewriter
;;; -----------------------------------------------------------------------

(define (%mir-collect-vreg-ids opnds)
  (let loop ((xs opnds) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((v (%mir-vreg-id (car xs))))
          (loop (cdr xs) (if v (cons v acc) acc))))))

(define (%mir-any-phys-reg? opnds)
  (let loop ((xs opnds))
    (cond
      ((null? xs) #f)
      ((%mir-phys-reg-opnd? (car xs)) #t)
      (else (loop (cdr xs))))))

(define (%mir-opnd-memq-id? d opnds)
  (and d
       (let loop ((xs opnds))
         (cond
           ((null? xs) #f)
           ((eq? (%mir-vreg-id (car xs)) d) #t)
           (else (loop (cdr xs)))))))

(define (%mir-inst-def-and-uses inst)
  ;; SSOT-driven via src/lir/lir_op_meta.scm (Issue #1402 / DSN-33-15 Phase D1).
  ;; Returns (def-id use-ids write-only? pure-non-trap? is-load? is-side-effect?)
  (if (not (pair? inst))
      (list #f '() #f #f #f #t)
      (let* ((op (car inst))
             (len (length inst))
             (meta (if (symbol? op) (lir-op-meta-lookup op) #f)))
        (cond
          ((not meta)
           (let ((us-box (cons '() '())))
             (letrec ((scan (lambda (t)
                              (cond
                                ((%mir-vreg-id t)
                                 => (lambda (v)
                                      (if (not (memq v (car us-box)))
                                          (set-car! us-box (cons v (car us-box))))))
                                ((pair? t)
                                 (if (not (memq (car t) '(%label %global-addr %c-tls-addr %code-ref %blockaddr %str-ref)))
                                     (begin
                                       (scan (car t))
                                       (scan (cdr t)))))))))
               (scan (cdr inst))
               (list #f (reverse (car us-box)) #f #f #f #t))))
          ;; Control terminators
          ((eq? (lir-op-meta-side-effect meta) 'control)
           (if (memq op '(%jump %direct-jump))
               (list #f '() #f #f #f #t)
               (let ((u (and (>= len 2) (%mir-vreg-id (list-ref inst 1)))))
                 (list #f (if u (list u) '()) #f #f #f #t))))
          ;; Flag-dependent compare/setcc ops: keep critical & never hoist
          ((memq op '(%set-boolean %setb %setbe %seta %setae %fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge))
           (let ((d (and (>= len 2) (%mir-vreg-id (list-ref inst 1))))
                 (us (%mir-collect-vreg-ids (if (>= len 3) (cddr inst) '()))))
             (list d us #t #f #f #t)))
          ;; %global-ref: read-mem without base vreg (legacy MIR pure-const contract)
          ((eq? op '%global-ref)
           (let ((d (and (>= len 2) (%mir-vreg-id (list-ref inst 1)))))
             (list d '() #t #t #f (not d))))
          ;; Memory loads
          ((and (eq? (lir-op-meta-side-effect meta) 'read-mem)
                (memq op '(%load %load-byte-zx %load-typed %vload-128)))
           (let* ((ws (lir-op-meta-writes inst))
                  (rs (lir-op-reads inst))
                  (d (and (pair? ws) (%mir-vreg-id (car ws))))
                  (us (%mir-collect-vreg-ids rs)))
             (list d us #t #f #t (not d))))
          ;; Trapping division ops (non-pure, non-load, dead if result unused)
          ((memq op '(%fdiv %vdiv-f64x2))
           (let* ((ws (lir-op-meta-writes inst))
                  (rs (lir-op-reads inst))
                  (d (and (pair? ws) (%mir-vreg-id (car ws))))
                  (us (%mir-collect-vreg-ids rs)))
             (list d us #f #f #f (not d))))
          ;; Pure SSOT-classified ops (excluding non-MIR multi-def / flag-only / boxing ops)
          ((and (eq? (lir-op-meta-side-effect meta) 'pure)
                (memq op '(%mov %fmov %sitofp %uitofp %fptosi %fptoui
                           %vmov-128 %vsplat-i32x4 %vsplat-i64x2
                           %vpack-f64x2 %vextract-f64x2
                           %vadd-f64x2 %vsub-f64x2 %vmul-f64x2
                           %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
                           %vxor-128 %vand-128 %vor-128
                           %global-addr %c-tls-addr %code-ref %blockaddr %str-ref
                           %trunc %zext %sext %fneg %fpext %fptrunc
                           %add %raw-add %sub %raw-sub %imul %raw-mul
                           %bit-and %bit-or %bit-xor %shl %shr %sar
                           %fadd %fsub %fmul %neg %inc %not)))
           (let* ((ws (lir-op-meta-writes inst))
                  (rs (lir-op-reads inst))
                  (d (and (pair? ws) (%mir-vreg-id (car ws))))
                  (us (%mir-collect-vreg-ids rs))
                  (reads-phys? (%mir-any-phys-reg? rs))
                  (write-only? (not (%mir-opnd-memq-id? d rs))))
             (list d us write-only? (not reads-phys?) #f (not d))))
          ;; Fail-Closed conservative fallback (stores, calls, atomics, barriers, unknown)
          (else
           (let ((us-box (cons '() '())))
             (letrec ((scan (lambda (t)
                              (cond
                                ((%mir-vreg-id t)
                                 => (lambda (v)
                                      (if (not (memq v (car us-box)))
                                          (set-car! us-box (cons v (car us-box))))))
                                ((pair? t)
                                 (if (not (memq (car t) '(%label %global-addr %c-tls-addr %code-ref %blockaddr %str-ref)))
                                     (begin
                                       (scan (car t))
                                       (scan (cdr t)))))))))
               (scan (cdr inst))
               (list #f (reverse (car us-box)) #f #f #f #t))))))))

(define (%mir-block-param-ids b)
  (let loop ((ps (caddr b)) (acc '()))
    (if (null? ps) (reverse acc)
        (let ((v (%mir-vreg-id (car ps))))
          (loop (cdr ps) (if v (cons v acc) acc))))))

(define (%mir-rewrite-term-edge term from-old-lbl new-lbl)
  ;; Rewrites terminator target edge matching from-old-lbl -> new-lbl (preserving args).
  (if (not (pair? term))
      term
      (case (car term)
        ((%jump %direct-jump)
         (if (eq? (cadr term) from-old-lbl)
             (cons (car term) (cons new-lbl (cddr term)))
             term))
        ((%jump-if)
         (let ((t-lbl (caddr term))
               (e-lbl (if (= (length term) 4) (cadddr term) (list-ref term 4))))
           (if (= (length term) 4)
               (list '%jump-if (cadr term)
                     (if (eq? t-lbl from-old-lbl) new-lbl t-lbl)
                     (if (eq? e-lbl from-old-lbl) new-lbl e-lbl))
               (list '%jump-if (cadr term)
                     (if (eq? t-lbl from-old-lbl) new-lbl t-lbl) (list-ref term 3)
                     (if (eq? e-lbl from-old-lbl) new-lbl e-lbl) (list-ref term 5)))))
        ((%jump-if-false %jump-cond)
         (if (eq? (caddr term) from-old-lbl)
             (cons (car term) (cons (cadr term) (cons new-lbl (cdddr term))))
             term))
        ((%jump-if-zero)
         (if (eq? (cadr term) from-old-lbl)
             (cons '%jump-if-zero (cons new-lbl (cddr term)))
             term))
        ((%switch)
         (let* ((def-lbl (caddr term))
                (new-def (if (eq? def-lbl from-old-lbl) new-lbl def-lbl))
                (has-dargs? (= (length term) 5))
                (raw-cases (if has-dargs? (list-ref term 4) (list-ref term 3)))
                (new-cases
                 (map (lambda (c)
                        (cond
                          ((not (pair? c)) c)
                          ((pair? (cdr c))
                           (if (eq? (cadr c) from-old-lbl)
                               (cons (car c) (cons new-lbl (cddr c)))
                               c))
                          (else
                           (if (eq? (cdr c) from-old-lbl)
                               (cons (car c) new-lbl)
                               c))))
                      raw-cases)))
           (if has-dargs?
               (list '%switch (cadr term) new-def (list-ref term 3) new-cases)
               (list '%switch (cadr term) new-def new-cases))))
        (else term))))

(define (%mir-term-args-to-target term target)
  (if (not (pair? term))
      '()
      (case (car term)
        ((%jump %direct-jump)
         (if (and (eq? (cadr term) target) (pair? (cddr term))) (caddr term) '()))
        ((%jump-if)
         (cond
           ((= (length term) 4) '())
           ((eq? (caddr term) target) (list-ref term 3))
           ((eq? (list-ref term 4) target) (list-ref term 5))
           (else '())))
        ((%jump-if-false)
         (if (and (eq? (caddr term) target) (pair? (cdddr term))) (cadddr term) '()))
        ((%switch)
         (let* ((has-dargs? (= (length term) 5))
                (def-lbl (caddr term)))
           (if (eq? def-lbl target)
               (if has-dargs? (list-ref term 3) '())
               (let loop ((cs (if has-dargs? (list-ref term 4) (list-ref term 3))))
                 (if (null? cs)
                     '()
                     (let ((c (car cs)))
                       (if (and (pair? c) (pair? (cdr c)) (eq? (cadr c) target) (pair? (cddr c)))
                           (caddr c)
                           (loop (cdr cs)))))))))
        (else '()))))

(define (%mir-extract-term-edges term next-lbl)
  ;; Returns list of (target-lbl . args-list)
  (if (not (pair? term))
      (if next-lbl (list (cons next-lbl '())) '())
      (case (car term)
        ((%jump %direct-jump)
         (list (cons (cadr term) (if (pair? (cddr term)) (caddr term) '()))))
        ((%jump-if)
         (if (= (length term) 4)
             (list (cons (caddr term) '()) (cons (cadddr term) '()))
             (list (cons (caddr term) (list-ref term 3))
                   (cons (list-ref term 4) (list-ref term 5)))))
        ((%jump-if-false)
         (let ((e (cons (caddr term) (if (pair? (cdddr term)) (cadddr term) '()))))
           (if next-lbl (list (cons next-lbl '()) e) (list e))))
        ((%jump-cond)
         (let ((e (cons (caddr term) '())))
           (if next-lbl (list (cons next-lbl '()) e) (list e))))
        ((%jump-if-zero)
         (let ((e (cons (cadr term) '())))
           (if next-lbl (list (cons next-lbl '()) e) (list e))))
        ((%switch)
         (let* ((has-dargs? (= (length term) 5))
                (d-edge (cons (caddr term) (if has-dargs? (list-ref term 3) '())))
                (cs (if has-dargs? (list-ref term 4) (list-ref term 3))))
           (cons d-edge
                 (map (lambda (c)
                        (cons (if (pair? (cdr c)) (cadr c) (cdr c))
                              (if (and (pair? (cdr c)) (pair? (cddr c))) (caddr c) '())))
                      cs))))
        ((%return %ret %raise %tail-call-closure) '())
        (else (if next-lbl (list (cons next-lbl '())) '())))))

;;; -----------------------------------------------------------------------
;;; Declarative MIR SSA Algebraic & Move Rules via fuse-cfg-rules (#1396)
;;; Registered in *nanopass-lir-rules* with Axiom W-bit equivalence specs.
;;; -----------------------------------------------------------------------
(define *sym-save-132c* (car *symbol-counter*))

(define-lir-picopass rule-mir-ssa-self-mov-elim
  :target 'mir-ssa :reads '(%mov) :writes '()
  :axiom-spec '(rule-mir-ssa-self-mov-elim lir 1 () ((mov r0 r0)) ((nop)))
  (InstWindow
    (((%mov ,dst ,src) . ,rest)
     (guard (equal? dst src))
     rest)))

(define-lir-picopass rule-mir-ssa-add-zero-elim
  :target 'mir-ssa :reads '(%add) :writes '(%mov)
  :axiom-spec '(rule-mir-ssa-add-zero-elim lir 1 () ((add r0 r0 0)) ((mov r0 r0)))
  (InstWindow
    (((%add ,dst ,src 0) . ,rest)
     (if (equal? dst src) rest (cons (list '%mov dst src) rest)))))

(define-lir-picopass rule-mir-ssa-sub-zero-elim
  :target 'mir-ssa :reads '(%sub) :writes '(%mov)
  :axiom-spec '(rule-mir-ssa-sub-zero-elim lir 1 () ((sub r0 r0 0)) ((mov r0 r0)))
  (InstWindow
    (((%sub ,dst ,src 0) . ,rest)
     (if (equal? dst src) rest (cons (list '%mov dst src) rest)))))

(define-lir-picopass rule-mir-ssa-mul-one-elim
  :target 'mir-ssa :reads '(%mul) :writes '(%mov)
  :axiom-spec '(rule-mir-ssa-mul-one-elim lir 1 () ((mul r0 r0 1)) ((mov r0 r0)))
  (InstWindow
    (((%mul ,dst ,src 1) . ,rest)
     (if (equal? dst src) rest (cons (list '%mov dst src) rest)))))

(define-lir-picopass rule-mir-ssa-xor-zero-elim
  :target 'mir-ssa :reads '(%bit-xor) :writes '(%mov)
  :axiom-spec '(rule-mir-ssa-xor-zero-elim lir 1 () ((xor r0 r0 0)) ((mov r0 r0)))
  (InstWindow
    (((%bit-xor ,dst ,src 0) . ,rest)
     (if (equal? dst src) rest (cons (list '%mov dst src) rest)))))

(define-lir-picopass rule-mir-ssa-or-zero-elim
  :target 'mir-ssa :reads '(%bit-or) :writes '(%mov)
  :axiom-spec '(rule-mir-ssa-or-zero-elim lir 1 () ((or r0 r0 0)) ((mov r0 r0)))
  (InstWindow
    (((%bit-or ,dst ,src 0) . ,rest)
     (if (equal? dst src) rest (cons (list '%mov dst src) rest)))))

(define-pass mir-ssa-declarative-peephole : L_mir_ssa (ir) -> L_mir_ssa ()
  (fuse-cfg-rules
    rule-mir-ssa-self-mov-elim
    rule-mir-ssa-add-zero-elim
    rule-mir-ssa-sub-zero-elim
    rule-mir-ssa-mul-one-elim
    rule-mir-ssa-xor-zero-elim
    rule-mir-ssa-or-zero-elim))

(set-car! *symbol-counter* *sym-save-132c*)

