;;; =======================================================================
;;; Proteus Issue #1125 Regression Suite:
;;;   1. socket-recv non-aliasing guarantee on shared scratch buffer (CWE-416)
;;;   2. SRFI-19 two-digit zero/space padding tables & RFC 9110 formatting
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 106)
        (srfi 19))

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

(define (test-socket-recv-non-aliasing)
  (let* ((srv (make-server-socket "0"))
         (port (number->string (socket-local-port srv)))
         (cli (make-client-socket "127.0.0.1" port))
         (peer (socket-accept srv)))
    (socket-send cli (string->utf8 "alpha-1"))
    (let ((r1 (socket-recv peer 4096)))
      (assert-eq "r1 len" 7 (bytevector-length r1))
      (assert-eq "r1 content before r2" "alpha-1" (utf8->string r1))
      (socket-send cli (string->utf8 "beta-2222-override"))
      (let ((r2 (socket-recv peer 4096))
            (r0 (socket-recv peer 0)))
        (assert-eq "r0 empty" 0 (bytevector-length r0))
        (assert-eq "r2 content" "beta-2222-override" (utf8->string r2))
        ;; r1 MUST NOT be aliased to or corrupted by *socket-recv-scratch*
        (assert-eq "r1 preserved after r2" "alpha-1" (utf8->string r1))))
    (socket-close peer)
    (socket-close cli)
    (socket-close srv)))

(define (test-srfi19-two-digit-tables)
  ;; Epoch 0 => Thu, 01 Jan 1970 00:00:00 GMT (covers 0, 1, 00 padding)
  (let ((d0 (time-utc->date (make-time time-utc 0 0) 0)))
    (assert-eq "epoch 0 RFC9110"
               "Thu, 01 Jan 1970 00:00:00 GMT"
               (date->string d0 "~a, ~d ~b ~Y ~H:~M:~S GMT"))
    (assert-eq "epoch 0 space-day"
               " 1/01"
               (date->string d0 "~e/~m")))
  ;; Single-digit day/month/hour/min/sec + double-digit values
  ;; 2023-11-14 22:13:20 UTC = 1700000000
  (let ((d1 (time-utc->date (make-time time-utc 0 1700000000) 0)))
    (assert-eq "1700000000 RFC9110"
               "Tue, 14 Nov 2023 22:13:20 GMT"
               (date->string d1 "~a, ~d ~b ~Y ~H:~M:~S GMT")))
  ;; Verify date 2026-01-05 03:07:09 UTC via make-date (nanosec sec min hr day mon year tz)
  (let ((d2 (make-date 0 9 7 3 5 1 2026 0)))
    (assert-eq "padded ISO"
               "2026-01-05 03:07:09 |  5"
               (date->string d2 "~Y-~m-~d ~H:~M:~S | ~e"))))

(test-socket-recv-non-aliasing)
(test-srfi19-two-digit-tables)
(display "PASS")
(newline)
