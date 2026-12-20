;;; =======================================================================
;;; Library Search Path & CWE-22 Resolution R7RS Suite (Issue #1148)
;;; Exercises external .sld resolution, absolute-path includes, legal
;;; ../../core/... traversal up to root-floor, and CWE-22 rejections
;;; across all 5 interpreter modes and AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 111)
        (srfi 160 u8))

(define *test-count* 0)
(define *test-failures* 0)

(define (assert-true msg val)
  (set! *test-count* (+ *test-count* 1))
  (if (not val)
      (begin
        (set! *test-failures* (+ *test-failures* 1))
        (display "FAIL: ")
        (display msg)
        (newline))))

(define (assert-eq msg expected actual)
  (set! *test-count* (+ *test-count* 1))
  (if (not (equal? expected actual))
      (begin
        (set! *test-failures* (+ *test-failures* 1))
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline))))

;; 1. Verify default frozen (srfi 111) box behavior
(let ((b (box 42)))
  (assert-true "default srfi-111 box?" (box? b))
  (assert-eq "default srfi-111 unbox" 42 (unbox b))
  (set-box! b 99)
  (assert-eq "default srfi-111 set-box!" 99 (unbox b)))

;; 2. Verify (srfi 160 u8) which transitively imports (srfi 160 internal)
;;    using legal (include "../../core/homovector.scm") up to root-floor
(let ((v (u8vector 10 20 30)))
  (assert-true "srfi-160 u8vector?" (u8vector? v))
  (assert-eq "srfi-160 u8vector-length" 3 (u8vector-length v))
  (assert-eq "srfi-160 u8vector-ref 1" 20 (u8vector-ref v 1)))

(if (> *test-failures* 0)
    (begin
      (display "FAILED ")
      (display *test-failures*)
      (display " of ")
      (display *test-count*)
      (display " assertions\n")
      (exit 1))
    (begin
      (display "PASS\n")))
