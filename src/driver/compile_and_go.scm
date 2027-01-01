;;; =======================================================================
;;; Proteus Phase I5-1: In-Memory Compile-and-Go Scheme Interpreter / REPL
;;; Conforms to DSN-33-43 §8.1, §9.2 & Issue #1013
;;; Pure Scheme. Zero External Subprocesses. Zero Temporary Files.
;;; =======================================================================
;;; Pipeline (100% In-Memory):
;;;   Input S-expr
;;;     -> Pass 020 Macro Expansion (R7RS <environment>)
;;;     -> Frontend (rewrite-top-level -> desugar-all -> cp0 -> anf -> closure-convert -> generate-lir)
;;;     -> Pass 140 In-Memory x86-64 Codegen (with-emit-line-sink + emit-x86-64)
;;;     -> Pass 144a In-Memory Native Assembler (assemble-x86-lines -> machine-code bytevector)
;;;     -> W^X JIT Buffer Registration (install-jit-machine-code!)
;;;     -> Canonical <lir-vm> Execution (eval-lir-program-scheme-checked)
;;; =======================================================================

(define *cng-max-cache-entries* 1024)
(define *cng-max-native-cache-entries* 256)
(define *cng-max-code-bytes* 1048576)
(define *cng-max-slab-bytes* 33554432)
(define *cng-hard-max-cache-entries* 16384)
(define *cng-hard-max-native-cache-entries* 8192)
(define *cng-hard-max-code-bytes* 33554432)
(define *cng-hard-max-slab-bytes* 268435456)
(define *cng-max-cache-entries-box* (cons *cng-max-cache-entries* '()))
(define *cng-max-native-cache-entries-box* (cons *cng-max-native-cache-entries* '()))
(define *cng-max-code-bytes-box* (cons *cng-max-code-bytes* '()))
(define *cng-max-slab-bytes-box* (cons *cng-max-slab-bytes* '()))
(define *cng-compile-tier* (cons 'fast '()))

(define (cng-compile-tier) (car *cng-compile-tier*))
(define (set-cng-compile-tier! t)
  (set-car! *cng-compile-tier* (if (eq? t 'opt) 'opt 'fast)))

(define (cng-max-cache-entries) (car *cng-max-cache-entries-box*))
(define (cng-max-native-cache-entries) (car *cng-max-native-cache-entries-box*))
(define (cng-max-code-bytes) (car *cng-max-code-bytes-box*))
(define (cng-max-slab-bytes) (car *cng-max-slab-bytes-box*))

(define (%cng-parse-bounded-env name hard-cap default-val)
  (let ((s (get-environment-variable name)))
    (if (not (and (string? s) (> (string-length s) 0)))
        default-val
        (let ((n (string->number s)))
          (if (and n (integer? n) (exact? n) (> n 0) (<= n hard-cap))
              n
              (error "proteus-cng: invalid resource limit env var" (list name s hard-cap)))))))

(define (cng-apply-env-limits!)
  (let ((prof (get-environment-variable "PROTEUS_CNG_PROFILE")))
    (cond
      ((or (not (string? prof)) (string=? prof "") (string=? prof "default"))
       (set-car! *cng-max-cache-entries-box* *cng-max-cache-entries*)
       (set-car! *cng-max-native-cache-entries-box* *cng-max-native-cache-entries*)
       (set-car! *cng-max-code-bytes-box* *cng-max-code-bytes*)
       (set-car! *cng-max-slab-bytes-box* *cng-max-slab-bytes*))
      ((string=? prof "bootstrap")
       (set-car! *cng-max-cache-entries-box* 4096)
       (set-car! *cng-max-native-cache-entries-box* 4096)
       (set-car! *cng-max-code-bytes-box* 16777216)
       (set-car! *cng-max-slab-bytes-box* 134217728))
      (else
       (error "proteus-cng: invalid PROTEUS_CNG_PROFILE (expected default|bootstrap)" prof))))
  (set-car! *cng-max-cache-entries-box*
            (%cng-parse-bounded-env "PROTEUS_CNG_MAX_CACHE_ENTRIES"
                                    *cng-hard-max-cache-entries*
                                    (car *cng-max-cache-entries-box*)))
  (set-car! *cng-max-native-cache-entries-box*
            (%cng-parse-bounded-env "PROTEUS_CNG_MAX_NATIVE_CACHE_ENTRIES"
                                    *cng-hard-max-native-cache-entries*
                                    (car *cng-max-native-cache-entries-box*)))
  (set-car! *cng-max-code-bytes-box*
            (%cng-parse-bounded-env "PROTEUS_CNG_MAX_CODE_BYTES"
                                    *cng-hard-max-code-bytes*
                                    (car *cng-max-code-bytes-box*)))
  (set-car! *cng-max-slab-bytes-box*
            (%cng-parse-bounded-env "PROTEUS_CNG_MAX_SLAB_BYTES"
                                    *cng-hard-max-slab-bytes*
                                    (car *cng-max-slab-bytes-box*)))
  #t)
(define *cng-scratch-heap-bytes* 4194304)
(define *cng-native-exec-enabled* (cons #f '()))
(define *cng-pc-counter* (cons 0 '()))
(define *cng-max-chained-slabs* 32)
(define *cng-max-chained-bytes* 134217728)
(define *cng-host-export-map* (cons #f '()))
(define *cng-base-host-export-map* (cons #f '()))
(define *cng-slab-export-overlay* (cons #f '()))
(define *cng-last-slab-exports* (cons '() '()))
(define *cng-host-heap-hooks* (cons #f '()))
(define *cng-ssot-fallback-hook* (cons #f '()))
(define *cng-ssot-session-sticky* (cons #f '()))

(define *cng-ssot-fallback-syms*
  '(lambda* define* define-syntax define-syntax-parameter let-syntax letrec-syntax syntax-parameterize splicing-let-syntax splicing-letrec-syntax alias syntax-rules
    define-values delay delay-force force
    zero? / numerator denominator file-error?))

(define (%cng-quoted-requires-ssot? x)
  (cond
    ((or (vector? x) (flonum? x) (ratnum? x) (compnum? x)) #t)
    ((pair? x) (or (%cng-quoted-requires-ssot? (car x)) (%cng-quoted-requires-ssot? (cdr x))))
    (else #f)))

(define (%cng-requires-ssot-fallback? x)
  (cond
    ((or (vector? x) (flonum? x) (ratnum? x) (compnum? x)) #t)
    ((symbol? x) (if (memq x *cng-ssot-fallback-syms*) #t #f))
    ((pair? x)
     (cond
       ((eq? (car x) 'quote) (%cng-quoted-requires-ssot? (cdr x)))
       ((and (memq (car x) '(let let* letrec letrec*))
             (pair? (cdr x))
             (list? (cadr x))
             (let loop ((bs (cadr x)))
               (and (pair? bs)
                    (or (and (pair? (car bs))
                             (memq (caar bs) '(=> else)))
                        (loop (cdr bs))))))
        #t)
       (else
        (or (%cng-requires-ssot-fallback? (car x))
            (%cng-requires-ssot-fallback? (cdr x))))))
    (else #f)))

(define (cng-set-ssot-fallback-hook! fn)
  (set-car! *cng-ssot-fallback-hook* fn))

(define (%cng-invoke-ssot-fallback! session expr raw-env-alist)
  (let ((fn (car *cng-ssot-fallback-hook*)))
    (if (not (procedure? fn))
        (error "cng SSOT fallback hook is not registered" expr)
        (begin
          (set-car! *cng-ssot-fallback-hook* #f)
          (let ((res (guard (ex (else
                                 (set-car! *cng-ssot-fallback-hook* fn)
                                 (raise ex)))
                       (fn session expr raw-env-alist))))
            (set-car! *cng-ssot-fallback-hook* fn)
            res)))))

(define (%cng-export-sym-prefix? s)
  (and (string? s)
       (let ((len (string-length s)))
         (or (and (>= len 11) (string=? (substring s 0 11) "proteus_fn_"))
             (and (>= len 13) (string=? (substring s 0 13) "proteus_gvar_"))))))

(define (cng-reset-slab-exports!)
  (set-car! *cng-slab-export-overlay* #f)
  (set-car! *cng-last-slab-exports* '()))

(define (cng-last-slab-exports)
  (car *cng-last-slab-exports*))

(define (cng-register-slab-exports! abs-exports-alist)
  (if (pair? abs-exports-alist)
      (let* ((base (car *cng-base-host-export-map*))
             (base-has? (cond
                          ((procedure? base) (lambda (k) (if (base k) #t #f)))
                          (base (lambda (k) (symbol-map-contains? base k)))
                          (else (lambda (k) #f))))
             (ov (or (car *cng-slab-export-overlay*)
                     (let ((m (make-symbol-map 512)))
                       (set-car! *cng-slab-export-overlay* m)
                       m))))
        (for-each (lambda (p)
                    (if (and (pair? p)
                             (%cng-export-sym-prefix? (car p))
                             (not (base-has? (car p))))
                        (symbol-map-set! ov (car p) (cdr p))))
                  abs-exports-alist))))

(define (cng-slab-exports-for-base rel-exports-alist slab-addr)
  (let loop ((xs rel-exports-alist) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((p (car xs)))
          (loop (cdr xs)
                (cons (cons (car p) (+ slab-addr (cdr p))) acc))))))

(define (%cng-extract-stream-exports stream-st rx-len)
  (let* ((text-len (%x86-sbuf-len (vector-ref stream-st 0)))
         (data-len (%x86-sbuf-len (vector-ref stream-st 2)))
         (rodata-off (asm-align-16 text-len))
         (bss-al (max 16 (car *asm-slab-bss-align*)))
         (bss-off (let ((rem (modulo data-len bss-al)))
                    (if (= rem 0) data-len (+ data-len (- bss-al rem)))))
         (sym-map (vector-ref stream-st 6))
         (n (vector-length sym-map)))
    (let vloop ((i 0) (acc '()))
      (if (>= i n)
          (reverse acc)
          (let bloop ((b (vector-ref sym-map i)) (acc acc))
            (if (null? b)
                (vloop (+ i 1) acc)
                (let* ((entry (car b))
                       (k (car entry))
                       (val (cdr entry)))
                  (if (and (%cng-export-sym-prefix? k) (pair? val) (pair? (cdr val)))
                      (let ((s (car val))
                            (o (cadr val)))
                        (let ((rel (case s
                                     ((text) o)
                                     ((rodata) (+ rodata-off o))
                                     ((data) (+ rx-len o))
                                     ((bss) (+ rx-len (+ bss-off o)))
                                     (else #f))))
                          (bloop (cdr b) (if rel (cons (cons k rel) acc) acc))))
                      (bloop (cdr b) acc)))))))))

(define (cng-set-host-export-map! sym-map)
  (set-car! *cng-base-host-export-map* sym-map)
  (if sym-map
      (let ((base-lookup
             (if (procedure? sym-map)
                 sym-map
                 (lambda (k)
                   (symbol-map-get sym-map k)))))
        (set-car! *cng-host-export-map*
                  (lambda (k)
                    (let ((ov (car *cng-slab-export-overlay*)))
                      (or (and ov (symbol-map-get ov k))
                          (base-lookup k)))))
        (set-host-extern-symbol-pred!
         (lambda (sym)
           (if (symbol? sym)
               (let ((ov (car *cng-slab-export-overlay*))
                     (gv (mangle-gvar-label sym)))
                 (if (or (and ov
                              (or (symbol-map-contains? ov gv)
                                  (let ((fn-l (mangle-fn-label sym)))
                                    (symbol-map-contains? ov (if (symbol? fn-l) (symbol->string fn-l) fn-l)))))
                         (if (base-lookup gv) #t #f))
                     #t
                     #f))
               #f))))
      (begin
        (set-car! *cng-host-export-map* #f)
        (set-car! *cng-slab-export-overlay* #f)
        (set-host-extern-symbol-pred! #f))))

(define (cng-set-host-heap-hooks! hooks)
  (set-car! *cng-host-heap-hooks* hooks))

(define (%cng-next-pc!)
  (let ((n (car *cng-pc-counter*)))
    (set-car! *cng-pc-counter* (+ n 1))
    (string->symbol (string-append "cng_entry_" (number->string n)))))

;;; -----------------------------------------------------------------------
;;; 1. Session Management (Persistent R7RS <environment> & Code Cache)
;;; -----------------------------------------------------------------------

;; Session record (tagged list with boxed mutable cells for Proteus AOT safety):
;; (%cng-session r7rs-env cache-box hits-box misses-box bytes-box heap-box fenv)
(define (cng-make-session)
  (cng-apply-env-limits!)
  (set-car! *cng-ssot-session-sticky* #f)
  (let ((renv (case-a-make-r7rs-env '() #t 'cng-repl))
        (fenv (make-frontend-env 'dynamic-incremental)))
    (frontend-env-set-r7rs-env! fenv renv)
    (list '%cng-session
          renv
          (cons '() '())
          (cons 0 '())
          (cons 0 '())
          (cons 0 '())
          (cons #f '())
          fenv
          (cons '() '()))))

(define (cng-session? obj)
  (and (pair? obj) (eq? (car obj) '%cng-session)))

(define (%cng-session-env s) (cadr s))
(define (%cng-session-cache-box s) (caddr s))
(define (%cng-session-hits-box s) (cadddr s))
(define (%cng-session-misses-box s) (car (cddddr s)))
(define (%cng-session-bytes-box s) (cadr (cddddr s)))
(define (%cng-session-heap-box s) (caddr (cddddr s)))
(define (%cng-session-fenv s)
  (let ((tail (cdddr (cddddr s))))
    (if (pair? tail) (car tail) #f)))
(define (%cng-session-retired-box s)
  (let ((tail (cddddr (cddddr s))))
    (if (pair? tail) (car tail) #f)))

(define (cng-session-stats s)
  (list (cons 'cache-entries (length (car (%cng-session-cache-box s))))
        (cons 'cache-hits (car (%cng-session-hits-box s)))
        (cons 'cache-misses (car (%cng-session-misses-box s)))
        (cons 'total-code-bytes (car (%cng-session-bytes-box s)))))

(define (%cng-cache-lookup session key)
  (let loop ((xs (car (%cng-session-cache-box session))))
    (if (null? xs)
        #f
        (if (string=? (caar xs) key)
            (cdar xs)
            (loop (cdr xs))))))

(define (%cng-free-native-payload! payload)
  (if (and (pair? payload) (eq? (car payload) '%cng-native-compiled))
      (let ((slab-ptr (list-ref payload 1))
            (total-len (list-ref payload 2)))
        (if (and slab-ptr (> total-len 0))
            (sys-munmap slab-ptr total-len)))))

(define (cng-close-session! session)
  (if (cng-session? session)
      (begin
        (let ((cache-box (%cng-session-cache-box session)))
          (let loop ((xs (car cache-box)))
            (if (pair? xs)
                (begin
                  (%cng-free-native-payload! (cdar xs))
                  (loop (cdr xs)))))
          (set-car! cache-box '()))
        (let ((ret-box (%cng-session-retired-box session)))
          (if (pair? ret-box)
              (begin
                (let loop ((rs (car ret-box)))
                  (if (pair? rs)
                      (begin
                        (%cng-free-native-payload! (car rs))
                        (loop (cdr rs)))))
                (set-car! ret-box '()))))
        (let* ((heap-box (%cng-session-heap-box session))
               (hs (car heap-box)))
          (if (pair? hs)
              (let ((heap-base (car hs))
                    (heap-size (list-ref hs 3)))
                (if (and heap-base (> heap-size 0))
                    (sys-munmap heap-base heap-size))))
          (set-car! heap-box #f)))))

(define (%cng-trim-list-to-limit ls limit)
  (if (or (null? ls) (<= limit 0))
      (begin
        (let free-loop ((rest ls))
          (if (pair? rest)
              (begin
                (%cng-free-native-payload! (cdar rest))
                (free-loop (cdr rest)))))
        '())
      (cons (car ls) (%cng-trim-list-to-limit (cdr ls) (- limit 1)))))

(define (%cng-cache-insert! session key payload)
  (let* ((box (%cng-session-cache-box session))
         (cur (car box))
         (max-entries (if (and (pair? payload) (eq? (car payload) '%cng-native-compiled))
                          (cng-max-native-cache-entries)
                          (cng-max-cache-entries)))
         (trimmed (if (>= (length cur) max-entries)
                      (%cng-trim-list-to-limit cur (- max-entries 1))
                      cur)))
    (set-car! box (cons (cons key payload) trimmed))))

(define (%cng-make-stats result cache-hit? code-bytes wx-status lir-prog machine-code)
  (list (cons 'result result)
        (cons 'cache-hit? cache-hit?)
        (cons 'code-bytes code-bytes)
        (cons 'wx-status wx-status)
        (cons 'lir-prog lir-prog)
        (cons 'machine-code machine-code)))

;;; -----------------------------------------------------------------------
;;; 2. In-Memory Scheme -> LIR -> x86-64 Machine Code Bytevector Pipeline
;;; -----------------------------------------------------------------------

(define (%cng-remq sym lst)
  (cond
    ((null? lst) '())
    ((eq? (car lst) sym) (%cng-remq sym (cdr lst)))
    (else (cons (car lst) (%cng-remq sym (cdr lst))))))

(define (%cng-retire-tier1-slab! session proto new-compiled)
  (let ((cache-box (%cng-session-cache-box session))
        (ret-box (%cng-session-retired-box session)))
    (let loop ((xs (car cache-box)))
      (if (null? xs)
          (%cng-cache-insert! session (list '%tier1-proto proto) new-compiled)
          (let ((k (caar xs)))
            (if (and (pair? k)
                     (eq? (car k) '%tier1-proto)
                     (pair? (cdr k))
                     (eq? (cadr k) proto))
                (let ((old-payload (cdar xs)))
                  (if (pair? ret-box)
                      (set-car! ret-box (cons old-payload (car ret-box))))
                  (set-cdr! (car xs) new-compiled))
                (loop (cdr xs))))))))

(define (%cng-frontend-to-lir forms fenv fast-t1? opt-tier?)
  (let* ((ast3 (cond
                 ((and fast-t1? opt-tier?)
                  (anf-all (cp0-optimize (scope-resolve-all (desugar-all (rewrite-top-level forms))))))
                 (fast-t1?
                  (anf-all (scope-resolve-all (desugar-all (rewrite-top-level forms)))))
                 (opt-tier?
                  (r7rs-frontend-compile-to-core-anf forms fenv))
                 (else
                  (r7rs-frontend-compile-to-core-anf-fast forms fenv))))
         (ast4 (closure-convert ast3))
         (scheme-lir (generate-lir ast4)))
    (if opt-tier?
        (lir-peephole-optimize (lower-managed-dialect scheme-lir))
        scheme-lir)))

(define (%cng-compile-forms-streaming-with-fenv forms gc-mode fenv stream-st)
  (let* ((prev-sm (car *emit-structured-mode*))
         (prev-ext (allow-extern-symbols?))
         (prev-slab (cng-jit-slab-mode?))
         (prev-dp (car *pipeline-disabled-passes*))
         (fast-t1? (car *cng-tier1-fast-compile*))
         (opt-tier? (eq? (car *cng-compile-tier*) 'opt))
         (use-host? (if (car *cng-host-export-map*) #t #f)))
    (set-car! *emit-structured-mode* #t)
    (if opt-tier?
        (set-car! *pipeline-disabled-passes* (%cng-remq 'x86-peephole prev-dp))
        (if (not (memq 'x86-peephole prev-dp))
            (set-car! *pipeline-disabled-passes* (cons 'x86-peephole prev-dp))))
    (if use-host?
        (begin
          (set-allow-extern-symbols! #t)
          (set-cng-jit-slab-mode! #t)))
    (guard (ex (else
                (set-allow-extern-symbols! prev-ext)
                (set-cng-jit-slab-mode! prev-slab)
                (set-car! *pipeline-disabled-passes* prev-dp)
                (set-car! *emit-structured-mode* prev-sm)
                (raise ex)))
      (let ((scheme-lir (%cng-frontend-to-lir forms fenv fast-t1? opt-tier?)))
        (with-emit-line-sink
          (lambda (item)
            (x86-stream-feed! stream-st item))
          (lambda ()
            (if opt-tier?
                (emit-x86-64 scheme-lir gc-mode)
                (emit-x86-64-streaming scheme-lir gc-mode))))
        (set-allow-extern-symbols! prev-ext)
        (set-cng-jit-slab-mode! prev-slab)
        (set-car! *pipeline-disabled-passes* prev-dp)
        (set-car! *emit-structured-mode* prev-sm)
        scheme-lir))))

(define (%cng-compile-forms-to-asm-lines-with-fenv forms gc-mode fenv)
  (let* ((prev-sm (car *emit-structured-mode*))
         (prev-ext (allow-extern-symbols?))
         (prev-slab (cng-jit-slab-mode?))
         (prev-dp (car *pipeline-disabled-passes*))
         (fast-t1? (car *cng-tier1-fast-compile*))
         (opt-tier? (eq? (car *cng-compile-tier*) 'opt))
         (use-host? (if (car *cng-host-export-map*) #t #f)))
    (set-car! *emit-structured-mode* #f)
    (if opt-tier?
        (set-car! *pipeline-disabled-passes* (%cng-remq 'x86-peephole prev-dp))
        (if (not (memq 'x86-peephole prev-dp))
            (set-car! *pipeline-disabled-passes* (cons 'x86-peephole prev-dp))))
    (if use-host?
        (begin
          (set-allow-extern-symbols! #t)
          (set-cng-jit-slab-mode! #t)))
    (guard (ex (else
                (set-allow-extern-symbols! prev-ext)
                (set-cng-jit-slab-mode! prev-slab)
                (set-car! *pipeline-disabled-passes* prev-dp)
                (set-car! *emit-structured-mode* prev-sm)
                (raise ex)))
      (let* ((scheme-lir (%cng-frontend-to-lir forms fenv fast-t1? opt-tier?))
             (lines-box (vector '())))
        (with-emit-line-sink
          (lambda (line)
            (if (string? line)
                (vector-set! lines-box 0 (cons line (vector-ref lines-box 0)))))
          (lambda ()
            (emit-x86-64 scheme-lir gc-mode)))
        (set-allow-extern-symbols! prev-ext)
        (set-cng-jit-slab-mode! prev-slab)
        (set-car! *pipeline-disabled-passes* prev-dp)
        (set-car! *emit-structured-mode* prev-sm)
        (list scheme-lir (reverse (vector-ref lines-box 0)))))))

(define (%cng-compile-to-asm-lines-with-fenv wrapped-expr gc-mode fenv)
  (%cng-compile-forms-to-asm-lines-with-fenv (list wrapped-expr) gc-mode fenv))

(define (%cng-compile-to-asm-lines wrapped-expr gc-mode)
  (%cng-compile-to-asm-lines-with-fenv wrapped-expr gc-mode #f))

(define (%cng-compile-to-x86-bytevector-with-fenv wrapped-expr fenv)
  (let* ((res (%cng-compile-to-asm-lines-with-fenv wrapped-expr 'all fenv))
         (scheme-lir (car res))
         (asm-lines (cadr res))
         (assembled (assemble-x86-lines asm-lines))
         (text-bv (car assembled)))
    (list scheme-lir text-bv)))

(define (%cng-compile-to-x86-bytevector wrapped-expr)
  (%cng-compile-to-x86-bytevector-with-fenv wrapped-expr #f))

(define (%cng-copy-bv-to-raw! dst-ptr dst-off bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i 0))
      (if (< i n)
          (begin
            (%raw-store-u8! dst-ptr (+ dst-off i) (bytevector-u8-ref bv i))
            (loop (+ i 1)))))))

(define (%cng-copy-bv-slice-to-raw! dst-ptr dst-off bv src-off len)
  (let* ((rem8 (modulo len 8))
         (end8 (- len rem8)))
    (let loop8 ((i 0))
      (if (< i end8)
          (let ((src-ptr (%ptr-add (%ptr-untag bv) (+ 8 (+ src-off i)))))
            (%raw-store! dst-ptr (+ dst-off i) (%raw-load src-ptr 0))
            (loop8 (+ i 8)))))
    (let loop1 ((i end8))
      (if (< i len)
          (begin
            (%raw-store-u8! dst-ptr (+ dst-off i) (bytevector-u8-ref bv (+ src-off i)))
            (loop1 (+ i 1)))))))

(define (cng-compiled-code-bytes payload)
  (let ((x (list-ref payload 4)))
    (if (integer? x) x (bytevector-length x))))

(define (%cng-session-ensure-heap! session)
  (let* ((heap-box (%cng-session-heap-box session))
         (hs (car heap-box))
         (need-new?
          (or (not (pair? hs))
              (let ((cur-addr (%to-fixnum (cadr hs)))
                    (end-addr (%to-fixnum (caddr hs))))
                (< (- end-addr cur-addr) 65536)))))
    (if (not need-new?)
        hs
        (let* ((ptr (sys-mmap *cng-scratch-heap-bytes*))
               (addr (%to-fixnum ptr)))
          (if (<= addr 0)
              #f
              (let* ((end-ptr (%ptr-add ptr *cng-scratch-heap-bytes*))
                     (state (list ptr ptr end-ptr *cng-scratch-heap-bytes*)))
                (set-car! heap-box state)
                state))))))

(define (%cng-collect-syms-into x acc)
  (cond
    ((symbol? x) (if (memq x acc) acc (cons x acc)))
    ((pair? x) (%cng-collect-syms-into (cdr x) (%cng-collect-syms-into (car x) acc)))
    (else acc)))

(define (%cng-filter-env-alist expr env-alist)
  (if (null? env-alist)
      '()
      (let fix ((needed (let ((s0 (%cng-collect-syms-into expr '())))
                          (if (and (memq 'map s0) (not (memq 'reverse s0)))
                              (cons 'reverse s0)
                              s0))))
        (let loop ((bs env-alist) (next-needed needed) (changed? #f))
          (if (null? bs)
              (if changed?
                  (fix next-needed)
                  (let pick ((rs env-alist) (out '()))
                    (if (null? rs)
                        (reverse out)
                        (let ((b (car rs)))
                          (if (memq (car b) next-needed)
                              (pick (cdr rs) (cons b out))
                              (pick (cdr rs) out))))))
              (let* ((b (car bs))
                     (sym (car b))
                     (val (cdr b)))
                (if (and (memq sym next-needed)
                         (pair? val)
                         (eq? (car val) '%case-a-lambda))
                    (let ((expanded (%cng-collect-syms-into (caddr val) next-needed)))
                      (loop (cdr bs)
                            expanded
                            (or changed? (not (eq? expanded next-needed)))))
                    (loop (cdr bs) next-needed changed?))))))))

(define *cng-io-flush-syms*
  '(display write write-simple write-shared newline write-char write-u8
    write-string write-bytevector flush-output-port
    port-display port-write port-write-simple port-write-shared
    port-newline port-write-char port-write-u8 port-write-string
    port-write-bytevector port-write-bytevector-range port-flush-output
    sys-write sys-flush))

(define (%cng-expr-may-output? x)
  (cond
    ((symbol? x) (if (memq x *cng-io-flush-syms*) #t #f))
    ((pair? x) (or (%cng-expr-may-output? (car x)) (%cng-expr-may-output? (cdr x))))
    (else #f)))

(define (%cng-bytevector->list bv)
  (let ((n (bytevector-length bv)))
    (let loop ((i (- n 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (bytevector-u8-ref bv i) acc))))))

(define (%cng-normalize-literals x)
  (cond
    ((bytevector? x)
     (if (= (bytevector-length x) 0)
         '(make-bytevector 0 0)
         (cons 'bytevector (%cng-bytevector->list x))))
    ((pair? x)
     (cond
       ((and (eq? (car x) 'quote) (pair? (cdr x)) (null? (cddr x)))
        (if (bytevector? (cadr x))
            (%cng-normalize-literals (cadr x))
            x))
       ((eq? (car x) 'quasiquote)
        x)
       (else
        (let ((a (%cng-normalize-literals (car x)))
              (d (%cng-normalize-literals (cdr x))))
          (if (and (eq? a (car x)) (eq? d (cdr x)))
              x
              (cons a d))))))
    (else x)))

(define *cng-live-env-vals* (cons (make-vector 64 #f) '()))
(define *cng-live-env-count* (cons 0 '()))

(define (%cng-register-live-val! val)
  (let* ((vec (car *cng-live-env-vals*))
         (idx (car *cng-live-env-count*))
         (cap (vector-length vec))
         (target-vec
          (if (>= idx cap)
              (let* ((new-cap (* cap 2))
                     (new-vec (make-vector new-cap #f)))
                (let copy ((i 0))
                  (if (< i idx)
                      (begin
                        (vector-set! new-vec i (vector-ref vec i))
                        (copy (+ i 1)))))
                (set-car! *cng-live-env-vals* new-vec)
                new-vec)
              vec)))
    (vector-set! target-vec idx val)
    (set-car! *cng-live-env-count* (+ idx 1))
    idx))

(define (%cng-env-ref idx)
  (vector-ref (car *cng-live-env-vals*) idx))

(define *cng-live-cell-cache* (cons '() '()))

(define (%cng-register-live-cell! cell)
  (let ((found (assq cell (car *cng-live-cell-cache*))))
    (if found
        (cdr found)
        (let ((idx (%cng-register-live-val! cell)))
          (set-car! *cng-live-cell-cache* (cons (cons cell idx) (car *cng-live-cell-cache*)))
          idx))))

(define (%cng-has-live-env-val? env-alist)
  (and (list? env-alist)
       (let loop ((bs env-alist))
         (and (pair? bs)
              (let ((val (cdar bs)))
                (or (and (not (and (pair? val) (eq? (car val) '%case-a-lambda)))
                         (not (case-a-literal-const? val)))
                    (loop (cdr bs))))))))

(define (%cng-r7rs-lookup-cell env sym)
  (if (not (case-a-r7rs-env? env))
      #f
      (let loop ((cur env))
        (if (not cur)
            #f
            (or (assq sym (case-a-r7rs-env-bindings cur))
                (loop (case-a-r7rs-env-parent cur)))))))

(define (%cng-formals->syms ps)
  (cond
    ((null? ps) '())
    ((symbol? ps) (list ps))
    ((pair? ps) (cons (car ps) (%cng-formals->syms (cdr ps))))
    (else '())))

(define (%cng-collect-free-sets x bound acc)
  (cond
    ((not (pair? x)) acc)
    ((eq? (car x) 'quote) acc)
    ((and (eq? (car x) 'set!) (pair? (cdr x)) (symbol? (cadr x)) (pair? (cddr x)))
     (let ((acc1 (if (memq (cadr x) bound)
                     acc
                     (if (memq (cadr x) acc) acc (cons (cadr x) acc)))))
       (%cng-collect-free-sets (caddr x) bound acc1)))
    ((and (eq? (car x) 'lambda) (pair? (cdr x)))
     (%cng-collect-free-sets (cddr x) (append (%cng-formals->syms (cadr x)) bound) acc))
    ((and (memq (car x) '(let let* letrec letrec*)) (pair? (cdr x)) (list? (cadr x)))
     (let* ((bs (cadr x))
            (bvars (let loop ((cur bs) (vs '()))
                     (if (null? cur) vs
                         (loop (cdr cur) (if (pair? (car cur)) (cons (caar cur) vs) vs)))))
            (b-in (if (eq? (car x) 'let) bound (append bvars bound)))
            (acc1 (let loop ((cur bs) (a acc))
                    (if (null? cur) a
                        (loop (cdr cur)
                              (if (and (pair? (car cur)) (pair? (cdar cur)))
                                  (%cng-collect-free-sets (cadar cur) b-in a)
                                  a))))))
       (%cng-collect-free-sets (cddr x) (append bvars bound) acc1)))
    (else
     (%cng-collect-free-sets (cdr x) bound (%cng-collect-free-sets (car x) bound acc)))))

(define (%cng-rewrite-cell-sets x cell-map bound)
  (cond
    ((symbol? x)
     (let ((ce (and (not (memq x bound)) (assq x cell-map))))
       (if ce (list 'cdr (cdr ce)) x)))
    ((not (pair? x)) x)
    ((eq? (car x) 'quote) x)
    ((and (eq? (car x) 'set!) (pair? (cdr x)) (symbol? (cadr x)) (pair? (cddr x)))
     (let* ((v (cadr x))
            (nrhs (%cng-rewrite-cell-sets (caddr x) cell-map bound))
            (ce (and (not (memq v bound)) (assq v cell-map))))
       (if ce
           (list 'set-cdr! (cdr ce) nrhs)
           (list 'set! v nrhs))))
    ((and (eq? (car x) 'lambda) (pair? (cdr x)))
     (let ((bound2 (append (%cng-formals->syms (cadr x)) bound)))
       (cons 'lambda (cons (cadr x)
                           (map (lambda (e) (%cng-rewrite-cell-sets e cell-map bound2)) (cddr x))))))
    ((and (memq (car x) '(let let* letrec letrec*)) (pair? (cdr x)) (list? (cadr x)))
     (let* ((bs (cadr x))
            (bvars (let loop ((cur bs) (vs '()))
                     (if (null? cur) vs
                         (loop (cdr cur) (if (pair? (car cur)) (cons (caar cur) vs) vs)))))
            (bound2 (append bvars bound))
            (b-in (if (eq? (car x) 'let) bound bound2))
            (nbs (map (lambda (b)
                        (if (and (pair? b) (pair? (cdr b)))
                            (list (car b) (%cng-rewrite-cell-sets (cadr b) cell-map b-in))
                            b))
                      bs)))
       (cons (car x) (cons nbs
                           (map (lambda (e) (%cng-rewrite-cell-sets e cell-map bound2)) (cddr x))))))
    (else
     (cons (%cng-rewrite-cell-sets (car x) cell-map bound)
           (%cng-rewrite-cell-sets (cdr x) cell-map bound)))))

(define (%cng-wrap-env-bindings expr env-alist . opt-r7rs-env)
  (if (or (not (list? env-alist)) (null? env-alist))
      expr
      (let* ((r7rs-env (if (pair? opt-r7rs-env) (car opt-r7rs-env) #f))
             (allow-live? (if (car *cng-host-export-map*) #t #f))
             (fn-names (let loop ((bs env-alist) (acc '()))
                         (if (null? bs) acc
                             (let ((b (car bs)))
                               (loop (cdr bs)
                                     (if (and (pair? (cdr b)) (eq? (cadr b) '%case-a-lambda))
                                         (cons (car b) acc)
                                         acc))))))
             (mut-syms (if (and allow-live? r7rs-env)
                           (let* ((s0 (%cng-collect-free-sets expr '() '()))
                                  (s1 (let loop ((bs env-alist) (acc s0))
                                        (if (null? bs) acc
                                            (let ((b (car bs)))
                                              (if (and (pair? (cdr b)) (eq? (cadr b) '%case-a-lambda))
                                                  (%cng-collect-free-sets
                                                   (caddr (cdr b))
                                                   (append (%cng-formals->syms (cadr (cdr b))) fn-names)
                                                   acc)
                                                  (loop (cdr bs) acc)))))))
                             s1)
                           '()))
             (cell-map (let loop ((bs env-alist) (cm '()))
                         (if (null? bs)
                             (reverse cm)
                             (let ((sym (caar bs)))
                               (if (and (memq sym mut-syms)
                                        (not (and (pair? (cdar bs)) (eq? (cadar bs) '%case-a-lambda))))
                                   (let ((cell (%cng-r7rs-lookup-cell r7rs-env sym)))
                                     (if cell
                                         (loop (cdr bs)
                                               (cons (cons sym (string->symbol
                                                                (string-append "__cng_cell_" (symbol->string sym))))
                                                     cm))
                                         (loop (cdr bs) cm)))
                                   (loop (cdr bs) cm))))))
             (rew-expr (if (null? cell-map) expr (%cng-rewrite-cell-sets expr cell-map fn-names))))
        (let loop ((bs env-alist) (const-bs '()) (fn-bs '()))
          (if (null? bs)
              (let* ((with-fns (if (null? fn-bs)
                                   rew-expr
                                   (list 'letrec (reverse fn-bs) rew-expr))))
                (if (null? const-bs)
                    with-fns
                    (list 'let (reverse const-bs) with-fns)))
              (let* ((b (car bs))
                     (sym (car b))
                     (val (cdr b))
                     (ce (assq sym cell-map)))
                (cond
                  (ce
                   (let* ((cell (%cng-r7rs-lookup-cell r7rs-env sym))
                          (idx (%cng-register-live-val! cell)))
                     (loop (cdr bs)
                           (cons (list (cdr ce) (list '%cng-env-ref idx)) const-bs)
                           fn-bs)))
                  ((and (pair? val) (eq? (car val) '%case-a-lambda))
                   (let* ((params (cadr val))
                          (raw-body (caddr val))
                          (b2 (append (%cng-formals->syms params) fn-names))
                          (body (if (null? cell-map) raw-body (%cng-rewrite-cell-sets raw-body cell-map b2))))
                     (loop (cdr bs)
                           const-bs
                           (cons (list sym (list 'lambda params body)) fn-bs))))
                  ((case-a-literal-const? val)
                   (loop (cdr bs)
                         (cons (list sym (if (null? val) (list 'quote '()) val)) const-bs)
                         fn-bs))
                  (allow-live?
                   (let ((idx (%cng-register-live-val! val)))
                     (loop (cdr bs)
                           (cons (list sym (list '%cng-env-ref idx)) const-bs)
                           fn-bs)))
                  (else
                   (loop (cdr bs) const-bs fn-bs)))))))))

(define (%cng-normalize-literals-list forms)
  (let loop ((fs forms) (rev-out '()))
    (if (null? fs)
        (reverse rev-out)
        (loop (cdr fs) (cons (%cng-normalize-literals (car fs)) rev-out)))))

(define (%cng-build-native-slab-core forms gc-mode fenv suppress? capture-relocs? relocatable-only?)
  (let* ((slab-box (cons #f '()))
         (len-box (cons 0 '()))
         (prev-sup (car *compiler-suppress-diagnostics*)))
    (set-car! *compiler-suppress-diagnostics* suppress?)
    (let ((compile-out
           (guard (ex (else
                       (set-car! *compiler-suppress-diagnostics* prev-sup)
                       (if (and (car slab-box) (> (car len-box) 0))
                           (sys-munmap (car slab-box) (car len-box)))
                       (list '%cng-error
                             (make-case-a-error 'cng-compile-error
                                                "Compile-and-Go native compilation failed"
                                                ex))))
             (let* ((stream-st (make-x86-streaming-assembler (cng-max-code-bytes) (cng-max-slab-bytes)))
                    (_lir (%cng-compile-forms-streaming-with-fenv forms gc-mode fenv stream-st))
                    (alloc-cb
                     (if relocatable-only?
                         'relocatable
                         (lambda (rx-len rw-len total-len)
                           (if (or (<= rx-len 0) (> rx-len (cng-max-code-bytes))
                                   (<= total-len 0) (> total-len (cng-max-slab-bytes)))
                               (list '%cng-error
                                     (make-case-a-error 'cng-code-limit
                                                        "CWE-400: Compile-and-Go slab size exceeds bound"
                                                        total-len))
                               (let* ((slab-ptr (sys-mmap-32bit total-len))
                                      (slab-addr (%to-fixnum slab-ptr)))
                                 (if (<= slab-addr 0)
                                     (list '%cng-error
                                           (make-case-a-error 'cng-mmap-error
                                                              "sys-mmap-32bit failed for JIT slab"
                                                              slab-addr))
                                     (begin
                                       (set-car! slab-box slab-ptr)
                                       (set-car! len-box total-len)
                                       (list '%cng-slab slab-ptr slab-addr))))))))
                    (asm-res (x86-stream-finalize!
                              stream-st alloc-cb (car *cng-host-export-map*) capture-relocs?)))
               (set-car! *compiler-suppress-diagnostics* prev-sup)
               (if (and (pair? asm-res)
                        (memq (car asm-res) '(%cng-error %asm-unresolved-symbol %asm-reloc-overflow %asm-size-limit)))
                   (begin
                     (if (and (car slab-box) (> (car len-box) 0))
                         (sys-munmap (car slab-box) (car len-box)))
                     (cond
                       ((eq? (car asm-res) '%cng-error)
                        asm-res)
                       ((eq? (car asm-res) '%asm-size-limit)
                        (list '%cng-error
                              (make-case-a-error 'cng-code-limit
                                                 "CWE-400: Compile-and-Go slab size exceeds bound"
                                                 (cadr asm-res))))
                       (else
                        (list '%cng-error
                              (make-case-a-error 'cng-reloc-error
                                                 (if (eq? (car asm-res) '%asm-unresolved-symbol)
                                                     "CWE-829: Unresolved external symbol in JIT slab"
                                                     "JIT slab 32-bit relocation overflow")
                                                 (cadr asm-res))))))
                   (if relocatable-only?
                       (let* ((rx-len (list-ref asm-res 5))
                              (rw-len (list-ref asm-res 6))
                              (total-len (+ rx-len rw-len)))
                         (if (or (<= rx-len 0) (> rx-len (cng-max-code-bytes))
                                 (<= total-len 0) (> total-len (cng-max-slab-bytes)))
                             (list '%cng-error
                                   (make-case-a-error 'cng-code-limit
                                                      "CWE-400: Compile-and-Go slab size exceeds bound"
                                                      total-len))
                             (list '%cng-relocatable asm-res)))
                       (let* ((slab-ptr (car slab-box))
                              (total-len (car len-box))
                              (text-bv (list-ref asm-res 0))
                              (rodata-bv (list-ref asm-res 1))
                              (data-bv (list-ref asm-res 2))
                              (entry-off (list-ref asm-res 4))
                              (rx-len (list-ref asm-res 5))
                              (heap-limit-off (list-ref asm-res 7))
                              (final-r12-off (list-ref asm-res 8))
                              (gstart-off (if (> (length asm-res) 10) (list-ref asm-res 10) #f))
                              (gstop-off (if (> (length asm-res) 11) (list-ref asm-res 11) #f)))
                         (set-car! *cng-last-slab-exports* (%cng-extract-stream-exports stream-st rx-len))
                         (%cng-copy-bv-slice-to-raw! slab-ptr 0 text-bv 0 (bytevector-length text-bv))
                         (%cng-copy-bv-slice-to-raw! slab-ptr (asm-align-16 (bytevector-length text-bv)) rodata-bv 0 (bytevector-length rodata-bv))
                         (%cng-copy-bv-slice-to-raw! slab-ptr rx-len data-bv 0 (bytevector-length data-bv))
                         (let ((mret (sys-mprotect slab-ptr rx-len 5)))
                           (if (not (= mret 0))
                               (begin
                                 (sys-munmap slab-ptr total-len)
                                 (list '%cng-error
                                       (make-case-a-error 'cng-mprotect-error
                                                          "sys-mprotect(RX) failed for JIT slab"
                                                          mret)))
                               (let ((payload (list '%cng-native-compiled
                                                    slab-ptr
                                                    total-len
                                                    entry-off
                                                    text-bv
                                                    heap-limit-off
                                                    final-r12-off
                                                    gstart-off
                                                    gstop-off)))
                                 (if capture-relocs?
                                     (list '%cng-native-with-relocs payload asm-res)
                                     payload)))))))))))
      (set-car! *compiler-suppress-diagnostics* prev-sup)
      compile-out)))

(define (%cng-build-native-slab-from-forms forms gc-mode fenv suppress?)
  (%cng-build-native-slab-core forms gc-mode fenv suppress? #f #f))

(define (%cng-host-gc-ready?)
  (let ((ext-fn (car *cng-host-export-map*)))
    (and (procedure? ext-fn)
         (ext-fn "proteus_alloc_slow_trampoline")
         (ext-fn "proteus_heap_limit")
         (ext-fn "proteus_gc_write_barrier")
         (ext-fn "proteus_grow_nursery_for_large_alloc")
         #t)))

(define (%cng-compile-native-slab-with-fenv raw-expr env-alist fenv . opt-rest)
  (let* ((r7rs-env (if (pair? opt-rest) (car opt-rest) #f))
         (gc-override (if (and (pair? opt-rest) (pair? (cdr opt-rest)))
                          (cadr opt-rest)
                          #f))
         (host-gc? (and (pair? (car *cng-host-heap-hooks*)) (%cng-host-gc-ready?)))
         (slab-gc-mode (cond
                         ((eq? gc-override 'all) (if (%cng-host-gc-ready?) 'all 'none))
                         ((eq? gc-override 'none) 'none)
                         (host-gc? 'all)
                         (else 'none)))
         (expr (%cng-normalize-literals raw-expr))
         (filtered-env (%cng-filter-env-alist expr env-alist))
         (wrapped (if (null? filtered-env)
                      expr
                      (%cng-wrap-env-bindings expr filtered-env r7rs-env)))
         (needs-flush? (or (pair? filtered-env) (%cng-expr-may-output? wrapped)))
         (flushed (if needs-flush?
                      (list 'let (list (list '__cng_r wrapped))
                            '(flush-output-port)
                            '__cng_r)
                      wrapped))
         (suppress? (if (procedure? (car *cng-ssot-fallback-hook*)) #t (car *compiler-suppress-diagnostics*))))
    (%cng-build-native-slab-from-forms (list flushed) slab-gc-mode fenv suppress?)))

(define (%cng-compile-native-slab expr env-alist)
  (%cng-compile-native-slab-with-fenv expr env-alist #f))

(define (%cng-exec-native-slab! session payload)
  (let* ((hooks (car *cng-host-heap-hooks*))
         (slab-ptr (list-ref payload 1))
         (entry-off (list-ref payload 3))
         (heap-limit-off (list-ref payload 5))
         (final-r12-off (list-ref payload 6))
         (ext-fn (car *cng-host-export-map*))
         (start-e (and (procedure? ext-fn) (ext-fn "proteus_cng_globals_start")))
         (stop-e (and (procedure? ext-fn) (ext-fn "proteus_cng_globals_stop")))
         (gstart-off (if (> (length payload) 7) (list-ref payload 7) #f))
         (gstop-off (if (> (length payload) 8) (list-ref payload 8) #f))
         (has-globals? (and start-e stop-e (integer? gstart-off) (integer? gstop-off)))
         (start-slot (if has-globals? (%ptr-add 0 (cdr start-e)) #f))
         (stop-slot (if has-globals? (%ptr-add 0 (cdr stop-e)) #f))
         (prev-start (if has-globals? (%raw-load start-slot 0) 0))
         (prev-stop (if has-globals? (%raw-load stop-slot 0) 0)))
    (if has-globals?
        (begin
          (%raw-store! start-slot 0 (%ptr-add slab-ptr gstart-off))
          (%raw-store! stop-slot 0 (%ptr-add slab-ptr gstop-off))))
    (let ((res
           (guard (ex (else
                       (if has-globals?
                           (begin
                             (%raw-store! start-slot 0 prev-start)
                             (%raw-store! stop-slot 0 prev-stop)))
                       (raise ex)))
             (if (pair? hooks)
                 (let* ((get-heap-fn (car hooks))
                        (set-heap-fn (cadr hooks))
                        (get-limit-fn (caddr hooks))
                        (heap-cur (get-heap-fn))
                        (heap-end (get-limit-fn)))
                   (if (integer? heap-limit-off)
                       (%raw-store! (%ptr-add slab-ptr heap-limit-off) 0 heap-end))
                   (let ((val (%jit-call-raw1 (%ptr-add slab-ptr entry-off) heap-cur)))
                     (if (integer? final-r12-off)
                         (let* ((new-r12 (%raw-load slab-ptr final-r12-off))
                                (new-addr (%to-fixnum new-r12))
                                (cur-now-addr (%to-fixnum (get-heap-fn)))
                                (lim-now-addr (%to-fixnum (get-limit-fn)))
                                (rem (bitwise-and new-addr 7))
                                (aligned-r12 (if (= rem 0)
                                                 new-r12
                                                 (%ptr-add new-r12 (- 8 rem))))
                                (aligned-addr (%to-fixnum aligned-r12)))
                           (if (and (> new-addr cur-now-addr)
                                    (<= aligned-addr lim-now-addr))
                               (set-heap-fn aligned-r12))))
                     val))
                 (let ((hs (%cng-session-ensure-heap! session)))
                   (if (not hs)
                       (make-case-a-error 'cng-heap-mmap-error
                                          "Failed to allocate Compile-and-Go scratch heap"
                                          #f)
                       (let ((heap-cur (list-ref hs 1))
                             (heap-end (list-ref hs 2)))
                         (if (integer? heap-limit-off)
                             (%raw-store! (%ptr-add slab-ptr heap-limit-off) 0 heap-end))
                         (let ((val (%jit-call-raw1 (%ptr-add slab-ptr entry-off) heap-cur)))
                           (if (integer? final-r12-off)
                               (let* ((new-r12 (%raw-load slab-ptr final-r12-off))
                                      (new-addr (%to-fixnum new-r12))
                                      (cur-addr (%to-fixnum heap-cur))
                                      (end-addr (%to-fixnum heap-end))
                                      (rem (bitwise-and new-addr 7))
                                      (aligned-r12 (if (= rem 0)
                                                       new-r12
                                                       (%ptr-add new-r12 (- 8 rem)))))
                                 (if (and (>= new-addr cur-addr) (<= (+ new-addr 8) end-addr))
                                     (set-car! (cdr hs) aligned-r12))))
                           val))))))))
      (if has-globals?
          (begin
            (%raw-store! start-slot 0 prev-start)
            (%raw-store! stop-slot 0 prev-stop)))
      res)))

(define (%cng-compile-expr-in-memory-with-fenv expr env-alist pc fenv)
  (let* ((wrapped (if (null? env-alist)
                      expr
                      (case-a-wrap-env-bindings expr env-alist)))
         (x86-res (%cng-compile-to-x86-bytevector-with-fenv wrapped fenv))
         (scheme-lir (car x86-res))
         (text-bv (cadr x86-res))
         (jit-buf (install-jit-machine-code! pc scheme-lir text-bv))
         (scoped-prog (scope-resolve-all (desugar-all (rewrite-top-level (list wrapped)))))
         (scoped-expr (if (and (pair? scoped-prog)
                               (eq? (car scoped-prog) '%program)
                               (pair? (cdr scoped-prog))
                               (pair? (cddr scoped-prog)))
                          (caddr scoped-prog)
                          scoped-prog))
         (residual (stage-poly-lower scoped-expr '())))
    (if (stage-csp-error? residual)
        (list '%cng-error
              (make-case-a-error (stage-csp-error-reason residual)
                                 "Compile-and-Go CSP error"
                                 residual))
        (let ((vm-lir (case-a-lower-residual-to-lir-program residual)))
          (list '%cng-compiled vm-lir text-bv jit-buf pc)))))

(define (%cng-compile-expr-in-memory expr env-alist pc)
  (%cng-compile-expr-in-memory-with-fenv expr env-alist pc #f))

;;; -----------------------------------------------------------------------
;;; 3. Instant Execution Engine & REPL Session Entrypoints
;;; -----------------------------------------------------------------------

(define (%cng-r7rs-small-builtin-import? iset)
  (and (pair? iset)
       (pair? (cdr iset))
       (or (and (null? (cddr iset))
                (eq? (car iset) 'scheme)
                (memq (cadr iset)
                      '(base write read time file process-context cxr
                        inexact complex char lazy case-lambda eval repl r5rs load)))
           (and (proteus-frozen-modules?)
                (or (and (null? (cddr iset))
                         (or (and (eq? (car iset) 'scheme)
                                  (memq (cadr iset)
                                        '(hash-table list comparator format sort bitwise box ephemeron)))
                             (and (eq? (car iset) 'srfi)
                                  (memq (cadr iset)
                                        '(1 28 48 69 95 111 124 125 128 132 151)))))
                    (and *proteus-large-static-embedded*
                         (null? (cddr iset))
                         (or (and (eq? (car iset) 'scheme)
                                  (memq (cadr iset) '(bytevector json)))
                             (and (eq? (car iset) 'srfi)
                                  (memq (cadr iset) '(18 19 27 106 170 207)))))
                    (and *proteus-large-static-embedded*
                         (eq? (car iset) 'proteus)
                         (eq? (cadr iset) 'process)
                         (null? (cddr iset)))
                    (and *proteus-workbench-static-embedded*
                         (eq? (car iset) 'proteus)
                         (eq? (cadr iset) 'workbench)
                         (or (null? (cddr iset))
                             (and (null? (cdddr iset))
                                  (memq (caddr iset) '(stage frame)))))
                    (and *proteus-net-static-embedded*
                         (pair? (cddr iset))
                         (null? (cdddr iset))
                         (eq? (car iset) 'proteus)
                         (eq? (cadr iset) 'net)
                         (memq (caddr iset) '(tcp http))))))))

(define (%cng-try-compile-external-imports! session ext-isets opts)
  (if (or (not (car *cng-native-exec-enabled*))
          (car *cng-ssot-session-sticky*)
          (null? ext-isets))
      #f
      (let ((expanded
             (guard (ex (else
                         (set-helpers-extra-baked-library-pred! #f)
                         #f))
               (set-helpers-extra-baked-library-pred! %cng-r7rs-small-builtin-import?)
               (let* ((desugared (desugar-libraries-and-imports (list (cons 'import ext-isets))))
                      (stripped (map ast-strip-span-all desugared)))
                 (set-helpers-extra-baked-library-pred! #f)
                 (cng-flatten-begins stripped)))))
        (set-helpers-extra-baked-library-pred! #f)
        (if (or (not (list? expanded))
                (null? expanded)
                (%cng-requires-ssot-fallback? expanded))
            #f
            (let ((res (guard (ex (else (list '%cng-ext-err ex)))
                         (cng-eval-program! session expanded opts))))
              (if (or (and (pair? res) (eq? (car res) '%cng-ext-err))
                      (case-a-error? res))
                  #f
                  #t))))))

(define (%cng-begin-has-top-def? forms)
  (and (pair? forms)
       (let ((f (car forms)))
         (or (and (pair? f)
                  (or (memq (car f) '(define define* define-syntax define-syntax-parameter splicing-let-syntax splicing-letrec-syntax alias define-values define-record-type))
                      (and (eq? (car f) 'begin)
                           (%cng-begin-has-top-def? (cdr f)))))
             (%cng-begin-has-top-def? (cdr forms))))))

(define (cng-eval-with-stats session expr . opt-opts)
  (if (not (cng-session? session))
      (error "cng-eval-with-stats: invalid session" session))
  (let* ((opts (if (pair? opt-opts) (car opt-opts) '()))
         (vm-fuel (case-a-opt-ref opts 'vm-fuel *lir-vm-default-fuel*))
         (r7rs-env (%cng-session-env session))
         (mut-check (case-a-r7rs-env-validate-mutability! expr '() r7rs-env)))
    (if (case-a-error? mut-check)
        (list (cons 'result mut-check)
              (cons 'cache-hit? #f)
              (cons 'code-bytes 0)
              (cons 'wx-status 'none)
              (cons 'lir-prog #f)
              (cons 'machine-code #f))
        (if (and (pair? expr) (eq? (car expr) 'import))
            (let ((fenv (%cng-session-fenv session))
                  (all-small?
                   (let check ((is (cdr expr)))
                     (or (null? is)
                         (and (%cng-r7rs-small-builtin-import? (car is))
                              (check (cdr is)))))))
              (frontend-validate-forms-imports! (list expr))
              (if fenv
                  (let iloop ((isets (cdr expr)))
                    (if (pair? isets)
                        (begin
                          (frontend-env-add-import! fenv (car isets))
                          (iloop (cdr isets))))))
              (if all-small?
                  (%cng-make-stats #t #f 0 'none #f #f)
                  (let ((ext-isets
                         (let collect-ext ((is (cdr expr)) (acc '()))
                           (if (null? is)
                               (reverse acc)
                               (if (%cng-r7rs-small-builtin-import? (car is))
                                   (collect-ext (cdr is) acc)
                                   (collect-ext (cdr is) (cons (car is) acc)))))))
                    (if (and (pair? ext-isets)
                             (%cng-try-compile-external-imports! session ext-isets opts))
                        (%cng-make-stats #t #f 0 'none #f #f)
                        (if (procedure? (car *cng-ssot-fallback-hook*))
                            (begin
                              (set-car! *cng-ssot-session-sticky* #t)
                              (%cng-make-stats (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))
                                               #f 0 'ssot-fallback #f #f))
                            (begin
                              (%eval-import-sets! (cdr expr) (make-interaction-environment))
                              (%cng-make-stats #t #f 0 'none #f #f)))))))
        (if (and (car *cng-native-exec-enabled*)
                 (procedure? (car *cng-ssot-fallback-hook*))
                 (or (car *cng-ssot-session-sticky*)
                     (%cng-requires-ssot-fallback? expr)))
            (begin
              (if (and (pair? expr)
                       (memq (car expr) '(define define* define-syntax define-syntax-parameter splicing-let-syntax splicing-letrec-syntax alias set! define-values define-record-type)))
                  (set-car! *cng-ssot-session-sticky* #t))
              (%cng-make-stats (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))
                               #f 0 'ssot-fallback #f #f))
        (if (and (pair? expr)
                 (if (car *cng-native-exec-enabled*)
                     (memq (car expr) '(define define-syntax set! define-values define-record-type))
                     (memq (car expr) '(define define-syntax set!))))
            (let ((fenv (%cng-session-fenv session)))
              (if (car *cng-native-exec-enabled*)
                  (let ((head (car expr)))
                    (cond
                      ((memq head '(define-values define-record-type))
                       (if (procedure? (car *cng-ssot-fallback-hook*))
                           (let ((fb-val (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))))
                             (%cng-make-stats fb-val #f 0 'ssot-fallback #f #f))
                           (let* ((expanded-defs
                                   (if (eq? head 'define-record-type)
                                       (expand-define-record-type expr)
                                       (expand-define-values expr)))
                                  (eval-res (cng-eval-program! session expanded-defs opts)))
                             (%cng-make-stats eval-res #f 0 'none #f #f))))
                      ((eq? head 'define-syntax)
                       (let ((syn-res
                              (guard (ex (else (list '%cng-syn-err ex)))
                                (if fenv (frontend-env-seed-macros! fenv (list expr)))
                                (case-a-r7rs-env-define-macro! r7rs-env (cadr expr) (caddr expr))
                                (cadr expr))))
                         (if (and (pair? syn-res) (eq? (car syn-res) '%cng-syn-err))
                             (if (procedure? (car *cng-ssot-fallback-hook*))
                                 (%cng-make-stats (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))
                                                  #f 0 'ssot-fallback #f #f)
                                 (error "define-syntax failed" (cadr syn-res)))
                             (%cng-make-stats syn-res #f 0 'none #f #f))))
                      ((eq? head 'define)
                       (let ((target (cadr expr)))
                         (cond
                           ((pair? target)
                            (let* ((fn-name (car target))
                                   (params (cdr target))
                                   (raw-forms (cddr expr))
                                   (body-forms (let strip ((fs raw-forms))
                                                 (if (and (pair? fs) (pair? (car fs)) (eq? (caar fs) 'declare))
                                                     (strip (cdr fs))
                                                     fs)))
                                   (body (cond
                                           ((null? body-forms) #f)
                                           ((null? (cdr body-forms)) (car body-forms))
                                           (else (cons 'begin body-forms)))))
                              (case-a-r7rs-env-define! r7rs-env fn-name (list '%case-a-lambda params body))
                              (%cng-make-stats fn-name #f 0 'none #f #f)))
                           ((and (symbol? target)
                                 (pair? (cddr expr))
                                 (null? (cdddr expr))
                                 (pair? (caddr expr))
                                 (eq? (car (caddr expr)) 'lambda)
                                 (pair? (cdr (caddr expr)))
                                 (pair? (cddr (caddr expr))))
                            (let* ((lam (caddr expr))
                                   (params (cadr lam))
                                   (raw-forms (cddr lam))
                                   (body-forms (let strip ((fs raw-forms))
                                                 (if (and (pair? fs) (pair? (car fs)) (eq? (caar fs) 'declare))
                                                     (strip (cdr fs))
                                                     fs)))
                                   (body (cond
                                           ((null? body-forms) #f)
                                           ((null? (cdr body-forms)) (car body-forms))
                                           (else (cons 'begin body-forms)))))
                              (case-a-r7rs-env-define! r7rs-env target (list '%case-a-lambda params body))
                              (%cng-make-stats target #f 0 'none #f #f)))
                           ((and (symbol? target) (pair? (cddr expr)) (null? (cdddr expr)))
                            (let ((rhs-val (cng-eval! session (caddr expr) opts)))
                              (if (case-a-error? rhs-val)
                                  (%cng-make-stats rhs-val #f 0 'none #f #f)
                                  (begin
                                    (case-a-r7rs-env-define! r7rs-env target rhs-val)
                                    (%cng-make-stats target #f 0 'none #f #f)))))
                           (else
                            (if (procedure? (car *cng-ssot-fallback-hook*))
                                (%cng-make-stats (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))
                                                 #f 0 'ssot-fallback #f #f)
                                (%cng-make-stats
                                 (make-case-a-error 'cng-invalid-define "Malformed top-level define" expr)
                                 #f 0 'none #f #f))))))
                      (else ;; set!
                       (let ((rhs-val (cng-eval! session (caddr expr) opts)))
                         (if (case-a-error? rhs-val)
                             (%cng-make-stats rhs-val #f 0 'none #f #f)
                             (%cng-make-stats (case-a-r7rs-env-set! r7rs-env (cadr expr) rhs-val)
                                              #f 0 'none #f #f))))))
                  (let* ((_seed-syn (if (eq? (car expr) 'define-syntax)
                                        (if fenv (frontend-env-seed-macros! fenv (list expr)) #f)
                                        #f))
                         (top-res (case-a-handle-mutable-top-form
                                   expr r7rs-env 'tier3-vm *ctfe-default-step-limit* *ctfe-default-depth-limit*)))
                    (%cng-make-stats top-res #f 0 'none #f #f))))
            (let* ((fenv (%cng-session-fenv session))
                   (expanded (guard (ex (else (list '%cng-macro-error ex)))
                               (case-a-r7rs-env-expand-macros expr r7rs-env))))
              (if (and (pair? expanded) (eq? (car expanded) '%cng-macro-error))
                  (if (and (car *cng-native-exec-enabled*)
                           (procedure? (car *cng-ssot-fallback-hook*)))
                      (%cng-make-stats (%cng-invoke-ssot-fallback! session expr (case-a-r7rs-env->alist r7rs-env))
                                       #f 0 'ssot-fallback #f #f)
                      (error "Macro expansion failed" (cadr expanded)))
                  (if (and (car *cng-native-exec-enabled*)
                           (pair? expanded)
                           (memq (car expanded) '(define define-syntax define-values define-record-type)))
                      (cng-eval-with-stats session expanded opts)
                  (if (and (car *cng-native-exec-enabled*)
                           (pair? expanded)
                           (eq? (car expanded) 'begin)
                           (pair? (cdr expanded))
                           (%cng-begin-has-top-def? (cdr expanded)))
                      (%cng-make-stats (cng-eval-program! session (cdr expanded) opts)
                                       #f 0 'none #f #f)
                  (let* ((norm-expanded (%cng-normalize-literals expanded))
                         (raw-env-alist (case-a-r7rs-env->alist r7rs-env))
                         (env-alist (if (car *cng-native-exec-enabled*)
                                        (%cng-filter-env-alist norm-expanded raw-env-alist)
                                        raw-env-alist))
                         (has-live? (and (car *cng-native-exec-enabled*)
                                         (or (%cng-has-live-env-val? env-alist)
                                             (pair? (%cng-collect-free-sets norm-expanded '() '())))))
                         (cache-key (if has-live? #f (sbi-canonical-expr->string (list norm-expanded env-alist))))
                         (cached (if cache-key (%cng-cache-lookup session cache-key) #f)))
                    (if (car *cng-native-exec-enabled*)
                        (if (and cached (eq? (car cached) '%cng-native-compiled))
                            (let* ((code-len (cng-compiled-code-bytes cached))
                                   (text-bv (let ((x (list-ref cached 4))) (if (bytevector? x) x #f)))
                                   (val (%cng-exec-native-slab! session cached)))
                              (set-car! (%cng-session-hits-box session)
                                        (+ (car (%cng-session-hits-box session)) 1))
                              (%cng-make-stats val #t code-len *JIT-BUFFER-STATUS-EXECUTABLE* #f text-bv))
                            (let ((compiled (%cng-compile-native-slab-with-fenv norm-expanded env-alist fenv r7rs-env)))
                              (if (eq? (car compiled) '%cng-error)
                                  (let ((err (cadr compiled)))
                                    (if (and (procedure? (car *cng-ssot-fallback-hook*))
                                             (not (memq (case-a-error-code err)
                                                        '(cng-code-limit cng-mmap-error cng-mprotect-error))))
                                        (%cng-make-stats (%cng-invoke-ssot-fallback! session expr raw-env-alist)
                                                         #f 0 'ssot-fallback #f #f)
                                        (%cng-make-stats err #f 0 'none #f #f)))
                                  (let* ((text-bv (list-ref compiled 4))
                                         (code-len (bytevector-length text-bv))
                                         (val (%cng-exec-native-slab! session compiled)))
                                    (set-car! (%cng-session-misses-box session)
                                              (+ (car (%cng-session-misses-box session)) 1))
                                    (set-car! (%cng-session-bytes-box session)
                                              (+ (car (%cng-session-bytes-box session)) code-len))
                                    (if (and cache-key (not (procedure? val)) (not (pair? val)) (not (vector? val)))
                                        (%cng-cache-insert! session cache-key compiled))
                                    (%cng-make-stats val #f code-len *JIT-BUFFER-STATUS-EXECUTABLE* #f text-bv)))))
                        (if cached
                            (let* ((vm-lir (cadr cached))
                                   (text-bv (caddr cached))
                                   (jit-buf (cadddr cached))
                                   (val (case-a-eval-tier3-vm-from-lir vm-lir vm-fuel)))
                              (set-car! (%cng-session-hits-box session)
                                        (+ (car (%cng-session-hits-box session)) 1))
                              (%cng-make-stats val #t (bytevector-length text-bv) (jit-buffer-status jit-buf) vm-lir text-bv))
                            (let* ((pc (%cng-next-pc!))
                                   (compiled (%cng-compile-expr-in-memory-with-fenv norm-expanded env-alist pc fenv)))
                              (if (eq? (car compiled) '%cng-error)
                                  (%cng-make-stats (cadr compiled) #f 0 'none #f #f)
                                  (let* ((vm-lir (cadr compiled))
                                         (text-bv (caddr compiled))
                                         (jit-buf (cadddr compiled))
                                         (code-len (bytevector-length text-bv))
                                         (val (case-a-eval-tier3-vm-from-lir vm-lir vm-fuel)))
                                    (set-car! (%cng-session-misses-box session)
                                              (+ (car (%cng-session-misses-box session)) 1))
                                    (set-car! (%cng-session-bytes-box session)
                                              (+ (car (%cng-session-bytes-box session)) code-len))
                                    (%cng-cache-insert! session cache-key compiled)
                                    (%cng-make-stats val #f code-len (jit-buffer-status jit-buf) vm-lir text-bv)))))))))))))))))

(define (cng-eval! session expr . opt-opts)
  (let* ((opts (if (pair? opt-opts) (car opt-opts) '()))
         (stats (cng-eval-with-stats session expr opts)))
    (cdr (assq 'result stats))))

(define (cng-eval-program! session forms . opt-opts)
  (let ((opts (if (pair? opt-opts) (car opt-opts) '())))
    (let loop ((fs forms) (last-val #f))
      (if (null? fs)
          last-val
          (let ((v (cng-eval! session (car fs) opts)))
            (if (case-a-error? v)
                v
                (loop (cdr fs) v)))))))

(define (cng-register-precompiled-slab! session key compiled)
  (let ((code-len (cng-compiled-code-bytes compiled)))
    (set-car! (%cng-session-hits-box session)
              (+ (car (%cng-session-hits-box session)) 1))
    (set-car! (%cng-session-bytes-box session)
              (+ (car (%cng-session-bytes-box session)) code-len))
    (%cng-cache-insert! session key compiled)
    compiled))

(define (cng-compile-whole-module-slab-with-relocs session forms)
  (let* ((norm-forms (%cng-normalize-literals-list forms))
         (out (%cng-build-native-slab-core norm-forms 'all (%cng-session-fenv session) #f #t #f)))
    (if (eq? (car out) '%cng-error)
        out
        (let* ((compiled (cadr out))
               (asm-res (caddr out))
               (code-len (cng-compiled-code-bytes compiled)))
          (set-car! (%cng-session-misses-box session)
                    (+ (car (%cng-session-misses-box session)) 1))
          (set-car! (%cng-session-bytes-box session)
                    (+ (car (%cng-session-bytes-box session)) code-len))
          (%cng-cache-insert! session "__cng_whole_module__" compiled)
          (list '%cng-whole-compiled compiled asm-res)))))

(define (cng-compile-whole-module-relocatable-only session forms)
  (let ((norm-forms (%cng-normalize-literals-list forms)))
    (%cng-build-native-slab-core norm-forms 'all (%cng-session-fenv session) #f #t #t)))

(define (cng-compile-whole-module-slab session forms)
  (let* ((norm-forms (%cng-normalize-literals-list forms))
         (compiled (%cng-build-native-slab-from-forms norm-forms 'all (%cng-session-fenv session) #f)))
    (if (eq? (car compiled) '%cng-error)
        compiled
        (let ((code-len (cng-compiled-code-bytes compiled)))
          (set-car! (%cng-session-misses-box session)
                    (+ (car (%cng-session-misses-box session)) 1))
          (set-car! (%cng-session-bytes-box session)
                    (+ (car (%cng-session-bytes-box session)) code-len))
          (%cng-cache-insert! session "__cng_whole_module__" compiled)
          compiled))))

(define (cng-exec-whole-module-slab! session payload)
  (%cng-exec-native-slab! session payload))

;;; -----------------------------------------------------------------------
;;; 5. Tiered JIT Promotion Bridge: Bytecode VM -> Native W^X Slab (#1031)
;;; -----------------------------------------------------------------------

(define *cng-tier1-arg-buf* (cons #f '()))
(define *cng-tier1-fast-compile* (cons #f '()))

(define (%cng-ensure-tier1-arg-buf!)
  (or (car *cng-tier1-arg-buf*)
      (let* ((ptr (sys-mmap-32bit 4096))
             (addr (%to-fixnum ptr)))
        (if (<= addr 0)
            #f
            (begin
              (set-car! *cng-tier1-arg-buf* ptr)
              ptr)))))

(define (cng-free-tier1-arg-buf!)
  (let ((ptr (car *cng-tier1-arg-buf*)))
    (if ptr
        (begin
          (sys-munmap ptr 4096)
          (set-car! *cng-tier1-arg-buf* #f)))))

(define (%cng-tier1-sym-append idx)
  (string->symbol (string-append "__t1_arg" (number->string idx))))

(define (%cng-ast-size-bounded expr limit)
  (let walk ((x expr) (cnt 0))
    (cond
      ((> cnt limit) cnt)
      ((pair? x)
       (let ((c1 (walk (car x) (+ cnt 1))))
         (if (> c1 limit)
             c1
             (walk (cdr x) c1))))
      (else cnt))))

(define (%cng-merge-gvars dst extra)
  (let loop ((xs extra) (acc dst))
    (if (null? xs)
        acc
        (let ((g (car xs)))
          (loop (cdr xs) (if (memq g acc) acc (cons g acc)))))))

(define (%cng-find-cell-in-protos-or-env protos glob-env sym)
  (let loop ((ps protos))
    (if (pair? ps)
        (let ((cell (vm-proto-find-gcache-cell (car ps) sym)))
          (if (pair? cell)
              cell
              (loop (cdr ps))))
        (if glob-env
            (%r7rs-env-find-cell glob-env sym)
            #f))))

(define (%cng-build-gvar-binds gvar-syms glob-env record? . opt-protos)
  (let ((protos (if (pair? opt-protos) (car opt-protos) '())))
    (if (null? gvar-syms)
        '()
        (cond
          ((and (not glob-env) (null? protos))
           (if record? (vm-tier1-record-reject! 9))
           #f)
          ((> (length gvar-syms) 12)
           (if record? (vm-tier1-record-reject! 8))
           #f)
          (else
           (let loop ((gs gvar-syms) (acc '()))
             (if (null? gs)
                 acc
                 (let* ((g (car gs))
                        (cell (%cng-find-cell-in-protos-or-env protos glob-env g)))
                   (if (not (pair? cell))
                       (begin
                         (if record? (vm-tier1-record-reject! 9))
                         #f)
                       (let ((idx (%cng-register-live-cell! cell)))
                         (loop (cdr gs)
                               (cons (list g (list 'cdr (list '%cng-env-ref idx)))
                                     acc))))))))))))

(define *cng-tier1-unsafe-host-externs*
  '(eval apply load call/cc call-with-current-continuation dynamic-wind
    raise raise-continuable with-exception-handler error
    map for-each string-map string-for-each vector-map vector-for-each
    call-with-port call-with-socket call-with-input-file call-with-output-file
    with-input-from-file with-output-to-file with-fuel-limit
    make-thread thread-start! thread-yield! thread-sleep! thread-join!
    thread-terminate! green-wait-fd-readable! green-wait-fd-writable!
    make-mutex mutex-lock! mutex-unlock!
    green-reset-epoll-after-fork!
    green-io-backend green-set-io-backend! green-io-uring-available?
    process-fork process-waitpid process-kill
    sys-setpgid sys-dup2 process-exec %posix-spawn-with-fds
    process-run process-capture process-run-parallel
    create-directory-parents delete-directory-recursive directory-walk make-temp-directory
    tcp-for-each-chunk tcp-pipe! tcp-serve-seq tcp-serve-concurrent
    tcp-serve-concurrent-workers tcp-set-worker-init-hook!
    tcp-sendfile tcp-stream-close! tls-wrap-connection tcp-set-tls-wrapper!
    run-tcp-seq-cli run-tcp-concurrent-cli
    socket-accept socket-recv socket-send tcp-recv tcp-send-all
    http-serve-seq http-serve-concurrent http-serve-concurrent-workers
    run-http-server-cli run-http-concurrent-cli
    http-router http-request-body http-file-response http-static-handler
    stage-if stage-let stage-begin stage-verify-tower-collapse
    wb-make-evaluator wb-eval-now wb-specialize))

(define (%cng-tier1-safe-host-extern? sym val)
  (and (symbol? sym)
       (procedure? val)
       (not (vm-closure? val))
       (host-extern-symbol? sym)
       (not (eq? (proteus-kernel-prim-class sym) 'unsafe-io-or-control))
       (not (memq sym *cng-tier1-unsafe-host-externs*))))

(define (%cng-tier1-env-empty? env)
  (let loop ((cur env))
    (cond
      ((null? cur) #t)
      ((and (pair? cur) (vector? (car cur)) (= (vector-length (car cur)) 0))
       (loop (cdr cur)))
      (else #f))))

(define (%cng-tier1-remq-list xs drop)
  (let loop ((cur xs) (acc '()))
    (if (null? cur)
        (reverse acc)
        (loop (cdr cur)
              (if (memq (car cur) drop) acc (cons (car cur) acc))))))

(define (%cng-tier1-wrap-upcall callee-expr args)
  (cond
    ((null? args) (list '%vm-tier1-upcall-0 callee-expr))
    ((null? (cdr args)) (list '%vm-tier1-upcall-1 callee-expr (car args)))
    ((null? (cddr args)) (list '%vm-tier1-upcall-2 callee-expr (car args) (cadr args)))
    ((null? (cdddr args)) (list '%vm-tier1-upcall-3 callee-expr (car args) (cadr args) (caddr args)))
    (else (list '%vm-tier1-upcall-n callee-expr (cons 'list args)))))

(define (%cng-tier1-rewrite-list exprs bound-vars loop-vars upcall-cell-map)
  (let loop ((xs exprs) (acc '()))
    (if (null? xs)
        (reverse acc)
        (loop (cdr xs)
              (cons (%cng-tier1-rewrite-upcalls (car xs) bound-vars loop-vars upcall-cell-map)
                    acc)))))

(define (%cng-tier1-rewrite-upcalls expr bound-vars loop-vars upcall-cell-map)
  (if (not (pair? expr))
      expr
      (let ((head (car expr)))
        (cond
          ((eq? head 'quote)
           expr)
          ((eq? head 'if)
           (cons 'if (%cng-tier1-rewrite-list (cdr expr) bound-vars loop-vars upcall-cell-map)))
          ((memq head '(begin and or when unless))
           (cons head (%cng-tier1-rewrite-list (cdr expr) bound-vars loop-vars upcall-cell-map)))
          ((eq? head 'cond)
           (cons 'cond
                 (let cloop ((cs (cdr expr)) (acc '()))
                   (if (null? cs)
                       (reverse acc)
                       (let ((cl (car cs)))
                         (cloop (cdr cs)
                                (cons (if (eq? (car cl) 'else)
                                          (cons 'else
                                                (%cng-tier1-rewrite-list (cdr cl) bound-vars loop-vars upcall-cell-map))
                                          (%cng-tier1-rewrite-list cl bound-vars loop-vars upcall-cell-map))
                                      acc)))))))
          ((eq? head 'case)
           (if (pair? (cdr expr))
               (cons 'case
                     (cons (%cng-tier1-rewrite-upcalls (cadr expr) bound-vars loop-vars upcall-cell-map)
                           (let cloop ((cs (cddr expr)) (acc '()))
                             (if (null? cs)
                                 (reverse acc)
                                 (let ((cl (car cs)))
                                   (cloop (cdr cs)
                                          (cons (cons (car cl)
                                                      (%cng-tier1-rewrite-list (cdr cl) bound-vars loop-vars upcall-cell-map))
                                                acc)))))))
               expr))
          ((eq? head 'let)
           (if (symbol? (cadr expr))
               (let* ((lname (cadr expr))
                      (bindings (caddr expr))
                      (body (cdddr expr))
                      (vars (let vloop ((bs bindings) (acc '()))
                              (if (null? bs) (reverse acc) (vloop (cdr bs) (cons (caar bs) acc)))))
                      (new-bs (let bloop ((bs bindings) (acc '()))
                                (if (null? bs)
                                    (reverse acc)
                                    (let ((b (car bs)))
                                      (bloop (cdr bs)
                                             (cons (list (car b)
                                                         (%cng-tier1-rewrite-upcalls (cadr b) bound-vars loop-vars upcall-cell-map))
                                                   acc))))))
                      (new-bvars (append vars (%cng-tier1-remq-list bound-vars (list lname))))
                      (new-lvars (cons lname (%cng-tier1-remq-list loop-vars vars))))
                 (cons 'let
                       (cons lname
                             (cons new-bs
                                   (%cng-tier1-rewrite-list body new-bvars new-lvars upcall-cell-map)))))
               (let* ((bindings (cadr expr))
                      (body (cddr expr))
                      (vars (let vloop ((bs bindings) (acc '()))
                              (if (null? bs) (reverse acc) (vloop (cdr bs) (cons (caar bs) acc)))))
                      (new-bs (let bloop ((bs bindings) (acc '()))
                                (if (null? bs)
                                    (reverse acc)
                                    (let ((b (car bs)))
                                      (bloop (cdr bs)
                                             (cons (list (car b)
                                                         (%cng-tier1-rewrite-upcalls (cadr b) bound-vars loop-vars upcall-cell-map))
                                                   acc))))))
                      (new-bvars (append vars bound-vars))
                      (new-lvars (%cng-tier1-remq-list loop-vars vars)))
                 (cons 'let
                       (cons new-bs
                             (%cng-tier1-rewrite-list body new-bvars new-lvars upcall-cell-map))))))
          ((eq? head 'let*)
           (let loop ((bs (cadr expr)) (bvars bound-vars) (lvars loop-vars) (rbs '()))
             (if (null? bs)
                 (cons 'let*
                       (cons (reverse rbs)
                             (%cng-tier1-rewrite-list (cddr expr) bvars lvars upcall-cell-map)))
                 (let* ((b (car bs))
                        (v (car b))
                        (rinit (%cng-tier1-rewrite-upcalls (cadr b) bvars lvars upcall-cell-map)))
                   (loop (cdr bs)
                         (cons v bvars)
                         (%cng-tier1-remq-list lvars (list v))
                         (cons (list v rinit) rbs))))))
          (else
           (let ((rargs (%cng-tier1-rewrite-list (cdr expr) bound-vars loop-vars upcall-cell-map)))
             (cond
               ((and (symbol? head)
                     (memq head bound-vars)
                     (not (memq head loop-vars)))
                (%cng-tier1-wrap-upcall head rargs))
               ((pair? head)
                (%cng-tier1-wrap-upcall
                 (%cng-tier1-rewrite-upcalls head bound-vars loop-vars upcall-cell-map)
                 rargs))
               ((and (symbol? head)
                     (not (memq head bound-vars))
                     (not (memq head loop-vars)))
                (let ((uc (assq head upcall-cell-map)))
                  (if uc
                      (%cng-tier1-wrap-upcall (list 'cdr (list '%cng-env-ref (cdr uc))) rargs)
                      (cons head rargs))))
               (else
                (cons head rargs)))))))))

(define (%cng-tier1-r7rs-prim-alias sym argc)
  (cond
    ((= argc 1)
     (case sym
       ((number?) '%number?)
       ((complex?) '%complex?)
       ((real?) '%real?)
       ((rational?) '%rational?)
       ((integer?) '%integer?)
       ((exact?) '%exact?)
       ((inexact?) '%inexact?)
       ((exact-integer?) '%exact-integer?)
       (else #f)))
    ((= argc 2)
     (case sym
       ((eqv?) '%eqv?)
       ((equal?) '%eval-equal?)
       (else #f)))
    (else #f)))

(define (%cng-tier1-formals->vars formals acc)
  (cond
    ((null? formals) acc)
    ((symbol? formals) (cons formals acc))
    ((pair? formals)
     (%cng-tier1-formals->vars (cdr formals) (cons (car formals) acc)))
    (else acc)))

(define (%cng-tier1-rewrite-r7rs-list exprs bound-vars)
  (let loop ((xs exprs) (acc '()))
    (if (null? xs)
        (reverse acc)
        (loop (cdr xs)
              (cons (%cng-tier1-rewrite-r7rs-prims (car xs) bound-vars)
                    acc)))))

(define (%cng-tier1-rewrite-r7rs-prims expr bound-vars)
  (if (not (pair? expr))
      expr
      (let ((head (car expr)))
        (cond
          ((eq? head 'quote)
           expr)
          ((eq? head 'lambda)
           (if (and (pair? (cdr expr)) (pair? (cddr expr)))
               (let* ((formals (cadr expr))
                      (new-bvars (%cng-tier1-formals->vars formals bound-vars)))
                 (cons 'lambda
                       (cons formals
                             (%cng-tier1-rewrite-r7rs-list (cddr expr) new-bvars))))
               expr))
          ((eq? head 'if)
           (cons 'if (%cng-tier1-rewrite-r7rs-list (cdr expr) bound-vars)))
          ((memq head '(begin and or when unless))
           (cons head (%cng-tier1-rewrite-r7rs-list (cdr expr) bound-vars)))
          ((eq? head 'cond)
           (cons 'cond
                 (let cloop ((cs (cdr expr)) (acc '()))
                   (if (null? cs)
                       (reverse acc)
                       (let ((cl (car cs)))
                         (cloop (cdr cs)
                                (cons (if (eq? (car cl) 'else)
                                          (cons 'else
                                                (%cng-tier1-rewrite-r7rs-list (cdr cl) bound-vars))
                                          (%cng-tier1-rewrite-r7rs-list cl bound-vars))
                                      acc)))))))
          ((eq? head 'case)
           (if (pair? (cdr expr))
               (cons 'case
                     (cons (%cng-tier1-rewrite-r7rs-prims (cadr expr) bound-vars)
                           (let cloop ((cs (cddr expr)) (acc '()))
                             (if (null? cs)
                                 (reverse acc)
                                 (let ((cl (car cs)))
                                   (cloop (cdr cs)
                                          (cons (cons (car cl)
                                                      (%cng-tier1-rewrite-r7rs-list (cdr cl) bound-vars))
                                                acc)))))))
               expr))
          ((eq? head 'let)
           (if (and (pair? (cdr expr)) (symbol? (cadr expr)))
               (let* ((lname (cadr expr))
                      (bindings (caddr expr))
                      (body (cdddr expr))
                      (vars (let vloop ((bs bindings) (acc '()))
                              (if (null? bs) (reverse acc) (vloop (cdr bs) (cons (caar bs) acc)))))
                      (new-bs (let bloop ((bs bindings) (acc '()))
                                (if (null? bs)
                                    (reverse acc)
                                    (let ((b (car bs)))
                                      (bloop (cdr bs)
                                             (cons (list (car b)
                                                         (%cng-tier1-rewrite-r7rs-prims (cadr b) bound-vars))
                                                   acc))))))
                      (new-bvars (cons lname (append vars bound-vars))))
                 (cons 'let
                       (cons lname
                             (cons new-bs
                                   (%cng-tier1-rewrite-r7rs-list body new-bvars)))))
               (let* ((bindings (cadr expr))
                      (body (cddr expr))
                      (vars (let vloop ((bs bindings) (acc '()))
                              (if (null? bs) (reverse acc) (vloop (cdr bs) (cons (caar bs) acc)))))
                      (new-bs (let bloop ((bs bindings) (acc '()))
                                (if (null? bs)
                                    (reverse acc)
                                    (let ((b (car bs)))
                                      (bloop (cdr bs)
                                             (cons (list (car b)
                                                         (%cng-tier1-rewrite-r7rs-prims (cadr b) bound-vars))
                                                   acc))))))
                      (new-bvars (append vars bound-vars)))
                 (cons 'let
                       (cons new-bs
                             (%cng-tier1-rewrite-r7rs-list body new-bvars))))))
          ((eq? head 'let*)
           (let loop ((bs (cadr expr)) (bvars bound-vars) (rbs '()))
             (if (null? bs)
                 (cons 'let*
                       (cons (reverse rbs)
                             (%cng-tier1-rewrite-r7rs-list (cddr expr) bvars)))
                 (let* ((b (car bs))
                        (v (car b))
                        (rinit (%cng-tier1-rewrite-r7rs-prims (cadr b) bvars)))
                   (loop (cdr bs)
                         (cons v bvars)
                         (cons (list v rinit) rbs))))))
          (else
           (let* ((rargs (%cng-tier1-rewrite-r7rs-list (cdr expr) bound-vars))
                  (alias (if (and (symbol? head) (not (memq head bound-vars)))
                             (%cng-tier1-r7rs-prim-alias head (length rargs))
                             #f)))
             (cond
               (alias
                (cons alias rargs))
               ((pair? head)
                (cons (%cng-tier1-rewrite-r7rs-prims head bound-vars) rargs))
               (else
                (cons head rargs)))))))))

(define (%cng-collect-tier1-closure owner fname params body callees allocs? has-loop? gvars has-upcall? glob-env record?)
  (let ((max-nodes (if has-loop? 480 360))
        (max-fns (if has-loop? 8 6))
        (init-protos (if (vm-proto? owner) (list owner) '())))
    (if (null? callees)
        (let ((sz (%cng-ast-size-bounded body max-nodes)))
          (cond
            ;; Intentional cost-benefit guard (#1092): standalone tiny leaves (< 6 AST cons cells,
            ;; e.g. (+ x 1)) incur more CNG compile + native trampoline overhead than VM dispatch,
            ;; while transitive BFS still inlines them into callers and *vm-tier1-allow-small*
            ;; covers host callbacks. Benchmarked A/B (#1092): relaxing adds +110 KB / +5.1 MiB RSS
            ;; with zero Suite 2 wall-clock speedup (~13.2s).
            ((and (not has-loop?) (not (car *vm-tier1-allow-small*)) (< sz 6))
             (if record? (vm-tier1-record-reject! 5))
             #f)
            ((> sz max-nodes)
             (if record? (vm-tier1-record-reject! 6))
             #f)
            (else
             (let ((gvar-binds (%cng-build-gvar-binds gvars glob-env record? init-protos)))
               (if (not gvar-binds)
                   #f
                   (list allocs? (list (list fname (list 'lambda params body))) gvar-binds '() has-upcall?))))))
        (if (and (not glob-env) (null? init-protos))
            (begin
              (if record? (vm-tier1-record-reject! 9))
              #f)
            (let ((init-nodes (%cng-ast-size-bounded body max-nodes)))
              (if (> init-nodes max-nodes)
                  (begin
                    (if record? (vm-tier1-record-reject! 6))
                    #f)
                  (let bfs ((work callees)
                            (seen (list fname))
                            (bindings (list (list fname (list 'lambda params body))))
                            (fn-count 1)
                            (node-count init-nodes)
                            (any-allocs? allocs?)
                            (all-gvars gvars)
                            (upcall-cells '())
                            (any-upcall? has-upcall?)
                            (seen-protos init-protos))
                    (cond
                      ((null? work)
                       (let ((gvar-binds (%cng-build-gvar-binds all-gvars glob-env record? seen-protos)))
                         (if (not gvar-binds)
                             #f
                             (list any-allocs? bindings gvar-binds upcall-cells any-upcall?))))
                      ((memq (car work) seen)
                       (bfs (cdr work) seen bindings fn-count node-count any-allocs? all-gvars upcall-cells any-upcall? seen-protos))
                      (else
                       (let* ((c (car work))
                              (cell (%cng-find-cell-in-protos-or-env seen-protos glob-env c))
                              (val (if (pair? cell) (cdr cell) #f)))
                         (if (and (pair? cell)
                                  (vm-closure? val)
                                  (%cng-tier1-env-empty? (vm-closure-env val)))
                             (if (>= fn-count max-fns)
                                 (if (< (length upcall-cells) 16)
                                     (let ((idx (%cng-register-live-cell! cell)))
                                       (bfs (cdr work)
                                            (cons c seen)
                                            bindings
                                            fn-count
                                            node-count
                                            #t
                                            all-gvars
                                            (cons (cons c idx) upcall-cells)
                                            #t
                                            seen-protos))
                                     (begin
                                       (if record? (vm-tier1-record-reject! 7))
                                       #f))
                                 (let* ((cproto (vm-closure-proto val))
                                        (cmeta (vm-proto-tier1-meta cproto)))
                                   (if (not (and (pair? cmeta)
                                                 (pair? (cdr cmeta))
                                                 (pair? (cddr cmeta))
                                                 (pair? (cdddr cmeta))
                                                 (eq? (car cmeta) c)))
                                       (if (< (length upcall-cells) 16)
                                           (let ((idx (%cng-register-live-cell! cell)))
                                             (bfs (cdr work)
                                                  (cons c seen)
                                                  bindings
                                                  fn-count
                                                  node-count
                                                  #t
                                                  all-gvars
                                                  (cons (cons c idx) upcall-cells)
                                                  #t
                                                  seen-protos))
                                           (begin
                                             (if record? (vm-tier1-record-reject! 10))
                                             #f))
                                       (let* ((cparams (cadr cmeta))
                                              (cbody (caddr cmeta))
                                              (ccallees (cadddr cmeta))
                                              (calloc? (if (pair? (cddddr cmeta)) (car (cddddr cmeta)) #f))
                                              (cgvars (let ((t (if (pair? (cddddr cmeta)) (cddr (cddddr cmeta)) '())))
                                                        (if (pair? t) (car t) '())))
                                              (cupcall? (let ((t (if (pair? (cddddr cmeta)) (cddr (cddddr cmeta)) '())))
                                                          (if (and (pair? t) (pair? (cdr t))) (cadr t) #f)))
                                              (next-gvars (%cng-merge-gvars all-gvars cgvars))
                                              (next-nodes (+ node-count (%cng-ast-size-bounded cbody (- max-nodes node-count)))))
                                         (cond
                                           ((> next-nodes max-nodes)
                                            (if (< (length upcall-cells) 16)
                                                (let ((idx (%cng-register-live-cell! cell)))
                                                  (bfs (cdr work)
                                                       (cons c seen)
                                                       bindings
                                                       fn-count
                                                       node-count
                                                       #t
                                                       all-gvars
                                                       (cons (cons c idx) upcall-cells)
                                                       #t
                                                       seen-protos))
                                                (begin
                                                  (if record? (vm-tier1-record-reject! 6))
                                                  #f)))
                                           ((> (length next-gvars) 12)
                                            (if (< (length upcall-cells) 16)
                                                (let ((idx (%cng-register-live-cell! cell)))
                                                  (bfs (cdr work)
                                                       (cons c seen)
                                                       bindings
                                                       fn-count
                                                       node-count
                                                       #t
                                                       all-gvars
                                                       (cons (cons c idx) upcall-cells)
                                                       #t
                                                       seen-protos))
                                                (begin
                                                  (if record? (vm-tier1-record-reject! 8))
                                                  #f)))
                                           (else
                                            (bfs (append ccallees (cdr work))
                                                 (cons c seen)
                                                 (cons (list c (list 'lambda cparams cbody)) bindings)
                                                 (+ fn-count 1)
                                                 next-nodes
                                                 (or any-allocs? calloc? cupcall?)
                                                 next-gvars
                                                 upcall-cells
                                                 (or any-upcall? cupcall?)
                                                 (cons cproto seen-protos))))))))
                             (if (and (pair? cell) (%cng-tier1-safe-host-extern? c val))
                                 (bfs (cdr work)
                                      (cons c seen)
                                      bindings
                                      fn-count
                                      node-count
                                      #t
                                      all-gvars
                                      upcall-cells
                                      any-upcall?
                                      seen-protos)
                                 (begin
                                   (if record?
                                       (vm-tier1-record-reject!
                                        (cond
                                          ((not (pair? cell)) 11)
                                          ((vm-closure? val) 12)
                                          ((procedure? val) 13)
                                          (else 14))))
                                   #f)))))))))))))

(define (%cng-finish-tier1-alloc! slab-r12-ptr hcur-addr hend-addr)
  (let* ((nr12 (%raw-load slab-r12-ptr 0))
         (nr12-addr (%to-fixnum nr12)))
    (if (and (>= nr12-addr hcur-addr) (<= nr12-addr hend-addr))
        (let ((rem (bitwise-and nr12-addr 7)))
          (%set-heap-ptr! (if (= rem 0) nr12 (%ptr-add nr12 (- 8 rem))))))))

(define (%cng-tier1-load-syms-n start cnt)
  (let loop ((i 0) (acc '()))
    (if (>= i cnt)
        (reverse acc)
        (loop (+ i 1) (cons (%cng-tier1-sym-append (+ start i)) acc)))))

(define (%cng-tier1-upcall-head? sym)
  (memq sym '(%vm-tier1-upcall-0
              %vm-tier1-upcall-1
              %vm-tier1-upcall-2
              %vm-tier1-upcall-3
              %vm-tier1-upcall-n)))

(define (%cng-tier1-count-upcalls-and-nodes expr acc)
  (cond
    ((not (pair? expr))
     (cons (car acc) (+ (cdr acc) 1)))
    ((eq? (car expr) 'quote)
     (cons (car acc) (+ (cdr acc) 1)))
    (else
     (let* ((u0 (if (%cng-tier1-upcall-head? (car expr)) (+ (car acc) 1) (car acc)))
            (n0 (+ (cdr acc) 1)))
       (let loop ((xs (cdr expr)) (cur (cons u0 n0)))
         (if (pair? xs)
             (loop (cdr xs) (%cng-tier1-count-upcalls-and-nodes (car xs) cur))
             cur))))))

(define (%cng-tier1-upcall-heavy? closure-bindings)
  (let loop ((bs closure-bindings) (acc (cons 0 0)))
    (if (null? bs)
        (let ((upcalls (car acc))
              (nodes (cdr acc)))
          (and (> upcalls 0)
               (>= (* upcalls 8) nodes)))
        (loop (cdr bs) (%cng-tier1-count-upcalls-and-nodes (cadr (car bs)) acc)))))

(define (%cng-compile-tier1-plan! session owner meta glob-env tier is-tier2? record? is-osr?)
  (let ((cur-cache (car (%cng-session-cache-box session)))
        (cur-bytes (car (%cng-session-bytes-box session))))
    (if (or (>= (length cur-cache) (cng-max-native-cache-entries))
            (>= cur-bytes (cng-max-code-bytes)))
        (begin
          (if record? (vm-tier1-record-reject! 2))
          'tier1-disabled)
        (let ((arg-buf-ptr (%cng-ensure-tier1-arg-buf!)))
          (if (not arg-buf-ptr)
              (begin
                (if record? (vm-tier1-record-reject! 3))
                'tier1-disabled)
              (let* ((fname (car meta))
                     (params (cadr meta))
                     (arity (length params))
                     (body (caddr meta))
                     (callees (if (pair? (cdddr meta)) (cadddr meta) '()))
                     (allocs? (if (pair? (cddddr meta)) (car (cddddr meta)) #f))
                     (has-loop? (if (and (pair? (cddddr meta))
                                         (pair? (cdr (cddddr meta))))
                                    (cadr (cddddr meta))
                                    #f))
                     (tail2 (if (pair? (cddddr meta)) (cddr (cddddr meta)) '()))
                     (gvars (if (pair? tail2) (car tail2) '()))
                     (has-upcall? (if (and (pair? tail2) (pair? (cdr tail2))) (cadr tail2) #f))
                     (tail3 (if (and (pair? tail2) (pair? (cdr tail2))) (cddr tail2) '()))
                     (cap-syms (if (pair? tail3) (car tail3) '()))
                     (cap-locs (if (and (pair? tail3) (pair? (cdr tail3))) (cadr tail3) '()))
                     (n-caps (length cap-syms))
                     (hooks (car *cng-host-heap-hooks*))
                     (use-hooks? (pair? hooks)))
                (if (or (< arity 0)
                        (> (+ arity n-caps) 8)
                        (and use-hooks? (pair? cap-locs)))
                    (begin
                      (if record? (vm-tier1-record-reject! 4))
                      'tier1-disabled)
                    (let ((closure-res (%cng-collect-tier1-closure owner fname params body callees allocs? has-loop? gvars has-upcall? glob-env record?)))
                      (if (not closure-res)
                          'tier1-disabled
                          (let* ((raw-allocs? (car closure-res))
                                 (raw-bindings (cadr closure-res))
                                 (gvar-binds (caddr closure-res))
                                 (upcall-cell-map (cadddr closure-res))
                                 (res-upcall? (car (cddddr closure-res)))
                                 (any-upcall? (or res-upcall? (pair? upcall-cell-map)))
                                 (any-allocs? (or raw-allocs? any-upcall?))
                                 (closure-bindings
                                  (let bloop ((bs raw-bindings) (acc '()))
                                    (if (null? bs)
                                        (reverse acc)
                                        (let* ((b (car bs))
                                               (bname (car b))
                                               (blam (cadr b))
                                               (bparams (cadr blam))
                                               (bbody (caddr blam))
                                               (rw-bvars (if (and (eq? bname fname) (pair? cap-syms))
                                                             (append bparams cap-syms)
                                                             bparams))
                                               (bbody1 (%cng-tier1-rewrite-r7rs-prims bbody rw-bvars))
                                               (bbody2 (if any-upcall?
                                                           (%cng-tier1-rewrite-upcalls bbody1 rw-bvars '() upcall-cell-map)
                                                           bbody1)))
                                          (bloop (cdr bs)
                                                 (cons (list bname
                                                             (list 'lambda bparams bbody2))
                                                       acc))))))
                                 (arg-buf-addr (%to-fixnum arg-buf-ptr))
                                 (tmp-syms (%cng-tier1-load-syms-n 0 arity))
                                 (cap-tmp-syms (%cng-tier1-load-syms-n arity n-caps))
                                 (all-load-syms (append tmp-syms cap-tmp-syms))
                                 (load-binds
                                  (let loop ((ts all-load-syms) (i 0) (acc '()))
                                    (if (null? ts)
                                        (reverse acc)
                                        (loop (cdr ts)
                                              (+ i 1)
                                              (cons (list (car ts)
                                                          (list '%raw-load
                                                                (list '%ptr-add 0 arg-buf-addr)
                                                                (* i 8)))
                                                    acc)))))
                                 (cap-binds
                                  (let loop ((cs cap-syms) (cts cap-tmp-syms) (acc '()))
                                    (if (null? cs)
                                        (reverse acc)
                                        (loop (cdr cs) (cdr cts) (cons (list (car cs) (car cts)) acc)))))
                                 (core-expr (list 'letrec closure-bindings (cons fname tmp-syms)))
                                 (core-plus-caps
                                  (if (null? cap-binds)
                                      core-expr
                                      (list 'let cap-binds core-expr)))
                                 (core-plus-gvars
                                  (if (null? gvar-binds)
                                      core-plus-caps
                                      (list 'let gvar-binds core-plus-caps)))
                                 (wrapped-expr
                                  (if (null? load-binds)
                                      core-plus-gvars
                                      (list 'let load-binds core-plus-gvars)))
                                 (tier1-host-gc? (and any-allocs? (not use-hooks?) (%cng-host-gc-ready?)))
                                 (upcall-heavy? (and (not is-tier2?)
                                                     (not is-osr?)
                                                     (not has-loop?)
                                                     any-upcall?
                                                     (%cng-tier1-upcall-heavy? closure-bindings))))
                            (if upcall-heavy?
                                (begin
                                  (if record? (vm-tier1-record-reject! 19))
                                  'tier1-disabled)
                                (let ((compiled
                                       (let ((prev-fast (car *cng-tier1-fast-compile*))
                                             (prev-tier (car *cng-compile-tier*)))
                                         (set-car! *cng-tier1-fast-compile* #t)
                                         (set-car! *cng-compile-tier* tier)
                                         (guard (ex (else
                                                     (set-car! *cng-tier1-fast-compile* prev-fast)
                                                     (set-car! *cng-compile-tier* prev-tier)
                                                     (list '%cng-error ex)))
                                           (let ((res (%cng-compile-native-slab-with-fenv
                                                       wrapped-expr
                                                       '()
                                                       (%cng-session-fenv session)
                                                       #f
                                                       (if tier1-host-gc? 'all 'none))))
                                             (set-car! *cng-tier1-fast-compile* prev-fast)
                                             (set-car! *cng-compile-tier* prev-tier)
                                             res)))))
                            (if (or (not (pair? compiled))
                                    (not (eq? (car compiled) '%cng-native-compiled)))
                                (begin
                                  (if record? (vm-tier1-record-reject! 15))
                                  'tier1-disabled)
                                (let* ((code-len (bytevector-length (list-ref compiled 4)))
                                       (slab-ptr (list-ref compiled 1))
                                       (entry-off (list-ref compiled 3))
                                       (heap-limit-off (list-ref compiled 5))
                                       (final-r12-off (list-ref compiled 6))
                                       (entry-ptr (%ptr-add slab-ptr entry-off)))
                                  (if (and any-allocs?
                                           (not use-hooks?)
                                           (or (not (integer? final-r12-off))
                                               (and (not tier1-host-gc?)
                                                    (not (integer? heap-limit-off)))))
                                      (begin
                                        (if record? (vm-tier1-record-reject! 16))
                                        'tier1-disabled)
                                      (let* ((hs (if (or use-hooks? any-allocs?)
                                                     #f
                                                     (%cng-session-ensure-heap! session)))
                                             (heap-cur (if hs (list-ref hs 1) 0))
                                             (heap-end (if hs (list-ref hs 2) 0))
                                             (hlim-ptr (if (and any-allocs? (not tier1-host-gc?)) (%get-heap-limit-ptr) 0))
                                             (slab-hlim-ptr (if (integer? heap-limit-off) (%ptr-add slab-ptr heap-limit-off) 0))
                                             (slab-r12-ptr (if (integer? final-r12-off) (%ptr-add slab-ptr final-r12-off) 0))
                                             (cap-locs-vec (if (pair? cap-locs) (list->vector cap-locs) #f)))
                                        (if (and (not use-hooks?) (not any-allocs?) (integer? heap-limit-off) hs)
                                            (%raw-store! slab-hlim-ptr 0 heap-end))
                                        (if (or (pair? callees) (pair? gvars) (pair? upcall-cell-map))
                                            (vm-tier1-register-transitive-proto! owner))
                                        (set-car! (%cng-session-misses-box session)
                                                  (+ (car (%cng-session-misses-box session)) 1))
                                        (set-car! (%cng-session-bytes-box session)
                                                  (+ (car (%cng-session-bytes-box session)) code-len))
                                        (if is-osr?
                                            (%cng-cache-insert! session (list '%osr-loop (cdr owner)) compiled)
                                            (if (eq? tier 'opt)
                                                (begin
                                                  (%cng-retire-tier1-slab! session owner compiled)
                                                  (vm-proto-set-tier-level! owner 2))
                                                (begin
                                                  (%cng-cache-insert! session (list '%tier1-proto owner) compiled)
                                                  (vm-proto-set-tier-level! owner 1))))
                                        (cond
                                          (use-hooks?
                                           (lambda (stack arg-base argc)
                                             (if (or (< argc 0) (> argc 8))
                                                 (error "proteus: tier1 argc out of bounds (CWE-787)" argc))
                                             (let copy ((i 0))
                                               (if (< i argc)
                                                   (begin
                                                     (%raw-store! arg-buf-ptr (* i 8) (vector-ref stack (+ arg-base i)))
                                                     (copy (+ i 1)))))
                                             (%cng-exec-native-slab! session compiled)))
                                          (cap-locs-vec
                                           (if tier1-host-gc?
                                               (vector entry-ptr 0 arg-buf-ptr 'host-gc slab-r12-ptr cap-locs-vec)
                                               (if any-allocs?
                                                   (vector entry-ptr hlim-ptr arg-buf-ptr slab-hlim-ptr slab-r12-ptr cap-locs-vec)
                                                   (vector entry-ptr heap-cur arg-buf-ptr #f #f cap-locs-vec))))
                                          (tier1-host-gc?
                                           (vector entry-ptr 0 arg-buf-ptr 'host-gc slab-r12-ptr))
                                          (any-allocs?
                                           (vector entry-ptr hlim-ptr arg-buf-ptr slab-hlim-ptr slab-r12-ptr))
                                          (else
                                           (vector entry-ptr heap-cur arg-buf-ptr #f #f)))))))))))))))))))

(define (%cng-promote-vm-proto-with-tier! session proto glob-env tier is-tier2?)
  (let* ((record? (and (not is-tier2?) (car *vm-tier1-track-stats*)))
         (meta (if (vm-proto? proto)
                   (vector-ref proto 10)
                   #f)))
    (cond
      ((not (cng-session? session))
       (if record? (vm-tier1-record-reject! 1))
       'tier1-disabled)
      ((not (and (pair? meta)
                 (pair? (cdr meta))
                 (pair? (cddr meta))))
       (if record? (vm-tier1-record-reject! 0))
       'tier1-disabled)
      (else
       (%cng-compile-tier1-plan! session proto meta glob-env tier is-tier2? record? #f)))))

(define (%cng-promote-vm-osr-loop! session osr-desc glob-env)
  (let ((meta (if (vector? osr-desc) (vector-ref osr-desc 6) #f)))
    (if (or (not (cng-session? session))
            (not (and (pair? meta) (pair? (cdr meta)) (pair? (cddr meta)))))
        #f
        (let ((res (%cng-compile-tier1-plan! session (cons '%osr-desc osr-desc) meta glob-env (cng-compile-tier) #f #f #t)))
          (if (vector? res) res #f)))))

(define (%cng-promote-vm-proto! session proto glob-env)
  (%cng-promote-vm-proto-with-tier! session proto glob-env (cng-compile-tier) #f))

(define (%cng-promote-vm-proto-tier2! session proto glob-env)
  (let ((promoted (%cng-promote-vm-proto-with-tier! session proto glob-env 'opt #t)))
    (if (or (vector? promoted) (procedure? promoted))
        (begin
          (vm-proto-set-tier1-entry! proto promoted)
          #t)
        #f)))
