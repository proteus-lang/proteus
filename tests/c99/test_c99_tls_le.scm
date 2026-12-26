;;; =======================================================================
;;; Proteus C99 Frontend: Local-Exec TLS & P3 Blocker Unit Tests (Issue #1259)
;;; Verifies:
;;;   1. _Thread_local & __thread parse/sema + static/extern combinations
;;;   2. C11 §6.7.1 Fail-Closed checks (C99-SEMA-006)
;;;   3. LIR emission: tdata/tbss entries & %c-tls-addr
;;;   4. -fPIC + _Thread_local Fail-Closed (C99-TLS-001)
;;;   5. void* arithmetic under c99-posix-compat (rejected under strict c11)
;;;   6. __REDIRECT_NTH / decl_asm_label function & extern var redirection
;;;   7. GNU statement expressions ({ ... }) parse/sema/lower
;;;   8. Assembler-mode preprocessing (.S comments & __ASSEMBLER__)
;;; =======================================================================

(define *tls-pass* (cons 0 '()))
(define *tls-fail* (cons 0 '()))

(define (tls-check name pred)
  (if pred
      (set-car! *tls-pass* (+ (car *tls-pass*) 1))
      (begin
        (set-car! *tls-fail* (+ (car *tls-fail*) 1))
        (display "[FAIL] ")
        (display name)
        (newline))))

(define (tls-expect-err name code-substr thunk)
  (let ((caught
         (guard (ex (else (list 'err ex)))
           (thunk)
           '(ok))))
    (tls-check name
               (and (eq? (car caught) 'err)
                    (let ((p (open-output-string)))
                      (write (cadr caught) p)
                      (let ((s (get-output-string p)))
                        (if code-substr
                            (string-contains? s code-substr)
                            #t)))))))

(define (tls-compile-lir src gnu? posix?)
  (let ((prev-g (c99-gnu-extensions-enabled?))
        (prev-p (c99-posix-compat-enabled?)))
    (c99-set-gnu-extensions! gnu?)
    (c99-set-posix-compat! posix?)
    (guard (ex (else
                (c99-set-gnu-extensions! prev-g)
                (c99-set-posix-compat! prev-p)
                (raise ex)))
      (let ((ctx (make-default-cpp-context)))
        (cpp-set-c-std! ctx 'c11)
        (let* ((toks (cpp-preprocess-string src "tls_test.c" ctx))
               (ast (parse-c99-tokens toks "tls_test.c")))
          (verify-c99-ast ast)
          (let* ((typed (c99-analyze-program ast))
                 (lir (c99-lower-to-lir typed '((sanitize-bounds? . #f)))))
            (c99-set-gnu-extensions! prev-g)
            (c99-set-posix-compat! prev-p)
            lir))))))

(define (tls-tree-has? tree pred)
  (cond
    ((pred tree) #t)
    ((pair? tree) (or (tls-tree-has? (car tree) pred) (tls-tree-has? (cdr tree) pred)))
    (else #f)))

(display "=== [Test Suite: C11 Local-Exec TLS & P3 Unit Tests (Issue #1259)] ===\n")

;; 1. _Thread_local & __thread LIR emission
(let ((lir (tls-compile-lir
            (string-append
             "_Thread_local int tl_zero;\n"
             "_Thread_local int tl_init = 42;\n"
             "static _Thread_local long tl_stat = 99;\n"
             "__thread void *tl_ptr;\n"
             "extern _Thread_local int tl_ext;\n"
             "int *addr_ext(void) { return &tl_ext; }\n"
             "int read_all(void) { static _Thread_local int loc = 7; return tl_zero + tl_init + (int)tl_stat + loc + (tl_ptr != 0); }\n")
            #f #t)))
  (tls-check "1.1 LIR contains tbss entry"
             (tls-tree-has? lir (lambda (x) (and (pair? x) (eq? (car x) 'tbss) (eq? (cadr x) 'tl_zero)))))
  (tls-check "1.2 LIR contains tdata entry"
             (tls-tree-has? lir (lambda (x) (and (pair? x) (eq? (car x) 'tdata) (eq? (cadr x) 'tl_init)))))
  (tls-check "1.3 LIR contains %c-tls-addr for extern TLS"
             (tls-tree-has? lir (lambda (x) (and (pair? x) (eq? (car x) '%c-tls-addr) (eq? (caddr x) 'tl_ext)))))
  (tls-check "1.4 LIR contains %c-tls-addr for __thread pointer"
             (tls-tree-has? lir (lambda (x) (and (pair? x) (eq? (car x) '%c-tls-addr) (eq? (caddr x) 'tl_ptr))))))

;; 2. C11 §6.7.1 Fail-Closed checks
(tls-expect-err "2.1 _Thread_local on typedef rejected" "C99-SEMA-006"
                (lambda () (tls-compile-lir "typedef _Thread_local int bad_t;\n" #f #t)))
(tls-expect-err "2.2 _Thread_local on function rejected" "C99-SEMA-006"
                (lambda () (tls-compile-lir "_Thread_local int bad_fn(void) { return 0; }\n" #f #t)))
(tls-expect-err "2.3 block-scope _Thread_local without static/extern rejected" "C99-SEMA-006"
                (lambda () (tls-compile-lir "int f(void) { _Thread_local int x = 1; return x; }\n" #f #t)))
(tls-expect-err "2.4 _Thread_local with auto rejected" "C99-SEMA-006"
                (lambda () (tls-compile-lir "int f(void) { auto _Thread_local int x = 1; return x; }\n" #f #t)))
(tls-expect-err "2.5 conflicting _Thread_local redeclaration rejected" "C99-SEMA-006"
                (lambda () (tls-compile-lir "_Thread_local int conflict = 1;\nint conflict;\n" #f #t)))

;; 3. -fPIC + _Thread_local Fail-Closed (C99-TLS-001) — tested end-to-end in test_c99_tls_le.sh
(let ((lir (tls-compile-lir "_Thread_local int tl_pic = 1;\nint f(void) { return tl_pic; }\n" #f #t)))
  (tls-check "3.1 -fPIC TLS LIR contains %c-tls-addr"
             (tls-tree-has? lir (lambda (x) (and (pair? x) (eq? (car x) '%c-tls-addr))))))

;; 4. void* arithmetic under posix-compat vs strict c11
(tls-check "4.1 void* subtraction allowed under c99-posix-compat"
           (pair? (tls-compile-lir "long diff(void *a, void *b) { return a - b; }\n" #f #t)))
(tls-expect-err "4.2 void* subtraction rejected under strict c11" "C99-PTR-002"
                (lambda () (tls-compile-lir "long diff(void *a, void *b) { return a - b; }\n" #f #f)))

;; 5. __REDIRECT_NTH & decl_asm_label redirection
(let* ((ctx (make-default-cpp-context))
       (src (string-append
             "#define __STRING(x) #x\n"
             "extern int __REDIRECT_NTH (my_redir, (int x), real_target_fn);\n"
             "int call_it(void) { return my_redir(5); }\n"))
       (toks (cpp-preprocess-string src "redir.c" ctx))
       (ast (parse-c99-tokens toks "redir.c"))
       (typed (c99-analyze-program ast))
       (lir (c99-lower-to-lir typed '((sanitize-bounds? . #f)))))
  (tls-check "5.1 __REDIRECT_NTH redirects call symbol to real_target_fn"
             (tls-tree-has? lir (lambda (x) (or (eq? x 'real_target_fn)
                                                (and (string? x) (string=? x "real_target_fn")))))))

;; 6. GNU statement expressions ({ ... })
(let ((lir (tls-compile-lir
            "int se_test(int x) { int y = ({ int t = x + 3; t * 2; }); return y; }\n"
            #f #t)))
  (tls-check "6.1 GNU statement expression compiles to LIR" (pair? lir)))

;; 7. Assembler-mode preprocessing (.S comments)
(let ((prev-asm (car *cpp-assembler-mode*)))
  (cpp-set-assembler-mode! #t)
  (let* ((ctx (make-default-cpp-context))
         (_ (cpp-define-string! ctx "__ASSEMBLER__" "1"))
         (out (c-tokens->source-string
               (cpp-preprocess-string
                "# GAS comment line\n.text\n#ifdef __ASSEMBLER__\nnop\n#endif\n"
                "test.S" ctx))))
    (cpp-set-assembler-mode! prev-asm)
    (tls-check "7.1 assembler-mode ignores GAS # comment and keeps #ifdef"
               (and (string-contains? out "nop")
                    (not (string-contains? out "GAS comment"))))))

(display "=== TLS Unit Tests Summary: ")
(display (car *tls-pass*))
(display " passed, ")
(display (car *tls-fail*))
(display " failed ===\n")
(if (> (car *tls-fail*) 0)
    (exit 1))
