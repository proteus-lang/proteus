;;; =======================================================================
;;; 4-Way Cross-Backend Differential Oracle Emitter & LIR VM Evaluator
;;; Issue #1276 / DSN-33-13 §5.5 & §6.4 / DSN-33-42
;;;
;;; Compiles each test case ONCE into a single Canonical %lir-program,
;;; evaluates it on <lir-vm> (with bounded fuel & stdout capture), and
;;; emits x86-64 GAS, Portable C, and AArch64 GAS from that EXACT same LIR.
;;;
;;; Conforms strictly to Proteus self-hosting Scheme subset (lint_sexpr):
;;;   - Binary + and * only
;;;   - No first-class car / cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

(define *b4-vm-fuel* 2000000)

(define (b4-str-has-bad-char? s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (>= i n)
          #f
          (let ((c (char->integer (string-ref s i))))
            (if (or (< c 32) (= c 127))
                #t
                (loop (+ i 1))))))))

(define (b4-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (if (> nl hl)
        #f
        (let ((limit (- hl nl)))
          (let loop ((i 0))
            (cond
              ((> i limit) #f)
              ((string=? (substring hay i (+ i nl)) needle) #t)
              (else (loop (+ i 1)))))))))

(define (b4-safe-out-dir dir)
  (cond
    ((not (string? dir))
     (error "PROTEUS_4WAY_OUT_DIR must be set (CWE-22)" dir))
    ((= (string-length dir) 0)
     (error "PROTEUS_4WAY_OUT_DIR must be non-empty (CWE-22)" dir))
    ((b4-str-has-bad-char? dir)
     (error "PROTEUS_4WAY_OUT_DIR contains control character (CWE-22)" dir))
    ((b4-str-contains? dir "..")
     (error "PROTEUS_4WAY_OUT_DIR forbids parent traversal '..' (CWE-22)" dir))
    (else dir)))

(define (b4-write-text path text)
  (let ((p (open-output-file path)))
    (display text p)
    (close-output-port p)))

(define (b4-write-lines path lines)
  (let ((p (open-output-file path)))
    (let loop ((ls lines))
      (if (pair? ls)
          (begin
            (display (car ls) p)
            (newline p)
            (loop (cdr ls)))))
    (close-output-port p)))

(define (b4-capture-lines thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*)))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (let ((err-box (cons #f '())))
      (guard (ex (else (set-car! err-box ex)))
        (thunk))
      (set-emit-line-sink! prev)
      (if (car err-box)
          (raise (car err-box))
          (reverse (car lines))))))

(define (b4-emit-case-artifacts! out-dir case-id kind lir gc-mode vm-status vm-val vm-out)
  (let ((base (string-append out-dir "/" case-id)))
    (b4-write-text (string-append base ".vm.meta")
                   (string-append vm-status "\n"
                                  (if (integer? vm-val)
                                      (number->string vm-val)
                                      (let ((sp (open-output-string)))
                                        (write vm-val sp)
                                        (get-output-string sp)))
                                  "\n"))
    (b4-write-text (string-append base ".vm.out") vm-out)
    (let ((x86-lines (b4-capture-lines (lambda () (emit-x86-64 lir gc-mode)))))
      (b4-write-lines (string-append base ".x86.s") x86-lines))
    (let ((c-lines (b4-capture-lines (lambda () (emit-c lir gc-mode)))))
      (b4-write-lines (string-append base ".c") c-lines))
    (let ((arm-lines (b4-capture-lines (lambda () (emit-aarch64 lir gc-mode)))))
      (b4-write-lines (string-append base ".arm.s") arm-lines))
    (let ((scm-lines (b4-capture-lines (lambda () (emit-scheme lir gc-mode)))))
      (b4-write-lines (string-append base ".scm") scm-lines))
    (list case-id kind)))

(define (b4-run-scheme-case! out-dir case-id exprs)
  (display "  [EMIT] scheme/") (display case-id) (newline)
  (reset-compiler-context!)
  (let* ((lir (run-pass-pipeline exprs #f #f))
         (res (eval-lir-program-scheme-checked lir *b4-vm-fuel*))
         (st (car res)))
    (if (eq? st 'ok)
        (b4-emit-case-artifacts! out-dir case-id "scheme" lir 'none "ok" (cadr res) "")
        (b4-emit-case-artifacts! out-dir case-id "scheme" lir 'none
                                 (symbol->string st) (if (pair? (cdr res)) (cadr res) -1) ""))))

;; Minimal C99 stdout helper built exclusively on putchar/puts (zero libc-dev needed on AArch64)
(define *b4-c99-io-preamble*
  (string-append
   "extern int putchar(int c);\n"
   "extern int puts(const char *s);\n"
   "static void b4_put_u64(unsigned long long v) {\n"
   "  char buf[24];\n"
   "  int n = 0;\n"
   "  if (v == 0) { putchar('0'); return; }\n"
   "  while (v > 0) {\n"
   "    buf[n] = (char)('0' + (v % 10ULL));\n"
   "    v = v / 10ULL;\n"
   "    n = n + 1;\n"
   "  }\n"
   "  while (n > 0) {\n"
   "    n = n - 1;\n"
   "    putchar((int)buf[n]);\n"
   "  }\n"
   "}\n"
   "static void b4_put_i64(long long v) {\n"
   "  unsigned long long uv;\n"
   "  if (v < 0) {\n"
   "    putchar('-');\n"
   "    uv = (unsigned long long)(-(v + 1)) + 1ULL;\n"
   "  } else {\n"
   "    uv = (unsigned long long)v;\n"
   "  }\n"
   "  b4_put_u64(uv);\n"
   "}\n"
   "static void b4_put_hex(unsigned long long v) {\n"
   "  const char *hex = \"0123456789abcdef\";\n"
   "  int i;\n"
   "  putchar('0'); putchar('x');\n"
   "  for (i = 60; i >= 0; i = i - 4) {\n"
   "    putchar((int)hex[(v >> i) & 15ULL]);\n"
   "  }\n"
   "}\n"
   "static void b4_nl(void) { putchar('\\n'); }\n"))

(define (b4-run-c99-case-opt! out-dir case-id body-src run-o2?)
  (display "  [EMIT] c99/") (display case-id) (newline)
  (let* ((full-src (string-append *b4-c99-io-preamble* body-src))
         (fname (string-append case-id ".c"))
         (lir0 (c99-compile-string-to-lir full-src fname '()))
         (lir (if run-o2?
                  (let ((lir-pco (if (pco-form-has-any-marker? lir0)
                                     (lir-pco-optimize lir0)
                                     lir0)))
                    (lir-set-c99-mode! #t)
                    (let ((opt-res (run-c99-o2-fixpoint-pipeline lir-pco)))
                      (lir-set-c99-mode! #f)
                      opt-res))
                  lir0))
         (out-buf (cons '() '())))
    (set-lir-vm-stdout-sink! (lambda (s) (set-car! out-buf (cons s (car out-buf)))))
    (let ((err-box (cons #f '()))
          (res-box (cons #f '())))
      (guard (ex (else (set-car! err-box ex)))
        (set-car! res-box (c99-eval-lir-program-checked lir *b4-vm-fuel*)))
      (set-lir-vm-stdout-sink! #f)
      (if (car err-box) (raise (car err-box)))
      (let* ((res (car res-box))
             (st (car res))
             (stdout-str (apply string-append (reverse (car out-buf)))))
        (if (eq? st 'ok)
            (let ((rc (modulo (cadr res) 256)))
              (b4-emit-case-artifacts! out-dir case-id "c99" lir 'c-tu "ok" rc stdout-str))
            (b4-emit-case-artifacts! out-dir case-id "c99" lir 'c-tu
                                     (symbol->string st) -1 stdout-str))))))

(define (b4-run-c99-case! out-dir case-id body-src)
  (b4-run-c99-case-opt! out-dir case-id body-src #f))

(define (b4-run-poly-case! out-dir case-id lir)
  (display "  [EMIT] polyglot/") (display case-id) (newline)
  (reset-compiler-context!)
  (let* ((res (eval-lir-program-scheme-checked lir *b4-vm-fuel*))
         (st (car res)))
    (if (eq? st 'ok)
        (b4-emit-case-artifacts! out-dir case-id "polyglot" lir 'none "ok" (cadr res) "")
        (b4-emit-case-artifacts! out-dir case-id "polyglot" lir 'none
                                 (symbol->string st) (if (pair? (cdr res)) (cadr res) -1) ""))))

;;; -----------------------------------------------------------------------
;;; Group 1: Scheme Corpus (10 cases)
;;; -----------------------------------------------------------------------
(define *b4-scheme-cases*
  (list
   (list "scm_arith_neg"
         '((let ((a -100) (b 7) (c 13))
             (+ (* a b) (- (quotient -97 5) c)))))
   (list "scm_cond_logic"
         '((let ((x 15) (y -4))
             (let ((a (if (and (< y 0) (> x 10)) 31 0))
                   (b (if (or (<= x 0) (>= y -4)) 19 0))
                   (c (if (not (= x y)) 7 0)))
               (+ a (+ b c))))))
   (list "scm_fib_rec"
         '((letrec ((fib (lambda (n)
                           (if (< n 2)
                               n
                               (+ (fib (- n 1)) (fib (- n 2)))))))
             (fib 12))))
   (list "scm_tco_loop"
         '((let loop ((i 0) (acc 0))
             (if (= i 10000)
                 acc
                 (loop (+ i 1) (+ acc i))))))
   (list "scm_closures_hof"
         '((let ((make-adder (lambda (k) (lambda (x) (+ x k))))
                 (compose (lambda (f g) (lambda (x) (f (g x))))))
             (let ((f (compose (make-adder 17)
                               (lambda (z) (* z 3)))))
               (+ (f 9) (f 12))))))
   (list "scm_mutual_letrec"
         '((letrec ((my-even (lambda (n)
                               (if (= n 0) #t (my-odd (- n 1)))))
                    (my-odd (lambda (n)
                              (if (= n 0) #f (my-even (- n 1))))))
             (let loop ((i 0) (acc 0))
               (if (> i 25)
                   acc
                   (loop (+ i 1)
                         (if (my-even i) (+ acc i) (+ acc 1))))))))
   (list "scm_pairs_lists"
         '((letrec ((build (lambda (n acc)
                             (if (<= n 0)
                                 acc
                                 (build (- n 1) (cons n acc)))))
                    (sum (lambda (xs total)
                           (if (null? xs)
                               total
                               (if (pair? xs)
                                   (sum (cdr xs) (+ total (car xs)))
                                   total)))))
             (sum (build 30 '()) 0))))
   (list "scm_vectors_mut"
         '((let ((v (make-vector 6 0)))
             (vector-set! v 0 3)
             (vector-set! v 1 7)
             (vector-set! v 2 11)
             (vector-set! v 3 13)
             (vector-set! v 4 17)
             (vector-set! v 5 19)
             (+ (vector-length v)
                (+ (+ (vector-ref v 0) (vector-ref v 2))
                   (+ (vector-ref v 4) (vector-ref v 5)))))))
   (list "scm_do_iter"
         '((do ((i 1 (+ i 1))
                (a 0 b)
                (b 1 (+ a b)))
               ((> i 14) (+ a b)))))
   (list "scm_case_lambda"
         '((let ((fn (case-lambda
                       (() 5)
                       ((x) (* x 3))
                       ((x y) (+ (* x 2) y)))))
             (+ (fn) (+ (fn 7) (fn 11 13))))))
   (list "scm_bitwise_shift_xor"
         '((let* ((dyn-ash (lambda (x k) (arithmetic-shift x k)))
                  (dyn-bash (lambda (x k) (bitwise-arithmetic-shift x k)))
                  (dyn-xor (lambda (a b) (bitwise-xor a b)))
                  (fx-max 2305843009213693951)
                  (fx-min -2305843009213693952)
                  (rotr (lambda (x r m l)
                          (let ((xu (bitwise-and x 4294967295)))
                            (bitwise-ior (arithmetic-shift xu r)
                                         (arithmetic-shift (bitwise-and xu m) l)))))
                  ;; Constant shifts (positive, negative, floor, saturation, boundaries)
                  (c0 (+ (arithmetic-shift 42 0) (bitwise-arithmetic-shift 42 0)))
                  (c1 (+ (arithmetic-shift -3 -1) (bitwise-arithmetic-shift -4 -1)))
                  (c2 (+ (arithmetic-shift -1 -62) (arithmetic-shift -1 -1000)))
                  (c3 (+ (arithmetic-shift fx-max -60) (arithmetic-shift fx-max -61)))
                  (c4 (+ (arithmetic-shift fx-min -60) (arithmetic-shift fx-min -61)))
                  (c5 (if (= (arithmetic-shift -1 61) fx-min) 100 0))
                  (c6 (if (= (arithmetic-shift 1 60) 1152921504606846976) 200 0))
                  ;; Dynamic shifts across arithmetic-shift & bitwise-arithmetic-shift
                  (d0 (+ (dyn-ash 13 5) (dyn-bash -3 -1)))
                  (d1 (+ (dyn-ash -1 -62) (dyn-bash fx-min -61)))
                  (d2 (+ (dyn-ash fx-max -62) (dyn-bash fx-min -1000)))
                  (d3 (if (= (dyn-ash -1 61) fx-min) 300 0))
                  (d4 (if (= (dyn-bash 1 60) 1152921504606846976) 400 0))
                  ;; SHA-256-like loop with loop-param u-bits propagation & bitwise-xor
                  (sha-acc
                   (let loop ((i 0) (a #x6a09e667) (b #xbb67ae85))
                     (if (= i 16)
                         (bitwise-and (dyn-xor a b) 65535)
                         (let* ((s0 (bitwise-xor (bitwise-xor (rotr a -2 3 30) (rotr a -13 8191 19))
                                                 (rotr a -22 4194303 10)))
                                (na (bitwise-and (+ (+ a b) s0) 4294967295)))
                           (loop (+ i 1) na a))))))
              (+ (+ (+ (+ c0 c1) (+ c2 c3))
                    (+ (+ c4 c5) (+ c6 d0)))
                 (+ (+ (+ d1 d2) (+ d3 d4))
                    sha-acc)))))))

;;; -----------------------------------------------------------------------
;;; Group 2: C99 Corpus (10 cases)
;;; -----------------------------------------------------------------------
(define *b4-c99-cases*
  (list
   (list "c99_int_arith_wrap"
         (string-append
          "#include <stdint.h>\n"
          "static int64_t sar_neg(int64_t x, int n) { return x >> n; }\n"
          "static uint64_t wrap_mul(uint64_t a, uint64_t b) { return a * b; }\n"
          "int main(void) {\n"
          "  int8_t s8 = -42;\n"
          "  int16_t s16 = -1025;\n"
          "  int32_t s32 = -70000;\n"
          "  uint8_t u8 = 250;\n"
          "  uint16_t u16 = 60000;\n"
          "  int64_t a = sar_neg(-1024LL, 3);\n"
          "  int64_t b = sar_neg(-1LL, 5);\n"
          "  uint64_t m = wrap_mul(1000000000000ULL, 1000000000000ULL);\n"
          "  uint64_t bw = ((uint64_t)0xF0F0ULL ^ 0x0FF0ULL) | ((~0x1234ULL) & 0xFFFFULL);\n"
          "  b4_put_i64((long long)s8); putchar(' ');\n"
          "  b4_put_i64((long long)s16); putchar(' ');\n"
          "  b4_put_i64((long long)s32); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)u8 + (unsigned long long)u16); b4_nl();\n"
          "  b4_put_i64((long long)a); putchar(' ');\n"
          "  b4_put_i64((long long)b); putchar(' ');\n"
          "  b4_put_hex((unsigned long long)m); putchar(' ');\n"
          "  b4_put_hex((unsigned long long)bw); b4_nl();\n"
          "  return 11;\n"
          "}\n"))
   (list "c99_div_rem"
         (string-append
          "#include <stdint.h>\n"
          "int main(void) {\n"
          "  int64_t s1 = -97LL / 5LL;\n"
          "  int64_t r1 = -97LL % 5LL;\n"
          "  int64_t s2 = 97LL / -5LL;\n"
          "  int64_t r2 = 97LL % -5LL;\n"
          "  uint64_t u1 = 0x1000000000000005ULL / 7ULL;\n"
          "  uint64_t ur = 0x1000000000000005ULL % 7ULL;\n"
          "  b4_put_i64((long long)s1); putchar(' ');\n"
          "  b4_put_i64((long long)r1); putchar(' ');\n"
          "  b4_put_i64((long long)s2); putchar(' ');\n"
          "  b4_put_i64((long long)r2); b4_nl();\n"
          "  b4_put_u64((unsigned long long)u1); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)ur); b4_nl();\n"
          "  return 13;\n"
          "}\n"))
   (list "c99_switch_dense_jt"
         (string-append
          "static int sw_dense(int k) {\n"
          "  switch (k) {\n"
          "    case 2: return 101;\n"
          "    case 3: return 103;\n"
          "    case 4: return 107;\n"
          "    case 5: return 109;\n"
          "    case 6: return 113;\n"
          "    case 7: return 127;\n"
          "    case 8: return 131;\n"
          "    case 9: return 137;\n"
          "    case 10: return 139;\n"
          "    case 11: return 149;\n"
          "    default: return 7;\n"
          "  }\n"
          "}\n"
          "int main(void) {\n"
          "  int i;\n"
          "  long long sum = 0;\n"
          "  for (i = 0; i <= 13; i = i + 1) {\n"
          "    int v = sw_dense(i);\n"
          "    sum = sum + (long long)v * (long long)(i + 1);\n"
          "  }\n"
          "  b4_put_i64(sum); b4_nl();\n"
          "  return 17;\n"
          "}\n"))
   (list "c99_fp64_bitcast"
         (string-append
          "#include <stdint.h>\n"
          "union f64_bits { double d; uint64_t u; };\n"
          "static uint64_t d2u(double x) { union f64_bits fb; fb.d = x; return fb.u; }\n"
          "static double u2d(uint64_t u) { union f64_bits fb; fb.u = u; return fb.d; }\n"
          "int main(void) {\n"
          "  double a = 3.5;\n"
          "  double b = 2.25;\n"
          "  double c = ((a * b) + 1.125) / 2.0;\n"
          "  double neg = -c;\n"
          "  int cmp = (c > 4.0) ? 10 : 20;\n"
          "  int64_t trunc_v = (int64_t)(c * 16.0);\n"
          "  uint64_t bits = d2u(c);\n"
          "  double rt = u2d(bits);\n"
          "  b4_put_hex((unsigned long long)bits); putchar(' ');\n"
          "  b4_put_hex((unsigned long long)d2u(neg)); putchar(' ');\n"
          "  b4_put_hex((unsigned long long)d2u(rt)); b4_nl();\n"
          "  b4_put_i64((long long)cmp); putchar(' ');\n"
          "  b4_put_i64((long long)trunc_v); b4_nl();\n"
          "  return 19;\n"
          "}\n"))
   (list "c99_structs_arrays_ptrs"
         (string-append
          "#include <stdint.h>\n"
          "struct Item { char tag; short code; int val; int64_t big; };\n"
          "static struct Item g_items[3] = {\n"
          "  { 1, 10, 100, -1000LL },\n"
          "  { 2, 20, 200, 2000LL },\n"
          "  { 3, 30, 300, -3000LL }\n"
          "};\n"
          "static int64_t g_bss[4];\n"
          "int main(void) {\n"
          "  int i;\n"
          "  int64_t acc = 0;\n"
          "  for (i = 0; i < 3; i = i + 1) {\n"
          "    struct Item *p = &g_items[i];\n"
          "    g_bss[i] = (int64_t)p->tag + (int64_t)p->code + (int64_t)p->val + p->big;\n"
          "    acc = acc + g_bss[i];\n"
          "  }\n"
          "  g_bss[3] = acc;\n"
          "  b4_put_i64((long long)g_bss[0]); putchar(' ');\n"
          "  b4_put_i64((long long)g_bss[1]); putchar(' ');\n"
          "  b4_put_i64((long long)g_bss[2]); putchar(' ');\n"
          "  b4_put_i64((long long)g_bss[3]); b4_nl();\n"
          "  return 23;\n"
          "}\n"))
   (list "c99_recursion_fnptr"
         (string-append
          "typedef int (*binop_fn)(int, int);\n"
          "static int op_add(int a, int b) { return a + b; }\n"
          "static int op_sub(int a, int b) { return a - b; }\n"
          "static int op_mul(int a, int b) { return a * b; }\n"
          "static int fact(int n) { return (n <= 1) ? 1 : (n * fact(n - 1)); }\n"
          "static binop_fn g_ops[3] = { op_add, op_sub, op_mul };\n"
          "int main(void) {\n"
          "  int r = 10;\n"
          "  r = g_ops[0](r, 7);\n"
          "  r = g_ops[2](r, 3);\n"
          "  r = g_ops[1](r, 9);\n"
          "  b4_put_i64((long long)r); putchar(' ');\n"
          "  b4_put_i64((long long)fact(7)); b4_nl();\n"
          "  return 29;\n"
          "}\n"))
   (list "c99_atomics_rmw"
         (string-append
          "#include <stdint.h>\n"
          "static uint64_t g_a64 = 0;\n"
          "static uint32_t g_a32 = 0;\n"
          "int main(void) {\n"
          "  __atomic_store_n(&g_a64, 10ULL, 5);\n"
          "  uint64_t old1 = __atomic_fetch_add(&g_a64, 25ULL, 5);\n"
          "  uint64_t old2 = __atomic_fetch_sub(&g_a64, 5ULL, 5);\n"
          "  uint64_t old3 = __atomic_fetch_or(&g_a64, 1ULL, 5);\n"
          "  uint64_t old4 = __atomic_fetch_xor(&g_a64, 3ULL, 5);\n"
          "  uint64_t old5 = __atomic_fetch_and(&g_a64, 0xFFULL, 5);\n"
          "  uint64_t xchg = __atomic_exchange_n(&g_a64, 42ULL, 5);\n"
          "  uint64_t exp_miss = 99ULL;\n"
          "  int ok_miss = __atomic_compare_exchange_n(&g_a64, &exp_miss, 77ULL, 0, 5, 5);\n"
          "  uint64_t exp_hit = 42ULL;\n"
          "  int ok_hit = __atomic_compare_exchange_n(&g_a64, &exp_hit, 123ULL, 0, 5, 5);\n"
          "  uint64_t fin64 = __atomic_load_n(&g_a64, 5);\n"
          "  __atomic_store_n(&g_a32, 100U, 5);\n"
          "  uint32_t o32 = __atomic_fetch_add(&g_a32, 23U, 5);\n"
          "  uint32_t f32 = __atomic_load_n(&g_a32, 5);\n"
          "  b4_put_u64((unsigned long long)old1); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)old2); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)old3); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)old4); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)old5); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)xchg); b4_nl();\n"
          "  b4_put_i64((long long)ok_miss); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)exp_miss); putchar(' ');\n"
          "  b4_put_i64((long long)ok_hit); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)fin64); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)o32); putchar(' ');\n"
          "  b4_put_u64((unsigned long long)f32); b4_nl();\n"
          "  return 31;\n"
          "}\n"))
   (list "c99_dynamic_alloca"
         (string-append
          "#include <alloca.h>\n"
          "#include <stdint.h>\n"
          "static int64_t sum_buf(int64_t *p, int n) {\n"
          "  int i; int64_t s = 0;\n"
          "  for (i = 0; i < n; i = i + 1) s = s + p[i];\n"
          "  return s;\n"
          "}\n"
          "static int64_t run_dyn(int k) {\n"
          "  char *raw = (char *)alloca((size_t)(k + 21));\n"
          "  int64_t *arr = (int64_t *)alloca((size_t)(k * 8));\n"
          "  int i;\n"
          "  for (i = 0; i < k + 21; i = i + 1) raw[i] = (char)(i & 15);\n"
          "  for (i = 0; i < k; i = i + 1) arr[i] = (int64_t)((i + 1) * 10 + (int)raw[i]);\n"
          "  return sum_buf(arr, k);\n"
          "}\n"
          "int main(void) {\n"
          "  b4_put_i64((long long)run_dyn(5)); putchar(' ');\n"
          "  b4_put_i64((long long)run_dyn(9)); b4_nl();\n"
          "  return 37;\n"
          "}\n"))
   (list "c99_loop_phi_cycle"
         (string-append
          "#include <stdint.h>\n"
          "int main(void) {\n"
          "  int64_t a = 1, b = 2, c = 3;\n"
          "  int i;\n"
          "  for (i = 0; i < 20; i = i + 1) {\n"
          "    int64_t na = b;\n"
          "    int64_t nb = c;\n"
          "    int64_t nc = a + b;\n"
          "    a = na; b = nb; c = nc;\n"
          "  }\n"
          "  b4_put_i64((long long)a); putchar(' ');\n"
          "  b4_put_i64((long long)b); putchar(' ');\n"
          "  b4_put_i64((long long)c); b4_nl();\n"
          "  return 41;\n"
          "}\n"))
   (list "c99_weak_and_alias"
         (string-append
          "__attribute__((weak)) int b4_weak_fn(int x) { return x * 3 + 1; }\n"
          "__attribute__((weak)) int b4_weak_data = 55;\n"
          "int b4_real_target(int x) { return x + 100; }\n"
          "extern int b4_strong_alias(int x) __attribute__((alias(\"b4_real_target\")));\n"
          "extern int b4_weak_alias(int x) __attribute__((weak, alias(\"b4_real_target\")));\n"
          "int main(void) {\n"
          "  int r = b4_weak_fn(7) + b4_weak_data + b4_strong_alias(5) + b4_weak_alias(11);\n"
          "  b4_put_i64((long long)r); b4_nl();\n"
          "  return 43;\n"
          "}\n"))))

;;; -----------------------------------------------------------------------
;;; Group 3: Mixed Polyglot LIR Corpus (4 cases)
;;; -----------------------------------------------------------------------
(define *b4-poly-cases*
  (list
   (list "poly_scm_c99_arith"
         (lir-make-program
          '() '() '()
          (list
           (lir-make-function
            'poly_c_helper '(x y) 16
            '((%mov %ret %arg0)
              (%raw-add %ret %arg1)
              (%not %ret)
              (%not %ret)
              (%raw-mul %ret 3)
              (%return %ret))
            '((lang c99) (abi sysv-abi))))
          '(%lir-main
            (frame-size 16)
            (body
              (%mov %arg0 9)
              (%mov %arg1 5)
              (%direct-call poly_c_helper 0)
              (%raw-mul %ret 4)
              (%return %ret)))))
   (list "poly_c99_data_switch"
         (lir-make-program
          '()
          '((bytes poly_tbl 8 10 20 30 40 50 60 70 80))
          '()
          (list
           (lir-make-function
            'poly_sw '(k) 16
            '((%switch %arg0 .L_psw_def
                       ((0 .L_psw_0)
                        (1 .L_psw_1)
                        (2 .L_psw_2)
                        (3 .L_psw_3)
                        (4 .L_psw_4)
                        (5 .L_psw_5)))
              (%label .L_psw_0) (%mov %ret 11) (%jump .L_psw_done)
              (%label .L_psw_1) (%mov %ret 22) (%jump .L_psw_done)
              (%label .L_psw_2) (%mov %ret 33) (%jump .L_psw_done)
              (%label .L_psw_3) (%mov %ret 44) (%jump .L_psw_done)
              (%label .L_psw_4) (%mov %ret 55) (%jump .L_psw_done)
              (%label .L_psw_5) (%mov %ret 66) (%jump .L_psw_done)
              (%label .L_psw_def) (%mov %ret 99)
              (%label .L_psw_done)
              (%global-addr %arg0 poly_tbl)
              (%load-byte-zx %arg1 %arg0 2)
              (%raw-add %ret %arg1)
              (%return %ret))
            '((lang c99) (abi sysv-abi))))
          '(%lir-main
            (frame-size 16)
            (body
              (%mov %arg0 3)
              (%direct-call poly_sw 0)
              (%raw-mul %ret 4)
              (%return %ret)))))
   (list "poly_c99_bitcast_atomic"
         (lir-make-program
          '()
          '((bytes poly_aslot 8 0 0 0 0 0 0 0 0))
          '()
          (list
           (lir-make-function
            'poly_ba '(v) 16
            '((%bitcast-i64-to-f64 %f0 %arg0)
              (%bitcast-f64-to-i64 %tmp0 %f0)
              (%global-addr %arg1 poly_aslot)
              (%c-atomic-store u64 %arg1 %tmp0 5)
              (%mov %arg3 12)
              (%c-atomic-fetch-op add u64 %arg2 %arg1 %arg3)
              (%c-atomic-load u64 %ret %arg1)
              (%return %ret))
            '((lang c99) (abi sysv-abi))))
          '(%lir-main
            (frame-size 16)
            (body
              (%mov %arg0 30)
              (%direct-call poly_ba 0)
              (%raw-mul %ret 4)
              (%return %ret)))))
   (list "poly_phi_cycle"
         (lir-make-program
          '() '() '()
          (list
           (lir-make-function
            'poly_rot '(n) 16
            '((%mov %arg1 1)
              (%mov %arg2 2)
              (%mov %arg3 3)
              (%direct-jump .L_prot_hdr (%arg0 %arg1 %arg2 %arg3))
              (%block .L_prot_hdr (%arg0 %arg1 %arg2 %arg3)
                (%cmp %arg0 0)
                (%jump-cond jle .L_prot_done)
                (%direct-jump .L_prot_step (%arg0 %arg1 %arg2 %arg3)))
              (%block .L_prot_step (%arg0 %arg1 %arg2 %arg3)
                (%mov %tmp0 %arg1)
                (%raw-add %tmp0 %arg2)
                (%raw-sub %arg0 1)
                (%direct-jump .L_prot_hdr (%arg0 %arg2 %arg3 %tmp0)))
              (%label .L_prot_done)
              (%mov %ret %arg1)
              (%return %ret))
            '((lang c99) (abi sysv-abi))))
          '(%lir-main
            (frame-size 16)
            (body
              (%mov %arg0 10)
              (%direct-call poly_rot 0)
              (%raw-mul %ret 4)
              (%return %ret)))))
   (list "poly_vec_128_o4"
         (lir-make-program
          '()
          '((bytes poly_vbuf 64
                   0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
                   0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
                   0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
                   0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0))
          '()
          (list
           (lir-make-function
            'poly_vec_all '() 16
            '((%global-addr %arg2 poly_vbuf)
              (%raw-add %arg2 3)
              (%mov %tmp0 10)
              (%vsplat-i32x4 %f1 %tmp0)
              (%mov %tmp0 3)
              (%vsplat-i32x4 %f2 %tmp0)
              (%vadd-i32x4 %f1 %f2)
              (%vstore-128 %arg2 0 %f1)
              (%vload-128 %f3 %arg2 0)
              (%vsub-i32x4 %f3 %f2)
              (%vstore-128 %arg2 0 %f3)
              (%load-typed i32 %arg0 %arg2 0)
              (%load-typed i32 %tmp0 %arg2 12)
              (%raw-add %arg0 %tmp0)
              (%mov %tmp0 100)
              (%vsplat-i64x2 %f4 %tmp0)
              (%mov %tmp0 25)
              (%vsplat-i64x2 %f5 %tmp0)
              (%vadd-i64x2 %f4 %f5)
              (%vsub-i64x2 %f4 %f5)
              (%vmov-128 %f6 %f4)
              (%vxor-128 %f6 %f4)
              (%vor-128 %f6 %f4)
              (%vand-128 %f6 %f4)
              (%vstore-128 %arg2 16 %f6)
              (%load-typed i64 %tmp0 %arg2 16)
              (%raw-add %arg0 %tmp0)
              (%mov %tmp0 10)
              (%sitofp %f6 %tmp0)
              (%mov %tmp0 20)
              (%sitofp %f7 %tmp0)
              (%vpack-f64x2 %f8 %f6 %f7)
              (%mov %tmp0 2)
              (%sitofp %f9 %tmp0)
              (%vpack-f64x2 %f10 %f9 %f9)
              (%vadd-f64x2 %f8 %f10)
              (%vmul-f64x2 %f8 %f10)
              (%vsub-f64x2 %f8 %f10)
              (%vdiv-f64x2 %f8 %f10)
              (%vextract-f64x2 %f11 %f8 0)
              (%vextract-f64x2 %f12 %f8 1)
              (%fptosi %tmp0 %f11)
              (%raw-add %arg0 %tmp0)
              (%fptosi %tmp0 %f12)
              (%raw-add %arg0 %tmp0)
              (%mov %ret %arg0)
              (%return %ret))
            '((lang c99) (abi sysv-abi))))
          '(%lir-main
            (frame-size 16)
            (body
              (%direct-call poly_vec_all 0)
              (%raw-mul %ret 4)
              (%return %ret)))))))

(define *b4-c99-o2-cases*
  (list
   (list "c99_opt_o4_slp_unroll"
         (string-append
          "#include <stdint.h>\n"
          "static void daxpy_o4(double *restrict y, const double *restrict x, double a, int n) {\n"
          "  for (int i = 0; i < n; i = i + 1) y[i] = y[i] + a * x[i];\n"
          "}\n"
          "static void add_i32_o4(int32_t *restrict out, const int32_t *restrict a, const int32_t *restrict b, int n) {\n"
          "  for (int i = 0; i < n; i = i + 1) out[i] = a[i] + b[i];\n"
          "}\n"
          "static void xor_u64_o4(uint64_t *restrict out, const uint64_t *restrict a, const uint64_t *restrict b, int n) {\n"
          "  for (int i = 0; i < n; i = i + 1) out[i] = a[i] ^ b[i];\n"
          "}\n"
          "int main(void) {\n"
          "  double y[11], x[11];\n"
          "  int32_t ia[13], ib[13], io[13];\n"
          "  uint64_t ua[9], ub[9], uo[9];\n"
          "  int i;\n"
          "  for (i = 0; i < 11; i = i + 1) { y[i] = (double)(i * 2); x[i] = (double)(i + 1); }\n"
          "  daxpy_o4(y, x, 3.0, 11);\n"
          "  for (i = 0; i < 13; i = i + 1) { ia[i] = i * 5 - 3; ib[i] = i * 2 + 7; }\n"
          "  add_i32_o4(io, ia, ib, 13);\n"
          "  for (i = 0; i < 9; i = i + 1) { ua[i] = 0x100000001ULL * (uint64_t)(i + 1); ub[i] = 0x0f0f0f0f0f0f0f0fULL; }\n"
          "  xor_u64_o4(uo, ua, ub, 9);\n"
          "  b4_put_i64((long long)y[0]); putchar(' ');\n"
          "  b4_put_i64((long long)y[10]); putchar(' ');\n"
          "  b4_put_i64((long long)io[0]); putchar(' ');\n"
          "  b4_put_i64((long long)io[12]); putchar(' ');\n"
          "  b4_put_hex((unsigned long long)uo[8]); b4_nl();\n"
          "  return 47;\n"
          "}\n"))))

(define (b4-main)
  (let* ((out-dir (b4-safe-out-dir (get-environment-variable "PROTEUS_4WAY_OUT_DIR")))
         (manifest-box (cons '() '())))
    (display "=== Emitting 5-Way Cross-Backend Differential Corpus (#1276 / #1286) ===\n")
    (let s-lp ((cs *b4-scheme-cases*))
      (if (pair? cs)
          (let ((c (car cs)))
            (set-car! manifest-box
                      (cons (b4-run-scheme-case! out-dir (car c) (cadr c))
                            (car manifest-box)))
            (s-lp (cdr cs)))))
    (let c-lp ((cs *b4-c99-cases*))
      (if (pair? cs)
          (let ((c (car cs)))
            (set-car! manifest-box
                      (cons (b4-run-c99-case! out-dir (car c) (cadr c))
                            (car manifest-box)))
            (c-lp (cdr cs)))))
    (let co2-lp ((cs *b4-c99-o2-cases*))
      (if (pair? cs)
          (let ((c (car cs)))
            (set-car! manifest-box
                      (cons (b4-run-c99-case-opt! out-dir (car c) (cadr c) #t)
                            (car manifest-box)))
            (co2-lp (cdr cs)))))
    (let p-lp ((cs *b4-poly-cases*))
      (if (pair? cs)
          (let ((c (car cs)))
            (set-car! manifest-box
                      (cons (b4-run-poly-case! out-dir (car c) (cadr c))
                            (car manifest-box)))
            (p-lp (cdr cs)))))
    (let ((manifest-lines
           (map (lambda (e) (string-append (car e) " " (cadr e)))
                (reverse (car manifest-box)))))
      (b4-write-lines (string-append out-dir "/manifest.txt") manifest-lines)
      (display "Emitted ")
      (display (length manifest-lines))
      (display " cases to ")
      (display out-dir)
      (newline))))

(b4-main)
