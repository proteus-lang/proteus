;;; =======================================================================
;;; Proteus Unit Test: 47-bit Symbol Hash & 4-Layer Collision Gate (#1302)
;;; Tests:
;;;   1. All 29 formerly colliding DJB2 symbol pairs produce distinct 47-bit
;;;      hashes and distinct tagged symbol IDs < 2^55.
;;;   2. Exhaustive 9,025 2-char printable ASCII + empty + 1-char + Unicode
;;;      strings have zero collisions.
;;;   3. Layer 1 compile-time gate (check-symbol-id-collision!) rejects
;;;      colliding IDs with SYMTAB-COLLISION-001.
;;;   4. Layer 2 ELF64 linker gate (link-elf64-relocatable-bytevectors)
;;;      rejects cross-TU proteus_symtab_sec collisions with SYMTAB-COLLISION-001.
;;;   5. Layer 3 Wasm32 linker gate (wasm-link-objects-bv) rejects cross-TU
;;;      proteus.symtab collisions with SYMTAB-COLLISION-001.
;;; =======================================================================

(define *shc-pass* (cons 0 '()))
(define *shc-fail* (cons 0 '()))

(define (shc-ok! msg)
  (set-car! *shc-pass* (+ (car *shc-pass*) 1)))

(define (shc-fail! msg detail)
  (set-car! *shc-fail* (+ (car *shc-fail*) 1))
  (display "FAIL: ")
  (display msg)
  (display " => ")
  (write detail)
  (newline))

(define (shc-assert msg cond-val detail)
  (if cond-val (shc-ok! msg) (shc-fail! msg detail)))

(define (shc-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (if (> (+ i nlen) hlen)
              #f
              (if (string=? (substring hay i (+ i nlen)) needle)
                  #t
                  (loop (+ i 1))))))))

(define (shc-exn-has? thunk needle)
  (let ((prev-diag compiler-diagnostic-report)
        (prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-in-err (car *compiler-in-error*)))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (set-car! *compiler-in-error* #f)
    (set! compiler-diagnostic-report
          (lambda (msg val) (raise (list 'compiler-error msg val))))
    (let ((hit
           (guard (e (else
                      (let ((s (call-with-output-string (lambda (p) (write e p)))))
                        (shc-str-contains? s needle))))
             (thunk)
             #f)))
      (set! compiler-diagnostic-report prev-diag)
      (set-car! *compiler-abort-on-error* prev-abort)
      (set-car! *compiler-suppress-diagnostics* prev-suppress)
      (set-car! *compiler-in-error* prev-in-err)
      hit)))

;; 1. All 29 formerly colliding pairs from bin/proteus + bin/proteus-cc + bin/proteus-vm
(define *legacy-djb2-collisions*
  '(("_r" "a0") ("as" "c1") ("at" "c2") ("bs" "d1") ("bt" "d2")
    ("bv" "d4") ("bx" "d6") ("cl" "e*") ("cs" "e1") ("cu" "e3")
    ("gt" "i2") ("js" "l1") ("jt" "l2") ("ns" "p1") ("ps" "r1")
    ("rt" "t2") ("sz" "u8") ("tu" "v3") ("uv" "w4") ("vl" "x*")
    ("vr" "x0") ("vs" "x1") ("xs" "z1")
    ("%dx" "%f6") ("bsr" "d30") ("bss" "d31") ("dst" "f32")
    ("str" "u40") ("movsxd-half" "sixth")))

(for-each
 (lambda (pair)
   (let* ((a (car pair))
          (b (cadr pair))
          (ha (symbol-hash-str a))
          (hb (symbol-hash-str b))
          (ida (+ (* ha 256) 2))
          (idb (+ (* hb 256) 2)))
     (shc-assert (string-append "distinct hash: " a " vs " b)
                 (and (not (= ha hb))
                      (not (= ida idb))
                      (> ha 0)
                      (> hb 0)
                      (< ida 36028797018963968)
                      (< idb 36028797018963968))
                 (list a ha b hb))))
 *legacy-djb2-collisions*)

;; 2. Exhaustive 0-char, 1-char, 2-char printable ASCII (0x21..0x7E) + Unicode samples
(let ((buckets (make-vector 8192 '()))
      (coll-count (cons 0 '()))
      (total-count (cons 0 '())))
  (define (insert-check! s)
    (let* ((h (symbol-hash-str s))
           (bi (modulo h 8192))
           (bkt (vector-ref buckets bi)))
      (set-car! total-count (+ (car total-count) 1))
      (let loop ((xs bkt))
        (if (pair? xs)
            (if (= (car (car xs)) h)
                (set-car! coll-count (+ (car coll-count) 1))
                (loop (cdr xs)))))
      (vector-set! buckets bi (cons (cons h s) bkt))))
  (insert-check! "")
  (let loop1 ((c1 33))
    (if (<= c1 126)
        (begin
          (insert-check! (string (integer->char c1)))
          (let loop2 ((c2 33))
            (if (<= c2 126)
                (begin
                  (insert-check! (string (integer->char c1) (integer->char c2)))
                  (loop2 (+ c2 1)))))
          (loop1 (+ c1 1)))))
  (for-each insert-check!
            (list (string (integer->char #x03B1))
                  (string (integer->char #x03B2))
                  (string (integer->char #x3042))
                  (string (integer->char #x3044))))
  (shc-assert "exhaustive 0/1/2-char ASCII + Unicode zero collisions"
              (and (= (car total-count) 8935)
                   (= (car coll-count) 0))
              (list (car total-count) (car coll-count))))

;; 3. Layer 1 negative test: check-symbol-id-collision!
(reset-symbol-table!)
(let* ((id (+ (* (symbol-hash-str "u8") 256) 2)))
  (check-symbol-id-collision! id "u8")
  (check-symbol-id-collision! id "u8") ;; idempotent same name must succeed
  (shc-ok! "Layer 1 idempotent same-id same-name")
  (shc-assert "Layer 1 detects collision with SYMTAB-COLLISION-001"
              (shc-exn-has?
               (lambda () (check-symbol-id-collision! id "sz"))
               "SYMTAB-COLLISION-001")
              id))
(reset-symbol-table!)

;; 4. Layer 2 negative test: synthetic colliding ET_REL bytevectors -> link-elf64-relocatable-bytevectors
(define (shc-put-bytes! bv off bytes)
  (let loop ((i 0) (xs bytes))
    (if (pair? xs)
        (begin
          (bytevector-u8-set! bv (+ off i) (car xs))
          (loop (+ i 1) (cdr xs))))))

(define (shc-make-str-bytes s)
  (let ((n (string-length s)))
    (let loop ((i (- n 1)) (acc '(0)))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (char->integer (string-ref s i)) acc))))))

(define (shc-make-rel-symtab-obj id name include-start?)
  ;; Sections: 0=NULL, 1=.text, 2=.rodata, 3=proteus_symtab_sec, 4=.rela.proteus_symtab_sec, 5=.symtab, 6=.strtab, 7=.shstrtab
  (let* ((text-bv (make-bytevector 1 195)) ;; ret
         (ro-bytes (shc-make-str-bytes name))
         (ro-bv (elf64-list->bytevector ro-bytes))
         (ps-bv (make-bytevector 16 0))
         (_id (elf64-set-u64-le! ps-bv 0 id))
         ;; symtab: 0=UNDEF, 1=.rodata sec (LOCAL), 2=_start (GLOBAL, optional)
         (sym-count (if include-start? 3 2))
         (sym-bv (make-bytevector (* sym-count 24) 0))
         ;; .strtab: "\0_start\0"
         (str-bv (elf64-list->bytevector '(0 95 115 116 97 114 116 0)))
         ;; .rela.proteus_symtab_sec: r_offset=8, r_sym=1 (.rodata), r_type=1 (R_X86_64_64), r_addend=0
         (rela-bv (make-bytevector 24 0))
         (shstr-bv (elf64-list->bytevector
                    (append '(0)
                            (append (shc-make-str-bytes ".text")
                            (append (shc-make-str-bytes ".rodata")
                            (append (shc-make-str-bytes "proteus_symtab_sec")
                            (append (shc-make-str-bytes ".rela.proteus_symtab_sec")
                            (append (shc-make-str-bytes ".symtab")
                            (append (shc-make-str-bytes ".strtab")
                                    (shc-make-str-bytes ".shstrtab"))))))))))
         (o-text 64)
         (o-ro (+ o-text 1))
         (o-ps (elf64-align-up (+ o-ro (bytevector-length ro-bv)) 8))
         (o-rela (+ o-ps 16))
         (o-sym (+ o-rela 24))
         (o-str (+ o-sym (bytevector-length sym-bv)))
         (o-shstr (+ o-str (bytevector-length str-bv)))
         (shoff (elf64-align-up (+ o-shstr (bytevector-length shstr-bv)) 8))
         (out (make-bytevector (+ shoff (* 8 64)) 0)))
    ;; Sym 1: STT_SECTION (3), shndx=2 (.rodata)
    (elf64-set-u8! sym-bv 28 3)
    (elf64-set-u16-le! sym-bv 30 2)
    ;; Sym 2 (optional): _start, STB_GLOBAL|STT_FUNC (18), shndx=1 (.text)
    (if include-start?
        (begin
          (elf64-set-u32-le! sym-bv 48 1)
          (elf64-set-u8! sym-bv 52 18)
          (elf64-set-u16-le! sym-bv 54 1)
          (elf64-set-u64-le! sym-bv 64 1)))
    ;; rela entry: r_offset=8, r_info=(1<<32)|1, r_addend=0
    (elf64-set-u64-le! rela-bv 0 8)
    (elf64-set-u64-le! rela-bv 8 (+ (* 1 4294967296) 1))
    ;; ELF64 header
    (shc-put-bytes! out 0 '(127 69 76 70 2 1 1))
    (elf64-set-u16-le! out 16 1)  ;; ET_REL
    (elf64-set-u16-le! out 18 62) ;; EM_X86_64
    (elf64-set-u32-le! out 20 1)
    (elf64-set-u64-le! out 40 shoff)
    (elf64-set-u16-le! out 52 64)
    (elf64-set-u16-le! out 58 64)
    (elf64-set-u16-le! out 60 8)
    (elf64-set-u16-le! out 62 7)
    ;; Copy sections
    (elf64-copy-bytes! out o-text text-bv 0 1)
    (elf64-copy-bytes! out o-ro ro-bv 0 (bytevector-length ro-bv))
    (elf64-copy-bytes! out o-ps ps-bv 0 16)
    (elf64-copy-bytes! out o-rela rela-bv 0 24)
    (elf64-copy-bytes! out o-sym sym-bv 0 (bytevector-length sym-bv))
    (elf64-copy-bytes! out o-str str-bv 0 (bytevector-length str-bv))
    (elf64-copy-bytes! out o-shstr shstr-bv 0 (bytevector-length shstr-bv))
    ;; Section headers (shstr offsets: .text=1, .rodata=7, proteus_symtab_sec=15, .rela...=34, .symtab=59, .strtab=67, .shstrtab=75)
    (elf64-write-shdr! out shoff 1 1 1 6 0 o-text 1 0 0 1 0)
    (elf64-write-shdr! out shoff 2 7 1 2 0 o-ro (bytevector-length ro-bv) 0 0 1 0)
    (elf64-write-shdr! out shoff 3 15 1 2097154 0 o-ps 16 0 0 8 0)
    (elf64-write-shdr! out shoff 4 34 4 0 0 o-rela 24 5 3 8 24)
    (elf64-write-shdr! out shoff 5 59 2 0 0 o-sym (bytevector-length sym-bv) 6 2 8 24)
    (elf64-write-shdr! out shoff 6 67 3 0 0 o-str (bytevector-length str-bv) 0 0 1 0)
    (elf64-write-shdr! out shoff 7 75 3 0 0 o-shstr (bytevector-length shstr-bv) 0 0 1 0)
    out))

(let* ((same-id (+ (* (symbol-hash-str "u8") 256) 2))
       (o1 (shc-make-rel-symtab-obj same-id "u8" #t))
       (o2 (shc-make-rel-symtab-obj same-id "sz" #f)))
  (shc-assert "Layer 2 ELF64 linker detects cross-TU SYMTAB-COLLISION-001"
              (let ((caught (cons #f '())))
                (with-elf64-linker-error-handler
                 (lambda (code msg detail)
                   (set-car! caught code)
                   (raise (list 'elf64-linker-error code msg detail)))
                 (lambda ()
                   (guard (e (else #f))
                     (link-elf64-relocatable-bytevectors (list o1 o2) "_start"))))
                (and (string? (car caught))
                     (string=? (car caught) "SYMTAB-COLLISION-001")))
              same-id))

;; 5. Layer 3 negative test: synthetic colliding Wasm objects -> wasm-link-objects-bv
(define (shc-make-wasm-symtab-obj fn-name id sym-name)
  (let* ((type-buf (%wasm-make-buf))
         (_t1 (begin (%wasm-buf-uleb! type-buf 1)
                     (%wasm-buf-u8! type-buf 96)
                     (%wasm-buf-uleb! type-buf 0)
                     (%wasm-buf-uleb! type-buf 0)))
         (func-buf (%wasm-make-buf))
         (_f1 (begin (%wasm-buf-uleb! func-buf 1)
                     (%wasm-buf-uleb! func-buf 0)))
         (body-buf (%wasm-make-buf))
         (_b1 (begin (%wasm-buf-uleb! body-buf 0)
                     (%wasm-buf-u8! body-buf 11))) ;; end
         (code-buf (%wasm-make-buf))
         (body-bv (%wasm-buf->bv body-buf))
         (_c1 (begin (%wasm-buf-uleb! code-buf 1)
                     (%wasm-buf-uleb! code-buf (bytevector-length body-bv))
                     (%wasm-buf-bv! code-buf body-bv)))
         (link-sub (%wasm-make-buf))
         (_l1 (begin (%wasm-buf-uleb! link-sub 1)
                     (%wasm-buf-u8! link-sub 0) ;; SYMTAB_FUNCTION
                     (%wasm-buf-uleb! link-sub 0) ;; flags=0 (defined, strong)
                     (%wasm-buf-uleb! link-sub 0) ;; func index 0
                     (%wasm-buf-bv! link-sub (%wasm-encode-name fn-name))))
         (link-sub-bv (%wasm-buf->bv link-sub))
         (link-pay (%wasm-make-buf))
         (_lp (begin (%wasm-buf-uleb! link-pay 2) ;; linking version 2
                     (%wasm-buf-u8! link-pay 8)   ;; WASM_SYMBOL_TABLE
                     (%wasm-buf-uleb! link-pay (bytevector-length link-sub-bv))
                     (%wasm-buf-bv! link-pay link-sub-bv)))
         (psym-buf (%wasm-make-buf))
         (_ps (begin (%wasm-buf-uleb! psym-buf 1)
                     (%wasm-buf-u64-le! psym-buf id)
                     (%wasm-buf-bv! psym-buf (%wasm-encode-name sym-name))))
         (out (%wasm-make-buf))
         (wrap-sec (lambda (sid bv)
                     (%wasm-buf-u8! out sid)
                     (%wasm-buf-uleb! out (bytevector-length bv))
                     (%wasm-buf-bv! out bv))))
    (%wasm-buf-bv! out (bytevector 0 97 115 109 1 0 0 0))
    (wrap-sec 1 (%wasm-buf->bv type-buf))
    (wrap-sec 3 (%wasm-buf->bv func-buf))
    (wrap-sec 10 (%wasm-buf->bv code-buf))
    (%wasm-buf-bv! out (%wasm-obj-wrap-custom "linking" (%wasm-buf->bv link-pay)))
    (%wasm-buf-bv! out (%wasm-obj-wrap-custom "proteus.symtab" (%wasm-buf->bv psym-buf)))
    (%wasm-buf->bv out)))

(let* ((same-id (+ (* (symbol-hash-str "u8") 256) 2))
       (w1 (shc-make-wasm-symtab-obj "proteus_fn_fn_a" same-id "u8"))
       (w2 (shc-make-wasm-symtab-obj "proteus_fn_fn_b" same-id "sz")))
  (shc-assert "Layer 3 Wasm32 linker detects cross-TU SYMTAB-COLLISION-001"
              (shc-exn-has?
               (lambda ()
                 (wasm-link-objects-bv
                  (list w1 w2)
                  '((gc-mode . none) (export-specs . ((fn_a . fn_a) (fn_b . fn_b))))))
               "SYMTAB-COLLISION-001")
              same-id))

(display "=== test_symbol_hash_collision.scm: ")
(display (car *shc-pass*))
(display " PASS, ")
(display (car *shc-fail*))
(display " FAIL ===\n")
(if (> (car *shc-fail*) 0)
    (exit 1))
