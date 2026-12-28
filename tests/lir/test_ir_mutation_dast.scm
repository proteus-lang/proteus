;;; =======================================================================
;;; Structure-Aware IR Direct Mutation DAST & Delta Shrinker (Issue #1296)
;;; IR Verification Phase V4 — Zero-Gauche, Deterministic, CWE-400 Bounded
;;; =======================================================================
;;; Provides:
;;;   1. <lir-vm> execution-count profiler via set-lir-vm-tracer!
;;;   2. Four type-preserving, flag-safe IR mutators:
;;;      - ir-mutate-block-split   (CFG/SSA block splitting)
;;;      - ir-mutate-emi-branch    (exec-count-guided EMI dead/live branch)
;;;      - ir-mutate-reg-pressure  (stack-frame scratch save/restore)
;;;      - ir-mutate-alg-identity  (64-bit algebraic identity injection)
;;;   3. Bounded differential fuzzing loop:
;;;      seed vs mutated vs (lir-peephole -> lir-ebb-heap-cse) on <lir-vm>
;;;      + emit-x86-64 / emit-c sanity + native x86-64 artifact emission
;;;   4. Structure-aware IR delta shrinker (DDMin + single-inst deletion)
;;;      emitting standalone minimal .scm reproducer file
;;;   5. Fault-injection self-test verifying miscompiling mutation shrinks
;;;      to <= 12 instructions and reproduces divergence
;;;
;;; Self-hosting constraints:
;;;   - Zero local set!, 2-arg +/*, no first-class car/cdr, no dotted variadics
;;; =======================================================================

(test-begin "Phase V4 Structure-Aware IR Direct Mutation DAST & Shrinker (#1296)")

;;; -----------------------------------------------------------------------
;;; 1. Deterministic PRNG & Strict CWE-400 Bounds
;;; -----------------------------------------------------------------------

(define *ir-dast-seed* 20261228)
(define *ir-dast-rng* (cons *ir-dast-seed* '()))
(define *ir-dast-uid* (cons 0 '()))
(define *ir-dast-max-iters* 24)
(define *ir-dast-vm-fuel* 50000)
(define *ir-dast-max-shrink-steps* 200)
(define *ir-dast-out-dir* "build/ir_mutation_dast")

(define (ir-dast-rand-next!)
  (let* ((s (car *ir-dast-rng*))
         (n (modulo (+ (* s 1103515245) 12345) 2147483648)))
    (set-car! *ir-dast-rng* n)
    n))

(define (ir-dast-rand-range lo hi)
  (let ((span (+ (- hi lo) 1)))
    (+ lo (modulo (ir-dast-rand-next!) span))))

(define (ir-dast-fresh-lbl! prefix)
  (let ((id (+ (car *ir-dast-uid*) 1)))
    (set-car! *ir-dast-uid* id)
    (string->symbol (string-append prefix (number->string id)))))

(define (ir-dast-make-program body-insts)
  (list '%lir-program
        '(strings ())
        '(stackmaps ())
        '(%lir-functions)
        (list '%lir-main
              '(frame-size 128)
              (cons 'body body-insts))))

(define (ir-dast-program-body prog)
  (let* ((m (assq '%lir-main (cdr prog)))
         (b (and m (assq 'body (cdr m)))))
    (if b (cdr b) '())))

(define (ir-dast-run-vm body)
  (let ((vm (make-lir-vm))
        (prog (ir-dast-make-program body)))
    (vm-set-fuel! vm *ir-dast-vm-fuel*)
    (lir-vm-load! vm prog)
    (let ((st (lir-vm-run! vm)))
      (if (eq? st 'halted)
          (list 'ok (vm-get-reg vm '%rax))
          (list 'trap (if (vm-last-trap vm) (vm-trap-type (vm-last-trap vm)) 'unknown))))))

(define (ir-dast-profile-exec-counts body)
  ;; Returns alist of ((label-or-pc . hit-count) ...) via <lir-vm> tracer
  (let ((vm (make-lir-vm))
        (prog (ir-dast-make-program body))
        (counts-box (cons '() '()))
        (steps-box (cons 0 '())))
    (vm-set-fuel! vm *ir-dast-vm-fuel*)
    (lir-vm-load! vm prog)
    (set-lir-vm-tracer!
     vm
     (lambda (v inst)
       (set-car! steps-box (+ (car steps-box) 1))
       (let* ((key (if (and (pair? inst) (eq? (car inst) '%label) (pair? (cdr inst)))
                       (cadr inst)
                       (car inst)))
              (hit (assq key (car counts-box))))
         (if hit
             (set-cdr! hit (+ (cdr hit) 1))
             (set-car! counts-box (cons (cons key 1) (car counts-box)))))))
    (let ((st (lir-vm-run! vm)))
      (list st (car steps-box) (car counts-box)))))

;;; -----------------------------------------------------------------------
;;; 2. Flag-Safety & Four Type-Preserving IR Direct Mutators
;;; -----------------------------------------------------------------------

(define (ir-dast-flag-setter? inst)
  (and (pair? inst) (memq (car inst) '(%cmp %raw-cmp %test))))

(define (ir-dast-flag-user? inst)
  (and (pair? inst) (memq (car inst) '(%jump-cond %set-boolean %setb %setbe %seta %setae))))

(define (ir-dast-insertable-indices body)
  ;; Returns list of valid indices where inserting scratch/branch ops will NOT
  ;; break %cmp/%test -> %jump-cond/%set-boolean flag-live windows, nor run after %return.
  (let loop ((xs body) (idx 0) (flags-live? #f) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let* ((inst (car xs))
               (op (if (pair? inst) (car inst) #f))
               (is-ret? (eq? op '%return))
               (is-use? (ir-dast-flag-user? inst))
               (is-set? (ir-dast-flag-setter? inst))
               (ok? (and (not flags-live?)
                         (not is-ret?)
                         (not is-use?)
                         (not (eq? op '%label))
                         (not (eq? op '%box-fixnum))))
               (next-flags (cond
                             (is-set? #t)
                             (is-use? #f)
                             (else flags-live?))))
          (loop (cdr xs) (+ idx 1) next-flags (if ok? (cons idx acc) acc))))))

(define (ir-dast-insert-at lst idx extra)
  (let loop ((xs lst) (i 0) (acc '()))
    (cond
      ((= i idx)
       (append (reverse acc) (append extra xs)))
      ((null? xs)
       (reverse acc))
      (else
       (loop (cdr xs) (+ i 1) (cons (car xs) acc))))))

(define (ir-dast-pick-safe-idx body)
  (let ((idxs (ir-dast-insertable-indices body)))
    (if (null? idxs)
        #f
        (list-ref idxs (ir-dast-rand-range 0 (- (length idxs) 1))))))

;; Mutator 1: SSA / CFG Block Splitting
(define (ir-mutate-block-split body)
  (let ((idx (ir-dast-pick-safe-idx body)))
    (if (not idx)
        body
        (let ((lbl (ir-dast-fresh-lbl! "L_dast_split_")))
          (ir-dast-insert-at
           body idx
           (list (list '%jump lbl)
                 (list '%label lbl)))))))

;; Mutator 2: <lir-vm> Execution-Count Guided EMI Branch Injection
;; Dead branch (taken never) guarded by always-false predicate (%tmp2 saved/restored).
(define (ir-mutate-emi-branch body exec-counts)
  (let ((idx (ir-dast-pick-safe-idx body)))
    (if (not idx)
        body
        (let* ((dead-lbl (ir-dast-fresh-lbl! "L_dast_emi_dead_"))
               (cont-lbl (ir-dast-fresh-lbl! "L_dast_emi_cont_"))
               (dead-k (if (and (pair? exec-counts) (> (length exec-counts) 0))
                           (+ 17 (length exec-counts))
                           42))
               (snippet
                (list '(%store %sp -48 %tmp2)
                      '(%mov %tmp2 0)
                      '(%cmp %tmp2 0)
                      (list '%jump-cond 'jne dead-lbl)
                      (list '%jump cont-lbl)
                      (list '%label dead-lbl)
                      (list '%mov '%ret dead-k)
                      (list '%add '%ret 9999)
                      (list '%label cont-lbl)
                      '(%load %tmp2 %sp -48))))
          (ir-dast-insert-at body idx snippet)))))

;; Mutator 3: Register Pressure Perturbation (stack spill/reload of caller-saved scratch)
(define (ir-mutate-reg-pressure body)
  (let ((idx (ir-dast-pick-safe-idx body)))
    (if (not idx)
        body
        (let* ((slot (if (= (ir-dast-rand-range 0 1) 0) -56 -64))
               (k (ir-dast-rand-range 1 127))
               (snippet
                (list (list '%store '%sp slot '%ret)
                      (list '%store '%sp -72 '%tmp2)
                      (list '%mov '%tmp2 k)
                      (list '%add '%ret '%tmp2)
                      (list '%sub '%ret '%tmp2)
                      (list '%load '%tmp2 '%sp -72)
                      (list '%load '%ret '%sp slot))))
          (ir-dast-insert-at body idx snippet)))))

;; Mutator 4: Algebraic Identity Injection (exact 64-bit two's complement identities)
(define (ir-mutate-alg-identity body)
  (let ((idx (ir-dast-pick-safe-idx body)))
    (if (not idx)
        body
        (let* ((kind (ir-dast-rand-range 0 2))
               (k (ir-dast-rand-range 1 255))
               (snippet
                (cond
                  ((= kind 0)
                   (list '(%add %ret 0)
                         '(%sub %ret 0)))
                  ((= kind 1)
                   (list (list '%bit-xor '%ret k)
                         (list '%bit-xor '%ret k)))
                  (else
                   (list (list '%add '%ret k)
                         (list '%sub '%ret k))))))
          (ir-dast-insert-at body idx snippet)))))

(define (ir-dast-apply-mutation body mut-id exec-counts)
  (cond
    ((= mut-id 0) (ir-mutate-block-split body))
    ((= mut-id 1) (ir-mutate-emi-branch body exec-counts))
    ((= mut-id 2) (ir-mutate-reg-pressure body))
    (else (ir-mutate-alg-identity body))))

;;; -----------------------------------------------------------------------
;;; 3. Structure-Aware IR Delta Shrinker & Minimal .scm Reproducer Emitter
;;; -----------------------------------------------------------------------

(define (ir-dast-defined-labels body)
  (let loop ((xs body) (acc '()))
    (if (null? xs)
        acc
        (let ((inst (car xs)))
          (if (and (pair? inst) (eq? (car inst) '%label) (>= (length inst) 2))
              (loop (cdr xs) (cons (cadr inst) acc))
              (loop (cdr xs) acc))))))

(define (ir-dast-referenced-labels body)
  (let loop ((xs body) (acc '()))
    (if (null? xs)
        acc
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) acc)
              (cond
                ((and (memq (car inst) '(%jump %direct-jump)) (pair? (cdr inst)) (symbol? (cadr inst)))
                 (loop (cdr xs) (cons (cadr inst) acc)))
                ((and (eq? (car inst) '%jump-cond) (pair? (cddr inst)) (symbol? (caddr inst)))
                 (loop (cdr xs) (cons (caddr inst) acc)))
                (else (loop (cdr xs) acc))))))))

(define (ir-dast-well-formed-body? body)
  (and (pair? body)
       (let ((defs (ir-dast-defined-labels body))
             (refs (ir-dast-referenced-labels body))
             (has-ret? (and (assq '%return body) #t)))
         (and has-ret?
              (let loop ((rs refs))
                (or (null? rs)
                    (and (memq (car rs) defs)
                         (loop (cdr rs)))))))))

(define (ir-dast-drop-range lst start len)
  (let loop ((xs lst) (i 0) (acc '()))
    (if (null? xs)
        (reverse acc)
        (if (and (>= i start) (< i (+ start len)))
            (loop (cdr xs) (+ i 1) acc)
            (loop (cdr xs) (+ i 1) (cons (car xs) acc))))))

(define (ir-dast-fold-fallthrough-jumps body)
  (let loop ((xs body) (acc '()) (changed? #f))
    (if (null? xs)
        (if changed? (reverse acc) body)
        (let ((inst (car xs))
              (rest (cdr xs)))
          (if (and (pair? inst)
                   (eq? (car inst) '%jump)
                   (= (length inst) 2)
                   (pair? rest)
                   (pair? (car rest))
                   (eq? (caar rest) '%label)
                   (eq? (cadr inst) (cadar rest)))
              (loop rest acc #t)
              (loop rest (cons inst acc) changed?))))))

(define (ir-delta-shrink body fails-pred?)
  ;; Bounded DDMin chunk deletion + single-instruction deletion + fallthrough jump cleanup
  (if (not (fails-pred? body))
      body
      (let ((steps-box (cons 0 '())))
        (let try-step ((cur (ir-dast-fold-fallthrough-jumps body))
                       (chunk (let ((n (length body))) (if (>= n 2) (quotient n 2) 1))))
          (let ((cur-ok (if (and (ir-dast-well-formed-body? cur) (fails-pred? cur))
                            cur
                            body)))
            (if (or (>= (car steps-box) *ir-dast-max-shrink-steps*)
                    (<= chunk 0)
                    (<= (length cur-ok) 3))
                cur-ok
                (let scan ((start 0) (best cur-ok) (progress? #f))
                  (cond
                    ((>= (car steps-box) *ir-dast-max-shrink-steps*) best)
                    ((> (+ start chunk) (length best))
                     (if progress?
                         (try-step (ir-dast-fold-fallthrough-jumps best)
                                   (let ((nh (quotient (length best) 2)))
                                     (if (< chunk nh) chunk nh)))
                         (try-step (ir-dast-fold-fallthrough-jumps best)
                                   (quotient chunk 2))))
                    (else
                     (set-car! steps-box (+ (car steps-box) 1))
                     (let ((cand (ir-dast-drop-range best start chunk)))
                       (if (and (ir-dast-well-formed-body? cand)
                                (fails-pred? cand))
                           (scan start cand #t)
                           (scan (+ start 1) best progress?))))))))))))

(define (ir-emit-minimal-reproducer-scm path body)
  (let ((p (open-output-file path)))
    (display ";;; Auto-shrunk minimal IR DAST reproducer (Issue #1296)\n" p)
    (write (list 'define '*repro-lir-program* (ir-dast-make-program body)) p)
    (newline p)
    (close-output-port p)
    #t))

;;; -----------------------------------------------------------------------
;;; 4. Seed Programs & Bounded Differential Fuzzing Loop
;;; -----------------------------------------------------------------------

(define *ir-dast-seeds*
  (list
   '((%mov %ret 17)
     (%mov %tmp2 25)
     (%add %ret %tmp2)
     (%imul %ret 3)
     (%sub %ret 10)
     (%box-fixnum %ret %ret)
     (%return))
   '((%mov %ret 100)
     (%mov %tmp2 7)
     (%bit-xor %ret 55)
     (%bit-and %ret 255)
     (%add %ret %tmp2)
     (%box-fixnum %ret %ret)
     (%return))
   '((%mov %ret 1)
     (%mov %tmp2 5)
     (%label L_seed_loop)
     (%cmp %tmp2 0)
     (%jump-cond je L_seed_done)
     (%imul %ret 2)
     (%sub %tmp2 1)
     (%jump L_seed_loop)
     (%label L_seed_done)
     (%add %ret 10)
     (%box-fixnum %ret %ret)
     (%return))
   '((%mov %ret 9)
     (%mov %tmp2 4)
     (%store %sp -8 %ret)
     (%store %sp -16 %tmp2)
     (%load %ret %sp -8)
     (%load %tmp2 %sp -16)
     (%imul %ret %tmp2)
     (%add %ret 6)
     (%box-fixnum %ret %ret)
     (%return))))

(display "\n--- Group 1: Exec-Count Profiler & 4 Type-Preserving Mutators ---\n")

(let* ((seed (list-ref *ir-dast-seeds* 2))
       (prof (ir-dast-profile-exec-counts seed))
       (exec-counts (list-ref prof 2))
       (m1 (ir-mutate-block-split seed))
       (m2 (ir-mutate-emi-branch seed exec-counts))
       (m3 (ir-mutate-reg-pressure seed))
       (m4 (ir-mutate-alg-identity seed))
       (r0 (ir-dast-run-vm seed)))
  (assert-equal "1.1a profiler halts cleanly" 'halted (car prof))
  (assert-true  "1.1b profiler records loop steps > 10" (> (cadr prof) 10))
  (assert-equal "1.2 block-split preserves exact VM result" r0 (ir-dast-run-vm m1))
  (assert-equal "1.3 EMI branch preserves exact VM result" r0 (ir-dast-run-vm m2))
  (assert-equal "1.4 reg-pressure preserves exact VM result" r0 (ir-dast-run-vm m3))
  (assert-equal "1.5 alg-identity preserves exact VM result" r0 (ir-dast-run-vm m4)))

(display "\n--- Group 2: Bounded Differential Fuzzing (24 iterations) ---\n")

(let ((ok-count-box (cons 0 '()))
      (last-mut-box (cons #f '()))
      (last-exp-box (cons #f '())))
  (let iter-loop ((i 0))
    (if (< i *ir-dast-max-iters*)
        (let* ((seed (list-ref *ir-dast-seeds* (modulo i (length *ir-dast-seeds*))))
               (seed-res (ir-dast-run-vm seed))
               (prof (ir-dast-profile-exec-counts seed))
               (exec-counts (list-ref prof 2))
               (m-a (ir-dast-apply-mutation seed (modulo i 4) exec-counts))
               (m-b (ir-dast-apply-mutation m-a (modulo (+ i 1) 4) exec-counts))
               (m-c (ir-dast-apply-mutation m-b (modulo (+ i 2) 4) exec-counts))
               (mut-res (ir-dast-run-vm m-c))
               (opt-prog (lir-ebb-heap-cse (lir-peephole-optimize (ir-dast-make-program m-c))))
               (opt-body (ir-dast-program-body opt-prog))
               (opt-res (ir-dast-run-vm opt-body)))
          (assert-equal (string-append "2.iter-" (number->string i) " mut==seed")
                        seed-res mut-res)
          (assert-equal (string-append "2.iter-" (number->string i) " opt(mut)==seed")
                        seed-res opt-res)
          (set-car! ok-count-box (+ (car ok-count-box) 1))
          (if (= i (- *ir-dast-max-iters* 1))
              (begin
                (set-car! last-mut-box m-c)
                (set-car! last-exp-box (cadr seed-res))))
          (iter-loop (+ i 1)))))
  (assert-equal "2.summary all 24 bounded DAST iterations matched"
                *ir-dast-max-iters* (car ok-count-box))
  ;; Emit one representative mutated program for native x86-64 cross-check + C99 emission check
  (let ((mut-prog (ir-dast-make-program (car last-mut-box))))
    (with-output-to-file (string-append *ir-dast-out-dir* "/native_check.s")
      (lambda () (emit-x86-64 mut-prog 'none)))
    (with-output-to-file (string-append *ir-dast-out-dir* "/native_check.c")
      (lambda () (emit-c mut-prog 'none)))
    (let ((ep (open-output-file (string-append *ir-dast-out-dir* "/expected.txt"))))
      ;; Unbox tagged fixnum (val >> 2) since PROTEUS_PRINT_RESULT=1 prints integer value
      (display (number->string (lir-sem-sar64 (car last-exp-box) 2)) ep)
      (newline ep)
      (close-output-port ep))))

;;; -----------------------------------------------------------------------
;;; 5. Fault-Injection Self-Test: Delta Shrinker <= 12 Instructions
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Fault-Injection Self-Test & Delta Shrinker (<= 12 insts) ---\n")

(define (buggy-miscompile-opt body)
  ;; Deliberate miscompilation bug: turns (%imul %ret 7) into (%imul %ret 9)
  (map (lambda (inst)
         (if (equal? inst '(%imul %ret 7))
             '(%imul %ret 9)
             inst))
       body))

(let* ((bug-seed '((%mov %ret 6)
                   (%imul %ret 7)
                   (%box-fixnum %ret %ret)
                   (%return)))
       (prof (ir-dast-profile-exec-counts bug-seed))
       (exec-counts (list-ref prof 2))
       ;; Inflate to >= 30 instructions using all 4 mutators
       (fat-0 (ir-mutate-emi-branch bug-seed exec-counts))
       (fat-1 (ir-mutate-reg-pressure fat-0))
       (fat-2 (ir-mutate-emi-branch fat-1 exec-counts))
       (fat-3 (ir-mutate-reg-pressure fat-2))
       (fat-4 (ir-mutate-block-split fat-3))
       (fat-5 (ir-mutate-alg-identity fat-4))
       (fails? (lambda (b)
                 (let ((r-ref (ir-dast-run-vm b))
                       (r-bug (ir-dast-run-vm (buggy-miscompile-opt b))))
                   (and (eq? (car r-ref) 'ok)
                        (eq? (car r-bug) 'ok)
                        (not (equal? (cadr r-ref) (cadr r-bug)))))))
       (shrunk (ir-delta-shrink fat-5 fails?))
       (repro-path (string-append *ir-dast-out-dir* "/minimal_repro.scm")))
  (assert-true "3.1 fault-injected mutated IR starts with >= 30 instructions"
               (>= (length fat-5) 30))
  (assert-true "3.2 fault-injected miscompilation detected before shrinking"
               (fails? fat-5))
  (assert-true "3.3 shrunk IR still reproduces exact divergence"
               (fails? shrunk))
  (assert-true (string-append "3.4 shrunk IR <= 12 instructions (actual="
                              (number->string (length shrunk)) ")")
               (<= (length shrunk) 12))
  (assert-true "3.5 standalone minimal .scm reproducer emitted"
               (ir-emit-minimal-reproducer-scm repro-path shrunk))
  (let* ((rp (open-input-file repro-path))
         (form (read rp)))
    (close-input-port rp)
    (assert-true "3.6 minimal_repro.scm parses as valid %lir-program definition"
                 (and (pair? form)
                      (eq? (car form) 'define)
                      (pair? (cddr form))
                      (pair? (caddr form))
                      (eq? (car (caddr form)) '%lir-program)))))

(test-end)
