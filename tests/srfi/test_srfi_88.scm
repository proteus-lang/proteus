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
(srfi88-check "vector? keyword" (vector? foo:) #f)
(srfi88-check "symbol? keyword" (symbol? foo:) #f)
(srfi88-check "string? keyword" (string? foo:) #f)
(srfi88-check "pair? keyword" (pair? foo:) #f)
(srfi88-check "boolean? keyword" (boolean? foo:) #f)
(srfi88-check "number? keyword" (number? foo:) #f)
(srfi88-check "char? keyword" (char? foo:) #f)
(srfi88-check "null? keyword" (null? foo:) #f)
(srfi88-check "bytevector? keyword" (bytevector? foo:) #f)
(srfi88-check "procedure? keyword" (procedure? foo:) #f)
(srfi88-check "eof-object? keyword" (eof-object? foo:) #f)

;; 1b. Anti-spoofing & equivalence
(let ((fake (vector '%proteus-keyword-tag "foo")))
  (srfi88-check "spoof vector keyword?" (keyword? fake) #f)
  (srfi88-check "spoof vector vector?" (vector? fake) #t)
  (srfi88-check "spoof vector equal? keyword" (equal? foo: fake) #f))
(srfi88-check "eqv? same keyword" (eqv? foo: (string->keyword "foo")) #t)
(srfi88-check "equal? same keyword" (equal? foo: (string->keyword "foo")) #t)
(srfi88-check "eqv? distinct keywords" (eqv? foo: bar:) #f)
(srfi88-check "equal? distinct keywords" (equal? foo: bar:) #f)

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

;; 6. Immutability against string mutation (CWE-471)
(let* ((src (string-copy "mutkw"))
       (kw (string->keyword src)))
  (string-set! src 0 #\Z)
  (srfi88-check "input mutation does not corrupt keyword" (keyword->string kw) "mutkw")
  (srfi88-check "intern lookup after input mutation" (eq? kw (string->keyword "mutkw")) #t)
  (let ((out (keyword->string kw)))
    (string-set! out 0 #\X)
    (srfi88-check "returned string mutation does not corrupt keyword" (keyword->string kw) "mutkw")))

;; 7. Vector operations reject keywords without corrupting them
(srfi88-check "vector-fill! rejects keyword"
              (guard (e (else 'err)) (vector-fill! foo: 'evil 0 1))
              'err)
(srfi88-check "vector->list rejects keyword"
              (guard (e (else 'err)) (vector->list foo: 0 1))
              'err)
(srfi88-check "vector-copy rejects keyword"
              (guard (e (else 'err)) (vector-copy foo: 0 1))
              'err)
(srfi88-check "keyword intact after rejected vector ops" (keyword->string foo:) "foo")

;; 8. Quasiquote with keywords
(let ((qq `(foo: ,(+ 1 2) bar:)))
  (srfi88-check "qq first is keyword eq? foo:" (eq? (car qq) foo:) #t)
  (srfi88-check "qq second is 3" (cadr qq) 3)
  (srfi88-check "qq third is keyword eq? bar:" (eq? (caddr qq) bar:) #t))

;; 9. Intern table growth (> 64 distinct keywords triggers resize)
(let ((ok #t))
  (let loop ((i 0))
    (if (< i 80)
        (let* ((name (string-append "grow-kw-" (number->string i)))
               (k1 (string->keyword name))
               (k2 (string->keyword name)))
          (if (not (and (keyword? k1)
                        (not (vector? k1))
                        (eq? k1 k2)
                        (string=? (keyword->string k1) name)))
              (set! ok #f))
          (loop (+ i 1)))))
  (srfi88-check "intern table resize 80 keywords" ok #t))

(display "SRFI 88 tests: ")
(display *srfi88-pass*)
(display " passed, ")
(display *srfi88-fail*)
(display " failed")
(newline)
(if (= *srfi88-fail* 0)
    (exit 0)
    (exit 1))
