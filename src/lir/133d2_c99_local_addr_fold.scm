;;; =======================================================================
;;; Pass 133d2: C99 Local Stack Address Deref Folding
;;; Extracted from 133d_lir_c99_opt.scm (Issue #1297 / Phase O1)
;;; =======================================================================

(define (lir-fsa-gpr? r)
  (and (lir-peephole-reg? r)
       (not (eq? r '%sp))
       (= (lir-xmm-bit r) 0)))

(define (lir-fsa-rem-key env k)
  (let loop ((xs env) (acc '()))
    (if (null? xs)
        (reverse acc)
        (if (equal? (caar xs) k)
            (loop (cdr xs) acc)
            (loop (cdr xs) (cons (car xs) acc))))))

(define (lir-fsa-set-key env k v)
  (cons (cons k v) (lir-fsa-rem-key env k)))

(define (lir-fsa-clear-slot-overlap env off w)
  (let ((hi (+ off w)))
    (let loop ((xs env) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let* ((slo (caar xs))
                 (shi (+ slo 8)))
            (if (or (<= hi slo) (<= shi off))
                (loop (cdr xs) (cons (car xs) acc))
                (loop (cdr xs) acc)))))))

(define (lir-fsa-ptr-ty? ty)
  (and (memq ty '(ptr i64 u64)) #t))

(define (lir-fsa-inst-writes-unknown env inst)
  (let ((op (car inst)))
    (cond
      ((memq op '(%label %jump %direct-jump %jump-cond %jump-if-false %jump-if-zero
                  %jump-if %switch %indirect-br %return %ret %raise
                  %direct-call %c-call %call-foreign %call-indirect
                  %inline-asm %raw-asm %push %pop %memory-fence %capture-cc
                  %c-atomic-load %c-atomic-store %c-atomic-xchg
                  %c-atomic-cmpxchg %c-atomic-fetch-op %c-alloca %c-sp-adjust
                  %f80-from-f64 %f80-to-f64 %f80-from-f32 %f80-to-f32
                  %f80-from-i64 %f80-from-u64 %f80-to-i64 %f80-to-u64
                  %f80-add %f80-sub %f80-mul %f80-div %f80-neg %f80-cmp
                  %f80-ret-load %f80-ret-store
                  %store-values-buf %push-handler %pop-handler %dispatch-consumer
                  %syscall %safepoint-poll %managed-safepoint-poll
                  %osal-io-open %osal-io-read %osal-io-write %osal-io-close
                  %osal-clock-mono-ns
                  %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
                  %osal-poll-create %osal-poll-ctl %osal-poll-wait
                  %osal-mmap %osal-munmap
                  %cqo %idiv %udiv %urem %add-overflow %sub-overflow %mul-overflow))
       '())
      ((memq op '(%loc %store %store-byte %store-typed %cmp %raw-cmp %test))
       env)
      ((and (memq op '(%trunc %zext %sext %load-typed %fneg %fpext %fptrunc))
            (>= (length inst) 4)
            (symbol? (caddr inst)))
       (lir-fsa-rem-key env (caddr inst)))
      ((and (pair? (cdr inst)) (symbol? (cadr inst)))
       (lir-fsa-rem-key env (cadr inst)))
      (else '()))))

(define (lir-fsa-is-barrier-or-term? op)
  (and (memq op '(%label %block %jump %direct-jump %jump-cond %jump-if-false %jump-if-zero
                  %jump-if %switch %indirect-br %return %ret %raise
                  %direct-call %c-call %call-foreign %call-indirect
                  %inline-asm %raw-asm))
       #t))

(define (lir-fsa-count-overlapping-stores ranges lo hi)
  (let loop ((xs ranges) (cnt 0) (exact? #f))
    (if (null? xs)
        (cons cnt exact?)
        (let ((rlo (caar xs))
              (rhi (cdar xs)))
          (if (or (<= hi rlo) (<= rhi lo))
              (loop (cdr xs) cnt exact?)
              (loop (cdr xs) (+ cnt 1) (and (= rlo lo) (= rhi hi))))))))

(define (lir-fsa-analyze-fn insts)
  ;; Returns (cons min-lea global-addr-slots) or #f if unsafe.
  (let ((min-lea-box (cons #f '()))
        (stores-box (cons '() '()))
        (cands-box (cons '() '())))
    (define (rec-lea! off)
      (let ((cur (car min-lea-box)))
        (if (or (not cur) (< off cur))
            (set-car! min-lea-box off))))
    (let loop ((xs insts) (reg-env '()) (slot-env '()))
      (if (null? xs)
          (let* ((min-lea (car min-lea-box))
                 (all-stores (car stores-box))
                 (valid
                  (let flt ((cs (car cands-box)) (seen '()) (acc '()))
                    (if (null? cs)
                        (reverse acc)
                        (let* ((c (car cs))
                               (off (car c))
                               (tgt (cdr c)))
                          (if (memv off seen)
                              (flt (cdr cs) seen acc)
                              (let ((sc (lir-fsa-count-overlapping-stores all-stores off (+ off 8))))
                                (if (and (= (car sc) 1)
                                         (cdr sc)
                                         (< off 0)
                                         (or (not min-lea) (< off min-lea)))
                                    (flt (cdr cs) (cons off seen) (cons c acc))
                                    (flt (cdr cs) (cons off seen) acc)))))))))
            (cons min-lea valid))
          (let ((inst (car xs)))
            (if (not (pair? inst))
                #f
                (let ((op (car inst)))
                  (if (or (lir-peephole-inst-returns-twice? inst)
                          (lir-dse-inst-modifies-rsp? inst))
                      #f
                      (let ((sr (lir-dse-neg-store-range inst)))
                        (if sr
                            (set-car! stores-box (cons sr (car stores-box))))
                        (cond
                          ((eq? op '%loc)
                           (loop (cdr xs) reg-env slot-env))
                          ((lir-fsa-is-barrier-or-term? op)
                           (loop (cdr xs) '() '()))
                          ((and (eq? op '%mov) (= (length inst) 3)
                                (lir-fsa-gpr? (cadr inst)) (eq? (caddr inst) '%sp))
                           (let ((r (cadr inst))
                                 (nxt (and (pair? (cdr xs)) (cadr xs))))
                             (if (and (pair? nxt) (memq (car nxt) '(%add %sub %raw-add %raw-sub))
                                      (= (length nxt) 3) (eq? (cadr nxt) r) (integer? (caddr nxt)))
                                 (let ((off (if (memq (car nxt) '(%sub %raw-sub))
                                                (- 0 (caddr nxt))
                                                (caddr nxt))))
                                   (rec-lea! off)
                                   (loop (cddr xs) (lir-fsa-set-key reg-env r off) slot-env))
                                 (begin
                                   (rec-lea! 0)
                                   (loop (cdr xs) (lir-fsa-set-key reg-env r 0) slot-env)))))
                          ((and (memq op '(%add %sub %raw-add %raw-sub)) (= (length inst) 3)
                                (lir-fsa-gpr? (cadr inst)) (integer? (caddr inst)))
                           (let* ((r (cadr inst))
                                  (hit (assq r reg-env)))
                             (if hit
                                 (let ((noff (if (memq op '(%sub %raw-sub))
                                                 (- (cdr hit) (caddr inst))
                                                 (+ (cdr hit) (caddr inst)))))
                                   (rec-lea! noff)
                                   (loop (cdr xs) (lir-fsa-set-key reg-env r noff) slot-env))
                                 (loop (cdr xs) reg-env slot-env))))
                          ((and (eq? op '%mov) (= (length inst) 3)
                                (lir-fsa-gpr? (cadr inst)) (lir-peephole-reg? (caddr inst)))
                           (let* ((dst (cadr inst))
                                  (src (caddr inst))
                                  (hit (assq src reg-env)))
                             (if hit
                                 (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) slot-env)
                                 (loop (cdr xs) (lir-fsa-rem-key reg-env dst) slot-env))))
                          ((and (eq? op '%load) (= (length inst) 4)
                                (lir-fsa-gpr? (cadr inst)) (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
                           (let* ((dst (cadr inst))
                                  (hit (assv (cadddr inst) slot-env)))
                             (if hit
                                 (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) slot-env)
                                 (loop (cdr xs) (lir-fsa-rem-key reg-env dst) slot-env))))
                          ((and (eq? op '%load-typed) (= (length inst) 5)
                                (lir-fsa-ptr-ty? (cadr inst))
                                (lir-fsa-gpr? (caddr inst)) (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)))
                           (let* ((dst (caddr inst))
                                  (hit (assv (list-ref inst 4) slot-env)))
                             (if hit
                                 (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) slot-env)
                                 (loop (cdr xs) (lir-fsa-rem-key reg-env dst) slot-env))))
                          ((and (eq? op '%store) (= (length inst) 4)
                                (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) 0))
                           (let* ((off (caddr inst))
                                  (val (cadddr inst))
                                  (hit (and (lir-fsa-gpr? val) (assq val reg-env))))
                             (if (and hit (< (cdr hit) 0))
                                 (begin
                                   (set-car! cands-box (cons (cons off (cdr hit)) (car cands-box)))
                                   (loop (cdr xs) reg-env (lir-fsa-set-key (lir-fsa-clear-slot-overlap slot-env off 8) off (cdr hit))))
                                 (loop (cdr xs) reg-env (lir-fsa-clear-slot-overlap slot-env off 8)))))
                          ((and (eq? op '%store-typed) (= (length inst) 5)
                                (lir-fsa-ptr-ty? (cadr inst))
                                (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) 0))
                           (let* ((off (cadddr inst))
                                  (val (list-ref inst 4))
                                  (hit (and (lir-fsa-gpr? val) (assq val reg-env))))
                             (if (and hit (< (cdr hit) 0))
                                 (begin
                                   (set-car! cands-box (cons (cons off (cdr hit)) (car cands-box)))
                                   (loop (cdr xs) reg-env (lir-fsa-set-key (lir-fsa-clear-slot-overlap slot-env off 8) off (cdr hit))))
                                 (loop (cdr xs) reg-env (lir-fsa-clear-slot-overlap slot-env off 8)))))
                          ((and (eq? op '%store-byte) (= (length inst) 4)
                                (eq? (cadr inst) '%sp) (integer? (caddr inst)))
                           (loop (cdr xs) reg-env (lir-fsa-clear-slot-overlap slot-env (caddr inst) 1)))
                          ((and (eq? op '%store-typed) (>= (length inst) 5)
                                (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
                           (loop (cdr xs) reg-env (lir-fsa-clear-slot-overlap slot-env (cadddr inst) (lir-dse-type-width (cadr inst)))))
                          ((memq op '(%store %store-byte %store-typed))
                           (loop (cdr xs) reg-env '()))
                          (else
                           (loop (cdr xs) (lir-fsa-inst-writes-unknown reg-env inst) slot-env))))))))))))

(define (lir-fsa-rewrite-body insts global-slots)
  (let ((chg-box (cons #f '())))
    (let loop ((xs insts) (reg-env '()) (acc '()))
      (if (null? xs)
          (if (car chg-box) (reverse acc) insts)
          (let* ((inst (car xs))
                 (op (car inst)))
            (cond
              ((eq? op '%loc)
               (loop (cdr xs) reg-env (cons inst acc)))
              ((lir-fsa-is-barrier-or-term? op)
               (loop (cdr xs) '() (cons inst acc)))
              ((and (eq? op '%mov) (= (length inst) 3)
                    (lir-fsa-gpr? (cadr inst)) (eq? (caddr inst) '%sp))
               (loop (cdr xs) (lir-fsa-set-key reg-env (cadr inst) 0) (cons inst acc)))
              ((and (memq op '(%add %sub %raw-add %raw-sub)) (= (length inst) 3)
                    (lir-fsa-gpr? (cadr inst)) (integer? (caddr inst)))
               (let* ((r (cadr inst))
                      (hit (assq r reg-env)))
                 (if hit
                     (let ((noff (if (memq op '(%sub %raw-sub))
                                     (- (cdr hit) (caddr inst))
                                     (+ (cdr hit) (caddr inst)))))
                       (loop (cdr xs) (lir-fsa-set-key reg-env r noff) (cons inst acc)))
                     (loop (cdr xs) reg-env (cons inst acc)))))
              ((and (eq? op '%mov) (= (length inst) 3)
                    (lir-fsa-gpr? (cadr inst)) (lir-peephole-reg? (caddr inst)))
               (let* ((dst (cadr inst))
                      (hit (assq (caddr inst) reg-env)))
                 (if hit
                     (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) (cons inst acc))
                     (loop (cdr xs) (lir-fsa-rem-key reg-env dst) (cons inst acc)))))
              ((and (memq op '(%load %load-byte-zx)) (= (length inst) 4)
                    (eq? (caddr inst) '%sp) (integer? (cadddr inst)))
               (let* ((dst (cadr inst))
                      (off (cadddr inst))
                      (hit (and (eq? op '%load) (lir-fsa-gpr? dst) (assv off global-slots))))
                 (if hit
                     (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) (cons inst acc))
                     (loop (cdr xs) (lir-fsa-rem-key reg-env dst) (cons inst acc)))))
              ((and (eq? op '%load-typed) (= (length inst) 5)
                    (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)))
               (let* ((dst (caddr inst))
                      (off (list-ref inst 4))
                      (hit (and (lir-fsa-ptr-ty? (cadr inst)) (lir-fsa-gpr? dst) (assv off global-slots))))
                 (if hit
                     (loop (cdr xs) (lir-fsa-set-key reg-env dst (cdr hit)) (cons inst acc))
                     (loop (cdr xs) (lir-fsa-rem-key reg-env dst) (cons inst acc)))))
              ((and (memq op '(%load %load-byte-zx)) (= (length inst) 4)
                    (symbol? (caddr inst)) (integer? (cadddr inst)))
               (let* ((dst (cadr inst))
                      (base (caddr inst))
                      (d (cadddr inst))
                      (hit (assq base reg-env))
                      (new-off (and hit (+ (cdr hit) d))))
                 (if (and new-off (< new-off 0))
                     (begin
                       (set-car! chg-box #t)
                       (loop (cdr xs)
                             (lir-fsa-rem-key reg-env dst)
                             (cons (list op dst '%sp new-off) acc)))
                     (loop (cdr xs) (lir-fsa-rem-key reg-env dst) (cons inst acc)))))
              ((and (eq? op '%load-typed) (= (length inst) 5)
                    (symbol? (cadddr inst)) (integer? (list-ref inst 4)))
               (let* ((ty (cadr inst))
                      (dst (caddr inst))
                      (base (cadddr inst))
                      (d (list-ref inst 4))
                      (hit (assq base reg-env))
                      (new-off (and hit (+ (cdr hit) d))))
                 (if (and new-off (< new-off 0))
                     (begin
                       (set-car! chg-box #t)
                       (loop (cdr xs)
                             (lir-fsa-rem-key reg-env dst)
                             (cons (list '%load-typed ty dst '%sp new-off) acc)))
                     (loop (cdr xs) (lir-fsa-rem-key reg-env dst) (cons inst acc)))))
              ((and (memq op '(%store %store-byte)) (= (length inst) 4)
                    (symbol? (cadr inst)) (integer? (caddr inst)))
               (let* ((base (cadr inst))
                      (d (caddr inst))
                      (val (cadddr inst))
                      (hit (and (not (eq? val base)) (assq base reg-env)))
                      (new-off (and hit (+ (cdr hit) d))))
                 (if (and new-off (< new-off 0))
                     (begin
                       (set-car! chg-box #t)
                       (loop (cdr xs) reg-env (cons (list op '%sp new-off val) acc)))
                     (loop (cdr xs) reg-env (cons inst acc)))))
              ((and (eq? op '%store-typed) (= (length inst) 5)
                    (symbol? (caddr inst)) (integer? (cadddr inst)))
               (let* ((ty (cadr inst))
                      (base (caddr inst))
                      (d (cadddr inst))
                      (val (list-ref inst 4))
                      (hit (and (not (eq? val base)) (assq base reg-env)))
                      (new-off (and hit (+ (cdr hit) d))))
                 (if (and new-off (< new-off 0))
                     (begin
                       (set-car! chg-box #t)
                       (loop (cdr xs) reg-env (cons (list '%store-typed ty '%sp new-off val) acc)))
                     (loop (cdr xs) reg-env (cons inst acc)))))
              (else
               (loop (cdr xs) (lir-fsa-inst-writes-unknown reg-env inst) (cons inst acc)))))))))

(define (lir-fsa-flags-dead-after? ivec n lbl-idx start-k)
  (let ((visited-box (cons '() '()))
        (ok-box (cons #t '())))
    (let wloop ((work (list start-k)))
      (if (and (car ok-box) (pair? work))
          (let ((sk (car work))
                (rest-w (cdr work)))
            (if (memv sk (car visited-box))
                (wloop rest-w)
                (begin
                  (set-car! visited-box (cons sk (car visited-box)))
                  (let scan ((k sk) (cw rest-w))
                    (cond
                      ((not (car ok-box)) #f)
                      ((>= k n) (wloop cw))
                      (else
                       (let* ((inst (vector-ref ivec k))
                              (op (and (pair? inst) (car inst))))
                         (cond
                           ((not op) (set-car! ok-box #f))
                           ((or (eq? op '%loc) (eq? op '%label))
                            (scan (+ k 1) cw))
                           ((or (eq? op '%return) (eq? op '%ret) (eq? op '%raise) (eq? op '%tail-call-closure)
                                (memq op '(%direct-call %c-call %call-foreign %call-indirect
                                            %cmp %raw-cmp %test %add %raw-add %sub %raw-sub
                                            %imul %raw-mul %neg %inc %bit-and %bit-or %bit-xor
                                            %shl %shr %sar %cqo %idiv %udiv %urem
                                            %add-overflow %sub-overflow %mul-overflow)))
                            (wloop cw))
                           ((memq op '(%jump %direct-jump))
                            (let ((hit (and (pair? (cdr inst)) (assq (cadr inst) lbl-idx))))
                              (if hit
                                  (wloop (cons (cdr hit) cw))
                                  (set-car! ok-box #f))))
                           ((memq op '(%jump-cond %jump-if-false %jump-if-zero %jump-if
                                       %setb %setbe %seta %setae %set-boolean
                                       %inline-asm %raw-asm))
                            (set-car! ok-box #f))
                           (else
                            (scan (+ k 1) cw))))))))))))
    (car ok-box)))

(define (lir-fsa-slot-is-read? insts off)
  (let ((hi (+ off 8)))
    (let loop ((xs insts))
      (and (pair? xs)
           (let ((inst (car xs)))
             (or (let ((lr (lir-dse-rsp-load-range inst)))
                   (cond
                     ((eq? lr 'unknown) #t)
                     ((pair? lr) (and (< (car lr) hi) (> (cdr lr) off)))
                     (else #f)))
                 (loop (cdr xs))))))))

(define (lir-fsa-prune-dead-addr-ops insts global-slots)
  (if (or (null? insts) (> (length insts) 12000))
      insts
      (let* ((n (length insts))
             (ivec (%lir-make-filled-vector n '()))
             (lbl-box (cons '() '())))
        (let init ((xs insts) (i 0))
          (if (pair? xs)
              (let ((inst (car xs)))
                (vector-set! ivec i inst)
                (if (and (lir-label-inst? inst) (pair? (cdr inst)))
                    (set-car! lbl-box (cons (cons (cadr inst) i) (car lbl-box))))
                (init (cdr xs) (+ i 1)))))
        (let* ((lbl-idx (car lbl-box))
               (avec (cdr (lir-regalloc-compute-masks-pair ivec n lbl-idx)))
               (chg1 (cons #f '()))
               (p1
                (let loop ((i 0) (acc '()))
                  (if (>= i n)
                      (if (car chg1) (reverse acc) insts)
                      (let* ((inst (vector-ref ivec i))
                             (op (and (pair? inst) (car inst))))
                        (cond
                          ((and (eq? op '%load) (= (length inst) 4)
                                (eq? (caddr inst) '%sp) (integer? (cadddr inst))
                                (assv (cadddr inst) global-slots)
                                (lir-fsa-gpr? (cadr inst))
                                (lir-fold-gpr-dead-after? ivec avec n lbl-idx i (cadr inst)))
                           (set-car! chg1 #t)
                           (loop (+ i 1) acc))
                          ((and (eq? op '%load-typed) (= (length inst) 5)
                                (lir-fsa-ptr-ty? (cadr inst))
                                (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4))
                                (assv (list-ref inst 4) global-slots)
                                (lir-fsa-gpr? (caddr inst))
                                (lir-fold-gpr-dead-after? ivec avec n lbl-idx i (caddr inst)))
                           (set-car! chg1 #t)
                           (loop (+ i 1) acc))
                          (else
                           (loop (+ i 1) (cons inst acc)))))))))
          (let* ((dead-slots
                  (let flt ((gs global-slots) (d '()))
                    (if (null? gs)
                        d
                        (if (lir-fsa-slot-is-read? p1 (caar gs))
                            (flt (cdr gs) d)
                            (flt (cdr gs) (cons (caar gs) d))))))
                 (p2
                  (if (null? dead-slots)
                      p1
                      (let loop ((xs p1) (acc '()))
                        (if (null? xs)
                            (reverse acc)
                            (let* ((inst (car xs))
                                   (op (and (pair? inst) (car inst))))
                              (if (or (and (eq? op '%store) (= (length inst) 4)
                                           (eq? (cadr inst) '%sp) (memv (caddr inst) dead-slots))
                                      (and (eq? op '%store-typed) (= (length inst) 5)
                                           (lir-fsa-ptr-ty? (cadr inst))
                                           (eq? (caddr inst) '%sp) (memv (cadddr inst) dead-slots)))
                                  (loop (cdr xs) acc)
                                  (loop (cdr xs) (cons inst acc)))))))))
            (let* ((n2 (length p2))
                   (ivec2 (%lir-make-filled-vector n2 '()))
                   (lbl-box2 (cons '() '())))
              (let init2 ((xs p2) (i 0))
                (if (pair? xs)
                    (let ((inst (car xs)))
                      (vector-set! ivec2 i inst)
                      (if (and (lir-label-inst? inst) (pair? (cdr inst)))
                          (set-car! lbl-box2 (cons (cons (cadr inst) i) (car lbl-box2))))
                      (init2 (cdr xs) (+ i 1)))))
              (let* ((lbl-idx2 (car lbl-box2))
                     (avec2 (cdr (lir-regalloc-compute-masks-pair ivec2 n2 lbl-idx2)))
                     (chg3 (cons #f '()))
                     (p3
                      (let loop ((i 0) (acc '()))
                        (if (>= i n2)
                            (if (car chg3) (reverse acc) p2)
                            (let ((i0 (vector-ref ivec2 i)))
                              (if (and (pair? i0) (eq? (car i0) '%mov) (= (length i0) 3)
                                       (eq? (caddr i0) '%sp) (lir-fsa-gpr? (cadr i0)))
                                  (let* ((r (cadr i0))
                                         (sp1 (lir-regalloc-skip-locs-idx ivec2 n2 (+ i 1)))
                                         (k1 (car sp1))
                                         (i1 (and (< k1 n2) (vector-ref ivec2 k1))))
                                    (cond
                                      ((and i1 (pair? i1)
                                            (memq (car i1) '(%add %sub %raw-add %raw-sub))
                                            (= (length i1) 3)
                                            (eq? (cadr i1) r)
                                            (integer? (caddr i1))
                                            (lir-fold-gpr-dead-after? ivec2 avec2 n2 lbl-idx2 k1 r)
                                            (lir-fsa-flags-dead-after? ivec2 n2 lbl-idx2 (+ k1 1)))
                                       (set-car! chg3 #t)
                                       (loop (+ k1 1) (append (reverse (cdr sp1)) acc)))
                                      ((lir-fold-gpr-dead-after? ivec2 avec2 n2 lbl-idx2 i r)
                                       (set-car! chg3 #t)
                                       (loop (+ i 1) acc))
                                      (else
                                       (loop (+ i 1) (cons i0 acc)))))
                                  (loop (+ i 1) (cons i0 acc))))))))
                p3)))))))

(define (lir-fold-local-stack-addr-derefs-fn fn-form)
  (if (or (not (and (pair? fn-form) (eq? (car fn-form) '%lir-function)))
          (not (lir-decl-c99-mode fn-form (car *lir-c99-mode*))))
      fn-form
      (lir-with-fn-c99-mode
       fn-form
       (lambda ()
         (let* ((fn-sym (cadr fn-form))
                (body-cl (assq 'body (cddr fn-form))))
           (if (not body-cl)
               fn-form
               (let ((insts (cdr body-cl)))
                 (if (or (null? insts)
                         (> (length insts) 12000)
                         (lir-has-nested-blocks? insts))
                     fn-form
                     (let ((info (lir-fsa-analyze-fn insts)))
                       (if (or (not info) (and (not (car info)) (null? (cdr info))))
                           fn-form
                           (let* ((global-slots (cdr info))
                                  (b1 (lir-fsa-rewrite-body insts global-slots)))
                             (if (eq? b1 insts)
                                 fn-form
                                 (let* ((b2 (lir-fsa-prune-dead-addr-ops b1 global-slots))
                                        (b3 (%c99-local-addr-declarative-window b2)))
                                   (cons '%lir-function
                                         (cons fn-sym
                                               (lir-strip-slot-types-clauses
                                                (map (lambda (c)
                                                       (if (and (pair? c) (eq? (car c) 'body))
                                                           (cons 'body b3)
                                                           c))
                                                     (cddr fn-form))))))))))))))))))

(define (lir-fold-local-stack-addr-derefs ir)
  (if (not (and (pair? ir) (eq? (car ir) '%lir-program)))
      ir
      (let ((fns-cl (assq '%lir-functions (cdr ir))))
        (if (not fns-cl)
            ir
            (let* ((funcs (cdr fns-cl))
                   (new-funcs (%lir-map-keep-eq lir-fold-local-stack-addr-derefs-fn funcs)))
              (if (eq? new-funcs funcs)
                  ir
                  (cons '%lir-program
                        (map (lambda (c)
                               (if (and (pair? c) (eq? (car c) '%lir-functions))
                                   (cons '%lir-functions new-funcs)
                                   c))
                             (cdr ir)))))))))

;;; -----------------------------------------------------------------------
;;; Declarative C99 Local Stack Addr Window Rules (#1396)
;;; Strictly :c99-only #t so Scheme codegen remains 0 diff.
;;; -----------------------------------------------------------------------
(define *sym-save-133d2* (car *symbol-counter*))

(define-lir-picopass rule-c99-local-addr-self-lea-load
  :target 'lir :c99-only #t :liveness-guard #t :reads '(%lea-stack %load) :writes '(%load)
  (InstWindow
    (((%lea-stack ,r1 ,off) (%load ,r2 ,r3 0) . ,rest)
     (guard (and (equal? r1 r3) (equal? r1 r2) (lir-fsa-gpr? r1) (integer? off)))
     (cons (list '%load r1 '%sp off) rest))))

(define-lir-picopass rule-c99-local-addr-dead-mov
  :target 'lir :c99-only #t :liveness-guard #t :reads '(%mov) :writes '(%mov)
  (InstWindow
    (((%mov ,r1 ,s1) (%mov ,r2 ,s2) . ,rest)
     (guard (and (equal? r1 r2) (lir-fsa-gpr? r1)
                 (not (equal? s2 r1))
                 (not (and (pair? s2) (memq r1 s2)))))
     (cons (list '%mov r1 s2) rest))))

(define-pass %c99-local-addr-declarative-window : L_lir_core (ir) -> L_lir_core ()
  (fuse-window-rules
    rule-c99-local-addr-self-lea-load
    rule-c99-local-addr-dead-mov))

(set-car! *symbol-counter* *sym-save-133d2*)

