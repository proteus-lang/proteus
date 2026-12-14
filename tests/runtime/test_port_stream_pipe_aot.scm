;;; =======================================================================
;;; Proteus Issue #1115 AOT Test: Pipe Short-Write, O_NONBLOCK, Shared FD Cell
;;; Compiled with --target=elf (tests native syscalls & build/proteus_stdlib_gc.o)
;;; =======================================================================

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

(cond-expand
  ((or aarch64 arm64)
   (define *test-sys-pipe2* 59)
   (define *test-sys-fcntl* 25))
  (else
   (define *test-sys-pipe2* 293)
   (define *test-sys-fcntl* 72)))

(define (make-os-pipe)
  (let* ((bv (make-bytevector 16 0))
         (ptr (%ptr-add (%ptr-untag bv) 8))
         (ret (%to-fixnum (%raw-syscall (%to-raw *test-sys-pipe2*) ptr 0 0 0 0 0))))
    (assert-true "pipe2 syscall succeeded" (= ret 0))
    (let ((rfd (+ (bytevector-u8-ref bv 0)
                  (* 256 (+ (bytevector-u8-ref bv 1)
                            (* 256 (+ (bytevector-u8-ref bv 2)
                                      (* 256 (bytevector-u8-ref bv 3))))))))
          (wfd (+ (bytevector-u8-ref bv 4)
                  (* 256 (+ (bytevector-u8-ref bv 5)
                            (* 256 (+ (bytevector-u8-ref bv 6)
                                      (* 256 (bytevector-u8-ref bv 7)))))))))
      (cons rfd wfd))))

(define (set-fd-nonblock! fd)
  (let ((ret (%to-fixnum (%raw-syscall (%to-raw *test-sys-fcntl*) (%to-raw fd) (%to-raw 4) (%to-raw 2048) 0 0 0))))
    (assert-true "fcntl F_SETFL O_NONBLOCK succeeded" (>= ret 0))))

;; 1. Pipe short-write (>100KB > 64KB kernel pipe buffer) & partial read
(let* ((fds (make-os-pipe))
       (rfd (car fds))
       (wfd (cdr fds))
       (total 100000)
       (pid (sys-fork)))
  (assert-true "fork succeeded" (>= pid 0))
  (if (= pid 0)
      (begin
        (sys-close rfd)
        (let ((out (%open-fd-output-port wfd #t "pipe-writer"))
              (payload (make-bytevector total 0)))
          (let fill ((i 0))
            (if (< i total)
                (begin
                  (bytevector-u8-set! payload i (modulo (+ i 7) 251))
                  (fill (+ i 1)))))
          (write-bytevector payload out)
          (flush-output-port out)
          (close-port out)
          (exit 0)))
      (begin
        (sys-close wfd)
        (let ((in (%open-fd-input-port rfd #t "pipe-reader"))
              (buf (make-bytevector 4096 0)))
          (let loop ((received 0))
            (let ((n (read-some-bytevector! buf in 0 4096)))
              (cond
                ((eof-object? n)
                 (assert-eq "pipe received exact 100KB" total received))
                ((and (integer? n) (> n 0))
                 (let chk ((i 0))
                   (if (< i n)
                       (let ((exp (modulo (+ (+ received i) 7) 251))
                             (act (bytevector-u8-ref buf i)))
                         (if (not (= exp act))
                             (assert-eq "pipe payload byte mismatch" exp act))
                         (chk (+ i 1)))))
                 (loop (+ received n)))
                (else
                 (assert-true "unexpected read-some result on blocking pipe" #f)))))
          (close-port in)
          (assert-eq "child writer exit 0" 0 (sys-waitpid pid))))))

;; 2. Non-blocking pipe: EAGAIN -> 'would-block, partial read, clean EOF
(let* ((fds (make-os-pipe))
       (rfd (car fds))
       (wfd (cdr fds))
       (in (%open-fd-input-port rfd #t "nb-in"))
       (out (%open-fd-output-port wfd #t "nb-out"))
       (dst (make-bytevector 64 0)))
  (set-fd-nonblock! rfd)
  (assert-eq "empty non-blocking pipe returns 'would-block"
             'would-block
             (read-some-bytevector! dst in 0 64))
  (write-string "HTTP/1.1" out)
  (flush-output-port out)
  (let ((n (read-some-bytevector! dst in 0 64)))
    (assert-eq "non-blocking pipe reads exact 8 partial bytes" 8 n))
  (assert-eq "non-blocking pipe again empty -> 'would-block"
             'would-block
             (read-some-bytevector! dst in 0 64))
  (close-port out)
  (assert-true "non-blocking pipe writer closed -> clean EOF"
               (eof-object? (read-some-bytevector! dst in 0 64)))
  (close-port in))

;; 3. Shared close-refcount cell (CWE-416/CWE-675 non-double-close)
(let* ((fds (make-os-pipe))
       (rfd (car fds))
       (wfd (cdr fds))
       (close-cell (cons 2 '()))
       (p1 (%open-fd-output-port wfd close-cell "shared-1"))
       (p2 (%open-fd-input-port rfd #t "shared-r"))
       (p1-dup (%open-fd-output-port wfd close-cell "shared-2")))
  (close-port p1)
  (assert-eq "close-cell decremented to 1" 1 (car close-cell))
  (assert-eq "p1 closed predicate" #f (port-open? p1))
  (assert-eq "p1-dup still open" #t (port-open? p1-dup))
  (close-port p1)
  (assert-eq "re-close p1 keeps close-cell at 1" 1 (car close-cell))
  (write-u8 65 p1-dup)
  (flush-output-port p1-dup)
  (assert-eq "pipe read byte after first shared close" 65 (read-u8 p2))
  (close-port p1-dup)
  (assert-eq "close-cell reaches 0 on second close" 0 (car close-cell))
  (assert-true "EOF after shared close-cell hit 0" (eof-object? (read-u8 p2)))
  (close-port p2))

;; 4. CWE-391 / CWE-754: underlying FD error must raise file-error, never EOF
(let* ((fds (make-os-pipe))
       (rfd (car fds))
       (wfd (cdr fds))
       (bad-in (%open-fd-input-port rfd #f "ebadf-in"))
       (bad-out (%open-fd-output-port wfd #f "epipe-out"))
       (buf (make-bytevector 16 65)))
  (sys-close rfd)
  (sys-close wfd)
  (assert-true "read-char on EBADF fd raises file-error (not EOF)"
               (guard (ex ((file-error? ex) #t) (else #f))
                 (read-char bad-in)
                 #f))
  (assert-true "peek-char on EBADF fd raises file-error (not EOF)"
               (guard (ex ((file-error? ex) #t) (else #f))
                 (peek-char bad-in)
                 #f))
  (assert-true "read-some-bytevector! on EBADF fd raises file-error"
               (guard (ex ((file-error? ex) #t) (else #f))
                 (read-some-bytevector! buf bad-in 0 16)
                 #f))
  (assert-true "write-bytevector on EBADF fd raises file-error"
               (guard (ex ((file-error? ex) #t) (else #f))
                 (write-bytevector buf bad-out 0 16)
                 (flush-output-port bad-out)
                 #f))
  (close-port bad-in)
  (close-port bad-out))

(display "PASS\n")
(flush-output-port)
