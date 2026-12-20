;;; =======================================================================
;;; Proteus Standard Library: Structure-Aware Monotonic Shrinker
;;; Conforms to DSN-33-04 & Issues #996 (THREAT-996-1), #1179
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================
;;; Pure Scheme, self-hosting subset safe (boxed step budget, no local set!,
;;; binary +/-/* only, no first-class car/cdr, no abs).
;;; =======================================================================

;; ---------------------------------------------------------------------
;; §1. Size Metric & Bounded Candidate Evaluation
;; ---------------------------------------------------------------------

(define (%shrink-abs x)
  (if (< x 0) (- 0 x) x))

(define (%shrink-improved? orig shrunk)
  (let ((orig-sz (shrink-sexpr-size orig))
        (new-sz (shrink-sexpr-size shrunk)))
    (or (< new-sz orig-sz)
        (and (integer? orig) (exact? orig)
             (integer? shrunk) (exact? shrunk)
             (< (%shrink-abs shrunk) (%shrink-abs orig))))))

(define (shrink-sexpr-size expr)
  (cond
    ((pair? expr)
     (let loop ((xs expr) (acc 1))
       (cond
         ((null? xs) acc)
         ((pair? xs) (loop (cdr xs) (+ acc (shrink-sexpr-size (car xs)))))
         (else (+ acc 1)))))
    ((vector? expr)
     (let ((len (vector-length expr)))
       (let loop ((i 0) (acc 1))
         (if (< i len)
             (loop (+ i 1) (+ acc (shrink-sexpr-size (vector-ref expr i))))
             acc))))
    ((string? expr) (+ 1 (string-length expr)))
    ((bytevector? expr) (+ 1 (bytevector-length expr)))
    (else 1)))

(define (%shrink-try-candidate cand best best-size fail-pred? valid-pred? steps-box max-steps)
  (if (>= (car steps-box) max-steps)
      #f
      (let ((cand-size (shrink-sexpr-size cand)))
        (if (>= cand-size best-size)
            #f
            (begin
              (set-car! steps-box (+ (car steps-box) 1))
              (if (and (valid-pred? cand) (fail-pred? cand))
                  cand
                  #f))))))

(define (%shrink-list-take xs k)
  (if (or (<= k 0) (null? xs))
      '()
      (cons (car xs) (%shrink-list-take (cdr xs) (- k 1)))))

(define (%shrink-list-drop xs k)
  (if (or (<= k 0) (null? xs))
      xs
      (%shrink-list-drop (cdr xs) (- k 1))))

(define (%shrink-replace-nth xs idx val)
  (if (null? xs)
      '()
      (if (= idx 0)
          (cons val (cdr xs))
          (cons (car xs) (%shrink-replace-nth (cdr xs) (- idx 1) val)))))

(define (%shrink-vector->list vec)
  (let ((len (vector-length vec)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (vector-ref vec i) acc))))))

(define (%shrink-bytevector->list bv)
  (let ((len (bytevector-length bv)))
    (let loop ((i (- len 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (bytevector-u8-ref bv i) acc))))))

(define (%shrink-list->bytevector xs)
  (let* ((len (length xs))
         (bv (make-bytevector len)))
    (let loop ((i 0) (rest xs))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i (car rest))
            (loop (+ i 1) (cdr rest)))
          bv))))

;; ---------------------------------------------------------------------
;; §2. Scalar, Sequence & Structural Shrinkers
;; ---------------------------------------------------------------------

(define (shrink-scalar-int n fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (and (integer? n) (exact? n))) (= n 0) (>= (car steps-box) max-steps))
      n
      (if (and (< (car steps-box) max-steps)
               (begin
                 (set-car! steps-box (+ (car steps-box) 1))
                 (and (valid-pred? 0) (fail-pred? 0))))
          0
          ;; Binary search toward 0 for O(log |n|) exact minimal integer shrinking
          (let bsearch ((good 0) (bad n))
            (if (>= (car steps-box) max-steps)
                bad
                (let ((diff (- bad good)))
                  (if (<= (%shrink-abs diff) 1)
                      bad
                      (let ((mid (+ good (quotient diff 2))))
                        (if (or (= mid good) (= mid bad))
                            bad
                            (begin
                              (set-car! steps-box (+ (car steps-box) 1))
                              (if (and (valid-pred? mid) (fail-pred? mid))
                                  (bsearch good mid)
                                  (bsearch mid bad))))))))))))

(define (%shrink-ddmin-split xs n)
  (let* ((len (length xs))
         (chunk (let ((q (quotient len n))) (if (< q 1) 1 q))))
    (let loop ((rem xs) (chunks '()))
      (if (null? rem)
          (reverse chunks)
          (let ((head (%shrink-list-take rem chunk))
                (tail (%shrink-list-drop rem chunk)))
            (loop tail (cons head chunks)))))))

(define (%shrink-ddmin-complement chunks skip-idx)
  (let loop ((cs chunks) (i 0) (acc '()))
    (if (null? cs)
        acc
        (if (= i skip-idx)
            (loop (cdr cs) (+ i 1) acc)
            (loop (cdr cs) (+ i 1) (append acc (car cs)))))))

(define (shrink-ddmin-list items fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (list? items)) (<= (length items) 1) (>= (car steps-box) max-steps))
      items
      (let loop ((cur items) (granularity 2))
        (let ((len (length cur)))
          (if (or (<= len 1) (>= (car steps-box) max-steps))
              cur
              (let ((chunks (%shrink-ddmin-split cur (if (> granularity len) len granularity))))
                (let check-chunks ((idx 0))
                  (if (< idx (length chunks))
                      (let ((c (list-ref chunks idx)))
                        (if (and (< (car steps-box) max-steps)
                                 (begin
                                   (set-car! steps-box (+ (car steps-box) 1))
                                   (and (valid-pred? c) (fail-pred? c))))
                            (loop c 2)
                            (check-chunks (+ idx 1))))
                      (let check-comp ((idx 0))
                        (if (< idx (length chunks))
                            (let ((comp (%shrink-ddmin-complement chunks idx)))
                              (if (and (< (length comp) len)
                                       (< (car steps-box) max-steps)
                                       (begin
                                         (set-car! steps-box (+ (car steps-box) 1))
                                         (and (valid-pred? comp) (fail-pred? comp))))
                                  (loop comp (let ((g (- (length chunks) 1))) (if (< g 2) 2 g)))
                                  (check-comp (+ idx 1))))
                            (if (< granularity len)
                                (loop cur (let ((d (* granularity 2))) (if (> d len) len d)))
                                cur)))))))))))

(define (shrink-string str fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (string? str)) (= (string-length str) 0) (>= (car steps-box) max-steps))
      str
      (let ((cur-size (shrink-sexpr-size str)))
        (let ((empty-hit (%shrink-try-candidate "" str cur-size fail-pred? valid-pred? steps-box max-steps)))
          (if empty-hit
              empty-hit
              (let* ((chars (string->list str))
                     (reduced-chars
                      (shrink-ddmin-list
                       chars
                       (lambda (cs) (fail-pred? (list->string cs)))
                       (lambda (cs) (valid-pred? (list->string cs)))
                       steps-box max-steps))
                     (base (list->string reduced-chars))
                     (blen (string-length base)))
                (if (and (= blen 1) (not (char=? (string-ref base 0) #\a)) (< (car steps-box) max-steps))
                    (begin
                      (set-car! steps-box (+ (car steps-box) 1))
                      (if (and (valid-pred? "a") (fail-pred? "a"))
                          "a"
                          base))
                    base)))))))

(define (shrink-vector vec fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (vector? vec)) (>= (car steps-box) max-steps))
      vec
      (let ((empty-hit (if (> (vector-length vec) 0)
                           (%shrink-try-candidate (make-vector 0) vec (shrink-sexpr-size vec)
                                                  fail-pred? valid-pred? steps-box max-steps)
                           #f)))
        (if empty-hit
            empty-hit
            (let* ((xs (%shrink-vector->list vec))
                   (reduced-xs
                    (shrink-ddmin-list
                     xs
                     (lambda (sub) (fail-pred? (list->vector sub)))
                     (lambda (sub) (valid-pred? (list->vector sub)))
                     steps-box max-steps))
                   (cur-box (cons reduced-xs '())))
              (let loop ((idx 0))
                (let ((cur (car cur-box)))
                  (if (and (< (car steps-box) max-steps) (< idx (length cur)))
                      (let* ((elem (list-ref cur idx))
                             (shrunk-elem
                              (shrink-value
                               elem
                               (lambda (ne) (fail-pred? (list->vector (%shrink-replace-nth cur idx ne))))
                               (lambda (ne) (valid-pred? (list->vector (%shrink-replace-nth cur idx ne))))
                               steps-box max-steps)))
                        (if (%shrink-improved? elem shrunk-elem)
                            (set-car! cur-box (%shrink-replace-nth cur idx shrunk-elem)))
                        (loop (+ idx 1))))))
              (list->vector (car cur-box)))))))

(define (shrink-bytevector bv fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (bytevector? bv)) (>= (car steps-box) max-steps))
      bv
      (let ((empty-hit (if (> (bytevector-length bv) 0)
                           (%shrink-try-candidate (make-bytevector 0) bv (shrink-sexpr-size bv)
                                                  fail-pred? valid-pred? steps-box max-steps)
                           #f)))
        (if empty-hit
            empty-hit
            (let* ((xs (%shrink-bytevector->list bv))
                   (reduced-xs
                    (shrink-ddmin-list
                     xs
                     (lambda (sub) (fail-pred? (%shrink-list->bytevector sub)))
                     (lambda (sub) (valid-pred? (%shrink-list->bytevector sub)))
                     steps-box max-steps))
                   (cur-box (cons reduced-xs '())))
              (let loop ((idx 0))
                (let ((cur (car cur-box)))
                  (if (and (< (car steps-box) max-steps) (< idx (length cur)))
                      (let* ((b (list-ref cur idx))
                             (sb (shrink-scalar-int
                                  b
                                  (lambda (nb) (and (>= nb 0) (<= nb 255)
                                                    (fail-pred? (%shrink-list->bytevector (%shrink-replace-nth cur idx nb)))))
                                  (lambda (nb) (and (>= nb 0) (<= nb 255)
                                                    (valid-pred? (%shrink-list->bytevector (%shrink-replace-nth cur idx nb)))))
                                  steps-box max-steps)))
                        (if (< (%shrink-abs sb) (%shrink-abs b))
                            (set-car! cur-box (%shrink-replace-nth cur idx sb)))
                        (loop (+ idx 1))))))
              (%shrink-list->bytevector (car cur-box)))))))

(define (%shrink-direct-children expr)
  (if (not (pair? expr))
      '()
      (let ((head (car expr))
            (args (cdr expr)))
        (cond
          ((eq? head 'if)
           (append (if (and (pair? args) (pair? (cdr args))) (list (cadr args)) '())
                   (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
                       (list (caddr args))
                       '())))
          ((memq head '(let let* letrec))
           (if (and (pair? args) (pair? (cdr args)))
               (if (symbol? (car args))
                   (if (pair? (cddr args)) (cddr args) '())
                   (cdr args))
               '()))
          ((eq? head 'begin)
           (if (list? args) args '()))
          ((memq head '(stage-now stage-later stage-lift))
           (if (and (pair? args) (null? (cdr args))) (list (car args)) '()))
          (else
           (let collect ((xs args) (acc '()))
             (if (null? xs)
                 (reverse acc)
                 (if (pair? xs)
                     (collect (cdr xs) (cons (car xs) acc))
                     (reverse acc)))))))))

(define (%shrink-sexpr-one expr fail-pred? valid-pred? steps-box max-steps)
  (let ((cur-size (shrink-sexpr-size expr)))
    (cond
      ((>= (car steps-box) max-steps) expr)
      ((and (integer? expr) (exact? expr))
       (shrink-scalar-int expr fail-pred? valid-pred? steps-box max-steps))
      ((string? expr)
       (shrink-string expr fail-pred? valid-pred? steps-box max-steps))
      ((vector? expr)
       (shrink-vector expr fail-pred? valid-pred? steps-box max-steps))
      ((bytevector? expr)
       (shrink-bytevector expr fail-pred? valid-pred? steps-box max-steps))
      ((not (pair? expr)) expr)
      (else
       ;; Stage A: Atom replacements (0, 1, #f) and direct child promotion
       (let* ((atom-cands (list 0 1 #f))
              (child-cands (%shrink-direct-children expr))
              (all-cands (append atom-cands child-cands))
              (picked
               (let loop ((cs all-cands))
                 (if (null? cs)
                     #f
                     (let ((hit (%shrink-try-candidate (car cs) expr cur-size fail-pred? valid-pred? steps-box max-steps)))
                       (if hit hit (loop (cdr cs))))))))
         (if picked
             picked
             ;; Stage B: ddmin over `begin` / `let` binding lists or recursively shrink each element
             (let ((best-box (cons expr '())))
               (if (and (eq? (car expr) 'begin) (list? (cdr expr)) (> (length (cdr expr)) 1))
                   (let ((reduced (shrink-ddmin-list
                                   (cdr expr)
                                   (lambda (sub) (fail-pred? (cons 'begin sub)))
                                   (lambda (sub) (valid-pred? (cons 'begin sub)))
                                   steps-box max-steps)))
                     (if (< (length reduced) (length (cdr expr)))
                         (set-car! best-box (if (= (length reduced) 1) (car reduced) (cons 'begin reduced))))))
               (if (and (memq (car (car best-box)) '(let let* letrec))
                        (pair? (cdr (car best-box)))
                        (list? (cadr (car best-box)))
                        (> (length (cadr (car best-box))) 1))
                   (let* ((e0 (car best-box))
                          (op (car e0))
                          (bs (cadr e0))
                          (tail (cddr e0))
                          (reduced-bs (shrink-ddmin-list
                                       bs
                                       (lambda (sub) (fail-pred? (cons op (cons sub tail))))
                                       (lambda (sub) (valid-pred? (cons op (cons sub tail))))
                                       steps-box max-steps)))
                     (if (< (length reduced-bs) (length bs))
                         (set-car! best-box (cons op (cons reduced-bs tail))))))
               ;; Stage C: Shrink child subtrees in context
               (let cloop ((idx 1))
                 (let ((cur (car best-box)))
                   (if (and (< (car steps-box) max-steps)
                            (list? cur)
                            (< idx (length cur)))
                       (let* ((child (list-ref cur idx))
                              (shrunk-child
                               (%shrink-sexpr-one
                                child
                                (lambda (nc) (fail-pred? (%shrink-replace-nth cur idx nc)))
                                (lambda (nc) (valid-pred? (%shrink-replace-nth cur idx nc)))
                                steps-box max-steps)))
                         (if (< (shrink-sexpr-size shrunk-child) (shrink-sexpr-size child))
                             (set-car! best-box (%shrink-replace-nth cur idx shrunk-child)))
                         (cloop (+ idx 1))))))
               (car best-box))))))))

(define (shrink-sexpr expr fail-pred? valid-pred? steps-box max-steps)
  (let loop ((cur expr))
    (if (>= (car steps-box) max-steps)
        cur
        (let ((nxt (%shrink-sexpr-one cur fail-pred? valid-pred? steps-box max-steps)))
          (if (< (shrink-sexpr-size nxt) (shrink-sexpr-size cur))
              (loop nxt)
              cur)))))

(define (shrink-value val fail-pred? valid-pred? steps-box max-steps)
  (cond
    ((>= (car steps-box) max-steps) val)
    ((and (integer? val) (exact? val))
     (shrink-scalar-int val fail-pred? valid-pred? steps-box max-steps))
    ((string? val)
     (shrink-string val fail-pred? valid-pred? steps-box max-steps))
    ((vector? val)
     (shrink-vector val fail-pred? valid-pred? steps-box max-steps))
    ((bytevector? val)
     (shrink-bytevector val fail-pred? valid-pred? steps-box max-steps))
    ((list? val)
     (if (and (pair? val) (symbol? (car val)))
         (shrink-sexpr val fail-pred? valid-pred? steps-box max-steps)
         (let* ((reduced (shrink-ddmin-list val fail-pred? valid-pred? steps-box max-steps))
                (cur-box (cons reduced '())))
           (let loop ((idx 0))
             (let ((cur (car cur-box)))
               (if (and (< (car steps-box) max-steps) (< idx (length cur)))
                   (let* ((elem (list-ref cur idx))
                          (se (shrink-value
                               elem
                               (lambda (ne) (fail-pred? (%shrink-replace-nth cur idx ne)))
                               (lambda (ne) (valid-pred? (%shrink-replace-nth cur idx ne)))
                               steps-box max-steps)))
                     (if (%shrink-improved? elem se)
                         (set-car! cur-box (%shrink-replace-nth cur idx se)))
                     (loop (+ idx 1))))))
           (car cur-box))))
    ((pair? val)
     (let* ((a (car val))
            (d (cdr val))
            (sa (shrink-value a
                              (lambda (na) (fail-pred? (cons na d)))
                              (lambda (na) (valid-pred? (cons na d)))
                              steps-box max-steps))
            (sd (shrink-value d
                              (lambda (nd) (fail-pred? (cons sa nd)))
                              (lambda (nd) (valid-pred? (cons sa nd)))
                              steps-box max-steps)))
       (cons sa sd)))
    (else val)))

(define (shrink-args-tuple args fail-pred? valid-pred? steps-box max-steps)
  (if (or (not (list? args)) (null? args) (>= (car steps-box) max-steps))
      args
      (let outer ((cur args))
        (let ((start-size (shrink-sexpr-size cur))
              (cur-box (cons cur '()))
              (improved-box (cons #f '())))
          (let loop ((idx 0))
            (let ((c (car cur-box)))
              (if (and (< (car steps-box) max-steps) (< idx (length c)))
                  (let* ((orig (list-ref c idx))
                         (shrunk
                          (shrink-value
                           orig
                           (lambda (nv) (fail-pred? (%shrink-replace-nth c idx nv)))
                           (lambda (nv) (valid-pred? (%shrink-replace-nth c idx nv)))
                           steps-box max-steps)))
                    (if (%shrink-improved? orig shrunk)
                        (begin
                          (set-car! cur-box (%shrink-replace-nth c idx shrunk))
                          (set-car! improved-box #t)))
                    (loop (+ idx 1))))))
          (let ((next (car cur-box)))
            (if (and (car improved-box)
                     (< (shrink-sexpr-size next) start-size)
                     (< (car steps-box) max-steps))
                (outer next)
                next))))))

;; ---------------------------------------------------------------------
;; §3. Top-Level Entry Points
;; ---------------------------------------------------------------------

(define (shrink-failing-case failing-input fail-pred? valid-pred? max-steps)
  (let* ((limit (if (and (integer? max-steps) (> max-steps 0)) max-steps 500))
         (steps-box (cons 0 '()))
         (orig-size (shrink-sexpr-size failing-input))
         (minimal
          (cond
            ((list? failing-input)
             (let ((head (if (pair? failing-input) (car failing-input) #f)))
               (if (and head (symbol? head))
                   (shrink-sexpr failing-input fail-pred? valid-pred? steps-box limit)
                   (shrink-ddmin-list failing-input fail-pred? valid-pred? steps-box limit))))
            (else
             (shrink-value failing-input fail-pred? valid-pred? steps-box limit)))))
    (list minimal orig-size (shrink-sexpr-size minimal) (car steps-box))))

(define (shrink-failing-args failing-args fail-pred? max-steps)
  (let* ((limit (if (and (integer? max-steps) (> max-steps 0)) max-steps 500))
         (steps-box (cons 0 '()))
         (orig-size (shrink-sexpr-size failing-args))
         (always-valid (lambda (x) #t))
         (pred-on-list (lambda (cand-args) (apply fail-pred? cand-args)))
         (minimal (shrink-args-tuple failing-args pred-on-list always-valid steps-box limit)))
    (list minimal orig-size (shrink-sexpr-size minimal) (car steps-box))))
