;;; =======================================================================
;;; Proteus Test Suite: Proof Certificate Export & TCB Ratchet (#1347)
;;; Covers:
;;;   1. Deterministic DIMACS .cnf & standard text .lrat export, round-trip
;;;      independent re-verification via lrat-verify-unsat-detailed,
;;;      1-line tamper Fail-Closed rejection (AXIOM-CERT-FAIL), CWE-22 guard
;;;   2. Deterministic optional Lean 4 BitVec 64 theorem skeleton export
;;;      (zero build-time Lean 4 dependency) & CWE-22 guard
;;;   3. TCB size & forbidden-symbol ratchet gate PASS on real TCB files
;;;      and Fail-Closed rejection on injected forbidden symbol / line cap
;;; =======================================================================

(define (%ce-str-contains? hay needle)
  (let ((hn (string-length hay))
        (nn (string-length needle)))
    (if (= nn 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nn) hn) #f)
            ((string=? (substring hay i (+ i nn)) needle) #t)
            (else (loop (+ i 1))))))))

(test-begin "Axiom Independent Proof Certificate Export & TCB Ratchet (#1347)")

;;; -----------------------------------------------------------------------
;;; Group 1: DIMACS CNF + Standard Text LRAT Export & Tamper Rejection
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: DIMACS CNF & Standard LRAT Export / Round-Trip ---\n")

;; Unsat 1-var CNF: (x1) AND (~x1); internal lits: 2=x1, 3=~x1
(let* ((cnf '((2) (3)))
       (proof '((add 3 () (1 2))))
       (dimacs1 (cert-export-dimacs-cnf 1 cnf))
       (dimacs2 (cert-export-dimacs-cnf 1 cnf))
       (lrat1 (cert-export-lrat-text proof))
       (lrat2 (cert-export-lrat-text proof))
       (v-ok (cert-verify-lrat-bundle 1 cnf lrat1))
       (tampered-lrat "3 0 99 2 0\n")
       (v-bad (cert-verify-lrat-bundle 1 cnf tampered-lrat))
       (v-mal (cert-verify-lrat-bundle 1 cnf "not a valid lrat line\n")))
  (assert-equal "1.1a DIMACS CNF emission is deterministic" dimacs1 dimacs2)
  (assert-true  "1.1b DIMACS CNF has p cnf 1 2 header"
                (%ce-str-contains? dimacs1 "p cnf 1 2\n"))
  (assert-equal "1.2a LRAT text emission is deterministic" lrat1 lrat2)
  (assert-equal "1.2b LRAT text matches standard format" "3 0 1 2 0\n" lrat1)
  (assert-equal "1.3 round-trip LRAT bundle verified" 'verified (car v-ok))
  (assert-equal "1.4a 1-line tampered LRAT rejected Fail-Closed" 'rejected (car v-bad))
  (assert-equal "1.4b tampered reason is AXIOM-CERT-FAIL" 'AXIOM-CERT-FAIL (cadr v-bad))
  (assert-equal "1.5 malformed LRAT rejected Fail-Closed" 'rejected (car v-mal))
  (assert-false "1.6a CWE-22 traversal rejected on cert-write-lrat-bundle!"
                (cert-write-lrat-bundle! "../evil.cnf" "build/ok.lrat" 1 cnf proof))
  (assert-false "1.6b shell metacharacter rejected on cert-write-lrat-bundle!"
                (cert-write-lrat-bundle! "build/ok.cnf" "build/a;b.lrat" 1 cnf proof))
  (let ((cnf-p "build/tests/test_cert_export_and_tcb_ratchet/out.cnf")
        (lrat-p "build/tests/test_cert_export_and_tcb_ratchet/out.lrat"))
    (assert-true "1.7a valid workspace cert-write-lrat-bundle! succeeds"
                 (cert-write-lrat-bundle! cnf-p lrat-p 1 cnf proof))
    (assert-true "1.7b written .cnf and .lrat files exist"
                 (and (file-exists? cnf-p) (file-exists? lrat-p)))))

;; Real CDCL-generated LRAT certificate round-trip (pigeonhole 2-var unsat)
(let* ((cnf2 '((2 4) (2 5) (3 4) (3 5)))
       (res (bv-search-solve 2 cnf2 1024)))
  (assert-equal "1.8a bv-search-solve proves 2-var CNF UNSAT" 'unsat (car res))
  (let* ((lrat-txt (cert-export-lrat-text (cadr res)))
         (v2 (cert-verify-lrat-bundle 2 cnf2 lrat-txt)))
    (assert-equal "1.8b CDCL-generated LRAT certificate passes text round-trip"
                  'verified (car v2))))

;;; -----------------------------------------------------------------------
;;; Group 2: Optional Lean 4 BitVec 64 Theorem Skeleton Export
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Lean 4 BitVec 64 Theorem Skeleton Export ---\n")

(let* ((s1 (cert-export-lean4-stub 'xor_self_zero '(x) '(= (bitwise-xor x x) 0)))
       (s2 (cert-export-lean4-stub 'xor_self_zero '(x) '(= (bitwise-xor x x) 0))))
  (assert-equal "2.1 Lean 4 stub emission is deterministic" s1 s2)
  (assert-true  "2.2a Lean 4 stub declares theorem xor_self_zero"
                (%ce-str-contains? s1 "theorem xor_self_zero"))
  (assert-true  "2.2b Lean 4 stub uses BitVec 64 type"
                (%ce-str-contains? s1 "BitVec 64"))
  (assert-true  "2.2c Lean 4 stub maps bitwise-xor to ^^^"
                (%ce-str-contains? s1 "^^^"))
  (assert-true  "2.2d Lean 4 stub closes with bv_decide tactic"
                (%ce-str-contains? s1 "by\n  bv_decide"))
  (assert-false "2.3 CWE-22 traversal rejected on cert-write-lean4-stub!"
                (cert-write-lean4-stub! "../../escape.lean" 'xor_self_zero '(x) '(= x x)))
  (assert-true  "2.4 valid workspace cert-write-lean4-stub! succeeds"
                (cert-write-lean4-stub!
                 "build/tests/test_cert_export_and_tcb_ratchet/xor_self.lean"
                 'xor_self_zero '(x) '(= (bitwise-xor x x) 0))))

;;; -----------------------------------------------------------------------
;;; Group 3: TCB Size & Forbidden-Symbol Ratchet Gate
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: TCB Line-Count & Forbidden-Symbol Ratchet Gate ---\n")

(let ((real-res (tcb-ratchet-verify-all)))
  (assert-equal "3.1 real TCB files pass line-count & forbidden-symbol ratchet"
                'ok (car real-res)))

(let ((bad-sym (tcb-audit-forms '((define (leak x) (eval x))) "fake_tcb.scm" 10 100))
      (bad-srch (tcb-audit-forms '((define (s) (bv-search-solve 1 '() 1))) "fake_tcb.scm" 10 100))
      (bad-io (tcb-audit-forms '((define (w) (open-output-file "x"))) "fake_tcb.scm" 10 100))
      (bad-cap (tcb-audit-forms '((define (ok x) x)) "big_tcb.scm" 500 400)))
  (assert-equal "3.2a injected eval rejected Fail-Closed" 'fail (car bad-sym))
  (assert-equal "3.2b injected eval reason is forbidden-tcb-symbol" 'forbidden-tcb-symbol (cadr bad-sym))
  (assert-equal "3.3 injected bv-search-solve rejected Fail-Closed" 'fail (car bad-srch))
  (assert-equal "3.4 injected open-output-file rejected Fail-Closed" 'fail (car bad-io))
  (assert-equal "3.5a TCB line-cap breach rejected Fail-Closed" 'fail (car bad-cap))
  (assert-equal "3.5b line-cap reason is tcb-line-cap-exceeded" 'tcb-line-cap-exceeded (cadr bad-cap)))

(test-end)
