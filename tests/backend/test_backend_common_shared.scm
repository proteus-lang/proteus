;;; =======================================================================
;;; Proteus Backend Shared Infrastructure Unit Test Suite (Issue #1273)
;;; Covers:
;;;   1. backend_driver.scm block-parameter table & nested/%label scanner
;;;   2. backend_driver.scm exception-safe mode switching (CWE-703 / CWE-755)
;;;   3. backend_driver.scm program clause extraction & C99 fn collection
;;;   4. data_and_stubs.scm numeric/predicate/__proteus_slow_* stub catalog
;;;   5. data_and_stubs.scm RO/RW/BSS partitioning & GAS chunk emitter (CWE-20)
;;;   6. arm-pmov-canon-loc + emit-arm-parallel-copy alias & x11 safety
;;; =======================================================================

(define *bcs-passed* (cons 0 '()))
(define *bcs-failed* (cons 0 '()))

(define (bcs-check name pred)
  (if pred
      (begin
        (set-car! *bcs-passed* (+ (car *bcs-passed*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *bcs-failed* (+ (car *bcs-failed*) 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (bcs-check-equal name expected actual)
  (if (equal? expected actual)
      (begin
        (set-car! *bcs-passed* (+ (car *bcs-passed*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *bcs-failed* (+ (car *bcs-failed*) 1))
        (display "  [FAIL] ") (display name)
        (display " expected=") (write expected)
        (display " actual=") (write actual)
        (newline))))

(define (bcs-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(display "=======================================================") (newline)
(display " Starting Backend Common Shared SSOT Suite (#1273)") (newline)
(display "=======================================================") (newline)

;; -----------------------------------------------------------------------
;; Group 1: Block-parameter table & scanner
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 1: Block-Parameter Table & Scanner ---") (newline)

(let ((tbl (backend-make-block-params)))
  (backend-scan-blocks!
   tbl
   '((%block L0 (%ret %arg0)
       (%block L1 (%arg1)))
     (%label L2))
   #f #f)
  (bcs-check-equal "1.1 top-level %block recorded" '(%ret %arg0) (backend-get-block-params tbl 'L0))
  (bcs-check "1.2 nested %block skipped when recurse?=#f" (not (backend-has-block-params? tbl 'L1)))
  (bcs-check "1.3 %label skipped when record-labels?=#f" (not (backend-has-block-params? tbl 'L2)))

  (backend-scan-blocks!
   tbl
   '((%block L0 (%ret %arg0)
       (%block L1 (%arg1)))
     (%label L2))
   #t #t)
  (bcs-check-equal "1.4 nested %block recorded when recurse?=#t" '(%arg1) (backend-get-block-params tbl 'L1))
  (bcs-check "1.5 %label recorded when record-labels?=#t" (backend-has-block-params? tbl 'L2))
  (bcs-check-equal "1.6 %label params are empty list" '() (backend-get-block-params tbl 'L2)))

;; -----------------------------------------------------------------------
;; Group 2: Exception-safe mode switching (CWE-703 / CWE-755)
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 2: Exception-Safe Mode Switching ---") (newline)

(let ((box (cons 'orig '())))
  (let ((rv (backend-with-box-state box 'next (lambda () (car box)))))
    (bcs-check-equal "2.1 normal return sees new state" 'next rv)
    (bcs-check-equal "2.2 normal return restores old state" 'orig (car box)))
  (let ((caught
         (guard (ex (else ex))
           (backend-with-box-state box 'poison (lambda () (raise 'boom))))))
    (bcs-check-equal "2.3 exception propagates through guard" 'boom caught)
    (bcs-check-equal "2.4 exception restores original box state" 'orig (car box))))

(let ((c-tu-box (cons #f '()))
      (gc-box (cons 'standard '())))
  (bcs-check "2.5 backend-with-fn-c-tu enters #t for (lang c99)"
             (backend-with-fn-c-tu
              c-tu-box
              '(%lir-function f (lang c99) (body))
              (lambda () (car c-tu-box))))
  (bcs-check "2.6 backend-with-fn-c-tu restores #f after exit"
             (not (car c-tu-box)))
  (let ((caught
         (guard (ex (else ex))
           (backend-with-fn-gc-mode
            gc-box
            '(%lir-function f (lang c99) (body))
            (lambda ()
              (if (not (eq? (car gc-box) 'c-tu))
                  (error "expected c-tu"))
              (raise 'gc-err))))))
    (bcs-check-equal "2.7 backend-with-fn-gc-mode re-raises exception" 'gc-err caught)
    (bcs-check-equal "2.8 backend-with-fn-gc-mode restores 'standard on error" 'standard (car gc-box))))

;; -----------------------------------------------------------------------
;; Group 3: Program clause extraction & C99 fn collection
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 3: Program Clause Extraction & Function Helpers ---") (newline)

(let* ((f-c '(%lir-function c_add (lang c99) (body)))
       (f-s '(%lir-function scm_add (lang scheme) (body)))
       (prog (list '%lir-program
                   '(strings ((s0 "hi")))
                   '(top-asm ("    .nop"))
                   '(weak-fns (c_add))
                   '(aliases ((a b #t)))
                   '(weak-data (g0))
                   (list '%lir-functions f-c f-s))))
  (bcs-check-equal "3.1 backend-program-clause-val reads present clause" '((s0 "hi")) (backend-program-clause-val prog 'strings '()))
  (bcs-check-equal "3.2 backend-program-clause-val returns default when absent" 'def (backend-program-clause-val prog 'missing 'def))
  (bcs-check-equal "3.3 backend-program-extra-clauses keeps canonical order"
                   '(weak-fns weak-data aliases top-asm)
                   (map car (backend-program-extra-clauses prog)))
  (bcs-check "3.4 backend-program-has-fn? matches existing fn"
             (backend-program-has-fn? (list f-c f-s) "c_add" symbol->string))
  (bcs-check "3.5 backend-program-has-fn? returns #f for missing fn"
             (not (backend-program-has-fn? (list f-c f-s) "nope" symbol->string)))
  (bcs-check-equal "3.6 backend-collect-c99-fn-syms filters c99 funcs only"
                   '(c_add)
                   (backend-collect-c99-fn-syms (list f-c f-s) #f)))

;; -----------------------------------------------------------------------
;; Group 4: Numeric runtime & slow-path stub catalog SSOT
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 4: Runtime & Slow-Path Stub Catalog ---") (newline)

(bcs-check-equal "4.1 *backend-stdlib-num-fns* has 13 entries" 13 (length *backend-stdlib-num-fns*))
(bcs-check-equal "4.2 *backend-stdlib-num-pred-fns* has 5 entries" 5 (length *backend-stdlib-num-pred-fns*))
(bcs-check-equal "4.3 *backend-slow-stub-names* has 27 entries" 27 (length *backend-slow-stub-names*))
(bcs-check "4.4 backend-num-pred-fn? recognizes proteus_fn_num_eq" (backend-num-pred-fn? "proteus_fn_num_eq"))
(bcs-check "4.5 backend-num-pred-fn? rejects proteus_fn_num_plus" (not (backend-num-pred-fn? "proteus_fn_num_plus")))
(bcs-check-equal "4.6 backend-slow-stub-name builds canonical symbol"
                 "__proteus_slow_proteus_fn_num_plus_a8"
                 (backend-slow-stub-name "proteus_fn_num_plus" "a8"))
(bcs-check-equal "4.7 *wasm-stdlib-num-fns* aliases *backend-stdlib-num-fns*"
                 *backend-stdlib-num-fns*
                 *wasm-stdlib-num-fns*)

;; -----------------------------------------------------------------------
;; Group 5: Data partitioning & parameterized GAS chunk emitter
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 5: Static Data Partitioning & GAS Chunk Emitter ---") (newline)

(bcs-check "5.1 backend-c99-fp-label? true for .L_c99_fp_0" (backend-c99-fp-label? ".L_c99_fp_0"))
(bcs-check "5.2 backend-c99-fp-label? false for g_var" (not (backend-c99-fp-label? "g_var")))

(let* ((entries '((bytes .L_c99_fp_0 8 1 2)
                  (bytes g_rw_1 4 3)
                  (bss g_bss_1 8 16)
                  (bytes .L_c99_fp_1 8 4)
                  (bytes g_rw_2 4 5)))
       (parts (backend-partition-data-entries entries (lambda (s) (if (symbol? s) (symbol->string s) s)))))
  (bcs-check-equal "5.3 RO partition preserves order" '(.L_c99_fp_0 .L_c99_fp_1) (map cadr (car parts)))
  (bcs-check-equal "5.4 RW partition preserves order" '(g_rw_1 g_rw_2) (map cadr (cadr parts)))
  (bcs-check-equal "5.5 BSS partition preserves order" '(g_bss_1) (map cadr (caddr parts))))

(bcs-check "5.6 backend-string-needs-raw-bytes? false for ASCII" (not (backend-string-needs-raw-bytes? "hello")))
(bcs-check "5.7 backend-string-needs-raw-bytes? true for control char" (backend-string-needs-raw-bytes? (string #\newline)))
(bcs-check-equal "5.8 backend-string->cstr-bytes appends NUL" '(65 66 0) (backend-string->cstr-bytes "AB"))

(let ((lines-x86 (cons '() '()))
      (lines-arm (cons '() '())))
  (backend-emit-gas-data-chunks
   (lambda (s) (set-car! lines-x86 (cons s (car lines-x86))))
   "    .quad "
   symbol->string
   '(0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 257 (zero 0) (zero 4) (reloc foo 0) (reloc bar 8) (reloc baz -16) (sym qux) (str "ok")))
  (let ((out (reverse (car lines-x86))))
    (bcs-check-equal "5.9 16-byte batch emitted first"
                     "    .byte 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15"
                     (car out))
    (bcs-check-equal "5.10 integer byte masked modulo 256" "    .byte 1" (cadr out))
    (bcs-check "5.11 (zero 0) skipped" (not (member "    .zero 0" out)))
    (bcs-check "5.12 (zero 4) emitted" (if (member "    .zero 4" out) #t #f))
    (bcs-check "5.13 reloc zero offset uses .quad" (if (member "    .quad foo" out) #t #f))
    (bcs-check "5.14 reloc positive offset" (if (member "    .quad bar + 8" out) #t #f))
    (bcs-check "5.15 reloc negative offset" (if (member "    .quad baz - 16" out) #t #f))
    (bcs-check "5.16 sym chunk emitted" (if (member "    .quad qux" out) #t #f))
    (bcs-check "5.17 str chunk emitted" (if (member "    .asciz \"ok\"" out) #t #f)))
  (backend-emit-gas-data-chunks
   (lambda (s) (set-car! lines-arm (cons s (car lines-arm))))
   "    .xword "
   symbol->string
   '((addr target 16)))
  (bcs-check-equal "5.18 AArch64 word-dir uses .xword"
                   '("    .xword target + 16")
                   (reverse (car lines-arm))))

;; -----------------------------------------------------------------------
;; Group 6: AArch64 canonicalization & x11-safe parallel copy emission
;; -----------------------------------------------------------------------
(newline)
(display "--- Group 6: AArch64 Canonicalization & Parallel Copy Safety ---") (newline)

(bcs-check-equal "6.1 arm-pmov-canon-loc maps %tmp1 to x11" 'x11 (arm-pmov-canon-loc '%tmp1))
(bcs-check-equal "6.2 arm-pmov-canon-loc maps %ret to x6 and %arg0 to x0" '(x6 x0) (list (arm-pmov-canon-loc '%ret) (arm-pmov-canon-loc '%arg0)))
(bcs-check-equal "6.3 arm-pmov-canon-loc unwraps (%reg i64 %tmp2) to x19" 'x19 (arm-pmov-canon-loc '(%reg i64 %tmp2)))
(bcs-check "6.4 x11 excluded from *lir-pmov-arm-gpr-scratch-pool*"
           (not (memq 'x11 *lir-pmov-arm-gpr-scratch-pool*)))

(let ((emitted-box (cons '() '()))
      (prev-sink (car *emit-line-sink*)))
  (set-emit-line-sink! (lambda (s) (set-car! emitted-box (cons s (car emitted-box)))))
  (backend-scan-blocks! *arm-block-params* '((%block L_arm_swap (%tmp0 %tmp1))) #f #f)
  (emit-arm-parallel-copy 'L_arm_swap '(%tmp1 %tmp0))
  (set-emit-line-sink! prev-sink)
  (let ((lines (reverse (car emitted-box))))
    (bcs-check "6.5 %tmp0<->%tmp1 cycle emits non-empty AArch64 moves" (pair? lines))
    (bcs-check "6.6 %tmp0<->%tmp1 cycle never picks x11 as cycle-break scratch"
               (let ((first (car lines)))
                 (not (bcs-str-contains? first "mov x11,"))))))

(newline)
(display "=======================================================") (newline)
(display " Backend Common Shared Summary: ")
(display (car *bcs-passed*)) (display "/")
(display (+ (car *bcs-passed*) (car *bcs-failed*)))
(display " passed.") (newline)
(display "=======================================================") (newline)
(if (> (car *bcs-failed*) 0)
    (error "Backend common shared test suite failed" (car *bcs-failed*)))
