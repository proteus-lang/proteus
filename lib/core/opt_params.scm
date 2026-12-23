;;; =======================================================================
;;; Proteus Standard Library: Optional Positional & Named Parameters (SRFI 89)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Absent Sentinel (distinguishes omitted args from explicit #f or '())

(define *srfi89-absent* (cons '%srfi89-absent '()))

(define (%srfi89-absent? x)
  (eq? x *srfi89-absent*))

;; §2 Runtime Argument Parser (fixed 6-arg ABI for AOT register safety)

(define (%srfi89-find-kw-index kw kws)
  (let loop ((xs kws) (idx 0))
    (cond
      ((null? xs) #f)
      ((eq? kw (car xs)) idx)
      (else (loop (cdr xs) (+ idx 1))))))

(define (%srfi89-parse-named! rem res base-idx named-kws)
  (let loop ((r rem))
    (if (and (pair? r) (keyword? (car r)))
        (let ((kw (car r))
              (tail (cdr r)))
          (if (not (pair? tail))
              (error "lambda*: keyword argument missing value" (keyword->string kw)))
          (let ((kidx (%srfi89-find-kw-index kw named-kws)))
            (if (not kidx)
                (error "lambda*: unknown keyword argument" (keyword->string kw)))
            (let ((slot (+ base-idx kidx)))
              (if (not (%srfi89-absent? (vector-ref res slot)))
                  (error "lambda*: duplicate keyword argument" (keyword->string kw)))
              (vector-set! res slot (car tail))
              (loop (cdr tail)))))
        r)))

(define (%srfi89-consume-req-pos! rem res base-idx n-req)
  (let loop ((r rem) (i 0))
    (if (= i n-req)
        r
        (if (not (pair? r))
            (error "lambda*: missing required positional argument")
            (begin
              (vector-set! res (+ base-idx i) (car r))
              (loop (cdr r) (+ i 1)))))))

(define (%srfi89-consume-opt-pos! rem res base-idx n-opt stop-on-kw?)
  (let loop ((r rem) (i 0))
    (if (or (= i n-opt)
            (not (pair? r))
            (and stop-on-kw? (keyword? (car r))))
        r
        (begin
          (vector-set! res (+ base-idx i) (car r))
          (loop (cdr r) (+ i 1))))))

(define (%srfi89-parse-args args n-req-pos n-opt-pos named-kws pos-first? has-rest?)
  (let* ((n-named (length named-kws))
         (n-pos (+ n-req-pos n-opt-pos))
         (total (+ (+ n-pos n-named) (if has-rest? 1 0)))
         (res (make-vector total))
         (rem args))
    (let init ((i 0))
      (if (< i total)
          (begin
            (vector-set! res i *srfi89-absent*)
            (init (+ i 1)))))
    (if pos-first?
        (begin
          (set! rem (%srfi89-consume-req-pos! rem res 0 n-req-pos))
          (set! rem (%srfi89-consume-opt-pos! rem res n-req-pos n-opt-pos (pair? named-kws)))
          (if (pair? named-kws)
              (set! rem (%srfi89-parse-named! rem res n-pos named-kws))))
        (begin
          (if (pair? named-kws)
              (set! rem (%srfi89-parse-named! rem res 0 named-kws)))
          (set! rem (%srfi89-consume-req-pos! rem res n-named n-req-pos))
          (set! rem (%srfi89-consume-opt-pos! rem res (+ n-named n-req-pos) n-opt-pos #f))))
    (if has-rest?
        (vector-set! res (+ n-pos n-named) rem)
        (if (pair? rem)
            (error "lambda*: too many arguments" rem)))
    res))

;; §3 SSOT Formals Validator & Expander (lambda* / define*)

(define (%srfi89-parse-one-spec spec)
  (cond
    ((symbol? spec)
     (list 'req-pos spec))
    ((pair? spec)
     (cond
       ((keyword? (car spec))
        (let ((rest (cdr spec)))
          (cond
            ((and (pair? rest) (symbol? (car rest)) (null? (cdr rest)))
             (list 'req-named (car spec) (car rest)))
            ((and (pair? rest) (symbol? (car rest))
                  (pair? (cdr rest)) (null? (cddr rest)))
             (list 'opt-named (car spec) (car rest) (cadr rest)))
            (else
             (error "lambda*: malformed named parameter specification" spec)))))
       ((and (symbol? (car spec)) (pair? (cdr spec)) (null? (cddr spec)))
        (list 'opt-pos (car spec) (cadr spec)))
       (else
        (error "lambda*: malformed parameter specification" spec))))
    (else
     (error "lambda*: invalid parameter specification" spec))))

(define (%srfi89-check-dup-var! var seen-vars)
  (if (memq var seen-vars)
      (error "lambda*: duplicate parameter name" var))
  (cons var seen-vars))

(define (%srfi89-check-dup-kw! kw seen-kws)
  (if (memq kw seen-kws)
      (error "lambda*: duplicate keyword parameter" (keyword->string kw)))
  (cons kw seen-kws))

(define (%srfi89-parse-formals formals)
  (let loop ((rem formals)
             (state 'start)
             (pos-first? #t)
             (pos-first-set? #f)
             (n-req-pos 0)
             (n-opt-pos 0)
             (seen-vars '())
             (seen-kws '())
             (rev-descs '())
             (rev-kws '()))
    (cond
      ((null? rem)
       (list (reverse rev-descs)
             (reverse rev-kws)
             n-req-pos
             n-opt-pos
             pos-first?
             #f))
      ((symbol? rem)
       (let ((sv (%srfi89-check-dup-var! rem seen-vars)))
         (list (reverse rev-descs)
               (reverse rev-kws)
               n-req-pos
               n-opt-pos
               pos-first?
               rem)))
      ((pair? rem)
       (let* ((desc (%srfi89-parse-one-spec (car rem)))
              (kind (car desc)))
         (cond
           ((eq? kind 'req-pos)
            (let ((var (cadr desc)))
              (cond
                ((or (eq? state 'start) (eq? state 'req-pos))
                 (loop (cdr rem) 'req-pos #t #t (+ n-req-pos 1) n-opt-pos
                       (%srfi89-check-dup-var! var seen-vars) seen-kws
                       (cons desc rev-descs) rev-kws))
                ((or (eq? state 'named) (eq? state 'req-pos-after-named))
                 (if (and pos-first-set? pos-first?)
                     (error "lambda*: positional parameter cannot follow named parameter after positional section" (car rem))
                     (loop (cdr rem) 'req-pos-after-named #f #t (+ n-req-pos 1) n-opt-pos
                           (%srfi89-check-dup-var! var seen-vars) seen-kws
                           (cons desc rev-descs) rev-kws)))
                (else
                 (error "lambda*: required positional parameter cannot follow optional positional parameter" (car rem))))))
           ((eq? kind 'opt-pos)
            (let ((var (cadr desc)))
              (cond
                ((or (eq? state 'start) (eq? state 'req-pos) (eq? state 'opt-pos))
                 (loop (cdr rem) 'opt-pos #t #t n-req-pos (+ n-opt-pos 1)
                       (%srfi89-check-dup-var! var seen-vars) seen-kws
                       (cons desc rev-descs) rev-kws))
                ((or (eq? state 'named) (eq? state 'req-pos-after-named) (eq? state 'opt-pos-after-named))
                 (if (and pos-first-set? pos-first?)
                     (error "lambda*: positional parameter cannot follow named parameter after positional section" (car rem))
                     (loop (cdr rem) 'opt-pos-after-named #f #t n-req-pos (+ n-opt-pos 1)
                           (%srfi89-check-dup-var! var seen-vars) seen-kws
                           (cons desc rev-descs) rev-kws)))
                (else
                 (error "lambda*: invalid optional positional parameter placement" (car rem))))))
           (else
            ;; req-named or opt-named
            (let ((kw (cadr desc))
                  (var (caddr desc)))
              (cond
                ((or (eq? state 'start) (eq? state 'req-pos) (eq? state 'opt-pos) (eq? state 'named))
                 (let ((pf (if pos-first-set? pos-first? #f))
                       (pfs #t))
                   (loop (cdr rem) 'named pf pfs n-req-pos n-opt-pos
                         (%srfi89-check-dup-var! var seen-vars)
                         (%srfi89-check-dup-kw! kw seen-kws)
                         (cons desc rev-descs)
                         (cons kw rev-kws))))
                (else
                 (error "lambda*: named parameters must form a single contiguous section" (car rem)))))))))
      (else
       (error "lambda*: malformed formal parameter list" formals)))))

(define (%srfi89-build-kw-list-expr kws)
  (if (null? kws)
      (list 'quote '())
      (cons 'list
            (map (lambda (kw) (list 'string->keyword (keyword->string kw))) kws))))

(define (%srfi89-build-bindings descs rest-var has-rest?)
  (let loop ((ds descs) (idx 0) (rev '()))
    (if (null? ds)
        (if has-rest?
            (reverse (cons (list rest-var (list 'vector-ref '%srfi89-v idx)) rev))
            (reverse rev))
        (let* ((desc (car ds))
               (kind (car desc))
               (slot-ref (list 'vector-ref '%srfi89-v idx))
               (binding
                (cond
                  ((eq? kind 'req-pos)
                   (list (cadr desc) slot-ref))
                  ((eq? kind 'opt-pos)
                   (list (cadr desc)
                         (list 'let (list (list '%srfi89-t slot-ref))
                               (list 'if (list '%srfi89-absent? '%srfi89-t)
                                     (caddr desc)
                                     '%srfi89-t))))
                  ((eq? kind 'req-named)
                   (let ((kw (cadr desc))
                         (var (caddr desc)))
                     (list var
                           (list 'let (list (list '%srfi89-t slot-ref))
                                 (list 'if (list '%srfi89-absent? '%srfi89-t)
                                       (list 'error "lambda*: missing required keyword argument"
                                             (keyword->string kw))
                                       '%srfi89-t)))))
                  (else
                   ;; opt-named
                   (list (caddr desc)
                         (list 'let (list (list '%srfi89-t slot-ref))
                               (list 'if (list '%srfi89-absent? '%srfi89-t)
                                     (cadddr desc)
                                     '%srfi89-t)))))))
          (loop (cdr ds) (+ idx 1) (cons binding rev))))))

(define (%srfi89-expand-lambda* expr)
  (if (not (and (pair? (cdr expr)) (pair? (cddr expr))))
      (error "lambda*: malformed lambda*" expr))
  (let ((formals (cadr expr))
        (body (cddr expr)))
    (cond
      ((symbol? formals)
       (cons 'lambda (cons formals body)))
      ((null? formals)
       (cons 'lambda (cons '() body)))
      (else
       (let* ((parsed (%srfi89-parse-formals formals))
              (descs (car parsed))
              (kws (cadr parsed))
              (n-req-pos (caddr parsed))
              (n-opt-pos (cadddr parsed))
              (rest-tail (cddddr parsed))
              (pos-first? (car rest-tail))
              (rest-var (cadr rest-tail))
              (has-rest? (if rest-var #t #f)))
         (if (and (= n-opt-pos 0) (null? kws) (not has-rest?))
             (cons 'lambda
                   (cons (map (lambda (d) (cadr d)) descs)
                         body))
             (let ((kw-expr (%srfi89-build-kw-list-expr kws))
                   (bindings (%srfi89-build-bindings descs rest-var has-rest?)))
               (list 'lambda '%srfi89-args
                     (list 'let
                           (list (list '%srfi89-v
                                       (list '%srfi89-parse-args
                                             '%srfi89-args
                                             n-req-pos
                                             n-opt-pos
                                             kw-expr
                                             pos-first?
                                             has-rest?)))
                           (cons 'let* (cons bindings body)))))))))))

(define (%srfi89-expand-define* expr)
  (if (not (and (pair? (cdr expr)) (pair? (cddr expr))))
      (error "define*: malformed define*" expr))
  (let ((target (cadr expr))
        (body (cddr expr)))
    (cond
      ((symbol? target)
       (if (not (null? (cdr body)))
           (error "define*: malformed variable definition" expr))
       (list 'define target (car body)))
      ((pair? target)
       (let ((head (car target))
             (formals (cdr target)))
         (cond
           ((pair? head)
            (%srfi89-expand-define*
             (list 'define* head (cons 'lambda* (cons formals body)))))
           ((symbol? head)
            (list 'define head (cons 'lambda* (cons formals body))))
           (else
            (error "define*: invalid definition target" expr)))))
      (else
       (error "define*: invalid definition target" expr)))))
