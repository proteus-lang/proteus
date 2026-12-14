;;; =======================================================================
;;; SRFI Standard Library: (srfi 19)
;;; Conforms to SRFI 19: Time Data Types and Procedures (UTC Subset)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 19)
  (export
    time-utc
    time-monotonic
    time-duration
    time-tai
    make-time
    time?
    time-type
    time-nanosecond
    time-second
    set-time-type!
    set-time-nanosecond!
    set-time-second!
    copy-time
    current-time
    time=?
    time<?
    time>?
    time<=?
    time>=?
    time-difference
    add-duration
    subtract-duration
    make-date
    date?
    date-nanosecond
    date-second
    date-minute
    date-hour
    date-day
    date-month
    date-year
    date-zone-offset
    date-week-day
    date-year-day
    time-utc->date
    date->time-utc
    current-date
    date->string
    string->date)
  (include "../core/time_srfi19.scm"))
