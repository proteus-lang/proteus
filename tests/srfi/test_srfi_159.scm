;;; =======================================================================
;;; Proteus Test Suite: SRFI 159 / (scheme show) Combinator Formatting
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (all 64 symbols)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(test-begin "srfi-159")

(define-syntax assert-equal
  (syntax-rules ()
    ((assert-equal name actual expected)
     (test-equal name expected actual))))

(define-syntax assert-true
  (syntax-rules ()
    ((assert-true name expr)
     (test-assert name expr))))

(define (assert-error name thunk)
  (let ((caught #f))
    (guard (exn (else (set! caught #t)))
      (thunk))
    (test-assert name caught)))

;; =======================================================================
;; Group 1: Core Monad, Destination, State Macros (fn, with, with!, forked)
;; =======================================================================
(write-string "--- Group 1: Core Monad & State Macros ---\n")

(assert-equal "show #f basic string & number"
  (show #f "hello " 42 " world")
  "hello 42 world")

(assert-equal "each & each-in-list & srfi159-nothing"
  (show #f (each "a" srfi159-nothing #f (each-in-list (list "b" "c"))))
  "abc")

(assert-true "show output port destination"
  (let ((p (open-output-string)))
    (show p "port-" 123)
    (equal? (get-output-string p) "port-123")))

(assert-equal "with localized radix & restore"
  (show #f (with ((radix 16)) 255) " " 255)
  "#xff 255")

(assert-equal "with! propagates and restores outside with"
  (show #f (with ((radix 16)) (each 10 " " (with! (radix 2)) 10)) " " 10)
  "#xa #b1010 10")

(assert-equal "forked discards inner state changes"
  (show #f (forked (with! (radix 16)) (each 255 " ")) 255)
  "#xff 255")

(assert-equal "fn binds both shorthand and renamed vars"
  (show #f (fn (radix (w width)) (let ((x (+ radix w))) (each "sum=" x))))
  "sum=88")

(assert-equal "call-with-output captures & transforms"
  (show #f (call-with-output (displayed "abc") (lambda (s) (each "[" s "]"))))
  "[abc]")

;; =======================================================================
;; Group 2: nl, fl, space-to, tab-to, displayed, written, pretty, escaped
;; =======================================================================
(write-string "--- Group 2: Writers, Escaping & Whitespace ---\n")

(assert-equal "nl & fl" (show #f fl "a" fl "b" nl) "a\nb\n")
(assert-equal "space-to" (show #f "ab" (space-to 5) "c") "ab   c")
(assert-equal "tab-to" (show #f "ab" (tab-to 4) "c") "ab  c")
(assert-equal "escaped" (show #f (escaped "a\"b\\c")) "a\\\"b\\\\c")
(assert-equal "maybe-escaped clean" (show #f (maybe-escaped "hello" char-whitespace?)) "hello")
(assert-equal "maybe-escaped needs quotes"
  (show #f (maybe-escaped "hello world" char-whitespace?))
  "\"hello world\"")

(assert-equal "written & written-simply"
  (list (show #f (written '(1 "two" #t)))
        (show #f (written-simply '(1 "two" #t))))
  '("(1 \"two\" #t)" "(1 \"two\" #t)"))

(let ((c (list 1 2)))
  (set-cdr! (cdr c) c)
  (assert-equal "written cyclic list CWE-400 safe"
    (show #f (written c))
    "#0=(1 2 . #0#)"))

(assert-equal "pretty single line"
  (show #f (pretty '(define (f x) (+ x 1))))
  "(define (f x) (+ x 1))\n")

(assert-true "pretty multi-line wraps at width"
  (let ((s (show #f (with ((width 20)) (pretty '(define (f x) (list 1 2 3 4 5 6 7 8 9)))))))
    (and (> (string-length s) 25)
         (let loop ((i 0) (cnt 0))
           (if (>= i (string-length s))
               (>= cnt 3)
               (loop (+ i 1) (if (char=? (string-ref s i) #\newline) (+ cnt 1) cnt)))))))

(assert-equal "pretty-simply"
  (show #f (pretty-simply '(a b c)))
  "(a b c)\n")

;; =======================================================================
;; Group 3: padded*, trimmed*, fitted*, joined*
;; =======================================================================
(write-string "--- Group 3: Padding, Trimming, Fitting & Joining ---\n")

(assert-equal "padded" (show #f (with ((pad-char #\0)) (padded 5 42))) "00042")
(assert-equal "padded/right" (show #f (padded/right 5 "hi")) "hi   ")
(assert-equal "padded/both" (show #f (padded/both 6 "hi")) "  hi  ")

(assert-equal "trimmed with ellipsis"
  (show #f (with ((ellipsis "...")) (trimmed 5 "abcdefgh")))
  "...gh")
(assert-equal "trimmed/right with ellipsis"
  (show #f (with ((ellipsis "...")) (trimmed/right 5 "abcdefgh")))
  "ab...")
(assert-equal "trimmed/both with ellipsis"
  (show #f (with ((ellipsis "...")) (trimmed/both 6 "abcdefghij")))
  "......")
(assert-equal "trimmed/lazy"
  (show #f (trimmed/lazy 3 (each "ab" "cd" "ef")))
  "abc")

(assert-equal "fitted" (show #f (fitted 5 "abcdefgh")) "defgh")
(assert-equal "fitted/right" (show #f (fitted/right 5 "ab")) "ab   ")
(assert-equal "fitted/both" (show #f (fitted/both 6 "abcdefghij")) "cdefgh")

(assert-equal "joined" (show #f (joined displayed '(a b c) ", ")) "a, b, c")
(assert-equal "joined/prefix" (show #f (joined/prefix displayed '(a b c) "/")) "/a/b/c")
(assert-equal "joined/suffix" (show #f (joined/suffix displayed '(a b c) ";")) "a;b;c;")
(assert-equal "joined/last"
  (show #f (joined/last displayed (lambda (x) (each "and " x)) '(a b c) ", "))
  "a, b, and c")
(assert-equal "joined/dot"
  (show #f (joined/dot displayed (lambda (x) (each ". " x)) '(a b . c) " "))
  "a b . c")
(assert-equal "joined/range" (show #f (joined/range displayed 1 4 ", ")) "1, 2, 3")

;; =======================================================================
;; Group 4: Numeric Formatters
;; =======================================================================
(write-string "--- Group 4: Numeric Formatters ---\n")

(assert-equal "numeric radix 16" (show #f (numeric 255 16)) "ff")
(assert-equal "numeric precision" (show #f (numeric 3.14159 10 2)) "3.14")
(assert-equal "numeric sign-rule" (show #f (numeric 42 10 #f #t)) "+42")
(assert-equal "numeric rational" (show #f (numeric 3/4 10 2)) "0.75")
(assert-equal "numeric complex exact" (show #f (numeric 1+2i)) "1+2i")
(assert-equal "numeric complex inexact" (show #f (numeric (make-rectangular (inexact 1) (inexact 2)))) "1.0+2.0i")
(assert-equal "numeric decimal-align"
  (show #f (with ((decimal-align 5)) (numeric 12.34 10 2)))
  "  12.34")
(assert-equal "numeric decimal-align -1.2"
  (show #f (with ((decimal-align 5)) (numeric -1.2 10 2)))
  "  -1.20")
(assert-equal "numeric/comma" (show #f (numeric/comma 1234567)) "1,234,567")
(assert-equal "numeric/comma float" (show #f (with ((comma-rule 3)) (numeric 12345.67 10 2))) "12,345.67")
(assert-equal "numeric/si 1000" (show #f (numeric/si 12345 1000)) "12.3k")
(assert-equal "numeric/si 1024" (show #f (numeric/si 2048 1024)) "2Ki")
(assert-equal "numeric/fitted fit" (show #f (numeric/fitted 5 42 10 1)) "42.0")
(assert-equal "numeric/fitted overflow" (show #f (numeric/fitted 3 12345)) "###")

;; =======================================================================
;; Group 5: Color Combinators & ANSI Nesting
;; =======================================================================
(write-string "--- Group 5: Color & Attribute Combinators ---\n")

(assert-equal "as-red" (show #f (as-red "err")) "\x1b;[31merr\x1b;[0m")
(assert-equal "as-red nested with as-blue"
  (show #f (as-red "a" (as-blue "b") "c"))
  "\x1b;[31ma\x1b;[34mb\x1b;[31mc\x1b;[0m")
(assert-equal "all color & attr wrappers emit SGR"
  (list (show #f (as-black "k"))
        (show #f (as-green "g"))
        (show #f (as-yellow "y"))
        (show #f (as-magenta "m"))
        (show #f (as-cyan "c"))
        (show #f (as-white "w"))
        (show #f (as-bold "b"))
        (show #f (as-underline "u")))
  '("\x1b;[30mk\x1b;[0m" "\x1b;[32mg\x1b;[0m" "\x1b;[33my\x1b;[0m" "\x1b;[35mm\x1b;[0m"
    "\x1b;[36mc\x1b;[0m" "\x1b;[37mw\x1b;[0m" "\x1b;[1mb\x1b;[0m" "\x1b;[4mu\x1b;[0m"))

;; =======================================================================
;; Group 6: Columnar, Tabular, Wrapping, Generators & from-file
;; =======================================================================
(write-string "--- Group 6: Columnar, Wrapping & Generators ---\n")

(assert-equal "columnar fixed widths"
  (show #f (columnar 5 (displayed "a\nb") " | " 5 (displayed "1\n2\n3")))
  "a     | 1\nb     | 2\n      | 3\n")

(assert-equal "tabular auto widths"
  (show #f (tabular (displayed "a\nbbb") " | " (displayed "1\n2")))
  "a   | 1\nbbb | 2\n")

(assert-equal "columnar infinite line-numbers"
  (show #f (columnar 3 'infinite (line-numbers 1) " " (displayed "a\nb")))
  "1   a\n2   b\n")

(assert-equal "wrapped paragraph"
  (show #f (with ((width 9)) (wrapped "one two three four")))
  "one two\nthree\nfour\n")

(assert-equal "wrapped/list"
  (show #f (with ((width 9)) (wrapped/list '("one" "two" "three" "four"))))
  "one two\nthree\nfour\n")

(assert-equal "wrapped/char"
  (show #f (with ((width 4)) (wrapped/char "abcdefghi")))
  "abcd\nefgh\ni\n")

(assert-equal "justified"
  (show #f (with ((width 12)) (justified "one two three four")))
  "one      two\nthree four\n")

(let ((s "ab\ncd"))
  (let ((i 0) (n (string-length s)))
    (let ((g (string->line-generator
               (lambda ()
                 (if (< i n)
                     (let ((c (string (string-ref s i))))
                       (set! i (+ i 1))
                       c)
                     (eof-object))))))
      (assert-equal "string->line-generator 1" (g) "ab")
      (assert-equal "string->line-generator 2" (g) "cd")
      (assert-true "string->line-generator eof" (eof-object? (g))))))

(assert-equal "call-with-output-generator"
  (show #f (call-with-output-generator (each "x" "\n" "y")
             (lambda (g)
               (let ((a (g)) (b (g)) (c (g)) (d (g)))
                 (each a b c (if (eof-object? d) "!" "?")))) ))
  "x\ny!")

(assert-equal "call-with-output-generators"
  (show #f (call-with-output-generators (list (displayed "L1") (displayed "R1"))
             (lambda (gs)
               (each ((car gs)) ":" ((cadr gs))))))
  "L1:R1")

(assert-equal "show-columns"
  (let ((g1 (let ((xs '("p" "q"))) (lambda () (if (null? xs) (eof-object) (let ((v (car xs))) (set! xs (cdr xs)) v)))))
        (g2 (let ((xs '("1" "2"))) (lambda () (if (null? xs) (eof-object) (let ((v (car xs))) (set! xs (cdr xs)) v))))))
    (show #f (show-columns 3 g1 " " 3 g2)))
  "p   1\nq   2\n")

(let ((tmp "build/test_srfi_159_tmp.txt"))
  (with-output-to-file tmp (lambda () (write-string "line1\nline2\n")))
  (assert-equal "from-file" (show #f (from-file tmp)) "line1\nline2\n")
  (assert-equal "from-file inside limited columnar closes cleanly"
    (show #f (columnar 5 'infinite (from-file tmp) " | " 3 (displayed "x")))
    "line1 | x\n"))

;; =======================================================================
;; Group 7: Unicode Width & Security Guards (CWE-20/22/400)
;; =======================================================================
(write-string "--- Group 7: Unicode Width & CWE Guard Checks ---\n")

(assert-equal "unicode-terminal-width CJK+ASCII" (unicode-terminal-width "あa") 3)
(assert-equal "unicode-terminal-width combining mark" (unicode-terminal-width "a\x0301;b") 2)
(assert-equal "as-unicode padded" (show #f (as-unicode (padded 6 "あい"))) "  あい")

(assert-error "show invalid dest fails closed" (lambda () (show 123 "x")))
(assert-error "numeric invalid radix fails closed" (lambda () (show #f (numeric 10 99))))
(assert-error "numeric negative precision fails closed" (lambda () (show #f (numeric 10 10 -1))))
(assert-error "padded negative width fails closed" (lambda () (show #f (padded -1 "x"))))
(assert-error "padded CWE-400 excessive width fails closed" (lambda () (show #f (padded 2000000 "x"))))
(assert-error "from-file empty path fails closed" (lambda () (show #f (from-file ""))))
(assert-error "from-file nonexistent path fails closed" (lambda () (show #f (from-file "build/__nonexistent_srfi_159_file__.txt"))))

(let ((fails (test-runner-fail-count (test-runner-get))))
  (test-end "srfi-159")
  (if (> fails 0)
      (exit 1)))
