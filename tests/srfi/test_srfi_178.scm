;;; =======================================================================
;;; SRFI 178 (Bitvectors) Test Suite
;;; Path: tests/srfi/test_srfi_178.scm
;;; =======================================================================

(import (scheme base) (scheme write) (scheme process-context) (srfi 178))

(define *srfi178-pass* 0)
(define *srfi178-fail* 0)

(define (srfi178-check name actual expected)
  (if (equal? actual expected)
      (set! *srfi178-pass* (+ *srfi178-pass* 1))
      (begin
        (set! *srfi178-fail* (+ *srfi178-fail* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Bit conversions
(srfi178-check "bit->integer 0" (bit->integer 0) 0)
(srfi178-check "bit->integer #f" (bit->integer #f) 0)
(srfi178-check "bit->integer 1" (bit->integer 1) 1)
(srfi178-check "bit->integer #t" (bit->integer #t) 1)
(srfi178-check "bit->boolean 0" (bit->boolean 0) #f)
(srfi178-check "bit->boolean 1" (bit->boolean 1) #t)

;; 2. Constructors & predicates
(let ((empty (make-bitvector 0))
      (ones (make-bitvector 10 1))
      (bv (bitvector 1 0 1 1 0)))
  (srfi178-check "bitvector?" (bitvector? bv) #t)
  (srfi178-check "bitvector? neg" (bitvector? '#(1 0)) #f)
  (srfi178-check "bitvector-empty? t" (bitvector-empty? empty) #t)
  (srfi178-check "bitvector-empty? f" (bitvector-empty? bv) #f)
  (srfi178-check "bitvector-length" (bitvector-length ones) 10)
  (srfi178-check "bitvector= eq" (bitvector= bv (bitvector #t #f #t #t #f)) #t)
  (srfi178-check "bitvector= neq" (bitvector= bv ones) #f))

;; 3. Selectors & mutators
(let ((bv (bitvector 0 1 0 1 1)))
  (srfi178-check "ref/int" (bitvector-ref/int bv 1) 1)
  (srfi178-check "ref/bool" (bitvector-ref/bool bv 2) #f)
  (bitvector-set! bv 0 1)
  (srfi178-check "set!" (bitvector->list/int bv) '(1 1 0 1 1))
  (bitvector-swap! bv 1 2)
  (srfi178-check "swap!" (bitvector->list/int bv) '(1 0 1 1 1))
  (bitvector-reverse! bv)
  (srfi178-check "reverse!" (bitvector->list/int bv) '(1 1 1 0 1))
  (bitvector-fill! bv 0 1 4)
  (srfi178-check "fill! range" (bitvector->list/int bv) '(1 0 0 0 1)))

;; 4. Copy, append, concatenate, unfold
(let ((bv (bitvector 1 0 1 0 1 1)))
  (srfi178-check "copy range" (bitvector->list/int (bitvector-copy bv 1 4)) '(0 1 0))
  (srfi178-check "reverse-copy" (bitvector->list/int (bitvector-reverse-copy bv 1 4)) '(0 1 0))
  (srfi178-check "append"
                 (bitvector->list/int (bitvector-append (bitvector 1 0) (bitvector 0 1)))
                 '(1 0 0 1))
  (srfi178-check "concatenate"
                 (bitvector->list/int (bitvector-concatenate (list (bitvector 1) (bitvector 0 1))))
                 '(1 0 1))
  (srfi178-check "unfold"
                 (bitvector->list/int (bitvector-unfold (lambda (i) (modulo i 2)) 5))
                 '(0 1 0 1 0))
  (srfi178-check "unfold-right"
                 (bitvector->list/int (bitvector-unfold-right (lambda (i) (if (< i 2) 1 0)) 4))
                 '(1 1 0 0)))

;; 5. Conversions
(let ((bv (bitvector 1 0 1 1 0)))
  (srfi178-check "->list/int" (bitvector->list/int bv) '(1 0 1 1 0))
  (srfi178-check "->list/bool" (bitvector->list/bool bv) '(#t #f #t #t #f))
  (srfi178-check "reverse->list/int" (reverse-bitvector->list/int bv) '(0 1 1 0 1))
  (srfi178-check "reverse-list->bv" (bitvector->list/int (reverse-list->bitvector '(1 0 0))) '(0 0 1))
  (srfi178-check "->vector/int" (bitvector->vector/int bv) '#(1 0 1 1 0))
  (srfi178-check "vector->bv" (bitvector->list/int (vector->bitvector '#(0 1 1))) '(0 1 1))
  (srfi178-check "->string" (bitvector->string bv) "#*10110")
  (srfi178-check "string->bv" (bitvector= (string->bitvector "#*10110") bv) #t)
  (srfi178-check "string->bv bad" (string->bitvector "101") #f)
  (srfi178-check "->integer" (bitvector->integer bv) 13)
  (srfi178-check "integer->bv" (bitvector->list/int (integer->bitvector 13 5)) '(1 0 1 1 0)))

;; 6. Higher-order & scanning
(let ((bv (bitvector 1 1 0 1 0 1)))
  (srfi178-check "fold/int sum" (bitvector-fold/int + 0 bv) 4)
  (srfi178-check "map/int flip"
                 (bitvector->list/int (bitvector-map/int (lambda (x) (- 1 x)) bv))
                 '(0 0 1 0 1 0))
  (srfi178-check "count 1" (bitvector-count 1 bv) 4)
  (srfi178-check "count-run" (bitvector-count-run 1 bv 0) 2)
  (srfi178-check "if"
                 (bitvector->list/int (bitvector-if (bitvector 1 0 1 0) (bitvector 1 1 0 0) (bitvector 0 1 1 1)))
                 '(1 1 0 1))
  (srfi178-check "first-bit 0" (bitvector-first-bit 0 bv) 2)
  (srfi178-check "first-bit miss" (bitvector-first-bit 0 (make-bitvector 4 1)) -1))

;; 7. Bitwise & field ops
(let ((a (bitvector 1 0 1 0))
      (b (bitvector 1 1 0 0)))
  (srfi178-check "not" (bitvector->list/int (bitvector-not a)) '(0 1 0 1))
  (srfi178-check "and" (bitvector->list/int (bitvector-and a b)) '(1 0 0 0))
  (srfi178-check "ior" (bitvector->list/int (bitvector-ior a b)) '(1 1 1 0))
  (srfi178-check "xor" (bitvector->list/int (bitvector-xor a b)) '(0 1 1 0))
  (srfi178-check "eqv" (bitvector->list/int (bitvector-eqv a b)) '(1 0 0 1))
  (srfi178-check "logical-shift"
                 (bitvector->list/int (bitvector-logical-shift (bitvector 1 1 0 0) 1 0))
                 '(0 1 1 0))
  (srfi178-check "field-any? t" (bitvector-field-any? a 1 3) #t)
  (srfi178-check "field-any? f" (bitvector-field-any? (bitvector 1 0 0 1) 1 3) #f)
  (srfi178-check "field-every? t" (bitvector-field-every? b 0 2) #t)
  (srfi178-check "field-every? f" (bitvector-field-every? b 0 3) #f)
  (srfi178-check "field-clear" (bitvector->list/int (bitvector-field-clear b 0 2)) '(0 0 0 0))
  (srfi178-check "field-set" (bitvector->list/int (bitvector-field-set b 2 4)) '(1 1 1 1))
  (srfi178-check "field-flip" (bitvector->list/int (bitvector-field-flip a 0 4)) '(0 1 0 1))
  (srfi178-check "field-rotate"
                 (bitvector->list/int (bitvector-field-rotate (bitvector 1 0 0 0) 1 0 4))
                 '(0 1 0 0)))

(display "SRFI 178: ")
(display *srfi178-pass*)
(display " passed, ")
(display *srfi178-fail*)
(display " failed\n")
(if (> *srfi178-fail* 0) (exit 1))
