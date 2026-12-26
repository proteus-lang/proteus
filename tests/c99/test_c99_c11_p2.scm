;;; =======================================================================
;;; Proteus C99 Frontend: CPython 3.12 Phase P2 Unit & Sema Tests (Issue #1258)
;;; Verifies:
;;;   1. __has_builtin for all 18 newly added GNU builtins
;;;   2. __builtin_types_compatible_p (CTFE, _Static_assert, array size, signedness)
;;;   3. __builtin_constant_p (const vs runtime, side-effect-free)
;;;   4. POSIX compat gate (c99-posix-compat): fn-ptr <-> void*, [0] array,
;;;      and strict rejection under -std=c99 -pedantic-errors
;;;   5. _Atomic forbidden types (void, array, function) Fail-Closed
;;;   6. __builtin_{add,sub,mul}_overflow type checks Fail-Closed
;;;   7. Driver flags (-pedantic, -pedantic-errors, -fexcess-precision=*)
;;;      and %c-drv-find-host-cc self-exec guard (CWE-674/CWE-400)
;;; =======================================================================

(define *p2-pass* (cons 0 '()))
(define *p2-fail* (cons 0 '()))

(define (p2-check name pred)
  (if pred
      (set-car! *p2-pass* (+ (car *p2-pass*) 1))
      (begin
        (set-car! *p2-fail* (+ (car *p2-fail*) 1))
        (display "[FAIL] ")
        (display name)
        (newline))))

(define (p2-expect-err name code-substr thunk)
  (let ((caught
         (guard (ex (else (list 'err ex)))
           (thunk)
           '(ok))))
    (p2-check name
              (and (eq? (car caught) 'err)
                   (let ((p (open-output-string)))
                     (write (cadr caught) p)
                     (let ((s (get-output-string p)))
                       (if code-substr
                           (string-contains? s code-substr)
                           #t)))))))

(define (p2-pp-std src std-sym)
  (let ((ctx (make-default-cpp-context)))
    (cpp-set-c-std! ctx std-sym)
    (c-tokens->source-string (cpp-preprocess-string src "p2_test.c" ctx))))

(define (p2-analyze src std-sym gnu? posix?)
  (let ((prev-g (c99-gnu-extensions-enabled?))
        (prev-p (c99-posix-compat-enabled?)))
    (c99-set-gnu-extensions! gnu?)
    (c99-set-posix-compat! posix?)
    (guard (ex (else
                (c99-set-gnu-extensions! prev-g)
                (c99-set-posix-compat! prev-p)
                (raise ex)))
      (let ((ctx (make-default-cpp-context)))
        (cpp-set-c-std! ctx std-sym)
        (let* ((toks (cpp-preprocess-string src "p2_test.c" ctx))
               (ast (parse-c99-tokens toks "p2_test.c")))
          (verify-c99-ast ast)
          (let ((res (c99-analyze-program ast)))
            (c99-set-gnu-extensions! prev-g)
            (c99-set-posix-compat! prev-p)
            res))))))

(display "=== [Test Suite: CPython 3.12 Phase P2 Unit & Sema (Issue #1258)] ===\n")

;; 1. __has_builtin allowlist sync (18 new builtins)
(display "--- Group 1: __has_builtin Allowlist ---\n")
(let ((src (string-append
            "#if __has_builtin(__builtin_clz) && __has_builtin(__builtin_clzl) && __has_builtin(__builtin_clzll)"
            " && __has_builtin(__builtin_ctz) && __has_builtin(__builtin_ctzl) && __has_builtin(__builtin_ctzll)"
            " && __has_builtin(__builtin_popcount) && __has_builtin(__builtin_popcountl) && __has_builtin(__builtin_popcountll)"
            " && __has_builtin(__builtin_bswap16) && __has_builtin(__builtin_bswap32) && __has_builtin(__builtin_bswap64)"
            " && __has_builtin(__builtin_unreachable) && __has_builtin(__builtin_constant_p)"
            " && __has_builtin(__builtin_types_compatible_p)"
            " && __has_builtin(__builtin_add_overflow) && __has_builtin(__builtin_sub_overflow)"
            " && __has_builtin(__builtin_mul_overflow)"
            " && !__has_builtin(__builtin_definitely_missing)\n"
            "int builtins_ok = 1;\n#endif\n")))
  (p2-check "1.1 __has_builtin reports all 18 added builtins"
            (string-contains? (p2-pp-std src 'c11) "builtins_ok")))

;; 2. __builtin_types_compatible_p & __builtin_constant_p
(display "--- Group 2: CTFE (__builtin_types_compatible_p / __builtin_constant_p) ---\n")
(p2-check "2.1 __builtin_types_compatible_p in _Static_assert and array size"
          (pair? (p2-analyze
                  (string-append
                   "typedef int my_i;\n"
                   "_Static_assert(__builtin_types_compatible_p(int, int) == 1, \"same\");\n"
                   "_Static_assert(__builtin_types_compatible_p(const int, int) == 1, \"const ignored\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int, my_i) == 1, \"typedef\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int, unsigned int) == 0, \"sign\");\n"
                   "_Static_assert(__builtin_types_compatible_p(char, unsigned char) == 0, \"char sign\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int[], int[4]) == 1, \"arr\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int[3], int[4]) == 0, \"arr len\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int *, double *) == 0, \"ptr\");\n"
                   "_Static_assert(__builtin_types_compatible_p(int *, void *) == 0, \"ptr void\");\n"
                   "int ok_arr[__builtin_types_compatible_p(int, my_i) ? 4 : -1];\n")
                  'c11 #f #t)))

(p2-check "2.2 __builtin_constant_p CTFE & bitop folding"
          (pair? (p2-analyze
                  (string-append
                   "_Static_assert(__builtin_constant_p(42) == 1, \"int\");\n"
                   "_Static_assert(__builtin_constant_p(1 + 2 * 3) == 1, \"expr\");\n"
                   "_Static_assert(__builtin_constant_p(\"abc\") == 1, \"str\");\n"
                   "_Static_assert(__builtin_clz(1u) == 31, \"clz\");\n"
                   "_Static_assert(__builtin_ctz(8u) == 3, \"ctz\");\n"
                   "_Static_assert(__builtin_popcount(0xF0Fu) == 8, \"pop\");\n"
                   "_Static_assert(__builtin_bswap16(0x1234u) == 0x3412u, \"bs16\");\n"
                   "_Static_assert(__builtin_bswap32(0x12345678u) == 0x78563412u, \"bs32\");\n"
                   "int f(int x) { return __builtin_constant_p(x); }\n")
                  'c11 #f #t)))

;; 3. POSIX compat gate vs strict C99
(display "--- Group 3: POSIX Compat Gate (fn-ptr <-> void*, [0]) ---\n")
(let ((posix-src (string-append
                  "struct Slot { void *pfunc; };\n"
                  "int handler(int x) { return x; }\n"
                  "struct Slot g = { handler };\n"
                  "struct Flex { int n; unsigned char buf[0]; };\n"
                  "int cmp(void *vp) { return vp == handler; }\n"
                  "int (*assign_back(void *vp))(int) { int (*fp)(int) = vp; return fp; }\n")))
  (p2-check "3.1 POSIX compat accepts fn-ptr<->void* & [0] under -std=c11"
            (pair? (p2-analyze posix-src 'c11 #f #t)))
  (p2-expect-err "3.2 Strict C99 rejects fn-ptr->void* initializer" "C99-SEMA-003"
                 (lambda () (p2-analyze "struct S { void *p; }; void f(void) {} struct S g = { f };\n" 'c99 #f #f)))
  (p2-expect-err "3.3 Strict C99 rejects [0] zero-length array" "C99-SEMA-005"
                 (lambda () (p2-analyze "struct Flex { int n; char b[0]; };\n" 'c99 #f #f)))
  (p2-expect-err "3.4 Negative array size rejected even under POSIX compat" "C99-SEMA-005"
                 (lambda () (p2-analyze "char bad[-1];\n" 'c11 #f #t)))
  (p2-expect-err "3.5 Relational compare on fn-ptr rejected even under POSIX compat" "C99-PTR-004"
                 (lambda () (p2-analyze "void f(void) {} int g(void *p) { return p < f; }\n" 'c11 #f #t))))

;; 4. _Atomic forbidden types Fail-Closed
(display "--- Group 4: _Atomic Forbidden Types & Overflow Type Checks ---\n")
(p2-expect-err "4.1 _Atomic void rejected" "C99-SEMA-003"
               (lambda () (p2-analyze "_Atomic void x;\n" 'c11 #f #t)))
(p2-expect-err "4.2 _Atomic(int[4]) rejected" "C99-SEMA-003"
               (lambda () (p2-analyze "_Atomic(int[4]) x;\n" 'c11 #f #t)))
(p2-expect-err "4.3 _Atomic(int(int)) rejected" "C99-SEMA-003"
               (lambda () (p2-analyze "_Atomic(int(int)) x;\n" 'c11 #f #t)))
(p2-expect-err "4.4 __builtin_add_overflow non-pointer 3rd arg rejected" "C99-SEMA-004"
               (lambda () (p2-analyze "int f(int a, int b) { return __builtin_add_overflow(a, b, 0); }\n" 'c11 #f #t)))
(p2-expect-err "4.5 __builtin_add_overflow float operand rejected" "C99-SEMA-004"
               (lambda () (p2-analyze "int f(double a, int b, int *r) { return __builtin_add_overflow(a, b, r); }\n" 'c11 #f #t)))
(p2-expect-err "4.6 __builtin_add_overflow atomic target rejected" "C99-SEMA-004"
               (lambda () (p2-analyze "int f(int a, int b, _Atomic int *r) { return __builtin_add_overflow(a, b, r); }\n" 'c11 #f #t)))
(p2-expect-err "4.7 __builtin_clz float arg rejected" "C99-SEMA-004"
               (lambda () (p2-analyze "int f(double a) { return __builtin_clz(a); }\n" 'c11 #f #t)))

;; 5. Driver flags & self-exec guard
(display "--- Group 5: Driver Flags & Host-CC Self-Exec Guard ---\n")
(let ((o-ped (parse-c-driver-args '("-pedantic" "a.c")))
      (o-pe  (parse-c-driver-args '("-pedantic-errors" "a.c")))
      (o-ep  (parse-c-driver-args '("-fexcess-precision=standard" "-fno-semantic-interposition" "-rdynamic" "a.c"))))
  (p2-check "5.1 -pedantic keeps pedantic-errors? #f" (not (c-drv-pedantic-errors? o-ped)))
  (p2-check "5.2 -pedantic-errors sets pedantic-errors? #t" (c-drv-pedantic-errors? o-pe))
  (p2-check "5.3 -fexcess-precision=standard & -fno-semantic-interposition accepted"
            (and (c-driver-options? o-ep) (not (c-drv-pedantic-errors? o-ep)))))

(p2-expect-err "5.4 invalid -fexcess-precision=bogus rejected" "C99-DRV-002"
               (lambda () (parse-c-driver-args '("-fexcess-precision=bogus" "a.c"))))

(p2-check "5.5 %c-drv-self-cc-path? detects proteus-cc paths"
          (and (%c-drv-self-cc-path? "bin/proteus-cc")
               (%c-drv-self-cc-path? "/abs/path/proteus-cc")
               (%c-drv-self-cc-path? "proteus-cc-native")
               (not (%c-drv-self-cc-path? "/usr/bin/cc"))
               (not (%c-drv-self-cc-path? "gcc"))))

(p2-check "5.6 %c-drv-pch-options-signature differentiates -pedantic-errors"
          (let ((o1 (parse-c-driver-args '("-std=c11" "a.c")))
                (o2 (parse-c-driver-args '("-std=c11" "-pedantic-errors" "a.c"))))
            (not (string=? (%c-drv-pch-options-signature o1)
                           (%c-drv-pch-options-signature o2)))))

(display (string-append "=== CPython P2 Unit Results: "
                        (number->string (car *p2-pass*)) " passed, "
                        (number->string (car *p2-fail*)) " failed ===\n"))
(if (> (car *p2-fail*) 0)
    (exit 1))
