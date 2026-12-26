;;; =======================================================================
;;; Proteus C99 Frontend: C11 Core Syntax & Semantics Unit Tests (Issue #1257)
;;; Verifies:
;;;   1. -std=c99 / -std=c11 / -std=gnu11 / -std=c89 dynamic __STDC_VERSION__ & __STDC_NO_THREADS__
;;;   2. __has_builtin / __has_attribute / __has_feature / __has_extension & defined(__has_*)
;;;   3. _Static_assert (2-arg & 1-arg, file/block/struct/union) & <assert.h> static_assert
;;;   4. _Alignas & <stdalign.h>, _Noreturn & <stdnoreturn.h>
;;;   5. _Generic (types, array decay, default, nested, CTFE, side-effect-free ctrl)
;;;   6. Identical typedef redefinition (C11) & array completion
;;;   7. L/u8/u/U string & char literals, UCNs, concat rules, sizeof/_Alignof, array init
;;;   8. Fail-Closed negative checks (C99-SEMA-006/007/008/001, C99-LEX-003)
;;; =======================================================================

(define *c11-pass* (cons 0 '()))
(define *c11-fail* (cons 0 '()))

(define (c11-check name pred)
  (if pred
      (set-car! *c11-pass* (+ (car *c11-pass*) 1))
      (begin
        (set-car! *c11-fail* (+ (car *c11-fail*) 1))
        (display "[FAIL] ")
        (display name)
        (newline))))

(define (c11-expect-err name code-substr thunk)
  (let ((caught
         (guard (ex (else (list 'err ex)))
           (thunk)
           '(ok))))
    (c11-check name
               (and (eq? (car caught) 'err)
                    (let* ((p (open-output-string)))
                      (write (cadr caught) p)
                      (let ((s (get-output-string p)))
                        (if code-substr
                            (string-contains? s code-substr)
                            #t)))))))

(define (c11-pp-std src std-sym)
  (let ((ctx (make-default-cpp-context)))
    (cpp-set-c-std! ctx std-sym)
    (let ((toks (cpp-preprocess-string src "test.c" ctx)))
      (c-tokens->source-string toks))))

(define (c11-analyze src . maybe-std)
  (let* ((std-sym (if (pair? maybe-std) (car maybe-std) 'c11))
         (ctx (make-default-cpp-context)))
    (cpp-set-c-std! ctx std-sym)
    (let* ((toks (cpp-preprocess-string src "test.c" ctx))
           (ast (parse-c99-tokens toks "test.c")))
      (verify-c99-ast ast)
      (c99-analyze-program ast))))

(display "=== [Test Suite: C11 Core Syntax & Semantics (Issue #1257)] ===\n")

;; 1. Dynamic __STDC_VERSION__ & __STDC_NO_THREADS__
(display "--- Group 1: Language Standard Macros & Feature Queries ---\n")
(let ((s99 (c11-pp-std "long v = __STDC_VERSION__;\n" 'c99))
      (s11 (c11-pp-std "long v = __STDC_VERSION__;\n" 'c11))
      (sg11 (c11-pp-std "long v = __STDC_VERSION__;\n" 'gnu11))
      (s89 (c11-pp-std "#ifdef __STDC_VERSION__\nint bad = 1;\n#else\nint ok = 1;\n#endif\n" 'c89))
      (sthr (c11-pp-std "#if defined(__STDC_NO_THREADS__) && (__STDC_NO_THREADS__ == 1) && !defined(__STDC_NO_VLA__)\nint ok = 1;\n#endif\n" 'c11)))
  (c11-check "1.1 -std=c99 __STDC_VERSION__ = 199901L" (string-contains? s99 "199901L"))
  (c11-check "1.2 -std=c11 __STDC_VERSION__ = 201112L" (string-contains? s11 "201112L"))
  (c11-check "1.3 -std=gnu11 __STDC_VERSION__ = 201112L" (string-contains? sg11 "201112L"))
  (c11-check "1.4 -std=c89 undefines __STDC_VERSION__" (string-contains? s89 "ok"))
  (c11-check "1.5 -std=c11 sets __STDC_NO_THREADS__=1 and keeps VLA" (string-contains? sthr "ok")))

;; 2. __has_builtin / __has_attribute / __has_feature / __has_extension
(let ((hq (c11-pp-std
           (string-append
            "#define Q __builtin_expect\n"
            "#if defined(__has_builtin) && __has_builtin(__builtin_expect) && __has_builtin(Q) && !__has_builtin(__builtin_no_such_thing)\n"
            "#if defined(__has_attribute) && __has_attribute(__noreturn__) && __has_attribute(aligned) && !__has_attribute(bogus_attr)\n"
            "#if defined(__has_feature) && __has_feature(c_static_assert) && __has_feature(c_generic_selections) && !__has_feature(c_thread_local)\n"
            "#if defined(__has_extension) && __has_extension(c_alignas)\n"
            "int feat_ok = 1;\n"
            "#endif\n#endif\n#endif\n#endif\n")
           'c11)))
  (c11-check "2.1 __has_* allowlists and defined(__has_*)" (string-contains? hq "feat_ok")))

(c11-expect-err "2.2 malformed __has_builtin syntax fails closed" "C99-CPP-004"
                (lambda () (c11-pp-std "#if __has_builtin(123)\n#endif\n" 'c11)))

;; 3. _Static_assert + <assert.h> static_assert
(display "--- Group 2: _Static_assert, _Alignas, _Noreturn, typedef ---\n")
(c11-check "3.1 _Static_assert file/block/struct/union + <assert.h>"
           (pair? (c11-analyze
                   (string-append
                    "#include <assert.h>\n"
                    "_Static_assert(sizeof(int) == 4, \"int is 4\");\n"
                    "_Static_assert(1);\n"
                    "static_assert(sizeof(long) == 8, \"lp64\");\n"
                    "struct S { _Static_assert(1, \"in struct\"); int x; };\n"
                    "union U { _Static_assert(2 > 1); int a; double b; };\n"
                    "int f(void) { _Static_assert(sizeof(struct S) == 4, \"ok\"); return 0; }\n"))))

(c11-expect-err "3.2 _Static_assert(0, msg) fails closed" "C99-SEMA-007"
                (lambda () (c11-analyze "_Static_assert(0, \"must fail\");\n")))
(c11-expect-err "3.3 _Static_assert non-const fails closed" "C99-SEMA-007"
                (lambda () (c11-analyze "int g = 1; _Static_assert(g, \"non-const\");\n")))

;; 4. _Alignas & <stdalign.h>
(c11-check "4.1 _Alignas valid usages + <stdalign.h>"
           (pair? (c11-analyze
                   (string-append
                    "#include <stdalign.h>\n"
                    "struct A { alignas(32) int x; int y; };\n"
                    "_Static_assert(alignof(struct A) == 32, \"align 32\");\n"
                    "_Static_assert(sizeof(struct A) == 32, \"size 32\");\n"
                    "_Static_assert(__alignas_is_defined == 1, \"macro\");\n"
                    "_Alignas(0) int noop = 1;\n"
                    "_Alignas(double) char d8;\n"
                    "_Alignas(64) int g64 = 7;\n"))))

(c11-expect-err "4.2 _Alignas non-power-of-2 fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Alignas(3) int x;\n")))
(c11-expect-err "4.3 _Alignas negative fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Alignas(-8) int x;\n")))
(c11-expect-err "4.4 _Alignas > 65536 fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Alignas(131072) int x;\n")))
(c11-expect-err "4.5 _Alignas below natural alignment fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Alignas(1) int x;\n")))
(c11-expect-err "4.6 _Alignas on typedef fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "typedef _Alignas(16) int myi;\n")))
(c11-expect-err "4.7 _Alignas on function fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Alignas(16) void foo(void) {}\n")))
(c11-expect-err "4.8 _Alignas on bitfield fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "struct B { _Alignas(8) int b : 3; };\n")))
(c11-expect-err "4.9 _Alignas on param fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "void foo(_Alignas(16) int x) {}\n")))

;; 5. _Noreturn & <stdnoreturn.h>
(c11-check "5.1 _Noreturn & <stdnoreturn.h> valid"
           (pair? (c11-analyze
                   (string-append
                    "#include <stdnoreturn.h>\n"
                    "extern void exit(int);\n"
                    "_Noreturn void die1(void) { exit(1); }\n"
                    "noreturn void die2(void);\n"))))
(c11-expect-err "5.2 _Noreturn on non-function variable fails closed" "C99-SEMA-006"
                (lambda () (c11-analyze "_Noreturn int x = 1;\n")))

;; 6. Identical typedef redefinition (C11)
(c11-check "6.1 identical typedef redefinition & array completion"
           (pair? (c11-analyze
                   (string-append
                    "typedef int I;\n"
                    "typedef int I;\n"
                    "typedef struct S { int a; } S;\n"
                    "typedef struct S S;\n"
                    "typedef int (*fp_t)(int);\n"
                    "typedef int (*fp_t)(int);\n"
                    "typedef int arr_t[];\n"
                    "typedef int arr_t[4];\n"
                    "_Static_assert(sizeof(arr_t) == 16, \"completed\");\n"))))
(c11-expect-err "6.2 conflicting typedef redefinition fails closed" "C99-SEMA-001"
                (lambda () (c11-analyze "typedef int T;\ntypedef long T;\n")))

;; 7. _Generic
(display "--- Group 3: _Generic & Wide/UTF Literals ---\n")
(c11-check "7.1 _Generic selection in CTFE & nested & wide strings"
           (pair? (c11-analyze
                   (string-append
                    "#define KIND(x) _Generic((x), int: 1, unsigned int: 2, double: 3, char*: 4, int*: 5, default: 9)\n"
                    "_Static_assert(KIND(1) == 1, \"int\");\n"
                    "_Static_assert(KIND(1u) == 2, \"uint\");\n"
                    "_Static_assert(KIND(1.0) == 3, \"double\");\n"
                    "_Static_assert(KIND(\"hi\") == 4, \"cstr\");\n"
                    "_Static_assert(KIND(L\"hi\") == 5, \"wstr\");\n"
                    "_Static_assert(KIND(1.0f) == 9, \"default\");\n"
                    "int arr[4];\n"
                    "_Static_assert(_Generic(arr, int*: 1, default: 0) == 1, \"decay\");\n"))))

(c11-expect-err "7.2 _Generic duplicate type fails closed" "C99-SEMA-008"
                (lambda () (c11-analyze "int x = _Generic(1, int: 1, int: 2);\n")))
(c11-expect-err "7.3 _Generic duplicate default fails closed" "C99-SEMA-008"
                (lambda () (c11-analyze "int x = _Generic(1, default: 1, default: 2);\n")))
(c11-expect-err "7.4 _Generic no match without default fails closed" "C99-SEMA-008"
                (lambda () (c11-analyze "int x = _Generic(1.0f, int: 1, double: 2);\n")))
(c11-expect-err "7.5 _Generic incomplete type fails closed" "C99-SEMA-008"
                (lambda () (c11-analyze "struct Inc; int x = _Generic(1, struct Inc: 1, default: 2);\n")))

;; 8. Wide / UTF literals + identifiers named u/U/L/u8
(c11-check "8.1 L/u8/u/U literals, sizeof/_Alignof, concat, array init, ident u/U/L/u8"
           (pair? (c11-analyze
                   (string-append
                    "typedef int wchar_t;\n"
                    "typedef unsigned short char16_t;\n"
                    "typedef unsigned int char32_t;\n"
                    "_Static_assert(sizeof(L\"ab\") == 12, \"wide sizeof\");\n"
                    "_Static_assert(_Alignof(L\"ab\") == 4, \"wide align\");\n"
                    "_Static_assert(sizeof(u8\"ab\") == 3, \"u8 sizeof\");\n"
                    "_Static_assert(sizeof(u\"ab\") == 6, \"u16 sizeof\");\n"
                    "_Static_assert(sizeof(u\"\\U0001F600\") == 6, \"u16 surrogate pair\");\n"
                    "_Static_assert(_Alignof(u\"ab\") == 2, \"u16 align\");\n"
                    "_Static_assert(sizeof(U\"ab\") == 12, \"u32 sizeof\");\n"
                    "_Static_assert(sizeof(L\"a\" \"b\") == 12, \"wide concat\");\n"
                    "const wchar_t *wp = L\"hello\";\n"
                    "const char16_t *u16p = u\"hi\";\n"
                    "const char32_t *u32p = U\"hi\";\n"
                    "const char *u8p = u8\"hi\";\n"
                    "wchar_t wa[] = L\"abc\";\n"
                    "char16_t sa[] = u\"ab\";\n"
                    "char32_t da[] = U\"ab\";\n"
                    "int u = 1, U = 2, L = 3, u8 = 4;\n"
                    "int sum(void) { return u + U + L + u8; }\n"))))

(c11-expect-err "8.2 incompatible string prefixes fail closed" "C99-LEX-003"
                (lambda () (c11-analyze "void *p = L\"a\" u\"b\";\n")))
(c11-expect-err "8.3 invalid surrogate \\uD800 fails closed" "C99-LEX-003"
                (lambda () (c11-analyze "const char *p = \"\\uD800\";\n")))
(c11-expect-err "8.4 out-of-range \\U00110000 fails closed" "C99-LEX-003"
                (lambda () (c11-analyze "const char *p = \"\\U00110000\";\n")))
(c11-expect-err "8.5 u'\\U0001F600' exceeds BMP fails closed" "C99-LEX-003"
                (lambda () (c11-analyze "unsigned short c = u'\\U0001F600';\n")))

(display "-------------------------------------------------------\n")
(display " [RESULT] C11 Core Syntax & Semantics (Issue #1257): ")
(display (car *c11-pass*))
(display " passed, ")
(display (car *c11-fail*))
(display " failed\n")
(display "-------------------------------------------------------\n")
(if (> (car *c11-fail*) 0)
    (exit 1))
