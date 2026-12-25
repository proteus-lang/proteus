;;; =======================================================================
;;; Proteus Wasm32 Standard Library Shims (Issue #1245)
;;; Provides kernel helpers normally supplied by src/core/helpers.scm
;;; (excluded from WASM_STDLIB_SRCS).
;;; Conforms strictly to scripts/lint_sexpr.scm rules.
;;; =======================================================================

;; §6.2.6 Numerical operations
(define (abs x)
  (%math-abs x))
