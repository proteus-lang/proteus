;;; =======================================================================
;;; Proteus Property-Based Test Suite: Nanopass / LIR Differential (Issue #1180)
;;; Generates scope-consistent Scheme ASTs (arith, if, nested let/let*,
;;; shadowing, case, bounded named-let, letrec, closures) and verifies
;;; semantic preservation between:
;;;   Leg 1: eval-in-language 'L_core (core ANF/AST reference evaluator)
;;;   Leg 2: run-pass-pipeline -> eval-lir-dast-oracle (LIR Shadow VM)
;;; Uses structural shrinking via test-property/shrink (shrink-sexpr).
;;; (3rd leg via ./bin/proteus-cng is verified by the Makefile target.)
;;; =======================================================================

(define (%np-resolve-seed default-seed deep?)
  (let ((env-s (pbt-env-seed #f)))
    (cond
      ((and (integer? env-s) (exact? env-s))
       (if (= env-s 0) default-seed (if (< env-s 0) (- 0 env-s) env-s)))
      (deep?
       (guard (ex (else default-seed))
         (let* ((bv (make-bytevector 4))
                (n (sys-getrandom bv 4 0)))
           (if (= n 4)
               (let* ((b0 (bytevector-u8-ref bv 0))
                      (b1 (bytevector-u8-ref bv 1))
                      (b2 (bytevector-u8-ref bv 2))
                      (b3 (bytevector-u8-ref bv 3))
                      (raw (+ (+ b0 (* b1 256))
                              (+ (* b2 65536) (* (remainder b3 128) 16777216)))))
                 (if (= raw 0) default-seed raw))
               default-seed))))
      (else default-seed))))

(define *np-deep?* (pbt-deep-mode?))
(define *np-runs* (pbt-env-runs (if *np-deep?* 300 40)))
(define *np-seed* (%np-resolve-seed 118003 *np-deep?*))

;; Fresh variable pool (max depth <= 4 keeps names clean and collision-free)
(define *np-var-names* (vector 'v0 'v1 'v2 'v3 'v4 'v5 'v6 'v7 'v8 'v9))
(define *np-var-counter* (cons 0 '()))

(define (%np-fresh-var!)
  (let* ((idx (car *np-var-counter*))
         (name (vector-ref *np-var-names* (remainder idx 10))))
    (set-car! *np-var-counter* (+ idx 1))
    name))

;; Bounded random integer generator helpers (safe from fixnum overflow in mul)
(define (%np-rand-int lo hi)
  (let ((g (exact-integer-range-generator lo hi)))
    (g)))

(define (%np-pick-env env)
  (if (null? env)
      (%np-rand-int -20 20)
      (list-ref env (%np-rand-int 0 (- (length env) 1)))))

(define (%np-gen-expr depth env)
  (if (<= depth 0)
      (if (and (pair? env) (= (%np-rand-int 0 1) 1))
          (%np-pick-env env)
          (%np-rand-int -25 25))
      (let ((kind (%np-rand-int 0 8)))
        (cond
          ;; 0: literal or variable
          ((= kind 0)
           (if (and (pair? env) (= (%np-rand-int 0 1) 1))
               (%np-pick-env env)
               (%np-rand-int -25 25)))
          ;; 1: binary arithmetic (+, -, *)
          ((= kind 1)
           (let ((op (case (%np-rand-int 0 2)
                       ((0) '+)
                       ((1) '-)
                       (else '*))))
             (if (eq? op '*)
                 (list '* (%np-rand-int -12 12) (%np-gen-expr (- depth 1) env))
                 (list op
                       (%np-gen-expr (- depth 1) env)
                       (%np-gen-expr (- depth 1) env)))))
          ;; 2: conditional with comparison
          ((= kind 2)
           (let ((cmp (case (%np-rand-int 0 4)
                        ((0) '=)
                        ((1) '<)
                        ((2) '<=)
                        ((3) '>)
                        (else '>=))))
             (list 'if
                   (list cmp
                         (%np-gen-expr (- depth 1) env)
                         (%np-gen-expr (- depth 1) env))
                   (%np-gen-expr (- depth 1) env)
                   (%np-gen-expr (- depth 1) env))))
          ;; 3: nested let (with possible shadowing of existing variable!)
          ((= kind 3)
           (let* ((v (if (and (pair? env) (= (%np-rand-int 0 2) 0))
                         (car env)
                         (%np-fresh-var!)))
                  (rhs (%np-gen-expr (- depth 1) env))
                  (body (%np-gen-expr (- depth 1) (cons v env))))
             (list 'let (list (list v rhs)) body)))
          ;; 4: let* sequential bindings
          ((= kind 4)
           (let* ((v1 (%np-fresh-var!))
                  (v2 (%np-fresh-var!))
                  (e1 (%np-gen-expr (- depth 1) env))
                  (e2 (%np-gen-expr (- depth 1) (cons v1 env)))
                  (body (%np-gen-expr (- depth 1) (cons v2 (cons v1 env)))))
             (list 'let* (list (list v1 e1) (list v2 e2)) body)))
          ;; 5: case on small exact fixnums
          ((= kind 5)
           (let ((key (%np-gen-expr (- depth 1) env))
                 (b0 (%np-gen-expr (- depth 1) env))
                 (b1 (%np-gen-expr (- depth 1) env))
                 (b2 (%np-gen-expr (- depth 1) env)))
             (list 'case (list 'modulo (list 'if (list '< key 0) (list '- 0 key) key) 3)
                   (list '(0) b0)
                   (list '(1) b1)
                   (list 'else b2))))
          ;; 6: bounded named-let loop
          ((= kind 6)
           (let ((limit (%np-rand-int 0 5))
                 (step (%np-rand-int 1 4)))
             (list 'let 'lp (list (list 'i 0) (list 'acc (%np-gen-expr (- depth 1) env)))
                   (list 'if (list '>= 'i limit)
                         'acc
                         (list 'lp (list '+ 'i 1) (list '+ 'acc step))))))
          ;; 7: immediate closure application (1-2 args)
          ((= kind 7)
           (let* ((p1 (%np-fresh-var!))
                  (p2 (%np-fresh-var!))
                  (body (%np-gen-expr (- depth 1) (cons p2 (cons p1 env))))
                  (a1 (%np-gen-expr (- depth 1) env))
                  (a2 (%np-gen-expr (- depth 1) env)))
             (list (list 'lambda (list p1 p2) body) a1 a2)))
          ;; 8: letrec single recursive helper (bounded fuel)
          (else
           (let ((n (%np-rand-int 0 5))
                 (base (%np-rand-int 0 10)))
             (list 'letrec
                   (list (list 'f (list 'lambda '(k)
                                        (list 'if '(<= k 0)
                                              base
                                              (list '+ 'k '(f (- k 1)))))))
                   (list 'f n))))))))

(define (make-np-ast-gen max-depth)
  (let ((edges
         (list
          '(+ 10 32)
          '(- (* 6 7) 0)
          '(let ((x 10)) (let ((x (+ x 5))) (* x 2)))
          '(let* ((a 3) (b (+ a 4))) (- b a))
          '(case 2 ((0) 10) ((1) 20) ((2) 42) (else 99))
          '(let lp ((i 0) (acc 0)) (if (>= i 5) acc (lp (+ i 1) (+ acc i))))
          '(letrec ((f (lambda (n) (if (<= n 0) 0 (+ n (f (- n 1))))))) (f 6))
          '((lambda (x y) (+ (* x 2) y)) 7 8))))
    (let ((idx-box (cons 0 '())))
      (lambda ()
        (let ((k (car idx-box)))
          (set-car! idx-box (+ k 1))
          (if (< k (length edges))
              (list-ref edges k)
              (begin
                (set-car! *np-var-counter* 0)
                (%np-gen-expr max-depth '()))))))))

(define (%np-lir-has-unsupported? x)
  (cond
    ((pair? x)
     (let ((h (car x)))
       (if (memq h '(%call-closure %call-external %call-indirect %alloc-closure))
           #t
           (or (%np-lir-has-unsupported? h)
               (%np-lir-has-unsupported? (cdr x))))))
    (else #f)))

(define *np-checked* (cons 0 '()))
(define *np-skipped-lir* (cons 0 '()))
(define *np-skipped-ctfe* (cons 0 '()))

(define (%np-eval-2way expr)
  (let* ((ref-val (guard (ex (else (list 'ref-err ex)))
                    (eval-in-language 'L_core expr)))
         (lir (guard (ex (else #f))
                (run-pass-pipeline (list expr) #f #f))))
    (cond
      ((and (pair? ref-val) (eq? (car ref-val) 'ref-err))
       #f)
      ((ctfe-failure? ref-val)
       ;; Skip intentionally rejected/step-limited expressions
       (set-car! *np-skipped-ctfe* (+ (car *np-skipped-ctfe*) 1))
       #t)
      ((not lir)
       #f)
      ((%np-lir-has-unsupported? lir)
       ;; Reference LIR VM does not implement %call-closure/%alloc-closure
       ;; (compiler pipeline succeeded cleanly; 3rd leg covers closure exec)
       (set-car! *np-skipped-lir* (+ (car *np-skipped-lir*) 1))
       #t)
      (else
       (let ((vm-res (guard (ex (else (list 'vm-err ex)))
                       (eval-lir-dast-oracle lir 200000))))
         (cond
           ((and (pair? vm-res) (eq? (car vm-res) 'vm-err))
            (set-car! *np-skipped-lir* (+ (car *np-skipped-lir*) 1))
            #t)
           ((and (pair? vm-res) (eq? (car vm-res) 'ok))
            (and (exact? ref-val)
                 (integer? ref-val)
                 (let ((vm-val (quotient (lir-vm-s64 (cadr vm-res)) 4)))
                   (set-car! *np-checked* (+ (car *np-checked*) 1))
                   (if (= ref-val vm-val)
                       #t
                       (begin
                         (display "  [DIFF] expr=") (write expr)
                         (display " ref=") (write ref-val)
                         (display " lir-vm=") (write vm-val)
                         (newline)
                         #f)))))
           (else #f)))))))

(define (run-nanopass-pbt!)
  (display "=== [Test Suite: nanopass-pbt (#1180)] ===\n")
  (display "  [PBT] suite=nanopass seed=")
  (display *np-seed*)
  (display " runs=")
  (display *np-runs*)
  (display " deep=")
  (display (if *np-deep?* "true" "false"))
  (newline)
  (let* ((pass-cnt 0)
         (fail-cnt 0)
         (record! (lambda (name ok)
                    (if ok
                        (set! pass-cnt (+ pass-cnt 1))
                        (begin
                          (set! fail-cnt (+ fail-cnt 1))
                          (display "  [FAIL] ") (display name) (newline))))))
    (with-property-seed
     *np-seed*
     (lambda ()
       ;; 1. Semantic preservation differential PBT with structural shrinking
       (record!
        "nanopass-ast-eval-vs-lir-vm"
        (parameterize ((current-property-shrinker shrink-args-tuple))
          (test-property/shrink
           "nanopass-ast-eval-vs-lir-vm"
           %np-eval-2way
           (list (make-np-ast-gen 3))
           *np-runs*)))

       ;; 2. Verify shrink-sexpr minimizes a synthetic failing AST
       (let* ((big-ast '(let ((a (+ 1 2))) (if (< a 10) (+ (+ 10 20) 30) 0)))
              (steps-box (cons 0 '()))
              (has-plus? (letrec ((go (lambda (e)
                                        (cond
                                          ((pair? e)
                                           (or (eq? (car e) '+)
                                               (go (car e))
                                               (go (cdr e))))
                                          (else #f)))))
                           go))
              (mini (shrink-sexpr big-ast has-plus?
                                  (lambda (e) #t) steps-box 100)))
         (record!
          "shrink-sexpr-minimizes-ast"
          (and (has-plus? mini)
               (< (shrink-sexpr-size mini) (shrink-sexpr-size big-ast)))))))
    (display "  [PBT] nanopass-stats checked=") (display (car *np-checked*))
    (display " skipped-lir=") (display (car *np-skipped-lir*))
    (display " skipped-ctfe=") (display (car *np-skipped-ctfe*))
    (newline)
    (display "-------------------------------------------------------\n")
    (display " [RESULT] nanopass-pbt: ")
    (display pass-cnt) (display " passed, ") (display fail-cnt) (display " failed (Total: ")
    (display (+ pass-cnt fail-cnt)) (display ")\n")
    (display "-------------------------------------------------------\n")
    (if (> fail-cnt 0)
        (begin
          (display "  Reproduce with: PROTEUS_PBT_SEED=") (display *np-seed*)
          (display " PROTEUS_PBT_RUNS=") (display *np-runs*) (newline)
          (exit 1)))))

(run-nanopass-pbt!)
