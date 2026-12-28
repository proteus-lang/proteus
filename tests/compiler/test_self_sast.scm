;;; =======================================================================
;;; Proteus Test Suite: Self-SAST Fused Attopass & S-expr / SARIF 2.1.0 Gate
;;; Covers Issue #993 (DSN-33-12, DSN-33-13, DSN-33-42)
;;; =======================================================================

(define (%sast-test-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (if (< hlen nlen)
            #f
            (let outer ((i 0))
              (if (> (+ i nlen) hlen)
                  #f
                  (let inner ((j 0))
                    (if (= j nlen)
                        #t
                        (if (char=? (string-ref hay (+ i j)) (string-ref needle j))
                            (inner (+ j 1))
                            (outer (+ i 1)))))))))))

(define (%sast-test-count-sexpr-nodes node)
  (if (pair? node)
      (let loop ((xs node) (acc 1))
        (if (null? xs)
            acc
            (if (pair? xs)
                (loop (cdr xs) (+ acc (%sast-test-count-sexpr-nodes (car xs))))
                acc)))
      0))

(define-attopass atto-fusion-single-probe
  :head-tags (%add)
  (Expr
    ((%add ,a ,b) #t)))

(define-attopass-suite test-single-probe-suite
  (atto-fusion-single-probe))

(test-begin "Self-SAST & Fused Attopass Suite")

;; -----------------------------------------------------------------------
;; 1. Single-Walk O(N) Fusion Verification
;; -----------------------------------------------------------------------
(let* ((sample-ir
        '(%lir-program
          (%lir-functions
           (%lir-function safe-fn ((a) (b))
             (frame-size 32)
             (body
              (%label %L0)
              (%add %ret %tmp2)
              (%fadd %f0 %f1)
              (%stack -16)
              (%safepoint-poll)
              (%return %ret))))
          (%lir-main
           (frame-size 16)
           (body (%mov %ret 0) (%ret)))))
       (expected-nodes (%sast-test-count-sexpr-nodes sample-ir)))
  (attopass-reset-visit-counter!)
  (assert-true "1-rule fused suite passes clean LIR"
               (run-fused-attopass-suite test-single-probe-suite sample-ir))
  (let ((single-visits (attopass-visit-counter)))
    (attopass-reset-visit-counter!)
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-true "3-rule sast-lir-suite passes clean LIR"
                 (run-fused-attopass-suite sast-lir-suite sample-ir))
    (let ((fused-visits (attopass-visit-counter)))
      (assert-equal "Fused suite visits each AST node once (matches 1-rule suite)"
                    single-visits fused-visits)
      (assert-equal "Fused suite visit count matches exact AST compound node count"
                    expected-nodes fused-visits)
      (assert-equal "Clean LIR yields 0 Self-SAST violations"
                    0 (sast-violation-count)))))

;; -----------------------------------------------------------------------
;; 2. CWE-119 Static Bounds & NULL Dereference Audit
;; -----------------------------------------------------------------------
(let ((bad-lir
       '(%lir-program
         (%lir-functions
          (%lir-function bad-cwe119 ()
            (frame-size 32)
            (body
             (%stack -64)
             (%load %ret 0 0)
             (%alloc %tmp2 -16))))
         (%lir-main))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (assert-false "CWE-119 flags OOB stack offset, NULL deref, negative %alloc"
                (sast-audit-lir-program bad-lir))
  (assert-true "CWE-119 emitted >= 3 diagnostics"
               (>= (sast-violation-count) 3))
  (assert-true "CWE-119 recorded SAST-CWE-119 diagnostic code"
               (and (pair? (diagnostic-collected-list))
                    (eq? (diagnostic-code (car (diagnostic-collected-list))) 'SAST-CWE-119))))

;; -----------------------------------------------------------------------
;; 3. CWE-843 Register Domain, Call ABI (#988), & LIR Op Arity
;; -----------------------------------------------------------------------
(let ((bad-lir-domain
       '(%lir-program
         (%lir-functions
          (%lir-function bad-cwe843 ()
            (frame-size 32)
            (body
             (%fadd %ret %f1)
             (%add %f0 %tmp2)
             (%c-call puts %ret 9 0)
             (%c-call puts %ret 0 999)
             (%mov %ret))))
         (%lir-main))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (assert-false "CWE-843 flags GPR/XMM mix, invalid %al, corrupted abi_info, bad LIR arity"
                (sast-audit-lir-program bad-lir-domain))
  (assert-true "CWE-843 emitted multiple diagnostics (>= 4)"
               (>= (sast-violation-count) 4)))

;; Verify valid C99 / SysV ABI LIR passes CWE-843 cleanly
(let ((good-lir-abi
       '(%lir-program
         (%lir-functions
          (%lir-function good-abi ()
            (frame-size 32)
            (body
             (%fadd %f0 %f1)
             (%add %ret %tmp2)
             (%c-call printf %ret 2 67)
             (%mov %ret %tmp2)
             (%ret))))
         (%lir-main))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (assert-true "Valid LIR ABI & register domains pass sast-audit-lir-program"
               (sast-audit-lir-program good-lir-abi))
  (assert-equal "Valid LIR produces 0 violations" 0 (sast-violation-count)))

;; -----------------------------------------------------------------------
;; 4. CWE-400 Frame Size & Managed Unsafepointed Tight Loop Audit
;; -----------------------------------------------------------------------
(let ((bad-lir-cwe400
       '(%lir-program
         (%lir-functions
          (%lir-function bad-frame ()
            (frame-size 2097152)
            (body
             (%label %loop)
             (%add %ret 1)
             (%jump %loop))))
         (%lir-main))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (set-car! *sast-managed-mode* #t)
  (assert-false "CWE-400 flags huge frame-size and unsafepointed loop in managed mode"
                (sast-audit-lir-program bad-lir-cwe400))
  (assert-equal "CWE-400 emitted 2 violations (frame-size + tight loop)"
                2 (sast-violation-count)))

;; Unmanaged C99 loop without GC safepoint should NOT false-positive
(let ((c99-loop-lir
       '(%lir-program
         (%lir-functions
          (%lir-function c99-loop ()
            (frame-size 64)
            (body
             (%label %L1)
             (%add %ret 1)
             (%jump %L1))))
         (%lir-main))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (set-car! *sast-managed-mode* #f)
  (assert-true "Unmanaged/C99 mode does not false-positive on tight loops"
               (sast-audit-lir-program c99-loop-lir))
  (assert-equal "Unmanaged tight loop yields 0 violations" 0 (sast-violation-count))
  (set-car! *sast-managed-mode* #t))

;; -----------------------------------------------------------------------
;; 5. Scheme Self-Hosting Subset (SAST-SELFHOST-001..006) & CSP (SAST-CSP-001)
;; -----------------------------------------------------------------------
(let ((bad-forms
       '((define (variadic . rest) rest)
         (case-lambda ((a b c d e f g) a))
         (+ 1 2 3)
         (make-string 10 #\a)
         (map car xs)
         (begin (set! x 1) x)
         (cond ((procedure? x) 1) ((pair? x) 2) (else 3))
         (stage-lift (lambda (z) z))
         (stage-lift (cons '%box 1)))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (assert-false "Self-host + CSP bad forms trigger SAST gate failure"
                (sast-audit-scheme-forms bad-forms "tests/fault_injection.scm"))
  (assert-equal "All 9 self-host + CSP fault injections detected"
                9 (sast-violation-count)))

(let ((clean-forms
       '((define (safe-helper x y)
           (cond
             ((pair? x) (car x))
             ((procedure? x) (x y))
             (else (+ x y))))
         (define (boxed-state init)
           (let ((b (cons init '())))
             (set-car! b (+ (car b) 1))
             (car b))))))
  (reset-diagnostic-state!)
  (set-diagnostic-format-mode! 'sarif)
  (sast-reset-violations!)
  (assert-true "Clean self-host Scheme forms pass sast-audit-scheme-forms"
               (sast-audit-scheme-forms clean-forms "tests/clean_subset.scm"))
  (assert-equal "Clean self-host Scheme forms yield 0 violations"
                0 (sast-violation-count)))

;; -----------------------------------------------------------------------
;; 6. S-Expression Round-Trip & SARIF 2.1.0 JSON + Path Traversal Gate
;; -----------------------------------------------------------------------
(reset-diagnostic-state!)
(set-diagnostic-format-mode! 'sarif)
(let* ((sp (make-source-span "compiler/foo\"bar\\baz.scm" 42 7 42 20 "msg" 1))
       (d (make-diagnostic 'error 'SAST-CWE-843 sp "Quoted \"err\"\nline\\two")))
  (diagnostic-add-note! d "note-1")
  (diagnostic-add-help! d "help-1")
  (report-diagnostic d)
  ;; S-expression read-back round-trip (1-line compact & multi-line pretty)
  (let* ((sexpr-txt (format-diagnostic-sexpr d))
         (pretty-txt (format-diagnostic-sexpr-pretty d))
         (parsed (read (open-input-string sexpr-txt)))
         (parsed-pretty (read (open-input-string pretty-txt))))
    (assert-true "S-expr round-trip parses as (diagnostic ...)"
                 (and (pair? parsed) (eq? (car parsed) 'diagnostic)))
    (assert-false "Compact S-expr keeps single-line layout without field indent"
                  (%sast-test-str-contains? sexpr-txt "\n  (code"))
    (assert-true "Pretty S-expr formats indented fields and round-trips equal?"
                 (and (%sast-test-str-contains? pretty-txt "\n  (code SAST-CWE-843)")
                      (%sast-test-str-contains? pretty-txt "\n  (cwe \"CWE-843\")")
                      (equal? parsed parsed-pretty)))
    (assert-equal "S-expr round-trip preserves code SAST-CWE-843"
                  'SAST-CWE-843 (cadr (assq 'code (cdr parsed))))
    (assert-equal "S-expr round-trip enriches CWE-843"
                  "CWE-843" (cadr (assq 'cwe (cdr parsed)))))
  ;; Format mode allowlist (human | sexpr | sexpr-pretty | sarif)
  (set-diagnostic-format-mode! 'sexpr-pretty)
  (assert-equal "diagnostic-format-mode accepts 'sexpr-pretty"
                'sexpr-pretty (diagnostic-format-mode))
  (set-diagnostic-format-mode! 'invalid-unknown-format)
  (assert-equal "Unknown diagnostic format safely falls back to 'human"
                'human (diagnostic-format-mode))
  (set-diagnostic-format-mode! 'sarif)
  ;; SARIF 2.1.0 JSON schema & escaping checks
  (let ((sarif (format-diagnostics-sarif-json))
        (esc-sample (sarif-json-escape-string "foo\"bar\\baz\nqux")))
    (assert-true "SARIF contains schema and version 2.1.0"
                 (and (%sast-test-str-contains? sarif "\"version\":\"2.1.0\"")
                      (%sast-test-str-contains? sarif "\"$schema\"")))
    (assert-true "SARIF escapes quotes, backslashes, and newlines in message and strings"
                 (and (%sast-test-str-contains? sarif "\\\"err\\\"\\nline\\\\two")
                      (string=? esc-sample "\"foo\\\"bar\\\\baz\\nqux\"")))))

;; THREAT-993-1 Path Traversal & NUL Validation
(assert-false "Rejects '../evil.sarif' path traversal"
              (diagnostic-safe-output-path? "../evil.sarif"))
(assert-false "Rejects embedded '/tmp/../etc/passwd' traversal"
              (diagnostic-safe-output-path? "/tmp/../etc/passwd"))
(assert-false "Rejects empty SARIF path"
              (diagnostic-safe-output-path? ""))
(assert-false "Rejects embedded NUL byte in SARIF path"
              (diagnostic-safe-output-path? (string #\a (integer->char 0) #\b)))
(assert-true "Accepts normal output path 'build/self_sast.sarif'"
             (diagnostic-safe-output-path? "build/self_sast.sarif"))
(set-diagnostic-sarif-out! "build/self_sast.sarif")
(assert-equal "set-diagnostic-sarif-out! stores safe path"
              "build/self_sast.sarif" (diagnostic-sarif-out))
(set-diagnostic-sarif-out! #f)
(assert-false "set-diagnostic-sarif-out! #f clears path"
              (diagnostic-sarif-out))

;; -----------------------------------------------------------------------
;; 7. Compile-Time Overhead Benchmark (< 1% Target)
;; -----------------------------------------------------------------------
(let* ((bench-prog
        '(%lir-program
          (%lir-functions
           (%lir-function bench-fn ((x))
             (frame-size 32)
             (body
              (%label %B0)
              (%mov %ret x)
              (%add %ret 1)
              (%sub %ret 1)
              (%imul %ret 2)
              (%safepoint-poll)
              (%return %ret))))
          (%lir-main
           (frame-size 16)
           (body (%mov %ret 42) (%ret)))))
       (t-sast-0 (current-jiffy))
       (_ (let loop ((i 0))
            (if (< i 200)
                (begin
                  (sast-audit-lir-program bench-prog)
                  (loop (+ i 1))))))
       (t-sast-1 (current-jiffy))
       (t-compile-0 (current-jiffy))
       (_2 (let loop ((i 0))
             (if (< i 200)
                 (begin
                   (run-pass-pipeline '((define (f x) (+ x 1)) (f 41)) #f #f)
                   (loop (+ i 1))))))
       (t-compile-1 (current-jiffy))
       (sast-dt (- t-sast-1 t-sast-0))
       (comp-dt (max 1 (- t-compile-1 t-compile-0))))
  (display "Self-SAST 200x LIR audit jiffies: ") (display sast-dt)
  (display ", 200x pipeline compile jiffies: ") (display comp-dt) (newline)
  (assert-true "Self-SAST LIR audit takes < 1% of full compile time"
               (< (* sast-dt 100) comp-dt)))

;; -----------------------------------------------------------------------
;; 8. Declarative S-Expr SAST Rule Engine & Security Gates (Issue #1316)
;; -----------------------------------------------------------------------

;; 8a. Schema registration, head-tag indexing, pattern matching, templates & SARIF
(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)
(reset-diagnostic-state!)
(set-diagnostic-format-mode! 'sarif)
(sast-reset-violations!)

(assert-true "Register declarative C99 memcpy negative-size rule"
             (vector?
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "SAST-DECL-TEST-001")
                  (cwe "CWE-120")
                  (severity warning)
                  (target-ir c99-typed)
                  (head-tags (c-call))
                  (:match (c-call (c-fn-ref (or memcpy memmove)) ?dst ?src ?len))
                  (:where (and (const-int? ?len) (const-< ?len 0)))
                  (:suppress-if-sealed :bounds-checked)
                  (message "negative length ?len passed to copy")
                  (fix-hint "Validate length ?len >= 0 before copy")))))
(assert-equal "Rule count is 1 after registration" 1 (sast-rule-count))
(assert-equal "O(1) head-tag lookup hits c-call" 1 (length (sast-rules-for-head-tag 'c99-typed 'c-call)))
(assert-equal "O(1) head-tag lookup misses c-index" 0 (length (sast-rules-for-head-tag 'c99-typed 'c-index)))

(let ((bad-c99-node
       '(c-typed-unit ()
          ((c-typed-fn copy_fn void #f ()
             (c-call (c-typed ptr (c-fn-ref memcpy))
                     (c-typed ptr (c-var-ref dst))
                     (c-typed ptr (c-var-ref src))
                     (c-typed i32 (c-const-val -4 "-4")))))
          #f ())))
  (assert-false "Declarative rule catches negative memcpy length in C99 AST"
                (sast-audit-c99-ast bad-c99-node "tests/decl_c99.c"))
  (let ((sarif (format-diagnostics-sarif-json)))
    (assert-true "SARIF emits custom declarative ruleId, astPath, and fixHint"
                 (and (%sast-test-str-contains? sarif "\"ruleId\":\"SAST-DECL-TEST-001\"")
                      (%sast-test-str-contains? sarif "negative length -4 passed to copy")
                      (%sast-test-str-contains? sarif "\"astPath\":")
                      (%sast-test-str-contains? sarif "\"fixHint\":")
                      (%sast-test-str-contains? sarif "Validate length -4 >= 0 before copy")))))

;; 8b. Single-walk fusion invariant with declarative LIR rule
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Register declarative LIR rule"
             (vector?
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "SAST-DECL-LIR-001")
                  (cwe "CWE-787")
                  (severity error)
                  (target-ir lir)
                  (head-tags (%store))
                  (:match (%store ?base ?off ?val))
                  (:where (and (null-val? ?base) (not (sealed? :bounds-checked))))
                  (:suppress-if-sealed :bounds-checked)
                  (message "declarative null store on ?base")
                  (fix-hint "Guard ?base against NULL")))))

(let* ((sample-ir
        '(%lir-program
          (%lir-functions
           (%lir-function safe-decl ((a) (b))
             (frame-size 32)
             (body
              (%label %L0)
              (%add %ret %tmp2)
              (%safepoint-poll)
              (%return %ret))))
          (%lir-main
           (frame-size 16)
           (body (%mov %ret 0) (%ret)))))
       (expected-nodes (%sast-test-count-sexpr-nodes sample-ir)))
  (attopass-reset-visit-counter!)
  (assert-true "Clean LIR passes with declarative LIR rule active"
               (sast-audit-lir-program sample-ir))
  ;; Note: sast-audit-lir-program walks each fn and main clause separately, so check suite walk directly
  (attopass-reset-visit-counter!)
  (assert-true "Fused suite with declarative LIR rule passes clean LIR"
               (run-fused-attopass-suite sast-lir-suite sample-ir))
  (assert-equal "Single-walk visit count invariant holds with declarative rule"
                expected-nodes (attopass-visit-counter)))

;; 8c. Proof-Guided Suppression (:suppress-if-sealed) & Forged Seal (PROOF-CWE-807)
(let* ((raw-bad-store '(%store 0 0 %tmp2))
       (sealed-good-lir
        (list '%lir-program
              (list '%lir-functions
                    (list '%lir-function 'sealed-ok '()
                          '(frame-size 16)
                          (list 'body (proof-make-seal '(:bounds-checked) raw-bad-store))))
              '(%lir-main)))
       (sealed-wrong-attr-lir
        (list '%lir-program
              (list '%lir-functions
                    (list '%lir-function 'sealed-wrong '()
                          '(frame-size 16)
                          (list 'body (proof-make-seal '(:terminating) raw-bad-store))))
              '(%lir-main)))
       (forged-lir
        '(%lir-program
          (%lir-functions
           (%lir-function forged-fn ()
             (frame-size 16)
             (body
              (%proof-seal forged-cap (:bounds-checked) (%store 0 0 %tmp2)))))
          (%lir-main)))
       (forged-vec-lir
        (list '%lir-program
              (list '%lir-functions
                    (list '%lir-function 'forged-vec-fn '()
                          '(frame-size 16)
                          (list 'body (list '%proof-seal (vector '%proof-seal-cap) '(:bounds-checked) raw-bad-store))))
              '(%lir-main))))
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (sast-eval-node-rules!
   'lir raw-bad-store '(%lir-function sealed-ok)
   (list (cons 'seals (list (proof-make-seal '(:bounds-checked) raw-bad-store)))))
  (assert-equal "Genuine :bounds-checked seal suppresses matching declarative rule"
                0 (sast-violation-count))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (sast-eval-node-rules!
   'lir raw-bad-store '(%lir-function sealed-wrong)
   (list (cons 'seals (list (proof-make-seal '(:terminating) raw-bad-store)))))
  (assert-equal "Genuine seal with wrong attr (:terminating) does NOT suppress :bounds-checked rule"
                1 (sast-violation-count))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "Forged symbol-cap %proof-seal rejected in LIR"
                (sast-audit-lir-program forged-lir))
  (assert-true "Forged symbol-cap emits PROOF-CWE-807"
               (let loop ((ds (diagnostic-collected-list)))
                 (and (pair? ds)
                      (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                          (loop (cdr ds))))))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "Forged vector-cap %proof-seal rejected in LIR"
                (sast-audit-lir-program forged-vec-lir))
  (assert-true "Forged vector-cap emits PROOF-CWE-807"
               (let loop ((ds (diagnostic-collected-list)))
                 (and (pair? ds)
                      (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                          (loop (cdr ds)))))))

;; 8d. Scheme declarative rule + genuine/forged seal + in-loop? predicate
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Register declarative Scheme rule"
             (vector?
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "SAST-DECL-SCM-001")
                  (cwe "CWE-676")
                  (severity warning)
                  (target-ir scheme)
                  (head-tags (unsafe-op))
                  (:match (unsafe-op ?x))
                  (:where (str-lit? ?x))
                  (:suppress-if-sealed :bounds-checked)
                  (message "unsafe-op called with literal ?x")
                  (fix-hint "Use safe-op instead")))))
(assert-false "Scheme declarative rule flags (unsafe-op \"hi\")"
              (sast-audit-scheme-expr '(unsafe-op "hi")))
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Scheme genuine :bounds-checked seal suppresses SAST-DECL-SCM-001"
             (sast-audit-scheme-expr (proof-make-seal '(:bounds-checked) '(unsafe-op "hi"))))
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "Scheme forged seal triggers PROOF-CWE-807 and does not suppress"
              (sast-audit-scheme-expr '(%proof-seal fake (:bounds-checked) (unsafe-op "hi"))))

;; 8e. CWE-94 Zero-Eval Rejections (SAST-RULE-001)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "CWE-94 rejects (eval '(+ 1 2))"
              (sast-register-declarative-rule! '(eval '(+ 1 2))))
(assert-false "CWE-94 rejects (system \"id\")"
              (sast-register-declarative-rule! '(system "id")))
(assert-false "CWE-94 rejects unknown clause key"
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "BAD-KEY")
                  (severity error)
                  (target-ir scheme)
                  (head-tags (foo))
                  (:match (foo ?x))
                  (eval-hook (system "id"))
                  (message "bad"))))
(assert-false "CWE-94 rejects unknown :where predicate"
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "BAD-PRED")
                  (severity error)
                  (target-ir scheme)
                  (head-tags (foo))
                  (:match (foo ?x))
                  (:where (unknown-pred? ?x))
                  (message "bad"))))
(assert-false "CWE-94 rejects (lambda ...) in :where"
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "BAD-LAM")
                  (severity error)
                  (target-ir scheme)
                  (head-tags (foo))
                  (:match (foo ?x))
                  (:where ((lambda (v) #t) ?x))
                  (message "bad"))))
(assert-equal "Zero rules committed after CWE-94 rejections" 0 (sast-rule-count))
(assert-true "All CWE-94 rejections emit SAST-RULE-001"
             (let loop ((ds (diagnostic-collected-list)) (cnt 0))
               (if (null? ds)
                   (>= cnt 5)
                   (loop (cdr ds)
                         (if (eq? (diagnostic-code (car ds)) 'SAST-RULE-001) (+ cnt 1) cnt)))))

;; 8f. CWE-400 Budget / Depth / Rule Count / Pack Size / Fuel Gates (SAST-RULE-002)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(let ((deep-pat (let build ((n 20) (acc '?x))
                  (if (= n 0) acc (build (- n 1) (list 'wrap acc))))))
  (assert-false "CWE-400 rejects rule nesting depth > 16"
                (sast-register-declarative-rule!
                 (list 'sast-rule
                       '(id "DEEP-RULE")
                       '(severity error)
                       '(target-ir scheme)
                       '(head-tags (wrap))
                       (list ':match deep-pat)
                       '(message "too deep")))))
(assert-true "Nesting > 16 emits SAST-RULE-002"
             (and (pair? (diagnostic-collected-list))
                  (eq? (diagnostic-code (car (diagnostic-collected-list))) 'SAST-RULE-002)))

;; Rule count limit (256 max)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(let loop ((i 0))
  (if (< i 256)
      (begin
        (sast-register-declarative-rule!
         (list 'sast-rule
               (list 'id (string-append "CAP-" (number->string i)))
               '(severity note)
               '(target-ir scheme)
               '(head-tags (cap-probe))
               '( :match (cap-probe ?x))
               '(message "cap")))
        (loop (+ i 1)))))
(assert-equal "Accepted exactly 256 rules" 256 (sast-rule-count))
(assert-false "CWE-400 rejects 257th rule"
              (sast-register-declarative-rule!
               '(sast-rule
                  (id "CAP-256")
                  (severity note)
                  (target-ir scheme)
                  (head-tags (cap-probe))
                  (:match (cap-probe ?x))
                  (message "overflow"))))
(assert-equal "257th rule emits SAST-RULE-002"
              'SAST-RULE-002 (diagnostic-code (car (diagnostic-collected-list))))

;; Low evaluation fuel exhaustion
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-register-declarative-rule!
 '(sast-rule
    (id "FUEL-PROBE")
    (severity warning)
    (target-ir scheme)
    (head-tags (a))
    (:match (a (b (c (d ?x)))))
    (:where (const-int? ?x))
    (message "fuel")))
(sast-set-eval-fuel! 3)
(assert-false "CWE-400 fuel exhaustion stops evaluation fail-closed"
              (sast-eval-node-rules! 'scheme '(a (b (c (d 1)))) '() '()))
(assert-equal "Fuel exhaustion emits SAST-RULE-002"
              'SAST-RULE-002 (diagnostic-code (car (diagnostic-collected-list))))
(sast-set-eval-fuel! *sast-rule-default-fuel*)

;; 8g. CWE-22 External Rule Pack Path Validation & Size Cap (SAST-RULE-003 / 002)
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "CWE-22 rejects ../evil.scm" (sast-load-rule-pack! "../evil.scm"))
(assert-false "CWE-22 rejects /tmp/../evil.scm" (sast-load-rule-pack! "/tmp/../evil.scm"))
(assert-false "CWE-22 rejects NUL byte path"
              (sast-load-rule-pack! (string #\a (integer->char 0) #\. #\s #\c #\m)))
(assert-false "CWE-22 rejects .txt extension" (sast-load-rule-pack! "build/rules.txt"))
(assert-false "CWE-22 rejects non-existent .scm pack"
              (sast-load-rule-pack! "build/definitely_missing_sast_pack_1316.scm"))
(assert-true "Path rejections emit SAST-RULE-003"
             (let loop ((ds (diagnostic-collected-list)) (cnt 0))
               (if (null? ds)
                   (>= cnt 5)
                   (loop (cdr ds)
                         (if (eq? (diagnostic-code (car ds)) 'SAST-RULE-003) (+ cnt 1) cnt)))))

;; Oversized external rule pack (> 256 KiB)
(let ((big-pack (test-build-path "build" "test_oversize_sast_pack_1316.sast")))
  (let ((p (open-output-file big-pack)))
    (let loop ((i 0))
      (if (< i 4200)
          (begin
            (display ";;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;\n" p)
            (loop (+ i 1)))))
    (close-output-port p))
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "CWE-400 rejects external pack > 256 KiB"
                (sast-load-rule-pack! big-pack))
  (assert-equal "Oversized pack emits SAST-RULE-002"
                'SAST-RULE-002 (diagnostic-code (car (diagnostic-collected-list))))
  (if (file-exists? big-pack) (delete-file big-pack)))

;; Atomic rejection: valid rule + unsafe rule in same pack commits ZERO rules
(let ((mixed-pack (test-build-path "build" "test_mixed_unsafe_sast_pack_1316.scm")))
  (let ((p (open-output-file mixed-pack)))
    (display "(sast-rule (id \"GOOD-1\") (severity note) (target-ir scheme) (head-tags (x)) (:match (x ?v)) (message \"ok\"))\n" p)
    (display "(system \"id\")\n" p)
    (close-output-port p))
  (sast-rule-engine-reset!)
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "Mixed pack with unsafe form rejected atomically"
                (sast-load-rule-pack! mixed-pack))
  (assert-equal "Zero rules committed from rejected mixed pack" 0 (sast-rule-count))
  (if (file-exists? mixed-pack) (delete-file mixed-pack)))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

;; -----------------------------------------------------------------------
;; 9. C99 Security SAST Rule Pack Unit Checks (Issue #1317)
;; -----------------------------------------------------------------------
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-enable-c99-builtin-rules!)
(assert-true "sast-register-c99-security-rules! registers all 9 C99 rules"
             (sast-register-c99-security-rules!))
(assert-true "Registered rule count covers all 9 C99 rules (>= 15 entries)"
             (>= (sast-rule-count) 15))
(assert-true "Reset hook clears *sast-c99-rules-registered*"
             (begin
               (sast-rule-engine-reset!)
               (not (car *sast-c99-rules-registered*))))
(sast-ensure-c99-security-rules!)
(assert-true "sast-ensure-c99-security-rules! re-registers after reset"
             (car *sast-c99-rules-registered*))

;; Predicate unit checks: dst-array-overflow?, sizeof-ptr-mismatch?, float-type?, any-arg-fact?
(let* ((arr-dst '(c-typed (array i8 8) (c-var-ref buf)))
       (len-ok '(c-typed u64 (c-const-val 8 "8")))
       (len-oob '(c-typed u64 (c-const-val 16 "16")))
       (sz-ptr '(c-typed u64 (c-const-val 8 "8" (sizeof-ptr (ptr i8) src))))
       (sz-anon '(c-typed u64 (c-const-val 8 "8" (sizeof-ptr (ptr i8) #f))))
       (src-var '(c-typed (ptr i8) (c-var-ref src)))
       (src-addr '(c-typed (ptr i8) (c-unop addr (c-var-ref x))))
       (dst-pp '(c-typed (ptr (ptr i8)) (c-var-ref dstpp)))
       (f-rhs '(c-typed f64 (c-const-val 0 "0")))
       (i-rhs '(c-typed i32 (c-const-val 0 "0"))))
  (assert-true "dst-array-overflow? detects 16 > 8"
               (sast-eval-where '(dst-array-overflow? ?d ?l) (list (cons '?d arr-dst) (cons '?l len-oob)) '() arr-dst))
  (assert-false "dst-array-overflow? allows 8 <= 8"
                (sast-eval-where '(dst-array-overflow? ?d ?l) (list (cons '?d arr-dst) (cons '?l len-ok)) '() arr-dst))
  (assert-true "sizeof-ptr-mismatch? detects sizeof(src) on char* copy"
               (sast-eval-where '(sizeof-ptr-mismatch? ?d ?s ?l)
                                (list (cons '?d arr-dst) (cons '?s src-var) (cons '?l sz-ptr)) '() sz-ptr))
  (assert-false "sizeof-ptr-mismatch? ignores &x source"
                (sast-eval-where '(sizeof-ptr-mismatch? ?d ?s ?l)
                                 (list (cons '?d arr-dst) (cons '?s src-addr) (cons '?l sz-ptr)) '() sz-ptr))
  (assert-false "sizeof-ptr-mismatch? ignores T** destination"
                (sast-eval-where '(sizeof-ptr-mismatch? ?d ?s ?l)
                                 (list (cons '?d dst-pp) (cons '?s src-var) (cons '?l sz-ptr)) '() sz-ptr))
  (assert-false "sizeof-ptr-mismatch? ignores anonymous sizeof(T*)"
                (sast-eval-where '(sizeof-ptr-mismatch? ?d ?s ?l)
                                 (list (cons '?d arr-dst) (cons '?s src-var) (cons '?l sz-anon)) '() sz-anon))
  (assert-true "float-type? accepts f64"
               (sast-eval-where '(float-type? ?r) (list (cons '?r f-rhs)) '() f-rhs))
  (assert-false "float-type? rejects i32"
                (sast-eval-where '(float-type? ?r) (list (cons '?r i-rhs)) '() i-rhs))
  (assert-true "any-arg-fact? finds :freed arg"
               (sast-eval-where '(any-arg-fact? :freed ?args)
                                (list (cons '?args (list src-var)))
                                (list (cons 'facts (list (cons ':freed '(src)))))
                                src-var))
  (assert-false "any-arg-fact? ignores non-freed arg"
                (sast-eval-where '(any-arg-fact? :freed ?args)
                                 (list (cons '?args (list src-var)))
                                 (list (cons 'facts (list (cons ':freed '(other)))))
                                 src-var)))

;; Intraprocedural fact analyzer unit check (uninit + freed + nullable)
(let* ((uninit-ref '(c-var-ref x_1))
       (free-call '(c-call (c-fn-ref free) (c-var-ref p_1)))
       (fn-ast (list 'c-typed-fn 'f 'i32 #f '()
                     (list 'c-block
                           '(c-typed-decls
                             (c-typed-decl x_1 x i32 #f #f)
                             (c-typed-decl p_1 p (ptr i8) #f (c-call (c-fn-ref malloc) (c-const-val 16 "16"))))
                           '(c-expr-stmt (c-call (c-fn-ref free) (c-var-ref p_1)))
                           (list 'c-expr-stmt free-call)
                           (list 'c-return uninit-ref))))
       (facts (sast-analyze-c99-fn-facts fn-ast))
       (nf-free (sast-c99-node-facts-lookup facts free-call))
       (nf-uninit (sast-c99-node-facts-lookup facts uninit-ref)))
  (assert-true "Fact analyzer marks second free(p_1) as :freed"
               (and nf-free
                    (let ((b (assq ':freed (car nf-free))))
                      (and b (memq 'p_1 (cdr b)) #t))))
  (assert-true "Fact analyzer marks uninitialized read of x_1 as :uninit"
               (and nf-uninit
                    (let ((b (assq ':uninit (car nf-uninit))))
                      (and b (memq 'x_1 (cdr b)) #t)))))

;; Direct AST audit check for SAST-CWE-369-DIVZERO on constant 0 divisor
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "SAST-CWE-369-DIVZERO catches constant 0 divisor in c-typed-unit"
              (sast-audit-c99-ast
               '(c-typed-unit ()
                  ((c-typed-fn div0 i32 #f ()
                     (c-return (c-typed i32 (c-binop / (c-typed i32 (c-const-val 10 "10"))
                                                       (c-typed i32 (c-const-val 0 "0")))))))
                  #f ())
               "tests/div0.c"))
(assert-true "Constant 0 divisor emits SAST-CWE-369-DIVZERO"
             (let loop ((ds (diagnostic-collected-list)))
               (and (pair? ds)
                    (or (eq? (diagnostic-code (car ds)) 'SAST-CWE-369-DIVZERO)
                        (loop (cdr ds))))))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

;; -----------------------------------------------------------------------
;; 10. Boundary SAST Pack & Multi-Reset Hook Checks (Issue #1318)
;; -----------------------------------------------------------------------
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-enable-c99-builtin-rules!)
(sast-enable-boundary-rules!)
(sast-ensure-c99-security-rules!)
(sast-ensure-boundary-rules!)
(assert-true "Both C99 and boundary packs registered simultaneously"
             (and (car *sast-c99-rules-registered*)
                  (car *sast-boundary-rules-registered*)))
(sast-rule-engine-reset!)
(assert-true "Multi-reset hook resets both C99 and boundary packs"
             (and (not (car *sast-c99-rules-registered*))
                  (not (car *sast-boundary-rules-registered*))))
(assert-equal "Rule count is 0 after multi-reset" 0 (sast-rule-count))

;; -----------------------------------------------------------------------
;; 11. MIR/LIR Taint & Constant-Time SAST Rule Pack Checks (Issue #1319)
;; -----------------------------------------------------------------------
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-enable-c99-builtin-rules!)
(sast-enable-boundary-rules!)
(sast-enable-mir-taint-rules!)
(sast-ensure-c99-security-rules!)
(sast-ensure-boundary-rules!)
(sast-ensure-mir-taint-rules!)
(assert-true "All 3 rule packs (c99, boundary, mir-taint) register simultaneously"
             (and (car *sast-c99-rules-registered*)
                  (car *sast-boundary-rules-registered*)
                  (car *sast-mir-taint-rules-registered*)))
(assert-true "MIR taint pack registers rules for lir (%alloc, %load, %call-indirect, %jump-cond)"
             (and (> (length (sast-rules-for-head-tag 'lir '%alloc)) 0)
                  (> (length (sast-rules-for-head-tag 'lir '%load)) 0)
                  (> (length (sast-rules-for-head-tag 'lir '%call-indirect)) 0)
                  (> (length (sast-rules-for-head-tag 'lir '%jump-cond)) 0)))
(sast-rule-engine-reset!)
(assert-true "Multi-reset hook resets all 3 packs (c99, boundary, mir-taint)"
             (and (not (car *sast-c99-rules-registered*))
                  (not (car *sast-boundary-rules-registered*))
                  (not (car *sast-mir-taint-rules-registered*))))
(assert-equal "Rule count is 0 after 3-pack reset" 0 (sast-rule-count))

;; Predicate unit checks: secret? (including %flags) and bounds-checked?
(let* ((sec-ctx (list (cons 'secret-regs '(%rdi))
                      (cons 'flags-secret? #t)))
       (plain-ctx (list (cons 'secret-regs '(%rdi))
                        (cons 'flags-secret? #f)))
       (chk-ctx (list (cons 'tainted-regs '(%tmp0 %tmp1))
                      (cons 'checked-regs '(%tmp0))))
       (good-seal (proof-make-seal '(:bounds-checked) '(%alloc %ret %tmp1 1)))
       (seal-ctx (list (cons 'seals (list good-seal))
                       (cons 'tainted-regs '(%tmp1))))
       (bad-seal (list '%proof-seal (vector '%proof-seal-cap) '(:bounds-checked) '(%alloc %ret %tmp1 1)))
       (bad-seal-ctx (list (cons 'seals (list bad-seal))
                           (cons 'tainted-regs '(%tmp1)))))
  (assert-true "secret? detects secret register %rdi"
               (sast-eval-where '(secret? ?x) '((?x . %rdi)) sec-ctx '%rdi))
  (assert-false "secret? ignores non-secret register %rsi"
                (sast-eval-where '(secret? ?x) '((?x . %rsi)) sec-ctx '%rsi))
  (assert-true "secret? detects %flags when flags-secret?=#t"
               (sast-eval-where '(secret? '%flags) '() sec-ctx '%jump-cond))
  (assert-false "secret? returns #f for %flags when flags-secret?=#f"
                (sast-eval-where '(secret? '%flags) '() plain-ctx '%jump-cond))
  (assert-true "bounds-checked? accepts register in checked-regs"
               (sast-eval-where '(bounds-checked? ?x) '((?x . %tmp0)) chk-ctx '%tmp0))
  (assert-false "bounds-checked? rejects unchecked tainted register"
                (sast-eval-where '(bounds-checked? ?x) '((?x . %tmp1)) chk-ctx '%tmp1))
  (assert-true "bounds-checked? accepts genuine *proof-seal-cap* :bounds-checked seal"
               (sast-eval-where '(bounds-checked? ?x) '((?x . %tmp1)) seal-ctx '%tmp1))
  (assert-false "bounds-checked? rejects forged %proof-seal without *proof-seal-cap*"
                (sast-eval-where '(bounds-checked? ?x) '((?x . %tmp1)) bad-seal-ctx '%tmp1)))

;; Forged %proof-seal rejected (PROOF-CWE-807) on SAST-TAINT-001-ALLOC-SIZE & SAST-CRYPTO-001-TIMING
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-ensure-mir-taint-rules!)
(let ((forged-alloc-lir
       (list '%lir-program
             (list '%lir-functions
                   (list '%lir-function 'forged_alloc '()
                         '(frame-size 16)
                         (list 'body
                               '(%taint-source %tmp0)
                               (list '%proof-seal (vector '%proof-seal-cap) '(:bounds-checked) '(%alloc %ret %tmp0 1))
                               '(%return %ret))))
             '(%lir-main))))
  (assert-false "Forged :bounds-checked seal on tainted %alloc rejected"
                (sast-audit-lir-program forged-alloc-lir))
  (assert-true "Forged alloc seal emits PROOF-CWE-807"
               (let loop ((ds (diagnostic-collected-list)))
                 (and (pair? ds)
                      (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                          (loop (cdr ds)))))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(let ((forged-ct-lir
       (list '%lir-program
             (list '%lir-functions
                   (list '%lir-function 'forged_ct '()
                         '(frame-size 16)
                         (list 'body
                               '(%secret-source %rdi)
                               '(%cmp %rdi 0)
                               (list '%proof-seal (vector '%proof-seal-cap) '(:constant-time) '(%jump-cond je L_end))
                               '(%label L_end)
                               '(%return 0))))
             '(%lir-main))))
  (assert-false "Forged :constant-time seal on secret branch rejected"
                (sast-audit-lir-program forged-ct-lir))
  (assert-true "Forged constant-time seal emits PROOF-CWE-807"
               (let loop ((ds (diagnostic-collected-list)))
                 (and (pair? ds)
                      (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                          (loop (cdr ds)))))))

;; Single-walk visit count invariant holds with MIR taint rule pack active
(let* ((sample-ir
        '(%lir-program
          (%lir-functions
           (%lir-function safe-mir-taint ((a) (b))
             (frame-size 32)
             (body
              (%label %L0)
              (%add %ret %tmp2)
              (%safepoint-poll)
              (%return %ret))))
          (%lir-main
           (frame-size 16)
           (body (%mov %ret 0) (%ret)))))
       (expected-nodes (%sast-test-count-sexpr-nodes sample-ir)))
  (attopass-reset-visit-counter!)
  (assert-true "Fused suite with MIR taint pack passes clean LIR"
               (run-fused-attopass-suite sast-lir-suite sample-ir))
  (assert-equal "Single-walk visit count invariant holds with MIR taint pack"
                expected-nodes (attopass-visit-counter)))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

;; -----------------------------------------------------------------------
;; 12. Compiler Hygiene & PEG ReDoS SAST Rule Pack Checks (Issue #1320)
;; -----------------------------------------------------------------------
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(sast-enable-c99-builtin-rules!)
(sast-enable-boundary-rules!)
(sast-enable-mir-taint-rules!)
(sast-enable-hygiene-rules!)
(sast-ensure-c99-security-rules!)
(sast-ensure-boundary-rules!)
(sast-ensure-mir-taint-rules!)
(sast-ensure-hygiene-rules!)
(assert-true "All 4 rule packs (c99, boundary, mir-taint, hygiene) register simultaneously"
             (and (car *sast-c99-rules-registered*)
                  (car *sast-boundary-rules-registered*)
                  (car *sast-mir-taint-rules-registered*)
                  (car *sast-hygiene-rules-registered*)))
(assert-true "Hygiene pack registers peg and scheme rules"
             (and (> (length (sast-rules-for-head-tag 'peg 'peg-repeat)) 0)
                  (> (length (sast-rules-for-head-tag 'scheme 'sast-export-issue)) 0)
                  (> (length (sast-rules-for-head-tag 'scheme 'let)) 0)))
(sast-rule-engine-reset!)
(assert-true "Multi-reset hook resets all 4 packs"
             (and (not (car *sast-c99-rules-registered*))
                  (not (car *sast-boundary-rules-registered*))
                  (not (car *sast-mir-taint-rules-registered*))
                  (not (car *sast-hygiene-rules-registered*))))
(assert-equal "Rule count is 0 after 4-pack reset" 0 (sast-rule-count))

;; 12a. SAST-PEG-001-REDOS (CWE-1333)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(set-diagnostic-format-mode! 'sarif)
(sast-ensure-hygiene-rules!)
(assert-false "PEG ReDoS catches nullable repeat (* (? (lit \"a\")))"
              (sast-audit-peg-grammar
               '(grammar NullOpt (directives) (rules (rule r (* (? (lit "a"))))))))
(assert-false "PEG ReDoS catches nested nullable repeat (* (* (lit \"a\")))"
              (sast-audit-peg-grammar
               '(grammar NullStar (directives) (rules (rule r (* (* (lit "a"))))))))
(assert-false "PEG ReDoS catches indirect nullable rule ref"
              (sast-audit-peg-grammar
               '(grammar NullInd (directives)
                  (rules
                   (rule a (* b))
                   (rule b (? (lit "x")))))))
(assert-false "PEG ReDoS catches delimiter-free nested repeat (+ (+ (lit \"a\")))"
              (sast-audit-peg-grammar
               '(grammar NestDirect (directives) (rules (rule r (+ (+ (lit "a"))))))))
(assert-false "PEG ReDoS catches indirect nested repeat via rule ref"
              (sast-audit-peg-grammar
               '(grammar NestInd (directives)
                  (rules
                   (rule a (+ b))
                   (rule b (+ (lit "x")))))))
(let ((sarif (format-diagnostics-sarif-json)))
  (assert-true "SARIF emits SAST-PEG-001-REDOS and CWE-1333"
               (and (%sast-test-str-contains? sarif "\"ruleId\":\"SAST-PEG-001-REDOS\"")
                    (%sast-test-str-contains? sarif "\"cwe\":\"CWE-1333\""))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "PEG ReDoS allows bounded repeat (repeat (? (lit \"a\")) 0 4)"
             (sast-audit-peg-grammar
              '(grammar BoundedOk (directives) (rules (rule r (repeat (? (lit "a")) 0 4))))))
(assert-true "PEG ReDoS allows non-nullable repeat (* (lit \"a\"))"
             (sast-audit-peg-grammar
              '(grammar NonNullOk (directives) (rules (rule r (* (lit "a")))))))
(assert-true "PEG ReDoS allows delimiter-guarded repeat (* (: (lit \";\") (* (char-class-inv \"\\r\\n\"))))"
             (sast-audit-peg-grammar
              '(grammar DelimOk (directives)
                 (rules (rule ws (* (: (lit ";") (* (char-class-inv "\r\n")))))))))

;; 12b. SAST-SELFHOST-007-EXPORT (CWE-710, #1310 bridge)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(set-diagnostic-format-mode! 'sarif)
(sast-ensure-hygiene-rules!)
(assert-false "Export auditor catches duplicate export"
              (sast-audit-module-header-forms
               '((%declare-extern-identifiers foo bar foo))
               '(foo bar)
               "test_dup_header.scm"))
(assert-false "Export auditor catches undefined export"
              (sast-audit-module-header-forms
               '((%declare-extern-identifiers foo ghost_sym))
               '(foo)
               "test_undef_header.scm"))
(assert-false "sast-report-export-mismatch! (#1310 bridge) emits error"
              (sast-report-export-mismatch! 'missing 'missing_fn "bridge_header.scm"))
(let ((sarif (format-diagnostics-sarif-json)))
  (assert-true "SARIF emits SAST-SELFHOST-007-EXPORT and CWE-710"
               (and (%sast-test-str-contains? sarif "\"ruleId\":\"SAST-SELFHOST-007-EXPORT\"")
                    (%sast-test-str-contains? sarif "\"cwe\":\"CWE-710\""))))
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Real src/core/module_header.scm passes duplicate export audit"
             (sast-audit-module-header-file "src/core/module_header.scm" '()))
(assert-true "Real src/core/c_driver_module_header.scm passes duplicate export audit"
             (sast-audit-module-header-file "src/core/c_driver_module_header.scm" '()))

;; 12c. SAST-SELFHOST-008-FUEL (CWE-400)
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(set-diagnostic-format-mode! 'sarif)
(sast-ensure-hygiene-rules!)
(assert-false "Fuel rule catches unbounded fixpoint-loop"
              (sast-audit-scheme-expr
               '(let fixpoint-loop ((cur init))
                  (let ((nxt (step-fn cur)))
                    (if (equal? nxt cur) cur (fixpoint-loop nxt))))))
(assert-false "Fuel rule catches unbounded iter-loop"
              (sast-audit-scheme-expr
               '(let iter-loop ((state s0))
                  (if (done? state) state (iter-loop (advance state))))))
(let ((sarif (format-diagnostics-sarif-json)))
  (assert-true "SARIF emits SAST-SELFHOST-008-FUEL and CWE-400"
               (and (%sast-test-str-contains? sarif "\"ruleId\":\"SAST-SELFHOST-008-FUEL\"")
                    (%sast-test-str-contains? sarif "\"cwe\":\"CWE-400\""))))
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Fuel rule allows counter-bounded (>= iter 8) loop"
             (sast-audit-scheme-expr
              '(let fixpoint-loop ((iter 0) (cur init))
                 (if (>= iter 8) cur (fixpoint-loop (+ iter 1) (step-fn cur))))))
(assert-true "Fuel rule allows fuel-bounded (<= fuel 0) loop"
             (sast-audit-scheme-expr
              '(let iter-loop ((fuel 100) (cur init))
                 (if (<= fuel 0) cur (iter-loop (- fuel 1) (step-fn cur))))))
(assert-true "Fuel rule allows structural (cdr xs) loop"
             (sast-audit-scheme-expr
              '(let pass-loop ((xs items) (acc init))
                 (if (null? xs) acc (pass-loop (cdr xs) (combine acc (car xs)))))))
(assert-true "Fuel rule allows genuinely sealed :terminating fixpoint-loop"
             (sast-audit-scheme-expr
              (proof-make-seal '(:terminating)
                               '(let fixpoint-loop ((cur init))
                                  (if (done? cur) cur (fixpoint-loop (advance cur)))))))
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "Fuel rule rejects forged :terminating seal (PROOF-CWE-807)"
              (sast-audit-scheme-expr
               (list '%proof-seal (vector '%proof-seal-cap) '(:terminating)
                     '(let fixpoint-loop ((cur init))
                        (if (done? cur) cur (fixpoint-loop (advance cur)))))))
(assert-true "Forged :terminating seal on fixpoint-loop emits PROOF-CWE-807"
             (let loop ((ds (diagnostic-collected-list)))
               (and (pair? ds)
                    (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                        (loop (cdr ds))))))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

;; -----------------------------------------------------------------------
;; 13. C99 Member Arrays, memcpy Src/Var-Len & Loop Bounds (#1315)
;; -----------------------------------------------------------------------
(sast-rule-engine-reset!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(set-diagnostic-format-mode! 'sarif)
(sast-enable-c99-builtin-rules!)
(sast-ensure-c99-security-rules!)

;; 13a. Struct/union member fixed-array OOB, FAM exemption, &addr[N] exemption
(let ((make-fn (lambda (body)
                 (list 'c-typed-unit '()
                       (list (list 'c-typed-fn 'test_fn 'i32 #f '() body))
                       #f '()))))
  ;; Negative: s.buf[4] where buf is int[4]
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "Struct member fixed array s.buf[4] rejected"
                (sast-audit-c99-ast
                 (make-fn
                  '(c-block
                     (c-expr-stmt
                      (c-typed i32
                               (c-index (c-typed (array i32 4)
                                                 (c-member (c-typed (struct-ref 1 S) (c-var-ref s_0 s #f)) buf #f))
                                        (c-typed i64 (c-const-val 4 "4")))))))
                 "test_1315_member_oob.c"))
  ;; Negative: p->buf[4] where buf is int[4]
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "Struct pointer member fixed array p->buf[4] rejected"
                (sast-audit-c99-ast
                 (make-fn
                  '(c-block
                     (c-expr-stmt
                      (c-typed i32
                               (c-index (c-typed (array i32 4)
                                                 (c-member (c-typed (ptr (struct-ref 1 S)) (c-var-ref p_0 p #f)) buf #t))
                                        (c-typed i64 (c-const-val 4 "4")))))))
                 "test_1315_arrow_oob.c"))
  ;; Positive: s.buf[3] in bounds
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-true "Struct member fixed array s.buf[3] accepted"
               (sast-audit-c99-ast
                (make-fn
                 '(c-block
                    (c-expr-stmt
                     (c-typed i32
                              (c-index (c-typed (array i32 4)
                                                (c-member (c-typed (struct-ref 1 S) (c-var-ref s_0 s #f)) buf #f))
                                       (c-typed i64 (c-const-val 3 "3")))))))
                "test_1315_member_ok.c"))
  ;; Positive: FAM p->tag[5] (array i8 1) and q->data[5] (array i8 #f)
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-true "FAM member p->tag[5] (len 1) and q->data[5] (len #f) exempted"
               (sast-audit-c99-ast
                (make-fn
                 '(c-block
                    (c-expr-stmt
                     (c-typed i8
                              (c-index (c-typed (array i8 1)
                                                (c-member (c-typed (ptr (struct-ref 1 F)) (c-var-ref p_0 p #f)) tag #t))
                                       (c-typed i64 (c-const-val 5 "5")))))
                    (c-expr-stmt
                     (c-typed i8
                              (c-index (c-typed (array i8 #f)
                                                (c-member (c-typed (ptr (struct-ref 2 F2)) (c-var-ref q_0 q #f)) data #t))
                                       (c-typed i64 (c-const-val 5 "5")))))))
                "test_1315_fam.c"))
  ;; Positive: legal one-past-the-end &s.buf[4]
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-true "One-past-the-end &s.buf[4] accepted"
               (sast-audit-c99-ast
                (make-fn
                 '(c-block
                    (c-expr-stmt
                     (c-typed (ptr i32)
                              (c-unop addr
                                      (c-typed i32
                                               (c-index (c-typed (array i32 4)
                                                                 (c-member (c-typed (struct-ref 1 S) (c-var-ref s_0 s #f)) buf #f))
                                                        (c-typed i64 (c-const-val 4 "4")))))))))
                "test_1315_one_past.c"))

  ;; 13b. dst-array-overflow? & src-array-overread? predicates (member, FAM, interval bounds, string literal)
  (let* ((mem-dst '(c-typed (ptr void)
                            (c-implicit-cast (ptr void)
                                             (c-typed (array i8 16)
                                                      (c-member (c-typed (struct-ref 1 S) (c-var-ref s_0 s #f)) buf #f)))))
         (fam-dst '(c-typed (array i8 1)
                            (c-member (c-typed (ptr (struct-ref 1 F)) (c-var-ref p_0 p #f)) data #t)))
         (var-n '(c-typed u64 (c-implicit-cast u64 (c-typed i32 (c-var-ref n_0 n #f)))))
         (ctx-oob '((facts (:bounds (n_0 . (32 . 32))))))
         (ctx-dead '((facts (:bounds (n_0 . (32 . 16))))))
         (ctx-guarded '((facts (:bounds (n_0 . (#f . 16))))))
         (str-hi '(c-typed (ptr i8) (c-str-val "hi")))
         (len-3 '(c-typed u64 (c-const-val 3 "3")))
         (len-10 '(c-typed u64 (c-const-val 10 "10"))))
    (assert-true "dst-array-overflow? catches c-member buf[16] with var n=(32.32)"
                 (sast-eval-where '(dst-array-overflow? ?d ?l)
                                  (list (cons '?d mem-dst) (cons '?l var-n)) ctx-oob mem-dst))
    (assert-false "dst-array-overflow? ignores dead-branch contradiction (32.16)"
                  (sast-eval-where '(dst-array-overflow? ?d ?l)
                                   (list (cons '?d mem-dst) (cons '?l var-n)) ctx-dead mem-dst))
    (assert-false "dst-array-overflow? ignores guarded (#f.16)"
                  (sast-eval-where '(dst-array-overflow? ?d ?l)
                                   (list (cons '?d mem-dst) (cons '?l var-n)) ctx-guarded mem-dst))
    (assert-false "dst-array-overflow? exempts FAM member"
                  (sast-eval-where '(dst-array-overflow? ?d ?l)
                                   (list (cons '?d fam-dst) (cons '?l len-10)) '() fam-dst))
    (assert-true "src-array-overread? catches string \"hi\" with len=10 (> 3)"
                 (sast-eval-where '(src-array-overread? ?s ?l)
                                  (list (cons '?s str-hi) (cons '?l len-10)) '() str-hi))
    (assert-false "src-array-overread? allows string \"hi\" with len=3 (incl NUL)"
                  (sast-eval-where '(src-array-overread? ?s ?l)
                                   (list (cons '?s str-hi) (cons '?l len-3)) '() str-hi))
    (assert-false "src-array-overread? exempts FAM member"
                  (sast-eval-where '(src-array-overread? ?s ?l)
                                   (list (cons '?s fam-dst) (cons '?l len-10)) '() fam-dst)))

  ;; 13c. Simple for/while loop off-by-one (SAST-CWE-787-LOOP-OOB)
  (let* ((arr-ref '(c-typed (array i32 4) (c-var-ref arr_0 arr #f)))
         (idx-i   '(c-typed i64 (c-implicit-cast i64 (c-typed i32 (c-var-ref i_0 i #f)))))
         (idx-ip1 '(c-typed i64 (c-binop + (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 1 "1")))))
         (for-body (list 'c-block (list 'c-expr-stmt (list 'c-typed 'i32 (list 'c-index arr-ref idx-i)))))
         (for-body-p1 (list 'c-block (list 'c-expr-stmt (list 'c-typed 'i32 (list 'c-index arr-ref idx-ip1)))))
         (for-oob (list 'c-for
                        '(c-typed-decls (c-typed-decl i_0 i i32 #f (c-typed i32 (c-const-val 0 "0"))))
                        '(c-typed i32 (c-binop <= (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                        '(c-typed i32 (c-unop post++ (c-typed i32 (c-var-ref i_0 i #f))))
                        for-body))
         (for-ok  (list 'c-for
                        '(c-typed-decls (c-typed-decl i_0 i i32 #f (c-typed i32 (c-const-val 0 "0"))))
                        '(c-typed i32 (c-binop < (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                        '(c-typed i32 (c-unop post++ (c-typed i32 (c-var-ref i_0 i #f))))
                        for-body))
         (for-p1  (list 'c-for
                        '(c-typed-decls (c-typed-decl i_0 i i32 #f (c-typed i32 (c-const-val 0 "0"))))
                        '(c-typed i32 (c-binop < (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                        '(c-typed i32 (c-unop post++ (c-typed i32 (c-var-ref i_0 i #f))))
                        for-body-p1))
         (for-if-guard (list 'c-for
                             '(c-typed-decls (c-typed-decl i_0 i i32 #f (c-typed i32 (c-const-val 0 "0"))))
                             '(c-typed i32 (c-binop <= (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                             '(c-typed i32 (c-unop post++ (c-typed i32 (c-var-ref i_0 i #f))))
                             (list 'c-block
                                   (list 'c-if
                                         '(c-typed i32 (c-binop < (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                                         for-body #f))))
         (for-break (list 'c-for
                          '(c-typed-decls (c-typed-decl i_0 i i32 #f (c-typed i32 (c-const-val 0 "0"))))
                          '(c-typed i32 (c-binop <= (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                          '(c-typed i32 (c-unop post++ (c-typed i32 (c-var-ref i_0 i #f))))
                          (list 'c-block
                                '(c-if (c-typed i32 (c-binop == (c-typed i32 (c-var-ref i_0 i #f)) (c-typed i32 (c-const-val 4 "4"))))
                                       (c-break) #f)
                                (list 'c-expr-stmt (list 'c-typed 'i32 (list 'c-index arr-ref idx-i)))))))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-false "for (i=0; i<=4; i++) arr[i] triggers SAST-CWE-787-LOOP-OOB"
                  (sast-audit-c99-ast (make-fn for-oob) "test_1315_loop_oob.c"))
    (let ((sarif (format-diagnostics-sarif-json)))
      (assert-true "SARIF emits SAST-CWE-787-LOOP-OOB and CWE-125/CWE-787"
                   (and (%sast-test-str-contains? sarif "\"ruleId\":\"SAST-CWE-787-LOOP-OOB\"")
                        (%sast-test-str-contains? sarif "\"cwe\":\"CWE-125/CWE-787\""))))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-true "for (i=0; i<4; i++) arr[i] accepted"
                 (sast-audit-c99-ast (make-fn for-ok) "test_1315_loop_ok.c"))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-false "for (i=0; i<4; i++) arr[i+1] rejected"
                  (sast-audit-c99-ast (make-fn for-p1) "test_1315_loop_p1.c"))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-true "for loop with if (i < 4) guard exempted"
                 (sast-audit-c99-ast (make-fn for-if-guard) "test_1315_loop_guard.c"))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-true "for loop with if (i == 4) break exempted"
                 (sast-audit-c99-ast (make-fn for-break) "test_1315_loop_break.c"))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-true "for loop with genuine :bounds-checked seal exempted"
                 (sast-audit-c99-ast (make-fn (proof-make-seal '(:bounds-checked) for-oob)) "test_1315_loop_sealed.c"))
    (reset-diagnostic-state!)
    (sast-reset-violations!)
    (assert-false "for loop with forged :bounds-checked seal emits PROOF-CWE-807"
                  (sast-audit-c99-ast
                   (make-fn (list '%proof-seal (vector '%proof-seal-cap) '(:bounds-checked) for-oob))
                   "test_1315_loop_forged.c"))
    (assert-true "Forged seal on loop emits PROOF-CWE-807"
                 (let loop ((ds (diagnostic-collected-list)))
                   (and (pair? ds)
                        (or (eq? (diagnostic-code (car ds)) 'PROOF-CWE-807)
                            (loop (cdr ds))))))))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

(test-end)
(assert-report)
