;;; =======================================================================
;;; Test Suite: Pure Scheme Packrat PEG Runtime Engine
;;; Conforms to DSN-25 & DSN-33-04 §3.1, Issue #894
;;; =======================================================================

(display "\n=== [Test Suite: Pure Scheme Packrat PEG Runtime (Issue #894)] ===\n\n")

;;; -----------------------------------------------------------------------
;;; Group 1: Basic Combinators (Literal, CharClass, AnyChar)
;;; -----------------------------------------------------------------------

(display "--- Group 1: Basic Combinators ---\n")

;; Literal
(let ((p (peg:lit "hello")))
  (let ((res (peg-parse-partial p "hello world")))
    (assert-true "lit 'hello' matches prefix" (pair? res))
    (assert-equal "matched value is 'hello'" "hello" (car res))
    (assert-equal "next pos is 5" 5 (cdr res)))
  (let ((fail-res (peg-parse-partial p "goodbye")))
    (assert-false "lit 'hello' fails on 'goodbye'" fail-res)))

;; CharClass
(let ((p-digits (peg:char-class "0-9"))
      (p-nondigit (peg:char-class "0-9" #t)))
  (let ((res (peg-parse-partial p-digits "7abc")))
    (assert-true "digit class matches '7'" (pair? res))
    (assert-equal "digit val is '7'" "7" (car res))
    (assert-equal "next pos is 1" 1 (cdr res)))
  (let ((res2 (peg-parse-partial p-nondigit "abc")))
    (assert-true "inverted class matches 'a'" (pair? res2))
    (assert-equal "val is 'a'" "a" (car res2))))

;; AnyChar
(let ((p (peg:any-char)))
  (let ((res (peg-parse-partial p "xyz")))
    (assert-true "any-char matches 'x'" (pair? res))
    (assert-equal "val is 'x'" "x" (car res))
    (assert-equal "next pos is 1" 1 (cdr res))))

;;; -----------------------------------------------------------------------
;;; Group 2: Sequence, Choice & Repetition
;;; -----------------------------------------------------------------------

(display "--- Group 2: Sequence, Choice, Repetition ---\n")

;; Sequence
(let ((p (peg:seq (peg:lit "foo") (peg:lit ":") (peg:lit "bar"))))
  (let ((res (peg-parse-partial p "foo:bar extra")))
    (assert-true "seq matches foo:bar" (pair? res))
    (assert-equal "matched values list" '("foo" ":" "bar") (car res))
    (assert-equal "next pos is 7" 7 (cdr res))))

;; Choice
(let ((p (peg:alt (peg:lit "apple") (peg:lit "banana") (peg:lit "cherry"))))
  (let ((r1 (peg-parse-partial p "banana"))
        (r2 (peg-parse-partial p "cherry"))
        (r3 (peg-parse-partial p "date")))
    (assert-equal "choice 1 matches banana" "banana" (car r1))
    (assert-equal "choice 2 matches cherry" "cherry" (car r2))
    (assert-false "choice fails on date" r3)))

;; Star and Plus
(let ((p-star (peg:star (peg:char-class "0-9")))
      (p-plus (peg:plus (peg:char-class "0-9"))))
  (let ((r1 (peg-parse-partial p-star "1234a"))
        (r2 (peg-parse-partial p-star "abc"))
        (r3 (peg-parse-partial p-plus "1234a"))
        (r4 (peg-parse-partial p-plus "abc")))
    (assert-equal "star matches '1234'" '("1" "2" "3" "4") (car r1))
    (assert-equal "star on empty returns empty list" '() (car r2))
    (assert-equal "star on empty pos is 0" 0 (cdr r2))
    (assert-equal "plus matches '1234'" '("1" "2" "3" "4") (car r3))
    (assert-false "plus on empty fails" r4)))

;; Optional
(let ((p (peg:seq (peg:lit "col") (peg:opt (peg:lit "or")))))
  (let ((r1 (peg-parse-partial p "color"))
        (r2 (peg-parse-partial p "col")))
    (assert-equal "matches color" '("col" "or") (car r1))
    (assert-equal "matches col with #f opt" '("col" #f) (car r2))))

;;; -----------------------------------------------------------------------
;;; Group 3: Lookahead Predicates (&, !) & Separator Lists (Gather)
;;; -----------------------------------------------------------------------

(display "--- Group 3: Lookahead & Gather ---\n")

;; And / Not lookahead
(let ((p-and (peg:seq (peg:and (peg:lit "def")) (peg:lit "def")))
      (p-not (peg:seq (peg:not (peg:lit "keyword")) (peg:plus (peg:char-class "a-z")))))
  (let ((r1 (peg-parse-partial p-and "default")))
    (assert-true "and lookahead succeeds" (pair? r1))
    (assert-equal "pos is 3" 3 (cdr r1)))
  (let ((r2 (peg-parse-partial p-not "keyword123"))
        (r3 (peg-parse-partial p-not "variable123")))
    (assert-false "not lookahead rejects 'keyword'" r2)
    (assert-true "not lookahead accepts 'variable'" (pair? r3))))

;; Gather (sep.elem+)
(let ((p (peg:gather (peg:lit ",") (peg:plus (peg:char-class "a-z")) #t)))
  (let ((res (peg-parse-partial p "foo,bar,baz rest")))
    (assert-true "gather succeeds" (pair? res))
    (assert-equal "elements count is 3" 3 (length (car res)))
    (assert-equal "elem 1 is foo" '("f" "o" "o") (car (car res)))
    (assert-equal "next pos is 11" 11 (cdr res))))

;;; -----------------------------------------------------------------------
;;; Group 4: Warth Left-Recursion (Direct & Indirect)
;;; Grammar: expr -> expr '+' num | num
;;; -----------------------------------------------------------------------

(display "--- Group 4: Warth Left-Recursion ---\n")

(define num-parser
  (peg:map (lambda (digits)
             (string->number (apply string-append digits)))
           (peg:plus (peg:char-class "0-9"))))

(define expr-parser
  (peg:rule
   'expr
   (peg:alt
    ;; Left-recursive branch: expr '+' num
    (peg:map (lambda (res)
               (let ((e (car res))
                     (n (caddr res)))
                 (+ e n)))
             (peg:seq (lambda (ctx pos sk fk) (expr-parser ctx pos sk fk))
                      (peg:lit "+")
                      num-parser))
    ;; Base branch: num
    num-parser)))

(let ((r1 (peg-parse expr-parser "42"))
      (r2 (peg-parse expr-parser "10+20"))
      (r3 (peg-parse expr-parser "1+2+3+4+5")))
  (assert-equal "base case 42 parses" 42 r1)
  (assert-equal "10+20 evaluates to 30 via left-recursion" 30 r2)
  (assert-equal "1+2+3+4+5 evaluates to 15" 15 r3))

;;; -----------------------------------------------------------------------
;;; Group 5: Direct-Style Error Diagnostics & Security Bounds (Issue #1253)
;;; -----------------------------------------------------------------------

(display "--- Group 5: Direct-Style Error Diagnostics & Security Bounds (Issue #1253) ---\n")

;; 5a. suppress-err? blocks parse-ctx-update-max-pos!
(let ((ctx (make-parse-context "abc")))
  (parse-ctx-update-max-pos! ctx 1 "real-tok")
  (parse-ctx-suppress-err?-set! ctx #t)
  (parse-ctx-update-max-pos! ctx 2 "lookahead-tok")
  (parse-ctx-suppress-err?-set! ctx #f)
  (assert-equal "suppress-err? preserves max-pos" 1 (parse-ctx-max-pos ctx))
  (assert-equal "suppress-err? preserves expected list" '("real-tok") (parse-ctx-expected ctx)))

;; 5b. CWE-400: *peg-max-expected* (16) cap on expected tokens
(let ((ctx (make-parse-context "x")))
  (let loop ((i 0))
    (if (< i 25)
        (begin
          (parse-ctx-update-max-pos! ctx 0 (string-append "tok-" (number->string i)))
          (loop (+ i 1)))))
  (assert-equal "expected list capped at *peg-max-expected* (16)"
                *peg-max-expected*
                (length (parse-ctx-expected ctx))))

;; 5c. Meta-scanners record expected labels on failure
(let ((check-meta-label
       (lambda (label fn input expected-lbl)
         (let* ((ctx (make-parse-context input))
                (res (fn ctx 0)))
           (assert-false (string-append label " fails on bad input") res)
           (assert-equal (string-append label " records expected label")
                         (list expected-lbl)
                         (parse-ctx-expected ctx))))))
  (check-meta-label "meta-ident" peg-ds:meta-ident "123" "identifier")
  (check-meta-label "meta-string-lit" peg-ds:meta-string-lit "123" "string literal")
  (check-meta-label "meta-regex-lit" peg-ds:meta-regex-lit "123" "regex literal")
  (check-meta-label "meta-char-class" peg-ds:meta-char-class "123" "char class")
  (check-meta-label "meta-action-block" peg-ds:meta-action-block "123" "action block"))

;; 5d. CWE-400: excerpt truncated to <= 160 chars with valid caret offset
(let* ((long-line (make-string 300 #\a))
       (ex (%peg-ds-extract-line-excerpt long-line 150))
       (s (car ex))
       (caret (cdr ex)))
  (assert-true "excerpt length <= 160 on 300-char line" (<= (string-length s) 160))
  (assert-true "caret offset within excerpt bounds" (and (>= caret 0) (<= caret (string-length s)))))

;; 5e. CWE-117: control chars sanitized in %peg-ds-sanitize-string and peg-ds:format-error
(let* ((esc (string (integer->char 27)))
       (bel (string (integer->char 7)))
       (nul (string (integer->char 0)))
       (dirty (string-append "a" esc "[31m" bel nul "b"))
       (clean (%peg-ds-sanitize-string dirty)))
  (assert-equal "control chars replaced with ?" "a?[31m??b" clean)
  (let* ((err-obj (list 'err 1 2 1 (list (string-append "tok" esc)) '(root) (string-append "  " clean "\n   ^")))
         (formatted (peg-ds:format-error err-obj)))
    (assert-equal "formatted error strips ESC control char"
                  (string-append "1:2: expected tok? (in rule root)\n  a?[31m??b\n   ^")
                  formatted)))

(display "\n[PASS] All PEG Runtime tests passed successfully.\n\n")
