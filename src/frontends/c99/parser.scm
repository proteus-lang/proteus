;;; =======================================================================
;;; Proteus C99 Frontend: PEG-Based C99 Parser & L_c_ast Builder
;;; Conforms to DSN-33-11 §4.2, DSN-33-22 §3, DSN-33-32 & Issue #931 / #915
;;; Uses tools/grammars/c99.peg with Warth left-recursion, <source-span> (#824),
;;; and <binding-id> / Scope Manager (#837) for typedef disambiguation.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. CST / String Utilities
;;; -----------------------------------------------------------------------

(define (%c99-cst->string node)
  (cond
    ((string? node) node)
    ((char? node) (string node))
    ((symbol? node) (symbol->string node))
    ((boolean? node) "")
    ((null? node) "")
    ((pair? node)
     (if (and (symbol? (car node)) (not (pair? (cdr node))) (not (null? (cdr node))))
         (%c99-cst->string (cdr node))
         (string-append (%c99-cst->string (car node))
                        (%c99-cst->string (cdr node)))))
    (else "")))

(define (%c99-string-trim-right-ws str)
  (let loop ((i (- (string-length str) 1)))
    (if (< i 0)
        ""
        (let ((ch (string-ref str i)))
          (if (or (char=? ch #\space)
                  (char=? ch #\tab)
                  (char=? ch #\newline)
                  (char=? ch #\return))
              (loop (- i 1))
              (substring str 0 (+ i 1)))))))

(define *c99-embedded-grammar-text* (cons #f '()))

(define (c99-register-embedded-grammar! txt)
  (set-car! *c99-embedded-grammar-text* txt))

(define (%c99-safe-grammar-path? p)
  (and (string? p)
       (> (string-length p) 0)
       (let ((len (string-length p)))
         (let loop ((i 0))
           (if (< i len)
               (let* ((ch (string-ref p i))
                      (code (char->integer ch)))
                 (cond
                   ((or (= code 0) (< code 32)
                        (char=? ch #\;) (char=? ch #\|) (char=? ch #\&)
                        (char=? ch #\$) (char=? ch #\`) (char=? ch #\<) (char=? ch #\>))
                    #f)
                   ((and (char=? ch #\.)
                         (< (+ i 1) len)
                         (char=? (string-ref p (+ i 1)) #\.)
                         (or (= i 0) (char=? (string-ref p (- i 1)) #\/))
                         (or (= (+ i 2) len) (char=? (string-ref p (+ i 2)) #\/)))
                    #f)
                   (else (loop (+ i 1)))))
               #t)))))

(define (%c99-read-grammar-text)
  (let ((env-path (guard (ex (else #f)) (get-environment-variable "PROTEUS_C99_GRAMMAR"))))
    (cond
      ((and (string? env-path) (> (string-length env-path) 0))
       (if (not (%c99-safe-grammar-path? env-path))
           (error "Unsafe PROTEUS_C99_GRAMMAR path rejected" env-path))
       (if (file-exists? env-path)
           (read-all-file-text env-path)
           (error "PROTEUS_C99_GRAMMAR file not found" env-path)))
      ((string? (car *c99-embedded-grammar-text*))
       (car *c99-embedded-grammar-text*))
      (else
       (let loop ((paths '("src/peg/grammars/c99.peg"
                           "../src/peg/grammars/c99.peg"
                           "../../src/peg/grammars/c99.peg")))
         (if (null? paths)
             (error "Unable to locate src/peg/grammars/c99.peg")
             (if (file-exists? (car paths))
                 (read-all-file-text (car paths))
                 (loop (cdr paths)))))))))

;;; -----------------------------------------------------------------------
;;; 2. C99 Parse Environment (Scope Manager + Typedef Table + Source Span)
;;; -----------------------------------------------------------------------

(define-record-type <c99-parse-env>
  (%make-c99-parse-env scope-mgr file text line-starts)
  c99-parse-env?
  (scope-mgr   c99-parse-env-scope-mgr   c99-parse-env-scope-mgr-set!)
  (file        c99-parse-env-file        c99-parse-env-file-set!)
  (text        c99-parse-env-text        c99-parse-env-text-set!)
  (line-starts c99-parse-env-line-starts c99-parse-env-line-starts-set!))

(define (c99-make-init-scope-manager)
  (let ((mgr (make-scope-manager)))
    (scope-manager-define! mgr '__builtin_va_list 'typedef)
    (scope-manager-define! mgr '__int128_t 'typedef)
    (scope-manager-define! mgr '__uint128_t 'typedef)
    mgr))

(define (make-c99-parse-env . maybe-file)
  (let ((fname (if (pair? maybe-file) (car maybe-file) "<c99-input>")))
    (%make-c99-parse-env (c99-make-init-scope-manager) fname "" #f)))

(define *c99-parse-ht-root* (cons #f '()))
(define *c99-parse-ord-ht* (cons #f '()))
(define *c99-parse-shadow-stack* (cons '() '()))

(define (%c99-parse-sym-hash sym)
  (let* ((s (symbol->string sym))
         (n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (>= i n)
          (bitwise-and h 1023)
          (loop (+ i 1)
                (bitwise-and (+ (* h 33) (char->integer (string-ref s i))) #x3fffffff))))))

(define (%c99-parse-ht-ref ht sym)
  (let ((slot (assq sym (vector-ref ht (%c99-parse-sym-hash sym)))))
    (if slot (cdr slot) #f)))

(define (%c99-parse-ht-set! ht sym val)
  (let* ((idx (%c99-parse-sym-hash sym))
         (bkt (vector-ref ht idx))
         (slot (assq sym bkt)))
    (if slot
        (set-cdr! slot val)
        (vector-set! ht idx (cons (cons sym val) bkt)))))

(define (%c99-parse-ht-ensure! env)
  (let* ((mgr (c99-parse-env-scope-mgr env))
         (root (scope-manager-root mgr)))
    (if (and (car *c99-parse-ord-ht*)
             (eq? (car *c99-parse-ht-root*) root))
        (car *c99-parse-ord-ht*)
        (let ((ht (make-vector 1024 '())))
          (set-car! *c99-parse-ht-root* root)
          (set-car! *c99-parse-ord-ht* ht)
          (set-car! *c99-parse-shadow-stack* '())
          (for-each
           (lambda (b)
             (if (eq? (binding-namespace b) 'ordinary)
                 (%c99-parse-ht-set! ht (binding-source-name b) b)))
           (reverse (scope-node-ns-bindings root)))
          ht))))

(define (%c99-parse-ht-record! env sym b)
  (if (and b (eq? (binding-namespace b) 'ordinary))
      (let* ((ht (%c99-parse-ht-ensure! env))
             (stk (car *c99-parse-shadow-stack*)))
        (if (pair? stk)
            (let ((prev (%c99-parse-ht-ref ht sym)))
              (set-car! stk (cons (cons sym prev) (car stk)))))
        (%c99-parse-ht-set! ht sym b))))

(define (c99-push-scope! env kind)
  (%c99-parse-ht-ensure! env)
  (set-car! *c99-parse-shadow-stack* (cons '() (car *c99-parse-shadow-stack*)))
  (scope-manager-push! (c99-parse-env-scope-mgr env) kind))

(define (c99-pop-scope! env)
  (let ((mgr (c99-parse-env-scope-mgr env)))
    (if (scope-node? (scope-node-parent (scope-manager-current mgr)))
        (let ((stk (car *c99-parse-shadow-stack*)))
          (if (pair? stk)
              (let ((ht (car *c99-parse-ord-ht*)))
                (if ht
                    (for-each (lambda (p) (%c99-parse-ht-set! ht (car p) (cdr p)))
                              (car stk)))
                (set-car! *c99-parse-shadow-stack* (cdr stk))))
          (scope-manager-pop! mgr))
        #f)))

(define (c99-register-typedef! env sym . maybe-span)
  (let* ((mgr (c99-parse-env-scope-mgr env))
         (sp (if (pair? maybe-span) (car maybe-span) #f))
         (b (if sp
                (scope-manager-define! mgr sym 'typedef ':source-span sp)
                (scope-manager-define! mgr sym 'typedef))))
    (%c99-parse-ht-record! env sym b)
    b))

(define (c99-register-var! env sym kind . maybe-span)
  (let* ((mgr (c99-parse-env-scope-mgr env))
         (sp (if (pair? maybe-span) (car maybe-span) #f))
         (b (if sp
                (scope-manager-define! mgr sym kind ':source-span sp)
                (scope-manager-define! mgr sym kind))))
    (%c99-parse-ht-record! env sym b)
    b))

(define (c99-typedef-bound? env sym)
  (let ((b (%c99-parse-ht-ref (%c99-parse-ht-ensure! env) sym)))
    (and b (eq? (binding-kind b) 'typedef))))

(define (c99-lookup-binding env sym . maybe-ns)
  (if (or (null? maybe-ns) (eq? (car maybe-ns) 'ordinary))
      (%c99-parse-ht-ref (%c99-parse-ht-ensure! env) sym)
      (scope-manager-lookup (c99-parse-env-scope-mgr env) sym (car maybe-ns))))

(define (c99-lookup-binding-id env sym . maybe-ns)
  (let ((b (if (pair? maybe-ns)
               (c99-lookup-binding env sym (car maybe-ns))
               (c99-lookup-binding env sym))))
    (if b (binding-id b) #f)))

;;; -----------------------------------------------------------------------
;;; 3. Cached Grammar AST & Standalone PEG Parser
;;; -----------------------------------------------------------------------

(define *c99-peg-grammar-ast* (cons #f '()))
(define *c99-standalone-parser* (cons #f '()))
(define *c99-cached-env-parser* (cons #f '()))

(define (%c99-try-load-grammar-cache txt)
  (let loop ((paths '("build/c99_grammar_ast.sexp" "build/c99_grammar_ast.sexp")))
    (if (null? paths)
        #f
        (let* ((p (car paths))
               (loaded
                (guard (ex (else #f))
                  (if (file-exists? p)
                      (call-with-input-file p
                        (lambda (port) (read port)))
                      #f))))
          (if (and (pair? loaded)
                   (eq? (car loaded) 'c99-grammar-cache)
                   (pair? (cdr loaded))
                   (string? (cadr loaded))
                   (string=? (cadr loaded) txt)
                   (pair? (cddr loaded)))
              (guard (ex (else #f))
                (sexpr->ast (caddr loaded)))
              (loop (cdr paths)))))))

(define (%c99-try-save-grammar-cache txt ast)
  (let ((target (cond
                  ((file-exists? "src/frontends/c99/parser.scm") "build/c99_grammar_ast.sexp")
                  (else #f))))
    (if target
        (guard (ex (else #f))
          (let ((port (open-output-file target)))
            (write (list 'c99-grammar-cache txt (ast->sexpr ast)) port)
            (newline port)
            (close-output-port port))))))

(define (c99-peg-grammar-ast)
  (or (car *c99-peg-grammar-ast*)
      (let* ((txt (%c99-read-grammar-text))
             (cached (%c99-try-load-grammar-cache txt))
             (ast (if cached
                      cached
                      (let ((parsed (optimize-grammar (parse-peg-grammar txt))))
                        (%c99-try-save-grammar-cache txt parsed)
                        parsed))))
        (set-car! *c99-peg-grammar-ast* ast)
        ast)))

(define (c99-peg-parser . maybe-entry)
  (if (pair? maybe-entry)
      (compile-grammar-entry-parser (c99-peg-grammar-ast) (car maybe-entry))
      (or (car *c99-standalone-parser*)
          (let ((p (compile-grammar-entry-parser (c99-peg-grammar-ast) 'translation_unit)))
            (set-car! *c99-standalone-parser* p)
            p))))

;;; -----------------------------------------------------------------------
;;; 4. Source Span Attachment & AST Helpers
;;; -----------------------------------------------------------------------

(define (%c99-build-line-starts text)
  (let ((len (string-length text)))
    (let loop ((i 0) (acc '(0)))
      (if (>= i len)
          (list->vector (reverse acc))
          (if (char=? (string-ref text i) #\newline)
              (loop (+ i 1) (cons (+ i 1) acc))
              (loop (+ i 1) acc))))))

(define (%c99-lookup-line-col line-starts text-len pos)
  (let* ((p (cond ((< pos 0) 0) ((> pos text-len) text-len) (else pos)))
         (n (vector-length line-starts)))
    (if (= n 0)
        '(1 . 1)
        (let loop ((lo 0) (hi (- n 1)))
          (if (>= lo hi)
              (cons (+ lo 1) (+ (- p (vector-ref line-starts lo)) 1))
              (let ((mid (quotient (+ lo hi 1) 2)))
                (if (<= (vector-ref line-starts mid) p)
                    (loop mid hi)
                    (loop lo (- mid 1)))))))))

(define (%c99-make-span-from-pos env ctx start-pos end-pos)
  (let* ((txt (parse-ctx-text ctx))
         (ls (if (and (c99-parse-env-line-starts env)
                      (eq? txt (c99-parse-env-text env)))
                 (c99-parse-env-line-starts env)
                 (let ((built (%c99-build-line-starts txt)))
                   (c99-parse-env-text-set! env txt)
                   (c99-parse-env-line-starts-set! env built)
                   built)))
         (tlen (parse-ctx-length ctx))
         (slc (%c99-lookup-line-col ls tlen start-pos))
         (elc (%c99-lookup-line-col ls tlen (max start-pos end-pos))))
    (make-source-span (c99-parse-env-file env)
                      (car slc) (cdr slc)
                      (car elc) (cdr elc)
                      #f
                      (next-source-span-id!))))

(define (%c99-wrap-span env parser)
  (lambda (ctx pos sk fk)
    (parser ctx pos
            (lambda (val next-pos inner-fk)
              (let ((sp (%c99-make-span-from-pos env ctx pos next-pos)))
                (sk (ast-with-span val sp) next-pos inner-fk)))
            fk)))

;;; Extracts declared identifier symbols from declarator / init-declarator trees
(define (%c99-extract-declarator-names node)
  (let ((raw (ast-strip-span node)))
    (cond
      ((null? raw) '())
      ((boolean? raw) '())
      ((string? raw) '())
      ((symbol? raw) '())
      ((pair? raw)
       (cond
         ((eq? (car raw) 'c-decl-id)
          (list (cadr raw)))
         ((eq? (car raw) 'c-init-decl)
          (%c99-extract-declarator-names (cadr raw)))
         ((eq? (car raw) 'c-attr-decl)
          (%c99-extract-declarator-names (cadr raw)))
         ((eq? (car raw) 'c-fn-declarator)
          (%c99-extract-declarator-names (cadr raw)))
         ((eq? (car raw) 'c-arr-declarator)
          (%c99-extract-declarator-names (cadr raw)))
         ((eq? (car raw) 'c-ptr-declarator)
          (%c99-extract-declarator-names (caddr raw)))
         ((eq? (car raw) 'c-param-list)
          '())
         (else
          (append (%c99-extract-declarator-names (car raw))
                  (%c99-extract-declarator-names (cdr raw))))))
      (else '()))))

;;; Extracts parameter symbols from the outermost function declarator
(define (%c99-extract-fn-param-names decl-node)
  (let ((raw (ast-strip-span decl-node)))
    (cond
      ((not (pair? raw)) '())
      ((eq? (car raw) 'c-fn-declarator)
       (let ((inner (ast-strip-span (cadr raw)))
             (params (caddr raw)))
         (if (and (pair? inner) (eq? (car inner) 'c-decl-id))
             (%c99-collect-param-ids params)
             (let ((sub (%c99-extract-fn-param-names inner)))
               (if (null? sub) (%c99-collect-param-ids params) sub)))))
      ((eq? (car raw) 'c-ptr-declarator)
       (%c99-extract-fn-param-names (caddr raw)))
      (else '()))))

(define (%c99-collect-param-ids node)
  (let ((raw (ast-strip-span node)))
    (cond
      ((not (pair? raw)) '())
      ((eq? (car raw) 'c-param)
       (let ((d (caddr raw)))
         (if d (%c99-extract-declarator-names d) '())))
      (else
       (append (%c99-collect-param-ids (car raw))
               (%c99-collect-param-ids (cdr raw)))))))

(define (%c99-has-typedef-spec? specs-node)
  (let ((raw (ast-strip-span specs-node)))
    (cond
      ((eq? raw 'typedef) #t)
      ((pair? raw)
       (or (%c99-has-typedef-spec? (car raw))
           (%c99-has-typedef-spec? (cdr raw))))
      (else #f))))

(define (%c99-flatten-tag-syms node)
  (let ((raw (ast-strip-span node)))
    (cond
      ((null? raw) '())
      ((boolean? raw) '())
      ((string? raw) '())
      ((symbol? raw) (list raw))
      ((pair? raw)
       (append (%c99-flatten-tag-syms (car raw))
               (%c99-flatten-tag-syms (cdr raw))))
      (else '()))))

(define (%c99-flatten-decl-specs node)
  (let ((raw (ast-strip-span node)))
    (cond
      ((null? raw) '())
      ((boolean? raw) '())
      ((string? raw) '())
      ((symbol? raw) (list raw))
      ((and (pair? raw)
            (memq (car raw) '(c-struct c-union c-enum c-typedef-name c-typeof c-atomic-type c-alignas-type c-alignas-expr c-attr c-reg-decl)))
       (list raw))
      ((pair? raw)
       (append (%c99-flatten-decl-specs (car raw))
               (%c99-flatten-decl-specs (cdr raw))))
      (else '()))))

(define (%c99-list-last xs)
  (if (null? (cdr xs)) (car xs) (%c99-list-last (cdr xs))))

(define (%c99-binop-str->sym s)
  (cond
    ((string=? s ",")  'comma)
    ((string=? s "||") 'lor)
    ((string=? s "&&") 'land)
    ((string=? s "|")  'bit-or)
    ((string=? s "^")  'bit-xor)
    ((string=? s "&")  'bit-and)
    ((string=? s "%")  'rem)
    (else (string->symbol s))))

(define (%c99-assign-str->sym s)
  (cond
    ((string=? s "%=") 'rem=)
    ((string=? s "&=") 'bit-and=)
    ((string=? s "^=") 'bit-xor=)
    ((string=? s "|=") 'bit-or=)
    (else (string->symbol s))))

(define (%c99-unop-str->sym s)
  (cond
    ((string=? s "&") 'addr)
    ((string=? s "*") 'deref)
    ((string=? s "+") 'uplus)
    ((string=? s "-") 'neg)
    ((string=? s "~") 'bit-not)
    ((string=? s "!") 'lnot)
    (else (string->symbol s))))

(define (%c99-split-str-lit-prefix raw)
  (let ((n (string-length raw)))
    (cond
      ((and (>= n 4)
            (char=? (string-ref raw 0) #\u)
            (char=? (string-ref raw 1) #\8)
            (char=? (string-ref raw 2) #\"))
       (cons "u8" (substring raw 3 (- n 1))))
      ((and (>= n 3)
            (memv (string-ref raw 0) '(#\L #\u #\U))
            (char=? (string-ref raw 1) #\"))
       (cons (string (string-ref raw 0)) (substring raw 2 (- n 1))))
      ((and (>= n 2) (char=? (string-ref raw 0) #\"))
       (cons "" (substring raw 1 (- n 1))))
      (else (cons "" raw)))))

(define (%c99-combine-str-prefixes p1 p2 sp)
  (cond
    ((string=? p1 "") p2)
    ((string=? p2 "") p1)
    ((string=? p1 p2) p1)
    (else
     (let* ((use-sp (or sp (make-source-span "<c99-parser>" 1 1 1 1 #f (next-source-span-id!))))
            (diag (make-diagnostic 'error "C99-LEX-003" use-sp
                                   (string-append "Incompatible string literal prefixes: " p1 "\"\" and " p2 "\"\""))))
       (report-diagnostic diag)
       (raise (list 'c99-lex-error "C99-LEX-003" "Incompatible string literal prefixes" use-sp))))))

(define (%c99-merge-c-str-literals items env ctx pos end-pos)
  (if (and (pair? items) (null? (cdr items)))
      (caar items)
      (let* ((sp (%c99-make-span-from-pos env ctx pos end-pos))
             (pref-box (cons "" '()))
             (parts
              (map (lambda (it)
                     (let* ((snode (ast-strip-span (car it)))
                            (raw (cadr snode))
                            (pair (%c99-split-str-lit-prefix raw))
                            (pf (car pair))
                            (body (cdr pair)))
                       (set-car! pref-box (%c99-combine-str-prefixes (car pref-box) pf (or (ast-source-span (car it)) sp)))
                       body))
                   items))
             (joined (string-append (car pref-box) "\"" (apply string-append parts) "\"")))
        (ast-with-span (list 'c-str joined) sp))))

(define (%c99-concat-c-str-cst node)
  (let ((acc (cons '() '()))
        (pref-box (cons "" '())))
    (let walk ((n node))
      (let ((raw (ast-strip-span n)))
        (cond
          ((and (pair? raw) (eq? (car raw) 'c-str) (pair? (cdr raw)) (string? (cadr raw)))
           (let* ((pair (%c99-split-str-lit-prefix (cadr raw)))
                  (pf (car pair))
                  (inner (cdr pair)))
             (set-car! pref-box (%c99-combine-str-prefixes (car pref-box) pf (ast-source-span n)))
             (set-car! acc (cons inner (car acc)))))
          ((pair? raw)
           (walk (car raw))
           (walk (cdr raw))))))
    (string-append (car pref-box) "\"" (apply string-append (reverse (car acc))) "\"")))

(define (%c99-unquote-simple-c-str s)
  (let* ((n (string-length s))
         (body (if (and (>= n 2) (char=? (string-ref s 0) #\") (char=? (string-ref s (- n 1)) #\"))
                   (substring s 1 (- n 1))
                   s))
         (bn (string-length body)))
    (let loop ((i 0) (chars '()))
      (if (>= i bn)
          (list->string (reverse chars))
          (let ((ch (string-ref body i)))
            (if (and (char=? ch #\\) (< (+ i 1) bn))
                (let ((nx (string-ref body (+ i 1))))
                  (case nx
                    ((#\n) (loop (+ i 2) (cons #\newline chars)))
                    ((#\t) (loop (+ i 2) (cons #\tab chars)))
                    ((#\r) (loop (+ i 2) (cons (integer->char 13) chars)))
                    ((#\\) (loop (+ i 2) (cons #\\ chars)))
                    ((#\") (loop (+ i 2) (cons #\" chars)))
                    (else (loop (+ i 2) (cons nx chars)))))
                (loop (+ i 1) (cons ch chars))))))))

(define (%c99-strip-attr-underscores sym)
  (let* ((s (symbol->string sym))
         (n (string-length s)))
    (if (and (>= n 5)
             (char=? (string-ref s 0) #\_) (char=? (string-ref s 1) #\_)
             (char=? (string-ref s (- n 2)) #\_) (char=? (string-ref s (- n 1)) #\_))
        (string->symbol (substring s 2 (- n 2)))
        sym)))

(define (%c99-collect-attr-tokens node)
  (let ((acc (cons '() '())))
    (let walk ((n node))
      (let ((raw (ast-strip-span n)))
        (cond
          ((null? raw) #f)
          ((boolean? raw) #f)
          ((symbol? raw)
           (set-car! acc (cons (%c99-strip-attr-underscores raw) (car acc))))
          ((and (pair? raw) (eq? (car raw) 'c-str) (pair? (cdr raw)) (string? (cadr raw)))
           (set-car! acc (cons (%c99-unquote-simple-c-str (cadr raw)) (car acc))))
          ((and (pair? raw) (eq? (car raw) 'c-const) (pair? (cdr raw)) (string? (cadr raw)))
           (set-car! acc (cons (cadr raw) (car acc))))
          ((and (string? raw)
                (let ((tr (%c99-string-trim-right-ws raw)))
                  (member tr '("+" "-" "*" "/" "<<" ">>" "|" "&"))))
           (set-car! acc (cons (string->symbol (%c99-string-trim-right-ws raw)) (car acc))))
          ((pair? raw)
           (walk (car raw))
           (walk (cdr raw))))))
    (reverse (car acc))))

(define (%c99-fold-binop-cst res env ctx pos end-pos)
  (let ((lhs (cdr (car res)))
        (rest (cdr (cadr res))))
    (if (null? rest)
        lhs
        (let loop ((items rest) (acc lhs))
          (if (null? items)
              acc
              (let* ((item (car items))
                     (op-str (%c99-string-trim-right-ws (%c99-cst->string (car item))))
                     (op-sym (%c99-binop-str->sym op-str))
                     (rhs (%c99-list-last item))
                     (sp (%c99-make-span-from-pos env ctx pos end-pos)))
                (loop (cdr items)
                      (ast-with-span (list 'c-binop op-sym acc rhs) sp))))))))

;;; -----------------------------------------------------------------------
;;; 4b. Fast Direct C99 Lexical Scanners (Shared by Parser & Lexer)
;;; -----------------------------------------------------------------------

(define *c99-keyword-symbols*
  '(auto break case char const continue default do double else enum extern
    float for goto if inline int long register restrict return short signed
    sizeof static struct switch typedef union unsigned void volatile while
    _Bool _Atomic _Complex _Imaginary _Alignof __alignof__ __alignof
    _Alignas _Noreturn _Static_assert _Generic _Thread_local __thread
    __builtin_offsetof __builtin_va_arg __builtin_types_compatible_p))

(define (%c-ident-start-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 97) (<= c 122))
        (and (>= c 65) (<= c 90))
        (= c 95)
        (= c 36))))

(define (%c-ident-cont-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 97) (<= c 122))
        (and (>= c 65) (<= c 90))
        (and (>= c 48) (<= c 57))
        (= c 95)
        (= c 36))))

(define (%c-dec-digit-char? ch)
  (let ((c (char->integer ch)))
    (and (>= c 48) (<= c 57))))

(define (%c-oct-digit-char? ch)
  (let ((c (char->integer ch)))
    (and (>= c 48) (<= c 55))))

(define (%c-hex-digit-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 48) (<= c 57))
        (and (>= c 97) (<= c 102))
        (and (>= c 65) (<= c 70)))))

(define (%c-ws-char? ch)
  (let ((c (char->integer ch)))
    (or (= c 32) (= c 9) (= c 13) (= c 10))))

(define (%c-scan-ws-end text len pos)
  (let loop ((p pos))
    (if (>= p len)
        p
        (let ((ch (string-ref text p)))
          (cond
            ((%c-ws-char? ch)
             (loop (+ p 1)))
            ((or (char=? ch #\#)
                 (and (char=? ch #\/)
                      (< (+ p 1) len)
                      (char=? (string-ref text (+ p 1)) #\/)))
             (let skip-eol ((q (+ p (if (char=? ch #\#) 1 2))))
               (if (>= q len)
                   q
                   (let ((c2 (string-ref text q)))
                     (if (or (char=? c2 #\newline) (char=? c2 #\return))
                         (loop q)
                         (skip-eol (+ q 1)))))))
            ((and (char=? ch #\/)
                  (< (+ p 1) len)
                  (char=? (string-ref text (+ p 1)) #\*))
             (let skip-bc ((q (+ p 2)))
               (cond
                 ((>= (+ q 1) len) p)
                 ((and (char=? (string-ref text q) #\*)
                       (char=? (string-ref text (+ q 1)) #\/))
                  (loop (+ q 2)))
                 (else (skip-bc (+ q 1))))))
            (else p))))))

(define (%c-char-prefix-len text len pos)
  (if (>= pos len)
      #f
      (let ((c (string-ref text pos)))
        (cond
          ((char=? c #\') 0)
          ((and (< (+ pos 1) len)
                (memv c '(#\L #\u #\U))
                (char=? (string-ref text (+ pos 1)) #\'))
           1)
          (else #f)))))

(define (%c-string-prefix-len text len pos)
  (if (>= pos len)
      #f
      (let ((c (string-ref text pos)))
        (cond
          ((char=? c #\") 0)
          ((and (< (+ pos 2) len)
                (char=? c #\u)
                (char=? (string-ref text (+ pos 1)) #\8)
                (char=? (string-ref text (+ pos 2)) #\"))
           2)
          ((and (< (+ pos 1) len)
                (memv c '(#\L #\u #\U))
                (char=? (string-ref text (+ pos 1)) #\"))
           1)
          (else #f)))))

(define (%c-scan-char-lit-end text len pos)
  (let ((plen (%c-char-prefix-len text len pos)))
    (if (not plen)
        #f
        (let ((q0 (+ pos plen)))
          (let loop ((p (+ q0 1)) (count 0))
            (if (>= p len)
                #f
                (let ((ch (string-ref text p)))
                  (cond
                    ((char=? ch #\')
                     (if (> count 0) (+ p 1) #f))
                    ((char=? ch #\\)
                     (if (< (+ p 1) len)
                         (loop (+ p 2) (+ count 1))
                         #f))
                    ((or (char=? ch #\newline) (char=? ch #\return))
                     #f)
                    (else
                     (loop (+ p 1) (+ count 1)))))))))))

(define (%c-scan-string-lit-end text len pos)
  (let ((plen (%c-string-prefix-len text len pos)))
    (if (not plen)
        #f
        (let ((q0 (+ pos plen)))
          (let loop ((p (+ q0 1)))
            (if (>= p len)
                #f
                (let ((ch (string-ref text p)))
                  (cond
                    ((char=? ch #\")
                     (+ p 1))
                    ((char=? ch #\\)
                     (if (< (+ p 1) len)
                         (loop (+ p 2))
                         #f))
                    ((or (char=? ch #\newline) (char=? ch #\return))
                     #f)
                    (else
                     (loop (+ p 1)))))))))))

(define (%c-scan-ident-end text len pos)
  (if (and (< pos len) (%c-ident-start-char? (string-ref text pos)))
      (let loop ((p (+ pos 1)))
        (if (and (< p len) (%c-ident-cont-char? (string-ref text p)))
            (loop (+ p 1))
            p))
      #f))

(define (%c-scan-dec-digits-end text len pos)
  (let loop ((p pos))
    (if (and (< p len) (%c-dec-digit-char? (string-ref text p)))
        (loop (+ p 1))
        p)))

(define (%c-scan-oct-digits-end text len pos)
  (let loop ((p pos))
    (if (and (< p len) (%c-oct-digit-char? (string-ref text p)))
        (loop (+ p 1))
        p)))

(define (%c-scan-hex-digits-end text len pos)
  (let loop ((p pos))
    (if (and (< p len) (%c-hex-digit-char? (string-ref text p)))
        (loop (+ p 1))
        p)))

(define (%c-scan-exponent-end text len pos ch-lo ch-hi)
  (if (and (< pos len)
           (let ((ch (string-ref text pos)))
             (or (char=? ch ch-lo) (char=? ch ch-hi))))
      (let* ((p1 (+ pos 1))
             (p2 (if (and (< p1 len)
                          (let ((s (string-ref text p1)))
                            (or (char=? s #\+) (char=? s #\-))))
                     (+ p1 1)
                     p1))
             (p3 (%c-scan-dec-digits-end text len p2)))
        (if (> p3 p2) p3 #f))
      #f))

(define (%c-scan-float-suffix-guard text len pos)
  (let* ((is-fl? (lambda (c) (or (char=? c #\f) (char=? c #\F)
                                 (char=? c #\l) (char=? c #\L))))
         (is-ij? (lambda (c) (or (char=? c #\i) (char=? c #\I)
                                 (char=? c #\j) (char=? c #\J))))
         (p1 (if (< pos len)
                 (let ((ch (string-ref text pos)))
                   (cond
                     ((is-fl? ch)
                      (let ((pn (+ pos 1)))
                        (if (and (< pn len) (is-ij? (string-ref text pn)))
                            (+ pn 1)
                            pn)))
                     ((is-ij? ch)
                      (let ((pn (+ pos 1)))
                        (if (and (< pn len) (is-fl? (string-ref text pn)))
                            (+ pn 1)
                            pn)))
                     (else pos)))
                 pos)))
    (if (and (< p1 len) (%c-ident-cont-char? (string-ref text p1)))
        #f
        p1)))

(define (%c-scan-float-end text len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref text pos)))
        (cond
          ;; Hex float: 0x / 0X ...
          ((and (char=? c0 #\0)
                (< (+ pos 2) len)
                (let ((c1 (string-ref text (+ pos 1))))
                  (or (char=? c1 #\x) (char=? c1 #\X))))
           (let* ((q1 (%c-scan-hex-digits-end text len (+ pos 2)))
                  (n-pre (- q1 (+ pos 2))))
             (if (and (< q1 len) (char=? (string-ref text q1) #\.))
                 (let* ((q2 (%c-scan-hex-digits-end text len (+ q1 1)))
                        (n-post (- q2 (+ q1 1))))
                   (if (or (> n-pre 0) (> n-post 0))
                       (let ((exp-end (%c-scan-exponent-end text len q2 #\p #\P)))
                         (and exp-end (%c-scan-float-suffix-guard text len exp-end)))
                       #f))
                 (if (> n-pre 0)
                     (let ((exp-end (%c-scan-exponent-end text len q1 #\p #\P)))
                       (and exp-end (%c-scan-float-suffix-guard text len exp-end)))
                     #f))))
          ;; Decimal float: [0-9]* '.' [0-9]+ ... | [0-9]+ '.' ... | [0-9]+ dec_exp ...
          ((or (%c-dec-digit-char? c0) (char=? c0 #\.))
           (let* ((d1 (%c-scan-dec-digits-end text len pos))
                  (n-int (- d1 pos)))
             (if (and (< d1 len) (char=? (string-ref text d1) #\.))
                 (let* ((d2 (%c-scan-dec-digits-end text len (+ d1 1)))
                        (n-frac (- d2 (+ d1 1))))
                   (if (or (> n-int 0) (> n-frac 0))
                       (let* ((exp-end (%c-scan-exponent-end text len d2 #\e #\E))
                              (tail-start (or exp-end d2)))
                         (%c-scan-float-suffix-guard text len tail-start))
                       #f))
                 (if (> n-int 0)
                     (let ((exp-end (%c-scan-exponent-end text len d1 #\e #\E)))
                       (and exp-end (%c-scan-float-suffix-guard text len exp-end)))
                     #f))))
          (else #f)))))

(define (%c-scan-l-suffix text len pos)
  (if (< pos len)
      (let ((c0 (string-ref text pos)))
        (cond
          ((or (char=? c0 #\l) (char=? c0 #\L))
           (if (and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) c0))
               (+ pos 2)
               (+ pos 1)))
          (else pos)))
      pos))

(define (%c-scan-int-suffix-guard text len pos)
  (let ((after
         (if (< pos len)
             (let ((c0 (string-ref text pos)))
               (cond
                 ((or (char=? c0 #\u) (char=? c0 #\U))
                  (%c-scan-l-suffix text len (+ pos 1)))
                 ((or (char=? c0 #\l) (char=? c0 #\L))
                  (let ((p1 (%c-scan-l-suffix text len pos)))
                    (if (and (< p1 len)
                             (let ((cu (string-ref text p1)))
                               (or (char=? cu #\u) (char=? cu #\U))))
                        (+ p1 1)
                        p1)))
                 (else pos)))
             pos)))
    (if (and (< after len) (%c-ident-cont-char? (string-ref text after)))
        #f
        after)))

(define (%c-scan-int-end text len pos)
  (if (not (and (< pos len) (%c-dec-digit-char? (string-ref text pos))))
      #f
      (let ((c0 (string-ref text pos)))
        (cond
          ((char=? c0 #\0)
           (if (and (< (+ pos 1) len)
                    (let ((c1 (string-ref text (+ pos 1))))
                      (or (char=? c1 #\x) (char=? c1 #\X))))
               (let ((qh (%c-scan-hex-digits-end text len (+ pos 2))))
                 (if (> qh (+ pos 2))
                     (%c-scan-int-suffix-guard text len qh)
                     (%c-scan-int-suffix-guard text len (+ pos 1))))
               (%c-scan-int-suffix-guard text len (%c-scan-oct-digits-end text len (+ pos 1)))))
          (else
           (%c-scan-int-suffix-guard text len (%c-scan-dec-digits-end text len (+ pos 1))))))))

(define (%c-scan-punct-end text len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref text pos))
            (c1 (if (< (+ pos 1) len) (string-ref text (+ pos 1)) #f))
            (c2 (if (< (+ pos 2) len) (string-ref text (+ pos 2)) #f)))
        (cond
          ;; 3-char punctuators: <<= >>= ...
          ((and c2
                (or (and (char=? c0 #\<) (char=? c1 #\<) (char=? c2 #\=))
                    (and (char=? c0 #\>) (char=? c1 #\>) (char=? c2 #\=))
                    (and (char=? c0 #\.) (char=? c1 #\.) (char=? c2 #\.))))
           (+ pos 3))
          ;; 2-char punctuators
          ((and c1
                (or (and (char=? c0 #\-) (or (char=? c1 #\>) (char=? c1 #\-) (char=? c1 #\=)))
                    (and (char=? c0 #\+) (or (char=? c1 #\+) (char=? c1 #\=)))
                    (and (char=? c0 #\<) (or (char=? c1 #\<) (char=? c1 #\=) (char=? c1 #\:) (char=? c1 #\%)))
                    (and (char=? c0 #\>) (or (char=? c1 #\>) (char=? c1 #\=)))
                    (and (char=? c0 #\=) (char=? c1 #\=))
                    (and (char=? c0 #\!) (char=? c1 #\=))
                    (and (char=? c0 #\&) (or (char=? c1 #\&) (char=? c1 #\=)))
                    (and (char=? c0 #\|) (or (char=? c1 #\|) (char=? c1 #\=)))
                    (and (char=? c0 #\*) (char=? c1 #\=))
                    (and (char=? c0 #\/) (char=? c1 #\=))
                    (and (char=? c0 #\%) (or (char=? c1 #\=) (char=? c1 #\>) (char=? c1 #\:)))
                    (and (char=? c0 #\^) (char=? c1 #\=))
                    (and (char=? c0 #\#) (char=? c1 #\#))
                    (and (char=? c0 #\:) (char=? c1 #\>))))
           (+ pos 2))
          ;; 1-char punctuators: [ ] ( ) { } . & * + - ~ ! / % < > ^ | ? : ; = , #
          ((case c0
             ((#\[ #\] #\( #\) #\{ #\} #\. #\& #\* #\+ #\- #\~ #\! #\/ #\% #\< #\> #\^ #\| #\? #\: #\; #\= #\, #\#)
              #t)
             (else #f))
           (+ pos 1))
          (else #f)))))

(define (%c-scan-raw-token-into! text len pos hit-pair)
  (let ((ch-end (%c-scan-char-lit-end text len pos)))
    (if ch-end
        (begin (set-car! hit-pair 'ch) (set-cdr! hit-pair ch-end) #t)
        (let ((str-end (%c-scan-string-lit-end text len pos)))
          (if str-end
              (begin (set-car! hit-pair 'str) (set-cdr! hit-pair str-end) #t)
              (let ((id-end (%c-scan-ident-end text len pos)))
                (if id-end
                    (let ((sym (string->symbol (substring text pos id-end))))
                      (set-car! hit-pair (if (memq sym *c99-keyword-symbols*) 'kw 'id))
                      (set-cdr! hit-pair id-end)
                      #t)
                    (let ((flt-end (%c-scan-float-end text len pos)))
                      (if flt-end
                          (begin (set-car! hit-pair 'flt) (set-cdr! hit-pair flt-end) #t)
                          (let ((int-end (%c-scan-int-end text len pos)))
                            (if int-end
                                (begin (set-car! hit-pair 'int) (set-cdr! hit-pair int-end) #t)
                                (let ((pun-end (%c-scan-punct-end text len pos)))
                                  (if pun-end
                                      (begin (set-car! hit-pair 'punct) (set-cdr! hit-pair pun-end) #t)
                                      #f)))))))))))))

(define (%c-scan-raw-token text len pos)
  (let ((hp (cons #f 0)))
    (if (%c-scan-raw-token-into! text len pos hp) hp #f)))

(define (%c99-scan-binop text len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref text pos))
            (c1 (if (< (+ pos 1) len) (string-ref text (+ pos 1)) #f))
            (c2 (if (< (+ pos 2) len) (string-ref text (+ pos 2)) #f)))
        (cond
          ;; prec 1: ||
          ((and (char=? c0 #\|) c1 (char=? c1 #\|))
           (list 'lor 1 (+ pos 2)))
          ;; prec 2: &&
          ((and (char=? c0 #\&) c1 (char=? c1 #\&))
           (list 'land 2 (+ pos 2)))
          ;; prec 3: | !('|' | '=')
          ((and (char=? c0 #\|) (not (and c1 (or (char=? c1 #\|) (char=? c1 #\=)))))
           (list 'bit-or 3 (+ pos 1)))
          ;; prec 4: ^ !'='
          ((and (char=? c0 #\^) (not (and c1 (char=? c1 #\=))))
           (list 'bit-xor 4 (+ pos 1)))
          ;; prec 5: & !('&' | '=')
          ((and (char=? c0 #\&) (not (and c1 (or (char=? c1 #\&) (char=? c1 #\=)))))
           (list 'bit-and 5 (+ pos 1)))
          ;; prec 6: == | !=
          ((and (char=? c0 #\=) c1 (char=? c1 #\=))
           (list '== 6 (+ pos 2)))
          ((and (char=? c0 #\!) c1 (char=? c1 #\=))
           (list '!= 6 (+ pos 2)))
          ;; prec 7: <= | >= | < !('<' | '=') | > !('>' | '=')
          ((and (char=? c0 #\<) c1 (char=? c1 #\=))
           (list '<= 7 (+ pos 2)))
          ((and (char=? c0 #\>) c1 (char=? c1 #\=))
           (list '>= 7 (+ pos 2)))
          ((and (char=? c0 #\<) (not (and c1 (or (char=? c1 #\<) (char=? c1 #\=)))))
           (list '< 7 (+ pos 1)))
          ((and (char=? c0 #\>) (not (and c1 (or (char=? c1 #\>) (char=? c1 #\=)))))
           (list '> 7 (+ pos 1)))
          ;; prec 8: << !'=' | >> !'='
          ((and (char=? c0 #\<) c1 (char=? c1 #\<) (not (and c2 (char=? c2 #\=))))
           (list '<< 8 (+ pos 2)))
          ((and (char=? c0 #\>) c1 (char=? c1 #\>) (not (and c2 (char=? c2 #\=))))
           (list '>> 8 (+ pos 2)))
          ;; prec 9: + !('+' | '=') | - !('-' | '=' | '>')
          ((and (char=? c0 #\+) (not (and c1 (or (char=? c1 #\+) (char=? c1 #\=)))))
           (list '+ 9 (+ pos 1)))
          ((and (char=? c0 #\-) (not (and c1 (or (char=? c1 #\-) (char=? c1 #\=) (char=? c1 #\>)))))
           (list '- 9 (+ pos 1)))
          ;; prec 10: * !'=' | / !('=' | '/' | '*') | % !'='
          ((and (char=? c0 #\*) (not (and c1 (char=? c1 #\=))))
           (list '* 10 (+ pos 1)))
          ((and (char=? c0 #\/) (not (and c1 (or (char=? c1 #\=) (char=? c1 #\/) (char=? c1 #\*)))))
           (list '/ 10 (+ pos 1)))
          ((and (char=? c0 #\%) (not (and c1 (char=? c1 #\=))))
           (list 'rem 10 (+ pos 1)))
          (else #f)))))

(define (%c99-make-pratt-binop-parser env lookup-cell base-min-prec)
  (let ((cast-cell (lookup-cell 'cast_expr)))
    (letrec ((parse-prec
              (lambda (ctx start-pos min-prec sk fk)
                ((car cast-cell) ctx start-pos
                 (lambda (lhs next-pos lhs-fk)
                   (let ((txt (parse-ctx-text ctx))
                         (len (parse-ctx-length ctx)))
                     (let climb ((acc lhs) (cur-pos next-pos) (cur-fk lhs-fk))
                       (let ((hit (%c99-scan-binop txt len cur-pos)))
                         (if (and hit (>= (cadr hit) min-prec))
                             (let* ((op-sym (car hit))
                                    (prec   (cadr hit))
                                    (op-end (caddr hit))
                                    (rhs-pos (%c-scan-ws-end txt len op-end)))
                               (parse-prec ctx rhs-pos (+ prec 1)
                                           (lambda (rhs rhs-end rhs-fk)
                                             (let ((sp (%c99-make-span-from-pos env ctx start-pos rhs-end)))
                                               (climb (ast-with-span (list 'c-binop op-sym acc rhs) sp)
                                                      rhs-end
                                                      rhs-fk)))
                                           (lambda ()
                                             (sk acc cur-pos cur-fk))))
                             (sk acc cur-pos cur-fk))))))
                 fk))))
      (lambda (ctx pos sk fk)
        (parse-prec ctx pos base-min-prec sk fk)))))

;;; -----------------------------------------------------------------------
;;; 5. Direct-Style C99 Hooks & AST Decorators (Issue #949 — Zero CPS)
;;; -----------------------------------------------------------------------

(define (%c99ds-ret ctx end-pos val)
  (parse-ctx-res-val-set! ctx val)
  end-pos)

(define (%c99ds-ret-span env ctx start-pos end-pos val)
  (let ((sp (%c99-make-span-from-pos env ctx start-pos end-pos)))
    (parse-ctx-res-val-set! ctx (ast-with-span val sp))
    end-pos))

;;; Direct-Style fast lexical leaf scanners: (ctx env pos) -> next-pos | #f

(define (c99ds-leaf-ws ctx env pos)
  (let ((np (%c-scan-ws-end (parse-ctx-text ctx) (parse-ctx-length ctx) pos)))
    (%c99ds-ret ctx np "")))

(define (c99ds-leaf-ident-cont ctx env pos)
  (let ((txt (parse-ctx-text ctx))
        (len (parse-ctx-length ctx)))
    (if (and (< pos len) (%c-ident-cont-char? (string-ref txt pos)))
        (%c99ds-ret ctx (+ pos 1) (string (string-ref txt pos)))
        #f)))

(define (c99ds-leaf-keyword ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (end (%c-scan-ident-end txt len pos)))
    (if (and end (memq (string->symbol (substring txt pos end)) *c99-keyword-symbols*))
        (%c99ds-ret ctx end (substring txt pos end))
        #f)))

(define (c99ds-leaf-identifier ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (end (%c-scan-ident-end txt len pos)))
    (if end
        (let ((sym (string->symbol (substring txt pos end))))
          (if (memq sym *c99-keyword-symbols*)
              (begin
                (parse-ctx-update-max-pos! ctx pos "identifier")
                #f)
              (%c99ds-ret ctx end sym)))
        (begin
          (parse-ctx-update-max-pos! ctx pos "identifier")
          #f))))

(define (c99ds-leaf-constant ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (end (or (%c-scan-float-end txt len pos)
                  (%c-scan-int-end txt len pos)
                  (%c-scan-char-lit-end txt len pos))))
    (if end
        (%c99ds-ret-span env ctx pos end (list 'c-const (substring txt pos end)))
        (begin
          (parse-ctx-update-max-pos! ctx pos "constant")
          #f))))

(define (c99ds-leaf-string-literal ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (end (%c-scan-string-lit-end txt len pos)))
    (if end
        (%c99ds-ret-span env ctx pos end (list 'c-str (substring txt pos end)))
        (begin
          (parse-ctx-update-max-pos! ctx pos "string_literal")
          #f))))

;;; Direct-Style 10-level Pratt Precedence Climber (zero closures, zero local set!)

(define (c99ds-pratt-binop ctx env start-pos min-prec)
  (let ((first-pos (c99ds-cast_expr ctx env start-pos)))
    (if (not first-pos)
        #f
        (let ((txt (parse-ctx-text ctx))
              (len (parse-ctx-length ctx)))
          (let climb ((acc (parse-ctx-res-val ctx)) (cur-pos first-pos))
            (let ((hit (%c99-scan-binop txt len cur-pos)))
              (if (and hit (>= (cadr hit) min-prec))
                  (let* ((op-sym (car hit))
                         (prec   (cadr hit))
                         (op-end (caddr hit))
                         (rhs-pos (%c-scan-ws-end txt len op-end))
                         (rhs-end (c99ds-pratt-binop ctx env rhs-pos (+ prec 1))))
                    (if rhs-end
                        (let ((sp (%c99-make-span-from-pos env ctx start-pos rhs-end)))
                          (climb (ast-with-span (list 'c-binop op-sym acc (parse-ctx-res-val ctx)) sp)
                                 rhs-end))
                        (%c99ds-ret ctx cur-pos acc)))
                  (%c99ds-ret ctx cur-pos acc))))))))

(define (%c99ds-scan-assign-op txt len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref txt pos))
            (c1 (if (< (+ pos 1) len) (string-ref txt (+ pos 1)) #f))
            (c2 (if (< (+ pos 2) len) (string-ref txt (+ pos 2)) #f)))
        (cond
          ((and (char=? c0 #\=) (not (and c1 (char=? c1 #\=))))
           (cons '= (+ pos 1)))
          ((and c1 (char=? c1 #\=))
           (cond
             ((char=? c0 #\*) (cons '*= (+ pos 2)))
             ((char=? c0 #\/) (cons '/= (+ pos 2)))
             ((char=? c0 #\%) (cons 'rem= (+ pos 2)))
             ((char=? c0 #\+) (cons '+= (+ pos 2)))
             ((char=? c0 #\-) (cons '-= (+ pos 2)))
             ((char=? c0 #\&) (cons 'bit-and= (+ pos 2)))
             ((char=? c0 #\^) (cons 'bit-xor= (+ pos 2)))
             ((char=? c0 #\|) (cons 'bit-or= (+ pos 2)))
             (else #f)))
          ((and c1 c2 (char=? c2 #\=))
           (cond
             ((and (char=? c0 #\<) (char=? c1 #\<)) (cons '<<= (+ pos 3)))
             ((and (char=? c0 #\>) (char=? c1 #\>)) (cons '>>= (+ pos 3)))
             (else #f)))
          (else #f)))))

(define (c99ds-override-conditional-expr ctx env pos)
  (let ((cpos (c99ds-pratt-binop ctx env pos 1)))
    (if (not cpos)
        #f
        (let* ((cond-val (parse-ctx-res-val ctx))
               (txt (parse-ctx-text ctx))
               (len (parse-ctx-length ctx)))
          (if (and (< cpos len) (char=? (string-ref txt cpos) #\?))
              (let* ((p1 (%c-scan-ws-end txt len (+ cpos 1)))
                     (p2 (c99ds-override-expr ctx env p1)))
                (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\:))
                    (let* ((then-val (parse-ctx-res-val ctx))
                           (p3 (%c-scan-ws-end txt len (+ p2 1)))
                           (p4 (c99ds-override-conditional-expr ctx env p3)))
                      (if p4
                          (%c99ds-ret-span env ctx pos p4
                                           (list 'c-ternary cond-val then-val (parse-ctx-res-val ctx)))
                          #f))
                    #f))
              (%c99ds-ret ctx cpos cond-val))))))

(define (c99ds-override-assignment-expr ctx env pos)
  (let ((lpos (c99ds-override-conditional-expr ctx env pos)))
    (if (not lpos)
        #f
        (let* ((lhs-val (parse-ctx-res-val ctx))
               (txt (parse-ctx-text ctx))
               (len (parse-ctx-length ctx))
               (op-hit (%c99ds-scan-assign-op txt len lpos)))
          (if op-hit
              (let* ((rhs-start (%c-scan-ws-end txt len (cdr op-hit)))
                     (rpos (c99ds-override-assignment-expr ctx env rhs-start)))
                (if rpos
                    (%c99ds-ret-span env ctx pos rpos
                                     (list 'c-assign (car op-hit) lhs-val (parse-ctx-res-val ctx)))
                    #f))
              (%c99ds-ret ctx lpos lhs-val))))))

(define (c99ds-override-expr ctx env pos)
  (let ((first-pos (c99ds-override-assignment-expr ctx env pos)))
    (if (not first-pos)
        #f
        (let ((txt (parse-ctx-text ctx))
              (len (parse-ctx-length ctx)))
          (let loop ((acc (parse-ctx-res-val ctx)) (cur first-pos))
            (if (and (< cur len) (char=? (string-ref txt cur) #\,))
                (let* ((p1 (%c-scan-ws-end txt len (+ cur 1)))
                       (p2 (c99ds-override-assignment-expr ctx env p1)))
                  (if p2
                      (loop (ast-with-span (list 'c-binop 'comma acc (parse-ctx-res-val ctx))
                                           (%c99-make-span-from-pos env ctx pos p2))
                            p2)
                      (%c99ds-ret ctx cur acc)))
                (%c99ds-ret ctx cur acc)))))))

(define *c99ds-simple-builtin-types*
  '(void char short int long float double))

(define *c99ds-decl-start-keywords*
  '(typedef extern static _Thread_local __thread auto register
    inline __inline __inline__ _Noreturn
    _Alignas _Static_assert
    void char short int long float double signed unsigned
    _Bool _Complex _Imaginary _Atomic
    struct union enum
    const volatile restrict __restrict __restrict__
    typeof __typeof __typeof__
    __attribute__ __attribute __extension__
    __signed __signed__ __const __const__ __volatile __volatile__))

(define (c99ds-override-abstract-declarator ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (>= pos len)
        #f
        (let ((c (string-ref txt pos)))
          (cond
            ((char=? c #\*)
             (let ((p1 (c99ds-pointer ctx env pos)))
               (if (not p1)
                   #f
                   (let ((ptrs (parse-ctx-res-val ctx)))
                     (if (and (< p1 len)
                              (let ((c2 (string-ref txt p1)))
                                (or (char=? c2 #\[) (char=? c2 #\())))
                         (let ((p2 (c99ds-direct_abstract_declarator ctx env p1)))
                           (if p2
                               (%c99ds-ret ctx p2 (list 'c-ptr-declarator ptrs (parse-ctx-res-val ctx)))
                               (%c99ds-ret ctx p1 (list 'c-ptr-declarator ptrs #f))))
                         (%c99ds-ret ctx p1 (list 'c-ptr-declarator ptrs #f)))))))
            ((or (char=? c #\[) (char=? c #\())
             (c99ds-direct_abstract_declarator ctx env pos))
            (else #f))))))

(define (%c99ds-make-empty-ptr-quals n)
  (let loop ((k n) (acc '()))
    (if (<= k 0) acc (loop (- k 1) (cons '() acc)))))

(define (c99ds-override-type-name ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (id-end (%c-scan-ident-end txt len pos))
         (fast-hit
          (if (not id-end)
              #f
              (let* ((sym (string->symbol (substring txt pos id-end)))
                     (is-bi? (memq sym *c99ds-simple-builtin-types*))
                     (is-td? (and (not is-bi?)
                                  (not (memq sym *c99-keyword-symbols*))
                                  (c99-typedef-bound? env sym))))
                (if (not (or is-bi? is-td?))
                    #f
                    (let sloop ((p (%c-scan-ws-end txt len id-end)) (stars 0))
                      (cond
                        ((and (< p len) (char=? (string-ref txt p) #\*))
                         (let ((pn (%c-scan-ws-end txt len (+ p 1))))
                           (sloop pn (+ stars 1))))
                        ((and (< p len)
                              (let ((nc (string-ref txt p)))
                                (or (char=? nc #\)) (char=? nc #\,))))
                         (let* ((specs (list (if is-td?
                                                 (list 'c-typedef-name sym (c99-lookup-binding-id env sym))
                                                 sym)))
                                (abs-d (if (> stars 0)
                                           (list 'c-ptr-declarator (%c99ds-make-empty-ptr-quals stars) #f)
                                           #f)))
                           (%c99ds-ret ctx p (list 'c-type-name specs abs-d))))
                        (else #f))))))))
    (if fast-hit
        fast-hit
        (let ((p1 (c99ds-specifier_qualifier_list ctx env pos)))
          (if (not p1)
              #f
              (let* ((specs (parse-ctx-res-val ctx))
                     (p2 (c99ds-override-abstract-declarator ctx env p1)))
                (if p2
                    (%c99ds-ret ctx p2 (list 'c-type-name specs (parse-ctx-res-val ctx)))
                    (%c99ds-ret ctx p1 (list 'c-type-name specs #f)))))))))

(define (c99ds-override-initializer-item ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (and (< pos len)
             (let ((c (string-ref txt pos)))
               (or (char=? c #\.) (char=? c #\[))))
        (let ((p1 (c99ds-designation ctx env pos)))
          (if p1
              (let* ((desig (parse-ctx-res-val ctx))
                     (p2 (c99ds-initializer ctx env p1)))
                (if p2
                    (%c99ds-ret ctx p2 (list 'c-init-item desig (parse-ctx-res-val ctx)))
                    #f))
              (let ((p2 (c99ds-initializer ctx env pos)))
                (if p2
                    (%c99ds-ret ctx p2 (list 'c-init-item #f (parse-ctx-res-val ctx)))
                    #f))))
        (let ((p2 (c99ds-initializer ctx env pos)))
          (if p2
              (%c99ds-ret ctx p2 (list 'c-init-item #f (parse-ctx-res-val ctx)))
              #f)))))

(define (c99ds-override-stmt-or-decl ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (>= pos len)
        #f
        (let ((c (string-ref txt pos)))
          (cond
            ((char=? c #\{) (c99ds-override-compound-stmt ctx env pos))
            ((or (char=? c #\;) (char=? c #\() (char=? c #\*) (char=? c #\&)
                 (char=? c #\+) (char=? c #\-) (char=? c #\!) (char=? c #\~)
                 (char=? c #\") (char=? c #\') (char=? c #\.) (%c-dec-digit-char? c))
             (c99ds-expr_stmt ctx env pos))
            (else
             (let ((id-end (%c-scan-ident-end txt len pos)))
               (if (not id-end)
                   (or (c99ds-explicit_declaration ctx env pos)
                       (c99ds-labeled_stmt ctx env pos)
                       (c99ds-expr_stmt ctx env pos))
                   (let ((sym (string->symbol (substring txt pos id-end))))
                     (cond
                       ((memq sym '(if switch)) (c99ds-selection_stmt ctx env pos))
                       ((memq sym '(while do for)) (c99ds-iteration_stmt ctx env pos))
                       ((memq sym '(goto continue break return)) (c99ds-jump_stmt ctx env pos))
                       ((memq sym '(case default)) (c99ds-labeled_stmt ctx env pos))
                       ((memq sym '(asm __asm __asm__)) (c99ds-asm_stmt ctx env pos))
                       ((eq? sym '_Static_assert)
                        (c99ds-static_assert_decl ctx env pos))
                       ((memq sym *c99ds-decl-start-keywords*)
                        (or (c99ds-explicit_declaration ctx env pos)
                            (c99ds-typedef_declaration ctx env pos)
                            (c99ds-labeled_stmt ctx env pos)
                            (c99ds-expr_stmt ctx env pos)))
                       ((and (not (memq sym *c99-keyword-symbols*))
                             (c99-typedef-bound? env sym))
                        (or (c99ds-typedef_declaration ctx env pos)
                            (c99ds-labeled_stmt ctx env pos)
                            (c99ds-expr_stmt ctx env pos)))
                       (else
                        (let ((after-ws (%c-scan-ws-end txt len id-end)))
                          (if (and (< after-ws len) (char=? (string-ref txt after-ws) #\:))
                              (or (c99ds-labeled_stmt ctx env pos)
                                  (c99ds-expr_stmt ctx env pos))
                              (c99ds-expr_stmt ctx env pos))))))))))))))

(define (c99ds-override-primary-expr ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (>= pos len)
        #f
        (let ((c (string-ref txt pos)))
          (cond
            ((char=? c #\()
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                    (p2 (c99ds-override-expr ctx env p1)))
               (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\)))
                   (let ((v (parse-ctx-res-val ctx))
                         (end-p (%c-scan-ws-end txt len (+ p2 1))))
                     (%c99ds-ret ctx end-p v))
                   #f)))
            ((%c-string-prefix-len txt len pos)
             (let sloop ((cur pos) (items '()))
               (let ((sp (c99ds-leaf-string-literal ctx env cur)))
                 (if sp
                     (let ((snode (parse-ctx-res-val ctx))
                           (wn (%c-scan-ws-end txt len sp)))
                       (sloop wn (cons (list snode #f) items)))
                     (if (null? items)
                         #f
                         (%c99ds-ret ctx cur
                                     (%c99-merge-c-str-literals (reverse items) env ctx pos cur)))))))
            ((or (%c-char-prefix-len txt len pos)
                 (%c-dec-digit-char? c)
                 (char=? c #\.))
             (let ((cp (c99ds-leaf-constant ctx env pos)))
               (if cp
                   (let ((cnode (parse-ctx-res-val ctx))
                         (end-p (%c-scan-ws-end txt len cp)))
                     (%c99ds-ret ctx end-p cnode))
                   #f)))
            ((%c-ident-start-char? c)
             (let ((id-end (%c-scan-ident-end txt len pos)))
               (if (not id-end)
                   #f
                   (let ((sym (string->symbol (substring txt pos id-end))))
                     (cond
                       ((eq? sym '_Generic)
                        (let ((p1 (%c-scan-ws-end txt len id-end)))
                          (if (and (< p1 len) (char=? (string-ref txt p1) #\())
                              (let* ((p2 (%c-scan-ws-end txt len (+ p1 1)))
                                     (p3 (c99ds-override-assignment-expr ctx env p2)))
                                (if (and p3 (< p3 len) (char=? (string-ref txt p3) #\,))
                                    (let* ((ctrl (parse-ctx-res-val ctx))
                                           (p4 (%c-scan-ws-end txt len (+ p3 1))))
                                      (let aloop ((cur p4) (acc '()))
                                        (let* ((tid-end (%c-scan-ident-end txt len cur))
                                               (is-def? (and tid-end
                                                             (string=? (substring txt cur tid-end) "default")))
                                               (after-key (if is-def?
                                                              (%c-scan-ws-end txt len tid-end)
                                                              #f)))
                                          (cond
                                            ((and is-def? (< after-key len) (char=? (string-ref txt after-key) #\:))
                                             (let* ((pe (%c-scan-ws-end txt len (+ after-key 1)))
                                                    (pe2 (c99ds-override-assignment-expr ctx env pe)))
                                               (if (not pe2)
                                                   #f
                                                   (let ((assoc-e (cons 'default (parse-ctx-res-val ctx))))
                                                     (cond
                                                       ((and (< pe2 len) (char=? (string-ref txt pe2) #\,))
                                                        (aloop (%c-scan-ws-end txt len (+ pe2 1)) (cons assoc-e acc)))
                                                       ((and (< pe2 len) (char=? (string-ref txt pe2) #\)))
                                                        (let ((end-p (%c-scan-ws-end txt len (+ pe2 1))))
                                                          (%c99ds-ret-span env ctx pos end-p
                                                                           (list 'c-generic ctrl (reverse (cons assoc-e acc))))))
                                                       (else #f))))))
                                            (else
                                             (let ((pt (c99ds-override-type-name ctx env cur)))
                                               (if (and pt (< pt len) (char=? (string-ref txt pt) #\:))
                                                   (let* ((tn (parse-ctx-res-val ctx))
                                                          (pe (%c-scan-ws-end txt len (+ pt 1)))
                                                          (pe2 (c99ds-override-assignment-expr ctx env pe)))
                                                     (if (not pe2)
                                                         #f
                                                         (let ((assoc-e (cons tn (parse-ctx-res-val ctx))))
                                                           (cond
                                                             ((and (< pe2 len) (char=? (string-ref txt pe2) #\,))
                                                              (aloop (%c-scan-ws-end txt len (+ pe2 1)) (cons assoc-e acc)))
                                                             ((and (< pe2 len) (char=? (string-ref txt pe2) #\)))
                                                              (let ((end-p (%c-scan-ws-end txt len (+ pe2 1))))
                                                                (%c99ds-ret-span env ctx pos end-p
                                                                                 (list 'c-generic ctrl (reverse (cons assoc-e acc))))))
                                                             (else #f)))))
                                                   #f)))))))
                                    #f))
                              #f)))
                       ((eq? sym '__builtin_types_compatible_p)
                        (let ((p1 (%c-scan-ws-end txt len id-end)))
                          (if (and (< p1 len) (char=? (string-ref txt p1) #\())
                              (let* ((p2 (%c-scan-ws-end txt len (+ p1 1)))
                                     (p3 (c99ds-override-type-name ctx env p2)))
                                (if (and p3 (< p3 len) (char=? (string-ref txt p3) #\,))
                                    (let* ((t1-val (parse-ctx-res-val ctx))
                                           (p4 (%c-scan-ws-end txt len (+ p3 1)))
                                           (p5 (c99ds-override-type-name ctx env p4)))
                                      (if (and p5 (< p5 len) (char=? (string-ref txt p5) #\)))
                                          (let ((t2-val (parse-ctx-res-val ctx))
                                                (end-p (%c-scan-ws-end txt len (+ p5 1))))
                                            (%c99ds-ret-span env ctx pos end-p
                                                             (list 'c-types-compat t1-val t2-val)))
                                          #f))
                                    #f))
                              #f)))
                       ((eq? sym '__builtin_va_arg)
                        (let ((p1 (%c-scan-ws-end txt len id-end)))
                          (if (and (< p1 len) (char=? (string-ref txt p1) #\())
                              (let* ((p2 (%c-scan-ws-end txt len (+ p1 1)))
                                     (p3 (c99ds-override-assignment-expr ctx env p2)))
                                (if (and p3 (< p3 len) (char=? (string-ref txt p3) #\,))
                                    (let* ((e-val (parse-ctx-res-val ctx))
                                           (p4 (%c-scan-ws-end txt len (+ p3 1)))
                                           (p5 (c99ds-override-type-name ctx env p4)))
                                      (if (and p5 (< p5 len) (char=? (string-ref txt p5) #\)))
                                          (let ((tn-val (parse-ctx-res-val ctx))
                                                (end-p (%c-scan-ws-end txt len (+ p5 1))))
                                            (%c99ds-ret-span env ctx pos end-p
                                                             (list 'c-va-arg e-val tn-val)))
                                          #f))
                                    #f))
                              #f)))
                       ((memq sym *c99-keyword-symbols*)
                        #f)
                       (else
                        (let ((end-p (%c-scan-ws-end txt len id-end))
                              (bid (c99-lookup-binding-id env sym)))
                          (%c99ds-ret-span env ctx pos end-p
                                           (list 'c-var-ref sym bid)))))))))
            (else #f))))))

(define (c99ds-override-unary-expr ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (>= pos len)
        #f
        (let ((c (string-ref txt pos))
              (c1 (if (< (+ pos 1) len) (string-ref txt (+ pos 1)) #f)))
          (cond
            ((or (char=? c #\+) (char=? c #\-))
             (cond
               ((and c1 (char=? c1 c))
                (let* ((p1 (%c-scan-ws-end txt len (+ pos 2)))
                       (p2 (c99ds-override-unary-expr ctx env p1)))
                  (if p2
                      (%c99ds-ret-span env ctx pos p2
                                       (list 'c-unop (if (char=? c #\+) 'pre++ 'pre--) (parse-ctx-res-val ctx)))
                      #f)))
               (else
                (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                       (p2 (c99ds-override-cast-expr ctx env p1)))
                  (if p2
                      (%c99ds-ret-span env ctx pos p2
                                       (list 'c-unop (if (char=? c #\+) 'uplus 'neg) (parse-ctx-res-val ctx)))
                      #f)))))
            ((and (char=? c #\&) c1 (char=? c1 #\&))
             ;; GNU C Computed Goto label address: &&identifier (Issue #1260)
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 2)))
                    (id-end (%c-scan-ident-end txt len p1)))
               (if (not id-end)
                   #f
                   (let* ((sym (string->symbol (substring txt p1 id-end)))
                          (end-p (%c-scan-ws-end txt len id-end)))
                     (if (memq sym *c99-keyword-symbols*)
                         #f
                         (%c99ds-ret-span env ctx pos end-p (list 'c-label-addr sym)))))))
            ((and (char=? c #\&) (not (and c1 (char=? c1 #\&))))
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                    (p2 (c99ds-override-cast-expr ctx env p1)))
               (if p2
                   (%c99ds-ret-span env ctx pos p2 (list 'c-unop 'addr (parse-ctx-res-val ctx)))
                   #f)))
            ((char=? c #\*)
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                    (p2 (c99ds-override-cast-expr ctx env p1)))
               (if p2
                   (%c99ds-ret-span env ctx pos p2 (list 'c-unop 'deref (parse-ctx-res-val ctx)))
                   #f)))
            ((char=? c #\~)
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                    (p2 (c99ds-override-cast-expr ctx env p1)))
               (if p2
                   (%c99ds-ret-span env ctx pos p2 (list 'c-unop 'bit-not (parse-ctx-res-val ctx)))
                   #f)))
            ((and (char=? c #\!) (not (and c1 (char=? c1 #\=))))
             (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
                    (p2 (c99ds-override-cast-expr ctx env p1)))
               (if p2
                   (%c99ds-ret-span env ctx pos p2 (list 'c-unop 'lnot (parse-ctx-res-val ctx)))
                   #f)))
            ((or (char=? c #\s) (char=? c #\_))
             (let ((id-end (%c-scan-ident-end txt len pos)))
               (if (not id-end)
                   (c99ds-override-postfix-expr ctx env pos)
                   (let ((sym (string->symbol (substring txt pos id-end))))
                     (cond
                       ((memq sym '(sizeof _Alignof __alignof__ __alignof))
                        (let* ((is-sz? (eq? sym 'sizeof))
                               (p1 (%c-scan-ws-end txt len id-end))
                               (try-ty
                                (if (and (< p1 len) (char=? (string-ref txt p1) #\())
                                    (let ((p2 (%c-scan-ws-end txt len (+ p1 1))))
                                      (if (%c99ds-starts-type-name? env txt len p2)
                                          (let ((p3 (c99ds-override-type-name ctx env p2)))
                                            (if (and p3 (< p3 len) (char=? (string-ref txt p3) #\)))
                                                (let ((tn (parse-ctx-res-val ctx))
                                                      (p4 (%c-scan-ws-end txt len (+ p3 1))))
                                                  (if (and (< p4 len) (char=? (string-ref txt p4) #\{))
                                                      #f
                                                      (%c99ds-ret-span env ctx pos p4
                                                                       (list (if is-sz? 'c-sizeof-type 'c-alignof-type) tn))))
                                                #f))
                                          #f))
                                    #f)))
                          (if try-ty
                              try-ty
                              (let ((p2 (c99ds-override-unary-expr ctx env p1)))
                                (if p2
                                    (%c99ds-ret-span env ctx pos p2
                                                     (list (if is-sz? 'c-sizeof-expr 'c-alignof-expr)
                                                           (parse-ctx-res-val ctx)))
                                    #f)))))
                       ((eq? sym '__builtin_offsetof)
                        (let ((p1 (%c-scan-ws-end txt len id-end)))
                          (if (and (< p1 len) (char=? (string-ref txt p1) #\())
                              (let* ((p2 (%c-scan-ws-end txt len (+ p1 1)))
                                     (p3 (c99ds-override-type-name ctx env p2)))
                                (if (and p3 (< p3 len) (char=? (string-ref txt p3) #\,))
                                    (let* ((tn (parse-ctx-res-val ctx))
                                           (p4 (%c-scan-ws-end txt len (+ p3 1)))
                                           (p5 (c99ds-offsetof_member_designator ctx env p4)))
                                      (if (and p5 (< p5 len) (char=? (string-ref txt p5) #\)))
                                          (let ((md (parse-ctx-res-val ctx))
                                                (end-p (%c-scan-ws-end txt len (+ p5 1))))
                                            (%c99ds-ret-span env ctx pos end-p
                                                             (list 'c-offsetof tn md)))
                                          #f))
                                    #f))
                              #f)))
                       ((eq? sym '__extension__)
                        (let ((p1 (%c-scan-ws-end txt len id-end)))
                          (c99ds-override-cast-expr ctx env p1)))
                       (else (c99ds-override-postfix-expr ctx env pos)))))))
            (else
             (c99ds-override-postfix-expr ctx env pos)))))))

;;; Direct-Style Scoped & Delegated Rule Overrides

(define (c99ds-override-typedef-init-declarator ctx env pos)
  (c99ds-init_declarator ctx env pos))

(define (c99ds-override-translation-unit ctx env pos)
  (let ((p0 (c99ds-ws ctx env pos)))
    (if (not p0)
        #f
        (let ((first-pos (c99ds-external_declaration ctx env p0)))
          (if (not first-pos)
              #f
              (let ((first-val (parse-ctx-res-val ctx)))
                (parse-ctx-reset-memo! ctx)
                (let loop ((cur-pos first-pos) (items (list first-val)))
                  (let ((next-pos (c99ds-external_declaration ctx env cur-pos)))
                    (if (and next-pos (> next-pos cur-pos))
                        (let ((val (parse-ctx-res-val ctx)))
                          (if (null? (parse-ctx-in-progress ctx))
                              (parse-ctx-reset-memo! ctx))
                          (loop next-pos (cons val items)))
                        (%c99ds-ret-span env ctx pos cur-pos
                                         (cons 'c-translation-unit (reverse items))))))))))))

(define *c99ds-type-start-keywords*
  '(void char short int long float double signed unsigned
    _Bool _Complex _Imaginary _Atomic _Alignas
    struct union enum
    const volatile restrict __restrict __restrict__
    typeof __typeof __typeof__
    __attribute__ __attribute __extension__
    __signed __signed__ __const __const__ __volatile __volatile__))

(define (%c99ds-starts-type-name? env txt len pos)
  (let ((id-end (%c-scan-ident-end txt len pos)))
    (if (not id-end)
        #f
        (let ((sym (string->symbol (substring txt pos id-end))))
          (cond
            ((memq sym *c99ds-type-start-keywords*) #t)
            ((memq sym *c99-keyword-symbols*) #f)
            (else (c99-typedef-bound? env sym)))))))

(define (c99ds-override-cast-expr ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (and (< pos len) (char=? (string-ref txt pos) #\())
        (let ((p1 (%c-scan-ws-end txt len (+ pos 1))))
          (if (and (< p1 len) (char=? (string-ref txt p1) #\{))
              (c99ds-override-postfix-expr ctx env pos)
              (if (%c99ds-starts-type-name? env txt len p1)
              (let ((p2 (c99ds-type_name ctx env p1)))
                (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\)))
                    (let* ((tname (parse-ctx-res-val ctx))
                           (p3 (%c-scan-ws-end txt len (+ p2 1))))
                      (if (and (< p3 len) (char=? (string-ref txt p3) #\{))
                          (c99ds-unary_expr ctx env pos)
                          (let ((p4 (c99ds-cast_expr ctx env p3)))
                            (if p4
                                (%c99ds-ret-span env ctx pos p4
                                                 (list 'c-cast tname (parse-ctx-res-val ctx)))
                                (c99ds-unary_expr ctx env pos)))))
                    (c99ds-unary_expr ctx env pos)))
              (c99ds-unary_expr ctx env pos))))
        (c99ds-unary_expr ctx env pos))))

(define (c99ds-override-postfix-expr ctx env start-pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         ;; Try GNU statement expression first: '(' ws compound_stmt ')' ws
         (se-end
          (if (and (< start-pos len) (char=? (string-ref txt start-pos) #\())
              (let ((p1 (%c-scan-ws-end txt len (+ start-pos 1))))
                (if (and (< p1 len) (char=? (string-ref txt p1) #\{))
                    (let ((p2 (c99ds-override-compound-stmt ctx env p1)))
                      (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\)))
                          (let ((blk (parse-ctx-res-val ctx))
                                (end-p (%c-scan-ws-end txt len (+ p2 1))))
                            (%c99ds-ret-span env ctx start-pos end-p
                                             (list 'c-stmt-expr blk)))
                          #f))
                    #f))
              #f))
         ;; Try compound literal first: '(' ws type_name ')' ws '{' ws (initializer_list (',' ws)?)? '}' ws
         (cl-end
          (if (and (not se-end) (< start-pos len) (char=? (string-ref txt start-pos) #\())
              (let ((p1 (%c-scan-ws-end txt len (+ start-pos 1))))
                (if (%c99ds-starts-type-name? env txt len p1)
                    (let ((p2 (c99ds-type_name ctx env p1)))
                      (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\)))
                          (let* ((tname (parse-ctx-res-val ctx))
                                 (p3 (%c-scan-ws-end txt len (+ p2 1))))
                            (if (and (< p3 len) (char=? (string-ref txt p3) #\{))
                                (let* ((p4 (%c-scan-ws-end txt len (+ p3 1)))
                                       (il-p (c99ds-initializer_list ctx env p4))
                                       (inits (if il-p (parse-ctx-res-val ctx) '()))
                                       (p5 (if il-p
                                               (if (and (< il-p len) (char=? (string-ref txt il-p) #\,))
                                                   (%c-scan-ws-end txt len (+ il-p 1))
                                                   il-p)
                                               p4)))
                                  (if (and (< p5 len) (char=? (string-ref txt p5) #\}))
                                      (let ((end-p (%c-scan-ws-end txt len (+ p5 1))))
                                        (%c99ds-ret-span env ctx start-pos end-p
                                                         (list 'c-compound-lit tname inits)))
                                      #f))
                                #f))
                          #f))
                    #f))
              #f))
         (base-end (or se-end cl-end (c99ds-primary_expr ctx env start-pos))))
    (if (not base-end)
        #f
        (let loop ((base (parse-ctx-res-val ctx)) (cur base-end))
          (if (>= cur len)
              (%c99ds-ret ctx cur base)
              (let ((ch (string-ref txt cur)))
                (cond
                  ;; postfix '[' expr ']' ws
                  ((char=? ch #\[)
                   (let* ((p1 (%c-scan-ws-end txt len (+ cur 1)))
                          (p2 (c99ds-expr ctx env p1)))
                     (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\]))
                         (let ((idx-e (parse-ctx-res-val ctx))
                               (end-p (%c-scan-ws-end txt len (+ p2 1))))
                           (loop (ast-with-span (list 'c-index base idx-e)
                                                (%c99-make-span-from-pos env ctx start-pos end-p))
                                 end-p))
                         (%c99ds-ret ctx cur base))))
                  ;; postfix '(' argument_expr_list? ')' ws
                  ((char=? ch #\()
                   (let* ((p1 (%c-scan-ws-end txt len (+ cur 1))))
                     (if (and (< p1 len) (char=? (string-ref txt p1) #\)))
                         (let ((end-p (%c-scan-ws-end txt len (+ p1 1))))
                           (loop (ast-with-span (list 'c-call base)
                                                (%c99-make-span-from-pos env ctx start-pos end-p))
                                 end-p))
                         (let ((p2 (c99ds-argument_expr_list ctx env p1)))
                           (if (and p2 (< p2 len) (char=? (string-ref txt p2) #\)))
                               (let ((args (parse-ctx-res-val ctx))
                                     (end-p (%c-scan-ws-end txt len (+ p2 1))))
                                 (loop (ast-with-span (cons 'c-call (cons base (if (pair? args) args '())))
                                                      (%c99-make-span-from-pos env ctx start-pos end-p))
                                       end-p))
                               (%c99ds-ret ctx cur base))))))
                  ;; postfix '.' identifier ws
                  ((char=? ch #\.)
                   (let* ((p1 (%c-scan-ws-end txt len (+ cur 1)))
                          (p2 (c99ds-leaf-identifier ctx env p1)))
                     (if p2
                         (let ((fld (parse-ctx-res-val ctx))
                               (end-p (%c-scan-ws-end txt len p2)))
                           (loop (ast-with-span (list 'c-member base fld #f)
                                                (%c99-make-span-from-pos env ctx start-pos end-p))
                                 end-p))
                         (%c99ds-ret ctx cur base))))
                  ;; postfix '->' identifier ws
                  ((and (char=? ch #\-) (< (+ cur 1) len) (char=? (string-ref txt (+ cur 1)) #\>))
                   (let* ((p1 (%c-scan-ws-end txt len (+ cur 2)))
                          (p2 (c99ds-leaf-identifier ctx env p1)))
                     (if p2
                         (let ((fld (parse-ctx-res-val ctx))
                               (end-p (%c-scan-ws-end txt len p2)))
                           (loop (ast-with-span (list 'c-member base fld #t)
                                                (%c99-make-span-from-pos env ctx start-pos end-p))
                                 end-p))
                         (%c99ds-ret ctx cur base))))
                  ;; postfix '++' ws
                  ((and (char=? ch #\+) (< (+ cur 1) len) (char=? (string-ref txt (+ cur 1)) #\+))
                   (let ((end-p (%c-scan-ws-end txt len (+ cur 2))))
                     (loop (ast-with-span (list 'c-unop 'post++ base)
                                          (%c99-make-span-from-pos env ctx start-pos end-p))
                           end-p)))
                  ;; postfix '--' ws
                  ((and (char=? ch #\-) (< (+ cur 1) len) (char=? (string-ref txt (+ cur 1)) #\-))
                   (let ((end-p (%c-scan-ws-end txt len (+ cur 2))))
                     (loop (ast-with-span (list 'c-unop 'post-- base)
                                          (%c99-make-span-from-pos env ctx start-pos end-p))
                           end-p)))
                  (else
                   (%c99ds-ret ctx cur base)))))))))

(define (%c99ds-fast-const-atom env ctx txt len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref txt pos)))
        (cond
          ((or (char=? c0 #\-) (char=? c0 #\+) (char=? c0 #\~))
           (let ((uop (cond ((char=? c0 #\-) 'neg) ((char=? c0 #\+) 'uplus) (else 'bit-not)))
                 (p1 (%c-scan-ws-end txt len (+ pos 1))))
             (let ((inner (%c99ds-fast-const-atom env ctx txt len p1)))
               (if inner
                   (cons (list 'c-unop uop (car inner)) (cdr inner))
                   #f))))
          ((char=? c0 #\()
           (let ((p1 (%c-scan-ws-end txt len (+ pos 1))))
             (if (%c99ds-starts-type-name? env txt len p1)
                 #f
                 (let ((inner (%c99ds-fast-const-binop env ctx txt len p1 1)))
                   (if (and inner (< (cdr inner) len) (char=? (string-ref txt (cdr inner)) #\)))
                       (cons (car inner) (%c-scan-ws-end txt len (+ (cdr inner) 1)))
                       #f)))))
          ((or (char=? c0 #\{) (char=? c0 #\[))
           #f)
          ((char=? c0 #\.)
           (if (and (< (+ pos 1) len) (%c-dec-digit-char? (string-ref txt (+ pos 1))))
               (let ((lit-end (%c-scan-float-end txt len pos)))
                 (if lit-end
                     (let ((end-p (%c-scan-ws-end txt len lit-end)))
                       (cons (list 'c-const (substring txt pos lit-end)) end-p))
                     #f))
               #f))
          ((%c-ident-start-char? c0)
           (let ((id-end (%c-scan-ident-end txt len pos)))
             (if (not id-end)
                 #f
                 (let ((sym (string->symbol (substring txt pos id-end))))
                   (if (memq sym *c99-keyword-symbols*)
                       #f
                       (let ((end-p (%c-scan-ws-end txt len id-end)))
                         ;; Reject postfix (, [, ., ->, ++, --
                         (if (and (< end-p len)
                                  (let ((nc (string-ref txt end-p)))
                                    (or (char=? nc #\() (char=? nc #\[) (char=? nc #\.)
                                        (and (char=? nc #\-) (< (+ end-p 1) len)
                                             (or (char=? (string-ref txt (+ end-p 1)) #\>)
                                                 (char=? (string-ref txt (+ end-p 1)) #\-)))
                                        (and (char=? nc #\+) (< (+ end-p 1) len)
                                             (char=? (string-ref txt (+ end-p 1)) #\+)))))
                             #f
                             (let ((bid (c99-lookup-binding-id env sym)))
                               (cons (list 'c-var-ref sym bid) end-p)))))))))
          (else
           (let ((lit-end (or (%c-scan-float-end txt len pos)
                              (%c-scan-int-end txt len pos)
                              (%c-scan-char-lit-end txt len pos))))
             (if lit-end
                 (let ((end-p (%c-scan-ws-end txt len lit-end)))
                   (cons (list 'c-const (substring txt pos lit-end)) end-p))
                 #f)))))))

(define (%c99ds-fast-const-scan-op txt len pos)
  (if (>= pos len)
      #f
      (let ((c0 (string-ref txt pos))
            (c1 (if (< (+ pos 1) len) (string-ref txt (+ pos 1)) #f))
            (c2 (if (< (+ pos 2) len) (string-ref txt (+ pos 2)) #f)))
        (cond
          ((and (char=? c0 #\|) (not (and c1 (or (char=? c1 #\|) (char=? c1 #\=)))))
           (list 'bit-or 1 (+ pos 1)))
          ((and (char=? c0 #\^) (not (and c1 (char=? c1 #\=))))
           (list 'bit-xor 2 (+ pos 1)))
          ((and (char=? c0 #\&) (not (and c1 (or (char=? c1 #\&) (char=? c1 #\=)))))
           (list 'bit-and 3 (+ pos 1)))
          ((and (char=? c0 #\<) c1 (char=? c1 #\<) (not (and c2 (char=? c2 #\=))))
           (list '<< 4 (+ pos 2)))
          ((and (char=? c0 #\>) c1 (char=? c1 #\>) (not (and c2 (char=? c2 #\=))))
           (list '>> 4 (+ pos 2)))
          ((and (char=? c0 #\+) (not (and c1 (or (char=? c1 #\+) (char=? c1 #\=)))))
           (list '+ 5 (+ pos 1)))
          ((and (char=? c0 #\-) (not (and c1 (or (char=? c1 #\-) (char=? c1 #\=) (char=? c1 #\>)))))
           (list '- 5 (+ pos 1)))
          (else #f)))))

(define (%c99ds-fast-const-binop env ctx txt len pos min-prec)
  (let ((lhs-pair (%c99ds-fast-const-atom env ctx txt len pos)))
    (if (not lhs-pair)
        #f
        (let climb ((acc (car lhs-pair)) (cur (cdr lhs-pair)))
          (let ((hit (%c99ds-fast-const-scan-op txt len cur)))
            (if (and hit (>= (cadr hit) min-prec))
                (let* ((op-sym (car hit))
                       (prec (cadr hit))
                       (rhs-pos (%c-scan-ws-end txt len (caddr hit)))
                       (rhs-pair (%c99ds-fast-const-binop env ctx txt len rhs-pos (+ prec 1))))
                  (if (not rhs-pair)
                      #f
                      (let* ((rhs (car rhs-pair))
                             (end-p (cdr rhs-pair)))
                        (climb (list 'c-binop op-sym acc rhs) end-p))))
                (cons acc cur)))))))

(define (%c99ds-fast-init-const-item env ctx txt len pos)
  (let ((res (%c99ds-fast-const-binop env ctx txt len pos 1)))
    (if (and res
             (< (cdr res) len)
             (let ((nc (string-ref txt (cdr res))))
               (or (char=? nc #\,) (char=? nc #\}))))
        (cons (list 'c-init-item #f (car res)) (cdr res))
        #f)))

(define (c99ds-override-initializer ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (and (< pos len) (char=? (string-ref txt pos) #\{))
        (let* ((p1 (%c-scan-ws-end txt len (+ pos 1)))
               (il-p (c99ds-override-initializer-list ctx env p1))
               (inits (if il-p (parse-ctx-res-val ctx) '()))
               (p2 (if il-p
                       (if (and (< il-p len) (char=? (string-ref txt il-p) #\,))
                           (%c-scan-ws-end txt len (+ il-p 1))
                           il-p)
                       p1)))
          (if (and (< p2 len) (char=? (string-ref txt p2) #\}))
              (%c99ds-ret ctx (%c-scan-ws-end txt len (+ p2 1)) (list 'c-init-list inits))
              #f))
        (c99ds-override-assignment-expr ctx env pos))))

(define (c99ds-override-argument-expr-list ctx env pos)
  (let ((first-p (c99ds-override-assignment-expr ctx env pos)))
    (if (not first-p)
        #f
        (let ((txt (parse-ctx-text ctx))
              (len (parse-ctx-length ctx)))
          (let loop ((cur first-p) (acc (list (parse-ctx-res-val ctx))))
            (if (and (< cur len) (char=? (string-ref txt cur) #\,))
                (let* ((p1 (%c-scan-ws-end txt len (+ cur 1)))
                       (p2 (c99ds-override-assignment-expr ctx env p1)))
                  (if p2
                      (loop p2 (cons (parse-ctx-res-val ctx) acc))
                      (%c99ds-ret ctx cur (reverse acc))))
                (%c99ds-ret ctx cur (reverse acc))))))))

(define (c99ds-override-expr-stmt ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx)))
    (if (and (< pos len) (char=? (string-ref txt pos) #\;))
        (%c99ds-ret-span env ctx pos (%c-scan-ws-end txt len (+ pos 1)) '(c-expr-stmt #f))
        (let ((ep (c99ds-override-expr ctx env pos)))
          (if (and ep (< ep len) (char=? (string-ref txt ep) #\;))
              (let ((ev (parse-ctx-res-val ctx))
                    (end-p (%c-scan-ws-end txt len (+ ep 1))))
                (%c99ds-ret-span env ctx pos end-p (list 'c-expr-stmt ev)))
              #f)))))

(define (c99ds-override-initializer-list ctx env pos)
  (let* ((txt (parse-ctx-text ctx))
         (len (parse-ctx-length ctx))
         (first-fast (%c99ds-fast-init-const-item env ctx txt len pos))
         (first-pos (if first-fast
                        (cdr first-fast)
                        (c99ds-initializer_item ctx env pos))))
    (if (not first-pos)
        #f
        (let ((first-val (if first-fast (car first-fast) (parse-ctx-res-val ctx))))
          (let loop ((cur first-pos) (acc (list first-val)) (cnt 1))
            (if (and (< cur len) (char=? (string-ref txt cur) #\,))
                (let ((after-comma (%c-scan-ws-end txt len (+ cur 1))))
                  (if (and (< after-comma len) (char=? (string-ref txt after-comma) #\}))
                      (%c99ds-ret ctx cur (reverse acc))
                      (let* ((fast (%c99ds-fast-init-const-item env ctx txt len after-comma))
                             (nxt (if fast
                                      (cdr fast)
                                      (c99ds-initializer_item ctx env after-comma))))
                        (if (and nxt (> nxt after-comma))
                            (let ((v (if fast (car fast) (parse-ctx-res-val ctx))))
                              (if (and (= (bitwise-and cnt 255) 0)
                                       (null? (parse-ctx-in-progress ctx)))
                                  (parse-ctx-reset-memo! ctx))
                              (loop nxt (cons v acc) (+ cnt 1)))
                            (%c99ds-ret ctx cur (reverse acc))))))
                (%c99ds-ret ctx cur (reverse acc))))))))

(define (c99ds-override-compound-stmt ctx env pos)
  (let ((p0 (peg-ds:lit1 ctx pos #\{ "{" "'{'")))
    (if (not p0)
        #f
        (let ((p1 (c99ds-ws ctx env p0)))
          (c99-push-scope! env 'block)
          (let loop ((cur-pos p1) (items '()))
            (let ((next-pos (c99ds-block_item ctx env cur-pos)))
              (if (and next-pos (> next-pos cur-pos))
                  (let ((item (parse-ctx-res-val ctx)))
                    (if (null? (parse-ctx-in-progress ctx))
                        (parse-ctx-reset-memo! ctx))
                    (loop next-pos (cons item items)))
                  (let ((p-rb (peg-ds:lit1 ctx cur-pos #\} "}" "'}'")))
                    (if (not p-rb)
                        (begin
                          (c99-pop-scope! env)
                          #f)
                        (let ((end-pos (c99ds-ws ctx env p-rb)))
                          (c99-pop-scope! env)
                          (%c99ds-ret-span env ctx pos end-pos
                                           (cons 'c-block (reverse items)))))))))))))

(define (c99ds-override-function-definition ctx env pos)
  (let ((pos1 (c99ds-declaration_specifiers ctx env pos)))
    (if (not pos1)
        #f
        (let ((specs (parse-ctx-res-val ctx))
              (pos2 (c99ds-declarator ctx env pos1)))
          (if (not pos2)
              #f
              (let ((decl (parse-ctx-res-val ctx)))
                (let attr-loop ((cur-p pos2) (attrs '()))
                  (let ((ap (c99ds-gnu_attribute ctx env cur-p)))
                    (if (and ap (> ap cur-p))
                        (attr-loop ap (cons (parse-ctx-res-val ctx) attrs))
                        (let* ((fn-attrs (reverse attrs))
                               (fn-names (%c99-extract-declarator-names decl))
                               (fn-sym (if (pair? fn-names) (car fn-names) 'anon_fn))
                               (param-syms (%c99-extract-fn-param-names decl))
                               (full-specs (if (pair? fn-attrs) (append specs fn-attrs) specs))
                               (fn-sp (%c99-make-span-from-pos env ctx pos cur-p)))
                          (c99-register-var! env fn-sym 'function fn-sp)
                          (c99-push-scope! env 'function)
                          (let ((param-bindings
                                 (map (lambda (psym)
                                        (let ((b (c99-register-var! env psym 'parameter fn-sp)))
                                          (list psym (binding-id b))))
                                      param-syms))
                                (dlist-pos (c99ds-declaration_list ctx env cur-p)))
                            (let ((body-start (or dlist-pos cur-p)))
                              (let ((end-pos (c99ds-compound_stmt ctx env body-start)))
                                (c99-pop-scope! env)
                                (if (not end-pos)
                                    #f
                                    (let ((body (parse-ctx-res-val ctx)))
                                      (%c99ds-ret-span
                                       env ctx pos end-pos
                                       (list 'c-fn-def fn-sym full-specs decl param-bindings body)))))))))))))))))

;;; Direct-Style AST Builder & Scope Decorator

(define (c99ds-decorate-rule name ctx env pos next-pos res)
  (case name
    ((typedef_name)
     (if (c99-typedef-bound? env res)
         (%c99ds-ret ctx next-pos (list 'c-typedef-name res (c99-lookup-binding-id env res)))
         #f))

    ((storage_class_specifier builtin_type_specifier type_qualifier function_specifier struct_or_union)
     (%c99ds-ret ctx next-pos (string->symbol (%c99-string-trim-right-ws (%c99-cst->string res)))))

    ((explicit_declaration_specifiers typedef_declaration_specifiers specifier_qualifier_list)
     (%c99ds-ret ctx next-pos (%c99-flatten-decl-specs res)))

    ((pointer)
     (%c99ds-ret
      ctx next-pos
      (map (lambda (level)
             (let ((q (if (>= (length level) 3) (list-ref level 2) #f)))
               (if q (%c99-flatten-decl-specs q) '())))
           res)))

    ((direct_declarator)
     (%c99ds-ret
      ctx next-pos
      (cond
        ((and (pair? res) (symbol? (car res)))
         (list 'c-decl-id (car res)))
        ((and (pair? res) (string? (car res)) (string=? (car res) "("))
         (list-ref res 2))
        ((and (pair? res) (pair? (car res)) (string? (cadr res)) (string=? (cadr res) "["))
         (let ((nlen (length res)))
           (cond
             ((= nlen 7) (list 'c-arr-declarator (car res) (list-ref res 4)))
             ((= nlen 10) (list 'c-arr-declarator (car res) (list-ref res 7)))
             (else (list 'c-arr-declarator (car res) #f)))))
        ((and (pair? res) (pair? (car res)) (string? (cadr res)) (string=? (cadr res) "("))
         (list 'c-fn-declarator (car res)
               (let ((p (list-ref res 3)))
                 (if p p '(c-param-list () #f)))))
        (else res))))

    ((declarator)
     (let ((ptr (car res))
           (dd (cadr res)))
       (%c99ds-ret ctx next-pos
                   (if (pair? ptr) (list 'c-ptr-declarator ptr dd) dd))))

    ((direct_abstract_declarator)
     (%c99ds-ret
      ctx next-pos
      (cond
        ((not (pair? res)) res)
        ((string? (car res))
         (cond
           ((string=? (car res) "(")
            (let ((inner (list-ref res 2)))
              (if (or (not inner) (and (pair? inner) (eq? (car inner) 'c-param-list)))
                  (list 'c-fn-declarator #f (or inner '(c-param-list () #f)))
                  inner)))
           ((string=? (car res) "[")
            (let ((nlen (length res)))
              (cond
                ((= nlen 6) (list 'c-arr-declarator #f (list-ref res 3)))
                ((= nlen 9) (list 'c-arr-declarator #f (list-ref res 6)))
                (else (list 'c-arr-declarator #f #f)))))
           (else res)))
        ((and (pair? (car res)) (string? (cadr res)) (string=? (cadr res) "["))
         (let ((nlen (length res)))
           (cond
             ((= nlen 7) (list 'c-arr-declarator (car res) (list-ref res 4)))
             ((= nlen 10) (list 'c-arr-declarator (car res) (list-ref res 7)))
             (else (list 'c-arr-declarator (car res) #f)))))
        ((and (pair? (car res)) (string? (cadr res)) (string=? (cadr res) "("))
         (list 'c-fn-declarator (car res) (or (list-ref res 3) '(c-param-list () #f))))
        (else res))))

    ((abstract_declarator)
     (%c99ds-ret
      ctx next-pos
      (if (and (pair? res) (pair? (car res))
               (or (null? (caar res)) (list? (caar res)))
               (not (memq (caar res) '(c-arr-declarator c-fn-declarator c-ptr-declarator))))
          (list 'c-ptr-declarator (car res) (cadr res))
          res)))

    ((type_name)
     (%c99ds-ret ctx next-pos (list 'c-type-name (car res) (cadr res))))

    ((parameter_list)
     (%c99ds-ret ctx next-pos
                 (cons (cdr (car res))
                       (map cadddr (cdr (cadr res))))))

    ((parameter_type_list)
     (%c99ds-ret ctx next-pos (list 'c-param-list (car res) (if (cadr res) #t #f))))

    ((parameter_declaration)
     (let ((opt-d (cadr res)))
       (%c99ds-ret ctx next-pos (list 'c-param (car res) (if (pair? opt-d) (car opt-d) opt-d)))))

    ((typeof_specifier)
     (%c99ds-ret ctx next-pos (list 'c-typeof (list-ref res 5))))

    ((atomic_type_specifier)
     (%c99ds-ret ctx next-pos (list 'c-atomic-type (list-ref res 5))))

    ((alignment_specifier)
     (let* ((payload (list-ref res 5))
            (inner (ast-strip-span payload)))
       (%c99ds-ret ctx next-pos
                   (if (and (pair? inner) (eq? (car inner) 'c-type-name))
                       (list 'c-alignas-type payload)
                       (list 'c-alignas-expr payload)))))

    ((static_assert_decl)
     (let* ((expr-node (list-ref res 5))
            (opt-msg (list-ref res 6))
            (msg-str (if (pair? opt-msg)
                         (%c99-concat-c-str-cst (list-ref opt-msg 2))
                         #f)))
       (%c99ds-ret-span env ctx pos next-pos
                        (list 'c-static-assert expr-node msg-str))))

    ((generic_association)
     (let ((head (car res)))
       (%c99ds-ret ctx next-pos
                   (if (and (string? head) (string=? head "default"))
                       (cons 'default (list-ref res 5))
                       (cons head (list-ref res 3))))))

    ((generic_assoc_list)
     (%c99ds-ret ctx next-pos
                 (cons (cdr (car res))
                       (map caddr (cdr (cadr res))))))

    ((generic_selection)
     (%c99ds-ret-span env ctx pos next-pos
                      (list 'c-generic (list-ref res 5) (list-ref res 8))))

    ((attr_arg)
     (%c99ds-ret ctx next-pos (%c99-collect-attr-tokens res)))

    ((gnu_attribute)
     (let ((args (list-ref res 7)))
       (%c99ds-ret ctx next-pos (list 'c-attr (if (pair? args) args '())))))

    ((decl_asm_label)
     (%c99ds-ret ctx next-pos (list 'c-reg-decl (%c99-unquote-simple-c-str (list-ref res 5)))))

    ((init_declarator)
     (let* ((decl (car res))
            (opt-asm (list-ref res 1))
            (attrs (list-ref res 2))
            (opt-init (list-ref res 3))
            (wrapped (if (or opt-asm (pair? attrs))
                         (list 'c-attr-decl decl attrs (if opt-asm (cadr opt-asm) #f))
                         decl)))
       (%c99ds-ret ctx next-pos
                   (list 'c-init-decl wrapped (if (pair? opt-init) (list-ref opt-init 2) #f)))))

    ((init_declarator_list typedef_init_declarator_list struct_declarator_list argument_expr_list
      attr_arg_list asm_operand_list asm_clobber_list)
     (%c99ds-ret ctx next-pos
                 (cons (cdr (car res))
                       (map caddr (cdr (cadr res))))))

    ((struct_declarator)
     (let* ((is-bf? (and (pair? res) (>= (length res) 5)
                         (string? (cadr res)) (string=? (cadr res) ":")))
            (attrs (if is-bf?
                       (list-ref res 4)
                       (if (and (pair? res) (>= (length res) 2)) (list-ref res 1) '())))
            (has-attrs? (pair? attrs)))
       (%c99ds-ret ctx next-pos
                   (if is-bf?
                       (if has-attrs?
                           (list 'c-struct-decl (car res) (list-ref res 3) attrs)
                           (list 'c-struct-decl (car res) (list-ref res 3)))
                       (if has-attrs?
                           (list 'c-struct-decl (car res) #f attrs)
                           (list 'c-struct-decl (car res) #f))))))

    ((struct_declaration)
     (if (and (ast-has-span? res)
              (let ((inner (ast-strip-span res)))
                (and (pair? inner) (eq? (car inner) 'c-static-assert))))
         (%c99ds-ret ctx next-pos res)
         (%c99ds-ret ctx next-pos (list 'c-field-decl (car res) (or (cadr res) '())))))

    ((designator)
     (%c99ds-ret ctx next-pos
                 (if (string=? (car res) "[")
                     (list 'c-desig-index (list-ref res 2))
                     (list 'c-desig-field (list-ref res 2)))))

    ((designation)
     (%c99ds-ret ctx next-pos (car res)))

    ((initializer_item)
     (%c99ds-ret ctx next-pos (list 'c-init-item (car res) (cadr res))))

    ((initializer_list enumerator_list)
     (%c99ds-ret ctx next-pos
                 (cons (cdr (car res))
                       (map cadddr (cdr (cadr res))))))

    ((initializer)
     (%c99ds-ret ctx next-pos
                 (if (and (pair? res) (string? (car res)) (string=? (car res) "{"))
                     (let ((inner (list-ref res 2)))
                       (list 'c-init-list (if (pair? inner) (car inner) '())))
                     res)))

    ((offsetof_designator_suffix)
     (%c99ds-ret ctx next-pos
                 (if (and (pair? res) (string? (car res)) (string=? (car res) "."))
                     (list 'c-desig-field (list-ref res 2))
                     (list 'c-desig-index (list-ref res 2)))))

    ((offsetof_member_designator)
     (%c99ds-ret ctx next-pos (cons (list 'c-desig-field (car res)) (or (list-ref res 2) '()))))

    ((struct_or_union_specifier)
     (let* ((is-union? (eq? (car res) 'union))
            (has-body? (>= (length res) 12))
            (pre-attrs (if (>= (length res) 3) (or (list-ref res 2) '()) '()))
            (tag-sym (if (>= (length res) 4) (list-ref res 3) #f))
            (fields (if has-body? (or (list-ref res 7) '()) #f))
            (post-attrs (if has-body? (or (list-ref res 11) '()) '()))
            (attrs (append pre-attrs post-attrs))
            (sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (if (symbol? tag-sym)
           (c99-register-var! env tag-sym (if is-union? 'tag-union 'tag-struct) sp))
       (%c99ds-ret ctx next-pos
                   (ast-with-span
                    (if (pair? attrs)
                        (list (if is-union? 'c-union 'c-struct) tag-sym fields attrs)
                        (list (if is-union? 'c-union 'c-struct) tag-sym fields))
                    sp))))

    ((enum_specifier)
     (let* ((tag-sym (list-ref res 3))
            (enums (if (>= (length res) 8) (or (list-ref res 7) '()) #f))
            (sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (if (symbol? tag-sym)
           (c99-register-var! env tag-sym 'tag-enum sp))
       (%c99ds-ret ctx next-pos
                   (ast-with-span (list 'c-enum tag-sym enums) sp))))

    ((enumerator)
     (let* ((ec-sym (let ((syms (%c99-flatten-tag-syms (car res))))
                      (if (pair? syms) (car syms) #f)))
            (opt-eq (cadr res))
            (val-expr (if (pair? opt-eq) (list-ref opt-eq 2) #f))
            (sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (if ec-sym
           (c99-register-var! env ec-sym 'enum-const sp))
       (%c99ds-ret ctx next-pos (list 'c-enumerator ec-sym val-expr))))

    ((explicit_declaration typedef_declaration)
     (let* ((specs (car res))
            (inits (or (cadr res) '()))
            (sp (%c99-make-span-from-pos env ctx pos next-pos))
            (is-td? (%c99-has-typedef-spec? specs))
            (decl-names (if (pair? inits) (%c99-extract-declarator-names inits) '())))
       (for-each
        (lambda (sym)
          (if is-td?
              (c99-register-typedef! env sym sp)
              (c99-register-var! env sym 'variable sp)))
        decl-names)
       (%c99ds-ret ctx next-pos
                   (ast-with-span (list (if is-td? 'c-typedef 'c-decl) specs inits) sp))))

    ((asm_template)
     (%c99ds-ret ctx next-pos (%c99-concat-c-str-cst res)))

    ((asm_operand)
     (let* ((opt-name (car res))
            (name-sym (if (pair? opt-name) (list-ref opt-name 2) #f))
            (cstr (list-ref res 1))
            (expr-node (list-ref res 4)))
       (%c99ds-ret ctx next-pos (list name-sym cstr expr-node))))

    ((asm_outputs asm_inputs)
     (%c99ds-ret ctx next-pos (cons 'c-asm-ops (or (list-ref res 2) '()))))

    ((asm_clobbers)
     (%c99ds-ret ctx next-pos (cons 'c-asm-clobs (or (list-ref res 2) '()))))

    ((asm_stmt)
     (let* ((quals (%c99-collect-attr-tokens (list-ref res 3)))
            (tpl (list-ref res 6))
            (opt-outs (list-ref res 7))
            (opt-ins (list-ref res 8))
            (opt-clobs (list-ref res 9))
            (outs (if (and (pair? opt-outs) (eq? (car opt-outs) 'c-asm-ops)) (cdr opt-outs) '()))
            (ins (if (and (pair? opt-ins) (eq? (car opt-ins) 'c-asm-ops)) (cdr opt-ins) '()))
            (clobs (if (and (pair? opt-clobs) (eq? (car opt-clobs) 'c-asm-clobs)) (cdr opt-clobs) '()))
            (vol? (if (or (null? outs)
                          (memq 'volatile quals)
                          (memq '__volatile quals)
                          (memq '__volatile__ quals))
                      #t #f)))
       (%c99ds-ret-span env ctx pos next-pos (list 'c-asm vol? tpl outs ins clobs))))

    ((top_asm_decl)
     (%c99ds-ret-span env ctx pos next-pos (list 'c-top-asm (list-ref res 5))))

    ((empty_external_decl)
     (%c99ds-ret-span env ctx pos next-pos '(c-empty-decl)))

    ((expr)
     (%c99ds-ret ctx next-pos (%c99-fold-binop-cst res env ctx pos next-pos)))

    ((assignment_operator)
     (%c99ds-ret ctx next-pos
                 (list 'c-assign-op (%c99-assign-str->sym (%c99-string-trim-right-ws (%c99-cst->string res))))))

    ((assignment_expr)
     (if (and (pair? res) (pair? (cdr res))
              (pair? (cadr res)) (eq? (caadr res) 'c-assign-op))
         (%c99ds-ret-span env ctx pos next-pos
                          (list 'c-assign (cadadr res) (car res) (list-ref res 3)))
         (%c99ds-ret ctx next-pos res)))

    ((conditional_expr)
     (if (and (pair? res) (= (length res) 2))
         (let ((opt-tail (cadr res)))
           (if (pair? opt-tail)
               (%c99ds-ret-span env ctx pos next-pos
                                (list 'c-ternary (car res) (list-ref opt-tail 2) (list-ref opt-tail 5)))
               (%c99ds-ret ctx next-pos (car res))))
         (%c99ds-ret ctx next-pos res)))

    ((cast_expr)
     (if (and (pair? res) (string? (car res)) (string=? (car res) "("))
         (%c99ds-ret-span env ctx pos next-pos (list 'c-cast (list-ref res 2) (list-ref res 6)))
         (%c99ds-ret ctx next-pos res)))

    ((unary_operator)
     (%c99ds-ret ctx next-pos
                 (list 'c-unop-tag (%c99-unop-str->sym (%c99-string-trim-right-ws (%c99-cst->string res))))))

    ((unary_expr)
     (let ((sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (%c99ds-ret
        ctx next-pos
        (cond
          ((and (pair? res) (string? (car res)) (string=? (car res) "&&"))
           (ast-with-span (list 'c-label-addr (list-ref res 2)) sp))
          ((and (pair? res) (string? (car res))
                (or (string=? (car res) "++") (string=? (car res) "--")))
           (ast-with-span (list 'c-unop (if (string=? (car res) "++") 'pre++ 'pre--) (list-ref res 2)) sp))
          ((and (pair? res) (pair? (car res)) (eq? (caar res) 'c-unop-tag))
           (ast-with-span (list 'c-unop (cadar res) (list-ref res 2)) sp))
          ((and (pair? res) (string? (car res)) (string=? (car res) "sizeof"))
           (if (= (length res) 9)
               (ast-with-span (list 'c-sizeof-type (list-ref res 5)) sp)
               (ast-with-span (list 'c-sizeof-expr (list-ref res 3)) sp)))
          ((and (pair? res) (string? (car res))
                (or (string=? (car res) "_Alignof")
                    (string=? (car res) "__alignof__")
                    (string=? (car res) "__alignof")))
           (if (= (length res) 9)
               (ast-with-span (list 'c-alignof-type (list-ref res 5)) sp)
               (ast-with-span (list 'c-alignof-expr (list-ref res 3)) sp)))
          ((and (pair? res) (string? (car res)) (string=? (car res) "__builtin_offsetof"))
           (ast-with-span (list 'c-offsetof (list-ref res 5) (list-ref res 8)) sp))
          ((and (pair? res) (string? (car res)) (string=? (car res) "__extension__"))
           (list-ref res 3))
          (else res)))))

    ((postfix_expr)
     (let ((sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (%c99ds-ret
        ctx next-pos
        (cond
          ((not (pair? res)) res)
          ((and (string? (car res)) (string=? (car res) "("))
           (let ((inits (list-ref res 7)))
             (ast-with-span (list 'c-compound-lit (list-ref res 2) (if (pair? inits) (car inits) '())) sp)))
          ((and (pair? (cdr res)) (string? (cadr res)))
           (let ((op (cadr res))
                 (base (car res)))
             (cond
               ((string=? op "[") (ast-with-span (list 'c-index base (list-ref res 3)) sp))
               ((string=? op "(")
                (let ((args (list-ref res 3)))
                  (ast-with-span (cons 'c-call (cons base (if (pair? args) args '()))) sp)))
               ((string=? op ".") (ast-with-span (list 'c-member base (list-ref res 3) #f) sp))
               ((string=? op "->") (ast-with-span (list 'c-member base (list-ref res 3) #t) sp))
               ((or (string=? op "++") (string=? op "--"))
                (ast-with-span (list 'c-unop (if (string=? op "++") 'post++ 'post--) base) sp))
               (else res))))
          (else res)))))

    ((primary_expr)
     (let ((sp (%c99-make-span-from-pos env ctx pos next-pos)))
       (%c99ds-ret
        ctx next-pos
        (cond
          ((and (pair? res) (string? (car res)) (string=? (car res) "__builtin_types_compatible_p"))
           (ast-with-span (list 'c-types-compat (list-ref res 5) (list-ref res 8)) sp))
          ((and (pair? res) (string? (car res)) (string=? (car res) "__builtin_va_arg"))
           (ast-with-span (list 'c-va-arg (list-ref res 5) (list-ref res 8)) sp))
          ((and (pair? res) (symbol? (car res)))
           (let* ((sym (car res))
                  (bid (c99-lookup-binding-id env sym)))
             (ast-with-span (list 'c-var-ref sym bid) sp)))
          ((and (pair? res)
                (ast-has-span? (car res))
                (eq? (car (ast-strip-span (car res))) 'c-const))
           (car res))
          ((and (pair? res) (string? (car res)) (string=? (car res) "("))
           (let ((inner (list-ref res 2)))
             (if (and (pair? (ast-strip-span inner))
                      (eq? (car (ast-strip-span inner)) 'c-block))
                 (ast-with-span (list 'c-stmt-expr inner) sp)
                 inner)))
          ((and (pair? res)
                (pair? (car res))
                (ast-has-span? (caar res))
                (eq? (car (ast-strip-span (caar res))) 'c-str))
           (%c99-merge-c-str-literals res env ctx pos next-pos))
          (else (ast-with-span res sp))))))

    ((selection_stmt)
     (let ((kw (car res)))
       (%c99ds-ret-span
        env ctx pos next-pos
        (if (string=? kw "if")
            (let ((opt-else (list-ref res 9)))
              (if (pair? opt-else)
                  (list 'c-if (list-ref res 5) (list-ref res 8) (list-ref opt-else 3))
                  (list 'c-if (list-ref res 5) (list-ref res 8))))
            (list 'c-switch (list-ref res 5) (list-ref res 8))))))

    ((iteration_stmt)
     (let ((kw (car res)))
       (%c99ds-ret-span
        env ctx pos next-pos
        (cond
          ((string=? kw "while")
           (list 'c-while (list-ref res 5) (list-ref res 8)))
          ((string=? kw "do")
           (list 'c-do-while (list-ref res 3) (list-ref res 9)))
          ((string=? kw "for")
           (let* ((c1 (list-ref res 5))
                  (c1-stripped (ast-strip-span c1))
                  (init-node (if (and (pair? c1-stripped)
                                      (memq (car c1-stripped) '(c-decl c-typedef)))
                                 c1
                                 (if (pair? c1) (car c1) #f)))
                  (cond-node (list-ref res 6))
                  (step-node (list-ref res 9))
                  (body-node (list-ref res 12)))
             (list 'c-for init-node cond-node step-node body-node)))
          (else (list 'c-iter res))))))

    ((jump_stmt)
     (let ((kw (car res)))
       (%c99ds-ret-span
        env ctx pos next-pos
        (cond
          ((string=? kw "goto")
           (let ((arg (list-ref res 3)))
             (if (and (string? arg) (string=? arg "*"))
                 (list 'c-computed-goto (list-ref res 5))
                 (list 'c-goto arg))))
          ((string=? kw "continue") '(c-continue))
          ((string=? kw "break") '(c-break))
          ((string=? kw "return") (list 'c-return (list-ref res 3)))
          (else (list 'c-jump res))))))

    ((labeled_stmt)
     (let ((head (car res)))
       (%c99ds-ret-span
        env ctx pos next-pos
        (cond
          ((and (string? head) (string=? head "case"))
           (list 'c-case (list-ref res 3) (list-ref res 6)))
          ((and (string? head) (string=? head "default"))
           (list 'c-default (list-ref res 5)))
          ((symbol? head)
           (c99-register-var! env head 'label)
           (list 'c-label head (list-ref res 4)))
          (else (list 'c-labeled res))))))

    ((expr_stmt)
     (%c99ds-ret-span env ctx pos next-pos (list 'c-expr-stmt (car res))))

    ((translation_unit)
     (%c99ds-ret-span env ctx pos next-pos (cons 'c-translation-unit (cadr res))))

    (else
     (%c99ds-ret ctx next-pos res))))

(define *c99ds-decorated-rules*
  '(typedef_name
    storage_class_specifier builtin_type_specifier type_qualifier function_specifier struct_or_union
    explicit_declaration_specifiers typedef_declaration_specifiers specifier_qualifier_list
    pointer direct_declarator declarator direct_abstract_declarator
    parameter_list parameter_type_list parameter_declaration
    typeof_specifier atomic_type_specifier alignment_specifier static_assert_decl
    generic_selection generic_assoc_list generic_association
    attr_arg gnu_attribute decl_asm_label init_declarator
    init_declarator_list typedef_init_declarator_list struct_declarator_list
    attr_arg_list asm_operand_list asm_clobber_list
    struct_declarator struct_declaration designator designation
    enumerator_list
    offsetof_designator_suffix offsetof_member_designator
    struct_or_union_specifier enum_specifier enumerator
    explicit_declaration typedef_declaration
    asm_template asm_operand asm_outputs asm_inputs asm_clobbers asm_stmt top_asm_decl empty_external_decl
    assignment_operator
    unary_operator
    selection_stmt iteration_stmt jump_stmt labeled_stmt))

(define (c99-emit-scheme-options)
  (list
   (cons 'prefix "c99ds-")
   (cons 'entry 'translation_unit)
   (cons 'extra-params '(env))
   (cons 'memo-mode 'all)
   (cons 'no-memo '(translation_unit initializer_list postfix_expr cast_expr expr assignment_expr conditional_expr
                    type_name abstract_declarator stmt_or_decl
                    logical_or_expr logical_and_expr inclusive_or_expr exclusive_or_expr and_expr
                    equality_expr relational_expr shift_expr additive_expr multiplicative_expr
                    unary_expr primary_expr constant_expr argument_expr_list initializer initializer_item expr_stmt
                    typedef_name ws ident_cont c99_keyword identifier constant string_literal typedef_init_declarator
                    storage_class_specifier builtin_type_specifier type_qualifier function_specifier
                    struct_or_union enumeration_constant type_qualifier_list identifier_list
                    unary_operator assignment_operator c99_punctuator c99_raw_token
                    float_constant integer_constant char_constant escape_seq
                    float_suffix integer_suffix decimal_exponent binary_exponent
                    line_comment block_comment pp_line
                    compound_stmt function_definition block_item
                    asm_qual offsetof_designator_suffix decl_asm_label))
   (cons 'force-lr '(direct_declarator direct_abstract_declarator))
   (cons 'force-memo '())
   (cons 'rule-decorator (cons "c99ds-decorate-rule" *c99ds-decorated-rules*))
   (cons 'overrides
         (list
          (cons 'ws "(c99ds-leaf-ws ctx env pos)")
          (cons 'ident_cont "(c99ds-leaf-ident-cont ctx env pos)")
          (cons 'c99_keyword "(c99ds-leaf-keyword ctx env pos)")
          (cons 'identifier "(c99ds-leaf-identifier ctx env pos)")
          (cons 'constant "(c99ds-leaf-constant ctx env pos)")
          (cons 'string_literal "(c99ds-leaf-string-literal ctx env pos)")
          (cons 'translation_unit "(c99ds-override-translation-unit ctx env pos)")
          (cons 'postfix_expr "(c99ds-override-postfix-expr ctx env pos)")
          (cons 'cast_expr "(c99ds-override-cast-expr ctx env pos)")
          (cons 'expr "(c99ds-override-expr ctx env pos)")
          (cons 'assignment_expr "(c99ds-override-assignment-expr ctx env pos)")
          (cons 'conditional_expr "(c99ds-override-conditional-expr ctx env pos)")
          (cons 'unary_expr "(c99ds-override-unary-expr ctx env pos)")
          (cons 'primary_expr "(c99ds-override-primary-expr ctx env pos)")
          (cons 'abstract_declarator "(c99ds-override-abstract-declarator ctx env pos)")
          (cons 'type_name "(c99ds-override-type-name ctx env pos)")
          (cons 'initializer_item "(c99ds-override-initializer-item ctx env pos)")
          (cons 'stmt_or_decl "(c99ds-override-stmt-or-decl ctx env pos)")
          (cons 'initializer "(c99ds-override-initializer ctx env pos)")
          (cons 'argument_expr_list "(c99ds-override-argument-expr-list ctx env pos)")
          (cons 'expr_stmt "(c99ds-override-expr-stmt ctx env pos)")
          (cons 'initializer_list "(c99ds-override-initializer-list ctx env pos)")
          (cons 'typedef_init_declarator "(c99ds-override-typedef-init-declarator ctx env pos)")
          (cons 'compound_stmt "(c99ds-override-compound-stmt ctx env pos)")
          (cons 'function_definition "(c99ds-override-function-definition ctx env pos)")
          (cons 'logical_or_expr "(c99ds-pratt-binop ctx env pos 1)")
          (cons 'logical_and_expr "(c99ds-pratt-binop ctx env pos 2)")
          (cons 'inclusive_or_expr "(c99ds-pratt-binop ctx env pos 3)")
          (cons 'exclusive_or_expr "(c99ds-pratt-binop ctx env pos 4)")
          (cons 'and_expr "(c99ds-pratt-binop ctx env pos 5)")
          (cons 'equality_expr "(c99ds-pratt-binop ctx env pos 6)")
          (cons 'relational_expr "(c99ds-pratt-binop ctx env pos 7)")
          (cons 'shift_expr "(c99ds-pratt-binop ctx env pos 8)")
          (cons 'additive_expr "(c99ds-pratt-binop ctx env pos 9)")
          (cons 'multiplicative_expr "(c99ds-pratt-binop ctx env pos 10)")))))

;;; -----------------------------------------------------------------------
;;; 6. Top-Level Parse API & Pretty Diagnostic Integration
;;; -----------------------------------------------------------------------

(define (%c99-get-cached-env filename src-text)
  (let ((cached (car *c99-cached-env-parser*)))
    (if cached
        (let ((env (car cached)))
          (c99-parse-env-scope-mgr-set! env (c99-make-init-scope-manager))
          (c99-parse-env-file-set! env filename)
          (c99-parse-env-text-set! env src-text)
          (c99-parse-env-line-starts-set! env (%c99-build-line-starts src-text))
          env)
        (let ((env (make-c99-parse-env filename)))
          (c99-parse-env-text-set! env src-text)
          (c99-parse-env-line-starts-set! env (%c99-build-line-starts src-text))
          (set-car! *c99-cached-env-parser* (cons env #t))
          env))))

(define (%c99ds-dispatch-entry entry-rule ctx env)
  (case entry-rule
    ((translation_unit) (c99ds-translation_unit ctx env 0))
    ((expr) (c99ds-expr ctx env 0))
    (else (error "Unknown C99 grammar entry rule" entry-rule))))

(define (%c99-validate-grammar-env!)
  (let ((env-path (guard (ex (else #f)) (get-environment-variable "PROTEUS_C99_GRAMMAR"))))
    (if (and (string? env-path) (> (string-length env-path) 0))
        (if (not (%c99-safe-grammar-path? env-path))
            (error "Unsafe PROTEUS_C99_GRAMMAR path rejected" env-path)
            (if (not (file-exists? env-path))
                (error "PROTEUS_C99_GRAMMAR file not found" env-path))))))

(define (%c99ds-run-with-env src-text filename entry-rule env)
  (%c99-validate-grammar-env!)
  (let* ((ctx (make-parse-context src-text))
         (txt-len (string-length src-text))
         (end-pos (%c99ds-dispatch-entry entry-rule ctx env)))
    (if (and end-pos (= end-pos txt-len))
        (let ((val (parse-ctx-res-val ctx)))
          (parse-ctx-release! ctx)
          (c99-parse-env-text-set! env "")
          (c99-parse-env-line-starts-set! env #f)
          val)
        (let* ((err-pos (parse-ctx-max-pos ctx))
               (ls (c99-parse-env-line-starts env))
               (lc (if (vector? ls)
                       (%c99-lookup-line-col ls txt-len err-pos)
                       (calc-line-col src-text err-pos)))
               (exp (parse-ctx-expected ctx))
               (sp (make-source-span filename (car lc) (cdr lc) (car lc) (cdr lc)
                                     #f (next-source-span-id!)))
               (msg (string-append "C99 syntax error near "
                                   (if (pair? exp) (car exp) "unexpected token")))
               (diag (make-diagnostic 'error "C99-PARSE-001" sp msg)))
          (diagnostic-register-source-string-force! filename src-text)
          (report-diagnostic diag)
          (parse-ctx-release! ctx)
          (c99-parse-env-text-set! env "")
          (c99-parse-env-line-starts-set! env #f)
          (raise (list 'c99-syntax-error msg sp exp "C99-PARSE-001"))))))

(define (%c99-run-entry-parser src-text filename entry-rule)
  (reset-alpha-symbol-counter!)
  (let ((env (%c99-get-cached-env filename src-text)))
    (%c99ds-run-with-env src-text filename entry-rule env)))

(define (parse-c99-string src-text . maybe-filename)
  (let ((fname (if (pair? maybe-filename) (car maybe-filename) "<c99-input>")))
    (%c99-run-entry-parser src-text fname 'translation_unit)))

(define (parse-c99-expr-string expr-text . maybe-filename)
  (let ((fname (if (pair? maybe-filename) (car maybe-filename) "<c99-expr>")))
    (%c99-run-entry-parser expr-text fname 'expr)))

(define (parse-c99-tokens tokens . maybe-filename)
  (let* ((fname (if (pair? maybe-filename)
                    (car maybe-filename)
                    (if (pair? tokens)
                        (span-file (c-token-span (car tokens)))
                        "<c99-tokens>")))
         (concat (c-concat-adjacent-string-tokens tokens))
         (src-str (c-tokens->source-string concat)))
    (parse-c99-string src-str fname)))

(define (parse-c99-preprocessed-string src-text . rest)
  (let* ((fname (if (pair? rest) (car rest) "<c99-input>"))
         (ctx   (if (and (pair? rest) (pair? (cdr rest)))
                    (cadr rest)
                    (make-default-cpp-context)))
         (pp-toks (cpp-preprocess-string src-text fname ctx)))
    (parse-c99-tokens pp-toks fname)))

(define (parse-c99-file filepath . maybe-cpp-ctx)
  (let* ((ctx (if (pair? maybe-cpp-ctx) (car maybe-cpp-ctx) (make-default-cpp-context)))
         (pp-toks (cpp-preprocess-file filepath ctx)))
    (parse-c99-tokens pp-toks filepath)))

;;; -----------------------------------------------------------------------
;;; 7. PCH Snapshot State Capture, Restoration & Incremental TU Parsing
;;; -----------------------------------------------------------------------

(define (%c99-only-eof-tokens? tokens)
  (let loop ((xs tokens))
    (cond
      ((null? xs) #t)
      ((eq? (c-token-kind (car xs)) 'eof) (loop (cdr xs)))
      (else #f))))

(define (%c99-clone-binding b)
  (make-binding (binding-id b)
                (binding-source-name b)
                (binding-unique-sym b)
                (binding-kind b)
                (binding-namespace b)
                (binding-scope-id b)
                (binding-storage-class b)
                (binding-type-attr b)
                (binding-visibility b)
                (binding-scope-set b)
                (binding-source-span b)))

(define (%c99-run-entry-parser-with-scope src-text filename entry-rule scope-mgr)
  (let ((env (%c99-get-cached-env filename src-text)))
    (c99-parse-env-scope-mgr-set! env scope-mgr)
    (%c99ds-run-with-env src-text filename entry-rule env)))

(define (c99-capture-parse-pch-state)
  (let* ((cached (car *c99-cached-env-parser*))
         (mgr (if cached
                  (c99-parse-env-scope-mgr (car cached))
                  (c99-make-init-scope-manager)))
         (root (scope-manager-root mgr)))
    (list 'c99-parse-pch-v1
          (cons 'alpha-counter (car *alpha-symbol-counter*))
          (cons 'binding-id-counter (car *binding-id-counter*))
          (cons 'hygiene-scope-counter (car *hygiene-scope-counter*))
          (cons 'scope-id-counter (car *scope-id-counter*))
          (cons 'root-id (scope-node-id root))
          (cons 'root-bindings
                (map (lambda (p) (cons (car p) (cdr p)))
                     (scope-node-bindings root)))
          (cons 'root-ns-bindings
                (map %c99-clone-binding (scope-node-ns-bindings root))))))

(define (c99-restore-parse-pch-state! pch-state)
  (if (or (not (pair? pch-state)) (not (eq? (car pch-state) 'c99-parse-pch-v1)))
      (error "Invalid C99 parse PCH state" pch-state))
  (let* ((alist (cdr pch-state))
         (alpha-c (cdr (assq 'alpha-counter alist)))
         (bind-c (cdr (assq 'binding-id-counter alist)))
         (hyg-c (cdr (assq 'hygiene-scope-counter alist)))
         (scope-c (cdr (assq 'scope-id-counter alist)))
         (root-id (cdr (assq 'root-id alist)))
         (raw-bs (cdr (assq 'root-bindings alist)))
         (raw-nbs (cdr (assq 'root-ns-bindings alist)))
         (cloned-bs (map (lambda (p) (cons (car p) (cdr p))) raw-bs))
         (cloned-nbs (map %c99-clone-binding raw-nbs))
         (fresh-root (list 'scope-node
                           #f
                           'top-level
                           (cons cloned-bs '())
                           (cons '() '())
                           (cons '() '())
                           root-id
                           (cons cloned-nbs '())
                           (cons '() '())))
         (fresh-mgr (list 'scope-manager fresh-root (cons fresh-root '()))))
    (reset-binding-registry!)
    (set-car! *alpha-symbol-counter* alpha-c)
    (set-car! *binding-id-counter* bind-c)
    (set-car! *hygiene-scope-counter* hyg-c)
    (set-car! *scope-id-counter* scope-c)
    (for-each register-binding! cloned-nbs)
    fresh-mgr))

(define (parse-c99-tokens-capturing-pch tokens . maybe-filename)
  (let* ((fname (if (pair? maybe-filename)
                    (car maybe-filename)
                    (if (pair? tokens)
                        (span-file (c-token-span (car tokens)))
                        "<c99-tokens>")))
         (ast
          (if (%c99-only-eof-tokens? tokens)
              (begin
                (reset-alpha-symbol-counter!)
                (%c99-get-cached-env fname "")
                '(c-translation-unit))
              (parse-c99-tokens tokens fname))))
    (cons ast (c99-capture-parse-pch-state))))

(define (parse-c99-tokens-with-pch tokens parse-pch-state . maybe-filename)
  (let* ((fname (if (pair? maybe-filename)
                    (car maybe-filename)
                    (if (pair? tokens)
                        (span-file (c-token-span (car tokens)))
                        "<c99-tokens>")))
         (fresh-mgr (c99-restore-parse-pch-state! parse-pch-state)))
    (if (%c99-only-eof-tokens? tokens)
        (let ((env (%c99-get-cached-env fname "")))
          (c99-parse-env-scope-mgr-set! env fresh-mgr)
          '(c-translation-unit))
        (let* ((concat (c-concat-adjacent-string-tokens tokens))
               (src-str (c-tokens->source-string concat)))
          (%c99-run-entry-parser-with-scope src-str fname 'translation_unit fresh-mgr)))))
