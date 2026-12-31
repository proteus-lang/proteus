;;; =======================================================================
;;; Proteus Shared Backend Driver Infrastructure (SSOT)
;;; Conforms to DSN-33-13 §5.5, DSN-33-50 & Issue #1273 (Backend Phase B1)
;;; Shared across x86-64, AArch64, Portable C, and Wasm32 backends.
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - No internal defines, no lexical set!, binary +/*, no first-class car/cdr
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 0. Backend Output DCE Mode Flag (SSOT, Issues #1308 / #1405)
;;    Lives here so slim Wasm builds (proteus-compiler.wasm) that exclude
;;    src/lir/135_lir_dce.scm still link cleanly without extra stubs.
;; -----------------------------------------------------------------------

(define *backend-dce-output* (cons #f '()))

(define (backend-dce-output?)
  (car *backend-dce-output*))

(define (set-backend-dce-output! flag)
  (set-car! *backend-dce-output* (if flag #t #f)))

;; Shared Position-Independent Code (-fPIC) flag across x86-64 & AArch64 (Issue #1330)
(define *backend-fpic* (cons #f '()))
(define *x86-tls-gd* (cons #f '()))

(define (backend-fpic?)
  (car *backend-fpic*))

(define (set-backend-fpic! flag)
  (set-car! *backend-fpic* (if flag #t #f)))

;; -----------------------------------------------------------------------
;; 1. SSA Block-Parameter Table & Scanner
;; -----------------------------------------------------------------------

(define (backend-make-block-params)
  (cons '() '()))

(define (backend-reset-block-params! tbl)
  (set-car! tbl '()))

(define (backend-record-block-params! tbl lbl params)
  (let ((entry (assq lbl (car tbl))))
    (if entry
        (set-cdr! entry params)
        (set-car! tbl (cons (cons lbl params) (car tbl))))))

(define (backend-get-block-params tbl lbl)
  (let ((entry (assq lbl (car tbl))))
    (if entry (cdr entry) '())))

(define (backend-has-block-params? tbl lbl)
  (if (assq lbl (car tbl)) #t #f))

(define (backend-scan-blocks! tbl insts recurse? record-labels?)
  (backend-reset-block-params! tbl)
  (let loop ((is insts))
    (for-each
     (lambda (inst)
       (if (pair? inst)
           (cond
             ((eq? (car inst) '%block)
              (backend-record-block-params! tbl (cadr inst) (caddr inst))
              (if (and recurse? (pair? (cdddr inst)))
                  (loop (cdddr inst))))
             ((and record-labels? (eq? (car inst) '%label))
              (backend-record-block-params! tbl (cadr inst) '())))))
     is)))

;; -----------------------------------------------------------------------
;; 2. Exception-Safe Per-Function Mode Switching (CWE-703 / CWE-755)
;; -----------------------------------------------------------------------

(define (backend-with-box-state box next thunk)
  (let ((prev (car box)))
    (if (eq? prev next)
        (thunk)
        (begin
          (set-car! box next)
          (let ((res (guard (ex (else
                                 (set-car! box prev)
                                 (raise ex)))
                       (thunk))))
            (set-car! box prev)
            res)))))

(define (backend-with-fn-c-tu box decl thunk)
  (let ((next (lir-decl-c99-mode decl (car box))))
    (backend-with-box-state box next thunk)))

(define (backend-with-fn-gc-mode box decl thunk)
  (let* ((prev (car box))
         (prev-c-tu? (eq? prev 'c-tu))
         (want-c-tu? (lir-decl-c99-mode decl prev-c-tu?))
         (next (cond
                 ((eq? prev-c-tu? want-c-tu?) prev)
                 (want-c-tu? 'c-tu)
                 (else 'none))))
    (backend-with-box-state box next thunk)))

;; -----------------------------------------------------------------------
;; 3. Program Clause Extraction & Function Inspection
;; -----------------------------------------------------------------------

(define (backend-program-clause-val prog key default)
  (let ((clause (assq key (cdr prog))))
    (if (and clause (pair? (cdr clause)))
        (cadr clause)
        default)))

(define (backend-program-extra-clauses prog)
  (let ((body (cdr prog)))
    (let loop ((keys '(weak-fns weak-data aliases top-asm)) (acc '()))
      (if (null? keys)
          (reverse acc)
          (let ((clause (assq (car keys) body)))
            (loop (cdr keys)
                  (if clause (cons clause acc) acc)))))))

(define (backend-program-has-fn? funcs name-str label->str)
  (let loop ((fs funcs))
    (cond
      ((null? fs) #f)
      ((string=? (label->str (cadar fs)) name-str) #t)
      (else (loop (cdr fs))))))

(define (backend-collect-c99-fn-syms funcs tu-c99?)
  (let loop ((fs funcs) (acc '()))
    (cond
      ((null? fs) (reverse acc))
      ((and (pair? (car fs))
            (lir-decl-c99-mode (car fs) tu-c99?)
            (symbol? (cadar fs)))
       (loop (cdr fs) (cons (cadar fs) acc)))
      (else (loop (cdr fs) acc)))))

;; -----------------------------------------------------------------------
;; 4. Shared Backend Output DCE / Runtime Tree-Shaking Engine (Issue #1309)
;;    LVN-safe purely functional BFS, linear O(N) C/GAS scanners, and
;;    Wasm-Preview-compatible line-sink capture (no with-emit-line-sink,
;;    no open-output-string + write-char).
;; -----------------------------------------------------------------------

(define *backend-dce-asm-active* (cons #f '()))

(define (backend-dce-asm-active?)
  (car *backend-dce-asm-active*))

(define (backend-with-dce-asm-active active? thunk)
  (backend-with-box-state *backend-dce-asm-active* (if active? #t #f) thunk))

(define (backend-capture-emitted-lines thunk)
  (let ((prev (get-emit-line-sink))
        (acc (cons '() '())))
    (set-emit-line-sink!
     (lambda (line)
       (set-car! acc (cons (if (string? line) line "") (car acc)))))
    (let ((ok (guard (ex (else
                          (set-emit-line-sink! prev)
                          (raise ex)))
                (thunk)
                #t)))
      (set-emit-line-sink! prev)
      (if ok (reverse (car acc)) '()))))

(define (backend-emit-captured-lines! lines)
  (let loop ((ls lines))
    (if (pair? ls)
        (begin
          (emit (car ls))
          (loop (cdr ls))))))

(define (backend-program-has-asm? prog)
  (pf-has-asm? (backend-analyze-program-facts prog)))

(define (%bd-str-hash256 s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (>= i n)
          (modulo h 256)
          (loop (+ i 1)
                (modulo (+ (* h 33) (char->integer (string-ref s i))) 65536))))))

(define (%bd-ht-has? ht key)
  (if (member key (vector-ref ht (%bd-str-hash256 key))) #t #f))

(define (%bd-ht-add-unique! ht key)
  (let* ((bi (%bd-str-hash256 key))
         (bkt (vector-ref ht bi)))
    (if (member key bkt)
        #f
        (begin
          (vector-set! ht bi (cons key bkt))
          #t))))

(define (%bd-ht-add-val! ht key val)
  (let* ((bi (%bd-str-hash256 key))
         (bkt (vector-ref ht bi))
         (entry (assoc key bkt)))
    (if entry
        (set-cdr! entry (cons val (cdr entry)))
        (vector-set! ht bi (cons (cons key (list val)) bkt)))))

(define (%bd-ht-get-list ht key)
  (let ((entry (assoc key (vector-ref ht (%bd-str-hash256 key)))))
    (if entry (cdr entry) '())))

(define (%bd-c-ident-start? ch)
  (let ((k (char->integer ch)))
    (or (and (>= k 65) (<= k 90))
        (and (>= k 97) (<= k 122))
        (= k 95))))

(define (%bd-c-ident-part? ch)
  (let ((k (char->integer ch)))
    (or (and (>= k 65) (<= k 90))
        (and (>= k 97) (<= k 122))
        (and (>= k 48) (<= k 57))
        (= k 95))))

(define (%bd-gas-ident-start? ch)
  (let ((k (char->integer ch)))
    (or (and (>= k 65) (<= k 90))
        (and (>= k 97) (<= k 122))
        (= k 95)
        (= k 46))))

(define (%bd-gas-ident-part? ch)
  (let ((k (char->integer ch)))
    (or (and (>= k 65) (<= k 90))
        (and (>= k 97) (<= k 122))
        (and (>= k 48) (<= k 57))
        (= k 95)
        (= k 46)
        (= k 36))))

(define (%bd-scan-c-line s len in-blk? seen acc)
  (let loop ((i 0) (blk? in-blk?) (res acc))
    (if (>= i len)
        (cons blk? res)
        (let ((ch (string-ref s i)))
          (cond
            (blk?
             (if (and (char=? ch #\*)
                      (< (+ i 1) len)
                      (char=? (string-ref s (+ i 1)) #\/))
                 (loop (+ i 2) #f res)
                 (loop (+ i 1) #t res)))
            ((and (char=? ch #\/) (< (+ i 1) len))
             (let ((nx (string-ref s (+ i 1))))
               (cond
                 ((char=? nx #\/) (cons #f res))
                 ((char=? nx #\*) (loop (+ i 2) #t res))
                 (else (loop (+ i 1) #f res)))))
            ((or (char=? ch #\") (char=? ch #\'))
             (let sloop ((j (+ i 1)))
               (cond
                 ((>= j len) (loop len #f res))
                 ((and (char=? (string-ref s j) #\\) (< (+ j 1) len))
                  (sloop (+ j 2)))
                 ((char=? (string-ref s j) ch)
                  (loop (+ j 1) #f res))
                 (else (sloop (+ j 1))))))
            ((%bd-c-ident-start? ch)
             (let tloop ((j (+ i 1)))
               (if (and (< j len) (%bd-c-ident-part? (string-ref s j)))
                   (tloop (+ j 1))
                   (let ((tok-len (- j i)))
                     (if (>= tok-len 2)
                         (let ((tok (substring s i j)))
                           (if (%bd-ht-add-unique! seen tok)
                               (loop j #f (cons tok res))
                               (loop j #f res)))
                         (loop j #f res))))))
            (else (loop (+ i 1) #f res)))))))

(define (backend-scan-c-idents lines)
  (let ((seen (make-vector 256 '())))
    (let loop ((ls lines) (blk? #f) (acc '()))
      (if (null? ls)
          (reverse acc)
          (let* ((s (car ls))
                 (r (%bd-scan-c-line s (string-length s) blk? seen acc)))
            (loop (cdr ls) (car r) (cdr r)))))))

(define (%bd-scan-gas-line s len seen acc)
  (let loop ((i 0) (res acc))
    (if (>= i len)
        res
        (let ((ch (string-ref s i)))
          (cond
            ((char=? ch #\#) res)
            ((and (char=? ch #\/) (< (+ i 1) len) (char=? (string-ref s (+ i 1)) #\/))
             res)
            ((char=? ch #\")
             (let sloop ((j (+ i 1)))
               (cond
                 ((>= j len) res)
                 ((and (char=? (string-ref s j) #\\) (< (+ j 1) len))
                  (sloop (+ j 2)))
                 ((char=? (string-ref s j) #\")
                  (loop (+ j 1) res))
                 (else (sloop (+ j 1))))))
            ((%bd-gas-ident-start? ch)
             (let tloop ((j (+ i 1)))
               (if (and (< j len) (%bd-gas-ident-part? (string-ref s j)))
                   (tloop (+ j 1))
                   (let ((tok-len (- j i)))
                     (if (>= tok-len 2)
                         (let ((tok (substring s i j)))
                           (if (%bd-ht-add-unique! seen tok)
                               (loop j (cons tok res))
                               (loop j res)))
                         (loop j res))))))
            (else (loop (+ i 1) res)))))))

(define (backend-scan-gas-idents lines)
  (let ((seen (make-vector 256 '())))
    (let loop ((ls lines) (acc '()))
      (if (null? ls)
          (reverse acc)
          (let* ((s (car ls))
                 (r (%bd-scan-gas-line s (string-length s) seen acc)))
            (loop (cdr ls) r))))))

(define (backend-treeshake-units units seed-syms)
  (let* ((n (length units))
         (unit-vec (list->vector units))
         (live-vec (make-vector n #f))
         (def-ht (make-vector 256 '()))
         (seen-ht (make-vector 256 '())))
    ;; Index defs -> list of unit indices (supports decl + def sharing a symbol)
    (let iloop ((i 0))
      (if (< i n)
          (let ((u (vector-ref unit-vec i)))
            (let dloop ((ds (vector-ref u 1)))
              (if (pair? ds)
                  (begin
                    (%bd-ht-add-val! def-ht (car ds) i)
                    (dloop (cdr ds)))))
            (iloop (+ i 1)))))
    ;; Initial queue: seed-syms + refs of all root units
    (let ((init-q
           (let rloop ((i 0) (q seed-syms))
             (if (>= i n)
                 q
                 (let ((u (vector-ref unit-vec i)))
                   (if (vector-ref u 0)
                       (begin
                         (vector-set! live-vec i #t)
                         (rloop (+ i 1) (append (vector-ref u 2) q)))
                       (rloop (+ i 1) q)))))))
      ;; Purely functional LVN-safe BFS (queue passed as loop parameter)
      (let bfs ((q init-q))
        (if (pair? q)
            (let ((sym (car q))
                  (rest (cdr q)))
              (if (not (%bd-ht-add-unique! seen-ht sym))
                  (bfs rest)
                  (let ((idxs (%bd-ht-get-list def-ht sym)))
                    (let uloop ((is idxs) (nq rest))
                      (if (null? is)
                          (bfs nq)
                          (let ((idx (car is)))
                            (if (vector-ref live-vec idx)
                                (uloop (cdr is) nq)
                                (begin
                                  (vector-set! live-vec idx #t)
                                  (uloop (cdr is)
                                         (append (vector-ref (vector-ref unit-vec idx) 2) nq)))))))))))))
    ;; Emit live units strictly preserving original canonical order
    (let oloop ((i 0) (acc '()))
      (if (>= i n)
          (reverse acc)
          (let ((u (vector-ref unit-vec i)))
            (if (or (vector-ref u 0) (vector-ref live-vec i))
                (oloop (+ i 1) (cons (vector-ref u 3) acc))
                (oloop (+ i 1) acc)))))))

(define (%bd-trim-left s)
  (let ((n (string-length s)))
    (let loop ((i 0))
      (if (and (< i n)
               (let ((ch (string-ref s i)))
                 (or (char=? ch #\space) (char=? ch #\tab))))
          (loop (+ i 1))
          (if (= i 0) s (substring s i n))))))

(define (%bd-str-prefix? s pfx)
  (let ((sn (string-length s))
        (pn (string-length pfx)))
    (and (>= sn pn)
         (string=? (substring s 0 pn) pfx))))

(define (%bd-gas-section-dir? trimmed)
  (or (%bd-str-prefix? trimmed ".section ")
      (%bd-str-prefix? trimmed ".section\t")
      (string=? trimmed ".text")
      (%bd-str-prefix? trimmed ".text ")
      (string=? trimmed ".data")
      (%bd-str-prefix? trimmed ".data ")
      (string=? trimmed ".rodata")
      (%bd-str-prefix? trimmed ".rodata ")
      (string=? trimmed ".bss")
      (%bd-str-prefix? trimmed ".bss ")))

(define (%bd-gas-align-dir? trimmed)
  (or (%bd-str-prefix? trimmed ".align ")
      (%bd-str-prefix? trimmed ".align\t")
      (%bd-str-prefix? trimmed ".balign ")
      (%bd-str-prefix? trimmed ".balign\t")
      (%bd-str-prefix? trimmed ".p2align ")
      (%bd-str-prefix? trimmed ".p2align\t")))

(define (%bd-gas-section-name trimmed)
  (let ((n (string-length trimmed)))
    (if (not (or (%bd-str-prefix? trimmed ".section ")
                 (%bd-str-prefix? trimmed ".section\t")))
        #f
        (let skip ((i 9))
          (if (and (< i n)
                   (let ((ch (string-ref trimmed i)))
                     (or (char=? ch #\space) (char=? ch #\tab))))
              (skip (+ i 1))
              (let end ((j i))
                (if (and (< j n)
                         (let ((ch (string-ref trimmed j)))
                           (not (or (char=? ch #\,) (char=? ch #\space) (char=? ch #\tab)))))
                    (end (+ j 1))
                    (if (> j i) (substring trimmed i j) #f))))))))

(define (%bd-gas-extract-label trimmed)
  (let ((n (string-length trimmed)))
    (if (or (= n 0) (not (%bd-gas-ident-start? (string-ref trimmed 0))))
        #f
        (let loop ((i 1))
          (cond
            ((>= i n) #f)
            ((char=? (string-ref trimmed i) #\:)
             (if (>= i 2) (substring trimmed 0 i) #f))
            ((%bd-gas-ident-part? (string-ref trimmed i))
             (loop (+ i 1)))
            (else #f))))))

(define (%bd-gas-make-unit sec-line unit-lines root-sec? root-lbl?)
  (let* ((sec-trim (%bd-trim-left sec-line))
         (sec-name (%bd-gas-section-name sec-trim))
         (defs-init (if (and sec-name
                             (not (%bd-str-prefix? sec-name ".text"))
                             (not (%bd-str-prefix? sec-name ".rodata"))
                             (not (%bd-str-prefix? sec-name ".data"))
                             (not (%bd-str-prefix? sec-name ".bss"))
                             (not (%bd-str-prefix? sec-name ".note")))
                        (list (string-append "__start_" sec-name)
                              (string-append "__stop_" sec-name))
                        '()))
         (defs (let dloop ((ls unit-lines) (acc defs-init))
                 (if (null? ls)
                     (reverse acc)
                     (let* ((tr (%bd-trim-left (car ls)))
                            (lbl (%bd-gas-extract-label tr)))
                       (if lbl
                           (dloop (cdr ls) (cons lbl acc))
                           (dloop (cdr ls) acc))))))
         (refs (backend-scan-gas-idents unit-lines))
         (is-root? (or (root-sec? sec-trim unit-lines)
                       (let rloop ((ds defs))
                         (if (null? ds)
                             #f
                             (if (root-lbl? (car ds))
                                 #t
                                 (rloop (cdr ds))))))))
    (vector is-root? defs refs unit-lines)))

(define (%bd-split-plain-bss-lines bss-lines root-sec? root-lbl?)
  (let loop ((ls bss-lines) (pending-align '()) (cur '()) (weak-lines '()) (out '()))
    (if (null? ls)
        (let* ((out1 (if (pair? cur)
                         (cons (%bd-gas-make-unit "    .bss"
                                                  (cons "    .bss" (reverse cur))
                                                  root-sec? root-lbl?)
                               out)
                         out))
               (out2 (if (pair? weak-lines)
                         (cons (vector #t '() '() (cons "    .bss" (reverse weak-lines)))
                               out1)
                         out1)))
          (reverse out2))
        (let* ((line (car ls))
               (tr (%bd-trim-left line)))
          (cond
            ((string=? tr ".bss")
             (loop (cdr ls) pending-align cur weak-lines out))
            ((%bd-str-prefix? tr ".weak __")
             (loop (cdr ls) pending-align cur (cons line weak-lines) out))
            ((%bd-gas-align-dir? tr)
             (loop (cdr ls) (cons line pending-align) cur weak-lines out))
            ((%bd-str-prefix? tr ".globl ")
             (let* ((out1 (if (pair? cur)
                              (cons (%bd-gas-make-unit "    .bss"
                                                       (cons "    .bss" (reverse cur))
                                                       root-sec? root-lbl?)
                                    out)
                              out))
                    (new-cur (cons line pending-align)))
               (loop (cdr ls) '() new-cur weak-lines out1)))
            (else
             (let ((merged (if (pair? pending-align)
                               (cons line (append pending-align cur))
                               (cons line cur))))
               (loop (cdr ls) '() merged weak-lines out))))))))

(define (backend-split-gas-units lines root-sec? root-lbl?)
  (let loop ((ls lines) (sec-line "") (cur-rev '()) (units-rev '()))
    (let ((flush (lambda (units)
                   (if (null? cur-rev)
                       units
                       (let* ((ulines (reverse cur-rev))
                              (sec-tr (%bd-trim-left sec-line)))
                         (if (string=? sec-tr ".bss")
                             (let ((subs (%bd-split-plain-bss-lines ulines root-sec? root-lbl?)))
                               (append (reverse subs) units))
                             (cons (%bd-gas-make-unit sec-line ulines root-sec? root-lbl?)
                                   units)))))))
      (if (null? ls)
          (reverse (flush units-rev))
          (let* ((line (car ls))
                 (tr (%bd-trim-left line)))
            (if (%bd-gas-section-dir? tr)
                (loop (cdr ls) line (list line) (flush units-rev))
                (loop (cdr ls) sec-line (cons line cur-rev) units-rev)))))))

;; -----------------------------------------------------------------------
;; 5. Unified Program ABI Resource Aggregator (SSOT via lir_op_meta.scm)
;;    Issue #1402 / DSN-33-15 Phase D1 (prepares Phase D2 ProgramFacts)
;; -----------------------------------------------------------------------

(define (%bd-add-resource acc res)
  (if (memq res acc) acc (cons res acc)))

(define (%bd-merge-resources acc ress)
  (if (null? ress)
      acc
      (%bd-merge-resources (%bd-add-resource acc (car ress)) (cdr ress))))

(define (backend-program-abi-resources prog)
  (pf-abi-resources (backend-analyze-program-facts prog)))

;; -----------------------------------------------------------------------
;; 6. Unified Single-Pass ProgramFacts (Issue #1403 / DSN-33-15 Phase D2)
;;    Immutable 17-slot vector computed in ONE scan over %lir-program,
;;    backed by lir_op_meta.scm (SSOT), shared read-only across backends.
;; -----------------------------------------------------------------------

(define (make-program-facts has-asm? abi-resources all-gvars read-gvars
                            write-only-gvars uses-mem? uses-heap? uses-sp?
                            uses-tls? uses-fregs? uses-flags? cc-uses
                            features direct-callees foreign-callees
                            intrinsic-mem-flags)
  (vector 'program-facts
          has-asm?
          abi-resources
          all-gvars
          read-gvars
          write-only-gvars
          uses-mem?
          uses-heap?
          uses-sp?
          uses-tls?
          uses-fregs?
          uses-flags?
          cc-uses
          features
          direct-callees
          foreign-callees
          intrinsic-mem-flags))

(define (program-facts? x)
  (and (vector? x)
       (= (vector-length x) 17)
       (eq? (vector-ref x 0) 'program-facts)))

(define (pf-has-asm? pf) (vector-ref pf 1))
(define (pf-abi-resources pf) (vector-ref pf 2))
(define (pf-all-gvars pf) (vector-ref pf 3))
(define (pf-read-gvars pf) (vector-ref pf 4))
(define (pf-write-only-gvars pf) (vector-ref pf 5))
(define (pf-uses-mem? pf) (vector-ref pf 6))
(define (pf-uses-heap? pf) (vector-ref pf 7))
(define (pf-uses-sp? pf) (vector-ref pf 8))
(define (pf-uses-tls? pf) (vector-ref pf 9))
(define (pf-uses-fregs? pf) (vector-ref pf 10))
(define (pf-uses-flags? pf) (vector-ref pf 11))
(define (pf-cc-uses pf) (vector-ref pf 12))
(define (pf-features pf) (vector-ref pf 13))
(define (pf-direct-callees pf) (vector-ref pf 14))
(define (pf-foreign-callees pf) (vector-ref pf 15))
(define (pf-intrinsic-mem-flags pf) (vector-ref pf 16))

(define (%bd-slow-helper-sym? sym)
  (if (not (symbol? sym))
      #f
      (let* ((s (symbol->raw-name sym))
             (len (string-length s)))
        (and (>= len 15)
             (string=? (substring s 0 15) "__proteus_slow_")))))

(define (%bd-st-add-sym! st idx sym)
  (if (and (symbol? sym) (not (memq sym (vector-ref st idx))))
      (vector-set! st idx (cons sym (vector-ref st idx)))))

(define (%bd-st-record-cc! st cc)
  (let ((sym (cond ((symbol? cc) cc)
                   ((string? cc) (string->symbol cc))
                   (else cc))))
    (vector-set! st 10 (+ (vector-ref st 10) 1))
    (if (not (memq sym (vector-ref st 11)))
        (vector-set! st 11 (cons sym (vector-ref st 11))))))

(define (%bd-ascii-digit? ch)
  (let ((k (char->integer ch)))
    (and (>= k 48) (<= k 57))))

(define (%bd-pf-fpr-sym? s)
  (let* ((nm (symbol->raw-name s))
         (len (string-length nm))
         (idx (cond
                ((%bd-str-prefix? nm "%xmm") 4)
                ((%bd-str-prefix? nm "xmm") 3)
                ((or (%bd-str-prefix? nm "%f")
                     (%bd-str-prefix? nm "%d")
                     (%bd-str-prefix? nm "%v")) 2)
                (else #f))))
    (and idx
         (< idx len)
         (<= (- len idx) 2)
         (%bd-ascii-digit? (string-ref nm idx))
         (or (= len (+ idx 1)) (%bd-ascii-digit? (string-ref nm (+ idx 1)))))))

;; Single operand walk updating flat 21-slot state vector st.
(define (%bd-pf-scan-opnd x st)
  (cond
    ((symbol? x)
     (cond
       ((memq x '(%hp %r12 %hlim %r14))
        (vector-set! st 3 #t) (vector-set! st 4 #t))
       ((memq x '(%sp %rsp %fp %rbp))
        (vector-set! st 3 #t) (vector-set! st 5 #t))
       ((%bd-pf-fpr-sym? x)
        (vector-set! st 7 #t))))
    ((number? x)
     (if (not (integer? x)) (vector-set! st 7 #t)))
    ((pair? x)
     (let ((hd (car x)))
       (cond
         ((eq? hd '%mem) (vector-set! st 0 (%bd-add-resource (vector-ref st 0) 'mem)))
         ((eq? hd '%freg) (vector-set! st 0 (%bd-add-resource (vector-ref st 0) 'fregs))
                          (vector-set! st 7 #t))
         ((eq? hd '%stack) (vector-set! st 0 (%bd-add-resource (vector-ref st 0) 'sp))
                           (vector-set! st 3 #t) (vector-set! st 5 #t))
         ((eq? hd '%fi) (vector-set! st 0 (%bd-add-resource (vector-ref st 0) 'sp))))
       (%bd-pf-scan-opnd hd st)
       (%bd-pf-scan-opnd (cdr x) st)))))

(define *bd-pf-setjmp-syms*
  '(__proteus_setjmp setjmp _setjmp sigsetjmp __sigsetjmp
    __proteus_longjmp longjmp _longjmp siglongjmp))

(define *bd-pf-libm-syms*
  '(fabs sqrt floor ceil sin cos tan exp log))

(define *bd-pf-libc-syms*
  '(malloc calloc realloc free memcpy memmove memset memcmp memchr
    strlen strcpy strncpy strcat strcmp strncmp strchr strrchr strstr
    strspn strcspn strpbrk atoi atol strtol strtoll strtoul strtoull
    abs labs llabs printf snprintf sprintf vsnprintf vsprintf
    qsort bsearch __errno_location __errno abort __proteus_san_trap))

(define *bd-pf-printf-syms*
  '(printf snprintf sprintf vsnprintf vsprintf))

(define *bd-pf-direct-mem-ops*
  '(%load %store %load-typed %store-typed %load-byte-zx
    %vload-128 %vstore-128 %f80-ret-load %f80-ret-store
    %str-ref %global-addr
    %c-atomic-load %c-atomic-store %c-atomic-fetch-op %c-atomic-cmpxchg))

(define *bd-pf-direct-sp-ops*
  '(%alloc-stack %c-alloca %push %pop %push-handler %pop-handler
    %store-values-buf %dispatch-consumer))

(define *bd-pf-exn-extra-ops*
  '(%set-values-count %store-values-buf %syscall %call-closure))

(define *bd-pf-typed-fp-ops*
  '(%load-typed %store-typed %trunc %zext))

(define *bd-pf-setcc-ops*
  '(%setb %setbe %seta %setae))

(define *bd-pf-failclosed*
  (make-program-facts #t *lir-abi-all-resources* '() '() '()
                      #t #t #t #t #t #t
                      (list #f 0 '()) (list #f #f #f #f #f #f)
                      '() '() (list #t #t #t #t)))

;; Flat 21-slot mutable state vector (zero lexical set!, zero cons-box overhead):
;;  0:res 1:all-gv 2:read-gv 3:mem? 4:heap? 5:sp? 6:tls? 7:fregs? 8:flags?
;;  9:fcmp? 10:cc-cnt 11:cc-list 12:dcall 13:fcall 14:has-asm?
;;  15:fp? 16:libm? 17:sj? 18:libc? 19:exn? 20:bitop?
(define (%bd-pf-scan-insts insts st)
  (let loop ((xs insts))
    (if (pair? xs)
        (let ((inst (car xs)))
          (begin
            (if (pair? inst)
                (let ((op (car inst)))
                  (if (eq? op '%block)
                      (begin
                        (if (pair? (cddr inst)) (%bd-pf-scan-opnd (caddr inst) st))
                        (if (pair? (cdddr inst)) (%bd-pf-scan-insts (cdddr inst) st)))
                      (let* ((se (lir-op-side-effect inst))
                             (res (lir-op-abi-resources inst))
                             (all-res? (equal? res *lir-abi-all-resources*)))
                        (if (eq? op '%inline-asm) (vector-set! st 14 #t))
                        (vector-set! st 0 (%bd-merge-resources (vector-ref st 0) res))
                        (if (and (not all-res?) (memq 'fregs res))
                            (begin (vector-set! st 15 #t) (vector-set! st 7 #t)))
                        (if (and (not all-res?) (memq 'cc res)) (vector-set! st 19 #t))
                        (if (memq op *bd-pf-exn-extra-ops*) (vector-set! st 19 #t))
                        (if (and (memq op *bd-pf-typed-fp-ops*)
                                 (pair? (cdr inst))
                                 (let ((t (cadr inst))) (or (eq? t 'f32) (eq? t 'f64))))
                            (begin (vector-set! st 15 #t) (vector-set! st 7 #t)))
                        (if (eq? op '%c-bitop) (vector-set! st 20 #t))
                        (cond
                          ((eq? op '%global-ref)
                           (if (pair? (cddr inst))
                               (let ((gs (caddr inst)))
                                 (%bd-st-add-sym! st 1 gs) (%bd-st-add-sym! st 2 gs))))
                          ((eq? op '%global-set!)
                           (if (pair? (cdr inst)) (%bd-st-add-sym! st 1 (cadr inst))))
                          ((or (eq? op '%global-addr) (eq? op '%c-tls-addr))
                           (if (pair? (cddr inst)) (%bd-st-add-sym! st 2 (caddr inst)))))
                        (cond
                          ((or (eq? op '%alloc)
                               (eq? op '%capture-cc)
                               (and (not (eq? op '%direct-call)) (eq? se 'call))
                               (and (eq? se 'write-mem) (memq 'heap res) (not (eq? op '%box-flonum)))
                               all-res?)
                           (vector-set! st 3 #t) (vector-set! st 4 #t) (vector-set! st 5 #t)
                           (if (or all-res?
                                   (and (not (or (eq? op '%direct-call) (eq? op '%dispatch-consumer))) (eq? se 'call)))
                               (vector-set! st 6 #t)))
                          ((eq? op '%c-tls-addr) (vector-set! st 3 #t) (vector-set! st 6 #t))
                          ((memq op *bd-pf-direct-sp-ops*) (vector-set! st 3 #t) (vector-set! st 5 #t))
                          ((eq? op '%c-sp-adjust) (vector-set! st 5 #t))
                          ((memq op *bd-pf-direct-mem-ops*) (vector-set! st 3 #t)))
                        (cond
                          ((eq? op '%fcmp) (vector-set! st 9 #t) (vector-set! st 8 #t) (vector-set! st 7 #t))
                          ((eq? op '%capture-cc) (vector-set! st 7 #t) (vector-set! st 8 #t))
                          ((or (eq? op '%cmp) (eq? op '%raw-cmp)) (vector-set! st 8 #t))
                          ((eq? op '%jump-cond)
                           (vector-set! st 8 #t) (if (pair? (cdr inst)) (%bd-st-record-cc! st (cadr inst))))
                          ((eq? op '%jump-if-zero) (vector-set! st 8 #t) (%bd-st-record-cc! st 'je))
                          ((eq? op '%set-boolean)
                           (vector-set! st 8 #t) (if (pair? (cddr inst)) (%bd-st-record-cc! st (caddr inst))))
                          ((and (memq op *bd-pf-setcc-ops*) (= (length inst) 2))
                           (vector-set! st 8 #t)
                           (%bd-st-record-cc! st (cond ((eq? op '%setb) 'setb) ((eq? op '%setbe) 'setbe)
                                                       ((eq? op '%seta) 'seta) (else 'setae)))))
                        (cond
                          ((and (eq? op '%direct-call) (pair? (cdr inst)) (symbol? (cadr inst)))
                           (let ((tgt (cadr inst)))
                             (%bd-st-add-sym! st 12 tgt)
                             (if (or (eq? tgt '__proteus_setjmp) (eq? tgt '__proteus_longjmp))
                                 (begin (vector-set! st 17 #t) (vector-set! st 7 #t) (vector-set! st 8 #t)))
                             (if (eq? tgt '__proteus_san_trap) (vector-set! st 18 #t))
                             (if (or (eq? tgt 'qsort) (eq? tgt 'bsearch))
                                 (begin (vector-set! st 7 #t) (vector-set! st 8 #t)))))
                          ((and (or (eq? op '%c-call) (eq? op '%call-foreign)) (pair? (cdr inst)))
                           (let* ((fn (cadr inst))
                                  (fname (if (symbol? fn) (symbol->raw-name fn) fn))
                                  (fsym (if (string? fname) (string->symbol fname) fn)))
                             (%bd-st-add-sym! st 13 fsym)
                             (cond
                               ((memq fsym *bd-pf-setjmp-syms*)
                                (vector-set! st 17 #t) (vector-set! st 7 #t) (vector-set! st 8 #t))
                               ((memq fsym *bd-pf-libm-syms*)
                                (vector-set! st 15 #t) (vector-set! st 16 #t) (vector-set! st 7 #t)))
                             (if (memq fsym *bd-pf-libc-syms*) (vector-set! st 18 #t))
                             (if (or (eq? fsym 'qsort) (eq? fsym 'bsearch))
                                 (begin (vector-set! st 7 #t) (vector-set! st 8 #t)))
                             (if (memq fsym *bd-pf-printf-syms*) (vector-set! st 7 #t)))))
                        (%bd-pf-scan-opnd (cdr inst) st)))))
            (loop (cdr xs)))))))

(define (%bd-pf-ext-direct? dcallees fn-syms allow)
  (let loop ((xs dcallees))
    (cond
      ((null? xs) #f)
      ((and (not (memq (car xs) fn-syms))
            (not (%bd-slow-helper-sym? (car xs)))
            (not (memq (car xs) allow)))
       #t)
      (else (loop (cdr xs))))))

(define (backend-pf-has-unknown-direct-call? pf fn-syms scalar-allowlist)
  (%bd-pf-ext-direct? (pf-direct-callees pf) fn-syms scalar-allowlist))

(define (backend-pf-mem-usage pf fn-syms scalar-allowlist has-static-data?)
  (if (pf-has-asm? pf)
      (list #t #t #t #t)
      (let* ((intr (pf-intrinsic-mem-flags pf))
             (ext? (%bd-pf-ext-direct? (pf-direct-callees pf) fn-syms scalar-allowlist)))
        (list (or has-static-data? (list-ref intr 0) ext?)
              (or (list-ref intr 1) ext?)
              (or (list-ref intr 2) ext?)
              (list-ref intr 3)))))

(define (%bd-pf-has-tdata? ds)
  (and (pair? ds)
       (let ((k (caar ds)))
         (or (eq? k 'tdata) (eq? k 'tbss) (%bd-pf-has-tdata? (cdr ds))))))

(define (%bd-map-cadr xs)
  (let lp ((cur xs) (acc '()))
    (if (null? cur) acc (lp (cdr cur) (cons (cadar cur) acc)))))

(define (%bd-pf-diff-syms all excluded)
  (let lp ((gs all) (acc '()))
    (cond ((null? gs) (reverse acc))
          ((memq (car gs) excluded) (lp (cdr gs) acc))
          (else (lp (cdr gs) (cons (car gs) acc))))))

(define (%bd-pf-collect-local-fns prog funcs data-entries)
  (let ((base-data (%bd-map-cadr data-entries))
        (base-fns (%bd-map-cadr funcs)))
    (let lp ((as (backend-program-clause-val prog 'aliases '())) (acc base-fns))
      (cond ((null? as) acc)
            ((not (memq (cadar as) base-data)) (lp (cdr as) (cons (caar as) acc)))
            (else (lp (cdr as) acc))))))

(define (%bd-pf-scan-funcs fs st)
  (if (pair? fs)
      (begin
        (%bd-pf-scan-insts (lir-func-body (car fs)) st)
        (%bd-pf-scan-funcs (cdr fs) st))))

(define (backend-analyze-program-facts prog)
  (if (not (pair? prog))
      *bd-pf-failclosed*
      (let* ((prog-strs (backend-program-clause-val prog 'strings '()))
             (data-entries (backend-program-clause-val prog 'data '()))
             (st (vector '() '() '() #f #f #f (%bd-pf-has-tdata? data-entries)
                         #f #f #f 0 '() '() '()
                         (pair? (backend-program-clause-val prog 'top-asm '()))
                         #f #f #f #f #f #f))
             (main-fn (lir-program-main prog))
             (funcs (lir-program-functions prog)))
        (if main-fn (%bd-pf-scan-insts (lir-main-body main-fn) st))
        (%bd-pf-scan-funcs funcs st)
        (let* ((has-asm? (vector-ref st 14))
               (all-gv (reverse (vector-ref st 1)))
               (raw-rgv (reverse (vector-ref st 2)))
               (mem-i (if has-asm? #t (vector-ref st 3)))
               (heap-i (if has-asm? #t (vector-ref st 4)))
               (sp-i (if has-asm? #t (vector-ref st 5)))
               (tls-i (if has-asm? #t (vector-ref st 6)))
               (dcallees (reverse (vector-ref st 12)))
               (ext? (%bd-pf-ext-direct? dcallees (%bd-pf-collect-local-fns prog funcs data-entries) '())))
          (make-program-facts has-asm?
                              (if has-asm? *lir-abi-all-resources* (vector-ref st 0))
                              all-gv
                              (if has-asm? all-gv raw-rgv)
                              (if has-asm? '() (%bd-pf-diff-syms all-gv raw-rgv))
                              (or has-asm? (pair? prog-strs) (pair? data-entries) mem-i ext?)
                              (or has-asm? heap-i ext?)
                              (or has-asm? sp-i ext?)
                              (or has-asm? tls-i)
                              (if has-asm? #t (vector-ref st 7))
                              (if has-asm? #t (vector-ref st 8))
                              (list (vector-ref st 9) (vector-ref st 10) (reverse (vector-ref st 11)))
                              (list (vector-ref st 15) (vector-ref st 16) (vector-ref st 17)
                                    (vector-ref st 18) (vector-ref st 19) (vector-ref st 20))
                              dcallees
                              (reverse (vector-ref st 13))
                              (list mem-i heap-i sp-i tls-i))))))
