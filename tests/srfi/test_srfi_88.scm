;;; =======================================================================
;;; SRFI 88 (Keyword objects) Test Suite
;;; Path: tests/srfi/test_srfi_88.scm
;;; =======================================================================

(import (scheme base) (scheme read) (scheme write) (scheme process-context)
        (srfi 88))

(define *srfi88-pass* 0)
(define *srfi88-fail* 0)

(define (srfi88-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi88-pass* (+ *srfi88-pass* 1))
      (begin
        (set! *srfi88-fail* (+ *srfi88-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Predicates & disjointness
(srfi88-check "keyword? literal" (keyword? foo:) #t)
(srfi88-check "keyword? symbol" (keyword? 'foo) #f)
(srfi88-check "keyword? string" (keyword? "foo") #f)
(srfi88-check "symbol? keyword" (symbol? foo:) #f)
(srfi88-check "string? keyword" (string? foo:) #f)

;; 2. Conversion & interning
(srfi88-check "keyword->string" (keyword->string foo:) "foo")
(srfi88-check "string->keyword eq?" (eq? (string->keyword "foo") (string->keyword "foo")) #t)
(srfi88-check "literal eq? string->keyword" (eq? foo: (string->keyword "foo")) #t)
(srfi88-check "distinct keywords" (eq? foo: bar:) #f)
(srfi88-check "empty keyword" (keyword->string (string->keyword "")) "")

;; 3. Self-evaluation & quoted forms
(srfi88-check "self-eval eq?" (eq? foo: 'foo:) #t)
(srfi88-check "quoted list keyword" (keyword? (cadr '(a foo: 1 bar: 2))) #t)
(srfi88-check "quoted list name" (keyword->string (cadr '(a foo: 1 bar: 2))) "foo")
(srfi88-check "quoted vector keyword" (keyword? (vector-ref '#(foo: 1) 0)) #t)

;; 4. read / write / display round-trip
(let ((p (open-output-string)))
  (write foo: p)
  (srfi88-check "write keyword" (get-output-string p) "foo:"))

(let ((p (open-output-string)))
  (display foo: p)
  (srfi88-check "display keyword" (get-output-string p) "foo"))

(let ((k (read (open-input-string "hello-world:"))))
  (srfi88-check "read keyword?" (keyword? k) #t)
  (srfi88-check "read keyword->string" (keyword->string k) "hello-world")
  (srfi88-check "read eq? literal" (eq? k hello-world:) #t))

;; 5. Bare colon and pipe-escaped symbols remain symbols
(srfi88-check "bare colon symbol?" (symbol? ':) #t)
(srfi88-check "bare colon keyword?" (keyword? ':) #f)
(srfi88-check "escaped |foo:| symbol?" (symbol? '|foo:|) #t)
(srfi88-check "escaped |foo:| keyword?" (keyword? '|foo:|) #f)

(display "SRFI 88 tests: ")
(display *srfi88-pass*)
(display " passed, ")
(display *srfi88-fail*)
(display " failed")
(newline)
(if (= *srfi88-fail* 0)
    (exit 0)
    (exit 1))
