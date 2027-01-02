;;; =======================================================================
;;; Proteus Compiler: Extended Nanopass Meta Drivers & Attopass Runtime
;;; Split from nanopass_meta.scm (Issue #1303) so slim browser Wasm builds
;;; exclude sliding-window, rule-DAG, LIR-DAG, analysis-contract, and
;;; fused-attopass machinery unused by slim codegen.
;;; =======================================================================

;;; =======================================================================
;;; Sliding Window Traversal & Convergence Driver for Linear IR (InstWindow)
;;; Conforms to DSN-33-01 Section 4.4 & 6.3 (fuse-window-rules, T3.3)
;;; =======================================================================

(define *nanopass-window-fixpoint-limit* 16)
(define *nanopass-window-step-limit* 16384)

;;; Single-pass sliding window traversal:
;;; Evaluates try-match-proc at each instruction boundary.
;;; If matched, replaces prefix and performs local re-dispatch.
;;; If no match, advances window by 1 instruction.
;;; Returns (cons transformed-insts changed-boolean)
(define (nanopass-rev-prefix-until list-start stop-cell)
  (let loop ((p list-start) (acc '()))
    (if (or (null? p) (eq? p stop-cell))
        acc
        (loop (cdr p) (cons (car p) acc)))))

(define (nanopass-sliding-window-pass try-match-proc insts)
  (let loop ((rest insts)
             (acc '())
             (changed? #f)
             (step-fuel *nanopass-window-step-limit*))
    (cond
      ((null? rest)
       (if changed?
           (cons (reverse acc) #t)
           (cons insts #f)))
      ((<= step-fuel 0)
       (if changed?
           (cons (append (reverse acc) rest) #t)
           (cons insts #f)))
      (else
       (let ((m (try-match-proc rest)))
         (if (and (pair? m) (car m))
             (let ((new-suffix (cdr m)))
               (if (eq? new-suffix rest)
                   (loop (cdr rest) (if changed? (cons (car rest) acc) acc) changed? step-fuel)
                   (let ((cur-acc (if changed? acc (nanopass-rev-prefix-until insts rest))))
                     (loop new-suffix cur-acc #t (- step-fuel 1)))))
             (loop (cdr rest) (if changed? (cons (car rest) acc) acc) changed? step-fuel)))))))

;;; Bounded fixpoint loop for sliding window optimizations
(define (nanopass-sliding-window-fixpoint try-match-proc insts)
  (let loop ((cur insts)
             (iterations *nanopass-window-fixpoint-limit*))
    (if (<= iterations 0)
        cur
        (let* ((res (nanopass-sliding-window-pass try-match-proc cur))
               (next (car res))
               (changed? (cdr res)))
          (if (or (not changed?) (eq? cur next))
              next
              (loop next (- iterations 1)))))))

;;; Optimize body instructions inside %lir-function (preserves trailing FuncAttr clauses)
(define (nanopass-optimize-function-body opt-proc f)
  (if (and (pair? f) (eq? (car f) '%lir-function) (pair? (cdr f)))
      (let* ((body-clause (assq 'body (cddr f)))
             (insts (if (and (pair? body-clause) (eq? (car body-clause) 'body))
                        (cdr body-clause)
                        '()))
             (opt-insts (opt-proc insts)))
        (if (or (not (pair? body-clause)) (eq? opt-insts insts))
            f
            (cons '%lir-function
                  (cons (cadr f)
                        (map (lambda (cl)
                               (if (and (pair? cl) (eq? (car cl) 'body))
                                   (cons 'body opt-insts)
                                   cl))
                             (cddr f))))))
      f))

;;; Optimize body instructions inside %lir-main (preserves trailing FuncAttr clauses)
(define (nanopass-optimize-main-body opt-proc m)
  (if (and (pair? m) (eq? (car m) '%lir-main))
      (let* ((body-clause (assq 'body (cdr m)))
             (insts (if (and (pair? body-clause) (eq? (car body-clause) 'body))
                        (cdr body-clause)
                        '()))
             (opt-insts (opt-proc insts)))
        (if (or (not (pair? body-clause)) (eq? opt-insts insts))
            m
            (cons '%lir-main
                  (map (lambda (cl)
                         (if (and (pair? cl) (eq? (car cl) 'body))
                             (cons 'body opt-insts)
                             cl))
                       (cdr m)))))
      m))

;;; Optimize body instructions inside %asm-function (preserves trailing FuncAttr clauses)
(define (nanopass-optimize-asm-function-body opt-proc f)
  (if (and (pair? f) (eq? (car f) '%asm-function) (pair? (cdr f)))
      (let* ((body-clause (assq 'body (cddr f)))
             (insts (if (and (pair? body-clause) (eq? (car body-clause) 'body))
                        (cdr body-clause)
                        '()))
             (opt-insts (opt-proc insts)))
        (if (or (not (pair? body-clause)) (eq? opt-insts insts))
            f
            (cons '%asm-function
                  (cons (cadr f)
                        (map (lambda (cl)
                               (if (and (pair? cl) (eq? (car cl) 'body))
                                   (cons 'body opt-insts)
                                   cl))
                             (cddr f))))))
      f))

;;; Optimize body instructions inside %asm-main (preserves trailing FuncAttr clauses)
(define (nanopass-optimize-asm-main-body opt-proc m)
  (if (and (pair? m) (eq? (car m) '%asm-main))
      (let* ((body-clause (assq 'body (cdr m)))
             (insts (if (and (pair? body-clause) (eq? (car body-clause) 'body))
                        (cdr body-clause)
                        '()))
             (opt-insts (opt-proc insts)))
        (if (or (not (pair? body-clause)) (eq? opt-insts insts))
            m
            (cons '%asm-main
                  (map (lambda (cl)
                         (if (and (pair? cl) (eq? (car cl) 'body))
                             (cons 'body opt-insts)
                             cl))
                       (cdr m)))))
      m))

;;; Filter helper to preserve extra program metadata clauses (weak-fns, weak-data, aliases, top-asm)
(define (%nanopass-extra-program-clauses rest core-tags)
  (let loop ((xs rest) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((c (car xs)))
          (if (and (pair? c) (not (memq (car c) core-tags)))
              (loop (cdr xs) (cons c acc))
              (loop (cdr xs) acc))))))

;;; Dual-mode wrapper: handles %lir-program / %asm-program, functions, main, or flat instruction lists
(define (nanopass-wrap-window-rules-input opt-proc ir)
  (cond
    ((and (pair? ir) (eq? (car ir) '%lir-program))
     (let* ((rest (cdr ir))
            (functions-clause (assq '%lir-functions rest))
            (main-clause (assq '%lir-main rest))
            (raw-funcs (if (and (pair? functions-clause) (eq? (car functions-clause) '%lir-functions))
                           (cdr functions-clause)
                           '()))
            (opt-funcs
             (let loop ((fs raw-funcs) (rev '()) (changed? #f))
               (if (null? fs)
                   (if changed? (reverse rev) raw-funcs)
                   (let* ((f (car fs))
                          (nf (nanopass-optimize-function-body opt-proc f)))
                     (loop (cdr fs) (cons nf rev) (or changed? (not (eq? nf f))))))))
            (main-in (if main-clause main-clause '(%lir-main (frame-size 0) (body))))
            (opt-main (nanopass-optimize-main-body opt-proc main-in)))
       (if (and functions-clause
                main-clause
                (eq? opt-funcs raw-funcs)
                (eq? opt-main main-in))
           ir
           (let* ((strings-entry (or (assq 'strings rest) '(strings ())))
                  (data-entry (assq 'data rest))
                  (stackmaps-entry (or (assq 'stackmaps rest) '(stackmaps ())))
                  (extra-clauses (%nanopass-extra-program-clauses rest '(strings data stackmaps %lir-functions %lir-main)))
                  (funcs-out (if (eq? opt-funcs raw-funcs) functions-clause (cons '%lir-functions opt-funcs))))
             (append
              (if data-entry
                  (list '%lir-program strings-entry data-entry stackmaps-entry funcs-out opt-main)
                  (list '%lir-program strings-entry stackmaps-entry funcs-out opt-main))
              extra-clauses)))))
    ((and (pair? ir) (eq? (car ir) '%asm-program))
     (let* ((strings (assq 'strings (cdr ir)))
            (data-entry (assq 'data (cdr ir)))
            (stackmaps (assq 'stackmaps (cdr ir)))
            (funcs-entry (assq '%asm-functions (cdr ir)))
            (funcs (if funcs-entry (cdr funcs-entry) '()))
            (main-entry (assq '%asm-main (cdr ir)))
            (extra-clauses (%nanopass-extra-program-clauses (cdr ir) '(strings data stackmaps %asm-functions %asm-main)))
            (opt-funcs (map (lambda (f) (nanopass-optimize-asm-function-body opt-proc f)) funcs))
            (opt-main (if main-entry
                          (nanopass-optimize-asm-main-body opt-proc main-entry)
                          '(%asm-main (frame-size 0) (body ())))))
       (append
        (if data-entry
            (list '%asm-program
                  (if strings strings '(strings ()))
                  data-entry
                  (if stackmaps stackmaps '(stackmaps ()))
                  (cons '%asm-functions opt-funcs)
                  opt-main)
            (list '%asm-program
                  (if strings strings '(strings ()))
                  (if stackmaps stackmaps '(stackmaps ()))
                  (cons '%asm-functions opt-funcs)
                  opt-main))
        extra-clauses)))
    ((and (pair? ir) (eq? (car ir) '%lir-function))
     (nanopass-optimize-function-body opt-proc ir))
    ((and (pair? ir) (eq? (car ir) '%asm-function))
     (nanopass-optimize-asm-function-body opt-proc ir))
    ((and (pair? ir) (eq? (car ir) '%lir-main))
     (nanopass-optimize-main-body opt-proc ir))
    ((and (pair? ir) (eq? (car ir) '%asm-main))
     (nanopass-optimize-asm-main-body opt-proc ir))
    ((list? ir)
     (opt-proc ir))
    (else ir)))

;;; =======================================================================
;;; Part 12: Rule Dependency DAG & Graph Analysis (DSN-33-01 T5.1)
;;; =======================================================================

(define (nanopass-make-rule-dag nodes edges in-degrees out-degrees rule-map)
  (list 'rule-dag nodes edges in-degrees out-degrees rule-map))

(define (rule-dag? obj)
  (and (pair? obj) (eq? (car obj) 'rule-dag)))

(define (rule-dag-nodes dag) (cadr dag))
(define (rule-dag-edges dag) (caddr dag))
(define (rule-dag-in-degrees dag) (cadddr dag))
(define (rule-dag-out-degrees dag) (car (cddddr dag)))
(define (rule-dag-rule-map dag) (cadr (cddddr dag)))

(define (nanopass-rule-dag-nodes dag) (rule-dag-nodes dag))
(define (nanopass-rule-dag-edges dag) (rule-dag-edges dag))
(define (nanopass-rule-dag-in-degrees dag) (rule-dag-in-degrees dag))
(define (nanopass-rule-dag-out-degrees dag) (rule-dag-out-degrees dag))

(define (nanopass-compute-rule-edges descs)
  (let loop-a ((rem-a descs) (edges '()))
    (if (null? rem-a)
        (reverse edges)
        (let ((a (car rem-a)))
          (let loop-b ((rem-b descs) (cur-edges edges))
            (if (null? rem-b)
                (loop-a (cdr rem-a) cur-edges)
                (let ((b (car rem-b)))
                  (let* ((w-a (rule-writes a))
                         (e-a (rule-eliminates a))
                         (r-b (rule-reads b))
                         (h-b (rule-head-tags b))
                         (dep? (or (nanopass-set-intersects? w-a r-b)
                                   (nanopass-set-intersects? e-a r-b)
                                   (and (list? h-b) (nanopass-set-intersects? w-a h-b)))))
                    (if dep?
                        (loop-b (cdr rem-b) (cons (cons (rule-name a) (rule-name b)) cur-edges))
                        (loop-b (cdr rem-b) cur-edges))))))))))

(define (nanopass-build-rule-dag rule-specs)
  (let* ((flat-specs (if (and (= (length rule-specs) 1) (list? (car rule-specs)))
                         (car rule-specs)
                         rule-specs))
         (descs (let loop ((rem flat-specs) (acc '()))
                  (if (null? rem)
                      (reverse acc)
                      (let ((d (nanopass-resolve-rule-descriptor (car rem))))
                        (if d
                            (loop (cdr rem) (cons d acc))
                            (loop (cdr rem) acc))))))
         (nodes (map rule-name descs))
         (rule-map (map (lambda (d) (cons (rule-name d) d)) descs)))
    (let* ((edges (nanopass-compute-rule-edges descs))
           (in-deg-map (map (lambda (n)
                              (cons n (length (filter (lambda (e) (eq? (cdr e) n)) edges))))
                            nodes))
           (out-deg-map (map (lambda (n)
                               (cons n (length (filter (lambda (e) (eq? (car e) n)) edges))))
                             nodes)))
      (nanopass-make-rule-dag nodes edges in-deg-map out-deg-map rule-map))))

;;; Topological sorting with level stratification (Kahn's algorithm)
(define (nanopass-rule-dag-stratify-levels dag)
  (let* ((nodes (rule-dag-nodes dag))
         (edges (rule-dag-edges dag))
         (in-degrees (map (lambda (entry) (cons (car entry) (cdr entry)))
                          (rule-dag-in-degrees dag))))
    (let loop ((rem-nodes nodes) (levels '()))
      (if (null? rem-nodes)
          (reverse levels)
          (let ((current-zero (filter (lambda (n)
                                        (let ((deg-entry (assq n in-degrees)))
                                          (and deg-entry (= (cdr deg-entry) 0))))
                                      rem-nodes)))
            (if (null? current-zero)
                ;; Cycle detected!
                #f
                (begin
                  (for-each (lambda (u)
                              (for-each (lambda (e)
                                          (if (eq? (car e) u)
                                              (let ((v-entry (assq (cdr e) in-degrees)))
                                                (if v-entry
                                                    (set-cdr! v-entry (- (cdr v-entry) 1))))))
                                        edges))
                            current-zero)
                  (let ((next-rem (filter (lambda (n) (not (memq n current-zero))) rem-nodes)))
                    (loop next-rem (cons current-zero levels))))))))))

(define (nanopass-rule-dag-topological-sort dag)
  (let ((levels (nanopass-rule-dag-stratify-levels dag)))
    (if (not levels)
        #f
        (let loop ((rem levels) (acc '()))
          (if (null? rem)
              (reverse acc)
              (loop (cdr rem) (append (reverse (car rem)) acc)))))))

;;; Strongly Connected Components (Tarjan's algorithm)
(define (nanopass-rule-dag-scc dag)
  (let* ((nodes (rule-dag-nodes dag))
         (edges (rule-dag-edges dag))
         (index-counter (cons 0 '()))
         (indices (cons '() '()))
         (lowlinks (cons '() '()))
         (stack (cons '() '()))
         (on-stack (cons '() '()))
         (sccs (cons '() '())))
    (letrec ((get-neighbors
              (lambda (u)
                (let loop ((rem edges) (acc '()))
                  (cond
                    ((null? rem) (reverse acc))
                    ((eq? (caar rem) u) (loop (cdr rem) (cons (cdar rem) acc)))
                    (else (loop (cdr rem) acc))))))
             (strongconnect
              (lambda (v)
                (let ((idx (car index-counter)))
                  (set-car! index-counter (+ idx 1))
                  (set-car! indices (cons (cons v idx) (car indices)))
                  (set-car! lowlinks (cons (cons v idx) (car lowlinks)))
                  (set-car! stack (cons v (car stack)))
                  (set-car! on-stack (cons v (car on-stack)))
                  (let loop ((neighbors (get-neighbors v)))
                    (if (not (null? neighbors))
                        (let ((w (car neighbors)))
                          (let ((w-idx (assq w (car indices))))
                            (cond
                              ((not w-idx)
                               (strongconnect w)
                               (let* ((v-low (cdr (assq v (car lowlinks))))
                                      (w-low (cdr (assq w (car lowlinks))))
                                      (new-low (if (< v-low w-low) v-low w-low)))
                                 (set-cdr! (assq v (car lowlinks)) new-low)))
                              ((memq w (car on-stack))
                               (let* ((v-low (cdr (assq v (car lowlinks))))
                                      (w-i (cdr w-idx))
                                      (new-low (if (< v-low w-i) v-low w-i)))
                                 (set-cdr! (assq v (car lowlinks)) new-low)))))
                          (loop (cdr neighbors)))))
                  (let ((v-idx (cdr (assq v (car indices))))
                        (v-low (cdr (assq v (car lowlinks)))))
                    (if (= v-low v-idx)
                        (let pop-loop ((comp '()))
                          (let ((top (car (car stack))))
                            (set-car! stack (cdr (car stack)))
                            (set-car! on-stack (let rm ((s (car on-stack)))
                                                 (cond ((null? s) '())
                                                       ((eq? (car s) top) (cdr s))
                                                       (else (cons (car s) (rm (cdr s)))))))
                            (let ((new-comp (cons top comp)))
                              (if (eq? top v)
                                  (set-car! sccs (cons (reverse new-comp) (car sccs)))
                                  (pop-loop new-comp)))))))))))
      (for-each (lambda (n)
                  (if (not (assq n (car indices)))
                      (strongconnect n)))
                nodes)
      (reverse (car sccs)))))

(define (nanopass-rule-dag-cycles dag)
  (let* ((edges (rule-dag-edges dag))
         (sccs (nanopass-rule-dag-scc dag)))
    (filter (lambda (comp)
              (or (> (length comp) 1)
                  (and (= (length comp) 1)
                       (let ((v (car comp)))
                         (let check-self ((rem edges))
                           (cond
                             ((null? rem) #f)
                             ((and (eq? (caar rem) v) (eq? (cdar rem) v)) #t)
                             (else (check-self (cdr rem)))))))))
            sccs)))

(define (nanopass-rule-dag-reachable? dag start target)
  (let ((edges (rule-dag-edges dag)))
    (let loop ((visited '()) (worklist (list start)))
      (cond
        ((null? worklist) #f)
        ((eq? (car worklist) target) #t)
        ((memq (car worklist) visited)
         (loop visited (cdr worklist)))
        (else
         (let* ((curr (car worklist))
                (succs (let find-succs ((rem edges) (acc '()))
                         (cond
                           ((null? rem) acc)
                           ((eq? (caar rem) curr)
                            (find-succs (cdr rem) (cons (cdar rem) acc)))
                           (else (find-succs (cdr rem) acc))))))
           (loop (cons curr visited) (append (cdr worklist) succs))))))))

(define (nanopass-rule-dag-independent-pair? dag u v)
  (and (not (eq? u v))
       (not (nanopass-rule-dag-reachable? dag u v))
       (not (nanopass-rule-dag-reachable? dag v u))))

(define (nanopass-rule-dag-antichains dag)
  (let ((levels (nanopass-rule-dag-stratify-levels dag)))
    (if levels
        levels
        (map list (rule-dag-nodes dag)))))


(define (lir-inst-defines-reg? inst reg)
  (lir-op-defines-reg? inst reg lir-reg-aliases? lir-inline-asm-defines-reg? (current-target-arch)))

(define (lir-inst-memory-barrier? inst)
  (lir-op-memory-barrier? inst lir-inline-asm-memory-barrier?))

(define (lir-inst-may-alias-stack-slot? inst off)
  (and (pair? inst)
       (case (car inst)
         ((%store %store-byte)
          (if (and (pair? (cdr inst)) (pair? (cddr inst)))
              (let ((base (cadr inst))
                    (soff (caddr inst)))
                (or (not (or (eq? base '%sp) (eq? base '%rsp)))
                    (not (integer? soff))
                    (not (integer? off))
                    (< (abs (- soff off)) 8)))
              #t))
         ((%store-typed)
          (if (and (pair? (cdr inst)) (pair? (cddr inst)) (pair? (cdddr inst)))
              (let ((base (caddr inst))
                    (soff (cadddr inst)))
                (or (not (or (eq? base '%sp) (eq? base '%rsp)))
                    (not (integer? soff))
                    (not (integer? off))
                    (< (abs (- soff off)) 8)))
              #t))
         ((%inline-asm)
          (let* ((parsed (inline-asm-extract-clauses inst))
                 (outs (cadr parsed)))
            (let oloop ((os outs))
              (if (null? os)
                  #f
                  (let* ((no (inline-asm-normalize-out-entry (car os)))
                         (dst (and no (cadr no))))
                    (if (or (and (pair? dst) (eq? (car dst) '%mem))
                            (and (pair? dst) (eq? (car dst) '%stack)
                                 (or (not (integer? (cadr dst)))
                                     (not (integer? off))
                                     (< (abs (- (cadr dst) off)) 8))))
                        #t
                        (oloop (cdr os))))))))
         ((%box-flonum %managed-write-barrier %managed-region-mark %managed-region-rewind %atomic-cas!
           %c-atomic-load %c-atomic-store %c-atomic-xchg
           %c-atomic-cmpxchg %c-atomic-fetch-op %c-alloca %c-sp-adjust)
          #t)
         (else #f))))


(define (lir-skip-to-next-label insts)
  (cond
    ((null? insts) '())
    ((lir-label-inst? (car insts)) insts)
    (else (lir-skip-to-next-label (cdr insts)))))

;;; Distance-independent Store-Reload Forwarding across instructions in basic block
(define (lir-dag-try-forward-store off src rest)
  (let loop ((cur rest)
             (prefix '()))
    (cond
      ((null? cur) #f)
      (else
       (let* ((inst (car cur))
              (tail (cdr cur)))
         (cond
           ;; 1. Block terminator: stop scanning
           ((lir-inst-terminates-block? inst)
            #f)

           ;; 2. Memory barrier: stop scanning
           ((lir-inst-memory-barrier? inst)
            #f)

           ;; 3. Memory store / alias check (includes %store, %store-byte, %store-typed):
           ((lir-inst-may-alias-stack-slot? inst off)
            #f)

           ;; 4. Load from matching stack slot (%load dst %rsp off)
           ;; Safely replace %load with (%mov dst src).
           ;; If dst == src, rule-lir-self-mov-elim will eliminate it monotonically.
           ((and (pair? inst)
                 (eq? (car inst) '%load)
                 (= (length inst) 4)
                 (or (eq? (caddr inst) '%sp) (eq? (caddr inst) '%rsp))
                 (equal? (cadddr inst) off))
            (let ((dst (cadr inst)))
              (append (reverse prefix) (cons (list '%mov dst src) tail))))

           ;; 5. Did inst clobber src register? Stop scanning
           ((lir-inst-defines-reg? inst src)
            #f)

           ;; 6. General instruction not defining src or aliasing off: continue scanning
           (else
            (loop tail (cons inst prefix)))))))))

;;; Extract registers/stack slots used by instruction
(define (lir-inst-extract-uses inst)
  (if (not (pair? inst))
      '()
      (case (car inst)
        ((%store %store-byte)
         (let ((base (cadr inst)) (val (cadddr inst)))
           (cond
             ((and (or (eq? base '%sp) (eq? base '%rsp)) (lir-peephole-reg? val)) (list val))
             ((lir-peephole-reg? base) (if (lir-peephole-reg? val) (list base val) (list base)))
             (else (if (lir-peephole-reg? val) (list val) '())))))
        ((%store-typed)
         (let ((base (caddr inst)) (val (car (cddddr inst))))
           (cond
             ((and (or (eq? base '%sp) (eq? base '%rsp)) (lir-peephole-reg? val)) (list val))
             ((lir-peephole-reg? base) (if (lir-peephole-reg? val) (list base val) (list base)))
             (else (if (lir-peephole-reg? val) (list val) '())))))
        ((%load %load-byte-zx)
         (let ((base (caddr inst)) (off (cadddr inst)))
           (if (or (eq? base '%sp) (eq? base '%rsp))
               (list (list 'stack off))
               (if (lir-peephole-reg? base) (list base) '()))))
        ((%load-typed)
         (let ((base (cadddr inst)) (off (car (cddddr inst))))
           (if (or (eq? base '%sp) (eq? base '%rsp))
               (list (list 'stack off))
               (if (lir-peephole-reg? base) (list base) '()))))
        ((%mov %fmov %sitofp %uitofp %fptosi %fptoui %bitcast-f64-to-i64 %bitcast-i64-to-f64 %unbox-flonum)
         (let ((src (caddr inst)))
           (if (lir-peephole-reg? src) (list src) '())))
        ((%fneg %fpext %fptrunc %trunc %zext %sext)
         (let ((src (cadddr inst)))
           (if (lir-peephole-reg? src) (list src) '())))
        ((%add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor %shl %sar
          %fadd %fsub %fmul %fdiv)
         (let ((dst (cadr inst)) (src (caddr inst)))
           (cond
             ((and (lir-peephole-reg? dst) (lir-peephole-reg? src)) (list dst src))
             ((lir-peephole-reg? dst) (list dst))
             ((lir-peephole-reg? src) (list src))
             (else '()))))
        ((%shr)
         (if (= (length inst) 4)
             (let ((src (caddr inst)) (cnt (cadddr inst)))
               (cond
                 ((and (lir-peephole-reg? src) (lir-peephole-reg? cnt)) (list src cnt))
                 ((lir-peephole-reg? src) (list src))
                 ((lir-peephole-reg? cnt) (list cnt))
                 (else '())))
             (let ((dst (cadr inst)) (cnt (caddr inst)))
               (cond
                 ((and (lir-peephole-reg? dst) (lir-peephole-reg? cnt)) (list dst cnt))
                 ((lir-peephole-reg? dst) (list dst))
                 ((lir-peephole-reg? cnt) (list cnt))
                 (else '())))))
        ((%cmp %raw-cmp %fcmp)
         (let ((op1 (cadr inst)) (op2 (caddr inst)))
           (cond
             ((and (lir-peephole-reg? op1) (lir-peephole-reg? op2)) (list op1 op2))
             ((lir-peephole-reg? op1) (list op1))
             ((lir-peephole-reg? op2) (list op2))
             (else '()))))
        ((%fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge)
         (let ((op1 (caddr inst)) (op2 (cadddr inst)))
           (cond
             ((and (lir-peephole-reg? op1) (lir-peephole-reg? op2)) (list op1 op2))
             ((lir-peephole-reg? op1) (list op1))
             ((lir-peephole-reg? op2) (list op2))
             (else '()))))
        ((%inline-asm)
         (let* ((parsed (inline-asm-extract-clauses inst))
                (ins (caddr parsed)))
           (let loop ((is ins) (acc '()))
             (if (null? is)
                 (reverse acc)
                 (let* ((ni (inline-asm-normalize-in-entry (car is)))
                        (src (and ni (cadr ni))))
                   (cond
                     ((not ni) (loop (cdr is) acc))
                     ((lir-peephole-reg? src) (loop (cdr is) (cons src acc)))
                     ((and (pair? src) (eq? (car src) '%stack)) (loop (cdr is) (cons (list 'stack (cadr src)) acc)))
                     (else (loop (cdr is) acc))))))))
        (else '()))))

;;; Extract registers/stack slots defined by instruction
(define (lir-inst-extract-defs inst)
  (if (not (pair? inst))
      '()
      (case (car inst)
        ((%store %store-byte)
         (let ((base (cadr inst)) (off (caddr inst)))
           (if (or (eq? base '%sp) (eq? base '%rsp))
               (list (list 'stack off))
               '())))
        ((%store-typed)
         (let ((base (caddr inst)) (off (cadddr inst)))
           (if (or (eq? base '%sp) (eq? base '%rsp))
               (list (list 'stack off))
               '())))
        ((%load %load-byte-zx %pop %code-ref %str-ref %global-ref %global-addr %not %set-boolean %alloc %alloc-stack
          %setb %setbe %seta %setae %fmov %sitofp %uitofp %fptosi %fptoui %bitcast-f64-to-i64 %bitcast-i64-to-f64
          %fcmp-oeq %fcmp-une %fcmp-olt %fcmp-ole %fcmp-ogt %fcmp-oge
          %unbox-flonum %fadd %fsub %fmul %fdiv %managed-alloc %managed-alloc-stack)
         (if (lir-peephole-reg? (cadr inst)) (list (cadr inst)) '()))
        ((%load-typed %fneg %fpext %fptrunc %trunc %zext %sext)
         (if (lir-peephole-reg? (caddr inst)) (list (caddr inst)) '()))
        ((%add-overflow %sub-overflow %mul-overflow)
         (list (cadr inst) (caddr inst)))
        ((%udiv %urem)
         (if (= (length inst) 4)
             (list (cadr inst))
             '(%ret %arg2 %rax %rdx)))
        ((%mov)
         (let ((dst (cadr inst)))
           (if (symbol? dst)
               (list dst)
               (if (and (pair? dst) (eq? (car dst) '%stack))
                   (list (list 'stack (cadr dst)))
                   '()))))
        ((%add %raw-add %sub %raw-sub %imul %raw-mul %bit-and %bit-or %bit-xor %shl %shr %sar %neg %inc)
         (list (cadr inst)))
        ((%inline-asm)
         (let* ((parsed (inline-asm-extract-clauses inst))
                (outs (cadr parsed)))
           (let loop ((os outs) (acc '()))
             (if (null? os)
                 (reverse acc)
                 (let* ((no (inline-asm-normalize-out-entry (car os)))
                        (dst (and no (cadr no))))
                   (cond
                     ((not no) (loop (cdr os) acc))
                     ((symbol? dst) (loop (cdr os) (cons dst acc)))
                     ((and (pair? dst) (eq? (car dst) '%stack)) (loop (cdr os) (cons (list 'stack (cadr dst)) acc)))
                     (else (loop (cdr os) acc))))))))
        (else '()))))

;;; Build basic block data dependency DAG: (list 'lir-data-dag insts raw-edges waw-edges)
(define (lir-build-block-data-dag insts)
  (let loop ((cur insts)
             (idx 0)
             (reg-producers '())   ; ((reg . idx) ...)
             (stack-producers '()) ; ((off . idx) ...)
             (raw-edges '())       ; ((producer-idx . consumer-idx) ...)
             (waw-edges '()))      ; ((earlier-idx . later-idx) ...)
    (if (null? cur)
        (list 'lir-data-dag insts (reverse raw-edges) (reverse waw-edges))
        (let* ((inst (car cur))
               (tail (cdr cur)))
          (cond
            ((lir-inst-terminates-block? inst)
             (list 'lir-data-dag insts (reverse raw-edges) (reverse waw-edges)))
            ((lir-inst-memory-barrier? inst)
             (loop tail (+ idx 1) '() '() raw-edges waw-edges))
            (else
             (let* ((uses (lir-inst-extract-uses inst))
                    (defs (lir-inst-extract-defs inst))
                    (new-raw
                     (let u-loop ((us uses) (edges raw-edges))
                       (if (null? us)
                           edges
                           (let* ((u (car us))
                                  (prod (if (pair? u)
                                            (assoc (cadr u) stack-producers)
                                            (assoc u reg-producers))))
                             (if prod
                                 (u-loop (cdr us) (cons (cons (cdr prod) idx) edges))
                                 (u-loop (cdr us) edges))))))
                    (new-waw
                     (let d-loop ((ds defs) (edges waw-edges))
                       (if (null? ds)
                           edges
                           (let* ((d (car ds))
                                  (prod (if (pair? d)
                                            (assoc (cadr d) stack-producers)
                                            (assoc d reg-producers))))
                             (if prod
                                 (d-loop (cdr ds) (cons (cons (cdr prod) idx) edges))
                                 (d-loop (cdr ds) edges))))))
                    (new-reg-prods
                     (let r-up ((ds defs) (prods reg-producers))
                       (if (null? ds)
                           prods
                           (let ((d (car ds)))
                             (if (symbol? d)
                                 (r-up (cdr ds) (cons (cons d idx) (filter (lambda (p) (not (equal? (car p) d))) prods)))
                                 (r-up (cdr ds) prods))))))
                    (new-stack-prods
                     (let s-up ((ds defs) (prods stack-producers))
                       (if (null? ds)
                           prods
                           (let ((d (car ds)))
                             (if (and (pair? d) (eq? (car d) 'stack))
                                 (s-up (cdr ds) (cons (cons (cadr d) idx) (filter (lambda (p) (not (equal? (car p) (cadr d)))) prods)))
                                 (s-up (cdr ds) prods)))))))
               (loop tail (+ idx 1) new-reg-prods new-stack-prods new-raw new-waw))))))))

(define (lir-data-dag-insts dag) (cadr dag))
(define (lir-data-dag-raw-edges dag) (caddr dag))
(define (lir-data-dag-waw-edges dag) (cadddr dag))

;;; -----------------------------------------------------------------------
;;; Part 17: Pass-Level Analysis Contracts & Cache Registry Hooks (Issue #840)
;;; -----------------------------------------------------------------------

(define *pass-analysis-contracts* (cons '() '()))
(define *pass-proc-analysis-contracts* (cons '() '()))
(define *nanopass-pre-pass-analysis-hook* (cons #f '()))
(define *nanopass-post-pass-analysis-hook* (cons #f '()))

(define (normalize-analysis-spec-list spec)
  (cond
    ((or (not spec) (null? spec)) '())
    ((eq? spec 'all) '(all))
    ((and (pair? spec) (eq? (car spec) 'quote) (pair? (cdr spec)))
     (normalize-analysis-spec-list (cadr spec)))
    ((and (list? spec) (= (length spec) 1) (list? (car spec)))
     (car spec))
    ((list? spec) spec)
    (else (list spec))))

(define (alist-upsert-eq alist key val)
  (let loop ((rem alist) (acc '()) (found? #f))
    (cond
      ((null? rem)
       (let ((rev (reverse acc)))
         (if found? rev (cons (cons key val) rev))))
      ((eq? (caar rem) key)
       (loop (cdr rem) (cons (cons key val) acc) #t))
      (else
       (loop (cdr rem) (cons (car rem) acc) found?)))))

(define (register-pass-analysis-contract! pass-id requires preserves invalidates)
  (let* ((req-list (normalize-analysis-spec-list requires))
         (pres-list (if preserves (normalize-analysis-spec-list preserves) #f))
         (inv-list (normalize-analysis-spec-list invalidates))
         (contract (list pass-id req-list pres-list inv-list)))
    (set-car! *pass-analysis-contracts*
              (alist-upsert-eq (car *pass-analysis-contracts*) pass-id contract))
    contract))

(define (register-pass-proc-analysis-contract! proc pass-id requires preserves invalidates)
  (let ((contract (register-pass-analysis-contract! pass-id requires preserves invalidates)))
    (if (procedure? proc)
        (set-car! *pass-proc-analysis-contracts*
                  (alist-upsert-eq (car *pass-proc-analysis-contracts*) proc contract)))
    contract))

(define (lookup-pass-analysis-contract key)
  (cond
    ((symbol? key)
     (let ((e (assq key (car *pass-analysis-contracts*))))
       (if e (cdr e) #f)))
    ((procedure? key)
     (let ((e (assq key (car *pass-proc-analysis-contracts*))))
       (if e (cdr e) #f)))
    (else #f)))

(define (reset-pass-analysis-contracts!)
  (set-car! *pass-analysis-contracts* '())
  (set-car! *pass-proc-analysis-contracts* '()))

(define (nanopass-invoke-pre-pass-analysis! pass-id ir)
  (let ((hook (car *nanopass-pre-pass-analysis-hook*)))
    (if (and (not (nanopass-in-pipeline-runner?))
             (procedure? hook))
        (hook pass-id ir)
        #f)))

(define (nanopass-invoke-post-pass-analysis! pass-id in-ir out-ir)
  (let ((hook (car *nanopass-post-pass-analysis-hook*)))
    (if (and (not (nanopass-in-pipeline-runner?))
             (procedure? hook))
        (hook pass-id in-ir out-ir)
        #f)))

;;; -----------------------------------------------------------------------
;;; Fused Attopass Suite Runtime (Single-Walk O(N) Multi-Rule Dispatch)
;;; Conforms to DSN-33-12 & Issue #993
;;; -----------------------------------------------------------------------
;;; Vector layout: #(fused-attopass-suite name buckets-256 wildcard-procs rule-names)

(define *attopass-visit-counter* (cons 0 '()))

(define (attopass-reset-visit-counter!)
  (set-car! *attopass-visit-counter* 0))

(define (attopass-visit-counter)
  (car *attopass-visit-counter*))

(define (%attopass-sym-bucket sym)
  (modulo (symbol->hash-idx sym) 256))

(define (make-fused-attopass-suite name rule-specs)
  (let ((buckets (make-vector 256))
        (wildcards-box (cons '() '()))
        (resolved-names-box (cons '() '())))
    (let init-loop ((i 0))
      (if (< i 256)
          (begin
            (vector-set! buckets i '())
            (init-loop (+ i 1)))))
    (let rloop ((rs rule-specs))
      (if (not (null? rs))
          (let* ((item (car rs))
                 (desc (nanopass-lookup-rule-opt item)))
            (if desc
                (let ((rname (rule-name desc))
                      (tags (rule-head-tags desc))
                      (proc (rule-proc desc)))
                  (set-car! resolved-names-box (cons rname (car resolved-names-box)))
                  (if (or (eq? tags '*) (not (pair? tags)))
                      (set-car! wildcards-box (cons proc (car wildcards-box)))
                      (let tloop ((ts tags))
                        (if (not (null? ts))
                            (let* ((tag (car ts))
                                   (bidx (%attopass-sym-bucket tag))
                                   (cur (vector-ref buckets bidx))
                                   (existing (assq tag cur)))
                              (if existing
                                  (set-cdr! existing (cons proc (cdr existing)))
                                  (vector-set! buckets bidx (cons (list tag proc) cur)))
                              (tloop (cdr ts))))))))
            (rloop (cdr rs)))))
    (let rev-b ((i 0))
      (if (< i 256)
          (let ((b (vector-ref buckets i)))
            (if (pair? b)
                (vector-set! buckets i
                             (map (lambda (entry) (cons (car entry) (reverse (cdr entry)))) b)))
            (rev-b (+ i 1)))))
    (let ((suite (make-vector 5)))
      (vector-set! suite 0 'fused-attopass-suite)
      (vector-set! suite 1 name)
      (vector-set! suite 2 buckets)
      (vector-set! suite 3 (reverse (car wildcards-box)))
      (vector-set! suite 4 (reverse (car resolved-names-box)))
      suite)))

(define (fused-attopass-suite? x)
  (and (vector? x) (= (vector-length x) 5) (eq? (vector-ref x 0) 'fused-attopass-suite)))

(define (fused-attopass-suite-name s) (vector-ref s 1))
(define (fused-attopass-suite-rules s) (vector-ref s 4))

(define (%attopass-run-proc-list procs node)
  (let loop ((ps procs) (ok? #t))
    (if (null? ps)
        ok?
        (let ((r ((car ps) node)))
          (loop (cdr ps) (and ok? (if r #t #f)))))))

(define (fused-attopass-suite-check-node suite node)
  (if (not (pair? node))
      #t
      (let* ((head (car node))
             (wildcards (vector-ref suite 3))
             (buckets (vector-ref suite 2))
             (tag-entry (if (symbol? head)
                            (assq head (vector-ref buckets (%attopass-sym-bucket head)))
                            #f))
             (tag-procs (if tag-entry (cdr tag-entry) '()))
             (ok-tag (%attopass-run-proc-list tag-procs node))
             (ok-wild (%attopass-run-proc-list wildcards node)))
        (and ok-tag ok-wild))))

(define (run-fused-attopass-suite suite ast)
  (let walk ((node ast) (ok? #t))
    (cond
      ((not (pair? node)) ok?)
      ((eq? (car node) 'quote) ok?)
      (else
       (set-car! *attopass-visit-counter* (+ (car *attopass-visit-counter*) 1))
       (let* ((node-ok? (fused-attopass-suite-check-node suite node))
              (head-ok? (if (pair? (car node))
                            (walk (car node) (and ok? node-ok?))
                            (and ok? node-ok?))))
         (let child-loop ((cs (cdr node)) (acc-ok? head-ok?))
           (if (null? cs)
               acc-ok?
               (if (pair? cs)
                   (child-loop (cdr cs) (walk (car cs) acc-ok?))
                   acc-ok?))))))))

;;; =======================================================================
;;; Engineering Third Futamura Projection: LIR/ASM Picopass Registry & CFG
;;; Block-Window Synthesis Combinator (Issue #1396 / DSN-33-21 §2.3)
;;; Excluded from slim browser Wasm builds (+0 B Wasm delta).
;;; =======================================================================

(define *nanopass-cfg-block-limit* 4096)
(define *nanopass-lir-valid-targets* '(lir mir-ssa x86-64 aarch64))
(define *nanopass-lir-rules* (cons '() '()))

(define (nanopass-lir-valid-target? tgt)
  (if (and (symbol? tgt) (memq tgt *nanopass-lir-valid-targets*)) #t #f))

(define (nanopass-clear-lir-rules!)
  (set-car! *nanopass-lir-rules* '()))

;; Record: (lir-picopass-desc name target flags-guard liveness-guard c99-only axiom-spec rule-desc)
(define (nanopass-make-lir-rule-descriptor name target flags-guard liveness-guard c99-only axiom-spec rule-desc)
  (list 'lir-picopass-desc name target flags-guard liveness-guard c99-only axiom-spec rule-desc))

(define (nanopass-lir-rule-descriptor? obj)
  (and (pair? obj) (eq? (car obj) 'lir-picopass-desc)))

(define (nanopass-lir-rule-name d) (list-ref d 1))
(define (nanopass-lir-rule-target d) (list-ref d 2))
(define (nanopass-lir-rule-flags-guard d) (list-ref d 3))
(define (nanopass-lir-rule-liveness-guard d) (list-ref d 4))
(define (nanopass-lir-rule-c99-only d) (list-ref d 5))
(define (nanopass-lir-rule-axiom-spec d) (list-ref d 6))
(define (nanopass-lir-rule-base-desc d) (list-ref d 7))

(define (nanopass-register-lir-rule! desc)
  (if (not (nanopass-lir-rule-descriptor? desc))
      (error "nanopass-register-lir-rule!: invalid descriptor" desc)
      (let* ((name (nanopass-lir-rule-name desc))
             (tgt (nanopass-lir-rule-target desc)))
        (if (not (nanopass-lir-valid-target? tgt))
            (error "LIR-PICO-001: Invalid :target in define-lir-picopass (expected lir|mir-ssa|x86-64|aarch64, CWE-20)" tgt))
        (let ((filtered
               (let loop ((xs (car *nanopass-lir-rules*)) (acc '()))
                 (if (null? xs)
                     (reverse acc)
                     (if (eq? (caar xs) name)
                         (loop (cdr xs) acc)
                         (loop (cdr xs) (cons (car xs) acc)))))))
          (set-car! *nanopass-lir-rules* (cons (cons name desc) filtered))
          name))))

(define (nanopass-list-lir-rules)
  (let loop ((xs (car *nanopass-lir-rules*)) (acc '()))
    (if (null? xs)
        acc
        (loop (cdr xs) (cons (cdar xs) acc)))))

(define (nanopass-lookup-lir-rule name)
  (let ((e (assq name (car *nanopass-lir-rules*))))
    (if e (cdr e) #f)))

(define (nanopass-filter-lir-rules-by-target tgt)
  (if (not (nanopass-lir-valid-target? tgt))
      (error "LIR-PICO-001: Invalid target filter (expected lir|mir-ssa|x86-64|aarch64, CWE-20)" tgt))
  (let loop ((xs (nanopass-list-lir-rules)) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((d (car xs)))
          (if (eq? (nanopass-lir-rule-target d) tgt)
              (loop (cdr xs) (cons d acc))
              (loop (cdr xs) acc))))))

(define (nanopass-export-lir-rules-for-axiom)
  (let loop ((xs (nanopass-list-lir-rules)) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let* ((d (car xs))
               (spec (nanopass-lir-rule-axiom-spec d)))
          (if spec
              (loop (cdr xs) (cons (cons (nanopass-lir-rule-name d) spec) acc))
              (loop (cdr xs) acc))))))

;;; Bounded CFG basic-block window fixpoint driver (L_mir_ssa %block lists)
;;; Preserves block label and optional (params ...) header; eq?-shares unchanged blocks.
(define (nanopass-cfg-block-window-fixpoint try-match-proc blocks)
  (if (not (pair? blocks))
      blocks
      (let loop ((bs blocks) (rev '()) (changed? #f) (fuel *nanopass-cfg-block-limit*))
        (cond
          ((null? bs)
           (if changed? (reverse rev) blocks))
          ((<= fuel 0)
           (if changed? (append (reverse rev) bs) blocks))
          (else
           (let ((blk (car bs)))
             (if (and (pair? blk) (eq? (car blk) '%block) (pair? (cdr blk)))
                 (let* ((lbl (cadr blk))
                        (after-lbl (cddr blk))
                        (has-params? (and (pair? after-lbl)
                                          (list? (car after-lbl))
                                          (or (null? (car after-lbl))
                                              (not (and (pair? (car after-lbl))
                                                        (symbol? (caar after-lbl))
                                                        (let ((h (caar after-lbl)))
                                                          (let ((s (symbol->raw-name h)))
                                                            (and (> (string-length s) 0)
                                                                 (char=? (string-ref s 0) #\%)))))))))
                        (params-hdr (if has-params? (car after-lbl) #f))
                        (insts (if has-params? (cdr after-lbl) after-lbl))
                        (opt-insts (nanopass-sliding-window-fixpoint try-match-proc insts)))
                   (if (eq? opt-insts insts)
                       (loop (cdr bs) (cons blk rev) changed? (- fuel 1))
                       (let ((new-blk (if has-params?
                                          (cons '%block (cons lbl (cons params-hdr opt-insts)))
                                          (cons '%block (cons lbl opt-insts)))))
                         (loop (cdr bs) (cons new-blk rev) #t (- fuel 1)))))
                 (loop (cdr bs) (cons blk rev) changed? (- fuel 1)))))))))

(define (%nanopass-cfg-block-list? xs)
  (and (pair? xs) (pair? (car xs)) (eq? (caar xs) '%block)))

(define (nanopass-wrap-cfg-rules-input opt-proc ir)
  (let ((tx-body
         (lambda (body-cl)
           (if (and (pair? body-cl) (eq? (car body-cl) 'body))
               (let ((bs (cdr body-cl)))
                 (if (%nanopass-cfg-block-list? bs)
                     (let ((nbs (opt-proc bs)))
                       (if (eq? nbs bs) body-cl (cons 'body nbs)))
                     (let ((nbs (nanopass-sliding-window-fixpoint (lambda (xs) #f) bs)))
                       body-cl)))
               body-cl))))
    (cond
      ((%nanopass-cfg-block-list? ir)
       (opt-proc ir))
      ((and (pair? ir) (memq (car ir) '(%lir-function %lir-main)))
       (let* ((rest (cdr ir))
              (new-rest
               (let loop ((xs rest) (rev '()) (changed? #f))
                 (if (null? xs)
                     (if changed? (reverse rev) rest)
                     (let* ((cl (car xs))
                            (ncl (if (and (pair? cl) (eq? (car cl) 'body))
                                     (let ((bs (cdr cl)))
                                       (if (%nanopass-cfg-block-list? bs)
                                           (let ((nbs (opt-proc bs)))
                                             (if (eq? nbs bs) cl (cons 'body nbs)))
                                           cl))
                                     cl)))
                       (loop (cdr xs) (cons ncl rev) (or changed? (not (eq? ncl cl)))))))))
         (if (eq? new-rest rest) ir (cons (car ir) new-rest))))
      ((and (pair? ir) (eq? (car ir) '%lir-program))
       (let* ((rest (cdr ir))
              (new-rest
               (let loop ((xs rest) (rev '()) (changed? #f))
                 (if (null? xs)
                     (if changed? (reverse rev) rest)
                     (let* ((cl (car xs))
                            (ncl (cond
                                   ((and (pair? cl) (eq? (car cl) '%lir-functions))
                                    (let floop ((fs (cdr cl)) (frev '()) (fchg? #f))
                                      (if (null? fs)
                                          (if fchg? (cons '%lir-functions (reverse frev)) cl)
                                          (let* ((f (car fs))
                                                 (nf (nanopass-wrap-cfg-rules-input opt-proc f)))
                                            (floop (cdr fs) (cons nf frev) (or fchg? (not (eq? nf f))))))))
                                   ((and (pair? cl) (eq? (car cl) '%lir-main))
                                    (nanopass-wrap-cfg-rules-input opt-proc cl))
                                   (else cl))))
                       (loop (cdr xs) (cons ncl rev) (or changed? (not (eq? ncl cl)))))))))
         (if (eq? new-rest rest) ir (cons '%lir-program new-rest))))
      (else
       (let ((_unused tx-body)) ir)))))





