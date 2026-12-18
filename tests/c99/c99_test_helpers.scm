;;; C99 test suite helper utilities (Scheme replacement for inline Python helpers)
;;;
;;; Subcommands:
;;;   flip-last-byte <src> <dst>
;;;   quote-scheme-arg <arg>
;;;   check-cc-speedup <fg0> <fg1> <fn0> <fn1> <lg0> <lg1> <ln0> <ln1>
;;;
;;; Compatible with both ./bin/proteus and gosh (R7RS).

(import (scheme base)
        (scheme file)
        (scheme write)
        (scheme inexact)
        (scheme process-context))

(define (c99-str-starts-with? s prefix)
  (let ((slen (string-length s))
        (plen (string-length prefix)))
    (and (>= slen plen)
         (string=? (substring s 0 plen) prefix))))

(define (c99-validate-arg-path p)
  (if (or (= (string-length p) 0)
          (let loop ((i 0))
            (if (>= i (string-length p))
                #f
                (let ((ch (char->integer (string-ref p i))))
                  (if (< ch 32) #t (loop (+ i 1)))))))
      (error "Invalid file path in c99_test_helpers" p)
      p))

(define (c99-read-all-bytes path)
  (c99-validate-arg-path path)
  (call-with-port (open-binary-input-file path)
    (lambda (port)
      (let loop ((chunks '()) (total 0))
        (let ((bv (read-bytevector 65536 port)))
          (if (or (eof-object? bv) (= (bytevector-length bv) 0))
              (let ((out (make-bytevector total))
                    (pos 0))
                (for-each
                  (lambda (c)
                    (bytevector-copy! out pos c 0 (bytevector-length c))
                    (set! pos (+ pos (bytevector-length c))))
                  (reverse chunks))
                out)
              (loop (cons bv chunks) (+ total (bytevector-length bv)))))))))

(define (c99-write-all-bytes path bv)
  (c99-validate-arg-path path)
  (call-with-port (open-binary-output-file path)
    (lambda (port)
      (write-bytevector bv port))))

(define (c99-flip-last-byte src dst)
  (let* ((bv (c99-read-all-bytes src))
         (n (bytevector-length bv)))
    (when (= n 0)
      (error "c99-flip-last-byte: empty file" src))
    (let* ((last-idx (- n 1))
           (orig (bytevector-u8-ref bv last-idx)))
      ;; 8-bit XOR with 0xFF equals (255 - orig)
      (bytevector-u8-set! bv last-idx (- 255 orig))
      (c99-write-all-bytes dst bv))))

(define (c99-quote-scheme-arg s)
  (let ((out (open-output-string))
        (n (string-length s)))
    (write-char #\" out)
    (let loop ((i 0))
      (when (< i n)
        (let ((ch (string-ref s i)))
          (cond
            ((char=? ch #\") (write-string "\\\"" out))
            ((char=? ch #\\) (write-string "\\\\" out))
            ((char=? ch #\newline) (write-string "\\n" out))
            ((char=? ch #\return) (write-string "\\r" out))
            ((char=? ch #\tab) (write-string "\\t" out))
            (else (write-char ch out))))
        (loop (+ i 1))))
    (write-char #\" out)
    (get-output-string out)))

(define (c99-format-fixed val digits)
  (let* ((neg? (< val 0))
         (v (if neg? (- 0 val) val))
         (scale (let loop ((d 0) (acc 1))
                  (if (>= d digits) acc (loop (+ d 1) (* acc 10)))))
         (scaled (exact (round (* v scale))))
         (whole (quotient scaled scale))
         (frac (remainder scaled scale))
         (frac-raw (number->string frac))
         (pad-len (- digits (string-length frac-raw)))
         (zeros (make-string (max 0 pad-len) #\0)))
    (string-append (if neg? "-" "")
                   (number->string whole)
                   "."
                   zeros
                   frac-raw)))

(define (c99-parse-int s)
  (let ((n (string->number s)))
    (if (and n (integer? n))
        (exact n)
        (error "Expected integer argument" s))))

(define (c99-check-cc-speedup fg0-s fg1-s fn0-s fn1-s lg0-s lg1-s ln0-s ln1-s)
  (let* ((fg0 (c99-parse-int fg0-s))
         (fg1 (c99-parse-int fg1-s))
         (fn0 (c99-parse-int fn0-s))
         (fn1 (c99-parse-int fn1-s))
         (lg0 (c99-parse-int lg0-s))
         (lg1 (c99-parse-int lg1-s))
         (ln0 (c99-parse-int ln0-s))
         (ln1 (c99-parse-int ln1-s))
         (fuzz-gosh (/ (inexact (- fg1 fg0)) 1000000000.0))
         (fuzz-native (/ (inexact (- fn1 fn0)) 1000000000.0))
         (lua-gosh (/ (inexact (- lg1 lg0)) 1000000000.0))
         (lua-native (/ (inexact (- ln1 ln0)) 1000000000.0)))
    (when (or (<= fuzz-native 0.0) (<= lua-native 0.0))
      (error "Native duration must be positive" (list fuzz-native lua-native)))
    (let ((fuzz-ratio (/ fuzz-gosh fuzz-native))
          (lua-ratio (/ lua-gosh lua-native)))
      (display (string-append "  [BENCH] FUZZ_COUNT=500 (-O2 -c): gosh="
                              (c99-format-fixed fuzz-gosh 3) "s vs proteus-cc="
                              (c99-format-fixed fuzz-native 3) "s => "
                              (c99-format-fixed fuzz-ratio 2) "x speedup\n"))
      (display (string-append "  [BENCH] Lua 5.4.7 (33 TUs + link): gosh="
                              (c99-format-fixed lua-gosh 3) "s vs proteus-cc="
                              (c99-format-fixed lua-native 3) "s => "
                              (c99-format-fixed lua-ratio 2) "x speedup\n"))
      (when (< fuzz-ratio 5.0)
        (error "FUZZ_COUNT=500 speedup below 5.0x" fuzz-ratio))
      (when (< lua-ratio 5.0)
        (error "Lua 33 TU speedup below 5.0x" lua-ratio))
      (display "  [PASS] Both benchmarks exceed >= 5.0x speedup target!\n")
      (list fuzz-ratio lua-ratio))))

(define (c99-helpers-main args)
  (when (< (length args) 2)
    (error "Usage: c99_test_helpers.scm <flip-last-byte|quote-scheme-arg|check-cc-speedup> ..." args))
  (let ((cmd (cadr args))
        (rest (cddr args)))
    (cond
      ((string=? cmd "flip-last-byte")
       (when (not (= (length rest) 2))
         (error "Usage: flip-last-byte <src> <dst>"))
       (c99-flip-last-byte (list-ref rest 0) (list-ref rest 1)))
      ((string=? cmd "quote-scheme-arg")
       (when (not (= (length rest) 1))
         (error "Usage: quote-scheme-arg <arg>"))
       (display (c99-quote-scheme-arg (list-ref rest 0)))
       (newline))
      ((string=? cmd "check-cc-speedup")
       (when (not (= (length rest) 8))
         (error "Usage: check-cc-speedup <8 integer timestamps>"))
       (apply c99-check-cc-speedup rest))
      (else
        (error "Unknown c99_test_helpers subcommand" cmd)))))

(unless (equal? (get-environment-variable "PROTEUS_LIBRARY_ONLY") "1")
  (c99-helpers-main (command-line)))
