;;; =======================================================================
;;; Proteus C99 Frontend: Stage-Polymorphic Evaluator, CTFE SSOT & PSDS
;;; Issue #1397 / DSN-33-11 §3.3 & DSN-33-21
;;;
;;; Self-contained core (zero eval_in_language.scm / cogen.scm dependency)
;;; so WASM_CC_SRCS builds cleanly and proteus-codegen-preview.wasm stays +0 B.
;;; Strictly conforms to Proteus self-hosting lint_sexpr rules:
;;;   - Binary + and * only (2 arguments)
;;;   - Zero local set! (uses cons boxes)
;;;   - Zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Resource Bounds & Structured Error Representation (CWE-20 / CWE-400)
;;; -----------------------------------------------------------------------

(define *c99-stage-max-steps* 65536)
(define *c99-stage-max-depth* 256)
(define *c99-psds-max-fields* 256)
(define *c99-psds-max-nodes* 4096)

(define (make-c99-stage-err code msg detail)
  (list 'c99-stage-err code msg detail))

(define (c99-stage-err? x)
  (and (pair? x) (eq? (car x) 'c99-stage-err)))

(define (c99-stage-err-code x)
  (if (c99-stage-err? x) (cadr x) #f))

(define (c99-stage-err-msg x)
  (if (c99-stage-err? x) (caddr x) #f))

(define (c99-valid-stage-mode? mode)
  (if (memq mode '(now later)) #t #f))

(define (c99-valid-opt-tier? tier)
  (if (memq tier '(fast opt)) #t #f))

;;; -----------------------------------------------------------------------
;;; 2. <c-stage-dict> Stage Dictionary
;;; -----------------------------------------------------------------------

(define (make-c99-stage-dict mode . maybe-tier)
  (let ((tier (if (pair? maybe-tier) (car maybe-tier) 'opt)))
    (cond
      ((not (c99-valid-stage-mode? mode))
       (make-c99-stage-err 'C99-STAGE-001
                           "Invalid C99 stage mode (expected now|later, CWE-20)"
                           mode))
      ((not (c99-valid-opt-tier? tier))
       (make-c99-stage-err 'C99-STAGE-002
                           "Invalid C99 compile tier (expected fast|opt, CWE-20)"
                           tier))
      (else
       (vector 'c-stage-dict
               mode
               tier
               (cons 0 '())     ; step counter box
               *c99-stage-max-depth*
               (cons 0 '())))))) ; PSDS node counter box

(define (c99-stage-dict? x)
  (and (vector? x) (= (vector-length x) 6) (eq? (vector-ref x 0) 'c-stage-dict)))

(define (c99-stage-dict-mode d) (vector-ref d 1))
(define (c99-stage-dict-tier d) (vector-ref d 2))
(define (c99-stage-dict-step-box d) (vector-ref d 3))
(define (c99-stage-dict-depth-limit d) (vector-ref d 4))
(define (c99-stage-dict-psds-box d) (vector-ref d 5))

(define (%c99-stage-tick! d)
  (let* ((box (c99-stage-dict-step-box d))
         (n (+ (car box) 1)))
    (if (> n *c99-stage-max-steps*)
        (make-c99-stage-err 'C99-STAGE-FUEL
                            "C99 stage evaluator step fuel exhausted (CWE-400)"
                            *c99-stage-max-steps*)
        (begin
          (set-car! box n)
          #t))))

(define (%c99-stage-psds-tick! d count)
  (let* ((box (c99-stage-dict-psds-box d))
         (n (+ (car box) count)))
    (if (> n *c99-psds-max-nodes*)
        (make-c99-stage-err 'C99-STAGE-PSDS-LIMIT
                            "C99 PSDS node limit exceeded (CWE-400)"
                            *c99-psds-max-nodes*)
        (begin
          (set-car! box n)
          #t))))

;;; -----------------------------------------------------------------------
;;; 3. <c-psds-val> Partially Static Data Structure (PSDS) Representation
;;; -----------------------------------------------------------------------

(define (c99-psds-val? x)
  (and (vector? x) (= (vector-length x) 4) (eq? (vector-ref x 0) 'c-psds-val)))

(define (c99-psds-kind x) (vector-ref x 1))
(define (c99-psds-ctype x) (vector-ref x 2))
(define (c99-psds-payload x) (vector-ref x 3))

(define (make-c99-psds-const val ctype)
  (vector 'c-psds-val 'const ctype val))

(define (make-c99-psds-struct tag-id ctype fields-alist)
  (if (> (length fields-alist) *c99-psds-max-fields*)
      (make-c99-stage-err 'C99-STAGE-PSDS-LIMIT
                          "C99 PSDS struct field limit exceeded (CWE-400)"
                          (length fields-alist))
      (vector 'c-psds-val 'struct ctype (cons tag-id fields-alist))))

(define (make-c99-psds-array elem-ty len elems-vec)
  (if (and (integer? len) (> len *c99-psds-max-fields*))
      (make-c99-stage-err 'C99-STAGE-PSDS-LIMIT
                          "C99 PSDS array length limit exceeded (CWE-400)"
                          len)
      (vector 'c-psds-val 'array (make-c-array-type elem-ty len) (cons len elems-vec))))

(define (make-c99-psds-ptr base-sym byte-off elem-ty)
  (vector 'c-psds-val 'ptr (make-c-ptr-type elem-ty) (cons base-sym byte-off)))

(define (make-c99-psds-dyn ctype expr-or-sym)
  (vector 'c-psds-val 'dyn ctype expr-or-sym))

(define (c99-psds-static-int? x)
  (and (c99-psds-val? x)
       (eq? (c99-psds-kind x) 'const)
       (integer? (c99-psds-payload x))))

(define (c99-psds-static-int-val x)
  (if (c99-psds-static-int? x) (c99-psds-payload x) #f))

(define (c99-psds-resolve-field-offset lenv agg-ty field-sym)
  (if (and (c-aggregate-ref-type? agg-ty)
           (c-type-complete? lenv agg-ty))
      (let ((fl (c-struct-layout-find-field lenv agg-ty field-sym)))
        (if fl
            (list (c-field-layout-offset fl)
                  (c-field-layout-ctype fl)
                  (c-field-layout-bit-width fl))
            #f))
      #f))

(define (c99-psds-resolve-index-offset lenv elem-ty idx)
  (if (not (integer? idx))
      #f
      (if (not (c-type-complete? lenv elem-ty))
          #f
          (let ((esz (c-type-size-in lenv elem-ty)))
            (if (< idx 0)
                (- 0 (c99-checked-mul esz (- 0 idx)))
                (c99-checked-mul esz idx))))))

;;; -----------------------------------------------------------------------
;;; 4. SSOT Integer Constant & Operator Evaluator (CWE-190 / CWE-369)
;;;    Shared by sema.scm (CTFE), Now reference evaluator, & Later folder
;;; -----------------------------------------------------------------------

(define (c99-stage-cast-int val target-ty)
  (case target-ty
    ((bool) (if (= val 0) 0 1))
    ((u8)   (modulo val 256))
    ((i8)   (let ((u (modulo val 256))) (if (>= u 128) (- u 256) u)))
    ((u16)  (modulo val 65536))
    ((i16)  (let ((u (modulo val 65536))) (if (>= u 32768) (- u 65536) u)))
    ((u32)  (modulo val 4294967296))
    ((i32)  (let ((u (modulo val 4294967296))) (if (>= u 2147483648) (- u 4294967296) u)))
    ((u64)  (modulo val 18446744073709551616))
    ((i64)  (let ((u (modulo val 18446744073709551616)))
              (if (>= u 9223372036854775808) (- u 18446744073709551616) u)))
    (else val)))

(define (c99-stage-eval-ice-unop op v strict?)
  (if (not (integer? v))
      (if strict?
          (make-c99-stage-err 'C99-STAGE-003 "Non-integer operand in C99 ICE unop" (list op v))
          #f)
      (case op
        ((neg) (- 0 v))
        ((uplus) v)
        ((lnot) (if (= v 0) 1 0))
        ((bit-not) (bitwise-not v))
        (else
         (if strict?
             (make-c99-stage-err 'C99-STAGE-003 "Unsupported C99 ICE unop" op)
             #f)))))

(define (c99-stage-eval-ice-binop op l r strict?)
  (if (or (not (integer? l)) (not (integer? r)))
      (if strict?
          (make-c99-stage-err 'C99-STAGE-003 "Non-integer operand in C99 ICE binop" (list op l r))
          #f)
      (case op
        ((+) (+ l r))
        ((-) (- l r))
        ((*) (* l r))
        ((/)
         (if (= r 0)
             (if strict?
                 (make-c99-stage-err 'C99-STAGE-DIV0 "Division by zero in C99 stage evaluator (CWE-369)" (list l r))
                 #f)
             (quotient l r)))
        ((rem)
         (if (= r 0)
             (if strict?
                 (make-c99-stage-err 'C99-STAGE-DIV0 "Remainder by zero in C99 stage evaluator (CWE-369)" (list l r))
                 #f)
             (remainder l r)))
        ((<<)
         (if (or (< r 0) (>= r 64))
             (if strict?
                 (make-c99-stage-err 'C99-STAGE-SHIFT "Shift count out of range (0..63) in C99 stage evaluator (CWE-190)" (list l r))
                 #f)
             (arithmetic-shift l r)))
        ((>>)
         (if (or (< r 0) (>= r 64))
             (if strict?
                 (make-c99-stage-err 'C99-STAGE-SHIFT "Shift count out of range (0..63) in C99 stage evaluator (CWE-190)" (list l r))
                 #f)
             (arithmetic-shift l (- 0 r))))
        ((==) (if (= l r) 1 0))
        ((!=) (if (= l r) 0 1))
        ((<)  (if (< l r) 1 0))
        ((<=) (if (<= l r) 1 0))
        ((>)  (if (> l r) 1 0))
        ((>=) (if (>= l r) 1 0))
        ((bit-and) (bitwise-and l r))
        ((bit-or)  (bitwise-ior l r))
        ((bit-xor) (bitwise-xor l r))
        ((land) (if (and (not (= l 0)) (not (= r 0))) 1 0))
        ((lor)  (if (or (not (= l 0)) (not (= r 0))) 1 0))
        ((comma) r)
        (else
         (if strict?
             (make-c99-stage-err 'C99-STAGE-003 "Unsupported C99 ICE binop" op)
             #f)))))

(define (c99-stage-eval-ice-op op args strict?)
  (cond
    ((and (list? args) (= (length args) 1))
     (c99-stage-eval-ice-unop op (car args) strict?))
    ((and (list? args) (= (length args) 2))
     (c99-stage-eval-ice-binop op (car args) (cadr args) strict?))
    (else
     (if strict?
         (make-c99-stage-err 'C99-STAGE-003 "Invalid arity for C99 ICE op" (list op args))
         #f))))

;;; -----------------------------------------------------------------------
;;; 5. Bounds-Checked Byte Memory Model for Now Reference Evaluator
;;;    Address 0 is strictly NULL. Every allocation records (base . end).
;;; -----------------------------------------------------------------------

(define *c99-now-mem-init-cap* 4096)
(define *c99-now-mem-max-cap* 1048576)

(define (make-c99-now-mem)
  ;; #(c99-now-mem bytes-box next-addr-box regions-box)
  (vector 'c99-now-mem
          (cons (make-bytevector *c99-now-mem-init-cap* 0) '())
          (cons 8 '())  ; start at 8 so addr 0 is always NULL
          (cons '() '())))

(define (%c99-now-mem-ensure! mem end-addr)
  (let* ((bbox (vector-ref mem 1))
         (bv (car bbox))
         (cap (bytevector-length bv)))
    (cond
      ((<= end-addr cap) #t)
      ((> end-addr *c99-now-mem-max-cap*)
       (make-c99-stage-err 'C99-STAGE-OOB
                           "C99 Now memory exceeded maximum capacity (CWE-400)"
                           end-addr))
      (else
       (let grow ((new-cap (* cap 2)))
         (if (< new-cap end-addr)
             (grow (* new-cap 2))
             (let* ((capped (if (> new-cap *c99-now-mem-max-cap*) *c99-now-mem-max-cap* new-cap))
                    (nbv (make-bytevector capped 0)))
               (let copy ((i 0))
                 (if (< i cap)
                     (begin
                       (bytevector-u8-set! nbv i (bytevector-u8-ref bv i))
                       (copy (+ i 1)))))
               (set-car! bbox nbv)
               #t)))))))

(define (%c99-now-mem-alloc! mem size align)
  (let* ((eff-sz (if (<= size 0) 1 size))
         (eff-al (if (<= align 1) 1 align))
         (nbox (vector-ref mem 2))
         (raw-addr (car nbox))
         (addr (c-type-align-up raw-addr eff-al))
         (end-addr (+ addr eff-sz))
         (ok (%c99-now-mem-ensure! mem end-addr)))
    (if (c99-stage-err? ok)
        ok
        (let ((bv (car (vector-ref mem 1))))
          ;; Zero-initialize fresh allocation
          (let zloop ((i addr))
            (if (< i end-addr)
                (begin
                  (bytevector-u8-set! bv i 0)
                  (zloop (+ i 1)))))
          ;; Bump pointer with 8-byte guard gap between allocations (catches OOB)
          (set-car! nbox (+ end-addr 8))
          (set-car! (vector-ref mem 3) (cons (cons addr end-addr) (car (vector-ref mem 3))))
          addr))))

(define (%c99-now-mem-check-bounds mem addr nbytes)
  (cond
    ((not (integer? addr))
     (make-c99-stage-err 'C99-STAGE-NULL "Non-integer pointer dereference in C99 Now evaluator" addr))
    ((= addr 0)
     (make-c99-stage-err 'C99-STAGE-NULL "NULL pointer dereference in C99 Now evaluator (CWE-125/787)" addr))
    ((< addr 0)
     (make-c99-stage-err 'C99-STAGE-OOB "Negative pointer dereference in C99 Now evaluator (CWE-125/787)" addr))
    (else
     (let ((end-addr (+ addr nbytes)))
       (let loop ((rs (car (vector-ref mem 3))))
         (if (null? rs)
             (make-c99-stage-err 'C99-STAGE-OOB
                                 "Out-of-bounds memory access in C99 Now evaluator (CWE-125/787)"
                                 (list addr nbytes))
             (let ((lo (caar rs))
                   (hi (cdar rs)))
               (if (and (>= addr lo) (<= end-addr hi))
                   #t
                   (loop (cdr rs))))))))))

(define (%c99-now-mem-read-bytes mem addr nbytes)
  (let ((chk (%c99-now-mem-check-bounds mem addr nbytes)))
    (if (c99-stage-err? chk)
        chk
        (let ((bv (car (vector-ref mem 1))))
          (let loop ((i 0) (acc 0) (mul 1))
            (if (>= i nbytes)
                acc
                (let ((b (bytevector-u8-ref bv (+ addr i))))
                  (loop (+ i 1) (+ acc (* b mul)) (* mul 256)))))))))

(define (%c99-now-mem-write-bytes! mem addr nbytes val)
  (let ((chk (%c99-now-mem-check-bounds mem addr nbytes)))
    (if (c99-stage-err? chk)
        chk
        (let* ((bv (car (vector-ref mem 1)))
               (mask (arithmetic-shift 1 (* 8 nbytes)))
               (u (modulo (if (integer? val) val 0) mask)))
          (let loop ((i 0) (x u))
            (if (>= i nbytes)
                #t
                (begin
                  (bytevector-u8-set! bv (+ addr i) (modulo x 256))
                  (loop (+ i 1) (quotient x 256)))))))))

(define (%c99-now-scalar-bytes lenv ctype)
  (let ((t (c-strip-atomic ctype)))
    (cond
      ((memq t '(bool i8 u8)) 1)
      ((memq t '(i16 u16)) 2)
      ((memq t '(i32 u32)) 4)
      ((c-enum-type? t) 4)
      ((or (memq t '(i64 u64)) (c-pointer-type? t) (c-function-type? t)) 8)
      (else (c-type-size-in lenv t)))))

(define (%c99-now-load-typed mem lenv addr ctype)
  (let ((t (c-strip-atomic ctype)))
    (cond
      ((or (c-array-type? t) (c-struct-ref-type? t) (c-union-ref-type? t)
           (c-struct-type? t) (c-union-type? t))
       ;; Aggregate/array values stay as base address
       addr)
      (else
       (let* ((nb (%c99-now-scalar-bytes lenv t))
              (raw (%c99-now-mem-read-bytes mem addr nb)))
         (if (c99-stage-err? raw)
             raw
             (c99-stage-cast-int raw t)))))))

(define (%c99-now-store-typed! mem lenv addr ctype val)
  (let ((t (c-strip-atomic ctype)))
    (cond
      ((or (c-struct-ref-type? t) (c-union-ref-type? t)
           (c-struct-type? t) (c-union-type? t))
       (let ((sz (c-type-size-in lenv t)))
         (let ((chk1 (%c99-now-mem-check-bounds mem addr sz))
               (chk2 (%c99-now-mem-check-bounds mem val sz)))
           (cond
             ((c99-stage-err? chk1) chk1)
             ((c99-stage-err? chk2) chk2)
             (else
              (let ((bv (car (vector-ref mem 1))))
                ;; Copy via intermediate list to handle overlapping memcpy safely
                (let collect ((i 0) (acc '()))
                  (if (< i sz)
                      (collect (+ i 1) (cons (bytevector-u8-ref bv (+ val i)) acc))
                      (let write ((j (- sz 1)) (bs acc))
                        (if (pair? bs)
                            (begin
                              (bytevector-u8-set! bv (+ addr j) (car bs))
                              (write (- j 1) (cdr bs)))
                            val))))))))))
      (else
       (let* ((nb (%c99-now-scalar-bytes lenv t))
              (casted (c99-stage-cast-int val t))
              (ok (%c99-now-mem-write-bytes! mem addr nb casted)))
         (if (c99-stage-err? ok) ok casted))))))

;;; -----------------------------------------------------------------------
;;; 6. Now Reference Evaluator over c-typed-unit
;;;    Control flow signals: (ok val) | (ret val) | (brk) | (cont) | err
;;; -----------------------------------------------------------------------

(define (%c99-now-bind env u-sym addr ctype)
  (cons (cons u-sym (cons addr ctype)) env))

(define (%c99-now-lookup env u-sym)
  (let ((hit (assq u-sym env)))
    (if hit (cdr hit) #f)))

(define (%c99-now-eval-init-plan! dict mem lenv fns env base-addr plan-node depth)
  (let* ((inner (c-typed-inner plan-node))
         (entries (caddr inner)))
    (let loop ((es entries))
      (if (null? es)
          (list 'ok base-addr)
          (let ((e (car es)))
            (cond
              ((and (pair? e) (eq? (car e) 'set))
               (let* ((off (list-ref e 1))
                      (fty (list-ref e 6))
                      (ve (list-ref e 7))
                      (vr (%c99-now-eval-expr dict mem lenv fns env ve (+ depth 1))))
                 (if (c99-stage-err? vr)
                     vr
                     (let ((st (%c99-now-store-typed! mem lenv (+ base-addr off) fty (cadr vr))))
                       (if (c99-stage-err? st) st (loop (cdr es)))))))
              (else
               (loop (cdr es)))))))))

(define (%c99-now-eval-lvalue-addr dict mem lenv fns env node depth)
  (if (> depth (c99-stage-dict-depth-limit dict))
      (make-c99-stage-err 'C99-STAGE-DEPTH "C99 Now recursion depth exceeded (CWE-400)" depth)
      (if (not (c-typed? node))
          (make-c99-stage-err 'C99-STAGE-003 "Expected typed C99 lvalue node" node)
          (let* ((inner (c-typed-inner node))
                 (tag (if (pair? inner) (car inner) #f)))
            (case tag
              ((c-var-ref)
               (let ((hit (%c99-now-lookup env (cadr inner))))
                 (if hit
                     (list 'ok (car hit))
                     (make-c99-stage-err 'C99-STAGE-003 "Unbound C99 variable in Now evaluator" (cadr inner)))))
              ((c-unop)
               (if (eq? (cadr inner) 'deref)
                   (%c99-now-eval-expr dict mem lenv fns env (caddr inner) (+ depth 1))
                   (make-c99-stage-err 'C99-STAGE-003 "Invalid lvalue unary op" (cadr inner))))
              ((c-index)
               (let* ((arr-node (cadr inner))
                      (idx-node (caddr inner))
                      (arr-ty (c-strip-atomic (c-typed-type arr-node)))
                      (base-r (if (c-array-type? arr-ty)
                                  (%c99-now-eval-lvalue-addr dict mem lenv fns env arr-node (+ depth 1))
                                  (%c99-now-eval-expr dict mem lenv fns env arr-node (+ depth 1)))))
                 (if (c99-stage-err? base-r)
                     base-r
                     (let ((idx-r (%c99-now-eval-expr dict mem lenv fns env idx-node (+ depth 1))))
                       (if (c99-stage-err? idx-r)
                           idx-r
                           (let* ((elem-ty (c-typed-type node))
                                  (elem-sz (c-type-size-in lenv elem-ty))
                                  (byte-off (* (cadr idx-r) elem-sz)))
                             (list 'ok (+ (cadr base-r) byte-off))))))))
              ((c-member)
               (let* ((base-node (cadr inner))
                      (fsym (caddr inner))
                      (deref? (cadddr inner))
                      (base-r (if deref?
                                  (%c99-now-eval-expr dict mem lenv fns env base-node (+ depth 1))
                                  (%c99-now-eval-lvalue-addr dict mem lenv fns env base-node (+ depth 1)))))
                 (if (c99-stage-err? base-r)
                     base-r
                     (let* ((bty (c-strip-atomic (c-typed-type base-node)))
                            (agg-ty (if deref? (c-ptr-target bty) bty))
                            (foff (c99-psds-resolve-field-offset lenv agg-ty fsym)))
                       (if (not foff)
                           (make-c99-stage-err 'C99-STAGE-003 "Unknown struct/union field in Now evaluator" fsym)
                           (let ((addr (cadr base-r)))
                             (if (= addr 0)
                                 (make-c99-stage-err 'C99-STAGE-NULL "NULL struct member access in Now evaluator (CWE-125)" fsym)
                                 (list 'ok (+ addr (car foff))))))))))
              (else
               (make-c99-stage-err 'C99-STAGE-003 "Unsupported C99 lvalue node in Now evaluator" tag)))))))

(define (%c99-now-compound-op->binop op)
  (case op
    ((+=) '+)
    ((-=) '-)
    ((*=) '*)
    ((/=) '/)
    ((rem=) 'rem)
    ((<<=) '<<)
    ((>>=) '>>)
    ((bit-and=) 'bit-and)
    ((bit-or=) 'bit-or)
    ((bit-xor=) 'bit-xor)
    (else #f)))

(define (%c99-now-eval-expr dict mem lenv fns env node depth)
  (let ((tk (%c99-stage-tick! dict)))
    (cond
      ((c99-stage-err? tk) tk)
      ((> depth (c99-stage-dict-depth-limit dict))
       (make-c99-stage-err 'C99-STAGE-DEPTH "C99 Now recursion depth exceeded (CWE-400)" depth))
      ((not (c-typed? node))
       (make-c99-stage-err 'C99-STAGE-003 "Expected typed C99 expression node" node))
      (else
       (let* ((ty (c-strip-atomic (c-typed-type node)))
              (inner (c-typed-inner node))
              (tag (if (pair? inner) (car inner) #f)))
         (case tag
           ((c-const-val)
            (let ((v (cadr inner)))
              (list 'ok (if (integer? v) (c99-stage-cast-int v ty) v))))
           ((c-enum-const)
            (list 'ok (cadr inner)))
           ((c-var-ref)
            (let ((hit (%c99-now-lookup env (cadr inner))))
              (if (not hit)
                  (make-c99-stage-err 'C99-STAGE-003 "Unbound C99 variable in Now evaluator" (cadr inner))
                  (let ((v (%c99-now-load-typed mem lenv (car hit) (cdr hit))))
                    (if (c99-stage-err? v) v (list 'ok v))))))
           ((c-fn-ref)
            (list 'ok (cons 'fn-ref (cadr inner))))
           ((c-cast c-implicit-cast)
            (let ((dst-ty (c-strip-atomic (cadr inner)))
                  (sub-r (%c99-now-eval-expr dict mem lenv fns env (caddr inner) (+ depth 1))))
              (if (c99-stage-err? sub-r)
                  sub-r
                  (let ((v (cadr sub-r)))
                    (list 'ok (if (integer? v) (c99-stage-cast-int v dst-ty) v))))))
           ((c-unop)
            (let ((op (cadr inner))
                  (arg (caddr inner)))
              (cond
                ((eq? op 'addr)
                 (%c99-now-eval-lvalue-addr dict mem lenv fns env arg (+ depth 1)))
                ((eq? op 'deref)
                 (let ((ar (%c99-now-eval-expr dict mem lenv fns env arg (+ depth 1))))
                   (if (c99-stage-err? ar)
                       ar
                       (let ((v (%c99-now-load-typed mem lenv (cadr ar) ty)))
                         (if (c99-stage-err? v) v (list 'ok v))))))
                ((memq op '(pre++ pre-- post++ post--))
                 (let ((ar (%c99-now-eval-lvalue-addr dict mem lenv fns env arg (+ depth 1))))
                   (if (c99-stage-err? ar)
                       ar
                       (let* ((addr (cadr ar))
                              (old (%c99-now-load-typed mem lenv addr ty)))
                         (if (c99-stage-err? old)
                             old
                             (let* ((step (if (c-pointer-type? ty)
                                              (c-type-size-in lenv (c-ptr-target ty))
                                              1))
                                    (delta (if (memq op '(pre++ post++)) step (- 0 step)))
                                    (newv (c99-stage-cast-int (+ old delta) ty))
                                    (st (%c99-now-store-typed! mem lenv addr ty newv)))
                               (if (c99-stage-err? st)
                                   st
                                   (list 'ok (if (memq op '(pre++ pre--)) newv old)))))))))
                (else
                 (let ((vr (%c99-now-eval-expr dict mem lenv fns env arg (+ depth 1))))
                   (if (c99-stage-err? vr)
                       vr
                       (let ((res (c99-stage-eval-ice-unop op (cadr vr) #t)))
                         (if (c99-stage-err? res)
                             res
                             (list 'ok (c99-stage-cast-int res ty))))))))))
           ((c-binop)
            (let ((op (cadr inner))
                  (lhs (caddr inner))
                  (rhs (cadddr inner)))
              (cond
                ((eq? op 'comma)
                 (let ((lr (%c99-now-eval-expr dict mem lenv fns env lhs (+ depth 1))))
                   (if (c99-stage-err? lr)
                       lr
                       (%c99-now-eval-expr dict mem lenv fns env rhs (+ depth 1)))))
                ((eq? op 'land)
                 (let ((lr (%c99-now-eval-expr dict mem lenv fns env lhs (+ depth 1))))
                   (if (c99-stage-err? lr)
                       lr
                       (if (= (cadr lr) 0)
                           (list 'ok 0)
                           (let ((rr (%c99-now-eval-expr dict mem lenv fns env rhs (+ depth 1))))
                             (if (c99-stage-err? rr)
                                 rr
                                 (list 'ok (if (= (cadr rr) 0) 0 1))))))))
                ((eq? op 'lor)
                 (let ((lr (%c99-now-eval-expr dict mem lenv fns env lhs (+ depth 1))))
                   (if (c99-stage-err? lr)
                       lr
                       (if (not (= (cadr lr) 0))
                           (list 'ok 1)
                           (let ((rr (%c99-now-eval-expr dict mem lenv fns env rhs (+ depth 1))))
                             (if (c99-stage-err? rr)
                                 rr
                                 (list 'ok (if (= (cadr rr) 0) 0 1))))))))
                (else
                 (let ((lr (%c99-now-eval-expr dict mem lenv fns env lhs (+ depth 1))))
                   (if (c99-stage-err? lr)
                       lr
                       (let ((rr (%c99-now-eval-expr dict mem lenv fns env rhs (+ depth 1))))
                         (if (c99-stage-err? rr)
                             rr
                             (let* ((lv (cadr lr))
                                    (rv (cadr rr))
                                    (lty (c-strip-atomic (c-typed-type lhs)))
                                    (rty (c-strip-atomic (c-typed-type rhs))))
                               ;; Scale integer operand by pointee size (sema emits unscaled ptr arithmetic)
                               (cond
                                 ((and (eq? op '+) (c-pointer-type? lty) (not (c-pointer-type? rty)))
                                  (let ((esz (max 1 (c-type-size-in lenv (c-ptr-target lty)))))
                                    (list 'ok (+ lv (* rv esz)))))
                                 ((and (eq? op '+) (not (c-pointer-type? lty)) (c-pointer-type? rty))
                                  (let ((esz (max 1 (c-type-size-in lenv (c-ptr-target rty)))))
                                    (list 'ok (+ (* lv esz) rv))))
                                 ((and (eq? op '-) (c-pointer-type? lty) (not (c-pointer-type? rty)))
                                  (let ((esz (max 1 (c-type-size-in lenv (c-ptr-target lty)))))
                                    (list 'ok (- lv (* rv esz)))))
                                 ((and (eq? op '-) (c-pointer-type? lty) (c-pointer-type? rty))
                                  (let ((esz (max 1 (c-type-size-in lenv (c-ptr-target lty)))))
                                    (list 'ok (quotient (- lv rv) esz))))
                                 (else
                                  (let ((res (c99-stage-eval-ice-binop op lv rv #t)))
                                    (if (c99-stage-err? res)
                                        res
                                        (list 'ok (if (memq op '(== != < <= > >= land lor))
                                                      res
                                                      (c99-stage-cast-int res ty))))))))))))))))
           ((c-assign)
            (let ((op (cadr inner))
                  (lhs (caddr inner))
                  (rhs (cadddr inner)))
              (let ((ar (%c99-now-eval-lvalue-addr dict mem lenv fns env lhs (+ depth 1))))
                (if (c99-stage-err? ar)
                    ar
                    (let* ((addr (cadr ar))
                           (lty (c-strip-atomic (c-typed-type lhs)))
                           (rr (%c99-now-eval-expr dict mem lenv fns env rhs (+ depth 1))))
                      (if (c99-stage-err? rr)
                          rr
                          (let ((rv (cadr rr)))
                            (if (eq? op '=)
                                (let ((st (%c99-now-store-typed! mem lenv addr lty rv)))
                                  (if (c99-stage-err? st) st (list 'ok st)))
                                (let* ((old (%c99-now-load-typed mem lenv addr lty))
                                       (bop (%c99-now-compound-op->binop op)))
                                  (cond
                                    ((c99-stage-err? old) old)
                                    ((not bop) (make-c99-stage-err 'C99-STAGE-003 "Unsupported compound assign" op))
                                    (else
                                     (let* ((eff-rv (if (and (memq op '(+= -=)) (c-pointer-type? lty))
                                                        (* rv (max 1 (c-type-size-in lenv (c-ptr-target lty))))
                                                        rv))
                                            (nv (c99-stage-eval-ice-binop bop old eff-rv #t)))
                                       (if (c99-stage-err? nv)
                                           nv
                                           (let ((st (%c99-now-store-typed! mem lenv addr lty nv)))
                                             (if (c99-stage-err? st) st (list 'ok st))))))))))))))))
           ((c-ternary)
            (let ((cr (%c99-now-eval-expr dict mem lenv fns env (cadr inner) (+ depth 1))))
              (if (c99-stage-err? cr)
                  cr
                  (%c99-now-eval-expr dict mem lenv fns env
                                      (if (= (cadr cr) 0) (cadddr inner) (caddr inner))
                                      (+ depth 1)))))
           ((c-member)
            (let ((ar (%c99-now-eval-lvalue-addr dict mem lenv fns env node (+ depth 1))))
              (if (c99-stage-err? ar)
                  ar
                  (let ((v (%c99-now-load-typed mem lenv (cadr ar) ty)))
                    (if (c99-stage-err? v) v (list 'ok v))))))
           ((c-index)
            (let ((ar (%c99-now-eval-lvalue-addr dict mem lenv fns env node (+ depth 1))))
              (if (c99-stage-err? ar)
                  ar
                  (let ((v (%c99-now-load-typed mem lenv (cadr ar) ty)))
                    (if (c99-stage-err? v) v (list 'ok v))))))
           ((c-init-plan)
            (let* ((sz (c-type-size-in lenv ty))
                   (al (c-type-align-in lenv ty))
                   (addr (%c99-now-mem-alloc! mem sz al)))
              (if (c99-stage-err? addr)
                  addr
                  (%c99-now-eval-init-plan! dict mem lenv fns env addr node (+ depth 1)))))
           ((c-call)
            (let* ((fn-expr (cadr inner))
                   (arg-nodes (cddr inner))
                   (fn-inner (if (c-typed? fn-expr) (c-typed-inner fn-expr) fn-expr))
                   (fn-sym (cond
                             ((and (pair? fn-inner) (eq? (car fn-inner) 'c-fn-ref)) (cadr fn-inner))
                             ((and (pair? fn-inner) (eq? (car fn-inner) 'c-var-ref)) (cadr fn-inner))
                             (else #f)))
                   (resolved-sym (if fn-sym
                                     fn-sym
                                     (let ((fr (%c99-now-eval-expr dict mem lenv fns env fn-expr (+ depth 1))))
                                       (if (and (pair? fr) (eq? (car fr) 'ok)
                                                (pair? (cadr fr)) (eq? (caadr fr) 'fn-ref))
                                           (cdr (cadr fr))
                                           #f))))
                   (fn-def (and resolved-sym (assq resolved-sym fns))))
              (if (not fn-def)
                  (make-c99-stage-err 'C99-STAGE-003 "Unresolved C99 function call in Now evaluator" fn-expr)
                  (let eval-args ((as arg-nodes) (vals '()))
                    (if (null? as)
                        (%c99-now-call-fn dict mem lenv fns (cdr fn-def) (reverse vals) env (+ depth 1))
                        (let ((ar (%c99-now-eval-expr dict mem lenv fns env (car as) (+ depth 1))))
                          (if (c99-stage-err? ar)
                              ar
                              (eval-args (cdr as) (cons (cadr ar) vals)))))))))
           (else
            (make-c99-stage-err 'C99-STAGE-003 "Unsupported C99 expression tag in Now evaluator" tag))))))))

(define (%c99-now-eval-decl! dict mem lenv fns env decl-node depth)
  (let* ((u-sym (list-ref decl-node 1))
         (dty (c-strip-atomic (list-ref decl-node 3)))
         (init (list-ref decl-node 5))
         (req-align (if (>= (length decl-node) 7) (list-ref decl-node 6) 0))
         (sz (c-type-size-in lenv dty))
         (al (max req-align (c-type-align-in lenv dty)))
         (addr (%c99-now-mem-alloc! mem sz al)))
    (if (c99-stage-err? addr)
        addr
        (let ((env2 (%c99-now-bind env u-sym addr dty)))
          (if (not init)
              (list 'ok env2)
              (if (and (c-typed? init) (eq? (car (c-typed-inner init)) 'c-init-plan))
                  (let ((pr (%c99-now-eval-init-plan! dict mem lenv fns env2 addr init (+ depth 1))))
                    (if (c99-stage-err? pr) pr (list 'ok env2)))
                  (let ((ir (%c99-now-eval-expr dict mem lenv fns env2 init (+ depth 1))))
                    (if (c99-stage-err? ir)
                        ir
                        (let ((st (%c99-now-store-typed! mem lenv addr dty (cadr ir))))
                          (if (c99-stage-err? st) st (list 'ok env2)))))))))))

(define (%c99-now-eval-stmt dict mem lenv fns env stmt depth)
  (let ((tk (%c99-stage-tick! dict)))
    (cond
      ((c99-stage-err? tk) tk)
      ((> depth (c99-stage-dict-depth-limit dict))
       (make-c99-stage-err 'C99-STAGE-DEPTH "C99 Now recursion depth exceeded (CWE-400)" depth))
      ((not (pair? stmt)) (list 'ok env))
      (else
       (case (car stmt)
         ((c-nop) (list 'ok env))
         ((c-typed-decls)
          (let loop ((ds (cdr stmt)) (cur-env env))
            (if (null? ds)
                (list 'ok cur-env)
                (let ((dr (%c99-now-eval-decl! dict mem lenv fns cur-env (car ds) (+ depth 1))))
                  (if (c99-stage-err? dr) dr (loop (cdr ds) (cadr dr)))))))
         ((c-expr-stmt)
          (if (cadr stmt)
              (let ((er (%c99-now-eval-expr dict mem lenv fns env (cadr stmt) (+ depth 1))))
                (if (c99-stage-err? er) er (list 'ok env)))
              (list 'ok env)))
         ((c-block)
          (let loop ((ss (cdr stmt)) (cur-env env))
            (if (null? ss)
                (list 'ok env)
                (let ((sr (%c99-now-eval-stmt dict mem lenv fns cur-env (car ss) (+ depth 1))))
                  (cond
                    ((c99-stage-err? sr) sr)
                    ((eq? (car sr) 'ok) (loop (cdr ss) (cadr sr)))
                    (else sr))))))
         ((c-return)
          (if (and (pair? (cdr stmt)) (cadr stmt))
              (let ((er (%c99-now-eval-expr dict mem lenv fns env (cadr stmt) (+ depth 1))))
                (if (c99-stage-err? er) er (list 'ret (cadr er))))
              (list 'ret 0)))
         ((c-break) (list 'brk env))
         ((c-continue) (list 'cont env))
         ((c-if)
          (let ((cr (%c99-now-eval-expr dict mem lenv fns env (cadr stmt) (+ depth 1))))
            (if (c99-stage-err? cr)
                cr
                (if (not (= (cadr cr) 0))
                    (%c99-now-eval-stmt dict mem lenv fns env (caddr stmt) (+ depth 1))
                    (if (and (pair? (cdddr stmt)) (cadddr stmt))
                        (%c99-now-eval-stmt dict mem lenv fns env (cadddr stmt) (+ depth 1))
                        (list 'ok env))))))
         ((c-while)
          (let ((cond-e (cadr stmt))
                (body-s (caddr stmt)))
            (let loop ()
              (let ((cr (%c99-now-eval-expr dict mem lenv fns env cond-e (+ depth 1))))
                (cond
                  ((c99-stage-err? cr) cr)
                  ((= (cadr cr) 0) (list 'ok env))
                  (else
                   (let ((sr (%c99-now-eval-stmt dict mem lenv fns env body-s (+ depth 1))))
                     (cond
                       ((c99-stage-err? sr) sr)
                       ((eq? (car sr) 'ret) sr)
                       ((eq? (car sr) 'brk) (list 'ok env))
                       (else (loop))))))))))
         ((c-do-while)
          (let ((body-s (cadr stmt))
                (cond-e (caddr stmt)))
            (let loop ()
              (let ((sr (%c99-now-eval-stmt dict mem lenv fns env body-s (+ depth 1))))
                (cond
                  ((c99-stage-err? sr) sr)
                  ((eq? (car sr) 'ret) sr)
                  ((eq? (car sr) 'brk) (list 'ok env))
                  (else
                   (let ((cr (%c99-now-eval-expr dict mem lenv fns env cond-e (+ depth 1))))
                     (cond
                       ((c99-stage-err? cr) cr)
                       ((= (cadr cr) 0) (list 'ok env))
                       (else (loop))))))))))
         ((c-for)
          (let ((init-s (cadr stmt))
                (cond-e (caddr stmt))
                (step-e (cadddr stmt))
                (body-s (list-ref stmt 4)))
            (let ((init-r
                   (cond
                     ((not init-s) (list 'ok env))
                     ((and (pair? init-s) (memq (car init-s) '(c-typed-decls c-expr-stmt)))
                      (%c99-now-eval-stmt dict mem lenv fns env init-s (+ depth 1)))
                     ((c-typed? init-s)
                      (let ((er (%c99-now-eval-expr dict mem lenv fns env init-s (+ depth 1))))
                        (if (c99-stage-err? er) er (list 'ok env))))
                     (else (list 'ok env)))))
              (if (c99-stage-err? init-r)
                  init-r
                  (let ((loop-env (cadr init-r)))
                    (let loop ()
                      (let ((cr (if cond-e
                                    (%c99-now-eval-expr dict mem lenv fns loop-env cond-e (+ depth 1))
                                    (list 'ok 1))))
                        (cond
                          ((c99-stage-err? cr) cr)
                          ((= (cadr cr) 0) (list 'ok env))
                          (else
                           (let ((sr (%c99-now-eval-stmt dict mem lenv fns loop-env body-s (+ depth 1))))
                             (cond
                               ((c99-stage-err? sr) sr)
                               ((eq? (car sr) 'ret) sr)
                               ((eq? (car sr) 'brk) (list 'ok env))
                               (else
                                (if step-e
                                    (let ((str (%c99-now-eval-expr dict mem lenv fns loop-env step-e (+ depth 1))))
                                      (if (c99-stage-err? str) str (loop)))
                                    (loop))))))))))))))
         (else
          (if (c-typed? stmt)
              (let ((er (%c99-now-eval-expr dict mem lenv fns env stmt (+ depth 1))))
                (if (c99-stage-err? er) er (list 'ok env)))
              (make-c99-stage-err 'C99-STAGE-003 "Unsupported C99 statement in Now evaluator" (car stmt)))))))))

(define (%c99-now-call-fn dict mem lenv fns fn-node arg-vals global-env depth)
  (if (> depth (c99-stage-dict-depth-limit dict))
      (make-c99-stage-err 'C99-STAGE-DEPTH "C99 Now recursion depth exceeded (CWE-400)" depth)
      (let* ((ret-ty (c-strip-atomic (list-ref fn-node 2)))
             (params (list-ref fn-node 4))
             (body (list-ref fn-node 5)))
        (let bind ((ps params) (vs arg-vals) (cur-env global-env))
          (if (null? ps)
              (let ((sr (%c99-now-eval-stmt dict mem lenv fns cur-env body (+ depth 1))))
                (cond
                  ((c99-stage-err? sr) sr)
                  ((eq? (car sr) 'ret)
                   (let ((rv (cadr sr)))
                     (list 'ok (if (integer? rv) (c99-stage-cast-int rv ret-ty) rv))))
                  (else (list 'ok 0))))
              (let* ((p (car ps))
                     (u-sym (list-ref p 0))
                     (pty (c-strip-atomic (list-ref p 2)))
                     (val (if (pair? vs) (car vs) 0))
                     (sz (c-type-size-in lenv pty))
                     (al (c-type-align-in lenv pty))
                     (addr (%c99-now-mem-alloc! mem sz al)))
                (if (c99-stage-err? addr)
                    addr
                    (let ((st (%c99-now-store-typed! mem lenv addr pty val)))
                      (if (c99-stage-err? st)
                          st
                          (bind (cdr ps)
                                (if (pair? vs) (cdr vs) '())
                                (%c99-now-bind cur-env u-sym addr pty)))))))))))

(define (c99-stage-eval-unit-now typed-unit entry-sym . maybe-args)
  (let ((args (if (pair? maybe-args) (car maybe-args) '()))
        (dict (make-c99-stage-dict 'now 'opt)))
    (if (not (and (pair? typed-unit) (eq? (car typed-unit) 'c-typed-unit) (>= (length typed-unit) 4)))
        (make-c99-stage-err 'C99-STAGE-003 "Malformed c-typed-unit input (CWE-20)" typed-unit)
        (let* ((globals (list-ref typed-unit 1))
               (funcs (list-ref typed-unit 2))
               (lenv (list-ref typed-unit 3))
               (mem (make-c99-now-mem))
               (fn-alist (map (lambda (f) (cons (list-ref f 1) f)) funcs))
               (g-res
                (let gloop ((gs globals) (cur-env '()))
                  (if (null? gs)
                      (list 'ok cur-env)
                      (let ((dr (%c99-now-eval-decl! dict mem lenv fn-alist cur-env (car gs) 0)))
                        (if (c99-stage-err? dr) dr (gloop (cdr gs) (cadr dr))))))))
          (if (c99-stage-err? g-res)
              g-res
              (let ((entry (assq entry-sym fn-alist)))
                (if (not entry)
                    (make-c99-stage-err 'C99-STAGE-003 "Entry function not found in c-typed-unit" entry-sym)
                    (let ((res (%c99-now-call-fn dict mem lenv fn-alist (cdr entry) args (cadr g-res) 0)))
                      (if (c99-stage-err? res)
                          res
                          (cadr res))))))))))

(define (c99-stage-eval-source-now src-text . maybe-entry)
  (let ((entry-sym (if (pair? maybe-entry) (car maybe-entry) 'main)))
    (let* ((ast (parse-c99-preprocessed-string src-text "<c99-now>"))
           (typed (c99-analyze-program ast)))
      (c99-stage-eval-unit-now typed entry-sym '()))))

;;; -----------------------------------------------------------------------
;;; 7. Later PSDS Specializer (CTFE Folding + Layout Evaporation)
;;; -----------------------------------------------------------------------

(define (%c99-spec-collect-mutated stmt acc)
  (cond
    ((not (pair? stmt)) acc)
    ((c-typed? stmt)
     (let* ((in (c-typed-inner stmt))
            (tag (and (pair? in) (car in))))
       (cond
         ((and (eq? tag 'c-assign) (c-typed? (caddr in))
               (pair? (c-typed-inner (caddr in)))
               (eq? (car (c-typed-inner (caddr in))) 'c-var-ref))
          (let ((u (cadr (c-typed-inner (caddr in)))))
            (%c99-spec-collect-mutated (cadddr in) (if (memq u acc) acc (cons u acc)))))
         ((and (eq? tag 'c-unop) (memq (cadr in) '(pre++ pre-- post++ post-- addr))
               (c-typed? (caddr in))
               (pair? (c-typed-inner (caddr in)))
               (eq? (car (c-typed-inner (caddr in))) 'c-var-ref))
          (let ((u (cadr (c-typed-inner (caddr in)))))
            (if (memq u acc) acc (cons u acc))))
         (else
          (let loop ((xs in) (cur acc))
            (if (pair? xs)
                (loop (cdr xs) (%c99-spec-collect-mutated (car xs) cur))
                cur))))))
    (else
     (let loop ((xs stmt) (cur acc))
       (if (pair? xs)
           (loop (cdr xs) (%c99-spec-collect-mutated (car xs) cur))
           cur)))))

(define (%c99-spec-static-const-val node)
  (if (and (c-typed? node) (pair? (c-typed-inner node)))
      (let ((in (c-typed-inner node)))
        (cond
          ((and (eq? (car in) 'c-const-val) (integer? (cadr in))) (cadr in))
          ((and (eq? (car in) 'c-enum-const) (integer? (cadr in))) (cadr in))
          (else #f)))
      #f))

(define (%c99-spec-mk-const ty val sp)
  (make-c-typed ty (list 'c-const-val val (number->string val)) sp))

(define (%c99-spec-expr dict lenv senv mutated node depth)
  (let ((tk (%c99-stage-tick! dict)))
    (cond
      ((c99-stage-err? tk) tk)
      ((> depth (c99-stage-dict-depth-limit dict))
       (make-c99-stage-err 'C99-STAGE-DEPTH "C99 specialization depth exceeded (CWE-400)" depth))
      ((not (c-typed? node)) node)
      ((eq? (c99-stage-dict-tier dict) 'fast) node)
      (else
       (let* ((ty (c-strip-atomic (c-typed-type node)))
              (sp (c-typed-span node))
              (in (c-typed-inner node))
              (tag (if (pair? in) (car in) #f)))
         (case tag
           ((c-const-val c-enum-const) node)
           ((c-var-ref)
            (let* ((u (cadr in))
                   (hit (and (not (memq u mutated)) (assq u senv))))
              (if (and hit (c99-psds-static-int? (cdr hit)))
                  (let ((pt (%c99-stage-psds-tick! dict 1)))
                    (if (c99-stage-err? pt)
                        pt
                        (%c99-spec-mk-const ty (c99-psds-static-int-val (cdr hit)) sp)))
                  node)))
           ((c-unop)
            (let ((op (cadr in))
                  (sub (%c99-spec-expr dict lenv senv mutated (caddr in) (+ depth 1))))
              (if (c99-stage-err? sub)
                  sub
                  (let ((sv (if (memq op '(neg uplus lnot bit-not))
                                (%c99-spec-static-const-val sub)
                                #f)))
                    (if sv
                        (let ((fv (c99-stage-eval-ice-unop op sv #f)))
                          (if (integer? fv)
                              (%c99-spec-mk-const ty (c99-stage-cast-int fv ty) sp)
                              (make-c-typed (c-typed-type node) (list 'c-unop op sub) sp)))
                        (make-c-typed (c-typed-type node) (list 'c-unop op sub) sp))))))
           ((c-binop)
            (let* ((op (cadr in))
                   (l (%c99-spec-expr dict lenv senv mutated (caddr in) (+ depth 1))))
              (if (c99-stage-err? l)
                  l
                  (let ((r (%c99-spec-expr dict lenv senv mutated (cadddr in) (+ depth 1))))
                    (if (c99-stage-err? r)
                        r
                        (let ((lv (%c99-spec-static-const-val l))
                              (rv (%c99-spec-static-const-val r)))
                          (if (and lv rv (not (c-pointer-type? (c-strip-atomic (c-typed-type l)))))
                              (let ((fv (c99-stage-eval-ice-binop op lv rv #f)))
                                (if (integer? fv)
                                    (%c99-spec-mk-const
                                     ty
                                     (if (memq op '(== != < <= > >= land lor))
                                         fv
                                         (c99-stage-cast-int fv ty))
                                     sp)
                                    (make-c-typed (c-typed-type node) (list 'c-binop op l r) sp)))
                              (make-c-typed (c-typed-type node) (list 'c-binop op l r) sp))))))))
           ((c-ternary)
            (let ((c (%c99-spec-expr dict lenv senv mutated (cadr in) (+ depth 1))))
              (if (c99-stage-err? c)
                  c
                  (let ((cv (%c99-spec-static-const-val c)))
                    (if cv
                        (%c99-spec-expr dict lenv senv mutated
                                        (if (= cv 0) (cadddr in) (caddr in))
                                        (+ depth 1))
                        (let ((t (%c99-spec-expr dict lenv senv mutated (caddr in) (+ depth 1))))
                          (if (c99-stage-err? t)
                              t
                              (let ((e (%c99-spec-expr dict lenv senv mutated (cadddr in) (+ depth 1))))
                                (if (c99-stage-err? e)
                                    e
                                    (make-c-typed (c-typed-type node) (list 'c-ternary c t e) sp))))))))))
           ((c-cast c-implicit-cast)
            (let ((dst-ty (c-strip-atomic (cadr in)))
                  (sub (%c99-spec-expr dict lenv senv mutated (caddr in) (+ depth 1))))
              (if (c99-stage-err? sub)
                  sub
                  (let ((sv (%c99-spec-static-const-val sub)))
                    (if (and sv (c-integer-type? dst-ty))
                        (%c99-spec-mk-const dst-ty (c99-stage-cast-int sv dst-ty) sp)
                        (make-c-typed (c-typed-type node) (list tag (cadr in) sub) sp))))))
           ((c-assign)
            (let ((rhs (%c99-spec-expr dict lenv senv mutated (cadddr in) (+ depth 1))))
              (if (c99-stage-err? rhs)
                  rhs
                  (make-c-typed (c-typed-type node) (list 'c-assign (cadr in) (caddr in) rhs) sp))))
           ((c-call)
            (let loop ((as (cddr in)) (acc '()))
              (if (null? as)
                  (make-c-typed (c-typed-type node)
                                (cons 'c-call (cons (cadr in) (reverse acc)))
                                sp)
                  (let ((sr (%c99-spec-expr dict lenv senv mutated (car as) (+ depth 1))))
                    (if (c99-stage-err? sr) sr (loop (cdr as) (cons sr acc)))))))
           (else node)))))))

(define (%c99-spec-stmt dict lenv senv mutated stmt depth)
  (let ((tk (%c99-stage-tick! dict)))
    (cond
      ((c99-stage-err? tk) tk)
      ((> depth (c99-stage-dict-depth-limit dict))
       (make-c99-stage-err 'C99-STAGE-DEPTH "C99 specialization depth exceeded (CWE-400)" depth))
      ((not (pair? stmt)) (cons stmt senv))
      ((eq? (c99-stage-dict-tier dict) 'fast) (cons stmt senv))
      (else
       (case (car stmt)
         ((c-typed-decls)
          (let loop ((ds (cdr stmt)) (cur-senv senv) (acc '()))
            (if (null? ds)
                (cons (cons 'c-typed-decls (reverse acc)) cur-senv)
                (let* ((d (car ds))
                       (u (list-ref d 1))
                       (orig (list-ref d 2))
                       (dty (list-ref d 3))
                       (lk (list-ref d 4))
                       (init (list-ref d 5))
                       (s-init (if init (%c99-spec-expr dict lenv cur-senv mutated init (+ depth 1)) #f)))
                  (if (c99-stage-err? s-init)
                      s-init
                      (let* ((cv (if (and s-init (not (memq u mutated)) (c-integer-type? (c-strip-atomic dty)))
                                     (%c99-spec-static-const-val s-init)
                                     #f))
                             (next-senv (if cv
                                            (cons (cons u (make-c99-psds-const cv dty)) cur-senv)
                                            cur-senv))
                             (nd (if (>= (length d) 7)
                                     (list 'c-typed-decl u orig dty lk s-init (list-ref d 6))
                                     (list 'c-typed-decl u orig dty lk s-init))))
                        (loop (cdr ds) next-senv (cons nd acc))))))))
         ((c-block)
          (let loop ((ss (cdr stmt)) (cur-senv senv) (acc '()))
            (if (null? ss)
                (cons (cons 'c-block (reverse acc)) senv)
                (let ((sr (%c99-spec-stmt dict lenv cur-senv mutated (car ss) (+ depth 1))))
                  (if (c99-stage-err? sr)
                      sr
                      (loop (cdr ss) (cdr sr) (cons (car sr) acc)))))))
         ((c-expr-stmt)
          (if (cadr stmt)
              (let ((er (%c99-spec-expr dict lenv senv mutated (cadr stmt) (+ depth 1))))
                (if (c99-stage-err? er) er (cons (list 'c-expr-stmt er) senv)))
              (cons stmt senv)))
         ((c-return)
          (if (and (pair? (cdr stmt)) (cadr stmt))
              (let ((er (%c99-spec-expr dict lenv senv mutated (cadr stmt) (+ depth 1))))
                (if (c99-stage-err? er) er (cons (list 'c-return er) senv)))
              (cons stmt senv)))
         ((c-if)
          (let ((c (%c99-spec-expr dict lenv senv mutated (cadr stmt) (+ depth 1))))
            (if (c99-stage-err? c)
                c
                (let ((cv (%c99-spec-static-const-val c)))
                  (if cv
                      (if (not (= cv 0))
                          (%c99-spec-stmt dict lenv senv mutated (caddr stmt) (+ depth 1))
                          (if (and (pair? (cdddr stmt)) (cadddr stmt))
                              (%c99-spec-stmt dict lenv senv mutated (cadddr stmt) (+ depth 1))
                              (cons '(c-nop) senv)))
                      (let ((th (%c99-spec-stmt dict lenv senv mutated (caddr stmt) (+ depth 1))))
                        (if (c99-stage-err? th)
                            th
                            (if (and (pair? (cdddr stmt)) (cadddr stmt))
                                (let ((el (%c99-spec-stmt dict lenv senv mutated (cadddr stmt) (+ depth 1))))
                                  (if (c99-stage-err? el)
                                      el
                                      (cons (list 'c-if c (car th) (car el)) senv)))
                                (cons (list 'c-if c (car th) #f) senv)))))))))
         ((c-while)
          (let ((c (%c99-spec-expr dict lenv senv mutated (cadr stmt) (+ depth 1))))
            (if (c99-stage-err? c)
                c
                (let ((b (%c99-spec-stmt dict lenv senv mutated (caddr stmt) (+ depth 1))))
                  (if (c99-stage-err? b) b (cons (list 'c-while c (car b)) senv))))))
         ((c-do-while)
          (let ((b (%c99-spec-stmt dict lenv senv mutated (cadr stmt) (+ depth 1))))
            (if (c99-stage-err? b)
                b
                (let ((c (%c99-spec-expr dict lenv senv mutated (caddr stmt) (+ depth 1))))
                  (if (c99-stage-err? c) c (cons (list 'c-do-while (car b) c) senv))))))
         ((c-for)
          (let* ((init-s (cadr stmt))
                 (cond-e (caddr stmt))
                 (step-e (cadddr stmt))
                 (body-s (list-ref stmt 4))
                 (ir (cond
                       ((not init-s) (cons #f senv))
                       ((and (pair? init-s) (memq (car init-s) '(c-typed-decls c-expr-stmt)))
                        (%c99-spec-stmt dict lenv senv mutated init-s (+ depth 1)))
                       (else
                        (let ((er (%c99-spec-expr dict lenv senv mutated init-s (+ depth 1))))
                          (if (c99-stage-err? er) er (cons er senv)))))))
            (if (c99-stage-err? ir)
                ir
                (let ((cr (if cond-e (%c99-spec-expr dict lenv (cdr ir) mutated cond-e (+ depth 1)) #f)))
                  (if (c99-stage-err? cr)
                      cr
                      (let ((sr (if step-e (%c99-spec-expr dict lenv (cdr ir) mutated step-e (+ depth 1)) #f)))
                        (if (c99-stage-err? sr)
                            sr
                            (let ((br (%c99-spec-stmt dict lenv (cdr ir) mutated body-s (+ depth 1))))
                              (if (c99-stage-err? br)
                                  br
                                  (cons (list 'c-for (car ir) cr sr (car br)) senv))))))))))
         (else
          (cons stmt senv)))))))

(define (c99-stage-specialize-typed-unit typed-unit . maybe-tier)
  (let* ((tier (if (pair? maybe-tier) (car maybe-tier) 'opt))
         (dict (make-c99-stage-dict 'later tier)))
    (cond
      ((c99-stage-err? dict) dict)
      ((not (and (pair? typed-unit) (eq? (car typed-unit) 'c-typed-unit) (>= (length typed-unit) 4)))
       (make-c99-stage-err 'C99-STAGE-003 "Malformed c-typed-unit input (CWE-20)" typed-unit))
      ((eq? tier 'fast) typed-unit)
      (else
       (let* ((globals (list-ref typed-unit 1))
              (funcs (list-ref typed-unit 2))
              (lenv (list-ref typed-unit 3))
              (ext-meta (if (>= (length typed-unit) 5) (list-ref typed-unit 4) '())))
         (let loop ((fs funcs) (acc '()))
           (if (null? fs)
               (if (>= (length typed-unit) 5)
                   (list 'c-typed-unit globals (reverse acc) lenv ext-meta)
                   (list 'c-typed-unit globals (reverse acc) lenv))
               (let* ((fn (car fs))
                      (body (list-ref fn 5))
                      (mutated (%c99-spec-collect-mutated body '()))
                      (br (%c99-spec-stmt dict lenv '() mutated body 0)))
                 (if (c99-stage-err? br)
                     br
                     (let ((nfn (if (>= (length fn) 7)
                                    (list 'c-typed-fn (list-ref fn 1) (list-ref fn 2) (list-ref fn 3)
                                          (list-ref fn 4) (car br) (list-ref fn 6))
                                    (list 'c-typed-fn (list-ref fn 1) (list-ref fn 2) (list-ref fn 3)
                                          (list-ref fn 4) (car br)))))
                       (loop (cdr fs) (cons nfn acc))))))))))))
