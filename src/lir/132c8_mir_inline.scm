;;; =======================================================================
;;; Pass 132c8: Shared MIR SSA Small Pure-Leaf Function Inliner
;;; Conforms to DSN-33-12 / DSN-33-13 & Issue #1298 (Phase O2)
;;; Reusable across Scheme and C99 MIR SSA pipelines with strict CWE-400
;;; budgets and Fail-Closed eligibility (single-block, pure, non-recursive).
;;; =======================================================================

(define *mir-inline-max-body-insts* (cons 16 '()))
(define *mir-inline-max-sites-per-fn* (cons 4 '()))
(define *mir-inline-max-total-sites* (cons 16 '()))

;; stats vector: #(eligible-callees sites-inlined budget-cutoffs)
(define *mir-inline-stats* (make-vector 3 0))

(define (reset-mir-inline-stats!)
  (vector-set! *mir-inline-stats* 0 0)
  (vector-set! *mir-inline-stats* 1 0)
  (vector-set! *mir-inline-stats* 2 0)
  #t)

(define (mir-inline-stats)
  (list (cons 'eligible-callees (vector-ref *mir-inline-stats* 0))
        (cons 'sites-inlined (vector-ref *mir-inline-stats* 1))
        (cons 'budget-cutoffs (vector-ref *mir-inline-stats* 2))))

(define (%mi-stat-inc! idx)
  (vector-set! *mir-inline-stats* idx (+ (vector-ref *mir-inline-stats* idx) 1)))

(define (%mi-pure-leaf-inst? inst)
  (and (pair? inst)
       (memq (car inst) '(%mov %add %raw-add %sub %raw-sub %imul %raw-mul
                          %bit-and %bit-or %bit-xor %shl %shr %sar
                          %zext %sext %trunc %neg))
       (not (%c99-m2r-tree-has? inst '%sp))
       (not (%c99-m2r-tree-has? inst '%direct-call))
       (not (%c99-m2r-tree-has? inst '%call))
       (not (%c99-m2r-tree-has? inst '%indirect-call))
       (not (%c99-m2r-tree-has? inst '%load))
       (not (%c99-m2r-tree-has? inst '%load-typed))
       (not (%c99-m2r-tree-has? inst '%store))
       (not (%c99-m2r-tree-has? inst '%store-typed))))

(define (%mi-analyze-callee fn-form)
  ;; Returns (name params body-insts ret-val) if single-block pure leaf, else #f.
  (if (not (and (pair? fn-form) (eq? (car fn-form) '%lir-function)
                (symbol? (cadr fn-form))))
      #f
      (let* ((name (cadr fn-form))
             (params-entry (assq 'params (cddr fn-form)))
             (body-entry (assq 'body (cddr fn-form)))
             (params (and params-entry (if (and (pair? (cdr params-entry)) (list? (cadr params-entry)))
                                           (cadr params-entry)
                                           '())))
             (blocks (and body-entry (cdr body-entry))))
        (if (or (not params-entry)
                (not (%mir-block-list? blocks))
                (not (= (length blocks) 1))
                (not (list? params)))
            #f
            (let* ((bnode (car blocks))
                   (bparams (caddr bnode))
                   (insts (cdddr bnode))
                   (n (length insts)))
              (if (or (pair? bparams)
                      (= n 0)
                      (> n (car *mir-inline-max-body-insts*)))
                  #f
                  (let* ((last-i (%mir-block-last-inst insts))
                         (mid (%mir-block-drop-last insts)))
                    (if (and (pair? last-i)
                             (eq? (car last-i) '%return)
                             (= (length last-i) 2)
                             (not (%mir-phys-reg-opnd? (cadr last-i)))
                             (let chk ((xs mid))
                               (or (null? xs)
                                   (and (%mi-pure-leaf-inst? (car xs))
                                        (let ((rw (%mir-inst-def-and-uses (car xs))))
                                          (and (not (eq? (car rw) name))
                                               (chk (cdr xs))))))))
                        (list name params mid (cadr last-i))
                        #f))))))))

(define (%mi-alpha-subst-opnd opnd vmap)
  (cond
    ((integer? opnd) opnd)
    ((and (pair? opnd) (memq (car opnd) '(%reg %freg)) (pair? (cdr opnd)))
     (let* ((sym (if (pair? (cddr opnd)) (caddr opnd) (cadr opnd)))
            (hit (assq sym vmap)))
       (if hit (%mir-vreg-with-sym opnd (cdr hit)) opnd)))
    ((symbol? opnd)
     (let ((hit (assq opnd vmap)))
       (if hit (cdr hit) opnd)))
    (else opnd)))

(define (%mi-alpha-rename-inst inst vmap)
  (if (not (pair? inst))
      inst
      (cons (car inst)
            (map (lambda (x) (%mi-alpha-subst-opnd x vmap)) (cdr inst)))))

(define (%mi-instantiate-callee callee args dst-opnd uid)
  ;; callee = (name params mid-insts ret-val)
  (let* ((params (cadr callee))
         (mid (caddr callee))
         (ret-val (cadddr callee))
         (sfx (string-append "_mi" (number->string uid) "_"))
         (vmap-box (cons '() '()))
         (fresh-v! (lambda (v)
                     (let ((hit (assq v (car vmap-box))))
                       (if hit
                           (cdr hit)
                           (let ((nv (string->symbol (string-append (symbol->string v) sfx))))
                             (set-car! vmap-box (cons (cons v nv) (car vmap-box)))
                             nv))))))
    ;; Map formal params to fresh vregs bound from call args
    (let* ((bind-insts
            (let bloop ((ps params) (as args) (acc '()))
              (if (or (null? ps) (null? as))
                  (reverse acc)
                  (let* ((pv (%mir-vreg-id (car ps)))
                         (nv (if pv (fresh-v! pv) (fresh-v! (string->symbol "p")))))
                    (bloop (cdr ps) (cdr as) (cons (list '%mov (%mir-vreg-with-sym (car ps) nv) (car as)) acc))))))
           ;; Collect all vregs defined inside callee body
           (body-vregs
            (let cl ((is mid) (acc '()))
              (if (null? is)
                  acc
                  (let ((d (car (%mir-inst-def-and-uses (car is)))))
                    (if d (fresh-v! d))
                    (cl (cdr is) acc)))))
           (renamed-mid (map (lambda (inst) (%mi-alpha-rename-inst inst (car vmap-box))) mid))
           (renamed-ret (%mi-alpha-subst-opnd ret-val (car vmap-box))))
      (append bind-insts
              (append renamed-mid
                      (if dst-opnd
                          (list (list '%mov dst-opnd renamed-ret))
                          '()))))))

(define (%mi-match-pure-direct-call inst)
  ;; Matches (%direct-call fn arg...) or (%mov dst (%direct-call fn arg...))
  ;; Returns (fn args dst-or-#f) or #f.
  (cond
    ((not (pair? inst)) #f)
    ((and (eq? (car inst) '%direct-call)
          (pair? (cdr inst))
          (symbol? (cadr inst)))
     (list (cadr inst) (cddr inst) #f))
    ((and (eq? (car inst) '%mov) (= (length inst) 3)
          (pair? (caddr inst))
          (eq? (caaddr inst) '%direct-call)
          (pair? (cdr (caddr inst)))
          (symbol? (cadr (caddr inst))))
     (list (cadr (caddr inst)) (cddr (caddr inst)) (cadr inst)))
    (else #f)))

(define (%mi-inline-in-blocks fn-name blocks callees total-rem-box uid-box)
  (let ((local-rem-box (cons (car *mir-inline-max-sites-per-fn*) '()))
        (changed-box (cons #f '())))
    (let ((new-blocks
           (map (lambda (b)
                  (let* ((insts (cdddr b))
                         (new-insts
                          (let iloop ((is insts) (acc '()) (fuel 2048))
                            (cond
                              ((null? is) (reverse acc))
                              ((<= fuel 0)
                               (%mi-stat-inc! 2)
                               (append (reverse acc) is))
                              (else
                               (let* ((inst (car is))
                                      (m (%mi-match-pure-direct-call inst))
                                      (callee (and m (not (eq? (car m) fn-name))
                                                   (assq (car m) callees))))
                                 (cond
                                   ((and callee
                                         (= (length (cadr m)) (length (cadr (cdr callee))))
                                         (> (car local-rem-box) 0)
                                         (> (car total-rem-box) 0))
                                    (let ((uid (car uid-box)))
                                      (set-car! uid-box (+ uid 1))
                                      (set-car! local-rem-box (- (car local-rem-box) 1))
                                      (set-car! total-rem-box (- (car total-rem-box) 1))
                                      (set-car! changed-box #t)
                                      (%mi-stat-inc! 1)
                                      (let ((inlined (%mi-instantiate-callee (cdr callee)
                                                                             (cadr m)
                                                                             (caddr m)
                                                                             uid)))
                                        (iloop (cdr is) (append (reverse inlined) acc) (- fuel 1)))))
                                   ((and callee
                                         (or (<= (car local-rem-box) 0) (<= (car total-rem-box) 0)))
                                    (%mi-stat-inc! 2)
                                    (iloop (cdr is) (cons inst acc) (- fuel 1)))
                                   (else
                                    (iloop (cdr is) (cons inst acc) (- fuel 1))))))))))
                    (if (car changed-box)
                        (cons '%block (cons (cadr b) (cons (caddr b) new-insts)))
                        b)))
                blocks)))
      (if (car changed-box) new-blocks blocks))))

(define (mir-ssa-inline-optimize ir)
  (if (not (and (pair? ir) (eq? (car ir) '%lir-program)))
      ir
      (let* ((fns-entry (assq '%lir-functions (cdr ir)))
             (fns (if fns-entry (cdr fns-entry) '()))
             (callees
              (let cloop ((fs fns) (acc '()))
                (if (null? fs)
                    acc
                    (let ((info (%mi-analyze-callee (car fs))))
                      (if info
                          (begin
                            (%mi-stat-inc! 0)
                            (cloop (cdr fs) (cons (cons (car info) info) acc)))
                          (cloop (cdr fs) acc)))))))
        (if (null? callees)
            ir
            (let ((total-rem-box (cons (car *mir-inline-max-total-sites*) '()))
                  (uid-box (cons 0 '()))
                  (changed-box (cons #f '())))
              (let* ((tx-fn
                      (lambda (fn)
                        (if (not (and (pair? fn) (memq (car fn) '(%lir-function %lir-main))))
                            fn
                            (let ((fname (if (eq? (car fn) '%lir-main) '%main (cadr fn))))
                              (let ((nr (map (lambda (sub)
                                               (if (and (pair? sub) (eq? (car sub) 'body) (%mir-block-list? (cdr sub)))
                                                   (let* ((ob (cdr sub))
                                                          (nb (%mi-inline-in-blocks fname ob callees total-rem-box uid-box)))
                                                     (if (not (eq? nb ob))
                                                         (begin (set-car! changed-box #t) (cons 'body nb))
                                                         sub))
                                                   sub))
                                             (cdr fn))))
                                (if (equal? nr (cdr fn)) fn (cons (car fn) nr)))))))
                     (out (cons '%lir-program
                                (map (lambda (part)
                                       (cond
                                         ((and (pair? part) (eq? (car part) '%lir-functions))
                                          (cons '%lir-functions (map tx-fn (cdr part))))
                                         ((and (pair? part) (eq? (car part) '%lir-main))
                                          (tx-fn part))
                                         (else part)))
                                     (cdr ir)))))
                (if (car changed-box) out ir)))))))
