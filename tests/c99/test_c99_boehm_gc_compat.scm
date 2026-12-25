;;; =======================================================================
;;; Unit Test Suite: Boehm GC 8.2.4 C99 Compatibility (Issue #1243)
;;; Verifies:
;;;   1. GNU '$' in identifiers (e.g. gcconfig.h Image$$ZI$$ZI$$Base[]).
;;;   2. Predefined __int128_t / __uint128_t 16-byte storage typedefs.
;;;   3. GNU zero-length arrays T a[0] (allowed in GNU mode, rejected in
;;;      strict -std=c99; negative sizes a[-1] always rejected C99-SEMA-005).
;;;   4. __builtin_frame_address(0) & __builtin_return_address(0) lowering
;;;      and non-zero level rejection (C99-SEMA-001).
;;;   5. asm volatile("" ::: "memory") compiler barrier & volatile ordering.
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Boehm GC C99 Compatibility Suite (#1243)\n")
(display "=======================================================\n")

(test-begin "Boehm GC C99 Compatibility (Issue #1243)")

(define (g4-run-vm src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((res (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let* ((pp (cpp-preprocess-to-string src "<g4-vm>"))
                        (lir (c99-compile-string-to-lir pp "<g4-vm>")))
                   (eval-lir-program lir)))))
      (c99-set-gnu-extensions! prev)
      res)))

(define (g4-expect-err-code src gnu? code)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! gnu?)
    (let ((res (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (and (pair? ex)
                             (pair? (cdr ex))
                             (equal? (cadr ex) code))))
                 (let ((pp (cpp-preprocess-to-string src "<g4-err>")))
                   (c99-compile-string-to-lir pp "<g4-err>"))
                 (c99-set-gnu-extensions! prev)
                 #f)))
      res)))

(define (g4-compile-lir src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((lir (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let ((pp (cpp-preprocess-to-string src "<g4-lir>")))
                   (c99-compile-string-to-lir pp "<g4-lir>")))))
      (c99-set-gnu-extensions! prev)
      lir)))

(define (g4-lir-has-asm? tree substr)
  (cond
    ((not (pair? tree)) #f)
    ((and (eq? (car tree) '%inline-asm)
          (pair? (cdr tree))
          (string? (cadr tree))
          (string=? (cadr tree) substr))
     #t)
    (else
     (or (g4-lir-has-asm? (car tree) substr)
         (g4-lir-has-asm? (cdr tree) substr)))))

;; -----------------------------------------------------------------------
;; Group 1: GNU '$' in Identifiers & __int128_t / __uint128_t
;; -----------------------------------------------------------------------
(display "\n--- Group 1: GNU '$' Identifiers & __int128_t / __uint128_t ---\n")

(assert-equal "1.1 GNU '$' in identifier declaration and access"
              42
              (g4-run-vm
               (string-append
                "int foo$bar$1 = 40;\n"
                "int $baz(int x) { return x + 2; }\n"
                "int main(void) { return $baz(foo$bar$1); }\n")))

(assert-true "1.2 extern Image$$ZI$$ZI$$Base[] parses and lowers cleanly"
             (pair? (g4-compile-lir
                     "extern unsigned char Image$$ZI$$ZI$$Base[];\nunsigned char *f(void) { return Image$$ZI$$ZI$$Base; }\n")))

(assert-equal "1.3 __int128_t and __uint128_t have 16-byte storage layout"
              42
              (g4-run-vm
               (string-append
                "struct s128 { __int128_t a; __uint128_t b; int tag; };\n"
                "int main(void) {\n"
                "  if (sizeof(__int128_t) != 16) return 1;\n"
                "  if (sizeof(__uint128_t) != 16) return 2;\n"
                "  if (sizeof(struct s128) < 36) return 3;\n"
                "  return 42;\n"
                "}\n")))

;; -----------------------------------------------------------------------
;; Group 2: GNU Zero-Length Arrays T a[0]
;; -----------------------------------------------------------------------
(display "\n--- Group 2: GNU Zero-Length Arrays ---\n")

(assert-equal "2.1 GNU zero-length array T a[0] allowed in GNU mode"
              42
              (g4-run-vm
               (string-append
                "struct zhdr { int len; unsigned char data[0]; };\n"
                "int main(void) {\n"
                "  if (sizeof(struct zhdr) != 4) return 1;\n"
                "  return 42;\n"
                "}\n")))

(assert-true "2.2 zero-length array T a[0] rejected in strict -std=c99"
             (g4-expect-err-code
              "struct zhdr { int len; unsigned char data[0]; };\n"
              #f
              "C99-SEMA-005"))

(assert-true "2.3 negative array size a[-1] rejected in GNU mode (GC_STATIC_ASSERT)"
             (g4-expect-err-code
              "typedef char chk[-1];\n"
              #t
              "C99-SEMA-005"))

;; -----------------------------------------------------------------------
;; Group 3: __builtin_frame_address(0) & __builtin_return_address(0)
;; -----------------------------------------------------------------------
(display "\n--- Group 3: Frame/Return Address Builtins & Barriers ---\n")

(let ((lir (g4-compile-lir
            (string-append
             "void *get_fp(void) { return __builtin_frame_address(0); }\n"
             "void *get_ra(void) { return __builtin_return_address(0); }\n"))))
  (assert-true "3.1 __builtin_frame_address(0) lowers to mov rax, rbp"
               (g4-lir-has-asm? lir "mov rax, rbp"))
  (assert-true "3.2 __builtin_return_address(0) lowers to mov rax, [rbp + 8]"
               (g4-lir-has-asm? lir "mov rax, [rbp + 8]")))

(assert-true "3.3 __builtin_frame_address(1) rejected with C99-SEMA-001"
             (g4-expect-err-code
              "void *f(void) { return __builtin_frame_address(1); }\n"
              #t
              "C99-SEMA-001"))

(assert-true "3.4 __builtin_return_address(1) rejected with C99-SEMA-001"
             (g4-expect-err-code
              "void *f(void) { return __builtin_return_address(1); }\n"
              #t
              "C99-SEMA-001"))

(assert-equal "3.5 asm volatile(\"\" ::: \"memory\") and volatile ordering compile cleanly"
              42
              (g4-run-vm
               (string-append
                "static volatile int g_v = 0;\n"
                "int main(void) {\n"
                "  g_v = 20;\n"
                "  __asm__ __volatile__(\"\" : : : \"memory\");\n"
                "  g_v = g_v + 22;\n"
                "  return g_v;\n"
                "}\n")))

(test-end)
