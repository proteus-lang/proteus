;;; =======================================================================
;;; Proteus Proof Library: Pure Functional Tactic Engine
;;; Conforms to DSN-33-11, DSN-33-21 & Issue #994
;;; =======================================================================
;;; Supports:
;;;   - unfold / (unfold fn)
;;;   - simp-arithmetic / omega-diff / omega-lia / assumption / reflexivity
;;;   - split-if / (cases pred)
;;;   - rewrite / (rewrite thm) / (rewrite <- thm)
;;;   - (induct-list var) / (induct-nat var)
;;;   - bv-decide (via registered LRAT-verified bv_solver hook)
;;; Enforces *proof-max-tactic-steps*, *proof-lia-max-vars*,
;;; *proof-lia-max-constraints*, *proof-bv-max-vars* (CWE-400 Fail-Closed).
;;; Zero local set!, strictly 2-arg arithmetic, no Gauche branches.
;;; =======================================================================

(define *proof-lia-max-vars* 16)
(define *proof-lia-max-constraints* 64)
(define *proof-bv-max-vars* 8)
(define *proof-bv-decide-hook* (cons #f '()))

(define (proof-register-bv-decide-hook! proc)
  (if (procedure? proc)
      (begin
        (set-car! *proof-bv-decide-hook* proc)
        #t)
      #f))

(define *proof-tactic-gensym-counter* (cons 0 '()))

(define (proof-tactic-gensym prefix)
  (let ((n (car *proof-tactic-gensym-counter*)))
    (set-car! *proof-tactic-gensym-counter* (+ n 1))
    (string->symbol (string-append prefix (number->string n)))))

(define (proof-make-goal hyps target)
  (list 'goal hyps target))

(define (proof-goal-hyps g) (cadr g))
(define (proof-goal-target g) (caddr g))

(define (proof-make-state goals fn-defs thm-env)
  (list 'proof-state goals fn-defs thm-env (cons 0 '())))

(define (proof-state-goals s) (cadr s))
(define (proof-state-fn-defs s) (caddr s))
(define (proof-state-thm-env s) (cadddr s))
(define (proof-state-step-box s) (car (cddddr s)))

(define (proof-state-with-goals s new-goals)
  (list 'proof-state
        new-goals
        (proof-state-fn-defs s)
        (proof-state-thm-env s)
        (proof-state-step-box s)))

(define (proof-tactic-tick! state)
  (let* ((box (proof-state-step-box state))
         (next (+ (car box) 1)))
    (set-car! box next)
    (<= next *proof-max-tactic-steps*)))

;;; -----------------------------------------------------------------------
;;; 1. Capture-Avoiding Substitution & Structural Matching
;;; -----------------------------------------------------------------------

(define (proof-subst-expr expr env)
  (cond
    ((symbol? expr)
     (let ((p (assq expr env)))
       (if p (cdr p) expr)))
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    ((and (eq? (car expr) 'let) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((bs (cadr expr))
            (new-bs (map (lambda (b)
                           (list (car b) (proof-subst-expr (cadr b) env)))
                         bs))
            (shadow-env (let loop ((xs bs) (e env))
                          (if (null? xs)
                              e
                              (loop (cdr xs)
                                    (let filter-v ((rest e) (acc '()))
                                      (if (null? rest)
                                          (reverse acc)
                                          (if (eq? (caar rest) (caar xs))
                                              (filter-v (cdr rest) acc)
                                              (filter-v (cdr rest) (cons (car rest) acc))))))))))
       (cons 'let
             (cons new-bs
                   (map (lambda (e) (proof-subst-expr e shadow-env)) (cddr expr))))))
    ((and (eq? (car expr) 'lambda) (pair? (cdr expr)) (list? (cadr expr)))
     (let* ((params (cadr expr))
            (shadow-env (let filter-v ((rest env) (acc '()))
                          (if (null? rest)
                              (reverse acc)
                              (if (memq (caar rest) params)
                                  (filter-v (cdr rest) acc)
                                  (filter-v (cdr rest) (cons (car rest) acc)))))))
       (cons 'lambda
             (cons params
                   (map (lambda (e) (proof-subst-expr e shadow-env)) (cddr expr))))))
    (else
     (cons (proof-subst-expr (car expr) env)
           (proof-subst-expr (cdr expr) env)))))

(define (proof-match-pattern pat expr qvars env)
  (cond
    ((and (symbol? pat) (memq pat qvars))
     (let ((bound (assq pat env)))
       (if bound
           (if (equal? (cdr bound) expr) (cons #t env) (cons #f '()))
           (cons #t (cons (cons pat expr) env)))))
    ((equal? pat expr) (cons #t env))
    ((and (pair? pat) (pair? expr) (not (eq? (car pat) 'quote)))
     (let ((h (proof-match-pattern (car pat) (car expr) qvars env)))
       (if (car h)
           (proof-match-pattern (cdr pat) (cdr expr) qvars (cdr h))
           (cons #f '()))))
    (else (cons #f '()))))

(define (proof-rewrite-first-pure expr lhs rhs qvars)
  (let ((m (proof-match-pattern lhs expr qvars '())))
    (if (car m)
        (cons #t (proof-subst-expr rhs (cdr m)))
        (if (or (not (pair? expr)) (eq? (car expr) 'quote))
            (cons #f expr)
            (let ((ra (proof-rewrite-first-pure (car expr) lhs rhs qvars)))
              (if (car ra)
                  (cons #t (cons (cdr ra) (cdr expr)))
                  (let ((rd (proof-rewrite-first-pure (cdr expr) lhs rhs qvars)))
                    (if (car rd)
                        (cons #t (cons (car expr) (cdr rd)))
                        (cons #f expr)))))))))

(define (proof-rewrite-first expr lhs rhs qvars changed-box)
  (let ((res (proof-rewrite-first-pure expr lhs rhs qvars)))
    (if (car res)
        (set-car! changed-box #t))
    (cdr res)))

;;; -----------------------------------------------------------------------
;;; 2. Simplifier & Unfold
;;; -----------------------------------------------------------------------

(define (proof-unfold-expr expr fn-name fn-defs once?)
  (let ((done-box (cons #f '())))
    (let walk ((e expr))
      (cond
        ((not (pair? e)) e)
        ((eq? (car e) 'quote) e)
        (else
         (let* ((walked-args (map walk (cdr e)))
                (head (car e))
                (target? (if fn-name
                             (eq? head fn-name)
                             (and (symbol? head) (assq head fn-defs) #t)))
                (def (if (and target? (or (not once?) (not (car done-box))))
                         (assq head fn-defs)
                         #f)))
           (if (and def
                    (pair? (cdr def))
                    (list? (cadr def))
                    (= (length (cadr def)) (length walked-args)))
               (let* ((params (cadr def))
                      (body (caddr def))
                      (sub (let bind ((ps params) (as walked-args) (acc '()))
                             (if (null? ps)
                                 acc
                                 (bind (cdr ps) (cdr as) (cons (cons (car ps) (car as)) acc))))))
                 (set-car! done-box #t)
                 (proof-subst-expr body sub))
               (cons (if (pair? head) (walk head) head) walked-args))))))))

(define (proof-simp-expr expr)
  (cond
    ((not (pair? expr)) expr)
    ((eq? (car expr) 'quote) expr)
    (else
     (let ((op (car expr))
           (args (map proof-simp-expr (cdr expr))))
       (cond
         ((and (eq? op 'if) (>= (length args) 2))
          (let ((c (car args))
                (t (cadr args))
                (e (if (pair? (cddr args)) (caddr args) #f)))
            (cond
              ((eq? c #t) t)
              ((eq? c #f) e)
              ((and (eq? t #t) (eq? e #f)) c)
              ((and (eq? t #f) (eq? e #t)) (proof-simp-expr (list 'not c)))
              ((equal? t e) t)
              (else (cons 'if args)))))
         ((and (eq? op 'not) (= (length args) 1))
          (let ((x (car args)))
            (cond
              ((eq? x #t) #f)
              ((eq? x #f) #t)
              ((and (pair? x) (eq? (car x) 'not) (pair? (cdr x))) (cadr x))
              (else (list 'not x)))))
         ((eq? op 'and)
          (let loop ((xs args) (acc '()))
            (cond
              ((null? xs)
               (let ((r (reverse acc)))
                 (cond ((null? r) #t)
                       ((null? (cdr r)) (car r))
                       (else (cons 'and r)))))
              ((eq? (car xs) #f) #f)
              ((eq? (car xs) #t) (loop (cdr xs) acc))
              (else (loop (cdr xs) (cons (car xs) acc))))))
         ((eq? op 'or)
          (let loop ((xs args) (acc '()))
            (cond
              ((null? xs)
               (let ((r (reverse acc)))
                 (cond ((null? r) #f)
                       ((null? (cdr r)) (car r))
                       (else (cons 'or r)))))
              ((eq? (car xs) #t) #t)
              ((eq? (car xs) #f) (loop (cdr xs) acc))
              (else (loop (cdr xs) (cons (car xs) acc))))))
         ((and (memq op '(+ fx+ %raw-add)) (= (length args) 2))
          (let ((a (car args)) (b (cadr args)))
            (cond
              ((and (proof-safe-int? a) (proof-safe-int? b))
               (let ((s (proof-safe-add a b))) (if s s (cons op args))))
              ((eqv? a 0) b)
              ((eqv? b 0) a)
              (else (cons op args)))))
         ((and (memq op '(- fx- %raw-sub)) (= (length args) 1))
          (let ((a (car args)))
            (if (proof-safe-int? a)
                (let ((d (proof-safe-sub 0 a))) (if d d (cons op args)))
                (cons op args))))
         ((and (memq op '(- fx- %raw-sub)) (= (length args) 2))
          (let ((a (car args)) (b (cadr args)))
            (cond
              ((and (proof-safe-int? a) (proof-safe-int? b))
               (let ((d (proof-safe-sub a b))) (if d d (cons op args))))
              ((eqv? b 0) a)
              ((equal? a b) 0)
              (else (cons op args)))))
         ((and (memq op '(* fx* %raw-mul)) (= (length args) 2))
          (let ((a (car args)) (b (cadr args)))
            (cond
              ((and (proof-safe-int? a) (proof-safe-int? b))
               (let ((p (proof-safe-mul a b))) (if p p (cons op args))))
              ((or (eqv? a 0) (eqv? b 0)) 0)
              ((eqv? a 1) b)
              ((eqv? b 1) a)
              (else (cons op args)))))
         ((and (eq? op 'fxadd1) (= (length args) 1))
          (if (proof-safe-int? (car args))
              (let ((s (proof-safe-add (car args) 1))) (if s s (list '+ (car args) 1)))
              (list '+ (car args) 1)))
         ((and (eq? op 'fxsub1) (= (length args) 1))
          (if (proof-safe-int? (car args))
              (let ((d (proof-safe-sub (car args) 1))) (if d d (list '- (car args) 1)))
              (list '- (car args) 1)))
         ((and (eq? op 'car) (= (length args) 1)
               (pair? (car args)) (eq? (caar args) 'cons) (= (length (car args)) 3))
          (cadr (car args)))
         ((and (eq? op 'cdr) (= (length args) 1)
               (pair? (car args)) (eq? (caar args) 'cons) (= (length (car args)) 3))
          (caddr (car args)))
         ((and (eq? op 'null?) (= (length args) 1))
          (let ((x (car args)))
            (cond
              ((equal? x '(quote ())) #t)
              ((null? x) #t)
              ((and (pair? x) (eq? (car x) 'cons)) #f)
              (else (cons op args)))))
         ((and (eq? op 'pair?) (= (length args) 1))
          (let ((x (car args)))
            (cond
              ((equal? x '(quote ())) #f)
              ((null? x) #f)
              ((and (pair? x) (eq? (car x) 'cons)) #t)
              (else (cons op args)))))
         ((and (eq? op 'length) (= (length args) 1))
          (let ((x (car args)))
            (cond
              ((or (equal? x '(quote ())) (null? x)) 0)
              ((and (pair? x) (eq? (car x) 'cons) (= (length x) 3))
               (proof-simp-expr (list '+ 1 (list 'length (caddr x)))))
              (else (cons op args)))))
         ((and (eq? op 'append) (= (length args) 2))
          (let ((xs (car args)) (ys (cadr args)))
            (cond
              ((or (equal? xs '(quote ())) (null? xs)) ys)
              ((and (pair? xs) (eq? (car xs) 'cons) (= (length xs) 3))
               (list 'cons (cadr xs) (proof-simp-expr (list 'append (caddr xs) ys))))
              (else (cons op args)))))
         ((and (eq? op 'zero?) (= (length args) 1))
          (let ((x (car args)))
            (if (proof-safe-int? x) (= x 0) (cons op args))))
         ((and (memq op '(= < <= > >=)) (= (length args) 2))
          (let ((a (car args)) (b (cadr args)))
            (cond
              ((and (proof-safe-int? a) (proof-safe-int? b))
               (case op
                 ((=) (= a b))
                 ((<) (< a b))
                 ((<=) (<= a b))
                 ((>) (> a b))
                 ((>=) (>= a b))
                 (else #f)))
              ((and (eq? op '=) (equal? a b)) #t)
              ((eq? op '=)
               (let ((aa (proof-normalize-affine a))
                     (ab (proof-normalize-affine b)))
                 (if (and aa ab (proof-affine-equal? aa ab))
                     #t
                     (list '= a b))))
              (else (cons op args)))))
         ((and (eq? op 'equal?) (= (length args) 2) (equal? (car args) (cadr args)))
          #t)
         ((and (eq? op 'eq?) (= (length args) 2) (equal? (car args) (cadr args)))
          #t)
         ((and (eq? op 'let) (>= (length args) 2) (list? (car args)) (null? (cddr args)))
          ;; Single-pass inline of small pure let bindings in proof terms
          (let* ((bs (car args))
                 (body (cadr args))
                 (env (map (lambda (b) (cons (car b) (cadr b))) bs)))
            (proof-simp-expr (proof-subst-expr body env))))
         (else (cons op args)))))))

;;; -----------------------------------------------------------------------
;;; 3. split-if Context Lifting
;;; -----------------------------------------------------------------------

(define (proof-find-first-if expr)
  (cond
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (eq? (car expr) 'if) (>= (length expr) 3)) expr)
    (else
     (let ((left (proof-find-first-if (car expr))))
       (if left left (proof-find-first-if (cdr expr)))))))

(define (proof-replace-exact-node-pure expr old-node new-node)
  (cond
    ((eq? expr old-node) (cons #t new-node))
    ((or (not (pair? expr)) (eq? (car expr) 'quote)) (cons #f expr))
    (else
     (let ((ra (proof-replace-exact-node-pure (car expr) old-node new-node)))
       (if (car ra)
           (cons #t (cons (cdr ra) (cdr expr)))
           (let ((rd (proof-replace-exact-node-pure (cdr expr) old-node new-node)))
             (if (car rd)
                 (cons #t (cons (car expr) (cdr rd)))
                 (cons #f expr))))))))

(define (proof-replace-exact-node expr old-node new-node replaced-box)
  (if (car replaced-box)
      expr
      (let ((res (proof-replace-exact-node-pure expr old-node new-node)))
        (if (car res)
            (set-car! replaced-box #t))
        (cdr res))))

;;; -----------------------------------------------------------------------
;;; 3.5 Bounded Linear Integer Arithmetic (omega-lia / Fourier-Motzkin)
;;; -----------------------------------------------------------------------

(define (%proof-lia-gcd a b)
  (let ((aa (if (< a 0) (- 0 a) a))
        (bb (if (< b 0) (- 0 b) b)))
    (let loop ((x aa) (y bb))
      (if (= y 0)
          (if (= x 0) 1 x)
          (loop y (remainder x y))))))

(define (%proof-lia-add-term terms var coeff)
  (if (= coeff 0)
      terms
      (let loop ((ts terms) (acc '()) (found? #f))
        (if (null? ts)
            (if found? (reverse acc) (reverse (cons (cons var coeff) acc)))
            (let* ((entry (car ts))
                   (v (car entry))
                   (c (cdr entry)))
              (if (eq? v var)
                  (let ((nc (proof-safe-add c coeff)))
                    (if (not nc)
                        #f
                        (if (= nc 0)
                            (loop (cdr ts) acc #t)
                            (loop (cdr ts) (cons (cons v nc) acc) #t))))
                  (loop (cdr ts) (cons entry acc) found?)))))))

(define (%proof-lia-add e1 e2)
  (let ((c (proof-safe-add (cdr e1) (cdr e2))))
    (if (not c)
        #f
        (let loop ((ts (car e2)) (acc (car e1)))
          (if (null? ts)
              (cons acc c)
              (let ((next (%proof-lia-add-term acc (caar ts) (cdar ts))))
                (if (not next) #f (loop (cdr ts) next))))))))

(define (%proof-lia-neg e)
  (let ((c (proof-safe-sub 0 (cdr e))))
    (if (not c)
        #f
        (let loop ((ts (car e)) (acc '()))
          (if (null? ts)
              (cons (reverse acc) c)
              (let ((nc (proof-safe-sub 0 (cdar ts))))
                (if (not nc) #f (loop (cdr ts) (cons (cons (caar ts) nc) acc)))))))))

(define (%proof-lia-scale e k)
  (cond
    ((= k 0) (cons '() 0))
    ((= k 1) e)
    (else
     (let ((nc (proof-safe-mul (cdr e) k)))
       (if (not nc)
           #f
           (let loop ((ts (car e)) (acc '()))
             (if (null? ts)
                 (cons (reverse acc) nc)
                 (let ((sc (proof-safe-mul (cdar ts) k)))
                   (if (not sc) #f (loop (cdr ts) (cons (cons (caar ts) sc) acc)))))))))))

(define (%proof-lia-parse-expr expr)
  (cond
    ((proof-safe-int? expr) (cons '() expr))
    ((symbol? expr) (cons (list (cons expr 1)) 0))
    ((not (pair? expr)) #f)
    ((and (eq? (car expr) '+) (= (length expr) 3))
     (let ((a (%proof-lia-parse-expr (cadr expr)))
           (b (%proof-lia-parse-expr (caddr expr))))
       (if (and a b) (%proof-lia-add a b) #f)))
    ((and (eq? (car expr) '-) (= (length expr) 2))
     (let ((a (%proof-lia-parse-expr (cadr expr))))
       (if a (%proof-lia-neg a) #f)))
    ((and (eq? (car expr) '-) (= (length expr) 3))
     (let ((a (%proof-lia-parse-expr (cadr expr)))
           (b (%proof-lia-parse-expr (caddr expr))))
       (if (and a b)
           (let ((nb (%proof-lia-neg b)))
             (if nb (%proof-lia-add a nb) #f))
           #f)))
    ((and (eq? (car expr) '*) (= (length expr) 3))
     (let ((a (%proof-lia-parse-expr (cadr expr)))
           (b (%proof-lia-parse-expr (caddr expr))))
       (cond
         ((and a b (null? (car a))) (%proof-lia-scale b (cdr a)))
         ((and a b (null? (car b))) (%proof-lia-scale a (cdr b)))
         (else #f))))
    (else #f)))

(define (%proof-lia-normalize-ineq terms rhs)
  ;; sum(a_i * x_i) <= rhs, divide by gcd of variable coeffs (floor rhs)
  (if (null? terms)
      (cons '() rhs)
      (let ((g (let gloop ((ts (cdr terms))
                           (acc (if (< (cdar terms) 0) (- 0 (cdar terms)) (cdar terms))))
                 (if (null? ts)
                     acc
                     (gloop (cdr ts) (%proof-lia-gcd acc (cdar ts)))))))
        (if (<= g 1)
            (cons terms rhs)
            (let* ((new-ts (map (lambda (p) (cons (car p) (quotient (cdr p) g))) terms))
                   (q (quotient rhs g))
                   (r (remainder rhs g))
                   (new-rhs (if (< r 0) (- q 1) q)))
              (cons new-ts new-rhs))))))

(define (%proof-lia-make-le a-expr b-expr strict?)
  (let ((a (%proof-lia-parse-expr a-expr))
        (b (%proof-lia-parse-expr b-expr)))
    (if (not (and a b))
        #f
        (let ((nb (%proof-lia-neg b)))
          (if (not nb)
              #f
              (let ((diff (%proof-lia-add a nb)))
                (if (not diff)
                    #f
                    (let* ((raw-rhs (proof-safe-sub 0 (cdr diff)))
                           (adj-rhs (if raw-rhs
                                        (if strict? (proof-safe-sub raw-rhs 1) raw-rhs)
                                        #f)))
                      (if (not adj-rhs)
                          #f
                          (%proof-lia-normalize-ineq (car diff) adj-rhs))))))))))

(define (%proof-lia-formula->ineqs f)
  (cond
    ((eq? f #t) '())
    ((eq? f #f) 'unsat)
    ((not (pair? f)) #f)
    ((eq? (car f) 'and)
     (let loop ((xs (cdr f)) (acc '()))
       (if (null? xs)
           acc
           (let ((sub (%proof-lia-formula->ineqs (car xs))))
             (cond
               ((eq? sub 'unsat) 'unsat)
               ((not sub) #f)
               (else (loop (cdr xs) (append sub acc))))))))
    ((and (eq? (car f) 'not) (= (length f) 2))
     (let ((inner (cadr f)))
       (cond
         ((eq? inner #t) 'unsat)
         ((eq? inner #f) '())
         ((not (pair? inner)) #f)
         ((and (eq? (car inner) 'not) (= (length inner) 2))
          (%proof-lia-formula->ineqs (cadr inner)))
         ((eq? (car inner) 'or)
          (let loop ((xs (cdr inner)) (acc '()))
            (if (null? xs)
                acc
                (let ((sub (%proof-lia-formula->ineqs (list 'not (car xs)))))
                  (cond
                    ((eq? sub 'unsat) 'unsat)
                    ((not sub) #f)
                    (else (loop (cdr xs) (append sub acc))))))))
         ((and (eq? (car inner) '<=) (= (length inner) 3))
          (let ((c (%proof-lia-make-le (caddr inner) (cadr inner) #t)))
            (if c (list c) #f)))
         ((and (eq? (car inner) '<) (= (length inner) 3))
          (let ((c (%proof-lia-make-le (caddr inner) (cadr inner) #f)))
            (if c (list c) #f)))
         ((and (eq? (car inner) '>=) (= (length inner) 3))
          (let ((c (%proof-lia-make-le (cadr inner) (caddr inner) #t)))
            (if c (list c) #f)))
         ((and (eq? (car inner) '>) (= (length inner) 3))
          (let ((c (%proof-lia-make-le (cadr inner) (caddr inner) #f)))
            (if c (list c) #f)))
         (else #f))))
    ((and (eq? (car f) '<=) (= (length f) 3))
     (let ((c (%proof-lia-make-le (cadr f) (caddr f) #f)))
       (if c (list c) #f)))
    ((and (eq? (car f) '<) (= (length f) 3))
     (let ((c (%proof-lia-make-le (cadr f) (caddr f) #t)))
       (if c (list c) #f)))
    ((and (eq? (car f) '>=) (= (length f) 3))
     (let ((c (%proof-lia-make-le (caddr f) (cadr f) #f)))
       (if c (list c) #f)))
    ((and (eq? (car f) '>) (= (length f) 3))
     (let ((c (%proof-lia-make-le (caddr f) (cadr f) #t)))
       (if c (list c) #f)))
    ((and (eq? (car f) '=) (= (length f) 3))
     (let ((c1 (%proof-lia-make-le (cadr f) (caddr f) #f))
           (c2 (%proof-lia-make-le (caddr f) (cadr f) #f)))
       (if (and c1 c2) (list c1 c2) #f)))
    (else #f)))

(define (%proof-lia-collect-vars constraints)
  (let loop ((cs constraints) (vars '()))
    (if (null? cs)
        vars
        (let tloop ((ts (caar cs)) (vs vars))
          (if (null? ts)
              (loop (cdr cs) vs)
              (let ((v (caar ts)))
                (tloop (cdr ts) (if (memq v vs) vs (cons v vs)))))))))

(define (%proof-lia-has-contradiction? constraints)
  (let loop ((cs constraints))
    (cond
      ((null? cs) #f)
      ((and (null? (caar cs)) (< (cdar cs) 0)) #t)
      (else (loop (cdr cs))))))

(define (%proof-lia-drop-tautologies constraints)
  (let loop ((cs constraints) (acc '()))
    (if (null? cs)
        (reverse acc)
        (if (and (null? (caar cs)) (>= (cdar cs) 0))
            (loop (cdr cs) acc)
            (loop (cdr cs) (cons (car cs) acc))))))

(define (%proof-lia-coeff-of c var)
  (let ((hit (assq var (car c))))
    (if hit (cdr hit) 0)))

(define (%proof-lia-combine c-pos c-neg var)
  (let* ((ap (%proof-lia-coeff-of c-pos var))
         (an (- 0 (%proof-lia-coeff-of c-neg var)))
         (g (%proof-lia-gcd ap an))
         (kp (quotient an g))
         (kn (quotient ap g))
         (s1 (%proof-lia-scale c-pos kp))
         (s2 (%proof-lia-scale c-neg kn)))
    (if (not (and s1 s2))
        #f
        (let ((sum (%proof-lia-add s1 s2)))
          (if (not sum)
              #f
              (%proof-lia-normalize-ineq (car sum) (cdr sum)))))))

(define (%proof-lia-fm-unsat? state constraints)
  (let ((cs (%proof-lia-drop-tautologies constraints)))
    (cond
      ((%proof-lia-has-contradiction? cs) 'unsat)
      ((> (length cs) *proof-lia-max-constraints*) 'budget-exceeded)
      (else
       (let ((vars (%proof-lia-collect-vars cs)))
         (if (> (length vars) *proof-lia-max-vars*)
             'budget-exceeded
             (let vloop ((vs vars) (cur cs))
               (cond
                 ((%proof-lia-has-contradiction? cur) 'unsat)
                 ((null? vs) 'unknown)
                 ((not (proof-tactic-tick! state)) 'budget-exceeded)
                 (else
                  (let ((v (car vs)))
                    (let part ((xs cur) (pos '()) (neg '()) (zero '()))
                      (if (null? xs)
                          (let ploop ((ps pos) (next zero) (count (length zero)))
                            (if (null? ps)
                                (vloop (cdr vs) next)
                                (let nloop ((ns neg) (acc next) (cnt count))
                                  (if (null? ns)
                                      (ploop (cdr ps) acc cnt)
                                      (if (not (proof-tactic-tick! state))
                                          'budget-exceeded
                                          (let ((comb (%proof-lia-combine (car ps) (car ns) v)))
                                            (cond
                                              ((not comb) 'budget-exceeded)
                                              ((and (null? (car comb)) (< (cdr comb) 0)) 'unsat)
                                              ((and (null? (car comb)) (>= (cdr comb) 0))
                                               (nloop (cdr ns) acc cnt))
                                              ((>= cnt *proof-lia-max-constraints*)
                                               'budget-exceeded)
                                              (else
                                               (nloop (cdr ns)
                                                      (cons comb acc)
                                                      (+ cnt 1))))))))))
                          (let* ((c (car xs))
                                 (cf (%proof-lia-coeff-of c v)))
                            (cond
                              ((> cf 0) (part (cdr xs) (cons c pos) neg zero))
                              ((< cf 0) (part (cdr xs) pos (cons c neg) zero))
                              (else (part (cdr xs) pos neg (cons c zero)))))))))))))))))

(define (%proof-lia-collect-hyps hyps)
  (let loop ((hs hyps) (acc '()))
    (if (null? hs)
        acc
        (let ((sub (%proof-lia-formula->ineqs (proof-simp-expr (car hs)))))
          (cond
            ((eq? sub 'unsat) 'unsat)
            ((not sub) (loop (cdr hs) acc))
            (else (loop (cdr hs) (append sub acc))))))))

(define (%proof-lia-entails? state hyps tgt)
  (let ((hyp-cs (%proof-lia-collect-hyps hyps))
        (stgt (proof-simp-expr tgt)))
    (cond
      ((eq? hyp-cs 'unsat) 'unsat)
      ((eq? stgt #t) 'unsat)
      ((and (pair? stgt) (eq? (car stgt) '=) (= (length stgt) 3))
       (let ((c-lt (%proof-lia-make-le (cadr stgt) (caddr stgt) #t))
             (c-gt (%proof-lia-make-le (caddr stgt) (cadr stgt) #t)))
         (if (not (and c-lt c-gt))
             'unknown
             (let ((r1 (%proof-lia-fm-unsat? state (cons c-lt hyp-cs))))
               (cond
                 ((eq? r1 'budget-exceeded) 'budget-exceeded)
                 ((not (eq? r1 'unsat)) 'unknown)
                 (else (%proof-lia-fm-unsat? state (cons c-gt hyp-cs))))))))
      (else
       (let ((neg-cs (%proof-lia-formula->ineqs (list 'not stgt))))
         (cond
           ((eq? neg-cs 'unsat) 'unsat)
           ((not neg-cs) 'unknown)
           (else (%proof-lia-fm-unsat? state (append neg-cs hyp-cs)))))))))

;;; -----------------------------------------------------------------------
;;; 3.6 Bitvector Variable Counter (bv-decide CWE-400 Guard)
;;; -----------------------------------------------------------------------

(define (%proof-bv-op-head? s)
  (memq s '(+ - * = != < <= > >= <u <=u >u >=u
            and or not ite true false
            bitwise-and bitwise-ior bitwise-xor bitwise-not arithmetic-shift
            bit-and bit-or bit-xor bit-not shl shr sar
            sym-add sym-sub sym-mul sym-neg sym-and sym-or sym-xor sym-not
            sym-shl sym-shr sym-sar zero-extend sign-extend)))

(define (%proof-bv-collect-vars expr acc)
  (cond
    ((symbol? expr)
     (if (or (%proof-bv-op-head? expr) (memq expr acc))
         acc
         (cons expr acc)))
    ((not (pair? expr)) acc)
    ((eq? (car expr) 'quote) acc)
    (else
     (let loop ((xs (cdr expr)) (vs acc))
       (if (null? xs)
           vs
           (loop (cdr xs) (%proof-bv-collect-vars (car xs) vs)))))))

(define (%proof-bv-eval-bool expr env)
  (cond
    ((boolean? expr) expr)
    ((symbol? expr)
     (let ((p (assq expr env)))
       (if p (cdr p) 'unsupported)))
    ((not (pair? expr)) 'unsupported)
    ((and (eq? (car expr) 'not) (= (length expr) 2))
     (let ((v (%proof-bv-eval-bool (cadr expr) env)))
       (if (boolean? v) (not v) 'unsupported)))
    ((eq? (car expr) 'and)
     (let loop ((xs (cdr expr)))
       (if (null? xs)
           #t
           (let ((v (%proof-bv-eval-bool (car xs) env)))
             (if (boolean? v) (if v (loop (cdr xs)) #f) 'unsupported)))))
    ((eq? (car expr) 'or)
     (let loop ((xs (cdr expr)))
       (if (null? xs)
           #f
           (let ((v (%proof-bv-eval-bool (car xs) env)))
             (if (boolean? v) (if v #t (loop (cdr xs))) 'unsupported)))))
    (else 'unsupported)))

(define (%proof-bv-bool-tautology? hyps tgt vars)
  (if (> (length vars) 4)
      #f
      (let check ((vs vars) (env '()))
        (if (null? vs)
            (let ((h-ok (let hloop ((hs hyps))
                          (if (null? hs)
                              #t
                              (let ((hv (%proof-bv-eval-bool (car hs) env)))
                                (cond
                                  ((eq? hv #f) #f)
                                  ((eq? hv #t) (hloop (cdr hs)))
                                  (else 'unsupported)))))))
              (cond
                ((eq? h-ok 'unsupported) 'unsupported)
                ((eq? h-ok #f) #t)
                (else
                 (let ((tv (%proof-bv-eval-bool tgt env)))
                   (if (boolean? tv) tv 'unsupported)))))
            (let ((r1 (check (cdr vs) (cons (cons (car vs) #f) env))))
              (if (eq? r1 #t)
                  (check (cdr vs) (cons (cons (car vs) #t) env))
                  r1))))))

;;; -----------------------------------------------------------------------
;;; 4. Goal Discharging & Tactic Execution
;;; -----------------------------------------------------------------------

(define (proof-goal-discharged? goal)
  (let* ((hyps (proof-goal-hyps goal))
         (tgt (proof-simp-expr (proof-goal-target goal))))
    (cond
      ((eq? tgt #t) #t)
      ((let hloop ((hs hyps))
         (cond
           ((null? hs) #f)
           ((equal? (proof-simp-expr (car hs)) tgt) #t)
           (else (hloop (cdr hs)))))
       #t)
      (else
       (proof-dl-entails? hyps tgt)))))

(define (proof-apply-tactic-to-goal state goal tactic)
  (if (not (proof-tactic-tick! state))
      (list 'budget-exceeded "Proof tactic step budget (*proof-max-tactic-steps*) exceeded.")
      (let* ((hyps (proof-goal-hyps goal))
             (tgt (proof-goal-target goal))
             (fn-defs (proof-state-fn-defs state))
             (thm-env (proof-state-thm-env state))
             (tname (if (pair? tactic) (car tactic) tactic))
             (targs (if (pair? tactic) (cdr tactic) '())))
        (case tname
          ((unfold)
           (let* ((fn-sym (if (pair? targs) (car targs) #f))
                  (new-tgt (proof-simp-expr (proof-unfold-expr tgt fn-sym fn-defs #f))))
             (let ((new-goal (proof-make-goal hyps new-tgt)))
               (let ((d (proof-goal-discharged? new-goal)))
                 (cond
                   ((eq? d 'budget-exceeded)
                    (list 'budget-exceeded "Difference-logic budget exceeded during unfold."))
                   ((eq? d #t) (list 'goals '()))
                   (else (list 'goals (list new-goal))))))))
          ((simp-arithmetic omega-diff assumption reflexivity)
           (let* ((simped (proof-simp-expr tgt))
                  (g1 (proof-make-goal hyps simped))
                  (d (proof-goal-discharged? g1)))
             (cond
               ((eq? d 'budget-exceeded)
                (list 'budget-exceeded "Difference-logic budget exceeded during simp-arithmetic."))
               ((eq? d #t) (list 'goals '()))
               (else (list 'goals (list g1))))))
          ((omega-lia)
           (let* ((simped (proof-simp-expr tgt))
                  (g1 (proof-make-goal hyps simped))
                  (d (proof-goal-discharged? g1)))
             (cond
               ((eq? d 'budget-exceeded)
                (list 'budget-exceeded "Difference-logic budget exceeded during omega-lia."))
               ((eq? d #t) (list 'goals '()))
               (else
                (let ((lia-res (%proof-lia-entails? state hyps simped)))
                  (cond
                    ((eq? lia-res 'budget-exceeded)
                     (list 'budget-exceeded "omega-lia budget exceeded (CWE-400 Fail-Closed)."))
                    ((eq? lia-res 'unsat)
                     (list 'goals '()))
                    (else (list 'goals (list g1)))))))))
          ((bv-decide)
           (let ((vars (let loop ((hs hyps) (acc (%proof-bv-collect-vars tgt '())))
                         (if (null? hs)
                             acc
                             (loop (cdr hs) (%proof-bv-collect-vars (car hs) acc))))))
             (if (> (length vars) *proof-bv-max-vars*)
                 (list 'budget-exceeded "bv-decide variable budget (*proof-bv-max-vars*) exceeded.")
                 (let ((hook (car *proof-bv-decide-hook*)))
                   (if (procedure? hook)
                       (let ((res (hook hyps tgt)))
                         (cond
                           ((and (pair? res) (eq? (car res) 'valid))
                            (list 'goals '()))
                           ((and (pair? res) (eq? (car res) 'budget-exceeded))
                            (list 'budget-exceeded
                                  (if (pair? (cdr res)) (cadr res) "bv-decide budget exceeded.")))
                           (else
                            (list 'failed
                                  (if (and (pair? res) (pair? (cdr res)))
                                      (cadr res)
                                      "bv-decide could not verify goal (Fail-Closed).")))))
                       (let ((bf (%proof-bv-bool-tautology? hyps tgt vars)))
                         (if (eq? bf #t)
                             (list 'goals '())
                             (list 'failed "bv-decide solver hook not registered (Fail-Closed)."))))))))
          ((cases)
           (if (null? targs)
               (list 'failed "cases requires a predicate expression")
               (let* ((pred (car targs))
                      (g-pos (proof-make-goal (cons pred hyps) tgt))
                      (g-neg (proof-make-goal (cons (list 'not pred) hyps) tgt))
                      (out-goals
                       (let filter-gs ((xs (list g-pos g-neg)) (acc '()))
                         (if (null? xs)
                             (reverse acc)
                             (let ((d (proof-goal-discharged? (car xs))))
                               (cond
                                 ((eq? d 'budget-exceeded) 'budget-exceeded)
                                 ((eq? d #t) (filter-gs (cdr xs) acc))
                                 (else (filter-gs (cdr xs) (cons (car xs) acc)))))))))
                 (if (eq? out-goals 'budget-exceeded)
                     (list 'budget-exceeded "Difference-logic budget exceeded during cases.")
                     (list 'goals out-goals)))))
          ((induct-nat)
           (if (or (null? targs) (not (symbol? (car targs))))
               (list 'failed "induct-nat requires a variable symbol")
               (let* ((v (car targs))
                      (k (proof-tactic-gensym "__ind_k_"))
                      (base-tgt (proof-simp-expr (proof-subst-expr tgt (list (cons v 0)))))
                      (ih-formula (proof-simp-expr (proof-subst-expr tgt (list (cons v k)))))
                      (step-tgt (proof-simp-expr (proof-subst-expr tgt (list (cons v (list '+ k 1))))))
                      (g-base (proof-make-goal hyps base-tgt))
                      (g-step (proof-make-goal (cons (list '>= k 0) (cons ih-formula hyps)) step-tgt))
                      (out-goals
                       (let filter-gs ((xs (list g-base g-step)) (acc '()))
                         (if (null? xs)
                             (reverse acc)
                             (let ((d (proof-goal-discharged? (car xs))))
                               (cond
                                 ((eq? d 'budget-exceeded) 'budget-exceeded)
                                 ((eq? d #t) (filter-gs (cdr xs) acc))
                                 (else (filter-gs (cdr xs) (cons (car xs) acc)))))))))
                 (if (eq? out-goals 'budget-exceeded)
                     (list 'budget-exceeded "Difference-logic budget exceeded during induct-nat.")
                     (list 'goals out-goals)))))
          ((split-if)
           (let ((if-node (proof-find-first-if tgt)))
             (if (not if-node)
                 (list 'goals (list goal))
                 (let* ((c (cadr if-node))
                        (then-e (caddr if-node))
                        (else-e (if (pair? (cdddr if-node)) (cadddr if-node) #f))
                        (t-tgt (proof-simp-expr (cdr (proof-replace-exact-node-pure tgt if-node then-e))))
                        (e-tgt (proof-simp-expr (cdr (proof-replace-exact-node-pure tgt if-node else-e))))
                        (g-then (proof-make-goal (cons c hyps) t-tgt))
                        (g-else (proof-make-goal (cons (list 'not c) hyps) e-tgt))
                        (out-goals
                         (let filter-gs ((xs (list g-then g-else)) (acc '()))
                           (if (null? xs)
                               (reverse acc)
                               (let ((d (proof-goal-discharged? (car xs))))
                                 (if (eq? d #t)
                                     (filter-gs (cdr xs) acc)
                                     (filter-gs (cdr xs) (cons (car xs) acc))))))))
                   (list 'goals out-goals)))))
          ((rewrite)
           (let* ((rev? (and (pair? targs) (eq? (car targs) '<-)))
                  (rule-name (cond
                               ((and rev? (pair? (cdr targs))) (cadr targs))
                               ((pair? targs) (car targs))
                               (else #f)))
                  (cands
                   (cond
                     (rule-name
                      (let ((th (assq rule-name thm-env)))
                        (if th (list (cdr th)) '())))
                     (else
                      (let ((h-eqs (let loop ((hs hyps) (acc '()))
                                     (if (null? hs)
                                         (reverse acc)
                                         (if (and (pair? (car hs)) (eq? (caar hs) '=) (= (length (car hs)) 3))
                                             (loop (cdr hs) (cons (list 'thm-eq '() (cadr (car hs)) (caddr (car hs))) acc))
                                             (loop (cdr hs) acc))))))
                        (append h-eqs (map (lambda (x) (cdr x)) thm-env))))))
                  (new-tgt
                   (let cloop ((cs cands) (cur tgt))
                     (if (null? cs)
                         cur
                         (let* ((entry (car cs))
                                (qvars (cadr entry))
                                (eq-lhs (if rev? (cadddr entry) (caddr entry)))
                                (eq-rhs (if rev? (caddr entry) (cadddr entry)))
                                (rew (proof-rewrite-first-pure cur eq-lhs eq-rhs qvars)))
                           (if (car rew)
                               (cdr rew)
                               (cloop (cdr cs) cur))))))
                  (g1 (proof-make-goal hyps (proof-simp-expr new-tgt)))
                  (d (proof-goal-discharged? g1)))
             (cond
               ((eq? d 'budget-exceeded)
                (list 'budget-exceeded "Difference-logic budget exceeded during rewrite."))
               ((eq? d #t) (list 'goals '()))
               (else (list 'goals (list g1))))))
          ((induct-list)
           (if (or (null? targs) (not (symbol? (car targs))))
               (list 'failed "induct-list requires a variable symbol")
               (let* ((v (car targs))
                      (hd (proof-tactic-gensym "__ind_hd_"))
                      (tl (proof-tactic-gensym "__ind_tl_"))
                      (base-tgt (proof-simp-expr (proof-subst-expr tgt (list (cons v '(quote ()))))))
                      (ih-formula (proof-simp-expr (proof-subst-expr tgt (list (cons v tl)))))
                      (step-tgt (proof-simp-expr (proof-subst-expr tgt (list (cons v (list 'cons hd tl))))))
                      (g-base (proof-make-goal hyps base-tgt))
                      (g-step (proof-make-goal (cons ih-formula hyps) step-tgt)))
                 (list 'goals (list g-base g-step)))))
          (else
           (list 'failed (string-append "Unknown proof tactic: "
                                        (if (symbol? tname) (symbol->string tname) "?"))))))))

(define (proof-run-tactics hyps target tactics fn-defs thm-env)
  (let* ((init-goal (proof-make-goal hyps target))
         (init-state (proof-make-state (list init-goal) fn-defs thm-env)))
    (let loop ((ts tactics) (st init-state))
      (let ((gs (proof-state-goals st)))
        (cond
          ((null? gs) 'proved)
          ((null? ts)
           (let ((rem (let check-rem ((xs gs) (acc '()))
                        (if (null? xs)
                            (reverse acc)
                            (let ((d (proof-goal-discharged? (car xs))))
                              (cond
                                ((eq? d 'budget-exceeded) 'budget-exceeded)
                                ((eq? d #t) (check-rem (cdr xs) acc))
                                (else (check-rem (cdr xs) (cons (car xs) acc)))))))))
             (cond
               ((eq? rem 'budget-exceeded)
                (list 'budget-exceeded "Difference-logic budget exceeded."))
               ((null? rem) 'proved)
               (else (list 'failed rem)))))
          (else
           (let ((tac (car ts))
                 (cur-goal (car gs))
                 (rest-goals (cdr gs)))
             (let ((res (proof-apply-tactic-to-goal st cur-goal tac)))
               (cond
                 ((eq? (car res) 'budget-exceeded) res)
                 ((eq? (car res) 'failed) res)
                 (else
                  (let ((new-goals (append (cadr res) rest-goals)))
                    (loop (cdr ts) (proof-state-with-goals st new-goals)))))))))))))
