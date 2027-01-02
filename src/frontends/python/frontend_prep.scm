;;; =======================================================================
;;; Python 3.12 Frontend Contract & Vertical-Slice Smoke Parser (Phase Py0)
;;; Conforms to DSN-33-11 §4.5 & Issue #1461
;;; Connects: tokenizer.scm -> token_runtime.scm -> py_lang.scm -> scope_legb.scm
;;; Zero external dependencies. Strict Proteus self-hosting Scheme subset.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Frontend Contract Declaration
;;; -----------------------------------------------------------------------

(define *py312-frontend-contract*
  '((language        . python)
    (version         . "3.12")
    (peg-mode        . token-stream)
    (ast-ir          . L_py_ast)
    (lowering-target . L_core-managed)
    (phase           . py0-prep)
    (features        . (offside-indent
                        pep-701-fstrings
                        pep-695-type-params
                        pep-634-soft-keywords
                        pep-709-inline-comprehensions
                        legb-cell-free))))

;;; -----------------------------------------------------------------------
;;; 2. Token-to-Span Helper
;;; -----------------------------------------------------------------------

(define (%py312-tok-span tok file)
  (if (peg-token? tok)
      (peg-token-span-info tok file)
      #f))

(define (%py312-skip-newlines)
  (peg-tok:star (peg-tok:kind 'NEWLINE)))

;;; -----------------------------------------------------------------------
;;; 3. Vertical-Slice Core Python 3.12 Grammar (Token-Stream PEG)
;;; Demonstrates:
;;;   - Warth left-recursion for additive / multiplicative / postfix exprs
;;;   - Soft keywords ('match', 'case', 'type') vs ordinary identifiers
;;;   - INDENT / DEDENT / NEWLINE suite parsing
;;;   - def name[T](params):, type Alias[T] = expr, match subj: case pat:
;;;   - PEP 701 f-strings -> py-joined-str / py-formatted-value
;;; -----------------------------------------------------------------------

(define (make-py312-core-parser file)
  (letrec
      ((p-nl
        (lambda () (peg-tok:kind 'NEWLINE)))
       (p-name-tok
        (lambda () (peg-tok:kind 'NAME)))
       (p-non-kw-name
        (lambda ()
          (peg-tok:pred
           (lambda (tok)
             (and (eq? (peg-token-kind tok) 'NAME)
                  (not (py312-keyword? (peg-token-value tok)))))
           "identifier")))
       (p-kw
        (lambda (kw) (peg-tok:kind+lit 'NAME kw)))
       (p-op
        (lambda (op) (peg-tok:kind+lit 'OP op)))
       (p-soft
        (lambda (kw) (peg-tok:soft-kw kw)))

       ;; --- F-string expression (PEP 701) ---
       (p-fstring
        (peg-tok:rule 'fstring
          (lambda ()
            (peg-tok:map
             (lambda (parts)
               (let ((st (car parts))
                     (items (cadr parts)))
                 (make-py-joined-str (%py312-tok-span st file) items)))
             (peg-tok:seq
              (peg-tok:kind 'FSTRING_START)
              (peg-tok:star
               (peg-tok:alt
                (peg-tok:map
                 (lambda (tok)
                   (make-py-constant (%py312-tok-span tok file)
                                     (peg-token-value tok)
                                     'str))
                 (peg-tok:kind 'FSTRING_MIDDLE))
                (peg-tok:map
                 (lambda (ep)
                   (let ((lbrace (list-ref ep 0))
                         (expr (list-ref ep 1))
                         (conv (list-ref ep 2))
                         (fspec (list-ref ep 3)))
                     (make-py-formatted-value (%py312-tok-span lbrace file)
                                              expr
                                              (if conv (cadr conv) -1)
                                              fspec)))
                 (peg-tok:seq
                  (p-op "{")
                  p-expr
                  (peg-tok:opt
                   (peg-tok:seq (p-op "!") (p-non-kw-name)))
                  (peg-tok:opt
                   (peg-tok:map
                    (lambda (sp) (make-py-joined-str #f (cadr sp)))
                    (peg-tok:seq
                     (p-op ":")
                     (peg-tok:star
                      (peg-tok:alt
                       (peg-tok:map
                        (lambda (tok)
                          (make-py-constant (%py312-tok-span tok file)
                                            (peg-token-value tok) 'str))
                        (peg-tok:kind 'FSTRING_MIDDLE))
                       (peg-tok:map
                        (lambda (ne)
                          (make-py-formatted-value #f (cadr ne) -1 #f))
                        (peg-tok:seq (p-op "{") p-expr (p-op "}"))))))))
                  (p-op "}")))))
              (peg-tok:kind 'FSTRING_END))))))

       ;; --- Primary / Atom ---
       (p-atom
        (peg-tok:rule 'atom
          (lambda ()
            (peg-tok:alt
             (peg-tok:map
              (lambda (tok)
                (make-py-constant (%py312-tok-span tok file)
                                  (peg-token-value tok) 'num))
              (peg-tok:kind 'NUMBER))
             (peg-tok:map
              (lambda (tok)
                (make-py-constant (%py312-tok-span tok file)
                                  (peg-token-value tok) 'str))
              (peg-tok:kind 'STRING))
             p-fstring
             (peg-tok:map
              (lambda (tok)
                (make-py-constant (%py312-tok-span tok file) #t 'bool))
              (p-kw "True"))
             (peg-tok:map
              (lambda (tok)
                (make-py-constant (%py312-tok-span tok file) #f 'bool))
              (p-kw "False"))
             (peg-tok:alt
              (peg-tok:map
               (lambda (tok)
                 (make-py-constant (%py312-tok-span tok file) 'None 'none))
               (p-kw "None"))
              (peg-tok:map
               (lambda (tok)
                 (make-py-name (%py312-tok-span tok file)
                               (string->symbol (peg-token-value tok)) 'load))
               (p-non-kw-name))
              (peg-tok:map
               (lambda (xs) (cadr xs))
               (peg-tok:seq (p-op "(") p-expr (p-op ")")))
              (peg-tok:map
               (lambda (xs)
                 (make-py-list (%py312-tok-span (car xs) file)
                               (if (cadr xs) (cadr xs) '()) 'load))
               (peg-tok:seq (p-op "[")
                            (peg-tok:opt (peg-tok:gather (p-op ",") p-expr #t))
                            (p-op "]"))))))))

       ;; --- Postfix (Warth Left-Recursion: call & attribute) ---
       (p-postfix
        (peg-tok:rule 'postfix
          (lambda ()
            (peg-tok:alt
             (peg-tok:map
              (lambda (xs)
                (make-py-call (py-ast-span (car xs))
                              (car xs)
                              (if (caddr xs) (caddr xs) '())
                              '()))
              (peg-tok:seq p-postfix (p-op "(")
                           (peg-tok:opt (peg-tok:gather (p-op ",") p-expr #t))
                           (p-op ")")))
             (peg-tok:map
              (lambda (xs)
                (make-py-attribute (py-ast-span (car xs))
                                   (car xs)
                                   (string->symbol (peg-token-value (caddr xs)))
                                   'load))
              (peg-tok:seq p-postfix (p-op ".") (p-name-tok)))
             p-atom))))

       ;; --- Multiplicative (Warth Left-Recursion) ---
       (p-term
        (peg-tok:rule 'term
          (lambda ()
            (peg-tok:alt
             (peg-tok:map
              (lambda (xs)
                (make-py-bin-op (py-ast-span (car xs))
                                (car xs)
                                (string->symbol (peg-token-value (cadr xs)))
                                (caddr xs)))
              (peg-tok:seq p-term
                           (peg-tok:alt (p-op "*") (p-op "/") (p-op "//") (p-op "%"))
                           p-postfix))
             p-postfix))))

       ;; --- Additive (Warth Left-Recursion) ---
       (p-arith
        (peg-tok:rule 'arith
          (lambda ()
            (peg-tok:alt
             (peg-tok:map
              (lambda (xs)
                (make-py-bin-op (py-ast-span (car xs))
                                (car xs)
                                (string->symbol (peg-token-value (cadr xs)))
                                (caddr xs)))
              (peg-tok:seq p-arith (peg-tok:alt (p-op "+") (p-op "-")) p-term))
             p-term))))

       ;; --- Comparison ---
       (p-expr
        (peg-tok:rule 'expr
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (let ((lhs (car xs))
                     (rest (cadr xs)))
                 (if (null? rest)
                     lhs
                     (make-py-compare (py-ast-span lhs) lhs
                                      (map (lambda (r) (string->symbol (peg-token-value (car r)))) rest)
                                      (map (lambda (r) (cadr r)) rest)))))
             (peg-tok:seq
              p-arith
              (peg-tok:star
               (peg-tok:seq
                (peg-tok:alt (p-op "==") (p-op "!=") (p-op "<") (p-op ">") (p-op "<=") (p-op ">="))
                p-arith)))))))

       ;; --- PEP 695 Type Parameters: [T, U] ---
       (p-type-params
        (peg-tok:rule 'type_params
          (lambda ()
            (peg-tok:map
             (lambda (xs) (cadr xs))
             (peg-tok:seq
              (p-op "[")
              (peg-tok:gather
               (p-op ",")
               (peg-tok:map
                (lambda (ps)
                  (let ((nt (car ps))
                        (bnd (cadr ps)))
                    (make-py-type-var (%py312-tok-span nt file)
                                      (string->symbol (peg-token-value nt))
                                      (if bnd (cadr bnd) #f))))
                (peg-tok:seq (p-non-kw-name)
                             (peg-tok:opt (peg-tok:seq (p-op ":") p-expr))))
               #t)
              (p-op "]"))))))

       ;; --- Suite (INDENT stmt+ DEDENT) ---
       (p-suite
        (peg-tok:rule 'suite
          (lambda ()
            (peg-tok:map
             (lambda (xs) (caddr xs))
             (peg-tok:seq (p-nl)
                          (peg-tok:kind 'INDENT)
                          (peg-tok:plus p-stmt)
                          (peg-tok:kind 'DEDENT))))))

       ;; --- Parameters ---
       (p-params
        (peg-tok:rule 'params
          (lambda ()
            (peg-tok:map
             (lambda (maybe-list)
               (let ((args (if maybe-list maybe-list '())))
                 (make-py-arguments '() args #f '() '() #f '())))
             (peg-tok:opt
              (peg-tok:gather
               (p-op ",")
               (peg-tok:map
                (lambda (ps)
                  (let ((nt (car ps))
                        (ann (cadr ps)))
                    (make-py-arg (%py312-tok-span nt file)
                                 (string->symbol (peg-token-value nt))
                                 (if ann (cadr ann) #f))))
                (peg-tok:seq (p-non-kw-name)
                             (peg-tok:opt (peg-tok:seq (p-op ":") p-expr))))
               #t))))))

       ;; --- Statements ---
       (p-def-stmt
        (peg-tok:rule 'def_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (let ((def-tok (list-ref xs 0))
                     (name-tok (list-ref xs 1))
                     (tps (list-ref xs 2))
                     (params (list-ref xs 4))
                     (body (list-ref xs 7)))
                 (make-py-func-def (%py312-tok-span def-tok file)
                                   (string->symbol (peg-token-value name-tok))
                                   (if tps tps '())
                                   params
                                   body
                                   '()
                                   #f)))
             (peg-tok:seq-list
              (list (p-kw "def")
                    (p-non-kw-name)
                    (peg-tok:opt p-type-params)
                    (p-op "(")
                    p-params
                    (p-op ")")
                    (p-op ":")
                    p-suite))))))

       (p-type-alias-stmt
        (peg-tok:rule 'type_alias_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (let ((kw-tok (list-ref xs 0))
                     (name-tok (list-ref xs 1))
                     (tps (list-ref xs 2))
                     (val (list-ref xs 4)))
                 (make-py-type-alias (%py312-tok-span kw-tok file)
                                     (make-py-name (%py312-tok-span name-tok file)
                                                   (string->symbol (peg-token-value name-tok))
                                                   'store)
                                     (if tps tps '())
                                     val)))
             (peg-tok:seq (p-soft "type")
                          (p-non-kw-name)
                          (peg-tok:opt p-type-params)
                          (p-op "=")
                          p-expr
                          (p-nl))))))

       (p-match-case
        (peg-tok:rule 'match_case
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (let ((ctok (list-ref xs 0))
                     (ptok (list-ref xs 1))
                     (body (list-ref xs 3)))
                 (make-py-match-case
                  (%py312-tok-span ctok file)
                  (cond
                    ((eq? (peg-token-kind ptok) 'NAME)
                     (let ((s (peg-token-value ptok)))
                       (if (string=? s "_")
                           (make-py-match-as (%py312-tok-span ptok file) #f #f)
                           (make-py-match-as (%py312-tok-span ptok file) #f (string->symbol s)))))
                    (else
                     (make-py-match-value (%py312-tok-span ptok file)
                                          (make-py-constant (%py312-tok-span ptok file)
                                                            (peg-token-value ptok) 'num))))
                  #f
                  body)))
             (peg-tok:seq (p-soft "case")
                          (peg-tok:alt (peg-tok:kind 'NUMBER)
                                       (peg-tok:kind 'STRING)
                                       (p-non-kw-name))
                          (p-op ":")
                          p-suite)))))

       (p-match-stmt
        (peg-tok:rule 'match_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-match (%py312-tok-span (list-ref xs 0) file)
                              (list-ref xs 1)
                              (list-ref xs 5)))
             (peg-tok:seq-list
              (list (p-soft "match")
                    p-expr
                    (p-op ":")
                    (p-nl)
                    (peg-tok:kind 'INDENT)
                    (peg-tok:plus p-match-case)
                    (peg-tok:kind 'DEDENT)))))))

       (p-if-stmt
        (peg-tok:rule 'if_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-if (%py312-tok-span (list-ref xs 0) file)
                           (list-ref xs 1)
                           (list-ref xs 3)
                           (if (list-ref xs 4) (caddr (list-ref xs 4)) '())))
             (peg-tok:seq (p-kw "if")
                          p-expr
                          (p-op ":")
                          p-suite
                          (peg-tok:opt
                           (peg-tok:seq (p-kw "else") (p-op ":") p-suite)))))))

       (p-return-stmt
        (peg-tok:rule 'return_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-return (%py312-tok-span (car xs) file) (cadr xs)))
             (peg-tok:seq (p-kw "return") (peg-tok:opt p-expr) (p-nl))))))

       (p-pass-stmt
        (peg-tok:rule 'pass_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs) (make-py-pass (%py312-tok-span (car xs) file)))
             (peg-tok:seq (p-kw "pass") (p-nl))))))

       (p-global-stmt
        (peg-tok:rule 'global_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-global (%py312-tok-span (car xs) file)
                               (map (lambda (t) (string->symbol (peg-token-value t))) (cadr xs))))
             (peg-tok:seq (p-kw "global")
                          (peg-tok:gather (p-op ",") (p-non-kw-name) #t)
                          (p-nl))))))

       (p-nonlocal-stmt
        (peg-tok:rule 'nonlocal_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-nonlocal (%py312-tok-span (car xs) file)
                                 (map (lambda (t) (string->symbol (peg-token-value t))) (cadr xs))))
             (peg-tok:seq (p-kw "nonlocal")
                          (peg-tok:gather (p-op ",") (p-non-kw-name) #t)
                          (p-nl))))))

       (p-assign-stmt
        (peg-tok:rule 'assign_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (let ((nt (car xs))
                     (val (caddr xs)))
                 (make-py-assign (%py312-tok-span nt file)
                                 (list (make-py-name (%py312-tok-span nt file)
                                                     (string->symbol (peg-token-value nt))
                                                     'store))
                                 val)))
             (peg-tok:seq (p-non-kw-name) (p-op "=") p-expr (p-nl))))))

       (p-expr-stmt
        (peg-tok:rule 'expr_stmt
          (lambda ()
            (peg-tok:map
             (lambda (xs) (make-py-expr-stmt (py-ast-span (car xs)) (car xs)))
             (peg-tok:seq p-expr (p-nl))))))

       (p-stmt
        (peg-tok:rule 'stmt
          (lambda ()
            (peg-tok:alt
             p-def-stmt
             p-type-alias-stmt
             p-match-stmt
             p-if-stmt
             p-return-stmt
             (peg-tok:alt
              p-pass-stmt
              p-global-stmt
              p-nonlocal-stmt
              p-assign-stmt
              p-expr-stmt)))))

       (p-module
        (peg-tok:rule 'module
          (lambda ()
            (peg-tok:map
             (lambda (xs)
               (make-py-module (vector file 1 0 1 0) (cadr xs) '()))
             (peg-tok:seq (%py312-skip-newlines)
                          (peg-tok:star p-stmt)
                          (peg-tok:eof)))))))
    p-module))

;;; -----------------------------------------------------------------------
;;; 4. Public Pipeline Entry Point
;;; -----------------------------------------------------------------------

(define (py312-parse-core-source text filename)
  (let ((tok-res (py312-tokenize-file-text text filename)))
    (if (not (eq? (car tok-res) 'ok))
        (list 'err 'tokenize (list-ref tok-res 1) (list-ref tok-res 2)
              (list (list-ref tok-res 3) (list-ref tok-res 4)))
        (let* ((toks (cadr tok-res))
               (parser (make-py312-core-parser filename))
               (parse-res (peg-tok:parse-result parser toks filename)))
          (if (not (eq? (car parse-res) 'ok))
              (list 'err 'parse 'SyntaxError (peg-tok:format-error parse-res) parse-res)
              (let* ((ast (cadr parse-res))
                     (ver-res (verify-py-ast ast)))
                (if (not (eq? (car ver-res) 'ok))
                    (list 'err 'verify 'InternalError (cadr ver-res) (caddr ver-res))
                    (let ((sc-res (py312-analyze-scopes ast)))
                      (if (not (eq? (car sc-res) 'ok))
                          (list 'err 'scope (list-ref sc-res 1) (list-ref sc-res 2) (list-ref sc-res 3))
                          (list 'ok ast (cadr sc-res)))))))))))
