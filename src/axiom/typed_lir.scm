;;; =======================================================================
;;; Proteus Axiom Phase N1: Typed LIR Capability Contracts & Meets Verifier
;;; Conforms to DSN-33-46 §3.1, §3.6, §5.1 & Issue #1044
;;; =======================================================================
;;; Provides:
;;;   - define-lir-contract registry & schema validator (CWE-20)
;;;   - Typed register & borrow capability verification (ro/rw exclusivity,
;;;     bounds [0, len), immutable ro write rejection: AXIOM-MEETS-001)
;;;   - Loop decreases-k strict rank descent verification (AXIOM-MEETS-002)
;;;   - Forged :meets-verified / :bounds-checked defense (AXIOM-MEETS-003)
;;;   - Proven bounds-check elimination (axiom-eliminate-proven-bounds-checks)
;;;   - Kernel Phase N1/N2 hook (axiom-install-typed-lir-meets-hook!)
;;;
;;; Self-hosting constraints:
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

(define *axiom-lir-contracts* (cons '() '()))

(define *tl-valid-reg-types*
  *canonical-lir-machine-types*)

(define *tl-param-regs*
  '(%rdi %rsi %rdx %rcx %r8 %r9 %arg0 %arg1 %arg2 %arg3 %arg4 %arg5 x0 x1 x2 x3 x4 x5))

(define (axiom-reset-lir-contracts!)
  (set-car! *axiom-lir-contracts* '()))

(define (axiom-lookup-lir-contract fn-name)
  (if (symbol? fn-name)
      (let ((hit (assq fn-name (car *axiom-lir-contracts*))))
        (if hit (cdr hit) #f))
      #f))

(define (%tl-clause fields key)
  (let loop ((xs fields))
    (cond
      ((null? xs) #f)
      ((and (pair? (car xs)) (eq? (caar xs) key) (pair? (cdar xs)))
       (car xs))
      (else (loop (cdr xs))))))

(define (%tl-norm-borrow-entry b)
  (cond
    ((and (list? b) (= (length b) 3))
     b)
    ((and (list? b) (= (length b) 4) (eq? (car b) 'borrow))
     (cdr b))
    (else #f)))

(define (%tl-valid-reg-type-entry? e)
  (and (list? e)
       (= (length e) 2)
       (symbol? (car e))
       (memq (cadr e) *tl-valid-reg-types*)
       #t))

(define (%tl-valid-borrow-entry? b)
  (let ((nb (%tl-norm-borrow-entry b)))
    (and nb
         (symbol? (car nb))
         (or (and (integer? (cadr nb)) (> (cadr nb) 0))
             (symbol? (cadr nb)))
         (memq (caddr nb) '(ro rw atomic owned))
         #t)))

(define (%tl-valid-frame-region? r)
  (and (list? r)
       (= (length r) 3)
       (symbol? (car r))
       (integer? (cadr r))
       (>= (cadr r) 0)
       (integer? (caddr r))
       (> (caddr r) (cadr r))))

(define (%tl-valid-frame-clause? fc)
  (and (list? (cadr fc))
       (let loop ((xs (cadr fc)))
         (or (null? xs)
             (and (%tl-valid-frame-region? (car xs))
                  (loop (cdr xs)))))))

(define (axiom-valid-lir-contract? form)
  (if (not (and (list? form)
                (>= (length form) 3)
                (eq? (car form) 'define-lir-contract)
                (symbol? (cadr form))))
      #f
      (let* ((fields (cddr form))
             (rt-c (%tl-clause fields ':reg-types))
             (br-c (%tl-clause fields ':borrow))
             (mod-c (%tl-clause fields ':modifies))
             (pre-c (%tl-clause fields ':preserves))
             (dec-c (%tl-clause fields ':decreases)))
        (and (if rt-c
                 (and (list? (cadr rt-c))
                      (let loop ((xs (cadr rt-c)))
                        (or (null? xs)
                            (and (%tl-valid-reg-type-entry? (car xs))
                                 (loop (cdr xs))))))
                 #t)
             (if br-c
                 (and (list? (cadr br-c))
                      (let loop ((xs (cadr br-c)))
                        (or (null? xs)
                            (and (%tl-valid-borrow-entry? (car xs))
                                 (loop (cdr xs))))))
                 #t)
             (if mod-c (%tl-valid-frame-clause? mod-c) #t)
             (if pre-c (%tl-valid-frame-clause? pre-c) #t)
             (if dec-c
                 (or (symbol? (cadr dec-c)) (pair? (cadr dec-c)))
                 #t)))))

(define (lir-contract-fn c) (cadr c))

(define (lir-contract-reg-types c)
  (let ((hit (%tl-clause (cddr c) ':reg-types)))
    (if hit (cadr hit) '())))

(define (lir-contract-borrows c)
  (let ((hit (%tl-clause (cddr c) ':borrow)))
    (if hit
        (let loop ((xs (cadr hit)) (acc '()))
          (if (null? xs)
              (reverse acc)
              (loop (cdr xs) (cons (%tl-norm-borrow-entry (car xs)) acc))))
        '())))

(define (lir-contract-pre c)
  (let ((hit (%tl-clause (cddr c) ':pre)))
    (if hit (cadr hit) #t)))

(define (lir-contract-post c)
  (let ((hit (%tl-clause (cddr c) ':post)))
    (if hit (cadr hit) #t)))

(define (lir-contract-decreases c)
  (let ((hit (%tl-clause (cddr c) ':decreases)))
    (if hit (cadr hit) #f)))

(define (lir-contract-modifies c)
  (let ((hit (%tl-clause (cddr c) ':modifies)))
    (if hit (cadr hit) '())))

(define (lir-contract-preserves c)
  (let ((hit (%tl-clause (cddr c) ':preserves)))
    (if hit (cadr hit) '())))

(define (axiom-register-lir-contract! form)
  (if (not (axiom-valid-lir-contract? form))
      #f
      (let* ((fn (lir-contract-fn form))
             (filtered (let loop ((xs (car *axiom-lir-contracts*)) (acc '()))
                         (if (null? xs)
                             (reverse acc)
                             (if (eq? (caar xs) fn)
                                 (loop (cdr xs) acc)
                                 (loop (cdr xs) (cons (car xs) acc)))))))
        (set-car! *axiom-lir-contracts* (cons (cons fn form) filtered))
        form)))

;;; -----------------------------------------------------------------------
;;; 1. Borrow Exclusivity, Bounds & Immutability Verification (AXIOM-MEETS-001)
;;; -----------------------------------------------------------------------

(define (%tl-check-borrow-exclusivity borrows)
  (let loop ((xs borrows) (seen '()))
    (if (null? xs)
        (list #t 'ok)
        (let* ((b (car xs))
               (reg (car b))
               (mode (caddr b))
               (prev (assq reg seen)))
          (if (and prev (or (memq mode '(rw owned)) (memq (cdr prev) '(rw owned))))
              (list #f (list 'AXIOM-MEETS-001 'mutable-borrow-alias reg))
              (loop (cdr xs) (cons (cons reg mode) seen)))))))

(define (%tl-mty-bytes mty)
  (or (lir-mty-byte-size mty) 8))

(define (%tl-typed-reg? x)
  (and (list? x)
       (= (length x) 3)
       (eq? (car x) '%reg)
       (symbol? (cadr x))
       (symbol? (caddr x))))

(define (%tl-unwrap-reg x)
  (if (%tl-typed-reg? x) (caddr x) x))

(define (%tl-reg-mty x)
  (if (%tl-typed-reg? x) (cadr x) #f))

(define (%tl-flatten-mir-insts insts)
  (let ((flat-box (cons '() '()))
        (params-box (cons '() '())))
    (let walk ((xs insts))
      (if (pair? xs)
          (let ((inst (car xs)))
            (if (and (pair? inst)
                     (eq? (car inst) '%block)
                     (>= (length inst) 3)
                     (list? (caddr inst)))
                (begin
                  (set-car! flat-box (cons (list '%label (cadr inst)) (car flat-box)))
                  (let ploop ((ps (caddr inst)))
                    (if (pair? ps)
                        (begin
                          (if (%tl-typed-reg? (car ps))
                              (set-car! params-box (cons (car ps) (car params-box))))
                          (ploop (cdr ps)))))
                  (walk (cdddr inst)))
                (set-car! flat-box (cons inst (car flat-box))))
            (walk (cdr xs)))))
    (cons (reverse (car flat-box)) (reverse (car params-box)))))

(define (%tl-collect-typed-regs-in-node node acc-box err-box)
  (if (not (car err-box))
      (cond
        ((%tl-typed-reg? node)
         (let ((mty (cadr node))
               (sym (caddr node)))
           (if (not (lir-canonical-machine-type? mty))
               (set-car! err-box (list #f (list 'AXIOM-MEETS-005 'unknown-mir-reg-type sym mty)))
               (let ((prev (assq sym (car acc-box))))
                 (cond
                   ((not prev)
                    (set-car! acc-box (cons (list sym mty) (car acc-box))))
                   ((not (eq? (cadr prev) mty))
                    (set-car! err-box
                              (list #f (list 'AXIOM-MEETS-005 'inconsistent-mir-reg-type
                                             sym (cadr prev) mty)))))))))
        ((pair? node)
         (if (and (not (eq? (car node) 'quote))
                  (not (eq? (car node) '%proof-seal)))
             (begin
               (%tl-collect-typed-regs-in-node (car node) acc-box err-box)
               (%tl-collect-typed-regs-in-node (cdr node) acc-box err-box)))))))

(define (axiom-synthesize-reg-types-from-mir insts)
  (let* ((flat-pair (%tl-flatten-mir-insts insts))
         (flat-insts (car flat-pair))
         (block-params (cdr flat-pair))
         (acc-box (cons '() '()))
         (err-box (cons #f '())))
    (let ploop ((ps block-params))
      (if (and (pair? ps) (not (car err-box)))
          (begin
            (%tl-collect-typed-regs-in-node (car ps) acc-box err-box)
            (ploop (cdr ps)))))
    (let iloop ((xs flat-insts))
      (if (and (pair? xs) (not (car err-box)))
          (begin
            (if (pair? (car xs))
                (%tl-collect-typed-regs-in-node (cdar xs) acc-box err-box))
            (iloop (cdr xs)))))
    (if (car err-box)
        (car err-box)
        (list #t (reverse (car acc-box))))))

(define (%tl-replace-or-insert-reg-types contract merged-rt)
  (let* ((fn (lir-contract-fn contract))
         (fields (cddr contract))
         (updated
          (let loop ((fs fields) (acc '()) (found? #f))
            (if (null? fs)
                (if found?
                    (reverse acc)
                    (cons (list ':reg-types merged-rt) (reverse acc)))
                (if (and (pair? (car fs)) (eq? (caar fs) ':reg-types))
                    (loop (cdr fs) (cons (list ':reg-types merged-rt) acc) #t)
                    (loop (cdr fs) (cons (car fs) acc) found?))))))
    (cons 'define-lir-contract (cons fn updated))))

(define (axiom-merge-lir-contract-with-mir fn-name insts contract)
  (if (not (axiom-valid-lir-contract? contract))
      (list #f (list 'AXIOM-MEETS-001 'invalid-contract contract))
      (let ((synth (axiom-synthesize-reg-types-from-mir insts)))
        (if (not (car synth))
            synth
            (let* ((explicit-rt (lir-contract-reg-types contract))
                   (synth-rt (cadr synth)))
              (let chk ((es explicit-rt))
                (cond
                  ((null? es)
                   (let* ((extra
                           (let loop ((ss synth-rt) (acc '()))
                             (if (null? ss)
                                 (reverse acc)
                                 (if (assq (caar ss) explicit-rt)
                                     (loop (cdr ss) acc)
                                     (loop (cdr ss) (cons (car ss) acc))))))
                          (merged-rt (append explicit-rt extra)))
                     (list #t (%tl-replace-or-insert-reg-types contract merged-rt))))
                  (else
                   (let* ((e (car es))
                          (reg (car e))
                          (exp-mty (cadr e))
                          (shit (assq reg synth-rt)))
                     (if (and shit (not (eq? exp-mty (cadr shit))))
                         (list #f (list 'AXIOM-MEETS-005 'reg-type-contract-conflict
                                        reg exp-mty (cadr shit)))
                         (chk (cdr es))))))))))))

(define (axiom-synthesize-lir-contract fn-name insts extra-clauses)
  (let ((synth (axiom-synthesize-reg-types-from-mir insts)))
    (if (not (car synth))
        synth
        (let* ((has-rt? (and (%tl-clause extra-clauses ':reg-types) #t))
               (raw-contract
                (if has-rt?
                    (cons 'define-lir-contract (cons fn-name extra-clauses))
                    (cons 'define-lir-contract
                          (cons fn-name
                                (cons (list ':reg-types (cadr synth)) extra-clauses))))))
          (if (not (axiom-valid-lir-contract? raw-contract))
              (list #f (list 'AXIOM-MEETS-001 'invalid-contract raw-contract))
              (axiom-merge-lir-contract-with-mir fn-name insts raw-contract))))))

(define (%tl-inst-mem-access inst)
  (if (not (pair? inst))
      #f
      (let ((op (car inst))
            (len (length inst)))
        (cond
          ((and (eq? op '%load) (= len 4))
           (list 'load (%tl-unwrap-reg (caddr inst)) (%tl-unwrap-reg (cadddr inst)) 8))
          ((and (eq? op '%load) (= len 3) (pair? (caddr inst)) (eq? (car (caddr inst)) '%mem))
           (let ((m (caddr inst)))
             (list 'load (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 8)))
          ((and (eq? op '%load-byte-zx) (= len 4))
           (list 'load (%tl-unwrap-reg (caddr inst)) (%tl-unwrap-reg (cadddr inst)) 1))
          ((and (eq? op '%load-byte-zx) (= len 3) (pair? (caddr inst)) (eq? (car (caddr inst)) '%mem))
           (let ((m (caddr inst)))
             (list 'load (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 1)))
          ((and (eq? op '%load-typed) (>= len 5))
           (list 'load (%tl-unwrap-reg (cadddr inst))
                 (%tl-unwrap-reg (list-ref inst 4))
                 (%tl-mty-bytes (cadr inst))))
          ((and (eq? op '%store) (= len 4))
           (list 'store (%tl-unwrap-reg (cadr inst)) (%tl-unwrap-reg (caddr inst)) 8))
          ((and (eq? op '%store) (= len 3) (pair? (cadr inst)) (eq? (car (cadr inst)) '%mem))
           (let ((m (cadr inst)))
             (list 'store (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 8)))
          ((and (eq? op '%store-byte) (= len 4))
           (list 'store (%tl-unwrap-reg (cadr inst)) (%tl-unwrap-reg (caddr inst)) 1))
          ((and (eq? op '%store-byte) (= len 3) (pair? (cadr inst)) (eq? (car (cadr inst)) '%mem))
           (let ((m (cadr inst)))
             (list 'store (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 1)))
          ((and (eq? op '%store-typed) (>= len 5))
           (list 'store (%tl-unwrap-reg (caddr inst))
                 (%tl-unwrap-reg (cadddr inst))
                 (%tl-mty-bytes (cadr inst))))
          ((and (memq op '(%mov %mov64 %movq)) (= len 3) (pair? (cadr inst)) (eq? (car (cadr inst)) '%mem))
           (let ((m (cadr inst)))
             (list 'store (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 8)))
          ((and (memq op '(%mov %mov64 %movq)) (= len 3) (pair? (caddr inst)) (eq? (car (caddr inst)) '%mem))
           (let ((m (caddr inst)))
             (list 'load (%tl-unwrap-reg (cadr m))
                   (if (pair? (cddr m)) (%tl-unwrap-reg (caddr m)) 0) 8)))
          (else #f)))))

(define (%tl-stack-reg? sym)
  (memq sym '(%rsp sp %sp %stack)))

(define (%tl-normalize-pre-hyps pre)
  (cond
    ((or (not pre) (null? pre)) '())
    ((and (pair? pre) (symbol? (car pre))) (list pre))
    ((list? pre) pre)
    (else '())))

(define (%tl-check-mem-accesses insts borrows pre)
  (let ((pre-hyps (%tl-normalize-pre-hyps pre)))
    (let loop ((xs insts))
      (if (null? xs)
          (list #t 'ok)
          (let* ((inst (car xs))
                 (acc (%tl-inst-mem-access inst)))
            (if (not acc)
                (loop (cdr xs))
                (let* ((kind (list-ref acc 0))
                       (base (list-ref acc 1))
                       (off (list-ref acc 2))
                       (width (list-ref acc 3)))
                  (if (%tl-stack-reg? base)
                      (loop (cdr xs))
                      (let ((bhit (assq base borrows)))
                        (cond
                          ((not bhit)
                           (if (and (pair? borrows) (memq base *tl-param-regs*))
                               (list #f (list 'AXIOM-MEETS-001 'unborrowed-mem-access inst))
                               (loop (cdr xs))))
                          ((eq? (caddr bhit) 'atomic)
                           ;; Deferred to %tl-check-concurrent-meets for AXIOM-MEETS-004
                           (loop (cdr xs)))
                          ((and (eq? kind 'store) (eq? (caddr bhit) 'ro))
                           (list #f (list 'AXIOM-MEETS-001 'write-to-ro-borrow inst)))
                          ((integer? (cadr bhit))
                           (if (not (and (integer? off)
                                         (>= off 0)
                                         (<= (+ off width) (cadr bhit))))
                               (list #f (list 'AXIOM-MEETS-001 'borrow-oob-access inst))
                               (loop (cdr xs))))
                          ((symbol? (cadr bhit))
                           (let* ((blen (cadr bhit))
                                  (hyps (cons (list '>= blen 0) pre-hyps)))
                             (if (and (or (integer? off) (symbol? off))
                                      (eq? (proof-dl-entails?
                                             hyps
                                             (list 'and
                                                   (list '>= off 0)
                                                   (list '<= (list '+ off width) blen)))
                                           #t))
                                 (loop (cdr xs))
                                 (list #f (list 'AXIOM-MEETS-001 'dynamic-borrow-oob-access inst)))))
                          (else
                           (list #f (list 'AXIOM-MEETS-001 'borrow-oob-access inst)))))))))))))

(define *tl-valid-atomic-orders*
  '(relaxed acquire release acq-rel seq-cst
    memory-order-relaxed memory-order-acquire memory-order-release
    memory-order-acq-rel memory-order-seq-cst))

(define (%tl-inst-last xs)
  (if (or (null? xs) (null? (cdr xs)))
      (if (null? xs) #f (car xs))
      (%tl-inst-last (cdr xs))))

(define (%tl-check-concurrent-meets insts borrows)
  (let loop ((xs insts) (moved '()))
    (if (null? xs)
        (list #t 'ok)
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) moved)
              (let ((op (car inst))
                    (len (length inst)))
                (cond
                  ((memq op '(%c-atomic-load %c-atomic-store %c-atomic-cmpxchg %c-atomic-fetch-op))
                   (let* ((order (%tl-inst-last inst))
                          (base (cond
                                  ((and (eq? op '%c-atomic-store) (>= len 3)) (%tl-unwrap-reg (cadr inst)))
                                  ((>= len 4) (%tl-unwrap-reg (caddr inst)))
                                  (else #f))))
                     (cond
                       ((not (memq order *tl-valid-atomic-orders*))
                        (list #f (list 'AXIOM-MEETS-004 'invalid-atomic-memory-order inst)))
                       ((and base (memq base moved))
                        (list #f (list 'AXIOM-MEETS-004 'use-after-send inst)))
                       (else (loop (cdr xs) moved)))))
                  ((and (eq? op '%channel-send) (>= len 3))
                   (let* ((payload (%tl-unwrap-reg (caddr inst)))
                          (bhit (if (symbol? payload) (assq payload borrows) #f)))
                     (if (and bhit (eq? (caddr bhit) 'owned))
                         (if (memq payload moved)
                             (list #f (list 'AXIOM-MEETS-004 'use-after-send inst))
                             (loop (cdr xs) (cons payload moved)))
                         (loop (cdr xs) moved))))
                  (else
                   (let ((acc (%tl-inst-mem-access inst)))
                     (if (not acc)
                         (loop (cdr xs) moved)
                         (let* ((base (list-ref acc 1))
                                (bhit (assq base borrows)))
                           (cond
                             ((memq base moved)
                              (list #f (list 'AXIOM-MEETS-004 'use-after-send inst)))
                             ((and bhit (eq? (caddr bhit) 'atomic))
                              (list #f (list 'AXIOM-MEETS-004 'non-atomic-access-to-atomic-borrow inst)))
                             (else (loop (cdr xs) moved))))))))))))))

;;; -----------------------------------------------------------------------
;;; 2. Loop Decreases-k Termination Rank Verifier (AXIOM-MEETS-002)
;;; -----------------------------------------------------------------------

(define (%tl-find-backedge-span insts)
  (let loop ((xs insts) (seen '()))
    (if (null? xs)
        #f
        (let ((inst (car xs)))
          (cond
            ((not (pair? inst)) (loop (cdr xs) seen))
            ((eq? (car inst) '%label)
             (loop (cdr xs) (cons (cons (cadr inst) xs) seen)))
            ((memq (lir-sem-op-sym-kind (car inst)) '(jump branch))
             (let* ((tgt (if (eq? (car inst) '%jump-cond) (caddr inst) (cadr inst)))
                    (hit (assoc tgt seen)))
               (if hit
                   (let take ((ys (cdr hit)) (acc '()))
                     (if (or (null? ys) (eq? ys xs))
                         (reverse (cons inst acc))
                         (take (cdr ys) (cons (car ys) acc))))
                   (loop (cdr xs) seen))))
            (else (loop (cdr xs) seen)))))))

(define (%tl-rank-delta-in-span span rank-reg)
  (let loop ((xs span) (delta 0) (has-guard? #f))
    (if (null? xs)
        (cons has-guard? delta)
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) delta has-guard?)
              (let ((op (car inst))
                    (len (length inst)))
                (cond
                  ((and (eq? op '%cmp) (= len 3) (eq? (%tl-unwrap-reg (cadr inst)) rank-reg)
                        (integer? (caddr inst)) (<= (caddr inst) 0))
                   (loop (cdr xs) delta #t))
                  ((and (eq? op '%cmp) (= len 3) (eq? (%tl-unwrap-reg (cadr inst)) rank-reg)
                        (integer? (caddr inst)))
                   (loop (cdr xs) delta #t))
                  ((and (memq op '(%sub %sub64 %raw-sub)) (= len 3)
                        (eq? (%tl-unwrap-reg (cadr inst)) rank-reg))
                   (if (and (integer? (caddr inst)) (> (caddr inst) 0))
                       (loop (cdr xs) (- delta (caddr inst)) has-guard?)
                       (cons #f 'unknown)))
                  ((and (memq op '(%sub %sub64 %raw-sub)) (= len 4)
                        (eq? (%tl-unwrap-reg (cadr inst)) rank-reg)
                        (eq? (%tl-unwrap-reg (caddr inst)) rank-reg))
                   (if (and (integer? (cadddr inst)) (> (cadddr inst) 0))
                       (loop (cdr xs) (- delta (cadddr inst)) has-guard?)
                       (cons #f 'unknown)))
                  ((and (eq? op '%dec) (= len 2) (eq? (%tl-unwrap-reg (cadr inst)) rank-reg))
                   (loop (cdr xs) (- delta 1) has-guard?))
                  ((and (memq op '(%add %add64 %raw-add)) (= len 3)
                        (eq? (%tl-unwrap-reg (cadr inst)) rank-reg))
                   (if (integer? (caddr inst))
                       (loop (cdr xs) (+ delta (caddr inst)) has-guard?)
                       (cons #f 'unknown)))
                  ((and (memq op '(%add %add64 %raw-add)) (= len 4)
                        (eq? (%tl-unwrap-reg (cadr inst)) rank-reg)
                        (eq? (%tl-unwrap-reg (caddr inst)) rank-reg))
                   (if (integer? (cadddr inst))
                       (loop (cdr xs) (+ delta (cadddr inst)) has-guard?)
                       (cons #f 'unknown)))
                  ((and (eq? op '%inc) (= len 2) (eq? (%tl-unwrap-reg (cadr inst)) rank-reg))
                   (loop (cdr xs) (+ delta 1) has-guard?))
                  ((and (memq op '(%mov %xor %and %or %imul %load)) (>= len 2)
                        (eq? (%tl-unwrap-reg (cadr inst)) rank-reg))
                   (cons #f 'unknown))
                  ((and (eq? op '%load-typed) (>= len 3)
                        (eq? (%tl-unwrap-reg (caddr inst)) rank-reg))
                   (cons #f 'unknown))
                  (else (loop (cdr xs) delta has-guard?)))))))))

(define (%tl-check-decreases insts rank-expr)
  (let ((has-loop? (%equiv-has-backedge? insts)))
    (cond
      ((and has-loop? (not rank-expr))
       (list #f (list 'AXIOM-MEETS-002 'missing-decreases-rank insts)))
      ((not has-loop?)
       (list #t 'ok))
      ((not (symbol? rank-expr))
       (list #f (list 'AXIOM-MEETS-002 'invalid-decreases-expr rank-expr)))
      (else
       (let ((span (%tl-find-backedge-span insts)))
         (if (not span)
             (list #t 'ok)
             (let* ((res (%tl-rank-delta-in-span span rank-expr))
                    (guard? (car res))
                    (delta (cdr res)))
               (if (and guard? (integer? delta) (< delta 0))
                   (list #t 'ok)
                   (list #f (list 'AXIOM-MEETS-002 'non-decreasing-rank rank-expr))))))))))

;;; -----------------------------------------------------------------------
;;; 3. Forged Meets Attribute Check (AXIOM-MEETS-003), Top-Level Gate & BCE
;;; -----------------------------------------------------------------------

(define (%tl-contains-meets-forged-sym? node)
  (cond
    ((not (pair? node))
     (and (symbol? node) (eq? node ':meets-verified)))
    ((eq? (car node) 'quote) #f)
    (else
     (or (%tl-contains-meets-forged-sym? (car node))
         (%tl-contains-meets-forged-sym? (cdr node))))))

(define (%tl-regions-overlap? r1 r2)
  (and (eq? (car r1) (car r2))
       (< (cadr r1) (caddr r2))
       (> (caddr r1) (cadr r2))))

(define (%tl-check-frame-disjointness modifies preserves)
  (let loop-m ((ms modifies))
    (if (null? ms)
        (list #t 'ok)
        (let ((mr (car ms)))
          (let loop-p ((ps preserves))
            (if (null? ps)
                (loop-m (cdr ms))
                (if (%tl-regions-overlap? mr (car ps))
                    (list #f (list 'AXIOM-FRAME-001 'overlapping-modifies-preserves mr (car ps)))
                    (loop-p (cdr ps)))))))))

(define (%tl-check-frame-writes insts modifies preserves has-mod-decl?)
  (if (and (not has-mod-decl?) (null? preserves))
      (list #t 'ok)
      (let loop ((xs insts))
        (if (null? xs)
            (list #t 'ok)
            (let* ((inst (car xs))
                   (acc (%tl-inst-mem-access inst)))
              (if (or (not acc) (not (eq? (car acc) 'store)))
                  (loop (cdr xs))
                  (let ((base (list-ref acc 1))
                        (off  (list-ref acc 2))
                        (w    (list-ref acc 3)))
                    (if (%tl-stack-reg? base)
                        (loop (cdr xs))
                        (if (not (integer? off))
                            (list #f (list 'AXIOM-FRAME-002 'non-constant-frame-write inst))
                            (let* ((hi (+ off w))
                                   (hits-pres?
                                    (let pchk ((ps preserves))
                                      (and (pair? ps)
                                           (or (and (eq? (caar ps) base)
                                                    (< off (caddr (car ps)))
                                                    (> hi (cadr (car ps))))
                                               (pchk (cdr ps)))))))
                              (cond
                                (hits-pres?
                                 (list #f (list 'AXIOM-FRAME-002 'write-to-preserved-region inst)))
                                (has-mod-decl?
                                 (let ((in-mod?
                                        (let mchk ((ms modifies))
                                          (and (pair? ms)
                                               (or (and (eq? (caar ms) base)
                                                        (>= off (cadr (car ms)))
                                                        (<= hi (caddr (car ms))))
                                                   (mchk (cdr ms)))))))
                                   (if in-mod?
                                       (loop (cdr xs))
                                       (list #f (list 'AXIOM-FRAME-002 'undeclared-frame-write inst)))))
                                (else
                                 (let ((in-pres-base?
                                        (let bchk ((ps preserves))
                                          (and (pair? ps)
                                               (or (eq? (caar ps) base)
                                                   (bchk (cdr ps)))))))
                                   (if in-pres-base?
                                       (loop (cdr xs))
                                       (list #f (list 'AXIOM-FRAME-002 'undeclared-frame-write inst))))))))))))))))

(define (axiom-check-lir-meets fn-name insts contract unary-facts)
  (cond
    ((or (axiom-forged-ast? insts) (%tl-contains-meets-forged-sym? insts))
     (list #f (list 'AXIOM-MEETS-003 'forged-seal fn-name)))
    ((not (axiom-valid-lir-contract? contract))
     (list #f (list 'AXIOM-MEETS-001 'invalid-contract contract)))
    (else
     (let ((merge-res (axiom-merge-lir-contract-with-mir fn-name insts contract)))
       (if (not (car merge-res))
           merge-res
           (let* ((eff-contract (cadr merge-res))
                  (flat-insts (car (%tl-flatten-mir-insts insts)))
                  (borrows (lir-contract-borrows eff-contract))
                  (modifies (lir-contract-modifies eff-contract))
                  (preserves (lir-contract-preserves eff-contract))
                  (has-mod-decl? (and (%tl-clause (cddr eff-contract) ':modifies) #t))
                  (ex-chk (%tl-check-borrow-exclusivity borrows)))
             (if (not (car ex-chk))
                 ex-chk
                 (let ((fdis-chk (%tl-check-frame-disjointness modifies preserves)))
                   (if (not (car fdis-chk))
                       fdis-chk
                       (let ((mem-chk (%tl-check-mem-accesses flat-insts borrows (lir-contract-pre eff-contract))))
                         (if (not (car mem-chk))
                             mem-chk
                             (let ((conc-chk (%tl-check-concurrent-meets flat-insts borrows)))
                               (if (not (car conc-chk))
                                   conc-chk
                                   (let ((fw-chk (%tl-check-frame-writes flat-insts modifies preserves has-mod-decl?)))
                                     (if (not (car fw-chk))
                                         fw-chk
                                         (let ((dec-chk (%tl-check-decreases flat-insts (lir-contract-decreases eff-contract))))
                                           (if (not (car dec-chk))
                                               dec-chk
                                               (list #t (list 'meets-ok
                                                              fn-name
                                                              (axiom-equiv-seal! *proof-seal-cap*
                                                                                 '(:meets-verified)
                                                                                 insts))))))))))))))))))))

(define (%tl-safe-bounds-check-removable? inst borrows)
  (if (not (and (pair? inst)
                (memq (car inst) '(%bounds-check %check-bounds))
                (>= (length inst) 4)))
      #f
      (let* ((base (%tl-unwrap-reg (cadr inst)))
             (off (%tl-unwrap-reg (caddr inst)))
             (bound-limit (cadddr inst))
             (bhit (assq base borrows)))
        (and bhit
             (integer? off)
             (>= off 0)
             (<= (+ off 8) (cadr bhit))
             (if (integer? bound-limit)
                 (<= bound-limit (cadr bhit))
                 #t)))))

(define (axiom-eliminate-proven-bounds-checks insts contract)
  (let* ((fn-name (if (axiom-valid-lir-contract? contract) (lir-contract-fn contract) 'anon))
         (mres (axiom-check-lir-meets fn-name insts contract '())))
    (if (not (car mres))
        (list 'rejected (cadr mres) insts)
        (let ((borrows (lir-contract-borrows contract)))
          (let loop ((xs insts) (acc '()) (removed 0))
            (if (null? xs)
                (let ((new-insts (reverse acc)))
                  (list 'eliminated
                        new-insts
                        removed
                        (axiom-equiv-seal! *proof-seal-cap*
                                           '(:meets-verified :bounds-checked)
                                           new-insts)))
                (if (%tl-safe-bounds-check-removable? (car xs) borrows)
                    (loop (cdr xs) acc (+ removed 1))
                    (loop (cdr xs) (cons (car xs) acc) removed))))))))

(define (axiom-install-typed-lir-meets-hook!)
  (axiom-meets-hook-register!
   'typed-lir-meets
   (lambda (fn-name orig-insts opt-insts unary-facts)
     (let ((c (axiom-lookup-lir-contract fn-name)))
       (if (not c)
           #t
           (let ((res (axiom-check-lir-meets fn-name opt-insts c unary-facts)))
             (if (car res)
                 #t
                 (cadr res))))))))

;;; -----------------------------------------------------------------------
;;; 4. Capability-to-Unary-Facts Derivation (Phase N2 / Issue #1045)
;;; -----------------------------------------------------------------------

(define (axiom-contract->unary-facts contract)
  (if (not (axiom-valid-lir-contract? contract))
      '()
      (let* ((borrows (lir-contract-borrows contract))
             (modifies (lir-contract-modifies contract))
             (preserves (lir-contract-preserves contract))
             (ex-chk (%tl-check-borrow-exclusivity borrows))
             (fdis-chk (%tl-check-frame-disjointness modifies preserves)))
        (if (or (not (car ex-chk)) (not (car fdis-chk)))
            '()
            (let* ((borrow-facts
                    (let outer ((xs borrows) (acc '()))
                      (if (null? xs)
                          (reverse acc)
                          (let* ((b1 (car xs))
                                 (r1 (car b1))
                                 (l1 (cadr b1))
                                 (m1 (caddr b1))
                                 (acc2 (let inner ((ys (cdr xs)) (cur acc))
                                         (if (null? ys)
                                             cur
                                             (let* ((b2 (car ys))
                                                    (r2 (car b2))
                                                    (l2 (cadr b2))
                                                    (m2 (caddr b2)))
                                               (if (and (not (eq? r1 r2))
                                                        (or (memq m1 '(rw owned)) (memq m2 '(rw owned))))
                                                   (inner (cdr ys)
                                                          (cons (list 'disjoint-range r1 0 l1 r2 0 l2)
                                                                (cons (list 'disjoint-base r1 r2) cur)))
                                                   (inner (cdr ys) cur)))))))
                            (outer (cdr xs) acc2)))))
                   (pres-facts
                    (let ploop ((ps preserves) (acc '()))
                      (if (null? ps)
                          (reverse acc)
                          (let ((pr (car ps)))
                            (ploop (cdr ps)
                                   (cons (list 'frame-preserved (car pr) (cadr pr) (caddr pr)) acc))))))
                   (frame-disjoint-facts
                    (let mloop ((ms modifies) (acc '()))
                      (if (null? ms)
                          (reverse acc)
                          (let ((mr (car ms)))
                            (let ploop2 ((ps preserves) (cur acc))
                              (if (null? ps)
                                  (mloop (cdr ms) cur)
                                  (let ((pr (car ps)))
                                    (ploop2 (cdr ps)
                                            (cons (list 'disjoint-range
                                                        (car mr) (cadr mr) (caddr mr)
                                                        (car pr) (cadr pr) (caddr pr))
                                                  cur)))))))))
                   (type-facts
                    (let tloop ((rs (lir-contract-reg-types contract)) (acc '()))
                      (if (null? rs)
                          (reverse acc)
                          (let* ((entry (car rs))
                                 (reg (car entry))
                                 (mty (cadr entry))
                                 (acc1 (cons (list 'reg-type reg mty) acc))
                                 (acc2 (if (and (lir-mty-gpr? mty)
                                                (not (memq mty '(ptr raw-bits scheme-val))))
                                           (cons (list 'bv-width reg
                                                       (lir-mty-bit-width mty)
                                                       (lir-mty-signed? mty))
                                                 acc1)
                                           acc1)))
                            (tloop (cdr rs) acc2))))))
              (append borrow-facts
                      (append pres-facts
                              (append frame-disjoint-facts type-facts))))))))
