;;; =======================================================================
;;; Proteus Axiom TCB Kernel: Hash-Consed DAG, mod 2^64 & RoW Normalizer
;;; Conforms to DSN-33-46 §3.2, §3.5, §5.1 & Issues #1039, #1357 (Phase F2)
;;; =======================================================================
;;; Provides:
;;;   - *proof-equiv-max-nodes*, *proof-equiv-max-steps*, *proof-rewrite-lemmas*
;;;   - *proof-equiv-dag-buckets*, *proof-equiv-max-poly-terms*, *proof-equiv-active-dag*
;;;   - O(1) integer-ID bucket hash-consing DAG:
;;;       equiv-make-dag, equiv-dag-intern!, equiv-dag-lookup-id,
;;;       equiv-dag-id->expr, equiv-dag-node-count, equiv-dag-eq?,
;;;       equiv-norm-expr-in-dag, equiv-norm-expr
;;;   - mod 2^64 polynomial canonicalization (distributivity, shift->mul,
;;;     like-term combining, subtraction cancellation)
;;;   - Multi-precision carry/overflow normalization (sym-carry, sym-uaddo, sym-uaddo3)
;;;   - Read-over-Write memory simplification (%equiv-mem-non-alias? + disjoint-base)
;;;   - Assumption-guided implication checker & Phase F3 solver hook
;;;
;;; TCB & Self-hosting constraints:
;;;   - ZERO references to CLI, stats, define/total DSL, Lean4 export, file I/O
;;;   - ZERO open-output-string / write string serialization
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

(define *proof-equiv-max-nodes* 2048)
(define *proof-equiv-max-steps* 4096)
(define *proof-equiv-max-lemma-steps* 32)
(define *proof-equiv-dag-buckets* 512)
(define *proof-equiv-max-poly-terms* 64)
(define *proof-equiv-hash-mod* 536870911)
(define *proof-rewrite-lemmas* (cons '() '()))
(define *proof-equiv-active-dag* (cons #f '()))
(define *axiom-implication-solver* (cons #f '()))
(define *axiom-formula-solver* (cons #f '()))
(define *axiom-lemma-diag-hook* (cons #f '()))

(define *axiom-lemma-forbidden-syms*
  '(sorry admit :assume assume :unproved unproved axiom native-decide))

(define *axiom-pred-ops*
  '(= != <u <=u >u >=u < <s <= <=s > >s >= >=s and or not => <=> true false pred))

(define (axiom-register-implication-solver! proc)
  (if (procedure? proc)
      (begin
        (set-car! *axiom-implication-solver* proc)
        #t)
      (begin
        (set-car! *axiom-implication-solver* #f)
        #f)))

(define (axiom-register-formula-solver! proc)
  (if (procedure? proc)
      (begin
        (set-car! *axiom-formula-solver* proc)
        #t)
      (begin
        (set-car! *axiom-formula-solver* #f)
        #f)))

(define (axiom-register-lemma-diag-hook! proc)
  (if (procedure? proc)
      (begin
        (set-car! *axiom-lemma-diag-hook* proc)
        #t)
      (begin
        (set-car! *axiom-lemma-diag-hook* #f)
        #f)))

(define (axiom-clear-rewrite-lemmas!)
  (set-car! *proof-rewrite-lemmas* '())
  #t)

(define (axiom-registered-rewrite-lemmas)
  (car *proof-rewrite-lemmas*))

(define (%equiv-fuel-tick! fuel-box)
  (let ((rem (car fuel-box)))
    (if (<= rem 0)
        #f
        (begin
          (set-car! fuel-box (- rem 1))
          #t))))

(define (%equiv-kw-when? tok)
  (and (symbol? tok)
       (or (eq? tok ':when)
           (let ((s (symbol->string tok)))
             (or (string=? s ":when")
                 (string=? s "#:when")
                 (and (string=? s "when") (not (eq? tok 'when))))))))

(define (%equiv-pvar-sym? s)
  (and (symbol? s)
       (let ((str (symbol->string s)))
         (and (> (string-length str) 1)
              (char=? (string-ref str 0) #\?)))))

(define (%equiv-reg-sym-name? s)
  (and (symbol? s)
       (let ((str (symbol->string s)))
         (and (> (string-length str) 1)
              (char=? (string-ref str 0) #\%)))))

(define (%equiv-has-dups? xs)
  (let loop ((rest xs) (seen '()))
    (cond
      ((null? rest) #f)
      ((memq (car rest) seen) #t)
      (else (loop (cdr rest) (cons (car rest) seen))))))

(define (%equiv-scan-forbidden form)
  (let ((acc-box (cons '() '())))
    (let walk ((node form))
      (cond
        ((symbol? node)
         (if (memq node *axiom-lemma-forbidden-syms*)
             (set-car! acc-box (cons node (car acc-box)))))
        ((pair? node)
         (if (not (eq? (car node) 'quote))
             (begin
               (walk (car node))
               (walk (cdr node)))))))
    (reverse (car acc-box))))

(define (%equiv-collect-pvars expr)
  (let ((acc-box (cons '() '())))
    (let walk ((node expr))
      (cond
        ((%equiv-pvar-sym? node)
         (if (not (memq node (car acc-box)))
             (set-car! acc-box (cons node (car acc-box)))))
        ((pair? node)
         (if (not (eq? (car node) 'quote))
             (begin
               (walk (car node))
               (walk (cdr node)))))))
    (reverse (car acc-box))))

(define (%equiv-collect-free-operands expr)
  (let ((acc-box (cons '() '())))
    (let walk ((node expr))
      (cond
        ((symbol? node)
         (if (and (not (%equiv-pvar-sym? node))
                  (not (%equiv-reg-sym-name? node))
                  (not (eq? node 'init))
                  (not (char=? (string-ref (symbol->string node) 0) #\:))
                  (not (memq node (car acc-box))))
             (set-car! acc-box (cons node (car acc-box)))))
        ((pair? node)
         (if (not (eq? (car node) 'quote))
             (let loop ((args (cdr node)))
               (if (pair? args)
                   (begin
                     (walk (car args))
                     (loop (cdr args)))))))))
    (reverse (car acc-box))))

(define (%equiv-all-bound? vars bound)
  (let loop ((vs vars))
    (cond
      ((null? vs) #t)
      ((memq (car vs) bound) (loop (cdr vs)))
      (else (car vs)))))

(define (%equiv-alpha-qvars form qvars)
  (cond
    ((symbol? form)
     (if (memq form qvars)
         (string->symbol (string-append "?" (symbol->string form)))
         form))
    ((not (pair? form)) form)
    ((eq? (car form) 'quote) form)
    ((and (eq? (car form) 'forall) (pair? (cdr form)) (list? (cadr form)))
     (let ((inner-qvars (cadr form)))
       (let ((rem-qvars (let loop ((qs qvars) (acc '()))
                          (cond
                            ((null? qs) (reverse acc))
                            ((memq (car qs) inner-qvars) (loop (cdr qs) acc))
                            (else (loop (cdr qs) (cons (car qs) acc)))))))
         (cons 'forall
               (cons inner-qvars
                     (map (lambda (sub) (%equiv-alpha-qvars sub rem-qvars)) (cddr form)))))))
    (else
     (cons (%equiv-alpha-qvars (car form) qvars)
           (%equiv-alpha-qvars (cdr form) qvars)))))

(define (%equiv-conv-surface-expr e)
  (cond
    ((not (pair? e)) e)
    ((eq? (car e) 'quote) e)
    (else
     (let ((op (car e))
           (len (length e)))
       (cond
         ((and (eq? op '+) (= len 3))
          (list 'sym-add (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op '-) (= len 2))
          (list 'sym-neg (%equiv-conv-surface-expr (cadr e))))
         ((and (eq? op '-) (= len 3))
          (list 'sym-sub (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op '*) (= len 3))
          (list 'sym-mul (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'shl) (= len 3))
          (list 'sym-shl (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'shr) (= len 3))
          (list 'sym-shr (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'sar) (= len 3))
          (list 'sym-sar (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'bit-and) (= len 3))
          (list 'sym-and (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'bit-or) (= len 3))
          (list 'sym-or (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'bit-xor) (= len 3))
          (list 'sym-xor (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'bit-not) (= len 2))
          (list 'sym-not (%equiv-conv-surface-expr (cadr e))))
         ((and (eq? op 'udiv) (= len 3))
          (list 'sym-udiv (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'urem) (= len 3))
          (list 'sym-urem (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'sdiv) (= len 3))
          (list 'sym-sdiv (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         ((and (eq? op 'srem) (= len 3))
          (list 'sym-srem (%equiv-conv-surface-expr (cadr e)) (%equiv-conv-surface-expr (caddr e))))
         (else
          (cons op (map %equiv-conv-surface-expr (cdr e)))))))))

(define (%equiv-extract-pred-conjuncts pre-form)
  (cond
    ((or (eq? pre-form #t) (null? pre-form)) '())
    ((eq? pre-form #f) (list #f))
    ((not (pair? pre-form)) (list pre-form))
    ((eq? (car pre-form) 'and)
     (let loop ((xs (cdr pre-form)) (acc '()))
       (if (null? xs)
           acc
           (loop (cdr xs) (append acc (%equiv-extract-pred-conjuncts (car xs)))))))
    (else (list pre-form))))

(define (%equiv-emit-lemma-unsound! name reason detail)
  (if (car *axiom-lemma-diag-hook*)
      ((car *axiom-lemma-diag-hook*) name reason detail))
  #f)

(define (%equiv-store-lemma-entry! name norm-lhs norm-rhs guard raw-lhs)
  (let* ((cur (car *proof-rewrite-lemmas*))
         (filtered (let loop ((xs cur) (acc '()))
                     (if (null? xs)
                         (reverse acc)
                         (if (eq? (caar xs) name)
                             (loop (cdr xs) acc)
                             (loop (cdr xs) (cons (car xs) acc))))))
         (entry (if (equal? norm-lhs raw-lhs)
                    (list name norm-lhs norm-rhs guard)
                    (list name norm-lhs norm-rhs guard raw-lhs))))
    (set-car! *proof-rewrite-lemmas* (cons entry filtered))
    entry))

(define (%equiv-norm-reg-in-pred e)
  (cond
    ((%equiv-reg-sym-name? e) (list 'sym-in e))
    ((not (pair? e)) e)
    ((or (eq? (car e) 'sym-in) (eq? (car e) 'quote)) e)
    ((and (eq? (car e) 'pred) (>= (length e) 3))
     (list 'pred (cadr e) (%equiv-norm-reg-in-pred (caddr e))))
    (else (cons (car e) (map %equiv-norm-reg-in-pred (cdr e))))))

(define (%equiv-extract-active-assumptions assumptions unary-facts)
  (let ((acc-box (cons '() '())))
    (let ((push-pred!
           (lambda (p)
             (let ((cs (%equiv-extract-pred-conjuncts (%equiv-conv-surface-expr (%equiv-norm-reg-in-pred p)))))
               (let cloop ((xs cs))
                 (if (pair? xs)
                     (begin
                       (if (not (member (car xs) (car acc-box)))
                           (set-car! acc-box (cons (car xs) (car acc-box))))
                       (cloop (cdr xs)))))))))
      (let aloop ((as assumptions))
        (if (pair? as)
            (begin
              (if (or (pair? (car as)) (boolean? (car as)))
                  (push-pred! (car as)))
              (aloop (cdr as)))))
      (let uloop ((us unary-facts))
        (if (pair? us)
            (let ((f (car us)))
              (cond
                ((and (pair? f) (eq? (car f) 'assume) (= (length f) 2))
                 (push-pred! (cadr f)))
                ((and (pair? f) (memq (car f) *axiom-pred-ops*))
                 (push-pred! f)))
              (uloop (cdr us))))))
    (reverse (car acc-box))))

(define (%equiv-pow2-u64 k)
  (if (or (not (integer? k)) (< k 0) (>= k 64))
      #f
      (let loop ((i 0) (acc 1))
        (if (= i k)
            (lir-sem-u64 acc)
            (loop (+ i 1) (* acc 2))))))

;;; -----------------------------------------------------------------------
;;; O(1) Integer-ID Hash-Consing DAG & Structural Ordering (Zero Strings)
;;; -----------------------------------------------------------------------

(define (%equiv-hash-mix h1 h2)
  (modulo (+ (* h1 131) h2) *proof-equiv-hash-mod*))

(define (%equiv-hash-string s)
  (let ((len (string-length s)))
    (let loop ((i 0) (h 17))
      (if (>= i len)
          h
          (loop (+ i 1)
                (modulo (+ (* h 31) (char->integer (string-ref s i)))
                        *proof-equiv-hash-mod*))))))

(define (%equiv-hash-expr e depth)
  (cond
    ((<= depth 0) 7)
    ((integer? e) (modulo (+ (lir-sem-u64 e) 3) *proof-equiv-hash-mod*))
    ((symbol? e) (%equiv-hash-mix 11 (%equiv-hash-string (symbol->string e))))
    ((boolean? e) (if e 19 23))
    ((null? e) 29)
    ((string? e) (%equiv-hash-mix 37 (%equiv-hash-string e)))
    ((pair? e)
     (%equiv-hash-mix
      (%equiv-hash-mix 41 (%equiv-hash-expr (car e) (- depth 1)))
      (%equiv-hash-expr (cdr e) (- depth 1))))
    (else 43)))

(define (%equiv-type-rank x)
  (cond
    ((integer? x) 0)
    ((symbol? x)  1)
    ((boolean? x) 2)
    ((null? x)    3)
    ((string? x)  4)
    ((pair? x)    5)
    (else         6)))

(define (%equiv-expr-cmp a b)
  (let ((ra (%equiv-type-rank a))
        (rb (%equiv-type-rank b)))
    (cond
      ((< ra rb) -1)
      ((> ra rb) 1)
      ((= ra 0) (cond ((< a b) -1) ((> a b) 1) (else 0)))
      ((= ra 1)
       (let ((sa (symbol->string a))
             (sb (symbol->string b)))
         (cond ((string<? sa sb) -1) ((string<? sb sa) 1) (else 0))))
      ((= ra 2)
       (cond ((and (not a) b) -1) ((and a (not b)) 1) (else 0)))
      ((= ra 3) 0)
      ((= ra 4)
       (cond ((string<? a b) -1) ((string<? b a) 1) (else 0)))
      ((= ra 5)
       (let ((hc (%equiv-expr-cmp (car a) (car b))))
         (if (= hc 0)
             (%equiv-expr-cmp (cdr a) (cdr b))
             hc)))
      (else 0))))

(define (%equiv-expr<? a b)
  (< (%equiv-expr-cmp a b) 0))

;;; DAG representation: #(buckets-vec id->expr-vec count-box)
(define (equiv-make-dag)
  (vector (make-vector *proof-equiv-dag-buckets* '())
          (make-vector *proof-equiv-max-nodes* #f)
          (cons 0 '())))

(define (equiv-dag-node-count dag)
  (car (vector-ref dag 2)))

(define (equiv-dag-id->expr dag id)
  (let ((cnt (car (vector-ref dag 2)))
        (tbl (vector-ref dag 1)))
    (if (and (integer? id) (>= id 0) (< id cnt))
        (vector-ref tbl id)
        #f)))

(define (%equiv-bucket-find bucket expr)
  (let loop ((xs bucket))
    (cond
      ((null? xs) #f)
      ((or (eq? (caar xs) expr) (equal? (caar xs) expr)) (car xs))
      (else (loop (cdr xs))))))

(define (equiv-dag-lookup-id dag expr)
  (let* ((buckets (vector-ref dag 0))
         (idx (modulo (%equiv-hash-expr expr 8) *proof-equiv-dag-buckets*))
         (hit (%equiv-bucket-find (vector-ref buckets idx) expr)))
    (if hit (cdr hit) #f)))

(define (equiv-dag-intern! dag expr)
  (let* ((buckets (vector-ref dag 0))
         (id->expr (vector-ref dag 1))
         (cbox (vector-ref dag 2))
         (idx (modulo (%equiv-hash-expr expr 8) *proof-equiv-dag-buckets*))
         (bucket (vector-ref buckets idx))
         (hit (%equiv-bucket-find bucket expr)))
    (if hit
        (cdr hit)
        (let ((cnt (car cbox)))
          (if (>= cnt *proof-equiv-max-nodes*)
              #f
              (begin
                (vector-set! id->expr cnt expr)
                (vector-set! buckets idx (cons (cons expr cnt) bucket))
                (set-car! cbox (+ cnt 1))
                cnt))))))

(define (equiv-dag-eq? dag e1 e2)
  (let ((id1 (equiv-dag-intern! dag e1))
        (id2 (equiv-dag-intern! dag e2)))
    (if (and (integer? id1) (integer? id2))
        (= id1 id2)
        (equal? e1 e2))))

(define (%equiv-intern dag expr)
  (let ((id (equiv-dag-intern! dag expr)))
    (if (integer? id)
        (vector-ref (vector-ref dag 1) id)
        expr)))

(define (%equiv-addr-root-base addr)
  (cond
    ((not (pair? addr)) addr)
    ((eq? (car addr) 'sym-addr) (%equiv-addr-root-base (cadr addr)))
    ((and (memq (car addr) '(sym-add +)) (= (length addr) 3))
     (cond
       ((integer? (cadr addr)) (%equiv-addr-root-base (caddr addr)))
       ((integer? (caddr addr)) (%equiv-addr-root-base (cadr addr)))
       (else (%equiv-addr-root-base (cadr addr)))))
    (else addr)))

(define (%equiv-base-matches? root fact-base)
  (or (equal? root fact-base)
      (and (pair? root) (eq? (car root) 'sym-in) (pair? (cdr root))
           (equal? (cadr root) fact-base))
      (and (pair? fact-base) (eq? (car fact-base) 'sym-in) (pair? (cdr fact-base))
           (equal? root (cadr fact-base)))))

(define (%equiv-mem-non-alias? a1 a2 unary-facts)
  (cond
    ((equal? a1 a2) #f)
    ((and (pair? a1) (pair? a2)
          (eq? (car a1) 'sym-addr) (eq? (car a2) 'sym-addr)
          (= (length a1) 3) (= (length a2) 3)
          (equal? (cadr a1) (cadr a2))
          (integer? (caddr a1)) (integer? (caddr a2))
          (not (= (caddr a1) (caddr a2))))
     #t)
    ((and (pair? a1) (pair? a2)
          (eq? (car a1) 'sym-addr) (eq? (car a2) 'sym-addr)
          (= (length a1) 3) (= (length a2) 3))
     (let ((b1 (cadr a1)) (o1 (caddr a1))
           (b2 (cadr a2)) (o2 (caddr a2))
           (r1 (%equiv-addr-root-base a1))
           (r2 (%equiv-addr-root-base a2)))
       (let loop ((fs unary-facts))
         (if (null? fs)
             #f
             (let ((f (car fs)))
               (cond
                 ((and (pair? f) (eq? (car f) 'non-alias) (= (length f) 5)
                       (or (and (equal? (list-ref f 1) b1) (equal? (list-ref f 2) o1)
                                (equal? (list-ref f 3) b2) (equal? (list-ref f 4) o2))
                           (and (equal? (list-ref f 1) b2) (equal? (list-ref f 2) o2)
                                (equal? (list-ref f 3) b1) (equal? (list-ref f 4) o1))))
                  #t)
                 ((and (pair? f) (eq? (car f) 'disjoint-base) (= (length f) 3)
                       (or (and (%equiv-base-matches? r1 (cadr f))
                                (%equiv-base-matches? r2 (caddr f)))
                           (and (%equiv-base-matches? r2 (cadr f))
                                (%equiv-base-matches? r1 (caddr f)))))
                  #t)
                 ((and (pair? f) (eq? (car f) 'disjoint-range) (= (length f) 7)
                       (integer? o1) (integer? o2))
                  (let ((fb1 (list-ref f 1)) (lo1 (list-ref f 2)) (hi1 (list-ref f 3))
                        (fb2 (list-ref f 4)) (lo2 (list-ref f 5)) (hi2 (list-ref f 6)))
                    (if (or (and (%equiv-base-matches? r1 fb1) (>= o1 lo1) (< o1 hi1)
                                 (%equiv-base-matches? r2 fb2) (>= o2 lo2) (< o2 hi2))
                            (and (%equiv-base-matches? r2 fb1) (>= o2 lo1) (< o2 hi1)
                                 (%equiv-base-matches? r1 fb2) (>= o1 lo2) (< o1 hi2)))
                        #t
                        (loop (cdr fs)))))
                 ((and (pair? f) (eq? (car f) 'frame-preserved) (= (length f) 4)
                       (integer? o1) (integer? o2))
                  (let ((pbase (list-ref f 1)) (plo (list-ref f 2)) (phi (list-ref f 3)))
                    (if (or (and (%equiv-base-matches? r1 pbase) (>= o1 plo) (< o1 phi)
                                 (or (not (%equiv-base-matches? r2 pbase))
                                     (< o2 plo) (>= o2 phi)))
                            (and (%equiv-base-matches? r2 pbase) (>= o2 plo) (< o2 phi)
                                 (or (not (%equiv-base-matches? r1 pbase))
                                     (< o1 plo) (>= o1 phi))))
                        #t
                        (loop (cdr fs)))))
                 (else (loop (cdr fs)))))))))
    (else #f)))

(define (%equiv-match-pattern pat expr env)
  (cond
    ((and (symbol? pat)
          (let ((s (symbol->string pat)))
            (and (> (string-length s) 1) (char=? (string-ref s 0) #\?))))
     (let ((hit (assq pat env)))
       (if hit
           (if (equal? (cdr hit) expr) env #f)
           (cons (cons pat expr) env))))
    ((pair? pat)
     (if (pair? expr)
         (let ((e1 (%equiv-match-pattern (car pat) (car expr) env)))
           (if e1
               (%equiv-match-pattern (cdr pat) (cdr expr) e1)
               #f))
         #f))
    (else
     (if (equal? pat expr) env #f))))

(define (%equiv-subst-pattern tmpl env)
  (cond
    ((symbol? tmpl)
     (let ((hit (assq tmpl env)))
       (if hit (cdr hit) tmpl)))
    ((pair? tmpl)
     (cons (%equiv-subst-pattern (car tmpl) env)
           (%equiv-subst-pattern (cdr tmpl) env)))
    (else tmpl)))

(define (%equiv-direct-cycle? lhs rhs)
  (or (equal? lhs rhs)
      (and (%equiv-match-pattern lhs rhs '())
           (%equiv-match-pattern rhs lhs '())
           #t)))

(define (%equiv-lemma-guard lem)
  (if (and (pair? lem) (pair? (cdr lem)) (pair? (cddr lem)) (pair? (cdddr lem)))
      (cadddr lem)
      #t))

(define (%equiv-lemma-raw-lhs lem)
  (if (and (pair? lem) (>= (length lem) 5))
      (list-ref lem 4)
      #f))

(define (%equiv-subst-guard tmpl env)
  (cond
    ((symbol? tmpl)
     (let ((hit (assq tmpl env)))
       (if hit (cdr hit) tmpl)))
    ((not (pair? tmpl)) tmpl)
    ((eq? (car tmpl) 'quote) tmpl)
    (else
     (cons (%equiv-subst-guard (car tmpl) env)
           (%equiv-subst-guard (cdr tmpl) env)))))

(define (%equiv-guard-satisfied? inst-guard active-assumps)
  (cond
    ((eq? inst-guard #t) #t)
    ((eq? inst-guard #f) #f)
    ((member inst-guard active-assumps) #t)
    ((car *axiom-formula-solver*)
     (let ((res ((car *axiom-formula-solver*) active-assumps inst-guard)))
       (and (pair? res) (eq? (car res) 'valid))))
    (else #f)))

(define (%equiv-valid-qvars? qvars)
  (cond
    ((not (list? qvars)) #f)
    ((%equiv-has-dups? qvars) (list 'err 'duplicate-binder qvars))
    (else
     (let loop ((qs qvars))
       (cond
         ((null? qs) #t)
         ((or (not (symbol? (car qs))) (%equiv-reg-sym-name? (car qs)))
          (list 'err 'invalid-binder (car qs)))
         (else (loop (cdr qs))))))))

(define (axiom-parse-rewrite-lemma form)
  (let* ((body (cond
                 ((and (pair? form) (eq? (car form) 'define-rewrite-lemma)
                       (pair? (cdr form)) (symbol? (cadr form))
                       (pair? (cddr form)) (null? (cdddr form)))
                  (cdr form))
                 ((and (pair? form) (symbol? (car form))
                       (pair? (cdr form)) (null? (cddr form))
                       (pair? (cadr form)) (eq? (caadr form) 'forall))
                  form)
                 (else #f))))
    (if (not body)
        (list 'err 'malformed-lemma form)
        (let ((name (car body))
              (qform (cadr body)))
          (if (not (and (pair? qform) (eq? (car qform) 'forall) (pair? (cdr qform))))
              (list 'err 'malformed-lemma form)
              (let* ((qvars (cadr qform))
                     (qchk (%equiv-valid-qvars? qvars))
                     (rest (cddr qform))
                     (has-when? (and (pair? rest) (%equiv-kw-when? (car rest))
                                     (pair? (cdr rest)) (pair? (cddr rest)) (null? (cdddr rest))))
                     (no-when? (and (pair? rest) (null? (cdr rest)))))
                (cond
                  ((pair? qchk) qchk)
                  ((not qchk) (list 'err 'malformed-lemma form))
                  ((not (or has-when? no-when?)) (list 'err 'malformed-lemma form))
                  (else
                   (let* ((raw-pre (if has-when? (cadr rest) #t))
                          (eq-form (if has-when? (caddr rest) (car rest)))
                          (forb (%equiv-scan-forbidden (list raw-pre eq-form))))
                     (cond
                       ((pair? forb) (list 'err 'forbidden-marker forb))
                       ((not (and (pair? eq-form) (eq? (car eq-form) '=)
                                  (= (length eq-form) 3)))
                        (list 'err 'malformed-lemma eq-form))
                       (else
                        (let* ((raw-lhs (cadr eq-form))
                               (raw-rhs (caddr eq-form))
                               (conv-lhs (%equiv-conv-surface-expr (%equiv-alpha-qvars raw-lhs qvars)))
                               (conv-rhs (%equiv-conv-surface-expr (%equiv-alpha-qvars raw-rhs qvars)))
                               (conv-pre (%equiv-conv-surface-expr (%equiv-alpha-qvars raw-pre qvars)))
                               (lhs-vars (%equiv-collect-pvars conv-lhs))
                               (rhs-chk (%equiv-all-bound? (%equiv-collect-pvars conv-rhs) lhs-vars))
                               (pre-chk (%equiv-all-bound? (%equiv-collect-pvars conv-pre) lhs-vars))
                               (rhs-free (%equiv-collect-free-operands conv-rhs))
                               (pre-free (%equiv-collect-free-operands conv-pre)))
                          (cond
                            ((not (eq? rhs-chk #t))
                             (list 'err 'unbound-pattern-var rhs-chk))
                            ((not (eq? pre-chk #t))
                             (list 'err 'unbound-pattern-var pre-chk))
                            ((pair? rhs-free)
                             (list 'err 'unbound-pattern-var (car rhs-free)))
                            ((pair? pre-free)
                             (list 'err 'unbound-pattern-var (car pre-free)))
                            ((%equiv-direct-cycle? conv-lhs conv-rhs)
                             (list 'err 'cyclic-rewrite-lemma (list conv-lhs conv-rhs)))
                            (else
                             (list 'ok name conv-lhs conv-rhs conv-pre qvars)))))))))))))))

(define (%proof-verify-and-register-lemma! name conv-lhs conv-rhs conv-pre)
  (let ((solver (car *axiom-formula-solver*)))
    (cond
      ((pair? (%equiv-scan-forbidden (list conv-pre conv-lhs conv-rhs)))
       (let ((bad (%equiv-scan-forbidden (list conv-pre conv-lhs conv-rhs))))
         (%equiv-emit-lemma-unsound! name 'forbidden-marker bad)
         (list 'rejected 'AXIOM-LEMMA-UNSOUND name (list 'forbidden-marker bad))))
      ((%equiv-direct-cycle? conv-lhs conv-rhs)
       (%equiv-emit-lemma-unsound! name 'cyclic-rewrite-lemma (list conv-lhs conv-rhs))
       (list 'rejected 'AXIOM-LEMMA-UNSOUND name (list 'cyclic-rewrite-lemma (list conv-lhs conv-rhs))))
      ((not solver)
       (%equiv-emit-lemma-unsound! name 'solver-unavailable #f)
       (list 'rejected 'AXIOM-LEMMA-UNSOUND name '(solver-unavailable)))
      ((eq? conv-pre #f)
       (%equiv-emit-lemma-unsound! name 'vacuous-precondition #f)
       (list 'rejected 'AXIOM-LEMMA-UNSOUND name (list 'vacuous-precondition #f)))
      (else
       (let ((pre-conjs (%equiv-extract-pred-conjuncts conv-pre)))
         (if (memq #f pre-conjs)
             (begin
               (%equiv-emit-lemma-unsound! name 'vacuous-precondition conv-pre)
               (list 'rejected 'AXIOM-LEMMA-UNSOUND name (list 'vacuous-precondition conv-pre)))
             (let ((sat-check (if (null? pre-conjs)
                                  (list 'invalid #f)
                                  (solver pre-conjs #f))))
               (if (and (pair? sat-check) (eq? (car sat-check) 'valid))
                   (begin
                     (%equiv-emit-lemma-unsound! name 'vacuous-precondition conv-pre)
                     (list 'rejected 'AXIOM-LEMMA-UNSOUND name (list 'vacuous-precondition conv-pre)))
                   (let ((res (solver pre-conjs (list '= conv-lhs conv-rhs))))
                     (cond
                       ((and (pair? res) (eq? (car res) 'valid))
                        (let* ((norm-lhs (equiv-norm-expr conv-lhs '() '() (cons 256 '())))
                               (norm-rhs (equiv-norm-expr conv-rhs '() '() (cons 256 '())))
                               (entry (%equiv-store-lemma-entry! name norm-lhs norm-rhs conv-pre conv-lhs)))
                          (list 'ok name entry)))
                       ((and (pair? res) (eq? (car res) 'invalid))
                        (%equiv-emit-lemma-unsound! name 'counterexample (cadr res))
                        (list 'rejected 'AXIOM-LEMMA-UNSOUND name (cadr res)))
                       (else
                        (%equiv-emit-lemma-unsound! name 'unknown-validity res)
                        (list 'rejected 'AXIOM-LEMMA-UNSOUND name res))))))))))))

(define (proof-register-guarded-rewrite-lemma! name qvars pre raw-lhs raw-rhs)
  (let ((parsed (axiom-parse-rewrite-lemma
                 (if (eq? pre #t)
                     (list 'define-rewrite-lemma name (list 'forall qvars (list '= raw-lhs raw-rhs)))
                     (list 'define-rewrite-lemma name (list 'forall qvars ':when pre (list '= raw-lhs raw-rhs)))))))
    (if (not (eq? (car parsed) 'ok))
        (begin
          (%equiv-emit-lemma-unsound! name (cadr parsed) (caddr parsed))
          (list 'rejected 'AXIOM-LEMMA-UNSOUND name (cdr parsed)))
        (%proof-verify-and-register-lemma! (list-ref parsed 1)
                                           (list-ref parsed 2)
                                           (list-ref parsed 3)
                                           (list-ref parsed 4)))))

(define (axiom-define-rewrite-lemma! form)
  (let ((parsed (axiom-parse-rewrite-lemma form)))
    (if (not (eq? (car parsed) 'ok))
        (let ((nm (if (and (pair? form) (pair? (cdr form)) (symbol? (cadr form)))
                      (cadr form)
                      'unnamed)))
          (%equiv-emit-lemma-unsound! nm (cadr parsed) (caddr parsed))
          (list 'rejected 'AXIOM-LEMMA-UNSOUND nm (cdr parsed)))
        (%proof-verify-and-register-lemma! (list-ref parsed 1)
                                           (list-ref parsed 2)
                                           (list-ref parsed 3)
                                           (list-ref parsed 4)))))

(define (proof-register-rewrite-lemma! name lhs rhs)
  (let* ((conv-lhs (%equiv-conv-surface-expr lhs))
         (conv-rhs (%equiv-conv-surface-expr rhs)))
    (if (car *axiom-formula-solver*)
        (let ((vr (%proof-verify-and-register-lemma! name conv-lhs conv-rhs #t)))
          (if (eq? (car vr) 'ok)
              (caddr vr)
              vr))
        (%equiv-store-lemma-entry! name conv-lhs conv-rhs #t conv-lhs))))

(define (%equiv-apply-lemmas expr lemmas active-assumps visited step-box)
  (if (<= (car step-box) 0)
      expr
      (let loop ((ls lemmas))
        (if (null? ls)
            expr
            (let* ((lem (car ls))
                   (lhs (cadr lem))
                   (rhs (caddr lem))
                   (raw-lhs (%equiv-lemma-raw-lhs lem))
                   (guard (%equiv-lemma-guard lem))
                   (m1 (%equiv-match-pattern lhs expr '()))
                   (m (if m1
                          m1
                          (if raw-lhs (%equiv-match-pattern raw-lhs expr '()) #f))))
              (if (not m)
                  (loop (cdr ls))
                  (let ((cand (%equiv-subst-pattern rhs m)))
                    (if (or (equal? cand expr) (member cand visited))
                        (loop (cdr ls))
                        (let ((ok-g (if (eq? guard #t)
                                        #t
                                        (%equiv-guard-satisfied? (%equiv-subst-guard guard m)
                                                                 active-assumps))))
                          (if ok-g
                              (begin
                                (set-car! step-box (- (car step-box) 1))
                                cand)
                              (loop (cdr ls))))))))))))

;;; -----------------------------------------------------------------------
;;; Bounded mod 2^64 Linear Polynomial Canonicalization (CWE-400 Guarded)
;;; -----------------------------------------------------------------------

(define *equiv-neg1-u64* 18446744073709551615)

(define (%equiv-poly-add-term terms base coeff)
  (let ((c (lir-sem-u64 coeff)))
    (if (= c 0)
        terms
        (let loop ((xs terms) (acc '()))
          (cond
            ((null? xs)
             (cons (cons base c) (reverse acc)))
            ((equal? (caar xs) base)
             (let ((nc (lir-sem-u64 (+ (cdar xs) c))))
               (if (= nc 0)
                   (append (reverse acc) (cdr xs))
                   (append (reverse acc) (cons (cons base nc) (cdr xs))))))
            (else
             (loop (cdr xs) (cons (car xs) acc))))))))

(define (%equiv-poly-flatten expr scale const-box terms-box count-box)
  (if (>= (car count-box) *proof-equiv-max-poly-terms*)
      #f
      (let ((s (lir-sem-u64 scale)))
        (cond
          ((= s 0) #t)
          ((integer? expr)
           (set-car! const-box (lir-sem-u64 (+ (car const-box) (* s (lir-sem-u64 expr)))))
           (set-car! count-box (+ (car count-box) 1))
           #t)
          ((and (pair? expr) (eq? (car expr) 'sym-add) (= (length expr) 3))
           (and (%equiv-poly-flatten (cadr expr) s const-box terms-box count-box)
                (%equiv-poly-flatten (caddr expr) s const-box terms-box count-box)))
          ((and (pair? expr) (eq? (car expr) 'sym-sub) (= (length expr) 3))
           (and (%equiv-poly-flatten (cadr expr) s const-box terms-box count-box)
                (%equiv-poly-flatten (caddr expr) (lir-sem-u64 (* s *equiv-neg1-u64*))
                                     const-box terms-box count-box)))
          ((and (pair? expr) (eq? (car expr) 'sym-neg) (= (length expr) 2))
           (%equiv-poly-flatten (cadr expr) (lir-sem-u64 (* s *equiv-neg1-u64*))
                                const-box terms-box count-box))
          ((and (pair? expr) (eq? (car expr) 'sym-mul) (= (length expr) 3) (integer? (cadr expr)))
           (%equiv-poly-flatten (caddr expr) (lir-sem-u64 (* s (lir-sem-u64 (cadr expr))))
                                const-box terms-box count-box))
          ((and (pair? expr) (eq? (car expr) 'sym-mul) (= (length expr) 3) (integer? (caddr expr)))
           (%equiv-poly-flatten (cadr expr) (lir-sem-u64 (* s (lir-sem-u64 (caddr expr))))
                                const-box terms-box count-box))
          (else
           (set-car! terms-box (%equiv-poly-add-term (car terms-box) expr s))
           (set-car! count-box (+ (car count-box) 1))
           #t)))))

(define (%equiv-poly-insert-sorted item sorted)
  (cond
    ((null? sorted) (list item))
    ((%equiv-expr<? (car item) (caar sorted)) (cons item sorted))
    (else (cons (car sorted) (%equiv-poly-insert-sorted item (cdr sorted))))))

(define (%equiv-poly-sort-terms terms)
  (let loop ((xs terms) (acc '()))
    (if (null? xs)
        acc
        (loop (cdr xs) (%equiv-poly-insert-sorted (car xs) acc)))))

(define (%equiv-poly-build-term dag base coeff)
  (let ((c (lir-sem-u64 coeff)))
    (cond
      ((= c 0) 0)
      ((= c 1) base)
      (else (%equiv-intern dag (list 'sym-mul c base))))))

(define (%equiv-norm-add-poly a b dag)
  (let ((const-box (cons 0 '()))
        (terms-box (cons '() '()))
        (count-box (cons 0 '())))
    (if (not (and (%equiv-poly-flatten a 1 const-box terms-box count-box)
                  (%equiv-poly-flatten b 1 const-box terms-box count-box)))
        #f
        (let* ((k (car const-box))
               (sorted (%equiv-poly-sort-terms (car terms-box)))
               (exprs (let loop ((xs sorted) (acc '()))
                        (if (null? xs)
                            (reverse acc)
                            (loop (cdr xs)
                                  (cons (%equiv-poly-build-term dag (caar xs) (cdar xs)) acc)))))
               (all-exprs (if (= k 0) exprs (cons k exprs))))
          (cond
            ((null? all-exprs) 0)
            ((null? (cdr all-exprs)) (car all-exprs))
            (else
             (let build ((xs (cdr all-exprs)) (acc (car all-exprs)))
               (if (null? xs)
                   acc
                   (build (cdr xs)
                          (%equiv-intern dag (list 'sym-add acc (car xs))))))))))))

(define (%equiv-lookup-bv-width reg unary-facts)
  (let bloop ((fs unary-facts) (found #f))
    (if (null? fs)
        found
        (let ((f (car fs)))
          (if (and (pair? f) (eq? (car f) 'bv-width)
                   (>= (length f) 4)
                   (equal? (cadr f) reg)
                   (integer? (caddr f)))
              (let ((cur (cons (caddr f) (cadddr f))))
                (if (and found (not (equal? found cur)))
                    #f
                    (bloop (cdr fs) cur)))
              (bloop (cdr fs) found))))))

(define (%equiv-norm-core-ctx expr dag lemmas unary-facts active-assumps fuel-box lemma-depth visited step-box)
  (if (not (%equiv-fuel-tick! fuel-box))
      (list 'sym-budget-exceeded expr)
      (cond
        ((integer? expr)
         (lir-sem-u64 expr))
        ((not (pair? expr))
         expr)
        (else
         (let* ((op (car expr))
                (raw-args (cdr expr))
                (args (map (lambda (a)
                             (%equiv-norm-core-ctx a dag lemmas unary-facts active-assumps
                                                   fuel-box lemma-depth visited step-box))
                           raw-args))
                (reduced
                 (cond
                   ((and (eq? op 'sym-add) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((and (integer? a) (integer? b)) (lir-sem-u64 (+ a b)))
                        ((equal? a 0) b)
                        ((equal? b 0) a)
                        (else
                         (let ((poly (%equiv-norm-add-poly a b dag)))
                           (if poly
                               poly
                               (if (%equiv-expr<? b a)
                                   (list 'sym-add b a)
                                   (list 'sym-add a b))))))))

                   ((and (eq? op 'sym-sub) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((and (integer? a) (integer? b)) (lir-sem-u64 (- a b)))
                        ((equal? b 0) a)
                        ((equal? a b) 0)
                        ((and (pair? a) (eq? (car a) 'sym-add) (= (length a) 3) (equal? (caddr a) b))
                         (cadr a))
                        ((and (pair? a) (eq? (car a) 'sym-add) (= (length a) 3) (equal? (cadr a) b))
                         (caddr a))
                        (else (list 'sym-sub a b)))))

                   ((and (eq? op 'sym-mul) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((and (integer? a) (integer? b)) (lir-sem-u64 (* a b)))
                        ((or (equal? a 0) (equal? b 0)) 0)
                        ((equal? a 1) b)
                        ((equal? b 1) a)
                        ((and (integer? a) (pair? b) (eq? (car b) 'sym-mul) (= (length b) 3) (integer? (cadr b)))
                         (%equiv-norm-core-ctx (list 'sym-mul (lir-sem-u64 (* a (cadr b))) (caddr b))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (pair? a) (eq? (car a) 'sym-mul) (= (length a) 3)
                              (integer? (caddr a)) (integer? b))
                         (%equiv-norm-core-ctx (list 'sym-mul (cadr a) (lir-sem-u64 (* (caddr a) b)))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? a) (pair? b) (eq? (car b) 'sym-add) (= (length b) 3)
                              (> (car fuel-box) 4))
                         (%equiv-norm-core-ctx (list 'sym-add
                                                     (list 'sym-mul a (cadr b))
                                                     (list 'sym-mul a (caddr b)))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? b) (pair? a) (eq? (car a) 'sym-add) (= (length a) 3)
                              (> (car fuel-box) 4))
                         (%equiv-norm-core-ctx (list 'sym-add
                                                     (list 'sym-mul b (cadr a))
                                                     (list 'sym-mul b (caddr a)))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? a) (pair? b) (eq? (car b) 'sym-sub) (= (length b) 3)
                              (> (car fuel-box) 4))
                         (%equiv-norm-core-ctx (list 'sym-sub
                                                     (list 'sym-mul a (cadr b))
                                                     (list 'sym-mul a (caddr b)))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? b) (pair? a) (eq? (car a) 'sym-sub) (= (length a) 3)
                              (> (car fuel-box) 4))
                         (%equiv-norm-core-ctx (list 'sym-sub
                                                     (list 'sym-mul b (cadr a))
                                                     (list 'sym-mul b (caddr a)))
                                               dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((%equiv-expr<? b a) (list 'sym-mul b a))
                        (else (list 'sym-mul a b)))))

                   ((and (eq? op 'sym-shl) (= (length args) 2))
                    (let ((a (car args)) (k (cadr args)))
                      (let ((p2 (%equiv-pow2-u64 k)))
                        (if p2
                            (%equiv-norm-core-ctx (list 'sym-mul p2 a) dag lemmas unary-facts active-assumps
                                                  fuel-box lemma-depth visited step-box)
                            (list 'sym-shl a k)))))

                   ((and (eq? op 'sym-uaddo) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((and (integer? a) (integer? b))
                         (if (>= (+ (lir-sem-u64 a) (lir-sem-u64 b)) *lir-sem-two64*) 1 0))
                        ((or (equal? a 0) (equal? b 0)) 0)
                        ((%equiv-expr<? b a) (list 'sym-uaddo b a))
                        (else (list 'sym-uaddo a b)))))

                   ((and (eq? op 'sym-carry) (= (length args) 3))
                    (let ((a (car args)) (b (cadr args)) (cin (caddr args)))
                      (cond
                        ((equal? cin 0)
                         (%equiv-norm-core-ctx (list 'sym-add a b) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? a) (integer? b) (integer? cin))
                         (lir-sem-u64 (+ (+ (lir-sem-u64 a) (lir-sem-u64 b)) (lir-sem-u64 cin))))
                        ((equal? a 0)
                         (%equiv-norm-core-ctx (list 'sym-add b cin) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((equal? b 0)
                         (%equiv-norm-core-ctx (list 'sym-add a cin) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((%equiv-expr<? b a) (list 'sym-carry b a cin))
                        (else (list 'sym-carry a b cin)))))

                   ((and (eq? op 'sym-uaddo3) (= (length args) 3))
                    (let ((a (car args)) (b (cadr args)) (cin (caddr args)))
                      (cond
                        ((equal? cin 0)
                         (%equiv-norm-core-ctx (list 'sym-uaddo a b) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((and (integer? a) (integer? b) (integer? cin))
                         (if (>= (+ (+ (lir-sem-u64 a) (lir-sem-u64 b)) (lir-sem-u64 cin)) *lir-sem-two64*) 1 0))
                        ((equal? a 0)
                         (%equiv-norm-core-ctx (list 'sym-uaddo b cin) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((equal? b 0)
                         (%equiv-norm-core-ctx (list 'sym-uaddo a cin) dag lemmas unary-facts active-assumps
                                               fuel-box lemma-depth visited step-box))
                        ((%equiv-expr<? b a) (list 'sym-uaddo3 b a cin))
                        (else (list 'sym-uaddo3 a b cin)))))

                   ((and (eq? op 'sym-xor) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((equal? a b) 0)
                        ((equal? a 0) b)
                        ((equal? b 0) a)
                        ((%equiv-expr<? b a) (list 'sym-xor b a))
                        (else (list 'sym-xor a b)))))

                   ((and (eq? op 'sym-and) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((or (equal? a 0) (equal? b 0)) 0)
                        ((equal? a b) a)
                        ((%equiv-expr<? b a) (list 'sym-and b a))
                        (else (list 'sym-and a b)))))

                   ((and (eq? op 'sym-or) (= (length args) 2))
                    (let ((a (car args)) (b (cadr args)))
                      (cond
                        ((equal? a 0) b)
                        ((equal? b 0) a)
                        ((equal? a b) a)
                        ((%equiv-expr<? b a) (list 'sym-or b a))
                        (else (list 'sym-or a b)))))

                   ((and (eq? op 'sym-neg) (= (length args) 1))
                    (let ((a (car args)))
                      (cond
                        ((integer? a) (lir-sem-u64 (- 0 a)))
                        ((and (pair? a) (eq? (car a) 'sym-neg) (= (length a) 2)) (cadr a))
                        (else (list 'sym-neg a)))))

                   ((and (eq? op 'sym-not) (= (length args) 1))
                    (let ((a (car args)))
                      (cond
                        ((integer? a) (lir-sem-u64 (- (- 0 a) 1)))
                        ((and (pair? a) (eq? (car a) 'sym-not) (= (length a) 2)) (cadr a))
                        (else (list 'sym-not a)))))

                   ((and (memq op '(trunc zext zero-extend sext sign-extend))
                         (= (length args) 2)
                         (integer? (cadr args)))
                    (let* ((a (car args))
                           (k (cadr args))
                           (is-sext? (memq op '(sext sign-extend)))
                           (is-trunc? (eq? op 'trunc))
                           (norm-op (cond (is-sext? 'sext) (is-trunc? 'trunc) (else 'zext))))
                      (cond
                        ((and (integer? a) (= k 8))
                         (if is-sext? (lir-sem-u64 (lir-sem-s8 a)) (lir-sem-u8 a)))
                        ((and (integer? a) (= k 16))
                         (if is-sext? (lir-sem-u64 (lir-sem-s16 a)) (lir-sem-u16 a)))
                        ((and (integer? a) (= k 32))
                         (if is-sext? (lir-sem-u64 (lir-sem-s32 a)) (lir-sem-u32 a)))
                        ((and (integer? a) (= k 64))
                         (lir-sem-u64 a))
                        ((and (not is-sext?)
                              (pair? a)
                              (memq (car a) '(trunc zext))
                              (= (length a) 3)
                              (integer? (caddr a)))
                         (let ((k2 (caddr a)))
                           (cond
                             ((<= k2 k) (list norm-op (cadr a) k2))
                             (is-trunc? (list 'trunc (cadr a) k))
                             (else (list norm-op a k)))))
                        ((and is-trunc?
                              (let* ((reg (if (and (pair? a) (eq? (car a) 'sym-in) (= (length a) 2))
                                              (cadr a)
                                              (if (symbol? a) a #f)))
                                     (bw (if reg (%equiv-lookup-bv-width reg unary-facts) #f)))
                                (and bw (not (cdr bw)) (<= (car bw) k))))
                         a)
                        (else (list norm-op a k)))))

                   ((and (eq? op 'sym-load) (= (length args) 2))
                    (let ((m (car args)) (addr (cadr args)))
                      (let loop ((cur-m m))
                        (if (and (pair? cur-m) (eq? (car cur-m) 'sym-store) (= (length cur-m) 4))
                            (let ((prev-m (cadr cur-m))
                                  (s-addr (caddr cur-m))
                                  (s-val (cadddr cur-m)))
                              (cond
                                ((equal? addr s-addr) s-val)
                                ((%equiv-mem-non-alias? addr s-addr unary-facts)
                                 (loop prev-m))
                                (else (list 'sym-load cur-m addr))))
                            (list 'sym-load cur-m addr)))))

                   ((and (eq? op 'sym-store) (= (length args) 3))
                    (let ((prev-m (car args)) (a2 (cadr args)) (v2 (caddr args)))
                      (if (and (pair? prev-m) (eq? (car prev-m) 'sym-store) (= (length prev-m) 4)
                               (%equiv-mem-non-alias? (caddr prev-m) a2 unary-facts)
                               (%equiv-expr<? a2 (caddr prev-m)))
                          (%equiv-norm-core-ctx
                           (list 'sym-store
                                 (list 'sym-store (cadr prev-m) a2 v2)
                                 (caddr prev-m)
                                 (cadddr prev-m))
                           dag lemmas unary-facts active-assumps
                           fuel-box lemma-depth visited step-box)
                          (list 'sym-store prev-m a2 v2))))

                   (else (cons op args))))
                (next-visited (cons reduced visited))
                (rewritten (if (and (> lemma-depth 0) (> (car step-box) 0) (pair? lemmas))
                               (%equiv-apply-lemmas reduced lemmas active-assumps next-visited step-box)
                               reduced)))
           (let ((final (if (or (equal? rewritten reduced)
                                (<= lemma-depth 0)
                                (member rewritten next-visited))
                            reduced
                            (%equiv-norm-core-ctx rewritten dag lemmas unary-facts active-assumps
                                                  fuel-box (- lemma-depth 1) next-visited step-box))))
             (%equiv-intern dag final)))))))

(define (%equiv-norm-core-d expr dag lemmas unary-facts fuel-box lemma-depth)
  (%equiv-norm-core-ctx expr dag lemmas unary-facts
                        (%equiv-extract-active-assumptions '() unary-facts)
                        fuel-box lemma-depth '() (cons *proof-equiv-max-lemma-steps* '())))

(define (%equiv-norm-core expr dag lemmas unary-facts fuel-box)
  (%equiv-norm-core-d expr dag lemmas unary-facts fuel-box 8))

(define (equiv-norm-expr-in-dag-with-assumptions expr dag assumptions lemmas unary-facts fuel-box)
  (let ((all-lemmas (append lemmas (car *proof-rewrite-lemmas*)))
        (active (if (and (null? assumptions) (null? unary-facts))
                    '()
                    (%equiv-extract-active-assumptions assumptions unary-facts))))
    (%equiv-norm-core-ctx expr dag all-lemmas unary-facts active
                          fuel-box 8 '() (cons *proof-equiv-max-lemma-steps* '()))))

(define (equiv-norm-expr-with-assumptions expr assumptions lemmas unary-facts fuel-box)
  (let ((dag (or (car *proof-equiv-active-dag*) (equiv-make-dag)))
        (all-lemmas (append lemmas (car *proof-rewrite-lemmas*)))
        (active (if (and (null? assumptions) (null? unary-facts))
                    '()
                    (%equiv-extract-active-assumptions assumptions unary-facts))))
    (%equiv-norm-core-ctx expr dag all-lemmas unary-facts active
                          fuel-box 8 '() (cons *proof-equiv-max-lemma-steps* '()))))

(define (equiv-norm-expr-in-dag expr dag lemmas unary-facts fuel-box)
  (equiv-norm-expr-in-dag-with-assumptions expr dag '() lemmas unary-facts fuel-box))

(define (equiv-norm-expr expr lemmas unary-facts fuel-box)
  (equiv-norm-expr-with-assumptions expr '() lemmas unary-facts fuel-box))

;;; -----------------------------------------------------------------------
;;; Assumption-Guided Equality Closure & Phase F3 Implication Solver Hook
;;; -----------------------------------------------------------------------

(define (%axiom-extract-pc-equalities assumptions norm-fn)
  (let loop ((xs assumptions) (eqs '()))
    (if (null? xs)
        eqs
        (let ((a (car xs)))
          (cond
            ((and (pair? a) (eq? (car a) 'true) (pair? (cdr a))
                  (pair? (cadr a)) (eq? (caadr a) 'pred)
                  (>= (length (cadr a)) 3)
                  (memq (cadr (cadr a)) '(je %je = eq))
                  (pair? (caddr (cadr a))) (eq? (car (caddr (cadr a))) 'sym-cmp)
                  (= (length (caddr (cadr a))) 3))
             (let* ((cmp-e (caddr (cadr a)))
                    (lhs (norm-fn (cadr cmp-e)))
                    (rhs (norm-fn (caddr cmp-e))))
               (loop (cdr xs) (cons (cons lhs rhs) eqs))))
            ((and (pair? a) (eq? (car a) 'false) (pair? (cdr a))
                  (pair? (cadr a)) (eq? (caadr a) 'pred)
                  (>= (length (cadr a)) 3)
                  (memq (cadr (cadr a)) '(jne %jne))
                  (pair? (caddr (cadr a))) (eq? (car (caddr (cadr a))) 'sym-cmp)
                  (= (length (caddr (cadr a))) 3))
             (let* ((cmp-e (caddr (cadr a)))
                    (lhs (norm-fn (cadr cmp-e)))
                    (rhs (norm-fn (caddr cmp-e))))
               (loop (cdr xs) (cons (cons lhs rhs) eqs))))
            ((and (pair? a) (eq? (car a) '=) (= (length a) 3))
             (loop (cdr xs) (cons (cons (norm-fn (cadr a)) (norm-fn (caddr a))) eqs)))
            (else (loop (cdr xs) eqs)))))))

(define (%axiom-subst-eqs expr eqs)
  (let ((hit (let loop ((ps eqs))
               (cond
                 ((null? ps) #f)
                 ((equal? expr (caar ps)) (cdar ps))
                 ((equal? expr (cdar ps)) (caar ps))
                 (else (loop (cdr ps)))))))
    (cond
      (hit hit)
      ((pair? expr)
       (cons (%axiom-subst-eqs (car expr) eqs)
             (%axiom-subst-eqs (cdr expr) eqs)))
      (else expr))))

(define (axiom-check-implication assumptions lhs rhs lemmas unary-facts fuel-box)
  (let* ((norm-fn (lambda (e) (equiv-norm-expr-with-assumptions e assumptions lemmas unary-facts fuel-box)))
         (nl (norm-fn lhs))
         (nr (norm-fn rhs)))
    (if (equal? nl nr)
        (list 'valid nl nr)
        (let* ((eqs (%axiom-extract-pc-equalities assumptions norm-fn))
               (sl (norm-fn (%axiom-subst-eqs nl eqs)))
               (sr (norm-fn (%axiom-subst-eqs nr eqs))))
          (cond
            ((or (equal? sl nr) (equal? nl sr) (equal? sl sr))
             (list 'valid sl sr))
            ((car *axiom-implication-solver*)
             ((car *axiom-implication-solver*) assumptions nl nr lemmas unary-facts fuel-box))
            (else
             (list 'invalid (list 'mismatch nl nr))))))))
