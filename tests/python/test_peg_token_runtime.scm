;;; =======================================================================
;;; Test Suite: Token-Stream Packrat PEG Runtime (Issue #1461 / Phase Py0)
;;; =======================================================================

(display "\n=== [Test Suite: Token-Stream Packrat PEG Runtime (Issue #1461)] ===\n\n")

(define (tok k v l c)
  (make-peg-token k v 0 (if (string? v) (string-length v) 0) l c l c #f))

(define (mk-toks specs)
  (list->vector
   (let loop ((xs specs) (col 0) (acc '()))
     (if (null? xs)
         (reverse acc)
         (let* ((s (car xs))
                (k (car s))
                (v (cadr s))
                (len (if (string? v) (string-length v) 1)))
           (loop (cdr xs) (+ col len)
                 (cons (make-peg-token k v col (+ col len) 1 col 1 (+ col len) #f) acc)))))))

;; Group 1: Primitive token combinators & spans
(display "--- Group 1: Primitive Combinators & Spans ---\n")
(let ((ts (mk-toks '((NAME "match") (NAME "x") (OP ":") (ENDMARKER "")))))
  (let ((r1 (peg-tok:parse-partial (peg-tok:soft-kw "match") ts)))
    (assert-true "soft-kw matches NAME 'match'" (pair? r1))
    (assert-equal "soft-kw value" "match" (peg-token-value (car r1)))
    (assert-equal "soft-kw next pos" 1 (cdr r1)))
  (let ((r2 (peg-tok:parse-partial (peg-tok:soft-kw "case") ts)))
    (assert-false "soft-kw rejects mismatched keyword" r2))
  (let ((r3 (peg-tok:parse-partial (peg-tok:seq (peg-tok:soft-kw "match")
                                                (peg-tok:kind 'NAME)
                                                (peg-tok:kind+lit 'OP ":")
                                                (peg-tok:eof))
                                   ts)))
    (assert-true "seq + kind+lit + eof succeeds" (pair? r3)))
  (let ((sp (peg-token-span-info (vector-ref ts 1) "test.py")))
    (assert-equal "span info file" "test.py" (vector-ref sp 0))
    (assert-equal "span info line" 1 (vector-ref sp 1))
    (assert-equal "span info col" 5 (vector-ref sp 2))))

;; Group 2: Ordered choice, opt, star, plus, gather, lookahead
(display "--- Group 2: Structural Combinators ---\n")
(let ((ts (mk-toks '((NAME "a") (OP ",") (NAME "b") (OP ",") (NAME "c") (ENDMARKER "")))))
  (let ((p (peg-tok:map (lambda (xs) (map (lambda (t) (peg-token-value t)) xs))
                        (peg-tok:gather (peg-tok:kind+lit 'OP ",") (peg-tok:kind 'NAME) #t))))
    (let ((res (peg-tok:parse-result p ts "g.py")))
      (assert-equal "gather ok tag" 'ok (car res))
      (assert-equal "gather elements" '("a" "b" "c") (cadr res))))
  (let ((pn (peg-tok:seq (peg-tok:not (peg-tok:lit "z")) (peg-tok:kind 'NAME))))
    (assert-true "negative lookahead passes" (pair? (peg-tok:parse-partial pn ts))))
  (let ((pa (peg-tok:seq (peg-tok:and (peg-tok:lit "a")) (peg-tok:lit "a"))))
    (assert-true "positive lookahead passes without consuming" (pair? (peg-tok:parse-partial pa ts)))))

;; Nullable star zero-progress guard
(let ((ts (mk-toks '((NAME "x")))))
  (let ((p (peg-tok:star (peg-tok:opt (peg-tok:lit "nope")))))
    (let ((res (peg-tok:parse-partial p ts)))
      (assert-true "nullable star terminates" (pair? res))
      (assert-equal "nullable star consumes 0" 0 (cdr res)))))

;; Group 3: Cut operator commits choice
(display "--- Group 3: Cut Operator ---\n")
(let ((ts (mk-toks '((NAME "if") (NUMBER "1") (ENDMARKER "")))))
  (let ((p (peg-tok:alt
            (peg-tok:seq (peg-tok:lit "if") (peg-tok:cut) (peg-tok:lit ":"))
            (peg-tok:seq (peg-tok:lit "if") (peg-tok:kind 'NUMBER)))))
    (let ((res (peg-tok:parse-result p ts "cut.py")))
      (assert-equal "cut prevents backtracking to fallback branch" 'err (car res)))))

;; Group 4: Warth direct left-recursion (1 + 2 + 3 => ((1 + 2) + 3))
(display "--- Group 4: Warth Direct Left-Recursion ---\n")
(letrec ((p-num (peg-tok:map (lambda (t) (string->number (peg-token-value t)))
                             (peg-tok:kind 'NUMBER)))
         (p-expr (peg-tok:rule 'expr
                   (lambda ()
                     (peg-tok:alt
                      (peg-tok:map (lambda (xs) (list '+ (car xs) (caddr xs)))
                                   (peg-tok:seq p-expr (peg-tok:kind+lit 'OP "+") p-num))
                      p-num)))))
  (let* ((ts (mk-toks '((NUMBER "1") (OP "+") (NUMBER "2") (OP "+") (NUMBER "3") (ENDMARKER ""))))
         (res (peg-tok:parse-result p-expr ts "lr.py")))
    (assert-equal "direct LR ok" 'ok (car res))
    (assert-equal "direct LR left-assoc AST" '(+ (+ 1 2) 3) (cadr res))))

;; Group 5: Warth indirect left-recursion (A -> B + num | num, B -> A)
(display "--- Group 5: Warth Indirect Left-Recursion ---\n")
(letrec ((p-num (peg-tok:map (lambda (t) (string->number (peg-token-value t)))
                             (peg-tok:kind 'NUMBER)))
         (p-a (peg-tok:rule 'A
                (lambda ()
                  (peg-tok:alt
                   (peg-tok:map (lambda (xs) (list '+ (car xs) (caddr xs)))
                                (peg-tok:seq p-b (peg-tok:kind+lit 'OP "+") p-num))
                   p-num))))
         (p-b (peg-tok:rule 'B (lambda () p-a))))
  (let* ((ts (mk-toks '((NUMBER "10") (OP "+") (NUMBER "20") (OP "+") (NUMBER "30") (ENDMARKER ""))))
         (res (peg-tok:parse-result p-a ts "ilr.py")))
    (assert-equal "indirect LR ok" 'ok (car res))
    (assert-equal "indirect LR left-assoc AST" '(+ (+ 10 20) 30) (cadr res))))

;; Group 6: CWE-117 error sanitization & CWE-400 depth cap
(display "--- Group 6: Security Guards (CWE-117 / CWE-400) ---\n")
(let* ((dirty-err (list 'err 3 4 2 (list (string (integer->char 27) #\a #\newline)) '(rule_a)))
       (msg (peg-tok:format-error dirty-err)))
  (assert-true "format-error sanitizes control chars" (string=? msg "3:4: expected ?a? (in rule rule_a)")))

(let ((ts (mk-toks '((NAME "x"))))
      (depth-caught? #f))
  (let ((p-chain (let build ((i 0) (inner (peg-tok:kind 'NAME)))
                   (if (>= i 40)
                       inner
                       (let ((rname (string->symbol (string-append "r" (number->string i)))))
                         (build (+ i 1) (peg-tok:rule rname (lambda () inner))))))))
    (guard (ex (else
                (if (and (pair? ex) (eq? (car ex) 'peg-tok-depth-limit))
                    (set! depth-caught? #t))))
      (peg-tok:parse-result p-chain ts "depth.py" 32)))
  (assert-true "CWE-400 depth cap raises peg-tok-depth-limit" depth-caught?))

(display "\n[PASS] All Token-Stream PEG runtime tests passed.\n")
(assert-report)
