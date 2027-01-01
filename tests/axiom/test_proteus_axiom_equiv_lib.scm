;;; =======================================================================
;;; Test Suite: Standalone R7RS (proteus axiom equiv) Library API (#1356)
;;; =======================================================================
(import (scheme base) (scheme write) (proteus axiom equiv))

(define *pass* 0)
(define *fail* 0)

(define (check name cond-val)
  (if cond-val
      (begin
        (set! *pass* (+ *pass* 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (set! *fail* (+ *fail* 1))
        (display "  [FAIL] ")
        (display name)
        (newline))))

(display "=== [Test Suite: (proteus axiom equiv) R7RS Library (#1356)] ===\n")

;; Test 1: Valid rewrite accepted
(let ((res (verify-lir-equiv '((%add %ret %arg0 0)) '((%mov %ret %arg0)) '(%ret))))
  (check "valid add-0 -> mov accepted"
         (and (pair? res) (eq? (car res) 'proved))))

;; Test 2: Invalid rewrite rejected with concrete counterexample (diagnostic ...)
(let ((res (verify-lir-equiv '((%add %ret %arg0 1)) '((%add %ret %arg0 2)) '(%ret))))
  (check "invalid add-1 -> add-2 rejected"
         (and (pair? res) (eq? (car res) 'rejected)))
  (let ((diag (if (and (pair? res) (pair? (cddr res))) (caddr res) #f)))
    (check "diagnostic head is 'diagnostic"
           (and (pair? diag) (eq? (car diag) 'diagnostic)))
    (check "diagnostic code is AXIOM-EQUIV-CEX"
           (equal? (assq 'code (cdr diag)) '(code AXIOM-EQUIV-CEX)))
    (check "diagnostic has concrete counterexample inputs"
           (let ((cex (assq 'counterexample (cdr diag))))
             (and (pair? cex) (pair? (cdr cex)) (eq? (caadr cex) 'inputs))))))

;; Test 3: optimize-with-oracle converges using counterexample feedback
(let* ((saw-feedback #f)
       (res (optimize-with-oracle
             '((%add %ret %arg0 0))
             (lambda (iter last-diag)
               (if (= iter 0)
                   '((%add %ret %arg0 99))
                   (begin
                     (if (and (pair? last-diag) (eq? (car last-diag) 'diagnostic))
                         (set! saw-feedback #t))
                     '((%mov %ret %arg0)))))
             '((max-iters . 4) (obs-spec . (%ret))))))
  (check "optimize-with-oracle proved on iter 2"
         (and (pair? res) (eq? (car res) 'proved) (= (caddr res) 2)))
  (check "optimize-with-oracle delivered diagnostic feedback"
         saw-feedback))

;; Test 4: optimize-with-oracle enforces max-iters budget (CWE-400)
(let ((res (optimize-with-oracle
            '((%add %ret %arg0 1))
            (lambda (iter last-diag) '((%add %ret %arg0 2)))
            '((max-iters . 2) (obs-spec . (%ret))))))
  (check "optimize-with-oracle fails closed on budget-exceeded"
         (and (pair? res)
              (eq? (car res) 'failed)
              (eq? (cadr res) 'budget-exceeded)
              (pair? (caddr res))
              (eq? (car (caddr res)) 'diagnostic))))

;; Test 5: ABI obs-spec lookup & certificate builder
(let ((spec (lookup-obs-spec 'sysv-amd64-obs))
      (cert (make-equiv-certificate 'loop_ok '(%ret) 'L_head '((%r0 . %r0)))))
  (check "lookup-obs-spec finds sysv-amd64-obs"
         (axiom-valid-obs-spec? spec))
  (check "make-equiv-certificate produces valid header"
         (and (pair? cert) (eq? (car cert) 'define-equiv-certificate))))

;; Test 6: Guarded rewrite lemma DSL & soundness gate (#1358)
(axiom-clear-rewrite-lemmas!)
(let ((ok-lem (axiom-define-rewrite-lemma!
               '(define-rewrite-lemma lib_mask16
                  (forall (x) #:when (<u x 65536)
                    (= (bit-and x 65535) x)))))
      (bad-lem (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma lib_bad_xor
                   (forall (x y) (= (bit-xor x y) (+ x y)))))))
  (check "guarded rewrite lemma accepted in standalone lib"
         (and (pair? ok-lem) (eq? (car ok-lem) 'ok)))
  (check "unsound rewrite lemma rejected with AXIOM-LEMMA-UNSOUND"
         (and (pair? bad-lem)
              (eq? (car bad-lem) 'rejected)
              (eq? (cadr bad-lem) 'AXIOM-LEMMA-UNSOUND)))
  (check "guarded lemma fires under matching assumption"
         (equal? '(sym-in %arg0)
                 (equiv-norm-expr-with-assumptions
                  '(sym-and (sym-in %arg0) 65535)
                  '((<u (sym-in %arg0) 65536)) '() '() (cons 256 '())))))
(axiom-clear-rewrite-lemmas!)

(display "=== Summary: ")
(display *pass*)
(display " passed, ")
(display *fail*)
(display " failed ===\n")
(if (> *fail* 0) (exit 1))
