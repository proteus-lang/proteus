;;; =======================================================================
;;; Deterministic UB-free random C99 program generator for differential testing
;;; Migrated from scripts/gen_ubfree_c99.py (Issue #1106 / #1051)
;;; =======================================================================

(define *max-count* 10000)

(define (fail-exit msg)
  (display "Error: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

;; CWE-22 path safety check: reject empty, NUL bytes, or '..' traversal components
(define (safe-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (let ((n (string-length path)))
         (let loop ((i 0))
           (cond
             ((>= i n) #t)
             ((= (char->integer (string-ref path i)) 0) #f)
             (else (loop (+ i 1))))))
       (let ((n (string-length path)))
         (let seg-loop ((i 0))
           (if (>= i n)
               #t
               (let ((slash
                      (let find-slash ((j i))
                        (cond
                          ((>= j n) j)
                          ((or (char=? (string-ref path j) #\/)
                               (char=? (string-ref path j) #\\)) j)
                          (else (find-slash (+ j 1)))))))
                 (let ((seg (substring path i slash)))
                   (if (string=? seg "..")
                       #f
                       (seg-loop (+ slash 1))))))))))

;; -----------------------------------------------------------------------
;; Fixnum-safe Schrage Park-Miller PRNG (period 2^31 - 2, max interim < 2^31)
;; -----------------------------------------------------------------------
(define *pm-m* 2147483647)
(define *pm-a* 48271)
(define *pm-q* 44488)
(define *pm-r* 3399)

(define (rng-next31! rng)
  (let* ((x (vector-ref rng 0))
         (hi (quotient x *pm-q*))
         (lo (remainder x *pm-q*))
         (test (- (* *pm-a* lo) (* *pm-r* hi)))
         (next (if (> test 0) test (+ test *pm-m*))))
    (vector-set! rng 0 next)
    next))

(define (make-rng seed)
  (let* ((s (modulo (abs seed) (- *pm-m* 1)))
         (init (if (= s 0) 1 s))
         (rng (vector init)))
    (rng-next31! rng)
    (rng-next31! rng)
    (rng-next31! rng)
    rng))

(define (rng-randint! rng lo hi)
  (let ((span (+ (- hi lo) 1)))
    (+ lo (modulo (rng-next31! rng) span))))

(define (rng-prob? rng num den)
  (< (modulo (rng-next31! rng) den) num))

(define (rng-choice! rng items)
  (let* ((len (length items))
         (idx (modulo (rng-next31! rng) len)))
    (list-ref items idx)))

;; -----------------------------------------------------------------------
;; Formatting helpers
;; -----------------------------------------------------------------------
(define (pad3 n)
  (let ((s (number->string n)))
    (cond
      ((< n 10) (string-append "00" s))
      ((< n 100) (string-append "0" s))
      (else s))))

(define (join-strings sep xs)
  (if (null? xs)
      ""
      (let loop ((cur (cdr xs)) (acc (list (car xs))))
        (if (null? cur)
            (apply string-append (reverse acc))
            (loop (cdr cur) (cons (car cur) (cons sep acc)))))))

(define (join-lines xs)
  (string-append (join-strings "\n" xs) "\n"))

;; -----------------------------------------------------------------------
;; C99 Program Generator
;; -----------------------------------------------------------------------
(define *c99-header*
  (string-append
   "#include <stdio.h>\n"
   "#include <stdint.h>\n\n"
   "static uint64_t mix64(uint64_t h, uint64_t v) {\n"
   "    h ^= v + 0x9e3779b97f4a7c15ULL + (h << 6) + (h >> 2);\n"
   "    return h;\n"
   "}\n"))

(define *expr-kinds*
  '("add" "sub" "mul" "xor" "and" "or" "shl" "shr" "div" "mod" "tern"))

(define (gen-expr rng var-names depth)
  (if (or (>= depth 3) (rng-prob? rng 35 100))
      (if (and (pair? var-names) (rng-prob? rng 70 100))
          (rng-choice! rng var-names)
          (string-append (number->string (rng-randint! rng 1 65535)) "U"))
      (let* ((kind (rng-choice! rng *expr-kinds*))
             (lhs (gen-expr rng var-names (+ depth 1)))
             (rhs (gen-expr rng var-names (+ depth 1))))
        (cond
          ((string=? kind "add")
           (string-append "((uint32_t)(" lhs ") + (uint32_t)(" rhs "))"))
          ((string=? kind "sub")
           (string-append "((uint32_t)(" lhs ") - (uint32_t)(" rhs "))"))
          ((string=? kind "mul")
           (string-append "((uint32_t)(" lhs ") * (uint32_t)(" rhs "))"))
          ((string=? kind "xor")
           (string-append "((uint32_t)(" lhs ") ^ (uint32_t)(" rhs "))"))
          ((string=? kind "and")
           (string-append "((uint32_t)(" lhs ") & (uint32_t)(" rhs "))"))
          ((string=? kind "or")
           (string-append "((uint32_t)(" lhs ") | (uint32_t)(" rhs "))"))
          ((string=? kind "shl")
           (string-append "((uint32_t)(" lhs ") << ((uint32_t)(" rhs ") & 15U))"))
          ((string=? kind "shr")
           (string-append "((uint32_t)(" lhs ") >> ((uint32_t)(" rhs ") & 15U))"))
          ((string=? kind "div")
           (string-append "((uint32_t)(" lhs ") / (((uint32_t)(" rhs ") & 0xFFU) + 1U))"))
          ((string=? kind "mod")
           (string-append "((uint32_t)(" lhs ") % (((uint32_t)(" rhs ") & 0xFFU) + 1U))"))
          (else
           (let ((cnd (gen-expr rng var-names (+ depth 1))))
             (string-append "((((uint32_t)(" cnd ") & 3U) != 0U) ? (uint32_t)(" lhs ") : (uint32_t)(" rhs "))")))))))

(define (generate-program seed index dead-emi-variant)
  (let* ((rng (make-rng (+ (* seed 1009) index)))
         (a0 (rng-randint! rng 100 99999))
         (b0 (rng-randint! rng 100 99999))
         (c0 (rng-randint! rng 100 99999))
         (d0 (rng-randint! rng 100 99999))
         (tls0 (rng-randint! rng 17 9999))
         (sw-count (+ 12 (modulo (rng-next31! rng) 5))) ;; 12..16 contiguous cases
         (arr-elems
          (let loop ((i 0) (acc '()))
            (if (>= i 8)
                (reverse acc)
                (loop (+ i 1)
                      (cons (string-append (number->string (rng-randint! rng 1 5000)) "U")
                            acc)))))
         (fam-elems
          (let loop ((i 0) (acc '()))
            (if (>= i 4)
                (reverse acc)
                (loop (+ i 1)
                      (cons (string-append (number->string (rng-randint! rng 10 9999)) "U")
                            acc)))))
         (arr-init (join-strings ", " arr-elems))
         (fam-init (join-strings ", " fam-elems))
         (vars-pool '("x" "y" "z" "w" "arr[idx & 7U]"))
         (idx-str (number->string index))
         (rev-lines
          (reverse
           (list
            *c99-header*
            (string-append "struct State_" idx-str " { uint32_t a; uint32_t b; uint64_t hash; };")
            (string-append "struct __attribute__((packed)) Pack12_" idx-str " { uint64_t hi; uint32_t lo; };")
            (string-append "struct Pair16_" idx-str " { uint64_t x; uint64_t y; };")
            (string-append "struct Big24_" idx-str " { uint64_t a; uint64_t b; uint64_t c; };")
            (string-append "struct Fam_" idx-str " { uint32_t len; uint32_t vals[]; };")
            (string-append "static struct Fam_" idx-str " g_fam_" idx-str " = { 4U, { " fam-init " } };")
            (string-append "static _Thread_local uint32_t g_tls_" idx-str " = " (number->string tls0) "U;")
            ""
            (string-append "static uint32_t leaf_a_" idx-str "(uint32_t p, uint32_t q) {")
            "    return (uint32_t)((p * 1103515245U) + (q ^ 0x5A5AU));"
            "}"
            (string-append "static uint32_t leaf_b_" idx-str "(uint32_t p, uint32_t q) {")
            "    return (uint32_t)((p ^ 0xA5A5U) + (q * 2654435761U));"
            "}"
            (string-append "static uint32_t tern_branch_" idx-str "(uint32_t c, uint32_t a, uint32_t b) {")
            (string-append "    uint32_t r1 = ((c & 1U) != 0U) ? leaf_a_" idx-str "(a, b) : leaf_b_" idx-str "(b, a);")
            (string-append "    uint32_t r2 = ((c & 2U) != 0U) ? (((c & 4U) != 0U) ? leaf_b_" idx-str "(r1, a) : leaf_a_" idx-str "(r1, b)) : leaf_a_" idx-str "(b, r1);")
            "#ifdef EMI_FAULT_INJECT_TERNARY"
            "    r1 ^= 0x1U;"
            "#endif"
            "    return (uint32_t)(r1 ^ r2);"
            "}"
            (string-append "static struct Pack12_" idx-str " make_pack12_" idx-str "(uint64_t h, uint32_t l) {")
            (string-append "    struct Pack12_" idx-str " p; p.hi = h; p.lo = l; return p;")
            "}"
            (string-append "static uint64_t fold_pack12_" idx-str "(struct Pack12_" idx-str " p) {")
            "    return p.hi ^ ((uint64_t)p.lo * 0x9e3779b1ULL);"
            "}"
            (string-append "static struct Pair16_" idx-str " make_pair16_" idx-str "(uint64_t x, uint64_t y) {")
            (string-append "    struct Pair16_" idx-str " p; p.x = x; p.y = y; return p;")
            "}"
            (string-append "static uint64_t fold_pair16_" idx-str "(struct Pair16_" idx-str " p) {")
            "    return (p.x + 0x517cc1b727220a95ULL) ^ (p.y >> 3);"
            "}"
            (string-append "static struct Big24_" idx-str " make_big24_" idx-str "(uint64_t a, uint64_t b, uint64_t c) {")
            (string-append "    struct Big24_" idx-str " r; r.a = a; r.b = b; r.c = c; return r;")
            "}"
            (string-append "static uint64_t fold_big24_" idx-str "(struct Big24_" idx-str " r) {")
            "    return r.a ^ (r.b << 1) ^ (r.c + 131ULL);"
            "}"
            (string-append "static uint32_t switch_dispatch_" idx-str
                           "(uint32_t sel, uint32_t a0, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4, uint32_t a5, uint32_t a6) {")
            "    uint32_t acc = (uint32_t)(a0 ^ a6);"
            (string-append "    switch (sel % " (number->string sw-count) "U) {")
            (let jloop ((k 0) (jacc '()))
              (if (>= k sw-count)
                  (string-append
                   (join-strings
                    "\n"
                    (reverse
                     (cons "        default: acc ^= (uint32_t)(a0 + a6); break;" jacc)))
                   "\n    }")
                  (let* ((ks (number->string k))
                         (cs (number->string (+ (* (+ k 1) 17) 3)))
                         (aidx (number->string (modulo k 7)))
                         (bidx (number->string (modulo (+ k 4) 7)))
                         (cline
                          (string-append "        case " ks "U: acc = (uint32_t)(acc + leaf_a_" idx-str
                                         "(a" aidx ", a" bidx ") + " cs "U); break;")))
                    (jloop (+ k 1) (cons cline jacc)))))
            "#ifdef EMI_FAULT_INJECT_SWITCH"
            "    acc ^= 0x2U;"
            "#endif"
            "    return (uint32_t)(acc ^ a4 ^ a5 ^ a6);"
            "}"
            ""
            (string-append "static uint32_t helper_" idx-str "(uint32_t x, uint32_t y) {")
            (string-append "    uint32_t arr[8] = { " arr-init " };")
            "    uint32_t z = x ^ (y + 13U);"
            "    uint32_t w = (x * 3U) + 7U;"
            "    uint32_t idx = (x ^ y) & 7U;"))))
    (let ((steps (rng-randint! rng 4 7)))
      (let step-loop ((s 0) (acc rev-lines))
        (if (< s steps)
            (let* ((target (rng-choice! rng '("x" "y" "z" "w")))
                   (expr (gen-expr rng vars-pool 0))
                   (acc1 (cons (string-append "    " target " = " expr ";") acc)))
              (if (= (modulo s 2) 1)
                  (let* ((e1 (gen-expr rng '("x" "y" "z") 0))
                         (e2 (gen-expr rng '("x" "y" "w") 0))
                         (acc2 (cons (string-append "    if ((" target " & 1U) == 0U) {") acc1))
                         (acc3 (cons (string-append "        arr[(" target " >> 1) & 7U] ^= " e1 ";") acc2))
                         (acc4 (cons "    } else {" acc3))
                         (acc5 (cons (string-append "        arr[(" target " >> 2) & 7U] += " e2 ";") acc4))
                         (acc6 (cons "    }" acc5)))
                    (step-loop (+ s 1) acc6))
                  (step-loop (+ s 1) acc1)))
            (let* ((acc-d0 (cons "    if ((x & 0U) != 0U) {" acc))
                   (acc-d1
                    (cond
                      ((= dead-emi-variant 0)
                       (cons "        w += arr[0] * 3U;"
                             (cons "        z ^= 0x12345678U;" acc-d0)))
                      ((= dead-emi-variant 1)
                       (cons "        (void)z;" acc-d0))
                      (else
                       (let* ((dead-rng (make-rng (+ (* seed 997) index)))
                              (dead-expr (gen-expr dead-rng '("x" "y" "z" "w") 0)))
                         (cons (string-append "        arr[1] = " dead-expr ";")
                               (cons (string-append "        w = " dead-expr " ^ 0xdeadbeefU;")
                                     acc-d0))))))
                   (acc-d2 (cons "    }" acc-d1))
                   (sw (rng-randint! rng 0 3))
                   (acc-sw0 (cons "    switch ((x ^ y) & 3U) {" acc-d2))
                   (acc-sw1
                    (let sw-loop ((k 0) (sw-acc acc-sw0))
                      (if (>= k 4)
                          sw-acc
                          (let ((op (if (= (modulo k 2) 0) "+" "^"))
                                (k-str (number->string k))
                                (c-str (number->string (* (+ k 1) 31))))
                            (sw-loop (+ k 1)
                                     (cons (string-append "        case " k-str "U: z " op "= (uint32_t)(" c-str "U + (y & 63U)); break;")
                                           sw-acc))))))
                   (acc-sw2 (cons (string-append "        default: z += " (number->string (+ sw 1)) "U; break;") acc-sw1))
                   (acc-sw3 (cons "    }" acc-sw2))
                   (acc-ext
                    (append
                     (reverse
                      (list
                       (string-append "    z ^= switch_dispatch_" idx-str "(x ^ y, x, y, z, w, arr[0], arr[1], arr[2]);")
                       (string-append "    w ^= tern_branch_" idx-str "(z, x, y);")
                       (string-append "    g_tls_" idx-str " = (uint32_t)(g_tls_" idx-str " + (z & 0xFFFFU));")
                       (string-append "    w ^= g_fam_" idx-str ".vals[idx & 3U] ^ g_tls_" idx-str ";")
                       "    return z ^ w ^ arr[idx & 7U];"
                       "}"))
                     acc-sw3))
                   (loop-n (rng-randint! rng 5 10))
                   (acc-main
                    (append
                     (reverse
                      (list
                       ""
                       "int main(void) {"
                       (string-append "    struct State_" idx-str " st = { "
                                      (number->string a0) "U, "
                                      (number->string b0) "U, "
                                      (number->string c0) "ULL };")
                       (string-append "    uint32_t acc = " (number->string d0) "U;")
                       (string-append "    for (int i = 0; i < " (number->string loop-n) "; i++) {")
                       (string-append "        uint32_t r = helper_" idx-str "(st.a + (uint32_t)i, st.b ^ acc);")
                       (string-append "        struct Pack12_" idx-str " p12 = make_pack12_" idx-str "(st.hash ^ (uint64_t)r, r ^ acc);")
                       (string-append "        struct Pair16_" idx-str " p16 = make_pair16_" idx-str "(st.hash, (uint64_t)st.a + (uint64_t)r);")
                       (string-append "        struct Big24_" idx-str " b24 = make_big24_" idx-str "(st.hash, (uint64_t)r, (uint64_t)g_fam_" idx-str ".len + (uint64_t)acc);")
                       "        st.a = (st.a * 1664525U) + 1013904223U + r;"
                       "        st.b = (st.b ^ r) + (uint32_t)i;"
                       (string-append "        st.hash = mix64(st.hash, fold_pack12_" idx-str "(p12) ^ fold_pair16_" idx-str "(p16) ^ fold_big24_" idx-str "(b24));")
                       "        acc ^= r + (uint32_t)(st.hash & 0xFFFFU);"
                       "    }"
                       "    printf(\"checksum=%llu\\n\", (unsigned long long)st.hash);"
                       "    return (int)(st.hash & 127ULL);"
                       "}"))
                     acc-ext)))
              (join-lines (reverse acc-main))))))))

(define (write-text-file path content)
  (if (file-exists? path)
      (delete-file path))
  (let ((out (open-output-file path)))
    (display content out)
    (close-output-port out)))

(define (parse-exact-int s flag-name)
  (let ((n (string->number s)))
    (if (and n (integer? n) (exact? n))
        n
        (fail-exit (string-append "Invalid integer for " flag-name ": " s)))))

(define (parse-args raw-args)
  (let ((args (if (and (pair? raw-args) (string=? (car raw-args) "--"))
                  (cdr raw-args)
                  raw-args)))
    (let loop ((xs args) (seed 1051) (count 32) (out-dir #f))
      (if (null? xs)
          (begin
            (if (not out-dir)
                (fail-exit "--out-dir is required"))
            (if (or (< count 1) (> count *max-count*))
                (fail-exit (string-append "--count must be between 1 and " (number->string *max-count*))))
            (list seed count out-dir))
          (let ((a (car xs)))
            (cond
              ((or (string=? a "-h") (string=? a "--help"))
               (display "Usage: gen_ubfree_c99.scm [--seed N] [--count N] --out-dir DIR\n")
               (exit 0))
              ((string=? a "--seed")
               (if (null? (cdr xs))
                   (fail-exit "--seed requires a value")
                   (loop (cddr xs) (parse-exact-int (cadr xs) "--seed") count out-dir)))
              ((string=? a "--count")
               (if (null? (cdr xs))
                   (fail-exit "--count requires a value")
                   (loop (cddr xs) seed (parse-exact-int (cadr xs) "--count") out-dir)))
              ((string=? a "--out-dir")
               (if (null? (cdr xs))
                   (fail-exit "--out-dir requires a value")
                   (loop (cddr xs) seed count (cadr xs))))
              (else
               (fail-exit (string-append "Unknown argument: " a)))))))))

(define (main)
  (let* ((parsed (parse-args (cdr (command-line))))
         (seed (car parsed))
         (count (cadr parsed))
         (out-dir (caddr parsed)))
    (if (not (safe-path? out-dir))
        (fail-exit (string-append "Unsafe output directory path (CWE-22): " out-dir)))
    (let loop ((i 0))
      (if (>= i count)
          (exit 0)
          (let* ((tag (pad3 i))
                 (src (generate-program seed i 0))
                 (base-path (string-append out-dir "/fuzz_" tag ".c")))
            (write-text-file base-path src)
            (if (< i 8)
                (let* ((variant (+ (modulo i 2) 1))
                       (twin (generate-program seed i variant))
                       (emi-path (string-append out-dir "/fuzz_" tag "_emi.c")))
                  (write-text-file emi-path twin)))
            (loop (+ i 1)))))))

(main)
