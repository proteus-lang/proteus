;;; =======================================================================
;;; Proteus Backend: Opt-In Whole-Program CPS Transformation for Wasm32 AOT
;;; Path: src/backends/wasm/170e_wasm_cps.scm
;;; Issue #1265: Supports reentrant multi-shot call/cc in Wasm32 MVP via
;;;              trampolined CPS with O(1) call stack depth.
;;;
;;; Activation guard (strict non-interference):
;;;   Runs ONLY when target is 'wasm, NOT module-mode, NO define-export
;;;   specs, AND the program contains a free (unshadowed) reference to
;;;   call/cc or call-with-current-continuation.
;;;
;;; Self-hosting constraints (scripts/lint_sexpr.scm):
;;;   - Binary + and * only (2 arguments).
;;;   - No first-class car / cdr.
;;;   - No dotted variadic lambdas.
;;;   - Zero Gauche dependencies.
;;; =======================================================================

(define *wasm-cps-target-syms*
  '(call/cc call-with-current-continuation))

;; Pure non-higher-order Scheme primitives safe to invoke directly in CPS
;; (cannot capture or invoke user CPS closures or continuations).
(define *wasm-cps-inline-prims*
  '(+ - * / quotient remainder modulo floor/ floor-quotient floor-remainder
    truncate/ truncate-quotient truncate-remainder exact inexact abs min max
    expt sqrt floor ceiling truncate round sin cos tan asin acos atan exp log
    = < > <= >= eq? eqv? equal? not boolean? boolean=? null? number? integer?
    exact? inexact? zero? positive? negative? odd? even? fixnum? real? rational?
    complex? symbol? symbol=? string? string=? string<? string>? string<=? string>=?
    string-length string-ref string-set! string-append substring string-copy
    make-string string->symbol symbol->string string->list list->string
    number->string string->number char? char=? char<? char>? char<=? char>=?
    char->integer integer->char char-upcase char-downcase char-alphabetic?
    char-numeric? char-whitespace? char-upper-case? char-lower-case?
    cons car cdr caar cadr cdar cddr caaar caadr cadar caddr cdaar cdadr cddar cdddr
    set-car! set-cdr! list list? length append reverse list-ref list-set! list-tail
    memq memv member assq assv assoc make-list
    vector vector? make-vector vector-length vector-ref vector-set! vector->list
    list->vector vector-copy vector-fill!
    bytevector bytevector? make-bytevector bytevector-length bytevector-u8-ref
    bytevector-u8-set! bytevector-append bytevector-copy bytevector=?
    display write write-char write-string newline flush-output-port
    read read-char peek-char eof-object? char-ready?
    open-input-string open-output-string get-output-string
    current-input-port current-output-port current-error-port
    %raw-add %raw-sub %raw-mul %bitwise-and %bitwise-ior %bitwise-xor %bitwise-not
    %shift-left %shift-right %box-fixnum %unbox-fixnum %num-args
    exact-integer? finite? infinite? nan? numerator denominator
    make-rectangular make-polar real-part imag-part magnitude angle
    error-object? error-object-message error-object-irritants file-error? read-error?
    promise? make-promise %%make-promise))

;; -----------------------------------------------------------------------
;; Helpers (self-hosting compliant: no first-class car/cdr, no dotted vars)
;; -----------------------------------------------------------------------
(define (%wcps-formals->syms ps)
  (cond
    ((null? ps) '())
    ((symbol? ps) (list ps))
    ((pair? ps) (cons (car ps) (%wcps-formals->syms (cdr ps))))
    (else '())))

(define (%wcps-binding-vars bs)
  (let loop ((cur bs) (acc '()))
    (if (null? cur)
        (reverse acc)
        (loop (cdr cur) (cons (car (car cur)) acc)))))

(define (%wcps-remove-shadowed box-map syms)
  (let loop ((cur box-map) (acc '()))
    (if (null? cur)
        (reverse acc)
        (let ((entry (car cur)))
          (if (memq (car entry) syms)
              (loop (cdr cur) acc)
              (loop (cdr cur) (cons entry acc)))))))

(define (%wcps-top-defined-names defs)
  (let loop ((ds defs) (acc '()))
    (if (null? ds)
        acc
        (let ((d (car ds)))
          (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)))
              (let ((t (cadr d)))
                (cond
                  ((symbol? t) (loop (cdr ds) (cons t acc)))
                  ((pair? t) (loop (cdr ds) (cons (car t) acc)))
                  (else (loop (cdr ds) acc))))
              (loop (cdr ds) acc))))))

(define (%wcps-free-callcc-in-expr? expr env top-defs)
  (cond
    ((symbol? expr)
     (and (memq expr *wasm-cps-target-syms*)
          (not (memq expr env))
          (not (memq expr top-defs))))
    ((not (pair? expr)) #f)
    (else
     (let ((op (car expr)))
       (cond
         ((memq op '(quote declare define-c-struct %raw-asm %global-ref)) #f)
         ((eq? op 'lambda)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (let ((env2 (append (%wcps-formals->syms (cadr expr)) env)))
                (%wcps-free-callcc-in-list? (cddr expr) env2 top-defs))
              #f))
         ((eq? op 'let)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (let* ((bs (cadr expr))
                     (bvars (%wcps-binding-vars bs))
                     (in-rhs (let rloop ((cur bs))
                               (and (pair? cur)
                                    (or (%wcps-free-callcc-in-expr? (car (cdr (car cur))) env top-defs)
                                        (rloop (cdr cur)))))))
                (or in-rhs
                    (%wcps-free-callcc-in-list? (cddr expr) (append bvars env) top-defs)))
              #f))
         ((eq? op 'letrec)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (let* ((bs (cadr expr))
                     (env2 (append (%wcps-binding-vars bs) env))
                     (in-rhs (let rloop ((cur bs))
                               (and (pair? cur)
                                    (or (%wcps-free-callcc-in-expr? (car (cdr (car cur))) env2 top-defs)
                                        (rloop (cdr cur)))))))
                (or in-rhs
                    (%wcps-free-callcc-in-list? (cddr expr) env2 top-defs)))
              #f))
         (else
          (or (%wcps-free-callcc-in-expr? op env top-defs)
              (%wcps-free-callcc-in-list? (cdr expr) env top-defs))))))))

(define (%wcps-free-callcc-in-list? xs env top-defs)
  (let loop ((cur xs))
    (cond
      ((not (pair? cur)) #f)
      ((%wcps-free-callcc-in-expr? (car cur) env top-defs) #t)
      (else (loop (cdr cur))))))

(define (wasm-cps-needed? ast)
  (if (and (pair? ast) (eq? (car ast) '%program) (pair? (cdr ast)) (pair? (cddr ast)))
      (let* ((defs (cadr ast))
             (main (caddr ast))
             (top-defs (%wcps-top-defined-names defs)))
        (or (let dloop ((ds defs))
              (cond
                ((null? ds) #f)
                ((and (pair? (car ds)) (eq? (car (car ds)) 'define)
                      (pair? (cdr (car ds))) (pair? (cddr (car ds))))
                 (or (%wcps-free-callcc-in-expr? (car (cddr (car ds))) '() top-defs)
                     (dloop (cdr ds))))
                (else
                 (or (%wcps-free-callcc-in-expr? (car ds) '() top-defs)
                     (dloop (cdr ds))))))
            (%wcps-free-callcc-in-expr? main '() top-defs)))
      (%wcps-free-callcc-in-expr? ast '() '())))

;; Check for (%num-args) inside a lambda body without descending into nested lambdas.
(define (%wcps-uses-num-args? expr)
  (cond
    ((not (pair? expr)) #f)
    ((memq (car expr) '(quote lambda)) #f)
    ((eq? (car expr) '%num-args) #t)
    (else
     (or (%wcps-uses-num-args? (car expr))
         (%wcps-uses-num-args? (cdr expr))))))

(define (%wcps-subst-num-args expr na-sym)
  (cond
    ((not (pair? expr)) expr)
    ((memq (car expr) '(quote lambda)) expr)
    ((eq? (car expr) '%num-args) na-sym)
    (else
     (cons (%wcps-subst-num-args (car expr) na-sym)
           (%wcps-subst-num-args (cdr expr) na-sym)))))

;; Map unshadowed stdlib symbol to its first-class CPS wrapper variable.
(define (%wcps-stdlib-value-alias sym)
  (case sym
    ((call/cc call-with-current-continuation) '*cps-callcc-proc*)
    ((dynamic-wind) '*cps-dynamic-wind-proc*)
    ((values) '*cps-values-proc*)
    ((values-list) '*cps-values-list-proc*)
    ((call-with-values) '*cps-cwv-proc*)
    ((apply) '*cps-apply-proc*)
    ((map) '*cps-map-proc*)
    ((for-each) '*cps-for-each-proc*)
    ((with-exception-handler %r7rs-with-exception-handler) '*cps-weh-proc*)
    ((raise) '*cps-raise-proc*)
    ((raise-continuable) '*cps-raise-cont-proc*)
    ((force) '*cps-force-proc*)
    ((procedure?) '%cps-procedure?)
    ((pair?) '%cps-pair?)
    (else #f)))

;; Build call dispatcher expression for n <= 8 fixed args or list fallback.
(define (%wcps-emit-call fn-atom k-expr arg-atoms)
  (let ((n (length arg-atoms)))
    (case n
      ((0) (list '%cps-call0 fn-atom k-expr))
      ((1) (cons '%cps-call1 (cons fn-atom (cons k-expr arg-atoms))))
      ((2) (cons '%cps-call2 (cons fn-atom (cons k-expr arg-atoms))))
      ((3) (cons '%cps-call3 (cons fn-atom (cons k-expr arg-atoms))))
      ((4) (cons '%cps-call4 (cons fn-atom (cons k-expr arg-atoms))))
      ((5) (cons '%cps-call5 (cons fn-atom (cons k-expr arg-atoms))))
      ((6) (cons '%cps-call6 (cons fn-atom (cons k-expr arg-atoms))))
      ((7) (cons '%cps-call7 (cons fn-atom (cons k-expr arg-atoms))))
      ((8) (cons '%cps-call8 (cons fn-atom (cons k-expr arg-atoms))))
      (else (list '%cps-call-list fn-atom k-expr (cons 'list arg-atoms))))))

(define (%wcps-ensure-k-sym k build-fn)
  (if (symbol? k)
      (build-fn k)
      (let ((ks (unique-symbol "cps_kv_")))
        (list 'let (list (list ks k))
              (build-fn ks)))))

(define (%wcps-make-cont arg-sym body)
  (list 'lambda (list arg-sym) body))

(define (%wcps-make-body es)
  (cond
    ((null? es) #f)
    ((null? (cdr es)) (car es))
    (else (cons 'begin es))))

;; CPS-evaluate a list of expressions left-to-right, binding each result to a
;; fresh temporary symbol, and pass the list of temp symbols to finish-fn.
(define (%wcps-eval-list exprs env top-defs box-map finish-fn)
  (if (null? exprs)
      (finish-fn '())
      (let ((head (car exprs))
            (rest (cdr exprs)))
        (let ((t (unique-symbol "cps_a_")))
          (%wcps-expr head
                      (%wcps-make-cont
                       t
                       (%wcps-eval-list rest env top-defs box-map
                                        (lambda (rest-atoms)
                                          (finish-fn (cons t rest-atoms)))))
                      env top-defs box-map)))))

;; CPS-evaluate a sequence of expressions (begin / body), delivering the last value to k.
(define (%wcps-seq exprs k env top-defs box-map)
  (cond
    ((null? exprs) (list k #f))
    ((null? (cdr exprs)) (%wcps-expr (car exprs) k env top-defs box-map))
    (else
     (let ((ig (unique-symbol "cps_ig_")))
       (%wcps-expr (car exprs)
                   (%wcps-make-cont ig (%wcps-seq (cdr exprs) k env top-defs box-map))
                   env top-defs box-map)))))

;; Main recursive CPS converter.
(define (%wcps-expr expr k env top-defs box-map)
  (cond
    ((symbol? expr)
     (let ((b (assq expr box-map)))
       (cond
         (b (list k (list 'car (cdr b))))
         ((or (memq expr env) (memq expr top-defs))
          (list k expr))
         (else
          (let ((alias (%wcps-stdlib-value-alias expr)))
            (list k (if alias alias expr)))))))
    ((not (pair? expr))
     (list k expr))
    (else
     (let ((op (car expr)))
       (cond
         ((eq? op 'quote)
          (list k expr))
         ((eq? op 'annotate)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)))
              (%wcps-expr (caddr expr) k env top-defs box-map)
              (list k expr)))
         ((eq? op '%proof-seal)
          (if (and (pair? (cdr expr)) (pair? (cddr expr)) (pair? (cdddr expr)))
              (%wcps-expr (cadddr expr) k env top-defs box-map)
              (list k expr)))
         ((eq? op 'lambda)
          (let* ((params (cadr expr))
                 (raw-body (%wcps-make-body (cddr expr)))
                 (p-syms (%wcps-formals->syms params))
                 (k-param (unique-symbol "cps_k_"))
                 (env2 (append p-syms env))
                 (bmap2 (%wcps-remove-shadowed box-map p-syms))
                 (needs-na? (%wcps-uses-num-args? raw-body)))
            (if needs-na?
                (let* ((na-sym (unique-symbol "cps_na_"))
                       (rewritten (%wcps-subst-num-args raw-body na-sym))
                       (cps-body (%wcps-expr rewritten k-param (cons na-sym env2) top-defs bmap2)))
                  (list k (list '%cps-wrap
                                (list 'lambda (cons k-param params)
                                      (list 'let (list (list na-sym '(- (%num-args) 1)))
                                            cps-body)))))
                (let ((cps-body (%wcps-expr raw-body k-param env2 top-defs bmap2)))
                  (list k (list '%cps-wrap
                                (list 'lambda (cons k-param params) cps-body)))))))
         ((eq? op 'if)
          (%wcps-ensure-k-sym
           k
           (lambda (k-sym)
             (let ((test-e (cadr expr))
                   (then-e (caddr expr))
                   (else-e (if (null? (cdddr expr)) #f (cadddr expr)))
                   (tv (unique-symbol "cps_t_")))
               (%wcps-expr test-e
                           (%wcps-make-cont
                            tv
                            (list 'if tv
                                  (%wcps-expr then-e k-sym env top-defs box-map)
                                  (%wcps-expr else-e k-sym env top-defs box-map)))
                           env top-defs box-map)))))
         ((eq? op 'begin)
          (%wcps-seq (cdr expr) k env top-defs box-map))
         ((eq? op 'let)
          (let* ((bs (cadr expr))
                 (body-es (cddr expr))
                 (vars (%wcps-binding-vars bs))
                 (rhs-es (let loop ((cur bs) (acc '()))
                           (if (null? cur) (reverse acc)
                               (loop (cdr cur) (cons (car (cdr (car cur))) acc)))))
                 (env2 (append vars env))
                 (bmap2 (%wcps-remove-shadowed box-map vars)))
            (%wcps-eval-list
             rhs-es env top-defs box-map
             (lambda (atoms)
               (let ((new-bs (let pair-up ((vs vars) (as atoms) (acc '()))
                               (if (null? vs) (reverse acc)
                                   (pair-up (cdr vs) (cdr as) (cons (list (car vs) (car as)) acc))))))
                 (list 'let new-bs
                       (%wcps-seq body-es k env2 top-defs bmap2)))))))
         ((eq? op 'letrec)
          (let* ((bs (cadr expr))
                 (body-es (cddr expr))
                 (vars (%wcps-binding-vars bs))
                 (rhs-es (let loop ((cur bs) (acc '()))
                           (if (null? cur) (reverse acc)
                               (loop (cdr cur) (cons (car (cdr (car cur))) acc)))))
                 (cells (let mk ((vs vars) (acc '()))
                          (if (null? vs) (reverse acc)
                              (mk (cdr vs) (cons (unique-symbol "cps_lr_") acc)))))
                 (cell-inits (let ci ((cs cells) (acc '()))
                               (if (null? cs) (reverse acc)
                                   (ci (cdr cs) (cons (list (car cs) '(cons #f '())) acc)))))
                 (ext-map (let em ((vs vars) (cs cells) (acc '()))
                            (if (null? vs) (reverse acc)
                                (em (cdr vs) (cdr cs) (cons (cons (car vs) (car cs)) acc)))))
                 (bmap2 (append ext-map (%wcps-remove-shadowed box-map vars)))
                 (env2 (append vars env)))
            (list 'let cell-inits
                  (%wcps-eval-list
                   rhs-es env2 top-defs bmap2
                   (lambda (atoms)
                     (let ((sets (let mk-s ((cs cells) (as atoms) (acc '()))
                                   (if (null? cs) (reverse acc)
                                       (mk-s (cdr cs) (cdr as)
                                             (cons (list 'set-car! (car cs) (car as)) acc))))))
                       (cons 'begin
                             (append sets
                                     (list (%wcps-seq body-es k env2 top-defs bmap2))))))))))
         ((eq? op 'set!)
          (let* ((var (cadr expr))
                 (rhs (caddr expr))
                 (rv (unique-symbol "cps_s_"))
                 (b (assq var box-map)))
            (%wcps-expr rhs
                        (%wcps-make-cont
                         rv
                         (list 'begin
                               (if b
                                   (list 'set-car! (cdr b) rv)
                                   (list 'set! var rv))
                               (list k #f)))
                        env top-defs box-map)))
         ((eq? op '%values)
          (let ((args (cdr expr)))
            (cond
              ((null? args) (list k '(%cps-make-mv '())))
              ((null? (cdr args)) (%wcps-expr (car args) k env top-defs box-map))
              (else
               (%wcps-eval-list
                args env top-defs box-map
                (lambda (atoms)
                  (list k (list '%cps-make-mv (cons 'list atoms)))))))))
         ((eq? op '%call-with-values)
          (%wcps-eval-list
           (cdr expr) env top-defs box-map
           (lambda (atoms)
             (list '%cps-cwv k (car atoms) (cadr atoms)))))
         ((eq? op '%with-handler)
          (%wcps-eval-list
           (cdr expr) env top-defs box-map
           (lambda (atoms)
             (list '%cps-with-handler k (car atoms) (cadr atoms)))))
         ;; Free CPS-aware stdlib special calls (bypass wrapper allocation)
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (memq op '(call/cc call-with-current-continuation))
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list '%cps-callcc k (car atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'dynamic-wind)
               (= (length (cdr expr)) 3))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms)
                             (list '%cps-dynamic-wind k (car atoms) (cadr atoms) (caddr atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'call-with-values)
               (= (length (cdr expr)) 2))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list '%cps-cwv k (car atoms) (cadr atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (or (eq? op 'with-exception-handler)
                   (eq? op '%r7rs-with-exception-handler))
               (= (length (cdr expr)) 2))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms)
                             (list '%cps-with-exception-handler k (car atoms) (cadr atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'raise)
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list '%cps-raise k (car atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'raise-continuable)
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list '%cps-raise-continuable k (car atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'force)
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list '%cps-force k (car atoms)))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'pair?)
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list k (list '%cps-pair? (car atoms))))))
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (eq? op 'procedure?)
               (= (length (cdr expr)) 1))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list k (list '%cps-procedure? (car atoms))))))
         ;; Direct inline pure primitives
         ((and (symbol? op) (not (memq op env)) (not (memq op top-defs))
               (memq op *wasm-cps-inline-prims*))
          (%wcps-eval-list (cdr expr) env top-defs box-map
                           (lambda (atoms) (list k (cons op atoms)))))
         ;; General application (CPS closure OR direct stdlib procedure)
         (else
          (%wcps-eval-list (cons op (cdr expr)) env top-defs box-map
                           (lambda (atoms)
                             (%wcps-emit-call (car atoms) k (cdr atoms))))))))))

;; Normalize (%program defs main) into stub (define name #f) decls + a single
;; unified main body so continuations captured at top level can safely re-enter.
(define (wasm-cps-transform-program ast)
  (if (and (pair? ast) (eq? (car ast) '%program) (pair? (cdr ast)) (pair? (cddr ast)))
      (let* ((defs (cadr ast))
             (main (caddr ast))
             (top-defs (%wcps-top-defined-names defs)))
        (let split ((ds defs) (stubs '()) (fn-inits '()) (val-inits '()))
          (if (null? ds)
              (let* ((unified (cons 'begin
                                    (append (reverse fn-inits)
                                            (append (reverse val-inits)
                                                    (list main)))))
                     (halt-k (unique-symbol "cps_halt_"))
                     (cps-main (%wcps-expr unified halt-k '() top-defs '()))
                     (wrapped (list '%cps-trampoline
                                    (list 'lambda '()
                                          (list 'let (list (list halt-k '(lambda (v) (%cps-done v))))
                                                cps-main)))))
                (list '%program (reverse stubs) wrapped))
              (let ((d (car ds)))
                (if (and (pair? d) (eq? (car d) 'define) (pair? (cdr d)) (pair? (cddr d)))
                    (let* ((name (cadr d))
                           (val (caddr d))
                           (stub (list 'define name #f))
                           (setter (list 'set! name val)))
                      (if (and (pair? val) (eq? (car val) 'lambda))
                          (split (cdr ds) (cons stub stubs) (cons setter fn-inits) val-inits)
                          (split (cdr ds) (cons stub stubs) fn-inits (cons setter val-inits))))
                    (split (cdr ds) stubs fn-inits (cons d val-inits)))))))
      (let* ((halt-k (unique-symbol "cps_halt_"))
             (cps-body (%wcps-expr ast halt-k '() '() '())))
        (list '%cps-trampoline
              (list 'lambda '()
                    (list 'let (list (list halt-k '(lambda (v) (%cps-done v))))
                          cps-body))))))

(define (wasm-cps-transform-if-needed ast)
  (if (and (memq (current-target-arch) '(wasm wasm-js wat))
           (not (module-mode?))
           (null? (c-export-specs))
           (wasm-cps-needed? ast))
      (wasm-cps-transform-program ast)
      ast))

(set-car! *wasm-cps-post-desugar-hook* wasm-cps-transform-if-needed)
