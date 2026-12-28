;;; =======================================================================
;;; Proteus Compiler: Built-in C99 Security SAST Rule Pack (9 Rules)
;;; Conforms to DSN-33-42 (§10.2, §10.4) & Issue #1317
;;; =======================================================================
;;; Provides:
;;;   - Lightweight O(N) intraprocedural fact analyzer (CWE-400 bounded)
;;;     tracking nullable / freed / uninit / tainted / nonzero / alloc-checked
;;;   - 9 declarative rules built on src/core/sast_rule_engine.scm (#1316):
;;;       1. SAST-CWE-120-MEMCPY    (array overflow / sizeof(ptr) misuse)
;;;       2. SAST-CWE-476-NULL-DEREF (unchecked malloc/calloc/realloc/fopen)
;;;       3. SAST-CWE-415-416-UAF   (use-after-free & double-free)
;;;       4. SAST-CWE-401-REALLOC   (p = realloc(p, n) leak on failure)
;;;       5. SAST-CWE-369-DIVZERO   (const 0 / unchecked tainted divisor)
;;;       6. SAST-CWE-457-UNINIT    (uninitialized local scalar/ptr read)
;;;       7. SAST-CWE-190-ALLOC-MUL (unchecked malloc/realloc(a * b))
;;;       8. SAST-CWE-78-CMD-INJ    (non-literal system/popen/exec*)
;;;       9. SAST-CWE-22-PATH-TRAV  (tainted fopen/open/freopen/openat path)
;;;
;;; Self-hosting constraints:
;;;   - Zero local/global set! (boxed cells only)
;;;   - Binary + and * only; 1- or 2-arg - only
;;;   - No dotted variadics, no first-class car/cdr, zero eval/load
;;;   - Zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Feature Controls & Budget Constants
;;; -----------------------------------------------------------------------

(define *sast-c99-builtin-pack-enabled* (cons #t '()))
(define *sast-c99-rules-registered* (cons #f '()))
(define *sast-c99-analysis-step-cap* 20000)
(define *sast-c99-analysis-depth-cap* 64)

(define (sast-enable-c99-builtin-rules!)
  (set-car! *sast-c99-builtin-pack-enabled* #t))

(define (sast-disable-c99-builtin-rules!)
  (set-car! *sast-c99-builtin-pack-enabled* #f))

(define (sast-c99-builtin-rules-enabled?)
  (car *sast-c99-builtin-pack-enabled*))

;;; -----------------------------------------------------------------------
;;; 2. Immutable 7-Slot Intraprocedural Fact State Helpers
;;;    State vector: #(nullable freed uninit tainted nonzero alloc-checked bounds)
;;; -----------------------------------------------------------------------

(define (%sc99-make-state null-l free-l uninit-l taint-l nz-l achk-l bounds-l)
  (vector null-l free-l uninit-l taint-l nz-l achk-l bounds-l))

(define (%sc99-empty-state)
  (%sc99-make-state '() '() '() '() '() '() '()))

(define (%sc99-set-add lst sym)
  (cond
    ((not (symbol? sym)) lst)
    ((memq sym lst) lst)
    (else (cons sym lst))))

(define (%sc99-set-rem lst sym)
  (if (not (symbol? sym))
      lst
      (let loop ((xs lst) (acc '()))
        (cond
          ((null? xs) (reverse acc))
          ((eq? (car xs) sym) (loop (cdr xs) acc))
          (else (loop (cdr xs) (cons (car xs) acc)))))))

(define (%sc99-set-union a b)
  (let loop ((xs b) (acc a))
    (if (null? xs)
        acc
        (loop (cdr xs) (%sc99-set-add acc (car xs))))))

(define (%sc99-set-inter a b)
  (let loop ((xs a) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((memq (car xs) b) (loop (cdr xs) (cons (car xs) acc)))
      (else (loop (cdr xs) acc)))))

(define (%sc99-st-null st)   (vector-ref st 0))
(define (%sc99-st-free st)   (vector-ref st 1))
(define (%sc99-st-uninit st) (vector-ref st 2))
(define (%sc99-st-taint st)  (vector-ref st 3))
(define (%sc99-st-nz st)     (vector-ref st 4))
(define (%sc99-st-achk st)   (vector-ref st 5))
(define (%sc99-st-bounds st) (vector-ref st 6))

(define (%sc99-st-with-null st v)   (%sc99-make-state v (%sc99-st-free st) (%sc99-st-uninit st) (%sc99-st-taint st) (%sc99-st-nz st) (%sc99-st-achk st) (%sc99-st-bounds st)))
(define (%sc99-st-with-free st v)   (%sc99-make-state (%sc99-st-null st) v (%sc99-st-uninit st) (%sc99-st-taint st) (%sc99-st-nz st) (%sc99-st-achk st) (%sc99-st-bounds st)))
(define (%sc99-st-with-uninit st v) (%sc99-make-state (%sc99-st-null st) (%sc99-st-free st) v (%sc99-st-taint st) (%sc99-st-nz st) (%sc99-st-achk st) (%sc99-st-bounds st)))
(define (%sc99-st-with-taint st v)  (%sc99-make-state (%sc99-st-null st) (%sc99-st-free st) (%sc99-st-uninit st) v (%sc99-st-nz st) (%sc99-st-achk st) (%sc99-st-bounds st)))
(define (%sc99-st-with-nz st v)     (%sc99-make-state (%sc99-st-null st) (%sc99-st-free st) (%sc99-st-uninit st) (%sc99-st-taint st) v (%sc99-st-achk st) (%sc99-st-bounds st)))
(define (%sc99-st-with-achk st v)   (%sc99-make-state (%sc99-st-null st) (%sc99-st-free st) (%sc99-st-uninit st) (%sc99-st-taint st) (%sc99-st-nz st) v (%sc99-st-bounds st)))
(define (%sc99-st-with-bounds st v) (%sc99-make-state (%sc99-st-null st) (%sc99-st-free st) (%sc99-st-uninit st) (%sc99-st-taint st) (%sc99-st-nz st) (%sc99-st-achk st) v))

;; Interval map helpers: alist of (var-sym . (lo . hi)), lo/hi is integer or #f
(define (%sc99-iv-contradiction? iv)
  (and (pair? iv) (integer? (car iv)) (integer? (cdr iv)) (> (car iv) (cdr iv))))

(define (%sc99-iv-get bounds var)
  (let ((hit (assq var bounds)))
    (if hit (cdr hit) #f)))

(define (%sc99-iv-rem bounds var)
  (if (not (symbol? var))
      bounds
      (let loop ((xs bounds) (acc '()))
        (cond
          ((null? xs) (reverse acc))
          ((eq? (caar xs) var) (loop (cdr xs) acc))
          (else (loop (cdr xs) (cons (car xs) acc)))))))

(define (%sc99-iv-rem-list bounds vars)
  (let loop ((vs vars) (cur bounds))
    (if (null? vs)
        cur
        (loop (cdr vs) (%sc99-iv-rem cur (car vs))))))

(define (%sc99-iv-set bounds var iv)
  (cond
    ((not (symbol? var)) bounds)
    ((or (not iv) (and (not (car iv)) (not (cdr iv))))
     (%sc99-iv-rem bounds var))
    (else
     (cons (cons var iv) (%sc99-iv-rem bounds var)))))

(define (%sc99-iv-tighten-lo bounds var new-lo)
  (if (or (not (symbol? var)) (not (integer? new-lo)))
      bounds
      (let* ((cur (%sc99-iv-get bounds var))
             (lo (if cur (car cur) #f))
             (hi (if cur (cdr cur) #f))
             (nlo (if (and (integer? lo) (> lo new-lo)) lo new-lo)))
        (%sc99-iv-set bounds var (cons nlo hi)))))

(define (%sc99-iv-tighten-hi bounds var new-hi)
  (if (or (not (symbol? var)) (not (integer? new-hi)))
      bounds
      (let* ((cur (%sc99-iv-get bounds var))
             (lo (if cur (car cur) #f))
             (hi (if cur (cdr cur) #f))
             (nhi (if (and (integer? hi) (< hi new-hi)) hi new-hi)))
        (%sc99-iv-set bounds var (cons lo nhi)))))

(define (%sc99-iv-join a b)
  (let ((keys (let kloop ((xs a) (acc '()))
                (if (null? xs)
                    (let kloop2 ((ys b) (acc2 acc))
                      (if (null? ys)
                          acc2
                          (kloop2 (cdr ys) (%sc99-set-add acc2 (caar ys)))))
                    (kloop (cdr xs) (%sc99-set-add acc (caar xs)))))))
    (let jloop ((ks keys) (acc '()))
      (if (null? ks)
          acc
          (let* ((k (car ks))
                 (iva (%sc99-iv-get a k))
                 (ivb (%sc99-iv-get b k))
                 (ca (%sc99-iv-contradiction? iva))
                 (cb (%sc99-iv-contradiction? ivb)))
            (cond
              ((and ca (not cb))
               (if ivb (jloop (cdr ks) (cons (cons k ivb) acc)) (jloop (cdr ks) acc)))
              ((and cb (not ca))
               (if iva (jloop (cdr ks) (cons (cons k iva) acc)) (jloop (cdr ks) acc)))
              ((and iva ivb)
               (let ((lo (if (and (integer? (car iva)) (integer? (car ivb)))
                             (if (< (car iva) (car ivb)) (car iva) (car ivb))
                             #f))
                     (hi (if (and (integer? (cdr iva)) (integer? (cdr ivb)))
                             (if (> (cdr iva) (cdr ivb)) (cdr iva) (cdr ivb))
                             #f)))
                 (if (or lo hi)
                     (jloop (cdr ks) (cons (cons k (cons lo hi)) acc))
                     (jloop (cdr ks) acc))))
              (else (jloop (cdr ks) acc))))))))

(define (%sc99-eval-interval node bounds depth)
  (if (or (> depth 8) (not (pair? node)))
      (let ((ci (%sc99-const-int node)))
        (if (integer? ci) (cons ci ci) #f))
      (let ((u (%sc99-unwrap-casts node)))
        (cond
          ((integer? u) (cons u u))
          ((not (pair? u)) #f)
          ((and (eq? (car u) 'c-const-val) (pair? (cdr u)) (integer? (cadr u)))
           (cons (cadr u) (cadr u)))
          ((and (eq? (car u) 'c-int) (pair? (cdr u)) (integer? (cadr u)))
           (cons (cadr u) (cadr u)))
          ((and (eq? (car u) 'c-var-ref) (pair? (cdr u)) (symbol? (cadr u)))
           (%sc99-iv-get bounds (cadr u)))
          ((and (eq? (car u) 'c-unop) (>= (length u) 3) (memq (cadr u) '(- neg)))
           (let ((iv (%sc99-eval-interval (caddr u) bounds (+ depth 1))))
             (if iv
                 (let ((lo (if (integer? (cdr iv)) (- 0 (cdr iv)) #f))
                       (hi (if (integer? (car iv)) (- 0 (car iv)) #f)))
                   (if (or lo hi) (cons lo hi) #f))
                 #f)))
          ((and (eq? (car u) 'c-binop) (>= (length u) 4))
           (let ((op (cadr u))
                 (a (%sc99-eval-interval (caddr u) bounds (+ depth 1)))
                 (b (%sc99-eval-interval (cadddr u) bounds (+ depth 1))))
             (if (and a b)
                 (cond
                   ((eq? op '+)
                    (let ((lo (if (and (integer? (car a)) (integer? (car b))) (+ (car a) (car b)) #f))
                          (hi (if (and (integer? (cdr a)) (integer? (cdr b))) (+ (cdr a) (cdr b)) #f)))
                      (if (or lo hi) (cons lo hi) #f)))
                   ((eq? op '-)
                    (let ((lo (if (and (integer? (car a)) (integer? (cdr b))) (- (car a) (cdr b)) #f))
                          (hi (if (and (integer? (cdr a)) (integer? (car b))) (- (cdr a) (car b)) #f)))
                      (if (or lo hi) (cons lo hi) #f)))
                   ((eq? op '*)
                    (if (and (integer? (car a)) (>= (car a) 0) (integer? (car b)) (>= (car b) 0))
                        (let ((lo (* (car a) (car b)))
                              (hi (if (and (integer? (cdr a)) (integer? (cdr b))) (* (cdr a) (cdr b)) #f)))
                          (cons lo hi))
                        #f))
                   (else #f))
                 #f)))
          (else #f)))))

(define (%sc99-expr-exact-const node bounds)
  (let ((ci (%sc99-const-int node)))
    (if (integer? ci)
        ci
        (let ((v (%sc99-var-sym node)))
          (if v
              (let ((iv (%sc99-iv-get bounds v)))
                (if (and iv (integer? (car iv)) (integer? (cdr iv)) (= (car iv) (cdr iv)))
                    (car iv)
                    #f))
              #f)))))

(define (%sc99-collect-mutated-vars node acc depth steps-box)
  (cond
    ((or (not (pair? node)) (> depth *sast-c99-analysis-depth-cap*) (not (%sc99-tick! steps-box)))
     acc)
    (else
     (let ((tag (car node)))
       (cond
         ((and (eq? tag 'c-assign) (>= (length node) 4))
          (let* ((v (%sc99-var-sym (caddr node)))
                 (a1 (if v (%sc99-set-add acc v) acc))
                 (a2 (%sc99-collect-mutated-vars (caddr node) a1 (+ depth 1) steps-box)))
            (%sc99-collect-mutated-vars (cadddr node) a2 (+ depth 1) steps-box)))
         ((and (eq? tag 'c-unop) (>= (length node) 3))
          (let* ((op (cadr node))
                 (sub (caddr node))
                 (v (if (memq op '(addr pre++ post++ pre-- post--))
                        (%sc99-var-sym sub)
                        #f))
                 (a1 (if v (%sc99-set-add acc v) acc)))
            (%sc99-collect-mutated-vars sub a1 (+ depth 1) steps-box)))
         (else
          (let loop ((xs (cdr node)) (cur acc))
            (if (pair? xs)
                (loop (cdr xs) (%sc99-collect-mutated-vars (car xs) cur (+ depth 1) steps-box))
                cur))))))))

(define (%sc99-merge-states a b)
  (%sc99-make-state
   (%sc99-set-union (%sc99-st-null a)   (%sc99-st-null b))
   (%sc99-set-inter (%sc99-st-free a)   (%sc99-st-free b))
   (%sc99-set-inter (%sc99-st-uninit a) (%sc99-st-uninit b))
   (%sc99-set-union (%sc99-st-taint a)  (%sc99-st-taint b))
   (%sc99-set-inter (%sc99-st-nz a)     (%sc99-st-nz b))
   (%sc99-set-inter (%sc99-st-achk a)   (%sc99-st-achk b))
   (%sc99-iv-join   (%sc99-st-bounds a) (%sc99-st-bounds b))))

;;; -----------------------------------------------------------------------
;;; 3. AST Inspection Helpers & Sparse Node-Facts Table
;;; -----------------------------------------------------------------------

(define (%sc99-unwrap node)
  (cond
    ((not (pair? node)) node)
    ((and (memq (car node) '(c-typed c-span c-loc-stmt))
          (pair? (cdr node))
          (pair? (cddr node)))
     (%sc99-unwrap (caddr node)))
    (else node)))

(define (%sc99-unwrap-casts node)
  (cond
    ((not (pair? node)) node)
    ((and (memq (car node) '(c-typed c-span c-loc-stmt c-implicit-cast c-cast))
          (pair? (cdr node))
          (pair? (cddr node)))
     (%sc99-unwrap-casts (caddr node)))
    (else node)))

(define (%sc99-var-sym node)
  (let ((u (%sc99-unwrap-casts node)))
    (if (and (pair? u) (eq? (car u) 'c-var-ref) (pair? (cdr u)) (symbol? (cadr u)))
        (cadr u)
        #f)))

(define (%sc99-callee-sym node)
  (let ((u (%sc99-unwrap-casts node)))
    (if (and (pair? u) (memq (car u) '(c-fn-ref c-var-ref)) (pair? (cdr u)) (symbol? (cadr u)))
        (cadr u)
        #f)))

(define (%sc99-call-args node)
  (let ((raw-args (if (pair? (cddr node))
                      (if (and (= (length node) 3)
                               (list? (caddr node))
                               (or (null? (caddr node)) (pair? (car (caddr node)))))
                          (caddr node)
                          (cddr node))
                      '())))
    (let strip ((xs raw-args) (acc '()))
      (cond
        ((null? xs) (reverse acc))
        ((and (null? (cdr xs)) (source-span? (car xs))) (reverse acc))
        (else (strip (cdr xs) (cons (car xs) acc)))))))

(define (%sc99-const-int node)
  (let ((u (%sc99-unwrap-casts node)))
    (cond
      ((integer? u) u)
      ((and (pair? u) (eq? (car u) 'c-const-val) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-int) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-unop) (pair? (cdr u)) (memq (cadr u) '(- neg)) (pair? (cddr u)))
       (let ((inner (%sc99-const-int (caddr u))))
         (if (integer? inner) (- 0 inner) #f)))
      (else #f))))

(define (%sc99-expr-mentions-tainted? node taint-set depth)
  (cond
    ((or (null? taint-set) (> depth 16)) #f)
    ((not (pair? node)) #f)
    ((and (eq? (car node) 'c-var-ref) (pair? (cdr node)) (symbol? (cadr node)))
     (if (memq (cadr node) taint-set) #t #f))
    ((eq? (car node) 'c-call)
     (let* ((callee (%sc99-callee-sym (cadr node)))
            (args (%sc99-call-args node)))
       (cond
         ((and callee (%sc99-sanitizer-fn? callee)) #f)
         ((and callee (memq callee '(getenv fgets gets))) #t)
         (else
          (let aloop ((xs args))
            (if (null? xs)
                #f
                (if (%sc99-expr-mentions-tainted? (car xs) taint-set (+ depth 1))
                    #t
                    (aloop (cdr xs)))))))))
    (else
     (or (%sc99-expr-mentions-tainted? (car node) taint-set (+ depth 1))
         (%sc99-expr-mentions-tainted? (cdr node) taint-set (+ depth 1))))))

(define (%sc99-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) #t)
      ((< hlen nlen) #f)
      (else
       (let outer ((i 0))
         (if (> (+ i nlen) hlen)
             #f
             (let inner ((j 0))
               (if (= j nlen)
                   #t
                   (if (char=? (string-ref hay (+ i j)) (string-ref needle j))
                       (inner (+ j 1))
                       (outer (+ i 1)))))))))))

(define (%sc99-sanitizer-fn? sym)
  (if (not (symbol? sym))
      #f
      (let ((s (symbol->string sym)))
        (or (%sc99-str-contains? s "sanitize")
            (%sc99-str-contains? s "validate")
            (%sc99-str-contains? s "safe_path")
            (%sc99-str-contains? s "basename")))))

(define (%sc99-alloc-or-open-fn? sym)
  (memq sym '(malloc calloc realloc fopen strdup strndup freopen)))

(define (%sc99-scalar-or-ptr-type? ty)
  (let ((t (if (and (pair? ty) (eq? (car ty) 'atomic) (pair? (cdr ty)))
               (cadr ty)
               ty)))
    (or (memq t '(bool i8 u8 i16 u16 i32 u32 i64 u64 f32 f64))
        (and (pair? t) (memq (car t) '(ptr enum enum-ref))))))

(define (%sc99-record-node-fact! table-box node st)
  (if (and (pair? node) (symbol? (car node)))
      (let* ((nl (%sc99-st-null st))
             (fr (%sc99-st-free st))
             (un (%sc99-st-uninit st))
             (tn (%sc99-st-taint st))
             (nz (%sc99-st-nz st))
             (ac (%sc99-st-achk st))
             (bn (%sc99-st-bounds st)))
        (if (or (pair? nl) (pair? fr) (pair? un) (pair? tn) (pair? nz) (pair? ac) (pair? bn))
            (let* ((facts (let* ((f0 '())
                                 (f1 (if (pair? nl) (cons (cons ':nullable nl) f0) f0))
                                 (f2 (if (pair? fr) (cons (cons ':freed fr) f1) f1))
                                 (f3 (if (pair? un) (cons (cons ':uninit un) f2) f2))
                                 (f4 (if (pair? nz) (cons (cons ':nonzero nz) f3) f3))
                                 (f5 (if (pair? ac) (cons (cons ':alloc-checked ac) f4) f4))
                                 (f6 (if (pair? bn) (cons (cons ':bounds bn) f5) f5)))
                            f6))
                   (entry (cons facts tn))
                   (tag (car node))
                   (bucket (assq tag (car table-box))))
              (if bucket
                  (set-cdr! bucket (cons (cons node entry) (cdr bucket)))
                  (set-car! table-box (cons (list tag (cons node entry)) (car table-box)))))))))

(define (sast-c99-node-facts-lookup fn-facts node)
  (if (or (not (pair? fn-facts)) (not (pair? node)) (not (symbol? (car node))))
      #f
      (let ((bucket (assq (car node) fn-facts)))
        (if bucket
            (let ((hit (assq node (cdr bucket))))
              (if hit (cdr hit) #f))
            #f))))

;;; -----------------------------------------------------------------------
;;; 4. Branch Condition Refinement & Exit Detection
;;; -----------------------------------------------------------------------

(define (%sc99-refine-var-nonnull st v)
  (let ((s1 (%sc99-st-with-null st (%sc99-set-rem (%sc99-st-null st) v))))
    (%sc99-st-with-nz s1 (%sc99-set-add (%sc99-st-nz s1) v))))

(define (%sc99-refine-var-nonzero st v)
  (%sc99-st-with-nz st (%sc99-set-add (%sc99-st-nz st) v)))

(define (%sc99-refine-var-achk st v)
  (%sc99-st-with-achk st (%sc99-set-add (%sc99-st-achk st) v)))

(define (%sc99-refine-var-sanitized st v)
  (%sc99-st-with-taint st (%sc99-set-rem (%sc99-st-taint st) v)))

(define (%sc99-refine-from-call-cond st call-node truthy?)
  (let* ((callee (%sc99-callee-sym (cadr call-node)))
         (args (%sc99-call-args call-node)))
    (cond
      ((and (not truthy?)
            (memq callee '(strstr strchr))
            (>= (length args) 1))
       (let ((pv (%sc99-var-sym (car args))))
         (if pv (%sc99-refine-var-sanitized st pv) st)))
      ((and truthy?
            callee
            (%sc99-sanitizer-fn? callee)
            (>= (length args) 1))
       (let ((pv (%sc99-var-sym (car args))))
         (if pv (%sc99-refine-var-sanitized st pv) st)))
      (else st))))

(define (%sc99-refine-state-by-cond st cnd truthy? depth)
  (if (or (> depth 12) (not (pair? cnd)))
      st
      (let ((u (%sc99-unwrap-casts cnd)))
        (if (not (pair? u))
            st
            (let ((tag (car u)))
              (cond
                ((eq? tag 'c-var-ref)
                 (let ((v (cadr u)))
                   (if truthy? (%sc99-refine-var-nonnull st v) st)))
                ((and (eq? tag 'c-unop) (pair? (cdr u)) (eq? (cadr u) 'lnot) (pair? (cddr u)))
                 (%sc99-refine-state-by-cond st (caddr u) (not truthy?) (+ depth 1)))
                ((and (eq? tag 'c-call) (pair? (cdr u)))
                 (%sc99-refine-from-call-cond st u truthy?))
                ((and (eq? tag 'c-binop) (>= (length u) 4))
                 (let ((op (cadr u))
                       (lhs (caddr u))
                       (rhs (cadddr u)))
                   (cond
                     ((and (eq? op 'land) truthy?)
                      (let ((s1 (%sc99-refine-state-by-cond st lhs #t (+ depth 1))))
                        (%sc99-refine-state-by-cond s1 rhs #t (+ depth 1))))
                     ((and (eq? op 'lor) (not truthy?))
                      (let ((s1 (%sc99-refine-state-by-cond st lhs #f (+ depth 1))))
                        (%sc99-refine-state-by-cond s1 rhs #f (+ depth 1))))
                     ((eq? op '!=)
                      (let ((lv (%sc99-var-sym lhs))
                            (rv (%sc99-var-sym rhs))
                            (lc (%sc99-const-int lhs))
                            (rc (%sc99-const-int rhs))
                            (lu (%sc99-unwrap-casts lhs))
                            (ru (%sc99-unwrap-casts rhs)))
                        (cond
                          ((and lv (integer? rc) (= rc 0))
                           (if truthy? (%sc99-refine-var-nonnull st lv) st))
                          ((and rv (integer? lc) (= lc 0))
                           (if truthy? (%sc99-refine-var-nonnull st rv) st))
                          ((and (not truthy?) (pair? lu) (eq? (car lu) 'c-call) (integer? rc) (= rc 0))
                           (%sc99-refine-from-call-cond st lu #f))
                          ((and (not truthy?) (pair? ru) (eq? (car ru) 'c-call) (integer? lc) (= lc 0))
                           (%sc99-refine-from-call-cond st ru #f))
                          (else st))))
                     ((eq? op '==)
                      (let ((lv (%sc99-var-sym lhs))
                            (rv (%sc99-var-sym rhs))
                            (lc (%sc99-expr-exact-const lhs (%sc99-st-bounds st)))
                            (rc (%sc99-expr-exact-const rhs (%sc99-st-bounds st)))
                            (lu (%sc99-unwrap-casts lhs))
                            (ru (%sc99-unwrap-casts rhs)))
                        (cond
                          ((and lv (integer? rc))
                           (let ((s1 (if (and (= rc 0) (not truthy?)) (%sc99-refine-var-nonnull st lv) st)))
                             (if truthy?
                                 (%sc99-st-with-bounds s1 (%sc99-iv-set (%sc99-st-bounds s1) lv (cons rc rc)))
                                 s1)))
                          ((and rv (integer? lc))
                           (let ((s1 (if (and (= lc 0) (not truthy?)) (%sc99-refine-var-nonnull st rv) st)))
                             (if truthy?
                                 (%sc99-st-with-bounds s1 (%sc99-iv-set (%sc99-st-bounds s1) rv (cons lc lc)))
                                 s1)))
                          ((and truthy? (pair? lu) (eq? (car lu) 'c-call) (integer? rc) (= rc 0))
                           (%sc99-refine-from-call-cond st lu #f))
                          ((and truthy? (pair? ru) (eq? (car ru) 'c-call) (integer? lc) (= lc 0))
                           (%sc99-refine-from-call-cond st ru #f))
                          (else st))))
                     ((memq op '(> >=))
                      (let* ((lv (%sc99-var-sym lhs))
                             (rv (%sc99-var-sym rhs))
                             (lc (%sc99-expr-exact-const lhs (%sc99-st-bounds st)))
                             (rc (%sc99-expr-exact-const rhs (%sc99-st-bounds st)))
                             (s1 (cond
                                   ((and truthy? lv (integer? rc) (= rc 0) (eq? op '>))
                                    (%sc99-refine-var-nonzero st lv))
                                   ((and truthy? rv (integer? lc) (= lc 0) (eq? op '>))
                                    (%sc99-refine-var-nonzero st rv))
                                   ((and (not truthy?) lv)
                                    (%sc99-refine-var-achk st lv))
                                   ((and truthy? rv)
                                    (%sc99-refine-var-achk st rv))
                                   (else st)))
                             (bn (%sc99-st-bounds s1))
                             (bn2 (cond
                                    ((and lv (integer? rc))
                                     (cond
                                       ((and truthy? (eq? op '>)) (%sc99-iv-tighten-lo bn lv (+ rc 1)))
                                       ((and truthy? (eq? op '>=)) (%sc99-iv-tighten-lo bn lv rc))
                                       ((and (not truthy?) (eq? op '>)) (%sc99-iv-tighten-hi bn lv rc))
                                       ((and (not truthy?) (eq? op '>=)) (%sc99-iv-tighten-hi bn lv (- rc 1)))
                                       (else bn)))
                                    ((and rv (integer? lc))
                                     (cond
                                       ((and truthy? (eq? op '>)) (%sc99-iv-tighten-hi bn rv (- lc 1)))
                                       ((and truthy? (eq? op '>=)) (%sc99-iv-tighten-hi bn rv lc))
                                       ((and (not truthy?) (eq? op '>)) (%sc99-iv-tighten-lo bn rv lc))
                                       ((and (not truthy?) (eq? op '>=)) (%sc99-iv-tighten-lo bn rv (+ lc 1)))
                                       (else bn)))
                                    (else bn))))
                        (%sc99-st-with-bounds s1 bn2)))
                     ((memq op '(< <=))
                      (let* ((lv (%sc99-var-sym lhs))
                             (rv (%sc99-var-sym rhs))
                             (lc (%sc99-expr-exact-const lhs (%sc99-st-bounds st)))
                             (rc (%sc99-expr-exact-const rhs (%sc99-st-bounds st)))
                             (s1 (cond
                                   ((and truthy? lv (integer? rc) (= rc 0) (eq? op '<))
                                    (%sc99-refine-var-nonzero st lv))
                                   ((and truthy? rv (integer? lc) (= lc 0) (eq? op '<))
                                    (%sc99-refine-var-nonzero st rv))
                                   ((and truthy? lv)
                                    (%sc99-refine-var-achk st lv))
                                   ((and (not truthy?) rv)
                                    (%sc99-refine-var-achk st rv))
                                   (else st)))
                             (bn (%sc99-st-bounds s1))
                             (bn2 (cond
                                    ((and lv (integer? rc))
                                     (cond
                                       ((and truthy? (eq? op '<)) (%sc99-iv-tighten-hi bn lv (- rc 1)))
                                       ((and truthy? (eq? op '<=)) (%sc99-iv-tighten-hi bn lv rc))
                                       ((and (not truthy?) (eq? op '<)) (%sc99-iv-tighten-lo bn lv rc))
                                       ((and (not truthy?) (eq? op '<=)) (%sc99-iv-tighten-lo bn lv (+ rc 1)))
                                       (else bn)))
                                    ((and rv (integer? lc))
                                     (cond
                                       ((and truthy? (eq? op '<)) (%sc99-iv-tighten-lo bn rv (+ lc 1)))
                                       ((and truthy? (eq? op '<=)) (%sc99-iv-tighten-lo bn rv lc))
                                       ((and (not truthy?) (eq? op '<)) (%sc99-iv-tighten-hi bn rv lc))
                                       ((and (not truthy?) (eq? op '<=)) (%sc99-iv-tighten-hi bn rv (- lc 1)))
                                       (else bn)))
                                    (else bn))))
                        (%sc99-st-with-bounds s1 bn2)))
                     (else st))))
                (else st)))))))

(define (%sc99-noreturn-fn? sym)
  (memq sym '(exit _exit _Exit abort __assert_fail longjmp luaL_error luaG_runerror)))

(define (%sc99-stmt-exits? stmt depth)
  (if (or (> depth 24) (not (pair? stmt)))
      #f
      (let* ((u (%sc99-unwrap stmt))
             (tag (if (pair? u) (car u) #f)))
        (cond
          ((memq tag '(c-return c-goto c-break c-continue)) #t)
          ((eq? tag 'c-block)
           (let loop ((items (cdr u)))
             (cond
               ((null? items) #f)
               ((%sc99-stmt-exits? (car items) (+ depth 1)) #t)
               (else (loop (cdr items))))))
          ((and (eq? tag 'c-expr-stmt) (pair? (cdr u)) (pair? (cadr u)))
           (let ((expr (%sc99-unwrap-casts (cadr u))))
             (and (pair? expr)
                  (eq? (car expr) 'c-call)
                  (pair? (cdr expr))
                  (%sc99-noreturn-fn? (%sc99-callee-sym (cadr expr)))
                  #t)))
          (else #f)))))

;;; -----------------------------------------------------------------------
;;; 5. Lightweight O(N) Intraprocedural AST Analyzer
;;; -----------------------------------------------------------------------

(define (%sc99-tick! steps-box)
  (let ((n (+ (car steps-box) 1)))
    (set-car! steps-box n)
    (<= n *sast-c99-analysis-step-cap*)))

(define (%sc99-walk-expr node st rvalue? depth table-box steps-box)
  (cond
    ((or (not (pair? node)) (> depth *sast-c99-analysis-depth-cap*) (not (%sc99-tick! steps-box)))
     st)
    (else
     (let ((tag (car node)))
       (cond
         ((memq tag '(c-typed c-span c-loc-stmt c-implicit-cast c-cast))
          (if (pair? (cddr node))
              (%sc99-walk-expr (caddr node) st rvalue? (+ depth 1) table-box steps-box)
              st))
         ((eq? tag 'c-var-ref)
          (let ((v (if (pair? (cdr node)) (cadr node) #f)))
            (if (and rvalue? v (memq v (%sc99-st-uninit st)))
                (%sc99-record-node-fact! table-box node st))
            st))
         ((and (eq? tag 'c-unop) (>= (length node) 3))
          (let ((op (cadr node))
                (sub (caddr node)))
            (cond
              ((eq? op 'addr)
               (let ((v (%sc99-var-sym sub)))
                 (if v
                     (let* ((s1 (%sc99-st-with-uninit st (%sc99-set-rem (%sc99-st-uninit st) v)))
                            (s2 (%sc99-st-with-null s1 (%sc99-set-rem (%sc99-st-null s1) v)))
                            (s3 (%sc99-st-with-free s2 (%sc99-set-rem (%sc99-st-free s2) v))))
                       (%sc99-st-with-bounds s3 (%sc99-iv-rem (%sc99-st-bounds s3) v)))
                     (%sc99-walk-expr sub st #f (+ depth 1) table-box steps-box))))
              ((eq? op 'deref)
               (let* ((s1 (%sc99-walk-expr sub st #t (+ depth 1) table-box steps-box))
                      (v (%sc99-var-sym sub)))
                 (if (and v (or (memq v (%sc99-st-null s1))
                                (memq v (%sc99-st-free s1))))
                     (%sc99-record-node-fact! table-box node s1))
                 s1))
              ((memq op '(pre++ post++ pre-- post--))
               (let* ((s1 (%sc99-walk-expr sub st #t (+ depth 1) table-box steps-box))
                      (v (%sc99-var-sym sub)))
                 (if v
                     (%sc99-st-with-bounds s1 (%sc99-iv-rem (%sc99-st-bounds s1) v))
                     s1)))
              (else
               (%sc99-walk-expr sub st #t (+ depth 1) table-box steps-box)))))
         ((and (eq? tag 'c-member) (>= (length node) 4))
          (let* ((base (cadr node))
                 (deref? (cadddr node))
                 (s1 (%sc99-walk-expr base st #t (+ depth 1) table-box steps-box))
                 (v (if deref? (%sc99-var-sym base) #f)))
            (if (and v (or (memq v (%sc99-st-null s1))
                           (memq v (%sc99-st-free s1))))
                (%sc99-record-node-fact! table-box node s1))
            s1))
         ((and (eq? tag 'c-index) (>= (length node) 3))
          (let* ((base (cadr node))
                 (idx (caddr node))
                 (s1 (%sc99-walk-expr base st #t (+ depth 1) table-box steps-box))
                 (s2 (%sc99-walk-expr idx s1 #t (+ depth 1) table-box steps-box))
                 (v (%sc99-var-sym base)))
            (if (and v (or (memq v (%sc99-st-null s2))
                           (memq v (%sc99-st-free s2))))
                (%sc99-record-node-fact! table-box node s2))
            s2))
         ((and (eq? tag 'c-assign) (>= (length node) 4))
          (let* ((op (cadr node))
                 (lhs (caddr node))
                 (rhs (cadddr node))
                 (s-rhs (%sc99-walk-expr rhs st #t (+ depth 1) table-box steps-box))
                 (lhs-u (%sc99-unwrap-casts lhs))
                 (lvar (if (and (pair? lhs-u) (eq? (car lhs-u) 'c-var-ref))
                           (cadr lhs-u)
                           #f)))
            (cond
              ((and (eq? op '=) lvar)
               (let* ((rhs-u (%sc99-unwrap-casts rhs))
                      (rhs-call-sym (if (and (pair? rhs-u) (eq? (car rhs-u) 'c-call) (pair? (cdr rhs-u)))
                                        (%sc99-callee-sym (cadr rhs-u))
                                        #f))
                      (rhs-const (%sc99-const-int rhs-u))
                      (rhs-taint? (%sc99-expr-mentions-tainted? rhs-u (%sc99-st-taint s-rhs) 0))
                      (s1 (%sc99-st-with-uninit s-rhs (%sc99-set-rem (%sc99-st-uninit s-rhs) lvar)))
                      (s2 (%sc99-st-with-free s1 (%sc99-set-rem (%sc99-st-free s1) lvar)))
                      (s3 (if (or (and rhs-call-sym (%sc99-alloc-or-open-fn? rhs-call-sym))
                                  (and (integer? rhs-const) (= rhs-const 0)))
                              (%sc99-st-with-null s2 (%sc99-set-add (%sc99-st-null s2) lvar))
                              (%sc99-st-with-null s2 (%sc99-set-rem (%sc99-st-null s2) lvar))))
                      (s4 (if rhs-taint?
                              (%sc99-st-with-taint s3 (%sc99-set-add (%sc99-st-taint s3) lvar))
                              (%sc99-st-with-taint s3 (%sc99-set-rem (%sc99-st-taint s3) lvar))))
                      (s5 (if (and (integer? rhs-const) (not (= rhs-const 0)))
                              (%sc99-st-with-nz s4 (%sc99-set-add (%sc99-st-nz s4) lvar))
                              (%sc99-st-with-nz s4 (%sc99-set-rem (%sc99-st-nz s4) lvar))))
                      (s6 (%sc99-st-with-achk s5 (%sc99-set-rem (%sc99-st-achk s5) lvar)))
                      (rhs-iv (%sc99-eval-interval rhs (%sc99-st-bounds s-rhs) 0)))
                 (%sc99-st-with-bounds s6 (%sc99-iv-set (%sc99-st-bounds s6) lvar rhs-iv))))
              (lvar
               (let ((s1 (%sc99-walk-expr lhs s-rhs #t (+ depth 1) table-box steps-box)))
                 (%sc99-st-with-bounds s1 (%sc99-iv-rem (%sc99-st-bounds s1) lvar))))
              (else
               (%sc99-walk-expr lhs s-rhs #t (+ depth 1) table-box steps-box)))))
         ((and (eq? tag 'c-binop) (>= (length node) 4))
          (let ((op (cadr node))
                (lhs (caddr node))
                (rhs (cadddr node)))
            (cond
              ((eq? op 'land)
               (let* ((s1 (%sc99-walk-expr lhs st #t (+ depth 1) table-box steps-box))
                      (s2 (%sc99-refine-state-by-cond s1 lhs #t 0)))
                 (%sc99-walk-expr rhs s2 #t (+ depth 1) table-box steps-box)))
              ((eq? op 'lor)
               (let* ((s1 (%sc99-walk-expr lhs st #t (+ depth 1) table-box steps-box))
                      (s2 (%sc99-refine-state-by-cond s1 lhs #f 0)))
                 (%sc99-walk-expr rhs s2 #t (+ depth 1) table-box steps-box)))
              ((memq op '(/ rem %))
               (let* ((s1 (%sc99-walk-expr lhs st #t (+ depth 1) table-box steps-box))
                      (s2 (%sc99-walk-expr rhs s1 #t (+ depth 1) table-box steps-box)))
                 (%sc99-record-node-fact! table-box node s2)
                 s2))
              (else
               (let ((s1 (%sc99-walk-expr lhs st #t (+ depth 1) table-box steps-box)))
                 (%sc99-walk-expr rhs s1 #t (+ depth 1) table-box steps-box))))))
         ((and (eq? tag 'c-ternary) (>= (length node) 4))
          (let* ((cnd (cadr node))
                 (thn (caddr node))
                 (els (cadddr node))
                 (s-c (%sc99-walk-expr cnd st #t (+ depth 1) table-box steps-box))
                 (s-t (%sc99-walk-expr thn (%sc99-refine-state-by-cond s-c cnd #t 0) #t (+ depth 1) table-box steps-box))
                 (s-e (%sc99-walk-expr els (%sc99-refine-state-by-cond s-c cnd #f 0) #t (+ depth 1) table-box steps-box)))
            (%sc99-merge-states s-t s-e)))
         ((and (eq? tag 'c-call) (pair? (cdr node)))
          (let* ((callee (%sc99-callee-sym (cadr node)))
                 (args (%sc99-call-args node))
                 (s-args (let aloop ((xs args) (cur st))
                           (if (null? xs)
                               cur
                               (aloop (cdr xs) (%sc99-walk-expr (car xs) cur #t (+ depth 1) table-box steps-box))))))
            (%sc99-record-node-fact! table-box node s-args)
            (cond
              ((and (eq? callee 'free) (>= (length args) 1))
               (let ((pv (%sc99-var-sym (car args))))
                 (if pv
                     (let* ((s1 (%sc99-st-with-free s-args (%sc99-set-add (%sc99-st-free s-args) pv)))
                            (s2 (%sc99-st-with-null s1 (%sc99-set-rem (%sc99-st-null s1) pv))))
                       (%sc99-st-with-uninit s2 (%sc99-set-rem (%sc99-st-uninit s2) pv)))
                     s-args)))
              ((and (memq callee '(fgets gets)) (>= (length args) 1))
               (let ((bv (%sc99-var-sym (car args))))
                 (if bv
                     (let ((s1 (%sc99-st-with-taint s-args (%sc99-set-add (%sc99-st-taint s-args) bv))))
                       (%sc99-st-with-uninit s1 (%sc99-set-rem (%sc99-st-uninit s1) bv)))
                     s-args)))
              ((and (memq callee '(read recv)) (>= (length args) 2))
               (let ((bv (%sc99-var-sym (cadr args))))
                 (if bv
                     (let ((s1 (%sc99-st-with-taint s-args (%sc99-set-add (%sc99-st-taint s-args) bv))))
                       (%sc99-st-with-uninit s1 (%sc99-set-rem (%sc99-st-uninit s1) bv)))
                     s-args)))
              ((and (memq callee '(strcpy strncpy strcat memcpy memmove snprintf sprintf)) (>= (length args) 2))
               (let* ((dstv (%sc99-var-sym (car args)))
                      (src-taint? (let sloop ((xs (cdr args)))
                                    (if (null? xs)
                                        #f
                                        (if (%sc99-expr-mentions-tainted? (car xs) (%sc99-st-taint s-args) 0)
                                            #t
                                            (sloop (cdr xs)))))))
                 (if (and dstv src-taint?)
                     (%sc99-st-with-taint s-args (%sc99-set-add (%sc99-st-taint s-args) dstv))
                     s-args)))
              ((and callee (%sc99-sanitizer-fn? callee) (>= (length args) 1))
               (let ((av (%sc99-var-sym (car args))))
                 (if av (%sc99-refine-var-sanitized s-args av) s-args)))
              (else s-args))))
         (else
          (let loop ((xs (cdr node)) (cur st))
            (if (null? xs)
                cur
                (if (pair? xs)
                    (loop (cdr xs) (%sc99-walk-expr (car xs) cur #t (+ depth 1) table-box steps-box))
                    cur)))))))))

(define (%sc99-walk-stmt stmt st depth table-box steps-box)
  (cond
    ((or (not (pair? stmt)) (> depth *sast-c99-analysis-depth-cap*) (not (%sc99-tick! steps-box)))
     st)
    (else
     (let ((tag (car stmt)))
       (cond
         ((memq tag '(c-loc-stmt c-span))
          (if (pair? (cddr stmt))
              (%sc99-walk-stmt (caddr stmt) st (+ depth 1) table-box steps-box)
              st))
         ((eq? tag 'c-typed-decls)
          (let dloop ((ds (cdr stmt)) (cur st))
            (if (null? ds)
                cur
                (let ((d (car ds)))
                  (if (and (pair? d) (eq? (car d) 'c-typed-decl) (>= (length d) 6))
                      (let* ((u-sym (cadr d))
                             (ty (list-ref d 3))
                             (linkage (list-ref d 4))
                             (init (list-ref d 5)))
                        (if init
                            (let* ((s1 (%sc99-walk-expr init cur #t (+ depth 1) table-box steps-box))
                                   (iu (%sc99-unwrap-casts init))
                                   (icall (if (and (pair? iu) (eq? (car iu) 'c-call) (pair? (cdr iu)))
                                              (%sc99-callee-sym (cadr iu))
                                              #f))
                                   (itaint? (%sc99-expr-mentions-tainted? iu (%sc99-st-taint s1) 0))
                                   (s2 (if (and icall (%sc99-alloc-or-open-fn? icall))
                                           (%sc99-st-with-null s1 (%sc99-set-add (%sc99-st-null s1) u-sym))
                                           s1))
                                   (s3 (if itaint?
                                           (%sc99-st-with-taint s2 (%sc99-set-add (%sc99-st-taint s2) u-sym))
                                           s2))
                                   (init-iv (%sc99-eval-interval init (%sc99-st-bounds s1) 0))
                                   (s4 (%sc99-st-with-bounds s3 (%sc99-iv-set (%sc99-st-bounds s3) u-sym init-iv))))
                              (dloop (cdr ds) s4))
                            (if (and (not (memq linkage '(static extern)))
                                     (%sc99-scalar-or-ptr-type? ty))
                                (dloop (cdr ds)
                                       (%sc99-st-with-uninit cur (%sc99-set-add (%sc99-st-uninit cur) u-sym)))
                                (dloop (cdr ds) cur))))
                      (dloop (cdr ds) cur))))))
         ((eq? tag 'c-block)
          (let bloop ((items (cdr stmt)) (cur st))
            (if (null? items)
                cur
                (bloop (cdr items) (%sc99-walk-stmt (car items) cur (+ depth 1) table-box steps-box)))))
         ((eq? tag 'c-expr-stmt)
          (if (and (pair? (cdr stmt)) (cadr stmt))
              (%sc99-walk-expr (cadr stmt) st #t (+ depth 1) table-box steps-box)
              st))
         ((eq? tag 'c-return)
          (if (and (pair? (cdr stmt)) (cadr stmt))
              (%sc99-walk-expr (cadr stmt) st #t (+ depth 1) table-box steps-box)
              st))
         ((and (eq? tag 'c-if) (>= (length stmt) 3))
          (let* ((cnd (cadr stmt))
                 (thn (caddr stmt))
                 (els (if (>= (length stmt) 4) (cadddr stmt) #f))
                 (s-c (%sc99-walk-expr cnd st #t (+ depth 1) table-box steps-box))
                 (s-t-in (%sc99-refine-state-by-cond s-c cnd #t 0))
                 (s-e-in (%sc99-refine-state-by-cond s-c cnd #f 0))
                 (s-t (%sc99-walk-stmt thn s-t-in (+ depth 1) table-box steps-box))
                 (s-e (if els (%sc99-walk-stmt els s-e-in (+ depth 1) table-box steps-box) s-e-in))
                 (t-exits? (%sc99-stmt-exits? thn 0))
                 (e-exits? (and els (%sc99-stmt-exits? els 0))))
            (cond
              ((and t-exits? (not e-exits?)) s-e)
              ((and e-exits? (not t-exits?)) s-t)
              (else (%sc99-merge-states s-t s-e)))))
         ((and (eq? tag 'c-while) (>= (length stmt) 3))
          (%sc99-record-node-fact! table-box stmt st)
          (let* ((cnd (cadr stmt))
                 (lbody (caddr stmt))
                 (mut (%sc99-collect-mutated-vars lbody '() 0 steps-box))
                 (s-entry (%sc99-st-with-bounds st (%sc99-iv-rem-list (%sc99-st-bounds st) mut)))
                 (s-c (%sc99-walk-expr cnd s-entry #t (+ depth 1) table-box steps-box))
                 (s-b-in (%sc99-refine-state-by-cond s-c cnd #t 0))
                 (s-b (%sc99-walk-stmt lbody s-b-in (+ depth 1) table-box steps-box)))
            (%sc99-merge-states s-c s-b)))
         ((and (eq? tag 'c-do-while) (>= (length stmt) 3))
          (%sc99-record-node-fact! table-box stmt st)
          (let* ((lbody (cadr stmt))
                 (cnd (caddr stmt))
                 (mut (%sc99-collect-mutated-vars lbody '() 0 steps-box))
                 (s-entry (%sc99-st-with-bounds st (%sc99-iv-rem-list (%sc99-st-bounds st) mut)))
                 (s-b (%sc99-walk-stmt lbody s-entry (+ depth 1) table-box steps-box)))
            (%sc99-walk-expr cnd s-b #t (+ depth 1) table-box steps-box)))
         ((and (eq? tag 'c-for) (>= (length stmt) 5))
          (%sc99-record-node-fact! table-box stmt st)
          (let* ((finit (cadr stmt))
                 (fcnd (caddr stmt))
                 (fstep (cadddr stmt))
                 (lbody (list-ref stmt 4))
                 (s1 (if (and (pair? finit) (eq? (car finit) 'c-typed-decls))
                         (%sc99-walk-stmt finit st (+ depth 1) table-box steps-box)
                         (if finit (%sc99-walk-expr finit st #t (+ depth 1) table-box steps-box) st)))
                 (mut0 (%sc99-collect-mutated-vars lbody '() 0 steps-box))
                 (mut (if fstep (%sc99-collect-mutated-vars fstep mut0 0 steps-box) mut0))
                 (s1k (%sc99-st-with-bounds s1 (%sc99-iv-rem-list (%sc99-st-bounds s1) mut)))
                 (s2 (if fcnd (%sc99-walk-expr fcnd s1k #t (+ depth 1) table-box steps-box) s1k))
                 (s-b-in (if fcnd (%sc99-refine-state-by-cond s2 fcnd #t 0) s2))
                 (s-b (%sc99-walk-stmt lbody s-b-in (+ depth 1) table-box steps-box))
                 (s-s (if fstep (%sc99-walk-expr fstep s-b #t (+ depth 1) table-box steps-box) s-b)))
            (%sc99-merge-states s2 s-s)))
         ((and (eq? tag 'c-switch) (>= (length stmt) 3))
          (let* ((s1 (%sc99-walk-expr (cadr stmt) st #t (+ depth 1) table-box steps-box))
                 (s-clean (%sc99-st-with-bounds (%sc99-st-with-free (%sc99-st-with-uninit s1 '()) '()) '())))
            (%sc99-walk-stmt (caddr stmt) s-clean (+ depth 1) table-box steps-box)))
         ((eq? tag 'c-label)
          (let ((s-clean (%sc99-st-with-bounds (%sc99-st-with-free (%sc99-st-with-uninit st '()) '()) '())))
            (if (>= (length stmt) 3)
                (%sc99-walk-stmt (caddr stmt) s-clean (+ depth 1) table-box steps-box)
                s-clean)))
         ((eq? tag 'c-case)
          (let ((s-clean (%sc99-st-with-bounds (%sc99-st-with-free (%sc99-st-with-uninit st '()) '()) '())))
            (if (>= (length stmt) 3)
                (%sc99-walk-stmt (caddr stmt) s-clean (+ depth 1) table-box steps-box)
                s-clean)))
         ((eq? tag 'c-default)
          (let ((s-clean (%sc99-st-with-bounds (%sc99-st-with-free (%sc99-st-with-uninit st '()) '()) '())))
            (if (>= (length stmt) 2)
                (%sc99-walk-stmt (cadr stmt) s-clean (+ depth 1) table-box steps-box)
                s-clean)))
         (else st))))))

(define (sast-analyze-c99-fn-facts fn-node)
  (if (not (and (pair? fn-node) (eq? (car fn-node) 'c-typed-fn) (>= (length fn-node) 6)))
      '()
      (let* ((fn-sym (cadr fn-node))
             (params (list-ref fn-node 4))
             (body (list-ref fn-node 5))
             (table-box (cons '() '()))
             (steps-box (cons 0 '()))
             (init-taint (if (and (eq? fn-sym 'main) (list? params) (>= (length params) 2))
                             (let ((argv-p (list-ref params 1)))
                               (if (and (pair? argv-p) (symbol? (car argv-p)))
                                   (list (car argv-p))
                                   '()))
                             '()))
             (init-state (%sc99-st-with-taint (%sc99-empty-state) init-taint)))
        (%sc99-walk-stmt body init-state 0 table-box steps-box)
        (car table-box))))

;;; -----------------------------------------------------------------------
;;; 6. Built-in 9 C99 Security Rules (Declarative #1316 Schema)
;;; -----------------------------------------------------------------------

(define (sast-register-c99-security-rules!)
  ;; 1. SAST-CWE-120-MEMCPY
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-120-MEMCPY")
      (cwe "CWE-120")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or memcpy memmove memset strncpy)) ?dst ?arg2 ?len))
      (:where (or (dst-array-overflow? ?dst ?len)
                  (sizeof-ptr-mismatch? ?dst ?arg2 ?len)))
      (:suppress-if-sealed :bounds-checked)
      (message "Unsafe buffer length ?len passed to memory operation on ?dst (overflow or sizeof(ptr))")
      (fix-hint "Pass the destination buffer byte capacity (e.g. sizeof(dst)) and ensure len <= capacity.")))

  ;; 1b. SAST-CWE-125-MEMCPY-SRC (Issue #1315)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-125-MEMCPY-SRC")
      (cwe "CWE-125")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or memcpy memmove)) ?dst ?src ?len))
      (:where (src-array-overread? ?src ?len))
      (:suppress-if-sealed :bounds-checked)
      (message "Source buffer overread: length ?len exceeds byte capacity of ?src in memcpy/memmove")
      (fix-hint "Clamp ?len to min(sizeof(?dst), sizeof(?src)) before copying.")))

  ;; 2. SAST-CWE-476-NULL-DEREF (deref, arrow, index, call args)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-unop))
      (:match (c-unop deref ?p))
      (:where (fact-has? :nullable ?p))
      (:suppress-if-sealed :bounds-checked)
      (message "Dereference of potentially NULL pointer ?p without prior NULL check")
      (fix-hint "Check (if (?p == NULL) return ...;) before dereferencing ?p.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-member))
      (:match (c-member ?p ?fld #t))
      (:where (fact-has? :nullable ?p))
      (:suppress-if-sealed :bounds-checked)
      (message "Member access ?p->?fld on potentially NULL pointer without prior NULL check")
      (fix-hint "Guard ?p against NULL before accessing ->?fld.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-index))
      (:match (c-index ?p ?idx))
      (:where (fact-has? :nullable ?p))
      (:suppress-if-sealed :bounds-checked)
      (message "Subscript access ?p[?idx] on potentially NULL pointer without prior NULL check")
      (fix-hint "Guard ?p against NULL before indexing.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or fclose fprintf fputs fseek ftell memcpy memmove memset strncpy strlen)) ?p _ ...))
      (:where (fact-has? :nullable ?p))
      (:suppress-if-sealed :bounds-checked)
      (message "Potentially NULL pointer ?p passed to library function without prior NULL check")
      (fix-hint "Check ?p != NULL before passing it to standard library functions.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref fgets) ?b ?n ?fp))
      (:where (fact-has? :nullable ?fp))
      (:suppress-if-sealed :bounds-checked)
      (message "Potentially NULL FILE* ?fp passed to fgets without prior NULL check")
      (fix-hint "Check ?fp != NULL after fopen before calling fgets.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-476-NULL-DEREF")
      (cwe "CWE-476")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or fread fwrite)) ?b ?s ?n ?fp))
      (:where (fact-has? :nullable ?fp))
      (:suppress-if-sealed :bounds-checked)
      (message "Potentially NULL FILE* ?fp passed to fread/fwrite without prior NULL check")
      (fix-hint "Check ?fp != NULL after fopen before calling fread/fwrite.")))

  ;; 3. SAST-CWE-415-416-UAF (double-free & use-after-free)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-415-416-UAF")
      (cwe "CWE-415/CWE-416")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref free) ?p))
      (:where (fact-has? :freed ?p))
      (message "Double free of pointer ?p after prior free")
      (fix-hint "Set ?p = NULL immediately after free(?p) or ensure each allocation is freed once.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-415-416-UAF")
      (cwe "CWE-415/CWE-416")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-unop))
      (:match (c-unop deref ?p))
      (:where (fact-has? :freed ?p))
      (message "Use-after-free dereference of freed pointer ?p")
      (fix-hint "Avoid dereferencing ?p after free(?p); set ?p = NULL after free.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-415-416-UAF")
      (cwe "CWE-415/CWE-416")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-member))
      (:match (c-member ?p ?fld #t))
      (:where (fact-has? :freed ?p))
      (message "Use-after-free member access ?p->?fld on freed pointer")
      (fix-hint "Avoid accessing ?p->?fld after free(?p).")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-415-416-UAF")
      (cwe "CWE-415/CWE-416")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-index))
      (:match (c-index ?p ?idx))
      (:where (fact-has? :freed ?p))
      (message "Use-after-free subscript access ?p[?idx] on freed pointer")
      (fix-hint "Avoid indexing ?p after free(?p).")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-415-416-UAF")
      (cwe "CWE-415/CWE-416")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call ?fn ?args ...))
      (:where (and (not (sym-eq? ?fn 'free))
                   (any-arg-fact? :freed ?args)))
      (message "Use-after-free: freed pointer passed to ?fn")
      (fix-hint "Do not pass a freed pointer to ?fn; clear pointer to NULL after free.")))

  ;; 4. SAST-CWE-401-REALLOC
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-401-REALLOC")
      (cwe "CWE-401")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-assign))
      (:match (c-assign = ?lhs (c-call (c-fn-ref realloc) ?ptr ?sz)))
      (:where (same-var? ?lhs ?ptr))
      (message "Direct reassignment ?lhs = realloc(?ptr, ?sz) leaks original memory on failure")
      (fix-hint "Store result in temporary variable tmp = realloc(p, sz); check if (tmp != NULL) before p = tmp.")))

  ;; 5. SAST-CWE-369-DIVZERO
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-369-DIVZERO")
      (cwe "CWE-369")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-binop))
      (:match (c-binop (or / rem %) ?lhs ?rhs))
      (:where (and (not (float-type? ?rhs))
                   (or (null-val? ?rhs)
                       (and (tainted? ?rhs)
                            (not (fact-has? :nonzero ?rhs))))))
      (:suppress-if-sealed :bounds-checked)
      (message "Division or modulo by zero or unchecked tainted divisor ?rhs")
      (fix-hint "Verify ?rhs != 0 before dividing or taking remainder.")))

  ;; 6. SAST-CWE-457-UNINIT
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-457-UNINIT")
      (cwe "CWE-457")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-var-ref))
      (:match (c-var-ref ?x _ ...))
      (:where (fact-has? :uninit ?x))
      (message "Read of potentially uninitialized local variable ?x")
      (fix-hint "Initialize ?x at declaration before reading it.")))

  ;; 7. SAST-CWE-190-ALLOC-MUL
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-190-ALLOC-MUL")
      (cwe "CWE-190")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref malloc) (c-binop * ?a ?b)))
      (:where (and (not (and (const-int? ?a) (const-int? ?b)))
                   (not (fact-has? :alloc-checked ?a))
                   (not (fact-has? :alloc-checked ?b))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked multiplication ?a * ?b in malloc size may overflow")
      (fix-hint "Use calloc(?a, ?b) or check ?a <= SIZE_MAX / ?b before calling malloc.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-190-ALLOC-MUL")
      (cwe "CWE-190")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref realloc) ?p (c-binop * ?a ?b)))
      (:where (and (not (and (const-int? ?a) (const-int? ?b)))
                   (not (fact-has? :alloc-checked ?a))
                   (not (fact-has? :alloc-checked ?b))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked multiplication ?a * ?b in realloc size may overflow")
      (fix-hint "Check ?a <= SIZE_MAX / ?b before calling realloc.")))

  ;; 8. SAST-CWE-78-CMD-INJ
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-78-CMD-INJ")
      (cwe "CWE-78")
      (severity error)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or system popen execl execlp execv execvp execve)) ?cmd _ ...))
      (:where (and (non-literal? ?cmd) (not (null-val? ?cmd))))
      (:suppress-if-sealed :sanitized)
      (message "Non-literal command string ?cmd passed to process execution function")
      (fix-hint "Use constant command literals or execve with validated fixed argument arrays.")))

  ;; 9. SAST-CWE-22-PATH-TRAV
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-22-PATH-TRAV")
      (cwe "CWE-22")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref (or fopen open freopen)) ?path _ ...))
      (:where (and (non-literal? ?path) (tainted? ?path)))
      (:suppress-if-sealed :sanitized)
      (message "Tainted path ?path passed to file open without path validation")
      (fix-hint "Reject '..' and unexpected separators or canonicalize path before opening.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CWE-22-PATH-TRAV")
      (cwe "CWE-22")
      (severity warning)
      (target-ir c99-typed)
      (head-tags (c-call))
      (:match (c-call (c-fn-ref openat) _ ?path _ ...))
      (:where (and (non-literal? ?path) (tainted? ?path)))
      (:suppress-if-sealed :sanitized)
      (message "Tainted path ?path passed to openat without path validation")
      (fix-hint "Reject '..' and unexpected separators or canonicalize path before calling openat.")))

  (set-car! *sast-c99-rules-registered* #t)
  #t)

(define (sast-ensure-c99-security-rules!)
  (if (and (car *sast-c99-builtin-pack-enabled*)
           (not (car *sast-c99-rules-registered*)))
      (sast-register-c99-security-rules!)
      #f))

;; Keep registration flag synchronized with sast-rule-engine-reset!
(sast-add-reset-hook!
 (lambda ()
   (set-car! *sast-c99-rules-registered* #f)))
