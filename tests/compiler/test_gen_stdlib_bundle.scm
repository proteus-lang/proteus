;;; =======================================================================
;;; Unit Tests for Pure-Scheme Stdlib Bundle Generator (#1412)
;;; Run via: -l scripts/gen_stdlib_bundle_core.scm
;;;          tests/compiler/test_gen_stdlib_bundle.scm
;;; =======================================================================

(define *gsb-test-pass* (cons 0 '()))
(define *gsb-test-fail* (cons 0 '()))

(define (gsb-assert label cond-val)
  (if cond-val
      (set-car! *gsb-test-pass* (+ (car *gsb-test-pass*) 1))
      (begin
        (set-car! *gsb-test-fail* (+ (car *gsb-test-fail*) 1))
        (display "FAIL: ")
        (display label)
        (newline))))

(define (gsb-assert-eq label expected actual)
  (if (equal? expected actual)
      (set-car! *gsb-test-pass* (+ (car *gsb-test-pass*) 1))
      (begin
        (set-car! *gsb-test-fail* (+ (car *gsb-test-fail*) 1))
        (display "FAIL: ")
        (display label)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

(define (gsb-assert-raises label thunk)
  (let ((caught
         (guard (ex (else #t))
           (thunk)
           #f)))
    (gsb-assert label caught)))

(define (gsb-run-tests)
  ;; 1. CWE-22 path safety
  (gsb-assert "cwe22-empty" (not (gsb-safe-path? "")))
  (gsb-assert "cwe22-dotdot-rel" (not (gsb-safe-path? "../secret.scm")))
  (gsb-assert "cwe22-dotdot-mid" (not (gsb-safe-path? "a/../b.scm")))
  (gsb-assert "cwe22-dotdot-end" (not (gsb-safe-path? "a/..")))
  (gsb-assert "cwe22-backslash" (not (gsb-safe-path? "a\\b.scm")))
  (gsb-assert "cwe22-nul" (not (gsb-safe-path? (string-append "a" (string (integer->char 0)) "b"))))
  (gsb-assert "cwe22-normal" (gsb-safe-path? "build/stdlib_bundle.scm"))
  (gsb-assert "cwe22-dots-in-name" (gsb-safe-path? "lib/core/foo..bar.scm"))

  ;; 2. CWE-94 symbol validation
  (gsb-assert "cwe94-empty" (not (gsb-safe-symbol? "")))
  (gsb-assert "cwe94-space" (not (gsb-safe-symbol? "foo bar")))
  (gsb-assert "cwe94-paren" (not (gsb-safe-symbol? "foo)(exit")))
  (gsb-assert "cwe94-quote" (not (gsb-safe-symbol? "foo\"bar")))
  (gsb-assert "cwe94-semi" (not (gsb-safe-symbol? "foo;bar")))
  (gsb-assert "cwe94-hash" (not (gsb-safe-symbol? "foo#bar")))
  (gsb-assert "cwe94-normal" (gsb-safe-symbol? "*proteus-stdlib-wasm-obj-b64*"))

  ;; 3. Top-form parser (nested #|...|#, escaped |...|, #\\char, unbalanced fail-closed)
  (let ((forms (gsb-parse-top-forms
                "; line\n#| outer #| inner |# outer |#\n(define a \"x)y\")\n(define |b)c| #\\))\n"
                "mem.scm")))
    (gsb-assert-eq "parse-count" 2 (length forms))
    (gsb-assert-eq "parse-f1" "(define a \"x)y\")" (car forms))
    (gsb-assert-eq "parse-f2" "(define |b)c| #\\))" (cadr forms)))
  (gsb-assert-raises "parse-unbalanced"
    (lambda () (gsb-parse-top-forms "(define (f x) (+ x 1)" "bad.scm")))

  ;; 4. Comment & indent stripping
  (gsb-assert-eq "strip-comments-indent"
    "(define (f x)\n(+ x 1)\n)"
    (gsb-strip-comments-and-indent
     "(define (f x) ; comment\n   #| block |#\n   (+ x 1)   \n\n)"))

  ;; 5. Dependency extractor (quote, quasiquote, case, keywords, numbers, #u8/#()
  (let ((deps (gsb-extract-deps
               "(define (f x) (case x ((foo bar) (g 'baz 42 3.14 1/2 `#(a ,(h x)) #u8(1 2))) (else (k x))))"
               "f")))
    (gsb-assert-eq "deps-exact" '("x" "g" "h" "k") deps))

  ;; 6. String escaping & chunked vector literal
  (gsb-assert-eq "string-esc"
    "\"a\\\\b\\\"c\\nd\\te\\rf\\x1;\""
    (gsb-scheme-string-literal (string #\a #\\ #\b #\" #\c #\newline #\d #\tab #\e #\return #\f (integer->char 1))))
  (gsb-assert-eq "chunked-empty" "(vector)" (gsb-chunked-vector-literal ""))
  (gsb-assert-eq "chunked-single" "(vector\n  \"abc\")" (gsb-chunked-vector-literal "abc"))

  ;; 7. RFC 4648 Base64 encoding (0, 1, 2, 3 bytes & "Man"/"Ma"/"M")
  (gsb-assert-eq "b64-empty" "" (utf8->string (gsb-base64-encode-bv (string->utf8 ""))))
  (gsb-assert-eq "b64-M" "TQ==" (utf8->string (gsb-base64-encode-bv (string->utf8 "M"))))
  (gsb-assert-eq "b64-Ma" "TWE=" (utf8->string (gsb-base64-encode-bv (string->utf8 "Ma"))))
  (gsb-assert-eq "b64-Man" "TWFu" (utf8->string (gsb-base64-encode-bv (string->utf8 "Man"))))
  (gsb-assert-eq "b64-foobar" "Zm9vYmFy" (utf8->string (gsb-base64-encode-bv (string->utf8 "foobar"))))

  ;; 8. End-to-end file collection (cond-expand else + dep pruning + macros)
  (let* ((tmp "build/tmp_gsb_test_1412/sample.scm")
         (p (open-output-file tmp)))
    (display "(cond-expand (gauche (define ignored 0)) (else (define (helper x) (+ x 1))))\n" p)
    (display "(define (main-fn x) (helper (unknown-ext x)))\n" p)
    (display "(define-syntax my-mac (syntax-rules () ((_ x) x)))\n" p)
    (close-output-port p)
    (let* ((res (gsb-collect-entries (list tmp)))
           (blob (utf8->string (car res)))
           (idx (utf8->string (cadr res)))
           (cnt (caddr res))
           (mres (gsb-collect-macro-forms (list tmp)))
           (mac-str (utf8->string (car mres)))
           (mcnt (cadr mres)))
      (gsb-assert-eq "collect-count" 3 cnt)
      (gsb-assert "collect-blob-has-helper" (> (string-length blob) 0))
      (gsb-assert-eq "collect-index"
        "helper\t0\t27\t\nmain-fn\t28\t73\thelper\nmy-mac\t74\t124\t\n"
        idx)
      (gsb-assert-eq "macro-count" 1 mcnt)
      (gsb-assert-eq "macro-src"
        "(define-syntax my-mac (syntax-rules () ((_ x) x)))\n"
        mac-str)))

  (display "[TEST] test_gen_stdlib_bundle: ")
  (display (car *gsb-test-pass*))
  (display " passed, ")
  (display (car *gsb-test-fail*))
  (display " failed\n")
  (if (> (car *gsb-test-fail*) 0)
      (exit 1)
      (exit 0)))

(gsb-run-tests)
