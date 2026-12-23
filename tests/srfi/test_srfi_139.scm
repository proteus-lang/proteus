;;; =======================================================================
;;; SRFI 139 (Syntax Parameters) Test Suite
;;; Path: tests/srfi/test_srfi_139.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 139))

(define *srfi139-pass* 0)
(define *srfi139-fail* 0)

(define (srfi139-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi139-pass* (+ *srfi139-pass* 1))
      (begin
        (set! *srfi139-fail* (+ *srfi139-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Basic define-syntax-parameter & default transformer
(define-syntax-parameter current-tag
  (syntax-rules ()
    ((_) 'default)))

(srfi139-check "default syntax-parameter" (current-tag) 'default)

;; 2. Rebinding via syntax-parameterize
(srfi139-check "syntax-parameterize rebind"
               (syntax-parameterize
                   ((current-tag (syntax-rules () ((_) 'custom))))
                 (current-tag))
               'custom)

;; 3. Restored after syntax-parameterize
(srfi139-check "restored after rebind" (current-tag) 'default)

;; 4. Nested rebinding
(srfi139-check "nested syntax-parameterize"
               (syntax-parameterize
                   ((current-tag (syntax-rules () ((_) 'outer))))
                 (list (current-tag)
                       (syntax-parameterize
                           ((current-tag (syntax-rules () ((_) 'inner))))
                         (current-tag))
                       (current-tag)))
               '(outer inner outer))

;; 5. Hygienic macro using syntax-parameter
(define-syntax-parameter it
  (syntax-rules ()
    ((_) #f)))

(define-syntax aif
  (syntax-rules ()
    ((aif test consequent alternate)
     (let ((val test))
       (if val
           (syntax-parameterize ((it (syntax-rules () ((_) val))))
             consequent)
           alternate)))))

(srfi139-check "anaphoric aif true" (aif 42 (+ (it) 1) 0) 43)
(srfi139-check "anaphoric aif false" (aif #f (+ (it) 1) 99) 99)

;; 6. Indirect macro reading rebound syntax-parameter
(define-syntax get-current-tag
  (syntax-rules ()
    ((_) (current-tag))))

(srfi139-check "indirect macro default" (get-current-tag) 'default)
(srfi139-check "indirect macro rebound"
               (syntax-parameterize
                   ((current-tag (syntax-rules () ((_) 'indirect))))
                 (get-current-tag))
               'indirect)

;; 7. Rebinding in terms of outer syntax-parameter binding (non-recursive)
(define-syntax-parameter base-val
  (syntax-rules ()
    ((_) 10)))

(srfi139-check "rebind using outer binding"
               (syntax-parameterize
                   ((base-val (syntax-rules () ((_) (+ (base-val) 5)))))
                 (base-val))
               15)
(srfi139-check "outer binding preserved" (base-val) 10)

;; 8. Lexical variable shadowing hygiene inside let + syntax-parameterize
(srfi139-check "lexical shadowing hygiene"
               (let ((val 100))
                 (aif 7 (+ val (it)) 0))
               107)

;; 9. Multi-expression body inside syntax-parameterize
(srfi139-check "multi-expression body"
               (let ((acc 0))
                 (syntax-parameterize
                     ((base-val (syntax-rules () ((_) 21))))
                   (set! acc (base-val))
                   (+ acc (base-val))))
               42)

;; 10. Local define-syntax-parameter inside let body
(srfi139-check "local define-syntax-parameter"
               (let ()
                 (define-syntax-parameter local-p
                   (syntax-rules () ((_) 'local-default)))
                 (list (local-p)
                       (syntax-parameterize
                           ((local-p (syntax-rules () ((_) 'local-rebound))))
                         (local-p))
                       (local-p)))
               '(local-default local-rebound local-default))

(display "SRFI 139: ")
(display *srfi139-pass*)
(display " passed, ")
(display *srfi139-fail*)
(display " failed\n")
(if (> *srfi139-fail* 0) (exit 1))
