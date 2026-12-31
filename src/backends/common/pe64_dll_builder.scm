;;; =======================================================================
;;; Proteus Self-Hosted PE32+ .dll / .def / .dll.a Builder (Issue #1417 Phase 3)
;;; Produces deterministic AMD64 PE32+ DLLs with .edata exports, .reloc
;;; DIR64 base relocations, .def export script, and COFF short import library
;;; (.dll.a) via ar-build-archive-bytevector without host MinGW/lld.
;;;
;;; Kept strictly in BACKEND_MULTI_TOOLS_PASSES (+0 B on Wasm budgets).
;;; Security: PE-LNK-001 (DYNAMIC_BASE | NX_COMPAT | HIGH_ENTROPY_VA, CWE-119/787)
;;;           PE-LNK-002 (DLL name & export symbol validation, CWE-20/22/78)
;;;           PE-LNK-003 (Input bounds & caps, CWE-125/190/400/755)
;;; =======================================================================

(define *pe64-max-objects* 1024)
(define *pe64-max-output* 134217728) ;; 128 MiB
(define *pe64-image-base* 6442450944) ;; 0x180000000
(define *pe64-sec-align* 4096)        ;; 0x1000
(define *pe64-file-align* 512)        ;; 0x200

(define (%pe64-safe-dll-name? name)
  (if (not (string? name))
      (elf64-linker-error! "PE-LNK-002" "DLL name must be a string" "")
      (let ((n (string-length name)))
        (if (or (= n 0) (> n 255) (%dyn-str-contains? name ".."))
            (elf64-linker-error! "PE-LNK-002"
                                 (string-append "Unsafe DLL name (CWE-20/CWE-22): " name)
                                 name))
        (let loop ((i 0))
          (if (< i n)
              (let* ((c (string-ref name i))
                     (code (char->integer c)))
                (if (or (< code 33) (>= code 127)
                        (memv c '(#\/ #\\ #\; #\& #\| #\` #\$ #\< #\> #\( #\) #\{ #\} #\* #\? #\! #\' #\" #\,)))
                    (elf64-linker-error! "PE-LNK-002"
                                         (string-append "Unsafe char in DLL name (CWE-78): " name)
                                         name)
                    (loop (+ i 1)))))))))

(define (%pe64-build-def-string dll-name exports)
  (let loop ((es exports) (acc (string-append "LIBRARY " dll-name "\nEXPORTS\n")))
    (if (null? es)
        acc
        (loop (cdr es) (string-append acc "    " (vector-ref (car es) 0) "\n")))))

(define (%pe64-build-short-import-member dll-name sym-name is-code?)
  ;; COFF Short Import Header (20 bytes) + sym\0 + dll\0
  (let* ((slen (+ (string-length sym-name) 1))
         (dlen (+ (string-length dll-name) 1))
         (payload-sz (+ slen dlen))
         (bv (make-bytevector (+ 20 payload-sz) 0)))
    (elf64-set-u16-le! bv 0 0)      ;; Sig1 = IMAGE_FILE_MACHINE_UNKNOWN
    (elf64-set-u16-le! bv 2 65535)  ;; Sig2 = 0xFFFF
    (elf64-set-u16-le! bv 4 0)      ;; Version = 0
    (elf64-set-u16-le! bv 6 34404)  ;; Machine = IMAGE_FILE_MACHINE_AMD64 (0x8664)
    (elf64-set-u32-le! bv 8 0)      ;; TimeDateStamp = 0 (deterministic)
    (elf64-set-u32-le! bv 12 payload-sz)
    (elf64-set-u16-le! bv 16 0)     ;; Ordinal/Hint = 0
    ;; Type: IMPORT_CODE(0) or IMPORT_DATA(1), NameType: IMPORT_NAME(0) -> (0 << 2) | type
    (elf64-set-u16-le! bv 18 (if is-code? 0 1))
    (let ((p1 (%dyn-write-cstr-bytes! bv 20 sym-name)))
      (%dyn-write-cstr-bytes! bv p1 dll-name))
    bv))

(define (%pe64-build-implib dll-name exports)
  (let ((entries (map (lambda (e)
                        (let ((nm (vector-ref e 0))
                              (is-code? (vector-ref e 2)))
                          (cons (string-append nm ".o")
                                (%pe64-build-short-import-member dll-name nm is-code?))))
                      exports)))
    (if (null? entries)
        (ar-build-archive-bytevector (list (cons "__empty__" (make-bytevector 0 0))) #f)
        (ar-build-archive-bytevector entries #f))))

(define (%pe64-write-sec-hdr! bv off name vsize rva raw-sz raw-ptr chars)
  (%macho-write-fixed-str! bv off 8 name)
  (elf64-set-u32-le! bv (+ off 8) vsize)
  (elf64-set-u32-le! bv (+ off 12) rva)
  (elf64-set-u32-le! bv (+ off 16) raw-sz)
  (elf64-set-u32-le! bv (+ off 20) raw-ptr)
  (elf64-set-u32-le! bv (+ off 24) 0)
  (elf64-set-u32-le! bv (+ off 28) 0)
  (elf64-set-u16-le! bv (+ off 32) 0)
  (elf64-set-u16-le! bv (+ off 34) 0)
  (elf64-set-u32-le! bv (+ off 36) chars))

(define (%pe64-build-edata dll-name edata-rva exports)
  ;; IMAGE_EXPORT_DIRECTORY (40 bytes)
  ;; + EAT (n * 4) + ENPT (n * 4) + Ordinals (n * 2) + dll-name\0 + export names\0
  (let* ((n (length exports))
         (eat-off 40)
         (enpt-off (+ eat-off (* n 4)))
         (ord-off (+ enpt-off (* n 4)))
         (str-off (+ ord-off (* n 2)))
         (str-len (+ (+ (string-length dll-name) 1)
                     (let sm ((es exports) (acc 0))
                       (if (null? es)
                           acc
                           (sm (cdr es) (+ acc (+ (string-length (vector-ref (car es) 0)) 1)))))))
         (total (+ str-off str-len))
         (bv (make-bytevector total 0)))
    (elf64-set-u32-le! bv 0 0)            ;; Characteristics
    (elf64-set-u32-le! bv 4 0)            ;; TimeDateStamp (deterministic)
    (elf64-set-u16-le! bv 8 0)            ;; MajorVersion
    (elf64-set-u16-le! bv 10 0)           ;; MinorVersion
    (elf64-set-u32-le! bv 12 (+ edata-rva str-off)) ;; Name RVA
    (elf64-set-u32-le! bv 16 1)           ;; Base ordinal = 1
    (elf64-set-u32-le! bv 20 n)           ;; NumberOfFunctions
    (elf64-set-u32-le! bv 24 n)           ;; NumberOfNames
    (elf64-set-u32-le! bv 28 (+ edata-rva eat-off))
    (elf64-set-u32-le! bv 32 (+ edata-rva enpt-off))
    (elf64-set-u32-le! bv 36 (+ edata-rva ord-off))
    (let ((pcur (cons (%dyn-write-cstr-bytes! bv str-off dll-name) '())))
      (let wr ((es exports) (i 0))
        (if (pair? es)
            (let* ((e (car es))
                   (nm (vector-ref e 0))
                   (rva (vector-ref e 1))
                   (nm-rva (+ edata-rva (car pcur))))
              (elf64-set-u32-le! bv (+ eat-off (* i 4)) rva)
              (elf64-set-u32-le! bv (+ enpt-off (* i 4)) nm-rva)
              (elf64-set-u16-le! bv (+ ord-off (* i 2)) i)
              (set-car! pcur (%dyn-write-cstr-bytes! bv (car pcur) nm))
              (wr (cdr es) (+ i 1))))))
    bv))

(define (%pe64-build-reloc reloc-rvas)
  ;; IMAGE_BASE_RELOCATION blocks (IMAGE_REL_BASED_DIR64 = 10)
  (if (null? reloc-rvas)
      (make-bytevector 0 0)
      (let* ((entries-count (length reloc-rvas))
             (padded-count (if (= (modulo entries-count 2) 1) (+ entries-count 1) entries-count))
             ;; Group simple single-page blocks by page RVA
             (page-rvas (let dedup ((rs reloc-rvas) (seen '()))
                          (if (null? rs)
                              (reverse seen)
                              (let ((pr (* (quotient (car rs) *pe64-sec-align*) *pe64-sec-align*)))
                                (if (member pr seen)
                                    (dedup (cdr rs) seen)
                                    (dedup (cdr rs) (cons pr seen)))))))
             (total (let sum-sz ((ps page-rvas) (acc 0))
                      (if (null? ps)
                          acc
                          (let* ((pr (car ps))
                                 (cnt (let c ((rs reloc-rvas) (k 0))
                                        (if (null? rs) k
                                            (c (cdr rs)
                                               (if (= (* (quotient (car rs) *pe64-sec-align*) *pe64-sec-align*) pr)
                                                   (+ k 1) k)))))
                                 (pcnt (if (= (modulo cnt 2) 1) (+ cnt 1) cnt)))
                            (sum-sz (cdr ps) (+ acc (+ 8 (* pcnt 2))))))))
             (bv (make-bytevector total 0)))
        (let wr-blk ((ps page-rvas) (off 0))
          (if (pair? ps)
              (let* ((pr (car ps))
                     (offs (let f ((rs reloc-rvas) (a '()))
                             (if (null? rs) (reverse a)
                                 (f (cdr rs)
                                    (if (= (* (quotient (car rs) *pe64-sec-align*) *pe64-sec-align*) pr)
                                        (cons (modulo (car rs) *pe64-sec-align*) a) a)))))
                     (cnt (length offs))
                     (pcnt (if (= (modulo cnt 2) 1) (+ cnt 1) cnt))
                     (blk-sz (+ 8 (* pcnt 2))))
                (elf64-set-u32-le! bv off pr)
                (elf64-set-u32-le! bv (+ off 4) blk-sz)
                (let wr-e ((os offs) (i 0))
                  (if (pair? os)
                      (begin
                        (elf64-set-u16-le! bv (+ (+ off 8) (* i 2)) (+ 40960 (car os))) ;; (10 << 12) | off
                        (wr-e (cdr os) (+ i 1)))))
                (wr-blk (cdr ps) (+ off blk-sz)))))
        bv)))

;; Returns: (vector dll-bytevector def-string implib-bytevector)
(define (link-elf64-objects-to-pe64-dll obj-inputs opts)
  (if (null? obj-inputs)
      (elf64-linker-error! "PE-LNK-003" "No input object files specified for PE32+ .dll" ""))
  (if (> (length obj-inputs) *pe64-max-objects*)
      (elf64-linker-error! "PE-LNK-003" "Input object count exceeds limit (CWE-400)" ""))
  (let* ((dname-pair (if (list? opts) (assq 'dll-name opts) #f))
         (dll-name (if (and dname-pair (string? (cdr dname-pair)))
                       (cdr dname-pair)
                       "proteus_mod.dll"))
         (vs-pair (if (list? opts) (assq 'version-script opts) #f))
         (vscript (if (and vs-pair (cdr vs-pair)) (cdr vs-pair) #f)))
    (%pe64-safe-dll-name? dll-name)
    (let* ((objs (map (lambda (inp)
                        (let* ((is-pair? (and (pair? inp) (string? (car inp)) (bytevector? (cdr inp))))
                               (path (if is-pair? (car inp) inp))
                               (bv (if is-pair? (cdr inp) (read-binary-file-to-bytevector path))))
                          (elf64-parse-relocatable-object bv path)))
                      obj-inputs))
           (obj-vec (list->vector objs))
           (n-obj (vector-length obj-vec))
           (sinfo-all (make-vector n-obj #f))
           (sizes
            (let lo ((oi 0) (t 0) (r 0) (d 0) (b 0))
              (if (< oi n-obj)
                  (let* ((obj (vector-ref obj-vec oi))
                         (sec-vec (vector-ref obj 1))
                         (sc (vector-length sec-vec))
                         (sv (make-vector sc #f)))
                    (vector-set! sinfo-all oi sv)
                    (let ls ((si 0) (tc t) (rc r) (dc d) (bc b))
                      (if (< si sc)
                          (let* ((sec (vector-ref sec-vec si))
                                 (bk (elf64-classify-section sec))
                                 (sz (vector-ref sec 4))
                                 (al (let ((a (vector-ref sec 5))) (if (< a 1) 1 a))))
                            (cond
                              ((not bk) (ls (+ si 1) tc rc dc bc))
                              ((eq? bk 'text)
                               (let ((off (elf64-align-up tc (if (< al 16) 16 al))))
                                 (vector-set! sv si (vector 'text off sz))
                                 (ls (+ si 1) (+ off sz) rc dc bc)))
                              ((memq bk '(rodata proteus_symtab))
                               (let ((off (elf64-align-up rc (if (< al 8) 8 al))))
                                 (vector-set! sv si (vector 'rodata off sz))
                                 (ls (+ si 1) tc (+ off sz) dc bc)))
                              ((eq? bk 'bss)
                               (let ((off (elf64-align-up bc (if (< al 8) 8 al))))
                                 (vector-set! sv si (vector 'bss off sz))
                                 (ls (+ si 1) tc rc dc (+ off sz))))
                              (else
                               (let ((off (elf64-align-up dc (if (< al 8) 8 al))))
                                 (vector-set! sv si (vector 'data off sz))
                                 (ls (+ si 1) tc rc (+ off sz) bc)))))
                          (lo (+ oi 1) tc rc dc bc))))
                  (vector t r d b))))
           (text-len (vector-ref sizes 0))
           (rodata-len (vector-ref sizes 1))
           (data-len (vector-ref sizes 2))
           (bss-len (vector-ref sizes 3))
           ;; 5 sections: .text, .rdata, .data, .edata, .reloc
           ;; Headers: DOS (0x80) + PE sig (4) + COFF (20) + OptHdr PE32+ (240) + 5*40 (200) = 592 -> align 0x200 = 1024
           (hdr-raw-sz (elf64-align-up (+ 128 (+ 4 (+ 20 (+ 240 (* 5 40))))) *pe64-file-align*))
           (text-rva *pe64-sec-align*)
           (text-raw-ptr hdr-raw-sz)
           (text-raw-sz (elf64-align-up (if (= text-len 0) 1 text-len) *pe64-file-align*))
           (rdata-rva (+ text-rva (elf64-align-up (if (= text-len 0) 1 text-len) *pe64-sec-align*)))
           (rdata-raw-ptr (+ text-raw-ptr text-raw-sz))
           (rdata-raw-sz (elf64-align-up (if (= rodata-len 0) 1 rodata-len) *pe64-file-align*))
           (data-rva (+ rdata-rva (elf64-align-up (if (= rodata-len 0) 1 rodata-len) *pe64-sec-align*)))
           (data-raw-ptr (+ rdata-raw-ptr rdata-raw-sz))
           (data-raw-sz (elf64-align-up (if (= data-len 0) 1 data-len) *pe64-file-align*))
           (data-vsize (+ data-len bss-len))
           (edata-rva (+ data-rva (elf64-align-up (if (= data-vsize 0) 1 data-vsize) *pe64-sec-align*)))
           (bucket-rva (lambda (bk)
                         (cond
                           ((eq? bk 'text) text-rva)
                           ((eq? bk 'rodata) rdata-rva)
                           ((eq? bk 'data) data-rva)
                           ((eq? bk 'bss) (+ data-rva data-len))
                           (else text-rva))))
           (bucket-raw (lambda (bk)
                         (cond
                           ((eq? bk 'text) text-raw-ptr)
                           ((eq? bk 'rodata) rdata-raw-ptr)
                           ((eq? bk 'data) data-raw-ptr)
                           (else #f))))
           (def-syms-box (cons '() '()))
           (def-map (make-symbol-map 512)))
      ;; Collect exported symbols
      (let g-o ((oi 0))
        (if (< oi n-obj)
            (let* ((obj (vector-ref obj-vec oi))
                   (sym-vec (vector-ref obj 2))
                   (sv (vector-ref sinfo-all oi))
                   (sc (vector-length sym-vec)))
              (let g-s ((k 0))
                (if (< k sc)
                    (let* ((sym (vector-ref sym-vec k))
                           (nm (vector-ref sym 1))
                           (bind (vector-ref sym 2))
                           (stype (vector-ref sym 3))
                           (shndx (vector-ref sym 4))
                           (val (vector-ref sym 5))
                           (vis (%dyn-get-sym-vis sym)))
                      (if (and (> (string-length nm) 0)
                               (or (= bind 1) (= bind 2))
                               (> shndx 0) (< shndx 65520)
                               (or (= vis 0) (= vis 3))
                               (elf64-version-script-match? vscript nm)
                               (not (symbol-map-contains? def-map nm)))
                          (let ((sinfo (vector-ref sv shndx)))
                            (if sinfo
                                (let* ((bk (vector-ref sinfo 0))
                                       (rva (+ (bucket-rva bk) (+ (vector-ref sinfo 1) val))))
                                  (symbol-map-set! def-map nm #t)
                                  (set-car! def-syms-box (cons (vector nm rva (or (eq? bk 'text) (= stype 2))) (car def-syms-box)))))))
                      (g-s (+ k 1)))))
              (g-o (+ oi 1)))))
      ;; Collect R_X86_64_64 relocation RVAs in writable .data for .reloc DIR64
      (let ((reloc-rvas-box (cons '() '())))
        (let rc-o ((oi 0))
          (if (< oi n-obj)
              (let* ((obj (vector-ref obj-vec oi))
                     (sv (vector-ref sinfo-all oi))
                     (rels (vector-ref obj 3)))
                (for-each (lambda (r)
                            (let* ((tsh (vector-ref r 0))
                                   (tinfo (if (and (>= tsh 0) (< tsh (vector-length sv))) (vector-ref sv tsh) #f)))
                              (if (and tinfo (eq? (vector-ref tinfo 0) 'data) (= (vector-ref r 3) 1))
                                  (set-car! reloc-rvas-box
                                            (cons (+ data-rva (+ (vector-ref tinfo 1) (vector-ref r 2)))
                                                  (car reloc-rvas-box))))))
                          rels)
                (rc-o (+ oi 1)))))
        (let* ((exports-sorted (%dyn-merge-sort
                                (car def-syms-box)
                                (lambda (a b) (%dyn-string<? (vector-ref a 0) (vector-ref b 0)))))
               (edata-bv (%pe64-build-edata dll-name edata-rva exports-sorted))
               (edata-raw-ptr (+ data-raw-ptr data-raw-sz))
               (edata-raw-sz (elf64-align-up (bytevector-length edata-bv) *pe64-file-align*))
               (reloc-rvas (car reloc-rvas-box))
               (reloc-bv (%pe64-build-reloc reloc-rvas))
               (reloc-rva (+ edata-rva (elf64-align-up (bytevector-length edata-bv) *pe64-sec-align*)))
               (reloc-raw-ptr (+ edata-raw-ptr edata-raw-sz))
               (reloc-raw-sz (elf64-align-up (if (= (bytevector-length reloc-bv) 0) 1 (bytevector-length reloc-bv)) *pe64-file-align*))
               (image-size (+ reloc-rva (elf64-align-up (if (= (bytevector-length reloc-bv) 0) 1 (bytevector-length reloc-bv)) *pe64-sec-align*)))
               (total-file-sz (+ reloc-raw-ptr reloc-raw-sz)))
          (if (> total-file-sz *pe64-max-output*)
              (elf64-linker-error! "PE-LNK-003" "PE32+ .dll exceeds 128 MiB limit" ""))
          (let ((bv (make-bytevector total-file-sz 0)))
            ;; DOS Header ("MZ" + e_lfanew = 0x80)
            (elf64-set-u8! bv 0 77) ;; 'M'
            (elf64-set-u8! bv 1 90) ;; 'Z'
            (elf64-set-u32-le! bv 60 128)
            ;; PE Signature "PE\0\0" at 0x80
            (elf64-set-u8! bv 128 80) ;; 'P'
            (elf64-set-u8! bv 129 69) ;; 'E'
            ;; COFF File Header at 0x84 (20 bytes)
            (elf64-set-u16-le! bv 132 34404) ;; AMD64 (0x8664)
            (elf64-set-u16-le! bv 134 5)     ;; NumberOfSections
            (elf64-set-u32-le! bv 136 0)     ;; TimeDateStamp (deterministic)
            (elf64-set-u16-le! bv 148 240)   ;; SizeOfOptionalHeader (PE32+)
            (elf64-set-u16-le! bv 150 8226)  ;; IMAGE_FILE_EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE | DLL (0x2022)
            ;; Optional Header PE32+ at 0x98 (240 bytes)
            (elf64-set-u16-le! bv 152 523)   ;; Magic = 0x020B (PE32+)
            (elf64-set-u8! bv 154 14)        ;; MajorLinkerVersion
            (elf64-set-u32-le! bv 156 text-raw-sz)
            (elf64-set-u32-le! bv 160 (+ data-raw-sz (+ edata-raw-sz reloc-raw-sz)))
            (elf64-set-u32-le! bv 168 0)     ;; AddressOfEntryPoint
            (elf64-set-u32-le! bv 172 text-rva)
            (elf64-set-u64-le! bv 176 *pe64-image-base*)
            (elf64-set-u32-le! bv 184 *pe64-sec-align*)
            (elf64-set-u32-le! bv 188 *pe64-file-align*)
            (elf64-set-u16-le! bv 192 6)     ;; MajorOSVersion
            (elf64-set-u16-le! bv 200 6)     ;; MajorSubsystemVersion
            (elf64-set-u32-le! bv 208 image-size)
            (elf64-set-u32-le! bv 212 hdr-raw-sz)
            (elf64-set-u16-le! bv 220 3)     ;; IMAGE_SUBSYSTEM_WINDOWS_CUI
            ;; DllCharacteristics: HIGH_ENTROPY_VA(0x20) | DYNAMIC_BASE(0x40) | NX_COMPAT(0x100) = 0x160 (352)
            (elf64-set-u16-le! bv 222 352)
            (elf64-set-u64-le! bv 224 1048576) ;; SizeOfStackReserve
            (elf64-set-u64-le! bv 232 4096)    ;; SizeOfStackCommit
            (elf64-set-u64-le! bv 240 1048576) ;; SizeOfHeapReserve
            (elf64-set-u64-le! bv 248 4096)    ;; SizeOfHeapCommit
            (elf64-set-u32-le! bv 260 16)      ;; NumberOfRvaAndSizes
            ;; DataDirectory[0]: Export Table
            (elf64-set-u32-le! bv 264 edata-rva)
            (elf64-set-u32-le! bv 268 (bytevector-length edata-bv))
            ;; DataDirectory[5]: Base Relocation Table
            (if (> (bytevector-length reloc-bv) 0)
                (begin
                  (elf64-set-u32-le! bv 304 reloc-rva)
                  (elf64-set-u32-le! bv 308 (bytevector-length reloc-bv))))
            ;; Section Headers starting at 0x188 (392)
            (%pe64-write-sec-hdr! bv 392 ".text"  text-len  text-rva  text-raw-sz  text-raw-ptr  1610612768) ;; 0x60000020
            (%pe64-write-sec-hdr! bv 432 ".rdata" rodata-len rdata-rva rdata-raw-sz rdata-raw-ptr 1073741888) ;; 0x40000040
            (%pe64-write-sec-hdr! bv 472 ".data"  data-vsize data-rva  data-raw-sz  data-raw-ptr  3221225536) ;; 0xC0000040
            (%pe64-write-sec-hdr! bv 512 ".edata" (bytevector-length edata-bv) edata-rva edata-raw-sz edata-raw-ptr 1073741888)
            (%pe64-write-sec-hdr! bv 552 ".reloc" (bytevector-length reloc-bv) reloc-rva reloc-raw-sz reloc-raw-ptr 1107296320) ;; 0x42000040
            ;; Copy section bytes
            (let cp-o ((oi 0))
              (if (< oi n-obj)
                  (let* ((obj (vector-ref obj-vec oi))
                         (sec-vec (vector-ref obj 1))
                         (sv (vector-ref sinfo-all oi))
                         (sc (vector-length sec-vec)))
                    (let cp-s ((si 0))
                      (if (< si sc)
                          (let ((sinfo (vector-ref sv si)))
                            (if sinfo
                                (let* ((bk (vector-ref sinfo 0))
                                       (sz (vector-ref sinfo 2))
                                       (raw-base (bucket-raw bk)))
                                  (if (and raw-base (> sz 0))
                                      (%dyn-copy-bv! bv (+ raw-base (vector-ref sinfo 1))
                                                     (vector-ref (vector-ref sec-vec si) 8) 0 sz))))
                            (cp-s (+ si 1)))))
                    (cp-o (+ oi 1)))))
            (%dyn-copy-bv! bv edata-raw-ptr edata-bv 0 (bytevector-length edata-bv))
            (if (> (bytevector-length reloc-bv) 0)
                (%dyn-copy-bv! bv reloc-raw-ptr reloc-bv 0 (bytevector-length reloc-bv)))
            (vector bv
                    (%pe64-build-def-string dll-name exports-sorted)
                    (%pe64-build-implib dll-name exports-sorted))))))))
