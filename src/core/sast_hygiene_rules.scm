;;; =======================================================================
;;; Proteus Compiler: Compiler Hygiene & PEG ReDoS SAST Rule Pack
;;; Conforms to DSN-33-42 (§10.2), Issue #1310 & Issue #1320
;;; =======================================================================
;;; Provides 3 declarative self-hygiene rules on src/core/sast_rule_engine.scm:
;;;   1. SAST-PEG-001-REDOS      (CWE-1333: nullable / nested unbounded repeat)
;;;   2. SAST-SELFHOST-007-EXPORT (CWE-710: duplicate / undefined module export)
;;;   3. SAST-SELFHOST-008-FUEL  (CWE-400: fixpoint loop missing fuel/iter cap)
;;;
;;; Self-hosting constraints:
;;;   - Zero local/global set! (boxed cells only)
;;;   - Binary + and * only; 1- or 2-arg - only
;;;   - No letrec, no dotted variadics, no first-class car/cdr, zero eval/load
;;;   - Zero dependency on src/peg/ (operates on pure ast->sexpr grammar trees)
;;;   - Zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Feature Controls & Budget Constants
;;; -----------------------------------------------------------------------

(define *sast-hygiene-rules-enabled* (cons #t '()))
(define *sast-hygiene-rules-registered* (cons #f '()))
(define *shr-peg-max-iters* 32)
(define *shr-peg-max-depth* 16)
(define *shr-scheme-step-cap* 20000)
(define *shr-scheme-depth-cap* 64)

(define (sast-enable-hygiene-rules!)
  (set-car! *sast-hygiene-rules-enabled* #t))

(define (sast-disable-hygiene-rules!)
  (set-car! *sast-hygiene-rules-enabled* #f))

(define (sast-hygiene-rules-enabled?)
  (car *sast-hygiene-rules-enabled*))

;;; -----------------------------------------------------------------------
;;; 2. Pure Helpers & 256-Bucket Symbol Hash Table
;;; -----------------------------------------------------------------------

(define (%shr-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) #t)
      ((< hlen nlen) #f)
      (else
       (let outer ((i 0))
         (if (> (+ i nlen) hlen)
             #f
             (let inner ((j 0))
               (if (= j nlen)
                   #t
                   (if (char=? (string-ref hay (+ i j)) (string-ref needle j))
                       (inner (+ j 1))
                       (outer (+ i 1)))))))))))

(define (%shr-make-sym-set)
  (make-vector 256 '()))

(define (%shr-sym-set-has? vec sym)
  (if (not (symbol? sym))
      #f
      (let* ((idx (modulo (symbol->hash-idx sym) 256))
             (bkt (vector-ref vec idx)))
        (if (memq sym bkt) #t #f))))

(define (%shr-sym-set-add! vec sym)
  (if (symbol? sym)
      (let* ((idx (modulo (symbol->hash-idx sym) 256))
             (bkt (vector-ref vec idx)))
        (if (not (memq sym bkt))
            (vector-set! vec idx (cons sym bkt))))))

(define (%shr-set-add lst sym)
  (cond
    ((not (symbol? sym)) lst)
    ((memq sym lst) lst)
    (else (cons sym lst))))

(define (%shr-set-union a b)
  (let loop ((xs b) (acc a))
    (if (null? xs)
        acc
        (loop (cdr xs) (%shr-set-add acc (car xs))))))

(define (%shr-record-fact! table-box node tag syms)
  (if (and (pair? node) (symbol? (car node)) (pair? syms))
      (let* ((head (car node))
             (hbucket (assq head (car table-box)))
             (existing (if hbucket (assq node (cdr hbucket)) #f))
             (cur-facts (if existing (cdr existing) '()))
             (fb (assq tag cur-facts))
             (new-facts (if fb
                            (let ((merged (%shr-set-union (cdr fb) syms)))
                              (cons (cons tag merged)
                                    (let rem ((xs cur-facts) (acc '()))
                                      (cond
                                        ((null? xs) (reverse acc))
                                        ((eq? (caar xs) tag) (rem (cdr xs) acc))
                                        (else (rem (cdr xs) (cons (car xs) acc)))))))
                            (cons (cons tag syms) cur-facts))))
        (cond
          (existing (set-cdr! existing new-facts))
          (hbucket (set-cdr! hbucket (cons (cons node new-facts) (cdr hbucket))))
          (else (set-car! table-box (cons (list head (cons node new-facts)) (car table-box))))))))

(define (sast-hygiene-node-facts-lookup hfacts node)
  (if (or (not (pair? hfacts)) (not (pair? node)) (not (symbol? (car node))))
      #f
      (let ((bucket (assq (car node) hfacts)))
        (if bucket
            (let ((hit (assq node (cdr bucket))))
              (if hit (cdr hit) #f))
            #f))))

;;; -----------------------------------------------------------------------
;;; 3. PEG Grammar ReDoS Bounded Analyzer (SAST-PEG-001-REDOS / CWE-1333)
;;;    Accepts pure ast->sexpr: (grammar name (directives ...) (rules ...))
;;; -----------------------------------------------------------------------

(define (%shr-peg-extract-rule-expr rule-form)
  (if (and (pair? rule-form) (eq? (car rule-form) 'rule) (pair? (cdr rule-form)))
      (let loop ((xs (cddr rule-form)))
        (cond
          ((null? xs) #f)
          ((and (pair? (car xs)) (memq (caar xs) '(memo type)))
           (loop (cdr xs)))
          (else (car xs))))
      #f))

(define (%shr-peg-extract-rules grammar-sexpr)
  (if (not (and (pair? grammar-sexpr) (eq? (car grammar-sexpr) 'grammar) (pair? (cdr grammar-sexpr))))
      '()
      (let ((rules-clause (assq 'rules (cddr grammar-sexpr))))
        (if (not (and rules-clause (pair? (cdr rules-clause))))
            '()
            (let loop ((rs (cdr rules-clause)) (acc '()))
              (if (null? rs)
                  (reverse acc)
                  (let ((r (car rs)))
                    (if (and (pair? r) (eq? (car r) 'rule) (pair? (cdr r)) (symbol? (cadr r)))
                        (let ((expr (%shr-peg-extract-rule-expr r)))
                          (if expr
                              (loop (cdr rs) (cons (cons (cadr r) expr) acc))
                              (loop (cdr rs) acc)))
                        (loop (cdr rs) acc)))))))))

(define (%shr-peg-nullable? expr null-set depth)
  (cond
    ((> depth *shr-peg-max-depth*) #f)
    ((symbol? expr)
     (cond
       ((memq expr '(cut line-start)) #t)
       ((memq expr null-set) #t)
       (else #f)))
    ((not (pair? expr)) #f)
    (else
     (let ((tag (car expr))
           (args (cdr expr)))
       (cond
         ((memq tag '(lit regex))
          (and (pair? args) (string? (car args)) (= (string-length (car args)) 0)))
         ((memq tag '(char-class char-class-inv)) #f)
         ((memq tag '(* ? & ! gather*)) #t)
         ((eq? tag '+)
          (and (pair? args) (%shr-peg-nullable? (car args) null-set (+ depth 1))))
         ((eq? tag 'bind)
          (and (pair? args) (pair? (cdr args))
               (%shr-peg-nullable? (cadr args) null-set (+ depth 1))))
         ((eq? tag '=>)
          (and (pair? args) (%shr-peg-nullable? (car args) null-set (+ depth 1))))
         ((eq? tag 'repeat)
          (and (pair? args)
               (or (and (pair? (cdr args)) (integer? (cadr args)) (<= (cadr args) 0))
                   (%shr-peg-nullable? (car args) null-set (+ depth 1)))))
         ((eq? tag 'gather+)
          (and (pair? args) (pair? (cdr args))
               (%shr-peg-nullable? (cadr args) null-set (+ depth 1))))
         ((eq? tag ':)
          (let sloop ((xs args))
            (cond
              ((null? xs) #t)
              ((%shr-peg-nullable? (car xs) null-set (+ depth 1))
               (sloop (cdr xs)))
              (else #f))))
         ((eq? tag '/)
          (let aloop ((xs args))
            (cond
              ((null? xs) #f)
              ((%shr-peg-nullable? (car xs) null-set (+ depth 1)) #t)
              (else (aloop (cdr xs))))))
         (else #f))))))

(define (%shr-peg-compute-nullable rules-alist)
  (let pass ((ns '()) (iter 0))
    (if (>= iter *shr-peg-max-iters*)
        ns
        (let rloop ((rs rules-alist) (acc ns))
          (if (null? rs)
              (if (= (length acc) (length ns))
                  acc
                  (pass acc (+ iter 1)))
              (let* ((entry (car rs))
                     (rname (car entry))
                     (rexpr (cdr entry)))
                (if (and (not (memq rname acc))
                         (%shr-peg-nullable? rexpr acc 0))
                    (rloop (cdr rs) (cons rname acc))
                    (rloop (cdr rs) acc))))))))

(define (%shr-peg-unbounded-repeat? expr)
  (and (pair? expr)
       (or (and (memq (car expr) '(* +)) (pair? (cdr expr)))
           (and (eq? (car expr) 'repeat)
                (>= (length expr) 4)
                (not (integer? (list-ref expr 3)))))))

(define (%shr-peg-repeat-body expr)
  (if (and (pair? expr) (pair? (cdr expr)))
      (cadr expr)
      #f))

(define (%shr-peg-consuming-token? expr rules-alist depth)
  (cond
    ((> depth *shr-peg-max-depth*) #f)
    ((symbol? expr)
     (let ((hit (assq expr rules-alist)))
       (and hit (%shr-peg-consuming-token? (cdr hit) rules-alist (+ depth 1)))))
    ((not (pair? expr)) #f)
    ((memq (car expr) '(char-class char-class-inv)) #t)
    ((memq (car expr) '(lit regex))
     (and (pair? (cdr expr)) (string? (cadr expr)) (> (string-length (cadr expr)) 0)))
    ((eq? (car expr) '+)
     (and (pair? (cdr expr))
          (pair? (cadr expr))
          (memq (car (cadr expr)) '(char-class char-class-inv))
          #t))
    ((eq? (car expr) 'bind)
     (and (pair? (cddr expr))
          (%shr-peg-consuming-token? (caddr expr) rules-alist (+ depth 1))))
    ((eq? (car expr) '=>)
     (and (pair? (cdr expr))
          (%shr-peg-consuming-token? (cadr expr) rules-alist (+ depth 1))))
    ((eq? (car expr) ':)
     (let sloop ((xs (cdr expr)))
       (and (pair? xs)
            (or (%shr-peg-consuming-token? (car xs) rules-alist (+ depth 1))
                (sloop (cdr xs))))))
    ((eq? (car expr) '/)
     (and (pair? (cdr expr))
          (let aloop ((xs (cdr expr)))
            (cond
              ((null? xs) #t)
              ((%shr-peg-consuming-token? (car xs) rules-alist (+ depth 1))
               (aloop (cdr xs)))
              (else #f)))))
    (else #f)))

(define (%shr-peg-ambiguous-nested-repeat? expr null-set rules-alist depth)
  (cond
    ((> depth *shr-peg-max-depth*) #f)
    ((symbol? expr)
     (let ((hit (assq expr rules-alist)))
       (and hit (%shr-peg-ambiguous-nested-repeat? (cdr hit) null-set rules-alist (+ depth 1)))))
    ((not (pair? expr)) #f)
    ((%shr-peg-unbounded-repeat? expr) #t)
    (else
     (let ((tag (car expr))
           (args (cdr expr)))
       (cond
         ((memq tag '(& !)) #f)
         ((eq? tag 'bind)
          (and (pair? args) (pair? (cdr args))
               (%shr-peg-ambiguous-nested-repeat? (cadr args) null-set rules-alist (+ depth 1))))
         ((eq? tag '=>)
          (and (pair? args)
               (%shr-peg-ambiguous-nested-repeat? (car args) null-set rules-alist (+ depth 1))))
         ((eq? tag '/)
          (let aloop ((xs args))
            (cond
              ((null? xs) #f)
              ((%shr-peg-ambiguous-nested-repeat? (car xs) null-set rules-alist (+ depth 1)) #t)
              (else (aloop (cdr xs))))))
         ((eq? tag ':)
          (let sloop ((xs args) (rep-c 0) (delim-c 0))
            (if (null? xs)
                (and (> rep-c 0) (= delim-c 0))
                (let ((el (car xs)))
                  (if (%shr-peg-consuming-token? el rules-alist (+ depth 1))
                      (sloop (cdr xs) rep-c (+ delim-c 1))
                      (let ((is-rep? (%shr-peg-ambiguous-nested-repeat? el null-set rules-alist (+ depth 1))))
                        (if is-rep?
                            (sloop (cdr xs) (+ rep-c 1) delim-c)
                            (if (%shr-peg-nullable? el null-set (+ depth 1))
                                (sloop (cdr xs) rep-c delim-c)
                                (sloop (cdr xs) rep-c (+ delim-c 1))))))))))
         (else #f))))))

(define (%shr-peg-walk-expr expr rname gname null-set rules-alist depth ok-box)
  (cond
    ((or (not (pair? expr)) (> depth *shr-scheme-depth-cap*)) #t)
    (else
     (let ((tag (car expr))
           (args (cdr expr)))
       (if (%shr-peg-unbounded-repeat? expr)
           (let* ((body (%shr-peg-repeat-body expr))
                  (reason (cond
                            ((and body (%shr-peg-nullable? body null-set 0))
                             'nullable-repeat)
                            ((and body (%shr-peg-ambiguous-nested-repeat? body null-set rules-alist 0))
                             'nested-unbounded-repeat)
                            (else #f))))
             (if reason
                 (let* ((node (list 'peg-repeat rname reason expr))
                        (ctx (list (cons 'facts (list (cons ':peg-redos (list rname)))))))
                   (if (not (sast-eval-node-rules! 'peg node (list 'peg-grammar gname rname) ctx))
                       (set-car! ok-box #f))))))
       (cond
         ((eq? tag '=>)
          (if (pair? args)
              (%shr-peg-walk-expr (car args) rname gname null-set rules-alist (+ depth 1) ok-box)))
         ((eq? tag 'bind)
          (if (and (pair? args) (pair? (cdr args)))
              (%shr-peg-walk-expr (cadr args) rname gname null-set rules-alist (+ depth 1) ok-box)))
         ((eq? tag 'repeat)
          (if (pair? args)
              (%shr-peg-walk-expr (car args) rname gname null-set rules-alist (+ depth 1) ok-box)))
         ((memq tag '(: / * + ? & ! gather* gather+))
          (let sloop ((xs args))
            (if (pair? xs)
                (begin
                  (%shr-peg-walk-expr (car xs) rname gname null-set rules-alist (+ depth 1) ok-box)
                  (sloop (cdr xs))))))
         (else #t))))))

(define (sast-audit-peg-grammar grammar-sexpr)
  (sast-ensure-hygiene-rules!)
  (sast-reset-eval-fuel!)
  (if (not (and (pair? grammar-sexpr) (eq? (car grammar-sexpr) 'grammar) (pair? (cdr grammar-sexpr))))
      #t
      (let* ((gname (cadr grammar-sexpr))
             (rules-alist (%shr-peg-extract-rules grammar-sexpr))
             (null-set (%shr-peg-compute-nullable rules-alist))
             (ok-box (cons #t '())))
        (let loop ((rs rules-alist))
          (if (pair? rs)
              (let ((entry (car rs)))
                (%shr-peg-walk-expr (cdr entry) (car entry) gname null-set rules-alist 0 ok-box)
                (loop (cdr rs)))))
        (car ok-box))))

;;; -----------------------------------------------------------------------
;;; 4. Module Header Export Auditor (SAST-SELFHOST-007-EXPORT / CWE-710)
;;;    Loose-coupled SARIF bridge ready for Issue #1310
;;; -----------------------------------------------------------------------

(define (%shr-collect-record-syms form acc-box)
  (if (and (pair? form) (pair? (cdr form)) (symbol? (cadr form)))
      (begin
        (set-car! acc-box (cons (cadr form) (car acc-box)))
        (let ((tail (cddr form)))
          (if (pair? tail)
              (let ((ctor (car tail)))
                (if (and (pair? ctor) (symbol? (car ctor)))
                    (set-car! acc-box (cons (car ctor) (car acc-box))))
                (if (pair? (cdr tail))
                    (let ((pred (cadr tail)))
                      (if (symbol? pred)
                          (set-car! acc-box (cons pred (car acc-box))))
                      (let floop ((fs (cddr tail)))
                        (if (pair? fs)
                            (let ((f (car fs)))
                              (if (and (pair? f) (pair? (cdr f)))
                                  (begin
                                    (if (symbol? (cadr f))
                                        (set-car! acc-box (cons (cadr f) (car acc-box))))
                                    (if (and (pair? (cddr f)) (symbol? (caddr f)))
                                        (set-car! acc-box (cons (caddr f) (car acc-box))))))
                              (floop (cdr fs)))))))))))))

(define (%shr-collect-defs-walk form acc-box)
  (cond
    ((not (pair? form)) #t)
    ((not (symbol? (car form))) #t)
    (else
     (let ((head (car form))
           (args (cdr form)))
       (cond
         ((eq? head 'begin)
          (let bloop ((xs args))
            (if (pair? xs)
                (begin
                  (%shr-collect-defs-walk (car xs) acc-box)
                  (bloop (cdr xs))))))
         ((eq? head 'cond-expand)
          (let cloop ((cs args))
            (if (pair? cs)
                (let ((c (car cs)))
                  (if (pair? c)
                      (let bloop ((xs (cdr c)))
                        (if (pair? xs)
                            (begin
                              (%shr-collect-defs-walk (car xs) acc-box)
                              (bloop (cdr xs))))))
                  (cloop (cdr cs))))))
         ((eq? head 'define)
          (if (pair? args)
              (let ((tgt (car args)))
                (cond
                  ((symbol? tgt) (set-car! acc-box (cons tgt (car acc-box))))
                  ((and (pair? tgt) (symbol? (car tgt)))
                   (set-car! acc-box (cons (car tgt) (car acc-box))))))))
         ((eq? head 'define-record-type)
          (%shr-collect-record-syms form acc-box))
         ((memq head '(define-syntax define-pass define-attopass define-attopass-suite
                       define-picopass define-femtopass define-language
                       define-value-repr define-mem-check define-macro))
          (if (and (pair? args) (symbol? (car args)))
              (set-car! acc-box (cons (car args) (car acc-box)))))
         (else #t))))))

(define (sast-collect-defined-symbols forms)
  (let ((acc-box (cons '() '())))
    (let loop ((fs forms))
      (if (pair? fs)
          (begin
            (%shr-collect-defs-walk (car fs) acc-box)
            (loop (cdr fs)))))
    (car acc-box)))

(define (sast-report-export-mismatch! kind sym header-name)
  (sast-ensure-hygiene-rules!)
  (let* ((node (list 'sast-export-issue kind sym header-name))
         (ctx (list (cons 'facts (list (cons ':export-violation (list sym)))))))
    (sast-eval-node-rules! 'scheme node (list 'module-header header-name kind sym) ctx)))

(define (sast-audit-module-header-forms forms defined-syms header-name)
  (sast-ensure-hygiene-rules!)
  (sast-reset-eval-fuel!)
  (let ((seen-vec (%shr-make-sym-set))
        (check-defs? (pair? defined-syms))
        (def-vec (if (pair? defined-syms) (%shr-make-sym-set) #f))
        (hname (if (string? header-name) header-name "<module-header>"))
        (ok-box (cons #t '())))
    (if check-defs?
        (let dloop ((ds defined-syms))
          (if (pair? ds)
              (begin
                (%shr-sym-set-add! def-vec (car ds))
                (dloop (cdr ds))))))
    (let floop ((fs forms))
      (if (pair? fs)
          (let ((f (car fs)))
            (if (and (pair? f) (eq? (car f) '%declare-extern-identifiers))
                (let sloop ((ss (cdr f)))
                  (if (pair? ss)
                      (let ((sym (car ss)))
                        (if (symbol? sym)
                            (begin
                              (if (%shr-sym-set-has? seen-vec sym)
                                  (if (not (sast-report-export-mismatch! 'duplicate sym hname))
                                      (set-car! ok-box #f))
                                  (%shr-sym-set-add! seen-vec sym))
                              (if (and check-defs? (not (%shr-sym-set-has? def-vec sym)))
                                  (if (not (sast-report-export-mismatch! 'undefined sym hname))
                                      (set-car! ok-box #f)))))
                        (sloop (cdr ss))))))
            (floop (cdr fs)))))
    (car ok-box)))

(define (sast-audit-module-header-file path defined-syms)
  (if (not (and (string? path) (file-exists? path)))
      #f
      (let* ((p (open-input-file path))
             (forms (let loop ((acc '()))
                      (let ((x (read p)))
                        (if (eof-object? x)
                            (reverse acc)
                            (loop (cons x acc)))))))
        (close-input-port p)
        (sast-audit-module-header-forms forms defined-syms path))))

;;; -----------------------------------------------------------------------
;;; 5. Compiler Fixpoint Loop Fuel Analyzer (SAST-SELFHOST-008-FUEL / CWE-400)
;;; -----------------------------------------------------------------------

(define (%shr-fixpoint-loop-name? sym)
  (if (not (symbol? sym))
      #f
      (let ((s (symbol->string sym)))
        (or (%shr-str-contains? s "fixpoint")
            (string=? s "iter-loop")
            (string=? s "pass-loop")
            (string=? s "worklist-loop")))))

(define (%shr-counter-var-name? sym)
  (if (not (symbol? sym))
      #f
      (let ((s (symbol->string sym)))
        (or (%shr-str-contains? s "fuel")
            (%shr-str-contains? s "iter")
            (%shr-str-contains? s "step")
            (%shr-str-contains? s "pass")
            (%shr-str-contains? s "count")
            (%shr-str-contains? s "depth")
            (%shr-str-contains? s "budget")
            (%shr-str-contains? s "limit")
            (%shr-str-contains? s "rem")
            (string=? s "n")
            (string=? s "i")
            (string=? s "k")))))

(define (%shr-form-has-hygiene-interest? form depth)
  (cond
    ((> depth *shr-scheme-depth-cap*) #f)
    ((symbol? form) (%shr-fixpoint-loop-name? form))
    ((pair? form)
     (if (eq? (car form) 'quote)
         #f
         (or (%shr-form-has-hygiene-interest? (car form) (+ depth 1))
             (%shr-form-has-hygiene-interest? (cdr form) (+ depth 1)))))
    (else #f)))

(define (%shr-expr-uses-any-var? expr vars depth)
  (cond
    ((> depth 24) #f)
    ((symbol? expr) (if (memq expr vars) #t #f))
    ((pair? expr)
     (if (eq? (car expr) 'quote)
         #f
         (or (%shr-expr-uses-any-var? (car expr) vars (+ depth 1))
             (%shr-expr-uses-any-var? (cdr expr) vars (+ depth 1)))))
    (else #f)))

(define (%shr-has-counter-guard? expr counter-vars depth)
  (cond
    ((or (null? counter-vars) (> depth 32) (not (pair? expr))) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (memq (car expr) '(< <= > >= =))
          (pair? (cdr expr))
          (%shr-expr-uses-any-var? (cdr expr) counter-vars 0))
     #t)
    (else
     (or (%shr-has-counter-guard? (car expr) counter-vars (+ depth 1))
         (%shr-has-counter-guard? (cdr expr) counter-vars (+ depth 1))))))

(define (%shr-arg-shrinks-var? arg bvars)
  (and (pair? arg)
       (memq (car arg) '(cdr cddr cdddr list-tail))
       (pair? (cdr arg))
       (symbol? (cadr arg))
       (if (memq (cadr arg) bvars) #t #f)))

(define (%shr-args-shrink-any? args bvars)
  (let loop ((xs args))
    (cond
      ((null? xs) #f)
      ((%shr-arg-shrinks-var? (car xs) bvars) #t)
      (else (loop (cdr xs))))))

(define (%shr-has-structural-shrink? expr loop-name bvars depth)
  (cond
    ((or (null? bvars) (> depth 32) (not (pair? expr))) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (eq? (car expr) loop-name)
          (list? (cdr expr))
          (%shr-args-shrink-any? (cdr expr) bvars))
     #t)
    (else
     (or (%shr-has-structural-shrink? (car expr) loop-name bvars (+ depth 1))
         (%shr-has-structural-shrink? (cdr expr) loop-name bvars (+ depth 1))))))

(define (%shr-collect-binding-vars bindings)
  (let loop ((bs bindings) (all '()) (ctrs '()))
    (if (null? bs)
        (cons all ctrs)
        (let ((b (car bs)))
          (if (and (pair? b) (symbol? (car b)))
              (let ((v (car b)))
                (loop (cdr bs)
                      (cons v all)
                      (if (%shr-counter-var-name? v) (cons v ctrs) ctrs)))
              (loop (cdr bs) all ctrs))))))

(define (%shr-tick! steps-box)
  (let ((n (+ (car steps-box) 1)))
    (set-car! steps-box n)
    (<= n *shr-scheme-step-cap*)))

(define (%shr-walk-scheme expr depth table-box steps-box)
  (cond
    ((or (not (pair? expr)) (> depth *shr-scheme-depth-cap*) (not (%shr-tick! steps-box)))
     #t)
    (else
     (let ((head (car expr))
           (args (cdr expr)))
       (cond
         ((memq head '(quote import export define-syntax syntax-rules define-record-type))
          #t)
         ((eq? head '%proof-seal)
          (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
              (%shr-walk-scheme (cadddr expr) (+ depth 1) table-box steps-box)))
         ((and (eq? head 'let)
               (pair? args)
               (symbol? (car args))
               (pair? (cdr args))
               (list? (cadr args)))
          (let* ((loop-name (car args))
                 (bindings (cadr args))
                 (body (cddr args)))
            (if (%shr-fixpoint-loop-name? loop-name)
                (let* ((vpair (%shr-collect-binding-vars bindings))
                       (all-vars (car vpair))
                       (ctr-vars (cdr vpair)))
                  (if (and (not (%shr-has-structural-shrink? body loop-name all-vars 0))
                           (not (%shr-has-counter-guard? body ctr-vars 0)))
                      (%shr-record-fact! table-box expr ':unbounded-fixpoint (list loop-name)))))
            (let bloop ((xs bindings))
              (if (pair? xs)
                  (begin
                    (if (and (pair? (car xs)) (pair? (cdar xs)))
                        (%shr-walk-scheme (cadar xs) (+ depth 1) table-box steps-box))
                    (bloop (cdr xs)))))
            (let bodyloop ((xs body))
              (if (pair? xs)
                  (begin
                    (%shr-walk-scheme (car xs) (+ depth 1) table-box steps-box)
                    (bodyloop (cdr xs)))))))
         (else
          (let sloop ((xs expr))
            (if (pair? xs)
                (begin
                  (%shr-walk-scheme (car xs) (+ depth 1) table-box steps-box)
                  (sloop (cdr xs)))))))))))

(define (sast-analyze-scheme-hygiene-facts form)
  (if (not (%shr-form-has-hygiene-interest? form 0))
      '()
      (let ((table-box (cons '() '()))
            (steps-box (cons 0 '())))
        (%shr-walk-scheme form 0 table-box steps-box)
        (car table-box))))

;;; -----------------------------------------------------------------------
;;; 6. Built-in 3 Hygiene / PEG ReDoS Rules (Declarative #1316 Schema)
;;; -----------------------------------------------------------------------

(define (sast-register-hygiene-rules!)
  ;; 1. SAST-PEG-001-REDOS (CWE-1333)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-PEG-001-REDOS")
      (cwe "CWE-1333")
      (severity warning)
      (target-ir peg)
      (head-tags (peg-repeat))
      (:match (peg-repeat ?rule ?reason ?expr))
      (:where (fact-has? :peg-redos ?rule))
      (message "Potential catastrophic PEG backtracking (?reason) in rule ?rule")
      (fix-hint "Require a non-nullable delimiter or bound repeat count in rule ?rule.")))

  ;; 2. SAST-SELFHOST-007-EXPORT (CWE-710, #1310 bridge)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-SELFHOST-007-EXPORT")
      (cwe "CWE-710")
      (severity error)
      (target-ir scheme)
      (head-tags (sast-export-issue))
      (:match (sast-export-issue ?kind ?sym ?header))
      (:where (fact-has? :export-violation ?sym))
      (message "Module header export ?kind issue for symbol ?sym in ?header")
      (fix-hint "Ensure ?sym is defined and exported exactly once in ?header.")))

  ;; 3. SAST-SELFHOST-008-FUEL (CWE-400)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-SELFHOST-008-FUEL")
      (cwe "CWE-400")
      (severity warning)
      (target-ir scheme)
      (head-tags (let))
      (:match (let ?loop-name ?bindings ?body ...))
      (:where (fact-has? :unbounded-fixpoint ?loop-name))
      (:suppress-if-sealed :terminating)
      (message "Fixpoint loop ?loop-name lacks explicit fuel or iteration bound")
      (fix-hint "Add a bounded counter/fuel guard (e.g. (>= iter max-iters)) to ?loop-name.")))

  (set-car! *sast-hygiene-rules-registered* #t)
  #t)

(define (sast-ensure-hygiene-rules!)
  (if (and (car *sast-hygiene-rules-enabled*)
           (not (car *sast-hygiene-rules-registered*)))
      (sast-register-hygiene-rules!)
      #f))

(sast-add-reset-hook!
 (lambda ()
   (set-car! *sast-hygiene-rules-registered* #f)))
