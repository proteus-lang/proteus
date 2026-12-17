;;; =======================================================================
;;; Unit Test: Pass 126 (LIR Structured Control Flow)
;;; Conforms to DSN-33 Architecture Specification & Issue #583
;;; =======================================================================



(display "=======================================================\n")
(test-begin "Pass 126 (LIR Structured Control Flow)")
(display "=======================================================\n")

;; Test 1: lir-compile-if emits conditional branches and labels
(reset-lir!)
(lir-compile-if '#t 10 '(20) -16 '() #f)
(let ((insts (reverse (car *lir-instructions*))))
  (assert-true "if: emits %jump-if-false conditional branch"
               (pair? (filter (lambda (i) (and (pair? i) (eq? (car i) '%jump-if-false))) insts)))
  (assert-true "if: emits %block markers for branches"
               (>= (length (filter (lambda (i) (and (pair? i) (eq? (car i) '%block))) insts)) 2)))

;; Test 2: lir-compile-let binds variables and executes body
(reset-lir!)
(lir-compile-let '((x 42)) 'x -16 '() #f)
(let ((insts (reverse (car *lir-instructions*))))
  (assert-true "let: compiles variable binding with stack store"
               (pair? (filter (lambda (i) (and (pair? i) (eq? (car i) '%store) (equal? (caddr i) -16))) insts))))

;; Test 3: lir-compile-begin sequences multiple expressions
(reset-lir!)
(lir-compile-begin '(1 2 3) -16 '() #f)
(let ((insts (reverse (car *lir-instructions*))))
  (assert-true "begin: compiles sequence and loads constants"
               (pair? (filter (lambda (i) (and (pair? i) (eq? (car i) '%mov) (equal? (caddr i) 12))) insts))))

;; Test 4: Dense 10-arm eq? chain lowers to LIR %switch with tag check and %sar (#1085)
(define (make-dense-eq-chain var n)
  (let loop ((i 0))
    (if (>= i n)
        999
        (list 'if (list 'eq? var (list 'quote i))
              (+ 100 i)
              (loop (+ i 1))))))

(reset-lir!)
(lir-compile-expr (make-dense-eq-chain 'op 10) -16 (list (cons 'op -8)) #f)
(let* ((insts (reverse (car *lir-instructions*)))
       (sws (filter (lambda (i) (and (pair? i) (eq? (car i) '%switch))) insts))
       (sars (filter (lambda (i) (and (pair? i) (eq? (car i) '%sar))) insts))
       (ands (filter (lambda (i) (and (pair? i) (eq? (car i) '%bit-and))) insts)))
  (assert-true "dense eq? chain: emits %switch" (= (length sws) 1))
  (assert-true "dense eq? chain: emits %bit-and fixnum tag guard" (= (length ands) 1))
  (assert-true "dense eq? chain: emits %sar fixnum shift" (= (length sars) 1))
  (assert-equal "dense eq? chain: %switch has 10 cases" 10 (length (cadddr (car sws)))))

;; Test 5: Zero-spill let-bound dense switch avoids %store when key is unused in arms/default (#1085)
(reset-lir!)
(lir-compile-expr (list 'let '((k 42)) (make-dense-eq-chain 'k 10)) -16 '() #f)
(let* ((insts (reverse (car *lir-instructions*)))
       (sws (filter (lambda (i) (and (pair? i) (eq? (car i) '%switch))) insts))
       (key-stores (filter (lambda (i) (and (pair? i) (eq? (car i) '%store) (equal? (caddr i) -16))) insts)))
  (assert-true "zero-spill let switch: emits %switch" (= (length sws) 1))
  (assert-true "zero-spill let switch: skips key %store to -16" (null? key-stores)))

;; Test 6: Multi-datum arm shares one target label & duplicate keys keep first arm (#1085)
(let ((multi-dup-expr
       '(if (eq? op '0) 10
            (if (if (eq? op '1) #t (eq? op '2)) 20
                (if (eq? op '3) 30
                    (if (eq? op '2) 999
                        (if (eq? op '4) 40
                            (if (eq? op '5) 50
                                (if (eq? op '6) 60
                                    (if (eq? op '7) 70 0))))))))))
  (reset-lir!)
  (lir-compile-expr multi-dup-expr -16 (list (cons 'op -8)) #f)
  (let* ((insts (reverse (car *lir-instructions*)))
         (sws (filter (lambda (i) (and (pair? i) (eq? (car i) '%switch))) insts))
         (cases (if (pair? sws) (cadddr (car sws)) '()))
         (c1 (assv 1 cases))
         (c2 (assv 2 cases))
         (blks (filter (lambda (i) (and (pair? i) (eq? (car i) '%block))) insts)))
    (assert-true "multi-datum/dup: emits %switch" (= (length sws) 1))
    (assert-true "multi-datum: keys 1 and 2 share one target label" (and c1 c2 (eq? (cadr c1) (cadr c2))))
    (assert-equal "dup key 2 keeps first arm only (8 total entries)" 8 (length cases))
    (assert-true "dup key body skipped (999 not materialized)"
                 (null? (filter (lambda (i) (and (pair? i) (eq? (car i) '%mov) (equal? (caddr i) (* 999 4)))) insts)))))

;; Test 7: Sparse (< 8 arms) eq? chain falls back without emitting %switch (#1085)
(reset-lir!)
(lir-compile-expr (make-dense-eq-chain 'op 5) -16 (list (cons 'op -8)) #f)
(let* ((insts (reverse (car *lir-instructions*)))
       (sws (filter (lambda (i) (and (pair? i) (eq? (car i) '%switch))) insts)))
  (assert-true "sparse 5-arm chain: does not emit %switch" (null? sws)))

(test-end "Pass 126 (LIR Structured Control Flow)")
