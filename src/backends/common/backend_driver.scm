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

(define (%bd-insts-have-inline-asm? insts)
  (let loop ((is insts))
    (if (null? is)
        #f
        (let ((inst (car is)))
          (cond
            ((not (pair? inst)) (loop (cdr is)))
            ((eq? (car inst) '%inline-asm) #t)
            ((and (eq? (car inst) '%block) (pair? (cdddr inst)))
             (if (%bd-insts-have-inline-asm? (cdddr inst))
                 #t
                 (loop (cdr is))))
            (else (loop (cdr is))))))))

(define (backend-program-has-asm? prog)
  (if (not (pair? prog))
      #f
      (if (pair? (backend-program-clause-val prog 'top-asm '()))
          #t
          (let* ((main-clause (assq '%lir-main (cdr prog)))
                 (main-body (if main-clause
                                (let ((bc (assq 'body (cdr main-clause))))
                                  (if bc (cdr bc) '()))
                                '())))
            (if (%bd-insts-have-inline-asm? main-body)
                #t
                (let ((funcs-clause (assq '%lir-functions (cdr prog))))
                  (let floop ((fs (if funcs-clause (cdr funcs-clause) '())))
                    (if (null? fs)
                        #f
                        (let* ((fn (car fs))
                               (bc (if (and (pair? fn) (pair? (cdr fn)) (pair? (cddr fn)))
                                       (assq 'body (cddr fn))
                                       #f))
                               (body (if bc (cdr bc) '())))
                          (if (%bd-insts-have-inline-asm? body)
                              #t
                              (floop (cdr fs))))))))))))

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

(define (%bd-opnd-scan-resources x acc)
  (cond
    ((pair? x)
     (let ((hd (car x)))
       (cond
         ((eq? hd '%mem) (%bd-add-resource acc 'mem))
         ((eq? hd '%freg) (%bd-add-resource acc 'fregs))
         ((or (eq? hd '%stack) (eq? hd '%fi)) (%bd-add-resource acc 'sp))
         (else (%bd-opnd-scan-resources (cdr x) (%bd-opnd-scan-resources hd acc))))))
    (else acc)))

(define (%bd-insts-collect-resources insts acc)
  (if (null? insts)
      acc
      (let ((inst (car insts)))
        (if (not (pair? inst))
            (%bd-insts-collect-resources (cdr insts) acc)
            (let* ((op (car inst))
                   (acc1 (%bd-merge-resources acc (lir-op-abi-resources inst)))
                   (acc2 (if (and (eq? op '%block) (pair? (cddr inst)))
                             (%bd-insts-collect-resources (cdddr inst) acc1)
                             (%bd-opnd-scan-resources (cdr inst) acc1))))
              (%bd-insts-collect-resources (cdr insts) acc2))))))

(define (backend-program-abi-resources prog)
  (if (or (not (pair? prog))
          (backend-program-has-asm? prog))
      *lir-abi-all-resources*
      (let* ((funcs (lir-program-functions prog))
             (main-fn (lir-program-main prog))
             (acc0 (if main-fn
                       (%bd-insts-collect-resources (lir-main-body main-fn) '())
                       '())))
        (let loop ((fs funcs) (acc acc0))
          (if (null? fs)
              acc
              (let ((body (lir-func-body (car fs))))
                (loop (cdr fs) (%bd-insts-collect-resources body acc))))))))
