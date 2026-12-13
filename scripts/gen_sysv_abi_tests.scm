;;; =======================================================================
;;; Deterministic SysV AMD64 ABI random layout & bidirectional cross-link
;;; test generator.
;;; Migrated from scripts/gen_sysv_abi_tests.py (Issue #1106 / #1050)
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

(define (rng-shuffle! rng items)
  (let* ((v (list->vector items))
         (n (vector-length v)))
    (let loop ((i (- n 1)))
      (if (<= i 0)
          (vector->list v)
          (let* ((j (rng-randint! rng 0 i))
                 (tmp (vector-ref v i)))
            (vector-set! v i (vector-ref v j))
            (vector-set! v j tmp)
            (loop (- i 1)))))))

;; -----------------------------------------------------------------------
;; String & Formatting Helpers
;; -----------------------------------------------------------------------
(define (join-strings sep xs)
  (if (null? xs)
      ""
      (let loop ((cur (cdr xs)) (acc (list (car xs))))
        (if (null? cur)
            (apply string-append (reverse acc))
            (loop (cdr cur) (cons (car cur) (cons sep acc)))))))

(define (join-lines xs)
  (string-append (join-strings "\n" xs) "\n"))

(define (pad3-dec n)
  (let ((s (number->string n)))
    (cond
      ((< n 10) (string-append "00" s))
      ((< n 100) (string-append "0" s))
      (else s))))

(define (hex4 n)
  (let ((digits "0123456789abcdef"))
    (let loop ((k 3) (v n) (acc '()))
      (if (< k 0)
          (list->string acc)
          (loop (- k 1)
                (quotient v 16)
                (cons (string-ref digits (remainder v 16)) acc))))))

(define (string-prefix? prefix s)
  (let ((plen (string-length prefix))
        (slen (string-length s)))
    (and (>= slen plen)
         (string=? (substring s 0 plen) prefix))))

(define (strip-var-prefix prefix)
  (let ((n (string-length prefix)))
    (let loop ((i 0))
      (cond
        ((>= i n) prefix)
        ((char=? (string-ref prefix i) #\.) (substring prefix (+ i 1) n))
        (else (loop (+ i 1)))))))

(define (split-space-second s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i n) s)
        ((char=? (string-ref s i) #\space) (substring s (+ i 1) n))
        (else (loop (+ i 1)))))))

(define (pow2-minus1-capped bits cap)
  (let loop ((i 0) (v 1))
    (cond
      ((>= i bits) (min (- v 1) cap))
      ((> v cap) cap)
      (else (loop (+ i 1) (* v 2))))))

;; -----------------------------------------------------------------------
;; Data Structures: FieldSpec & StructSpec
;; -----------------------------------------------------------------------
;; FieldSpec vector: #(name ctype kind bits arr-len elem-ctype elem-kind sub-fields active-union-idx check-offset)
(define (make-field-spec name ctype kind bits arr-len elem-ctype elem-kind sub-fields active-union-idx check-offset)
  (vector name ctype kind bits arr-len elem-ctype elem-kind sub-fields active-union-idx check-offset))

(define (fspec name ctype kind)
  (make-field-spec name ctype kind 0 0 "" "" '() 0 #t))

(define (fspec-name f) (vector-ref f 0))
(define (fspec-ctype f) (vector-ref f 1))
(define (fspec-kind f) (vector-ref f 2))
(define (fspec-bits f) (vector-ref f 3))
(define (fspec-arr-len f) (vector-ref f 4))
(define (fspec-elem-ctype f) (vector-ref f 5))
(define (fspec-elem-kind f) (vector-ref f 6))
(define (fspec-sub-fields f) (vector-ref f 7))
(define (fspec-active-union-idx f) (vector-ref f 8))
(define (fspec-check-offset? f) (vector-ref f 9))

;; StructSpec vector: #(tag is-union category fields helpers)
(define (make-struct-spec tag is-union category fields helpers)
  (vector tag is-union category fields helpers))

(define (sspec-tag s) (vector-ref s 0))
(define (sspec-is-union? s) (vector-ref s 1))
(define (sspec-category s) (vector-ref s 2))
(define (sspec-fields s) (vector-ref s 3))
(define (sspec-helpers s) (vector-ref s 4))

;; -----------------------------------------------------------------------
;; C99 Constants & Random Literal Generators
;; -----------------------------------------------------------------------
(define *shared-preamble*
  (string-append
   "#ifndef ABI_SHARED_H\n"
   "#define ABI_SHARED_H\n\n"
   "#include <stdint.h>\n"
   "#include <stddef.h>\n"
   "#include <stdarg.h>\n\n"
   "static uint64_t abi_mix64(uint64_t h, uint64_t v) {\n"
   "    h ^= v + 0x9e3779b97f4a7c15ULL + (h << 6) + (h >> 2);\n"
   "    return h;\n"
   "}\n\n"
   "static uint64_t abi_dval(double d) {\n"
   "    return (uint64_t)((int64_t)(d * 8.0));\n"
   "}\n\n"
   "static uint64_t abi_fval(float f) {\n"
   "    return (uint64_t)((int64_t)(f * 8.0));\n"
   "}\n"))

(define *helper-structs*
  (string-append
   "struct AbiHelpII { long a; long b; };\n"
   "struct AbiHelpFF { double x; double y; };\n"
   "struct AbiHelpIF { long i; double d; };\n"
   "struct AbiHelpFI { double d; long i; };\n"
   "struct AbiHelpMem { long a; long b; double c; long d; };\n"))

(define (rand-dyadic rng is-float?)
  (let* ((n0 (rng-randint! rng -200 200))
         (n (if (= n0 0) 3 n0))
         (abs-m (* (abs n) 125))
         (whole (quotient abs-m 1000))
         (frac (remainder abs-m 1000))
         (sign (if (< n 0) "-" ""))
         (suffix (if is-float? "f" "")))
    (string-append "(" sign (number->string whole) "." (pad3-dec frac) suffix ")")))

(define (rand-int-lit rng ctype bits)
  (cond
    ((> bits 0)
     (if (or (string-prefix? "unsigned" ctype) (string=? ctype "uint64_t"))
         (let ((cap (max 1 (pow2-minus1-capped bits 1048575))))
           (string-append (number->string (rng-randint! rng 1 cap)) "U"))
         (let* ((cap (pow2-minus1-capped (max (- bits 1) 1) 4095))
                (v (rng-randint! rng (- cap) cap)))
           (string-append "(" (number->string v) ")"))))
    ((or (string=? ctype "char") (string=? ctype "signed char"))
     (string-append "(" (number->string (rng-randint! rng -100 100)) ")"))
    ((or (string=? ctype "unsigned char") (string=? ctype "uint8_t"))
     (string-append (number->string (rng-randint! rng 1 250)) "U"))
    ((string=? ctype "short")
     (string-append "(" (number->string (rng-randint! rng -10000 10000)) ")"))
    ((or (string=? ctype "unsigned short") (string=? ctype "uint16_t"))
     (string-append (number->string (rng-randint! rng 1 60000)) "U"))
    ((or (string=? ctype "int") (string=? ctype "int32_t"))
     (string-append "(" (number->string (rng-randint! rng -1000000 1000000)) ")"))
    ((or (string=? ctype "unsigned int") (string=? ctype "unsigned") (string=? ctype "uint32_t"))
     (string-append (number->string (rng-randint! rng 1 2000000000)) "U"))
    ((string=? ctype "float")
     (rand-dyadic rng #t))
    ((string=? ctype "double")
     (rand-dyadic rng #f))
    ((or (string=? ctype "unsigned long") (string=? ctype "uint64_t"))
     (let ((hi (rng-randint! rng 1 65535))
           (lo (rng-randint! rng 0 65535)))
       (string-append "0x" (hex4 hi) (hex4 lo) "ULL")))
    (else
     (string-append "(" (number->string (rng-randint! rng -1000000000 1000000000)) "LL)"))))

;; -----------------------------------------------------------------------
;; Struct / Field Emission
;; -----------------------------------------------------------------------
(define (emit-struct-def spec)
  (let* ((kw (if (sspec-is-union? spec) "union" "struct"))
         (name (split-space-second (sspec-tag spec)))
         (field-lines
          (map (lambda (f)
                 (let ((kd (fspec-kind f)))
                   (cond
                     ((string=? kd "array")
                      (string-append "    " (fspec-elem-ctype f) " " (fspec-name f)
                                     "[" (number->string (fspec-arr-len f)) "];"))
                     ((or (string=? kd "bf_u") (string=? kd "bf_s"))
                      (string-append "    " (fspec-ctype f) " " (fspec-name f)
                                     " : " (number->string (fspec-bits f)) ";"))
                     ((string=? kd "pad_bf")
                      (string-append "    " (fspec-ctype f) " : "
                                     (number->string (fspec-bits f)) ";"))
                     (else
                      (string-append "    " (fspec-ctype f) " " (fspec-name f) ";")))))
               (sspec-fields spec)))
         (lines (append (sspec-helpers spec)
                        (list (string-append kw " " name " {"))
                        field-lines
                        (list "};"))))
    (join-strings "\n" lines)))

;; State box passed around field traversal: #(rev-inits rev-hashes rev-offsets)
(define (emit-init-and-hash-for-field! rng var f state parent-type prefix)
  (let* ((acc (if (string=? prefix "")
                  (string-append var "." (fspec-name f))
                  (string-append prefix "." (fspec-name f))))
         (kd (fspec-kind f))
         (add-init! (lambda (s) (vector-set! state 0 (cons s (vector-ref state 0)))))
         (add-hash! (lambda (s) (vector-set! state 1 (cons s (vector-ref state 1)))))
         (add-off! (lambda ()
                     (let ((path (if (string=? prefix "")
                                     (fspec-name f)
                                     (string-append (strip-var-prefix prefix) "." (fspec-name f)))))
                       (vector-set! state 2 (cons (cons parent-type path) (vector-ref state 2)))))))
    (cond
      ((string=? kd "pad_bf") #f)
      ((or (string=? kd "int") (string=? kd "uint") (string=? kd "bf_u") (string=? kd "bf_s"))
       (let ((lit (rand-int-lit rng (fspec-ctype f) (fspec-bits f))))
         (add-init! (string-append "    " acc " = " lit ";"))
         (add-hash! (string-append "    h = abi_mix64(h, (uint64_t)(int64_t)" acc ");"))
         (if (and (fspec-check-offset? f) (or (string=? kd "int") (string=? kd "uint")))
             (add-off!))))
      ((string=? kd "float")
       (let ((lit (rand-dyadic rng #t)))
         (add-init! (string-append "    " acc " = " lit ";"))
         (add-hash! (string-append "    h = abi_mix64(h, abi_fval(" acc "));"))
         (if (fspec-check-offset? f)
             (add-off!))))
      ((string=? kd "double")
       (let ((lit (rand-dyadic rng #f)))
         (add-init! (string-append "    " acc " = " lit ";"))
         (add-hash! (string-append "    h = abi_mix64(h, abi_dval(" acc "));"))
         (if (fspec-check-offset? f)
             (add-off!))))
      ((string=? kd "array")
       (let ((arr-len (fspec-arr-len f))
             (ect (fspec-elem-ctype f))
             (ekd (fspec-elem-kind f)))
         (let loop ((idx 0))
           (if (< idx arr-len)
               (let ((lit (rand-int-lit rng ect 0))
                     (idx-s (number->string idx)))
                 (add-init! (string-append "    " acc "[" idx-s "] = " lit ";"))
                 (cond
                   ((string=? ekd "float")
                    (add-hash! (string-append "    h = abi_mix64(h, abi_fval(" acc "[" idx-s "]));")))
                   ((string=? ekd "double")
                    (add-hash! (string-append "    h = abi_mix64(h, abi_dval(" acc "[" idx-s "]));")))
                   (else
                    (add-hash! (string-append "    h = abi_mix64(h, (uint64_t)(int64_t)" acc "[" idx-s "]);"))))
                 (loop (+ idx 1)))))
         (if (fspec-check-offset? f)
             (add-off!))))
      ((string=? kd "struct")
       (if (fspec-check-offset? f)
           (add-off!))
       (for-each (lambda (sf)
                   (emit-init-and-hash-for-field! rng var sf state parent-type acc))
                 (fspec-sub-fields f)))
      ((string=? kd "union")
       (if (fspec-check-offset? f)
           (add-off!))
       (let ((active-f (list-ref (fspec-sub-fields f) (fspec-active-union-idx f))))
         (emit-init-and-hash-for-field! rng var active-f state parent-type acc))))))

;; -----------------------------------------------------------------------
;; Random Struct Builder (9 SysV Categories)
;; -----------------------------------------------------------------------
(define (build-random-struct rng idx category)
  (let ((tag (string-append "struct S_" (number->string idx))))
    (cond
      ((string=? category "int_le8")
       (let* ((choices
               (list
                (list (fspec "a" "char" "int") (fspec "b" "short" "int") (fspec "c" "int" "int"))
                (list (fspec "a" "unsigned char" "uint") (fspec "b" "uint8_t" "uint") (fspec "c" "uint16_t" "uint"))
                (list (fspec "k" "unsigned int" "uint")
                      (make-field-spec "arr" "" "array" 0 3 "uint8_t" "uint" '() 0 #t))))
              (fields (rng-shuffle! rng (rng-choice! rng choices))))
         (make-struct-spec tag #f category fields '())))

      ((string=? category "sse_le8")
       (let ((variants
              (list
               (list (fspec "f0" "float" "float"))
               (list (fspec "f0" "float" "float") (fspec "f1" "float" "float"))
               (list (fspec "d0" "double" "double")))))
         (make-struct-spec tag #f category
                           (list-ref variants (modulo idx (length variants))) '())))

      ((string=? category "int_int_16")
       (let ((choices
              (list
               (list (fspec "x" "long" "int") (fspec "y" "int" "int") (fspec "z" "char" "int"))
               (list (fspec "lo" "uint64_t" "uint") (fspec "hi" "uint64_t" "uint"))
               (list (fspec "tag" "int" "int")
                     (make-field-spec "arr" "" "array" 0 3 "int" "int" '() 0 #t)))))
         (make-struct-spec tag #f category
                           (list-ref choices (modulo idx (length choices))) '())))

      ((string=? category "sse_sse_16")
       (let ((choices
              (list
               (list (fspec "a" "double" "double") (fspec "b" "double" "double"))
               (list (make-field-spec "fv" "" "array" 0 3 "float" "float" '() 0 #t))
               (list (fspec "x" "float" "float") (fspec "y" "float" "float") (fspec "z" "double" "double")))))
         (make-struct-spec tag #f category
                           (list-ref choices (modulo idx (length choices))) '())))

      ((string=? category "int_sse_16")
       (let ((choices
              (list
               (list (fspec "i0" "long" "int") (fspec "d0" "double" "double"))
               (list (fspec "c0" "char" "int") (fspec "i1" "int" "int") (fspec "d0" "double" "double"))
               (list (fspec "u0" "uint32_t" "uint") (fspec "u1" "uint16_t" "uint")
                     (fspec "f0" "float" "float") (fspec "f1" "float" "float")))))
         (make-struct-spec tag #f category
                           (list-ref choices (modulo idx (length choices))) '())))

      ((string=? category "sse_int_16")
       (let ((choices
              (list
               (list (fspec "d0" "double" "double") (fspec "i0" "long" "int"))
               (list (fspec "f0" "float" "float") (fspec "f1" "float" "float")
                     (fspec "c0" "char" "int") (fspec "s0" "short" "int"))
               (list (fspec "d0" "double" "double")
                     (make-field-spec "arr" "" "array" 0 3 "uint16_t" "uint" '() 0 #t)))))
         (make-struct-spec tag #f category
                           (list-ref choices (modulo idx (length choices))) '())))

      ((string=? category "bitfield")
       (let ((variants
              (list
               (list (make-field-spec "a" "unsigned int" "bf_u" (rng-randint! rng 3 7) 0 "" "" '() 0 #t)
                     (make-field-spec "" "int" "pad_bf" 0 0 "" "" '() 0 #f)
                     (make-field-spec "b" "int" "bf_s" (rng-randint! rng 4 9) 0 "" "" '() 0 #t)
                     (make-field-spec "c" "unsigned int" "bf_u" 11 0 "" "" '() 0 #t)
                     (fspec "tail" "short" "int"))
               (list (make-field-spec "x" "unsigned long" "bf_u" 35 0 "" "" '() 0 #t)
                     (make-field-spec "y" "unsigned long" "bf_u" 29 0 "" "" '() 0 #t)
                     (make-field-spec "z" "long" "bf_s" 19 0 "" "" '() 0 #t)
                     (fspec "chk" "int" "int"))
               (list (make-field-spec "b0" "unsigned char" "bf_u" 3 0 "" "" '() 0 #t)
                     (make-field-spec "" "unsigned int" "pad_bf" 4 0 "" "" '() 0 #f)
                     (make-field-spec "b1" "int" "bf_s" 6 0 "" "" '() 0 #t)
                     (make-field-spec "b2" "unsigned short" "bf_u" 9 0 "" "" '() 0 #t)
                     (fspec "f" "double" "double")))))
         (make-struct-spec tag #f category
                           (list-ref variants (modulo idx (length variants))) '())))

      ((string=? category "nested_union")
       (let* ((idx-s (number->string idx))
              (sub-name (string-append "Sub_" idx-s))
              (uni-name (string-append "Uni_" idx-s))
              (sa-ct (rng-choice! rng '("int" "short" "char")))
              (sb-ct (rng-choice! rng '("float" "double")))
              (sub-fields (list (fspec "sa" sa-ct "int")
                                (fspec "sb" sb-ct sb-ct)))
              (sub-def (string-append
                        "struct " sub-name " {\n"
                        (join-strings "\n"
                                      (map (lambda (sf)
                                             (string-append "    " (fspec-ctype sf) " " (fspec-name sf) ";"))
                                           sub-fields))
                        "\n};"))
              (u-fields (list (make-field-spec "as_i" "long" "int" 0 0 "" "" '() 0 #f)
                              (make-field-spec "as_d" "double" "double" 0 0 "" "" '() 0 #f)
                              (make-field-spec "as_sub" (string-append "struct " sub-name) "struct"
                                               0 0 "" "" sub-fields 0 #f)))
              (uni-def (string-append
                        "union " uni-name " {\n"
                        (join-strings "\n"
                                      (map (lambda (uf)
                                             (string-append "    " (fspec-ctype uf) " " (fspec-name uf) ";"))
                                           u-fields))
                        "\n};"))
              (active (rng-randint! rng 0 (- (length u-fields) 1)))
              (fields (list (fspec "hdr" "int" "int")
                            (make-field-spec "in" (string-append "struct " sub-name) "struct"
                                             0 0 "" "" sub-fields 0 #t)
                            (make-field-spec "uni" (string-append "union " uni-name) "union"
                                             0 0 "" "" u-fields active #t)
                            (fspec "end" "uint64_t" "uint"))))
         (make-struct-spec tag #f category fields (list sub-def uni-def))))

      (else ; "memory_gt16"
       (let* ((extra-cnt (rng-randint! rng 3 6))
              (scalar-pool '(("char" . "int")
                             ("short" . "int")
                             ("int" . "int")
                             ("long" . "int")
                             ("uint64_t" . "uint")
                             ("float" . "float")
                             ("double" . "double")))
              (extra-fields
               (let loop ((j 0) (acc '()))
                 (if (>= j extra-cnt)
                     (reverse acc)
                     (let ((pair-item (rng-choice! rng scalar-pool)))
                       (loop (+ j 1)
                             (cons (fspec (string-append "m" (number->string j))
                                          (car pair-item)
                                          (cdr pair-item))
                                   acc))))))
              (fields (append extra-fields
                              (list (fspec "pad_l0" "long" "int")
                                    (fspec "pad_d0" "double" "double")
                                    (fspec "pad_l1" "uint64_t" "uint")))))
         (make-struct-spec tag #f category fields '()))))))

;; -----------------------------------------------------------------------
;; Suite Generator
;; -----------------------------------------------------------------------
(define *categories*
  '("int_le8" "sse_le8" "int_int_16" "sse_sse_16" "int_sse_16"
    "sse_int_16" "bitfield" "nested_union" "memory_gt16"))

(define *call-modes*
  '("ret_hash_byval" "ret_struct_byval" "spill_gpr" "spill_sse"
    "all_or_nothing_gpr" "all_or_nothing_sse" "varargs_mix"))

(define (make-mutate-line spec var-name)
  (let loop ((fs (sspec-fields spec)))
    (if (null? fs)
        #f
        (let* ((f (car fs))
               (kd (fspec-kind f))
               (nm (fspec-name f))
               (ct (fspec-ctype f)))
          (cond
            ((or (string=? kd "int") (string=? kd "uint"))
             (string-append "    " var-name "." nm " = (" ct ")(" var-name "." nm " + 3);"))
            ((string=? kd "double")
             (string-append "    " var-name "." nm " = " var-name "." nm " + 0.5;"))
            ((string=? kd "float")
             (string-append "    " var-name "." nm " = " var-name "." nm " + 0.5f;"))
            (else (loop (cdr fs))))))))

(define (generate-suite seed count)
  (let* ((rng (make-rng seed))
         (rev-specs '())
         (rev-all-offsets '())
         (rev-header (list *helper-structs* *shared-preamble*))
         (rev-decls '())
         (rev-proteus (list "" "#include \"abi_shared.h\""))
         (rev-host (list "" "#include <stdio.h>" "#include \"abi_shared.h\""))
         (rev-h2p-checks '())
         (rev-p2h-checks '())
         (push-hdr! (lambda (s) (set! rev-header (cons s rev-header))))
         (push-decl! (lambda (s) (set! rev-decls (cons s rev-decls))))
         (push-prot! (lambda (s) (set! rev-proteus (cons s rev-proteus))))
         (push-host! (lambda (s) (set! rev-host (cons s rev-host)))))

    (let case-loop ((i 0))
      (if (< i count)
          (let* ((i-str (number->string i))
                 (err-ret (number->string (+ 1000 i)))
                 (cat (list-ref *categories* (modulo i (length *categories*))))
                 (mode (list-ref *call-modes* (modulo i (length *call-modes*))))
                 (spec (build-random-struct rng i cat))
                 (tag (sspec-tag spec))
                 (hash-fn (string-append "abi_hash_S_" i-str))
                 (fstate (vector '() '() '())))
            (set! rev-specs (cons spec rev-specs))
            (push-hdr! (emit-struct-def spec))
            (push-hdr! "")
            (for-each (lambda (f)
                        (emit-init-and-hash-for-field! rng "s" f fstate tag ""))
                      (sspec-fields spec))
            (let* ((inits (reverse (vector-ref fstate 0)))
                   (hashes (reverse (vector-ref fstate 1)))
                   (local-offs (reverse (vector-ref fstate 2)))
                   (init-body (join-strings "\n" inits)))
              (set! rev-all-offsets (append (reverse local-offs) rev-all-offsets))
              (push-hdr! (string-append "static uint64_t " hash-fn "(" tag " s) {"))
              (push-hdr! "    uint64_t h = 0x123456789abcdef0ULL;")
              (for-each push-hdr! hashes)
              (push-hdr! "    return h;")
              (push-hdr! "}")
              (push-hdr! "")

              (let ((scalar-i (rng-randint! rng 10 999))
                    (scalar-d (rand-dyadic rng #f)))
                (cond
                  ((string=? mode "ret_struct_byval")
                   (let ((sig-u (string-append tag " proteus_fn_" i-str "(" tag " s, long delta, double ddelta)"))
                         (sig-h (string-append tag " host_fn_" i-str "(" tag " s, long delta, double ddelta)"))
                         (mut-s (make-mutate-line spec "s"))
                         (mut-exp (make-mutate-line spec "exp")))
                     (push-decl! (string-append sig-u ";"))
                     (push-decl! (string-append sig-h ";"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (target-is-prot? sig)
                        (let ((emit! (if target-is-prot? push-prot! push-host!)))
                          (emit! (string-append sig " {"))
                          (if mut-s (emit! mut-s))
                          (emit! "    (void)delta; (void)ddelta;")
                          (emit! "    return s;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list sig-u sig-h))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    " tag " exp = s;"))
                          (if mut-exp (emit! mut-exp))
                          (emit! (string-append "    " tag " got = " callee "(s, "
                                                (number->string scalar-i) "LL, " scalar-d ");"))
                          (emit! (string-append "    if (" hash-fn "(got) != " hash-fn "(exp)) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  ((string=? mode "spill_gpr")
                   (let* ((gvals (let lp ((k 0) (acc '()))
                                   (if (>= k 9) (reverse acc)
                                       (lp (+ k 1) (cons (rng-randint! rng -50000 50000) acc)))))
                          (sig-args (string-append
                                     "long g0, int g1, long g2, unsigned int g3, long g4, int g5, "
                                     tag " s, long g6, long g7, int g8"))
                          (gnames '("g0" "g1" "g2" "g3" "g4" "g5" "g6" "g7" "g8"))
                          (gtypes '("long" "int" "long" "unsigned int" "long" "int" "long" "long" "int"))
                          (gstrs (map number->string gvals))
                          (call-args (string-append
                                      (join-strings ", " (list (list-ref gstrs 0) (list-ref gstrs 1)
                                                               (list-ref gstrs 2) (list-ref gstrs 3)
                                                               (list-ref gstrs 4) (list-ref gstrs 5)))
                                      ", s, "
                                      (join-strings ", " (list (list-ref gstrs 6) (list-ref gstrs 7)
                                                               (list-ref gstrs 8))))))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! (string-append "    uint64_t h = " hash-fn "(s);"))
                          (for-each (lambda (gk)
                                      (emit! (string-append "    h = abi_mix64(h, (uint64_t)(int64_t)" gk ");")))
                                    gnames)
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    uint64_t exp = " hash-fn "(s);"))
                          (for-each (lambda (gv pty)
                                      (emit! (string-append "    exp = abi_mix64(exp, (uint64_t)(int64_t)(("
                                                            pty ")(" (number->string gv) ")));")))
                                    gvals gtypes)
                          (emit! (string-append "    uint64_t got = " callee "(" call-args ");"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  ((string=? mode "spill_sse")
                   (let* ((dvals (let lp ((k 0) (acc '()))
                                   (if (>= k 10) (reverse acc)
                                       (lp (+ k 1) (cons (rand-dyadic rng #f) acc)))))
                          (sig-args (string-append
                                     "double x0, float x1, double x2, double x3, float x4, double x5, "
                                     "double x6, float x7, " tag " s, double x8, float x9"))
                          (xspec '(("x0" . #f) ("x1" . #t) ("x2" . #f) ("x3" . #f) ("x4" . #t)
                                   ("x5" . #f) ("x6" . #f) ("x7" . #t) ("x8" . #f) ("x9" . #t)))
                          (call-list (string-append
                                      (list-ref dvals 0) ", (float)" (list-ref dvals 1) ", "
                                      (list-ref dvals 2) ", " (list-ref dvals 3) ", (float)" (list-ref dvals 4) ", "
                                      (list-ref dvals 5) ", " (list-ref dvals 6) ", (float)" (list-ref dvals 7) ", s, "
                                      (list-ref dvals 8) ", (float)" (list-ref dvals 9))))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! (string-append "    uint64_t h = " hash-fn "(s);"))
                          (for-each (lambda (xp)
                                      (let ((hf (if (cdr xp) "abi_fval" "abi_dval")))
                                        (emit! (string-append "    h = abi_mix64(h, " hf "(" (car xp) "));"))))
                                    xspec)
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    uint64_t exp = " hash-fn "(s);"))
                          (for-each (lambda (dv xp)
                                      (if (cdr xp)
                                          (emit! (string-append "    exp = abi_mix64(exp, abi_fval((float)" dv "));"))
                                          (emit! (string-append "    exp = abi_mix64(exp, abi_dval(" dv "));"))))
                                    dvals xspec)
                          (emit! (string-append "    uint64_t got = " callee "(" call-list ");"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  ((string=? mode "all_or_nothing_gpr")
                   (let* ((vals (let lp ((k 0) (acc '()))
                                  (if (>= k 8) (reverse acc)
                                      (lp (+ k 1) (cons (rng-randint! rng -10000 10000) acc)))))
                          (vstrs (map number->string vals))
                          (sig-args (string-append
                                     "long a, long b, long c, long d, long e, struct AbiHelpII p16, long tail_r9, "
                                     tag " s")))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! (string-append "    uint64_t h = " hash-fn "(s);"))
                          (for-each (lambda (nm)
                                      (emit! (string-append "    h = abi_mix64(h, (uint64_t)(int64_t)" nm ");")))
                                    '("a" "b" "c" "d" "e" "p16.a" "p16.b" "tail_r9"))
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    struct AbiHelpII p16 = { "
                                                (list-ref vstrs 5) "LL, " (list-ref vstrs 6) "LL };"))
                          (emit! (string-append "    uint64_t exp = " hash-fn "(s);"))
                          (for-each (lambda (vs)
                                      (emit! (string-append "    exp = abi_mix64(exp, (uint64_t)(int64_t)(" vs "LL));")))
                                    vstrs)
                          (emit! (string-append "    uint64_t got = " callee "("
                                                (list-ref vstrs 0) "LL, " (list-ref vstrs 1) "LL, "
                                                (list-ref vstrs 2) "LL, " (list-ref vstrs 3) "LL, "
                                                (list-ref vstrs 4) "LL, p16, " (list-ref vstrs 7) "LL, s);"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  ((string=? mode "all_or_nothing_sse")
                   (let* ((dv (let lp ((k 0) (acc '()))
                                (if (>= k 10) (reverse acc)
                                    (lp (+ k 1) (cons (rand-dyadic rng #f) acc)))))
                          (sig-args (string-append
                                     "double d0, double d1, double d2, double d3, double d4, double d5, double d6, "
                                     "struct AbiHelpFF p16, double tail_xmm7, " tag " s")))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! (string-append "    uint64_t h = " hash-fn "(s);"))
                          (for-each (lambda (nm)
                                      (emit! (string-append "    h = abi_mix64(h, abi_dval(" nm "));")))
                                    '("d0" "d1" "d2" "d3" "d4" "d5" "d6" "p16.x" "p16.y" "tail_xmm7"))
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    struct AbiHelpFF p16 = { "
                                                (list-ref dv 7) ", " (list-ref dv 8) " };"))
                          (emit! (string-append "    uint64_t exp = " hash-fn "(s);"))
                          (for-each (lambda (d)
                                      (emit! (string-append "    exp = abi_mix64(exp, abi_dval(" d "));")))
                                    dv)
                          (emit! (string-append "    uint64_t got = " callee "("
                                                (list-ref dv 0) ", " (list-ref dv 1) ", " (list-ref dv 2) ", "
                                                (list-ref dv 3) ", " (list-ref dv 4) ", " (list-ref dv 5) ", "
                                                (list-ref dv 6) ", p16, " (list-ref dv 9) ", s);"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  ((string=? mode "varargs_mix")
                   (let* ((va-k (number->string (rng-randint! rng 10 999)))
                          (va-d (rand-dyadic rng #f))
                          (va-l1 (number->string (rng-randint! rng -99999 99999)))
                          (va-l2 (number->string (rng-randint! rng -99999 99999)))
                          (sig-args (string-append "int tag, " tag " s, ...")))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! "    va_list ap;")
                          (emit! "    va_start(ap, s);")
                          (emit! "    int a0 = va_arg(ap, int);")
                          (emit! "    double a1 = va_arg(ap, double);")
                          (emit! "    struct AbiHelpII a2 = va_arg(ap, struct AbiHelpII);")
                          (emit! "    struct AbiHelpIF a3 = va_arg(ap, struct AbiHelpIF);")
                          (emit! "    struct AbiHelpMem a4 = va_arg(ap, struct AbiHelpMem);")
                          (emit! "    va_end(ap);")
                          (emit! (string-append "    uint64_t h = abi_mix64(" hash-fn "(s), (uint64_t)(int64_t)tag);"))
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a0);")
                          (emit! "    h = abi_mix64(h, abi_dval(a1));")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a2.a);")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a2.b);")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a3.i);")
                          (emit! "    h = abi_mix64(h, abi_dval(a3.d));")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a4.a);")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a4.b);")
                          (emit! "    h = abi_mix64(h, abi_dval(a4.c));")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)a4.d);")
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    struct AbiHelpII a2 = { " va-l1 "LL, " va-l2 "LL };"))
                          (emit! (string-append "    struct AbiHelpIF a3 = { " va-k "LL, " va-d " };"))
                          (emit! (string-append "    struct AbiHelpMem a4 = { " va-l2 "LL, " va-k "LL, " va-d ", " va-l1 "LL };"))
                          (emit! (string-append "    uint64_t exp = abi_mix64(" hash-fn "(s), (uint64_t)(int64_t)" i-str ");"))
                          (emit! (string-append "    exp = abi_mix64(exp, (uint64_t)(int64_t)" va-k ");"))
                          (emit! (string-append "    exp = abi_mix64(exp, abi_dval(" va-d "));"))
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a2.a);")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a2.b);")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a3.i);")
                          (emit! "    exp = abi_mix64(exp, abi_dval(a3.d));")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a4.a);")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a4.b);")
                          (emit! "    exp = abi_mix64(exp, abi_dval(a4.c));")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)a4.d);")
                          (emit! (string-append "    uint64_t got = " callee "(" i-str ", s, " va-k ", " va-d ", a2, a3, a4);"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str)))))

                  (else ; "ret_hash_byval"
                   (let* ((dval (rand-dyadic rng #f))
                          (fval (rand-dyadic rng #t))
                          (sig-args (string-append "int tag, " tag " s, struct AbiHelpFI fi, double dv, float fv")))
                     (push-decl! (string-append "uint64_t proteus_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "uint64_t host_fn_" i-str "(" sig-args ");"))
                     (push-decl! (string-append "int proteus_verify_host_" i-str "(void);"))
                     (for-each
                      (lambda (is-prot? fname)
                        (let ((emit! (if is-prot? push-prot! push-host!)))
                          (emit! (string-append "uint64_t " fname "(" sig-args ") {"))
                          (emit! (string-append "    uint64_t h = abi_mix64(" hash-fn "(s), (uint64_t)(int64_t)tag);"))
                          (emit! "    h = abi_mix64(h, abi_dval(fi.d));")
                          (emit! "    h = abi_mix64(h, (uint64_t)(int64_t)fi.i);")
                          (emit! "    h = abi_mix64(h, abi_dval(dv));")
                          (emit! "    h = abi_mix64(h, abi_fval(fv));")
                          (emit! "    return h;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "proteus_fn_" i-str) (string-append "host_fn_" i-str)))
                     (for-each
                      (lambda (in-host? vname callee)
                        (let ((emit! (if in-host? push-host! push-prot!)))
                          (emit! (string-append "int " vname "(void) {"))
                          (emit! (string-append "    " tag " s;"))
                          (emit! init-body)
                          (emit! (string-append "    struct AbiHelpFI fi = { " dval ", "
                                                (number->string scalar-i) "LL };"))
                          (emit! (string-append "    uint64_t exp = abi_mix64(" hash-fn "(s), (uint64_t)(int64_t)" i-str ");"))
                          (emit! "    exp = abi_mix64(exp, abi_dval(fi.d));")
                          (emit! "    exp = abi_mix64(exp, (uint64_t)(int64_t)fi.i);")
                          (emit! (string-append "    exp = abi_mix64(exp, abi_dval(" dval "));"))
                          (emit! (string-append "    exp = abi_mix64(exp, abi_fval(" fval "));"))
                          (emit! (string-append "    uint64_t got = " callee "(" i-str ", s, fi, " dval ", " fval ");"))
                          (emit! (string-append "    if (got != exp) return " err-ret ";"))
                          (emit! "    return 0;")
                          (emit! "}")
                          (emit! "")))
                      '(#t #f)
                      (list (string-append "host_verify_proteus_" i-str)
                            (string-append "proteus_verify_host_" i-str))
                      (list (string-append "proteus_fn_" i-str)
                            (string-append "host_fn_" i-str))))))

                (set! rev-h2p-checks
                      (cons (string-append "    if ((rc = host_verify_proteus_" i-str
                                           "()) != 0) { printf(\"FAIL host->proteus case " i-str
                                           " (%s/%s) rc=%d\\n\", \"" cat "\", \"" mode "\", rc); return rc; }")
                            rev-h2p-checks))
                (set! rev-p2h-checks
                      (cons (string-append "    if ((rc = proteus_verify_host_" i-str
                                           "()) != 0) { printf(\"FAIL proteus->host case " i-str
                                           " (%s/%s) rc=%d\\n\", \"" cat "\", \"" mode "\", rc); return rc; }")
                            rev-p2h-checks))))
            (case-loop (+ i 1)))))

    ;; Finalize header, layout collectors, and host main()
    (let* ((specs (reverse rev-specs))
           (all-offsets (reverse rev-all-offsets))
           (n-types (length specs))
           (n-offs (length all-offsets))
           (n-offs-safe (max 1 n-offs)))
      (push-decl! (string-append "#define ABI_FUZZ_COUNT " (number->string count)))
      (push-decl! (string-append "#define ABI_LAYOUT_TYPE_COUNT " (number->string n-types)))
      (push-decl! (string-append "#define ABI_LAYOUT_OFF_COUNT " (number->string n-offs)))
      (push-decl! "void proteus_collect_layout(uint64_t *sizes, uint64_t *aligns, uint64_t *offs);")
      (push-decl! "void host_collect_layout(uint64_t *sizes, uint64_t *aligns, uint64_t *offs);")

      (for-each push-hdr! (reverse rev-decls))
      (push-hdr! "")
      (push-hdr! "#endif")

      (for-each
       (lambda (is-prot? fn-name)
         (let ((emit! (if is-prot? push-prot! push-host!)))
           (emit! (string-append "void " fn-name "(uint64_t *sizes, uint64_t *aligns, uint64_t *offs) {"))
           (let sp-loop ((idx 0) (cur specs))
             (if (pair? cur)
                 (let ((idx-s (number->string idx))
                       (tg (sspec-tag (car cur))))
                   (emit! (string-append "    sizes[" idx-s "] = (uint64_t)sizeof(" tg ");"))
                   (emit! (string-append "    aligns[" idx-s "] = (uint64_t)_Alignof(" tg ");"))
                   (sp-loop (+ idx 1) (cdr cur)))))
           (let off-loop ((oidx 0) (cur all-offsets))
             (if (pair? cur)
                 (let ((oidx-s (number->string oidx))
                       (parent-ty (caar cur))
                       (mpath (cdar cur)))
                   (emit! (string-append "    offs[" oidx-s "] = (uint64_t)__builtin_offsetof("
                                         parent-ty ", " mpath ");"))
                   (off-loop (+ oidx 1) (cdr cur)))))
           (emit! "}")
           (emit! "")))
       '(#t #f)
       '("proteus_collect_layout" "host_collect_layout"))

      (push-host! "int main(void) {")
      (push-host! (string-append "    uint64_t u_sz[" (number->string n-types) "], h_sz[" (number->string n-types) "];"))
      (push-host! (string-append "    uint64_t u_al[" (number->string n-types) "], h_al[" (number->string n-types) "];"))
      (push-host! (string-append "    uint64_t u_off[" (number->string n-offs-safe) "], h_off[" (number->string n-offs-safe) "];"))
      (push-host! "    proteus_collect_layout(u_sz, u_al, u_off);")
      (push-host! "    host_collect_layout(h_sz, h_al, h_off);")
      (push-host! (string-append "    for (int i = 0; i < " (number->string n-types) "; i++) {"))
      (push-host! "        if (u_sz[i] != h_sz[i] || u_al[i] != h_al[i]) {")
      (push-host! "            printf(\"FAIL layout type=%d proteus=(%llu,%llu) host=(%llu,%llu)\\n\", i, (unsigned long long)u_sz[i], (unsigned long long)u_al[i], (unsigned long long)h_sz[i], (unsigned long long)h_al[i]);")
      (push-host! "            return 2;")
      (push-host! "        }")
      (push-host! "    }")
      (push-host! (string-append "    for (int i = 0; i < " (number->string n-offs) "; i++) {"))
      (push-host! "        if (u_off[i] != h_off[i]) {")
      (push-host! "            printf(\"FAIL offset idx=%d proteus=%llu host=%llu\\n\", i, (unsigned long long)u_off[i], (unsigned long long)h_off[i]);")
      (push-host! "            return 3;")
      (push-host! "        }")
      (push-host! "    }")
      (push-host! "    int rc = 0;")
      (for-each push-host! (reverse rev-h2p-checks))
      (for-each push-host! (reverse rev-p2h-checks))
      (push-host! (string-append "    printf(\"SYSV_ABI_FUZZ_PASS:%d\\n\", " (number->string count) ");"))
      (push-host! "    return 0;")
      (push-host! "}")

      (list (reverse rev-header)
            (reverse rev-proteus)
            (reverse rev-host)))))

;; -----------------------------------------------------------------------
;; CLI & File Output
;; -----------------------------------------------------------------------
(define (write-lines-file path lines)
  (if (file-exists? path)
      (delete-file path))
  (let ((out (open-output-file path)))
    (for-each (lambda (line)
                (display line out)
                (newline out))
              lines)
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
    (let loop ((xs args) (seed 1050) (count 48) (out-dir #f))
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
               (display "Usage: gen_sysv_abi_tests.scm [--seed N] [--count N] --out-dir DIR\n")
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
    (let ((suite (generate-suite seed count)))
      (write-lines-file (string-append out-dir "/abi_shared.h") (car suite))
      (write-lines-file (string-append out-dir "/abi_proteus.c") (cadr suite))
      (write-lines-file (string-append out-dir "/abi_host.c") (caddr suite))
      (exit 0))))

(main)
