;;; =======================================================================
;;; Proteus Standard Library: Time Data Types and Procedures (SRFI 19)
;;; UTC Time/Duration/Date, RFC 9110 IMF-fixdate & ISO-8601 (#1119)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Time Type Constants, Constructors & Predicates
;; -----------------------------------------------------------------------

(define time-utc 'time-utc)
(define time-monotonic 'time-monotonic)
(define time-duration 'time-duration)
(define time-tai 'time-tai)

(define *srfi19-ns-per-sec* 1000000000)

(define (%srfi19-normalize-sec-ns sec ns)
  (let* ((q (if (>= ns 0)
                (quotient ns *srfi19-ns-per-sec*)
                (- (quotient (+ ns 1) *srfi19-ns-per-sec*) 1)))
         (r (- ns (* q *srfi19-ns-per-sec*))))
    (cons (+ sec q) r)))

(define (make-time type nanosecond second)
  (if (or (not (symbol? type))
          (not (integer? nanosecond))
          (not (integer? second)))
      (error "make-time: invalid arguments" (list type nanosecond second)))
  (let ((norm (%srfi19-normalize-sec-ns second nanosecond)))
    (vector '%srfi-19-time type (cdr norm) (car norm))))

(define (time? obj)
  (and (vector? obj)
       (= (vector-length obj) 4)
       (eq? (vector-ref obj 0) '%srfi-19-time)))

(define (%srfi19-check-time who t)
  (if (not (time? t))
      (error (string-append who ": expected time") t)))

(define (time-type t)       (%srfi19-check-time "time-type" t) (vector-ref t 1))
(define (time-nanosecond t) (%srfi19-check-time "time-nanosecond" t) (vector-ref t 2))
(define (time-second t)     (%srfi19-check-time "time-second" t) (vector-ref t 3))

(define (set-time-type! t type)
  (%srfi19-check-time "set-time-type!" t)
  (vector-set! t 1 type))

(define (set-time-nanosecond! t ns)
  (%srfi19-check-time "set-time-nanosecond!" t)
  (let ((norm (%srfi19-normalize-sec-ns (vector-ref t 3) ns)))
    (vector-set! t 2 (cdr norm))
    (vector-set! t 3 (car norm))))

(define (set-time-second! t sec)
  (%srfi19-check-time "set-time-second!" t)
  (vector-set! t 3 sec))

(define (copy-time t)
  (%srfi19-check-time "copy-time" t)
  (vector '%srfi-19-time (vector-ref t 1) (vector-ref t 2) (vector-ref t 3)))

(define current-time
  (case-lambda
    (() (current-time time-utc))
    ((type)
     (cond
       ((or (eq? type time-utc) (eq? type time-tai))
        (let ((p (sys-clock-gettime-realtime)))
          (make-time type (cdr p) (car p))))
       ((eq? type time-monotonic)
        (let ((p (sys-clock-gettime-monotonic)))
          (make-time time-monotonic (cdr p) (car p))))
       (else
        (error "current-time: unsupported time type" type))))))

;; -----------------------------------------------------------------------
;; §2. Time Comparison & Arithmetic
;; -----------------------------------------------------------------------

(define (%srfi19-cmp-time t1 t2)
  (%srfi19-check-time "time-compare" t1)
  (%srfi19-check-time "time-compare" t2)
  (if (not (eq? (time-type t1) (time-type t2)))
      (error "time comparison: mismatched time types" (list (time-type t1) (time-type t2))))
  (let ((s1 (time-second t1)) (s2 (time-second t2)))
    (cond
      ((< s1 s2) -1)
      ((> s1 s2) 1)
      (else
       (let ((n1 (time-nanosecond t1)) (n2 (time-nanosecond t2)))
         (cond ((< n1 n2) -1) ((> n1 n2) 1) (else 0)))))))

(define (time=? t1 t2)  (= (%srfi19-cmp-time t1 t2) 0))
(define (time<? t1 t2)  (< (%srfi19-cmp-time t1 t2) 0))
(define (time>? t1 t2)  (> (%srfi19-cmp-time t1 t2) 0))
(define (time<=? t1 t2) (<= (%srfi19-cmp-time t1 t2) 0))
(define (time>=? t1 t2) (>= (%srfi19-cmp-time t1 t2) 0))

(define (time-difference t1 t2)
  (%srfi19-check-time "time-difference" t1)
  (%srfi19-check-time "time-difference" t2)
  (if (not (eq? (time-type t1) (time-type t2)))
      (error "time-difference: mismatched time types" (list (time-type t1) (time-type t2))))
  (make-time time-duration
             (- (time-nanosecond t1) (time-nanosecond t2))
             (- (time-second t1) (time-second t2))))

(define (add-duration t dur)
  (%srfi19-check-time "add-duration" t)
  (%srfi19-check-time "add-duration" dur)
  (if (not (eq? (time-type dur) time-duration))
      (error "add-duration: expected time-duration" dur))
  (make-time (time-type t)
             (+ (time-nanosecond t) (time-nanosecond dur))
             (+ (time-second t) (time-second dur))))

(define (subtract-duration t dur)
  (%srfi19-check-time "subtract-duration" t)
  (%srfi19-check-time "subtract-duration" dur)
  (if (not (eq? (time-type dur) time-duration))
      (error "subtract-duration: expected time-duration" dur))
  (make-time (time-type t)
             (- (time-nanosecond t) (time-nanosecond dur))
             (- (time-second t) (time-second dur))))

;; -----------------------------------------------------------------------
;; §3. Gregorian Calendar & Date / UTC Conversions
;; -----------------------------------------------------------------------

(define (%srfi19-floor-div a b)
  (if (>= a 0)
      (quotient a b)
      (- (quotient (+ a 1) b) 1)))

(define (%srfi19-leap-year? y)
  (and (= (modulo y 4) 0)
       (or (not (= (modulo y 100) 0))
           (= (modulo y 400) 0))))

(define (%srfi19-days-in-month y m)
  (cond
    ((or (= m 1) (= m 3) (= m 5) (= m 7) (= m 8) (= m 10) (= m 12)) 31)
    ((or (= m 4) (= m 6) (= m 9) (= m 11)) 30)
    ((= m 2) (if (%srfi19-leap-year? y) 29 28))
    (else 0)))

(define (%srfi19-days-from-civil y m d)
  (let* ((y0 (if (<= m 2) (- y 1) y))
         (m0 (if (<= m 2) (+ m 9) (- m 3)))
         (era (%srfi19-floor-div y0 400))
         (yoe (- y0 (* era 400)))
         (doy (+ (quotient (+ (* 153 m0) 2) 5) (- d 1)))
         (doe (+ (+ (* yoe 365) (quotient yoe 4)) (- doy (quotient yoe 100)))))
    (- (+ (* era 146097) doe) 719468)))

(define (%srfi19-civil-from-days z)
  (let* ((z0 (+ z 719468))
         (era (%srfi19-floor-div z0 146097))
         (doe (- z0 (* era 146097)))
         (yoe (quotient (+ (- doe (quotient doe 1460))
                           (- (quotient doe 36524) (quotient doe 146096)))
                        365))
         (y (+ yoe (* era 400)))
         (doy (- doe (+ (* 365 yoe) (- (quotient yoe 4) (quotient yoe 100)))))
         (mp (quotient (+ (* 5 doy) 2) 153))
         (d (+ (- doy (quotient (+ (* 153 mp) 2) 5)) 1))
         (m (+ mp (if (< mp 10) 3 -9)))
         (fy (+ y (if (<= m 2) 1 0))))
    (vector fy m d)))

(define (make-date nanosecond second minute hour day month year zone-offset)
  (if (or (not (integer? year)) (not (integer? month)) (not (integer? day))
          (not (integer? hour)) (not (integer? minute)) (not (integer? second))
          (not (integer? nanosecond)) (not (integer? zone-offset))
          (< month 1) (> month 12)
          (< day 1) (> day (%srfi19-days-in-month year month))
          (< hour 0) (> hour 23)
          (< minute 0) (> minute 59)
          (< second 0) (> second 60)
          (< nanosecond 0) (>= nanosecond *srfi19-ns-per-sec*))
      (error "make-date: invalid calendar fields"
             (list nanosecond second minute hour day month year zone-offset)))
  (vector '%srfi-19-date nanosecond second minute hour day month year zone-offset))

(define (date? obj)
  (and (vector? obj)
       (= (vector-length obj) 9)
       (eq? (vector-ref obj 0) '%srfi-19-date)))

(define (%srfi19-check-date who dt)
  (if (not (date? dt))
      (error (string-append who ": expected date") dt)))

(define (date-nanosecond dt)  (%srfi19-check-date "date-nanosecond" dt)  (vector-ref dt 1))
(define (date-second dt)      (%srfi19-check-date "date-second" dt)      (vector-ref dt 2))
(define (date-minute dt)      (%srfi19-check-date "date-minute" dt)      (vector-ref dt 3))
(define (date-hour dt)        (%srfi19-check-date "date-hour" dt)        (vector-ref dt 4))
(define (date-day dt)         (%srfi19-check-date "date-day" dt)         (vector-ref dt 5))
(define (date-month dt)       (%srfi19-check-date "date-month" dt)       (vector-ref dt 6))
(define (date-year dt)        (%srfi19-check-date "date-year" dt)        (vector-ref dt 7))
(define (date-zone-offset dt) (%srfi19-check-date "date-zone-offset" dt) (vector-ref dt 8))

(define (date-week-day dt)
  (%srfi19-check-date "date-week-day" dt)
  (let ((days (%srfi19-days-from-civil (date-year dt) (date-month dt) (date-day dt))))
    (modulo (+ days 4) 7)))

(define (date-year-day dt)
  (%srfi19-check-date "date-year-day" dt)
  (let* ((y (date-year dt))
         (d1 (%srfi19-days-from-civil y 1 1))
         (d2 (%srfi19-days-from-civil y (date-month dt) (date-day dt))))
    (+ 1 (- d2 d1))))

(define time-utc->date
  (case-lambda
    ((t) (time-utc->date t 0))
    ((t tz-offset)
     (%srfi19-check-time "time-utc->date" t)
     (if (not (integer? tz-offset))
         (error "time-utc->date: expected integer timezone offset" tz-offset))
     (let* ((adj-sec (+ (time-second t) tz-offset))
            (days (%srfi19-floor-div adj-sec 86400))
            (sod (- adj-sec (* days 86400)))
            (hh (quotient sod 3600))
            (rem (modulo sod 3600))
            (mm (quotient rem 60))
            (ss (modulo rem 60))
            (ymd (%srfi19-civil-from-days days)))
       (make-date (time-nanosecond t) ss mm hh
                  (vector-ref ymd 2) (vector-ref ymd 1) (vector-ref ymd 0)
                  tz-offset)))))

(define (date->time-utc dt)
  (%srfi19-check-date "date->time-utc" dt)
  (let* ((days (%srfi19-days-from-civil (date-year dt) (date-month dt) (date-day dt)))
         (sod (+ (* (date-hour dt) 3600)
                 (+ (* (date-minute dt) 60) (date-second dt))))
         (sec (- (+ (* days 86400) sod) (date-zone-offset dt))))
    (make-time time-utc (date-nanosecond dt) sec)))

(define current-date
  (case-lambda
    (() (time-utc->date (current-time time-utc) 0))
    ((tz-offset) (time-utc->date (current-time time-utc) tz-offset))))

;; -----------------------------------------------------------------------
;; §4. Formatting & Parsing (RFC 9110 IMF-fixdate / ISO-8601)
;; -----------------------------------------------------------------------

(define *srfi19-wday-short*
  #("Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat"))
(define *srfi19-wday-long*
  #("Sunday" "Monday" "Tuesday" "Wednesday" "Thursday" "Friday" "Saturday"))
(define *srfi19-mon-short*
  #("" "Jan" "Feb" "Mar" "Apr" "May" "Jun" "Jul" "Aug" "Sep" "Oct" "Nov" "Dec"))
(define *srfi19-mon-long*
  #("" "January" "February" "March" "April" "May" "June" "July" "August" "September" "October" "November" "December"))

(define (%srfi19-build-two-digit-table pad-ch)
  (let ((vec (make-vector 100 "")))
    (let loop ((i 0))
      (if (< i 100)
          (let* ((hi (quotient i 10))
                 (lo (modulo i 10))
                 (c0 (if (= hi 0) pad-ch (integer->char (+ 48 hi))))
                 (c1 (integer->char (+ 48 lo))))
            (vector-set! vec i (string c0 c1))
            (loop (+ i 1)))
          vec))))

(define *srfi19-two-digits-zero* (%srfi19-build-two-digit-table #\0))
(define *srfi19-two-digits-space* (%srfi19-build-two-digit-table #\space))

(define (%srfi19-pad-num val width pad-ch)
  (cond
    ((and (= width 2) (>= val 0) (< val 100) (char=? pad-ch #\0))
     (vector-ref *srfi19-two-digits-zero* val))
    ((and (= width 2) (>= val 0) (< val 100) (char=? pad-ch #\space))
     (vector-ref *srfi19-two-digits-space* val))
    (else
     (let* ((neg? (< val 0))
            (abs-v (if neg? (- 0 val) val))
            (s (number->string abs-v))
            (need (- width (string-length s))))
       (let loop ((n need) (acc s))
         (if (<= n 0)
             (if neg? (string-append "-" acc) acc)
             (loop (- n 1) (string-append (string pad-ch) acc))))))))

(define (%srfi19-format-zone z)
  (if (= z 0)
      "Z"
      (let* ((sign (if (< z 0) "-" "+"))
             (az (if (< z 0) (- 0 z) z))
             (mins (quotient az 60))
             (hh (quotient mins 60))
             (mm (modulo mins 60)))
        (string-append sign (%srfi19-pad-num hh 2 #\0) (%srfi19-pad-num mm 2 #\0)))))

(define date->string
  (case-lambda
    ((dt) (date->string dt "~a ~b ~d ~H:~M:~S~z ~Y"))
    ((dt fmt)
     (%srfi19-check-date "date->string" dt)
     (if (not (string? fmt))
         (error "date->string: expected format string" fmt))
     (let ((flen (string-length fmt))
           (out (open-output-string)))
       (let loop ((i 0))
         (if (>= i flen)
             (get-output-string out)
             (let ((ch (string-ref fmt i)))
               (if (and (char=? ch #\~) (< (+ i 1) flen))
                   (let ((spec (string-ref fmt (+ i 1))))
                     (cond
                       ((char=? spec #\a) (write-string (vector-ref *srfi19-wday-short* (date-week-day dt)) out))
                       ((char=? spec #\A) (write-string (vector-ref *srfi19-wday-long* (date-week-day dt)) out))
                       ((or (char=? spec #\b) (char=? spec #\h))
                        (write-string (vector-ref *srfi19-mon-short* (date-month dt)) out))
                       ((char=? spec #\B) (write-string (vector-ref *srfi19-mon-long* (date-month dt)) out))
                       ((char=? spec #\d) (write-string (%srfi19-pad-num (date-day dt) 2 #\0) out))
                       ((char=? spec #\e) (write-string (%srfi19-pad-num (date-day dt) 2 #\space) out))
                       ((char=? spec #\H) (write-string (%srfi19-pad-num (date-hour dt) 2 #\0) out))
                       ((char=? spec #\m) (write-string (%srfi19-pad-num (date-month dt) 2 #\0) out))
                       ((char=? spec #\M) (write-string (%srfi19-pad-num (date-minute dt) 2 #\0) out))
                       ((char=? spec #\S) (write-string (%srfi19-pad-num (date-second dt) 2 #\0) out))
                       ((char=? spec #\Y) (write-string (%srfi19-pad-num (date-year dt) 4 #\0) out))
                       ((char=? spec #\y) (write-string (%srfi19-pad-num (modulo (date-year dt) 100) 2 #\0) out))
                       ((char=? spec #\z) (write-string (%srfi19-format-zone (date-zone-offset dt)) out))
                       ((char=? spec #\F) (write-string (date->string dt "~Y-~m-~d") out))
                       ((char=? spec #\T) (write-string (date->string dt "~H:~M:~S") out))
                       ((char=? spec #\~) (write-char #\~ out))
                       (else (write-char #\~ out) (write-char spec out)))
                     (loop (+ i 2)))
                   (begin
                     (write-char ch out)
                     (loop (+ i 1)))))))))))

(define (%srfi19-find-vec-index vec str)
  (let ((n (vector-length vec)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((string=? (vector-ref vec i) str) i)
        (else (loop (+ i 1)))))))

(define (%srfi19-parse-uint s pos count)
  (if (> (+ pos count) (string-length s))
      #f
      (let loop ((i 0) (acc 0))
        (if (>= i count)
            (cons acc (+ pos count))
            (let* ((c (char->integer (string-ref s (+ pos i))))
                   (d (- c 48)))
              (if (or (< d 0) (> d 9))
                  #f
                  (loop (+ i 1) (+ (* acc 10) d))))))))

(define (%srfi19-skip-ws s pos)
  (let ((len (string-length s)))
    (let loop ((i pos))
      (if (and (< i len) (char=? (string-ref s i) #\space))
          (loop (+ i 1))
          i))))

(define (string->date input fmt)
  (if (or (not (string? input)) (not (string? fmt)))
      (error "string->date: expected string arguments" (list input fmt)))
  (let ((ilen (string-length input))
        (flen (string-length fmt))
        (year-cell (cons 1970 '()))
        (mon-cell (cons 1 '()))
        (day-cell (cons 1 '()))
        (hour-cell (cons 0 '()))
        (min-cell (cons 0 '()))
        (sec-cell (cons 0 '()))
        (tz-cell (cons 0 '())))
    (let loop ((i 0) (j 0))
      (cond
        ((and (>= i ilen) (>= j flen))
         (make-date 0 (car sec-cell) (car min-cell) (car hour-cell)
                    (car day-cell) (car mon-cell) (car year-cell) (car tz-cell)))
        ((>= j flen)
         (error "string->date: trailing input" input))
        ((and (char=? (string-ref fmt j) #\~) (< (+ j 1) flen))
         (let ((spec (string-ref fmt (+ j 1))))
           (cond
             ((char=? spec #\a)
              (if (> (+ i 3) ilen) (error "string->date: bad weekday" input))
              (if (not (%srfi19-find-vec-index *srfi19-wday-short* (substring input i (+ i 3))))
                  (error "string->date: unknown weekday" (substring input i (+ i 3))))
              (loop (+ i 3) (+ j 2)))
             ((or (char=? spec #\b) (char=? spec #\h))
              (if (> (+ i 3) ilen) (error "string->date: bad month" input))
              (let ((idx (%srfi19-find-vec-index *srfi19-mon-short* (substring input i (+ i 3)))))
                (if (or (not idx) (= idx 0))
                    (error "string->date: unknown month" (substring input i (+ i 3))))
                (set-car! mon-cell idx)
                (loop (+ i 3) (+ j 2))))
             ((char=? spec #\e)
              (let* ((p (%srfi19-skip-ws input i))
                     (r (%srfi19-parse-uint input p (if (and (< (+ p 1) ilen)
                                                             (>= (char->integer (string-ref input (+ p 1))) 48)
                                                             (<= (char->integer (string-ref input (+ p 1))) 57))
                                                        2 1))))
                (if (not r) (error "string->date: bad day" input))
                (set-car! day-cell (car r))
                (loop (cdr r) (+ j 2))))
             ((or (char=? spec #\d) (char=? spec #\m) (char=? spec #\H) (char=? spec #\M) (char=? spec #\S))
              (let ((r (%srfi19-parse-uint input i 2)))
                (if (not r) (error "string->date: expected 2 digits" (list spec input)))
                (cond
                  ((char=? spec #\d) (set-car! day-cell (car r)))
                  ((char=? spec #\m) (set-car! mon-cell (car r)))
                  ((char=? spec #\H) (set-car! hour-cell (car r)))
                  ((char=? spec #\M) (set-car! min-cell (car r)))
                  ((char=? spec #\S) (set-car! sec-cell (car r))))
                (loop (cdr r) (+ j 2))))
             ((char=? spec #\Y)
              (let ((r (%srfi19-parse-uint input i 4)))
                (if (not r) (error "string->date: expected 4-digit year" input))
                (set-car! year-cell (car r))
                (loop (cdr r) (+ j 2))))
             ((char=? spec #\z)
              (cond
                ((and (< i ilen) (char=? (string-ref input i) #\Z))
                 (set-car! tz-cell 0)
                 (loop (+ i 1) (+ j 2)))
                ((and (<= (+ i 5) ilen)
                      (or (char=? (string-ref input i) #\+) (char=? (string-ref input i) #\-)))
                 (let* ((sgn (if (char=? (string-ref input i) #\-) -1 1))
                        (hh (%srfi19-parse-uint input (+ i 1) 2))
                        (mm (%srfi19-parse-uint input (+ i 3) 2)))
                   (if (or (not hh) (not mm) (> (car hh) 23) (> (car mm) 59))
                       (error "string->date: invalid timezone offset" input))
                   (set-car! tz-cell (* sgn (* (+ (* (car hh) 60) (car mm)) 60)))
                   (loop (+ i 5) (+ j 2))))
                (else (error "string->date: invalid timezone" input))))
             ((char=? spec #\~)
              (if (or (>= i ilen) (not (char=? (string-ref input i) #\~)))
                  (error "string->date: expected ~" input))
              (loop (+ i 1) (+ j 2)))
             (else (error "string->date: unsupported directive" spec)))))
        ((>= i ilen)
         (error "string->date: unexpected end of input" input))
        ((char=? (string-ref input i) (string-ref fmt j))
         (loop (+ i 1) (+ j 1)))
        (else
         (error "string->date: input mismatch" (list i j input fmt)))))))
