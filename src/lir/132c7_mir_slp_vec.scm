;;; =======================================================================
;;; Pass 132c7: Intra-Basic-Block SLP Auto-Vectorization (SSE2 / Multi-Target)
;;; Path: src/lir/132c7_mir_slp_vec.scm
;;; Conforms to DSN-33-12 Phase O4, DSN-33-13 & Issue #1300
;;;
;;; Capabilities:
;;;   1. Intra-basic-block SLP vectorization for BOTH:
;;;      - Generic MIR SSA (%block CFG) basic blocks (virtual registers)
;;;      - C99 flat-label LIR straight-line & unrolled loop blocks (phys regs)
;;;   2. Supported 128-bit lane-independent vector packs:
;;;      - 2x f64 : %fadd/%fsub/%fmul/%fdiv -> %vadd/%vsub/%vmul/%vdiv-f64x2
;;;      - 4x i32 : %add/%sub/%bit-xor/%bit-and/%bit-or -> %vadd/%vsub-i32x4 / %v{xor,and,or}-128
;;;      - 2x i64 : %add/%sub/%bit-xor/%bit-and/%bit-or -> %vadd/%vsub-i64x2 / %v{xor,and,or}-128
;;;   3. Strict Fail-Closed Safety (CWE-119/125/787/400 & IEEE 754):
;;;      - Always emits unaligned 128-bit %vload-128 / %vstore-128 (movupd)
;;;      - Strict alias/dependence check: requires same-base disjoint constant
;;;        offsets OR #1311 PCO pco-fn-disjoint-base-pairs (restrict) proof
;;;      - Never packs across %safepoint-poll, calls, %inline-asm, atomics,
;;;        or non-associative FP reductions
;;;      - Profitability cost model: emits vector tree only when vec-cost < scalar-cost
;;;      - Explicit fuel/depth/block-size caps (SAST-SELFHOST-008-FUEL)
;;;
;;; Self-hosting constraints:
;;;   - Binary + and * only, zero lexical set!, zero first-class car/cdr
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Budgets & Statistics
;;; -----------------------------------------------------------------------

(define *mir-slp-max-block-insts* (cons 512 '()))
(define *mir-slp-max-tree-depth* (cons 8 '()))
(define *mir-slp-max-fuel* (cons 512 '()))

(define (mir-slp-max-block-insts) (car *mir-slp-max-block-insts*))
(define (set-mir-slp-max-block-insts! n) (set-car! *mir-slp-max-block-insts* n))
(define (mir-slp-max-tree-depth) (car *mir-slp-max-tree-depth*))
(define (set-mir-slp-max-tree-depth! n) (set-car! *mir-slp-max-tree-depth* n))
(define (mir-slp-max-fuel) (car *mir-slp-max-fuel*))
(define (set-mir-slp-max-fuel! n) (set-car! *mir-slp-max-fuel* n))

;; Stats vector: #(blocks-visited trees-vectorized alias-rejects cost-rejects)
(define *mir-slp-stats* (make-vector 4 0))

(define (reset-mir-slp-stats!)
  (vector-set! *mir-slp-stats* 0 0)
  (vector-set! *mir-slp-stats* 1 0)
  (vector-set! *mir-slp-stats* 2 0)
  (vector-set! *mir-slp-stats* 3 0)
  #t)

(define (mir-slp-stats)
  (list (cons 'blocks-visited (vector-ref *mir-slp-stats* 0))
        (cons 'trees-vectorized (vector-ref *mir-slp-stats* 1))
        (cons 'alias-rejects (vector-ref *mir-slp-stats* 2))
        (cons 'cost-rejects (vector-ref *mir-slp-stats* 3))))

(define (%slp-stat-inc! idx)
  (vector-set! *mir-slp-stats* idx (+ (vector-ref *mir-slp-stats* idx) 1)))

(define *slp-forbidden-ops*
  '(%call %direct-call %c-call %call-foreign %call-indirect %call-closure
    %tail-call-closure %syscall %inline-asm %memory-fence
    %safepoint-poll %managed-safepoint-poll
    %atomic-cas! %c-atomic-load %c-atomic-store %c-atomic-xchg
    %c-atomic-cmpxchg %c-atomic-fetch-op
    %c-alloca %c-sp-adjust %capture-cc %push-handler %pop-handler %raise
    %alloc %alloc-stack %managed-alloc %managed-alloc-stack))

(define *slp-phys-freg-pool*
  '(%f1 %f2 %f3 %f4 %f5 %f6 %f7 %f8 %f9 %f10 %f11 %f12 %f13))

;;; -----------------------------------------------------------------------
;;; 2. Register, Operand & Linear Address Helpers
;;; -----------------------------------------------------------------------

(define (%slp-reg-key opnd)
  (cond
    ((symbol? opnd) opnd)
    ((and (pair? opnd) (eq? (car opnd) '%freg) (pair? (cdr opnd)) (symbol? (cadr opnd)))
     (cadr opnd))
    ((and (pair? opnd) (eq? (car opnd) '%reg) (pair? (cdr opnd)))
     (let ((inner (if (pair? (cddr opnd)) (caddr opnd) (cadr opnd))))
       (if (symbol? inner) inner #f)))
    (else #f)))

(define (%slp-phys-freg? sym)
  (and (symbol? sym)
       (if (memq sym '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                       %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15
                       %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5 %xmm6 %xmm7
                       %xmm8 %xmm9 %xmm10 %xmm11 %xmm12 %xmm13 %xmm14 %xmm15))
           #t #f)))

(define (%slp-elem-class mty)
  (cond
    ((eq? mty 'f64) 'f64)
    ((memq mty '(i32 u32)) 'i32)
    ((memq mty '(i64 u64 ptr raw-bits)) 'i64)
    (else #f)))

(define (%slp-class-lanes cls)
  (if (eq? cls 'i32) 4 2))

(define (%slp-class-width cls)
  (if (eq? cls 'i32) 4 8))

(define (%slp-vector-opcode cls op)
  (cond
    ((eq? cls 'f64)
     (case op
       ((%fadd) '%vadd-f64x2)
       ((%fsub) '%vsub-f64x2)
       ((%fmul) '%vmul-f64x2)
       ((%fdiv) '%vdiv-f64x2)
       (else #f)))
    ((eq? cls 'i32)
     (case op
       ((%add %raw-add) '%vadd-i32x4)
       ((%sub %raw-sub) '%vsub-i32x4)
       ((%bit-xor) '%vxor-128)
       ((%bit-and) '%vand-128)
       ((%bit-or) '%vor-128)
       (else #f)))
    ((eq? cls 'i64)
     (case op
       ((%add %raw-add) '%vadd-i64x2)
       ((%sub %raw-sub) '%vsub-i64x2)
       ((%bit-xor) '%vxor-128)
       ((%bit-and) '%vand-128)
       ((%bit-or) '%vor-128)
       (else #f)))
    (else #f)))

(define (%slp-commutative-op? op)
  (if (memq op '(%fadd %fmul %add %raw-add %bit-xor %bit-and %bit-or)) #t #f))

;; Linear address representation:
;;   (list 'lin-const c)
;;   (list 'lin-var sym scale off)             ; sym * scale + off
;;   (list 'lin-addr base-sym idx-sym scale off) ; base + idx*scale + off (idx-sym may be #f)

(define (%slp-lin-add-const e c)
  (if (not e)
      #f
      (case (car e)
        ((lin-const) (list 'lin-const (+ (cadr e) c)))
        ((lin-var)   (list 'lin-var (cadr e) (caddr e) (+ (cadddr e) c)))
        ((lin-addr)  (list 'lin-addr (cadr e) (caddr e) (cadddr e) (+ (list-ref e 4) c)))
        (else #f))))

(define (%slp-lin-shl e k)
  (if (or (not e) (not (integer? k)) (< k 0) (> k 3))
      #f
      (let ((mult (case k ((0) 1) ((1) 2) ((2) 4) ((3) 8) (else 1))))
        (case (car e)
          ((lin-const) (list 'lin-const (* (cadr e) mult)))
          ((lin-var)
           (let ((ns (* (caddr e) mult)))
             (if (<= ns 8)
                 (list 'lin-var (cadr e) ns (* (cadddr e) mult))
                 #f)))
          (else #f)))))

(define (%slp-lin-add e1 e2)
  (if (or (not e1) (not e2))
      #f
      (let ((t1 (car e1)) (t2 (car e2)))
        (cond
          ((eq? t2 'lin-const) (%slp-lin-add-const e1 (cadr e2)))
          ((eq? t1 'lin-const) (%slp-lin-add-const e2 (cadr e1)))
          ;; (lin-var base 1 c1) + (lin-var idx s c2) -> (lin-addr base idx s (+ c1 c2))
          ((and (eq? t1 'lin-var) (eq? t2 'lin-var) (= (caddr e1) 1) (not (eq? (cadr e1) (cadr e2))))
           (list 'lin-addr (cadr e1) (cadr e2) (caddr e2) (+ (cadddr e1) (cadddr e2))))
          ((and (eq? t1 'lin-var) (eq? t2 'lin-var) (= (caddr e2) 1) (not (eq? (cadr e1) (cadr e2))))
           (list 'lin-addr (cadr e2) (cadr e1) (caddr e1) (+ (cadddr e1) (cadddr e2))))
          (else #f)))))

(define (%slp-lin-to-mem-addr base-lin off-opnd env-lookup-lin)
  ;; Combines base register's linear expr with LIR offset operand into (lin-addr b i s off)
  (let ((b-addr
         (cond
           ((not base-lin) #f)
           ((eq? (car base-lin) 'lin-addr) base-lin)
           ((and (eq? (car base-lin) 'lin-var) (= (caddr base-lin) 1))
            (list 'lin-addr (cadr base-lin) #f 0 (cadddr base-lin)))
           (else #f))))
    (cond
      ((not b-addr) #f)
      ((integer? off-opnd)
       (%slp-lin-add-const b-addr off-opnd))
      ((and (pair? off-opnd) (eq? (car off-opnd) '%sib) (= (length off-opnd) 4))
       (let* ((idx-k (%slp-reg-key (cadr off-opnd)))
              (sc (caddr off-opnd))
              (dp (cadddr off-opnd))
              (idx-lin (and idx-k (env-lookup-lin idx-k))))
         (if (and (not (caddr b-addr)) idx-lin (eq? (car idx-lin) 'lin-var) (= (caddr idx-lin) 1))
             (list 'lin-addr (cadr b-addr) (cadr idx-lin) sc (+ (list-ref b-addr 4) (+ (* (cadddr idx-lin) sc) dp)))
             #f)))
      ((%slp-reg-key off-opnd)
       => (lambda (ok)
            (let ((olin (env-lookup-lin ok)))
              (if (and (not (caddr b-addr)) olin)
                  (cond
                    ((eq? (car olin) 'lin-const)
                     (%slp-lin-add-const b-addr (cadr olin)))
                    ((eq? (car olin) 'lin-var)
                     (list 'lin-addr (cadr b-addr) (cadr olin) (caddr olin) (+ (list-ref b-addr 4) (cadddr olin))))
                    (else #f))
                  #f))))
      (else #f))))

(define (%slp-addrs-proved-disjoint? a1 w1 a2 w2 disjoint-pairs)
  ;; Fail-Closed alias checker (CWE-119/125/787).
  (if (or (not a1) (not a2)
          (not (eq? (car a1) 'lin-addr))
          (not (eq? (car a2) 'lin-addr)))
      #f
      (let ((b1 (cadr a1)) (i1 (caddr a1)) (s1 (cadddr a1)) (o1 (list-ref a1 4))
            (b2 (cadr a2)) (i2 (caddr a2)) (s2 (cadddr a2)) (o2 (list-ref a2 4)))
        (cond
          ((and (eq? b1 b2) (eq? i1 i2) (= s1 s2))
           (or (<= (+ o1 w1) o2) (<= (+ o2 w2) o1)))
          ((pco-bases-non-overlapping? b1 b2 disjoint-pairs)
           (proof-stat-inc! 7)
           #t)
          (else #f)))))

;;; -----------------------------------------------------------------------
;;; 3. Intra-Block Value-DAG Builder
;;; -----------------------------------------------------------------------
;;; Node vector: #(id inst-idx kind op-or-mty args addr-expr orig-opnd def-key)
;;;   kind: 'live-in | 'const | 'load | 'store | 'op | 'copy | 'sext32 | 'other

(define (%slp-make-node id iidx kind op args addr orig defk)
  (vector id iidx kind op args addr orig defk))

(define (%slp-node-id n) (vector-ref n 0))
(define (%slp-node-iidx n) (vector-ref n 1))
(define (%slp-node-kind n) (vector-ref n 2))
(define (%slp-node-op n) (vector-ref n 3))
(define (%slp-node-args n) (vector-ref n 4))
(define (%slp-node-addr n) (vector-ref n 5))
(define (%slp-node-orig n) (vector-ref n 6))
(define (%slp-node-defk n) (vector-ref n 7))

(define (%slp-inst-def-key inst)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((memq op '(%mov %fmov %load %load-byte-zx %add %raw-add %sub %raw-sub
                      %imul %raw-mul %bit-and %bit-or %bit-xor %shl %shr %sar
                      %neg %not %inc %fadd %fsub %fmul %fdiv %sitofp %uitofp
                      %fptosi %fptoui %bitcast-f64-to-i64 %bitcast-i64-to-f64
                      %set-boolean %setb %setbe %seta %setae %code-ref %blockaddr
                      %str-ref %global-ref %global-addr %c-tls-addr
                      %vload-128 %vmov-128 %vadd-f64x2 %vsub-f64x2 %vmul-f64x2 %vdiv-f64x2
                      %vadd-i32x4 %vsub-i32x4 %vadd-i64x2 %vsub-i64x2
                      %vxor-128 %vand-128 %vor-128 %vpack-f64x2 %vextract-f64x2
                      %vsplat-i32x4 %vsplat-i64x2))
           (and (>= (length inst) 2) (%slp-reg-key (cadr inst))))
          ((memq op '(%load-typed %trunc %zext %sext %fneg %fpext %fptrunc %c-bitop))
           (and (>= (length inst) 3) (%slp-reg-key (caddr inst))))
          (else #f)))))

(define (%slp-inst-use-keys inst)
  ;; Returns list of reg-keys read by inst
  (if (not (pair? inst))
      '()
      (let ((op (car inst))
            (acc-box (cons '() '())))
        (letrec ((scan (lambda (x)
                         (let ((k (%slp-reg-key x)))
                           (cond
                             (k
                              (if (not (memq k (car acc-box)))
                                  (set-car! acc-box (cons k (car acc-box)))))
                             ((pair? x)
                              (if (not (memq (car x) '(%label %loc %global-addr %c-tls-addr %code-ref %blockaddr %str-ref)))
                                  (begin (scan (car x)) (scan (cdr x))))))))))
          (cond
            ((memq op '(%label %loc %nop)) '())
            ((memq op '(%mov %fmov %load %load-byte-zx %sitofp %uitofp %fptosi %fptoui
                        %bitcast-f64-to-i64 %bitcast-i64-to-f64 %vload-128 %vmov-128
                        %vpack-f64x2 %vextract-f64x2 %vsplat-i32x4 %vsplat-i64x2))
             (scan (cddr inst))
             (car acc-box))
            ((memq op '(%load-typed %trunc %zext %sext %fneg %fpext %fptrunc %c-bitop))
             (scan (cdddr inst))
             (car acc-box))
            (else
             (scan (cdr inst))
             (car acc-box)))))))

(define (%slp-analyze-block insts)
  ;; Builds Value-DAG, memory op log, per-inst reg-delta snapshots, and address producer deps.
  ;; Returns vector: #(nodes-vec mem-ops stores reg-env-at-pos addr-deps-vec)
  (let* ((n (length insts))
         (nodes-box (cons '() '()))
         (next-id-box (cons 0 '()))
         (val-env-box (cons '() '()))   ;; alist: reg-key -> node-id
         (lin-env-box (cons '() '()))   ;; alist: reg-key -> lin-expr
         (live-nodes-box (cons '() '())) ;; alist: reg-key -> live-in node-id
         (mem-ops-box (cons '() '()))   ;; list of #(iidx addr width is-store? node-id)
         (stores-box (cons '() '()))    ;; list of store node-ids
         (lin-snaps (make-vector (+ n 1) '()))
         (val-snaps (make-vector (+ n 1) '()))
         (orig-map-box (cons '() '()))
         (addr-deps (make-vector n '()))) ;; per inst-idx: list of producer inst-idxs for base/offset
    (let*
      ((note-orig!
        (lambda (k opnd)
          (if (and k (not (assq k (car orig-map-box))))
              (set-car! orig-map-box (cons (cons k opnd) (car orig-map-box))))))
       (add-node!
        (lambda (iidx kind op args addr orig defk)
          (let* ((id (car next-id-box))
                 (nd (%slp-make-node id iidx kind op args addr orig defk)))
            (set-car! next-id-box (+ id 1))
            (set-car! nodes-box (cons nd (car nodes-box)))
            id)))
       (get-val
        (lambda (opnd)
          (cond
            ((integer? opnd)
             (add-node! -1 'const 'imm '() (list 'lin-const opnd) opnd #f))
            ((%slp-reg-key opnd)
             => (lambda (k)
                  (note-orig! k opnd)
                  (let ((hit (assq k (car val-env-box))))
                    (if hit
                        (cdr hit)
                        (let ((lh (assq k (car live-nodes-box))))
                          (if lh
                              (cdr lh)
                              (let ((lid (add-node! -1 'live-in #f '() (list 'lin-var k 1 0) opnd k)))
                                (set-car! live-nodes-box (cons (cons k lid) (car live-nodes-box)))
                                lid)))))))
            (else
             (add-node! -1 'other #f '() #f opnd #f)))))
       (get-lin
        (lambda (k)
          (let ((hit (assq k (car lin-env-box))))
            (if hit (cdr hit) (list 'lin-var k 1 0)))))
       (set-val!
        (lambda (k id lin)
          (if k
              (begin
                (let ((vh (assq k (car val-env-box))))
                  (if vh (set-cdr! vh id) (set-car! val-env-box (cons (cons k id) (car val-env-box)))))
                (let ((lh (assq k (car lin-env-box))))
                  (if lh (set-cdr! lh lin) (set-car! lin-env-box (cons (cons k lin) (car lin-env-box)))))))))
       (clone-alist
        (lambda (xs)
          (map (lambda (p) (cons (car p) (cdr p))) xs))))
      (vector-set! lin-snaps 0 '())
      (vector-set! val-snaps 0 '())
      (let walk ((xs insts) (iidx 0))
        (if (pair? xs)
            (let ((inst (car xs)))
              (if (pair? inst)
                  (let ((op (car inst))
                        (len (length inst)))
                    (cond
                      ((and (memq op '(%mov %fmov)) (= len 3))
                       (let* ((dk (%slp-reg-key (cadr inst)))
                              (src (caddr inst))
                              (sid (get-val src))
                              (slin (cond
                                      ((integer? src) (list 'lin-const src))
                                      ((%slp-reg-key src) => (lambda (k) (get-lin k)))
                                      (else #f)))
                              (nid (add-node! iidx 'copy op (list sid) slin (cadr inst) dk)))
                         (note-orig! dk (cadr inst))
                         (set-val! dk nid slin)))
                      ((and (memq op '(%sext %zext %trunc)) (= len 4) (memq (cadr inst) '(i32 u32)))
                       (let* ((dk (%slp-reg-key (caddr inst)))
                              (sid (get-val (cadddr inst)))
                              (nid (add-node! iidx 'sext32 op (list sid) #f (caddr inst) dk)))
                         (set-val! dk nid #f)))
                      ((and (memq op '(%add %raw-add %sub %raw-sub %bit-xor %bit-and %bit-or %fadd %fsub %fmul %fdiv))
                            (= len 3))
                       (let* ((dk (%slp-reg-key (cadr inst)))
                              (lhs-id (get-val (cadr inst)))
                              (rhs-id (get-val (caddr inst)))
                              (l-lin (and dk (get-lin dk)))
                              (r-lin (cond
                                       ((integer? (caddr inst)) (list 'lin-const (caddr inst)))
                                       ((%slp-reg-key (caddr inst)) => (lambda (k) (get-lin k)))
                                       (else #f)))
                              (res-lin
                               (cond
                                 ((memq op '(%add %raw-add)) (%slp-lin-add l-lin r-lin))
                                 ((and (memq op '(%sub %raw-sub)) r-lin (eq? (car r-lin) 'lin-const))
                                  (%slp-lin-add-const l-lin (- 0 (cadr r-lin))))
                                 (else #f)))
                              (nid (add-node! iidx 'op op (list lhs-id rhs-id) res-lin (cadr inst) dk)))
                         (set-val! dk nid res-lin)))
                      ((and (eq? op '%shl) (= len 3) (integer? (caddr inst)))
                       (let* ((dk (%slp-reg-key (cadr inst)))
                              (lhs-id (get-val (cadr inst)))
                              (res-lin (and dk (%slp-lin-shl (get-lin dk) (caddr inst))))
                              (nid (add-node! iidx 'op op (list lhs-id) res-lin (cadr inst) dk)))
                         (set-val! dk nid res-lin)))
                      ((and (eq? op '%load-typed) (= len 5))
                       (let* ((mty (cadr inst))
                              (cls (%slp-elem-class mty))
                              (dk (%slp-reg-key (caddr inst)))
                              (bk (%slp-reg-key (cadddr inst)))
                              (off (list-ref inst 4))
                              (base-id (get-val (cadddr inst)))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) off get-lin)))
                              (w (if cls (%slp-class-width cls) 8))
                              (nid (add-node! iidx 'load (if cls cls mty) (list base-id) addr (caddr inst) dk)))
                         (vector-set! addr-deps iidx (list base-id))
                         (set-car! mem-ops-box (cons (vector iidx addr w #f nid) (car mem-ops-box)))
                         (set-val! dk nid #f)))
                      ((and (eq? op '%load) (= len 4))
                       (let* ((dk (%slp-reg-key (cadr inst)))
                              (bk (%slp-reg-key (caddr inst)))
                              (off (cadddr inst))
                              (base-id (get-val (caddr inst)))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) off get-lin)))
                              (nid (add-node! iidx 'load 'i64 (list base-id) addr (cadr inst) dk)))
                         (vector-set! addr-deps iidx (list base-id))
                         (set-car! mem-ops-box (cons (vector iidx addr 8 #f nid) (car mem-ops-box)))
                         (set-val! dk nid #f)))
                      ((and (eq? op '%store-typed) (= len 5))
                       (let* ((mty (cadr inst))
                              (cls (%slp-elem-class mty))
                              (bk (%slp-reg-key (caddr inst)))
                              (off (cadddr inst))
                              (val-op (list-ref inst 4))
                              (base-id (get-val (caddr inst)))
                              (val-id (get-val val-op))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) off get-lin)))
                              (w (if cls (%slp-class-width cls) 8))
                              (nid (add-node! iidx 'store (if cls cls mty) (list val-id base-id) addr (list mty val-op) #f)))
                         (vector-set! addr-deps iidx (list base-id))
                         (set-car! mem-ops-box (cons (vector iidx addr w #t nid) (car mem-ops-box)))
                         (if (and cls addr)
                             (set-car! stores-box (cons nid (car stores-box))))))
                      ((and (eq? op '%store) (= len 4))
                       (let* ((bk (%slp-reg-key (cadr inst)))
                              (off (caddr inst))
                              (val-op (cadddr inst))
                              (base-id (get-val (cadr inst)))
                              (val-id (get-val val-op))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) off get-lin)))
                              (nid (add-node! iidx 'store 'i64 (list val-id base-id) addr (list 'i64 val-op) #f)))
                         (vector-set! addr-deps iidx (list base-id))
                         (set-car! mem-ops-box (cons (vector iidx addr 8 #t nid) (car mem-ops-box)))
                         (if addr
                             (set-car! stores-box (cons nid (car stores-box))))))
                      ((eq? op '%vload-128)
                       (let* ((dk (%slp-reg-key (cadr inst)))
                              (bk (%slp-reg-key (caddr inst)))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) (cadddr inst) get-lin)))
                              (nid (add-node! iidx 'other op '() addr (cadr inst) dk)))
                         (set-car! mem-ops-box (cons (vector iidx addr 16 #f nid) (car mem-ops-box)))
                         (set-val! dk nid #f)))
                      ((eq? op '%vstore-128)
                       (let* ((bk (%slp-reg-key (cadr inst)))
                              (addr (and bk (%slp-lin-to-mem-addr (get-lin bk) (caddr inst) get-lin)))
                              (nid (add-node! iidx 'other op '() addr #f #f)))
                         (set-car! mem-ops-box (cons (vector iidx addr 16 #t nid) (car mem-ops-box)))))
                      ((memq op '(%store-byte %load-byte-zx))
                       (let ((dk (%slp-inst-def-key inst))
                             (is-st? (eq? op '%store-byte)))
                         (set-car! mem-ops-box (cons (vector iidx #f 1 is-st? -1) (car mem-ops-box)))
                         (if dk (set-val! dk (add-node! iidx 'other op '() #f #f dk) #f))))
                      (else
                       (let ((dk (%slp-inst-def-key inst)))
                         (if dk (set-val! dk (add-node! iidx 'other op '() #f #f dk) #f)))))))
              (vector-set! lin-snaps (+ iidx 1) (clone-alist (car lin-env-box)))
              (vector-set! val-snaps (+ iidx 1) (clone-alist (car val-env-box)))
              (walk (cdr xs) (+ iidx 1)))))
      (let ((nvec (list->vector (reverse (car nodes-box)))))
        (vector nvec
                (reverse (car mem-ops-box))
                (reverse (car stores-box))
                lin-snaps
                addr-deps
                val-snaps
                (car orig-map-box))))))

;;; -----------------------------------------------------------------------
;;; 4. Isomorphic SLP Tree Matching & Cost Model
;;; -----------------------------------------------------------------------

(define (%slp-unwrap-val nvec nid cls)
  ;; Follows 'copy chains (and trailing 'sext32 for i32 stores) to canonical producer node-id,
  ;; returning (cons canonical-nid visited-inst-idxs).
  (let lp ((cur nid) (idxs '()) (fuel 16))
    (if (<= fuel 0)
        (cons cur idxs)
        (let* ((nd (vector-ref nvec cur))
               (k (%slp-node-kind nd))
               (ii (%slp-node-iidx nd)))
          (cond
            ((eq? k 'copy)
             (lp (car (%slp-node-args nd)) (if (>= ii 0) (cons ii idxs) idxs) (- fuel 1)))
            ((and (eq? k 'sext32) (eq? cls 'i32))
             (lp (car (%slp-node-args nd)) (if (>= ii 0) (cons ii idxs) idxs) (- fuel 1)))
            (else
             (cons cur idxs)))))))

(define (%slp-all-same-eq? xs)
  (or (null? xs)
      (let ((first (car xs)))
        (let lp ((ys (cdr xs)))
          (or (null? ys)
              (and (eq? (car ys) first) (lp (cdr ys))))))))

(define (%slp-all-same-equal? xs)
  (or (null? xs)
      (let ((first (car xs)))
        (let lp ((ys (cdr xs)))
          (or (null? ys)
              (and (equal? (car ys) first) (lp (cdr ys))))))))

(define (%slp-check-contiguous-addrs addrs elem-w)
  ;; Checks that addrs are all (lin-addr b i s o_k) with identical (b i s) and
  ;; o_k = o_0 + k * elem-w. Returns (car addrs) if contiguous, else #f.
  (if (or (null? addrs) (not (car addrs)) (not (eq? (caar addrs) 'lin-addr)))
      #f
      (let* ((a0 (car addrs))
             (b0 (cadr a0)) (i0 (caddr a0)) (s0 (cadddr a0)) (o0 (list-ref a0 4)))
        (let lp ((rest (cdr addrs)) (expect (+ o0 elem-w)))
          (if (null? rest)
              a0
              (let ((a (car rest)))
                (if (and a (eq? (car a) 'lin-addr)
                         (eq? (cadr a) b0)
                         (eq? (caddr a) i0)
                         (= (cadddr a) s0)
                         (= (list-ref a 4) expect))
                    (lp (cdr rest) (+ expect elem-w))
                    #f)))))))

;; SLP tree nodes:
;;   (list 'vload addr0 load-nids extra-idxs)
;;   (list 'vsplat cls orig-opnd extra-idxs)
;;   (list 'vpack lo-opnd hi-opnd extra-idxs)
;;   (list 'vop vop-sym lhs-tree rhs-tree op-nids extra-idxs)

(define (%slp-build-tree nvec raw-nids cls depth)
  (if (> depth (mir-slp-max-tree-depth))
      #f
      (let* ((unwrapped (map (lambda (id) (%slp-unwrap-val nvec id cls)) raw-nids))
             (nids (map (lambda (p) (car p)) unwrapped))
             (extra-idxs (let lp ((ps unwrapped) (acc '()))
                           (if (null? ps) acc (lp (cdr ps) (append (cdr (car ps)) acc)))))
             (nds (map (lambda (id) (vector-ref nvec id)) nids))
             (kinds (map %slp-node-kind nds))
             (elem-w (%slp-class-width cls)))
        (cond
          ;; Case 1: All contiguous loads of matching element class
          ((let chk ((ks kinds)) (or (null? ks) (and (eq? (car ks) 'load) (chk (cdr ks)))))
           (let ((ops (map %slp-node-op nds))
                 (addrs (map %slp-node-addr nds)))
             (if (and (let chk ((os ops)) (or (null? os) (and (eq? (car os) cls) (chk (cdr os)))))
                      (%slp-check-contiguous-addrs addrs elem-w))
                 (list 'vload (car addrs) nids extra-idxs)
                 #f)))
          ;; Case 2: All identical live-in register or constant -> splat
          ((and (let chk ((ks kinds)) (or (null? ks) (and (memq (car ks) '(live-in const)) (chk (cdr ks)))))
                (%slp-all-same-equal? (map %slp-node-orig nds)))
           (let ((orig (%slp-node-orig (car nds))))
             (if (or (and (eq? cls 'f64) (not (integer? orig)))
                     (and (not (eq? cls 'f64)) (or (integer? orig) (%slp-reg-key orig))))
                 (list 'vsplat cls orig extra-idxs)
                 #f)))
          ;; Case 3: All isomorphic vectorizable binary ops
          ((let chk ((ks kinds)) (or (null? ks) (and (eq? (car ks) 'op) (chk (cdr ks)))))
           (let* ((ops (map %slp-node-op nds))
                  (op0 (car ops))
                  (vop (and (%slp-all-same-eq? ops) (%slp-vector-opcode cls op0))))
             (if (not (and vop (let chk ((ns nds)) (or (null? ns) (and (= (length (%slp-node-args (car ns))) 2) (chk (cdr ns)))))))
                 #f
                 (let* ((lhs-ids (map (lambda (nd) (car (%slp-node-args nd))) nds))
                        (rhs-ids (map (lambda (nd) (cadr (%slp-node-args nd))) nds))
                        (lt (%slp-build-tree nvec lhs-ids cls (+ depth 1)))
                        (rt (and lt (%slp-build-tree nvec rhs-ids cls (+ depth 1)))))
                   (if (and lt rt)
                       (list 'vop vop lt rt nids extra-idxs)
                       ;; Try commutative swap on lanes whose LHS is a load and RHS is live-in, etc.
                       (if (%slp-commutative-op? op0)
                           (let* ((lt2 (%slp-build-tree nvec rhs-ids cls (+ depth 1)))
                                  (rt2 (and lt2 (%slp-build-tree nvec lhs-ids cls (+ depth 1)))))
                             (if (and lt2 rt2)
                                 (list 'vop vop lt2 rt2 nids extra-idxs)
                                 #f))
                           #f))))))
          ;; Case 4: 2x f64 pack of two live-in scalar FPRs (only if top-level has arithmetic)
          ((and (eq? cls 'f64) (= (length nds) 2) (> depth 0)
                (eq? (car kinds) 'live-in) (eq? (cadr kinds) 'live-in))
           (list 'vpack (%slp-node-orig (car nds)) (%slp-node-orig (cadr nds)) extra-idxs))
          (else #f)))))

(define (%slp-tree-costs tree lanes)
  ;; Returns (list scalar-cost vec-cost has-compute-or-load?)
  (case (car tree)
    ((vload) (list (* lanes 2) 2 #t))
    ((vsplat) (list 0 3 #f))
    ((vpack) (list 0 3 #f))
    ((vop)
     (let ((lc (%slp-tree-costs (caddr tree) lanes))
           (rc (%slp-tree-costs (cadddr tree) lanes)))
       (list (+ (+ (car lc) (car rc)) (* lanes 2))
             (+ (+ (cadr lc) (cadr rc)) 2)
             #t)))
    (else (list 0 9999 #f))))

(define (%slp-tree-collect-info nvec tree)
  ;; Returns (list core-inst-idxs load-nids splat-keys optional-copy-idxs)
  (let ((idxs-box (cons '() '()))
        (opt-box (cons '() '()))
        (loads-box (cons '() '()))
        (splats-box (cons '() '())))
    (let ((add-i! (lambda (i)
                    (if (and (>= i 0) (not (memv i (car idxs-box))))
                        (set-car! idxs-box (cons i (car idxs-box))))))
          (add-opt! (lambda (i)
                      (if (and (>= i 0) (not (memv i (car opt-box))))
                          (set-car! opt-box (cons i (car opt-box)))))))
      (letrec ((walk
                (lambda (t)
                  (case (car t)
                    ((vload)
                     (for-each (lambda (nid)
                                 (set-car! loads-box (cons nid (car loads-box)))
                                 (add-i! (%slp-node-iidx (vector-ref nvec nid))))
                               (caddr t))
                     (for-each add-opt! (cadddr t)))
                    ((vsplat)
                     (let ((k (%slp-reg-key (caddr t))))
                       (if k (set-car! splats-box (cons k (car splats-box)))))
                     (for-each add-opt! (cadddr t)))
                    ((vpack)
                     (let ((k1 (%slp-reg-key (cadr t)))
                           (k2 (%slp-reg-key (caddr t))))
                       (if k1 (set-car! splats-box (cons k1 (car splats-box))))
                       (if k2 (set-car! splats-box (cons k2 (car splats-box)))))
                     (for-each add-opt! (cadddr t)))
                    ((vop)
                     (walk (caddr t))
                     (walk (cadddr t))
                     (for-each (lambda (nid)
                                 (add-i! (%slp-node-iidx (vector-ref nvec nid))))
                               (list-ref t 4))
                     (for-each add-opt! (list-ref t 5)))))))
        (walk tree)
        (list (car idxs-box) (car loads-box) (car splats-box) (car opt-box))))))

;;; -----------------------------------------------------------------------
;;; 5. Dependence, Liveness & Address-Chain Collection
;;; -----------------------------------------------------------------------

(define (%slp-check-memory-deps nvec mem-ops store-nids load-nids core-idxs elem-w disjoint-pairs)
  ;; Fail-Closed memory dependence verification:
  ;; 1. Every store S_i preceding any tree load L_j in program order must be disjoint from L_j.
  ;; 2. Every non-tree memory op M within [min(core-idxs), max(core-idxs)] must not conflict with any tree load/store.
  (let* ((st-idxs (map (lambda (nid) (%slp-node-iidx (vector-ref nvec nid))) store-nids))
         (ld-idxs (map (lambda (nid) (%slp-node-iidx (vector-ref nvec nid))) load-nids))
         (all-m-idxs (append core-idxs (append st-idxs ld-idxs)))
         (min-i (let lp ((xs (cdr all-m-idxs)) (m (car all-m-idxs)))
                  (if (null? xs) m (lp (cdr xs) (if (< (car xs) m) (car xs) m)))))
         (max-i (let lp ((xs (cdr all-m-idxs)) (m (car all-m-idxs)))
                  (if (null? xs) m (lp (cdr xs) (if (> (car xs) m) (car xs) m)))))
         (st-nodes (map (lambda (nid) (vector-ref nvec nid)) store-nids))
         (ld-nodes (map (lambda (nid) (vector-ref nvec nid)) load-nids)))
    (and
     ;; Rule 1: intra-tree store before load
     (let slp ((ss st-nodes))
       (or (null? ss)
           (let* ((sn (car ss))
                  (si (%slp-node-iidx sn))
                  (sa (%slp-node-addr sn)))
             (and (let llp ((ls ld-nodes))
                    (or (null? ls)
                        (let* ((ln (car ls))
                               (li (%slp-node-iidx ln))
                               (la (%slp-node-addr ln)))
                          (and (or (>= si li)
                                   (%slp-addrs-proved-disjoint? sa elem-w la elem-w disjoint-pairs))
                               (llp (cdr ls))))))
                  (slp (cdr ss))))))
     ;; Rule 2: intervening non-tree memory ops
     (let mlp ((ms mem-ops))
       (or (null? ms)
           (let* ((m (car ms))
                  (mi (vector-ref m 0))
                  (ma (vector-ref m 1))
                  (mw (vector-ref m 2))
                  (m-st? (vector-ref m 3)))
             (if (or (< mi min-i) (> mi max-i) (memv mi st-idxs) (memv mi ld-idxs))
                 (mlp (cdr ms))
                 (and
                  ;; Must be disjoint from all tree stores
                  (let sc ((ss st-nodes))
                    (or (null? ss)
                        (and (%slp-addrs-proved-disjoint? ma mw (%slp-node-addr (car ss)) elem-w disjoint-pairs)
                             (sc (cdr ss)))))
                  ;; If M is a store, must also be disjoint from all tree loads
                  (or (not m-st?)
                      (let lc ((ls ld-nodes))
                        (or (null? ls)
                            (and (%slp-addrs-proved-disjoint? ma mw (%slp-node-addr (car ls)) elem-w disjoint-pairs)
                                 (lc (cdr ls))))))
                  (mlp (cdr ms))))))))))

(define (%slp-collect-dead-addr-idxs insts-vec nvec core-idxs extra-opt-idxs addr-deps block-live-out)
  ;; Expand core-idxs with pure address-computation & copy instructions (mov/fmov/add/shl/sext)
  ;; that ONLY feed replaced memory/vector ops and are NOT read by any outside inst.
  (let* ((n (vector-length insts-vec))
         (cands-box (cons '() '())))
    (for-each (lambda (oi)
                (if (and (>= oi 0) (not (memv oi core-idxs)) (not (memv oi (car cands-box))))
                    (set-car! cands-box (cons oi (car cands-box)))))
              extra-opt-idxs)
    ;; BFS backward from addr-deps of core-idxs
    (let bfs ((q (let lp ((cs core-idxs) (acc '()))
                   (if (null? cs)
                       acc
                       (lp (cdr cs) (append (vector-ref addr-deps (car cs)) acc)))))
              (seen '())
              (fuel 256))
      (if (and (pair? q) (> fuel 0))
          (let ((nid (car q)))
            (if (memv nid seen)
                (bfs (cdr q) seen (- fuel 1))
                (let* ((nd (vector-ref nvec nid))
                       (ii (%slp-node-iidx nd))
                       (k (%slp-node-kind nd))
                       (op (%slp-node-op nd)))
                  (if (and (>= ii 0)
                           (not (memv ii core-idxs))
                           (or (eq? k 'copy)
                               (and (eq? k 'op) (memq op '(%add %raw-add %sub %raw-sub %shl)))))
                      (begin
                        (if (not (memv ii (car cands-box)))
                            (set-car! cands-box (cons ii (car cands-box))))
                        (bfs (append (%slp-node-args nd) (cdr q)) (cons nid seen) (- fuel 1)))
                      (bfs (cdr q) (cons nid seen) (- fuel 1))))))))
    ;; Prune any candidate whose defined reg is read by a non-removed inst or live-out
    ;; Fixpoint filter (with explicit fuel guard)
    (let fix ((rem-set (append core-idxs (car cands-box))) (fuel 64))
      (if (<= fuel 0)
          core-idxs
          (let ((bad-box (cons '() '())))
            (for-each
             (lambda (ci)
               (if (not (memv ci core-idxs))
                   (let ((dk (%slp-inst-def-key (vector-ref insts-vec ci))))
                     (if (or (not dk)
                             (let scan ((j (+ ci 1)))
                               (cond
                                 ((>= j n) (if (memq dk block-live-out) #t #f))
                                 ((memv j rem-set)
                                  (if (eq? (%slp-inst-def-key (vector-ref insts-vec j)) dk)
                                      #f
                                      (scan (+ j 1))))
                                 (else
                                  (let ((inst-j (vector-ref insts-vec j)))
                                    (cond
                                      ((memq dk (%slp-inst-use-keys inst-j)) #t)
                                      ((eq? (%slp-inst-def-key inst-j) dk) #f)
                                      (else (scan (+ j 1)))))))))
                         (set-car! bad-box (cons ci (car bad-box)))))))
             rem-set)
            (if (null? (car bad-box))
                rem-set
                (fix (let lp ((xs rem-set) (acc '()))
                       (if (null? xs) acc
                           (lp (cdr xs) (if (memv (car xs) (car bad-box)) acc (cons (car xs) acc)))))
                     (- fuel 1))))))))

(define (%slp-check-core-defs-safe insts-vec rem-set block-live-out store-last-val-key)
  ;; Verifies that no instruction in rem-set has a def read by a non-removed inst
  ;; OR live-out at block exit (except possibly store-last-val-key which can be reloaded).
  ;; Returns 'ok | 'need-reload-last | #f.
  (let ((n (vector-length insts-vec))
        (need-reload-box (cons #f '())))
    (let lp ((rs rem-set))
      (if (null? rs)
          (if (car need-reload-box) 'need-reload-last 'ok)
          (let* ((i (car rs))
                 (dk (%slp-inst-def-key (vector-ref insts-vec i))))
            (if (not dk)
                (lp (cdr rs))
                (let scan ((j (+ i 1)))
                  (cond
                    ((>= j n)
                     (if (not (memq dk block-live-out))
                         (lp (cdr rs))
                         (if (and store-last-val-key (eq? dk store-last-val-key))
                             (begin
                               (set-car! need-reload-box #t)
                               (lp (cdr rs)))
                             #f)))
                    ((memv j rem-set)
                     (if (eq? (%slp-inst-def-key (vector-ref insts-vec j)) dk)
                         (lp (cdr rs))
                         (scan (+ j 1))))
                    (else
                     (let ((inst-j (vector-ref insts-vec j)))
                       (cond
                         ((memq dk (%slp-inst-use-keys inst-j)) #f)
                         ((eq? (%slp-inst-def-key inst-j) dk) (lp (cdr rs)))
                         (else (scan (+ j 1))))))))))))))

(define (%slp-key->orig k orig-map)
  (let ((h (assq k orig-map)))
    (if h (cdr h) k)))

(define (%slp-find-reg-holding-var var-k lin-snap)
  ;; Returns a reg-key currently holding (lin-var var-k 1 0), preferring var-k itself.
  (let* ((direct (assq var-k lin-snap))
         (dv (and direct (cdr direct))))
    (if (or (not direct)
            (and dv
                 (eq? (car dv) 'lin-var)
                 (eq? (cadr dv) var-k)
                 (= (caddr dv) 1)
                 (= (cadddr dv) 0)))
        var-k
        (let lp ((xs lin-snap))
          (if (null? xs)
              #f
              (let ((xv (cdar xs)))
                (if (and xv
                         (eq? (car xv) 'lin-var)
                         (eq? (cadr xv) var-k)
                         (= (caddr xv) 1)
                         (= (cadddr xv) 0))
                    (caar xs)
                    (lp (cdr xs)))))))))

(define (%slp-adjust-addr-at-pos addr lin-snap orig-map)
  ;; Given addr = (lin-addr base idx scale off) relative to block entry (pos 0),
  ;; adjusts it for emission at emit-idx where registers have linear values in lin-snap.
  ;; Returns (cons base-opnd offset-opnd) or #f (Fail-Closed if base/idx unavailable).
  (let* ((base (cadr addr))
         (idx (caddr addr))
         (scale (cadddr addr))
         (off (list-ref addr 4))
         (live-base (%slp-find-reg-holding-var base lin-snap)))
    (if (not live-base)
        #f
        (let ((base-opnd (%slp-key->orig live-base orig-map)))
          (if (not idx)
              (cons base-opnd off)
              (let ((i-entry (assq idx lin-snap)))
                (if (not i-entry)
                    (if (memv scale '(1 2 4 8))
                        (cons base-opnd (list '%sib (%slp-key->orig idx orig-map) scale off))
                        #f)
                    (let ((iv (cdr i-entry)))
                      (if (and iv
                               (eq? (car iv) 'lin-var)
                               (eq? (cadr iv) idx)
                               (= (caddr iv) 1)
                               (memv scale '(1 2 4 8)))
                          (let* ((delta (cadddr iv))
                                 (adj-off (- off (* delta scale))))
                            (cons base-opnd (list '%sib (%slp-key->orig idx orig-map) scale adj-off)))
                          #f)))))))))

(define (%slp-resolve-live-opnd orig nvec lin-snap val-snap orig-map)
  ;; Resolves a live-in scalar operand at emit-idx (following copies if orig was overwritten).
  (if (integer? orig)
      orig
      (let ((k (%slp-reg-key orig)))
        (if (not k)
            #f
            (let ((h (%slp-find-reg-holding-var k lin-snap)))
              (if h
                  (%slp-key->orig h orig-map)
                  (let lp ((xs val-snap))
                    (if (null? xs)
                        #f
                        (let* ((rk (caar xs))
                               (unw (car (%slp-unwrap-val nvec (cdar xs) 'f64)))
                               (nd (vector-ref nvec unw)))
                          (if (and (eq? (%slp-node-kind nd) 'live-in)
                                   (eq? (%slp-node-defk nd) k))
                              (%slp-key->orig rk orig-map)
                              (lp (cdr xs))))))))))))

(define (%slp-splat-regs-unmodified? splat-keys nvec lin-snap val-snap orig-map)
  (let lp ((ks splat-keys))
    (or (null? ks)
        (and (%slp-resolve-live-opnd (%slp-key->orig (car ks) orig-map) nvec lin-snap val-snap orig-map)
             (lp (cdr ks))))))

;;; -----------------------------------------------------------------------
;;; 6. Vector Tree Emission (Sethi-Ullman Temp Reuse)
;;; -----------------------------------------------------------------------

(define (%slp-emit-tree tree nvec lin-snap val-snap orig-map alloc-vreg! free-vreg! ssa-mode?)
  ;; Emits instructions for tree into a list, returning (cons result-vreg insts) or #f.
  (case (car tree)
    ((vload)
     (let ((adj (%slp-adjust-addr-at-pos (cadr tree) lin-snap orig-map))
           (dst (alloc-vreg!)))
       (if (and adj dst)
           (cons dst (list (list '%vload-128 dst (car adj) (cdr adj))))
           #f)))
    ((vsplat)
     (let* ((cls (cadr tree))
            (orig (caddr tree))
            (resolved (%slp-resolve-live-opnd orig nvec lin-snap val-snap orig-map))
            (dst (alloc-vreg!)))
       (if (not (and dst resolved))
           #f
           (cond
             ((eq? cls 'f64) (cons dst (list (list '%vpack-f64x2 dst resolved resolved))))
             ((eq? cls 'i32) (cons dst (list (list '%vsplat-i32x4 dst resolved))))
             (else           (cons dst (list (list '%vsplat-i64x2 dst resolved))))))))
    ((vpack)
     (let ((r1 (%slp-resolve-live-opnd (cadr tree) nvec lin-snap val-snap orig-map))
           (r2 (%slp-resolve-live-opnd (caddr tree) nvec lin-snap val-snap orig-map))
           (dst (alloc-vreg!)))
       (if (and dst r1 r2)
           (cons dst (list (list '%vpack-f64x2 dst r1 r2)))
           #f)))
    ((vop)
     (let* ((vop (cadr tree))
            (lres (%slp-emit-tree (caddr tree) nvec lin-snap val-snap orig-map alloc-vreg! free-vreg! ssa-mode?)))
       (if (not lres)
           #f
           (let ((rres (%slp-emit-tree (cadddr tree) nvec lin-snap val-snap orig-map alloc-vreg! free-vreg! ssa-mode?)))
             (if (not rres)
                 #f
                 (let ((dreg (car lres))
                       (rreg (car rres)))
                   (free-vreg! rreg)
                   (cons dreg (append (cdr lres) (append (cdr rres) (list (list vop dreg rreg)))))))))))
    (else #f)))

;;; -----------------------------------------------------------------------
;;; 7. Single-Block SLP Driver (Works for Both MIR SSA & C99 Flat Blocks)
;;; -----------------------------------------------------------------------

(define (%slp-sort-stores-by-off nvec store-nids)
  (let lp ((xs store-nids) (acc '()))
    (if (null? xs)
        acc
        (let* ((id (car xs))
               (off (list-ref (%slp-node-addr (vector-ref nvec id)) 4)))
          (let ins ((ys acc) (hd '()))
            (if (or (null? ys)
                    (< off (list-ref (%slp-node-addr (vector-ref nvec (car ys))) 4)))
                (lp (cdr xs) (append (reverse hd) (cons id ys)))
                (ins (cdr ys) (cons (car ys) hd))))))))

(define (%slp-group-candidate-stores nvec store-nids)
  ;; Groups store node-ids by (cls base idx scale) and extracts contiguous W-packs.
  (let ((buckets-box (cons '() '())))
    (for-each
     (lambda (nid)
       (let* ((nd (vector-ref nvec nid))
              (cls (%slp-node-op nd))
              (addr (%slp-node-addr nd))
              (key (list cls (cadr addr) (caddr addr) (cadddr addr)))
              (hit (assoc key (car buckets-box))))
         (if hit
             (set-cdr! hit (cons nid (cdr hit)))
             (set-car! buckets-box (cons (list key nid) (car buckets-box))))))
     store-nids)
    (let ((packs-box (cons '() '())))
      (for-each
       (lambda (bucket)
         (let* ((key (car bucket))
                (cls (car key))
                (lanes (%slp-class-lanes cls))
                (ew (%slp-class-width cls))
                (sorted (%slp-sort-stores-by-off nvec (cdr bucket))))
           ;; Greedily take contiguous non-overlapping runs of length lanes
           (let scan ((rem sorted))
             (if (>= (length rem) lanes)
                 (let take ((xs rem) (k 0) (want #f) (picked '()))
                   (cond
                     ((= k lanes)
                      (let ((pack (reverse picked)))
                        (set-car! packs-box (cons (cons cls pack) (car packs-box)))
                        (scan (let drop ((zs rem) (acc '()))
                                (if (null? zs) (reverse acc)
                                    (drop (cdr zs) (if (memv (car zs) pack) acc (cons (car zs) acc))))))))
                     ((null? xs)
                      (scan (cdr rem)))
                     (else
                      (let* ((id (car xs))
                             (off (list-ref (%slp-node-addr (vector-ref nvec id)) 4)))
                        (cond
                          ((not want) (take (cdr xs) 1 (+ off ew) (list id)))
                          ((= off want) (take (cdr xs) (+ k 1) (+ want ew) (cons id picked)))
                          ((< off want) (take (cdr xs) k want picked))
                          (else (scan (cdr rem))))))))))))
       (reverse (car buckets-box)))
      (reverse (car packs-box)))))

(define (%slp-vectorize-straight-block insts disjoint-pairs block-live-out avail-fregs ssa-mode?)
  (let ((n (length insts)))
    (if (or (< n 4)
            (> n (mir-slp-max-block-insts))
            (let chk ((xs insts))
              (and (pair? xs)
                   (or (and (pair? (car xs)) (memq (caar xs) *slp-forbidden-ops*))
                       (chk (cdr xs))))))
        insts
        (begin
          (%slp-stat-inc! 0)
          (let* ((insts-vec (list->vector insts))
                 (an (%slp-analyze-block insts))
                 (nvec (vector-ref an 0))
                 (mem-ops (vector-ref an 1))
                 (store-nids (vector-ref an 2))
                 (lin-snaps (vector-ref an 3))
                 (addr-deps (vector-ref an 4))
                 (val-snaps (vector-ref an 5))
                 (orig-map (vector-ref an 6))
                 (packs (%slp-group-candidate-stores nvec store-nids)))
            (if (null? packs)
                insts
                (let ((claimed-box (cons '() '()))  ;; inst-idxs already rewritten
                      (insertions-box (cons '() '())) ;; alist: emit-idx -> list-of-vec-insts
                      (changed-box (cons #f '())))
                  (let ploop ((ps packs) (fuel (mir-slp-max-fuel)))
                    (if (and (pair? ps) (> fuel 0))
                        (let* ((p (car ps))
                               (cls (car p))
                               (s-nids (cdr p))
                               (lanes (%slp-class-lanes cls))
                               (ew (%slp-class-width cls))
                               (val-nids (map (lambda (sid) (car (%slp-node-args (vector-ref nvec sid)))) s-nids))
                               (tree (%slp-build-tree nvec val-nids cls 0)))
                          (if tree
                              (let* ((costs (%slp-tree-costs tree lanes))
                                     (sc-cost (+ (car costs) (* lanes 2)))
                                     (vc-cost (+ (cadr costs) 2))
                                     (useful? (caddr costs)))
                                (if (not (and useful? (< vc-cost sc-cost)))
                                    (%slp-stat-inc! 3)
                                    (let* ((tinfo (%slp-tree-collect-info nvec tree))
                                           (t-idxs (car tinfo))
                                           (load-nids (cadr tinfo))
                                           (splat-keys (caddr tinfo))
                                           (opt-copy-idxs (cadddr tinfo))
                                           (st-idxs (map (lambda (sid) (%slp-node-iidx (vector-ref nvec sid))) s-nids))
                                           (core-idxs (append st-idxs t-idxs))
                                           (overlap-claimed?
                                            (let chk ((xs core-idxs))
                                              (and (pair? xs) (or (memv (car xs) (car claimed-box)) (chk (cdr xs)))))))
                                      (if (not overlap-claimed?)
                                          (if (not (%slp-check-memory-deps nvec mem-ops s-nids load-nids core-idxs ew disjoint-pairs))
                                              (%slp-stat-inc! 2)
                                              (let* ((rem-set (%slp-collect-dead-addr-idxs insts-vec nvec core-idxs opt-copy-idxs addr-deps block-live-out))
                                                     (rem-overlap?
                                                      (let chk ((xs rem-set))
                                                        (and (pair? xs) (or (memv (car xs) (car claimed-box)) (chk (cdr xs))))))
                                                     (last-st-nd (vector-ref nvec (list-ref s-nids (- lanes 1))))
                                                     (last-st-mty (car (%slp-node-orig last-st-nd)))
                                                     (last-st-val-k (%slp-reg-key (cadr (%slp-node-orig last-st-nd))))
                                                     (def-status (and (not rem-overlap?)
                                                                      (%slp-check-core-defs-safe insts-vec rem-set block-live-out last-st-val-k)))
                                                     (emit-idx (let lp ((xs (cdr core-idxs)) (m (car core-idxs)))
                                                                 (if (null? xs) m (lp (cdr xs) (if (< (car xs) m) (car xs) m)))))
                                                     (lin-snap (vector-ref lin-snaps emit-idx))
                                                     (val-snap (vector-ref val-snaps emit-idx))
                                                     (st-addr0 (%slp-node-addr (vector-ref nvec (car s-nids))))
                                                     (st-adj (%slp-adjust-addr-at-pos st-addr0 lin-snap orig-map))
                                                     (last-st-adj (and (eq? def-status 'need-reload-last)
                                                                       (%slp-adjust-addr-at-pos (%slp-node-addr last-st-nd) lin-snap orig-map))))
                                                (if (and def-status
                                                         st-adj
                                                         (or (not (eq? def-status 'need-reload-last)) last-st-adj)
                                                         (%slp-splat-regs-unmodified? splat-keys nvec lin-snap val-snap orig-map))
                                                    (let* ((pool-box (cons avail-fregs '()))
                                                           (alloc-vreg!
                                                            (lambda ()
                                                              (if ssa-mode?
                                                                  (list '%reg 'v128 (unique-label-sym "slp_v_"))
                                                                  (if (pair? (car pool-box))
                                                                      (let ((r (caar pool-box)))
                                                                        (set-car! pool-box (cdar pool-box))
                                                                        r)
                                                                      #f))))
                                                           (free-vreg!
                                                            (lambda (r)
                                                              (if (not ssa-mode?)
                                                                  (set-car! pool-box (cons r (car pool-box))))))
                                                           (eres (%slp-emit-tree tree nvec lin-snap val-snap orig-map alloc-vreg! free-vreg! ssa-mode?)))
                                                      (if eres
                                                          (let* ((root-vreg (car eres))
                                                                 (vec-insts
                                                                  (append (cdr eres)
                                                                          (append (list (list '%vstore-128 (car st-adj) (cdr st-adj) root-vreg))
                                                                                  (if (eq? def-status 'need-reload-last)
                                                                                      (list (list '%load-typed last-st-mty last-st-val-k (car last-st-adj) (cdr last-st-adj)))
                                                                                      '())))))
                                                            (set-car! claimed-box (append rem-set (car claimed-box)))
                                                            (set-car! insertions-box (cons (cons emit-idx vec-insts) (car insertions-box)))
                                                            (set-car! changed-box #t)
                                                            (%slp-stat-inc! 1))))))))))))
                          (ploop (cdr ps) (- fuel 1)))))
                  (if (not (car changed-box))
                      insts
                      (let ((claimed (car claimed-box))
                            (ins-map (car insertions-box)))
                        (let ((rebuilt
                               (let build ((i 0) (acc '()))
                                 (if (>= i n)
                                     (reverse acc)
                                     (let* ((ins (assv i ins-map))
                                            (acc1 (if ins (append (reverse (cdr ins)) acc) acc)))
                                       (if (memv i claimed)
                                           (build (+ i 1) acc1)
                                           (build (+ i 1) (cons (vector-ref insts-vec i) acc1))))))))
                          ;; Collapse adjacent (%add r k1) (%add r k2) left behind after vectorizing unrolled steps
                          (let fold ((xs rebuilt) (acc '()))
                            (cond
                              ((null? xs) (reverse acc))
                              ((and (pair? (cdr xs))
                                    (pair? (car xs)) (eq? (caar xs) '%add) (= (length (car xs)) 3)
                                    (symbol? (cadar xs)) (integer? (caddar xs))
                                    (pair? (cadr xs)) (eq? (caadr xs) '%add) (= (length (cadr xs)) 3)
                                    (eq? (cadadr xs) (cadar xs)) (integer? (caddr (cadr xs))))
                               (fold (cons (list '%add (cadar xs) (+ (caddar xs) (caddr (cadr xs)))) (cddr xs)) acc))
                              (else (fold (cdr xs) (cons (car xs) acc)))))))))))))))

;;; -----------------------------------------------------------------------
;;; 8. Function-Level Drivers (MIR SSA %block & C99 Flat-Label LIR)
;;; -----------------------------------------------------------------------

(define (%slp-ssa-collect-vregs-in-blocks blocks skip-lbl)
  (let ((used-box (cons '() '())))
    (letrec ((scan (lambda (x)
                     (cond
                       ((%mir-vreg-id x)
                        => (lambda (v)
                             (if (not (memq v (car used-box)))
                                 (set-car! used-box (cons v (car used-box))))))
                       ((pair? x) (scan (car x)) (scan (cdr x)))))))
      (for-each (lambda (b)
                  (if (not (eq? (cadr b) skip-lbl))
                      (scan (cdddr b))))
                blocks)
      (car used-box))))

(define (%slp-optimize-ssa-blocks fn-name blocks)
  (let* ((flat (%mir-blocks->flat-insts blocks))
         (has-pco? (or (pco-form-has-any-marker? blocks)
                       (and (symbol? fn-name)
                            (or (axiom-lookup-lir-contract fn-name)
                                (proof-fn-has-disjoint-bases? fn-name)))))
         (disjoint-pairs (if has-pco? (pco-fn-disjoint-base-pairs fn-name flat) '())))
    (let lp ((bs blocks) (acc '()) (changed? #f))
      (if (null? bs)
          (if changed? (reverse acc) blocks)
          (let* ((b (car bs))
                 (lbl (cadr b))
                 (params (caddr b))
                 (insts (cdddr b))
                 (term (%mir-block-last-inst insts))
                 (body-only (if term (%mir-block-drop-last insts) insts))
                 (term-uses (if term (%slp-inst-use-keys term) '()))
                 (ext-uses (%slp-ssa-collect-vregs-in-blocks blocks lbl))
                 (live-out (append term-uses ext-uses))
                 (new-body (%slp-vectorize-straight-block body-only disjoint-pairs live-out '() #t)))
            (if (eq? new-body body-only)
                (lp (cdr bs) (cons b acc) changed?)
                (lp (cdr bs)
                    (cons (cons '%block (cons lbl (cons params (append new-body (if term (list term) '()))))) acc)
                    #t)))))))

(define (%slp-flat-collect-mentioned-fregs insts)
  (let ((seen-box (cons '() '())))
    (letrec ((scan (lambda (x)
                     (cond
                       ((%slp-phys-freg? x)
                        (if (not (memq x (car seen-box)))
                            (set-car! seen-box (cons x (car seen-box)))))
                       ((pair? x) (scan (car x)) (scan (cdr x)))))))
      (scan insts)
      (car seen-box))))

(define (%slp-flat-split-blocks insts)
  ;; Splits flat instruction list into basic blocks:
  ;; each entry is (vector idx lbl-or-#f body-insts term-or-#f succ-lbls)
  (let ((blks-box (cons '() '()))
        (bidx-box (cons 0 '())))
    (let ((emit-blk!
           (lambda (lbl rev-body term)
             (if (or lbl (pair? rev-body) term)
                 (let ((id (car bidx-box)))
                   (set-car! bidx-box (+ id 1))
                   (set-car! blks-box
                             (cons (vector id lbl (reverse rev-body) term '())
                                   (car blks-box))))))))
      (let lp ((xs insts) (cur-lbl #f) (rev-body '()))
        (if (null? xs)
            (emit-blk! cur-lbl rev-body #f)
            (let ((inst (car xs)))
              (cond
                ((and (pair? inst) (eq? (car inst) '%label))
                 (if (or cur-lbl (pair? rev-body))
                     (emit-blk! cur-lbl rev-body #f))
                 (lp (cdr xs) inst '()))
                ((and (pair? inst)
                      (memq (car inst) '(%jump %direct-jump %jump-cond %jump-if-zero %jump-if %jump-if-false %return %switch %indirect-br %c-unreachable)))
                 (emit-blk! cur-lbl rev-body inst)
                 (lp (cdr xs) #f '()))
                (else
                 (lp (cdr xs) cur-lbl (cons inst rev-body)))))))
      (let* ((bvec (list->vector (reverse (car blks-box))))
             (nb (vector-length bvec))
             (lbl-map-box (cons '() '())))
        (let mkl ((i 0))
          (if (< i nb)
              (let ((lbl (vector-ref (vector-ref bvec i) 1)))
                (if (and (pair? lbl) (eq? (car lbl) '%label) (symbol? (cadr lbl)))
                    (set-car! lbl-map-box (cons (cons (cadr lbl) i) (car lbl-map-box))))
                (mkl (+ i 1)))))
        (let ((lmap (car lbl-map-box)))
          (let mks ((i 0))
            (if (< i nb)
                (let* ((b (vector-ref bvec i))
                       (term (vector-ref b 3))
                       (fall (if (< (+ i 1) nb) (list (+ i 1)) '()))
                       (succs
                        (cond
                          ((not term) fall)
                          ((memq (car term) '(%return %c-unreachable)) '())
                          ((memq (car term) '(%direct-jump %jump))
                           (let ((h (and (symbol? (cadr term)) (assq (cadr term) lmap))))
                             (if h (list (cdr h)) '())))
                          ((memq (car term) '(%jump-cond %jump-if-false))
                           (let ((h (and (>= (length term) 3) (symbol? (caddr term)) (assq (caddr term) lmap))))
                             (if h (cons (cdr h) fall) fall)))
                          ((eq? (car term) '%jump-if-zero)
                           (let ((h (and (symbol? (cadr term)) (assq (cadr term) lmap))))
                             (if h (cons (cdr h) fall) fall)))
                          (else fall))))
                  (vector-set! b 4 succs)
                  (mks (+ i 1))))))
        bvec))))

(define (%slp-flat-fn-ret-live fn-name)
  (if (and (symbol? fn-name)
           (list? (car *c99-void-fns*))
           (memq fn-name (car *c99-void-fns*)))
      '()
      '(%ret %arg2 %f0 %f1)))

(define (%slp-flat-compute-live-outs bvec ret-live)
  ;; Standard backward register liveness over flat blocks (explicit fuel cap).
  (let* ((nb (vector-length bvec))
         (uses-v (make-vector nb '()))
         (defs-v (make-vector nb '()))
         (live-in (make-vector nb '()))
         (live-out (make-vector nb '())))
    (let init ((i 0))
      (if (< i nb)
          (let* ((b (vector-ref bvec i))
                 (body (vector-ref b 2))
                 (term (vector-ref b 3))
                 (all-is (if term (append body (list term)) body))
                 (u-box (cons '() '()))
                 (d-box (cons '() '())))
            (for-each
             (lambda (inst)
               (for-each (lambda (k)
                           (if (and (not (memq k (car d-box))) (not (memq k (car u-box))))
                               (set-car! u-box (cons k (car u-box)))))
                         (%slp-inst-use-keys inst))
               (if (and (pair? inst) (eq? (car inst) '%return) (= (length inst) 1))
                   (for-each (lambda (k)
                               (if (and (not (memq k (car d-box))) (not (memq k (car u-box))))
                                   (set-car! u-box (cons k (car u-box)))))
                             ret-live))
               (let ((dk (%slp-inst-def-key inst)))
                 (if (and dk (not (memq dk (car d-box))))
                     (set-car! d-box (cons dk (car d-box))))))
             all-is)
            (vector-set! uses-v i (car u-box))
            (vector-set! defs-v i (car d-box))
            (vector-set! live-in i (car u-box))
            (init (+ i 1)))))
    (let fix ((fuel 64))
      (if (> fuel 0)
          (let ((ch-box (cons #f '())))
            (let lp ((i (- nb 1)))
              (if (>= i 0)
                  (let* ((succs (vector-ref (vector-ref bvec i) 4))
                         (new-out
                          (let u ((ss succs) (acc '()))
                            (if (null? ss)
                                acc
                                (u (cdr ss)
                                   (let a ((ks (vector-ref live-in (car ss))) (r acc))
                                     (if (null? ks) r
                                         (a (cdr ks) (if (memq (car ks) r) r (cons (car ks) r)))))))))
                         (ds (vector-ref defs-v i))
                         (us (vector-ref uses-v i))
                         (new-in
                          (let a ((ks new-out) (r us))
                            (if (null? ks) r
                                (a (cdr ks)
                                   (if (or (memq (car ks) ds) (memq (car ks) r)) r (cons (car ks) r)))))))
                    (if (not (= (length new-out) (length (vector-ref live-out i))))
                        (begin (vector-set! live-out i new-out) (set-car! ch-box #t)))
                    (if (not (= (length new-in) (length (vector-ref live-in i))))
                        (begin (vector-set! live-in i new-in) (set-car! ch-box #t)))
                    (lp (- i 1)))))
            (if (car ch-box) (fix (- fuel 1))))))
    live-out))

(define (%slp-optimize-flat-body fn-name insts)
  (if (or (null? insts) (< (length insts) 4))
      insts
      (let* ((has-pco? (or (pco-form-has-any-marker? insts)
                           (and (symbol? fn-name)
                                (or (axiom-lookup-lir-contract fn-name)
                                    (proof-fn-has-disjoint-bases? fn-name)))))
             (disjoint-pairs (if has-pco? (pco-fn-disjoint-base-pairs fn-name insts) '()))
             (used-fregs (%slp-flat-collect-mentioned-fregs insts))
             (avail-fregs (let flt ((ps *slp-phys-freg-pool*) (acc '()))
                            (if (null? ps) (reverse acc)
                                (flt (cdr ps) (if (memq (car ps) used-fregs) acc (cons (car ps) acc))))))
             (bvec (%slp-flat-split-blocks insts))
             (nb (vector-length bvec))
             (ret-live (%slp-flat-fn-ret-live fn-name))
             (live-outs (%slp-flat-compute-live-outs bvec ret-live)))
        (if (< (length avail-fregs) 3)
            insts
            (let ((changed-box (cons #f '()))
                  (out-box (cons '() '())))
              (let lp ((i 0))
                (if (< i nb)
                    (let* ((b (vector-ref bvec i))
                           (lbl (vector-ref b 1))
                           (body (vector-ref b 2))
                           (term (vector-ref b 3))
                           (t-uses (if term
                                       (if (and (eq? (car term) '%return) (= (length term) 1))
                                           ret-live
                                           (%slp-inst-use-keys term))
                                       '()))
                           (blk-lo (append t-uses (vector-ref live-outs i)))
                           (new-body (%slp-vectorize-straight-block body disjoint-pairs blk-lo avail-fregs #f)))
                      (if (not (eq? new-body body))
                          (set-car! changed-box #t))
                      (if lbl (set-car! out-box (cons lbl (car out-box))))
                      (set-car! out-box (append (reverse new-body) (car out-box)))
                      (if term (set-car! out-box (cons term (car out-box))))
                      (lp (+ i 1)))))
              (if (car changed-box)
                  (reverse (car out-box))
                  insts))))))

;;; -----------------------------------------------------------------------
;;; 9. Pass Entrypoints
;;; -----------------------------------------------------------------------

(define (mir-ssa-slp-vectorize-optimize ir)
  (let ((chk (pco-validate-ir-seals ir)))
    (if (not (car chk))
        ir
        (%mir-transform-fn-bodies-with-name
         ir
         (lambda (fn-name blocks) (%slp-optimize-ssa-blocks fn-name blocks))
         (lambda (fn-name flat)
           (if (car *lir-c99-mode*)
               (%slp-optimize-flat-body fn-name flat)
               flat))))))

(define (braun-ssa-slp-vectorize ir)
  (mir-ssa-slp-vectorize-optimize ir))
