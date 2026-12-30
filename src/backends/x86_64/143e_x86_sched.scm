;;; =======================================================================
;;; Proteus Compiler Pass 143e: Basic-Block DAG Instruction Scheduler
;;; Conforms to DSN-33-12 Phase O5, DSN-33-13 & Issue #1301
;;;
;;; Architecture:
;;;   1. Target-agnostic DAG List-Scheduler Core (backend-dag-schedule-region,
;;;      backend-dag-schedule-insts-with-desc) reusable by x86-64 and future
;;;      153b_aarch64_sched.scm (aligned with 153_backend_aarch64_peephole.scm).
;;;   2. x86-64 L_asm_x86 Specialization powered by Pass 143d Allow-List
;;;      semantics (x86-inst-semantics, x86-cfg-make-opaque-sem, RFLAGS bit 32).
;;;
;;; Security & Correctness Invariants (Fail-Closed):
;;;   - CWE-362: Strict scheduling barriers on %raw-asm / %inline-asm, calls,
;;;     %safepoint-poll, mfence/lock/atomics, syscall, push/pop/rsp-writes,
;;;     idiv/div traps, control flow, and opaque unknown instructions.
;;;   - CWE-362: Exact RAW/WAR/WAW edges on GPRs, XMMs, and RFLAGS (bit 32).
;;;   - CWE-362: Memory ops never reorder across a store unless provably
;;;     disjoint constant-offset accesses off the same unmodified base register.
;;;   - CWE-400: Region length cap (<= 128 insts) & explicit fuel budget
;;;     (SAST-SELFHOST-008-FUEL); exceeds-budget regions pass through untouched.
;;;   - Register-pressure cap prevents latency hiding from inflating peak
;;;     live-value pressure beyond baseline + pressure-cap.
;;;
;;; Self-hosting constraints:
;;;   - Binary + / * / append only, zero local set!, explicit fuel,
;;;     no first-class car/cdr, no dotted variadics
;;; =======================================================================

(define *x86-dag-sched-enabled*      (cons #t '()))
(define *x86-dag-sched-max-region*   (cons 128 '()))
(define *x86-dag-sched-pressure-cap* (cons 2 '()))

;; Stats vector:
;;   [0] regions-scheduled
;;   [1] insts-reordered
;;   [2] barriers-respected
;;   [3] budget-cutoffs
(define *x86-dag-sched-stats* (vector 0 0 0 0))

(define (x86-dag-sched-enabled?)
  (car *x86-dag-sched-enabled*))

(define (set-x86-dag-sched-enabled! v)
  (set-car! *x86-dag-sched-enabled* (if v #t #f)))

(define (x86-dag-sched-max-region)
  (car *x86-dag-sched-max-region*))

(define (set-x86-dag-sched-max-region! n)
  (if (and (integer? n) (>= n 2) (<= n 512))
      (set-car! *x86-dag-sched-max-region* n)))

(define (x86-dag-sched-pressure-cap)
  (car *x86-dag-sched-pressure-cap*))

(define (set-x86-dag-sched-pressure-cap! n)
  (if (and (integer? n) (>= n 0) (<= n 16))
      (set-car! *x86-dag-sched-pressure-cap* n)))

(define (x86-dag-sched-reset-stats!)
  (vector-set! *x86-dag-sched-stats* 0 0)
  (vector-set! *x86-dag-sched-stats* 1 0)
  (vector-set! *x86-dag-sched-stats* 2 0)
  (vector-set! *x86-dag-sched-stats* 3 0)
  #t)

(define (x86-dag-sched-stats)
  (list
    (cons 'regions-scheduled  (vector-ref *x86-dag-sched-stats* 0))
    (cons 'insts-reordered    (vector-ref *x86-dag-sched-stats* 1))
    (cons 'barriers-respected (vector-ref *x86-dag-sched-stats* 2))
    (cons 'budget-cutoffs     (vector-ref *x86-dag-sched-stats* 3))))

(define (%sched-bump-stat! idx delta)
  (vector-set! *x86-dag-sched-stats* idx
               (+ (vector-ref *x86-dag-sched-stats* idx) delta)))

;;; -----------------------------------------------------------------------
;;; 1. Target-Agnostic Basic-Block DAG List-Scheduler Core
;;;    Descriptor contract: #(sem-fn latency-fn barrier?-fn mem-alias?-fn)
;;;      sem-fn       : inst -> #(reads writes mem-r mem-w cf-kind targets)
;;;      latency-fn   : inst sem -> positive-int
;;;      barrier?-fn  : inst sem -> bool
;;;      mem-alias?-fn: inst-i sem-i inst-j sem-j i j ivec svec -> bool
;;; -----------------------------------------------------------------------

(define (%sched-add-edge! succs-vec raw-succs-vec in-deg-vec u v weight is-raw?)
  ;; Adds or updates directed edge u -> v with max weight.
  (let* ((cur (vector-ref succs-vec u))
         (hit (assv v cur)))
    (if hit
        (if (> weight (cdr hit))
            (set-cdr! hit weight))
        (begin
          (vector-set! succs-vec u (cons (cons v weight) cur))
          (vector-set! in-deg-vec v (+ (vector-ref in-deg-vec v) 1))))
    (if (and is-raw? (not (memv v (vector-ref raw-succs-vec u))))
        (vector-set! raw-succs-vec u (cons v (vector-ref raw-succs-vec u))))))

(define (%sched-compute-baseline-peak m raw-succs-vec raw-preds-vec)
  ;; Computes peak number of simultaneously live RAW producer nodes in original order 0..m-1.
  (let ((rem-cons (make-vector m 0)))
    (let init ((i 0))
      (if (< i m)
          (begin
            (vector-set! rem-cons i (length (vector-ref raw-succs-vec i)))
            (init (+ i 1)))))
    (let loop ((i 0) (cur 0) (peak 0))
      (if (>= i m)
          peak
          (let* ((freed
                  (let fl ((ps (vector-ref raw-preds-vec i)) (cnt 0))
                    (if (null? ps)
                        cnt
                        (let* ((p (car ps))
                               (r (- (vector-ref rem-cons p) 1)))
                          (vector-set! rem-cons p r)
                          (fl (cdr ps) (if (= r 0) (+ cnt 1) cnt))))))
                 (added (if (> (length (vector-ref raw-succs-vec i)) 0) 1 0))
                 (ncur (+ (- cur freed) added))
                 (npeak (if (> ncur peak) ncur peak)))
            (loop (+ i 1) ncur npeak))))))

(define (backend-dag-schedule-region inst-list sem-fn latency-fn mem-alias?-fn pressure-cap max-region fuel-init)
  ;; Schedules a straight-line barrier-free list of instructions using critical-path
  ;; list scheduling with strict RAW/WAR/WAW/Memory DAG edges and pressure guard.
  ;; Returns (cons scheduled-list reordered?).
  (let ((m (length inst-list)))
    (cond
      ((< m 2)
       (cons inst-list #f))
      ((> m max-region)
       (%sched-bump-stat! 3 1)
       (cons inst-list #f))
      (else
       (let* ((ivec (list->vector inst-list))
              (svec (make-vector m #f))
              (lat-vec (make-vector m 1))
              (succs-vec (make-vector m '()))
              (raw-succs-vec (make-vector m '()))
              (raw-preds-vec (make-vector m '()))
              (in-deg (make-vector m 0))
              (fuel-box (cons (if (and (integer? fuel-init) (> fuel-init 0))
                                  fuel-init
                                  (+ 1024 (* 4 (* m m))))
                              '())))
         (let init ((i 0))
           (if (< i m)
               (let* ((inst (vector-ref ivec i))
                      (sem (sem-fn inst)))
                 (vector-set! svec i sem)
                 (vector-set! lat-vec i (latency-fn inst sem))
                 (init (+ i 1)))))
         ;; 1. Build exact dependence DAG for all pairs 0 <= i < j < m
         (let outer ((i 0))
           (if (and (< i m) (> (car fuel-box) 0))
               (let* ((ii (vector-ref ivec i))
                      (si (vector-ref svec i))
                      (ri (vector-ref si 0))
                      (wi (vector-ref si 1))
                      (mri (vector-ref si 2))
                      (mwi (vector-ref si 3))
                      (lati (vector-ref lat-vec i)))
                 (let inner ((j (+ i 1)))
                   (if (and (< j m) (> (car fuel-box) 0))
                       (begin
                         (set-car! fuel-box (- (car fuel-box) 1))
                         (let* ((ij (vector-ref ivec j))
                                (sj (vector-ref svec j))
                                (rj (vector-ref sj 0))
                                (wj (vector-ref sj 1))
                                (mrj (vector-ref sj 2))
                                (mwj (vector-ref sj 3))
                                (raw? (not (= (bitwise-and wi rj) 0)))
                                (war? (not (= (bitwise-and ri wj) 0)))
                                (waw? (not (= (bitwise-and wi wj) 0)))
                                (mem-haz?
                                 (and (or mwi mwj)
                                      (or mri mwi)
                                      (or mrj mwj)
                                      (mem-alias?-fn ii si ij sj i j ivec svec))))
                           (if (or raw? war? waw? mem-haz?)
                               (let* ((w0 (if raw? lati 0))
                                      (w1 (if (and waw? (> 1 w0)) 1 w0))
                                      (w2 (if mem-haz?
                                              (let ((mw (if mwi 2 1)))
                                                (if (> mw w1) mw w1))
                                              w1)))
                                 (%sched-add-edge! succs-vec raw-succs-vec in-deg i j w2 raw?)
                                 (if (and raw? (not (memv i (vector-ref raw-preds-vec j))))
                                     (vector-set! raw-preds-vec j (cons i (vector-ref raw-preds-vec j)))))))
                         (inner (+ j 1)))))
                 (outer (+ i 1)))))
         (if (<= (car fuel-box) 0)
             (begin
               (%sched-bump-stat! 3 1)
               (cons inst-list #f))
             ;; 2. Compute backward critical-path heights
             (let ((height (make-vector m 1))
                   (earliest (make-vector m 0))
                   (rem-cons (make-vector m 0))
                   (baseline-peak (%sched-compute-baseline-peak m raw-succs-vec raw-preds-vec)))
               (let hloop ((i (- m 1)))
                 (if (>= i 0)
                     (let* ((lati (vector-ref lat-vec i))
                            (max-succ
                             (let sl ((es (vector-ref succs-vec i)) (mx 0))
                               (if (null? es)
                                   mx
                                   (let* ((v (caar es))
                                          (ew (cdar es))
                                          (cand (+ ew (vector-ref height v))))
                                     (sl (cdr es) (if (> cand mx) cand mx)))))))
                       (vector-set! height i (if (> max-succ lati) max-succ lati))
                       (vector-set! rem-cons i (length (vector-ref raw-succs-vec i)))
                       (hloop (- i 1)))))
               ;; 3. Priority List Scheduling with register-pressure guard
               (let* ((pressure-limit (+ baseline-peak pressure-cap))
                      (init-ready
                       (let rl ((i (- m 1)) (acc '()))
                         (if (< i 0)
                             acc
                             (rl (- i 1)
                                 (if (= (vector-ref in-deg i) 0) (cons i acc) acc))))))
                 (let sloop ((ready init-ready) (cycle 0) (cur-live 0) (out-idx-rev '()) (steps 0))
                   (cond
                     ((null? ready)
                      (if (= steps m)
                          (let* ((order (reverse out-idx-rev))
                                 (reordered?
                                  (let chk ((xs order) (idx 0))
                                    (and (pair? xs)
                                         (or (not (= (car xs) idx))
                                             (chk (cdr xs) (+ idx 1)))))))
                            (if reordered?
                                (cons (map (lambda (k) (vector-ref ivec k)) order) #t)
                                (cons inst-list #f)))
                          ;; Fail-Closed: incomplete permutation -> preserve original
                          (cons inst-list #f)))
                     ((>= steps m)
                      (cons inst-list #f))
                     (else
                      ;; Advance cycle if every ready node is stalled on latency
                      (let* ((min-e
                              (let ml ((rs ready) (me 999999999))
                                (if (null? rs) me
                                    (let ((ei (vector-ref earliest (car rs))))
                                      (ml (cdr rs) (if (< ei me) ei me))))))
                             (cur-cycle (if (> min-e cycle) min-e cycle))
                             ;; Compute pressure delta for a candidate node
                             (delta-of
                              (lambda (u)
                                (let ((freed
                                       (let fl ((ps (vector-ref raw-preds-vec u)) (c 0))
                                         (if (null? ps) c
                                             (fl (cdr ps)
                                                 (if (= (vector-ref rem-cons (car ps)) 1) (+ c 1) c)))))
                                      (added (if (> (length (vector-ref raw-succs-vec u)) 0) 1 0)))
                                  (- added freed))))
                             ;; Pick best ready node:
                             ;;   (1) ready at cur-cycle (earliest <= cur-cycle)
                             ;;   (2) within pressure-limit
                             ;;   (3) highest critical-path height
                             ;;   (4) lowest original index (deterministic tie-break)
                             (best
                              (let pl ((rs ready) (b #f) (b-now? #f) (b-pok? #f) (b-h -1))
                                (if (null? rs)
                                    b
                                    (let* ((u (car rs))
                                           (u-now? (<= (vector-ref earliest u) cur-cycle))
                                           (u-pok? (<= (+ cur-live (delta-of u)) pressure-limit))
                                           (u-h (vector-ref height u))
                                           (better?
                                            (cond
                                              ((not b) #t)
                                              ((and u-now? (not b-now?)) #t)
                                              ((and (not u-now?) b-now?) #f)
                                              ((and u-pok? (not b-pok?)) #t)
                                              ((and (not u-pok?) b-pok?) #f)
                                              ((> u-h b-h) #t)
                                              ((< u-h b-h) #f)
                                              (else (< u b)))))
                                      (if better?
                                          (pl (cdr rs) u u-now? u-pok? u-h)
                                          (pl (cdr rs) b b-now? b-pok? b-h)))))))
                        ;; Update live pressure counters for chosen node
                        (let ((freed
                               (let fl ((ps (vector-ref raw-preds-vec best)) (c 0))
                                 (if (null? ps) c
                                     (let* ((p (car ps))
                                            (r (- (vector-ref rem-cons p) 1)))
                                       (vector-set! rem-cons p r)
                                       (fl (cdr ps) (if (= r 0) (+ c 1) c))))))
                              (added (if (> (length (vector-ref raw-succs-vec best)) 0) 1 0))
                              (rem-ready
                               (let rm ((rs ready) (acc '()))
                                 (if (null? rs)
                                     (reverse acc)
                                     (rm (cdr rs) (if (= (car rs) best) acc (cons (car rs) acc)))))))
                          ;; Release newly ready successors and update earliest cycles
                          (let ((next-ready
                                 (let ul ((es (vector-ref succs-vec best)) (acc rem-ready))
                                   (if (null? es)
                                       acc
                                       (let* ((v (caar es))
                                              (ew (cdar es))
                                              (ready-at (+ cur-cycle ew))
                                              (nd (- (vector-ref in-deg v) 1)))
                                         (if (> ready-at (vector-ref earliest v))
                                             (vector-set! earliest v ready-at))
                                         (vector-set! in-deg v nd)
                                         (ul (cdr es) (if (= nd 0) (cons v acc) acc)))))))
                            (sloop next-ready
                                   (+ cur-cycle 1)
                                   (+ (- cur-live freed) added)
                                   (cons best out-idx-rev)
                                   (+ steps 1))))))))))))))))

(define (backend-dag-schedule-insts-with-desc insts desc max-region pressure-cap)
  ;; Generic instruction-stream scheduler parameterized by target descriptor:
  ;;   desc = #(sem-fn latency-fn barrier?-fn mem-alias?-fn)
  ;; Bundles (%loc ...) metadata with its immediately following instruction so
  ;; debug line annotations never fragment straight-line scheduling regions.
  (let ((sem-fn       (vector-ref desc 0))
        (latency-fn   (vector-ref desc 1))
        (barrier?-fn  (vector-ref desc 2))
        (mem-alias?-fn (vector-ref desc 3)))
    (if (or (null? insts) (null? (cdr insts)))
        insts
        (let* ((flush-region
                (lambda (reg-rev acc-rev changed-box)
                  ;; reg-rev is a reversed list of (locs-fwd . inst) bundles.
                  (if (null? reg-rev)
                      acc-rev
                      (let* ((bundles (reverse reg-rev))
                             (m (length bundles)))
                        (if (< m 2)
                            (let ((b0 (car bundles)))
                              (cons (cdr b0) (append (reverse (car b0)) acc-rev)))
                            (let* ((raw-insts (map (lambda (b) (cdr b)) bundles))
                                   (has-locs? (let cl ((bs bundles))
                                                (and (pair? bs)
                                                     (or (pair? (caar bs)) (cl (cdr bs))))))
                                   (res (backend-dag-schedule-region
                                         raw-insts sem-fn latency-fn mem-alias?-fn
                                         pressure-cap max-region (+ 1024 (* 4 (* m m)))))
                                   (sched-insts (car res))
                                   (reordered? (cdr res)))
                              (%sched-bump-stat! 0 1)
                              (if reordered?
                                  (begin
                                    (%sched-bump-stat! 1 m)
                                    (set-car! changed-box #t)))
                              (if (not has-locs?)
                                  (append (reverse sched-insts) acc-rev)
                                  ;; Re-attach bundled %loc annotations to their exact instructions
                                  (let ((used (make-vector m #f))
                                        (bvec (list->vector bundles)))
                                    (let emit ((xs sched-insts) (out acc-rev))
                                      (if (null? xs)
                                          out
                                          (let* ((si (car xs))
                                                 (idx (let fi ((k 0))
                                                        (cond
                                                          ((>= k m) #f)
                                                          ((and (not (vector-ref used k))
                                                                (eq? (cdr (vector-ref bvec k)) si))
                                                           k)
                                                          (else (fi (+ k 1))))))
                                                 (locs (if idx
                                                           (begin
                                                             (vector-set! used idx #t)
                                                             (car (vector-ref bvec idx)))
                                                           '())))
                                            (emit (cdr xs)
                                                  (cons si (append (reverse locs) out))))))))))))))
               (changed-box (cons #f '())))
          (let loop ((xs insts) (pending-locs-rev '()) (reg-rev '()) (acc-rev '()))
            (if (null? xs)
                (let* ((acc1 (flush-region reg-rev acc-rev changed-box))
                       (acc2 (append pending-locs-rev acc1)))
                  (if (car changed-box) (reverse acc2) insts))
                (let ((inst (car xs)))
                  (if (and (pair? inst) (eq? (car inst) '%loc))
                      (loop (cdr xs) (cons inst pending-locs-rev) reg-rev acc-rev)
                      (let* ((sem (sem-fn inst))
                             (bar? (barrier?-fn inst sem)))
                        (if bar?
                            (begin
                              (%sched-bump-stat! 2 1)
                              (let* ((acc1 (flush-region reg-rev acc-rev changed-box))
                                     (acc2 (cons inst (append pending-locs-rev acc1))))
                                (loop (cdr xs) '() '() acc2)))
                            (loop (cdr xs)
                                  '()
                                  (cons (cons (reverse pending-locs-rev) inst) reg-rev)
                                  acc-rev)))))))))))

;;; -----------------------------------------------------------------------
;;; 2. x86-64 L_asm_x86 Specialization (Powered by Pass 143d Allow-List)
;;; -----------------------------------------------------------------------

(define (x86-sched-is-barrier? inst sem)
  ;; Fail-Closed CWE-362 barrier classification:
  ;; Never reorder across %raw-asm / %inline-asm, control-flow, calls,
  ;; %safepoint-poll, atomics/fences, traps (idiv/div/ud2), push/pop,
  ;; rsp/rbp writes, set/cmov, or opaque unknown instructions.
  (cond
    ((not (pair? inst)) #t)
    ((not (eq? (vector-ref sem 4) 'seq)) #t)
    ((and (not (eq? (car *backend-gc-mode*) 'c-tu))
          (eq? (car inst) 'mov)
          (= (length inst) 3)
          (memq (cadr inst) '(rax %rax))
          (pair? (caddr inst))
          (let ((s (caddr inst)))
            (or (and (eq? (car s) '%mem)
                     (= (length s) 3)
                     (memq (cadr s) '(rax %rax))
                     (or (eqv? (caddr s) -1) (eqv? (caddr s) 7)))
                (and (eq? (car s) '%disp)
                     (= (length s) 3)
                     (memq (caddr s) '(rax %rax))
                     (or (eqv? (cadr s) -1) (eqv? (cadr s) 7))))))
     #t)
    ((and (= (vector-ref sem 0) *x86-cfg-all-regs*)
          (= (vector-ref sem 1) *x86-cfg-all-regs*))
     #t)
    ;; Any write to rsp (bit 4 = 16) or rbp (bit 5 = 32) is a hard stack barrier
    ((not (= (bitwise-and (vector-ref sem 1) 48) 0)) #t)
    (else
     (let ((op (car inst)))
       (if (memq op '(%label %p2align %align %raw-asm %inline-asm
                      %safepoint %safepoint-poll %managed-safepoint-poll
                      call call-ind jmp jmp-ind jmp-jt jcc ret ud2
                      syscall push pop leave cld rep-movsb
                      idiv div cqo
                      mfence lfence sfence lock xchg cmpxchg
                      lock-xadd lock-cmpxchg
                      set setcc cmov))
           #t
           #f)))))

(define (x86-sched-inst-latency inst sem)
  ;; Cycle latency model for x86-64 out-of-order/in-order scheduling priority.
  (if (not (pair? inst))
      1
      (let ((op (car inst))
            (mr (vector-ref sem 2))
            (mw (vector-ref sem 3)))
        (cond
          ((memq op '(divsd divpd)) 14)
          ((memq op '(mulsd mulpd)) 5)
          ((memq op '(addsd subsd addpd subpd cvtsi2sd cvttsd2si ucomisd)) 4)
          ((and mr (not mw)) 4)
          ((eq? op 'imul) 3)
          ((memq op '(paddd psubd paddq psubq pxor pand por shufpd pshufd unpcklpd)) 2)
          (else 1)))))

(define (%x86-sched-size->bytes sz)
  (case sz
    ((byte b i8 u8) 1)
    ((word w i16 u16) 2)
    ((dword d l i32 u32 f32) 4)
    ((qword q i64 u64 f64) 8)
    ((xmmword oword v128) 16)
    (else #f)))

(define (%x86-sched-extract-mem-desc inst)
  ;; Extracts (base-idx off width) ONLY for simple constant-displacement memory
  ;; operands with exact statically known byte width; returns #f otherwise (Fail-Closed).
  (if (not (pair? inst))
      #f
      (let* ((op (car inst))
             (default-w
              (case op
                ((movsd) 8)
                ((movss movd) 4)
                ((movq) 8)
                ((movupd movdqu addpd subpd mulpd divpd paddd psubd paddq psubq pxor pand por) 16)
                ((addsd subsd mulsd divsd ucomisd cvtsi2sd cvttsd2si) 8)
                ((movsxd) 4)
                ((mov lea add sub imul and or xor cmp test) 8)
                (else #f)))
             (parse-opnd
              (lambda (opnd w-hint)
                (and (pair? opnd)
                     (case (car opnd)
                       ((%stack)
                        (and (= (length opnd) 2) (integer? (cadr opnd)) w-hint
                             (list 4 (cadr opnd) w-hint)))
                       ((%disp)
                        (and (= (length opnd) 3) (integer? (cadr opnd)) w-hint
                             (let ((bi (x86-cfg-reg->idx (caddr opnd))))
                               (and bi (list bi (cadr opnd) w-hint)))))
                       ((%mem)
                        (and (= (length opnd) 3) (integer? (caddr opnd)) w-hint
                             (let ((bi (x86-cfg-reg->idx (cadr opnd))))
                               (and bi (list bi (caddr opnd) w-hint)))))
                       ((%mem-typed)
                        (and (= (length opnd) 4) (integer? (cadddr opnd))
                             (let ((w (%x86-sched-size->bytes (cadr opnd)))
                                   (bi (x86-cfg-reg->idx (caddr opnd))))
                               (and w bi (list bi (cadddr opnd) w)))))
                       (else #f))))))
        (cond
          ((eq? op 'lea) #f)
          ((memq op '(mov-sized movzx-sized movsx))
           (if (= (length inst) 4)
               (let ((w (%x86-sched-size->bytes (cadr inst))))
                 (or (parse-opnd (caddr inst) w)
                     (parse-opnd (cadddr inst) w)))
               #f))
          ((>= (length inst) 3)
           (or (parse-opnd (cadr inst) default-w)
               (parse-opnd (caddr inst) default-w)))
          (else #f)))))

(define (x86-sched-mem-may-alias? inst-i sem-i inst-j sem-j i j ivec svec)
  ;; Fail-Closed CWE-362 memory alias predicate:
  ;; Returns #f ONLY when BOTH accesses are constant-displacement accesses off the
  ;; exact same unmodified base register with strictly non-overlapping byte ranges.
  ;; Otherwise returns #t (may alias -> enforce scheduling order edge).
  (let ((di (%x86-sched-extract-mem-desc inst-i))
        (dj (%x86-sched-extract-mem-desc inst-j)))
    (if (not (and di dj (= (car di) (car dj))))
        #t
        (let* ((base-idx (car di))
               (base-mask (x86-cfg-bit-idx->mask base-idx))
               (off-i (cadr di))
               (w-i (caddr di))
               (off-j (cadr dj))
               (w-j (caddr dj))
               (disjoint? (or (<= (+ off-i w-i) off-j)
                              (<= (+ off-j w-j) off-i))))
          (if (not disjoint?)
              #t
              ;; Verify base register is never written anywhere in [i..j]
              (let chk ((k i))
                (if (> k j)
                    #f
                    (if (not (= (bitwise-and (vector-ref (vector-ref svec k) 1) base-mask) 0))
                        #t
                        (chk (+ k 1))))))))))

(define (x86-sched-make-descriptor)
  (vector x86-inst-semantics
          x86-sched-inst-latency
          x86-sched-is-barrier?
          x86-sched-mem-may-alias?))

(define (x86-dag-schedule-insts insts)
  (if (or (not (x86-dag-sched-enabled?))
          (null? insts)
          (null? (cdr insts)))
      insts
      (backend-dag-schedule-insts-with-desc
       insts
       (x86-sched-make-descriptor)
       (x86-dag-sched-max-region)
       (x86-dag-sched-pressure-cap))))

(define (x86-dag-schedule-program prog)
  (if (not (x86-dag-sched-enabled?))
      prog
      (x86-transform-inst-lists prog x86-dag-schedule-insts)))
