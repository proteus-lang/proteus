;;; =======================================================================
;;; Proteus SRFI 19 Test Suite (UTC Time, Date & HTTP IMF-fixdate - #1119)
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 19))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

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

(define (run-srfi-19-tests)
  ;; 1. Time creation, normalization & arithmetic
  (let* ((t1 (make-time time-utc 1500000000 10)) ; normalizes to 11s + 500000000ns
         (t2 (make-time time-utc 500000000 12))
         (dur (time-difference t2 t1))
         (t3 (add-duration t1 dur)))
    (assert-true "time?" (time? t1))
    (assert-eq "norm sec" 11 (time-second t1))
    (assert-eq "norm nsec" 500000000 (time-nanosecond t1))
    (assert-true "time<?" (time<? t1 t2))
    (assert-true "time>? " (time>? t2 t1))
    (assert-eq "diff sec" 1 (time-second dur))
    (assert-true "add-duration eq" (time=? t2 t3)))

  ;; 2. Epoch & Leap-Year Date Conversions
  (let ((d-epoch (time-utc->date (make-time time-utc 0 0) 0)))
    (assert-eq "epoch year" 1970 (date-year d-epoch))
    (assert-eq "epoch month" 1 (date-month d-epoch))
    (assert-eq "epoch day" 1 (date-day d-epoch))
    (assert-eq "epoch wday Thu=4" 4 (date-week-day d-epoch))
    (assert-eq "epoch yday" 1 (date-year-day d-epoch))
    (assert-eq "epoch imf-fixdate"
               "Thu, 01 Jan 1970 00:00:00 GMT"
               (date->string d-epoch "~a, ~d ~b ~Y ~H:~M:~S GMT")))

  ;; Leap day 2024-02-29 (Thu, sec = 1709164800)
  (let ((d-leap (make-date 0 5 4 12 29 2 2024 0)))
    (assert-eq "leap wday Thu=4" 4 (date-week-day d-leap))
    (assert-eq "leap yday" 60 (date-year-day d-leap))
    (let* ((tu (date->time-utc d-leap))
           (d-rt (time-utc->date tu 0)))
      (assert-eq "roundtrip year" 2024 (date-year d-rt))
      (assert-eq "roundtrip month" 2 (date-month d-rt))
      (assert-eq "roundtrip day" 29 (date-day d-rt))
      (assert-eq "roundtrip hour" 12 (date-hour d-rt))
      (assert-eq "iso-8601" "2024-02-29T12:04:05Z"
                 (date->string d-rt "~Y-~m-~dT~H:~M:~SZ"))))

  ;; 3. string->date parsing (IMF-fixdate & ISO-8601) + invalid calendar rejection
  (let ((p1 (string->date "Tue, 15 Dec 2026 09:30:45 GMT" "~a, ~d ~b ~Y ~H:~M:~S GMT"))
        (p2 (string->date "2026-12-15T09:30:45Z" "~Y-~m-~dT~H:~M:~S~z")))
    (assert-eq "parsed year" 2026 (date-year p1))
    (assert-eq "parsed month" 12 (date-month p1))
    (assert-eq "parsed day" 15 (date-day p1))
    (assert-eq "parsed sec" 45 (date-second p1))
    (assert-eq "parsed iso eq" (time-second (date->time-utc p1))
               (time-second (date->time-utc p2))))

  (assert-true "reject invalid Feb 30 (CWE-20)"
               (guard (ex (else #t))
                 (string->date "2025-02-30T00:00:00Z" "~Y-~m-~dT~H:~M:~SZ")
                 #f))
  (assert-true "reject month 13"
               (guard (ex (else #t))
                 (make-date 0 0 0 0 1 13 2025 0)
                 #f))

  ;; 4. current-time & current-date live sanity
  (let ((now-t (current-time time-utc))
        (now-m (current-time time-monotonic))
        (now-d (current-date)))
    (assert-true "now-t > 1700000000" (> (time-second now-t) 1700000000))
    (assert-true "now-m >= 0" (>= (time-second now-m) 0))
    (assert-true "now-d year >= 2024" (>= (date-year now-d) 2024))))

(run-srfi-19-tests)
(display "PASS\n")
(flush-output-port)
