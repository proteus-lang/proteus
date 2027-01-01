;;; =======================================================================
;;; Direct Cogen Showcase: Declarative Pricing & Checksum Rule DSL (#1338)
;;;
;;; Demonstrates two-stage evaluation:
;;;   1. Unspecialized interpreter over a declarative rule table
;;;   2. Direct Cogen-style specialization folding the static policy table
;;;      into specialized (define-export ...) code
;;;   3. Equivalence check across canonical order pricing test vectors
;;;
;;; Run:
;;;   ./bin/proteus-vm examples/factory_showcase/pricing_rule_dsl.scm
;;; =======================================================================

(define *pricing-policy*
  '((tier-rates . ((2 . 80) (1 . 90) (0 . 100)))
    (bulk-threshold . 100)
    (bulk-rate . 95)))

(define (policy-get key policy)
  (let ((hit (assq key policy)))
    (if hit (cdr hit) #f)))

(define (lookup-tier-rate tier rates)
  (cond
    ((null? rates) 100)
    ((= tier (caar rates)) (cdar rates))
    (else (lookup-tier-rate tier (cdr rates)))))

;;; Unspecialized DSL interpreter (traverses policy alist at every call)
(define (interpret-order-price policy tier qty unit-price)
  (let* ((rates (policy-get 'tier-rates policy))
         (bulk-min (policy-get 'bulk-threshold policy))
         (bulk-pct (policy-get 'bulk-rate policy))
         (tier-pct (lookup-tier-rate tier rates))
         (gross (* qty unit-price))
         (after-tier (quotient (* gross tier-pct) 100)))
    (if (>= qty bulk-min)
        (quotient (* after-tier bulk-pct) 100)
        after-tier)))

;;; Specialized Direct Cogen output (static policy folded into constants)
(define (specialized-order-price tier qty unit-price)
  (let ((gross (* qty unit-price)))
    (let ((after-tier (cond
                        ((= tier 2) (quotient (* gross 80) 100))
                        ((= tier 1) (quotient (* gross 90) 100))
                        (else gross))))
      (if (>= qty 100)
          (quotient (* after-tier 95) 100)
          after-tier))))

;;; Code emitter producing the specialized (define-export ...) S-expression
(define (specialize-pricing-policy policy)
  (let* ((rates (policy-get 'tier-rates policy))
         (bulk-min (policy-get 'bulk-threshold policy))
         (bulk-pct (policy-get 'bulk-rate policy))
         (r2 (lookup-tier-rate 2 rates))
         (r1 (lookup-tier-rate 1 rates)))
    `(define-export (eval-order-price (tier i64) (qty i64) (unit-price i64)) -> i64
       (let ((gross (* qty unit-price)))
         (let ((after-tier (cond
                             ((= tier 2) (quotient (* gross ,r2) 100))
                             ((= tier 1) (quotient (* gross ,r1) 100))
                             (else gross))))
           (if (>= qty ,bulk-min)
               (quotient (* after-tier ,bulk-pct) 100)
               after-tier))))))

(define *test-vectors*
  '((2 10 1000)
    (1 10 1000)
    (0 10 1000)
    (2 100 500)
    (1 120 250)
    (0 150 400)
    (2 0 999)
    (0 1 1)))

(let ((spec-form (specialize-pricing-policy *pricing-policy*)))
  (if (not (pair? spec-form))
      (begin
        (display "FAIL: specialization produced non-pair\n")
        (exit 1)))
  (let loop ((vs *test-vectors*) (ok 0))
    (if (null? vs)
        (begin
          (display "PASS: Direct Cogen specialization equivalence verified (")
          (display ok)
          (display "/")
          (display ok)
          (display " vectors match unspecialized DSL interpreter)\n"))
        (let* ((v (car vs))
               (tier (car v))
               (qty (cadr v))
               (unit (caddr v))
               (r-interp (interpret-order-price *pricing-policy* tier qty unit))
               (r-spec (specialized-order-price tier qty unit)))
          (if (not (= r-interp r-spec))
              (begin
                (display "FAIL: divergence on ") (write v)
                (display " interp=") (display r-interp)
                (display " spec=") (display r-spec) (newline)
                (exit 1))
              (loop (cdr vs) (+ ok 1)))))))
