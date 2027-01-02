;;; =======================================================================
;;; Test Suite: Python 3.12 Tokenizer (Off-Side + PEP 701 + CWE Guards)
;;; Conforms to Issue #1461 / Phase Py0
;;; =======================================================================

(display "\n=== [Test Suite: Python 3.12 Tokenizer (Issue #1461)] ===\n\n")

(define (filter pred xs)
  (let loop ((rest xs) (acc '()))
    (cond
      ((null? rest) (reverse acc))
      ((pred (car rest)) (loop (cdr rest) (cons (car rest) acc)))
      (else (loop (cdr rest) acc)))))

(define (tok-kinds-and-vals text)
  (let ((res (py312-tokenize-file-text text "test.py")))
    (if (eq? (car res) 'ok)
        (map (lambda (t) (cons (peg-token-kind t) (peg-token-value t)))
             (vector->list (cadr res)))
        res)))

(define (tok-raw-kinds-and-vals text)
  (let ((res (py312-tokenize-raw text "test.py")))
    (if (eq? (car res) 'ok)
        (map (lambda (t) (cons (peg-token-kind t) (peg-token-value t)))
             (vector->list (cadr res)))
        res)))

;; Group 1: Indentation, dedent, blank lines & comments
(display "--- Group 1: Indentation & Off-Side Rule ---\n")
(let ((kvs (tok-kinds-and-vals "def f():\n    if x:\n        return 1\n\n    return 2\ny = 3\n")))
  (assert-true "nested indent/dedent succeeds" (list? kvs))
  (assert-equal "INDENT count == 2" 2 (length (filter (lambda (p) (eq? (car p) 'INDENT)) kvs)))
  (assert-equal "DEDENT count == 2" 2 (length (filter (lambda (p) (eq? (car p) 'DEDENT)) kvs)))
  (assert-equal "ends with ENDMARKER" 'ENDMARKER (car (car (reverse kvs)))))

;; Implicit line joining inside brackets suppresses INDENT/DEDENT/NEWLINE
(let ((kvs (tok-kinds-and-vals "a = [\n    1,\n    2,\n]\n")))
  (assert-equal "no INDENT inside []" 0 (length (filter (lambda (p) (eq? (car p) 'INDENT)) kvs)))
  (assert-equal "single NEWLINE after ]" 1 (length (filter (lambda (p) (eq? (car p) 'NEWLINE)) kvs))))

;; Explicit line continuation
(let ((kvs (tok-kinds-and-vals "x = 1 + \\\n    2\n")))
  (assert-true "explicit line continuation succeeds" (list? kvs))
  (assert-equal "single NEWLINE with continuation" 1 (length (filter (lambda (p) (eq? (car p) 'NEWLINE)) kvs))))

;; Group 2: Keywords & soft keywords
(display "--- Group 2: Keywords & Soft Keywords ---\n")
(assert-equal "35 hard keywords" 35 (length *py312-keywords*))
(assert-true "async is hard keyword" (py312-keyword? "async"))
(assert-true "await is hard keyword" (py312-keyword? "await"))
(assert-false "match is not hard keyword" (py312-keyword? "match"))
(assert-true "match is soft keyword" (py312-soft-keyword? "match"))
(assert-true "case is soft keyword" (py312-soft-keyword? "case"))
(assert-true "type is soft keyword" (py312-soft-keyword? "type"))
(assert-true "_ is soft keyword" (py312-soft-keyword? "_"))

;; Group 3: Numbers & Strings
(display "--- Group 3: Numbers & Strings ---\n")
(let ((kvs (tok-kinds-and-vals "0xff_00 0o755 0b1010_01 1_000 3.14e-2 .5 1. 2j\n")))
  (assert-equal "8 numeric tokens" 8 (length (filter (lambda (p) (eq? (car p) 'NUMBER)) kvs))))
(assert-equal "reject leading zero 07" 'SyntaxError (cadr (py312-tokenize "07\n")))
(assert-equal "reject double underscore 1__2" 'SyntaxError (cadr (py312-tokenize "1__2\n")))
(assert-equal "reject trailing underscore 0x1_" 'SyntaxError (cadr (py312-tokenize "0x1_\n")))

(let ((kvs (tok-kinds-and-vals "'a' \"b\" r\"\\n\" b'xy' \"\"\"hi\nthere\"\"\"\n")))
  (assert-equal "5 string/bytes tokens" 5 (length (filter (lambda (p) (eq? (car p) 'STRING)) kvs))))

;; Group 4: PEP 701 f-strings
(display "--- Group 4: PEP 701 f-strings ---\n")
(assert-equal "f\"\" emits start+end only"
              '((FSTRING_START . "f\"") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"\""))
(assert-equal "f\"{{x}}\" matches CPython 3.12 split"
              '((FSTRING_START . "f\"") (FSTRING_MIDDLE . "{") (FSTRING_MIDDLE . "x}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"{{x}}\""))
(assert-equal "f\"{'a'}\" allows same/inner quotes"
              '((FSTRING_START . "f\"") (OP . "{") (STRING . "'a'") (OP . "}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"{'a'}\""))
(assert-equal "f\"{x!r:10}\" handles conversion & format spec"
              '((FSTRING_START . "f\"") (OP . "{") (NAME . "x") (OP . "!") (NAME . "r") (OP . ":") (FSTRING_MIDDLE . "10") (OP . "}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"{x!r:10}\""))
(assert-equal "f\"{a:{w}d}\" handles nested expr in format spec"
              '((FSTRING_START . "f\"") (OP . "{") (NAME . "a") (OP . ":") (OP . "{") (NAME . "w") (OP . "}") (FSTRING_MIDDLE . "d") (OP . "}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"{a:{w}d}\""))
(assert-equal "nested f-string f\"hi {f'{y}'}!\""
              '((FSTRING_START . "f\"") (FSTRING_MIDDLE . "hi ") (OP . "{") (FSTRING_START . "f'") (OP . "{") (NAME . "y") (OP . "}") (FSTRING_END . "'") (OP . "}") (FSTRING_MIDDLE . "!") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-kinds-and-vals "f\"hi {f'{y}'}!\""))
(assert-equal "multiline comment inside f-string expr"
              '((FSTRING_START . "f\"") (OP . "{") (NL . "\n") (NAME . "x") (COMMENT . "# cmt") (NL . "\n") (OP . "}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
              (tok-raw-kinds-and-vals "f\"{\n  x # cmt\n}\""))
(let ((kvs (tok-kinds-and-vals "f\"{ {1: 2} }\"")))
  (assert-equal "spaced dict literal inside f-string expr"
                '((FSTRING_START . "f\"") (OP . "{") (OP . "{") (NUMBER . "1") (OP . ":") (NUMBER . "2") (OP . "}") (OP . "}") (FSTRING_END . "\"") (NEWLINE . "") (ENDMARKER . ""))
                kvs))

;; Group 5: Fail-Closed Security Errors (CWE-20 / CWE-400)
(display "--- Group 5: Fail-Closed Error Cases ---\n")
(assert-equal "reject unindent mismatch" 'IndentationError (cadr (py312-tokenize "if x:\n    a = 1\n  b = 2\n")))
(assert-equal "reject mixed tabs and spaces" 'TabError (cadr (py312-tokenize "if x:\n \ta = 1\n")))
(assert-equal "reject NUL byte (CWE-20)" 'SyntaxError (cadr (py312-tokenize (string #\a (integer->char 0) #\b))))
(assert-equal "reject mismatched bracket" 'SyntaxError (cadr (py312-tokenize "(1 + 2]\n")))
(assert-equal "reject unclosed bracket" 'SyntaxError (cadr (py312-tokenize "x = (1 + 2\n")))
(assert-equal "reject single } in f-string" 'SyntaxError (cadr (py312-tokenize "f\"bad}\"\n")))
(assert-equal "reject bad line continuation" 'SyntaxError (cadr (py312-tokenize "x = \\ 1\n")))
(assert-equal "reject unterminated string" 'SyntaxError (cadr (py312-tokenize "x = \"abc\n")))
(let ((bom-res (tok-kinds-and-vals (string-append (string (integer->char #xFEFF)) "x = 1\n"))))
  (assert-true "UTF-8 BOM stripped cleanly" (list? bom-res))
  (assert-equal "first token after BOM is NAME x" '(NAME . "x") (car bom-res)))

(display "\n[PASS] All Python 3.12 tokenizer tests passed.\n")
(assert-report)
