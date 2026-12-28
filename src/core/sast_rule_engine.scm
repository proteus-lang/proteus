;;; =======================================================================
;;; Proteus Compiler: Declarative S-Expression SAST Rule Engine
;;; Conforms to DSN-33-42 (§10.2, §10.5.1) & Issue #1316
;;; =======================================================================
;;; Provides:
;;;   - Zero-eval declarative S-expression rule schema & validator (CWE-94)
;;;   - Bounded Fuel / nesting / pack-size / rule-count gates (CWE-400)
;;;   - Safe external rule pack loader (.scm / .sast only, CWE-22)
;;;   - O(1) target-ir x head-tag index for single-walk O(N) fusion
;;;   - Proof-Guided Suppression (:suppress-if-sealed via *proof-seal-cap*)
;;;     and forged-seal rejection (PROOF-CWE-807, CWE-807 / CWE-345)
;;;
;;; Self-hosting constraints:
;;;   - Zero local/global set! (boxed cells only)
;;;   - Binary + and * only; 1- or 2-arg - only
;;;   - No dotted variadics, no first-class car/cdr, no eval/load
;;;   - Zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Rule Catalog Registration & Constants / Boxed State
;;; -----------------------------------------------------------------------

(register-sast-rule! 'SAST-RULE-001 "CWE-94"  "Rejected Unsafe or Malformed Declarative SAST Rule (Zero-Eval Gate)" "")
(register-sast-rule! 'SAST-RULE-002 "CWE-400" "Declarative SAST Rule Pack or Evaluation Budget Exceeded (Fail-Closed)" "")
(register-sast-rule! 'SAST-RULE-003 "CWE-22"  "Unsafe or Invalid External SAST Rule Pack Path" "")

(define *sast-rule-max-nesting* 16)
(define *sast-rule-max-pack-bytes* 262144)
(define *sast-rule-max-rules* 256)
(define *sast-rule-default-fuel* 50000)

(define *sast-rule-eval-fuel* (cons 50000 '()))
(define *sast-rule-fuel-rem* (cons 50000 '()))
(define *sast-rule-fuel-exhausted* (cons #f '()))
(define *sast-rule-list* (cons '() '()))
(define *sast-rule-count* (cons 0 '()))
;; ((target-ir . ((head-tag . (rule ...)) ...)) ...)
(define *sast-rule-index* (cons '() '()))
;; ((target-ir . count) ...)
(define *sast-rule-ir-counts* (cons '() '()))
(define *sast-rule-loaded-packs* (cons '() '()))
(define *sast-rule-reset-hook* (cons #f '()))
(define *sast-rule-reset-hooks* (cons '() '()))

(define (sast-add-reset-hook! proc)
  (if (and (procedure? proc) (not (memq proc (car *sast-rule-reset-hooks*))))
      (set-car! *sast-rule-reset-hooks* (cons proc (car *sast-rule-reset-hooks*))))
  #t)

(define *sast-rule-allowed-keys*
  '(id cwe severity target-ir head-tags :match :where :suppress-if-sealed message fix-hint))

(define *sast-rule-required-keys*
  '(id severity target-ir head-tags :match message))

(define *sast-rule-valid-severities*
  '(error warning note))

(define *sast-rule-valid-target-irs*
  '(c99-typed lir mir scheme wasm peg))

(define *sast-rule-allowed-predicates*
  '(type-is? ptr-type? const-int? const-< const-<= const-= const-> const->=
    str-lit? non-literal? tainted? secret? bounds-checked? sealed? in-loop? fact-has?
    same-var? sym-eq? sym-in? str-eq? str-contains? sizeof-ptr-arg?
    arity-> arity-= null-val?
    float-type? dst-array-overflow? src-array-overread? sizeof-ptr-mismatch? any-arg-fact?
    wasm-import-forbidden?))

(define (sast-rule-engine-reset!)
  (set-car! *sast-rule-list* '())
  (set-car! *sast-rule-count* 0)
  (set-car! *sast-rule-index* '())
  (set-car! *sast-rule-ir-counts* '())
  (set-car! *sast-rule-loaded-packs* '())
  (set-car! *sast-rule-fuel-rem* (car *sast-rule-eval-fuel*))
  (set-car! *sast-rule-fuel-exhausted* #f)
  (let ((hk (car *sast-rule-reset-hook*)))
    (if (procedure? hk) (hk)))
  (let hloop ((hs (car *sast-rule-reset-hooks*)))
    (if (pair? hs)
        (begin
          ((car hs))
          (hloop (cdr hs)))))
  #t)

(define (sast-set-eval-fuel! n)
  (if (and (integer? n) (>= n 0))
      (begin
        (set-car! *sast-rule-eval-fuel* n)
        (set-car! *sast-rule-fuel-rem* n)
        (set-car! *sast-rule-fuel-exhausted* #f)
        #t)
      #f))

(define (sast-reset-eval-fuel!)
  (set-car! *sast-rule-fuel-rem* (car *sast-rule-eval-fuel*))
  (set-car! *sast-rule-fuel-exhausted* #f)
  #t)

(define (sast-eval-fuel-remaining)
  (car *sast-rule-fuel-rem*))

(define (sast-rule-count)
  (car *sast-rule-count*))

(define (sast-rule-count-for-ir target-ir)
  (let ((hit (assq target-ir (car *sast-rule-ir-counts*))))
    (if hit (cdr hit) 0)))

(define (sast-has-rules-for-lir-or-mir?)
  (or (> (sast-rule-count-for-ir 'lir) 0)
      (> (sast-rule-count-for-ir 'mir) 0)))

(define (%sast-consume-fuel! node)
  (let ((rem (- (car *sast-rule-fuel-rem*) 1)))
    (if (<= rem 0)
        (begin
          (set-car! *sast-rule-fuel-rem* 0)
          (if (not (car *sast-rule-fuel-exhausted*))
              (begin
                (set-car! *sast-rule-fuel-exhausted* #t)
                (sast-report-violation!
                 'SAST-RULE-002 'error node
                 "Declarative SAST rule evaluation fuel exhausted (CWE-400 fail-closed)"
                 "Simplify rule patterns or raise evaluation fuel budget.")))
          #f)
        (begin
          (set-car! *sast-rule-fuel-rem* rem)
          #t))))

;;; -----------------------------------------------------------------------
;;; 2. Pure Data Helpers (No eval, No load, Proper-List Safe)
;;; -----------------------------------------------------------------------

(define (%sast-rule-proper-list? x)
  (cond
    ((null? x) #t)
    ((pair? x) (%sast-rule-proper-list? (cdr x)))
    (else #f)))

(define (%sast-rule-depth-ok? x max-d)
  (let loop ((node x) (d 0))
    (cond
      ((> d max-d) #f)
      ((pair? node)
       (and (loop (car node) (+ d 1))
            (loop (cdr node) d)))
      ((vector? node)
       (let ((len (vector-length node)))
         (let vloop ((i 0))
           (if (>= i len)
               #t
               (if (loop (vector-ref node i) (+ d 1))
                   (vloop (+ i 1))
                   #f)))))
      (else #t))))

(define (%sast-rule-plain-datum? x)
  (cond
    ((null? x) #t)
    ((boolean? x) #t)
    ((integer? x) #t)
    ((string? x) #t)
    ((symbol? x) #t)
    ((char? x) #t)
    ((pair? x)
     (and (%sast-rule-plain-datum? (car x))
          (%sast-rule-plain-datum? (cdr x))))
    (else #f)))

(define (%sast-rule-id-char-ok? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 65) (<= c 90))   ; A-Z
        (and (>= c 97) (<= c 122))  ; a-z
        (and (>= c 48) (<= c 57))   ; 0-9
        (char=? ch #\_)
        (char=? ch #\-)
        (char=? ch #\.)
        (char=? ch #\:))))

(define (%sast-rule-valid-id-str? s)
  (and (string? s)
       (let ((len (string-length s)))
         (and (> len 0)
              (<= len 64)
              (let loop ((i 0))
                (if (>= i len)
                    #t
                    (if (%sast-rule-id-char-ok? (string-ref s i))
                        (loop (+ i 1))
                        #f)))))))

(define (%sast-rule-pvar? x)
  (and (symbol? x)
       (let ((s (symbol->string x)))
         (and (> (string-length s) 1)
              (char=? (string-ref s 0) #\?)))))

(define (%sast-rule-attr-sym? x)
  (and (symbol? x)
       (let ((s (symbol->string x)))
         (and (> (string-length s) 1)
              (char=? (string-ref s 0) #\:)))))

(define (%sast-rule-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) #t)
      ((< hlen nlen) #f)
      (else
       (let outer ((i 0))
         (if (> (+ i nlen) hlen)
             #f
             (let inner ((j 0))
               (if (= j nlen)
                   #t
                   (if (char=? (string-ref hay (+ i j)) (string-ref needle j))
                       (inner (+ j 1))
                       (outer (+ i 1)))))))))))

(define (%sast-rule-sanitize-str s max-len)
  (let* ((raw-len (string-length s))
         (lim (if (< raw-len max-len) raw-len max-len))
         (p (open-output-string)))
    (let loop ((i 0))
      (if (< i lim)
          (let* ((ch (string-ref s i))
                 (code (char->integer ch)))
            (if (or (< code 32) (= code 127))
                (display " " p)
                (display ch p))
            (loop (+ i 1)))))
    (get-output-string p)))

(define (%sast-rule-val-to-short-str v)
  (let* ((u (%sast-rule-unwrap-casts v))
         (raw (cond
                ((symbol? u) (symbol->string u))
                ((string? u) u)
                ((integer? u) (number->string u))
                ((boolean? u) (if u "#t" "#f"))
                ((and (pair? u) (eq? (car u) 'c-const-val) (pair? (cdr u)) (integer? (cadr u)))
                 (number->string (cadr u)))
                ((and (pair? u) (eq? (car u) 'c-int) (pair? (cdr u)) (integer? (cadr u)))
                 (number->string (cadr u)))
                ((and (pair? u) (memq (car u) '(c-var-ref c-fn-ref)) (pair? (cdr u)) (symbol? (cadr u)))
                 (symbol->string (cadr u)))
                ((and (pair? u) (memq (car u) '(c-str c-str-val)) (pair? (cdr u)) (string? (cadr u)))
                 (cadr u))
                (else
                 (let ((p (open-output-string)))
                   (write u p)
                   (get-output-string p))))))
    (%sast-rule-sanitize-str raw 128)))

(define (%sast-rule-append-all a b)
  (if (null? a)
      b
      (cons (car a) (%sast-rule-append-all (cdr a) b))))

;;; -----------------------------------------------------------------------
;;; 3. Strict Zero-Eval Schema Validator (CWE-94 & CWE-400)
;;; -----------------------------------------------------------------------

(define (%sast-rule-reject! code form msg help-str)
  (sast-report-violation! code 'error form msg help-str)
  #f)

(define (%sast-validate-match-pattern? pat)
  (cond
    ((symbol? pat) #t)
    ((integer? pat) #t)
    ((string? pat) #t)
    ((boolean? pat) #t)
    ((null? pat) #t)
    ((pair? pat)
     (if (not (%sast-rule-proper-list? pat))
         #f
         (let ((head (car pat)))
           (cond
             ((eq? head 'or)
              (let ((alts (cdr pat)))
                (and (pair? alts)
                     (pair? (cdr alts))
                     (let loop ((xs alts))
                       (if (null? xs)
                           #t
                           (if (%sast-validate-match-pattern? (car xs))
                               (loop (cdr xs))
                               #f))))))
             (else
              ;; '...' is allowed ONLY as the very last element with >= 1 preceding element
              (let loop ((xs pat) (count 0))
                (cond
                  ((null? xs) #t)
                  ((eq? (car xs) '...)
                   (and (> count 0) (null? (cdr xs))))
                  ((%sast-validate-match-pattern? (car xs))
                   (loop (cdr xs) (+ count 1)))
                  (else #f))))))))
    (else #f)))

(define (%sast-validate-where-expr? expr)
  (cond
    ((boolean? expr) #t)
    ((integer? expr) #t)
    ((string? expr) #t)
    ((%sast-rule-pvar? expr) #t)
    ((%sast-rule-attr-sym? expr) #t)
    ((pair? expr)
     (if (not (%sast-rule-proper-list? expr))
         #f
         (let ((head (car expr))
               (args (cdr expr)))
           (cond
             ((eq? head 'quote)
              (and (pair? args)
                   (null? (cdr args))
                   (%sast-rule-plain-datum? (car args))))
             ((memq head '(and or))
              (let loop ((xs args))
                (if (null? xs)
                    #t
                    (if (%sast-validate-where-expr? (car xs))
                        (loop (cdr xs))
                        #f))))
             ((eq? head 'not)
              (and (pair? args)
                   (null? (cdr args))
                   (%sast-validate-where-expr? (car args))))
             ((and (symbol? head) (memq head *sast-rule-allowed-predicates*))
              (let loop ((xs args))
                (if (null? xs)
                    #t
                    (if (%sast-validate-where-expr? (car xs))
                        (loop (cdr xs))
                        #f))))
             (else #f)))))
    (else #f)))

(define (%sast-validate-head-tags val)
  (cond
    ((eq? val '*) '(*))
    ((and (pair? val) (%sast-rule-proper-list? val))
     (let loop ((xs val))
       (cond
         ((null? xs) val)
         ((symbol? (car xs)) (loop (cdr xs)))
         (else #f))))
    (else #f)))

(define (%sast-validate-suppress-attrs val)
  (cond
    ((not val) '())
    ((null? val) '())
    ((%sast-rule-attr-sym? val) (list val))
    ((and (pair? val) (%sast-rule-proper-list? val))
     (let loop ((xs val))
       (cond
         ((null? xs) val)
         ((%sast-rule-attr-sym? (car xs)) (loop (cdr xs)))
         (else #f))))
    (else #f)))

(define (sast-validate-rule-form form)
  (cond
    ((not (%sast-rule-depth-ok? form *sast-rule-max-nesting*))
     (%sast-rule-reject!
      'SAST-RULE-002 form
      "Declarative SAST rule exceeds maximum nesting depth (16)"
      "Flatten rule :match/:where expressions to nesting depth <= 16."))
    ((not (and (pair? form)
               (%sast-rule-proper-list? form)
               (eq? (car form) 'sast-rule)))
     (%sast-rule-reject!
      'SAST-RULE-001 form
      "Invalid top-level form in declarative SAST rule pack (expected (sast-rule ...))"
      "Remove arbitrary Scheme expressions; rule packs are pure data (zero eval)."))
    (else
     (let ((clauses (cdr form)))
       (let collect ((cs clauses) (seen '()) (fields '()))
         (if (null? cs)
             (let check-req ((rs *sast-rule-required-keys*))
               (if (pair? rs)
                   (if (not (memq (car rs) seen))
                       (%sast-rule-reject!
                        'SAST-RULE-001 form
                        (string-append "Missing required clause in sast-rule: "
                                       (symbol->string (car rs)))
                        "Include id, severity, target-ir, head-tags, :match, and message.")
                       (check-req (cdr rs)))
                   (let* ((raw-id (cdr (assq 'id fields)))
                          (id-str (cond
                                    ((string? raw-id) raw-id)
                                    ((symbol? raw-id) (symbol->string raw-id))
                                    (else "")))
                          (cwe-pair (assq 'cwe fields))
                          (raw-cwe (if cwe-pair (cdr cwe-pair) ""))
                          (raw-sev (cdr (assq 'severity fields)))
                          (raw-ir (cdr (assq 'target-ir fields)))
                          (raw-tags (cdr (assq 'head-tags fields)))
                          (norm-tags (%sast-validate-head-tags raw-tags))
                          (raw-match (cdr (assq ':match fields)))
                          (where-pair (assq ':where fields))
                          (raw-where (if where-pair (cdr where-pair) #t))
                          (sup-pair (assq ':suppress-if-sealed fields))
                          (raw-sup (if sup-pair (cdr sup-pair) #f))
                          (norm-sup (%sast-validate-suppress-attrs raw-sup))
                          (raw-msg (cdr (assq 'message fields)))
                          (hint-pair (assq 'fix-hint fields))
                          (raw-hint (if hint-pair (cdr hint-pair) #f)))
                     (cond
                       ((not (%sast-rule-valid-id-str? id-str))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule id (must be 1..64 ASCII [A-Za-z0-9_.-:])"
                         "Use a valid rule identifier such as \"SAST-CUSTOM-001\"."))
                       ((not (string? raw-cwe))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule cwe clause (expected string)"
                         "Provide a CWE identifier string such as \"CWE-120\"."))
                       ((not (memq raw-sev *sast-rule-valid-severities*))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule severity (expected error, warning, or note)"
                         "Set (severity error|warning|note)."))
                       ((not (memq raw-ir *sast-rule-valid-target-irs*))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule target-ir (expected c99-typed, lir, mir, scheme, wasm, or peg)"
                         "Set (target-ir c99-typed|lir|mir|scheme|wasm|peg)."))
                       ((not norm-tags)
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule head-tags (expected * or non-empty list of symbols)"
                         "Set (head-tags (c-call)) or (head-tags *)."))
                       ((not (%sast-validate-match-pattern? raw-match))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid or unsafe sast-rule :match pattern"
                         "Use pure data S-expression patterns; '...' is allowed only at list tail."))
                       ((not (%sast-validate-where-expr? raw-where))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Unsafe or unknown predicate in sast-rule :where clause (zero-eval gate)"
                         "Use only built-in safe predicates (and/or/not/const-int?/tainted?/sealed?/etc.)."))
                       ((not norm-sup)
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule :suppress-if-sealed attribute list"
                         "Use keyword attributes such as (:suppress-if-sealed :bounds-checked)."))
                       ((not (and (string? raw-msg)
                                  (> (string-length raw-msg) 0)
                                  (<= (string-length raw-msg) 512)))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule message (expected non-empty string <= 512 chars)"
                         "Provide a concise diagnostic message string."))
                       ((and raw-hint
                             (not (if (string? raw-hint)
                                      (<= (string-length raw-hint) 512)
                                      (%sast-rule-plain-datum? raw-hint))))
                        (%sast-rule-reject!
                         'SAST-RULE-001 form
                         "Invalid sast-rule fix-hint (expected string <= 512 chars or plain S-expr)"
                         "Provide a string help hint or pure data patch S-expression."))
                       (else
                        (vector (string->symbol id-str)
                                raw-cwe
                                raw-sev
                                raw-ir
                                norm-tags
                                raw-match
                                raw-where
                                norm-sup
                                raw-msg
                                raw-hint))))))
             (let ((cl (car cs)))
               (cond
                 ((not (and (pair? cl)
                            (%sast-rule-proper-list? cl)
                            (>= (length cl) 2)
                            (symbol? (car cl))))
                  (%sast-rule-reject!
                   'SAST-RULE-001 cl
                   "Malformed clause in sast-rule (expected (key value))"
                   "Use (key value) clauses with allowed keys."))
                 ((not (memq (car cl) *sast-rule-allowed-keys*))
                  (%sast-rule-reject!
                   'SAST-RULE-001 cl
                   (string-append "Unknown or disallowed key in sast-rule: "
                                  (symbol->string (car cl)))
                   "Use only allowed declarative sast-rule keys."))
                 ((memq (car cl) seen)
                  (%sast-rule-reject!
                   'SAST-RULE-001 cl
                   (string-append "Duplicate key in sast-rule: "
                                  (symbol->string (car cl)))
                   "Specify each sast-rule clause at most once."))
                 ((and (eq? (car cl) ':suppress-if-sealed) (> (length cl) 2))
                  (collect (cdr cs)
                           (cons (car cl) seen)
                           (cons (cons (car cl) (cdr cl)) fields)))
                 ((= (length cl) 2)
                  (collect (cdr cs)
                           (cons (car cl) seen)
                           (cons (cons (car cl) (cadr cl)) fields)))
                 (else
                  (%sast-rule-reject!
                   'SAST-RULE-001 cl
                   (string-append "Clause expects exactly 1 value: "
                                  (symbol->string (car cl)))
                   "Supply a single value for this sast-rule clause."))))))))))

;;; -----------------------------------------------------------------------
;;; 4. Registration, O(1) head-tag Indexing & External Rule Pack Loader
;;; -----------------------------------------------------------------------

(define (%sast-index-add-tag! ir-entry tag rule)
  (let* ((tags (cdr ir-entry))
         (hit (assq tag tags)))
    (if hit
        (set-cdr! hit (append (cdr hit) (list rule)))
        (set-cdr! ir-entry (cons (cons tag (list rule)) tags)))))

(define (%sast-ir-count-inc! target-ir)
  (let ((hit (assq target-ir (car *sast-rule-ir-counts*))))
    (if hit
        (set-cdr! hit (+ (cdr hit) 1))
        (set-car! *sast-rule-ir-counts*
                  (cons (cons target-ir 1) (car *sast-rule-ir-counts*))))))

(define (%sast-commit-rule-vec! rule-vec)
  (let* ((id-sym (vector-ref rule-vec 0))
         (cwe-str (vector-ref rule-vec 1))
         (target-ir (vector-ref rule-vec 3))
         (head-tags (vector-ref rule-vec 4))
         (msg-str (vector-ref rule-vec 8))
         (ir-hit (assq target-ir (car *sast-rule-index*)))
         (ir-entry (if ir-hit
                       ir-hit
                       (let ((e (cons target-ir '())))
                         (set-car! *sast-rule-index* (cons e (car *sast-rule-index*)))
                         e))))
    (set-car! *sast-rule-list* (append (car *sast-rule-list*) (list rule-vec)))
    (set-car! *sast-rule-count* (+ (car *sast-rule-count*) 1))
    (%sast-ir-count-inc! target-ir)
    (let tloop ((ts head-tags))
      (if (pair? ts)
          (begin
            (%sast-index-add-tag! ir-entry (car ts) rule-vec)
            (tloop (cdr ts)))))
    (register-sast-rule! id-sym cwe-str msg-str "")
    rule-vec))

(define (sast-register-declarative-rule! form)
  (if (>= (car *sast-rule-count*) *sast-rule-max-rules*)
      (%sast-rule-reject!
       'SAST-RULE-002 form
       "Declarative SAST rule count limit exceeded (256 rules max)"
       "Reduce the number of registered SAST rules.")
      (let ((vec (sast-validate-rule-form form)))
        (if vec
            (%sast-commit-rule-vec! vec)
            #f))))

(define-syntax define-sast-rule
  (syntax-rules ()
    ((define-sast-rule clause ...)
     (sast-register-declarative-rule! '(sast-rule clause ...)))))

(define (sast-rules-for-head-tag target-ir head-tag)
  (let ((ir-hit (assq target-ir (car *sast-rule-index*))))
    (if (not ir-hit)
        '()
        (let* ((tags (cdr ir-hit))
               (exact-hit (if (symbol? head-tag) (assq head-tag tags) #f))
               (wild-hit (assq '* tags))
               (exact-rules (if exact-hit (cdr exact-hit) '()))
               (wild-rules (if wild-hit (cdr wild-hit) '())))
          (cond
            ((null? wild-rules) exact-rules)
            ((null? exact-rules) wild-rules)
            ((eq? head-tag '*) wild-rules)
            (else (%sast-rule-append-all exact-rules wild-rules)))))))

(define (sast-safe-rule-pack-path? path)
  (and (string? path)
       (> (string-length path) 0)
       (diagnostic-safe-output-path? path)
       (or (string-ends-with? path ".scm")
           (string-ends-with? path ".sast"))))

(define (%sast-read-bounded-file path max-bytes)
  (let ((p (guard (ex (else #f)) (open-input-file path))))
    (if (not p)
        (list 'err 'io)
        (let ((out (open-output-string)))
          (let loop ((n 0))
            (let ((ch (guard (ex (else 'read-err)) (read-char p))))
              (cond
                ((eq? ch 'read-err)
                 (close-input-port p)
                 (list 'err 'io))
                ((eof-object? ch)
                 (close-input-port p)
                 (list 'ok (get-output-string out)))
                ((>= n max-bytes)
                 (close-input-port p)
                 (list 'err 'too-large))
                (else
                 (display ch out)
                 (loop (+ n 1))))))))))

(define (%sast-parse-rule-forms content max-forms)
  (let ((sp (open-input-string content)))
    (let loop ((acc '()) (n 0))
      (let ((form (guard (ex (else 'parse-err)) (read sp))))
        (cond
          ((eq? form 'parse-err)
           (list 'err 'parse))
          ((eof-object? form)
           (list 'ok (reverse acc)))
          ((>= n max-forms)
           (list 'err 'too-many))
          (else
           (loop (cons form acc) (+ n 1))))))))

(define (sast-load-rule-pack! path)
  (cond
    ((not (sast-safe-rule-pack-path? path))
     (%sast-rule-reject!
      'SAST-RULE-003 path
      "Unsafe or invalid external SAST rule pack path (CWE-22; expected safe .scm/.sast)"
      "Pass a relative or safe absolute path ending in .scm or .sast without '..' or NUL."))
    ((not (file-exists? path))
     (%sast-rule-reject!
      'SAST-RULE-003 path
      (string-append "External SAST rule pack file not found: " path)
      "Verify the path passed to --sast-rules exists and is readable."))
    (else
     (let ((read-res (%sast-read-bounded-file path *sast-rule-max-pack-bytes*)))
       (cond
         ((and (eq? (car read-res) 'err) (eq? (cadr read-res) 'too-large))
          (%sast-rule-reject!
           'SAST-RULE-002 path
           "External SAST rule pack exceeds maximum size of 256 KiB (CWE-400)"
           "Split or shrink rule pack below 262144 bytes."))
         ((not (eq? (car read-res) 'ok))
          (%sast-rule-reject!
           'SAST-RULE-003 path
           (string-append "Failed to read external SAST rule pack: " path)
           "Check file permissions and encoding."))
         (else
          (let ((parse-res (%sast-parse-rule-forms (cadr read-res) *sast-rule-max-rules*)))
            (cond
              ((and (eq? (car parse-res) 'err) (eq? (cadr parse-res) 'too-many))
               (%sast-rule-reject!
                'SAST-RULE-002 path
                "External SAST rule pack exceeds maximum rule count (256 rules)"
                "Reduce number of (sast-rule ...) forms in the rule pack."))
              ((not (eq? (car parse-res) 'ok))
               (%sast-rule-reject!
                'SAST-RULE-001 path
                "Malformed S-expression syntax in external SAST rule pack"
                "Ensure the rule pack contains well-formed (sast-rule ...) S-expressions."))
              (else
               ;; Atomic validation: validate ALL forms before committing ANY rule
               (let ((forms (cadr parse-res)))
                 (let vloop ((fs forms) (acc '()))
                   (if (null? fs)
                       (let ((validated (reverse acc)))
                         (if (> (+ (car *sast-rule-count*) (length validated)) *sast-rule-max-rules*)
                             (%sast-rule-reject!
                              'SAST-RULE-002 path
                              "Total registered SAST rules would exceed limit (256 rules)"
                              "Reduce the number of loaded rule packs or rules.")
                             (begin
                               (for-each %sast-commit-rule-vec! validated)
                               (set-car! *sast-rule-loaded-packs*
                                         (cons path (car *sast-rule-loaded-packs*)))
                               #t)))
                       (let ((vec (sast-validate-rule-form (car fs))))
                         (if vec
                             (vloop (cdr fs) (cons vec acc))
                             #f))))))))))))))

;;; -----------------------------------------------------------------------
;;; 5. C99 / IR Node Inspection & Fuel-Bounded Pattern Matcher
;;; -----------------------------------------------------------------------

(define (%sast-rule-unwrap node)
  (cond
    ((not (pair? node)) node)
    ((and (eq? (car node) 'c-typed) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-rule-unwrap (caddr node)))
    ((and (eq? (car node) 'c-span) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-rule-unwrap (caddr node)))
    (else node)))

(define (%sast-rule-node-type node)
  (cond
    ((not (pair? node)) #f)
    ((and (eq? (car node) 'c-typed) (pair? (cdr node)))
     (cadr node))
    ((and (eq? (car node) 'c-span) (pair? (cdr node)) (pair? (cddr node)))
     (%sast-rule-node-type (caddr node)))
    (else #f)))

(define (%sast-rule-const-int node)
  (let ((u (%sast-rule-unwrap node)))
    (cond
      ((integer? u) u)
      ((and (pair? u) (eq? (car u) 'c-const-val) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-int) (pair? (cdr u)) (integer? (cadr u)))
       (cadr u))
      ((and (pair? u) (eq? (car u) 'c-unop) (pair? (cdr u)) (memq (cadr u) '(- neg)) (pair? (cddr u)))
       (let ((inner (%sast-rule-const-int (caddr u))))
         (if (integer? inner) (- 0 inner) #f)))
      ((and (pair? u) (memq (car u) '(c-cast c-implicit-cast)) (pair? (cdr u)) (pair? (cddr u)))
       (%sast-rule-const-int (caddr u)))
      (else #f))))

(define (%sast-rule-unwrap-casts node)
  (cond
    ((not (pair? node)) node)
    ((and (memq (car node) '(c-typed c-span c-implicit-cast c-cast))
          (pair? (cdr node))
          (pair? (cddr node)))
     (%sast-rule-unwrap-casts (caddr node)))
    (else node)))

(define (%sast-rule-unwrap-implicit node)
  (cond
    ((not (pair? node)) node)
    ((and (memq (car node) '(c-typed c-span c-implicit-cast))
          (pair? (cdr node))
          (pair? (cddr node)))
     (%sast-rule-unwrap-implicit (caddr node)))
    (else node)))

(define (%sast-rule-var-sym node)
  (let ((u (%sast-rule-unwrap-casts node)))
    (cond
      ((symbol? u) u)
      ((and (pair? u) (memq (car u) '(c-var-ref c-fn-ref)) (pair? (cdr u)) (symbol? (cadr u)))
       (cadr u))
      (else #f))))

(define (%sast-rule-str-lit? node)
  (let ((u (%sast-rule-unwrap node)))
    (or (string? u)
        (and (pair? u) (memq (car u) '(c-str c-str-val))))))

(define (%sast-rule-strip-trailing-span xs)
  (if (not (pair? xs))
      xs
      (let loop ((cur xs) (acc '()))
        (cond
          ((null? cur) (reverse acc))
          ((and (null? (cdr cur)) (source-span? (car cur)))
           (reverse acc))
          (else
           (loop (cdr cur) (cons (car cur) acc)))))))

(define (%sast-rule-same-binding? a b)
  (let ((ua (%sast-rule-unwrap a))
        (ub (%sast-rule-unwrap b)))
    (or (equal? ua ub)
        (let ((sa (%sast-rule-var-sym ua))
              (sb (%sast-rule-var-sym ub)))
          (and sa sb (eq? sa sb))))))

(define (sast-match-pattern pat node env)
  (if (not (%sast-consume-fuel! node))
      #f
      (cond
        ((eq? pat '_) env)
        ((%sast-rule-pvar? pat)
         (let ((hit (assq pat env)))
           (if hit
               (if (%sast-rule-same-binding? (cdr hit) node) env #f)
               (cons (cons pat node) env))))
        ((and (pair? pat) (eq? (car pat) 'or))
         (let loop ((alts (cdr pat)))
           (if (null? alts)
               #f
               (let ((res (sast-match-pattern (car alts) node env)))
                 (if res res (loop (cdr alts)))))))
        ((pair? pat)
         (let* ((phead (car pat))
                (target (cond
                          ((memq phead '(c-typed c-span c-implicit-cast c-cast))
                           node)
                          ((memq phead '(c-call c-binop))
                           (%sast-rule-unwrap-casts node))
                          (else
                           (%sast-rule-unwrap-implicit node)))))
           (if (not (pair? target))
               #f
               (let ((tlist (if (and (eq? (car target) 'c-call)
                                     (pair? (cdr target)))
                                (%sast-rule-strip-trailing-span target)
                                target)))
                 ;; Handle normalized c-call args list when pattern uses (c-call fn arg1 ...)
                 (let mlist ((ps pat) (ns tlist) (cur-env env))
                   (cond
                     ((null? ps)
                      (if (null? ns) cur-env #f))
                     ((and (pair? ps)
                           (pair? (cdr ps))
                           (eq? (cadr ps) '...)
                           (null? (cddr ps)))
                      (let ((tail-pat (car ps)))
                        (cond
                          ((not (%sast-rule-proper-list? ns)) #f)
                          ((eq? tail-pat '_) cur-env)
                          ((%sast-rule-pvar? tail-pat)
                           (let ((hit (assq tail-pat cur-env)))
                             (if hit
                                 (if (equal? (cdr hit) ns) cur-env #f)
                                 (cons (cons tail-pat ns) cur-env))))
                          (else
                           (let rloop ((rem ns) (renv cur-env))
                             (if (null? rem)
                                 renv
                                 (let ((nenv (sast-match-pattern tail-pat (car rem) renv)))
                                   (if nenv (rloop (cdr rem) nenv) #f))))))))
                     ((not (pair? ns)) #f)
                     (else
                      (let ((nenv (sast-match-pattern (car ps) (car ns) cur-env)))
                        (if nenv
                            (mlist (cdr ps) (cdr ns) nenv)
                            #f)))))))))
        ((symbol? pat)
         (let ((u (%sast-rule-unwrap node)))
           (if (and (symbol? u) (eq? pat u)) env #f)))
        ((integer? pat)
         (let ((iv (%sast-rule-const-int node)))
           (if (and (integer? iv) (= pat iv)) env #f)))
        ((string? pat)
         (let ((u (%sast-rule-unwrap node)))
           (if (and (string? u) (string=? pat u)) env #f)))
        ((boolean? pat)
         (let ((u (%sast-rule-unwrap node)))
           (if (eq? pat u) env #f)))
        ((null? pat)
         (let ((u (%sast-rule-unwrap node)))
           (if (null? u) env #f)))
        (else #f))))

;;; -----------------------------------------------------------------------
;;; 6. Safe Fixed-Allowlist Predicate Evaluator (Zero eval)
;;; -----------------------------------------------------------------------

(define (%sast-eval-arg arg env)
  (cond
    ((%sast-rule-pvar? arg)
     (let ((hit (assq arg env)))
       (if hit (cdr hit) #f)))
    ((and (pair? arg) (eq? (car arg) 'quote) (pair? (cdr arg)))
     (cadr arg))
    (else arg)))

(define (%sast-ctx-get ctx key default)
  (let ((hit (assq key ctx)))
    (if hit (cdr hit) default)))

(define (%sast-seals-have-attr? seals attr)
  (let loop ((ss seals))
    (if (null? ss)
        #f
        (if (proof-seal-has-attr? (car ss) attr)
            #t
            (loop (cdr ss))))))

(define (%sast-expr-has-tainted-var? node t-vars depth)
  (cond
    ((or (null? t-vars) (> depth 16)) #f)
    ((not (pair? node)) #f)
    ((and (eq? (car node) 'c-var-ref) (pair? (cdr node)) (symbol? (cadr node)))
     (if (memq (cadr node) t-vars) #t #f))
    (else
     (or (%sast-expr-has-tainted-var? (car node) t-vars (+ depth 1))
         (%sast-expr-has-tainted-var? (cdr node) t-vars (+ depth 1))))))

(define (%sast-eval-node-tainted? val ctx)
  (let ((t-regs (%sast-ctx-get ctx 'tainted-regs '()))
        (t-vars (%sast-ctx-get ctx 'tainted-vars '())))
    (or (and (pair? t-regs) (%sast-form-uses-tainted? val t-regs))
        (let ((vs (%sast-rule-var-sym val)))
          (and vs (pair? t-vars) (memq vs t-vars) #t))
        (and (pair? t-vars) (%sast-expr-has-tainted-var? val t-vars 0)))))

(define (%sast-eval-node-secret? val ctx)
  (if (eq? val '%flags)
      (if (%sast-ctx-get ctx 'flags-secret? #f) #t #f)
      (let ((s-regs (%sast-ctx-get ctx 'secret-regs '())))
        (and (pair? s-regs) (%sast-form-uses-tainted? val s-regs)))))

(define (%sast-eval-node-bounds-checked? val ctx)
  (if (%sast-seals-have-attr? (%sast-ctx-get ctx 'seals '()) ':bounds-checked)
      #t
      (let ((c-regs (%sast-ctx-get ctx 'checked-regs '()))
            (t-regs (%sast-ctx-get ctx 'tainted-regs '())))
        (cond
          ((null? c-regs) #f)
          ((and (pair? val) (eq? (car val) '%mem) (pair? (cdr val)))
           (let ((base (cadr val))
                 (off (if (pair? (cddr val)) (caddr val) 0)))
             (and (or (not (%sast-form-uses-tainted? base t-regs))
                      (%sast-form-uses-tainted? base c-regs))
                  (or (not (%sast-form-uses-tainted? off t-regs))
                      (%sast-form-uses-tainted? off c-regs))
                  (or (%sast-form-uses-tainted? base c-regs)
                      (%sast-form-uses-tainted? off c-regs)))))
          (else
           (%sast-form-uses-tainted? val c-regs))))))

(define (%sast-ptr-type? ty)
  (or (eq? ty 'ptr)
      (and (pair? ty) (memq (car ty) '(c-ptr ptr *)))))

(define (%sast-type-matches? actual expected)
  (cond
    ((not actual) #f)
    ((eq? actual expected) #t)
    ((and (pair? actual) (symbol? expected))
     (eq? (car actual) expected))
    (else (equal? actual expected))))

(define (%sast-fact-has? tag var ctx)
  (let ((facts (%sast-ctx-get ctx 'facts '()))
        (vs (%sast-rule-var-sym var)))
    (if (or (null? facts) (not vs))
        #f
        (let ((bucket (assq tag facts)))
          (and bucket (list? (cdr bucket)) (memq vs (cdr bucket)) #t)))))

(define (%sast-sizeof-ptr-arg? val)
  (let ((u (%sast-rule-unwrap-casts val)))
    (and (pair? u)
         (eq? (car u) 'c-const-val)
         (>= (length u) 4)
         (pair? (list-ref u 3))
         (eq? (car (list-ref u 3)) 'sizeof-ptr))))

(define (%sast-prim-type-bytes ty)
  (cond
    ((memq ty '(bool i8 u8)) 1)
    ((memq ty '(i16 u16)) 2)
    ((memq ty '(i32 u32 f32)) 4)
    ((memq ty '(i64 u64 f64)) 8)
    ((and (pair? ty) (memq (car ty) '(ptr c-ptr *))) 8)
    ((and (pair? ty) (eq? (car ty) 'enum)) 4)
    ((and (pair? ty) (eq? (car ty) 'enum-ref)) 4)
    ((and (pair? ty) (eq? (car ty) 'atomic) (pair? (cdr ty)))
     (%sast-prim-type-bytes (cadr ty)))
    ((and (pair? ty) (memq (car ty) '(array c-array)) (>= (length ty) 3) (integer? (caddr ty)))
     (let ((eb (%sast-prim-type-bytes (cadr ty))))
       (if (and (integer? eb) (> (caddr ty) 0)) (* eb (caddr ty)) #f)))
    (else #f)))

(define (%sast-c99-fam-member-node? node len)
  (and (integer? len)
       (<= len 1)
       (let ((u (%sast-rule-unwrap-casts node)))
         (and (pair? u) (eq? (car u) 'c-member)))))

(define (%sast-dst-array-bytes node depth)
  (if (or (> depth 8) (not (pair? node)))
      #f
      (let ((tag (car node)))
        (cond
          ((and (eq? tag 'c-typed) (pair? (cdr node)))
           (let ((ty (cadr node)))
             (if (and (pair? ty) (memq (car ty) '(array c-array)) (>= (length ty) 3) (integer? (caddr ty)))
                 (if (%sast-c99-fam-member-node? node (caddr ty))
                     #f
                     (%sast-prim-type-bytes ty))
                 (if (pair? (cddr node))
                     (%sast-dst-array-bytes (caddr node) (+ depth 1))
                     #f))))
          ((and (memq tag '(c-span c-implicit-cast c-cast)) (pair? (cddr node)))
           (%sast-dst-array-bytes (caddr node) (+ depth 1)))
          (else #f)))))

(define (%sast-src-array-bytes node depth)
  (let ((arr-bytes (%sast-dst-array-bytes node depth)))
    (if (integer? arr-bytes)
        arr-bytes
        (let ((u (%sast-rule-unwrap-casts node)))
          (cond
            ((not (pair? u)) #f)
            ((and (eq? (car u) 'c-str-val) (pair? (cdr u)))
             (let ((payload (cadr u)))
               (cond
                 ((string? payload) (+ (string-length payload) 1))
                 ((and (pair? payload) (eq? (car payload) 'bytes))
                  (+ (length (cdr payload)) 1))
                 ((and (pair? payload) (eq? (car payload) 'aligned-bytes)
                       (>= (length payload) 3) (list? (caddr payload)))
                  (length (caddr payload)))
                 (else #f))))
            ((and (eq? (car u) 'c-str) (pair? (cdr u)) (string? (cadr u)))
             (+ (string-length (cadr u)) 1))
            (else #f))))))

(define (%sast-rule-bounds-get ctx var)
  (let* ((facts (%sast-ctx-get ctx 'facts '()))
         (bn (if (pair? facts) (assq ':bounds facts) #f))
         (hit (if (and bn (list? (cdr bn)) (symbol? var)) (assq var (cdr bn)) #f)))
    (if hit (cdr hit) #f)))

(define (%sast-rule-len-lower-bound-d len ctx depth)
  (if (> depth 8)
      #f
      (let ((cv (%sast-rule-const-int len)))
        (if (integer? cv)
            cv
            (let ((u (%sast-rule-unwrap-casts len)))
              (cond
                ((and (pair? u) (eq? (car u) 'c-var-ref) (pair? (cdr u)) (symbol? (cadr u)))
                 (let ((iv (%sast-rule-bounds-get ctx (cadr u))))
                   (if (and (pair? iv)
                            (integer? (car iv))
                            (or (not (integer? (cdr iv))) (<= (car iv) (cdr iv))))
                       (car iv)
                       #f)))
                ((and (pair? u) (eq? (car u) 'c-binop) (>= (length u) 4) (eq? (cadr u) '+))
                 (let ((la (%sast-rule-len-lower-bound-d (caddr u) ctx (+ depth 1)))
                       (lb (%sast-rule-len-lower-bound-d (cadddr u) ctx (+ depth 1))))
                   (if (and (integer? la) (integer? lb)) (+ la lb) #f)))
                (else #f)))))))

(define (%sast-rule-len-lower-bound len ctx)
  (%sast-rule-len-lower-bound-d len ctx 0))

(define (%sast-dst-array-overflow? dst len ctx)
  (let ((bytes (%sast-dst-array-bytes dst 0))
        (lval (%sast-rule-len-lower-bound len ctx)))
    (and (integer? bytes) (integer? lval) (> lval bytes))))

(define (%sast-src-array-overread? src len ctx)
  (let ((bytes (%sast-src-array-bytes src 0))
        (lval (%sast-rule-len-lower-bound len ctx)))
    (and (integer? bytes) (integer? lval) (> lval bytes))))

(define (%sast-ptr-to-ptr-node? node)
  (let ((ty (%sast-rule-node-type node)))
    (and (pair? ty)
         (memq (car ty) '(ptr c-ptr *))
         (pair? (cdr ty))
         (pair? (cadr ty))
         (memq (car (cadr ty)) '(ptr c-ptr *)))))

(define (%sast-addr-expr? node)
  (let ((u (%sast-rule-unwrap-casts node)))
    (and (pair? u) (eq? (car u) 'c-unop) (pair? (cdr u)) (eq? (cadr u) 'addr))))

(define (%sast-sizeof-ptr-mismatch? dst arg2 len)
  (let ((u (%sast-rule-unwrap-casts len)))
    (and (pair? u)
         (eq? (car u) 'c-const-val)
         (>= (length u) 4)
         (let ((meta (list-ref u 3)))
           (and (pair? meta)
                (eq? (car meta) 'sizeof-ptr)
                (>= (length meta) 3)
                (symbol? (list-ref meta 2))
                (not (%sast-addr-expr? dst))
                (not (%sast-addr-expr? arg2))
                (not (%sast-ptr-to-ptr-node? dst)))))))

(define *sast-wasm-js-allowed-imports*
  '("proteus_host_write" "proteus_host_read" "proteus_host_clock_ns" "proteus_host_io"))

(define (%sast-wasm-import-forbidden? mod field ctx)
  (let ((mode (%sast-ctx-get ctx 'wasm-host-mode 'standalone)))
    (cond
      ((eq? mode 'wasm-js)
       (not (and (string? mod)
                 (string? field)
                 (string=? mod "env")
                 (member field *sast-wasm-js-allowed-imports*)
                 #t)))
      (else #t))))

(define (%sast-any-arg-fact? tag args ctx)
  (if (not (list? args))
      #f
      (let loop ((xs args))
        (cond
          ((null? xs) #f)
          ((%sast-fact-has? tag (car xs) ctx) #t)
          (else (loop (cdr xs)))))))

(define (sast-eval-where expr env ctx node)
  (if (not (%sast-consume-fuel! node))
      #f
      (cond
        ((boolean? expr) expr)
        ((integer? expr) (not (= expr 0)))
        ((string? expr) #t)
        ((%sast-rule-pvar? expr)
         (let ((hit (assq expr env)))
           (and hit (cdr hit) #t)))
        ((not (pair? expr)) #f)
        (else
         (let ((head (car expr))
               (args (cdr expr)))
           (cond
             ((eq? head 'and)
              (let loop ((xs args))
                (if (null? xs)
                    #t
                    (if (sast-eval-where (car xs) env ctx node)
                        (loop (cdr xs))
                        #f))))
             ((eq? head 'or)
              (let loop ((xs args))
                (if (null? xs)
                    #f
                    (if (sast-eval-where (car xs) env ctx node)
                        #t
                        (loop (cdr xs))))))
             ((eq? head 'not)
              (and (pair? args)
                   (not (sast-eval-where (car args) env ctx node))))
             ((eq? head 'const-int?)
              (and (pair? args)
                   (integer? (%sast-rule-const-int (%sast-eval-arg (car args) env)))))
             ((eq? head 'const-<)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-const-int (%sast-eval-arg (car args) env)))
                         (b (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (integer? a) (integer? b) (< a b)))))
             ((eq? head 'const-<=)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-const-int (%sast-eval-arg (car args) env)))
                         (b (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (integer? a) (integer? b) (<= a b)))))
             ((eq? head 'const-=)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-const-int (%sast-eval-arg (car args) env)))
                         (b (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (integer? a) (integer? b) (= a b)))))
             ((eq? head 'const->)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-const-int (%sast-eval-arg (car args) env)))
                         (b (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (integer? a) (integer? b) (> a b)))))
             ((eq? head 'const->=)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-const-int (%sast-eval-arg (car args) env)))
                         (b (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (integer? a) (integer? b) (>= a b)))))
             ((eq? head 'type-is?)
              (and (>= (length args) 2)
                   (%sast-type-matches?
                    (%sast-rule-node-type (%sast-eval-arg (car args) env))
                    (%sast-eval-arg (cadr args) env))))
             ((eq? head 'ptr-type?)
              (and (pair? args)
                   (%sast-ptr-type?
                    (%sast-rule-node-type (%sast-eval-arg (car args) env)))))
             ((eq? head 'str-lit?)
              (and (pair? args)
                   (%sast-rule-str-lit? (%sast-eval-arg (car args) env))))
             ((eq? head 'non-literal?)
              (and (pair? args)
                   (not (%sast-rule-str-lit? (%sast-eval-arg (car args) env)))))
             ((eq? head 'tainted?)
              (and (pair? args)
                   (%sast-eval-node-tainted? (%sast-eval-arg (car args) env) ctx)))
             ((eq? head 'secret?)
              (and (pair? args)
                   (%sast-eval-node-secret? (%sast-eval-arg (car args) env) ctx)))
             ((eq? head 'bounds-checked?)
              (and (pair? args)
                   (%sast-eval-node-bounds-checked? (%sast-eval-arg (car args) env) ctx)))
             ((eq? head 'sealed?)
              (and (pair? args)
                   (%sast-seals-have-attr?
                    (%sast-ctx-get ctx 'seals '())
                    (%sast-eval-arg (car args) env))))
             ((eq? head 'in-loop?)
              (if (%sast-ctx-get ctx 'in-loop? #f) #t #f))
             ((eq? head 'fact-has?)
              (and (>= (length args) 2)
                   (%sast-fact-has?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    ctx)))
             ((eq? head 'same-var?)
              (and (>= (length args) 2)
                   (let ((sa (%sast-rule-var-sym (%sast-eval-arg (car args) env)))
                         (sb (%sast-rule-var-sym (%sast-eval-arg (cadr args) env))))
                     (and sa sb (eq? sa sb)))))
             ((eq? head 'sym-eq?)
              (and (>= (length args) 2)
                   (let ((sa (%sast-rule-var-sym (%sast-eval-arg (car args) env)))
                         (sb (%sast-eval-arg (cadr args) env)))
                     (and sa (symbol? sb) (eq? sa sb)))))
             ((eq? head 'sym-in?)
              (and (>= (length args) 2)
                   (let ((sa (%sast-rule-var-sym (%sast-eval-arg (car args) env)))
                         (lst (%sast-eval-arg (cadr args) env)))
                     (and sa (list? lst) (memq sa lst) #t))))
             ((eq? head 'str-eq?)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-unwrap (%sast-eval-arg (car args) env)))
                         (b (%sast-eval-arg (cadr args) env)))
                     (and (string? a) (string? b) (string=? a b)))))
             ((eq? head 'str-contains?)
              (and (>= (length args) 2)
                   (let ((a (%sast-rule-unwrap (%sast-eval-arg (car args) env)))
                         (b (%sast-eval-arg (cadr args) env)))
                     (and (string? a) (string? b) (%sast-rule-str-contains? a b)))))
             ((eq? head 'sizeof-ptr-arg?)
              (and (pair? args)
                   (%sast-sizeof-ptr-arg? (%sast-eval-arg (car args) env))))
             ((eq? head 'arity->)
              (and (>= (length args) 2)
                   (let ((a (%sast-eval-arg (car args) env))
                         (n (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (list? a) (integer? n) (> (length a) n)))))
             ((eq? head 'arity-=)
              (and (>= (length args) 2)
                   (let ((a (%sast-eval-arg (car args) env))
                         (n (%sast-rule-const-int (%sast-eval-arg (cadr args) env))))
                     (and (list? a) (integer? n) (= (length a) n)))))
             ((eq? head 'null-val?)
              (and (pair? args)
                   (let ((iv (%sast-rule-const-int (%sast-eval-arg (car args) env))))
                     (and (integer? iv) (= iv 0)))))
             ((eq? head 'float-type?)
              (and (pair? args)
                   (let ((ty (%sast-rule-node-type (%sast-eval-arg (car args) env))))
                     (and (memq ty '(f32 f64)) #t))))
             ((eq? head 'dst-array-overflow?)
              (and (>= (length args) 2)
                   (%sast-dst-array-overflow?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    ctx)))
             ((eq? head 'src-array-overread?)
              (and (>= (length args) 2)
                   (%sast-src-array-overread?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    ctx)))
             ((eq? head 'sizeof-ptr-mismatch?)
              (and (>= (length args) 3)
                   (%sast-sizeof-ptr-mismatch?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    (%sast-eval-arg (caddr args) env))))
             ((eq? head 'any-arg-fact?)
              (and (>= (length args) 2)
                   (%sast-any-arg-fact?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    ctx)))
             ((eq? head 'wasm-import-forbidden?)
              (and (>= (length args) 2)
                   (%sast-wasm-import-forbidden?
                    (%sast-eval-arg (car args) env)
                    (%sast-eval-arg (cadr args) env)
                    ctx)))
             (else #f)))))))

;;; -----------------------------------------------------------------------
;;; 7. Template Substitution & Single-Walk Node Rule Evaluation
;;; -----------------------------------------------------------------------

(define (%sast-subst-sexpr tmpl env)
  (cond
    ((%sast-rule-pvar? tmpl)
     (let ((hit (assq tmpl env)))
       (if hit (cdr hit) tmpl)))
    ((pair? tmpl)
     (cons (%sast-subst-sexpr (car tmpl) env)
           (%sast-subst-sexpr (cdr tmpl) env)))
    (else tmpl)))

(define (%sast-pvar-char? ch)
  (let ((c (char->integer ch)))
    (or (and (>= c 65) (<= c 90))
        (and (>= c 97) (<= c 122))
        (and (>= c 48) (<= c 57))
        (char=? ch #\_)
        (char=? ch #\-))))

(define (sast-format-template tmpl env node)
  (if (not (string? tmpl))
      ""
      (let ((len (string-length tmpl))
            (p (open-output-string)))
        (let loop ((i 0) (out-len 0))
          (cond
            ((or (>= i len) (>= out-len 512))
             (get-output-string p))
            ((char=? (string-ref tmpl i) #\?)
             (let scan ((j (+ i 1)))
               (if (and (< j len) (%sast-pvar-char? (string-ref tmpl j)))
                   (scan (+ j 1))
                   (if (> j (+ i 1))
                       (let* ((vsym (string->symbol (substring tmpl i j)))
                              (hit (assq vsym env))
                              (rep (if hit
                                       (%sast-rule-val-to-short-str (cdr hit))
                                       (substring tmpl i j))))
                         (display rep p)
                         (loop j (+ out-len (string-length rep))))
                       (begin
                         (display "?" p)
                         (loop (+ i 1) (+ out-len 1)))))))
            ((and (char=? (string-ref tmpl i) #\~)
                  (< (+ i 1) len)
                  (char=? (string-ref tmpl (+ i 1)) #\a))
             (let ((rep (if (pair? env)
                            (%sast-rule-val-to-short-str (cdar env))
                            (%sast-rule-val-to-short-str node))))
               (display rep p)
               (loop (+ i 2) (+ out-len (string-length rep)))))
            (else
             (display (string-ref tmpl i) p)
             (loop (+ i 1) (+ out-len 1))))))))

(define (%sast-check-seals-for-suppress req-attrs seals node)
  (let ((forged-box (cons #f '())))
    (let sloop ((ss seals))
      (if (pair? ss)
          (let ((s (car ss)))
            (if (and (pair? s)
                     (eq? (car s) '%proof-seal)
                     (not (proof-valid-seal? s)))
                (begin
                  (set-car! forged-box #t)
                  (sast-report-violation!
                   'PROOF-CWE-807 'error node
                   "Forged %proof-seal rejected during :suppress-if-sealed check (CWE-807)."
                   "Remove forged seals; only genuine *proof-seal-cap* seals may suppress rules.")))
            (sloop (cdr ss)))))
    (cond
      ((car forged-box) 'forged)
      ((null? req-attrs) 'not-suppressed)
      (else
       (let aloop ((as req-attrs))
         (if (null? as)
             'suppressed
             (if (%sast-seals-have-attr? seals (car as))
                 (aloop (cdr as))
                 'not-suppressed)))))))

(define (sast-eval-node-rules! target-ir node path ctx)
  (cond
    ((or (= (sast-rule-count-for-ir target-ir) 0) (not (pair? node))) #t)
    ((car *sast-rule-fuel-exhausted*) #f)
    (else
     (let ((head (car node)))
       (if (not (symbol? head))
           #t
           (let ((rules (sast-rules-for-head-tag target-ir head)))
             (if (null? rules)
                 #t
                 (let ((seals (%sast-ctx-get ctx 'seals '()))
                       (ok-box (cons #t '())))
                   (let rloop ((rs rules))
                     (if (and (pair? rs) (not (car *sast-rule-fuel-exhausted*)))
                         (let* ((rule (car rs))
                                (pat (vector-ref rule 5))
                                (env (sast-match-pattern pat node '())))
                           (if (and env
                                    (sast-eval-where (vector-ref rule 6) env ctx node))
                               (let* ((req-attrs (vector-ref rule 7))
                                      (sup-status (%sast-check-seals-for-suppress req-attrs seals node)))
                                 (cond
                                   ((eq? sup-status 'forged)
                                    (set-car! ok-box #f))
                                   ((eq? sup-status 'suppressed)
                                    #t)
                                   (else
                                    (let* ((id-sym (vector-ref rule 0))
                                           (severity (vector-ref rule 2))
                                           (msg-tmpl (vector-ref rule 8))
                                           (raw-hint (vector-ref rule 9))
                                           (msg (sast-format-template msg-tmpl env node))
                                           (help-str (if (string? raw-hint)
                                                         (sast-format-template raw-hint env node)
                                                         ""))
                                           (patch-sexpr (cond
                                                          ((string? raw-hint)
                                                           (list 'fix-hint help-str))
                                                          (raw-hint
                                                           (%sast-subst-sexpr raw-hint env))
                                                          (else #f)))
                                           (ast-path (if (pair? path)
                                                         (append path (list (list 'rule id-sym)))
                                                         (list (list target-ir head) (list 'rule id-sym)))))
                                      (sast-report-violation-with-patch!
                                       id-sym severity node msg help-str ast-path patch-sexpr)
                                      (if (or (eq? severity 'error) (eq? severity 'warning))
                                          (set-car! ok-box #f)))))))
                           (rloop (cdr rs)))))
                   (and (car ok-box) (not (car *sast-rule-fuel-exhausted*)))))))))))
