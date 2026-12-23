;;; =======================================================================
;;; SRFI 35 (Conditions) Test Suite
;;; Path: tests/srfi/test_srfi_35.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 35))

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

(display "SRFI 35 tests: ")
(display *srfi35-pass*)
(display " passed, ")
(display *srfi35-fail*)
(display " failed")
(newline)
(if (= *srfi35-fail* 0)
    (exit 0)
    (exit 1))
