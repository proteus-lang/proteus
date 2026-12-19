;;; =======================================================================
;;; Proteus SRFI 159 & (scheme show) Portable Import Test (Issue #1153)
;;; Portable across tiered/trace/eval/cng/vm AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 159)
        (prefix (scheme show) sh:)
        (prefix (srfi 159 base) b:)
        (prefix (srfi 159 color) c:)
        (prefix (srfi 159 columnar) col:)
        (prefix (srfi 159 unicode) u:))

(define (assert-eq msg actual expected)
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

;; 1. Verify (srfi 159) & prefixed (scheme show) exports including fn/with/with!/nothing
(assert-eq "srfi 159 show + with + with! + nothing"
           (show #f (with ((radix 16)) (each 10 nothing " " (with! (radix 2)) 10)) " " 10)
           "#xa #b1010 10")

(assert-eq "scheme show prefixed sh:show + sh:with + sh:fn + sh:nothing"
           (sh:show #f (sh:with ((radix 16)) (sh:fn (radix) (sh:each "r=" (number->string radix) ":" 255 sh:nothing))))
           "r=16:#xff")

;; 2. Verify all 4 sublibraries work identically via prefixes
(assert-eq "(srfi 159 base) b:numeric/comma"
           (b:show #f (b:numeric/comma 1234567))
           "1,234,567")

(assert-eq "(srfi 159 color) c:as-red nested with sh:as-blue"
           (show #f (c:as-red "x" (sh:as-blue "y") "z"))
           "\x1b;[31mx\x1b;[34my\x1b;[31mz\x1b;[0m")

(assert-eq "(srfi 159 columnar) col:columnar + line-numbers"
           (show #f (col:columnar 3 'infinite (col:line-numbers 1) " " (displayed "a\nb")))
           "1   a\n2   b\n")

(assert-eq "(srfi 159 unicode) u:as-unicode + unicode-terminal-width"
           (show #f (u:as-unicode (padded 6 "あい")) ":" (u:unicode-terminal-width "あa"))
           "  あい:3")

(display "PASS\n")
