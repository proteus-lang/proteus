;;; =======================================================================
;;; Proteus Compiler Pass 144: Direct ELF64 Static Executable Generator
;;; Conforms to DSN-33 Architecture Specification & Issue #616
;;;
;;; Combines Pass 140 (x86-64 instruction selection & emission),
;;; Pass 144a (native 2-pass x86-64 machine code assembler),
;;; and Layer 2 (ELF64 static binary builder) to emit standalone ET_EXEC
;;; binaries directly from memory, eliminating GNU binutils (as, ld).
;;; =======================================================================

(define (with-emit-line-sink sink thunk)
  (let ((prev (get-emit-line-sink)))
    (set-emit-line-sink! sink)
    (let ((res (thunk)))
      (set-emit-line-sink! prev)
      res)))

(define (write-elf64-bytevector bv)
  (cond-expand
    (proteus
     (write-bytevector bv)
     (flush-output-port))
    (else
     (let ((p (current-output-port)))
       (if (binary-port? p)
           (begin
             (write-bytevector bv p)
             (flush-output-port p))
           (let loop ((i 0) (len (bytevector-length bv)))
             (if (< i len)
                 (begin
                   (write-char (integer->char (bytevector-u8-ref bv i)))
                   (loop (+ i 1) len))
                 (flush-output-port))))))))

;;; -----------------------------------------------------------------------
;;; Public Utility: Assemble assembly lines directly into ELF bytevector
;;; -----------------------------------------------------------------------
(define (assemble-and-build-elf lines)
  (let* ((assembled (assemble-x86-lines lines))
         (text-bv (car assembled))
         (rodata-bv (cadr assembled))
         (data-bv (caddr assembled))
         (bss-size (cadddr assembled))
         (entry-off (car (cddddr assembled)))
         (file-table (if (> (length assembled) 5) (list-ref assembled 5) '()))
         (line-table (if (> (length assembled) 6) (list-ref assembled 6) '()))
         (sym-table (if (> (length assembled) 7) (list-ref assembled 7) '()))
         (debug-payload (if (or (pair? file-table) (pair? line-table) (pair? sym-table))
                            (list file-table line-table sym-table)
                            #f)))
    (build-elf64-executable-ex text-bv rodata-bv data-bv bss-size entry-off debug-payload)))

(define (assemble-and-build-elf-with-rodata lines frozen-payload)
  (let* ((assembled (assemble-x86-lines lines))
         (text-bv (car assembled))
         (orig-rodata-bv (cadr assembled))
         (data-bv (caddr assembled))
         (bss-size (cadddr assembled))
         (entry-off (car (cddddr assembled)))
         (file-table (if (> (length assembled) 5) (list-ref assembled 5) '()))
         (line-table (if (> (length assembled) 6) (list-ref assembled 6) '()))
         (sym-table (if (> (length assembled) 7) (list-ref assembled 7) '()))
         (frozen-bv (if (bytevector? frozen-payload)
                        frozen-payload
                        (freeze-serialized->bytevector frozen-payload)))
         (append-res (elf64-append-rodata-payload-with-offset orig-rodata-bv frozen-bv))
         (rodata-bv (car append-res))
         (frozen-off (cdr append-res))
         (frozen-sym (list "__proteus_frozen_graph_root" 'rodata frozen-off (bytevector-length frozen-bv)))
         (updated-sym-table (cons frozen-sym (if (list? sym-table) sym-table '())))
         (debug-payload (list file-table line-table updated-sym-table)))
    (build-elf64-executable-ex text-bv rodata-bv data-bv bss-size entry-off debug-payload)))

;;; -----------------------------------------------------------------------
;;; Pass 144 Entrypoint: Direct-to-ELF Native Code Generator
;;; -----------------------------------------------------------------------
(define (emit-x86-64-elf prog gc-mode)
  (let ((lines-box (vector '()))
        (frozen-payload (elf-frozen-rodata-payload)))
    (clear-elf-frozen-rodata-payload!)
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0))))
      (lambda ()
        (emit-x86-64 prog gc-mode)))
    (let* ((asm-lines (reverse (vector-ref lines-box 0)))
           (elf-bv (if frozen-payload
                       (assemble-and-build-elf-with-rodata asm-lines frozen-payload)
                       (assemble-and-build-elf asm-lines))))
      (write-elf64-bytevector elf-bv)
      elf-bv)))

;;; -----------------------------------------------------------------------
;;; Issue #783: Builtin Assembler & ELF64 Relocatable Object (.o, ET_REL)
;;; -----------------------------------------------------------------------
(define (assemble-and-build-elf-obj lines)
  (let ((assembled (native-obj-filter-elf-visibility (assemble-x86-relocatable-ir lines))))
    (build-elf64-relocatable assembled)))

(define (emit-x86-64-elf-obj prog gc-mode)
  (let ((elf-bv (build-x86-64-elf-obj prog gc-mode)))
    (write-elf64-bytevector elf-bv)
    elf-bv))

(define (build-x86-64-elf-obj prog gc-mode)
  (let ((lines-box (vector '()))
        (prev-sm (car *emit-structured-mode*)))
    (set-car! *emit-structured-mode* #t)
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0))))
      (lambda ()
        (emit-x86-64 prog gc-mode)))
    (set-car! *emit-structured-mode* prev-sm)
    (let* ((asm-lines (reverse (vector-ref lines-box 0))))
      (assemble-and-build-elf-obj asm-lines))))

(define (build-x86-64-elf-obj-profiled prog gc-mode)
  (let ((lines-box (vector '()))
        (count-box (vector 0 0))
        (emit-prof-box (vector #f))
        (prev-sm (car *emit-structured-mode*))
        (nonneg (lambda (d) (if (< d 0) 0 d))))
    (set-car! *emit-structured-mode* #t)
    (with-emit-line-sink
      (lambda (line)
        (vector-set! lines-box 0 (cons line (vector-ref lines-box 0)))
        (vector-set! count-box 0 (+ (vector-ref count-box 0) 1))
        (vector-set! count-box 1
                     (+ (vector-ref count-box 1)
                        (if (string? line) (+ (string-length line) 1) 16))))
      (lambda ()
        (vector-set! emit-prof-box 0 (emit-x86-64-profiled prog gc-mode))))
    (set-car! *emit-structured-mode* prev-sm)
    (let* ((ep (vector-ref emit-prof-box 0))
           (isel-us (cadr ep))
           (peephole-us (caddr ep))
           (emit-core-us (cadddr ep))
           (t-rev0 (current-time-monotonic-us))
           (asm-lines (reverse (vector-ref lines-box 0)))
           (t-rev1 (current-time-monotonic-us))
           (asm-emit-us (+ emit-core-us (nonneg (- t-rev1 t-rev0))))
           (asm-res (assemble-x86-relocatable-ir-profiled asm-lines))
           (assembled (car asm-res))
           (asm-pass1-us (cadr asm-res))
           (asm-pass2-us (caddr asm-res))
           (t-elf0 (current-time-monotonic-us))
           (elf-bv (build-elf64-relocatable assembled))
           (t-elf1 (current-time-monotonic-us))
           (elf-build-us (nonneg (- t-elf1 t-elf0))))
      (list elf-bv
            isel-us
            peephole-us
            asm-emit-us
            asm-pass1-us
            asm-pass2-us
            elf-build-us
            (vector-ref count-box 0)
            (vector-ref count-box 1)
            asm-lines))))

(define (%asm-split-bv-lines bv total)
  (if (<= total 0)
      '()
      (let ((ws-byte? (lambda (b) (or (= b 32) (= b 9) (= b 13))))
            (mk-line
             (lambda (raw-start raw-end has-cr?)
               (let ((s0 (let lp ((p raw-start))
                           (if (and (< p raw-end)
                                    (let ((b (bytevector-u8-ref bv p)))
                                      (or (= b 32) (= b 9) (= b 13))))
                               (lp (+ p 1))
                               p))))
                 (if (>= s0 raw-end)
                     #f
                     (let ((e0 (let lp ((p (- raw-end 1)))
                                 (if (and (> p s0)
                                          (let ((b (bytevector-u8-ref bv p)))
                                            (or (= b 32) (= b 9) (= b 13))))
                                     (lp (- p 1))
                                     (+ p 1)))))
                       (if (not has-cr?)
                           (let* ((slen (- e0 s0))
                                  (s (make-string slen)))
                             (let cl ((k 0))
                               (if (< k slen)
                                   (begin
                                     (string-set! s k (integer->char (bytevector-u8-ref bv (+ s0 k))))
                                     (cl (+ k 1)))
                                   s)))
                           (let ((out-len (let cnt ((p s0) (acc 0))
                                            (if (>= p e0)
                                                acc
                                                (cnt (+ p 1)
                                                     (if (= (bytevector-u8-ref bv p) 13) acc (+ acc 1)))))))
                             (if (= out-len 0)
                                 #f
                                 (let ((s (make-string out-len)))
                                   (let cl ((p s0) (q 0))
                                     (if (>= p e0)
                                         s
                                         (let ((b (bytevector-u8-ref bv p)))
                                           (if (= b 13)
                                               (cl (+ p 1) q)
                                               (begin
                                                 (string-set! s q (integer->char b))
                                                 (cl (+ p 1) (+ q 1)))))))))))))))))
        ;; Scan backward from end so lines are consed in forward order (zero reverse!)
        (let loop ((i (- total 1)) (end total) (has-cr? #f) (lines '()))
          (if (< i 0)
              (let ((first (if (> end 0) (mk-line 0 end has-cr?) #f)))
                (if first (cons first lines) lines))
              (let ((b (bytevector-u8-ref bv i)))
                (cond
                  ((= b 10)
                   (let ((ln (if (> end (+ i 1)) (mk-line (+ i 1) end has-cr?) #f)))
                     (loop (- i 1) i #f (if ln (cons ln lines) lines))))
                  ((= b 13)
                   (loop (- i 1) end #t lines))
                  (else
                   (loop (- i 1) end has-cr? lines)))))))))

(define (read-asm-lines-from-stdin)
  (cond-expand
    (proteus
     (let* ((max-bytes 536870912)
            (end-off (sys-lseek 0 0 2)))
       (cond
         ((> end-off max-bytes)
          (elf64-linker-error! "CWE-400" "Assembly input exceeds 512 MiB limit" "stdin"))
         ((>= end-off 0)
          (sys-lseek 0 0 0)
          (if (= end-off 0)
              '()
              (let ((bv (make-bytevector end-off 0)))
                (let rloop ((off 0))
                  (if (< off end-off)
                      (let ((n (sys-read-bv 0 (if (= off 0) bv (cons bv off)) (- end-off off))))
                        (cond
                          ((= n -4) (rloop off))
                          ((<= n 0) (%asm-split-bv-lines bv off))
                          (else (rloop (+ off n)))))
                      (%asm-split-bv-lines bv off))))))
         (else
          (let ((chunk-sz 262144))
            (let rloop ((chunks '()) (total 0))
              (let* ((chunk (make-bytevector chunk-sz 0))
                     (n (let try ()
                          (let ((r (sys-read-bv 0 chunk chunk-sz)))
                            (if (= r -4) (try) r)))))
                (cond
                  ((<= n 0)
                   (if (= total 0)
                       '()
                       (let ((out (make-bytevector total 0)))
                         (let cloop ((cs (reverse chunks)) (off 0))
                           (if (null? cs)
                               (%asm-split-bv-lines out total)
                               (let* ((entry (car cs))
                                      (cbv (car entry))
                                      (clen (cdr entry)))
                                 (elf64-copy-bytes! out off cbv 0 clen)
                                 (cloop (cdr cs) (+ off clen))))))))
                  ((> (+ total n) max-bytes)
                   (elf64-linker-error! "CWE-400" "Assembly input exceeds 512 MiB limit" "stdin"))
                  (else
                   (rloop (cons (cons chunk n) chunks) (+ total n)))))))))))
    (else
     (let loop ((cur '()) (lines '()))
       (let ((c (read-char)))
         (cond
           ((eof-object? c)
            (if (null? cur)
                (reverse lines)
                (reverse (cons (list->string (reverse cur)) lines))))
           ((char=? c #\newline)
            (loop '() (cons (list->string (reverse cur)) lines)))
           ((char=? c (integer->char 13))
            (loop cur lines))
           (else
            (loop (cons c cur) lines))))))))

(define (assemble-stream-to-elf-obj)
  (let* ((lines (read-asm-lines-from-stdin))
         (elf-bv (assemble-and-build-elf-obj lines)))
    (write-elf64-bytevector elf-bv)
    elf-bv))

;;; -----------------------------------------------------------------------
;;; Public Utility: Link multiple ELF64 ET_REL objects into static executable (Issue #784)
;;; -----------------------------------------------------------------------
(define (link-elf64-objects-to-file obj-paths out-path entry-sym)
  (let ((bin-bv (link-elf64-relocatable-objects obj-paths entry-sym)))
    (if (and (string? out-path) (> (string-length out-path) 0) (not (string=? out-path "-")))
        (begin
          (elf64-write-binary-file! out-path bin-bv)
          (if (procedure? sys-chmod)
              (sys-chmod out-path 493)))
        (write-elf64-bytevector bin-bv))
    bin-bv))

(define (link-elf64-bytevectors-to-file obj-inputs out-path entry-sym)
  (let ((bin-bv (link-elf64-relocatable-bytevectors obj-inputs entry-sym)))
    (if (and (string? out-path) (> (string-length out-path) 0) (not (string=? out-path "-")))
        (begin
          (elf64-write-binary-file! out-path bin-bv)
          (if (procedure? sys-chmod)
              (sys-chmod out-path 493)))
        (write-elf64-bytevector bin-bv))
    bin-bv))


