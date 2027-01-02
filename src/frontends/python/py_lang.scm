;;; =======================================================================
;;; Python 3.12 Frontend: Canonical AST IR (L_py_ast) & Verifier
;;; Conforms to CPython 3.12 Python.asdl, DSN-33-11 §4.5 & Issue #1461
;;; Zero external dependencies. Strict Proteus self-hosting Scheme subset.
;;; Node layout: (tag span arg1 arg2 ...)
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Constants & Generic Accessors
;;; -----------------------------------------------------------------------

(define *py-ast-max-depth* 1024)
(define *py-ast-valid-ctx* '(load store del))

(define (py-ast-node? x)
  (and (pair? x) (symbol? (car x)) (pair? (cdr x))))

(define (py-ast-tag x)
  (if (pair? x) (car x) #f))

(define (py-ast-span x)
  (if (and (pair? x) (pair? (cdr x))) (cadr x) #f))

(define (py-valid-ctx? ctx)
  (if (memq ctx *py-ast-valid-ctx*) #t #f))

;;; -----------------------------------------------------------------------
;;; 2. Module Nodes
;;; -----------------------------------------------------------------------

(define (make-py-module span body type-ignores)
  (list 'py-module span body type-ignores))

(define (make-py-interactive span body)
  (list 'py-interactive span body))

(define (make-py-expression span body)
  (list 'py-expression span body))

;;; -----------------------------------------------------------------------
;;; 3. Statement Nodes (incl. PEP 634 match, PEP 654 except*, PEP 695 type)
;;; -----------------------------------------------------------------------

(define (make-py-func-def span name type-params args body decorators returns)
  (list 'py-func-def span name type-params args body decorators returns))

(define (make-py-async-func-def span name type-params args body decorators returns)
  (list 'py-async-func-def span name type-params args body decorators returns))

(define (make-py-class-def span name type-params bases keywords body decorators)
  (list 'py-class-def span name type-params bases keywords body decorators))

(define (make-py-return span value)
  (list 'py-return span value))

(define (make-py-delete span targets)
  (list 'py-delete span targets))

(define (make-py-assign span targets value)
  (list 'py-assign span targets value))

(define (make-py-type-alias span name type-params value)
  (list 'py-type-alias span name type-params value))

(define (make-py-aug-assign span target op value)
  (list 'py-aug-assign span target op value))

(define (make-py-ann-assign span target annotation value simple?)
  (list 'py-ann-assign span target annotation value simple?))

(define (make-py-for span target iter body orelse)
  (list 'py-for span target iter body orelse))

(define (make-py-async-for span target iter body orelse)
  (list 'py-async-for span target iter body orelse))

(define (make-py-while span test body orelse)
  (list 'py-while span test body orelse))

(define (make-py-if span test body orelse)
  (list 'py-if span test body orelse))

(define (make-py-with span items body)
  (list 'py-with span items body))

(define (make-py-async-with span items body)
  (list 'py-async-with span items body))

(define (make-py-match span subject cases)
  (list 'py-match span subject cases))

(define (make-py-raise span exc cause)
  (list 'py-raise span exc cause))

(define (make-py-try span body handlers orelse finalbody)
  (list 'py-try span body handlers orelse finalbody))

(define (make-py-try-star span body handlers orelse finalbody)
  (list 'py-try-star span body handlers orelse finalbody))

(define (make-py-assert span test msg)
  (list 'py-assert span test msg))

(define (make-py-import span names)
  (list 'py-import span names))

(define (make-py-import-from span module names level)
  (list 'py-import-from span module names level))

(define (make-py-global span names)
  (list 'py-global span names))

(define (make-py-nonlocal span names)
  (list 'py-nonlocal span names))

(define (make-py-expr-stmt span value)
  (list 'py-expr-stmt span value))

(define (make-py-pass span)
  (list 'py-pass span))

(define (make-py-break span)
  (list 'py-break span))

(define (make-py-continue span)
  (list 'py-continue span))

;;; -----------------------------------------------------------------------
;;; 4. Expression Nodes (incl. PEP 572 :=, PEP 701 f-string)
;;; -----------------------------------------------------------------------

(define (make-py-bool-op span op values)
  (list 'py-bool-op span op values))

(define (make-py-named-expr span target value)
  (list 'py-named-expr span target value))

(define (make-py-bin-op span left op right)
  (list 'py-bin-op span left op right))

(define (make-py-unary-op span op operand)
  (list 'py-unary-op span op operand))

(define (make-py-lambda span args body)
  (list 'py-lambda span args body))

(define (make-py-if-exp span test body orelse)
  (list 'py-if-exp span test body orelse))

(define (make-py-dict span keys values)
  (list 'py-dict span keys values))

(define (make-py-set span elts)
  (list 'py-set span elts))

(define (make-py-list-comp span elt generators)
  (list 'py-list-comp span elt generators))

(define (make-py-set-comp span elt generators)
  (list 'py-set-comp span elt generators))

(define (make-py-dict-comp span key value generators)
  (list 'py-dict-comp span key value generators))

(define (make-py-gen-exp span elt generators)
  (list 'py-gen-exp span elt generators))

(define (make-py-await span value)
  (list 'py-await span value))

(define (make-py-yield span value)
  (list 'py-yield span value))

(define (make-py-yield-from span value)
  (list 'py-yield-from span value))

(define (make-py-compare span left ops comparators)
  (list 'py-compare span left ops comparators))

(define (make-py-call span func args keywords)
  (list 'py-call span func args keywords))

(define (make-py-formatted-value span value conversion format-spec)
  (list 'py-formatted-value span value conversion format-spec))

(define (make-py-joined-str span values)
  (list 'py-joined-str span values))

(define (make-py-constant span value kind)
  (list 'py-constant span value kind))

(define (make-py-attribute span value attr ctx)
  (list 'py-attribute span value attr ctx))

(define (make-py-subscript span value slice ctx)
  (list 'py-subscript span value slice ctx))

(define (make-py-starred span value ctx)
  (list 'py-starred span value ctx))

(define (make-py-name span id ctx)
  (list 'py-name span id ctx))

(define (make-py-list span elts ctx)
  (list 'py-list span elts ctx))

(define (make-py-tuple span elts ctx)
  (list 'py-tuple span elts ctx))

(define (make-py-slice span lower upper step)
  (list 'py-slice span lower upper step))

;;; -----------------------------------------------------------------------
;;; 5. Pattern Nodes (PEP 634)
;;; -----------------------------------------------------------------------

(define (make-py-match-case span pattern guard-expr body)
  (list 'py-match-case span pattern guard-expr body))

(define (make-py-match-value span value)
  (list 'py-match-value span value))

(define (make-py-match-singleton span value)
  (list 'py-match-singleton span value))

(define (make-py-match-sequence span patterns)
  (list 'py-match-sequence span patterns))

(define (make-py-match-mapping span keys patterns rest)
  (list 'py-match-mapping span keys patterns rest))

(define (make-py-match-class span cls patterns kwd-attrs kwd-patterns)
  (list 'py-match-class span cls patterns kwd-attrs kwd-patterns))

(define (make-py-match-star span name)
  (list 'py-match-star span name))

(define (make-py-match-as span pattern name)
  (list 'py-match-as span pattern name))

(define (make-py-match-or span patterns)
  (list 'py-match-or span patterns))

;;; -----------------------------------------------------------------------
;;; 6. Type Parameter Nodes (PEP 695)
;;; -----------------------------------------------------------------------

(define (make-py-type-var span name bound)
  (list 'py-type-var span name bound))

(define (make-py-param-spec span name)
  (list 'py-param-spec span name))

(define (make-py-type-var-tuple span name)
  (list 'py-type-var-tuple span name))

;;; -----------------------------------------------------------------------
;;; 7. Auxiliary Nodes
;;; -----------------------------------------------------------------------

(define (make-py-arguments posonlyargs args vararg kwonlyargs kw-defaults kwarg defaults)
  (list 'py-arguments posonlyargs args vararg kwonlyargs kw-defaults kwarg defaults))

(define (make-py-arg span name annotation)
  (list 'py-arg span name annotation))

(define (make-py-comprehension target iter ifs is-async)
  (list 'py-comprehension target iter ifs is-async))

(define (make-py-except-handler span type name body)
  (list 'py-except-handler span type name body))

(define (make-py-alias name asname)
  (list 'py-alias name asname))

(define (make-py-withitem context-expr optional-vars)
  (list 'py-withitem context-expr optional-vars))

(define (make-py-keyword arg value)
  (list 'py-keyword arg value))

;;; -----------------------------------------------------------------------
;;; 8. Structural Verifier (CWE-674 Depth Cap)
;;; -----------------------------------------------------------------------

(define (%py-ok? r)
  (and (pair? r) (eq? (car r) 'ok)))

(define (%py-err reason node)
  (list 'err reason node))

(define (%py-check-list xs fn depth)
  (if (not (list? xs))
      (%py-err "expected list" xs)
      (let loop ((rest xs))
        (if (null? rest)
            (list 'ok)
            (let ((r (fn (car rest) depth)))
              (if (%py-ok? r)
                  (loop (cdr rest))
                  r))))))

(define (%py-check-opt x fn depth)
  (if (not x)
      (list 'ok)
      (fn x depth)))

(define (%py-check-arity node expected)
  (if (and (list? node) (= (length node) expected))
      (list 'ok)
      (%py-err "invalid node arity" node)))

(define (%py-check-sym-or-str x)
  (or (symbol? x) (string? x)))

(define (%py-check-type-param node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (pair? node))
          (%py-err "expected type-param node" node)
          (let ((tag (car node)))
            (cond
              ((eq? tag 'py-type-var)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar))
                     ar
                     (if (not (%py-check-sym-or-str (list-ref node 2)))
                         (%py-err "invalid py-type-var name" node)
                         (%py-check-opt (list-ref node 3) %py-check-expr (+ depth 1))))))
              ((or (eq? tag 'py-param-spec) (eq? tag 'py-type-var-tuple))
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar))
                     ar
                     (if (%py-check-sym-or-str (list-ref node 2))
                         (list 'ok)
                         (%py-err "invalid type-param name" node)))))
              (else
               (%py-err "unknown type-param tag" node)))))))

(define (%py-check-arg node depth)
  (if (not (and (list? node) (eq? (car node) 'py-arg) (= (length node) 4)))
      (%py-err "invalid py-arg node" node)
      (if (not (%py-check-sym-or-str (list-ref node 2)))
          (%py-err "invalid py-arg name" node)
          (%py-check-opt (list-ref node 3) %py-check-expr (+ depth 1)))))

(define (%py-check-arguments node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (and (list? node) (eq? (car node) 'py-arguments) (= (length node) 8)))
          (%py-err "invalid py-arguments node" node)
          (let ((d (+ depth 1)))
            (let ((r1 (%py-check-list (list-ref node 1) %py-check-arg d)))
              (if (not (%py-ok? r1)) r1
                  (let ((r2 (%py-check-list (list-ref node 2) %py-check-arg d)))
                    (if (not (%py-ok? r2)) r2
                        (let ((r3 (%py-check-opt (list-ref node 3) %py-check-arg d)))
                          (if (not (%py-ok? r3)) r3
                              (let ((r4 (%py-check-list (list-ref node 4) %py-check-arg d)))
                                (if (not (%py-ok? r4)) r4
                                    (let ((r5 (%py-check-list (list-ref node 5)
                                                              (lambda (x dd) (%py-check-opt x %py-check-expr dd))
                                                              d)))
                                      (if (not (%py-ok? r5)) r5
                                          (let ((r6 (%py-check-opt (list-ref node 6) %py-check-arg d)))
                                            (if (not (%py-ok? r6)) r6
                                                (%py-check-list (list-ref node 7) %py-check-expr d)))))))))))))))))

(define (%py-check-comprehension node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (and (list? node) (eq? (car node) 'py-comprehension) (= (length node) 5)))
          (%py-err "invalid py-comprehension node" node)
          (let* ((d (+ depth 1))
                 (r1 (%py-check-expr (list-ref node 1) d)))
            (if (not (%py-ok? r1)) r1
                (let ((r2 (%py-check-expr (list-ref node 2) d)))
                  (if (not (%py-ok? r2)) r2
                      (%py-check-list (list-ref node 3) %py-check-expr d))))))))

(define (%py-check-keyword node depth)
  (if (not (and (list? node) (eq? (car node) 'py-keyword) (= (length node) 3)))
      (%py-err "invalid py-keyword node" node)
      (%py-check-expr (list-ref node 2) (+ depth 1))))

(define (%py-check-except-handler node depth)
  (if (not (and (list? node) (eq? (car node) 'py-except-handler) (= (length node) 5)))
      (%py-err "invalid py-except-handler node" node)
      (let* ((d (+ depth 1))
             (r1 (%py-check-opt (list-ref node 2) %py-check-expr d)))
        (if (not (%py-ok? r1)) r1
            (%py-check-list (list-ref node 4) %py-check-stmt d)))))

(define (%py-check-withitem node depth)
  (if (not (and (list? node) (eq? (car node) 'py-withitem) (= (length node) 3)))
      (%py-err "invalid py-withitem node" node)
      (let* ((d (+ depth 1))
             (r1 (%py-check-expr (list-ref node 1) d)))
        (if (not (%py-ok? r1)) r1
            (%py-check-opt (list-ref node 2) %py-check-expr d)))))

(define (%py-check-alias node depth)
  (if (and (list? node) (eq? (car node) 'py-alias) (= (length node) 3)
           (%py-check-sym-or-str (list-ref node 1)))
      (list 'ok)
      (%py-err "invalid py-alias node" node)))

(define (%py-check-pattern node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (pair? node))
          (%py-err "expected pattern node" node)
          (let ((tag (car node))
                (d (+ depth 1)))
            (cond
              ((eq? tag 'py-match-value)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-expr (list-ref node 2) d))))
              ((eq? tag 'py-match-singleton)
               (%py-check-arity node 3))
              ((or (eq? tag 'py-match-sequence) (eq? tag 'py-match-or))
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-pattern d))))
              ((eq? tag 'py-match-mapping)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 2) %py-check-expr d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 3) %py-check-pattern d))))))
              ((eq? tag 'py-match-class)
               (let ((ar (%py-check-arity node 6)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 3) %py-check-pattern d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-list (list-ref node 5) %py-check-pattern d))))))))
              ((eq? tag 'py-match-star)
               (%py-check-arity node 3))
              ((eq? tag 'py-match-as)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar (%py-check-opt (list-ref node 2) %py-check-pattern d))))
              (else
               (%py-err "unknown pattern tag" node)))))))

(define (%py-check-match-case node depth)
  (if (not (and (list? node) (eq? (car node) 'py-match-case) (= (length node) 5)))
      (%py-err "invalid py-match-case node" node)
      (let* ((d (+ depth 1))
             (r1 (%py-check-pattern (list-ref node 2) d)))
        (if (not (%py-ok? r1)) r1
            (let ((r2 (%py-check-opt (list-ref node 3) %py-check-expr d)))
              (if (not (%py-ok? r2)) r2
                  (%py-check-list (list-ref node 4) %py-check-stmt d)))))))

(define (%py-check-expr node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (pair? node))
          (%py-err "expected expr node" node)
          (let ((tag (car node))
                (d (+ depth 1)))
            (cond
              ((eq? tag 'py-name)
               (let ((ar (%py-check-arity node 4)))
                 (cond
                   ((not (%py-ok? ar)) ar)
                   ((not (%py-check-sym-or-str (list-ref node 2)))
                    (%py-err "invalid py-name id" node))
                   ((not (py-valid-ctx? (list-ref node 3)))
                    (%py-err "invalid py-name ctx" node))
                   (else (list 'ok)))))
              ((eq? tag 'py-constant)
               (%py-check-arity node 4))
              ((eq? tag 'py-bool-op)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 3) %py-check-expr d))))
              ((eq? tag 'py-named-expr)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 3) d))))))
              ((eq? tag 'py-bin-op)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 4) d))))))
              ((or (eq? tag 'py-unary-op))
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar (%py-check-expr (list-ref node 3) d))))
              ((or (eq? tag 'py-await) (eq? tag 'py-yield-from))
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-expr (list-ref node 2) d))))
              ((eq? tag 'py-yield)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-opt (list-ref node 2) %py-check-expr d))))
              ((eq? tag 'py-lambda)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-arguments (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 3) d))))))
              ((eq? tag 'py-if-exp)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-expr (list-ref node 3) d)))
                             (if (not (%py-ok? r2)) r2 (%py-check-expr (list-ref node 4) d))))))))
              ((eq? tag 'py-dict)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 2)
                                               (lambda (x dd) (%py-check-opt x %py-check-expr dd))
                                               d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 3) %py-check-expr d))))))
              ((or (eq? tag 'py-set) (eq? tag 'py-joined-str))
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-expr d))))
              ((or (eq? tag 'py-list) (eq? tag 'py-tuple))
               (let ((ar (%py-check-arity node 4)))
                 (cond
                   ((not (%py-ok? ar)) ar)
                   ((not (py-valid-ctx? (list-ref node 3)))
                    (%py-err "invalid sequence ctx" node))
                   (else (%py-check-list (list-ref node 2) %py-check-expr d)))))
              ((or (eq? tag 'py-list-comp) (eq? tag 'py-set-comp) (eq? tag 'py-gen-exp))
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 3) %py-check-comprehension d))))))
              ((eq? tag 'py-dict-comp)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-expr (list-ref node 3) d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-list (list-ref node 4) %py-check-comprehension d))))))))
              ((eq? tag 'py-compare)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 4) %py-check-expr d))))))
              ((eq? tag 'py-call)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 3) %py-check-expr d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-list (list-ref node 4) %py-check-keyword d))))))))
              ((eq? tag 'py-formatted-value)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-opt (list-ref node 4) %py-check-expr d))))))
              ((eq? tag 'py-attribute)
               (let ((ar (%py-check-arity node 5)))
                 (cond
                   ((not (%py-ok? ar)) ar)
                   ((not (py-valid-ctx? (list-ref node 4)))
                    (%py-err "invalid py-attribute ctx" node))
                   (else (%py-check-expr (list-ref node 2) d)))))
              ((eq? tag 'py-subscript)
               (let ((ar (%py-check-arity node 5)))
                 (cond
                   ((not (%py-ok? ar)) ar)
                   ((not (py-valid-ctx? (list-ref node 4)))
                    (%py-err "invalid py-subscript ctx" node))
                   (else
                    (let ((r1 (%py-check-expr (list-ref node 2) d)))
                      (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 3) d)))))))
              ((eq? tag 'py-starred)
               (let ((ar (%py-check-arity node 4)))
                 (cond
                   ((not (%py-ok? ar)) ar)
                   ((not (py-valid-ctx? (list-ref node 3)))
                    (%py-err "invalid py-starred ctx" node))
                   (else (%py-check-expr (list-ref node 2) d)))))
              ((eq? tag 'py-slice)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-opt (list-ref node 2) %py-check-expr d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-opt (list-ref node 3) %py-check-expr d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-opt (list-ref node 4) %py-check-expr d))))))))
              (else
               (%py-err "unknown expr tag" node)))))))

(define (%py-check-stmt node depth)
  (if (> depth *py-ast-max-depth*)
      (%py-err "AST max depth exceeded" node)
      (if (not (pair? node))
          (%py-err "expected stmt node" node)
          (let ((tag (car node))
                (d (+ depth 1)))
            (cond
              ((or (eq? tag 'py-func-def) (eq? tag 'py-async-func-def))
               (let ((ar (%py-check-arity node 8)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 3) %py-check-type-param d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-arguments (list-ref node 4) d)))
                             (if (not (%py-ok? r2)) r2
                                 (let ((r3 (%py-check-list (list-ref node 5) %py-check-stmt d)))
                                   (if (not (%py-ok? r3)) r3
                                       (let ((r4 (%py-check-list (list-ref node 6) %py-check-expr d)))
                                         (if (not (%py-ok? r4)) r4
                                             (%py-check-opt (list-ref node 7) %py-check-expr d))))))))))))
              ((eq? tag 'py-class-def)
               (let ((ar (%py-check-arity node 8)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 3) %py-check-type-param d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 4) %py-check-expr d)))
                             (if (not (%py-ok? r2)) r2
                                 (let ((r3 (%py-check-list (list-ref node 5) %py-check-keyword d)))
                                   (if (not (%py-ok? r3)) r3
                                       (let ((r4 (%py-check-list (list-ref node 6) %py-check-stmt d)))
                                         (if (not (%py-ok? r4)) r4
                                             (%py-check-list (list-ref node 7) %py-check-expr d))))))))))))
              ((eq? tag 'py-return)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-opt (list-ref node 2) %py-check-expr d))))
              ((eq? tag 'py-delete)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-expr d))))
              ((eq? tag 'py-assign)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 2) %py-check-expr d)))
                       (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 3) d))))))
              ((eq? tag 'py-type-alias)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 3) %py-check-type-param d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-expr (list-ref node 4) d))))))))
              ((eq? tag 'py-aug-assign)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1 (%py-check-expr (list-ref node 4) d))))))
              ((eq? tag 'py-ann-assign)
               (let ((ar (%py-check-arity node 6)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-expr (list-ref node 3) d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-opt (list-ref node 4) %py-check-expr d))))))))
              ((or (eq? tag 'py-for) (eq? tag 'py-async-for))
               (let ((ar (%py-check-arity node 6)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-expr (list-ref node 3) d)))
                             (if (not (%py-ok? r2)) r2
                                 (let ((r3 (%py-check-list (list-ref node 4) %py-check-stmt d)))
                                   (if (not (%py-ok? r3)) r3
                                       (%py-check-list (list-ref node 5) %py-check-stmt d))))))))))
              ((or (eq? tag 'py-while) (eq? tag 'py-if))
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 3) %py-check-stmt d)))
                             (if (not (%py-ok? r2)) r2
                                 (%py-check-list (list-ref node 4) %py-check-stmt d))))))))
              ((or (eq? tag 'py-with) (eq? tag 'py-async-with))
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 2) %py-check-withitem d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 3) %py-check-stmt d))))))
              ((eq? tag 'py-match)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-list (list-ref node 3) %py-check-match-case d))))))
              ((eq? tag 'py-raise)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-opt (list-ref node 2) %py-check-expr d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-opt (list-ref node 3) %py-check-expr d))))))
              ((or (eq? tag 'py-try) (eq? tag 'py-try-star))
               (let ((ar (%py-check-arity node 6)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-list (list-ref node 2) %py-check-stmt d)))
                       (if (not (%py-ok? r1)) r1
                           (let ((r2 (%py-check-list (list-ref node 3) %py-check-except-handler d)))
                             (if (not (%py-ok? r2)) r2
                                 (let ((r3 (%py-check-list (list-ref node 4) %py-check-stmt d)))
                                   (if (not (%py-ok? r3)) r3
                                       (%py-check-list (list-ref node 5) %py-check-stmt d))))))))))
              ((eq? tag 'py-assert)
               (let ((ar (%py-check-arity node 4)))
                 (if (not (%py-ok? ar)) ar
                     (let ((r1 (%py-check-expr (list-ref node 2) d)))
                       (if (not (%py-ok? r1)) r1
                           (%py-check-opt (list-ref node 3) %py-check-expr d))))))
              ((eq? tag 'py-import)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-alias d))))
              ((eq? tag 'py-import-from)
               (let ((ar (%py-check-arity node 5)))
                 (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 3) %py-check-alias d))))
              ((or (eq? tag 'py-global) (eq? tag 'py-nonlocal))
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar
                     (if (and (list? (list-ref node 2)) (pair? (list-ref node 2)))
                         (list 'ok)
                         (%py-err "global/nonlocal requires non-empty name list" node)))))
              ((eq? tag 'py-expr-stmt)
               (let ((ar (%py-check-arity node 3)))
                 (if (not (%py-ok? ar)) ar (%py-check-expr (list-ref node 2) d))))
              ((or (eq? tag 'py-pass) (eq? tag 'py-break) (eq? tag 'py-continue))
               (%py-check-arity node 2))
              (else
               (%py-err "unknown stmt tag" node)))))))

(define (verify-py-ast node)
  (if (not (py-ast-node? node))
      (%py-err "expected Python AST node" node)
      (let ((tag (car node)))
        (cond
          ((eq? tag 'py-module)
           (let ((ar (%py-check-arity node 4)))
             (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-stmt 1))))
          ((eq? tag 'py-interactive)
           (let ((ar (%py-check-arity node 3)))
             (if (not (%py-ok? ar)) ar (%py-check-list (list-ref node 2) %py-check-stmt 1))))
          ((eq? tag 'py-expression)
           (let ((ar (%py-check-arity node 3)))
             (if (not (%py-ok? ar)) ar (%py-check-expr (list-ref node 2) 1))))
          ((memq tag '(py-func-def py-async-func-def py-class-def py-return py-delete
                       py-assign py-type-alias py-aug-assign py-ann-assign
                       py-for py-async-for py-while py-if py-with py-async-with
                       py-match py-raise py-try py-try-star py-assert
                       py-import py-import-from py-global py-nonlocal
                       py-expr-stmt py-pass py-break py-continue))
           (%py-check-stmt node 1))
          ((memq tag '(py-bool-op py-named-expr py-bin-op py-unary-op py-lambda
                       py-if-exp py-dict py-set py-list-comp py-set-comp py-dict-comp
                       py-gen-exp py-await py-yield py-yield-from py-compare py-call
                       py-formatted-value py-joined-str py-constant py-attribute
                       py-subscript py-starred py-name py-list py-tuple py-slice))
           (%py-check-expr node 1))
          (else
           (%py-err "unknown root AST tag" node))))))
