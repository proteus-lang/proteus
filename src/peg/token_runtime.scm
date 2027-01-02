;;; =======================================================================
;;; Token-Stream Packrat PEG Runtime Engine (Double CPS + Warth Left-Recursion)
;;; Conforms to DSN-33-11 §4.5, DSN-33-22 §3 & Issue #1461 (Phase Py0)
;;; Zero external dependencies. Strict Proteus self-hosting Scheme subset.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Constants & Limits (CWE-400)
;;; -----------------------------------------------------------------------

(define *peg-tok-memo-buckets* 1024)
(define *peg-tok-memo-mask* 1023)
(define *peg-tok-max-expected* 16)
(define *peg-tok-default-max-depth* 2048)

;;; -----------------------------------------------------------------------
;;; 2. Token & Context Data Structures
;;; -----------------------------------------------------------------------

(define-record-type <peg-token>
  (make-peg-token kind value start end line col end-line end-col meta)
  peg-token?
  (kind     peg-token-kind)
  (value    peg-token-value)
  (start    peg-token-start)
  (end      peg-token-end)
  (line     peg-token-line)
  (col      peg-token-col)
  (end-line peg-token-end-line)
  (end-col  peg-token-end-col)
  (meta     peg-token-meta))

(define (peg-token-span-info tok file)
  (vector file
          (peg-token-line tok)
          (peg-token-col tok)
          (peg-token-end-line tok)
          (peg-token-end-col tok)))

(define (peg-token->source-span tok file span-ctor)
  (span-ctor file
             (peg-token-line tok)
             (peg-token-col tok)
             (peg-token-end-line tok)
             (peg-token-end-col tok)
             #f
             #f))

(define-record-type <tok-parse-context>
  (%make-tok-parse-context tokens length file max-pos expected memo memo-gen
                           lr-detected in-progress touched-lr depth max-depth
                           cut? suppress-err? rule-stack max-rule-stack)
  tok-parse-context?
  (tokens         tok-ctx-tokens)
  (length         tok-ctx-length)
  (file           tok-ctx-file)
  (max-pos        tok-ctx-max-pos        tok-ctx-max-pos-set!)
  (expected       tok-ctx-expected       tok-ctx-expected-set!)
  (memo           tok-ctx-memo           tok-ctx-raw-memo-set!)
  (memo-gen       tok-ctx-memo-gen       tok-ctx-memo-gen-set!)
  (lr-detected    tok-ctx-lr-detected    tok-ctx-lr-detected-set!)
  (in-progress    tok-ctx-in-progress    tok-ctx-in-progress-set!)
  (touched-lr     tok-ctx-touched-lr     tok-ctx-touched-lr-set!)
  (depth          tok-ctx-depth          tok-ctx-depth-set!)
  (max-depth      tok-ctx-max-depth)
  (cut?           tok-ctx-cut?           tok-ctx-cut?-set!)
  (suppress-err?  tok-ctx-suppress-err?  tok-ctx-suppress-err?-set!)
  (rule-stack     tok-ctx-rule-stack     tok-ctx-rule-stack-set!)
  (max-rule-stack tok-ctx-max-rule-stack tok-ctx-max-rule-stack-set!))

(define make-tok-parse-context
  (case-lambda
    ((tokens)
     (make-tok-parse-context tokens "<input>" *peg-tok-default-max-depth*))
    ((tokens file)
     (make-tok-parse-context tokens file *peg-tok-default-max-depth*))
    ((tokens file max-depth)
     (let* ((vec (if (vector? tokens) tokens (list->vector tokens)))
            (len (vector-length vec))
            (md (if (and (integer? max-depth) (> max-depth 0))
                    max-depth
                    *peg-tok-default-max-depth*)))
       (%make-tok-parse-context vec len file 0 '()
                                (make-vector *peg-tok-memo-buckets* #f) 0
                                '() '() '() 0 md #f #f '() '())))))

(define (tok-ctx-release! ctx)
  (if (tok-parse-context? ctx)
      (begin
        (tok-ctx-expected-set! ctx '())
        (tok-ctx-raw-memo-set! ctx #f)
        (tok-ctx-lr-detected-set! ctx '())
        (tok-ctx-in-progress-set! ctx '())
        (tok-ctx-touched-lr-set! ctx '())
        (tok-ctx-rule-stack-set! ctx '())
        (tok-ctx-max-rule-stack-set! ctx '()))))

(define-record-type <tok-memo-entry>
  (%make-tok-memo-entry status val end-pos growing? lr-deps)
  tok-memo-entry?
  (status   tok-memo-status   tok-memo-status-set!)
  (val      tok-memo-val      tok-memo-val-set!)
  (end-pos  tok-memo-end-pos  tok-memo-end-pos-set!)
  (growing? tok-memo-growing? tok-memo-growing?-set!)
  (lr-deps  tok-memo-lr-deps  tok-memo-lr-deps-set!))

(define make-tok-memo-entry
  (case-lambda
    ((status val end-pos)
     (%make-tok-memo-entry status val end-pos #f '()))
    ((status val end-pos growing?)
     (%make-tok-memo-entry status val end-pos growing? '()))
    ((status val end-pos growing? lr-deps)
     (%make-tok-memo-entry status val end-pos growing? lr-deps))))

;;; -----------------------------------------------------------------------
;;; 3. Context Memoization & Error Tracking Helpers
;;; -----------------------------------------------------------------------

(define (tok-ctx-update-max-pos! ctx pos expected-label)
  (if (not (tok-ctx-suppress-err? ctx))
      (let ((curr-max (tok-ctx-max-pos ctx)))
        (cond
          ((> pos curr-max)
           (tok-ctx-max-pos-set! ctx pos)
           (tok-ctx-expected-set! ctx (list expected-label))
           (tok-ctx-max-rule-stack-set! ctx (reverse (tok-ctx-rule-stack ctx))))
          ((= pos curr-max)
           (let ((exp (tok-ctx-expected ctx)))
             (if (and (< (length exp) *peg-tok-max-expected*)
                      (not (member expected-label exp)))
                 (tok-ctx-expected-set! ctx (cons expected-label exp)))
             (if (and (null? (tok-ctx-max-rule-stack ctx))
                      (pair? (tok-ctx-rule-stack ctx)))
                 (tok-ctx-max-rule-stack-set! ctx (reverse (tok-ctx-rule-stack ctx))))))))))

(define (tok-ctx-memo-ref ctx rule pos)
  (let* ((vec (tok-ctx-memo ctx))
         (gen (tok-ctx-memo-gen ctx))
         (idx (bitwise-and pos *peg-tok-memo-mask*))
         (slot (vector-ref vec idx)))
    (if (and (pair? slot) (= (car slot) gen))
        (let loop ((xs (cdr slot)))
          (cond
            ((null? xs) #f)
            ((and (= (caar xs) pos) (eq? (cadar xs) rule))
             (cddar xs))
            (else (loop (cdr xs)))))
        #f)))

(define (tok-ctx-memo-set! ctx rule pos entry)
  (let* ((vec (tok-ctx-memo ctx))
         (gen (tok-ctx-memo-gen ctx))
         (idx (bitwise-and pos *peg-tok-memo-mask*))
         (slot (vector-ref vec idx)))
    (if (and (pair? slot) (= (car slot) gen))
        (let loop ((xs (cdr slot)))
          (cond
            ((null? xs)
             (set-cdr! slot (cons (cons pos (cons rule entry)) (cdr slot))))
            ((and (= (caar xs) pos) (eq? (cadar xs) rule))
             (set-cdr! (cdar xs) entry))
            (else (loop (cdr xs)))))
        (vector-set! vec idx (cons gen (list (cons pos (cons rule entry))))))))

(define (%tok-filter-out-key lst target-key)
  (let loop ((xs lst) (acc '()))
    (cond
      ((null? xs) acc)
      ((equal? (car xs) target-key) (loop (cdr xs) acc))
      (else (loop (cdr xs) (cons (car xs) acc))))))

(define (tok-ctx-touched-lr-add! ctx key)
  (let ((cur (tok-ctx-touched-lr ctx)))
    (if (not (member key cur))
        (tok-ctx-touched-lr-set! ctx (cons key cur)))))

(define (tok-ctx-touched-lr-merge! ctx keys)
  (let loop ((ks keys))
    (if (pair? ks)
        (begin
          (tok-ctx-touched-lr-add! ctx (car ks))
          (loop (cdr ks))))))

(define (tok-ctx-lr-detected? ctx key)
  (if (member key (tok-ctx-lr-detected ctx)) #t #f))

(define (tok-ctx-lr-detected-add! ctx key)
  (let ((lr (tok-ctx-lr-detected ctx)))
    (if (not (member key lr))
        (tok-ctx-lr-detected-set! ctx (cons key lr)))))

(define (tok-ctx-lr-detected-delete! ctx key)
  (tok-ctx-lr-detected-set! ctx (%tok-filter-out-key (tok-ctx-lr-detected ctx) key)))

(define (tok-ctx-in-progress? ctx key)
  (if (member key (tok-ctx-in-progress ctx)) #t #f))

(define (tok-ctx-in-progress-add! ctx key)
  (let ((inp (tok-ctx-in-progress ctx)))
    (if (not (member key inp))
        (tok-ctx-in-progress-set! ctx (cons key inp)))))

(define (tok-ctx-in-progress-delete! ctx key)
  (tok-ctx-in-progress-set! ctx (%tok-filter-out-key (tok-ctx-in-progress ctx) key)))

(define (tok-ctx-clear-lr-dependent-memo! ctx pos current-key)
  (let* ((vec (tok-ctx-memo ctx))
         (gen (tok-ctx-memo-gen ctx))
         (curr-rule (car current-key))
         (idx (bitwise-and pos *peg-tok-memo-mask*))
         (slot (vector-ref vec idx)))
    (if (and (pair? slot) (= (car slot) gen))
        (let loop ((lst (cdr slot)) (acc '()))
          (if (null? lst)
              (set-cdr! slot acc)
              (let* ((item (car lst))
                     (ipos (car item))
                     (rname (cadr item))
                     (entry (cddr item)))
                (if (and (= ipos pos)
                         (not (eq? rname curr-rule))
                         (pair? (tok-memo-lr-deps entry)))
                    (loop (cdr lst) acc)
                    (loop (cdr lst) (cons item acc)))))))))

;;; -----------------------------------------------------------------------
;;; 4. Primitive Token Combinators (Double CPS)
;;; Parser signature: (lambda (ctx pos sk fk) ...)
;;;   sk: (lambda (val next-pos fk) ...)
;;;   fk: (lambda () ...)
;;; -----------------------------------------------------------------------

(define (peg-tok:kind kind)
  (let ((err-label (symbol->string kind)))
    (lambda (ctx pos sk fk)
      (if (< pos (tok-ctx-length ctx))
          (let ((tok (vector-ref (tok-ctx-tokens ctx) pos)))
            (if (eq? (peg-token-kind tok) kind)
                (sk tok (+ pos 1) fk)
                (begin
                  (tok-ctx-update-max-pos! ctx pos err-label)
                  (fk))))
          (begin
            (tok-ctx-update-max-pos! ctx pos err-label)
            (fk))))))

(define (peg-tok:lit val-str)
  (let ((err-label (string-append "'" (string-append val-str "'"))))
    (lambda (ctx pos sk fk)
      (if (< pos (tok-ctx-length ctx))
          (let* ((tok (vector-ref (tok-ctx-tokens ctx) pos))
                 (v (peg-token-value tok)))
            (if (and (string? v) (string=? v val-str))
                (sk tok (+ pos 1) fk)
                (begin
                  (tok-ctx-update-max-pos! ctx pos err-label)
                  (fk))))
          (begin
            (tok-ctx-update-max-pos! ctx pos err-label)
            (fk))))))

(define (peg-tok:kind+lit kind val-str)
  (let ((err-label (string-append (symbol->string kind)
                                   (string-append ":" val-str))))
    (lambda (ctx pos sk fk)
      (if (< pos (tok-ctx-length ctx))
          (let* ((tok (vector-ref (tok-ctx-tokens ctx) pos))
                 (v (peg-token-value tok)))
            (if (and (eq? (peg-token-kind tok) kind)
                     (string? v)
                     (string=? v val-str))
                (sk tok (+ pos 1) fk)
                (begin
                  (tok-ctx-update-max-pos! ctx pos err-label)
                  (fk))))
          (begin
            (tok-ctx-update-max-pos! ctx pos err-label)
            (fk))))))

(define (peg-tok:soft-kw kw-str)
  (let ((err-label (string-append "soft-kw:" kw-str)))
    (lambda (ctx pos sk fk)
      (if (< pos (tok-ctx-length ctx))
          (let* ((tok (vector-ref (tok-ctx-tokens ctx) pos))
                 (v (peg-token-value tok)))
            (if (and (eq? (peg-token-kind tok) 'NAME)
                     (string? v)
                     (string=? v kw-str))
                (sk tok (+ pos 1) fk)
                (begin
                  (tok-ctx-update-max-pos! ctx pos err-label)
                  (fk))))
          (begin
            (tok-ctx-update-max-pos! ctx pos err-label)
            (fk))))))

(define (peg-tok:pred pred-fn label)
  (lambda (ctx pos sk fk)
    (if (< pos (tok-ctx-length ctx))
        (let ((tok (vector-ref (tok-ctx-tokens ctx) pos)))
          (if (pred-fn tok)
              (sk tok (+ pos 1) fk)
              (begin
                (tok-ctx-update-max-pos! ctx pos label)
                (fk))))
        (begin
          (tok-ctx-update-max-pos! ctx pos label)
          (fk)))))

(define (peg-tok:eof)
  (lambda (ctx pos sk fk)
    (let ((len (tok-ctx-length ctx)))
      (cond
        ((>= pos len)
         (sk 'eof pos fk))
        ((eq? (peg-token-kind (vector-ref (tok-ctx-tokens ctx) pos)) 'ENDMARKER)
         (sk (vector-ref (tok-ctx-tokens ctx) pos) (+ pos 1) fk))
        (else
         (tok-ctx-update-max-pos! ctx pos "end of input")
         (fk))))))

(define (peg-tok:cut)
  (lambda (ctx pos sk fk)
    (tok-ctx-cut?-set! ctx #t)
    (sk 'cut pos fk)))

;;; -----------------------------------------------------------------------
;;; 5. Structural Combinators (Seq, Alt w/ Cut, Opt, Star, Plus, Preds, Gather)
;;; -----------------------------------------------------------------------

(define (peg-tok:seq-list parsers)
  (if (null? parsers)
      (lambda (ctx pos sk fk) (sk '() pos fk))
      (let ((head (car parsers))
            (tail (peg-tok:seq-list (cdr parsers))))
        (lambda (ctx pos sk fk)
          (head ctx pos
                (lambda (v1 pos1 fk1)
                  (tail ctx pos1
                        (lambda (vrest pos2 fk2)
                          (sk (cons v1 vrest) pos2 fk2))
                        fk1))
                fk)))))

(define peg-tok:seq
  (case-lambda
    ((p1) (peg-tok:seq-list (list p1)))
    ((p1 p2) (peg-tok:seq-list (list p1 p2)))
    ((p1 p2 p3) (peg-tok:seq-list (list p1 p2 p3)))
    ((p1 p2 p3 p4) (peg-tok:seq-list (list p1 p2 p3 p4)))
    ((p1 p2 p3 p4 p5) (peg-tok:seq-list (list p1 p2 p3 p4 p5)))
    ((p1 p2 p3 p4 p5 p6) (peg-tok:seq-list (list p1 p2 p3 p4 p5 p6)))))

(define (peg-tok:alt-list parsers)
  (if (null? parsers)
      (lambda (ctx pos sk fk) (fk))
      (lambda (ctx pos sk fk)
        (let ((outer-cut (tok-ctx-cut? ctx)))
          (let try ((ps parsers))
            (if (null? ps)
                (begin
                  (tok-ctx-cut?-set! ctx outer-cut)
                  (fk))
                (begin
                  (tok-ctx-cut?-set! ctx #f)
                  ((car ps) ctx pos
                   (lambda (v next-pos fk-inner)
                     (tok-ctx-cut?-set! ctx outer-cut)
                     (sk v next-pos fk-inner))
                   (lambda ()
                     (if (tok-ctx-cut? ctx)
                         (begin
                           ;; Propagate committed cut: abort remaining alternatives
                           (tok-ctx-cut?-set! ctx outer-cut)
                           (fk))
                         (try (cdr ps))))))))))))

(define peg-tok:alt
  (case-lambda
    ((p1) (peg-tok:alt-list (list p1)))
    ((p1 p2) (peg-tok:alt-list (list p1 p2)))
    ((p1 p2 p3) (peg-tok:alt-list (list p1 p2 p3)))
    ((p1 p2 p3 p4) (peg-tok:alt-list (list p1 p2 p3 p4)))
    ((p1 p2 p3 p4 p5) (peg-tok:alt-list (list p1 p2 p3 p4 p5)))
    ((p1 p2 p3 p4 p5 p6) (peg-tok:alt-list (list p1 p2 p3 p4 p5 p6)))))

(define (peg-tok:opt p)
  (lambda (ctx pos sk fk)
    (let ((saved-cut (tok-ctx-cut? ctx)))
      (tok-ctx-cut?-set! ctx #f)
      (p ctx pos
         (lambda (v next-pos fk1)
           (tok-ctx-cut?-set! ctx saved-cut)
           (sk v next-pos fk1))
         (lambda ()
           (let ((cut-now? (tok-ctx-cut? ctx)))
             (tok-ctx-cut?-set! ctx saved-cut)
             (if cut-now?
                 (fk)
                 (sk #f pos fk))))))))

(define (peg-tok:star p)
  (lambda (ctx pos sk fk)
    (let ((saved-cut (tok-ctx-cut? ctx)))
      (let loop ((curr-pos pos) (acc '()))
        (tok-ctx-cut?-set! ctx #f)
        (p ctx curr-pos
           (lambda (v next-pos fk1)
             (tok-ctx-cut?-set! ctx saved-cut)
             (if (> next-pos curr-pos)
                 (loop next-pos (cons v acc))
                 ;; Zero-progress guard prevents infinite loops on nullable inner parsers
                 (sk (reverse acc) curr-pos fk)))
           (lambda ()
             (let ((cut-now? (tok-ctx-cut? ctx)))
               (tok-ctx-cut?-set! ctx saved-cut)
               (if cut-now?
                   (fk)
                   (sk (reverse acc) curr-pos fk)))))))))

(define (peg-tok:plus p)
  (let ((rest (peg-tok:star p)))
    (lambda (ctx pos sk fk)
      (p ctx pos
         (lambda (v1 next-pos fk1)
           (if (> next-pos pos)
               (rest ctx next-pos
                     (lambda (vs end-pos fk2)
                       (sk (cons v1 vs) end-pos fk2))
                     fk1)
               (sk (list v1) next-pos fk1)))
         fk))))

(define (peg-tok:and p)
  (lambda (ctx pos sk fk)
    (let ((saved-suppress (tok-ctx-suppress-err? ctx))
          (saved-cut (tok-ctx-cut? ctx)))
      (tok-ctx-suppress-err?-set! ctx #t)
      (tok-ctx-cut?-set! ctx #f)
      (p ctx pos
         (lambda (v next-pos fk1)
           (tok-ctx-suppress-err?-set! ctx saved-suppress)
           (tok-ctx-cut?-set! ctx saved-cut)
           (sk v pos fk))
         (lambda ()
           (tok-ctx-suppress-err?-set! ctx saved-suppress)
           (tok-ctx-cut?-set! ctx saved-cut)
           (fk))))))

(define (peg-tok:not p)
  (lambda (ctx pos sk fk)
    (let ((saved-suppress (tok-ctx-suppress-err? ctx))
          (saved-cut (tok-ctx-cut? ctx)))
      (tok-ctx-suppress-err?-set! ctx #t)
      (tok-ctx-cut?-set! ctx #f)
      (p ctx pos
         (lambda (v next-pos fk1)
           (tok-ctx-suppress-err?-set! ctx saved-suppress)
           (tok-ctx-cut?-set! ctx saved-cut)
           (fk))
         (lambda ()
           (tok-ctx-suppress-err?-set! ctx saved-suppress)
           (tok-ctx-cut?-set! ctx saved-cut)
           (sk #t pos fk))))))

(define (peg-tok:gather sep elem one-or-more?)
  (let ((tail-p (peg-tok:star
                 (peg-tok:map (lambda (pair) (cadr pair))
                              (peg-tok:seq sep elem)))))
    (if one-or-more?
        (lambda (ctx pos sk fk)
          (elem ctx pos
                (lambda (first next-pos fk1)
                  (tail-p ctx next-pos
                          (lambda (rest end-pos fk2)
                            (sk (cons first rest) end-pos fk2))
                          fk1))
                fk))
        (lambda (ctx pos sk fk)
          (elem ctx pos
                (lambda (first next-pos fk1)
                  (tail-p ctx next-pos
                          (lambda (rest end-pos fk2)
                            (sk (cons first rest) end-pos fk2))
                          fk1))
                (lambda ()
                  (sk '() pos fk)))))))

(define (peg-tok:map fn p)
  (lambda (ctx pos sk fk)
    (p ctx pos
       (lambda (v next-pos fk1)
         (sk (fn v) next-pos fk1))
       fk)))

;;; -----------------------------------------------------------------------
;;; 6. Packrat Memoization & Warth Direct/Indirect Left-Recursion Rule
;;; -----------------------------------------------------------------------

(define (%tok-eval-once p ctx pos)
  (let ((result (cons #f #f)))
    (p ctx pos
       (lambda (val end-pos fk1)
         (set-car! result #t)
         (set-cdr! result (cons val end-pos)))
       (lambda ()
         (set-car! result #f)
         (set-cdr! result #f)))
    result))

(define (peg-tok:rule rule-name parser-thunk)
  (lambda (ctx pos sk fk)
    (let ((d (tok-ctx-depth ctx)))
      (if (>= d (tok-ctx-max-depth ctx))
          (raise (list 'peg-tok-depth-limit rule-name pos))
          (let ((key (cons rule-name pos))
                (cached (tok-ctx-memo-ref ctx rule-name pos)))
            (cond
              (cached
               (let ((st (tok-memo-status cached))
                     (deps (tok-memo-lr-deps cached)))
                 (cond
                   ((eq? st 'in-progress)
                    (tok-ctx-lr-detected-add! ctx key)
                    (tok-ctx-touched-lr-add! ctx key)
                    (if (tok-memo-growing? cached)
                        (sk (tok-memo-val cached) (tok-memo-end-pos cached) fk)
                        (fk)))
                   ((eq? st 'done)
                    (if (pair? deps)
                        (tok-ctx-touched-lr-merge! ctx deps))
                    (sk (tok-memo-val cached) (tok-memo-end-pos cached) fk))
                   (else
                    (if (pair? deps)
                        (tok-ctx-touched-lr-merge! ctx deps))
                    (fk)))))
              (else
               (let ((outer-touched (tok-ctx-touched-lr ctx))
                     (outer-stack (tok-ctx-rule-stack ctx))
                     (outer-cut (tok-ctx-cut? ctx))
                     (p (parser-thunk)))
                 (tok-ctx-depth-set! ctx (+ d 1))
                 (tok-ctx-rule-stack-set! ctx (cons rule-name outer-stack))
                 (tok-ctx-touched-lr-set! ctx '())
                 (tok-ctx-in-progress-add! ctx key)
                 (tok-ctx-cut?-set! ctx #f)
                 (tok-ctx-memo-set! ctx rule-name pos
                                    (make-tok-memo-entry 'in-progress #f pos #f '()))
                 (let ((res (%tok-eval-once p ctx pos)))
                   (tok-ctx-depth-set! ctx d)
                   (tok-ctx-rule-stack-set! ctx outer-stack)
                   (tok-ctx-cut?-set! ctx outer-cut)
                   (if (tok-ctx-lr-detected? ctx key)
                       ;; Seed-growing loop for direct or indirect left-recursion
                       (begin
                         (tok-ctx-lr-detected-delete! ctx key)
                         (if (car res)
                             (let grow ((best-val (cadr res))
                                        (best-pos (cddr res)))
                               (tok-ctx-memo-set! ctx rule-name pos
                                                  (make-tok-memo-entry 'in-progress best-val best-pos #t '()))
                               (tok-ctx-clear-lr-dependent-memo! ctx pos key)
                               (tok-ctx-touched-lr-set! ctx '())
                               (tok-ctx-depth-set! ctx (+ d 1))
                               (tok-ctx-rule-stack-set! ctx (cons rule-name outer-stack))
                               (tok-ctx-cut?-set! ctx #f)
                               (let ((next-res (%tok-eval-once p ctx pos)))
                                 (tok-ctx-depth-set! ctx d)
                                 (tok-ctx-rule-stack-set! ctx outer-stack)
                                 (tok-ctx-cut?-set! ctx outer-cut)
                                 (if (and (car next-res) (> (cddr next-res) best-pos))
                                     (grow (cadr next-res) (cddr next-res))
                                     (let ((ext-deps (%tok-filter-out-key (tok-ctx-touched-lr ctx) key)))
                                       (tok-ctx-in-progress-delete! ctx key)
                                       (tok-ctx-memo-set! ctx rule-name pos
                                                          (make-tok-memo-entry 'done best-val best-pos #f ext-deps))
                                       (tok-ctx-touched-lr-set! ctx outer-touched)
                                       (if (pair? ext-deps)
                                           (tok-ctx-touched-lr-merge! ctx ext-deps))
                                       (sk best-val best-pos fk)))))
                             (let ((ext-deps (%tok-filter-out-key (tok-ctx-touched-lr ctx) key)))
                               (tok-ctx-in-progress-delete! ctx key)
                               (tok-ctx-memo-set! ctx rule-name pos
                                                  (make-tok-memo-entry 'fail #f pos #f ext-deps))
                               (tok-ctx-touched-lr-set! ctx outer-touched)
                               (if (pair? ext-deps)
                                   (tok-ctx-touched-lr-merge! ctx ext-deps))
                               (fk))))
                       ;; Standard memoized rule without LR at this position
                       (let* ((cur-touched (tok-ctx-touched-lr ctx))
                              (ext-deps (if (null? cur-touched)
                                            '()
                                            (%tok-filter-out-key cur-touched key))))
                         (tok-ctx-in-progress-delete! ctx key)
                         (if (car res)
                             (tok-ctx-memo-set! ctx rule-name pos
                                                (make-tok-memo-entry 'done (cadr res) (cddr res) #f ext-deps))
                             (tok-ctx-memo-set! ctx rule-name pos
                                                (make-tok-memo-entry 'fail #f pos #f ext-deps)))
                         (tok-ctx-touched-lr-set! ctx outer-touched)
                         (if (pair? ext-deps)
                             (tok-ctx-touched-lr-merge! ctx ext-deps))
                         (if (car res)
                             (sk (cadr res) (cddr res) fk)
                             (fk)))))))))))))

;;; -----------------------------------------------------------------------
;;; 7. Entry Points & CWE-117 Sanitized Error Diagnostics
;;; -----------------------------------------------------------------------

(define (%peg-tok-sanitize-char ch)
  (let ((code (char->integer ch)))
    (cond
      ((char=? ch #\tab) " ")
      ((or (and (>= code 32) (<= code 126))
           (>= code 128))
       (string ch))
      (else "?"))))

(define (%peg-tok-sanitize-string str)
  (let* ((s (if (string? str) str (if (symbol? str) (symbol->string str) "?")))
         (len (string-length s)))
    (let loop ((i 0) (acc '()))
      (if (>= i len)
          (apply string-append (reverse acc))
          (loop (+ i 1) (cons (%peg-tok-sanitize-char (string-ref s i)) acc))))))

(define (%peg-tok-join-strings xs sep)
  (if (null? xs)
      ""
      (let loop ((rest (cdr xs)) (acc (list (car xs))))
        (if (null? rest)
            (apply string-append (reverse acc))
            (loop (cdr rest) (cons (car rest) (cons sep acc)))))))

(define peg-tok:parse-partial
  (case-lambda
    ((parser tokens)
     (peg-tok:parse-partial parser tokens "<input>"))
    ((parser tokens file)
     (let ((ctx (make-tok-parse-context tokens file)))
       (parser ctx 0
               (lambda (val next-pos fk)
                 (tok-ctx-release! ctx)
                 (cons val next-pos))
               (lambda ()
                 (tok-ctx-release! ctx)
                 #f))))))

(define (%peg-tok-at-end? ctx end-pos)
  (let ((len (tok-ctx-length ctx))
        (vec (tok-ctx-tokens ctx)))
    (let loop ((i end-pos))
      (cond
        ((>= i len) #t)
        ((eq? (peg-token-kind (vector-ref vec i)) 'ENDMARKER)
         (loop (+ i 1)))
        (else #f)))))

(define peg-tok:parse-result
  (case-lambda
    ((parser tokens)
     (peg-tok:parse-result parser tokens "<input>" *peg-tok-default-max-depth*))
    ((parser tokens file)
     (peg-tok:parse-result parser tokens file *peg-tok-default-max-depth*))
    ((parser tokens file max-depth)
     (let ((ctx (make-tok-parse-context tokens file max-depth)))
       (parser ctx 0
               (lambda (val end-pos fk)
                 (if (%peg-tok-at-end? ctx end-pos)
                     (begin
                       (tok-ctx-release! ctx)
                       (list 'ok val end-pos))
                     (let* ((vec (tok-ctx-tokens ctx))
                            (len (tok-ctx-length ctx))
                            (tok-idx (if (< end-pos len) end-pos (- len 1)))
                            (line (if (and (>= tok-idx 0) (< tok-idx len))
                                      (peg-token-line (vector-ref vec tok-idx))
                                      1))
                            (col (if (and (>= tok-idx 0) (< tok-idx len))
                                     (peg-token-col (vector-ref vec tok-idx))
                                     1)))
                       (tok-ctx-release! ctx)
                       (list 'err line col end-pos '("end of input") '()))))
               (lambda ()
                 (let* ((vec (tok-ctx-tokens ctx))
                        (len (tok-ctx-length ctx))
                        (err-pos (tok-ctx-max-pos ctx))
                        (tok-idx (cond
                                   ((<= len 0) -1)
                                   ((>= err-pos len) (- len 1))
                                   (else err-pos)))
                        (line (if (>= tok-idx 0)
                                  (peg-token-line (vector-ref vec tok-idx))
                                  1))
                        (col (if (>= tok-idx 0)
                                 (peg-token-col (vector-ref vec tok-idx))
                                 1))
                        (raw-exp (reverse (tok-ctx-expected ctx)))
                        (exp (if (null? raw-exp) '("valid token") raw-exp))
                        (rstack (tok-ctx-max-rule-stack ctx)))
                   (tok-ctx-release! ctx)
                   (list 'err line col err-pos exp rstack))))))))

(define (peg-tok:format-error err-obj)
  (if (not (and (pair? err-obj) (eq? (car err-obj) 'err)))
      (error "Invalid token PEG error object for peg-tok:format-error" err-obj))
  (let* ((line (list-ref err-obj 1))
         (col (list-ref err-obj 2))
         (expected (list-ref err-obj 4))
         (rstack (list-ref err-obj 5))
         (exp-str (%peg-tok-join-strings
                   (map (lambda (e) (%peg-tok-sanitize-string e)) expected)
                   ", "))
         (rule-ctx (if (null? rstack)
                       ""
                       (string-append
                        " (in rule "
                        (string-append
                         (%peg-tok-join-strings
                          (map (lambda (r) (%peg-tok-sanitize-string r)) rstack)
                          " -> ")
                         ")")))))
    (string-append
     (number->string line)
     (string-append
      ":"
      (string-append
       (number->string col)
       (string-append ": expected " (string-append exp-str rule-ctx)))))))
