;;; =======================================================================
;;; Proteus Standard Library: POSIX API Essential Subset (SRFI 170)
;;; Zero-libc Direct Linux Syscall Implementation (DSN-38 §4.3 / Issue #1117)
;;; Integrates Issue #1108 filesystem/pipe primitives
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; -----------------------------------------------------------------------
;; §1. Architecture Constants & POSIX Error Representation
;; -----------------------------------------------------------------------

(define *posix-at-fdcwd* -100)
(define *posix-at-symlink-nofollow* 256)
(define *posix-at-removedir* 512)
(define *posix-o-rdonly* 0)
(define *posix-o-cloexec* 524288)
(define *posix-eintr* -4)
(define *posix-erange* -34)

(cond-expand
  ((or aarch64 arm64)
   (define *posix-o-directory* 16384)
   (define *posix-stat-size* 128))
  (else
   (define *posix-o-directory* 65536)
   (define *posix-stat-size* 144)))

(define (%posix-errno->symbol n)
  (cond
    ((= n 1) 'EPERM)
    ((= n 2) 'ENOENT)
    ((= n 4) 'EINTR)
    ((= n 5) 'EIO)
    ((= n 9) 'EBADF)
    ((= n 11) 'EAGAIN)
    ((= n 12) 'ENOMEM)
    ((= n 13) 'EACCES)
    ((= n 14) 'EFAULT)
    ((= n 17) 'EEXIST)
    ((= n 20) 'ENOTDIR)
    ((= n 21) 'EISDIR)
    ((= n 22) 'EINVAL)
    ((= n 24) 'EMFILE)
    ((= n 28) 'ENOSPC)
    ((= n 30) 'EROFS)
    ((= n 32) 'EPIPE)
    ((= n 34) 'ERANGE)
    ((= n 36) 'ENAMETOOLONG)
    ((= n 39) 'ENOTEMPTY)
    (else 'ERRNO)))

(define (%posix-errno->message n)
  (cond
    ((= n 1) "Operation not permitted")
    ((= n 2) "No such file or directory")
    ((= n 4) "Interrupted system call")
    ((= n 5) "Input/output error")
    ((= n 9) "Bad file descriptor")
    ((= n 11) "Resource temporarily unavailable")
    ((= n 12) "Cannot allocate memory")
    ((= n 13) "Permission denied")
    ((= n 14) "Bad address")
    ((= n 17) "File exists")
    ((= n 20) "Not a directory")
    ((= n 21) "Is a directory")
    ((= n 22) "Invalid argument")
    ((= n 24) "Too many open files")
    ((= n 28) "No space left on device")
    ((= n 30) "Read-only file system")
    ((= n 32) "Broken pipe")
    ((= n 34) "Numerical result out of range")
    ((= n 36) "File name too long")
    ((= n 39) "Directory not empty")
    (else (string-append "POSIX error " (number->string n)))))

(define (%raise-posix-error ret who detail)
  (let ((err (if (< ret 0) (- 0 ret) ret)))
    (raise (list '%srfi-170-posix-error
                 err
                 (%posix-errno->symbol err)
                 (string-append who ": " (%posix-errno->message err))
                 detail))))

(define (posix-error? obj)
  (and (pair? obj) (eq? (car obj) '%srfi-170-posix-error)))

(define (posix-error-number obj)
  (if (posix-error? obj)
      (cadr obj)
      (error "posix-error-number: expected posix-error" obj)))

(define (posix-error-name obj)
  (if (posix-error? obj)
      (caddr obj)
      (error "posix-error-name: expected posix-error" obj)))

(define (posix-error-message obj)
  (if (posix-error? obj)
      (cadddr obj)
      (error "posix-error-message: expected posix-error" obj)))

;; -----------------------------------------------------------------------
;; §2. Path Security Validation & Little-Endian Bytevector Helpers
;; -----------------------------------------------------------------------

(define (%posix-validate-path! who path)
  (if (not (string? path))
      (error (string-append who ": expected string path") path))
  (let ((len (string-length path)))
    (if (= len 0)
        (%raise-posix-error 2 who path))
    (let loop ((i 0))
      (if (< i len)
          (if (char=? (string-ref path i) (integer->char 0))
              (%raise-posix-error 22 who "<nul-byte-path>")
              (loop (+ i 1)))
          #t))))

(define (%bv-u16-le bv off)
  (+ (bytevector-u8-ref bv off)
     (* (bytevector-u8-ref bv (+ off 1)) 256)))

(define (%bv-u32-le bv off)
  (+ (bytevector-u8-ref bv off)
     (+ (* (bytevector-u8-ref bv (+ off 1)) 256)
        (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
           (* (bytevector-u8-ref bv (+ off 3)) 16777216)))))

(define (%bv-u64-le bv off)
  (let ((lo (%bv-u32-le bv off))
        (hi (%bv-u32-le bv (+ off 4))))
    (+ lo (* hi 4294967296))))

(define (%bv-store-i64-le! bv off val)
  (let loop ((i 0) (v val))
    (if (< i 8)
        (begin
          (bytevector-u8-set! bv (+ off i) (modulo v 256))
          (loop (+ i 1) (quotient v 256))))))

;; -----------------------------------------------------------------------
;; §3. File Status (file-info / struct stat Decoding)
;; -----------------------------------------------------------------------
;; Vector slots:
;; 0: '%srfi-170-file-info
;; 1: device  2: inode  3: mode   4: nlinks  5: uid    6: gid   7: rdev
;; 8: size    9: blksize 10: blocks 11: atime 12: mtime 13: ctime

(define (%decode-stat-buf bv)
  (cond-expand
    ((or aarch64 arm64)
     (vector '%srfi-170-file-info
             (%bv-u64-le bv 0)
             (%bv-u64-le bv 8)
             (%bv-u32-le bv 16)
             (%bv-u32-le bv 20)
             (%bv-u32-le bv 24)
             (%bv-u32-le bv 28)
             (%bv-u64-le bv 32)
             (%bv-u64-le bv 48)
             (%bv-u32-le bv 56)
             (%bv-u64-le bv 64)
             (cons (%bv-u64-le bv 72) (%bv-u64-le bv 80))
             (cons (%bv-u64-le bv 88) (%bv-u64-le bv 96))
             (cons (%bv-u64-le bv 104) (%bv-u64-le bv 112))))
    (else
     (vector '%srfi-170-file-info
             (%bv-u64-le bv 0)
             (%bv-u64-le bv 8)
             (%bv-u32-le bv 24)
             (%bv-u64-le bv 16)
             (%bv-u32-le bv 28)
             (%bv-u32-le bv 32)
             (%bv-u64-le bv 40)
             (%bv-u64-le bv 48)
             (%bv-u64-le bv 56)
             (%bv-u64-le bv 64)
             (cons (%bv-u64-le bv 72) (%bv-u64-le bv 80))
             (cons (%bv-u64-le bv 88) (%bv-u64-le bv 96))
             (cons (%bv-u64-le bv 104) (%bv-u64-le bv 112))))))

(define (file-info? obj)
  (and (vector? obj)
       (= (vector-length obj) 14)
       (eq? (vector-ref obj 0) '%srfi-170-file-info)))

(define (%check-file-info who fi)
  (if (not (file-info? fi))
      (error (string-append who ": expected file-info") fi)))

(define file-info
  (case-lambda
    ((target) (file-info target #t))
    ((target follow?)
     (let ((buf (make-bytevector *posix-stat-size* 0)))
       (cond
         ((string? target)
          (%posix-validate-path! "file-info" target)
          (let* ((flags (if follow? 0 *posix-at-symlink-nofollow*))
                 (ret (sys-newfstatat *posix-at-fdcwd* target buf flags)))
            (if (< ret 0)
                (%raise-posix-error ret "file-info" target)
                (%decode-stat-buf buf))))
         ((integer? target)
          (let ((ret (sys-fstat target buf)))
            (if (< ret 0)
                (%raise-posix-error ret "file-info" target)
                (%decode-stat-buf buf))))
         ((and (pair? target) (pair? (cdr target)) (integer? (cadr target)))
          (let ((ret (sys-fstat (cadr target) buf)))
            (if (< ret 0)
                (%raise-posix-error ret "file-info" target)
                (%decode-stat-buf buf))))
         (else
          (error "file-info: expected path string, integer fd, or fd-backed port" target)))))))

(define (file-info:device fi)  (%check-file-info "file-info:device" fi)  (vector-ref fi 1))
(define (file-info:inode fi)   (%check-file-info "file-info:inode" fi)   (vector-ref fi 2))
(define (file-info:mode fi)    (%check-file-info "file-info:mode" fi)    (vector-ref fi 3))
(define (file-info:nlinks fi)  (%check-file-info "file-info:nlinks" fi)  (vector-ref fi 4))
(define (file-info:uid fi)     (%check-file-info "file-info:uid" fi)     (vector-ref fi 5))
(define (file-info:gid fi)     (%check-file-info "file-info:gid" fi)     (vector-ref fi 6))
(define (file-info:rdev fi)    (%check-file-info "file-info:rdev" fi)    (vector-ref fi 7))
(define (file-info:size fi)    (%check-file-info "file-info:size" fi)    (vector-ref fi 8))
(define (file-info:blksize fi) (%check-file-info "file-info:blksize" fi) (vector-ref fi 9))
(define (file-info:blocks fi)  (%check-file-info "file-info:blocks" fi)  (vector-ref fi 10))
(define (file-info:atime fi)   (%check-file-info "file-info:atime" fi)   (vector-ref fi 11))
(define (file-info:mtime fi)   (%check-file-info "file-info:mtime" fi)   (vector-ref fi 12))
(define (file-info:ctime fi)   (%check-file-info "file-info:ctime" fi)   (vector-ref fi 13))

(define (%stat-ifmt mode)
  (bitwise-and mode 61440)) ; S_IFMT = 0170000

(define (file-info:fifo? fi)      (= (%stat-ifmt (file-info:mode fi)) 4096))   ; S_IFIFO 0010000
(define (file-info:directory? fi) (= (%stat-ifmt (file-info:mode fi)) 16384))  ; S_IFDIR 0040000
(define (file-info:regular? fi)   (= (%stat-ifmt (file-info:mode fi)) 32768))  ; S_IFREG 0100000
(define (file-info:symlink? fi)   (= (%stat-ifmt (file-info:mode fi)) 40960))  ; S_IFLNK 0120000
(define (file-info:socket? fi)    (= (%stat-ifmt (file-info:mode fi)) 49152))  ; S_IFSOCK 0140000

;; -----------------------------------------------------------------------
;; §4. Directory & Working Directory Operations
;; -----------------------------------------------------------------------

(define (%extract-dirent-name buf start limit)
  (let loop ((i start) (chars '()))
    (if (>= i limit)
        (list->string (reverse chars))
        (let ((b (bytevector-u8-ref buf i)))
          (if (= b 0)
              (list->string (reverse chars))
              (loop (+ i 1) (cons (integer->char b) chars)))))))

(define directory-files
  (case-lambda
    ((dir) (directory-files dir #f))
    ((dir dotfiles?)
     (%posix-validate-path! "directory-files" dir)
     (let* ((flags (bitwise-ior *posix-o-rdonly*
                                (bitwise-ior *posix-o-directory* *posix-o-cloexec*)))
            (fd (sys-open dir flags 0)))
       (if (< fd 0)
           (%raise-posix-error fd "directory-files" dir)
           (let ((buf (make-bytevector 4096 0)))
             (guard (ex (else (sys-close fd) (raise ex)))
               (let read-loop ((acc '()))
                 (let ((nread (sys-getdents64 fd buf 4096)))
                   (cond
                     ((= nread *posix-eintr*)
                      (read-loop acc))
                     ((< nread 0)
                      (%raise-posix-error nread "directory-files" dir))
                     ((= nread 0)
                      (sys-close fd)
                      (reverse acc))
                     (else
                      (let parse-loop ((pos 0) (cur acc))
                        (if (>= (+ pos 19) nread)
                            (read-loop cur)
                            (let ((reclen (%bv-u16-le buf (+ pos 16))))
                              (if (or (< reclen 20) (> (+ pos reclen) nread))
                                  (%raise-posix-error 5 "directory-files" dir)
                                  (let ((name (%extract-dirent-name buf (+ pos 19) (+ pos reclen)))
                                        (next-pos (+ pos reclen)))
                                    (cond
                                      ((or (string=? name ".") (string=? name ".."))
                                       (parse-loop next-pos cur))
                                      ((and (not dotfiles?)
                                            (> (string-length name) 0)
                                            (char=? (string-ref name 0) #\.))
                                       (parse-loop next-pos cur))
                                      (else
                                       (parse-loop next-pos (cons name cur))))))))))))))))))))

(define create-directory
  (case-lambda
    ((fname) (create-directory fname 511)) ; #o777
    ((fname mode)
     (%posix-validate-path! "create-directory" fname)
     (let ((ret (sys-mkdirat *posix-at-fdcwd* fname mode)))
       (if (< ret 0)
           (%raise-posix-error ret "create-directory" fname)
           #t)))))

(define (delete-directory fname)
  (%posix-validate-path! "delete-directory" fname)
  (let ((ret (sys-unlinkat *posix-at-fdcwd* fname *posix-at-removedir*)))
    (if (< ret 0)
        (%raise-posix-error ret "delete-directory" fname)
        #t)))

(define current-directory
  (case-lambda
    (()
     (let loop ((cap 512))
       (if (> cap 65536)
           (%raise-posix-error 36 "current-directory" cap)
           (let* ((buf (make-bytevector cap 0))
                  (ret (sys-getcwd buf cap)))
             (cond
               ((= ret *posix-erange*)
                (loop (* cap 2)))
               ((< ret 0)
                (%raise-posix-error ret "current-directory" #f))
               (else
                (%extract-dirent-name buf 0 ret)))))))
    ((new-dir)
     (%posix-validate-path! "current-directory" new-dir)
     (let ((ret (sys-chdir new-dir)))
       (if (< ret 0)
           (%raise-posix-error ret "current-directory" new-dir)
           #t)))))

;; -----------------------------------------------------------------------
;; §5. Process Identity & High-Resolution Time / Sleep
;; -----------------------------------------------------------------------

(define (pid)
  (sys-getpid))

(define *sigint* 2)
(define *sigkill* 9)
(define *sigterm* 15)
(define *sigchld* 17)
(define *wnohang* 1)

(define (parent-pid)
  (sys-getppid))

(define (process-fork)
  (flush-output-port)
  (guard (ex (else #f))
    (flush-output-port (current-error-port)))
  (let ((r (sys-fork)))
    (if (< r 0)
        (%raise-posix-error r "process-fork" #f)
        r)))

(define process-waitpid
  (case-lambda
    ((pid) (process-waitpid pid 0))
    ((pid flags)
     (if (not (and (integer? pid) (exact? pid)))
         (error "process-waitpid: expected exact integer pid" pid))
     (if (not (and (integer? flags) (exact? flags)))
         (error "process-waitpid: expected exact integer flags" flags))
     (let ((res (sys-waitpid-status pid flags)))
       (let ((rpid (car res)))
         (cond
           ((< rpid 0) (%raise-posix-error rpid "process-waitpid" pid))
           ((= rpid 0) (cons 0 #f))
           (else res)))))))

(define (process-kill pid sig)
  (if (or (not (integer? pid)) (not (exact? pid)) (<= pid 0))
      (error "process-kill: expected positive exact integer pid" pid))
  (if (or (not (integer? sig)) (not (exact? sig)) (<= sig 0))
      (error "process-kill: expected positive exact integer signal" sig))
  (let ((rc (sys-kill pid sig)))
    (if (< rc 0)
        (%raise-posix-error rc "process-kill" (cons pid sig))
        #t)))

(define (posix-time)
  (sys-clock-gettime-realtime))

(define (monotonic-time)
  (sys-clock-gettime-monotonic))

(define (sleep-nanoseconds ns)
  (if (or (not (integer? ns)) (not (exact? ns)) (< ns 0))
      (error "sleep-nanoseconds: expected non-negative exact integer" ns))
  (let* ((sec (quotient ns 1000000000))
         (nsec (modulo ns 1000000000))
         (req (make-bytevector 16 0))
         (rem (make-bytevector 16 0)))
    (%bv-store-i64-le! req 0 sec)
    (%bv-store-i64-le! req 8 nsec)
    (let loop ()
      (let ((ret (sys-nanosleep req rem)))
        (cond
          ((= ret 0) #t)
          ((= ret *posix-eintr*)
           (bytevector-copy! req 0 rem 0 16)
           (loop))
          (else
           (%raise-posix-error ret "sleep-nanoseconds" ns)))))))
