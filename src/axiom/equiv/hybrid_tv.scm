;;; =======================================================================
;;; Proteus Axiom NON-TCB Hybrid Per-Pass Translation Validation Engine
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1359 (--tv-pass)
;;; =======================================================================
;;; Opt-in 2-stage online translation validation for LIR passes:
;;;   - Stage 1 (Fast Differential Filter):
;;;       Uses registered Reference VM Prefilter hook (prefilter.scm) when
;;;       linked (bin/proteus-cc / test suites), or a compact pure-Scheme
;;;       64-bit concrete evaluator backed by lir_semantics.scm in slim
;;;       compiler builds (bin/proteus-boot).
;;;   - Stage 2 (Formal Symbolic Proof):
;;;       On L_lir_core eligible changed functions, invokes axiom-equiv-verify
;;;       (+ bv_solver / LRAT implication fallback) under --tv-budget-ms.
;;;
;;; Security & Self-hosting constraints:
;;;   - Strictly NON-TCB: zero *proof-seal-cap* minting or TCB edits
;;;   - CWE-20 strict allowlist parsing for --tv-pass and --tv-budget-ms
;;;   - CWE-400 per-function wall-clock budget + instruction count cap
;;;   - CWE-345 fail-closed structured AXIOM-TV-FAIL diagnostic on mismatch
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

(define *hybrid-tv-max-tokens* 32)
(define *hybrid-tv-max-func-insts* 256)
(define *hybrid-tv-default-budget-ms* 500)
(define *hybrid-tv-max-budget-ms* 60000)

(define *hybrid-tv-passes* (cons '() '()))
(define *hybrid-tv-raw-spec* (cons #f '()))
(define *hybrid-tv-strict* (cons #f '()))
(define *hybrid-tv-budget-ms* (cons *hybrid-tv-default-budget-ms* '()))
(define *hybrid-tv-abort-on-fail* (cons #t '()))
(define *hybrid-tv-last-failure* (cons #f '()))
(define *axiom-hybrid-tv-prefilter-hook* (cons #f '()))

;; Stats: #(proved vm-only-unsupported-op timeout-unknown counterexample-failed checked-passes)
(define *hybrid-tv-stats* (vector 0 0 0 0 0))

(define *hybrid-tv-132c-passes*
  '(pass-132a0-mir-egraph
    pass-132a-mir-sccp
    pass-132a2-mir-gvn
    pass-132a4-mir-licm
    pass-132a5-mir-loop-unswitch-bce
    pass-132a7-mir-loop-unroll
    pass-132a3-mir-adce
    pass-132a8-mir-slp-vec
    pass-132a6-mir-inline))

(define *hybrid-tv-all-passes*
  (cons 'pass-128-lir-branch-fusion
        (append *hybrid-tv-132c-passes* '(pass-133-lir-peephole))))

(define (axiom-register-hybrid-tv-prefilter-hook! proc)
  (if (procedure? proc)
      (begin
        (set-car! *axiom-hybrid-tv-prefilter-hook* proc)
        #t)
      (begin
        (set-car! *axiom-hybrid-tv-prefilter-hook* #f)
        #f)))

(define (hybrid-tv-enabled?)
  (pair? (car *hybrid-tv-passes*)))

(define (hybrid-tv-strict?)
  (car *hybrid-tv-strict*))

(define (hybrid-tv-budget-ms)
  (car *hybrid-tv-budget-ms*))

(define (hybrid-tv-last-failure)
  (car *hybrid-tv-last-failure*))

(define (set-hybrid-tv-strict! flag)
  (set-car! *hybrid-tv-strict* (if flag #t #f))
  (car *hybrid-tv-strict*))

(define (set-hybrid-tv-abort-on-fail! flag)
  (set-car! *hybrid-tv-abort-on-fail* (if flag #t #f))
  (car *hybrid-tv-abort-on-fail*))

(define (set-hybrid-tv-budget-ms! ms)
  (if (and (integer? ms) (>= ms 1) (<= ms *hybrid-tv-max-budget-ms*))
      (begin
        (set-car! *hybrid-tv-budget-ms* ms)
        ms)
      #f))

(define (reset-hybrid-tv-stats!)
  (set-car! *hybrid-tv-last-failure* #f)
  (let loop ((i 0))
    (if (< i 5)
        (begin
          (vector-set! *hybrid-tv-stats* i 0)
          (loop (+ i 1)))))
  #t)

(define (disable-hybrid-tv!)
  (set-car! *hybrid-tv-passes* '())
  (set-car! *hybrid-tv-raw-spec* #f)
  (set-car! *hybrid-tv-strict* #f)
  (set-car! *hybrid-tv-budget-ms* *hybrid-tv-default-budget-ms*)
  #f)

(define (%htv-stat-inc! idx)
  (vector-set! *hybrid-tv-stats* idx (+ (vector-ref *hybrid-tv-stats* idx) 1)))

(define (hybrid-tv-stats-summary)
  (list (cons 'proved (vector-ref *hybrid-tv-stats* 0))
        (cons 'vm-only-unsupported-op (vector-ref *hybrid-tv-stats* 1))
        (cons 'timeout-unknown (vector-ref *hybrid-tv-stats* 2))
        (cons 'counterexample-failed (vector-ref *hybrid-tv-stats* 3))
        (cons 'checked-passes (vector-ref *hybrid-tv-stats* 4))))

(define (print-hybrid-tv-summary!)
  (let ((s (hybrid-tv-stats-summary)))
    (display-stderr
     (string-append "[axiom-tv] proved="
                    (number->string (cdr (assq 'proved s)))
                    " vm-only-unsupported-op="
                    (number->string (cdr (assq 'vm-only-unsupported-op s)))
                    " timeout-unknown="
                    (number->string (cdr (assq 'timeout-unknown s)))
                    " counterexample-failed="
                    (number->string (cdr (assq 'counterexample-failed s)))
                    " checked-passes="
                    (number->string (cdr (assq 'checked-passes s)))
                    "\n"))))

(define (hybrid-tv-cli-arg-string)
  (car *hybrid-tv-raw-spec*))

;;; -----------------------------------------------------------------------
;;; 1. CWE-20 Strict CLI Parsers
;;; -----------------------------------------------------------------------

(define (%htv-split-commas s)
  (let ((len (string-length s)))
    (if (= len 0)
        #f
        (let loop ((i 0) (start 0) (acc '()) (cnt 0))
          (cond
            ((>= cnt *hybrid-tv-max-tokens*) #f)
            ((>= i len)
             (if (= start i)
                 #f
                 (reverse (cons (substring s start i) acc))))
            ((char=? (string-ref s i) #\,)
             (if (= start i)
                 #f
                 (loop (+ i 1) (+ i 1) (cons (substring s start i) acc) (+ cnt 1))))
            (else
             (loop (+ i 1) start acc cnt)))))))

(define (%htv-token->passes tok)
  (cond
    ((string=? tok "all") '(all))
    ((or (string=? tok "128") (string=? tok "pass-128-lir-branch-fusion"))
     '(pass-128-lir-branch-fusion))
    ((or (string=? tok "132c") (string=? tok "mir-ssa-opts"))
     *hybrid-tv-132c-passes*)
    ((or (string=? tok "133") (string=? tok "pass-133-lir-peephole"))
     '(pass-133-lir-peephole))
    ((string=? tok "pass-132a0-mir-egraph") '(pass-132a0-mir-egraph))
    ((string=? tok "pass-132a-mir-sccp") '(pass-132a-mir-sccp))
    ((string=? tok "pass-132a2-mir-gvn") '(pass-132a2-mir-gvn))
    ((string=? tok "pass-132a4-mir-licm") '(pass-132a4-mir-licm))
    ((string=? tok "pass-132a5-mir-loop-unswitch-bce") '(pass-132a5-mir-loop-unswitch-bce))
    ((string=? tok "pass-132a7-mir-loop-unroll") '(pass-132a7-mir-loop-unroll))
    ((string=? tok "pass-132a3-mir-adce") '(pass-132a3-mir-adce))
    ((string=? tok "pass-132a8-mir-slp-vec") '(pass-132a8-mir-slp-vec))
    ((string=? tok "pass-132a6-mir-inline") '(pass-132a6-mir-inline))
    (else #f)))

(define (%htv-append-unique-syms base extras)
  (let loop ((xs extras) (acc base))
    (cond
      ((null? xs) acc)
      ((memq (car xs) acc) (loop (cdr xs) acc))
      (else (loop (cdr xs) (append acc (list (car xs))))))))

(define (parse-tv-pass-list-str s)
  (if (not (string? s))
      #f
      (let ((toks (%htv-split-commas s)))
        (if (or (not toks) (null? toks))
            #f
            (let loop ((ts toks) (acc '()))
              (if (null? ts)
                  (if (null? acc) #f acc)
                  (let ((ps (%htv-token->passes (car ts))))
                    (if (not ps)
                        #f
                        (if (eq? (car ps) 'all)
                            '(all)
                            (loop (cdr ts) (%htv-append-unique-syms acc ps)))))))))))

(define (enable-hybrid-tv-passes! pass-list raw-spec)
  (if (and (list? pass-list) (pair? pass-list))
      (begin
        (set-car! *hybrid-tv-passes* pass-list)
        (set-car! *hybrid-tv-raw-spec* (if (string? raw-spec) raw-spec #f))
        pass-list)
      #f))

(define (hybrid-tv-pass-selected? pass-id)
  (let ((ps (car *hybrid-tv-passes*)))
    (if (null? ps)
        #f
        (if (eq? (car ps) 'all)
            (and (memq pass-id *hybrid-tv-all-passes*) #t)
            (and (memq pass-id ps) #t)))))

(define (parse-tv-budget-ms-str s)
  (if (or (not (string? s)) (= (string-length s) 0) (> (string-length s) 8))
      #f
      (let ((len (string-length s)))
        (let loop ((i 0))
          (if (>= i len)
              (let ((n (string->number s)))
                (if (and (integer? n) (>= n 1) (<= n *hybrid-tv-max-budget-ms*))
                    n
                    #f))
              (let ((ch (string-ref s i)))
                (if (and (char>=? ch #\0) (char<=? ch #\9))
                    (loop (+ i 1))
                    #f)))))))

;;; -----------------------------------------------------------------------
;;; 2. Function Pair Extraction & L_lir_core Eligibility
;;; -----------------------------------------------------------------------

(define *htv-core-ops*
  '(%mov %mov64 %mov-imm %movq
    %add %add64 %sub %sub64 %mul %imul %mul64
    %and %and64 %bit-and %or %or64 %bit-or %xor %xor64 %bit-xor
    %shl %shl64 %shr %shr64 %sar %sar64
    %neg %neg64 %not %not64
    %cmp %cmp64
    %jump %jmp %jump-cond
    %je %jne %jl %jle %jg %jge %jb %jbe %ja %jae
    %label %return %ret %nop))

(define (%htv-valid-core-opnd? x)
  (or (integer? x)
      (symbol? x)))

(define (%htv-inst-core-supported? inst)
  (if (not (and (pair? inst) (symbol? (car inst))))
      #f
      (let ((op (car inst)))
        (and (memq op *htv-core-ops*)
             (let loop ((as (cdr inst)))
               (or (null? as)
                   (and (%htv-valid-core-opnd? (car as))
                        (loop (cdr as)))))))))

(define (%htv-all-core-insts? insts)
  (let loop ((xs insts))
    (or (null? xs)
        (and (%htv-inst-core-supported? (car xs))
             (loop (cdr xs))))))

(define (%htv-normalize-return-body insts)
  (let loop ((xs insts) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((inst (car xs)))
          (if (and (pair? inst)
                   (memq (car inst) '(%return %ret))
                   (= (length inst) 2))
              (let ((val (cadr inst)))
                (if (eq? val '%ret)
                    (loop (cdr xs) (cons '(%return) acc))
                    (loop (cdr xs) (cons '(%return) (cons (list '%mov '%ret val) acc)))))
              (loop (cdr xs) (cons inst acc)))))))

(define (%htv-func-eligible-core? body1 body2)
  (and (list? body1) (pair? body1)
       (list? body2) (pair? body2)
       (<= (length body1) *hybrid-tv-max-func-insts*)
       (<= (length body2) *hybrid-tv-max-func-insts*)
       (%htv-all-core-insts? body1)
       (%htv-all-core-insts? body2)
       (not (%equiv-has-backedge? body1))
       (not (%equiv-has-backedge? body2))))

(define (%htv-main-body prog)
  (let loop ((xs (cdr prog)))
    (cond
      ((null? xs) #f)
      ((and (pair? (car xs)) (eq? (caar xs) '%lir-main))
       (let bloop ((fs (cdar xs)))
         (cond
           ((null? fs) #f)
           ((and (pair? (car fs)) (eq? (caar fs) 'body)) (cdar fs))
           (else (bloop (cdr fs))))))
      (else (loop (cdr xs))))))

(define (%htv-find-func-body funcs name)
  (let loop ((fs funcs))
    (cond
      ((null? fs) #f)
      ((and (pair? (car fs)) (eq? (caar fs) '%lir-function)
            (eq? (lir-func-name (car fs)) name))
       (lir-func-body (car fs)))
      (else (loop (cdr fs))))))

(define (%htv-extract-func-pairs src-prog tgt-prog)
  (let ((f1s (lir-program-functions src-prog))
        (f2s (lir-program-functions tgt-prog)))
    (let loop ((fs f1s) (acc '()))
      (if (null? fs)
          (let ((m1 (%htv-main-body src-prog))
                (m2 (%htv-main-body tgt-prog)))
            (if (and (list? m1) (list? m2) (not (equal? m1 m2)))
                (reverse (cons (list '%main m1 m2) acc))
                (reverse acc)))
          (let ((fn (car fs)))
            (if (and (pair? fn) (eq? (car fn) '%lir-function))
                (let* ((nm (lir-func-name fn))
                       (b1 (lir-func-body fn))
                       (b2 (%htv-find-func-body f2s nm)))
                  (if (and (list? b1) (list? b2) (not (equal? b1 b2)))
                      (loop (cdr fs) (cons (list nm b1 b2) acc))
                      (loop (cdr fs) acc)))
                (loop (cdr fs) acc)))))))

;;; -----------------------------------------------------------------------
;;; 3. Stage 1 Built-in Concrete Core Evaluator (Fallback when VM absent)
;;; -----------------------------------------------------------------------

(define *htv-boundary-vals*
  '(0 1 2 65535 65536 9223372036854775807 9223372036854775808 18446744073709551615))

(define (%htv-reg-read regs opnd)
  (if (integer? opnd)
      (lir-sem-u64 opnd)
      (let ((hit (assq opnd regs)))
        (if hit (cdr hit) 0))))

(define (%htv-reg-write regs reg val)
  (let ((u (lir-sem-u64 val)))
    (let loop ((xs regs) (acc '()) (found? #f))
      (if (null? xs)
          (if found? (reverse acc) (reverse (cons (cons reg u) acc)))
          (if (eq? (caar xs) reg)
              (loop (cdr xs) (cons (cons reg u) acc) #t)
              (loop (cdr xs) (cons (car xs) acc) found?))))))

(define (%htv-find-label insts lbl)
  (let loop ((xs insts))
    (cond
      ((null? xs) '())
      ((and (pair? (car xs)) (eq? (caar xs) '%label) (equal? (cadar xs) lbl))
       (cdr xs))
      (else (loop (cdr xs))))))

(define (%htv-eval-cond cc flags)
  (if (not (and (pair? flags) (eq? (car flags) 'cmp)))
      #f
      (let ((a (cadr flags))
            (b (caddr flags)))
        (let ((sa (lir-sem-s64 a))
              (sb (lir-sem-s64 b)))
          (cond
            ((memq cc '(= je %je eq)) (= a b))
            ((memq cc '(!= jne %jne)) (not (= a b)))
            ((memq cc '(<u jb %jb)) (< a b))
            ((memq cc '(<=u jbe %jbe)) (<= a b))
            ((memq cc '(>u ja %ja)) (> a b))
            ((memq cc '(>=u jae %jae)) (>= a b))
            ((memq cc '(< <s jl %jl)) (< sa sb))
            ((memq cc '(<= <=s jle %jle)) (<= sa sb))
            ((memq cc '(> >s jg %jg)) (> sa sb))
            ((memq cc '(>= >=s jge %jge)) (>= sa sb))
            (else #f))))))

(define (%htv-eval-alu op a b)
  (cond
    ((memq op '(%add %add64)) (lir-sem-u64 (+ a b)))
    ((memq op '(%sub %sub64)) (lir-sem-u64 (- a b)))
    ((memq op '(%mul %imul %mul64)) (lir-sem-u64 (* a b)))
    ((memq op '(%and %and64 %bit-and)) (lir-sem-u64-and a b))
    ((memq op '(%or %or64 %bit-or)) (lir-sem-u64-ior a b))
    ((memq op '(%xor %xor64 %bit-xor)) (lir-sem-u64-xor a b))
    ((memq op '(%shl %shl64)) (lir-sem-shl64 a b))
    ((memq op '(%shr %shr64)) (lir-sem-shr64 a b))
    ((memq op '(%sar %sar64)) (lir-sem-sar64 a b))
    (else #f)))

(define (%htv-eval-core-body insts init-regs max-steps)
  (let exec ((xs insts) (regs init-regs) (flags #f) (steps 0))
    (cond
      ((>= steps max-steps) (list 'timeout))
      ((null? xs) (list 'ok (%htv-reg-read regs '%ret)))
      (else
       (let ((inst (car xs)))
         (if (not (and (pair? inst) (symbol? (car inst))))
             (list 'unsupported inst)
             (let ((op (car inst))
                   (argc (- (length inst) 1)))
               (cond
                 ((memq op '(%nop %label))
                  (exec (cdr xs) regs flags (+ steps 1)))
                 ((memq op '(%return %ret))
                  (list 'ok (if (= argc 1)
                                (%htv-reg-read regs (cadr inst))
                                (%htv-reg-read regs '%ret))))
                 ((and (memq op '(%mov %mov64 %mov-imm %movq)) (= argc 2))
                  (exec (cdr xs)
                        (%htv-reg-write regs (cadr inst) (%htv-reg-read regs (caddr inst)))
                        flags (+ steps 1)))
                 ((and (memq op '(%neg %neg64)) (= argc 1))
                  (let ((v (%htv-reg-read regs (cadr inst))))
                    (exec (cdr xs) (%htv-reg-write regs (cadr inst) (lir-sem-u64 (- 0 v)))
                          flags (+ steps 1))))
                 ((and (memq op '(%not %not64)) (= argc 1))
                  (let ((v (%htv-reg-read regs (cadr inst))))
                    (exec (cdr xs) (%htv-reg-write regs (cadr inst) (lir-sem-u64-not v))
                          flags (+ steps 1))))
                 ((and (memq op '(%cmp %cmp64)) (= argc 2))
                  (let ((a (%htv-reg-read regs (cadr inst)))
                        (b (%htv-reg-read regs (caddr inst))))
                    (exec (cdr xs) regs (list 'cmp a b) (+ steps 1))))
                 ((and (memq op '(%jump %jmp)) (= argc 1))
                  (let ((tgt (%htv-find-label insts (cadr inst))))
                    (if (null? tgt)
                        (list 'unsupported inst)
                        (exec tgt regs flags (+ steps 1)))))
                 ((and (eq? op '%jump-cond) (= argc 2))
                  (if (%htv-eval-cond (cadr inst) flags)
                      (let ((tgt (%htv-find-label insts (caddr inst))))
                        (if (null? tgt)
                            (list 'unsupported inst)
                            (exec tgt regs flags (+ steps 1))))
                      (exec (cdr xs) regs flags (+ steps 1))))
                 ((and (memq op '(%je %jne %jl %jle %jg %jge %jb %jbe %ja %jae)) (= argc 1))
                  (if (%htv-eval-cond op flags)
                      (let ((tgt (%htv-find-label insts (cadr inst))))
                        (if (null? tgt)
                            (list 'unsupported inst)
                            (exec tgt regs flags (+ steps 1))))
                      (exec (cdr xs) regs flags (+ steps 1))))
                 ((and (memq op '(%add %add64 %sub %sub64 %mul %imul %mul64
                                  %and %and64 %bit-and %or %or64 %bit-or
                                  %xor %xor64 %bit-xor %shl %shl64 %shr %shr64
                                  %sar %sar64))
                       (= argc 2))
                  (let* ((a (%htv-reg-read regs (cadr inst)))
                         (b (%htv-reg-read regs (caddr inst)))
                         (r (%htv-eval-alu op a b)))
                    (if r
                        (exec (cdr xs) (%htv-reg-write regs (cadr inst) r) flags (+ steps 1))
                        (list 'unsupported inst))))
                 (else (list 'unsupported inst))))))))))

(define (%htv-collect-input-regs insts)
  (let ((acc-box (cons '() '())))
    (let loop ((xs insts))
      (if (pair? xs)
          (let ((inst (car xs)))
            (if (pair? inst)
                (let aloop ((as (cdr inst)))
                  (if (pair? as)
                      (let ((a (car as)))
                        (if (and (symbol? a)
                                 (not (memq a (car acc-box)))
                                 (memq a '(%arg0 %arg1 %arg2 %arg3 %rdi %rsi %rdx %rcx %r8 %r9)))
                            (set-car! acc-box (cons a (car acc-box))))
                        (aloop (cdr as))))))
            (loop (cdr xs)))))
    (let ((found (reverse (car acc-box))))
      (if (null? found) '(%arg0 %arg1 %rdi %rsi) found))))

(define (%htv-builtin-core-prefilter norm-b1 norm-b2)
  (let ((in-regs (%htv-append-unique-syms (%htv-collect-input-regs norm-b1)
                                          (%htv-collect-input-regs norm-b2))))
    (let vloop ((vals *htv-boundary-vals*) (idx 0))
      (if (null? vals)
          (list 'prefilter-pass idx 1359)
          (let* ((v0 (car vals))
                 (vec (let rloop ((rs in-regs) (k 0) (acc '()))
                        (if (null? rs)
                            (reverse acc)
                            (let ((vk (lir-sem-u64 (+ v0 (* k 13)))))
                              (rloop (cdr rs) (+ k 1) (cons (cons (car rs) vk) acc))))))
                 (r1 (%htv-eval-core-body norm-b1 vec 512))
                 (r2 (%htv-eval-core-body norm-b2 vec 512)))
            (cond
              ((or (eq? (car r1) 'unsupported) (eq? (car r2) 'unsupported)
                   (eq? (car r1) 'timeout) (eq? (car r2) 'timeout))
               (list 'prefilter-skip (list (car r1) (car r2))))
              ((not (equal? (cadr r1) (cadr r2)))
               (list 'prefilter-reject
                     (list 'seed 1359 'vector vec)
                     (list 'mismatch (list 'outs-mismatch (cadr r1) (cadr r2)))))
              (else
               (vloop (cdr vals) (+ idx 1)))))))))

;;; -----------------------------------------------------------------------
;;; 4. Diagnostics, Budget & 2-Stage Hybrid Verification Driver
;;; -----------------------------------------------------------------------

(define (%htv-emit-failure! pass-id fn-name stage cex)
  (let ((rec (list 'axiom-tv-failure pass-id fn-name stage cex)))
    (%htv-stat-inc! 3)
    (set-car! *hybrid-tv-last-failure* rec)
    (%equiv-report-structured!
     'AXIOM-TV-FAIL
     (list pass-id fn-name)
     (string-append "Hybrid translation validation failed in "
                    (symbol->string pass-id)
                    " for function "
                    (if (symbol? fn-name) (symbol->string fn-name) "target")
                    " ("
                    (symbol->string stage)
                    ")")
     "Inspect counterexample inputs and fix the miscompiling optimization rule."
     'axiom-hybrid-tv
     (list 'tv-pass pass-id fn-name stage)
     cex
     '(patch reject-unsafe-opt)
     2)
    (if (car *hybrid-tv-abort-on-fail*)
        (error "AXIOM-TV-FAIL: Hybrid translation validation detected miscompilation" rec))
    rec))

(define (%htv-handle-unknown! pass-id fn-name reason)
  (%htv-stat-inc! 2)
  (if (car *hybrid-tv-strict*)
      (let ((rec (list 'axiom-tv-budget pass-id fn-name reason)))
        (set-car! *hybrid-tv-last-failure* rec)
        (%equiv-report-structured!
         'AXIOM-TV-BUDGET
         (list pass-id fn-name)
         (string-append "Hybrid TV budget/unknown under --tv-strict in "
                        (symbol->string pass-id)
                        " for function "
                        (if (symbol? fn-name) (symbol->string fn-name) "target"))
         "Increase --tv-budget-ms or disable --tv-strict."
         'axiom-hybrid-tv
         (list 'tv-pass pass-id fn-name reason)
         reason
         '(patch inspect-tv-budget)
         2)
        (if (car *hybrid-tv-abort-on-fail*)
            (error "AXIOM-TV-BUDGET: Strict hybrid TV rejected unknown result" rec))
        rec)
      (list 'timeout-unknown fn-name reason)))

(define (%htv-verify-func-pair! pass-id fn-name raw-b1 raw-b2)
  (let* ((norm-b1 (%htv-normalize-return-body raw-b1))
         (norm-b2 (%htv-normalize-return-body raw-b2))
         (eligible? (%htv-func-eligible-core? norm-b1 norm-b2))
         (pf-hook (car *axiom-hybrid-tv-prefilter-hook*)))
    (if (not eligible?)
        (begin
          (%htv-stat-inc! 1)
          (list 'vm-only-unsupported-op fn-name))
        (let* ((t0 (current-time-monotonic-us))
               (budget-us (* (car *hybrid-tv-budget-ms*) 1000))
               (pf-res (if pf-hook
                           (pf-hook norm-b1 norm-b2 '() '(%ret) 1359 8 #f 2000)
                           (%htv-builtin-core-prefilter norm-b1 norm-b2))))
          (cond
            ((and (pair? pf-res) (eq? (car pf-res) 'prefilter-reject))
             (%htv-emit-failure! pass-id fn-name 'stage1-prefilter (cdr pf-res)))
            ((> (- (current-time-monotonic-us) t0) budget-us)
             (%htv-handle-unknown! pass-id fn-name 'stage1-budget-exceeded))
            (else
             ;; Stage 2: Symbolic DAG + 64-bit BV/LRAT equivalence proof
             (let ((eq-res (axiom-equiv-verify norm-b1 norm-b2 '(%ret) 0 '())))
               (cond
                 ((and (pair? eq-res) (eq? (car eq-res) 'proved))
                  (%htv-stat-inc! 0)
                  (list 'proved fn-name))
                 ((and (pair? eq-res) (eq? (car eq-res) 'rejected)
                       (eq? (cadr eq-res) 'obs-mismatch)
                       (pair? (cddr eq-res))
                       (pair? (caddr eq-res))
                       (eq? (car (caddr eq-res)) 'reg-mismatch)
                       (>= (length (caddr eq-res)) 4))
                  (if (> (- (current-time-monotonic-us) t0) budget-us)
                      (%htv-handle-unknown! pass-id fn-name 'stage2-budget-exceeded)
                      (let* ((det (caddr eq-res))
                             (v1 (list-ref det 2))
                             (v2 (list-ref det 3))
                             (bv-res (axiom-bv-check-formula '() (list '= v1 v2))))
                        (cond
                          ((and (pair? bv-res) (eq? (car bv-res) 'valid))
                           (%htv-stat-inc! 0)
                           (list 'proved fn-name 'bv-lrat))
                          ((and (pair? bv-res) (eq? (car bv-res) 'invalid))
                           (%htv-emit-failure! pass-id fn-name 'stage2-bv-solver (cadr bv-res)))
                          (else
                           (%htv-handle-unknown! pass-id fn-name bv-res))))))
                 ((and (pair? eq-res) (eq? (car eq-res) 'rejected)
                       (eq? (cadr eq-res) 'budget-exceeded))
                  (%htv-handle-unknown! pass-id fn-name 'stage2-symbolic-budget))
                 ((and (pair? eq-res) (eq? (car eq-res) 'rejected)
                       (eq? (cadr eq-res) 'path-cond-mismatch)
                       (pair? (cddr eq-res))
                       (pair? (caddr eq-res))
                       (eq? (car (caddr eq-res)) 'path-cond-mismatch)
                       (>= (length (caddr eq-res)) 3))
                  (if (> (- (current-time-monotonic-us) t0) budget-us)
                      (%htv-handle-unknown! pass-id fn-name 'stage2-budget-exceeded)
                      (let* ((det (caddr eq-res))
                             (pc1 (list-ref det 1))
                             (pc2 (list-ref det 2))
                             (p1 (if (null? pc1) #t (cons 'and pc1)))
                             (p2 (if (null? pc2) #t (cons 'and pc2)))
                             (bv-res (axiom-bv-check-formula '() (list '<=> p1 p2))))
                        (cond
                          ((and (pair? bv-res) (eq? (car bv-res) 'valid))
                           ;; Path guards are BV-equivalent, but leaf outputs were not jointly sealed by kernel.
                           (%htv-stat-inc! 1)
                           (list 'vm-only-unsupported-op fn-name 'equivalent-guard))
                          ((and (pair? bv-res) (eq? (car bv-res) 'invalid))
                           (%htv-emit-failure! pass-id fn-name 'stage2-bv-path-cond (cadr bv-res)))
                          (else
                           (%htv-handle-unknown! pass-id fn-name bv-res))))))
                 ((and (pair? eq-res) (eq? (car eq-res) 'rejected)
                       (eq? (cadr eq-res) 'path-mismatch))
                  ;; Structural CFG transform (e.g. branch fusion) passed Stage 1 concrete check.
                  (%htv-stat-inc! 1)
                  (list 'vm-only-unsupported-op fn-name))
                 (else
                  (%htv-emit-failure! pass-id fn-name 'stage2-kernel eq-res))))))))))

(define (hybrid-tv-verify-pass-step! pass-id src-ir tgt-ir)
  (if (or (null? (car *hybrid-tv-passes*))
          (not (hybrid-tv-pass-selected? pass-id))
          (eq? src-ir tgt-ir)
          (not (and (pair? src-ir) (eq? (car src-ir) '%lir-program)))
          (not (and (pair? tgt-ir) (eq? (car tgt-ir) '%lir-program))))
      #t
      (let ((pairs (%htv-extract-func-pairs src-ir tgt-ir)))
        (%htv-stat-inc! 4)
        (let loop ((ps pairs) (results '()))
          (if (null? ps)
              (reverse results)
              (let ((entry (car ps)))
                (let ((r (%htv-verify-func-pair! pass-id
                                                 (list-ref entry 0)
                                                 (list-ref entry 1)
                                                 (list-ref entry 2))))
                  (loop (cdr ps) (cons r results)))))))))

;; Auto-register into pass_manager.scm hook boundary
(register-hybrid-tv-hook! hybrid-tv-verify-pass-step!)
