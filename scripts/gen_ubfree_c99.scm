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
         (arr-elems
          (let loop ((i 0) (acc '()))
            (if (>= i 8)
                (reverse acc)
                (loop (+ i 1)
                      (cons (string-append (number->string (rng-randint! rng 1 5000)) "U")
                            acc)))))
         (arr-init (join-strings ", " arr-elems))
         (vars-pool '("x" "y" "z" "w" "arr[idx & 7U]"))
         (idx-str (number->string index))
         (rev-lines
          (reverse
           (list
            *c99-header*
            (string-append "struct State_" idx-str " { uint32_t a; uint32_t b; uint64_t hash; };")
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
                   (acc-fn-end (cons "}" (cons "    return z ^ w ^ arr[idx & 7U];" acc-sw3)))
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
                       "        st.a = (st.a * 1664525U) + 1013904223U + r;"
                       "        st.b = (st.b ^ r) + (uint32_t)i;"
                       "        st.hash = mix64(st.hash, ((uint64_t)r << 32) | st.a);"
                       "        acc ^= r + (uint32_t)(st.hash & 0xFFFFU);"
                       "    }"
                       "    printf(\"checksum=%llu\\n\", (unsigned long long)st.hash);"
                       "    return (int)(st.hash & 127ULL);"
                       "}"))
                     acc-fn-end)))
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
