;;; =======================================================================
;;; Axiom Non-TCB Optional SMT-LIB2 (QF_BV / QF_ABV) Export Test Suite (#1360)
;;; Covers:
;;;   1. QF_BV serialization, syntax validation, determinism & bv_solver parity
;;;   2. QF_ABV symbolic memory Read-over-Write (select/store) serialization
;;;   3. LIR instruction pair export (equiv-insts->smtlib2-string)
;;;   4. CWE-74 identifier/comment injection escaping & CWE-22 path defense
;;; =======================================================================

(test-begin "Axiom Non-TCB SMT-LIB2 (QF_BV / QF_ABV) Exporter (#1360)")

(define (str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (let loop ((i 0))
      (cond
        ((> (+ i nlen) hlen) #f)
        ((string=? (substring hay i (+ i nlen)) needle) #t)
        (else (loop (+ i 1)))))))

(define (count-assert-forms smt-str)
  (let ((port (open-input-string smt-str)))
    (let loop ((cnt 0))
      (let ((f (read port)))
        (if (eof-object? f)
            (begin
              (close-input-port port)
              cnt)
            (loop (if (and (pair? f) (eq? (car f) 'assert))
                      (+ cnt 1)
                      cnt)))))))

;;; -----------------------------------------------------------------------
;;; Group 1: QF_BV Arithmetic, Bitwise, Shift & Carry VCs
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: QF_BV Serialization & Determinism ---\n")

(let* ((goal-valid '(= (sym-add (sym-in %rdi) (sym-in %rsi))
                       (sym-add (sym-xor (sym-in %rdi) (sym-in %rsi))
                                (sym-shl (sym-and (sym-in %rdi) (sym-in %rsi)) 1))))
       (assumps '((<u (sym-in %rdi) 65536)))
       (smt1 (equiv-vc->smtlib2-string 'xor_add_vc assumps goal-valid))
       (smt2 (equiv-vc->smtlib2-string 'xor_add_vc assumps goal-valid))
       (chk (smtlib2-validate-syntax-string smt1))
       (bv-res (axiom-bv-check-formula assumps goal-valid)))
  (assert-equal "1.1a QF_BV validation ok" 'ok (car chk))
  (assert-equal "1.1b logic is QF_BV" 'QF_BV (cadr chk))
  (assert-equal "1.1c deterministic byte-identical output" smt1 smt2)
  (assert-true  "1.1d emits bvadd/bvxor/bvand/bvshl"
                (and (str-contains? smt1 "(bvadd ")
                     (str-contains? smt1 "(bvxor ")
                     (str-contains? smt1 "(bvand ")
                     (str-contains? smt1 "(bvshl ")))
  (assert-equal "1.1e bv_solver confirms valid (unsat)" 'valid (car bv-res)))

(let* ((goal-carry '(= (sym-carry (sym-in %rdi) (sym-in %rsi) 1)
                       (sym-add (sym-add (sym-in %rdi) (sym-in %rsi)) 1)))
       (smt (equiv-vc->smtlib2-string 'carry_vc '() goal-carry))
       (chk (smtlib2-validate-syntax-string smt)))
  (assert-equal "1.2 carry VC validates as QF_BV" '(ok QF_BV) (list (car chk) (cadr chk))))

;;; -----------------------------------------------------------------------
;;; Group 2: QF_ABV Symbolic Memory Read-over-Write
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: QF_ABV Memory Array Serialization ---\n")

(let* ((addr '(sym-addr (sym-in %rdi) 8))
       (mem1 (list 'sym-store '(sym-mem init) addr '(sym-in %rsi)))
       (goal-abv (list '= (list 'sym-load mem1 addr) '(sym-in %rsi)))
       (smt-a1 (equiv-vc->smtlib2-string 'row_vc '() goal-abv))
       (smt-a2 (equiv-vc->smtlib2-string 'row_vc '() goal-abv))
       (chk (smtlib2-validate-syntax-string smt-a1)))
  (assert-equal "2.1a QF_ABV validation ok" 'ok (car chk))
  (assert-equal "2.1b logic is QF_ABV" 'QF_ABV (cadr chk))
  (assert-equal "2.1c deterministic QF_ABV output" smt-a1 smt-a2)
  (assert-true  "2.1d declares 64-bit Array sort and emits select/store"
                (and (str-contains? smt-a1 "(Array (_ BitVec 64) (_ BitVec 64))")
                     (str-contains? smt-a1 "(select ")
                     (str-contains? smt-a1 "(store "))))

;;; -----------------------------------------------------------------------
;;; Group 3: LIR Instruction Pair Exporter
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: LIR Instruction Pair Export ---\n")

(let* ((orig-alu '((%mov %ret %arg0) (%imul %ret 2) (%return)))
       (opt-alu  '((%mov %ret %arg0) (%shl %ret 1) (%return)))
       (smt-alu  (equiv-insts->smtlib2-string 'mul2_to_shl orig-alu opt-alu '(%ret) '()))
       (chk-alu  (smtlib2-validate-syntax-string smt-alu))
       (orig-mem '((%store (%mem %rdi 0) %rsi) (%load %ret (%mem %rdi 0)) (%return)))
       (opt-mem  '((%store (%mem %rdi 0) %rsi) (%mov %ret %rsi) (%return)))
       (smt-mem  (equiv-insts->smtlib2-string 'store_load_fwd orig-mem opt-mem '(%ret) '()))
       (chk-mem  (smtlib2-validate-syntax-string smt-mem)))
  (assert-equal "3.1 ALU LIR pair exports valid QF_BV" '(ok QF_BV) (list (car chk-alu) (cadr chk-alu)))
  (assert-equal "3.2 memory LIR pair exports valid QF_ABV" '(ok QF_ABV) (list (car chk-mem) (cadr chk-mem))))

;;; -----------------------------------------------------------------------
;;; Group 4: Security (CWE-74 Identifier/Comment Injection & CWE-22 Path)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Security Tests (CWE-74 & CWE-22) ---\n")

(let* ((evil-sym (string->symbol "x) (assert false) ; injected\n"))
       (evil-name "fn\n(assert false) ; pwn")
       (smt-evil (equiv-vc->smtlib2-string evil-name '() (list '= evil-sym evil-sym)))
       (chk-evil (smtlib2-validate-syntax-string smt-evil)))
  (assert-equal "4.1a injected identifier produces valid SMT-LIB2" 'ok (car chk-evil))
  (assert-equal "4.1b zero injected assert commands (exactly 1 assert)"
                1 (count-assert-forms smt-evil))
  (assert-false "4.1c raw injected assert payload not present as command"
                (str-contains? smt-evil "\n(assert false)")))

(let* ((orig-suppress (car *compiler-suppress-diagnostics*))
       (orig-abort (car *compiler-abort-on-error*))
       (valid-smt (equiv-vc->smtlib2-string 'ok_vc '() '(= (sym-in %rdi) (sym-in %rdi)))))
  (set-car! *compiler-suppress-diagnostics* #t)
  (set-car! *compiler-abort-on-error* #f)
  (assert-false "4.2a CWE-22 rejects parent traversal path"
                (smtlib2-write-file! "../escape_1360.smt2" valid-smt))
  (assert-false "4.2b CWE-22 rejects shell metacharacter path"
                (smtlib2-write-file! "build/bad;id.smt2" valid-smt))
  (assert-false "4.2c CWE-22 rejects empty output path"
                (smtlib2-write-file! "" valid-smt))
  (assert-false "4.2d CWE-74 rejects malformed SMT2 content"
                (smtlib2-write-file! "build/bad_content_1360.smt2" "(set-logic QF_BV) (assert"))
  (assert-false "4.2e bundle emitter rejects traversal output path"
                (proof-emit-smt2-from-bundle-file "build/in_1360.scm" "../escape_1360.smt2"))
  (set-car! *compiler-suppress-diagnostics* orig-suppress)
  (set-car! *compiler-abort-on-error* orig-abort))

(test-end)
(assert-report)
