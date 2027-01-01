;;; =======================================================================
;;; Proteus Axiom Non-TCB: Independent Proof Certificate Exporter (#1347)
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1347
;;; =======================================================================
;;; Provides:
;;;   - Deterministic standard DIMACS CNF (.cnf) serializer
;;;   - Deterministic standard text LRAT (.lrat) serializer & parser
;;;   - Standalone LRAT bundle re-verification via lrat-verify-unsat-detailed
;;;   - Optional Lean 4 BitVec 64 theorem skeleton emitter (zero Lean4 dep)
;;;   - CWE-22 path-validated file emitters
;;;
;;; Constraints:
;;;   - NON-TCB module (zero new deps inside lrat_checker/obs_spec/kernel)
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. DIMACS CNF & Standard LRAT Text Serialization
;;; -----------------------------------------------------------------------

(define (%cert-lit->dimacs l)
  (let ((v (quotient l 2))
        (s (remainder l 2)))
    (if (= s 0) v (- 0 v))))

(define (%cert-dimacs->lit d)
  (if (> d 0)
      (* 2 d)
      (+ (* 2 (- 0 d)) 1)))

(define (%cert-join-ints xs)
  (if (null? xs)
      ""
      (let loop ((rest (cdr xs)) (acc (number->string (car xs))))
        (if (null? rest)
            acc
            (loop (cdr rest) (string-append acc " " (number->string (car rest))))))))

(define (cert-export-dimacs-cnf num-vars clauses)
  (let ((header (string-append "p cnf "
                               (number->string num-vars)
                               " "
                               (number->string (length clauses))
                               "\n")))
    (let loop ((cs clauses) (acc header))
      (if (null? cs)
          acc
          (let* ((dlits (map %cert-lit->dimacs (car cs)))
                 (line (if (null? dlits)
                           "0\n"
                           (string-append (%cert-join-ints dlits) " 0\n"))))
            (loop (cdr cs) (string-append acc line)))))))

(define (%cert-format-lrat-step step)
  (cond
    ((and (pair? step) (eq? (car step) 'add) (>= (length step) 4))
     (let* ((cid (list-ref step 1))
            (lits (map %cert-lit->dimacs (list-ref step 2)))
            (hints (list-ref step 3))
            (l-str (if (null? lits) "0" (string-append (%cert-join-ints lits) " 0")))
            (h-str (if (null? hints) "0" (string-append (%cert-join-ints hints) " 0"))))
       (string-append (number->string cid) " " l-str " " h-str "\n")))
    ((and (pair? step) (eq? (car step) 'del) (>= (length step) 3))
     (let* ((cid (list-ref step 1))
            (dels (list-ref step 2))
            (d-str (if (null? dels) "0" (string-append (%cert-join-ints dels) " 0"))))
       (string-append (number->string cid) " d " d-str "\n")))
    (else "")))

(define (cert-export-lrat-text lrat-proof)
  (let loop ((ps lrat-proof) (acc ""))
    (if (null? ps)
        acc
        (loop (cdr ps) (string-append acc (%cert-format-lrat-step (car ps)))))))

;;; -----------------------------------------------------------------------
;;; 2. Standard LRAT Text Parser & Independent Round-Trip Re-Verification
;;; -----------------------------------------------------------------------

(define (%cert-split-lines s)
  (let ((n (string-length s)))
    (let loop ((i 0) (start 0) (acc '()))
      (cond
        ((>= i n)
         (reverse (if (> i start)
                      (cons (substring s start i) acc)
                      acc)))
        ((char=? (string-ref s i) #\newline)
         (let ((line (substring s start i)))
           (loop (+ i 1) (+ i 1) (cons line acc))))
        (else (loop (+ i 1) start acc))))))

(define (%cert-tokenize-line line)
  (let ((n (string-length line)))
    (let loop ((i 0) (acc '()))
      (cond
        ((>= i n) (reverse acc))
        ((let ((ch (string-ref line i)))
           (or (char=? ch #\space) (char=? ch #\tab) (char=? ch #\return)))
         (loop (+ i 1) acc))
        ((char=? (string-ref line i) #\c)
         ;; Comment line starts with 'c'
         (if (null? acc) (reverse acc)
             (let scan ((j i))
               (if (or (>= j n)
                       (char=? (string-ref line j) #\space)
                       (char=? (string-ref line j) #\tab)
                       (char=? (string-ref line j) #\return))
                   (loop j (cons (substring line i j) acc))
                   (scan (+ j 1))))))
        (else
         (let scan ((j i))
           (if (or (>= j n)
                   (char=? (string-ref line j) #\space)
                   (char=? (string-ref line j) #\tab)
                   (char=? (string-ref line j) #\return))
               (loop j (cons (substring line i j) acc))
               (scan (+ j 1)))))))))

(define (%cert-parse-int-tok tok)
  (let ((v (string->number tok)))
    (if (and v (integer? v) (exact? v)) v #f)))

(define (%cert-take-until-zero toks)
  (let loop ((xs toks) (acc '()))
    (cond
      ((null? xs) #f)
      (else
       (let ((v (%cert-parse-int-tok (car xs))))
         (cond
           ((not v) #f)
           ((= v 0) (cons (reverse acc) (cdr xs)))
           (else (loop (cdr xs) (cons v acc)))))))))

(define (%cert-parse-lrat-line line)
  (let ((toks (%cert-tokenize-line line)))
    (if (null? toks)
        'skip
        (let ((cid (%cert-parse-int-tok (car toks))))
          (cond
            ((or (not cid) (<= cid 0) (null? (cdr toks)))
             (list 'error 'malformed-lrat-line line))
            ((string=? (cadr toks) "d")
             (let ((ds (%cert-take-until-zero (cddr toks))))
               (if (and ds (null? (cdr ds)))
                   (list 'del cid (car ds))
                   (list 'error 'malformed-lrat-del line))))
            (else
             (let ((ls (%cert-take-until-zero (cdr toks))))
               (if (not ls)
                   (list 'error 'malformed-lrat-lits line)
                   (let ((hs (%cert-take-until-zero (cdr ls))))
                     (if (and hs (null? (cdr hs)))
                         (list 'add cid (map %cert-dimacs->lit (car ls)) (car hs))
                         (list 'error 'malformed-lrat-hints line)))))))))))

(define (cert-parse-lrat-text lrat-str)
  (if (not (string? lrat-str))
      (list 'error 'not-string)
      (let loop ((lines (%cert-split-lines lrat-str)) (acc '()))
        (if (null? lines)
            (list 'ok (reverse acc))
            (let ((parsed (%cert-parse-lrat-line (car lines))))
              (cond
                ((eq? parsed 'skip) (loop (cdr lines) acc))
                ((and (pair? parsed) (eq? (car parsed) 'error)) parsed)
                (else (loop (cdr lines) (cons parsed acc)))))))))

(define (cert-verify-lrat-bundle num-vars clauses lrat-str)
  (let ((parsed (cert-parse-lrat-text lrat-str)))
    (if (not (and (pair? parsed) (eq? (car parsed) 'ok)))
        (list 'rejected 'AXIOM-CERT-FAIL parsed)
        (let ((chk (lrat-verify-unsat-detailed num-vars clauses (cadr parsed))))
          (if (and (pair? chk) (eq? (car chk) #t))
              (list 'verified 'lrat-cert (length (cadr parsed)))
              (list 'rejected 'AXIOM-CERT-FAIL chk))))))

;;; -----------------------------------------------------------------------
;;; 3. Optional Lean 4 BitVec 64 Theorem Skeleton Emitter (Zero Lean4 Dep)
;;; -----------------------------------------------------------------------

(define (%cert-lean-ident s)
  (let ((raw (if (symbol? s) (symbol->string s) (if (string? s) s "x"))))
    (let ((n (string-length raw)))
      (let loop ((i 0) (acc ""))
        (if (>= i n)
            (if (= (string-length acc) 0) "x" acc)
            (let ((ch (string-ref raw i)))
              (if (or (char-alphabetic? ch)
                      (char-numeric? ch)
                      (char=? ch #\_))
                  (loop (+ i 1) (string-append acc (string ch)))
                  (if (or (char=? ch #\-) (char=? ch #\%))
                      (loop (+ i 1) (string-append acc "_"))
                      (loop (+ i 1) acc)))))))))

(define (%cert-lean-expr e)
  (cond
    ((integer? e) (string-append "(" (number->string e) " : BitVec 64)"))
    ((symbol? e) (%cert-lean-ident e))
    ((not (pair? e)) "0")
    (else
     (let ((op (car e))
           (args (cdr e)))
       (cond
         ((and (memq op '(bitwise-not bit-not sym-not)) (= (length args) 1))
          (string-append "(~~~" (%cert-lean-expr (car args)) ")"))
         ((and (memq op '(bitwise-and bit-and sym-and)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " &&& " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(bitwise-ior bit-or sym-or)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " ||| " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(bitwise-xor bit-xor sym-xor)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " ^^^ " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(shl sym-shl)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " <<< " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(shr sym-shr)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " >>> " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(+ sym-add)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " + " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(- sym-sub)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " - " (%cert-lean-expr (cadr args)) ")"))
         ((and (memq op '(* sym-mul)) (= (length args) 2))
          (string-append "(" (%cert-lean-expr (car args)) " * " (%cert-lean-expr (cadr args)) ")"))
         ((and (eq? op '=) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " = " (%cert-lean-expr (cadr args))))
         ((and (eq? op '!=) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " != " (%cert-lean-expr (cadr args))))
         ((and (eq? op '<) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " < " (%cert-lean-expr (cadr args))))
         ((and (eq? op '<=) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " <= " (%cert-lean-expr (cadr args))))
         ((and (eq? op '>) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " > " (%cert-lean-expr (cadr args))))
         ((and (eq? op '>=) (= (length args) 2))
          (string-append (%cert-lean-expr (car args)) " >= " (%cert-lean-expr (cadr args))))
         (else "sorry"))))))

(define (cert-export-lean4-stub thm-name params body-formula)
  (let* ((hdr "-- Auto-generated by Proteus Axiom (#1347) - zero build-time Lean4 dep\n")
         (binders (let loop ((ps params) (acc ""))
                    (if (null? ps)
                        acc
                        (loop (cdr ps)
                              (string-append acc " (" (%cert-lean-ident (car ps)) " : BitVec 64)"))))))
    (string-append hdr
                   "theorem " (%cert-lean-ident thm-name) binders
                   " :\n    " (%cert-lean-expr body-formula)
                   " := by\n  bv_decide\n")))

;;; -----------------------------------------------------------------------
;;; 4. CWE-22 Hardened File Emitters
;;; -----------------------------------------------------------------------

(define (%cert-write-text-file! path content)
  (let ((port (open-output-file path)))
    (display content port)
    (close-output-port port)
    #t))

(define (cert-write-lrat-bundle! cnf-path lrat-path num-vars clauses lrat-proof)
  (if (or (not (%proof-safe-io-path? cnf-path))
          (not (%proof-safe-io-path? lrat-path)))
      (begin
        (proof-report-error! 'AXIOM-CERT-FAIL (list cnf-path lrat-path)
                             "Unsafe certificate output path rejected (CWE-22)."
                             "Use clean relative or workspace paths without '..' or shell metacharacters.")
        #f)
      (begin
        (%cert-write-text-file! cnf-path (cert-export-dimacs-cnf num-vars clauses))
        (%cert-write-text-file! lrat-path (cert-export-lrat-text lrat-proof))
        #t)))

(define (cert-write-lean4-stub! out-path thm-name params body-formula)
  (if (not (%proof-safe-io-path? out-path))
      (begin
        (proof-report-error! 'AXIOM-CERT-FAIL out-path
                             "Unsafe Lean 4 stub output path rejected (CWE-22)."
                             "Use clean relative or workspace paths without '..' or shell metacharacters.")
        #f)
      (%cert-write-text-file! out-path (cert-export-lean4-stub thm-name params body-formula))))
