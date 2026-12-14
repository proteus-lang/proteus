;;; =======================================================================
;;; Proteus Issue #1115 Test: Dynamic Import & R7RS-large Integration
;;; Run with `-I tests/fixtures` across all 4 interpreter modes & AOT ELF
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (scheme hash-table)
        (scheme json)
        (scheme regex)
        (scheme charset)
        (scheme text)
        (scheme flexvector)
        (only (scheme list) first fold take)
        (prefix (scheme sort) s:)
        (rename (scheme box) (box mk-box) (unbox get-box))
        (acme greet))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

;; 1. (scheme hash-table)
(define ht (make-hash-table))
(hash-table-set! ht "server" "proteus")
(assert-eq "hash-table-ref" "proteus" (hash-table-ref ht "server"))

;; 2. (scheme json)
(define json-str (json->string (list (cons 'status 200) (cons 'ok #t))))
(define parsed (string->json json-str))
(assert-eq "json status" 200 (cdr (assq 'status parsed)))
(assert-eq "json ok" #t (cdr (assq 'ok parsed)))

;; 3. (scheme regex)
(assert-eq "regexp-matches? numeric" #t (regexp-matches? (rx (+ numeric)) "8080"))
(assert-eq "regexp-matches? non-numeric" #f (regexp-matches? (rx (+ numeric)) "abc"))

;; 4. (scheme charset)
(assert-eq "char-set digit true" #t (char-set-contains? char-set:digit #\7))
(assert-eq "char-set digit false" #f (char-set-contains? char-set:digit #\Z))

;; 5. (scheme text)
(define tx (string->text "http/1.1"))
(assert-eq "text-length" 8 (text-length tx))
(assert-eq "textual->string subtext" "http" (textual->string (subtext tx 0 4)))

;; 6. (scheme flexvector)
(define fv (flexvector 10 20 30))
(flexvector-add-back! fv 40)
(assert-eq "flexvector-length" 4 (flexvector-length fv))
(assert-eq "flexvector-back" 40 (flexvector-back fv))

;; 7. Import-set modifiers: only / prefix / rename
(assert-eq "only (scheme list)" '(10 20) (take (list (first '(10)) 20 30) 2))
(assert-eq "fold (scheme list)" 6 (fold + 0 '(1 2 3)))
(assert-eq "prefix (scheme sort)" '(1 2 3) (s:list-sort < '(3 1 2)))
(assert-eq "rename (scheme box)" 99 (get-box (mk-box 99)))

;; 8. Custom external .sld via -I tests/fixtures
(assert-eq "custom .sld proc" "Hello, Proteus!" (hello-msg "Proteus"))
(assert-eq "custom .sld export rename" 15 (add2 7 8))
(assert-eq "custom .sld syntax-rules macro" "Hi World" (greet-macro "World"))

(display "PASS\n")
(flush-output-port)
