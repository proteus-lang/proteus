;;; =======================================================================
;;; Proteus Standard Library: Integer Mappings (SRFI 224 / fxmapping)
;;; Persistent Weight-Balanced Binary Search Tree (Adams delta=3, gamma=2)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Core Record Types & Persistent Weight-Balanced Tree Primitives

(define-record-type <fxm-node>
  (%make-fmnode key val size left right)
  %fmnode?
  (key %fm-key)
  (val %fm-val)
  (size %fm-size-raw)
  (left %fm-left)
  (right %fm-right))

(define-record-type <fxmapping>
  (%make-fxmapping root)
  fxmapping?
  (root %fxm-root))

(define-record-type <fxm-stop>
  (%make-fxm-stop vals)
  %fxm-stop?
  (vals %fxm-stop-vals))

(define %fxm-empty-obj (%make-fxmapping #f))

(define (%fxm-check who fm)
  (if (not (fxmapping? fm))
      (error (string-append who ": expected an fxmapping") fm)))

(define (%fxm-check-int who k)
  (if (not (exact-integer? k))
      (error (string-append who ": expected an exact integer key") k)))

(define (%fm-size t)
  (if t (%fm-size-raw t) 0))

(define (%fm-node k v l r)
  (%make-fmnode k v (+ 1 (+ (%fm-size l) (%fm-size r))) l r))

(define (%fm-single-l k v l r)
  (%fm-node (%fm-key r) (%fm-val r)
            (%fm-node k v l (%fm-left r))
            (%fm-right r)))

(define (%fm-single-r k v l r)
  (%fm-node (%fm-key l) (%fm-val l)
            (%fm-left l)
            (%fm-node k v (%fm-right l) r)))

(define (%fm-double-l k v l r)
  (let ((rl (%fm-left r)))
    (%fm-node (%fm-key rl) (%fm-val rl)
              (%fm-node k v l (%fm-left rl))
              (%fm-node (%fm-key r) (%fm-val r) (%fm-right rl) (%fm-right r)))))

(define (%fm-double-r k v l r)
  (let ((lr (%fm-right l)))
    (%fm-node (%fm-key lr) (%fm-val lr)
              (%fm-node (%fm-key l) (%fm-val l) (%fm-left l) (%fm-left lr))
              (%fm-node k v (%fm-right lr) r))))

(define (%fm-balance-l k v l r)
  (let ((ls (%fm-size l))
        (rs (%fm-size r)))
    (if (<= ls (+ 1 (* 3 rs)))
        (%fm-node k v l r)
        (if (< (%fm-size (%fm-right l)) (* 2 (%fm-size (%fm-left l))))
            (%fm-single-r k v l r)
            (%fm-double-r k v l r)))))

(define (%fm-balance-r k v l r)
  (let ((ls (%fm-size l))
        (rs (%fm-size r)))
    (if (<= rs (+ 1 (* 3 ls)))
        (%fm-node k v l r)
        (if (< (%fm-size (%fm-left r)) (* 2 (%fm-size (%fm-right r))))
            (%fm-single-l k v l r)
            (%fm-double-l k v l r)))))

(define (%fm-balance k v l r)
  (let ((ls (%fm-size l))
        (rs (%fm-size r)))
    (cond
      ((<= (+ ls rs) 1) (%fm-node k v l r))
      ((> rs (+ 1 (* 3 ls))) (%fm-balance-r k v l r))
      ((> ls (+ 1 (* 3 rs))) (%fm-balance-l k v l r))
      (else (%fm-node k v l r)))))

(define (%fm-insert-set k v t)
  (if (not t)
      (%make-fmnode k v 1 #f #f)
      (let ((tk (%fm-key t)))
        (cond
          ((< k tk) (%fm-balance tk (%fm-val t) (%fm-insert-set k v (%fm-left t)) (%fm-right t)))
          ((> k tk) (%fm-balance tk (%fm-val t) (%fm-left t) (%fm-insert-set k v (%fm-right t))))
          (else (%make-fmnode k v (%fm-size-raw t) (%fm-left t) (%fm-right t)))))))

(define (%fm-insert-adjoin k v t)
  (if (not t)
      (%make-fmnode k v 1 #f #f)
      (let ((tk (%fm-key t)))
        (cond
          ((< k tk) (%fm-balance tk (%fm-val t) (%fm-insert-adjoin k v (%fm-left t)) (%fm-right t)))
          ((> k tk) (%fm-balance tk (%fm-val t) (%fm-left t) (%fm-insert-adjoin k v (%fm-right t))))
          (else t)))))

(define (%fm-insert-comb comb k v t)
  (if (not t)
      (%make-fmnode k v 1 #f #f)
      (let ((tk (%fm-key t)))
        (cond
          ((< k tk) (%fm-balance tk (%fm-val t) (%fm-insert-comb comb k v (%fm-left t)) (%fm-right t)))
          ((> k tk) (%fm-balance tk (%fm-val t) (%fm-left t) (%fm-insert-comb comb k v (%fm-right t))))
          (else (%make-fmnode k (comb k v (%fm-val t)) (%fm-size-raw t) (%fm-left t) (%fm-right t)))))))

(define (%fm-join k v l r)
  (cond
    ((not l) (%fm-insert-set k v r))
    ((not r) (%fm-insert-set k v l))
    ((> (%fm-size l) (+ 1 (* 3 (%fm-size r))))
     (%fm-balance-l (%fm-key l) (%fm-val l) (%fm-left l) (%fm-join k v (%fm-right l) r)))
    ((> (%fm-size r) (+ 1 (* 3 (%fm-size l))))
     (%fm-balance-r (%fm-key r) (%fm-val r) (%fm-join k v l (%fm-left r)) (%fm-right r)))
    (else (%fm-node k v l r))))

(define (%fm-min-node t)
  (if (%fm-left t) (%fm-min-node (%fm-left t)) t))

(define (%fm-max-node t)
  (if (%fm-right t) (%fm-max-node (%fm-right t)) t))

(define (%fm-delete-min t)
  (if (not (%fm-left t))
      (%fm-right t)
      (%fm-balance (%fm-key t) (%fm-val t) (%fm-delete-min (%fm-left t)) (%fm-right t))))

(define (%fm-delete-max t)
  (if (not (%fm-right t))
      (%fm-left t)
      (%fm-balance (%fm-key t) (%fm-val t) (%fm-left t) (%fm-delete-max (%fm-right t)))))

(define (%fm-join2 l r)
  (cond
    ((not l) r)
    ((not r) l)
    ((<= (%fm-size l) (%fm-size r))
     (let ((m (%fm-min-node r)))
       (%fm-join (%fm-key m) (%fm-val m) l (%fm-delete-min r))))
    (else
     (let ((m (%fm-max-node l)))
       (%fm-join (%fm-key m) (%fm-val m) (%fm-delete-max l) r)))))

(define (%fm-lookup k t)
  (if (not t)
      #f
      (let ((tk (%fm-key t)))
        (cond
          ((< k tk) (%fm-lookup k (%fm-left t)))
          ((> k tk) (%fm-lookup k (%fm-right t)))
          (else t)))))

(define (%fm-delete k t)
  (if (not t)
      #f
      (let ((tk (%fm-key t)))
        (cond
          ((< k tk) (%fm-balance tk (%fm-val t) (%fm-delete k (%fm-left t)) (%fm-right t)))
          ((> k tk) (%fm-balance tk (%fm-val t) (%fm-left t) (%fm-delete k (%fm-right t))))
          (else (%fm-join2 (%fm-left t) (%fm-right t)))))))

(define (%fm-split k t)
  (if (not t)
      (values #f #f #f #f)
      (let ((tk (%fm-key t))
            (tv (%fm-val t))
            (l (%fm-left t))
            (r (%fm-right t)))
        (cond
          ((< k tk)
           (call-with-values (lambda () (%fm-split k l))
             (lambda (ll found fv lr)
               (values ll found fv (%fm-join tk tv lr r)))))
          ((> k tk)
           (call-with-values (lambda () (%fm-split k r))
             (lambda (rl found fv rr)
               (values (%fm-join tk tv l rl) found fv rr))))
          (else
           (values l #t tv r))))))

(define (%fm-union-comb comb t1 t2)
  (cond
    ((not t1) t2)
    ((not t2) t1)
    (else
     (let ((k (%fm-key t1))
           (v1 (%fm-val t1)))
       (call-with-values (lambda () (%fm-split k t2))
         (lambda (l2 found v2 r2)
           (let ((val (if found (comb k v1 v2) v1)))
             (%fm-join k val
                       (%fm-union-comb comb (%fm-left t1) l2)
                       (%fm-union-comb comb (%fm-right t1) r2)))))))))

(define (%fm-intersection-comb comb t1 t2)
  (if (or (not t1) (not t2))
      #f
      (let ((k (%fm-key t1))
            (v1 (%fm-val t1)))
        (call-with-values (lambda () (%fm-split k t2))
          (lambda (l2 found v2 r2)
            (let ((li (%fm-intersection-comb comb (%fm-left t1) l2))
                  (ri (%fm-intersection-comb comb (%fm-right t1) r2)))
              (if found
                  (%fm-join k (comb k v1 v2) li ri)
                  (%fm-join2 li ri))))))))

(define (%fm-difference t1 t2)
  (cond
    ((not t1) #f)
    ((not t2) t1)
    (else
     (let ((k (%fm-key t2)))
       (call-with-values (lambda () (%fm-split k t1))
         (lambda (l1 _1 _2 r1)
           (%fm-join2 (%fm-difference l1 (%fm-left t2))
                      (%fm-difference r1 (%fm-right t2)))))))))

(define (%fm-xor t1 t2)
  (cond
    ((not t1) t2)
    ((not t2) t1)
    (else
     (let ((k (%fm-key t1))
           (v1 (%fm-val t1)))
       (call-with-values (lambda () (%fm-split k t2))
         (lambda (l2 found _v r2)
           (let ((lx (%fm-xor (%fm-left t1) l2))
                 (rx (%fm-xor (%fm-right t1) r2)))
             (if found
                 (%fm-join2 lx rx)
                 (%fm-join k v1 lx rx)))))))))

(define (%fm-fold proc acc t)
  (if (not t)
      acc
      (let* ((a1 (%fm-fold proc acc (%fm-left t)))
             (a2 (proc (%fm-key t) (%fm-val t) a1)))
        (%fm-fold proc a2 (%fm-right t)))))

(define (%fm-fold-right proc acc t)
  (if (not t)
      acc
      (let* ((a1 (%fm-fold-right proc acc (%fm-right t)))
             (a2 (proc (%fm-key t) (%fm-val t) a1)))
        (%fm-fold-right proc a2 (%fm-left t)))))

(define (%fm-for-each proc t)
  (if t
      (begin
        (%fm-for-each proc (%fm-left t))
        (proc (%fm-key t) (%fm-val t))
        (%fm-for-each proc (%fm-right t)))))

(define (%fm-submap? veq t1 t2)
  (cond
    ((not t1) #t)
    ((not t2) #f)
    ((> (%fm-size t1) (%fm-size t2)) #f)
    (else
     (let ((k (%fm-key t1))
           (v1 (%fm-val t1)))
       (call-with-values (lambda () (%fm-split k t2))
         (lambda (l2 found v2 r2)
           (and found
                (veq v1 v2)
                (%fm-submap? veq (%fm-left t1) l2)
                (%fm-submap? veq (%fm-right t1) r2))))))))

(define (%fm-disjoint? t1 t2)
  (if (or (not t1) (not t2))
      #t
      (let ((k (%fm-key t1)))
        (call-with-values (lambda () (%fm-split k t2))
          (lambda (l2 found _v r2)
            (and (not found)
                 (%fm-disjoint? (%fm-left t1) l2)
                 (%fm-disjoint? (%fm-right t1) r2)))))))

(define (%fm-find-step pred t)
  (if (not t)
      #f
      (let ((rl (%fm-find-step pred (%fm-left t))))
        (if rl
            rl
            (if (pred (%fm-key t) (%fm-val t))
                t
                (%fm-find-step pred (%fm-right t)))))))

;; §2 Constructors

(define (fxmapping . kvs)
  (let loop ((xs kvs) (t #f))
    (if (null? xs)
        (%make-fxmapping t)
        (if (null? (cdr xs))
            (error "fxmapping: odd number of arguments")
            (let ((k (car xs))
                  (v (car (cdr xs))))
              (%fxm-check-int "fxmapping" k)
              (loop (cdr (cdr xs)) (%fm-insert-adjoin k v t)))))))

(define (fxmapping-unfold stop? mapper successor . seeds)
  (let loop ((ss seeds) (t #f))
    (if (apply stop? ss)
        (%make-fxmapping t)
        (call-with-values (lambda () (apply mapper ss))
          (lambda (k v)
            (%fxm-check-int "fxmapping-unfold" k)
            (call-with-values (lambda () (apply successor ss))
              (lambda next-ss
                (loop next-ss (%fm-insert-adjoin k v t)))))))))

(define (%fxm-apply-values first rest)
  (cond
    ((null? rest) (values first))
    ((null? (cdr rest)) (values first (car rest)))
    ((null? (cdr (cdr rest))) (values first (car rest) (car (cdr rest))))
    ((null? (cdr (cdr (cdr rest))))
     (values first (car rest) (car (cdr rest)) (car (cdr (cdr rest)))))
    (else
     (error "fxmapping-accumulate: too many stop values"))))

(define (fxmapping-accumulate proc . seeds)
  (let ((t-cell (cons #f '())))
    (let ((stop (lambda results (%make-fxm-stop results))))
      (let loop ((ss seeds))
        (let ((res (apply proc (cons stop ss))))
          (if (%fxm-stop? res)
              (%fxm-apply-values (%make-fxmapping (car t-cell)) (%fxm-stop-vals res))
              (if (and (pair? res) (pair? (cdr res)))
                  (let ((k (car res))
                        (v (car (cdr res)))
                        (next-ss (cdr (cdr res))))
                    (%fxm-check-int "fxmapping-accumulate" k)
                    (set-car! t-cell (%fm-insert-adjoin k v (car t-cell)))
                    (loop next-ss))
                  (error "fxmapping-accumulate: invalid step result" res))))))))

(define (alist->fxmapping/combinator comb alist)
  (let loop ((xs alist) (t #f))
    (if (null? xs)
        (%make-fxmapping t)
        (let ((p (car xs)))
          (%fxm-check-int "alist->fxmapping/combinator" (car p))
          (loop (cdr xs) (%fm-insert-comb comb (car p) (cdr p) t))))))

(define (alist->fxmapping alist)
  (alist->fxmapping/combinator (lambda (_k _new old) old) alist))

;; §3 Predicates

(define (fxmapping-contains? fm k)
  (%fxm-check "fxmapping-contains?" fm)
  (%fxm-check-int "fxmapping-contains?" k)
  (not (not (%fm-lookup k (%fxm-root fm)))))

(define (fxmapping-empty? fm)
  (%fxm-check "fxmapping-empty?" fm)
  (not (%fxm-root fm)))

(define (fxmapping-disjoint? fm1 fm2)
  (%fxm-check "fxmapping-disjoint?" fm1)
  (%fxm-check "fxmapping-disjoint?" fm2)
  (%fm-disjoint? (%fxm-root fm1) (%fxm-root fm2)))

(define (%fxm-chain pred fm1 fm2 rest)
  (%fxm-check "fxmapping comparison" fm1)
  (%fxm-check "fxmapping comparison" fm2)
  (let loop ((a fm1) (b fm2) (rs rest))
    (if (not (pred (%fxm-root a) (%fxm-root b)))
        #f
        (if (null? rs)
            #t
            (let ((next (car rs)))
              (%fxm-check "fxmapping comparison" next)
              (loop b next (cdr rs)))))))

(define (fxmapping=? cmp fm1 fm2 . rest)
  (let ((veq (lambda (a b) (=? cmp a b))))
    (%fxm-chain
     (lambda (t1 t2) (and (= (%fm-size t1) (%fm-size t2)) (%fm-submap? veq t1 t2)))
     fm1 fm2 rest)))

(define (fxmapping<=? cmp fm1 fm2 . rest)
  (let ((veq (lambda (a b) (=? cmp a b))))
    (%fxm-chain (lambda (t1 t2) (%fm-submap? veq t1 t2)) fm1 fm2 rest)))

(define (fxmapping<? cmp fm1 fm2 . rest)
  (let ((veq (lambda (a b) (=? cmp a b))))
    (%fxm-chain
     (lambda (t1 t2) (and (< (%fm-size t1) (%fm-size t2)) (%fm-submap? veq t1 t2)))
     fm1 fm2 rest)))

(define (fxmapping>=? cmp fm1 fm2 . rest)
  (let ((veq (lambda (a b) (=? cmp a b))))
    (%fxm-chain (lambda (t1 t2) (%fm-submap? veq t2 t1)) fm1 fm2 rest)))

(define (fxmapping>? cmp fm1 fm2 . rest)
  (let ((veq (lambda (a b) (=? cmp a b))))
    (%fxm-chain
     (lambda (t1 t2) (and (> (%fm-size t1) (%fm-size t2)) (%fm-submap? veq t2 t1)))
     fm1 fm2 rest)))

;; §4 Accessors

(define (fxmapping-ref fm k . rest)
  (%fxm-check "fxmapping-ref" fm)
  (%fxm-check-int "fxmapping-ref" k)
  (let* ((failure (if (null? rest)
                      (lambda () (error "fxmapping-ref: key not found" k))
                      (car rest)))
         (rest2 (if (null? rest) '() (cdr rest)))
         (success (if (null? rest2)
                      (lambda (v) v)
                      (car rest2)))
         (hit (%fm-lookup k (%fxm-root fm))))
    (if hit (success (%fm-val hit)) (failure))))

(define (fxmapping-ref/default fm k default)
  (%fxm-check "fxmapping-ref/default" fm)
  (%fxm-check-int "fxmapping-ref/default" k)
  (let ((hit (%fm-lookup k (%fxm-root fm))))
    (if hit (%fm-val hit) default)))

(define (fxmapping-min fm)
  (%fxm-check "fxmapping-min" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-min: empty fxmapping"))
    (let ((m (%fm-min-node t)))
      (values (%fm-key m) (%fm-val m)))))

(define (fxmapping-max fm)
  (%fxm-check "fxmapping-max" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-max: empty fxmapping"))
    (let ((m (%fm-max-node t)))
      (values (%fm-key m) (%fm-val m)))))

(define (fxmapping-size fm)
  (%fxm-check "fxmapping-size" fm)
  (%fm-size (%fxm-root fm)))

;; §5 Updaters

(define (fxmapping-adjoin/combinator fm comb . kvs)
  (%fxm-check "fxmapping-adjoin/combinator" fm)
  (let loop ((xs kvs) (t (%fxm-root fm)))
    (if (null? xs)
        (%make-fxmapping t)
        (if (null? (cdr xs))
            (error "fxmapping-adjoin/combinator: odd number of arguments")
            (let ((k (car xs))
                  (v (car (cdr xs))))
              (%fxm-check-int "fxmapping-adjoin/combinator" k)
              (loop (cdr (cdr xs)) (%fm-insert-comb comb k v t)))))))

(define (fxmapping-adjoin fm . kvs)
  (%fxm-check "fxmapping-adjoin" fm)
  (let loop ((xs kvs) (t (%fxm-root fm)))
    (if (null? xs)
        (%make-fxmapping t)
        (if (null? (cdr xs))
            (error "fxmapping-adjoin: odd number of arguments")
            (let ((k (car xs))
                  (v (car (cdr xs))))
              (%fxm-check-int "fxmapping-adjoin" k)
              (loop (cdr (cdr xs)) (%fm-insert-adjoin k v t)))))))

(define (fxmapping-set fm . kvs)
  (%fxm-check "fxmapping-set" fm)
  (let loop ((xs kvs) (t (%fxm-root fm)))
    (if (null? xs)
        (%make-fxmapping t)
        (if (null? (cdr xs))
            (error "fxmapping-set: odd number of arguments")
            (let ((k (car xs))
                  (v (car (cdr xs))))
              (%fxm-check-int "fxmapping-set" k)
              (loop (cdr (cdr xs)) (%fm-insert-set k v t)))))))

(define (fxmapping-adjust fm k proc)
  (%fxm-check "fxmapping-adjust" fm)
  (%fxm-check-int "fxmapping-adjust" k)
  (let* ((t (%fxm-root fm))
         (hit (%fm-lookup k t)))
    (if hit
        (%make-fxmapping (%fm-insert-set k (proc k (%fm-val hit)) t))
        fm)))

(define (fxmapping-delete-all fm keys)
  (%fxm-check "fxmapping-delete-all" fm)
  (let loop ((xs keys) (t (%fxm-root fm)))
    (if (null? xs)
        (%make-fxmapping t)
        (let ((k (car xs)))
          (%fxm-check-int "fxmapping-delete-all" k)
          (loop (cdr xs) (%fm-delete k t))))))

(define (fxmapping-delete fm . keys)
  (fxmapping-delete-all fm keys))

(define (fxmapping-update fm k proc . rest)
  (%fxm-check "fxmapping-update" fm)
  (%fxm-check-int "fxmapping-update" k)
  (let* ((failure (if (null? rest)
                      (lambda () (error "fxmapping-update: key not found" k))
                      (car rest)))
         (t (%fxm-root fm))
         (hit (%fm-lookup k t)))
    (if hit
        (proc k
              (%fm-val hit)
              (lambda (new-v) (%make-fxmapping (%fm-insert-set k new-v t)))
              (lambda () (%make-fxmapping (%fm-delete k t))))
        (failure))))

(define (fxmapping-alter fm k failure success)
  (%fxm-check "fxmapping-alter" fm)
  (%fxm-check-int "fxmapping-alter" k)
  (let* ((t (%fxm-root fm))
         (hit (%fm-lookup k t)))
    (if hit
        (success k
                 (%fm-val hit)
                 (lambda (new-v obj)
                   (values (%make-fxmapping (%fm-insert-set k new-v t)) obj))
                 (lambda (obj)
                   (values (%make-fxmapping (%fm-delete k t)) obj)))
        (failure
         (lambda (new-v obj)
           (values (%make-fxmapping (%fm-insert-set k new-v t)) obj))
         (lambda (obj)
           (values fm obj))))))

(define (fxmapping-delete-min fm)
  (%fxm-check "fxmapping-delete-min" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-delete-min: empty fxmapping"))
    (%make-fxmapping (%fm-delete-min t))))

(define (fxmapping-delete-max fm)
  (%fxm-check "fxmapping-delete-max" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-delete-max: empty fxmapping"))
    (%make-fxmapping (%fm-delete-max t))))

(define (fxmapping-pop-min fm)
  (%fxm-check "fxmapping-pop-min" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-pop-min: empty fxmapping"))
    (let ((m (%fm-min-node t)))
      (values (%fm-key m) (%fm-val m) (%make-fxmapping (%fm-delete-min t))))))

(define (fxmapping-pop-max fm)
  (%fxm-check "fxmapping-pop-max" fm)
  (let ((t (%fxm-root fm)))
    (if (not t)
        (error "fxmapping-pop-max: empty fxmapping"))
    (let ((m (%fm-max-node t)))
      (values (%fm-key m) (%fm-val m) (%make-fxmapping (%fm-delete-max t))))))

;; §6 Iteration, Mapping & Filtering

(define (fxmapping-count pred fm)
  (%fxm-check "fxmapping-count" fm)
  (%fm-fold (lambda (k v acc) (if (pred k v) (+ acc 1) acc)) 0 (%fxm-root fm)))

(define (fxmapping-any? pred fm)
  (%fxm-check "fxmapping-any?" fm)
  (not (not (%fm-find-step pred (%fxm-root fm)))))

(define (fxmapping-every? pred fm)
  (%fxm-check "fxmapping-every?" fm)
  (not (%fm-find-step (lambda (k v) (not (pred k v))) (%fxm-root fm))))

(define (fxmapping-find pred fm failure)
  (%fxm-check "fxmapping-find" fm)
  (let ((hit (%fm-find-step pred (%fxm-root fm))))
    (if hit
        (values (%fm-key hit) (%fm-val hit))
        (failure))))

(define (fxmapping-keys fm)
  (%fxm-check "fxmapping-keys" fm)
  (%fm-fold-right (lambda (k _v acc) (cons k acc)) '() (%fxm-root fm)))

(define (fxmapping-values fm)
  (%fxm-check "fxmapping-values" fm)
  (%fm-fold-right (lambda (_k v acc) (cons v acc)) '() (%fxm-root fm)))

(define (fxmapping-entries fm)
  (%fxm-check "fxmapping-entries" fm)
  (values (fxmapping-keys fm) (fxmapping-values fm)))

(define (fxmapping-map proc fm)
  (%fxm-check "fxmapping-map" fm)
  (let map-tree ((t (%fxm-root fm)))
    (if (not t)
        #f
        (%make-fmnode (%fm-key t)
                      (proc (%fm-key t) (%fm-val t))
                      (%fm-size-raw t)
                      (map-tree (%fm-left t))
                      (map-tree (%fm-right t))))))

(define (fxmapping-map-wrap proc fm)
  (%make-fxmapping (fxmapping-map proc fm)))

(define (fxmapping-for-each proc fm)
  (%fxm-check "fxmapping-for-each" fm)
  (%fm-for-each proc (%fxm-root fm)))

(define (fxmapping-fold proc nil fm)
  (%fxm-check "fxmapping-fold" fm)
  (%fm-fold proc nil (%fxm-root fm)))

(define (fxmapping-fold-right proc nil fm)
  (%fxm-check "fxmapping-fold-right" fm)
  (%fm-fold-right proc nil (%fxm-root fm)))

(define (fxmapping-map->list proc fm)
  (%fxm-check "fxmapping-map->list" fm)
  (%fm-fold-right (lambda (k v acc) (cons (proc k v) acc)) '() (%fxm-root fm)))

(define (fxmapping-filter pred fm)
  (%fxm-check "fxmapping-filter" fm)
  (%make-fxmapping
   (%fm-fold (lambda (k v t) (if (pred k v) (%fm-insert-set k v t) t))
             #f (%fxm-root fm))))

(define (fxmapping-remove pred fm)
  (%fxm-check "fxmapping-remove" fm)
  (%make-fxmapping
   (%fm-fold (lambda (k v t) (if (pred k v) t (%fm-insert-set k v t)))
             #f (%fxm-root fm))))

(define (fxmapping-partition pred fm)
  (%fxm-check "fxmapping-partition" fm)
  (let ((yes-cell (cons #f '()))
        (no-cell (cons #f '())))
    (%fm-for-each
     (lambda (k v)
       (if (pred k v)
           (set-car! yes-cell (%fm-insert-set k v (car yes-cell)))
           (set-car! no-cell (%fm-insert-set k v (car no-cell)))))
     (%fxm-root fm))
    (values (%make-fxmapping (car yes-cell))
            (%make-fxmapping (car no-cell)))))

(define (fxmapping-relation-map proc fm)
  (%fxm-check "fxmapping-relation-map" fm)
  (let ((t-cell (cons #f '())))
    (%fm-for-each
     (lambda (k v)
       (call-with-values (lambda () (proc k v))
         (lambda (nk nv)
           (%fxm-check-int "fxmapping-relation-map" nk)
           (set-car! t-cell (%fm-insert-adjoin nk nv (car t-cell))))))
     (%fxm-root fm))
    (%make-fxmapping (car t-cell))))

;; §7 Conversions & Generators

(define (fxmapping->alist fm)
  (%fxm-check "fxmapping->alist" fm)
  (%fm-fold-right (lambda (k v acc) (cons (cons k v) acc)) '() (%fxm-root fm)))

(define (fxmapping->decreasing-alist fm)
  (%fxm-check "fxmapping->decreasing-alist" fm)
  (%fm-fold (lambda (k v acc) (cons (cons k v) acc)) '() (%fxm-root fm)))

(define (fxmapping->generator fm . rest)
  (let* ((sub (if (null? rest)
                  fm
                  (let ((lo (car rest))
                        (hi (if (null? (cdr rest)) #f (car (cdr rest)))))
                    (if hi
                        (fxmapping-closed-open-interval fm lo hi)
                        (fxsubmapping>= fm lo)))))
         (list-cell (cons (fxmapping->alist sub) '())))
    (lambda ()
      (let ((xs (car list-cell)))
        (if (null? xs)
            (eof-object)
            (begin
              (set-car! list-cell (cdr xs))
              (car xs)))))))

(define (fxmapping->decreasing-generator fm . rest)
  (let* ((sub (if (null? rest)
                  fm
                  (let ((lo (car rest))
                        (hi (if (null? (cdr rest)) #f (car (cdr rest)))))
                    (if hi
                        (fxmapping-closed-open-interval fm lo hi)
                        (fxsubmapping>= fm lo)))))
         (list-cell (cons (fxmapping->decreasing-alist sub) '())))
    (lambda ()
      (let ((xs (car list-cell)))
        (if (null? xs)
            (eof-object)
            (begin
              (set-car! list-cell (cdr xs))
              (car xs)))))))

;; §8 Set Theory Operations

(define (fxmapping-union/combinator comb fm1 . rest)
  (%fxm-check "fxmapping-union/combinator" fm1)
  (let loop ((rs rest) (t (%fxm-root fm1)))
    (if (null? rs)
        (%make-fxmapping t)
        (let ((fm (car rs)))
          (%fxm-check "fxmapping-union/combinator" fm)
          (loop (cdr rs) (%fm-union-comb comb t (%fxm-root fm)))))))

(define (fxmapping-union fm1 . rest)
  (apply fxmapping-union/combinator
         (cons (lambda (_k v1 _v2) v1) (cons fm1 rest))))

(define (fxmapping-intersection/combinator comb fm1 . rest)
  (%fxm-check "fxmapping-intersection/combinator" fm1)
  (let loop ((rs rest) (t (%fxm-root fm1)))
    (if (null? rs)
        (%make-fxmapping t)
        (let ((fm (car rs)))
          (%fxm-check "fxmapping-intersection/combinator" fm)
          (loop (cdr rs) (%fm-intersection-comb comb t (%fxm-root fm)))))))

(define (fxmapping-intersection fm1 . rest)
  (apply fxmapping-intersection/combinator
         (cons (lambda (_k v1 _v2) v1) (cons fm1 rest))))

(define (fxmapping-difference fm1 . rest)
  (%fxm-check "fxmapping-difference" fm1)
  (let loop ((rs rest) (t (%fxm-root fm1)))
    (if (null? rs)
        (%make-fxmapping t)
        (let ((fm (car rs)))
          (%fxm-check "fxmapping-difference" fm)
          (loop (cdr rs) (%fm-difference t (%fxm-root fm)))))))

(define (fxmapping-xor fm1 fm2)
  (%fxm-check "fxmapping-xor" fm1)
  (%fxm-check "fxmapping-xor" fm2)
  (%make-fxmapping (%fm-xor (%fxm-root fm1) (%fxm-root fm2))))

;; §9 Submappings, Intervals & Split

(define (fxmapping-open-interval fm low high)
  (%fxm-check "fxmapping-open-interval" fm)
  (call-with-values (lambda () (%fm-split low (%fxm-root fm)))
    (lambda (_1 _2 _3 r1)
      (call-with-values (lambda () (%fm-split high r1))
        (lambda (mid _4 _5 _6)
          (%make-fxmapping mid))))))

(define (fxmapping-closed-interval fm low high)
  (%fxm-check "fxmapping-closed-interval" fm)
  (call-with-values (lambda () (%fm-split low (%fxm-root fm)))
    (lambda (_1 flo vlo r1)
      (let ((t1 (if flo (%fm-insert-set low vlo r1) r1)))
        (call-with-values (lambda () (%fm-split high t1))
          (lambda (mid fhi vhi _2)
            (%make-fxmapping (if fhi (%fm-insert-set high vhi mid) mid))))))))

(define (fxmapping-open-closed-interval fm low high)
  (%fxm-check "fxmapping-open-closed-interval" fm)
  (call-with-values (lambda () (%fm-split low (%fxm-root fm)))
    (lambda (_1 _2 _3 r1)
      (call-with-values (lambda () (%fm-split high r1))
        (lambda (mid fhi vhi _4)
          (%make-fxmapping (if fhi (%fm-insert-set high vhi mid) mid)))))))

(define (fxmapping-closed-open-interval fm low high)
  (%fxm-check "fxmapping-closed-open-interval" fm)
  (call-with-values (lambda () (%fm-split low (%fxm-root fm)))
    (lambda (_1 flo vlo r1)
      (let ((t1 (if flo (%fm-insert-set low vlo r1) r1)))
        (call-with-values (lambda () (%fm-split high t1))
          (lambda (mid _2 _3 _4)
            (%make-fxmapping mid)))))))

(define (fxsubmapping= fm k)
  (%fxm-check "fxsubmapping=" fm)
  (let ((hit (%fm-lookup k (%fxm-root fm))))
    (if hit
        (%make-fxmapping (%make-fmnode k (%fm-val hit) 1 #f #f))
        %fxm-empty-obj)))

(define (fxsubmapping< fm k)
  (%fxm-check "fxsubmapping<" fm)
  (call-with-values (lambda () (%fm-split k (%fxm-root fm)))
    (lambda (l _1 _2 _3) (%make-fxmapping l))))

(define (fxsubmapping<= fm k)
  (%fxm-check "fxsubmapping<=" fm)
  (call-with-values (lambda () (%fm-split k (%fxm-root fm)))
    (lambda (l found fv _1)
      (%make-fxmapping (if found (%fm-insert-set k fv l) l)))))

(define (fxsubmapping> fm k)
  (%fxm-check "fxsubmapping>" fm)
  (call-with-values (lambda () (%fm-split k (%fxm-root fm)))
    (lambda (_1 _2 _3 r) (%make-fxmapping r))))

(define (fxsubmapping>= fm k)
  (%fxm-check "fxsubmapping>=" fm)
  (call-with-values (lambda () (%fm-split k (%fxm-root fm)))
    (lambda (_1 found fv r)
      (%make-fxmapping (if found (%fm-insert-set k fv r) r)))))

(define (fxmapping-split fm k)
  (%fxm-check "fxmapping-split" fm)
  (call-with-values (lambda () (%fm-split k (%fxm-root fm)))
    (lambda (l found fv r)
      (values (%make-fxmapping (if found (%fm-insert-set k fv l) l))
              (%make-fxmapping r)))))
