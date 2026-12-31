;;; =======================================================================
;;; Proteus Self-Hosted ELF64 Dynamic Shared Library Linker (Issue #1417)
;;; Produces Full-RELRO, NX, Zero-TEXTREL x86-64 ELF64 ET_DYN (.so) images
;;; in pure self-hosting Scheme without host gcc/cc/ld.
;;;
;;; Excluded from Wasm32 preview/compiler budgets (+0 B) via BACKEND_X86_ELF_PASSES.
;;; Security: DYN-LNK-001 (Full RELRO / NX / Zero TEXTREL, CWE-119/787)
;;;           DYN-LNK-002 (Version script & SONAME/NEEDED validation, CWE-20/22/78/400)
;;;           DYN-LNK-003 (Input bounds & ELF64 validation, CWE-125/190/400/755)
;;;           DYN-LNK-004 (Symbol resolution & duplicate strong defs)
;;; =======================================================================

(define *elf64-dyn-max-objects* 2048)
(define *elf64-dyn-max-sections* 65536)
(define *elf64-dyn-max-symbols* 262144)
(define *elf64-dyn-max-relocs* 1048576)
(define *elf64-dyn-max-output* 268435456) ;; 256 MiB
(define *elf64-dyn-max-vscript* 262144)    ;; 256 KiB
(define *elf64-dyn-max-patterns* 4096)
(define *elf64-dyn-page-size* 4096)
(define *elf64-dyn-u32-mod* 4294967296)
(define *elf64-dyn-s32-max* 2147483647)
(define *elf64-dyn-s32-min* -2147483648)

;; -----------------------------------------------------------------------
;; Integer / Byte / String / Hash Helpers (Pure Arithmetic, Self-SAST Clean)
;; -----------------------------------------------------------------------

(define (%dyn-u32 val)
  (modulo val *elf64-dyn-u32-mod*))

(define (%dyn-map-get sm key)
  (let ((p (symbol-map-get sm key)))
    (if p (cdr p) #f)))

(define (%dyn-pow2 k)
  (let loop ((i 0) (acc 1))
    (if (>= i k)
        acc
        (loop (+ i 1) (* acc 2)))))

(define (%dyn-u32-or a b)
  (let loop ((bit 0) (x (%dyn-u32 a)) (y (%dyn-u32 b)) (p 1) (acc 0))
    (if (>= bit 32)
        acc
        (let ((xb (modulo x 2))
              (yb (modulo y 2)))
          (loop (+ bit 1)
                (quotient x 2)
                (quotient y 2)
                (* p 2)
                (if (or (= xb 1) (= yb 1)) (+ acc p) acc))))))

(define (%dyn-u32-and a b)
  (let loop ((bit 0) (x (%dyn-u32 a)) (y (%dyn-u32 b)) (p 1) (acc 0))
    (if (>= bit 32)
        acc
        (let ((xb (modulo x 2))
              (yb (modulo y 2)))
          (loop (+ bit 1)
                (quotient x 2)
                (quotient y 2)
                (* p 2)
                (if (and (= xb 1) (= yb 1)) (+ acc p) acc))))))

(define (%dyn-u32-xor a b)
  (let loop ((bit 0) (x (%dyn-u32 a)) (y (%dyn-u32 b)) (p 1) (acc 0))
    (if (>= bit 32)
        acc
        (let ((xb (modulo x 2))
              (yb (modulo y 2)))
          (loop (+ bit 1)
                (quotient x 2)
                (quotient y 2)
                (* p 2)
                (if (not (= xb yb)) (+ acc p) acc))))))

(define (%dyn-set-u64-split! bv off lo hi)
  (elf64-set-u32-le! bv off (%dyn-u32 lo))
  (elf64-set-u32-le! bv (+ off 4) (%dyn-u32 hi)))

(define (%dyn-copy-bv! dst dst-off src src-off len)
  (let loop ((i 0))
    (if (< i len)
        (begin
          (bytevector-u8-set! dst (+ dst-off i) (bytevector-u8-ref src (+ src-off i)))
          (loop (+ i 1))))))

(define (%dyn-write-cstr-bytes! bv off s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (bytevector-u8-set! bv (+ off i) (modulo (char->integer (string-ref s i)) 256))
            (loop (+ i 1)))))
    (bytevector-u8-set! bv (+ off n) 0)
    (+ off (+ n 1))))

(define (%dyn-string<? a b)
  (let ((la (string-length a))
        (lb (string-length b)))
    (let loop ((i 0))
      (cond
        ((>= i la) (< la lb))
        ((>= i lb) #f)
        (else
         (let ((ca (char->integer (string-ref a i)))
               (cb (char->integer (string-ref b i))))
           (cond
             ((< ca cb) #t)
             ((> ca cb) #f)
             (else (loop (+ i 1))))))))))

(define (%dyn-merge-sort xs less?)
  (letrec ((merge (lambda (a b)
                    (let loop ((l a) (r b) (acc '()))
                      (cond
                        ((null? l) (append (reverse acc) r))
                        ((null? r) (append (reverse acc) l))
                        ((less? (car r) (car l))
                         (loop l (cdr r) (cons (car r) acc)))
                        (else
                         (loop (cdr l) r (cons (car l) acc)))))))
           (split-half (lambda (lst)
                         (let loop ((slow lst) (fast lst) (left '()))
                           (if (or (null? fast) (null? (cdr fast)))
                               (cons (reverse left) slow)
                               (loop (cdr slow) (cddr fast) (cons (car slow) left)))))))
    (if (or (null? xs) (null? (cdr xs)))
        xs
        (let ((pr (split-half xs)))
          (merge (%dyn-merge-sort (car pr) less?)
                 (%dyn-merge-sort (cdr pr) less?))))))

(define (%dyn-gnu-hash s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (>= i n)
          h
          (let ((c (modulo (char->integer (string-ref s i)) 256)))
            (loop (+ i 1) (modulo (+ (* h 33) c) *elf64-dyn-u32-mod*)))))))

(define (%dyn-elf-hash s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 0))
      (if (>= i n)
          h
          (let* ((c (modulo (char->integer (string-ref s i)) 256))
                 (h1 (modulo (+ (* h 16) c) *elf64-dyn-u32-mod*))
                 (g (%dyn-u32-and h1 4026531840)) ;; 0xf0000000
                 (h2 (if (= g 0)
                         h1
                         (%dyn-u32-xor h1 (quotient g 16777216))))
                 (h3 (%dyn-u32-and h2 (- 4294967295 g))))
            (loop (+ i 1) h3))))))

(define (%dyn-str-contains? s sub)
  (let ((sn (string-length s))
        (tn (string-length sub)))
    (if (= tn 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i tn) sn) #f)
            ((let eq ((j 0))
               (if (= j tn)
                   #t
                   (and (char=? (string-ref s (+ i j)) (string-ref sub j))
                        (eq (+ j 1)))))
             #t)
            (else (loop (+ i 1))))))))

(define (%dyn-safe-libname? name label)
  (if (not (string? name))
      (elf64-linker-error! "DYN-LNK-002" (string-append "Invalid non-string " label) "")
      (let ((n (string-length name)))
        (if (or (= n 0) (> n 255) (%dyn-str-contains? name ".."))
            (elf64-linker-error! "DYN-LNK-002"
                                 (string-append "Unsafe " label " (CWE-20/CWE-22): " name)
                                 name))
        (let loop ((i 0))
          (if (< i n)
              (let* ((c (string-ref name i))
                     (code (char->integer c)))
                (if (or (< code 33) (>= code 127)
                        (memv c '(#\/ #\\ #\; #\& #\| #\` #\$ #\< #\> #\( #\) #\{ #\} #\* #\? #\! #\' #\" #\,)))
                    (elf64-linker-error! "DYN-LNK-002"
                                         (string-append "Unsafe character in " label " (CWE-20/CWE-78): " name)
                                         name)
                    (loop (+ i 1)))))))))

(define (%dyn-safe-rpath? p)
  (if (not (string? p))
      (elf64-linker-error! "DYN-LNK-002" "Invalid non-string rpath" "")
      (let ((n (string-length p)))
        (if (or (= n 0) (> n 1024) (%dyn-str-contains? p ".."))
            (elf64-linker-error! "DYN-LNK-002"
                                 (string-append "Unsafe rpath value (CWE-22): " p)
                                 p))
        (let loop ((i 0))
          (if (< i n)
              (let* ((c (string-ref p i))
                     (code (char->integer c)))
                (if (or (< code 32) (= code 127)
                        (memv c '(#\; #\& #\| #\` #\< #\> #\( #\) #\{ #\} #\* #\? #\! #\' #\")))
                    (elf64-linker-error! "DYN-LNK-002"
                                         (string-append "Unsafe character in rpath (CWE-78): " p)
                                         p)
                    (loop (+ i 1)))))))))

(define (%dyn-dedup-strings xs)
  (let ((seen (make-symbol-map 64)))
    (let loop ((rest xs) (acc '()))
      (if (null? rest)
          (reverse acc)
          (let ((s (car rest)))
            (if (symbol-map-contains? seen s)
                (loop (cdr rest) acc)
                (begin
                  (symbol-map-set! seen s #t)
                  (loop (cdr rest) (cons s acc)))))))))

(define (%dyn-append-bv-list bvs total-len)
  (let ((out (make-bytevector total-len 0)))
    (let loop ((xs bvs) (off 0))
      (if (null? xs)
          out
          (let* ((b (car xs))
                 (bl (bytevector-length b)))
            (%dyn-copy-bv! out off b 0 bl)
            (loop (cdr xs) (+ off bl)))))))

(define (%dyn-build-strtab strings)
  ;; Returns (cons strtab-bv offset-map)
  (let ((off-map (make-symbol-map 1024))
        (cur-box (cons 1 '()))
        (list-box (cons '() '())))
    (for-each (lambda (s)
                (if (and (> (string-length s) 0)
                         (not (symbol-map-contains? off-map s)))
                    (let ((off (car cur-box)))
                      (symbol-map-set! off-map s off)
                      (set-car! list-box (cons s (car list-box)))
                      (set-car! cur-box (+ off (+ (string-length s) 1))))))
              strings)
    (let ((bv (make-bytevector (car cur-box) 0)))
      (let loop ((xs (reverse (car list-box))) (off 1))
        (if (pair? xs)
            (let ((next-off (%dyn-write-cstr-bytes! bv off (car xs))))
              (loop (cdr xs) next-off))))
      (cons bv off-map))))

(define (%dyn-get-sym-vis sym)
  (if (> (vector-length sym) 7)
      (modulo (vector-ref sym 7) 4)
      0))

(define (%dyn-check-s32! val detail)
  (if (or (< val *elf64-dyn-s32-min*) (> val *elf64-dyn-s32-max*))
      (elf64-linker-error! "DYN-LNK-001"
                           (string-append "32-bit PC-relative relocation overflow: " detail)
                           detail)))

;; -----------------------------------------------------------------------
;; Version Script Parser & Glob Matcher (DYN-LNK-002)
;; -----------------------------------------------------------------------

(define (%dyn-ws? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(define (%dyn-ident-char? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))
      (and (char>=? c #\0) (char<=? c #\9))
      (char=? c #\_) (char=? c #\$) (char=? c #\.) (char=? c #\*)))

(define (%dyn-strip-c-comments text path)
  (let ((n (string-length text))
        (out (make-string (string-length text))))
    (let loop ((i 0) (j 0))
      (cond
        ((>= i n) (substring out 0 j))
        ((and (< (+ i 1) n)
              (char=? (string-ref text i) #\/)
              (char=? (string-ref text (+ i 1)) #\*))
         (let skip ((k (+ i 2)))
           (cond
             ((>= (+ k 1) n)
              (elf64-linker-error! "DYN-LNK-002"
                                   (string-append "Unterminated comment in version script: " path)
                                   path))
             ((and (char=? (string-ref text k) #\*)
                   (char=? (string-ref text (+ k 1)) #\/))
              (string-set! out j #\space)
              (loop (+ k 2) (+ j 1)))
             (else (skip (+ k 1))))))
        ((char=? (string-ref text i) #\#)
         (let skip-line ((k (+ i 1)))
           (if (or (>= k n) (char=? (string-ref text k) #\newline))
               (begin
                 (string-set! out j #\space)
                 (loop k (+ j 1)))
               (skip-line (+ k 1)))))
        (else
         (let ((c (string-ref text i)))
           (if (and (< (char->integer c) 32) (not (%dyn-ws? c)))
               (elf64-linker-error! "DYN-LNK-002"
                                    (string-append "Control character in version script: " path)
                                    path))
           (string-set! out j c)
           (loop (+ i 1) (+ j 1))))))))

(define (%dyn-glob-match? pat s)
  (let ((pn (string-length pat))
        (sn (string-length s)))
    (let loop ((pi 0) (si 0) (star-pi -1) (star-si 0))
      (cond
        ((and (< pi pn) (char=? (string-ref pat pi) #\*))
         (loop (+ pi 1) si pi si))
        ((and (< si sn) (< pi pn) (char=? (string-ref pat pi) (string-ref s si)))
         (loop (+ pi 1) (+ si 1) star-pi star-si))
        ((< si sn)
         (if (>= star-pi 0)
             (loop (+ star-pi 1) (+ star-si 1) star-pi (+ star-si 1))
             #f))
        (else
         (let skip-stars ((k pi))
           (cond
             ((>= k pn) #t)
             ((char=? (string-ref pat k) #\*) (skip-stars (+ k 1)))
             (else #f))))))))

(define (parse-elf-version-script text path)
  (if (not (string? text))
      (elf64-linker-error! "DYN-LNK-002" "Version script must be a string" path))
  (if (> (string-length text) *elf64-dyn-max-vscript*)
      (elf64-linker-error! "DYN-LNK-002"
                           (string-append "Version script exceeds 256 KiB limit: " path)
                           path))
  (let* ((clean (%dyn-strip-c-comments text path))
         (n (string-length clean))
         (globals-box (cons '() '()))
         (locals-box (cons '() '()))
         (pat-count-box (cons 0 '())))
    (letrec ((skip-ws (lambda (i)
                        (if (and (< i n) (%dyn-ws? (string-ref clean i)))
                            (skip-ws (+ i 1))
                            i)))
             (read-tok (lambda (i)
                         (let loop ((k i))
                           (if (and (< k n) (%dyn-ident-char? (string-ref clean k)))
                               (loop (+ k 1))
                               (cons (substring clean i k) k)))))
             (add-pat! (lambda (mode pat)
                         (if (>= (car pat-count-box) *elf64-dyn-max-patterns*)
                             (elf64-linker-error! "DYN-LNK-002"
                                                  (string-append "Too many patterns in version script: " path)
                                                  path))
                         (set-car! pat-count-box (+ (car pat-count-box) 1))
                         (if (eq? mode 'local)
                             (set-car! locals-box (cons pat (car locals-box)))
                             (set-car! globals-box (cons pat (car globals-box))))))
             (parse-block (lambda (i)
                            (let loop ((pos (skip-ws i)) (mode 'global))
                              (cond
                                ((>= pos n)
                                 (elf64-linker-error! "DYN-LNK-002"
                                                      (string-append "Missing '}' in version script: " path)
                                                      path))
                                ((char=? (string-ref clean pos) #\})
                                 (let ((after (skip-ws (+ pos 1))))
                                   (if (and (< after n) (char=? (string-ref clean after) #\;))
                                       (skip-ws (+ after 1))
                                       after)))
                                ((%dyn-ident-char? (string-ref clean pos))
                                 (let* ((tk (read-tok pos))
                                        (tok (car tk))
                                        (next (skip-ws (cdr tk))))
                                   (cond
                                     ((and (< next n) (char=? (string-ref clean next) #\:))
                                      (cond
                                        ((string=? tok "global") (loop (skip-ws (+ next 1)) 'global))
                                        ((string=? tok "local")  (loop (skip-ws (+ next 1)) 'local))
                                        (else
                                         (elf64-linker-error! "DYN-LNK-002"
                                                              (string-append "Unknown section '" tok "' in version script: " path)
                                                              path))))
                                     ((and (< next n) (char=? (string-ref clean next) #\;))
                                      (if (= (string-length tok) 0)
                                          (elf64-linker-error! "DYN-LNK-002"
                                                               (string-append "Empty pattern in version script: " path)
                                                               path))
                                      (add-pat! mode tok)
                                      (loop (skip-ws (+ next 1)) mode))
                                     (else
                                      (elf64-linker-error! "DYN-LNK-002"
                                                           (string-append "Expected ';' or ':' after '" tok "' in version script: " path)
                                                           path)))))
                                (else
                                 (elf64-linker-error! "DYN-LNK-002"
                                                      (string-append "Unexpected token in version script: " path)
                                                      path)))))))
      (let outer ((pos (skip-ws 0)) (seen-block? #f))
        (cond
          ((>= pos n)
           (if (not seen-block?)
               (elf64-linker-error! "DYN-LNK-002"
                                    (string-append "Empty version script: " path)
                                    path))
           (vector (reverse (car globals-box)) (reverse (car locals-box))))
          ((char=? (string-ref clean pos) #\{)
           (outer (parse-block (+ pos 1)) #t))
          ((%dyn-ident-char? (string-ref clean pos))
           (let* ((tk (read-tok pos))
                  (next (skip-ws (cdr tk))))
             (if (and (< next n) (char=? (string-ref clean next) #\{))
                 (outer (parse-block (+ next 1)) #t)
                 (elf64-linker-error! "DYN-LNK-002"
                                      (string-append "Expected '{' after version name in script: " path)
                                      path))))
          (else
           (elf64-linker-error! "DYN-LNK-002"
                                (string-append "Malformed version script header: " path)
                                path)))))))

(define (elf64-version-script-match? vscript sym-name)
  (if (not vscript)
      #t
      (let ((g-pats (vector-ref vscript 0))
            (l-pats (vector-ref vscript 1)))
        (let check-g ((gs g-pats))
          (cond
            ((pair? gs)
             (if (%dyn-glob-match? (car gs) sym-name)
                 #t
                 (check-g (cdr gs))))
            (else
             (let check-l ((ls l-pats))
               (cond
                 ((pair? ls)
                  (if (%dyn-glob-match? (car ls) sym-name)
                      #f
                      (check-l (cdr ls))))
                 (else #t)))))))))

;; -----------------------------------------------------------------------
;; Shared Library DT_SONAME Reader (ELF64 ET_DYN + GNU ld script aware)
;; -----------------------------------------------------------------------

(define (%dyn-parse-ld-script-soname bv path)
  (let* ((blen (bytevector-length bv))
         (cap (if (> blen 4096) 4096 blen))
         (s (let mk ((i 0) (acc (make-string cap)))
              (if (>= i cap)
                  acc
                  (let ((b (bytevector-u8-ref bv i)))
                    (string-set! acc i (if (and (>= b 32) (< b 127)) (integer->char b) #\space))
                    (mk (+ i 1) acc))))))
    (if (not (%dyn-str-contains? s "GROUP"))
        #f
        (let scan ((i 0))
          (if (>= i cap)
              #f
              (if (and (char=? (string-ref s i) #\l)
                       (< (+ i 4) cap)
                       (string=? (substring s i (+ i 3)) "lib"))
                  (let end-loop ((k i))
                    (if (and (< k cap)
                             (let ((c (string-ref s k)))
                               (not (or (char=? c #\space) (char=? c #\tab)
                                        (char=? c #\)) (char=? c #\,) (char=? c #\newline)))))
                        (end-loop (+ k 1))
                        (let ((tok (substring s i k)))
                          (if (%dyn-str-contains? tok ".so.")
                              tok
                              (scan k)))))
                  (scan (+ i 1))))))))

(define (elf64-read-shared-soname bv path)
  (let ((blen (bytevector-length bv)))
    (cond
      ((< blen 64) #f)
      ((not (elf64-has-elf-magic? bv))
       (%dyn-parse-ld-script-soname bv path))
      ((or (not (= (elf64-get-u8 bv 4) 2))
           (not (= (elf64-get-u8 bv 5) 1))
           (not (= (elf64-get-u16-le bv 16) 3))) ;; ET_DYN
       #f)
      (else
       (let ((e-shoff (elf64-get-u64-le bv 40))
             (e-shentsize (elf64-get-u16-le bv 58))
             (e-shnum (elf64-get-u16-le bv 60)))
         (if (or (< e-shentsize 64)
                 (= e-shnum 0)
                 (< e-shoff 0)
                 (> (+ e-shoff (* e-shnum e-shentsize)) blen))
             #f
             (let find-dyn ((i 0))
               (if (>= i e-shnum)
                   #f
                   (let* ((so (+ e-shoff (* i e-shentsize)))
                          (sht (elf64-get-u32-le bv (+ so 4))))
                     (if (= sht 6) ;; SHT_DYNAMIC
                         (let* ((doff (elf64-get-u64-le bv (+ so 24)))
                                (dsz (elf64-get-u64-le bv (+ so 32)))
                                (str-idx (elf64-get-u32-le bv (+ so 40))))
                           (if (or (>= str-idx e-shnum)
                                   (< doff 0)
                                   (> (+ doff dsz) blen))
                               #f
                               (let* ((str-so (+ e-shoff (* str-idx e-shentsize)))
                                      (soff (elf64-get-u64-le bv (+ str-so 24)))
                                      (ssz (elf64-get-u64-le bv (+ str-so 32))))
                                 (if (or (< soff 0) (> (+ soff ssz) blen))
                                     #f
                                     (let ((str-bv (elf64-sub-bytevector bv soff ssz)))
                                       (let dloop ((pos 0))
                                         (if (> (+ pos 16) dsz)
                                             #f
                                             (let ((tag (elf64-get-u64-le bv (+ doff pos)))
                                                   (val (elf64-get-u64-le bv (+ doff (+ pos 8)))))
                                               (cond
                                                 ((= tag 0) #f)
                                                 ((= tag 14) ;; DT_SONAME
                                                  (if (< val ssz)
                                                      (elf64-read-cstr-bounded str-bv val (- ssz val))
                                                      #f))
                                                 (else (dloop (+ pos 16))))))))))))
                         (find-dyn (+ i 1))))))))))))

;; -----------------------------------------------------------------------
;; Input Loading (Objects + Whole-Archive + Demand-Loaded .a Archives)
;; -----------------------------------------------------------------------

(define (%dyn-load-inputs obj-inputs)
  (let ((loaded-box (cons '() '()))
        (archives-box (cons '() '()))
        (def-map (make-symbol-map 8192))
        (count-box (cons 0 '())))
    (letrec ((add-obj! (lambda (obj)
                         (if (>= (car count-box) *elf64-dyn-max-objects*)
                             (elf64-linker-error! "DYN-LNK-003"
                                                  "Input object count exceeds limit"
                                                  (vector-ref obj 0)))
                         (let ((em (if (> (vector-length obj) 4) (vector-ref obj 4) 62)))
                           (if (not (= em 62))
                               (elf64-linker-error! "DYN-LNK-003"
                                                    (string-append "Unsupported e_machine (expected EM_X86_64=62): "
                                                                   (number->string em))
                                                    (vector-ref obj 0))))
                         (elf64-obj-collect-defined-into! obj def-map)
                         (set-car! loaded-box (cons obj (car loaded-box)))
                         (set-car! count-box (+ (car count-box) 1))))
             (load-path-or-bv! (lambda (item whole?)
                                 (let* ((is-bv-pair? (and (pair? item) (string? (car item)) (bytevector? (cdr item))))
                                        (path (if is-bv-pair? (car item) item))
                                        (bv (if is-bv-pair? (cdr item) (read-binary-file-to-bytevector path))))
                                   (cond
                                     ((elf64-ar-archive? bv)
                                      (let* ((arc (elf64-parse-ar-archive path bv))
                                             (mvec (vector-ref arc 2))
                                             (mlen (vector-length mvec)))
                                        (if whole?
                                            (let wm ((i 0))
                                              (if (< i mlen)
                                                  (begin
                                                    (add-obj! (vector-ref (vector-ref mvec i) 2))
                                                    (wm (+ i 1)))))
                                            (let ((wrapped (make-vector mlen #f)))
                                              (let dm ((i 0))
                                                (if (< i mlen)
                                                    (let ((obj (vector-ref (vector-ref mvec i) 2))
                                                          (dmap (make-symbol-map 64)))
                                                      (elf64-obj-collect-defined-into! obj dmap)
                                                      (vector-set! wrapped i (vector obj dmap #f))
                                                      (dm (+ i 1)))))
                                              (set-car! archives-box (cons wrapped (car archives-box)))))))
                                     (else
                                      (add-obj! (elf64-parse-relocatable-object bv path))))))))
      (for-each (lambda (inp)
                  (if (and (pair? inp) (eq? (car inp) 'whole-archive))
                      (load-path-or-bv! (cdr inp) #t)
                      (load-path-or-bv! inp #f)))
                obj-inputs)
      ;; Demand-load regular archive members in fixed-point loop
      (if (pair? (car archives-box))
          (let ((arcs (reverse (car archives-box))))
            (let fix ((iter 0) (cur-undefs (let loop ((os (car loaded-box)) (acc '()))
                                             (if (null? os) acc
                                                 (loop (cdr os) (append (elf64-obj-collect-strong-undefs (car os)) acc))))))
              (if (and (< iter 64) (pair? cur-undefs))
                  (let ((added-box (cons '() '())))
                    (for-each (lambda (u)
                                (if (not (symbol-map-contains? def-map u))
                                    (let scan-a ((as arcs))
                                      (if (pair? as)
                                          (let* ((mvec (car as))
                                                 (mlen (vector-length mvec)))
                                            (let scan-m ((mi 0))
                                              (if (< mi mlen)
                                                  (let ((entry (vector-ref mvec mi)))
                                                    (if (and (not (vector-ref entry 2))
                                                             (symbol-map-contains? (vector-ref entry 1) u))
                                                        (begin
                                                          (vector-set! entry 2 #t)
                                                          (add-obj! (vector-ref entry 0))
                                                          (set-car! added-box (cons (vector-ref entry 0) (car added-box))))
                                                        (scan-m (+ mi 1))))
                                                  (scan-a (cdr as)))))))))
                              cur-undefs)
                    (if (pair? (car added-box))
                        (let ((new-u (let loop ((os (car added-box)) (acc '()))
                                       (if (null? os) acc
                                           (loop (cdr os) (append (elf64-obj-collect-strong-undefs (car os)) acc))))))
                          (fix (+ iter 1) new-u))))))))
      (reverse (car loaded-box)))))

;; -----------------------------------------------------------------------
;; .gnu.hash & SysV .hash Builders
;; -----------------------------------------------------------------------

(define (%dyn-build-gnu-hash def-sorted nbuckets symoffset)
  ;; def-sorted: list of (vector name hash bucket-idx entry)
  ;; sorted by (bucket-idx, name)
  (let* ((ndef (length def-sorted))
         (bloom-sz (let bsz ((p 1) (need (if (= ndef 0) 1 (quotient (+ ndef 3) 4))))
                     (if (>= p need) p (bsz (* p 2) need))))
         (bloom-shift 6)
         (hdr-bytes 16)
         (bloom-bytes (* bloom-sz 8))
         (bucket-bytes (* nbuckets 4))
         (chain-bytes (* ndef 4))
         (total (+ (+ hdr-bytes bloom-bytes) (+ bucket-bytes chain-bytes)))
         (bv (make-bytevector total 0))
         (bloom-lo (make-vector bloom-sz 0))
         (bloom-hi (make-vector bloom-sz 0))
         (buckets (make-vector nbuckets 0)))
    (elf64-set-u32-le! bv 0 nbuckets)
    (elf64-set-u32-le! bv 4 symoffset)
    (elf64-set-u32-le! bv 8 bloom-sz)
    (elf64-set-u32-le! bv 12 bloom-shift)
    (let loop ((xs def-sorted) (idx 0))
      (if (pair? xs)
          (let* ((item (car xs))
                 (h (vector-ref item 1))
                 (bidx (vector-ref item 2))
                 (dynsym-idx (+ symoffset idx))
                 (widx (modulo (quotient h 64) bloom-sz))
                 (bit1 (modulo h 64))
                 (bit2 (modulo (quotient h 64) 64)))
            (if (< bit1 32)
                (vector-set! bloom-lo widx (%dyn-u32-or (vector-ref bloom-lo widx) (%dyn-pow2 bit1)))
                (vector-set! bloom-hi widx (%dyn-u32-or (vector-ref bloom-hi widx) (%dyn-pow2 (- bit1 32)))))
            (if (< bit2 32)
                (vector-set! bloom-lo widx (%dyn-u32-or (vector-ref bloom-lo widx) (%dyn-pow2 bit2)))
                (vector-set! bloom-hi widx (%dyn-u32-or (vector-ref bloom-hi widx) (%dyn-pow2 (- bit2 32)))))
            (if (= (vector-ref buckets bidx) 0)
                (vector-set! buckets bidx dynsym-idx))
            (let* ((is-end? (or (null? (cdr xs))
                                (not (= (vector-ref (cadr xs) 2) bidx))))
                   (chain-val (+ (%dyn-u32-and h 4294967294) (if is-end? 1 0))))
              (elf64-set-u32-le! bv (+ (+ hdr-bytes bloom-bytes) (+ bucket-bytes (* idx 4))) chain-val))
            (loop (cdr xs) (+ idx 1)))))
    (let bw ((i 0))
      (if (< i bloom-sz)
          (begin
            (%dyn-set-u64-split! bv (+ hdr-bytes (* i 8)) (vector-ref bloom-lo i) (vector-ref bloom-hi i))
            (bw (+ i 1)))))
    (let bkw ((i 0))
      (if (< i nbuckets)
          (begin
            (elf64-set-u32-le! bv (+ (+ hdr-bytes bloom-bytes) (* i 4)) (vector-ref buckets i))
            (bkw (+ i 1)))))
    bv))

(define (%dyn-build-sysv-hash all-dynsym-names)
  (let* ((nchain (length all-dynsym-names))
         (nbucket (if (= nchain 0) 1 nchain))
         (bv (make-bytevector (* (+ (+ 2 nbucket) nchain) 4) 0))
         (buckets (make-vector nbucket 0))
         (chains (make-vector nchain 0)))
    (elf64-set-u32-le! bv 0 nbucket)
    (elf64-set-u32-le! bv 4 nchain)
    (let loop ((xs all-dynsym-names) (idx 0))
      (if (pair? xs)
          (begin
            (if (> idx 0)
                (let* ((name (car xs))
                       (h (%dyn-elf-hash name))
                       (b (modulo h nbucket))
                       (prev (vector-ref buckets b)))
                  (vector-set! chains idx prev)
                  (vector-set! buckets b idx)))
            (loop (cdr xs) (+ idx 1)))))
    (let bkw ((i 0))
      (if (< i nbucket)
          (begin
            (elf64-set-u32-le! bv (+ 8 (* i 4)) (vector-ref buckets i))
            (bkw (+ i 1)))))
    (let chw ((i 0))
      (if (< i nchain)
          (begin
            (elf64-set-u32-le! bv (+ (+ 8 (* nbucket 4)) (* i 4)) (vector-ref chains i))
            (chw (+ i 1)))))
    bv))

;; -----------------------------------------------------------------------
;; Main Entry: link-elf64-shared-library
;; -----------------------------------------------------------------------

(define (link-elf64-shared-library obj-inputs opts)
  (if (null? obj-inputs)
      (elf64-linker-error! "DYN-LNK-003" "No input object files specified for shared library link" ""))
  (let* ((soname-pair (if (list? opts) (assq 'soname opts) #f))
         (soname (if (and soname-pair (string? (cdr soname-pair)) (> (string-length (cdr soname-pair)) 0))
                     (cdr soname-pair)
                     #f))
         (needed-pair (if (list? opts) (assq 'needed opts) #f))
         (raw-needed (if (and needed-pair (list? (cdr needed-pair))) (cdr needed-pair) '()))
         (rpath-pair (if (list? opts) (assq 'rpath opts) #f))
         (rpath-str (if (and rpath-pair (string? (cdr rpath-pair)) (> (string-length (cdr rpath-pair)) 0))
                        (cdr rpath-pair)
                        #f))
         (vs-pair (if (list? opts) (assq 'version-script opts) #f))
         (vscript (if (and vs-pair (cdr vs-pair)) (cdr vs-pair) #f)))
    (if soname (%dyn-safe-libname? soname "DT_SONAME"))
    (for-each (lambda (n) (%dyn-safe-libname? n "DT_NEEDED")) raw-needed)
    (if rpath-str (%dyn-safe-rpath? rpath-str))
    (let* ((parsed-list (%dyn-load-inputs obj-inputs))
           (parsed-vec (list->vector parsed-list))
           (obj-count (vector-length parsed-vec))
           (obj-buckets-vec (make-vector obj-count #f))
           (max-tls-align-box (cons 8 '()))
           (max-bss-align-box (cons 8 '()))
           (sec-total-box (cons 0 '()))
           (sym-total-box (cons 0 '()))
           (rel-total-box (cons 0 '()))
           (hexp-cur-box (cons 0 '())))
      ;; Pass 0: Classify sections and compute intra-bucket relative offsets
      (let* ((bucket-sizes
             (let loop-o ((oi 0)
                          (t 0) (r 0) (td 0) (tb 0) (ia 0) (fa 0) (rr 0) (d 0) (g 0) (st 0) (b 0))
               (if (< oi obj-count)
                   (let* ((obj (vector-ref parsed-vec oi))
                          (sec-vec (vector-ref obj 1))
                          (scount (vector-length sec-vec))
                          (sinfo-vec (make-vector scount #f)))
                     (set-car! sec-total-box (+ (car sec-total-box) scount))
                     (set-car! sym-total-box (+ (car sym-total-box) (vector-length (vector-ref obj 2))))
                     (set-car! rel-total-box (+ (car rel-total-box) (length (vector-ref obj 3))))
                     (if (or (> (car sec-total-box) *elf64-dyn-max-sections*)
                             (> (car sym-total-box) *elf64-dyn-max-symbols*)
                             (> (car rel-total-box) *elf64-dyn-max-relocs*))
                         (elf64-linker-error! "DYN-LNK-003" "Input exceeds linker resource cap (CWE-400)" (vector-ref obj 0)))
                     (vector-set! obj-buckets-vec oi sinfo-vec)
                     (let loop-s ((si 0)
                                  (tc t) (rc r) (tdc td) (tbc tb) (iac ia) (fac fa)
                                  (rrc rr) (dc d) (gc g) (stc st) (bc b))
                       (if (< si scount)
                           (let* ((sec (vector-ref sec-vec si))
                                  (bucket (elf64-classify-section sec))
                                  (sz (vector-ref sec 4))
                                  (raw-al (vector-ref sec 5))
                                  (al (if (< raw-al 1) 1 raw-al)))
                             (cond
                               ((not bucket) (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc gc stc bc))
                               ((eq? bucket 'text)
                                (let* ((eff-al (if (= tc 0) (if (< al 16) 16 al) al))
                                       (off (elf64-align-up tc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) (+ off sz) rc tdc tbc iac fac rrc dc gc stc bc)))
                               ((eq? bucket 'rodata)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up rc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc (+ off sz) tdc tbc iac fac rrc dc gc stc bc)))
                               ((eq? bucket 'tdata)
                                (if (> al (car max-tls-align-box)) (set-car! max-tls-align-box al))
                                (let ((off (elf64-align-up tdc al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc (+ off sz) tbc iac fac rrc dc gc stc bc)))
                               ((eq? bucket 'tbss)
                                (if (> al (car max-tls-align-box)) (set-car! max-tls-align-box al))
                                (let ((off (elf64-align-up tbc al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc (+ off sz) iac fac rrc dc gc stc bc)))
                               ((eq? bucket 'init_array)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up iac eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc (+ off sz) fac rrc dc gc stc bc)))
                               ((eq? bucket 'fini_array)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up fac eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac (+ off sz) rrc dc gc stc bc)))
                               ((eq? bucket 'relro)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up rrc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac (+ off sz) dc gc stc bc)))
                               ((eq? bucket 'data)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up dc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac rrc (+ off sz) gc stc bc)))
                               ((eq? bucket 'proteus_globals)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up gc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc (+ off sz) stc bc)))
                               ((eq? bucket 'proteus_symtab)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up stc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc gc (+ off sz) bc)))
                               ((eq? bucket 'proteus_hexp)
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up (car hexp-cur-box) eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (set-car! hexp-cur-box (+ off sz))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc gc stc bc)))
                               ((eq? bucket 'bss)
                                (if (> al (car max-bss-align-box)) (set-car! max-bss-align-box al))
                                (let* ((eff-al (if (< al 8) 8 al))
                                       (off (elf64-align-up bc eff-al)))
                                  (vector-set! sinfo-vec si (vector bucket off sz al))
                                  (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc gc stc (+ off sz))))
                               (else
                                (loop-s (+ si 1) tc rc tdc tbc iac fac rrc dc gc stc bc))))
                           (loop-o (+ oi 1) tc rc tdc tbc iac fac rrc dc gc stc bc))))
                   (vector t r td tb ia fa rr d g st b (car hexp-cur-box)))))
           (text-len (vector-ref bucket-sizes 0))
           (rodata-len (vector-ref bucket-sizes 1))
           (tdata-len (vector-ref bucket-sizes 2))
           (tbss-len (vector-ref bucket-sizes 3))
           (init-len (vector-ref bucket-sizes 4))
           (fini-len (vector-ref bucket-sizes 5))
           (relro-len (vector-ref bucket-sizes 6))
           (raw-data-len (vector-ref bucket-sizes 7))
           (globals-len (vector-ref bucket-sizes 8))
           (symtab-len (vector-ref bucket-sizes 9))
           (raw-bss-len (vector-ref bucket-sizes 10))
           (hexp-len (vector-ref bucket-sizes 11))
           (has-tls? (or (> tdata-len 0) (> tbss-len 0)))
           (tls-align (car max-tls-align-box))
           (tbss-start-in-tls (elf64-align-up tdata-len tls-align))
           (tls-memsz (if has-tls? (+ tbss-start-in-tls tbss-len) 0))
           ;; Pass 1: Global symbol resolution + SHN_COMMON collection
           (global-syms (make-symbol-map 8192))
           (global-order-box (cons '() '()))
           (common-names-box (cons '() '())))
        (let loop-g-o ((oi 0))
          (if (< oi obj-count)
              (let* ((obj (vector-ref parsed-vec oi))
                     (path (vector-ref obj 0))
                     (sym-vec (vector-ref obj 2))
                     (scount (vector-length sym-vec)))
                (let loop-g-s ((k 0))
                  (if (< k scount)
                      (let* ((sym (vector-ref sym-vec k))
                             (s-name (vector-ref sym 1))
                             (s-bind (vector-ref sym 2))
                             (s-type (vector-ref sym 3))
                             (s-shndx (vector-ref sym 4))
                             (s-val (vector-ref sym 5))
                             (s-sz (vector-ref sym 6))
                             (s-vis (%dyn-get-sym-vis sym)))
                        (if (and (> (string-length s-name) 0)
                                 (or (= s-bind 1) (= s-bind 2)))
                            (let ((cur (%dyn-map-get global-syms s-name)))
                              (cond
                                ((= s-shndx 65522) ;; SHN_COMMON
                                 (cond
                                   ((not cur)
                                    (set-car! common-names-box (cons s-name (car common-names-box)))
                                    (set-car! global-order-box (cons s-name (car global-order-box)))
                                    (symbol-map-set! global-syms s-name
                                                     (vector 'common s-bind s-type s-vis s-val s-sz oi k path)))
                                   ((eq? (vector-ref cur 0) 'common)
                                    (let ((new-al (if (> s-val (vector-ref cur 4)) s-val (vector-ref cur 4)))
                                          (new-sz (if (> s-sz (vector-ref cur 5)) s-sz (vector-ref cur 5)))
                                          (new-bind (if (or (= s-bind 1) (= (vector-ref cur 1) 1)) 1 2))
                                          (new-vis (if (> s-vis (vector-ref cur 3)) s-vis (vector-ref cur 3))))
                                      (symbol-map-set! global-syms s-name
                                                       (vector 'common new-bind s-type new-vis new-al new-sz oi k path))))))
                                ((= s-shndx 0) ;; SHN_UNDEF
                                 (if (not cur)
                                     (begin
                                       (set-car! global-order-box (cons s-name (car global-order-box)))
                                       (symbol-map-set! global-syms s-name
                                                        (vector 'undef s-bind s-type s-vis 0 s-sz oi k path)))))
                                ((= s-shndx 65521) ;; SHN_ABS
                                 (if (or (not cur)
                                         (eq? (vector-ref cur 0) 'undef)
                                         (eq? (vector-ref cur 0) 'common)
                                         (and (= s-bind 1) (= (vector-ref cur 1) 2)))
                                     (begin
                                       (if (not cur) (set-car! global-order-box (cons s-name (car global-order-box))))
                                       (symbol-map-set! global-syms s-name
                                                        (vector 'abs s-bind s-type s-vis s-val s-sz oi k path)))
                                     (if (and (= s-bind 1) (= (vector-ref cur 1) 1))
                                         (elf64-linker-error! "DYN-LNK-004"
                                                              (string-append "Duplicate strong global symbol `" s-name "`")
                                                              path))))
                                (else
                                 (let ((sinfo (vector-ref (vector-ref obj-buckets-vec oi) s-shndx)))
                                   (if sinfo
                                       (let* ((bucket (vector-ref sinfo 0))
                                              (boff (+ (vector-ref sinfo 1) s-val)))
                                         (if (or (not cur)
                                                 (eq? (vector-ref cur 0) 'undef)
                                                 (eq? (vector-ref cur 0) 'common)
                                                 (and (= s-bind 1) (= (vector-ref cur 1) 2)))
                                             (begin
                                               (if (not cur) (set-car! global-order-box (cons s-name (car global-order-box))))
                                               (symbol-map-set! global-syms s-name
                                                                (vector 'def s-bind s-type s-vis bucket boff s-sz oi k path)))
                                             (if (and (= s-bind 1) (= (vector-ref cur 1) 1))
                                                 (elf64-linker-error! "DYN-LNK-004"
                                                                      (string-append "Duplicate strong global symbol `" s-name "` in " path " and " (vector-ref cur (- (vector-length cur) 1)))
                                                                      path))))))))))
                        (loop-g-s (+ k 1)))))
                (loop-g-o (+ oi 1)))))
        ;; Assign SHN_COMMON symbols into .bss tail
        (let* ((bss-after-common
                (let loop-c ((cs (reverse (car common-names-box))) (cur raw-bss-len))
                  (if (null? cs)
                      cur
                      (let* ((nm (car cs))
                             (ent (%dyn-map-get global-syms nm))
                             (al (let ((a (vector-ref ent 4))) (if (< a 1) 1 a)))
                             (sz (vector-ref ent 5))
                             (off (elf64-align-up cur al)))
                        (if (> al (car max-bss-align-box)) (set-car! max-bss-align-box al))
                        (symbol-map-set! global-syms nm
                                         (vector 'def (vector-ref ent 1) (vector-ref ent 2) (vector-ref ent 3)
                                                 'bss off sz (vector-ref ent 6) (vector-ref ent 7) (vector-ref ent 8)))
                        (loop-c (cdr cs) (+ off sz))))))
               (bss-len bss-after-common)
               ;; Determine exported & interposable status for each global symbol
               (exported-map (make-symbol-map 1024))
               (interposable-map (make-symbol-map 1024))
               (undef-needed-map (make-symbol-map 1024))
               (dyn-undef-list-box (cons '() '()))
               (dyn-def-list-box (cons '() '()))
               (has-tls-gd-box (cons #f '()))
               (has-static-tls-box (cons #f '())))
          ;; Classify exported defined symbols
          (for-each (lambda (nm)
                      (let* ((ent (%dyn-map-get global-syms nm))
                             (kind (vector-ref ent 0))
                             (bind (vector-ref ent 1))
                             (vis (vector-ref ent 3)))
                        (cond
                          ((and (or (eq? kind 'def) (eq? kind 'abs))
                                (or (= vis 0) (= vis 3))
                                (elf64-version-script-match? vscript nm))
                           (symbol-map-set! exported-map nm #t)
                           (set-car! dyn-def-list-box (cons nm (car dyn-def-list-box)))
                           (if (= vis 0)
                               (symbol-map-set! interposable-map nm #t)))
                          ((eq? kind 'undef)
                           (symbol-map-set! interposable-map nm #t)))))
                    (car global-order-box))
          ;; Pre-scan ALL relocations in alloc sections to determine:
          ;;   - needed GOT slots (GOTPCREL / GOTPCRELX / REX_GOTPCRELX / GOTTPOFF / TLSGD)
          ;;   - needed PLT slots (PLT32 to undefined or interposable)
          ;;   - needed dynamic symbols (all actually referenced undefined symbols + all exported defined symbols)
          ;;   - dynamic reloc counts (.rela.dyn relative vs non-relative, .rela.plt)
          ;;   - Fail-Closed TEXTREL checks
          (let* ((got-map (make-symbol-map 1024))
                (got-entries-box (cons '() '()))
                (got-count-box (cons 0 '()))
                (plt-map (make-symbol-map 1024))
                (plt-entries-box (cons '() '()))
                (plt-count-box (cons 0 '()))
                (rel-dyn-count-box (cons 0 '()))
                (nonrel-dyn-count-box (cons 0 '()))
                (ensure-undef-dyn!
                 (lambda (nm)
                   (if (not (symbol-map-contains? undef-needed-map nm))
                       (begin
                         (symbol-map-set! undef-needed-map nm #t)
                         (set-car! dyn-undef-list-box (cons nm (car dyn-undef-list-box)))))))
                (alloc-got!
                 (lambda (key kind oi si s-bind s-name r-type)
                   (if (not (symbol-map-contains? got-map key))
                       (let ((slot (car got-count-box))
                             (nslots (if (eq? kind 'tlsgd) 2 1)))
                         (symbol-map-set! got-map key slot)
                         (set-car! got-entries-box (cons (vector key kind oi si s-bind s-name slot r-type) (car got-entries-box)))
                         (set-car! got-count-box (+ slot nslots)))))))
            (let scan-o ((oi 0))
              (if (< oi obj-count)
                  (let* ((obj (vector-ref parsed-vec oi))
                         (path (vector-ref obj 0))
                         (sym-vec (vector-ref obj 2))
                         (sinfo-vec (vector-ref obj-buckets-vec oi))
                         (scount (vector-length sym-vec))
                         (relocs (vector-ref obj 3)))
                    (let scan-r ((rs relocs))
                      (if (pair? rs)
                          (let* ((rel (car rs))
                                 (tsh (vector-ref rel 0))
                                 (tinfo (if (and (>= tsh 0) (< tsh (vector-length sinfo-vec)))
                                            (vector-ref sinfo-vec tsh)
                                            #f)))
                            (if tinfo
                                (let* ((tbucket (vector-ref tinfo 0))
                                       (writable? (memq tbucket '(data relro init_array fini_array proteus_globals proteus_hexp)))
                                       (r-type (vector-ref rel 3))
                                       (si (vector-ref rel 4))
                                       (sym (if (and (>= si 0) (< si scount)) (vector-ref sym-vec si) #f))
                                       (s-name (if sym (vector-ref sym 1) ""))
                                       (s-bind (if sym (vector-ref sym 2) 0))
                                       (s-type (if sym (vector-ref sym 3) 0))
                                       (s-shndx (if sym (vector-ref sym 4) 0))
                                       (is-global? (or (= s-bind 1) (= s-bind 2)))
                                       (gent (if (and is-global? (> (string-length s-name) 0))
                                                 (%dyn-map-get global-syms s-name)
                                                 #f))
                                       (is-undef? (and is-global? (or (not gent) (eq? (vector-ref gent 0) 'undef))))
                                       (is-abs? (if is-global?
                                                    (and gent (eq? (vector-ref gent 0) 'abs))
                                                    (= s-shndx 65521)))
                                       (is-interp? (and is-global? (symbol-map-contains? interposable-map s-name))))
                                  (cond
                                    ((= r-type 0) #t) ;; R_X86_64_NONE
                                    ((= r-type 2) ;; R_X86_64_PC32
                                     (if (or is-undef? is-interp?)
                                         (if (not writable?)
                                             (elf64-linker-error! "DYN-LNK-001"
                                                                  (string-append "TEXTREL forbidden for R_X86_64_PC32 to `" s-name "`")
                                                                  path)
                                             (begin
                                               (ensure-undef-dyn! s-name)
                                               (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 1))))))
                                    ((= r-type 4) ;; R_X86_64_PLT32
                                     (if (or is-undef? is-interp?)
                                         (begin
                                           (if is-undef? (ensure-undef-dyn! s-name))
                                           (if (not (symbol-map-contains? plt-map s-name))
                                               (begin
                                                 (symbol-map-set! plt-map s-name (car plt-count-box))
                                                 (set-car! plt-entries-box (cons s-name (car plt-entries-box)))
                                                 (set-car! plt-count-box (+ (car plt-count-box) 1)))))))
                                    ((or (= r-type 9) (= r-type 41) (= r-type 42)) ;; GOTPCREL / GOTPCRELX / REX_GOTPCRELX
                                     (let ((key (if is-global?
                                                    s-name
                                                    (string-append "__got_local#" (number->string oi) "#" (number->string si)))))
                                       (if (not (symbol-map-contains? got-map key))
                                           (begin
                                             (alloc-got! key 'got oi si s-bind s-name r-type)
                                             (cond
                                               ((or is-undef? is-interp?)
                                                (if is-undef? (ensure-undef-dyn! s-name))
                                                (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 1)))
                                               ((not is-abs?)
                                                (set-car! rel-dyn-count-box (+ (car rel-dyn-count-box) 1))))))))
                                    ((= r-type 1) ;; R_X86_64_64
                                     (if (not writable?)
                                         (elf64-linker-error! "DYN-LNK-001"
                                                              (string-append "TEXTREL forbidden for R_X86_64_64 in `" (vector-ref rel 1) "` for `" s-name "`")
                                                              path))
                                     (cond
                                       ((or is-undef? is-interp?)
                                        (if is-undef? (ensure-undef-dyn! s-name))
                                        (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 1)))
                                       ((not is-abs?)
                                        (set-car! rel-dyn-count-box (+ (car rel-dyn-count-box) 1)))))
                                    ((= r-type 24) ;; R_X86_64_PC64
                                     (if (or is-undef? is-interp?)
                                         (elf64-linker-error! "DYN-LNK-001"
                                                              (string-append "TEXTREL forbidden for R_X86_64_PC64 to `" s-name "`")
                                                              path)))
                                    ((= r-type 22) ;; R_X86_64_GOTTPOFF (Initial-Exec TLS)
                                     (if (not (or (= s-type 6) (and gent (= (vector-ref gent 2) 6))))
                                         (elf64-linker-error! "DYN-LNK-001"
                                                              (string-append "GOTTPOFF against non-TLS symbol `" s-name "`")
                                                              path))
                                     (set-car! has-static-tls-box #t)
                                     (let ((key (if is-global?
                                                    (string-append "__gottpoff_" s-name)
                                                    (string-append "__gottpoff_local#" (number->string oi) "#" (number->string si)))))
                                       (if (not (symbol-map-contains? got-map key))
                                           (begin
                                             (alloc-got! key 'gottpoff oi si s-bind s-name r-type)
                                             (if is-undef? (ensure-undef-dyn! s-name))
                                             (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 1))))))
                                    ((= r-type 19) ;; R_X86_64_TLSGD (General-Dynamic TLS)
                                     (if (not (or (= s-type 6) (and gent (= (vector-ref gent 2) 6))))
                                         (elf64-linker-error! "DYN-LNK-001"
                                                              (string-append "TLSGD against non-TLS symbol `" s-name "`")
                                                              path))
                                     (set-car! has-tls-gd-box #t)
                                     (let ((key (if is-global?
                                                    (string-append "__tlsgd_" s-name)
                                                    (string-append "__tlsgd_local#" (number->string oi) "#" (number->string si)))))
                                       (if (not (symbol-map-contains? got-map key))
                                           (begin
                                             (alloc-got! key 'tlsgd oi si s-bind s-name r-type)
                                             (cond
                                               ((or is-undef? is-interp?)
                                                (if is-undef? (ensure-undef-dyn! s-name))
                                                (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 2)))
                                               (else
                                                (set-car! nonrel-dyn-count-box (+ (car nonrel-dyn-count-box) 1))))))))
                                    (else
                                     (elf64-linker-error! "DYN-LNK-001"
                                                          (string-append "Unsupported relocation type " (number->string r-type)
                                                                         " in shared library for `" s-name "` (TEXTREL/non-PIC forbidden)")
                                                          path)))))
                            (scan-r (cdr rs)))))
                    (scan-o (+ oi 1)))))
            ;; Build final DT_NEEDED list (auto-add ld-linux-x86-64.so.2 if __tls_get_addr is imported)
            (let* ((needed-list
                    (%dyn-dedup-strings
                     (if (and (car has-tls-gd-box)
                              (symbol-map-contains? undef-needed-map "__tls_get_addr")
                              (not (member "ld-linux-x86-64.so.2" raw-needed)))
                         (append raw-needed '("ld-linux-x86-64.so.2"))
                         raw-needed)))
                   ;; Partition .dynsym: [0]=null, [1..symoffset-1]=undef sorted, [symoffset..]=def sorted by (gnu_hash % nbuckets, name)
                   (undef-sorted (%dyn-merge-sort (car dyn-undef-list-box) %dyn-string<?))
                   (n-undef (length undef-sorted))
                   (symoffset (+ 1 n-undef))
                   (def-raw (car dyn-def-list-box))
                   (n-def (length def-raw))
                   (nbuckets (if (= n-def 0) 1 n-def))
                   (def-hashed (map (lambda (nm)
                                      (let ((h (%dyn-gnu-hash nm)))
                                        (vector nm h (modulo h nbuckets) (%dyn-map-get global-syms nm))))
                                    def-raw))
                   (def-sorted (%dyn-merge-sort
                                def-hashed
                                (lambda (a b)
                                  (let ((ba (vector-ref a 2))
                                        (bb (vector-ref b 2)))
                                    (if (= ba bb)
                                        (%dyn-string<? (vector-ref a 0) (vector-ref b 0))
                                        (< ba bb))))))
                   (all-dynsym-names (cons "" (append undef-sorted (map (lambda (x) (vector-ref x 0)) def-sorted))))
                   (n-dynsym (length all-dynsym-names))
                   (dynsym-idx-map (make-symbol-map 1024))
                   (_fill-didx (let loop ((xs all-dynsym-names) (i 0))
                                 (if (pair? xs)
                                     (begin
                                       (if (> i 0) (symbol-map-set! dynsym-idx-map (car xs) i))
                                       (loop (cdr xs) (+ i 1))))))
                   ;; Build .dynstr strings
                   (dynstr-all (append (cdr all-dynsym-names)
                                       (append needed-list
                                               (append (if soname (list soname) '())
                                                       (if rpath-str (list rpath-str) '())))))
                   (dynstr-res (%dyn-build-strtab dynstr-all))
                   (dynstr-bv (car dynstr-res))
                   (dynstr-map (cdr dynstr-res))
                   (gnu-hash-bv (%dyn-build-gnu-hash def-sorted nbuckets symoffset))
                   (sysv-hash-bv (%dyn-build-sysv-hash all-dynsym-names))
                   ;; Table sizes
                   (dynsym-len (* n-dynsym 24))
                   (rela-dyn-count (+ (car rel-dyn-count-box) (car nonrel-dyn-count-box)))
                   (rela-dyn-len (* rela-dyn-count 24))
                   (plt-entries (reverse (car plt-entries-box)))
                   (n-plt (car plt-count-box))
                   (rela-plt-len (* n-plt 24))
                   (plt-len (* n-plt 16))
                   (n-got-slots (car got-count-box))
                   (got-len (* n-got-slots 8))
                   (got-plt-len (if (> n-plt 0) (* (+ 3 n-plt) 8) 0))
                   ;; .dynamic entry count:
                   ;;   needed + soname? + runpath? + init_array(2)? + fini_array(2)?
                   ;;   + HASH + GNU_HASH + STRTAB + SYMTAB + STRSZ + SYMENT (6)
                   ;;   + RELA + RELASZ + RELAENT + (RELACOUNT?) (4)
                   ;;   + (PLTGOT + JMPREL + PLTRELSZ + PLTREL)? (4)
                   ;;   + FLAGS + FLAGS_1 + NULL (3)
                   (n-dyn-tags (+ (+ (+ (length needed-list) (if soname 1 0))
                                     (+ (if rpath-str 1 0) (if (> init-len 0) 2 0)))
                                  (+ (+ (if (> fini-len 0) 2 0) (if (> rela-dyn-len 0) 4 0))
                                     (+ (if (> n-plt 0) 4 0) 9))))
                   (dynamic-len (* n-dyn-tags 16))
                   ;; Program headers: 4 PT_LOAD + PT_DYNAMIC + PT_TLS? + PT_GNU_STACK + PT_GNU_RELRO
                   (phnum (if has-tls? 8 7))
                   (hdrs-end (+ 64 (* phnum 56)))
                   ;; -----------------------------------------------------
                   ;; Segment 0 (PT_LOAD PF_R, vaddr = 0, file_off = 0)
                   ;; -----------------------------------------------------
                   (hash-off (elf64-align-up hdrs-end 8))
                   (gnu-hash-off (elf64-align-up (+ hash-off (bytevector-length sysv-hash-bv)) 8))
                   (dynsym-off (elf64-align-up (+ gnu-hash-off (bytevector-length gnu-hash-bv)) 8))
                   (dynstr-off (elf64-align-up (+ dynsym-off dynsym-len) 1))
                   (rela-dyn-off (elf64-align-up (+ dynstr-off (bytevector-length dynstr-bv)) 8))
                   (rela-plt-off (elf64-align-up (+ rela-dyn-off rela-dyn-len) 8))
                   (rodata-off (elf64-align-up (+ rela-plt-off rela-plt-len) 16))
                   (psymtab-off (elf64-align-up (+ rodata-off rodata-len) 8))
                   (seg0-filesz (+ psymtab-off symtab-len))
                   ;; -----------------------------------------------------
                   ;; Segment 1 (PT_LOAD PF_R|PF_X)
                   ;; -----------------------------------------------------
                   (seg1-off (elf64-align-up seg0-filesz *elf64-dyn-page-size*))
                   (seg1-vaddr seg1-off)
                   (plt-off seg1-off)
                   (plt-vaddr seg1-vaddr)
                   (text-off (elf64-align-up (+ plt-off plt-len) 16))
                   (text-vaddr text-off)
                   (seg1-filesz (- (+ text-off text-len) seg1-off))
                   ;; -----------------------------------------------------
                   ;; Segment 2 (PT_LOAD PF_R|PF_W, covered by PT_GNU_RELRO)
                   ;; -----------------------------------------------------
                   (seg2-off (elf64-align-up (+ seg1-off seg1-filesz) *elf64-dyn-page-size*))
                   (seg2-vaddr seg2-off)
                   (tdata-off (if has-tls? (elf64-align-up seg2-off tls-align) seg2-off))
                   (tdata-vaddr tdata-off)
                   (init-off (elf64-align-up (+ tdata-off tdata-len) 8))
                   (init-vaddr init-off)
                   (fini-off (elf64-align-up (+ init-off init-len) 8))
                   (fini-vaddr fini-off)
                   (relro-off (elf64-align-up (+ fini-off fini-len) 16))
                   (relro-vaddr relro-off)
                   (dynamic-off (elf64-align-up (+ relro-off relro-len) 8))
                   (dynamic-vaddr dynamic-off)
                   (got-off (elf64-align-up (+ dynamic-off dynamic-len) 8))
                   (got-vaddr got-off)
                   (got-plt-off (elf64-align-up (+ got-off got-len) 8))
                   (got-plt-vaddr got-plt-off)
                   (seg2-end (+ got-plt-off got-plt-len))
                   (seg2-filesz (- seg2-end seg2-off))
                   (seg2-relro-memsz (elf64-align-up seg2-filesz *elf64-dyn-page-size*))
                   ;; -----------------------------------------------------
                   ;; Segment 3 (PT_LOAD PF_R|PF_W, writable .data/.bss)
                   ;; Strictly on a SEPARATE page from PT_GNU_RELRO!
                   ;; -----------------------------------------------------
                   (seg3-off (elf64-align-up seg2-end *elf64-dyn-page-size*))
                   (seg3-vaddr seg3-off)
                   (data-off seg3-off)
                   (data-vaddr seg3-vaddr)
                   (globals-off (elf64-align-up (+ data-off raw-data-len) 8))
                   (globals-vaddr globals-off)
                   (hexp-off (elf64-align-up (+ globals-off globals-len) 8))
                   (hexp-vaddr hexp-off)
                   (seg3-filesz (- (+ hexp-off hexp-len) seg3-off))
                   (bss-align (car max-bss-align-box))
                   (bss-vaddr (elf64-align-up (+ seg3-vaddr seg3-filesz) bss-align))
                   (seg3-memsz (- (+ bss-vaddr bss-len) seg3-vaddr))
                   ;; Section Header Table after all segment bytes
                   ;; Sections:
                   ;;  0: NULL
                   ;;  1: .hash
                   ;;  2: .gnu.hash
                   ;;  3: .dynsym
                   ;;  4: .dynstr
                   ;;  5: .rela.dyn
                   ;;  6: .rela.plt
                   ;;  7: .rodata
                   ;;  8: .plt
                   ;;  9: .text
                   ;; 10: .tdata (always slot 10 if has-tls? else empty)
                   ;; 11: .tbss
                   ;; 12: .init_array
                   ;; 13: .fini_array
                   ;; 14: .data.rel.ro
                   ;; 15: .dynamic
                   ;; 16: .got
                   ;; 17: .got.plt
                   ;; 18: .data
                   ;; 19: .bss
                   ;; 20: .shstrtab
                   (shstr-names '("" ".hash" ".gnu.hash" ".dynsym" ".dynstr" ".rela.dyn" ".rela.plt"
                                  ".rodata" ".plt" ".text" ".tdata" ".tbss" ".init_array" ".fini_array"
                                  ".data.rel.ro" ".dynamic" ".got" ".got.plt" ".data" ".bss" ".shstrtab"))
                   (shstr-res (%dyn-build-strtab shstr-names))
                   (shstr-bv (car shstr-res))
                   (shstr-map (cdr shstr-res))
                   (shstr-off (elf64-align-up (+ seg3-off seg3-filesz) 1))
                   (shoff (elf64-align-up (+ shstr-off (bytevector-length shstr-bv)) 8))
                   (shnum (length shstr-names))
                   (total-size (+ shoff (* shnum 64))))
              (if (> total-size *elf64-dyn-max-output*)
                  (elf64-linker-error! "DYN-LNK-003"
                                       (string-append "Output .so exceeds 256 MiB limit: " (number->string total-size))
                                       ""))
              (let ((out-bv (make-bytevector total-size 0))
                    (bucket-vaddr
                     (lambda (b)
                       (cond
                         ((eq? b 'text) text-vaddr)
                         ((eq? b 'rodata) rodata-off)
                         ((eq? b 'tdata) 0)
                         ((eq? b 'tbss) tbss-start-in-tls)
                         ((eq? b 'init_array) init-vaddr)
                         ((eq? b 'fini_array) fini-vaddr)
                         ((eq? b 'relro) relro-vaddr)
                         ((eq? b 'data) data-vaddr)
                         ((eq? b 'proteus_globals) globals-vaddr)
                         ((eq? b 'proteus_symtab) psymtab-off)
                         ((eq? b 'proteus_hexp) hexp-vaddr)
                         ((eq? b 'bss) bss-vaddr)
                         (else 0))))
                    (bucket-foff
                     (lambda (b)
                       (cond
                         ((eq? b 'text) text-off)
                         ((eq? b 'rodata) rodata-off)
                         ((eq? b 'tdata) tdata-off)
                         ((eq? b 'tbss) #f)
                         ((eq? b 'init_array) init-off)
                         ((eq? b 'fini_array) fini-off)
                         ((eq? b 'relro) relro-off)
                         ((eq? b 'data) data-off)
                         ((eq? b 'proteus_globals) globals-off)
                         ((eq? b 'proteus_symtab) psymtab-off)
                         ((eq? b 'proteus_hexp) hexp-off)
                         ((eq? b 'bss) #f)
                         (else #f))))
                    (bucket-shndx
                     (lambda (b)
                       (cond
                         ((eq? b 'text) 9)
                         ((eq? b 'rodata) 7)
                         ((eq? b 'tdata) 10)
                         ((eq? b 'tbss) 11)
                         ((eq? b 'init_array) 12)
                         ((eq? b 'fini_array) 13)
                         ((eq? b 'relro) 14)
                         ((eq? b 'data) 18)
                         ((eq? b 'proteus_globals) 18)
                         ((eq? b 'proteus_symtab) 7)
                         ((eq? b 'proteus_hexp) 18)
                         ((eq? b 'bss) 19)
                         (else 9)))))
                ;; 1. Copy section bytes into output image
                (let copy-o ((oi 0))
                  (if (< oi obj-count)
                      (let* ((obj (vector-ref parsed-vec oi))
                             (sec-vec (vector-ref obj 1))
                             (sinfo-vec (vector-ref obj-buckets-vec oi))
                             (scount (vector-length sec-vec)))
                        (let copy-s ((si 0))
                          (if (< si scount)
                              (let ((sinfo (vector-ref sinfo-vec si)))
                                (if sinfo
                                    (let* ((b (vector-ref sinfo 0))
                                           (boff (vector-ref sinfo 1))
                                           (sz (vector-ref sinfo 2))
                                           (foff-base (bucket-foff b)))
                                      (if (and foff-base (> sz 0))
                                          (let ((sdata (vector-ref (vector-ref sec-vec si) 8)))
                                            (%dyn-copy-bv! out-bv (+ foff-base boff) sdata 0 sz)))))
                                (copy-s (+ si 1)))))
                        (copy-o (+ oi 1)))))
                ;; 2. Copy .hash, .gnu.hash, .dynstr, .shstrtab
                (%dyn-copy-bv! out-bv hash-off sysv-hash-bv 0 (bytevector-length sysv-hash-bv))
                (%dyn-copy-bv! out-bv gnu-hash-off gnu-hash-bv 0 (bytevector-length gnu-hash-bv))
                (%dyn-copy-bv! out-bv dynstr-off dynstr-bv 0 (bytevector-length dynstr-bv))
                (%dyn-copy-bv! out-bv shstr-off shstr-bv 0 (bytevector-length shstr-bv))
                ;; 3. Emit .dynsym
                (let emit-undef ((us undef-sorted) (idx 1))
                  (if (pair? us)
                      (let* ((nm (car us))
                             (gent (%dyn-map-get global-syms nm))
                             (s-bind (if gent (vector-ref gent 1) 1))
                             (s-type (if gent (vector-ref gent 2) 0))
                             (off (+ dynsym-off (* idx 24)))
                             (st-info (+ (* s-bind 16) s-type)))
                        (elf64-set-u32-le! out-bv off (%dyn-map-get dynstr-map nm))
                        (elf64-set-u8! out-bv (+ off 4) st-info)
                        (elf64-set-u8! out-bv (+ off 5) 0)
                        (elf64-set-u16-le! out-bv (+ off 6) 0) ;; SHN_UNDEF
                        (elf64-set-u64-le! out-bv (+ off 8) 0)
                        (elf64-set-u64-le! out-bv (+ off 16) 0)
                        (emit-undef (cdr us) (+ idx 1)))))
                (let emit-def ((ds def-sorted) (idx symoffset))
                  (if (pair? ds)
                      (let* ((item (car ds))
                             (nm (vector-ref item 0))
                             (ent (vector-ref item 3))
                             (kind (vector-ref ent 0))
                             (s-bind (vector-ref ent 1))
                             (s-type (vector-ref ent 2))
                             (s-vis (vector-ref ent 3))
                             (off (+ dynsym-off (* idx 24)))
                             (st-info (+ (* s-bind 16) s-type))
                             (st-shndx (if (eq? kind 'abs)
                                           65521
                                           (bucket-shndx (vector-ref ent 4))))
                             (st-val (if (eq? kind 'abs)
                                         (vector-ref ent 4)
                                         (+ (bucket-vaddr (vector-ref ent 4)) (vector-ref ent 5))))
                             (st-sz (if (eq? kind 'abs) (vector-ref ent 5) (vector-ref ent 6))))
                        (elf64-set-u32-le! out-bv off (%dyn-map-get dynstr-map nm))
                        (elf64-set-u8! out-bv (+ off 4) st-info)
                        (elf64-set-u8! out-bv (+ off 5) s-vis)
                        (elf64-set-u16-le! out-bv (+ off 6) st-shndx)
                        (elf64-set-u64-le! out-bv (+ off 8) st-val)
                        (elf64-set-u64-le! out-bv (+ off 16) st-sz)
                        (emit-def (cdr ds) (+ idx 1)))))
                ;; 4. Emit .plt stubs and .rela.plt (R_X86_64_JUMP_SLOT = 7)
                (if (> n-plt 0)
                    (begin
                      (elf64-set-u64-le! out-bv got-plt-off dynamic-vaddr)
                      (let loop-plt ((ps plt-entries) (pi 0))
                        (if (pair? ps)
                            (let* ((nm (car ps))
                                   (didx (%dyn-map-get dynsym-idx-map nm))
                                   (stub-off (+ plt-off (* pi 16)))
                                   (stub-va (+ plt-vaddr (* pi 16)))
                                   (gp-va (+ got-plt-vaddr (* (+ 3 pi) 8)))
                                   (disp (- gp-va (+ stub-va 10)))
                                   (roff (+ rela-plt-off (* pi 24))))
                              (%dyn-check-s32! disp nm)
                              ;; endbr64
                              (elf64-set-u8! out-bv stub-off 243)
                              (elf64-set-u8! out-bv (+ stub-off 1) 15)
                              (elf64-set-u8! out-bv (+ stub-off 2) 30)
                              (elf64-set-u8! out-bv (+ stub-off 3) 250)
                              ;; jmp qword ptr [rip + disp32]
                              (elf64-set-u8! out-bv (+ stub-off 4) 255)
                              (elf64-set-u8! out-bv (+ stub-off 5) 37)
                              (elf64-set-u32-le! out-bv (+ stub-off 6) disp)
                              ;; 6-byte NOP padding
                              (let np ((k 10))
                                (if (< k 16) (begin (elf64-set-u8! out-bv (+ stub-off k) 144) (np (+ k 1)))))
                              ;; R_X86_64_JUMP_SLOT
                              (elf64-set-u64-le! out-bv roff gp-va)
                              (%dyn-set-u64-split! out-bv (+ roff 8) 7 didx)
                              (elf64-set-u64-le! out-bv (+ roff 16) 0)
                              (loop-plt (cdr ps) (+ pi 1)))))))
                ;; 5. Emit GOT entries + apply all relocations (collect RELATIVE first!)
                (let* ((rel-dyn-box (cons '() '()))
                      (nonrel-dyn-box (cons '() '()))
                      (got-emitted (make-symbol-map 1024))
                      (resolve-sym
                       (lambda (oi si)
                         ;; Returns (vector kind value is-interp? is-abs? s-name s-type)
                         ;; kind: 'undef | 'abs | 'addr | 'tls
                         (let* ((obj (vector-ref parsed-vec oi))
                                (sym-vec (vector-ref obj 2))
                                (sinfo-vec (vector-ref obj-buckets-vec oi))
                                (sym (vector-ref sym-vec si))
                                (s-name (vector-ref sym 1))
                                (s-bind (vector-ref sym 2))
                                (s-type (vector-ref sym 3))
                                (s-shndx (vector-ref sym 4))
                                (s-val (vector-ref sym 5))
                                (is-global? (or (= s-bind 1) (= s-bind 2))))
                           (if (and is-global? (> (string-length s-name) 0))
                               (let ((gent (%dyn-map-get global-syms s-name)))
                                 (cond
                                   ((or (not gent) (eq? (vector-ref gent 0) 'undef))
                                    (vector 'undef 0 #t #f s-name s-type))
                                   ((eq? (vector-ref gent 0) 'abs)
                                    (vector 'abs (vector-ref gent 4) (symbol-map-contains? interposable-map s-name) #t s-name (vector-ref gent 2)))
                                   (else
                                    (let* ((b (vector-ref gent 4))
                                           (va (+ (bucket-vaddr b) (vector-ref gent 5)))
                                           (is-tls? (or (eq? b 'tdata) (eq? b 'tbss) (= (vector-ref gent 2) 6))))
                                      (vector (if is-tls? 'tls 'addr) va
                                              (symbol-map-contains? interposable-map s-name)
                                              #f s-name (vector-ref gent 2))))))
                               (cond
                                 ((= s-shndx 65521)
                                  (vector 'abs s-val #f #t s-name s-type))
                                 ((and (>= s-shndx 0) (< s-shndx (vector-length sinfo-vec)))
                                  (let ((sinfo (vector-ref sinfo-vec s-shndx)))
                                    (if (not sinfo)
                                        (vector 'undef 0 #f #f s-name s-type)
                                        (let* ((b (vector-ref sinfo 0))
                                               (va (+ (bucket-vaddr b) (+ (vector-ref sinfo 1) s-val)))
                                               (is-tls? (or (eq? b 'tdata) (eq? b 'tbss) (= s-type 6))))
                                          (vector (if is-tls? 'tls 'addr) va #f #f s-name s-type)))))
                                 (else
                                  (vector 'undef 0 #f #f s-name s-type)))))))
                      (add-rel! (lambda (r-off r-type r-sym r-add)
                                  (if (= r-type 8)
                                      (set-car! rel-dyn-box (cons (vector r-off r-type r-sym r-add) (car rel-dyn-box)))
                                      (set-car! nonrel-dyn-box (cons (vector r-off r-type r-sym r-add) (car nonrel-dyn-box)))))))
                  ;; Emit GOT slots once per unique key
                  (for-each (lambda (ge)
                              (let* ((key (vector-ref ge 0))
                                     (kind (vector-ref ge 1))
                                     (oi (vector-ref ge 2))
                                     (si (vector-ref ge 3))
                                     (slot (vector-ref ge 6))
                                     (g-off (+ got-off (* slot 8)))
                                     (g-va (+ got-vaddr (* slot 8))))
                                (if (not (symbol-map-contains? got-emitted key))
                                    (let* ((rsym (resolve-sym oi si))
                                           (skind (vector-ref rsym 0))
                                           (sval (vector-ref rsym 1))
                                           (is-interp? (vector-ref rsym 2))
                                           (is-abs? (vector-ref rsym 3))
                                           (sname (vector-ref rsym 4)))
                                      (symbol-map-set! got-emitted key #t)
                                      (cond
                                        ((eq? kind 'got)
                                         (cond
                                           ((or (eq? skind 'undef) is-interp?)
                                            (add-rel! g-va 6 (%dyn-map-get dynsym-idx-map sname) 0)) ;; R_X86_64_GLOB_DAT
                                           (is-abs?
                                            (elf64-set-u64-le! out-bv g-off sval))
                                           (else
                                            (elf64-set-u64-le! out-bv g-off sval)
                                            (add-rel! g-va 8 0 sval)))) ;; R_X86_64_RELATIVE
                                        ((eq? kind 'gottpoff)
                                         (if (or (eq? skind 'undef) is-interp?)
                                             (add-rel! g-va 18 (%dyn-map-get dynsym-idx-map sname) 0) ;; R_X86_64_TPOFF64
                                             (add-rel! g-va 18 0 sval)))
                                        ((eq? kind 'tlsgd)
                                         (if (or (eq? skind 'undef) is-interp?)
                                             (let ((didx (%dyn-map-get dynsym-idx-map sname)))
                                               (add-rel! g-va 16 didx 0)            ;; R_X86_64_DTPMOD64
                                               (add-rel! (+ g-va 8) 17 didx 0))     ;; R_X86_64_DTPOFF64
                                             (begin
                                               (add-rel! g-va 16 0 0)               ;; R_X86_64_DTPMOD64 (local)
                                               (elf64-set-u64-le! out-bv (+ g-off 8) sval)))))))))
                            (reverse (car got-entries-box)))
                  ;; Patch every relocation site in alloc sections
                  (let apply-o ((oi 0))
                    (if (< oi obj-count)
                        (let* ((obj (vector-ref parsed-vec oi))
                               (path (vector-ref obj 0))
                               (sym-vec (vector-ref obj 2))
                               (sinfo-vec (vector-ref obj-buckets-vec oi))
                               (scount (vector-length sym-vec))
                               (relocs (vector-ref obj 3)))
                          (let apply-r ((rs relocs))
                            (if (pair? rs)
                                (let* ((rel (car rs))
                                       (tsh (vector-ref rel 0))
                                       (tinfo (if (and (>= tsh 0) (< tsh (vector-length sinfo-vec)))
                                                  (vector-ref sinfo-vec tsh)
                                                  #f)))
                                  (if tinfo
                                      (let* ((tb (vector-ref tinfo 0))
                                             (tfoff (bucket-foff tb))
                                             (tbase-va (bucket-vaddr tb))
                                             (tbase-off (vector-ref tinfo 1))
                                             (r-off (vector-ref rel 2))
                                             (r-type (vector-ref rel 3))
                                             (si (vector-ref rel 4))
                                             (r-add (vector-ref rel 5))
                                             (p-foff (+ (+ tfoff tbase-off) r-off))
                                             (p-va (+ (+ tbase-va tbase-off) r-off))
                                             (sym (if (and (>= si 0) (< si scount)) (vector-ref sym-vec si) #f))
                                             (s-name (if sym (vector-ref sym 1) ""))
                                             (s-bind (if sym (vector-ref sym 2) 0))
                                             (is-global? (or (= s-bind 1) (= s-bind 2)))
                                             (rsym (resolve-sym oi si))
                                             (skind (vector-ref rsym 0))
                                             (sval (vector-ref rsym 1))
                                             (is-interp? (vector-ref rsym 2))
                                             (is-abs? (vector-ref rsym 3)))
                                        (cond
                                          ((= r-type 0) #t)
                                          ((= r-type 2) ;; R_X86_64_PC32
                                           (if (or (eq? skind 'undef) is-interp?)
                                               (add-rel! p-va 2 (%dyn-map-get dynsym-idx-map s-name) r-add)
                                               (let ((val (- (+ sval r-add) p-va)))
                                                 (%dyn-check-s32! val s-name)
                                                 (elf64-set-u32-le! out-bv p-foff val))))
                                          ((= r-type 4) ;; R_X86_64_PLT32
                                           (let* ((target-va (if (or (eq? skind 'undef) is-interp?)
                                                                 (+ plt-vaddr (* (%dyn-map-get plt-map s-name) 16))
                                                                 sval))
                                                  (val (- (+ target-va r-add) p-va)))
                                             (%dyn-check-s32! val s-name)
                                             (elf64-set-u32-le! out-bv p-foff val)))
                                          ((or (= r-type 9) (= r-type 41) (= r-type 42)) ;; GOTPCREL*
                                           (let* ((key (if is-global? s-name (string-append "__got_local#" (number->string oi) "#" (number->string si))))
                                                  (slot (%dyn-map-get got-map key))
                                                  (g-va (+ got-vaddr (* slot 8)))
                                                  (val (- (+ g-va r-add) p-va)))
                                             (%dyn-check-s32! val s-name)
                                             (elf64-set-u32-le! out-bv p-foff val)))
                                          ((= r-type 1) ;; R_X86_64_64 (writable only, verified above)
                                           (cond
                                             ((or (eq? skind 'undef) is-interp?)
                                              (add-rel! p-va 1 (%dyn-map-get dynsym-idx-map s-name) r-add))
                                             (is-abs?
                                              (elf64-set-u64-le! out-bv p-foff (+ sval r-add)))
                                             (else
                                              (elf64-set-u64-le! out-bv p-foff (+ sval r-add))
                                              (add-rel! p-va 8 0 (+ sval r-add))))) ;; R_X86_64_RELATIVE
                                          ((= r-type 24) ;; R_X86_64_PC64
                                           (elf64-set-s64-le! out-bv p-foff (- (+ sval r-add) p-va)))
                                          ((= r-type 22) ;; R_X86_64_GOTTPOFF
                                           (let* ((key (if is-global?
                                                           (string-append "__gottpoff_" s-name)
                                                           (string-append "__gottpoff_local#" (number->string oi) "#" (number->string si))))
                                                  (slot (%dyn-map-get got-map key))
                                                  (g-va (+ got-vaddr (* slot 8)))
                                                  (val (- (+ g-va r-add) p-va)))
                                             (%dyn-check-s32! val s-name)
                                             (elf64-set-u32-le! out-bv p-foff val)))
                                          ((= r-type 19) ;; R_X86_64_TLSGD
                                           (let* ((key (if is-global?
                                                           (string-append "__tlsgd_" s-name)
                                                           (string-append "__tlsgd_local#" (number->string oi) "#" (number->string si))))
                                                  (slot (%dyn-map-get got-map key))
                                                  (g-va (+ got-vaddr (* slot 8)))
                                                  (val (- (+ g-va r-add) p-va)))
                                             (%dyn-check-s32! val s-name)
                                             (elf64-set-u32-le! out-bv p-foff val))))))
                                  (apply-r (cdr rs)))))
                          (apply-o (+ oi 1)))))
                  ;; Write .rela.dyn STRICTLY ordered: ALL R_X86_64_RELATIVE FIRST!
                  (let* ((rel-entries (reverse (car rel-dyn-box)))
                         (nonrel-entries (reverse (car nonrel-dyn-box)))
                         (rel-count (length rel-entries))
                         (all-rela (append rel-entries nonrel-entries)))
                    (let wr-rela ((xs all-rela) (ri 0))
                      (if (pair? xs)
                          (let* ((re (car xs))
                                 (off (+ rela-dyn-off (* ri 24))))
                            (elf64-set-u64-le! out-bv off (vector-ref re 0))
                            (%dyn-set-u64-split! out-bv (+ off 8) (vector-ref re 1) (vector-ref re 2))
                            (elf64-set-s64-le! out-bv (+ off 16) (vector-ref re 3))
                            (wr-rela (cdr xs) (+ ri 1)))))
                    ;; 6. Emit .dynamic (Full RELRO: DF_BIND_NOW | DF_1_NOW)
                    (let ((dcur (cons dynamic-off '())))
                      (let ((emit-dt! (lambda (tag val)
                                        (let ((p (car dcur)))
                                          (elf64-set-u64-le! out-bv p tag)
                                          (elf64-set-u64-le! out-bv (+ p 8) val)
                                          (set-car! dcur (+ p 16))))))
                        (for-each (lambda (lib) (emit-dt! 1 (%dyn-map-get dynstr-map lib))) needed-list) ;; DT_NEEDED
                        (if soname (emit-dt! 14 (%dyn-map-get dynstr-map soname)))                       ;; DT_SONAME
                        (if rpath-str (emit-dt! 29 (%dyn-map-get dynstr-map rpath-str)))                 ;; DT_RUNPATH
                        (if (> init-len 0)
                            (begin (emit-dt! 25 init-vaddr) (emit-dt! 27 init-len)))                       ;; DT_INIT_ARRAY/SZ
                        (if (> fini-len 0)
                            (begin (emit-dt! 26 fini-vaddr) (emit-dt! 28 fini-len)))                       ;; DT_FINI_ARRAY/SZ
                        (emit-dt! 4 hash-off)                                                              ;; DT_HASH
                        (emit-dt! 1879047925 gnu-hash-off)                                                 ;; DT_GNU_HASH (0x6ffffef5)
                        (emit-dt! 5 dynstr-off)                                                            ;; DT_STRTAB
                        (emit-dt! 6 dynsym-off)                                                            ;; DT_SYMTAB
                        (emit-dt! 10 (bytevector-length dynstr-bv))                                        ;; DT_STRSZ
                        (emit-dt! 11 24)                                                                   ;; DT_SYMENT
                        (if (> rela-dyn-len 0)
                            (begin
                              (emit-dt! 7 rela-dyn-off)                                                    ;; DT_RELA
                              (emit-dt! 8 (* (length all-rela) 24))                                        ;; DT_RELASZ
                              (emit-dt! 9 24)                                                              ;; DT_RELAENT
                              (emit-dt! 1879048185 rel-count)))                                            ;; DT_RELACOUNT (0x6ffffff9)
                        (if (> n-plt 0)
                            (begin
                              (emit-dt! 3 got-plt-vaddr)                                                   ;; DT_PLTGOT
                              (emit-dt! 23 rela-plt-off)                                                   ;; DT_JMPREL
                              (emit-dt! 2 rela-plt-len)                                                    ;; DT_PLTRELSZ
                              (emit-dt! 20 7)))                                                            ;; DT_PLTREL (RELA)
                        ;; DT_FLAGS: DF_BIND_NOW (8) [+ DF_STATIC_TLS (16) only when GOTTPOFF used]
                        (emit-dt! 30 (+ 8 (if (car has-static-tls-box) 16 0)))
                        ;; DT_FLAGS_1 (0x6ffffffb): DF_1_NOW (1)
                        (emit-dt! 1879048187 1)
                        (emit-dt! 0 0)))))                                                                 ;; DT_NULL
                ;; 7. ELF64 Header (ET_DYN = 3, EM_X86_64 = 62)
                (elf64-set-u8! out-bv 0 127)
                (elf64-set-u8! out-bv 1 69)
                (elf64-set-u8! out-bv 2 76)
                (elf64-set-u8! out-bv 3 70)
                (elf64-set-u8! out-bv 4 2)    ;; ELFCLASS64
                (elf64-set-u8! out-bv 5 1)    ;; ELFDATA2LSB
                (elf64-set-u8! out-bv 6 1)    ;; EV_CURRENT
                (elf64-set-u16-le! out-bv 16 3)   ;; ET_DYN
                (elf64-set-u16-le! out-bv 18 62)  ;; EM_X86_64
                (elf64-set-u32-le! out-bv 20 1)   ;; EV_CURRENT
                (elf64-set-u64-le! out-bv 24 0)   ;; e_entry
                (elf64-set-u64-le! out-bv 32 64)  ;; e_phoff
                (elf64-set-u64-le! out-bv 40 shoff)
                (elf64-set-u16-le! out-bv 52 64)  ;; e_ehsize
                (elf64-set-u16-le! out-bv 54 56)  ;; e_phentsize
                (elf64-set-u16-le! out-bv 56 phnum)
                (elf64-set-u16-le! out-bv 58 64)  ;; e_shentsize
                (elf64-set-u16-le! out-bv 60 shnum)
                (elf64-set-u16-le! out-bv 62 (- shnum 1)) ;; e_shstrndx
                ;; 8. Program Headers
                (let ((pcur (cons 64 '())))
                  (let ((emit-ph! (lambda (ptype pflags poff pva pfilesz pmemsz palign)
                                    (let ((p (car pcur)))
                                      (elf64-write-phdr-base! out-bv p ptype pflags poff pva)
                                      (elf64-write-phdr-sizes! out-bv p pfilesz pmemsz palign)
                                      (set-car! pcur (+ p 56))))))
                    ;; PT_LOAD[0] (R)
                    (emit-ph! 1 4 0 0 seg0-filesz seg0-filesz *elf64-dyn-page-size*)
                    ;; PT_LOAD[1] (R E)
                    (emit-ph! 1 5 seg1-off seg1-vaddr seg1-filesz seg1-filesz *elf64-dyn-page-size*)
                    ;; PT_LOAD[2] (R W, Full RELRO)
                    (emit-ph! 1 6 seg2-off seg2-vaddr seg2-filesz seg2-filesz *elf64-dyn-page-size*)
                    ;; PT_LOAD[3] (R W, .data/.bss)
                    (emit-ph! 1 6 seg3-off seg3-vaddr seg3-filesz seg3-memsz *elf64-dyn-page-size*)
                    ;; PT_DYNAMIC
                    (emit-ph! 2 6 dynamic-off dynamic-vaddr dynamic-len dynamic-len 8)
                    ;; PT_TLS (if present)
                    (if has-tls?
                        (emit-ph! 7 4 tdata-off tdata-vaddr tdata-len tls-memsz tls-align))
                    ;; PT_GNU_STACK (RW / NX)
                    (emit-ph! 1685382481 6 0 0 0 0 16)
                    ;; PT_GNU_RELRO (R, covers all of PT_LOAD[2])
                    (emit-ph! 1685382482 4 seg2-off seg2-vaddr seg2-filesz seg2-relro-memsz 1)))
                ;; 9. Section Headers
                (let ((emit-sh! (lambda (idx name stype sflags saddr soff ssz slink sinfo salign sentsz)
                                  (let ((so (+ shoff (* idx 64))))
                                    (elf64-set-u32-le! out-bv so (if (= idx 0) 0 (%dyn-map-get shstr-map name)))
                                    (elf64-set-u32-le! out-bv (+ so 4) stype)
                                    (elf64-set-u64-le! out-bv (+ so 8) sflags)
                                    (elf64-set-u64-le! out-bv (+ so 16) saddr)
                                    (elf64-set-u64-le! out-bv (+ so 24) soff)
                                    (elf64-set-u64-le! out-bv (+ so 32) ssz)
                                    (elf64-set-u32-le! out-bv (+ so 40) slink)
                                    (elf64-set-u32-le! out-bv (+ so 44) sinfo)
                                    (elf64-set-u64-le! out-bv (+ so 48) salign)
                                    (elf64-set-u64-le! out-bv (+ so 56) sentsz)))))
                  (emit-sh! 0  ""              0          0    0             0            0                                0 0 0  0)
                  (emit-sh! 1  ".hash"         5          2    hash-off      hash-off     (bytevector-length sysv-hash-bv) 3 0 8  4)
                  (emit-sh! 2  ".gnu.hash"     1879048182 2    gnu-hash-off  gnu-hash-off (bytevector-length gnu-hash-bv)  3 0 8  0)
                  (emit-sh! 3  ".dynsym"       11         2    dynsym-off    dynsym-off   dynsym-len                       4 1 8  24)
                  (emit-sh! 4  ".dynstr"       3          2    dynstr-off    dynstr-off   (bytevector-length dynstr-bv)    0 0 1  0)
                  (emit-sh! 5  ".rela.dyn"     4          2    rela-dyn-off  rela-dyn-off rela-dyn-len                     3 0 8  24)
                  (emit-sh! 6  ".rela.plt"     4          66   rela-plt-off  rela-plt-off rela-plt-len                     3 17 8 24)
                  (emit-sh! 7  ".rodata"       1          2    rodata-off    rodata-off   (+ (- psymtab-off rodata-off) symtab-len) 0 0 16 0)
                  (emit-sh! 8  ".plt"          1          6    plt-vaddr     plt-off      plt-len                          0 0 16 16)
                  (emit-sh! 9  ".text"         1          6    text-vaddr    text-off     text-len                         0 0 16 0)
                  (emit-sh! 10 ".tdata"        1          1027 tdata-vaddr   tdata-off    tdata-len                        0 0 tls-align 0)
                  (emit-sh! 11 ".tbss"         8          1027 (+ tdata-vaddr tbss-start-in-tls) tdata-off tbss-len        0 0 tls-align 0)
                  (emit-sh! 12 ".init_array"   14         3    init-vaddr    init-off     init-len                         0 0 8  8)
                  (emit-sh! 13 ".fini_array"   15         3    fini-vaddr    fini-off     fini-len                         0 0 8  8)
                  (emit-sh! 14 ".data.rel.ro"  1          3    relro-vaddr   relro-off    relro-len                        0 0 16 0)
                  (emit-sh! 15 ".dynamic"      6          3    dynamic-vaddr dynamic-off  dynamic-len                      4 0 8  16)
                  (emit-sh! 16 ".got"          1          3    got-vaddr     got-off      got-len                          0 0 8  8)
                  (emit-sh! 17 ".got.plt"      1          3    got-plt-vaddr got-plt-off  got-plt-len                      0 0 8  8)
                  (emit-sh! 18 ".data"         1          3    data-vaddr    data-off     seg3-filesz                      0 0 8  0)
                  (emit-sh! 19 ".bss"          8          3    bss-vaddr     (+ seg3-off seg3-filesz) bss-len              0 0 bss-align 0)
                  (emit-sh! 20 ".shstrtab"     3          0    0             shstr-off    (bytevector-length shstr-bv)     0 0 1  0))
                out-bv))))))))
