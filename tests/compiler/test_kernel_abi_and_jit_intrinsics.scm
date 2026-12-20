;;; =======================================================================
;;; Unit Tests: Kernel ABI Contract & Static JIT Hint Verifier (Issue #1151)
;;; =======================================================================

(import (scheme base)
        (scheme write))

(define *kabi-pass* 0)
(define *kabi-fail* 0)

(define (kabi-check label ok?)
  (if ok?
      (set! *kabi-pass* (+ *kabi-pass* 1))
      (begin
        (set! *kabi-fail* (+ *kabi-fail* 1))
        (display "FAIL: ")
        (display label)
        (newline))))

(define (kabi-raises? thunk)
  (guard (ex (else #t))
    (thunk)
    #f))

;; 1. ABI version & compatibility checks
(kabi-check "abi version is exact positive integer"
            (and (integer? (proteus-kernel-abi-version))
                 (exact? (proteus-kernel-abi-version))
                 (= (proteus-kernel-abi-version) 1)))
(kabi-check "abi compat (1, #f)" (proteus-kernel-abi-compatible? 1 #f))
(kabi-check "abi compat (1, 2)" (proteus-kernel-abi-compatible? 1 2))
(kabi-check "abi compat (1, 1)" (proteus-kernel-abi-compatible? 1 1))
(kabi-check "abi incompat (2, #f)" (not (proteus-kernel-abi-compatible? 2 #f)))
(kabi-check "abi incompat (1, 0)" (not (proteus-kernel-abi-compatible? 1 0)))
(kabi-check "abi incompat (0, #f)" (not (proteus-kernel-abi-compatible? 0 #f)))
(kabi-check "abi incompat (\"1\", #f)" (not (proteus-kernel-abi-compatible? "1" #f)))
(kabi-check "validate (1) succeeds" (proteus-validate-abi-decl! '(test lib) '(1)))
(kabi-check "validate (1 3) succeeds" (proteus-validate-abi-decl! '(test lib) '(1 3)))
(kabi-check "validate (99) raises" (kabi-raises? (lambda () (proteus-validate-abi-decl! '(test lib) '(99)))))
(kabi-check "validate (1 0) raises" (kabi-raises? (lambda () (proteus-validate-abi-decl! '(test lib) '(1 0)))))
(kabi-check "validate () raises" (kabi-raises? (lambda () (proteus-validate-abi-decl! '(test lib) '()))))
(kabi-check "validate (1 2 3) raises" (kabi-raises? (lambda () (proteus-validate-abi-decl! '(test lib) '(1 2 3)))))

;; 2. Primitive classification SSOT
(kabi-check "class(+) = pure" (eq? (proteus-kernel-prim-class '+) 'pure))
(kabi-check "class(car) = pure" (eq? (proteus-kernel-prim-class 'car) 'pure))
(kabi-check "class(make-vector) = alloc-gc-safe" (eq? (proteus-kernel-prim-class 'make-vector) 'alloc-gc-safe))
(kabi-check "class(bytevector-append) = alloc-gc-safe" (eq? (proteus-kernel-prim-class 'bytevector-append) 'alloc-gc-safe))
(kabi-check "class(eval) = unsafe-io-or-control" (eq? (proteus-kernel-prim-class 'eval) 'unsafe-io-or-control))
(kabi-check "class(call/cc) = unsafe-io-or-control" (eq? (proteus-kernel-prim-class 'call/cc) 'unsafe-io-or-control))
(kabi-check "class(sys-accept) = unsafe-io-or-control" (eq? (proteus-kernel-prim-class 'sys-accept) 'unsafe-io-or-control))
(kabi-check "class(unknown) = #f" (not (proteus-kernel-prim-class 'totally-unknown-symbol-1151)))

;; 3. Static call-graph JIT hint verifier (fail-closed)
(proteus-clear-jit-hint-state!)
(proteus-verify-and-register-jit-hints!
 '(test intrinsics)
 '((safe pure-add rec-sum alloc-pair forged-direct forged-transitive forged-unknown forged-set! missing-fn))
 '((define (pure-add x y) (+ x y))
   (define (rec-sum n acc)
     (if (= n 0) acc (rec-sum (- n 1) (+ acc n))))
   (define (alloc-pair a b) (cons a (list b)))
   (define (forged-direct x) (eval x))
   (define (helper-bad x) (call/cc (lambda (k) (k x))))
   (define (forged-transitive x) (helper-bad (+ x 1)))
   (define (forged-unknown x) (unknown-host-fn-1151 x))
   (define (forged-set! x) (set! x 1))))

(kabi-check "pure-add verified safe" (proteus-verified-jit-safe? 'pure-add))
(kabi-check "rec-sum (self-recursive pure) verified safe" (proteus-verified-jit-safe? 'rec-sum))
(kabi-check "alloc-pair verified safe" (proteus-verified-jit-safe? 'alloc-pair))
(kabi-check "forged-direct rejected" (not (proteus-verified-jit-safe? 'forged-direct)))
(kabi-check "forged-transitive rejected" (not (proteus-verified-jit-safe? 'forged-transitive)))
(kabi-check "forged-unknown rejected" (not (proteus-verified-jit-safe? 'forged-unknown)))
(kabi-check "forged-set! rejected" (not (proteus-verified-jit-safe? 'forged-set!)))
(kabi-check "missing-fn rejected" (not (proteus-verified-jit-safe? 'missing-fn)))
(kabi-check "5 rejection diagnostics recorded" (= (length (proteus-jit-hint-rejections)) 5))

(proteus-clear-jit-hint-state!)

(if (= *kabi-fail* 0)
    (begin
      (display "PASS\n"))
    (begin
      (display "FAIL: ")
      (display *kabi-fail*)
      (display " failed\n")
      (exit 1)))
