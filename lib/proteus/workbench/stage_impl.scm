;;; =======================================================================
;;; Proteus Language Workbench: (proteus workbench stage) Implementation
;;; Stage-Polymorphic Now / Later Primitives & Tower Collapse Verifier
;;; Conforms to DSN-33-21, DSN-33-25 §2.2 & Issue #1134
;;; =======================================================================

;; Stage value tags:
;;   Now value  : #(%wb-stage now <val>)
;;   Later value: #(%wb-stage later <residual-expr>)
;;   PSDS value : #(%wb-stage psds <kind> <payload>)
;;     kind in (record vector env pair)
;;     record payload: (<type-name> . ((<field-sym> . <stage-val>) ...))
;;     vector payload: #(<stage-val> ...)
;;     env    payload: ((<sym> . <stage-val>) ...)
;;     pair   payload: (<car-stage-val> . <cdr-stage-val>)

(define *wb-psds-max-depth* 64)
(define *wb-psds-max-fields* 256)
(define *wb-psds-max-nodes* 4096)

(define (make-stage-now val)
  (vector '%wb-stage 'now val))

(define (make-stage-later expr)
  (vector '%wb-stage 'later expr))

(define (%wb-stage-val? x)
  (and (vector? x)
       (or (= (vector-length x) 3)
           (= (vector-length x) 4))
       (eq? (vector-ref x 0) '%wb-stage)))

(define (stage-now? x)
  (and (%wb-stage-val? x) (eq? (vector-ref x 1) 'now)))

(define (stage-later? x)
  (and (%wb-stage-val? x) (eq? (vector-ref x 1) 'later)))

(define (stage-psds? x)
  (and (%wb-stage-val? x) (= (vector-length x) 4) (eq? (vector-ref x 1) 'psds)))

(define (stage-psds-kind x)
  (if (stage-psds? x)
      (vector-ref x 2)
      (error "stage-psds-kind: expected stage-psds value" x)))

(define (%wb-lift-stage-val x)
  (if (%wb-stage-val? x) x (make-stage-now x)))

(define (%wb-psds-check-depth depth)
  (if (> depth *wb-psds-max-depth*)
      (error "stage-psds: max depth limit exceeded (CWE-400)" 'psds-depth-limit)))

(define (%wb-psds-check-fields n)
  (if (> n *wb-psds-max-fields*)
      (error "stage-psds: max fields limit exceeded (CWE-400)" 'psds-fields-limit)))

(define (%wb-psds-burn-node! budget-box)
  (let ((b (car budget-box)))
    (if (<= b 0)
        (error "stage-psds: max node limit exceeded (CWE-400)" 'psds-node-limit)
        (set-car! budget-box (- b 1)))))

(define (make-stage-psds-record type-name fields-alist)
  (%wb-psds-check-fields (length fields-alist))
  (let ((lifted (map (lambda (p) (cons (car p) (%wb-lift-stage-val (cdr p)))) fields-alist)))
    (if (let all-now ((xs lifted))
          (cond ((null? xs) #t)
                ((stage-now? (cdr (car xs))) (all-now (cdr xs)))
                (else #f)))
        (make-stage-now (cons type-name (map (lambda (p) (cons (car p) (stage-now-value (cdr p)))) lifted)))
        (vector '%wb-stage 'psds 'record (cons type-name lifted)))))

(define (make-stage-psds-vector elems)
  (let* ((lst (if (vector? elems) (vector->list elems) elems))
         (n (length lst)))
    (%wb-psds-check-fields n)
    (let ((lifted (map %wb-lift-stage-val lst)))
      (if (let all-now ((xs lifted))
            (cond ((null? xs) #t)
                  ((stage-now? (car xs)) (all-now (cdr xs)))
                  (else #f)))
          (make-stage-now (list->vector (map stage-now-value lifted)))
          (vector '%wb-stage 'psds 'vector (list->vector lifted))))))

(define (make-stage-psds-env bindings)
  (%wb-psds-check-fields (length bindings))
  (let ((lifted (map (lambda (p) (cons (car p) (%wb-lift-stage-val (cdr p)))) bindings)))
    (vector '%wb-stage 'psds 'env lifted)))

(define (make-stage-psds-pair a b)
  (let ((sa (%wb-lift-stage-val a))
        (sb (%wb-lift-stage-val b)))
    (if (and (stage-now? sa) (stage-now? sb))
        (make-stage-now (cons (stage-now-value sa) (stage-now-value sb)))
        (vector '%wb-stage 'psds 'pair (cons sa sb)))))

(define (%wb-alist-find xs key)
  (cond
    ((null? xs) #f)
    ((eq? (car (car xs)) key) (car xs))
    (else (%wb-alist-find (cdr xs) key))))

(define (%wb-alist-set xs key val)
  (cond
    ((null? xs) (list (cons key val)))
    ((eq? (car (car xs)) key) (cons (cons key val) (cdr xs)))
    (else (cons (car xs) (%wb-alist-set (cdr xs) key val)))))

(define (stage-psds-has-field? sv key)
  (cond
    ((stage-psds? sv)
     (let ((k (vector-ref sv 2))
           (p (vector-ref sv 3)))
       (cond
         ((eq? k 'record) (if (%wb-alist-find (cdr p) key) #t #f))
         ((eq? k 'env)    (if (%wb-alist-find p key) #t #f))
         ((eq? k 'vector) (and (integer? key) (>= key 0) (< key (vector-length p))))
         ((eq? k 'pair)   (or (eq? key 'car) (eq? key 'cdr)))
         (else #f))))
    ((stage-now? sv)
     (let ((v (stage-now-value sv)))
       (cond
         ((vector? v) (and (integer? key) (>= key 0) (< key (vector-length v))))
         ((and (pair? v) (symbol? (car v)) (list? (cdr v)))
          (if (%wb-alist-find (cdr v) key) #t #f))
         ((pair? v) (or (eq? key 'car) (eq? key 'cdr)))
         (else #f))))
    (else #f)))

(define (%wb-psds-residualize-rec x depth budget-box)
  (%wb-psds-check-depth depth)
  (%wb-psds-burn-node! budget-box)
  (cond
    ((stage-now? x)
     (let ((v (vector-ref x 2)))
       (if (or (number? v) (boolean? v) (string? v))
           v
           (list 'quote v))))
    ((stage-later? x) (vector-ref x 2))
    ((stage-psds? x)
     (let ((k (vector-ref x 2))
           (p (vector-ref x 3)))
       (cond
         ((or (eq? k 'record) (eq? k 'env))
          (let ((fields (if (eq? k 'record) (cdr p) p)))
            (cons 'list
                  (map (lambda (fp)
                         (list 'cons (list 'quote (car fp))
                               (%wb-psds-residualize-rec (cdr fp) (+ depth 1) budget-box)))
                       fields))))
         ((eq? k 'vector)
          (let* ((n (vector-length p)))
            (cons 'vector
                  (let loop ((i 0) (acc '()))
                    (if (>= i n)
                        (reverse acc)
                        (loop (+ i 1)
                              (cons (%wb-psds-residualize-rec (vector-ref p i) (+ depth 1) budget-box) acc)))))))
         ((eq? k 'pair)
          (list 'cons
                (%wb-psds-residualize-rec (car p) (+ depth 1) budget-box)
                (%wb-psds-residualize-rec (cdr p) (+ depth 1) budget-box)))
         (else (list 'quote p)))))
    (else x)))

(define (stage-psds-residualize sv)
  (%wb-psds-residualize-rec sv 0 (cons *wb-psds-max-nodes* '())))

(define (stage-psds-ref sv key)
  (let ((ksv (if (%wb-stage-val? key) key (make-stage-now key))))
    (cond
      ((stage-psds? sv)
       (let ((k (vector-ref sv 2))
             (p (vector-ref sv 3)))
         (cond
           ((eq? k 'record)
            (let ((hit (and (stage-now? ksv) (%wb-alist-find (cdr p) (stage-now-value ksv)))))
              (if hit (cdr hit) (error "stage-psds-ref: unknown record field" key))))
           ((eq? k 'env)
            (let ((hit (and (stage-now? ksv) (%wb-alist-find p (stage-now-value ksv)))))
              (if hit (cdr hit) (error "stage-psds-ref: unbound env field" key))))
           ((eq? k 'vector)
            (if (stage-now? ksv)
                (let ((idx (stage-now-value ksv)))
                  (if (and (integer? idx) (>= idx 0) (< idx (vector-length p)))
                      (vector-ref p idx)
                      (error "stage-psds-ref: vector index out of range" idx)))
                (make-stage-later (list 'vector-ref (stage-psds-residualize sv) (stage-residual-code ksv)))))
           ((eq? k 'pair)
            (cond
              ((and (stage-now? ksv) (eq? (stage-now-value ksv) 'car)) (car p))
              ((and (stage-now? ksv) (eq? (stage-now-value ksv) 'cdr)) (cdr p))
              (else (error "stage-psds-ref: invalid pair field" key))))
           (else (error "stage-psds-ref: unsupported psds kind" k)))))
      ((stage-now? sv)
       (let ((v (stage-now-value sv)))
         (cond
           ((vector? v)
            (if (stage-now? ksv)
                (make-stage-now (vector-ref v (stage-now-value ksv)))
                (make-stage-later (list 'vector-ref (stage-residual-code sv) (stage-residual-code ksv)))))
           ((and (pair? v) (symbol? (car v)) (list? (cdr v)))
            (let ((hit (and (stage-now? ksv) (%wb-alist-find (cdr v) (stage-now-value ksv)))))
              (if hit (make-stage-now (cdr hit)) (error "stage-psds-ref: unknown static record field" key))))
           ((pair? v)
            (cond
              ((and (stage-now? ksv) (eq? (stage-now-value ksv) 'car)) (make-stage-now (car v)))
              ((and (stage-now? ksv) (eq? (stage-now-value ksv) 'cdr)) (make-stage-now (cdr v)))
              (else (error "stage-psds-ref: invalid static pair field" key))))
           (else (error "stage-psds-ref: target not aggregate" v)))))
      ((stage-later? sv)
       (let ((rc (stage-residual-code sv)))
         (if (stage-now? ksv)
             (let ((kk (stage-now-value ksv)))
               (cond
                 ((integer? kk) (make-stage-later (list 'vector-ref rc kk)))
                 ((eq? kk 'car) (make-stage-later (list 'car rc)))
                 ((eq? kk 'cdr) (make-stage-later (list 'cdr rc)))
                 (else (make-stage-later (list 'cdr (list 'assq (list 'quote kk) rc))))))
             (make-stage-later (list 'vector-ref rc (stage-residual-code ksv))))))
      (else (error "stage-psds-ref: expected stage value" sv)))))

(define (stage-psds-set sv key val-sv)
  (let ((vsv (%wb-lift-stage-val val-sv)))
    (cond
      ((stage-psds? sv)
       (let ((k (vector-ref sv 2))
             (p (vector-ref sv 3)))
         (cond
           ((eq? k 'record)
            (make-stage-psds-record (car p) (%wb-alist-set (cdr p) key vsv)))
           ((eq? k 'env)
            (make-stage-psds-env (%wb-alist-set p key vsv)))
           ((eq? k 'vector)
            (if (and (integer? key) (>= key 0) (< key (vector-length p)))
                (let ((lst (vector->list p)))
                  (make-stage-psds-vector
                   (let lp ((xs lst) (i 0) (acc '()))
                     (if (null? xs)
                         (reverse acc)
                         (lp (cdr xs) (+ i 1) (cons (if (= i key) vsv (car xs)) acc))))))
                (error "stage-psds-set: vector index out of range" key)))
           ((eq? k 'pair)
            (cond ((eq? key 'car) (make-stage-psds-pair vsv (cdr p)))
                  ((eq? key 'cdr) (make-stage-psds-pair (car p) vsv))
                  (else (error "stage-psds-set: invalid pair field" key))))
           (else (error "stage-psds-set: unsupported kind" k)))))
      ((stage-now? sv)
       (let ((v (stage-now-value sv)))
         (cond
           ((vector? v)
            (let* ((n (vector-length v))
                   (lst (let lp ((i 0) (acc '()))
                          (if (>= i n)
                              (reverse acc)
                              (lp (+ i 1) (cons (if (= i key) vsv (make-stage-now (vector-ref v i))) acc))))))
              (make-stage-psds-vector lst)))
           ((and (pair? v) (symbol? (car v)) (list? (cdr v)))
            (make-stage-psds-record (car v) (%wb-alist-set (cdr v) key vsv)))
           (else (error "stage-psds-set: target not aggregate" v)))))
      (else (error "stage-psds-set: cannot statically update pure-later value" sv)))))

(define (stage-psds-sra-flatten sv)
  (let ((entries
         (cond
           ((stage-psds? sv)
            (let ((k (vector-ref sv 2))
                  (p (vector-ref sv 3)))
              (cond
                ((eq? k 'record) (cdr p))
                ((eq? k 'env) p)
                ((eq? k 'vector)
                 (let lp ((i 0) (acc '()))
                   (if (>= i (vector-length p))
                       (reverse acc)
                       (lp (+ i 1) (cons (cons i (vector-ref p i)) acc)))))
                ((eq? k 'pair) (list (cons 'car (car p)) (cons 'cdr (cdr p))))
                (else '()))))
           ((stage-now? sv)
            (let ((v (stage-now-value sv)))
              (cond
                ((vector? v)
                 (let lp ((i 0) (acc '()))
                   (if (>= i (vector-length v))
                       (reverse acc)
                       (lp (+ i 1) (cons (cons i (make-stage-now (vector-ref v i))) acc)))))
                ((and (pair? v) (symbol? (car v)) (list? (cdr v)))
                 (map (lambda (p) (cons (car p) (make-stage-now (cdr p)))) (cdr v)))
                (else '()))))
           (else '()))))
    (let loop ((xs entries) (stat '()) (dyn '()) (slot 0))
      (if (null? xs)
          (list (cons 'static (reverse stat))
                (cons 'dynamic-slots (reverse dyn)))
          (let* ((e (car xs))
                 (fk (car e))
                 (fv (cdr e)))
            (if (stage-now? fv)
                (loop (cdr xs) (cons (cons fk (stage-now-value fv)) stat) dyn slot)
                (loop (cdr xs) stat (cons (cons fk (cons slot (stage-residual-code fv))) dyn) (+ slot 1))))))))

(define (stage-now-value x)
  (if (stage-now? x)
      (vector-ref x 2)
      (error "stage-now-value: expected stage-now value" x)))

(define (stage-residual-code x)
  (cond
    ((stage-now? x)
     (let ((v (vector-ref x 2)))
       (if (or (number? v) (boolean? v) (string? v))
           v
           (list 'quote v))))
    ((stage-later? x) (vector-ref x 2))
    ((stage-psds? x) (stage-psds-residualize x))
    (else x)))

(define (stage-const v)
  (make-stage-now v))

(define (stage-var sym)
  (make-stage-later sym))

(define (%wb-stage-binop-now op a b)
  (case op
    ((+) (+ a b))
    ((-) (- a b))
    ((*) (* a b))
    ((/) (quotient a b))
    ((%) (modulo a b))
    ((=) (= a b))
    ((<) (< a b))
    ((<=) (<= a b))
    ((>) (> a b))
    ((>=) (>= a b))
    ((and) (and a b))
    ((or) (or a b))
    (else #f)))

(define (%wb-stage-binop-sym op)
  (case op
    ((/) 'quotient)
    ((%) 'modulo)
    (else op)))

(define (%wb-stage-binop op lhs rhs)
  (if (and (stage-now? lhs) (stage-now? rhs)
           (or (not (or (eq? op '/) (eq? op '%)))
               (not (= (stage-now-value rhs) 0))))
      (make-stage-now (%wb-stage-binop-now op (stage-now-value lhs) (stage-now-value rhs)))
      (make-stage-later (list (%wb-stage-binop-sym op)
                              (stage-residual-code lhs)
                              (stage-residual-code rhs)))))

(define (stage-add a b) (%wb-stage-binop '+ a b))
(define (stage-sub a b) (%wb-stage-binop '- a b))
(define (stage-mul a b) (%wb-stage-binop '* a b))
(define (stage-div a b) (%wb-stage-binop '/ a b))
(define (stage-mod a b) (%wb-stage-binop '% a b))
(define (stage-eq a b)  (%wb-stage-binop '= a b))
(define (stage-lt a b)  (%wb-stage-binop '< a b))
(define (stage-le a b)  (%wb-stage-binop '<= a b))
(define (stage-gt a b)  (%wb-stage-binop '> a b))
(define (stage-ge a b)  (%wb-stage-binop '>= a b))
(define (stage-and a b) (%wb-stage-binop 'and a b))
(define (stage-or a b)  (%wb-stage-binop 'or a b))

(define (stage-not a)
  (if (stage-now? a)
      (make-stage-now (not (stage-now-value a)))
      (make-stage-later (list 'not (stage-residual-code a)))))

(define (%wb-same-keys? a b)
  (cond
    ((and (null? a) (null? b)) #t)
    ((or (null? a) (null? b)) #f)
    ((eq? (car (car a)) (car (car b))) (%wb-same-keys? (cdr a) (cdr b)))
    (else #f)))

(define (%wb-as-psds sv)
  (cond
    ((stage-psds? sv) sv)
    ((stage-now? sv)
     (let ((v (stage-now-value sv)))
       (cond
         ((vector? v)
          (let ((n (vector-length v)))
            (vector '%wb-stage 'psds 'vector
                    (list->vector
                     (let lp ((i 0) (acc '()))
                       (if (>= i n) (reverse acc) (lp (+ i 1) (cons (make-stage-now (vector-ref v i)) acc))))))))
         ((and (pair? v) (symbol? (car v)) (list? (cdr v)))
          (vector '%wb-stage 'psds 'record
                  (cons (car v) (map (lambda (fp) (cons (car fp) (make-stage-now (cdr fp)))) (cdr v)))))
         (else #f))))
    (else #f)))

(define (%wb-merge-stage-vals cond-code t-sv e-sv depth)
  (%wb-psds-check-depth depth)
  (let ((tp (%wb-as-psds t-sv))
        (ep (%wb-as-psds e-sv)))
    (cond
      ((and (stage-now? t-sv) (stage-now? e-sv)
            (equal? (stage-now-value t-sv) (stage-now-value e-sv)))
       t-sv)
      ((and tp ep (eq? (vector-ref tp 2) (vector-ref ep 2)))
       (let ((k (vector-ref tp 2))
             (pt (vector-ref tp 3))
             (pe (vector-ref ep 3)))
         (cond
           ((and (eq? k 'record) (eq? (car pt) (car pe)) (%wb-same-keys? (cdr pt) (cdr pe)))
            (make-stage-psds-record
             (car pt)
             (map (lambda (ft fe)
                    (cons (car ft) (%wb-merge-stage-vals cond-code (cdr ft) (cdr fe) (+ depth 1))))
                  (cdr pt) (cdr pe))))
           ((and (eq? k 'env) (%wb-same-keys? pt pe))
            (make-stage-psds-env
             (map (lambda (ft fe)
                    (cons (car ft) (%wb-merge-stage-vals cond-code (cdr ft) (cdr fe) (+ depth 1))))
                  pt pe)))
           ((and (eq? k 'vector) (= (vector-length pt) (vector-length pe)))
            (let ((n (vector-length pt)))
              (make-stage-psds-vector
               (let lp ((i 0) (acc '()))
                 (if (>= i n)
                     (reverse acc)
                     (lp (+ i 1)
                         (cons (%wb-merge-stage-vals cond-code (vector-ref pt i) (vector-ref pe i) (+ depth 1)) acc)))))))
           (else
            (make-stage-later (list 'if cond-code (stage-residual-code t-sv) (stage-residual-code e-sv)))))))
      (else
       (make-stage-later (list 'if cond-code (stage-residual-code t-sv) (stage-residual-code e-sv)))))))

(define (stage-if cond-sv then-thunk else-thunk)
  (if (stage-now? cond-sv)
      (if (stage-now-value cond-sv)
          (then-thunk)
          (else-thunk))
      (let ((t-sv (then-thunk))
            (e-sv (else-thunk)))
        (%wb-merge-stage-vals (stage-residual-code cond-sv) t-sv e-sv 0))))

(define (stage-let var init-sv body-fn)
  (if (stage-now? init-sv)
      (body-fn init-sv)
      (let ((b-sv (body-fn (make-stage-later var))))
        (make-stage-later
         (list 'let (list (list var (stage-residual-code init-sv)))
               (stage-residual-code b-sv))))))

(define (stage-begin expr-svs)
  (let loop ((xs expr-svs) (codes '()) (last-now #f))
    (if (null? xs)
        (cond
          ((null? codes) (if last-now last-now (make-stage-now #f)))
          ((null? (cdr codes)) (make-stage-later (car codes)))
          (else (make-stage-later (cons 'begin (reverse codes)))))
        (let ((cur (car xs)))
          (if (and (stage-now? cur) (pair? (cdr xs)))
              (loop (cdr xs) codes cur)
              (if (stage-now? cur)
                  (if (null? codes)
                      cur
                      (make-stage-later (cons 'begin (reverse (cons (stage-residual-code cur) codes)))))
                  (loop (cdr xs) (cons (stage-residual-code cur) codes) #f)))))))

(define *wb-forbidden-uncollapsed-syms*
  '(eval-dispatch stage-now stage-later %wb-stage
    make-stage-now make-stage-later
    make-stage-psds-record make-stage-psds-vector make-stage-psds-env
    stage-psds-ref stage-psds-residualize
    gfd-lookup-slot assq))

(define (stage-verify-tower-collapse expr)
  (let ((x (if (%wb-stage-val? expr) (stage-residual-code expr) expr)))
    (let walk ((node x) (depth 0))
      (cond
        ((> depth 512) #f)
        ((symbol? node)
         (not (memq node *wb-forbidden-uncollapsed-syms*)))
        ((pair? node)
         (if (eq? (car node) 'quote)
             #t
             (and (walk (car node) (+ depth 1))
                  (walk (cdr node) (+ depth 1)))))
        ((vector? node)
         (let ((n (vector-length node)))
           (let vloop ((i 0))
             (or (= i n)
                 (and (walk (vector-ref node i) (+ depth 1))
                      (vloop (+ i 1)))))))
        (else #t)))))

;;; -----------------------------------------------------------------------
;;; Transactional Stream Sink for Zero-AST CPS Lowering (Issue #1362)
;;; -----------------------------------------------------------------------

(define *wb-stream-max-ops* 65536)
(define *wb-stream-max-rollbacks* 100000)

;; Layout: #(%wb-stream-sink rev-ops op-count rollbacks ast-allocs max-ops max-rollbacks)
(define make-stage-stream-sink
  (case-lambda
    (() (make-stage-stream-sink *wb-stream-max-ops* *wb-stream-max-rollbacks*))
    ((max-ops max-rollbacks)
     (let ((mo (if (and (integer? max-ops) (> max-ops 0)) max-ops *wb-stream-max-ops*))
           (mr (if (and (integer? max-rollbacks) (>= max-rollbacks 0)) max-rollbacks *wb-stream-max-rollbacks*)))
       (vector '%wb-stream-sink '() 0 0 0 mo mr)))))

(define (stage-stream-emit! sink op)
  (let ((cnt (vector-ref sink 2))
        (max-ops (vector-ref sink 5)))
    (if (>= cnt max-ops)
        (error "stage-stream-emit!: op limit exceeded (CWE-400)" 'stream-op-limit)
        (begin
          (vector-set! sink 1 (cons op (vector-ref sink 1)))
          (vector-set! sink 2 (+ cnt 1))
          op))))

(define (stage-stream-mark sink)
  (cons (vector-ref sink 1) (vector-ref sink 2)))

(define (stage-stream-rewind! sink mark)
  (let ((target-ops (cdr mark))
        (cur-ops (vector-ref sink 2)))
    (if (< target-ops cur-ops)
        (let ((cur-rb (vector-ref sink 3))
              (max-rb (vector-ref sink 6)))
          (if (>= cur-rb max-rb)
              (error "stage-stream-rewind!: rollback limit exceeded (CWE-400)" 'stream-rollback-limit)
              (vector-set! sink 3 (+ cur-rb 1)))))
    (vector-set! sink 1 (car mark))
    (vector-set! sink 2 target-ops)
    #t))

(define (stage-stream-finalize sink)
  (reverse (vector-ref sink 1)))

(define (stage-stream-stats sink)
  (list (cons 'ops (vector-ref sink 2))
        (cons 'rollbacks (vector-ref sink 3))
        (cons 'ast-allocs (vector-ref sink 4))))
