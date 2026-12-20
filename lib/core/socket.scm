;;; =======================================================================
;;; Proteus Standard Library: Basic Socket Interface (SRFI 106)
;;; Zero-libc Direct Linux Syscall Implementation (DSN-38 §4.2 / Issue #1116)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. SRFI 106 & Linux Socket Constants
;; -----------------------------------------------------------------------

(define *af-unspec* 0)
(define *af-inet* 2)
(define *af-inet6* 10)

(define *sock-stream* 1)
(define *sock-dgram* 2)

(define *ai-passive* 1)
(define *ai-canonname* 2)
(define *ai-numerichost* 4)
(define *ai-v4mapped* 8)
(define *ai-all* 16)
(define *ai-addrconfig* 32)
(define *ai-numericserv* 1024)

(define *ipproto-ip* 0)
(define *ipproto-tcp* 6)
(define *ipproto-udp* 17)

(define *shut-rd* 0)
(define *shut-wr* 1)
(define *shut-rdwr* 2)

(define *msg-oob* 1)
(define *msg-peek* 2)
(define *msg-waitall* 256)

;; Internal Linux kernel constants (not exported by SRFI 106)
(define *sock-cloexec* 524288)   ; 0x80000
(define *msg-nosignal* 16384)    ; 0x4000
(define *sol-socket* 1)
(define *so-reuseaddr* 2)
(define *so-reuseport* 15)
(define *tcp-nodelay* 1)
(define *f-setfd* 2)
(define *f-getfl* 3)
(define *f-setfl* 4)
(define *fd-cloexec* 1)
(define *o-nonblock* 2048)
(define *eintr* -4)
(define *eagain* -11)
(define *enosys* -38)

;; -----------------------------------------------------------------------
;; §2. Flag Helpers
;; -----------------------------------------------------------------------

(define (socket-merge-flags . flags)
  (let loop ((xs flags) (acc 0))
    (if (null? xs)
        acc
        (loop (cdr xs) (bitwise-ior acc (car xs))))))

(define (socket-purge-flags base . flags)
  (let ((mask (let loop ((xs flags) (acc 0))
                (if (null? xs)
                    acc
                    (loop (cdr xs) (bitwise-ior acc (car xs)))))))
    (bitwise-and base (bitwise-not mask))))

;; -----------------------------------------------------------------------
;; §3. Socket Record Representation
;; Tag: '%srfi-106-socket
;; Slots: fd, family, socktype, protocol, open-cell, close-cell, in-cell, out-cell
;; -----------------------------------------------------------------------

(define (%make-socket-record fd family socktype protocol)
  (vector '%srfi-106-socket
          fd
          family
          socktype
          protocol
          (cons #t '())
          (cons 1 '())
          (cons #f '())
          (cons #f '())))

(define (socket? obj)
  (and (vector? obj)
       (= (vector-length obj) 9)
       (eq? (vector-ref obj 0) '%srfi-106-socket)))

(define (%socket-fd sock)
  (vector-ref sock 1))

(define (%socket-family sock)
  (vector-ref sock 2))

(define (%socket-open-cell sock)
  (vector-ref sock 5))

(define (%socket-close-cell sock)
  (vector-ref sock 6))

(define (%socket-in-cell sock)
  (vector-ref sock 7))

(define (%socket-out-cell sock)
  (vector-ref sock 8))

(define (%socket-open? sock)
  (and (socket? sock) (car (%socket-open-cell sock))))

(define (%check-socket who sock)
  (if (not (socket? sock))
      (error (string-append who ": expected socket") sock))
  (if (not (car (%socket-open-cell sock)))
      (raise (list 'file-error (string-append who ": socket is closed") sock))))

;; -----------------------------------------------------------------------
;; §4. Pure Scheme Address & Port Parsing (IPv4 / IPv6 / /etc/hosts)
;; -----------------------------------------------------------------------

(define (%socket-string-index-from s ch start)
  (let ((len (string-length s)))
    (let loop ((i start))
      (cond
        ((>= i len) #f)
        ((char=? (string-ref s i) ch) i)
        (else (loop (+ i 1)))))))

(define (%socket-split-char s ch)
  (let ((len (string-length s)))
    (let loop ((start 0) (acc '()))
      (let ((idx (%socket-string-index-from s ch start)))
        (if idx
            (loop (+ idx 1) (cons (substring s start idx) acc))
            (reverse (cons (substring s start len) acc)))))))

(define (%socket-parse-dec-u8 s)
  (let ((len (string-length s)))
    (if (or (= len 0) (> len 3))
        #f
        (let loop ((i 0) (val 0))
          (if (>= i len)
              (if (and (>= val 0) (<= val 255)) val #f)
              (let* ((c (string-ref s i))
                     (d (- (char->integer c) 48)))
                (if (or (< d 0) (> d 9))
                    #f
                    (loop (+ i 1) (+ (* val 10) d)))))))))

(define (%socket-parse-ipv4 s)
  (and (string? s)
       (let ((parts (%socket-split-char s #\.)))
         (if (not (= (length parts) 4))
             #f
             (let ((a (%socket-parse-dec-u8 (car parts)))
                   (b (%socket-parse-dec-u8 (cadr parts)))
                   (c (%socket-parse-dec-u8 (caddr parts)))
                   (d (%socket-parse-dec-u8 (cadddr parts))))
               (if (and a b c d)
                   (let ((bv (make-bytevector 4 0)))
                     (bytevector-u8-set! bv 0 a)
                     (bytevector-u8-set! bv 1 b)
                     (bytevector-u8-set! bv 2 c)
                     (bytevector-u8-set! bv 3 d)
                     bv)
                   #f))))))

(define (%socket-hex-val ch)
  (let ((n (char->integer ch)))
    (cond
      ((and (>= n 48) (<= n 57)) (- n 48))
      ((and (>= n 65) (<= n 70)) (+ 10 (- n 65)))
      ((and (>= n 97) (<= n 102)) (+ 10 (- n 97)))
      (else #f))))

(define (%socket-parse-hex-u16 s)
  (let ((len (string-length s)))
    (if (or (= len 0) (> len 4))
        #f
        (let loop ((i 0) (val 0))
          (if (>= i len)
              val
              (let ((d (%socket-hex-val (string-ref s i))))
                (if (not d)
                    #f
                    (loop (+ i 1) (+ (* val 16) d)))))))))

(define (%socket-parse-ipv6-groups gs)
  (let loop ((xs gs) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((v (%socket-parse-hex-u16 (car xs))))
          (if (not v)
              #f
              (loop (cdr xs) (cons v acc)))))))

(define (%socket-parse-ipv6 s)
  (and (string? s)
       (> (string-length s) 0)
       (let* ((len (string-length s))
              ;; Check for "::" compressed zero marker
              (dc-pos (let loop ((i 0))
                        (cond
                          ((>= (+ i 1) len) #f)
                          ((and (char=? (string-ref s i) #\:)
                                (char=? (string-ref s (+ i 1)) #\:))
                           i)
                          (else (loop (+ i 1)))))))
         (let ((words
                 (if (not dc-pos)
                     (let ((parts (%socket-split-char s #\:)))
                       (if (= (length parts) 8)
                           (%socket-parse-ipv6-groups parts)
                           #f))
                     (let* ((left-str (substring s 0 dc-pos))
                            (right-str (substring s (+ dc-pos 2) len))
                            ;; Reject multiple "::"
                            (has-extra-dc
                              (let chk ((i 0) (rlen (string-length right-str)))
                                (cond
                                  ((>= (+ i 1) rlen) #f)
                                  ((and (char=? (string-ref right-str i) #\:)
                                        (char=? (string-ref right-str (+ i 1)) #\:))
                                   #t)
                                  (else (chk (+ i 1) rlen))))))
                       (if has-extra-dc
                           #f
                           (let* ((lwords (if (= (string-length left-str) 0)
                                              '()
                                              (%socket-parse-ipv6-groups (%socket-split-char left-str #\:))))
                                  (rwords (if (= (string-length right-str) 0)
                                              '()
                                              (%socket-parse-ipv6-groups (%socket-split-char right-str #\:)))))
                             (if (or (not lwords) (not rwords))
                                 #f
                                 (let ((total (+ (length lwords) (length rwords))))
                                   (if (> total 7)
                                       #f
                                       (let zfill ((z (- 8 total)) (mid rwords))
                                         (if (<= z 0)
                                             (append lwords mid)
                                             (zfill (- z 1) (cons 0 mid)))))))))))))
           (if (and words (= (length words) 8))
               (let ((bv (make-bytevector 16 0)))
                 (let loop ((i 0) (ws words))
                   (if (null? ws)
                       bv
                       (let ((w (car ws))
                             (off (* i 2)))
                         (bytevector-u8-set! bv off (quotient w 256))
                         (bytevector-u8-set! bv (+ off 1) (modulo w 256))
                         (loop (+ i 1) (cdr ws))))))
               #f)))))

(define (%socket-parse-port service)
  (cond
    ((integer? service)
     (if (and (>= service 0) (<= service 65535))
         service
         (error "socket: port out of range (0..65535)" service)))
    ((string? service)
     (cond
       ((string=? service "http") 80)
       ((string=? service "https") 443)
       (else
        (let ((n (string->number service)))
          (if (and (integer? n) (exact? n) (>= n 0) (<= n 65535))
              n
              (error "socket: invalid service/port" service))))))
    (else
     (error "socket: expected integer or string service/port" service))))

(define (%socket-ascii-whitespace? ch)
  (or (char=? ch #\space)
      (char=? ch #\tab)
      (char=? ch #\return)))

(define (%socket-split-hosts-tokens line)
  (let ((len (string-length line)))
    (let loop ((i 0) (tok-start #f) (acc '()))
      (cond
        ((>= i len)
         (reverse (if tok-start
                      (cons (substring line tok-start i) acc)
                      acc)))
        ((char=? (string-ref line i) #\#)
         (reverse (if tok-start
                      (cons (substring line tok-start i) acc)
                      acc)))
        ((%socket-ascii-whitespace? (string-ref line i))
         (if tok-start
             (loop (+ i 1) #f (cons (substring line tok-start i) acc))
             (loop (+ i 1) #f acc)))
        (else
         (loop (+ i 1) (if tok-start tok-start i) acc))))))

(define (%socket-lookup-etc-hosts host want-family)
  (if (not (file-exists? "/etc/hosts"))
      #f
      (guard (ex (else #f))
        (let ((p (open-input-file "/etc/hosts")))
          (let loop ()
            (let ((line (read-line p)))
              (if (eof-object? line)
                  (begin (close-input-port p) #f)
                  (let ((toks (%socket-split-hosts-tokens line)))
                    (if (and (pair? toks) (pair? (cdr toks)) (member host (cdr toks)))
                        (let* ((addr-str (car toks))
                               (v4 (%socket-parse-ipv4 addr-str))
                               (v6 (%socket-parse-ipv6 addr-str)))
                          (cond
                            ((and v4 (or (= want-family *af-inet*) (= want-family *af-unspec*)))
                             (close-input-port p)
                             (cons *af-inet* v4))
                            ((and v6 (or (= want-family *af-inet6*) (= want-family *af-unspec*)))
                             (close-input-port p)
                             (cons *af-inet6* v6))
                            (else (loop))))
                        (loop))))))))))

(define (%socket-resolve-addr node service want-family)
  (let ((port (%socket-parse-port service)))
    (cond
      ((not node)
       (if (= want-family *af-inet6*)
           (cons *af-inet6* (%socket-encode-sockaddr-in6 (make-bytevector 16 0) port))
           (cons *af-inet* (%socket-encode-sockaddr-in (make-bytevector 4 0) port))))
      ((not (string? node))
       (error "socket: expected hostname/IP string or #f" node))
      ((string=? node "0.0.0.0")
       (if (= want-family *af-inet6*)
           (error "socket: IPv4 address incompatible with AF_INET6" node)
           (cons *af-inet* (%socket-encode-sockaddr-in (make-bytevector 4 0) port))))
      ((string=? node "::")
       (if (= want-family *af-inet*)
           (error "socket: IPv6 address incompatible with AF_INET" node)
           (cons *af-inet6* (%socket-encode-sockaddr-in6 (make-bytevector 16 0) port))))
      ((string=? node "localhost")
       (if (= want-family *af-inet6*)
           (cons *af-inet6* (%socket-encode-sockaddr-in6 (%socket-parse-ipv6 "::1") port))
           (cons *af-inet* (%socket-encode-sockaddr-in (%socket-parse-ipv4 "127.0.0.1") port))))
      (else
       (let ((v4 (%socket-parse-ipv4 node)))
         (if v4
             (if (= want-family *af-inet6*)
                 (error "socket: IPv4 address incompatible with AF_INET6" node)
                 (cons *af-inet* (%socket-encode-sockaddr-in v4 port)))
             (let ((v6 (%socket-parse-ipv6 node)))
               (if v6
                   (if (= want-family *af-inet*)
                       (error "socket: IPv6 address incompatible with AF_INET" node)
                       (cons *af-inet6* (%socket-encode-sockaddr-in6 v6 port)))
                   (let ((found (%socket-lookup-etc-hosts node want-family)))
                     (if found
                         (if (= (car found) *af-inet6*)
                             (cons *af-inet6* (%socket-encode-sockaddr-in6 (cdr found) port))
                             (cons *af-inet* (%socket-encode-sockaddr-in (cdr found) port)))
                         (error "socket: cannot resolve host address" node)))))))))))

(define (%socket-encode-sockaddr-in ip4-bv port)
  (let ((sa (make-bytevector 16 0)))
    ;; struct sockaddr_in: family (u16 LE = 2), port (u16 BE), addr (4B), zero (8B)
    (bytevector-u8-set! sa 0 2)
    (bytevector-u8-set! sa 1 0)
    (bytevector-u8-set! sa 2 (quotient port 256))
    (bytevector-u8-set! sa 3 (modulo port 256))
    (bytevector-copy! sa 4 ip4-bv 0 4)
    sa))

(define (%socket-encode-sockaddr-in6 ip6-bv port)
  (let ((sa (make-bytevector 28 0)))
    ;; struct sockaddr_in6: family (u16 LE = 10), port (u16 BE), flowinfo (4B), addr (16B), scope (4B)
    (bytevector-u8-set! sa 0 10)
    (bytevector-u8-set! sa 1 0)
    (bytevector-u8-set! sa 2 (quotient port 256))
    (bytevector-u8-set! sa 3 (modulo port 256))
    (bytevector-copy! sa 8 ip6-bv 0 16)
    sa))

(define (%socket-make-u32-le-bv val)
  (let ((bv (make-bytevector 4 0)))
    (bytevector-u8-set! bv 0 (modulo val 256))
    (bytevector-u8-set! bv 1 (modulo (quotient val 256) 256))
    (bytevector-u8-set! bv 2 (modulo (quotient val 65536) 256))
    (bytevector-u8-set! bv 3 (modulo (quotient val 16777216) 256))
    bv))

(define *socket-u32-one* (%socket-make-u32-le-bv 1))
(define *socket-u32-zero* (%socket-make-u32-le-bv 0))

;; -----------------------------------------------------------------------
;; §5. Socket Constructors & Lifecycle Procedures
;; -----------------------------------------------------------------------

(define (%socket-open-raw family socktype protocol)
  (let ((fd (sys-socket family (bitwise-ior socktype *sock-cloexec*) protocol)))
    (cond
      ((>= fd 0) fd)
      ((= fd *enosys*)
       (let ((fd2 (sys-socket family socktype protocol)))
         (if (< fd2 0)
             (raise (list 'file-error "socket: sys-socket failed" fd2))
             (begin
               (sys-fcntl fd2 *f-setfd* *fd-cloexec*)
               fd2))))
      (else
       (raise (list 'file-error "socket: sys-socket failed" fd))))))

(define make-client-socket
  (case-lambda
    ((node service)
     (make-client-socket node service *af-inet* *sock-stream* 0 *ipproto-ip*))
    ((node service ai-family)
     (make-client-socket node service ai-family *sock-stream* 0 *ipproto-ip*))
    ((node service ai-family ai-socktype)
     (make-client-socket node service ai-family ai-socktype 0 *ipproto-ip*))
    ((node service ai-family ai-socktype ai-flags)
     (make-client-socket node service ai-family ai-socktype ai-flags *ipproto-ip*))
    ((node service ai-family ai-socktype ai-flags ai-protocol)
     (let* ((resolved (%socket-resolve-addr node service ai-family))
            (fam (car resolved))
            (sa (cdr resolved))
            (fd (%socket-open-raw fam ai-socktype ai-protocol)))
       (let ((ret (let loop ()
                    (let ((r (sys-connect fd sa (bytevector-length sa))))
                      (if (= r *eintr*) (loop) r)))))
         (if (< ret 0)
             (begin
               (sys-close fd)
               (raise (list 'file-error "make-client-socket: connect failed" ret node service)))
             (%make-socket-record fd fam ai-socktype ai-protocol)))))))

(define make-server-socket
  (case-lambda
    ((service)
     (make-server-socket service *af-inet* *sock-stream* *ipproto-ip* #f))
    ((service ai-family)
     (make-server-socket service ai-family *sock-stream* *ipproto-ip* #f))
    ((service ai-family ai-socktype)
     (make-server-socket service ai-family ai-socktype *ipproto-ip* #f))
    ((service ai-family ai-socktype ai-protocol)
     (make-server-socket service ai-family ai-socktype ai-protocol #f))
    ((service ai-family ai-socktype ai-protocol reuseport?)
     (let* ((resolved (%socket-resolve-addr #f service ai-family))
            (fam (car resolved))
            (sa (cdr resolved))
            (fd (%socket-open-raw fam ai-socktype ai-protocol)))
       (sys-setsockopt fd *sol-socket* *so-reuseaddr* *socket-u32-one* 4)
       (if reuseport?
           (let ((rrc (sys-setsockopt fd *sol-socket* *so-reuseport* *socket-u32-one* 4)))
             (if (< rrc 0)
                 (begin
                   (sys-close fd)
                   (raise (list 'file-error "make-server-socket: setsockopt SO_REUSEPORT failed" rrc service))))))
       (let ((bret (sys-bind fd sa (bytevector-length sa))))
         (if (< bret 0)
             (begin
               (sys-close fd)
               (raise (list 'file-error "make-server-socket: bind failed" bret service)))
             (if (= ai-socktype *sock-stream*)
                 (let ((lret (sys-listen fd 4096)))
                   (if (< lret 0)
                       (begin
                         (sys-close fd)
                         (raise (list 'file-error "make-server-socket: listen failed" lret)))
                       (%make-socket-record fd fam ai-socktype ai-protocol)))
                 (%make-socket-record fd fam ai-socktype ai-protocol))))))))

(define make-server-socket-reuseport
  (case-lambda
    ((service)
     (make-server-socket service *af-inet* *sock-stream* *ipproto-ip* #t))
    ((service ai-family)
     (make-server-socket service ai-family *sock-stream* *ipproto-ip* #t))
    ((service ai-family ai-socktype)
     (make-server-socket service ai-family ai-socktype *ipproto-ip* #t))
    ((service ai-family ai-socktype ai-protocol)
     (make-server-socket service ai-family ai-socktype ai-protocol #t))))

;; Non-blocking I/O hooks installed by concurrent runtimes (e.g. SRFI 18 epoll park)
(define *socket-wait-readable-hook* (cons #f '()))
(define *socket-wait-writable-hook* (cons #f '()))
(define *socket-close-hook* (cons #f '()))

(define socket-set-wait-hooks!
  (case-lambda
    ((read-fn write-fn)
     (set-car! *socket-wait-readable-hook* read-fn)
     (set-car! *socket-wait-writable-hook* write-fn)
     #t)
    ((read-fn write-fn close-fn)
     (set-car! *socket-wait-readable-hook* read-fn)
     (set-car! *socket-wait-writable-hook* write-fn)
     (set-car! *socket-close-hook* close-fn)
     #t)))

(define (socket-set-nonblocking! sock enable?)
  (%check-socket "socket-set-nonblocking!" sock)
  (let* ((fd (%socket-fd sock))
         (flags (sys-fcntl fd *f-getfl* 0)))
    (if (< flags 0)
        (raise (list 'file-error "socket-set-nonblocking!: fcntl F_GETFL failed" fd flags))
        (let* ((next (if enable?
                         (bitwise-ior flags *o-nonblock*)
                         (bitwise-and flags (bitwise-not *o-nonblock*))))
               (rc (sys-fcntl fd *f-setfl* next)))
          (if (< rc 0)
              (raise (list 'file-error "socket-set-nonblocking!: fcntl F_SETFL failed" fd rc))
              #t)))))

(define (socket-set-nodelay! sock enable?)
  (%check-socket "socket-set-nodelay!" sock)
  (let* ((fd (%socket-fd sock))
         (val-bv (if enable? *socket-u32-one* *socket-u32-zero*))
         (rc (sys-setsockopt fd *ipproto-tcp* *tcp-nodelay* val-bv 4)))
    (if (< rc 0)
        (raise (list 'file-error "socket-set-nodelay!: setsockopt TCP_NODELAY failed" fd rc))
        #t)))

(define (socket-set-reuseport! sock enable?)
  (%check-socket "socket-set-reuseport!" sock)
  (let* ((fd (%socket-fd sock))
         (val-bv (if enable? *socket-u32-one* *socket-u32-zero*))
         (rc (sys-setsockopt fd *sol-socket* *so-reuseport* val-bv 4)))
    (if (< rc 0)
        (raise (list 'file-error "socket-set-reuseport!: setsockopt SO_REUSEPORT failed" fd rc))
        #t)))

(define (socket-get-reuseport sock)
  (%check-socket "socket-get-reuseport" sock)
  (let* ((fd (%socket-fd sock))
         (val-bv (make-bytevector 4 0))
         (len-bv (%socket-make-u32-le-bv 4))
         (rc (sys-getsockopt fd *sol-socket* *so-reuseport* val-bv len-bv)))
    (if (< rc 0)
        (raise (list 'file-error "socket-get-reuseport: getsockopt SO_REUSEPORT failed" fd rc))
        (not (= 0 (bitwise-ior
                    (bitwise-ior (bytevector-u8-ref val-bv 0) (bytevector-u8-ref val-bv 1))
                    (bitwise-ior (bytevector-u8-ref val-bv 2) (bytevector-u8-ref val-bv 3))))))))

(define (socket-accept sock)
  (%check-socket "socket-accept" sock)
  (let ((fd (%socket-fd sock))
        (fam (%socket-family sock))
        (sa (make-bytevector 32 0))
        (len-bv (%socket-make-u32-le-bv 32)))
    (let loop ()
      (let ((cfd (sys-accept4 fd sa len-bv *sock-cloexec*)))
        (cond
          ((>= cfd 0)
           (%make-socket-record cfd fam *sock-stream* *ipproto-tcp*))
          ((= cfd *eintr*)
           (loop))
          ((= cfd *eagain*)
           (let ((hk (car *socket-wait-readable-hook*)))
             (if (procedure? hk)
                 (begin
                   (hk fd)
                   (loop))
                 (raise (list 'file-error "socket-accept: accept4 would block" cfd)))))
          ((= cfd *enosys*)
           (let ((cfd2 (sys-accept fd sa len-bv)))
             (cond
               ((>= cfd2 0)
                (sys-fcntl cfd2 *f-setfd* *fd-cloexec*)
                (%make-socket-record cfd2 fam *sock-stream* *ipproto-tcp*))
               ((= cfd2 *eintr*)
                (loop))
               ((= cfd2 *eagain*)
                (let ((hk (car *socket-wait-readable-hook*)))
                  (if (procedure? hk)
                      (begin
                        (hk fd)
                        (loop))
                      (raise (list 'file-error "socket-accept: accept would block" cfd2)))))
               (else
                (raise (list 'file-error "socket-accept: accept failed" cfd2))))))
          (else
           (raise (list 'file-error "socket-accept: accept4 failed" cfd))))))))

;; -----------------------------------------------------------------------
;; §6. Socket Data Transfer (Single-Recv & MSG_NOSIGNAL Short-Send Loop)
;; -----------------------------------------------------------------------

(define *socket-empty-bv* (make-bytevector 0))
(define *socket-recv-scratch* (make-bytevector 4096 0))

(define socket-recv
  (case-lambda
    ((sock size)
     (socket-recv sock size 0))
    ((sock size flags)
     (%check-socket "socket-recv" sock)
     (if (or (not (integer? size)) (< size 0))
         (error "socket-recv: expected non-negative integer size" size))
     (if (= size 0)
         *socket-empty-bv*
         (let* ((fd (%socket-fd sock))
                (small? (<= size 4096))
                (buf (if small? *socket-recv-scratch* (make-bytevector size 0))))
           (let loop ()
             (let ((n (sys-recvfrom fd buf size flags #f 0)))
               (cond
                 ((= n *eintr*)
                  (loop))
                 ((= n *eagain*)
                  (let ((hk (car *socket-wait-readable-hook*)))
                    (if (procedure? hk)
                        (begin
                          (hk fd)
                          (loop))
                        *socket-empty-bv*)))
                 ((= n 0)
                  *socket-empty-bv*)
                 ((< n 0)
                  (raise (list 'file-error "socket-recv: recvfrom failed" fd n)))
                 (small?
                  ;; Copy exact received slice so *socket-recv-scratch* is never aliased (CWE-416)
                  (bytevector-copy buf 0 n))
                 ((= n size)
                  buf)
                 (else
                  (bytevector-copy buf 0 n))))))))))

(define socket-recv-into!
  (case-lambda
    ((sock buf offset maxlen)
     (socket-recv-into! sock buf offset maxlen 0))
    ((sock buf offset maxlen flags)
     (%check-socket "socket-recv-into!" sock)
     (if (not (bytevector? buf))
         (error "socket-recv-into!: expected bytevector" buf))
     (let ((blen (bytevector-length buf)))
       (if (or (not (integer? offset)) (< offset 0)
               (not (integer? maxlen)) (< maxlen 0)
               (> (+ offset maxlen) blen))
           (error "socket-recv-into!: out-of-bounds slice (CWE-125/CWE-787)" offset maxlen blen))
       (if (= maxlen 0)
           0
           (let* ((fd (%socket-fd sock))
                  (direct? (= offset 0))
                  (cap (if direct? maxlen (if (< maxlen 4096) maxlen 4096)))
                  (target (if direct? buf *socket-recv-scratch*)))
             (let loop ()
               (let ((n (sys-recvfrom fd target cap flags #f 0)))
                 (cond
                   ((= n *eintr*)
                    (loop))
                   ((= n *eagain*)
                    (let ((hk (car *socket-wait-readable-hook*)))
                      (if (procedure? hk)
                          (begin
                            (hk fd)
                            (loop))
                          0)))
                   ((= n 0)
                    0)
                   ((< n 0)
                    (raise (list 'file-error "socket-recv-into!: recvfrom failed" fd n)))
                   (direct?
                    n)
                   (else
                    (bytevector-copy! buf offset target 0 n)
                    n))))))))))

(define socket-send-range
  (case-lambda
    ((sock bv offset len)
     (socket-send-range sock bv offset len 0))
    ((sock bv offset len flags)
     (%check-socket "socket-send-range" sock)
     (if (not (bytevector? bv))
         (error "socket-send-range: expected bytevector" bv))
     (let ((blen (bytevector-length bv)))
       (if (or (not (integer? offset)) (< offset 0)
               (not (integer? len)) (< len 0)
               (> (+ offset len) blen))
           (error "socket-send-range: out-of-bounds slice (CWE-125/CWE-787)" offset len blen))
       (if (= len 0)
           0
           (let ((fd (%socket-fd sock))
                 (send-flags (bitwise-ior flags *msg-nosignal*)))
             (let loop ((sent 0))
               (if (>= sent len)
                   sent
                   (let* ((cur (+ offset sent))
                          (rem (- len sent))
                          (slice (if (= cur 0) bv (cons bv cur)))
                          (n (sys-sendto fd slice rem send-flags #f 0)))
                     (cond
                       ((> n 0)
                        (loop (+ sent n)))
                       ((= n *eintr*)
                        (loop sent))
                       ((= n *eagain*)
                        (let ((hk (car *socket-wait-writable-hook*)))
                          (if (procedure? hk)
                              (begin
                                (hk fd)
                                (loop sent))
                              (raise (list 'file-error "socket-send-range: sendto would block" fd n)))))
                       (else
                        (raise (list 'file-error "socket-send-range: sendto failed" fd n)))))))))))))

(define socket-send
  (case-lambda
    ((sock bv)
     (socket-send sock bv 0))
    ((sock bv flags)
     (%check-socket "socket-send" sock)
     (if (not (bytevector? bv))
         (error "socket-send: expected bytevector" bv))
     (let ((fd (%socket-fd sock))
           (total (bytevector-length bv))
           (send-flags (bitwise-ior flags *msg-nosignal*)))
       (if (= total 0)
           0
           (let loop ((sent 0))
             (if (>= sent total)
                 sent
                 (let* ((rem (- total sent))
                        (slice (if (= sent 0) bv (cons bv sent)))
                        (n (sys-sendto fd slice rem send-flags #f 0)))
                   (cond
                     ((> n 0)
                      (loop (+ sent n)))
                     ((= n *eintr*)
                      (loop sent))
                     ((= n *eagain*)
                      (let ((hk (car *socket-wait-writable-hook*)))
                        (if (procedure? hk)
                            (begin
                              (hk fd)
                              (loop sent))
                            (raise (list 'file-error "socket-send: sendto would block" fd n)))))
                     (else
                      (raise (list 'file-error "socket-send: sendto failed" fd n))))))))))))

;; -----------------------------------------------------------------------
;; §7. Socket Shutdown, Close & Shared-FD R7RS Ports
;; -----------------------------------------------------------------------

(define (socket-shutdown sock how)
  (%check-socket "socket-shutdown" sock)
  (let ((ret (sys-shutdown (%socket-fd sock) how)))
    (if (< ret 0)
        (raise (list 'file-error "socket-shutdown: shutdown failed" ret how))
        #t)))

(define (socket-close sock)
  (if (not (socket? sock))
      (error "socket-close: expected socket" sock))
  (let ((open-cell (%socket-open-cell sock)))
    (if (car open-cell)
        (begin
          (set-car! open-cell #f)
          (let* ((close-cell (%socket-close-cell sock))
                 (rem (- (car close-cell) 1)))
            (set-car! close-cell rem)
            (if (<= rem 0)
                (let ((fd (%socket-fd sock)))
                  (let ((chk (car *socket-close-hook*)))
                    (if (procedure? chk) (chk fd)))
                  (sys-close fd)))
            #t))
        #t)))

(define (socket-input-port sock)
  (%check-socket "socket-input-port" sock)
  (let ((in-cell (%socket-in-cell sock)))
    (or (car in-cell)
        (let ((close-cell (%socket-close-cell sock)))
          (set-car! close-cell (+ (car close-cell) 1))
          (let ((p (%open-fd-input-port (%socket-fd sock) close-cell "<socket-input>")))
            (set-car! in-cell p)
            p)))))

(define (socket-output-port sock)
  (%check-socket "socket-output-port" sock)
  (let ((out-cell (%socket-out-cell sock)))
    (or (car out-cell)
        (let ((close-cell (%socket-close-cell sock)))
          (set-car! close-cell (+ (car close-cell) 1))
          (let ((p (%open-fd-output-port (%socket-fd sock) close-cell "<socket-output>")))
            (set-car! out-cell p)
            p)))))

(define (call-with-socket sock proc)
  (if (not (socket? sock))
      (error "call-with-socket: expected socket" sock))
  (guard (ex (else (socket-close sock) (raise ex)))
    (let ((res (proc sock)))
      (socket-close sock)
      res)))

(define (socket-local-port sock)
  (%check-socket "socket-local-port" sock)
  (let ((sa (make-bytevector 32 0))
        (len-bv (%socket-make-u32-le-bv 32)))
    (let ((ret (sys-getsockname (%socket-fd sock) sa len-bv)))
      (if (< ret 0)
          (raise (list 'file-error "socket-local-port: getsockname failed" ret))
          (+ (* (bytevector-u8-ref sa 2) 256)
             (bytevector-u8-ref sa 3))))))

;; -----------------------------------------------------------------------
;; §8. Zero-Alloc Synapse Data Plane Epoll & Non-Blocking Helpers (#1139)
;; -----------------------------------------------------------------------

(define (socket-fd sock)
  (%check-socket "socket-fd" sock)
  (%socket-fd sock))

(define (socket-realtime-sec)
  (sys-clock-realtime-sec))

(define *socket-accept-sa-scratch* (make-bytevector 32 0))
(define *socket-accept-len-scratch* (%socket-make-u32-le-bv 32))

(define (socket-try-accept sock)
  (%check-socket "socket-try-accept" sock)
  (let ((fd (%socket-fd sock))
        (fam (%socket-family sock)))
    (bytevector-u8-set! *socket-accept-len-scratch* 0 32)
    (bytevector-u8-set! *socket-accept-len-scratch* 1 0)
    (bytevector-u8-set! *socket-accept-len-scratch* 2 0)
    (bytevector-u8-set! *socket-accept-len-scratch* 3 0)
    (let loop ()
      (let ((cfd (sys-accept4 fd *socket-accept-sa-scratch* *socket-accept-len-scratch* *sock-cloexec*)))
        (cond
          ((>= cfd 0)
           (%make-socket-record cfd fam *sock-stream* *ipproto-tcp*))
          ((= cfd *eintr*) (loop))
          ((= cfd *eagain*) #f)
          ((= cfd *enosys*)
           (let ((cfd2 (sys-accept fd *socket-accept-sa-scratch* *socket-accept-len-scratch*)))
             (cond
               ((>= cfd2 0)
                (sys-fcntl cfd2 *f-setfd* *fd-cloexec*)
                (%make-socket-record cfd2 fam *sock-stream* *ipproto-tcp*))
               ((= cfd2 *eintr*) (loop))
               ((= cfd2 *eagain*) #f)
               (else #f))))
          (else #f))))))

(define (socket-try-recv-into! sock buf offset maxlen)
  (%check-socket "socket-try-recv-into!" sock)
  (if (not (bytevector? buf))
      (error "socket-try-recv-into!: expected bytevector" buf))
  (let ((blen (bytevector-length buf)))
    (if (or (not (integer? offset)) (< offset 0)
            (not (integer? maxlen)) (< maxlen 0)
            (> (+ offset maxlen) blen))
        (error "socket-try-recv-into!: out-of-bounds slice (CWE-125/CWE-787)" offset maxlen blen))
    (if (= maxlen 0)
        0
        (let* ((fd (%socket-fd sock))
               (direct? (= offset 0))
               (cap (if direct? maxlen (if (< maxlen 4096) maxlen 4096)))
               (target (if direct? buf *socket-recv-scratch*)))
          (let loop ()
            (let ((n (sys-recvfrom fd target cap 0 #f 0)))
              (cond
                ((= n *eintr*) (loop))
                ((= n *eagain*) -1)
                ((= n 0) 0)
                ((< n 0) 0)
                (direct? n)
                (else
                 (bytevector-copy! buf offset target 0 n)
                 n))))))))

(define (socket-epoll-create)
  (sys-epoll-create1 524288))

(define (socket-epoll-ctl! epfd op fd ev-bv)
  (sys-epoll-ctl epfd op fd ev-bv))

(define (socket-epoll-wait! epfd events-bv maxevents timeout-ms)
  (sys-epoll-pwait epfd events-bv maxevents timeout-ms))

(define (socket-close-fd! fd)
  (sys-close fd))

(define (socket-try-send-all sock bv)
  (%check-socket "socket-try-send-all" sock)
  (let ((fd (%socket-fd sock))
        (total (bytevector-length bv)))
    (if (= total 0)
        0
        (let loop ((sent 0))
          (if (>= sent total)
              sent
              (let* ((rem (- total sent))
                     (slice (if (= sent 0) bv (cons bv sent)))
                     (n (sys-sendto fd slice rem *msg-nosignal* #f 0)))
                (cond
                  ((> n 0) (loop (+ sent n)))
                  ((= n *eintr*) (loop sent))
                  (else sent))))))))
