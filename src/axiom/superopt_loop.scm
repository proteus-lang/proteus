;;; =======================================================================
;;; Proteus Axiom Non-TCB: Autonomous Superoptimizer CLI & Oracle Loop
;;; Conforms to DSN-33-42, DSN-33-46 & Issue #1361
;;; =======================================================================
;;; Provides:
;;;   - (axiom-optimize-with-oracle orig-spec proposer-proc opts)
;;;   - (optimize-with-oracle orig-spec proposer-proc opts)
;;;   - (superopt-make-builtin-proposer orig-insts)
;;;   - (superopt-make-exec-proposer exec-path work-prefix fn-name obs-spec orig-insts)
;;;   - (superopt-write-verified-patch! out-path bundle)
;;;   - (proof-run-superopt-cli! in-path fn-sym proposer-cmd out-patch-path max-rounds obs-spec)
;;;
;;; Security & Self-hosting constraints:
;;;   - Strictly NON-TCB (zero *proof-seal-cap* minting or TCB kernel edits)
;;;   - CWE-78 zero-shell process-exec invocation & strict executable validation
;;;   - CWE-22 %proof-safe-io-path? checks on all input/output/temp files
;;;   - CWE-400 bounded --max-rounds [1, 64] & response size cap
;;;   - CWE-807/345 forged seal & malformed candidate fail-closed rejection
;;;   - Zero local set!, 2-arg arithmetic only, no dotted variadics, no Gauche
;;; =======================================================================

(define *superopt-default-max-rounds* 8)
(define *superopt-max-rounds-cap* 64)
(define *superopt-max-resp-bytes* 65536)

;;; -----------------------------------------------------------------------
;;; 1. CWE-20 / CWE-22 / CWE-78 / CWE-400 Validators
;;; -----------------------------------------------------------------------

(define (superopt-clamp-rounds n)
  (cond
    ((not (integer? n)) *superopt-default-max-rounds*)
    ((< n 1) 1)
    ((> n *superopt-max-rounds-cap*) *superopt-max-rounds-cap*)
    (else n)))

(define (parse-superopt-max-rounds-str s)
  (if (or (not (string? s)) (= (string-length s) 0) (> (string-length s) 4))
      #f
      (let ((len (string-length s)))
        (let loop ((i 0))
          (if (>= i len)
              (let ((n (string->number s)))
                (if (and (integer? n) (>= n 1) (<= n *superopt-max-rounds-cap*))
                    n
                    #f))
              (let ((ch (string-ref s i)))
                (if (and (char>=? ch #\0) (char<=? ch #\9))
                    (loop (+ i 1))
                    #f)))))))

(define (superopt-safe-io-path? path)
  (%proof-safe-io-path? path))

(define (%so-has-dotdot? path)
  (let ((n (string-length path)))
    (let loop ((i 0))
      (cond
        ((>= (+ i 1) n) #f)
        ((and (char=? (string-ref path i) #\.)
              (char=? (string-ref path (+ i 1)) #\.))
         #t)
        (else (loop (+ i 1)))))))

(define (%so-shell-meta-char? ch)
  (let ((c (char->integer ch)))
    (or (<= c 32)
        (= c 127)
        (char=? ch #\;) (char=? ch #\|) (char=? ch #\&) (char=? ch #\$)
        (char=? ch #\`) (char=? ch #\<) (char=? ch #\>) (char=? ch #\*)
        (char=? ch #\?) (char=? ch #\() (char=? ch #\)) (char=? ch #\{)
        (char=? ch #\}) (char=? ch #\[) (char=? ch #\]) (char=? ch #\!)
        (char=? ch #\') (char=? ch #\") (char=? ch #\\))))

(define (superopt-safe-proposer-cmd? path)
  (and (string? path)
       (> (string-length path) 0)
       (<= (string-length path) 256)
       (not (%so-has-dotdot? path))
       (let ((len (string-length path)))
         (let loop ((i 0))
           (if (>= i len)
               #t
               (if (%so-shell-meta-char? (string-ref path i))
                   #f
                   (loop (+ i 1))))))
       (file-exists? path)))

;;; -----------------------------------------------------------------------
;;; 2. Structured Counterexample Feedback Diagnostics
;;; -----------------------------------------------------------------------

(define (%so-make-feedback-diag code cwe phase msg cex hint round)
  (list 'diagnostic
        (list 'code code)
        (list 'cwe cwe)
        (list 'level 'error)
        (list 'phase phase)
        (list 'round round)
        (list 'message msg)
        (list 'counterexample cex)
        (list 'fix-hint hint)))

(define (%so-extract-bv-cex detail)
  (cond
    ((and (pair? detail) (eq? (car detail) 'reg-mismatch) (>= (length detail) 4))
     (let* ((v1 (list-ref detail 2))
            (v2 (list-ref detail 3))
            (bv (axiom-bv-check-formula '() (list '= v1 v2))))
       (if (and (pair? bv) (eq? (car bv) 'invalid) (pair? (cdr bv)))
           (list 'inputs (if (and (pair? (cadr bv)) (eq? (caadr bv) 'counterexample))
                             (cadadr bv)
                             (cadr bv)))
           detail)))
    (else detail)))

(define (%so-rejection->diag round fn-name vres)
  (let ((tag (if (and (pair? vres) (pair? (cdr vres))) (cadr vres) 'unknown))
        (det (if (and (pair? vres) (pair? (cddr vres))) (caddr vres) vres)))
    (cond
      ((eq? tag 'forged-seal)
       (%so-make-feedback-diag 'PROOF-CWE-807 "CWE-807" 'axiom-kernel
                               "Forged %proof-seal or proof attribute rejected (CWE-807)"
                               det '(patch strip-forged-proof-seal) round))
      ((eq? tag 'malformed-candidate)
       (%so-make-feedback-diag 'AXIOM-PATCH-FAIL "CWE-20" 'axiom-superopt
                               "Candidate is not a valid non-empty LIR instruction list"
                               det '(patch return-valid-lir-inst-list) round))
      ((eq? tag 'prefilter-rejected)
       (%so-make-feedback-diag 'AXIOM-EQUIV-CEX "CWE-345" 'axiom-prefilter
                               "Concrete differential prefilter found observable mismatch"
                               det '(patch fix-miscompilation-using-cex) round))
      ((eq? tag 'security-violation)
       (%so-make-feedback-diag 'AXIOM-SEC-003 "CWE-208" 'axiom-security-check
                               "Candidate failed Axiom security/constant-time policy"
                               det '(patch remove-secret-branch-or-unsafe-op) round))
      ((eq? tag 'obs-mismatch)
       (%so-make-feedback-diag 'AXIOM-EQUIV-CEX "CWE-345" 'axiom-bv-solver
                               "Symbolic/BV equivalence check found counterexample"
                               (%so-extract-bv-cex det)
                               '(patch repair-candidate-using-cex) round))
      ((eq? tag 'benchmark-gate-failed)
       (%so-make-feedback-diag 'AXIOM-BENCH-GATE-FAIL "CWE-400" 'axiom-bench-gate
                               "Statistical benchmark gate rejected candidate"
                               det '(patch improve-candidate-latency) round))
      ((eq? tag 'audit-unproved-lemma)
       (%so-make-feedback-diag 'AXIOM-AUDIT-UNPROVED "CWE-345" 'axiom-audit
                               "4-stage proof audit rejected unproved lemma or marker"
                               det '(patch remove-unproved-marker-or-prove-lemma) round))
      (else
       (%so-make-feedback-diag 'PROOF-EQUIV-FAIL "CWE-345" 'axiom-kernel
                               "Candidate rejected by TCB equivalence verifier"
                               vres '(patch propose-equivalent-lir) round)))))

;;; -----------------------------------------------------------------------
;;; 3. Candidate Unwrapping & Core Iterative Oracle Loop
;;; -----------------------------------------------------------------------

(define (%so-alist-get alist key default)
  (let ((hit (assq key alist)))
    (if hit (cdr hit) default)))

(define (%so-valid-inst-list? xs)
  (and (list? xs)
       (pair? xs)
       (let loop ((cur xs))
         (or (null? cur)
             (and (pair? (car cur))
                  (symbol? (caar cur))
                  (loop (cdr cur)))))))

(define (%so-unwrap-candidate raw)
  ;; Returns (list 'ok opt-insts cert) or (list 'err reason)
  (cond
    ((and (pair? raw) (eq? (car raw) 'verified-lir-patch))
     (let* ((opt-f (assq 'opt (cdr raw)))
            (cert-f (assq 'cert (cdr raw))))
       (if (and opt-f (pair? (cdr opt-f)) (%so-valid-inst-list? (cadr opt-f)))
           (list 'ok (cadr opt-f) (if (and cert-f (pair? (cdr cert-f))) (cadr cert-f) #f))
           (list 'err raw))))
    ((and (pair? raw) (eq? (car raw) 'candidate) (pair? (cdr raw)))
     (if (%so-valid-inst-list? (cadr raw))
         (list 'ok (cadr raw) (if (and (pair? (cddr raw))) (caddr raw) #f))
         (list 'err raw)))
    ((%so-valid-inst-list? raw)
     (list 'ok raw #f))
    (else (list 'err raw))))

(define (%so-parse-orig-spec orig-spec opts)
  (if (and (list? orig-spec) (pair? orig-spec) (pair? (car orig-spec)) (not (symbol? (caar orig-spec))))
      (list (%so-alist-get opts 'fn 'superopt_fn)
            orig-spec
            (%so-alist-get opts 'obs-spec 'sysv-amd64-obs)
            (%so-alist-get opts 'frame-bytes 0)
            (%so-alist-get opts 'unary-facts '())
            (%so-alist-get opts 'precondition '()))
      (if (and (list? orig-spec) (pair? orig-spec) (pair? (car orig-spec)) (symbol? (caar orig-spec))
               (assq 'orig orig-spec))
          (list (%so-alist-get orig-spec 'fn (%so-alist-get opts 'fn 'superopt_fn))
                (%so-alist-get orig-spec 'orig '())
                (%so-alist-get orig-spec 'obs-spec (%so-alist-get opts 'obs-spec 'sysv-amd64-obs))
                (%so-alist-get orig-spec 'frame-bytes (%so-alist-get opts 'frame-bytes 0))
                (%so-alist-get orig-spec 'unary-facts (%so-alist-get opts 'unary-facts '()))
                (%so-alist-get orig-spec 'precondition (%so-alist-get opts 'precondition '())))
          (list (%so-alist-get opts 'fn 'superopt_fn)
                orig-spec
                (%so-alist-get opts 'obs-spec 'sysv-amd64-obs)
                (%so-alist-get opts 'frame-bytes 0)
                (%so-alist-get opts 'unary-facts '())
                (%so-alist-get opts 'precondition '())))))

(define (%so-run-stage1-prefilter orig opt obs-spec)
  (let ((pf-proc (car *axiom-patch-prefilter-hook*)))
    (cond
      ((procedure? pf-proc)
       (pf-proc orig opt '() obs-spec 1361 12))
      ((and (list? obs-spec) (equal? obs-spec '(%ret)))
       (%htv-builtin-core-prefilter (%htv-normalize-return-body orig)
                                    (%htv-normalize-return-body opt)))
      (else (list 'prefilter-skipped)))))

(define (axiom-optimize-with-oracle orig-fn-spec proposer-proc opts)
  (let* ((eff-opts (if (list? opts) opts '()))
         (parsed (%so-parse-orig-spec orig-fn-spec eff-opts))
         (fn-name (list-ref parsed 0))
         (orig-insts (list-ref parsed 1))
         (obs-spec (list-ref parsed 2))
         (frame-bytes (list-ref parsed 3))
         (unary-facts (list-ref parsed 4))
         (pre (list-ref parsed 5))
         (max-rounds (superopt-clamp-rounds (%so-alist-get eff-opts 'max-rounds *superopt-default-max-rounds*)))
         (audit? (%so-alist-get eff-opts 'audit-axioms #f))
         (bench-samples (%so-alist-get eff-opts 'bench-samples #f)))
    (if (not (%so-valid-inst-list? orig-insts))
        (list 'failed 'invalid-orig-insts 0 #f '())
        (let loop ((round 0) (last-diag #f) (history '()))
          (if (>= round max-rounds)
              (list 'failed 'max-rounds-exceeded max-rounds last-diag (reverse history))
              (let ((raw-cand (proposer-proc round last-diag)))
                (if (or (eq? raw-cand #f) (eq? raw-cand 'stop))
                    (list 'failed 'proposer-stopped round last-diag (reverse history))
                    (let ((unw (%so-unwrap-candidate raw-cand)))
                      (if (not (eq? (car unw) 'ok))
                          (let ((d (%so-rejection->diag round fn-name (list 'rejected 'malformed-candidate (cadr unw)))))
                            (loop (+ round 1) d (cons d history)))
                          (let ((cand-insts (list-ref unw 1))
                                (cert (list-ref unw 2)))
                            ;; Stage 0: CWE-807 forged seal / attribute rejection
                            (if (or (axiom-forged-ast? cand-insts)
                                    (not (proof-scan-for-forged-seal! cand-insts)))
                                (let ((d (%so-rejection->diag round fn-name '(rejected forged-seal PROOF-CWE-807))))
                                  (loop (+ round 1) d (cons d history)))
                                ;; Stage 1: Fast concrete differential prefilter
                                (let ((pf-res (%so-run-stage1-prefilter orig-insts cand-insts obs-spec)))
                                  (if (and (pair? pf-res) (eq? (car pf-res) 'prefilter-reject))
                                      (let ((d (%so-rejection->diag round fn-name (list 'rejected 'prefilter-rejected pf-res))))
                                        (loop (+ round 1) d (cons d history)))
                                      ;; Stage 2: Build patch bundle & verify via TCB kernel (+ optional audit & bench gate)
                                      (let* ((base-bundle (list 'verified-lir-patch
                                                                (list 'fn fn-name)
                                                                (list 'obs-spec obs-spec)
                                                                (list 'orig orig-insts)
                                                                (list 'opt cand-insts)
                                                                (list 'cert cert)
                                                                (list 'frame-bytes frame-bytes)))
                                             (bundle-1 (if (pair? unary-facts)
                                                           (append base-bundle (list (list 'unary-facts unary-facts)))
                                                           base-bundle))
                                             (bundle-2 (if (and (pair? pre) (not (null? pre)))
                                                           (append bundle-1 (list (list 'precondition pre)))
                                                           bundle-1))
                                             (bundle (if (and (pair? bench-samples)
                                                              (list? (car bench-samples))
                                                              (list? (cdr bench-samples)))
                                                         (append bundle-2
                                                                 (list (list 'benchmark-samples
                                                                             (list (list 'baseline (car bench-samples))
                                                                                   (list 'candidate (cdr bench-samples))))))
                                                         bundle-2))
                                             (audit-ok? (if (and audit? (pair? cert))
                                                            (axiom-audit-passed?
                                                             (axiom-audit-dependencies cert orig-insts cand-insts))
                                                            #t)))
                                        (if (not audit-ok?)
                                            (let ((d (%so-rejection->diag round fn-name '(rejected audit-unproved-lemma audit-failed))))
                                              (loop (+ round 1) d (cons d history)))
                                            (let ((seal-res (axiom-verify-and-seal-patch-bundle bundle)))
                                              (if (and (pair? seal-res)
                                                       (eq? (car seal-res) 'sealed)
                                                       (>= (length seal-res) 3)
                                                       (proof-valid-seal? (caddr seal-res))
                                                       (proof-seal-has-attr? (caddr seal-res) ':equiv-verified))
                                                  (list 'proved fn-name cand-insts (+ round 1) (caddr seal-res) bundle (reverse history))
                                                  (let ((d (%so-rejection->diag round fn-name seal-res)))
                                                    (loop (+ round 1) d (cons d history))))))))))))))))))))

(define (optimize-with-oracle orig-fn-spec proposer-proc opts)
  (axiom-optimize-with-oracle orig-fn-spec proposer-proc opts))

;;; -----------------------------------------------------------------------
;;; 4. Built-in Lightweight Enumerative Superoptimizer (Zero External Proc)
;;; -----------------------------------------------------------------------

(define (%so-rewrite-inst-candidates inst)
  (if (not (and (pair? inst) (symbol? (car inst))))
      '()
      (let ((op (car inst))
            (len (length inst)))
        (cond
          ((and (memq op '(%imul %mul %mul64)) (= len 3) (integer? (caddr inst)))
           (let ((r (cadr inst)) (k (caddr inst)))
             (cond
               ((= k 0) (list (list (list '%mov r 0))))
               ((= k 1) (list '()))
               ((= k 2) (list (list (list '%shl r 1))))
               ((= k 4) (list (list (list '%shl r 2))))
               ((= k 8) (list (list (list '%shl r 3))))
               ((= k 16) (list (list (list '%shl r 4))))
               (else '()))))
          ((and (memq op '(%add %add64)) (= len 3))
           (let ((r (cadr inst)) (rhs (caddr inst)))
             (cond
               ((and (integer? rhs) (= rhs 0)) (list '()))
               ((eq? r rhs) (list (list (list '%shl r 1))))
               (else '()))))
          ((and (memq op '(%sub %sub64)) (= len 3))
           (let ((r (cadr inst)) (rhs (caddr inst)))
             (cond
               ((and (integer? rhs) (= rhs 0)) (list '()))
               ((eq? r rhs) (list (list (list '%mov r 0))))
               (else '()))))
          ((and (memq op '(%xor %xor64 %bit-xor)) (= len 3))
           (let ((r (cadr inst)) (rhs (caddr inst)))
             (cond
               ((and (integer? rhs) (= rhs 0)) (list '()))
               ((eq? r rhs) (list (list (list '%mov r 0))))
               (else '()))))
          ((and (memq op '(%or %or64 %bit-or)) (= len 3) (integer? (caddr inst)) (= (caddr inst) 0))
           (list '()))
          (else '())))))

(define (%so-enum-candidates orig-insts)
  (let loop ((prefix '()) (rest orig-insts) (acc '()))
    (if (null? rest)
        (reverse acc)
        (let* ((inst (car rest))
               (suffix (cdr rest))
               (repls (%so-rewrite-inst-candidates inst))
               (next-acc
                (let rloop ((rs repls) (a acc))
                  (if (null? rs)
                      a
                      (let ((cand (append (reverse prefix) (append (car rs) suffix))))
                        (if (or (equal? cand orig-insts) (member cand a))
                            (rloop (cdr rs) a)
                            (rloop (cdr rs) (cons cand a))))))))
          (loop (cons inst prefix) suffix next-acc)))))

(define (superopt-make-builtin-proposer orig-insts)
  (let ((cands (%so-enum-candidates orig-insts)))
    (lambda (round last-diag)
      (if (< round (length cands))
          (list-ref cands round)
          #f))))

;;; -----------------------------------------------------------------------
;;; 5. Zero-Shell External Proposer Adapter (CWE-78 / CWE-22 / CWE-400)
;;; -----------------------------------------------------------------------

(define (%so-read-file-bounded path max-bytes)
  (if (not (file-exists? path))
      (list 'err 'missing-response)
      (guard (ex (else (list 'err 'read-error ex)))
        (let ((port (open-input-file path)))
          (let loop ((acc '()) (cnt 0))
            (if (> cnt max-bytes)
                (begin
                  (close-input-port port)
                  (list 'err 'response-too-large))
                (let ((ch (read-char port)))
                  (if (eof-object? ch)
                      (begin
                        (close-input-port port)
                        (let* ((s (list->string (reverse acc)))
                               (sp (open-input-string s))
                               (form (read sp)))
                          (close-input-port sp)
                          (list 'ok form)))
                      (loop (cons ch acc) (+ cnt 1))))))))))

(define (superopt-make-exec-proposer exec-path work-prefix fn-name obs-spec orig-insts)
  (if (or (not (superopt-safe-proposer-cmd? exec-path))
          (not (superopt-safe-io-path? work-prefix)))
      #f
      (let ((req-path (string-append work-prefix "_req.scm"))
            (resp-path (string-append work-prefix "_resp.scm")))
        (lambda (round last-diag)
          (let ((p (open-output-file req-path)))
            (write (list 'superopt-request
                         (list 'round round)
                         (list 'fn fn-name)
                         (list 'obs-spec obs-spec)
                         (list 'orig orig-insts)
                         (list 'last-diagnostic last-diag))
                   p)
            (newline p)
            (close-output-port p))
          (let ((rc (process-exec (list exec-path req-path resp-path))))
            (if (not (= rc 0))
                (list 'malformed-proposer-exit rc)
                (let ((r (%so-read-file-bounded resp-path *superopt-max-resp-bytes*)))
                  (if (eq? (car r) 'ok)
                      (cadr r)
                      r))))))))

;;; -----------------------------------------------------------------------
;;; 6. Verified Patch Writer & CLI Entrypoint
;;; -----------------------------------------------------------------------

(define (superopt-write-verified-patch! out-path bundle)
  (cond
    ((not (superopt-safe-io-path? out-path))
     (proof-report-error! 'AXIOM-SUPEROPT-FAIL out-path
                          "Unsafe --out-patch path rejected (CWE-22)."
                          "Use a clean relative or workspace path without '..' or shell metacharacters.")
     #f)
    ((not (axiom-valid-patch-bundle-form? bundle))
     (proof-report-error! 'AXIOM-SUPEROPT-FAIL bundle
                          "Refusing to write invalid verified-lir-patch bundle."
                          "Internal error: bundle schema mismatch.")
     #f)
    (else
     (let ((p (open-output-file out-path)))
       (write bundle p)
       (newline p)
       (close-output-port p)
       #t))))

(define (%so-extract-input-fn form target-fn)
  (cond
    ((not (pair? form)) #f)
    ((eq? (car form) 'verified-lir-patch)
     (let ((fn-f (assq 'fn (cdr form)))
           (orig-f (assq 'orig (cdr form)))
           (obs-f (assq 'obs-spec (cdr form))))
       (if (and orig-f (pair? (cdr orig-f)))
           (list (if target-fn target-fn (if (and fn-f (pair? (cdr fn-f))) (cadr fn-f) 'superopt_fn))
                 (cadr orig-f)
                 (if (and obs-f (pair? (cdr obs-f))) (cadr obs-f) 'sysv-amd64-obs))
           #f)))
    ((eq? (car form) 'equiv-bundle)
     (let ((fn-f (assq ':fn (cdr form)))
           (orig-f (assq ':orig (cdr form)))
           (obs-f (assq ':obs-regs (cdr form))))
       (if (and orig-f (pair? (cdr orig-f)))
           (list (if target-fn target-fn (if (and fn-f (pair? (cdr fn-f))) (cadr fn-f) 'superopt_fn))
                 (cadr orig-f)
                 (if (and obs-f (pair? (cdr obs-f))) (cadr obs-f) 'sysv-amd64-obs))
           #f)))
    ((eq? (car form) 'hot-lir-functions)
     (let loop ((fs (cdr form)))
       (cond
         ((null? fs) #f)
         ((and (pair? (car fs)) (eq? (caar fs) 'function))
          (let ((nm-f (assq 'name (cdar fs)))
                (in-f (assq 'insts (cdar fs))))
            (if (and nm-f in-f
                     (or (not target-fn) (eq? (cadr nm-f) target-fn)))
                (list (cadr nm-f) (cadr in-f) 'sysv-amd64-obs)
                (loop (cdr fs)))))
         (else (loop (cdr fs))))))
    (else #f)))

(define (proof-run-superopt-cli! in-path fn-sym proposer-cmd out-patch-path max-rounds obs-spec)
  (cond
    ((or (not in-path) (not (superopt-safe-io-path? in-path)))
     (display-stderr "DRV-SUPEROPT-001: Missing or unsafe --in-lir path (CWE-22)\n")
     1)
    ((and out-patch-path (not (superopt-safe-io-path? out-patch-path)))
     (display-stderr "DRV-SUPEROPT-001: Unsafe --out-patch path (CWE-22)\n")
     1)
    ((and proposer-cmd (not (superopt-safe-proposer-cmd? proposer-cmd)))
     (display-stderr "DRV-SUPEROPT-001: Unsafe or missing --proposer-cmd executable (CWE-78)\n")
     1)
    ((not (file-exists? in-path))
     (display-stderr (string-append "DRV-SUPEROPT-001: Input LIR file not found: " in-path "\n"))
     1)
    (else
     (let* ((port (open-input-file in-path))
            (form (read port))
            (eff-form (begin (close-input-port port) form))
            (extracted (%so-extract-input-fn eff-form fn-sym)))
       (if (not extracted)
           (begin
             (display-stderr "DRV-SUPEROPT-001: Could not extract target LIR function from input\n")
             1)
           (let* ((fn-name (list-ref extracted 0))
                  (orig-insts (list-ref extracted 1))
                  (eff-obs (if obs-spec obs-spec (list-ref extracted 2)))
                  (eff-rounds (superopt-clamp-rounds max-rounds))
                  (proposer (if proposer-cmd
                                (superopt-make-exec-proposer proposer-cmd
                                                             "build/superopt_tmp"
                                                             fn-name eff-obs orig-insts)
                                (superopt-make-builtin-proposer orig-insts))))
             (if (not proposer)
                 (begin
                   (display-stderr "DRV-SUPEROPT-001: Failed to initialize proposer (CWE-78/CWE-22)\n")
                   1)
                 (let ((res (axiom-optimize-with-oracle
                             (list (cons 'fn fn-name)
                                   (cons 'orig orig-insts)
                                   (cons 'obs-spec eff-obs))
                             proposer
                             (list (cons 'max-rounds eff-rounds)
                                   (cons 'obs-spec eff-obs)))))
                   (if (and (pair? res) (eq? (car res) 'proved))
                       (let ((rounds (list-ref res 3))
                             (bundle (list-ref res 5)))
                         (if out-patch-path
                             (if (not (superopt-write-verified-patch! out-patch-path bundle))
                                 1
                                 (begin
                                   (display-stderr
                                    (string-append "[axiom-superopt] proved fn="
                                                   (symbol->string fn-name)
                                                   " rounds=" (number->string rounds)
                                                   " out=" out-patch-path "\n"))
                                   0))
                             (begin
                               (display-stderr
                                (string-append "[axiom-superopt] proved fn="
                                               (symbol->string fn-name)
                                               " rounds=" (number->string rounds) "\n"))
                               0)))
                       (begin
                         (proof-report-error! 'AXIOM-SUPEROPT-FAIL (list fn-name res)
                                              "Autonomous superoptimizer failed to find a verified patch within budget."
                                              "Inspect counterexample diagnostics or increase --max-rounds.")
                         2))))))))))
