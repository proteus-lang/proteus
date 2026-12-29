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
(define *ir-dast-out-dir* (test-build-dir "build/ir_mutation_dast"))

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

;;; =======================================================================
;;; 6. MIR SSA (%block + Block-Param) Direct Mutation DAST (Issue #1312)
;;; =======================================================================

(define *mir-dast-max-iters* 16)

(define (mir-dast-fresh-sym! prefix)
  (let ((id (+ (car *ir-dast-uid*) 1)))
    (set-car! *ir-dast-uid* id)
    (string->symbol (string-append prefix (number->string id)))))

(define (mir-dast-block? b)
  (and (pair? b)
       (eq? (car b) '%block)
       (pair? (cdr b))
       (symbol? (cadr b))
       (pair? (cddr b))
       (list? (caddr b))))

(define (mir-dast-block-lbl b) (cadr b))
(define (mir-dast-block-params b) (caddr b))
(define (mir-dast-block-insts b) (cdddr b))

(define (mir-dast-make-block lbl params insts)
  (cons '%block (cons lbl (cons params insts))))

(define (mir-dast-program-blocks prog)
  (ir-dast-program-body prog))

(define (mir-dast-count-insts blocks)
  (let loop ((bs blocks) (acc 0))
    (if (null? bs)
        acc
        (let ((b (car bs)))
          (if (mir-dast-block? b)
              (loop (cdr bs) (+ acc (length (mir-dast-block-insts b))))
              (loop (cdr bs) acc))))))

(define (mir-dast-run-vm blocks)
  (let* ((prog (ir-dast-make-program blocks))
         (res (eval-lir-program-with-block-profile prog *ir-dast-vm-fuel*))
         (st (car res)))
    (if (eq? st 'ok)
        (list 'ok (cadr res))
        (list 'trap (caddr res)))))

(define (mir-dast-profile-blocks blocks)
  (eval-lir-program-with-block-profile (ir-dast-make-program blocks) *ir-dast-vm-fuel*))

(define (mir-dast-terminator? inst)
  (and (pair? inst)
       (memq (car inst) '(%jump %direct-jump %jump-if %jump-if-false %jump-cond %jump-if-zero %switch %return %ret))))

(define (mir-dast-last-inst insts)
  (if (null? insts)
      #f
      (let loop ((xs insts))
        (if (null? (cdr xs)) (car xs) (loop (cdr xs))))))

(define (mir-dast-drop-last insts)
  (if (or (null? insts) (null? (cdr insts)))
      '()
      (cons (car insts) (mir-dast-drop-last (cdr insts)))))

(define (mir-dast-take-prefix lst n)
  (let loop ((xs lst) (i 0) (acc '()))
    (if (or (null? xs) (>= i n))
        (reverse acc)
        (loop (cdr xs) (+ i 1) (cons (car xs) acc)))))

(define (mir-dast-drop-prefix lst n)
  (let loop ((xs lst) (i 0))
    (if (or (null? xs) (>= i n))
        xs
        (loop (cdr xs) (+ i 1)))))

(define (mir-dast-well-formed-blocks? blocks)
  (if (not (and (pair? blocks) (let chk ((bs blocks)) (or (null? bs) (and (mir-dast-block? (car bs)) (chk (cdr bs)))))))
      #f
      (let* ((param-map
              (let loop ((bs blocks) (acc '()))
                (if (null? bs)
                    acc
                    (let* ((b (car bs))
                           (lbl (mir-dast-block-lbl b)))
                      (if (assq lbl acc)
                          #f
                          (loop (cdr bs) (cons (cons lbl (length (mir-dast-block-params b))) acc))))))))
        (if (not param-map)
            #f
            (let ((has-ret-box (cons #f '())))
              (let bchk ((bs blocks))
                (if (null? bs)
                    (car has-ret-box)
                    (let* ((insts (mir-dast-block-insts (car bs)))
                           (last-i (mir-dast-last-inst insts)))
                      (if (or (null? insts) (not (mir-dast-terminator? last-i)))
                          #f
                          (let* ((op (car last-i))
                                 (edge-ok?
                                  (cond
                                    ((eq? op '%return)
                                     (set-car! has-ret-box #t)
                                     #t)
                                    ((memq op '(%jump %direct-jump))
                                     (let* ((tgt (and (pair? (cdr last-i)) (cadr last-i)))
                                            (args (if (pair? (cddr last-i)) (caddr last-i) '()))
                                            (pe (and (symbol? tgt) (assq tgt param-map))))
                                       (and pe (list? args) (= (length args) (cdr pe)))))
                                    ((eq? op '%jump-if)
                                     (and (>= (length last-i) 6)
                                          (let* ((tl (caddr last-i))
                                                 (ta (cadddr last-i))
                                                 (el (list-ref last-i 4))
                                                 (ea (list-ref last-i 5))
                                                 (te (and (symbol? tl) (assq tl param-map)))
                                                 (ee (and (symbol? el) (assq el param-map))))
                                            (and te ee (list? ta) (list? ea)
                                                 (= (length ta) (cdr te))
                                                 (= (length ea) (cdr ee))))))
                                    (else #t))))
                            (and edge-ok? (bchk (cdr bs)))))))))))))

(define (mir-dast-block-split-indices insts)
  ;; Valid split points k in [1, len-1] where flags are not live and previous inst is not terminator.
  (let ((n (length insts)))
    (let loop ((xs insts) (idx 0) (flags-live? #f) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let* ((inst (car xs))
                 (op (if (pair? inst) (car inst) #f))
                 (is-set? (ir-dast-flag-setter? inst))
                 (is-use? (ir-dast-flag-user? inst))
                 (is-term? (mir-dast-terminator? inst))
                 (ok? (and (>= idx 1)
                           (< idx n)
                           (not flags-live?)
                           (not is-use?)
                           (not is-term?)
                           (not (eq? op '%box-fixnum))))
                 (next-flags (cond
                               (is-set? #t)
                               (is-use? #f)
                               (else flags-live?))))
            (loop (cdr xs) (+ idx 1) next-flags (if ok? (cons idx acc) acc)))))))

(define (mir-dast-replace-block-at blocks idx new-blocks)
  (let loop ((xs blocks) (i 0) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((= i idx) (append (reverse acc) (append new-blocks (cdr xs))))
      (else (loop (cdr xs) (+ i 1) (cons (car xs) acc))))))

;; MIR Mutator 1: %block splitting (preserves dominance & block-param arity)
(define (mir-mutate-block-split blocks)
  (let ((cands
         (let loop ((bs blocks) (i 0) (acc '()))
           (if (null? bs)
               (reverse acc)
               (let ((idxs (mir-dast-block-split-indices (mir-dast-block-insts (car bs)))))
                 (loop (cdr bs) (+ i 1)
                       (if (pair? idxs) (cons (cons i idxs) acc) acc)))))))
    (if (null? cands)
        blocks
        (let* ((pick (list-ref cands (ir-dast-rand-range 0 (- (length cands) 1))))
               (bidx (car pick))
               (idxs (cdr pick))
               (k (list-ref idxs (ir-dast-rand-range 0 (- (length idxs) 1))))
               (blk (list-ref blocks bidx))
               (lbl (mir-dast-block-lbl blk))
               (params (mir-dast-block-params blk))
               (insts (mir-dast-block-insts blk))
               (new-lbl (mir-dast-fresh-sym! "L_mir_split_"))
               (b1 (mir-dast-make-block lbl params (append (mir-dast-take-prefix insts k)
                                                           (list (list '%jump new-lbl '())))))
               (b2 (mir-dast-make-block new-lbl '() (mir-dast-drop-prefix insts k))))
          (mir-dast-replace-block-at blocks bidx (list b1 b2))))))

;; MIR Mutator 2: Profile-guided EMI dead block injection via always-false %jump-if
(define (mir-mutate-emi-dead-block blocks block-counts)
  (let ((cands
         (let loop ((bs blocks) (i 0) (acc '()))
           (if (null? bs)
               (reverse acc)
               (let ((idxs (mir-dast-block-split-indices (mir-dast-block-insts (car bs)))))
                 (loop (cdr bs) (+ i 1)
                       (if (pair? idxs) (cons (cons i idxs) acc) acc)))))))
    (if (null? cands)
        blocks
        (let* ((pick (list-ref cands (ir-dast-rand-range 0 (- (length cands) 1))))
               (bidx (car pick))
               (idxs (cdr pick))
               (k (list-ref idxs (ir-dast-rand-range 0 (- (length idxs) 1))))
               (blk (list-ref blocks bidx))
               (lbl (mir-dast-block-lbl blk))
               (params (mir-dast-block-params blk))
               (insts (mir-dast-block-insts blk))
               (cond-v (mir-dast-fresh-sym! "mir_emi_c_"))
               (dead-v (mir-dast-fresh-sym! "mir_emi_dv_"))
               (dead-lbl (mir-dast-fresh-sym! "L_mir_emi_dead_"))
               (cont-lbl (mir-dast-fresh-sym! "L_mir_emi_cont_"))
               (dead-k (if (pair? block-counts) (+ 23 (length block-counts)) 42))
               (b-head (mir-dast-make-block
                        lbl params
                        (append (mir-dast-take-prefix insts k)
                                (list (list '%mov (list '%reg 'i64 cond-v) 47)
                                      (list '%jump-if (list '%reg 'i64 cond-v)
                                            dead-lbl '()
                                            cont-lbl '())))))
               (b-dead (mir-dast-make-block
                        dead-lbl '()
                        (list (list '%mov (list '%reg 'i64 dead-v) dead-k)
                              (list '%add (list '%reg 'i64 dead-v) 9999)
                              (list '%jump cont-lbl '()))))
               (b-cont (mir-dast-make-block cont-lbl '() (mir-dast-drop-prefix insts k))))
          (mir-dast-replace-block-at blocks bidx (list b-head b-dead b-cont))))))

;; MIR Mutator 3: Redundant / dead expression injection (GVN & ADCE target)
(define (mir-mutate-redundant-expr blocks)
  (let ((cands
         (let loop ((bs blocks) (i 0) (acc '()))
           (if (null? bs)
               (reverse acc)
               (let ((idxs (mir-dast-block-split-indices (mir-dast-block-insts (car bs)))))
                 (loop (cdr bs) (+ i 1)
                       (if (pair? idxs) (cons (cons i idxs) acc) acc)))))))
    (if (null? cands)
        blocks
        (let* ((pick (list-ref cands (ir-dast-rand-range 0 (- (length cands) 1))))
               (bidx (car pick))
               (idxs (cdr pick))
               (k (list-ref idxs (ir-dast-rand-range 0 (- (length idxs) 1))))
               (blk (list-ref blocks bidx))
               (insts (mir-dast-block-insts blk))
               (v1 (mir-dast-fresh-sym! "mir_gvn_a_"))
               (v2 (mir-dast-fresh-sym! "mir_gvn_b_"))
               (c1 (ir-dast-rand-range 1 31))
               (c2 (ir-dast-rand-range 1 31))
               (extra (list (list '%mov (list '%reg 'i64 v1) c1)
                            (list '%add (list '%reg 'i64 v1) c2)
                            (list '%mov (list '%reg 'i64 v2) c2)
                            (list '%add (list '%reg 'i64 v2) c1)))
               (new-blk (mir-dast-make-block (mir-dast-block-lbl blk)
                                             (mir-dast-block-params blk)
                                             (ir-dast-insert-at insts k extra))))
          (mir-dast-replace-block-at blocks bidx (list new-blk))))))

;; MIR Mutator 4: Exact 64-bit algebraic identity injection (live %ret or fresh i64 vreg)
(define (mir-mutate-alg-identity blocks)
  (let* ((kind (ir-dast-rand-range 0 2))
         (k (ir-dast-rand-range 1 255))
         (id-ops (lambda (target)
                   (cond
                     ((= kind 0)
                      (list (list '%add target 0)
                            (list '%sub target 0)))
                     ((= kind 1)
                      (list (list '%bit-xor target k)
                            (list '%bit-xor target k)))
                     (else
                      (list (list '%add target k)
                            (list '%sub target k)))))))
    (let find-box ((bs blocks) (i 0))
      (if (null? bs)
          ;; Fallback: inject identity chain on a fresh vreg in first split-safe block
          (let ((b0 (car blocks))
                (v (mir-dast-fresh-sym! "mir_id_v_")))
            (let ((insts (mir-dast-block-insts b0))
                  (extra (cons (list '%mov (list '%reg 'i64 v) (ir-dast-rand-range 1 99))
                               (id-ops (list '%reg 'i64 v)))))
              (mir-dast-replace-block-at
               blocks 0
               (list (mir-dast-make-block (mir-dast-block-lbl b0)
                                          (mir-dast-block-params b0)
                                          (ir-dast-insert-at insts 0 extra))))))
          (let* ((blk (car bs))
                 (insts (mir-dast-block-insts blk))
                 (bpos (let scan ((xs insts) (j 0))
                         (cond
                           ((null? xs) #f)
                           ((equal? (car xs) '(%box-fixnum %ret %ret)) j)
                           (else (scan (cdr xs) (+ j 1)))))))
            (if (and bpos (> bpos 0))
                (mir-dast-replace-block-at
                 blocks i
                 (list (mir-dast-make-block (mir-dast-block-lbl blk)
                                            (mir-dast-block-params blk)
                                            (ir-dast-insert-at insts bpos (id-ops '%ret)))))
                (find-box (cdr bs) (+ i 1))))))))

(define (mir-dast-apply-mutation blocks mut-id block-counts)
  (cond
    ((= mut-id 0) (mir-mutate-block-split blocks))
    ((= mut-id 1) (mir-mutate-emi-dead-block blocks block-counts))
    ((= mut-id 2) (mir-mutate-redundant-expr blocks))
    (else (mir-mutate-alg-identity blocks))))

(define (mir-dast-run-132c-pipeline prog)
  (let* ((p0 (mir-ssa-egraph-optimize prog))
         (p1 (mir-ssa-licm-optimize p0))
         (p2 (mir-ssa-sccp-optimize p1))
         (p3 (mir-ssa-gvn-optimize p2))
         (p4 (mir-ssa-adce-optimize p3))
         (p5 (mir-ssa-loop-unswitch-bce-optimize p4))
         (p6 (mir-ssa-inline-optimize p5)))
    p6))

;; Four %block + block-param MIR SSA seeds
(define *mir-dast-seeds*
  (list
   ;; Seed 0: Diamond CFG + block-param join
   '((%block entry ()
       (%mov (%reg i64 a) 14)
       (%mov (%reg i64 b) 28)
       (%cmp (%reg i64 a) (%reg i64 b))
       (%set-boolean %ret setl)
       (%mov (%reg i64 c) %ret)
       (%jump-if (%reg i64 c) left ((%reg i64 a)) right ((%reg i64 b))))
     (%block left (x)
       (%mov (%reg i64 lx) (%reg i64 x))
       (%add (%reg i64 lx) 28)
       (%jump join ((%reg i64 lx))))
     (%block right (y)
       (%mov (%reg i64 ry) (%reg i64 y))
       (%sub (%reg i64 ry) 1)
       (%jump join ((%reg i64 ry))))
     (%block join (v)
       (%mov %ret (%reg i64 v))
       (%box-fixnum %ret %ret)
       (%return)))

   ;; Seed 1: SCCP + ADCE target (constant branch + dead chain + dead block param)
   '((%block entry ()
       (%mov (%reg i64 sccp_k) 20)
       (%add (%reg i64 sccp_k) 22)
       (%mov (%reg i64 dead_t) 100)
       (%add (%reg i64 dead_t) 7)
       (%jump-if 111 then_b ((%reg i64 sccp_k) (%reg i64 dead_t)) else_b (999 0)))
     (%block then_b (live_v dead_p)
       (%mov %ret (%reg i64 live_v))
       (%box-fixnum %ret %ret)
       (%return))
     (%block else_b (ev ep)
       (%mov %ret (%reg i64 ev))
       (%box-fixnum %ret %ret)
       (%return)))

   ;; Seed 2: LICM + GVN natural loop
   '((%block entry ()
       (%mov (%reg i64 base_a) 3)
       (%mov (%reg i64 base_b) 4)
       (%jump hdr (0 0)))
     (%block hdr (i acc)
       (%cmp (%reg i64 i) 5)
       (%set-boolean %ret setl)
       (%mov (%reg i64 go) %ret)
       (%jump-if (%reg i64 go) body () exit_b ((%reg i64 acc))))
     (%block body ()
       (%mov (%reg i64 inv1) (%reg i64 base_a))
       (%add (%reg i64 inv1) (%reg i64 base_b))
       (%mov (%reg i64 inv2) (%reg i64 base_b))
       (%add (%reg i64 inv2) (%reg i64 base_a))
       (%mov (%reg i64 next_acc) (%reg i64 acc))
       (%add (%reg i64 next_acc) (%reg i64 inv1))
       (%add (%reg i64 next_acc) (%reg i64 inv2))
       (%jump latch ((%reg i64 next_acc))))
     (%block latch (acc_n)
       (%mov (%reg i64 next_i) (%reg i64 i))
       (%add (%reg i64 next_i) 1)
       (%jump hdr ((%reg i64 next_i) (%reg i64 acc_n))))
     (%block exit_b (res)
       (%mov %ret (%reg i64 res))
       (%box-fixnum %ret %ret)
       (%return)))

   ;; Seed 3: Loop-unswitch-bce target (loop-invariant branch inside natural loop)
   '((%block entry ()
       (%mov %ret 111)
       (%mov (%reg i64 v_cond) %ret)
       (%mov (%reg i64 v_lim) 4)
       (%jump hdr (0 0)))
     (%block hdr (i acc)
       (%cmp (%reg i64 i) (%reg i64 v_lim))
       (%set-boolean %ret setl)
       (%mov (%reg i64 go) %ret)
       (%jump-if (%reg i64 go) body () exit_b ((%reg i64 acc))))
     (%block body ()
       (%jump-if (%reg i64 v_cond) fast () slow ()))
     (%block fast ()
       (%mov (%reg i64 acc_f) (%reg i64 acc))
       (%add (%reg i64 acc_f) 10)
       (%jump latch ((%reg i64 acc_f))))
     (%block slow ()
       (%mov (%reg i64 acc_s) (%reg i64 acc))
       (%add (%reg i64 acc_s) 1)
       (%jump latch ((%reg i64 acc_s))))
     (%block latch (acc_next)
       (%mov (%reg i64 i_next) (%reg i64 i))
       (%add (%reg i64 i_next) 1)
       (%jump hdr ((%reg i64 i_next) (%reg i64 acc_next))))
     (%block exit_b (res)
       (%mov %ret (%reg i64 res))
       (%add %ret 2)
       (%box-fixnum %ret %ret)
       (%return)))))

(display "\n--- Group 4: MIR SSA Block Profiler & 4 Type-Preserving Mutators (#1312) ---\n")

(let* ((seed (list-ref *mir-dast-seeds* 2))
       (prof (mir-dast-profile-blocks seed))
       (bcounts (list-ref prof 4))
       (r0 (mir-dast-run-vm seed))
       (m1 (mir-mutate-block-split seed))
       (m2 (mir-mutate-emi-dead-block seed bcounts))
       (m3 (mir-mutate-redundant-expr seed))
       (m4 (mir-mutate-alg-identity seed)))
  (assert-equal "4.1a MIR profiler halts cleanly" 'ok (car prof))
  (assert-true  "4.1b MIR profiler records block counts" (pair? bcounts))
  (assert-true  "4.2a block-split well-formed" (mir-dast-well-formed-blocks? m1))
  (assert-true  "4.2b block-split verify-mir-ssa" (verify-mir-ssa (ir-dast-make-program m1)))
  (assert-equal "4.2c block-split preserves VM result" r0 (mir-dast-run-vm m1))
  (assert-true  "4.3a emi-dead-block well-formed" (mir-dast-well-formed-blocks? m2))
  (assert-true  "4.3b emi-dead-block verify-mir-ssa" (verify-mir-ssa (ir-dast-make-program m2)))
  (assert-equal "4.3c emi-dead-block preserves VM result" r0 (mir-dast-run-vm m2))
  (assert-true  "4.4a redundant-expr well-formed" (mir-dast-well-formed-blocks? m3))
  (assert-true  "4.4b redundant-expr verify-mir-ssa" (verify-mir-ssa (ir-dast-make-program m3)))
  (assert-equal "4.4c redundant-expr preserves VM result" r0 (mir-dast-run-vm m3))
  (assert-true  "4.5a alg-identity well-formed" (mir-dast-well-formed-blocks? m4))
  (assert-true  "4.5b alg-identity verify-mir-ssa" (verify-mir-ssa (ir-dast-make-program m4)))
  (assert-equal "4.5c alg-identity preserves VM result" r0 (mir-dast-run-vm m4)))

(display "\n--- Group 5: Bounded MIR SSA 132c Differential Fuzzing (16 iterations) ---\n")

(let ((ok-box (cons 0 '()))
      (last-lowered-box (cons #f '()))
      (last-exp-box (cons #f '())))
  (let iter-loop ((i 0))
    (if (< i *mir-dast-max-iters*)
        (let* ((seed (list-ref *mir-dast-seeds* (modulo i (length *mir-dast-seeds*))))
               (seed-res (mir-dast-run-vm seed))
               (prof (mir-dast-profile-blocks seed))
               (bcounts (list-ref prof 4))
               (m-a (mir-dast-apply-mutation seed (modulo i 4) bcounts))
               (m-b (mir-dast-apply-mutation m-a (modulo (+ i 1) 4) bcounts))
               (m-c (mir-dast-apply-mutation m-b (modulo (+ i 2) 4) bcounts))
               (mut-prog (ir-dast-make-program m-c))
               (mut-res (mir-dast-run-vm m-c))
               (opt-prog (mir-dast-run-132c-pipeline mut-prog))
               (opt-blocks (mir-dast-program-blocks opt-prog))
               (opt-res (mir-dast-run-vm opt-blocks))
               (low-prog (lower-mir-ssa-to-mach-lir opt-prog))
               (low-blocks (mir-dast-program-blocks low-prog))
               (low-res (mir-dast-run-vm low-blocks)))
          (assert-true  (string-append "5.iter-" (number->string i) " mut wf")
                        (mir-dast-well-formed-blocks? m-c))
          (assert-true  (string-append "5.iter-" (number->string i) " mut verify-mir-ssa")
                        (verify-mir-ssa mut-prog))
          (assert-equal (string-append "5.iter-" (number->string i) " mut==seed")
                        seed-res mut-res)
          (assert-true  (string-append "5.iter-" (number->string i) " opt verify-mir-ssa")
                        (verify-mir-ssa opt-prog))
          (assert-equal (string-append "5.iter-" (number->string i) " opt(mut)==seed")
                        seed-res opt-res)
          (assert-equal (string-append "5.iter-" (number->string i) " lower(opt(mut))==seed")
                        seed-res low-res)
          (set-car! ok-box (+ (car ok-box) 1))
          (if (= i (- *mir-dast-max-iters* 1))
              (begin
                (set-car! last-lowered-box low-prog)
                (set-car! last-exp-box (cadr seed-res))))
          (iter-loop (+ i 1)))))
  (assert-equal "5.summary all 16 MIR SSA 132c iterations matched"
                *mir-dast-max-iters* (car ok-box))
  ;; Emit representative lowered MIR SSA program for x86-64 + C99 triple oracle
  (let ((rep-prog (car last-lowered-box)))
    (with-output-to-file (string-append *ir-dast-out-dir* "/mir_ssa_check.s")
      (lambda () (emit-x86-64 rep-prog 'none)))
    (with-output-to-file (string-append *ir-dast-out-dir* "/mir_ssa_check.c")
      (lambda () (emit-c rep-prog 'none)))
    (let ((ep (open-output-file (string-append *ir-dast-out-dir* "/mir_ssa_expected.txt"))))
      (display (number->string (lir-sem-sar64 (car last-exp-box) 2)) ep)
      (newline ep)
      (close-output-port ep))))

;;; -----------------------------------------------------------------------
;;; 7. Structure-Aware MIR SSA DDMin Shrinker & Fault-Injection Self-Test
;;; -----------------------------------------------------------------------

(define (mir-dast-count-in-edges blocks target-lbl)
  (let loop ((bs blocks) (cnt 0))
    (if (null? bs)
        cnt
        (let ((last-i (mir-dast-last-inst (mir-dast-block-insts (car bs)))))
          (cond
            ((not (pair? last-i)) (loop (cdr bs) cnt))
            ((and (memq (car last-i) '(%jump %direct-jump))
                  (pair? (cdr last-i))
                  (eq? (cadr last-i) target-lbl))
             (loop (cdr bs) (+ cnt 1)))
            ((and (eq? (car last-i) '%jump-if) (>= (length last-i) 6))
             (let ((h1 (if (eq? (caddr last-i) target-lbl) 1 0))
                   (h2 (if (eq? (list-ref last-i 4) target-lbl) 1 0)))
               (loop (cdr bs) (+ cnt (+ h1 h2)))))
            (else (loop (cdr bs) cnt)))))))

(define (mir-dast-fold-fallthrough blocks)
  ;; Fold (%block A p ... (%jump B ())) + (%block B () b-insts...) when B has exactly 1 incoming edge.
  (let loop ((bs blocks) (acc '()) (changed? #f))
    (cond
      ((null? bs)
       (if changed? (reverse acc) blocks))
      ((null? (cdr bs))
       (let ((res (reverse (cons (car bs) acc))))
         (if changed? res blocks)))
      (else
       (let* ((a (car bs))
              (b (cadr bs))
              (a-insts (mir-dast-block-insts a))
              (a-last (mir-dast-last-inst a-insts))
              (b-lbl (mir-dast-block-lbl b)))
         (if (and (pair? a-last)
                  (eq? (car a-last) '%jump)
                  (eq? (cadr a-last) b-lbl)
                  (or (null? (cddr a-last)) (null? (caddr a-last)))
                  (null? (mir-dast-block-params b))
                  (= (mir-dast-count-in-edges blocks b-lbl) 1))
             (let ((merged (mir-dast-make-block
                            (mir-dast-block-lbl a)
                            (mir-dast-block-params a)
                            (append (mir-dast-drop-last a-insts)
                                    (mir-dast-block-insts b)))))
               (loop (cons merged (cddr bs)) acc #t))
             (loop (cdr bs) (cons a acc) changed?)))))))

(define (mir-dast-shrink-blocks-phase blocks fails-pred? steps-box)
  (let try-step ((cur blocks)
                 (chunk (let ((n (length blocks))) (if (>= n 2) (quotient n 2) 1))))
    (if (or (>= (car steps-box) *ir-dast-max-shrink-steps*)
            (<= chunk 0)
            (<= (length cur) 1))
        cur
        (let scan ((start 1) (best cur) (progress? #f))
          (cond
            ((>= (car steps-box) *ir-dast-max-shrink-steps*) best)
            ((> (+ start chunk) (length best))
             (if progress?
                 (try-step best (let ((nh (quotient (length best) 2))) (if (< chunk nh) chunk nh)))
                 (try-step best (quotient chunk 2))))
            (else
             (set-car! steps-box (+ (car steps-box) 1))
             (let ((cand (ir-dast-drop-range best start chunk)))
               (if (and (mir-dast-well-formed-blocks? cand)
                        (fails-pred? cand))
                   (scan start cand #t)
                   (scan (+ start 1) best progress?)))))))))

(define (mir-dast-shrink-single-block blocks bidx fails-pred? steps-box)
  (let* ((blk (list-ref blocks bidx))
         (lbl (mir-dast-block-lbl blk))
         (params (mir-dast-block-params blk))
         (insts (mir-dast-block-insts blk))
         (non-term (mir-dast-drop-last insts))
         (term (mir-dast-last-inst insts)))
    (if (null? non-term)
        blocks
        (let try-step ((cur-nt non-term)
                       (chunk (let ((n (length non-term))) (if (>= n 2) (quotient n 2) 1))))
          (if (or (>= (car steps-box) *ir-dast-max-shrink-steps*)
                  (<= chunk 0)
                  (null? cur-nt))
              (mir-dast-replace-block-at
               blocks bidx
               (list (mir-dast-make-block lbl params (append cur-nt (list term)))))
              (let scan ((start 0) (best-nt cur-nt) (progress? #f))
                (cond
                  ((>= (car steps-box) *ir-dast-max-shrink-steps*)
                   (mir-dast-replace-block-at
                    blocks bidx
                    (list (mir-dast-make-block lbl params (append best-nt (list term))))))
                  ((> (+ start chunk) (length best-nt))
                   (if progress?
                       (try-step best-nt (let ((nh (quotient (length best-nt) 2))) (if (< chunk nh) chunk nh)))
                       (try-step best-nt (quotient chunk 2))))
                  (else
                   (set-car! steps-box (+ (car steps-box) 1))
                   (let* ((cand-nt (ir-dast-drop-range best-nt start chunk))
                          (cand-blk (mir-dast-make-block lbl params (append cand-nt (list term))))
                          (cand-all (mir-dast-replace-block-at blocks bidx (list cand-blk))))
                     (if (and (mir-dast-well-formed-blocks? cand-all)
                              (fails-pred? cand-all))
                         (scan start cand-nt #t)
                         (scan (+ start 1) best-nt progress?)))))))))))

(define (mir-delta-shrink blocks fails-pred?)
  (if (not (fails-pred? blocks))
      blocks
      (let ((steps-box (cons 0 '())))
        ;; Phase A: block deletion
        (let* ((p1 (mir-dast-shrink-blocks-phase blocks fails-pred? steps-box))
               ;; Phase B: fold simple fallthrough jumps
               (p2 (let fold-loop ((cur p1) (iter 0))
                     (if (or (>= iter 16) (>= (car steps-box) *ir-dast-max-shrink-steps*))
                         cur
                         (let ((nxt (mir-dast-fold-fallthrough cur)))
                           (if (and (< (length nxt) (length cur))
                                    (mir-dast-well-formed-blocks? nxt)
                                    (fails-pred? nxt))
                               (fold-loop nxt (+ iter 1))
                               cur))))))
          ;; Phase C: intra-block DDMin chunk deletion
          (let bloop ((cur p2) (i 0))
            (if (or (>= i (length cur)) (>= (car steps-box) *ir-dast-max-shrink-steps*))
                cur
                (bloop (mir-dast-shrink-single-block cur i fails-pred? steps-box) (+ i 1))))))))

(define (mir-emit-minimal-reproducer-scm path blocks)
  (let ((p (open-output-file path)))
    (display ";;; Auto-shrunk minimal MIR SSA DAST reproducer (Issue #1312)\n" p)
    (write (list 'define '*repro-mir-program* (ir-dast-make-program blocks)) p)
    (newline p)
    (close-output-port p)
    #t))

(display "\n--- Group 6: MIR SSA Fault-Injection Self-Test & DDMin Shrinker (<= 12 insts) ---\n")

(define (buggy-mir-ssa-opt blocks)
  ;; Deliberate miscompilation bug: turns (%imul (%reg i64 v) 7) into (%imul (%reg i64 v) 9)
  (map (lambda (b)
         (mir-dast-make-block
          (mir-dast-block-lbl b)
          (mir-dast-block-params b)
          (map (lambda (inst)
                 (if (and (pair? inst)
                          (eq? (car inst) '%imul)
                          (= (length inst) 3)
                          (equal? (caddr inst) 7))
                     (list '%imul (cadr inst) 9)
                     inst))
               (mir-dast-block-insts b))))
       blocks))

(let* ((bug-seed
        '((%block entry ()
            (%mov (%reg i64 v) 6)
            (%imul (%reg i64 v) 7)
            (%mov %ret (%reg i64 v))
            (%box-fixnum %ret %ret)
            (%return))))
       (prof (mir-dast-profile-blocks bug-seed))
       (bcounts (list-ref prof 4))
       (fat-0 (mir-mutate-emi-dead-block bug-seed bcounts))
       (fat-1 (mir-mutate-redundant-expr fat-0))
       (fat-2 (mir-mutate-emi-dead-block fat-1 bcounts))
       (fat-3 (mir-mutate-redundant-expr fat-2))
       (fat-4 (mir-mutate-block-split fat-3))
       (fat-5 (mir-mutate-redundant-expr fat-4))
       (fat-6 (mir-mutate-emi-dead-block fat-5 bcounts))
       (fat-7 (mir-mutate-alg-identity fat-6))
       (fails? (lambda (bs)
                 (let ((r-ref (mir-dast-run-vm bs))
                       (r-bug (mir-dast-run-vm (buggy-mir-ssa-opt bs))))
                   (and (eq? (car r-ref) 'ok)
                        (eq? (car r-bug) 'ok)
                        (not (equal? (cadr r-ref) (cadr r-bug)))))))
       (shrunk (mir-delta-shrink fat-7 fails?))
       (repro-path (string-append *ir-dast-out-dir* "/minimal_mir_repro.scm")))
  (assert-true (string-append "6.1 fault-injected MIR SSA starts with >= 28 instructions (actual="
                              (number->string (mir-dast-count-insts fat-7)) ")")
               (>= (mir-dast-count-insts fat-7) 28))
  (assert-true "6.2 fault-injected MIR SSA divergence detected before shrinking"
               (fails? fat-7))
  (assert-true "6.3 shrunk MIR SSA well-formed"
               (mir-dast-well-formed-blocks? shrunk))
  (assert-true "6.4 shrunk MIR SSA still reproduces exact divergence"
               (fails? shrunk))
  (assert-true (string-append "6.5 shrunk MIR SSA <= 12 instructions (actual="
                              (number->string (mir-dast-count-insts shrunk)) ")")
               (<= (mir-dast-count-insts shrunk) 12))
  (assert-true "6.6 standalone minimal_mir_repro.scm emitted"
               (mir-emit-minimal-reproducer-scm repro-path shrunk))
  (let* ((rp (open-input-file repro-path))
         (form (read rp)))
    (close-input-port rp)
    (assert-true "6.7 minimal_mir_repro.scm parses as valid %lir-program definition"
                 (and (pair? form)
                      (eq? (car form) 'define)
                      (pair? (cddr form))
                      (pair? (caddr form))
                      (eq? (car (caddr form)) '%lir-program)))))

;; ============================================================================
;; Group 7: Strict Typed MIR SSA DAST & MIR-TYPE-001..004 Fail-Closed Suite (#1389)
;; ============================================================================
;; Enforce verify-mir-ssa-strict-types + verify-mir-ssa across strict typed
;; L_mir_ssa seeds, mutators, full 132c0..132c8 pipeline, negative fault-injections
;; (MIR-TYPE-001..004), and delta shrinking.

(define *strict-mir-dast-seeds*
  (list
   ;; Seed S1: strict typed i64 loop with block param ((%reg i64 i) (%reg i64 acc))
   (list
    '(%block bb_entry ()
       (%mov (%reg i64 init_i) 0)
       (%mov (%reg i64 init_acc) 10)
       (%jump bb_loop ((%reg i64 init_i) (%reg i64 init_acc))))
    '(%block bb_loop ((%reg i64 i) (%reg i64 acc))
       (%mov (%reg i64 next_i) (%reg i64 i))
       (%add (%reg i64 next_i) 1)
       (%mov (%reg i64 next_acc) (%reg i64 acc))
       (%add (%reg i64 next_acc) (%reg i64 i))
       (%mov (%reg i64 rem) 4)
       (%sub (%reg i64 rem) (%reg i64 next_i))
       (%jump-if (%reg i64 rem) bb_loop ((%reg i64 next_i) (%reg i64 next_acc)) bb_exit ((%reg i64 next_acc))))
    '(%block bb_exit ((%reg i64 res))
       (%mov %ret (%reg i64 res))
       (%return)))
   ;; Seed S2: mixed i32 / f64 / bool strict typed blocks
   (list
    '(%block bb_entry ()
       (%mov (%reg i32 x32) 7)
       (%sext i64 (%reg i64 x64) (%reg i32 x32))
       (%sitofp (%reg f64 xf64) (%reg i64 x64))
       (%fadd (%reg f64 xf64) (%reg f64 xf64))
       (%fptosi (%reg i64 back) (%reg f64 xf64))
       (%trunc i32 (%reg i32 w32) (%reg i64 back))
       (%sext i64 (%reg i64 w64) (%reg i32 w32))
       (%mov (%reg bool p) 1)
       (%jump-if (%reg bool p) bb_then ((%reg i64 w64)) bb_else ((%reg i64 back))))
    '(%block bb_then ((%reg i64 a))
       (%jump bb_merge ((%reg i64 a))))
    '(%block bb_else ((%reg i64 b))
       (%jump bb_merge ((%reg i64 b))))
    '(%block bb_merge ((%reg i64 out))
       (%mov %ret (%reg i64 out))
       (%return)))))

(define (strict-mir-dast-all-ok? prog)
  (let ((st (verify-mir-ssa-strict-types prog)))
    (and (pair? st)
         (eq? (car st) #t)
         (verify-mir-ssa prog))))

(define (strict-mir-dast-rejects-code? prog expected-code)
  (let ((st (verify-mir-ssa-strict-types prog)))
    (and (pair? st)
         (eq? (car st) #f)
         (pair? (cdr st))
         (eq? (cadr st) expected-code)
         (not (verify-mir-ssa prog)))))

(enable-verifier!)

;; 7.1-7.4: Strict seeds + 4 type-preserving mutators + full 132c0..132c8 pipeline
(let loop-s ((seeds *strict-mir-dast-seeds*) (idx 0))
  (when (pair? seeds)
    (let* ((seed-blocks (car seeds))
           (seed-prog (ir-dast-make-program seed-blocks))
           (counts (mir-dast-profile-blocks seed-blocks))
           (m-split (mir-mutate-block-split seed-blocks))
           (m-emi (mir-mutate-emi-dead-block seed-blocks counts))
           (m-red (mir-mutate-redundant-expr seed-blocks))
           (m-alg (mir-mutate-alg-identity seed-blocks))
           (opt-seed (mir-dast-run-132c-pipeline seed-prog))
           (opt-split (mir-dast-run-132c-pipeline (ir-dast-make-program m-split)))
           (opt-emi (mir-dast-run-132c-pipeline (ir-dast-make-program m-emi)))
           (opt-red (mir-dast-run-132c-pipeline (ir-dast-make-program m-red)))
           (opt-alg (mir-dast-run-132c-pipeline (ir-dast-make-program m-alg)))
           (tag (number->string idx)))
      (assert-true (string-append "7.1." tag " strict seed satisfies strict MIR SSA types + verify-mir-ssa")
                   (strict-mir-dast-all-ok? seed-prog))
      (assert-true (string-append "7.2." tag " strict seed preserves strict MIR SSA types after 132c0..132c8")
                   (strict-mir-dast-all-ok? opt-seed))
      (assert-true (string-append "7.3." tag " block-split & emi mutators preserve strict MIR SSA pre/post 132c")
                   (and (strict-mir-dast-all-ok? (ir-dast-make-program m-split))
                        (strict-mir-dast-all-ok? opt-split)
                        (strict-mir-dast-all-ok? (ir-dast-make-program m-emi))
                        (strict-mir-dast-all-ok? opt-emi)))
      (assert-true (string-append "7.4." tag " redundant-expr & alg-identity mutators preserve strict MIR SSA pre/post 132c")
                   (and (strict-mir-dast-all-ok? (ir-dast-make-program m-red))
                        (strict-mir-dast-all-ok? opt-red)
                        (strict-mir-dast-all-ok? (ir-dast-make-program m-alg))
                        (strict-mir-dast-all-ok? opt-alg)))
      (loop-s (cdr seeds) (+ idx 1)))))

;; 7.4b: v128 vector strict typed MIR preserves strictness through 132c0..132c8
(let* ((v128-prog
        (ir-dast-make-program
         (list
          '(%block bb_v ()
             (%mov (%reg i64 s0) 42)
             (%vsplat-i64x2 (%reg v128 v0) (%reg i64 s0))
             (%vadd-i64x2 (%reg v128 v0) (%reg v128 v0))
             (%vextract-f64x2 (%reg f64 lane0) (%reg v128 v0) 0)
             (%fptosi (%reg i64 back) (%reg f64 lane0))
             (%mov %ret (%reg i64 back))
             (%return)))))
       (opt-v128 (mir-dast-run-132c-pipeline v128-prog)))
  (assert-true "7.4b v128 vector strict typed MIR passes pre and post 132c0..132c8"
               (and (strict-mir-dast-all-ok? v128-prog)
                    (strict-mir-dast-all-ok? opt-v128))))

;; 7.5-7.8: Negative fault-injection tests for MIR-TYPE-001..004
(let ((bad-001
       (ir-dast-make-program
        (list '(%block bb_entry ()
                 (%mov (%reg untyped_v) 1)
                 (%mov %ret (%reg untyped_v))
                 (%return)))))
      (bad-002
       (ir-dast-make-program
        (list '(%block bb_entry ()
                 (%mov (%reg i64 v0) 1)
                 (%add (%reg i32 v0) 2)
                 (%mov %ret (%reg i64 v0))
                 (%return)))))
      (bad-003
       (ir-dast-make-program
        (list '(%block bb_entry ()
                 (%mov (%reg i32 a32) 7)
                 (%jump bb_target ((%reg i32 a32))))
              '(%block bb_target ((%reg i64 p64))
                 (%mov %ret (%reg i64 p64))
                 (%return)))))
      (bad-004
       (ir-dast-make-program
        (list '(%block bb_entry ()
                 (%mov (%reg i64 iv) 2)
                 (%sitofp (%reg f64 f0) (%reg i64 iv))
                 (%add (%reg i64 bad) (%reg f64 f0))
                 (%mov %ret (%reg i64 bad))
                 (%return))))))
  (assert-true "7.5 MIR-TYPE-001 rejects untyped (%reg x) Fail-Closed"
               (strict-mir-dast-rejects-code? bad-001 'mir-type-untyped-vreg))
  (assert-true "7.6 MIR-TYPE-002 rejects def-use mty mismatch Fail-Closed"
               (strict-mir-dast-rejects-code? bad-002 'mir-type-def-use-mismatch))
  (assert-true "7.7 MIR-TYPE-003 rejects CFG edge/param mty mismatch Fail-Closed"
               (strict-mir-dast-rejects-code? bad-003 'mir-type-block-arg-mismatch))
  (assert-true "7.8 MIR-TYPE-004 rejects opcode/operand mty mismatch Fail-Closed"
               (strict-mir-dast-rejects-code? bad-004 'mir-type-opcode-mismatch)))

;; 7.9-7.11: Delta-shrinking fault-injected MIR-TYPE-004 program preserves exact error
(let* ((base-blocks (car *strict-mir-dast-seeds*))
       (bloated (mir-mutate-block-split (mir-mutate-redundant-expr base-blocks)))
       (fault-block
        '(%block bb_fault ()
           (%mov (%reg i64 iv) 2)
           (%sitofp (%reg f64 f0) (%reg i64 iv))
           (%add (%reg i64 wrong) (%reg f64 f0))
           (%mov %ret (%reg i64 wrong))
           (%return)))
       (fat-bad (append bloated (list fault-block)))
       (fails-type?
        (lambda (blocks)
          (strict-mir-dast-rejects-code? (ir-dast-make-program blocks)
                                         'mir-type-opcode-mismatch)))
       (shrunk-bad (mir-delta-shrink fat-bad fails-type?)))
  (assert-true "7.9 bloated MIR-TYPE-004 program triggers mir-type-opcode-mismatch"
               (fails-type? fat-bad))
  (assert-true (string-append "7.10 mir-delta-shrink minimizes MIR-TYPE-004 reproducer (blocks="
                              (number->string (length shrunk-bad))
                              "/" (number->string (length fat-bad))
                              ", insts="
                              (number->string (mir-dast-count-insts shrunk-bad))
                              "/" (number->string (mir-dast-count-insts fat-bad)) ")")
               (and (mir-dast-well-formed-blocks? shrunk-bad)
                    (< (length shrunk-bad) (length fat-bad))
                    (< (mir-dast-count-insts shrunk-bad)
                       (mir-dast-count-insts fat-bad))))
  (assert-true "7.11 minimized MIR-TYPE-004 reproducer still triggers exact error code"
               (fails-type? shrunk-bad)))

(disable-verifier!)

(test-end)
