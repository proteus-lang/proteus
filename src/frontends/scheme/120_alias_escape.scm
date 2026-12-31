;;; =======================================================================
;;; Proteus Compiler Pass 120: Alias & Escape Analysis Facade
;;; Decomposed into 120a_escape_analysis.scm, 120b_stack_promotion.scm & 121_sra.scm (Issue #1297)
;;; =======================================================================


;;; Pass 6b Main Entrypoint
;;; Input: (%program functions main-expr)
;;; Output: (%program optimized-functions optimized-main-expr)
(define (alias-escape-all program)
  (if (and (pair? program) (eq? (car program) '%program))
      (let* ((functions (cadr program))
             (main-expr (caddr program))
             (summary-alist
              (if (analysis-valid? 'escape-summary program)
                  (get-cached-analysis 'escape-summary)
                  (compute-interprocedural-escape-summary program)))
             (summary-ht (%ae-summary->ht summary-alist))
             (opt-functions (map (lambda (fn) (alias-escape-optimize-function-with-summary fn summary-ht))
                                 functions))
             (main-esc (collect-escaped-vars-with-summary main-expr #t #f summary-ht))
             (opt-main (alias-escape-transform-expr main-expr main-esc '())))
        (list '%program opt-functions opt-main))
      ;; Fallback if single expression
      (let ((esc (collect-escaped-vars program #t)))
        (alias-escape-transform-expr program esc '()))))

;;; -----------------------------------------------------------------------
;;; Part 4: Scalar Replacement of Aggregates (SRA / Pass 121 - Issue #974)
;;; -----------------------------------------------------------------------

