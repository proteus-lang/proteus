;;; =======================================================================
;;; Proteus Standard Library: 100% Pure Scheme Bare-Metal Linux Runtime
;;; Conforms to DSN-33 / Issue #516
;;; ZERO libc / ZERO external libraries / Direct Linux x86-64 Syscalls
;;; =======================================================================

(!disable-pass pass-synapse-inject-safepoints)

;;; -----------------------------------------------------------------------
;;; §6.14 / SRFI 170 Raw Linux System Calls (Multi-Architecture Abstracted)
;;; Conforms to Issue #690 / DSN-33 §2.2
;;; -----------------------------------------------------------------------

(cond-expand
  ((or aarch64 arm64)
   (define *sys-read* 63)
   (define *sys-write* 64)
   (define *sys-close* 57)
   (define *sys-exit* 93)
   (define *sys-openat* 56)
   (define *sys-faccessat* 48)
   (define *sys-unlinkat* 35)
   (define *sys-dup3* 24)
   (define *sys-clone* 220)
   (define *sys-execve* 221)
   (define *sys-wait4* 260)
   (define *sys-mmap* 222)
   (define *sys-mprotect* 226)
   (define *sys-mremap* 216)
   (define *sys-munmap* 215)
   (define *sys-lseek* 62)
   (define *sys-clock-gettime* 113)
   (define *sys-at-fdcwd* -100))
  (else
   (define *sys-read* 0)
   (define *sys-write* 1)
   (define *sys-open* 2)
   (define *sys-close* 3)
   (define *sys-lseek* 8)
   (define *sys-access* 21)
   (define *sys-dup2* 33)
   (define *sys-fork* 57)
   (define *sys-execve* 59)
   (define *sys-exit* 60)
   (define *sys-wait4* 61)
   (define *sys-unlink* 87)
   (define *sys-mmap* 9)
   (define *sys-mprotect* 10)
   (define *sys-munmap* 11)
   (define *sys-mremap* 25)
   (define *sys-clock-gettime* 228)
   (define *sys-openat* 257)
   (define *sys-at-fdcwd* -100)))

;; sys-exit: sys_exit(status)
(define (sys-exit code)
  (flush-output-port)
  (%raw-syscall (%to-raw *sys-exit*) (%to-raw code) 0 0 0 0 0))

(define (%normalize-exit-code args)
  (if (null? args)
      0
      (let ((v (car args)))
        (cond
          ((eq? v #f) 1)
          ((eq? v #t) 0)
          ((and (integer? v) (exact? v)) v)
          (else 1)))))

(define *posix-exit-hook* (cons #f '()))

(define (%posix-set-exit-hook! fn)
  (set-car! *posix-exit-hook* fn)
  #t)

(define (exit . args)
  (let ((code (%normalize-exit-code args))
        (hk (car *posix-exit-hook*)))
    (if hk
        (hk code #f)
        (sys-exit code))))

(define (emergency-exit . args)
  (let ((code (%normalize-exit-code args))
        (hk (car *posix-exit-hook*)))
    (if hk
        (hk code #t)
        (sys-exit code))))

;; sys-write: sys_write(fd, buf_ptr, count)
(define (sys-write fd buf-ptr count)
  (%to-fixnum (%raw-syscall (%to-raw *sys-write*) (%to-raw fd) buf-ptr (%to-raw count) 0 0 0)))

;; sys-read: sys_read(fd, buf_ptr, count)
(define (sys-read fd buf-ptr count)
  (%to-fixnum (%raw-syscall (%to-raw *sys-read*) (%to-raw fd) buf-ptr (%to-raw count) 0 0 0)))

;; sys-open: sys_open(path, flags, mode)
(cond-expand
  ((or aarch64 arm64)
   (define (sys-open path flags mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-openat*) (%to-raw *sys-at-fdcwd*) path-ptr (%to-raw flags) (%to-raw mode) 0 0)))))
  (else
   (define (sys-open path flags mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-open*) path-ptr (%to-raw flags) (%to-raw mode) 0 0 0))))))

(define *posix-close-hook* (cons #f '()))

(define (%posix-set-close-hook! fn)
  (set-car! *posix-close-hook* fn)
  #t)

;; sys-close: sys_close(fd)
(define (sys-close fd)
  (let ((hk (car *posix-close-hook*)))
    (if hk (hk fd)))
  (%to-fixnum (%raw-syscall (%to-raw *sys-close*) (%to-raw fd) 0 0 0 0 0)))

;; sys-dup2: sys_dup2(oldfd, newfd)
(cond-expand
  ((or aarch64 arm64)
   (define (sys-dup2 oldfd newfd)
     (%to-fixnum (%raw-syscall (%to-raw *sys-dup3*) (%to-raw oldfd) (%to-raw newfd) 0 0 0 0))))
  (else
   (define (sys-dup2 oldfd newfd)
     (%to-fixnum (%raw-syscall (%to-raw *sys-dup2*) (%to-raw oldfd) (%to-raw newfd) 0 0 0 0)))))

;; sys-access: sys_access(path, mode)
(cond-expand
  ((or aarch64 arm64)
   (define (sys-access path mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-faccessat*) (%to-raw *sys-at-fdcwd*) path-ptr (%to-raw mode) 0 0 0)))))
  (else
   (define (sys-access path mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-access*) path-ptr (%to-raw mode) 0 0 0 0))))))

;; sys-unlink: sys_unlink(path)
(cond-expand
  ((or aarch64 arm64)
   (define (sys-unlink path)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-unlinkat*) (%to-raw *sys-at-fdcwd*) path-ptr 0 0 0 0)))))
  (else
   (define (sys-unlink path)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw *sys-unlink*) path-ptr 0 0 0 0 0))))))

;; sys-chmod: sys_chmod(path, mode) (Issue #785)
(cond-expand
  ((or aarch64 arm64)
   (define (sys-chmod path mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw 268) (%to-raw *sys-at-fdcwd*) path-ptr (%to-raw mode) 0 0 0)))))
  (else
   (define (sys-chmod path mode)
     (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
       (%to-fixnum (%raw-syscall (%to-raw 90) path-ptr (%to-raw mode) 0 0 0 0))))))

;; sys-lseek: sys_lseek(fd, offset, whence) (Issue #784)
(define (sys-lseek fd offset whence)
  (%to-fixnum (%raw-syscall (%to-raw *sys-lseek*) (%to-raw fd) (%to-raw offset) (%to-raw whence) 0 0 0)))

;; Wasm32 read-only sandbox overrides (Issue #1271, CWE-200 / CWE-22)
(define *wasm-sandbox-env* (cons #f '()))
(define *wasm-sandbox-vfs-dirs* (cons #f '()))

(define (set-wasm-sandbox-env! alist)
  (set-car! *wasm-sandbox-env* alist))

(define (set-wasm-sandbox-vfs-dirs! dirs)
  (set-car! *wasm-sandbox-vfs-dirs* dirs))

;; R7RS §6.14 File management
(define (file-exists? filename)
  (let ((vfs-dirs (car *wasm-sandbox-vfs-dirs*)))
    (if (and vfs-dirs (string? filename) (member filename vfs-dirs))
        #t
        (= (sys-access filename 0) 0))))

(define (delete-file filename)
  (let ((ret (sys-unlink filename)))
    (if (= ret 0)
        #t
        (raise (list 'file-error "delete-file: failed to delete file" filename)))))

(define (sys-write-stderr str)
  (let ((len (string-length str)))
    (if (> len 0)
        (sys-write 2 (%ptr-untag str) len)
        0)))

;; sys-mmap: sys_mmap(addr, len, prot, flags, fd, offset)
;; PROT_READ|PROT_WRITE = 3, MAP_PRIVATE|MAP_ANONYMOUS = 34, fd = -1, offset = 0
(define (sys-mmap length)
  (%raw-syscall (%to-raw *sys-mmap*) 0 (%to-raw length) (%to-raw 3) (%to-raw 34) (%to-raw -1) 0))

;; sys-mmap-32bit: allocate RW memory in low 2GiB (< 2^31) on x86-64 so signed 32-bit
;; rip_disp32 relocations (including weak-undef = 0) never overflow (Issue #1023).
;; x86-64: MAP_PRIVATE(2)|MAP_ANONYMOUS(32)|MAP_32BIT(64) = 98
(cond-expand
  ((or aarch64 arm64)
   (define (sys-mmap-32bit length)
     (sys-mmap length)))
  (else
   (define (sys-mmap-32bit length)
     (%raw-syscall (%to-raw *sys-mmap*) 0 (%to-raw length) (%to-raw 3) (%to-raw 98) (%to-raw -1) 0))))

;; sys-mmap-file-ro: read-only private file mapping PROT_READ(1), MAP_PRIVATE(2)
(define (sys-mmap-file-ro fd length)
  (%raw-syscall (%to-raw *sys-mmap*) 0 (%to-raw length) (%to-raw 1) (%to-raw 2) (%to-raw fd) 0))

;; sys-mmap-fd-rw: read-write shared mapping for io_uring SQ/CQ/SQE rings (PROT_READ|PROT_WRITE=3, MAP_SHARED=1)
(define (sys-mmap-fd-rw fd length offset)
  (%raw-syscall (%to-raw *sys-mmap*) 0 (%to-raw length) (%to-raw 3) (%to-raw 1) (%to-raw fd) (%to-raw offset)))

;; sys-mprotect: sys_mprotect(addr, len, prot)
;; PROT_READ = 1, PROT_WRITE = 2, PROT_EXEC = 4 (W^X: RW=3 -> RX=5)
(define (sys-mprotect addr length prot)
  (%to-fixnum (%raw-syscall (%to-raw *sys-mprotect*) addr (%to-raw length) (%to-raw prot) 0 0 0)))

;; sys-munmap: sys_munmap(addr, length)
(define (sys-munmap addr length)
  (%to-fixnum (%raw-syscall (%to-raw *sys-munmap*) addr (%to-raw length) 0 0 0 0)))

;; sys-mremap: sys_mremap(old_address, old_size, new_size, flags)
;; MREMAP_MAYMOVE = 1
(define (sys-mremap old-addr old-size new-size flags)
  (%raw-syscall (%to-raw *sys-mremap*) old-addr (%to-raw old-size) (%to-raw new-size) (%to-raw flags) 0 0))

;; sys-clock-gettime-monotonic: sys_clock_gettime(CLOCK_MONOTONIC=1, &timespec)
;; Uses per-call 16-byte pair buffer and restores tagged 0s for thread & GC safety (Issue #728)
(define (sys-clock-gettime-monotonic)
  (let* ((cell (cons 0 0))
         (ptr (%ptr-untag cell))
         (ret (%to-fixnum (%raw-syscall (%to-raw *sys-clock-gettime*) (%to-raw 1) ptr 0 0 0 0))))
    (if (= ret 0)
        (let ((sec (%to-fixnum (%raw-load ptr 0)))
              (nsec (%to-fixnum (%raw-load ptr 8))))
          (%raw-store! ptr 0 0)
          (%raw-store! ptr 8 0)
          (cons sec nsec))
        (cons 0 0))))

(define (%posix-monotonic-ns)
  (let* ((cell (cons 0 0))
         (ptr (%ptr-untag cell))
         (ret (%to-fixnum (%raw-syscall (%to-raw *sys-clock-gettime*) (%to-raw 1) ptr 0 0 0 0))))
    (if (= ret 0)
        (let ((sec (%to-fixnum (%raw-load ptr 0)))
              (nsec (%to-fixnum (%raw-load ptr 8))))
          (%raw-store! ptr 0 0)
          (%raw-store! ptr 8 0)
          (+ (* sec 1000000000) nsec))
        0)))

;; sys-clock-gettime-realtime: sys_clock_gettime(CLOCK_REALTIME=0, &timespec)
(define (sys-clock-gettime-realtime)
  (let* ((cell (cons 0 0))
         (ptr (%ptr-untag cell))
         (ret (%to-fixnum (%raw-syscall (%to-raw *sys-clock-gettime*) 0 ptr 0 0 0 0))))
    (if (= ret 0)
        (let ((sec (%to-fixnum (%raw-load ptr 0)))
              (nsec (%to-fixnum (%raw-load ptr 8))))
          (%raw-store! ptr 0 0)
          (%raw-store! ptr 8 0)
          (cons sec nsec))
        (cons 0 0))))

;; Zero-alloc CLOCK_REALTIME seconds helper for Synapse Data Plane (#1139)
(define *clock-rt-ts-cell* (cons 0 0))

(define (sys-clock-realtime-sec)
  (let* ((ptr (%ptr-untag *clock-rt-ts-cell*))
         (ret (%to-fixnum (%raw-syscall (%to-raw *sys-clock-gettime*) 0 ptr 0 0 0 0))))
    (if (= ret 0)
        (let ((sec (%to-fixnum (%raw-load ptr 0))))
          (%raw-store! ptr 0 0)
          (%raw-store! ptr 8 0)
          sec)
        0)))

;; R7RS §6.14 System interface: Time procedures
(define (current-second)
  (inexact (car (sys-clock-gettime-realtime))))

(define (jiffies-per-second)
  1000000)

(define (current-jiffy)
  (let* ((ts (sys-clock-gettime-monotonic))
         (sec (car ts))
         (nsec (cdr ts)))
    (+ (* sec 1000000) (quotient nsec 1000))))



;;; -----------------------------------------------------------------------
;;; §6.14 Pure Scheme Heap Management (Direct Kernel MMap & BSS Heap)
;;; -----------------------------------------------------------------------

(define (proteus-init-heap! size-bytes)
  (let ((heap-ptr (sys-mmap size-bytes)))
    (%set-heap-ptr! heap-ptr)
    heap-ptr))

;; Initialize heap using the 16MB Demand-Paged BSS Initial Heap (Issue #905 / DSN-33-07)
(define (proteus-init-bss-heap!)
  (let ((heap-ptr (sys-initial-heap)))
    (%set-heap-ptr! heap-ptr)
    heap-ptr))

;;; -----------------------------------------------------------------------
;;; §6.13 / §6.14 Zero-libc I/O Primitives
;;; -----------------------------------------------------------------------

;; 16-byte raw buffer for single character I/O and integer formatting
(define *io-buf-cell* (cons 0 (cons 0 '())))

(define (raw-buf-ptr)
  (%ptr-untag *io-buf-cell*))

;; Flush any pending output in 4KB buffer
(define (sys-flush)
  (flush-output-port))

;; Write a single character directly to stdout (buffered)
(define (sys-write-char ch)
  (write-char ch))

;; Write an entire Scheme string to stdout (buffered)
(define (sys-write-string str)
  (write-string str))

;; Read a single character directly from stdin without libc
(define (sys-read-char)
  (let ((ret (sys-read 0 (raw-buf-ptr) 1)))
    (if (<= ret 0)
        (eof-object)
        (let ((raw-val (%to-fixnum (%raw-load (raw-buf-ptr) 0))))
          (integer->char (bitwise-and raw-val 255))))))

;; Write a newline to stdout
(define (sys-newline)
  (sys-write-char #\newline))

;;; -----------------------------------------------------------------------
;;; §6.13.3 Pure Scheme Number Printer (Output Formatters)
;;; -----------------------------------------------------------------------

(define (sys-write-fixnum n)
  (cond
    ((= n 0)
     (sys-write-char #\0))
    ((< n 0)
     (sys-write-char #\-)
     (sys-write-fixnum-positive (- 0 n)))
    (else
     (sys-write-fixnum-positive n))))

(define (sys-write-fixnum-positive n)
  (if (> n 0)
      (begin
        (sys-write-fixnum-positive (quotient n 10))
        (let* ((digit (modulo n 10))
               (ch (integer->char (+ digit 48))))
          (sys-write-char ch)))))

;;; -----------------------------------------------------------------------
;;; 5. Process Context & Environment Variables (R7RS §6.14)
;;; -----------------------------------------------------------------------

(define (sys-argc)
  (let ((slot (%get-environ-ptr)))
    (if (= slot 0)
        0
        (%to-fixnum (%raw-load slot 8)))))

(define (sys-argv-ptr)
  (let ((slot (%get-environ-ptr)))
    (if (= slot 0)
        0
        (%raw-load slot 16))))

(define (%posix-cstr->string ptr)
  (let* ((len (%raw-c-strlen ptr))
         (s (make-string len)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (string-set! s i (integer->char (%raw-load-u8 ptr i)))
            (loop (+ i 1)))
          s))))

(define *command-line-override* (cons #f '()))
(define *script-file-override* (cons #f '()))

(define (%raw-command-line)
  (let ((argc (sys-argc))
        (argv-ptr (sys-argv-ptr)))
    (if (or (<= argc 0) (= argv-ptr 0))
        '("proteus")
        (let loop ((i (- argc 1)) (acc '()))
          (if (< i 0)
              acc
              (let ((str-ptr (%raw-load argv-ptr (* i 8))))
                (if (= str-ptr 0)
                    (loop (- i 1) (cons "" acc))
                    (let ((s (%posix-cstr->string str-ptr)))
                      (loop (- i 1) (cons s acc))))))))))

;; §6.14 / SRFI 193 command-line parameter & procedure
(define command-line
  (case-lambda
    (()
     (let ((ov (car *command-line-override*)))
       (if ov ov (%raw-command-line))))
    ((new-cmd-line)
     (set-car! *command-line-override* new-cmd-line)
     new-cmd-line)))

;; SRFI 193 command-name, command-args, script-file, script-directory
(define (%posix-substring str start end)
  (let* ((len (- end start))
         (res (make-string len)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (string-set! res i (string-ref str (+ start i)))
            (loop (+ i 1)))
          res))))

(define (%srfi193-last-slash-index s)
  (let loop ((i (- (string-length s) 1)))
    (cond
      ((< i 0) -1)
      ((char=? (string-ref s i) #\/) i)
      (else (loop (- i 1))))))

(define (%srfi193-strip-scm-ext s)
  (let ((len (string-length s)))
    (if (and (> len 4)
             (char=? (string-ref s (- len 4)) #\.)
             (char=? (string-ref s (- len 3)) #\s)
             (char=? (string-ref s (- len 2)) #\c)
             (char=? (string-ref s (- len 1)) #\m))
        (%posix-substring s 0 (- len 4))
        s)))

(define (command-name)
  (let ((cmd (command-line)))
    (if (not (pair? cmd))
        #f
        (let ((arg0 (car cmd)))
          (if (or (not (string? arg0)) (= (string-length arg0) 0))
              #f
              (let* ((slash-idx (%srfi193-last-slash-index arg0))
                     (base (if (>= slash-idx 0)
                               (%posix-substring arg0 (+ slash-idx 1) (string-length arg0))
                               arg0)))
                (if (= (string-length base) 0)
                    #f
                    (%srfi193-strip-scm-ext base))))))))

(define (command-args)
  (let ((cmd (command-line)))
    (if (pair? cmd)
        (cdr cmd)
        '())))

(define script-file
  (case-lambda
    (() (car *script-file-override*))
    ((new-path)
     (set-car! *script-file-override* new-path)
     new-path)))

(define (script-directory)
  (let ((sf (script-file)))
    (if (not (string? sf))
        #f
        (let ((slash-idx (%srfi193-last-slash-index sf)))
          (if (>= slash-idx 0)
              (%posix-substring sf 0 (+ slash-idx 1))
              "./")))))

(define (sys-environ-ptr)
  (let ((slot (%get-environ-ptr)))
    (if (= slot 0)
        0
        (%raw-load slot 0))))

(define (%raw-c-strlen ptr)
  (let loop ((i 0))
    (if (= (%raw-load-u8 ptr i) 0)
        i
        (loop (+ i 1)))))

(define (get-environment-variable name)
  (if (not (string? name))
      #f
      (let ((sb-env (car *wasm-sandbox-env*)))
        (if sb-env
            (let ((hit (assoc name sb-env)))
              (if hit (cdr hit) #f))
            (let ((envp (sys-environ-ptr)))
        (if (= envp 0)
            #f
            (let ((klen (string-length name)))
              (let scan-loop ((idx 0))
                (if (>= idx 65536)
                    #f
                    (let ((entry-ptr (%raw-load envp (* idx 8))))
                      (if (= entry-ptr 0)
                          #f
                          (let match-key ((k 0))
                            (if (< k klen)
                                (let ((b (%raw-load-u8 entry-ptr k))
                                      (expected (char->integer (string-ref name k))))
                                  (if (= b expected)
                                      (match-key (+ k 1))
                                      (scan-loop (+ idx 1))))
                                ;; All characters of name matched.
                                ;; Next character MUST be '=' (ASCII 61)
                                (if (= (%raw-load-u8 entry-ptr klen) 61)
                                    ;; Key matches! Extract value
                                    (let* ((total-len (%raw-c-strlen entry-ptr))
                                           (val-len (- total-len (+ klen 1)))
                                           (val (make-string val-len)))
                                      (let copy-val ((i 0))
                                        (if (< i val-len)
                                            (begin
                                              (string-set! val i
                                                           (integer->char (%raw-load-u8 entry-ptr (+ (+ klen 1) i))))
                                              (copy-val (+ i 1)))
                                            val)))
                                    ;; Did not end with '=', e.g. "NAME_OTHER=val"
                                    (scan-loop (+ idx 1))))))))))))))))

(define (%posix-reverse lst)
  (let loop ((rest lst) (res '()))
    (if (pair? rest)
        (loop (cdr rest) (cons (car rest) res))
        res)))

(define (get-environment-variables)
  (let ((sb-env (car *wasm-sandbox-env*)))
    (if sb-env
        sb-env
        (let ((envp (sys-environ-ptr)))
    (if (= envp 0)
        '()
        (let scan-loop ((idx 0) (acc '()))
          (if (>= idx 65536)
              (%posix-reverse acc)
              (let ((entry-ptr (%raw-load envp (* idx 8))))
                (if (= entry-ptr 0)
                    (%posix-reverse acc)
                    (let* ((total-len (%raw-c-strlen entry-ptr))
                           (eq-pos
                            (let find-eq ((i 0))
                              (cond
                                ((>= i total-len) #f)
                                ((= (%raw-load-u8 entry-ptr i) 61) i)
                                (else (find-eq (+ i 1)))))))
                      (if (not eq-pos)
                          (scan-loop (+ idx 1) acc)
                          (let* ((key (make-string eq-pos))
                                 (val-len (- total-len (+ eq-pos 1)))
                                 (val (make-string val-len)))
                            (let copy-key ((i 0))
                              (if (< i eq-pos)
                                  (begin
                                    (string-set! key i (integer->char (%raw-load-u8 entry-ptr i)))
                                    (copy-key (+ i 1)))))
                            (let copy-val ((j 0))
                              (if (< j val-len)
                                  (begin
                                    (string-set! val j (integer->char (%raw-load-u8 entry-ptr (+ (+ eq-pos 1) j))))
                                    (copy-val (+ j 1)))))
                            (scan-loop (+ idx 1) (cons (cons key val) acc))))))))))))))

;; Environment variable query fallback (Issue #621)
(define (sys-getenv name)
  (get-environment-variable name))

;;; -----------------------------------------------------------------------
;;; Subprocess Creation & Execution (Issue #932 - Zero Shell execve)
;;; -----------------------------------------------------------------------

(cond-expand
  ((or aarch64 arm64)
   (define (sys-fork)
     ;; SIGCHLD = 17
     (%to-fixnum (%raw-syscall (%to-raw *sys-clone*) (%to-raw 17) 0 0 0 0 0))))
  (else
   (define (sys-fork)
     (%to-fixnum (%raw-syscall (%to-raw *sys-fork*) 0 0 0 0 0 0)))))

(define (sys-execve path argv-ptr envp-ptr)
  (let ((path-ptr (if (string? path) (%ptr-untag path) path)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-execve*) path-ptr argv-ptr envp-ptr 0 0 0))))

(define (sys-wait4 pid status-ptr options rusage-ptr)
  (%to-fixnum (%raw-syscall (%to-raw *sys-wait4*) (%to-raw pid) status-ptr (%to-raw options) rusage-ptr 0 0)))

(define (sys-waitpid pid)
  (let* ((st-cell (cons 0 0))
         (st-ptr (%ptr-untag st-cell)))
    (%raw-store! st-ptr 0 0)
    (let loop ()
      (let ((ret (sys-wait4 pid st-ptr 0 0)))
        (cond
          ((= ret -4) (loop)) ; EINTR: retry wait4
          ((< ret 0) -1)
          (else
           ;; Decode POSIX wait status without raw double-untagging:
           ;; %raw-load-u8 already returns a tagged fixnum.
           (let* ((lo (%raw-load-u8 st-ptr 0))
                  (hi (%raw-load-u8 st-ptr 1))
                  (termsig (bitwise-and lo 127)))
             (if (= termsig 0)
                 hi
                 (+ 128 termsig)))))))))

(define (%posix-safe-arg? s)
  (and (string? s)
       (let ((len (string-length s)))
         (let loop ((i 0))
           (if (< i len)
               (if (= (char->integer (string-ref s i)) 0)
                   #f
                   (loop (+ i 1)))
               #t)))))

(define (%posix-string-contains-char? s ch)
  (let ((len (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i len) #f)
        ((char=? (string-ref s i) ch) #t)
        (else (loop (+ i 1)))))))

(define (%posix-str-append2 a b)
  (let* ((la (string-length a))
         (lb (string-length b))
         (res (make-string (+ la lb))))
    (let loop-a ((i 0))
      (if (< i la)
          (begin
            (string-set! res i (string-ref a i))
            (loop-a (+ i 1)))
          (let loop-b ((j 0))
            (if (< j lb)
                (begin
                  (string-set! res (+ la j) (string-ref b j))
                  (loop-b (+ j 1)))
                res))))))

(define (%posix-split-path path-str)
  (let ((len (string-length path-str)))
    (let loop ((start 0) (i 0) (acc '()))
      (if (>= i len)
          (%posix-reverse (cons (%posix-substring path-str start len) acc))
          (if (char=? (string-ref path-str i) #\:)
              (loop (+ i 1) (+ i 1) (cons (%posix-substring path-str start i) acc))
              (loop start (+ i 1) acc))))))

(define (%posix-resolve-executable prog)
  (let ((plen (string-length prog)))
    (if (= plen 0)
        #f
        (if (%posix-string-contains-char? prog #\/)
            ;; X_OK = 1
            (if (= (sys-access prog 1) 0) prog #f)
            (let* ((env-path (or (get-environment-variable "PATH") "/usr/local/bin:/usr/bin:/bin"))
                   (dirs (%posix-split-path env-path)))
              (let search ((ds dirs))
                (if (null? ds)
                    #f
                    (let* ((d (car ds))
                           (dlen (string-length d))
                           (cand (cond
                                   ((= dlen 0) prog)
                                   ((char=? (string-ref d (- dlen 1)) #\/)
                                    (%posix-str-append2 d prog))
                                   (else
                                    (%posix-str-append2 d (%posix-str-append2 "/" prog))))))
                      (if (= (sys-access cand 1) 0)
                          cand
                          (search (cdr ds)))))))))))

(define (process-exec argv)
  (if (not (pair? argv))
      (error "process-exec: expected non-empty list of strings" argv))
  (let ((n
         (let validate ((cur argv) (cnt 0))
           (cond
             ((null? cur) cnt)
             ((pair? cur)
              (let ((s (car cur)))
                (if (not (%posix-safe-arg? s))
                    (error "process-exec: invalid or NUL argument" s))
                (validate (cdr cur) (+ cnt 1))))
             (else
              (error "process-exec: expected proper list of strings" argv))))))
    (let ((prog (car argv)))
      (if (= (string-length prog) 0)
          (error "process-exec: empty executable name" prog))
      (let ((exe (%posix-resolve-executable prog)))
        (if (not exe)
            127
            (let* ((bv (%make-bytevector (* (+ n 1) 8)))
                   (base (%ptr-add (%ptr-untag bv) 8)))
              (let fill ((i 0) (cur argv))
                (if (< i n)
                    (begin
                      (%raw-store! base (* i 8) (%ptr-untag (car cur)))
                      (fill (+ i 1) (cdr cur)))
                    (%raw-store! base (* n 8) 0)))
              (flush-output-port)
              (let ((pid (sys-fork)))
                (cond
                  ((< pid 0) -1)
                  ((= pid 0)
                   (sys-execve exe base (sys-environ-ptr))
                   ;; Raw _exit(127) without flushing parent stdio buffers
                   (%raw-syscall (%to-raw *sys-exit*) (%to-raw 127) 0 0 0 0 0))
                  (else
                   ;; Keep bv/argv live past waitpid before returning
                   (let ((rc (sys-waitpid pid)))
                     (if (bytevector? bv) rc rc)))))))))))

;; §6.14 System interface - features (R7RS-small, Issue #705..#821, dynamic CLI #1074)
(cond-expand
  ((or aarch64 arm64)
   (define *proteus-features-box*
     (cons '(r7rs proteus exact-closed ieee-float full-unicode little-endian aarch64 arm64 lp64 posix linux unix gnu-linux srfi-14 srfi-35 srfi-64 srfi-78 srfi-88 srfi-89 srfi-116 srfi-117 srfi-127 srfi-134 srfi-139 srfi-146 srfi-166 srfi-178 srfi-179 srfi-188 srfi-190 srfi-193 srfi-194 srfi-196 srfi-209 srfi-210 srfi-212 srfi-213 srfi-216 srfi-217 srfi-222 srfi-223 srfi-224 srfi-225 srfi-228 srfi-252) '())))
  (else
   (define *proteus-features-box*
     (cons '(r7rs proteus exact-closed ieee-float full-unicode little-endian x86-64 lp64 posix linux unix gnu-linux srfi-14 srfi-35 srfi-64 srfi-78 srfi-88 srfi-89 srfi-116 srfi-117 srfi-127 srfi-134 srfi-139 srfi-146 srfi-166 srfi-178 srfi-179 srfi-188 srfi-190 srfi-193 srfi-194 srfi-196 srfi-209 srfi-210 srfi-212 srfi-213 srfi-216 srfi-217 srfi-222 srfi-223 srfi-224 srfi-225 srfi-228 srfi-252) '()))))

(define (features)
  (car *proteus-features-box*))

(define *proteus-max-feature-ops* 64)

(define (%posix-sym-memq sym xs)
  (let loop ((cur xs))
    (cond
      ((null? cur) #f)
      ((eq? (car cur) sym) #t)
      (else (loop (cdr cur))))))

(define (%posix-remove-sym sym xs)
  (let loop ((cur xs) (rev '()))
    (if (null? cur)
        (let rev-loop ((r rev) (out '()))
          (if (null? r) out (rev-loop (cdr r) (cons (car r) out))))
        (if (eq? (car cur) sym)
            (loop (cdr cur) rev)
            (loop (cdr cur) (cons (car cur) rev))))))

(define (proteus-add-feature! sym)
  (if (not (symbol? sym))
      (error "proteus-add-feature!: expected symbol" sym)
      (let ((cur (car *proteus-features-box*)))
        (if (not (%posix-sym-memq sym cur))
            (set-car! *proteus-features-box* (cons sym cur)))
        (car *proteus-features-box*))))

(define (proteus-remove-feature! sym)
  (if (not (symbol? sym))
      (error "proteus-remove-feature!: expected symbol" sym)
      (begin
        (set-car! *proteus-features-box* (%posix-remove-sym sym (car *proteus-features-box*)))
        (car *proteus-features-box*))))

;; Dynamic R7RS load/include search paths & frozen-modules controls (Issues #1074 / #1148)
(define *proteus-load-paths-prepend* (cons '() '()))
(define *proteus-load-paths-append* (cons '() '()))
(define *proteus-exe-path* (cons #f '()))
(define *proteus-default-prefix* "/usr/local")
(define *proteus-frozen-modules* (cons #t '()))
(define *proteus-max-lib-path-entries* 64)
(define *proteus-max-path-segment-len* 4096)

(define (proteus-set-load-paths-prepend! dirs)
  (set-car! *proteus-load-paths-prepend* dirs))

(define (proteus-set-load-paths-append! dirs)
  (set-car! *proteus-load-paths-append* dirs))

(define (proteus-get-load-paths-prepend)
  (car *proteus-load-paths-prepend*))

(define (proteus-get-load-paths-append)
  (car *proteus-load-paths-append*))

(define (proteus-set-frozen-modules! flag)
  (set-car! *proteus-frozen-modules* (if flag #t #f)))

(define (proteus-frozen-modules?)
  (car *proteus-frozen-modules*))

(define (%posix-join-dir-file dir filename)
  (let ((len (string-length dir)))
    (cond
      ((= len 0) filename)
      ((char=? (string-ref dir (- len 1)) #\/)
       (%posix-str-append2 dir filename))
      (else
       (%posix-str-append2 dir (%posix-str-append2 "/" filename))))))

(define (%posix-safe-path-seg? s)
  (and (string? s)
       (let ((len (string-length s)))
         (and (> len 0)
              (<= len *proteus-max-path-segment-len*)
              (let loop ((i 0))
                (if (>= i len)
                    #t
                    (let* ((ch (string-ref s i))
                           (code (char->integer ch)))
                      (if (or (= code 0) (char=? ch #\\))
                          #f
                          (loop (+ i 1))))))))))

(define (%posix-split-slash s)
  (let ((len (string-length s)))
    (let loop ((start 0) (i 0) (acc '()))
      (cond
        ((>= i len)
         (let ((seg (%posix-substring s start len)))
           (%posix-reverse (if (= (string-length seg) 0) acc (cons seg acc)))))
        ((char=? (string-ref s i) #\/)
         (let ((seg (%posix-substring s start i)))
           (loop (+ i 1) (+ i 1) (if (= (string-length seg) 0) acc (cons seg acc)))))
        (else
         (loop start (+ i 1) acc))))))

(define (%posix-join-slash segs is-abs?)
  (let loop ((xs segs) (acc ""))
    (if (null? xs)
        (if is-abs?
            (if (= (string-length acc) 0) "/" (%posix-str-append2 "/" acc))
            acc)
        (loop (cdr xs)
              (if (= (string-length acc) 0)
                  (car xs)
                  (%posix-str-append2 acc (%posix-str-append2 "/" (car xs))))))))

(define (%posix-normalize-root-dir dir)
  (if (not (string? dir))
      (cons "" 0)
      (let* ((len (string-length dir))
             (is-abs? (and (> len 0) (char=? (string-ref dir 0) #\/)))
             (segs (%posix-split-slash dir)))
        (let loop ((rem segs) (cur '()))
          (cond
            ((null? rem)
             (cons (%posix-join-slash (%posix-reverse cur) is-abs?)
                   (length cur)))
            ((string=? (car rem) ".")
             (loop (cdr rem) cur))
            ((string=? (car rem) "..")
             (cond
               ((and (pair? cur) (not (string=? (car cur) "..")))
                (loop (cdr rem) (cdr cur)))
               (is-abs?
                (loop (cdr rem) cur))
               (else
                (loop (cdr rem) (cons ".." cur)))))
            (else
             (loop (cdr rem) (cons (car rem) cur))))))))

(define (%posix-parse-lib-path-env)
  (let ((env (get-environment-variable "PROTEUS_LIB_PATH")))
    (if (or (not (string? env)) (= (string-length env) 0))
        '()
        (let ((len (string-length env)))
          (let loop ((start 0) (i 0) (acc '()) (count 0))
            (cond
              ((>= count *proteus-max-lib-path-entries*)
               (%posix-reverse acc))
              ((>= i len)
               (let ((seg (%posix-substring env start len)))
                 (%posix-reverse
                  (if (%posix-safe-path-seg? seg)
                      (cons seg acc)
                      acc))))
              ((char=? (string-ref env i) #\:)
               (let ((seg (%posix-substring env start i)))
                 (if (%posix-safe-path-seg? seg)
                     (loop (+ i 1) (+ i 1) (cons seg acc) (+ count 1))
                     (loop (+ i 1) (+ i 1) acc count))))
              (else
               (loop start (+ i 1) acc count))))))))

(define (%posix-readlink-self-exe)
  (let* ((buf (make-bytevector 4096 0))
         (n (sys-readlinkat *sys-at-fdcwd* "/proc/self/exe" buf 4096)))
    (if (and (> n 0) (< n 4096))
        (let ((out (make-string n)))
          (let copy ((i 0))
            (if (>= i n)
                out
                (begin
                  (string-set! out i (integer->char (bytevector-u8-ref buf i)))
                  (copy (+ i 1))))))
        #f)))

(define (proteus-capture-exe-path! p)
  (if (and (not (car *proteus-exe-path*))
           (string? p)
           (> (string-length p) 0))
      (let ((slash-idx (%srfi193-last-slash-index p)))
        (if (>= slash-idx 0)
            (set-car! *proteus-exe-path* p)
            (let ((self-exe (%posix-readlink-self-exe)))
              (set-car! *proteus-exe-path* (if self-exe self-exe p)))))
      (if (not (car *proteus-exe-path*))
          (let ((self-exe (%posix-readlink-self-exe)))
            (if self-exe
                (set-car! *proteus-exe-path* self-exe)))))
  (car *proteus-exe-path*))

(define (%posix-exe-lib-dir)
  (let ((exe (let ((cur (car *proteus-exe-path*)))
               (if cur cur (%posix-readlink-self-exe)))))
    (if (and (string? exe) (%posix-safe-path-seg? exe))
        (let ((slash-idx (%srfi193-last-slash-index exe)))
          (if (>= slash-idx 0)
              (let* ((exe-dir (%posix-substring exe 0 (+ slash-idx 1)))
                     (raw-lib (%posix-join-dir-file exe-dir "../lib/proteus")))
                (%posix-normalize-root-dir raw-lib))
              #f))
        #f)))

(define (%posix-prefix-lib-dir)
  (let* ((env-prefix (get-environment-variable "PROTEUS_PREFIX"))
         (prefix (if (and (string? env-prefix) (%posix-safe-path-seg? env-prefix))
                     env-prefix
                     *proteus-default-prefix*))
         (raw-lib (%posix-join-dir-file prefix "lib/proteus")))
    (%posix-normalize-root-dir raw-lib)))

(define (%posix-try-dir-list dirs filename)
  (let loop ((ds dirs))
    (if (not (pair? ds))
        #f
        (let ((d (car ds)))
          (if (%posix-safe-path-seg? d)
              (let* ((norm (%posix-normalize-root-dir d))
                     (root-str (car norm))
                     (floor (cdr norm))
                     (cand (%posix-join-dir-file root-str filename)))
                (if (file-exists? cand)
                    (cons cand floor)
                    (loop (cdr ds))))
              (loop (cdr ds)))))))

(define (proteus-resolve-load-path-with-root filename)
  (if (or (not (string? filename))
          (= (string-length filename) 0))
      #f
      (if (char=? (string-ref filename 0) #\/)
          (if (file-exists? filename)
              (cons filename 0)
              #f)
          ;; Tier 1: -I <dir>
          (or (%posix-try-dir-list (car *proteus-load-paths-prepend*) filename)
              ;; Tier 2: PROTEUS_LIB_PATH
              (%posix-try-dir-list (%posix-parse-lib-path-env) filename)
              ;; Tier 3: CWD ./ and ./lib/
              (if (file-exists? filename)
                  (cons filename 0)
                  (let ((lib-cand (%posix-join-dir-file "lib" filename)))
                    (if (file-exists? lib-cand)
                        (cons lib-cand 1)
                        #f)))
              ;; Tier 4: Installed <exe-dir>/../lib/proteus and $PROTEUS_PREFIX/lib/proteus
              (let ((exe-dir (%posix-exe-lib-dir)))
                (if exe-dir
                    (let ((cand (%posix-join-dir-file (car exe-dir) filename)))
                      (if (file-exists? cand)
                          (cons cand (cdr exe-dir))
                          #f))
                    #f))
              (let ((pfx-dir (%posix-prefix-lib-dir)))
                (let ((cand (%posix-join-dir-file (car pfx-dir) filename)))
                  (if (file-exists? cand)
                      (cons cand (cdr pfx-dir))
                      #f)))
              ;; Tier 5: -A <dir>
              (%posix-try-dir-list (car *proteus-load-paths-append*) filename)))))

(define (proteus-resolve-load-path filename)
  (if (or (not (string? filename))
          (= (string-length filename) 0)
          (char=? (string-ref filename 0) #\/))
      filename
      (let ((res (proteus-resolve-load-path-with-root filename)))
        (if res (car res) filename))))

;;; -----------------------------------------------------------------------
;;; Non-blocking FD readiness check via POSIX poll / ppoll (Issue #849)
;;; -----------------------------------------------------------------------
;; struct pollfd { int fd; short events; short revents; } = 8 bytes
;; POLLIN = 1, POLLERR = 8, POLLHUP = 16. Events = 1.
(cond-expand
  ((or aarch64 arm64)
   (define *sys-poll* 73) ; ppoll syscall on aarch64
   (define *sys-socket* 198)
   (define *sys-bind* 200)
   (define *sys-listen* 201)
   (define *sys-accept* 202)
   (define *sys-connect* 203)
   (define *sys-getsockname* 204)
   (define *sys-getpeername* 205)
   (define *sys-sendto* 206)
   (define *sys-recvfrom* 207)
   (define *sys-setsockopt* 208)
   (define *sys-getsockopt* 209)
   (define *sys-shutdown* 210)
   (define *sys-accept4* 242)
   (define *sys-fcntl* 25)
   (define *sys-getcwd* 17)
   (define *sys-mkdirat* 34)
   (define *sys-renameat* 38)
   (define *sys-chdir* 49)
   (define *sys-pipe2* 59)
   (define *sys-getdents64* 61)
   (define *sys-readlinkat* 78)
   (define *sys-newfstatat* 79)
   (define *sys-fstat* 80)
   (define *sys-nanosleep* 101)
   (define *sys-getpid* 172)
   (define *sys-getrandom* 278)
   (define *sys-epoll-create1* 20)
   (define *sys-epoll-ctl* 21)
   (define *sys-epoll-pwait* 22)
   (define *sys-kill* 129)
   (define *sys-getppid* 173)
   (define *sys-prctl* 167)
   (define *sys-rt-sigprocmask* 135)
   (define *sys-rt-sigaction* 134)
   (define *sys-signalfd4* 74)
   (define *sys-sendfile* 71)
   (define *sys-io-uring-setup* 425)
   (define *sys-io-uring-enter* 426)
   (define *sys-io-uring-register* 427)
   (define *sys-setpgid* 154))
  (else
   (define *sys-poll* 7)  ; poll syscall on x86_64
   (define *sys-socket* 41)
   (define *sys-connect* 42)
   (define *sys-accept* 43)
   (define *sys-sendto* 44)
   (define *sys-recvfrom* 45)
   (define *sys-shutdown* 48)
   (define *sys-bind* 49)
   (define *sys-listen* 50)
   (define *sys-getsockname* 51)
   (define *sys-getpeername* 52)
   (define *sys-setsockopt* 54)
   (define *sys-getsockopt* 55)
   (define *sys-fcntl* 72)
   (define *sys-accept4* 288)
   (define *sys-fstat* 5)
   (define *sys-nanosleep* 35)
   (define *sys-getpid* 39)
   (define *sys-getcwd* 79)
   (define *sys-chdir* 80)
   (define *sys-mkdir* 83)
   (define *sys-getdents64* 217)
   (define *sys-mkdirat* 258)
   (define *sys-newfstatat* 262)
   (define *sys-unlinkat* 263)
   (define *sys-renameat* 264)
   (define *sys-readlinkat* 267)
   (define *sys-pipe2* 293)
   (define *sys-getrandom* 318)
   (define *sys-epoll-create1* 291)
   (define *sys-epoll-ctl* 233)
   (define *sys-epoll-pwait* 281)
   (define *sys-kill* 62)
   (define *sys-getppid* 110)
   (define *sys-prctl* 157)
   (define *sys-rt-sigprocmask* 14)
   (define *sys-rt-sigaction* 13)
   (define *sys-signalfd4* 289)
   (define *sys-sendfile* 40)
   (define *sys-io-uring-setup* 425)
   (define *sys-io-uring-enter* 426)
   (define *sys-io-uring-register* 427)
   (define *sys-setpgid* 109)))

(define (sys-fd-ready? fd)
  (if (< fd 0)
      #t
      (let* ((cell (cons 0 0))
             (ptr (%ptr-untag cell)))
        (%raw-store! ptr 0 (%to-raw fd))
        (%raw-store! ptr 4 (%to-raw 1))
        (%raw-store! ptr 6 0)
        (let ((ret (cond-expand
                     ((or aarch64 arm64)
                      (%to-fixnum (%raw-syscall (%to-raw *sys-poll*) ptr (%to-raw 1) 0 0 0 0)))
                     (else
                      (%to-fixnum (%raw-syscall (%to-raw *sys-poll*) ptr (%to-raw 1) 0 0 0 0))))))
          (let ((revents (%to-fixnum (%raw-load-u8 ptr 6))))
            (%raw-store! ptr 0 0)
            (%raw-store! ptr 8 0)
            (if (> ret 0)
                (not (= (bitwise-and revents 25) 0))
                #f))))))

;;; -----------------------------------------------------------------------
;;; §6.14 / SRFI 106 Direct Linux Socket & fcntl Syscalls (Issue #1116)
;;; Zero-allocation pointer conversion immediately before %raw-syscall
;;; so copying GC cannot relocate bytevector storage across the syscall.
;;; -----------------------------------------------------------------------

(define (%posix-buf-ptr buf)
  (cond
    ((not buf) 0)
    ((integer? buf) (if (= buf 0) 0 (%to-raw buf)))
    ((bytevector? buf) (%ptr-add (%ptr-untag buf) 8))
    ((and (pair? buf) (bytevector? (car buf)))
     (%ptr-add (%ptr-untag (car buf)) (+ 8 (cdr buf))))
    (else buf)))

(define (sys-socket domain type protocol)
  (%to-fixnum (%raw-syscall (%to-raw *sys-socket*) (%to-raw domain) (%to-raw type) (%to-raw protocol) 0 0 0)))

(define (sys-bind fd addr addrlen)
  (let ((ptr (%posix-buf-ptr addr)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-bind*) (%to-raw fd) ptr (%to-raw addrlen) 0 0 0))))

(define (sys-listen fd backlog)
  (%to-fixnum (%raw-syscall (%to-raw *sys-listen*) (%to-raw fd) (%to-raw backlog) 0 0 0 0)))

(define (sys-accept fd addr addrlen)
  (let ((aptr (%posix-buf-ptr addr))
        (lptr (%posix-buf-ptr addrlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-accept*) (%to-raw fd) aptr lptr 0 0 0))))

(define (sys-accept4 fd addr addrlen flags)
  (let ((aptr (%posix-buf-ptr addr))
        (lptr (%posix-buf-ptr addrlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-accept4*) (%to-raw fd) aptr lptr (%to-raw flags) 0 0))))

(define (sys-connect fd addr addrlen)
  (let ((ptr (%posix-buf-ptr addr)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-connect*) (%to-raw fd) ptr (%to-raw addrlen) 0 0 0))))

(define (sys-sendto fd buf len flags dest addrlen)
  (let ((bptr (%posix-buf-ptr buf))
        (dptr (%posix-buf-ptr dest)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-sendto*) (%to-raw fd) bptr (%to-raw len) (%to-raw flags) dptr (%to-raw addrlen)))))

(define (sys-recvfrom fd buf len flags src addrlen)
  (let ((bptr (%posix-buf-ptr buf))
        (sptr (%posix-buf-ptr src))
        (lptr (%posix-buf-ptr addrlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-recvfrom*) (%to-raw fd) bptr (%to-raw len) (%to-raw flags) sptr lptr))))

(define (sys-shutdown fd how)
  (%to-fixnum (%raw-syscall (%to-raw *sys-shutdown*) (%to-raw fd) (%to-raw how) 0 0 0 0)))

(define (sys-setsockopt fd level optname optval optlen)
  (let ((ptr (%posix-buf-ptr optval)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-setsockopt*) (%to-raw fd) (%to-raw level) (%to-raw optname) ptr (%to-raw optlen) 0))))

(define (sys-getsockopt fd level optname optval optlen)
  (let ((vptr (%posix-buf-ptr optval))
        (lptr (%posix-buf-ptr optlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getsockopt*) (%to-raw fd) (%to-raw level) (%to-raw optname) vptr lptr 0))))

(define (sys-getsockname fd addr addrlen)
  (let ((aptr (%posix-buf-ptr addr))
        (lptr (%posix-buf-ptr addrlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getsockname*) (%to-raw fd) aptr lptr 0 0 0))))

(define (sys-getpeername fd addr addrlen)
  (let ((aptr (%posix-buf-ptr addr))
        (lptr (%posix-buf-ptr addrlen)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getpeername*) (%to-raw fd) aptr lptr 0 0 0))))

(define (sys-fcntl fd cmd arg)
  (%to-fixnum (%raw-syscall (%to-raw *sys-fcntl*) (%to-raw fd) (%to-raw cmd) (%to-raw arg) 0 0 0)))

;;; -----------------------------------------------------------------------
;;; §6.14 / SRFI 170 Direct Linux POSIX Filesystem / Dir / Proc Syscalls (#1117)
;;; -----------------------------------------------------------------------

(define (%posix-path-ptr path)
  (if (string? path) (%ptr-untag path) (%posix-buf-ptr path)))

(define (sys-newfstatat dirfd path statbuf flags)
  (let ((pptr (%posix-path-ptr path))
        (sptr (%posix-buf-ptr statbuf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-newfstatat*) (%to-raw dirfd) pptr sptr (%to-raw flags) 0 0))))

(define (sys-fstat fd statbuf)
  (let ((sptr (%posix-buf-ptr statbuf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-fstat*) (%to-raw fd) sptr 0 0 0 0))))

(define (sys-getdents64 fd dirp count)
  (let ((dptr (%posix-buf-ptr dirp)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getdents64*) (%to-raw fd) dptr (%to-raw count) 0 0 0))))

(define (sys-mkdirat dirfd path mode)
  (let ((pptr (%posix-path-ptr path)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-mkdirat*) (%to-raw dirfd) pptr (%to-raw mode) 0 0 0))))

(define (sys-mkdir path mode)
  (sys-mkdirat *sys-at-fdcwd* path mode))

(define (sys-unlinkat dirfd path flags)
  (let ((pptr (%posix-path-ptr path)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-unlinkat*) (%to-raw dirfd) pptr (%to-raw flags) 0 0 0))))

(define (sys-renameat olddirfd oldpath newdirfd newpath)
  (let ((optr (%posix-path-ptr oldpath))
        (nptr (%posix-path-ptr newpath)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-renameat*) (%to-raw olddirfd) optr (%to-raw newdirfd) nptr 0 0))))

(define (sys-rename oldpath newpath)
  (sys-renameat *sys-at-fdcwd* oldpath *sys-at-fdcwd* newpath))

(define (sys-readlinkat dirfd path buf bufsiz)
  (let ((pptr (%posix-path-ptr path))
        (bptr (%posix-buf-ptr buf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-readlinkat*) (%to-raw dirfd) pptr bptr (%to-raw bufsiz) 0 0))))

(define (sys-getcwd buf size)
  (let ((bptr (%posix-buf-ptr buf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getcwd*) bptr (%to-raw size) 0 0 0 0))))

(define (sys-chdir path)
  (let ((pptr (%posix-path-ptr path)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-chdir*) pptr 0 0 0 0 0))))

(define (sys-getpid)
  (%to-fixnum (%raw-syscall (%to-raw *sys-getpid*) 0 0 0 0 0 0)))

(define (sys-nanosleep req rem)
  (let ((rq (%posix-buf-ptr req))
        (rm (%posix-buf-ptr rem)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-nanosleep*) rq rm 0 0 0 0))))

(define (sys-pipe2 fds flags)
  (let ((fptr (%posix-buf-ptr fds)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-pipe2*) fptr (%to-raw flags) 0 0 0 0))))

(define (sys-pipe fds)
  (sys-pipe2 fds 0))

(define (sys-getrandom buf len flags)
  (let ((bptr (%posix-buf-ptr buf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-getrandom*) bptr (%to-raw len) (%to-raw flags) 0 0 0))))

;;; -----------------------------------------------------------------------
;;; §6.14 / SRFI 18 Direct Linux epoll Syscalls (Issue #1120)
;;; -----------------------------------------------------------------------

(define (sys-epoll-create1 flags)
  (%to-fixnum (%raw-syscall (%to-raw *sys-epoll-create1*) (%to-raw flags) 0 0 0 0 0)))

(define (sys-epoll-ctl epfd op fd event)
  (let ((eptr (%posix-buf-ptr event)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-epoll-ctl*) (%to-raw epfd) (%to-raw op) (%to-raw fd) eptr 0 0))))

(define (sys-epoll-pwait epfd events maxevents timeout-ms)
  (let ((eptr (%posix-buf-ptr events)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-epoll-pwait*) (%to-raw epfd) eptr (%to-raw maxevents) (%to-raw timeout-ms) 0 0))))

;;; -----------------------------------------------------------------------
;;; §6.14 / Issue #1131 Process Supervision, PR_SET_PDEATHSIG & signalfd4
;;; -----------------------------------------------------------------------

(define (sys-kill pid sig)
  (%to-fixnum (%raw-syscall (%to-raw *sys-kill*) (%to-raw pid) (%to-raw sig) 0 0 0 0)))

(define (sys-getppid)
  (%to-fixnum (%raw-syscall (%to-raw *sys-getppid*) 0 0 0 0 0 0)))

(define (sys-prctl option arg2 arg3 arg4 arg5)
  (%to-fixnum (%raw-syscall (%to-raw *sys-prctl*) (%to-raw option) (%to-raw arg2) (%to-raw arg3) (%to-raw arg4) (%to-raw arg5) 0)))

(define (sys-rt-sigprocmask how set-bv oldset-bv sigsetsize)
  (let ((sptr (%posix-buf-ptr set-bv))
        (optr (%posix-buf-ptr oldset-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-rt-sigprocmask*) (%to-raw how) sptr optr (%to-raw sigsetsize) 0 0))))

(define (sys-signalfd4 ufd mask-bv sigsetsize flags)
  (let ((mptr (%posix-buf-ptr mask-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-signalfd4*) (%to-raw ufd) mptr (%to-raw sigsetsize) (%to-raw flags) 0 0))))

;;; -----------------------------------------------------------------------
;;; §6.14 / Issue #1145 Signal Action, Zero-Copy sendfile & io_uring Syscalls
;;; -----------------------------------------------------------------------

(define (sys-rt-sigaction signum act-bv oldact-bv sigsetsize)
  (let ((aptr (%posix-buf-ptr act-bv))
        (optr (%posix-buf-ptr oldact-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-rt-sigaction*) (%to-raw signum) aptr optr (%to-raw sigsetsize) 0 0))))

(define (sys-ignore-sigpipe!)
  ;; struct sigaction: sa_handler (u64) = SIG_IGN (1), flags/restorer/mask = 0
  (let ((act (make-bytevector 32 0)))
    (bytevector-u8-set! act 0 1)
    (sys-rt-sigaction 13 act #f 8)))

(define (sys-sendfile out-fd in-fd off-bv count)
  (let ((optr (%posix-buf-ptr off-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-sendfile*) (%to-raw out-fd) (%to-raw in-fd) optr (%to-raw count) 0 0))))

(define (sys-io-uring-setup entries params-bv)
  (let ((pptr (%posix-buf-ptr params-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-io-uring-setup*) (%to-raw entries) pptr 0 0 0 0))))

(define (sys-io-uring-enter fd to-submit min-complete flags sig-bv sigsz)
  (let ((sptr (%posix-buf-ptr sig-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-io-uring-enter*) (%to-raw fd) (%to-raw to-submit) (%to-raw min-complete) (%to-raw flags) sptr (%to-raw sigsz)))))

(define (sys-io-uring-register fd opcode arg-bv nr-args)
  (let ((aptr (%posix-buf-ptr arg-bv)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-io-uring-register*) (%to-raw fd) (%to-raw opcode) aptr (%to-raw nr-args) 0 0))))

(define (sys-io-uring-probe)
  (let* ((params (make-bytevector 120 0))
         (fd (sys-io-uring-setup 8 params)))
    (if (>= fd 0)
        (begin
          (sys-close fd)
          #t)
        #f)))

(define (sys-read-bv fd buf count)
  (let ((bptr (%posix-buf-ptr buf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-read*) (%to-raw fd) bptr (%to-raw count) 0 0 0))))

(define (sys-write-bv fd buf count)
  (let ((bptr (%posix-buf-ptr buf)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-write*) (%to-raw fd) bptr (%to-raw count) 0 0 0))))

(define (sys-waitpid-status pid options)
  (let* ((st-cell (cons 0 0))
         (st-ptr (%ptr-untag st-cell)))
    (%raw-store! st-ptr 0 0)
    (let loop ()
      (let ((ret (sys-wait4 pid st-ptr options 0)))
        (cond
          ((= ret -4) (loop)) ; EINTR: retry wait4
          ((<= ret 0) (cons ret 0))
          (else
           (let* ((lo (%raw-load-u8 st-ptr 0))
                  (hi (%raw-load-u8 st-ptr 1))
                  (termsig (bitwise-and lo 127)))
             (cons ret (if (= termsig 0) hi (+ 128 termsig))))))))))

;; -----------------------------------------------------------------------
;; §6.14 / Issue #1108 Process Group, Offset Write & Zero-Alloc Spawn
;; -----------------------------------------------------------------------

(define (sys-setpgid pid pgid)
  (%to-fixnum (%raw-syscall (%to-raw *sys-setpgid*) (%to-raw pid) (%to-raw pgid) 0 0 0 0)))

(define (sys-write-bv-offset fd buf offset count)
  (let ((bptr (%ptr-add (%posix-buf-ptr buf) offset)))
    (%to-fixnum (%raw-syscall (%to-raw *sys-write*) (%to-raw fd) bptr (%to-raw count) 0 0 0))))

(define (%posix-assoc-str key alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((string=? key (car (car cur))) (car cur))
      (else (loop (cdr cur))))))

(define (%posix-merge-env env-alist)
  (let validate ((cur env-alist))
    (if (pair? cur)
        (let ((entry (car cur)))
          (if (not (pair? entry))
              (error "process-run: invalid env entry" entry))
          (let ((k (car entry))
                (v (cdr entry)))
            (if (or (not (%posix-safe-arg? k))
                    (= (string-length k) 0)
                    (%posix-string-contains-char? k #\=)
                    (not (%posix-safe-arg? v)))
                (error "process-run: invalid env key or value" entry))
            (validate (cdr cur))))
        (if (not (null? cur))
            (error "process-run: env must be proper alist" env-alist))))
  (let* ((base (get-environment-variables))
         (kept
          (let filter-base ((xs base) (acc '()))
            (if (null? xs)
                (%posix-reverse acc)
                (let ((entry (car xs)))
                  (if (%posix-assoc-str (car entry) env-alist)
                      (filter-base (cdr xs) acc)
                      (filter-base (cdr xs) (cons entry acc)))))))
         (merged
          (let add-overrides ((xs env-alist) (acc (%posix-reverse kept)))
            (if (null? xs)
                (%posix-reverse acc)
                (add-overrides (cdr xs) (cons (car xs) acc))))))
    (let make-strs ((xs merged) (acc '()))
      (if (null? xs)
          (%posix-reverse acc)
          (let* ((e (car xs))
                 (s (%posix-str-append2 (car e) (%posix-str-append2 "=" (cdr e)))))
            (make-strs (cdr xs) (cons s acc)))))))

(define (%posix-build-ptr-array strs)
  (let* ((n (length strs))
         (bv (%make-bytevector (* (+ n 1) 8)))
         (base (%ptr-add (%ptr-untag bv) 8)))
    (let fill ((i 0) (cur strs))
      (if (< i n)
          (begin
            (%raw-store! base (* i 8) (%ptr-untag (car cur)))
            (fill (+ i 1) (cdr cur)))
          (%raw-store! base (* n 8) 0)))
    (cons bv base)))

(define (%posix-spawn-with-fds argv env-alist cwd in-r out-w err-w close-fds)
  (if (not (pair? argv))
      (error "process-run: expected non-empty argv list" argv))
  (let validate-argv ((cur argv))
    (cond
      ((null? cur) #t)
      ((pair? cur)
       (if (not (%posix-safe-arg? (car cur)))
           (error "process-run: invalid or NUL argument in argv" (car cur)))
       (validate-argv (cdr cur)))
      (else
       (error "process-run: argv must be proper list of strings" argv))))
  (if (= (string-length (car argv)) 0)
      (error "process-run: empty executable name" (car argv)))
  (if cwd
      (if (or (not (%posix-safe-arg? cwd)) (= (string-length cwd) 0))
          (error "process-run: invalid cwd" cwd)))
  (let ((exe (%posix-resolve-executable (car argv))))
    (if (not exe)
        (cons 'not-found 127)
        (let* ((argv-pair (%posix-build-ptr-array argv))
               (argv-bv (car argv-pair))
               (argv-base (cdr argv-pair))
               (env-strs (if env-alist (%posix-merge-env env-alist) #f))
               (env-pair (if env-strs (%posix-build-ptr-array env-strs) #f))
               (envp-bv (if env-pair (car env-pair) #f))
               (envp-base (if env-pair (cdr env-pair) (sys-environ-ptr))))
          (flush-output-port)
          (guard (ex (else #f))
            (flush-output-port (current-error-port)))
          (let ((pid (sys-fork)))
            (cond
              ((< pid 0)
               (cons 'error pid))
              ((= pid 0)
               ;; Zero-allocation child setup before execve
               (sys-setpgid 0 0)
               (if cwd
                   (if (< (sys-chdir cwd) 0)
                       (%raw-syscall (%to-raw *sys-exit*) (%to-raw 126) 0 0 0 0 0)))
               (if (and (>= in-r 0) (not (= in-r 0)))
                   (sys-dup2 in-r 0))
               (if (and (>= out-w 0) (not (= out-w 1)))
                   (sys-dup2 out-w 1))
               (if (and (>= err-w 0) (not (= err-w 2)))
                   (sys-dup2 err-w 2))
               (let close-loop ((fds close-fds))
                 (if (pair? fds)
                     (let ((fd (car fds)))
                       (if (> fd 2)
                           (%raw-syscall (%to-raw *sys-close*) (%to-raw fd) 0 0 0 0 0))
                       (close-loop (cdr fds)))))
               (sys-execve exe argv-base envp-base)
               (%raw-syscall (%to-raw *sys-exit*) (%to-raw 127) 0 0 0 0 0))
              (else
               ;; Keep GC-managed buffers alive across fork
               (if (and (bytevector? argv-bv)
                        (or (not envp-bv) (bytevector? envp-bv))
                        (or (not env-strs) (pair? env-strs) (null? env-strs))
                        (string? exe))
                   (cons 'ok pid)
                   (cons 'ok pid)))))))))




