;;; =======================================================================
;;; Unit Test Suite: Gauche 0.9.15 Phase G3 Regressions (Issue #1242)
;;; Verifies:
;;;   1. glibc <setjmp.h>/<pthread.h> detection via __sigsetjmp declaration:
;;;      - Preserves external %c-call "__sigsetjmp", "siglongjmp", "_setjmp",
;;;        "longjmp" instead of rewriting to unmangled __proteus_setjmp/longjmp.
;;;      - Built-in / musl <setjmp.h> (without __sigsetjmp) still emits
;;;        %direct-call __proteus_setjmp / __proteus_longjmp.
;;;   2. LIR VM executes __sigsetjmp / siglongjmp round-trip cleanly.
;;;   3. returns_twice spill protection preserves non-volatile locals across
;;;      __sigsetjmp / siglongjmp at -O2.
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Gauche Phase G3 Regressions Suite (#1242)\n")
(display "=======================================================\n")

(test-begin "Gauche Phase G3 Regressions (Issue #1242)")

(define (g3-compile-lir src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((lir (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let ((pp (cpp-preprocess-to-string src "<g3-lir>")))
                   (c99-compile-string-to-lir pp "<g3-lir>")))))
      (c99-set-gnu-extensions! prev)
      lir)))

(define (g3-run-vm src)
  (let ((prev (c99-gnu-extensions-enabled?)))
    (c99-set-gnu-extensions! #t)
    (let ((res (guard (ex
                       (else
                        (c99-set-gnu-extensions! prev)
                        (raise ex)))
                 (let* ((pp (cpp-preprocess-to-string src "<g3-vm>"))
                        (lir (c99-compile-string-to-lir pp "<g3-vm>")))
                   (eval-lir-program lir)))))
      (c99-set-gnu-extensions! prev)
      res)))

(define (g3-lir-has-call? tree op target)
  (cond
    ((not (pair? tree)) #f)
    ((and (eq? (car tree) op)
          (pair? (cdr tree))
          (equal? (cadr tree) target))
     #t)
    (else
     (or (g3-lir-has-call? (car tree) op target)
         (g3-lir-has-call? (cdr tree) op target)))))

;; -----------------------------------------------------------------------
;; Group 1: glibc __sigsetjmp / siglongjmp External ABI Preservation
;; -----------------------------------------------------------------------
(display "\n--- Group 1: glibc __sigsetjmp / siglongjmp ABI Preservation ---\n")

(let ((glibc-lir
       (g3-compile-lir
        (string-append
         "struct __jmp_buf_tag { long __jb[8]; int __mask_was_saved; long __saved_mask[16]; };\n"
         "typedef struct __jmp_buf_tag sigjmp_buf[1];\n"
         "extern int __sigsetjmp(struct __jmp_buf_tag env[1], int savemask);\n"
         "extern int _setjmp(struct __jmp_buf_tag env[1]);\n"
         "extern void siglongjmp(sigjmp_buf env, int val);\n"
         "extern void longjmp(sigjmp_buf env, int val);\n"
         "int probe(sigjmp_buf b, int flag) {\n"
         "  if (flag) {\n"
         "    if (__sigsetjmp(b, 0) != 0) return 1;\n"
         "    siglongjmp(b, 2);\n"
         "  }\n"
         "  if (_setjmp(b) != 0) return 3;\n"
         "  longjmp(b, 4);\n"
         "  return 0;\n"
         "}\n"))))
  (assert-true "1.1 glibc TU emits external %c-call \"__sigsetjmp\""
               (g3-lir-has-call? glibc-lir '%c-call "__sigsetjmp"))
  (assert-true "1.2 glibc TU emits external %c-call \"siglongjmp\""
               (g3-lir-has-call? glibc-lir '%c-call "siglongjmp"))
  (assert-true "1.3 glibc TU emits external %c-call \"_setjmp\""
               (g3-lir-has-call? glibc-lir '%c-call "_setjmp"))
  (assert-true "1.4 glibc TU emits external %c-call \"longjmp\""
               (g3-lir-has-call? glibc-lir '%c-call "longjmp"))
  (assert-equal "1.5 glibc TU does NOT emit __proteus_setjmp"
                #f
                (g3-lir-has-call? glibc-lir '%direct-call '__proteus_setjmp))
  (assert-equal "1.6 glibc TU does NOT emit __proteus_longjmp"
                #f
                (g3-lir-has-call? glibc-lir '%direct-call '__proteus_longjmp)))

(let ((builtin-lir
       (g3-compile-lir
        (string-append
         "#include <setjmp.h>\n"
         "int probe(jmp_buf b) {\n"
         "  if (setjmp(b) != 0) return 1;\n"
         "  longjmp(b, 2);\n"
         "  return 0;\n"
         "}\n"))))
  (assert-true "1.7 built-in <setjmp.h> TU still emits __proteus_setjmp"
               (g3-lir-has-call? builtin-lir '%direct-call '__proteus_setjmp))
  (assert-true "1.8 built-in <setjmp.h> TU still emits __proteus_longjmp"
               (g3-lir-has-call? builtin-lir '%direct-call '__proteus_longjmp)))

;; -----------------------------------------------------------------------
;; Group 2: LIR VM __sigsetjmp / siglongjmp & returns_twice Guards
;; -----------------------------------------------------------------------
(display "\n--- Group 2: LIR VM __sigsetjmp & returns_twice Guards ---\n")

(assert-equal "2.1 LIR VM __sigsetjmp / siglongjmp round-trip preserves non-volatile locals"
              1083
              (g3-run-vm
               (string-append
                "struct __jmp_buf_tag { long __jb[8]; int __mask_was_saved; long __saved_mask[16]; };\n"
                "typedef struct __jmp_buf_tag sigjmp_buf[1];\n"
                "extern int __sigsetjmp(struct __jmp_buf_tag env[1], int savemask);\n"
                "extern void siglongjmp(sigjmp_buf env, int val);\n"
                "static void jump_out(sigjmp_buf env, int code) { siglongjmp(env, code); }\n"
                "static int test_spill(int param_x) {\n"
                "  int a = param_x + 1;\n"
                "  int b = 10;\n"
                "  int c = 20;\n"
                "  int d = 30;\n"
                "  sigjmp_buf env;\n"
                "  int r = __sigsetjmp(env, 0);\n"
                "  if (r == 0) {\n"
                "    param_x += 5; a += 100; b += 200; c += 300; d += 400;\n"
                "    jump_out(env, 9);\n"
                "    return -999;\n"
                "  }\n"
                "  return param_x + a + b + c + d + r;\n"
                "}\n"
                "int main(void) { return test_spill(4); }\n")))

(assert-true "2.2 braun-inst-returns-twice? recognizes __sigsetjmp (%c-call)"
             (braun-inst-returns-twice? '(%c-call "__sigsetjmp" 0 0 2)))

(assert-true "2.3 lir-peephole-inst-returns-twice? recognizes __sigsetjmp (%c-call)"
             (lir-peephole-inst-returns-twice? '(%c-call "__sigsetjmp" 0 0 2)))

(assert-true "2.4 lir-inl-unsafe-call-sym? recognizes __sigsetjmp"
             (lir-inl-unsafe-call-sym? "__sigsetjmp"))

(assert-equal "2.5 x86-tco-direct-sym? excludes __sigsetjmp and siglongjmp/longjmp/_longjmp"
              '(#f #f #f #f)
              (list (x86-tco-direct-sym? "__sigsetjmp")
                    (x86-tco-direct-sym? "siglongjmp")
                    (x86-tco-direct-sym? "longjmp")
                    (x86-tco-direct-sym? "_longjmp")))

(test-end)
