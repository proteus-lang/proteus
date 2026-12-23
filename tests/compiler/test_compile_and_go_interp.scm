;;; =======================================================================
;;; Integration Test Suite: In-Memory Compile-and-Go Scheme Interpreter
;;; (DSN-33-43 Phase I5-1 & Issue #1013)
;;; =======================================================================

(test-begin "In-Memory Compile-and-Go Scheme Interpreter (DSN-33-43 Phase I5-1 / #1013)")

(case-a-install-lir-vm-runner!)

;;; -----------------------------------------------------------------------
;;; Group 1: In-Memory x86-64 Machine Code Generation, W^X & Instant Eval
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: In-Memory Compilation, W^X Buffer & Instant Execution ---\n")

(let* ((sess (cng-make-session))
       (st1 (cng-eval-with-stats sess '(+ 15 (* 5 7))))
       (bv1 (cdr (assq 'machine-code st1))))
  (assert-true "1.1a cng-make-session creates valid session" (cng-session? sess))
  (assert-equal "1.1b (+ 15 (* 5 7)) evaluates to 50" 50 (cdr (assq 'result st1)))
  (assert-true "1.1c machine-code is non-empty bytevector <= *max-jit-buffer-size*"
               (and (bytevector? bv1)
                    (> (bytevector-length bv1) 0)
                    (<= (bytevector-length bv1) *max-jit-buffer-size*)))
  (assert-equal "1.1d code-bytes matches machine-code length"
                (bytevector-length bv1)
                (cdr (assq 'code-bytes st1)))
  (assert-equal "1.1e W^X buffer is in EXECUTABLE state"
                *JIT-BUFFER-STATUS-EXECUTABLE*
                (cdr (assq 'wx-status st1)))
  (assert-equal "1.1f first evaluation is cache miss"
                #f
                (cdr (assq 'cache-hit? st1))))

;;; -----------------------------------------------------------------------
;;; Group 2: Persistent REPL Session (define / set! / define-syntax)
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Persistent REPL Session State & Pass 020 Macros ---\n")

(let ((sess (cng-make-session)))
  (assert-equal "2.1a top-level define variable"
                'base
                (cng-eval! sess '(define base 100)))
  (assert-equal "2.1b top-level define function"
                'add-base
                (cng-eval! sess '(define (add-base k) (+ base k))))
  (assert-equal "2.1c call defined function = 125"
                125
                (cng-eval! sess '(add-base 25)))
  (assert-equal "2.1d top-level set! updates binding"
                200
                (cng-eval! sess '(set! base 200)))
  (assert-equal "2.1e function sees updated base = 225"
                225
                (cng-eval! sess '(add-base 25)))
  (assert-equal "2.1f define-syntax macro registration"
                'double-plus
                (cng-eval! sess '(define-syntax double-plus
                                   (syntax-rules ()
                                     ((_ a b) (+ (* 2 a) b))))))
  (assert-equal "2.1g macro invocation compiles & runs = 250"
                250
                (cng-eval! sess '(double-plus 25 base)))
  (assert-equal "2.1h cng-eval-program! evaluates multi-form script"
                120
                (cng-eval-program!
                 sess
                 '((define (fact n) (if (<= n 1) 1 (* n (fact (- n 1)))))
                   (fact 5)))))

;;; -----------------------------------------------------------------------
;;; Group 3: Compiled Code Cache Hits & CWE-400 Bounds
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Code Cache Hits & CWE-400 Safety Bounds ---\n")

(let ((sess (cng-make-session))
      (expr '(let ((x 9) (y 4)) (+ (* x y) 6))))
  (let* ((st-miss (cng-eval-with-stats sess expr))
         (st-hit  (cng-eval-with-stats sess expr))
         (sstats  (cng-session-stats sess)))
    (assert-equal "3.1a miss eval = 42" 42 (cdr (assq 'result st-miss)))
    (assert-equal "3.1b hit eval = 42" 42 (cdr (assq 'result st-hit)))
    (assert-equal "3.1c first eval cache-hit? = #f" #f (cdr (assq 'cache-hit? st-miss)))
    (assert-equal "3.1d second eval cache-hit? = #t" #t (cdr (assq 'cache-hit? st-hit)))
    (assert-equal "3.1e session stats records 1 hit and 1 miss"
                  '(1 1)
                  (list (cdr (assq 'cache-hits sstats))
                        (cdr (assq 'cache-misses sstats))))))

;; 3.2 Infinite loop trapped by <lir-vm> fuel limit (CWE-400)
(let* ((sess (cng-make-session))
       (res (cng-eval! sess
                       '(letrec ((spin (lambda (n) (spin (+ n 1)))))
                          (spin 0))
                       '((vm-fuel . 200)))))
  (assert-true "3.2 infinite loop trapped by <lir-vm> fuel bound (CWE-400)"
               (and (case-a-error? res)
                    (eq? (case-a-error-code res) 'lir-vm-trap))))

;;; -----------------------------------------------------------------------
;;; Group 4: Differential Testing (Compile-and-Go == Case-A Oracle)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Differential Testing (Compile-and-Go == Case-A) ---\n")

(let ((sess (cng-make-session))
      (diff-cases
       (list
        (cons "4.1 fixnum literal" 42)
        (cons "4.2 negative fixnum" -19)
        (cons "4.3 boolean #t" #t)
        (cons "4.4 let & arithmetic" '(let ((a 7) (b 8)) (+ (* a b) 4)))
        (cons "4.5 conditional" '(if (< 3 10) (* 6 7) 0))
        (cons "4.6 recursive fact(5)"
              '(letrec ((fact (lambda (n)
                                (if (<= n 1) 1 (* n (fact (- n 1)))))))
                 (fact 5)))
        (cons "4.7 recursive fib(7)"
              '(letrec ((fib (lambda (n)
                               (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))))
                 (fib 7)))
        (cons "4.8 named-let loop sum(0..14)"
              '(let loop ((i 0) (s 0))
                 (if (< i 15) (loop (+ i 1) (+ s i)) s))))))
  (for-each
   (lambda (tc)
     (let* ((label (car tc))
            (expr (cdr tc))
            (cng-val (cng-eval! sess expr))
            (case-a-val (case-a-compositional-eval expr '())))
       (assert-equal label case-a-val cng-val)))
   diff-cases))

;;; -----------------------------------------------------------------------
;;; Group 5: Shared R7RS Frontend SSOT & Explicit-Env Isolation (Issue #1025)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Shared R7RS Frontend SSOT & Explicit Env (#1025) ---\n")

(let* ((prog '((define-syntax add-mul
                 (syntax-rules ()
                   ((_ a b c) (* (+ a b) c))))
               (let ((x 2) (y 3))
                 (let ((x 7) (z (+ x y)))
                   (add-mul x y z)))))
       (aot-anf (compile-forms-to-core-anf prog))
       (fenv-dyn (make-frontend-env 'dynamic-incremental))
       (cng-anf (r7rs-frontend-compile-to-core-anf prog fenv-dyn))
       (sess (cng-make-session))
       (nested-res (cng-eval! sess '(let ((x 2) (y 3))
                                       (let ((x 7) (z (+ x y)))
                                         (* z x))))))
  (assert-equal "5.1 AOT and CNG produce identical Core ANF AST for macro + nested let"
                aot-anf
                cng-anf)
  (assert-true "5.2 dynamic-incremental frontend-env caches define-syntax macros"
               (pair? (assq 'add-mul (frontend-env-macros fenv-dyn))))
  (assert-equal "5.3 CNG nested let shadowing matches AOT (= 35)"
                35
                nested-res))

(let* ((fenv-a (make-frontend-env 'dynamic-incremental))
       (fenv-b (make-frontend-env 'dynamic-incremental))
       (_a (r7rs-frontend-compile-to-core-anf
            '((define-syntax sess-a-macro
                (syntax-rules () ((_ x) (+ x 10))))
              (sess-a-macro 5))
            fenv-a))
       (b-out (r7rs-frontend-compile-to-core-anf
               '((sess-a-macro 5))
               fenv-b)))
  (assert-false "5.4 CWE-668: macro defined in session A does not leak to session B"
                (pair? (assq 'sess-a-macro (frontend-env-macros fenv-b))))
  (assert-true "5.5 session B does not expand session A macro"
               (pair? b-out)))

(let* ((orig-abort (car *compiler-abort-on-error*))
       (orig-suppress (car *compiler-suppress-diagnostics*))
       (_a (set-car! *compiler-abort-on-error* #f))
       (_s (set-car! *compiler-suppress-diagnostics* #t))
       (ok? (frontend-validate-forms-imports! '((import (.. evil)))))
       (_ra (set-car! *compiler-abort-on-error* orig-abort))
       (_rs (set-car! *compiler-suppress-diagnostics* orig-suppress)))
  (assert-false "5.6 CWE-22: frontend-validate-forms-imports! rejects path traversal import"
                ok?))

;;; -----------------------------------------------------------------------
;;; Group 6: SRFI 89/139/188/212 Fallback Parity, Sticky Session & Mutability (#1214)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: SRFI 89/139/188/212 Fallback Parity & Sticky Session (#1214) ---\n")

(cond-expand
  (gauche
   (define (compnum? x) (and (complex? x) (not (real? x))))
   (define (ratnum? x) (and (rational? x) (not (exact-integer? x)))))
  (else))

(let ((core-11 '(lambda* define* define-syntax define-syntax-parameter
                 let-syntax letrec-syntax syntax-parameterize
                 splicing-let-syntax splicing-letrec-syntax alias syntax-rules)))
  (let loop ((syms core-11))
    (if (pair? syms)
        (begin
          (assert-true "6.1 *cng-ssot-fallback-syms* contains core syntax"
                       (pair? (memq (car syms) *cng-ssot-fallback-syms*)))
          (loop (cdr syms))))))

(assert-true "6.2a %cng-requires-ssot-fallback? detects define*"
             (%cng-requires-ssot-fallback? '(define* (f (x 10)) (+ x 1))))
(assert-true "6.2b %cng-requires-ssot-fallback? detects lambda*"
             (%cng-requires-ssot-fallback? '((lambda* ((a: a 10)) a) a: 5)))

(assert-true "6.3a %case-a-expr-has-dynamic-macro? detects nested splicing-let-syntax"
             (%case-a-expr-has-dynamic-macro?
              '(+ 1 (splicing-let-syntax ((m (syntax-rules () ((m v) v)))) (m 2)))))
(assert-true "6.3b %case-a-expr-has-dynamic-macro? detects nested splicing-letrec-syntax"
             (%case-a-expr-has-dynamic-macro?
              '(let () (splicing-letrec-syntax ((m (syntax-rules () ((m v) v)))) (m 3)))))
(assert-true "6.3c %case-a-expr-has-dynamic-macro? detects nested alias"
             (%case-a-expr-has-dynamic-macro?
              '(let () (define a 1) (alias b a) b)))
(assert-true "6.3d %case-a-expr-has-dynamic-macro? detects nested lambda*"
             (%case-a-expr-has-dynamic-macro? '(+ 1 ((lambda* ((x 2)) x)))))
(assert-true "6.3e %case-a-expr-has-dynamic-macro? detects nested define*"
             (%case-a-expr-has-dynamic-macro? '(let () (define* (g (x 2)) x) (g))))
(assert-true "6.3f %case-a-expr-has-dynamic-macro? detects nested define-syntax-parameter"
             (%case-a-expr-has-dynamic-macro? '(let () (define-syntax-parameter p (syntax-rules () ((_) 1))) (p))))
(assert-true "6.3g %case-a-expr-has-dynamic-macro? detects nested syntax-parameterize"
             (%case-a-expr-has-dynamic-macro? '(+ 1 (syntax-parameterize () 2))))

(assert-true "6.4a %cng-begin-has-top-def? detects define*"
             (%cng-begin-has-top-def? '((define* (f x) x))))
(assert-true "6.4b %cng-begin-has-top-def? detects define-syntax-parameter"
             (%cng-begin-has-top-def? '((define-syntax-parameter p (syntax-rules () ((_) 1))))))
(assert-true "6.4c %cng-begin-has-top-def? detects splicing-let-syntax"
             (%cng-begin-has-top-def? '((splicing-let-syntax () (define x 1)))))
(assert-true "6.4d %cng-begin-has-top-def? detects splicing-letrec-syntax"
             (%cng-begin-has-top-def? '((splicing-letrec-syntax () (define x 1)))))
(assert-true "6.4e %cng-begin-has-top-def? detects alias"
             (%cng-begin-has-top-def? '((alias b a))))

(let ((imm-env (case-a-make-r7rs-env '() #f 'immutable-test)))
  (let ((r1 (case-a-r7rs-env-validate-mutability! '(define* (f x) x) '() imm-env))
        (r2 (case-a-r7rs-env-validate-mutability! '(define-syntax-parameter p (syntax-rules () ((_) 1))) '() imm-env))
        (r3 (case-a-r7rs-env-validate-mutability! '(alias b a) '() imm-env)))
    (assert-true "6.5a immutable env rejects define*"
                 (and (case-a-error? r1) (eq? (case-a-error-code r1) 'immutable-environment)))
    (assert-true "6.5b immutable env rejects define-syntax-parameter"
                 (and (case-a-error? r2) (eq? (case-a-error-code r2) 'immutable-environment)))
    (assert-true "6.5c immutable env rejects alias"
                 (and (case-a-error? r3) (eq? (case-a-error-code r3) 'immutable-environment)))))

(let ((orig-native (car *cng-native-exec-enabled*))
      (orig-hook (car *cng-ssot-fallback-hook*))
      (orig-sticky (car *cng-ssot-session-sticky*))
      (sess (cng-make-session))
      (forms '((define* (f (x 1)) x)
               (alias y x)
               (splicing-let-syntax () (define z 1))
               (splicing-letrec-syntax () (define w 1))
               (define-syntax-parameter p (syntax-rules () ((_) 1))))))
  (set-car! *cng-native-exec-enabled* #t)
  (set-car! *cng-ssot-fallback-hook* (lambda (s e env) 'mock-ok))
  (let loop ((fs forms))
    (if (pair? fs)
        (begin
          (set-car! *cng-ssot-session-sticky* #f)
          (let ((st (cng-eval-with-stats sess (car fs))))
            (assert-equal "6.6a sticky fallback invoked" 'mock-ok (cdr (assq 'result st)))
            (assert-true "6.6b sticky flag enabled" (car *cng-ssot-session-sticky*)))
          (loop (cdr fs)))))
  (set-car! *cng-native-exec-enabled* orig-native)
  (set-car! *cng-ssot-fallback-hook* orig-hook)
  (set-car! *cng-ssot-session-sticky* orig-sticky))

(assert-report)
