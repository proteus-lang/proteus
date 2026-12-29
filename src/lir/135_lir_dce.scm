;;; =======================================================================
;;; Proteus Compiler Pass 135: Inter-Procedural LIR Reachability DCE
;;; Path: src/lir/135_lir_dce.scm
;;; Conforms to DSN-33-12, DSN-33-13 & Issue #1308 (Backend Output DCE Phase 1)
;;;
;;; Opt-in backend output dead-code elimination (--dce-output):
;;;   - Phase A1: Intra-function CFG unreachable basic-block elimination
;;;               (preserves all overflow/type-check slow-path targets).
;;;   - Phase A2: O(V+E) worklist BFS reachability over functions, static data
;;;               (including (reloc lbl offset) edges), strings, and stackmaps.
;;;   - Fail-Closed: Returns prog unchanged if top-asm or %inline-asm is present.
;;;   - Exports / separate compilation: preserve-all-fns? keeps all definitions.
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - Binary + and * only
;;;   - Zero lexical set!, no internal define, no first-class car/cdr
;;;   - Zero mutable queue/live boxes in 0-arg loops (LVN-safe immutable BFS)
;;;   - Zero Gauche dependencies
;;; =======================================================================

(define *backend-dce-output* (cons #f '()))

(define (backend-dce-output?)
  (car *backend-dce-output*))

(define (set-backend-dce-output! flag)
  (set-car! *backend-dce-output* (if flag #t #f)))

;; -----------------------------------------------------------------------
;; 1. Self-Contained O(1) Average Symbol Set / Map (Zero External Hash Dep)
;; -----------------------------------------------------------------------

(define *lir-dce-bucket-count* 256)

(define (%lir-dce-sym-bucket sym)
  (let* ((s (symbol->string sym))
         (len (string-length s)))
    (let loop ((i 0) (h 0))
      (if (>= i len)
          (modulo h *lir-dce-bucket-count*)
          (loop (+ i 1)
                (modulo (+ (* h 31) (char->integer (string-ref s i))) 65536))))))

(define (%lir-dce-make-sym-map)
  (make-vector *lir-dce-bucket-count* '()))

(define (%lir-dce-map-get tbl sym)
  (let ((hit (assq sym (vector-ref tbl (%lir-dce-sym-bucket sym)))))
    (if hit (cdr hit) #f)))

(define (%lir-dce-map-has? tbl sym)
  (if (assq sym (vector-ref tbl (%lir-dce-sym-bucket sym))) #t #f))

(define (%lir-dce-map-set! tbl sym val)
  (let* ((b (%lir-dce-sym-bucket sym))
         (bucket (vector-ref tbl b))
         (hit (assq sym bucket)))
    (if hit
        (set-cdr! hit val)
        (vector-set! tbl b (cons (cons sym val) bucket)))))

(define (%lir-dce-opt-val opts key default)
  (if (pair? opts)
      (let ((hit (assq key opts)))
        (if hit (cdr hit) default))
      default))

(define (%lir-dce-clause-val prog key default)
  (let ((c (assq key (cdr prog))))
    (if (and c (pair? (cdr c)))
        (cadr c)
        default)))

(define (%lir-dce-has-inline-asm? x)
  (if (pair? x)
      (or (eq? (car x) '%inline-asm)
          (%lir-dce-has-inline-asm? (car x))
          (%lir-dce-has-inline-asm? (cdr x)))
      #f))

;; -----------------------------------------------------------------------
;; 2. Phase A1: Intra-Function CFG Unreachable Block Elimination
;; -----------------------------------------------------------------------

(define (%lir-dce-block-start? inst)
  (and (pair? inst)
       (or (eq? (car inst) '%label)
           (eq? (car inst) '%block))))

;; Proteus LIR uses flat (%block lbl (params...)) headers whose instructions
;; follow as siblings, so %block starts a labeled block identically to %label.
(define (%lir-dce-split-blocks-safe insts)
  (let loop ((xs insts) (cur-lbl #f) (cur-rev '()) (blocks-rev '()))
    (cond
      ((null? xs)
       (if (or cur-lbl (pair? cur-rev))
           (reverse (cons (cons cur-lbl (reverse cur-rev)) blocks-rev))
           (reverse blocks-rev)))
      ((%lir-dce-block-start? (car xs))
       (let* ((flushed (if (or cur-lbl (pair? cur-rev))
                           (cons (cons cur-lbl (reverse cur-rev)) blocks-rev)
                           blocks-rev))
              (head (car xs))
              (lbl (if (pair? (cdr head)) (cadr head) #f)))
         (loop (cdr xs) lbl (list head) flushed)))
      (else
       (loop (cdr xs) cur-lbl (cons (car xs) cur-rev) blocks-rev)))))

(define (%lir-dce-cons-sym tgt acc)
  (if (symbol? tgt) (cons tgt acc) acc))

(define (%lir-dce-collect-inst-targets inst acc)
  (if (not (pair? inst))
      acc
      (let ((op (car inst)))
        (cond
          ((eq? op '%block)
           (if (and (pair? (cdr inst)) (pair? (cddr inst)))
               (let loop ((xs (cdddr inst)) (a acc))
                 (if (null? xs)
                     a
                     (loop (cdr xs) (%lir-dce-collect-inst-targets (car xs) a))))
               acc))
          ((or (eq? op '%jump) (eq? op '%direct-jump))
           (if (pair? (cdr inst)) (%lir-dce-cons-sym (cadr inst) acc) acc))
          ((eq? op '%jump-if)
           (if (>= (length inst) 5)
               (%lir-dce-cons-sym (list-ref inst 4) (%lir-dce-cons-sym (caddr inst) acc))
               acc))
          ((or (eq? op '%jump-if-false) (eq? op '%jump-cond))
           (if (>= (length inst) 3) (%lir-dce-cons-sym (caddr inst) acc) acc))
          ((eq? op '%jump-if-zero)
           (if (>= (length inst) 2) (%lir-dce-cons-sym (cadr inst) acc) acc))
          ((eq? op '%switch)
           (if (>= (length inst) 4)
               (let* ((a1 (%lir-dce-cons-sym (caddr inst) acc))
                      (cases (if (>= (length inst) 5) (list-ref inst 4) (cadddr inst))))
                 (if (list? cases)
                     (let cloop ((cs cases) (a a1))
                       (if (null? cs)
                           a
                           (let ((sc (car cs)))
                             (cloop (cdr cs)
                                    (if (and (pair? sc) (pair? (cdr sc)))
                                        (%lir-dce-cons-sym (cadr sc) a)
                                        a)))))
                     a1))
               acc))
          ((eq? op '%indirect-br)
           (if (and (>= (length inst) 3) (list? (caddr inst)))
               (let iloop ((ls (caddr inst)) (a acc))
                 (if (null? ls)
                     a
                     (iloop (cdr ls) (%lir-dce-cons-sym (car ls) a))))
               acc))
          ((or (eq? op '%push-handler) (eq? op '%capture-cc))
           (if (>= (length inst) 2) (%lir-dce-cons-sym (cadr inst) acc) acc))
          ((or (eq? op '%code-ref) (eq? op '%blockaddr) (eq? op '%str-ref))
           (if (>= (length inst) 3) (%lir-dce-cons-sym (caddr inst) acc) acc))
          (else acc)))))

(define (%lir-dce-collect-inst-targets-cached inst acc seen-ind-box)
  (if (and (pair? inst) (eq? (car inst) '%indirect-br)
           (pair? (cdr inst)) (pair? (cddr inst)) (list? (caddr inst)))
      (let ((ls (caddr inst)))
        (if (or (null? ls) (and seen-ind-box (memq ls (car seen-ind-box))))
            acc
            (begin
              (if seen-ind-box (set-car! seen-ind-box (cons ls (car seen-ind-box))))
              (let iloop ((xs ls) (a acc))
                (if (null? xs)
                    a
                    (iloop (cdr xs) (%lir-dce-cons-sym (car xs) a)))))))
      (%lir-dce-collect-inst-targets inst acc)))

(define (%lir-dce-collect-block-targets insts)
  (let loop ((xs insts) (acc '()))
    (if (null? xs)
        acc
        (loop (cdr xs) (%lir-dce-collect-inst-targets (car xs) acc)))))

(define (%lir-dce-collect-block-targets-cached insts seen-ind-box)
  (let loop ((xs insts) (acc '()))
    (if (null? xs)
        acc
        (loop (cdr xs) (%lir-dce-collect-inst-targets-cached (car xs) acc seen-ind-box)))))

(define (%lir-dce-last-inst insts)
  (let loop ((xs insts) (last #f))
    (if (null? xs)
        (if (and (pair? last) (eq? (car last) '%block) (pair? (cddr last)) (pair? (cdddr last)))
            (%lir-dce-last-inst (cdddr last))
            last)
        (loop (cdr xs) (car xs)))))

(define (%lir-dce-uncond-terminator? inst)
  (and (pair? inst)
       (let ((op (car inst)))
         (or (eq? op '%return)
             (eq? op '%jump)
             (eq? op '%direct-jump)
             (eq? op '%jump-if)
             (eq? op '%switch)
             (eq? op '%indirect-br)
             (eq? op '%raise)
             (eq? op '%c-unreachable)))))

(define (%lir-dce-index-nested-labels! xs lbl-map i)
  (let loop ((cur xs))
    (if (pair? cur)
        (let ((it (car cur)))
          (if (and (pair? it) (or (eq? (car it) '%label) (eq? (car it) '%block))
                   (pair? (cdr it)) (symbol? (cadr it)))
              (%lir-dce-map-set! lbl-map (cadr it) i))
          (if (and (pair? it) (eq? (car it) '%block) (pair? (cddr it)))
              (%lir-dce-index-nested-labels! (cdddr it) lbl-map i))
          (loop (cdr cur))))))

(define (%lir-dce-prune-body insts)
  (let ((blocks (%lir-dce-split-blocks-safe insts)))
    (if (<= (length blocks) 1)
        insts
        (let* ((n (length blocks))
               (blk-vec (list->vector blocks))
               (lbl-map (%lir-dce-make-sym-map))
               (visited (make-vector n #f)))
          ;; Index block labels (including any nested %label/%block symbols)
          (let idx-loop ((i 0))
            (if (< i n)
                (let* ((blk (vector-ref blk-vec i))
                       (lbl (car blk)))
                  (if (symbol? lbl) (%lir-dce-map-set! lbl-map lbl i))
                  (%lir-dce-index-nested-labels! (cdr blk) lbl-map i)
                  (idx-loop (+ i 1)))))
          (vector-set! visited 0 #t)
          ;; Pure functional queue BFS (LVN-safe: no mutable queue cell)
          (let ((seen-ind-box (cons '() '())))
            (let bfs ((q '(0)))
              (if (pair? q)
                  (let* ((bi (car q))
                         (rest (cdr q))
                         (binsts (cdr (vector-ref blk-vec bi)))
                         (targets (%lir-dce-collect-block-targets-cached binsts seen-ind-box))
                         (q1 (if (and (< (+ bi 1) n)
                                      (not (%lir-dce-uncond-terminator? (%lir-dce-last-inst binsts))))
                                 (let ((ni (+ bi 1)))
                                   (if (not (vector-ref visited ni))
                                       (begin
                                         (vector-set! visited ni #t)
                                         (cons ni rest))
                                       rest))
                                 rest))
                         (q2 (let tloop ((ts targets) (nq q1))
                               (if (null? ts)
                                   nq
                                   (let ((ti (%lir-dce-map-get lbl-map (car ts))))
                                     (if (and ti (not (vector-ref visited ti)))
                                         (begin
                                           (vector-set! visited ti #t)
                                           (tloop (cdr ts) (cons ti nq)))
                                         (tloop (cdr ts) nq)))))))
                    (bfs q2)))))
          ;; Reassemble live blocks in original order
          (let collect ((i 0) (acc-rev '()))
            (if (>= i n)
                (let rev-blocks ((bs acc-rev) (out '()))
                  (if (null? bs)
                      out
                      (rev-blocks (cdr bs) (append (car bs) out))))
                (collect (+ i 1)
                         (if (vector-ref visited i)
                             (cons (cdr (vector-ref blk-vec i)) acc-rev)
                             acc-rev))))))))

(define (%lir-dce-prune-fn-decl fn)
  (if (not (pair? fn))
      fn
      (cons (car fn)
            (map (lambda (clause)
                   (if (and (pair? clause) (eq? (car clause) 'body))
                       (cons 'body (%lir-dce-prune-body (cdr clause)))
                       clause))
                 (cdr fn)))))

(define (%lir-dce-get-body-insts decl)
  (let ((b (assq 'body (if (eq? (car decl) '%lir-main) (cdr decl) (cddr decl)))))
    (if b (cdr b) '())))

;; -----------------------------------------------------------------------
;; 3. Phase A2: Inter-Procedural Function, Data, String & Stackmap BFS
;; -----------------------------------------------------------------------

(define (%lir-dce-enqueue-sym sym known-tbl live-tbl q)
  (if (and (symbol? sym)
           (%lir-dce-map-has? known-tbl sym)
           (not (%lir-dce-map-has? live-tbl sym)))
      (begin
        (%lir-dce-map-set! live-tbl sym #t)
        (cons sym q))
      q))

(define (%lir-dce-enqueue-list syms known-tbl live-tbl q)
  (let loop ((xs syms) (cur q))
    (if (null? xs)
        cur
        (loop (cdr xs) (%lir-dce-enqueue-sym (car xs) known-tbl live-tbl cur)))))

(define (%lir-dce-collect-tree-refs x known-tbl acc)
  (cond
    ((symbol? x)
     (if (%lir-dce-map-has? known-tbl x) (cons x acc) acc))
    ((string? x)
     (let ((len (string-length x)))
       (if (and (> len 0) (<= len 256))
           (let ((s (string->symbol x)))
             (if (%lir-dce-map-has? known-tbl s) (cons s acc) acc))
           acc)))
    ((pair? x)
     (%lir-dce-collect-tree-refs (cdr x) known-tbl
                                 (%lir-dce-collect-tree-refs (car x) known-tbl acc)))
    (else acc)))

(define (%lir-dce-collect-data-relocs entry known-tbl acc)
  (if (and (pair? entry) (memq (car entry) '(bytes tdata)) (>= (length entry) 4))
      (let loop ((chunks (cdddr entry)) (a acc))
        (if (null? chunks)
            a
            (let ((c (car chunks)))
              (loop (cdr chunks)
                    (if (and (pair? c) (eq? (car c) 'reloc) (pair? (cdr c))
                             (symbol? (cadr c)) (%lir-dce-map-has? known-tbl (cadr c)))
                        (cons (cadr c) a)
                        a)))))
      acc))

(define (%lir-dce-collect-body-labels! insts lbl-tbl)
  (let loop ((xs insts))
    (if (pair? xs)
        (let ((it (car xs)))
          (if (pair? it)
              (let ((op (car it)))
                (cond
                  ((eq? op '%label)
                   (if (and (pair? (cdr it)) (symbol? (cadr it)))
                       (%lir-dce-map-set! lbl-tbl (cadr it) #t)))
                  ((eq? op '%block)
                   (if (and (pair? (cdr it)) (symbol? (cadr it)))
                       (%lir-dce-map-set! lbl-tbl (cadr it) #t))
                   (if (pair? (cddr it))
                       (%lir-dce-collect-body-labels! (cdddr it) lbl-tbl)))
                  ((memq op '(%direct-call %call-closure))
                   (if (and (>= (length it) 4) (symbol? (cadddr it)))
                       (%lir-dce-map-set! lbl-tbl (cadddr it) #t))))))
          (loop (cdr xs))))))

(define (%lir-dce-sym-from-str-or-sym x)
  (cond
    ((symbol? x) x)
    ((and (string? x) (> (string-length x) 0)) (string->symbol x))
    (else #f)))

(define (lir-dce-program prog opts)
  (if (not (and (pair? prog) (eq? (car prog) '%lir-program)))
      prog
      (let ((top-asm (%lir-dce-clause-val prog 'top-asm '())))
        ;; Fail-Closed: arbitrary assembly may reference any symbol or label
        (if (or (pair? top-asm) (%lir-dce-has-inline-asm? prog))
            prog
            (let* ((preserve-all? (%lir-dce-opt-val opts 'preserve-all-fns? #f))
                   (extra-roots (%lir-dce-opt-val opts 'extra-roots '()))
                   (c-tu? (%lir-dce-opt-val opts 'c-tu? #f))
                   (funcs-clause (assq '%lir-functions (cdr prog)))
                   (raw-funcs (if funcs-clause (cdr funcs-clause) '()))
                   (main-clause (assq '%lir-main (cdr prog)))
                   (raw-strs (%lir-dce-clause-val prog 'strings '()))
                   (raw-data (%lir-dce-clause-val prog 'data '()))
                   (raw-smaps (%lir-dce-clause-val prog 'stackmaps '()))
                   (weak-fns (%lir-dce-clause-val prog 'weak-fns '()))
                   (weak-data (%lir-dce-clause-val prog 'weak-data '()))
                   (aliases (%lir-dce-clause-val prog 'aliases '()))
                   ;; Phase A1: Prune unreachable CFG blocks per function & main
                   (pruned-funcs (map %lir-dce-prune-fn-decl raw-funcs))
                   (pruned-main (if main-clause (%lir-dce-prune-fn-decl main-clause) #f))
                   ;; Index all known top-level symbols
                   (known-tbl (%lir-dce-make-sym-map))
                   (fn-map (%lir-dce-make-sym-map))
                   (data-map (%lir-dce-make-sym-map))
                   (alias-map (%lir-dce-make-sym-map))
                   (live-tbl (%lir-dce-make-sym-map)))
              (for-each (lambda (fn)
                          (if (and (pair? fn) (pair? (cdr fn)) (symbol? (cadr fn)))
                              (begin
                                (%lir-dce-map-set! known-tbl (cadr fn) #t)
                                (%lir-dce-map-set! fn-map (cadr fn) fn))))
                        pruned-funcs)
              (for-each (lambda (de)
                          (if (and (pair? de) (pair? (cdr de)) (symbol? (cadr de)))
                              (begin
                                (%lir-dce-map-set! known-tbl (cadr de) #t)
                                (%lir-dce-map-set! data-map (cadr de) de))))
                        raw-data)
              (for-each (lambda (se)
                          (if (pair? se)
                              (let ((ks (%lir-dce-sym-from-str-or-sym (car se))))
                                (if ks (%lir-dce-map-set! known-tbl ks #t)))))
                        raw-strs)
              (for-each (lambda (ae)
                          (if (and (pair? ae) (pair? (cdr ae)))
                              (let ((a (car ae)) (t (cadr ae)))
                                (if (symbol? a)
                                    (begin
                                      (%lir-dce-map-set! known-tbl a #t)
                                      (%lir-dce-map-set! alias-map a
                                                         (cons t (or (%lir-dce-map-get alias-map a) '())))))
                                (if (symbol? t)
                                    (begin
                                      (%lir-dce-map-set! known-tbl t #t)
                                      (%lir-dce-map-set! alias-map t
                                                         (cons a (or (%lir-dce-map-get alias-map t) '()))))))))
                        aliases)
              ;; Seed root symbols into an immutable BFS queue
              (let* ((q0 (if pruned-main
                             (%lir-dce-enqueue-list
                              (%lir-dce-collect-tree-refs (%lir-dce-get-body-insts pruned-main) known-tbl '())
                              known-tbl live-tbl '())
                             '()))
                     (q1 (if (and c-tu? (%lir-dce-map-has? fn-map 'main))
                             (%lir-dce-enqueue-sym 'main known-tbl live-tbl q0)
                             q0))
                     (q2 (%lir-dce-enqueue-list extra-roots known-tbl live-tbl q1))
                     (q3 (%lir-dce-enqueue-list weak-fns known-tbl live-tbl q2))
                     (q4 (%lir-dce-enqueue-list weak-data known-tbl live-tbl q3))
                     (q5 (let aloop ((as aliases) (cur q4))
                           (if (null? as)
                               cur
                               (let ((ae (car as)))
                                 (if (and (pair? ae) (pair? (cdr ae)))
                                     (aloop (cdr as)
                                            (%lir-dce-enqueue-sym (cadr ae) known-tbl live-tbl
                                                                  (%lir-dce-enqueue-sym (car ae) known-tbl live-tbl cur)))
                                     (aloop (cdr as) cur))))))
                     (init-q (if preserve-all?
                                 (let* ((pf (let floop ((fs pruned-funcs) (cur q5))
                                              (if (null? fs)
                                                  cur
                                                  (let ((fn (car fs)))
                                                    (floop (cdr fs)
                                                           (if (and (pair? fn) (pair? (cdr fn)))
                                                               (%lir-dce-enqueue-sym (cadr fn) known-tbl live-tbl cur)
                                                               cur))))))
                                        (pd (let dloop ((ds raw-data) (cur pf))
                                              (if (null? ds)
                                                  cur
                                                  (let ((de (car ds)))
                                                    (dloop (cdr ds)
                                                           (if (and (pair? de) (pair? (cdr de)))
                                                               (%lir-dce-enqueue-sym (cadr de) known-tbl live-tbl cur)
                                                               cur)))))))
                                   (let sloop ((ss raw-strs) (cur pd))
                                     (if (null? ss)
                                         cur
                                         (let ((se (car ss)))
                                           (sloop (cdr ss)
                                                  (if (pair? se)
                                                      (let ((ks (%lir-dce-sym-from-str-or-sym (car se))))
                                                        (if ks
                                                            (%lir-dce-enqueue-sym ks known-tbl live-tbl cur)
                                                            cur))
                                                      cur))))))
                                 q5)))
                ;; Pure functional worklist BFS closure (LVN-safe)
                (let bfs ((q init-q))
                  (if (pair? q)
                      (let* ((sym (car q))
                             (rest (cdr q))
                             (fn (%lir-dce-map-get fn-map sym))
                             (de (%lir-dce-map-get data-map sym))
                             (als (%lir-dce-map-get alias-map sym))
                             (nq1 (if fn
                                      (%lir-dce-enqueue-list
                                       (%lir-dce-collect-tree-refs (%lir-dce-get-body-insts fn) known-tbl '())
                                       known-tbl live-tbl rest)
                                      rest))
                             (nq2 (if de
                                      (%lir-dce-enqueue-list
                                       (%lir-dce-collect-data-relocs de known-tbl '())
                                       known-tbl live-tbl nq1)
                                      nq1))
                             (nq3 (if als
                                      (%lir-dce-enqueue-list als known-tbl live-tbl nq2)
                                      nq2)))
                        (bfs nq3)))))
              ;; Collect live functions, strings, data, and stackmaps
              (let* ((live-funcs (let floop ((fs pruned-funcs) (acc '()))
                                   (cond ((null? fs) (reverse acc))
                                         ((and (pair? (car fs)) (pair? (cdr (car fs)))
                                               (%lir-dce-map-has? live-tbl (cadr (car fs))))
                                          (floop (cdr fs) (cons (car fs) acc)))
                                         (else (floop (cdr fs) acc)))))
                     (live-strs (let sloop ((ss raw-strs) (acc '()))
                                  (cond ((null? ss) (reverse acc))
                                        ((and (pair? (car ss))
                                              (let ((ks (%lir-dce-sym-from-str-or-sym (car (car ss)))))
                                                (and ks (%lir-dce-map-has? live-tbl ks))))
                                         (sloop (cdr ss) (cons (car ss) acc)))
                                        (else (sloop (cdr ss) acc)))))
                     (live-data (let dloop ((ds raw-data) (acc '()))
                                  (cond ((null? ds) (reverse acc))
                                        ((and (pair? (car ds)) (pair? (cdr (car ds)))
                                              (%lir-dce-map-has? live-tbl (cadr (car ds))))
                                         (dloop (cdr ds) (cons (car ds) acc)))
                                        (else (dloop (cdr ds) acc)))))
                     (live-lbls (%lir-dce-make-sym-map)))
                (if pruned-main
                    (%lir-dce-collect-body-labels! (%lir-dce-get-body-insts pruned-main) live-lbls))
                (for-each (lambda (fn)
                            (if (and (pair? fn) (pair? (cdr fn)))
                                (begin
                                  (%lir-dce-map-set! live-lbls (cadr fn) #t)
                                  (%lir-dce-collect-body-labels! (%lir-dce-get-body-insts fn) live-lbls))))
                          live-funcs)
                (let ((live-smaps (let smloop ((sms raw-smaps) (acc '()))
                                    (cond ((null? sms) (reverse acc))
                                          ((and (pair? (car sms))
                                                (let ((ks (%lir-dce-sym-from-str-or-sym (car (car sms)))))
                                                  (and ks (%lir-dce-map-has? live-lbls ks))))
                                           (smloop (cdr sms) (cons (car sms) acc)))
                                          (else (smloop (cdr sms) acc))))))
                  (cons '%lir-program
                        (map (lambda (clause)
                               (if (not (pair? clause))
                                   clause
                                   (case (car clause)
                                     ((%lir-functions) (cons '%lir-functions live-funcs))
                                     ((%lir-main) (if pruned-main pruned-main clause))
                                     ((strings) (list 'strings live-strs))
                                     ((data) (list 'data live-data))
                                     ((stackmaps) (list 'stackmaps live-smaps))
                                     (else clause))))
                             (cdr prog))))))))))
