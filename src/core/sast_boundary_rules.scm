;;; =======================================================================
;;; Proteus Compiler: Polyglot FFI / Wasm / Network Boundary SAST Pack
;;; Conforms to DSN-33-42 (§10.1, §10.2), Issue #1306 & Issue #1318
;;; =======================================================================
;;; Provides 5 declarative boundary rules on src/core/sast_rule_engine.scm:
;;;   1. SAST-FFI-001-SLICE-LEN    (CWE-125/CWE-787: unchecked bv-slice len)
;;;   2. SAST-FFI-002-GC-RAW-PTR   (CWE-416: raw c-ptr live across GC alloc)
;;;   3. SAST-FFI-003-EVAL-SHELL   (CWE-78/CWE-94: dynamic eval / shell cmd)
;;;   4. SAST-WASM-001-IMPORT-LEAK (CWE-284: unauthorized Wasm host import)
;;;   5. SAST-NET-001-UNBOUNDED-READ (CWE-400: unbounded socket/HTTP read loop)
;;;
;;; Self-hosting constraints:
;;;   - Zero local/global set! (boxed cells only)
;;;   - Binary + and * only; 1- or 2-arg - only
;;;   - No letrec, no dotted variadics, no first-class car/cdr, zero eval/load
;;;   - Zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Feature Controls & Budget Constants
;;; -----------------------------------------------------------------------

(define *sast-boundary-rules-enabled* (cons #t '()))
(define *sast-boundary-rules-registered* (cons #f '()))
(define *sbr-step-cap* 20000)
(define *sbr-depth-cap* 64)

(define (sast-enable-boundary-rules!)
  (set-car! *sast-boundary-rules-enabled* #t))

(define (sast-disable-boundary-rules!)
  (set-car! *sast-boundary-rules-enabled* #f))

(define (sast-boundary-rules-enabled?)
  (car *sast-boundary-rules-enabled*))

;;; -----------------------------------------------------------------------
;;; 2. Small Pure Helpers & Sparse Node-Facts Table
;;; -----------------------------------------------------------------------

(define (%sbr-set-add lst sym)
  (cond
    ((not (symbol? sym)) lst)
    ((memq sym lst) lst)
    (else (cons sym lst))))

(define (%sbr-set-union a b)
  (let loop ((xs b) (acc a))
    (if (null? xs)
        acc
        (loop (cdr xs) (%sbr-set-add acc (car xs))))))

(define (%sbr-str-contains? hay needle)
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

(define (%sbr-record-fact! table-box node tag syms)
  (if (and (pair? node) (symbol? (car node)) (pair? syms))
      (let* ((head (car node))
             (hbucket (assq head (car table-box)))
             (existing (if hbucket (assq node (cdr hbucket)) #f))
             (cur-facts (if existing (cdr existing) '()))
             (fb (assq tag cur-facts))
             (new-facts (if fb
                            (let ((merged (%sbr-set-union (cdr fb) syms)))
                              (cons (cons tag merged)
                                    (let rem ((xs cur-facts) (acc '()))
                                      (cond
                                        ((null? xs) (reverse acc))
                                        ((eq? (caar xs) tag) (rem (cdr xs) acc))
                                        (else (rem (cdr xs) (cons (car xs) acc)))))))
                            (cons (cons tag syms) cur-facts))))
        (cond
          (existing (set-cdr! existing new-facts))
          (hbucket (set-cdr! hbucket (cons (cons node new-facts) (cdr hbucket))))
          (else (set-car! table-box (cons (list head (cons node new-facts)) (car table-box))))))))

(define (sast-boundary-node-facts-lookup bfacts node)
  (if (or (not (pair? bfacts)) (not (pair? node)) (not (symbol? (car node))))
      #f
      (let ((bucket (assq (car node) bfacts)))
        (if bucket
            (let ((hit (assq node (cdr bucket))))
              (if hit (cdr hit) #f))
            #f))))

;;; -----------------------------------------------------------------------
;;; 3. Fast Pre-Filter (Zero Allocation When Form Has No Boundary Ops)
;;; -----------------------------------------------------------------------

(define *sbr-interest-syms*
  '(%call-foreign define-foreign bv-slice c-ptr tagged-ptr
    socket-recv tcp-recv tcp-recv-into! read-line))

(define (%sbr-form-has-boundary-interest? form depth)
  (cond
    ((> depth *sbr-depth-cap*) #f)
    ((symbol? form) (if (memq form *sbr-interest-syms*) #t #f))
    ((pair? form)
     (if (eq? (car form) 'quote)
         (let ((inner (if (pair? (cdr form)) (cadr form) #f)))
           (and (pair? inner) (%sbr-form-has-boundary-interest? inner (+ depth 1))))
         (or (%sbr-form-has-boundary-interest? (car form) (+ depth 1))
             (%sbr-form-has-boundary-interest? (cdr form) (+ depth 1)))))
    (else #f)))

;;; -----------------------------------------------------------------------
;;; 4. Boundary Fact Helpers (FFI Slice, GC Raw Ptr, Net Read Loop)
;;; -----------------------------------------------------------------------

(define *sbr-gc-alloc-ops*
  '(cons list vector make-vector make-bytevector string-append
    bytevector-append open-output-string %alloc %managed-alloc))

(define *sbr-net-read-ops*
  '(socket-recv tcp-recv tcp-recv-into! read-line))

(define *sbr-net-grow-ops*
  '(append cons bytevector-append string-append write-bytevector write-string display))

(define (%sbr-extract-call-foreign-spec expr)
  (if (and (pair? expr)
           (eq? (car expr) '%call-foreign)
           (pair? (cdr expr))
           (pair? (cadr expr))
           (eq? (car (cadr expr)) 'quote)
           (pair? (cdr (cadr expr)))
           (list? (cadr (cadr expr))))
      (cadr (cadr expr))
      #f))

(define (%sbr-raw-ptr-ret-type? ty)
  (or (memq ty '(ptr c-ptr tagged-ptr))
      (and (pair? ty) (memq (car ty) '(ptr c-ptr tagged-ptr)))))

(define (%sbr-call-foreign-returns-raw-ptr? expr)
  (let ((spec (%sbr-extract-call-foreign-spec expr)))
    (and spec (>= (length spec) 2) (%sbr-raw-ptr-ret-type? (list-ref spec 1)))))

(define (%sbr-call-foreign-cb-sync? spec)
  (and spec (>= (length spec) 6) (list-ref spec 5) #t))

(define (%sbr-arg-types-have-bv-slice? arg-types)
  (and (list? arg-types)
       (let loop ((xs arg-types))
         (cond
           ((null? xs) #f)
           ((eq? (car xs) 'bv-slice) #t)
           ((and (pair? (car xs)) (eq? (caar xs) 'bv-slice)) #t)
           (else (loop (cdr xs)))))))

(define (%sbr-expr-has-sym? expr sym depth)
  (cond
    ((> depth 20) #f)
    ((eq? expr sym) #t)
    ((pair? expr)
     (if (eq? (car expr) 'quote)
         #f
         (or (%sbr-expr-has-sym? (car expr) sym (+ depth 1))
             (%sbr-expr-has-sym? (cdr expr) sym (+ depth 1)))))
    (else #f)))

(define (%sbr-expr-has-any-op? expr ops depth)
  (cond
    ((or (> depth 24) (not (pair? expr))) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (symbol? (car expr)) (memq (car expr) ops)) #t)
    (else
     (or (%sbr-expr-has-any-op? (car expr) ops (+ depth 1))
         (%sbr-expr-has-any-op? (cdr expr) ops (+ depth 1))))))

(define (%sbr-bound-ident? sym)
  (if (not (symbol? sym))
      #f
      (let ((s (symbol->string sym)))
        (or (%sbr-str-contains? s "max")
            (%sbr-str-contains? s "cap")
            (%sbr-str-contains? s "limit")
            (%sbr-str-contains? s "space")
            (%sbr-str-contains? s "chunk")
            (%sbr-str-contains? s "budget")
            (%sbr-str-contains? s "need")
            (%sbr-str-contains? s "want")))))

(define (%sbr-has-upper-bound-guard? expr depth)
  (cond
    ((or (> depth 24) (not (pair? expr))) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (memq (car expr) '(< <= > >=)) (>= (length expr) 3))
     (let ((a (cadr expr))
           (b (caddr expr)))
       (if (or (%sbr-bound-ident? a)
               (%sbr-bound-ident? b)
               (and (integer? a) (> a 1))
               (and (integer? b) (> b 1))
               (%sbr-expr-has-sym? a 'bytevector-length 0)
               (%sbr-expr-has-sym? b 'bytevector-length 0)
               (and (integer? b) (= b 0) (symbol? a) (%sbr-bound-ident? a))
               (and (integer? a) (= a 0) (symbol? b) (%sbr-bound-ident? b)))
           #t
           (or (%sbr-has-upper-bound-guard? a (+ depth 1))
               (%sbr-has-upper-bound-guard? b (+ depth 1))))))
    (else
     (or (%sbr-has-upper-bound-guard? (car expr) (+ depth 1))
         (%sbr-has-upper-bound-guard? (cdr expr) (+ depth 1))))))

(define (%sbr-expr-has-slice-guard? expr depth)
  (cond
    ((or (> depth 20) (not (pair? expr))) #f)
    ((eq? (car expr) 'quote) #f)
    ((and (memq (car expr) '(< <= > >= =))
          (%sbr-expr-has-sym? expr 'bytevector-length 0))
     #t)
    (else
     (or (%sbr-expr-has-slice-guard? (car expr) (+ depth 1))
         (%sbr-expr-has-slice-guard? (cdr expr) (+ depth 1))))))

(define (%sbr-arg-var-sym arg)
  (cond
    ((symbol? arg) arg)
    ((and (pair? arg) (eq? (car arg) 'bv-slice) (pair? (cdr arg)) (symbol? (cadr arg)))
     (cadr arg))
    (else #f)))

(define (%sbr-explicit-bv-slice-arg? arg)
  (and (pair? arg)
       (eq? (car arg) 'bv-slice)
       (>= (length arg) 4)))

(define (%sbr-collect-live-args args live-ptrs)
  (let loop ((xs args) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((v (%sbr-arg-var-sym (car xs))))
          (if (and v (memq v live-ptrs))
              (loop (cdr xs) (%sbr-set-add acc v))
              (loop (cdr xs) acc))))))

;;; -----------------------------------------------------------------------
;;; 5. Single-Pass O(N) Scheme Boundary Analyzer
;;; -----------------------------------------------------------------------

(define (%sbr-tick! steps-box)
  (let ((n (+ (car steps-box) 1)))
    (set-car! steps-box n)
    (<= n *sbr-step-cap*)))

(define (%sbr-walk-seq exprs raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box)
  (let loop ((xs exprs) (rp raw-ptrs) (gc gc-crossed?))
    (cond
      ((null? xs) (cons rp gc))
      ((not (pair? xs)) (cons rp gc))
      (else
       (let ((res (%sbr-walk-expr (car xs) rp gc slice-guarded? (+ depth 1) table-box steps-box)))
         (loop (cdr xs) (car res) (cdr res)))))))

(define (%sbr-walk-expr expr raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box)
  (cond
    ((or (not (pair? expr)) (> depth *sbr-depth-cap*) (not (%sbr-tick! steps-box)))
     (cons raw-ptrs gc-crossed?))
    (else
     (let ((head (car expr))
           (args (cdr expr)))
       (cond
         ((memq head '(quote import export define-syntax syntax-rules))
          (cons raw-ptrs gc-crossed?))
         ((eq? head '%proof-seal)
          (if (and (pair? args) (pair? (cdr args)) (pair? (cddr args)))
              (%sbr-walk-expr (cadddr expr) raw-ptrs gc-crossed? slice-guarded? (+ depth 1) table-box steps-box)
              (cons raw-ptrs gc-crossed?)))
         ((eq? head '%call-foreign)
          (let* ((spec (%sbr-extract-call-foreign-spec expr))
                 (arg-types (if (and spec (>= (length spec) 4)) (list-ref spec 3) '()))
                 (f-args (if (and (pair? args) (pair? (cdr args))) (cdr args) '()))
                 (cb-sync? (%sbr-call-foreign-cb-sync? spec))
                 (has-slice-type? (%sbr-arg-types-have-bv-slice? arg-types))
                 (has-explicit-slice? (let sl ((xs f-args))
                                        (and (pair? xs)
                                             (or (%sbr-explicit-bv-slice-arg? (car xs))
                                                 (sl (cdr xs))))))
                 (slice-risk? (and (not slice-guarded?)
                                   (or has-explicit-slice?
                                       (and has-slice-type?
                                            (let il ((ts arg-types))
                                              (and (pair? ts)
                                                   (or (memq (car ts) '(i32 u32 i64 u64 int))
                                                       (il (cdr ts)))))))))
                 (live-hits (if (and (not cb-sync?) (pair? gc-crossed?))
                                (%sbr-collect-live-args f-args gc-crossed?)
                                '())))
            (if slice-risk?
                (%sbr-record-fact! table-box expr ':ffi-slice-unchecked (list '%call-foreign)))
            (if (pair? live-hits)
                (%sbr-record-fact! table-box expr ':gc-raw-ptr-live live-hits))
            (%sbr-walk-seq f-args raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box)))
         ((eq? head 'if)
          (if (and (pair? args) (pair? (cdr args)))
              (let* ((cnd (car args))
                     (thn (cadr args))
                     (els (if (pair? (cddr args)) (caddr args) #f))
                     (rc (%sbr-walk-expr cnd raw-ptrs gc-crossed? slice-guarded? (+ depth 1) table-box steps-box))
                     (thn-sg? (or slice-guarded? (%sbr-expr-has-slice-guard? cnd 0)))
                     (rt (%sbr-walk-expr thn (car rc) (cdr rc) thn-sg? (+ depth 1) table-box steps-box))
                     (re (if els
                             (%sbr-walk-expr els (car rc) (cdr rc) slice-guarded? (+ depth 1) table-box steps-box)
                             rc)))
                (cons (%sbr-set-union (car rt) (car re))
                      (%sbr-set-union (cdr rt) (cdr re))))
              (cons raw-ptrs gc-crossed?)))
         ((eq? head 'cond)
          (let cloop ((cs args) (rp raw-ptrs) (gc gc-crossed?))
            (if (null? cs)
                (cons rp gc)
                (let ((c (car cs)))
                  (if (pair? c)
                      (let* ((test (car c))
                             (body (cdr c))
                             (rt (if (eq? test 'else)
                                     (cons rp gc)
                                     (%sbr-walk-expr test rp gc slice-guarded? (+ depth 1) table-box steps-box)))
                             (bsg? (or slice-guarded?
                                       (and (not (eq? test 'else))
                                            (%sbr-expr-has-slice-guard? test 0)))))
                        (%sbr-walk-seq body (car rt) (cdr rt) bsg? depth table-box steps-box)
                        (cloop (cdr cs) rp gc))
                      (cloop (cdr cs) rp gc))))))
         ((memq head '(let let* letrec letrec*))
          (let* ((named? (and (eq? head 'let) (pair? args) (symbol? (car args))))
                 (loop-name (if named? (car args) #f))
                 (tail (if named? (cdr args) args))
                 (bindings (if (and (pair? tail) (list? (car tail))) (car tail) '()))
                 (body (if (pair? tail) (cdr tail) '())))
            ;; Check SAST-NET-001-UNBOUNDED-READ on named-let loops
            (if (and named?
                     (pair? bindings)
                     (%sbr-expr-has-any-op? body *sbr-net-read-ops* 0)
                     (%sbr-expr-has-any-op? body *sbr-net-grow-ops* 0)
                     (not (%sbr-has-upper-bound-guard? body 0)))
                (%sbr-record-fact! table-box expr ':unbounded-net-read (list loop-name)))
            ;; Walk bindings & track raw-ptr variables
            (let bloop ((bs bindings) (rp raw-ptrs) (gc gc-crossed?))
              (if (null? bs)
                  (let ((res (%sbr-walk-seq body rp gc slice-guarded? depth table-box steps-box)))
                    (if (and (not named?) (eq? head 'let))
                        (cons raw-ptrs gc-crossed?)
                        res))
                  (let ((b (car bs)))
                    (if (and (pair? b) (symbol? (car b)) (pair? (cdr b)))
                        (let* ((bvar (car b))
                               (binit (cadr b))
                               (ri (%sbr-walk-expr binit rp gc slice-guarded? (+ depth 1) table-box steps-box))
                               (next-rp (if (%sbr-call-foreign-returns-raw-ptr? binit)
                                            (%sbr-set-add (car ri) bvar)
                                            (car ri))))
                          (bloop (cdr bs) next-rp (cdr ri)))
                        (bloop (cdr bs) rp gc)))))))
         ((eq? head 'define)
          (if (pair? args)
              (%sbr-walk-seq (cdr args) '() '() #f depth table-box steps-box)
              (cons raw-ptrs gc-crossed?)))
         ((eq? head 'lambda)
          (if (pair? args)
              (%sbr-walk-seq (cdr args) '() '() #f depth table-box steps-box)
              (cons raw-ptrs gc-crossed?)))
         ((eq? head 'begin)
          (%sbr-walk-seq args raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box))
         ((and (symbol? head) (memq head *sbr-gc-alloc-ops*))
          (let ((ri (%sbr-walk-seq args raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box)))
            (cons (car ri) (%sbr-set-union (cdr ri) (car ri)))))
         (else
          (%sbr-walk-seq expr raw-ptrs gc-crossed? slice-guarded? depth table-box steps-box)))))))

(define (sast-analyze-scheme-boundary-facts form)
  (if (not (%sbr-form-has-boundary-interest? form 0))
      '()
      (let ((table-box (cons '() '()))
            (steps-box (cons 0 '())))
        (%sbr-walk-expr form '() '() #f 0 table-box steps-box)
        (car table-box))))

;;; -----------------------------------------------------------------------
;;; 6. Wasm Binary Section 2 (Import) Parser & Auditor (CWE-125 / CWE-284)
;;; -----------------------------------------------------------------------

(define (%sbr-read-uleb128-bounded bv pos end)
  (let loop ((p pos) (shift 0) (acc 0))
    (cond
      ((>= p end) #f)
      ((> shift 35) #f)
      (else
       (let* ((b (bytevector-u8-ref bv p))
              (val (+ acc (arithmetic-shift (bitwise-and b 127) shift))))
         (if (= (bitwise-and b 128) 0)
             (cons val (+ p 1))
             (loop (+ p 1) (+ shift 7) val)))))))

(define (%sbr-bv-ascii-str bv start len)
  (let ((p (open-output-string)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (display (integer->char (bytevector-u8-ref bv (+ start i))) p)
            (loop (+ i 1)))))
    (get-output-string p)))

(define (%sbr-skip-limits-bounded bv pos end)
  (if (>= pos end)
      #f
      (let* ((flag (bytevector-u8-ref bv pos))
             (r1 (%sbr-read-uleb128-bounded bv (+ pos 1) end)))
        (cond
          ((not r1) #f)
          ((= flag 0) (cdr r1))
          ((= flag 1)
           (let ((r2 (%sbr-read-uleb128-bounded bv (cdr r1) end)))
             (if r2 (cdr r2) #f)))
          (else #f)))))

(define (%sbr-extract-wasm-imports bv)
  (let ((total (bytevector-length bv)))
    (if (or (< total 8)
            (not (= (bytevector-u8-ref bv 0) 0))
            (not (= (bytevector-u8-ref bv 1) 97))
            (not (= (bytevector-u8-ref bv 2) 115))
            (not (= (bytevector-u8-ref bv 3) 109)))
        'malformed
        (let sloop ((pos 8) (acc '()))
          (if (>= pos total)
              (reverse acc)
              (let* ((sid (bytevector-u8-ref bv pos))
                     (lr (%sbr-read-uleb128-bounded bv (+ pos 1) total)))
                (if (not lr)
                    'malformed
                    (let* ((slen (car lr))
                           (sstart (cdr lr))
                           (send (+ sstart slen)))
                      (if (> send total)
                          'malformed
                          (if (not (= sid 2))
                              (sloop send acc)
                              (let ((cr (%sbr-read-uleb128-bounded bv sstart send)))
                                (if (not cr)
                                    'malformed
                                    (let iloop ((i 0) (p (cdr cr)) (iacc acc))
                                      (if (>= i (car cr))
                                          (sloop send iacc)
                                          (let ((mr (%sbr-read-uleb128-bounded bv p send)))
                                            (if (not mr)
                                                'malformed
                                                (let* ((mlen (car mr))
                                                       (mstart (cdr mr))
                                                       (p1 (+ mstart mlen)))
                                                  (if (> p1 send)
                                                      'malformed
                                                      (let ((fr (%sbr-read-uleb128-bounded bv p1 send)))
                                                        (if (not fr)
                                                            'malformed
                                                            (let* ((flen (car fr))
                                                                   (fstart (cdr fr))
                                                                   (p2 (+ fstart flen)))
                                                              (if (>= p2 send)
                                                                  'malformed
                                                                  (let* ((mod (%sbr-bv-ascii-str bv mstart mlen))
                                                                         (fld (%sbr-bv-ascii-str bv fstart flen))
                                                                         (kind (bytevector-u8-ref bv p2))
                                                                         (p3 (+ p2 1))
                                                                         (next-p
                                                                          (cond
                                                                            ((= kind 0)
                                                                             (let ((tr (%sbr-read-uleb128-bounded bv p3 send)))
                                                                               (if tr (cdr tr) #f)))
                                                                            ((= kind 1)
                                                                             (if (>= p3 send)
                                                                                 #f
                                                                                 (%sbr-skip-limits-bounded bv (+ p3 1) send)))
                                                                            ((= kind 2)
                                                                             (%sbr-skip-limits-bounded bv p3 send))
                                                                            ((= kind 3)
                                                                             (if (> (+ p3 2) send) #f (+ p3 2)))
                                                                            (else #f))))
                                                                    (if (not next-p)
                                                                        'malformed
                                                                        (iloop (+ i 1) next-p
                                                                               (cons (list 'wasm-import mod fld) iacc))))))))))))))))))))))))))

(define (sast-audit-wasm-imports target host-mode)
  (sast-ensure-boundary-rules!)
  (sast-reset-eval-fuel!)
  (let ((mode (if (symbol? host-mode) host-mode 'standalone))
        (imports (cond
                   ((bytevector? target) (%sbr-extract-wasm-imports target))
                   ((list? target) target)
                   (else 'malformed))))
    (cond
      ((eq? imports 'malformed)
       (sast-report-violation!
        'SAST-WASM-001-IMPORT-LEAK 'error '(wasm-import "<malformed>" "<invalid>")
        "Malformed or truncated Wasm binary during import section audit (CWE-125/CWE-284)"
        "Verify Wasm magic header, section lengths, and import table encoding.")
       #f)
      (else
       (let ((ctx (list (cons 'wasm-host-mode mode)))
             (ok-box (cons #t '())))
         (let loop ((xs imports))
           (if (pair? xs)
               (begin
                 (if (not (sast-eval-node-rules! 'wasm (car xs) (list 'wasm mode) ctx))
                     (set-car! ok-box #f))
                 (loop (cdr xs)))))
         (car ok-box))))))

;;; -----------------------------------------------------------------------
;;; 7. Built-in 5 Boundary Security Rules (Declarative #1316 Schema)
;;; -----------------------------------------------------------------------

(define (sast-register-boundary-rules!)
  ;; 1. SAST-FFI-001-SLICE-LEN
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-FFI-001-SLICE-LEN")
      (cwe "CWE-125/CWE-787")
      (severity error)
      (target-ir scheme)
      (head-tags (%call-foreign))
      (:match (%call-foreign ?spec ?args ...))
      (:where (fact-has? :ffi-slice-unchecked '%call-foreign))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked bv-slice length passed to foreign call")
      (fix-hint "Add (<= (+ off len) (bytevector-length bv)) guard before passing bv-slice to FFI.")))

  ;; 2. SAST-FFI-002-GC-RAW-PTR
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-FFI-002-GC-RAW-PTR")
      (cwe "CWE-416")
      (severity error)
      (target-ir scheme)
      (head-tags (%call-foreign))
      (:match (%call-foreign ?spec ?args ...))
      (:where (any-arg-fact? :gc-raw-ptr-live ?args))
      (:suppress-if-sealed :gc-safe)
      (message "Raw c-ptr/tagged-ptr held across GC-allocating operation before foreign call")
      (fix-hint "Copy native data into a managed bytevector or avoid holding raw c-ptr across GC allocations.")))

  ;; 3. SAST-FFI-003-EVAL-SHELL (dynamic eval, shell calls, sh -c)
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-FFI-003-EVAL-SHELL")
      (cwe "CWE-78/CWE-94")
      (severity error)
      (target-ir scheme)
      (head-tags (eval))
      (:match (eval ?code _ ...))
      (:where (non-literal? ?code))
      (:suppress-if-sealed :sanitized)
      (message "Dynamic eval of non-literal expression ?code")
      (fix-hint "Avoid dynamic eval; dispatch over a static allowlist of operations.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-FFI-003-EVAL-SHELL")
      (cwe "CWE-78/CWE-94")
      (severity error)
      (target-ir scheme)
      (head-tags (system popen process-shell))
      (:match ((or system popen process-shell) ?cmd _ ...))
      (:where (non-literal? ?cmd))
      (:suppress-if-sealed :sanitized)
      (message "Non-literal shell command ?cmd passed to shell execution")
      (fix-hint "Replace shell command concatenation with zero-shell (process-exec (list bin arg ...)).")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-FFI-003-EVAL-SHELL")
      (cwe "CWE-78/CWE-94")
      (severity error)
      (target-ir scheme)
      (head-tags (process-exec))
      (:match (process-exec (list (or "/bin/sh" "sh" "/bin/bash" "bash") "-c" ?cmd _ ...)))
      (:where (non-literal? ?cmd))
      (:suppress-if-sealed :sanitized)
      (message "Non-literal command ?cmd passed to shell via process-exec -c")
      (fix-hint "Invoke the target executable directly via (process-exec (list bin arg ...)) without sh -c.")))

  ;; 4. SAST-WASM-001-IMPORT-LEAK
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-WASM-001-IMPORT-LEAK")
      (cwe "CWE-284")
      (severity error)
      (target-ir wasm)
      (head-tags (wasm-import))
      (:match (wasm-import ?mod ?field))
      (:where (wasm-import-forbidden? ?mod ?field))
      (message "Unauthorized Wasm host import ?mod.?field")
      (fix-hint "Remove unauthorized host import or declare explicit wasm-js 4-import allowlist.")))

  ;; 5. SAST-NET-001-UNBOUNDED-READ
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-NET-001-UNBOUNDED-READ")
      (cwe "CWE-400")
      (severity warning)
      (target-ir scheme)
      (head-tags (let))
      (:match (let ?loop-name ?bindings ?body ...))
      (:where (fact-has? :unbounded-net-read ?loop-name))
      (:suppress-if-sealed :bounded-io)
      (message "Unbounded accumulating network read loop ?loop-name")
      (fix-hint "Enforce an explicit byte/line upper bound (e.g. *http-max-header-bytes*) in read loop ?loop-name.")))

  (set-car! *sast-boundary-rules-registered* #t)
  #t)

(define (sast-ensure-boundary-rules!)
  (if (and (car *sast-boundary-rules-enabled*)
           (not (car *sast-boundary-rules-registered*)))
      (sast-register-boundary-rules!)
      #f))

(sast-add-reset-hook!
 (lambda ()
   (set-car! *sast-boundary-rules-registered* #f)))
