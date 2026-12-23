;;; =======================================================================
;;; SRFI 166 (Monadic Formatting) Test Suite
;;; Path: tests/srfi/test_srfi_166.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 166))

(define *srfi166-pass* 0)
(define *srfi166-fail* 0)

(define (srfi166-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi166-pass* (+ *srfi166-pass* 1))
      (begin
        (set! *srfi166-fail* (+ *srfi166-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Core show, each, displayed, written, written-simply, written-shared, nothing, nl
(srfi166-check "show displayed" (show #f (displayed "hi")) "hi")
(srfi166-check "show each" (show #f (each "a" "-" 42)) "a-42")
(srfi166-check "show written" (show #f (written "hi")) "\"hi\"")
(srfi166-check "show written-simply" (show #f (written-simply '(1 2))) "(1 2)")
(srfi166-check "show written-shared" (show #f (written-shared '(1 2))) "(1 2)")
(srfi166-check "show nothing" (show #f nothing) "")
(srfi166-check "show nl" (show #f "a" nl "b") "a\nb")

;; 2. Numeric formatting, padding, trimming, fitted, joined
(srfi166-check "numeric hex" (show #f (numeric 255 16)) "ff")
(srfi166-check "numeric/comma" (show #f (numeric/comma 1234567)) "1,234,567")
(srfi166-check "padded" (show #f (padded 5 "hi")) "   hi")
(srfi166-check "trimmed" (show #f (trimmed 3 "abcdef")) "def")
(srfi166-check "fitted" (show #f (fitted 4 "abcdef")) "cdef")
(srfi166-check "joined" (show #f (joined displayed '(1 2 3) ", ")) "1, 2, 3")

;; 3. SRFI 166 case combinators
(srfi166-check "upcase" (show #f (upcase "hello" " " "world")) "HELLO WORLD")
(srfi166-check "downcase" (show #f (downcase "HeLLo" " " "WoRLD")) "hello world")

;; 4. Color & style
(srfi166-check "as-red" (show #f (as-red "err")) "\x1b;[31merr\x1b;[0m")
(srfi166-check "as-bold" (show #f (as-bold "ok")) "\x1b;[1mok\x1b;[0m")
(srfi166-check "as-italic" (show #f (as-italic "em")) "\x1b;[3mem\x1b;[0m")
(srfi166-check "as-true-color"
               (show #f (as-true-color 10 20 30 "rgb"))
               "\x1b;[38;2;10;20;30mrgb\x1b;[0m")

;; 5. Columnar & Unicode
(srfi166-check "wrapped" (string? (show #f (wrapped "hello world foo bar"))) #t)
(srfi166-check "unicode-terminal-width" (unicode-terminal-width "abc") 3)

;; 6. Pretty
(srfi166-check "pretty" (string? (show #f (pretty '(1 2 3)))) #t)
(srfi166-check "pretty-simply" (string? (show #f (pretty-simply '(1 2 3)))) #t)
(srfi166-check "pretty-shared" (string? (show #f (pretty-shared '(1 2 3)))) #t)

;; 7. State variables
(let ((sv (make-state-variable 'indent 2 #f)))
  (srfi166-check "state-variable? t" (state-variable? sv) #t)
  (srfi166-check "state-variable? f" (state-variable? 'nope) #f)
  (srfi166-check "state-variable-name" (state-variable-name sv) 'indent)
  (srfi166-check "state-variable-default" (state-variable-default sv) 2))

(display "SRFI 166: ")
(display *srfi166-pass*)
(display " passed, ")
(display *srfi166-fail*)
(display " failed\n")
(if (> *srfi166-fail* 0) (exit 1))
