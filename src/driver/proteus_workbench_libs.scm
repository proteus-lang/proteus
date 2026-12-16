;;; =======================================================================
;;; Proteus Workbench Libraries Registry: (proteus workbench ...)
;;; Strictly separated from R7RS/SRFI registry (interpreter_large_libs.scm).
;;; Conforms to DSN-33-25 §2.2 & Issue #1134
;;; =======================================================================

(define (%build-proteus-workbench-stage-bindings)
  (list
    (cons 'make-stage-now make-stage-now)
    (cons 'make-stage-later make-stage-later)
    (cons 'stage-now? stage-now?)
    (cons 'stage-later? stage-later?)
    (cons 'stage-now-value stage-now-value)
    (cons 'stage-residual-code stage-residual-code)
    (cons 'stage-const stage-const)
    (cons 'stage-var stage-var)
    (cons 'stage-add stage-add)
    (cons 'stage-sub stage-sub)
    (cons 'stage-mul stage-mul)
    (cons 'stage-div stage-div)
    (cons 'stage-mod stage-mod)
    (cons 'stage-eq stage-eq)
    (cons 'stage-lt stage-lt)
    (cons 'stage-le stage-le)
    (cons 'stage-gt stage-gt)
    (cons 'stage-ge stage-ge)
    (cons 'stage-and stage-and)
    (cons 'stage-or stage-or)
    (cons 'stage-not stage-not)
    (cons 'stage-if stage-if)
    (cons 'stage-let stage-let)
    (cons 'stage-begin stage-begin)
    (cons 'stage-verify-tower-collapse stage-verify-tower-collapse)))

(%eval-register-library! '(proteus workbench stage) %build-proteus-workbench-stage-bindings)

(define (%build-proteus-workbench-frame-bindings)
  (list
    (cons 'wb-frame-empty wb-frame-empty)
    (cons 'wb-frame-alloc-slot! wb-frame-alloc-slot!)
    (cons 'wb-frame-lookup-slot wb-frame-lookup-slot)
    (cons 'wb-frame-slot-count wb-frame-slot-count)
    (cons 'wb-frame-slot-names wb-frame-slot-names)
    (cons 'wb-frame-emit-ref wb-frame-emit-ref)
    (cons 'wb-frame-emit-set! wb-frame-emit-set!)
    (cons 'wb-make-dual-span wb-make-dual-span)
    (cons 'wb-dual-span? wb-dual-span?)
    (cons 'wb-dual-span-guest-file wb-dual-span-guest-file)
    (cons 'wb-dual-span-guest-line wb-dual-span-guest-line)
    (cons 'wb-dual-span-guest-col wb-dual-span-guest-col)
    (cons 'wb-dual-span-interp-file wb-dual-span-interp-file)
    (cons 'wb-dual-span-interp-line wb-dual-span-interp-line)
    (cons 'wb-dual-span-interp-col wb-dual-span-interp-col)))

(%eval-register-library! '(proteus workbench frame) %build-proteus-workbench-frame-bindings)

(define (%build-proteus-workbench-facade-bindings)
  (append
    (%build-proteus-workbench-stage-bindings)
    (append
      (%build-proteus-workbench-frame-bindings)
      (list
        (cons 'wb-parse-peg-rules wb-parse-peg-rules)
        (cons 'wb-make-evaluator wb-make-evaluator)
        (cons 'wb-eval-now wb-eval-now)
        (cons 'wb-specialize wb-specialize)
        (cons 'wb-emit-diagnostic-sexpr wb-emit-diagnostic-sexpr)
        (cons 'wb-format-diagnostic-human wb-format-diagnostic-human)))))

(%eval-register-library! '(proteus workbench) %build-proteus-workbench-facade-bindings)
