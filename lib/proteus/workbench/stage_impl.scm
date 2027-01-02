;;; =======================================================================
;;; Proteus Language Workbench: (proteus workbench stage) Implementation
;;; Stage-Polymorphic Now / Later Primitives & Tower Collapse Verifier
;;; Conforms to DSN-33-21, DSN-33-25 §2.2 & Issue #1134
;;; =======================================================================

;; Stage value tags:
;;   Now value  : #(%wb-stage now <val>)
;;   Later value: #(%wb-stage later <residual-expr>)

(define (make-stage-now val)
  (vector '%wb-stage 'now val))

(define (make-stage-later expr)
  (vector '%wb-stage 'later expr))

(define (%wb-stage-val? x)
  (and (vector? x)
       (= (vector-length x) 3)
       (eq? (vector-ref x 0) '%wb-stage)))

(define (stage-now? x)
  (and (%wb-stage-val? x) (eq? (vector-ref x 1) 'now)))

(define (stage-later? x)
  (and (%wb-stage-val? x) (eq? (vector-ref x 1) 'later)))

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

(define (stage-if cond-sv then-thunk else-thunk)
  (if (stage-now? cond-sv)
      (if (stage-now-value cond-sv)
          (then-thunk)
          (else-thunk))
      (let ((t-sv (then-thunk))
            (e-sv (else-thunk)))
        (make-stage-later (list 'if
                                (stage-residual-code cond-sv)
                                (stage-residual-code t-sv)
                                (stage-residual-code e-sv))))))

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
  '(eval-dispatch stage-now stage-later make-stage-now make-stage-later gfd-lookup-slot assq))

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
