;;; =======================================================================
;;; Regression Test Suite: Parallel `let` Scoping in lir-compile-let &
;;; Sound TBAA Load Invalidation / Shadowing Defense in Pass 120b (#1453)
;;; Zero-Gauche, lint_sexpr compliant, compiled natively via AOT ELF.
;;; =======================================================================

(define *fail-count* (cons 0 '()))
(define *pass-count* (cons 0 '()))

(define (assert-eq label expected actual)
  (if (equal? expected actual)
      (begin
        (set-car! *pass-count* (+ (car *pass-count*) 1))
        (display "  [PASS] ") (display label) (newline))
      (begin
        (set-car! *fail-count* (+ (car *fail-count*) 1))
        (display "  [FAIL] ") (display label)
        (display " expected=") (write expected)
        (display " actual=") (write actual) (newline))))

;;; Global mutable boxes (mirrors driver.scm CLI flag boxes)
(define *box-mode* (cons #t '()))
(define *box-interp* (cons #f '()))
(define *box-gram* (cons "tensor.peg" '()))
(define *box-in* (cons "saxpy.tensor" '()))
(define *box-gpu* (cons "ptx,wgsl" '()))
(define *box-pkg* (cons #f '()))
(define *box-state* (cons "INIT" '()))
(define *box-alt* (cons "ALT" '()))
(define *box-vec* (cons (vector 1 2 3) '()))

;; Non-inlined helpers (recursive / mutable state)
(define *fmt-calls* (cons 0 '()))
(define (get-fmt)
  (set-car! *fmt-calls* (+ (car *fmt-calls*) 1))
  "human")

(define (mutate-state! val)
  (set-car! *box-state* val)
  val)

(define (sink6 a b c d e f)
  (set-car! *fmt-calls* (+ (car *fmt-calls*) 1))
  (string-append a "|" b "|" c "|" d "|" e "|" f))

(define (opaque-add x)
  (if (= (car *fmt-calls*) -999) 0 (+ x 1)))

;;; Test 1: Exact driver.scm pattern (repeated (car *box-gpu*) across cond & 6-arg call)
(define (test1-driver-pattern cli-in cli-out)
  (let* ((prep (if (and (car *box-mode*)
                        (not (car *box-pkg*))
                        (not (car *box-gpu*)))
                   (mutate-state! "PREP")
                   #f)))
    (if (and (car *box-mode*) (not prep))
        (let ((eff (or (car *box-interp*) cli-in)))
          (cond
            ((car *box-gpu*)
             (sink6 eff
                    (car *box-gram*)
                    (car *box-in*)
                    cli-out
                    (car *box-gpu*)
                    (get-fmt)))
            (else "ELSE")))
        "SKIP")))

;;; Test 2: High register pressure (24 live locals across nested calls & repeated box car)
(define (test2-high-pressure p)
  (let* ((a1 (opaque-add p)) (a2 (opaque-add a1)) (a3 (opaque-add a2)) (a4 (opaque-add a3))
         (a5 (opaque-add a4)) (a6 (opaque-add a5)) (a7 (opaque-add a6)) (a8 (opaque-add a7))
         (b1 (opaque-add a8)) (b2 (opaque-add b1)) (b3 (opaque-add b2)) (b4 (opaque-add b3))
         (b5 (opaque-add b4)) (b6 (opaque-add b5)) (b7 (opaque-add b6)) (b8 (opaque-add b7))
         (c1 (opaque-add b8)) (c2 (opaque-add c1)) (c3 (opaque-add c2)) (c4 (opaque-add c3))
         (c5 (opaque-add c4)) (c6 (opaque-add c5)) (c7 (opaque-add c6)) (c8 (opaque-add c7))
         (g (car *box-gpu*))
         (s (if g
                (sink6 (car *box-gram*) (car *box-in*) (car *box-gpu*) (car *box-alt*) (car *box-gpu*) (get-fmt))
                "NO")))
    (if (= (+ (+ (+ a1 a8) (+ b1 b8)) (+ c1 c8)) (+ (* p 6) 75))
        s
        "SUM-MISMATCH")))

;;; Test 3: Parallel `let` shadowing (binding 2 MUST see outer `x`, not binding 1's `x`)
(define (test3-parallel-let-shadow)
  (let ((x (car *box-gpu*)))
    (let ((x (car *box-gram*))
          (y (car *box-gpu*))
          (z x))
      (string-append x "|" y "|" z))))

;;; Test 4: TBAA invalidation across let RHS call, if test mutation, and begin call
(define (test4-invalidate-let-call)
  (set-car! *box-state* "OLD")
  (let ((before (car *box-state*)))
    (let ((_ (mutate-state! "NEW")))
      (string-append before "->" (car *box-state*)))))

(define (test4-invalidate-if-test)
  (set-car! *box-state* "OLD2")
  (let ((before (car *box-state*)))
    (if (string? (mutate-state! "NEW2"))
        (string-append before "->" (car *box-state*))
        "FAIL")))

(define (test4-invalidate-begin-set-car)
  (set-car! *box-state* "OLD3")
  (let ((before (car *box-state*)))
    (begin
      (set-car! *box-state* "NEW3")
      (string-append before "->" (car *box-state*)))))

(define (test4-invalidate-nested-let-rhs)
  (set-car! *box-state* "OLD4")
  (let ((before (car *box-state*)))
    (let ((ignored (begin (set-car! *box-state* "NEW4") 1)))
      (if (= ignored 1)
          (string-append before "->" (car *box-state*))
          "FAIL"))))

;;; Test 5: GC allocation inside later binding of multi-binding `let` keeps earlier slot alive
(define (alloc-churn n acc)
  (if (<= n 0)
      acc
      (alloc-churn (- n 1) (cons n acc))))

(define (test5-gc-root-in-let)
  (let ((first-list (list 10 20 30 40))
        (second-list (alloc-churn 200 '())))
    (+ (car first-list)
       (+ (car (cdr first-list))
          (length second-list)))))

(display "=== [test_regalloc_global_box_spill] Issue #1453 Regression Suite ===\n")
(assert-eq "1. driver.scm pattern keeps *box-gpu* in arg5"
           "interp.scm|tensor.peg|saxpy.tensor|out.dir|ptx,wgsl|human"
           (test1-driver-pattern "interp.scm" "out.dir"))
(assert-eq "2. high register pressure (24 live locals + 6-arg call)"
           "tensor.peg|saxpy.tensor|ptx,wgsl|ALT|ptx,wgsl|human"
           (test2-high-pressure 0))
(assert-eq "3. parallel let shadowing reads outer x"
           "tensor.peg|ptx,wgsl|ptx,wgsl"
           (test3-parallel-let-shadow))
(assert-eq "4a. invalidate car across let RHS call"
           "OLD->NEW"
           (test4-invalidate-let-call))
(assert-eq "4b. invalidate car across if test mutation"
           "OLD2->NEW2"
           (test4-invalidate-if-test))
(assert-eq "4c. invalidate car across begin set-car!"
           "OLD3->NEW3"
           (test4-invalidate-begin-set-car))
(assert-eq "4d. invalidate car across nested let RHS begin set-car!"
           "OLD4->NEW4"
           (test4-invalidate-nested-let-rhs))
(assert-eq "5. earlier binding slot remains valid GC root during later RHS alloc"
           230
           (test5-gc-root-in-let))

(display "Passed: ") (display (car *pass-count*))
(display ", Failed: ") (display (car *fail-count*)) (newline)
(if (> (car *fail-count*) 0)
    (exit 1)
    (exit 0))
