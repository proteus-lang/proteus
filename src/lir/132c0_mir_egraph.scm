;;; =======================================================================
;;; Pass 132c0: MIR SSA Bounded Basic-Block e-graph (Equality Saturation)
;;; Conforms to DSN-33-12 / DSN-33-42 & Issue #1298 (Phase O2)
;;; Strictly enforces CWE-400 budgets & preserves %poison / %ub semantics
;;; (pure total integer/bitwise ops only; never speculates div/mod/mem/calls).
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. CWE-400 Bounded Saturation Budgets & Pass Metrics
;;; -----------------------------------------------------------------------

(define *mir-egraph-max-enodes* (cons 512 '()))
(define *mir-egraph-max-eclasses* (cons 256 '()))
(define *mir-egraph-max-iters* (cons 6 '()))
(define *mir-egraph-max-fuel* (cons 4096 '()))

(define (mir-egraph-max-enodes) (car *mir-egraph-max-enodes*))
(define (set-mir-egraph-max-enodes! n) (set-car! *mir-egraph-max-enodes* n))
(define (mir-egraph-max-eclasses) (car *mir-egraph-max-eclasses*))
(define (set-mir-egraph-max-eclasses! n) (set-car! *mir-egraph-max-eclasses* n))
(define (mir-egraph-max-iters) (car *mir-egraph-max-iters*))
(define (set-mir-egraph-max-iters! n) (set-car! *mir-egraph-max-iters* n))
(define (mir-egraph-max-fuel) (car *mir-egraph-max-fuel*))
(define (set-mir-egraph-max-fuel! n) (set-car! *mir-egraph-max-fuel* n))

;; stats vector: #(blocks-visited rewrites-applied budget-cutoffs enodes-peak)
(define *mir-egraph-stats* (make-vector 4 0))

(define (reset-mir-egraph-stats!)
  (vector-set! *mir-egraph-stats* 0 0)
  (vector-set! *mir-egraph-stats* 1 0)
  (vector-set! *mir-egraph-stats* 2 0)
  (vector-set! *mir-egraph-stats* 3 0)
  #t)

(define (mir-egraph-stats)
  (list (cons 'blocks-visited (vector-ref *mir-egraph-stats* 0))
        (cons 'rewrites-applied (vector-ref *mir-egraph-stats* 1))
        (cons 'budget-cutoffs (vector-ref *mir-egraph-stats* 2))
        (cons 'enodes-peak (vector-ref *mir-egraph-stats* 3))))

(define (%eg-stat-inc! idx)
  (vector-set! *mir-egraph-stats* idx (+ (vector-ref *mir-egraph-stats* idx) 1)))

(define (%eg-stat-peak! idx val)
  (if (> val (vector-ref *mir-egraph-stats* idx))
      (vector-set! *mir-egraph-stats* idx val)))

;;; -----------------------------------------------------------------------
;;; 2. Pure 64-bit Arithmetic & Bitwise Helpers (Total / Non-Trapping)
;;; -----------------------------------------------------------------------

(define (%eg-s64-norm n)
  (let ((m (modulo n 18446744073709551616)))
    (if (>= m 9223372036854775808)
        (- m 18446744073709551616)
        m)))

(define (%eg-u64-norm n)
  (modulo n 18446744073709551616))

(define (%eg-u32-norm n)
  (modulo n 4294967296))

(define (%eg-s32-norm n)
  (let ((m (modulo n 4294967296)))
    (if (>= m 2147483648)
        (- m 4294967296)
        m)))

(define (%eg-mty-width mty)
  (cond
    ((eq? mty 'u32) 'u32)
    ((eq? mty 'i32) 'i32)
    ((eq? mty 'u64) 'u64)
    ((memq mty '(i64 ptr raw-bits)) 'w64)
    ((not mty) 'w64)
    (else mty)))

(define (%eg-w-is-32? w)
  (or (eq? w 'i32) (eq? w 'u32)))

(define (%eg-norm-for-w w n)
  (cond
    ((eq? w 'u32) (%eg-u32-norm n))
    ((eq? w 'i32) (%eg-s32-norm n))
    ((eq? w 'u64) (%eg-u64-norm n))
    (else (%eg-s64-norm n))))

(define (%eg-opnd-mty opnd)
  (if (and (pair? opnd) (eq? (car opnd) '%reg)
           (pair? (cdr opnd)) (pair? (cddr opnd)) (null? (cdddr opnd)))
      (cadr opnd)
      #f))

(define (%eg-int-fits-mty? n mty)
  (cond
    ((not (integer? n)) #f)
    ((not mty) #t)
    ((eq? mty 'i32) (and (>= n -2147483648) (<= n 2147483647)))
    ((eq? mty 'u32) (and (>= n 0) (<= n 4294967295)))
    ((eq? mty 'i64) (and (>= n -9223372036854775808) (<= n 9223372036854775807)))
    ((memq mty '(u64 ptr raw-bits)) (and (>= n 0) (<= n 18446744073709551615)))
    (else #f)))

(define (%eg-pure-binop? op)
  (memq op '(%add %raw-add %sub %raw-sub %imul %raw-mul
             %bit-and %bit-or %bit-xor %shl %shr %sar)))

(define (%eg-comm-op? op)
  (memq op '(%add %raw-add %imul %raw-mul %bit-and %bit-or %bit-xor)))

(define (%eg-assoc-op? op)
  (memq op '(%add %raw-add %imul %raw-mul %bit-and %bit-or %bit-xor)))

(define (%eg-is-add-op? op) (memq op '(%add %raw-add)))
(define (%eg-is-sub-op? op) (memq op '(%sub %raw-sub)))
(define (%eg-is-mul-op? op) (memq op '(%imul %raw-mul)))
(define (%eg-unary-cast-op? op) (memq op '(%zext %sext %trunc)))

(define (%eg-canon-op op)
  (cond
    ((eq? op '%raw-add) '%add)
    ((eq? op '%raw-sub) '%sub)
    ((eq? op '%raw-mul) '%imul)
    (else op)))

(define (%eg-pow2-shift-max n max-k)
  (if (or (not (integer? n)) (<= n 0))
      #f
      (let loop ((v n) (k 0) (fuel 64))
        (cond
          ((<= fuel 0) #f)
          ((= v 1) (if (and (>= k 1) (<= k max-k)) k #f))
          ((= (modulo v 2) 0) (loop (quotient v 2) (+ k 1) (- fuel 1)))
          (else #f)))))

(define (%eg-pow2-shift n)
  (%eg-pow2-shift-max n 62))

(define (%eg-eval-binop-w op w a b)
  (let* ((cop (%eg-canon-op op))
         (is32? (%eg-w-is-32? w))
         (slim (if is32? 32 64)))
    (let ((raw
           (cond
             ((eq? cop '%add) (+ a b))
             ((eq? cop '%sub) (- a b))
             ((eq? cop '%imul) (* a b))
             ((eq? cop '%bit-and) (bitwise-and a b))
             ((eq? cop '%bit-or) (bitwise-ior a b))
             ((eq? cop '%bit-xor) (bitwise-xor a b))
             ((and (eq? cop '%shl) (>= b 0) (< b slim))
              (arithmetic-shift a b))
             ((and (eq? cop '%sar) (>= b 0) (< b slim))
              (arithmetic-shift (if is32? (%eg-s32-norm a) (%eg-s64-norm a)) (- 0 b)))
             ((and (eq? cop '%shr) (>= b 0) (< b slim))
              (arithmetic-shift (if is32? (%eg-u32-norm a) (%eg-u64-norm a)) (- 0 b)))
             (else #f))))
      (and raw (%eg-norm-for-w w raw)))))

(define (%eg-eval-binop op a b)
  (%eg-eval-binop-w op 'w64 a b))

(define (%eg-op-cost op)
  (let ((cop (%eg-canon-op op)))
    (cond
      ((eq? cop '%bin32) 1)
      ((eq? cop '%imul) 3)
      ((%eg-unary-cast-op? cop) 1)
      ((%eg-pure-binop? cop) 1)
      (else 100))))

;;; -----------------------------------------------------------------------
;;; 3. Union-Find + Hash-Consing e-graph Representation
;;; egraph vector layout (11 slots):
;;;   0: 'mir-egraph
;;;   1: parents    (vector of fixnum)
;;;   2: nodes      (vector of e-node lists per e-class)
;;;   3: hashcons   (256-bucket vector of (canon-enode . eclass-id))
;;;   4: nclasses   (cons int '())
;;;   5: nenodes    (cons int '())
;;;   6: fuel       (cons int '())
;;;   7: cutoff     (cons bool '())
;;;   8: max-nodes  (int)
;;;   9: max-cls    (int)
;;;  10: u32-proven (vector of boolean: upper 32 bits provably zero / valid u32)
;;; -----------------------------------------------------------------------

(define (%eg-make max-nodes max-cls fuel)
  (let* ((cap-cls (if (< max-cls 4) 4 max-cls))
         (cap-nodes (if (< max-nodes 4) 4 max-nodes))
         (parents (make-vector cap-cls 0))
         (nodes (make-vector cap-cls '()))
         (hc (make-vector 256 '()))
         (u32p (make-vector cap-cls #f)))
    (vector 'mir-egraph parents nodes hc
            (cons 0 '()) (cons 0 '()) (cons fuel '()) (cons #f '())
            cap-nodes cap-cls u32p)))

(define (%eg-cutoff? eg) (car (vector-ref eg 7)))
(define (%eg-mark-cutoff! eg)
  (if (not (car (vector-ref eg 7)))
      (begin
        (set-car! (vector-ref eg 7) #t)
        (%eg-stat-inc! 2)))
  #f)

(define (%eg-spend-fuel! eg n)
  (let* ((fb (vector-ref eg 6))
         (rem (- (car fb) n)))
    (if (< rem 0)
        (begin (set-car! fb 0) (%eg-mark-cutoff! eg) #f)
        (begin (set-car! fb rem) #t))))

(define (%eg-find eg id)
  (let ((parents (vector-ref eg 1)))
    (let loop ((cur id) (fuel 256))
      (if (<= fuel 0)
          (begin (%eg-mark-cutoff! eg) cur)
          (let ((p (vector-ref parents cur)))
            (if (= p cur)
                cur
                (let ((gp (vector-ref parents p)))
                  (vector-set! parents cur gp)
                  (loop gp (- fuel 1)))))))))

(define (%eg-mark-u32-proven! eg cid)
  (if cid
      (vector-set! (vector-ref eg 10) (%eg-find eg cid) #t)))

(define (%eg-u32-proven? eg cid)
  (and cid (vector-ref (vector-ref eg 10) (%eg-find eg cid))))

(define (%eg-hash-node node)
  (let ((h (cond
             ((eq? (car node) 'const)
              (modulo (if (< (cadr node) 0) (- 0 (cadr node)) (cadr node)) 256))
             ((eq? (car node) 'const32)
              (let ((k (caddr node)))
                (modulo (+ (symbol->hash-idx (cadr node)) (if (< k 0) (- 0 k) k)) 256)))
             ((eq? (car node) 'vreg)
              (modulo (symbol->hash-idx (cadr node)) 256))
             ((eq? (car node) '%bin32)
              (let ((h0 (symbol->hash-idx (cadr node)))
                    (w0 (symbol->hash-idx (caddr node)))
                    (c1 (cadddr node))
                    (c2 (car (cddddr node))))
                (modulo (+ (+ h0 w0) (+ (* c1 17) (* c2 31))) 256)))
             ((%eg-unary-cast-op? (car node))
              (modulo (+ (symbol->hash-idx (car node))
                         (+ (symbol->hash-idx (cadr node)) (* (caddr node) 17)))
                      256))
             (else
              (let ((h0 (symbol->hash-idx (car node)))
                    (c1 (cadr node))
                    (c2 (caddr node)))
                (modulo (+ (+ h0 (* c1 17)) (* c2 31)) 256))))))
    (if (< h 0) (+ h 256) h)))

(define (%eg-canon-node eg node)
  (cond
    ((memq (car node) '(const const32 vreg)) node)
    ((%eg-unary-cast-op? (car node))
     (list (car node) (cadr node) (%eg-find eg (caddr node))))
    ((eq? (car node) '%bin32)
     (let* ((op (%eg-canon-op (cadr node)))
            (w (caddr node))
            (a (%eg-find eg (cadddr node)))
            (b (%eg-find eg (car (cddddr node)))))
       (if (and (%eg-comm-op? op) (> a b))
           (list '%bin32 op w b a)
           (list '%bin32 op w a b))))
    (else
     (let* ((op (%eg-canon-op (car node)))
            (a (%eg-find eg (cadr node)))
            (b (%eg-find eg (caddr node))))
       (if (and (%eg-comm-op? op) (> a b))
           (list op b a)
           (list op a b))))))

(define (%eg-hc-ref eg cnode)
  (let* ((b (%eg-hash-node cnode))
         (hit (assoc cnode (vector-ref (vector-ref eg 3) b))))
    (if hit (cdr hit) #f)))

(define (%eg-hc-set! eg cnode id)
  (let* ((hc (vector-ref eg 3))
         (b (%eg-hash-node cnode))
         (bucket (vector-ref hc b))
         (hit (assoc cnode bucket)))
    (if hit
        (set-cdr! hit id)
        (vector-set! hc b (cons (cons cnode id) bucket)))))

(define (%eg-add! eg node)
  (if (or (%eg-cutoff? eg) (not (%eg-spend-fuel! eg 1)))
      #f
      (let* ((cnode (%eg-canon-node eg node))
             (existing (%eg-hc-ref eg cnode)))
        (if existing
            (%eg-find eg existing)
            (let* ((nc-box (vector-ref eg 4))
                   (ne-box (vector-ref eg 5))
                   (nc (car nc-box))
                   (ne (car ne-box))
                   (max-nodes (vector-ref eg 8))
                   (max-cls (vector-ref eg 9)))
              (if (or (>= nc max-cls) (>= ne max-nodes))
                  (begin (%eg-mark-cutoff! eg) #f)
                  (begin
                    (vector-set! (vector-ref eg 1) nc nc)
                    (vector-set! (vector-ref eg 2) nc (list cnode))
                    (vector-set! (vector-ref eg 10) nc
                                 (or (and (eq? (car cnode) 'const)
                                          (>= (cadr cnode) 0)
                                          (<= (cadr cnode) 4294967295))
                                     (and (eq? (car cnode) 'const32)
                                          (eq? (cadr cnode) 'u32))
                                     (and (eq? (car cnode) '%bin32)
                                          (eq? (caddr cnode) 'u32))))
                    (%eg-hc-set! eg cnode nc)
                    (set-car! nc-box (+ nc 1))
                    (set-car! ne-box (+ ne 1))
                    (%eg-stat-peak! 3 (+ ne 1))
                    nc)))))))

(define (%eg-union! eg a b)
  (if (or (not a) (not b) (%eg-cutoff? eg) (not (%eg-spend-fuel! eg 1)))
      #f
      (let ((ra (%eg-find eg a))
            (rb (%eg-find eg b)))
        (if (= ra rb)
            #f
            (let* ((keep (if (< ra rb) ra rb))
                   (drop (if (< ra rb) rb ra))
                   (parents (vector-ref eg 1))
                   (nodes (vector-ref eg 2))
                   (u32p (vector-ref eg 10))
                   (nkeep (vector-ref nodes keep))
                   (ndrop (vector-ref nodes drop)))
              (vector-set! parents drop keep)
              (if (vector-ref u32p drop)
                  (vector-set! u32p keep #t))
              ;; Merge node lists deduplicated, bounded by max-nodes
              (let merge ((xs ndrop) (acc nkeep) (fuel 64))
                (cond
                  ((or (null? xs) (<= fuel 0))
                   (vector-set! nodes keep acc)
                   (vector-set! nodes drop '())
                   #t)
                  ((member (car xs) acc)
                   (merge (cdr xs) acc (- fuel 1)))
                  (else
                   (merge (cdr xs) (cons (car xs) acc) (- fuel 1))))))))))

(define (%eg-rebuild! eg)
  (let* ((nc (car (vector-ref eg 4)))
         (nodes (vector-ref eg 2))
         (hc (vector-ref eg 3)))
    (let clear ((i 0))
      (if (< i 256)
          (begin (vector-set! hc i '()) (clear (+ i 1)))))
    (let ((changed-box (cons #f '())))
      (let loop ((cid 0) (fuel 512))
        (cond
          ((or (>= cid nc) (<= fuel 0) (%eg-cutoff? eg)) (car changed-box))
          ((not (= (%eg-find eg cid) cid)) (loop (+ cid 1) (- fuel 1)))
          (else
           (let* ((ns (vector-ref nodes cid))
                  (cns (let nloop ((xs ns) (acc '()) (nf 128))
                         (if (or (null? xs) (<= nf 0))
                             acc
                             (let* ((cn (%eg-canon-node eg (car xs)))
                                    (prev (%eg-hc-ref eg cn)))
                               (if (and prev (not (= (%eg-find eg prev) cid)))
                                   (begin (%eg-union! eg prev cid)
                                          (set-car! changed-box #t))
                                   (%eg-hc-set! eg cn cid))
                               (nloop (cdr xs)
                                      (if (member cn acc) acc (cons cn acc))
                                      (- nf 1)))))))
             (vector-set! nodes cid cns)
             (loop (+ cid 1) (- fuel 1)))))))))

(define (%eg-class-const eg cid)
  (let ((r (%eg-find eg cid)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((eq? (caar xs) 'const) (cadar xs))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-const-for-w eg cid w)
  (let ((r (%eg-find eg cid))
        (is32? (%eg-w-is-32? w)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((and (not is32?) (eq? (caar xs) 'const)) (cadar xs))
        ((and is32? (eq? (caar xs) 'const32) (eq? (cadar xs) w)) (caddar xs))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-any-const eg cid)
  (let ((r (%eg-find eg cid)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((eq? (caar xs) 'const) (cadar xs))
        ((eq? (caar xs) 'const32) (caddar xs))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-const-for-mty eg cid mty)
  (let ((r (%eg-find eg cid))
        (is32? (%eg-w-is-32? (%eg-mty-width mty)))
        (w (%eg-mty-width mty)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((and (not is32?) (eq? (caar xs) 'const) (%eg-int-fits-mty? (cadar xs) mty))
         (cadar xs))
        ((and is32? (eq? (caar xs) 'const32))
         (let ((nv (%eg-norm-for-w w (caddar xs))))
           (if (%eg-int-fits-mty? nv mty) nv (loop (cdr xs) (- fuel 1)))))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-vreg eg cid)
  (let ((r (%eg-find eg cid)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((eq? (caar xs) 'vreg) (cadar xs))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-has-zero-w? eg cid w)
  (let ((c (%eg-class-const-for-w eg cid w)))
    (and c (= c 0))))

(define (%eg-class-has-const-w? eg cid w k)
  (let ((c (%eg-class-const-for-w eg cid w)))
    (and c (= c k))))

(define (%eg-class-has-zero? eg cid)
  (%eg-class-has-zero-w? eg cid 'w64))

(define (%eg-class-has-const? eg cid k)
  (%eg-class-has-const-w? eg cid 'w64 k))

;;; -----------------------------------------------------------------------
;;; 4. Bounded Equality Saturation (Pure, Total, %poison/%ub Preserving)
;;; -----------------------------------------------------------------------

(define *eg-current-vreg-opnds* (cons '() '()))
(define *eg-current-def-env* (cons '() '()))

(define (%eg-vreg-has-width? vsym pred)
  (let ((hit (assq vsym (car *eg-current-vreg-opnds*))))
    (and hit (pred (%eg-mty-width (%eg-opnd-mty (cdr hit)))))))

(define (%eg-class-has-matching-vreg? eg cid pred)
  (let ((r (%eg-find eg cid)))
    (or (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
          (cond
            ((or (null? xs) (<= fuel 0)) #f)
            ((and (eq? (caar xs) 'vreg) (%eg-vreg-has-width? (cadar xs) pred)) #t)
            (else (loop (cdr xs) (- fuel 1)))))
        (let eloop ((es (car *eg-current-def-env*)))
          (and (pair? es)
               (or (and (= (%eg-find eg (cadar es)) r)
                        (%eg-vreg-has-width? (caar es) pred))
                   (eloop (cdr es))))))))

(define (%eg-apply-binop-rules! eg cid op w a b add-eq!)
  (let* ((is32? (%eg-w-is-32? w))
         (mk-const (lambda (val)
                     (if is32?
                         (%eg-add! eg (list 'const32 w (%eg-norm-for-w w val)))
                         (%eg-add! eg (list 'const (%eg-s64-norm val))))))
         (mk-bin (lambda (bop x y)
                   (if is32?
                       (%eg-add! eg (list '%bin32 bop w x y))
                       (%eg-add! eg (list bop x y)))))
         (ca (%eg-class-const-for-w eg a w))
         (cb (%eg-class-const-for-w eg b w))
         (max-shift (if is32? 30 62))
         (all-ones (if (eq? w 'u32) 4294967295 -1)))
    ;; Constant folding (wrapping for w)
    (if (and ca cb)
        (let ((fv (%eg-eval-binop-w op w ca cb)))
          (if fv (add-eq! (mk-const fv)))))
    ;; Algebraic identities & self-cancellation
    (cond
      ((%eg-is-add-op? op)
       (if (%eg-class-has-zero-w? eg b w) (add-eq! a))
       (if (%eg-class-has-zero-w? eg a w) (add-eq! b)))
      ((%eg-is-sub-op? op)
       (if (%eg-class-has-zero-w? eg b w) (add-eq! a))
       (if (= a b) (add-eq! (mk-const 0))))
      ((%eg-is-mul-op? op)
       (if (or (%eg-class-has-zero-w? eg a w) (%eg-class-has-zero-w? eg b w))
           (add-eq! (mk-const 0)))
       (if (%eg-class-has-const-w? eg b w 1) (add-eq! a))
       (if (%eg-class-has-const-w? eg a w 1) (add-eq! b))
       (if (%eg-class-has-const-w? eg b w 2) (add-eq! (mk-bin '%add a a)))
       (if (%eg-class-has-const-w? eg a w 2) (add-eq! (mk-bin '%add b b)))
       (let ((k (or (and cb (%eg-pow2-shift-max cb max-shift))
                    (and ca (%eg-pow2-shift-max ca max-shift)))))
         (if k
             (let ((src (if (and cb (%eg-pow2-shift-max cb max-shift)) a b))
                   (kc (mk-const k)))
               (if kc (add-eq! (mk-bin '%shl src kc)))))))
      ((eq? op '%bit-and)
       (if (or (%eg-class-has-zero-w? eg a w) (%eg-class-has-zero-w? eg b w))
           (add-eq! (mk-const 0)))
       (if (%eg-class-has-const-w? eg b w all-ones) (add-eq! a))
       (if (%eg-class-has-const-w? eg a w all-ones) (add-eq! b))
       ;; Masking a proven zero-extended u32 value by 0xFFFFFFFF in 64-bit is an identity.
       (if (not is32?)
           (begin
             (if (and (%eg-class-has-const-w? eg b w 4294967295)
                      (%eg-u32-proven? eg a))
                 (add-eq! a))
             (if (and (%eg-class-has-const-w? eg a w 4294967295)
                      (%eg-u32-proven? eg b))
                 (add-eq! b))))
       (if (= a b) (add-eq! a)))
      ((eq? op '%bit-or)
       (if (or (%eg-class-has-const-w? eg a w all-ones)
               (%eg-class-has-const-w? eg b w all-ones))
           (add-eq! (mk-const all-ones)))
       (if (%eg-class-has-zero-w? eg b w) (add-eq! a))
       (if (%eg-class-has-zero-w? eg a w) (add-eq! b))
       (if (= a b) (add-eq! a)))
      ((eq? op '%bit-xor)
       (if (%eg-class-has-zero-w? eg b w) (add-eq! a))
       (if (%eg-class-has-zero-w? eg a w) (add-eq! b))
       (if (= a b) (add-eq! (mk-const 0))))
      ((memq op '(%shl %shr %sar))
       (if (%eg-class-has-zero-w? eg b w) (add-eq! a))))
    ;; Cancellation, absorption & bounded associativity (guard node budget)
    (if (and (< (car (vector-ref eg 5)) (vector-ref eg 8))
             (not (%eg-cutoff? eg)))
        (let ((nodes (vector-ref eg 2))
              (extract-same-w
               (lambda (cn)
                 (if is32?
                     (and (eq? (car cn) '%bin32) (eq? (caddr cn) w)
                          (list (cadr cn) (cadddr cn) (car (cddddr cn))))
                     (and (not (memq (car cn) '(const const32 vreg %bin32)))
                          (not (%eg-unary-cast-op? (car cn)))
                          cn)))))
          (let scan-a ((ans (vector-ref nodes a)) (af 16))
            (if (and (pair? ans) (> af 0) (not (%eg-cutoff? eg)))
                (let ((an (extract-same-w (car ans))))
                  (if an
                      (cond
                        ((and (%eg-is-add-op? op) (%eg-is-sub-op? (car an))
                              (= (%eg-find eg (caddr an)) b))
                         (add-eq! (cadr an)))
                        ((and (%eg-is-sub-op? op) (%eg-is-add-op? (car an)))
                         (cond
                           ((= (%eg-find eg (caddr an)) b) (add-eq! (cadr an)))
                           ((= (%eg-find eg (cadr an)) b) (add-eq! (caddr an)))))
                        ((and (eq? op '%bit-xor) (eq? (car an) '%bit-xor))
                         (cond
                           ((= (%eg-find eg (caddr an)) b) (add-eq! (cadr an)))
                           ((= (%eg-find eg (cadr an)) b) (add-eq! (caddr an)))))
                        ((and (eq? op '%bit-and) (eq? (car an) '%bit-or)
                              (or (= (%eg-find eg (cadr an)) b)
                                  (= (%eg-find eg (caddr an)) b)))
                         (add-eq! b))
                        ((and (eq? op '%bit-or) (eq? (car an) '%bit-and)
                              (or (= (%eg-find eg (cadr an)) b)
                                  (= (%eg-find eg (caddr an)) b)))
                         (add-eq! b))
                        ((and (%eg-assoc-op? op) (eq? (car an) op)
                              cb (or (%eg-class-const-for-w eg (cadr an) w)
                                     (%eg-class-const-for-w eg (caddr an) w)))
                         (let* ((kc (if (%eg-class-const-for-w eg (cadr an) w) (cadr an) (caddr an)))
                                (xc (if (%eg-class-const-for-w eg (cadr an) w) (caddr an) (cadr an)))
                                (rhs (mk-bin op kc b)))
                           (if rhs (add-eq! (mk-bin op xc rhs)))))))
                  (scan-a (cdr ans) (- af 1)))))
          (let scan-b ((bns (vector-ref nodes b)) (bf 16))
            (if (and (pair? bns) (> bf 0) (not (%eg-cutoff? eg)))
                (let ((bn (extract-same-w (car bns))))
                  (if bn
                      (cond
                        ((and (%eg-is-add-op? op) (%eg-is-sub-op? (car bn))
                              (= (%eg-find eg (caddr bn)) a))
                         (add-eq! (cadr bn)))
                        ((and (eq? op '%bit-xor) (eq? (car bn) '%bit-xor))
                         (cond
                           ((= (%eg-find eg (caddr bn)) a) (add-eq! (cadr bn)))
                           ((= (%eg-find eg (cadr bn)) a) (add-eq! (caddr bn)))))
                        ((and (eq? op '%bit-and) (eq? (car bn) '%bit-or)
                              (or (= (%eg-find eg (cadr bn)) a)
                                  (= (%eg-find eg (caddr bn)) a)))
                         (add-eq! a))
                        ((and (eq? op '%bit-or) (eq? (car bn) '%bit-and)
                              (or (= (%eg-find eg (cadr bn)) a)
                                  (= (%eg-find eg (caddr bn)) a)))
                         (add-eq! a))
                        ((and (%eg-assoc-op? op) (eq? (car bn) op)
                              ca (or (%eg-class-const-for-w eg (cadr bn) w)
                                     (%eg-class-const-for-w eg (caddr bn) w)))
                         (let* ((kc (if (%eg-class-const-for-w eg (cadr bn) w) (cadr bn) (caddr bn)))
                                (xc (if (%eg-class-const-for-w eg (cadr bn) w) (caddr bn) (cadr bn)))
                                (rhs (mk-bin op a kc)))
                           (if rhs (add-eq! (mk-bin op xc rhs)))))))
                  (scan-b (cdr bns) (- bf 1)))))))))

(define (%eg-apply-node-rules! eg cid node pending-box)
  (if (or (%eg-cutoff? eg) (memq (car node) '(const const32 vreg)))
      #f
      (let ((add-eq! (lambda (target-id)
                       (if (and target-id (not (= (%eg-find eg target-id) (%eg-find eg cid))))
                           (set-car! pending-box (cons (cons cid target-id) (car pending-box)))))))
        (cond
          ((%eg-unary-cast-op? (car node))
           (let* ((op (car node))
                  (w (cadr node))
                  (a (%eg-find eg (caddr node)))
                  (ca (%eg-class-any-const eg a)))
             ;; Constant fold casts safely by destination width/signedness
             (if ca
                 (cond
                   ((eq? op '%zext)
                    (let ((zv (%eg-u32-norm ca)))
                      (add-eq! (if (%eg-w-is-32? w)
                                   (%eg-add! eg (list 'const32 w (%eg-norm-for-w w zv)))
                                   (%eg-add! eg (list 'const zv))))))
                   ((eq? op '%sext)
                    (let ((sv (%eg-s32-norm ca)))
                      (add-eq! (if (%eg-w-is-32? w)
                                   (%eg-add! eg (list 'const32 w (%eg-norm-for-w w sv)))
                                   (%eg-add! eg (list 'const sv))))))
                   ((eq? op '%trunc)
                    (add-eq! (if (%eg-w-is-32? w)
                                 (%eg-add! eg (list 'const32 w (%eg-norm-for-w w ca)))
                                 (%eg-add! eg (list 'const (%eg-norm-for-w w ca))))))))
             ;; Sound cast eliminations (Fail-Closed: NEVER drop %sext or unproved i32)
             (cond
               ((and (eq? op '%trunc) (%eg-w-is-32? w))
                (let ((nodes (vector-ref eg 2)))
                  (let scan-c ((ans (vector-ref nodes a)) (fuel 16))
                    (if (and (pair? ans) (> fuel 0) (not (%eg-cutoff? eg)))
                        (let ((an (car ans)))
                          (if (and (pair? an) (memq (car an) '(%zext %sext)))
                              (let ((inner (%eg-find eg (caddr an))))
                                (if (or (%eg-class-has-matching-vreg? eg inner %eg-w-is-32?)
                                        (%eg-class-const-for-w eg inner 'u32)
                                        (%eg-class-const-for-w eg inner 'i32))
                                    (add-eq! inner))))
                          (scan-c (cdr ans) (- fuel 1)))))))
               ((eq? op '%zext)
                ;; (%zext u64/w64 x) -> x only when x is a proven-u32 64-bit class
                (if (and (memq w '(w64 u64))
                         (%eg-u32-proven? eg a)
                         (%eg-class-has-matching-vreg? eg a (lambda (vw) (not (%eg-w-is-32? vw)))))
                    (add-eq! a))
                ;; (%zext u32 x) -> x when x is already a proven-u32 32-bit value
                (if (and (eq? w 'u32)
                         (%eg-u32-proven? eg a)
                         (%eg-class-has-matching-vreg? eg a (lambda (vw) (eq? vw 'u32))))
                    (add-eq! a))
                ;; (%zext u64 (%trunc u32 x)) -> x when x is proven-u32 64-bit
                (if (memq w '(w64 u64))
                    (let ((nodes (vector-ref eg 2)))
                      (let scan-z ((ans (vector-ref nodes a)) (fuel 16))
                        (if (and (pair? ans) (> fuel 0) (not (%eg-cutoff? eg)))
                            (let ((an (car ans)))
                              (if (and (pair? an) (eq? (car an) '%trunc) (eq? (cadr an) 'u32))
                                  (let ((inner (%eg-find eg (caddr an))))
                                    (if (and (%eg-u32-proven? eg inner)
                                             (%eg-class-has-matching-vreg? eg inner (lambda (vw) (not (%eg-w-is-32? vw)))))
                                        (add-eq! inner))))
                              (scan-z (cdr ans) (- fuel 1))))))))
               (else #f))))
          ((eq? (car node) '%bin32)
           (%eg-apply-binop-rules! eg cid (cadr node) (caddr node)
                                   (%eg-find eg (cadddr node))
                                   (%eg-find eg (car (cddddr node)))
                                   add-eq!))
          (else
           (%eg-apply-binop-rules! eg cid (car node) 'w64
                                   (%eg-find eg (cadr node))
                                   (%eg-find eg (caddr node))
                                   add-eq!))))))

(define (%eg-saturate! eg max-iters)
  (let iter-loop ((it 0) (fuel max-iters))
    (if (or (>= it max-iters) (<= fuel 0) (%eg-cutoff? eg))
        (begin
          (if (and (>= it max-iters) (not (%eg-cutoff? eg))) #t #f))
        (let* ((nc (car (vector-ref eg 4)))
               (nodes (vector-ref eg 2))
               (pending-box (cons '() '())))
          (let cloop ((cid 0))
            (if (and (< cid nc) (not (%eg-cutoff? eg)))
                (begin
                  (if (= (%eg-find eg cid) cid)
                      (let nloop ((ns (vector-ref nodes cid)) (nf 32))
                        (if (and (pair? ns) (> nf 0) (not (%eg-cutoff? eg)))
                            (begin
                              (%eg-apply-node-rules! eg cid (car ns) pending-box)
                              (nloop (cdr ns) (- nf 1))))))
                  (cloop (+ cid 1)))))
          (if (null? (car pending-box))
              #t
              (let ((any-u-box (cons #f '())))
                (let uloop ((ps (car pending-box)))
                  (if (pair? ps)
                      (begin
                        (if (%eg-union! eg (caar ps) (cdar ps))
                            (set-car! any-u-box #t))
                        (uloop (cdr ps)))))
                (let ((rb? (%eg-rebuild! eg)))
                  (if (or (car any-u-box) rb?)
                      (begin
                        (if (= (+ it 1) max-iters) (%eg-mark-cutoff! eg))
                        (iter-loop (+ it 1) (- fuel 1)))
                      #t))))))))

;;; -----------------------------------------------------------------------
;;; 5. Cost-Minimizing Extractor (Leaves = 0, Add/Sub/Bit/Shift = 1, Mul = 3)
;;; -----------------------------------------------------------------------

(define (%eg-extract-costs eg)
  (let* ((nc (car (vector-ref eg 4)))
         (nodes (vector-ref eg 2))
         (best-cost (make-vector nc 999999))
         (best-node (make-vector nc #f)))
    (let iter ((it 0) (fuel 64))
      (if (or (>= it 8) (<= fuel 0))
          (cons best-cost best-node)
          (let ((changed-box (cons #f '())))
            (let cloop ((cid 0))
              (if (< cid nc)
                  (begin
                    (if (= (%eg-find eg cid) cid)
                        (let nloop ((ns (vector-ref nodes cid)))
                          (if (pair? ns)
                              (let* ((nd (car ns))
                                     (cur-best (vector-ref best-cost cid))
                                     (cand-cost
                                      (cond
                                        ((memq (car nd) '(const const32 vreg)) 0)
                                        ((%eg-unary-cast-op? (car nd))
                                         (+ 1 (vector-ref best-cost (%eg-find eg (caddr nd)))))
                                        ((eq? (car nd) '%bin32)
                                         (let* ((c1 (vector-ref best-cost (%eg-find eg (cadddr nd))))
                                                (c2 (vector-ref best-cost (%eg-find eg (car (cddddr nd))))))
                                           (+ (%eg-op-cost (cadr nd)) (+ c1 c2))))
                                        (else
                                         (let* ((c1 (vector-ref best-cost (%eg-find eg (cadr nd))))
                                                (c2 (vector-ref best-cost (%eg-find eg (caddr nd)))))
                                           (+ (%eg-op-cost (car nd)) (+ c1 c2)))))))
                                (if (< cand-cost cur-best)
                                    (begin
                                      (vector-set! best-cost cid cand-cost)
                                      (vector-set! best-node cid nd)
                                      (set-car! changed-box #t)))
                                (nloop (cdr ns))))))
                    (cloop (+ cid 1)))))
            (if (car changed-box)
                (iter (+ it 1) (- fuel 1))
                (cons best-cost best-node)))))))

(define (%eg-bind-def-vreg! eg env-box dv res def-idx)
  (if res
      (set-car! env-box (cons (list dv (%eg-find eg res) def-idx) (car env-box)))))

(define (%eg-opnd->class-w eg opnd env-box w)
  (cond
    ((integer? opnd)
     (if (%eg-w-is-32? w)
         (%eg-add! eg (list 'const32 w (%eg-norm-for-w w opnd)))
         (%eg-add! eg (list 'const (%eg-s64-norm opnd)))))
    ((%mir-vreg-id opnd)
     (let* ((v (%mir-vreg-id opnd))
            (hit (assq v (car env-box))))
       (if (not (assq v (car *eg-current-vreg-opnds*)))
           (set-car! *eg-current-vreg-opnds* (cons (cons v opnd) (car *eg-current-vreg-opnds*))))
       (if hit
           (%eg-find eg (cadr hit))
           (let ((id (%eg-add! eg (list 'vreg v))))
             (if id
                 (begin
                   (set-car! env-box (cons (list v id -1) (car env-box)))
                   (if (eq? (%eg-opnd-mty opnd) 'u32)
                       (%eg-mark-u32-proven! eg id))))
             id))))
    (else #f)))

(define (%eg-opnd->class eg opnd env-box)
  (%eg-opnd->class-w eg opnd env-box 'w64))

(define (%eg-format-vreg-opnd vreg-sym template-opnd)
  (let ((hit (assq vreg-sym (car *eg-current-vreg-opnds*))))
    (if hit
        (cdr hit)
        (%mir-vreg-with-sym template-opnd vreg-sym))))

(define (%eg-vregs-mov-compatible? dst src)
  (let ((dm (%eg-opnd-mty dst))
        (sm (%eg-opnd-mty src)))
    (cond
      ((and (not dm) (not sm)) #t)
      ((or (not dm) (not sm)) #f)
      ((not (eq? (lir-mty-gc-traced? dm) (lir-mty-gc-traced? sm))) #f)
      (else (= (lir-mty-bit-width dm) (lir-mty-bit-width sm))))))

(define (%eg-class-compat-vreg eg cid dst best-nodes env-box site-idx)
  (let* ((r (%eg-find eg cid))
         (bn (vector-ref best-nodes r))
         (dst-id (%mir-vreg-id dst))
         (try-sym
          (lambda (vsym)
            (and (not (equal? vsym dst-id))
                 (let ((vsrc (%eg-format-vreg-opnd vsym dst)))
                   (and (%eg-vregs-mov-compatible? dst vsrc)
                        vsrc))))))
    (or (and bn (eq? (car bn) 'vreg) (try-sym (cadr bn)))
        (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
          (cond
            ((or (null? xs) (<= fuel 0)) #f)
            ((and (eq? (caar xs) 'vreg) (try-sym (cadar xs))) => (lambda (v) v))
            (else (loop (cdr xs) (- fuel 1)))))
        (let eloop ((es (car env-box)) (best-idx 999999) (best-v #f))
          (if (null? es)
              best-v
              (let* ((e (car es))
                     (didx (caddr e)))
                (if (and (< didx site-idx)
                         (< didx best-idx)
                         (= (%eg-find eg (cadr e)) r))
                    (let ((v (try-sym (car e))))
                      (if v
                          (eloop (cdr es) didx v)
                          (eloop (cdr es) best-idx best-v)))
                    (eloop (cdr es) best-idx best-v))))))))

(define (%eg-best-leaf-opnd eg best-nodes cid orig-opnd template-opnd env-box site-idx)
  (let* ((r (%eg-find eg cid))
         (tm (%eg-opnd-mty template-opnd))
         (c (%eg-class-const-for-mty eg r tm)))
    (cond
      (c c)
      (else
       (or (%eg-class-compat-vreg eg r template-opnd best-nodes env-box site-idx)
           (let ((vr (%eg-class-vreg eg r)))
             (if vr
                 (let ((vsrc (%eg-format-vreg-opnd vr template-opnd)))
                   (if (%eg-vregs-mov-compatible? template-opnd vsrc)
                       vsrc
                       orig-opnd))
                 orig-opnd)))))))

;;; -----------------------------------------------------------------------
;;; 6. MIR Basic-Block Rewriter & Pass Entrypoints
;;; -----------------------------------------------------------------------

(define (%eg-rewrite-single-block bnode def-counts)
  (let* ((insts (cdddr bnode))
         (eg (%eg-make (mir-egraph-max-enodes)
                       (mir-egraph-max-eclasses)
                       (mir-egraph-max-fuel)))
         (env-box (cons '() '()))
         (prev-vopnds (car *eg-current-vreg-opnds*))
         (prev-denv (car *eg-current-def-env*))
         ;; Track rewrite sites: (inst-idx . (kind dst op a1 a2 cid orig-cost))
         (sites-box (cons '() '())))
    (set-car! *eg-current-vreg-opnds* '())
    (set-car! *eg-current-def-env* '())
    (if (list? (caddr bnode))
        (for-each
         (lambda (p)
           (let ((v (%mir-vreg-id p)))
             (if v
                 (set-car! *eg-current-vreg-opnds*
                           (cons (cons v p) (car *eg-current-vreg-opnds*))))))
         (caddr bnode)))
    (%eg-stat-inc! 0)
    ;; Populate e-graph from pure single-def ops inside this basic block
    (let scan ((is insts) (idx 0))
      (if (and (pair? is) (not (%eg-cutoff? eg)))
          (let* ((inst (car is))
                 (nxt (and (pair? (cdr is)) (cadr is)))
                 (op (and (pair? inst) (car inst)))
                 (len (if (pair? inst) (length inst) 0)))
            (cond
              ;; Single-def (%load-typed mty dst ...) records original vreg type & u32 provenance
              ((and (eq? op '%load-typed) (>= len 5)
                    (%mir-vreg-id (list-ref inst 2)))
               (let* ((dst (list-ref inst 2))
                      (dv (%mir-vreg-id dst))
                      (cid (%eg-opnd->class-w eg dst env-box (%eg-mty-width (cadr inst)))))
                 (if (and cid (eq? (cadr inst) 'u32))
                     (%eg-mark-u32-proven! eg cid)))
               (scan (cdr is) (+ idx 1)))
              ;; Single-def (%mov dst src) where src is int or width-compatible vreg (skip scheme-val)
              ((and (eq? op '%mov) (= len 3)
                    (%mir-vreg-id (list-ref inst 1))
                    (not (eq? (%eg-opnd-mty (list-ref inst 1)) 'scheme-val))
                    (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
               (let* ((dst (list-ref inst 1))
                      (src (list-ref inst 2))
                      (dv (%mir-vreg-id dst))
                      (dm (%eg-opnd-mty dst))
                      (dw (%eg-mty-width dm))
                      (sw (%eg-mty-width (%eg-opnd-mty src))))
                 (if (not (assq dv (car *eg-current-vreg-opnds*)))
                     (set-car! *eg-current-vreg-opnds* (cons (cons dv dst) (car *eg-current-vreg-opnds*))))
                 (if (or (integer? src)
                         (and (%mir-vreg-id src) (%eg-vregs-mov-compatible? dst src)))
                     (let ((cid (%eg-opnd->class-w eg src env-box dw)))
                       (if cid
                           (begin
                             (%eg-bind-def-vreg! eg env-box dv cid idx)
                             (if (eq? dm 'u32)
                                 (%eg-mark-u32-proven! eg cid)))))))
               (scan (cdr is) (+ idx 1)))
              ;; Unary width casts: (%zext/%sext/%trunc mty dst src)
              ((and (%eg-unary-cast-op? op) (= len 4)
                    (%mir-vreg-id (list-ref inst 2))
                    (not (eq? (cadr inst) 'scheme-val))
                    (not (eq? (%eg-opnd-mty (list-ref inst 2)) 'scheme-val))
                    (not (%mir-phys-reg-opnd? (list-ref inst 3)))
                    (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 2)) def-counts))
               (let* ((mty (cadr inst))
                      (w (%eg-mty-width mty))
                      (dst (list-ref inst 2))
                      (dv (%mir-vreg-id dst))
                      (src (list-ref inst 3))
                      (sw (if (%mir-vreg-id src)
                              (%eg-mty-width (%eg-opnd-mty src))
                              (if (eq? op '%trunc) 'w64 'i32)))
                      (c1 (%eg-opnd->class-w eg src env-box sw))
                      (res (and c1 (%eg-add! eg (list op w c1)))))
                 (if (not (assq dv (car *eg-current-vreg-opnds*)))
                     (set-car! *eg-current-vreg-opnds* (cons (cons dv dst) (car *eg-current-vreg-opnds*))))
                 (if res
                     (begin
                       (if (or (and (eq? op '%zext)
                                    (or (%eg-w-is-32? sw)
                                        (memq (%eg-opnd-mty src) '(i8 u8 i16 u16))
                                        (%eg-u32-proven? eg c1)))
                               (and (eq? op '%trunc) (eq? w 'u32)))
                           (%eg-mark-u32-proven! eg res))
                       (%eg-bind-def-vreg! eg env-box dv res idx)
                       (set-car! sites-box
                                 (cons (list idx 'unary dst op src #f res 1)
                                       (car sites-box)))))
                 (scan (cdr is) (+ idx 1))))
              ;; 3-arg pure %shr dst s1 s2 (single-def dst)
              ((and (eq? op '%shr) (= len 4)
                    (%mir-vreg-id (list-ref inst 1))
                    (not (eq? (%eg-opnd-mty (list-ref inst 1)) 'scheme-val))
                    (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                    (not (%mir-phys-reg-opnd? (list-ref inst 3)))
                    (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
               (let* ((dst (list-ref inst 1))
                      (dv (%mir-vreg-id dst))
                      (dw (%eg-mty-width (%eg-opnd-mty dst)))
                      (c1 (%eg-opnd->class-w eg (list-ref inst 2) env-box dw))
                      (c2 (%eg-opnd->class-w eg (list-ref inst 3) env-box dw))
                      (res (and c1 c2
                                (if (%eg-w-is-32? dw)
                                    (%eg-add! eg (list '%bin32 '%shr dw c1 c2))
                                    (%eg-add! eg (list '%shr c1 c2))))))
                 (if (not (assq dv (car *eg-current-vreg-opnds*)))
                     (set-car! *eg-current-vreg-opnds* (cons (cons dv dst) (car *eg-current-vreg-opnds*))))
                 (if res
                     (begin
                       (%eg-bind-def-vreg! eg env-box dv res idx)
                       (set-car! sites-box
                                 (cons (list idx 'shr3 dst '%shr
                                             (list-ref inst 2) (list-ref inst 3) res 1)
                                       (car sites-box)))))
                 (scan (cdr is) (+ idx 1))))
              ;; 2-address pair: (%mov dst s1) followed by (op dst s2), def-count(dst) == 2
              ((and (eq? op '%mov) (= len 3) nxt (pair? nxt) (= (length nxt) 3)
                    (%eg-pure-binop? (car nxt))
                    (%mir-vreg-id (list-ref inst 1))
                    (not (eq? (%eg-opnd-mty (list-ref inst 1)) 'scheme-val))
                    (eq? (%mir-vreg-id (list-ref inst 1)) (%mir-vreg-id (list-ref nxt 1)))
                    (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                    (not (%mir-phys-reg-opnd? (list-ref nxt 2)))
                    (let ((e (assq (%mir-vreg-id (list-ref inst 1)) def-counts)))
                      (and e (= (cdr e) 2))))
               (let* ((dst (list-ref inst 1))
                      (dv (%mir-vreg-id dst))
                      (dm (%eg-opnd-mty dst))
                      (dw (%eg-mty-width dm))
                      (op2 (car nxt))
                      (s1 (list-ref inst 2))
                      (s2 (list-ref nxt 2))
                      (c1 (%eg-opnd->class-w eg s1 env-box dw))
                      (c2 (if (and c1 (eq? (%mir-vreg-id s2) dv))
                              c1
                              (%eg-opnd->class-w eg s2 env-box dw)))
                      (res (and c1 c2
                                (if (%eg-w-is-32? dw)
                                    (%eg-add! eg (list '%bin32 (%eg-canon-op op2) dw c1 c2))
                                    (%eg-add! eg (list (%eg-canon-op op2) c1 c2))))))
                 (if (not (assq dv (car *eg-current-vreg-opnds*)))
                     (set-car! *eg-current-vreg-opnds* (cons (cons dv dst) (car *eg-current-vreg-opnds*))))
                 (if res
                     (begin
                       (if (and (not (%eg-w-is-32? dw))
                                (eq? (%eg-canon-op op2) '%bit-and)
                                (or (eqv? s1 4294967295) (eqv? s2 4294967295)
                                    (and c2 (%eg-class-has-const-w? eg c2 'w64 4294967295))
                                    (and c1 (%eg-class-has-const-w? eg c1 'w64 4294967295))))
                           (%eg-mark-u32-proven! eg res))
                       (%eg-bind-def-vreg! eg env-box dv res idx)
                       (set-car! sites-box
                                 (cons (list idx 'pair2 dst op2 s1 s2 res (%eg-op-cost op2))
                                       (car sites-box)))))
                 (scan (cddr is) (+ idx 2))))
              (else
               (scan (cdr is) (+ idx 1)))))))
    (let ((out-blk
           (if (null? (car sites-box))
               bnode
               (begin
                 (set-car! *eg-current-def-env* (car env-box))
                 (%eg-saturate! eg (mir-egraph-max-iters))
                 (let* ((ext (%eg-extract-costs eg))
                        (best-nodes (cdr ext))
                        (sites (car sites-box))
                        (changed-box (cons #f '())))
                   (let emit ((is insts) (idx 0) (acc '()))
                     (if (null? is)
                         (if (not (car changed-box))
                             bnode
                             (cons '%block (cons (cadr bnode) (cons (caddr bnode) (reverse acc)))))
                         (let ((site (assv idx sites)))
                           (if (not site)
                               (emit (cdr is) (+ idx 1) (cons (car is) acc))
                               (let* ((kind (list-ref site 1))
                                      (dst (list-ref site 2))
                                      (dm (%eg-opnd-mty dst))
                                      (dw (%eg-mty-width dm))
                                      (s1 (list-ref site 4))
                                      (s2 (list-ref site 5))
                                      (cid (%eg-find eg (list-ref site 6)))
                                      (orig-cost (list-ref site 7))
                                      (const-val (%eg-class-const-for-mty eg cid dm))
                                      (compat-vreg (%eg-class-compat-vreg eg cid dst best-nodes env-box idx))
                                      (bn (vector-ref best-nodes cid)))
                                 (cond
                                   ;; Cheapest: constant value fitting dst mty (cost 0 < orig-cost)
                                   ((and const-val (> orig-cost 0))
                                    (set-car! changed-box #t)
                                    (%eg-stat-inc! 1)
                                    (if (eq? kind 'pair2)
                                        (emit (cddr is) (+ idx 2) (cons (list '%mov dst const-val) acc))
                                        (emit (cdr is) (+ idx 1) (cons (list '%mov dst const-val) acc))))
                                   ;; Cheapest: existing width-compatible vreg copy (cost 0 < orig-cost)
                                   ((and compat-vreg (> orig-cost 0))
                                    (set-car! changed-box #t)
                                    (%eg-stat-inc! 1)
                                    (if (eq? kind 'pair2)
                                        (emit (cddr is) (+ idx 2) (cons (list '%mov dst compat-vreg) acc))
                                        (emit (cdr is) (+ idx 1) (cons (list '%mov dst compat-vreg) acc))))
                                   ;; Cheapest non-leaf op (pair2 only, width matched)
                                   ((and (eq? kind 'pair2)
                                         bn
                                         (not (memq (car bn) '(const const32 vreg)))
                                         (not (%eg-unary-cast-op? (car bn)))
                                         (if (%eg-w-is-32? dw)
                                             (and (eq? (car bn) '%bin32)
                                                  (eq? (caddr bn) dw)
                                                  (< (%eg-op-cost (cadr bn)) orig-cost))
                                             (and (not (eq? (car bn) '%bin32))
                                                  (< (%eg-op-cost (car bn)) orig-cost))))
                                    (let* ((nop (if (eq? (car bn) '%bin32) (cadr bn) (car bn)))
                                           (ch1 (if (eq? (car bn) '%bin32) (cadddr bn) (cadr bn)))
                                           (ch2 (if (eq? (car bn) '%bin32) (car (cddddr bn)) (caddr bn)))
                                           (a1 (%eg-best-leaf-opnd eg best-nodes ch1 s1 dst env-box idx))
                                           (a2 (%eg-best-leaf-opnd eg best-nodes ch2 s2 dst env-box idx)))
                                      (if (and a1 a2)
                                          (begin
                                            (set-car! changed-box #t)
                                            (%eg-stat-inc! 1)
                                            (emit (cddr is) (+ idx 2)
                                                  (cons (list nop dst a2)
                                                        (cons (list '%mov dst a1) acc))))
                                          (emit (cddr is) (+ idx 2)
                                                (cons (cadr is) (cons (car is) acc))))))
                                   (else
                                    (if (eq? kind 'pair2)
                                        (emit (cddr is) (+ idx 2) (cons (cadr is) (cons (car is) acc)))
                                        (emit (cdr is) (+ idx 1) (cons (car is) acc)))))))))))))))
      (set-car! *eg-current-vreg-opnds* prev-vopnds)
      (set-car! *eg-current-def-env* prev-denv)
      out-blk)))

(define (braun-ssa-egraph-blocks blocks)
  (if (or (not (%mir-block-list? blocks)) (null? blocks))
      blocks
      (let* ((def-counts (%mir-gvn-count-defs blocks))
             (changed-box (cons #f '()))
             (out (map (lambda (b)
                         (let ((nb (%eg-rewrite-single-block b def-counts)))
                           (if (not (eq? nb b)) (set-car! changed-box #t))
                           nb))
                       blocks)))
        (if (car changed-box) out blocks))))

(define (mir-ssa-egraph-optimize ir)
  (%mir-transform-fn-blocks ir braun-ssa-egraph-blocks))

;;; -----------------------------------------------------------------------
;;; 7. Declarative Picopass Descriptors (Issue #1298 / Phase O2)
;;; -----------------------------------------------------------------------
;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o2-sym-save-132c0* (car *symbol-counter*))

(define-picopass rule-egraph-add-zero
  :reads '(%add) :writes '(%mov)
  (InstWindow
    (((%mov ,d ,x) (%add ,d2 0) . ,rest)
     (guard (equal? d d2))
     (cons (list '%mov d x) rest))))

(define-picopass rule-egraph-mul-pow2
  :reads '(%imul) :writes '(%shl)
  (InstWindow
    (((%mov ,d ,x) (%imul ,d2 ,k) . ,rest)
     (guard (and (equal? d d2) (integer? k) (%eg-pow2-shift k)))
     (cons (list '%mov d x)
           (cons (list '%shl d (%eg-pow2-shift k)) rest)))))

(define-picopass rule-egraph-sub-self
  :reads '(%sub) :writes '(%mov)
  (InstWindow
    (((%mov ,d ,x) (%sub ,d2 ,x2) . ,rest)
     (guard (and (equal? d d2) (equal? x x2)))
     (cons (list '%mov d 0) rest))))

(define-picopass rule-egraph-xor-cancel
  :reads '(%bit-xor) :writes '(%mov)
  (InstWindow
    (((%mov ,d ,x) (%bit-xor ,d2 ,x2) . ,rest)
     (guard (and (equal? d d2) (equal? x x2)))
     (cons (list '%mov d 0) rest))))

(set-car! *symbol-counter* *o2-sym-save-132c0*)
