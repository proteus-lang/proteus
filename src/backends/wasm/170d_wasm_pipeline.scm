;;; =======================================================================
;;; Proteus Backend: Unified In-Memory Wasm32 Compile Pipeline (SSOT)
;;; Path: src/backends/wasm/170d_wasm_pipeline.scm
;;; Conforms to DSN-33-14, DSN-33-25 & Issue #1199
;;;
;;; Single source of truth for Scheme & Direct Cogen -> LIR -> Wasm32
;;; orchestration shared by CLI (src/driver/driver.scm), Direct Cogen
;;; (src/workbench/cogen.scm), and Browser Playground
;;; (src/driver/wasm_compiler_main.scm).
;;;
;;; Security & Architectural Contracts:
;;;   - Pure in-memory: zero host filesystem calls (stdlib/macros injected via thunks).
;;;   - CWE-20: strict whitelists for host-mode, gc-mode, and stdlib-mode options.
;;;   - CWE-125/787: bounded Section 2 scanning in wasm-obj-needs-extern-tu?.
;;;   - Self-hosting subset: 2-arg +/*, no first-class car/cdr, zero Gauche deps.
;;; =======================================================================

(define (%wp-opt-get opts key default-val)
  (let ((hit (assq key opts)))
    (if hit (cdr hit) default-val)))

(define (%wp-validate-host-mode! mode)
  (if (or (eq? mode 'wasm-js) (eq? mode 'standalone))
      mode
      (error "wasm-pipeline: invalid host-mode (CWE-20)" mode)))

(define (%wp-validate-gc-mode! mode)
  (if (memq mode '(hybrid none all stress copy mark gc))
      mode
      (error "wasm-pipeline: invalid gc-mode (CWE-20)" mode)))

(define (%wp-validate-stdlib-mode! mode)
  (if (or (eq? mode 'obj) (eq? mode 'source) (eq? mode 'none))
      mode
      (error "wasm-pipeline: invalid stdlib-mode (CWE-20)" mode)))

(define (%wp-read-uleb128-bounded bv pos limit)
  (let loop ((i pos) (result 0) (mult 1) (shift-cnt 0))
    (if (or (>= i limit) (>= shift-cnt 5))
        (error "wasm-pipeline: malformed or truncated LEB128 (CWE-125)" pos)
        (let* ((b (bytevector-u8-ref bv i))
               (low (modulo b 128))
               (next-res (+ result (* low mult))))
          (if (< b 128)
              (cons next-res (+ i 1))
              (loop (+ i 1) next-res (* mult 128) (+ shift-cnt 1)))))))

(define (%wp-skip-limits-bounded bv pos limit)
  (if (>= pos limit)
      (error "wasm-pipeline: truncated limits header (CWE-125)" pos))
  (let* ((flags (bytevector-u8-ref bv pos))
         (r1 (%wp-read-uleb128-bounded bv (+ pos 1) limit))
         (p1 (cdr r1)))
    (if (= (modulo flags 2) 1)
        (cdr (%wp-read-uleb128-bounded bv p1 limit))
        p1)))

;;; -----------------------------------------------------------------------
;;; 1. In-Memory Reader & Extern-TU Import Inspection
;;; -----------------------------------------------------------------------

(define (wasm-pipeline-read-all-forms str)
  (let ((p (open-input-string str)))
    (let loop ((acc '()))
      (let ((form (read p)))
        (if (eof-object? form)
            (reverse acc)
            (loop (cons form acc)))))))

(define (wasm-obj-needs-extern-tu? obj-bv)
  (let ((total (bytevector-length obj-bv)))
    (if (< total 8)
        (error "wasm-pipeline: truncated Wasm object header (CWE-125)" total))
    (let loop ((pos 8))
      (if (>= pos total)
          #f
          (let* ((sid (bytevector-u8-ref obj-bv pos))
                 (lr (%wp-read-uleb128-bounded obj-bv (+ pos 1) total))
                 (slen (car lr))
                 (sstart (cdr lr))
                 (send (+ sstart slen)))
            (if (> send total)
                (error "wasm-pipeline: section exceeds object bounds (CWE-125)" send))
            (if (= sid 2)
                (let* ((cr (%wp-read-uleb128-bounded obj-bv sstart send))
                       (cnt (car cr)))
                  (let iloop ((i 0) (p (cdr cr)))
                    (if (>= i cnt)
                        #f
                        (let* ((mr (%wp-read-uleb128-bounded obj-bv p send))
                               (mlen (car mr))
                               (p1 (+ (cdr mr) mlen)))
                          (if (> p1 send)
                              (error "wasm-pipeline: import module name out of bounds (CWE-125)" p1))
                          (let* ((fr (%wp-read-uleb128-bounded obj-bv p1 send))
                                 (flen (car fr))
                                 (fstart (cdr fr))
                                 (p2 (+ fstart flen)))
                            (if (>= p2 send)
                                (error "wasm-pipeline: import field entry out of bounds (CWE-125)" p2))
                            (let* ((fname (%wasm-bv->string obj-bv fstart flen))
                                   (kind (bytevector-u8-ref obj-bv p2))
                                   (p3 (+ p2 1))
                                   (rt-only?
                                    (or (string-starts-with? fname "__proteus_rt_")
                                        (string-starts-with? fname "__proteus_slow_")
                                        (string=? fname "proteus_fn_gc_reclaim_if_over_excl"))))
                              (if (not rt-only?)
                                  #t
                                  (cond
                                    ((= kind 0)
                                     (iloop (+ i 1) (cdr (%wp-read-uleb128-bounded obj-bv p3 send))))
                                    ((= kind 1)
                                     (if (>= p3 send)
                                         (error "wasm-pipeline: truncated table import (CWE-125)" p3))
                                     (iloop (+ i 1) (%wp-skip-limits-bounded obj-bv (+ p3 1) send)))
                                    ((= kind 2)
                                     (iloop (+ i 1) (%wp-skip-limits-bounded obj-bv p3 send)))
                                    ((= kind 3)
                                     (if (> (+ p3 2) send)
                                         (error "wasm-pipeline: truncated global import (CWE-125)" p3))
                                     (iloop (+ i 1) (+ p3 2)))
                                    (else
                                     (error "wasm-pipeline: unsupported import kind (CWE-20)" kind))))))))))
                (loop send)))))))

;;; -----------------------------------------------------------------------
;;; 2. Scheme Form Preparation & Wasm32 Binary Emission
;;; -----------------------------------------------------------------------

;; Returns #(forms extracted has-exports? needs-numeric-tower?)
(define (wasm-pipeline-prepare-scheme-forms raw-forms opts)
  (let* ((host-mode (%wp-validate-host-mode! (%wp-opt-get opts 'host-mode 'wasm-js)))
         (stdlib-mode (%wp-validate-stdlib-mode! (%wp-opt-get opts 'stdlib-mode 'none)))
         (mod-name (%wp-opt-get opts 'module-name "proteus_mod"))
         (module-mode? (%wp-opt-get opts 'module-mode? #f))
         (wasm-obj? (%wp-opt-get opts 'wasm-obj? #f))
         (macros-thunk (%wp-opt-get opts 'macros-thunk #f)))
    (set-c-export-module-name! mod-name)
    (if module-mode?
        (begin
          (set-module-mode! #t)
          (set-wasm-per-global-inits! #t)))
    (let* ((extracted (extract-define-export-forms raw-forms))
           (has-exports? (pair? (c-export-specs)))
           (use-stdlib? (and (eq? host-mode 'wasm-js)
                             (not wasm-obj?)
                             (not has-exports?)
                             (not (eq? stdlib-mode 'none))))
           (needs-num? (if use-stdlib? (forms-need-numeric-tower? extracted) #f))
           (forms (cond
                    ((not use-stdlib?) extracted)
                    ((eq? stdlib-mode 'obj)
                     (set-allow-extern-symbols! #t)
                     (let* ((raw-macros (if macros-thunk (macros-thunk) '()))
                            (macros (stdlib-filter-unshadowed-macros extracted raw-macros)))
                       (if (pair? macros) (append macros extracted) extracted)))
                    (else
                     (stdlib-link-reachable-forms extracted)))))
      (vector forms extracted has-exports? needs-num?))))

(define (wasm-pipeline-emit-scheme-bv lir prep opts)
  (let* ((host-mode (%wp-validate-host-mode! (%wp-opt-get opts 'host-mode 'wasm-js)))
         (gc-mode (%wp-validate-gc-mode! (%wp-opt-get opts 'gc-mode 'hybrid)))
         (stdlib-mode (%wp-validate-stdlib-mode! (%wp-opt-get opts 'stdlib-mode 'none)))
         (module-mode? (%wp-opt-get opts 'module-mode? #f))
         (wasm-obj? (%wp-opt-get opts 'wasm-obj? #f))
         (stdlib-obj-thunk (%wp-opt-get opts 'stdlib-obj-thunk #f))
         (has-exports? (if prep (vector-ref prep 2) (pair? (c-export-specs))))
         (needs-num? (if prep (vector-ref prep 3) #f)))
    (cond
      (wasm-obj?
       (build-wasm32-obj-bv-opts
        lir
        (list (cons 'weak-defs? module-mode?)
              (cons 'module? module-mode?)
              (cons 'host-mode host-mode)
              (cons 'gc-mode gc-mode))))
      ((and (eq? stdlib-mode 'obj) (eq? host-mode 'wasm-js) (not has-exports?))
       (let* ((user-obj-bv (build-wasm32-obj-bv-opts
                            lir
                            (list (cons 'weak-defs? #f)
                                  (cons 'module? #f)
                                  (cons 'host-mode host-mode)
                                  (cons 'gc-mode gc-mode)
                                  (cons 'needs-numeric-tower? needs-num?))))
              (need-std? (or needs-num? (wasm-obj-needs-extern-tu? user-obj-bv))))
         (if (and (backend-dce-output?) (not need-std?))
             (build-wasm32-module-bv-opts lir gc-mode host-mode)
             (let ((obj-list (if need-std?
                                 (if stdlib-obj-thunk
                                     (list user-obj-bv (stdlib-obj-thunk))
                                     (error "wasm-pipeline: stdlib-obj-thunk required for extern symbols"))
                                 (list user-obj-bv))))
               (wasm-link-objects-bv
                obj-list
                (list (cons 'host-mode host-mode)
                      (cons 'gc-mode gc-mode)))))))
      (else
       (build-wasm32-module-bv-opts lir gc-mode host-mode)))))

;;; -----------------------------------------------------------------------
;;; 3. Unified Slim & Full Entrypoints (Scheme & Direct Cogen)
;;; -----------------------------------------------------------------------

;; Accepts desugar-fn hook (e.g. desugar-nonfused-all from 029b_desugar_boxing.scm).
(define (wasm-pipeline-slim-compile-to-lir forms desugar-fn)
  (let* ((s1 (desugar-libraries-and-imports forms))
         (s2 (expand-macros-in-forms s1))
         (s3 (rewrite-top-level s2))
         (s4 (desugar-fn s3))
         (s4b (wasm-cps-transform-if-needed s4))
         (s5 (scope-resolve-all s4b))
         (s6 (check-arity-all s5))
         (s6b (cp0-optimize s6))
         (s6c (lvn-all s6b))
         (s7 (anf-all s6c))
         (s7c (contify-all s7))
         (s8 (closure-convert s7c))
         (s9 (generate-lir s8)))
    (lower-managed-dialect s9)))

;; Returns #(bv lir has-exports? eff-host-mode)
(define (wasm-pipeline-compile-scheme-forms raw-forms compile-to-lir-fn opts)
  (if (null? raw-forms)
      (error "empty Scheme input"))
  (let* ((host-mode (%wp-validate-host-mode! (%wp-opt-get opts 'host-mode 'wasm-js)))
         (gc-mode (%wp-validate-gc-mode! (%wp-opt-get opts 'gc-mode 'hybrid)))
         (stdlib-mode (%wp-validate-stdlib-mode! (%wp-opt-get opts 'stdlib-mode 'none)))
         (mod-name (%wp-opt-get opts 'module-name "user_mod"))
         (auto-export-standalone? (%wp-opt-get opts 'auto-export-standalone? #t))
         (dce? (%wp-opt-get opts 'dce? #f)))
    (reset-compiler-context!)
    (set-allow-extern-symbols! #f)
    (set-stdlib-enabled! #f)
    (set-current-target-arch! 'wasm)
    (set-c-export-module-name! mod-name)
    (set-c-export-specs! '())
    (let* ((prep (wasm-pipeline-prepare-scheme-forms raw-forms opts))
           (forms (vector-ref prep 0))
           (has-exports? (vector-ref prep 2))
           (lir (compile-to-lir-fn forms)))
      (if (car *compiler-in-error*)
          (error "Scheme compilation failed"))
      (let* ((eff-lir (if dce?
                          (lir-dce-program lir
                                           (list (cons 'c-tu? #f)
                                                 (cons 'extra-roots (map car* (c-export-specs)))))
                          lir))
             (eff-host-mode (if (and has-exports? auto-export-standalone?) 'standalone host-mode))
             (eff-gc-mode (if (and has-exports? auto-export-standalone?) 'none gc-mode))
             (eff-opts (list (cons 'host-mode eff-host-mode)
                             (cons 'gc-mode eff-gc-mode)
                             (cons 'stdlib-mode stdlib-mode)
                             (cons 'module-mode? (%wp-opt-get opts 'module-mode? #f))
                             (cons 'wasm-obj? (%wp-opt-get opts 'wasm-obj? #f))
                             (cons 'stdlib-obj-thunk (%wp-opt-get opts 'stdlib-obj-thunk #f))))
             (bv (if dce?
                     (let ((prev (backend-dce-output?)))
                       (set-backend-dce-output! #t)
                       (let ((out (guard (ex (else
                                              (set-backend-dce-output! prev)
                                              (raise ex)))
                                    (wasm-pipeline-emit-scheme-bv eff-lir prep eff-opts))))
                         (set-backend-dce-output! prev)
                         out))
                     (wasm-pipeline-emit-scheme-bv eff-lir prep eff-opts))))
        (vector bv eff-lir has-exports? eff-host-mode)))))

;; Returns (list 'err line col msg) | (list 'ok fields residual-src wasm-src)
(define (wasm-pipeline-specialize-guest-source src-label guest-src)
  (let ((parsed (%cogen-host-parse-guest guest-src)))
    (if (eq? (car parsed) 'err)
        parsed
        (let* ((fields-box (cons '() '()))
               (spec-ast (%cogen-host-specialize (cadr parsed) fields-box 0))
               (residual-expr (%cogen-host-res->scm-val spec-ast))
               (fields (car fields-box))
               (residual-src (%cogen-emit-specialized-program src-label fields residual-expr))
               (wasm-src (%cogen-emit-wasm-export-program src-label fields residual-expr)))
          (list 'ok fields residual-src wasm-src)))))

;; Returns #(bv lir residual-src fields)
(define (wasm-pipeline-compile-cogen-source-opts src-label guest-src mod-name host-mode compile-to-lir-fn opts)
  (let ((eff-host (%wp-validate-host-mode! host-mode))
        (dce? (%wp-opt-get opts 'dce? #f))
        (spec (wasm-pipeline-specialize-guest-source src-label guest-src)))
    (if (eq? (car spec) 'err)
        (error (string-append "COGEN-PARSE-ERROR ("
                              (number->string (cadr spec))
                              ":"
                              (number->string (caddr spec))
                              "): "
                              (cadddr spec))))
    (let* ((fields (cadr spec))
           (residual-src (caddr spec))
           (wasm-src (cadddr spec))
           (w-raw (wasm-pipeline-read-all-forms wasm-src))
           (res (wasm-pipeline-compile-scheme-forms
                 w-raw
                 compile-to-lir-fn
                 (list (cons 'module-name mod-name)
                       (cons 'host-mode eff-host)
                       (cons 'gc-mode 'none)
                       (cons 'stdlib-mode 'none)
                       (cons 'auto-export-standalone? #f)
                       (cons 'dce? dce?)))))
      (vector (vector-ref res 0) (vector-ref res 1) residual-src fields))))

(define (wasm-pipeline-compile-cogen-source src-label guest-src mod-name host-mode compile-to-lir-fn)
  (wasm-pipeline-compile-cogen-source-opts src-label guest-src mod-name host-mode compile-to-lir-fn '()))
