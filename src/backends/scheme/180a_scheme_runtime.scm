;;; =======================================================================
;;; Proteus Compiler Pass 7c: R7RS-small Scheme Backend Runtime & Sanitizers
;;; Path: src/backends/scheme/180a_scheme_runtime.scm
;;; Conforms to DSN-33-13 §5.6 & Issue #1285 (Scheme Backend Phase S1)
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - Binary + and * only
;;;   - Zero lexical set!, no internal define, no first-class car/cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

(define *scheme-backend-c-tu* (cons #f '()))
(define *scheme-backend-fn-syms* (cons '() '()))
(define *scheme-backend-data-syms* (cons '() '()))
(define *scheme-backend-str-syms* (cons '() '()))
(define *scheme-backend-gvar-syms* (cons '() '()))
(define *scheme-backend-write-only-gvars* (cons '() '()))
(define *scheme-dce-need-fregs* (cons #t '()))
(define *scheme-dce-need-flags* (cons #t '()))
(define *scheme-dce-reg-remap* (cons #f '()))
(define *scheme-dce-reg-count* (cons 16 '()))
(define *scheme-dce-inline-cc?* (cons #f '()))

(define (scheme-fn-sig-params)
  (let ((nf (car *scheme-dce-need-fregs*))
        (nfl (car *scheme-dce-need-flags*)))
    (cond
      ((and nf nfl) "regs fregs flags")
      (nf "regs fregs")
      (nfl "regs flags")
      (else "regs"))))

(define (scheme-map-gpr-slot gp)
  (let ((rm (car *scheme-dce-reg-remap*)))
    (if rm
        (let ((hit (assv gp rm)))
          (if hit (cdr hit) gp))
        gp)))

;; -----------------------------------------------------------------------
;; 1b. Condition-Code Specialization & Return-Tag Decode/Print (Issue #1353)
;; -----------------------------------------------------------------------

(define (scheme-cc-normalize-sym cc)
  (if (symbol? cc) cc (string->symbol cc)))

(define (scheme-cc-inline-expr cc s1 s2)
  (case (scheme-cc-normalize-sym cc)
    ((je sete) (string-append "(= " s1 " " s2 ")"))
    ((jne setne) (string-append "(not (= " s1 " " s2 "))"))
    ((jl setl) (string-append "(< (scm-s64 " s1 ") (scm-s64 " s2 "))"))
    ((jle setle) (string-append "(<= (scm-s64 " s1 ") (scm-s64 " s2 "))"))
    ((jg setg) (string-append "(> (scm-s64 " s1 ") (scm-s64 " s2 "))"))
    ((jge setge) (string-append "(>= (scm-s64 " s1 ") (scm-s64 " s2 "))"))
    ((jb setb) (string-append "(< " s1 " " s2 ")"))
    ((jbe setbe) (string-append "(<= " s1 " " s2 ")"))
    ((ja seta) (string-append "(> " s1 " " s2 ")"))
    ((jae setae) (string-append "(>= " s1 " " s2 ")"))
    ((jp jpe) "#f")
    ((jnp jpo) "#t")
    (else #f)))

(define (scheme-emit-cc-test-expr cc)
  (let ((sym (scheme-cc-normalize-sym cc)))
    (if (and (backend-dce-output?) (car *scheme-dce-inline-cc?*))
        (let ((inl (scheme-cc-inline-expr sym "(vector-ref flags 0)" "(vector-ref flags 1)")))
          (if inl
              inl
              (string-append "(scm-cc? flags '" (symbol->string sym) ")")))
        (string-append "(scm-cc? flags '" (symbol->string sym) ")"))))

(define (scheme-sh-emit-cc-test-expr cc)
  (let ((sym (scheme-cc-normalize-sym cc)))
    (if (and (backend-dce-output?) (car *scheme-dce-inline-cc?*))
        (let ((inl (scheme-cc-inline-expr sym "fl_a" "fl_b")))
          (if inl
              inl
              (string-append "(scm-cc? fl_a fl_b '" (symbol->string sym) ")")))
        (string-append "(scm-cc? fl_a fl_b '" (symbol->string sym) ")"))))

(define (%scheme-cc-record! cnt-box ccs-box cc)
  (let ((sym (scheme-cc-normalize-sym cc)))
    (set-car! cnt-box (+ (car cnt-box) 1))
    (if (not (memq sym (car ccs-box)))
        (set-car! ccs-box (cons sym (car ccs-box))))))

(define (%scheme-cc-scan-insts insts fcmp-box cnt-box ccs-box)
  (let loop ((xs insts))
    (if (pair? xs)
        (let ((inst (car xs)))
          (if (pair? inst)
              (let ((op (car inst)))
                (cond
                  ((eq? op '%block)
                   (%scheme-cc-scan-insts (cdddr inst) fcmp-box cnt-box ccs-box))
                  ((eq? op '%fcmp)
                   (set-car! fcmp-box #t))
                  ((eq? op '%jump-cond)
                   (%scheme-cc-record! cnt-box ccs-box (cadr inst)))
                  ((eq? op '%jump-if-zero)
                   (%scheme-cc-record! cnt-box ccs-box 'je))
                  ((eq? op '%set-boolean)
                   (%scheme-cc-record! cnt-box ccs-box (caddr inst)))
                  ((and (memq op '(%setb %setbe %seta %setae)) (= (length inst) 2))
                   (%scheme-cc-record! cnt-box ccs-box
                     (case op ((%setb) 'setb) ((%setbe) 'setbe) ((%seta) 'seta) (else 'setae)))))))
          (loop (cdr xs))))))

(define (scheme-collect-cc-usage prog)
  (let ((fcmp-box (cons #f '()))
        (cnt-box (cons 0 '()))
        (ccs-box (cons '() '())))
    (let ((m (assq '%lir-main (cdr prog))))
      (if m (%scheme-cc-scan-insts (cdr (assq 'body (cdr m))) fcmp-box cnt-box ccs-box)))
    (let ((fc (assq '%lir-functions (cdr prog))))
      (if fc
          (for-each (lambda (fn)
                      (let ((b (assq 'body (cddr fn))))
                        (if b (%scheme-cc-scan-insts (cdr b) fcmp-box cnt-box ccs-box))))
                    (cdr fc))))
    (list (car fcmp-box) (car cnt-box) (reverse (car ccs-box)))))

(define *scheme-cc-groups*
  '(((je sete) . "(= s1 s2)")
    ((jne setne) . "(not (= s1 s2))")
    ((jl setl) . "(< (scm-s64 s1) (scm-s64 s2))")
    ((jle setle) . "(<= (scm-s64 s1) (scm-s64 s2))")
    ((jg setg) . "(> (scm-s64 s1) (scm-s64 s2))")
    ((jge setge) . "(>= (scm-s64 s1) (scm-s64 s2))")
    ((jb setb) . "(< s1 s2)")
    ((jbe setbe) . "(<= s1 s2)")
    ((ja seta) . "(> s1 s2)")
    ((jae setae) . "(>= s1 s2)")
    ((jp jpe) . "#f")
    ((jnp jpo) . "#t")))

(define (%scheme-filter-memq xs allow)
  (let loop ((cur xs) (acc '()))
    (cond
      ((null? cur) (reverse acc))
      ((memq (car cur) allow) (loop (cdr cur) (cons (car cur) acc)))
      (else (loop (cdr cur) acc)))))

(define (%scheme-join-sym-names syms)
  (let loop ((xs syms) (acc ""))
    (cond
      ((null? xs) acc)
      ((string=? acc "") (loop (cdr xs) (symbol->string (car xs))))
      (else (loop (cdr xs) (string-append acc " " (symbol->string (car xs))))))))

(define (%scheme-emit-cc-clauses! used-ccs)
  (for-each
   (lambda (grp)
     (let ((active (%scheme-filter-memq (car grp) used-ccs)))
       (if (pair? active)
           (emit (string-append "        ((" (%scheme-join-sym-names active) ") " (cdr grp) ")")))))
   *scheme-cc-groups*))

(define (scheme-make-specialized-cc-forms used-ccs need-pf? high-mode?)
  (if high-mode?
      (if (null? used-ccs)
          '()
          (%scheme-capture-forms
           (lambda ()
             (emit "(define (scm-cc? s1 s2 cc)")
             (emit "  (case cc")
             (%scheme-emit-cc-clauses! used-ccs)
             (emit "    (else (error \"Unknown condition code\" cc))))"))))
      (let* ((flag-forms
              (if need-pf?
                  '()
                  (%scheme-capture-forms
                   (lambda ()
                     (emit "(define (scm-make-flags) (make-vector 2 0))")
                     (emit "(define (scm-set-cmp! flags a b)")
                     (emit "  (vector-set! flags 0 (scm-u64 a))")
                     (emit "  (vector-set! flags 1 (scm-u64 b)))")))))
             (cc-forms
              (if (null? used-ccs)
                  '()
                  (%scheme-capture-forms
                   (lambda ()
                     (if need-pf?
                         (let ((pf-true (%scheme-filter-memq '(je sete jb setb jbe setbe jp jpe) used-ccs)))
                           (emit "(define (scm-cc? flags cc)")
                           (emit "  (let ((s1 (vector-ref flags 0)) (s2 (vector-ref flags 1)) (pf (vector-ref flags 2)))")
                           (emit "    (if (not (= pf 0))")
                           (if (pair? pf-true)
                               (emit (string-append "        (case cc ((" (%scheme-join-sym-names pf-true) ") #t) (else #f))"))
                               (emit "        #f"))
                           (emit "        (case cc")
                           (%scheme-emit-cc-clauses! used-ccs)
                           (emit "          (else (scm-trap! \"Unknown condition code\"))))))"))
                         (begin
                           (emit "(define (scm-cc? flags cc)")
                           (emit "  (let ((s1 (vector-ref flags 0)) (s2 (vector-ref flags 1)))")
                           (emit "    (case cc")
                           (%scheme-emit-cc-clauses! used-ccs)
                           (emit "      (else (scm-trap! \"Unknown condition code\")))))"))))))))
        (append flag-forms cc-forms))))

(define (scheme-make-specialized-decode-forms ret-mask spec-decode? spec-print? scalar-only?)
  (let* ((known-scalar? (and (> ret-mask 0) (< ret-mask 16)))
         (has-fix? (and known-scalar? (not (= (bitwise-and ret-mask 1) 0))))
         (has-bool? (and known-scalar? (not (= (bitwise-and ret-mask 2) 0))))
         (has-null? (and known-scalar? (not (= (bitwise-and ret-mask 4) 0))))
         (has-char? (and known-scalar? (not (= (bitwise-and ret-mask 8) 0))))
         (decode-forms
          (cond
            ((and spec-decode? known-scalar?)
             (%scheme-capture-forms
              (lambda ()
                (cond
                  ((= ret-mask 1)
                   (emit "(define (scm-decode-value v) (scm-s64 (scm-sar (scm-u64 v) 2)))"))
                  ((= ret-mask 2)
                   (emit "(define (scm-decode-value v) (if (= (scm-u64 v) 47) #f #t))"))
                  ((= ret-mask 4)
                   (emit "(define (scm-decode-value v) (if (= (scm-u64 v) 63) '() (scm-u64 v)))"))
                  ((= ret-mask 8)
                   (emit "(define (scm-decode-value v) (integer->char (scm-u8 (scm-sar (scm-u64 v) 8))))"))
                  (else
                   (emit "(define (scm-decode-value v)")
                   (emit "  (let ((u (scm-u64 v)))")
                   (emit "    (cond")
                   (if has-fix? (emit "      ((= (modulo u 4) 0) (scm-s64 (scm-sar u 2)))"))
                   (if has-bool?
                       (begin
                         (emit "      ((= u 47) #f)")
                         (emit "      ((= u 111) #t)")))
                   (if has-null? (emit "      ((= u 63) '())"))
                   (if has-char? (emit "      ((= (modulo u 256) 14) (integer->char (scm-u8 (scm-sar u 8))))"))
                   (emit "      (else u))))"))))))
            (scalar-only?
             (%scheme-capture-forms
              (lambda ()
                (%scheme-emit-blob! "(define (scm-decode-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (scm-s64 (scm-sar u 2)))\n      ((= u 47) #f)\n      ((= u 111) #t)\n      ((= u 63) '())\n      ((= (modulo u 256) 14) (integer->char (scm-u8 (scm-sar u 8))))\n      (else u))))"))))
            (else '())))
         (print-forms
          (cond
            ((and spec-print? known-scalar?)
             (%scheme-capture-forms
              (lambda ()
                (cond
                  ((= ret-mask 1)
                   (emit "(define (scm-print-value v) (display (scm-s64 (scm-sar (scm-u64 v) 2))) (newline))"))
                  ((= ret-mask 2)
                   (emit "(define (scm-print-value v) (display (if (= (scm-u64 v) 47) \"#f\" \"#t\")) (newline))"))
                  ((= ret-mask 4)
                   (emit "(define (scm-print-value v) (display \"()\") (newline))"))
                  ((= ret-mask 8)
                   (emit "(define (scm-print-value v) (write (integer->char (scm-u8 (scm-sar (scm-u64 v) 8)))) (newline))"))
                  (else
                   (emit "(define (scm-print-value v)")
                   (emit "  (let ((u (scm-u64 v)))")
                   (emit "    (cond")
                   (if has-fix? (emit "      ((= (modulo u 4) 0) (display (scm-s64 (scm-sar u 2))) (newline))"))
                   (if has-bool?
                       (begin
                         (emit "      ((= u 47) (display \"#f\") (newline))")
                         (emit "      ((= u 111) (display \"#t\") (newline))")))
                   (if has-null? (emit "      ((= u 63) (display \"()\") (newline))"))
                   (if has-char? (emit "      ((= (modulo u 256) 14) (write (integer->char (scm-u8 (scm-sar u 8)))) (newline))"))
                   (emit "      (else (display u) (newline)))))"))))))
            (scalar-only?
             (%scheme-capture-forms
              (lambda ()
                (%scheme-emit-blob! "(define (scm-print-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (display (scm-s64 (scm-sar u 2))) (newline))\n      ((= u 47) (display \"#f\") (newline))\n      ((= u 111) (display \"#t\") (newline))\n      ((= u 63) (display \"()\") (newline))\n      ((= (modulo u 256) 14) (write (integer->char (scm-u8 (scm-sar u 8)))) (newline))\n      (else (display u) (newline)))))"))))
            (else '()))))
    (append decode-forms print-forms)))
(define *scheme-backend-fn-id-map* (cons '() '()))
(define *scheme-backend-weak-fns* (cons '() '()))
(define *scheme-backend-weak-data* (cons '() '()))
(define *scheme-backend-aliases* (cons '() '()))
(define *scheme-backend-fn-aliases* (cons '() '()))
(define *scheme-backend-c99-fn-syms* (cons '() '()))
(define *scheme-backend-block-params* (backend-make-block-params))
(define *scheme-backend-cont-seq* (cons 0 '()))
(define *scheme-backend-default-mem-bytes* 4194304)
(define *scheme-backend-null-guard-bytes* 4096)
(define *scheme-backend-errno-addr* 4096)
(define *scheme-backend-static-base-addr* 4128)

;; -----------------------------------------------------------------------
;; 1. CWE-94 / CWE-116 Identifier & String Literal Sanitizers
;; -----------------------------------------------------------------------

(define (%scheme-hex-digit n)
  (string-ref "0123456789abcdef" (modulo n 16)))

(define (%scheme-ident-safe-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 48) (<= c 57))
        (and (>= c 65) (<= c 90))
        (and (>= c 97) (<= c 122))
        (= c 95))))

(define (%scheme-sym-or-str->raw x)
  (cond
    ((string? x) x)
    ((symbol? x)
     (let ((r (symbol->raw-name x)))
       (if (or (string=? r "?") (string=? r ""))
           (symbol->string x)
           r)))
    ((integer? x) (number->string x))
    (else "anon")))

(define (scheme-sanitize-ident prefix sym-or-str)
  (let* ((raw (%scheme-sym-or-str->raw sym-or-str))
         (len (string-length raw))
         (body (if (= len 0)
                   "empty"
                   (let loop ((i 0) (parts '()))
                     (if (>= i len)
                         (let join ((ps parts) (acc ""))
                           (if (null? ps)
                               acc
                               (join (cdr ps) (string-append (car ps) acc))))
                         (let* ((ch (string-ref raw i))
                                (code (modulo (char->integer ch) 256)))
                           (if (%scheme-ident-safe-char? ch)
                               (loop (+ i 1) (cons (string ch) parts))
                               (let ((esc (string #\_ #\x
                                                  (%scheme-hex-digit (quotient code 16))
                                                  (%scheme-hex-digit (modulo code 16))
                                                  #\_)))
                                 (loop (+ i 1) (cons esc parts))))))))))
    (string-append prefix body)))

(define (%scheme-escape-byte code)
  (cond
    ((= code 92) "\\\\")
    ((= code 34) "\\\"")
    ((= code 10) "\\n")
    ((= code 13) "\\r")
    ((= code 9)  "\\t")
    ((or (< code 32) (>= code 127))
     (let ((hi (quotient code 16))
           (lo (modulo code 16)))
       (if (= hi 0)
           (string #\\ #\x (%scheme-hex-digit lo) #\;)
           (string #\\ #\x (%scheme-hex-digit hi) (%scheme-hex-digit lo) #\;))))
    (else (string (integer->char code)))))

(define (scheme-escape-string s)
  (if (and (pair? s) (eq? (car s) 'bytes))
      (let loop ((bs (cdr s)) (parts '()))
        (if (null? bs)
            (let join ((ps parts) (acc ""))
              (if (null? ps)
                  acc
                  (join (cdr ps) (string-append (car ps) acc))))
            (loop (cdr bs) (cons (%scheme-escape-byte (modulo (car bs) 256)) parts))))
      (let* ((raw (if (string? s) s ""))
             (len (string-length raw)))
        (let loop ((i 0) (parts '()))
          (if (>= i len)
              (let join ((ps parts) (acc ""))
                (if (null? ps)
                    acc
                    (join (cdr ps) (string-append (car ps) acc))))
              (let ((code (modulo (char->integer (string-ref raw i)) 256)))
                (loop (+ i 1) (cons (%scheme-escape-byte code) parts))))))))

;; -----------------------------------------------------------------------
;; 2. Emitted R7RS-small Runtime Sub-Emitters (Zero Lexical set!, Binary +/*)
;; -----------------------------------------------------------------------

(define (%scheme-emit-blob! s)
  (let ((len (string-length s)))
    (let loop ((start 0) (i 0))
      (cond
        ((>= i len)
         (emit (substring s start len)))
        ((char=? (string-ref s i) #\newline)
         (emit (substring s start i))
         (loop (+ i 1) (+ i 1)))
        (else (loop start (+ i 1)))))))

(define (%scheme-emit-fp-runtime! uses-libm?)
  ;; Pure R7RS-small IEEE-754 codec (zero bytevector-ieee-* extensions)
    (%scheme-emit-blob! ";; --- IEEE-754 Floating-Point Runtime (Pure R7RS-small) ---\n(define (scm-pow2-f64 exp)\n  (let ((e (if (< exp 0) (- 0 exp) exp)))\n    (let loop ((k e) (base (if (< exp 0) 0.5 2.0)) (acc 1.0))\n      (if (<= k 0)\n          acc\n          (loop (quotient k 2) (* base base) (if (= (modulo k 2) 1) (* acc base) acc))))))\n(define (scm-extract-frac-bits rem nbits)\n  (let loop ((k nbits) (r rem) (acc 0))\n    (if (= k 0)\n        (if (or (> r 0.5) (and (= r 0.5) (= (modulo acc 2) 1))) (+ acc 1) acc)\n        (let ((r2 (+ r r)))\n          (if (>= r2 1.0)\n              (loop (- k 1) (- r2 1.0) (+ (* acc 2) 1))\n              (loop (- k 1) r2 (* acc 2)))))))\n(define (scm-int-bit-length n)\n  (if (<= n 0)\n      0\n      (let chunk ((x n) (b 0))\n        (let ((hi (quotient x 16777216)))\n          (if (> hi 0)\n              (chunk hi (+ b 24))\n              (let step ((y x) (k b))\n                (if (= y 0) k (step (quotient y 2) (+ k 1)))))))))\n(define (scm-f64->u64 val)\n  (let ((flt (if (number? val) (inexact val) 0.0)))\n    (cond\n      ((not (= flt flt)) 9221120237041090560)\n      ((= flt 0.0)\n       (if (string=? (number->string flt) \"-0.0\") *scm-sign64* 0))\n      (else\n       (let* ((neg? (< flt 0.0))\n              (s-hi (if neg? *scm-sign64* 0))\n              (x (if neg? (- 0.0 flt) flt)))\n         (if (= x (* x 2.0))\n             (scm-bor s-hi 9218868437227405312)\n             (let norm ((m x) (e 0))\n               (cond\n                 ((>= m 2.0) (norm (* m 0.5) (+ e 1)))\n                 ((and (< m 1.0) (> e -1022)) (norm (* m 2.0) (- e 1)))\n                 ((< m 1.0)\n                  (let ((frac (scm-extract-frac-bits m 52)))\n                    (if (>= frac 4503599627370496)\n                        (+ s-hi 4503599627370496)\n                        (+ s-hi frac))))\n                 (else\n                  (let* ((bexp (+ e 1023))\n                         (frac (scm-extract-frac-bits (- m 1.0) 52)))\n                    (if (>= frac 4503599627370496)\n                        (let ((bexp2 (+ bexp 1)))\n                          (if (>= bexp2 2047)\n                              (scm-bor s-hi 9218868437227405312)\n                              (+ s-hi (* bexp2 4503599627370496))))\n                        (if (>= bexp 2047)\n                            (scm-bor s-hi 9218868437227405312)\n                            (+ (+ s-hi (* bexp 4503599627370496)) frac)))))))))))))\n(define (scm-u64->f64 u-raw)\n  (let* ((u (scm-u64 u-raw))\n         (sign (if (>= u *scm-sign64*) 1 0))\n         (bexp (scm-band (scm-shr u 52) 2047))\n         (frac (scm-band u 4503599627370495)))\n    (cond\n      ((= bexp 2047)\n       (let ((pinf (* 1e308 2.0)))\n         (cond ((not (= frac 0)) (- pinf pinf))\n               ((= sign 1) (- 0.0 pinf))\n               (else pinf))))\n      ((= bexp 0)\n       (if (= frac 0)\n           (if (= sign 1) (- 0.0) 0.0)\n           (let* ((f-hi (scm-shr frac 26))\n                  (f-lo (scm-band frac 67108863))\n                  (fu (/ (+ (inexact f-hi) (/ (inexact f-lo) 67108864.0)) 67108864.0))\n                  (af (* (* fu (scm-pow2-f64 -512)) (scm-pow2-f64 -510))))\n             (if (= sign 1) (- 0.0 af) af))))\n      (else\n       (let* ((f-hi (scm-shr frac 26))\n              (f-lo (scm-band frac 67108863))\n              (fu (/ (+ (inexact f-hi) (/ (inexact f-lo) 67108864.0)) 67108864.0))\n              (e (- bexp 1023))")
  (%scheme-emit-blob! "              (sc (if (< e -1000) (* (scm-pow2-f64 -512) (scm-pow2-f64 (+ e 512))) (scm-pow2-f64 e)))\n              (af (* (+ 1.0 fu) sc)))\n         (if (= sign 1) (- 0.0 af) af))))))\n(define (scm-f32-u32->f64-u64 u32-raw)\n  (let* ((u (scm-u32 u32-raw))\n         (sign (if (>= u *scm-sign32*) 1 0))\n         (bexp (scm-band (scm-shr u 23) 255))\n         (frac (scm-band u 8388607))\n         (s-hi (if (= sign 1) *scm-sign64* 0)))\n    (cond\n      ((= bexp 255)\n       (if (= frac 0)\n           (scm-bor s-hi 9218868437227405312)\n           (scm-bor s-hi (scm-bor 9221120237041090560 (* frac 536870912)))))\n      ((= bexp 0)\n       (if (= frac 0)\n           s-hi\n           (let* ((lead (- (scm-int-bit-length frac) 1))\n                  (new-bexp (+ (- lead 149) 1023))\n                  (sh (- 52 lead))\n                  (nf (scm-band (scm-shl frac sh) 4503599627370495)))\n             (+ (+ s-hi (* new-bexp 4503599627370496)) nf))))\n      (else\n       (+ (+ s-hi (* (+ (- bexp 127) 1023) 4503599627370496)) (* frac 536870912))))))\n(define (scm-f64-u64->f32-u32 u64-raw)\n  (let* ((u (scm-u64 u64-raw))\n         (sign (if (>= u *scm-sign64*) 1 0))\n         (bexp (scm-band (scm-shr u 52) 2047))\n         (frac (scm-band u 4503599627370495))\n         (s-hi (if (= sign 1) *scm-sign32* 0)))\n    (cond\n      ((= bexp 2047)\n       (if (= frac 0)\n           (scm-bor s-hi 2139095040)\n           (scm-bor s-hi (scm-bor 2143289344 (scm-band (scm-shr frac 29) 4194303)))))\n      ((= bexp 0) s-hi)\n      (else\n       (let ((p (- bexp 1023))\n             (sig53 (+ 4503599627370496 frac)))\n         (cond\n           ((> p 127) (scm-bor s-hi 2139095040))\n           ((< p -150) s-hi)\n           ((>= p -126)\n            (let* ((q (scm-shr sig53 28))\n                   (main (scm-shr q 1))\n                   (r-bit (scm-band q 1))\n                   (sticky (not (= (scm-band sig53 268435455) 0)))\n                   (rnd (if (and (= r-bit 1) (or sticky (= (scm-band main 1) 1))) (+ main 1) main))\n                   (carry? (>= rnd 16777216))\n                   (f-sig (if carry? (scm-shr rnd 1) rnd))\n                   (f-bexp (+ (+ p 127) (if carry? 1 0))))\n              (if (>= f-bexp 255)\n                  (scm-bor s-hi 2139095040)\n                  (+ (+ s-hi (* f-bexp 8388608)) (scm-band f-sig 8388607)))))\n           (else\n            (let* ((k (- 52 (+ p 149)))\n                   (main (scm-shr sig53 k))\n                   (r-bit (scm-band (scm-shr sig53 (- k 1)) 1))\n                   (sticky (not (= (scm-band sig53 (- (scm-shl 1 (- k 1)) 1)) 0)))\n                   (rnd (if (and (= r-bit 1) (or sticky (= (scm-band main 1) 1))) (+ main 1) main)))\n              (if (>= rnd 8388608)\n                  (+ s-hi 8388608)\n                  (+ s-hi rnd))))))))))\n(define (scm-u64->f64-u64 u-raw)\n  (let ((u (scm-u64 u-raw)))\n    (if (= u 0)\n        0\n        (let* ((p (- (scm-int-bit-length u) 1))\n               (bexp (+ p 1023)))\n          (if (<= p 52)\n              (+ (* bexp 4503599627370496) (scm-band (scm-shl u (- 52 p)) 4503599627370495))\n              (let* ((sh (- p 53))\n                     (q (scm-shr u sh))\n                     (main (scm-shr q 1))\n                     (r-bit (scm-band q 1))\n                     (sticky (not (= (scm-band u (- (scm-shl 1 sh) 1)) 0)))\n                     (rnd (if (and (= r-bit 1) (or sticky (= (scm-band main 1) 1))) (+ main 1) main))")
  (%scheme-emit-blob! "                     (carry? (>= rnd 9007199254740992))\n                     (f-sig (if carry? (scm-shr rnd 1) rnd))\n                     (f-bexp (+ bexp (if carry? 1 0))))\n                (+ (* f-bexp 4503599627370496) (scm-band f-sig 4503599627370495))))))))\n(define (scm-s64->f64-u64 s-raw)\n  (let ((s (scm-s64 s-raw)))\n    (if (< s 0)\n        (scm-bor *scm-sign64* (scm-u64->f64-u64 (- 0 s)))\n        (scm-u64->f64-u64 s))))\n(define (scm-f64-u64->s64 u-raw)\n  (let* ((u (scm-u64 u-raw))\n         (sign (if (>= u *scm-sign64*) 1 0))\n         (bexp (scm-band (scm-shr u 52) 2047))\n         (frac (scm-band u 4503599627370495)))\n    (cond\n      ((>= bexp 2047) *scm-sign64*)\n      ((< bexp 1023) 0)\n      (else\n       (let ((p (- bexp 1023))\n             (sig (+ 4503599627370496 frac)))\n         (cond\n           ((and (= sign 1) (= p 63) (= frac 0)) *scm-sign64*)\n           ((>= p 63) *scm-sign64*)\n           (else\n            (let ((mag (if (>= p 52)\n                           (scm-shl sig (- p 52))\n                           (scm-shr sig (- 52 p)))))\n              (scm-u64 (if (= sign 1) (- 0 mag) mag))))))))))\n(define (scm-f64-u64->u64 u-raw)\n  (let* ((u (scm-u64 u-raw))\n         (sign (if (>= u *scm-sign64*) 1 0))\n         (bexp (scm-band (scm-shr u 52) 2047))\n         (frac (scm-band u 4503599627370495)))\n    (cond\n      ((>= bexp 2047) *scm-sign64*)\n      ((< bexp 1023) 0)\n      ((= sign 1) (scm-f64-u64->s64 u))\n      (else\n       (let ((p (- bexp 1023))\n             (sig (+ 4503599627370496 frac)))\n         (if (>= p 64)\n             *scm-sign64*\n             (scm-u64 (if (>= p 52) (scm-shl sig (- p 52)) (scm-shr sig (- 52 p))))))))))\n(define *scm-f64-qnan* 9221120237041090560)\n(define *scm-f64-pinf* 9218868437227405312)\n(define *scm-f64-ninf* 18442240474082181120)\n(define (scm-f64-nan? u) (let ((uu (scm-u64 u))) (and (= (scm-band (scm-shr uu 52) 2047) 2047) (not (= (scm-band uu 4503599627370495) 0)))))\n(define (scm-f64-inf? u) (let ((uu (scm-u64 u))) (and (= (scm-band (scm-shr uu 52) 2047) 2047) (= (scm-band uu 4503599627370495) 0))))\n(define (scm-f64-zero? u) (= (scm-band (scm-u64 u) 9223372036854775807) 0))\n(define (scm-fadd a b) (cond ((or (scm-f64-nan? a) (scm-f64-nan? b)) *scm-f64-qnan*) ((and (scm-f64-inf? a) (scm-f64-inf? b)) (if (= (scm-shr (scm-u64 a) 63) (scm-shr (scm-u64 b) 63)) (scm-u64 a) *scm-f64-qnan*)) ((scm-f64-inf? a) (scm-u64 a)) ((scm-f64-inf? b) (scm-u64 b)) (else (scm-f64->u64 (+ (scm-u64->f64 a) (scm-u64->f64 b))))))\n(define (scm-fsub a b) (scm-fadd a (scm-fneg-f64 b)))\n(define (scm-fmul a b) (cond ((or (scm-f64-nan? a) (scm-f64-nan? b)) *scm-f64-qnan*) ((or (and (scm-f64-inf? a) (scm-f64-zero? b)) (and (scm-f64-zero? a) (scm-f64-inf? b))) *scm-f64-qnan*) ((or (scm-f64-inf? a) (scm-f64-inf? b)) (if (= (scm-shr (scm-u64 a) 63) (scm-shr (scm-u64 b) 63)) *scm-f64-pinf* *scm-f64-ninf*)) (else (scm-f64->u64 (* (scm-u64->f64 a) (scm-u64->f64 b))))))")
  (%scheme-emit-blob! "(define (scm-fdiv a b) (cond ((or (scm-f64-nan? a) (scm-f64-nan? b)) *scm-f64-qnan*) ((and (scm-f64-zero? a) (scm-f64-zero? b)) *scm-f64-qnan*) ((and (scm-f64-inf? a) (scm-f64-inf? b)) *scm-f64-qnan*) ((scm-f64-zero? b) (if (= (scm-shr (scm-u64 a) 63) (scm-shr (scm-u64 b) 63)) *scm-f64-pinf* *scm-f64-ninf*)) ((scm-f64-inf? a) (if (= (scm-shr (scm-u64 a) 63) (scm-shr (scm-u64 b) 63)) *scm-f64-pinf* *scm-f64-ninf*)) ((scm-f64-inf? b) (if (= (scm-shr (scm-u64 a) 63) (scm-shr (scm-u64 b) 63)) 0 *scm-sign64*)) (else (scm-f64->u64 (/ (scm-u64->f64 a) (scm-u64->f64 b))))))\n(define (scm-fneg-f64 a) (scm-bxor (scm-u64 a) *scm-sign64*))\n(define (scm-fneg-f32 a) (scm-f32-u32->f64-u64 (scm-bxor (scm-f64-u64->f32-u32 a) *scm-sign32*)))\n(define (scm-fcmp! flags a b)\n  (if (or (scm-f64-nan? a) (scm-f64-nan? b))\n      (begin (vector-set! flags 0 0) (vector-set! flags 1 0) (vector-set! flags 2 1))\n      (let ((fa (scm-u64->f64 a)) (fb (scm-u64->f64 b)))\n        (vector-set! flags 0 (cond ((< fa fb) 0) ((> fa fb) 2) (else 1)))\n        (vector-set! flags 1 1)\n        (vector-set! flags 2 0))))\n(define (scm-fcmp-oeq a b) (cond ((or (scm-f64-nan? a) (scm-f64-nan? b)) 0) ((and (scm-f64-zero? a) (scm-f64-zero? b)) 1) ((= (scm-u64 a) (scm-u64 b)) 1) (else (if (= (scm-u64->f64 a) (scm-u64->f64 b)) 1 0))))\n(define (scm-fcmp-une a b) (if (= (scm-fcmp-oeq a b) 0) 1 0))\n(define (scm-fcmp-olt a b) (if (or (scm-f64-nan? a) (scm-f64-nan? b)) 0 (if (< (scm-u64->f64 a) (scm-u64->f64 b)) 1 0)))\n(define (scm-fcmp-ole a b) (if (or (scm-f64-nan? a) (scm-f64-nan? b)) 0 (if (<= (scm-u64->f64 a) (scm-u64->f64 b)) 1 0)))\n(define (scm-fcmp-ogt a b) (if (or (scm-f64-nan? a) (scm-f64-nan? b)) 0 (if (> (scm-u64->f64 a) (scm-u64->f64 b)) 1 0)))\n(define (scm-fcmp-oge a b) (if (or (scm-f64-nan? a) (scm-f64-nan? b)) 0 (if (>= (scm-u64->f64 a) (scm-u64->f64 b)) 1 0)))\n(define (scm-load-f32 addr) (scm-f32-u32->f64-u64 (scm-load-u32 addr)))\n(define (scm-store-f32! addr val) (scm-store-u32! addr (scm-f64-u64->f32-u32 val)))\n(define (scm-vadd-i32x2 a b) (+ (scm-u32 (+ (scm-u32 a) (scm-u32 b))) (* (scm-u32 (+ (scm-shr (scm-u64 a) 32) (scm-shr (scm-u64 b) 32))) *scm-two32*)))\n(define (scm-vsub-i32x2 a b) (+ (scm-u32 (- (scm-u32 a) (scm-u32 b))) (* (scm-u32 (- (scm-shr (scm-u64 a) 32) (scm-shr (scm-u64 b) 32))) *scm-two32*)))\n(define *scm-f80-st* (cons '() '()))\n(define (scm-f80->f64-u64 addr)\n  (let* ((sig (scm-load-u64 addr)) (se (scm-load-u16 (+ addr 8)))\n         (sg (scm-shr se 15)) (e15 (scm-band se 32767)) (sh (if (= sg 1) *scm-sign64* 0)))\n    (cond ((= e15 0) sh)\n          ((= e15 32767) (if (= (scm-band sig 9223372036854775807) 0) (scm-bor sh *scm-f64-pinf*) (scm-bor sh (scm-bor *scm-f64-qnan* (scm-band (scm-shr sig 11) 4503599627370495)))))\n          (else (let ((e64 (- e15 15360)))\n                  (cond ((>= e64 2047) (scm-bor sh *scm-f64-pinf*))\n                        ((<= e64 0) sh)\n                        (else (+ (+ sh (* e64 4503599627370496)) (scm-band (scm-shr sig 11) 4503599627370495)))))))))\n(define (scm-f64-u64->f80! addr u-raw)\n  (let* ((u (scm-u64 u-raw)) (sg (if (>= u *scm-sign64*) 1 0))\n         (e11 (scm-band (scm-shr u 52) 2047)) (fr (scm-band u 4503599627370495))\n         (s16 (if (= sg 1) 32768 0)))\n    (cond ((= e11 0) (scm-store-u64! addr 0) (scm-store-u64! (+ addr 8) s16))\n          ((= e11 2047)\n           (scm-store-u64! addr (if (= fr 0) *scm-sign64* (scm-bor 13835058055282163712 (scm-shl fr 11))))\n           (scm-store-u64! (+ addr 8) (scm-bor s16 32767)))\n          (else\n           (scm-store-u64! addr (scm-bor *scm-sign64* (scm-shl fr 11)))\n           (scm-store-u64! (+ addr 8) (scm-bor s16 (+ e11 15360)))))))\n(define (scm-f80-ret-load! addr) (set-car! *scm-f80-st* (cons (cons (scm-load-u64 addr) (scm-load-u16 (+ addr 8))) (car *scm-f80-st*))))\n(define (scm-f80-ret-store! addr) (let* ((st (car *scm-f80-st*)) (v (if (pair? st) (car st) (cons 0 0)))) (if (pair? st) (set-car! *scm-f80-st* (cdr st))) (scm-store-u64! addr (car v)) (scm-store-u64! (+ addr 8) (cdr v))))")
  (if uses-libm?
      (begin
                (%scheme-emit-blob! "(define (scm-libm-fabs fregs) (vector-set! fregs 0 (scm-band (vector-ref fregs 0) 9223372036854775807)))\n(define (scm-libm-sqrt fregs) (let ((u (vector-ref fregs 0))) (cond ((scm-f64-nan? u) (vector-set! fregs 0 *scm-f64-qnan*)) ((scm-f64-zero? u) #f) ((>= (scm-u64 u) *scm-sign64*) (vector-set! fregs 0 *scm-f64-qnan*)) ((scm-f64-inf? u) #f) (else (vector-set! fregs 0 (scm-f64->u64 (sqrt (scm-u64->f64 u))))))))\n(define (scm-libm-floor fregs) (let ((u (vector-ref fregs 0))) (if (or (scm-f64-nan? u) (scm-f64-inf? u)) #f (vector-set! fregs 0 (scm-f64->u64 (floor (scm-u64->f64 u)))))))\n(define (scm-libm-ceil fregs) (let ((u (vector-ref fregs 0))) (if (or (scm-f64-nan? u) (scm-f64-inf? u)) #f (vector-set! fregs 0 (scm-f64->u64 (ceiling (scm-u64->f64 u)))))))\n(define (scm-libm-sin fregs) (let ((u (vector-ref fregs 0))) (vector-set! fregs 0 (if (or (scm-f64-nan? u) (scm-f64-inf? u)) *scm-f64-qnan* (scm-f64->u64 (sin (scm-u64->f64 u)))))))\n(define (scm-libm-cos fregs) (let ((u (vector-ref fregs 0))) (vector-set! fregs 0 (if (or (scm-f64-nan? u) (scm-f64-inf? u)) *scm-f64-qnan* (scm-f64->u64 (cos (scm-u64->f64 u)))))))\n(define (scm-libm-tan fregs) (let ((u (vector-ref fregs 0))) (vector-set! fregs 0 (if (or (scm-f64-nan? u) (scm-f64-inf? u)) *scm-f64-qnan* (scm-f64->u64 (tan (scm-u64->f64 u)))))))\n(define (scm-libm-exp fregs) (let ((u (vector-ref fregs 0))) (if (scm-f64-nan? u) (vector-set! fregs 0 *scm-f64-qnan*) (vector-set! fregs 0 (scm-f64->u64 (exp (scm-u64->f64 u)))))))")
        (emit "(define (scm-libm-log fregs) (let ((u (vector-ref fregs 0))) (cond ((scm-f64-nan? u) (vector-set! fregs 0 *scm-f64-qnan*)) ((scm-f64-zero? u) (vector-set! fregs 0 *scm-f64-ninf*)) ((>= (scm-u64 u) *scm-sign64*) (vector-set! fregs 0 *scm-f64-qnan*)) ((scm-f64-inf? u) #f) (else (vector-set! fregs 0 (scm-f64->u64 (log (scm-u64->f64 u))))))))")))
  (emit ""))

(define (%scheme-emit-bitop-runtime!)
    (%scheme-emit-blob! ";; --- GNU Bitop Helpers ---\n(define (scm-clz-n val bits)\n  (if (= val 0) bits\n      (let loop ((b (- bits 1)) (n 0))\n        (if (< b 0) bits\n            (if (= (scm-band (scm-shr val b) 1) 1) n (loop (- b 1) (+ n 1)))))))\n(define (scm-ctz-n val bits)\n  (if (= val 0) bits\n      (let loop ((x val) (n 0))\n        (if (or (>= n bits) (= (scm-band x 1) 1)) n (loop (scm-shr x 1) (+ n 1))))))\n(define (scm-popcnt-n val bits)\n  (let loop ((x val) (i 0) (acc 0))\n    (if (>= i bits) acc (loop (scm-shr x 1) (+ i 1) (+ acc (scm-band x 1))))))\n(define (scm-clz32 x) (scm-clz-n (scm-u32 x) 32))\n(define (scm-clz64 x) (scm-clz-n (scm-u64 x) 64))\n(define (scm-ctz32 x) (scm-ctz-n (scm-u32 x) 32))\n(define (scm-ctz64 x) (scm-ctz-n (scm-u64 x) 64))\n(define (scm-popcnt32 x) (scm-popcnt-n (scm-u32 x) 32))\n(define (scm-popcnt64 x) (scm-popcnt-n (scm-u64 x) 64))\n(define (scm-bswap16 x) (let ((u (scm-u16 x))) (+ (* (scm-band u 255) 256) (scm-shr u 8))))\n(define (scm-bswap32 x) (let ((u (scm-u32 x))) (+ (+ (* (scm-band u 255) 16777216) (* (scm-band (scm-shr u 8) 255) 65536)) (+ (* (scm-band (scm-shr u 16) 255) 256) (scm-band (scm-shr u 24) 255)))))\n(define (scm-bswap64 x) (let ((u (scm-u64 x))) (+ (* (scm-bswap32 (scm-band u 4294967295)) *scm-two32*) (scm-bswap32 (scm-shr u 32)))))")
  (emit ""))

(define (%scheme-emit-setjmp-runtime!)
    (%scheme-emit-blob! ";; --- call/cc setjmp / longjmp Runtime (CWE-704 / CWE-400) ---\n(define *scm-jmp-magic* 23942352350019584)\n(define *scm-jmp-pool* (cons (make-vector 1024 #f) '()))\n(define *scm-jmp-next* (cons 0 '()))\n(define (scm-c-setjmp! regs fregs k)\n  (let* ((env (scm-check-addr (vector-ref regs 5) 64))\n         (cur-m (scm-load-u64 env))\n         (cur-i (scm-load-u64 (+ env 8)))\n         (existing (if (and (= cur-m *scm-jmp-magic*) (< cur-i 1024)) (vector-ref (car *scm-jmp-pool*) cur-i) #f))\n         (idx (if (and existing (= (vector-ref existing 0) *scm-jmp-magic*) (= (vector-ref existing 1) env))\n                  cur-i\n                  (let ((ni (modulo (car *scm-jmp-next*) 1024)))\n                    (set-car! *scm-jmp-next* (+ ni 1))\n                    ni)))\n         (slot (make-vector 10 0)))\n    (vector-set! slot 0 *scm-jmp-magic*)\n    (vector-set! slot 1 env)\n    (vector-set! slot 2 k)\n    (vector-set! slot 3 (vector-ref regs 1))\n    (vector-set! slot 4 (vector-ref regs 6))\n    (vector-set! slot 5 (vector-ref regs 12))\n    (vector-set! slot 6 (vector-ref regs 13))\n    (vector-set! slot 7 (vector-ref regs 14))\n    (vector-set! slot 8 (vector-ref regs 15))\n    (vector-set! slot 9 (vector-ref regs 7))\n    (vector-set! (car *scm-jmp-pool*) idx slot)\n    (scm-store-u64! env *scm-jmp-magic*)\n    (scm-store-u64! (+ env 8) idx)\n    (scm-store-u64! (+ env 16) (vector-ref regs 1))\n    (scm-store-u64! (+ env 24) (vector-ref regs 6))\n    (scm-store-u64! (+ env 32) (vector-ref regs 12))\n    (scm-store-u64! (+ env 40) (vector-ref regs 13))\n    (scm-store-u64! (+ env 48) (vector-ref regs 7))\n    (scm-store-u64! (+ env 56) (vector-ref regs 15))\n    0))\n(define (scm-c-longjmp! regs)\n  (let* ((env (scm-check-addr (vector-ref regs 5) 64))\n         (m (scm-load-u64 env))\n         (idx (scm-load-u64 (+ env 8)))\n         (saved-rsp (scm-load-u64 (+ env 48)))\n         (slot (if (and (= m *scm-jmp-magic*) (< idx 1024)) (vector-ref (car *scm-jmp-pool*) idx) #f)))\n    (if (or (not slot)\n            (not (= (vector-ref slot 0) *scm-jmp-magic*))\n            (not (= (vector-ref slot 1) env))\n            (not (= (vector-ref slot 9) saved-rsp)))\n        (scm-trap! \"Invalid or uninitialized jmp_buf in longjmp\")\n        (let* ((raw (scm-s32 (vector-ref regs 4)))\n               (nv (if (= raw 0) 1 raw))\n               (k (vector-ref slot 2)))\n          (vector-set! regs 1 (vector-ref slot 3))\n          (vector-set! regs 6 (vector-ref slot 4))\n          (vector-set! regs 12 (vector-ref slot 5))\n          (vector-set! regs 13 (vector-ref slot 6))\n          (vector-set! regs 14 (vector-ref slot 7))\n          (vector-set! regs 15 (vector-ref slot 8))\n          (vector-set! regs 7 (vector-ref slot 9))\n          (k (scm-u64 nv))))))")
  (emit ""))

(define (%scheme-emit-exn-cc-runtime!)
    (%scheme-emit-blob! ";; --- Exceptions, Continuations, Multi-Values & Syscall ---\n(define *scm-handler-stack* (cons '() '()))\n(define *scm-values-count* (cons 1 '()))\n(define *scm-values-buf* (make-vector 64 0))\n(define *scm-cc-table* (cons '() '()))\n(define *scm-cc-seq* (cons 1 '()))\n(define (scm-push-handler! frame-addr thunk saved-sp hval)\n  (set-car! *scm-handler-stack* (cons (list frame-addr thunk saved-sp hval) (car *scm-handler-stack*))))\n(define (scm-pop-handler! frame-addr)\n  (let loop ((hs (car *scm-handler-stack*)))\n    (cond ((null? hs) (set-car! *scm-handler-stack* '()))\n          ((= (car (car hs)) frame-addr) (set-car! *scm-handler-stack* (cdr hs)))\n          (else (loop (cdr hs))))))\n(define (scm-raise! exn-val)\n  (let ((hs (car *scm-handler-stack*)))\n    (if (null? hs)\n        (scm-trap! \"Unhandled Scheme exception\")\n        (let ((entry (car hs)))\n          (set-car! *scm-handler-stack* (cdr hs))\n          ((car (cdr entry)) exn-val)))))\n(define (scm-save-stack-bv sp)\n  (let* ((top (- (scm-mem-size) 64))\n         (base (if (< sp 256) 0 (- sp 256)))\n         (len (if (> top base) (- top base) 0))\n         (bv (make-bytevector len 0)))\n    (let loop ((i 0))\n      (if (< i len)\n          (begin (bytevector-u8-set! bv i (bytevector-u8-ref (scm-mem) (+ base i))) (loop (+ i 1)))))\n    (cons base bv)))\n(define (scm-restore-stack-bv! snap)\n  (let* ((base (car snap)) (bv (cdr snap)) (len (bytevector-length bv)))\n    (let loop ((i 0))\n      (if (< i len)\n          (begin (bytevector-u8-set! (scm-mem) (+ base i) (bytevector-u8-ref bv i)) (loop (+ i 1)))))))\n(define (scm-register-cc! k regs fregs)\n  (let* ((id (car *scm-cc-seq*))\n         (sp (vector-ref regs 7))\n         (snap (scm-save-stack-bv sp))\n         (ptr (scm-alloc! 16 0 regs)))\n    (set-car! *scm-cc-seq* (+ id 1))\n    (scm-store-u64! ptr 0)\n    (scm-store-u64! (+ ptr 8) id)\n    (set-car! *scm-cc-table* (cons (list id k sp snap (car *scm-handler-stack*)) (car *scm-cc-table*)))\n    (+ ptr 1)))\n(define (scm-invoke-cc! regs)\n  (let* ((obj (scm-sub (vector-ref regs 10) 1))\n         (id (scm-load-u64 (+ obj 8)))\n         (hit (assv id (car *scm-cc-table*))))\n    (if (not hit)\n        (scm-trap! \"Invalid continuation object\")\n        (let ((info (cdr hit)))\n          (vector-set! regs 7 (car (cdr info)))\n          (scm-restore-stack-bv! (car (cdr (cdr info))))\n          (set-car! *scm-handler-stack* (car (cdr (cdr (cdr info)))))\n          ((car info) (cons '__scm_cc_resume (vector-ref regs 5)))))))\n(define (scm-syscall! nr a1 a2 a3 a4 a5 a6)\n  (cond\n    ((and (= nr 1) (or (= a1 1) (= a1 2)))\n     (let ((len (scm-u64 a3)) (buf (scm-u64 a2)))\n       (if (> len 0)\n           (let ((p (scm-check-addr buf len)))\n             (let loop ((i 0))\n               (if (< i len)\n                   (begin (write-char (integer->char (bytevector-u8-ref (scm-mem) (+ p i)))) (loop (+ i 1)))))))\n       len))\n    ((or (= nr 60) (= nr 231))\n     (scm-c-exit (scm-u8 a1)))\n    (else (scm-unimpl-slow! \"syscall\"))))")
  (emit ""))

(define (%scheme-emit-libc-runtime!)
    (%scheme-emit-blob! ";; --- Pure Scheme libc Shims (CWE-119/190/400/415/416 Guarded) ---\n(define *scm-errno-addr* 4096)\n(define *scm-alloc-meta* (cons '() '()))\n(define *scm-max-fmt-len* 65536)\n(define (scm-raw-load-u64 a) (+ (+ (+ (bytevector-u8-ref (scm-mem) a) (* (bytevector-u8-ref (scm-mem) (+ a 1)) 256)) (+ (* (bytevector-u8-ref (scm-mem) (+ a 2)) 65536) (* (bytevector-u8-ref (scm-mem) (+ a 3)) 16777216))) (* (+ (+ (bytevector-u8-ref (scm-mem) (+ a 4)) (* (bytevector-u8-ref (scm-mem) (+ a 5)) 256)) (+ (* (bytevector-u8-ref (scm-mem) (+ a 6)) 65536) (* (bytevector-u8-ref (scm-mem) (+ a 7)) 16777216))) *scm-two32*)))\n(define (scm-raw-store-u64! a val) (let ((u (scm-u64 val)) (lo (scm-band (scm-u64 val) 4294967295)) (hi (scm-shr (scm-u64 val) 32))) (bytevector-u8-set! (scm-mem) a (scm-band lo 255)) (bytevector-u8-set! (scm-mem) (+ a 1) (scm-band (scm-shr lo 8) 255)) (bytevector-u8-set! (scm-mem) (+ a 2) (scm-band (scm-shr lo 16) 255)) (bytevector-u8-set! (scm-mem) (+ a 3) (scm-band (scm-shr lo 24) 255)) (bytevector-u8-set! (scm-mem) (+ a 4) (scm-band hi 255)) (bytevector-u8-set! (scm-mem) (+ a 5) (scm-band (scm-shr hi 8) 255)) (bytevector-u8-set! (scm-mem) (+ a 6) (scm-band (scm-shr hi 16) 255)) (bytevector-u8-set! (scm-mem) (+ a 7) (scm-band (scm-shr hi 24) 255))))\n(define (scm-c-malloc-impl bytes zero? regs)\n  (let* ((req (scm-u64 bytes))\n         (body (if (= req 0) 16 (* (quotient (+ req 15) 16) 16)))\n         (total (+ body 32))\n         (base (car *scm-hp*))\n         (ptr (+ base 16))\n         (next (+ base total)))\n    (if (or (< total 32) (>= next (- (vector-ref regs 7) 1024)))\n        (begin (scm-trap! \"Heap exhausted in malloc\") 0)\n        (begin\n          (set-car! *scm-hp* next)\n          (vector-set! regs 12 next)\n          (scm-raw-store-u64! base (if (= req 0) 3 1))\n          (scm-raw-store-u64! (+ base 8) req)\n          (if zero?\n              (let zloop ((i 0)) (if (< i req) (begin (bytevector-u8-set! (scm-mem) (+ ptr i) 0) (zloop (+ i 1))))))\n          (set-car! *scm-alloc-meta* (cons (cons ptr (cons (if (= req 0) 3 1) req)) (car *scm-alloc-meta*)))\n          ptr))))\n(define (scm-c-malloc regs) (scm-c-malloc-impl (vector-ref regs 5) #f regs))\n(define (scm-c-calloc regs)\n  (let ((n (scm-u64 (vector-ref regs 5))) (sz (scm-u64 (vector-ref regs 4))))\n    (if (and (> n 0) (> sz 0) (> n (quotient (scm-mem-size) sz)))\n        (begin (scm-trap! \"Heap allocation overflow in calloc\") 0)\n        (scm-c-malloc-impl (* n sz) #t regs))))\n(define (scm-heap-validate-free! ptr caller)\n  (let ((hit (assv ptr (car *scm-alloc-meta*))))\n    (if (not hit)\n        (begin (scm-trap! (string-append \"Invalid or interior pointer in \" caller)) #f)\n        (let ((st-box (cdr hit)))\n          (if (= (car st-box) 2)\n              (begin (scm-trap! (string-append \"Double free in \" caller)) #f)\n              (let ((rsz (cdr st-box)))\n                (set-car! st-box 2)\n                (scm-raw-store-u64! (- ptr 16) 2)\n                (set-car! *scm-freed-ranges* (cons (cons ptr (+ ptr (if (> rsz 0) rsz 1))) (car *scm-freed-ranges*)))\n                rsz))))))\n(define (scm-c-free regs)\n  (let ((ptr (scm-u64 (vector-ref regs 5))))\n    (if (= ptr 0) 0 (begin (scm-heap-validate-free! ptr \"free\") 0))))\n(define (scm-c-realloc regs)\n  (let ((ptr (scm-u64 (vector-ref regs 5))) (nsz (scm-u64 (vector-ref regs 4))))\n    (cond\n      ((= ptr 0) (scm-c-malloc-impl nsz #f regs))")
  (%scheme-emit-blob! "      ((= nsz 0) (scm-heap-validate-free! ptr \"realloc\") 0)\n      (else\n       (let ((osz (scm-heap-validate-free! ptr \"realloc\")))\n         (if osz\n             (let* ((np (scm-c-malloc-impl nsz #f regs))\n                    (cn (if (< osz nsz) osz nsz)))\n               (let cloop ((i 0)) (if (< i cn) (begin (bytevector-u8-set! (scm-mem) (+ np i) (bytevector-u8-ref (scm-mem) (+ ptr i))) (cloop (+ i 1)))))\n               np)\n             0))))))\n(define (scm-c-memcpy dst src n)\n  (let ((d (scm-u64 dst)) (s (scm-u64 src)) (len (scm-u64 n)))\n    (if (or (= len 0) (= d s))\n        d\n        (let ((dc (scm-check-addr d len)) (sc (scm-check-addr s len)))\n          (if (< dc sc)\n              (let fwd ((i 0)) (if (< i len) (begin (bytevector-u8-set! (scm-mem) (+ dc i) (bytevector-u8-ref (scm-mem) (+ sc i))) (fwd (+ i 1)))))\n              (let bwd ((i (- len 1))) (if (>= i 0) (begin (bytevector-u8-set! (scm-mem) (+ dc i) (bytevector-u8-ref (scm-mem) (+ sc i))) (bwd (- i 1))))))\n          d))))\n(define (scm-c-memset dst c n)\n  (let ((d (scm-u64 dst)) (b (scm-u8 c)) (len (scm-u64 n)))\n    (if (> len 0)\n        (let ((dc (scm-check-addr d len)))\n          (let loop ((i 0)) (if (< i len) (begin (bytevector-u8-set! (scm-mem) (+ dc i) b) (loop (+ i 1)))))))\n    d))\n(define (scm-c-memcmp p1 p2 n)\n  (let ((a (scm-u64 p1)) (b (scm-u64 p2)) (len (scm-u64 n)))\n    (let loop ((i 0))\n      (if (>= i len) 0\n          (let ((b1 (scm-load-u8 (+ a i))) (b2 (scm-load-u8 (+ b i))))\n            (if (= b1 b2) (loop (+ i 1)) (scm-u64 (if (< b1 b2) -1 1))))))))\n(define (scm-c-memchr p c n)\n  (let ((a (scm-u64 p)) (t (scm-u8 c)) (len (scm-u64 n)))\n    (let loop ((i 0))\n      (cond ((>= i len) 0)\n            ((= (scm-load-u8 (+ a i)) t) (+ a i))\n            (else (loop (+ i 1)))))))\n(define (scm-c-strlen s)\n  (let ((a (scm-u64 s)))\n    (let loop ((i 0)) (if (= (scm-load-u8 (+ a i)) 0) i (loop (+ i 1))))))\n(define (scm-c-strcpy dst src)\n  (let ((d (scm-u64 dst)) (s (scm-u64 src)))\n    (let loop ((i 0)) (let ((b (scm-load-u8 (+ s i)))) (scm-store-u8! (+ d i) b) (if (not (= b 0)) (loop (+ i 1)))))\n    d))\n(define (scm-c-strncpy dst src n)\n  (let ((d (scm-u64 dst)) (s (scm-u64 src)) (len (scm-u64 n)))\n    (let loop ((i 0) (ended? #f))\n      (if (< i len)\n          (let* ((b (if ended? 0 (scm-load-u8 (+ s i)))) (e2 (or ended? (= b 0))))\n            (scm-store-u8! (+ d i) b) (loop (+ i 1) e2))))\n    d))\n(define (scm-c-strcat dst src)\n  (let* ((d (scm-u64 dst)) (s (scm-u64 src)) (dl (scm-c-strlen d)))\n    (scm-c-strcpy (+ d dl) s) d))\n(define (scm-c-strcmp s1 s2)\n  (let ((a (scm-u64 s1)) (b (scm-u64 s2)))\n    (let loop ((i 0))\n      (let ((b1 (scm-load-u8 (+ a i))) (b2 (scm-load-u8 (+ b i))))\n        (cond ((and (= b1 0) (= b2 0)) 0)\n              ((= b1 b2) (loop (+ i 1)))\n              (else (scm-u64 (if (< b1 b2) -1 1))))))))\n(define (scm-c-strncmp s1 s2 n)\n  (let ((a (scm-u64 s1)) (b (scm-u64 s2)) (len (scm-u64 n)))\n    (let loop ((i 0))\n      (if (>= i len) 0\n          (let ((b1 (scm-load-u8 (+ a i))) (b2 (scm-load-u8 (+ b i))))\n            (cond ((and (= b1 0) (= b2 0)) 0)\n                  ((= b1 b2) (loop (+ i 1)))\n                  (else (scm-u64 (if (< b1 b2) -1 1)))))))))\n(define (scm-c-strchr s c)\n  (let ((a (scm-u64 s)) (t (scm-u8 c)))\n    (let loop ((i 0)) (let ((b (scm-load-u8 (+ a i)))) (cond ((= b t) (+ a i)) ((= b 0) 0) (else (loop (+ i 1))))))))\n(define (scm-c-strrchr s c)")
  (%scheme-emit-blob! "  (let ((a (scm-u64 s)) (t (scm-u8 c)))\n    (let loop ((i 0) (found 0)) (let* ((b (scm-load-u8 (+ a i))) (nf (if (= b t) (+ a i) found))) (if (= b 0) nf (loop (+ i 1) nf))))))\n(define (scm-c-strstr hay ndl)\n  (let ((h (scm-u64 hay)) (nd (scm-u64 ndl)))\n    (if (= (scm-load-u8 nd) 0) h\n        (let outer ((i 0))\n          (let ((hb (scm-load-u8 (+ h i))))\n            (if (= hb 0) 0\n                (let inner ((j 0))\n                  (let ((nb (scm-load-u8 (+ nd j))))\n                    (cond ((= nb 0) (+ h i))\n                          ((= (scm-load-u8 (+ (+ h i) j)) nb) (inner (+ j 1)))\n                          (else (outer (+ i 1))))))))))))\n(define (scm-cstr-has? addr t)\n  (let loop ((i 0)) (let ((b (scm-load-u8 (+ addr i)))) (cond ((= b 0) #f) ((= b t) #t) (else (loop (+ i 1)))))))\n(define (scm-c-strspn s acc want?)\n  (let ((a (scm-u64 s)) (ac (scm-u64 acc)))\n    (let loop ((i 0)) (let ((b (scm-load-u8 (+ a i)))) (cond ((= b 0) i) ((eq? (scm-cstr-has? ac b) want?) (loop (+ i 1))) (else i))))))\n(define (scm-c-strpbrk s acc)\n  (let ((a (scm-u64 s)) (ac (scm-u64 acc)))\n    (let loop ((i 0)) (let ((b (scm-load-u8 (+ a i)))) (cond ((= b 0) 0) ((scm-cstr-has? ac b) (+ a i)) (else (loop (+ i 1))))))))\n(define (scm-c-isspace? b) (or (= b 32) (= b 9) (= b 10) (= b 11) (= b 12) (= b 13)))\n(define (scm-c-digit b) (cond ((and (>= b 48) (<= b 57)) (- b 48)) ((and (>= b 65) (<= b 90)) (+ 10 (- b 65))) ((and (>= b 97) (<= b 122)) (+ 10 (- b 97))) (else -1)))\n(define (scm-c-strtol nptr endptr base signed? bit64?)\n  (let ((a (scm-u64 nptr)) (ep (scm-u64 endptr)))\n    (let skip ((i 0))\n      (if (scm-c-isspace? (scm-load-u8 (+ a i)))\n          (skip (+ i 1))\n          (let* ((b0 (scm-load-u8 (+ a i)))\n                 (neg? (= b0 45))\n                 (after (if (or neg? (= b0 43)) (+ i 1) i))\n                 (c1 (scm-load-u8 (+ a after)))\n                 (c2 (scm-load-u8 (+ (+ a after) 1)))\n                 (eff-pair (cond ((and (or (= base 0) (= base 16)) (= c1 48) (or (= c2 120) (= c2 88))) (cons 16 (+ after 2)))\n                                 ((and (= base 0) (= c1 48)) (cons 8 (+ after 1)))\n                                 (else (cons (if (= base 0) 10 base) after))))\n                 (eb (car eff-pair)) (ds (cdr eff-pair)))\n            (let loop ((j ds) (acc 0) (any? (and (= eb 8) (> ds after))))\n              (let ((d (scm-c-digit (scm-load-u8 (+ a j)))))\n                (if (and (>= d 0) (< d eb))\n                    (loop (+ j 1) (+ (* acc eb) d) #t)\n                    (let* ((raw (if neg? (- 0 acc) acc))\n                           (res (cond ((and signed? bit64?) (scm-u64 raw)) ((and signed? (not bit64?)) (scm-u64 (scm-s32 raw))) (else (scm-u64 raw)))))\n                      (if (not (= ep 0)) (scm-store-u64! ep (if any? (+ a j) a)))\n                      res)))))))))\n(define (scm-c-read-cstr addr limit)\n  (let ((a (scm-u64 addr)))\n    (let loop ((i 0) (parts '()))\n      (if (and (>= limit 0) (>= i limit))\n          (let j ((ps parts) (acc \"\")) (if (null? ps) acc (j (cdr ps) (string-append (car ps) acc))))\n          (let ((b (scm-load-u8 (+ a i))))\n            (if (= b 0)\n                (let j ((ps parts) (acc \"\")) (if (null? ps) acc (j (cdr ps) (string-append (car ps) acc))))\n                (loop (+ i 1) (cons (string (integer->char b)) parts))))))))\n(define (scm-c-str-upcase s)\n  (let ((n (string-length s)))\n    (let loop ((i 0) (acc \"\"))\n      (if (>= i n) acc")
  (%scheme-emit-blob! "          (let* ((c (char->integer (string-ref s i))) (c2 (if (and (>= c 97) (<= c 122)) (- c 32) c)))\n            (loop (+ i 1) (string-append acc (string (integer->char c2)))))))))\n(define (scm-c-pad s w left? zero? neg?)\n  (let ((sl (string-length s)))\n    (if (<= w sl) s\n        (let* ((pl (- w sl))\n               (pc (if (and zero? (not left?)) #\\0 #\\space))\n               (ps (make-string pl pc)))\n          (cond (left? (string-append s ps))\n                ((and zero? neg? (> sl 0) (char=? (string-ref s 0) #\\-)) (string-append \"-\" ps (substring s 1 sl)))\n                (else (string-append ps s)))))))\n(define (scm-c-next-gp regs ap gst rsp-out)\n  (if ap\n      (let ((gp-off (scm-load-u32 ap)) (ovf (scm-load-u64 (+ ap 8))) (rsa (scm-load-u64 (+ ap 16))))\n        (if (< gp-off 48)\n            (let ((v (scm-load-u64 (+ rsa gp-off)))) (scm-store-u32! ap (+ gp-off 8)) v)\n            (let ((v (scm-load-u64 ovf))) (scm-store-u64! (+ ap 8) (+ ovf 8)) v)))\n      (let ((k (car gst)))\n        (set-car! gst (+ k 1))\n        (cond ((= k 0) (vector-ref regs 5)) ((= k 1) (vector-ref regs 4)) ((= k 2) (vector-ref regs 3))\n              ((= k 3) (vector-ref regs 2)) ((= k 4) (vector-ref regs 8)) ((= k 5) (vector-ref regs 9))\n              (else (let ((si (cdr gst))) (set-cdr! gst (+ si 1)) (scm-load-u64 (+ rsp-out (* si 8)))))))))\n(define (scm-c-next-fp fregs ap fst gst rsp-out)\n  (if ap\n      (let ((fp-off (scm-load-u32 (+ ap 4))) (ovf (scm-load-u64 (+ ap 8))) (rsa (scm-load-u64 (+ ap 16))))\n        (if (< fp-off 176)\n            (let ((v (scm-load-u64 (+ rsa fp-off)))) (scm-store-u32! (+ ap 4) (+ fp-off 16)) v)\n            (let ((v (scm-load-u64 ovf))) (scm-store-u64! (+ ap 8) (+ ovf 8)) v)))\n      (let ((fi (car fst)))\n        (set-car! fst (+ fi 1))\n        (if (< fi 8) (vector-ref fregs fi)\n            (let ((si (cdr gst))) (set-cdr! gst (+ si 1)) (scm-load-u64 (+ rsp-out (* si 8))))))))\n(define (scm-c-format-f64 bits prec)\n  (cond ((scm-f64-nan? bits) \"nan\")\n        ((scm-f64-inf? bits) (if (>= (scm-u64 bits) *scm-sign64*) \"-inf\" \"inf\"))\n        ((< prec 0) (number->string (scm-u64->f64 bits)))\n        (else\n         (let* ((fv (scm-u64->f64 bits))\n                (neg? (>= (scm-u64 bits) *scm-sign64*)) (ax (if neg? (- 0.0 fv) fv))\n                (p (if (> prec 12) 12 prec))\n                (scale (let sl ((k p) (a 1.0)) (if (<= k 0) a (sl (- k 1) (* a 10.0)))))\n                (ip (exact (floor (+ (* ax scale) 0.5))))\n                (sc (exact scale))\n                (wh (quotient ip sc)) (fr (modulo ip sc)))\n           (if (= p 0)\n               (string-append (if neg? \"-\" \"\") (number->string wh))\n               (let ((fs (number->string fr)))\n                 (string-append (if neg? \"-\" \"\") (string-append (number->string wh) (string-append \".\" (string-append (make-string (if (< (string-length fs) p) (- p (string-length fs)) 0) #\\0) fs))))))))))\n(define (scm-c-fmt-spec regs fregs spec w left? zero? prec long? ap gst fst rsp-out)\n  (case spec\n    ((#\\d #\\i) (let* ((r (scm-c-next-gp regs ap gst rsp-out)) (v (if long? (scm-s64 r) (scm-s32 r)))) (scm-c-pad (number->string v) w left? zero? (< v 0))))\n    ((#\\u) (let* ((r (scm-c-next-gp regs ap gst rsp-out)) (v (if long? (scm-u64 r) (scm-u32 r)))) (scm-c-pad (number->string v) w left? zero? #f)))")
  (%scheme-emit-blob! "    ((#\\o) (let* ((r (scm-c-next-gp regs ap gst rsp-out)) (v (if long? (scm-u64 r) (scm-u32 r)))) (scm-c-pad (number->string v 8) w left? zero? #f)))\n    ((#\\x #\\X) (let* ((r (scm-c-next-gp regs ap gst rsp-out)) (v (if long? (scm-u64 r) (scm-u32 r))) (h (number->string v 16))) (scm-c-pad (if (char=? spec #\\X) (scm-c-str-upcase h) h) w left? zero? #f)))\n    ((#\\p) (let ((v (scm-u64 (scm-c-next-gp regs ap gst rsp-out)))) (if (= v 0) (scm-c-pad \"(nil)\" w left? #f #f) (scm-c-pad (string-append \"0x\" (number->string v 16)) w left? zero? #f))))\n    ((#\\c) (scm-c-pad (string (integer->char (scm-u8 (scm-c-next-gp regs ap gst rsp-out)))) w left? #f #f))\n    ((#\\s) (let ((sp (scm-u64 (scm-c-next-gp regs ap gst rsp-out)))) (if (= sp 0) (scm-c-pad \"(null)\" w left? #f #f) (scm-c-pad (scm-c-read-cstr sp (if (>= prec 0) prec *scm-max-fmt-len*)) w left? #f #f))))\n    ((#\\f #\\g #\\e) (let ((bits (scm-c-next-fp fregs ap fst gst rsp-out))) (scm-c-pad (scm-c-format-f64 bits prec) w left? zero? (>= bits *scm-sign64*))))\n    (else (string #\\% spec))))\n(define (scm-c-format regs fregs fmt-addr ap gp-start rsp-out)\n  (let ((fa (scm-u64 fmt-addr)) (gst (cons gp-start 0)) (fst (cons 0 0)) (out-box (cons \"\" '())))\n    (let loop ((i 0))\n      (let ((cb (scm-load-u8 (+ fa i))))\n        (cond ((or (= cb 0) (> (string-length (car out-box)) *scm-max-fmt-len*)) (car out-box))\n              ((not (= cb 37)) (set-car! out-box (string-append (car out-box) (string (integer->char cb)))) (loop (+ i 1)))\n              (else\n               (let ((j0 (+ i 1)))\n                 (if (= (scm-load-u8 (+ fa j0)) 37)\n                     (begin (set-car! out-box (string-append (car out-box) \"%\")) (loop (+ j0 1)))\n                     (let* ((finfo (let fl ((j j0) (l? #f) (z? #f)) (let ((fb (scm-load-u8 (+ fa j)))) (cond ((= fb 45) (fl (+ j 1) #t z?)) ((= fb 48) (fl (+ j 1) l? #t)) ((or (= fb 43) (= fb 32) (= fb 35)) (fl (+ j 1) l? z?)) (else (list j l? z?))))))\n                            (jw (car finfo)) (left? (car (cdr finfo))) (zero? (car (cdr (cdr finfo))))\n                            (wi (if (= (scm-load-u8 (+ fa jw)) 42) (let ((v (scm-s32 (scm-c-next-gp regs ap gst rsp-out)))) (cons (+ jw 1) (if (< v 0) (- 0 v) v))) (let wl ((j jw) (v 0)) (let ((b (scm-load-u8 (+ fa j)))) (if (and (>= b 48) (<= b 57)) (wl (+ j 1) (+ (* v 10) (- b 48))) (cons j v))))))\n                            (jp (car wi)) (w (cdr wi))\n                            (pi (if (= (scm-load-u8 (+ fa jp)) 46) (if (= (scm-load-u8 (+ fa (+ jp 1))) 42) (let ((v (scm-s32 (scm-c-next-gp regs ap gst rsp-out)))) (cons (+ jp 2) v)) (let pl ((j (+ jp 1)) (v 0)) (let ((b (scm-load-u8 (+ fa j)))) (if (and (>= b 48) (<= b 57)) (pl (+ j 1) (+ (* v 10) (- b 48))) (cons j v))))) (cons jp -1)))\n                            (jl (car pi)) (prec (cdr pi))\n                            (li (let ll ((j jl) (lg? #f)) (let ((b (scm-load-u8 (+ fa j)))) (cond ((or (= b 108) (= b 122) (= b 106) (= b 116)) (ll (+ j 1) #t)) ((= b 104) (ll (+ j 1) lg?)) (else (cons j lg?))))))\n                            (js (car li)) (long? (cdr li))\n                            (sp (integer->char (scm-load-u8 (+ fa js))))\n                            (txt (scm-c-fmt-spec regs fregs sp (if (> w 4096) 4096 w) left? zero? prec long? ap gst fst rsp-out)))\n                       (set-car! out-box (string-append (car out-box) txt))\n                       (loop (+ js 1)))))))))))\n(define (scm-c-write-fmt! dst max-sz s)")
  (%scheme-emit-blob! "  (let ((slen (string-length s)) (d (scm-u64 dst)) (mx (scm-u64 max-sz)))\n    (if (> mx 0)\n        (let ((lim (if (< slen (- mx 1)) slen (- mx 1))))\n          (let loop ((i 0)) (if (< i lim) (begin (scm-store-u8! (+ d i) (char->integer (string-ref s i))) (loop (+ i 1)))))\n          (scm-store-u8! (+ d lim) 0)))\n    slen))\n(define (scm-c-printf regs fregs rsp-out) (let ((s (scm-c-format regs fregs (vector-ref regs 5) #f 1 rsp-out))) (display s) (string-length s)))\n(define (scm-c-snprintf regs fregs rsp-out) (scm-c-write-fmt! (vector-ref regs 5) (vector-ref regs 4) (scm-c-format regs fregs (vector-ref regs 3) #f 3 rsp-out)))\n(define (scm-c-sprintf regs fregs rsp-out) (scm-c-write-fmt! (vector-ref regs 5) 1048576 (scm-c-format regs fregs (vector-ref regs 4) #f 2 rsp-out)))\n(define (scm-c-vsnprintf regs fregs) (scm-c-write-fmt! (vector-ref regs 5) (vector-ref regs 4) (scm-c-format regs fregs (vector-ref regs 3) (scm-u64 (vector-ref regs 2)) 0 0)))\n(define (scm-c-vsprintf regs fregs) (scm-c-write-fmt! (vector-ref regs 5) 1048576 (scm-c-format regs fregs (vector-ref regs 4) (scm-u64 (vector-ref regs 3)) 0 0)))\n(define (scm-clone-vec v) (let* ((n (vector-length v)) (o (make-vector n 0))) (let lp ((i 0)) (if (>= i n) o (begin (vector-set! o i (vector-ref v i)) (lp (+ i 1)))))))\n(define (scm-invoke-cmp regs fregs flags cmp-id a b)\n  (let ((fn (if (< cmp-id (vector-length *scm-fn-table*)) (vector-ref *scm-fn-table* cmp-id) #f)))\n    (if (not (procedure? fn))\n        (begin (scm-trap! \"Invalid comparator function pointer in qsort/bsearch\") 0)\n        (let ((sr (scm-clone-vec regs)) (sf (scm-clone-vec fregs)) (sfl (scm-clone-vec flags)) (sp (vector-ref regs 7)))\n          (vector-set! regs 7 (scm-sub sp 64))\n          (vector-set! regs 5 a)\n          (vector-set! regs 4 b)\n          (fn regs fregs flags)\n          (let ((rv (scm-s32 (vector-ref regs 0))))\n            (let lp ((i 0)) (if (< i (vector-length sr)) (begin (vector-set! regs i (vector-ref sr i)) (lp (+ i 1)))))\n            (let lp ((i 0)) (if (< i (vector-length sf)) (begin (vector-set! fregs i (vector-ref sf i)) (lp (+ i 1)))))\n            (let lp ((i 0)) (if (< i (vector-length sfl)) (begin (vector-set! flags i (vector-ref sfl i)) (lp (+ i 1)))))\n            rv)))))\n(define (scm-c-swap! a b sz)\n  (let lp ((k 0)) (if (< k sz) (let ((ba (scm-load-u8 (+ a k))) (bb (scm-load-u8 (+ b k)))) (scm-store-u8! (+ a k) bb) (scm-store-u8! (+ b k) ba) (lp (+ k 1))))))\n(define (scm-c-qsort! regs fregs flags)\n  (let ((base (scm-u64 (vector-ref regs 5))) (nmemb (scm-u64 (vector-ref regs 4))) (esz (scm-u64 (vector-ref regs 3))) (cid (scm-u64 (vector-ref regs 2))))\n    (if (and (> nmemb 1) (> esz 0))\n        (let outer ((i 1))\n          (if (< i nmemb)\n              (let inner ((j i))\n                (if (> j 0)\n                    (let* ((a (+ base (* (- j 1) esz))) (b (+ base (* j esz))))\n                      (if (> (scm-invoke-cmp regs fregs flags cid a b) 0)\n                          (begin (scm-c-swap! a b esz) (inner (- j 1)))\n                          (outer (+ i 1))))\n                    (outer (+ i 1)))))))\n    0))\n(define (scm-c-bsearch regs fregs flags)\n  (let ((key (scm-u64 (vector-ref regs 5))) (base (scm-u64 (vector-ref regs 4))) (nmemb (scm-u64 (vector-ref regs 3))) (esz (scm-u64 (vector-ref regs 2))) (cid (scm-u64 (vector-ref regs 8))))\n    (let loop ((lo 0) (hi (- nmemb 1)))\n      (if (or (> lo hi) (= esz 0)) 0")
  (%scheme-emit-blob! "          (let* ((mid (quotient (+ lo hi) 2)) (elem (+ base (* mid esz))) (c (scm-invoke-cmp regs fregs flags cid key elem)))\n            (cond ((= c 0) elem) ((< c 0) (loop lo (- mid 1))) (else (loop (+ mid 1) hi))))))))\n(define (scm-c-san-trap! regs)\n  (let* ((a (scm-u64 (vector-ref regs 5))) (l (scm-u64 (vector-ref regs 4))) (cl (if (> l 4096) 4096 l)))\n    (scm-trap! (if (= cl 0) \"[proteus-sanitizer] trap\" (scm-c-read-cstr a cl)))))")
  (emit ""))

(define (%scheme-emit-core-arith-constants!)
  (%scheme-emit-blob! "(define *scm-two64* 18446744073709551616)\n(define *scm-sign64* 9223372036854775808)\n(define *scm-two32* 4294967296)\n(define *scm-sign32* 2147483648)\n(define *scm-two16* 65536)\n(define *scm-sign16* 32768)\n(define (scm-pow2 n) (let loop ((k n) (acc 1)) (if (<= k 0) acc (loop (- k 1) (* acc 2)))))"))

(define (%scheme-emit-core-arith-proteus-bitops!)
  (%scheme-emit-blob! "(define (scm-u64 x) (bitwise-and x 18446744073709551615))\n(define (scm-u32 x) (bitwise-and x 4294967295))\n(define (scm-u16 x) (bitwise-and x 65535))\n(define (scm-u8 x) (bitwise-and x 255))\n(define (scm-band a b) (scm-u64 (bitwise-and (scm-u64 a) (scm-u64 b))))\n(define (scm-bor a b) (scm-u64 (bitwise-ior (scm-u64 a) (scm-u64 b))))\n(define (scm-bxor a b) (scm-u64 (bitwise-xor (scm-u64 a) (scm-u64 b))))\n(define (scm-shl a cnt) (scm-u64 (arithmetic-shift (scm-u64 a) (bitwise-and cnt 63))))\n(define (scm-shr a cnt) (scm-u64 (arithmetic-shift (scm-u64 a) (- 0 (bitwise-and cnt 63)))))\n(define (scm-sar a cnt) (scm-u64 (arithmetic-shift (scm-s64 a) (- 0 (bitwise-and cnt 63)))))"))

(define (%scheme-emit-core-arith-portable-bitops!)
  (%scheme-emit-blob! "(define (scm-u64 x) (modulo x *scm-two64*))\n(define (scm-u32 x) (modulo x *scm-two32*))\n(define (scm-u16 x) (modulo x *scm-two16*))\n(define (scm-u8 x) (modulo x 256))\n(define (scm-bit-op a b mode)\n  (let loop ((x (scm-u64 a)) (y (scm-u64 b)) (w 1) (acc 0) (i 0))\n    (if (>= i 64)\n        acc\n        (let* ((bx (modulo x 2))\n               (by (modulo y 2))\n               (br (cond\n                     ((= mode 0) (if (and (= bx 1) (= by 1)) 1 0))\n                     ((= mode 1) (if (or (= bx 1) (= by 1)) 1 0))\n                     (else (if (= bx by) 0 1)))))\n          (loop (quotient x 2) (quotient y 2) (* w 2) (if (= br 1) (+ acc w) acc) (+ i 1))))))\n(define (scm-band a b) (scm-bit-op a b 0))\n(define (scm-bor a b) (scm-bit-op a b 1))\n(define (scm-bxor a b) (scm-bit-op a b 2))\n(define (scm-shl a cnt) (scm-u64 (* (scm-u64 a) (scm-pow2 (modulo cnt 64)))))\n(define (scm-shr a cnt) (let ((u (scm-u64 a)) (d (scm-pow2 (modulo cnt 64)))) (if (< u d) 0 (quotient u d))))\n(define (scm-sar a cnt)\n  (let ((k (modulo cnt 64)) (sv (scm-s64 a)))\n    (if (= k 0)\n        (scm-u64 sv)\n        (let ((d (scm-pow2 k)))\n          (if (>= sv 0)\n              (scm-u64 (if (< sv d) 0 (quotient sv d)))\n              (scm-u64 (quotient (- sv (- d 1)) d)))))))"))

(define (%scheme-emit-core-arith-signed-ops!)
  (%scheme-emit-blob! "(define (scm-s64 x) (let ((u (scm-u64 x))) (if (>= u *scm-sign64*) (- u *scm-two64*) u)))\n(define (scm-s32 x) (let ((u (scm-u32 x))) (if (>= u *scm-sign32*) (- u *scm-two32*) u)))\n(define (scm-s16 x) (let ((u (scm-u16 x))) (if (>= u *scm-sign16*) (- u *scm-two16*) u)))\n(define (scm-s8 x) (let ((u (scm-u8 x))) (if (>= u 128) (- u 256) u)))\n(define (scm-bnot x) (- (- *scm-two64* 1) (scm-u64 x)))\n(define (scm-neg x) (scm-u64 (- 0 (scm-u64 x))))\n(define (scm-add a b) (scm-u64 (+ (scm-u64 a) (scm-u64 b))))\n(define (scm-sub a b) (scm-u64 (- (scm-u64 a) (scm-u64 b))))\n(define (scm-mul a b) (scm-u64 (* (scm-u64 a) (scm-u64 b))))"))

(define (%scheme-emit-core-arith-prelude!)
  (%scheme-emit-core-arith-constants!)
  (emit "(cond-expand")
  (emit "  (proteus")
  (%scheme-emit-core-arith-proteus-bitops!)
  (emit "  )")
  (emit "  (else")
  (%scheme-emit-core-arith-portable-bitops!)
  (emit "  ))")
  (%scheme-emit-core-arith-signed-ops!))

(define (%scheme-emit-arena-runtime-body! sz uses-fp? uses-libm? uses-setjmp? uses-libc? uses-exn-cc? uses-bitops? lib-mode?)
  (let ((need-fp? (or uses-fp? uses-libm? uses-libc?)))
    (emit (string-append "(define *scm-mem-size* (cons " (number->string sz) " '()))"))
    (emit (string-append "(define *scm-null-guard* " (number->string *scheme-backend-null-guard-bytes*) ")"))
    (emit "(define *scm-mem* (cons (make-bytevector (car *scm-mem-size*) 0) '()))")
    (emit "(define (scm-mem) (car *scm-mem*))")
    (emit "(define (scm-mem-size) (car *scm-mem-size*))")
    (emit "(define *scm-sp-top* (cons (- (car *scm-mem-size*) 64) '()))")
    (emit (string-append "(define *scm-hp* (cons " (number->string *scheme-backend-static-base-addr*) " '()))"))
    (%scheme-emit-blob! "(define *scm-freed-ranges* (cons '() '()))\n(define *scm-tls-base* (cons 0 '()))\n(define *scm-fuel* (cons 0 '()))\n")
    ;; Division / remainder (truncate toward zero; INT64_MIN / -1 guarded)
    (%scheme-emit-blob! "(define (scm-idiv64 a b)\n  (let ((sa (scm-s64 a)) (sb (scm-s64 b)))\n    (cond ((= sb 0) (scm-trap! \"Division by zero\"))\n          ((and (= sa -9223372036854775808) (= sb -1)) *scm-sign64*)\n          (else (scm-u64 (quotient sa sb))))))\n(define (scm-irem64 a b)\n  (let ((sa (scm-s64 a)) (sb (scm-s64 b)))\n    (cond ((= sb 0) (scm-trap! \"Remainder by zero\"))\n          ((and (= sa -9223372036854775808) (= sb -1)) 0)\n          (else (scm-u64 (remainder sa sb))))))\n(define (scm-udiv64 a b)\n  (let ((ua (scm-u64 a)) (ub (scm-u64 b)))\n    (if (= ub 0) (scm-trap! \"Unsigned division by zero\") (quotient ua ub))))\n(define (scm-urem64 a b)\n  (let ((ua (scm-u64 a)) (ub (scm-u64 b)))\n    (if (= ub 0) (scm-trap! \"Unsigned remainder by zero\") (remainder ua ub))))\n")
    ;; Traps & minimal I/O helpers (kept outside 0-arg letrec thunks)
    (%scheme-emit-blob! "(define (scm-unimpl-slow! name) (error \"Unsupported runtime slow-path in Scheme backend\" name))\n(define (scm-unimpl-foreign! name) (error \"Unsupported foreign call in Scheme backend\" name))\n(define (scm-trap! msg) (error msg))\n")
    ;; Checked linear memory access (CWE-119 / CWE-125 / CWE-787 / CWE-416)
    (%scheme-emit-blob! "(define (scm-check-freed! ua width)\n  (let loop ((rs (car *scm-freed-ranges*)))\n    (if (pair? rs)\n        (let ((p (car (car rs))) (e (cdr (car rs))))\n          (if (and (< ua e) (> (+ ua width) p))\n              (scm-trap! \"Use-after-free detected in linear memory\")\n              (loop (cdr rs)))))))\n(define (scm-check-addr addr width)\n  (let ((ua (scm-u64 addr)))\n    (if (or (< ua *scm-null-guard*) (> (+ ua width) (scm-mem-size)))\n        (error \"Linear memory out-of-bounds or NULL access\" ua width)\n        (begin (if (pair? (car *scm-freed-ranges*)) (scm-check-freed! ua width)) ua))))\n(define (scm-load-u8 addr) (bytevector-u8-ref (scm-mem) (scm-check-addr addr 1)))\n(define (scm-load-s8 addr) (scm-s8 (scm-load-u8 addr)))\n(define (scm-load-u16 addr)\n  (let ((a (scm-check-addr addr 2)))\n    (+ (bytevector-u8-ref (scm-mem) a) (* (bytevector-u8-ref (scm-mem) (+ a 1)) 256))))\n(define (scm-load-s16 addr) (scm-s16 (scm-load-u16 addr)))\n(define (scm-load-u32 addr)\n  (let ((a (scm-check-addr addr 4)))\n    (+ (+ (bytevector-u8-ref (scm-mem) a) (* (bytevector-u8-ref (scm-mem) (+ a 1)) 256))\n       (+ (* (bytevector-u8-ref (scm-mem) (+ a 2)) 65536) (* (bytevector-u8-ref (scm-mem) (+ a 3)) 16777216)))))\n(define (scm-load-s32 addr) (scm-s32 (scm-load-u32 addr)))\n(define (scm-load-u64 addr)\n  (let ((a (scm-check-addr addr 8)))\n    (+ (scm-load-u32 a) (* (scm-load-u32 (+ a 4)) *scm-two32*))))\n(define (scm-load-s64 addr) (scm-s64 (scm-load-u64 addr)))\n(define (scm-store-u8! addr val) (bytevector-u8-set! (scm-mem) (scm-check-addr addr 1) (scm-u8 val)))\n(define (scm-store-u16! addr val)\n  (let ((a (scm-check-addr addr 2)) (u (scm-u16 val)))\n    (bytevector-u8-set! (scm-mem) a (modulo u 256))\n    (bytevector-u8-set! (scm-mem) (+ a 1) (modulo (quotient u 256) 256))))\n(define (scm-store-u32! addr val)\n  (let ((a (scm-check-addr addr 4)) (u (scm-u32 val)))\n    (bytevector-u8-set! (scm-mem) a (modulo u 256))\n    (bytevector-u8-set! (scm-mem) (+ a 1) (modulo (quotient u 256) 256))\n    (bytevector-u8-set! (scm-mem) (+ a 2) (modulo (quotient u 65536) 256))\n    (bytevector-u8-set! (scm-mem) (+ a 3) (modulo (quotient u 16777216) 256))))\n(define (scm-store-u64! addr val)\n  (let ((a (scm-check-addr addr 8)) (u (scm-u64 val)))\n    (scm-store-u32! a (scm-band u 4294967295))\n    (scm-store-u32! (+ a 4) (scm-shr u 32))))\n(define (scm-init-bytes! addr bs)\n  (let loop ((p addr) (xs bs))\n    (if (pair? xs) (begin (scm-store-u8! p (car xs)) (loop (+ p 1) (cdr xs))))))\n(define (scm-alloc! bytes tag regs)\n  (let* ((aligned (* (quotient (+ bytes 15) 16) 16))\n         (ptr (car *scm-hp*))\n         (next (+ ptr (if (> aligned 0) aligned 16))))\n    (if (>= next (- (vector-ref regs 7) 1024))\n        (scm-trap! \"Linear memory heap exhausted\")\n        (begin (set-car! *scm-hp* next) (vector-set! regs 12 next) (+ ptr tag)))))\n")
    ;; Flags & condition predicates (PF=1 means unordered NaN: ZF=1, CF=1, PF=1)
    (%scheme-emit-blob! "(define (scm-make-flags) (make-vector 3 0))\n(define (scm-set-cmp! flags a b)\n  (vector-set! flags 0 (scm-u64 a))\n  (vector-set! flags 1 (scm-u64 b))\n  (vector-set! flags 2 0))\n(define (scm-cc? flags cc)\n  (let ((s1 (vector-ref flags 0)) (s2 (vector-ref flags 1)) (pf (vector-ref flags 2)))\n    (if (not (= pf 0))\n        (case cc\n          ((je sete jb setb jbe setbe jp jpe) #t)\n          ((jne setne ja seta jae setae jnp jpo) #f)\n          ((jl setl jle setle) #f)\n          ((jg setg jge setge) #f)\n          (else #f))\n        (case cc\n          ((je sete) (= s1 s2))\n          ((jne setne) (not (= s1 s2)))\n          ((jl setl) (< (scm-s64 s1) (scm-s64 s2)))\n          ((jle setle) (<= (scm-s64 s1) (scm-s64 s2)))\n          ((jg setg) (> (scm-s64 s1) (scm-s64 s2)))\n          ((jge setge) (>= (scm-s64 s1) (scm-s64 s2)))\n          ((jb setb) (< s1 s2))\n          ((jbe setbe) (<= s1 s2))\n          ((ja seta) (> s1 s2))\n          ((jae setae) (>= s1 s2))\n          ((jp jpe) #f)\n          ((jnp jpo) #t)\n          (else (scm-trap! \"Unknown condition code\"))))))\n")
    ;; Register file builders (16 GPRs + 16 FPRs storing exact IEEE-754 u64 bits)
    (%scheme-emit-blob! "(define (scm-make-regs n-slots)\n  (let ((r (make-vector (if (> n-slots 16) n-slots 16) 0))\n        (sp0 (car *scm-sp-top*)))\n    (vector-set! r 6 sp0)\n    (vector-set! r 7 sp0)\n    (vector-set! r 12 (car *scm-hp*))\n    (vector-set! r 14 (- sp0 1024))\n    r))\n(define (scm-make-fregs) (make-vector 32 0))\n")
    ;; Minimal core I/O shims (library mode avoids process-context exit)
    (%scheme-emit-blob! "(define (scm-c-putchar ch) (let ((b (scm-u8 ch))) (write-char (integer->char b)) b))\n(define (scm-c-puts addr)\n  (let loop ((p (scm-u64 addr)))\n    (let ((b (scm-load-u8 p)))\n      (if (= b 0) (begin (newline) 0) (begin (write-char (integer->char b)) (loop (+ p 1)))))))\n")
    (if lib-mode?
        (emit "(define (scm-c-exit code) (error \"Library called exit\" (scm-u8 code)))")
        (emit "(define (scm-c-exit code) (exit (scm-u8 code)))"))
    (%scheme-emit-blob! "(define (scm-proteus-write-char v) (write-char (integer->char (scm-u8 (scm-sar v 8)))) 63)\n(define (scm-proteus-write-string v)\n  (let* ((ptr (- (scm-u64 v) 3)) (len (scm-load-u64 ptr)))\n    (let loop ((i 0))\n      (if (< i len) (begin (write-char (integer->char (scm-load-u8 (+ (+ ptr 8) i)))) (loop (+ i 1)))))\n    63))\n(define (scm-decode-val v depth)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (scm-s64 (scm-sar u 2)))\n      ((= u 47) #f)\n      ((= u 111) #t)\n      ((= u 63) '())\n      ((= (modulo u 256) 14) (integer->char (scm-u8 (scm-sar u 8))))\n      ((and (= (modulo u 8) 3) (>= (- u 3) *scm-null-guard*) (<= (+ (- u 3) 8) (scm-mem-size)))\n       (let* ((ptr (- u 3))\n              (raw-len (scm-load-u64 ptr))\n              (max-len (- (scm-mem-size) (+ ptr 8)))\n              (lim (if (< raw-len 65536) raw-len 65536))\n              (len (if (< lim max-len) lim max-len))\n              (out (open-output-string)))\n         (let loop ((i 0))\n           (if (< i len)\n               (begin (write-char (integer->char (scm-load-u8 (+ (+ ptr 8) i))) out) (loop (+ i 1)))\n               (get-output-string out)))))\n      ((and (> depth 0) (= (modulo u 8) 1) (>= (- u 9) *scm-null-guard*) (<= (+ (- u 9) 24) (scm-mem-size)) (= (scm-load-u64 (- u 9)) 4196356))\n       (cons (scm-decode-val (scm-load-u64 (- u 1)) (- depth 1))\n             (scm-decode-val (scm-load-u64 (+ u 7)) (- depth 1))))\n      ((and (> depth 0) (= (modulo u 8) 5) (>= (- u 13) *scm-null-guard*) (<= (+ (- u 13) 16) (scm-mem-size)))\n       (let* ((ptr (- u 13))\n              (raw-len (quotient (scm-load-u64 (+ ptr 8)) 4))\n              (max-len (quotient (- (scm-mem-size) (+ ptr 16)) 8))\n              (lim (if (< raw-len 4096) raw-len 4096))\n              (len (if (< lim max-len) lim max-len))\n              (vec (make-vector len #f)))\n         (let loop ((i 0))\n           (if (< i len)\n               (begin (vector-set! vec i (scm-decode-val (scm-load-u64 (+ (+ ptr 16) (* i 8))) (- depth 1))) (loop (+ i 1)))\n               vec))))\n      ((and (= (modulo u 8) 7) (>= (- u 15) *scm-null-guard*) (<= (+ (- u 15) 16) (scm-mem-size)))\n       (let* ((ptr (- u 15))\n              (raw-len (quotient (scm-load-u64 (+ ptr 8)) 4))\n              (max-len (- (scm-mem-size) (+ ptr 16)))\n              (lim (if (< raw-len 65536) raw-len 65536))\n              (len (if (< lim max-len) lim max-len))\n              (bv (make-bytevector len 0)))\n         (let loop ((i 0))\n           (if (< i len)\n               (begin (bytevector-u8-set! bv i (scm-load-u8 (+ (+ ptr 16) i))) (loop (+ i 1)))\n               bv))))\n      (else u))))\n(define (scm-decode-value v) (scm-decode-val v 16))\n(define (scm-proteus-display v) (display (scm-decode-value v)) 63)\n(define (scm-proteus-write v) (write (scm-decode-value v)) 63)\n(define (scm-proteus-newline) (newline) 63)\n(define (scm-proteus-write-u8 v) (write-char (integer->char (scm-u8 (scm-s64 (scm-sar v 2))))) 63)\n(define (scm-print-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (display (scm-s64 (scm-sar u 2))) (newline))\n      ((= u 47) (display \"#f\") (newline))\n      ((= u 111) (display \"#t\") (newline))\n      ((= u 63) (display \"()\") (newline))\n      ((= (modulo u 256) 14) (write (integer->char (scm-u8 (scm-sar u 8)))) (newline))\n      (else (display (scm-decode-value u)) (newline)))))\n")
    ;; Optional feature-gated runtime sections (lightweight tree-shaking)
    (if need-fp? (%scheme-emit-fp-runtime! uses-libm?))
    (if uses-bitops? (%scheme-emit-bitop-runtime!))
    (if uses-setjmp? (%scheme-emit-setjmp-runtime!))
    (if uses-exn-cc? (%scheme-emit-exn-cc-runtime!))
    (if uses-libc? (%scheme-emit-libc-runtime!))))

(define (scheme-emit-runtime-header-opts! mem-size uses-fp? uses-libm? uses-setjmp? uses-libc? uses-exn-cc? uses-bitops?)
  (let ((sz (if (and (integer? mem-size) (> mem-size 16384))
                mem-size
                *scheme-backend-default-mem-bytes*)))
    (emit ";;; Generated by Proteus R7RS-small Scheme Backend (Phase S1)")
    (if uses-libm?
        (emit "(import (scheme base) (scheme write) (scheme process-context) (scheme inexact))")
        (emit "(import (scheme base) (scheme write) (scheme process-context))"))
    (emit "")
    (%scheme-emit-core-arith-prelude!)
    (%scheme-emit-arena-runtime-body! sz uses-fp? uses-libm? uses-setjmp? uses-libc? uses-exn-cc? uses-bitops? #f)))

(define (scheme-emit-library-runtime-body! mem-size uses-fp? uses-libm? uses-setjmp? uses-libc? uses-exn-cc? uses-bitops?)
  (let ((sz (if (and (integer? mem-size) (> mem-size 16384))
                mem-size
                *scheme-backend-default-mem-bytes*)))
    (%scheme-emit-core-arith-constants!)
    (%scheme-emit-core-arith-signed-ops!)
    (%scheme-emit-arena-runtime-body! sz uses-fp? uses-libm? uses-setjmp? uses-libc? uses-exn-cc? uses-bitops? #t)))

(define (scheme-emit-runtime-header! mem-size)
  (scheme-emit-runtime-header-opts! mem-size #t #t #t #t #t #t))

;; -----------------------------------------------------------------------
;; 3. Fine-Grained Dependency-Closure Runtime Tree-Shaking (Issue #1308)
;;    SSOT: extracts (define ...) forms directly from the sub-emitters
;;    above (zero text duplication, zero missing dependency edges).
;; -----------------------------------------------------------------------

(define (scheme-capture-emitted-lines thunk)
  (let ((prev (get-emit-line-sink))
        (buf (cons '() '())))
    (set-emit-line-sink! (lambda (line) (set-car! buf (cons line (car buf)))))
    (guard (ex (else
                (set-emit-line-sink! prev)
                (raise ex)))
      (thunk))
    (set-emit-line-sink! prev)
    (reverse (car buf))))

(define (%scheme-join-lines-pair xs)
  (let loop ((cur xs) (acc '()))
    (cond
      ((null? cur) (reverse acc))
      ((null? (cdr cur)) (reverse (cons (car cur) acc)))
      (else
       (loop (cddr cur)
             (cons (string-append (car cur) (string-append "\n" (cadr cur))) acc))))))

(define (%scheme-join-lines lines)
  (let ((strs (let lp ((xs lines) (acc '()))
                (if (null? xs)
                    (reverse acc)
                    (lp (cdr xs) (cons (if (string? (car xs)) (car xs) "") acc))))))
    (cond
      ((null? strs) "")
      (else
       (let reduce ((cur strs))
         (if (null? (cdr cur))
             (car cur)
             (reduce (%scheme-join-lines-pair cur))))))))

(define (%scheme-ident-delim? ch)
  (or (char<=? ch #\space)
      (char=? ch #\()
      (char=? ch #\))
      (char=? ch #\[)
      (char=? ch #\])
      (char=? ch #\")
      (char=? ch #\;)
      (char=? ch #\')
      (char=? ch #\`)))

(define (%scheme-str-starts-with-at? s idx pfx)
  (let ((slen (string-length s))
        (plen (string-length pfx)))
    (if (> (+ idx plen) slen)
        #f
        (let loop ((k 0))
          (cond
            ((>= k plen) #t)
            ((char=? (string-ref s (+ idx k)) (string-ref pfx k)) (loop (+ k 1)))
            (else #f))))))

(define (%scheme-add-unique-sym! box sym)
  (if (not (memq sym (car box)))
      (set-car! box (cons sym (car box)))))

(define (scheme-scan-runtime-refs lines)
  (let ((refs-box (cons '() '()))
        (pctx-box (cons #f '())))
    (let line-loop ((ls lines))
      (if (pair? ls)
          (begin
            (let* ((s (if (string? (car ls)) (car ls) ""))
                   (len (string-length s)))
              (let ch-loop ((i 0) (in-str? #f))
                (if (< i len)
                    (let ((c (string-ref s i)))
                      (cond
                        (in-str?
                         (cond
                           ((char=? c #\\) (ch-loop (+ i 2) #t))
                           ((char=? c #\") (ch-loop (+ i 1) #f))
                           (else (ch-loop (+ i 1) #t))))
                        ((char=? c #\;)
                         (let cmt-loop ((j (+ i 1)))
                           (cond
                             ((>= j len) #f)
                             ((char=? (string-ref s j) #\newline) (ch-loop (+ j 1) #f))
                             (else (cmt-loop (+ j 1))))))
                        ((char=? c #\") (ch-loop (+ i 1) #t))
                        ((and (char=? c #\#) (< (+ i 1) len) (char=? (string-ref s (+ i 1)) #\\))
                         (if (and (< (+ i 2) len) (not (%scheme-ident-delim? (string-ref s (+ i 2)))))
                             (let skip ((j (+ i 3)))
                               (if (and (< j len) (not (%scheme-ident-delim? (string-ref s j))))
                                   (skip (+ j 1))
                                   (ch-loop j #f)))
                             (ch-loop (+ i 3) #f)))
                        ((%scheme-ident-delim? c) (ch-loop (+ i 1) #f))
                        (else
                         (let end-loop ((j (+ i 1)))
                           (if (and (< j len) (not (%scheme-ident-delim? (string-ref s j))))
                               (end-loop (+ j 1))
                               (begin
                                 (if (or (%scheme-str-starts-with-at? s i "scm-")
                                         (%scheme-str-starts-with-at? s i "*scm-"))
                                     (%scheme-add-unique-sym! refs-box (string->symbol (substring s i j)))
                                     (let ((tok-len (- j i)))
                                       (cond
                                         ((and (= tok-len 4) (%scheme-str-starts-with-at? s i "exit"))
                                          (set-car! pctx-box #t))
                                         ((and (= tok-len 24) (%scheme-str-starts-with-at? s i "get-environment-variable"))
                                          (set-car! pctx-box #t)))))
                                 (ch-loop j #f))))))))))
            (line-loop (cdr ls)))))
    (cons (car refs-box) (car pctx-box))))

(define (%scheme-extract-defined-sym form-str)
  (let ((len (string-length form-str)))
    (let skip-open ((i 0))
      (cond
        ((>= i len) #f)
        ((or (char<=? (string-ref form-str i) #\space)
             (char=? (string-ref form-str i) #\())
         (skip-open (+ i 1)))
        (else
         (if (not (%scheme-str-starts-with-at? form-str i "define"))
             #f
             (let skip-ws ((j (+ i 6)))
               (cond
                 ((>= j len) #f)
                 ((char<=? (string-ref form-str j) #\space) (skip-ws (+ j 1)))
                 (else
                  (let ((ns (if (char=? (string-ref form-str j) #\()
                                (let skip-ws2 ((k (+ j 1)))
                                  (if (and (< k len) (char<=? (string-ref form-str k) #\space))
                                      (skip-ws2 (+ k 1))
                                      k))
                                j)))
                    (let name-end ((m ns))
                      (if (and (< m len) (not (%scheme-ident-delim? (string-ref form-str m))))
                          (name-end (+ m 1))
                          (if (> m ns)
                              (string->symbol (substring form-str ns m))
                              #f)))))))))))))

(define (%scheme-split-top-forms text)
  (let ((len (string-length text)))
    (let loop ((i 0) (depth 0) (start -1) (in-str? #f) (in-cmt? #f) (acc '()))
      (if (>= i len)
          (reverse acc)
          (let ((c (string-ref text i)))
            (cond
              (in-cmt?
               (loop (+ i 1) depth start #f (not (char=? c #\newline)) acc))
              (in-str?
               (cond
                 ((char=? c #\\) (loop (+ i 2) depth start #t #f acc))
                 ((char=? c #\") (loop (+ i 1) depth start #f #f acc))
                 (else (loop (+ i 1) depth start #t #f acc))))
              ((char=? c #\;)
               (loop (+ i 1) depth start #f #t acc))
              ((char=? c #\")
               (loop (+ i 1) depth start #t #f acc))
              ((and (char=? c #\#) (< (+ i 1) len) (char=? (string-ref text (+ i 1)) #\\))
               (if (and (< (+ i 2) len) (not (%scheme-ident-delim? (string-ref text (+ i 2)))))
                   (let skip ((j (+ i 3)))
                     (if (and (< j len) (not (%scheme-ident-delim? (string-ref text j))))
                         (skip (+ j 1))
                         (loop j depth start #f #f acc)))
                   (loop (+ i 3) depth start #f #f acc)))
              ((char=? c #\()
               (loop (+ i 1) (+ depth 1) (if (= depth 0) i start) #f #f acc))
              ((char=? c #\))
               (let ((nd (- depth 1)))
                 (if (and (= nd 0) (>= start 0))
                     (let* ((fstr (substring text start (+ i 1)))
                            (sym (%scheme-extract-defined-sym fstr)))
                       (loop (+ i 1) 0 -1 #f #f
                             (if sym (cons (cons sym fstr) acc) acc)))
                     (loop (+ i 1) (if (< nd 0) 0 nd) start #f #f acc))))
              (else
               (loop (+ i 1) depth start #f #f acc))))))))

(define (%scheme-capture-forms thunk)
  (%scheme-split-top-forms (%scheme-join-lines (scheme-capture-emitted-lines thunk))))

(define (%scheme-union-sym-lists a b)
  (let loop ((xs b) (acc a))
    (if (null? xs)
        acc
        (loop (cdr xs) (if (memq (car xs) acc) acc (cons (car xs) acc))))))

(define (%scheme-override-forms base overrides)
  (let* ((ov-syms (let lp ((os overrides) (acc '()))
                    (if (null? os) acc (lp (cdr os) (cons (caar os) acc)))))
         (kept (let lp ((bs base) (acc '()))
                 (cond ((null? bs) (reverse acc))
                       ((memq (caar bs) ov-syms) (lp (cdr bs) acc))
                       (else (lp (cdr bs) (cons (car bs) acc)))))))
    (append kept overrides)))

(define *scheme-bitop-cond-syms*
  '(scm-u64 scm-u32 scm-u16 scm-u8 scm-bit-op scm-band scm-bor scm-bxor scm-shl scm-shr scm-sar))

(define *scheme-inexact-libm-syms*
  '(scm-libm-sqrt scm-libm-sin scm-libm-cos scm-libm-tan scm-libm-exp scm-libm-log))

;; Entry format: (sym deps-list kind . payload)
;;   kind 'single    -> payload = form-str
;;   kind 'cond-both -> payload = (cons proteus-str portable-str)
;;   kind 'cond-else -> payload = portable-str
(define (%scheme-build-runtime-entries mem-size lib-mode? extra-entries)
  (let* ((const-forms (%scheme-capture-forms %scheme-emit-core-arith-constants!))
         (prot-forms (%scheme-capture-forms %scheme-emit-core-arith-proteus-bitops!))
         (port-forms (%scheme-capture-forms %scheme-emit-core-arith-portable-bitops!))
         (signed-forms (%scheme-capture-forms %scheme-emit-core-arith-signed-ops!))
         (arena-forms (if mem-size
                          (%scheme-capture-forms
                           (lambda ()
                             (%scheme-emit-arena-runtime-body! mem-size #t #t #t #t #t #t lib-mode?)))
                          '()))
         (mk-single (lambda (pair)
                      (let* ((sym (car pair))
                             (s (cdr pair))
                             (deps (car (scheme-scan-runtime-refs (list s)))))
                        (cons sym (cons deps (cons 'single s))))))
         (const-entries (map mk-single const-forms))
         (cond-entries
          (let loop ((ps port-forms) (acc '()))
            (if (null? ps)
                (reverse acc)
                (let* ((sym (caar ps))
                       (port-s (cdar ps))
                       (prot-hit (assq sym prot-forms))
                       (port-deps (car (scheme-scan-runtime-refs (list port-s))))
                       (prot-deps (if prot-hit (car (scheme-scan-runtime-refs (list (cdr prot-hit)))) '()))
                       (deps (%scheme-union-sym-lists port-deps prot-deps)))
                  (loop (cdr ps)
                        (cons (if prot-hit
                                  (cons sym (cons deps (cons 'cond-both (cons (cdr prot-hit) port-s))))
                                  (cons sym (cons deps (cons 'cond-else port-s))))
                              acc))))))
         (base-tail (append signed-forms arena-forms))
         (tail-forms (if (pair? extra-entries)
                         (%scheme-override-forms base-tail extra-entries)
                         base-tail))
         (tail-entries (map mk-single tail-forms)))
    (append const-entries (append cond-entries tail-entries))))

(define (%scheme-rt-enqueue-list syms entries live q)
  (let loop ((xs syms) (cur-live live) (cur-q q))
    (if (null? xs)
        (cons cur-live cur-q)
        (let ((s (car xs)))
          (if (and (assq s entries) (not (memq s cur-live)))
              (loop (cdr xs) (cons s cur-live) (cons s cur-q))
              (loop (cdr xs) cur-live cur-q))))))

(define (%scheme-runtime-closure seed-syms entries)
  (let ((init (%scheme-rt-enqueue-list seed-syms entries '() '())))
    (let bfs ((live (car init)) (q (cdr init)))
      (if (null? q)
          live
          (let* ((sym (car q))
                 (rest (cdr q))
                 (ent (assq sym entries)))
            (if ent
                (let ((next (%scheme-rt-enqueue-list (cadr ent) entries live rest)))
                  (bfs (car next) (cdr next)))
                (bfs live rest)))))))

(define (%scheme-any-memq? candidates set-list)
  (let loop ((xs candidates))
    (cond
      ((null? xs) #f)
      ((memq (car xs) set-list) #t)
      (else (loop (cdr xs))))))

(define (scheme-compute-treeshaken-plan mem-size lib-mode? seed-syms extra-entries has-process-ctx?)
  (let* ((entries (%scheme-build-runtime-entries mem-size lib-mode? extra-entries))
         (live (%scheme-runtime-closure seed-syms entries))
         (need-inexact? (%scheme-any-memq? *scheme-inexact-libm-syms* live))
         (need-pctx? (and (not lib-mode?) (or has-process-ctx? (memq 'scm-c-exit live))))
         (need-bitops? (%scheme-any-memq? *scheme-bitop-cond-syms* live)))
    (list (cons 'entries entries)
          (cons 'live live)
          (cons 'need-inexact? need-inexact?)
          (cons 'need-pctx? need-pctx?)
          (cons 'need-bitops? need-bitops?))))

(define (scheme-emit-treeshaken-entries! plan)
  (let* ((entries (cdr (assq 'entries plan)))
         (live (cdr (assq 'live plan)))
         (need-bitops? (cdr (assq 'need-bitops? plan))))
    ;; 1. Core constants before cond-expand
    (let loop ((es entries))
      (if (pair? es)
          (let ((e (car es)))
            (if (and (eq? (caddr e) 'single)
                     (memq (car e) '(*scm-two64* *scm-sign64* *scm-two32* *scm-sign32* *scm-two16* *scm-sign16* scm-pow2))
                     (memq (car e) live))
                (%scheme-emit-blob! (cdddr e)))
            (loop (cdr es)))))
    ;; 2. Minimal cond-expand bitops (proteus native bitwise vs pure R7RS portable)
    (if need-bitops?
        (begin
          (emit "(cond-expand")
          (emit "  (proteus")
          (let ploop ((es entries))
            (if (pair? es)
                (let ((e (car es)))
                  (if (and (eq? (caddr e) 'cond-both) (memq (car e) live))
                      (%scheme-emit-blob! (car (cdddr e))))
                  (ploop (cdr es)))))
          (emit "  )")
          (emit "  (else")
          (let qloop ((es entries))
            (if (pair? es)
                (let ((e (car es)))
                  (if (memq (car e) live)
                      (cond
                        ((eq? (caddr e) 'cond-both) (%scheme-emit-blob! (cdr (cdddr e))))
                        ((eq? (caddr e) 'cond-else) (%scheme-emit-blob! (cdddr e)))))
                  (qloop (cdr es)))))
          (emit "  ))")))
    ;; 3. All remaining retained definitions in original topological order
    (let rloop ((es entries))
      (if (pair? es)
          (let ((e (car es)))
            (if (and (eq? (caddr e) 'single)
                     (not (memq (car e) '(*scm-two64* *scm-sign64* *scm-two32* *scm-sign32* *scm-two16* *scm-sign16* scm-pow2)))
                     (memq (car e) live))
                (%scheme-emit-blob! (cdddr e)))
            (rloop (cdr es)))))
    (emit "")))

(define (scheme-emit-treeshaken-runtime! mem-size lib-mode? seed-syms extra-entries has-process-ctx?)
  (let* ((sz (if mem-size
                 (if (and (integer? mem-size) (> mem-size 16384))
                     mem-size
                     *scheme-backend-default-mem-bytes*)
                 #f))
         (plan (scheme-compute-treeshaken-plan sz lib-mode? seed-syms extra-entries has-process-ctx?))
         (need-inexact? (cdr (assq 'need-inexact? plan)))
         (need-pctx? (cdr (assq 'need-pctx? plan))))
    (if (not lib-mode?)
        (begin
          (if sz
              (emit ";;; Generated by Proteus R7RS-small Scheme Backend (Phase S1, --dce-output)")
              (begin
                (emit ";;; Generated by Proteus R7RS-small Scheme Backend (Phase S3: --target=scheme-high, --dce-output)")
                (emit ";;; Pure-functional high-level output (no linear memory, no regs/fregs vectors)")))
          (emit (string-append "(import (scheme base) (scheme write)"
                               (if need-pctx? " (scheme process-context)" "")
                               (if need-inexact? " (scheme inexact)" "")
                               ")"))
          (emit "")))
    (scheme-emit-treeshaken-entries! plan)))
