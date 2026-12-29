;;; =======================================================================
;;; Pass 132b2: C99 Local Struct Scalar Replacement of Aggregates (SRA)
;;; Conforms to DSN-33-12 / DSN-33-13 & Issue #1298 (Phase O2)
;;; Promotes non-escaping, non-overlapping C99 local struct scalar fields
;;; into registers (including hot leaf-loop callee-saved promotion).
;;; Strictly Fail-Closed on: &s / &s.f escapes, union/type-pun overlaps,
;;; bitfield overlaps, setjmp/returns-twice, volatile/%memory-fence,
;;; %inline-asm/%raw-asm, %c-alloca, %c-atomic-*, and non-constant memcpy.
;;; =======================================================================

;; stats vector: #(functions-transformed fields-promoted base-folds)
(define *c99-sra-stats* (make-vector 3 0))

(define (reset-c99-sra-stats!)
  (vector-set! *c99-sra-stats* 0 0)
  (vector-set! *c99-sra-stats* 1 0)
  (vector-set! *c99-sra-stats* 2 0)
  #t)

(define (c99-sra-stats)
  (list (cons 'functions-transformed (vector-ref *c99-sra-stats* 0))
        (cons 'fields-promoted (vector-ref *c99-sra-stats* 1))
        (cons 'base-folds (vector-ref *c99-sra-stats* 2))))

(define (%c99-sra-stat-inc! idx n)
  (vector-set! *c99-sra-stats* idx (+ (vector-ref *c99-sra-stats* idx) n)))

;;; -----------------------------------------------------------------------
;;; 1. Fail-Closed Whole-Function Guards & Loop Range Detection (Femto)
;;; -----------------------------------------------------------------------

(define (%c99-sra-unsafe-body? insts)
  (or (%c99-m2r-managed-or-unsafe-body? insts)
      (braun-cfg-has-returns-twice? (list (cons 'blocks (list (cons 'entry insts)))))
      (let loop ((xs insts))
        (and (pair? xs)
             (let ((inst (car xs)))
               (or (and (pair? inst)
                        (memq (car inst) '(%raw-asm %inline-asm %memory-fence
                                           %c-alloca %c-sp-adjust %block)))
                   (loop (cdr xs))))))))

(define (%c99-sra-collect-loop-ranges ivec n)
  ;; Collect backward-branch ranges (target-idx . branch-idx) in a single pass.
  (let ((lbls-box (cons '() '()))
        (ranges-box (cons '() '())))
    (let pass1 ((i 0))
      (if (< i n)
          (let ((inst (vector-ref ivec i)))
            (if (and (lir-label-inst? inst) (pair? (cdr inst)))
                (set-car! lbls-box (cons (cons (cadr inst) i) (car lbls-box))))
            (pass1 (+ i 1)))))
    (let pass2 ((i 0))
      (if (< i n)
          (let ((inst (vector-ref ivec i)))
            (if (and (pair? inst)
                     (memq (car inst) '(%jump %direct-jump %jump-cond %jump-if-zero %jump-if-false %jump-if)))
                (let* ((t1 (case (car inst)
                             ((%jump %direct-jump %jump-if-zero) (and (pair? (cdr inst)) (cadr inst)))
                             ((%jump-cond %jump-if-false %jump-if) (and (pair? (cdr inst)) (pair? (cddr inst)) (caddr inst)))
                             (else #f)))
                       (hit (and (symbol? t1) (assq t1 (car lbls-box)))))
                  (if (and hit (< (cdr hit) i))
                      (set-car! ranges-box (cons (cons (cdr hit) i) (car ranges-box))))))
            (pass2 (+ i 1)))))
    (car ranges-box)))

(define (%c99-sra-idx-in-loop? idx ranges)
  (let loop ((rs ranges))
    (and (pair? rs)
         (or (and (>= idx (caar rs)) (<= idx (cdar rs)))
             (loop (cdr rs))))))

;;; -----------------------------------------------------------------------
;;; 2. Safe Straight-Line Local Base Folding
;;; Folds (%mov r %sp) (%add r base-off) consumed ONLY by (%load-typed ty dst r foff)
;;; / (%store-typed ty r foff src) / (%load dst r foff) / (%store r foff src)
;;; before r is overwritten (and without leaking r).
;;; -----------------------------------------------------------------------

(define (%c99-sra-rewrite-base-mem inst r base-off)
  ;; Returns rewritten inst if inst ONLY uses r as base of a typed/plain load or store.
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((and (eq? op '%load-typed) (= (length inst) 5)
                (eq? (list-ref inst 3) r) (integer? (list-ref inst 4))
                (not (eq? (list-ref inst 2) r)))
           (list '%load-typed (list-ref inst 1) (list-ref inst 2) '%sp
                 (+ base-off (list-ref inst 4))))
          ((and (eq? op '%store-typed) (= (length inst) 5)
                (eq? (list-ref inst 2) r) (integer? (list-ref inst 3))
                (not (eq? (list-ref inst 4) r)))
           (list '%store-typed (list-ref inst 1) '%sp
                 (+ base-off (list-ref inst 3)) (list-ref inst 4)))
          ((and (eq? op '%load) (= (length inst) 4)
                (eq? (list-ref inst 2) r) (integer? (list-ref inst 3))
                (not (eq? (list-ref inst 1) r)))
           (list '%load (list-ref inst 1) '%sp (+ base-off (list-ref inst 3))))
          ((and (eq? op '%store) (= (length inst) 4)
                (eq? (list-ref inst 1) r) (integer? (list-ref inst 2))
                (not (eq? (list-ref inst 3) r)))
           (list '%store '%sp (+ base-off (list-ref inst 2)) (list-ref inst 3)))
          (else #f)))))

(define (%c99-sra-fold-local-bases insts)
  (let loop ((xs insts) (acc '()) (folds 0))
    (if (null? xs)
        (cons (reverse acc) folds)
        (let ((i1 (car xs))
              (i2 (and (pair? (cdr xs)) (cadr xs))))
          (if (and (pair? i1) (eq? (car i1) '%mov) (= (length i1) 3)
                   (eq? (list-ref i1 2) '%sp) (%c99-m2r-reg? (list-ref i1 1))
                   (not (eq? (list-ref i1 1) '%sp))
                   i2 (pair? i2) (eq? (car i2) '%add) (= (length i2) 3)
                   (eq? (list-ref i2 1) (list-ref i1 1))
                   (integer? (list-ref i2 2)) (< (list-ref i2 2) 0))
              (let ((r (list-ref i1 1))
                    (base-off (list-ref i2 2)))
                ;; Look ahead strictly until r is redefined (must overwrite cleanly before branch/label/call)
                (let scan ((rem (cddr xs)) (rew '()) (uses 0) (fuel 64))
                  (cond
                    ((or (null? rem) (<= fuel 0))
                     (loop (cdr xs) (cons i1 acc) folds))
                    (else
                     (let* ((inst (car rem))
                            (rm (%c99-sra-rewrite-base-mem inst r base-off)))
                       (cond
                         (rm
                          (scan (cdr rem) (cons rm rew) (+ uses 1) (- fuel 1)))
                         ;; If r is overwritten directly (e.g. %mov r ... or %load ... r ...) without reading r, fold commits!
                         ((and (> uses 0)
                               (pair? inst)
                               (or (and (eq? (car inst) '%mov) (= (length inst) 3)
                                        (eq? (list-ref inst 1) r)
                                        (not (%c99-m2r-tree-has? (list-ref inst 2) r)))
                                   (and (eq? (car inst) '%load-typed) (= (length inst) 5)
                                        (eq? (list-ref inst 2) r)
                                        (not (%c99-m2r-tree-has? (list-ref inst 3) r)))
                                   (and (eq? (car inst) '%load) (= (length inst) 4)
                                        (eq? (list-ref inst 1) r)
                                        (not (%c99-m2r-tree-has? (list-ref inst 2) r)))))
                          (loop (cdr rem)
                                (cons inst (append rew acc))
                                (+ folds uses)))
                         ;; Any other mention of r, or control-flow boundary -> abort folding safely
                         ((or (not (pair? inst))
                              (lir-label-inst? inst)
                              (lir-inst-terminates-block? inst)
                              (%c99-m2r-call-inst? inst)
                              (%c99-m2r-tree-has? inst r))
                          (loop (cdr xs) (cons i1 acc) folds))
                         (else
                          (scan (cdr rem) (cons inst rew) uses (- fuel 1)))))))))
              (loop (cdr xs) (cons i1 acc) folds))))))

;;; -----------------------------------------------------------------------
;;; 3. Non-Escaping Non-Overlapping Field Promotion (Femto + Pico)
;;; -----------------------------------------------------------------------

(define (%c99-sra-sort-candidates xs)
  ;; Insertion sort descending by score (cdr entry)
  (let loop ((rem xs) (sorted '()))
    (if (null? rem)
        sorted
        (let ((item (car rem)))
          (let ins ((s sorted) (acc '()))
            (if (or (null? s) (>= (cdr item) (cdar s)))
                (loop (cdr rem) (append (reverse acc) (cons item s)))
                (ins (cdr s) (cons (car s) acc))))))))

(define (%c99-sra-find-field-candidates insts ivec n loop-ranges scratch-pool callee-pool has-call?)
  (let ((stats-box (cons '() '()))
        (escaped-offs-box (cons '() '()))
        (min-off-box (cons 0 '()))
        (bad-box (cons #f '())))
    (define (record-acc! off width kind is-load? in-loop?)
      (if (< off (car min-off-box)) (set-car! min-off-box off))
      (let ((cur (assv off (car stats-box)))
            (wgt (if in-loop? 8 1)))
        (if cur
            (let ((rec (cdr cur)))
              ;; rec = #(width loads stores l-kinds s-kinds score in-loop?)
              (if (or (not (= (vector-ref rec 0) width))
                      (memq kind '(f32 f64)))
                  (vector-set! rec 0 -1))
              (vector-set! rec 5 (+ (vector-ref rec 5) wgt))
              (if in-loop? (vector-set! rec 6 #t))
              (if is-load?
                  (begin
                    (vector-set! rec 1 (+ (vector-ref rec 1) 1))
                    (if (not (memq kind (vector-ref rec 3)))
                        (vector-set! rec 3 (cons kind (vector-ref rec 3)))))
                  (begin
                    (vector-set! rec 2 (+ (vector-ref rec 2) 1))
                    (if (not (memq kind (vector-ref rec 4)))
                        (vector-set! rec 4 (cons kind (vector-ref rec 4)))))))
            (let ((init-w (if (memq kind '(f32 f64)) -1 width)))
              (set-car! stats-box
                        (cons (cons off
                                    (vector init-w
                                            (if is-load? 1 0)
                                            (if is-load? 0 1)
                                            (if is-load? (list kind) '())
                                            (if is-load? '() (list kind))
                                            wgt
                                            in-loop?))
                              (car stats-box)))))))
    ;; Scan all instructions for %sp escapes and typed/plain [%sp + off] accesses
    (let scan ((xs insts) (idx 0))
      (if (and (pair? xs) (not (car bad-box)))
          (let ((inst (car xs))
                (nxt (and (pair? (cdr xs)) (cadr xs)))
                (in-loop? (%c99-sra-idx-in-loop? idx loop-ranges)))
            (let ((lea-off (%c99-m2r-rsp-lea-offset inst nxt)))
              (if lea-off
                  (begin
                    (if (< lea-off (car min-off-box)) (set-car! min-off-box lea-off))
                    (if (not (memv lea-off (car escaped-offs-box)))
                        (set-car! escaped-offs-box (cons lea-off (car escaped-offs-box))))
                    (scan (cddr xs) (+ idx 2)))
                  (let ((ld (%c99-m2r-match-rsp-load inst))
                        (st (%c99-m2r-match-rsp-store inst)))
                    (cond
                      (ld
                       (if (< (cadr ld) 0)
                           (record-acc! (cadr ld) (caddr ld) (cadddr ld) #t in-loop?)
                           (set-car! bad-box #t)))
                      (st
                       (if (< (car st) 0)
                           (record-acc! (car st) (cadr st) (caddr st) #f in-loop?)
                           (set-car! bad-box #t)))
                      ((%c99-m2r-tree-has? inst '%sp)
                       (set-car! bad-box #t)))
                    (scan (cdr xs) (+ idx 1))))))))
    (if (car bad-box)
        (cons '() 0)
        (let* ((stats (car stats-box))
               (escaped-offs (car escaped-offs-box))
               (esc-min (and (pair? escaped-offs)
                             (let ml ((es (cdr escaped-offs)) (m (car escaped-offs)))
                               (if (null? es) m (ml (cdr es) (min m (car es)))))))
               ;; Outgoing stack arguments before calls must never be promoted
               (unsafe-offs
                (let sc ((xs insts) (window '()) (acc '()))
                  (if (null? xs)
                      acc
                      (let ((inst (car xs)))
                        (cond
                          ((%c99-m2r-call-inst? inst)
                           (let* ((sh (and (pair? (cdr inst)) (pair? (cddr inst))
                                           (integer? (caddr inst)) (caddr inst)))
                                  (run (if (and sh (> sh 0))
                                           (let rl ((off (- 0 sh)) (r '()))
                                             (if (and (< off 0) (memv off window))
                                                 (rl (+ off 8) (cons off r))
                                                 r))
                                           '())))
                             (sc (cdr xs) '() (append run acc))))
                          ((or (not (pair? inst)) (lir-label-inst? inst) (lir-inst-terminates-block? inst))
                           (sc (cdr xs) '() acc))
                          (else
                           (let ((st (%c99-m2r-match-rsp-store inst)))
                             (sc (cdr xs)
                                 (if (and st (< (car st) 0))
                                     (cons (* 8 (quotient (car st) 8)) window)
                                     window)
                                 acc))))))))
               (eligible
                (let eloop ((xs stats) (acc '()))
                  (if (null? xs)
                      acc
                      (let* ((off (caar xs))
                             (rec (cdar xs))
                             (w (vector-ref rec 0))
                             (lds (vector-ref rec 1))
                             (sts (vector-ref rec 2))
                             (l-kinds (vector-ref rec 3))
                             (s-kinds (vector-ref rec 4))
                             (score (vector-ref rec 5))
                             (in-loop? (vector-ref rec 6))
                             (hi (+ off (if (> w 0) w 8)))
                             (escaped?
                              (and esc-min
                                   (or (> hi esc-min)
                                       (memv off escaped-offs))))
                             (overlaps?
                              (let chk ((ys stats))
                                (if (null? ys)
                                    #f
                                    (let* ((o2 (caar ys))
                                           (r2 (cdar ys))
                                           (w2 (let ((rw (vector-ref r2 0))) (if (> rw 0) rw 8))))
                                      (if (and (not (= o2 off))
                                               (%c99-m2r-intervals-overlap? off hi o2 (+ o2 w2)))
                                          #t
                                          (chk (cdr ys))))))))
                        (if (and (> w 0)
                                 (not (memv off unsafe-offs))
                                 (not escaped?)
                                 (not overlaps?)
                                 (> lds 0)
                                 (> sts 0)
                                 (= (length l-kinds) 1)
                                 in-loop?)
                            (let ((lk (%c99-m2r-canon-int-kind (car l-kinds)))
                                  (all-compat-stores?
                                   (let cl ((sks s-kinds))
                                     (or (null? sks)
                                         (and (%c99-m2r-canon-int-kind (car sks))
                                              (= (%c99-m2r-type-width (car sks)) w)
                                              (cl (cdr sks)))))))
                              (if (and lk all-compat-stores?)
                                  (eloop (cdr xs) (cons (cons (list off lk w) score) acc))
                                  (eloop (cdr xs) acc)))
                            (eloop (cdr xs) acc))))))
               (ranked (%c99-sra-sort-candidates eligible))
               ;; Compute safe 8-byte aligned base for callee-saved save slots below min-off
               (base-save-off
                (let* ((m (- (car min-off-box) 8))
                       (r (modulo (- 0 m) 8)))
                  (if (= r 0) m (- m (- 8 r))))))
          ;; Assign scratch registers first (leaf only), then callee-saved with dedicated save slots
          (let assign ((cs ranked) (sps (if has-call? '() scratch-pool))
                       (cps (if has-call? '() callee-pool))
                       (next-save base-save-off)
                       (res '()))
            (if (null? cs)
                (cons (reverse res) next-save)
                (let* ((off (caaar cs))
                       (kind (cadar (car cs)))
                       (score (cdar cs)))
                  (cond
                    ((pair? sps)
                     (assign (cdr cs) (cdr sps) cps next-save
                             (cons (list off (car sps) kind #f) res)))
                    ((and (pair? cps) (>= score 8) (> next-save -1024))
                     (assign (cdr cs) sps (cdr cps) (- next-save 8)
                             (cons (list off (car cps) kind next-save) res)))
                    (else
                     (assign (cdr cs) sps cps next-save res))))))))))

(define (%c99-sra-promote-body raw-insts)
  (if (or (not (pair? raw-insts))
          (not (car *lir-c99-mode*))
          (%c99-sra-unsafe-body? raw-insts))
      raw-insts
      (let* ((fold-res (%c99-sra-fold-local-bases raw-insts))
             (insts (car fold-res))
             (base-folds (cdr fold-res))
             (n (length insts))
             (ivec (list->vector insts))
             (has-call?
              (let loop ((xs insts))
                (and (pair? xs) (or (%c99-m2r-call-inst? (car xs)) (loop (cdr xs))))))
             (loop-ranges (%c99-sra-collect-loop-ranges ivec n)))
        (if (> base-folds 0)
            (%c99-sra-stat-inc! 2 base-folds))
        (if (or has-call? (null? loop-ranges))
            insts
            (let* ((scratch-pool (%c99-m2r-free-scratch-pool insts))
                   (callee-pool (%c99-m2r-free-callee-pool insts))
                   (plan (if (and (null? scratch-pool) (null? callee-pool))
                             (cons '() 0)
                             (%c99-sra-find-field-candidates insts ivec n loop-ranges scratch-pool callee-pool has-call?)))
                   (slot-map (car plan)))
              (if (null? slot-map)
                  insts
                  (let* ((callee-saves
                          (let cl ((sm slot-map) (acc '()))
                            (if (null? sm)
                                (reverse acc)
                                (let ((save-off (list-ref (car sm) 3)))
                                  (if save-off
                                      (cl (cdr sm) (cons (list '%store '%sp save-off (cadar sm)) acc))
                                      (cl (cdr sm) acc))))))
                         (callee-restores
                          (let cl ((sm slot-map) (acc '()))
                            (if (null? sm)
                                acc
                                (let ((save-off (list-ref (car sm) 3)))
                                  (if save-off
                                      (cl (cdr sm) (cons (list '%load (cadar sm) '%sp save-off) acc))
                                      (cl (cdr sm) acc))))))
                         (rewritten
                          (let loop ((xs insts) (acc '()))
                            (if (null? xs)
                                (reverse acc)
                                (let* ((inst (car xs))
                                       (ld (%c99-m2r-match-rsp-load inst))
                                       (st (%c99-m2r-match-rsp-store inst)))
                                  (cond
                                    ((and (pair? inst) (memq (car inst) '(%return %ret))
                                          (pair? callee-restores))
                                     (loop (cdr xs)
                                           (cons inst (append callee-restores acc))))
                                    ((and ld (assv (cadr ld) slot-map))
                                     => (lambda (slot)
                                          (let ((dst (car ld))
                                                (preg (cadr slot)))
                                            (loop (cdr xs)
                                                  (if (eq? dst preg)
                                                      acc
                                                      (cons (list '%mov dst preg) acc))))))
                                    ((and st (assv (car st) slot-map))
                                     => (lambda (slot)
                                          (let* ((preg (cadr slot))
                                                 (kind (caddr slot))
                                                 (src (cadddr st))
                                                 (new-inst
                                                  (cond
                                                    ((integer? src)
                                                     (list '%mov preg (%c99-m2r-norm-int kind src)))
                                                    ((eq? kind 'i64)
                                                     (if (eq? preg src) #f (list '%mov preg src)))
                                                    ((memq kind '(i8 i16 i32))
                                                     (list '%sext kind preg src))
                                                    (else
                                                     (list '%zext kind preg src)))))
                                            (loop (cdr xs)
                                                  (if new-inst (cons new-inst acc) acc)))))
                                    (else
                                     (loop (cdr xs) (cons inst acc)))))))))
                    (%c99-sra-stat-inc! 0 1)
                    (%c99-sra-stat-inc! 1 (length slot-map))
                    (if (null? callee-saves)
                        rewritten
                        (append callee-saves rewritten)))))))))

(define (c99-sra-optimize ir)
  (if (not (car *lir-c99-mode*))
      ir
      (letrec ((tx (lambda (form)
                     (cond
                       ((not (pair? form)) form)
                       ((eq? (car form) '%lir-program)
                        (cons '%lir-program (map tx (cdr form))))
                       ((eq? (car form) '%lir-functions)
                        (cons '%lir-functions (map tx (cdr form))))
                       ((memq (car form) '(%lir-function %lir-main))
                        (let ((nr (map (lambda (sub)
                                         (if (and (pair? sub) (eq? (car sub) 'body))
                                             (let* ((ob (cdr sub))
                                                    (nb (%c99-sra-promote-body ob)))
                                               (if (eq? nb ob) sub (cons 'body nb)))
                                             sub))
                                       (cdr form))))
                          (if (equal? nr (cdr form)) form (cons (car form) nr))))
                       (else form)))))
        (tx ir))))

;;; -----------------------------------------------------------------------
;;; 4. Declarative Femtopass & Picopass Descriptors (Issue #1298 / Phase O2)
;;; -----------------------------------------------------------------------
;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o2-sym-save-132b2* (car *symbol-counter*))

(define-femtopass femto-c99-sra-field-access
  :reads '() :writes '()
  (Inst : () -> (field-access)
    ((%load-typed ,ty ,dst %sp ,off) 'rsp-field-load)
    ((%store-typed ,ty %sp ,off ,src) 'rsp-field-store)
    (,x 'other)))

(define-picopass rule-c99-sra-fold-base-load
  :reads '(%mov %add %load-typed) :writes '(%load-typed)
  (InstWindow
    (((%mov ,r %sp) (%add ,r2 ,base) (%load-typed ,ty ,dst ,r3 ,foff) . ,rest)
     (guard (and (equal? r r2) (equal? r r3) (integer? base) (integer? foff)))
     (cons (list '%load-typed ty dst '%sp (+ base foff)) rest))))

(set-car! *symbol-counter* *o2-sym-save-132b2*)
