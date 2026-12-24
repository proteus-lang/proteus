;;; =======================================================================
;;; Proteus R7RS §4.2.1 / §6.14 SRFI Feature Identifiers Test (Issue #1217)
;;; Portable R7RS test verifying 21 new SRFI identifiers in both
;;; compile-time cond-expand and runtime (features).
;;; =======================================================================
(import (scheme base)
        (scheme write)
        (scheme process-context))

(define *fail-count* 0)
(define *pass-count* 0)

(define (check-eq name expected actual)
  (if (equal? expected actual)
      (set! *pass-count* (+ *pass-count* 1))
      (begin
        (set! *fail-count* (+ *fail-count* 1))
        (display "FAIL: ")
        (display name)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

(define *new-srfis*
  '(srfi-35 srfi-88 srfi-89 srfi-139 srfi-166 srfi-178 srfi-179
    srfi-188 srfi-190 srfi-196 srfi-209 srfi-210 srfi-212
    srfi-213 srfi-216 srfi-217 srfi-222 srfi-223 srfi-224
    srfi-225 srfi-228))

(let ((feats (features)))
  (let loop ((xs *new-srfis*))
    (if (null? xs)
        #t
        (let ((s (car xs)))
          (check-eq (string-append "features:" (symbol->string s))
                    #t (if (memq s feats) #t #f))
          (loop (cdr xs)))))
  (check-eq "features:srfi-9999-absent" #f (if (memq 'srfi-9999 feats) #t #f)))

(check-eq "ce:srfi-35"  #t (cond-expand (srfi-35 #t) (else #f)))
(check-eq "ce:srfi-88"  #t (cond-expand (srfi-88 #t) (else #f)))
(check-eq "ce:srfi-89"  #t (cond-expand (srfi-89 #t) (else #f)))
(check-eq "ce:srfi-139" #t (cond-expand (srfi-139 #t) (else #f)))
(check-eq "ce:srfi-166" #t (cond-expand (srfi-166 #t) (else #f)))
(check-eq "ce:srfi-178" #t (cond-expand (srfi-178 #t) (else #f)))
(check-eq "ce:srfi-179" #t (cond-expand (srfi-179 #t) (else #f)))
(check-eq "ce:srfi-188" #t (cond-expand (srfi-188 #t) (else #f)))
(check-eq "ce:srfi-190" #t (cond-expand (srfi-190 #t) (else #f)))
(check-eq "ce:srfi-196" #t (cond-expand (srfi-196 #t) (else #f)))
(check-eq "ce:srfi-209" #t (cond-expand (srfi-209 #t) (else #f)))
(check-eq "ce:srfi-210" #t (cond-expand (srfi-210 #t) (else #f)))
(check-eq "ce:srfi-212" #t (cond-expand (srfi-212 #t) (else #f)))
(check-eq "ce:srfi-213" #t (cond-expand (srfi-213 #t) (else #f)))
(check-eq "ce:srfi-216" #t (cond-expand (srfi-216 #t) (else #f)))
(check-eq "ce:srfi-217" #t (cond-expand (srfi-217 #t) (else #f)))
(check-eq "ce:srfi-222" #t (cond-expand (srfi-222 #t) (else #f)))
(check-eq "ce:srfi-223" #t (cond-expand (srfi-223 #t) (else #f)))
(check-eq "ce:srfi-224" #t (cond-expand (srfi-224 #t) (else #f)))
(check-eq "ce:srfi-225" #t (cond-expand (srfi-225 #t) (else #f)))
(check-eq "ce:srfi-228" #t (cond-expand (srfi-228 #t) (else #f)))
(check-eq "ce:all-21-and" #t
          (cond-expand
            ((and srfi-35 srfi-88 srfi-89 srfi-139 srfi-166 srfi-178 srfi-179
                  srfi-188 srfi-190 srfi-196 srfi-209 srfi-210 srfi-212
                  srfi-213 srfi-216 srfi-217 srfi-222 srfi-223 srfi-224
                  srfi-225 srfi-228) #t)
            (else #f)))
(check-eq "ce:srfi-9999-absent" #f (cond-expand (srfi-9999 #t) (else #f)))

(display "PASS: ")
(display *pass-count*)
(display " passed, ")
(display *fail-count*)
(display " failed")
(newline)
(if (= *fail-count* 0)
    (exit 0)
    (exit 1))
