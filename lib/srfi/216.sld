;;; =======================================================================
;;; SRFI 216: SICP Prerequisites
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 216)
  (export
    true
    false
    nil
    the-empty-stream
    stream-null?
    cons-stream
    runtime
    random
    parallel-execute
    test-and-set!
    amb
    *sicp-amb-fail-box*
    %sicp-amb-push!
    %sicp-amb-fail)
  (import
    (scheme base)
    (scheme lazy)
    (scheme time)
    (srfi 18)
    (srfi 27))
  (include "../core/sicp.scm")
  (begin
    (define-syntax cons-stream
      (syntax-rules ()
        ((cons-stream a b)
         (cons a (delay b)))))
    (define-syntax amb
      (syntax-rules ()
        ((amb)
         (%sicp-amb-fail))
        ((amb e)
         e)
        ((amb e1 e2 ...)
         (call-with-current-continuation
          (lambda (cc)
            (%sicp-amb-push! (lambda () (cc (amb e2 ...))))
            e1)))))))
