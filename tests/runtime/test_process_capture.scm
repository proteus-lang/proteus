;;; =======================================================================
;;; Proteus (proteus process) Test Suite (Issue #1108)
;;; Portable across all 5 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme file)
        (scheme write)
        (srfi 170)
        (proteus process))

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

(define (assert-raises msg thunk)
  (let ((ok? (guard (ex (else #t))
               (thunk)
               #f)))
    (assert-true msg ok?)))

(define (make-repeat-string ch count)
  (utf8->string (make-bytevector count (char->integer ch))))

(define (run-process-capture-tests)
  ;; 1. Basic execution, non-zero exit code, missing executable (127)
  (let ((r1 (process-capture (list "/bin/echo" "hello-1108"))))
    (assert-true "r1 is process-result" (process-result? r1))
    (assert-eq "r1 exit 0" 0 (process-result-exit-code r1))
    (assert-eq "r1 stdout" "hello-1108\n" (process-result-stdout r1))
    (assert-eq "r1 stderr" "" (process-result-stderr r1))
    (assert-eq "r1 not timed-out" #f (process-result-timed-out? r1))
    (assert-eq "r1 not truncated" #f (process-result-truncated? r1))
    (assert-true "r1 elapsed >= 0" (>= (process-result-elapsed-ns r1) 0)))

  (let ((r2 (process-run (list "/bin/sh" "-c" "exit 42"))))
    (assert-eq "r2 exit 42" 42 (process-result-exit-code r2)))

  (let ((r3 (process-run (list "nonexistent_proteus_cmd_1108_xyz"))))
    (assert-eq "r3 missing cmd exit 127" 127 (process-result-exit-code r3)))

  ;; 2. > 64 KiB simultaneous stdout + stderr deadlock-free capture (128 KiB each)
  (let ((r-big (process-run
                 (list "/bin/sh" "-c"
                       "(dd if=/dev/zero bs=1024 count=128 2>/dev/null | tr '\\0' 'O') & (dd if=/dev/zero bs=1024 count=128 2>/dev/null | tr '\\0' 'E' >&2) & wait"))))
    (assert-eq "big concurrent exit 0" 0 (process-result-exit-code r-big))
    (assert-eq "big stdout 128 KiB" 131072 (bytevector-length (process-result-stdout-bytes r-big)))
    (assert-eq "big stderr 128 KiB" 131072 (bytevector-length (process-result-stderr-bytes r-big)))
    (assert-eq "big not truncated" #f (process-result-truncated? r-big)))

  ;; 3. 100 KiB stdin feed + early-close SIGPIPE resilience
  (let* ((payload (make-repeat-string #\A 102400))
         (r-in (process-run (list "cat") (list (cons 'stdin payload)))))
    (assert-eq "cat stdin exit 0" 0 (process-result-exit-code r-in))
    (assert-eq "cat stdin len 100 KiB" 102400 (bytevector-length (process-result-stdout-bytes r-in)))
    (assert-eq "cat stdin content match" payload (process-result-stdout r-in)))

  (let ((r-sigpipe (process-run (list "/bin/true")
                                (list (cons 'stdin (make-repeat-string #\Z 131072))))))
    (assert-eq "SIGPIPE resilience exit 0" 0 (process-result-exit-code r-sigpipe)))

  ;; 4. cwd, env override, and merge-stderr?
  (let ((tmp (make-temp-directory "p1108")))
    (assert-true "tmp is dir" (file-directory? tmp))
    (assert-eq "tmp mode 0700" 448 (bitwise-and (file-info:mode (file-info tmp)) 511))

    (let ((r-cwd (process-run (list "pwd") (list (cons 'cwd tmp)))))
      (assert-eq "cwd exit 0" 0 (process-result-exit-code r-cwd))
      (assert-eq "cwd stdout" (string-append tmp "\n") (process-result-stdout r-cwd)))

    (let ((r-env (process-run
                   (list "/bin/sh" "-c" "printf '%s' \"$PROTEUS_ENV_1108\"")
                   (list (cons 'env (list (cons "PROTEUS_ENV_1108" "val-1108")))))))
      (assert-eq "env exit 0" 0 (process-result-exit-code r-env))
      (assert-eq "env value" "val-1108" (process-result-stdout r-env)))

    (let ((r-merge (process-run
                     (list "/bin/sh" "-c" "printf 'OUT'; printf 'ERR' >&2")
                     (list (cons 'merge-stderr? #t)))))
      (assert-eq "merge exit 0" 0 (process-result-exit-code r-merge))
      (assert-eq "merge stdout len 6" 6 (string-length (process-result-stdout r-merge)))
      (assert-eq "merge stderr empty" "" (process-result-stderr r-merge)))

    ;; 5. Timeout & process-group termination (child + grandchild sleep)
    (let ((r-to (process-capture (list "/bin/sh" "-c" "sleep 30 & wait") 150)))
      (assert-eq "timeout flag #t" #t (process-result-timed-out? r-to))
      (assert-true "timeout finishes quickly (< 2s)" (< (process-result-elapsed-ns r-to) 2000000000)))

    ;; 6. CWE-400 max-output-bytes truncation
    (let ((r-trunc (process-run
                     (list "/bin/sh" "-c" "dd if=/dev/zero bs=1024 count=64 2>/dev/null | tr '\\0' 'X'")
                     (list (cons 'max-output-bytes 1024)))))
      (assert-eq "trunc exit 0" 0 (process-result-exit-code r-trunc))
      (assert-eq "trunc flag #t" #t (process-result-truncated? r-trunc))
      (assert-eq "trunc stdout capped 1024" 1024 (bytevector-length (process-result-stdout-bytes r-trunc))))

    ;; 7. Parallel execution (6 jobs, max-workers = 3, mixed fast + timeout)
    (let* ((jobs (list
                   (list (list "/bin/echo" "j0") '())
                   (list (list "/bin/echo" "j1") '())
                   (list (list "/bin/sh" "-c" "sleep 10") (list (cons 'timeout-ms 100)))
                   (list (list "/bin/echo" "j3") '())
                   (list (list "/bin/echo" "j4") '())
                   (list (list "/bin/echo" "j5") '())))
           (results (process-run-parallel jobs 3)))
      (assert-eq "parallel count 6" 6 (length results))
      (assert-eq "parallel j0" "j0\n" (process-result-stdout (list-ref results 0)))
      (assert-eq "parallel j1" "j1\n" (process-result-stdout (list-ref results 1)))
      (assert-eq "parallel j2 timed-out" #t (process-result-timed-out? (list-ref results 2)))
      (assert-eq "parallel j3" "j3\n" (process-result-stdout (list-ref results 3)))
      (assert-eq "parallel j4" "j4\n" (process-result-stdout (list-ref results 4)))
      (assert-eq "parallel j5" "j5\n" (process-result-stdout (list-ref results 5))))

    ;; 8. Safe filesystem helpers & security negative cases
    (let* ((nested (string-append tmp "/a/b/c"))
           (f1 (string-append tmp "/a/f1.txt"))
           (f2 (string-append nested "/f2.txt")))
      (create-directory-parents nested)
      (assert-true "nested dir exists" (file-directory? nested))
      (let ((p1 (open-output-file f1)))
        (display "12345" p1)
        (close-output-port p1))
      (let ((p2 (open-output-file f2)))
        (display "abcdef" p2)
        (close-output-port p2))
      (assert-true "f1 regular" (file-regular? f1))
      (assert-eq "f1 size 5" 5 (file-size f1))
      (assert-eq "f2 not symlink" #f (file-symlink? f2))
      (let ((walked (directory-walk tmp)))
        (assert-eq "walk count 5" 5 (length walked))
        (assert-eq "walk first" (string-append tmp "/a") (car walked)))
      (delete-directory-recursive tmp)
      (assert-eq "tmp deleted" #f (file-exists? tmp)))

    (assert-raises "reject empty argv" (lambda () (process-run '())))
    (assert-raises "reject '=' in env key"
                   (lambda () (process-run (list "/bin/true") (list (cons 'env (list (cons "BAD=KEY" "v")))))))
    (assert-raises "reject delete /" (lambda () (delete-directory-recursive "/")))
    (assert-raises "reject delete .." (lambda () (delete-directory-recursive "..")))
    (assert-raises "reject delete dotdot seg" (lambda () (delete-directory-recursive "/tmp/foo/../bar")))
    (assert-raises "reject temp prefix slash" (lambda () (make-temp-directory "bad/prefix")))
    (assert-raises "reject parallel workers 0" (lambda () (process-run-parallel '() 0)))
    (assert-raises "reject parallel workers 65" (lambda () (process-run-parallel '() 65))))

  (display "PASS\n"))

(run-process-capture-tests)
