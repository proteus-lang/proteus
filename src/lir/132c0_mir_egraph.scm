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

(define (%eg-canon-op op)
  (cond
    ((eq? op '%raw-add) '%add)
    ((eq? op '%raw-sub) '%sub)
    ((eq? op '%raw-mul) '%imul)
    (else op)))

(define (%eg-pow2-shift n)
  (if (or (not (integer? n)) (<= n 0))
      #f
      (let loop ((v n) (k 0) (fuel 64))
        (cond
          ((<= fuel 0) #f)
          ((= v 1) (if (and (>= k 1) (<= k 62)) k #f))
          ((= (modulo v 2) 0) (loop (quotient v 2) (+ k 1) (- fuel 1)))
          (else #f)))))

(define (%eg-eval-binop op a b)
  (let ((cop (%eg-canon-op op)))
    (cond
      ((eq? cop '%add) (%eg-s64-norm (+ a b)))
      ((eq? cop '%sub) (%eg-s64-norm (- a b)))
      ((eq? cop '%imul) (%eg-s64-norm (* a b)))
      ((eq? cop '%bit-and) (%eg-s64-norm (bitwise-and a b)))
      ((eq? cop '%bit-or) (%eg-s64-norm (bitwise-ior a b)))
      ((eq? cop '%bit-xor) (%eg-s64-norm (bitwise-xor a b)))
      ((and (eq? cop '%shl) (>= b 0) (< b 64))
       (%eg-s64-norm (arithmetic-shift a b)))
      ((and (eq? cop '%sar) (>= b 0) (< b 64))
       (%eg-s64-norm (arithmetic-shift (%eg-s64-norm a) (- 0 b))))
      ((and (eq? cop '%shr) (>= b 0) (< b 64))
       (%eg-s64-norm (arithmetic-shift (%eg-u64-norm a) (- 0 b))))
      (else #f))))

(define (%eg-op-cost op)
  (let ((cop (%eg-canon-op op)))
    (cond
      ((eq? cop '%imul) 3)
      ((%eg-pure-binop? cop) 1)
      (else 100))))

;;; -----------------------------------------------------------------------
;;; 3. Union-Find + Hash-Consing e-graph Representation
;;; egraph vector layout (10 slots):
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
;;; -----------------------------------------------------------------------

(define (%eg-make max-nodes max-cls fuel)
  (let* ((cap-cls (if (< max-cls 4) 4 max-cls))
         (cap-nodes (if (< max-nodes 4) 4 max-nodes))
         (parents (make-vector cap-cls 0))
         (nodes (make-vector cap-cls '()))
         (hc (make-vector 256 '())))
    (vector 'mir-egraph parents nodes hc
            (cons 0 '()) (cons 0 '()) (cons fuel '()) (cons #f '())
            cap-nodes cap-cls)))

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

(define (%eg-hash-node node)
  (let ((h (cond
             ((eq? (car node) 'const)
              (modulo (if (< (cadr node) 0) (- 0 (cadr node)) (cadr node)) 256))
             ((eq? (car node) 'vreg)
              (modulo (symbol->hash-idx (cadr node)) 256))
             (else
              (let ((h0 (symbol->hash-idx (car node)))
                    (c1 (cadr node))
                    (c2 (caddr node)))
                (modulo (+ (+ h0 (* c1 17)) (* c2 31)) 256))))))
    (if (< h 0) (+ h 256) h)))

(define (%eg-canon-node eg node)
  (if (memq (car node) '(const vreg))
      node
      (let* ((op (%eg-canon-op (car node)))
             (a (%eg-find eg (cadr node)))
             (b (%eg-find eg (caddr node))))
        (if (and (%eg-comm-op? op) (> a b))
            (list op b a)
            (list op a b)))))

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
                   (nkeep (vector-ref nodes keep))
                   (ndrop (vector-ref nodes drop)))
              (vector-set! parents drop keep)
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

(define (%eg-class-vreg eg cid)
  (let ((r (%eg-find eg cid)))
    (let loop ((xs (vector-ref (vector-ref eg 2) r)) (fuel 64))
      (cond
        ((or (null? xs) (<= fuel 0)) #f)
        ((eq? (caar xs) 'vreg) (cadar xs))
        (else (loop (cdr xs) (- fuel 1)))))))

(define (%eg-class-has-zero? eg cid)
  (let ((c (%eg-class-const eg cid)))
    (and c (= c 0))))

(define (%eg-class-has-const? eg cid k)
  (let ((c (%eg-class-const eg cid)))
    (and c (= c k))))

;;; -----------------------------------------------------------------------
;;; 4. Bounded Equality Saturation (Pure, Total, %poison/%ub Preserving)
;;; -----------------------------------------------------------------------

(define (%eg-apply-node-rules! eg cid node pending-box)
  (if (or (%eg-cutoff? eg) (memq (car node) '(const vreg)))
      #f
      (let* ((op (car node))
             (a (%eg-find eg (cadr node)))
             (b (%eg-find eg (caddr node)))
             (ca (%eg-class-const eg a))
             (cb (%eg-class-const eg b))
             (add-eq! (lambda (target-id)
                        (if (and target-id (not (= (%eg-find eg target-id) (%eg-find eg cid))))
                            (set-car! pending-box (cons (cons cid target-id) (car pending-box)))))))
        ;; Constant folding (total mod 2^64 wrapping; shifts 0..63 only)
        (if (and ca cb)
            (let ((fv (%eg-eval-binop op ca cb)))
              (if fv (add-eq! (%eg-add! eg (list 'const fv))))))
        ;; Algebraic identities & self-cancellation
        (cond
          ((%eg-is-add-op? op)
           (if (%eg-class-has-zero? eg b) (add-eq! a))
           (if (%eg-class-has-zero? eg a) (add-eq! b)))
          ((%eg-is-sub-op? op)
           (if (%eg-class-has-zero? eg b) (add-eq! a))
           (if (= a b) (add-eq! (%eg-add! eg (list 'const 0)))))
          ((%eg-is-mul-op? op)
           (if (or (%eg-class-has-zero? eg a) (%eg-class-has-zero? eg b))
               (add-eq! (%eg-add! eg (list 'const 0))))
           (if (%eg-class-has-const? eg b 1) (add-eq! a))
           (if (%eg-class-has-const? eg a 1) (add-eq! b))
           (if (%eg-class-has-const? eg b 2) (add-eq! (%eg-add! eg (list '%add a a))))
           (if (%eg-class-has-const? eg a 2) (add-eq! (%eg-add! eg (list '%add b b))))
           (let ((k (or (and cb (%eg-pow2-shift cb)) (and ca (%eg-pow2-shift ca)))))
             (if k
                 (let ((src (if (and cb (%eg-pow2-shift cb)) a b))
                       (kc (%eg-add! eg (list 'const k))))
                   (if kc (add-eq! (%eg-add! eg (list '%shl src kc))))))))
          ((eq? op '%bit-and)
           (if (or (%eg-class-has-zero? eg a) (%eg-class-has-zero? eg b))
               (add-eq! (%eg-add! eg (list 'const 0))))
           (if (%eg-class-has-const? eg b -1) (add-eq! a))
           (if (%eg-class-has-const? eg a -1) (add-eq! b))
           (if (= a b) (add-eq! a)))
          ((eq? op '%bit-or)
           (if (or (%eg-class-has-const? eg a -1) (%eg-class-has-const? eg b -1))
               (add-eq! (%eg-add! eg (list 'const -1))))
           (if (%eg-class-has-zero? eg b) (add-eq! a))
           (if (%eg-class-has-zero? eg a) (add-eq! b))
           (if (= a b) (add-eq! a)))
          ((eq? op '%bit-xor)
           (if (%eg-class-has-zero? eg b) (add-eq! a))
           (if (%eg-class-has-zero? eg a) (add-eq! b))
           (if (= a b) (add-eq! (%eg-add! eg (list 'const 0)))))
          ((memq op '(%shl %shr %sar))
           (if (%eg-class-has-zero? eg b) (add-eq! a))))
        ;; Cancellation, absorption & bounded associativity (guard node budget)
        (if (and (< (car (vector-ref eg 5)) (vector-ref eg 8))
                 (not (%eg-cutoff? eg)))
            (let ((nodes (vector-ref eg 2)))
              ;; Check child nodes of a and b for cancellation/absorption/assoc
              (let scan-a ((ans (vector-ref nodes a)) (af 16))
                (if (and (pair? ans) (> af 0) (not (%eg-cutoff? eg)))
                    (let ((an (car ans)))
                      (if (and (pair? an) (not (memq (car an) '(const vreg))))
                          (cond
                            ;; (+ (- x y) y) -> x
                            ((and (%eg-is-add-op? op) (%eg-is-sub-op? (car an))
                                  (= (%eg-find eg (caddr an)) b))
                             (add-eq! (cadr an)))
                            ;; (- (+ x y) y) -> x ; (- (+ y x) y) -> x
                            ((and (%eg-is-sub-op? op) (%eg-is-add-op? (car an)))
                             (cond
                               ((= (%eg-find eg (caddr an)) b) (add-eq! (cadr an)))
                               ((= (%eg-find eg (cadr an)) b) (add-eq! (caddr an)))))
                            ;; (xor (xor x y) y) -> x
                            ((and (eq? op '%bit-xor) (eq? (car an) '%bit-xor))
                             (cond
                               ((= (%eg-find eg (caddr an)) b) (add-eq! (cadr an)))
                               ((= (%eg-find eg (cadr an)) b) (add-eq! (caddr an)))))
                            ;; (and (or x y) x) -> x
                            ((and (eq? op '%bit-and) (eq? (car an) '%bit-or)
                                  (or (= (%eg-find eg (cadr an)) b)
                                      (= (%eg-find eg (caddr an)) b)))
                             (add-eq! b))
                            ;; (or (and x y) x) -> x
                            ((and (eq? op '%bit-or) (eq? (car an) '%bit-and)
                                  (or (= (%eg-find eg (cadr an)) b)
                                      (= (%eg-find eg (caddr an)) b)))
                             (add-eq! b))
                            ;; Bounded associativity: (op (op x c1) c2) -> (op x (op c1 c2))
                            ((and (%eg-assoc-op? op) (eq? (car an) op)
                                  cb (or (%eg-class-const eg (cadr an))
                                         (%eg-class-const eg (caddr an))))
                             (let* ((kc (if (%eg-class-const eg (cadr an)) (cadr an) (caddr an)))
                                    (xc (if (%eg-class-const eg (cadr an)) (caddr an) (cadr an)))
                                    (rhs (%eg-add! eg (list op kc b))))
                               (if rhs (add-eq! (%eg-add! eg (list op xc rhs))))))))
                      (scan-a (cdr ans) (- af 1)))))
              ;; Mirror check for (+ y (- x y)) -> x and (and x (or x y)) -> x
              (let scan-b ((bns (vector-ref nodes b)) (bf 16))
                (if (and (pair? bns) (> bf 0) (not (%eg-cutoff? eg)))
                    (let ((bn (car bns)))
                      (if (and (pair? bn) (not (memq (car bn) '(const vreg))))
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
                                  ca (or (%eg-class-const eg (cadr bn))
                                         (%eg-class-const eg (caddr bn))))
                             (let* ((kc (if (%eg-class-const eg (cadr bn)) (cadr bn) (caddr bn)))
                                    (xc (if (%eg-class-const eg (cadr bn)) (caddr bn) (cadr bn)))
                                    (rhs (%eg-add! eg (list op a kc))))
                               (if rhs (add-eq! (%eg-add! eg (list op xc rhs))))))))
                      (scan-b (cdr bns) (- bf 1))))))))))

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
                                        ((eq? (car nd) 'const) 0)
                                        ((eq? (car nd) 'vreg) 0)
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

(define (%eg-opnd->class eg opnd env-box)
  (cond
    ((integer? opnd) (%eg-add! eg (list 'const (%eg-s64-norm opnd))))
    ((%mir-vreg-id opnd)
     (let* ((v (%mir-vreg-id opnd))
            (hit (assq v (car env-box))))
       (if hit
           (%eg-find eg (cdr hit))
           (let ((id (%eg-add! eg (list 'vreg v))))
             (if id (set-car! env-box (cons (cons v id) (car env-box))))
             id))))
    (else #f)))

(define (%eg-format-vreg-opnd vreg-sym template-opnd)
  (if (and (pair? template-opnd) (eq? (car template-opnd) '%reg))
      (list '%reg vreg-sym)
      vreg-sym))

(define (%eg-best-leaf-opnd eg best-nodes cid orig-opnd template-opnd)
  (let* ((r (%eg-find eg cid))
         (c (%eg-class-const eg r)))
    (cond
      (c c)
      (else
       (let ((bn (vector-ref best-nodes r)))
         (if (and bn (eq? (car bn) 'vreg))
             (%eg-format-vreg-opnd (cadr bn) template-opnd)
             (let ((vr (%eg-class-vreg eg r)))
               (if vr (%eg-format-vreg-opnd vr template-opnd) orig-opnd))))))))

;;; -----------------------------------------------------------------------
;;; 6. MIR Basic-Block Rewriter & Pass Entrypoints
;;; -----------------------------------------------------------------------

(define (%eg-rewrite-single-block bnode def-counts)
  (let* ((insts (cdddr bnode))
         (eg (%eg-make (mir-egraph-max-enodes)
                       (mir-egraph-max-eclasses)
                       (mir-egraph-max-fuel)))
         (env-box (cons '() '()))
         ;; Track rewrite sites: (inst-idx . (kind dst op a1 a2 cid orig-cost))
         (sites-box (cons '() '())))
    (%eg-stat-inc! 0)
    ;; Populate e-graph from pure single-def ops inside this basic block
    (let scan ((is insts) (idx 0))
      (if (and (pair? is) (not (%eg-cutoff? eg)))
          (let* ((inst (car is))
                 (nxt (and (pair? (cdr is)) (cadr is)))
                 (op (and (pair? inst) (car inst)))
                 (len (if (pair? inst) (length inst) 0)))
            (cond
              ;; Single-def (%mov dst src) where src is int or vreg
              ((and (eq? op '%mov) (= len 3)
                    (%mir-vreg-id (list-ref inst 1))
                    (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
               (let* ((dv (%mir-vreg-id (list-ref inst 1)))
                      (cid (%eg-opnd->class eg (list-ref inst 2) env-box)))
                 (if cid
                     (set-car! env-box (cons (cons dv cid) (car env-box)))))
               (scan (cdr is) (+ idx 1)))
              ;; 3-arg pure %shr dst s1 s2 (single-def dst)
              ((and (eq? op '%shr) (= len 4)
                    (%mir-vreg-id (list-ref inst 1))
                    (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                    (not (%mir-phys-reg-opnd? (list-ref inst 3)))
                    (%mir-gvn-is-single-def? (%mir-vreg-id (list-ref inst 1)) def-counts))
               (let* ((dv (%mir-vreg-id (list-ref inst 1)))
                      (c1 (%eg-opnd->class eg (list-ref inst 2) env-box))
                      (c2 (%eg-opnd->class eg (list-ref inst 3) env-box))
                      (res (and c1 c2 (%eg-add! eg (list '%shr c1 c2)))))
                 (if res
                     (begin
                       (set-car! env-box (cons (cons dv res) (car env-box)))
                       (set-car! sites-box
                                 (cons (list idx 'shr3 (list-ref inst 1) '%shr
                                             (list-ref inst 2) (list-ref inst 3) res 1)
                                       (car sites-box)))))
                 (scan (cdr is) (+ idx 1))))
              ;; 2-address pair: (%mov dst s1) followed by (op dst s2), def-count(dst) == 2
              ((and (eq? op '%mov) (= len 3) nxt (pair? nxt) (= (length nxt) 3)
                    (%eg-pure-binop? (car nxt))
                    (%mir-vreg-id (list-ref inst 1))
                    (eq? (%mir-vreg-id (list-ref inst 1)) (%mir-vreg-id (list-ref nxt 1)))
                    (not (%mir-phys-reg-opnd? (list-ref inst 2)))
                    (not (%mir-phys-reg-opnd? (list-ref nxt 2)))
                    (let ((e (assq (%mir-vreg-id (list-ref inst 1)) def-counts)))
                      (and e (= (cdr e) 2))))
               (let* ((dst (list-ref inst 1))
                      (dv (%mir-vreg-id dst))
                      (op2 (car nxt))
                      (s1 (list-ref inst 2))
                      (s2 (list-ref nxt 2))
                      (c1 (%eg-opnd->class eg s1 env-box))
                      (c2 (if (and c1 (eq? (%mir-vreg-id s2) dv))
                              c1
                              (%eg-opnd->class eg s2 env-box)))
                      (res (and c1 c2 (%eg-add! eg (list (%eg-canon-op op2) c1 c2)))))
                 (if res
                     (begin
                       (set-car! env-box (cons (cons dv res) (car env-box)))
                       (set-car! sites-box
                                 (cons (list idx 'pair2 dst op2 s1 s2 res (%eg-op-cost op2))
                                       (car sites-box)))))
                 (scan (cddr is) (+ idx 2))))
              (else
               (scan (cdr is) (+ idx 1)))))))
    (if (null? (car sites-box))
        bnode
        (begin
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
                               (op (list-ref site 3))
                               (s1 (list-ref site 4))
                               (s2 (list-ref site 5))
                               (cid (%eg-find eg (list-ref site 6)))
                               (orig-cost (list-ref site 7))
                               (const-val (%eg-class-const eg cid))
                               (bn (vector-ref best-nodes cid)))
                          (cond
                            ;; Cheapest: constant value (cost 0 < orig-cost)
                            ((and const-val (> orig-cost 0))
                             (set-car! changed-box #t)
                             (%eg-stat-inc! 1)
                             (if (eq? kind 'pair2)
                                 (emit (cddr is) (+ idx 2) (cons (list '%mov dst const-val) acc))
                                 (emit (cdr is) (+ idx 1) (cons (list '%mov dst const-val) acc))))
                            ;; Cheapest: existing vreg copy (cost 0 < orig-cost)
                            ((and bn (eq? (car bn) 'vreg)
                                  (not (equal? (cadr bn) (%mir-vreg-id dst)))
                                  (> orig-cost 0))
                             (let ((vsrc (%eg-format-vreg-opnd (cadr bn) dst)))
                               (set-car! changed-box #t)
                               (%eg-stat-inc! 1)
                               (if (eq? kind 'pair2)
                                   (emit (cddr is) (+ idx 2) (cons (list '%mov dst vsrc) acc))
                                   (emit (cdr is) (+ idx 1) (cons (list '%mov dst vsrc) acc)))))
                            ;; Cheaper op (e.g. mul by power-of-2 -> shl, mul by 2 -> add)
                            ((and bn (not (memq (car bn) '(const vreg)))
                                  (< (%eg-op-cost (car bn)) orig-cost))
                             (let* ((nop (car bn))
                                    (a1 (%eg-best-leaf-opnd eg best-nodes (cadr bn) s1 dst))
                                    (a2 (%eg-best-leaf-opnd eg best-nodes (caddr bn) s2 dst)))
                               (if (and a1 a2 (eq? kind 'pair2))
                                   (begin
                                     (set-car! changed-box #t)
                                     (%eg-stat-inc! 1)
                                     (emit (cddr is) (+ idx 2)
                                           (cons (list nop dst a2)
                                                 (cons (list '%mov dst a1) acc))))
                                   (if (eq? kind 'pair2)
                                       (emit (cddr is) (+ idx 2)
                                             (cons (cadr is) (cons (car is) acc)))
                                       (emit (cdr is) (+ idx 1) (cons (car is) acc))))))
                            (else
                             (if (eq? kind 'pair2)
                                 (emit (cddr is) (+ idx 2) (cons (cadr is) (cons (car is) acc)))
                                 (emit (cdr is) (+ idx 1) (cons (car is) acc)))))))))))))))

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
