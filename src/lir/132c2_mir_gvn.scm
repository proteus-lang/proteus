;;; =======================================================================
;;; Pass 132c2: MIR SSA Dominator-Scoped Global Value Numbering (GVN)
;;; Extracted from 132c_mir_ssa_opts.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Dominator-Scoped SSA Global Value Numbering (GVN - Issue #973)
;;; -----------------------------------------------------------------------

(define (%mir-opnd-key-str x)
  (cond
    ((symbol? x) (symbol->string x))
    ((number? x) (number->string x))
    ((pair? x) (string-append "(" (%mir-opnd-key-str (car x)) " " (%mir-opnd-key-str (cdr x)) ")"))
    ((null? x) "()")
    (else "?")))

(define (%mir-gvn-norm-commutative op a1 a2)
  (if (and (memq op '(%add %raw-add %imul %raw-mul %bit-and %bit-or %bit-xor))
           (string>? (%mir-opnd-key-str a1) (%mir-opnd-key-str a2)))
      (cons a2 a1)
      (cons a1 a2)))

(define (%mir-gvn-resolve-leader opnd leaders)
  (let ((v (%mir-vreg-id opnd)))
    (if v
        (let ((hit (assq v leaders)))
          (if hit (cdr hit) opnd))
        opnd)))

(define (%mir-gvn-count-defs blocks)
  (let ((counts-box (cons '() '())))
    (define (bump! v)
      (if v
          (let ((e (assq v (car counts-box))))
            (if e (set-cdr! e (+ (cdr e) 1))
                (set-car! counts-box (cons (cons v 1) (car counts-box)))))))
    (for-each
     (lambda (b)
       (for-each bump! (%mir-block-param-ids b))
       (for-each (lambda (inst) (bump! (car (%mir-inst-def-and-uses inst))))
                 (cdddr b)))
     blocks)
    (car counts-box)))

(define (%mir-gvn-is-single-def? v def-counts)
  (let ((e (and v (assq v def-counts))))
    (and e (= (cdr e) 1))))

(define (braun-ssa-gvn-blocks blocks)
  (if (or (not (%mir-block-list? blocks)) (null? blocks))
      blocks
      (let* ((graph (%mir-build-cfg-graph blocks))
             (order (list-ref graph 0))
             (preds (list-ref graph 1))
             (idoms (list-ref graph 3))
             (def-counts (%mir-gvn-count-defs blocks))
             (next-epoch-box (cons 1 '()))
             (fresh-epoch!
              (lambda ()
                (let ((e (car next-epoch-box)))
                  (set-car! next-epoch-box (+ e 1))
                  e)))
             ;; Build dominator tree children list: ((parent child1 child2 ...) ...)
             (dom-children
              (let ((tbl (map (lambda (b) (cons b '())) order)))
                (for-each
                 (lambda (e)
                   (let ((child (car e)) (parent (cdr e)))
                     (if (and parent (not (eq? child parent)))
                         (let ((pe (assq parent tbl)))
                           (if pe (set-cdr! pe (append (cdr pe) (list child))))))))
                 idoms)
                tbl))
             (out-blocks-box (cons '() '()))
             (changed-box (cons #f '())))
        ;; Dominator-tree DFS preserving lexically scoped expr-table and leader-map.
        ;; Merge blocks (preds > 1) and loop headers advance the memory epoch so
        ;; loads before a mutating sibling branch cannot alias stale heap pointers.
        (let dfs ((lbl (car order)) (expr-tbl '()) (leaders '()) (epoch 0))
          (let* ((bnode (let loop ((bs blocks)) (if (eq? (cadar bs) lbl) (car bs) (loop (cdr bs)))))
                 (ps (let ((pe (assq lbl preds))) (if pe (cdr pe) '())))
                 (entry-ep (if (or (> (length ps) 1)
                                   (and (eq? lbl (car order)) (pair? ps)))
                               (fresh-epoch!)
                               epoch))
                 (new-insts-box (cons '() '())))
            (let iloop ((is (cdddr bnode)) (et expr-tbl) (ld leaders) (ep entry-ep) (acc '()))
              (if (null? is)
                  (begin
                    (set-car! out-blocks-box
                              (cons (cons lbl (cons '%block (cons lbl (cons (caddr bnode) (reverse acc)))))
                                    (car out-blocks-box)))
                    (let ((ce (assq lbl dom-children)))
                      (if ce
                          (for-each (lambda (child) (dfs child et ld ep)) (cdr ce)))))
                  (let* ((inst (car is))
                         (op (and (pair? inst) (car inst)))
                         (len (if (pair? inst) (length inst) 0)))
                    (cond
                      ;; Memory barriers, calls, stores advance memory epoch
                      ((and (pair? inst)
                            (memq op '(%store %store-byte %store-typed %vstore-128 %global-set!
                                       %f80-from-f64 %f80-from-f32 %f80-from-i64 %f80-from-u64
                                       %f80-add %f80-sub %f80-mul %f80-div %f80-neg %f80-ret-store
                                       %direct-call %c-call %call-foreign %call-indirect %call-closure
                                       %syscall %atomic-cas! %inline-asm %alloc %managed-alloc
                                       %c-atomic-load %c-atomic-store %c-atomic-xchg
                                       %c-atomic-cmpxchg %c-atomic-fetch-op %c-alloca %c-sp-adjust
                                       %store-values-buf %dispatch-consumer)))
                       (iloop (cdr is) et ld (fresh-epoch!) (cons inst acc)))
                      ;; Copy propagation (%mov dst src) for single-def dst -> leader
                      ((and (eq? op '%mov) (= len 3)
                            (%mir-vreg-id (list-ref inst 1))
                            (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
                       (let* ((dv (%mir-vreg-id (list-ref inst 1)))
                              (src (list-ref inst 2))
                              (sv (%mir-vreg-id src))
                              (canon-src (if (and sv (assq sv ld)) (cdr (assq sv ld)) src))
                              (new-inst (if (equal? canon-src src) inst (list '%mov (list-ref inst 1) canon-src)))
                              (can-alias-src? (or (and (%mir-vreg-id canon-src) (%mir-gvn-is-single-def? (%mir-vreg-id canon-src) def-counts))
                                                  (integer? canon-src))))
                         (if (not (equal? new-inst inst)) (set-car! changed-box #t))
                         (iloop (cdr is) et
                                (if (and can-alias-src? (%mir-vreg-id canon-src))
                                    (cons (cons dv canon-src) ld)
                                    ld)
                                ep
                                (cons new-inst acc))))
                      ;; Pure 2-operand unary/cast/global-addr with single-def vreg destination
                      ((and (memq op '(%trunc %zext %sext %fneg %fpext %fptrunc %sitofp %uitofp %fptosi %fptoui %global-addr %c-tls-addr %code-ref %blockaddr %str-ref))
                            (let ((rw (%mir-inst-def-and-uses inst)))
                              (and (car rw) (list-ref rw 3) (%mir-gvn-is-single-def? (car rw) def-counts))))
                       (let* ((dv (car (%mir-inst-def-and-uses inst)))
                              (dst-opnd (if (memq op '(%trunc %zext %sext %fneg %fpext %fptrunc)) (list-ref inst 2) (list-ref inst 1)))
                              (key (cond
                                     ((memq op '(%global-addr %c-tls-addr %code-ref %blockaddr %str-ref))
                                      (list op (list-ref inst 2)))
                                     ((memq op '(%trunc %zext %sext %fneg %fpext %fptrunc))
                                      (list op (list-ref inst 1) (%mir-gvn-resolve-leader (list-ref inst 3) ld)))
                                     (else
                                      (list op (%mir-gvn-resolve-leader (list-ref inst 2) ld)))))
                              (hit (assoc key et)))
                         (if hit
                             (begin
                               (set-car! changed-box #t)
                               (iloop (cdr is) et (cons (cons dv (cdr hit)) ld) ep
                                      (cons (list '%mov dst-opnd (cdr hit)) acc)))
                             (iloop (cdr is) (cons (cons key dst-opnd) et) ld ep (cons inst acc)))))
                      ;; Pure same-epoch memory load (%load / %load-byte-zx / %load-typed) (THREAT-973-2)
                      ((and (memq op '(%load %load-byte-zx %load-typed))
                            (let ((rw (%mir-inst-def-and-uses inst)))
                              (and (car rw) (%mir-gvn-is-single-def? (car rw) def-counts))))
                       (let* ((rw (%mir-inst-def-and-uses inst))
                              (dv (car rw))
                              (dst-opnd (if (eq? op '%load-typed) (list-ref inst 2) (list-ref inst 1)))
                              (base (if (eq? op '%load-typed) (list-ref inst 3) (list-ref inst 2)))
                              (off  (if (eq? op '%load-typed) (list-ref inst 4) (list-ref inst 3)))
                              (cbase (%mir-gvn-resolve-leader base ld))
                              (key (list op (if (eq? op '%load-typed) (list-ref inst 1) 'i64) cbase off ep))
                              (hit (and (not (eq? cbase '%sp)) (assoc key et))))
                         (if hit
                             (begin
                               (set-car! changed-box #t)
                               (iloop (cdr is) et (cons (cons dv (cdr hit)) ld) ep
                                      (cons (list '%mov dst-opnd (cdr hit)) acc)))
                             (iloop (cdr is)
                                    (if (eq? cbase '%sp) et (cons (cons key dst-opnd) et))
                                    ld ep (cons inst acc)))))
                      ;; Binary 3/4-arg %shr (write-only dst)
                      ((and (eq? op '%shr) (= len 4)
                            (%mir-vreg-id (list-ref inst 1))
                            (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                            (not (%mir-phys-reg-opnd? (list-ref inst 3)))
                            (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
                       (let* ((dst-opnd (list-ref inst 1))
                              (dv (%mir-vreg-id dst-opnd))
                              (a1 (%mir-gvn-resolve-leader (list-ref inst 2) ld))
                              (a2 (%mir-gvn-resolve-leader (list-ref inst 3) ld))
                              (key (list '%shr a1 a2))
                              (hit (assoc key et)))
                         (if hit
                             (begin
                               (set-car! changed-box #t)
                               (iloop (cdr is) et (cons (cons dv (cdr hit)) ld) ep
                                      (cons (list '%mov dst-opnd (cdr hit)) acc)))
                             (iloop (cdr is) (cons (cons key dst-opnd) et) ld ep (cons inst acc)))))
                      ;; 2-address (%mov dst s1) followed immediately by (op dst s2) where def-count(dst) == 2
                      ((and (memq op '(%add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor %shl %sar))
                            (= len 3)
                            (%mir-vreg-id (list-ref inst 1))
                            (let ((e (assq (%mir-vreg-id (list-ref inst 1)) def-counts)))
                              (and e (= (cdr e) 2)))
                            (pair? acc)
                            (pair? (car acc))
                            (eq? (caar acc) '%mov)
                            (= (length (car acc)) 3)
                            (not (%mir-phys-reg-opnd? (caddar acc)))
                            (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                            (eq? (%mir-vreg-id (cadar acc)) (%mir-vreg-id (list-ref inst 1))))
                       (let* ((dst-opnd (list-ref inst 1))
                              (s1 (%mir-gvn-resolve-leader (caddar acc) ld))
                              (s2 (%mir-gvn-resolve-leader (list-ref inst 2) ld))
                              (np (%mir-gvn-norm-commutative op s1 s2))
                              (key (list op (car np) (cdr np)))
                              (hit (assoc key et)))
                         (if hit
                             (begin
                               (set-car! changed-box #t)
                               (iloop (cdr is) et ld ep
                                      (cons (list '%mov dst-opnd (cdr hit)) acc)))
                             (iloop (cdr is) (cons (cons key dst-opnd) et) ld ep (cons inst acc)))))
                      (else
                       (iloop (cdr is) et ld ep (cons inst acc)))))))))
        (if (not (car changed-box))
            blocks
            (map (lambda (b)
                   (let ((hit (assq (cadr b) (car out-blocks-box))))
                     (if hit (cdr hit) b)))
                 blocks)))))

(define (mir-ssa-gvn-optimize ir)
  (%mir-transform-fn-blocks ir braun-ssa-gvn-blocks))

(define (braun-ssa-gvn ir)
  (mir-ssa-gvn-optimize ir))

