;;; =======================================================================
;;; Pass 133c2: LIR Regalloc Cold-Diamond & Global Call-Free Allocator
;;; Extracted from 133c_lir_regalloc.scm (Issue #1297 / Phase O1)
;;; =======================================================================

(define (lir-slot-entry-kills? ivec lbl-idx tt lo-bound kill-lim slot-hi sb safe-typed-slots depth)
  (let ((steps-box (cons 0 '()))
        (visited-box (cons '() '())))
    (%lir-slot-entry-kills? ivec lbl-idx tt lo-bound kill-lim slot-hi sb safe-typed-slots depth steps-box visited-box)))

(define (lir-regalloc-range-mentions-slot? ivec lo hi off x86-c99? safe-float-slots)
  (let ((hi-off (+ off 8)))
    (let loop ((i lo))
      (and (<= i hi)
           (let ((inst (vector-ref ivec i)))
             (or (let ((m (lir-regalloc-slot-match-with-float inst x86-c99? safe-float-slots)))
                   (and m (eqv? (cadr m) off)))
                 (let ((st (lir-dse-neg-store-range inst)))
                   (and (pair? st) (< (car st) hi-off) (> (cdr st) off)))
                 (let ((ld (lir-dse-rsp-load-range inst)))
                   (or (eq? ld 'unknown)
                       (and (pair? ld) (< (car ld) hi-off) (> (cdr ld) off))))
                 (loop (+ i 1))))))))

(define (lir-regalloc-collect-cold-diamonds ivec n lbl-idx jump-edges)
  (let ((lbl-ht (%lir-ra-build-lbl-ht lbl-idx)))
  (let loop ((cidx 1) (acc '()))
    (if (>= cidx n)
        (reverse acc)
        (let ((inst (vector-ref ivec cidx)))
          (if (not (and (pair? inst) (eq? (car inst) '%label) (pair? (cdr inst))
                        (lir-cold-label-sym? (cadr inst))))
              (loop (+ cidx 1) acc)
              (let* ((no-fall?
                      (let pb ((p (- cidx 1)))
                        (and (>= p 0)
                             (let ((pi (vector-ref ivec p)))
                               (cond
                                 ((not (pair? pi)) #f)
                                 ((eq? (car pi) '%loc) (pb (- p 1)))
                                 (else (and (memq (car pi) '(%jump %direct-jump %return %ret %raise %switch %indirect-br)) #t)))))))
                     (in-edges
                      (if (not no-fall?)
                          '()
                          (let ie ((es jump-edges) (res '()))
                            (if (null? es)
                                res
                                (ie (cdr es)
                                    (if (= (cdar es) cidx) (cons (caar es) res) res))))))
                     (k (and (pair? in-edges) (null? (cdr in-edges)) (car in-edges)))
                     (kinst (and k (< k cidx) (vector-ref ivec k)))
                     (k-cond? (and (pair? kinst) (memq (car kinst) '(%jump-cond %jump-if-false %jump-if-zero))))
                     (lim (min (- n 1) (+ cidx 36)))
                     (diamond
                      (and k-cond?
                           (let scan ((i (+ cidx 1)) (itgts '()))
                             (if (> i lim)
                                 #f
                                 (let ((si (vector-ref ivec i)))
                                   (cond
                                     ((not (pair? si)) #f)
                                     ((eq? (car si) '%loc) (scan (+ i 1) itgts))
                                     ((or (lir-label-inst? si)
                                          (memq (car si) '(%block %switch %indirect-br %inline-asm))
                                          (lir-peephole-inst-returns-twice? si)
                                          (lir-dse-inst-modifies-rsp? si))
                                      #f)
                                     ((memq (car si) '(%jump %direct-jump))
                                      (let* ((rlbl (and (pair? (cdr si)) (cadr si)))
                                             (hit (and rlbl (%lir-ra-lbl-lookup lbl-ht rlbl))))
                                        (if (and hit (> (cdr hit) k) (< (cdr hit) cidx))
                                            (list k cidx i (cdr hit) itgts)
                                            (list k cidx i #f (if hit (cons (cdr hit) itgts) itgts)))))
                                     ((memq (car si) '(%return %ret %raise))
                                      (list k cidx i #f itgts))
                                     ((memq (car si) '(%jump-cond %jump-if-false))
                                      (let ((h (and (pair? (cdr si)) (pair? (cddr si)) (%lir-ra-lbl-lookup lbl-ht (caddr si)))))
                                        (and h (scan (+ i 1) (cons (cdr h) itgts)))))
                                     ((eq? (car si) '%jump-if-zero)
                                      (let ((h (and (pair? (cdr si)) (%lir-ra-lbl-lookup lbl-ht (cadr si)))))
                                        (and h (scan (+ i 1) (cons (cdr h) itgts)))))
                                     ((eq? (car si) '%jump-if)
                                      (let* ((t1 (and (pair? (cdr si)) (pair? (cddr si)) (caddr si)))
                                             (t2 (cond ((= (length si) 4) (cadddr si))
                                                       ((pair? (cddddr si)) (car (cddddr si)))
                                                       (else #f)))
                                             (h1 (and t1 (%lir-ra-lbl-lookup lbl-ht t1)))
                                             (h2 (and t2 (%lir-ra-lbl-lookup lbl-ht t2))))
                                        (and h1 h2 (scan (+ i 1) (cons (cdr h1) (cons (cdr h2) itgts))))))
                                     (else (scan (+ i 1) itgts)))))))))
                (loop (+ cidx 1) (if diamond (cons diamond acc) acc)))))))))

(define (lir-regalloc-cold-diamond-ok-for-slot? d fst lst off ivec x86-c99? safe-float-slots)
  (let ((k (car d))
        (cidx (cadr d))
        (cend (caddr d))
        (ridx (list-ref d 3))
        (itgts (list-ref d 4)))
    (and (>= k fst)
         (< k lst)
         (> cidx lst)
         (or (not ridx) (and (> ridx k) (<= ridx lst)))
         (let tchk ((ts itgts))
           (or (null? ts)
               (let ((ti (car ts)))
                 (and (or (< ti fst) (> ti lst))
                      (or (< ti cidx) (> ti cend))
                      (tchk (cdr ts))))))
         (not (lir-regalloc-range-mentions-slot? ivec (+ cidx 1) cend off x86-c99? safe-float-slots)))))

(define (lir-regalloc-is-cold-diamond-edge? cold-diamonds j hdr fst lst off ivec x86-c99? safe-float-slots)
  (let loop ((ds cold-diamonds))
    (and (pair? ds)
         (let ((d (car ds)))
           (or (and (= j (caddr d))
                    (eqv? hdr (list-ref d 3))
                    (lir-regalloc-cold-diamond-ok-for-slot? d fst lst off ivec x86-c99? safe-float-slots))
               (loop (cdr ds)))))))

(define (%lir-merge-back-edges xs ys)
  (let loop ((a xs) (b ys) (acc '()))
    (cond
      ((null? a) (append (reverse acc) b))
      ((null? b) (append (reverse acc) a))
      ((< (- (caar a) (cdar a)) (- (caar b) (cdar b)))
       (loop (cdr a) b (cons (car a) acc)))
      (else
       (loop a (cdr b) (cons (car b) acc))))))

(define (%lir-msort-back-edges lst len)
  (if (<= len 1)
      lst
      (let* ((mid (quotient len 2))
             (split (let take ((xs lst) (k mid) (acc '()))
                      (if (<= k 0)
                          (cons (reverse acc) xs)
                          (take (cdr xs) (- k 1) (cons (car xs) acc))))))
        (%lir-merge-back-edges
         (%lir-msort-back-edges (car split) mid)
         (%lir-msort-back-edges (cdr split) (- len mid))))))

(define (lir-extend-slot-backward-jumps-with-cold! slots ivec n lbl-idx safe-typed-slots get-sb get-fst get-lst set-lst! get-fk jump-edges cold-diamonds x86-c99? safe-float-slots)
  (let* ((raw-back
          (let flt ((es jump-edges) (acc '()) (cnt 0))
            (if (null? es)
                (cons acc cnt)
                (let ((e (car es)))
                  (if (> (cdr e) (car e))
                      (flt (cdr es) acc cnt)
                      (flt (cdr es) (cons e acc) (+ cnt 1)))))))
         (back-edges (if (<= (cdr raw-back) 1)
                         (car raw-back)
                         (%lir-msort-back-edges (car raw-back) (cdr raw-back)))))
    (if (pair? back-edges)
        (let ((lbl-ht-box (cons #f '())))
          (for-each
           (lambda (s)
             (let ((sb (get-sb s))
                   (fst (get-fst s))
                   (first-is-store? (get-fk s)))
               (let fix ((iter 0))
                 (if (< iter 16)
                     (let ((changed-box (cons #f '())))
                       (for-each
                        (lambda (edge)
                          (let* ((j (car edge))
                                 (hdr (cdr edge))
                                 (cur-lst (get-lst s)))
                            (if (and (<= hdr j)
                                     (<= fst j)
                                     (>= cur-lst hdr)
                                     (< cur-lst j)
                                     (not (and (pair? cold-diamonds)
                                               (lir-regalloc-is-cold-diamond-edge?
                                                cold-diamonds j hdr fst cur-lst sb ivec x86-c99? safe-float-slots))))
                                (let ((has-external-entry?
                                       (and first-is-store?
                                            (>= fst hdr)
                                            (let eloop ((es jump-edges))
                                              (and (pair? es)
                                                   (let ((jj (caar es)) (tt (cdar es)))
                                                     (or (and (> tt fst)
                                                              (<= tt cur-lst)
                                                              (or (< jj fst) (> jj cur-lst))
                                                              (let ((lht (or (car lbl-ht-box)
                                                                             (let ((h (%lir-ra-build-lbl-ht lbl-idx)))
                                                                               (set-car! lbl-ht-box h)
                                                                               h))))
                                                                (not (lir-slot-entry-kills?
                                                                      ivec lht tt fst cur-lst cur-lst sb safe-typed-slots 0))))
                                                         (eloop (cdr es)))))))))
                                  (if (or (not first-is-store?)
                                          (< fst hdr)
                                          has-external-entry?)
                                      (begin
                                        (set-lst! s j)
                                        (set-car! changed-box #t)))))))
                        back-edges)
                       (if (car changed-box)
                           (fix (+ iter 1))))))))
           slots)))))

(define (lir-extend-slot-backward-jumps! slots ivec n lbl-idx safe-typed-slots get-sb get-fst get-lst set-lst! get-fk)
  (lir-extend-slot-backward-jumps-with-cold!
   slots ivec n lbl-idx safe-typed-slots get-sb get-fst get-lst set-lst! get-fk
   (lir-collect-jump-edges ivec n lbl-idx) '() #f '()))

(define (lir-compute-slot-safe-bounds-with-cold slots ivec lbl-idx safe-typed-slots jump-edges c99? cold-diamonds x86-c99? safe-float-slots)
  (let ((lbl-ht (%lir-ra-build-lbl-ht lbl-idx)))
  (map (lambda (s)
         (let* ((off (car s))
                (fst (cadr s))
                (lst (caddr s))
                (fk (and c99? (car (cdr (cddddr s)))))
                (sf-box (cons fst '()))
                (sl-box (cons lst '())))
           (for-each
            (lambda (edge)
              (let ((j (car edge)) (hdr (cdr edge)))
                (if (and (<= hdr j)
                         (<= hdr (car sl-box))
                         (>= j (car sf-box))
                         (not (and (pair? cold-diamonds)
                                   (lir-regalloc-is-cold-diamond-edge?
                                    cold-diamonds j hdr fst lst off ivec x86-c99? safe-float-slots))))
                    (let ((killed?
                           (and fk
                                (<= hdr fst)
                                (lir-slot-entry-kills?
                                 ivec lbl-ht hdr hdr fst lst off safe-typed-slots 0))))
                      (if (not killed?)
                          (begin
                            (if (< hdr (car sf-box)) (set-car! sf-box hdr))
                            (if (> j (car sl-box)) (set-car! sl-box j))))))))
            jump-edges)
           (list off (car sf-box) (car sl-box))))
       slots)))

(define (lir-compute-slot-safe-bounds slots ivec lbl-idx safe-typed-slots jump-edges c99?)
  (lir-compute-slot-safe-bounds-with-cold slots ivec lbl-idx safe-typed-slots jump-edges c99? '() #f '()))

(define (%lir-slot-entry-before? cur h)
  (let* ((ccnt (list-ref cur 3))
         (cspan (- (list-ref cur 6) (list-ref cur 5)))
         (coff (car cur))
         (hcnt (list-ref h 3))
         (hspan (- (list-ref h 6) (list-ref h 5)))
         (hoff (car h)))
    (or (> ccnt hcnt)
        (and (= ccnt hcnt)
             (or (< cspan hspan)
                 (and (= cspan hspan)
                      (> coff hoff)))))))

(define (%lir-merge-sorted-slots xs ys)
  (let loop ((a xs) (b ys) (acc '()))
    (cond
      ((null? a) (append (reverse acc) b))
      ((null? b) (append (reverse acc) a))
      ((%lir-slot-entry-before? (car a) (car b))
       (loop (cdr a) b (cons (car a) acc)))
      (else
       (loop a (cdr b) (cons (car b) acc))))))

(define (%lir-msort-slots lst len)
  (if (<= len 1)
      lst
      (let* ((mid (quotient len 2))
             (left (let take ((xs lst) (k mid) (acc '()))
                     (if (<= k 0) (cons (reverse acc) xs)
                         (take (cdr xs) (- k 1) (cons (car xs) acc))))))
        (%lir-merge-sorted-slots
         (%lir-msort-slots (car left) mid)
         (%lir-msort-slots (cdr left) (- len mid))))))

(define (lir-sort-global-regalloc-slots eligible)
  ;; Deterministic O(S log S) merge sort: descending frequency, shorter span, descending offset.
  (let ((len (length eligible)))
    (if (<= len 1)
        eligible
        (%lir-msort-slots eligible len))))

(define (lir-regalloc-find-already-saved-cs ivec n lbl-idx escaped-ivs)
  ;; Scans leading entry stores (%store %rsp off cs) and verifies cs/off is restored
  ;; directly before every exit (%return or external %direct-jump) and never touched
  ;; elsewhere in the body. Returns list of callee-saved symbols already cleanly saved.
  (let* ((start (let lp ((i 0))
                  (if (and (< i n) (pair? (vector-ref ivec i)) (eq? (car (vector-ref ivec i)) '%loc))
                      (lp (+ i 1))
                      i)))
         (save-scan
          (let lp ((i start) (pairs '()) (sidxs '()))
            (if (< i n)
                (let ((inst (vector-ref ivec i)))
                  (if (and (pair? inst)
                           (eq? (car inst) '%store)
                           (= (length inst) 4)
                           (eq? (cadr inst) '%sp)
                           (integer? (caddr inst))
                           (< (caddr inst) 0)
                           (lir-fwd-callee-saved-gpr? (cadddr inst))
                           (not (assq (cadddr inst) pairs))
                           (not (lir-iv-overlaps? escaped-ivs (caddr inst) (+ (caddr inst) 8)))
                           (let ((off (caddr inst)))
                             (not (let ov ((ps pairs))
                                    (and (pair? ps)
                                         (or (and (< off (+ (cdar ps) 8)) (> (+ off 8) (cdar ps)))
                                             (ov (cdr ps))))))))
                      (lp (+ i 1) (cons (cons (cadddr inst) (caddr inst)) pairs) (cons i sidxs))
                      (cons pairs sidxs)))
                (cons pairs sidxs))))
         (cands (car save-scan))
         (save-idxs (cdr save-scan)))
    (if (null? cands)
        '()
        (let ((ok-map (map (lambda (p) (cons (car p) (cons (cdr p) #t))) cands))
              (skip-flags (%lir-make-filled-vector n #f))
              (lbl-ht (%lir-ra-build-lbl-ht lbl-idx)))
          (for-each (lambda (si) (vector-set! skip-flags si #t)) save-idxs)
          ;; Check every exit restores matching cs from off
          (let eloop ((i 0))
            (if (< i n)
                (let ((inst (vector-ref ivec i)))
                  (if (and (pair? inst)
                           (or (eq? (car inst) '%return)
                               (and (eq? (car inst) '%direct-jump)
                                    (pair? (cdr inst))
                                    (not (%lir-ra-lbl-lookup lbl-ht (cadr inst))))))
                      (let ((found-here-box (cons '() '())))
                        (let rloop ((j (- i 1)))
                          (if (>= j 0)
                              (let ((rj (vector-ref ivec j)))
                                (cond
                                  ((and (pair? rj) (eq? (car rj) '%loc))
                                   (rloop (- j 1)))
                                  ((and (pair? rj)
                                        (eq? (car rj) '%load)
                                        (= (length rj) 4)
                                        (eq? (caddr rj) '%sp)
                                        (integer? (cadddr rj)))
                                   (let ((hit (assq (cadr rj) ok-map)))
                                     (if (and hit (= (cadr hit) (cadddr rj)))
                                         (begin
                                           (vector-set! skip-flags j #t)
                                           (set-car! found-here-box (cons (cadr rj) (car found-here-box)))))
                                     (rloop (- j 1))))
                                  (else #f)))))
                        (for-each (lambda (e)
                                    (if (not (memq (car e) (car found-here-box)))
                                        (set-cdr! (cdr e) #f)))
                                  ok-map)))
                  (eloop (+ i 1)))))
          ;; Invalidate any candidate whose slot off is touched outside save-idxs & restore skip-flags
          (let tloop ((i 0))
            (if (< i n)
                (begin
                  (if (not (vector-ref skip-flags i))
                      (let* ((inst (vector-ref ivec i))
                             (st (lir-dse-neg-store-range inst))
                             (ld (lir-dse-rsp-load-range inst)))
                        (for-each
                         (lambda (e)
                           (if (cddr e)
                               (let ((off (cadr e)))
                                 (if (or (eq? ld 'unknown)
                                         (and (pair? ld) (< (car ld) (+ off 8)) (> (cdr ld) off))
                                         (and (pair? st) (< (car st) (+ off 8)) (> (cdr st) off)))
                                     (set-cdr! (cdr e) #f)))))
                         ok-map)))
                  (tloop (+ i 1)))))
          (let collect ((xs ok-map) (acc '()))
            (if (null? xs)
                (reverse acc)
                (if (cddar xs)
                    (collect (cdr xs) (cons (caar xs) acc))
                    (collect (cdr xs) acc))))))))

(define (lir-regalloc-region-single-entry-except? fst lst jump-edges allowed-js)
  (let loop ((es jump-edges))
    (or (null? es)
        (let ((j (caar es)) (t (cdar es)))
          (and (not (and (> t fst) (<= t lst)
                         (or (< j fst) (> j lst))
                         (not (memv j allowed-js))))
               (loop (cdr es)))))))

(define (lir-regalloc-region-single-entry? fst lst jump-edges)
  (lir-regalloc-region-single-entry-except? fst lst jump-edges '()))

(define (lir-regalloc-call-skippable-in-region? ck fst lst jump-edges)
  (let loop ((es jump-edges) (has-skip? #f))
    (if (null? es)
        has-skip?
        (let ((j (caar es)) (t (cdar es)))
          (cond
            ((and (<= t j) (>= t fst) (<= t ck) (>= j ck) (<= j lst))
             #f)
            ((and (>= j fst) (< j ck) (> t ck) (<= t lst))
             (loop (cdr es) #t))
            (else
             (loop (cdr es) has-skip?)))))))

(define (%lir-build-mvec-from-regctx reg-ctx n)
  ;; Reconstructs flat mvec[0..n-1] directly from local-segments' reg-ctx (Issue #1431).
  (let* ((blk-vec (vector-ref reg-ctx 0))
         (rev-ud-vec (vector-ref reg-ctx 1))
         (reg-live-out (vector-ref reg-ctx 2))
         (num-blks (vector-length blk-vec))
         (mvec (%lir-make-filled-vector n 0)))
    (let bloop ((b 0) (offset 0))
      (if (< b num-blks)
          (let* ((m (length (vector-ref blk-vec b)))
                 (ruds (vector-ref rev-ud-vec b)))
            (let fill-m ((us ruds) (k (- (+ offset m) 1)) (rcur (vector-ref reg-live-out b)))
              (if (pair? us)
                  (let* ((u (caar us))
                         (d (cdar us))
                         (next-r (bitwise-ior u (bitwise-and rcur (- 1073741823 d)))))
                    (vector-set! mvec k (bitwise-ior rcur (bitwise-ior u d)))
                    (fill-m (cdr us) (- k 1) next-r))))
            (bloop (+ b 1) (+ offset m)))))
    mvec))

(define (lir-regalloc-global-callfree-with-regctx insts unsafe-ivs reg-ctx)
  ;; Promotes whole-function call-free intervals (across branches & leaf loops) into scratch regs.
  (let ((n (length insts)))
    (if (or (< n 2)
            (let check-alloca ((xs insts))
              (and (pair? xs)
                   (or (and (pair? (car xs))
                            (memq (caar xs) '(%c-alloca %c-sp-adjust)))
                       (check-alloca (cdr xs))))))
        insts
        (let* ((c99-pre0? (not (lir-body-scheme-lir? insts)))
               (x86-pre0? (and c99-pre0?
                               (not (or (eq? (current-target-arch) 'aarch64)
                                        (eq? (current-target-arch) 'sbi)))))
               (safe-float-slots (if x86-pre0? (lir-c99-safe-typed-float-slots insts unsafe-ivs) '()))
               (slots-ht (if (>= n 64) (%lir-make-filled-vector 64 '()) #f))
               (lbl-idx-box (cons '() '()))
               (slots-box (cons '() '()))
               (has-any-call-box (cons #f '()))
               ;; Scheme pre-pass: collect candidate slots WITHOUT allocating ivec/call-pfx/cold-pfx (Issue #1431)
               (scheme-cands
                (if x86-pre0?
                    #t
                    (begin
                      (let pre ((xs insts) (i 0) (call-cnt 0))
                        (if (pair? xs)
                            (let* ((inst (car xs))
                                   (is-call? (lir-regalloc-any-call-or-gc? inst))
                                   (next-call (if is-call? (+ call-cnt 1) call-cnt)))
                              (if is-call? (set-car! has-any-call-box #t))
                              (let ((mat (lir-regalloc-slot-match-with-float inst #f '())))
                                (if (and mat (lir-regalloc-slot-safe? (cadr mat) unsafe-ivs))
                                    (let* ((off (cadr mat))
                                           (kind (car mat))
                                           (is-st? (memq kind '(store fstore)))
                                           (bh (and slots-ht (%lir-int-ht-bucket off)))
                                           (bkt (and slots-ht (vector-ref slots-ht bh)))
                                           (e (if slots-ht
                                                  (assv off bkt)
                                                  (assv off (car slots-box)))))
                                      (if e
                                          (begin
                                            (set-car! (cddr e) i)
                                            (set-car! (cdddr e) (+ (cadddr e) 1))
                                            (set-car! (cdr (cddr (cddddr e))) call-cnt)
                                            (if is-st? (set-car! (cddddr e) #t)))
                                          ;; entry = (off first last count has-store? first-is-store? is-float? last-call-cnt first-call-cnt)
                                          (let ((entry (list off i i 1 (and is-st? #t) (and is-st? #t) #f call-cnt call-cnt)))
                                            (if slots-ht
                                                (vector-set! slots-ht bh (cons entry bkt)))
                                            (set-car! slots-box (cons entry (car slots-box))))))))
                              (pre (cdr xs) (+ i 1) next-call))))
                      (let pflt ((ss (car slots-box)) (acc '()))
                        (if (null? ss)
                            (reverse acc)
                            (let* ((s (car ss))
                                   (cnt (cadddr s))
                                   (first-store? (car (cdr (cddddr s))))
                                   (last-cc (car (cdr (cddr (cddddr s)))))
                                   (first-cc (cadr (cdr (cddr (cddddr s))))))
                              (pflt (cdr ss)
                                    (if (and first-store? (>= cnt 2) (= (- last-cc first-cc) 0))
                                        (cons s acc)
                                        acc)))))))))
          (if (and (not x86-pre0?) (null? scheme-cands))
              insts
              (let* ((ivec (%lir-make-filled-vector n '()))
                     (call-pfx (%lir-make-filled-vector (+ n 1) 0))
                     (cold-pfx (if x86-pre0? (%lir-make-filled-vector (+ n 1) 0) #f)))
                ;; 1. Index instructions and collect label positions, call/cold prefix sums (+ slots for x86-c99)
                (let init ((xs insts) (i 0) (call-cnt 0) (cold-cnt 0))
                  (if (pair? xs)
                      (let* ((inst (car xs))
                             (is-call? (lir-regalloc-any-call-or-gc? inst))
                             (is-cold? (and x86-pre0? (lir-regalloc-inst-branches-to-cold-slow? inst)))
                             (next-call (if is-call? (+ call-cnt 1) call-cnt))
                             (next-cold (if is-cold? (+ cold-cnt 1) cold-cnt)))
                        (vector-set! ivec i inst)
                        (vector-set! call-pfx (+ i 1) next-call)
                        (if cold-pfx (vector-set! cold-pfx (+ i 1) next-cold))
                        (if (lir-label-inst? inst)
                            (if (pair? (cdr inst))
                                (set-car! lbl-idx-box (cons (cons (cadr inst) i) (car lbl-idx-box)))))
                        (if x86-pre0?
                            (begin
                              (if is-call?
                                  (set-car! has-any-call-box #t))
                              (let ((mat (lir-regalloc-slot-match-with-float inst x86-pre0? safe-float-slots)))
                                (if (and mat (lir-regalloc-slot-safe? (cadr mat) unsafe-ivs))
                                    (let* ((off (cadr mat))
                                           (kind (car mat))
                                           (is-st? (memq kind '(store fstore)))
                                           (is-fl? (memq kind '(fstore fload)))
                                           (bh (and slots-ht (%lir-int-ht-bucket off)))
                                           (bkt (and slots-ht (vector-ref slots-ht bh)))
                                           (e (if slots-ht
                                                  (assv off bkt)
                                                  (assv off (car slots-box)))))
                                      (if e
                                          (begin
                                            (set-car! (cddr e) i)
                                            (set-car! (cdddr e) (+ (cadddr e) 1))
                                            (if is-st?
                                                (set-car! (cddddr e) #t)))
                                          ;; entry = (off first last count has-store? first-is-store? is-float?)
                                          (let ((entry (list off i i 1 (and is-st? #t) (and is-st? #t) (and is-fl? #t))))
                                            (if slots-ht
                                                (vector-set! slots-ht bh (cons entry bkt)))
                                            (set-car! slots-box (cons entry (car slots-box))))))))))
                        (init (cdr xs) (+ i 1) next-call next-cold))))
          (let* ((raw-slots (car slots-box))
                 (lbl-idx (car lbl-idx-box))
                 (has-any-call? (car has-any-call-box))
                 (c99-pre? c99-pre0?)
                 (x86-c99? x86-pre0?)
                 (slots (if x86-c99? raw-slots scheme-cands)))
            (if (null? slots)
                insts
                (let* ((jump-edges (lir-collect-jump-edges ivec n lbl-idx))
                       (cold-diamonds (if x86-c99? (lir-regalloc-collect-cold-diamonds ivec n lbl-idx jump-edges) '()))
                       (safe-typed-slots
                        (if c99-pre?
                            (append
                             (lir-c99-safe-typed-int-slots insts (lir-collect-escaped-stack-ivs insts))
                             safe-float-slots)
                            '()))
                       (slot-safe-bounds
                        (if x86-c99?
                            (lir-compute-slot-safe-bounds-with-cold
                             slots ivec lbl-idx safe-typed-slots jump-edges #t cold-diamonds x86-c99? safe-float-slots)
                            '()))
                       (c99? c99-pre?))
                  ;; Scheme LIR (c99-pre? = #f) must always extend backward-jump intervals
                  ;; because call/cc (%capture-cc) can re-enter loop bodies arbitrarily.
                  (if (pair? jump-edges)
                      (lir-extend-slot-backward-jumps-with-cold!
                       slots ivec n lbl-idx safe-typed-slots
                       (lambda (s) (car s))
                       (lambda (s) (cadr s))
                       (lambda (s) (caddr s))
                       (lambda (s v) (set-car! (cddr s) v))
                       (lambda (s) (and c99-pre? (car (cdr (cddddr s)))))
                       jump-edges cold-diamonds x86-c99? safe-float-slots))
                  ;; Filter eligible slots, sort by frequency, and color disjoint intervals
                  (let* ((has-rt? (and c99?
                                       (let rloop ((k 0))
                                         (and (< k n)
                                              (or (lir-peephole-inst-returns-twice? (vector-ref ivec k))
                                                  (rloop (+ k 1)))))))
                         (arg-ivs (if x86-c99? (lir-collect-call-arg-ivs insts) '()))
                         (min-call-sh
                          (let mloop ((k 0) (m #f))
                            (if (>= k n)
                                m
                                (let ((kinst (vector-ref ivec k)))
                                  (if (and (pair? kinst)
                                           (memq (car kinst) '(%direct-call %c-call %call-foreign %call-indirect))
                                           (pair? (cddr kinst))
                                           (integer? (caddr kinst))
                                           (> (caddr kinst) 0))
                                      (let ((sh (caddr kinst)))
                                        (mloop (+ k 1) (if m (min m sh) sh)))
                                      (mloop (+ k 1) m))))))
                         (raw-eligible
                          (let floop ((ss (reverse slots)) (acc '()))
                            (if (null? ss)
                                (reverse acc)
                                 (let* ((s (car ss))
                                        (off (car s))
                                        (fst (cadr s))
                                        (lst (caddr s))
                                        (cnt (cadddr s))
                                        (first-store? (car (cdr (cddddr s))))
                                        (is-fl? (car (cddr (cddddr s))))
                                        (sb (and x86-c99? (assv off slot-safe-bounds)))
                                        (sfst (if sb (cadr sb) fst))
                                        (slst (if sb (caddr sb) lst))
                                        (slot-arg-free?
                                         (if x86-c99?
                                             (and (not (eq? arg-ivs 'all))
                                                  (not (lir-iv-overlaps? arg-ivs off (+ off 8))))
                                             (or (not min-call-sh) (> off (- 0 min-call-sh)))))
                                        (is-cs-save-slot?
                                         (and x86-c99?
                                              (>= cnt 2)
                                              (let ((finst (vector-ref ivec fst))
                                                    (linst (vector-ref ivec lst)))
                                                (and (pair? finst)
                                                     (eq? (car finst) '%store)
                                                     (= (length finst) 4)
                                                     (lir-fwd-callee-saved-gpr? (cadddr finst))
                                                     (pair? linst)
                                                     (eq? (car linst) '%load)
                                                     (= (length linst) 4)
                                                     (eq? (cadr linst) (cadddr finst))
                                                     (let ((cs (cadddr finst)))
                                                       (or (= cnt 2)
                                                           (let rchk ((k (+ fst 1)))
                                                             (or (> k lst)
                                                                 (let* ((ki (vector-ref ivec k))
                                                                        (km (lir-regalloc-slot-match-with-float ki x86-c99? safe-float-slots)))
                                                                   (if (and km (eqv? (cadr km) off))
                                                                       (and (pair? ki) (eq? (car ki) '%load) (= (length ki) 4) (eq? (cadr ki) cs)
                                                                            (rchk (+ k 1)))
                                                                       (rchk (+ k 1))))))))))))
                                        (cold-ok-init?
                                         (and x86-c99?
                                              (not is-fl?)
                                              (not has-rt?)
                                              first-store?
                                              (= sfst fst)
                                              (= slst lst)
                                              slot-arg-free?
                                              (>= cnt 2)))
                                        (call-info
                                         (let ((span-calls (- (vector-ref call-pfx (+ lst 1)) (vector-ref call-pfx fst)))
                                               (span-colds (if (and cold-pfx (< fst lst))
                                                               (- (vector-ref cold-pfx lst) (vector-ref cold-pfx fst))
                                                               0)))
                                           (cond
                                             ((and (= span-calls 0) (= span-colds 0))
                                              '(#f () () ()))
                                             ((not x86-c99?)
                                              '(#t () () ()))
                                             (else
                                              (let cloop ((k fst) (has-real? #f) (dks '()) (cks '()) (cblks '()) (cold-ok? cold-ok-init?))
                                                (if (> k lst)
                                                    (let* ((rejoin-js (map (lambda (d) (caddr d)) cblks))
                                                           (se-ok? (or (not cold-ok?)
                                                                       (and (null? cks) (null? cblks))
                                                                       (lir-regalloc-region-single-entry-except?
                                                                        fst lst jump-edges rejoin-js))))
                                                      (list has-real? (reverse dks)
                                                            (if (and has-real? cold-ok? se-ok?) (reverse cks) '())
                                                            (if (and has-real? cold-ok? se-ok?) (reverse cblks) '())))
                                                    (let ((kinst (vector-ref ivec k)))
                                                      (cond
                                                        ((and (< k lst)
                                                              (lir-regalloc-inst-branches-to-cold-slow? kinst))
                                                         (let ((d (let fd ((ds cold-diamonds))
                                                                    (and (pair? ds)
                                                                         (if (= (caar ds) k) (car ds) (fd (cdr ds)))))))
                                                           (if (and cold-ok?
                                                                    d
                                                                    (< (+ (length cks) (length cblks)) 4)
                                                                    (lir-regalloc-cold-diamond-ok-for-slot?
                                                                     d fst lst off ivec x86-c99? safe-float-slots))
                                                               (if (list-ref d 3)
                                                                   (cloop (+ k 1) #t dks cks (cons d cblks) #t)
                                                                   (cloop (+ k 1) has-real? dks cks cblks #t))
                                                               (list #t '() '() '()))))
                                                        ((lir-regalloc-any-call-or-gc? kinst)
                                                         (cond
                                                           ((and x86-c99?
                                                                 (not is-fl?)
                                                                 (not has-rt?)
                                                                 (lir-regalloc-slot-redef-after-call? ivec k lst off lbl-idx))
                                                            (cloop (+ k 1) has-real? (cons k dks) cks cblks cold-ok?))
                                                           ((and cold-ok?
                                                                 (< (+ (length cks) (length cblks)) 4)
                                                                 (pair? kinst)
                                                                 (memq (car kinst) '(%direct-call %c-call %call-foreign))
                                                                 (lir-regalloc-call-skippable-in-region? k fst lst jump-edges))
                                                            (cloop (+ k 1) #t dks (cons k cks) cblks #t))
                                                           (else
                                                            (list #t '() '() '()))))
                                                        (else
                                                         (cloop (+ k 1) has-real? dks cks cblks cold-ok?))))))))))
                                        (has-span-call? (car call-info))
                                        (dead-call-ks (cadr call-info))
                                        (cold-call-ks (caddr call-info))
                                        (cold-blks (cadddr call-info)))
                                   (floop (cdr ss)
                                          (if (and first-store?
                                                   (not is-cs-save-slot?)
                                                   (if is-fl?
                                                       (and x86-c99? (not has-span-call?) (>= cnt 2))
                                                       (if (not has-span-call?)
                                                           (>= cnt 2)
                                                           (and x86-c99?
                                                                (not has-rt?)
                                                                (>= cnt 2)
                                                                slot-arg-free?))))
                                              (cons (list off fst lst cnt has-span-call? sfst slst is-fl? dead-call-ks cold-call-ks cold-blks) acc)
                                              acc))))))
                          (eligible-slots (lir-sort-global-regalloc-slots raw-eligible)))
                     (if (null? eligible-slots)
                         insts
                         (let* ((mpair (if (and (not x86-c99?) (vector? reg-ctx))
                                           (cons (%lir-build-mvec-from-regctx reg-ctx n) #f)
                                           (lir-regalloc-compute-masks-pair ivec n lbl-idx)))
                                (mvec (car mpair))
                                (avec (cdr mpair))
                                (whole-fn-mask
                                 (if (and (not x86-c99?) (not has-any-call?))
                                     (let wm ((k 0) (acc 0))
                                       (if (>= k n) acc (wm (+ k 1) (bitwise-ior acc (vector-ref mvec k)))))
                                     #f))
                                (lbl-ht (%lir-ra-build-lbl-ht lbl-idx)))
                           ;; 3. Allocate eligible call-free & C99 call-spanning callee-saved intervals
                           (let* ((caller-pool (lir-regalloc-caller-pool))
                                  (xmm-pool (if x86-c99? (lir-regalloc-xmm-pool) '()))
                                  (callee-pool (if x86-c99?
                                                   '(%tmp2 %fp %hp %env %hlim %tmp3)
                                                   '(%env %hlim %tmp3)))
                                  (already-saved-cs
                                   (if x86-c99?
                                       (lir-regalloc-find-already-saved-cs
                                        ivec n lbl-idx (lir-collect-escaped-stack-ivs insts))
                                       '()))
                                  (assigned-box (cons '() '()))
                                  (slot-reg-map-box (cons '() '()))
                                  (callee-saves-box (cons '() '()))
                                  (cold-wraps-box (cons '() '()))
                                  (cold-blk-wraps-box (cons '() '())))
                             (for-each
                              (lambda (s)
                                (let* ((off (car s))
                                       (fst (cadr s))
                                       (lst (caddr s))
                                       (cnt (cadddr s))
                                       (span-call? (list-ref s 4))
                                       (sfst (list-ref s 5))
                                       (slst (list-ref s 6))
                                       (is-fl? (list-ref s 7))
                                       (dead-call-ks (list-ref s 8))
                                       (cold-call-ks (list-ref s 9))
                                       (cold-blks (list-ref s 10))
                                       (uvec-calls
                                        (if (null? dead-call-ks)
                                            '()
                                            (map (lambda (ck)
                                                   (let ((prev-nonloc
                                                          (let pl ((pj (- ck 1)))
                                                            (if (< pj 0)
                                                                #f
                                                                (let ((pi (vector-ref ivec pj)))
                                                                  (if (and (pair? pi) (eq? (car pi) '%loc))
                                                                      (pl (- pj 1))
                                                                      pi))))))
                                                     (cons ck (car (lir-regalloc-inst-use-def-masks
                                                                    (vector-ref ivec ck) prev-nonloc lbl-ht)))))
                                                 dead-call-ks)))
                                       (slot-arg-free?
                                        (if x86-c99?
                                            (and (not (eq? arg-ivs 'all))
                                                 (not (lir-iv-overlaps? arg-ivs off (+ off 8))))
                                            (or (not min-call-sh) (> off (- 0 min-call-sh)))))
                                       (cand (cond
                                               (span-call? #f)
                                               (is-fl?
                                                (lir-regalloc-pick-free-reg ivec mvec fst lst xmm-pool (car assigned-box)))
                                               (else
                                                (lir-regalloc-pick-free-reg-with-dead-calls
                                                 ivec mvec uvec-calls fst lst caller-pool (car assigned-box) dead-call-ks)))))
                                  (if cand
                                      (begin
                                        (set-car! assigned-box (cons (list cand fst lst) (car assigned-box)))
                                        (set-car! slot-reg-map-box (cons (cons off cand) (car slot-reg-map-box))))
                                      (let ((cs-ok?
                                             (and (not is-fl?)
                                                  (not has-rt?)
                                                  (>= cnt (if x86-c99? 2 3))
                                                  (or (not has-any-call?) x86-c99?)
                                                  slot-arg-free?))
                                            (cs-cand
                                             (and (not is-fl?)
                                                  (not has-rt?)
                                                  (null? cold-blks)
                                                  (>= cnt (if x86-c99? 2 3))
                                                  (or (not has-any-call?) x86-c99?)
                                                  slot-arg-free?
                                                  (if whole-fn-mask
                                                      (let ((asgn (car assigned-box)))
                                                        (let cp ((ps callee-pool))
                                                          (and (pair? ps)
                                                               (let ((r (car ps)))
                                                                 (if (and (= (bitwise-and whole-fn-mask (lir-regalloc-reg-bit r)) 0)
                                                                          (not (let al ((as asgn))
                                                                                 (and (pair? as)
                                                                                      (or (eq? (caar as) r)
                                                                                          (al (cdr as)))))))
                                                                     r
                                                                     (cp (cdr ps)))))))
                                                      (lir-regalloc-pick-free-reg
                                                       ivec mvec (if x86-c99? sfst 0) (if x86-c99? slst (- n 1)) callee-pool (car assigned-box))))))
                                        (if cs-cand
                                            (let ((iv-start (if x86-c99? sfst 0))
                                                  (iv-end (if x86-c99? slst (- n 1))))
                                              (set-car! assigned-box (cons (list cs-cand iv-start iv-end) (car assigned-box)))
                                              (set-car! slot-reg-map-box (cons (cons off cs-cand) (car slot-reg-map-box)))
                                              (if (and (not (memq cs-cand already-saved-cs))
                                                       (not (assq cs-cand (car callee-saves-box))))
                                                  (set-car! callee-saves-box (cons (cons cs-cand off) (car callee-saves-box)))))
                                            (if (and cs-ok? (or (pair? cold-call-ks) (pair? cold-blks)))
                                                (let* ((all-skip-ks (append dead-call-ks cold-call-ks))
                                                       (uvec-cold
                                                        (map (lambda (ck)
                                                               (let* ((prev-nonloc
                                                                       (let pl ((pj (- ck 1)))
                                                                         (if (< pj 0)
                                                                             #f
                                                                             (let ((pi (vector-ref ivec pj)))
                                                                               (if (and (pair? pi) (eq? (car pi) '%loc))
                                                                                   (pl (- pj 1))
                                                                                   pi)))))
                                                                      (um (car (lir-regalloc-inst-use-def-masks
                                                                                (vector-ref ivec ck) prev-nonloc lbl-ht)))
                                                                      (live-ret-m (if (memv ck cold-call-ks)
                                                                                      (bitwise-ior 48 (vector-ref avec ck))
                                                                                      0)))
                                                                 (cons ck (bitwise-ior um live-ret-m))))
                                                             all-skip-ks))
                                                       (cc-cand
                                                        (lir-regalloc-pick-free-reg-with-dead-calls
                                                         ivec mvec uvec-cold fst lst caller-pool (car assigned-box) all-skip-ks)))
                                                  (if cc-cand
                                                      (begin
                                                        (set-car! assigned-box (cons (list cc-cand fst lst) (car assigned-box)))
                                                        (set-car! slot-reg-map-box (cons (cons off cc-cand) (car slot-reg-map-box)))
                                                        (for-each (lambda (ck)
                                                                    (set-car! cold-wraps-box
                                                                              (cons (list ck off cc-cand) (car cold-wraps-box))))
                                                                  cold-call-ks)
                                                        (for-each (lambda (d)
                                                                    (set-car! cold-blk-wraps-box
                                                                              (cons (list (cadr d) (caddr d) off cc-cand)
                                                                                    (car cold-blk-wraps-box))))
                                                                  cold-blks))))))))))
                              eligible-slots)
                     (let ((slot-reg-map (car slot-reg-map-box))
                           (callee-saves-used (car callee-saves-box))
                           (cold-wraps (car cold-wraps-box))
                           (cold-blk-wraps (car cold-blk-wraps-box)))
                       (if (null? slot-reg-map)
                           insts
                           (let ((rewritten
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
                                            (let ((wentries
                                                   (let fw ((ws cold-wraps) (res '()))
                                                     (if (null? ws)
                                                         res
                                                         (fw (cdr ws) (if (= (caar ws) k) (cons (car ws) res) res)))))
                                                  (bsaves
                                                   (let fb ((ws cold-blk-wraps) (res '()))
                                                     (if (null? ws)
                                                         res
                                                         (fb (cdr ws) (if (= (caar ws) k) (cons (car ws) res) res)))))
                                                  (brestores
                                                   (let fr ((ws cold-blk-wraps) (res '()))
                                                     (if (null? ws)
                                                         res
                                                         (fr (cdr ws) (if (= (cadar ws) k) (cons (car ws) res) res))))))
                                              (cond
                                                ((pair? bsaves)
                                                 (let ((saves (map (lambda (be) (list '%store '%sp (caddr be) (cadddr be)))
                                                                   bsaves)))
                                                   (rloop (- k 1) (cons inst (append saves acc)))))
                                                ((pair? brestores)
                                                 (let ((restores (map (lambda (be) (list '%load (cadddr be) '%sp (caddr be)))
                                                                      brestores)))
                                                   (rloop (- k 1) (append restores (cons inst acc)))))
                                                ((null? wentries)
                                                 (rloop (- k 1) (cons inst acc)))
                                                (else
                                                 (let ((saves (map (lambda (we) (list '%store '%sp (cadr we) (caddr we)))
                                                                   wentries))
                                                       (restores (map (lambda (we) (list '%load (caddr we) '%sp (cadr we)))
                                                                      wentries)))
                                                   (rloop (- k 1) (append saves (cons inst (append restores acc)))))))))))))))
                            (if (null? callee-saves-used)
                                rewritten
                                (let ((saves (map (lambda (cs) (list '%store '%sp (cdr cs) (car cs)))
                                                  callee-saves-used)))
                                   ;; Insert prologue saves before first non-%loc/%label instruction or at entry
                                  (let ploop ((xs rewritten) (head '()))
                                    (if (or (null? xs)
                                            (and (pair? (car xs))
                                                 (not (eq? (caar xs) '%loc))
                                                 (not (lir-label-inst? (car xs)))))
                                        (append (reverse head) (append saves xs))
                                        (ploop (cdr xs) (cons (car xs) head))))))))))))))))))))))

(define (lir-regalloc-global-callfree insts unsafe-ivs)
  (lir-regalloc-global-callfree-with-regctx insts unsafe-ivs #f))

