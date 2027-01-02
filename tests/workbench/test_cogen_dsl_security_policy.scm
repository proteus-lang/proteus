;;; =======================================================================
;;; Unit & Parity Test Suite: Direct Cogen Auto-Synthesized DSL Security (#1368)
;;; Verifies:
;;;   1. define-dsl-policy extraction & CWE-20 validation
;;;   2. Const-time taint check & direct parity with Axiom axiom-check-constant-time
;;;   3. Fuel / unbounded-loop / heap-alloc / memory-budget enforcement
;;;   4. Non-bypassable policy baking in synthesized <dsl>c CLI source
;;; =======================================================================

(test-begin "Direct Cogen Auto-Synthesized DSL Security Passes (#1368)")

(define (%t1368-contains? s sub)
  (let ((n (string-length s)) (m (string-length sub)))
    (if (= m 0)
        #t
        (let loop ((i 0))
          (if (> (+ i m) n)
              #f
              (let inner ((j 0))
                (cond
                  ((= j m) #t)
                  ((char=? (string-ref s (+ i j)) (string-ref sub j)) (inner (+ j 1)))
                  (else (loop (+ i 1))))))))))

;; 1. Policy extraction & CWE-20 validation
(let* ((good-src "(define-dsl-policy secret-cmp (:secret-fields key_a key_b) (:require-const-time #t) (:max-fuel 100) (:memory-budget 64) (:forbid-unbounded-loops #t) (:forbid-heap-alloc #t))\n(define (eval-rule x) x)\n")
       (none-src "(define (eval-rule x) x)\n")
       (bad-attr "(define-dsl-policy bad (:unknown-key 1))\n")
       (bad-fuel "(define-dsl-policy bad (:max-fuel 0))\n")
       (bad-bool "(define-dsl-policy bad (:require-const-time 1))\n")
       (r-good (cogen-extract-dsl-policy good-src))
       (r-none (cogen-extract-dsl-policy none-src))
       (r-attr (cogen-extract-dsl-policy bad-attr))
       (r-fuel (cogen-extract-dsl-policy bad-fuel))
       (r-bool (cogen-extract-dsl-policy bad-bool)))
  (assert-equal "1.1 valid policy parses to ok" 'ok (car r-good))
  (assert-equal "1.2 secret-fields extracted" '(key_a key_b) (cdr (assq 'secret-fields (cadr r-good))))
  (assert-equal "1.3 require-const-time extracted" #t (cdr (assq 'require-const-time (cadr r-good))))
  (assert-equal "1.4 max-fuel extracted" 100 (cdr (assq 'max-fuel (cadr r-good))))
  (assert-equal "1.5 no policy returns #f" #f r-none)
  (assert-equal "1.6 unknown attribute rejected" 'COGEN-INVALID-POLICY (cadr r-attr))
  (assert-equal "1.7 max-fuel=0 rejected" 'COGEN-INVALID-POLICY (cadr r-fuel))
  (assert-equal "1.8 non-bool require-const-time rejected" 'COGEN-INVALID-POLICY (cadr r-bool)))

;; 2. Const-time taint check & direct Axiom axiom-check-constant-time parity
(cogen-register-axiom-ct-hook! axiom-check-constant-time)
(let ((pol '((secret-fields key_a key_b)
             (require-const-time . #t)
             (max-fuel . 100)
             (memory-budget . #f)
             (forbid-unbounded-loops . #t)
             (forbid-heap-alloc . #t)))
      (slots '(key_a key_b pub_flag tmp))
      (lir-sec-br '(LIR-IF (LIR-BINOP - (LIR-SLOT-REF 0 key_a) (LIR-SLOT-REF 1 key_b))
                           (LIR-CONST 0) (LIR-CONST 1)))
      (lir-sec-taint '(LIR-SEQ ((LIR-SLOT-SET! 3 tmp (LIR-BINOP bxor (LIR-SLOT-REF 0 key_a) (LIR-SLOT-REF 1 key_b)))
                                (LIR-IF (LIR-SLOT-REF 3 tmp) (LIR-CONST 0) (LIR-CONST 1)))))
      (lir-sec-mem '(LIR-MEM-REF sbox (LIR-SLOT-REF 0 key_a)))
      (lir-sec-div '(LIR-BINOP / (LIR-SLOT-REF 0 key_a) (LIR-CONST 3)))
      (lir-pub-br '(LIR-IF (LIR-SLOT-REF 2 pub_flag) (LIR-CONST 1) (LIR-CONST 2)))
      (lir-ct-xor '(LIR-BINOP bxor (LIR-SLOT-REF 0 key_a) (LIR-SLOT-REF 1 key_b))))
  ;; Check parity against direct axiom-check-constant-time calls
  (let* ((ax-br (let ((lo (cogen-lir->axiom-core-insts lir-sec-br slots '(key_a key_b))))
                  (axiom-check-constant-time (car lo) (cdr lo) '() '())))
         (ax-mem (let ((lo (cogen-lir->axiom-core-insts lir-sec-mem slots '(key_a key_b))))
                   (axiom-check-constant-time (car lo) (cdr lo) '() '())))
         (ax-pub (let ((lo (cogen-lir->axiom-core-insts lir-pub-br slots '(key_a key_b))))
                   (axiom-check-constant-time (car lo) (cdr lo) '() '())))
         (ax-xor (let ((lo (cogen-lir->axiom-core-insts lir-ct-xor slots '(key_a key_b))))
                   (axiom-check-constant-time (car lo) (cdr lo) '() '()))))
    (assert-equal "2.1 secret branch rejected (cogen)" 'AXIOM-SEC-003 (cadr (cogen-verify-dsl-const-time lir-sec-br slots pol)))
    (assert-equal "2.2 secret branch rejected (axiom parity)" #f (car ax-br))
    (assert-equal "2.3 secret tainted slot branch rejected" 'AXIOM-SEC-003 (cadr (cogen-verify-dsl-const-time lir-sec-taint slots pol)))
    (assert-equal "2.4 secret table index rejected (cogen)" 'AXIOM-SEC-003 (cadr (cogen-verify-dsl-const-time lir-sec-mem slots pol)))
    (assert-equal "2.5 secret table index rejected (axiom parity)" #f (car ax-mem))
    (assert-equal "2.6 secret division rejected (CWE-208)" 'AXIOM-SEC-003 (cadr (cogen-verify-dsl-const-time lir-sec-div slots pol)))
    (assert-equal "2.7 public branch accepted (cogen)" 'ok (car (cogen-verify-dsl-const-time lir-pub-br slots pol)))
    (assert-equal "2.8 public branch accepted (axiom parity)" #t (car ax-pub))
    (assert-equal "2.9 branchless bxor accepted (cogen)" 'ok (car (cogen-verify-dsl-const-time lir-ct-xor slots pol)))
    (assert-equal "2.10 branchless bxor accepted (axiom parity)" #t (car ax-xor))))
(cogen-register-axiom-ct-hook! #f)

;; 3. Fuel, unbounded loop, heap alloc & memory-budget checks
(let ((pol-strict '((secret-fields) (require-const-time . #f) (max-fuel . 3) (memory-budget . 16)
                    (forbid-unbounded-loops . #t) (forbid-heap-alloc . #t)))
      (pol-wrap '((secret-fields) (require-const-time . #f) (max-fuel . 50) (memory-budget . #f)
                  (forbid-unbounded-loops . #f) (forbid-heap-alloc . #f))))
  (assert-equal "3.1 forbids unbounded loop" 'COGEN-FUEL-EXCEEDED
                (cadr (cogen-enforce-dsl-fuel-and-budget '(LIR-LOOP ((LIR-CONST 1))) '(x) pol-strict)))
  (assert-equal "3.2 forbids heap alloc" 'COGEN-HEAP-FORBIDDEN
                (cadr (cogen-enforce-dsl-fuel-and-budget '(LIR-ALLOC cons ((LIR-CONST 1) (LIR-CONST 2))) '(x) pol-strict)))
  (assert-equal "3.3 rejects ops > max-fuel" 'COGEN-FUEL-EXCEEDED
                (cadr (cogen-enforce-dsl-fuel-and-budget
                       '(LIR-BINOP + (LIR-BINOP + (LIR-CONST 1) (LIR-CONST 2)) (LIR-BINOP + (LIR-CONST 3) (LIR-CONST 4)))
                       '(x) pol-strict)))
  (assert-equal "3.4 rejects slots > memory-budget" 'COGEN-HEAP-FORBIDDEN
                (cadr (cogen-enforce-dsl-fuel-and-budget '(LIR-CONST 1) '(a b c) pol-strict)))
  (assert-equal "3.5 bounded rule accepted" 'ok
                (car (cogen-enforce-dsl-fuel-and-budget '(LIR-BINOP + (LIR-SLOT-REF 0 x) (LIR-CONST 1)) '(x) pol-strict)))
  (assert-equal "3.6 loop wrapped with LIR-FUEL-GUARD when allowed with max-fuel" 'LIR-FUEL-GUARD
                (car (cadr (cogen-enforce-dsl-fuel-and-budget '(LIR-LOOP ((LIR-CONST 1))) '(x) pol-wrap)))))

;; 4. Synthesized <dsl>c source embeds immutable policy & balances parens
(let* ((pol '((secret-fields key_a key_b) (require-const-time . #t) (max-fuel . 100)
              (memory-budget . #f) (forbid-unbounded-loops . #t) (forbid-heap-alloc . #t)))
       (src (synthesize-compiler-cli-source-with-policy
             "rule = ws expr ws end\n" '((eval-rule x)) 'tagging
             (list "secret_interp.scm" "secret.peg" 'rule pol))))
  (assert-true "4.1 embeds *cogen-embedded-security-policy*" (%t1368-contains? src "*cogen-embedded-security-policy*"))
  (assert-true "4.2 embeds AXIOM-SEC-003" (%t1368-contains? src "AXIOM-SEC-003"))
  (assert-true "4.3 embeds COGEN-FUEL-EXCEEDED" (%t1368-contains? src "COGEN-FUEL-EXCEEDED"))
  (assert-true "4.4 embeds COGEN-HEAP-FORBIDDEN" (%t1368-contains? src "COGEN-HEAP-FORBIDDEN"))
  (assert-true "4.5 embeds COGEN-POLICY-LOCKED" (%t1368-contains? src "COGEN-POLICY-LOCKED"))
  (assert-true "4.6 embeds %cg-enforce-embedded-policy!" (%t1368-contains? src "(%cg-enforce-embedded-policy! lir slots diag-fmt src)"))
  (assert-true "4.7 emitted CLI balances parentheses"
               (let ((len (string-length src)))
                 (let lp ((i 0) (d 0) (in-str? #f) (esc? #f))
                   (if (>= i len)
                       (= d 0)
                       (let ((c (string-ref src i)))
                         (cond
                           (esc? (lp (+ i 1) d in-str? #f))
                           (in-str? (cond ((char=? c #\\) (lp (+ i 1) d #t #t))
                                          ((char=? c #\") (lp (+ i 1) d #f #f))
                                          (else (lp (+ i 1) d #t #f))))
                           ((and (char=? c #\#) (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\))
                            (lp (+ i 3) d #f #f))
                           ((char=? c #\") (lp (+ i 1) d #t #f))
                           ((char=? c #\;) (let sk ((j (+ i 1)))
                                             (if (or (>= j len) (char=? (string-ref src j) #\newline))
                                                 (lp j d #f #f)
                                                 (sk (+ j 1)))))
                           ((char=? c #\() (lp (+ i 1) (+ d 1) #f #f))
                           ((char=? c #\)) (if (= d 0) #f (lp (+ i 1) (- d 1) #f #f)))
                           (else (lp (+ i 1) d #f #f)))))))))

(assert-report)
