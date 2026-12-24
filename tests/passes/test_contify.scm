;;; =======================================================================
;;; Proteus Test Suite: Contification & Local Closure Elimination (test_contify.scm)
;;; Conforms to DSN-33 Section 8.4 & Issue #522
;;;
;;; Verifies:
;;; 1. Static escape analysis (escapes? predicate)
;;; 2. Tail-call dominance analysis (tail-calls-only? predicate)
;;; 3. Contifiability detection (contifiable-binding?)
;;; 4. AST transformation to %cont-fun and %cont-call (contify-all)
;;; 5. Complete elimination of closure allocation (%make-closure count = 0)
;;; 6. LIR code generation into direct jumps (%jump) without %call-closure
;;; =======================================================================





(test-begin "Pass 100 (Contification)")

;;; Test Group 1: Escape Analysis (escapes?)
(display "--- Group 1: Escape Analysis (escapes?) ---")
(newline)

;; 1. Operator call site does not escape
(let ((expr '(loop 10 0)))
  (assert-false "loop in operator position does not escape"
                (escapes? 'loop expr)))

;; 2. Argument position escapes
(let ((expr '(cons loop '())))
  (assert-true "loop passed as argument escapes"
               (escapes? 'loop expr)))

;; 3. Return position escapes
(let ((expr '(if #t loop #f)))
  (assert-true "loop returned escapes"
               (escapes? 'loop expr)))

;; 4. Nested recursive loop does not escape
(let ((expr '(if (= n 0) acc (loop (- n 1) (+ acc n)))))
  (assert-false "recursive loop call does not escape"
                (escapes? 'loop expr)))


;;; Test Group 2: Tail-Call Dominance Analysis (tail-calls-only?)
(display "--- Group 2: Tail-Call Dominance Analysis (tail-calls-only?) ---")
(newline)

;; 1. Direct tail call
(let ((expr '(loop 10 0)))
  (assert-true "direct call is in tail position"
               (tail-calls-only? 'loop expr)))

;; 2. Tail call in if branches
(let ((expr '(if (= n 0) acc (loop (- n 1) acc))))
  (assert-true "calls in if branches are in tail position"
               (tail-calls-only? 'loop expr)))

;; 3. Non-tail call inside addition
(let ((expr '(+ 1 (loop (- n 1)))))
  (assert-false "call inside + is not in tail position"
               (tail-calls-only? 'loop expr)))


;;; Test Group 3: Contifiability Detection (contifiable-binding?)
(display "--- Group 3: Contifiability Detection (contifiable-binding?) ---")
(newline)

;; 1. Standard tail-recursive loop is contifiable
(let* ((binding-val '(lambda (n acc) (if (= n 0) acc (loop (- n 1) (+ acc n)))))
       (body '(loop 10 0)))
  (assert-true "tail-recursive loop is contifiable"
               (contifiable-binding? 'loop binding-val body)))

;; 2. Escaping function is NOT contifiable
(let* ((binding-val '(lambda (x) (+ x 1)))
       (body '(cons f '())))
  (assert-false "escaping function is not contifiable"
               (contifiable-binding? 'f binding-val body)))


;;; Test Group 4: AST Transformation (contify-all)
(display "--- Group 4: AST Transformation (contify-all) ---")
(newline)

;; 1. letrec loop transforms to %cont-fun and %cont-call
(let* ((input '(letrec ((loop (lambda (n acc)
                                (if (= n 0)
                                    acc
                                    (loop (- n 1) (+ acc n))))))
                 (loop 10 0)))
       (transformed (contify-all input)))
  (assert-true "transforms to %cont-fun"
               (and (pair? transformed) (eq? (car transformed) '%cont-fun)))
  (assert-equal "retains loop function name"
                'loop
                (cadr transformed))
  (assert-equal "retains loop parameter list"
                '(n acc)
                (caddr transformed))
  (assert-true "in-body converted to %cont-call"
               (equal? (car (cddddr transformed))
                       '(%cont-call loop 10 0))))

;; 2. Escaping letrec binding remains letrec
(let* ((input '(letrec ((f (lambda (x) (+ x 1))))
                 (cons f '())))
       (transformed (contify-all input)))
  (assert-true "escaping letrec preserved as letrec"
               (and (pair? transformed) (eq? (car transformed) 'letrec))))


;;; Test Group 5: Zero-Closure Conversion Verification (Pass 05)
(display "--- Group 5: Closure Elimination in Pass 05 ---")
(newline)

(let* ((input '(letrec ((loop (lambda (n acc)
                                (if (= n 0)
                                    acc
                                    (loop (- n 1) (+ acc n))))))
                 (loop 10 0)))
       (contified (contify-all input))
       (closed (closure-convert contified))
       (lifted-fns (cadr closed))
       (main-expr (caddr closed)))
  (assert-equal "lifted functions count is 0 for contified loop"
                0
                (length lifted-fns))
  (assert-true "main expr is %cont-fun"
               (and (pair? main-expr) (eq? (car main-expr) '%cont-fun))))


;;; Test Group 6: Direct Jump LIR Generation (Pass 06)
(display "--- Group 6: Direct Jump LIR Generation (Pass 06) ---")
(newline)

(let* ((input '(letrec ((loop (lambda (n acc)
                                (if (= n 0)
                                    acc
                                    (loop (- n 1) (+ acc n))))))
                 (loop 10 0)))
       (contified (contify-all input))
       (closed (closure-convert contified))
       (lir (generate-lir closed))
       (main-insts (caddr (assq '%lir-main lir))))
  ;; Verify that there are NO %call-closure instructions
  (let ((has-call-closure?
         (let loop ((insts main-insts))
           (and (pair? insts)
                (or (and (pair? (car insts)) (eq? (caar insts) '%call-closure))
                    (loop (cdr insts)))))))
    (assert-false "no %call-closure in contified loop LIR"
                  has-call-closure?))
  ;; Verify that %jump is generated for the loop
  (let ((jump-count
         (let loop ((insts main-insts) (cnt 0))
           (if (null? insts) cnt
               (let ((inst (car insts)))
                 (if (and (pair? inst) (eq? (car inst) '%jump))
                     (loop (cdr insts) (+ cnt 1))
                     (loop (cdr insts) cnt)))))))
    (assert-true "contains multiple %jump instructions (local jumps)"
                 (>= jump-count 2))))

;;; Test Group 7: Mutually Recursive & Multi-Binding Letrec Contification (Issue #975)
(display "--- Group 7: Mutual Recursion & Multi-Binding Contification ---")
(newline)

;; 1. Mutually recursive even?/odd? contified into a single %cont-fun without letrec/%make-closure
(let* ((input '(letrec ((my-even (lambda (n) (if (= n 0) #t (my-odd (- n 1)))))
                        (my-odd  (lambda (n) (if (= n 0) #f (my-even (- n 1))))))
                 (my-even 10)))
       (contified (contify-all input))
       (closed (closure-convert contified)))
  (assert-true "mutual even/odd transforms to %cont-fun"
               (and (pair? contified) (eq? (car contified) '%cont-fun)))
  (assert-false "mutual even/odd eliminates letrec"
                (occurs-in? 'letrec contified))
  (assert-false "mutual even/odd eliminates closure allocation"
                (or (occurs-in? '%make-closure closed)
                    (occurs-in? '%make-closure-env closed))))

;; 2. 3-way state machine with varying parameter arities (1, 2, 1)
(let* ((input '(letrec ((s0 (lambda (x) (if (= x 0) 42 (s1 x 1))))
                        (s1 (lambda (a b) (s2 (+ a b))))
                        (s2 (lambda (v) (s0 (- v 2)))))
                 (s0 4)))
       (contified (contify-all input))
       (closed (closure-convert contified))
       (lir (generate-lir closed))
       (main-insts (caddr (assq '%lir-main lir))))
  (assert-true "3-way state machine transforms to %cont-fun"
               (and (pair? contified) (eq? (car contified) '%cont-fun)))
  (assert-false "3-way state machine eliminates closure allocation"
                (or (occurs-in? '%make-closure closed)
                    (occurs-in? '%make-closure-env closed)))
  (assert-false "3-way state machine LIR has no %call-closure"
                (let loop ((is main-insts))
                  (and (pair? is)
                       (or (and (pair? (car is)) (eq? (caar is) '%call-closure))
                           (loop (cdr is)))))))

;; 3. Negative test: escaping mutually recursive binding must NOT be contified
(let* ((input '(letrec ((f (lambda (n) (if (= n 0) g (g (- n 1)))))
                        (g (lambda (n) (if (= n 0) #f (f (- n 1))))))
                 (f 3)))
       (contified (contify-all input)))
  (assert-true "escaping mutual letrec is preserved as letrec"
               (occurs-in? 'letrec contified)))

;;; Test Group 8: Variadic / %num-args & Arity-Mismatch Safety (Issue #1223)
(display "--- Group 8: Variadic / %num-args & Arity-Mismatch Safety (Issue #1223) ---")
(newline)

;; 1. Desugared %num-args lambda must NOT be contified for 0, 3, or matching 8 args
(let ((vlam '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
               (let ((n (%num-args)))
                 (if (= n 0) '() p0)))))
  (assert-true "%num-args 0-arg call stays letrec"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(inner))))))
  (assert-true "%num-args 3-arg call stays letrec"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(inner 1 2 3))))))
  (assert-true "%num-args matching 8-arg call stays letrec (prevents silent corruption)"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(inner 1 2 3 4 5 6 7 8)))))))

;; 2. Undesugared symbol / dotted formals must NOT be contified
(assert-true "bare symbol formals stays letrec"
             (eq? 'letrec (car (contify-all '(letrec ((inner (lambda args args))) (inner))))))
(assert-true "dotted formals stays letrec"
             (eq? 'letrec (car (contify-all '(letrec ((inner (lambda (a . rest) (cons a rest)))) (inner 1 2 3))))))

;; 3. Fixed-arity mismatch must NOT be contified
(assert-true "fixed-arity mismatch stays letrec"
             (eq? 'letrec (car (contify-all '(letrec ((f (lambda (a b) (+ a b)))) (f 1))))))

;; 4. Prefix candidates (begin / let RHS) with %num-args or arity mismatch must NOT be contified
(let ((vlam '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
               (let ((n (%num-args))) n))))
  (assert-true "prefix begin with %num-args stays letrec"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(begin (inner) 1))))))
  (assert-true "prefix let RHS with %num-args stays letrec"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(let ((r (inner))) r))))))
  (assert-true "prefix begin with %num-args (8-arg match) stays letrec"
               (eq? 'letrec (car (contify-all (list 'letrec (list (list 'inner vlam)) '(begin (inner 1 2 3 4 5 6 7 8) 1)))))))
(assert-true "prefix begin with arity mismatch stays letrec"
             (eq? 'letrec (car (contify-all '(letrec ((f (lambda (a b) (+ a b)))) (begin (f 1) 2))))))

;; 5. Multi-binding peel target & mutual recursion with %num-args must NOT be contified
(assert-false "peeled %num-args binding in multi-binding letrec is not %cont-fun"
              (eq? '%cont-fun
                   (car (contify-all
                         (list 'letrec
                               (list (list 'helper '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
                                                      (let ((n (%num-args))) n)))
                                     (list 'rec '(lambda (x) (if (= x 0) 0 (rec (- x 1))))))
                               '(begin (helper 1 2 3 4 5 6 7 8) (rec 3)))))))
(assert-true "mutual recursion with %num-args stays letrec"
             (eq? 'letrec
                  (car (contify-all
                        (list 'letrec
                              (list (list 'm1 '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
                                                 (let ((n (%num-args)))
                                                   (if (= n 0) 0 (m2 1 2 3 4 5 6 7 8)))))
                                    (list 'm2 '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
                                                 (let ((n (%num-args)))
                                                   (if (= n 0) 1 (m1 1 2 3 4 5 6 7 8))))))
                              '(m1 1 2 3 4 5 6 7 8))))))

;; 6. Positive test: inner %cont-fun param named same as outer loop still contifies outer
(let ((res (contify-all
            '(letrec ((outer (lambda (n)
                               (if (= n 0)
                                   0
                                   (letrec ((inner (lambda (outer) outer)))
                                     (inner n))))))
               (outer 5)))))
  (assert-true "outer loop still contifies when inner %cont-fun param shadows outer name"
               (and (pair? res)
                    (eq? (car res) '%cont-fun)
                    (eq? (cadr res) 'outer))))

(test-end "Pass 100 (Contification)")
