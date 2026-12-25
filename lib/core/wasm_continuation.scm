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
