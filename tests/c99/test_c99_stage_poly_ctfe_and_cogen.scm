;;; =======================================================================
;;; Test Suite: C99 Stage-Polymorphic CTFE SSOT & Subset Cogen (Issue #1397)
;;;   Group 1: CTFE SSOT Parity (sema.scm == c99-stage-eval-ice-* == Now)
;;;   Group 2: PSDS Layout Evaporation & Tower Collapse Verifier
;;;   Group 3: Stream/CPS Zero-AST Sink, Backtrack Leak-Free & Fast/Opt
;;;   Group 4: 4-Way Differential Oracle (Now vs 2nd-Futamura <lir-vm> + ELF export)
;;;   Group 5: Security Fail-Closed Guards (CWE-20 / 125 / 190 / 369 / 400)
;;; =======================================================================

(define *csp-pass* (cons 0 '()))
(define *csp-fail* (cons 0 '()))

(define (csp-assert! name ok detail)
  (if ok
      (begin
        (set-car! *csp-pass* (+ (car *csp-pass*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (set-car! *csp-fail* (+ (car *csp-fail*) 1))
        (display "  [FAIL] ")
        (display name)
        (display " -- ")
        (write detail)
        (newline))))

(define (csp-eval-c-ice expr-str)
  (let* ((src (string-append "enum { VAL = (" expr-str ") }; int main(void) { return VAL; }\n"))
         (ast (parse-c99-preprocessed-string src "<ice>"))
         (typed (c99-analyze-program ast)))
    (c99-stage-eval-unit-now typed 'main '())))

(define (csp-vm-run-lir lir-prog)
  (let ((res (eval-lir-program-checked lir-prog 500000)))
    (if (and (pair? res) (eq? (car res) 'ok))
        (bitwise-and (lir-vm-s64 (cadr res)) #xff)
        res)))

(display "=== Test Suite: C99 Stage-Polymorphic CTFE & Subset Cogen (#1397) ===\n")

;;; -----------------------------------------------------------------------
;;; Group 1: CTFE SSOT Parity
;;; -----------------------------------------------------------------------
(display "--- Group 1: CTFE SSOT Parity ---\n")

(csp-assert! "1.1 ice unop parity (neg/uplus/lnot/bit-not)"
            (and (= (c99-stage-eval-ice-unop 'neg 42 #t) -42)
                 (= (c99-stage-eval-ice-unop 'uplus 7 #t) 7)
                 (= (c99-stage-eval-ice-unop 'lnot 0 #t) 1)
                 (= (c99-stage-eval-ice-unop 'lnot 5 #t) 0)
                 (= (c99-stage-eval-ice-unop 'bit-not 0 #t) -1))
            'unop)

(csp-assert! "1.2 ice binop & shift parity"
            (and (= (c99-stage-eval-ice-binop '+ 17 25 #t) 42)
                 (= (c99-stage-eval-ice-binop '- 100 58 #t) 42)
                 (= (c99-stage-eval-ice-binop '* 6 7 #t) 42)
                 (= (c99-stage-eval-ice-binop '/ 85 2 #t) 42)
                 (= (c99-stage-eval-ice-binop 'rem 47 5 #t) 2)
                 (= (c99-stage-eval-ice-binop '<< 3 4 #t) 48)
                 (= (c99-stage-eval-ice-binop '>> 48 2 #t) 12)
                 (= (c99-stage-eval-ice-binop 'bit-xor 15 9 #t) 6)
                 (= (c99-stage-eval-ice-binop 'bit-and 15 6 #t) 6)
                 (= (c99-stage-eval-ice-binop 'bit-or 8 4 #t) 12))
            'binop)

(csp-assert! "1.3 width-aware cast parity"
            (and (= (c99-stage-cast-int 255 'i8) -1)
                 (= (c99-stage-cast-int -1 'u8) 255)
                 (= (c99-stage-cast-int 65535 'i16) -1)
                 (= (c99-stage-cast-int -1 'u16) 65535)
                 (= (c99-stage-cast-int 4294967295 'i32) -1)
                 (= (c99-stage-cast-int -1 'u32) 4294967295)
                 (= (c99-stage-cast-int 99 'bool) 1)
                 (= (c99-stage-cast-int 0 'bool) 0))
            'cast)

(let ((ice-src
       "struct Pair { char a; int b; long c; };\n"
       )
      (full-src
       "struct Pair { char a; int b; long c; };\n\
        enum { E_OFF = (int)__builtin_offsetof(struct Pair, c), E_SZ = (int)sizeof(struct Pair) };\n\
        int main(void) { return ((1 + 2 * 3) << 2) + (int)((unsigned char)-1 == 255 ? 10 : 0) + E_OFF + E_SZ; }\n"))
  (let ((now-val (c99-stage-eval-source-now full-src 'main)))
    ;; (7 << 2)=28 + 10 + 8 + 16 = 62
    (csp-assert! "1.4 sema CTFE enum/sizeof/offsetof/cast == Now evaluator (62)"
                (equal? now-val 62)
                now-val)))

;;; -----------------------------------------------------------------------
;;; Group 2: PSDS Layout Evaporation & Tower Collapse
;;; -----------------------------------------------------------------------
(display "--- Group 2: PSDS Layout Evaporation & Tower Collapse ---\n")

(let* ((src "struct Inner { short x; short y; };\n\
             struct Outer { char tag; struct Inner in; int tail[3]; };\n\
             int main(void) {\n\
               struct Outer o;\n\
               o.tag = 3;\n\
               o.in.x = 10;\n\
               o.in.y = 20;\n\
               o.tail[0] = 5;\n\
               o.tail[2] = 7;\n\
               return o.tag + o.in.x + o.in.y + o.tail[0] + o.tail[2];\n\
             }\n")
       (ast (parse-c99-preprocessed-string src "<psds>"))
       (typed (c99-analyze-program ast))
       (lenv (list-ref typed 3))
       (comp-opt (derive-c99-subset-compiler 'opt))
       (mir (comp-opt typed '((target . mir-ssa))))
       (lir (comp-opt typed '((target . lir))))
       (tc-mir (c99-verify-no-residual-type-dispatch mir))
       (tc-lir (c99-verify-no-residual-type-dispatch lir))
       (psds-st (make-c99-psds-struct 0 'i32 '((a . 1) (b . 2))))
       (idx-off (c99-psds-resolve-index-offset lenv 'i32 5)))
  (csp-assert! "2.1 PSDS struct & index offset resolution"
              (and (c99-psds-val? psds-st)
                   (eq? (c99-psds-kind psds-st) 'struct)
                   (= idx-off 20))
              (list psds-st idx-off))
  (csp-assert! "2.2 Tower Collapse verified on emitted L_mir_ssa"
              (eq? tc-mir #t)
              tc-mir)
  (csp-assert! "2.3 Tower Collapse verified on emitted L_lir_core"
              (eq? tc-lir #t)
              tc-lir)
  (csp-assert! "2.4 Tower Collapse detector catches forbidden symbol (neg)"
              (pair? (c99-verify-no-residual-type-dispatch '((%mov r0 c-struct-layout))))
              'neg-tc))

;;; -----------------------------------------------------------------------
;;; Group 3: Stream/CPS Zero-AST Sink, Backtrack Leak-Free & Fast/Opt
;;; -----------------------------------------------------------------------
(display "--- Group 3: Stream/CPS Zero-AST & Fast/Opt Tiers ---\n")

(let* ((sink (make-c99-mir-stream-sink 'opt))
       (_1 (c99-mir-stream-emit! sink '(%mov (%reg v0) 1)))
       (mk (c99-mir-stream-mark sink))
       (_2 (c99-mir-stream-emit! sink '(%mov (%reg v1) 999)))
       (_3 (c99-mir-stream-rewind! sink mk))
       (_4 (c99-mir-stream-emit! sink '(%return (%reg v0))))
       (insts (c99-mir-stream-finalize sink))
       (stats (c99-mir-stream-stats sink)))
  (csp-assert! "3.1 transactional mark/rewind! leaks zero instructions"
              (and (equal? insts '((%mov (%reg v0) 1) (%return (%reg v0))))
                   (= (cdr (assq 'rollbacks stats)) 1)
                   (= (cdr (assq 'ast-allocs stats)) 0))
              (list insts stats)))

(let ((r-fast (c99-subset-stream-compile-expr "(2 + 3) * (4 + 5) - (10 / 2)" '((tier . fast))))
      (r-opt  (c99-subset-stream-compile-expr "(2 + 3) * (4 + 5) - (10 / 2)" '((tier . opt))))
      (r-tern (c99-subset-stream-compile-expr "1 ? (6 * 7) : (10 / 0)" '((tier . opt)))))
  (let ((ops-fast (cdr (assq 'ops (caddr r-fast))))
        (ops-opt  (cdr (assq 'ops (caddr r-opt))))
        (blk-opt  (cadr r-opt))
        (blk-tern (cadr r-tern)))
    (csp-assert! "3.2 Stream/CPS opt folds constant expr fewer ops than fast"
                (and (eq? (car r-fast) 'ok)
                     (eq? (car r-opt) 'ok)
                     (= (cdr (assq 'ast-allocs (caddr r-opt))) 0)
                     (< ops-opt ops-fast)
                     (equal? (list-ref blk-opt 3) '((%mov (%reg v0) 40) (%return (%reg v0)))))
                (list ops-fast ops-opt blk-opt))
    (csp-assert! "3.3 Stream/CPS opt ternary prunes dead branch cleanly (42)"
                (and (eq? (car r-tern) 'ok)
                     (equal? (list-ref blk-tern 3) '((%mov (%reg v0) 42) (%return (%reg v0)))))
                blk-tern)))

;; Fast vs Opt specialization AST equivalence on foldable C99 fn
(let* ((src "int main(void) { int a = 3; int b = 4; int c = (a * b) + 10; if (1) { return c + 20; } else { return 0; } }\n")
       (ast (parse-c99-preprocessed-string src "<tier>"))
       (typed (c99-analyze-program ast))
       (lir-fast ((derive-c99-subset-compiler 'fast) typed '((target . lir))))
       (lir-opt  ((derive-c99-subset-compiler 'opt) typed '((target . lir))))
       (vf (csp-vm-run-lir lir-fast))
       (vo (csp-vm-run-lir lir-opt)))
  (csp-assert! "3.4 fast vs opt tier parity on VM (42 == 42)"
              (and (equal? vf 42) (equal? vo 42))
              (list vf vo)))

;;; -----------------------------------------------------------------------
;;; Group 4: 4-Way Differential Oracle (Now vs 2nd-Futamura <lir-vm> + emit)
;;; -----------------------------------------------------------------------
(display "--- Group 4: 4-Way Differential Oracle ---\n")

(define *csp-oracle-cases*
  (list
   (list "01_ctfe_arith"
         "enum { BASE = (1 << 4) + 3, MASK = 0x3f };\n\
          int main(void) { int x = (BASE * 3) & MASK; return (x ^ 12) + (int)((signed char)250 < 0 ? 7 : 0); }\n")
   (list "02_nested_struct"
         "struct Pt { int x; int y; };\n\
          struct Rect { char tag; struct Pt tl; struct Pt br; };\n\
          int area(struct Rect *r) { return (r->br.x - r->tl.x) * (r->br.y - r->tl.y); }\n\
          int main(void) { struct Rect rc; rc.tag = 1; rc.tl.x = 2; rc.tl.y = 3; rc.br.x = 9; rc.br.y = 8; return area(&rc) + rc.tag + (int)sizeof(struct Pt); }\n")
   (list "03_array_loop"
         "int sum_arr(int *a, int n) { int s = 0; for (int i = 0; i < n; i++) { s += a[i]; } return s; }\n\
          int main(void) { int arr[6]; arr[0]=1; arr[1]=4; arr[2]=9; arr[3]=16; arr[4]=25; arr[5]=36; return sum_arr(arr, 6); }\n")
   (list "04_ptr_arith"
         "int main(void) { int a[5]; int i = 0; while (i < 5) { a[i] = i * 3 + 1; i++; } int *p = a; p += 2; int *q = p + 2; return (*p) + (*q) + (int)(q - a); }\n")
   (list "05_fib_rec"
         "int fib(int n) { if (n <= 1) return n; return fib(n - 1) + fib(n - 2); }\n\
          int main(void) { return fib(11); }\n")
   (list "06_gcd_while"
         "int gcd(int a, int b) { while (b != 0) { int t = a % b; a = b; b = t; } return a; }\n\
          int main(void) { return gcd(198, 84) + gcd(144, 60); }\n")
   (list "07_do_while_brk"
         "int main(void) { int i = 0; int acc = 0; do { i++; if (i == 3) continue; if (i == 8) break; acc += i * i; } while (i < 20); return acc; }\n")
   (list "08_short_circuit"
         "int main(void) { int x = 0; int a = (0 && (10 / x > 0)); int b = (1 || (10 / x > 0)); int c = 15; return a + b * 10 + ((c > 10 && c < 20) ? 31 : 99); }\n")))

(define *csp-out-dir* (let ((d (get-environment-variable "CSP_OUT_DIR"))) (if (and d (> (string-length d) 0)) d #f)))

(let ((comp2 (futamura-second-projection 'opt 'c99-subset)))
  (csp-assert! "4.0 futamura-second-projection 'c99-subset returns compiler closure"
              (procedure? comp2)
              comp2)
  (for-each
   (lambda (c)
     (let* ((cname (car c))
            (csrc (cadr c))
            (ast (parse-c99-preprocessed-string csrc cname))
            (typed (c99-analyze-program ast))
            (now-v (c99-stage-eval-unit-now typed 'main '()))
            (lir2 (comp2 typed '((target . lir))))
            (vm-v (csp-vm-run-lir lir2))
            (tc-ok (c99-verify-no-residual-type-dispatch lir2))
            (now-rc (if (integer? now-v) (bitwise-and now-v #xff) now-v)))
       (csp-assert! (string-append "4.x " cname " (Now == 2nd-Proj VM, TowerCollapse)")
                    (and (integer? now-v)
                         (equal? now-rc vm-v)
                         (eq? tc-ok #t))
                    (list now-v now-rc vm-v tc-ok))
       (if *csp-out-dir*
           (let ((lines (cons '() '()))
                 (prev-sink (car *emit-line-sink*))
                 (prev-c99 (car *lir-c99-mode*)))
             (set-car! *lir-c99-mode* #t)
             (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
             (guard (ex (else
                         (set-emit-line-sink! prev-sink)
                         (set-car! *lir-c99-mode* prev-c99)
                         (raise ex)))
               (emit-x86-64 lir2 'c-tu))
             (set-emit-line-sink! prev-sink)
             (set-car! *lir-c99-mode* prev-c99)
             (let ((p-c (open-output-file (string-append *csp-out-dir* "/" cname ".c")))
                   (p-s (open-output-file (string-append *csp-out-dir* "/" cname ".s")))
                   (p-e (open-output-file (string-append *csp-out-dir* "/" cname ".expected"))))
               (display csrc p-c)
               (close-output-port p-c)
               (let wloop ((ls (reverse (car lines))))
                 (if (pair? ls)
                     (begin
                       (display (car ls) p-s)
                       (newline p-s)
                       (wloop (cdr ls)))))
               (close-output-port p-s)
               (display now-rc p-e)
               (newline p-e)
               (close-output-port p-e))))))
   *csp-oracle-cases*))

;;; -----------------------------------------------------------------------
;;; Group 5: Security Fail-Closed Guards (CWE-20 / 125 / 190 / 369 / 400)
;;; -----------------------------------------------------------------------
(display "--- Group 5: Security Fail-Closed Guards ---\n")

(let ((e-mode (make-c99-stage-dict 'bogus 'opt))
      (e-tier (derive-c99-subset-compiler 'turbo))
      (e-ast  (c99-stage-eval-unit-now '(not-a-unit) 'main '()))
      (e-div0 (c99-stage-eval-ice-binop '/ 10 0 #t))
      (e-rem0 (c99-stage-eval-ice-binop 'rem 10 0 #t))
      (e-shl  (c99-stage-eval-ice-binop '<< 1 64 #t))
      (e-shr  (c99-stage-eval-ice-binop '>> 8 -1 #t))
      (e-null (c99-stage-eval-source-now "int main(void) { int *p = 0; return *p; }\n" 'main))
      (e-oob  (c99-stage-eval-source-now "int main(void) { int a[2]; a[0] = 1; return a[10]; }\n" 'main))
      (e-fuel (c99-stage-eval-source-now "int main(void) { int i = 0; while (1) { i++; } return i; }\n" 'main))
      (e-dep  (c99-stage-eval-source-now "int r(int n) { return 1 + r(n + 1); }\nint main(void) { return r(0); }\n" 'main))
      (e-psds (let loop ((i 0) (acc '()))
                (if (> i *c99-psds-max-fields*)
                    (make-c99-psds-struct 0 'i32 acc)
                    (loop (+ i 1) (cons (cons i i) acc))))))
  (csp-assert! "5.1 CWE-20 rejects invalid stage mode (C99-STAGE-001)"
              (eq? (c99-stage-err-code e-mode) 'C99-STAGE-001) e-mode)
  (csp-assert! "5.2 CWE-20 rejects invalid opt tier (C99-STAGE-002)"
              (eq? (c99-stage-err-code e-tier) 'C99-STAGE-002) e-tier)
  (csp-assert! "5.3 CWE-20 rejects malformed c-typed-unit (C99-STAGE-003)"
              (eq? (c99-stage-err-code e-ast) 'C99-STAGE-003) e-ast)
  (csp-assert! "5.4 CWE-369 rejects div/rem by zero (C99-STAGE-DIV0)"
              (and (eq? (c99-stage-err-code e-div0) 'C99-STAGE-DIV0)
                   (eq? (c99-stage-err-code e-rem0) 'C99-STAGE-DIV0))
              (list e-div0 e-rem0))
  (csp-assert! "5.5 CWE-190 rejects out-of-range shift (C99-STAGE-SHIFT)"
              (and (eq? (c99-stage-err-code e-shl) 'C99-STAGE-SHIFT)
                   (eq? (c99-stage-err-code e-shr) 'C99-STAGE-SHIFT))
              (list e-shl e-shr))
  (csp-assert! "5.6 CWE-125/787 traps NULL deref (C99-STAGE-NULL)"
              (eq? (c99-stage-err-code e-null) 'C99-STAGE-NULL) e-null)
  (csp-assert! "5.7 CWE-125/787 traps OOB array read (C99-STAGE-OOB)"
              (eq? (c99-stage-err-code e-oob) 'C99-STAGE-OOB) e-oob)
  (csp-assert! "5.8 CWE-400 stops infinite loop (C99-STAGE-FUEL)"
              (eq? (c99-stage-err-code e-fuel) 'C99-STAGE-FUEL) e-fuel)
  (csp-assert! "5.9 CWE-400 stops deep recursion (C99-STAGE-DEPTH)"
              (eq? (c99-stage-err-code e-dep) 'C99-STAGE-DEPTH) e-dep)
  (csp-assert! "5.10 CWE-400 enforces PSDS field limit (C99-STAGE-PSDS-LIMIT)"
              (eq? (c99-stage-err-code e-psds) 'C99-STAGE-PSDS-LIMIT) e-psds))

(display "=== Result: ")
(display (car *csp-pass*))
(display " passed, ")
(display (car *csp-fail*))
(display " failed ===\n")

(if (> (car *csp-fail*) 0)
    (exit 1))
