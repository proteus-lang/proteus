;;; =======================================================================
;;; Proteus Test Suite: Axiom define-semantics SSOT Derivation (#1340)
;;; Verifies:
;;;   1. Soundness across all 12 pilot opcodes (concretize(sym) == eval)
;;;   2. Dual-mode derivation via expand-dsl-forms on a fresh DSL
;;;   3. Static exhaustiveness checker (missing / duplicate / unknown)
;;;   4. Parity with lir_semantics.scm and symexec.scm term shapes
;;;   5. CWE-400 bounded depth check
;;; =======================================================================

(define (%sem-test-has-code? code)
  (let loop ((ds (diagnostic-collected-list)))
    (if (null? ds)
        #f
        (if (eq? (diagnostic-code (car ds)) code)
            #t
            (loop (cdr ds))))))

(define (%sem-test-clear!)
  (reset-diagnostic-state!)
  (reset-proof-state!)
  (set-car! *compiler-in-error* #f))

(test-begin "Axiom define-semantics SSOT Derivation (#1340)")

;; -----------------------------------------------------------------------
;; 1. Pilot 12-Opcode Soundness: concretize(sym-step) == eval-op
;; -----------------------------------------------------------------------
(let ((test-mem '((16 . 999) (24 . 12345)))
      (bin-ops '(add sub mul and or xor shl shr eq lt))
      (pairs '((0 0) (1 1) (42 7) (255 15) (1000000 3))))
  (for-each
   (lambda (op)
     (for-each
      (lambda (ab)
        (let* ((a (car ab))
               (b (cadr ab))
               (conc (pilot-lir-core-eval-op op test-mem (list a b)))
               (sym (pilot-lir-core-sym-step op '(sym-mem init) '(sa sb)))
               (sym-conc (semantics-concretize-sym-expr
                          sym (list (cons 'sa a) (cons 'sb b)) test-mem *sem-max-depth*)))
          (assert-equal "Test 1: soundness match" conc sym-conc)))
      pairs))
   bin-ops)
  ;; Memory load & store soundness
  (let* ((c-ld (pilot-lir-core-eval-op 'load test-mem '(16)))
         (s-ld (pilot-lir-core-sym-step 'load '(sym-mem init) '(addr)))
         (sc-ld (semantics-concretize-sym-expr s-ld '((addr . 16)) test-mem *sem-max-depth*)))
    (assert-equal "Test 1: load soundness" 999 c-ld)
    (assert-equal "Test 1: load sym == conc" c-ld sc-ld))
  (let* ((c-st (pilot-lir-core-eval-op 'store test-mem '(32 777)))
         (s-st (pilot-lir-core-sym-step 'store '(sym-mem init) '(addr val)))
         (sc-st (semantics-concretize-sym-expr s-st '((addr . 32) (val . 777)) test-mem *sem-max-depth*)))
    (assert-equal "Test 1: store soundness" c-st sc-st)))

;; -----------------------------------------------------------------------
;; 2. Dual Derivation via expand-dsl-forms on Fresh define-semantics
;; -----------------------------------------------------------------------
(%sem-test-clear!)
(let* ((forms (expand-dsl-forms
               '((define-semantics mini-sem
                   :for mini-lang
                   (state (regs) (mem))
                   :exhaustive #t
                   :opcodes (add xor)
                   (rule (add a b) => (add64 a b))
                   (rule (xor a b) => (xor64 a b))))))
       (env (interaction-environment)))
  (assert-equal "Test 2: 0 errors on valid exhaustive define-semantics" 0 (proof-error-count))
  (for-each (lambda (f) (eval f env)) forms)
  (let ((c-add (eval '(mini-sem-eval-op 'add '() '(19 23)) env))
        (s-add (eval '(mini-sem-sym-step 'add '(sym-mem init) '(x y)) env))
        (c-xor (eval '(mini-sem-eval-op 'xor '() '(255 15)) env))
        (s-xor (eval '(mini-sem-sym-step 'xor '(sym-mem init) '(x y)) env)))
    (assert-equal "Test 2: derived eval-op add" 42 c-add)
    (assert-equal "Test 2: derived sym-step add shape" '(sym-add x y) s-add)
    (assert-equal "Test 2: derived eval-op xor" 240 c-xor)
    (assert-equal "Test 2: derived sym-step xor shape" '(sym-xor x y) s-xor)))

;; -----------------------------------------------------------------------
;; 3. Static Exhaustiveness Checker (missing / duplicate / unknown)
;; -----------------------------------------------------------------------
(%sem-test-clear!)
(expand-dsl-forms
 '((define-semantics bad-missing
     :for bad-lang
     (state (regs) (mem))
     :exhaustive #t
     :opcodes (add xor)
     (rule (add a b) => (add64 a b)))))
(assert-true "Test 3a: missing opcode triggers error" (> (proof-error-count) 0))
(assert-true "Test 3a: SEM-EXHAUSTIVE-001 emitted" (%sem-test-has-code? 'SEM-EXHAUSTIVE-001))

(%sem-test-clear!)
(expand-dsl-forms
 '((define-semantics bad-dup
     :for bad-lang
     (state (regs) (mem))
     :exhaustive #t
     :opcodes (add)
     (rule (add a b) => (add64 a b))
     (rule (add a b) => (sub64 a b)))))
(assert-true "Test 3b: duplicate rule triggers error" (> (proof-error-count) 0))
(assert-true "Test 3b: SEM-EXHAUSTIVE-001 emitted on dup" (%sem-test-has-code? 'SEM-EXHAUSTIVE-001))

(%sem-test-clear!)
(let ((chk (semantics-check-exhaustiveness '(add) '((extra (a b) (add64 a b))))))
  (assert-equal "Test 3c: unknown opcode detected" 'err (car chk)))

;; -----------------------------------------------------------------------
;; 4. Parity with lir_semantics.scm & symexec.scm Term Shapes
;; -----------------------------------------------------------------------
(assert-equal "Test 4: 64-bit modular sub wrap parity"
              (lir-sem-u64 (- 0 1))
              (pilot-lir-core-eval-op 'sub '() '(0 1)))
(assert-equal "Test 4: 64-bit modular and parity"
              (lir-sem-u64-and 255 170)
              (pilot-lir-core-eval-op 'and '() '(255 170)))
(assert-equal "Test 4: sym-add matches symexec convention"
              '(sym-add (sym-in %r0) (sym-in %r1))
              (pilot-lir-core-sym-step 'add '(sym-mem init) '((sym-in %r0) (sym-in %r1))))

;; -----------------------------------------------------------------------
;; 5. CWE-400 Depth Bound Guard
;; -----------------------------------------------------------------------
(let ((deep (let loop ((i 0) (e 'x))
              (if (>= i 300) e (loop (+ i 1) (list 'sym-add e 1))))))
  (let ((res (semantics-concretize-sym-expr deep '((x . 1)) '() *sem-max-depth*)))
    (assert-equal "Test 5: CWE-400 depth limit returns err" '(err SEM-DEPTH-LIMIT) res)))

(test-end)
