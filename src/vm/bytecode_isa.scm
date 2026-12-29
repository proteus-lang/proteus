;;; =======================================================================
;;; Proteus Fast Bytecode VM: Compact Bytecode ISA & Static Verifier
;;; Conforms to DSN-33-43 §9.3, Phase I5-2 & Issue #1014
;;; Pure Proteus R7RS Scheme (compiled AOT to native ELF bin/proteus-vm)
;;; =======================================================================

;; -----------------------------------------------------------------------
;; Opcodes (0 .. 31)
;; -----------------------------------------------------------------------
(define *vm-op-const*     0)  ; [0 const-idx]
(define *vm-op-lref*      1)  ; [1 depth slot]
(define *vm-op-lset*      2)  ; [2 depth slot]
(define *vm-op-lref0*     3)  ; [3 slot]
(define *vm-op-lset0*     4)  ; [4 slot]
(define *vm-op-gref*      5)  ; [5 const-idx(sym)]
(define *vm-op-gset*      6)  ; [6 const-idx(sym)]
(define *vm-op-gdef*      7)  ; [7 const-idx(sym)]
(define *vm-op-pop*       8)  ; [8]
(define *vm-op-jmp*       9)  ; [9 target-pc]
(define *vm-op-jmpf*     10)  ; [10 target-pc]
(define *vm-op-closure*  11)  ; [11 const-idx(proto)]
(define *vm-op-call*     12)  ; [12 argc]
(define *vm-op-tailcall* 13)  ; [13 argc]
(define *vm-op-ret*      14)  ; [14]
(define *vm-op-halt*     15)  ; [15]

;; Specialized zero-overhead fast opcodes
(define *vm-op-add2*     16)  ; [16] a + b
(define *vm-op-sub2*     17)  ; [17] a - b
(define *vm-op-mul2*     18)  ; [18] a * b
(define *vm-op-lt2*      19)  ; [19] a < b
(define *vm-op-le2*      20)  ; [20] a <= b
(define *vm-op-gt2*      21)  ; [21] a > b
(define *vm-op-ge2*      22)  ; [22] a >= b
(define *vm-op-num-eq2*  23)  ; [23] a = b
(define *vm-op-cons*     24)  ; [24] (cons a b)
(define *vm-op-car*      25)  ; [25] (car a)
(define *vm-op-cdr*      26)  ; [26] (cdr a)
(define *vm-op-nullp*    27)  ; [27] (null? a)
(define *vm-op-pairp*    28)  ; [28] (pair? a)
(define *vm-op-not*      29)  ; [29] (not a)
(define *vm-op-eqp*      30)  ; [30] (eq? a b)

;; Whitelisted host primitive dispatch (CWE-829 guard)
(define *vm-op-prim*     31)  ; [31 prim-id argc]

;; Compiler-hot superinstructions (#1079)
(define *vm-op-cadr*        32)  ; [32] (cadr a)
(define *vm-op-cddr*        33)  ; [33] (cddr a)
(define *vm-op-caar*        34)  ; [34] (caar a)
(define *vm-op-cdar*        35)  ; [35] (cdar a)
(define *vm-op-caddr*       36)  ; [36] (caddr a)
(define *vm-op-cadddr*      37)  ; [37] (cadddr a)
(define *vm-op-symbolp*     38)  ; [38] (symbol? a)
(define *vm-op-stringp*     39)  ; [39] (string? a)
(define *vm-op-vectorp*     40)  ; [40] (vector? a)
(define *vm-op-integerp*    41)  ; [41] (integer? a)
(define *vm-op-memq*        42)  ; [42] (memq a b)
(define *vm-op-assq*        43)  ; [43] (assq a b)
(define *vm-op-vector-ref*  44)  ; [44] (vector-ref v i)
(define *vm-op-vector-set*  45)  ; [45] (vector-set! v i x)
(define *vm-op-string-eq*   46)  ; [46] (string=? a b)
(define *vm-op-set-car*     47)  ; [47] (set-car! p x)
(define *vm-op-set-cdr*     48)  ; [48] (set-cdr! p x)
(define *vm-op-list-ref*    49)  ; [49] (list-ref xs i)
(define *vm-op-equalp*      50)  ; [50] (equal? a b)
(define *vm-op-str-append2* 51)  ; [51] (string-append a b)
(define *vm-op-list*        52)  ; [52 argc] (list a_0 ... a_{argc-1})
(define *vm-op-length*      53)  ; [53] (length xs)
(define *vm-op-reverse*       54)  ; [54] (reverse xs)
(define *vm-op-append2*       55)  ; [55] (append a b)
(define *vm-op-lset0-pop*     56)  ; [56 slot] pop tos into slot
(define *vm-op-bitwise-and2*  57)  ; [57] (bitwise-and a b)
(define *vm-op-bitwise-ior2*  58)  ; [58] (bitwise-ior a b)
(define *vm-op-vector-length* 59)  ; [59] (vector-length v)
(define *vm-op-assv*          60)  ; [60] (assv k alist)
(define *vm-op-memv*          61)  ; [61] (memv k lst)
(define *vm-op-quotient*                62)  ; [62] (quotient a b)
(define *vm-op-modulo*                  63)  ; [63] (modulo a b)

;; Fused Loop / Accumulator Superinstructions (#1086)
(define *vm-op-lref0-car*               64)  ; [64 slot]
(define *vm-op-lref0-cdr*               65)  ; [65 slot]
(define *vm-op-lt2-jmpf*                66)  ; [66 tgt]
(define *vm-op-le2-jmpf*                67)  ; [67 tgt]
(define *vm-op-num-eq2-jmpf*            68)  ; [68 tgt]
(define *vm-op-eqp-jmpf*                69)  ; [69 tgt]
(define *vm-op-nullp-jmpf*              70)  ; [70 tgt]
(define *vm-op-pairp-jmpf*              71)  ; [71 tgt]
(define *vm-op-not-jmpf*                72)  ; [72 tgt]
(define *vm-op-lref0-nullp-jmpf*        73)  ; [73 slot tgt]
(define *vm-op-lref0-pairp-jmpf*        74)  ; [74 slot tgt]
(define *vm-op-lref0-eq-const-jmpf*     75)  ; [75 slot ci tgt]
(define *vm-op-lref0-num-eq-const-jmpf* 76)  ; [76 slot ci tgt]
(define *vm-op-lref0-lt-const-jmpf*     77)  ; [77 slot ci tgt]
(define *vm-op-lref0-add-imm*           78)  ; [78 slot imm]
(define *vm-op-lref0-lref0-add*         79)  ; [79 s1 s2]
(define *vm-op-lref0-add-imm-set!*      80)  ; [80 src imm dst]
(define *vm-op-lref0-lref0-add-set!*    81)  ; [81 s1 s2 dst]
(define *vm-op-ash2*                    82)  ; [82] (arithmetic-shift a b) (#1370)
(define *vm-op-bitwise-xor2*            83)  ; [83] (bitwise-xor a b) (#1370)
(define *vm-op-max*                     83)

(define (vm-op-size op)
  (cond
    ((or (= op *vm-op-lref0-eq-const-jmpf*)
         (= op *vm-op-lref0-num-eq-const-jmpf*)
         (= op *vm-op-lref0-lt-const-jmpf*)
         (= op *vm-op-lref0-add-imm-set!*)
         (= op *vm-op-lref0-lref0-add-set!*)) 4)
    ((or (= op *vm-op-lref*) (= op *vm-op-lset*) (= op *vm-op-prim*)
         (= op *vm-op-lref0-nullp-jmpf*) (= op *vm-op-lref0-pairp-jmpf*)
         (= op *vm-op-lref0-add-imm*) (= op *vm-op-lref0-lref0-add*)) 3)
    ((or (= op *vm-op-const*) (= op *vm-op-lref0*) (= op *vm-op-lset0*)
         (= op *vm-op-lset0-pop*)
         (= op *vm-op-gref*) (= op *vm-op-gset*) (= op *vm-op-gdef*)
         (= op *vm-op-jmp*) (= op *vm-op-jmpf*) (= op *vm-op-closure*)
         (= op *vm-op-call*) (= op *vm-op-tailcall*) (= op *vm-op-list*)
         (= op *vm-op-lref0-car*) (= op *vm-op-lref0-cdr*)
         (and (>= op *vm-op-lt2-jmpf*) (<= op *vm-op-not-jmpf*))) 2)
    (else 1)))

;; -----------------------------------------------------------------------
;; Proto Representation:
;;   #( %vm-proto name code-vec const-vec arity rest? num-locals max-stack gcache-vec escapes? tier1-meta call-count tier1-entry )
;; -----------------------------------------------------------------------
(define (%vm-code-has-closure? code-vec)
  (if (not (vector? code-vec))
      #t
      (let ((n (vector-length code-vec)))
        (let loop ((pc 0))
          (if (>= pc n)
              #f
              (let ((op (vector-ref code-vec pc)))
                (if (not (and (integer? op) (>= op 0) (<= op *vm-op-max*)))
                    #t
                    (if (= op *vm-op-closure*)
                        #t
                        (loop (+ pc (vm-op-size op)))))))))))

(define (vm-make-proto name code-vec const-vec arity rest? num-locals max-stack)
  (let ((v (make-vector 19 #f)))
    (vector-set! v 0 '%vm-proto)
    (vector-set! v 1 name)
    (vector-set! v 2 code-vec)
    (vector-set! v 3 const-vec)
    (vector-set! v 4 arity)
    (vector-set! v 5 (if rest? #t #f))
    (vector-set! v 6 num-locals)
    (vector-set! v 7 max-stack)
    (vector-set! v 8 (make-vector (if (vector? const-vec) (vector-length const-vec) 0) #f))
    (vector-set! v 9 (%vm-code-has-closure? code-vec))
    (vector-set! v 10 #f)
    (vector-set! v 11 0)
    (vector-set! v 12 #f)
    (vector-set! v 13 0)
    (vector-set! v 14 0)
    (vector-set! v 15 #f)
    (vector-set! v 16 0)
    (vector-set! v 17 0)
    (vector-set! v 18 0)
    v))

(define (vm-proto? x)
  (and (vector? x)
       (= (vector-length x) 19)
       (eq? (vector-ref x 0) '%vm-proto)))

(define (vm-proto-name p)       (vector-ref p 1))
(define (vm-proto-code p)       (vector-ref p 2))
(define (vm-proto-consts p)     (vector-ref p 3))
(define (vm-proto-arity p)      (vector-ref p 4))
(define (vm-proto-rest? p)      (vector-ref p 5))
(define (vm-proto-num-locals p) (vector-ref p 6))
(define (vm-proto-max-stack p)  (vector-ref p 7))
(define (vm-proto-gcache p)     (vector-ref p 8))
(define (vm-proto-escapes? p)   (vector-ref p 9))
(define (vm-proto-tier1-meta p) (vector-ref p 10))
(define (vm-proto-set-tier1-meta! p m) (vector-set! p 10 m))
(define (vm-proto-call-count p) (vector-ref p 11))
(define (vm-proto-set-call-count! p c) (vector-set! p 11 c))
(define (vm-proto-tier1-entry p) (vector-ref p 12))
(define (vm-proto-set-tier1-entry! p e) (vector-set! p 12 e))
(define (vm-proto-tier-level p) (vector-ref p 13))
(define (vm-proto-set-tier-level! p lvl) (vector-set! p 13 lvl))
(define (vm-proto-tier1-dispatches p) (vector-ref p 14))
(define (vm-proto-set-tier1-dispatches! p c) (vector-set! p 14 c))
(define (vm-proto-osr-table p) (vector-ref p 15))
(define (vm-proto-set-osr-table! p t) (vector-set! p 15 t))
(define (vm-proto-upcall-count p) (vector-ref p 16))
(define (vm-proto-set-upcall-count! p c) (vector-set! p 16 c))
(define (vm-proto-slow-upcall-count p) (vector-ref p 17))
(define (vm-proto-set-slow-upcall-count! p c) (vector-set! p 17 c))
(define (vm-proto-alloc-dispatches p) (vector-ref p 18))
(define (vm-proto-set-alloc-dispatches! p c) (vector-set! p 18 c))

;; -----------------------------------------------------------------------
;; Whitelisted Host Primitive Table (CWE-829 Prevention)
;; -----------------------------------------------------------------------
(define *vm-prim-names*
  '#(+ - * / = < <= > >=
     cons car cdr null? pair? not eq? eqv? equal?
     vector-ref vector-set! vector-length make-vector
     string-length string-ref string-set!
     bytevector-length bytevector-u8-ref
     list length append reverse
     number? boolean? symbol? string? vector? char? procedure?))

(define (vm-prim-count)
  (vector-length *vm-prim-names*))

(define (vm-lookup-prim-id sym)
  (let ((n (vector-length *vm-prim-names*)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((eq? (vector-ref *vm-prim-names* i) sym) i)
        (else (loop (+ i 1)))))))

;; -----------------------------------------------------------------------
;; Static Bytecode Verifier (CWE-125 / CWE-787 / CWE-829)
;; Returns (list #t 'ok) or (list #f reason-string)
;; -----------------------------------------------------------------------
(define (%vm-nonneg-int? x)
  (and (integer? x) (exact? x) (>= x 0)))

(define (verify-bytecode-proto proto)
  (cond
    ((not (vm-proto? proto))
     (list #f "bytecode-verifier: expected %vm-proto vector"))
    ((not (vector? (vm-proto-code proto)))
     (list #f "bytecode-verifier: code-vec must be a vector"))
    ((not (vector? (vm-proto-consts proto)))
     (list #f "bytecode-verifier: const-vec must be a vector"))
    ((not (%vm-nonneg-int? (vm-proto-arity proto)))
     (list #f "bytecode-verifier: negative or non-integer arity"))
    ((not (%vm-nonneg-int? (vm-proto-num-locals proto)))
     (list #f "bytecode-verifier: negative or non-integer num-locals"))
    ((not (%vm-nonneg-int? (vm-proto-max-stack proto)))
     (list #f "bytecode-verifier: negative or non-integer max-stack"))
    (else
     (let* ((code (vm-proto-code proto))
            (consts (vm-proto-consts proto))
            (code-len (vector-length code))
            (const-len (vector-length consts))
            (num-locals (vm-proto-num-locals proto))
            (prim-cnt (vm-prim-count))
            (starts (make-vector (if (> code-len 0) code-len 1) #f)))
       (if (= code-len 0)
           (list #f "bytecode-verifier: empty code vector")
           ;; Pass 1: Decode instruction lengths & record valid PC boundaries
           (let pass1 ((pc 0))
             (cond
               ((= pc code-len)
                ;; Pass 2: Validate operands, jump targets, and nested protos
                (let pass2 ((pc2 0))
                  (if (= pc2 code-len)
                      ;; Pass 3: Recursively verify nested protos in constant pool
                      (let pass3 ((ci 0))
                        (if (= ci const-len)
                            (list #t 'ok)
                            (let ((cv (vector-ref consts ci)))
                              (if (vm-proto? cv)
                                  (let ((sub (verify-bytecode-proto cv)))
                                    (if (car sub)
                                        (pass3 (+ ci 1))
                                        sub))
                                  (pass3 (+ ci 1))))))
                      (let* ((op (vector-ref code pc2))
                             (sz (vm-op-size op)))
                        (cond
                          ((or (= op *vm-op-jmp*) (= op *vm-op-jmpf*)
                               (and (>= op *vm-op-lt2-jmpf*) (<= op *vm-op-not-jmpf*)))
                           (let ((tgt (vector-ref code (+ pc2 1))))
                             (if (and (%vm-nonneg-int? tgt)
                                      (< tgt code-len)
                                      (vector-ref starts tgt))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid jump target PC"))))
                          ((or (= op *vm-op-const*) (= op *vm-op-gref*)
                               (= op *vm-op-gset*) (= op *vm-op-gdef*))
                           (let ((idx (vector-ref code (+ pc2 1))))
                             (if (and (%vm-nonneg-int? idx) (< idx const-len))
                                 (if (and (or (= op *vm-op-gref*)
                                              (= op *vm-op-gset*)
                                              (= op *vm-op-gdef*))
                                          (not (symbol? (vector-ref consts idx))))
                                     (list #f "bytecode-verifier: global op constant must be symbol")
                                     (pass2 (+ pc2 sz)))
                                 (list #f "bytecode-verifier: constant index out of bounds"))))
                          ((= op *vm-op-closure*)
                           (let ((idx (vector-ref code (+ pc2 1))))
                             (if (and (%vm-nonneg-int? idx)
                                      (< idx const-len)
                                      (vm-proto? (vector-ref consts idx)))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: closure constant must be valid proto"))))
                          ((or (= op *vm-op-lref0*) (= op *vm-op-lset0*) (= op *vm-op-lset0-pop*)
                               (= op *vm-op-lref0-car*) (= op *vm-op-lref0-cdr*))
                           (let ((slot (vector-ref code (+ pc2 1))))
                             (if (and (%vm-nonneg-int? slot) (< slot num-locals))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: local slot out of bounds"))))
                          ((or (= op *vm-op-lref0-nullp-jmpf*) (= op *vm-op-lref0-pairp-jmpf*))
                           (let ((slot (vector-ref code (+ pc2 1)))
                                 (tgt (vector-ref code (+ pc2 2))))
                             (if (and (%vm-nonneg-int? slot) (< slot num-locals)
                                      (%vm-nonneg-int? tgt) (< tgt code-len) (vector-ref starts tgt))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-pred-jmpf operands"))))
                          ((and (>= op *vm-op-lref0-eq-const-jmpf*)
                                (<= op *vm-op-lref0-lt-const-jmpf*))
                           (let ((slot (vector-ref code (+ pc2 1)))
                                 (ci (vector-ref code (+ pc2 2)))
                                 (tgt (vector-ref code (+ pc2 3))))
                             (if (and (%vm-nonneg-int? slot) (< slot num-locals)
                                      (%vm-nonneg-int? ci) (< ci const-len)
                                      (%vm-nonneg-int? tgt) (< tgt code-len) (vector-ref starts tgt))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-cmp-const-jmpf operands"))))
                          ((= op *vm-op-lref0-add-imm*)
                           (let ((slot (vector-ref code (+ pc2 1)))
                                 (imm (vector-ref code (+ pc2 2))))
                             (if (and (%vm-nonneg-int? slot) (< slot num-locals)
                                      (integer? imm) (exact? imm) (>= imm -32768) (<= imm 32767))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-add-imm operands"))))
                          ((= op *vm-op-lref0-lref0-add*)
                           (let ((s1 (vector-ref code (+ pc2 1)))
                                 (s2 (vector-ref code (+ pc2 2))))
                             (if (and (%vm-nonneg-int? s1) (< s1 num-locals)
                                      (%vm-nonneg-int? s2) (< s2 num-locals))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-lref0-add slots"))))
                          ((= op *vm-op-lref0-add-imm-set!*)
                           (let ((src (vector-ref code (+ pc2 1)))
                                 (imm (vector-ref code (+ pc2 2)))
                                 (dst (vector-ref code (+ pc2 3))))
                             (if (and (%vm-nonneg-int? src) (< src num-locals)
                                      (%vm-nonneg-int? dst) (< dst num-locals)
                                      (integer? imm) (exact? imm) (>= imm -32768) (<= imm 32767))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-add-imm-set! operands"))))
                          ((= op *vm-op-lref0-lref0-add-set!*)
                           (let ((s1 (vector-ref code (+ pc2 1)))
                                 (s2 (vector-ref code (+ pc2 2)))
                                 (dst (vector-ref code (+ pc2 3))))
                             (if (and (%vm-nonneg-int? s1) (< s1 num-locals)
                                      (%vm-nonneg-int? s2) (< s2 num-locals)
                                      (%vm-nonneg-int? dst) (< dst num-locals))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref0-lref0-add-set! slots"))))
                          ((or (= op *vm-op-lref*) (= op *vm-op-lset*))
                           (let ((depth (vector-ref code (+ pc2 1)))
                                 (slot (vector-ref code (+ pc2 2))))
                             (if (and (%vm-nonneg-int? depth) (%vm-nonneg-int? slot))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid lref/lset depth or slot"))))
                          ((or (= op *vm-op-call*) (= op *vm-op-tailcall*))
                           (let ((argc (vector-ref code (+ pc2 1))))
                             (if (%vm-nonneg-int? argc)
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid call argc"))))
                          ((= op *vm-op-list*)
                           (let ((argc (vector-ref code (+ pc2 1))))
                             (if (%vm-nonneg-int? argc)
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid list argc"))))
                          ((= op *vm-op-prim*)
                           (let ((pid (vector-ref code (+ pc2 1)))
                                 (argc (vector-ref code (+ pc2 2))))
                             (if (and (%vm-nonneg-int? pid)
                                      (< pid prim-cnt)
                                      (%vm-nonneg-int? argc))
                                 (pass2 (+ pc2 sz))
                                 (list #f "bytecode-verifier: invalid prim id or argc"))))
                          (else
                           (pass2 (+ pc2 sz))))))))
               (else
                (let ((op (vector-ref code pc)))
                  (if (or (not (%vm-nonneg-int? op)) (> op *vm-op-max*))
                      (list #f "bytecode-verifier: invalid opcode")
                      (let ((sz (vm-op-size op)))
                        (if (> (+ pc sz) code-len)
                            (list #f "bytecode-verifier: truncated instruction operands")
                            (begin
                              (vector-set! starts pc #t)
                              (pass1 (+ pc sz)))))))))))))))
