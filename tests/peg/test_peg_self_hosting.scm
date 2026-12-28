;;; =======================================================================
;;; Test Suite: Pure Scheme PEG Compiler Self-Hosting & Fixed-Point Verification
;;; Conforms to DSN-25 Phase 4 & DSN-33-04 §3.2, Issue #894
;;; =======================================================================

(display "\n=== [Test Suite: Pure Scheme PEG Compiler Self-Hosting (Issue #894)] ===\n\n")

;;; -----------------------------------------------------------------------
;;; Group 1: Parse Meta-Grammar Specification (src/peg/grammars/peg_meta.peg)
;;; -----------------------------------------------------------------------

(display "--- Group 1: Parse peg_meta.peg with Bootstrap Parser ---\n")

(define meta-grammar-text
  (read-all-file-text "src/peg/grammars/peg_meta.peg"))

(assert-true "peg_meta.peg text loaded" (> (string-length meta-grammar-text) 0))

(define stage0-ast
  (parse-peg-grammar meta-grammar-text))

(assert-true "stage0-ast is <peg-grammar-def>" (peg-grammar-def? stage0-ast))
(assert-equal "grammar name is MetaGrammar" 'MetaGrammar (peg-grammar-def-name stage0-ast))
(assert-true "stage0-ast has rules" (> (length (peg-grammar-def-rules stage0-ast)) 10))
(assert-equal "production parse-peg-grammar matches parse-peg-grammar-bootstrap on peg_meta.peg"
              (ast->sexpr (optimize-grammar (parse-peg-grammar-bootstrap meta-grammar-text)))
              (ast->sexpr (optimize-grammar stage0-ast)))

(display (string-append "Parsed "
                        (number->string (length (peg-grammar-def-rules stage0-ast)))
                        " rules from peg_meta.peg\n"))

;;; -----------------------------------------------------------------------
;;; Group 2: Self-Host Synthesized Stage 1 Parser
;;; -----------------------------------------------------------------------

(display "--- Group 2: Synthesize Stage 1 Parser from AST ---\n")

(define stage1-parser
  (compile-peg-grammar stage0-ast 'grammar_file))

(assert-true "stage1-parser procedure synthesized" (procedure? stage1-parser))

;; Test Stage 1 Parser on a sample grammar
(define sample-calc-grammar
"grammar Mini
expr: term '+' expr | term
term: [0-9]+
")

(let ((res (peg-parse-partial stage1-parser sample-calc-grammar)))
  (assert-true "stage1-parser parses sample grammar" (pair? res))
  (display "Stage 1 parser successfully parsed sample grammar.\n"))

;;; -----------------------------------------------------------------------
;;; Group 3: Fixed-Point Self-Hosting Verification: P1(peg_meta.peg)
;;; -----------------------------------------------------------------------

(display "--- Group 3: Fixed-Point Verification P1(peg_meta.peg) ---\n")

(let* ((ctx (make-parse-context meta-grammar-text))
       (res (vector #f #f 0)))
  (stage1-parser
   ctx 0
   (lambda (val next-pos fk)
     (vector-set! res 0 #t)
     (vector-set! res 1 val)
     (vector-set! res 2 next-pos))
   (lambda ()
     (vector-set! res 0 #f)))
  (let ((matched (vector-ref res 0))
        (result-pos (vector-ref res 2)))
    (display (string-append "Matched: " (if matched "#t" "#f")
                            ", result-pos: " (number->string result-pos)
                            ", max-pos: " (number->string (parse-ctx-max-pos ctx))
                            " / " (number->string (string-length meta-grammar-text)) "\n"))
    (assert-true "stage1-parser parses peg_meta.peg itself (Fixed-Point)" matched)
    (assert-equal "stage1-parser consumes full peg_meta.peg to EOF"
                  (string-length meta-grammar-text)
                  result-pos)))

;;; -----------------------------------------------------------------------
;;; Group 4: Direct-Style Source Self-Hosting Fixed-Point (Stage 1 == Stage 2)
;;; -----------------------------------------------------------------------

(display "--- Group 4: Direct-Style Source Self-Hosting Fixed-Point (Issue #948) ---\n")

(let* ((opts (peg-meta-emit-options))
       (stage1-scm (emit-peg-grammar->scheme stage0-ast opts))
       (stage1-path "build/peg_meta_stage1.scm")
       (stage2-path "build/peg_meta_stage2.scm")
       (committed-scm (read-all-file-text "src/peg/compiler/generated_meta_parser.scm")))
  (call-with-output-file stage1-path
    (lambda (port)
      (display stage1-scm port)))
  (load stage1-path)
  (let* ((parse-fn (eval 'peg-meta-parse (interaction-environment)))
         (cst1 (parse-fn meta-grammar-text))
         (stage1-ast (optimize-grammar (peg-meta-cst->ast cst1)))
         (stage2-scm (emit-peg-grammar->scheme stage1-ast opts)))
    (call-with-output-file stage2-path
      (lambda (port)
        (display stage2-scm port)))
    (assert-equal "Stage 1 CST->AST matches Stage 0 optimized AST"
                  (ast->sexpr (optimize-grammar stage0-ast))
                  (ast->sexpr stage1-ast))
    (assert-true "Direct-Style Stage 1 .scm == Stage 2 .scm (byte-identical fixed point)"
                 (string=? stage1-scm stage2-scm))
    (assert-true "Stage 1 .scm matches committed generated_meta_parser.scm"
                 (string=? stage1-scm committed-scm))
    (display (string-append "[PASS] Stage 1 == Stage 2 fixed-point verified ("
                            (number->string (string-length stage1-scm))
                            " bytes).\n"))))

;;; -----------------------------------------------------------------------
;;; Group 5: All 17 Grammars Differential Oracle & Parity Edge Cases (Issue #1251)
;;; -----------------------------------------------------------------------

(display "--- Group 5: 17-Grammar Differential Oracle & Parity Edge Cases (Issue #1251) ---\n")

(define (%test-assert-meta-parity label src)
  (let ((boot-ast (ast->sexpr (optimize-grammar (parse-peg-grammar-bootstrap src))))
        (prod-ast (ast->sexpr (optimize-grammar (parse-peg-grammar src)))))
    (assert-equal label boot-ast prod-ast)))

(define oracle-17-grammars
  '("src/peg/grammars/bibtex.peg"
    "src/peg/grammars/c99.peg"
    "src/peg/grammars/calc.peg"
    "src/peg/grammars/graph_query.peg"
    "src/peg/grammars/pdf_cmap.peg"
    "src/peg/grammars/peg_meta.peg"
    "src/peg/grammars/scheme_s_expr.peg"
    "src/peg/grammars/search_query.peg"
    "src/peg/grammars/sql_admin.peg"
    "src/peg/grammars/sql_ddl.peg"
    "src/peg/grammars/sql_dml.peg"
    "src/peg/grammars/sql_dql.peg"
    "src/peg/grammars/sql_expr.peg"
    "src/peg/grammars/turtle.peg"
    "src/peg/grammars/yaml_frontmatter.peg"
    "examples/dsl/mini_rules/rules.peg"
    "src/workbench/examples/cti_ql.peg"))

(for-each
 (lambda (fpath)
   (let ((src (read-all-file-text fpath)))
     (assert-true (string-append fpath " loaded") (> (string-length src) 0))
     (%test-assert-meta-parity (string-append "17-grammar parity: " fpath) src)))
 oracle-17-grammars)
(display "[PASS] All 17/17 grammars matched bootstrap oracle (ast->sexpr).\n")

;; Edge Case 1: Arbitrary top-level order, arbitrary @directive, anonymous grammar, rule named grammar_file/grammar
(%test-assert-meta-parity
 "edge 1a: arbitrary @directive & order"
 "@header { h1 }\n@subheader { s1 }\ngrammar T\nr: \"a\"\n@trailer { t1 }\n")
(%test-assert-meta-parity
 "edge 1b: anonymous grammar without grammar decl"
 "r: \"a\" | \"b\"\n")
(%test-assert-meta-parity
 "edge 1c: rule named grammar_file and grammar"
 "grammar_file: \"a\"\ngrammar_tail: \"b\"\n")

;; Edge Case 2: new_rule_head lookahead with optional [type] and (memo) and line-start guard
(%test-assert-meta-parity
 "edge 2a: line-start : / = / <- vs mid-line bindings"
 "grammar T\nr1: a=b c:d\nr2 = \"x\"\nr3 <- \"y\"\n")
(let ((check-head
       (lambda (label txt start-pos expect-match?)
         (let* ((ctx (make-parse-context txt))
                (res (peg-ds:meta-new-rule-head ctx start-pos)))
           (assert-equal label expect-match? (and res #t))))))
  (check-head "edge 2b: new_rule_head [type] (memo):" "r [int] (memo): 'a'" 0 #t)
  (check-head "edge 2c: new_rule_head [type]:" "r [int]: 'a'" 0 #t)
  (check-head "edge 2d: new_rule_head (memo):" "r (memo): 'a'" 0 #t)
  (check-head "edge 2e: new_rule_head plain :" "r: 'a'" 0 #t)
  (check-head "edge 2f: new_rule_head plain =" "r = 'a'" 0 #t)
  (check-head "edge 2g: new_rule_head plain <-" "r <- 'a'" 0 #t)
  (check-head "edge 2h: new_rule_head mid-line rejected" "  r: 'a'" 2 #f))

;; Edge Case 3: && positive lookahead alias vs &
(%test-assert-meta-parity
 "edge 3: && positive lookahead alias"
 "grammar T\nr: &&\"a\" \"a\" | &\"b\" \"b\"\n")

;; Edge Case 4: [expr] optional bracket vs [a-z] / [^0-9] char-class
(%test-assert-meta-parity
 "edge 4: [expr] vs [a-z] and [^0-9]"
 "grammar T\nr: [a-z] [^0-9] [foo] [\"a\" | \"b\"] [ws \",\"] [ \"a\" | \"b\" ]\n")

;; Edge Case 5: Triple-quoted string literals ('''...''' and """...""")
(%test-assert-meta-parity
 "edge 5a: triple single-quoted literal"
 "grammar T\nr: '''hello 'x' world'''\n")
(%test-assert-meta-parity
 "edge 5b: triple double-quoted literal"
 "grammar T\nr: \"\"\"hello \"x\" world\"\"\"\n")
(%test-assert-meta-parity
 "edge 5c: empty triple-quoted literals & escapes"
 "grammar T\nr: \"\"\"\"\"\" | '''''' | \"\"\"a\\nb\\tc\\r\"\"\"\n")

;; Edge Case 6: Leading | vs leading / regex literal, / alternative separator, per-alt { ... } action
(%test-assert-meta-parity
 "edge 6: leading |, regex literal, / alt, per-alt actions"
 "grammar T\nr1:\n | /(?i)OR/\n | \"x\" { act1 } / \"y\" { act2 }\nr2: /abc/ { act3 }\n")

;; Security: CWE-400 recursion depth limit preserved on Direct-Style meta-parser
(let ((depth-hit?
       (let ((prev-abort (car *compiler-abort-on-error*)))
         (reset-diagnostic-state!)
         (set-diagnostic-suppress-output! #t)
         (set-car! *compiler-abort-on-error* #f)
         (let ((res (guard (ex (else 'raised))
                      (let ((ctx (make-parse-context "grammar T\nr: ((((((((\"a\"))))))))\n" 1)))
                        (peg-meta-grammar_file ctx 0)
                        #f))))
           (set-car! *compiler-abort-on-error* prev-abort)
           (set-diagnostic-suppress-output! #f)
           (or (eq? res 'raised)
               (let loop ((ds (diagnostic-collected-list)))
                 (and (pair? ds)
                      (or (and (eq? (diagnostic-code (car ds)) 'COMPILER_ERROR)
                               (string=? (diagnostic-message (car ds))
                                         "Maximum parsing recursion depth exceeded"))
                          (loop (cdr ds))))))))))
  (assert-true "CWE-400 max-depth guard rejects deep nesting" depth-hit?))

;; Phase 1 (Issue #1252): Verify peg_meta.peg contains zero legacy Python code
(let ((contains-substr?
       (lambda (hay needle)
         (let ((hlen (string-length hay))
               (nlen (string-length needle)))
           (let loop ((i 0))
             (cond
               ((> (+ i nlen) hlen) #f)
               ((string=? (substring hay i (+ i nlen)) needle) #t)
               (else (loop (+ i 1)))))))))
  (assert-false "peg_meta.peg has zero 'import '" (contains-substr? meta-grammar-text "import "))
  (assert-false "peg_meta.peg has zero 'def '" (contains-substr? meta-grammar-text "def "))
  (assert-false "peg_meta.peg has zero 'return '" (contains-substr? meta-grammar-text "return ")))

;;; -----------------------------------------------------------------------
;;; Group 6: SAST-PEG-001-REDOS Audit Across Synthetic & All 17 Grammars (#1320)
;;; -----------------------------------------------------------------------

(display "--- Group 6: SAST-PEG-001-REDOS Audit (Issue #1320) ---\n")

(sast-rule-engine-reset!)
(sast-enable-hygiene-rules!)
(sast-ensure-hygiene-rules!)
(reset-diagnostic-state!)
(sast-reset-violations!)
(if (not (%pass-verbose?))
    (set-diagnostic-suppress-output! #t))

(assert-false "SAST-PEG-001-REDOS detects nullable repeat (\"a\"?)*"
              (sast-audit-peg-grammar (ast->sexpr (parse-peg-grammar "grammar BadNull\nr: (\"a\"?)*\n"))))
(assert-false "SAST-PEG-001-REDOS detects direct nested repeat (\"a\"+)+"
              (sast-audit-peg-grammar (ast->sexpr (parse-peg-grammar "grammar BadNest\nr: (\"a\"+)+\n"))))
(assert-false "SAST-PEG-001-REDOS detects indirect nested repeat via rule ref"
              (sast-audit-peg-grammar (ast->sexpr (parse-peg-grammar "grammar BadInd\na: b+\nb: \"x\"+\n"))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "Clean delimiter-separated PEG grammar passes SAST-PEG-001-REDOS"
             (sast-audit-peg-grammar (ast->sexpr (parse-peg-grammar "grammar Good\nr: [a-z]+ (\",\" [a-z]+)*\n"))))

(for-each
 (lambda (fpath)
   (let* ((src (read-all-file-text fpath))
          (raw-ast (parse-peg-grammar src))
          (opt-ast (optimize-grammar raw-ast)))
     (assert-true (string-append "SAST-PEG-001-REDOS raw 0 FP: " fpath)
                  (sast-audit-peg-grammar (ast->sexpr raw-ast)))
     (assert-true (string-append "SAST-PEG-001-REDOS opt 0 FP: " fpath)
                  (sast-audit-peg-grammar (ast->sexpr opt-ast)))))
 oracle-17-grammars)
(assert-equal "All 17 grammars (raw + optimized) produce 0 ReDoS violations"
              0 (sast-violation-count))
(set-diagnostic-suppress-output! #f)

(display "\n[PASS] All PEG Self-Hosting tests passed successfully.\n\n")
