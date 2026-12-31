;;; =======================================================================
;;; Pass 132c3: MIR SSA Preheader & Loop-Invariant Code Motion (LICM)
;;; Extracted from 132c_mir_ssa_opts.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Preheader Creation & Loop-Invariant Code Motion (LICM - Issue #976)
;;; -----------------------------------------------------------------------

(define (%mir-strip-edge-args-to-target term target)
  (if (not (pair? term))
      term
      (case (car term)
        ((%jump)
         (if (and (eq? (cadr term) target) (pair? (cddr term)))
             (list '%jump target '())
             term))
        ((%jump-if)
         (if (and (> (length term) 4) (or (eq? (caddr term) target) (eq? (list-ref term 4) target)))
             (list '%jump-if (cadr term)
                   (caddr term) (if (eq? (caddr term) target) '() (list-ref term 3))
                   (list-ref term 4) (if (eq? (list-ref term 4) target) '() (list-ref term 5)))
             term))
        ((%jump-if-false)
         (if (and (eq? (caddr term) target) (pair? (cdddr term)))
             (list '%jump-if-false (cadr term) target '())
             term))
        (else term))))

(define (braun-ensure-loop-preheader blocks loop-desc)
  ;; Ensures loop-desc has a dedicated preheader block in `blocks`.
  ;; Returns (preheader-lbl . new-blocks).
  (let* ((hdr (cdr (assq 'header loop-desc)))
         (existing-ph (cdr (assq 'preheader loop-desc)))
         (outside-preds (cdr (assq 'outside-preds loop-desc))))
    (cond
      ((or existing-ph (null? outside-preds))
       (cons existing-ph blocks))
      (else
       (let* ((ph-lbl (unique-label-sym (string-append ".L_pre_" (symbol->string hdr) "_")))
              (hdr-blk (let loop ((bs blocks)) (if (eq? (cadar bs) hdr) (car bs) (loop (cdr bs)))))
              (hdr-params (caddr hdr-blk))
              (multi-out? (pair? (cdr outside-preds))))
         (if (not multi-out?)
             ;; Single outside pred (e.g. conditional branch into header): forward its args through preheader
             (let* ((op-lbl (car outside-preds))
                    (op-blk (let loop ((bs blocks)) (if (eq? (cadar bs) op-lbl) (car bs) (loop (cdr bs)))))
                    (op-last (%mir-block-last-inst (cdddr op-blk)))
                    (out-args (%mir-term-args-to-target op-last hdr))
                    (ph-block (list '%block ph-lbl '()
                                    (if (and (null? hdr-params) (null? out-args))
                                        (list '%jump hdr '())
                                        (list '%jump hdr out-args))))
                    (rewritten
                     (let rloop ((bs blocks) (acc '()))
                       (if (null? bs)
                           (reverse acc)
                           (let ((b (car bs)))
                             (cond
                               ((eq? (cadr b) hdr)
                                (rloop (cdr bs) (cons b (cons ph-block acc))))
                               ((eq? (cadr b) op-lbl)
                                (let* ((insts (cdddr b))
                                       (last-i (%mir-block-last-inst insts)))
                                  (if (and (pair? last-i) (%mir-term-opcode? (car last-i)))
                                      (let* ((rew1 (%mir-strip-edge-args-to-target last-i hdr))
                                             (rew2 (%mir-rewrite-term-edge rew1 hdr ph-lbl))
                                             (new-insts (append (%mir-block-drop-last insts) (list rew2))))
                                        (rloop (cdr bs) (cons (cons '%block (cons (cadr b) (cons (caddr b) new-insts))) acc)))
                                      ;; Implicit fallthrough to header -> append %jump ph-lbl?
                                      ;; Note: since ph-block is placed RIGHT BEFORE hdr, fallthrough automatically lands in ph-block!
                                      (rloop (cdr bs) (cons b acc)))))
                               (else
                                (rloop (cdr bs) (cons b acc)))))))))
               (cons ph-lbl rewritten))
             ;; Multiple outside preds: create fresh preheader params forwarding to header, keeping outside edges routed to ph-lbl
             (let* ((ph-params (map (lambda (p) (if (%mir-vreg-id p) (%mir-vreg-with-sym p (unique-label-sym "ph_")) p)) hdr-params))
                    (ph-args (map (lambda (p) (if (%mir-vreg-id p) (%mir-vreg-as-opnd p) p)) ph-params))
                    (ph-block (list '%block ph-lbl ph-params
                                    (if (null? hdr-params)
                                        (list '%jump hdr '())
                                        (list '%jump hdr ph-args))))
                    (rewritten
                     (let rloop ((bs blocks) (acc '()))
                       (if (null? bs)
                           (reverse acc)
                           (let ((b (car bs)))
                             (cond
                               ((eq? (cadr b) hdr)
                                (rloop (cdr bs) (cons b (cons ph-block acc))))
                               ((memq (cadr b) outside-preds)
                                (let* ((insts (cdddr b))
                                       (last-i (%mir-block-last-inst insts)))
                                  (if (and (pair? last-i) (%mir-term-opcode? (car last-i)))
                                      (let* ((rew (%mir-rewrite-term-edge last-i hdr ph-lbl))
                                             (new-insts (append (%mir-block-drop-last insts) (list rew))))
                                        (rloop (cdr bs) (cons (cons '%block (cons (cadr b) (cons (caddr b) new-insts))) acc)))
                                      ;; Implicit fallthrough into ph-block inserted immediately before hdr
                                      (rloop (cdr bs) (cons b acc)))))
                               (else
                                (rloop (cdr bs) (cons b acc)))))))))
               (cons ph-lbl rewritten))))))))

(define (%mir-licm-append-to-block blocks lbl hoisted-insts)
  (if (null? hoisted-insts)
      blocks
      (map (lambda (b)
             (if (not (eq? (cadr b) lbl))
                 b
                 (let* ((insts (cdddr b))
                        (last-i (%mir-block-last-inst insts)))
                   (if (and (pair? last-i) (%mir-term-opcode? (car last-i)))
                       (cons '%block (cons (cadr b) (cons (caddr b)
                                                          (append (%mir-block-drop-last insts)
                                                                  (append hoisted-insts (list last-i))))))
                       (cons '%block (cons (cadr b) (cons (caddr b)
                                                          (append insts hoisted-insts))))))))
           blocks)))

(define (%mir-licm-base-sym x)
  (let ((v (%mir-vreg-id x)))
    (if v
        v
        (if (symbol? x) x #f))))

(define (%mir-licm-store-base-sym inst)
  (and (pair? inst)
       (cond
         ((and (memq (car inst) '(%store %store-byte)) (>= (length inst) 4))
          (%mir-licm-base-sym (cadr inst)))
         ((and (eq? (car inst) '%store-typed) (>= (length inst) 5))
          (%mir-licm-base-sym (caddr inst)))
         (else #f))))

(define (%mir-licm-load-base-sym inst)
  (and (pair? inst)
       (cond
         ((and (eq? (car inst) '%load) (>= (length inst) 4))
          (%mir-licm-base-sym (caddr inst)))
         ((and (eq? (car inst) '%load-typed) (>= (length inst) 5))
          (%mir-licm-base-sym (cadddr inst)))
         (else #f))))

(define (%mir-licm-load-disjoint-from-stores? inst store-bases disjoint-pairs)
  (let ((lb (%mir-licm-load-base-sym inst)))
    (and lb
         (pair? store-bases)
         (pair? disjoint-pairs)
         (let loop ((sbs store-bases))
           (or (null? sbs)
               (and (pco-bases-non-overlapping? lb (car sbs) disjoint-pairs)
                    (loop (cdr sbs))))))))

(define (%mir-blocks->flat-insts blocks)
  (let loop ((bs blocks) (acc '()))
    (if (null? bs)
        (reverse acc)
        (let ((b (car bs)))
          (if (and (pair? b) (eq? (car b) '%block) (pair? (cdr b)) (pair? (cddr b)))
              (let ((hdr (list '%label (cadr b))))
                (loop (cdr bs)
                      (let iloop ((is (cdddr b)) (cur (cons hdr acc)))
                        (if (null? is)
                            cur
                            (iloop (cdr is) (cons (car is) cur))))))
              (loop (cdr bs) acc))))))

(define (%mir-transform-fn-blocks-with-name ir blocks-fn)
  (letrec ((tx-fn
            (lambda (form)
              (if (not (pair? form))
                  form
                  (case (car form)
                    ((%lir-function)
                     (let* ((fname (if (pair? (cdr form)) (cadr form) #f))
                            (new-rest
                             (%mir-map-keep-eq
                              (lambda (sub)
                                (if (and (pair? sub) (eq? (car sub) 'body) (%mir-block-list? (cdr sub)))
                                    (let* ((ob (cdr sub))
                                           (nb (blocks-fn fname ob)))
                                      (if (eq? nb ob) sub (cons 'body nb)))
                                    sub))
                              (cddr form))))
                       (if (eq? new-rest (cddr form))
                           form
                           (cons '%lir-function (cons fname new-rest)))))
                    ((%lir-main)
                     (let ((new-rest
                            (%mir-map-keep-eq
                             (lambda (sub)
                               (if (and (pair? sub) (eq? (car sub) 'body) (%mir-block-list? (cdr sub)))
                                   (let* ((ob (cdr sub))
                                          (nb (blocks-fn #f ob)))
                                     (if (eq? nb ob) sub (cons 'body nb)))
                                   sub))
                             (cdr form))))
                       (if (eq? new-rest (cdr form))
                           form
                           (cons '%lir-main new-rest))))
                    ((%lir-functions)
                     (let ((nfs (%mir-map-keep-eq tx-fn (cdr form))))
                       (if (eq? nfs (cdr form)) form (cons '%lir-functions nfs))))
                    (else form))))))
    (cond
      ((null? ir) '())
      ((%mir-block-list? ir) (blocks-fn #f ir))
      ((and (pair? ir) (eq? (car ir) '%lir-program))
       (let ((nc (%mir-map-keep-eq tx-fn (cdr ir))))
         (if (eq? nc (cdr ir)) ir (cons '%lir-program nc))))
      ((and (pair? ir) (memq (car ir) '(%lir-function %lir-main)))
       (tx-fn ir))
      (else ir))))

(define (%mir-ir-has-pco-hooks? fn-name blocks)
  (or (pco-form-has-any-marker? blocks)
      (and (symbol? fn-name)
           (or (and (axiom-lookup-lir-contract fn-name) #t)
               (proof-fn-terminating-sealed? fn-name)
               (proof-fn-has-disjoint-bases? fn-name)))))

(define (%mir-licm-hoist-loop-with-disjoint blocks loop-desc disjoint-pairs)
  (let* ((hdr (cdr (assq 'header loop-desc)))
         (body (cdr (assq 'body loop-desc)))
         (reducible? (cdr (assq 'reducible? loop-desc)))
         (outside-preds (cdr (assq 'outside-preds loop-desc))))
    (if (or (not reducible?) (null? outside-preds))
        blocks
        (let* ((ph-res (braun-ensure-loop-preheader blocks loop-desc))
               (ph-lbl (car ph-res))
               (blks1 (cdr ph-res)))
          (if (not ph-lbl)
              blocks
              ;; Collect def-counts and mod-ref info inside `body`
              (let* ((def-counts-box (cons '() '()))
                     (use-before-def-box (cons '() '()))
                     (seen-def-box (cons '() '()))
                     (has-mem-writes-box (cons #f '()))
                     (has-opaque-writes-box (cons #f '()))
                     (store-bases-box (cons '() '())))
                (for-each
                 (lambda (lbl)
                   (let* ((b (assq lbl (map (lambda (x) (cons (cadr x) x)) blks1)))
                          (bnode (cdr b)))
                     (for-each
                      (lambda (pid)
                        (let ((e (assq pid (car def-counts-box))))
                          (if e (set-cdr! e (+ (cdr e) 1))
                              (set-car! def-counts-box (cons (cons pid 1) (car def-counts-box)))))
                        (if (not (memq pid (car seen-def-box)))
                            (set-car! seen-def-box (cons pid (car seen-def-box)))))
                      (%mir-block-param-ids bnode))
                     (for-each
                      (lambda (inst)
                        (let* ((rw (%mir-inst-def-and-uses inst))
                               (d (list-ref rw 0))
                               (us (list-ref rw 1))
                               (wo? (list-ref rw 2)))
                          (if (and (pair? inst)
                                   (memq (car inst)
                                         '(%store %store-byte %store-typed %vstore-128 %global-set!
                                           %f80-from-f64 %f80-from-f32 %f80-from-i64 %f80-from-u64
                                           %f80-add %f80-sub %f80-mul %f80-div %f80-neg %f80-ret-store
                                           %direct-call %c-call %call-foreign %call-indirect %call-closure
                                           %syscall %atomic-cas! %inline-asm %alloc %managed-alloc
                                           %c-atomic-load %c-atomic-store %c-atomic-xchg
                                           %c-atomic-cmpxchg %c-atomic-fetch-op %c-alloca %c-sp-adjust
                                           %alloc-stack %managed-alloc-stack %store-values-buf
                                           %dispatch-consumer %push %pop)))
                              (begin
                                (set-car! has-mem-writes-box #t)
                                (if (memq (car inst) '(%store %store-byte %store-typed))
                                    (let ((sb (%mir-licm-store-base-sym inst)))
                                      (if sb
                                          (if (not (memq sb (car store-bases-box)))
                                              (set-car! store-bases-box (cons sb (car store-bases-box))))
                                          (set-car! has-opaque-writes-box #t)))
                                    (set-car! has-opaque-writes-box #t))))
                          (for-each
                           (lambda (u)
                             (if (and (not (memq u (car seen-def-box)))
                                      (not (memq u (car use-before-def-box))))
                                 (set-car! use-before-def-box (cons u (car use-before-def-box)))))
                           us)
                          (if d
                              (begin
                                (let ((e (assq d (car def-counts-box))))
                                  (if e (set-cdr! e (+ (cdr e) 1))
                                      (set-car! def-counts-box (cons (cons d 1) (car def-counts-box)))))
                                (if (not (memq d (car seen-def-box)))
                                    (set-car! seen-def-box (cons d (car seen-def-box))))))))
                      (cdddr bnode))))
                 body)
                ;; Iterate fixed-point picking invariant hoistable instructions in `body`
                (let* ((def-counts (car def-counts-box))
                       (use-before-def (car use-before-def-box))
                       (has-writes? (car has-mem-writes-box))
                       (has-opaque-writes? (car has-opaque-writes-box))
                       (store-bases (car store-bases-box))
                       ;; Track variables originally defined in the loop that remain unhoisted
                       (remaining-defs-box
                        (cons (map (lambda (e) (car e)) def-counts) '()))
                       (hoisted-insts-box (cons '() '()))
                       (removed-tags-box (cons '() '())))
                  (let fix ()
                    (let ((any-new-box (cons #f '())))
                      (for-each
                       (lambda (lbl)
                         (let* ((bnode (let loop ((bs blks1)) (if (eq? (cadar bs) lbl) (car bs) (loop (cdr bs))))))
                           (let iloop ((is (cdddr bnode)) (idx 0))
                             (if (pair? is)
                                 (let* ((inst (car is))
                                        (tag (cons lbl idx)))
                                   (if (not (member tag (car removed-tags-box)))
                                       (let* ((rw (%mir-inst-def-and-uses inst))
                                              (d (list-ref rw 0))
                                              (us (list-ref rw 1))
                                              (wo? (list-ref rw 2))
                                              (pure? (list-ref rw 3))
                                              (is-ld? (list-ref rw 4))
                                              (side? (list-ref rw 5))
                                              (dc (if d (let ((e (assq d def-counts))) (if e (cdr e) 0)) 0))
                                              (pco-disjoint-ld?
                                               (and is-ld?
                                                    has-writes?
                                                    (not has-opaque-writes?)
                                                    (eq? lbl hdr)
                                                    (%mir-licm-load-disjoint-from-stores? inst store-bases disjoint-pairs))))
                                         (if (and d
                                                  (= dc 1)
                                                  wo?
                                                  (not side?)
                                                  (not (memq d use-before-def))
                                                  (or pure?
                                                      ;; Guarantee-to-execute load in header with zero loop stores/calls (THREAT-976-1 & -2)
                                                      (and is-ld? (not has-writes?) (eq? lbl hdr))
                                                      ;; Phase V4 PCO: borrow/seal-proven non-overlapping? load hoist past disjoint stores
                                                      pco-disjoint-ld?)
                                                  (let uchk ((xs us))
                                                    (or (null? xs)
                                                        (and (not (memq (car xs) (car remaining-defs-box)))
                                                             (uchk (cdr xs))))))
                                             (begin
                                               (if pco-disjoint-ld?
                                                   (proof-stat-inc! 7))
                                               (set-car! removed-tags-box (cons tag (car removed-tags-box)))
                                               (set-car! hoisted-insts-box (cons inst (car hoisted-insts-box)))
                                               (set-car! remaining-defs-box
                                                         (filter (lambda (x) (not (eq? x d))) (car remaining-defs-box)))
                                               (set-car! any-new-box #t)))))
                                   (iloop (cdr is) (+ idx 1)))))))
                       body)
                      (if (car any-new-box) (fix))))
                  (let ((hoisted (reverse (car hoisted-insts-box)))
                        (rem-tags (car removed-tags-box)))
                    (if (null? hoisted)
                        blocks
                        (let* ((stripped
                                (map (lambda (b)
                                       (if (not (memq (cadr b) body))
                                           b
                                           (let* ((lbl (cadr b))
                                                  (new-insts
                                                   (let flt ((xs (cdddr b)) (idx 0) (acc '()))
                                                     (if (null? xs)
                                                         (reverse acc)
                                                         (flt (cdr xs) (+ idx 1)
                                                              (if (member (cons lbl idx) rem-tags)
                                                                  acc
                                                                  (cons (car xs) acc)))))))
                                             (cons '%block (cons lbl (cons (caddr b) new-insts))))))
                                     blks1)))
                          (%mir-licm-append-to-block stripped ph-lbl hoisted)))))))))))

(define (%mir-licm-hoist-loop blocks loop-desc)
  (%mir-licm-hoist-loop-with-disjoint blocks loop-desc '()))

(define (braun-ssa-licm-blocks-for-fn fn-name blocks)
  (if (not (%mir-block-list? blocks))
      blocks
      (let* ((has-pco? (%mir-ir-has-pco-hooks? fn-name blocks))
             (flat (if has-pco? (%mir-blocks->flat-insts blocks) '()))
             (disjoint-pairs (if has-pco? (pco-fn-disjoint-base-pairs fn-name flat) '()))
             (work-blocks (if (and has-pco? (pco-form-has-any-marker? blocks))
                              (pco-unwrap-verified-seals blocks)
                              blocks)))
        (let loop ((cur work-blocks) (iter 0))
          (if (>= iter 8)
              cur
              (let ((loops (braun-detect-natural-loops cur)))
                (if (null? loops)
                    cur
                    (let apply-ls ((ls loops) (b cur) (changed? #f))
                      (if (null? ls)
                          cur
                          (let ((nxt (%mir-licm-hoist-loop-with-disjoint b (car ls) disjoint-pairs)))
                            (if (not (eq? nxt b))
                                ;; Recompute loop tree after structural preheader insertion / hoisting
                                (loop nxt (+ iter 1))
                                (apply-ls (cdr ls) b changed?))))))))))))

(define (braun-ssa-licm-blocks blocks)
  (braun-ssa-licm-blocks-for-fn #f blocks))

(define (mir-ssa-licm-optimize ir)
  (let ((chk (pco-validate-ir-seals ir)))
    (if (not (car chk))
        ir
        (%mir-transform-fn-blocks-with-name ir braun-ssa-licm-blocks-for-fn))))

(define (braun-ssa-licm ir)
  (mir-ssa-licm-optimize ir))

