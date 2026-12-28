;;; =======================================================================
;;; Unit Test Suite for S-Expression Linter (tests/compiler/test_lint_sexpr.scm)
;;; Conforms to Issue #1109, Issue #628, and DSN-33 Architecture Specification.
;;; Ports all 23 unit tests from the deprecated Python suite plus CWE-22,
;;; CWE-674, unary/ternary '-', and UTF-8 column tracking coverage.
;;; Invoke via: -l scripts/lint_sexpr_core.scm tests/compiler/test_lint_sexpr.scm
;;; =======================================================================

(define *test-pass-count* 0)

(define (test-fail msg)
  (display "FAIL: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

(define (assert-true msg val)
  (if (not val)
      (test-fail msg)))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: " (current-error-port))
        (display msg (current-error-port))
        (display " expected=" (current-error-port))
        (write expected (current-error-port))
        (display " actual=" (current-error-port))
        (write actual (current-error-port))
        (newline (current-error-port))
        (exit 1))))

(define (str-contains? hay needle)
  (let* ((hb (string->utf8 hay))
         (nb (string->utf8 needle))
         (hn (bytevector-length hb))
         (nn (bytevector-length nb)))
    (cond
      ((= nn 0) #t)
      ((< hn nn) #f)
      (else
       (let ((limit (- hn nn)))
         (let loop ((i 0))
           (if (> i limit)
               #f
               (let match ((j 0))
                 (cond
                   ((>= j nn) #t)
                   ((= (bytevector-u8-ref hb (+ i j)) (bytevector-u8-ref nb j))
                    (match (+ j 1)))
                   (else (loop (+ i 1))))))))))))

(define (any-err-contains? errs substr)
  (let loop ((xs errs))
    (cond
      ((null? xs) #f)
      ((str-contains? (lint-error-message (car xs)) substr) #t)
      (else (loop (cdr xs))))))

(define (all-errs-contain? errs substr)
  (if (null? errs)
      #f
      (let loop ((xs errs))
        (cond
          ((null? xs) #t)
          ((not (str-contains? (lint-error-message (car xs)) substr)) #f)
          (else (loop (cdr xs)))))))

(define (run-test name thunk)
  (thunk)
  (set! *test-pass-count* (+ *test-pass-count* 1)))

;; 1-17: Core Paren, Comment, String, Char, Block Comment, Vector Tests
(define (test-balanced-simple)
  (let ((errs (lint-scheme-source "<test>" "(define (add a b) (+ a b))")))
    (assert-eq "balanced_simple" 0 (length errs))))

(define (test-unclosed-paren)
  (let ((errs (lint-scheme-source "<test>" "(define (broken a b)\n  (+ a b)\n")))
    (assert-eq "unclosed_paren count" 1 (length errs))
    (assert-eq "unclosed_paren line" 1 (lint-error-line (car errs)))
    (assert-eq "unclosed_paren col" 1 (lint-error-col (car errs)))
    (assert-true "unclosed_paren msg" (str-contains? (lint-error-message (car errs)) "unclosed '('"))))

(define (test-unclosed-inner-paren)
  (let ((errs (lint-scheme-source "<test>" "(define (broken a b)\n  (+ a b")))
    (assert-eq "unclosed_inner_paren count" 1 (length errs))
    (assert-eq "unclosed_inner_paren line" 2 (lint-error-line (car errs)))
    (assert-eq "unclosed_inner_paren col" 3 (lint-error-col (car errs)))
    (assert-true "unclosed_inner_paren msg" (str-contains? (lint-error-message (car errs)) "unclosed '('"))))

(define (test-extra-closing-paren)
  (let ((errs (lint-scheme-source "<test>" "(define (f x) x))\n")))
    (assert-eq "extra_closing_paren count" 1 (length errs))
    (assert-eq "extra_closing_paren line" 1 (lint-error-line (car errs)))
    (assert-eq "extra_closing_paren col" 17 (lint-error-col (car errs)))
    (assert-true "extra_closing_paren msg" (str-contains? (lint-error-message (car errs)) "unexpected closing ')'"))))

(define (test-parens-in-comments-ignored)
  (let ((errs (lint-scheme-source "<test>" "; (this is an unclosed paren in a comment\n(define x 10)\n; another comment )")))
    (assert-eq "parens_in_comments_ignored" 0 (length errs))))

(define (test-parens-in-strings-ignored)
  (let ((errs (lint-scheme-source "<test>" "(define s \"this ( has unclosed ) paren\")")))
    (assert-eq "parens_in_strings_ignored" 0 (length errs))))

(define (test-escaped-quotes-in-strings)
  (let ((errs (lint-scheme-source "<test>" "(define s \"quoted \\\"(paren)\\\" string\")")))
    (assert-eq "escaped_quotes_in_strings" 0 (length errs))))

(define (test-multiline-string)
  (let ((errs (lint-scheme-source "<test>" "(define s \"line 1 (\nline 2 )\nline 3\")")))
    (assert-eq "multiline_string" 0 (length errs))))

(define (test-unclosed-string)
  (let ((errs (lint-scheme-source "<test>" "(define s \"unclosed string\n(+ 1 2)")))
    (assert-eq "unclosed_string count" 1 (length errs))
    (assert-eq "unclosed_string line" 1 (lint-error-line (car errs)))
    (assert-true "unclosed_string msg" (str-contains? (lint-error-message (car errs)) "unclosed string literal"))))

(define (test-char-literal-open-paren)
  (let ((errs (lint-scheme-source "<test>" "(write-char #\\()\n")))
    (assert-eq "char_literal_open_paren" 0 (length errs))))

(define (test-char-literal-close-paren)
  (let ((errs (lint-scheme-source "<test>" "(write-char #\\))\n")))
    (assert-eq "char_literal_close_paren" 0 (length errs))))

(define (test-char-literal-other-specials)
  (let ((errs (lint-scheme-source "<test>" "(define (test-chars)\n  (list #\\space #\\newline #\\; #\\\" #\\x20))\n")))
    (assert-eq "char_literal_other_specials" 0 (length errs))))

(define (test-block-comment)
  (let ((errs (lint-scheme-source "<test>" "#| (unclosed in block |# (define x 42) #| another |#")))
    (assert-eq "block_comment" 0 (length errs))))

(define (test-nested-block-comment)
  (let ((errs (lint-scheme-source "<test>" "#| outer #| inner (unclosed |# outer |# (define x 42)")))
    (assert-eq "nested_block_comment" 0 (length errs))))

(define (test-unclosed-block-comment)
  (let ((errs (lint-scheme-source "<test>" "#| unclosed block comment\n(define x 42)")))
    (assert-eq "unclosed_block_comment count" 1 (length errs))
    (assert-eq "unclosed_block_comment line" 1 (lint-error-line (car errs)))
    (assert-true "unclosed_block_comment msg" (str-contains? (lint-error-message (car errs)) "unclosed block comment"))))

(define (test-vector-and-bytevector-literals)
  (let ((errs (lint-scheme-source "<test>" "(define v #(1 2 3))\n(define bv #u8(10 20 30))\n")))
    (assert-eq "vector_and_bytevector_literals" 0 (length errs))))

(define (test-vector-unclosed)
  (let ((errs (lint-scheme-source "<test>" "(define v #(1 2 3\n")))
    (assert-eq "vector_unclosed count" 1 (length errs))
    (assert-true "vector_unclosed msg" (str-contains? (lint-error-message (car errs)) "unclosed '('"))))

;; 18-23: Proteus Self-Hosting Compatibility Rules
(define (test-compat-rejects-multi-arg-plus-and-mul)
  (let* ((code "(define (f a b c) (+ a (* b c 2) 1))\n")
         (errs (lint-scheme-source "src/core/sample.scm" code))
         (errs-legacy (lint-scheme-source "compiler/sample.scm" code)))
    (assert-eq "compat +/* count" 2 (length errs))
    (assert-true "compat + msg" (any-err-contains? errs "'+' expects 2 arguments"))
    (assert-true "compat * msg" (any-err-contains? errs "'*' expects 2 arguments"))
    (assert-eq "compat legacy count" 2 (length errs-legacy))))

(define (test-compat-rejects-two-arg-make-string)
  (let ((errs (lint-scheme-source-opts "<test>" "(define (f n) (make-string n #\\a))\n" #t)))
    (assert-eq "make-string count" 1 (length errs))
    (assert-true "make-string msg" (str-contains? (lint-error-message (car errs)) "make-string"))))

(define (test-compat-rejects-dotted-variadic-define-and-lambda)
  (let ((errs (lint-scheme-source-opts "<test>"
                                       "(define (f a . rest) rest)\n(define g (lambda (x . ys) ys))\n"
                                       #t)))
    (assert-eq "dotted variadic count" 2 (length errs))
    (assert-true "dotted variadic msgs" (all-errs-contain? errs "dotted variadic"))))

(define (test-compat-rejects-large-case-lambda)
  (let ((errs (lint-scheme-source-opts "<test>"
                                       "(define f (case-lambda ((a b c d e f g) a) ((a b) a)))\n"
                                       #t)))
    (assert-eq "large case-lambda count" 1 (length errs))
    (assert-true "large case-lambda msg" (str-contains? (lint-error-message (car errs)) "> 6"))))

(define (test-compat-rejects-first-class-car-and-cdr)
  (let ((errs (lint-scheme-source-opts "<test>"
                                       "(define (f xs) (list (map car xs) (map cdr xs)))\n"
                                       #t)))
    (assert-eq "first-class car/cdr count" 2 (length errs))
    (assert-true "first-class car msg" (any-err-contains? errs "first-class primitive 'car'"))
    (assert-true "first-class cdr msg" (any-err-contains? errs "first-class primitive 'cdr'"))))

(define (test-compat-allows-valid-compiler-forms-and-skips-quoted-or-else-cond-expand)
  (let* ((code (string-append
                 "(define (ok a b)\n"
                 "  (let ((x (+ a b)) (s (make-string 4)))\n"
                 "    (map car* '((+ 1 2 3) (* 2 3 4)))))\n"
                 "(define g (cond-expand\n"
                 "            (proteus (lambda (a b c d e f g) a))\n"
                 "            (else (case-lambda ((a b c d e f g h) a)))))\n"
                 "(define cl (case-lambda ((a) a) ((a b c d e f) a)))\n"))
         (errs (lint-scheme-source "compiler/ok.scm" code)))
    (assert-eq "valid compiler forms count" 0 (length errs))))

;; 24-27: Extended Coverage (arity '-', CWE-22 path norm, CWE-674 depth cap, UTF-8 columns)
(define (test-compat-rejects-zero-and-three-arg-minus)
  (let ((errs (lint-scheme-source-opts "<test>" "(define a (-))\n(define b (- 1 2 3))\n(define c (- 1))\n(define d (- 1 2))\n" #t)))
    (assert-eq "minus arity count" 2 (length errs))
    (assert-true "minus msg" (all-errs-contain? errs "builtin '-' expects 1 or 2 arguments"))))

(define (test-cwe22-path-normalization-enforces-compat)
  (let ((bad (lint-scheme-source "tests/../src/core/bad.scm" "(define (f x) (+ 1 2 3))\n"))
        (non-comp (lint-scheme-source "src/core/../tests/ok.scm" "(define (f x) (+ 1 2 3))\n")))
    (assert-eq "cwe22 normalized compiler path catches compat" 1 (length bad))
    (assert-eq "cwe22 normalized tests path skips compat" 0 (length non-comp))
    (assert-eq "compiler_entry basename" #t (is-compiler-source-path? "src/driver/entries/compiler_entry.scm"))))

(define (test-cwe674-deep-nesting-no-crash)
  (let* ((depth 1100)
         (opens (utf8->string (make-bytevector depth 40)))
         (closes (utf8->string (make-bytevector depth 41)))
         (code (string-append opens "1" closes))
         (errs (lint-scheme-source-opts "<test>" code #t)))
    (assert-eq "deep nesting err count" 1 (length errs))
    (assert-true "deep nesting msg" (str-contains? (lint-error-message (car errs)) "maximum nesting depth"))))

(define (test-utf8-multibyte-column-tracking)
  (let ((errs (lint-scheme-source "<test>" "(display \"あいう\") )\n")))
    (assert-eq "utf8 col count" 1 (length errs))
    (assert-eq "utf8 col line" 1 (lint-error-line (car errs)))
    (assert-eq "utf8 col char index" 17 (lint-error-col (car errs)))))

(define (test-rejects-leading-dot-list)
  (let ((e1 (lint-scheme-source "lib/core/foo.scm" "(case-lambda (() 0) (( . args) args))\n"))
        (e2 (lint-scheme-source "lib/core/foo.scm" "( ; comment\n . x)\n"))
        (e3 (lint-scheme-source "lib/core/foo.scm" "( #| blk |# . y)\n"))
        (e4 (lint-scheme-source-opts "lib/core/foo.scm" "(#;skip . bar)\n" #t)))
    (assert-eq "leading dot case-lambda count" 1 (length e1))
    (assert-true "leading dot case-lambda msg" (str-contains? (lint-error-message (car e1)) "unexpected '.' at start of list"))
    (assert-eq "leading dot after line comment" 1 (length e2))
    (assert-eq "leading dot after block comment" 1 (length e3))
    (assert-eq "leading dot after datum comment" 1 (length e4))))

(define (test-allows-valid-dots-and-ellipses)
  (let* ((code (string-append
                 "(define-syntax m (syntax-rules () ((_ x ...) (list x ...))))\n"
                 "(define f (+ .5 1.5))\n"
                 "(define s '(a . b))\n"
                 "(define sym '.foo)\n"
                 "(define str \"( . ok)\")\n"
                 "(define ch #\\.)\n"
                 "; ( . comment)\n"
                 "(define cl (case-lambda (() 0) (args args)))\n"))
         (errs (lint-scheme-source "lib/core/ok.scm" code)))
    (assert-eq "valid dots and ellipses count" 0 (length errs))))

(define (main)
  (run-test "test_balanced_simple" test-balanced-simple)
  (run-test "test_unclosed_paren" test-unclosed-paren)
  (run-test "test_unclosed_inner_paren" test-unclosed-inner-paren)
  (run-test "test_extra_closing_paren" test-extra-closing-paren)
  (run-test "test_parens_in_comments_ignored" test-parens-in-comments-ignored)
  (run-test "test_parens_in_strings_ignored" test-parens-in-strings-ignored)
  (run-test "test_escaped_quotes_in_strings" test-escaped-quotes-in-strings)
  (run-test "test_multiline_string" test-multiline-string)
  (run-test "test_unclosed_string" test-unclosed-string)
  (run-test "test_char_literal_open_paren" test-char-literal-open-paren)
  (run-test "test_char_literal_close_paren" test-char-literal-close-paren)
  (run-test "test_char_literal_other_specials" test-char-literal-other-specials)
  (run-test "test_block_comment" test-block-comment)
  (run-test "test_nested_block_comment" test-nested-block-comment)
  (run-test "test_unclosed_block_comment" test-unclosed-block-comment)
  (run-test "test_vector_and_bytevector_literals" test-vector-and-bytevector-literals)
  (run-test "test_vector_unclosed" test-vector-unclosed)
  (run-test "test_compat_rejects_multi_arg_plus_and_mul" test-compat-rejects-multi-arg-plus-and-mul)
  (run-test "test_compat_rejects_two_arg_make_string" test-compat-rejects-two-arg-make-string)
  (run-test "test_compat_rejects_dotted_variadic_define_and_lambda" test-compat-rejects-dotted-variadic-define-and-lambda)
  (run-test "test_compat_rejects_large_case_lambda" test-compat-rejects-large-case-lambda)
  (run-test "test_compat_rejects_first_class_car_and_cdr" test-compat-rejects-first-class-car-and-cdr)
  (run-test "test_compat_allows_valid_compiler_forms_and_skips_quoted_or_else_cond_expand" test-compat-allows-valid-compiler-forms-and-skips-quoted-or-else-cond-expand)
  (run-test "test_compat_rejects_zero_and_three_arg_minus" test-compat-rejects-zero-and-three-arg-minus)
  (run-test "test_cwe22_path_normalization_enforces_compat" test-cwe22-path-normalization-enforces-compat)
  (run-test "test_cwe674_deep_nesting_no_crash" test-cwe674-deep-nesting-no-crash)
  (run-test "test_utf8_multibyte_column_tracking" test-utf8-multibyte-column-tracking)
  (run-test "test_rejects_leading_dot_list" test-rejects-leading-dot-list)
  (run-test "test_allows_valid_dots_and_ellipses" test-allows-valid-dots-and-ellipses)
  (display "[PASS] Ran ")
  (display *test-pass-count*)
  (display " tests in lint_sexpr Scheme unit suite.\n"))

(main)
(exit 0)
