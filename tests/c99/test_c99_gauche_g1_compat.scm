;;; =======================================================================
;;; Unit Test Suite: Gauche 0.9.15 Phase G1 Compatibility (Issue #1022)
;;; Verifies:
;;;   1. GNU C imaginary float suffixes (1.0fi, 1.0iF, 1.0if, 1.0i, 1.0j, 1.0li, 0x1p0fi)
;;;      and C99-LEX-003 rejection of invalid suffix (1.0fx).
;;;   2. sigsetjmp / siglongjmp accepting struct __jmp_buf_tag[1], while
;;;      rejecting undersized buffers and wrong types with C99-JMP-001.
;;;   3. Gated GNU C void* byte arithmetic (stride 1, *vp/vp[i] still rejected)
;;;      and POSIX dlsym void* <-> function pointer conversion, while strict
;;;      ISO C99 mode keeps rejecting them.
;;;   4. Built-in minimal headers: <stdatomic.h>, <alloca.h>, <sys/stat.h>.
;;;   5. Driver configure-compat flags & CWE-78 / CWE-22 fail-closed checks.
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Gauche Phase G1 Compatibility Suite (#1022)\n")
(display "=======================================================\n")

(test-begin "Gauche Phase G1 Compatibility (Issue #1022)")

(define (g1-expect-sema-err err-code src gnu?)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! gnu?)
    (let ((ok (guard (ex
                      ((and (pair? ex) (pair? (cdr ex)) (equal? (cadr ex) err-code))
                       #t)
                      (else
                       (display "  [UNEXPECTED] expected ") (display err-code)
                       (display ", got: ") (write ex) (newline)
                       #f))
                (let* ((ast (parse-c99-preprocessed-string src "<g1-err>"))
                       (typed (c99-analyze-program ast)))
                  (c99-lower-to-lir typed)
                  #f))))
      (c99-set-gnu-extensions! prev)
      ok)))

(define (g1-expect-lex-err err-code src)
  (guard (ex
          ((and (pair? ex) (pair? (cdr ex)) (equal? (cadr ex) err-code))
           #t)
          (else
           (display "  [UNEXPECTED LEX] expected ") (display err-code)
           (display ", got: ") (write ex) (newline)
           #f))
    (c-tokenize-string src "<g1-lex>")
    #f))

(define (g1-expect-drv-err err-code argv)
  (guard (ex
          ((and (pair? ex) (pair? (cdr ex)) (equal? (cadr ex) err-code))
           #t)
          (else
           (display "  [UNEXPECTED DRV] expected ") (display err-code)
           (display ", got: ") (write ex) (newline)
           #f))
    (parse-c-driver-args argv)
    #f))

(define (g1-run-vm src gnu?)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! gnu?)
    (let ((res (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let* ((lir (c99-compile-string-to-lir src "<g1-vm>")))
                   (eval-lir-program lir)))))
      (c99-set-gnu-extensions! prev)
      res)))

;; -----------------------------------------------------------------------
;; Group 1: GNU C Imaginary Float Literals
;; -----------------------------------------------------------------------
(display "\n--- Group 1: Imaginary Float Literals ---\n")

(let ((toks (c-tokenize-string "1.0fi 1.0iF 1.0if 1.0i 1.0j 1.0li 2.5Li 0x1p0fi" "<g1-im>")))
  (assert-equal "1.1 eight float tokens + eof" 9 (length toks))
  (assert-equal "1.2 1.0fi is float-lit" 'float-lit (c-token-kind (list-ref toks 0)))
  (assert-equal "1.3 1.0iF is float-lit" 'float-lit (c-token-kind (list-ref toks 1)))
  (assert-equal "1.4 1.0if is float-lit" 'float-lit (c-token-kind (list-ref toks 2)))
  (assert-equal "1.5 1.0i is float-lit"  'float-lit (c-token-kind (list-ref toks 3)))
  (assert-equal "1.6 1.0j is float-lit"  'float-lit (c-token-kind (list-ref toks 4)))
  (assert-equal "1.7 1.0li is float-lit" 'float-lit (c-token-kind (list-ref toks 5)))
  (assert-equal "1.8 2.5Li is float-lit" 'float-lit (c-token-kind (list-ref toks 6)))
  (assert-equal "1.9 0x1p0fi is float-lit" 'float-lit (c-token-kind (list-ref toks 7))))

(assert-equal "1.10 c99-parse-float-literal 1.0fi -> f32"
              'f32 (cadr (c99-parse-float-literal "1.0fi")))
(assert-equal "1.11 c99-parse-float-literal 1.0if -> f32"
              'f32 (cadr (c99-parse-float-literal "1.0if")))
(assert-equal "1.12 c99-parse-float-literal 1.0iF -> f32"
              'f32 (cadr (c99-parse-float-literal "1.0iF")))
(assert-equal "1.13 c99-parse-float-literal 1.0i -> f64"
              'f64 (cadr (c99-parse-float-literal "1.0i")))
(assert-equal "1.14 c99-parse-float-literal 1.0li -> f64"
              'f64 (cadr (c99-parse-float-literal "1.0li")))
(assert-equal "1.15 c99-parse-float-literal 1.0j -> f64"
              'f64 (cadr (c99-parse-float-literal "1.0j")))
(assert-true "1.16 invalid suffix 1.0fx rejected with C99-LEX-003"
             (g1-expect-lex-err "C99-LEX-003" "double x = 1.0fx;"))

;; -----------------------------------------------------------------------
;; Group 2: sigsetjmp / struct __jmp_buf_tag Compatibility
;; -----------------------------------------------------------------------
(display "\n--- Group 2: sigsetjmp / struct __jmp_buf_tag ---\n")

(let ((src (string-append
            "typedef struct __jmp_buf_tag {\n"
            "  unsigned long __jb[8];\n"
            "  unsigned long __fl;\n"
            "  unsigned long __ss[16];\n"
            "} sigjmp_buf[1];\n"
            "int sigsetjmp(struct __jmp_buf_tag env[1], int savemask);\n"
            "void siglongjmp(struct __jmp_buf_tag env[1], int val);\n"
            "int test_sj(void) {\n"
            "  sigjmp_buf buf;\n"
            "  if (sigsetjmp(buf, 1) == 0) { siglongjmp(buf, 7); }\n"
            "  return 1;\n"
            "}\n")))
  (let* ((ast (parse-c99-preprocessed-string src "<g1-sj>"))
         (typed (c99-analyze-program ast))
         (lir (c99-lower-to-lir typed)))
    (assert-true "2.1 sigsetjmp/siglongjmp with struct __jmp_buf_tag[1] lowers" (pair? lir))))

(assert-true "2.2 undersized struct __jmp_buf_tag[1] still rejected with C99-JMP-001"
             (g1-expect-sema-err
              "C99-JMP-001"
              (string-append
               "typedef struct __jmp_buf_tag { int x; } sigjmp_buf[1];\n"
               "int sigsetjmp(struct __jmp_buf_tag env[1], int savemask);\n"
               "int f(void) { sigjmp_buf b; return sigsetjmp(b, 0); }\n")
              #t))

(assert-true "2.3 int[16] passed to sigsetjmp rejected with C99-JMP-001"
             (g1-expect-sema-err
              "C99-JMP-001"
              "int f(void) { int b[16]; return sigsetjmp(b, 0); }\n"
              #t))

(assert-true "2.4 void* passed to sigsetjmp rejected with C99-JMP-001"
             (g1-expect-sema-err
              "C99-JMP-001"
              "int f(void *p) { return sigsetjmp(p, 0); }\n"
              #t))

;; -----------------------------------------------------------------------
;; Group 3: Gated GNU C void* Arithmetic & dlsym fn_ptr <-> void*
;; -----------------------------------------------------------------------
(display "\n--- Group 3: GNU C void* Arithmetic & dlsym Conversions ---\n")

(assert-equal "3.1 GNU mode void* byte arithmetic stride == 1"
              12
              (g1-run-vm
               (string-append
                "int main(void) {\n"
                "  char buf[16];\n"
                "  void *p1 = buf;\n"
                "  void *p2 = p1 + 3;\n"
                "  p2 = 2 + p2;\n"
                "  p2 += 4;\n"
                "  p2++;\n"
                "  long d1 = p2 - p1;\n"
                "  void *p3 = p2 - 8;\n"
                "  long d2 = p3 - p1;\n"
                "  return (int)(d1 + d2);\n"
                "}\n")
               #t))

(assert-equal "3.2 GNU mode implicit dlsym void* <-> fn_ptr round-trip"
              42
              (g1-run-vm
               (string-append
                "int add10(int x) { return x + 10; }\n"
                "int main(void) {\n"
                "  void *raw = add10;\n"
                "  int (*fn)(int) = raw;\n"
                "  return fn(32);\n"
                "}\n")
               #t))

(assert-true "3.3 GNU mode still rejects *vp dereference with C99-PTR-002"
             (g1-expect-sema-err
              "C99-PTR-002"
              "int f(void *vp) { return *vp; }\n"
              #t))

(assert-true "3.4 GNU mode still rejects vp[0] subscript with C99-PTR-002"
             (g1-expect-sema-err
              "C99-PTR-002"
              "int f(void *vp) { return vp[0]; }\n"
              #t))

(assert-true "3.5 Strict C99 mode rejects vp + 1 with C99-PTR-002"
             (g1-expect-sema-err
              "C99-PTR-002"
              "void *f(void *vp) { return vp + 1; }\n"
              #f))

(assert-true "3.6 Strict C99 mode rejects void* -> fn_ptr with C99-PTR-004"
             (g1-expect-sema-err
              "C99-PTR-004"
              "int f(void *p) { int (*fn)(int) = p; return fn(1); }\n"
              #f))

;; -----------------------------------------------------------------------
;; Group 4: Built-in Minimal Headers (<stdatomic.h>, <alloca.h>, <sys/stat.h>)
;; -----------------------------------------------------------------------
(display "\n--- Group 4: Built-in Headers ---\n")

(let* ((src (string-append
             "#include <stdatomic.h>\n"
             "#include <alloca.h>\n"
             "#include <sys/stat.h>\n"
             "int check_hdrs(void) {\n"
             "  atomic_int ai = ATOMIC_VAR_INIT(3);\n"
             "  atomic_store(&ai, 5);\n"
             "  struct stat st;\n"
             "  st.st_mode = S_IFREG | S_IRUSR;\n"
             "  void *p = alloca(16);\n"
             "  if (!S_ISREG(st.st_mode) || p == 0) return 0;\n"
             "  return atomic_load(&ai);\n"
             "}\n"))
       (pp (cpp-preprocess-to-string src "<g1-hdrs>"))
       (ast (parse-c99-preprocessed-string pp "<g1-hdrs>"))
       (typed (c99-analyze-program ast)))
  (assert-true "4.1 <stdatomic.h>, <alloca.h>, <sys/stat.h> preprocess & analyze" (pair? typed)))

;; -----------------------------------------------------------------------
;; Group 5: Driver configure-compat Flags & Security Gates (CWE-78 / CWE-22)
;; -----------------------------------------------------------------------
(display "\n--- Group 5: Driver CLI & Security Gates ---\n")

(let ((o (parse-c-driver-args '("--version"))))
  (assert-equal "5.1 --version sets version-query" 'version (c-drv-version-query o)))
(let ((o (parse-c-driver-args '("-dumpversion"))))
  (assert-equal "5.2 -dumpversion sets version-query" 'dumpversion (c-drv-version-query o)))
(let ((o (parse-c-driver-args '("-dumpmachine"))))
  (assert-equal "5.3 -dumpmachine sets version-query" 'dumpmachine (c-drv-version-query o)))
(let ((o (parse-c-driver-args '("-x" "c" "-E" "-o" "out.i" "-"))))
  (assert-equal "5.4 stdin '-' input" '("-") (c-drv-inputs o))
  (assert-equal "5.5 -E sets preprocess" 'preprocess (c-drv-mode o))
  (assert-equal "5.6 -o sets out.i" "out.i" (c-drv-output o)))
(let ((o (parse-c-driver-args '("-include" "cfg.h" "-iquote" "incq"
                                "-MD" "-MF" "build/g1.d" "-MT" "t.o" "-MP"
                                "-pthread" "-shared" "-Os"
                                "-fvisibility=hidden" "-Wunknown-gauche-flag"
                                "foo.c"))))
  (assert-equal "5.7 -include recorded" '("cfg.h") (c-drv-force-includes o))
  (assert-equal "5.8 -iquote recorded" '("incq") (c-drv-iquote-dirs o))
  (assert-equal "5.9 -MD recorded" 'MD (c-drv-dep-mode o))
  (assert-equal "5.10 -MF recorded" "build/g1.d" (c-drv-dep-file o))
  (assert-equal "5.11 -MT recorded" "t.o" (c-drv-dep-target o))
  (assert-true "5.12 -MP recorded" (c-drv-dep-phony? o))
  (assert-true "5.13 -pthread recorded" (c-drv-pthread? o))
  (assert-true "5.14 -shared recorded" (c-drv-shared? o))
  (assert-equal "5.15 -Os maps to O2" 2 (c-drv-opt-level o))
  (assert-true "5.16 default gnu-ext? is #t" (c-drv-gnu-ext? o)))
(let ((o (parse-c-driver-args '("-std=c99" "foo.c"))))
  (assert-equal "5.17 -std=c99 disables gnu-ext?" #f (c-drv-gnu-ext? o)))
(let ((o (parse-c-driver-args '("-std=gnu99" "foo.c"))))
  (assert-true "5.18 -std=gnu99 enables gnu-ext?" (c-drv-gnu-ext? o)))

;; Negative security tests (CWE-78 / CWE-22)
(assert-true "5.19 CWE-78: -include with semicolon rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-include" "a.h;id" "foo.c")))
(assert-true "5.20 CWE-78: -MF with semicolon rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-MF" "a.d;id" "foo.c")))
(assert-true "5.21 CWE-78: -W with semicolon rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-Wfoo;id" "foo.c")))
(assert-true "5.22 CWE-78: -iquote with subshell rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-iquote" "$(id)" "foo.c")))
(assert-true "5.23 CWE-22: -MF traversal rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-MF" "../escape.d" "foo.c")))
(assert-true "5.24 -x c++ rejected"
             (g1-expect-drv-err "C99-DRV-002" '("-x" "c++" "foo.c")))

(test-end)
(display "Gauche Phase G1 Compatibility Scheme checks PASSED!\n")
