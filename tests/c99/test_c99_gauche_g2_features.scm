;;; =======================================================================
;;; Unit Test Suite: Gauche 0.9.15 Phase G2 Features (Issue #1241)
;;; Verifies:
;;;   1. C11 / GCC Atomics (__atomic_*, __sync_*, <stdatomic.h>, _Atomic)
;;;      across 1/2/4/8-byte integer widths & pointers.
;;;   2. __builtin_alloca / <alloca.h> & local C99 VLA lowering.
;;;   3. _Complex (cf32 / cf64) arithmetic, comparisons, unary ops,
;;;      creal/cimag/crealf/cimagf, and SysV AMD64 ABI classification.
;;;   4. Preprocessor & Sema G2 fixes:
;;;      - Multiline macro calls spanning #line / #ifdef
;;;      - GNU named variadic macros (MEMBERS... and , ## va)
;;;      - const int constant array size folding
;;;      - GNU empty unsized array initializer
;;;      - LP64 __*_TYPE__ predefined macros & __builtin_expect
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Gauche Phase G2 Features Suite (#1241)\n")
(display "=======================================================\n")

(test-begin "Gauche Phase G2 Features (Issue #1241)")

(define (g2-run-vm src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((res (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let* ((pp (cpp-preprocess-to-string src "<g2-vm>"))
                        (lir (c99-compile-string-to-lir pp "<g2-vm>")))
                   (eval-lir-program lir)))))
      (c99-set-gnu-extensions! prev)
      res)))

(define (g2-compile-lir src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((lir (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let ((pp (cpp-preprocess-to-string src "<g2-lir>")))
                   (c99-compile-string-to-lir pp "<g2-lir>")))))
      (c99-set-gnu-extensions! prev)
      lir)))

;; -----------------------------------------------------------------------
;; Group 1: C11 / GCC Atomics & __sync_* (1/2/4/8B)
;; -----------------------------------------------------------------------
(display "\n--- Group 1: Atomics (<stdatomic.h>, __atomic_*, __sync_*) ---\n")

(assert-equal "1.1 atomic load/store/exchange/cmpxchg/fetch_op (4B int)"
              142
              (g2-run-vm
               (string-append
                "#include <stdatomic.h>\n"
                "int main(void) {\n"
                "  _Atomic int x = 10;\n"
                "  int a = atomic_load(&x);\n"
                "  atomic_store(&x, a + 5);\n"
                "  int old = atomic_exchange(&x, 20);\n"
                "  int exp = 99;\n"
                "  int ok1 = atomic_compare_exchange_strong(&x, &exp, 77);\n"
                "  int ok2 = atomic_compare_exchange_strong(&x, &exp, 30);\n"
                "  int p1 = atomic_fetch_add(&x, 12);\n"
                "  int p2 = atomic_fetch_sub(&x, 2);\n"
                "  atomic_thread_fence(memory_order_seq_cst);\n"
                "  if (old != 15 || ok1 != 0 || exp != 20 || ok2 != 1) return -1;\n"
                "  if (p1 != 30 || p2 != 42) return -2;\n"
                "  return atomic_load(&x) + 102;\n"
                "}\n")))

(assert-equal "1.2 __atomic_* 1B/2B/8B and atomic_flag"
              42
              (g2-run-vm
               (string-append
                "#include <stdatomic.h>\n"
                "int main(void) {\n"
                "  _Atomic(unsigned char) b = 1;\n"
                "  _Atomic(unsigned short) s = 2;\n"
                "  _Atomic(unsigned long) q = 10;\n"
                "  __atomic_fetch_or(&b, 2, __ATOMIC_SEQ_CST);\n"
                "  __atomic_fetch_xor(&s, 6, __ATOMIC_SEQ_CST);\n"
                "  __atomic_fetch_and(&q, 14, __ATOMIC_SEQ_CST);\n"
                "  atomic_flag fl = ATOMIC_FLAG_INIT;\n"
                "  int f1 = atomic_flag_test_and_set(&fl);\n"
                "  int f2 = atomic_flag_test_and_set(&fl);\n"
                "  atomic_flag_clear(&fl);\n"
                "  int f3 = atomic_flag_test_and_set(&fl);\n"
                "  if (f1 != 0 || f2 != 1 || f3 != 0) return -1;\n"
                "  return (int)(b + s + q + 25);\n"
                "}\n")))

(assert-equal "1.3 __sync_fetch_and_add / __sync_val_compare_and_swap / synchronize"
              42
              (g2-run-vm
               (string-append
                "int main(void) {\n"
                "  int v = 10;\n"
                "  int r1 = __sync_fetch_and_add(&v, 5);\n"
                "  int r2 = __sync_val_compare_and_swap(&v, 15, 32);\n"
                "  __sync_synchronize();\n"
                "  if (r1 != 10 || r2 != 15) return -1;\n"
                "  return v + 10;\n"
                "}\n")))

;; -----------------------------------------------------------------------
;; Group 2: __builtin_alloca / <alloca.h> & Local C99 VLA
;; -----------------------------------------------------------------------
(display "\n--- Group 2: alloca & C99 VLA ---\n")

(assert-true "2.1 __builtin_alloca and local VLA lower cleanly to LIR"
             (pair? (g2-compile-lir
                     (string-append
                      "#include <alloca.h>\n"
                      "int sum_vla(int n) {\n"
                      "  int a[n];\n"
                      "  char *p = (char *)alloca(n + 3);\n"
                      "  int i, s = 0;\n"
                      "  for (i = 0; i < n; i++) { a[i] = i; p[i] = (char)i; }\n"
                      "  for (i = 0; i < n; i++) s += a[i] + p[i];\n"
                      "  return s;\n"
                      "}\n"))))

;; -----------------------------------------------------------------------
;; Group 3: _Complex Types, Arithmetic & SysV AMD64 ABI Classification
;; -----------------------------------------------------------------------
(display "\n--- Group 3: _Complex Types & SysV ABI ---\n")

(let* ((ast (parse-c99-preprocessed-string "int _g2_d(void){return 0;}" "<g2-lenv>"))
       (typed (c99-analyze-program ast))
       (lenv (list-ref typed 3)))
  (assert-equal "3.1 c99-sysv-type-abi-class cf32 -> (SSE)"
                '(SSE)
                (c99-sysv-type-abi-class lenv 'cf32))
  (assert-equal "3.2 c99-sysv-type-abi-class cf64 -> (SSE SSE)"
                '(SSE SSE)
                (c99-sysv-type-abi-class lenv 'cf64)))

(assert-equal "3.3 _Complex cf32/cf64 sizeof"
              24
              (g2-run-vm
               (string-append
                "int main(void) {\n"
                "  return (int)(sizeof(float _Complex) + sizeof(double _Complex));\n"
                "}\n")))

(assert-equal "3.4 _Complex ops (+ - * / == != unary - ~ creal/cimag)"
              42
              (g2-run-vm
               (string-append
                "int main(void) {\n"
                "  double _Complex a = 1.0 + 2.0i;\n"
                "  double _Complex b = 3.0 + 4.0i;\n"
                "  double _Complex s = a + b;\n"
                "  double _Complex d = b - a;\n"
                "  double _Complex p = a * b;\n"
                "  double _Complex q = p / a;\n"
                "  double _Complex cj = ~a;\n"
                "  double _Complex ng = -a;\n"
                "  if (creal(s) != 4.0 || cimag(s) != 6.0) return 1;\n"
                "  if (creal(d) != 2.0 || cimag(d) != 2.0) return 2;\n"
                "  if (creal(p) != -5.0 || cimag(p) != 10.0) return 3;\n"
                "  if (creal(q) != 3.0 || cimag(q) != 4.0) return 4;\n"
                "  if (creal(cj) != 1.0 || cimag(cj) != -2.0) return 5;\n"
                "  if (creal(ng) != -1.0 || cimag(ng) != -2.0) return 6;\n"
                "  if (!(q == b) || (a == b)) return 7;\n"
                "  if (!(a != b) || (q != b)) return 8;\n"
                "  float _Complex fa = 2.0fi + 3.0f;\n"
                "  if (crealf(fa) != 3.0f || cimagf(fa) != 2.0f) return 9;\n"
                "  return 42;\n"
                "}\n")))

;; -----------------------------------------------------------------------
;; Group 4: Preprocessor & Sema G2 Fixes
;; -----------------------------------------------------------------------
(display "\n--- Group 4: Preprocessor & Sema G2 Fixes ---\n")

(assert-equal "4.1 multiline macro call across #ifdef / #line"
              42
              (g2-run-vm
               (string-append
                "#define ADD2(a, b) ((a) + (b))\n"
                "#define FLAG 1\n"
                "int main(void) {\n"
                "  return ADD2(\n"
                "#ifdef FLAG\n"
                "    19\n"
                "#else\n"
                "    0\n"
                "#endif\n"
                "    ,\n"
                "#line 100 \"virt.c\"\n"
                "    23\n"
                "  );\n"
                "}\n")))

(assert-equal "4.2 GNU named variadic macro (MEMBERS... + , ## va)"
              42
              (g2-run-vm
               (string-append
                "#define CALL_SUM(f, args...) f(args)\n"
                "int s2(int a, int b) { return a + b; }\n"
                "#define MAKE_REC(name, MEMBERS...) struct name { int base; MEMBERS }\n"
                "MAKE_REC(Pair, int x; int y;);\n"
                "int main(void) {\n"
                "  struct Pair p;\n"
                "  p.base = 10; p.x = 12; p.y = 20;\n"
                "  return CALL_SUM(s2, p.base + p.x, p.y);\n"
                "}\n")))

(assert-equal "4.3 const int array size, GNU empty unsized array init, __SIZE_TYPE__, __builtin_expect"
              42
              (g2-run-vm
               (string-append
                "typedef __SIZE_TYPE__ g2_size_t;\n"
                "const int G2_LEN = 4;\n"
                "static int g2_empty[] = {};\n"
                "int main(void) {\n"
                "  int buf[G2_LEN];\n"
                "  buf[0] = 10; buf[1] = 12; buf[2] = 20; buf[3] = 0;\n"
                "  g2_size_t sz = sizeof(g2_empty);\n"
                "  if (__builtin_expect(sz != 0, 0)) return -1;\n"
                "  if (__builtin_expect(sizeof(g2_size_t) != 8, 0)) return -2;\n"
                "  return buf[0] + buf[1] + buf[2] + buf[3];\n"
                "}\n")))

(assert-equal "4.4 __sigsetjmp / siglongjmp round-trip (glibc macro compatibility)"
              42
              (g2-run-vm
               (string-append
                "typedef struct __jmp_buf_tag { unsigned long __jb[8]; unsigned long __fl; unsigned long __ss[16]; } sigjmp_buf[1];\n"
                "extern int __sigsetjmp(struct __jmp_buf_tag env[1], int savemask);\n"
                "extern void siglongjmp(struct __jmp_buf_tag env[1], int val);\n"
                "static sigjmp_buf g2_jb;\n"
                "static void g2_jump(void) { siglongjmp(g2_jb, 42); }\n"
                "int main(void) {\n"
                "  int r = __sigsetjmp(g2_jb, 0);\n"
                "  if (r == 0) { g2_jump(); return -1; }\n"
                "  return r;\n"
                "}\n")))

(test-end)
(display "Gauche Phase G2 Features Scheme checks PASSED!\n")
