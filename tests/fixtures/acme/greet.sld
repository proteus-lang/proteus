(define-library (acme greet)
  (export hello-msg
          (rename internal-add add2)
          greet-macro)
  (import (scheme base))
  (include "greet_impl.scm")
  (begin
    (define-syntax greet-macro
      (syntax-rules ()
        ((greet-macro x) (string-append "Hi " x))))))
