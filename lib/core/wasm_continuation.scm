;;; =======================================================================
;;; Proteus Wasm32 Standard Library: Escape Continuations & dynamic-wind
;;; Used in place of lib/core/continuation.scm in WASM_STDLIB_SRCS (Issue #1245)
;;; Supports R7RS single-shot / escape call/cc (including multiple values and
;;; dynamic-wind unwinding) via Wasm32 MVP exception unwinding, and fails closed
;;; with a clear R7RS error on unsupported multi-shot reentrancy.
;;; Conforms strictly to scripts/lint_sexpr.scm rules.
;;; =======================================================================

(define *proteus-wind-cell* (cons '() '()))

(define (get-wind-chain)
  (car *proteus-wind-cell*))

(define (set-wind-chain! c)
  (set-car! *proteus-wind-cell* c))

;; ---------------------------------------------------------------------
;; §6.10 Control features: dynamic-wind
;; ---------------------------------------------------------------------
(define (dynamic-wind before thunk after)
  (before)
  (set-wind-chain! (cons (cons before after) (get-wind-chain)))
  (let ((res (thunk)))
    (set-wind-chain! (cdr (get-wind-chain)))
    (after)
    res))

(define (wind-chain-length chain)
  (let loop ((c chain) (n 0))
    (if (null? c) n (loop (cdr c) (+ n 1)))))

(define (wind-to target-chain)
  (let ((cur (get-wind-chain)))
    (if (eq? cur target-chain)
        #t
        (let* ((len-cur (wind-chain-length cur))
               (len-target (wind-chain-length target-chain)))
          (let unwind-cur ((c cur) (l-cur len-cur))
            (if (> l-cur len-target)
                (let ((after-fn (cdr (car c))))
                  (set-wind-chain! (cdr c))
                  (after-fn)
                  (unwind-cur (cdr c) (- l-cur 1)))
                (let find-lca ((c1 c) (c2 target-chain) (l len-target) (to-rewind '()))
                  (if (> l l-cur)
                      (find-lca c1 (cdr c2) (- l 1) (cons (car c2) to-rewind))
                      (if (eq? c1 c2)
                          (let rewind-target ((path to-rewind))
                            (if (null? path)
                                #t
                                (let ((frame (car path)))
                                  (set-wind-chain! (cons frame (get-wind-chain)))
                                  ((car frame))
                                  (rewind-target (cdr path)))))
                          (begin
                            (let ((after-fn (cdr (car c1))))
                              (set-wind-chain! (cdr c1))
                              (after-fn))
                            (find-lca (cdr c1) (cdr c2) (- l 1) (cons (car c2) to-rewind))))))))))))

;; ---------------------------------------------------------------------
;; §6.10 Control features: Escape call-with-current-continuation / call/cc
;; ---------------------------------------------------------------------
(define (%wasm-cc-reentrant-error)
  (if (null? (%get-exception-handlers))
      (write-string "Error: Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode\n" *stderr-port*))
  (error "Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"))

(define (call-with-current-continuation proc)
  (let ((captured-wind (get-wind-chain))
        (tok (cons 'cc-tok '()))
        (alive (cons #t '()))
        (handled (cons #f '()))
        (esc-payload (cons #f '()))
        (mv-tag (cons 'wasm-cc-mv '())))
    (let ((k (case-lambda
               ((val)
                (if (not (car alive))
                    (%wasm-cc-reentrant-error)
                    (begin
                      (wind-to captured-wind)
                      (raise (cons '%wasm-cc-escape (cons tok val))))))
               (()
                (if (not (car alive))
                    (%wasm-cc-reentrant-error)
                    (begin
                      (wind-to captured-wind)
                      (raise (cons '%wasm-cc-escape (cons tok (cons mv-tag '())))))))
               (vals
                (if (not (car alive))
                    (%wasm-cc-reentrant-error)
                    (begin
                      (wind-to captured-wind)
                      (raise (cons '%wasm-cc-escape (cons tok (cons mv-tag vals))))))))))
      (let ((res
             (%with-handler
               (lambda (exn)
                 (if (and (pair? exn)
                          (eq? (car exn) '%wasm-cc-escape)
                          (pair? (cdr exn))
                          (eq? (cadr exn) tok))
                     (begin
                       (set-car! handled #t)
                       (set-car! esc-payload (cddr exn))
                       #f)
                     (raise exn)))
               (lambda ()
                 (proc k)))))
        (set-car! alive #f)
        (if (car handled)
            (let ((p (car esc-payload)))
              (if (and (pair? p) (eq? (car p) mv-tag))
                  (values-list (cdr p))
                  p))
            res)))))

(define (call/cc proc)
  (call-with-current-continuation proc))

;; ---------------------------------------------------------------------
;; §6.10 Opt-in Whole-Program CPS Runtime for Reentrant Multi-Shot call/cc
;; Used ONLY when src/backends/wasm/170e_wasm_cps.scm rewrites a user
;; program that references call/cc / call-with-current-continuation.
;; Tree-shaken to 0 bytes by --gc-sections when unused.
;; ---------------------------------------------------------------------
(define *cps-fn-tag* (cons 'cps-fn '()))
(define *cps-bounce-tag* (cons 'cps-bounce '()))
(define *cps-done-tag* (cons 'cps-done '()))
(define *cps-mv-tag* (cons 'cps-mv '()))
(define *cps-handler-stack* (cons '() '()))

(define (%cps-wrap fn)
  (cons *cps-fn-tag* fn))

(define (%cps-fn? x)
  (and (pair? x) (eq? (car x) *cps-fn-tag*)))

(define (%cps-mv? x)
  (and (pair? x) (eq? (car x) *cps-mv-tag*)))

(define (%cps-make-mv vals)
  (cons *cps-mv-tag* vals))

(define (%cps-bounce thunk)
  (cons *cps-bounce-tag* thunk))

(define (%cps-done val)
  (cons *cps-done-tag* val))

(define (%cps-get-handlers)
  (car *cps-handler-stack*))

(define (%cps-set-handlers! hs)
  (set-car! *cps-handler-stack* hs))

(define (%cps-procedure? x)
  (or (%cps-fn? x) (procedure? x)))

(define (%cps-pair? x)
  (and (pair? x)
       (not (eq? (car x) *cps-fn-tag*))
       (not (eq? (car x) *cps-mv-tag*))
       (not (eq? (car x) *cps-bounce-tag*))
       (not (eq? (car x) *cps-done-tag*))))

(define (%cps-deliver-native k res)
  (k res))

(define (%cps-dispatch-exn k exn continuable?)
  (let ((hs (car *cps-handler-stack*)))
    (if (null? hs)
        (raise exn)
        (let* ((entry (car hs))
               (rest (cdr hs))
               (kind (vector-ref entry 0))
               (h (vector-ref entry 1))
               (k-exit (vector-ref entry 2)))
          (set-car! *cps-handler-stack* rest)
          (cond
            ((eq? kind 'guard)
             (%cps-call1 h k-exit exn))
            ((and (eq? kind 'weh) continuable?)
             (%cps-call1 h
                         (lambda (rv)
                           (set-car! *cps-handler-stack* hs)
                           (k rv))
                         exn))
            (else
             (%cps-call1 h
                         (lambda (rv)
                           (%cps-dispatch-exn
                            k
                            (list 'error-object "exception handler returned from non-continuable raise" rv)
                            #f))
                         exn)))))))

(define (%cps-trampoline init-thunk)
  (set-car! *cps-handler-stack* '())
  (let ((native-catch
         (lambda (exn)
           (if (and (pair? exn) (eq? (car exn) '%wasm-cc-escape))
               (raise exn)
               (if (pair? (car *cps-handler-stack*))
                   (%cps-bounce (lambda ()
                                  (%cps-dispatch-exn (lambda (v) (%cps-done v)) exn #f)))
                   (raise exn))))))
    (let loop ((thunk init-thunk))
      (let ((res (%with-handler native-catch thunk)))
        (cond
          ((and (pair? res) (eq? (car res) *cps-bounce-tag*))
           (loop (cdr res)))
          ((and (pair? res) (eq? (car res) *cps-done-tag*))
           (let ((val (cdr res)))
             (if (%cps-mv? val)
                 (values-list (cdr val))
                 val)))
          (else res))))))

;; CPS call dispatchers (0..8 fixed args + list dispatcher)
(define (%cps-native-call-deliver k thunk)
  (%call-with-values
    thunk
    (case-lambda
      ((v) (k v))
      (() (k (cons *cps-mv-tag* '())))
      (vs (k (cons *cps-mv-tag* vs))))))

(define (%cps-call0 fn k)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn)))))))

(define (%cps-call1 fn k a0)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0)))))))

(define (%cps-call2 fn k a0 a1)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1)))))))

(define (%cps-call3 fn k a0 a1 a2)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2)))))))

(define (%cps-call4 fn k a0 a1 a2 a3)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2 a3)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2 a3)))))))

(define (%cps-call5 fn k a0 a1 a2 a3 a4)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2 a3 a4)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2 a3 a4)))))))

(define (%cps-call6 fn k a0 a1 a2 a3 a4 a5)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2 a3 a4 a5)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2 a3 a4 a5)))))))

(define (%cps-call7 fn k a0 a1 a2 a3 a4 a5 a6)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2 a3 a4 a5 a6)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2 a3 a4 a5 a6)))))))

(define (%cps-call8 fn k a0 a1 a2 a3 a4 a5 a6 a7)
  (if (%cps-fn? fn)
      (%cps-bounce (lambda () ((cdr fn) k a0 a1 a2 a3 a4 a5 a6 a7)))
      (%cps-bounce (lambda () (%cps-native-call-deliver k (lambda () (fn a0 a1 a2 a3 a4 a5 a6 a7)))))))

(define (%cps-call-list fn k args)
  (%apply-check-proper-list args)
  (let ((n (length args)))
    (if (%cps-fn? fn)
        (let ((raw (cdr fn)))
          (%cps-bounce
           (lambda ()
             (case n
               ((0) (raw k))
               ((1) (raw k (car args)))
               ((2) (raw k (car args) (cadr args)))
               ((3) (raw k (car args) (cadr args) (caddr args)))
               ((4) (raw k (car args) (cadr args) (caddr args) (cadddr args)))
               ((5) (let ((r (cddddr args)))
                      (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r))))
               ((6) (let ((r (cddddr args)))
                      (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r))))
               ((7) (let ((r (cddddr args)))
                      (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r))))
               ((8) (let ((r (cddddr args)))
                      (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r) (cadddr r))))
               ((9) (let* ((r (cddddr args)) (r2 (cddddr r)))
                      (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r) (cadddr r) (car r2))))
               ((10) (let* ((r (cddddr args)) (r2 (cddddr r)))
                       (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r) (cadddr r) (car r2) (cadr r2))))
               ((11) (let* ((r (cddddr args)) (r2 (cddddr r)))
                       (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r) (cadddr r) (car r2) (cadr r2) (caddr r2))))
               ((12) (let* ((r (cddddr args)) (r2 (cddddr r)))
                       (raw k (car args) (cadr args) (caddr args) (cadddr args) (car r) (cadr r) (caddr r) (cadddr r) (car r2) (cadr r2) (caddr r2) (cadddr r2))))
               (else (error "apply: maximum supported arity exceeded" n))))))
        (%cps-bounce
         (lambda ()
           (%cps-native-call-deliver k (lambda () (apply fn args))))))))

;; CPS wind-to & dynamic-wind (LCA algorithm)
(define (%cps-wind-to target-chain done-k)
  (let ((cur (get-wind-chain)))
    (if (eq? cur target-chain)
        (done-k #t)
        (let* ((len-cur (wind-chain-length cur))
               (len-target (wind-chain-length target-chain)))
          (let unwind-cur ((c cur) (l-cur len-cur))
            (if (> l-cur len-target)
                (let ((after-fn (cdr (car c))))
                  (set-wind-chain! (cdr c))
                  (%cps-call0 after-fn (lambda (_a) (unwind-cur (cdr c) (- l-cur 1)))))
                (let find-lca ((c1 c) (c2 target-chain) (l len-target) (to-rewind '()))
                  (if (> l l-cur)
                      (find-lca c1 (cdr c2) (- l 1) (cons (car c2) to-rewind))
                      (if (eq? c1 c2)
                          (let rewind-target ((path to-rewind))
                            (if (null? path)
                                (done-k #t)
                                (let ((frame (car path)))
                                  (set-wind-chain! (cons frame (get-wind-chain)))
                                  (%cps-call0 (car frame) (lambda (_b) (rewind-target (cdr path)))))))
                          (let ((after-fn (cdr (car c1))))
                            (set-wind-chain! (cdr c1))
                            (%cps-call0 after-fn
                                        (lambda (_a)
                                          (find-lca (cdr c1) (cdr c2) (- l 1) (cons (car c2) to-rewind))))))))))))))

(define (%cps-dynamic-wind k before thunk after)
  (%cps-call0 before
              (lambda (_b)
                (let ((saved (get-wind-chain)))
                  (set-wind-chain! (cons (cons before after) saved))
                  (%cps-call0 thunk
                              (lambda (res)
                                (set-wind-chain! saved)
                                (%cps-call0 after
                                            (lambda (_a)
                                              (k res)))))))))

;; CPS reentrant multi-shot call/cc
(define (%cps-callcc k proc)
  (let ((captured-wind (get-wind-chain))
        (captured-handlers (%cps-get-handlers)))
    (let ((k-proc
           (%cps-wrap
            (case-lambda
              ((ignored-k val)
               (%cps-bounce
                (lambda ()
                  (%cps-wind-to captured-wind
                                (lambda (_w)
                                  (%cps-set-handlers! captured-handlers)
                                  (k val))))))
              ((ignored-k)
               (%cps-bounce
                (lambda ()
                  (%cps-wind-to captured-wind
                                (lambda (_w)
                                  (%cps-set-handlers! captured-handlers)
                                  (k (cons *cps-mv-tag* '())))))))
              (all-args
               (let ((k-ret (car all-args))
                     (vals (cdr all-args)))
                 (%cps-bounce
                  (lambda ()
                    (%cps-wind-to captured-wind
                                  (lambda (_w)
                                    (%cps-set-handlers! captured-handlers)
                                    (if (and (pair? vals) (null? (cdr vals)))
                                        (k (car vals))
                                        (k (cons *cps-mv-tag* vals)))))))))))))
      (%cps-call1 proc k k-proc))))

;; CPS values, call-with-values, exceptions
(define (%cps-cwv k prod cons-proc)
  (%cps-call0 prod
              (lambda (res)
                (if (%cps-mv? res)
                    (%cps-call-list cons-proc k (cdr res))
                    (%cps-call1 cons-proc k res)))))

(define (%cps-with-handler k handler thunk)
  (let ((old-hs (%cps-get-handlers)))
    (%cps-set-handlers! (cons (vector 'guard handler k) old-hs))
    (%cps-call0 thunk
                (lambda (res)
                  (%cps-set-handlers! old-hs)
                  (k res)))))

(define (%cps-with-exception-handler k handler thunk)
  (let ((old-hs (%cps-get-handlers)))
    (%cps-dynamic-wind
     k
     (%cps-wrap (lambda (bk)
                  (%cps-set-handlers! (cons (vector 'weh handler k) old-hs))
                  (bk #f)))
     thunk
     (%cps-wrap (lambda (ak)
                  (%cps-set-handlers! old-hs)
                  (ak #f))))))

(define (%cps-raise k exn)
  (%cps-dispatch-exn k exn #f))

(define (%cps-raise-continuable k exn)
  (%cps-dispatch-exn k exn #t))

;; CPS force (supports both CPS-wrapped and direct lazy promise thunks)
(define (%cps-force k promise)
  (let loop ((p promise))
    (if (not (promise? p))
        (k p)
        (let ((content (vector-ref p 1)))
          (if (eq? (car content) 'eager)
              (k (cdr content))
              (%cps-call0 (cdr content)
                          (lambda (promise*)
                            (let ((c2 (vector-ref p 1)))
                              (if (not (eq? (car c2) 'eager))
                                  (if (promise? promise*)
                                      (let ((p*-c (vector-ref promise* 1)))
                                        (set-car! c2 (car p*-c))
                                        (set-cdr! c2 (cdr p*-c))
                                        (vector-set! promise* 1 c2))
                                      (begin
                                        (set-car! c2 'eager)
                                        (set-cdr! c2 promise*))))
                              (loop p)))))))))

;; CPS higher-order list helpers (apply, map, for-each)
(define (%cps-flatten-apply-args items)
  (cond
    ((null? items) '())
    ((null? (cdr items))
     (%apply-check-proper-list (car items))
     (car items))
    (else
     (cons (car items) (%cps-flatten-apply-args (cdr items))))))

(define (%cps-any-null? lists)
  (let loop ((ls lists))
    (cond
      ((null? ls) #f)
      ((null? (car ls)) #t)
      (else (loop (cdr ls))))))

(define (%cps-lists-cars lists)
  (let loop ((ls lists) (acc '()))
    (if (null? ls)
        (reverse acc)
        (loop (cdr ls) (cons (car (car ls)) acc)))))

(define (%cps-lists-cdrs lists)
  (let loop ((ls lists) (acc '()))
    (if (null? ls)
        (reverse acc)
        (loop (cdr ls) (cons (cdr (car ls)) acc)))))

(define (%cps-map-1 k proc xs acc)
  (if (null? xs)
      (k (reverse acc))
      (%cps-call1 proc
                  (lambda (v) (%cps-map-1 k proc (cdr xs) (cons v acc)))
                  (car xs))))

(define (%cps-map-n k proc lists acc)
  (if (%cps-any-null? lists)
      (k (reverse acc))
      (%cps-call-list proc
                      (lambda (v) (%cps-map-n k proc (%cps-lists-cdrs lists) (cons v acc)))
                      (%cps-lists-cars lists))))

(define (%cps-for-each-1 k proc xs)
  (if (null? xs)
      (k #f)
      (%cps-call1 proc
                  (lambda (_v) (%cps-for-each-1 k proc (cdr xs)))
                  (car xs))))

(define (%cps-for-each-n k proc lists)
  (if (%cps-any-null? lists)
      (k #f)
      (%cps-call-list proc
                      (lambda (_v) (%cps-for-each-n k proc (%cps-lists-cdrs lists)))
                      (%cps-lists-cars lists))))

;; First-class CPS stdlib procedure wrappers
(define *cps-callcc-proc* (%cps-wrap %cps-callcc))
(define *cps-dynamic-wind-proc* (%cps-wrap %cps-dynamic-wind))
(define *cps-cwv-proc* (%cps-wrap %cps-cwv))
(define *cps-weh-proc* (%cps-wrap %cps-with-exception-handler))
(define *cps-raise-proc* (%cps-wrap %cps-raise))
(define *cps-raise-cont-proc* (%cps-wrap %cps-raise-continuable))
(define *cps-force-proc* (%cps-wrap %cps-force))

(define *cps-values-proc*
  (%cps-wrap
   (case-lambda
     ((k) (k (cons *cps-mv-tag* '())))
     ((k v) (k v))
     (all-args
      (let ((k (car all-args))
            (vals (cdr all-args)))
        (if (and (pair? vals) (null? (cdr vals)))
            (k (car vals))
            (k (cons *cps-mv-tag* vals))))))))

(define *cps-values-list-proc*
  (%cps-wrap
   (lambda (k vs)
     (if (and (pair? vs) (null? (cdr vs)))
         (k (car vs))
         (k (cons *cps-mv-tag* vs))))))

(define *cps-apply-proc*
  (%cps-wrap
   (case-lambda
     ((k fn last-arg)
      (%cps-call-list fn k last-arg))
     ((k fn a0 last-arg)
      (%apply-check-proper-list last-arg)
      (%cps-call-list fn k (cons a0 last-arg)))
     ((k fn a0 a1 last-arg)
      (%apply-check-proper-list last-arg)
      (%cps-call-list fn k (cons a0 (cons a1 last-arg))))
     (all-args
      (let ((k (car all-args))
            (fn (cadr all-args))
            (rest (cddr all-args)))
        (%cps-call-list fn k (%cps-flatten-apply-args rest)))))))

(define *cps-map-proc*
  (%cps-wrap
   (case-lambda
     ((k proc xs)
      (%cps-map-1 k proc xs '()))
     (all-args
      (let ((k (car all-args))
            (proc (cadr all-args))
            (lists (cddr all-args)))
        (%cps-map-n k proc lists '()))))))

(define *cps-for-each-proc*
  (%cps-wrap
   (case-lambda
     ((k proc xs)
      (%cps-for-each-1 k proc xs))
     (all-args
      (let ((k (car all-args))
            (proc (cadr all-args))
            (lists (cddr all-args)))
        (%cps-for-each-n k proc lists))))))
