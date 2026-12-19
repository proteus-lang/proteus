;;; =======================================================================
;;; Proteus Standard Library: SRFI 159 / (scheme show color)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 159 (10 color identifiers)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §6.13 Combinator Formatting: ANSI Color & Text Attribute Combinators

(define (%show-sgr-code code)
  (string-append "\x1b;[" (string-append code "m")))

(define (%show-emit-active-sgr color bold underline)
  (let ((reset (%show-sgr-code "0"))
        (c-sgr (if color (%show-sgr-code color) ""))
        (b-sgr (if bold (%show-sgr-code "1") ""))
        (u-sgr (if underline (%show-sgr-code "4") "")))
    (if (and (not color) (not bold) (not underline))
        reset
        (string-append reset (string-append c-sgr (string-append b-sgr u-sgr))))))

(define (%show-with-color fg-code fmts)
  (fn ((prev-color color) (prev-bold bold) (prev-underline underline))
    (each
      (displayed (%show-sgr-code fg-code))
      (with ((color fg-code)) (each-in-list fmts))
      (displayed
        (if (and (not prev-color) (not prev-bold) (not prev-underline))
            (%show-sgr-code "0")
            (if prev-color
                (%show-sgr-code prev-color)
                (%show-emit-active-sgr #f prev-bold prev-underline)))))))

(define (%show-with-attr attr-key sgr-code fmts)
  (fn ((prev-color color) (prev-bold bold) (prev-underline underline))
    (let ((outer? (and (not prev-color) (not prev-bold) (not prev-underline))))
      (each
        (displayed (%show-sgr-code sgr-code))
        (if (eq? attr-key 'bold)
            (with ((bold #t)) (each-in-list fmts))
            (with ((underline #t)) (each-in-list fmts)))
        (displayed
          (if outer?
              (%show-sgr-code "0")
              (%show-emit-active-sgr prev-color prev-bold prev-underline)))))))

(define (as-black . fmts)     (%show-with-color "30" fmts))
(define (as-red . fmts)       (%show-with-color "31" fmts))
(define (as-green . fmts)     (%show-with-color "32" fmts))
(define (as-yellow . fmts)    (%show-with-color "33" fmts))
(define (as-blue . fmts)      (%show-with-color "34" fmts))
(define (as-magenta . fmts)   (%show-with-color "35" fmts))
(define (as-cyan . fmts)      (%show-with-color "36" fmts))
(define (as-white . fmts)     (%show-with-color "37" fmts))
(define (as-bold . fmts)      (%show-with-attr 'bold "1" fmts))
(define (as-underline . fmts) (%show-with-attr 'underline "4" fmts))
