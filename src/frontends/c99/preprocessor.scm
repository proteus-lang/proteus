;;; =======================================================================
;;; Proteus C99 Frontend: Pure Scheme C99 Preprocessor (CPP)
;;; Conforms to DSN-33-11 §3.3/§4.1, DSN-33-32 §3.1/§5.1 & Issue #914
;;; Implements:
;;;   - #include "..." / <...> resolution, #pragma once & #ifndef guard cache
;;;   - Object/Function/Variadic (#define ... __VA_ARGS__), #undef, -D/-I/-U
;;;   - Dave Prosser Blue-painted (hide-set) recursive macro suppression
;;;   - # stringification & ## token pasting (+ , ## __VA_ARGS__)
;;;   - CTFE (#825) & 64-bit (#832) #if / #elif constant integer evaluation
;;;   - Source span propagation (span-macro-origin) & diagnostic reporting (#833)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Data Structures: <cpp-macro>, <cpp-context> & Metrics
;;; -----------------------------------------------------------------------

(define-record-type <cpp-macro>
  (make-cpp-macro name function-like? params variadic? body def-span builtin-proc)
  cpp-macro?
  (name           cpp-macro-name)
  (function-like? cpp-macro-function-like?)
  (params         cpp-macro-params)
  (variadic?      cpp-macro-variadic?)
  (body           cpp-macro-body)
  (def-span       cpp-macro-def-span)
  (builtin-proc   cpp-macro-builtin-proc))

(define-record-type <cpp-context>
  (make-cpp-context include-paths system-include-paths macros
                    pragma-once-files include-guard-cache
                    include-depth max-include-depth
                    expansion-steps max-expansion-steps
                    virtual-files included-files macro-buckets
                    file-prefix-maps)
  cpp-context?
  (include-paths        cpp-ctx-include-paths        cpp-ctx-include-paths-set!)
  (system-include-paths cpp-ctx-system-include-paths cpp-ctx-system-include-paths-set!)
  (macros               cpp-ctx-macros               cpp-ctx-macros-set!)
  (pragma-once-files    cpp-ctx-pragma-once-files    cpp-ctx-pragma-once-files-set!)
  (include-guard-cache  cpp-ctx-include-guard-cache  cpp-ctx-include-guard-cache-set!)
  (include-depth        cpp-ctx-include-depth        cpp-ctx-include-depth-set!)
  (max-include-depth    cpp-ctx-max-include-depth)
  (expansion-steps      cpp-ctx-expansion-steps      cpp-ctx-expansion-steps-set!)
  (max-expansion-steps  cpp-ctx-max-expansion-steps)
  (virtual-files        cpp-ctx-virtual-files        cpp-ctx-virtual-files-set!)
  (included-files       cpp-ctx-included-files       cpp-ctx-included-files-set!)
  (macro-buckets        cpp-ctx-macro-buckets        cpp-ctx-macro-buckets-set!)
  (file-prefix-maps     cpp-ctx-file-prefix-maps     cpp-ctx-file-prefix-maps-set!))

(define (cpp-record-included-file! ctx path)
  (if (and (string? path) (> (string-length path) 0))
      (let ((norm (%cpp-normalize-path path)))
        (if (not (member norm (cpp-ctx-included-files ctx)))
            (cpp-ctx-included-files-set!
             ctx (append (cpp-ctx-included-files ctx) (list norm)))))))

(define *cpp-max-include-depth* 64)
(define *cpp-max-expansion-steps* 1000000)
(define *cpp-include-skip-counter* (cons 0 '()))

(define (cpp-reset-metrics!)
  (set-car! *cpp-include-skip-counter* 0))

(define (cpp-include-skip-count)
  (car *cpp-include-skip-counter*))

(define (%cpp-inc-skip-count!)
  (set-car! *cpp-include-skip-counter* (+ (car *cpp-include-skip-counter*) 1)))

(define (%cpp-raise-error code sp msg)
  (let* ((safe-sp (if (source-span? sp)
                      sp
                      (make-source-span "<c99-cpp>" 1 1 1 1 #f (next-source-span-id!))))
         (diag (make-diagnostic 'error code safe-sp msg)))
    (report-diagnostic diag)
    (raise (list 'c99-cpp-error code msg safe-sp))))

(define (%cpp-attach-origin sp origin-sp)
  (if (not (source-span? sp))
      origin-sp
      (if (source-span? origin-sp)
          (make-source-span (span-file sp)
                            (span-start-line sp)
                            (span-start-col sp)
                            (span-end-line sp)
                            (span-end-col sp)
                            origin-sp
                            (next-source-span-id!))
          sp)))

(define (%cpp-tokens-attach-origin toks call-span)
  (map (lambda (t)
         (c-token-clone-with-span t (%cpp-attach-origin (c-token-span t) call-span)))
       toks))

;;; -----------------------------------------------------------------------
;;; 2. Path Normalization & Include Path Management
;;; -----------------------------------------------------------------------

(define (%cpp-string-split-slash str)
  (let ((n (string-length str)))
    (let loop ((i 0) (start 0) (parts '()))
      (cond
        ((>= i n)
         (reverse (if (> i start) (cons (substring str start i) parts) parts)))
        ((char=? (string-ref str i) #\/)
         (loop (+ i 1) (+ i 1)
               (if (> i start) (cons (substring str start i) parts) parts)))
        (else
         (loop (+ i 1) start parts))))))

(define (%cpp-string-join-with parts sep)
  (if (null? parts)
      ""
      (let loop ((rest (cdr parts)) (acc (list (car parts))))
        (if (null? rest)
            (apply string-append (reverse acc))
            (loop (cdr rest) (cons (car rest) (cons sep acc)))))))

(define (%cpp-normalize-path path)
  (let* ((n (string-length path))
         (abs? (and (> n 0) (char=? (string-ref path 0) #\/)))
         (segs (%cpp-string-split-slash path)))
    (let loop ((rest segs) (stack '()))
      (if (null? rest)
          (let ((joined (%cpp-string-join-with (reverse stack) "/")))
            (cond
              ((and abs? (string=? joined "")) "/")
              (abs? (string-append "/" joined))
              ((string=? joined "") ".")
              (else joined)))
          (let ((seg (car rest)))
            (cond
              ((string=? seg ".") (loop (cdr rest) stack))
              ((string=? seg "..")
               (if (and (pair? stack) (not (string=? (car stack) "..")))
                   (loop (cdr rest) (cdr stack))
                   (if abs?
                       (loop (cdr rest) stack)
                       (loop (cdr rest) (cons ".." stack)))))
              (else
               (loop (cdr rest) (cons seg stack)))))))))

(define (%cpp-path-dirname path)
  (let ((n (string-length path)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) ".")
        ((char=? (string-ref path i) #\/)
         (if (= i 0) "/" (substring path 0 i)))
        (else (loop (- i 1)))))))

(define (%cpp-path-join dir rel)
  (let ((rn (string-length rel)))
    (if (and (> rn 0) (char=? (string-ref rel 0) #\/))
        (%cpp-normalize-path rel)
        (if (or (string=? dir "") (string=? dir "."))
            (%cpp-normalize-path rel)
            (%cpp-normalize-path (string-append dir "/" rel))))))

(define *cpp-builtin-system-include-paths*
  '("src/frontends/c99/include" "/__proteus_builtin__"))

(define (%cpp-insert-before-builtins paths new-path)
  (let loop ((xs paths) (acc '()))
    (cond
      ((null? xs) (reverse (cons new-path acc)))
      ((member (car xs) *cpp-builtin-system-include-paths*)
       (append (reverse acc) (cons new-path xs)))
      (else
       (loop (cdr xs) (cons (car xs) acc))))))

(define (cpp-add-include-path! ctx dir-path . maybe-system?)
  (let ((sys? (and (pair? maybe-system?) (car maybe-system?)))
        (norm (%cpp-normalize-path dir-path)))
    (if sys?
        (cpp-ctx-system-include-paths-set!
         ctx (%cpp-insert-before-builtins (cpp-ctx-system-include-paths ctx) norm))
        (cpp-ctx-include-paths-set!
         ctx (append (cpp-ctx-include-paths ctx) (list norm))))))

(define (cpp-add-file-prefix-map! ctx old-prefix new-prefix)
  (let ((norm-old (%cpp-normalize-path old-prefix)))
    (cpp-ctx-file-prefix-maps-set!
     ctx
     (append (cpp-ctx-file-prefix-maps ctx)
             (list (cons norm-old new-prefix))))))

(define (cpp-apply-file-prefix-map ctx path)
  (if (or (not (string? path)) (null? (cpp-ctx-file-prefix-maps ctx)))
      path
      (let* ((norm (%cpp-normalize-path path))
             (nlen (string-length norm))
             (best
              (let loop ((ms (cpp-ctx-file-prefix-maps ctx)) (cur #f))
                (if (null? ms)
                    cur
                    (let* ((m (car ms))
                           (old (car m))
                           (olen (string-length old))
                           (hit?
                            (and (> olen 0)
                                 (>= nlen olen)
                                 (string-starts-with? norm old)
                                 (or (= nlen olen)
                                     (string=? old "/")
                                     (char=? (string-ref norm olen) #\/)))))
                      (if (and hit?
                               (or (not cur)
                                   (> olen (string-length (car cur)))))
                          (loop (cdr ms) m)
                          (loop (cdr ms) cur)))))))
        (if (not best)
            norm
            (let* ((old (car best))
                   (new (cdr best))
                   (olen (string-length old))
                   (rest (substring norm olen nlen))
                   (rlen (string-length rest))
                   (new-len (string-length new))
                   (clean-rest
                    (if (and (> rlen 0)
                             (char=? (string-ref rest 0) #\/)
                             (or (= new-len 0)
                                 (char=? (string-ref new (- new-len 1)) #\/)))
                        (substring rest 1 rlen)
                        rest)))
              (string-append new clean-rest))))))

(define (%cpp-pad2 n)
  (if (< n 10)
      (string-append "0" (number->string n))
      (number->string n)))

(define (%cpp-pad2-space n)
  (if (< n 10)
      (string-append " " (number->string n))
      (number->string n)))

(define (%cpp-month-abbrev m)
  (case m
    ((1) "Jan") ((2) "Feb") ((3) "Mar") ((4) "Apr")
    ((5) "May") ((6) "Jun") ((7) "Jul") ((8) "Aug")
    ((9) "Sep") ((10) "Oct") ((11) "Nov") ((12) "Dec")
    (else "Jan")))

;; Deterministic UTC breakdown using Hinnant civil-from-days (never reads wall-clock)
(define (%cpp-epoch->date-time-strings epoch-secs)
  (let* ((e (if (and (integer? epoch-secs) (>= epoch-secs 0)) epoch-secs 0))
         (days (quotient e 86400))
         (rem (modulo e 86400))
         (hh (quotient rem 3600))
         (rem2 (modulo rem 3600))
         (mm (quotient rem2 60))
         (ss (modulo rem2 60))
         (z (+ days 719468))
         (era (if (>= z 0)
                  (quotient z 146097)
                  (quotient (- z 146096) 146097)))
         (doe (- z (* era 146097)))
         (yoe (quotient (+ (- doe (quotient doe 1460))
                           (- (quotient doe 36524) (quotient doe 146096)))
                        365))
         (y0 (+ yoe (* era 400)))
         (doy (- doe (+ (* 365 yoe) (- (quotient yoe 4) (quotient yoe 100)))))
         (mp (quotient (+ (* 5 doy) 2) 153))
         (d (+ (- doy (quotient (+ (* 153 mp) 2) 5)) 1))
         (m (+ mp (if (< mp 10) 3 -9)))
         (y (+ y0 (if (<= m 2) 1 0)))
         (date-str (string-append (%cpp-month-abbrev m) " "
                                  (%cpp-pad2-space d) " "
                                  (number->string y)))
         (time-str (string-append (%cpp-pad2 hh) ":"
                                  (%cpp-pad2 mm) ":"
                                  (%cpp-pad2 ss))))
    (cons date-str time-str)))

(define (%cpp-deterministic-epoch)
  (let ((s (or (guard (ex (else #f)) (get-environment-variable "SOURCE_DATE_EPOCH"))
               (guard (ex (else #f)) (sys-getenv "SOURCE_DATE_EPOCH")))))
    (if (and (string? s) (> (string-length s) 0))
        (let ((v (string->number s 10)))
          (if (and (integer? v) (exact? v) (>= v 0)) v 0))
        0)))

(define (cpp-register-virtual-file! ctx filepath content-str)
  (let* ((norm (%cpp-normalize-path filepath))
         (filtered
          (let loop ((xs (cpp-ctx-virtual-files ctx)) (acc '()))
            (cond
              ((null? xs) (reverse acc))
              ((string=? (caar xs) norm) (loop (cdr xs) acc))
              (else (loop (cdr xs) (cons (car xs) acc)))))))
    (cpp-ctx-virtual-files-set! ctx (cons (cons norm content-str) filtered))))

(define (%cpp-lookup-virtual-file ctx path)
  (let ((slot (assoc (%cpp-normalize-path path) (cpp-ctx-virtual-files ctx))))
    (if slot (cdr slot) #f)))

;;; -----------------------------------------------------------------------
;;; 3. Macro Table Operations & Built-in Predefined Macros
;;; -----------------------------------------------------------------------

(define (%cpp-sym-bucket sym)
  (let* ((s (symbol->string sym))
         (n (string-length s)))
    (if (= n 0)
        0
        (modulo (+ (* (char->integer (string-ref s 0)) 31)
                   (+ (* (char->integer (string-ref s (- n 1))) 17)
                      n))
                128))))

(define (%cpp-bucket-remove lst name-sym)
  (let loop ((xs lst) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((eq? (caar xs) name-sym) (loop (cdr xs) acc))
      (else (loop (cdr xs) (cons (car xs) acc))))))

(define (%cpp-rebuild-macro-buckets! ctx)
  (let ((vec (make-vector 128 '())))
    (for-each
     (lambda (entry)
       (let ((idx (%cpp-sym-bucket (car entry))))
         (vector-set! vec idx (cons entry (vector-ref vec idx)))))
     (reverse (cpp-ctx-macros ctx)))
    (cpp-ctx-macro-buckets-set! ctx vec)))

(define (cpp-lookup-macro ctx name-sym)
  (let* ((vec (cpp-ctx-macro-buckets ctx))
         (slot (assq name-sym (vector-ref vec (%cpp-sym-bucket name-sym)))))
    (if slot (cdr slot) #f)))

(define (%cpp-set-macro! ctx name-sym mac)
  (let* ((vec (cpp-ctx-macro-buckets ctx))
         (idx (%cpp-sym-bucket name-sym))
         (bucket (vector-ref vec idx))
         (had? (assq name-sym bucket))
         (new-entry (cons name-sym mac)))
    (vector-set! vec idx (cons new-entry (if had? (%cpp-bucket-remove bucket name-sym) bucket)))
    (if had?
        (cpp-ctx-macros-set! ctx (cons new-entry (%cpp-bucket-remove (cpp-ctx-macros ctx) name-sym)))
        (cpp-ctx-macros-set! ctx (cons new-entry (cpp-ctx-macros ctx))))))

(define (cpp-undef! ctx name-sym)
  (let* ((vec (cpp-ctx-macro-buckets ctx))
         (idx (%cpp-sym-bucket name-sym))
         (bucket (vector-ref vec idx)))
    (if (assq name-sym bucket)
        (begin
          (vector-set! vec idx (%cpp-bucket-remove bucket name-sym))
          (cpp-ctx-macros-set! ctx (%cpp-bucket-remove (cpp-ctx-macros ctx) name-sym))))))

(define *cpp-assembler-mode* (cons #f '()))

(define (cpp-set-assembler-mode! flag)
  (set-car! *cpp-assembler-mode* (and flag #t)))

(define (cpp-define-object! ctx name-sym body-tokens . maybe-span)
  (let ((sp (if (pair? maybe-span) (car maybe-span) #f)))
    (%cpp-set-macro! ctx name-sym
                     (make-cpp-macro name-sym #f '() #f body-tokens sp #f))))

(define (cpp-define-function! ctx name-sym params variadic? body-tokens . maybe-span)
  ;; Preserve __attribute__((...)) when non-__GNUC__ system headers (glibc sys/cdefs.h)
  ;; try to stub it out as an empty function-like macro.
  (if (and (eq? name-sym '__attribute__) (null? body-tokens))
      #f
      (let ((sp (if (pair? maybe-span) (car maybe-span) #f)))
        (%cpp-set-macro! ctx name-sym
                         (make-cpp-macro name-sym #t params variadic? body-tokens sp #f)))))

(define (%cpp-strip-eof toks)
  (let loop ((xs toks) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((eq? (c-token-kind (car xs)) 'eof) (loop (cdr xs) acc))
      (else (loop (cdr xs) (cons (car xs) acc))))))

(define (%cpp-find-eq-idx str)
  (let ((n (string-length str)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((char=? (string-ref str i) #\=) i)
        (else (loop (+ i 1)))))))

(define (cpp-define-string! ctx name-str . maybe-val-str)
  (let* ((eq-idx (if (pair? maybe-val-str) #f (%cpp-find-eq-idx name-str)))
         (clean-name (if eq-idx (substring name-str 0 eq-idx) name-str))
         (val-str (cond
                    ((pair? maybe-val-str) (car maybe-val-str))
                    (eq-idx (substring name-str (+ eq-idx 1) (string-length name-str)))
                    (else "1")))
         (body-toks (%cpp-strip-eof (c-tokenize-string val-str "<cmdline>")))
         (sym (string->symbol clean-name)))
    (cpp-define-object! ctx sym body-toks #f)))

(define (%cpp-register-builtin! ctx name-sym proc)
  (%cpp-set-macro! ctx name-sym
                   (make-cpp-macro name-sym #f '() #f '() #f proc)))

(define (%cpp-escape-c-string str)
  (let ((n (string-length str)))
    (let loop ((i 0) (parts '()))
      (if (>= i n)
          (apply string-append (reverse parts))
          (let* ((ch (string-ref str i))
                 (seg (cond
                        ((char=? ch #\\) "\\\\")
                        ((char=? ch #\") "\\\"")
                        ((char=? ch #\newline) "\\n")
                        ((char=? ch #\tab) "\\t")
                        (else (string ch)))))
            (loop (+ i 1) (cons seg parts)))))))

(define *c99-builtin-stdarg-h*
  (string-append
   "/* Proteus C99 Built-in <stdarg.h> (ISO C99 §7.15 & System V AMD64 psABI §3.5.7) */\n"
   "#ifndef _PROTEUS_STDARG_H\n"
   "#define _PROTEUS_STDARG_H\n\n"
   "typedef __builtin_va_list va_list;\n"
   "typedef __builtin_va_list __gnuc_va_list;\n\n"
   "#define va_start(ap, last) __builtin_va_start(ap, last)\n"
   "#define va_arg(ap, type)   __builtin_va_arg(ap, type)\n"
   "#define va_end(ap)         __builtin_va_end(ap)\n"
   "#define va_copy(dst, src)  __builtin_va_copy(dst, src)\n\n"
   "#endif /* _PROTEUS_STDARG_H */\n"))

(define *c99-builtin-setjmp-h*
  (string-append
   "/* Proteus C99 Built-in <setjmp.h> (ISO C99 §7.13 & SysV AMD64 Proteus 64B ABI) */\n"
   "#ifndef _PROTEUS_SETJMP_H\n"
   "#define _PROTEUS_SETJMP_H\n\n"
   "typedef long jmp_buf[8];\n"
   "typedef long sigjmp_buf[8];\n\n"
   "int setjmp(jmp_buf env);\n"
   "int _setjmp(jmp_buf env);\n"
   "int sigsetjmp(sigjmp_buf env, int savemask);\n"
   "void longjmp(jmp_buf env, int val);\n"
   "void _longjmp(jmp_buf env, int val);\n"
   "void siglongjmp(sigjmp_buf env, int val);\n\n"
   "#endif /* _PROTEUS_SETJMP_H */\n"))

(define *c99-builtin-math-h*
  (string-append
   "/* Proteus C99 Built-in <math.h> (ISO C99 §7.12 & System V AMD64 libm ABI) */\n"
   "#ifndef _PROTEUS_MATH_H\n"
   "#define _PROTEUS_MATH_H\n\n"
   "#define M_E        2.7182818284590452354\n"
   "#define M_LOG2E    1.4426950408889634074\n"
   "#define M_LOG10E   0.43429448190325182765\n"
   "#define M_LN2      0.69314718055994530942\n"
   "#define M_LN10     2.30258509299404568402\n"
   "#define M_PI       3.14159265358979323846\n"
   "#define M_PI_2     1.57079632679489661923\n"
   "#define M_PI_4     0.78539816339744830962\n"
   "#define M_1_PI     0.31830988618379067154\n"
   "#define M_2_PI     0.63661977236758134308\n"
   "#define M_2_SQRTPI 1.12837916709551257390\n"
   "#define M_SQRT2    1.41421356237309504880\n"
   "#define M_SQRT1_2  0.70710678118654752440\n\n"
   "#define HUGE_VAL   (1.0 / 0.0)\n"
   "#define HUGE_VALF  (1.0f / 0.0f)\n"
   "#define INFINITY   (1.0f / 0.0f)\n"
   "#define NAN        (0.0f / 0.0f)\n\n"
   "#define isnan(x)    ((x) != (x))\n"
   "#define isfinite(x) (((x) - (x)) == 0.0)\n"
   "#define isinf(x)    (((x) == (x)) && (((x) - (x)) != 0.0))\n"
   "#define signbit(x)  (((x) < 0.0) || (((x) == 0.0) && ((1.0 / (x)) < 0.0)))\n\n"
   "typedef float float_t;\n"
   "typedef double double_t;\n\n"
   "double acos(double x);\n"
   "double asin(double x);\n"
   "double atan(double x);\n"
   "double atan2(double y, double x);\n"
   "double cos(double x);\n"
   "double sin(double x);\n"
   "double tan(double x);\n"
   "double cosh(double x);\n"
   "double sinh(double x);\n"
   "double tanh(double x);\n"
   "double exp(double x);\n"
   "double frexp(double x, int *exp);\n"
   "double ldexp(double x, int exp);\n"
   "double log(double x);\n"
   "double log10(double x);\n"
   "double log2(double x);\n"
   "double modf(double x, double *iptr);\n"
   "double pow(double x, double y);\n"
   "double sqrt(double x);\n"
   "double ceil(double x);\n"
   "double fabs(double x);\n"
   "double floor(double x);\n"
   "double fmod(double x, double y);\n"
   "double trunc(double x);\n"
   "double round(double x);\n"
   "double hypot(double x, double y);\n"
   "double copysign(double x, double y);\n"
   "double fmin(double x, double y);\n"
   "double fmax(double x, double y);\n\n"
   "float acosf(float x);\n"
   "float asinf(float x);\n"
   "float atanf(float x);\n"
   "float atan2f(float y, float x);\n"
   "float cosf(float x);\n"
   "float sinf(float x);\n"
   "float tanf(float x);\n"
   "float coshf(float x);\n"
   "float sinhf(float x);\n"
   "float tanhf(float x);\n"
   "float expf(float x);\n"
   "float frexpf(float x, int *exp);\n"
   "float ldexpf(float x, int exp);\n"
   "float logf(float x);\n"
   "float log10f(float x);\n"
   "float log2f(float x);\n"
   "float modff(float x, float *iptr);\n"
   "float powf(float x, float y);\n"
   "float sqrtf(float x);\n"
   "float ceilf(float x);\n"
   "float fabsf(float x);\n"
   "float floorf(float x);\n"
   "float fmodf(float x, float y);\n"
   "float truncf(float x);\n"
   "float roundf(float x);\n"
   "float hypotf(float x, float y);\n"
   "float copysignf(float x, float y);\n"
   "float fminf(float x, float y);\n"
   "float fmaxf(float x, float y);\n\n"
   "#endif /* _PROTEUS_MATH_H */\n"))

(define *c99-builtin-stddef-h*
  (string-append
   "#ifndef _PROTEUS_STDDEF_H\n#define _PROTEUS_STDDEF_H\n"
   "typedef long ptrdiff_t;\ntypedef unsigned long size_t;\ntypedef int wchar_t;\n"
   "typedef struct { long long __max_align_ll; double __max_align_d; } max_align_t;\n"
   "#ifndef NULL\n#define NULL ((void *)0)\n#endif\n"
   "#ifndef offsetof\n#define offsetof(type, member) __builtin_offsetof(type, member)\n#endif\n"
   "#endif\n"))

(define *c99-builtin-stdint-h*
  (string-append
   "#ifndef _PROTEUS_STDINT_H\n#define _PROTEUS_STDINT_H\n"
   "typedef signed char int8_t; typedef short int16_t; typedef int int32_t; typedef long int64_t;\n"
   "typedef unsigned char uint8_t; typedef unsigned short uint16_t; typedef unsigned int uint32_t; typedef unsigned long uint64_t;\n"
   "typedef signed char int_least8_t; typedef short int_least16_t; typedef int int_least32_t; typedef long int_least64_t;\n"
   "typedef unsigned char uint_least8_t; typedef unsigned short uint_least16_t; typedef unsigned int uint_least32_t; typedef unsigned long uint_least64_t;\n"
   "typedef signed char int_fast8_t; typedef long int_fast16_t; typedef long int_fast32_t; typedef long int_fast64_t;\n"
   "typedef unsigned char uint_fast8_t; typedef unsigned long uint_fast16_t; typedef unsigned long uint_fast32_t; typedef unsigned long uint_fast64_t;\n"
   "typedef long intptr_t; typedef unsigned long uintptr_t;\n"
   "typedef long intmax_t; typedef unsigned long uintmax_t;\n"
   "#define INT8_MIN (-128)\n#define INT16_MIN (-32767 - 1)\n#define INT32_MIN (-2147483647 - 1)\n#define INT64_MIN (-9223372036854775807L - 1L)\n"
   "#define INT8_MAX 127\n#define INT16_MAX 32767\n#define INT32_MAX 2147483647\n#define INT64_MAX 9223372036854775807L\n"
   "#define UINT8_MAX 255\n#define UINT16_MAX 65535\n#define UINT32_MAX 4294967295U\n#define UINT64_MAX 18446744073709551615UL\n"
   "#define INTPTR_MIN INT64_MIN\n#define INTPTR_MAX INT64_MAX\n#define UINTPTR_MAX UINT64_MAX\n"
   "#define INTMAX_MIN INT64_MIN\n#define INTMAX_MAX INT64_MAX\n#define UINTMAX_MAX UINT64_MAX\n"
   "#define PTRDIFF_MIN INT64_MIN\n#define PTRDIFF_MAX INT64_MAX\n#define SIZE_MAX UINT64_MAX\n"
   "#define SIG_ATOMIC_MIN INT32_MIN\n#define SIG_ATOMIC_MAX INT32_MAX\n"
   "#define INT8_C(x) x\n#define INT16_C(x) x\n#define INT32_C(x) x\n#define INT64_C(x) x ## L\n"
   "#define UINT8_C(x) x\n#define UINT16_C(x) x\n#define UINT32_C(x) x ## U\n#define UINT64_C(x) x ## UL\n"
   "#define INTMAX_C(x) x ## L\n#define UINTMAX_C(x) x ## UL\n"
   "#endif\n"))

(define *c99-builtin-stdbool-h*
  "#ifndef _PROTEUS_STDBOOL_H\n#define _PROTEUS_STDBOOL_H\n#define bool _Bool\n#define true 1\n#define false 0\n#define __bool_true_false_are_defined 1\n#endif\n")

(define *c99-builtin-limits-h*
  (string-append
   "#ifndef _PROTEUS_LIMITS_H\n#define _PROTEUS_LIMITS_H\n"
   "#define CHAR_BIT 8\n#define MB_LEN_MAX 16\n"
   "#define SCHAR_MIN (-128)\n#define SCHAR_MAX 127\n#define UCHAR_MAX 255\n"
   "#define CHAR_MIN SCHAR_MIN\n#define CHAR_MAX SCHAR_MAX\n"
   "#define SHRT_MIN (-32767 - 1)\n#define SHRT_MAX 32767\n#define USHRT_MAX 65535\n"
   "#define INT_MIN (-2147483647 - 1)\n#define INT_MAX 2147483647\n#define UINT_MAX 4294967295U\n"
   "#define LONG_MIN (-9223372036854775807L - 1L)\n#define LONG_MAX 9223372036854775807L\n#define ULONG_MAX 18446744073709551615UL\n"
   "#define LLONG_MIN (-9223372036854775807LL - 1LL)\n#define LLONG_MAX 9223372036854775807LL\n#define ULLONG_MAX 18446744073709551615ULL\n"
   "#endif\n"))

(define *c99-builtin-float-h*
  (string-append
   "#ifndef _PROTEUS_FLOAT_H\n#define _PROTEUS_FLOAT_H\n"
   "#define FLT_RADIX 2\n#define FLT_ROUNDS 1\n#define FLT_EVAL_METHOD 0\n"
   "#define FLT_MANT_DIG 24\n#define FLT_DIG 6\n#define FLT_MIN_EXP (-125)\n#define FLT_MAX_EXP 128\n#define FLT_MIN_10_EXP (-37)\n#define FLT_MAX_10_EXP 38\n"
   "#define FLT_MAX 3.40282347e+38F\n#define FLT_MIN 1.17549435e-38F\n#define FLT_EPSILON 1.19209290e-7F\n"
   "#define DBL_MANT_DIG 53\n#define DBL_DIG 15\n#define DBL_MIN_EXP (-1021)\n#define DBL_MAX_EXP 1024\n#define DBL_MIN_10_EXP (-307)\n#define DBL_MAX_10_EXP 308\n"
   "#define DBL_MAX 1.7976931348623157e+308\n#define DBL_MIN 2.2250738585072014e-308\n#define DBL_EPSILON 2.2204460492503131e-16\n"
   "#define LDBL_MANT_DIG 64\n#define LDBL_DIG 18\n#define LDBL_MIN_EXP (-16381)\n#define LDBL_MAX_EXP 16384\n#define LDBL_MIN_10_EXP (-4931)\n#define LDBL_MAX_10_EXP 4932\n"
   "#define LDBL_MAX 1.18973149535723176502126385303097021e+4932L\n#define LDBL_MIN 3.36210314311209350626267781732175260e-4932L\n#define LDBL_EPSILON 1.08420217248550443400745280086994171e-19L\n"
   "#endif\n"))

(define *c99-builtin-assert-h*
  (string-append
   "#undef assert\n#ifdef NDEBUG\n#define assert(expr) ((void)0)\n#else\n"
   "#ifndef _PROTEUS_ASSERT_DECLARED\n#define _PROTEUS_ASSERT_DECLARED\nextern void abort(void);\n#endif\n"
   "#define assert(expr) ((expr) ? (void)0 : abort())\n#endif\n"
   "#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L\n"
   "#ifndef static_assert\n#define static_assert _Static_assert\n#endif\n#endif\n"))

(define *c99-builtin-stdalign-h*
  (string-append
   "#ifndef _PROTEUS_STDALIGN_H\n#define _PROTEUS_STDALIGN_H\n"
   "#define alignas _Alignas\n#define alignof _Alignof\n"
   "#define __alignas_is_defined 1\n#define __alignof_is_defined 1\n#endif\n"))

(define *c99-builtin-stdnoreturn-h*
  (string-append
   "#ifndef _PROTEUS_STDNORETURN_H\n#define _PROTEUS_STDNORETURN_H\n"
   "#define noreturn _Noreturn\n#endif\n"))

(define *c99-builtin-errno-h*
  (string-append
   "#ifndef _PROTEUS_ERRNO_H\n#define _PROTEUS_ERRNO_H\n"
   "extern int *__errno_location(void);\n#define errno (*__errno_location())\n"
   "#define EPERM 1\n#define ENOENT 2\n#define ESRCH 3\n#define EINTR 4\n#define EIO 5\n#define EBADF 9\n"
   "#define ECHILD 10\n#define EAGAIN 11\n#define ENOMEM 12\n#define EACCES 13\n#define EEXIST 17\n"
   "#define ENOTDIR 20\n#define EISDIR 21\n#define EINVAL 22\n#define EMFILE 24\n#define ENOSPC 28\n"
   "#define EPIPE 32\n#define EDOM 33\n#define ERANGE 34\n#define EILSEQ 84\n#endif\n"))

(define *c99-builtin-ctype-h*
  (string-append
   "#ifndef _PROTEUS_CTYPE_H\n#define _PROTEUS_CTYPE_H\n"
   "int isalnum(int c);\nint isalpha(int c);\nint isblank(int c);\nint iscntrl(int c);\n"
   "int isdigit(int c);\nint isgraph(int c);\nint islower(int c);\nint isprint(int c);\n"
   "int ispunct(int c);\nint isspace(int c);\nint isupper(int c);\nint isxdigit(int c);\n"
   "int tolower(int c);\nint toupper(int c);\n#endif\n"))

(define *c99-builtin-string-h*
  (string-append
   "#ifndef _PROTEUS_STRING_H\n#define _PROTEUS_STRING_H\n#include <stddef.h>\n"
   "void *memcpy(void *dest, const void *src, size_t n);\nvoid *memmove(void *dest, const void *src, size_t n);\n"
   "void *memset(void *s, int c, size_t n);\nint memcmp(const void *s1, const void *s2, size_t n);\nvoid *memchr(const void *s, int c, size_t n);\n"
   "char *strcpy(char *dest, const char *src);\nchar *strncpy(char *dest, const char *src, size_t n);\n"
   "char *strcat(char *dest, const char *src);\nchar *strncat(char *dest, const char *src, size_t n);\n"
   "int strcmp(const char *s1, const char *s2);\nint strncmp(const char *s1, const char *s2, size_t n);\n"
   "int strcoll(const char *s1, const char *s2);\nsize_t strxfrm(char *dest, const char *src, size_t n);\n"
   "char *strchr(const char *s, int c);\nchar *strrchr(const char *s, int c);\n"
   "size_t strspn(const char *s, const char *accept);\nsize_t strcspn(const char *s, const char *reject);\n"
   "char *strpbrk(const char *s, const char *accept);\nchar *strstr(const char *haystack, const char *needle);\n"
   "char *strtok(char *str, const char *delim);\nsize_t strlen(const char *s);\nchar *strerror(int errnum);\n#endif\n"))

(define *c99-builtin-stdio-h*
  (string-append
   "#ifndef _PROTEUS_STDIO_H\n#define _PROTEUS_STDIO_H\n#include <stddef.h>\n"
   "typedef struct _IO_FILE FILE;\ntypedef long fpos_t;\n"
   "extern FILE *stdin;\nextern FILE *stdout;\nextern FILE *stderr;\n"
   "#define EOF (-1)\n#define BUFSIZ 8192\n#define FOPEN_MAX 16\n#define FILENAME_MAX 4096\n#define L_tmpnam 20\n#define TMP_MAX 238328\n"
   "#define SEEK_SET 0\n#define SEEK_CUR 1\n#define SEEK_END 2\n#define _IOFBF 0\n#define _IOLBF 1\n#define _IONBF 2\n"
   "int remove(const char *filename);\nint rename(const char *oldname, const char *newname);\nFILE *tmpfile(void);\nchar *tmpnam(char *s);\n"
   "int fclose(FILE *stream);\nint fflush(FILE *stream);\nFILE *fopen(const char *filename, const char *mode);\n"
   "FILE *freopen(const char *filename, const char *mode, FILE *stream);\nvoid setbuf(FILE *stream, char *buf);\nint setvbuf(FILE *stream, char *buf, int mode, size_t size);\n"
   "int fprintf(FILE *stream, const char *format, ...);\nint fscanf(FILE *stream, const char *format, ...);\nint printf(const char *format, ...);\n"
   "int scanf(const char *format, ...);\nint snprintf(char *s, size_t n, const char *format, ...);\nint sprintf(char *s, const char *format, ...);\nint sscanf(const char *s, const char *format, ...);\n"
   "int vfprintf(FILE *stream, const char *format, __builtin_va_list arg);\nint vprintf(const char *format, __builtin_va_list arg);\n"
   "int vsnprintf(char *s, size_t n, const char *format, __builtin_va_list arg);\nint vsprintf(char *s, const char *format, __builtin_va_list arg);\n"
   "int fgetc(FILE *stream);\nchar *fgets(char *s, int n, FILE *stream);\nint fputc(int c, FILE *stream);\nint fputs(const char *s, FILE *stream);\n"
   "int getc(FILE *stream);\nint getchar(void);\nint putc(int c, FILE *stream);\nint putchar(int c);\nint puts(const char *s);\nint ungetc(int c, FILE *stream);\n"
   "size_t fread(void *ptr, size_t size, size_t nmemb, FILE *stream);\nsize_t fwrite(const void *ptr, size_t size, size_t nmemb, FILE *stream);\n"
   "int fgetpos(FILE *stream, fpos_t *pos);\nint fseek(FILE *stream, long offset, int whence);\nint fsetpos(FILE *stream, const fpos_t *pos);\nlong ftell(FILE *stream);\nvoid rewind(FILE *stream);\n"
   "void clearerr(FILE *stream);\nint feof(FILE *stream);\nint ferror(FILE *stream);\nvoid perror(const char *s);\n"
   "FILE *fdopen(int fd, const char *mode);\nint fileno(FILE *stream);\nFILE *popen(const char *command, const char *type);\nint pclose(FILE *stream);\n"
   "int fseeko(FILE *stream, long offset, int whence);\nlong ftello(FILE *stream);\nint getc_unlocked(FILE *stream);\nvoid flockfile(FILE *filehandle);\nvoid funlockfile(FILE *filehandle);\n#endif\n"))

(define *c99-builtin-stdlib-h*
  (string-append
   "#ifndef _PROTEUS_STDLIB_H\n#define _PROTEUS_STDLIB_H\n#include <stddef.h>\n"
   "#define EXIT_FAILURE 1\n#define EXIT_SUCCESS 0\n#define RAND_MAX 2147483647\n#define MB_CUR_MAX 1\n"
   "typedef struct { int quot; int rem; } div_t;\ntypedef struct { long quot; long rem; } ldiv_t;\ntypedef struct { long long quot; long long rem; } lldiv_t;\n"
   "double atof(const char *nptr);\nint atoi(const char *nptr);\nlong atol(const char *nptr);\nlong long atoll(const char *nptr);\n"
   "double strtod(const char *nptr, char **endptr);\nfloat strtof(const char *nptr, char **endptr);\nlong double strtold(const char *nptr, char **endptr);\n"
   "long strtol(const char *nptr, char **endptr, int base);\nlong long strtoll(const char *nptr, char **endptr, int base);\n"
   "unsigned long strtoul(const char *nptr, char **endptr, int base);\nunsigned long long strtoull(const char *nptr, char **endptr, int base);\n"
   "int rand(void);\nvoid srand(unsigned int seed);\nvoid *calloc(size_t nmemb, size_t size);\nvoid free(void *ptr);\nvoid *malloc(size_t size);\nvoid *realloc(void *ptr, size_t size);\n"
   "void abort(void);\nint atexit(void (*func)(void));\nvoid exit(int status);\nvoid _Exit(int status);\nchar *getenv(const char *name);\nint system(const char *string);\n"
   "void *bsearch(const void *key, const void *base, size_t nmemb, size_t size, int (*compar)(const void *, const void *));\n"
   "void qsort(void *base, size_t nmemb, size_t size, int (*compar)(const void *, const void *));\n"
   "int abs(int j);\nlong labs(long j);\nlong long llabs(long long j);\ndiv_t div(int numer, int denom);\nldiv_t ldiv(long numer, long denom);\nlldiv_t lldiv(long long numer, long long denom);\n"
   "int mkstemp(char *template_path);\n#endif\n"))

(define *c99-builtin-time-h*
  (string-append
   "#ifndef _PROTEUS_TIME_H\n#define _PROTEUS_TIME_H\n#include <stddef.h>\n"
   "#define CLOCKS_PER_SEC 1000000L\ntypedef long clock_t;\ntypedef long time_t;\n"
   "struct tm { int tm_sec; int tm_min; int tm_hour; int tm_mday; int tm_mon; int tm_year; int tm_wday; int tm_yday; int tm_isdst; long tm_gmtoff; const char *tm_zone; };\n"
   "clock_t clock(void);\ndouble difftime(time_t time1, time_t time0);\ntime_t mktime(struct tm *timeptr);\ntime_t time(time_t *timer);\n"
   "char *asctime(const struct tm *timeptr);\nchar *ctime(const time_t *timer);\nstruct tm *gmtime(const time_t *timer);\nstruct tm *localtime(const time_t *timer);\n"
   "size_t strftime(char *s, size_t maxsize, const char *format, const struct tm *timeptr);\nstruct tm *gmtime_r(const time_t *timer, struct tm *result);\nstruct tm *localtime_r(const time_t *timer, struct tm *result);\n#endif\n"))

(define *c99-builtin-locale-h*
  (string-append
   "#ifndef _PROTEUS_LOCALE_H\n#define _PROTEUS_LOCALE_H\n#ifndef NULL\n#define NULL ((void *)0)\n#endif\n"
   "#define LC_CTYPE 0\n#define LC_NUMERIC 1\n#define LC_TIME 2\n#define LC_COLLATE 3\n#define LC_MONETARY 4\n#define LC_MESSAGES 5\n#define LC_ALL 6\n"
   "struct lconv { char *decimal_point; char *thousands_sep; char *grouping; char *int_curr_symbol; char *currency_symbol; char *mon_decimal_point; char *mon_thousands_sep; char *mon_grouping; char *positive_sign; char *negative_sign; char int_frac_digits; char frac_digits; char p_cs_precedes; char p_sep_by_space; char n_cs_precedes; char n_sep_by_space; char p_sign_posn; char n_sign_posn; char int_p_cs_precedes; char int_p_sep_by_space; char int_n_cs_precedes; char int_n_sep_by_space; char int_p_sign_posn; char int_n_sign_posn; };\n"
   "char *setlocale(int category, const char *locale);\nstruct lconv *localeconv(void);\n#endif\n"))

(define *c99-builtin-signal-h*
  (string-append
   "#ifndef _PROTEUS_SIGNAL_H\n#define _PROTEUS_SIGNAL_H\n"
   "typedef int sig_atomic_t;\ntypedef void (*__sighandler_t)(int);\n"
   "#define SIGHUP 1\n#define SIGINT 2\n#define SIGQUIT 3\n#define SIGILL 4\n#define SIGABRT 6\n#define SIGFPE 8\n#define SIGKILL 9\n#define SIGSEGV 11\n#define SIGPIPE 13\n#define SIGALRM 14\n#define SIGTERM 15\n"
   "#define SIG_ERR ((void (*)(int))-1)\n#define SIG_DFL ((void (*)(int))0)\n#define SIG_IGN ((void (*)(int))1)\n"
   "#define SA_NOCLDSTOP 0x1\n#define SA_RESETHAND 0x80000000\n#define SA_RESTART 0x10000000\n"
   "typedef struct { unsigned long __val[16]; } sigset_t;\n"
   "struct sigaction { __sighandler_t sa_handler; sigset_t sa_mask; int sa_flags; void (*sa_restorer)(void); };\n"
   "__sighandler_t signal(int sig, __sighandler_t func);\nint raise(int sig);\nint sigemptyset(sigset_t *set);\nint sigfillset(sigset_t *set);\nint sigaddset(sigset_t *set, int signum);\nint sigaction(int sig, const struct sigaction *act, struct sigaction *oldact);\n#endif\n"))

(define *c99-builtin-sys-types-h*
  "#ifndef _PROTEUS_SYS_TYPES_H\n#define _PROTEUS_SYS_TYPES_H\n#include <stddef.h>\ntypedef long off_t;\ntypedef long ssize_t;\ntypedef int pid_t;\ntypedef unsigned int uid_t;\ntypedef unsigned int gid_t;\ntypedef unsigned int mode_t;\n#endif\n")

(define *c99-builtin-unistd-h*
  "#ifndef _PROTEUS_UNISTD_H\n#define _PROTEUS_UNISTD_H\n#include <stddef.h>\n#include <sys/types.h>\n#define STDIN_FILENO 0\n#define STDOUT_FILENO 1\n#define STDERR_FILENO 2\nint isatty(int fd);\nint close(int fd);\nint unlink(const char *pathname);\nssize_t read(int fd, void *buf, size_t count);\nssize_t write(int fd, const void *buf, size_t count);\nvoid _exit(int status);\n#endif\n")

(define *c99-builtin-sys-wait-h*
  "#ifndef _PROTEUS_SYS_WAIT_H\n#define _PROTEUS_SYS_WAIT_H\n#define WTERMSIG(status) ((status) & 0x7f)\n#define WEXITSTATUS(status) (((status) & 0xff00) >> 8)\n#define WSTOPSIG(status) WEXITSTATUS(status)\n#define WIFEXITED(status) (WTERMSIG(status) == 0)\n#define WIFSIGNALED(status) (((signed char)(((status) & 0x7f) + 1) >> 1) > 0)\n#define WIFSTOPPED(status) (((status) & 0xff) == 0x7f)\nint waitpid(int pid, int *wstatus, int options);\n#endif\n")

(define *c99-builtin-dlfcn-h*
  "#ifndef _PROTEUS_DLFCN_H\n#define _PROTEUS_DLFCN_H\n#define RTLD_LOCAL 0x0\n#define RTLD_LAZY 0x1\n#define RTLD_NOW 0x2\n#define RTLD_GLOBAL 0x100\nvoid *dlopen(const char *filename, int flags);\nint dlclose(void *handle);\nvoid *dlsym(void *handle, const char *symbol);\nchar *dlerror(void);\n#endif\n")

(define *c99-builtin-alloca-h*
  "#ifndef _PROTEUS_ALLOCA_H\n#define _PROTEUS_ALLOCA_H\n#include <stddef.h>\nextern void *__builtin_alloca(size_t size);\n#undef alloca\n#define alloca(size) __builtin_alloca(size)\n#endif\n")

(define *c99-builtin-stdatomic-h*
  (string-append
   "#ifndef _PROTEUS_STDATOMIC_H\n#define _PROTEUS_STDATOMIC_H\n#include <stddef.h>\n#include <stdint.h>\n#include <stdbool.h>\n"
   "typedef enum memory_order { memory_order_relaxed = __ATOMIC_RELAXED, memory_order_consume = __ATOMIC_CONSUME, memory_order_acquire = __ATOMIC_ACQUIRE, memory_order_release = __ATOMIC_RELEASE, memory_order_acq_rel = __ATOMIC_ACQ_REL, memory_order_seq_cst = __ATOMIC_SEQ_CST } memory_order;\n"
   "typedef _Atomic bool atomic_bool;\ntypedef _Atomic char atomic_char;\ntypedef _Atomic signed char atomic_schar;\ntypedef _Atomic unsigned char atomic_uchar;\n"
   "typedef _Atomic short atomic_short;\ntypedef _Atomic unsigned short atomic_ushort;\ntypedef _Atomic int atomic_int;\ntypedef _Atomic unsigned int atomic_uint;\n"
   "typedef _Atomic long atomic_long;\ntypedef _Atomic unsigned long atomic_ulong;\ntypedef _Atomic long long atomic_llong;\ntypedef _Atomic unsigned long long atomic_ullong;\n"
   "typedef _Atomic size_t atomic_size_t;\ntypedef _Atomic ptrdiff_t atomic_ptrdiff_t;\ntypedef _Atomic intptr_t atomic_intptr_t;\ntypedef _Atomic uintptr_t atomic_uintptr_t;\n"
   "typedef _Atomic intmax_t atomic_intmax_t;\ntypedef _Atomic uintmax_t atomic_uintmax_t;\n"
   "typedef struct atomic_flag { unsigned char __val; } atomic_flag;\n"
   "#define ATOMIC_VAR_INIT(value) (value)\n#define ATOMIC_FLAG_INIT { 0 }\n"
   "#define atomic_init(obj, value) (*(obj) = (value))\n"
   "#define atomic_thread_fence(order) __atomic_thread_fence(order)\n"
   "#define atomic_signal_fence(order) __atomic_signal_fence(order)\n"
   "#define atomic_load_explicit(obj, order) __atomic_load_n((obj), (order))\n"
   "#define atomic_load(obj) atomic_load_explicit((obj), memory_order_seq_cst)\n"
   "#define atomic_store_explicit(obj, val, order) __atomic_store_n((obj), (val), (order))\n"
   "#define atomic_store(obj, val) atomic_store_explicit((obj), (val), memory_order_seq_cst)\n"
   "#define atomic_exchange_explicit(obj, val, order) __atomic_exchange_n((obj), (val), (order))\n"
   "#define atomic_exchange(obj, val) atomic_exchange_explicit((obj), (val), memory_order_seq_cst)\n"
   "#define atomic_compare_exchange_strong_explicit(obj, expected, desired, succ, fail) __atomic_compare_exchange_n((obj), (expected), (desired), 0, (succ), (fail))\n"
   "#define atomic_compare_exchange_strong(obj, expected, desired) atomic_compare_exchange_strong_explicit((obj), (expected), (desired), memory_order_seq_cst, memory_order_seq_cst)\n"
   "#define atomic_compare_exchange_weak_explicit(obj, expected, desired, succ, fail) __atomic_compare_exchange_n((obj), (expected), (desired), 1, (succ), (fail))\n"
   "#define atomic_compare_exchange_weak(obj, expected, desired) atomic_compare_exchange_weak_explicit((obj), (expected), (desired), memory_order_seq_cst, memory_order_seq_cst)\n"
   "#define atomic_fetch_add_explicit(obj, arg, order) __atomic_fetch_add((obj), (arg), (order))\n"
   "#define atomic_fetch_add(obj, arg) atomic_fetch_add_explicit((obj), (arg), memory_order_seq_cst)\n"
   "#define atomic_fetch_sub_explicit(obj, arg, order) __atomic_fetch_sub((obj), (arg), (order))\n"
   "#define atomic_fetch_sub(obj, arg) atomic_fetch_sub_explicit((obj), (arg), memory_order_seq_cst)\n"
   "#define atomic_fetch_or_explicit(obj, arg, order) __atomic_fetch_or((obj), (arg), (order))\n"
   "#define atomic_fetch_or(obj, arg) atomic_fetch_or_explicit((obj), (arg), memory_order_seq_cst)\n"
   "#define atomic_fetch_and_explicit(obj, arg, order) __atomic_fetch_and((obj), (arg), (order))\n"
   "#define atomic_fetch_and(obj, arg) atomic_fetch_and_explicit((obj), (arg), memory_order_seq_cst)\n"
   "#define atomic_fetch_xor_explicit(obj, arg, order) __atomic_fetch_xor((obj), (arg), (order))\n"
   "#define atomic_fetch_xor(obj, arg) atomic_fetch_xor_explicit((obj), (arg), memory_order_seq_cst)\n"
   "#define atomic_flag_test_and_set_explicit(obj, order) (__atomic_exchange_n(&((obj)->__val), 1, (order)) != 0)\n"
   "#define atomic_flag_test_and_set(obj) atomic_flag_test_and_set_explicit((obj), memory_order_seq_cst)\n"
   "#define atomic_flag_clear_explicit(obj, order) __atomic_store_n(&((obj)->__val), 0, (order))\n"
   "#define atomic_flag_clear(obj) atomic_flag_clear_explicit((obj), memory_order_seq_cst)\n#endif\n"))

(define *c99-builtin-sys-stat-h*
  (string-append
   "#ifndef _PROTEUS_SYS_STAT_H\n#define _PROTEUS_SYS_STAT_H\n#include <sys/types.h>\n#include <time.h>\n"
   "#ifndef _PROTEUS_STAT_TYPES_DEFINED\n#define _PROTEUS_STAT_TYPES_DEFINED\n"
   "typedef unsigned long dev_t;\ntypedef unsigned long ino_t;\ntypedef unsigned long nlink_t;\ntypedef long blksize_t;\ntypedef long blkcnt_t;\n#endif\n"
   "#ifndef _PROTEUS_TIMESPEC_DEFINED\n#define _PROTEUS_TIMESPEC_DEFINED\n"
   "struct timespec { time_t tv_sec; long tv_nsec; };\n#endif\n"
   "struct stat { dev_t st_dev; ino_t st_ino; nlink_t st_nlink; mode_t st_mode; uid_t st_uid; gid_t st_gid; int __pad0; dev_t st_rdev; off_t st_size; blksize_t st_blksize; blkcnt_t st_blocks; struct timespec st_atim; struct timespec st_mtim; struct timespec st_ctim; long __unused[3]; };\n"
   "#define st_atime st_atim.tv_sec\n#define st_mtime st_mtim.tv_sec\n#define st_ctime st_ctim.tv_sec\n"
   "#define S_IFMT 0170000\n#define S_IFSOCK 0140000\n#define S_IFLNK 0120000\n#define S_IFREG 0100000\n#define S_IFBLK 0060000\n#define S_IFDIR 0040000\n#define S_IFCHR 0020000\n#define S_IFIFO 0010000\n"
   "#define S_ISUID 0004000\n#define S_ISGID 0002000\n#define S_ISVTX 0001000\n"
   "#define S_IRWXU 00700\n#define S_IRUSR 00400\n#define S_IWUSR 00200\n#define S_IXUSR 00100\n"
   "#define S_IRWXG 00070\n#define S_IRGRP 00040\n#define S_IWGRP 00020\n#define S_IXGRP 00010\n"
   "#define S_IRWXO 00007\n#define S_IROTH 00004\n#define S_IWOTH 00002\n#define S_IXOTH 00001\n"
   "#define S_ISREG(m) (((m) & S_IFMT) == S_IFREG)\n#define S_ISDIR(m) (((m) & S_IFMT) == S_IFDIR)\n#define S_ISCHR(m) (((m) & S_IFMT) == S_IFCHR)\n"
   "#define S_ISBLK(m) (((m) & S_IFMT) == S_IFBLK)\n#define S_ISFIFO(m) (((m) & S_IFMT) == S_IFIFO)\n#define S_ISLNK(m) (((m) & S_IFMT) == S_IFLNK)\n#define S_ISSOCK(m) (((m) & S_IFMT) == S_IFSOCK)\n"
   "int stat(const char *path, struct stat *buf);\nint fstat(int fd, struct stat *buf);\nint lstat(const char *path, struct stat *buf);\n"
   "int chmod(const char *path, mode_t mode);\nint fchmod(int fd, mode_t mode);\nint mkdir(const char *path, mode_t mode);\nmode_t umask(mode_t mask);\n#endif\n"))

(define (make-default-cpp-context . maybe-include-paths)
  (let* ((inc-paths (if (pair? maybe-include-paths)
                        (map %cpp-normalize-path (car maybe-include-paths))
                        '()))
         (ctx (make-cpp-context inc-paths
                                (append *cpp-builtin-system-include-paths* '())
                                '() '() '()
                                0 *cpp-max-include-depth*
                                0 *cpp-max-expansion-steps*
                                '() '() (make-vector 128 '())
                                '())))
    (for-each
     (lambda (pair) (cpp-register-virtual-file! ctx (car pair) (cdr pair)))
     (list (cons "/__proteus_builtin__/stdarg.h"    *c99-builtin-stdarg-h*)
           (cons "/__proteus_builtin__/setjmp.h"    *c99-builtin-setjmp-h*)
           (cons "/__proteus_builtin__/math.h"      *c99-builtin-math-h*)
           (cons "/__proteus_builtin__/stddef.h"    *c99-builtin-stddef-h*)
           (cons "/__proteus_builtin__/stdint.h"    *c99-builtin-stdint-h*)
           (cons "/__proteus_builtin__/stdbool.h"   *c99-builtin-stdbool-h*)
           (cons "/__proteus_builtin__/limits.h"    *c99-builtin-limits-h*)
           (cons "/__proteus_builtin__/float.h"     *c99-builtin-float-h*)
           (cons "/__proteus_builtin__/assert.h"    *c99-builtin-assert-h*)
           (cons "/__proteus_builtin__/errno.h"     *c99-builtin-errno-h*)
           (cons "/__proteus_builtin__/ctype.h"     *c99-builtin-ctype-h*)
           (cons "/__proteus_builtin__/string.h"    *c99-builtin-string-h*)
           (cons "/__proteus_builtin__/stdio.h"     *c99-builtin-stdio-h*)
           (cons "/__proteus_builtin__/stdlib.h"    *c99-builtin-stdlib-h*)
           (cons "/__proteus_builtin__/time.h"      *c99-builtin-time-h*)
           (cons "/__proteus_builtin__/locale.h"    *c99-builtin-locale-h*)
           (cons "/__proteus_builtin__/signal.h"    *c99-builtin-signal-h*)
           (cons "/__proteus_builtin__/unistd.h"    *c99-builtin-unistd-h*)
           (cons "/__proteus_builtin__/sys/types.h" *c99-builtin-sys-types-h*)
           (cons "/__proteus_builtin__/sys/wait.h"  *c99-builtin-sys-wait-h*)
           (cons "/__proteus_builtin__/sys/stat.h"  *c99-builtin-sys-stat-h*)
           (cons "/__proteus_builtin__/dlfcn.h"     *c99-builtin-dlfcn-h*)
           (cons "/__proteus_builtin__/alloca.h"      *c99-builtin-alloca-h*)
           (cons "/__proteus_builtin__/stdatomic.h"   *c99-builtin-stdatomic-h*)
           (cons "/__proteus_builtin__/stdalign.h"    *c99-builtin-stdalign-h*)
           (cons "/__proteus_builtin__/stdnoreturn.h" *c99-builtin-stdnoreturn-h*)))
    (%cpp-register-builtin!
     ctx '__FILE__
     (lambda (cur-ctx call-tok)
       (let* ((sp (c-token-span call-tok))
              (f  (cpp-apply-file-prefix-map cur-ctx (span-file sp)))
              (lex (string-append "\"" (%cpp-escape-c-string f) "\"")))
         (make-c-token 'string-lit lex f sp
                       (c-token-at-bol? call-tok)
                       (c-token-has-leading-space? call-tok)
                       (cons '__FILE__ (c-token-hide-set call-tok))))))
    (%cpp-register-builtin!
     ctx '__LINE__
     (lambda (cur-ctx call-tok)
       (let* ((sp (c-token-span call-tok))
              (ln (span-start-line sp))
              (lex (number->string ln)))
         (make-c-token 'int-lit lex ln sp
                       (c-token-at-bol? call-tok)
                       (c-token-has-leading-space? call-tok)
                       (cons '__LINE__ (c-token-hide-set call-tok))))))
    (%cpp-register-builtin!
     ctx '__DATE__
     (lambda (cur-ctx call-tok)
       (let* ((sp (c-token-span call-tok))
              (dt (car (%cpp-epoch->date-time-strings (%cpp-deterministic-epoch))))
              (lex (string-append "\"" dt "\"")))
         (make-c-token 'string-lit lex dt sp
                       (c-token-at-bol? call-tok)
                       (c-token-has-leading-space? call-tok)
                       (cons '__DATE__ (c-token-hide-set call-tok))))))
    (%cpp-register-builtin!
     ctx '__TIME__
     (lambda (cur-ctx call-tok)
       (let* ((sp (c-token-span call-tok))
              (tm (cdr (%cpp-epoch->date-time-strings (%cpp-deterministic-epoch))))
              (lex (string-append "\"" tm "\"")))
         (make-c-token 'string-lit lex tm sp
                       (c-token-at-bol? call-tok)
                       (c-token-has-leading-space? call-tok)
                       (cons '__TIME__ (c-token-hide-set call-tok))))))
    (cpp-define-string! ctx "__STDC__" "1")
    (cpp-define-string! ctx "__STDC_HOSTED__" "1")
    (cpp-define-string! ctx "__STDC_VERSION__" "199901L")
    (cpp-define-string! ctx "__ATOMIC_RELAXED" "0")
    (cpp-define-string! ctx "__ATOMIC_CONSUME" "1")
    (cpp-define-string! ctx "__ATOMIC_ACQUIRE" "2")
    (cpp-define-string! ctx "__ATOMIC_RELEASE" "3")
    (cpp-define-string! ctx "__ATOMIC_ACQ_REL" "4")
    (cpp-define-string! ctx "__ATOMIC_SEQ_CST" "5")
    (cpp-define-string! ctx "__linux__" "1")
    (cpp-define-string! ctx "__unix__" "1")
    (cpp-define-string! ctx "__ELF__" "1")
    (cpp-define-string! ctx "__x86_64__" "1")
    (cpp-define-string! ctx "__x86_64" "1")
    (cpp-define-string! ctx "__amd64__" "1")
    (cpp-define-string! ctx "__amd64" "1")
    (cpp-define-string! ctx "__LP64__" "1")
    (cpp-define-string! ctx "__BYTE_ORDER__" "1234")
    (cpp-define-string! ctx "__ORDER_LITTLE_ENDIAN__" "1234")
    (cpp-define-string! ctx "__ORDER_BIG_ENDIAN__" "4321")
    (cpp-define-string! ctx "__SIZEOF_POINTER__" "8")
    (cpp-define-string! ctx "__SIZEOF_LONG__" "8")
    (cpp-define-string! ctx "__SIZEOF_INT__" "4")
    (cpp-define-string! ctx "__SIZEOF_SHORT__" "2")
    (cpp-define-string! ctx "__SIZEOF_SIZE_T__" "8")
    (cpp-define-string! ctx "__SIZEOF_LONG_LONG__" "8")
    (cpp-define-string! ctx "__SIZEOF_LONG_DOUBLE__" "16")
    (cpp-define-string! ctx "__SIZE_TYPE__" "long unsigned int")
    (cpp-define-string! ctx "__PTRDIFF_TYPE__" "long int")
    (cpp-define-string! ctx "__WCHAR_TYPE__" "int")
    (cpp-define-string! ctx "__WINT_TYPE__" "unsigned int")
    (cpp-define-string! ctx "__INTMAX_TYPE__" "long int")
    (cpp-define-string! ctx "__UINTMAX_TYPE__" "long unsigned int")
    (cpp-define-string! ctx "__INTPTR_TYPE__" "long int")
    (cpp-define-string! ctx "__UINTPTR_TYPE__" "long unsigned int")
    (cpp-define-string! ctx "__INT8_TYPE__" "signed char")
    (cpp-define-string! ctx "__INT16_TYPE__" "short int")
    (cpp-define-string! ctx "__INT32_TYPE__" "int")
    (cpp-define-string! ctx "__INT64_TYPE__" "long int")
    (cpp-define-string! ctx "__UINT8_TYPE__" "unsigned char")
    (cpp-define-string! ctx "__UINT16_TYPE__" "short unsigned int")
    (cpp-define-string! ctx "__UINT32_TYPE__" "unsigned int")
    (cpp-define-string! ctx "__UINT64_TYPE__" "long unsigned int")
    (cpp-define-string! ctx "__FLT_EVAL_METHOD__" "0")
    (cpp-define-string! ctx "__LONG_MAX__" "9223372036854775807L")
    (cpp-define-string! ctx "__INT_MAX__" "2147483647")
    (cpp-define-string! ctx "__SHRT_MAX__" "32767")
    (cpp-define-string! ctx "__CHAR_BIT__" "8")
    (cpp-define-string! ctx "__DBL_MANT_DIG__" "53")
    (cpp-define-string! ctx "__FLT_MANT_DIG__" "24")
    (cpp-define-string! ctx "__LDBL_MANT_DIG__" "64")
    (cpp-define-string! ctx "__LDBL_DIG__" "18")
    (cpp-define-string! ctx "__LDBL_MIN_EXP__" "(-16381)")
    (cpp-define-string! ctx "__LDBL_MAX_EXP__" "16384")
    (cpp-define-string! ctx "__LDBL_MIN_10_EXP__" "(-4931)")
    (cpp-define-string! ctx "__LDBL_MAX_10_EXP__" "4932")
    (for-each
     (lambda (qsym)
       (%cpp-register-builtin!
        ctx qsym
        (lambda (cur-ctx call-tok)
          (make-c-token 'ident (symbol->string qsym) qsym
                        (c-token-span call-tok)
                        (c-token-at-bol? call-tok)
                        (c-token-has-leading-space? call-tok)
                        (cons qsym (c-token-hide-set call-tok))))))
     '(__has_builtin __has_attribute __has_feature __has_extension))
    ;; Predefine glibc redirection macros (sys/cdefs.h only enables them when __GNUC__ >= 2)
    (cpp-define-object! ctx '__USER_LABEL_PREFIX__ '())
    (let ((def-fn (lambda (name params body-str)
                    (cpp-define-function!
                     ctx name params #f
                     (%cpp-strip-eof (c-tokenize-string body-str "<builtin>")) #f))))
      (def-fn '__ASMNAME '(cname) "__ASMNAME2 (__USER_LABEL_PREFIX__, cname)")
      (def-fn '__ASMNAME2 '(prefix cname) "__STRING (prefix) cname")
      (def-fn '__REDIRECT '(name proto alias) "name proto __asm__ (__ASMNAME (#alias))")
      (def-fn '__REDIRECT_NTH '(name proto alias) "name proto __asm__ (__ASMNAME (#alias))")
      (def-fn '__REDIRECT_NTHNL '(name proto alias) "name proto __asm__ (__ASMNAME (#alias))"))
    ctx))

(define (cpp-set-c-std! ctx std-sym)
  (cond
    ((memq std-sym '(c11 gnu11))
     (cpp-define-string! ctx "__STDC_VERSION__" "201112L")
     (cpp-undef! ctx '__STDC_NO_THREADS__))
    ((memq std-sym '(c89 gnu89))
     (cpp-undef! ctx '__STDC_VERSION__)
     (cpp-undef! ctx '__STDC_NO_THREADS__))
    (else
     (cpp-define-string! ctx "__STDC_VERSION__" "199901L")
     (cpp-undef! ctx '__STDC_NO_THREADS__)))
  ctx)

(define *cpp-supported-builtins*
  '(__builtin_expect __builtin_alloca
    __builtin_frame_address __builtin_return_address
    __builtin_offsetof
    __builtin_va_start __builtin_va_end __builtin_va_copy __builtin_va_arg
    __builtin_clz __builtin_clzl __builtin_clzll
    __builtin_ctz __builtin_ctzl __builtin_ctzll
    __builtin_popcount __builtin_popcountl __builtin_popcountll
    __builtin_bswap16 __builtin_bswap32 __builtin_bswap64
    __builtin_unreachable __builtin_constant_p __builtin_types_compatible_p
    __builtin_add_overflow __builtin_sub_overflow __builtin_mul_overflow
    __atomic_load_n __atomic_load __atomic_store_n __atomic_store
    __atomic_exchange_n __atomic_exchange
    __atomic_compare_exchange_n __atomic_compare_exchange
    __atomic_fetch_add __atomic_fetch_sub __atomic_fetch_or __atomic_fetch_and __atomic_fetch_xor
    __atomic_add_fetch __atomic_sub_fetch __atomic_or_fetch __atomic_and_fetch __atomic_xor_fetch
    __atomic_thread_fence __atomic_signal_fence
    __atomic_test_and_set __atomic_clear
    __sync_synchronize
    __sync_fetch_and_add __sync_fetch_and_sub __sync_fetch_and_or __sync_fetch_and_and __sync_fetch_and_xor
    __sync_add_and_fetch __sync_sub_and_fetch __sync_or_and_fetch __sync_and_and_fetch __sync_xor_and_fetch
    __sync_bool_compare_and_swap __sync_val_compare_and_swap
    __sync_lock_test_and_set __sync_lock_release))

(define *cpp-supported-attributes*
  '(aligned packed noreturn weak alias unused used
    always_inline noinline format visibility deprecated fallthrough
    constructor destructor section cold hot pure const malloc
    nonnull returns_nonnull warn_unused_result may_alias
    transparent_union cleanup mode))

(define *cpp-supported-features*
  '(c_static_assert c_alignas c_alignof c_generic_selections c_atomic c_thread_local))

(define (%cpp-strip-attr-sym sym)
  (let* ((s (symbol->string sym))
         (n (string-length s)))
    (if (and (>= n 5)
             (char=? (string-ref s 0) #\_) (char=? (string-ref s 1) #\_)
             (char=? (string-ref s (- n 2)) #\_) (char=? (string-ref s (- n 1)) #\_))
        (string->symbol (substring s 2 (- n 2)))
        sym)))

(define (%cpp-eval-feature-query op-sym arg-sym)
  (case op-sym
    ((__has_builtin)
     (if (memq arg-sym *cpp-supported-builtins*) 1 0))
    ((__has_attribute)
     (if (memq (%cpp-strip-attr-sym arg-sym) *cpp-supported-attributes*) 1 0))
    ((__has_feature __has_extension)
     (if (memq arg-sym *cpp-supported-features*) 1 0))
    (else 0)))

(define (%cpp-resolve-feature-queries ctx toks final?)
  (let loop ((rest toks) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let ((t (car rest)))
          (if (and (%cpp-ident-token? t)
                   (memq (c-token-value t) '(__has_builtin __has_attribute __has_feature __has_extension)))
              (let ((op-sym (c-token-value t))
                    (tail (cdr rest)))
                (cond
                  ((and (pair? tail) (c-token-is-punct? (car tail) "(")
                        (pair? (cdr tail)) (%cpp-ident-token? (cadr tail))
                        (pair? (cddr tail)) (c-token-is-punct? (caddr tail) ")"))
                   (let ((arg-sym (c-token-value (cadr tail))))
                     (if (and (not final?) (cpp-lookup-macro ctx arg-sym))
                         (loop (cdddr tail)
                               (cons (caddr tail)
                                     (cons (cadr tail)
                                           (cons (car tail)
                                                 (cons t acc)))))
                         (let* ((val (%cpp-eval-feature-query op-sym arg-sym))
                                (itok (make-c-token 'int-lit (number->string val) val
                                                    (c-token-span t) #f #t '())))
                           (loop (cdddr tail) (cons itok acc))))))
                  (final?
                   (%cpp-raise-error "C99-CPP-004" (c-token-span t)
                                     (string-append "Invalid syntax for '"
                                                    (symbol->string op-sym)
                                                    "' operator in #if")))
                  (else
                   (loop tail (cons t acc)))))
              (loop (cdr rest) (cons t acc)))))))

;;; -----------------------------------------------------------------------
;;; 4. Dave Prosser Blue-Painted (hide-set) Expander (#, ##, __VA_ARGS__)
;;; -----------------------------------------------------------------------

(define (%cpp-ident-token? tok)
  (let ((k (c-token-kind tok)))
    (or (eq? k 'ident) (eq? k 'keyword))))

(define (%hide-set-contains? hs sym)
  (if (memq sym hs) #t #f))

(define (%hide-set-add hs sym)
  (if (memq sym hs) hs (cons sym hs)))

(define (%hide-set-union hs1 hs2)
  (let loop ((xs hs1) (acc hs2))
    (if (null? xs)
        acc
        (if (memq (car xs) acc)
            (loop (cdr xs) acc)
            (loop (cdr xs) (cons (car xs) acc))))))

(define (%hide-set-intersection hs1 hs2)
  (let loop ((xs hs1) (acc '()))
    (if (null? xs)
        (reverse acc)
        (if (memq (car xs) hs2)
            (loop (cdr xs) (cons (car xs) acc))
            (loop (cdr xs) acc)))))

(define (%tokens-add-hide-set toks hs)
  (if (null? hs)
      toks
      (map (lambda (t)
             (c-token-clone-with-hide-set t (%hide-set-union (c-token-hide-set t) hs)))
           toks)))

(define (%cpp-inherit-leading-flags toks call-tok)
  (if (null? toks)
      toks
      (let ((first (car toks)))
        (cons (make-c-token (c-token-kind first)
                            (c-token-lexeme first)
                            (c-token-value first)
                            (c-token-span first)
                            (c-token-at-bol? call-tok)
                            (c-token-has-leading-space? call-tok)
                            (c-token-hide-set first))
              (cdr toks)))))

(define (%cpp-escape-string-for-stringify str)
  (let ((n (string-length str)))
    (let loop ((i 0) (parts '()))
      (if (>= i n)
          (apply string-append (reverse parts))
          (let ((ch (string-ref str i)))
            (cond
              ((char=? ch #\\) (loop (+ i 1) (cons "\\\\" parts)))
              ((char=? ch #\") (loop (+ i 1) (cons "\\\"" parts)))
              (else (loop (+ i 1) (cons (string ch) parts)))))))))

(define (%cpp-stringify-tokens arg-toks call-span call-tok)
  (let* ((raw-str
          (let loop ((xs arg-toks) (first? #t) (parts '()))
            (if (null? xs)
                (apply string-append (reverse parts))
                (let* ((t (car xs))
                       (need-sp? (and (not first?)
                                      (or (c-token-has-leading-space? t)
                                          (c-token-at-bol? t))))
                       (lex (c-token-lexeme t))
                       (parts2 (if need-sp? (cons " " parts) parts)))
                  (loop (cdr xs) #f (cons lex parts2))))))
         (lit-lex (string-append "\"" (%cpp-escape-string-for-stringify raw-str) "\"")))
    (make-c-token 'string-lit lit-lex raw-str call-span
                  (c-token-at-bol? call-tok)
                  (c-token-has-leading-space? call-tok)
                  '())))

(define (%cpp-paste-two-tokens tok1 tok2 call-span)
  (let* ((pasted-str (string-append (c-token-lexeme tok1) (c-token-lexeme tok2)))
         (fname (if (source-span? call-span) (span-file call-span) "<cpp-paste>"))
         (relexed
          (guard (ex (else
                      (%cpp-raise-error "C99-CPP-005" call-span
                                        (string-append "Invalid token pasting result: '" pasted-str "'"))))
            (%cpp-strip-eof (c-tokenize-string pasted-str fname)))))
    (if (not (= (length relexed) 1))
        (%cpp-raise-error "C99-CPP-005" call-span
                          (string-append "Token pasting '##' did not form a single valid token: '" pasted-str "'"))
        (let* ((res (car relexed))
               (hs (%hide-set-union (c-token-hide-set tok1) (c-token-hide-set tok2))))
          (make-c-token (c-token-kind res)
                        (c-token-lexeme res)
                        (c-token-value res)
                        call-span
                        (c-token-at-bol? tok1)
                        (c-token-has-leading-space? tok1)
                        hs)))))

;;; Paste items list where items are either <c-token>, '(%cpp-paste span), or '(%cpp-empty)
(define (%cpp-reduce-pastes items)
  (let loop ((rest items) (out '()))
    (if (null? rest)
        (reverse out)
        (let ((cur (car rest)))
          (if (and (pair? cur) (eq? (car cur) '%cpp-paste))
              (let ((sp (cadr cur)))
                (cond
                  ((null? out)
                   (%cpp-raise-error "C99-CPP-005" sp "'##' cannot appear at beginning of macro expansion"))
                  ((null? (cdr rest))
                   (%cpp-raise-error "C99-CPP-005" sp "'##' cannot appear at end of macro expansion"))
                  (else
                   (let ((lhs (car out))
                         (rhs (cadr rest)))
                     (cond
                       ;; Empty marker handling
                       ((and (pair? lhs) (eq? (car lhs) '%cpp-empty)
                             (pair? rhs) (eq? (car rhs) '%cpp-empty))
                        (loop (cddr rest) out))
                       ((and (pair? lhs) (eq? (car lhs) '%cpp-empty))
                        (loop (cddr rest) (cons rhs (cdr out))))
                       ((and (pair? rhs) (eq? (car rhs) '%cpp-empty))
                        (loop (cddr rest) out))
                       (else
                        (let ((merged (%cpp-paste-two-tokens lhs rhs sp)))
                          (loop (cddr rest) (cons merged (cdr out))))))))))
              (if (and (pair? cur) (eq? (car cur) '%cpp-empty))
                  (let ((next-is-paste? (and (pair? (cdr rest))
                                             (pair? (cadr rest))
                                             (eq? (caadr rest) '%cpp-paste))))
                    (if next-is-paste?
                        (loop (cdr rest) (cons cur out))
                        (loop (cdr rest) out)))
                  (loop (cdr rest) (cons cur out))))))))

(define (%cpp-is-paste-op? tok)
  (c-token-is-punct? tok "##"))

(define (%cpp-subst-body-painted ctx body call-tok raw-env add-hs)
  (let ((call-span (c-token-span call-tok))
        (expanded-cache-box (cons '() '())))
    (define (get-expanded sym raw-toks)
      (let ((slot (assq sym (car expanded-cache-box))))
        (if slot
            (cdr slot)
            (let ((exp (%cpp-expand-stream ctx raw-toks)))
              (set-car! expanded-cache-box (cons (cons sym exp) (car expanded-cache-box)))
              exp))))
    (define (paint-tok t first? inherit-bol? inherit-sp?)
      (let ((hs (if (null? add-hs)
                    (c-token-hide-set t)
                    (%hide-set-union (c-token-hide-set t) add-hs))))
        (make-c-token (c-token-kind t)
                      (c-token-lexeme t)
                      (c-token-value t)
                      call-span
                      (if first? inherit-bol? (c-token-at-bol? t))
                      (if first? inherit-sp? (c-token-has-leading-space? t))
                      hs)))
    (let ((raw-items
           (let loop ((rest body) (prev-paste? #f) (items '()))
             (if (null? rest)
                 (reverse items)
                 (let ((tok (car rest))
                       (tail (cdr rest)))
                   (cond
                     ;; Special extension: , ## __VA_ARGS__ (or GNU named variadic arg)
                     ((and (c-token-is-punct? tok ",")
                           (>= (length rest) 3)
                           (%cpp-is-paste-op? (cadr rest))
                           (%cpp-ident-token? (caddr rest))
                           (assq (c-token-value (caddr rest)) raw-env)
                           (let ((va-nm (c-token-value (caddr rest))))
                             (or (eq? va-nm '__VA_ARGS__)
                                 (and (assq '__proteus_va_name__ raw-env)
                                      (eq? va-nm (cdr (assq '__proteus_va_name__ raw-env)))))))
                      => (lambda (ok)
                           (let* ((va-nm (c-token-value (caddr rest)))
                                  (va-slot (assq va-nm raw-env))
                                  (va-raw (cdr va-slot)))
                             (if (null? va-raw)
                                 (loop (cdddr rest) #f items)
                                 (let* ((va-exp (get-expanded va-nm va-raw))
                                        (items1 (cons tok items))
                                        (items2 (let append-rev ((xs va-exp) (acc items1))
                                                  (if (null? xs)
                                                      acc
                                                      (append-rev (cdr xs) (cons (car xs) acc))))))
                                   (loop (cdddr rest) #f items2))))))

                     ;; Stringification: #param
                     ((and (c-token-is-punct? tok "#")
                           (pair? tail)
                           (%cpp-ident-token? (car tail))
                           (assq (c-token-value (car tail)) raw-env))
                      => (lambda (p-slot)
                           (let ((s-tok (%cpp-stringify-tokens (cdr p-slot) call-span call-tok)))
                             (loop (cdr tail) #f (cons s-tok items)))))

                     ;; Token paste operator ##
                     ((%cpp-is-paste-op? tok)
                      (if (or (null? items) (null? tail))
                          (%cpp-raise-error "C99-CPP-005" call-span
                                            "Misplaced '##' operator in macro body")
                          (loop tail #t (cons (list '%cpp-paste call-span) items))))

                     ;; Parameter reference
                     ((and (%cpp-ident-token? tok)
                           (assq (c-token-value tok) raw-env))
                      => (lambda (p-slot)
                           (let* ((psym (car p-slot))
                                  (raw-arg (cdr p-slot))
                                  (next-paste? (and (pair? tail) (%cpp-is-paste-op? (car tail))))
                                  (arg-raw (if (or prev-paste? next-paste?)
                                               raw-arg
                                               (%cpp-inherit-leading-flags (get-expanded psym raw-arg) tok))))
                             (if (null? arg-raw)
                                 (if (or prev-paste? next-paste?)
                                     (loop tail #f (cons (list '%cpp-empty) items))
                                     (loop tail #f items))
                                 (let ((items2
                                        (let append-rev ((xs arg-raw) (acc items))
                                          (if (null? xs)
                                              acc
                                              (append-rev (cdr xs) (cons (car xs) acc))))))
                                   (loop tail #f items2))))))

                     ;; Normal body token (reuse token object; paint once after paste reduction)
                     (else
                      (loop tail #f (cons tok items)))))))))
      (let* ((reduced (%cpp-reduce-pastes raw-items))
             (bol? (c-token-at-bol? call-tok))
             (sp? (c-token-has-leading-space? call-tok)))
        (let ploop ((xs reduced) (first? #t) (acc '()))
          (if (null? xs)
              (reverse acc)
              (ploop (cdr xs) #f (cons (paint-tok (car xs) first? bol? sp?) acc))))))))

(define (%cpp-subst-body ctx body call-tok raw-env)
  (%cpp-subst-body-painted ctx body call-tok raw-env '()))

(define (%cpp-collect-macro-args ctx tokens-after-lparen macro-name call-span)
  (let loop ((rest tokens-after-lparen) (depth 0) (curr '()) (args '()))
    (cond
      ((null? rest)
       (%cpp-raise-error "C99-CPP-005" call-span
                         (string-append "Unterminated argument list in macro invocation: "
                                        (symbol->string macro-name))))
      (else
       (let ((t (car rest)))
         (cond
           ((eq? (c-token-kind t) 'eof)
            (%cpp-raise-error "C99-CPP-005" call-span
                              (string-append "Reached EOF inside argument list of macro: "
                                             (symbol->string macro-name))))
           ((and (= depth 0) (c-token-is-punct? t ")"))
            (let ((raw-args (if (and (null? args) (null? curr))
                                '()
                                (reverse (cons (reverse curr) args)))))
              (list raw-args t (cdr rest))))
           ((c-token-is-punct? t "(")
            (loop (cdr rest) (+ depth 1) (cons t curr) args))
           ((c-token-is-punct? t ")")
            (loop (cdr rest) (- depth 1) (cons t curr) args))
           ((and (= depth 0) (c-token-is-punct? t ","))
            (loop (cdr rest) depth '() (cons (reverse curr) args)))
           (else
            (loop (cdr rest) depth (cons t curr) args))))))))

(define (%cpp-bind-macro-params params variadic? raw-args macro-name call-span)
  (let* ((param-cnt (length params))
         (norm-args (if (and (null? raw-args)
                             (or (= param-cnt 1) (and (= param-cnt 0) variadic?)))
                        '(())
                        raw-args))
         (arg-cnt (length norm-args))
         (va-sym (if (symbol? variadic?) variadic? '__VA_ARGS__)))
    (if variadic?
        (if (< arg-cnt param-cnt)
            (%cpp-raise-error "C99-CPP-005" call-span
                              (string-append "Too few arguments in call to variadic macro "
                                             (symbol->string macro-name)))
            (let loop ((ps params) (as norm-args) (env '()))
              (if (null? ps)
                  ;; Join remaining variadic args with synthetic comma tokens
                  (let ((va-toks
                         (let join-va ((va-list as) (first? #t) (acc '()))
                           (if (null? va-list)
                               (reverse acc)
                               (let* ((acc1 (if first?
                                                acc
                                                (cons (make-c-token 'punct "," "," call-span #f #f '())
                                                      acc)))
                                      (acc2 (let rev-push ((ts (car va-list)) (a acc1))
                                              (if (null? ts) a (rev-push (cdr ts) (cons (car ts) a))))))
                                 (join-va (cdr va-list) #f acc2))))))
                    (if (symbol? variadic?)
                        (cons (cons va-sym va-toks) (cons (cons '__proteus_va_name__ va-sym) env))
                        (cons (cons va-sym va-toks) env)))
                  (loop (cdr ps) (cdr as) (cons (cons (car ps) (car as)) env)))))
        (if (not (= arg-cnt param-cnt))
            (%cpp-raise-error "C99-CPP-005" call-span
                              (string-append "Macro " (symbol->string macro-name)
                                             " expected " (number->string param-cnt)
                                             " arguments, got " (number->string arg-cnt)))
            (let loop ((ps params) (as norm-args) (env '()))
              (if (null? ps)
                  env
                  (loop (cdr ps) (cdr as) (cons (cons (car ps) (car as)) env))))))))

(define (%cpp-inc-expansion-step! ctx call-span)
  (let ((next-step (+ (cpp-ctx-expansion-steps ctx) 1)))
    (if (> next-step (cpp-ctx-max-expansion-steps ctx))
        (%cpp-raise-error "C99-CPP-005" call-span
                          "Maximum preprocessor macro expansion steps exceeded")
        (cpp-ctx-expansion-steps-set! ctx next-step))))

(define (%cpp-expand-stream ctx tokens)
  (let loop ((rest tokens) (out '()))
    (if (null? rest)
        (reverse out)
        (let ((tok (car rest))
              (tail (cdr rest)))
          (if (not (%cpp-ident-token? tok))
              (loop tail (cons tok out))
              (let* ((sym (c-token-value tok))
                     (mac (cpp-lookup-macro ctx sym)))
                (cond
                  ((or (not mac) (%hide-set-contains? (c-token-hide-set tok) sym))
                   (loop tail (cons tok out)))
                  ((cpp-macro-builtin-proc mac)
                   => (lambda (bproc)
                        (%cpp-inc-expansion-step! ctx (c-token-span tok))
                        (loop tail (cons (bproc ctx tok) out))))
                  ((not (cpp-macro-function-like? mac))
                   (%cpp-inc-expansion-step! ctx (c-token-span tok))
                   (let* ((body (cpp-macro-body mac))
                          (new-hs (%hide-set-add (c-token-hide-set tok) sym)))
                     (if (and (pair? body)
                              (null? (cdr body))
                              (let ((bt (car body)))
                                (not (or (c-token-is-punct? bt "##")
                                         (c-token-is-punct? bt "#")))))
                         (let* ((bt (car body))
                                (nt (make-c-token (c-token-kind bt)
                                                  (c-token-lexeme bt)
                                                  (c-token-value bt)
                                                  (c-token-span tok)
                                                  (c-token-at-bol? tok)
                                                  (c-token-has-leading-space? tok)
                                                  (%hide-set-union (c-token-hide-set bt) new-hs))))
                           (loop (cons nt tail) out))
                         (let ((painted (%cpp-subst-body-painted ctx body tok '() new-hs)))
                           (loop (append painted tail) out)))))
                  (else
                   ;; Function-like macro: only expand if followed by '(' (skipping non-eof)
                   (if (and (pair? tail) (c-token-is-punct? (car tail) "("))
                       (begin
                         (%cpp-inc-expansion-step! ctx (c-token-span tok))
                         (let* ((call-info (%cpp-collect-macro-args
                                            ctx (cdr tail) sym (c-token-span tok)))
                                (raw-args   (car call-info))
                                (rparen-tok (cadr call-info))
                                (after-call (caddr call-info))
                                (raw-env (%cpp-bind-macro-params
                                          (cpp-macro-params mac)
                                          (cpp-macro-variadic? mac)
                                          raw-args sym (c-token-span tok)))
                                (call-hs (%hide-set-add
                                          (%hide-set-intersection
                                           (c-token-hide-set tok)
                                           (c-token-hide-set rparen-tok))
                                          sym))
                                (painted (%cpp-subst-body-painted ctx (cpp-macro-body mac) tok raw-env call-hs)))
                           (loop (append painted after-call) out)))
                       (loop tail (cons tok out)))))))))))

;;; -----------------------------------------------------------------------
;;; 5. #if / #elif Constant Integer Expression Evaluator (CTFE #825 / 64-bit #832)
;;; -----------------------------------------------------------------------

(define (%cpp-resolve-defined ctx toks)
  (let loop ((rest toks) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let ((t (car rest)))
          (if (and (%cpp-ident-token? t) (eq? (c-token-value t) 'defined))
              (let ((tail (cdr rest)))
                (cond
                  ((and (pair? tail) (c-token-is-punct? (car tail) "(")
                        (pair? (cdr tail)) (%cpp-ident-token? (cadr tail))
                        (pair? (cddr tail)) (c-token-is-punct? (caddr tail) ")"))
                   (let* ((sym (c-token-value (cadr tail)))
                          (val (if (cpp-lookup-macro ctx sym) 1 0))
                          (itok (make-c-token 'int-lit (number->string val) val
                                              (c-token-span t) #f #t '())))
                     (loop (cdddr tail) (cons itok acc))))
                  ((and (pair? tail) (%cpp-ident-token? (car tail)))
                   (let* ((sym (c-token-value (car tail)))
                          (val (if (cpp-lookup-macro ctx sym) 1 0))
                          (itok (make-c-token 'int-lit (number->string val) val
                                              (c-token-span t) #f #t '())))
                     (loop (cdr tail) (cons itok acc))))
                  (else
                   (%cpp-raise-error "C99-CPP-004" (c-token-span t)
                                     "Invalid syntax for 'defined' operator in #if"))))
              (loop (cdr rest) (cons t acc)))))))

(define (%cpp-replace-unknown-idents-with-zero toks)
  (map (lambda (t)
         (if (%cpp-ident-token? t)
             (make-c-token 'int-lit "0" 0 (c-token-span t)
                           (c-token-at-bol? t) (c-token-has-leading-space? t) '())
             t))
       toks))

(define (%cpp-expr-primary toks eval? dir-span)
  (if (null? toks)
      (%cpp-raise-error "C99-CPP-004" dir-span "Unexpected end of #if constant expression")
      (let ((t (car toks))
            (k (c-token-kind (car toks))))
        (cond
          ((or (eq? k 'int-lit) (eq? k 'char-lit))
           (cons (c-token-value t) (cdr toks)))
          ((c-token-is-punct? t "(")
           (let* ((inner (%cpp-expr-ternary (cdr toks) eval? dir-span))
                  (val (car inner))
                  (rest (cdr inner)))
             (if (and (pair? rest) (c-token-is-punct? (car rest) ")"))
                 (cons val (cdr rest))
                 (%cpp-raise-error "C99-CPP-004" (c-token-span t)
                                   "Missing closing ')' in #if constant expression"))))
          (else
           (%cpp-raise-error "C99-CPP-004" (c-token-span t)
                             (string-append "Unexpected token in #if constant expression: "
                                            (c-token-lexeme t))))))))

(define (%cpp-expr-unary toks eval? dir-span)
  (if (null? toks)
      (%cpp-raise-error "C99-CPP-004" dir-span "Unexpected end of unary expression in #if")
      (let ((t (car toks)))
        (cond
          ((c-token-is-punct? t "+") (%cpp-expr-unary (cdr toks) eval? dir-span))
          ((c-token-is-punct? t "-")
           (let ((r (%cpp-expr-unary (cdr toks) eval? dir-span)))
             (cons (- 0 (car r)) (cdr r))))
          ((c-token-is-punct? t "~")
           (let ((r (%cpp-expr-unary (cdr toks) eval? dir-span)))
             (cons (ctfe-bitwise-not (car r)) (cdr r))))
          ((c-token-is-punct? t "!")
           (let ((r (%cpp-expr-unary (cdr toks) eval? dir-span)))
             (cons (if (= (car r) 0) 1 0) (cdr r))))
          (else
           (%cpp-expr-primary toks eval? dir-span))))))

(define (%cpp-expr-mul toks eval? dir-span)
  (let loop ((res (%cpp-expr-unary toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (cond
        ((and (pair? rest) (c-token-is-punct? (car rest) "*"))
         (let ((rhs (%cpp-expr-unary (cdr rest) eval? dir-span)))
           (loop (cons (if eval? (* lhs (car rhs)) 0) (cdr rhs)))))
        ((and (pair? rest)
              (or (c-token-is-punct? (car rest) "/")
                  (c-token-is-punct? (car rest) "%")))
         (let* ((op-tok (car rest))
                (is-div? (c-token-is-punct? op-tok "/"))
                (rhs (%cpp-expr-unary (cdr rest) eval? dir-span))
                (rval (car rhs)))
           (if eval?
               (if (= rval 0)
                   (%cpp-raise-error "C99-CPP-004" (c-token-span op-tok)
                                     "Division or modulo by zero in #if constant expression")
                   (loop (cons (if is-div? (quotient lhs rval) (remainder lhs rval))
                               (cdr rhs))))
               (loop (cons 0 (cdr rhs))))))
        (else res)))))

(define (%cpp-expr-add toks eval? dir-span)
  (let loop ((res (%cpp-expr-mul toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (cond
        ((and (pair? rest) (c-token-is-punct? (car rest) "+"))
         (let ((rhs (%cpp-expr-mul (cdr rest) eval? dir-span)))
           (loop (cons (if eval? (+ lhs (car rhs)) 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) "-"))
         (let ((rhs (%cpp-expr-mul (cdr rest) eval? dir-span)))
           (loop (cons (if eval? (- lhs (car rhs)) 0) (cdr rhs)))))
        (else res)))))

(define (%cpp-expr-shift toks eval? dir-span)
  (let loop ((res (%cpp-expr-add toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (cond
        ((and (pair? rest) (c-token-is-punct? (car rest) "<<"))
         (let ((rhs (%cpp-expr-add (cdr rest) eval? dir-span)))
           (loop (cons (if eval? (ctfe-arithmetic-shift lhs (car rhs)) 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) ">>"))
         (let ((rhs (%cpp-expr-add (cdr rest) eval? dir-span)))
           (loop (cons (if eval? (ctfe-arithmetic-shift lhs (- 0 (car rhs))) 0) (cdr rhs)))))
        (else res)))))

(define (%cpp-expr-rel toks eval? dir-span)
  (let loop ((res (%cpp-expr-shift toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (cond
        ((and (pair? rest) (c-token-is-punct? (car rest) "<"))
         (let ((rhs (%cpp-expr-shift (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (< lhs (car rhs))) 1 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) "<="))
         (let ((rhs (%cpp-expr-shift (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (<= lhs (car rhs))) 1 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) ">"))
         (let ((rhs (%cpp-expr-shift (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (> lhs (car rhs))) 1 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) ">="))
         (let ((rhs (%cpp-expr-shift (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (>= lhs (car rhs))) 1 0) (cdr rhs)))))
        (else res)))))

(define (%cpp-expr-eq toks eval? dir-span)
  (let loop ((res (%cpp-expr-rel toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (cond
        ((and (pair? rest) (c-token-is-punct? (car rest) "=="))
         (let ((rhs (%cpp-expr-rel (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (= lhs (car rhs))) 1 0) (cdr rhs)))))
        ((and (pair? rest) (c-token-is-punct? (car rest) "!="))
         (let ((rhs (%cpp-expr-rel (cdr rest) eval? dir-span)))
           (loop (cons (if (and eval? (not (= lhs (car rhs)))) 1 0) (cdr rhs)))))
        (else res)))))

(define (%cpp-expr-bitand toks eval? dir-span)
  (let loop ((res (%cpp-expr-eq toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (if (and (pair? rest) (c-token-is-punct? (car rest) "&"))
          (let ((rhs (%cpp-expr-eq (cdr rest) eval? dir-span)))
            (loop (cons (if eval? (ctfe-bitwise-and lhs (car rhs)) 0) (cdr rhs))))
          res))))

(define (%cpp-expr-bitxor toks eval? dir-span)
  (let loop ((res (%cpp-expr-bitand toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (if (and (pair? rest) (c-token-is-punct? (car rest) "^"))
          (let ((rhs (%cpp-expr-bitand (cdr rest) eval? dir-span)))
            (loop (cons (if eval? (ctfe-bitwise-xor lhs (car rhs)) 0) (cdr rhs))))
          res))))

(define (%cpp-expr-bitior toks eval? dir-span)
  (let loop ((res (%cpp-expr-bitxor toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (if (and (pair? rest) (c-token-is-punct? (car rest) "|"))
          (let ((rhs (%cpp-expr-bitxor (cdr rest) eval? dir-span)))
            (loop (cons (if eval? (ctfe-bitwise-ior lhs (car rhs)) 0) (cdr rhs))))
          res))))

(define (%cpp-expr-land toks eval? dir-span)
  (let loop ((res (%cpp-expr-bitior toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (if (and (pair? rest) (c-token-is-punct? (car rest) "&&"))
          (let* ((rhs-eval? (and eval? (not (= lhs 0))))
                 (rhs (%cpp-expr-bitior (cdr rest) rhs-eval? dir-span))
                 (val (if (and rhs-eval? (not (= (car rhs) 0))) 1 0)))
            (loop (cons val (cdr rhs))))
          res))))

(define (%cpp-expr-lor toks eval? dir-span)
  (let loop ((res (%cpp-expr-land toks eval? dir-span)))
    (let ((lhs (car res))
          (rest (cdr res)))
      (if (and (pair? rest) (c-token-is-punct? (car rest) "||"))
          (let* ((lhs-true? (and eval? (not (= lhs 0))))
                 (rhs-eval? (and eval? (not lhs-true?)))
                 (rhs (%cpp-expr-land (cdr rest) rhs-eval? dir-span))
                 (val (if (or lhs-true? (and rhs-eval? (not (= (car rhs) 0)))) 1 0)))
            (loop (cons val (cdr rhs))))
          res))))

(define (%cpp-expr-ternary toks eval? dir-span)
  (let* ((cond-res (%cpp-expr-lor toks eval? dir-span))
         (cond-val (car cond-res))
         (rest (cdr cond-res)))
    (if (and (pair? rest) (c-token-is-punct? (car rest) "?"))
        (let* ((then-eval? (and eval? (not (= cond-val 0))))
               (else-eval? (and eval? (= cond-val 0)))
               (then-res (%cpp-expr-ternary (cdr rest) then-eval? dir-span))
               (after-then (cdr then-res)))
          (if (not (and (pair? after-then) (c-token-is-punct? (car after-then) ":")))
              (%cpp-raise-error "C99-CPP-004" dir-span
                                "Expected ':' in ternary '?:' expression inside #if")
              (let* ((else-res (%cpp-expr-ternary (cdr after-then) else-eval? dir-span))
                     (final-val (if (= cond-val 0) (car else-res) (car then-res))))
                (cons final-val (cdr else-res)))))
        cond-res)))

(define (%cpp-eval-const-expr ctx raw-toks dir-span)
  (let* ((with-def1 (%cpp-resolve-defined ctx raw-toks))
         (with-feat1 (%cpp-resolve-feature-queries ctx with-def1 #f))
         (expanded (%cpp-expand-stream ctx with-feat1))
         (with-def2 (%cpp-resolve-defined ctx expanded))
         (with-feat2 (%cpp-resolve-feature-queries ctx with-def2 #t))
         (ready (%cpp-replace-unknown-idents-with-zero with-feat2)))
    (if (null? ready)
        (%cpp-raise-error "C99-CPP-004" dir-span "Empty constant expression in #if / #elif")
        (let* ((res (%cpp-expr-ternary ready #t dir-span))
               (val (car res))
               (leftover (cdr res)))
          (if (pair? leftover)
              (%cpp-raise-error "C99-CPP-004" (c-token-span (car leftover))
                                (string-append "Unexpected trailing token '"
                                               (c-token-lexeme (car leftover))
                                               "' in #if expression"))
              val)))))

;;; -----------------------------------------------------------------------
;;; 6. Logical Line Splitting, Include Guard Detection & Directive Processor
;;; -----------------------------------------------------------------------

(define (%cpp-split-logical-lines tokens)
  (let loop ((rest tokens) (curr '()) (lines '()))
    (if (null? rest)
        (reverse (if (null? curr) lines (cons (reverse curr) lines)))
        (let ((t (car rest)))
          (cond
            ((eq? (c-token-kind t) 'eof)
             (loop (cdr rest) curr lines))
            ((and (c-token-at-bol? t) (pair? curr))
             (loop (cdr rest) (list t) (cons (reverse curr) lines)))
            (else
             (loop (cdr rest) (cons t curr) lines)))))))

(define (%cpp-detect-include-guard lines)
  (if (< (length lines) 3)
      #f
      (let* ((l0 (car lines))
             (l1 (cadr lines))
             (last-line (list-ref lines (- (length lines) 1))))
        (if (and (= (length l0) 3)
                 (c-token-is-punct? (car l0) "#")
                 (%cpp-ident-token? (cadr l0))
                 (eq? (c-token-value (cadr l0)) 'ifndef)
                 (%cpp-ident-token? (caddr l0))
                 (>= (length l1) 3)
                 (c-token-is-punct? (car l1) "#")
                 (%cpp-ident-token? (cadr l1))
                 (eq? (c-token-value (cadr l1)) 'define)
                 (%cpp-ident-token? (caddr l1))
                 (eq? (c-token-value (caddr l0)) (c-token-value (caddr l1)))
                 (= (length last-line) 2)
                 (c-token-is-punct? (car last-line) "#")
                 (%cpp-ident-token? (cadr last-line))
                 (eq? (c-token-value (cadr last-line)) 'endif))
            ;; Verify conditional depth stays >= 1 across middle lines
            (let ((middle-ok?
                   (let check ((rest (cdr lines)) (depth 1))
                     (if (null? (cdr rest))
                         (= depth 1)
                         (let ((ln (car rest)))
                           (if (and (>= (length ln) 2) (c-token-is-punct? (car ln) "#")
                                    (%cpp-ident-token? (cadr ln)))
                               (let ((d (c-token-value (cadr ln))))
                                 (cond
                                   ((memq d '(if ifdef ifndef))
                                    (check (cdr rest) (+ depth 1)))
                                   ((eq? d 'endif)
                                    (if (<= (- depth 1) 0)
                                        #f
                                        (check (cdr rest) (- depth 1))))
                                   (else (check (cdr rest) depth))))
                               (check (cdr rest) depth)))))))
              (if middle-ok? (c-token-value (caddr l0)) #f))
            #f))))

(define (%cpp-resolve-include-file ctx target-name is-system? current-file call-span)
  (let* ((candidates
          (if is-system?
              (append (cpp-ctx-include-paths ctx)
                      (cpp-ctx-system-include-paths ctx))
              (cons (%cpp-path-dirname current-file)
                    (append (cpp-ctx-include-paths ctx)
                            (cpp-ctx-system-include-paths ctx)))))
         (found
          (let loop ((dirs candidates))
            (if (null? dirs)
                #f
                (let ((cand (%cpp-path-join (car dirs) target-name)))
                  (cond
                    ((%cpp-lookup-virtual-file ctx cand)
                     => (lambda (vtxt) (cons cand vtxt)))
                    ((file-exists? cand)
                     (cpp-record-included-file! ctx cand)
                     (cons cand (read-all-file-text cand)))
                    (else (loop (cdr dirs)))))))))
    (or found
        (let ((direct-v (%cpp-lookup-virtual-file ctx target-name)))
          (cond
            (direct-v (cons (%cpp-normalize-path target-name) direct-v))
            ((file-exists? target-name)
             (let ((np (%cpp-normalize-path target-name)))
               (cpp-record-included-file! ctx np)
               (cons np (read-all-file-text np))))
            (else
             (%cpp-raise-error "C99-CPP-001" call-span
                               (string-append "Include file not found: '" target-name "'"))))))))

(define (%cpp-parse-include-target ctx rest-toks call-span)
  (define (extract-target toks)
    (cond
      ((null? toks) #f)
      ((eq? (c-token-kind (car toks)) 'string-lit)
       (cons (c-token-value (car toks)) #f))
      ((c-token-is-punct? (car toks) "<")
       (let loop ((xs (cdr toks)) (parts '()))
         (cond
           ((null? xs) #f)
           ((c-token-is-punct? (car xs) ">")
            (cons (apply string-append (reverse parts)) #t))
           (else
            (loop (cdr xs) (cons (c-token-lexeme (car xs)) parts))))))
      (else #f)))
  (or (extract-target rest-toks)
      (extract-target (%cpp-expand-stream ctx rest-toks))
      (%cpp-raise-error "C99-CPP-001" call-span
                        "Invalid #include filename specification")))

(define (%cpp-parse-define! ctx args dir-span)
  (if (or (null? args) (not (%cpp-ident-token? (car args))))
      (%cpp-raise-error "C99-CPP-003" dir-span "#define requires a macro identifier name")
      (let* ((name-tok (car args))
             (name-sym (c-token-value name-tok))
             (after-name (cdr args)))
        (if (and (pair? after-name)
                 (c-token-is-punct? (car after-name) "(")
                 (not (c-token-has-leading-space? (car after-name))))
            ;; Function-like macro definition
            (let loop ((ps (cdr after-name)) (params '()) (expect-param? #t))
              (cond
                ((null? ps)
                 (%cpp-raise-error "C99-CPP-003" dir-span
                                   "Unterminated parameter list in #define"))
                ((c-token-is-punct? (car ps) ")")
                 (if (and (pair? params) expect-param?)
                     (%cpp-raise-error "C99-CPP-003" (c-token-span (car ps))
                                       "Trailing comma in macro parameter list")
                     (cpp-define-function! ctx name-sym (reverse params) #f (cdr ps) dir-span)))
                ((and expect-param? (c-token-is-punct? (car ps) "..."))
                 (if (and (pair? (cdr ps)) (c-token-is-punct? (cadr ps) ")"))
                     (cpp-define-function! ctx name-sym (reverse params) #t (cddr ps) dir-span)
                     (%cpp-raise-error "C99-CPP-003" (c-token-span (car ps))
                                       "'...' must be the last parameter in #define")))
                ((and expect-param? (%cpp-ident-token? (car ps)))
                 (let ((pname (c-token-value (car ps)))
                       (after-p (cdr ps)))
                   (cond
                     ((null? after-p)
                      (%cpp-raise-error "C99-CPP-003" dir-span
                                        "Unterminated parameter list in #define"))
                     ((c-token-is-punct? (car after-p) ")")
                      (cpp-define-function! ctx name-sym (reverse (cons pname params)) #f (cdr after-p) dir-span))
                     ((c-token-is-punct? (car after-p) ",")
                      (loop (cdr after-p) (cons pname params) #t))
                     ((c-token-is-punct? (car after-p) "...")
                      (if (and (pair? (cdr after-p)) (c-token-is-punct? (cadr after-p) ")"))
                          (cpp-define-function! ctx name-sym (reverse params) pname (cddr after-p) dir-span)
                          (%cpp-raise-error "C99-CPP-003" (c-token-span (car after-p))
                                            "'...' must be the last parameter in #define")))
                     (else
                      (%cpp-raise-error "C99-CPP-003" (c-token-span (car after-p))
                                        "Expected ',' or ')' in macro parameter list")))))
                (else
                 (%cpp-raise-error "C99-CPP-003" (c-token-span (car ps))
                                   "Invalid token in #define parameter list"))))
            ;; Object-like macro definition
            (cpp-define-object! ctx name-sym after-name dir-span)))))

(define (%cpp-active? cond-stack)
  (or (null? cond-stack)
      (caddr (car cond-stack))))

(define (%cpp-pending-ends-with-fn-macro? ctx pending)
  (and (pair? pending)
       (%cpp-ident-token? (car pending))
       (let ((m (cpp-lookup-macro ctx (c-token-value (car pending)))))
         (and m (cpp-macro-function-like? m)))))

(define (%cpp-update-paren-depth ln depth)
  (let loop ((xs ln) (d depth))
    (if (null? xs)
        d
        (let ((t (car xs)))
          (cond
            ((c-token-is-punct? t "(") (loop (cdr xs) (+ d 1)))
            ((c-token-is-punct? t ")") (loop (cdr xs) (if (> d 0) (- d 1) 0)))
            (else (loop (cdr xs) d)))))))

(define (%cpp-line-has-macro? ctx ln)
  (let loop ((xs ln))
    (cond
      ((null? xs) #f)
      ((let ((t (car xs)))
         (and (%cpp-ident-token? t) (cpp-lookup-macro ctx (c-token-value t))))
       #t)
      (else (loop (cdr xs))))))

(define (%cpp-remap-line-tokens ln line-delta vfile)
  (if (and (= line-delta 0) (not vfile))
      ln
      (map
       (lambda (tok)
         (let ((sp (c-token-span tok)))
           (if (not (source-span? sp))
               tok
               (let* ((nf (if vfile vfile (span-file sp)))
                      (nsl (max 1 (+ (span-start-line sp) line-delta)))
                      (nel (max 1 (+ (span-end-line sp) line-delta)))
                      (nsp (make-source-span nf nsl (span-start-col sp)
                                             nel (span-end-col sp)
                                             (span-macro-origin sp) (next-source-span-id!))))
                 (make-c-token (c-token-kind tok)
                               (c-token-lexeme tok)
                               (c-token-value tok)
                               nsp
                               (c-token-at-bol? tok)
                               (c-token-has-leading-space? tok)
                               (c-token-hide-set tok))))))
       ln)))

(define (%cpp-parse-line-num tok)
  (let ((v (c-token-value tok)))
    (cond
      ((and (integer? v) (> v 0)) v)
      (else
       (let* ((s (c-token-lexeme tok))
              (n (string-length s)))
         (if (= n 0)
             #f
             (let loop ((i 0) (acc 0))
               (if (>= i n)
                   (if (> acc 0) acc #f)
                   (let ((c (char->integer (string-ref s i))))
                     (if (and (>= c 48) (<= c 57))
                         (loop (+ i 1) (+ (* acc 10) (- c 48)))
                         #f))))))))))

(define (%cpp-process-lines ctx lines current-file . maybe-eof-tok)
  (let* ((eof-tok (if (pair? maybe-eof-tok) (car maybe-eof-tok) #f))
         (norm-cur (%cpp-normalize-path current-file))
         (depth-box (cons 0 '()))
         (line-cnt-box (cons 0 '()))
         (line-delta-box (cons 0 '()))
         (vfile-box (cons #f '()))
         (flush-normal
          (lambda (pending out)
            (set-car! line-cnt-box 0)
            (if (null? pending)
                out
                (let ((exp (%cpp-expand-stream ctx (reverse pending))))
                  (let push-rev ((xs exp) (acc out))
                    (if (null? xs) acc (push-rev (cdr xs) (cons (car xs) acc)))))))))
    (let loop ((rest-lines lines) (cond-stack '()) (pending '()) (out '()))
      (if (null? rest-lines)
          (if (pair? cond-stack)
              (%cpp-raise-error "C99-CPP-003" (list-ref (car cond-stack) 4)
                                "Unterminated #if / #ifdef / #ifndef directive before EOF")
              (let ((final-out (flush-normal pending out)))
                (reverse (if eof-tok (cons eof-tok final-out) final-out))))
          (let* ((ln (car rest-lines))
                 (next-lines (cdr rest-lines))
                 (active? (%cpp-active? cond-stack)))
            (if (and (pair? ln)
                     (c-token-at-bol? (car ln))
                     (c-token-is-punct? (car ln) "#"))
                ;; Preprocessing directive line.
                ;; Do NOT flush `pending` inside an open macro call (paren-depth > 0 or
                ;; trailing function-like macro name) so multiline macro calls containing
                ;; `#line` (e.g. Gauche liblist.c SCM_FOR_EACH) or `#ifdef` stay intact.
                (let* ((can-flush? (and (= (car depth-box) 0)
                                        (pair? pending)
                                        (not (%cpp-pending-ends-with-fn-macro? ctx pending))))
                       (out (if can-flush? (flush-normal pending out) out))
                       (pending (if can-flush? '() pending))
                       (hash-tok (car ln))
                       (after-hash (cdr ln)))
                  (if (null? after-hash)
                      ;; Null directive '#'
                      (loop next-lines cond-stack pending out)
                      (let* ((dir-tok (car after-hash))
                             (dir-args (cdr after-hash))
                             (dir-sp (c-token-span hash-tok))
                             (dir-sym (if (%cpp-ident-token? dir-tok)
                                          (c-token-value dir-tok)
                                          #f)))
                        (cond
                          ;; Conditional directives run in both active & inactive modes
                          ((memq dir-sym '(if ifdef ifndef))
                           (if (not active?)
                               (loop next-lines (cons (list #f #t #f #f dir-sp) cond-stack) pending out)
                               (let ((taken?
                                      (case dir-sym
                                        ((ifdef)
                                         (if (and (= (length dir-args) 1) (%cpp-ident-token? (car dir-args)))
                                             (if (cpp-lookup-macro ctx (c-token-value (car dir-args))) #t #f)
                                             (%cpp-raise-error "C99-CPP-003" dir-sp "#ifdef expects a single identifier")))
                                        ((ifndef)
                                         (if (and (= (length dir-args) 1) (%cpp-ident-token? (car dir-args)))
                                             (if (cpp-lookup-macro ctx (c-token-value (car dir-args))) #f #t)
                                             (%cpp-raise-error "C99-CPP-003" dir-sp "#ifndef expects a single identifier")))
                                        ((if)
                                         (not (= (%cpp-eval-const-expr ctx dir-args dir-sp) 0))))))
                                 (loop next-lines (cons (list #t taken? taken? #f dir-sp) cond-stack) pending out))))

                          ((eq? dir-sym 'elif)
                           (if (null? cond-stack)
                               (%cpp-raise-error "C99-CPP-003" dir-sp "Unexpected #elif without matching #if")
                               (let* ((frame (car cond-stack))
                                      (parent-act? (list-ref frame 0))
                                      (any-taken?  (list-ref frame 1))
                                      (saw-else?   (list-ref frame 3)))
                                 (if saw-else?
                                     (%cpp-raise-error "C99-CPP-003" dir-sp "#elif directive after #else")
                                     (if (or (not parent-act?) any-taken?)
                                         (loop next-lines (cons (list parent-act? any-taken? #f #f dir-sp)
                                                                (cdr cond-stack)) pending out)
                                         (let ((taken? (not (= (%cpp-eval-const-expr ctx dir-args dir-sp) 0))))
                                           (loop next-lines (cons (list #t taken? taken? #f dir-sp)
                                                                  (cdr cond-stack)) pending out)))))))

                          ((eq? dir-sym 'else)
                           (if (null? cond-stack)
                               (%cpp-raise-error "C99-CPP-003" dir-sp "Unexpected #else without matching #if")
                               (let* ((frame (car cond-stack))
                                      (parent-act? (list-ref frame 0))
                                      (any-taken?  (list-ref frame 1))
                                      (saw-else?   (list-ref frame 3)))
                                 (if saw-else?
                                     (%cpp-raise-error "C99-CPP-003" dir-sp "Duplicate #else directive")
                                     (let ((cur-act? (and parent-act? (not any-taken?))))
                                       (loop next-lines (cons (list parent-act? #t cur-act? #t dir-sp)
                                                              (cdr cond-stack)) pending out))))))

                          ((eq? dir-sym 'endif)
                           (if (null? cond-stack)
                               (%cpp-raise-error "C99-CPP-003" dir-sp "Unexpected #endif without matching #if")
                               (loop next-lines (cdr cond-stack) pending out)))

                          ;; All other directives are skipped if inactive
                          ((not active?)
                           (loop next-lines cond-stack pending out))

                          ((eq? dir-sym 'define)
                           (let ((out1 (flush-normal pending out)))
                             (%cpp-parse-define! ctx dir-args dir-sp)
                             (loop next-lines cond-stack '() out1)))

                          ((eq? dir-sym 'undef)
                           (if (and (= (length dir-args) 1) (%cpp-ident-token? (car dir-args)))
                               (let ((out1 (flush-normal pending out)))
                                 (cpp-undef! ctx (c-token-value (car dir-args)))
                                 (loop next-lines cond-stack '() out1))
                               (%cpp-raise-error "C99-CPP-003" dir-sp "#undef requires an identifier")))

                          ((eq? dir-sym 'error)
                           (let ((out1 (flush-normal pending out))
                                 (msg (apply string-append
                                             (map (lambda (t) (string-append (c-token-lexeme t) " ")) dir-args))))
                             (%cpp-raise-error "C99-CPP-002" dir-sp
                                               (string-append "#error " msg))))

                          ((eq? dir-sym 'warning)
                           ;; GNU C / C23 #warning directive: emit diagnostic warning and continue
                           (loop next-lines cond-stack pending out))

                          ((eq? dir-sym 'pragma)
                           (if (and (pair? dir-args) (%cpp-ident-token? (car dir-args))
                                    (eq? (c-token-value (car dir-args)) 'once))
                               (if (not (member norm-cur (cpp-ctx-pragma-once-files ctx)))
                                   (cpp-ctx-pragma-once-files-set!
                                    ctx (cons norm-cur (cpp-ctx-pragma-once-files ctx)))))
                           (loop next-lines cond-stack pending out))

                          ((eq? dir-sym 'line)
                           (let* ((out1 (flush-normal pending out))
                                  (exp-args (if (pair? dir-args) (%cpp-expand-stream ctx dir-args) '())))
                             (if (and (pair? exp-args) (eq? (c-token-kind (car exp-args)) 'int-lit))
                                 (let ((new-ln (%cpp-parse-line-num (car exp-args))))
                                   (if (and new-ln (source-span? dir-sp))
                                       (begin
                                         (set-car! line-delta-box (- new-ln (+ (span-start-line dir-sp) 1)))
                                         (if (and (pair? (cdr exp-args))
                                                  (eq? (c-token-kind (cadr exp-args)) 'string-lit)
                                                  (string? (c-token-value (cadr exp-args))))
                                             (set-car! vfile-box (c-token-value (cadr exp-args))))))))
                             (loop next-lines cond-stack '() out1)))

                          ((eq? dir-sym 'include)
                           (let ((out1 (flush-normal pending out)))
                             (if (>= (cpp-ctx-include-depth ctx) (cpp-ctx-max-include-depth ctx))
                                 (%cpp-raise-error "C99-CPP-001" dir-sp
                                                   "Maximum #include nesting depth exceeded")
                                 (let* ((tgt (%cpp-parse-include-target ctx dir-args dir-sp))
                                        (tgt-name (car tgt))
                                        (is-sys?  (cdr tgt))
                                        (resolved (%cpp-resolve-include-file
                                                   ctx tgt-name is-sys? norm-cur dir-sp))
                                        (inc-path (car resolved))
                                        (inc-text (cdr resolved))
                                        (guard-entry (assoc inc-path (cpp-ctx-include-guard-cache ctx))))
                                   (cond
                                     ((member inc-path (cpp-ctx-pragma-once-files ctx))
                                      (%cpp-inc-skip-count!)
                                      (loop next-lines cond-stack '() out1))
                                     ((and guard-entry (cpp-lookup-macro ctx (cdr guard-entry)))
                                      (%cpp-inc-skip-count!)
                                      (loop next-lines cond-stack '() out1))
                                     (else
                                      (let* ((inc-toks (c-tokenize-string inc-text inc-path))
                                             (inc-lines (%cpp-split-logical-lines inc-toks))
                                             (detected-guard (%cpp-detect-include-guard inc-lines)))
                                        (if detected-guard
                                            (cpp-ctx-include-guard-cache-set!
                                             ctx (cons (cons inc-path detected-guard)
                                                       (cpp-ctx-include-guard-cache ctx))))
                                        (cpp-ctx-include-depth-set! ctx (+ (cpp-ctx-include-depth ctx) 1))
                                        (let ((inc-out
                                               (guard (ex (else
                                                           (cpp-ctx-include-depth-set!
                                                            ctx (- (cpp-ctx-include-depth ctx) 1))
                                                           (raise ex)))
                                                 (let ((r (%cpp-process-lines ctx inc-lines inc-path)))
                                                   (cpp-ctx-include-depth-set!
                                                    ctx (- (cpp-ctx-include-depth ctx) 1))
                                                   r))))
                                          (let ((out2 (let push-rev ((xs inc-out) (acc out1))
                                                        (if (null? xs) acc (push-rev (cdr xs) (cons (car xs) acc))))))
                                            (loop next-lines cond-stack '() out2))))))))))

                          (else
                           (if (car *cpp-assembler-mode*)
                               ;; In .S assembler preprocessing mode, non-CPP '#' lines are GAS comments
                               (loop next-lines cond-stack pending out)
                               (%cpp-raise-error "C99-CPP-003" dir-sp
                                                 (string-append "Unknown preprocessor directive #"
                                                                (c-token-lexeme dir-tok)))))))))
                ;; Non-directive line: fast-path macro-free top-level lines directly onto out
                (if active?
                    (let ((ln (%cpp-remap-line-tokens ln (car line-delta-box) (car vfile-box))))
                    (if (and (= (car depth-box) 0)
                             (null? pending)
                             (not (%cpp-line-has-macro? ctx ln)))
                        (let ((out2 (let push-rev ((xs ln) (acc out))
                                      (if (null? xs) acc (push-rev (cdr xs) (cons (car xs) acc))))))
                          (loop next-lines cond-stack '() out2))
                        (let ((pending2 (let push-rev ((xs ln) (acc pending))
                                          (if (null? xs) acc (push-rev (cdr xs) (cons (car xs) acc)))))
                              (nd (%cpp-update-paren-depth ln (car depth-box)))
                              (lc (+ (car line-cnt-box) 1)))
                          (set-car! depth-box nd)
                          (set-car! line-cnt-box lc)
                          (if (and (>= lc 256)
                                   (= nd 0)
                                   (not (%cpp-pending-ends-with-fn-macro? ctx pending2)))
                              (loop next-lines cond-stack '() (flush-normal pending2 out))
                              (loop next-lines cond-stack pending2 out)))))
                    (loop next-lines cond-stack pending out))))))))

;;; -----------------------------------------------------------------------
;;; 7. Public Top-Level Preprocessor Entry Points
;;; -----------------------------------------------------------------------

(define (%cpp-last-or-synth-eof tokens fname)
  (let loop ((xs tokens) (last-eof #f))
    (if (null? xs)
        (or last-eof
            (let ((sp (make-source-span fname 1 1 1 1 #f (next-source-span-id!))))
              (make-c-token 'eof "" 'eof sp #t #f '())))
        (loop (cdr xs)
              (if (eq? (c-token-kind (car xs)) 'eof) (car xs) last-eof)))))

(define (cpp-preprocess-tokens ctx tokens . maybe-filename)
  (let* ((fname (if (pair? maybe-filename)
                    (car maybe-filename)
                    (if (pair? tokens)
                        (span-file (c-token-span (car tokens)))
                        "<c99-input>")))
         (lines (%cpp-split-logical-lines tokens))
         (eof-tok (%cpp-last-or-synth-eof tokens fname)))
    (%cpp-process-lines ctx lines fname eof-tok)))

(define (cpp-preprocess-string src-text . rest)
  (let* ((fname (if (pair? rest) (car rest) "<c99-input>"))
         (ctx   (if (and (pair? rest) (pair? (cdr rest)))
                    (cadr rest)
                    (make-default-cpp-context)))
         (raw-toks (c-tokenize-string src-text fname))
         (pp-toks  (cpp-preprocess-tokens ctx raw-toks fname)))
    (c-concat-adjacent-string-tokens pp-toks)))

(define (cpp-preprocess-to-string src-text . rest)
  (let ((toks (apply cpp-preprocess-string (cons src-text rest))))
    (c-tokens->source-string toks)))

(define (cpp-preprocess-file filepath . maybe-ctx)
  (let* ((ctx (if (pair? maybe-ctx) (car maybe-ctx) (make-default-cpp-context)))
         (norm (%cpp-normalize-path filepath))
         (src (read-all-file-text norm)))
    (if (file-exists? norm)
        (cpp-record-included-file! ctx norm))
    (cpp-preprocess-string src norm ctx)))

;;; -----------------------------------------------------------------------
;;; 8. PCH Snapshot Serialization / Deserialization Codec (<cpp-context>)
;;; -----------------------------------------------------------------------

(define *cpp-default-builtin-macros-cache* (cons #f '()))

(define (%cpp-default-builtin-macros)
  (or (car *cpp-default-builtin-macros-cache*)
      (let* ((fresh (make-default-cpp-context))
             (builtins
              (let loop ((ms (cpp-ctx-macros fresh)) (acc '()))
                (cond
                  ((null? ms) (reverse acc))
                  ((cpp-macro-builtin-proc (cdar ms))
                   (loop (cdr ms) (cons (car ms) acc)))
                  (else (loop (cdr ms) acc))))))
        (set-car! *cpp-default-builtin-macros-cache* builtins)
        builtins)))

(define (c-token->sexpr tok)
  (let ((kind (c-token-kind tok)))
    (list 'c-tok
          kind
          (c-token-lexeme tok)
          (if (eq? kind 'float-lit) #f (c-token-value tok))
          (c-token-span tok)
          (c-token-at-bol? tok)
          (c-token-has-leading-space? tok)
          (map (lambda (s) s) (c-token-hide-set tok)))))

(define (sexpr->c-token sx)
  (if (or (not (pair? sx)) (not (eq? (car sx) 'c-tok)))
      (error "Invalid serialized <c-token> in PCH" sx))
  (let* ((kind (list-ref sx 1))
         (lex (list-ref sx 2))
         (raw-val (list-ref sx 3))
         (val (if (and (eq? kind 'float-lit) (not (number? raw-val)))
                  (%c-decode-float-literal lex)
                  raw-val)))
    (make-c-token kind
                  lex
                  val
                  (list-ref sx 4)
                  (list-ref sx 5)
                  (list-ref sx 6)
                  (map (lambda (s) s) (list-ref sx 7)))))

(define (cpp-macro->sexpr name mac)
  (if (cpp-macro-builtin-proc mac)
      (list 'cpp-builtin name)
      (list 'cpp-user
            name
            (cpp-macro-function-like? mac)
            (map (lambda (p) p) (cpp-macro-params mac))
            (cpp-macro-variadic? mac)
            (map c-token->sexpr (cpp-macro-body mac))
            (cpp-macro-def-span mac))))

(define (sexpr->cpp-macro sx)
  (cond
    ((and (pair? sx) (eq? (car sx) 'cpp-builtin))
     (let* ((name (cadr sx))
            (slot (assq name (%cpp-default-builtin-macros))))
       (if slot
           (cons name (cdr slot))
           (error "Unknown builtin CPP macro in PCH" name))))
    ((and (pair? sx) (eq? (car sx) 'cpp-user))
     (let ((name (list-ref sx 1))
           (fn-like? (list-ref sx 2))
           (params (map (lambda (p) p) (list-ref sx 3)))
           (variadic? (list-ref sx 4))
           (body (map sexpr->c-token (list-ref sx 5)))
           (def-span (list-ref sx 6)))
       (cons name (make-cpp-macro name fn-like? params variadic? body def-span #f))))
    (else
     (error "Invalid serialized <cpp-macro> in PCH" sx))))

(define (cpp-context->pch-sexpr ctx . maybe-root-header)
  (let* ((root-raw (and (pair? maybe-root-header) (car maybe-root-header)))
         (root-norm (and (string? root-raw) (> (string-length root-raw) 0)
                         (%cpp-normalize-path root-raw)))
         (po-files (let ((cur (cpp-ctx-pragma-once-files ctx)))
                     (if (and root-norm (not (member root-norm cur)))
                         (cons root-norm (map (lambda (s) s) cur))
                         (map (lambda (s) s) cur))))
         (inc-files (let ((cur (cpp-ctx-included-files ctx)))
                      (if (and root-norm (file-exists? root-norm) (not (member root-norm cur)))
                          (cons root-norm (map (lambda (s) s) cur))
                          (map (lambda (s) s) cur)))))
    (list 'cpp-pch-v1
          (cons 'macros
                (map (lambda (e) (cpp-macro->sexpr (car e) (cdr e)))
                     (cpp-ctx-macros ctx)))
          (cons 'pragma-once-files po-files)
          (cons 'include-guard-cache
                (map (lambda (e) (cons (car e) (cdr e)))
                     (cpp-ctx-include-guard-cache ctx)))
          (cons 'included-files inc-files))))

(define (cpp-restore-context-from-pch! ctx pch-sx)
  (if (or (not (pair? pch-sx)) (not (eq? (car pch-sx) 'cpp-pch-v1)))
      (error "Invalid serialized <cpp-context> PCH snapshot" pch-sx))
  (let* ((alist (cdr pch-sx))
         (macs-raw (cdr (assq 'macros alist)))
         (po-raw (cdr (assq 'pragma-once-files alist)))
         (guards-raw (cdr (assq 'include-guard-cache alist)))
         (inc-raw (cdr (assq 'included-files alist))))
    (cpp-ctx-macros-set! ctx (map sexpr->cpp-macro macs-raw))
    (%cpp-rebuild-macro-buckets! ctx)
    (cpp-ctx-pragma-once-files-set! ctx (map (lambda (s) s) po-raw))
    (cpp-ctx-include-guard-cache-set! ctx (map (lambda (e) (cons (car e) (cdr e))) guards-raw))
    (cpp-ctx-included-files-set! ctx (map (lambda (s) s) inc-raw))
    (cpp-ctx-include-depth-set! ctx 0)
    (cpp-ctx-expansion-steps-set! ctx 0)
    ctx))
