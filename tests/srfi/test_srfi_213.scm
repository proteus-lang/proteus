;;; =======================================================================
;;; SRFI 213 (Identifier Properties) Test Suite
;;; Path: tests/srfi/test_srfi_213.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 213))

(define *srfi213-pass* 0)
(define *srfi213-fail* 0)

(define (srfi213-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi213-pass* (+ *srfi213-pass* 1))
      (begin
        (set! *srfi213-fail* (+ *srfi213-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Top-level define-property for single & multiple keys
(define foo 10)
(define-property foo type 'integer)
(define-property foo doc "sample value")

(srfi213-check "single key get" (identifier-property 'foo 'type) 'integer)
(srfi213-check "second key get" (identifier-property 'foo 'doc) "sample value")

;; 2. identifier-property? existence checks
(srfi213-check "exists true" (identifier-property? 'foo 'type) #t)
(srfi213-check "exists false key" (identifier-property? 'foo 'missing) #f)
(srfi213-check "exists false id" (identifier-property? 'unknown 'type) #f)

;; 3. Missing key default values
(srfi213-check "missing default #f" (identifier-property 'foo 'missing) #f)
(srfi213-check "missing custom default" (identifier-property 'foo 'missing 'none) 'none)
(srfi213-check "unknown id custom default" (identifier-property 'unknown 'k 99) 99)

;; 4. Overwriting an existing property key
(define-property ov-id kind 'initial)
(srfi213-check "overwrite key"
               (let ((before (identifier-property 'ov-id 'kind)))
                 (define-property ov-id kind 'updated)
                 (list before (identifier-property 'ov-id 'kind)))
               '(initial updated))

;; 5. Independence across distinct identifiers
(define bar 20)
(define-property bar type 'string)
(srfi213-check "distinct id bar" (identifier-property 'bar 'type) 'string)
(srfi213-check "distinct id foo unchanged" (identifier-property 'foo 'type) 'integer)

;; 6. identifier-properties returns all (key . val) pairs (and '() for unknown)
(srfi213-check "identifier-properties unknown" (identifier-properties 'no-such-id) '())
(srfi213-check "identifier-properties bar" (identifier-properties 'bar) '((type . string)))
(srfi213-check "identifier-properties foo count" (length (identifier-properties 'foo)) 2)

;; 7. Multiple consecutive define-property forms in internal definition context
(srfi213-check "internal let define-property"
               (let ()
                 (define-property local-x role 'counter)
                 (define-property local-x init 0)
                 (list (identifier-property 'local-x 'role)
                       (identifier-property 'local-x 'init)))
               '(counter 0))

(srfi213-check "internal lambda define-property"
               ((lambda (v)
                  (define-property lam-x kind 'param)
                  (define-property lam-x scale v)
                  (list (identifier-property 'lam-x 'kind)
                        (identifier-property 'lam-x 'scale)))
                5)
               '(param 5))

;; 8. Macro generating define-property
(define-syntax def-typed
  (syntax-rules ()
    ((def-typed id ty expr)
     (begin
       (define id expr)
       (define-property id type ty)))))

(def-typed typed-num 'fixnum 123)
(srfi213-check "macro def-typed value" typed-num 123)
(srfi213-check "macro def-typed property" (identifier-property 'typed-num 'type) 'fixnum)

(display "SRFI 213: ")
(display *srfi213-pass*)
(display " passed, ")
(display *srfi213-fail*)
(display " failed\n")
(if (> *srfi213-fail* 0) (exit 1))
