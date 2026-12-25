;;; =======================================================================
;;; Test Suite: Direct-Style Static Scheme PEG Parser Generator (Issue #948)
;;; Verifies static Nullability/Left-Corner/Tarjan SCC classification,
;;; generated code hygiene & security guards, CPS differential semantics,
;;; hook options, and full 14-grammar .scm emission.
;;; =======================================================================

(display "\n=== [Test Suite: Direct-Style Static Scheme PEG Generator (Issue #948)] ===\n\n")

;;; -----------------------------------------------------------------------
;;; Helpers (zero local set!, zero external SRFI-13 dependencies)
;;; -----------------------------------------------------------------------

(define (%test-str-contains? haystack needle)
  (let ((hlen (string-length haystack))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring haystack i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (%test-write-and-load! path code-str)
  (call-with-output-file path
    (lambda (port)
      (display code-str port)))
  (load path))

(define (%test-eval-sym sym)
  (eval sym (interaction-environment)))

(define (%test-raises? thunk)
  (guard (ex (else #t))
    (thunk)
    #f))

;;; -----------------------------------------------------------------------
;;; Group 1: Static Grammar Analysis (Nullability, Left-Corner & Tarjan SCC)
;;; -----------------------------------------------------------------------

(display "--- Group 1: Static Grammar Analysis & Tarjan SCC Classification ---\n")

(define lr-sample-ast
  (optimize-grammar
   (sexpr->ast
    '(grammar LrSample
       (directives)
       (rules
        ;; Direct LR: expr -> expr "+" term | term
        (rule expr (memo) (/ (: expr (lit "+") term) term))
        ;; Nullable-prefix indirect LR: a -> opt_p b "x" | "y", b -> a
        (rule a (memo) (/ (: (? opt_p) b (lit "x")) (lit "y")))
        (rule opt_p (memo) (lit "a"))
        (rule b (memo) a)
        ;; Non-LR memo (references leaf num)
        (rule term (memo) (/ (: (lit "(") expr (lit ")")) num))
        ;; Pure lexical leaf (no rule refs)
        (rule num (memo) (+ (char-class "0-9"))))))))

(let* ((nullable (peg-compute-nullable-rules lr-sample-ast))
       (graph (peg-compute-left-corner-graph lr-sample-ast nullable))
       (cls-auto (peg-classify-rules lr-sample-ast '((memo-mode . auto))))
       (cls-all  (peg-classify-rules lr-sample-ast '((memo-mode . all))))
       (cls-none (peg-classify-rules lr-sample-ast '((memo-mode . none))))
       (cls-no-expr (peg-classify-rules lr-sample-ast '((memo-mode . auto) (no-memo . (expr))))))
  (assert-equal "expr classified as lr in auto" 'lr (cdr (assq 'expr cls-auto)))
  (assert-equal "a classified as lr via indirect nullable cycle" 'lr (cdr (assq 'a cls-auto)))
  (assert-equal "b classified as lr via mutual SCC with a" 'lr (cdr (assq 'b cls-auto)))
  (assert-equal "opt_p classified as bare leaf" 'bare (cdr (assq 'opt_p cls-auto)))
  (assert-equal "num classified as bare leaf" 'bare (cdr (assq 'num cls-auto)))
  ;; Note: term starts with '(' or num (non-LR in left-corner graph), references expr -> memo
  (assert-equal "term classified as memo in auto" 'memo (cdr (assq 'term cls-auto)))
  (assert-true "a has b as left-corner due to (? opt_p) nullable prefix"
               (and (memq 'b (cdr (assq 'a graph))) #t))
  (assert-equal "num classified as memo under memo-mode=all" 'memo (cdr (assq 'num cls-all)))
  (assert-equal "expr classified as bare under memo-mode=none" 'bare (cdr (assq 'expr cls-none)))
  (assert-equal "expr excluded by no-memo" 'bare (cdr (assq 'expr cls-no-expr))))

;;; -----------------------------------------------------------------------
;;; Group 2: Generated Code Hygiene & Security Guards (CWE-94 / CWE-22)
;;; -----------------------------------------------------------------------

(display "--- Group 2: Generated Code Hygiene & CWE-94 / CWE-22 Guards ---\n")

(let ((code (emit-peg-grammar->scheme lr-sample-ast '((prefix . "hyg-")))))
  (assert-false "zero peg:seq" (%test-str-contains? code "peg:seq"))
  (assert-false "zero peg:alt" (%test-str-contains? code "peg:alt"))
  (assert-false "zero peg:star" (%test-str-contains? code "peg:star"))
  (assert-false "zero peg:plus" (%test-str-contains? code "peg:plus"))
  (assert-false "zero peg:opt" (%test-str-contains? code "peg:opt"))
  (assert-false "zero peg:and" (%test-str-contains? code "peg:and"))
  (assert-false "zero peg:not" (%test-str-contains? code "peg:not"))
  (assert-false "zero peg:gather" (%test-str-contains? code "peg:gather"))
  (assert-false "zero peg:rule" (%test-str-contains? code "peg:rule"))
  (assert-false "zero rule-cells" (%test-str-contains? code "rule-cells"))
  (assert-false "zero local set!" (%test-str-contains? code "(set! "))
  (assert-true "uses peg-ds:rule-lr for LR rule" (%test-str-contains? code "peg-ds:rule-lr"))
  (assert-true "uses peg-ds:rule-memo for memo rule" (%test-str-contains? code "peg-ds:rule-memo"))
  (assert-true "hoists char-class pred" (%test-str-contains? code "(define *hyg-cc-0*")))

;; CWE-94 invalid identifier rejection
(let ((bad-ast (sexpr->ast '(grammar BadIdent (directives) (rules (rule |bad ident| (lit "x")))))))
  (assert-true "CWE-94 rejects space in rule identifier"
               (%test-raises? (lambda () (emit-peg-grammar->scheme bad-ast)))))
(assert-true "CWE-94 rejects paren injection in prefix"
             (%test-raises? (lambda () (emit-peg-grammar->scheme lr-sample-ast '((prefix . "a) (evil"))))))

;; CWE-22 path traversal rejection
(assert-true "CWE-22 rejects .. path traversal"
             (%test-raises? (lambda () (write-peg-file->scheme! "src/peg/grammars/calc.peg" "../evil.scm"))))
(assert-true "CWE-22 rejects empty output path"
             (%test-raises? (lambda () (write-peg-file->scheme! "src/peg/grammars/calc.peg" ""))))

;;; -----------------------------------------------------------------------
;;; Group 3: CPS vs Direct-Style Differential Semantics & Hooks
;;; -----------------------------------------------------------------------

(display "--- Group 3: CPS vs Direct-Style Differential Tests ---\n")

(define (assert-diff-equal label cps-p ds-parse-partial ds-parse inputs)
  (for-each
   (lambda (inp)
     (let ((cps-part (peg-parse-partial cps-p inp))
           (ds-part  (ds-parse-partial inp)))
       (assert-equal (string-append label " [partial: " inp "]") cps-part ds-part)
       (if cps-part
           (let ((cps-full? (guard (ex (else #f)) (peg-parse cps-p inp) #t))
                 (ds-full?  (guard (ex (else #f)) (ds-parse inp) #t)))
             (assert-equal (string-append label " [full?: " inp "]") cps-full? ds-full?)))))
   inputs))

;; 3a. calc.peg differential
(let* ((calc-ast (parse-peg-grammar (read-all-file-text "src/peg/grammars/calc.peg")))
       (calc-cps (compile-peg-grammar calc-ast 'expr))
       (calc-scm (emit-peg-grammar->scheme calc-ast '((prefix . "dcalc-") (entry . expr)))))
  (%test-write-and-load! "build/test_emit_scm/_diff_calc.scm" calc-scm)
  (assert-diff-equal "calc.peg"
                     calc-cps
                     (%test-eval-sym 'dcalc-parse-partial)
                     (%test-eval-sym 'dcalc-parse)
                     '("42" "10 + 20 * 3" "(10 + 20) * 3" "1 - 2 + 3" "bad")))

;; 3b. Comprehensive LR (direct + mutual + nullable prefix), gather, lookahead, line-start, named, zero-width *
(define feat-ast
  (sexpr->ast
   '(grammar FeatDiff
      (directives)
      (rules
       ;; Direct left recursion
       (rule arith (memo) (/ (: arith (lit "+") digits) digits))
       ;; Indirect LR through b + nullable prefix
       (rule ind_a (memo) (/ (: (? opt_p) ind_b (lit "x")) (lit "y")))
       (rule opt_p (memo) (lit "p"))
       (rule ind_b (memo) ind_a)
       ;; Right recursion
       (rule rrec (memo) (/ (: (lit "a") rrec) (lit "b")))
       ;; Gather + and *
       (rule gplus (memo) (gather+ (lit ",") digits))
       (rule gstar (memo) (gather* (lit ",") digits))
       ;; Lookahead & / ! and line-start and named
       (rule pat (memo) (: line-start (bind head (: (& (lit "ab")) (lit "a"))) (bind tail (: (! (lit "x")) (+ (char-class "a-z"))))))
       ;; Zero-width star progress guard
       (rule zstar (memo) (* (? (lit "a"))))
       (rule digits (memo) (+ (char-class "0-9")))))))

(let ((feat-scm (emit-peg-grammar->scheme feat-ast '((prefix . "dfeat-")))))
  (%test-write-and-load! "build/test_emit_scm/_diff_feat.scm" feat-scm)
  ;; arith
  (let ((cps-arith (compile-peg-grammar feat-ast 'arith))
        (ds-arith  (%test-eval-sym 'dfeat-arith)))
    (assert-diff-equal "direct LR"
                       cps-arith
                       (lambda (s) (peg-ds:parse-partial ds-arith s))
                       (lambda (s) (peg-ds:parse ds-arith s))
                       '("7" "1+2+3+4" "x")))
  ;; ind_a
  (let ((cps-ind (compile-peg-grammar feat-ast 'ind_a))
        (ds-ind  (%test-eval-sym 'dfeat-ind_a)))
    (assert-diff-equal "indirect nullable-prefix LR"
                       cps-ind
                       (lambda (s) (peg-ds:parse-partial ds-ind s))
                       (lambda (s) (peg-ds:parse ds-ind s))
                       '("y" "yx" "yxx" "pyxx" "pyx" "z")))
  ;; rrec
  (let ((cps-rrec (compile-peg-grammar feat-ast 'rrec))
        (ds-rrec  (%test-eval-sym 'dfeat-rrec)))
    (assert-diff-equal "right recursion"
                       cps-rrec
                       (lambda (s) (peg-ds:parse-partial ds-rrec s))
                       (lambda (s) (peg-ds:parse ds-rrec s))
                       '("b" "ab" "aaab" "aaa")))
  ;; gather+ / gather*
  (let ((cps-gp (compile-peg-grammar feat-ast 'gplus))
        (ds-gp  (%test-eval-sym 'dfeat-gplus))
        (cps-gs (compile-peg-grammar feat-ast 'gstar))
        (ds-gs  (%test-eval-sym 'dfeat-gstar)))
    (assert-diff-equal "gather+"
                       cps-gp
                       (lambda (s) (peg-ds:parse-partial ds-gp s))
                       (lambda (s) (peg-ds:parse ds-gp s))
                       '("1" "1,2,3" ""))
    (assert-diff-equal "gather*"
                       cps-gs
                       (lambda (s) (peg-ds:parse-partial ds-gs s))
                       (lambda (s) (peg-ds:parse ds-gs s))
                       '("" "1" "1,2")))
  ;; pat (&, !, ^, bind)
  (let ((cps-pat (compile-peg-grammar feat-ast 'pat))
        (ds-pat  (%test-eval-sym 'dfeat-pat)))
    (assert-diff-equal "lookahead/line-start/named"
                       cps-pat
                       (lambda (s) (peg-ds:parse-partial ds-pat s))
                       (lambda (s) (peg-ds:parse ds-pat s))
                       '("ab" "abc" "ax" "bb")))
  ;; zero-width star
  (let ((cps-zs (compile-peg-grammar feat-ast 'zstar))
        (ds-zs  (%test-eval-sym 'dfeat-zstar)))
    (assert-diff-equal "zero-width star progress guard"
                       cps-zs
                       (lambda (s) (peg-ds:parse-partial ds-zs s))
                       (lambda (s) (peg-ds:parse ds-zs s))
                       '("" "aab")))
  ;; syntax error max-pos / expected parity
  (let* ((bad-input "1+x")
         (cps-err (guard (ex (else ex)) (peg-parse (compile-peg-grammar feat-ast 'arith) bad-input) #f))
         (ds-err  (guard (ex (else ex)) (peg-ds:parse (%test-eval-sym 'dfeat-arith) bad-input) #f)))
    (assert-true "CPS raises PEGSyntaxError on 1+x" (and cps-err #t))
    (assert-true "Direct-Style raises PEGSyntaxError on 1+x" (and ds-err #t))))

;; 3c. Cut (~) operator semantics & extra-params / overrides / decorators hooks
(define cut-hook-ast
  (sexpr->ast
   '(grammar CutHook
      (directives)
      (rules
       (rule stmt (memo) (/ (: (lit "a") cut (lit "b"))
                            (: (lit "a") (lit "c"))))
       (rule wrap (memo) (+ (char-class "a-z")))))))

(define (%test-join-decorator val)
  (cons 'wrapped val))

(let ((cut-scm
       (emit-peg-grammar->scheme
        cut-hook-ast
        '((prefix . "ch-")
          (extra-params . (env))
          (decorators . ((wrap . "%test-join-decorator")))
          (overrides . ((stmt . "(let ((r (or (let ((sp (peg-ds:lit1 ctx pos #\\a \"a\" \"'a'\"))) (if sp (let ((cp (peg-ds:cut ctx sp))) (peg-ds:lit1 ctx cp #\\b \"b\" \"'b'\")) #f)) (if (not (parse-ctx-cut? ctx)) (let ((sp2 (peg-ds:lit1 ctx pos #\\a \"a\" \"'a'\"))) (if sp2 (peg-ds:lit1 ctx sp2 #\\c \"c\" \"'c'\") #f)) #f)))) r)")))))))
  (assert-true "cut-scm threads extra-params env" (%test-str-contains? cut-scm "(define (ch-wrap ctx env pos)"))
  ;; Also test default cut emitter without override
  (let ((cut-default-scm (emit-peg-grammar->scheme cut-hook-ast '((prefix . "cd-") (decorators . ((wrap . "%test-join-decorator")))))))
    (%test-write-and-load! "build/test_emit_scm/_diff_cut.scm" cut-default-scm)
    (let ((p-stmt (%test-eval-sym 'cd-stmt))
          (p-wrap (%test-eval-sym 'cd-wrap)))
      (assert-true "cut succeeds on ab" (pair? (peg-ds:parse-partial p-stmt "ab")))
      (assert-false "cut commits first branch and rejects ac" (peg-ds:parse-partial p-stmt "ac"))
      (assert-equal "decorator transforms wrap result"
                    '(wrapped "h" "i")
                    (car (peg-ds:parse-partial p-wrap "hi"))))))

;;; -----------------------------------------------------------------------
;;; Group 4: Emit Direct-Style .scm for All 14 src/peg/grammars/*.peg Files
;;; -----------------------------------------------------------------------

(display "--- Group 4: Emit Direct-Style .scm for All 14 Grammars ---\n")

(define all-grammar-files
  '(("calc.peg"             . "g_calc-")
    ("search_query.peg"     . "g_search-")
    ("graph_query.peg"      . "g_graph-")
    ("yaml_frontmatter.peg" . "g_yaml-")
    ("sql_expr.peg"         . "g_sql_expr-")
    ("sql_dql.peg"          . "g_sql_dql-")
    ("sql_dml.peg"          . "g_sql_dml-")
    ("sql_ddl.peg"          . "g_sql_ddl-")
    ("sql_admin.peg"        . "g_sql_admin-")
    ("bibtex.peg"           . "g_bibtex-")
    ("pdf_cmap.peg"         . "g_pdf_cmap-")
    ("turtle.peg"           . "g_turtle-")
    ("peg_meta.peg"         . "g_peg_meta-")
    ("c99.peg"              . "g_c99-")))

(for-each
 (lambda (entry)
   (let* ((fname (car entry))
          (pfx (cdr entry))
          (in-path (string-append "src/peg/grammars/" fname))
          (out-path (string-append "build/test_emit_scm/" fname ".scm")))
     (write-peg-file->scheme! in-path out-path (list (cons 'prefix pfx)))
     (let ((emitted (read-all-file-text out-path)))
       (assert-true (string-append fname " emitted non-empty .scm") (> (string-length emitted) 200))
       (assert-false (string-append fname " has zero peg:seq") (%test-str-contains? emitted "peg:seq"))
       (assert-false (string-append fname " has zero local set!") (%test-str-contains? emitted "(set! "))
       (display (string-append "[PASS] emitted " out-path " ("
                               (number->string (string-length emitted))
                               " bytes)\n")))))
 all-grammar-files)

;;; -----------------------------------------------------------------------
;;; Group 5: Opt-In Scheme Semantic Actions & CWE-94 Guards (Issue #1252)
;;; -----------------------------------------------------------------------

(display "--- Group 5: Opt-In Scheme Semantic Actions & CWE-94 Guards (Issue #1252) ---\n")

;; 5a. Default-deny backward compatibility: default and (action-lang . none) ignore actions
(let* ((untrusted-peg
        "grammar Untrusted\nr: a=[0-9]+ { (eval '(delete-file \"x\")) } | b='x' { return 1 + 2 }\n")
       (code-default (emit-peg-string->scheme untrusted-peg '((prefix . "utd-"))))
       (code-none    (emit-peg-string->scheme untrusted-peg '((prefix . "utn-") (action-lang . none)))))
  (assert-false "default-deny omits eval" (%test-str-contains? code-default "eval"))
  (assert-false "default-deny omits delete-file" (%test-str-contains? code-default "delete-file"))
  (assert-false "action-lang=none omits eval" (%test-str-contains? code-none "eval"))
  (assert-false "action-lang=none omits Python return" (%test-str-contains? code-none "return")))

;; 5b. Positive Test 1: Arithmetic evaluator with Scheme actions (emitted to build/test_emit_scm/)
(define scheme-calc-peg
  "grammar SchemeActionCalc
expr:
  | a=expr '+' b=term { (+ a b) }
  | a=expr '-' b=term { (- a b) }
  | term
term:
  | a=term '*' b=factor { (* a b) }
  | factor
factor:
  | '(' e=expr ')' { e }
  | digits=[0-9]+ { (string->number (apply string-append digits)) }
")

(let* ((out-path "build/test_emit_scm/scheme_action_calc.peg.scm")
       (code (emit-peg-string->scheme scheme-calc-peg '((prefix . "scalc-") (action-lang . scheme)))))
  (assert-false "scheme action calc has zero peg:seq" (%test-str-contains? code "peg:seq"))
  (assert-false "scheme action calc has zero peg:alt" (%test-str-contains? code "peg:alt"))
  (assert-false "scheme action calc has zero local set!" (%test-str-contains? code "(set! "))
  (%test-write-and-load! out-path code)
  (let ((calc-parse (%test-eval-sym 'scalc-parse)))
    (assert-equal "scalc 42" 42 (calc-parse "42"))
    (assert-equal "scalc 10+20*3" 70 (calc-parse "10+20*3"))
    (assert-equal "scalc (10+20)*3" 90 (calc-parse "(10+20)*3"))
    (assert-equal "scalc 100-30-5" 65 (calc-parse "100-30-5"))
    (display "[PASS] Scheme action arithmetic evaluator verified.\n")))

;; 5c. Positive Test 2: AST builder with allowed-action-ops allow-list & $val
(define scheme-ast-peg
  "grammar SchemeActionAst
expr:
  | a=term '+' b=expr { (list 'add a b) }
  | term
term:
  | a=num '*' b=term { (list 'mul a b) }
  | num
num:
  | [0-9]+ { (string->number (apply string-append $val)) }
")

(let* ((opts '((prefix . "sast-")
               (action-lang . scheme)
               (allowed-action-ops . (list string->number apply string-append))))
       (code (emit-peg-string->scheme scheme-ast-peg opts)))
  (%test-write-and-load! "build/test_emit_scm/_scheme_action_ast.scm" code)
  (let ((ast-parse (%test-eval-sym 'sast-parse)))
    (assert-equal "sast 1+2*3" '(add 1 (mul 2 3)) (ast-parse "1+2*3"))))

;; Reject operator missing from allowed-action-ops
(assert-true "allowed-action-ops rejects unlisted +"
             (%test-raises?
              (lambda ()
                (emit-peg-string->scheme
                 "grammar DenyOp\nr: a=[0-9]+ '+' b=[0-9]+ { (+ 1 2) }\n"
                 '((action-lang . scheme) (allowed-action-ops . (list)))))))

;; 5d. CWE-94 Negative Tests: dangerous symbols, malformed S-exprs, and Proteus subset violations
(define (assert-action-rejected label action-code)
  (let ((peg (string-append "grammar BadAct\nr: a='x' b='y' { " action-code " }\n")))
    (assert-true (string-append "CWE-94 rejects " label)
                 (%test-raises?
                  (lambda ()
                    (emit-peg-string->scheme peg '((action-lang . scheme))))))))

(assert-action-rejected "eval" "(eval '(+ 1 2))")
(assert-action-rejected "load" "(load \"evil.scm\")")
(assert-action-rejected "set!" "(set! a 1)")
(assert-action-rejected "define" "(define evil 1)")
(assert-action-rejected "import" "(import (scheme base))")
(assert-action-rejected "open-output-file" "(open-output-file \"/tmp/pwn\")")
(assert-action-rejected "delete-file" "(delete-file \"/tmp/x\")")
(assert-action-rejected "%syscall" "(%syscall 1 2 3)")
(assert-action-rejected "system" "(system \"id\")")
(assert-action-rejected "indirect eval ref" "(let ((f eval)) (f 'x))")
(assert-action-rejected "unclosed paren" "(+ 1 2")
(assert-action-rejected "stray close paren" ") (+ 1 2)")
(assert-action-rejected "empty action" "")
(assert-action-rejected "whitespace-only action" "   ")
(assert-action-rejected "trailing extra sexpr" "(list a b) (list 1 2)")
(assert-action-rejected "improper dotted list" "(+ a . b)")
(assert-action-rejected "ternary +" "(+ 1 2 3)")
(assert-action-rejected "ternary *" "(* 1 2 3)")
(assert-action-rejected "first-class car" "(map car a)")
(assert-action-rejected "first-class cdr" "(map cdr a)")
(assert-true "rejects unsupported action-lang=python"
             (%test-raises?
              (lambda ()
                (emit-peg-string->scheme "grammar BadLang\nr: 'x'\n" '((action-lang . python))))))

;;; -----------------------------------------------------------------------
;;; Group 6: Direct-Style Error Diagnostics & Lookahead Suppression (Issue #1253)
;;; -----------------------------------------------------------------------

(display "--- Group 6: Direct-Style Error Diagnostics & Lookahead Suppression (Issue #1253) ---\n")

;; 6a. Lookahead !e / &e failure must NOT pollute expected tokens
(define diag-lookahead-peg
  "grammar DiagLookahead
stmt: !('for' ' ') ('if' | 'while')
")

(let ((code (emit-peg-string->scheme diag-lookahead-peg '((prefix . "dlk-")))))
  (%test-write-and-load! "build/test_emit_scm/_diag_lookahead.scm" code)
  (let* ((res-fn (%test-eval-sym 'dlk-parse-result))
         (ok-res (res-fn "if"))
         (err-res (res-fn "123"))
         (trail-res (res-fn "if junk")))
    (assert-equal "dlk-parse-result ok on 'if'" 'ok (car ok-res))
    (assert-equal "dlk-parse-result err on '123'" 'err (car err-res))
    (assert-equal "dlk trailing err tag" 'err (car trail-res))
    (assert-equal "dlk trailing err col" 3 (list-ref trail-res 2))
    (assert-equal "dlk trailing err expected end of input" '("end of input") (list-ref trail-res 4))
    (let ((exp (list-ref err-res 4)))
      (assert-false "!('for' ' ') does not pollute expected with 'for'"
                    (and (member "'for'" exp) #t))
      (assert-true "expected contains 'if'" (and (member "'if'" exp) #t))
      (assert-true "expected contains 'while'" (and (member "'while'" exp) #t)))))

;; 6b. Multi-line line:col, rule-stack, trailing input, EOF, and format-error
(define diag-expr-peg
  "grammar DiagExpr
prog: ws expr ws
expr: term ('+' ws term)*
term: factor ('*' ws factor)*
factor: '(' ws expr ')' ws | [0-9]+ ws
ws: [ \\t\\r\\n]*
")

(let ((code (emit-peg-string->scheme diag-expr-peg '((prefix . "dexpr-")))))
  (%test-write-and-load! "build/test_emit_scm/_diag_expr.scm" code)
  (let* ((res-fn (%test-eval-sym 'dexpr-parse-result))
         (parse-fn (%test-eval-sym 'dexpr-parse))
         (part-fn (%test-eval-sym 'dexpr-parse-partial))
         (ok-res (res-fn "1 + 2 * 3"))
         (err-ml (res-fn "1 +\n  (2 * @)"))
         (err-eof (res-fn "1 + "))
         (err-trail (res-fn "1 + 2 junk")))
    (assert-equal "dexpr-parse-result ok tag" 'ok (car ok-res))
    (assert-equal "dexpr-parse-result ok end-pos" 9 (caddr ok-res))
    ;; Multi-line error at line 2 col 8 (the '@')
    (assert-equal "multi-line err line" 2 (list-ref err-ml 1))
    (assert-equal "multi-line err col" 8 (list-ref err-ml 2))
    (assert-true "multi-line err has active rule stack" (pair? (list-ref err-ml 5)))
    (assert-true "multi-line err snippet contains caret" (%test-str-contains? (list-ref err-ml 6) "^"))
    (let ((fmt (peg-ds:format-error err-ml)))
      (assert-true "format-error starts with 2:8:" (%test-str-contains? fmt "2:8: expected "))
      (assert-true "format-error includes (in rule" (%test-str-contains? fmt "(in rule ")))
    ;; EOF error
    (assert-equal "EOF err tag" 'err (car err-eof))
    (assert-equal "EOF err col" 5 (list-ref err-eof 2))
    ;; Trailing unconsumed input reports valid continuation tokens at furthest pos
    (assert-equal "trailing err tag" 'err (car err-trail))
    (assert-equal "trailing err col" 7 (list-ref err-trail 2))
    (assert-true "trailing err reports '+' continuation" (and (member "'+'" (list-ref err-trail 4)) #t))
    (assert-true "trailing err reports '*' continuation" (and (member "'*'" (list-ref err-trail 4)) #t))
    ;; Long line (CWE-400) & control char (CWE-117)
    (let* ((esc (string (integer->char 27)))
           (long-bad (string-append (make-string 250 #\space) "1 + " esc "bad"))
           (err-long (res-fn long-bad))
           (fmt-long (peg-ds:format-error err-long)))
      (assert-equal "long-line err tag" 'err (car err-long))
      (assert-false "long-line formatted error strips ESC" (%test-str-contains? fmt-long esc)))
    ;; Backward compatibility: parse raises PEGSyntaxError, parse-partial returns #f
    (assert-true "dexpr-parse still raises on invalid input" (%test-raises? (lambda () (parse-fn "@"))))
    (assert-false "dexpr-parse-partial still returns #f on invalid input" (part-fn "@"))))

;; 6c. peg-meta-parse-result produces structured error diagnostics on invalid .peg
(let* ((ok-meta (peg-meta-parse-result (read-all-file-text "src/peg/grammars/calc.peg")))
       (bad-meta (peg-meta-parse-result "grammar Bad\nr: @\n")))
  (assert-equal "peg-meta-parse-result ok on calc.peg" 'ok (car ok-meta))
  (assert-equal "peg-meta-parse-result err on invalid .peg" 'err (car bad-meta))
  (assert-true "peg-meta-parse-result formatted error mentions line:col"
               (%test-str-contains? (peg-ds:format-error bad-meta) "2:")))

(display "\n[PASS] All Direct-Style Static Scheme PEG Generator tests passed successfully.\n\n")
