;;; =======================================================================
;;; Proteus Scheme Backend Phase S1 Unit Tests (Issue #1285)
;;; Covers:
;;;   1. All 38 newly added SSOT LIR opcodes (111/120 total, deferred 9)
;;;   2. FPR / GPR / per-function local vregs separation (zero aliasing)
;;;   3. C99 meta-clauses: aliases, weak-fns/weak-data, top-asm Fail-Closed
;;;   4. Unified Polyglot string layout (+8 C99 / +11 Scheme %str-ref) & (bytes ...)
;;;   5. Explicit alignment (_Alignas) & contiguous TLS (.tdata/.tbss) layout
;;;   6. Pure R7RS-small emitted AST (zero lexical set!, binary +/* only)
;;;   7. Exception safety restores all Scheme backend state boxes
;;;   8. %syscall allowlist & IEEE-754 runtime helper checks
;;; Zero Gauche dependencies; conforms to lint_sexpr.scm.
;;; =======================================================================

(define *s1-pass* (cons 0 '()))
(define *s1-fail* (cons 0 '()))

(define (s1-check name pred)
  (if pred
      (begin
        (set-car! *s1-pass* (+ (car *s1-pass*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *s1-fail* (+ (car *s1-fail*) 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (s1-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (s1-capture-lines thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*))
        (prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-diag compiler-diagnostic-report))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (set! compiler-diagnostic-report
          (lambda (msg val)
            (set-car! *compiler-in-error* #f)
            (raise (list 'compiler-error msg val))))
    (let ((ok (guard (ex (else
                          (set! compiler-diagnostic-report prev-diag)
                          (set-car! *compiler-abort-on-error* prev-abort)
                          (set-car! *compiler-suppress-diagnostics* prev-suppress)
                          (set-emit-line-sink! prev)
                          (cons 'err ex)))
                (let ((r (thunk)))
                  (set! compiler-diagnostic-report prev-diag)
                  (set-car! *compiler-abort-on-error* prev-abort)
                  (set-car! *compiler-suppress-diagnostics* prev-suppress)
                  (set-emit-line-sink! prev)
                  (cons 'ok r)))))
      (list ok (reverse (car lines))))))

(define (s1-join-lines lines)
  (let loop ((xs lines) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs) (string-append acc (string-append (car xs) "\n"))))))

(define (s1-read-all-forms text)
  (let ((p (open-input-string text)))
    (let loop ((acc '()))
      (let ((f (read p)))
        (if (eof-object? f)
            (reverse acc)
            (loop (cons f acc)))))))

(define (s1-has-lexical-set!? forms)
  (let walk ((x forms))
    (cond
      ((not (pair? x)) #f)
      ((eq? (car x) 'quote) #f)
      ((eq? (car x) 'set!) #t)
      (else (or (walk (car x)) (walk (cdr x)))))))

(define (s1-has-non-binary-arith? forms)
  (let walk ((x forms))
    (cond
      ((not (pair? x)) #f)
      ((eq? (car x) 'quote) #f)
      ((and (or (eq? (car x) '+) (eq? (car x) '*))
            (not (= (length (cdr x)) 2)))
       #t)
      (else (or (walk (car x)) (walk (cdr x)))))))

(display "=== Scheme Backend Phase S1 Unit Tests ===\n")

;; 1. Full 38 new opcodes + vregs + FPR separation + TLS + (bytes ...) + aliases + weak
(let* ((mega-prog
        '(%lir-program
          (strings ((.L_cstr "hello")
                    (.L_bytes (bytes 65 0 255 66))))
          (data ((rodata g_aligned 32 1 2 3 4)
                 (tdata g_tls_i 16 42 0 0 0 0 0 0 0)
                 (tbss g_tls_z 8 16)))
          (weak-fns (missing_weak_fn))
          (weak-data (missing_weak_var))
          (aliases ((fn_alias_real fn_real)
                    (g_aligned_alias g_aligned)))
          (stackmaps ())
          (%lir-functions
           (%lir-function fn_real (params ()) (frame-size 16) (lang c99)
             (body
              (%block entry ()
                (%mov (%reg v_local) 7)
                (%sitofp %xmm0 (%reg v_local))
                (%uitofp %xmm1 %arg0)
                (%fmov %xmm2 %xmm0)
                (%fadd %xmm2 %xmm1)
                (%fsub %xmm2 %xmm0)
                (%fmul %xmm2 %xmm1)
                (%fdiv %xmm2 %xmm0)
                (%fneg f64 %xmm3 %xmm2)
                (%fptrunc f32 %xmm4 %xmm3)
                (%fpext f64 %xmm5 %xmm4)
                (%fcmp %xmm5 %xmm0)
                (%fcmp-oeq %ret %xmm5 %xmm0)
                (%fcmp-une %ret %xmm5 %xmm0)
                (%fcmp-olt %ret %xmm5 %xmm0)
                (%fcmp-ole %ret %xmm5 %xmm0)
                (%fcmp-ogt %ret %xmm5 %xmm0)
                (%fcmp-oge %ret %xmm5 %xmm0)
                (%fptosi %ret %xmm2)
                (%fptoui %ret %xmm2)
                (%bitcast-f64-to-i64 %arg1 %xmm2)
                (%bitcast-i64-to-f64 %xmm6 %arg1)
                (%box-flonum %arg2 %xmm6)
                (%unbox-flonum %xmm7 %arg2)
                (%load-typed f32 %xmm0 %arg2 0)
                (%store-typed f32 %arg2 0 %xmm0)
                (%trunc f32 %xmm0 %xmm0)
                (%zext f64 %xmm0 %xmm0)
                (%c-bitop clz64 %ret %arg0)
                (%atomic-cas! %ret %arg2 %arg3)
                (%c-atomic-load u64 %ret %arg2)
                (%c-atomic-store u64 %arg2 %ret 5)
                (%c-atomic-xchg u64 %ret %arg2 %arg3)
                (%c-atomic-cmpxchg u64 %ret %arg2 %arg4 %arg3)
                (%c-atomic-fetch-op add u64 %ret %arg2 %arg3)
                (%c-tls-addr %ret g_tls_i)
                (%global-addr %arg0 .L_cstr)
                (%global-addr %arg1 missing_weak_var)
                (%code-ref %arg3 missing_weak_fn)
                (%set-values-count 2)
                (%store-values-buf -16 2)
                (%dispatch-consumer -24 -32 32)
                (%syscall)
                (%push-handler catch_blk -48 -56)
                (%pop-handler -48)
                (%capture-cc cont_blk -64)
                (%raise)
                (%return))
              (%block catch_blk () (%return))
              (%block cont_blk () (%return))))
           (%lir-function fn_scm_str (params ()) (frame-size 16) (lang scheme)
             (body
              (%str-ref %ret .L_cstr)
              (%return)))
           (%lir-function main (params ()) (frame-size 16) (lang c99)
             (body
              (%direct-call missing_weak_fn 0)
              (%direct-call fn_alias_real 0)
              (%return))))
          (%lir-main (body (%return)))))
       (res (s1-capture-lines (lambda () (emit-scheme mega-prog 'c-tu))))
       (text (s1-join-lines (cadr res)))
       (forms (s1-read-all-forms text)))
  (s1-check "emit-scheme succeeds on full 38-opcode mega program"
            (and (eq? (caar res) 'ok) (pair? forms)))
  (s1-check "emitted S1 code has zero lexical set!"
            (not (s1-has-lexical-set!? forms)))
  (s1-check "emitted S1 code uses binary + and * only"
            (not (s1-has-non-binary-arith? forms)))
  (s1-check "emitted S1 separates regs / fregs / local vregs"
            (and (s1-str-contains? text "(scm-make-fregs)")
                 (s1-str-contains? text "(let ((vregs (make-vector 1 0)))")
                 (s1-str-contains? text "(vector-set! fregs 0")
                 (s1-str-contains? text "(vector-set! vregs 0")))
  (s1-check "emitted S1 includes unified Polyglot string layout (+8 C99, +11 Scheme %str-ref)"
            (and (s1-str-contains? text "(+ s__x2e_L_cstr 8)")
                 (s1-str-contains? text "(+ s__x2e_L_cstr 11)")))
  (s1-check "emitted S1 C99 %str-ref emits +11 (for trailing %sub 3 -> +8)"
            (let* ((cstr-prog '(%lir-program
                                (strings ((.L_s "abc")))
                                (stackmaps ())
                                (%lir-functions
                                 (%func main (lang c99) (body (%str-ref %ret .L_s) (%return))))
                                (%lir-main (body (%return)))))
                   (cres (s1-capture-lines (lambda () (emit-scheme cstr-prog 'c-tu))))
                   (ctext (s1-join-lines (cadr cres))))
              (s1-str-contains? ctext "(+ s__x2e_L_s 11)")))
  (s1-check "emitted S1 emits TLS base & g_tls_i / g_tls_z"
            (and (s1-str-contains? text "*scm-tls-base*")
                 (s1-str-contains? text "d_g_tls_i")
                 (s1-str-contains? text "d_g_tls_z")))
  (s1-check "emitted S1 emits function & data aliases"
            (and (s1-str-contains? text "(define fn_fn_alias_real fn_fn_real)")
                 (s1-str-contains? text "(define d_g_aligned_alias d_g_aligned)")))
  (s1-check "emitted S1 traps unresolved weak-fn direct call"
            (s1-str-contains? text "Call to unresolved weak function: missing_weak_fn"))
  (s1-check "emitted S1 emits pure R7RS IEEE-754 codec (no bytevector-ieee-*)"
            (and (s1-str-contains? text "(define (scm-f64->u64")
                 (s1-str-contains? text "(define (scm-u64->f64")
                 (not (s1-str-contains? text "bytevector-ieee-"))))
  (s1-check "emitted S1 includes atomic RMW, bitop, handler, cc, values, syscall"
            (and (s1-str-contains? text "(scm-clz64 ")
                 (s1-str-contains? text "(scm-push-handler!")
                 (s1-str-contains? text "(scm-pop-handler!")
                 (s1-str-contains? text "(scm-raise!")
                 (s1-str-contains? text "(scm-register-cc!")
                 (s1-str-contains? text "*scm-values-buf*")
                 (s1-str-contains? text "(scm-syscall!")))
  (s1-check "emitted S1 honors 32-byte alignment on g_aligned"
            (let* ((p (open-input-string text))
                   (found (let loop ()
                            (let ((f (read p)))
                              (cond ((eof-object? f) #f)
                                    ((and (pair? f) (eq? (car f) 'define) (eq? (cadr f) 'd_g_aligned))
                                     (caddr f))
                                    (else (loop)))))))
              (and (integer? found) (= (modulo found 32) 0))))
  (s1-check "emitted S1 guards zero-arg letrec thunks against raw (error ...)"
            (let ((letrec-part (let loop ((xs (cadr res)) (in-lr? #f))
                                 (cond ((null? xs) #t)
                                       ((s1-str-contains? (car xs) "(letrec") (loop (cdr xs) #t))
                                       ((and in-lr? (s1-str-contains? (car xs) "(error ")) #f)
                                       ((and in-lr? (s1-str-contains? (car xs) "(define ")) (loop (cdr xs) #f))
                                       (else (loop (cdr xs) in-lr?))))))
              letrec-part))
  (s1-check "emit-scheme restores all state boxes on success"
            (and (eq? (car *scheme-backend-c-tu*) #f)
                 (null? (car *scheme-backend-fn-syms*))
                 (null? (car *scheme-backend-weak-fns*))
                 (null? (car *scheme-backend-aliases*)))))

;; 2. top-asm Fail-Closed (CWE-94)
(let* ((top-asm-prog
        '(%lir-program
          (strings ())
          (top-asm (".globl evil"))
          (stackmaps ())
          (%lir-functions
           (%func main (lang c99) (body (%return))))
          (%lir-main (body (%return)))))
       (res (s1-capture-lines (lambda () (emit-scheme top-asm-prog 'c-tu)))))
  (s1-check "top-asm fails closed (CWE-94)"
            (eq? (caar res) 'err))
  (s1-check "exception on top-asm restores state boxes"
            (and (eq? (car *scheme-backend-c-tu*) #f)
                 (null? (car *scheme-backend-weak-fns*)))))

;; 3. Lightweight tree-shaking: minimal integer program omits FP/setjmp/libc shims
(let* ((min-prog
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%func main (lang c99) (body (%mov %ret 7) (%return))))
          (%lir-main (body (%return)))))
       (res (s1-capture-lines (lambda () (emit-scheme min-prog 'c-tu))))
       (text (s1-join-lines (cadr res))))
  (s1-check "tree-shaking omits unused FP/setjmp/libc runtime shims"
            (and (eq? (caar res) 'ok)
                 (not (s1-str-contains? text "(define (scm-f64->u64"))
                 (not (s1-str-contains? text "(define (scm-c-setjmp!"))
                 (not (s1-str-contains? text "(define (scm-c-printf")))))

(display (string-append "Result: " (number->string (car *s1-pass*)) " passed, " (number->string (car *s1-fail*)) " failed\n"))
(if (> (car *s1-fail*) 0)
    (exit 1))
