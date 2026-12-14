;;; =======================================================================
;;; Proteus SRFI 170 Test Suite (POSIX API Essential Subset - Issue #1117)
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme file)
        (scheme write)
        (srfi 170))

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

(define (run-srfi-170-tests)
  ;; 1. pid, posix-time, monotonic-time, sleep-nanoseconds
  (let ((my-pid (pid)))
    (assert-true "pid > 0" (and (integer? my-pid) (> my-pid 0)))
    (let* ((pt (posix-time))
           (mt1 (monotonic-time))
           (_slp (sleep-nanoseconds 1000000))
           (mt2 (monotonic-time)))
      (assert-true "posix-time sec > 1700000000" (> (car pt) 1700000000))
      (assert-true "monotonic-time progressed"
                   (or (> (car mt2) (car mt1))
                       (and (= (car mt2) (car mt1))
                            (>= (cdr mt2) (cdr mt1)))))

      ;; 2. Directory & file creation, current-directory, file-info, directory-files
      (let* ((orig-cwd (current-directory))
             (tmp-dir (string-append "build/tmp_srfi170_" (number->string my-pid)))
             (sub-dir (string-append tmp-dir "/sub"))
             (reg-file (string-append tmp-dir "/hello.txt"))
             (dot-file (string-append tmp-dir "/.hidden")))
        (assert-true "current-directory is non-empty string"
                     (and (string? orig-cwd) (> (string-length orig-cwd) 0)))
        ;; Clean slate if stale
        (if (file-exists? reg-file) (delete-file reg-file))
        (if (file-exists? dot-file) (delete-file dot-file))
        (guard (ex (else #f)) (delete-directory sub-dir))
        (guard (ex (else #f)) (delete-directory tmp-dir))

        (create-directory tmp-dir)
        (create-directory sub-dir)
        ;; Duplicate create-directory raises posix-error EEXIST
        (assert-true "duplicate create-directory raises EEXIST"
                     (guard (ex ((posix-error? ex)
                                 (and (eq? (posix-error-name ex) 'EEXIST)
                                      (= (posix-error-number ex) 17)
                                      (string? (posix-error-message ex))))
                                (else #f))
                       (create-directory tmp-dir)
                       #f))

        (let ((p (open-binary-output-file reg-file)))
          (write-bytevector (string->utf8 "SRFI-170-OK") p)
          (close-output-port p))
        (let ((dp (open-binary-output-file dot-file)))
          (write-u8 42 dp)
          (close-output-port dp))

        ;; file-info on directory & regular file & port
        (let ((dfi (file-info tmp-dir))
              (ffi (file-info reg-file #f)))
          (assert-true "tmp-dir file-info?" (file-info? dfi))
          (assert-true "tmp-dir is directory?" (file-info:directory? dfi))
          (assert-true "tmp-dir not regular?" (not (file-info:regular? dfi)))
          (assert-true "hello.txt is regular?" (file-info:regular? ffi))
          (assert-true "hello.txt size == 11" (= (file-info:size ffi) 11))
          (assert-true "hello.txt uid >= 0" (>= (file-info:uid ffi) 0))
          (assert-true "hello.txt gid >= 0" (>= (file-info:gid ffi) 0))
          (assert-true "hello.txt nlinks >= 1" (>= (file-info:nlinks ffi) 1))
          (assert-true "hello.txt inode > 0" (> (file-info:inode ffi) 0))
          (assert-true "hello.txt mtime pair" (pair? (file-info:mtime ffi)))
          (let ((rp (open-binary-input-file reg-file)))
            (let ((pfi (file-info rp)))
              (assert-true "port file-info? size == 11" (= (file-info:size pfi) 11))
              (assert-true "port inode matches path inode"
                           (= (file-info:inode pfi) (file-info:inode ffi))))
            (close-input-port rp)))

        ;; directory-files with dotfiles=#f vs #t
        (let ((no-dots (directory-files tmp-dir #f))
              (with-dots (directory-files tmp-dir #t)))
          (assert-true "directory-files hides dotfiles by default"
                       (and (member "hello.txt" no-dots)
                            (member "sub" no-dots)
                            (not (member ".hidden" no-dots))
                            (not (member "." no-dots))
                            (not (member ".." no-dots))))
          (assert-true "directory-files #t shows .hidden without . or .."
                       (and (member ".hidden" with-dots)
                            (member "hello.txt" with-dots)
                            (not (member "." with-dots))
                            (not (member ".." with-dots)))))

        ;; current-directory chdir roundtrip
        (current-directory tmp-dir)
        (assert-true "hello.txt visible after chdir" (file-exists? "hello.txt"))
        (current-directory orig-cwd)
        (assert-eq "current-directory restored" orig-cwd (current-directory))

        ;; 3. Negative tests: ENOENT & CWE-22 NUL-byte rejection
        (assert-true "file-info missing raises ENOENT"
                     (guard (ex ((posix-error? ex)
                                 (and (eq? (posix-error-name ex) 'ENOENT)
                                      (= (posix-error-number ex) 2)))
                                (else #f))
                       (file-info (string-append tmp-dir "/no_such_file"))
                       #f))
        (let ((nul-path (string-append "abc" (string (integer->char 0)) "def")))
          (assert-true "file-info rejects NUL-byte path (CWE-22)"
                       (guard (ex ((posix-error? ex) #t) (else #f))
                         (file-info nul-path)
                         #f)))

        ;; Cleanup tmp-dir
        (delete-file reg-file)
        (delete-file dot-file)
        (delete-directory sub-dir)
        (delete-directory tmp-dir)
        (assert-true "deleted tmp-dir" (not (file-exists? tmp-dir)))))

    ;; 4. sys-pipe2 (O_CLOEXEC=524288) + fd-backed ports + fstat FIFO predicate
    (let ((fds (make-bytevector 8 0)))
      (assert-eq "sys-pipe2 returns 0" 0 (sys-pipe2 fds 524288))
      (let* ((rfd (+ (bytevector-u8-ref fds 0)
                     (+ (* (bytevector-u8-ref fds 1) 256)
                        (+ (* (bytevector-u8-ref fds 2) 65536)
                           (* (bytevector-u8-ref fds 3) 16777216)))))
             (wfd (+ (bytevector-u8-ref fds 4)
                     (+ (* (bytevector-u8-ref fds 5) 256)
                        (+ (* (bytevector-u8-ref fds 6) 65536)
                           (* (bytevector-u8-ref fds 7) 16777216)))))
             (pfi (file-info rfd))
             (out (%open-fd-output-port wfd #t))
             (in (%open-fd-input-port rfd #t)))
        (assert-true "pipe fd is fifo?" (file-info:fifo? pfi))
        (write-u8 65 out)
        (write-u8 66 out)
        (flush-output-port out)
        (assert-eq "pipe byte 0" 65 (read-u8 in))
        (assert-eq "pipe byte 1" 66 (read-u8 in))
        (close-output-port out)
        (close-input-port in)))))

(run-srfi-170-tests)
(display "PASS\n")
(flush-output-port)
