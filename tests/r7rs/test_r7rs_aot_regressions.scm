;;; =======================================================================
;;; Regression Test Suite: Issue #1064 Pure-AOT R7RS Compiler Conformance
;;; Executed via: ./bin/proteus-cng --pure-aot -q tests/r7rs/test_r7rs_aot_regressions.scm
;;; =======================================================================

(define *aot-fail-count* 0)

(define (aot-check name cond-val)
  (if (not cond-val)
      (begin
        (set! *aot-fail-count* (+ *aot-fail-count* 1))
        (display "FAIL: ")
        (display name)
        (newline))))

;; 1. MIR SSA GVN memory aliasing across branches & set-car! boxed vector growth
(aot-check "gvn set-car! cross-branch vec-box growth"
           (equal? 99
                   (let ((vec-box (list (vector 1 2))))
                     (if (= 1 1)
                         (let ((old-v (car vec-box))
                               (new-v (make-vector 4 0)))
                           (vector-set! new-v 0 (vector-ref old-v 0))
                           (vector-set! new-v 3 99)
                           (set-car! vec-box new-v)
                           #t)
                         #f)
                     (vector-ref (car vec-box) 3))))

(aot-check "gvn set-cdr! loop merge epoch"
           (equal? 6
                   (let ((cell (cons 0 0)))
                     (let loop ((i 1))
                       (if (<= i 3)
                           (begin
                             (set-cdr! cell (+ (cdr cell) i))
                             (loop (+ i 1)))
                           (cdr cell))))))

;; 2. Cross-slab .bss .quad allocation & host heap continuity across closures
(define (make-aot-adder k)
  (lambda (x) (+ x k)))
(define aot-add-10 (make-aot-adder 10))
(define aot-add-20 (make-aot-adder 20))
(aot-check "cross-slab closure invocation"
           (= 42 (+ (aot-add-10 2) (aot-add-20 10))))

;; 3. Numbers: exact /, zero?, inexact?, flonum predicates & precision
(aot-check "exact rational division" (equal? 3/2 (/ 6 4)))
(aot-check "zero? fixnum" (and (zero? 0) (not (zero? 1))))
(aot-check "zero? flonum & compnum"
           (and (zero? 0.0) (zero? -0.0) (zero? 0+0i) (not (zero? 0.5))))
(aot-check "inexact? vs exact?"
           (and (not (inexact? 1)) (inexact? 1.0) (not (positive? 0.0)) (rational? 3.0)))

;; 4. Local set! boxing & top-level set! mutation
(define aot-top-counter 100)
(set! aot-top-counter (+ aot-top-counter 23))
(aot-check "top-level set! mutation" (= 123 aot-top-counter))
(aot-check "local set! boxing in closures"
           (equal? '(1 2 3)
                   (let ((n 0))
                     (let ((inc (lambda () (set! n (+ n 1)) n)))
                       (let ((a (inc)) (b (inc)) (c (inc)))
                         (list a b c))))))

;; 5. UTF-8 multi-byte string indexing (2-byte / 4-byte) and bytevector slice / zero-byte conversions
(let ((u (read (open-input-string "\"a\\x03BB;b\"")))
      (e (read (open-input-string "\"\\x1F700;\""))))
  (aot-check "utf8 string-length" (= 3 (string-length u)))
  (aot-check "utf8 string-ref" (= #x03BB (char->integer (string-ref u 1))))
  (aot-check "utf8 4-byte codepoint"
             (and (= 1 (string-length e))
                  (= #x1F700 (char->integer (string-ref e 0))))))
(aot-check "bytevector zero bytes"
           (equal? #u8(97 0 98) (bytevector 97 0 98)))
(aot-check "utf8->string with start/end"
           (equal? "bc" (utf8->string #u8(97 98 99 100) 1 3)))
(aot-check "string->utf8 with start/end"
           (equal? #u8(98 99) (string->utf8 "abcd" 1 3)))

;; 6. Bare vector literal with nested datum list
(aot-check "bare nested vector literal"
           (equal? '#(0 (2 2 2 2) "Anna") #(0 (2 2 2 2) "Anna")))

;; 7. Multi-arg mapping & 3-arg member/assoc
(aot-check "multi-arg map"
           (equal? '(5 7 9) (map + '(1 2 3) '(4 5 6))))
(aot-check "multi-arg vector-map"
           (equal? '#(10 20) (vector-map * #(2 4) #(5 5))))
(aot-check "multi-arg string-map"
           (equal? "ACE" (string-map (lambda (c1 c2) c1) "ACE" "bdf")))
(aot-check "3-arg assoc with custom ="
           (equal? '(2 4) (assoc 2.0 '((1 1) (2 4) (3 9)) =)))
(aot-check "3-arg member with custom ="
           (equal? '(2 3) (member 2.0 '(1 2 3) =)))

;; 8. Exceptions & file-error?
(aot-check "raise-continuable with-exception-handler"
           (= 65
              (with-exception-handler
                (lambda (con) (+ con 23))
                (lambda () (raise-continuable 42)))))
(aot-check "file-error? on missing input file"
           (guard (ex ((file-error? ex) #t) (else #f))
             (open-input-file "/nonexistent/proteus_aot_missing_file.txt")
             #f))

;; 9. R7RS hygienic macros & syntax-rules edge cases
(aot-check "let-syntax when with shadowed if"
           (eq? 'now
                (let-syntax ((when (syntax-rules ()
                                     ((when test stmt1 stmt2 ...)
                                      (if test (begin stmt1 stmt2 ...))))))
                  (let ((if #t))
                    (when if (set! if 'now))
                    if))))

(aot-check "let-syntax lexical capture hygiene"
           (eq? 'outer
                (let ((x 'outer))
                  (let-syntax ((m (syntax-rules () ((m) x))))
                    (let ((x 'inner))
                      (m))))))

(aot-check "letrec-syntax my-or shadowing let & if"
           (= 7
              (letrec-syntax ((my-or (syntax-rules ()
                                       ((my-or) #f)
                                       ((my-or e) e)
                                       ((my-or e1 e2 ...)
                                        (let ((temp e1))
                                          (if temp temp (my-or e2 ...)))))))
                (let ((x #f) (y 7) (temp 8) (let odd?) (if even?))
                  (my-or x (let temp) (if y) y)))))

(define-syntax aot-custom-dots
  (syntax-rules dots ()
    ((_ e dots) (+ e dots))))
(aot-check "custom ellipsis in syntax-rules" (= 10 (aot-custom-dots 1 2 3 4)))

(define-syntax aot-part-2x
  (syntax-rules ()
    ((_ (a b (m n) ... x y . rest))
     (vector (list a b) (list m ...) (list n ...) (list x y) (cons "rest:" 'rest)))
    ((_ . rest) 'error)))
(aot-check "improper list ellipsis middle pattern"
           (equal? '#((1 2) (3 5) (4 6) (7 8) ("rest:" . "tail"))
                   (aot-part-2x (1 2 (3 4) (5 6) 7 8 . "tail"))))

(define-syntax aot-count-underscore-lit
  (syntax-rules (_)
    ((_) 0)
    ((_ _) 1)
    ((_ _ _) 2)
    ((x . y) 'fail)))
(aot-check "_ in syntax-rules literals"
           (equal? '(2 0 fail)
                   (list (aot-count-underscore-lit _ _)
                         (aot-count-underscore-lit)
                         (aot-count-underscore-lit a b))))

(aot-check "shadowed => in cond"
           (eq? 'ok (let ((=> #f)) (cond (#t => 'ok)))))

(aot-check "internal define-syntax in let body"
           (equal? '(2 1)
                   (let ((x 1) (y 2))
                     (define-syntax swap!
                       (syntax-rules ()
                         ((swap! a b)
                          (let ((tmp a))
                            (set! a b)
                            (set! b tmp)))))
                     (swap! x y)
                     (list x y))))

(define-syntax aot-jabberwocky
  (syntax-rules ()
    ((_ hatter)
     (begin
       (define aot-march-hare 42)
       (define-syntax hatter
         (syntax-rules ()
           ((_) aot-march-hare)))))))
(aot-jabberwocky aot-mad-hatter)
(aot-check "jabberwocky macro-generated define + define-syntax"
           (= 42 (aot-mad-hatter)))

;; 10. #1065: R7RS cond-expand pure-AOT parity checks
(aot-check "#1065 cond-expand basic & boolean reqs"
           (eq? 'ok
                (cond-expand
                  ((and r7rs proteus exact-closed (not nonexistent) (or bad proteus)) 'ok)
                  (else 'fail))))
(aot-check "#1065 cond-expand library clause"
           (equal? '(#t #f)
                   (list (cond-expand ((library (scheme base)) #t) (else #f))
                         (cond-expand ((library (nonexistent scheme lib)) #t) (else #f)))))
(aot-check "#1065 cond-expand nested with internal define"
           (= 42
              (let ()
                (cond-expand
                  (proteus (define a 19) (define b 23) (+ a b))
                  (else 0)))))

;; 11. #1223: Nested variadic internal define & case-lambda contification safety
(define (aot-nested-var-0 x)
  (define (inner . args) args)
  (inner))
(define (aot-nested-var-dotted x)
  (define (inner a . rest) (cons a rest))
  (inner x 2 3))
(define (aot-nested-var-8 x)
  (define (inner . args) args)
  (inner 1 2 3 4 5 6 7 8))
(define (aot-nested-case-lambda n)
  (define inner
    (case-lambda
      (() 'zero)
      ((a) (list 'one a))
      ((a b) (list 'two a b))
      ((a b c) (list 'three a b c))))
  (cond
    ((= n 0) (inner))
    ((= n 1) (inner 10))
    ((= n 2) (inner 10 20))
    (else (inner 10 20 30))))
(define (aot-nested-rec-variadic n)
  (define (inner acc . rest)
    (if (null? rest)
        acc
        (apply inner (cons (+ acc (car rest)) (cdr rest)))))
  (inner n 1 2 3 4))
(define (aot-nested-mutual-variadic n)
  (define (even-sum acc . rest)
    (if (null? rest)
        acc
        (apply odd-sum (cons (+ acc (car rest)) (cdr rest)))))
  (define (odd-sum acc . rest)
    (if (null? rest)
        (- acc)
        (apply even-sum (cons (- acc (car rest)) (cdr rest)))))
  (even-sum n 1 2 3))
(define (aot-nested-prefix-begin x)
  (define (inner . args) args)
  (begin
    (let ((unused (inner x 2)))
      unused)
    (inner 1 2 3 4 5 6 7 8)))
(define (aot-nested-prefix-let x)
  (define (inner . args) args)
  (let ((r (inner x 9)))
    (cons 'ok r)))
(define (aot-nested-multi-binding n)
  (define (pack . args) args)
  (define (loop i acc)
    (if (= i 0) acc (loop (- i 1) (+ acc i))))
  (cons (loop n 0) (pack 1 2 3 4 5 6 7 8)))

(aot-check "#1223 nested variadic internal define 0-arg"
           (equal? '() (aot-nested-var-0 99)))
(aot-check "#1223 nested dotted variadic internal define"
           (equal? '(10 2 3) (aot-nested-var-dotted 10)))
(aot-check "#1223 nested variadic 8-arg no silent corruption"
           (equal? '(1 2 3 4 5 6 7 8) (aot-nested-var-8 99)))
(aot-check "#1223 nested internal case-lambda 0/1/2/3 args"
           (equal? '(zero (one 10) (two 10 20) (three 10 20 30))
                   (list (aot-nested-case-lambda 0)
                         (aot-nested-case-lambda 1)
                         (aot-nested-case-lambda 2)
                         (aot-nested-case-lambda 3))))
(aot-check "#1223 nested recursive variadic internal define"
           (= 110 (aot-nested-rec-variadic 100)))
(aot-check "#1223 nested mutually recursive variadic internal define"
           (= -12 (aot-nested-mutual-variadic 10)))
(aot-check "#1223 nested prefix begin variadic internal define"
           (equal? '(1 2 3 4 5 6 7 8) (aot-nested-prefix-begin 5)))
(aot-check "#1223 nested prefix let RHS variadic internal define"
           (equal? '(ok 5 9) (aot-nested-prefix-let 5)))
(aot-check "#1223 nested multi-binding variadic + fixed tail loop"
           (equal? '(15 1 2 3 4 5 6 7 8) (aot-nested-multi-binding 5)))

;; 12. #1230: R7RS §6.13.1 file-error parity for input file procedures
(aot-check "#1230 open-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (open-input-file "/nonexistent/proteus_1230_missing.txt")
             #f))
(aot-check "#1230 open-binary-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (open-binary-input-file "/nonexistent/proteus_1230_missing.bin")
             #f))
(aot-check "#1230 call-with-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (call-with-input-file "/nonexistent/proteus_1230_missing.txt" (lambda (p) p))
             #f))
(aot-check "#1230 with-input-from-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (with-input-from-file "/nonexistent/proteus_1230_missing.txt" (lambda () 1))
             #f))
(aot-check "#1230 first-class apply open-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (apply open-input-file '("/nonexistent/proteus_1230_missing.txt"))
             #f))
(aot-check "#1230 non-string open-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (open-input-file 123)
             #f))
(aot-check "#1230 non-string open-binary-input-file raises file-error?"
           (guard (ex ((file-error? ex) #t) (else #f))
             (open-binary-input-file 123)
             #f))

;; 13. #1231: Variadic 7..12-arg ascending stack ABI, TCO safety & Fail-Closed >12
(define (aot-var-c c . args) (cons c args))
(define (aot-var-all . args) args)
(define (aot-fixed-8 a0 a1 a2 a3 a4 a5 a6 a7) (list a0 a1 a2 a3 a4 a5 a6 a7))
(define (aot-fixed-10 a0 a1 a2 a3 a4 a5 a6 a7 a8 a9) (list a0 a1 a2 a3 a4 a5 a6 a7 a8 a9))
(define (aot-fixed-8-tco n a1 a2 a3 a4 a5 a6 acc)
  (if (= n 0)
      (list a1 a2 a3 a4 a5 a6 acc)
      (aot-fixed-8-tco (- n 1) a1 a2 a3 a4 a5 a6 (+ acc n))))
(define (aot-var-tail-to-fixed-8 . args)
  (if (null? args)
      'empty
      (aot-fixed-8 10 20 30 40 50 60 70 80)))
(define (aot-var-caller-check)
  (let ((sentinel 777)
        (r (aot-var-tail-to-fixed-8 1)))
    (list sentinel r)))
(define (aot-call-clos fn) (fn 'x 1 2 3 4 5 6))
(define (aot-call-clos9 fn) (fn 'x 1 2 3 4 5 6 7 8))
(define (aot-call-clos12 fn) (fn 'x 1 2 3 4 5 6 7 8 9 10 11))

(aot-check "#1231 variadic 7-arg direct"
           (equal? '(x 1 2 3 4 5 6) (aot-var-c 'x 1 2 3 4 5 6)))
(aot-check "#1231 variadic 8-arg direct"
           (equal? '(x 1 2 3 4 5 6 7) (aot-var-c 'x 1 2 3 4 5 6 7)))
(aot-check "#1231 variadic 9-arg direct"
           (equal? '(x 1 2 3 4 5 6 7 8) (aot-var-c 'x 1 2 3 4 5 6 7 8)))
(aot-check "#1231 variadic 10-arg direct"
           (equal? '(x 1 2 3 4 5 6 7 8 9) (aot-var-c 'x 1 2 3 4 5 6 7 8 9)))
(aot-check "#1231 variadic 12-arg direct"
           (equal? '(x 1 2 3 4 5 6 7 8 9 10 11) (aot-var-c 'x 1 2 3 4 5 6 7 8 9 10 11)))
(aot-check "#1231 rest-only 7-arg and 12-arg"
           (equal? '((1 2 3 4 5 6 7) (1 2 3 4 5 6 7 8 9 10 11 12))
                   (list (aot-var-all 1 2 3 4 5 6 7)
                         (aot-var-all 1 2 3 4 5 6 7 8 9 10 11 12))))
(aot-check "#1231 variadic closure 7/9/12-arg"
           (equal? '((x 1 2 3 4 5 6) (x 1 2 3 4 5 6 7 8) (x 1 2 3 4 5 6 7 8 9 10 11))
                   (list (aot-call-clos aot-var-c)
                         (aot-call-clos9 aot-var-c)
                         (aot-call-clos12 aot-var-c))))
(aot-check "#1231 fixed 8-arg and 10-arg"
           (equal? '((1 2 3 4 5 6 7 8) (1 2 3 4 5 6 7 8 9 10))
                   (list (aot-fixed-8 1 2 3 4 5 6 7 8)
                         (aot-fixed-10 1 2 3 4 5 6 7 8 9 10))))
(aot-check "#1231 fixed 8-arg TCO recursion"
           (equal? '(1 2 3 4 5 6 55) (aot-fixed-8-tco 10 1 2 3 4 5 6 0)))
(aot-check "#1231 variadic 1-arg calling 8-arg tail does not corrupt caller stack"
           (equal? '(777 (10 20 30 40 50 60 70 80)) (aot-var-caller-check)))
(aot-check "#1231 variadic 13-arg fails closed with error-object?"
           (guard (ex ((error-object? ex) #t) (else #f))
             (aot-var-all 1 2 3 4 5 6 7 8 9 10 11 12 13)
             #f))

;; 14. #1232: Multiple values ABI 5..12 values, first-class values & nested call-with-values
(define (aot-mv-0) (values))
(define (aot-mv-1) (values 42))
(define (aot-mv-5) (values 1 2 3 4 5))
(define (aot-mv-6) (values 1 2 3 4 5 6))
(define (aot-mv-7) (values 1 2 3 4 5 6 7))
(define (aot-mv-8) (values 1 2 3 4 5 6 7 8))
(define (aot-mv-10) (values 1 2 3 4 5 6 7 8 9 10))
(define (aot-mv-12) (values 1 2 3 4 5 6 7 8 9 10 11 12))
(define (aot-mv-collect prod) (call-with-values prod (lambda xs xs)))

(aot-check "#1232 mv 0/1/5/6/7/8/10/12 variadic consumer"
           (equal? '(() (42) (1 2 3 4 5) (1 2 3 4 5 6)
                     (1 2 3 4 5 6 7) (1 2 3 4 5 6 7 8)
                     (1 2 3 4 5 6 7 8 9 10)
                     (1 2 3 4 5 6 7 8 9 10 11 12))
                   (list (aot-mv-collect aot-mv-0)
                         (aot-mv-collect aot-mv-1)
                         (aot-mv-collect aot-mv-5)
                         (aot-mv-collect aot-mv-6)
                         (aot-mv-collect aot-mv-7)
                         (aot-mv-collect aot-mv-8)
                         (aot-mv-collect aot-mv-10)
                         (aot-mv-collect aot-mv-12))))
(aot-check "#1232 mv 5/7/8/12 fixed-arity consumers"
           (equal? '((1 2 3 4 5)
                     (1 2 3 4 5 6 7)
                     (1 2 3 4 5 6 7 8)
                     (1 2 3 4 5 6 7 8 9 10 11 12))
                   (list (call-with-values aot-mv-5 (lambda (a b c d e) (list a b c d e)))
                         (call-with-values aot-mv-7 (lambda (a b c d e f g) (list a b c d e f g)))
                         (call-with-values aot-mv-8 (lambda (a b c d e f g h) (list a b c d e f g h)))
                         (call-with-values aot-mv-12 (lambda (a b c d e f g h i j k l) (list a b c d e f g h i j k l))))))
(aot-check "#1232 first-class apply values 5 and 12"
           (equal? '((1 2 3 4 5) (1 2 3 4 5 6 7 8 9 10 11 12))
                   (list (call-with-values (lambda () (apply values '(1 2 3 4 5))) (lambda xs xs))
                         (call-with-values (lambda () (apply values '(1 2 3 4 5 6 7 8 9 10 11 12))) (lambda xs xs)))))
(aot-check "#1232 first-class values binding (6 values)"
           (let ((v values))
             (equal? '(1 2 3 4 5 6)
                     (call-with-values (lambda () (v 1 2 3 4 5 6)) (lambda xs xs)))))
(aot-check "#1232 values-list 0/5/8/12 and 13 Fail-Closed"
           (and (equal? '() (call-with-values (lambda () (values-list '())) (lambda xs xs)))
                (equal? '(1 2 3 4 5) (call-with-values (lambda () (values-list '(1 2 3 4 5))) (lambda xs xs)))
                (equal? '(1 2 3 4 5 6 7 8) (call-with-values (lambda () (values-list '(1 2 3 4 5 6 7 8))) (lambda xs xs)))
                (equal? '(1 2 3 4 5 6 7 8 9 10 11 12)
                        (call-with-values (lambda () (values-list '(1 2 3 4 5 6 7 8 9 10 11 12))) (lambda xs xs)))
                (guard (ex ((error-object? ex) #t) (else #f))
                  (values-list '(1 2 3 4 5 6 7 8 9 10 11 12 13))
                  #f)))
(aot-check "#1232 nested call-with-values consumer returning 5 values"
           (equal? '(10 20 30 40 50)
                   (call-with-values
                     (lambda ()
                       (call-with-values
                         (lambda () (values 1 2 3 4 5))
                         (lambda (a b c d e) (values (* a 10) (* b 10) (* c 10) (* d 10) (* e 10)))))
                     (lambda (v1 v2 v3 v4 v5) (list v1 v2 v3 v4 v5)))))

;; Section 15: Issue #1233 — Bytevector literals #u8(...)
(aot-check "#1233 empty #u8() literal"
           (and (bytevector? #u8())
                (= (bytevector-length #u8()) 0)))
(aot-check "#1233 single #u8(9) literal"
           (equal? #u8(9) (bytevector 9)))
(aot-check "#1233 multi #u8(0 1 127 255) literal"
           (equal? #u8(0 1 127 255) (bytevector 0 1 127 255)))
(aot-check "#1233 quoted '#u8(0 1 255) literal"
           (equal? '#u8(0 1 255) (bytevector 0 1 255)))
(aot-check "#1233 nested quoted '(#u8(1 2) #(#u8(3 4)))"
           (let ((x '(#u8(1 2) #(#u8(3 4)))))
             (and (equal? (car x) (bytevector 1 2))
                  (equal? (vector-ref (cadr x) 0) (bytevector 3 4)))))
(aot-check "#1233 quasiquote `(#u8(5 6) ,#u8(7 8))"
           (let ((q `(#u8(5 6) ,#u8(7 8))))
             (and (equal? (car q) (bytevector 5 6))
                  (equal? (cadr q) (bytevector 7 8)))))
(aot-check "#1233 bytevector literal eq? identity"
           (let ((b #u8(1 2 3)))
             (and (eq? b b)
                  (= (bytevector-u8-ref b 2) 3))))

(if (= *aot-fail-count* 0)
    'PASS
    'FAIL)
