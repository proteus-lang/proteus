;;; =======================================================================
;;; Proteus In-Memory Multi-Target Codegen Preview Driver (Issue #1236)
;;; Targets: x86-64 (GNU Intel asm), aarch64 (GNU ARM64 asm), c (ANSI C99),
;;;          scheme (R7RS-small Tier 1), scheme-high (Readable R7RS-small),
;;;          scheme-lib (R7RS-small .sld library)
;;; Modes:   scheme (default, incl. define-export), cogen (mini_rules DSL)
;;; Protocol:
;;;   stdin  : optional "#!target=<x86-64|aarch64|c|scheme|scheme-high|scheme-lib>\n",
;;;            "#!mode=<scheme|cogen|lir>\n", and/or
;;;            "#!gc=<hybrid|c-tu|none>\n"
;;;            followed by source (<= 32 KiB for scheme/cogen; <= 512 KiB for lir)
;;;   stdout : "OK\n<text>\x1f<totalBytes>\x1f<truncatedFlag>" (return 0)
;;;            or "\x1fError: <diagnostic>" on failure (return -1)
;;; Pure in-memory: ZERO host filesystem access, line-sink bounded to 256 KiB.
;;; =======================================================================

(define *wcp-max-input-bytes* 32768)
(define *wcp-max-lir-input-bytes* 524288)
(define *wcp-max-output-bytes* 262144)

(define *wcp-stdlib-macros-cache* (cons #f '()))

(define (%wcp-read-all-forms str)
  (let ((p (open-input-string str)))
    (let loop ((acc '()))
      (let ((form (read p)))
        (if (eof-object? form)
            (reverse acc)
            (loop (cons form acc)))))))

(define (%wcp-get-stdlib-macro-forms)
  (let ((cached (car *wcp-stdlib-macros-cache*)))
    (if cached
        cached
        (let ((forms (%wcp-read-all-forms (%shaker-materialize *proteus-stdlib-macros-src*))))
          (set-car! *wcp-stdlib-macros-cache* forms)
          forms))))

(define (%wcp-read-stdin-bounded max-len)
  (let ((out (open-output-string)))
    (let loop ((count 0))
      (let ((ch (read-char)))
        (if (eof-object? ch)
            (get-output-string out)
            (let ((next (+ count 1)))
              (if (> next max-len)
                  (error "input exceeds 32 KiB limit (CWE-400)" max-len)
                  (begin
                    (write-char ch out)
                    (loop next)))))))))

(define (%wcp-find-newline raw start)
  (let ((len (string-length raw)))
    (let loop ((i start))
      (cond
        ((>= i len) len)
        ((char=? (string-ref raw i) #\newline) i)
        (else (loop (+ i 1)))))))

(define (%wcp-parse-headers raw)
  (let loop ((rest raw) (target 'x86-64) (mode 'scheme) (gc-mode 'hybrid) (dce? #f))
    (cond
      ((string-starts-with? rest "#!target=")
       (let* ((nl (%wcp-find-newline rest 9))
              (val (substring rest 9 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "x86-64")      (loop next 'x86-64 mode gc-mode dce?))
           ((string=? val "aarch64")     (loop next 'aarch64 mode gc-mode dce?))
           ((string=? val "c")           (loop next 'c mode gc-mode dce?))
           ((string=? val "scheme")      (loop next 'scheme mode gc-mode dce?))
           ((string=? val "scheme-high") (loop next 'scheme-high mode gc-mode dce?))
           ((string=? val "scheme-lib")  (loop next 'scheme-lib mode gc-mode dce?))
           (else (error "unsupported target (CWE-20)" val)))))
      ((string-starts-with? rest "#!mode=")
       (let* ((nl (%wcp-find-newline rest 7))
              (val (substring rest 7 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "scheme") (loop next target 'scheme gc-mode dce?))
           ((string=? val "cogen")  (loop next target 'cogen gc-mode dce?))
           ((string=? val "lir")    (loop next target 'lir gc-mode dce?))
           (else (error "unsupported mode (CWE-20)" val)))))
      ((string-starts-with? rest "#!gc=")
       (let* ((nl (%wcp-find-newline rest 5))
              (val (substring rest 5 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "hybrid") (loop next target mode 'hybrid dce?))
           ((string=? val "c-tu")   (loop next target mode 'c-tu dce?))
           ((string=? val "none")   (loop next target mode 'none dce?))
           (else (error "unsupported gc mode (CWE-20)" val)))))
      ((string-starts-with? rest "#!dce=")
       (let* ((nl (%wcp-find-newline rest 6))
              (val (substring rest 6 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "0") (loop next target mode gc-mode #f))
           ((string=? val "1") (loop next target mode gc-mode #t))
           (else (error "unsupported dce mode (CWE-20)" val)))))
      (else
       (vector target mode gc-mode dce? rest)))))

(define (%wcp-slim-compile-to-lir forms)
  (let* ((s1 (desugar-libraries-and-imports forms))
         (s2 (expand-macros-in-forms s1))
         (s3 (rewrite-top-level s2))
         (s4 (desugar-nonfused-all s3))
         (s5 (scope-resolve-all s4))
         (s6 (check-arity-all s5))
         (s6b (cp0-optimize s6))
         (s6c (lvn-all s6b))
         (s7 (anf-all s6c))
         (s7c (contify-all s7))
         (s8 (closure-convert s7c))
         (s9 (generate-lir s8)))
    (lower-managed-dialect s9)))

(define (%wcp-prepare-scheme-lir raw-forms target mod-name cogen?)
  (if (null? raw-forms)
      (error "empty Scheme input"))
  (reset-compiler-context!)
  (let ((scheme-target? (or (eq? target 'scheme)
                            (eq? target 'scheme-high)
                            (eq? target 'scheme-lib))))
    (if (and (not cogen?) scheme-target?)
        (begin
          (set-allow-extern-symbols! #f)
          (set-host-extern-symbol-pred! shaker-scheme-host-sym?))
        (begin
          (set-allow-extern-symbols! #t)
          (set-host-extern-symbol-pred! #f)))
    (set-stdlib-enabled! #f)
    (set-current-target-arch! target)
    (set-c-export-module-name! mod-name)
    (set-c-export-specs! '())
    (if (eq? target 'c)
        (begin
          (disable-c-wasm-mode!)
          (disable-c-hardened-mode!)
          (disable-c-libfuzzer-mode!)
          (disable-c-lib-mode!)
          (set-c-export-header-path! #f)))
    (let* ((extracted (extract-define-export-forms raw-forms))
           (forms (if cogen?
                      extracted
                      (let* ((raw-macros (%wcp-get-stdlib-macro-forms))
                             (macros (stdlib-filter-unshadowed-macros extracted raw-macros))
                             (linked (if scheme-target?
                                         (stdlib-link-reachable-forms-scheme extracted)
                                         extracted)))
                        (if (pair? macros) (append macros linked) linked))))
           (lir (%wcp-slim-compile-to-lir forms)))
      (if (car *compiler-in-error*)
          (error "Scheme compilation failed"))
      lir)))

(define (%wcp-compile-cogen-lir src target)
  (let ((parsed (%cogen-host-parse-guest src)))
    (if (eq? (car parsed) 'err)
        (error (string-append "COGEN-PARSE-ERROR ("
                              (number->string (cadr parsed))
                              ":"
                              (number->string (caddr parsed))
                              "): "
                              (cadddr parsed))))
    (let* ((fields-box (cons '() '()))
           (spec-ast (%cogen-host-specialize (cadr parsed) fields-box 0))
           (residual-expr (%cogen-host-res->scm-val spec-ast))
           (fields (car fields-box))
           (export-src (%cogen-emit-wasm-export-program "playground.rules" fields residual-expr))
           (w-raw (%wcp-read-all-forms export-src)))
      (%wcp-prepare-scheme-lir w-raw target "mini_rules" #t))))

(define (%wcp-prepare-raw-lir src target)
  (reset-compiler-context!)
  (set-allow-extern-symbols! #t)
  (set-stdlib-enabled! #f)
  (set-current-target-arch! target)
  (if (eq? target 'c)
      (begin
        (disable-c-wasm-mode!)
        (disable-c-hardened-mode!)
        (disable-c-libfuzzer-mode!)
        (disable-c-lib-mode!)
        (set-c-export-header-path! #f)))
  (let ((lir (read (open-input-string src))))
    (if (and (pair? lir) (eq? (car lir) '%lir-program))
        lir
        (error "invalid LIR program (CWE-20)"))))

(define (%wcp-emit-target! target lir gc-mode)
  (cond
    ((eq? target 'x86-64)      (emit-x86-64 lir gc-mode))
    ((eq? target 'aarch64)     (emit-aarch64 lir gc-mode))
    ((eq? target 'c)           (emit-c lir gc-mode))
    ((eq? target 'scheme)      (emit-scheme lir gc-mode))
    ((eq? target 'scheme-high) (emit-scheme-high lir gc-mode))
    ((eq? target 'scheme-lib)  (emit-scheme-lib lir gc-mode (list (cons 'lib-name '(proteus preview)))))
    (else (error "unsupported target (CWE-20)" target))))

(define (%wcp-trunc-suffix target)
  (cond
    ((eq? target 'x86-64)
     "\n# ... truncated at 256 KiB for browser preview ...\n")
    ((or (eq? target 'scheme) (eq? target 'scheme-high) (eq? target 'scheme-lib))
     "\n; ... truncated at 256 KiB for browser preview ...\n")
    (else
     "\n// ... truncated at 256 KiB for browser preview ...\n")))

(define (%wcp-capture-emit target thunk)
  (let* ((out (open-output-string))
         (total-cell (cons 0 '()))
         (trunc-cell (cons #f '()))
         (limit *wcp-max-output-bytes*)
         (sink (lambda (line)
                 (let* ((s (if (string? line) line ""))
                        (n (+ (string-length s) 1))
                        (prev (car total-cell))
                        (next (+ prev n)))
                   (set-car! total-cell next)
                   (if (not (car trunc-cell))
                       (if (<= next limit)
                           (begin
                             (write-string s out)
                             (write-char #\newline out))
                           (set-car! trunc-cell #t)))))))
    (set-emit-line-sink! sink)
    (guard (ex (else
                (set-emit-line-sink! #f)
                (raise ex)))
      (thunk))
    (set-emit-line-sink! #f)
    (let ((text (get-output-string out))
          (total (car total-cell))
          (trunc? (car trunc-cell)))
      (if trunc?
          (vector (string-append text (%wcp-trunc-suffix target)) total "1")
          (vector text total "0")))))

(define (%wcp-format-exn ex)
  (cond
    ((string? ex) ex)
    ((error-object? ex)
     (let ((out (open-output-string)))
       (display (error-object-message ex) out)
       (let ((irr (error-object-irritants ex)))
         (if (pair? irr)
             (begin
               (display ":" out)
               (let loop ((xs irr))
                 (if (pair? xs)
                     (begin (display " " out) (write (car xs) out) (loop (cdr xs))))))))
       (get-output-string out)))
    (else
     (let ((out (open-output-string)))
       (write ex out)
       (get-output-string out)))))

(define (wcp-main)
  (let ((sep (integer->char 31)))
    (guard (ex (else
                (set-emit-line-sink! #f)
                (flush-output-port)
                (write-char sep)
                (write-string "Error: ")
                (write-string (%wcp-format-exn ex))
                (flush-output-port)
                -1))
      (let* ((raw (%wcp-read-stdin-bounded *wcp-max-lir-input-bytes*))
             (hdr (%wcp-parse-headers raw))
             (target (vector-ref hdr 0))
             (mode (vector-ref hdr 1))
             (gc-mode (vector-ref hdr 2))
             (dce? (vector-ref hdr 3))
             (src (vector-ref hdr 4))
             (_ (if (and (not (eq? mode 'lir)) (> (string-length src) *wcp-max-input-bytes*))
                    (error "input exceeds 32 KiB limit (CWE-400)" *wcp-max-input-bytes*)))
             (lir (cond
                    ((eq? mode 'lir) (%wcp-prepare-raw-lir src target))
                    ((eq? mode 'cogen) (%wcp-compile-cogen-lir src target))
                    (else (%wcp-prepare-scheme-lir (%wcp-read-all-forms src) target "user_mod" #f))))
             (eff-lir (if dce?
                          (lir-dce-program lir
                                           (list (cons 'c-tu? (eq? gc-mode 'c-tu))
                                                 (cons 'extra-roots (map car* (c-export-specs)))))
                          lir))
             (cap (%wcp-capture-emit target
                    (lambda ()
                      (if dce?
                          (begin
                            (set-backend-dce-output! #t)
                            (guard (ex (else (set-backend-dce-output! #f) (raise ex)))
                              (%wcp-emit-target! target eff-lir gc-mode))
                            (set-backend-dce-output! #f))
                          (%wcp-emit-target! target eff-lir gc-mode))))))
        (flush-output-port)
        (write-string "OK\n")
        (write-string (vector-ref cap 0))
        (write-char sep)
        (write-string (number->string (vector-ref cap 1)))
        (write-char sep)
        (write-string (vector-ref cap 2))
        (flush-output-port)
        0))))

(wcp-main)
