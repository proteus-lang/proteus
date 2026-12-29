;;; =======================================================================
;;; Pass 143c2: x86-64 [rsp] Spill Forwarding & CS Pre-Helpers
;;; Extracted from 143c_x86_peephole_reg_mem.scm (Issue #1297 / Phase O1)
;;; =======================================================================

(define (x86-forward-rsp-spills-insts insts)
  (if (or (null? insts) (not (eq? (car *backend-gc-mode*) 'c-tu)))
      insts
      (let ((min-lea-off (x86-rsp-min-lea-off insts)))
        (if (eq? min-lea-off 'unsafe)
            insts
            (let ((lbl-tails (x86-collect-label-tails insts))
                  (pred-info (x86-rsp-collect-label-pred-info insts)))
              (let loop ((xs insts) (sm '()) (sm32 '())
                         (fwd-in-sm '()) (fwd-in-sm32 '()) (fwd-seen '()) (prev-ft? #t)
                         (pending-reloads '()) (blocked-edge-regs '()) (edge-keep-map '())
                         (acc '()) (changed? #f))
                (if (null? xs)
                    (if changed?
                        (x86-rsp-apply-pending-reloads (reverse acc) pending-reloads)
                        insts)
                    (let ((i0 (car xs)) (r0 (cdr xs)))
                      (cond
                        ((and (pair? i0) (memq (car i0) '(%loc %p2align)))
                         (loop r0 sm sm32 fwd-in-sm fwd-in-sm32 fwd-seen prev-ft?
                               pending-reloads blocked-edge-regs edge-keep-map
                               (if changed? (cons i0 acc) acc) changed?))
                        ;; Label join: forward diamond intersection + edge-keep overlay
                        ((and (pair? i0) (eq? (car i0) '%label) (= (length i0) 2))
                         (let* ((lbl (cadr i0))
                                (ent (assq lbl pred-info))
                                (sc-ent (assq lbl fwd-seen))
                                (sc (if sc-ent (cdr sc-ent) 0))
                                (fwd-ok? (and ent
                                              (x86-rsp-lbl-fwd-diamond-ok? lbl pred-info)
                                              (= sc (+ (list-ref (cdr ent) 0) (list-ref (cdr ent) 1)))))
                                (base-pair
                                 (if fwd-ok?
                                     (let* ((p64 (assq lbl fwd-in-sm))
                                            (p32 (assq lbl fwd-in-sm32))
                                            (in64 (if p64 (cdr p64) '()))
                                            (in32 (if p32 (cdr p32) '())))
                                       (if prev-ft?
                                           (cons (x86-slot-map-intersect in64 sm)
                                                 (x86-slot-map-intersect in32 sm32))
                                           (cons in64 in32)))
                                     (cons '() '())))
                                (kept-pair
                                 (let ov ((ek edge-keep-map) (s64 (car base-pair)) (s32 (cdr base-pair)))
                                   (if (null? ek)
                                       (cons s64 s32)
                                       (let ((e (car ek)))
                                         (if (eq? (car e) lbl)
                                             (let ((eoff (cadr e)) (etmp (caddr e)) (e32? (cadddr e)))
                                               (if e32?
                                                   (ov (cdr ek)
                                                       (x86-slot-map-drop-off (x86-slot-map-drop-reg s64 etmp) eoff)
                                                       (x86-slot-map-set (x86-slot-map-drop-reg s32 etmp) eoff etmp))
                                                   (ov (cdr ek)
                                                       (x86-slot-map-set (x86-slot-map-drop-reg s64 etmp) eoff etmp)
                                                       (x86-slot-map-drop-off (x86-slot-map-drop-reg s32 etmp) eoff))))
                                             (ov (cdr ek) s64 s32))))))
                                (rem-ek
                                 (let pr ((ek edge-keep-map) (acc '()))
                                   (if (null? ek)
                                       (reverse acc)
                                       (if (eq? (caar ek) lbl)
                                           (pr (cdr ek) acc)
                                           (pr (cdr ek) (cons (car ek) acc)))))))
                           (loop r0 (car kept-pair) (cdr kept-pair)
                                 fwd-in-sm fwd-in-sm32 fwd-seen #t
                                 pending-reloads blocked-edge-regs rem-ek
                                 (if changed? (cons i0 acc) acc) changed?)))
                        ;; Unconditional jump
                        ((and (pair? i0) (eq? (car i0) 'jmp) (= (length i0) 2))
                         (let ((fw (x86-rsp-record-fwd-edge (cadr i0) sm sm32 fwd-in-sm fwd-in-sm32 fwd-seen pred-info)))
                           (loop r0 '() '()
                                 (car fw) (cadr fw) (caddr fw) #f
                                 pending-reloads blocked-edge-regs edge-keep-map
                                 (if changed? (cons i0 acc) acc) changed?)))
                        ;; Conditional jump
                        ((and (pair? i0) (eq? (car i0) 'jcc) (= (length i0) 3))
                         (let ((fw (x86-rsp-record-fwd-edge (caddr i0) sm sm32 fwd-in-sm fwd-in-sm32 fwd-seen pred-info)))
                           (loop r0 sm sm32
                                 (car fw) (cadr fw) (caddr fw) #t
                                 pending-reloads blocked-edge-regs edge-keep-map
                                 (if changed? (cons i0 acc) acc) changed?)))
                        ;; Store: (mov (%disp off rsp) src) where src is 64-bit GPR != rsp
                        ((and (pair? i0) (eq? (car i0) 'mov) (= (length i0) 3)
                              (x86-rsp-mem-off (cadr i0))
                              (x86-asm-reg64? (caddr i0))
                              (not (eq? (caddr i0) 'rsp)))
                         (let* ((off (x86-rsp-mem-off (cadr i0)))
                                (src (caddr i0))
                                (safe? (or (not min-lea-off) (< off min-lea-off)))
                                (hit (x86-rsp-find-scratch-cache
                                      r0 off src #f (not safe?) lbl-tails pred-info blocked-edge-regs
                                      (x86-rsp-active-regs sm sm32 edge-keep-map))))
                           (if hit
                               (let* ((tmp (car hit))
                                      (merge-lbls (cdr hit))
                                      (cur-acc (if changed? acc (x86-peep-copy-prefix insts xs)))
                                      (new-acc (if (eq? tmp src)
                                                   (cons i0 cur-acc)
                                                   (cons (list 'mov tmp src) (cons i0 cur-acc))))
                                      (new-pend (let ap ((ms merge-lbls) (p pending-reloads))
                                                  (if (null? ms) p
                                                      (ap (cdr ms)
                                                          (cons (cons (car ms) (list 'mov tmp (list '%disp off 'rsp))) p)))))
                                      (new-blk (let ab ((ms merge-lbls) (b blocked-edge-regs))
                                                 (if (null? ms) b
                                                     (ab (cdr ms) (cons (cons (car ms) tmp) b)))))
                                      (new-ek (let ae ((ms merge-lbls) (e edge-keep-map))
                                                (if (null? ms) e
                                                    (ae (cdr ms) (cons (list (car ms) off tmp #f) e))))))
                                 (loop r0
                                       (x86-slot-map-set (x86-slot-map-drop-reg sm tmp) off tmp)
                                       (x86-slot-map-drop-off (x86-slot-map-drop-reg sm32 tmp) off)
                                       fwd-in-sm fwd-in-sm32 fwd-seen #t
                                       new-pend new-blk new-ek
                                       new-acc #t))
                               (let ((nsm (if safe?
                                              (x86-slot-map-set sm off src)
                                              (x86-slot-map-drop-off sm off)))
                                     (nsm32 (x86-slot-map-drop-off sm32 off)))
                                 (loop r0 nsm nsm32
                                       fwd-in-sm fwd-in-sm32 fwd-seen #t
                                       pending-reloads blocked-edge-regs edge-keep-map
                                       (if changed? (cons i0 acc) acc) changed?)))))
                      ;; Load: (mov dst (%disp off rsp)) where dst is 64-bit GPR != rsp
                      ((and (pair? i0) (eq? (car i0) 'mov) (= (length i0) 3)
                            (x86-asm-reg64? (cadr i0))
                            (not (eq? (cadr i0) 'rsp))
                            (x86-rsp-mem-off (caddr i0)))
                       (let* ((dst (cadr i0))
                              (off (x86-rsp-mem-off (caddr i0)))
                              (safe? (or (not min-lea-off) (< off min-lea-off)))
                              (hit (assv off sm)))
                         (if hit
                             (let* ((src (cdr hit))
                                    (cur-acc (if changed? acc (x86-peep-copy-prefix insts xs))))
                               (if (eq? dst src)
                                   (loop r0 sm sm32
                                         fwd-in-sm fwd-in-sm32 fwd-seen #t
                                         pending-reloads blocked-edge-regs edge-keep-map
                                         cur-acc #t)
                                   (loop r0 (x86-slot-map-drop-reg sm dst)
                                         (x86-slot-map-drop-reg sm32 dst)
                                         fwd-in-sm fwd-in-sm32 fwd-seen #t
                                         pending-reloads blocked-edge-regs edge-keep-map
                                         (cons (list 'mov dst src) cur-acc)
                                         #t)))
                             (let ((nsm (if safe?
                                            (x86-slot-map-set (x86-slot-map-drop-reg sm dst) off dst)
                                            (x86-slot-map-drop-reg sm dst)))
                                   (nsm32 (x86-slot-map-drop-reg sm32 dst)))
                               (loop r0 nsm nsm32
                                     fwd-in-sm fwd-in-sm32 fwd-seen #t
                                     pending-reloads blocked-edge-regs edge-keep-map
                                     (if changed? (cons i0 acc) acc) changed?)))))
                      ;; 32-bit %raw-asm rsp spill / reload / movsxd
                      ((and (pair? i0) (eq? (car i0) '%raw-asm) (string? (cadr i0))
                            (x86-str-contains? (cadr i0) "dword ptr [rsp"))
                       (let* ((s (cadr i0))
                              (p-mv (x86-raw-asm-split-lhs-rhs s "    mov "))
                              (p-sx (and (not p-mv) (x86-raw-asm-split-lhs-rhs s "    movsxd "))))
                         (cond
                           ((and p-mv (string-starts-with? (car p-mv) "dword ptr [rsp"))
                            (let ((boff (x86-parse-raw-rsp-bracket-off (car p-mv)))
                                  (rsym (string->symbol (cdr p-mv))))
                              (if (and (integer? boff)
                                       (x86-asm-reg32? rsym)
                                       (not (eq? (x86-asm-reg-canon64 rsym) 'rsp)))
                                  (let* ((r64 (x86-asm-reg-canon64 rsym))
                                         (safe? (or (not min-lea-off) (< boff min-lea-off)))
                                         (hit (x86-rsp-find-scratch-cache
                                               r0 boff r64 #t (not safe?) lbl-tails pred-info blocked-edge-regs
                                               (x86-rsp-active-regs sm sm32 edge-keep-map))))
                                    (if hit
                                        (let* ((tmp (car hit))
                                               (tmp32 (x86-asm-reg64->32 tmp))
                                               (merge-lbls (cdr hit))
                                               (cur-acc (if changed? acc (x86-peep-copy-prefix insts xs)))
                                               (new-acc (if (eq? tmp r64)
                                                            (cons i0 cur-acc)
                                                            (cons (list 'mov tmp32 rsym) (cons i0 cur-acc))))
                                               (rload (x86-rsp-format-dword-load tmp32 boff))
                                               (new-pend (let ap ((ms merge-lbls) (p pending-reloads))
                                                           (if (null? ms) p
                                                               (ap (cdr ms) (cons (cons (car ms) rload) p)))))
                                               (new-blk (let ab ((ms merge-lbls) (b blocked-edge-regs))
                                                          (if (null? ms) b
                                                              (ab (cdr ms) (cons (cons (car ms) tmp) b)))))
                                               (new-ek (let ae ((ms merge-lbls) (e edge-keep-map))
                                                         (if (null? ms) e
                                                             (ae (cdr ms) (cons (list (car ms) boff tmp #t) e))))))
                                          (loop r0
                                                (x86-slot-map-drop-off (x86-slot-map-drop-reg sm tmp) boff)
                                                (x86-slot-map-set (x86-slot-map-drop-reg sm32 tmp) boff tmp)
                                                fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                new-pend new-blk new-ek
                                                new-acc #t))
                                        (let* ((nsm (x86-slot-map-drop-off sm boff))
                                               (nsm32 (if safe?
                                                          (x86-slot-map-set sm32 boff r64)
                                                          (x86-slot-map-drop-off sm32 boff))))
                                          (loop r0 nsm nsm32
                                                fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                pending-reloads blocked-edge-regs edge-keep-map
                                                (if changed? (cons i0 acc) acc) changed?))))
                                  (let ((nsm0 (x86-slot-map-after-other sm i0))
                                        (nsm320 (x86-slot-map-after-other sm32 i0)))
                                    (loop r0
                                          (if (and (integer? min-lea-off) (x86-inst-writes-non-rsp-mem? i0))
                                              (x86-slot-map-drop-ge nsm0 min-lea-off) nsm0)
                                          (if (and (integer? min-lea-off) (x86-inst-writes-non-rsp-mem? i0))
                                              (x86-slot-map-drop-ge nsm320 min-lea-off) nsm320)
                                          fwd-in-sm fwd-in-sm32 fwd-seen #t
                                          pending-reloads blocked-edge-regs edge-keep-map
                                          (if changed? (cons i0 acc) acc)
                                          changed?)))))
                           ((and p-mv (string-starts-with? (cdr p-mv) "dword ptr [rsp"))
                            (let ((lsym (string->symbol (car p-mv)))
                                  (boff (x86-parse-raw-rsp-bracket-off (cdr p-mv))))
                              (if (and (integer? boff)
                                       (x86-asm-reg32? lsym)
                                       (not (eq? (x86-asm-reg-canon64 lsym) 'rsp)))
                                  (let* ((d64 (x86-asm-reg-canon64 lsym))
                                         (safe? (or (not min-lea-off) (< boff min-lea-off)))
                                         (hit (or (assv boff sm32) (assv boff sm)))
                                         (src32 (and hit (x86-asm-reg64->32 (cdr hit)))))
                                    (if src32
                                        (let ((cur-acc (if changed? acc (x86-peep-copy-prefix insts xs))))
                                          (if (eq? lsym src32)
                                              (loop r0 sm sm32
                                                    fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                    pending-reloads blocked-edge-regs edge-keep-map
                                                    cur-acc #t)
                                              (loop r0 (x86-slot-map-drop-reg sm d64)
                                                    (x86-slot-map-drop-reg sm32 d64)
                                                    fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                    pending-reloads blocked-edge-regs edge-keep-map
                                                    (cons (list 'mov lsym src32) cur-acc)
                                                    #t)))
                                        (let ((nsm (x86-slot-map-drop-reg sm d64))
                                              (nsm32 (if safe?
                                                         (x86-slot-map-set (x86-slot-map-drop-reg sm32 d64) boff d64)
                                                         (x86-slot-map-drop-reg sm32 d64))))
                                          (loop r0 nsm nsm32
                                                fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                pending-reloads blocked-edge-regs edge-keep-map
                                                (if changed? (cons i0 acc) acc) changed?))))
                                  (loop r0 (x86-slot-map-after-other sm i0)
                                        (x86-slot-map-after-other sm32 i0)
                                        fwd-in-sm fwd-in-sm32 fwd-seen #t
                                        pending-reloads blocked-edge-regs edge-keep-map
                                        (if changed? (cons i0 acc) acc)
                                        changed?))))
                           ((and p-sx (string-starts-with? (cdr p-sx) "dword ptr [rsp"))
                            (let ((lsym (string->symbol (car p-sx)))
                                  (boff (x86-parse-raw-rsp-bracket-off (cdr p-sx))))
                              (if (and (integer? boff)
                                       (x86-asm-reg64? lsym)
                                       (not (eq? lsym 'rsp)))
                                  (let* ((safe? (or (not min-lea-off) (< boff min-lea-off)))
                                         (hit (or (assv boff sm32) (assv boff sm)))
                                         (src32 (and hit (x86-asm-reg64->32 (cdr hit)))))
                                    (if src32
                                        (let ((cur-acc (if changed? acc (x86-peep-copy-prefix insts xs))))
                                          (loop r0 (x86-slot-map-drop-reg sm lsym)
                                                (x86-slot-map-drop-reg sm32 lsym)
                                                fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                pending-reloads blocked-edge-regs edge-keep-map
                                                (cons (list '%raw-asm
                                                            (string-append "    movsxd "
                                                                           (symbol->string lsym)
                                                                           ", "
                                                                           (symbol->string src32)))
                                                      cur-acc)
                                                #t))
                                        (let ((nsm (x86-slot-map-drop-reg sm lsym))
                                              (nsm32 (if safe?
                                                         (x86-slot-map-set (x86-slot-map-drop-reg sm32 lsym) boff lsym)
                                                         (x86-slot-map-drop-reg sm32 lsym))))
                                          (loop r0 nsm nsm32
                                                fwd-in-sm fwd-in-sm32 fwd-seen #t
                                                pending-reloads blocked-edge-regs edge-keep-map
                                                (if changed? (cons i0 acc) acc) changed?))))
                                  (loop r0 (x86-slot-map-after-other sm i0)
                                        (x86-slot-map-after-other sm32 i0)
                                        fwd-in-sm fwd-in-sm32 fwd-seen #t
                                        pending-reloads blocked-edge-regs edge-keep-map
                                        (if changed? (cons i0 acc) acc)
                                        changed?))))
                           (else
                            (let ((nsm0 (x86-slot-map-after-other sm i0))
                                  (nsm320 (x86-slot-map-after-other sm32 i0)))
                              (loop r0
                                    (if (and (integer? min-lea-off) (x86-inst-writes-non-rsp-mem? i0))
                                        (x86-slot-map-drop-ge nsm0 min-lea-off) nsm0)
                                    (if (and (integer? min-lea-off) (x86-inst-writes-non-rsp-mem? i0))
                                        (x86-slot-map-drop-ge nsm320 min-lea-off) nsm320)
                                    fwd-in-sm fwd-in-sm32 fwd-seen #t
                                    pending-reloads blocked-edge-regs edge-keep-map
                                    (if changed? (cons i0 acc) acc)
                                    changed?))))))
                      (else
                       (let* ((is-term? (and (pair? i0)
                                             (or (memq (car i0) '(ret jmp-ind jmp-jt))
                                                 (and (eq? (car i0) '%raw-asm) (string? (cadr i0))
                                                      (or (string=? (cadr i0) "    ret")
                                                          (string-starts-with? (cadr i0) "    jmp "))))))
                              (nsm0 (x86-slot-map-after-other sm i0))
                              (nsm320 (x86-slot-map-after-other sm32 i0))
                              (drop-alias? (and (integer? min-lea-off) (x86-inst-writes-non-rsp-mem? i0))))
                         (loop r0
                               (if drop-alias? (x86-slot-map-drop-ge nsm0 min-lea-off) nsm0)
                               (if drop-alias? (x86-slot-map-drop-ge nsm320 min-lea-off) nsm320)
                               fwd-in-sm fwd-in-sm32 fwd-seen (not is-term?)
                               pending-reloads blocked-edge-regs edge-keep-map
                               (if changed? (cons i0 acc) acc)
                               changed?))))))))))))

(define (x86-epilogue-pops-to-ret? xs)
  (let loop ((rem xs))
    (if (null? rem)
        #f
        (let ((i0 (car rem)))
          (cond
            ((not (pair? i0)) #f)
            ((memq (car i0) '(%loc %p2align pop))
             (loop (cdr rem)))
            ((eq? (car i0) 'ret) #t)
            ((and (eq? (car i0) '%raw-asm) (string? (cadr i0)))
             (let ((s (cadr i0)))
               (cond
                 ((or (string-starts-with? s "    pop ")
                      (string=? s "    ret"))
                  (if (string=? s "    ret") #t (loop (cdr rem))))
                 ((and (string-starts-with? s "    jmp ")
                       (not (string-starts-with? s "    jmp .L"))
                       (not (x86-str-contains? s "[")))
                  #t)
                 (else #f))))
            (else #f))))))

(define (x86-c99-call-zero-stack? s)
  (and (eq? (car *backend-gc-mode*) 'c-tu)
       (string-starts-with? s "    call ")
       (let ((tgt (substring s 9 (string-length s))))
         (and (not (x86-str-contains? tgt "["))
              (list? (car *c99-fn-gpr-args*))
              (let ((hit (or (assoc tgt (car *c99-fn-gpr-args*))
                             (and (string-starts-with? tgt ".L_c99_static_fn_")
                                  (assoc (substring tgt 17 (string-length tgt))
                                         (car *c99-fn-gpr-args*))))))
                (and hit (<= (cdr hit) 6)))))))

(define (x86-raw-reg-indirect-jmp? s)
  (and (string? s)
       (string-starts-with? s "    jmp ")
       (x86-asm-reg-str->sym (substring s 8 (string-length s)))))

(define (x86-match-pic-jt-tail rest)
  (let ((rem1 (cdr (x86-split-locs rest))))
    (and (pair? rem1) (pair? (car rem1))
         (eq? (caar rem1) '%raw-asm) (string? (cadar rem1))
         (string-starts-with? (cadar rem1) "    movsxd r10, dword ptr [r11 + ")
         (let ((rem2 (cdr (x86-split-locs (cdr rem1)))))
           (and (pair? rem2) (pair? (car rem2))
                (eq? (caar rem2) '%raw-asm) (string? (cadar rem2))
                (string=? (cadar rem2) "    add r11, r10")
                (let ((rem3 (cdr (x86-split-locs (cdr rem2)))))
                  (and (pair? rem3) (pair? (car rem3))
                       (eq? (caar rem3) '%raw-asm) (string? (cadar rem3))
                       (string=? (cadar rem3) "    jmp r11")
                       (cadar rem1))))))))

(define (x86-rsp-slot-dead-dfs off is32? xs lbl-tails visited budget after-jt? lo32-killed?)
  ;; Delegates strictly to Fail-Closed Allow-List SSOT in 143d_x86_cfg_liveness.scm (Issue #1279).
  (x86-cfg-slot-dead-tail-dfs off is32? xs lbl-tails visited budget lo32-killed?))

(define (x86-rsp-parse-dword-store inst)
  (and (pair? inst) (eq? (car inst) '%raw-asm) (string? (cadr inst))
       (x86-str-contains? (cadr inst) "dword ptr [rsp")
       (let ((p-mv (x86-raw-asm-split-lhs-rhs (cadr inst) "    mov ")))
         (and p-mv (string-starts-with? (car p-mv) "dword ptr [rsp")
              (let ((boff (x86-parse-raw-rsp-bracket-off (car p-mv)))
                    (rsym (string->symbol (cdr p-mv))))
                (and (integer? boff)
                     (x86-asm-reg32? rsym)
                     (not (eq? (x86-asm-reg-canon64 rsym) 'rsp))
                     (cons boff rsym)))))))

(define (x86-rsp-cold-blk-ok? lbl pred-info)
  (let ((ent (assq lbl pred-info)))
    (and ent
         (let ((srec (cdr ent)))
           (and (not (list-ref srec 6))
                (= (list-ref srec 0) 0)
                (= (list-ref srec 1) 1)
                (not (list-ref srec 3))
                (not (list-ref srec 4)))))))

(define (x86-rsp-src-restores-val? src-lbl merge-lbl val-reg off is32? lbl-tails)
  (let ((t (x86-udiv-find-lbl-tail lbl-tails src-lbl)))
    (and t
         (let loop ((xs t) (steps 0) (restored? #f))
           (if (or (null? xs) (>= steps 32))
               #f
               (let ((i0 (car xs)))
                 (cond
                   ((not (pair? i0)) #f)
                   ((memq (car i0) '(%loc %p2align))
                    (loop (cdr xs) steps restored?))
                   ((and (eq? (car i0) 'jmp) (= (length i0) 2))
                    (and (eq? (cadr i0) merge-lbl) restored?))
                   ((or (eq? (car i0) '%label) (eq? (car i0) 'ret)) #f)
                   ((and (eq? (car i0) 'jcc) (= (length i0) 3))
                    (loop (cdr xs) (+ steps 1) #f))
                   ((and (not is32?) (eq? (car i0) 'mov) (= (length i0) 3)
                         (eq? (cadr i0) val-reg)
                         (equal? (x86-rsp-mem-off (caddr i0)) off))
                    (loop (cdr xs) (+ steps 1) #t))
                   ((and is32? (let ((p (x86-rsp-parse-dword-reload i0)))
                                 (and p (eq? (car p) val-reg) (= (cdr p) off))))
                    (loop (cdr xs) (+ steps 1) #t))
                   ((x86-inst-writes-canon? i0 val-reg)
                    (loop (cdr xs) (+ steps 1) #f))
                   ((or (and (eq? (car i0) '%raw-asm) (string? (cadr i0)) (string-starts-with? (cadr i0) "    call "))
                        (eq? (car i0) 'call))
                    (loop (cdr xs) (+ steps 1) #f))
                   ((or (and (eq? (car i0) 'mov) (= (length i0) 3)
                             (let ((woff (x86-rsp-mem-off (cadr i0))))
                               (and woff (< (abs (- woff off)) 8))))
                        (and (x86-rsp-parse-dword-store-off i0)
                             (< (abs (- (x86-rsp-parse-dword-store-off i0) off)) 8)))
                    (loop (cdr xs) (+ steps 1) #f))
                   (else
                    (loop (cdr xs) (+ steps 1) restored?)))))))))

(define (x86-rsp-inst-disjoint-of-off? cur off)
  (cond
    ((not (pair? cur)) #f)
    ((eq? (car cur) '%raw-asm)
     (let ((s (cadr cur)))
       (and (string? s)
            (or (not (x86-raw-asm-mentions-reg? s 'rsp))
                (let ((boff (x86-parse-raw-rsp-bracket-off s)))
                  (and (integer? boff) (>= (abs (- boff off)) 8)))))))
    ((not (x86-sw-tree-has-sym? cur 'rsp)) #t)
    ((and (memq (car cur) '(mov movsd movss movzx movsx movsxd cmp test add sub and or xor ucomisd addsd subsd mulsd divsd))
          (= (length cur) 3))
     (let* ((o1 (cadr cur)) (o2 (caddr cur))
            (off1 (x86-rsp-mem-off o1))
            (off2 (x86-rsp-mem-off o2)))
       (or (and (integer? off1) (>= (abs (- off1 off)) 8) (not (x86-sw-tree-has-sym? o2 'rsp)))
           (and (integer? off2) (>= (abs (- off2 off)) 8) (not (x86-sw-tree-has-sym? o1 'rsp))))))
    (else #f)))

(define (x86-cs-reg-canon-and-width sym)
  (case sym
    ((rbx) '(rbx . 64)) ((ebx) '(rbx . 32)) ((bx) '(rbx . 16)) ((bl) '(rbx . 8))
    ((rbp) '(rbp . 64)) ((ebp) '(rbp . 32)) ((bp) '(rbp . 16)) ((bpl) '(rbp . 8))
    ((r12) '(r12 . 64)) ((r12d) '(r12 . 32)) ((r12w) '(r12 . 16)) ((r12b) '(r12 . 8))
    ((r13) '(r13 . 64)) ((r13d) '(r13 . 32)) ((r13w) '(r13 . 16)) ((r13b) '(r13 . 8))
    ((r14) '(r14 . 64)) ((r14d) '(r14 . 32)) ((r14w) '(r14 . 16)) ((r14b) '(r14 . 8))
    ((r15) '(r15 . 64)) ((r15d) '(r15 . 32)) ((r15w) '(r15 . 16)) ((r15b) '(r15 . 8))
    (else #f)))

(define (x86-cs-reg-at-width r64 w)
  (case r64
    ((rbx) (case w ((64) 'rbx) ((32) 'ebx) ((16) 'bx) ((8) 'bl) (else 'rbx)))
    ((rbp) (case w ((64) 'rbp) ((32) 'ebp) ((16) 'bp) ((8) 'bpl) (else 'rbp)))
    ((r12) (case w ((64) 'r12) ((32) 'r12d) ((16) 'r12w) ((8) 'r12b) (else 'r12)))
    ((r13) (case w ((64) 'r13) ((32) 'r13d) ((16) 'r13w) ((8) 'r13b) (else 'r13)))
    ((r14) (case w ((64) 'r14) ((32) 'r14d) ((16) 'r14w) ((8) 'r14b) (else 'r14)))
    ((r15) (case w ((64) 'r15) ((32) 'r15d) ((16) 'r15w) ((8) 'r15b) (else 'r15)))
    ((rax) (case w ((64) 'rax) ((32) 'eax) ((16) 'ax) ((8) 'al) (else 'rax)))
    ((rcx) (case w ((64) 'rcx) ((32) 'ecx) ((16) 'cx) ((8) 'cl) (else 'rcx)))
    ((rdx) (case w ((64) 'rdx) ((32) 'edx) ((16) 'dx) ((8) 'dl) (else 'rdx)))
    ((rsi) (case w ((64) 'rsi) ((32) 'esi) ((16) 'si) ((8) 'sil) (else 'rsi)))
    ((rdi) (case w ((64) 'rdi) ((32) 'edi) ((16) 'di) ((8) 'dil) (else 'rdi)))
    ((r8) (case w ((64) 'r8) ((32) 'r8d) ((16) 'r8w) ((8) 'r8b) (else 'r8)))
    ((r9) (case w ((64) 'r9) ((32) 'r9d) ((16) 'r9w) ((8) 'r9b) (else 'r9)))
    ((r10) (case w ((64) 'r10) ((32) 'r10d) ((16) 'r10w) ((8) 'r10b) (else 'r10)))
    ((r11) (case w ((64) 'r11) ((32) 'r11d) ((16) 'r11w) ((8) 'r11b) (else 'r11)))
    ((rsp) (case w ((64) 'rsp) ((32) 'esp) ((16) 'sp) ((8) 'spl) (else 'rsp)))
    (else r64)))

(define (x86-cs-count-sym sym lst)
  (let loop ((xs lst) (n 0))
    (if (null? xs) n (loop (cdr xs) (if (eq? (car xs) sym) (+ n 1) n)))))

(define (x86-cs-add-uniq sym lst)
  (if (memq sym lst) lst (cons sym lst)))

(define (x86-cs-raw-written-regs s)
  (let ((cs-all '(rbx rbp r12 r13 r14 r15)))
    (cond
      ((or (not (string? s))
           (string-starts-with? s "    cmp ")
           (string-starts-with? s "    test ")
           (string-starts-with? s "    ucomisd ")
           (string-starts-with? s "    ucomiss ")
           (string-starts-with? s "    call ")
           (string-starts-with? s "    jmp ")
           (string-starts-with? s "    push ")
           (string-starts-with? s "    j"))
       '())
      ((x86-str-index s ", ")
       => (lambda (idx)
            (let ((lhs (substring s 0 idx))
                  (rhs (substring s (+ idx 2) (string-length s))))
              (if (x86-str-contains? s "    xchg ")
                  (let loop ((rs cs-all) (acc '()))
                    (if (null? rs)
                        acc
                        (loop (cdr rs)
                              (if (x86-raw-asm-mentions-reg? s (car rs))
                                  (cons (car rs) acc)
                                  acc))))
                  (if (x86-str-contains? lhs "[")
                      '()
                      (let loop ((rs cs-all) (acc '()))
                        (if (null? rs)
                            acc
                            (loop (cdr rs)
                                  (if (x86-raw-asm-mentions-reg? lhs (car rs))
                                      (cons (car rs) acc)
                                      acc)))))))))
      (else
       (let loop ((rs cs-all) (acc '()))
         (if (null? rs)
             acc
             (loop (cdr rs)
                   (if (x86-raw-asm-mentions-reg? s (car rs))
                       (cons (car rs) acc)
                       acc))))))))

(define (x86-cs-inst-written-regs inst)
  ;; Returns list of written callee-saved 64-bit regs (excluding stack push/pop).
  (if (not (pair? inst))
      '()
      (let ((op (car inst)))
        (cond
          ((memq op '(%loc %p2align %label cmp test push pop jmp jcc ret call %raise cqo cdq nop rep-movsb rep-stosb syscall))
           '())
          ((eq? op '%raw-asm)
           (x86-cs-raw-written-regs (cadr inst)))
          ((memq op '(set setcc))
           (let* ((opnd (if (= (length inst) 3) (caddr inst) (if (= (length inst) 2) (cadr inst) #f)))
                  (cw (and (symbol? opnd) (x86-cs-reg-canon-and-width opnd))))
             (if cw (list (car cw)) '())))
          ((and (eq? op 'xchg) (= (length inst) 3))
           (let* ((cw1 (and (symbol? (cadr inst)) (x86-cs-reg-canon-and-width (cadr inst))))
                  (cw2 (and (symbol? (caddr inst)) (x86-cs-reg-canon-and-width (caddr inst))))
                  (a1 (if cw1 (list (car cw1)) '())))
             (if cw2 (x86-cs-add-uniq (car cw2) a1) a1)))
          ((and (memq op '(mov-sized movzx-sized movsx)) (= (length inst) 4))
           (let ((cw (and (symbol? (caddr inst)) (x86-cs-reg-canon-and-width (caddr inst)))))
             (if cw (list (car cw)) '())))
          ((>= (length inst) 2)
           (let ((cw (and (symbol? (cadr inst)) (x86-cs-reg-canon-and-width (cadr inst)))))
             (if cw (list (car cw)) '())))
          (else '())))))

(define (x86-cs-rewrite-tree x copy-map)
  (cond
    ((symbol? x)
     (let ((cw (x86-cs-reg-canon-and-width x)))
       (if cw
           (let ((hit (assq (car cw) copy-map)))
             (if hit (x86-cs-reg-at-width (cdr hit) (cdr cw)) x))
           x)))
    ((pair? x)
     (let ((a (x86-cs-rewrite-tree (car x) copy-map))
           (d (x86-cs-rewrite-tree (cdr x) copy-map)))
       (if (and (eq? a (car x)) (eq? d (cdr x))) x (cons a d))))
    (else x)))

(define (x86-cs-rewrite-raw s copy-map)
  (let ((n (string-length s)))
    (let loop ((i 0) (start 0) (parts '()) (changed? #f))
      (if (>= i n)
          (if changed?
              (let join ((ps (reverse (if (< start n) (cons (substring s start n) parts) parts))) (res ""))
                (if (null? ps) res (join (cdr ps) (string-append res (car ps)))))
              s)
          (if (x86-asm-word-char? (string-ref s i))
              (let end ((j (+ i 1)))
                (if (and (< j n) (x86-asm-word-char? (string-ref s j)))
                    (end (+ j 1))
                    (let* ((tok-s (substring s i j))
                           (tok-sym (x86-asm-reg-str->sym tok-s))
                           (cw (and tok-sym (x86-cs-reg-canon-and-width tok-sym)))
                           (hit (and cw (assq (car cw) copy-map))))
                      (if hit
                          (let ((rep (symbol->string (x86-cs-reg-at-width (cdr hit) (cdr cw))))
                                (pre (if (< start i) (cons (substring s start i) parts) parts)))
                            (loop j j (cons rep pre) #t))
                          (loop j start parts changed?)))))
              (loop (+ i 1) start parts changed?))))))

(define (x86-cs-pops-clean? body)
  ;; Verify body has no mid-body push and no raw-asm push/pop.
  (let loop ((xs body))
    (if (null? xs)
        #t
        (let ((i0 (car xs)))
          (cond
            ((not (pair? i0)) #f)
            ((eq? (car i0) 'push) #f)
            ((and (eq? (car i0) '%raw-asm) (string? (cadr i0))
                  (or (x86-str-contains? (cadr i0) "push ")
                      (x86-str-contains? (cadr i0) "pop ")))
             #f)
            (else (loop (cdr xs))))))))

(define (x86-cs-epilogues-match? body push-list)
  ;; Verify every contiguous pop sequence in body matches (reverse push-list) (skipping %loc).
  (let ((expected (reverse push-list)))
    (let loop ((xs body))
      (if (null? xs)
          #t
          (let ((i0 (car xs)))
            (if (and (pair? i0) (eq? (car i0) 'pop))
                (let check ((rem xs) (exp expected))
                  (cond
                    ((null? exp) (loop rem))
                    ((null? rem) #f)
                    ((and (pair? (car rem)) (eq? (caar rem) '%loc))
                     (check (cdr rem) exp))
                    ((and (pair? (car rem)) (eq? (caar rem) 'pop) (= (length (car rem)) 2)
                          (let ((cw (and (symbol? (cadar rem)) (x86-cs-reg-canon-and-width (cadar rem)))))
                            (and cw (eq? (car cw) (car exp)))))
                     (check (cdr rem) (cdr exp)))
                    (else #f)))
                (loop (cdr xs))))))))

(define (x86-cs-tree-mentions-canon? x r64)
  (cond
    ((symbol? x)
     (let ((cw (x86-cs-reg-canon-and-width x)))
       (and cw (eq? (car cw) r64))))
    ((pair? x)
     (or (x86-cs-tree-mentions-canon? (car x) r64)
         (x86-cs-tree-mentions-canon? (cdr x) r64)))
    (else #f)))

(define (x86-cs-const-reads-safe? body r64)
  ;; True iff every non-pop occurrence of r64 in body is either a write (mov r/r32 imm)
  ;; or a read in (op dst r/r32) with op in (mov add sub cmp and or xor) and GPR dst.
  (let loop ((xs body))
    (if (null? xs)
        #t
        (let ((i0 (car xs)))
          (cond
            ((not (pair? i0)) #f)
            ((eq? (car i0) 'pop) (loop (cdr xs)))
            ((eq? (car i0) '%raw-asm)
             (if (and (string? (cadr i0)) (x86-raw-asm-mentions-reg? (cadr i0) r64))
                 #f
                 (loop (cdr xs))))
            ((not (x86-cs-tree-mentions-canon? i0 r64))
             (loop (cdr xs)))
            ((and (eq? (car i0) 'mov) (= (length i0) 3)
                  (let ((dcw (and (symbol? (cadr i0)) (x86-cs-reg-canon-and-width (cadr i0)))))
                    (and dcw (eq? (car dcw) r64)))
                  (integer? (x86-imm-int (caddr i0)))
                  (not (x86-cs-tree-mentions-canon? (caddr i0) r64)))
             (loop (cdr xs)))
            ((and (memq (car i0) '(mov add sub cmp and or xor)) (= (length i0) 3)
                  (x86-asm-gpr64-32? (cadr i0))
                  (not (eq? (x86-asm-reg-canon64 (cadr i0)) r64))
                  (symbol? (caddr i0))
                  (let ((scw (x86-cs-reg-canon-and-width (caddr i0))))
                    (and scw (eq? (car scw) r64) (memq (cdr scw) '(64 32)))))
             (loop (cdr xs)))
            (else #f))))))

(define (x86-cs-frame-no-incoming-args? body)
  (let skip-loc ((rem body))
    (cond
      ((null? rem) #f)
      ((and (pair? (car rem)) (eq? (caar rem) '%loc))
       (skip-loc (cdr rem)))
      ((and (pair? (car rem)) (eq? (caar rem) 'sub) (= (length (car rem)) 3)
            (eq? (cadar rem) 'rsp)
            (let ((fv (x86-imm-int (caddar rem))))
              (and (integer? fv) (> fv 0) fv)))
       => (lambda (frame)
            (let scan ((xs (cdr rem)))
              (if (null? xs)
                  #t
                  (let ((i0 (car xs)))
                    (cond
                      ((not (pair? i0)) #f)
                      ((x86-sw-tree-has-sym? i0 '%stack) #f)
                      ((eq? (car i0) '%raw-asm)
                       (let ((s (cadr i0)))
                         (if (or (not (string? s)) (not (x86-raw-asm-mentions-reg? s 'rsp)))
                             (scan (cdr xs))
                             (let ((boff (x86-parse-raw-rsp-bracket-off s)))
                               (and (integer? boff)
                                    (< boff frame)
                                    (not (x86-str-contains? s ", rsp"))
                                    (scan (cdr xs)))))))
                      ((and (eq? (car i0) 'add) (= (length i0) 3) (eq? (cadr i0) 'rsp))
                       (let ((av (x86-imm-int (caddr i0))))
                         (and (integer? av) (= av frame) (scan (cdr xs)))))
                      ((x86-sw-tree-has-sym? i0 'rsp)
                       (and (memq (car i0) '(mov lea cmp test add sub and or xor))
                            (= (length i0) 3)
                            (let ((o1 (cadr i0)) (o2 (caddr i0)))
                              (let ((off1 (x86-rsp-mem-off o1))
                                    (off2 (x86-rsp-mem-off o2)))
                                (or (and (integer? off1) (< off1 frame)
                                         (not (x86-sw-tree-has-sym? o2 'rsp)))
                                    (and (integer? off2) (< off2 frame)
                                         (not (x86-sw-tree-has-sym? o1 'rsp))))))
                            (scan (cdr xs))))
                      (else (scan (cdr xs)))))))))
      (else #f))))

