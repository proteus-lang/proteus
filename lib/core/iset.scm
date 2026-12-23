;;; =======================================================================
;;; Proteus Standard Library: Integer Sets (SRFI 217)
;;; Persistent Weight-Balanced Binary Search Tree (Adams delta=3, gamma=2)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Core Record Types & Persistent Weight-Balanced Tree Primitives

(define-record-type <iset-node>
  (%make-tnode key size left right)
  %tnode?
  (key %tn-key)
  (size %tn-size)
  (left %tn-left)
  (right %tn-right))

(define-record-type <iset>
  (%make-iset root)
  iset?
  (root %iset-root))

(define-record-type <iset-cursor>
  (%make-iset-cursor stack)
  %iset-cursor?
  (stack %ic-stack))

(define %iset-empty-obj (%make-iset #f))

(define (%iset-check who s)
  (if (not (iset? s))
      (error (string-append who ": expected an iset") s)))

(define (%iset-check-int who x)
  (if (not (exact-integer? x))
      (error (string-append who ": expected an exact integer") x)))

(define (%t-size t)
  (if t (%tn-size t) 0))

(define (%t-node k l r)
  (%make-tnode k (+ 1 (+ (%t-size l) (%t-size r))) l r))

(define (%t-single-l k l r)
  (%t-node (%tn-key r) (%t-node k l (%tn-left r)) (%tn-right r)))

(define (%t-single-r k l r)
  (%t-node (%tn-key l) (%tn-left l) (%t-node k (%tn-right l) r)))

(define (%t-double-l k l r)
  (let ((rl (%tn-left r)))
    (%t-node (%tn-key rl)
             (%t-node k l (%tn-left rl))
             (%t-node (%tn-key r) (%tn-right rl) (%tn-right r)))))

(define (%t-double-r k l r)
  (let ((lr (%tn-right l)))
    (%t-node (%tn-key lr)
             (%t-node (%tn-key l) (%tn-left l) (%tn-left lr))
             (%t-node k (%tn-right lr) r))))

(define (%t-balance-l k l r)
  (let ((ls (%t-size l))
        (rs (%t-size r)))
    (if (<= ls (+ 1 (* 3 rs)))
        (%t-node k l r)
        (if (< (%t-size (%tn-right l)) (* 2 (%t-size (%tn-left l))))
            (%t-single-r k l r)
            (%t-double-r k l r)))))

(define (%t-balance-r k l r)
  (let ((ls (%t-size l))
        (rs (%t-size r)))
    (if (<= rs (+ 1 (* 3 ls)))
        (%t-node k l r)
        (if (< (%t-size (%tn-left r)) (* 2 (%t-size (%tn-right r))))
            (%t-single-l k l r)
            (%t-double-l k l r)))))

(define (%t-balance k l r)
  (let ((ls (%t-size l))
        (rs (%t-size r)))
    (cond
      ((<= (+ ls rs) 1) (%t-node k l r))
      ((> rs (+ 1 (* 3 ls))) (%t-balance-r k l r))
      ((> ls (+ 1 (* 3 rs))) (%t-balance-l k l r))
      (else (%t-node k l r)))))

(define (%t-join k l r)
  (cond
    ((not l) (%t-insert k r))
    ((not r) (%t-insert k l))
    ((> (%t-size l) (+ 1 (* 3 (%t-size r))))
     (%t-balance-l (%tn-key l) (%tn-left l) (%t-join k (%tn-right l) r)))
    ((> (%t-size r) (+ 1 (* 3 (%t-size l))))
     (%t-balance-r (%tn-key r) (%t-join k l (%tn-left r)) (%tn-right r)))
    (else (%t-node k l r))))

(define (%t-min-node t)
  (if (%tn-left t) (%t-min-node (%tn-left t)) t))

(define (%t-max-node t)
  (if (%tn-right t) (%t-max-node (%tn-right t)) t))

(define (%t-delete-min t)
  (if (not (%tn-left t))
      (%tn-right t)
      (%t-balance (%tn-key t) (%t-delete-min (%tn-left t)) (%tn-right t))))

(define (%t-delete-max t)
  (if (not (%tn-right t))
      (%tn-left t)
      (%t-balance (%tn-key t) (%tn-left t) (%t-delete-max (%tn-right t)))))

(define (%t-join2 l r)
  (cond
    ((not l) r)
    ((not r) l)
    ((<= (%t-size l) (%t-size r))
     (let ((m (%tn-key (%t-min-node r))))
       (%t-join m l (%t-delete-min r))))
    (else
     (let ((m (%tn-key (%t-max-node l))))
       (%t-join m (%t-delete-max l) r)))))

(define (%t-contains? k t)
  (if (not t)
      #f
      (let ((tk (%tn-key t)))
        (cond
          ((< k tk) (%t-contains? k (%tn-left t)))
          ((> k tk) (%t-contains? k (%tn-right t)))
          (else #t)))))

(define (%t-insert k t)
  (if (not t)
      (%make-tnode k 1 #f #f)
      (let ((tk (%tn-key t)))
        (cond
          ((< k tk) (%t-balance tk (%t-insert k (%tn-left t)) (%tn-right t)))
          ((> k tk) (%t-balance tk (%tn-left t) (%t-insert k (%tn-right t))))
          (else t)))))

(define (%t-delete k t)
  (if (not t)
      #f
      (let ((tk (%tn-key t)))
        (cond
          ((< k tk) (%t-balance tk (%t-delete k (%tn-left t)) (%tn-right t)))
          ((> k tk) (%t-balance tk (%tn-left t) (%t-delete k (%tn-right t))))
          (else (%t-join2 (%tn-left t) (%tn-right t)))))))

(define (%t-split k t)
  (if (not t)
      (values #f #f #f)
      (let ((tk (%tn-key t))
            (l (%tn-left t))
            (r (%tn-right t)))
        (cond
          ((< k tk)
           (call-with-values (lambda () (%t-split k l))
             (lambda (ll found lr)
               (values ll found (%t-join tk lr r)))))
          ((> k tk)
           (call-with-values (lambda () (%t-split k r))
             (lambda (rl found rr)
               (values (%t-join tk l rl) found rr))))
          (else
           (values l #t r))))))

(define (%t-union t1 t2)
  (cond
    ((not t1) t2)
    ((not t2) t1)
    (else
     (let ((k (%tn-key t1)))
       (call-with-values (lambda () (%t-split k t2))
         (lambda (l2 _ r2)
           (%t-join k (%t-union (%tn-left t1) l2) (%t-union (%tn-right t1) r2))))))))

(define (%t-intersection t1 t2)
  (if (or (not t1) (not t2))
      #f
      (let ((k (%tn-key t1)))
        (call-with-values (lambda () (%t-split k t2))
          (lambda (l2 found r2)
            (let ((li (%t-intersection (%tn-left t1) l2))
                  (ri (%t-intersection (%tn-right t1) r2)))
              (if found
                  (%t-join k li ri)
                  (%t-join2 li ri))))))))

(define (%t-difference t1 t2)
  (cond
    ((not t1) #f)
    ((not t2) t1)
    (else
     (let ((k (%tn-key t2)))
       (call-with-values (lambda () (%t-split k t1))
         (lambda (l1 _ r1)
           (%t-join2 (%t-difference l1 (%tn-left t2))
                     (%t-difference r1 (%tn-right t2)))))))))

(define (%t-xor t1 t2)
  (cond
    ((not t1) t2)
    ((not t2) t1)
    (else
     (let ((k (%tn-key t1)))
       (call-with-values (lambda () (%t-split k t2))
         (lambda (l2 found r2)
           (let ((lx (%t-xor (%tn-left t1) l2))
                 (rx (%t-xor (%tn-right t1) r2)))
             (if found
                 (%t-join2 lx rx)
                 (%t-join k lx rx)))))))))

(define (%t-subset? t1 t2)
  (cond
    ((not t1) #t)
    ((not t2) #f)
    ((> (%t-size t1) (%t-size t2)) #f)
    (else
     (let ((k (%tn-key t1)))
       (call-with-values (lambda () (%t-split k t2))
         (lambda (l2 found r2)
           (and found
                (%t-subset? (%tn-left t1) l2)
                (%t-subset? (%tn-right t1) r2))))))))

(define (%t-disjoint? t1 t2)
  (if (or (not t1) (not t2))
      #t
      (let ((k (%tn-key t1)))
        (call-with-values (lambda () (%t-split k t2))
          (lambda (l2 found r2)
            (and (not found)
                 (%t-disjoint? (%tn-left t1) l2)
                 (%t-disjoint? (%tn-right t1) r2)))))))

(define (%t-fold proc acc t)
  (if (not t)
      acc
      (let* ((a1 (%t-fold proc acc (%tn-left t)))
             (a2 (proc (%tn-key t) a1)))
        (%t-fold proc a2 (%tn-right t)))))

(define (%t-fold-right proc acc t)
  (if (not t)
      acc
      (let* ((a1 (%t-fold-right proc acc (%tn-right t)))
             (a2 (proc (%tn-key t) a1)))
        (%t-fold-right proc a2 (%tn-left t)))))

(define (%t-for-each proc t)
  (if t
      (begin
        (%t-for-each proc (%tn-left t))
        (proc (%tn-key t))
        (%t-for-each proc (%tn-right t)))))

;; §2 Constructors

(define (iset . ints)
  (let loop ((xs ints) (t #f))
    (if (null? xs)
        (%make-iset t)
        (let ((x (car xs)))
          (%iset-check-int "iset" x)
          (loop (cdr xs) (%t-insert x t))))))

(define (iset-unfold stop? mapper successor seed)
  (let loop ((s seed) (t #f))
    (if (stop? s)
        (%make-iset t)
        (let ((x (mapper s)))
          (%iset-check-int "iset-unfold" x)
          (loop (successor s) (%t-insert x t))))))

(define (make-range-iset start end . rest)
  (%iset-check-int "make-range-iset" start)
  (%iset-check-int "make-range-iset" end)
  (let ((step (if (null? rest) 1 (car rest))))
    (%iset-check-int "make-range-iset" step)
    (if (= step 0)
        (error "make-range-iset: step cannot be zero"))
    (if (> step 0)
        (let loop ((i start) (t #f))
          (if (>= i end)
              (%make-iset t)
              (loop (+ i step) (%t-insert i t))))
        (let loop ((i start) (t #f))
          (if (<= i end)
              (%make-iset t)
              (loop (+ i step) (%t-insert i t)))))))

(define (iset-copy s)
  (%iset-check "iset-copy" s)
  (%make-iset (%iset-root s)))

(define (list->iset! s lst)
  (%iset-check "list->iset!" s)
  (let loop ((xs lst) (t (%iset-root s)))
    (if (null? xs)
        (%make-iset t)
        (let ((x (car xs)))
          (%iset-check-int "list->iset!" x)
          (loop (cdr xs) (%t-insert x t))))))

(define (list->iset lst)
  (list->iset! %iset-empty-obj lst))

;; §3 Predicates

(define (iset-contains? s x)
  (%iset-check "iset-contains?" s)
  (%iset-check-int "iset-contains?" x)
  (%t-contains? x (%iset-root s)))

(define (iset-empty? s)
  (%iset-check "iset-empty?" s)
  (not (%iset-root s)))

(define (iset-disjoint? s1 s2)
  (%iset-check "iset-disjoint?" s1)
  (%iset-check "iset-disjoint?" s2)
  (%t-disjoint? (%iset-root s1) (%iset-root s2)))

(define (%iset-chain pred s1 s2 rest)
  (%iset-check "iset comparison" s1)
  (%iset-check "iset comparison" s2)
  (let loop ((a s1) (b s2) (rs rest))
    (if (not (pred (%iset-root a) (%iset-root b)))
        #f
        (if (null? rs)
            #t
            (let ((next (car rs)))
              (%iset-check "iset comparison" next)
              (loop b next (cdr rs)))))))

(define (iset=? s1 s2 . rest)
  (%iset-chain
   (lambda (t1 t2) (and (= (%t-size t1) (%t-size t2)) (%t-subset? t1 t2)))
   s1 s2 rest))

(define (iset<=? s1 s2 . rest)
  (%iset-chain (lambda (t1 t2) (%t-subset? t1 t2)) s1 s2 rest))

(define (iset<? s1 s2 . rest)
  (%iset-chain
   (lambda (t1 t2) (and (< (%t-size t1) (%t-size t2)) (%t-subset? t1 t2)))
   s1 s2 rest))

(define (iset>=? s1 s2 . rest)
  (%iset-chain (lambda (t1 t2) (%t-subset? t2 t1)) s1 s2 rest))

(define (iset>? s1 s2 . rest)
  (%iset-chain
   (lambda (t1 t2) (and (> (%t-size t1) (%t-size t2)) (%t-subset? t2 t1)))
   s1 s2 rest))

;; §4 Accessors

(define (iset-member s x default)
  (%iset-check "iset-member" s)
  (%iset-check-int "iset-member" x)
  (if (%t-contains? x (%iset-root s)) x default))

(define (iset-min s)
  (%iset-check "iset-min" s)
  (let ((t (%iset-root s)))
    (if t (%tn-key (%t-min-node t)) #f)))

(define (iset-max s)
  (%iset-check "iset-max" s)
  (let ((t (%iset-root s)))
    (if t (%tn-key (%t-max-node t)) #f)))

(define (iset-size s)
  (%iset-check "iset-size" s)
  (%t-size (%iset-root s)))

;; §5 Updaters

(define (iset-adjoin s . ints)
  (%iset-check "iset-adjoin" s)
  (let loop ((xs ints) (t (%iset-root s)))
    (if (null? xs)
        (%make-iset t)
        (let ((x (car xs)))
          (%iset-check-int "iset-adjoin" x)
          (loop (cdr xs) (%t-insert x t))))))

(define (iset-adjoin! s . ints)
  (apply iset-adjoin (cons s ints)))

(define (iset-delete-all s lst)
  (%iset-check "iset-delete-all" s)
  (let loop ((xs lst) (t (%iset-root s)))
    (if (null? xs)
        (%make-iset t)
        (let ((x (car xs)))
          (%iset-check-int "iset-delete-all" x)
          (loop (cdr xs) (%t-delete x t))))))

(define (iset-delete-all! s lst)
  (iset-delete-all s lst))

(define (iset-delete s . ints)
  (iset-delete-all s ints))

(define (iset-delete! s . ints)
  (iset-delete-all s ints))

(define (iset-search s x failure success)
  (%iset-check "iset-search" s)
  (%iset-check-int "iset-search" x)
  (let ((t (%iset-root s)))
    (if (%t-contains? x t)
        (success
         x
         (lambda (new-x obj)
           (%iset-check-int "iset-search" new-x)
           (values (%make-iset (%t-insert new-x (%t-delete x t))) obj))
         (lambda (obj)
           (values (%make-iset (%t-delete x t)) obj)))
        (failure
         (lambda (obj)
           (values (%make-iset (%t-insert x t)) obj))
         (lambda (obj)
           (values s obj))))))

(define (iset-search! s x failure success)
  (iset-search s x failure success))

(define (iset-delete-min s)
  (%iset-check "iset-delete-min" s)
  (let ((t (%iset-root s)))
    (if (not t)
        (error "iset-delete-min: empty iset"))
    (values (%tn-key (%t-min-node t))
            (%make-iset (%t-delete-min t)))))

(define (iset-delete-min! s)
  (iset-delete-min s))

(define (iset-delete-max s)
  (%iset-check "iset-delete-max" s)
  (let ((t (%iset-root s)))
    (if (not t)
        (error "iset-delete-max: empty iset"))
    (values (%tn-key (%t-max-node t))
            (%make-iset (%t-delete-max t)))))

(define (iset-delete-max! s)
  (iset-delete-max s))

;; §6 Set Theory Operations

(define (iset-union s1 . rest)
  (%iset-check "iset-union" s1)
  (let loop ((rs rest) (t (%iset-root s1)))
    (if (null? rs)
        (%make-iset t)
        (let ((s (car rs)))
          (%iset-check "iset-union" s)
          (loop (cdr rs) (%t-union t (%iset-root s)))))))

(define (iset-union! s1 . rest)
  (apply iset-union (cons s1 rest)))

(define (iset-intersection s1 . rest)
  (%iset-check "iset-intersection" s1)
  (let loop ((rs rest) (t (%iset-root s1)))
    (if (null? rs)
        (%make-iset t)
        (let ((s (car rs)))
          (%iset-check "iset-intersection" s)
          (loop (cdr rs) (%t-intersection t (%iset-root s)))))))

(define (iset-intersection! s1 . rest)
  (apply iset-intersection (cons s1 rest)))

(define (iset-difference s1 . rest)
  (%iset-check "iset-difference" s1)
  (let loop ((rs rest) (t (%iset-root s1)))
    (if (null? rs)
        (%make-iset t)
        (let ((s (car rs)))
          (%iset-check "iset-difference" s)
          (loop (cdr rs) (%t-difference t (%iset-root s)))))))

(define (iset-difference! s1 . rest)
  (apply iset-difference (cons s1 rest)))

(define (iset-xor s1 s2)
  (%iset-check "iset-xor" s1)
  (%iset-check "iset-xor" s2)
  (%make-iset (%t-xor (%iset-root s1) (%iset-root s2))))

(define (iset-xor! s1 s2)
  (iset-xor s1 s2))

;; §7 Intervals & Subranges

(define (iset-open-interval s low high)
  (%iset-check "iset-open-interval" s)
  (call-with-values (lambda () (%t-split low (%iset-root s)))
    (lambda (_1 _2 r1)
      (call-with-values (lambda () (%t-split high r1))
        (lambda (mid _3 _4)
          (%make-iset mid))))))

(define (iset-closed-interval s low high)
  (%iset-check "iset-closed-interval" s)
  (call-with-values (lambda () (%t-split low (%iset-root s)))
    (lambda (_1 found-lo r1)
      (let ((t1 (if found-lo (%t-insert low r1) r1)))
        (call-with-values (lambda () (%t-split high t1))
          (lambda (mid found-hi _2)
            (%make-iset (if found-hi (%t-insert high mid) mid))))))))

(define (iset-open-closed-interval s low high)
  (%iset-check "iset-open-closed-interval" s)
  (call-with-values (lambda () (%t-split low (%iset-root s)))
    (lambda (_1 _2 r1)
      (call-with-values (lambda () (%t-split high r1))
        (lambda (mid found-hi _3)
          (%make-iset (if found-hi (%t-insert high mid) mid)))))))

(define (iset-closed-open-interval s low high)
  (%iset-check "iset-closed-open-interval" s)
  (call-with-values (lambda () (%t-split low (%iset-root s)))
    (lambda (_1 found-lo r1)
      (let ((t1 (if found-lo (%t-insert low r1) r1)))
        (call-with-values (lambda () (%t-split high t1))
          (lambda (mid _2 _3)
            (%make-iset mid)))))))

(define (isubset= s k)
  (%iset-check "isubset=" s)
  (if (%t-contains? k (%iset-root s))
      (%make-iset (%make-tnode k 1 #f #f))
      %iset-empty-obj))

(define (isubset< s k)
  (%iset-check "isubset<" s)
  (call-with-values (lambda () (%t-split k (%iset-root s)))
    (lambda (l _1 _2) (%make-iset l))))

(define (isubset<= s k)
  (%iset-check "isubset<=" s)
  (call-with-values (lambda () (%t-split k (%iset-root s)))
    (lambda (l found _1)
      (%make-iset (if found (%t-insert k l) l)))))

(define (isubset> s k)
  (%iset-check "isubset>" s)
  (call-with-values (lambda () (%t-split k (%iset-root s)))
    (lambda (_1 _2 r) (%make-iset r))))

(define (isubset>= s k)
  (%iset-check "isubset>=" s)
  (call-with-values (lambda () (%t-split k (%iset-root s)))
    (lambda (_1 found r)
      (%make-iset (if found (%t-insert k r) r)))))

;; §8 Iteration, Mapping & Filtering

(define (iset-fold proc nil s)
  (%iset-check "iset-fold" s)
  (%t-fold proc nil (%iset-root s)))

(define (iset-fold-right proc nil s)
  (%iset-check "iset-fold-right" s)
  (%t-fold-right proc nil (%iset-root s)))

(define (iset-for-each proc s)
  (%iset-check "iset-for-each" s)
  (%t-for-each proc (%iset-root s)))

(define (iset-find pred s failure)
  (%iset-check "iset-find" s)
  (let search ((t (%iset-root s)))
    (if (not t)
        (failure)
        (let ((res-l (call-with-values
                         (lambda () (if (%tn-left t)
                                        (values #t (%tn-left t))
                                        (values #f #f)))
                       (lambda (has? lt)
                         (if has? (%t-find-step pred lt) #f)))))
          (if (pair? res-l)
              (car res-l)
              (let ((k (%tn-key t)))
                (if (pred k)
                    k
                    (let ((res-r (if (%tn-right t)
                                     (%t-find-step pred (%tn-right t))
                                     #f)))
                      (if (pair? res-r)
                          (car res-r)
                          (failure))))))))))

(define (%t-find-step pred t)
  (if (not t)
      #f
      (let ((rl (%t-find-step pred (%tn-left t))))
        (if (pair? rl)
            rl
            (let ((k (%tn-key t)))
              (if (pred k)
                  (cons k '())
                  (%t-find-step pred (%tn-right t))))))))

(define (iset-count pred s)
  (%iset-check "iset-count" s)
  (%t-fold (lambda (x acc) (if (pred x) (+ acc 1) acc)) 0 (%iset-root s)))

(define (iset-any? pred s)
  (%iset-check "iset-any?" s)
  (let ((res (%t-find-step pred (%iset-root s))))
    (pair? res)))

(define (iset-every? pred s)
  (%iset-check "iset-every?" s)
  (let ((res (%t-find-step (lambda (x) (not (pred x))) (%iset-root s))))
    (not (pair? res))))

(define (iset-map proc s)
  (%iset-check "iset-map" s)
  (%make-iset
   (%t-fold (lambda (x t)
              (let ((y (proc x)))
                (%iset-check-int "iset-map" y)
                (%t-insert y t)))
            #f
            (%iset-root s))))

(define (iset-filter pred s)
  (%iset-check "iset-filter" s)
  (%make-iset
   (%t-fold (lambda (x t) (if (pred x) (%t-insert x t) t))
            #f
            (%iset-root s))))

(define (iset-filter! pred s)
  (iset-filter pred s))

(define (iset-remove pred s)
  (%iset-check "iset-remove" s)
  (%make-iset
   (%t-fold (lambda (x t) (if (pred x) t (%t-insert x t)))
            #f
            (%iset-root s))))

(define (iset-remove! pred s)
  (iset-remove pred s))

(define (iset-partition pred s)
  (%iset-check "iset-partition" s)
  (let ((yes-cell (cons #f '()))
        (no-cell (cons #f '())))
    (%t-for-each
     (lambda (x)
       (if (pred x)
           (set-car! yes-cell (%t-insert x (car yes-cell)))
           (set-car! no-cell (%t-insert x (car no-cell)))))
     (%iset-root s))
    (values (%make-iset (car yes-cell))
            (%make-iset (car no-cell)))))

(define (iset-partition! pred s)
  (iset-partition pred s))

;; §9 Cursors & Conversions

(define (%ic-push-left t stack)
  (if (not t)
      stack
      (%ic-push-left (%tn-left t) (cons t stack))))

(define (iset-cursor s)
  (%iset-check "iset-cursor" s)
  (%make-iset-cursor (%ic-push-left (%iset-root s) '())))

(define (end-of-iset? c)
  (null? (%ic-stack c)))

(define (iset-ref s c)
  (%iset-check "iset-ref" s)
  (let ((st (%ic-stack c)))
    (if (null? st)
        (error "iset-ref: cursor at end of iset"))
    (%tn-key (car st))))

(define (iset-cursor-next s c)
  (%iset-check "iset-cursor-next" s)
  (let ((st (%ic-stack c)))
    (if (null? st)
        (error "iset-cursor-next: cursor at end of iset"))
    (let ((node (car st)))
      (%make-iset-cursor (%ic-push-left (%tn-right node) (cdr st))))))

(define (iset->list s)
  (%iset-check "iset->list" s)
  (%t-fold-right (lambda (x acc) (cons x acc)) '() (%iset-root s)))

(define (iset->generator s)
  (%iset-check "iset->generator" s)
  (let ((cur-cell (cons (iset-cursor s) '())))
    (lambda ()
      (let ((c (car cur-cell)))
        (if (end-of-iset? c)
            (eof-object)
            (let ((val (iset-ref s c)))
              (set-car! cur-cell (iset-cursor-next s c))
              val))))))
