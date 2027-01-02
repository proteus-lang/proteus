;;; =======================================================================
;;; Unit Tests: Real PEG Parser Embedding & LIR-LOOP/MEM Security (#1455)
;;; =======================================================================

(display "\n=== [Test Suite: Cogen Real PEG Embedding & LIR-LOOP/MEM (#1455)] ===\n\n")

(define (%t1455-raises? thunk)
  (guard (ex (else #t))
    (thunk)
    #f))

(define (%t1455-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (let lp ((i 0))
      (cond
        ((> (+ i nl) hl) #f)
        ((string=? (substring hay i (+ i nl)) needle) #t)
        (else (lp (+ i 1)))))))

;; 1. Imperative grammar detection
(display "--- Group 1: cogen-grammar-is-imperative? ---\n")
(assert-false "expr grammar is not imperative"
              (cogen-grammar-is-imperative? "rule = ws expr ws end\nexpr = ident\n"))
(assert-true "minic.peg is imperative"
             (cogen-grammar-is-imperative? (read-all-file-text "tests/fixtures/cogen_minic/minic.peg")))

;; 2. Real PEG emission with tag-rules? and CWE-94 guards
(display "--- Group 2: emit-peg-string->scheme (tag-rules?) & CWE-94 ---\n")
(cogen-register-peg-emitter-hook! emit-peg-string->scheme)
(cogen-register-peg-cli-ext-hook! cogen-build-peg-cli-extensions)

(let* ((peg-txt (read-all-file-text "tests/fixtures/cogen_minic/minic.peg"))
       (code (cogen-emit-embedded-peg-parser peg-txt 'program)))
  (assert-true "emits cg-peg-program" (%t1455-contains? code "(define (cg-peg-program "))
  (assert-true "emits rule tag cons" (%t1455-contains? code "(cons 'fn_decl ")))

(assert-false "CWE-94 rejects malicious entry rule"
              (%emit-valid-ident? "bad)(exit 0"))
(assert-false "CWE-94 rejects malicious prefix"
              (%emit-valid-ident? "p)(evil"))
(assert-false "CWE-94 rejects space in rule name"
              (%emit-valid-ident? "bad ident"))
(assert-true "valid PEG identifier accepted"
             (%emit-valid-ident? "cg-peg-program"))

;; 3. Hook returns #f for expression grammar in auto mode, string pair for imperative
(display "--- Group 3: cogen-build-peg-cli-extensions modes ---\n")
(assert-false "auto mode skips expression grammar"
              (cogen-build-peg-cli-extensions "rule = ws ident ws end\n" 'rule 'auto))
(assert-false "never mode skips imperative grammar"
              (cogen-build-peg-cli-extensions (read-all-file-text "tests/fixtures/cogen_minic/minic.peg") 'program 'never))
(let ((ext (cogen-build-peg-cli-extensions (read-all-file-text "tests/fixtures/cogen_minic/minic.peg") 'program 'auto)))
  (assert-true "auto mode embeds imperative grammar" (pair? ext))
  (assert-true "embedded prelude defines %cg-peg-cst->lir" (%t1455-contains? (car ext) "(define (%cg-peg-cst->lir ")))

;; 4. Host #1368 CT / Budget verification on 4-arg LIR-LOOP & LIR-MEM-*
(display "--- Group 4: Host #1368 CT & Budget checks on LIR-LOOP / LIR-MEM-* ---\n")
(let ((ct-pol '((secret-fields . (k)) (require-const-time . #t)))
      (no-loop-pol '((forbid-unbounded-loops . #t)))
      (no-heap-pol '((forbid-heap-alloc . #t))))
  (let ((r-loop-sec (cogen-verify-dsl-const-time
                     '(LIR-LOOP (LIR-SLOT-REF 0 k) (LIR-CONST 1) 100)
                     '(k) ct-pol)))
    (assert-equal "secret loop cond rejected (AXIOM-SEC-003)" 'AXIOM-SEC-003 (cadr r-loop-sec)))
  (let ((r-mem-ref (cogen-verify-dsl-const-time
                    '(LIR-MEM-REF arr (LIR-SLOT-REF 0 k) 4)
                    '(k) ct-pol)))
    (assert-equal "secret array read index rejected (AXIOM-SEC-003)" 'AXIOM-SEC-003 (cadr r-mem-ref)))
  (let ((r-mem-set (cogen-verify-dsl-const-time
                    '(LIR-MEM-SET! arr (LIR-SLOT-REF 0 k) (LIR-CONST 1) 4)
                    '(k) ct-pol)))
    (assert-equal "secret array write index rejected (AXIOM-SEC-003)" 'AXIOM-SEC-003 (cadr r-mem-set)))
  (let ((r-loop-pub (cogen-verify-dsl-const-time
                     '(LIR-LOOP (LIR-BINOP < (LIR-SLOT-REF 0 i) (LIR-CONST 4))
                                (LIR-SLOT-SET! 0 i (LIR-BINOP + (LIR-SLOT-REF 0 i) (LIR-CONST 1)))
                                100)
                     '(k i) ct-pol)))
    (assert-equal "public loop cond accepted" 'ok (car r-loop-pub)))
  (let ((r-no-loop (cogen-enforce-dsl-fuel-and-budget
                    '(LIR-LOOP (LIR-CONST 1) (LIR-CONST 0) 10) '() no-loop-pol)))
    (assert-equal "forbid-unbounded-loops rejects 4-arg LIR-LOOP" 'COGEN-FUEL-EXCEEDED (cadr r-no-loop)))
  (let ((r-stack-arr (cogen-enforce-dsl-fuel-and-budget
                      '(LIR-MEM-ALLOC arr 4 ((LIR-CONST 1) (LIR-CONST 2))) '() no-heap-pol)))
    (assert-equal "fixed stack LIR-MEM-ALLOC allowed under forbid-heap-alloc" 'ok (car r-stack-arr))))

(display "\n[PASS] All Issue #1455 unit tests passed.\n")
