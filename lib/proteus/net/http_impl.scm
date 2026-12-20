;;; =======================================================================
;;; Proteus Network Library Implementation: (proteus net http)
;;; Zero-Copy HTTP/1.1 Parser, Lazy Body Reader, Keep-Alive & Single-Buffer
;;; Conforms to DSN-38 §5.5, CWE-125/400/444 & Issue #1133
;;; =======================================================================

(define *http-max-header-bytes* 8192)
(define *http-max-body-bytes* 65536)
(define *http-read-chunk-size* 4096)
(define *http-empty-bv* (make-bytevector 0))
(define *http-crlf2* (bytestring 13 10 13 10))

;; 1-second RFC 9110 Date bytevector cache: #(epoch-sec date-utf8-bv)
(define *http-date-cache*
  (let ((v (make-vector 2 #f)))
    (vector-set! v 0 -1)
    (vector-set! v 1 (string->utf8 "Thu, 01 Jan 1970 00:00:00 GMT"))
    v))

(define (get-rfc9110-date-bv)
  (let ((sec (socket-realtime-sec)))
    (if (= sec (vector-ref *http-date-cache* 0))
        (vector-ref *http-date-cache* 1)
        (let* ((dt (time-utc->date (make-time time-utc 0 sec) 0))
               (bv (string->utf8 (date->string dt "~a, ~d ~b ~Y ~H:~M:~S GMT"))))
          (vector-set! *http-date-cache* 0 sec)
          (vector-set! *http-date-cache* 1 bv)
          bv))))

;; Pre-encoded HTTP/1.1 static fragments
(define *http-proto-bv* (string->utf8 "HTTP/1.1 "))
(define *http-date-hdr-bv* (string->utf8 "\r\nDate: "))
(define *http-server-ct-bv* (string->utf8 "\r\nServer: Proteus/0.1\r\nContent-Type: "))
(define *http-clen-hdr-bv* (string->utf8 "\r\nContent-Length: "))
(define *http-conn-ka-end-bv* (string->utf8 "\r\nConnection: keep-alive\r\n\r\n"))
(define *http-conn-close-end-bv* (string->utf8 "\r\nConnection: close\r\n\r\n"))
(define *http-200-prefix-bv* (string->utf8 "HTTP/1.1 200 OK\r\nDate: "))

(define *http-200-status-bv* (string->utf8 "200 OK"))
(define *http-400-status-bv* (string->utf8 "400 Bad Request"))
(define *http-404-status-bv* (string->utf8 "404 Not Found"))
(define *http-413-status-bv* (string->utf8 "413 Content Too Large"))
(define *http-431-status-bv* (string->utf8 "431 Request Header Fields Too Large"))

(define *http-ct-text-bv* (string->utf8 "text/plain; charset=utf-8"))
(define *http-ct-json-bv* (string->utf8 "application/json"))

(define *http-body-bad-req-bv* (string->utf8 "Bad Request\n"))
(define *http-body-not-found-bv* (string->utf8 "Not Found\n"))
(define *http-body-too-large-bv* (string->utf8 "Content Too Large\n"))
(define *http-body-hdr-too-large-bv* (string->utf8 "Header Too Large\n"))

(define *http-v10-bv* (string->utf8 "HTTP/1.0"))
(define *http-hdr-conn-close-bv* (string->utf8 "connection: close"))
(define *http-hdr-conn-ka-bv* (string->utf8 "connection: keep-alive"))
(define *http-hdr-clen-prefix-bv* (string->utf8 "content-length:"))

;; Pre-encoded Content-Length table for 0..128 bytes
(define *http-small-clen-cap* 129)
(define *http-small-clen-vec*
  (let ((v (make-vector 129 #f)))
    (let loop ((i 0))
      (if (< i 129)
          (begin
            (vector-set! v i (string->utf8 (number->string i)))
            (loop (+ i 1)))))
    v))

(define (%http-clen-bv n)
  (if (and (>= n 0) (< n *http-small-clen-cap*))
      (vector-ref *http-small-clen-vec* n)
      (string->utf8 (number->string n))))

(define (%http-to-bv obj)
  (cond
    ((bytevector? obj) obj)
    ((string? obj) (string->utf8 obj))
    ((symbol? obj) (string->utf8 (symbol->string obj)))
    (else (error "http: expected bytevector, string, or symbol" obj))))

(define (%http-status-bv status)
  (cond
    ((bytevector? status) status)
    ((string? status) (string->utf8 status))
    ((= status 200) *http-200-status-bv*)
    ((= status 400) *http-400-status-bv*)
    ((= status 404) *http-404-status-bv*)
    ((= status 413) *http-413-status-bv*)
    ((= status 431) *http-431-status-bv*)
    (else (string->utf8 (number->string status)))))

;; -----------------------------------------------------------------------
;; Zero-Copy Bounds-Checked Bytevector Scanners (CWE-125 Safe)
;; -----------------------------------------------------------------------

(define (%http-bv-index-u8 bv byte start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> start end))
        #f
        (let loop ((i start))
          (cond
            ((>= i end) #f)
            ((= (bytevector-u8-ref bv i) byte) i)
            (else (loop (+ i 1))))))))

(define (%http-bv-index-crlf bv start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> (+ start 2) end))
        #f
        (let ((limit (- end 1)))
          (let loop ((i start))
            (cond
              ((>= i limit) #f)
              ((and (= (bytevector-u8-ref bv i) 13)
                    (= (bytevector-u8-ref bv (+ i 1)) 10))
               i)
              (else (loop (+ i 1)))))))))

(define (%http-bv-index-crlf2 bv start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> (+ start 4) end))
        #f
        (let ((limit (- end 3)))
          (let loop ((i start))
            (cond
              ((>= i limit) #f)
              ((and (= (bytevector-u8-ref bv i) 13)
                    (= (bytevector-u8-ref bv (+ i 1)) 10)
                    (= (bytevector-u8-ref bv (+ i 2)) 13)
                    (= (bytevector-u8-ref bv (+ i 3)) 10))
               i)
              (else (loop (+ i 1)))))))))

(define (%http-bv-eq-range? bv start end target)
  (let ((tlen (bytevector-length target))
        (blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (not (= (- end start) tlen)))
        #f
        (let loop ((i 0))
          (cond
            ((>= i tlen) #t)
            ((= (bytevector-u8-ref bv (+ start i)) (bytevector-u8-ref target i))
             (loop (+ i 1)))
            (else #f))))))

(define (%http-bv-ascii-ci-eq? bv start end lower-target)
  (let ((tlen (bytevector-length lower-target))
        (blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (not (= (- end start) tlen)))
        #f
        (let loop ((i 0))
          (cond
            ((>= i tlen) #t)
            (else
             (let* ((b (bytevector-u8-ref bv (+ start i)))
                    (lb (if (and (>= b 65) (<= b 90)) (+ b 32) b)))
               (if (= lb (bytevector-u8-ref lower-target i))
                   (loop (+ i 1))
                   #f))))))))

(define (%http-bv-ascii-ci-prefix? bv start end lower-prefix)
  (let ((plen (bytevector-length lower-prefix))
        (blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (< (- end start) plen))
        #f
        (let loop ((i 0))
          (cond
            ((>= i plen) #t)
            (else
             (let* ((b (bytevector-u8-ref bv (+ start i)))
                    (lb (if (and (>= b 65) (<= b 90)) (+ b 32) b)))
               (if (= lb (bytevector-u8-ref lower-prefix i))
                   (loop (+ i 1))
                   #f))))))))

(define (%http-parse-decimal-range bv start end)
  (let ((blen (bytevector-length bv)))
    (if (or (< start 0) (> end blen) (> start end))
        #f
        (let skip ((i start))
          (if (and (< i end)
                   (or (= (bytevector-u8-ref bv i) 32)
                       (= (bytevector-u8-ref bv i) 9)))
              (skip (+ i 1))
              (if (>= i end)
                  #f
                  (let loop ((j i) (acc 0) (digits 0))
                    (if (>= j end)
                        (if (> digits 0) acc #f)
                        (let ((b (bytevector-u8-ref bv j)))
                          (cond
                            ((and (>= b 48) (<= b 57))
                             (if (> acc 10000000)
                                 #f
                                 (loop (+ j 1) (+ (* acc 10) (- b 48)) (+ digits 1))))
                            ((or (= b 32) (= b 9))
                             (if (= digits 0)
                                 #f
                                 (let tail ((k (+ j 1)))
                                   (cond
                                     ((>= k end) acc)
                                     ((or (= (bytevector-u8-ref bv k) 32)
                                          (= (bytevector-u8-ref bv k) 9))
                                      (tail (+ k 1)))
                                     (else #f)))))
                            (else #f)))))))))))

;; -----------------------------------------------------------------------
;; Header Framing & Single-Pass Metadata Parsing
;; -----------------------------------------------------------------------

;; -----------------------------------------------------------------------
;; Synapse Data Plane Connection Scratch Arena (#1139)
;; Per-connection reusable buffers:
;;   0: read-bv (8448B)  1: req-vec (12 slots)  2: meta-vec #(close? clen)
;;   3: head-state #(status head-len rest-start rest-len)
;; -----------------------------------------------------------------------

(define *http-arena-read-cap* (+ *http-max-header-bytes* 256))

(define (%http-make-conn-arena)
  (let ((v (make-vector 4 #f)))
    (vector-set! v 0 (make-bytevector *http-arena-read-cap* 0))
    (vector-set! v 1 (make-vector 12 #f))
    (vector-set! v 2 (make-vector 2 #f))
    (vector-set! v 3 (make-vector 4 0))
    v))

(define (%http-read-head-arena! peer arena leftover)
  (let* ((buf (vector-ref arena 0))
         (st (vector-ref arena 3))
         (cap (bytevector-length buf))
         (l-len (bytevector-length leftover)))
    (if (> l-len 0)
        (let ((copy-len (if (< l-len cap) l-len cap)))
          (bytevector-copy! buf 0 leftover 0 copy-len)
          (if (> l-len cap)
              (begin
                (vector-set! st 0 'too-large)
                'too-large)
              (let loop ((blen copy-len) (scan-from 0))
                (let ((hit (%http-bv-index-crlf2 buf scan-from blen)))
                  (cond
                    ((and hit (<= hit *http-max-header-bytes*))
                     (let ((rest-start (+ hit 4)))
                       (vector-set! st 0 'ok)
                       (vector-set! st 1 hit)
                       (vector-set! st 2 rest-start)
                       (vector-set! st 3 (- blen rest-start))
                       'ok))
                    ((> blen *http-max-header-bytes*)
                     (vector-set! st 0 'too-large)
                     'too-large)
                    (else
                     (let ((space (- cap blen)))
                       (if (<= space 0)
                           (begin
                             (vector-set! st 0 'too-large)
                             'too-large)
                           (let* ((want (if (< space *http-read-chunk-size*) space *http-read-chunk-size*))
                                  (n (tcp-recv-into! peer buf blen want)))
                             (if (<= n 0)
                                 (begin
                                   (vector-set! st 0 'bad-request)
                                   'bad-request)
                                 (let ((next-from (if (> blen 3) (- blen 3) 0)))
                                   (loop (+ blen n) next-from))))))))))))
        (let ((first-n (tcp-recv-into! peer buf 0 *http-read-chunk-size*)))
          (if (<= first-n 0)
              (begin
                (vector-set! st 0 'eof)
                'eof)
              (let loop ((blen first-n) (scan-from 0))
                (let ((hit (%http-bv-index-crlf2 buf scan-from blen)))
                  (cond
                    ((and hit (<= hit *http-max-header-bytes*))
                     (let ((rest-start (+ hit 4)))
                       (vector-set! st 0 'ok)
                       (vector-set! st 1 hit)
                       (vector-set! st 2 rest-start)
                       (vector-set! st 3 (- blen rest-start))
                       'ok))
                    ((> blen *http-max-header-bytes*)
                     (vector-set! st 0 'too-large)
                     'too-large)
                    (else
                     (let ((space (- cap blen)))
                       (if (<= space 0)
                           (begin
                             (vector-set! st 0 'too-large)
                             'too-large)
                           (let* ((want (if (< space *http-read-chunk-size*) space *http-read-chunk-size*))
                                  (n (tcp-recv-into! peer buf blen want)))
                             (if (<= n 0)
                                 (begin
                                   (vector-set! st 0 'bad-request)
                                   'bad-request)
                                 (let ((next-from (if (> blen 3) (- blen 3) 0)))
                                   (loop (+ blen n) next-from)))))))))))))))

;; Zero-alloc single-pass header scan into meta-vec: #(close? content-length)
(define (%http-parse-header-meta! bv start end is-http10? meta-vec)
  (let loop ((pos start) (close? is-http10?) (clen 0) (has-clen? #f))
    (if (>= pos end)
        (begin
          (vector-set! meta-vec 0 close?)
          (vector-set! meta-vec 1 clen)
          meta-vec)
        (let* ((eol (%http-bv-index-crlf bv pos end))
               (line-end (if eol eol end))
               (next-pos (if eol (+ eol 2) end))
               (next-close?
                (cond
                  ((%http-bv-ascii-ci-eq? bv pos line-end *http-hdr-conn-close-bv*) #t)
                  ((%http-bv-ascii-ci-eq? bv pos line-end *http-hdr-conn-ka-bv*) #f)
                  (else close?))))
          (if (%http-bv-ascii-ci-prefix? bv pos line-end *http-hdr-clen-prefix-bv*)
              (let ((n (%http-parse-decimal-range
                         bv
                         (+ pos (bytevector-length *http-hdr-clen-prefix-bv*))
                         line-end)))
                (cond
                  ((not n)
                   (vector-set! meta-vec 0 close?)
                   (vector-set! meta-vec 1 -1)
                   meta-vec)
                  ((and has-clen? (not (= n clen)))
                   (vector-set! meta-vec 0 close?)
                   (vector-set! meta-vec 1 -1)
                   meta-vec)
                  (else (loop next-pos next-close? n #t))))
              (loop next-pos next-close? clen has-clen?))))))

;; -----------------------------------------------------------------------
;; Request Record & Lazy Body Reader
;; Vector slots:
;;   0: head-bv  1: m0  2: m1  3: p0  4: p1  5: h0  6: h1
;;   7: clen     8: peer  9: leftover  10: body-status  11: body-bv
;; -----------------------------------------------------------------------

(define (%http-reset-request! v head-bv m0 m1 p0 p1 h0 h1 clen peer leftover)
  (vector-set! v 0 head-bv)
  (vector-set! v 1 m0)
  (vector-set! v 2 m1)
  (vector-set! v 3 p0)
  (vector-set! v 4 p1)
  (vector-set! v 5 h0)
  (vector-set! v 6 h1)
  (vector-set! v 7 clen)
  (vector-set! v 8 peer)
  (vector-set! v 9 leftover)
  (vector-set! v 10 (if (= clen 0) 'read 'unread))
  (vector-set! v 11 (if (= clen 0) *http-empty-bv* #f))
  v)

(define (%http-make-request head-bv m0 m1 p0 p1 h0 h1 clen peer leftover)
  (%http-reset-request! (make-vector 12 #f) head-bv m0 m1 p0 p1 h0 h1 clen peer leftover))

(define (http-request-method=? req method)
  (%http-bv-eq-range? (vector-ref req 0)
                      (vector-ref req 1)
                      (vector-ref req 2)
                      (%http-to-bv method)))

(define (http-request-path=? req path)
  (%http-bv-eq-range? (vector-ref req 0)
                      (vector-ref req 3)
                      (vector-ref req 4)
                      (%http-to-bv path)))

(define (http-request-path req)
  (utf8->string (bytevector-copy (vector-ref req 0)
                                 (vector-ref req 3)
                                 (vector-ref req 4))))

(define (http-request-content-length req)
  (vector-ref req 7))

(define (http-request-body req)
  (let ((st (vector-ref req 10)))
    (cond
      ((eq? st 'read) (vector-ref req 11))
      ((eq? st 'eof-error) #f)
      (else
       (let ((need (vector-ref req 7))
             (peer (vector-ref req 8))
             (leftover (vector-ref req 9)))
         (if (<= need 0)
             (begin
               (vector-set! req 10 'read)
               (vector-set! req 11 *http-empty-bv*)
               *http-empty-bv*)
             (let loop ((buf leftover))
               (let ((blen (bytevector-length buf)))
                 (if (>= blen need)
                     (let ((body (bytevector-copy buf 0 need))
                           (rem (if (= blen need)
                                    *http-empty-bv*
                                    (bytevector-copy buf need blen))))
                       (vector-set! req 9 rem)
                       (vector-set! req 10 'read)
                       (vector-set! req 11 body)
                       body)
                     (let ((chunk (tcp-recv peer *http-read-chunk-size*)))
                       (if (= (bytevector-length chunk) 0)
                           (begin
                             (vector-set! req 9 *http-empty-bv*)
                             (vector-set! req 10 'eof-error)
                             (vector-set! req 11 #f)
                             #f)
                           (loop (bytevector-append buf chunk)))))))))))))

;; -----------------------------------------------------------------------
;; Response Construction & Single-Buffer Serialization
;; Record: #(%http-resp status-bv ct-bv body-bv clen-bv force-close? ka-cache)
;;   ka-cache: #f -> 'once (1st KA send) -> bytevector (cached suffix for 200)
;; -----------------------------------------------------------------------

(define (%http-make-resp status ct body force-close?)
  (let* ((status-bv (%http-status-bv status))
         (ct-bv (%http-to-bv ct))
         (body-bv (%http-to-bv body))
         (clen-bv (%http-clen-bv (bytevector-length body-bv)))
         (v (make-vector 7 #f)))
    (vector-set! v 0 '%http-resp)
    (vector-set! v 1 status-bv)
    (vector-set! v 2 ct-bv)
    (vector-set! v 3 body-bv)
    (vector-set! v 4 clen-bv)
    (vector-set! v 5 force-close?)
    (vector-set! v 6 #f)
    v))

(define (http-response status ct body)
  (%http-make-resp status ct body #f))

(define (http-response-close status ct body)
  (%http-make-resp status ct body #t))

(define (http-text status body)
  (%http-make-resp status *http-ct-text-bv* body #f))

(define (http-json status obj)
  (%http-make-resp status *http-ct-json-bv* (string->utf8 (json->string obj)) #f))

(define *http-400-resp* (http-response-close 400 *http-ct-text-bv* *http-body-bad-req-bv*))
(define *http-404-resp* (http-text 404 *http-body-not-found-bv*))
(define *http-413-resp* (http-response-close 413 *http-ct-text-bv* *http-body-too-large-bv*))
(define *http-431-resp* (http-response-close 431 *http-ct-text-bv* *http-body-hdr-too-large-bv*))

(define (%http-build-200-ka-suffix! resp)
  (let* ((ct-bv (vector-ref resp 2))
         (body-bv (vector-ref resp 3))
         (clen-bv (vector-ref resp 4))
         (n-srv (bytevector-length *http-server-ct-bv*))
         (n-ct (bytevector-length ct-bv))
         (n-chdr (bytevector-length *http-clen-hdr-bv*))
         (n-clen (bytevector-length clen-bv))
         (n-conn (bytevector-length *http-conn-ka-end-bv*))
         (n-body (bytevector-length body-bv))
         (o0 0)
         (o1 (+ o0 n-srv))
         (o2 (+ o1 n-ct))
         (o3 (+ o2 n-chdr))
         (o4 (+ o3 n-clen))
         (o5 (+ o4 n-conn))
         (total (+ o5 n-body))
         (suf (make-bytevector total)))
    (bytevector-copy! suf o0 *http-server-ct-bv*)
    (bytevector-copy! suf o1 ct-bv)
    (bytevector-copy! suf o2 *http-clen-hdr-bv*)
    (bytevector-copy! suf o3 clen-bv)
    (bytevector-copy! suf o4 *http-conn-ka-end-bv*)
    (bytevector-copy! suf o5 body-bv)
    (vector-set! resp 6 suf)
    suf))

(define (%http-serialize-response resp keep-alive?)
  (let* ((status-bv (vector-ref resp 1))
         (ka-cache (vector-ref resp 6))
         (date-bv (get-rfc9110-date-bv))
         (date-sec (vector-ref *http-date-cache* 0)))
    (cond
      ((and keep-alive? (vector? ka-cache))
       (let ((cached-sec (vector-ref ka-cache 1))
             (cached-full (vector-ref ka-cache 2)))
         (if (= date-sec cached-sec)
             cached-full
             (let* ((n-pre (bytevector-length *http-200-prefix-bv*))
                    (n-date (bytevector-length date-bv))
                    (suf (vector-ref ka-cache 0))
                    (n-suf (bytevector-length suf))
                    (needed (+ n-pre (+ n-date n-suf))))
               (if (= needed (bytevector-length cached-full))
                   (begin
                     (bytevector-copy! cached-full n-pre date-bv)
                     (vector-set! ka-cache 1 date-sec)
                     cached-full)
                   (let ((out (make-bytevector needed)))
                     (bytevector-copy! out 0 *http-200-prefix-bv*)
                     (bytevector-copy! out n-pre date-bv)
                     (bytevector-copy! out (+ n-pre n-date) suf)
                     (vector-set! ka-cache 1 date-sec)
                     (vector-set! ka-cache 2 out)
                     out))))))
      ((and keep-alive? (eq? status-bv *http-200-status-bv*) (eq? ka-cache 'once))
       (let* ((suf (%http-build-200-ka-suffix! resp))
              (n-pre (bytevector-length *http-200-prefix-bv*))
              (n-date (bytevector-length date-bv))
              (n-suf (bytevector-length suf))
              (out (make-bytevector (+ n-pre (+ n-date n-suf))))
              (entry (make-vector 3 #f)))
         (bytevector-copy! out 0 *http-200-prefix-bv*)
         (bytevector-copy! out n-pre date-bv)
         (bytevector-copy! out (+ n-pre n-date) suf)
         (vector-set! entry 0 suf)
         (vector-set! entry 1 date-sec)
         (vector-set! entry 2 out)
         (vector-set! resp 6 entry)
         out))
      (else
       (if (and keep-alive? (eq? status-bv *http-200-status-bv*) (not ka-cache))
           (vector-set! resp 6 'once))
       (let* ((ct-bv (vector-ref resp 2))
              (body-bv (vector-ref resp 3))
              (clen-bv (vector-ref resp 4))
              (conn-bv (if keep-alive? *http-conn-ka-end-bv* *http-conn-close-end-bv*))
              (n-proto (bytevector-length *http-proto-bv*))
              (n-stat (bytevector-length status-bv))
              (n-dhdr (bytevector-length *http-date-hdr-bv*))
              (n-date (bytevector-length date-bv))
              (n-srv (bytevector-length *http-server-ct-bv*))
              (n-ct (bytevector-length ct-bv))
              (n-chdr (bytevector-length *http-clen-hdr-bv*))
              (n-clen (bytevector-length clen-bv))
              (n-conn (bytevector-length conn-bv))
              (n-body (bytevector-length body-bv))
              (o0 0)
              (o1 (+ o0 n-proto))
              (o2 (+ o1 n-stat))
              (o3 (+ o2 n-dhdr))
              (o4 (+ o3 n-date))
              (o5 (+ o4 n-srv))
              (o6 (+ o5 n-ct))
              (o7 (+ o6 n-chdr))
              (o8 (+ o7 n-clen))
              (o9 (+ o8 n-conn))
              (total (+ o9 n-body))
              (out (make-bytevector total)))
         (bytevector-copy! out o0 *http-proto-bv*)
         (bytevector-copy! out o1 status-bv)
         (bytevector-copy! out o2 *http-date-hdr-bv*)
         (bytevector-copy! out o3 date-bv)
         (bytevector-copy! out o4 *http-server-ct-bv*)
         (bytevector-copy! out o5 ct-bv)
         (bytevector-copy! out o6 *http-clen-hdr-bv*)
         (bytevector-copy! out o7 clen-bv)
         (bytevector-copy! out o8 conn-bv)
         (bytevector-copy! out o9 body-bv)
         out)))))

;; -----------------------------------------------------------------------
;; Declarative Routing
;; -----------------------------------------------------------------------

(define (http-route method path handler)
  (let ((v (make-vector 4 #f)))
    (vector-set! v 0 '%http-route)
    (vector-set! v 1 (%http-to-bv method))
    (vector-set! v 2 (%http-to-bv path))
    (vector-set! v 3 handler)
    v))

(define (http-router routes)
  (lambda (req)
    (let ((head-bv (vector-ref req 0))
          (m0 (vector-ref req 1))
          (m1 (vector-ref req 2))
          (p0 (vector-ref req 3))
          (p1 (vector-ref req 4)))
      (let loop ((rs routes))
        (if (null? rs)
            *http-404-resp*
            (let ((r (car rs)))
              (if (and (%http-bv-eq-range? head-bv m0 m1 (vector-ref r 1))
                       (%http-bv-eq-range? head-bv p0 p1 (vector-ref r 2)))
                  ((vector-ref r 3) req)
                  (loop (cdr rs)))))))))

;; -----------------------------------------------------------------------
;; Connection Loop & Server Drivers
;; -----------------------------------------------------------------------

(define (%http-serve-connection peer handler)
  (guard (ex (else #f))
    (let* ((arena (%http-make-conn-arena))
           (head-bv (vector-ref arena 0))
           (req-vec (vector-ref arena 1))
           (meta-vec (vector-ref arena 2))
           (st-vec (vector-ref arena 3)))
      (let loop ((leftover *http-empty-bv*))
        (let ((res (%http-read-head-arena! peer arena leftover)))
          (cond
            ((eq? res 'eof) #t)
            ((eq? res 'too-large)
             (tcp-send-all peer (%http-serialize-response *http-431-resp* #f))
             #t)
            ((eq? res 'bad-request)
             (tcp-send-all peer (%http-serialize-response *http-400-resp* #f))
             #t)
            (else
             (let* ((head-len (vector-ref st-vec 1))
                    (rest-start (vector-ref st-vec 2))
                    (rest-len (vector-ref st-vec 3))
                    (head-rest (if (= rest-len 0)
                                   *http-empty-bv*
                                   (bytevector-copy head-bv rest-start (+ rest-start rest-len))))
                    (first-eol (%http-bv-index-crlf head-bv 0 head-len))
                    (line-end (if first-eol first-eol head-len)))
               (if (<= line-end 0)
                   (begin
                     (tcp-send-all peer (%http-serialize-response *http-400-resp* #f))
                     #t)
                   (let ((sp1 (%http-bv-index-u8 head-bv 32 0 line-end)))
                     (if (not sp1)
                         (begin
                           (tcp-send-all peer (%http-serialize-response *http-400-resp* #f))
                           #t)
                         (let ((sp2 (%http-bv-index-u8 head-bv 32 (+ sp1 1) line-end)))
                           (if (not sp2)
                               (begin
                                 (tcp-send-all peer (%http-serialize-response *http-400-resp* #f))
                                 #t)
                               (let* ((hdr-start (if first-eol (+ first-eol 2) head-len))
                                      (vstart (+ sp2 1))
                                      (is-v10? (%http-bv-eq-range? head-bv vstart line-end *http-v10-bv*))
                                      (meta (%http-parse-header-meta! head-bv hdr-start head-len is-v10? meta-vec))
                                      (close? (vector-ref meta 0))
                                      (clen (vector-ref meta 1)))
                                 (cond
                                   ((< clen 0)
                                    (tcp-send-all peer (%http-serialize-response *http-400-resp* #f))
                                    #t)
                                   ((> clen *http-max-body-bytes*)
                                    (tcp-send-all peer (%http-serialize-response *http-413-resp* #f))
                                    #t)
                                   (else
                                    (let* ((req (%http-reset-request! req-vec head-bv 0 sp1 (+ sp1 1) sp2 hdr-start head-len clen peer head-rest))
                                           (raw-resp (handler req))
                                           (resp (if (and (vector? raw-resp)
                                                          (= (vector-length raw-resp) 7)
                                                          (eq? (vector-ref raw-resp 0) '%http-resp))
                                                     raw-resp
                                                     *http-404-resp*))
                                           (base-ka? (and (not close?) (not (vector-ref resp 5))))
                                           (drain-ok?
                                            (if (and base-ka? (> clen 0) (eq? (vector-ref req 10) 'unread))
                                                (if (http-request-body req) #t #f)
                                                (not (eq? (vector-ref req 10) 'eof-error))))
                                           (eff-ka? (and base-ka? drain-ok?)))
                                      (tcp-send-all peer (%http-serialize-response resp eff-ka?))
                                      (if eff-ka?
                                          (loop (vector-ref req 9))
                                          #t))))))))))))))))))

;; -----------------------------------------------------------------------
;; Synapse Data Plane Zero-Alloc Epoll Reactor (#1139)
;; Eliminates per-request call/cc fiber park allocations so steady-state
;; Keep-Alive GET/HEAD requests at c=1,000+ run with 0 GC allocations / 0 ms STW.
;; -----------------------------------------------------------------------

(cond-expand
  (aarch64
   (define *http-dp-ev-size* 16)
   (define *http-dp-data-off* 8))
  (else
   (define *http-dp-ev-size* 12)
   (define *http-dp-data-off* 4)))

(define *http-dp-epoll-ctl-add* 1)
(define *http-dp-epoll-ctl-del* 2)
(define *http-dp-epollin* 1)
(define *http-dp-max-fds* 4096)
(define *http-dp-max-events* 64)
(define *http-dp-default-max-active* 2048)

(define (%http-dp-store-u32-le! bv off val)
  (bytevector-u8-set! bv off (bitwise-and val 255))
  (bytevector-u8-set! bv (+ off 1) (bitwise-and (arithmetic-shift val -8) 255))
  (bytevector-u8-set! bv (+ off 2) (bitwise-and (arithmetic-shift val -16) 255))
  (bytevector-u8-set! bv (+ off 3) (bitwise-and (arithmetic-shift val -24) 255)))

(define (%http-dp-load-u32-le bv off)
  (+ (bytevector-u8-ref bv off)
     (+ (* (bytevector-u8-ref bv (+ off 1)) 256)
        (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
           (* (bytevector-u8-ref bv (+ off 3)) 16777216)))))

(define (%http-dp-close-client! epfd fd-socks fd-leftovers cfd)
  (let ((sock (vector-ref fd-socks cfd)))
    (if sock
        (begin
          (guard (ex (else #f))
            (socket-epoll-ctl! epfd *http-dp-epoll-ctl-del* cfd #f))
          (vector-set! fd-socks cfd #f)
          (vector-set! fd-leftovers cfd #f)
          (guard (ex (else #f))
            (socket-close sock))
          (tcp-dec-active!)))))

;; Zero-alloc dispatch for a complete HTTP request inside bv[0..blen).
;; Returns: 'keep (drained), 'close, 'need-more, or a leftover bytevector.
(define (%http-dp-process-buf sock handler bv blen req-vec meta-vec)
  (let ((hit (%http-bv-index-crlf2 bv 0 blen)))
    (cond
      ((and hit (<= hit *http-max-header-bytes*))
       (let* ((first-eol (%http-bv-index-crlf bv 0 hit))
              (line-end (if first-eol first-eol hit)))
         (if (<= line-end 0)
             (begin
               (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-400-resp* #f)))
               'close)
             (let ((sp1 (%http-bv-index-u8 bv 32 0 line-end)))
               (if (not sp1)
                   (begin
                     (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-400-resp* #f)))
                     'close)
                   (let ((sp2 (%http-bv-index-u8 bv 32 (+ sp1 1) line-end)))
                     (if (not sp2)
                         (begin
                           (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-400-resp* #f)))
                           'close)
                         (let* ((hdr-start (if first-eol (+ first-eol 2) hit))
                                (vstart (+ sp2 1))
                                (is-v10? (%http-bv-eq-range? bv vstart line-end *http-v10-bv*))
                                (meta (%http-parse-header-meta! bv hdr-start hit is-v10? meta-vec))
                                (close? (vector-ref meta 0))
                                (clen (vector-ref meta 1)))
                           (cond
                             ((< clen 0)
                              (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-400-resp* #f)))
                              'close)
                             ((> clen *http-max-body-bytes*)
                              (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-413-resp* #f)))
                              'close)
                             ((and (= clen 0) (= (+ hit 4) blen))
                              ;; Fast Data Plane path: ZERO allocations!
                              (%http-reset-request! req-vec bv 0 sp1 (+ sp1 1) sp2 hdr-start hit 0 sock *http-empty-bv*)
                              (let* ((raw-resp (handler req-vec))
                                     (resp (if (and (vector? raw-resp)
                                                    (= (vector-length raw-resp) 7)
                                                    (eq? (vector-ref raw-resp 0) '%http-resp))
                                               raw-resp
                                               *http-404-resp*))
                                     (eff-ka? (and (not close?) (not (vector-ref resp 5)))))
                                (socket-try-send-all sock (%http-serialize-response resp eff-ka?))
                                (if eff-ka? 'keep 'close)))
                             ((< (- blen (+ hit 4)) clen)
                              ;; Wait until full request body arrives before invoking handler
                              'need-more)
                             (else
                              ;; Slow path: pipelined bytes or complete POST body
                              (let* ((rest-start (+ hit 4))
                                     (head-rest (bytevector-copy bv rest-start blen)))
                                (%http-reset-request! req-vec bv 0 sp1 (+ sp1 1) sp2 hdr-start hit clen sock head-rest)
                                (let* ((raw-resp (handler req-vec))
                                       (resp (if (and (vector? raw-resp)
                                                      (= (vector-length raw-resp) 7)
                                                      (eq? (vector-ref raw-resp 0) '%http-resp))
                                                 raw-resp
                                                 *http-404-resp*))
                                       (base-ka? (and (not close?) (not (vector-ref resp 5))))
                                       (drain-ok?
                                        (if (and base-ka? (> clen 0) (eq? (vector-ref req-vec 10) 'unread))
                                            (if (http-request-body req-vec) #t #f)
                                            (not (eq? (vector-ref req-vec 10) 'eof-error))))
                                       (eff-ka? (and base-ka? drain-ok?)))
                                  (guard (ex (else #f))
                                    (tcp-send-all sock (%http-serialize-response resp eff-ka?)))
                                  (if eff-ka?
                                      (let ((rem (vector-ref req-vec 9)))
                                        (if (> (bytevector-length rem) 0) rem 'keep))
                                      'close)))))))))))))
      ((> blen *http-max-header-bytes*)
       (guard (ex (else #f)) (tcp-send-all sock (%http-serialize-response *http-431-resp* #f)))
       'close)
      (else
       'need-more))))

(define (%http-serve-epoll-data-plane port-arg handler max-conns max-active)
  (let ((epfd (socket-epoll-create)))
    (if (< epfd 0)
        (tcp-serve-concurrent port-arg (lambda (peer) (%http-serve-connection peer handler)) max-conns max-active)
        (let* ((cap (if max-active max-active *http-dp-default-max-active*))
               (srv (make-server-socket port-arg))
               (actual-port (socket-local-port srv))
               (srv-fd (socket-fd srv))
               (read-bv (make-bytevector *http-arena-read-cap* 0))
               (req-vec (make-vector 12 #f))
               (meta-vec (make-vector 2 #f))
               (ev-bv (make-bytevector *http-dp-ev-size* 0))
               (events-bv (make-bytevector (* *http-dp-max-events* *http-dp-ev-size*) 0))
               (fd-socks (make-vector *http-dp-max-fds* #f))
               (fd-leftovers (make-vector *http-dp-max-fds* #f)))
          (socket-set-nonblocking! srv #t)
          (%http-dp-store-u32-le! ev-bv 0 *http-dp-epollin*)
          (%http-dp-store-u32-le! ev-bv *http-dp-data-off* srv-fd)
          (socket-epoll-ctl! epfd *http-dp-epoll-ctl-add* srv-fd ev-bv)
          (tcp-print-listening! actual-port)
          (let ev-loop ((accepted 0))
            (if (and max-conns (>= accepted max-conns) (= (tcp-active-connections) 0))
                (begin
                  (guard (ex (else #f)) (socket-close-fd! epfd))
                  (guard (ex (else #f)) (socket-close srv))
                  #t)
                (let ((nev (socket-epoll-wait! epfd events-bv *http-dp-max-events* 100)))
                  (if (<= nev 0)
                      (ev-loop accepted)
                      (let proc-events ((i 0) (acc accepted))
                        (if (>= i nev)
                            (ev-loop acc)
                            (let* ((base (* i *http-dp-ev-size*))
                                   (cfd (%http-dp-load-u32-le events-bv (+ base *http-dp-data-off*))))
                              (if (= cfd srv-fd)
                                  (let accept-all ((a acc))
                                    (if (and max-conns (>= a max-conns))
                                        (proc-events (+ i 1) a)
                                        (let ((peer (socket-try-accept srv)))
                                          (if (not peer)
                                              (proc-events (+ i 1) a)
                                              (let ((pfd (socket-fd peer)))
                                                (if (or (>= (tcp-active-connections) cap)
                                                        (>= pfd *http-dp-max-fds*))
                                                    (begin
                                                      (guard (ex (else #f)) (socket-close peer))
                                                      (accept-all (if max-conns (+ a 1) 0)))
                                                    (begin
                                                      (socket-set-nonblocking! peer #t)
                                                      (guard (ex (else #f)) (socket-set-nodelay! peer #t))
                                                      (vector-set! fd-socks pfd peer)
                                                      (vector-set! fd-leftovers pfd #f)
                                                      (tcp-inc-active!)
                                                      (%http-dp-store-u32-le! ev-bv 0 *http-dp-epollin*)
                                                      (%http-dp-store-u32-le! ev-bv *http-dp-data-off* pfd)
                                                      (socket-epoll-ctl! epfd *http-dp-epoll-ctl-add* pfd ev-bv)
                                                      (accept-all (+ a 1)))))))))
                                  (let ((sock (vector-ref fd-socks cfd)))
                                    (if (not sock)
                                        (proc-events (+ i 1) acc)
                                        (let ((prev (vector-ref fd-leftovers cfd)))
                                          (if (not prev)
                                              (let ((n (socket-try-recv-into! sock read-bv 0 *http-read-chunk-size*)))
                                                (cond
                                                  ((= n -1) (proc-events (+ i 1) acc))
                                                  ((<= n 0)
                                                   (%http-dp-close-client! epfd fd-socks fd-leftovers cfd)
                                                   (proc-events (+ i 1) acc))
                                                  (else
                                                   (let ((outcome (%http-dp-process-buf sock handler read-bv n req-vec meta-vec)))
                                                     (cond
                                                       ((eq? outcome 'keep)
                                                        (proc-events (+ i 1) acc))
                                                       ((eq? outcome 'close)
                                                        (%http-dp-close-client! epfd fd-socks fd-leftovers cfd)
                                                        (proc-events (+ i 1) acc))
                                                       ((eq? outcome 'need-more)
                                                        (vector-set! fd-leftovers cfd (bytevector-copy read-bv 0 n))
                                                        (proc-events (+ i 1) acc))
                                                       (else
                                                        (let drain-loop ((rem outcome))
                                                          (let ((rlen (bytevector-length rem)))
                                                            (let ((r2 (%http-dp-process-buf sock handler rem rlen req-vec meta-vec)))
                                                              (cond
                                                                ((eq? r2 'keep)
                                                                 (vector-set! fd-leftovers cfd #f))
                                                                ((eq? r2 'close)
                                                                 (%http-dp-close-client! epfd fd-socks fd-leftovers cfd))
                                                                ((eq? r2 'need-more)
                                                                 (vector-set! fd-leftovers cfd rem))
                                                                (else (drain-loop r2))))))
                                                        (proc-events (+ i 1) acc)))))))
                                              (let ((n (socket-try-recv-into! sock read-bv 0 *http-read-chunk-size*)))
                                                (cond
                                                  ((= n -1) (proc-events (+ i 1) acc))
                                                  ((<= n 0)
                                                   (%http-dp-close-client! epfd fd-socks fd-leftovers cfd)
                                                   (proc-events (+ i 1) acc))
                                                  (else
                                                   (let ((merged (bytevector-append prev (bytevector-copy read-bv 0 n))))
                                                     (let drain-loop ((rem merged))
                                                       (let ((rlen (bytevector-length rem)))
                                                         (let ((r2 (%http-dp-process-buf sock handler rem rlen req-vec meta-vec)))
                                                           (cond
                                                             ((eq? r2 'keep)
                                                              (vector-set! fd-leftovers cfd #f))
                                                             ((eq? r2 'close)
                                                              (%http-dp-close-client! epfd fd-socks fd-leftovers cfd))
                                                             ((eq? r2 'need-more)
                                                              (vector-set! fd-leftovers cfd rem))
                                                             (else (drain-loop r2))))))
                                                     (proc-events (+ i 1) acc)))))))))))))))))))))

(define (http-serve-seq port-arg handler max-conns)
  (tcp-serve-seq port-arg (lambda (peer) (%http-serve-connection peer handler)) max-conns))

(define (http-serve-concurrent port-arg handler max-conns max-active)
  (tcp-serve-concurrent port-arg (lambda (peer) (%http-serve-connection peer handler)) max-conns max-active))

(define (http-serve-concurrent-workers port-arg handler max-conns max-active workers)
  (tcp-serve-concurrent-workers port-arg (lambda (peer) (%http-serve-connection peer handler)) max-conns max-active workers))

(define (run-http-server-cli handler)
  (run-tcp-seq-cli (lambda (peer) (%http-serve-connection peer handler))))

(define (run-http-concurrent-cli handler max-active)
  (let* ((cfg (tcp-parse-cli-args))
         (port-arg (vector-ref cfg 0))
         (max-conns (vector-ref cfg 1))
         (workers (vector-ref cfg 2)))
    (if (<= workers 1)
        (%http-serve-epoll-data-plane port-arg handler max-conns max-active)
        (tcp-serve-concurrent-workers port-arg (lambda (peer) (%http-serve-connection peer handler)) max-conns max-active workers))))
