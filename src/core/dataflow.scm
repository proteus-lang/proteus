;;; =======================================================================
;;; Proteus Compiler: Generic Dataflow Analysis Framework & Lattice Engine
;;; Conforms to DSN-33 Architecture Specification & Issue #599
;;; Based on Monotone Framework (Kam & Ullman 1977, Kildall 1973)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; Part 1: Set Operations & Equality Helpers
;;; -----------------------------------------------------------------------

(define (dataflow-set-equal? s1 s2)
  (and (= (length s1) (length s2))
       (dataflow-set-subset? s1 s2)))

(define (dataflow-set-subset? s1 s2)
  (cond
    ((null? s1) #t)
    ((memq (car s1) s2)
     (dataflow-set-subset? (cdr s1) s2))
    (else #f)))

(define (dataflow-set-intersect s1 s2)
  (cond
    ((null? s1) '())
    ((null? s2) '())
    ((memq (car s1) s2)
     (cons (car s1) (dataflow-set-intersect (cdr s1) s2)))
    (else
     (dataflow-set-intersect (cdr s1) s2))))

;;; -----------------------------------------------------------------------
;;; Part 2: Semi-Lattice Record & Built-in Lattices
;;; -----------------------------------------------------------------------

;;; Lattice record:
;;;   (list 'lattice name bottom top leq? join meet)
(define (make-lattice name bottom top leq? join meet)
  (list 'lattice name bottom top leq? join meet))

(define (lattice? obj)
  (and (pair? obj) (eq? (car obj) 'lattice)))

(define (lattice-name l) (cadr l))
(define (lattice-bottom l) (caddr l))
(define (lattice-top l) (cadddr l))
(define (lattice-leq? l a b) ((car (cddddr l)) a b))
(define (lattice-join l a b) ((cadr (cddddr l)) a b))
(define (lattice-meet l a b) ((caddr (cddddr l)) a b))

;;; Built-in Sentinel symbols
(define *df-bottom* '*df-bottom*)
(define *df-top* '*df-top*)

(define (df-bottom? x) (eq? x *df-bottom*))
(define (df-top? x) (eq? x *df-top*))

;;; 2.1 Boolean Lattice
;;; Bottom = #f, Top = #t
;;; #f <= #f, #f <= #t, #t <= #t
;;; Join = or, Meet = and
(define (make-boolean-lattice name)
  (make-lattice
   name
   #f
   #t
   (lambda (a b)
     (if a (and b #t) #t))
   (lambda (a b)
     (or a b))
   (lambda (a b)
     (and a b))))

;;; 2.2 Flat Lattice (Constants / Single values)
;;; Elements: *df-bottom*, constants c, *df-top*
;;; *df-bottom* <= c <= *df-top*
;;; If c1 != c2, c1 join c2 = *df-top*
(define (make-flat-lattice name eq-fn)
  (make-lattice
   name
   *df-bottom*
   *df-top*
   (lambda (a b)
     (cond
       ((eq? a *df-bottom*) #t)
       ((eq? b *df-top*) #t)
       ((and (not (eq? a *df-top*)) (not (eq? b *df-bottom*)))
        (eq-fn a b))
       (else #f)))
   (lambda (a b)
     (cond
       ((eq? a *df-bottom*) b)
       ((eq? b *df-bottom*) a)
       ((or (eq? a *df-top*) (eq? b *df-top*)) *df-top*)
       ((eq-fn a b) a)
       (else *df-top*)))
   (lambda (a b)
     (cond
       ((eq? a *df-top*) b)
       ((eq? b *df-top*) a)
       ((or (eq? a *df-bottom*) (eq? b *df-bottom*)) *df-bottom*)
       ((eq-fn a b) a)
       (else *df-bottom*)))))

;;; 2.3 Powerset Lattice (Set of symbols / expressions)
;;; Bottom = '(), Top = universe-or-top
;;; Join = set-union, Meet = dataflow-set-intersect
;;; Order: a <= b iff a subseteq b
(define (make-powerset-lattice name universe)
  (make-lattice
   name
   '()
   (if universe universe *df-top*)
   (lambda (a b)
     (cond
       ((eq? b *df-top*) #t)
       ((eq? a *df-top*) (eq? b *df-top*))
       (else (dataflow-set-subset? a b))))
   (lambda (a b)
     (cond
       ((eq? a *df-top*) *df-top*)
       ((eq? b *df-top*) *df-top*)
       (else (set-union a b))))
   (lambda (a b)
     (cond
       ((eq? a *df-top*) b)
       ((eq? b *df-top*) a)
       (else (dataflow-set-intersect a b))))))

;;; 2.4 Map / Environment Lattice (Var -> Value Lattice)
;;; Represents mappings from symbols to elements of an inner lattice.
;;; An environment is an alist: ((var . val) ...)
;;; Unbound variable is treated as (lattice-bottom val-lat).
(define (make-map-lattice name val-lat)
  (let* ((v-bot (lattice-bottom val-lat))
         (lookup-val (lambda (env k)
                       (let ((entry (assq k env)))
                         (if entry (cdr entry) v-bot)))))
    (make-lattice
     name
     '()
     *df-top*
     ;; leq? env1 env2
     (lambda (env1 env2)
       (cond
         ((eq? env2 *df-top*) #t)
         ((eq? env1 *df-top*) (eq? env2 *df-top*))
         (else
          (let loop ((entries env1))
            (if (null? entries)
                #t
                (let* ((k (caar entries))
                       (v1 (cdar entries))
                       (v2 (lookup-val env2 k)))
                  (if (lattice-leq? val-lat v1 v2)
                      (loop (cdr entries))
                      #f)))))))
     ;; join env1 env2
     (lambda (env1 env2)
       (cond
         ((eq? env1 *df-top*) *df-top*)
         ((eq? env2 *df-top*) *df-top*)
         (else
          (let* ((all-keys (set-union (map car* env1) (map car* env2))))
            (let loop ((keys all-keys) (acc '()))
              (if (null? keys)
                  acc
                  (let* ((k (car keys))
                         (v1 (lookup-val env1 k))
                         (v2 (lookup-val env2 k))
                         (v-joined (lattice-join val-lat v1 v2)))
                    ;; If joined value is bottom, omit from map for compactness
                    (if (lattice-leq? val-lat v-joined v-bot)
                        (loop (cdr keys) acc)
                        (loop (cdr keys) (cons (cons k v-joined) acc))))))))))
     ;; meet env1 env2
     (lambda (env1 env2)
       (cond
         ((eq? env1 *df-top*) env2)
         ((eq? env2 *df-top*) env1)
         (else
          (let* ((all-keys (set-union (map car* env1) (map car* env2))))
            (let loop ((keys all-keys) (acc '()))
              (if (null? keys)
                  acc
                  (let* ((k (car keys))
                         (v1 (lookup-val env1 k))
                         (v2 (lookup-val env2 k))
                         (v-met (lattice-meet val-lat v1 v2)))
                    (if (lattice-leq? val-lat v-met v-bot)
                        (loop (cdr keys) acc)
                        (loop (cdr keys) (cons (cons k v-met) acc)))))))))))))

;;; 2.5 Product Lattice (Tuple of two lattices)
(define (make-product-lattice name lat1 lat2)
  (make-lattice
   name
   (cons (lattice-bottom lat1) (lattice-bottom lat2))
   (cons (lattice-top lat1) (lattice-top lat2))
   (lambda (p1 p2)
     (and (lattice-leq? lat1 (car p1) (car p2))
          (lattice-leq? lat2 (cdr p1) (cdr p2))))
   (lambda (p1 p2)
     (cons (lattice-join lat1 (car p1) (car p2))
           (lattice-join lat2 (cdr p1) (cdr p2))))
   (lambda (p1 p2)
     (cons (lattice-meet lat1 (car p1) (car p2))
           (lattice-meet lat2 (cdr p1) (cdr p2))))))

;;; 2.6 4-Valued Binding-Time Analysis (BTA) Lattice (DSN-33-03 §4.1)
;;; Elements: 'bot <= 'static <= 'psds <= 'dynamic <= 'top
;;;   bot     : unreachable / unanalyzed
;;;   static  : completely known at compile time (Now)
;;;   psds    : partially static (static spine, dynamic leaves)
;;;   dynamic : must be computed at runtime (Later)
;;;   top     : contradiction / over-generalized

(define (bta-level x)
  (case x
    ((bot) 0)
    ((static) 1)
    ((psds) 2)
    ((dynamic) 3)
    ((top) 4)
    (else 4)))

(define (bta-from-level lvl)
  (case lvl
    ((0) 'bot)
    ((1) 'static)
    ((2) 'psds)
    ((3) 'dynamic)
    ((4) 'top)
    (else 'top)))

(define (bta-elem? x)
  (if (memq x '(bot static psds dynamic top)) #t #f))

(define (bta-leq? a b)
  (<= (bta-level a) (bta-level b)))

(define (bta-join a b)
  (if (>= (bta-level a) (bta-level b))
      a
      b))

(define (bta-meet a b)
  (if (<= (bta-level a) (bta-level b))
      a
      b))

(define (make-bta-lattice name)
  (make-lattice
   name
   'bot
   'top
   bta-leq?
   bta-join
   bta-meet))

(define *bta-default-lattice* (make-bta-lattice 'bta-4val))

;;; -----------------------------------------------------------------------
;;; Part 3: Dataflow Problem Specification
;;; -----------------------------------------------------------------------

;;; Problem record:
;;;   (list 'dataflow-problem name direction lattice boundary-val init-val transfer-fn)
(define (make-dataflow-problem name direction lattice boundary-val init-val transfer-fn)
  (list 'dataflow-problem name direction lattice boundary-val init-val transfer-fn))

(define (dataflow-problem? obj)
  (and (pair? obj) (eq? (car obj) 'dataflow-problem)))

(define (df-problem-name p) (cadr p))
(define (df-problem-direction p) (caddr p))
(define (df-problem-lattice p) (cadddr p))
(define (df-problem-boundary-val p) (car (cddddr p)))
(define (df-problem-init-val p) (cadr (cddddr p)))
(define (df-problem-transfer-fn p) (caddr (cddddr p)))

;;; -----------------------------------------------------------------------
;;; Part 4: Generic Worklist Fixed-Point Engine
;;; -----------------------------------------------------------------------

;;; Max iteration safety bound to prevent infinite compilation loops
(define *dataflow-max-iterations* (cons 2000 '()))

(define (dataflow-get-max-iterations)
  (car *dataflow-max-iterations*))

(define (dataflow-set-max-iterations! limit)
  (set-car! *dataflow-max-iterations* limit))

;;; Lookup state in alist ((node . state) ...)
(define (df-lookup-state table node default-val)
  (let ((entry (assq node table)))
    (if entry (cdr entry) default-val)))

;;; Update or add state in alist
(define (df-set-state table node new-val)
  (let loop ((entries table) (acc '()))
    (cond
      ((null? entries)
       (cons (cons node new-val) acc))
      ((eq? (caar entries) node)
       (append (cdr entries) (cons (cons node new-val) acc)))
      (else
       (loop (cdr entries) (cons (car entries) acc))))))

;;; Equality of lattice values using leq in both directions
(define (df-lattice-equal? lat a b)
  (and (lattice-leq? lat a b)
       (lattice-leq? lat b a)))

;;; Worklist Solver
;;; Arguments:
;;;   problem:      dataflow-problem
;;;   nodes:        list of node symbols/identifiers
;;;   entry-nodes:  list of entry/source nodes (for forward) or exit nodes (for backward)
;;;   preds-fn:     (lambda (node) -> list of predecessor nodes)
;;;   succs-fn:     (lambda (node) -> list of successor nodes)
;;; Returns:
;;;   Result table: ((node (in . in-val) (out . out-val)) ...)
(define (dataflow-analyze problem nodes entry-nodes preds-fn succs-fn)
  (let* ((lat (df-problem-lattice problem))
         (direction (df-problem-direction problem))
         (forward? (eq? direction 'forward))
         (boundary-val (df-problem-boundary-val problem))
         (init-val (df-problem-init-val problem))
         (transfer-fn (df-problem-transfer-fn problem))
         (max-iters (dataflow-get-max-iterations)))

    ;; Initialize in-table and out-table
    ;; For forward:
    ;;   in-table of entry-nodes = boundary-val, others = init-val
    ;;   out-table of all nodes = init-val
    ;; For backward:
    ;;   out-table of exit-nodes = boundary-val, others = init-val
    ;;   in-table of all nodes = init-val
    (let* ((init-tables
            (let loop ((ns nodes) (in-acc '()) (out-acc '()))
              (if (null? ns)
                  (cons in-acc out-acc)
                  (let* ((n (car ns))
                         (is-boundary? (if (memq n entry-nodes) #t #f)))
                    (if forward?
                        (loop (cdr ns)
                              (cons (cons n (if is-boundary? boundary-val init-val)) in-acc)
                              (cons (cons n init-val) out-acc))
                        (loop (cdr ns)
                              (cons (cons n init-val) in-acc)
                              (cons (cons n (if is-boundary? boundary-val init-val)) out-acc)))))))
           (initial-in-table (car init-tables))
           (initial-out-table (cdr init-tables))
           ;; Worklist initially contains all nodes
           (initial-worklist nodes))

      ;; Worklist iteration loop
      (let solve-loop ((worklist initial-worklist)
                       (in-table initial-in-table)
                       (out-table initial-out-table)
                       (iter-count 0))
        (cond
          ((null? worklist)
           ;; Fixed-point reached: construct result table
           (let loop ((ns nodes) (res '()))
             (if (null? ns)
                 (reverse res)
                 (let* ((n (car ns))
                        (in-v (df-lookup-state in-table n init-val))
                        (out-v (df-lookup-state out-table n init-val)))
                   (loop (cdr ns)
                         (cons (list n (cons 'in in-v) (cons 'out out-v)) res))))))

          ((>= iter-count max-iters)
           ;; Exceeded maximum iterations: log diagnostic and return best-effort
           (let loop ((ns nodes) (res '()))
             (if (null? ns)
                 (reverse res)
                 (let* ((n (car ns))
                        (in-v (df-lookup-state in-table n (lattice-top lat)))
                        (out-v (df-lookup-state out-table n (lattice-top lat))))
                   (loop (cdr ns)
                         (cons (list n (cons 'in in-v) (cons 'out out-v)) res))))))

          (else
           (let* ((n (car worklist))
                  (rest-wl (cdr worklist)))
             (if forward?
                 ;; --- FORWARD ANALYSIS ---
                 (let* ((preds (preds-fn n))
                        ;; in[n] = join_{p in preds} out[p] (or boundary-val if entry)
                        (new-in
                         (if (memq n entry-nodes)
                             (if (null? preds)
                                 boundary-val
                                 (let loop-p ((ps preds) (acc boundary-val))
                                   (if (null? ps) acc
                                       (let ((p-out (df-lookup-state out-table (car ps) init-val)))
                                         (loop-p (cdr ps) (lattice-join lat acc p-out))))))
                             (let loop-p ((ps preds) (acc init-val))
                               (if (null? ps) acc
                                   (let ((p-out (df-lookup-state out-table (car ps) init-val)))
                                     (loop-p (cdr ps) (lattice-join lat acc p-out)))))))
                        ;; out[n] = transfer(n, in[n])
                        (new-out (transfer-fn n new-in))
                        (old-out (df-lookup-state out-table n init-val)))
                   (if (df-lattice-equal? lat old-out new-out)
                       ;; No change in out[n], continue
                       (solve-loop rest-wl
                                   (df-set-state in-table n new-in)
                                   out-table
                                   (+ iter-count 1))
                       ;; out[n] changed: add all successors to worklist
                       (let* ((succs (succs-fn n))
                              (new-wl (let add-loop ((ss succs) (cur-wl rest-wl))
                                        (cond
                                          ((null? ss) cur-wl)
                                          ((memq (car ss) cur-wl) (add-loop (cdr ss) cur-wl))
                                          (else (add-loop (cdr ss) (cons (car ss) cur-wl)))))))
                         (solve-loop new-wl
                                     (df-set-state in-table n new-in)
                                     (df-set-state out-table n new-out)
                                     (+ iter-count 1)))))

                 ;; --- BACKWARD ANALYSIS ---
                 (let* ((succs (succs-fn n))
                        ;; out[n] = join_{s in succs} in[s] (or boundary-val if exit)
                        (new-out
                         (if (memq n entry-nodes)
                             (if (null? succs)
                                 boundary-val
                                 (let loop-s ((ss succs) (acc boundary-val))
                                   (if (null? ss) acc
                                       (let ((s-in (df-lookup-state in-table (car ss) init-val)))
                                         (loop-s (cdr ss) (lattice-join lat acc s-in))))))
                             (let loop-s ((ss succs) (acc init-val))
                               (if (null? ss) acc
                                   (let ((s-in (df-lookup-state in-table (car ss) init-val)))
                                     (loop-s (cdr ss) (lattice-join lat acc s-in)))))))
                        ;; in[n] = transfer(n, out[n])
                        (new-in (transfer-fn n new-out))
                        (old-in (df-lookup-state in-table n init-val)))
                   (if (df-lattice-equal? lat old-in new-in)
                       ;; No change in in[n], continue
                       (solve-loop rest-wl
                                   in-table
                                   (df-set-state out-table n new-out)
                                   (+ iter-count 1))
                       ;; in[n] changed: add all predecessors to worklist
                       (let* ((preds (preds-fn n))
                              (new-wl (let add-loop ((ps preds) (cur-wl rest-wl))
                                        (cond
                                          ((null? ps) cur-wl)
                                          ((memq (car ps) cur-wl) (add-loop (cdr ps) cur-wl))
                                          (else (add-loop (cdr ps) (cons (car ps) cur-wl)))))))
                         (solve-loop new-wl
                                     (df-set-state in-table n new-in)
                                     (df-set-state out-table n new-out)
                                     (+ iter-count 1)))))))))))))

;;; -----------------------------------------------------------------------
;;; Part 5: Result Accessors & Query Helpers
;;; -----------------------------------------------------------------------

(define (dataflow-result-in results node)
  (let ((entry (assq node results)))
    (if entry
        (let ((in-pair (assq 'in (cdr entry))))
          (if in-pair (cdr in-pair) #f))
        #f)))

(define (dataflow-result-out results node)
  (let ((entry (assq node results)))
    (if entry
        (let ((out-pair (assq 'out (cdr entry))))
          (if out-pair (cdr out-pair) #f))
        #f)))

;;; -----------------------------------------------------------------------
;;; Part 6: High-Level Dataflow Problem Builders
;;; -----------------------------------------------------------------------

;;; 6.1 Liveness Analysis Problem (Backward)
;;; Lattice: Powerset of variables
;;; Transfer: In[n] = (Out[n] \ Def[n]) U Use[n]
(define (make-liveness-problem name def-use-table)
  (let ((lat (make-powerset-lattice (string->symbol (string-append (symbol->string name) "-liveness")) #f)))
    (make-dataflow-problem
     name
     'backward
     lat
     '()    ; boundary-val: exit has no live variables
     '()    ; init-val: bottom is empty set
     (lambda (node out-state)
       (let ((du (assq node def-use-table)))
         (if du
             (let* ((defs (cadr du))
                    (uses (caddr du)))
               (set-union (set-diff out-state defs) uses))
             out-state))))))

;;; 6.2 Reaching Definitions Problem (Forward)
;;; Lattice: Powerset of definition IDs
;;; Transfer: Out[n] = Gen[n] U (In[n] \ Kill[n])
(define (make-reaching-defs-problem name gen-kill-table)
  (let ((lat (make-powerset-lattice (string->symbol (string-append (symbol->string name) "-reaching")) #f)))
    (make-dataflow-problem
     name
     'forward
     lat
     '()    ; boundary-val: entry has no definitions
     '()    ; init-val: bottom is empty set
     (lambda (node in-state)
       (let ((gk (assq node gen-kill-table)))
         (if gk
             (let* ((gen (cadr gk))
                    (kill (caddr gk)))
               (set-union gen (set-diff in-state kill)))
             in-state))))))

;;; 6.3 Constant Propagation Problem (Forward)
;;; Lattice: Map from Var -> Flat Lattice
(define (make-constant-propagation-problem name const-transfer-fn)
  (let* ((flat-lat (make-flat-lattice 'const-val equal?))
         (map-lat (make-map-lattice 'const-env flat-lat)))
    (make-dataflow-problem
     name
     'forward
     map-lat
     '()    ; boundary-val: entry environment is empty
     '()    ; init-val: empty
     const-transfer-fn)))

;;; =======================================================================
;;; 7. Cross-Language MIR SSA Taint Lattice & Sparse Propagator (Issue #1015)
;;; Lattice Order: untainted < tainted < taint-top
;;; =======================================================================

(define *taint-untainted* 'untainted)
(define *taint-tainted*   'tainted)
(define *taint-top*       'taint-top)

(define (%taint-rank v)
  (cond
    ((eq? v *taint-untainted*) 0)
    ((eq? v *taint-tainted*)   1)
    ((eq? v *taint-top*)       2)
    (else 2)))

(define (taint-leq? a b)
  (<= (%taint-rank a) (%taint-rank b)))

(define (taint-join a b)
  (if (>= (%taint-rank a) (%taint-rank b)) a b))

(define (taint-meet a b)
  (if (<= (%taint-rank a) (%taint-rank b)) a b))

(define (taint-tainted? v)
  (>= (%taint-rank v) 1))

(define (make-taint-lattice name)
  (make-lattice name *taint-untainted* *taint-top* taint-leq? taint-join taint-meet))

(define *taint-default-lattice* (make-taint-lattice 'mir-taint))

(define *taint-source-c-calls*
  '("gets" "fgets" "scanf" "fscanf" "sscanf" "recv" "recvfrom" "read" "getenv"))

(define *taint-sink-c-calls*
  '("printf" "fprintf" "sprintf" "snprintf" "system" "strcpy" "strcat" "popen"))

(define (%taint-reg-key opnd)
  (cond
    ((symbol? opnd) opnd)
    ((and (pair? opnd) (or (eq? (car opnd) '%reg) (eq? (car opnd) '%freg))) opnd)
    ((and (pair? opnd) (eq? (car opnd) '%stack) (pair? (cdr opnd)) (integer? (cadr opnd))) opnd)
    ((and (pair? opnd)
          (eq? (car opnd) '%mem)
          (pair? (cdr opnd))
          (memq (cadr opnd) '(%sp %rsp))
          (pair? (cddr opnd))
          (integer? (caddr opnd)))
     (list '%stack (caddr opnd)))
    (else #f)))

(define (%taint-key-equal? k1 k2)
  (or (equal? k1 k2)
      (and (symbol? k1) (symbol? k2)
           (eq? (lir-abstract-reg->x86 k1) (lir-abstract-reg->x86 k2)))))

(define (%taint-opnd-tainted? opnd tainted-list)
  (let ((k (%taint-reg-key opnd)))
    (and k
         (let loop ((xs tainted-list))
           (and (pair? xs)
                (or (%taint-key-equal? k (car xs))
                    (loop (cdr xs))))))))

(define (%taint-add-reg reg tainted-list)
  (let ((k (%taint-reg-key reg)))
    (if (and k (not (%taint-opnd-tainted? k tainted-list)))
        (cons k tainted-list)
        tainted-list)))

(define (%taint-del-reg reg tainted-list)
  (let ((k (%taint-reg-key reg)))
    (if (not k)
        tainted-list
        (let loop ((xs tainted-list) (acc '()))
          (if (null? xs)
              (reverse acc)
              (if (%taint-key-equal? k (car xs))
                  (loop (cdr xs) acc)
                  (loop (cdr xs) (cons (car xs) acc))))))))

(define (sast-analyze-mir-taint insts)
  (let pass-loop ((tainted '()) (iter 0))
    (let step ((xs insts) (cur-tainted tainted) (sinks '()))
      (if (null? xs)
          (if (or (equal? cur-tainted tainted) (>= iter 8))
              (list cur-tainted (reverse sinks))
              (pass-loop cur-tainted (+ iter 1)))
          (let ((inst (car xs)))
            (if (not (pair? inst))
                (step (cdr xs) cur-tainted sinks)
                (let ((op (car inst)))
                  (cond
                    ((eq? op '%label)
                     (step (cdr xs) cur-tainted sinks))
                    ((eq? op '%block)
                     ;; (%block lbl (params...) body...)
                     (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                         (step (append (cdddr inst) (cdr xs)) cur-tainted sinks)
                         (step (cdr xs) cur-tainted sinks)))
                    ((or (eq? op '%taint-source) (eq? op '%ffi-entry-taint))
                     (if (pair? (cdr inst))
                         (step (cdr xs) (%taint-add-reg (cadr inst) cur-tainted) sinks)
                         (step (cdr xs) cur-tainted sinks)))
                    ((eq? op '%c-call)
                     (let* ((fn-name (if (pair? (cdr inst)) (cadr inst) ""))
                            (s-name (cond
                                      ((string? fn-name) fn-name)
                                      ((symbol? fn-name) (symbol->string fn-name))
                                      (else "")))
                            (new-sinks
                             (if (and (member s-name *taint-sink-c-calls*)
                                      (or (%taint-opnd-tainted? '%arg0 cur-tainted)
                                          (%taint-opnd-tainted? '%arg1 cur-tainted)))
                                 (cons inst sinks)
                                 sinks))
                            (next-tainted
                             (if (member s-name *taint-source-c-calls*)
                                 (%taint-add-reg '%ret cur-tainted)
                                 (%taint-del-reg '%ret cur-tainted))))
                       (step (cdr xs) next-tainted new-sinks)))
                    ((memq op '(%mov %add %sub %mul %shl %shr %sar %and %or %xor
                                %load %load-typed %load-byte-zx))
                     (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                         (let* ((dst (cadr inst))
                                (src1 (caddr inst))
                                (src2 (if (pair? (cdddr inst)) (cadddr inst) #f))
                                (any-t? (or (%taint-opnd-tainted? src1 cur-tainted)
                                            (and src2 (%taint-opnd-tainted? src2 cur-tainted))))
                                (mem-sink? (and (memq op '(%load %load-typed %load-byte-zx))
                                                any-t?))
                                (new-sinks (if mem-sink? (cons inst sinks) sinks))
                                (next-tainted
                                 (if any-t?
                                     (%taint-add-reg dst cur-tainted)
                                     (%taint-del-reg dst cur-tainted))))
                           (step (cdr xs) next-tainted new-sinks))
                         (step (cdr xs) cur-tainted sinks)))
                    ((memq op '(%store %store-byte %store-typed))
                     (let* ((p1 (if (pair? (cdr inst)) (cadr inst) #f))
                            (p2 (if (pair? (cddr inst)) (caddr inst) #f))
                            (p3 (if (and (pair? (cddr inst)) (pair? (cdddr inst))) (cadddr inst) #f))
                            (hit? (or (%taint-opnd-tainted? p1 cur-tainted)
                                      (%taint-opnd-tainted? p2 cur-tainted)
                                      (%taint-opnd-tainted? p3 cur-tainted))))
                       (step (cdr xs) cur-tainted (if hit? (cons inst sinks) sinks))))
                    (else
                     (step (cdr xs) cur-tainted sinks))))))))))

;;; -----------------------------------------------------------------------
;;; 7b. Extended MIR/LIR Taint, Secret & Bounds Analyzer (Issue #1319)
;;; Backward-compatible extension returning:
;;;   (list tainted-regs sinks secret-regs checked-regs [node-facts])
;;; Keeps bounded fixpoint iteration cap (iter <= 8, CWE-400).
;;; -----------------------------------------------------------------------

(define *taint-passthrough-c-calls*
  '("atoi" "atol" "atoll" "strtol" "strtoul" "strtoll" "strtoull" "strlen"))

(define *taint-order-conds*
  '(jl jle jg jge jb jbe ja jae lt le gt ge ult ule ugt uge))

(define *taint-eq-conds*
  '(je jne eq ne z nz))

(define *taint-cmov-ops*
  '(%cmov %cmove %cmovne %cmovl %cmovle %cmovg %cmovge %cmovz %cmovnz %sel))

(define *taint-cmov-conds*
  '(eq ne lt le gt ge ule ult uge ugt z nz e je jne))

(define *taint-copy-ops*
  '(%mov %mov64 %movq %movzx %movsx %movsxd %box-fixnum %unbox-fixnum %raw-neg %neg %not))

(define *taint-alu-ops*
  '(%add %raw-add %add64 %sub %raw-sub %sub64 %mul %imul %raw-mul
    %div %idiv %mod %shl %shr %sar
    %and %bit-and %raw-and %or %bit-or %raw-or %xor %bit-xor %raw-xor %lea))

(define *taint-self-cancel-ops*
  '(%xor %bit-xor %raw-xor %sub %raw-sub))

(define (%taint-stack-slot-key base off)
  (if (and (memq base '(%sp %rsp)) (integer? off))
      (list '%stack off)
      #f))

(define (%taint-add-regs regs lst)
  (let loop ((rs regs) (acc lst))
    (if (null? rs)
        acc
        (loop (cdr rs) (%taint-add-reg (car rs) acc)))))

(define (%taint-update-reg reg flag lst)
  (if flag (%taint-add-reg reg lst) (%taint-del-reg reg lst)))

(define (%taint-extract-cmp-regs s1 s2)
  (let* ((k1 (%taint-reg-key s1))
         (k2 (%taint-reg-key s2))
         (acc (if k1 (list k1) '())))
    (if (and k2 (not (%taint-opnd-tainted? k2 acc)))
        (cons k2 acc)
        acc)))

(define (%taint-extract-cmp-regs-with-origins s1 s2 r-org)
  (let* ((base (%taint-extract-cmp-regs s1 s2))
         (o1 (%taint-bool-origin-get r-org s1))
         (o2 (%taint-bool-origin-get r-org s2)))
    (%taint-add-regs o2 (%taint-add-regs o1 base))))

(define (%taint-cmp-nonzero? s1 s2)
  (not (or (and (integer? s1) (= s1 0))
           (and (integer? s2) (= s2 0)))))

(define (%taint-alist-del al key)
  (let loop ((xs al) (acc '()))
    (cond
      ((null? xs) (reverse acc))
      ((%taint-key-equal? (caar xs) key) (loop (cdr xs) acc))
      (else (loop (cdr xs) (cons (car xs) acc))))))

(define (%taint-bool-origin-set al dst regs)
  (let ((k (%taint-reg-key dst)))
    (if (not k)
        al
        (let ((cleaned (%taint-alist-del al k)))
          (if (pair? regs)
              (cons (cons k regs) cleaned)
              cleaned)))))

(define (%taint-bool-origin-get al reg)
  (let ((k (%taint-reg-key reg)))
    (if (not k)
        '()
        (let loop ((xs al))
          (cond
            ((null? xs) '())
            ((%taint-key-equal? (caar xs) k) (cdar xs))
            (else (loop (cdr xs))))))))

(define (%taint-record-node-fact! nf-box inst tainted secret checked flags-secret?)
  (if (or (pair? tainted) (pair? secret) flags-secret?)
      (let ((val (list tainted secret checked flags-secret?))
            (hit (assq inst (car nf-box))))
        (if hit
            (set-cdr! hit val)
            (set-car! nf-box (cons (cons inst val) (car nf-box)))))))

(define (%taint-extract-load-parts inst)
  (let ((op (car inst))
        (len (length inst)))
    (cond
      ((and (eq? op '%load-typed) (>= len 5))
       (list (list-ref inst 2) (list-ref inst 3) (list-ref inst 4)))
      ((and (memq op '(%load %load-byte-zx)) (>= len 4))
       (list (cadr inst) (caddr inst) (cadddr inst)))
      ((and (memq op '(%load %load-byte-zx)) (= len 3) (pair? (caddr inst)))
       (let ((m (caddr inst)))
         (cond
           ((and (eq? (car m) '%mem) (pair? (cdr m)))
            (list (cadr inst) (cadr m) (if (pair? (cddr m)) (caddr m) 0)))
           ((and (eq? (car m) '%stack) (pair? (cdr m)))
            (list (cadr inst) '%sp (cadr m)))
           (else #f))))
      (else #f))))

(define (%taint-extract-store-parts inst)
  (let ((op (car inst))
        (len (length inst)))
    (cond
      ((and (eq? op '%store-typed) (>= len 5))
       (list (list-ref inst 2) (list-ref inst 3) (list-ref inst 4)))
      ((and (memq op '(%store %store-byte)) (>= len 4))
       (list (cadr inst) (caddr inst) (cadddr inst)))
      ((and (memq op '(%store %store-byte)) (= len 3) (pair? (cadr inst)))
       (let ((m (cadr inst)))
         (cond
           ((and (eq? (car m) '%mem) (pair? (cdr m)))
            (list (cadr m) (if (pair? (cddr m)) (caddr m) 0) (caddr inst)))
           ((and (eq? (car m) '%stack) (pair? (cdr m)))
            (list '%sp (cadr m) (caddr inst)))
           (else #f))))
      (else #f))))

(define (%taint-call-name-str fn-name)
  (cond
    ((string? fn-name) fn-name)
    ((symbol? fn-name) (symbol->string fn-name))
    (else "")))

;; State vector: #(tainted secret checked sinks flags-secret? last-cmp-regs last-cmp-nz? bool-origins reg-origins)
(define (%taint-ext-process-inst st inst sealed-bounds? nf-box)
  (let ((cur-t (vector-ref st 0))
        (cur-s (vector-ref st 1))
        (cur-c (vector-ref st 2))
        (sinks (vector-ref st 3))
        (fl-s? (vector-ref st 4))
        (cmp-r (vector-ref st 5))
        (cmp-nz? (vector-ref st 6))
        (b-org (vector-ref st 7))
        (r-org (vector-ref st 8)))
    (if (not (pair? inst))
        st
        (let ((op (car inst)))
          (cond
            ((eq? op '%proof-seal)
             (if (proof-valid-seal? inst)
                 (%taint-ext-process-inst
                  st
                  (proof-seal-inner inst)
                  (or sealed-bounds? (proof-seal-has-attr? inst ':bounds-checked))
                  nf-box)
                 st))
            ((or (eq? op '%taint-source) (eq? op '%ffi-entry-taint))
             (if (pair? (cdr inst))
                 (vector (%taint-add-reg (cadr inst) cur-t)
                         cur-s
                         (%taint-del-reg (cadr inst) cur-c)
                         sinks fl-s? cmp-r cmp-nz?
                         (%taint-bool-origin-set b-org (cadr inst) '())
                         (%taint-bool-origin-set r-org (cadr inst) '()))
                 st))
            ((or (eq? op '%secret-source) (eq? op '%secret-param))
             (if (pair? (cdr inst))
                 (vector cur-t
                         (%taint-add-reg (cadr inst) cur-s)
                         cur-c sinks fl-s? cmp-r cmp-nz? b-org r-org)
                 st))
            ((or (eq? op '%c-call) (eq? op '%call-foreign))
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             (let* ((s-name (if (pair? (cdr inst)) (%taint-call-name-str (cadr inst)) ""))
                    (new-sinks
                     (if (and (eq? op '%c-call)
                              (not sealed-bounds?)
                              (member s-name *taint-sink-c-calls*)
                              (or (%taint-opnd-tainted? '%arg0 cur-t)
                                  (%taint-opnd-tainted? '%arg1 cur-t)))
                         (cons inst sinks)
                         sinks))
                    (src-hit? (member s-name *taint-source-c-calls*))
                    (pass-hit? (member s-name *taint-passthrough-c-calls*))
                    (next-t (cond
                              (src-hit? (%taint-add-reg '%ret cur-t))
                              (pass-hit? (%taint-update-reg '%ret (%taint-opnd-tainted? '%arg0 cur-t) cur-t))
                              (else (%taint-del-reg '%ret cur-t))))
                    (next-s (if pass-hit?
                                (%taint-update-reg '%ret (%taint-opnd-tainted? '%arg0 cur-s) cur-s)
                                (%taint-del-reg '%ret cur-s))))
               (vector next-t next-s (%taint-del-reg '%ret cur-c) new-sinks
                       #f '() #f
                       (%taint-bool-origin-set b-org '%ret '())
                       (%taint-bool-origin-set r-org '%ret '()))))
            ((memq op '(%alloc %managed-alloc))
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             (if (pair? (cdr inst))
                 (let ((dst (cadr inst)))
                   (vector (%taint-del-reg dst cur-t)
                           (%taint-del-reg dst cur-s)
                           (%taint-del-reg dst cur-c)
                           sinks fl-s? cmp-r cmp-nz?
                           (%taint-bool-origin-set b-org dst '())
                           (%taint-bool-origin-set r-org dst '())))
                 st))
            ((eq? op '%call-indirect)
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             (vector (%taint-del-reg '%ret cur-t)
                     (%taint-del-reg '%ret cur-s)
                     (%taint-del-reg '%ret cur-c)
                     sinks #f '() #f
                     (%taint-bool-origin-set b-org '%ret '())
                     (%taint-bool-origin-set r-org '%ret '())))
            ((memq op '(%cmp %raw-cmp %test))
             (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                 (let* ((s1 (cadr inst))
                        (s2 (caddr inst))
                        (new-fl-s? (or (%taint-opnd-tainted? s1 cur-s)
                                       (%taint-opnd-tainted? s2 cur-s))))
                   (vector cur-t cur-s cur-c sinks
                           new-fl-s?
                           (%taint-extract-cmp-regs-with-origins s1 s2 r-org)
                           (%taint-cmp-nonzero? s1 s2)
                           b-org r-org))
                 st))
            ((eq? op '%set-boolean)
             (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                 (let* ((dst (cadr inst))
                        (cond-tok (caddr inst))
                        (keep-org? (or (memq cond-tok *taint-order-conds*)
                                       (and (memq cond-tok *taint-eq-conds*) cmp-nz?))))
                   (vector (%taint-del-reg dst cur-t)
                           (%taint-update-reg dst fl-s? cur-s)
                           (%taint-del-reg dst cur-c)
                           sinks fl-s? cmp-r cmp-nz?
                           (%taint-bool-origin-set b-org dst (if keep-org? cmp-r '()))
                           (%taint-bool-origin-set r-org dst '())))
                 st))
            ((eq? op '%jump-cond)
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             (let* ((cc (if (pair? (cdr inst)) (cadr inst) #f))
                    (checks? (or (memq cc *taint-order-conds*)
                                 (and (memq cc *taint-eq-conds*) cmp-nz?)))
                    (next-c (if checks? (%taint-add-regs cmp-r cur-c) cur-c)))
               (vector cur-t cur-s next-c sinks fl-s? cmp-r cmp-nz? b-org r-org)))
            ((eq? op '%jump-if-zero)
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             st)
            ((memq op '(%jump-if-false %jump-if))
             (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
             (let* ((reg (if (pair? (cdr inst)) (cadr inst) #f))
                    (orgs (if reg (%taint-bool-origin-get b-org reg) '()))
                    (next-c (if (pair? orgs) (%taint-add-regs orgs cur-c) cur-c)))
               (vector cur-t cur-s next-c sinks fl-s? cmp-r cmp-nz? b-org r-org)))
            ((memq op *taint-cmov-ops*)
             (if (pair? (cdr inst))
                 (let* ((has-cond? (and (memq (cadr inst) *taint-cmov-conds*)
                                        (>= (length inst) 4)))
                        (dst (if has-cond? (caddr inst) (cadr inst)))
                        (src (if has-cond?
                                 (cadddr inst)
                                 (if (>= (length inst) 3) (caddr inst) #f))))
                   (if src
                       (let ((t? (or (%taint-opnd-tainted? dst cur-t)
                                     (%taint-opnd-tainted? src cur-t)))
                             (s? (or fl-s?
                                     (%taint-opnd-tainted? dst cur-s)
                                     (%taint-opnd-tainted? src cur-s)))
                             (c? (and (%taint-opnd-tainted? dst cur-c)
                                      (%taint-opnd-tainted? src cur-c))))
                         (vector (%taint-update-reg dst t? cur-t)
                                 (%taint-update-reg dst s? cur-s)
                                 (%taint-update-reg dst c? cur-c)
                                 sinks fl-s? cmp-r cmp-nz?
                                 (%taint-bool-origin-set b-org dst '())
                                 (%taint-bool-origin-set r-org dst '())))
                       st))
                 st))
            ((memq op '(%sext %zext %trunc))
             (if (>= (length inst) 4)
                 (let* ((dst (caddr inst))
                        (src (cadddr inst)))
                   (vector (%taint-update-reg dst (%taint-opnd-tainted? src cur-t) cur-t)
                           (%taint-update-reg dst (%taint-opnd-tainted? src cur-s) cur-s)
                           (%taint-update-reg dst (%taint-opnd-tainted? src cur-c) cur-c)
                           sinks fl-s? cmp-r cmp-nz?
                           (%taint-bool-origin-set b-org dst '())
                           (%taint-bool-origin-set r-org dst (%taint-bool-origin-get r-org src))))
                 st))
            ((memq op *taint-copy-ops*)
             (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                 (let* ((dst (cadr inst))
                        (src (caddr inst)))
                   (vector (%taint-update-reg dst (%taint-opnd-tainted? src cur-t) cur-t)
                           (%taint-update-reg dst (%taint-opnd-tainted? src cur-s) cur-s)
                           (%taint-update-reg dst (%taint-opnd-tainted? src cur-c) cur-c)
                           sinks fl-s? cmp-r cmp-nz?
                           (%taint-bool-origin-set b-org dst '())
                           (%taint-bool-origin-set r-org dst (%taint-bool-origin-get r-org src))))
                 st))
            ((memq op *taint-alu-ops*)
             (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                 (let* ((dst (cadr inst))
                        (three-arg? (pair? (cdddr inst)))
                        (in1 (if three-arg? (caddr inst) dst))
                        (in2 (if three-arg? (cadddr inst) (caddr inst)))
                        (k1 (%taint-reg-key in1))
                        (k2 (%taint-reg-key in2))
                        (self-cancel? (and (memq op *taint-self-cancel-ops*)
                                           k1 k2
                                           (%taint-key-equal? k1 k2))))
                   (if self-cancel?
                       (vector (%taint-del-reg dst cur-t)
                               (%taint-del-reg dst cur-s)
                               (%taint-del-reg dst cur-c)
                               sinks #f cmp-r cmp-nz?
                               (%taint-bool-origin-set b-org dst '())
                               (%taint-bool-origin-set r-org dst '()))
                       (let ((t? (or (%taint-opnd-tainted? in1 cur-t)
                                     (%taint-opnd-tainted? in2 cur-t)))
                             (s? (or (%taint-opnd-tainted? in1 cur-s)
                                     (%taint-opnd-tainted? in2 cur-s))))
                         (vector (%taint-update-reg dst t? cur-t)
                                 (%taint-update-reg dst s? cur-s)
                                 (%taint-del-reg dst cur-c)
                                 sinks #f cmp-r cmp-nz?
                                 (%taint-bool-origin-set b-org dst '())
                                 (%taint-bool-origin-set r-org dst '())))))
                 st))
            ((memq op '(%load %load-byte-zx %load-typed))
             (let ((parts (%taint-extract-load-parts inst)))
               (if (not parts)
                   st
                   (let* ((dst (car parts))
                          (base (cadr parts))
                          (off (caddr parts))
                          (slot (%taint-stack-slot-key base off)))
                     (if slot
                         (vector (%taint-update-reg dst (%taint-opnd-tainted? slot cur-t) cur-t)
                                 (%taint-update-reg dst (%taint-opnd-tainted? slot cur-s) cur-s)
                                 (%taint-update-reg dst (%taint-opnd-tainted? slot cur-c) cur-c)
                                 sinks fl-s? cmp-r cmp-nz?
                                 (%taint-bool-origin-set b-org dst '())
                                 (%taint-bool-origin-set r-org dst (list slot)))
                         (begin
                           (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
                           (let* ((base-t? (%taint-opnd-tainted? base cur-t))
                                  (off-t? (%taint-opnd-tainted? off cur-t))
                                  (addr-t? (or base-t? off-t?))
                                  (addr-s? (or (%taint-opnd-tainted? base cur-s)
                                               (%taint-opnd-tainted? off cur-s)))
                                  (addr-checked? (and (or (not base-t?) (%taint-opnd-tainted? base cur-c))
                                                      (or (not off-t?) (%taint-opnd-tainted? off cur-c))))
                                  (new-sinks (if (and addr-t? (not addr-checked?) (not sealed-bounds?))
                                                 (cons inst sinks)
                                                 sinks)))
                             (vector (%taint-update-reg dst addr-t? cur-t)
                                     (%taint-update-reg dst addr-s? cur-s)
                                     (%taint-del-reg dst cur-c)
                                     new-sinks fl-s? cmp-r cmp-nz?
                                     (%taint-bool-origin-set b-org dst '())
                                     (%taint-bool-origin-set r-org dst '())))))))))
            ((memq op '(%store %store-byte %store-typed))
             (let ((parts (%taint-extract-store-parts inst)))
               (if (not parts)
                   st
                   (let* ((base (car parts))
                          (off (cadr parts))
                          (val (caddr parts))
                          (slot (%taint-stack-slot-key base off)))
                     (if slot
                         (vector (%taint-update-reg slot (%taint-opnd-tainted? val cur-t) cur-t)
                                 (%taint-update-reg slot (%taint-opnd-tainted? val cur-s) cur-s)
                                 (%taint-update-reg slot (%taint-opnd-tainted? val cur-c) cur-c)
                                 sinks fl-s? cmp-r cmp-nz? b-org r-org)
                         (begin
                           (%taint-record-node-fact! nf-box inst cur-t cur-s cur-c fl-s?)
                           (let* ((base-t? (%taint-opnd-tainted? base cur-t))
                                  (off-t? (%taint-opnd-tainted? off cur-t))
                                  (val-t? (%taint-opnd-tainted? val cur-t))
                                  (all-checked? (and (or (not base-t?) (%taint-opnd-tainted? base cur-c))
                                                     (or (not off-t?) (%taint-opnd-tainted? off cur-c))
                                                     (or (not val-t?) (%taint-opnd-tainted? val cur-c))))
                                  (new-sinks (if (and (or base-t? off-t? val-t?)
                                                      (not all-checked?)
                                                      (not sealed-bounds?))
                                                 (cons inst sinks)
                                                 sinks)))
                             (vector cur-t cur-s cur-c new-sinks fl-s? cmp-r cmp-nz? b-org r-org))))))))
            (else st))))))

(define (sast-analyze-mir-taint-full insts unary-facts)
  (let ((init-secret (if (pair? unary-facts)
                         (axiom-extract-secret-regs unary-facts #f)
                         '()))
        (nf-box (cons '() '())))
    (let pass-loop ((tainted '()) (secret init-secret) (checked '()) (iter 0))
      (set-car! nf-box '())
      (let ((init-st (vector tainted secret checked '() #f '() #f '() '())))
        (let step ((xs insts) (st init-st))
          (if (null? xs)
              (let ((cur-t (vector-ref st 0))
                    (cur-s (vector-ref st 1))
                    (cur-c (vector-ref st 2))
                    (sinks (vector-ref st 3)))
                (if (or (and (equal? cur-t tainted)
                             (equal? cur-s secret)
                             (equal? cur-c checked))
                        (>= iter 8))
                    (list cur-t (reverse sinks) cur-s cur-c (car nf-box))
                    (pass-loop cur-t cur-s cur-c (+ iter 1))))
              (let ((inst (car xs)))
                (cond
                  ((not (pair? inst))
                   (step (cdr xs) st))
                  ((eq? (car inst) '%label)
                   (step (cdr xs) st))
                  ((eq? (car inst) '%block)
                   (if (and (pair? (cdr inst)) (pair? (cddr inst)))
                       (step (append (cdddr inst) (cdr xs)) st)
                       (step (cdr xs) st)))
                  (else
                   (step (cdr xs) (%taint-ext-process-inst st inst #f nf-box)))))))))))

(define (sast-analyze-mir-taint-ext insts)
  (let ((r (sast-analyze-mir-taint-full insts '())))
    (list (list-ref r 0) (list-ref r 1) (list-ref r 2) (list-ref r 3))))

;;; =======================================================================
;;; 8. Unary Fact Exporter for Proof Verifier v2 (Issue #1016 / DSN-33-46)
;;; Exports non-aliasing and range facts safely for TotalEquiv / LoopEquiv.
;;; =======================================================================

(define (%df-mem-base-off opnd)
  (cond
    ((and (pair? opnd) (eq? (car opnd) '%mem) (pair? (cdr opnd)) (pair? (cddr opnd)))
     (cons (cadr opnd) (caddr opnd)))
    ((and (pair? opnd) (eq? (car opnd) '%stack) (pair? (cdr opnd)))
     (cons '%stack-base (cadr opnd)))
    (else #f)))

(define (dataflow-export-unary-facts insts)
  (let loop ((xs insts) (mem-locs '()) (facts '()))
    (if (null? xs)
        (reverse facts)
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) mem-locs facts)
              (let ((op (car inst)))
                (cond
                  ((and (memq op '(%mov %mov64))
                        (pair? (cdr inst)) (pair? (cddr inst))
                        (integer? (caddr inst)))
                   (let* ((dst (cadr inst))
                          (val (caddr inst))
                          (rf (list 'in-range dst val val)))
                     (loop (cdr xs) mem-locs (cons rf facts))))
                  ((memq op '(%load %load-typed %load-byte-zx %store %store-typed %store-byte))
                   (let* ((m1 (and (pair? (cdr inst)) (%df-mem-base-off (cadr inst))))
                          (m2 (and (pair? (cddr inst)) (%df-mem-base-off (caddr inst))))
                          (loc (or m1 m2)))
                     (if (not loc)
                         (loop (cdr xs) mem-locs facts)
                         (let* ((b1 (car loc))
                                (o1 (cdr loc))
                                (new-facts
                                 (let fl ((ms mem-locs) (acc facts))
                                   (if (null? ms)
                                       acc
                                       (let* ((b2 (caar ms))
                                              (o2 (cdar ms)))
                                         (cond
                                           ((and (equal? b1 b2) (integer? o1) (integer? o2) (not (= o1 o2)))
                                            (fl (cdr ms) (cons (list 'non-alias b1 o1 b2 o2) acc)))
                                           ((and (not (equal? b1 b2))
                                                 (or (eq? b1 '%stack-base) (eq? b2 '%stack-base)))
                                            (fl (cdr ms) (cons (list 'non-alias b1 o1 b2 o2) acc)))
                                           (else
                                            (fl (cdr ms) acc))))))))
                           (loop (cdr xs)
                                 (if (member loc mem-locs) mem-locs (cons loc mem-locs))
                                 new-facts)))))
                  (else
                   (loop (cdr xs) mem-locs facts)))))))))

(define (dataflow-export-unary-facts-with-contract insts contract)
  (let ((df-facts (dataflow-export-unary-facts insts))
        (cap-facts (if contract (axiom-contract->unary-facts contract) '())))
    (append df-facts cap-facts)))
