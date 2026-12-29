;;; =======================================================================
;;; Static Bytecode Verifier Security Unit Tests (CWE-125 / CWE-787 / CWE-829)
;;; =======================================================================

(define (assert-verifier name expect-ok? proto)
  (let ((res (verify-bytecode-proto proto)))
    (if (not (eq? (car res) expect-ok?))
        (error "bytecode-verifier security test failed" (list name expect-ok? res)))))

;; Valid minimal proto: CONST 0; HALT
(assert-verifier 'valid-minimal #t
  (vm-make-proto 'ok '#(0 0 15) '#(42) 0 #f 1 8))

;; 1. Non-proto object
(assert-verifier 'reject-non-proto #f #(1 2 3))

;; 2. Empty code vector
(assert-verifier 'reject-empty-code #f
  (vm-make-proto 'empty '#() '#() 0 #f 0 0))

;; 3. Invalid opcode (> *vm-op-max* = 83)
(assert-verifier 'reject-invalid-opcode #f
  (vm-make-proto 'badop '#(99 15) '#() 0 #f 0 0))

;; 3b. Boundary invalid opcode (*vm-op-max* + 1 = 84) (#1086 / #1370)
(assert-verifier 'reject-boundary-opcode-oob #f
  (vm-make-proto 'badop-oob (vector (+ *vm-op-max* 1) 15) '#() 0 #f 0 0))

;; 3c. Valid ASH2 (82) & BITWISE-XOR2 (83) opcodes (#1370)
(assert-verifier 'valid-ash2 #t
  (vm-make-proto 'okash2 '#(0 0 0 1 82 15) '#(1 4) 0 #f 0 8))
(assert-verifier 'valid-bitxor2 #t
  (vm-make-proto 'okbitxor2 '#(0 0 0 1 83 15) '#(6 3) 0 #f 0 8))

;; 4. Truncated operand
(assert-verifier 'reject-truncated #f
  (vm-make-proto 'trunc '#(0) '#(1) 0 #f 0 0))

;; 4b. Truncated LIST instruction & negative LIST argc (#1079)
(assert-verifier 'reject-truncated-list #f
  (vm-make-proto 'trunclist '#(52) '#() 0 #f 0 0))
(assert-verifier 'reject-neg-list-argc #f
  (vm-make-proto 'neglist '#(52 -1 15) '#() 0 #f 0 0))
(assert-verifier 'valid-list-2 #t
  (vm-make-proto 'oklist '#(0 0 0 1 52 2 15) '#(10 20) 0 #f 0 8))

;; 5. Out-of-bounds jump target PC (CWE-125/787)
(assert-verifier 'reject-oob-jmp #f
  (vm-make-proto 'oobjmp '#(9 99 15) '#() 0 #f 0 0))

;; 6. Mid-instruction jump target PC (CWE-787)
(assert-verifier 'reject-mid-jmp #f
  (vm-make-proto 'midjmp '#(0 0 9 1 15) '#(42) 0 #f 0 0))

;; 7. Out-of-bounds constant index
(assert-verifier 'reject-oob-const #f
  (vm-make-proto 'oobconst '#(0 5 15) '#(42) 0 #f 0 0))

;; 8. Out-of-bounds local slot (OP-LREF0 / OP-LSET0-POP)
(assert-verifier 'reject-oob-local #f
  (vm-make-proto 'oobloc '#(3 2 15) '#() 0 #f 2 0))
(assert-verifier 'reject-oob-lset0-pop #f
  (vm-make-proto 'ooblsetp '#(0 0 56 5 15) '#(42) 0 #f 1 8))
(assert-verifier 'valid-lset0-pop #t
  (vm-make-proto 'oklsetp '#(0 0 56 0 3 0 15) '#(42) 0 #f 1 8))

;; 9. Out-of-whitelist primitive ID (CWE-829)
(assert-verifier 'reject-oob-prim #f
  (vm-make-proto 'oobprim '#(31 9999 1 15) '#() 0 #f 0 0))

;; 10. Superinstructions 64..79 bounds & operand checks (#1086)
(assert-verifier 'valid-lref0-car #t
  (vm-make-proto 'okcar '#(64 0 15) '#() 1 #f 1 8))
(assert-verifier 'reject-oob-lref0-car #f
  (vm-make-proto 'badcar '#(64 1 15) '#() 1 #f 1 8))
(assert-verifier 'valid-lref0-eq-const-jmpf #t
  (vm-make-proto 'okeqjmp '#(75 0 0 4 15) '#(sym) 1 #f 1 8))
(assert-verifier 'reject-mid-lref0-eq-const-jmpf #f
  (vm-make-proto 'badeqjmp '#(75 0 0 1 15) '#(sym) 1 #f 1 8))
(assert-verifier 'reject-oob-const-lref0-lt #f
  (vm-make-proto 'badltc '#(77 0 1 4 15) '#(10) 1 #f 1 8))
(assert-verifier 'valid-lref0-add-imm #t
  (vm-make-proto 'okaddimm '#(78 0 -1 15) '#() 1 #f 1 8))
(assert-verifier 'reject-oob-imm-lref0-add-imm #f
  (vm-make-proto 'badaddimm '#(78 0 40000 15) '#() 1 #f 1 8))
(assert-verifier 'valid-lref0-lref0-add #t
  (vm-make-proto 'okadd2 '#(79 0 1 15) '#() 2 #f 2 8))
(assert-verifier 'reject-oob-s2-lref0-lref0-add #f
  (vm-make-proto 'badadd2 '#(79 0 2 15) '#() 2 #f 2 8))
(assert-verifier 'valid-lref0-add-imm-set! #t
  (vm-make-proto 'okaddimmset '#(80 0 1 0 15) '#() 1 #f 1 8))
(assert-verifier 'reject-oob-dst-lref0-add-imm-set! #f
  (vm-make-proto 'badaddimmset '#(80 0 1 1 15) '#() 1 #f 1 8))
(assert-verifier 'valid-lref0-lref0-add-set! #t
  (vm-make-proto 'okadd2set '#(81 0 1 1 15) '#() 2 #f 2 8))
(assert-verifier 'reject-oob-dst-lref0-lref0-add-set! #f
  (vm-make-proto 'badadd2set '#(81 0 1 2 15) '#() 2 #f 2 8))

(display "PASS: All 11 static bytecode verifier security checks passed!\n")
