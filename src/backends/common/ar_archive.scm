;;; =======================================================================
;;; Proteus Builtin Self-Hosted UNIX `ar` Archiver (--ar)
;;; Issue #1414 — Zero GNU binutils (ar) dependency
;;;
;;; Reuses elf64-ar-* parser helpers from elf64_builder.scm.
;;; Conforms strictly to the Proteus self-hosting Scheme subset:
;;;   - Binary +, -, * only (2 arguments)
;;;   - No first-class car / cdr; no dotted variadics
;;;   - Deterministic output (mtime=0, uid=0, gid=0, mode=100644)
;;;   - GNU `/` big-endian symbol index & GNU `//` long filename table
;;;   - CWE-22 / CWE-125 / CWE-190 / CWE-400 / CWE-755 hardened (Fail-Closed)
;;; =======================================================================

(define *ar-max-members* 4096)          ;; CWE-400
(define *ar-max-member-size* 134217728) ;; 128 MiB (CWE-400)
(define *ar-max-total-size* 268435456)  ;; 256 MiB (CWE-400)
(define *ar-error-handler* (cons #f '()))

(define (ar-error! code msg detail)
  (let ((h (car *ar-error-handler*)))
    (if (procedure? h)
        (h code msg detail)
        (begin
          (display-stderr
           (string-append "proteus --ar: error [" code "]: " msg
                          (if (and (string? detail) (> (string-length detail) 0))
                              (string-append " (" detail ")")
                              "")
                          "\n"))
          (exit 1)))))

(define (ar-set-u32-be! bv off val)
  (let ((u (modulo val 4294967296)))
    (bytevector-u8-set! bv off (modulo (quotient u 16777216) 256))
    (bytevector-u8-set! bv (+ off 1) (modulo (quotient u 65536) 256))
    (bytevector-u8-set! bv (+ off 2) (modulo (quotient u 256) 256))
    (bytevector-u8-set! bv (+ off 3) (modulo u 256))))

(define (ar-safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (let ((len (string-length path)))
         (let loop ((i 0))
           (if (>= i len)
               #t
               (if (= (char->integer (string-ref path i)) 0)
                   #f
                   (loop (+ i 1))))))))

;; Strict CWE-22 check for archive member names extracted to the filesystem.
;; Rejects empty names, ".", "..", any "..", '/', '\', or NUL bytes.
(define (ar-safe-extract-name? name)
  (and (string? name)
       (let ((len (string-length name)))
         (and (> len 0)
              (not (string=? name "."))
              (not (string=? name ".."))
              (let loop ((i 0))
                (if (>= i len)
                    #t
                    (let* ((ch (string-ref name i))
                           (code (char->integer ch)))
                      (cond
                        ((= code 0) #f)
                        ((char=? ch #\/) #f)
                        ((char=? ch #\\) #f)
                        ((and (char=? ch #\.)
                              (< (+ i 1) len)
                              (char=? (string-ref name (+ i 1)) #\.))
                         #f)
                        (else (loop (+ i 1)))))))))))

(define (ar-basename path)
  (let ((len (string-length path)))
    (let loop ((i (- len 1)))
      (cond
        ((< i 0) path)
        ((char=? (string-ref path i) #\/)
         (substring path (+ i 1) len))
        (else (loop (- i 1)))))))

(define (ar-string-has-char? s target)
  (let ((len (string-length s)))
    (let loop ((i 0))
      (if (>= i len)
          #f
          (if (char=? (string-ref s i) target)
              #t
              (loop (+ i 1)))))))

(define (ar-range-ok? off sz limit)
  (and (>= off 0)
       (>= sz 0)
       (<= off limit)
       (<= sz (- limit off))))

(define (ar-write-magic! bv)
  (bytevector-u8-set! bv 0 33)  ;; !
  (bytevector-u8-set! bv 1 60)  ;; <
  (bytevector-u8-set! bv 2 97)  ;; a
  (bytevector-u8-set! bv 3 114) ;; r
  (bytevector-u8-set! bv 4 99)  ;; c
  (bytevector-u8-set! bv 5 104) ;; h
  (bytevector-u8-set! bv 6 62)  ;; >
  (bytevector-u8-set! bv 7 10)) ;; \n

(define (ar-write-ascii-padded! bv off width str)
  (let ((slen (string-length str)))
    (let loop ((i 0))
      (if (< i width)
          (begin
            (bytevector-u8-set! bv (+ off i)
                                (if (< i slen) (char->integer (string-ref str i)) 32))
            (loop (+ i 1)))))))

(define (ar-write-header! bv off name-field mode-str size)
  (ar-write-ascii-padded! bv off 16 name-field)
  (ar-write-ascii-padded! bv (+ off 16) 12 "0")
  (ar-write-ascii-padded! bv (+ off 28) 6 "0")
  (ar-write-ascii-padded! bv (+ off 34) 6 "0")
  (ar-write-ascii-padded! bv (+ off 40) 8 mode-str)
  (ar-write-ascii-padded! bv (+ off 48) 10 (number->string size))
  (bytevector-u8-set! bv (+ off 58) 96)  ;; `
  (bytevector-u8-set! bv (+ off 59) 10)) ;; \n

;; Parse decimal strictly with CWE-190 / CWE-755 guards.
(define (ar-parse-decimal-strict str path label)
  (let ((len (string-length str)))
    (if (= len 0)
        (ar-error! "AR-FMT-002" (string-append "Empty ar " label " field") path))
    (let loop ((i 0) (acc 0))
      (if (< i len)
          (let ((c (char->integer (string-ref str i))))
            (if (or (< c 48) (> c 57))
                (ar-error! "AR-FMT-002" (string-append "Invalid ar " label " field: " str) path)
                (let ((digit (- c 48)))
                  (if (> acc (quotient (- *ar-max-total-size* digit) 10))
                      (ar-error! "AR-LIM-001" (string-append "Numeric overflow in ar " label " field (CWE-190/400)") path)
                      (loop (+ i 1) (+ (* acc 10) digit))))))
          acc))))

;; Read GNU longname entry without tripping over slash-delimited metadata unexpectedly
(define (ar-read-gnu-longname strtab-bv off path)
  (if (not strtab-bv)
      (ar-error! "AR-FMT-003" "GNU long filename reference without // table" path))
  (let ((len (bytevector-length strtab-bv)))
    (if (or (< off 0) (>= off len))
        (ar-error! "AR-FMT-003" "Out-of-bounds GNU long filename offset (CWE-125)" path))
    (let loop ((i off) (chars '()))
      (if (>= i len)
          (list->string (reverse chars))
          (let ((b (bytevector-u8-ref strtab-bv i)))
            (if (or (= b 0) (= b 10) (= b 47))
                (list->string (reverse chars))
                (if (> (- i off) 4096)
                    (ar-error! "AR-LIM-002" "GNU long filename exceeds 4096 bytes (CWE-400)" path)
                    (loop (+ i 1) (cons (integer->char b) chars)))))))))

;; Read all non-special members from an archive bytevector as ((name . bv) ...).
;; Supports GNU // long filenames and BSD #1/<len> extended names.
(define (ar-parse-archive-entries path bv)
  (let ((blen (bytevector-length bv)))
    (if (> blen *ar-max-total-size*)
        (ar-error! "AR-LIM-001" "Archive exceeds 256 MiB limit (CWE-400)" path))
    (if (not (elf64-ar-archive? bv))
        (ar-error! "AR-FMT-001" "Invalid Unix ar archive magic (!<arch>\\n)" path))
    (let ((strtab-box (cons #f '())))
      (let loop ((pos 8) (count 0) (acc '()))
        (if (>= pos blen)
            (reverse acc)
            (begin
              (if (not (ar-range-ok? pos 60 blen))
                  (ar-error! "AR-FMT-002" "Truncated ar member header (CWE-125)" path))
              (if (not (and (= (bytevector-u8-ref bv (+ pos 58)) 96)
                            (= (bytevector-u8-ref bv (+ pos 59)) 10)))
                  (ar-error! "AR-FMT-002" "Corrupt ar member header trailer" path))
              (let* ((raw-name (elf64-ar-read-trimmed-field bv pos 16))
                     (size-str (elf64-ar-read-trimmed-field bv (+ pos 48) 10))
                     (m-size (ar-parse-decimal-strict size-str path "size"))
                     (data-start (+ pos 60)))
                (if (> m-size *ar-max-member-size*)
                    (ar-error! "AR-LIM-003" "Archive member exceeds 128 MiB limit (CWE-400)" path))
                (if (not (ar-range-ok? data-start m-size blen))
                    (ar-error! "AR-FMT-002" "Archive member payload out of bounds (CWE-125/190)" path))
                (let* ((data-end (+ data-start m-size))
                       (next-pos (elf64-align-up data-end 2)))
                  (cond
                    ((string=? raw-name "//")
                     (set-car! strtab-box (elf64-sub-bytevector bv data-start m-size))
                     (loop next-pos count acc))
                    ((or (string=? raw-name "/")
                         (string=? raw-name "/SYM64/")
                         (string=? raw-name "__.SYMDEF")
                         (string=? raw-name "__.SYMDEF SORTED"))
                     (loop next-pos count acc))
                    ((>= count *ar-max-members*)
                     (ar-error! "AR-LIM-004" "Archive member count exceeds 4096 cap (CWE-400)" path))
                    ((and (> (string-length raw-name) 3)
                          (char=? (string-ref raw-name 0) #\#)
                          (char=? (string-ref raw-name 1) #\1)
                          (char=? (string-ref raw-name 2) #\/))
                     ;; BSD extended filename: #1/<name-len>
                     (let ((nlen (ar-parse-decimal-strict
                                  (substring raw-name 3 (string-length raw-name))
                                  path
                                  "BSD name length")))
                       (if (> nlen m-size)
                           (ar-error! "AR-FMT-003" "BSD extended member name exceeds payload size (CWE-125)" path))
                       (let* ((m-name (let nl ((i 0) (cs '()))
                                        (if (>= i nlen)
                                            (list->string (reverse cs))
                                            (let ((b (bytevector-u8-ref bv (+ data-start i))))
                                              (if (= b 0)
                                                  (list->string (reverse cs))
                                                  (nl (+ i 1) (cons (integer->char b) cs)))))))
                              (payload-len (- m-size nlen))
                              (m-bv (elf64-sub-bytevector bv (+ data-start nlen) payload-len)))
                         (loop next-pos (+ count 1) (cons (cons m-name m-bv) acc)))))
                    (else
                     (let* ((nlen (string-length raw-name))
                            (m-name
                             (cond
                               ((and (> nlen 1)
                                     (char=? (string-ref raw-name 0) #\/)
                                     (let ((c1 (char->integer (string-ref raw-name 1))))
                                       (and (>= c1 48) (<= c1 57))))
                                (let ((off (ar-parse-decimal-strict
                                            (substring raw-name 1 nlen)
                                            path
                                            "longname offset")))
                                  (ar-read-gnu-longname (car strtab-box) off path)))
                               ((and (> nlen 0) (char=? (string-ref raw-name (- nlen 1)) #\/))
                                (substring raw-name 0 (- nlen 1)))
                               (else raw-name)))
                            (m-bv (elf64-sub-bytevector bv data-start m-size)))
                       (loop next-pos (+ count 1) (cons (cons m-name m-bv) acc)))))))))))))

(define (ar-build-longnames-table entries)
  (let* ((n (length entries))
         (hdr-names (make-vector n "")))
    (let loop ((xs entries) (idx 0) (off 0) (chunks '()))
      (if (null? xs)
          (if (= off 0)
              (cons #f hdr-names)
              (let* ((table-bv (make-bytevector off 0)))
                (let fill ((cs (reverse chunks)) (pos 0))
                  (if (null? cs)
                      (cons table-bv hdr-names)
                      (let* ((s (car cs))
                             (slen (string-length s)))
                        (let copy-s ((j 0))
                          (if (< j slen)
                              (begin
                                (bytevector-u8-set! table-bv (+ pos j) (char->integer (string-ref s j)))
                                (copy-s (+ j 1)))))
                        (bytevector-u8-set! table-bv (+ pos slen) 47) ;; /
                        (bytevector-u8-set! table-bv (+ pos (+ slen 1)) 10) ;; \n
                        (fill (cdr cs) (+ pos (+ slen 2))))))))
          (let* ((name (car (car xs)))
                 (slen (string-length name)))
            (if (> slen 15)
                (begin
                  (vector-set! hdr-names idx (string-append "/" (number->string off)))
                  (loop (cdr xs) (+ idx 1) (+ off (+ slen 2)) (cons name chunks)))
                (begin
                  (vector-set! hdr-names idx (string-append name "/"))
                  (loop (cdr xs) (+ idx 1) off chunks))))))))

;; Collect defined global/weak symbols for one member as a list of strings.
;; Uses elf64-parse-relocatable-object from elf64_builder.scm.
(define (ar-collect-elf-symbols m-name m-bv)
  (if (not (elf64-has-elf-magic? m-bv))
      '()
      (let* ((obj (elf64-parse-relocatable-object m-bv m-name))
             (sym-vec (vector-ref obj 2))
             (scount (vector-length sym-vec)))
        (let loop ((k 0) (acc '()))
          (if (>= k scount)
              (reverse acc)
              (let* ((sym (vector-ref sym-vec k))
                     (s-name (vector-ref sym 1))
                     (s-bind (vector-ref sym 2))
                     (s-shndx (vector-ref sym 4)))
                (if (and (> (string-length s-name) 0)
                         (or (= s-bind 1) (= s-bind 2))
                         (not (= s-shndx 0)))
                    (loop (+ k 1) (cons s-name acc))
                    (loop (+ k 1) acc))))))))

;; Build deterministic UNIX !<arch>\n bytevector.
;; entries: list of (name . member-bv)
(define (ar-build-archive-bytevector entries want-symtab?)
  (let* ((count (length entries)))
    (if (> count *ar-max-members*)
        (ar-error! "AR-LIM-004" "Archive member count exceeds 4096 cap (CWE-400)" ""))
    (let* ((long-pair (ar-build-longnames-table entries))
           (longtab-bv (car long-pair))
           (hdr-names (cdr long-pair))
           (longtab-padded (if longtab-bv
                               (+ 60 (elf64-align-up (bytevector-length longtab-bv) 2))
                               0))
           ;; Collect (member-idx . sym-name) pairs if want-symtab?
           (sym-pairs
            (if (not want-symtab?)
                '()
                (let collect ((xs entries) (idx 0) (acc '()))
                  (if (null? xs)
                      (reverse acc)
                      (let* ((ent (car xs))
                             (m-name (car ent))
                             (m-bv (cdr ent))
                             (syms (ar-collect-elf-symbols m-name m-bv)))
                        (let add-s ((ss syms) (a acc))
                          (if (null? ss)
                              (collect (cdr xs) (+ idx 1) a)
                              (add-s (cdr ss) (cons (cons idx (car ss)) a)))))))))
           (sym-count (length sym-pairs))
           (sym-str-bytes
            (let sbl ((ps sym-pairs) (acc 0))
              (if (null? ps)
                  acc
                  (sbl (cdr ps) (+ acc (+ (string-length (cdr (car ps))) 1))))))
           (symtab-len (if (and want-symtab? (> sym-count 0))
                           (+ (+ 4 (* sym-count 4)) sym-str-bytes)
                           0))
           (symtab-padded (if (> symtab-len 0)
                              (+ 60 (elf64-align-up symtab-len 2))
                              0))
           ;; Compute exact byte offset of each member header
           (member-offs (make-vector count 0))
           (members-start (+ (+ 8 symtab-padded) longtab-padded))
           (total-size
            (let off-loop ((xs entries) (idx 0) (pos members-start))
              (if (null? xs)
                  pos
                  (let ((msz (bytevector-length (cdr (car xs)))))
                    (if (> msz *ar-max-member-size*)
                        (ar-error! "AR-LIM-003" "Archive member exceeds 128 MiB limit (CWE-400)" (car (car xs))))
                    (vector-set! member-offs idx pos)
                    (let ((next-pos (+ pos (+ 60 (elf64-align-up msz 2)))))
                      (if (> next-pos *ar-max-total-size*)
                          (ar-error! "AR-LIM-001" "Output archive exceeds 256 MiB limit (CWE-400)" ""))
                      (off-loop (cdr xs) (+ idx 1) next-pos))))))
           (out-bv (make-bytevector total-size 0)))
      (ar-write-magic! out-bv)
      (let ((cur-box (cons 8 '())))
        ;; Write GNU '/' symbol table if non-empty
        (if (> symtab-len 0)
            (begin
              (ar-write-header! out-bv (car cur-box) "/" "0" symtab-len)
              (let ((data-off (+ (car cur-box) 60)))
                (ar-set-u32-be! out-bv data-off sym-count)
                (let ((str-base (+ data-off (+ 4 (* sym-count 4)))))
                  (let write-sym ((ps sym-pairs) (k 0) (spos str-base))
                    (if (not (null? ps))
                        (let* ((pair (car ps))
                               (m-idx (car pair))
                               (sname (cdr pair))
                               (slen (string-length sname)))
                          (ar-set-u32-be! out-bv (+ data-off (+ 4 (* k 4))) (vector-ref member-offs m-idx))
                          (let cs ((j 0))
                            (if (< j slen)
                                (begin
                                  (bytevector-u8-set! out-bv (+ spos j) (char->integer (string-ref sname j)))
                                  (cs (+ j 1)))))
                          (bytevector-u8-set! out-bv (+ spos slen) 0)
                          (write-sym (cdr ps) (+ k 1) (+ spos (+ slen 1))))))
                  (if (= (modulo symtab-len 2) 1)
                      (bytevector-u8-set! out-bv (+ data-off symtab-len) 10))))
              (set-car! cur-box (+ (car cur-box) symtab-padded))))
        ;; Write GNU '//' long filename table if present
        (if longtab-bv
            (let ((ltlen (bytevector-length longtab-bv)))
              (ar-write-header! out-bv (car cur-box) "//" "0" ltlen)
              (elf64-copy-bytes! out-bv (+ (car cur-box) 60) longtab-bv 0 ltlen)
              (if (= (modulo ltlen 2) 1)
                  (bytevector-u8-set! out-bv (+ (+ (car cur-box) 60) ltlen) 10))
              (set-car! cur-box (+ (car cur-box) longtab-padded))))
        ;; Write all member headers and payloads
        (let mloop ((xs entries) (idx 0) (pos (car cur-box)))
          (if (null? xs)
              out-bv
              (let* ((m-bv (cdr (car xs)))
                     (msz (bytevector-length m-bv))
                     (hdr-name (vector-ref hdr-names idx)))
                (ar-write-header! out-bv pos hdr-name "100644" msz)
                (if (> msz 0)
                    (elf64-copy-bytes! out-bv (+ pos 60) m-bv 0 msz))
                (if (= (modulo msz 2) 1)
                    (bytevector-u8-set! out-bv (+ (+ pos 60) msz) 10))
                (mloop (cdr xs) (+ idx 1) (+ pos (+ 60 (elf64-align-up msz 2)))))))))))

(define (ar-write-atomic! out-path bv)
  (let ((tmp-path (string-append out-path ".proteus-ar.tmp")))
    (elf64-write-binary-file! tmp-path bv)
    (if (procedure? sys-chmod)
        (sys-chmod tmp-path 420))
    (if (procedure? sys-rename)
        (let ((rc (sys-rename tmp-path out-path)))
          (if (< rc 0)
              (begin
                (if (file-exists? tmp-path)
                    (delete-file tmp-path))
                (ar-error! "AR-IO-001" "Failed to atomically rename archive file" out-path))))
        (begin
          (elf64-write-binary-file! out-path bv)
          (if (file-exists? tmp-path)
              (delete-file tmp-path))))))

(define (ar-replace-or-append entries name new-bv)
  (let loop ((xs entries) (found? #f) (acc '()))
    (if (null? xs)
        (if found?
            (reverse acc)
            (reverse (cons (cons name new-bv) acc)))
        (let ((ent (car xs)))
          (if (string=? (car ent) name)
              (loop (cdr xs) #t (cons (cons name new-bv) acc))
              (loop (cdr xs) found? (cons ent acc)))))))

(define (ar-filter-extract-entries entries wanted)
  (if (null? wanted)
      entries
      (let check ((ws wanted))
        (if (null? ws)
            (let loop ((xs entries) (acc '()))
              (if (null? xs)
                  (reverse acc)
                  (let* ((ent (car xs))
                         (m-name (car ent)))
                    (if (let mem? ((ys wanted))
                          (and (pair? ys)
                               (or (string=? (car ys) m-name)
                                   (mem? (cdr ys)))))
                        (loop (cdr xs) (cons ent acc))
                        (loop (cdr xs) acc)))))
            (let ((w (car ws)))
              (if (not (let exists? ((xs entries))
                         (and (pair? xs)
                              (or (string=? (car (car xs)) w)
                                  (exists? (cdr xs))))))
                  (ar-error! "AR-CLI-004" (string-append "Member not found in archive: " w) w))
              (check (cdr ws)))))))

;; CLI entrypoint: proteus --ar <op> <archive.a> [members...]
;; Supported ops: r/c/rcs/rcS/crs/crS/cr/rs/rS, t/tv, x/xv (optional leading '-')
(define (ar-cli-run! args)
  (if (or (null? args) (null? (cdr args)))
      (ar-error! "AR-CLI-001" "Usage: proteus --ar <op> <archive.a> [members...]" ""))
  (let* ((raw-op (car args))
         (op (if (and (> (string-length raw-op) 0) (char=? (string-ref raw-op 0) #\-))
                 (substring raw-op 1 (string-length raw-op))
                 raw-op))
         (arch-path (cadr args))
         (members (cddr args)))
    (if (= (string-length op) 0)
        (ar-error! "AR-CLI-002" "Empty ar operation" raw-op))
    (if (not (ar-safe-path? arch-path))
        (ar-error! "AR-SEC-001" "Unsafe archive path (CWE-22)" arch-path))
    (let* ((has-r? (ar-string-has-char? op #\r))
           (has-c? (ar-string-has-char? op #\c))
           (has-s? (ar-string-has-char? op #\s))
           (has-S? (ar-string-has-char? op #\S))
           (has-t? (ar-string-has-char? op #\t))
           (has-x? (ar-string-has-char? op #\x))
           (has-v? (ar-string-has-char? op #\v))
           (mode-count (+ (if (or has-r? has-c?) 1 0)
                          (+ (if has-t? 1 0)
                             (if has-x? 1 0)))))
      ;; Reject unknown characters in op
      (let validate-op ((i 0))
        (if (< i (string-length op))
            (let ((ch (string-ref op i)))
              (if (or (char=? ch #\r) (char=? ch #\c) (char=? ch #\s)
                      (char=? ch #\S) (char=? ch #\t) (char=? ch #\x) (char=? ch #\v))
                  (validate-op (+ i 1))
                  (ar-error! "AR-CLI-002" "Unsupported ar operation flag" raw-op)))))
      (if (not (= mode-count 1))
          (ar-error! "AR-CLI-002" "Conflicting or missing ar operation (use r/c, t, or x)" raw-op))
      (cond
        (has-t?
         (if (not (file-exists? arch-path))
             (ar-error! "AR-IO-001" "Archive file not found" arch-path))
         (let* ((bv (read-binary-file-to-bytevector arch-path))
                (entries (ar-parse-archive-entries arch-path bv)))
           (let ploop ((xs entries))
             (if (not (null? xs))
                 (begin
                   (if has-v?
                       (begin
                         (display "rw-r--r-- 0/0 ")
                         (display (bytevector-length (cdr (car xs))))
                         (display " ")
                         (display (car (car xs)))
                         (newline))
                       (begin
                         (display (car (car xs)))
                         (newline)))
                   (ploop (cdr xs)))))
           #t))
        (has-x?
         (if (not (file-exists? arch-path))
             (ar-error! "AR-IO-001" "Archive file not found" arch-path))
         (let* ((bv (read-binary-file-to-bytevector arch-path))
                (entries (ar-parse-archive-entries arch-path bv))
                (selected (ar-filter-extract-entries entries members)))
           ;; CWE-22: validate EVERY target member filename BEFORE extracting any file!
           (let vloop ((xs selected))
             (if (not (null? xs))
                 (let ((m-name (car (car xs))))
                   (if (not (ar-safe-extract-name? m-name))
                       (ar-error! "AR-SEC-001" "Refusing unsafe archive member name during extract (CWE-22)" m-name))
                   (vloop (cdr xs)))))
           (let xloop ((xs selected))
             (if (not (null? xs))
                 (let* ((ent (car xs))
                        (m-name (car ent))
                        (m-bv (cdr ent)))
                   (ar-write-atomic! m-name m-bv)
                   (if has-v?
                       (begin
                         (display "x - ")
                         (display m-name)
                         (newline)))
                   (xloop (cdr xs)))))
           #t))
        (else
         ;; r / c / rcs / rcS / crs / crS
         (let* ((want-symtab? (and has-s? (not has-S?)))
                (base-entries
                 (if (file-exists? arch-path)
                     (ar-parse-archive-entries arch-path (read-binary-file-to-bytevector arch-path))
                     '()))
                (final-entries
                 (let add-loop ((ms members) (acc base-entries))
                   (if (null? ms)
                       acc
                       (let ((mp (car ms)))
                         (if (not (ar-safe-path? mp))
                             (ar-error! "AR-SEC-001" "Unsafe input member path (CWE-22)" mp))
                         (let* ((mbv (read-binary-file-to-bytevector mp))
                                (mname (ar-basename mp)))
                           (if (> (bytevector-length mbv) *ar-max-member-size*)
                               (ar-error! "AR-LIM-003" "Member file exceeds 128 MiB limit (CWE-400)" mp))
                           (add-loop (cdr ms) (ar-replace-or-append acc mname mbv)))))))
                (out-bv (ar-build-archive-bytevector final-entries want-symtab?)))
           (ar-write-atomic! arch-path out-bv)
           #t))))))
