;;; =======================================================================
;;; Proteus Issue #1115 Runtime Test: Port Stream I/O (All 4 Modes + AOT)
;;; Tests:
;;;   1. read-some-bytevector! partial/0-byte/EOF/closed-port behavior (bv/str)
;;;   2. Buffered file-input-port peek-u8 + read-some-bytevector! buffer drain
;;;   3. Binary file write & full roundtrip via file-output/input-port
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

;; 1. Bytevector port partial read-some-bytevector!
(let ((bp (open-input-bytevector (bytevector 10 20 30 40 50)))
      (dst (make-bytevector 3 0)))
  (assert-eq "bv-port 0-byte read" 0 (read-some-bytevector! dst bp 0 0))
  (assert-eq "bv-port partial chunk 1" 3 (read-some-bytevector! dst bp 0 3))
  (assert-eq "bv-port chunk 1 contents" (bytevector 10 20 30) dst)
  (assert-eq "bv-port partial chunk 2" 2 (read-some-bytevector! dst bp 0 3))
  (assert-eq "bv-port chunk 2 byte 0" 40 (bytevector-u8-ref dst 0))
  (assert-eq "bv-port chunk 2 byte 1" 50 (bytevector-u8-ref dst 1))
  (assert-true "bv-port EOF" (eof-object? (read-some-bytevector! dst bp 0 3)))
  (close-port bp)
  (assert-true "closed bv-port raises file-error"
               (guard (ex ((file-error? ex) #t) (else #f))
                 (read-some-bytevector! dst bp 0 1)
                 #f)))

;; 2. String port read-some-bytevector!
(let ((sp (open-input-string "AB"))
      (dst (make-bytevector 4 0)))
  (assert-eq "str-port read-some len" 2 (read-some-bytevector! dst sp 0 4))
  (assert-eq "str-port read-some b0" 65 (bytevector-u8-ref dst 0))
  (assert-eq "str-port read-some b1" 66 (bytevector-u8-ref dst 1))
  (assert-true "str-port EOF" (eof-object? (read-some-bytevector! dst sp 0 4))))

;; 3. File port: large buffered write + peek-u8 + read-some-bytevector! buffer drain
(define tmp-path "build/tmp_port_stream_io_1115.bin")
(let* ((total 10000)
       (payload (make-bytevector total 0)))
  (let fill ((i 0))
    (if (< i total)
        (begin
          (bytevector-u8-set! payload i (modulo (+ i 13) 251))
          (fill (+ i 1)))))
  (let ((out (open-binary-output-file tmp-path)))
    (write-bytevector payload out)
    (flush-output-port out)
    (close-output-port out)
    (assert-true "writing to closed output port raises file-error"
                 (guard (ex ((file-error? ex) #t) (else #f))
                   (write-u8 65 out)
                   #f)))
  (let ((in (open-binary-input-file tmp-path))
        (dst (make-bytevector 4096 0)))
    (assert-eq "peek-u8 primes buffer" 13 (peek-u8 in))
    (let loop ((received 0))
      (let ((n (read-some-bytevector! dst in 0 4096)))
        (cond
          ((eof-object? n)
           (assert-eq "file read total exact" total received))
          ((and (integer? n) (> n 0))
           (let chk ((i 0))
             (if (< i n)
                 (let ((exp (modulo (+ (+ received i) 13) 251))
                       (act (bytevector-u8-ref dst i)))
                   (if (not (= exp act))
                       (assert-eq "file payload byte mismatch" exp act))
                   (chk (+ i 1)))))
           (loop (+ received n)))
          (else
           (assert-true "unexpected read-some result" #f)))))
    (close-input-port in)
    (assert-true "read-some on closed input port raises file-error"
                 (guard (ex ((file-error? ex) #t) (else #f))
                   (read-some-bytevector! dst in 0 16)
                   #f)))
  (if (file-exists? tmp-path)
      (delete-file tmp-path)))

(display "PASS\n")
(flush-output-port)
