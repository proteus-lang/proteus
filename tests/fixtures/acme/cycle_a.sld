(define-library (acme cycle_a)
  (export a-val)
  (import (scheme base) (acme cycle_b))
  (begin
    (define a-val (+ b-val 1))))
