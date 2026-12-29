;;; =======================================================================
;;; Test Suite: Optimization Phase O3 (Issue #1299)
;;;   Group 1: Static Uniqueness Analysis (120c) & Fail-Closed Hazards
;;;   Group 2: GC-Compatible FBIP Drop-Reuse (122)
;;;   Group 3: Lexical Region Closure Inference & %region-scope Insertion
;;;   Group 4: Managed Dialect Lowering (131) & <lir-vm> Epoch Guard
;;;   Group 5: Axiom AXIOM-MEETS-001 Contracts & Pass Manager DAG Wiring
;;; =======================================================================

(test-begin "Optimization Phase O3: Uniqueness, FBIP Drop-Reuse & Region Rewind (#1299)")

;;; -----------------------------------------------------------------------
;;; Group 1: Static Uniqueness Analysis (120c_uniqueness_region.scm)
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Static Uniqueness Analysis (120c) ---\n")

(reset-uniqueness-region-stats!)

;; 1.1 Local unique immutable pair
(let* ((e '(let ((p (cons 10 20)))
             (let ((a (car p))
                   (b (cdr p)))
               (+ a b))))
       (res (analyze-uniqueness-expr e)))
  (assert-true "1.1a fresh unique let pair detected"
               (and (memq 'p (cdr (assq 'unique-let-vars res))) #t))
  (assert-false "1.1b no hazard on pure unique let pair"
                (cdr (assq 'hazard? res))))

;; 1.2 %cont-fun loop-owned unique pair parameter
(reset-uniqueness-region-stats!)
(let* ((e '(%cont-fun loop (i p)
              (if (= i 100)
                  (+ (car p) (cdr p))
                  (let ((x (car p))
                        (y (cdr p))
                        (ni (+ i 1))
                        (nx (+ x 1))
                        (ny (+ y 2))
                        (np (cons nx ny)))
                    (%cont-call loop ni np)))
              (let ((init (cons 0 1)))
                (%cont-call loop 0 init))))
       (res (analyze-uniqueness-expr e))
       (ups (cdr (assq 'unique-cont-params res))))
  (assert-true "1.2 %cont-fun loop param p proven unique"
               (and (assq 'loop ups)
                    (equal? (cdr (assq 'loop ups)) '((1 p))))))

;; 1.3 Fail-Closed: aliased pair rejected
(reset-uniqueness-region-stats!)
(let* ((e '(let ((p (cons 1 2)))
             (let ((q p))
               (+ (car p) (cdr q)))))
       (res (analyze-uniqueness-expr e)))
  (assert-false "1.3 aliased pair p rejected (Fail-Closed)"
                (memq 'p (cdr (assq 'unique-let-vars res)))))

;; 1.4 Fail-Closed: set-car! / set-cdr! mutation hazard rejected
(reset-uniqueness-region-stats!)
(let* ((e '(let ((p (cons 1 2)))
             (begin
               (set-car! p 99)
               (car p))))
       (res (analyze-uniqueness-expr e)))
  (assert-true "1.4a set-car! marks scope hazard" (cdr (assq 'hazard? res)))
  (assert-equal "1.4b no unique vars under mutation hazard"
                '() (cdr (assq 'unique-let-vars res))))

;; 1.5 Fail-Closed: closure capture rejected
(reset-uniqueness-region-stats!)
(let* ((e '(let ((p (cons 1 2)))
             (%make-closure fn_cap p)))
       (res (analyze-uniqueness-expr e)))
  (assert-false "1.5 closure-captured pair p rejected"
                (memq 'p (cdr (assq 'unique-let-vars res)))))

;; 1.6 Fail-Closed: call/cc, dynamic-wind, raise, %with-handler hazards
(for-each
 (lambda (hz)
   (reset-uniqueness-region-stats!)
   (let ((res (analyze-uniqueness-expr hz)))
     (assert-true "1.6 control hazard sets hazard?=#t" (cdr (assq 'hazard? res)))
     (assert-equal "1.6b control hazard yields empty unique vars"
                   '() (cdr (assq 'unique-let-vars res)))))
 '((let ((p (cons 1 2))) (call/cc (lambda (k) (k (car p)))))
   (let ((p (cons 1 2))) (dynamic-wind (lambda () 0) (lambda () (car p)) (lambda () 0)))
   (let ((p (cons 1 2))) (if (= (car p) 0) (raise 'err) (cdr p)))
   (let ((p (cons 1 2))) (%with-handler h (lambda () (car p))))))

;; 1.7 CWE-400 fuel cutoff budget enforcement
(let ((orig-fuel (uniqueness-max-fuel)))
  (dynamic-wind
    (lambda ()
      (reset-uniqueness-region-stats!)
      (set-uniqueness-max-fuel! 3))
    (lambda ()
      (let* ((big '(let ((p (cons 1 2)))
                     (let ((q (cons (+ (car p) 1) (+ (cdr p) 2))))
                       (+ (car q) (cdr q)))))
             (res (analyze-uniqueness-expr big))
             (st (uniqueness-region-stats)))
        (assert-true "1.7a fuel cutoff triggered under tiny budget"
                     (> (cdr (assq 'fuel-cutoffs st)) 0))
        (assert-true "1.7b fuel exhaustion fails closed (no unsafe unique vars)"
                     (null? (cdr (assq 'unique-let-vars res))))))
    (lambda ()
      (set-uniqueness-max-fuel! orig-fuel))))

;;; -----------------------------------------------------------------------
;;; Group 2: GC-Compatible FBIP Drop-Reuse (122_fbip_reuse.scm)
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: GC-Compatible FBIP Drop-Reuse (122) ---\n")

(define (o3-tree-has-op? expr op)
  (cond
    ((not (pair? expr)) #f)
    ((eq? (car expr) 'quote) #f)
    ((eq? (car expr) op) #t)
    (else (or (o3-tree-has-op? (car expr) op)
              (o3-tree-has-op? (cdr expr) op)))))

;; 2.1 Local unique pair dead-after cons rewritten to %fbip-reuse-pair!
(reset-fbip-reuse-stats!)
(let* ((prog '(%program ()
                (let ((p (cons 1 2)))
                  (let ((a (car p))
                        (b (cdr p)))
                    (cons (+ a 1) (+ b 1))))))
       (out (fbip-reuse-all prog))
       (st (fbip-reuse-stats)))
  (assert-true "2.1a local unique pair rewritten to %fbip-reuse-pair!"
               (o3-tree-has-op? out '%fbip-reuse-pair!))
  (assert-true "2.1b fbip-reuses-applied >= 1"
               (>= (cdr (assq 'fbip-reuses-applied st)) 1)))

;; 2.2 %cont-fun loop-owned pair rewritten to %fbip-reuse-pair!
(reset-fbip-reuse-stats!)
(let* ((prog '(%program ()
                (%cont-fun loop (i p)
                  (if (= i 1000)
                      (+ (car p) (cdr p))
                      (let ((a (car p))
                            (b (cdr p))
                            (ni (+ i 1))
                            (na (+ a 1))
                            (nb (+ b 2))
                            (np (cons na nb)))
                        (%cont-call loop ni np)))
                  (let ((init (cons 0 1)))
                    (%cont-call loop 0 init)))))
       (out (fbip-reuse-all prog))
       (st (fbip-reuse-stats)))
  (assert-true "2.2a %cont-fun loop cons rewritten to %fbip-reuse-pair!"
               (o3-tree-has-op? out '%fbip-reuse-pair!))
  (assert-true "2.2b fbip-reuses-applied >= 1 on loop"
               (>= (cdr (assq 'fbip-reuses-applied st)) 1)))

;; 2.3 Fail-Closed: aliased / mutated / call/cc / raise scopes preserve normal cons
(reset-fbip-reuse-stats!)
(let* ((alias-prog '(%program ()
                      (let ((p (cons 1 2)))
                        (let ((q p))
                          (cons (car q) (cdr p))))))
       (mut-prog '(%program ()
                    (let ((p (cons 1 2)))
                      (begin (set-car! p 5) (cons (car p) 3)))))
       (cc-prog '(%program ()
                   (let ((p (cons 1 2)))
                     (call/cc (lambda (k) (k (cons (car p) (cdr p))))))))
       (ex-prog '(%program ()
                   (let ((p (cons 1 2)))
                     (%with-handler h (lambda () (cons (car p) (cdr p))))))))
  (assert-false "2.3a aliased pair NOT rewritten to %fbip-reuse-pair!"
                (o3-tree-has-op? (fbip-reuse-all alias-prog) '%fbip-reuse-pair!))
  (assert-false "2.3b mutated pair NOT rewritten to %fbip-reuse-pair!"
                (o3-tree-has-op? (fbip-reuse-all mut-prog) '%fbip-reuse-pair!))
  (assert-false "2.3c call/cc scope NOT rewritten to %fbip-reuse-pair!"
                (o3-tree-has-op? (fbip-reuse-all cc-prog) '%fbip-reuse-pair!))
  (assert-false "2.3d %with-handler scope NOT rewritten to %fbip-reuse-pair!"
                (o3-tree-has-op? (fbip-reuse-all ex-prog) '%fbip-reuse-pair!)))

;;; -----------------------------------------------------------------------
;;; Group 3: Lexical Region Closure Inference & %region-scope Insertion
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Lexical Region Closure Inference & %region-scope ---\n")

;; 3.1 Pure scalar-return allocating let wrapped in %region-scope
(reset-fbip-reuse-stats!)
(let* ((prog '(%program
                ((%function make_pair (a b) (cons a b))
                 (%function sum_pair (p) (+ (car p) (cdr p))))
                (let ((tmp (%direct-call make_pair 10 20)))
                  (%direct-call sum_pair tmp))))
       (out (fbip-reuse-all prog))
       (st (fbip-reuse-stats)))
  (assert-true "3.1a pure scalar-returning allocating let wrapped in %region-scope"
               (o3-tree-has-op? out '%region-scope))
  (assert-true "3.1b region-scopes-inserted >= 1"
               (>= (cdr (assq 'region-scopes-inserted st)) 1)))

;; 3.2 Binding-local region sink inside %cont-fun loop
(reset-fbip-reuse-stats!)
(let* ((prog '(%program
                ((%function build (n) (if (<= n 0) '() (cons n (%direct-call build (- n 1)))))
                 (%function sum (xs) (if (null? xs) 0 (+ (car xs) (%direct-call sum (cdr xs))))))
                (%cont-fun loop (i acc)
                  (if (= i 10)
                      acc
                      (let ((tmp (%direct-call build 5)))
                        (let ((s (%direct-call sum tmp)))
                          (%cont-call loop (+ i 1) (+ acc s)))))
                  (%cont-call loop 0 0))))
       (out (fbip-reuse-all prog)))
  (assert-true "3.2 per-iteration allocating let wrapped in %region-scope"
               (o3-tree-has-op? out '%region-scope)))

;; 3.3 Fail-Closed: escaping heap return, outer mutation, call/cc, dynamic-wind, raise rejected
(let* ((esc-ret '(%program () (let ((tmp (cons 1 2))) tmp)))
       (mut-let '(%program () (let ((tmp (cons 1 2))) (begin (set-car! tmp 9) (car tmp)))))
       (cc-let '(%program () (let ((tmp (cons 1 2))) (call/cc (lambda (k) (k (car tmp)))))))
       (dw-let '(%program () (let ((tmp (cons 1 2))) (dynamic-wind (lambda () 0) (lambda () (car tmp)) (lambda () 0)))))
       (ex-let '(%program () (let ((tmp (cons 1 2))) (raise (car tmp))))))
  (assert-false "3.3a heap-returning let NOT wrapped in %region-scope"
                (o3-tree-has-op? (fbip-reuse-all esc-ret) '%region-scope))
  (assert-false "3.3b mutating let NOT wrapped in %region-scope"
                (o3-tree-has-op? (fbip-reuse-all mut-let) '%region-scope))
  (assert-false "3.3c call/cc let NOT wrapped in %region-scope"
                (o3-tree-has-op? (fbip-reuse-all cc-let) '%region-scope))
  (assert-false "3.3d dynamic-wind let NOT wrapped in %region-scope"
                (o3-tree-has-op? (fbip-reuse-all dw-let) '%region-scope))
  (assert-false "3.3e raise let NOT wrapped in %region-scope"
                (o3-tree-has-op? (fbip-reuse-all ex-let) '%region-scope)))

;;; -----------------------------------------------------------------------
;;; Group 4: Managed Dialect Lowering (131) & <lir-vm> Epoch Guard
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Managed Dialect Lowering & <lir-vm> Epoch Guard ---\n")

(assert-true "4.1a %managed-region-mark is a managed dialect opcode"
             (managed-dialect-opcode? '%managed-region-mark))
(assert-true "4.1b %managed-region-rewind is a managed dialect opcode"
             (managed-dialect-opcode? '%managed-region-rewind))
(assert-true "4.1c %managed-region-mark registered in lir_semantics"
             (lir-op-registered? '%managed-region-mark))
(assert-true "4.1d %managed-region-rewind registered in lir_semantics"
             (lir-op-registered? '%managed-region-rewind))

(let* ((lowered-mark (lower-managed-inst '(%managed-region-mark %arg4 %arg5)))
       (lowered-rew (lower-managed-inst '(%managed-region-rewind %arg4 %arg5))))
  (assert-true "4.2a lowered mark contains no managed opcodes"
               (let chk ((xs lowered-mark))
                 (or (null? xs)
                     (and (not (managed-dialect-opcode? (caar xs)))
                          (chk (cdr xs))))))
  (assert-true "4.2b lowered rewind checks proteus_gc_state and jumps on mismatch"
               (let chk ((xs lowered-rew) (has-cmp? #f) (has-jb? #f))
                 (if (null? xs)
                     (and has-cmp? has-jb?)
                     (chk (cdr xs)
                          (or has-cmp? (eq? (caar xs) '%cmp))
                          (or has-jb? (and (eq? (caar xs) '%jump-cond) (equal? (cadar xs) "jb"))))))))

;; <lir-vm> epoch-match rewind vs epoch-mismatch skip
(let* ((mk-prog (lambda (insts)
                  (list '%lir-program '(strings ()) '(stackmaps ()) '(%lir-functions)
                        (list '%lir-main '(frame-size 16) (cons 'body insts)))))
       (vm1 (make-lir-vm))
       (insts-ok '((%managed-region-mark %r8 %r9)
                   (%managed-alloc %rax 64 1)
                   (%managed-region-rewind %r8 %r9)
                   (%ret)))
       (_l1 (lir-vm-load! vm1 (mk-prog insts-ok)))
       (hp0 (vm-heap-ptr vm1))
       (_r1 (lir-vm-run! vm1))
       (hp1 (vm-heap-ptr vm1))
       (vm2 (make-lir-vm))
       (insts-mismatch '((%managed-region-mark %r8 %r9)
                         (%managed-alloc %rax 64 1)
                         (%mov %r9 1)
                         (%managed-region-rewind %r8 %r9)
                         (%ret)))
       (_l2 (lir-vm-load! vm2 (mk-prog insts-mismatch)))
       (hp2 (vm-heap-ptr vm2))
       (_r2 (lir-vm-run! vm2))
       (hp3 (vm-heap-ptr vm2)))
  (assert-equal "4.3a <lir-vm> rewinds %hp when epoch matches" hp0 hp1)
  (assert-equal "4.3b <lir-vm> skips rewind when epoch mismatches" (+ hp2 64) hp3))

;;; -----------------------------------------------------------------------
;;; Group 5: Axiom AXIOM-MEETS-001 Contracts & Pass Manager DAG Wiring
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Axiom :borrow Contracts & Pass Manager DAG ---\n")

(let* ((c-ok (uniqueness-export-fbip-contracts 'fbip_reuse_pair '%arg2))
       (body-ok '((%store %arg2 -1 %ret)
                  (%store %arg2 7 %ret)
                  (%ret)))
       ;; Note: AXIOM-MEETS-001 borrow range is [0, 24) for 24-byte cell
       (body-ok-0 '((%store %arg2 0 %ret)
                    (%store %arg2 8 %ret)
                    (%ret)))
       (body-oob '((%store %arg2 24 %ret) (%ret)))
       (c-alias '(define-lir-contract fbip_alias_bad
                   (:reg-types ((%arg2 ptr)))
                   (:borrow ((%arg2 24 rw) (%arg2 24 ro)))))
       (r-ok (axiom-check-lir-meets 'fbip_reuse_pair body-ok-0 c-ok '()))
       (r-oob (axiom-check-lir-meets 'fbip_reuse_pair body-oob c-ok '()))
       (r-al (axiom-check-lir-meets 'fbip_alias_bad body-ok-0 c-alias '())))
  (assert-true "5.1a exported FBIP contract passes axiom-valid-lir-contract?"
               (axiom-valid-lir-contract? c-ok))
  (assert-true "5.1b exclusive rw borrow passes AXIOM-MEETS-001" (car r-ok))
  (assert-false "5.1c OOB write at offset 24 rejected by AXIOM-MEETS-001" (car r-oob))
  (assert-equal "5.1d OOB code is AXIOM-MEETS-001" 'AXIOM-MEETS-001 (car (cadr r-oob)))
  (assert-false "5.1e aliased rw/ro borrow rejected by AXIOM-MEETS-001" (car r-al))
  (assert-equal "5.1f alias code is AXIOM-MEETS-001" 'AXIOM-MEETS-001 (car (cadr r-al))))

(init-default-pass-registry!)
(assert-true "5.2a pass-122-fbip-reuse registered in pass manager"
             (and (lookup-pass 'pass-122-fbip-reuse) #t))
(assert-equal "5.2b pass-122-fbip-reuse requires opt-level 3 (zero diff at -O2)"
              3 (pass-opt-level (lookup-pass 'pass-122-fbip-reuse)))
(assert-true "5.2c full pass registry contracts remain valid"
             (check-pass-registry-contracts *aot-native-pipeline-passes*))

(test-end)
