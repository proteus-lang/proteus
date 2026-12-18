;;; =======================================================================
;;; Proteus Test Suite: SRFI 144 Flonums & (scheme flonum)
;;; Conforms to R7RS-large Tangerine Edition & SRFI 144 (all 123 symbols)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(test-begin "srfi-144")

(define-syntax assert-equal
  (syntax-rules ()
    ((assert-equal name actual expected)
     (test-equal name expected actual))))

(define-syntax assert-true
  (syntax-rules ()
    ((assert-true name expr)
     (test-assert name expr))))

(define-syntax assert-false
  (syntax-rules ()
    ((assert-false name expr)
     (test-assert name (not expr)))))

(define-syntax assert-close
  (syntax-rules ()
    ((assert-close name actual expected tol)
     (let ((a actual)
           (e expected)
           (t tol))
       (test-assert name (and (flonum? a)
                              (flfinite? a)
                              (fl<=? (flabsdiff a e) t)))))))

(define (assert-error name thunk)
  (let ((caught #f))
    (guard (exn (else (set! caught #t)))
      (thunk))
    (test-assert name caught)))

(define fl_0 (flonum 0))
(define fl_neg0 (fl- fl_0))
(define fl_1 (flonum 1))
(define fl_2 (flonum 2))
(define fl_3 (flonum 3))
(define fl_4 (flonum 4))
(define fl_neg1 (flonum -1))
(define fl_neg2 (flonum -2))
(define fl_ninf (fl/ fl_neg1 fl_0))
(define fl_pinf (fl/ fl_1 fl_0))
(define fl_nan (fl/ fl_0 fl_0))

;; =======================================================================
;; Group 1: Mathematical & Implementation Constants (39 + 6 = 45)
;; =======================================================================
(write-string "--- Group 1: Mathematical & Implementation Constants ---\n")

(assert-true "all 39 math constants are flonums"
  (and (flonum? fl-e) (flonum? fl-1/e) (flonum? fl-e-2) (flonum? fl-e-pi/4)
       (flonum? fl-log2-e) (flonum? fl-log10-e) (flonum? fl-log-2) (flonum? fl-1/log-2)
       (flonum? fl-log-3) (flonum? fl-log-pi) (flonum? fl-log-10) (flonum? fl-1/log-10)
       (flonum? fl-pi) (flonum? fl-1/pi) (flonum? fl-2pi) (flonum? fl-pi/2)
       (flonum? fl-pi/4) (flonum? fl-pi-squared) (flonum? fl-degree) (flonum? fl-2/pi)
       (flonum? fl-2/sqrt-pi) (flonum? fl-sqrt-2) (flonum? fl-sqrt-3) (flonum? fl-sqrt-5)
       (flonum? fl-sqrt-10) (flonum? fl-1/sqrt-2) (flonum? fl-cbrt-2) (flonum? fl-cbrt-3)
       (flonum? fl-4thrt-2) (flonum? fl-phi) (flonum? fl-log-phi) (flonum? fl-1/log-phi)
       (flonum? fl-euler) (flonum? fl-e-euler) (flonum? fl-sin-1) (flonum? fl-cos-1)
       (flonum? fl-gamma-1/2) (flonum? fl-gamma-1/3) (flonum? fl-gamma-2/3)))

(assert-close "fl-e" fl-e (make-flonum 2 718282) (make-flonum 0 2))
(assert-close "fl-1/e" fl-1/e (make-flonum 0 367879) (make-flonum 0 2))
(assert-close "fl-e-2" fl-e-2 (make-flonum 7 389056) (make-flonum 0 2))
(assert-close "fl-e-pi/4" fl-e-pi/4 (make-flonum 2 193280) (make-flonum 0 2))
(assert-close "fl-log2-e" fl-log2-e (make-flonum 1 442695) (make-flonum 0 2))
(assert-close "fl-log10-e" fl-log10-e (make-flonum 0 434294) (make-flonum 0 2))
(assert-close "fl-log-2" fl-log-2 (make-flonum 0 693147) (make-flonum 0 2))
(assert-close "fl-1/log-2" fl-1/log-2 (make-flonum 1 442695) (make-flonum 0 2))
(assert-close "fl-log-3" fl-log-3 (make-flonum 1 98612) (make-flonum 0 2))
(assert-close "fl-log-pi" fl-log-pi (make-flonum 1 144730) (make-flonum 0 2))
(assert-close "fl-log-10" fl-log-10 (make-flonum 2 302585) (make-flonum 0 2))
(assert-close "fl-1/log-10" fl-1/log-10 (make-flonum 0 434294) (make-flonum 0 2))
(assert-close "fl-pi" fl-pi (make-flonum 3 141593) (make-flonum 0 2))
(assert-close "fl-1/pi" fl-1/pi (make-flonum 0 318310) (make-flonum 0 2))
(assert-close "fl-2pi" fl-2pi (make-flonum 6 283185) (make-flonum 0 2))
(assert-close "fl-pi/2" fl-pi/2 (make-flonum 1 570796) (make-flonum 0 2))
(assert-close "fl-pi/4" fl-pi/4 (make-flonum 0 785398) (make-flonum 0 2))
(assert-close "fl-pi-squared" fl-pi-squared (make-flonum 9 869604) (make-flonum 0 2))
(assert-close "fl-degree" fl-degree (make-flonum 0 17453) (make-flonum 0 2))
(assert-close "fl-2/pi" fl-2/pi (make-flonum 0 636620) (make-flonum 0 2))
(assert-close "fl-2/sqrt-pi" fl-2/sqrt-pi (make-flonum 1 128379) (make-flonum 0 2))
(assert-close "fl-sqrt-2" fl-sqrt-2 (make-flonum 1 414214) (make-flonum 0 2))
(assert-close "fl-sqrt-3" fl-sqrt-3 (make-flonum 1 732051) (make-flonum 0 2))
(assert-close "fl-sqrt-5" fl-sqrt-5 (make-flonum 2 236068) (make-flonum 0 2))
(assert-close "fl-sqrt-10" fl-sqrt-10 (make-flonum 3 162278) (make-flonum 0 2))
(assert-close "fl-1/sqrt-2" fl-1/sqrt-2 (make-flonum 0 707107) (make-flonum 0 2))
(assert-close "fl-cbrt-2" fl-cbrt-2 (make-flonum 1 259921) (make-flonum 0 2))
(assert-close "fl-cbrt-3" fl-cbrt-3 (make-flonum 1 442250) (make-flonum 0 2))
(assert-close "fl-4thrt-2" fl-4thrt-2 (make-flonum 1 189207) (make-flonum 0 2))
(assert-close "fl-phi" fl-phi (make-flonum 1 618034) (make-flonum 0 2))
(assert-close "fl-log-phi" fl-log-phi (make-flonum 0 481212) (make-flonum 0 2))
(assert-close "fl-1/log-phi" fl-1/log-phi (make-flonum 2 78087) (make-flonum 0 2))
(assert-close "fl-euler" fl-euler (make-flonum 0 577216) (make-flonum 0 2))
(assert-close "fl-e-euler" fl-e-euler (make-flonum 1 781072) (make-flonum 0 2))
(assert-close "fl-sin-1" fl-sin-1 (make-flonum 0 841471) (make-flonum 0 2))
(assert-close "fl-cos-1" fl-cos-1 (make-flonum 0 540302) (make-flonum 0 2))
(assert-close "fl-gamma-1/2" fl-gamma-1/2 (make-flonum 1 772454) (make-flonum 0 2))
(assert-close "fl-gamma-1/3" fl-gamma-1/3 (make-flonum 2 678939) (make-flonum 0 2))
(assert-close "fl-gamma-2/3" fl-gamma-2/3 (make-flonum 1 354118) (make-flonum 0 2))

(assert-true "fl-greatest is finite positive flonum" (and (flonum? fl-greatest) (flfinite? fl-greatest) (flpositive? fl-greatest)))
(assert-true "fl-least is finite positive flonum" (and (flonum? fl-least) (flfinite? fl-least) (flpositive? fl-least)))
(assert-true "fl-epsilon is finite positive flonum" (and (flonum? fl-epsilon) (flfinite? fl-epsilon) (flpositive? fl-epsilon)))
(assert-true "fl-fast-fl+* is boolean" (boolean? fl-fast-fl+*))
(assert-true "fl-integer-exponent-zero is negative integer" (and (integer? fl-integer-exponent-zero) (negative? fl-integer-exponent-zero)))
(assert-true "fl-integer-exponent-nan is negative integer" (and (integer? fl-integer-exponent-nan) (negative? fl-integer-exponent-nan)))

;; =======================================================================
;; Group 2: Constructors & Accessors
;; =======================================================================
(write-string "--- Group 2: Constructors & Accessors ---\n")

(assert-true "flonum integer" (fl=? (flonum 5) (make-flonum 5 0)))
(assert-true "flonum rational" (fl=? (flonum 3/4) (make-flonum 0 750000)))
(assert-true "flonum passthrough" (fl=? (flonum fl_neg2) fl_neg2))
(assert-true "srfi144-make-flonum positive shift" (fl=? (srfi144-make-flonum (make-flonum 1 500000) 3) (flonum 12)))
(assert-true "srfi144-make-flonum negative shift" (fl=? (srfi144-make-flonum (flonum 6) -2) (make-flonum 1 500000)))
(assert-true "srfi144-make-flonum preserves -0.0" (eqv? (flsign-bit (srfi144-make-flonum fl_neg0 10)) 1))
(assert-true "srfi144-make-flonum extreme overflow -> +inf.0" (flinfinite? (srfi144-make-flonum fl_1 5000)))
(assert-true "srfi144-make-flonum extreme underflow -> +0.0" (flzero? (srfi144-make-flonum fl_1 -5000)))
(assert-true "srfi144-make-flonum preserves NaN" (flnan? (srfi144-make-flonum fl_nan 3)))

(assert-true "fladjacent up" (fl>? (fladjacent fl_1 fl_2) fl_1))
(assert-true "fladjacent down" (fl<? (fladjacent fl_1 fl_0) fl_1))
(assert-true "fladjacent equal returns x" (fl=? (fladjacent fl_1 fl_1) fl_1))
(assert-true "fladjacent nan" (flnan? (fladjacent fl_nan fl_1)))

(assert-true "flcopysign + to -" (fl=? (flcopysign fl_3 fl_neg2) (flonum -3)))
(assert-true "flcopysign - to +" (fl=? (flcopysign (flonum -3) fl_2) fl_3))
(assert-equal "flcopysign 0 to -0.0 sign-bit" (flsign-bit (flcopysign fl_0 fl_neg0)) 1)
(assert-equal "flcopysign -0.0 to +0.0 sign-bit" (flsign-bit (flcopysign fl_neg0 fl_0)) 0)

(call-with-values
  (lambda () (flinteger-fraction (make-flonum 3 250000)))
  (lambda (i f)
    (assert-true "flinteger-fraction + int" (fl=? i fl_3))
    (assert-true "flinteger-fraction + frac" (fl=? f (make-flonum 0 250000)))))
(call-with-values
  (lambda () (flinteger-fraction (make-flonum -3 -250000)))
  (lambda (i f)
    (assert-true "flinteger-fraction - int" (fl=? i (flonum -3)))
    (assert-true "flinteger-fraction - frac" (fl=? f (make-flonum 0 -250000)))))

(assert-true "flexponent 8.0 = 3.0" (fl=? (flexponent (flonum 8)) fl_3))
(assert-true "flexponent 0.5 = -1.0" (fl=? (flexponent (flonum 1/2)) fl_neg1))
(assert-true "flexponent 0.0 = -inf.0" (fl=? (flexponent fl_0) fl_ninf))
(assert-equal "flinteger-exponent 8.0 = 3" (flinteger-exponent (flonum 8)) 3)
(assert-equal "flinteger-exponent 0.0" (flinteger-exponent fl_0) fl-integer-exponent-zero)
(assert-equal "flinteger-exponent +nan.0" (flinteger-exponent fl_nan) fl-integer-exponent-nan)
(assert-true "flinteger-exponent +inf.0 > 0" (> (flinteger-exponent fl_pinf) 0))

(call-with-values
  (lambda () (flnormalized-fraction-exponent (make-flonum 1 500000)))
  (lambda (m e)
    (assert-true "flnorm 1.5 mantissa" (fl=? m (make-flonum 0 750000)))
    (assert-equal "flnorm 1.5 exp" e 1)))
(call-with-values
  (lambda () (flnormalized-fraction-exponent (flonum -3)))
  (lambda (m e)
    (assert-true "flnorm -3 mantissa" (fl=? m (make-flonum 0 -750000)))
    (assert-equal "flnorm -3 exp" e 2)))
(call-with-values
  (lambda () (flnormalized-fraction-exponent fl_neg0))
  (lambda (m e)
    (assert-equal "flnorm -0.0 sign" (flsign-bit m) 1)
    (assert-equal "flnorm -0.0 exp" e 0)))

(assert-equal "flsign-bit +" (flsign-bit fl_1) 0)
(assert-equal "flsign-bit -" (flsign-bit fl_neg1) 1)
(assert-equal "flsign-bit +0" (flsign-bit fl_0) 0)
(assert-equal "flsign-bit -0" (flsign-bit fl_neg0) 1)
(assert-equal "flsign-bit -inf" (flsign-bit fl_ninf) 1)

;; =======================================================================
;; Group 3: Predicates (18 procedures)
;; =======================================================================
(write-string "--- Group 3: Predicates ---\n")

(assert-true "flonum? fl" (flonum? fl_1))
(assert-false "flonum? int" (flonum? 1))
(assert-true "fl=? multi" (fl=? fl_1 fl_1 (flonum 1)))
(assert-false "fl=? nan" (fl=? fl_nan fl_nan))
(assert-true "fl=? +0 and -0" (fl=? fl_0 fl_neg0))
(assert-true "fl<? chain" (fl<? fl_neg2 fl_neg1 fl_0 fl_1 fl_2))
(assert-false "fl<? eq" (fl<? fl_1 fl_1))
(assert-true "fl>? chain" (fl>? fl_2 fl_1 fl_0 fl_neg1 fl_neg2))
(assert-true "fl<=? chain" (fl<=? fl_neg1 fl_0 fl_0 fl_1))
(assert-true "fl>=? chain" (fl>=? fl_1 fl_0 fl_0 fl_neg1))
(assert-true "flunordered? with nan" (flunordered? fl_1 fl_nan))
(assert-false "flunordered? finite" (flunordered? fl_1 fl_2))

(assert-true "flinteger? 3.0" (flinteger? fl_3))
(assert-false "flinteger? 3.5" (flinteger? (make-flonum 3 500000)))
(assert-false "flinteger? +inf" (flinteger? fl_pinf))
(assert-false "flinteger? nan" (flinteger? fl_nan))

(assert-true "flzero? 0.0" (flzero? fl_0))
(assert-true "flzero? -0.0" (flzero? fl_neg0))
(assert-false "flzero? 1.0" (flzero? fl_1))
(assert-true "flpositive? 1.0" (flpositive? fl_1))
(assert-false "flpositive? -0.0" (flpositive? fl_neg0))
(assert-true "flnegative? -1.0" (flnegative? fl_neg1))
(assert-false "flnegative? -0.0" (flnegative? fl_neg0))
(assert-true "flodd? 3.0" (flodd? fl_3))
(assert-false "flodd? 4.0" (flodd? fl_4))
(assert-true "fleven? 4.0" (fleven? fl_4))
(assert-true "fleven? -0.0" (fleven? fl_neg0))
(assert-true "flfinite? 1.0" (flfinite? fl_1))
(assert-false "flfinite? +inf" (flfinite? fl_pinf))
(assert-false "flfinite? nan" (flfinite? fl_nan))
(assert-true "flinfinite? -inf" (flinfinite? fl_ninf))
(assert-false "flinfinite? 1.0" (flinfinite? fl_1))
(assert-true "flnan? nan" (flnan? fl_nan))
(assert-false "flnan? 1.0" (flnan? fl_1))
(assert-true "flnormalized? 1.0" (flnormalized? fl_1))
(assert-false "flnormalized? 0.0" (flnormalized? fl_0))
(assert-false "fldenormalized? fl-least" (fldenormalized? fl-least))
(assert-false "fldenormalized? 1.0" (fldenormalized? fl_1))

;; =======================================================================
;; Group 4: Arithmetic & Rounding (17 procedures)
;; =======================================================================
(write-string "--- Group 4: Arithmetic & Rounding ---\n")

(assert-true "flmax 0 args = -inf" (fl=? (flmax) fl_ninf))
(assert-true "flmin 0 args = +inf" (fl=? (flmin) fl_pinf))
(assert-true "flmax multi" (fl=? (flmax fl_neg1 fl_3 fl_2) fl_3))
(assert-true "flmin multi" (fl=? (flmin fl_neg1 fl_3 fl_neg2) fl_neg2))
(assert-true "flmax nan" (flnan? (flmax fl_1 fl_nan fl_2)))
(assert-true "flmin nan" (flnan? (flmin fl_1 fl_nan fl_2)))

(assert-true "fl+ 0 args = 0.0" (fl=? (fl+) fl_0))
(assert-true "fl* 0 args = 1.0" (fl=? (fl*) fl_1))
(assert-true "fl+ multi" (fl=? (fl+ fl_1 fl_2 fl_3) (flonum 6)))
(assert-true "fl* multi" (fl=? (fl* fl_2 fl_3 fl_4) (flonum 24)))
(assert-true "fl+* fused" (fl=? (fl+* fl_2 fl_3 fl_4) (flonum 10)))
(assert-true "fl- unary" (fl=? (fl- fl_3) (flonum -3)))
(assert-true "fl- multi" (fl=? (fl- (flonum 10) fl_3 fl_2) (flonum 5)))
(assert-true "fl/ recip" (fl=? (fl/ fl_4) (make-flonum 0 250000)))
(assert-true "fl/ multi" (fl=? (fl/ (flonum 24) fl_3 fl_2) fl_4))
(assert-true "fl/ zero -> +inf" (fl=? (fl/ fl_1 fl_0) fl_pinf))

(assert-true "flabs -3" (fl=? (flabs (flonum -3)) fl_3))
(assert-true "flabsdiff 2 5" (fl=? (flabsdiff fl_2 (flonum 5)) fl_3))
(assert-true "flposdiff 5 2" (fl=? (flposdiff (flonum 5) fl_2) fl_3))
(assert-true "flposdiff 2 5" (fl=? (flposdiff fl_2 (flonum 5)) fl_0))
(assert-true "flsgn -5" (fl=? (flsgn (flonum -5)) fl_neg1))
(assert-true "flsgn +0.0" (fl=? (flsgn fl_0) fl_1))
(assert-equal "flsgn -0.0 sign-bit" (flsign-bit (flsgn fl_neg0)) 1)

(assert-true "flnumerator 0.75" (fl=? (flnumerator (make-flonum 0 750000)) fl_3))
(assert-true "fldenominator 0.75" (fl=? (fldenominator (make-flonum 0 750000)) fl_4))
(assert-true "flnumerator 0.0" (fl=? (flnumerator fl_0) fl_0))
(assert-true "fldenominator 0.0" (fl=? (fldenominator fl_0) fl_1))
(assert-true "fldenominator +inf.0" (fl=? (fldenominator fl_pinf) fl_1))

(assert-true "flfloor -2.3" (fl=? (flfloor (make-flonum -2 -300000)) (flonum -3)))
(assert-true "flceiling -2.3" (fl=? (flceiling (make-flonum -2 -300000)) fl_neg2))
(assert-true "fltruncate -2.3" (fl=? (fltruncate (make-flonum -2 -300000)) fl_neg2))
(assert-true "flround 2.5 even" (fl=? (flround (make-flonum 2 500000)) fl_2))
(assert-true "flround 3.5 even" (fl=? (flround (make-flonum 3 500000)) fl_4))
(assert-true "flround -2.5 even" (fl=? (flround (make-flonum -2 -500000)) fl_neg2))

;; =======================================================================
;; Group 5: Exponents & Logarithms (13 procedures)
;; =======================================================================
(write-string "--- Group 5: Exponents & Logarithms ---\n")

(assert-close "flexp 1.0" (flexp fl_1) fl-e (make-flonum 0 5))
(assert-true "flexp 0.0" (fl=? (flexp fl_0) fl_1))
(assert-close "flexp2 3.5" (flexp2 (make-flonum 3 500000)) (make-flonum 11 313708) (make-flonum 0 5))
(assert-close "flexp-1 0.1" (flexp-1 (make-flonum 0 100000)) (make-flonum 0 105171) (make-flonum 0 5))
(assert-true "flsquare -4" (fl=? (flsquare (flonum -4)) (flonum 16)))
(assert-close "flsqrt 2" (flsqrt fl_2) fl-sqrt-2 (make-flonum 0 5))
(assert-true "flsqrt -1 -> nan" (flnan? (flsqrt fl_neg1)))
(assert-close "flcbrt -27" (flcbrt (flonum -27)) (flonum -3) (make-flonum 0 5))
(assert-close "flhypot 3 4" (flhypot fl_3 fl_4) (flonum 5) (make-flonum 0 5))
(assert-close "flexpt 2 0.5" (flexpt fl_2 (make-flonum 0 500000)) fl-sqrt-2 (make-flonum 0 10))
(assert-close "flexpt -2 3" (flexpt fl_neg2 fl_3) (flonum -8) (make-flonum 0 5))
(assert-close "fllog e" (fllog fl-e) fl_1 (make-flonum 0 5))
(assert-close "fllog1+ 1" (fllog1+ fl_1) fl-log-2 (make-flonum 0 5))
(assert-close "fllog2 8" (fllog2 (flonum 8)) fl_3 (make-flonum 0 5))
(assert-close "fllog10 1000" (fllog10 (flonum 1000)) fl_3 (make-flonum 0 5))
(assert-close "make-fllog-base 3 of 81" ((make-fllog-base fl_3) (flonum 81)) fl_4 (make-flonum 0 10))

;; =======================================================================
;; Group 6: Trigonometric & Hyperbolic (12 procedures)
;; =======================================================================
(write-string "--- Group 6: Trigonometric & Hyperbolic ---\n")

(assert-close "flsin 1" (flsin fl_1) fl-sin-1 (make-flonum 0 5))
(assert-close "flcos 1" (flcos fl_1) fl-cos-1 (make-flonum 0 5))
(assert-close "fltan pi/4" (fltan fl-pi/4) fl_1 (make-flonum 0 10))
(assert-close "flasin 0.5" (flasin (make-flonum 0 500000)) (make-flonum 0 523599) (make-flonum 0 10))
(assert-close "flacos 0.5" (flacos (make-flonum 0 500000)) (make-flonum 1 47198) (make-flonum 0 10))
(assert-close "flatan 1" (flatan fl_1) fl-pi/4 (make-flonum 0 10))
(assert-close "flatan 1 -1" (flatan fl_1 fl_neg1) (make-flonum 2 356194) (make-flonum 0 20))
(assert-close "flsinh 1" (flsinh fl_1) (make-flonum 1 175201) (make-flonum 0 10))
(assert-close "flcosh 1" (flcosh fl_1) (make-flonum 1 543081) (make-flonum 0 10))
(assert-close "fltanh 1" (fltanh fl_1) (make-flonum 0 761594) (make-flonum 0 10))
(assert-close "flasinh 1" (flasinh fl_1) (make-flonum 0 881374) (make-flonum 0 10))
(assert-close "flacosh 2" (flacosh fl_2) (make-flonum 1 316958) (make-flonum 0 10))
(assert-close "flatanh 0.5" (flatanh (make-flonum 0 500000)) (make-flonum 0 549306) (make-flonum 0 10))

;; =======================================================================
;; Group 7: Integer Division & Special Functions (9 procedures)
;; =======================================================================
(write-string "--- Group 7: Integer Division & Special Functions ---\n")

(assert-true "flquotient 7 2" (fl=? (flquotient (flonum 7) fl_2) fl_3))
(assert-true "flquotient -7 2" (fl=? (flquotient (flonum -7) fl_2) (flonum -3)))
(assert-true "flremainder 7 2" (fl=? (flremainder (flonum 7) fl_2) fl_neg1))
(assert-true "flremainder 5 2" (fl=? (flremainder (flonum 5) fl_2) fl_1))
(assert-true "flremainder -5 2" (fl=? (flremainder (flonum -5) fl_2) fl_neg1))
(call-with-values
  (lambda () (flremquo (flonum 7) fl_2))
  (lambda (r q)
    (assert-true "flremquo 7 2 rem" (fl=? r fl_neg1))
    (assert-equal "flremquo 7 2 quo" q 4)))

(assert-close "flgamma 0.5" (flgamma (make-flonum 0 500000)) fl-gamma-1/2 (make-flonum 0 20))
(assert-close "flgamma 5" (flgamma (flonum 5)) (flonum 24) (make-flonum 0 50))
(assert-close "flgamma -0.5" (flgamma (make-flonum 0 -500000)) (make-flonum -3 -544908) (make-flonum 0 50))
(assert-true "flgamma -1 -> nan" (flnan? (flgamma fl_neg1)))

(call-with-values
  (lambda () (flloggamma (flonum 5)))
  (lambda (lg s)
    (assert-close "flloggamma 5 val" lg (make-flonum 3 178054) (make-flonum 0 50))
    (assert-true "flloggamma 5 sign" (fl=? s fl_1))))
(call-with-values
  (lambda () (flloggamma (make-flonum -1 -500000)))
  (lambda (lg s)
    (assert-close "flloggamma -1.5 val" lg (make-flonum 0 860047) (make-flonum 0 50))
    (assert-true "flloggamma -1.5 sign" (fl=? s fl_1))))
(call-with-values
  (lambda () (flloggamma fl_neg1))
  (lambda (lg s)
    (assert-true "flloggamma -1 val" (fl=? lg fl_pinf))
    (assert-true "flloggamma -1 sign" (fl=? s fl_neg1))))
(call-with-values
  (lambda () (flloggamma fl_neg2))
  (lambda (lg s)
    (assert-true "flloggamma -2 val" (fl=? lg fl_pinf))
    (assert-true "flloggamma -2 sign" (fl=? s fl_1))))

(assert-close "flfirst-bessel 0 1" (flfirst-bessel 0 fl_1) (make-flonum 0 765198) (make-flonum 0 50))
(assert-close "flfirst-bessel 1 2" (flfirst-bessel 1 fl_2) (make-flonum 0 576725) (make-flonum 0 50))
(assert-close "flfirst-bessel 2 3" (flfirst-bessel 2 fl_3) (make-flonum 0 486091) (make-flonum 0 50))
(assert-close "flfirst-bessel -1 1" (flfirst-bessel -1 fl_1) (make-flonum 0 -440051) (make-flonum 0 50))

(assert-close "flsecond-bessel 0 1" (flsecond-bessel 0 fl_1) (make-flonum 0 88257) (make-flonum 0 50))
(assert-close "flsecond-bessel 1 2" (flsecond-bessel 1 fl_2) (make-flonum 0 -107032) (make-flonum 0 50))
(assert-close "flsecond-bessel 2 3" (flsecond-bessel 2 fl_3) (make-flonum 0 -160400) (make-flonum 0 50))
(assert-close "flsecond-bessel -1 1" (flsecond-bessel -1 fl_1) (make-flonum 0 781213) (make-flonum 0 50))

(assert-close "flerf 1" (flerf fl_1) (make-flonum 0 842701) (make-flonum 0 50))
(assert-close "flerf -1" (flerf fl_neg1) (make-flonum 0 -842701) (make-flonum 0 50))
(assert-close "flerfc 1" (flerfc fl_1) (make-flonum 0 157299) (make-flonum 0 50))
(assert-close "flerfc 4" (flerfc fl_4) fl-least (make-flonum 0 50))

;; =======================================================================
;; Group 8: Validation & CWE Guard Checks
;; =======================================================================
(write-string "--- Group 8: Validation & CWE Guard Checks ---\n")

(assert-error "fl=? non-flonum fails closed" (lambda () (fl=? 1 fl_1)))
(assert-error "flodd? non-integer flonum fails closed" (lambda () (flodd? (make-flonum 1 500000))))
(assert-error "fleven? +inf fails closed" (lambda () (fleven? fl_pinf)))
(assert-error "srfi144-make-flonum non-integer n fails closed" (lambda () (srfi144-make-flonum fl_1 fl_2)))
(assert-error "flfirst-bessel non-integer n fails closed" (lambda () (flfirst-bessel 1.5 fl_1)))
(assert-error "flonum non-real fails closed" (lambda () (flonum "1.5")))
(assert-true "make-fllog-base 1.0 of 2.0 -> +inf.0"
  (fl=? ((make-fllog-base fl_1) fl_2) fl_pinf))
(assert-true "make-fllog-base 1.0 of 1.0 -> +nan.0"
  (flnan? ((make-fllog-base fl_1) fl_1)))

(let ((fails (test-runner-fail-count (test-runner-get))))
  (test-end "srfi-144")
  (if (> fails 0)
      (exit 1)))
