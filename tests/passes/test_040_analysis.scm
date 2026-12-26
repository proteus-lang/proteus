;;; =======================================================================
;;; Unit Test Suite: Proteus Pass 040 (Scope & Free Variable Analysis)
;;; Conforms to Issue #572 & Nanopass Architecture Quality Standard
;;; =======================================================================



(test-begin "Pass 040 (Scope Analysis)")

;; 1. Open expression has free variables
(assert-equal "free vars in addition"
              '(x y)
              (free-vars '(+ x y) '()))

;; 2. Lambda parameter is bound
(assert-equal "bound parameter excluded"
              '(y)
              (free-vars '(lambda (x) (+ x y)) '()))

;; 3. Let-bound variable is bound
(assert-equal "let binding excluded"
              '(y)
              (free-vars '(let ((x 1)) (+ x y)) '()))

;; 4. Completely closed expression has 0 free vars
(assert-equal "closed lambda"
              '()
              (free-vars '(lambda (x) (+ x 1)) '()))

;; 5. Nested lambda shadowing
(assert-equal "shadowed lambda parameter"
              '()
              (free-vars '(lambda (x) (lambda (x) (+ x 1))) '()))

;; 6. Letrec mutual recursion free vars
(assert-equal "letrec internal self references bound"
              '(z)
              (free-vars '(letrec ((f (lambda (n) (if (= n 0) z (g (- n 1)))))
                                   (g (lambda (m) (f m))))
                            (f 10))
                         '()))

;;; --- Group 2: Static Arity Verification (Issue #629) ---
(display "--- Group 2: Static Arity Verification (Issue #629) ---") (newline)

;; 7. Valid expressions pass check-arity-all
(assert-equal "valid binary primitive +"
              '(+ 1 2)
              (check-arity-all '(+ 1 2)))

(assert-equal "valid unary primitive car"
              '(car '(1 2))
              (check-arity-all '(car '(1 2))))

(assert-equal "valid top-level function call"
              '(%program ((define add2 (lambda (x y) (+ x y)))) (add2 10 20))
              (check-arity-all '(%program ((define add2 (lambda (x y) (+ x y)))) (add2 10 20))))

(assert-equal "valid local function call"
              '(let ((sq (lambda (x) (* x x)))) (sq 5))
              (check-arity-all '(let ((sq (lambda (x) (* x x)))) (sq 5))))

;; 8. Arity mismatch error interception
;; Configure compiler to intercept errors without aborting
(set-car! *compiler-abort-on-error* #f)
(set-car! *compiler-suppress-diagnostics* #t)

(define *last-error-val* 'none)
(define orig-error error)
(define (error msg val)
  (set! *last-error-val* val)
  (orig-error msg val))

;; (car 1 2) -> unary primitive called with 2 args
(set! *last-error-val* 'none)
(check-arity-all '(car 1 2))
(assert-equal "car with 2 args triggers arity error" '(car 1 2) *last-error-val*)

;; (append 1 2 3) -> variadic R7RS §6.4 builtin (min-arity 0, Issue #1197)
(set! *last-error-val* 'none)
(check-arity-all '(append 1 2 3))
(assert-equal "append with 3 args allowed (R7RS variadic)" 'none *last-error-val*)

;; (cons 1) -> 2-arg primitive called with 1 arg
(set! *last-error-val* 'none)
(check-arity-all '(cons 1))
(assert-equal "cons with 1 arg triggers arity error" '(cons 1) *last-error-val*)

;; Top-level function arity mismatch
(set! *last-error-val* 'none)
(check-arity-all '(%program ((define fn2 (lambda (a b) (+ a b)))) (fn2 1 2 3)))
(assert-equal "top-level arity mismatch triggers error" '(fn2 1 2 3) *last-error-val*)

;; Local function arity mismatch
(set! *last-error-val* 'none)
(check-arity-all '(let ((fn1 (lambda (x) (+ x 1)))) (fn1 10 20)))
(assert-equal "local arity mismatch triggers error" '(fn1 10 20) *last-error-val*)

;; Restore compiler error settings
(define error orig-error)
(set-car! *compiler-abort-on-error* #t)
(set-car! *compiler-suppress-diagnostics* #f)

;;; --- Group 3: Contification Guards & Arity Matching (Issue #1223) ---
(display "--- Group 3: Contification Guards & Arity Matching (Issue #1223) ---") (newline)

(assert-true "fixed-arity tail-recursive loop is contifiable"
             (contifiable-binding?
              'loop
              '(lambda (n acc) (if (= n 0) acc (loop (- n 1) (+ acc n))))
              '(loop 10 0)))

(let ((desugared-variadic
       '(lambda (p0 p1 p2 p3 p4 p5 p6 p7)
          (let ((n (%num-args)))
            (list n p0 p1 p2 p3 p4 p5 p6 p7)))))
  (assert-false "variadic %num-args lambda rejected with 0-arg call"
                (contifiable-binding? 'inner desugared-variadic '(inner)))
  (assert-false "variadic %num-args lambda rejected even with matching 8-arg call"
                (contifiable-binding? 'inner desugared-variadic '(inner 1 2 3 4 5 6 7 8))))

(assert-false "raw symbol-formals variadic lambda rejected"
              (contifiable-binding? 'inner '(lambda args args) '(inner)))

(assert-false "raw dotted-formals variadic lambda rejected"
              (contifiable-binding? 'inner '(lambda (a . rest) (cons a rest)) '(inner 1 2)))

(assert-false "fixed-arity mismatch call rejected"
              (contifiable-binding?
               'f
               '(lambda (a b) (+ a b))
               '(f 1)))

(assert-true "contify-arities-match? ignores %cont-fun parameter list matching var"
             (contify-arities-match?
              'f 2
              '(%cont-fun inner (f x) (f 1) (f 1 2))))

(assert-true "contify-arities-match? respects lambda shadowing (including dotted formals)"
             (and (contify-arities-match? 'f 2 '(lambda (f) (f 1)))
                  (contify-arities-match? 'f 2 '(lambda (x . f) (f 1)))
                  (contify-arities-match? 'f 2 '(lambda f (f 1)))))

(assert-false "contify-arities-match? checks all expressions in lambda body list"
              (contify-arities-match? 'f 2 '(lambda (x) (f 1) (f 1 2))))

;;; --- Group 4: set! Special-Form Analysis (Issue #1255) ---
(display "--- Group 4: set! Special-Form Analysis (Issue #1255) ---") (newline)

(assert-equal "free-vars ignores set! keyword and global target"
              '()
              (free-vars '(lambda (k) (begin (set! g k) 5)) '()))

(assert-equal "free-vars traverses set! RHS expression"
              '(y)
              (free-vars '(lambda (k) (begin (set! g (+ k y)) 5)) '()))

(assert-true "escapes? detects variable on set! RHS"
             (escapes? 'f '(set! g f)))

(assert-false "escapes? ignores set! target name"
              (escapes? 'g '(set! g 1)))

(assert-false "tail-calls-only? rejects call inside set! RHS"
              (tail-calls-only? 'f '(set! g (f 1))))

(assert-equal "check-arity-all handles set! with valid RHS"
              '(set! g (+ 1 2))
              (check-arity-all '(set! g (+ 1 2))))

(test-end "Pass 040 (Scope Analysis)")
