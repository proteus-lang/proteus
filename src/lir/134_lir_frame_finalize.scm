;;; =======================================================================
;;; Proteus Compiler Pass 134: Virtual FrameIndex Abstraction &
;;; Single-Pass Canonical Frame Finalization (Issue #1280)
;;; Conforms to DSN-33-13 & DSN-33-42.
;;; Replaces scattered raw-offset stack compaction/coloring & call-shift
;;; mutation in 133_lir_peephole.scm with one deterministic finalizer:
;;;   Region A (fixed/escaped): [-escaped-end, 0)
;;;   Region B (colored locals/spills): [-local-end, -escaped-end)
;;;   Region C (outgoing call stack args): strictly below Region A/B
;;; Self-hosting constraints:
;;;   - Zero mutable local set! (use cons boxes + set-car! / set-cdr!)
;;;   - Binary + and * only; no first-class car/cdr; no dotted variadics.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. FrameObject & FrameLayout Constructors / Accessors
;;; -----------------------------------------------------------------------

(define (lir-make-frame-obj id kind size align escaped?)
  (list id kind size align (if escaped? #t #f)))

(define (lir-make-typed-frame-obj id kind size align escaped? mty flags)
  (if (and mty (symbol? mty))
      (if (pair? flags)
          (list id kind size align (if escaped? #t #f) mty flags)
          (list id kind size align (if escaped? #t #f) mty))
      (list id kind size align (if escaped? #t #f))))

(define (lir-func-slot-types fn)
  (if (and (pair? fn) (memq (car fn) '(%lir-function %lir-main)))
      (let* ((tail (if (eq? (car fn) '%lir-function) (cddr fn) (cdr fn)))
             (cl (assq 'slot-types tail)))
        (if (and (pair? cl) (pair? (cdr cl)) (list? (cadr cl)))
            (cadr cl)
            '()))
      '()))

(define (lir-frame-obj-id obj) (car obj))
(define (lir-frame-obj-kind obj) (cadr obj))
(define (lir-frame-obj-size obj) (caddr obj))
(define (lir-frame-obj-align obj) (cadddr obj))
(define (lir-frame-obj-escaped? obj) (car (cddddr obj)))

(define (lir-func-frame-objects fn)
  (if (and (pair? fn) (memq (car fn) '(%lir-function %lir-main)))
      (let* ((tail (if (eq? (car fn) '%lir-function) (cddr fn) (cdr fn)))
             (cl (assq 'frame-objects tail)))
        (if (and (pair? cl) (pair? (cdr cl)) (list? (cadr cl)))
            (cadr cl)
            '()))
      '()))

(define (lir-func-frame-layout fn)
  (if (and (pair? fn) (memq (car fn) '(%lir-function %lir-main)))
      (let* ((tail (if (eq? (car fn) '%lir-function) (cddr fn) (cdr fn)))
             (cl (assq 'frame-layout tail)))
        (if (and (pair? cl) (pair? (cdr cl)) (list? (cadr cl)))
            (cadr cl)
            #f))
      #f))

(define (lir-frame-layout-ref layout key default)
  (if (not (list? layout))
      default
      (let ((e (assq key layout)))
        (if (and (pair? e) (pair? (cdr e)))
            (cadr e)
            default))))

;;; -----------------------------------------------------------------------
;;; 2. Alignment & Numeric Helpers
;;; -----------------------------------------------------------------------

(define (lir-ff-align-up n a)
  (if (<= a 1)
      n
      (let ((rem (modulo n a)))
        (if (= rem 0) n (+ n (- a rem))))))

(define (lir-ff-floor8 n)
  (- n (modulo n 8)))

(define (lir-ff-floor-align n a)
  (if (<= a 1)
      n
      (let ((rem (modulo n a)))
        (if (= rem 0) n (- n rem)))))

(define (lir-ff-call-shift-from-neg need-neg)
  ;; SysV x86-64: caller enters with rsp % 16 == 8; non-alloca sub rsp, shift
  ;; requires shift % 16 == 8 so callee entry after `call` has rsp % 16 == 8.
  (let* ((nn (max 16 need-neg))
         (rem16 (modulo nn 16)))
    (cond
      ((= rem16 8) nn)
      ((< rem16 8) (+ (- nn rem16) 8))
      (else (+ (- nn rem16) 24)))))

;;; -----------------------------------------------------------------------
;;; 3. Virtual FrameIndex (%fi id off) Detection & Resolution
;;; -----------------------------------------------------------------------

(define (lir-ff-fi-opnd? opnd)
  (and (pair? opnd) (eq? (car opnd) '%fi) (= (length opnd) 3)
       (integer? (cadr opnd)) (integer? (caddr opnd))))

(define (lir-ff-tree-has-fi? x)
  (cond
    ((not (pair? x)) #f)
    ((eq? (car x) '%fi) #t)
    (else (or (lir-ff-tree-has-fi? (car x))
              (lir-ff-tree-has-fi? (cdr x))))))

(define (lir-ff-assign-fi-offsets frame-objs start-top)
  ;; Assigns deterministic non-overlapping offsets to Region A (escaped/fixed)
  ;; first, then Region B (non-escaped locals/spills).
  ;; Returns (alist (id . base-off) . min-off).
  (let* ((split-pair
          (let sloop ((os frame-objs) (reg-a '()) (reg-b '()))
            (if (null? os)
                (cons (reverse reg-a) (reverse reg-b))
                (let ((o (car os)))
                  (if (or (lir-frame-obj-escaped? o)
                          (memq (lir-frame-obj-kind o) '(aggregate sret va-area)))
                      (sloop (cdr os) (cons o reg-a) reg-b)
                      (sloop (cdr os) reg-a (cons o reg-b)))))))
         (place-list
          (lambda (objs cur-top map-acc)
            (let ploop ((os objs) (top cur-top) (acc map-acc))
              (if (null? os)
                  (cons acc top)
                  (let* ((o (car os))
                         (id (lir-frame-obj-id o))
                         (sz (max 8 (lir-ff-align-up (max 1 (lir-frame-obj-size o)) 8)))
                         (al (max 8 (lir-frame-obj-align o)))
                         (raw (- top sz))
                         (base (lir-ff-floor-align raw al)))
                    (ploop (cdr os) base (cons (cons id base) acc)))))))
         (ra (place-list (car split-pair) start-top '()))
         (rb (place-list (cdr split-pair) (cdr ra) (car ra))))
    (cons (reverse (car rb)) (cdr rb))))

(define (lir-ff-resolve-fi-tree x fi-map)
  (cond
    ((not (pair? x)) x)
    ((lir-ff-fi-opnd? x)
     (let ((hit (assv (cadr x) fi-map)))
       (if hit
           (list '%stack (+ (cdr hit) (caddr x)))
           x)))
    (else
     (let ((a (lir-ff-resolve-fi-tree (car x) fi-map))
           (d (lir-ff-resolve-fi-tree (cdr x) fi-map)))
       (if (and (eq? a (car x)) (eq? d (cdr x)))
           x
           (cons a d))))))

(define (lir-resolve-fi-insts insts frame-objs start-top)
  ;; Resolves all (%fi id off) operands in insts to physical (%stack phys-off).
  ;; Returns (resolved-insts . esc-end-off).
  (if (or (null? frame-objs)
          (not (lir-ff-tree-has-fi? insts)))
      (cons insts 0)
      (let* ((placed (lir-ff-assign-fi-offsets frame-objs start-top))
             (fi-map (car placed))
             (esc-min (cdr placed)))
        (cons (map (lambda (inst) (lir-ff-resolve-fi-tree inst fi-map)) insts)
              esc-min))))

;;; -----------------------------------------------------------------------
;;; 4. Instruction Feature Scans (CWE-400 O(N) Single Pass)
;;; -----------------------------------------------------------------------

(define (lir-ff-inst-is-call? inst)
  (and (pair? inst)
       (memq (car inst) '(%direct-call %c-call %call-foreign %call-indirect))))

(define (lir-ff-has-calls? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst)
                    (memq (car inst) '(%direct-call %c-call %call-foreign %call-indirect
                                       %call-closure %syscall %dispatch-consumer)))
               (loop (cdr xs)))))))

(define (lir-ff-has-alloca? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst)
                    (memq (car inst) '(%c-alloca %c-sp-adjust)))
               (loop (cdr xs)))))))

(define (lir-ff-has-inline-asm? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (let ((inst (car xs)))
           (or (and (pair? inst) (eq? (car inst) '%inline-asm))
               (loop (cdr xs)))))))

(define (lir-ff-has-rsp-mod? insts)
  (let loop ((xs insts))
    (and (pair? xs)
         (or (lir-dse-inst-modifies-rsp? (car xs))
             (loop (cdr xs))))))

(define (lir-ff-scan-min-fp-neg insts init-min)
  ;; Scans negative %fp (%rbp) stack offsets used by alloca()-bearing C99 functions
  ;; after %c99-rewrite-sp-to-fp so frame-size never under-allocates fixed locals.
  (let loop ((xs insts) (m init-min))
    (if (null? xs)
        m
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) m)
              (let ((op (car inst))
                    (off
                     (cond
                       ((and (memq (car inst) '(%store %store-byte)) (>= (length inst) 4)
                             (eq? (cadr inst) '%fp) (integer? (caddr inst)))
                        (caddr inst))
                       ((and (eq? (car inst) '%store-typed) (>= (length inst) 5)
                             (eq? (caddr inst) '%fp) (integer? (cadddr inst)))
                        (cadddr inst))
                       ((and (memq (car inst) '(%load %load-byte-zx)) (>= (length inst) 4)
                             (eq? (caddr inst) '%fp) (integer? (cadddr inst)))
                        (cadddr inst))
                       ((and (eq? (car inst) '%load-typed) (>= (length inst) 5)
                             (eq? (cadddr inst) '%fp) (integer? (list-ref inst 4)))
                        (list-ref inst 4))
                       ((and (eq? (car inst) '%vstore-128) (>= (length inst) 4)
                             (eq? (cadr inst) '%fp) (integer? (caddr inst)))
                        (caddr inst))
                       ((and (eq? (car inst) '%vload-128) (>= (length inst) 4)
                             (eq? (caddr inst) '%fp) (integer? (cadddr inst)))
                        (cadddr inst))
                       ((and (eq? (car inst) '%lea) (>= (length inst) 4)
                             (eq? (caddr inst) '%fp) (integer? (cadddr inst)))
                        (cadddr inst))
                       (else 0))))
                (loop (cdr xs) (if (< off m) off m))))))))

(define (lir-ff-scan-min-neg-and-calls insts init-min)
  ;; Returns (min-neg-off . max-call-shift).
  (let loop ((xs insts) (m init-min) (mc 0))
    (if (null? xs)
        (cons m mc)
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) m mc)
              (let* ((ld (lir-dse-rsp-load-range inst))
                     (st (lir-dse-neg-store-range inst))
                     (m1 (if (and ld (pair? ld) (< (car ld) m)) (car ld) m))
                     (m2 (if (and st (< (car st) m1)) (car st) m1))
                     (mc1 (if (and (lir-ff-inst-is-call? inst)
                                   (pair? (cddr inst))
                                   (integer? (caddr inst))
                                   (> (caddr inst) mc))
                              (caddr inst)
                              mc)))
                (loop (cdr xs) m2 mc1)))))))

(define (lir-ff-sort-desc xs)
  (let sloop ((rem xs) (acc '()))
    (if (null? rem)
        acc
        (let ((v (car rem)))
          (let ins ((ys acc) (hd '()))
            (if (or (null? ys) (> v (car ys)))
                (sloop (cdr rem) (append (reverse hd) (cons v ys)))
                (ins (cdr ys) (cons (car ys) hd))))))))

(define (lir-ff-desc-last xs default)
  (if (null? xs)
      default
      (let loop ((cur xs))
        (if (null? (cdr cur)) (car cur) (loop (cdr cur))))))

;;; -----------------------------------------------------------------------
;;; 5. Disjoint Region Remapping & Single-Pass Call-Shift Stamping
;;; -----------------------------------------------------------------------

(define (lir-ff-rewrite-and-stamp-calls insts remap esc-top optimize-calls?)
  ;; Applies slot remap to offsets strictly below esc-top and stamps every
  ;; zero-stack-arg call with a single SysV 16B-aligned shift >= local-end.
  ;; Never shrinks a call shift below any live local/spill or outgoing arg!
  (let* ((changed-map?
          (let cloop ((rm remap))
            (and (pair? rm)
                 (or (not (= (caar rm) (cdar rm)))
                     (cloop (cdr rm))))))
         (rewritten
          (if (not changed-map?)
              insts
              (map
               (lambda (inst)
                 (if (not (pair? inst))
                     inst
                     (let ((op (car inst)))
                       (cond
                         ((and (memq op '(%store %store-byte)) (>= (length inst) 4)
                               (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) esc-top))
                          (let* ((off (caddr inst))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op '%sp (+ (cdr hit) (- off sb)) (cadddr inst))
                                inst)))
                         ((and (eq? op '%store-typed) (>= (length inst) 5)
                               (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) esc-top))
                          (let* ((off (cadddr inst))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op (cadr inst) '%sp (+ (cdr hit) (- off sb)) (list-ref inst 4))
                                inst)))
                         ((and (memq op '(%load %load-byte-zx)) (>= (length inst) 4)
                               (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) esc-top))
                          (let* ((off (cadddr inst))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op (cadr inst) '%sp (+ (cdr hit) (- off sb)))
                                inst)))
                         ((and (eq? op '%load-typed) (>= (length inst) 5)
                               (eq? (cadddr inst) '%sp) (integer? (list-ref inst 4)) (< (list-ref inst 4) esc-top))
                          (let* ((off (list-ref inst 4))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op (cadr inst) (caddr inst) '%sp (+ (cdr hit) (- off sb)))
                                inst)))
                         ((and (eq? op '%vstore-128) (>= (length inst) 4)
                               (eq? (cadr inst) '%sp) (integer? (caddr inst)) (< (caddr inst) esc-top))
                          (let* ((off (caddr inst))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op '%sp (+ (cdr hit) (- off sb)) (cadddr inst))
                                inst)))
                         ((and (eq? op '%vload-128) (>= (length inst) 4)
                               (eq? (caddr inst) '%sp) (integer? (cadddr inst)) (< (cadddr inst) esc-top))
                          (let* ((off (cadddr inst))
                                 (sb (lir-ff-floor8 off))
                                 (hit (assv sb remap)))
                            (if hit
                                (list op (cadr inst) '%sp (+ (cdr hit) (- off sb)))
                                inst)))
                         (else inst)))))
               insts)))
         (min-after (car (lir-ff-scan-min-neg-and-calls rewritten esc-top)))
         (min-call-sh (lir-ff-call-shift-from-neg (- 0 min-after)))
         (stamped-box (cons #f '()))
         (final-insts
          (if (not optimize-calls?)
              rewritten
              (let bloop ((bs (lir-dse-split-blocks rewritten)) (acc '()))
                (if (null? bs)
                    (reverse acc)
                    (let* ((blk (car bs))
                           (crs (lir-dse-build-call-arg-reads-list blk)))
                      (bloop (cdr bs)
                             (append
                              (let cloop ((is blk) (cs crs) (racc '()))
                                (if (null? is)
                                    racc
                                    (let ((inst (car is))
                                          (cr (car cs)))
                                      (cloop (cdr is) (cdr cs)
                                             (cons
                                              (if (and (lir-ff-inst-is-call? inst)
                                                       (equal? cr '())
                                                       (pair? (cddr inst))
                                                       (integer? (caddr inst))
                                                       (not (= (caddr inst) min-call-sh)))
                                                  (begin
                                                    (set-car! stamped-box #t)
                                                    (cons (car inst)
                                                          (cons (cadr inst)
                                                                (cons min-call-sh (cdddr inst)))))
                                                  inst)
                                              racc)))))
                              acc))))))))
    (if (or changed-map? (car stamped-box))
        final-insts
        insts)))

;;; -----------------------------------------------------------------------
;;; 6. Interval-Coloring Region B Planner (CWE-400 Budget Bounded)
;;; -----------------------------------------------------------------------

(define *lir-ff-max-insts* 16000)
(define *lir-ff-max-slots* 512)

(define (lir-ff-color-region-b insts esc-top arg-ivs escaped-ivs)
  ;; Computes disjoint Region B slot remap via bounded interval coloring.
  ;; Returns remap alist or #f (Fail-Closed fallback to fixed offsets).
  (let* ((safe-typed-slots (lir-c99-safe-typed-int-slots insts escaped-ivs))
         (n (length insts))
         (ivec (%lir-make-filled-vector n '()))
         (lbl-idx-box (cons '() '()))
         ;; entry = (sb fst lst orig-lst first-is-store?)
         (slots-box (cons '() '()))
         (counts-box (cons '() '()))
         (slot-cnt-box (cons 0 '()))
         (ok-box (cons #t '())))
    (let init ((xs insts) (i 0))
      (if (and (pair? xs) (car ok-box))
          (let ((inst (car xs)))
            (vector-set! ivec i inst)
            (if (and (lir-label-inst? inst) (pair? (cdr inst)))
                (set-car! lbl-idx-box (cons (cons (cadr inst) i) (car lbl-idx-box))))
            (let ((ld (lir-dse-rsp-load-range inst))
                  (st (lir-dse-neg-store-range inst)))
              (cond
                ((eq? ld 'unknown) (set-car! ok-box #f))
                (ld
                 (let ((lo (car ld)) (hi (cdr ld)))
                   (if (< lo esc-top)
                       (let ((sb (lir-ff-floor8 lo)))
                         (if (or (> hi (+ sb 8)) (> hi esc-top))
                             (set-car! ok-box #f)
                             (if (not (lir-iv-overlaps? arg-ivs sb (+ sb 8)))
                                 (let ((ce (assv sb (car counts-box)))
                                       (e (assv sb (car slots-box))))
                                   (if ce
                                       (set-cdr! ce (+ (cdr ce) 1))
                                       (begin
                                         (set-car! slot-cnt-box (+ (car slot-cnt-box) 1))
                                         (if (> (car slot-cnt-box) *lir-ff-max-slots*)
                                             (set-car! ok-box #f))
                                         (set-car! counts-box (cons (cons sb 1) (car counts-box)))))
                                   (if e
                                       (begin
                                         (set-car! (cddr e) i)
                                         (set-car! (cdddr e) i))
                                       (set-car! slots-box
                                                 (cons (list sb i i i #f) (car slots-box)))))))))))
                (st
                 (let ((lo (car st)) (hi (cdr st)))
                   (if (< lo esc-top)
                       (let ((sb (lir-ff-floor8 lo)))
                         (if (or (> hi (+ sb 8)) (> hi esc-top))
                             (set-car! ok-box #f)
                             (if (not (lir-iv-overlaps? arg-ivs sb (+ sb 8)))
                                 (let* ((ce (assv sb (car counts-box)))
                                        (e (assv sb (car slots-box)))
                                        (full-kill?
                                         (and (= lo sb)
                                              (or (= hi (+ sb 8))
                                                  (assv sb safe-typed-slots)))))
                                   (if ce
                                       (set-cdr! ce (+ (cdr ce) 1))
                                       (begin
                                         (set-car! slot-cnt-box (+ (car slot-cnt-box) 1))
                                         (if (> (car slot-cnt-box) *lir-ff-max-slots*)
                                             (set-car! ok-box #f))
                                         (set-car! counts-box (cons (cons sb 1) (car counts-box)))))
                                   (if e
                                       (begin
                                         (set-car! (cddr e) i)
                                         (set-car! (cdddr e) i))
                                       (set-car! slots-box
                                                 (cons (list sb i i i full-kill?)
                                                       (car slots-box)))))))))))
                (else #f)))
            (init (cdr xs) (+ i 1)))))
    (if (or (not (car ok-box)) (null? (car slots-box)))
        #f
        (let ((slots (car slots-box))
              (lbl-idx (car lbl-idx-box)))
          (lir-extend-slot-backward-jumps!
           slots ivec n lbl-idx safe-typed-slots
           (lambda (s) (car s))
           (lambda (s) (cadr s))
           (lambda (s) (caddr s))
           (lambda (s v) (set-car! (cddr s) v))
           (lambda (s) (car (cddddr s))))
          (let* ((sorted-slots
                  (let sloop ((xs slots) (acc '()))
                    (if (null? xs)
                        acc
                        (let ((v (car xs)))
                          (let ins ((ys acc) (hd '()))
                            (if (or (null? ys)
                                    (< (cadr v) (cadr (car ys)))
                                    (and (= (cadr v) (cadr (car ys)))
                                         (> (car v) (car (car ys)))))
                                (sloop (cdr xs) (append (reverse hd) (cons v ys)))
                                (ins (cdr ys) (cons (car ys) hd))))))))
                 (color-bins-box (cons '() '()))
                 (remap-raw
                  (let cloop ((ss sorted-slots) (acc '()))
                    (if (null? ss)
                        acc
                        (let* ((s (car ss))
                               (sb (car s))
                               (fst (cadr s))
                               (lst (caddr s))
                               (chosen
                                (let pick ((c (- esc-top 8)))
                                  (if (lir-iv-overlaps? arg-ivs c (+ c 8))
                                      (pick (- c 8))
                                      (let ((bin (assv c (car color-bins-box))))
                                        (if (not bin)
                                            (begin
                                              (set-car! color-bins-box
                                                        (cons (cons c (list (cons fst lst)))
                                                              (car color-bins-box)))
                                              c)
                                            (let ((conflict?
                                                   (let chk ((ivs (cdr bin)))
                                                     (and (pair? ivs)
                                                          (or (and (<= fst (cdar ivs))
                                                                   (<= (caar ivs) lst))
                                                              (chk (cdr ivs)))))))
                                              (if conflict?
                                                  (pick (- c 8))
                                                  (begin
                                                    (set-cdr! bin (cons (cons fst lst) (cdr bin)))
                                                    c)))))))))
                          (cloop (cdr ss) (cons (cons sb chosen) acc))))))
                 (free-offs-desc
                  (lir-ff-sort-desc (map (lambda (p) (car p)) (car color-bins-box))))
                 (min-off (lir-ff-desc-last free-offs-desc 0)))
            (if (or (not (< min-off -128)) (pair? arg-ivs))
                remap-raw
                (let* ((bin-counts-box (cons '() '()))
                       (_accum
                        (for-each
                         (lambda (p)
                           (let* ((sb (car p))
                                  (c (cdr p))
                                  (ce (assv sb (car counts-box)))
                                  (sc (if ce (cdr ce) 1))
                                  (be (assv c (car bin-counts-box))))
                             (if be
                                 (set-cdr! be (+ (cdr be) sc))
                                 (set-car! bin-counts-box
                                           (cons (cons c sc) (car bin-counts-box))))))
                         remap-raw))
                       (hot-cs
                        (let hloop ((xs free-offs-desc) (acc '()))
                          (if (null? xs)
                              acc
                              (let* ((v (car xs))
                                     (ve (assv v (car bin-counts-box)))
                                     (vc (if ve (cdr ve) 0)))
                                (let ins ((ys acc) (hd '()))
                                  (if (or (null? ys)
                                          (let ((ye (assv (car ys) (car bin-counts-box))))
                                            (or (> vc (if ye (cdr ye) 0))
                                                (and (= vc (if ye (cdr ye) 0))
                                                     (> v (car ys))))))
                                      (hloop (cdr xs) (append (reverse hd) (cons v ys)))
                                      (ins (cdr ys) (cons (car ys) hd))))))))
                       (phys-offs (if (lir-ff-has-calls? insts)
                                      (reverse free-offs-desc)
                                      free-offs-desc))
                       (c->phys
                        (let mloop ((cs hot-cs) (ps phys-offs) (acc '()))
                          (if (null? cs)
                              acc
                              (mloop (cdr cs) (cdr ps)
                                     (cons (cons (car cs) (car ps)) acc))))))
                  (map (lambda (p)
                         (cons (car p) (cdr (assv (cdr p) c->phys))))
                       remap-raw))))))))

;;; -----------------------------------------------------------------------
;;; 7. Public Entrypoints: Body, Function, and Program Finalizers
;;; -----------------------------------------------------------------------

(define (lir-finalize-frame-body insts frame-objs optimize?)
  ;; Single-pass canonical frame finalizer for a C99 instruction list.
  ;; Returns (list final-insts total-size layout-alist).
  (if (or (null? insts) (lir-body-scheme-lir? insts))
      (list insts 0 #f)
      (let* ((fi-res (lir-resolve-fi-insts insts frame-objs -16))
             (base-insts (car fi-res))
             (has-alloca? (lir-ff-has-alloca? base-insts))
             (has-calls? (lir-ff-has-calls? base-insts))
             (has-asm? (lir-ff-has-inline-asm? base-insts))
             (can-opt? (and optimize?
                            (not has-alloca?)
                            (not (lir-has-nested-blocks? base-insts))
                            (<= (length base-insts) *lir-ff-max-insts*)
                            (not (lir-ff-has-rsp-mod? base-insts))))
             (escaped-ivs (if can-opt? (lir-collect-escaped-stack-ivs base-insts) 'all))
             (arg-ivs (if can-opt? (lir-collect-call-arg-ivs base-insts) 'all))
             (esc-top (if (or (not can-opt?) (eq? escaped-ivs 'all) (eq? arg-ivs 'all))
                          0
                          (lir-ff-floor8
                           (if (null? escaped-ivs)
                               0
                               (let floop ((ivs escaped-ivs) (m 0))
                                 (if (null? ivs)
                                     m
                                     (floop (cdr ivs) (min m (caar ivs)))))))))
             (remap (if (and can-opt?
                             (not (eq? escaped-ivs 'all))
                             (not (eq? arg-ivs 'all)))
                        (lir-ff-color-region-b base-insts esc-top arg-ivs escaped-ivs)
                        #f))
             (final-insts
              (if remap
                  (lir-ff-rewrite-and-stamp-calls base-insts remap esc-top #t)
                  (if (and optimize? (not has-alloca?)
                           (not (lir-has-nested-blocks? base-insts))
                           (<= (length base-insts) *lir-ff-max-insts*)
                           (not (lir-ff-has-rsp-mod? base-insts)))
                      (lir-ff-rewrite-and-stamp-calls base-insts '() esc-top #t)
                      base-insts)))
             (scan (lir-ff-scan-min-neg-and-calls final-insts esc-top))
             (min-neg (car scan))
             (max-call-sh (cdr scan))
             (min-fp (if has-alloca? (lir-ff-scan-min-fp-neg final-insts 0) 0))
             (eff-min (min min-neg min-fp))
             (local-end (max 0 (- 0 eff-min)))
             (esc-end (max 0 (- 0 esc-top)))
             (total-size (lir-ff-align-up (max 16 local-end) 16))
             (red-zone-safe? (and (not has-calls?)
                                  (not has-asm?)
                                  (not has-alloca?)
                                  (<= total-size 128)))
             (safe-shrink? (and optimize? can-opt?
                                (not (eq? escaped-ivs 'all))
                                (not (eq? arg-ivs 'all))))
             (layout (list (list 'total-size total-size)
                           (list 'local-end local-end)
                           (list 'escaped-end esc-end)
                           (list 'max-call-shift max-call-sh)
                           (list 'has-alloca? (if has-alloca? #t #f))
                           (list 'has-calls? (if has-calls? #t #f))
                           (list 'has-inline-asm? (if has-asm? #t #f))
                           (list 'red-zone-safe? (if red-zone-safe? #t #f))
                           (list 'safe-shrink? (if safe-shrink? #t #f)))))
        (list final-insts total-size layout))))

(define (lir-ff-replace-clauses clauses new-fsz new-body new-layout)
  (let loop ((cs clauses) (saw-layout? #f) (acc '()))
    (if (null? cs)
        (if saw-layout?
            (reverse acc)
            (reverse (cons (list 'frame-layout new-layout) acc)))
        (let ((c (car cs)))
          (cond
            ((not (pair? c)) (loop (cdr cs) saw-layout? (cons c acc)))
            ((eq? (car c) 'frame-size)
             (loop (cdr cs) saw-layout? (cons (list 'frame-size new-fsz) acc)))
            ((eq? (car c) 'body)
             (loop (cdr cs) saw-layout? (cons (cons 'body new-body) acc)))
            ((eq? (car c) 'frame-objects)
             ;; Strip resolved pre-finalization virtual frame objects once frozen.
             (loop (cdr cs) saw-layout? acc))
            ((eq? (car c) 'slot-types)
             ;; Strip resolved pre-finalization slot-types once frame is lowered.
             (loop (cdr cs) saw-layout? acc))
            ((eq? (car c) 'frame-layout)
             (loop (cdr cs) #t (cons (list 'frame-layout new-layout) acc)))
            (else
             (loop (cdr cs) saw-layout? (cons c acc))))))))

(define (lir-finalize-frame-fn fn optimize?)
  (cond
    ((not (lir-func? fn)) fn)
    ((not (lir-func-c99? fn)) fn)
    (else
     (let* ((prev-fn (car *lir-current-fn-sym*))
            (prev-st (car *lir-current-fn-slot-types*))
            (_set-fn (set-car! *lir-current-fn-sym* (cadr fn)))
            (_set-st (set-car! *lir-current-fn-slot-types* (%lir-fn-frozen-slot-pair fn)))
            (_inv (lir-invalidate-slot-cache!))
            (body (lir-func-body fn))
            (orig-fsz (lir-func-frame-size fn))
            (fobjs (lir-func-frame-objects fn))
            (res (guard (ex (else
                             (set-car! *lir-current-fn-sym* prev-fn)
                             (set-car! *lir-current-fn-slot-types* prev-st)
                             (lir-invalidate-slot-cache!)
                             (raise ex)))
                   (lir-finalize-frame-body body fobjs optimize?)))
            (_rst-fn (set-car! *lir-current-fn-sym* prev-fn))
            (_rst-st (set-car! *lir-current-fn-slot-types* prev-st))
            (_inv2 (lir-invalidate-slot-cache!))
            (new-body (car res))
            (calc-fsz (cadr res))
            (layout (caddr res)))
       (if (not layout)
           fn
           (let* ((safe-shrink? (lir-frame-layout-ref layout 'safe-shrink? #f))
                  (eff-fsz (if safe-shrink?
                               calc-fsz
                               (max orig-fsz calc-fsz)))
                  (eff-layout (map (lambda (e)
                                     (if (and (pair? e) (eq? (car e) 'total-size))
                                         (list 'total-size eff-fsz)
                                         e))
                                   layout)))
             (cons '%lir-function
                   (cons (cadr fn)
                         (lir-ff-replace-clauses (cddr fn) eff-fsz new-body eff-layout)))))))))

(define (lir-finalize-frame-ir ir optimize?)
  (if (not (and (pair? ir) (eq? (car ir) '%lir-program)))
      ir
      (let ((new-clauses
             (%lir-map-keep-eq
              (lambda (cl)
                (cond
                  ((not (pair? cl)) cl)
                  ((eq? (car cl) '%lir-functions)
                   (let ((nf (%lir-map-keep-eq (lambda (f) (lir-finalize-frame-fn f optimize?)) (cdr cl))))
                     (if (eq? nf (cdr cl)) cl (cons '%lir-functions nf))))
                  (else cl)))
              (cdr ir))))
        (if (eq? new-clauses (cdr ir))
            ir
            (cons '%lir-program new-clauses)))))
