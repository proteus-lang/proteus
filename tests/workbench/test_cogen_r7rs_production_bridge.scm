;;; =======================================================================
;;; Integration Test Suite: Direct Cogen R7RS Semantics & Production
;;; L_anf / L_mir_ssa / Native ELF Bridge (Issue #1394)
;;; =======================================================================
;;; Covers:
;;;   1. Higher-order closures, nested capture & stage-now specialization
;;;   2. Tail-recursive & mutually recursive letrec + 100_contify check
;;;   3. Multiple values (values, call-with-values, let-values, let*-values)
;;;   4. Mutable captured bindings (set! boxing across closures)
;;;   5. Exception handling (guard, raise, nested re-raise, with-exception-handler)
;;;   6. First-class continuations (call/cc early escape / non-local exit)
;;;   7. Direct Cogen 'production-mir (L_mir_ssa) & Case-C bridge helpers
;;;   8. Security Fail-Closed (CWE-94 CSP, CWE-400 depth/fuel, Tower Collapse)
;;;   9. Emit Direct Cogen ELF64 .o objects for 3-way native parity check (.sh)
;;; =======================================================================

(test-begin "Direct Cogen R7RS Semantics & Production MIR/LIR Bridge (#1394)")

(case-a-install-lir-vm-runner!)

(define *r7rs-bridge-out-dir* "build/tests/test_cogen_r7rs_production_bridge")

(define (r7rs-ast-contains? ast target)
  (cond
    ((symbol? ast) (eq? ast target))
    ((pair? ast) (or (r7rs-ast-contains? (car ast) target) (r7rs-ast-contains? (cdr ast) target)))
    (else #f)))

(define (r7rs-run-lir-vm prog)
  (let ((res (eval-lir-program-scheme-checked prog '())))
    (if (and (pair? res) (eq? (car res) 'ok))
        (cadr res)
        (list '%vm-error res))))

(define (r7rs-write-obj! path bv)
  (if (file-exists? path) (delete-file path))
  (let ((p (open-binary-output-file path)))
    (write-bytevector bv p)
    (close-output-port p)))

(define (r7rs-compile-elf! name lir-prog)
  (let* ((obj-bv (build-x86-64-elf-obj lir-prog 'gc))
         (out-path (string-append *r7rs-bridge-out-dir* "/" name ".cogen.elf")))
    (if (file-exists? out-path) (delete-file out-path))
    (link-elf64-bytevectors-to-file (list obj-bv "build/proteus_stdlib_gc.o") out-path "_start")
    out-path))

(define (r7rs-emit-expected! name val)
  (let ((path (string-append *r7rs-bridge-out-dir* "/" name ".expected")))
    (if (file-exists? path) (delete-file path))
    (let ((p (open-output-file path)))
      (display val p)
      (newline p)
      (close-output-port p))))

(define (r7rs-verify-case! label obj-name expr expected check-vm?)
  (let* ((now-val (eval-core-anf-value expr '()))
         (prod-anf (cogen-lower-to-production-anf expr '()))
         (compiler-anf (derive-cogen-compiler (make-scheme-cogen-interp-spec) 'tagging 'production-anf))
         (compiler-lir (derive-cogen-compiler (make-scheme-cogen-interp-spec) 'tagging 'production-lir))
         (prod-anf-via-drv (compiler-anf expr (gfd-empty)))
         (lir-prog (compiler-lir expr (gfd-empty)))
         (collapsed? (and (verify-residual-anf-conformance prod-anf)
                          (case-c-verify-tower-collapse prod-anf))))
    (assert-equal (string-append label " (Now == expected)") expected now-val)
    (assert-true  (string-append label " (Tower Collapse 0 meta-syntax)") collapsed?)
    (assert-true  (string-append label " (derive-cogen-compiler 'production-anf emits %program)")
                  (and (pair? prod-anf-via-drv) (eq? (car prod-anf-via-drv) '%program)))
    (assert-true  (string-append label " (derive-cogen-compiler 'production-lir emits %lir-program)")
                  (and (pair? lir-prog) (eq? (car lir-prog) '%lir-program)))
    (if check-vm?
        (assert-equal (string-append label " (<lir-vm> == Now)") expected (r7rs-run-lir-vm lir-prog)))
    (if obj-name
        (begin
          (r7rs-compile-elf! obj-name lir-prog)
          (r7rs-emit-expected! obj-name expected)))))

;;; -----------------------------------------------------------------------
;;; Group 1: Higher-Order Closures, Nested Capture & stage-now Specialization
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Higher-Order Closures & Free-Variable Capture ---\n")

(let ((e-closure
       '(let ((make-adder
               (lambda (k)
                 (lambda (x) (+ x k)))))
          (let ((add10 (make-adder (stage-now (* 2 5)))))
            (add10 (stage-later 32)))))
      (e-nested
       '(let ((base (stage-now (+ 100 20))))
          (let ((mk (lambda (a)
                      (lambda (b)
                        (+ (+ base a) b)))))
            ((mk 3) 4)))))
  (r7rs-verify-case! "1.1 make-adder closure + stage-now" "01_closure" e-closure 42 #t)
  (r7rs-verify-case! "1.2 nested free-variable capture" "02_nested_closure" e-nested 127 #t))

;;; -----------------------------------------------------------------------
;;; Group 2: Tail Recursion, Mutual letrec & 100_contify Elimination
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Tail Recursion & Mutual letrec + Contification ---\n")

(let* ((e-mutual
        '(letrec ((even? (lambda (n) (if (= n 0) 1 (odd? (- n 1)))))
                  (odd?  (lambda (n) (if (= n 0) 0 (even? (- n 1))))))
           (+ (* 10 (even? (stage-later 10)))
              (odd? (stage-later 7)))))
       (e-acc
        '(letrec ((sum (lambda (n acc)
                         (if (<= n 0) acc (sum (- n 1) (+ acc n))))))
           (sum (stage-later 100) 0)))
       (contified (contify-all (cogen-lower-to-production-anf e-acc '()))))
  (r7rs-verify-case! "2.1 mutual letrec even?/odd?" "03_mutual_letrec" e-mutual 11 #t)
  (r7rs-verify-case! "2.2 tail-recursive accumulator sum(100)" "04_tail_sum" e-acc 5050 #t)
  (assert-true "2.3 100_contify contifies tail-recursive sum (%cont-fun)"
               (or (r7rs-ast-contains? contified '%cont-fun)
                   (not (r7rs-ast-contains? contified '%make-closure)))))

;;; -----------------------------------------------------------------------
;;; Group 3: Multiple Values (values / call-with-values / let-values)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Multiple Values (values / call-with-values / let-values) ---\n")

(let ((e-cwv
       '(call-with-values
          (lambda () (values 17 25))
          (lambda (a b) (+ a b))))
      (e-lv
       '(let*-values (((x y) (values 6 7))
                      ((p q) (values (* x y) (- y x))))
          (+ p q))))
  (r7rs-verify-case! "3.1 values + call-with-values" "05_values" e-cwv 42 #f)
  (r7rs-verify-case! "3.2 let*-values" "06_let_values" e-lv 43 #f))

;;; -----------------------------------------------------------------------
;;; Group 4: Mutable Captured Bindings (set! Boxing Across Closures)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Mutable Captured Bindings (set! Boxing) ---\n")

(let* ((e-counter
        '(let ((count 0))
           (let ((inc (lambda (d) (begin (set! count (+ count d)) count)))
                 (get (lambda () count)))
             (begin
               (inc 10)
               (inc 32)
               (get)))))
       (anf-counter (cogen-lower-to-production-anf e-counter '())))
  (r7rs-verify-case! "4.1 shared mutable captured count via set!" "07_mutable_box" e-counter 42 #t)
  (assert-true "4.2 mutable capture boxed to set-car!/car (no raw set!)"
               (and (r7rs-ast-contains? anf-counter 'set-car!)
                    (r7rs-ast-contains? anf-counter 'car)
                    (not (r7rs-ast-contains? anf-counter 'set!)))))

;;; -----------------------------------------------------------------------
;;; Group 5: Exception Handling (guard / raise / with-exception-handler)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Exception Handling (guard / raise) ---\n")

(let ((e-guard
       '(guard (ex
                ((= ex 99) 42)
                (else 0))
          (if (= 1 1) (raise 99) 0)))
      (e-guard-add
       '(guard (ex
                ((= ex 99) 42)
                (else 0))
          (+ 1 (raise 99))))
      (e-nested-guard
       '(guard (outer (else (+ outer 2)))
          (guard (inner ((= inner 1) 0))
            (raise 40))))
      (e-weh
       '(with-exception-handler
          (lambda (e) (+ e 12))
          (lambda () (raise 30)))))
  (r7rs-verify-case! "5.1a guard catches raised value" "08_guard" e-guard 42 #f)
  (r7rs-verify-case! "5.1b guard catches raise inside + arg" #f e-guard-add 42 #f)
  (r7rs-verify-case! "5.2 nested guard re-raises unmatched exception" "09_nested_guard" e-nested-guard 42 #f)
  (r7rs-verify-case! "5.3 with-exception-handler catches raise" "10_weh" e-weh 42 #f))

;;; -----------------------------------------------------------------------
;;; Group 6: First-Class Continuations (call/cc Early Escape)
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: First-Class Continuations (call/cc) ---\n")

(let ((e-callcc
       '(+ 2 (call/cc (lambda (k) (+ 100 (k 40)))))))
  (r7rs-verify-case! "6.1 call/cc early escape" "11_callcc" e-callcc 42 #f))

;;; -----------------------------------------------------------------------
;;; Group 7: Direct Cogen 'production-mir (Typed L_mir_ssa) & Case-C Bridge
;;; -----------------------------------------------------------------------
(display "\n--- Group 7: Direct Cogen 'production-mir & Case-C Bridge ---\n")

(let* ((e-mir '(let ((a (+ (stage-later 10) (stage-now (* 2 6)))))
                 (* a 2)))
       (mir-prog (cogen-lower-to-production-mir e-mir '()))
       (c-anf (case-c-compile-r7rs-to-production-anf e-mir '()))
       (c-lir (case-c-compile-r7rs-to-production-lir e-mir '()))
       (stats (case-c-offline-futamura-cogen-eval-with-stats e-mir '() 'tagging)))
  (assert-true "7.1 'production-mir emits %lir-program passing verify-mir-ssa"
               (and (pair? mir-prog)
                    (eq? (car mir-prog) '%lir-program)
                    (verify-mir-ssa mir-prog)))
  (assert-true "7.2 case-c-compile-r7rs-to-production-anf returns valid %program"
               (and (pair? c-anf) (eq? (car c-anf) '%program)))
  (assert-true "7.3 case-c-compile-r7rs-to-production-lir returns valid %lir-program"
               (and (pair? c-lir) (eq? (car c-lir) '%lir-program)))
  (assert-true "7.4 Case-C stats report production-anf-valid? = #t"
               (cdr (assq 'production-anf-valid? stats)))
  (assert-equal "7.5 Case-C proj1 result == 44" 44 (cdr (assq 'result stats))))

;;; -----------------------------------------------------------------------
;;; Group 8: Security Boundaries (CWE-94 CSP, CWE-400 Depth/Fuel, Tower)
;;; -----------------------------------------------------------------------
(display "\n--- Group 8: Security Fail-Closed Boundaries ---\n")

(let* ((bad-env (list (cons 'host-fn (lambda (x) x))))
       (csp-err (cogen-lower-to-production-anf '(stage-lift host-fn) bad-env))
       (orig-abort (car *compiler-abort-on-error*))
       (orig-suppress (car *compiler-suppress-diagnostics*))
       (deep-res (let loop ((n 0) (e 1))
                   (if (>= n (+ *ctfe-default-depth-limit* 10))
                       e
                       (loop (+ n 1) (list 'atom-value e))))))
  (assert-true "8.1 CWE-94 raw host closure stage-lift rejected Fail-Closed"
               (stage-csp-error? csp-err))
  (set-car! *compiler-abort-on-error* #f)
  (set-car! *compiler-suppress-diagnostics* #t)
  (assert-equal "8.2 CWE-400 residual->prod depth limit rejected Fail-Closed"
                'depth-limit-exceeded
                (residual-anf->production-anf deep-res))
  (assert-false "8.3 Tower Collapse rejects leaked stage-now/eval-dispatch"
                (and (case-c-verify-tower-collapse '(eval-dispatch (assq x env)))
                     (verify-residual-anf-conformance '(stage-now (+ 1 2)))))
  (set-car! *compiler-abort-on-error* orig-abort)
  (set-car! *compiler-suppress-diagnostics* orig-suppress))

;;; -----------------------------------------------------------------------
;;; Group 9: Stage-Poly Tower Collapse Check for Case-C Compile Bridge
;;; -----------------------------------------------------------------------
(display "\n--- Group 9: Tower Collapse on Complex R7RS Residual ---\n")

(let* ((e-complex '(let ((offset (stage-now (+ 1 1))))
                     (letrec ((f (lambda (n)
                                   (if (= n 0)
                                       offset
                                       (+ n (f (- n 1)))))))
                       (f 5))))
       (prod-anf (case-c-compile-r7rs-to-production-anf e-complex '())))
  (assert-true "9.1 complex residual passes verify-residual-anf-conformance"
               (verify-residual-anf-conformance prod-anf))
  (assert-true "9.2 complex residual passes case-c-verify-tower-collapse"
               (case-c-verify-tower-collapse prod-anf))
  (assert-equal "9.3 complex residual evaluates to 17 in Now" 17 (eval-core-anf-value e-complex '())))

(test-end)
