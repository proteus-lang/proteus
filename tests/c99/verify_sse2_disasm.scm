;;; =======================================================================
;;; SSE2 Machine Code & RIP-disp32 Disassembly Verifier
;;; (tests/c99/verify_sse2_disasm.scm)
;;; Replaces inline Python verification in tests/c99/test_sse2_xmm_abi.sh.
;;; Intended to be loaded with:
;;;   ./bin/proteus -l benchmarks/bench_common.scm tests/c99/verify_sse2_disasm.scm ...
;;; =======================================================================

(define (%sse2-hex-digit ch)
  (cond
    ((and (char>=? ch #\0) (char<=? ch #\9))
     (- (char->integer ch) (char->integer #\0)))
    ((and (char>=? ch #\a) (char<=? ch #\f))
     (+ 10 (- (char->integer ch) (char->integer #\a))))
    ((and (char>=? ch #\A) (char<=? ch #\F))
     (+ 10 (- (char->integer ch) (char->integer #\A))))
    (else #f)))

(define (sse2-hex->bytevector hex-str)
  (let* ((cleaned
          (let ((out (open-output-string))
                (n (string-length hex-str)))
            (let loop ((i 0))
              (if (< i n)
                  (let ((ch (string-ref hex-str i)))
                    (if (not (or (char=? ch #\space)
                                 (char=? ch #\tab)
                                 (char=? ch #\newline)
                                 (char=? ch #\return)))
                        (write-char ch out))
                    (loop (+ i 1)))))
            (get-output-string out)))
         (len (string-length cleaned)))
    (if (not (= (modulo len 2) 0))
        (error "Odd-length hex string in sse2-hex->bytevector" len))
    (let* ((nbytes (quotient len 2))
           (bv (make-bytevector nbytes 0)))
      (let loop ((i 0))
        (if (< i nbytes)
            (let* ((hi (%sse2-hex-digit (string-ref cleaned (* i 2))))
                   (lo (%sse2-hex-digit (string-ref cleaned (+ (* i 2) 1)))))
              (if (or (not hi) (not lo))
                  (error "Invalid hex digit in sse2-hex->bytevector" i))
              (bytevector-u8-set! bv i (+ (* hi 16) lo))
              (loop (+ i 1)))))
      bv)))

(define (%sse2-dirname path)
  (let ((n (string-length path)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) ".")
        ((char=? (string-ref path i) #\/)
         (if (= i 0) "/" (substring path 0 i)))
        (else (loop (- i 1)))))))

(define (%sse2-parse-objdump-insns stdout-text)
  (let loop ((lines (bench-str-split-lines stdout-text)) (rev '()))
    (if (null? lines)
        (reverse rev)
        (let ((ln (car lines)))
          (if (bench-str-contains? ln ":\t")
              (let* ((parts (bench-str-split-char ln #\tab))
                     (bstr (if (pair? (cdr parts))
                               (bench-str-trim (list-ref parts 1))
                               ""))
                     (mnem (if (>= (length parts) 3)
                               (bench-str-trim (list-ref parts 2))
                               "")))
                (cond
                  ((> (string-length mnem) 0)
                   (loop (cdr lines) (cons (cons bstr mnem) rev)))
                  ((and (> (string-length bstr) 0) (pair? rev))
                   (let* ((prev (car rev))
                          (updated (cons (string-append (car prev) " " bstr)
                                         (cdr prev))))
                     (loop (cdr lines) (cons updated (cdr rev)))))
                  (else (loop (cdr lines) rev))))
              (loop (cdr lines) rev))))))

(define (sse2-disassemble-bytes raw-bytes dir tag)
  (let ((obj-path (string-append dir "/" tag ".bin")))
    (bench-write-file-bv obj-path raw-bytes)
    (let ((r (bench-run-checked
               (list "objdump" "-D" "-b" "binary" "-m" "i386:x86-64" "-M" "intel" obj-path)
               (list (cons 'timeout-ms 15000))
               "objdump")))
      (%sse2-parse-objdump-insns (process-result-stdout r)))))

(define (sse2-extract-start-code-lines asm-text)
  (let loop ((lines (bench-str-split-lines asm-text)) (seen-start? #f) (rev '()))
    (if (null? lines)
        (if (not seen-start?)
            (error "Missing _start: label in oracle assembly")
            (reverse rev))
        (let ((t (bench-str-trim (car lines))))
          (if (not seen-start?)
              (loop (cdr lines) (string=? t "_start:") rev)
              (if (> (string-length t) 0)
                  (loop (cdr lines) #t (cons t rev))
                  (loop (cdr lines) #t rev)))))))

(define (%sse2-take-prefix xs count)
  (if (<= count 0)
      '()
      (cons (car xs) (%sse2-take-prefix (cdr xs) (- count 1)))))

(define (%sse2-u32-le bv offset)
  (let ((b0 (bytevector-u8-ref bv offset))
        (b1 (bytevector-u8-ref bv (+ offset 1)))
        (b2 (bytevector-u8-ref bv (+ offset 2)))
        (b3 (bytevector-u8-ref bv (+ offset 3))))
    (+ b0 (* 256 (+ b1 (* 256 (+ b2 (* 256 b3))))))))

(define (%sse2-u32-mask x)
  (let ((m (modulo x 4294967296)))
    (if (< m 0) (+ m 4294967296) m)))

(define (%sse2-hex32 x)
  (string-append "0x" (number->string x 16)))

(define (verify-sse2-disasm gnu-bin-path proteus-hex asm-src-path)
  (bench-validate-repo-output-path gnu-bin-path)
  (bench-validate-repo-output-path asm-src-path)
  (let* ((gnu-bytes (bench-read-file-bv gnu-bin-path))
         (u-bytes (sse2-hex->bytevector proteus-hex))
         (dir (%sse2-dirname gnu-bin-path))
         (g-ins (sse2-disassemble-bytes gnu-bytes dir "gnu_chk"))
         (u-ins (sse2-disassemble-bytes u-bytes dir "proteus_chk")))
    (if (not (= (bytevector-length gnu-bytes) (bytevector-length u-bytes)))
        (begin
          (display (string-append "Length mismatch: gnu="
                                  (number->string (bytevector-length gnu-bytes))
                                  " vs 144a="
                                  (number->string (bytevector-length u-bytes))
                                  "\n"))
          (let ((limit (max (length g-ins) (length u-ins))))
            (let diff-loop ((i 0))
              (if (< i limit)
                  (let ((gi (if (< i (length g-ins)) (list-ref g-ins i) (cons "-" "-")))
                        (ui (if (< i (length u-ins)) (list-ref u-ins i) (cons "-" "-"))))
                    (if (not (equal? gi ui))
                        (display (string-append "  diff @" (number->string i)
                                                ": gnu=(" (car gi) " | " (cdr gi)
                                                ") | 144a=(" (car ui) " | " (cdr ui) ")\n")))
                    (diff-loop (+ i 1))))))
          (exit 1)))
    (if (not (= (length g-ins) (length u-ins)))
        (begin
          (display (string-append "Insn count mismatch: gnu="
                                  (number->string (length g-ins))
                                  " vs 144a="
                                  (number->string (length u-ins))
                                  "\n"))
          (exit 1)))
    (let* ((ro-base (bytevector-length u-bytes))
           (code-lines (sse2-extract-start-code-lines (bench-read-file-string asm-src-path))))
      (if (not (= (length code-lines) (length u-ins)))
          (begin
            (display (string-append "Line vs insn mismatch: "
                                    (number->string (length code-lines))
                                    " vs "
                                    (number->string (length u-ins))
                                    "\n"))
            (exit 1)))
      (let loop ((idx 0) (cls code-lines) (gs g-ins) (us u-ins) (off 0))
        (if (null? cls)
            (display (string-append "Verified "
                                    (number->string (length code-lines)) "/"
                                    (number->string (length code-lines))
                                    " SSE2 instructions ("
                                    (number->string (bytevector-length u-bytes))
                                    " bytes): 100% opcode/REX/ModRM/SIB/RIP-disp32 match vs GNU as!\n"))
            (let* ((cl (car cls))
                   (gb (car (car gs)))
                   (ub (car (car us)))
                   (gb-list (bench-str-split-ws gb))
                   (ub-list (bench-str-split-ws ub))
                   (n (length gb-list)))
              (if (bench-str-contains? cl "[rip")
                  (let ((gb-pfx (if (< n 4) '() (%sse2-take-prefix gb-list (- n 4))))
                        (ub-pfx (if (< (length ub-list) 4) '() (%sse2-take-prefix ub-list (- (length ub-list) 4)))))
                    (if (or (not (equal? gb-pfx ub-pfx))
                            (not (= n (length ub-list))))
                        (begin
                          (display (string-append "RIP opcode mismatch line "
                                                  (number->string idx) " (" cl ")\n"))
                          (exit 1)))
                    (let* ((next-ip (+ off n))
                           (expected-disp (%sse2-u32-mask (- ro-base next-ip)))
                           (actual-disp (%sse2-u32-le u-bytes (- next-ip 4))))
                      (if (not (= actual-disp expected-disp))
                          (begin
                            (display (string-append "RIP disp32 mismatch line "
                                                    (number->string idx) " (" cl "): expected="
                                                    (%sse2-hex32 expected-disp) ", actual="
                                                    (%sse2-hex32 actual-disp) "\n"))
                            (exit 1)))))
                  (if (not (equal? gb-list ub-list))
                      (begin
                        (display (string-append "Byte mismatch line "
                                                (number->string idx) " (" cl ")\n"))
                        (exit 1))))
              (loop (+ idx 1) (cdr cls) (cdr gs) (cdr us) (+ off n))))))))

(unless (equal? (get-environment-variable "PROTEUS_LIBRARY_ONLY") "1")
  (let ((args (command-line)))
    (if (not (= (length args) 4))
        (begin
          (display "Usage: verify_sse2_disasm.scm <gnu-text-bin> <proteus-hex> <oracle-asm-src>\n")
          (exit 2)))
    (verify-sse2-disasm (list-ref args 1) (list-ref args 2) (list-ref args 3))))
