;;; =======================================================================
;;; Test Suite: O(1) Integer-ID Hash-Consing DAG & mod 2^64/Carry Normalizer
;;; Issue #1357
;;; =======================================================================

(display "\n=== [Test Suite: Axiom O(1) Hash-Consing DAG & Carry Normalizer (#1357)] ===\n\n")

(define (make-norm-fuel) (cons *proof-equiv-max-steps* '()))

;; Group 1: O(1) Hash-Consing DAG & Integer ID Equality
(display "--- Group 1: O(1) Integer-ID Hash-Consing DAG ---\n")
(let* ((dag (equiv-make-dag))
       (e1 '(sym-add x y))
       (e2 '(sym-add x y))
       (e3 '(sym-add x z))
       (id1 (equiv-dag-intern! dag e1))
       (id2 (equiv-dag-intern! dag e2))
       (id3 (equiv-dag-intern! dag e3)))
  (assert-true "intern returns integer ID" (integer? id1))
  (assert-equal "identical structure shares same integer ID" id1 id2)
  (assert-true "distinct structure gets distinct ID" (not (= id1 id3)))
  (assert-equal "node count reflects unique nodes only" 2 (equiv-dag-node-count dag))
  (assert-equal "lookup-id finds existing node" id1 (equiv-dag-lookup-id dag '(sym-add x y)))
  (assert-false "lookup-id returns #f for absent node" (equiv-dag-lookup-id dag '(sym-sub x y)))
  (assert-equal "id->expr roundtrip" e1 (equiv-dag-id->expr dag id1))
  (assert-true "equiv-dag-eq? true for equal exprs" (equiv-dag-eq? dag '(sym-add x y) '(sym-add x y)))
  (assert-false "equiv-dag-eq? false for distinct exprs" (equiv-dag-eq? dag '(sym-add x y) '(sym-add x z)))
  (assert-true "canonical exprs share exact eq? pointer"
               (eq? (equiv-dag-id->expr dag id1) (equiv-dag-id->expr dag id2))))

;; Group 2: CWE-400 Node Limit Enforcement
(display "--- Group 2: CWE-400 Node Budget Limit ---\n")
(let ((dag (equiv-make-dag)))
  (let loop ((i 0))
    (if (< i (+ *proof-equiv-max-nodes* 20))
        (begin
          (equiv-dag-intern! dag (list 'sym-add 'x i))
          (loop (+ i 1)))))
  (assert-equal "DAG enforces *proof-equiv-max-nodes* cap"
                *proof-equiv-max-nodes*
                (equiv-dag-node-count dag))
  (assert-false "intern returns #f when DAG is full"
                (equiv-dag-intern! dag '(sym-add y 99999))))

;; Group 3: mod 2^64 Ring Polynomial Normalization (Zero bv_solver)
(display "--- Group 3: mod 2^64 Ring Polynomial Normalization ---\n")
(let ((old-solver (car *axiom-implication-solver*)))
  (axiom-register-implication-solver! #f)
  (let ((n (lambda (e) (equiv-norm-expr e '() '() (make-norm-fuel)))))
    ;; Distributivity: 2*(x+y) == x+y+x+y
    (assert-equal "distributivity: 2*(x+y) == x+y+x+y"
                  (n '(sym-mul 2 (sym-add x y)))
                  (n '(sym-add (sym-add x y) (sym-add x y))))
    ;; Shift -> mul + like-term combining: (x << 2) + x == 5*x
    (assert-equal "shift+like-terms: (x<<2)+x == 5*x"
                  (n '(sym-add (sym-shl x 2) x))
                  (n '(sym-mul 5 x)))
    ;; Modular additive inverse: 3*x + (2^64 - 3)*x == 0
    (assert-equal "mod 2^64 inverse: 3*x + (2^64-3)*x == 0"
                  0
                  (n '(sym-add (sym-mul 3 x) (sym-mul 18446744073709551613 x))))
    ;; Associativity & commutativity: (a+b)+c == c+(b+a)
    (assert-equal "assoc+comm: (a+b)+c == c+(b+a)"
                  (n '(sym-add (sym-add a b) c))
                  (n '(sym-add c (sym-add b a))))
    ;; Scalar distribution over sub: 4*(a-b) == 4*a - 4*b
    (assert-equal "distributivity over sub: 4*(a-b) == 4*a - 4*b"
                  (n '(sym-mul 4 (sym-sub a b)))
                  (n '(sym-sub (sym-mul 4 a) (sym-mul 4 b))))
    ;; Subtraction cancellation: (a+b)-b == a, (a-b)+b == a
    (assert-equal "(a+b)-b == a" 'a (n '(sym-sub (sym-add a b) b)))
    (assert-equal "(a-b)+b == a" 'a (n '(sym-add (sym-sub a b) b)))
    ;; Unsound rewrites MUST remain distinct
    (assert-true "unsound 2*(x+y) != 2*x+y rejected"
                 (not (equal? (n '(sym-mul 2 (sym-add x y)))
                              (n '(sym-add (sym-mul 2 x) y)))))
    (assert-true "unsound 3*x+(2^64-2)*x != 0 rejected"
                 (not (equal? 0 (n '(sym-add (sym-mul 3 x) (sym-mul 18446744073709551614 x)))))))
  (axiom-register-implication-solver! old-solver))

;; Group 4: Multi-Precision Carry / Overflow Normalization
(display "--- Group 4: Carry / Overflow Normalization ---\n")
(let ((n (lambda (e) (equiv-norm-expr e '() '() (make-norm-fuel)))))
  (assert-equal "sym-carry x y 0 == sym-add x y"
                (n '(sym-add x y))
                (n '(sym-carry x y 0)))
  (assert-equal "sym-carry commutes on (a, b)"
                (n '(sym-carry a b c))
                (n '(sym-carry b a c)))
  (assert-equal "sym-carry const fold mod 2^64"
                0
                (n '(sym-carry 18446744073709551615 0 1)))
  (assert-equal "sym-uaddo commutes"
                (n '(sym-uaddo x y))
                (n '(sym-uaddo y x)))
  (assert-equal "sym-uaddo 0 x == 0" 0 (n '(sym-uaddo 0 x)))
  (assert-equal "sym-uaddo (2^64-1) 1 == 1" 1 (n '(sym-uaddo 18446744073709551615 1)))
  (assert-equal "sym-uaddo (2^64-2) 1 == 0" 0 (n '(sym-uaddo 18446744073709551614 1)))
  (assert-equal "sym-uaddo3 x y 0 == sym-uaddo x y"
                (n '(sym-uaddo x y))
                (n '(sym-uaddo3 x y 0)))
  (assert-equal "sym-uaddo3 (2^64-1) 0 1 == 1" 1 (n '(sym-uaddo3 18446744073709551615 0 1)))
  (assert-true "unsound sym-uaddo x 1 != 0 rejected"
               (not (equal? 0 (n '(sym-uaddo x 1))))))

;; Group 5: LIR %adc / %uaddo Equivalence & Large 600-Node Shared DAG
(display "--- Group 5: LIR %adc/%uaddo & 600-Node Shared DAG ---\n")
(let ((orig-adc '((%mov %r2 0) (%adc %ret %arg0 %arg1 %r2)))
      (opt-adc  '((%mov %ret %arg1) (%add %ret %arg0)))
      (bad-adc  '((%mov %r2 1) (%adc %ret %arg0 %arg1 %r2)))
      (orig-ov  '((%uaddo %ret %arg0 %arg1)))
      (opt-ov   '((%uaddo %ret %arg1 %arg0))))
  (assert-true "LIR %adc zero-carry == %add"
               (eq? 'proved (car (axiom-equiv-verify orig-adc opt-adc '(%ret) 0 '()))))
  (assert-true "LIR %adc non-zero carry != %add rejected"
               (eq? 'rejected (car (axiom-equiv-verify bad-adc opt-adc '(%ret) 0 '()))))
  (assert-true "LIR %uaddo commutes"
               (eq? 'proved (car (axiom-equiv-verify orig-ov opt-ov '(%ret) 0 '())))))

(let ((dag (equiv-make-dag))
      (fuel (make-norm-fuel)))
  (let loop ((i 0) (acc 'x))
    (if (< i 600)
        (let* ((term (equiv-norm-expr-in-dag (list 'sym-add 'x i) dag '() '() fuel))
               (dup  (equiv-norm-expr-in-dag (list 'sym-add i 'x) dag '() '() fuel)))
          (if (not (equiv-dag-eq? dag term dup))
              (error "600-node DAG mismatch at" i))
          (loop (+ i 1) term))
        (begin
          (assert-true "600-node DAG populated (>= 599 unique nodes)"
                       (>= (equiv-dag-node-count dag) 599))
          (assert-true "600-node DAG well within *proof-equiv-max-nodes*"
                       (< (equiv-dag-node-count dag) *proof-equiv-max-nodes*))))))

(display "\n[PASS] All Axiom O(1) Hash-Consing DAG & Carry Normalizer tests passed.\n")
