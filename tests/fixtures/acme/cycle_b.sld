(define-library (acme cycle_b)
  (export b-val)
  (import (scheme base) (acme cycle_a))
  (begin
    (define b-val 10)))
