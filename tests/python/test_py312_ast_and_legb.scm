;;; =======================================================================
;;; Test Suite: Python 3.12 AST Verifier, LEGB/PEP 709/PEP 695 & Smoke Parser
;;; Conforms to Issue #1461 / Phase Py0
;;; =======================================================================

(display "\n=== [Test Suite: Python 3.12 AST, LEGB & Smoke Parser (Issue #1461)] ===\n\n")

(define (find-child-scope parent name)
  (let loop ((cs (py-scope-children parent)))
    (cond
      ((null? cs) #f)
      ((equal? (py-scope-name (car cs)) name) (car cs))
      (else (loop (cdr cs))))))

;; Group 1: AST Verifier & CWE-674 depth cap
(display "--- Group 1: L_py_ast Verifier ---\n")
(let ((ast (make-py-module #f
             (list (make-py-type-alias #f (make-py-name #f 'Vec 'store)
                     (list (make-py-type-var #f 'T #f))
                     (make-py-name #f 'list 'load))
                   (make-py-try-star #f
                     (list (make-py-pass #f))
                     (list (make-py-except-handler #f (make-py-name #f 'ValueError 'load) 'e
                             (list (make-py-pass #f))))
                     '() '()))
             '())))
  (assert-equal "valid PEP 695 + PEP 654 AST passes verify-py-ast" '(ok) (verify-py-ast ast)))

(assert-equal "invalid ctx fails verify-py-ast" 'err (car (verify-py-ast (make-py-name #f 'x 'bogus))))
(assert-equal "unknown tag fails verify-py-ast" 'err (car (verify-py-ast '(py-bogus #f))))

(let ((deep (let loop ((i 0) (acc (make-py-constant #f 1 'num)))
              (if (> i (+ *py-ast-max-depth* 5))
                  acc
                  (loop (+ i 1) (make-py-unary-op #f 'USub acc))))))
  (assert-equal "CWE-674 deep AST rejected by verify-py-ast" 'err (car (verify-py-ast deep))))

;; Group 2: LEGB, cell/free promotion & class-scope skipping
(display "--- Group 2: LEGB & Class Scope Skipping ---\n")
(let* ((inner (make-py-func-def #f 'inner '()
                (make-py-arguments '() '() #f '() '() #f '())
                (list (make-py-nonlocal #f '(x))
                      (make-py-assign #f (list (make-py-name #f 'x 'store))
                                      (make-py-bin-op #f (make-py-name #f 'x 'load) '+
                                                      (make-py-name #f 'g 'load)))
                      (make-py-return #f (make-py-name #f 'x 'load)))
                '() #f))
       (cls (make-py-class-def #f 'C '() '() '()
              (list (make-py-assign #f (list (make-py-name #f 'x 'store))
                                    (make-py-constant #f 99 'num))
                    inner)
              '()))
       (outer (make-py-func-def #f 'outer '()
                (make-py-arguments '() '() #f '() '() #f '())
                (list (make-py-assign #f (list (make-py-name #f 'x 'store))
                                      (make-py-constant #f 1 'num))
                      cls
                      (make-py-return #f (make-py-name #f 'C 'load)))
                '() #f))
       (mod (make-py-module #f (list outer) '()))
       (res (py312-analyze-scopes mod)))
  (assert-equal "scope analysis ok" 'ok (car res))
  (let* ((root (cadr res))
         (sc-outer (find-child-scope root 'outer))
         (sc-cls (find-child-scope sc-outer 'C))
         (sc-inner (find-child-scope sc-cls 'inner)))
    (assert-equal "outer x promoted to cell" 'cell (py-scope-lookup-kind sc-outer 'x))
    (assert-equal "class x stays local (skipped by nonlocal)" 'local (py-scope-lookup-kind sc-cls 'x))
    (assert-equal "inner x is nonlocal" 'nonlocal (py-scope-lookup-kind sc-inner 'x))
    (assert-equal "inner g is global-implicit" 'global-implicit (py-scope-lookup-kind sc-inner 'g))
    (assert-true "binding-id assigned" (integer? (py-scope-lookup-binding-id sc-outer 'x)))))

;; Group 3: PEP 709 inline comprehensions vs genexp & PEP 572 walrus conflicts
(display "--- Group 3: PEP 709 & PEP 572 ---\n")
(let* ((comp (make-py-list-comp #f
               (make-py-named-expr #f (make-py-name #f 'last 'store) (make-py-name #f 'i 'load))
               (list (make-py-comprehension (make-py-name #f 'i 'store)
                                            (make-py-name #f 'items 'load) '() #f))))
       (gen (make-py-gen-exp #f
              (make-py-name #f 'j 'load)
              (list (make-py-comprehension (make-py-name #f 'j 'store)
                                           (make-py-name #f 'items 'load) '() #f))))
       (fn (make-py-func-def #f 'f '()
             (make-py-arguments '() (list (make-py-arg #f 'items #f)) #f '() '() #f '())
             (list (make-py-assign #f (list (make-py-name #f 'a 'store)) comp)
                   (make-py-assign #f (list (make-py-name #f 'b 'store)) gen))
             '() #f))
       (res (py312-analyze-scopes (make-py-module #f (list fn) '()))))
  (assert-equal "PEP 709 + genexp ok" 'ok (car res))
  (let ((sc-fn (find-child-scope (cadr res) 'f)))
    (assert-equal "list-comp inlined (count == 1)" 1 (py-scope-inlined-comps sc-fn))
    (assert-equal "walrus binds 'last' in enclosing fn scope" 'local (py-scope-lookup-kind sc-fn 'last))
    (assert-true "genexp creates nested child scope" (py-scope? (find-child-scope sc-fn "<genexpr>")))))

;; Walrus cannot rebind active comprehension iteration variable
(let* ((bad-comp (make-py-list-comp #f
                   (make-py-named-expr #f (make-py-name #f 'i 'store) (make-py-constant #f 1 'num))
                   (list (make-py-comprehension (make-py-name #f 'i 'store)
                                                (make-py-name #f 'xs 'load) '() #f))))
       (res (py312-analyze-scopes (make-py-module #f (list (make-py-expr-stmt #f bad-comp)) '()))))
  (assert-equal "walrus rebinding comp iter var rejected" 'err (car res)))

;; Fail-Closed illegal nonlocal / global+nonlocal
(assert-equal "nonlocal at module level rejected" 'err
              (car (py312-analyze-scopes (make-py-module #f (list (make-py-nonlocal #f '(x))) '()))))
(assert-equal "missing nonlocal binding rejected" 'err
              (car (py312-analyze-scopes
                    (make-py-module #f
                      (list (make-py-func-def #f 'f '()
                              (make-py-arguments '() '() #f '() '() #f '())
                              (list (make-py-nonlocal #f '(missing))) '() #f))
                      '()))))
(assert-equal "global and nonlocal conflict rejected" 'err
              (car (py312-analyze-scopes
                    (make-py-module #f
                      (list (make-py-func-def #f 'f '()
                              (make-py-arguments '() '() #f '() '() #f '())
                              (list (make-py-global #f '(x)) (make-py-nonlocal #f '(x))) '() #f))
                      '()))))

;; Group 4: Vertical-Slice Smoke Parser (py312-parse-core-source)
(display "--- Group 4: Vertical-Slice Core Parser E2E ---\n")
(let ((src "type Alias[T] = list\n\ndef add[T](x: T, y: T):\n    type_val = x + y * 2\n    match type_val:\n        case 0:\n            return f\"zero:{type_val!r}\"\n        case other:\n            return other\n"))
  (let ((res (py312-parse-core-source src "sample.py")))
    (assert-equal "vertical-slice parse+verify+scope ok" 'ok (car res))
    (let* ((ast (cadr res))
           (root (caddr res))
           (tp-add (find-child-scope root "<tp:add")))
      (assert-equal "module has 2 top-level stmts" 2 (length (list-ref ast 2)))
      (assert-equal "PEP 695 type alias bound in module" 'global-explicit (py-scope-lookup-kind root 'Alias))
      (assert-true "PEP 695 type-params scope created for def add[T]" (py-scope? tp-add))
      (assert-equal "T classified as type-param" 'type-param (py-scope-lookup-kind tp-add 'T)))))

;; Soft keywords usable as normal identifiers
(let ((res (py312-parse-core-source "type = 1\nmatch = type + 2\ncase = match\n" "soft.py")))
  (assert-equal "soft keywords as identifiers ok" 'ok (car res))
  (let ((root (caddr res)))
    (assert-equal "type bound as normal var" 'global-explicit (py-scope-lookup-kind root 'type))
    (assert-equal "match bound as normal var" 'global-explicit (py-scope-lookup-kind root 'match))
    (assert-equal "case bound as normal var" 'global-explicit (py-scope-lookup-kind root 'case))))

(display "\n[PASS] All Python 3.12 AST, LEGB & smoke parser tests passed.\n")
(assert-report)
