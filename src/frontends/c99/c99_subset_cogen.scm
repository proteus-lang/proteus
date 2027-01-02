;;; =======================================================================
;;; Proteus C99 Subset Direct Cogen: Stream/CPS Zero-AST MIR Sink,
;;; PSDS Layout Evaporation, 2nd Futamura Projection & Tower-Collapse Check
;;; Issue #1397 / DSN-33-11, DSN-33-21, DSN-33-22 §3.3
;;;
;;; Self-contained (zero eval_in_language.scm / cogen.scm dependency) so
;;; WASM_CC_SRCS builds cleanly and proteus-codegen-preview.wasm stays +0 B.
;;; Strictly conforms to Proteus self-hosting lint_sexpr rules.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Transactional Stream/CPS MIR Sink (<c99-mir-stream-sink>)
;;;    Zero intermediate AST node allocation (ast-allocs == 0).
;;;    Supports speculative mark/rewind! with CWE-400 op/rollback bounds.
;;; -----------------------------------------------------------------------

(define *c99-stream-max-ops* 65536)
(define *c99-stream-max-rollbacks* 100000)

(define (make-c99-mir-stream-sink . maybe-tier)
  (let ((tier (if (pair? maybe-tier) (car maybe-tier) 'opt)))
    (if (not (c99-valid-opt-tier? tier))
        (make-c99-stage-err 'C99-STAGE-002
                            "Invalid C99 stream compile tier (expected fast|opt, CWE-20)"
                            tier)
        ;; #(c99-mir-stream-sink tier insts-rev-box op-cnt-box rollback-cnt-box vreg-cnt-box)
        (vector 'c99-mir-stream-sink
                tier
                (cons '() '())
                (cons 0 '())
                (cons 0 '())
                (cons 0 '())))))

(define (c99-mir-stream-sink? x)
  (and (vector? x) (= (vector-length x) 6) (eq? (vector-ref x 0) 'c99-mir-stream-sink)))

(define (c99-mir-stream-alloc-vreg! sink)
  (let* ((vbox (vector-ref sink 5))
         (id (car vbox)))
    (set-car! vbox (+ id 1))
    (list '%reg (string->symbol (string-append "v" (number->string id))))))

(define (c99-mir-stream-emit! sink inst)
  (let* ((obox (vector-ref sink 3))
         (n (+ (car obox) 1)))
    (if (> n *c99-stream-max-ops*)
        (make-c99-stage-err 'C99-STAGE-STREAM-LIMIT
                            "C99 Stream/CPS MIR op limit exceeded (CWE-400)"
                            *c99-stream-max-ops*)
        (begin
          (set-car! obox n)
          (set-car! (vector-ref sink 2) (cons inst (car (vector-ref sink 2))))
          #t))))

(define (c99-mir-stream-mark sink)
  (list (car (vector-ref sink 2))
        (car (vector-ref sink 3))
        (car (vector-ref sink 5))))

(define (c99-mir-stream-rewind! sink mark)
  (let* ((rbox (vector-ref sink 4))
         (rc (+ (car rbox) 1)))
    (if (> rc *c99-stream-max-rollbacks*)
        (make-c99-stage-err 'C99-STAGE-STREAM-LIMIT
                            "C99 Stream/CPS rollback limit exceeded (CWE-400)"
                            *c99-stream-max-rollbacks*)
        (begin
          (set-car! rbox rc)
          (set-car! (vector-ref sink 2) (list-ref mark 0))
          (set-car! (vector-ref sink 3) (list-ref mark 1))
          (set-car! (vector-ref sink 5) (list-ref mark 2))
          #t))))

(define (c99-mir-stream-finalize sink)
  (reverse (car (vector-ref sink 2))))

(define (c99-mir-stream-stats sink)
  (list (cons 'ops (car (vector-ref sink 3)))
        (cons 'rollbacks (car (vector-ref sink 4)))
        (cons 'ast-allocs 0)
        (cons 'vregs (car (vector-ref sink 5)))))

;;; -----------------------------------------------------------------------
;;; 2. Direct Zero-AST Streaming C99 Expression Compiler (CPS -> MIR)
;;;    Parses integer arithmetic/bitwise/comparison/ternary directly into
;;;    Typed L_mir_ssa instructions without allocating AST nodes.
;;; -----------------------------------------------------------------------

(define (%c99-sc-ws? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(define (%c99-sc-digit? c)
  (and (char>=? c #\0) (char<=? c #\9)))

(define (%c99-sc-alpha? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))
      (char=? c #\_)))

(define (%c99-sc-skip-ws src pos len)
  (if (and (< pos len) (%c99-sc-ws? (string-ref src pos)))
      (%c99-sc-skip-ws src (+ pos 1) len)
      pos))

(define (%c99-sc-match-str src pos len tok)
  (let ((tlen (string-length tok)))
    (if (> (+ pos tlen) len)
        #f
        (let loop ((i 0))
          (if (>= i tlen)
              (+ pos tlen)
              (if (char=? (string-ref src (+ pos i)) (string-ref tok i))
                  (loop (+ i 1))
                  #f))))))

(define (%c99-sc-val-const v) (cons 'const v))
(define (%c99-sc-val-reg r) (cons 'reg r))
(define (%c99-sc-const? x) (and (pair? x) (eq? (car x) 'const)))

(define (%c99-sc-materialize! sink v)
  (if (%c99-sc-const? v)
      (let* ((r (c99-mir-stream-alloc-vreg! sink))
             (em (c99-mir-stream-emit! sink (list '%mov r (cdr v)))))
        (if (c99-stage-err? em) em r))
      (cdr v)))

(define (%c99-sc-binop->mir-op op)
  (case op
    ((+) '%add)
    ((-) '%sub)
    ((*) '%mul)
    ((/) '%idiv)
    ((rem) '%irem)
    ((<<) '%shl)
    ((>>) '%sar)
    ((bit-and) '%bit-and)
    ((bit-or) '%bit-or)
    ((bit-xor) '%bit-xor)
    (else #f)))

(define (%c99-sc-emit-binop! sink op lv rv)
  (let ((tier (vector-ref sink 1)))
    (if (and (eq? tier 'opt) (%c99-sc-const? lv) (%c99-sc-const? rv))
        (let ((fv (c99-stage-eval-ice-binop op (cdr lv) (cdr rv) #t)))
          (if (c99-stage-err? fv)
              fv
              (cons #t (%c99-sc-val-const (c99-stage-cast-int fv 'i64)))))
        (let ((lr (%c99-sc-materialize! sink lv)))
          (if (c99-stage-err? lr)
              lr
              (let ((rr (%c99-sc-materialize! sink rv)))
                (if (c99-stage-err? rr)
                    rr
                    (let* ((dst (c99-mir-stream-alloc-vreg! sink))
                           (mop (%c99-sc-binop->mir-op op))
                           (em (if mop
                                   (c99-mir-stream-emit! sink (list mop dst lr rr))
                                   (c99-mir-stream-emit! sink (list '%cmp dst op lr rr)))))
                      (if (c99-stage-err? em)
                          em
                          (cons #t (%c99-sc-val-reg dst)))))))))))

(define (%c99-sc-parse-primary sink src pos len env depth)
  (if (> depth *c99-stage-max-depth*)
      (make-c99-stage-err 'C99-STAGE-DEPTH "C99 Stream/CPS depth limit exceeded (CWE-400)" depth)
      (let ((p (%c99-sc-skip-ws src pos len)))
        (cond
          ((>= p len)
           (make-c99-stage-err 'C99-STAGE-003 "Unexpected EOF in C99 stream expr" p))
          ((char=? (string-ref src p) #\()
           (let ((inner (%c99-sc-parse-ternary sink src (+ p 1) len env (+ depth 1))))
             (if (c99-stage-err? inner)
                 inner
                 (let ((p2 (%c99-sc-skip-ws src (car inner) len)))
                   (if (and (< p2 len) (char=? (string-ref src p2) #\)))
                       (cons (+ p2 1) (cdr inner))
                       (make-c99-stage-err 'C99-STAGE-003 "Expected ')' in C99 stream expr" p2))))))
          ((char=? (string-ref src p) #\-)
           (let ((sub (%c99-sc-parse-primary sink src (+ p 1) len env (+ depth 1))))
             (if (c99-stage-err? sub)
                 sub
                 (let ((v (cdr sub)))
                   (if (and (eq? (vector-ref sink 1) 'opt) (%c99-sc-const? v))
                       (cons (car sub) (%c99-sc-val-const (- 0 (cdr v))))
                       (let ((r (%c99-sc-materialize! sink v)))
                         (if (c99-stage-err? r)
                             r
                             (let* ((dst (c99-mir-stream-alloc-vreg! sink))
                                    (em (c99-mir-stream-emit! sink (list '%sub dst 0 r))))
                               (if (c99-stage-err? em) em (cons (car sub) (%c99-sc-val-reg dst)))))))))))
          ((%c99-sc-digit? (string-ref src p))
           (let scan ((j p))
             (if (and (< j len) (%c99-sc-digit? (string-ref src j)))
                 (scan (+ j 1))
                 (cons j (%c99-sc-val-const (string->number (substring src p j)))))))
          ((%c99-sc-alpha? (string-ref src p))
           (let scan ((j p))
             (if (and (< j len) (or (%c99-sc-alpha? (string-ref src j))
                                    (%c99-sc-digit? (string-ref src j))))
                 (scan (+ j 1))
                 (let* ((sym (string->symbol (substring src p j)))
                        (hit (assq sym env)))
                   (if hit
                       (cons j (cdr hit))
                       (make-c99-stage-err 'C99-STAGE-003 "Unbound symbol in C99 stream expr" sym))))))
          (else
           (make-c99-stage-err 'C99-STAGE-003 "Unexpected token in C99 stream expr" (string-ref src p)))))))

(define (%c99-sc-parse-mul sink src pos len env depth)
  (let ((lhs (%c99-sc-parse-primary sink src pos len env (+ depth 1))))
    (if (c99-stage-err? lhs)
        lhs
        (let loop ((p (car lhs)) (acc (cdr lhs)))
          (let ((p1 (%c99-sc-skip-ws src p len)))
            (if (>= p1 len)
                (cons p1 acc)
                (let ((ch (string-ref src p1)))
                  (cond
                    ((or (char=? ch #\*) (char=? ch #\/) (char=? ch #\%))
                     (let* ((op (cond ((char=? ch #\*) '*) ((char=? ch #\/) '/) (else 'rem)))
                            (rhs (%c99-sc-parse-primary sink src (+ p1 1) len env (+ depth 1))))
                       (if (c99-stage-err? rhs)
                           rhs
                           (let ((res (%c99-sc-emit-binop! sink op acc (cdr rhs))))
                             (if (c99-stage-err? res) res (loop (car rhs) (cdr res)))))))
                    (else (cons p1 acc))))))))))

(define (%c99-sc-parse-add sink src pos len env depth)
  (let ((lhs (%c99-sc-parse-mul sink src pos len env (+ depth 1))))
    (if (c99-stage-err? lhs)
        lhs
        (let loop ((p (car lhs)) (acc (cdr lhs)))
          (let ((p1 (%c99-sc-skip-ws src p len)))
            (if (>= p1 len)
                (cons p1 acc)
                (let ((ch (string-ref src p1)))
                  (cond
                    ((or (char=? ch #\+) (char=? ch #\-))
                     (let* ((op (if (char=? ch #\+) '+ '-))
                            (rhs (%c99-sc-parse-mul sink src (+ p1 1) len env (+ depth 1))))
                       (if (c99-stage-err? rhs)
                           rhs
                           (let ((res (%c99-sc-emit-binop! sink op acc (cdr rhs))))
                             (if (c99-stage-err? res) res (loop (car rhs) (cdr res)))))))
                    (else (cons p1 acc))))))))))

(define (%c99-sc-parse-cmp sink src pos len env depth)
  (let ((lhs (%c99-sc-parse-add sink src pos len env (+ depth 1))))
    (if (c99-stage-err? lhs)
        lhs
        (let loop ((p (car lhs)) (acc (cdr lhs)))
          (let* ((p1 (%c99-sc-skip-ws src p len))
                 (m-eq (%c99-sc-match-str src p1 len "=="))
                 (m-ne (%c99-sc-match-str src p1 len "!="))
                 (m-le (%c99-sc-match-str src p1 len "<="))
                 (m-ge (%c99-sc-match-str src p1 len ">="))
                 (m-lt (if (and (not m-le) (< p1 len) (char=? (string-ref src p1) #\<)
                                (not (%c99-sc-match-str src p1 len "<<")))
                           (+ p1 1) #f))
                 (m-gt (if (and (not m-ge) (< p1 len) (char=? (string-ref src p1) #\>)
                                (not (%c99-sc-match-str src p1 len ">>")))
                           (+ p1 1) #f))
                 (spec (cond
                         (m-eq (cons '== m-eq))
                         (m-ne (cons '!= m-ne))
                         (m-le (cons '<= m-le))
                         (m-ge (cons '>= m-ge))
                         (m-lt (cons '< m-lt))
                         (m-gt (cons '> m-gt))
                         (else #f))))
            (if (not spec)
                (cons p1 acc)
                (let ((rhs (%c99-sc-parse-add sink src (cdr spec) len env (+ depth 1))))
                  (if (c99-stage-err? rhs)
                      rhs
                      (let ((res (%c99-sc-emit-binop! sink (car spec) acc (cdr rhs))))
                        (if (c99-stage-err? res) res (loop (car rhs) (cdr res))))))))))))

(define (%c99-sc-parse-ternary sink src pos len env depth)
  (let ((c (%c99-sc-parse-cmp sink src pos len env (+ depth 1))))
    (if (c99-stage-err? c)
        c
        (let ((p1 (%c99-sc-skip-ws src (car c) len)))
          (if (and (< p1 len) (char=? (string-ref src p1) #\?))
              (let* ((cv (cdr c))
                     (orig-tier (vector-ref sink 1))
                     (static-cond? (and (eq? orig-tier 'opt) (%c99-sc-const? cv)))
                     (mk (c99-mir-stream-mark sink))
                     ;; When condition is static in opt mode, temporarily disable constant folding
                     ;; during speculative syntax scan of the unused branch (avoids false DIV0).
                     (_t1 (if (and static-cond? (= (cdr cv) 0)) (vector-set! sink 1 'fast) #f))
                     (tr (%c99-sc-parse-ternary sink src (+ p1 1) len env (+ depth 1)))
                     (_t2 (vector-set! sink 1 orig-tier)))
                (if (c99-stage-err? tr)
                    tr
                    (let ((p2 (%c99-sc-skip-ws src (car tr) len)))
                      (if (not (and (< p2 len) (char=? (string-ref src p2) #\:)))
                          (begin
                            (c99-mir-stream-rewind! sink mk)
                            (make-c99-stage-err 'C99-STAGE-003 "Expected ':' in C99 ternary" p2))
                          (let* ((_t3 (if (and static-cond? (not (= (cdr cv) 0))) (vector-set! sink 1 'fast) #f))
                                 (er (%c99-sc-parse-ternary sink src (+ p2 1) len env (+ depth 1)))
                                 (_t4 (vector-set! sink 1 orig-tier)))
                            (if (c99-stage-err? er)
                                er
                                (if static-cond?
                                    (begin
                                      ;; Rewind speculative emissions and keep only the taken branch result
                                      (c99-mir-stream-rewind! sink mk)
                                      (let ((chosen-src (if (= (cdr cv) 0) (+ p2 1) (+ p1 1))))
                                        (let ((cr (%c99-sc-parse-ternary sink src chosen-src len env (+ depth 1))))
                                          (if (c99-stage-err? cr)
                                              cr
                                              (cons (car er) (cdr cr))))))
                                    (let ((cr (%c99-sc-materialize! sink cv))
                                          (treg (%c99-sc-materialize! sink (cdr tr)))
                                          (ereg (%c99-sc-materialize! sink (cdr er))))
                                      (cond
                                        ((c99-stage-err? cr) cr)
                                        ((c99-stage-err? treg) treg)
                                        ((c99-stage-err? ereg) ereg)
                                        (else
                                         (let* ((dst (c99-mir-stream-alloc-vreg! sink))
                                                (em (c99-mir-stream-emit! sink (list '%select dst cr treg ereg))))
                                           (if (c99-stage-err? em)
                                               em
                                               (cons (car er) (%c99-sc-val-reg dst))))))))))))))
              c)))))

(define (c99-subset-stream-compile-expr src-text . maybe-opts)
  (let* ((opts (if (pair? maybe-opts) (car maybe-opts) '()))
         (tier-hit (assq 'tier opts))
         (tier (if tier-hit (cdr tier-hit) 'opt))
         (env-hit (assq 'env opts))
         (env (if env-hit (cdr env-hit) '()))
         (sink (make-c99-mir-stream-sink tier)))
    (if (c99-stage-err? sink)
        sink
        (let* ((len (string-length src-text))
               (res (%c99-sc-parse-ternary sink src-text 0 len env 0)))
          (if (c99-stage-err? res)
              res
              (let ((rem (%c99-sc-skip-ws src-text (car res) len)))
                (if (< rem len)
                    (make-c99-stage-err 'C99-STAGE-003 "Trailing tokens in C99 stream expr" rem)
                    (let ((final-reg (%c99-sc-materialize! sink (cdr res))))
                      (if (c99-stage-err? final-reg)
                          final-reg
                          (begin
                            (c99-mir-stream-emit! sink (list '%return final-reg))
                            (list 'ok
                                  (list '%block '.L0 '() (c99-mir-stream-finalize sink))
                                  (c99-mir-stream-stats sink))))))))))))

;;; -----------------------------------------------------------------------
;;; 3. Tower-Collapse Verification (Zero Residual Type/Layout Dispatch)
;;; -----------------------------------------------------------------------

(define *c99-forbidden-residual-syms*
  '(c-struct-layout
    c-field-layout
    c-type-size
    c-type-size-in
    c-type-align
    c-sizeof-type
    c-sizeof-expr
    c-offsetof
    sema-lookup-ordinary
    c99-eval-const-int-expr
    c-stage-dict
    c-psds-val))

(define (c99-verify-no-residual-type-dispatch ir)
  (let walk ((node ir))
    (cond
      ((symbol? node)
       (if (memq node *c99-forbidden-residual-syms*)
           (list 'residual-type-dispatch node)
           #t))
      ((pair? node)
       (let ((r1 (walk (car node))))
         (if (eq? r1 #t)
             (walk (cdr node))
             r1)))
      ((vector? node)
       (let ((len (vector-length node)))
         (let vloop ((i 0))
           (if (>= i len)
               #t
               (let ((rv (walk (vector-ref node i))))
                 (if (eq? rv #t) (vloop (+ i 1)) rv))))))
      (else #t))))

;;; -----------------------------------------------------------------------
;;; 4. Second Futamura Projection: derive-c99-subset-compiler
;;;    Specializes the C99 stage-polymorphic pipeline for tier (fast|opt).
;;; -----------------------------------------------------------------------

(define (derive-c99-subset-compiler . maybe-tier)
  (let ((tier (if (pair? maybe-tier) (car maybe-tier) 'opt)))
    (if (not (c99-valid-opt-tier? tier))
        (make-c99-stage-err 'C99-STAGE-002
                            "Invalid C99 cogen tier (expected fast|opt, CWE-20)"
                            tier)
        (lambda (src-or-typed . maybe-opts)
          (let* ((opts (if (pair? maybe-opts) (car maybe-opts) '()))
                 (target-hit (assq 'target opts))
                 (target (if target-hit (cdr target-hit) 'mir-ssa))
                 (typed (if (string? src-or-typed)
                            (let ((ast (parse-c99-preprocessed-string src-or-typed "<c99-cogen>")))
                              (c99-analyze-program ast))
                            src-or-typed)))
            (if (not (and (pair? typed) (eq? (car typed) 'c-typed-unit)))
                (make-c99-stage-err 'C99-STAGE-003
                                    "Expected C99 source string or c-typed-unit (CWE-20)"
                                    src-or-typed)
                (if (eq? target 'lir)
                    (c99-lower-stage-specialized-to-lir typed tier opts)
                    (c99-lower-stage-specialized-to-mir-ssa typed tier opts))))))))
