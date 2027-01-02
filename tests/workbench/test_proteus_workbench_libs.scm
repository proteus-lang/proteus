;;; =======================================================================
;;; Multi-Mode E2E Suite: (proteus workbench) Standard Library Family
;;; Verifies Stage-Polymorphism, Tower Collapse, Frames, PEG & Dual Span
;;; Across All 4 Interpreter Modes + Native AOT ELF64 (Issue #1134)
;;; =======================================================================

(import
  (scheme base)
  (scheme write)
  (proteus workbench))

(define (%check cond-val msg)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (%str-contains? s sub)
  (let ((n (string-length s))
        (m (string-length sub)))
    (if (= m 0)
        #t
        (let loop ((i 0))
          (if (> (+ i m) n)
              #f
              (let inner ((j 0))
                (if (= j m)
                    #t
                    (if (char=? (string-ref s (+ i j)) (string-ref sub j))
                        (inner (+ j 1))
                        (loop (+ i 1))))))))))

;; 1. Stage-polymorphic Now vs Later parity & Tower Collapse
(let* ((prog '(let ((a (+ x 5))) (* a 2)))
       (now-val (wb-eval-now '((x . 10)) prog))
       (res-code (wb-specialize '() prog)))
  (%check (= now-val 30) "wb-eval-now computes 30")
  (%check (equal? res-code '(let ((a (+ x 5))) (* a 2)))
          "wb-specialize folds cleanly without dispatch")
  (%check (stage-verify-tower-collapse res-code)
          "tower collapse passes on residual code")
  (%check (not (stage-verify-tower-collapse '(eval-dispatch (assq x env))))
          "tower collapse rejects eval-dispatch/assq"))

;; 2. Compile-time constant folding in stage primitives
(let ((folded (stage-if (stage-gt (stage-const 10) (stage-const 3))
                        (lambda () (stage-mul (stage-add (stage-const 2) (stage-const 5)) (stage-const 6)))
                        (lambda () (stage-const 0)))))
  (%check (stage-now? folded) "constant condition & arithmetic fold at Now stage")
  (%check (= (stage-now-value folded) 42) "folded value equals 42"))

;; 3. Custom evaluator wrapper parity
(let* ((ev (wb-make-evaluator
            (lambda (ast mode)
              (if (eq? mode 'now)
                  (wb-eval-now '((k . 7)) ast)
                  (wb-specialize '() ast)))))
       (r-now (wb-eval-now ev '(+ k 35)))
       (r-lat (wb-specialize ev '(+ k 35))))
  (%check (= r-now 42) "custom evaluator now computes 42")
  (%check (equal? r-lat '(+ k 35)) "custom evaluator later residual matches"))

;; 4. Static guest frame slots
(let ((fr (wb-frame-empty)))
  (let ((i0 (wb-frame-alloc-slot! fr 'threat))
        (i1 (wb-frame-alloc-slot! fr 'score)))
    (%check (= i0 0) "slot 0 allocated")
    (%check (= i1 1) "slot 1 allocated")
    (%check (= (wb-frame-alloc-slot! fr 'threat) 0) "idempotent slot lookup")
    (%check (= (wb-frame-slot-count fr) 2) "slot count == 2")
    (%check (equal? (wb-frame-emit-ref 'f i1) '(vector-ref f 1)) "emit-ref")
    (%check (equal? (wb-frame-emit-set! 'f i0 'val) '(vector-set! f 0 val)) "emit-set!")))

;; 5. PEG rule parser & Dual Source Span diagnostics (human + sexpr)
(let* ((rules (wb-parse-peg-rules "# Mini DSL\nentry = let_stmt / expr\nexpr = term (('+' / '-') term)*\n"))
       (ds (wb-make-dual-span "guest.dsl" 4 9 "interp.scm" 28 3))
       (sx (wb-emit-diagnostic-sexpr 'DSL-SYNTAX 'error ds "unexpected token"))
       (hu (wb-format-diagnostic-human 'DSL-SYNTAX 'error ds "unexpected token")))
  (%check (= (length rules) 2) "parsed 2 PEG rules")
  (%check (wb-dual-span? ds) "dual span record predicate")
  (%check (%str-contains? sx "(dual-span (interp-file \"interp.scm\") (interp-line 28) (interp-col 3))")
          "sexpr diagnostic contains dual-span")
  (%check (%str-contains? hu "guest.dsl:4:9: error[DSL-SYNTAX]")
          "human diagnostic starts with guest span"))

;; 6. Stream / CPS zero-AST lowering & transactional sink rollback (Issue #1362)
(let* ((sink (make-stage-stream-sink))
       (res (wb-stream-specialize '((k . 7)) "(k + 3) * (x + 2)" sink))
       (folded (wb-stream-specialize '((a . 1)) "a ? (20 + 22) : (x + 99)" sink))
       (folded0 (wb-stream-specialize '((a . 0)) "a ? (x + 99) : (40 + 2)" sink))
       (stats (stage-stream-stats sink)))
  (%check (equal? res '(* 10 (+ x 2))) "wb-stream-specialize folds static subtree in 1 pass")
  (%check (equal? folded 42) "wb-stream-specialize eliminates dead else branch")
  (%check (equal? folded0 42) "wb-stream-specialize treats 0 as false in ternary")
  (%check (= (cdr (assq 'ast-allocs stats)) 0) "stream sink records 0 AST allocs")
  (%check (>= (cdr (assq 'rollbacks stats)) 2) "dead ternary branches triggered rollback")
  (%check (stage-verify-tower-collapse res) "tower collapse passes on stream output"))

(display "PASS\n")
