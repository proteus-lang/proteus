;;; =======================================================================
;;; Proteus Compiler Pass 080: S-Annotator Facade
;;; Decomposed into 080a_absint_types.scm & 080b_cfa_monomorph.scm (Issue #1297)
;;; =======================================================================

(define (annotate-all form-or-forms)
  (reset-type-annotations!)
  (if (>= (pipeline-opt-level) 2)
      (begin
        (cfa-analyze-program form-or-forms)
        (let ((spec (cfa-monomorphize-all form-or-forms)))
          (if (not (eq? spec form-or-forms))
              (begin
                (reset-type-annotations!)
                (cfa-analyze-program spec)
                (annotate-run-type-walk spec))
              (annotate-run-type-walk form-or-forms))))
      (annotate-run-type-walk form-or-forms)))
