;;; =======================================================================
;;; SRFI 35 (Conditions) Test Suite
;;; Path: tests/srfi/test_srfi_35.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme read) (scheme file) (scheme process-context) (srfi 35))

(define *srfi35-pass* 0)
(define *srfi35-fail* 0)

(define (srfi35-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi35-pass* (+ *srfi35-pass* 1))
      (begin
        (set! *srfi35-fail* (+ *srfi35-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Standard condition types
(define c-msg (make-condition &message 'message "boom"))
(define c-err (make-condition &error))

(srfi35-check "condition-type?" (condition-type? &condition) #t)
(srfi35-check "condition-type? false" (condition-type? 'x) #f)
(srfi35-check "condition? msg" (condition? c-msg) #t)
(srfi35-check "condition? false" (condition? "boom") #f)
(srfi35-check "message-condition? true" (message-condition? c-msg) #t)
(srfi35-check "message-condition? false" (message-condition? c-err) #f)
(srfi35-check "condition-message" (condition-message c-msg) "boom")
(srfi35-check "serious-condition? err" (serious-condition? c-err) #t)
(srfi35-check "serious-condition? msg" (serious-condition? c-msg) #f)
(srfi35-check "error? err" (error? c-err) #t)
(srfi35-check "condition-has-type? ancestor" (condition-has-type? c-err &condition) #t)

;; 2. define-condition-type multi-level inheritance
(define-condition-type &io &error
  io-error?
  (path io-error-path))

(define-condition-type &io-read &io
  io-read-error?
  (offset io-read-error-offset))

(define r-err (make-condition &io-read 'path "/tmp/a" 'offset 128))
(srfi35-check "io-read?" (io-read-error? r-err) #t)
(srfi35-check "io-error? inherited" (io-error? r-err) #t)
(srfi35-check "error? inherited" (error? r-err) #t)
(srfi35-check "serious? inherited" (serious-condition? r-err) #t)
(srfi35-check "io-error-path" (io-error-path r-err) "/tmp/a")
(srfi35-check "io-read-error-offset" (io-read-error-offset r-err) 128)
(srfi35-check "condition-ref" (condition-ref r-err 'path) "/tmp/a")

;; Extract projects subtype to supertype
(let ((proj (extract-condition r-err &io)))
  (srfi35-check "extract io?" (io-error? proj) #t)
  (srfi35-check "extract not io-read?" (io-read-error? proj) #f)
  (srfi35-check "extract path" (io-error-path proj) "/tmp/a"))

;; 3. Compound conditions & condition macro
(define cc (make-compound-condition
            (make-compound-condition r-err (make-condition &message 'message "first"))
            (make-condition &message 'message "second")))
(srfi35-check "compound condition?" (condition? cc) #t)
(srfi35-check "compound io-read?" (io-read-error? cc) #t)
(srfi35-check "compound message?" (message-condition? cc) #t)
(srfi35-check "compound priority left" (condition-message cc) "first")
(srfi35-check "compound path" (io-error-path cc) "/tmp/a")

(define c-syn
  (condition (&io-read (path "/etc/hosts") (offset 4))
             (&message (message "read failed"))))
(srfi35-check "condition macro io?" (io-error? c-syn) #t)
(srfi35-check "condition macro msg" (condition-message c-syn) "read failed")
(srfi35-check "condition macro offset" (io-read-error-offset c-syn) 4)

;; 4. R7RS raise / guard integration
(let ((caught-msg #f)
      (caught-path #f))
  (guard (e
          ((io-error? e)
           (set! caught-path (io-error-path e))
           (set! caught-msg (if (message-condition? e) (condition-message e) #f))))
    (raise c-syn))
  (srfi35-check "guard caught path" caught-path "/etc/hosts")
  (srfi35-check "guard caught msg" caught-msg "read failed"))

;; 5. Error checks
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (make-condition-type '&bad &io '(path)))
  (srfi35-check "duplicate field errors" caught #t))

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (make-condition &io))
  (srfi35-check "missing field errors" caught #t))

(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (extract-condition c-msg &io))
  (srfi35-check "extract mismatch errors" caught #t))

;; 6. R7RS error object -> SRFI 35 conditions
(define r7rs-err
  (guard (e (else e))
    (error "r7rs boom" 10 20)))

(srfi35-check "r7rs err error-object?" (error-object? r7rs-err) #t)
(srfi35-check "r7rs err error-object-message" (error-object-message r7rs-err) "r7rs boom")
(srfi35-check "r7rs err error-object-irritants" (error-object-irritants r7rs-err) '(10 20))
(srfi35-check "r7rs err condition?" (condition? r7rs-err) #t)
(srfi35-check "r7rs err error?" (error? r7rs-err) #t)
(srfi35-check "r7rs err serious?" (serious-condition? r7rs-err) #t)
(srfi35-check "r7rs err message?" (message-condition? r7rs-err) #t)
(srfi35-check "r7rs err has &condition" (condition-has-type? r7rs-err &condition) #t)
(srfi35-check "r7rs err has &serious" (condition-has-type? r7rs-err &serious) #t)
(srfi35-check "r7rs err has &error" (condition-has-type? r7rs-err &error) #t)
(srfi35-check "r7rs err has &message" (condition-has-type? r7rs-err &message) #t)
(srfi35-check "r7rs err not &io" (condition-has-type? r7rs-err &io) #f)
(srfi35-check "r7rs err condition-message" (condition-message r7rs-err) "r7rs boom")
(srfi35-check "r7rs err condition-ref" (condition-ref r7rs-err 'message) "r7rs boom")
(srfi35-check "r7rs err extract &message"
              (condition-message (extract-condition r7rs-err &message))
              "r7rs boom")
(srfi35-check "r7rs err extract &error"
              (error? (extract-condition r7rs-err &error))
              #t)
(srfi35-check "r7rs err extract &serious"
              (serious-condition? (extract-condition r7rs-err &serious))
              #t)
(srfi35-check "r7rs err extract &condition"
              (condition-has-type? (extract-condition r7rs-err &condition) &condition)
              #t)
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (extract-condition r7rs-err &io))
  (srfi35-check "r7rs err extract &io fails" caught #t))

;; 7. R7RS read-error and file-error -> SRFI 35 conditions
(define r7rs-read-err
  (guard (e (else e))
    (read (open-input-string ")"))))

(srfi35-check "read-err read-error?" (read-error? r7rs-read-err) #t)
(srfi35-check "read-err error-object?" (error-object? r7rs-read-err) #t)
(srfi35-check "read-err condition?" (condition? r7rs-read-err) #t)
(srfi35-check "read-err error?" (error? r7rs-read-err) #t)
(srfi35-check "read-err serious?" (serious-condition? r7rs-read-err) #t)
(srfi35-check "read-err message?" (message-condition? r7rs-read-err) #t)
(srfi35-check "read-err msg string?" (string? (condition-message r7rs-read-err)) #t)
(srfi35-check "read-err msg matches"
              (equal? (condition-message r7rs-read-err) (error-object-message r7rs-read-err))
              #t)

(define r7rs-file-err
  (guard (e (else e))
    (delete-file "/nonexistent-proteus-srfi35-test-path")))

(srfi35-check "file-err file-error?" (file-error? r7rs-file-err) #t)
(srfi35-check "file-err error-object?" (error-object? r7rs-file-err) #t)
(srfi35-check "file-err condition?" (condition? r7rs-file-err) #t)
(srfi35-check "file-err error?" (error? r7rs-file-err) #t)
(srfi35-check "file-err serious?" (serious-condition? r7rs-file-err) #t)
(srfi35-check "file-err message?" (message-condition? r7rs-file-err) #t)
(srfi35-check "file-err msg string?" (string? (condition-message r7rs-file-err)) #t)
(srfi35-check "file-err msg matches"
              (equal? (condition-message r7rs-file-err) (error-object-message r7rs-file-err))
              #t)

;; 7b. Issue #1230: open-input-file & open-binary-input-file bridge to SRFI 35 conditions
(define r7rs-open-in-err
  (guard (e (else e))
    (open-input-file "/nonexistent-proteus-srfi35-open-in")))
(srfi35-check "open-in-err file-error?" (file-error? r7rs-open-in-err) #t)
(srfi35-check "open-in-err error-object?" (error-object? r7rs-open-in-err) #t)
(srfi35-check "open-in-err condition?" (condition? r7rs-open-in-err) #t)
(srfi35-check "open-in-err error?" (error? r7rs-open-in-err) #t)
(srfi35-check "open-in-err serious?" (serious-condition? r7rs-open-in-err) #t)
(srfi35-check "open-in-err message?" (message-condition? r7rs-open-in-err) #t)

(define r7rs-open-bin-in-err
  (guard (e (else e))
    (open-binary-input-file "/nonexistent-proteus-srfi35-open-bin-in")))
(srfi35-check "open-bin-in-err file-error?" (file-error? r7rs-open-bin-in-err) #t)
(srfi35-check "open-bin-in-err error-object?" (error-object? r7rs-open-bin-in-err) #t)
(srfi35-check "open-bin-in-err condition?" (condition? r7rs-open-bin-in-err) #t)
(srfi35-check "open-bin-in-err error?" (error? r7rs-open-bin-in-err) #t)
(srfi35-check "open-bin-in-err serious?" (serious-condition? r7rs-open-bin-in-err) #t)
(srfi35-check "open-bin-in-err message?" (message-condition? r7rs-open-bin-in-err) #t)

;; 8. Compounding R7RS error object with custom SRFI 35 conditions
(define cc-r7rs
  (make-compound-condition r7rs-err (make-condition &io 'path "/tmp/z")))
(srfi35-check "cc-r7rs condition?" (condition? cc-r7rs) #t)
(srfi35-check "cc-r7rs error?" (error? cc-r7rs) #t)
(srfi35-check "cc-r7rs io-error?" (io-error? cc-r7rs) #t)
(srfi35-check "cc-r7rs message?" (message-condition? cc-r7rs) #t)
(srfi35-check "cc-r7rs message" (condition-message cc-r7rs) "r7rs boom")
(srfi35-check "cc-r7rs io-error-path" (io-error-path cc-r7rs) "/tmp/z")
(srfi35-check "cc-r7rs error-object?" (error-object? cc-r7rs) #t)
(srfi35-check "cc-r7rs error-object-message" (error-object-message cc-r7rs) "r7rs boom")

(define msg-override (make-condition &message 'message "override"))
(srfi35-check "cc-r7rs precedence override left"
              (condition-message (make-compound-condition msg-override r7rs-err))
              "override")
(srfi35-check "cc-r7rs precedence r7rs left"
              (condition-message (make-compound-condition r7rs-err msg-override))
              "r7rs boom")

;; 9. SRFI 35 conditions -> R7RS error-object? / accessors
(define s35-err-msg
  (guard (e (else e))
    (raise (condition (&error) (&message (message "srfi35 boom"))))))
(srfi35-check "s35 err+msg error-object?" (error-object? s35-err-msg) #t)
(srfi35-check "s35 err+msg message" (error-object-message s35-err-msg) "srfi35 boom")
(srfi35-check "s35 err+msg irritants" (error-object-irritants s35-err-msg) '())
(srfi35-check "s35 err+msg not file-error?" (file-error? s35-err-msg) #f)
(srfi35-check "s35 err+msg not read-error?" (read-error? s35-err-msg) #f)

(srfi35-check "s35 err-only error-object?" (error-object? c-err) #t)
(srfi35-check "s35 err-only message" (error-object-message c-err) "")
(srfi35-check "s35 err-only irritants" (error-object-irritants c-err) '())

(srfi35-check "s35 subtype error-object?" (error-object? c-syn) #t)
(srfi35-check "s35 subtype message" (error-object-message c-syn) "read failed")
(srfi35-check "s35 subtype irritants" (error-object-irritants c-syn) '())

(srfi35-check "s35 msg-only not error-object?" (error-object? c-msg) #f)
(srfi35-check "s35 serious-only not error-object?" (error-object? (make-condition &serious)) #f)
(srfi35-check "s35 cond-only not error-object?" (error-object? (make-condition &condition)) #f)
(let ((caught #f))
  (guard (e (else (set! caught #t)))
    (error-object-message c-msg))
  (srfi35-check "s35 msg-only error-object-message fails" caught #t))

;; 10. Boundary / CWE-20 malformed tagged lists / CWE-674 non-recursion
(srfi35-check "malformed error-object not err" (error-object? '(error-object)) #f)
(srfi35-check "malformed error-object not cond" (condition? '(error-object)) #f)
(srfi35-check "malformed error-object not error?" (error? '(error-object)) #f)
(srfi35-check "malformed file-error not file-err" (file-error? '(file-error)) #f)
(srfi35-check "malformed file-error not err" (error-object? '(file-error)) #f)
(srfi35-check "malformed file-error not cond" (condition? '(file-error)) #f)
(srfi35-check "malformed read-error not read-err" (read-error? '(read-error)) #f)
(srfi35-check "malformed read-error not err" (error-object? '(read-error)) #f)
(srfi35-check "malformed read-error not cond" (condition? '(read-error)) #f)

(srfi35-check "int not error-object?" (error-object? 42) #f)
(srfi35-check "int not condition?" (condition? 42) #f)
(srfi35-check "int not error?" (error? 42) #f)
(srfi35-check "int not message?" (message-condition? 42) #f)
(srfi35-check "int not serious?" (serious-condition? 42) #f)
(srfi35-check "str not error-object?" (error-object? "str") #f)
(srfi35-check "str not condition?" (condition? "str") #f)
(srfi35-check "pair not error-object?" (error-object? '(foo bar)) #f)
(srfi35-check "pair not condition?" (condition? '(foo bar)) #f)
(srfi35-check "vec not error-object?" (error-object? '#()) #f)
(srfi35-check "vec not condition?" (condition? '#()) #f)

(display "SRFI 35 tests: ")
(display *srfi35-pass*)
(display " passed, ")
(display *srfi35-fail*)
(display " failed")
(newline)
(if (= *srfi35-fail* 0)
    (exit 0)
    (exit 1))
