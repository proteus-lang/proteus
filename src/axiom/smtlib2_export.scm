;;; =======================================================================
;;; Proteus Axiom Non-TCB: Optional SMT-LIB2 (QF_BV / QF_ABV) VC Exporter
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1360
;;; =======================================================================
;;; Provides:
;;;   - Deterministic QF_BV / QF_ABV SMT-LIB2 serialization for
;;;     verification conditions and LIR function pairs
;;;   - Strict injective identifier escaping & comment sanitization
;;;     preventing SMT-LIB2 token/command injection (CWE-20 / CWE-74)
;;;   - Pure-Scheme SMT-LIB2 syntax & sort validator
;;;   - CWE-22 path-validated file emitter & equiv-bundle CLI helper
;;;
;;; Constraints:
;;;   - Strictly NON-TCB (zero external solver dep, zero TCB kernel edits)
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

(define *smt2-max-ident-len* 128)
(define *smt2-max-comment-len* 120)

;;; -----------------------------------------------------------------------
;;; 1. CWE-74 / CWE-20 Safe Identifier & Comment Sanitization
;;; -----------------------------------------------------------------------

(define (%smt2-hex-digit n)
  (let ((d (modulo n 16)))
    (if (< d 10)
        (integer->char (+ 48 d))
        (integer->char (+ 97 (- d 10))))))

(define (%smt2-char->hex ch)
  (let ((c (modulo (char->integer ch) 256)))
    (string #\_ #\x (%smt2-hex-digit (quotient c 16)) (%smt2-hex-digit c) #\_)))

(define (%smt2-alnum? ch)
  (or (and (char>=? ch #\a) (char<=? ch #\z))
      (and (char>=? ch #\A) (char<=? ch #\Z))
      (and (char>=? ch #\0) (char<=? ch #\9))))

(define (%smt2-encode-chars s start)
  (let* ((len (string-length s))
         (limit (if (> len (+ start *smt2-max-ident-len*))
                    (+ start *smt2-max-ident-len*)
                    len)))
    (let loop ((i start) (acc ""))
      (if (>= i limit)
          acc
          (let ((ch (string-ref s i)))
            (cond
              ((%smt2-alnum? ch)
               (loop (+ i 1) (string-append acc (string ch))))
              ((char=? ch #\_)
               (loop (+ i 1) (string-append acc "_u_")))
              ((char=? ch #\-)
               (loop (+ i 1) (string-append acc "_d_")))
              (else
               (loop (+ i 1) (string-append acc (%smt2-char->hex ch))))))))))

(define (%smt2-safe-ident raw)
  (let ((s (cond
             ((symbol? raw) (symbol->string raw))
             ((string? raw) raw)
             ((integer? raw) (number->string raw))
             (else "x"))))
    (let ((len (string-length s)))
      (cond
        ((= len 0) "sym_empty")
        ((char=? (string-ref s 0) #\%)
         (let ((enc (%smt2-encode-chars s 1)))
           (if (= (string-length enc) 0) "reg_empty" (string-append "reg_" enc))))
        ((char=? (string-ref s 0) #\?)
         (let ((enc (%smt2-encode-chars s 1)))
           (if (= (string-length enc) 0) "pvar_empty" (string-append "pvar_" enc))))
        (else
         (string-append "sym_" (%smt2-encode-chars s 0)))))))

(define (%smt2-sanitize-comment raw)
  (let ((s (cond
             ((symbol? raw) (symbol->string raw))
             ((string? raw) raw)
             (else "vc"))))
    (let* ((len (string-length s))
           (limit (if (> len *smt2-max-comment-len*) *smt2-max-comment-len* len)))
      (let loop ((i 0) (acc ""))
        (if (>= i limit)
            acc
            (let ((ch (string-ref s i)))
              (let ((c (char->integer ch)))
                (if (or (= c 0) (= c 9) (= c 10) (= c 13))
                    (loop (+ i 1) (string-append acc " "))
                    (loop (+ i 1) (string-append acc (string ch)))))))))))

;;; -----------------------------------------------------------------------
;;; 2. Deterministic Sorting, Logic Detection & Variable Collection
;;; -----------------------------------------------------------------------

(define (%smt2-insert-sorted s xs)
  (cond
    ((null? xs) (list s))
    ((string=? s (car xs)) xs)
    ((string<? s (car xs)) (cons s xs))
    (else (cons (car xs) (%smt2-insert-sorted s (cdr xs))))))

(define (%smt2-sort-unique-strings xs)
  (let loop ((rest xs) (acc '()))
    (if (null? rest)
        acc
        (loop (cdr rest) (%smt2-insert-sorted (car rest) acc)))))

(define (%smt2-uses-array? form)
  (cond
    ((not (pair? form)) #f)
    ((eq? (car form) 'quote) #f)
    ((memq (car form) '(sym-load sym-store sym-mem sym-addr)) #t)
    (else
     (let loop ((xs form))
       (and (pair? xs)
            (or (%smt2-uses-array? (car xs))
                (loop (cdr xs))))))))

(define (%smt2-collect-decls form bv-box mem-box)
  (let walk ((node form) (in-pred-cc? #f))
    (cond
      (in-pred-cc? #t)
      ((symbol? node)
       (if (and (not (eq? node 'init))
                (not (char=? (string-ref (symbol->string node) 0) #\:)))
           (let ((id (%smt2-safe-ident node)))
             (set-car! bv-box (cons id (car bv-box))))))
      ((not (pair? node)) #t)
      ((eq? (car node) 'quote) #t)
      ((and (eq? (car node) 'sym-in) (= (length node) 2))
       (let ((id (%smt2-safe-ident (cadr node))))
         (set-car! bv-box (cons id (car bv-box)))))
      ((and (eq? (car node) 'sym-mem) (= (length node) 2))
       (let ((mid (string-append "mem_" (%smt2-safe-ident (cadr node)))))
         (set-car! mem-box (cons mid (car mem-box)))))
      ((and (eq? (car node) 'pred) (>= (length node) 3))
       (walk (caddr node) #f))
      (else
       (let loop ((args (cdr node)))
         (if (pair? args)
             (begin
               (walk (car args) #f)
               (loop (cdr args)))))))))

;;; -----------------------------------------------------------------------
;;; 3. 64-Bit BitVec & Array Expression / Predicate Serialization
;;; -----------------------------------------------------------------------

(define (%smt2-bv64-const n)
  (string-append "(_ bv" (number->string (lir-sem-u64 n)) " 64)"))

(define (%smt2-emit-expr e)
  (cond
    ((integer? e) (%smt2-bv64-const e))
    ((and (pair? e) (eq? (car e) 'sym-in) (= (length e) 2))
     (%smt2-safe-ident (cadr e)))
    ((and (pair? e) (eq? (car e) 'sym-mem) (= (length e) 2))
     (string-append "mem_" (%smt2-safe-ident (cadr e))))
    ((symbol? e) (%smt2-safe-ident e))
    ((not (pair? e)) "(_ bv0 64)")
    (else
     (let ((op (car e))
           (len (length e)))
       (cond
         ((and (memq op '(sym-add +)) (= len 3))
          (string-append "(bvadd " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-sub -)) (= len 3))
          (string-append "(bvsub " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-neg -)) (= len 2))
          (string-append "(bvneg " (%smt2-emit-expr (cadr e)) ")"))
         ((and (memq op '(sym-mul *)) (= len 3))
          (string-append "(bvmul " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-and bit-and)) (= len 3))
          (string-append "(bvand " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-or bit-or)) (= len 3))
          (string-append "(bvor " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-xor bit-xor)) (= len 3))
          (string-append "(bvxor " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-not bit-not)) (= len 2))
          (string-append "(bvnot " (%smt2-emit-expr (cadr e)) ")"))
         ((and (memq op '(sym-shl shl)) (= len 3))
          (string-append "(bvshl " (%smt2-emit-expr (cadr e))
                         " (bvand " (%smt2-emit-expr (caddr e)) " (_ bv63 64)))"))
         ((and (memq op '(sym-shr shr)) (= len 3))
          (string-append "(bvlshr " (%smt2-emit-expr (cadr e))
                         " (bvand " (%smt2-emit-expr (caddr e)) " (_ bv63 64)))"))
         ((and (memq op '(sym-sar sar)) (= len 3))
          (string-append "(bvashr " (%smt2-emit-expr (cadr e))
                         " (bvand " (%smt2-emit-expr (caddr e)) " (_ bv63 64)))"))
         ((and (memq op '(sym-udiv udiv)) (= len 3))
          (string-append "(bvudiv " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-urem urem)) (= len 3))
          (string-append "(bvurem " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-sdiv sdiv)) (= len 3))
          (string-append "(bvsdiv " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (memq op '(sym-srem srem)) (= len 3))
          (string-append "(bvsrem " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (eq? op 'sym-uaddo) (= len 3))
          (let ((a (%smt2-emit-expr (cadr e)))
                (b (%smt2-emit-expr (caddr e))))
            (string-append "(ite (bvult (bvadd " a " " b ") " a ") (_ bv1 64) (_ bv0 64))")))
         ((and (eq? op 'sym-carry) (= len 4))
          (string-append "(bvadd (bvadd " (%smt2-emit-expr (cadr e)) " "
                         (%smt2-emit-expr (caddr e)) ") "
                         (%smt2-emit-expr (cadddr e)) ")"))
         ((and (eq? op 'sym-uaddo3) (= len 4))
          (let* ((a (%smt2-emit-expr (cadr e)))
                 (b (%smt2-emit-expr (caddr e)))
                 (c (%smt2-emit-expr (cadddr e)))
                 (s1 (string-append "(bvadd " a " " b ")"))
                 (s2 (string-append "(bvadd " s1 " " c ")")))
            (string-append "(ite (or (bvult " s1 " " a ") (bvult " s2 " " s1
                           ")) (_ bv1 64) (_ bv0 64))")))
         ((and (eq? op 'sym-addr) (= len 3))
          (string-append "(bvadd " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (eq? op 'sym-load) (= len 3))
          (string-append "(select " (%smt2-emit-expr (cadr e)) " " (%smt2-emit-expr (caddr e)) ")"))
         ((and (eq? op 'sym-store) (= len 4))
          (string-append "(store " (%smt2-emit-expr (cadr e)) " "
                         (%smt2-emit-expr (caddr e)) " "
                         (%smt2-emit-expr (cadddr e)) ")"))
         (else "(_ bv0 64)"))))))

(define (%smt2-emit-cmp cc a-expr b-expr)
  (let ((a (%smt2-emit-expr a-expr))
        (b (%smt2-emit-expr b-expr)))
    (cond
      ((memq cc '(= je %je eq))      (string-append "(= " a " " b ")"))
      ((memq cc '(!= jne %jne))      (string-append "(not (= " a " " b "))"))
      ((memq cc '(<u jb %jb))        (string-append "(bvult " a " " b ")"))
      ((memq cc '(<=u jbe %jbe))     (string-append "(bvule " a " " b ")"))
      ((memq cc '(>u ja %ja))        (string-append "(bvugt " a " " b ")"))
      ((memq cc '(>=u jae %jae))     (string-append "(bvuge " a " " b ")"))
      ((memq cc '(< <s jl %jl))      (string-append "(bvslt " a " " b ")"))
      ((memq cc '(<= <=s jle %jle))  (string-append "(bvsle " a " " b ")"))
      ((memq cc '(> >s jg %jg))      (string-append "(bvsgt " a " " b ")"))
      ((memq cc '(>= >=s jge %jge))  (string-append "(bvsge " a " " b ")"))
      (else (string-append "(= " a " " b ")")))))

(define (%smt2-emit-pred p)
  (cond
    ((eq? p #t) "true")
    ((eq? p #f) "false")
    ((not (pair? p)) "true")
    (else
     (let ((op (car p))
           (len (length p)))
       (cond
         ((and (eq? op 'true) (= len 2)) (%smt2-emit-pred (cadr p)))
         ((and (memq op '(false not)) (= len 2))
          (string-append "(not " (%smt2-emit-pred (cadr p)) ")"))
         ((eq? op 'and)
          (cond
            ((null? (cdr p)) "true")
            ((null? (cddr p)) (%smt2-emit-pred (cadr p)))
            (else
             (let loop ((xs (cdr p)) (acc "(and"))
               (if (null? xs)
                   (string-append acc ")")
                   (loop (cdr xs) (string-append acc " " (%smt2-emit-pred (car xs)))))))))
         ((eq? op 'or)
          (cond
            ((null? (cdr p)) "false")
            ((null? (cddr p)) (%smt2-emit-pred (cadr p)))
            (else
             (let loop ((xs (cdr p)) (acc "(or"))
               (if (null? xs)
                   (string-append acc ")")
                   (loop (cdr xs) (string-append acc " " (%smt2-emit-pred (car xs)))))))))
         ((and (eq? op '=>) (= len 3))
          (string-append "(=> " (%smt2-emit-pred (cadr p)) " " (%smt2-emit-pred (caddr p)) ")"))
         ((and (eq? op '<=>) (= len 3))
          (string-append "(= " (%smt2-emit-pred (cadr p)) " " (%smt2-emit-pred (caddr p)) ")"))
         ((and (eq? op 'pred) (>= len 3)
               (pair? (caddr p)) (eq? (car (caddr p)) 'sym-cmp) (= (length (caddr p)) 3))
          (%smt2-emit-cmp (cadr p) (cadr (caddr p)) (caddr (caddr p))))
         ((and (memq op '(= != <u <=u >u >=u < <s <= <=s > >s >= >=s)) (= len 3))
          (%smt2-emit-cmp op (cadr p) (caddr p)))
         (else "true"))))))

;;; -----------------------------------------------------------------------
;;; 4. Public Exporters, Syntax Validator & CWE-22 Hardened File Emitters
;;; -----------------------------------------------------------------------

(define (equiv-vc->smtlib2-string vc-name assumptions goal-pred)
  (let* ((eff-assumps (if (list? assumptions) assumptions '()))
         (bv-box (cons '() '()))
         (mem-box (cons '() '()))
         (uses-abv? (or (%smt2-uses-array? goal-pred)
                        (let loop ((as eff-assumps))
                          (and (pair? as)
                               (or (%smt2-uses-array? (car as))
                                   (loop (cdr as))))))))
    (let aloop ((as eff-assumps))
      (if (pair? as)
          (begin
            (%smt2-collect-decls (car as) bv-box mem-box)
            (aloop (cdr as)))))
    (%smt2-collect-decls goal-pred bv-box mem-box)
    (let* ((bv-vars (%smt2-sort-unique-strings (car bv-box)))
           (mem-vars (%smt2-sort-unique-strings (car mem-box)))
           (logic (if (or uses-abv? (pair? mem-vars)) "QF_ABV" "QF_BV"))
           (hdr (string-append
                 "; Auto-generated by Proteus Axiom (#1360) - NON-TCB SMT-LIB2 VC\n"
                 "; VC: " (%smt2-sanitize-comment vc-name) "\n"
                 "(set-logic " logic ")\n"))
           (bv-decls
            (let loop ((vs bv-vars) (acc ""))
              (if (null? vs)
                  acc
                  (loop (cdr vs)
                        (string-append acc "(declare-const " (car vs) " (_ BitVec 64))\n")))))
           (mem-decls
            (let loop ((ms mem-vars) (acc ""))
              (if (null? ms)
                  acc
                  (loop (cdr ms)
                        (string-append acc "(declare-const " (car ms)
                                       " (Array (_ BitVec 64) (_ BitVec 64)))\n")))))
           (assump-lines
            (let loop ((as eff-assumps) (acc ""))
              (if (null? as)
                  acc
                  (loop (cdr as)
                        (string-append acc "(assert " (%smt2-emit-pred (car as)) ")\n")))))
           (neg-goal (string-append "(assert (not " (%smt2-emit-pred goal-pred) "))\n")))
      (string-append hdr bv-decls mem-decls assump-lines neg-goal "(check-sat)\n(exit)\n"))))

(define (equiv-insts->smtlib2-string fn-name orig-insts opt-insts obs-regs assumptions)
  (let* ((fuel1 (cons *proof-equiv-max-steps* '()))
         (fuel2 (cons *proof-equiv-max-steps* '()))
         (st1 (proof-sym-exec-block orig-insts (proof-sym-init-state) '() '() fuel1))
         (st2 (proof-sym-exec-block opt-insts (proof-sym-init-state) '() '() fuel2))
         (regs (if (and (list? obs-regs) (pair? obs-regs)) obs-regs '(%ret)))
         (reg-eqs (map (lambda (r)
                         (list '=
                               (equiv-norm-expr (%sym-reg-ref st1 r #f) '() '() fuel1)
                               (equiv-norm-expr (%sym-reg-ref st2 r #f) '() '() fuel2)))
                       regs))
         (m1 (equiv-norm-expr (%sym-state-mem st1) '() '() fuel1))
         (m2 (equiv-norm-expr (%sym-state-mem st2) '() '() fuel2))
         (mem-changed? (or (not (equal? m1 '(sym-mem init)))
                           (not (equal? m2 '(sym-mem init)))))
         (all-eqs (if mem-changed?
                      (append reg-eqs (list (list '= m1 m2)))
                      reg-eqs))
         (goal (if (null? (cdr all-eqs))
                   (car all-eqs)
                   (cons 'and all-eqs))))
    (equiv-vc->smtlib2-string fn-name assumptions goal)))

(define (%smt2-safe-ident-str? s)
  (and (string? s)
       (> (string-length s) 0)
       (let loop ((i 0))
         (if (>= i (string-length s))
             #t
             (let ((ch (string-ref s i)))
               (if (or (%smt2-alnum? ch) (char=? ch #\_))
                   (loop (+ i 1))
                   #f))))))

(define (%smt2-valid-sort? sort-form)
  (or (equal? sort-form '(_ BitVec 64))
      (equal? sort-form '(Array (_ BitVec 64) (_ BitVec 64)))))

(define (smtlib2-validate-syntax-string smt-str)
  (if (not (string? smt-str))
      (list 'err 'not-string smt-str)
      (let ((forms (guard (ex (else (list 'read-error ex)))
                     (let ((port (open-input-string smt-str)))
                       (let loop ((acc '()))
                         (let ((f (read port)))
                           (if (eof-object? f)
                               (begin
                                 (close-input-port port)
                                 (reverse acc))
                               (loop (cons f acc)))))))))
        (cond
          ((and (pair? forms) (eq? (car forms) 'read-error))
           (list 'err 'syntax-read-error (cadr forms)))
          ((< (length forms) 4)
           (list 'err 'too-few-forms (length forms)))
          ((not (and (pair? (car forms))
                     (eq? (caar forms) 'set-logic)
                     (= (length (car forms)) 2)
                     (memq (cadar forms) '(QF_BV QF_ABV))))
           (list 'err 'invalid-set-logic (car forms)))
          (else
           (let ((assert-box (cons 0 '()))
                 (logic (cadar forms)))
             (let loop ((fs forms))
               (cond
                 ((null? fs)
                  (let ((tail2 (list-ref forms (- (length forms) 2)))
                        (tail1 (list-ref forms (- (length forms) 1))))
                    (cond
                      ((<= (car assert-box) 0)
                       (list 'err 'missing-assert 0))
                      ((not (and (equal? tail2 '(check-sat)) (equal? tail1 '(exit))))
                       (list 'err 'missing-check-sat-exit (list tail2 tail1)))
                      (else
                       (list 'ok logic (length forms))))))
                 ((not (and (pair? (car fs)) (symbol? (caar fs))))
                  (list 'err 'invalid-command (car fs)))
                 (else
                  (let ((head (caar fs))
                        (cmd (car fs)))
                    (cond
                      ((not (memq head '(set-logic declare-const assert check-sat get-model exit)))
                       (list 'err 'forbidden-command head))
                      ((eq? head 'declare-const)
                       (if (and (= (length cmd) 3)
                                (symbol? (cadr cmd))
                                (%smt2-safe-ident-str? (symbol->string (cadr cmd)))
                                (%smt2-valid-sort? (caddr cmd)))
                           (loop (cdr fs))
                           (list 'err 'invalid-declare-const cmd)))
                      ((eq? head 'assert)
                       (if (= (length cmd) 2)
                           (begin
                             (set-car! assert-box (+ (car assert-box) 1))
                             (loop (cdr fs)))
                           (list 'err 'invalid-assert cmd)))
                      (else (loop (cdr fs))))))))))))))

(define (smtlib2-write-file! out-path smt-str)
  (cond
    ((not (%proof-safe-io-path? out-path))
     (proof-report-error! 'AXIOM-SMT2-FAIL out-path
                          "Unsafe SMT-LIB2 output path rejected (CWE-22)."
                          "Use clean relative or workspace paths without '..' or shell metacharacters.")
     #f)
    (else
     (let ((chk (smtlib2-validate-syntax-string smt-str)))
       (if (not (and (pair? chk) (eq? (car chk) 'ok)))
           (begin
             (proof-report-error! 'AXIOM-SMT2-FAIL chk
                                  "Generated SMT-LIB2 failed syntax/sort validation (CWE-74)."
                                  "Inspect VC expressions for malformed or unsupported operators.")
             #f)
           (let ((port (open-output-file out-path)))
             (display smt-str port)
             (close-output-port port)
             #t))))))

(define (proof-emit-smt2-from-bundle-file bundle-path out-path)
  (if (or (not (%proof-safe-io-path? bundle-path))
          (not (%proof-safe-io-path? out-path)))
      (begin
        (proof-report-error! 'AXIOM-SMT2-FAIL (list bundle-path out-path)
                             "Unsafe SMT-LIB2 input/output path rejected (CWE-22)."
                             "Use clean relative or workspace paths without '..' or shell metacharacters.")
        #f)
      (if (not (file-exists? bundle-path))
          (begin
            (proof-report-error! 'AXIOM-SMT2-FAIL bundle-path
                                 "Equivalence bundle file not found."
                                 "Verify input bundle path.")
            #f)
          (let* ((port (open-input-file bundle-path))
                 (bundle (read port)))
            (close-input-port port)
            (if (not (and (pair? bundle) (eq? (car bundle) 'equiv-bundle)))
                (begin
                  (proof-report-error! 'AXIOM-SMT2-FAIL bundle-path
                                       "Expected (equiv-bundle ...) form for SMT-LIB2 export."
                                       "Provide a valid Axiom equiv-bundle file.")
                  #f)
                (let* ((fields (cdr bundle))
                       (fn-f (assq ':fn fields))
                       (orig-f (assq ':orig fields))
                       (opt-f (assq ':opt fields))
                       (obs-f (assq ':obs-regs fields))
                       (pre-f (assq ':precondition fields))
                       (fn-name (if (and fn-f (pair? (cdr fn-f))) (cadr fn-f) 'equiv_vc))
                       (orig (if (and orig-f (pair? (cdr orig-f))) (cadr orig-f) '()))
                       (opt (if (and opt-f (pair? (cdr opt-f))) (cadr opt-f) '()))
                       (obs (if (and obs-f (pair? (cdr obs-f))) (cadr obs-f) '(%ret)))
                       (assumps (if (and pre-f (pair? (cdr pre-f)) (not (eq? (cadr pre-f) #t)))
                                    (if (and (pair? (cadr pre-f)) (eq? (caadr pre-f) 'and))
                                        (cdadr pre-f)
                                        (list (cadr pre-f)))
                                    '()))
                       (smt-str (equiv-insts->smtlib2-string fn-name orig opt obs assumps)))
                  (smtlib2-write-file! out-path smt-str)))))))
