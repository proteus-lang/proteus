;;; =======================================================================
;;; Proteus Direct Cogen Meta-Generator (3rd Futamura Projection)
;;; Conforms to DSN-33-21 §2.3, DSN-33-22 & Issue #1398
;;; =======================================================================
;;; Provides:
;;; - Declarative meta-specification <cogen-meta-spec> & validation
;;;   (CWE-20 / CWE-94 / CWE-400 Fail-Closed)
;;; - SSOT value representation resolution from value_repr.scm
;;;   ('tagging | 'nan-boxing | 'raw-c)
;;; - Standalone specialized Direct Cogen Scheme source synthesis with
;;;   compile-time runtime-model branch evaporation
;;; - Branch evaporation verifier (COGEN-META-EVAP-001)
;;; - Hybrid IR boundary verifier (COGEN-META-BOUNDARY-001, always
;;;   Fail-Closed regardless of *verifier-level*)
;;; - Specialized Direct Cogen procedure builder for futamura-third-projection
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Security Hard Limits & Whitelists (CWE-20 / CWE-94 / CWE-400)
;;; -----------------------------------------------------------------------

(define *cogen-meta-max-fuel* 16384)
(define *cogen-meta-max-depth* 128)
(define *cogen-meta-max-rules* 256)
(define *cogen-meta-max-source-bytes* 262144)

(define *cmg-allowed-value-reprs* '(tagging nan-boxing raw-c))
(define *cmg-allowed-bta-lattices* '(4-level psds-field strict-static))
(define *cmg-allowed-target-irs* '(lir-tree production-anf production-mir-ssa production-lir))
(define *cmg-builtin-picopass-rules*
  '(fold-const-arith elim-dead-if elim-redundant-let unbox-fixnum-arith fold-psds-field))
(define *cmg-allowed-emit-kinds*
  '(const-fold dead-branch identity-op box-elide slot-forward))

(define *cmg-allowed-lir-tree-tags*
  '(LIR-CONST LIR-SLOT-REF LIR-SLOT-SET! LIR-BINOP LIR-UNOP
    LIR-IF LIR-SEQ LIR-CALL LIR-RETURN))

(define *cmg-backend-phys-regs*
  '(%rax %rbx %rcx %rdx %rsi %rdi %rbp %rsp
    %r8 %r9 %r10 %r11 %r12 %r13 %r14 %r15
    %x0 %x1 %x29 %x30 %sp_el0))

(define *cmg-backend-mach-ops*
  '(movq addq subq imulq idivq retq syscall callq jmp stp ldp blr))

(define *cmg-backend-abi-tags*
  '(%elf-section %dwarf-die %reloc %mach-prologue %mach-epilogue))

(define (%cmg-ok val) (list 'ok val))
(define (%cmg-err code msg detail) (list 'err code msg detail))
(define (%cmg-err? res) (and (pair? res) (eq? (car res) 'err)))
(define (%cmg-ok? res) (and (pair? res) (eq? (car res) 'ok)))

(define (%cmg-exact-pos-int? x)
  (and (integer? x) (exact? x) (> x 0)))

(define (%cmg-ascii-alpha? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))))

(define (%cmg-ascii-ident-char? c)
  (or (%cmg-ascii-alpha? c)
      (and (char>=? c #\0) (char<=? c #\9))
      (char=? c #\-)
      (char=? c #\_)))

;;; Strict identifier whitelist (CWE-94 defense):
;;; Symbol or non-empty string, length 1..64, leading ASCII letter,
;;; remaining characters in [a-zA-Z0-9_-].
(define (%cmg-valid-ident? x)
  (let ((s (cond ((symbol? x) (symbol->string x))
                 ((string? x) x)
                 (else #f))))
    (if (not s)
        #f
        (let ((len (string-length s)))
          (if (or (= len 0) (> len 64))
              #f
              (if (not (%cmg-ascii-alpha? (string-ref s 0)))
                  #f
                  (let loop ((i 1))
                    (cond
                      ((>= i len) #t)
                      ((%cmg-ascii-ident-char? (string-ref s i))
                       (loop (+ i 1)))
                      (else #f)))))))))

(define (%cmg-ident->string x)
  (if (symbol? x) (symbol->string x) x))

(define (%cmg-join-lines lines)
  (let loop ((xs lines) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs)
              (if (string=? acc "")
                  (car xs)
                  (string-append acc (string-append "\n" (car xs))))))))

(define (%cmg-consume-fuel! fuel-box n)
  (let ((rem (- (car fuel-box) n)))
    (set-car! fuel-box rem)
    (>= rem 0)))

(define (%cmg-list-length-bounded lst max-len)
  (let loop ((xs lst) (n 0))
    (cond
      ((null? xs) n)
      ((not (pair? xs)) #f)
      ((>= n max-len) 'overflow)
      (else (loop (cdr xs) (+ n 1))))))

;;; -----------------------------------------------------------------------
;;; 2. <cogen-meta-spec> Structure & Fail-Closed Validation
;;; -----------------------------------------------------------------------

(define (make-cogen-meta-spec-with-limits name value-repr bta-lattice target-ir picopass-rules
                                          fuel-limit depth-limit max-source-bytes)
  (list 'cogen-meta-spec name value-repr bta-lattice target-ir picopass-rules
        fuel-limit depth-limit max-source-bytes))

(define make-cogen-meta-spec
  (case-lambda
    ((name value-repr bta-lattice target-ir picopass-rules)
     (make-cogen-meta-spec-with-limits name value-repr bta-lattice target-ir picopass-rules
                                       *cogen-meta-max-fuel*
                                       *cogen-meta-max-depth*
                                       *cogen-meta-max-source-bytes*))
    ((name value-repr bta-lattice target-ir picopass-rules limits)
     (let ((fuel (if (pair? limits) (car limits) *cogen-meta-max-fuel*))
           (depth (if (and (pair? limits) (pair? (cdr limits))) (cadr limits) *cogen-meta-max-depth*))
           (maxb (if (and (pair? limits) (pair? (cdr limits)) (pair? (cddr limits)))
                     (caddr limits) *cogen-meta-max-source-bytes*)))
       (make-cogen-meta-spec-with-limits name value-repr bta-lattice target-ir picopass-rules
                                         fuel depth maxb)))))

(define (cogen-meta-spec? x)
  (and (pair? x)
       (eq? (car x) 'cogen-meta-spec)
       (pair? (cdr x))
       (pair? (cddr x))
       (pair? (cdddr x))
       (pair? (cddddr x))
       (let ((t (cdr (cddddr x))))
         (and (pair? t)
              (pair? (cdr t))
              (pair? (cddr t))
              (pair? (cdddr t))
              (null? (cddddr t))))))

(define (cogen-meta-spec-name s) (list-ref s 1))
(define (cogen-meta-spec-value-repr s) (list-ref s 2))
(define (cogen-meta-spec-bta-lattice s) (list-ref s 3))
(define (cogen-meta-spec-target-ir s) (list-ref s 4))
(define (cogen-meta-spec-picopass-rules s) (list-ref s 5))
(define (cogen-meta-spec-fuel-limit s) (list-ref s 6))
(define (cogen-meta-spec-depth-limit s) (list-ref s 7))
(define (cogen-meta-spec-max-source-bytes s) (list-ref s 8))

(define (runtime-model->cogen-meta-spec runtime-model)
  (cond
    ((eq? runtime-model 'tagging)
     (%cmg-ok (make-cogen-meta-spec 'proteus-cogen-tagging
                                    'tagging '4-level 'lir-tree '())))
    ((eq? runtime-model 'nan-boxing)
     (%cmg-ok (make-cogen-meta-spec 'proteus-cogen-nan-boxing
                                    'nan-boxing 'psds-field 'lir-tree '())))
    ((eq? runtime-model 'raw-c)
     (%cmg-ok (make-cogen-meta-spec 'proteus-cogen-raw-c
                                    'raw-c 'strict-static 'production-mir-ssa '())))
    (else
     (%cmg-err 'COGEN-META-001
               "Invalid runtime-model for cogen meta spec (expected tagging|nan-boxing|raw-c)"
               runtime-model))))

(define (%cmg-validate-single-rule rule)
  (cond
    ((symbol? rule)
     (cond
       ((not (%cmg-valid-ident? rule))
        (%cmg-err 'COGEN-META-004
                  "Unsafe picopass rule identifier (CWE-94)"
                  rule))
       ((memq rule *cmg-builtin-picopass-rules*)
        (%cmg-ok rule))
       ((nanopass-lookup-lir-rule rule)
        (%cmg-ok rule))
       (else
        (%cmg-err 'COGEN-META-003
                  "Unknown or unregistered picopass rule in cogen meta spec"
                  rule))))
    ((and (pair? rule)
          (eq? (car rule) 'picopass-rule)
          (pair? (cdr rule))
          (pair? (cddr rule))
          (pair? (cdddr rule))
          (null? (cddddr rule)))
     (let ((rname (list-ref rule 1))
           (pat-head (list-ref rule 2))
           (emit-kind (list-ref rule 3)))
       (cond
         ((not (%cmg-valid-ident? rname))
          (%cmg-err 'COGEN-META-004
                    "Unsafe inline picopass-rule name (CWE-94)"
                    rname))
         ((not (%cmg-valid-ident? pat-head))
          (%cmg-err 'COGEN-META-004
                    "Unsafe inline picopass-rule pattern head (CWE-94)"
                    pat-head))
         ((not (memq emit-kind *cmg-allowed-emit-kinds*))
          (%cmg-err 'COGEN-META-003
                    "Invalid inline picopass-rule emit-kind"
                    emit-kind))
         (else
          (%cmg-ok rule)))))
    (else
     (%cmg-err 'COGEN-META-003
               "Malformed picopass rule entry in cogen meta spec"
               rule))))

(define (validate-cogen-meta-spec spec)
  (cond
    ((not (cogen-meta-spec? spec))
     (%cmg-err 'COGEN-META-001 "Expected <cogen-meta-spec>" spec))
    ((not (%cmg-valid-ident? (cogen-meta-spec-name spec)))
     (%cmg-err 'COGEN-META-004
               "Unsafe module name in cogen meta spec (CWE-94)"
               (cogen-meta-spec-name spec)))
    ((not (memq (cogen-meta-spec-value-repr spec) *cmg-allowed-value-reprs*))
     (%cmg-err 'COGEN-META-001
               "Invalid value-repr (expected tagging|nan-boxing|raw-c)"
               (cogen-meta-spec-value-repr spec)))
    ((not (memq (cogen-meta-spec-bta-lattice spec) *cmg-allowed-bta-lattices*))
     (%cmg-err 'COGEN-META-002
               "Invalid bta-lattice (expected 4-level|psds-field|strict-static)"
               (cogen-meta-spec-bta-lattice spec)))
    ((not (memq (cogen-meta-spec-target-ir spec) *cmg-allowed-target-irs*))
     (%cmg-err 'COGEN-META-003
               "Invalid target-ir (expected lir-tree|production-anf|production-mir-ssa|production-lir)"
               (cogen-meta-spec-target-ir spec)))
    ((let ((fuel (cogen-meta-spec-fuel-limit spec)))
       (not (and (%cmg-exact-pos-int? fuel) (<= fuel *cogen-meta-max-fuel*))))
     (%cmg-err 'COGEN-META-400
               "fuel-limit out of allowed bounds [1, 16384] (CWE-400)"
               (cogen-meta-spec-fuel-limit spec)))
    ((let ((depth (cogen-meta-spec-depth-limit spec)))
       (not (and (%cmg-exact-pos-int? depth) (<= depth *cogen-meta-max-depth*))))
     (%cmg-err 'COGEN-META-400
               "depth-limit out of allowed bounds [1, 128] (CWE-400)"
               (cogen-meta-spec-depth-limit spec)))
    ((let ((maxb (cogen-meta-spec-max-source-bytes spec)))
       (not (and (%cmg-exact-pos-int? maxb) (<= maxb *cogen-meta-max-source-bytes*))))
     (%cmg-err 'COGEN-META-400
               "max-source-bytes out of allowed bounds [1, 262144] (CWE-400)"
               (cogen-meta-spec-max-source-bytes spec)))
    (else
     (let* ((rules (cogen-meta-spec-picopass-rules spec))
            (rlen (%cmg-list-length-bounded rules *cogen-meta-max-rules*)))
       (cond
         ((eq? rlen 'overflow)
          (%cmg-err 'COGEN-META-400
                    "picopass-rules count exceeds *cogen-meta-max-rules* (256, CWE-400)"
                    *cogen-meta-max-rules*))
         ((not rlen)
          (%cmg-err 'COGEN-META-003
                    "picopass-rules must be a proper list"
                    rules))
         (else
          (let loop ((rs rules))
            (if (null? rs)
                (%cmg-ok spec)
                (let ((vr (%cmg-validate-single-rule (car rs))))
                  (if (%cmg-err? vr)
                      vr
                      (loop (cdr rs))))))))))))

(define (%cmg-normalize-meta-spec meta-spec-or-model)
  (cond
    ((cogen-meta-spec? meta-spec-or-model)
     (validate-cogen-meta-spec meta-spec-or-model))
    ((symbol? meta-spec-or-model)
     (let ((ms (runtime-model->cogen-meta-spec meta-spec-or-model)))
       (if (%cmg-err? ms)
           ms
           (validate-cogen-meta-spec (cadr ms)))))
    (else
     (%cmg-err 'COGEN-META-001
               "Expected <cogen-meta-spec> or runtime-model symbol"
               meta-spec-or-model))))

;;; -----------------------------------------------------------------------
;;; 3. Value Representation SSOT Resolution (CWE-843 Defense)
;;; -----------------------------------------------------------------------

(define (%cmg-alist-val alist key default-val)
  (let ((e (assq key alist)))
    (if e (cdr e) default-val)))

(define (cogen-meta-resolve-value-repr value-repr)
  (cond
    ((eq? value-repr 'tagging)
     (guard (ex (else (%cmg-err 'COGEN-META-001 "value-repr SSOT validation failed for tagging" ex)))
       (validate-value-repr repr:guest-3bit-tagged)
       (let ((consts (repr-runtime-constant-alist repr:guest-3bit-tagged)))
         (%cmg-ok
          (list
           (cons 'model 'tagging)
           (cons 'word-bits 64)
           (cons 'fixnum-shift (%cmg-alist-val consts '*fixnum-shift* 3))
           (cons 'fixnum-tag (%cmg-alist-val consts '*fixnum-tag* 0))
           (cons 'tag-mask (%cmg-alist-val consts '*pair-mask* 7))
           (cons 'fixnum-min (repr-fixnum-min-with repr:guest-3bit-tagged))
           (cons 'fixnum-max (repr-fixnum-max-with repr:guest-3bit-tagged))
           (cons 'pair-tag (repr-heap-tag-with 'pair repr:guest-3bit-tagged))
           (cons 'closure-tag (repr-heap-tag-with 'closure repr:guest-3bit-tagged))
           (cons 'vector-tag (repr-heap-tag-with 'vector repr:guest-3bit-tagged))
           (cons 'special-tag (value-repr-prop repr:guest-3bit-tagged 'immediates ':special-tag 7)))))))
    ((eq? value-repr 'nan-boxing)
     (guard (ex (else (%cmg-err 'COGEN-META-001 "value-repr SSOT validation failed for nan-boxing" ex)))
       (validate-value-repr repr:nan-boxing-64bit)
       (%cmg-ok
        (list
         (cons 'model 'nan-boxing)
         (cons 'word-bits 64)
         (cons 'nan-base (repr-nan-box-base-with repr:nan-boxing-64bit))
         (cons 'payload-mask (repr-nan-box-payload-mask-with repr:nan-boxing-64bit))
         (cons 'tag-unit (repr-nan-box-tag-unit-with repr:nan-boxing-64bit))
         (cons 'subtag-flonum (repr-nan-box-subtag-with 'flonum repr:nan-boxing-64bit))
         (cons 'subtag-int32 (repr-nan-box-subtag-with 'fixnum repr:nan-boxing-64bit))
         (cons 'subtag-imm (repr-nan-box-subtag-with 'imm repr:nan-boxing-64bit))
         (cons 'subtag-ptr (repr-nan-box-subtag-with 'pointer repr:nan-boxing-64bit))))))
    ((eq? value-repr 'raw-c)
     (%cmg-ok
      (list
       (cons 'model 'raw-c)
       (cons 'word-bits 64)
       (cons 'tag-bits 0)
       (cons 'tag-mask 0)
       (cons 'fixnum-shift 0)
       (cons 'align 8)
       (cons 'boxed 0))))
    (else
     (%cmg-err 'COGEN-META-001
               "Unsupported value-repr for SSOT resolution"
               value-repr))))

;;; -----------------------------------------------------------------------
;;; 4. Standalone Specialized Direct Cogen Source Synthesis
;;; -----------------------------------------------------------------------

(define (%cmg-emit-repr-lines value-repr repr-alist)
  (cond
    ((eq? value-repr 'tagging)
     (let ((fx-shift (%cmg-alist-val repr-alist 'fixnum-shift 3))
           (tag-mask (%cmg-alist-val repr-alist 'tag-mask 7))
           (fx-min (%cmg-alist-val repr-alist 'fixnum-min -1152921504606846976))
           (fx-max (%cmg-alist-val repr-alist 'fixnum-max 1152921504606846975))
           (pair-tag (%cmg-alist-val repr-alist 'pair-tag 1))
           (closure-tag (%cmg-alist-val repr-alist 'closure-tag 3))
           (vec-tag (%cmg-alist-val repr-alist 'vector-tag 4))
           (spec-tag (%cmg-alist-val repr-alist 'special-tag 7)))
       (list
        (string-append "(define COGEN-FIXNUM-SHIFT " (number->string fx-shift) ")")
        (string-append "(define COGEN-TAG-MASK " (number->string tag-mask) ")")
        (string-append "(define COGEN-FIXNUM-MIN " (number->string fx-min) ")")
        (string-append "(define COGEN-FIXNUM-MAX " (number->string fx-max) ")")
        (string-append "(define COGEN-TAG-PAIR " (number->string pair-tag) ")")
        (string-append "(define COGEN-TAG-CLOSURE " (number->string closure-tag) ")")
        (string-append "(define COGEN-TAG-VECTOR " (number->string vec-tag) ")")
        (string-append "(define COGEN-TAG-SPECIAL " (number->string spec-tag) ")")
        "(define (cogen-specialized-pack-int n)"
        "  (if (or (< n COGEN-FIXNUM-MIN) (> n COGEN-FIXNUM-MAX))"
        "      (error \"COGEN-PACK-OVERFLOW: fixnum out of 61-bit range\" n)"
        "      (arithmetic-shift n COGEN-FIXNUM-SHIFT)))"
        "(define (cogen-specialized-unpack-int v)"
        "  (if (= (bitwise-and v COGEN-TAG-MASK) 0)"
        "      (arithmetic-shift v (- 0 COGEN-FIXNUM-SHIFT))"
        "      (error \"COGEN-UNPACK-TYPE: expected 3-bit tagged fixnum\" v)))")))
    ((eq? value-repr 'nan-boxing)
     (let ((base (%cmg-alist-val repr-alist 'nan-base 0))
           (pmask (%cmg-alist-val repr-alist 'payload-mask 281474976710655))
           (tunit (%cmg-alist-val repr-alist 'tag-unit 281474976710656))
           (st-int (%cmg-alist-val repr-alist 'subtag-int32 1))
           (st-imm (%cmg-alist-val repr-alist 'subtag-imm 2))
           (st-ptr (%cmg-alist-val repr-alist 'subtag-ptr 3)))
       (list
        (string-append "(define COGEN-NAN-BASE " (number->string base) ")")
        (string-append "(define COGEN-NAN-PAYLOAD-MASK " (number->string pmask) ")")
        (string-append "(define COGEN-NAN-TAG-UNIT " (number->string tunit) ")")
        (string-append "(define COGEN-NAN-SUBTAG-INT32 " (number->string st-int) ")")
        (string-append "(define COGEN-NAN-SUBTAG-IMM " (number->string st-imm) ")")
        (string-append "(define COGEN-NAN-SUBTAG-PTR " (number->string st-ptr) ")")
        "(define (cogen-specialized-pack-int n)"
        "  (if (or (< n -2147483648) (> n 2147483647))"
        "      (error \"COGEN-PACK-OVERFLOW: int32 out of range\" n)"
        "      (let ((u32 (if (< n 0) (+ n 4294967296) n)))"
        "        (+ (+ COGEN-NAN-BASE (* COGEN-NAN-SUBTAG-INT32 COGEN-NAN-TAG-UNIT)) u32))))"
        "(define (cogen-specialized-unpack-int v)"
        "  (let ((p (bitwise-and v 4294967295)))"
        "    (if (>= p 2147483648) (- p 4294967296) p)))")))
    (else
     (let ((wbits (%cmg-alist-val repr-alist 'word-bits 64))
           (align (%cmg-alist-val repr-alist 'align 8)))
       (list
        (string-append "(define COGEN-RAW-WORD-BITS " (number->string wbits) ")")
        (string-append "(define COGEN-RAW-ALIGN " (number->string align) ")")
        "(define (cogen-specialized-pack-int n) n)"
        "(define (cogen-specialized-unpack-int v) v)")))))

(define (%cmg-emit-bta-lines bta-lattice)
  (cond
    ((eq? bta-lattice '4-level)
     (list
      "(define (cogen-specialized-bta-static? expr)"
      "  (or (number? expr) (boolean? expr) (string? expr)))"))
    ((eq? bta-lattice 'psds-field)
     (list
      "(define (cogen-specialized-bta-static? expr)"
      "  (or (number? expr) (boolean? expr) (string? expr)"
      "      (and (pair? expr) (eq? (car expr) 'psds-static))))"))
    (else
     (list
      "(define (cogen-specialized-bta-static? expr)"
      "  (or (number? expr) (boolean? expr) (string? expr)"
      "      (and (pair? expr) (eq? (car expr) 'quote))))"))))

(define (%cmg-emit-picopass-clause rule fuel-box)
  (if (not (%cmg-consume-fuel! fuel-box 1))
      #f
      (cond
        ((eq? rule 'fold-const-arith)
         (list
          "        ((and (eq? (car n) 'LIR-BINOP)"
          "              (pair? (cdr n)) (pair? (cddr n)) (pair? (cdddr n))"
          "              (pair? (caddr n)) (eq? (car (caddr n)) 'LIR-CONST)"
          "              (pair? (cadddr n)) (eq? (car (cadddr n)) 'LIR-CONST)"
          "              (number? (cadr (caddr n))) (number? (cadr (cadddr n))))"
          "         (let ((op (cadr n)) (a (cadr (caddr n))) (b (cadr (cadddr n))))"
          "           (cond ((eq? op '+) (list 'LIR-CONST (+ a b)))"
          "                 ((eq? op '-) (list 'LIR-CONST (- a b)))"
          "                 ((eq? op '*) (list 'LIR-CONST (* a b)))"
          "                 ((and (eq? op '/) (not (= b 0))) (list 'LIR-CONST (quotient a b)))"
          "                 ((and (eq? op '%) (not (= b 0))) (list 'LIR-CONST (modulo a b)))"
          "                 (else n))))"))
        ((eq? rule 'elim-dead-if)
         (list
          "        ((and (eq? (car n) 'LIR-IF)"
          "              (pair? (cdr n)) (pair? (cddr n)) (pair? (cdddr n))"
          "              (pair? (cadr n)) (eq? (car (cadr n)) 'LIR-CONST))"
          "         (if (and (cadr (cadr n)) (not (eq? (cadr (cadr n)) 0)))"
          "             (caddr n)"
          "             (cadddr n)))"))
        ((eq? rule 'elim-redundant-let)
         (list
          "        ((and (eq? (car n) 'LIR-SEQ) (pair? (cdr n)) (pair? (cadr n)) (null? (cdadr n)))"
          "         (caadr n))"))
        ((eq? rule 'unbox-fixnum-arith)
         (list
          "        ((and (eq? (car n) 'LIR-UNOP) (pair? (cdr n)) (eq? (cadr n) 'identity) (pair? (cddr n)))"
          "         (caddr n))"))
        ((eq? rule 'fold-psds-field)
         (list
          "        ((and (eq? (car n) 'LIR-CALL) (pair? (cdr n)) (eq? (cadr n) 'psds-field-const)"
          "              (pair? (cddr n)) (pair? (caddr n)) (null? (cdr (caddr n))))"
          "         (car (caddr n)))"))
        ((and (pair? rule) (eq? (car rule) 'picopass-rule))
         (let ((phead (%cmg-ident->string (list-ref rule 2)))
               (ekind (list-ref rule 3)))
           (cond
             ((eq? ekind 'identity-op)
              (list
               (string-append "        ((and (eq? (car n) '" phead ") (pair? (cdr n)) (null? (cddr n))) (cadr n))")))
             ((eq? ekind 'dead-branch)
              (list
               (string-append "        ((and (eq? (car n) '" phead ") (pair? (cdr n)) (pair? (cddr n)) (pair? (cdddr n))"
                              " (pair? (cadr n)) (eq? (car (cadr n)) 'LIR-CONST))"
                              " (if (and (cadr (cadr n)) (not (eq? (cadr (cadr n)) 0))) (caddr n) (cadddr n)))")))
             ((eq? ekind 'const-fold)
              (list
               (string-append "        ((and (eq? (car n) '" phead ") (pair? (cdr n)) (pair? (cadr n))"
                              " (eq? (car (cadr n)) 'LIR-CONST)) (cadr n))")))
             ((eq? ekind 'box-elide)
              (list
               (string-append "        ((and (eq? (car n) '" phead ") (pair? (cdr n))) (cadr n))")))
             (else
              (list
               (string-append "        ((and (eq? (car n) '" phead ") (pair? (cdr n))) (cadr n))"))))))
        (else
         (list)))))

(define (%cmg-emit-picopass-lines mod-name rules fuel-limit depth-limit fuel-box)
  (let* ((rw-fn (string-append mod-name "-picopass-rewrite"))
         (clauses
          (let loop ((rs rules) (acc '()))
            (cond
              ((null? rs) acc)
              (else
               (let ((c (%cmg-emit-picopass-clause (car rs) fuel-box)))
                 (if (not c)
                     #f
                     (loop (cdr rs) (append acc c)))))))))
    (if (not clauses)
        #f
        (append
         (append
          (list
           (string-append "(define (" rw-fn " node depth)")
           (string-append "  (if (or (> depth " (number->string depth-limit) ") (not (pair? node)))")
           "      node"
           "      (let ((n (cons (car node)"
           (string-append "                     (map (lambda (c) (" rw-fn " c (+ depth 1))) (cdr node)))))")
           "        (cond")
          clauses)
         (list
          "          (else n)))))"
          (string-append "(define (" mod-name "-apply-picopass node)")
          (string-append "  (let loop ((cur node) (fuel " (number->string fuel-limit) "))")
          "    (if (<= fuel 0)"
          "        cur"
          (string-append "        (let ((nxt (" rw-fn " cur 0)))")
          "          (if (equal? nxt cur) cur (loop nxt (- fuel 1)))))))")))))

(define (%cmg-emit-target-lines mod-name target-ir)
  (let ((derive-fn (string-append mod-name "-derive-compiler"))
        (apply-fn (string-append mod-name "-apply-picopass")))
    (cond
      ((eq? target-ir 'lir-tree)
       (list
        (string-append "(define (" derive-fn " interp-spec)")
        "  (lambda (expr gfd)"
        (string-append "    (" apply-fn " (cogen-lower-ast expr interp-spec gfd #f 0))))")))
      ((eq? target-ir 'production-anf)
       (list
        (string-append "(define (" derive-fn " interp-spec)")
        "  (lambda (expr gfd)"
        "    (let ((res (residual-anf->production-anf expr)))"
        "      (if (stage-csp-error? res) res res))))"))
      ((eq? target-ir 'production-mir-ssa)
       (list
        (string-append "(define (" derive-fn " interp-spec)")
        "  (lambda (expr gfd)"
        "    (cogen-compile-residual-to-mir-ssa expr)))"))
      (else
       (list
        (string-append "(define (" derive-fn " interp-spec)")
        "  (lambda (expr gfd)"
        "    (cogen-compile-residual-to-production-lir expr)))")))))

(define (%cmg-source-parens-balanced? s)
  (let ((len (string-length s)))
    (let loop ((i 0) (depth 0) (in-str? #f) (in-comment? #f) (esc? #f))
      (if (>= i len)
          (and (= depth 0) (not in-str?))
          (let ((c (string-ref s i)))
            (cond
              (in-comment?
               (loop (+ i 1) depth #f (not (char=? c #\newline)) #f))
              (in-str?
               (cond
                 (esc? (loop (+ i 1) depth #t #f #f))
                 ((char=? c #\\) (loop (+ i 1) depth #t #f #t))
                 ((char=? c #\") (loop (+ i 1) depth #f #f #f))
                 (else (loop (+ i 1) depth #t #f #f))))
              ((char=? c #\;)
               (loop (+ i 1) depth #f #t #f))
              ((char=? c #\")
               (loop (+ i 1) depth #t #f #f))
              ((char=? c #\()
               (loop (+ i 1) (+ depth 1) #f #f #f))
              ((char=? c #\))
               (if (<= depth 0)
                   #f
                   (loop (+ i 1) (- depth 1) #f #f #f)))
              (else
               (loop (+ i 1) depth #f #f #f))))))))

(define (futamura-third-projection-synthesize-source meta-spec-or-model)
  (let ((vspec (%cmg-normalize-meta-spec meta-spec-or-model)))
    (if (%cmg-err? vspec)
        vspec
        (let* ((spec (cadr vspec))
               (name-str (%cmg-ident->string (cogen-meta-spec-name spec)))
               (vrepr (cogen-meta-spec-value-repr spec))
               (bta (cogen-meta-spec-bta-lattice spec))
               (tgt (cogen-meta-spec-target-ir spec))
               (rules (cogen-meta-spec-picopass-rules spec))
               (fuel-lim (cogen-meta-spec-fuel-limit spec))
               (depth-lim (cogen-meta-spec-depth-limit spec))
               (max-bytes (cogen-meta-spec-max-source-bytes spec))
               (vres (cogen-meta-resolve-value-repr vrepr)))
          (if (%cmg-err? vres)
              vres
              (let* ((fuel-box (cons fuel-lim '()))
                     (repr-alist (cadr vres))
                     (hdr-lines
                      (list
                       (string-append ";;; Synthesized Specialized Direct Cogen Module: " name-str)
                       (string-append ";;; Generated by futamura-third-projection (Issue #1398)")
                       (string-append ";;; Value Repr: " (symbol->string vrepr)
                                      " | BTA: " (symbol->string bta)
                                      " | Target IR: " (symbol->string tgt))
                       (string-append "(define COGEN-META-FUEL-LIMIT " (number->string fuel-lim) ")")
                       (string-append "(define COGEN-META-DEPTH-LIMIT " (number->string depth-lim) ")")))
                     (repr-lines (%cmg-emit-repr-lines vrepr repr-alist))
                     (bta-lines (%cmg-emit-bta-lines bta))
                     (pico-lines (%cmg-emit-picopass-lines name-str rules fuel-lim depth-lim fuel-box)))
                (if (not pico-lines)
                    (%cmg-err 'COGEN-META-400
                              "Synthesis fuel exhausted while emitting picopass rules (CWE-400)"
                              fuel-lim)
                    (let* ((tgt-lines (%cmg-emit-target-lines name-str tgt))
                           (all-lines (append (append hdr-lines repr-lines)
                                              (append bta-lines (append pico-lines tgt-lines))))
                           (source (%cmg-join-lines all-lines))
                           (nbytes (string-length source)))
                      (cond
                        ((> nbytes max-bytes)
                         (%cmg-err 'COGEN-META-400
                                   "Synthesized source exceeds max-source-bytes limit (CWE-400)"
                                   (list nbytes max-bytes)))
                        ((not (%cmg-source-parens-balanced? source))
                         (%cmg-err 'COGEN-META-004
                                   "Synthesized source failed parenthesis balance check"
                                   name-str))
                        (else
                         (%cmg-ok
                          (list source
                                (list (cons 'name (cogen-meta-spec-name spec))
                                      (cons 'value-repr vrepr)
                                      (cons 'bta-lattice bta)
                                      (cons 'target-ir tgt)
                                      (cons 'rule-count (length rules))
                                      (cons 'bytes nbytes))))))))))))))

;;; -----------------------------------------------------------------------
;;; 5. Branch Evaporation Verifier (COGEN-META-EVAP-001)
;;; -----------------------------------------------------------------------

(define (%cmg-strip-comments-and-strings s)
  (let ((len (string-length s)))
    (let loop ((i 0) (in-comment? #f) (in-str? #f) (esc? #f) (acc '()))
      (if (>= i len)
          (list->string (reverse acc))
          (let ((c (string-ref s i)))
            (cond
              (in-comment?
               (if (char=? c #\newline)
                   (loop (+ i 1) #f #f #f (cons #\newline acc))
                   (loop (+ i 1) #t #f #f acc)))
              (in-str?
               (cond
                 (esc? (loop (+ i 1) #f #t #f acc))
                 ((char=? c #\\) (loop (+ i 1) #f #t #t acc))
                 ((char=? c #\") (loop (+ i 1) #f #f #f (cons #\space acc)))
                 (else (loop (+ i 1) #f #t #f acc))))
              ((char=? c #\;)
               (loop (+ i 1) #t #f #f acc))
              ((char=? c #\")
               (loop (+ i 1) #f #t #f (cons #\space acc)))
              (else
               (loop (+ i 1) #f #f #f (cons c acc)))))))))

(define (%cmg-string-contains? haystack needle)
  (let ((hlen (string-length haystack))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) #t)
      ((> nlen hlen) #f)
      (else
       (let loop ((i 0))
         (if (> (+ i nlen) hlen)
             #f
             (let match ((j 0))
               (cond
                 ((>= j nlen) #t)
                 ((char=? (string-ref haystack (+ i j)) (string-ref needle j))
                  (match (+ j 1)))
                 (else (loop (+ i 1)))))))))))

(define (cogen-meta-verify-branch-evaporation source-string selected-model)
  (cond
    ((not (string? source-string))
     (%cmg-err 'COGEN-META-EVAP-001 "Expected source string" source-string))
    ((not (memq selected-model *cmg-allowed-value-reprs*))
     (%cmg-err 'COGEN-META-001 "Invalid selected-model for branch evaporation check" selected-model))
    (else
     (let* ((code-only (%cmg-strip-comments-and-strings source-string))
            (common-forbidden '("runtime-model" "*cogen-runtime-model*" "'tagging" "'nan-boxing" "'raw-c"))
            (model-forbidden
             (cond
               ((eq? selected-model 'tagging)
                '("nan-box" "NAN_BOX" "COGEN-NAN-" "COGEN-RAW-"))
               ((eq? selected-model 'nan-boxing)
                '("guest-pack-fixnum" "GUEST_TAG" "COGEN-FIXNUM-SHIFT" "COGEN-RAW-"))
               (else
                '("guest-pack-fixnum" "GUEST_TAG" "COGEN-FIXNUM-SHIFT" "nan-box" "NAN_BOX" "COGEN-NAN-"))))
            (required-tok
             (cond
               ((eq? selected-model 'tagging) "COGEN-FIXNUM-SHIFT")
               ((eq? selected-model 'nan-boxing) "COGEN-NAN-BASE")
               (else "COGEN-RAW-WORD-BITS")))
            (forbidden (append common-forbidden model-forbidden))
            (hits
             (let loop ((fs forbidden) (acc '()))
               (if (null? fs)
                   (reverse acc)
                   (if (%cmg-string-contains? code-only (car fs))
                       (loop (cdr fs) (cons (car fs) acc))
                       (loop (cdr fs) acc))))))
       (cond
         ((pair? hits)
          (%cmg-err 'COGEN-META-EVAP-001
                    "Unevaporated runtime-model or non-selected representation branch detected"
                    hits))
         ((not (%cmg-string-contains? code-only required-tok))
          (%cmg-err 'COGEN-META-EVAP-001
                    "Missing required specialized representation symbol"
                    required-tok))
         (else
          (%cmg-ok (length forbidden))))))))

;;; -----------------------------------------------------------------------
;;; 6. Hybrid IR Boundary Verifier (Always Fail-Closed, COGEN-META-BOUNDARY-001)
;;; -----------------------------------------------------------------------

(define (%cmg-find-backend-leak x depth)
  (cond
    ((> depth *cogen-meta-max-depth*)
     (list 'depth-limit-exceeded depth))
    ((symbol? x)
     (cond
       ((memq x *cmg-backend-phys-regs*) (list 'phys-reg x))
       ((memq x *cmg-backend-mach-ops*) (list 'mach-op x))
       ((memq x *cmg-backend-abi-tags*) (list 'abi-tag x))
       (else #f)))
    ((pair? x)
     (let ((h (%cmg-find-backend-leak (car x) (+ depth 1))))
       (if h h (%cmg-find-backend-leak (cdr x) (+ depth 1)))))
    (else #f)))

(define (%cmg-validate-lir-tree-node x depth)
  (cond
    ((> depth *cogen-meta-max-depth*)
     (list 'depth-limit-exceeded depth))
    ((not (pair? x)) #t)
    ((not (symbol? (car x)))
     (list 'non-symbol-tag (car x)))
    ((not (memq (car x) *cmg-allowed-lir-tree-tags*))
     (list 'disallowed-lir-tree-tag (car x)))
    (else
     (let ((tag (car x)))
       (cond
         ((eq? tag 'LIR-CONST) #t)
         ((eq? tag 'LIR-SLOT-REF) #t)
         ((eq? tag 'LIR-SLOT-SET!)
          (if (and (pair? (cdr x)) (pair? (cddr x)) (pair? (cdddr x)))
              (%cmg-validate-lir-tree-node (cadddr x) (+ depth 1))
              (list 'malformed-slot-set! x)))
         ((eq? tag 'LIR-BINOP)
          (if (and (pair? (cdr x)) (pair? (cddr x)) (pair? (cdddr x)))
              (let ((r1 (%cmg-validate-lir-tree-node (caddr x) (+ depth 1))))
                (if (eq? r1 #t)
                    (%cmg-validate-lir-tree-node (cadddr x) (+ depth 1))
                    r1))
              (list 'malformed-binop x)))
         ((eq? tag 'LIR-UNOP)
          (if (and (pair? (cdr x)) (pair? (cddr x)))
              (%cmg-validate-lir-tree-node (caddr x) (+ depth 1))
              (list 'malformed-unop x)))
         ((eq? tag 'LIR-IF)
          (if (and (pair? (cdr x)) (pair? (cddr x)) (pair? (cdddr x)))
              (let ((r1 (%cmg-validate-lir-tree-node (cadr x) (+ depth 1))))
                (if (not (eq? r1 #t))
                    r1
                    (let ((r2 (%cmg-validate-lir-tree-node (caddr x) (+ depth 1))))
                      (if (eq? r2 #t)
                          (%cmg-validate-lir-tree-node (cadddr x) (+ depth 1))
                          r2))))
              (list 'malformed-if x)))
         ((eq? tag 'LIR-SEQ)
          (if (and (pair? (cdr x)) (list? (cadr x)))
              (let loop ((es (cadr x)))
                (if (null? es)
                    #t
                    (let ((re (%cmg-validate-lir-tree-node (car es) (+ depth 1))))
                      (if (eq? re #t) (loop (cdr es)) re))))
              (list 'malformed-seq x)))
         ((eq? tag 'LIR-CALL)
          (if (and (pair? (cdr x)) (pair? (cddr x)) (list? (caddr x)))
              (let loop ((as (caddr x)))
                (if (null? as)
                    #t
                    (let ((ra (%cmg-validate-lir-tree-node (car as) (+ depth 1))))
                      (if (eq? ra #t) (loop (cdr as)) ra))))
              (list 'malformed-call x)))
         ((eq? tag 'LIR-RETURN)
          (if (pair? (cdr x))
              (%cmg-validate-lir-tree-node (cadr x) (+ depth 1))
              (list 'malformed-return x)))
         (else #t))))))

(define (%cmg-call-verifier-suppressed thunk)
  (let ((prev (car *compiler-suppress-diagnostics*)))
    (set-car! *compiler-suppress-diagnostics* #t)
    (let ((res (guard (ex
                       (else
                        (set-car! *compiler-suppress-diagnostics* prev)
                        (list 'verifier-raised ex)))
                 (thunk))))
      (set-car! *compiler-suppress-diagnostics* prev)
      res)))

(define (cogen-meta-verify-hybrid-boundary target-ir ir-output)
  (cond
    ((not (memq target-ir *cmg-allowed-target-irs*))
     (%cmg-err 'COGEN-META-003
               "Invalid target-ir for hybrid boundary verification"
               target-ir))
    ((stage-csp-error? ir-output)
     (%cmg-err 'COGEN-META-BOUNDARY-001
               "CSP error crossed hybrid IR boundary"
               ir-output))
    ((%cmg-err? ir-output)
     (%cmg-err 'COGEN-META-BOUNDARY-001
               "Meta-generator error crossed hybrid IR boundary"
               ir-output))
    (else
     (let ((leak (if (eq? target-ir 'production-lir)
                     #f
                     (%cmg-find-backend-leak ir-output 0))))
       (if leak
           (%cmg-err 'COGEN-META-BOUNDARY-001
                     "Lower-layer backend artifact leaked into Direct Cogen boundary IR"
                     leak)
           (cond
             ((eq? target-ir 'lir-tree)
              (let ((ok (%cmg-validate-lir-tree-node ir-output 0)))
                (if (eq? ok #t)
                    (%cmg-ok target-ir)
                    (%cmg-err 'COGEN-META-BOUNDARY-001
                              "LIR-Tree boundary contract violation"
                              ok))))
             ((eq? target-ir 'production-anf)
              (let ((res (%cmg-call-verifier-suppressed
                          (lambda ()
                            (and (verify-residual-anf-conformance ir-output)
                                 (verify-anf-ast ir-output))))))
                (if (eq? res #t)
                    (%cmg-ok target-ir)
                    (%cmg-err 'COGEN-META-BOUNDARY-001
                              "production-anf boundary violated verify-residual-anf-conformance / verify-anf-ast"
                              res))))
             ((eq? target-ir 'production-mir-ssa)
              (let ((res (%cmg-call-verifier-suppressed
                          (lambda ()
                            (and (pair? ir-output)
                                 (eq? (car ir-output) '%lir-program)
                                 (validate-lir-general ir-output)
                                 (lir-verify-lowered-core-purity ir-output)
                                 (lir-verify-no-x86-physical-regs ir-output)
                                 (let ((ts (verify-mir-ssa-strict-types ir-output)))
                                   (if (and (pair? ts) (eq? (car ts) #t))
                                       #t
                                       ts)))))))
                (if (eq? res #t)
                    (%cmg-ok target-ir)
                    (%cmg-err 'COGEN-META-BOUNDARY-001
                              "production-mir-ssa boundary violated strict MIR/LIR verification"
                              res))))
             (else
              (let ((res (%cmg-call-verifier-suppressed
                          (lambda ()
                            (and (pair? ir-output)
                                 (eq? (car ir-output) '%lir-program)
                                 (validate-lir-general ir-output))))))
                (if (eq? res #t)
                    (%cmg-ok target-ir)
                    (%cmg-err 'COGEN-META-BOUNDARY-001
                              "production-lir boundary violated validate-lir-general"
                              res))))))))))

;;; -----------------------------------------------------------------------
;;; 7. Specialized Direct Cogen Runtime Builder (3rd Futamura Projection)
;;; -----------------------------------------------------------------------

(define (%cmg-fold-binop-const op a b)
  (cond
    ((not (and (number? a) (number? b))) #f)
    ((eq? op '+) (+ a b))
    ((eq? op '-) (- a b))
    ((eq? op '*) (* a b))
    ((and (eq? op '/) (integer? a) (integer? b) (not (= b 0))) (quotient a b))
    ((and (eq? op '%) (integer? a) (integer? b) (not (= b 0))) (modulo a b))
    ((eq? op '==) (if (= a b) 1 0))
    ((eq? op '!=) (if (not (= a b)) 1 0))
    ((eq? op '<) (if (< a b) 1 0))
    ((eq? op '<=) (if (<= a b) 1 0))
    ((eq? op '>) (if (> a b) 1 0))
    ((eq? op '>=) (if (>= a b) 1 0))
    (else #f)))

(define (%cmg-rewrite-node-once node rules depth max-depth)
  (if (or (> depth max-depth) (not (pair? node)))
      node
      (let* ((head (car node))
             (kids (if (and (eq? head 'LIR-SEQ) (pair? (cdr node)) (list? (cadr node)))
                       (list (map (lambda (e) (%cmg-rewrite-node-once e rules (+ depth 1) max-depth))
                                  (cadr node)))
                       (if (and (eq? head 'LIR-CALL) (pair? (cdr node)) (pair? (cddr node)) (list? (caddr node)))
                           (list (cadr node)
                                 (map (lambda (e) (%cmg-rewrite-node-once e rules (+ depth 1) max-depth))
                                      (caddr node)))
                           (if (eq? head 'LIR-CONST)
                               (cdr node)
                               (if (eq? head 'LIR-SLOT-REF)
                                   (cdr node)
                                   (map (lambda (e) (%cmg-rewrite-node-once e rules (+ depth 1) max-depth))
                                        (cdr node)))))))
             (cur (cons head kids)))
        (let loop ((rs rules))
          (if (null? rs)
              cur
              (let ((r (car rs)))
                (cond
                  ((and (eq? r 'fold-const-arith)
                        (eq? head 'LIR-BINOP)
                        (pair? (cdr cur)) (pair? (cddr cur)) (pair? (cdddr cur))
                        (pair? (caddr cur)) (eq? (car (caddr cur)) 'LIR-CONST)
                        (pair? (cadddr cur)) (eq? (car (cadddr cur)) 'LIR-CONST))
                   (let ((folded (%cmg-fold-binop-const (cadr cur) (cadr (caddr cur)) (cadr (cadddr cur)))))
                     (if folded (make-lir-const folded) (loop (cdr rs)))))
                  ((and (eq? r 'elim-dead-if)
                        (eq? head 'LIR-IF)
                        (pair? (cdr cur)) (pair? (cddr cur)) (pair? (cdddr cur))
                        (pair? (cadr cur)) (eq? (car (cadr cur)) 'LIR-CONST))
                   (let ((cv (cadr (cadr cur))))
                     (if (and cv (not (eq? cv 0)))
                         (caddr cur)
                         (cadddr cur))))
                  ((and (eq? r 'elim-redundant-let)
                        (eq? head 'LIR-SEQ)
                        (pair? (cdr cur)) (pair? (cadr cur)) (null? (cdadr cur)))
                   (caadr cur))
                  ((and (eq? r 'unbox-fixnum-arith)
                        (eq? head 'LIR-UNOP)
                        (pair? (cdr cur)) (eq? (cadr cur) 'identity)
                        (pair? (cddr cur)))
                   (caddr cur))
                  ((and (eq? r 'fold-psds-field)
                        (eq? head 'LIR-CALL)
                        (pair? (cdr cur)) (eq? (cadr cur) 'psds-field-const)
                        (pair? (cddr cur)) (pair? (caddr cur)) (null? (cdr (caddr cur))))
                   (car (caddr cur)))
                  ((and (pair? r) (eq? (car r) 'picopass-rule)
                        (eq? head (list-ref r 2))
                        (pair? (cdr cur)))
                   (let ((ek (list-ref r 3)))
                     (cond
                       ((and (eq? ek 'dead-branch) (pair? (cddr cur)) (pair? (cdddr cur))
                             (pair? (cadr cur)) (eq? (car (cadr cur)) 'LIR-CONST))
                        (let ((cv (cadr (cadr cur))))
                          (if (and cv (not (eq? cv 0))) (caddr cur) (cadddr cur))))
                       ((eq? ek 'identity-op) (cadr cur))
                       ((eq? ek 'box-elide) (cadr cur))
                       ((and (eq? ek 'const-fold) (pair? (cadr cur)) (eq? (car (cadr cur)) 'LIR-CONST))
                        (cadr cur))
                       (else (loop (cdr rs))))))
                  (else (loop (cdr rs))))))))))

(define (%cmg-apply-picopass-rules lir rules fuel-limit depth-limit)
  (if (null? rules)
      lir
      (let loop ((cur lir) (fuel (if (< fuel-limit 32) fuel-limit 32)))
        (if (<= fuel 0)
            cur
            (let ((nxt (%cmg-rewrite-node-once cur rules 0 depth-limit)))
              (if (equal? nxt cur)
                  cur
                  (loop nxt (- fuel 1))))))))

(define (cogen-meta-build-specialized-cogen meta-spec-or-model)
  (let ((vspec (%cmg-normalize-meta-spec meta-spec-or-model)))
    (if (%cmg-err? vspec)
        (lambda (spec) vspec)
        (let* ((mspec (cadr vspec))
               (vrepr (cogen-meta-spec-value-repr mspec))
               (tgt (cogen-meta-spec-target-ir mspec))
               (rules-opt (cogen-meta-spec-picopass-rules mspec))
               (fuel-lim (cogen-meta-spec-fuel-limit mspec))
               (depth-lim (cogen-meta-spec-depth-limit mspec))
               (vres (cogen-meta-resolve-value-repr vrepr)))
          (if (%cmg-err? vres)
              (lambda (spec) vres)
              (lambda (spec)
                (let* ((interp-rules
                        (if spec
                            spec
                            (if (car *case-a-cogen-spec-cell*) (car *case-a-cogen-spec-cell*) '())))
                       (lower-lir
                        (if (eq? tgt 'lir-tree)
                            (derive-cogen-compiler interp-rules vrepr)
                            #f)))
                  (lambda (expr gfd)
                    (let ((core-ast (if (contains-stage-meta-syntax? expr)
                                        (futamura-first-projection expr '())
                                        expr)))
                      (if (stage-csp-error? core-ast)
                          core-ast
                          (cond
                            ((eq? tgt 'lir-tree)
                             (let* ((raw-lir (lower-lir core-ast gfd))
                                    (opt-lir (%cmg-apply-picopass-rules raw-lir rules-opt fuel-lim depth-lim)))
                               opt-lir))
                            ((eq? tgt 'production-anf)
                             (let* ((anf (residual-anf->production-anf core-ast))
                                    (chk (cogen-meta-verify-hybrid-boundary 'production-anf anf)))
                               (if (%cmg-err? chk) chk anf)))
                            ((eq? tgt 'production-mir-ssa)
                             (let* ((mir (cogen-compile-residual-to-mir-ssa core-ast))
                                    (chk (cogen-meta-verify-hybrid-boundary 'production-mir-ssa mir)))
                               (if (%cmg-err? chk) chk mir)))
                            (else
                             (let* ((lir (cogen-compile-residual-to-production-lir core-ast))
                                    (chk (cogen-meta-verify-hybrid-boundary 'production-lir lir)))
                               (if (%cmg-err? chk) chk lir))))))))))))))
