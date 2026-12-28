;;; =======================================================================
;;; Proteus Compiler Pass 049: List & Stream Loop Fusion / Deforestation
;;; Extracted from 050_cp0.scm (Issue #1297 / Phase O1)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; List & Stream Loop Fusion / Deforestation Pass (Issue #978 / pass-049)
;;; -----------------------------------------------------------------------

(define *fusion-combinator-names*
  '(map filter fold fold-right for-each iota unfold
    stream-map stream-filter stream-fold stream-unfold
    stream-null? stream-car stream-cdr))

(define *fusion-pure-unary-prims*
  '(car cdr not null? pair? number? integer? fixnum? flonum?
    symbol? boolean? string? vector? zero? positive? negative?
    even? odd? abs string-length vector-length))

(define *fusion-pure-binary-prims*
  '(+ - * cons max min = < > <= >= eq? eqv?))

(define *fusion-side-effect-ops*
  '(set! set-car! set-cdr! vector-set! bytevector-u8-set!
    bytevector-u16-set! bytevector-u32-set! bytevector-u64-set!
    string-set! hashtable-set! hashtable-delete! hashtable-clear!
    hashtable-update! display write newline write-char write-string
    read read-char read-line open-input-file open-output-file
    close-input-port close-output-port delete-file exit
    error raise call/cc %raw-call/cc call-with-current-continuation
    dynamic-wind %with-handler with-exception-handler guard eval load
    gc-collect! gc-minor-collect!))

(define (fusion-unshadowed? sym shadowed)
  (and (symbol? sym) (not (memq sym shadowed))))

(define (fusion-has-side-effect? expr)
  (cond
    ((cp0-has-unsafe-inline-op? expr) #t)
    ((not (pair? expr)) #f)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) #f)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (fusion-has-side-effect? (cadddr expr))
         #f))
    ((and (symbol? (car expr)) (memq (car expr) *fusion-side-effect-ops*)) #t)
    (else
     (or (fusion-has-side-effect? (car expr))
         (fusion-has-side-effect? (cdr expr))))))

(define (fusion-unary-lambda? expr)
  (and (pair? expr)
       (eq? (car expr) 'lambda)
       (pair? (cdr expr))
       (list? (cadr expr))
       (= (length (cadr expr)) 1)
       (symbol? (caadr expr))
       (pair? (cddr expr))
       (null? (cdddr expr))))

(define (fusion-binary-lambda? expr)
  (and (pair? expr)
       (eq? (car expr) 'lambda)
       (pair? (cdr expr))
       (list? (cadr expr))
       (= (length (cadr expr)) 2)
       (symbol? (caadr expr))
       (symbol? (cadadr expr))
       (not (eq? (caadr expr) (cadadr expr)))
       (pair? (cddr expr))
       (null? (cdddr expr))))

(define (fusion-pure-unary? fn shadowed)
  (cond
    ((symbol? fn)
     (and (not (memq fn shadowed))
          (if (memq fn *fusion-pure-unary-prims*) #t #f)))
    ((fusion-unary-lambda? fn)
     (not (fusion-has-side-effect? (caddr fn))))
    (else #f)))

(define (fusion-pure-binary? fn shadowed)
  (cond
    ((symbol? fn)
     (and (not (memq fn shadowed))
          (if (memq fn *fusion-pure-binary-prims*) #t #f)))
    ((fusion-binary-lambda? fn)
     (not (fusion-has-side-effect? (caddr fn))))
    (else #f)))

(define (fusion-apply-unary fn arg)
  (if (fusion-unary-lambda? fn)
      (let ((param (caadr fn))
            (body (caddr fn)))
        (if (symbol? arg)
            (cp0-alpha-rename-expr body (list (cons param arg)))
            (let ((tmp (cp0-fresh-inl-sym 'arg)))
              (list 'let
                    (list (list tmp arg))
                    (cp0-alpha-rename-expr body (list (cons param tmp)))))))
      (list fn arg)))

(define (fusion-apply-binary fn a b)
  (if (fusion-binary-lambda? fn)
      (let ((p1 (caadr fn))
            (p2 (cadadr fn))
            (body (caddr fn)))
        (cond
          ((and (symbol? a) (symbol? b))
           (cp0-alpha-rename-expr body (list (cons p1 a) (cons p2 b))))
          ((symbol? a)
           (let ((t2 (cp0-fresh-inl-sym 'arg2)))
             (list 'let
                   (list (list t2 b))
                   (cp0-alpha-rename-expr body (list (cons p1 a) (cons p2 t2))))))
          ((symbol? b)
           (let ((t1 (cp0-fresh-inl-sym 'arg1)))
             (list 'let
                   (list (list t1 a))
                   (cp0-alpha-rename-expr body (list (cons p1 t1) (cons p2 b))))))
          (else
           (let ((t1 (cp0-fresh-inl-sym 'arg1))
                 (t2 (cp0-fresh-inl-sym 'arg2)))
             (list 'let
                   (list (list t1 a) (list t2 b))
                   (cp0-alpha-rename-expr body (list (cons p1 t1) (cons p2 t2))))))))
      (list fn a b)))

(define (fusion-var-in-closure? var expr)
  (cond
    ((not (pair? expr)) #f)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) #f)
    ((eq? (car expr) '%proof-seal)
     (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
         (fusion-var-in-closure? var (cadddr expr))
         #f))
    ((eq? (car expr) 'lambda)
     (if (cp0-var-free-in? var expr) #t #f))
    ((and (eq? (car expr) 'letrec) (pair? (cdr expr)))
     (if (or (cp0-var-free-in? var (cadr expr))
             (fusion-var-in-closure? var (cddr expr)))
         #t
         #f))
    (else
     (or (fusion-var-in-closure? var (car expr))
         (fusion-var-in-closure? var (cdr expr))))))

(define (fusion-call-match? expr name argc shadowed)
  (and (pair? expr)
       (eq? (car expr) name)
       (fusion-unshadowed? name shadowed)
       (list? expr)
       (= (length expr) (+ argc 1))))

(define (fusion-fusible-producer? expr shadowed)
  (or (fusion-call-match? expr 'map 2 shadowed)
      (fusion-call-match? expr 'filter 2 shadowed)
      (fusion-call-match? expr 'iota 1 shadowed)
      (fusion-call-match? expr 'stream-map 2 shadowed)
      (fusion-call-match? expr 'stream-filter 2 shadowed)))

(define (fusion-stream-ops-unshadowed? shadowed)
  (and (fusion-unshadowed? 'stream-null? shadowed)
       (fusion-unshadowed? 'stream-car shadowed)
       (fusion-unshadowed? 'stream-cdr shadowed)))

(define (fusion-list-ops-unshadowed? shadowed)
  (and (fusion-unshadowed? 'null? shadowed)
       (fusion-unshadowed? 'car shadowed)
       (fusion-unshadowed? 'cdr shadowed)))

(define (fusion-try-rewrite-call expr shadowed)
  (cond
    ;; 1. (map f (map g xs)) -> (map (lambda (x) (f (g x))) xs)
    ((and (fusion-call-match? expr 'map 2 shadowed)
          (fusion-call-match? (caddr expr) 'map 2 shadowed))
     (let ((f (cadr expr))
           (inner (caddr expr)))
       (let ((g (cadr inner))
             (xs (caddr inner)))
         (if (and (fusion-pure-unary? f shadowed)
                  (fusion-pure-unary? g shadowed))
             (let ((x (cp0-fresh-inl-sym 'x)))
               (list 'map
                     (list 'lambda (list x) (fusion-apply-unary f (fusion-apply-unary g x)))
                     xs))
             #f))))
    ;; 2. (filter p (filter q xs)) -> (filter (lambda (x) (if (q x) (p x) #f)) xs)
    ((and (fusion-call-match? expr 'filter 2 shadowed)
          (fusion-call-match? (caddr expr) 'filter 2 shadowed))
     (let ((p (cadr expr))
           (inner (caddr expr)))
       (let ((q (cadr inner))
             (xs (caddr inner)))
         (if (and (fusion-pure-unary? p shadowed)
                  (fusion-pure-unary? q shadowed))
             (let ((x (cp0-fresh-inl-sym 'x)))
               (list 'filter
                     (list 'lambda (list x)
                           (list 'if (fusion-apply-unary q x) (fusion-apply-unary p x) #f))
                     xs))
             #f))))
    ;; 3a0. (fold k z (filter p (map f xs))) -> single zero-alloc tail loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'filter 2 shadowed)
          (fusion-call-match? (caddr (cadddr expr)) 'map 2 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (flt (cadddr expr)))
       (let ((p (cadr flt))
             (mp (caddr flt)))
         (let ((f (cadr mp))
               (xs (caddr mp)))
           (if (and (fusion-pure-binary? k shadowed)
                    (fusion-pure-unary? p shadowed)
                    (fusion-pure-unary? f shadowed))
               (let ((loop-id (cp0-fresh-inl-sym 'floop))
                     (xs-id (cp0-fresh-inl-sym 'xs))
                     (acc-id (cp0-fresh-inl-sym 'acc))
                     (mapped-id (cp0-fresh-inl-sym 'mv)))
                 (list 'letrec
                       (list
                         (list loop-id
                               (list 'lambda (list xs-id acc-id)
                                     (list 'if (list 'null? xs-id)
                                           acc-id
                                           (list 'let (list (list mapped-id (fusion-apply-unary f (list 'car xs-id))))
                                                 (list loop-id
                                                       (list 'cdr xs-id)
                                                       (list 'if (fusion-apply-unary p mapped-id)
                                                             (fusion-apply-binary k mapped-id acc-id)
                                                             acc-id)))))))
                       (list loop-id xs z)))
               #f)))))
    ;; 3a1. (fold k z (map f (iota n))) -> zero-alloc counter loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-unshadowed? '< shadowed)
          (fusion-unshadowed? '+ shadowed)
          (fusion-call-match? (cadddr expr) 'map 2 shadowed)
          (fusion-call-match? (caddr (cadddr expr)) 'iota 1 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (mp (cadddr expr)))
       (let ((f (cadr mp))
             (n-expr (cadr (caddr mp))))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? f shadowed))
             (let ((n-id (cp0-fresh-inl-sym 'n))
                   (loop-id (cp0-fresh-inl-sym 'iloop))
                   (i-id (cp0-fresh-inl-sym 'i))
                   (acc-id (cp0-fresh-inl-sym 'acc)))
               (list 'let (list (list n-id n-expr))
                     (list 'letrec
                           (list
                             (list loop-id
                                   (list 'lambda (list i-id acc-id)
                                         (list 'if (list '< i-id n-id)
                                               (list loop-id
                                                     (list '+ i-id 1)
                                                     (fusion-apply-binary k (fusion-apply-unary f i-id) acc-id))
                                               acc-id))))
                           (list loop-id 0 z))))
             #f))))
    ;; 3a2. (fold k z (filter p (iota n))) -> zero-alloc counter loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-unshadowed? '< shadowed)
          (fusion-unshadowed? '+ shadowed)
          (fusion-call-match? (cadddr expr) 'filter 2 shadowed)
          (fusion-call-match? (caddr (cadddr expr)) 'iota 1 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (flt (cadddr expr)))
       (let ((p (cadr flt))
             (n-expr (cadr (caddr flt))))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? p shadowed))
             (let ((n-id (cp0-fresh-inl-sym 'n))
                   (loop-id (cp0-fresh-inl-sym 'iloop))
                   (i-id (cp0-fresh-inl-sym 'i))
                   (acc-id (cp0-fresh-inl-sym 'acc)))
               (list 'let (list (list n-id n-expr))
                     (list 'letrec
                           (list
                             (list loop-id
                                   (list 'lambda (list i-id acc-id)
                                         (list 'if (list '< i-id n-id)
                                               (list loop-id
                                                     (list '+ i-id 1)
                                                     (list 'if (fusion-apply-unary p i-id)
                                                           (fusion-apply-binary k i-id acc-id)
                                                           acc-id))
                                               acc-id))))
                           (list loop-id 0 z))))
             #f))))
    ;; 3a. (fold k z (map f xs)) -> single tail-recursive letrec loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'map 2 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (prod (cadddr expr)))
       (let ((f (cadr prod))
             (xs (caddr prod)))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? f shadowed))
             (let ((loop-id (cp0-fresh-inl-sym 'floop))
                   (xs-id (cp0-fresh-inl-sym 'xs))
                   (acc-id (cp0-fresh-inl-sym 'acc)))
               (list 'letrec
                     (list
                       (list loop-id
                             (list 'lambda (list xs-id acc-id)
                                   (list 'if (list 'null? xs-id)
                                         acc-id
                                         (list loop-id
                                               (list 'cdr xs-id)
                                               (fusion-apply-binary
                                                 k
                                                 (fusion-apply-unary f (list 'car xs-id))
                                                 acc-id))))))
                     (list loop-id xs z)))
             #f))))
    ;; 3b. (fold k z (filter p xs)) -> single tail-recursive letrec loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'filter 2 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (prod (cadddr expr)))
       (let ((p (cadr prod))
             (xs (caddr prod)))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? p shadowed))
             (let ((loop-id (cp0-fresh-inl-sym 'floop))
                   (xs-id (cp0-fresh-inl-sym 'xs))
                   (acc-id (cp0-fresh-inl-sym 'acc))
                   (elem-id (cp0-fresh-inl-sym 'el)))
               (list 'letrec
                     (list
                       (list loop-id
                             (list 'lambda (list xs-id acc-id)
                                   (list 'if (list 'null? xs-id)
                                         acc-id
                                         (list 'let (list (list elem-id (list 'car xs-id)))
                                               (list loop-id
                                                     (list 'cdr xs-id)
                                                     (list 'if (fusion-apply-unary p elem-id)
                                                           (fusion-apply-binary k elem-id acc-id)
                                                           acc-id)))))))
                     (list loop-id xs z)))
             #f))))
    ;; 3c. (fold k z (iota n)) -> zero-alloc integer counter loop
    ((and (fusion-call-match? expr 'fold 3 shadowed)
          (fusion-unshadowed? '< shadowed)
          (fusion-unshadowed? '+ shadowed)
          (fusion-call-match? (cadddr expr) 'iota 1 shadowed))
     (let ((k (cadr expr))
           (z (caddr expr))
           (prod (cadddr expr)))
       (let ((n-expr (cadr prod)))
         (if (fusion-pure-binary? k shadowed)
             (let ((n-id (cp0-fresh-inl-sym 'n))
                   (loop-id (cp0-fresh-inl-sym 'iloop))
                   (i-id (cp0-fresh-inl-sym 'i))
                   (acc-id (cp0-fresh-inl-sym 'acc)))
               (list 'let (list (list n-id n-expr))
                     (list 'letrec
                           (list
                             (list loop-id
                                   (list 'lambda (list i-id acc-id)
                                         (list 'if (list '< i-id n-id)
                                               (list loop-id
                                                     (list '+ i-id 1)
                                                     (fusion-apply-binary k i-id acc-id))
                                               acc-id))))
                           (list loop-id 0 z))))
             #f))))
    ;; 4a0. (for-each f (filter p (map g xs))) -> direct loop (g & p pure, f arbitrary)
    ((and (fusion-call-match? expr 'for-each 2 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (caddr expr) 'filter 2 shadowed)
          (fusion-call-match? (caddr (caddr expr)) 'map 2 shadowed))
     (let ((f (cadr expr))
           (flt (caddr expr)))
       (let ((p (cadr flt))
             (mp (caddr flt)))
         (let ((g (cadr mp))
               (xs (caddr mp)))
           (if (and (fusion-pure-unary? p shadowed)
                    (fusion-pure-unary? g shadowed))
               (let ((loop-id (cp0-fresh-inl-sym 'feloop))
                     (xs-id (cp0-fresh-inl-sym 'xs))
                     (mapped-id (cp0-fresh-inl-sym 'mv))
                     (fn-expr (if (or (symbol? f) (fusion-unary-lambda? f))
                                  f
                                  #f)))
                 (if fn-expr
                     (list 'letrec
                           (list
                             (list loop-id
                                   (list 'lambda (list xs-id)
                                         (list 'if (list 'null? xs-id)
                                               (list 'if #f #f)
                                               (list 'let (list (list mapped-id (fusion-apply-unary g (list 'car xs-id))))
                                                     (list 'begin
                                                           (list 'if (fusion-apply-unary p mapped-id)
                                                                 (fusion-apply-unary fn-expr mapped-id)
                                                                 (list 'if #f #f))
                                                           (list loop-id (list 'cdr xs-id))))))))
                           (list loop-id xs))
                     (let ((fn-id (cp0-fresh-inl-sym 'fn)))
                       (list 'let (list (list fn-id f))
                             (list 'letrec
                                   (list
                                     (list loop-id
                                           (list 'lambda (list xs-id)
                                                 (list 'if (list 'null? xs-id)
                                                       (list 'if #f #f)
                                                       (list 'let (list (list mapped-id (fusion-apply-unary g (list 'car xs-id))))
                                                             (list 'begin
                                                                   (list 'if (fusion-apply-unary p mapped-id)
                                                                         (list fn-id mapped-id)
                                                                         (list 'if #f #f))
                                                                   (list loop-id (list 'cdr xs-id))))))))
                                   (list loop-id xs))))))
               #f)))))
    ;; 4a. (for-each f (map g xs)) -> direct loop (g pure, f arbitrary)
    ((and (fusion-call-match? expr 'for-each 2 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (caddr expr) 'map 2 shadowed))
     (let ((f (cadr expr))
           (prod (caddr expr)))
       (let ((g (cadr prod))
             (xs (caddr prod)))
         (if (fusion-pure-unary? g shadowed)
             (let ((loop-id (cp0-fresh-inl-sym 'feloop))
                   (xs-id (cp0-fresh-inl-sym 'xs))
                   (fn-expr (if (or (symbol? f) (fusion-unary-lambda? f))
                                f
                                #f)))
               (if fn-expr
                   (list 'letrec
                         (list
                           (list loop-id
                                 (list 'lambda (list xs-id)
                                       (list 'if (list 'null? xs-id)
                                             (list 'if #f #f)
                                             (list 'begin
                                                   (fusion-apply-unary fn-expr (fusion-apply-unary g (list 'car xs-id)))
                                                   (list loop-id (list 'cdr xs-id)))))))
                         (list loop-id xs))
                   (let ((fn-id (cp0-fresh-inl-sym 'fn)))
                     (list 'let (list (list fn-id f))
                           (list 'letrec
                                 (list
                                   (list loop-id
                                         (list 'lambda (list xs-id)
                                               (list 'if (list 'null? xs-id)
                                                     (list 'if #f #f)
                                                     (list 'begin
                                                           (list fn-id (fusion-apply-unary g (list 'car xs-id)))
                                                           (list loop-id (list 'cdr xs-id)))))))
                                 (list loop-id xs))))))
             #f))))
    ;; 4b. (for-each f (filter p xs)) -> direct loop (p pure, f arbitrary)
    ((and (fusion-call-match? expr 'for-each 2 shadowed)
          (fusion-list-ops-unshadowed? shadowed)
          (fusion-call-match? (caddr expr) 'filter 2 shadowed))
     (let ((f (cadr expr))
           (prod (caddr expr)))
       (let ((p (cadr prod))
             (xs (caddr prod)))
         (if (fusion-pure-unary? p shadowed)
             (let ((loop-id (cp0-fresh-inl-sym 'feloop))
                   (xs-id (cp0-fresh-inl-sym 'xs))
                   (elem-id (cp0-fresh-inl-sym 'el))
                   (fn-expr (if (or (symbol? f) (fusion-unary-lambda? f))
                                f
                                #f)))
               (if fn-expr
                   (list 'letrec
                         (list
                           (list loop-id
                                 (list 'lambda (list xs-id)
                                       (list 'if (list 'null? xs-id)
                                             (list 'if #f #f)
                                             (list 'let (list (list elem-id (list 'car xs-id)))
                                                   (list 'begin
                                                         (list 'if (fusion-apply-unary p elem-id)
                                                               (fusion-apply-unary fn-expr elem-id)
                                                               (list 'if #f #f))
                                                         (list loop-id (list 'cdr xs-id))))))))
                         (list loop-id xs))
                   (let ((fn-id (cp0-fresh-inl-sym 'fn)))
                     (list 'let (list (list fn-id f))
                           (list 'letrec
                                 (list
                                   (list loop-id
                                         (list 'lambda (list xs-id)
                                               (list 'if (list 'null? xs-id)
                                                     (list 'if #f #f)
                                                     (list 'let (list (list elem-id (list 'car xs-id)))
                                                           (list 'begin
                                                                 (list 'if (fusion-apply-unary p elem-id)
                                                                       (list fn-id elem-id)
                                                                       (list 'if #f #f))
                                                                 (list loop-id (list 'cdr xs-id))))))))
                                 (list loop-id xs))))))
             #f))))
    ;; 5a. (stream-map f (stream-map g s)) -> (stream-map (lambda (x) (f (g x))) s)
    ((and (fusion-call-match? expr 'stream-map 2 shadowed)
          (fusion-call-match? (caddr expr) 'stream-map 2 shadowed))
     (let ((f (cadr expr))
           (inner (caddr expr)))
       (let ((g (cadr inner))
             (s (caddr inner)))
         (if (and (fusion-pure-unary? f shadowed)
                  (fusion-pure-unary? g shadowed))
             (let ((x (cp0-fresh-inl-sym 'sx)))
               (list 'stream-map
                     (list 'lambda (list x) (fusion-apply-unary f (fusion-apply-unary g x)))
                     s))
             #f))))
    ;; 5b. (stream-filter p (stream-filter q s)) -> (stream-filter (lambda (x) (if (q x) (p x) #f)) s)
    ((and (fusion-call-match? expr 'stream-filter 2 shadowed)
          (fusion-call-match? (caddr expr) 'stream-filter 2 shadowed))
     (let ((p (cadr expr))
           (inner (caddr expr)))
       (let ((q (cadr inner))
             (s (caddr inner)))
         (if (and (fusion-pure-unary? p shadowed)
                  (fusion-pure-unary? q shadowed))
             (let ((x (cp0-fresh-inl-sym 'sx)))
               (list 'stream-filter
                     (list 'lambda (list x)
                           (list 'if (fusion-apply-unary q x) (fusion-apply-unary p x) #f))
                     s))
             #f))))
    ;; 5c0. (stream-fold k base (stream-filter p (stream-map f s))) -> demand-driven pull loop
    ((and (fusion-call-match? expr 'stream-fold 3 shadowed)
          (fusion-stream-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'stream-filter 2 shadowed)
          (fusion-call-match? (caddr (cadddr expr)) 'stream-map 2 shadowed))
     (let ((k (cadr expr))
           (base (caddr expr))
           (flt (cadddr expr)))
       (let ((p (cadr flt))
             (mp (caddr flt)))
         (let ((f (cadr mp))
               (s (caddr mp)))
           (if (and (fusion-pure-binary? k shadowed)
                    (fusion-pure-unary? p shadowed)
                    (fusion-pure-unary? f shadowed))
               (let ((loop-id (cp0-fresh-inl-sym 'sloop))
                     (s-id (cp0-fresh-inl-sym 's))
                     (acc-id (cp0-fresh-inl-sym 'acc))
                     (mapped-id (cp0-fresh-inl-sym 'mv)))
                 (list 'letrec
                       (list
                         (list loop-id
                               (list 'lambda (list s-id acc-id)
                                     (list 'if (list 'stream-null? s-id)
                                           acc-id
                                           (list 'let (list (list mapped-id (fusion-apply-unary f (list 'stream-car s-id))))
                                                 (list loop-id
                                                       (list 'stream-cdr s-id)
                                                       (list 'if (fusion-apply-unary p mapped-id)
                                                             (fusion-apply-binary k acc-id mapped-id)
                                                             acc-id)))))))
                       (list loop-id s base)))
               #f)))))
    ;; 5c. (stream-fold k base (stream-map f s)) -> pull loop calling (k acc (f (stream-car s)))
    ((and (fusion-call-match? expr 'stream-fold 3 shadowed)
          (fusion-stream-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'stream-map 2 shadowed))
     (let ((k (cadr expr))
           (base (caddr expr))
           (prod (cadddr expr)))
       (let ((f (cadr prod))
             (s (caddr prod)))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? f shadowed))
             (let ((loop-id (cp0-fresh-inl-sym 'sloop))
                   (s-id (cp0-fresh-inl-sym 's))
                   (acc-id (cp0-fresh-inl-sym 'acc)))
               (list 'letrec
                     (list
                       (list loop-id
                             (list 'lambda (list s-id acc-id)
                                   (list 'if (list 'stream-null? s-id)
                                         acc-id
                                         (list loop-id
                                               (list 'stream-cdr s-id)
                                               (fusion-apply-binary
                                                 k
                                                 acc-id
                                                 (fusion-apply-unary f (list 'stream-car s-id))))))))
                     (list loop-id s base)))
             #f))))
    ;; 5d. (stream-fold k base (stream-filter p s)) -> pull loop calling (k acc el) when (p el)
    ((and (fusion-call-match? expr 'stream-fold 3 shadowed)
          (fusion-stream-ops-unshadowed? shadowed)
          (fusion-call-match? (cadddr expr) 'stream-filter 2 shadowed))
     (let ((k (cadr expr))
           (base (caddr expr))
           (prod (cadddr expr)))
       (let ((p (cadr prod))
             (s (caddr prod)))
         (if (and (fusion-pure-binary? k shadowed)
                  (fusion-pure-unary? p shadowed))
             (let ((loop-id (cp0-fresh-inl-sym 'sloop))
                   (s-id (cp0-fresh-inl-sym 's))
                   (acc-id (cp0-fresh-inl-sym 'acc))
                   (elem-id (cp0-fresh-inl-sym 'el)))
               (list 'letrec
                     (list
                       (list loop-id
                             (list 'lambda (list s-id acc-id)
                                   (list 'if (list 'stream-null? s-id)
                                         acc-id
                                         (list 'let (list (list elem-id (list 'stream-car s-id)))
                                               (list loop-id
                                                     (list 'stream-cdr s-id)
                                                     (list 'if (fusion-apply-unary p elem-id)
                                                           (fusion-apply-binary k acc-id elem-id)
                                                           acc-id)))))))
                     (list loop-id s base)))
             #f))))
    (else #f)))

(define (fusion-rewrite-bounded expr shadowed depth)
  (if (<= depth 0)
      expr
      (let ((next (fusion-try-rewrite-call expr shadowed)))
        (if next
            (fusion-rewrite-bounded next shadowed (- depth 1))
            expr))))

(define (fusion-count-combinators expr)
  (cond
    ((not (pair? expr)) 0)
    ((or (eq? (car expr) 'quote) (eq? (car expr) 'declare)) 0)
    ((and (symbol? (car expr))
          (memq (car expr) '(map filter fold fold-right for-each iota unfold stream-map stream-filter stream-fold stream-unfold)))
     (+ 1 (+ (fusion-count-combinators (car expr))
             (fusion-count-combinators (cdr expr)))))
    (else
     (+ (fusion-count-combinators (car expr))
        (fusion-count-combinators (cdr expr))))))

(define (fusion-walk-list es shadowed)
  (cp0-map-preserve-eq (lambda (e) (fusion-walk-expr e shadowed)) es))

(define (fusion-collect-program-shadows defs body)
  (let ((mutated (cp0-collect-set!-vars body (cp0-collect-set!-vars defs '()))))
    (let loop ((ds defs) (acc mutated))
      (if (null? ds)
          acc
          (let ((d (car ds)))
            (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (symbol? (cadr d)))
                (let ((name (cadr d)))
                  (loop (cdr ds) (if (memq name acc) acc (cons name acc))))
                (loop (cdr ds) acc)))))))

(define (fusion-walk-expr expr shadowed)
  (if (or (not (pair? expr)) (const? expr))
      expr
      (let ((head (car expr)))
        (cond
          ((or (eq? head 'quote) (eq? head 'declare)) expr)
          ((eq? head '%proof-seal)
           (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
               (let* ((inner (cadddr expr))
                      (ninner (fusion-walk-expr inner shadowed)))
                 (if (eq? ninner inner)
                     expr
                     (list '%proof-seal (cadr expr) (caddr expr) ninner)))
               expr))
          ((and (eq? head '%program) (pair? (cdr expr)) (pair? (cddr expr)))
           (let* ((defs (cadr expr))
                  (main-body (caddr expr))
                  (top-shadow (append (fusion-collect-program-shadows defs main-body) shadowed))
                  (new-defs
                   (cp0-map-preserve-eq
                     (lambda (d)
                       (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)))
                           (let* ((rhs (caddr d))
                                  (nrhs (fusion-walk-expr rhs top-shadow)))
                             (if (eq? nrhs rhs) d (list 'define (cadr d) nrhs)))
                           (fusion-walk-expr d top-shadow)))
                     defs))
                  (new-main (fusion-walk-expr main-body top-shadow)))
             (if (and (eq? new-defs defs) (eq? new-main main-body))
                 expr
                 (list '%program new-defs new-main))))
          ((and (eq? head 'lambda) (pair? (cdr expr)))
           (let* ((formals (cadr expr))
                  (bodies (cddr expr))
                  (inner-shadow (append (cp0-lambda-formal-syms formals) shadowed))
                  (new-bodies (fusion-walk-list bodies inner-shadow)))
             (if (eq? new-bodies bodies)
                 expr
                 (cons 'lambda (cons formals new-bodies)))))
          ((and (eq? head 'let) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
           (let* ((bindings (cadr expr))
                  (bodies (cddr expr))
                  (new-bindings
                   (cp0-map-preserve-eq
                     (lambda (b)
                       (let ((nrhs (fusion-walk-expr (cadr b) shadowed)))
                         (if (eq? nrhs (cadr b)) b (list (car b) nrhs))))
                     bindings))
                  (bound-vars (map car* bindings))
                  (inner-shadow (append bound-vars shadowed))
                  (new-bodies (fusion-walk-list bodies inner-shadow)))
             ;; Linear let-bound producer fusion (single binding & single body, linear non-escaping use)
             ;; Check against raw body (alpha-renamed) so multi-stage nested let pipelines fuse end-to-end
             ;; ONLY when inlining strictly reduces combinator count.
             (let ((fused-let
                    (if (and (= (length new-bindings) 1)
                             (= (length bodies) 1)
                             (symbol? (caar new-bindings)))
                        (let* ((bvar (caar new-bindings))
                               (brhs (cadar new-bindings))
                               (raw-body (car bodies))
                               (already-body (car new-bodies)))
                          (if (and (fusion-fusible-producer? brhs shadowed)
                                   (= (cp0-count-var-occurrences bvar raw-body) 1)
                                   (not (memq bvar (cp0-collect-set!-vars raw-body '())))
                                   (not (fusion-var-in-closure? bvar raw-body)))
                              (let* ((renamed-body (cp0-alpha-rename-expr raw-body '()))
                                     (inlined (cp0-subst-expr renamed-body (list (cons bvar brhs))))
                                     (rewritten (fusion-walk-expr inlined shadowed))
                                     (before-cnt (+ (fusion-count-combinators brhs)
                                                    (fusion-count-combinators already-body)))
                                     (after-cnt (fusion-count-combinators rewritten)))
                                (if (< after-cnt before-cnt)
                                    rewritten
                                    #f))
                              #f))
                        #f)))
               (cond
                 (fused-let fused-let)
                 ((and (eq? new-bindings bindings) (eq? new-bodies bodies)) expr)
                 (else (cons 'let (cons new-bindings new-bodies)))))))
          ((and (eq? head 'letrec) (pair? (cdr expr)) (list? (cadr expr)) (pair? (cddr expr)))
           (let* ((bindings (cadr expr))
                  (bodies (cddr expr))
                  (bound-vars (map car* bindings))
                  (inner-shadow (append bound-vars shadowed))
                  (new-bindings
                   (cp0-map-preserve-eq
                     (lambda (b)
                       (let ((nrhs (fusion-walk-expr (cadr b) inner-shadow)))
                         (if (eq? nrhs (cadr b)) b (list (car b) nrhs))))
                     bindings))
                  (new-bodies (fusion-walk-list bodies inner-shadow)))
             (if (and (eq? new-bindings bindings) (eq? new-bodies bodies))
                 expr
                 (cons 'letrec (cons new-bindings new-bodies)))))
          ((and (eq? head 'set!) (pair? (cdr expr)) (pair? (cddr expr)))
           (let ((nval (fusion-walk-expr (caddr expr) shadowed)))
             (if (eq? nval (caddr expr))
                 expr
                 (list 'set! (cadr expr) nval))))
          ((memq head '(if begin))
           (let ((new-rest (fusion-walk-list (cdr expr) shadowed)))
             (if (eq? new-rest (cdr expr))
                 expr
                 (cons head new-rest))))
          (else
           (let* ((new-op (if (symbol? head) head (fusion-walk-expr head shadowed)))
                  (new-args (fusion-walk-list (cdr expr) shadowed))
                  (rebuilt (if (and (eq? new-op head) (eq? new-args (cdr expr)))
                               expr
                               (cons new-op new-args))))
             (fusion-rewrite-bounded rebuilt shadowed 4)))))))

(define (loop-fusion-optimize form)
  (if (or (not (pair? form)) (const? form))
      form
      (fusion-walk-expr form '())))

;;; -----------------------------------------------------------------------
;;; Declarative Loop Fusion Picopass Rules (Issue #1297 / Phase O1)
;;; Registered in *nanopass-rules* for inspection & auto-bisect-picopasses
;;; -----------------------------------------------------------------------
;; Preserve *symbol-counter* across interpreter-mode DSL macro expansion (zero-diff invariant).
(define *o1-sym-save-049* (car *symbol-counter*))

(define-picopass rule-fusion-map-map
  :reads '(map) :writes '(map)
  (Expr
    ((map ,f (map ,g ,xs))
     (guard (and (fusion-pure-unary? f '()) (fusion-pure-unary? g '())))
     (list 'map (list 'lambda (list '__fx) (list f (list g '__fx))) xs))))

(define-picopass rule-fusion-map-filter
  :reads '(map filter) :writes '(map filter)
  (Expr
    ((map ,f (filter ,p ,xs))
     (guard (and (fusion-pure-unary? f '()) (fusion-pure-unary? p '())))
     (list 'map f (list 'filter p xs)))))

(define-picopass rule-fusion-fold-map
  :reads '(fold map) :writes '(fold)
  (Expr
    ((fold ,k ,init (map ,f ,xs))
     (guard (and (fusion-pure-binary? k '()) (fusion-pure-unary? f '())))
     (list 'fold
           (list 'lambda (list '__fx '__facc) (list k (list f '__fx) '__facc))
           init
           xs))))

(define-picopass rule-fusion-fold-iota
  :reads '(fold iota) :writes '(fold)
  (Expr
    ((fold ,k ,init (iota ,n))
     (guard (fusion-pure-binary? k '()))
     (list 'let '__floop (list (list '__fi 0) (list '__facc init))
           (list 'if (list '>= '__fi n) '__facc
                 (list '__floop (list '+ '__fi 1) (list k '__fi '__facc)))))))

(define-picopass rule-fusion-stream-map-map
  :reads '(stream-map) :writes '(stream-map)
  (Expr
    ((stream-map ,f (stream-map ,g ,xs))
     (guard (and (fusion-pure-unary? f '()) (fusion-pure-unary? g '())))
     (list 'stream-map (list 'lambda (list '__fx) (list f (list g '__fx))) xs))))

(set-car! *symbol-counter* *o1-sym-save-049*)
