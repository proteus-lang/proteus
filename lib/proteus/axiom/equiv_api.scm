;;; =======================================================================
;;; Proteus R7RS Library Implementation: (proteus axiom equiv) Facade
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1356
;;;
;;; Public high-level APIs:
;;;   - (make-equiv-certificate name obs-regs . rest)
;;;   - (verify-lir-equiv orig opt [obs-spec] [unary-facts])
;;;   - (optimize-with-oracle orig candidate-fn [opts])
;;;
;;; Self-hosting constraints:
;;;   Binary + and * only; no first-class car/cdr; zero define-macro;
;;;   bounded oracle loops (CWE-400).
;;; =======================================================================

(define (make-equiv-certificate name obs-regs . rest)
  (let ((cut-pt (if (pair? rest) (car rest) #f))
        (inv (if (and (pair? rest) (pair? (cdr rest))) (cadr rest) '())))
    (if cut-pt
        (list 'define-equiv-certificate name
              (list ':cut-point cut-pt)
              (list ':invariant inv)
              (list ':obs-regs obs-regs))
        (list 'define-equiv-certificate name
              (list ':obs-regs obs-regs)))))

(define (%eqapi-make-diag code phase cex hint msg)
  (list 'diagnostic
        (list 'code code)
        (list 'phase phase)
        (list 'message msg)
        (list 'counterexample cex)
        (list 'fix-hint hint)))

(define (%eqapi-extract-pf-cex pf-res)
  (if (and (pair? pf-res) (pair? (cdr pf-res)))
      (list 'inputs (cadr pf-res))
      '(inputs ())))

(define (verify-lir-equiv orig opt . opt-args)
  (let* ((obs-spec (if (pair? opt-args) (car opt-args) '(%ret)))
         (unary-facts (if (and (pair? opt-args) (pair? (cdr opt-args)) (list? (cadr opt-args)))
                          (cadr opt-args)
                          '()))
         (pf-res (axiom-vm-prefilter orig opt '() obs-spec 42 8)))
    (if (and (pair? pf-res) (eq? (car pf-res) 'prefilter-reject))
        (list 'rejected 'prefilter-mismatch
              (%eqapi-make-diag 'AXIOM-EQUIV-CEX
                                'axiom-prefilter
                                (%eqapi-extract-pf-cex pf-res)
                                '(patch reject-unsafe-opt)
                                "Concrete differential prefilter found observable mismatch"))
        (let ((res (axiom-equiv-verify orig opt obs-spec 0 unary-facts)))
          (if (and (pair? res) (eq? (car res) 'proved))
              (list 'proved (caddr res) (if (pair? (cdddr res)) (cadddr res) 'PartialEquiv))
              (let ((reason (if (and (pair? res) (pair? (cdr res))) (cadr res) 'unknown))
                    (detail (if (and (pair? res) (pair? (cddr res))) (caddr res) '())))
                (list 'rejected reason
                      (%eqapi-make-diag 'PROOF-EQUIV-FAIL
                                        'axiom-kernel
                                        detail
                                        '(patch fix-rewrite-rule)
                                        "Symbolic TCB equivalence kernel rejected candidate rewrite"))))))))

(define (%eqapi-clamp-iters n)
  (cond
    ((not (integer? n)) 8)
    ((< n 1) 1)
    ((> n 64) 64)
    (else n)))

(define (optimize-with-oracle orig candidate-fn . opt-args)
  (let* ((opts (if (and (pair? opt-args) (list? (car opt-args))) (car opt-args) '()))
         (max-iters-hit (assq 'max-iters opts))
         (obs-hit (assq 'obs-spec opts))
         (max-iters (%eqapi-clamp-iters (if max-iters-hit (cdr max-iters-hit) 8)))
         (obs-spec (if obs-hit (cdr obs-hit) '(%ret))))
    (let loop ((iter 0) (last-diag #f))
      (if (>= iter max-iters)
          (list 'failed 'budget-exceeded last-diag)
          (let ((cand (candidate-fn iter last-diag)))
            (if (not cand)
                (list 'failed 'no-candidate last-diag)
                (let ((ver (verify-lir-equiv orig cand obs-spec)))
                  (if (and (pair? ver) (eq? (car ver) 'proved))
                      (list 'proved cand (+ iter 1) ver)
                      (loop (+ iter 1)
                            (if (and (pair? ver) (pair? (cddr ver)))
                                (caddr ver)
                                #f))))))))))
