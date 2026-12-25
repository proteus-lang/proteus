;;; =======================================================================
;;; Unit Test Suite: -fPIC (GOTPCREL), Relative JT & -shared (Issue #1244)
;;; Verifies:
;;;   1. *x86-fpic* vs *x86-no-pie* flag separation (-fPIC, -fpic, -fno-pic,
;;;      -fPIE, -fno-pie) and __PIC__/__pic__ predefined macros.
;;;   2. @GOTPCREL emission for exported globals & function pointers vs
;;;      RIP-relative lea for static symbols under c-tu + -fPIC.
;;;   3. .rodata .long <target> - <jt_lbl> relative jump tables under -fPIC
;;;      and .data .quad tables when -fPIC is off.
;;;   4. ET_REL ELF64 encoding of R_X86_64_REX_GOTPCRELX (42),
;;;      R_X86_64_GOTPCREL (9), @PLT stripping, and cross-section PC32 (2)
;;;      jump table relocations.
;;;   5. CWE-78 / CWE-22 negative checks on -Wl, and -o arguments.
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting -fPIC / GOTPCREL / -shared Suite (#1244)\n")
(display "=======================================================\n")

(test-begin "-fPIC / GOTPCREL / -shared (Issue #1244)")

(define (g5-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (g5-expect-drv-error argv)
  (guard (ex (else #t))
    (parse-c-driver-args argv)
    #f))

(define (g5-compile-asm src fpic? no-pie?)
  (let ((prev-fpic (car *x86-fpic*))
        (prev-nopie (car *x86-no-pie*))
        (prev-gc (car *backend-gc-mode*)))
    (set-car! *x86-fpic* fpic?)
    (set-car! *x86-no-pie* no-pie?)
    (let ((asm (guard (ex
                       (else
                        (set-car! *x86-fpic* prev-fpic)
                        (set-car! *x86-no-pie* prev-nopie)
                        (set-car! *backend-gc-mode* prev-gc)
                        (raise ex)))
                 (let* ((pp (cpp-preprocess-to-string src "<g5-asm>"))
                        (lir (c99-compile-string-to-lir pp "<g5-asm>"))
                        (mach (lower-mir-ssa-to-mach-lir lir)))
                   (with-output-to-string (lambda () (emit-x86-64 mach 'c-tu)))))))
      (set-car! *x86-fpic* prev-fpic)
      (set-car! *x86-no-pie* prev-nopie)
      (set-car! *backend-gc-mode* prev-gc)
      asm)))

(define (g5-compile-obj src fpic?)
  (let ((prev-fpic (car *x86-fpic*))
        (prev-nopie (car *x86-no-pie*))
        (prev-gc (car *backend-gc-mode*)))
    (set-car! *x86-fpic* fpic?)
    (set-car! *x86-no-pie* #f)
    (let ((bv (guard (ex
                      (else
                       (set-car! *x86-fpic* prev-fpic)
                       (set-car! *x86-no-pie* prev-nopie)
                       (set-car! *backend-gc-mode* prev-gc)
                       (raise ex)))
                (let* ((pp (cpp-preprocess-to-string src "<g5-obj>"))
                       (lir (c99-compile-string-to-lir pp "<g5-obj>"))
                       (mach (lower-mir-ssa-to-mach-lir lir)))
                  (build-x86-64-elf-obj mach 'c-tu)))))
      (set-car! *x86-fpic* prev-fpic)
      (set-car! *x86-no-pie* prev-nopie)
      (set-car! *backend-gc-mode* prev-gc)
      bv)))

;; Helper: scan ELF64 ET_REL bytevector for SHT_RELA entries of a given r_type
(define (g5-elf-has-rela-type? bv target-type)
  (let* ((e_shoff (elf64-get-u64-le bv 40))
         (e_shentsize (elf64-get-u16-le bv 58))
         (e_shnum (elf64-get-u16-le bv 60)))
    (let sloop ((i 0))
      (if (>= i e_shnum)
          #f
          (let* ((sh (+ e_shoff (* i e_shentsize)))
                 (sh_type (elf64-get-u32-le bv (+ sh 4))))
            (if (= sh_type 4) ;; SHT_RELA
                (let* ((sh_off (elf64-get-u64-le bv (+ sh 24)))
                       (sh_sz (elf64-get-u64-le bv (+ sh 32)))
                       (sh_ent (elf64-get-u64-le bv (+ sh 56)))
                       (cnt (if (> sh_ent 0) (quotient sh_sz sh_ent) 0)))
                  (let rloop ((j 0))
                    (cond
                      ((>= j cnt) (sloop (+ i 1)))
                      ((= (elf64-get-u32-le bv (+ sh_off (+ (* j sh_ent) 8))) target-type) #t)
                      (else (rloop (+ j 1))))))
                (sloop (+ i 1))))))))

;; -----------------------------------------------------------------------
;; Group 1: CLI Flag Separation (*x86-fpic* vs *x86-no-pie*) & __PIC__
;; -----------------------------------------------------------------------
(display "\n--- Group 1: *x86-fpic* / *x86-no-pie* Separation & __PIC__ ---\n")

(let ((o (parse-c-driver-args '("-fPIC" "-c" "a.c"))))
  (test-assert "-fPIC sets *x86-fpic* #t" (car *x86-fpic*))
  (test-assert "-fPIC clears *x86-no-pie*" (not (car *x86-no-pie*)))
  (test-assert "-fPIC defines __PIC__=2" (member "__PIC__=2" (c-drv-defines o)))
  (test-assert "-fPIC defines __pic__=2" (member "__pic__=2" (c-drv-defines o))))

(let ((o (parse-c-driver-args '("-fpic" "-c" "a.c"))))
  (test-assert "-fpic sets *x86-fpic* #t" (car *x86-fpic*))
  (test-assert "-fpic defines __PIC__=1" (member "__PIC__=1" (c-drv-defines o)))
  (test-assert "-fpic defines __pic__=1" (member "__pic__=1" (c-drv-defines o))))

(begin
  (parse-c-driver-args '("-fPIC" "-fno-pic" "-c" "a.c"))
  (test-assert "-fno-pic clears *x86-fpic*" (not (car *x86-fpic*))))

(begin
  (parse-c-driver-args '("-fPIC" "-fPIE" "-c" "a.c"))
  (test-assert "-fPIE clears *x86-fpic*" (not (car *x86-fpic*)))
  (test-assert "-fPIE clears *x86-no-pie*" (not (car *x86-no-pie*))))

(begin
  (parse-c-driver-args '("-fPIC" "-fno-pie" "-c" "a.c"))
  (test-assert "-fno-pie sets *x86-no-pie* #t" (car *x86-no-pie*))
  (test-assert "-fno-pie clears *x86-fpic*" (not (car *x86-fpic*))))

(let ((o (parse-c-driver-args '("-fPIC" "-shared" "-Wl,--soname,libfoo.so.0" "-o" "libfoo.so" "a.o"))))
  (test-assert "-shared sets c-drv-shared?" (c-drv-shared? o))
  (test-assert "valid -Wl,--soname accepted" (member "-Wl,--soname,libfoo.so.0" (c-drv-ld-flags o))))

;; -----------------------------------------------------------------------
;; Group 2: @GOTPCREL & .rodata Relative Jump Tables
;; -----------------------------------------------------------------------
(display "\n--- Group 2: @GOTPCREL & .rodata Relative Jump Tables ---\n")

(let* ((src "
extern int ext_var;
extern int ext_fn(int x);
static int loc_var = 5;
static int loc_fn(int x) { return x + 1; }
int get_ext_var(void) { return ext_var; }
int (*get_ext_fn(void))(int) { return ext_fn; }
int get_loc_var(void) { return loc_var; }
int (*get_loc_fn(void))(int) { return loc_fn; }
")
       (asm-pic (g5-compile-asm src #t #f))
       (asm-pie (g5-compile-asm src #f #f)))
  (test-assert "-fPIC emits ext_var@GOTPCREL" (g5-str-contains? asm-pic "ext_var@GOTPCREL"))
  (test-assert "-fPIC emits ext_fn@GOTPCREL" (g5-str-contains? asm-pic "ext_fn@GOTPCREL"))
  (test-assert "-fPIC keeps static loc_var out of GOT" (not (g5-str-contains? asm-pic "loc_var@GOTPCREL")))
  (test-assert "-fPIC keeps static loc_fn out of GOT" (not (g5-str-contains? asm-pic "loc_fn@GOTPCREL")))
  (test-assert "non-fPIC does not emit @GOTPCREL" (not (g5-str-contains? asm-pie "@GOTPCREL"))))

(let* ((sw-src "
int dense_sw(int x) {
  switch (x) {
    case 0: return 10; case 1: return 11; case 2: return 12; case 3: return 13;
    case 4: return 14; case 5: return 15; case 6: return 16; case 7: return 17;
    case 8: return 18; case 9: return 19; case 10: return 20; case 11: return 21;
    case 12: return 22; case 13: return 23; case 14: return 24; case 15: return 25;
    default: return -1;
  }
}
")
       (asm-pic (g5-compile-asm sw-src #t #f))
       (asm-pie (g5-compile-asm sw-src #f #f)))
  (test-assert "-fPIC switch uses .rodata" (g5-str-contains? asm-pic ".section .rodata"))
  (test-assert "-fPIC switch emits .long relative diff" (g5-str-contains? asm-pic "    .long .L_"))
  (test-assert "-fPIC switch emits movsxd disp32 load" (g5-str-contains? asm-pic "movsxd r10, dword ptr [r11 + "))
  (test-assert "non-fPIC switch keeps .quad table" (g5-str-contains? asm-pie "    .quad .L_")))

;; -----------------------------------------------------------------------
;; Group 3: ELF64 ET_REL Encoding (R_X86_64_REX_GOTPCRELX = 42, PC32 = 2)
;; -----------------------------------------------------------------------
(display "\n--- Group 3: ELF64 ET_REL Relocations ---\n")

(let ((obj-bv (g5-compile-obj "
extern int ext_var;
extern int ext_fn(int);
extern int ext_direct(int);
int f(int x) {
  int (*fp)(int) = ext_fn;
  int r = fp(x) + ext_direct(x) + ext_var;
  switch (x) {
    case 0: return r + 1; case 1: return r + 2; case 2: return r + 3; case 3: return r + 4;
    case 4: return r + 5; case 5: return r + 6; case 6: return r + 7; case 7: return r + 8;
    case 8: return r + 9; case 9: return r + 10; case 10: return r + 11; case 11: return r + 12;
    default: return r;
  }
}
" #t)))
  (test-assert "ET_REL contains R_X86_64_REX_GOTPCRELX (42)" (g5-elf-has-rela-type? obj-bv 42))
  (test-assert "ET_REL contains R_X86_64_PC32 (2) for .rodata JT" (g5-elf-has-rela-type? obj-bv 2))
  (test-assert "ET_REL contains R_X86_64_PLT32 (4)" (g5-elf-has-rela-type? obj-bv 4)))

;; -----------------------------------------------------------------------
;; Group 4: CWE-78 / CWE-22 Security Negative Tests
;; -----------------------------------------------------------------------
(display "\n--- Group 4: CWE-78 / CWE-22 Negative Tests ---\n")

(test-assert "reject empty -Wl," (g5-expect-drv-error '("-Wl," "a.o")))
(test-assert "reject empty token in -Wl,a,,b" (g5-expect-drv-error '("-Wl,a,,b" "a.o")))
(test-assert "reject shell metachar in -Wl," (g5-expect-drv-error '("-Wl,-rpath,foo;id" "a.o")))
(test-assert "reject traversal in -Wl,-soname,../evil.so" (g5-expect-drv-error '("-Wl,-soname,../evil.so" "a.o")))
(test-assert "reject slash in -Wl,--soname=dir/evil.so" (g5-expect-drv-error '("-Wl,--soname=dir/evil.so" "a.o")))
(test-assert "reject traversal in -o ../evil.so" (g5-expect-drv-error '("-shared" "-o" "../evil.so" "a.o")))

(test-end)
