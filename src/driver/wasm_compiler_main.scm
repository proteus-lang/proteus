;;; =======================================================================
;;; Proteus In-Memory Wasm32 Compiler Browser Protocol Adapter (Issue #1199)
;;; Profile: PROTEUS_LIB_PROFILE=wasm-compiler (zero-toolchain native Wasm32)
;;; Protocol:
;;;   stdin  : optional "#!mode=<scheme|cogen>\n" and/or "#!dce=<0|1>\n"
;;;            followed by source (<= 32 KiB)
;;;   stdout : "OK\n<wasmBase64>\x1f<wat>\x1f<lir>\x1f<residual>\x1f<fields>" (return 0)
;;;            or "\x1fError: <diagnostic>" on failure (return -1)
;;; Delegates all compilation/linking to src/backends/wasm/170d_wasm_pipeline.scm.
;;; Pure in-memory: ZERO host filesystem access.
;;; =======================================================================

(define *wc-max-input-bytes* 32768)
(define *wc-max-wat-bytes* 262144)
(define *wc-max-lir-bytes* 65536)

(define *wc-b64-alphabet*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

(define *wc-b64-dec-table*
  (let ((tbl (make-vector 256 -1)))
    (let loop ((i 0))
      (if (< i 64)
          (begin
            (vector-set! tbl (char->integer (string-ref *wc-b64-alphabet* i)) i)
            (loop (+ i 1)))
          tbl))))

(define *wc-stdlib-obj-cache* (cons #f '()))
(define *wc-stdlib-macros-cache* (cons #f '()))

(define (%wc-b64-vec->bv src)
  (let* ((chunks (if (vector? src) src (vector src)))
         (n-chunks (vector-length chunks))
         (tbl *wc-b64-dec-table*)
         (total-chars (let cloop ((ci 0) (acc 0))
                        (if (>= ci n-chunks) acc (cloop (+ ci 1) (+ acc (string-length (vector-ref chunks ci)))))))
         (pad-info (let ploop ((ci (- n-chunks 1)) (seen 0) (pad 0))
                     (if (or (< ci 0) (>= seen 2))
                         pad
                         (let* ((s (vector-ref chunks ci)) (sl (string-length s)))
                           (let sloop ((j (- sl 1)) (sn seen) (pd pad))
                             (if (or (< j 0) (>= sn 2))
                                 (ploop (- ci 1) sn pd)
                                 (sloop (- j 1) (+ sn 1) (if (char=? (string-ref s j) #\=) (+ pd 1) pd))))))))
         (out-len (- (* (quotient total-chars 4) 3) pad-info))
         (out (make-bytevector out-len 0)))
    (let cloop ((ci 0) (pos 0))
      (if (< ci n-chunks)
          (let* ((s (vector-ref chunks ci))
                 (sl (string-length s))
                 (fast-end (if (= ci (- n-chunks 1)) (- sl 4) sl)))
            (let sloop ((j 0) (p pos))
              (if (< j fast-end)
                  (let ((q0 (vector-ref tbl (char->integer (string-ref s j))))
                        (q1 (vector-ref tbl (char->integer (string-ref s (+ j 1)))))
                        (q2 (vector-ref tbl (char->integer (string-ref s (+ j 2)))))
                        (q3 (vector-ref tbl (char->integer (string-ref s (+ j 3))))))
                    (bytevector-u8-set! out p (+ (* q0 4) (quotient q1 16)))
                    (bytevector-u8-set! out (+ p 1) (+ (* (modulo q1 16) 16) (quotient q2 4)))
                    (bytevector-u8-set! out (+ p 2) (+ (* (modulo q2 4) 64) q3))
                    (sloop (+ j 4) (+ p 3)))
                  (let tloop ((jj j) (pp p))
                    (if (< jj sl)
                        (let ((q0 (vector-ref tbl (char->integer (string-ref s jj))))
                              (q1 (vector-ref tbl (char->integer (string-ref s (+ jj 1)))))
                              (q2 (vector-ref tbl (char->integer (string-ref s (+ jj 2)))))
                              (q3 (vector-ref tbl (char->integer (string-ref s (+ jj 3))))))
                          (bytevector-u8-set! out pp (+ (* q0 4) (quotient q1 16)))
                          (if (>= q2 0)
                              (begin
                                (bytevector-u8-set! out (+ pp 1) (+ (* (modulo q1 16) 16) (quotient q2 4)))
                                (if (>= q3 0)
                                    (begin (bytevector-u8-set! out (+ pp 2) (+ (* (modulo q2 4) 64) q3)) (tloop (+ jj 4) (+ pp 3)))
                                    (tloop (+ jj 4) (+ pp 2))))
                              (tloop (+ jj 4) (+ pp 1))))
                        (cloop (+ ci 1) pp))))))))
    out))

(define (%wc-bv->base64 bv)
  (let* ((n (bytevector-length bv))
         (groups (quotient (+ n 2) 3))
         (out-len (* groups 4))
         (out (make-string out-len)))
    (let loop ((i 0) (j 0))
      (if (>= i n)
          out
          (let* ((b0 (bytevector-u8-ref bv i))
                 (has1? (< (+ i 1) n))
                 (has2? (< (+ i 2) n))
                 (b1 (if has1? (bytevector-u8-ref bv (+ i 1)) 0))
                 (b2 (if has2? (bytevector-u8-ref bv (+ i 2)) 0))
                 (c0 (quotient b0 4))
                 (c1 (+ (* (modulo b0 4) 16) (quotient b1 16)))
                 (c2 (+ (* (modulo b1 16) 4) (quotient b2 64)))
                 (c3 (modulo b2 64)))
            (string-set! out j (string-ref *wc-b64-alphabet* c0))
            (string-set! out (+ j 1) (string-ref *wc-b64-alphabet* c1))
            (string-set! out (+ j 2) (if has1? (string-ref *wc-b64-alphabet* c2) #\=))
            (string-set! out (+ j 3) (if has2? (string-ref *wc-b64-alphabet* c3) #\=))
            (loop (+ i 3) (+ j 4)))))))

(define (%wc-get-stdlib-obj-bv)
  (let ((cached (car *wc-stdlib-obj-cache*)))
    (if cached
        cached
        (let ((bv (%wc-b64-vec->bv *proteus-stdlib-wasm-obj-b64*)))
          (set-car! *wc-stdlib-obj-cache* bv)
          bv))))

(define (%wc-get-stdlib-macro-forms)
  (let ((cached (car *wc-stdlib-macros-cache*)))
    (if cached
        cached
        (let ((forms (wasm-pipeline-read-all-forms (%shaker-materialize *proteus-stdlib-macros-src*))))
          (set-car! *wc-stdlib-macros-cache* forms)
          forms))))

(define (%wc-read-stdin-bounded max-len)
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

(define (%wc-find-newline raw start)
  (let ((len (string-length raw)))
    (let loop ((i start))
      (cond
        ((>= i len) len)
        ((char=? (string-ref raw i) #\newline) i)
        (else (loop (+ i 1)))))))

(define (%wc-parse-headers raw)
  (let loop ((rest raw) (mode 'scheme) (dce? #f))
    (cond
      ((string-starts-with? rest "#!mode=")
       (let* ((nl (%wc-find-newline rest 7))
              (val (substring rest 7 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "scheme") (loop next 'scheme dce?))
           ((string=? val "cogen")  (loop next 'cogen dce?))
           (else (error "unsupported compile mode (CWE-20)" val)))))
      ((string-starts-with? rest "#!dce=")
       (let* ((nl (%wc-find-newline rest 6))
              (val (substring rest 6 nl))
              (next (if (< nl (string-length rest))
                        (substring rest (+ nl 1) (string-length rest))
                        "")))
         (cond
           ((string=? val "0") (loop next mode #f))
           ((string=? val "1") (loop next mode #t))
           (else (error "unsupported dce mode (CWE-20)" val)))))
      (else
       (vector mode dce? rest)))))

(define (%wc-truncate str max-len suffix)
  (if (<= (string-length str) max-len)
      str
      (let* ((suf-len (string-length suffix))
             (cap (if (> max-len suf-len) (- max-len suf-len) 0))
             (cut (let find-nl ((i cap))
                    (cond
                      ((<= i 0) cap)
                      ((char=? (string-ref str i) #\newline) i)
                      (else (find-nl (- i 1)))))))
        (string-append (substring str 0 cut) suffix))))

(define (%wc-port-over-limit? out max-bytes)
  (and (pair? out) (eq? (car out) '%string-output-port) (>= (car (caddr out)) max-bytes)))

(define (%wc-write-bounded! x out max-bytes)
  (if (not (%wc-port-over-limit? out max-bytes))
      (cond
        ((pair? x)
         (write-char #\( out)
         (%wc-write-bounded! (car x) out max-bytes)
         (let loop ((cur (cdr x)))
           (if (%wc-port-over-limit? out max-bytes)
               (write-string " ..." out)
               (cond
                 ((null? cur) #t)
                 ((pair? cur) (write-char #\space out) (%wc-write-bounded! (car cur) out max-bytes) (loop (cdr cur)))
                 (else (write-string " . " out) (%wc-write-bounded! cur out max-bytes)))))
         (write-char #\) out))
        ((vector? x)
         (let ((n (vector-length x)))
           (write-string "#(" out)
           (let loop ((i 0))
             (if (< i n)
                 (if (%wc-port-over-limit? out max-bytes)
                     (write-string " ..." out)
                     (begin
                       (if (> i 0) (write-char #\space out))
                       (%wc-write-bounded! (vector-ref x i) out max-bytes)
                       (loop (+ i 1))))))
           (write-char #\) out)))
        (else (write x out)))))

(define (%wc-lir->string lir)
  (let ((out (open-output-string)))
    (%wc-write-bounded! lir out *wc-max-lir-bytes*)
    (%wc-truncate (get-output-string out)
                  *wc-max-lir-bytes*
                  "\n;; ... truncated at 64 KiB for browser preview ...\n")))

(define (%wc-wat-preview bv)
  (%wc-truncate (wasm32-bv->wat-string-bounded bv *wc-max-wat-bytes*)
                *wc-max-wat-bytes*
                "\n  ;; ... truncated at 256 KiB for browser preview ...\n)\n"))

(define (%wc-format-exn ex)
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

(define (%wc-join-fields fields)
  (let loop ((fs fields) (acc ""))
    (if (null? fs)
        acc
        (let* ((x (car fs))
               (s (if (symbol? x) (symbol->raw-name x) (if (string? x) x ""))))
          (loop (cdr fs) (if (string=? acc "") s (string-append acc " " s)))))))

(define (%wc-emit-success! bv lir residual fields-str)
  (let ((sep (integer->char 31)))
    (flush-output-port)
    (write-string "OK\n")
    (write-string (%wc-bv->base64 bv))
    (write-char sep)
    (write-string (%wc-wat-preview bv))
    (write-char sep)
    (write-string (%wc-lir->string lir))
    (write-char sep)
    (write-string residual)
    (write-char sep)
    (write-string fields-str)
    (flush-output-port)
    0))

(define (%wc-slim-lir forms)
  (wasm-pipeline-slim-compile-to-lir forms desugar-nonfused-all))

(define (%wc-unwrap-import-lib spec)
  (if (and (pair? spec)
           (memq (car spec) '(only except prefix rename))
           (pair? (cdr spec)))
      (%wc-unwrap-import-lib (cadr spec))
      spec))

(define (%wc-bundled-aot-lib? lib)
  (and (pair? lib)
       (pair? (cdr lib))
       (null? (cddr lib))
       (or (and (eq? (car lib) 'scheme)
                (memq (cadr lib) '(base write read char cxr inexact complex lazy
                                   case-lambda file process-context time r5rs
                                   list bitwise bytevector)))
           (and (eq? (car lib) 'srfi)
                (memv (cadr lib) '(1 8 9 26 88 89 145 151))))))

(define (%wc-collect-defined-libs forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        acc
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'begin))
             (loop (append (cdr f) (cdr fs)) acc))
            ((and (pair? f) (eq? (car f) 'define-library) (pair? (cdr f)))
             (loop (cdr fs) (cons (cadr f) acc)))
            (else
             (loop (cdr fs) acc)))))))

(define (%wc-check-import-specs! specs defined-libs)
  (let iloop ((ss specs))
    (if (pair? ss)
        (let ((lib (%wc-unwrap-import-lib (car ss))))
          (if (and (not (%wc-bundled-aot-lib? lib))
                   (not (member lib defined-libs)))
              (error "Wasm32 AOT does not bundle VM-only library; run in Playground VM mode (proteus-vm.wasm)" lib)
              (iloop (cdr ss)))))))

(define (%wc-check-vm-only-imports! forms)
  (let ((defined-libs (%wc-collect-defined-libs forms)))
    (let loop ((fs forms))
      (if (pair? fs)
          (let ((f (car fs)))
            (cond
              ((and (pair? f) (eq? (car f) 'begin))
               (loop (append (cdr f) (cdr fs))))
              ((and (pair? f) (eq? (car f) 'import))
               (%wc-check-import-specs! (cdr f) defined-libs)
               (loop (cdr fs)))
              ((and (pair? f) (eq? (car f) 'define-library) (pair? (cdr f)) (pair? (cddr f)))
               (let dloop ((ds (cddr f)))
                 (if (pair? ds)
                     (let ((d (car ds)))
                       (if (and (pair? d) (eq? (car d) 'import))
                           (%wc-check-import-specs! (cdr d) defined-libs))
                       (dloop (cdr ds)))))
               (loop (cdr fs)))
              (else
               (loop (cdr fs)))))))))

(define (%wc-compile-scheme! src dce?)
  (let ((forms (wasm-pipeline-read-all-forms src)))
    (%wc-check-vm-only-imports! forms)
    (let ((res (wasm-pipeline-compile-scheme-forms
                forms
                %wc-slim-lir
                (list (cons 'module-name "user_mod")
                      (cons 'host-mode 'wasm-js)
                      (cons 'gc-mode 'hybrid)
                      (cons 'stdlib-mode 'obj)
                      (cons 'macros-thunk %wc-get-stdlib-macro-forms)
                      (cons 'stdlib-obj-thunk %wc-get-stdlib-obj-bv)
                      (cons 'auto-export-standalone? #t)
                      (cons 'dce? dce?)))))
      (%wc-emit-success! (vector-ref res 0) (vector-ref res 1) "" ""))))

(define (%wc-compile-cogen! src dce?)
  (let ((res (wasm-pipeline-compile-cogen-source-opts
              "playground.rules" src "mini_rules" 'wasm-js %wc-slim-lir
              (list (cons 'dce? dce?)))))
    (%wc-emit-success! (vector-ref res 0)
                       (vector-ref res 1)
                       (vector-ref res 2)
                       (%wc-join-fields (vector-ref res 3)))))

(define (wc-main)
  (let ((sep (integer->char 31)))
    (guard (ex (else
                (flush-output-port)
                (write-char sep)
                (write-string "Error: ")
                (write-string (%wc-format-exn ex))
                (flush-output-port)
                -1))
      (let* ((raw (%wc-read-stdin-bounded *wc-max-input-bytes*))
             (hdr (%wc-parse-headers raw))
             (mode (vector-ref hdr 0))
             (dce? (vector-ref hdr 1))
             (src (vector-ref hdr 2)))
        (if (eq? mode 'cogen)
            (%wc-compile-cogen! src dce?)
            (%wc-compile-scheme! src dce?))))))

(wc-main)
