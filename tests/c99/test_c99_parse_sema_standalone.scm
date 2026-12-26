;;; =======================================================================
;;; Standalone Test Suite: C99 Parse/Sema Layer Independence (Issue #1270)
;;; DSN-33-50 Phase F0-c
;;; Runs ONLY against build/compiler_passes.scm + C99_PARSE_SEMA_SOURCES
;;; (ZERO lir_interpreter, c_runtime_builtins, c99_fast_rt, C99_LOWER_SOURCES,
;;;  or c_driver).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting C99 Parse/Sema Standalone Suite (#1270)\n")
(display "=======================================================\n")

(define *ps-total* (cons 0 '()))
(define *ps-passed* (cons 0 '()))

(define (ps-assert name cond)
  (set-car! *ps-total* (+ (car *ps-total*) 1))
  (if cond
      (begin
        (set-car! *ps-passed* (+ (car *ps-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_c99_parse_sema_standalone assertion failed" name))))

(define (ps-expect-sema-error expected-code src-str fname)
  (guard (ex
          ((and (pair? ex)
                (eq? (car ex) 'c99-sema-error)
                (pair? (cdr ex))
                (equal? (cadr ex) expected-code))
           #t)
          (else #f))
    (c99-analyze-program (parse-c99-preprocessed-string src-str fname))
    #f))

;;; -----------------------------------------------------------------------
;;; Group 1: Relocated c_lang.scm setjmp/longjmp/jmp_buf ABI Metadata
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Relocated ABI Constants & Predicates ---\n")

(ps-assert "1.1 *c99-jmp-buf-slots* == 8" (= *c99-jmp-buf-slots* 8))
(ps-assert "1.2 *c99-jmp-buf-size* == 64" (= *c99-jmp-buf-size* 64))
(ps-assert "1.3 *c99-jmp-buf-align* == 8" (= *c99-jmp-buf-align* 8))
(ps-assert "1.4 c99-setjmp-fn-sym? detects setjmp/sigsetjmp/__proteus_setjmp"
           (and (c99-setjmp-fn-sym? 'setjmp)
                (c99-setjmp-fn-sym? '_setjmp)
                (c99-setjmp-fn-sym? 'sigsetjmp)
                (c99-setjmp-fn-sym? '__sigsetjmp)
                (c99-setjmp-fn-sym? '__proteus_setjmp)
                (not (c99-setjmp-fn-sym? 'longjmp))))
(ps-assert "1.5 c99-longjmp-fn-sym? detects longjmp/siglongjmp/__proteus_longjmp"
           (and (c99-longjmp-fn-sym? 'longjmp)
                (c99-longjmp-fn-sym? '_longjmp)
                (c99-longjmp-fn-sym? 'siglongjmp)
                (c99-longjmp-fn-sym? '__proteus_longjmp)
                (not (c99-longjmp-fn-sym? 'setjmp))))
(ps-assert "1.6 c99-setjmp-or-longjmp-sym? matches both families only"
           (and (c99-setjmp-or-longjmp-sym? 'setjmp)
                (c99-setjmp-or-longjmp-sym? 'longjmp)
                (not (c99-setjmp-or-longjmp-sym? 'printf))))

;;; -----------------------------------------------------------------------
;;; Group 2: Standalone Preprocess -> PEG Parse -> Sema (Headers & setjmp)
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Standalone Preprocess, Parse & Sema ---\n")

(let* ((hdr-src
        (string-append
         "#define HDR_COUNT 4\n"
         "typedef long int64_t;\n"
         "enum Mode { MODE_A = 0, MODE_B = 1 };\n"
         "struct Inner { char tag; int val; };\n"
         "struct Outer { struct Inner in; int64_t items[HDR_COUNT]; double ratio; };\n"
         "union Word { int i; float f; void *p; };\n"
         "int hdr_compute(struct Outer *o, enum Mode m);\n"
         "typedef long jmp_buf[8];\n"
         "int setjmp(jmp_buf env);\n"
         "int ok_sj(jmp_buf env) { return setjmp(env); }\n"))
       (ast (parse-c99-preprocessed-string hdr-src "standalone_hdr.h"))
       (sema-res (c99-analyze-program ast))
       (lenv (list-ref sema-res 3))
       (inner-lay (c-layout-env-lookup-struct lenv 'Inner))
       (outer-lay (c-layout-env-lookup-struct lenv 'Outer))
       (word-lay (c-layout-env-lookup-union lenv 'Word)))
  (ps-assert "2.1 AST passes verify-c99-ast" (verify-c99-ast ast))
  (ps-assert "2.2 sema analysis returns layout env" (c-layout-env? lenv))
  (ps-assert "2.3 struct Inner layout extracted (size=8, align=4)"
             (and inner-lay
                  (= (c-struct-layout-size inner-lay) 8)
                  (= (c-struct-layout-align inner-lay) 4)))
  (ps-assert "2.4 struct Outer layout extracted (size=48, align=8)"
             (and outer-lay
                  (= (c-struct-layout-size outer-lay) 48)
                  (= (c-struct-layout-align outer-lay) 8)))
  (ps-assert "2.5 union Word layout extracted (size=8, align=8)"
             (and word-lay
                  (= (c-struct-layout-size word-lay) 8)
                  (= (c-struct-layout-align word-lay) 8)))
  (ps-assert "2.6 c-type-size-in / c-type-align-in on struct Outer"
             (let ((outer-ty (make-c-struct-ref-type (c-struct-layout-tag-id outer-lay) 'Outer)))
               (and (= (c-type-size-in lenv outer-ty) 48)
                    (= (c-type-align-in lenv outer-ty) 8))))
  (ps-assert "2.7 undersized setjmp buffer rejected with C99-JMP-001"
             (ps-expect-sema-error
              "C99-JMP-001"
              (string-append
               "int setjmp(int env[4]);\n"
               "int bad_sj(void) { int buf[4]; return setjmp(buf); }\n")
              "bad_setjmp.c")))

;;; -----------------------------------------------------------------------
;;; Group 3: Standalone IEEE 754 Float Literal Codec
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Standalone IEEE 754 Float Codec ---\n")

(let ((f64-one (c99-parse-float-literal "1.0"))
      (f32-one (c99-parse-float-literal "1.0f"))
      (f64-hex (c99-parse-float-literal "0x1.8p+1")))
  (ps-assert "3.1 f64 1.0 encodes to 0x3ff0000000000000"
             (and (eq? (car f64-one) 'ok)
                  (eq? (cadr f64-one) 'f64)
                  (= (caddr f64-one) #x3ff0000000000000)))
  (ps-assert "3.2 f32 1.0f encodes to 0x3f800000"
             (and (eq? (car f32-one) 'ok)
                  (eq? (cadr f32-one) 'f32)
                  (= (caddr f32-one) #x3f800000)))
  (ps-assert "3.3 hex float 0x1.8p+1 encodes to 3.0 (0x4008000000000000)"
             (and (eq? (car f64-hex) 'ok)
                  (eq? (cadr f64-hex) 'f64)
                  (= (caddr f64-hex) #x4008000000000000))))

(display "\n=======================================================\n")
(display " C99 Parse/Sema Standalone Summary: ")
(display (car *ps-passed*))
(display "/")
(display (car *ps-total*))
(display " passed.\n")
(display "=======================================================\n")
(if (not (= (car *ps-passed*) (car *ps-total*)))
    (exit 1))
