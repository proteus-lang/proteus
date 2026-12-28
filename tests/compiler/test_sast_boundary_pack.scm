;;; =======================================================================
;;; Proteus Test Suite: Polyglot FFI / Wasm / Network Boundary SAST Pack
;;; Covers Issue #1318 (5 Rules + SARIF 2.1.0 + Real Library Zero-FP Audit)
;;; =======================================================================

(define (%sbr-test-str-contains? hay needle)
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

(define (%sbr-test-has-rule? rule-sym)
  (let loop ((ds (diagnostic-collected-list)))
    (and (pair? ds)
         (or (eq? (diagnostic-code (car ds)) rule-sym)
             (loop (cdr ds))))))

(define (%sbr-test-str->bytes s)
  (let ((len (string-length s)))
    (let loop ((i 0) (acc '()))
      (if (>= i len)
          (reverse acc)
          (loop (+ i 1) (cons (char->integer (string-ref s i)) acc))))))

(define (%sbr-test-make-wasm-bv import-pairs)
  ;; import-pairs: list of (mod-str . field-str) encoded as func imports (kind 0, type 0)
  (let* ((body-bytes
          (if (null? import-pairs)
              '()
              (let loop ((ps import-pairs) (acc '()))
                (if (null? ps)
                    acc
                    (let* ((mb (%sbr-test-str->bytes (caar ps)))
                           (fb (%sbr-test-str->bytes (cdar ps)))
                           (entry (cons (length mb)
                                        (append mb (cons (length fb) (append fb '(0 0)))))))
                      (loop (cdr ps) (append acc entry)))))))
         (sec-bytes
          (if (null? import-pairs)
              '()
              (let ((payload (cons (length import-pairs) body-bytes)))
                (append (list 2 (length payload)) payload))))
         (all (append '(0 97 115 109 1 0 0 0) sec-bytes))
         (bv (make-bytevector (length all) 0)))
    (let vloop ((xs all) (i 0))
      (if (null? xs)
          bv
          (begin
            (bytevector-u8-set! bv i (car xs))
            (vloop (cdr xs) (+ i 1)))))))

(test-begin "Boundary SAST Rule Pack Suite (#1318)")

(sast-rule-engine-reset!)
(sast-enable-boundary-rules!)
(sast-ensure-boundary-rules!)

;; -----------------------------------------------------------------------
;; 1. SAST-FFI-001-SLICE-LEN (bv-slice length validation)
;; -----------------------------------------------------------------------
(reset-diagnostic-state!)
(set-diagnostic-format-mode! 'sarif)
(sast-reset-violations!)
(assert-false "FFI-001 flags unchecked explicit bv-slice call"
              (sast-audit-scheme-expr
               '(define (call-bad bv off len)
                  (%call-foreign '(sysv-abi i32 vm_sum (bv-slice) #f)
                                 (bv-slice bv off len)))))
(assert-true "FFI-001 emits SAST-FFI-001-SLICE-LEN"
             (%sbr-test-has-rule? 'SAST-FFI-001-SLICE-LEN))
(let ((sarif (format-diagnostics-sarif-json)))
  (assert-true "FFI-001 SARIF contains cwe, astPath, and fixHint"
               (and (%sbr-test-str-contains? sarif "\"ruleId\":\"SAST-FFI-001-SLICE-LEN\"")
                    (%sbr-test-str-contains? sarif "CWE-125/CWE-787")
                    (%sbr-test-str-contains? sarif "\"fixHint\":")
                    (%sbr-test-str-contains? sarif "bytevector-length"))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-001 allows bv-slice guarded by bytevector-length"
             (sast-audit-scheme-expr
              '(define (call-ok bv off len)
                 (if (<= (+ off len) (bytevector-length bv))
                     (%call-foreign '(sysv-abi i32 vm_sum (bv-slice) #f)
                                    (bv-slice bv off len))
                     0))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-001 suppressed by genuine :bounds-checked proof seal"
             (sast-audit-scheme-expr
              (list 'define '(call-sealed bv off len)
                    (proof-make-seal
                     '(:bounds-checked)
                     '(%call-foreign '(sysv-abi i32 vm_sum (bv-slice) #f)
                                     (bv-slice bv off len))))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "FFI-001 rejects forged %proof-seal with PROOF-CWE-807"
              (sast-audit-scheme-expr
               '(define (call-forged bv off len)
                  (%proof-seal fake (:bounds-checked)
                    (%call-foreign '(sysv-abi i32 vm_sum (bv-slice) #f)
                                   (bv-slice bv off len))))))
(assert-true "FFI-001 forged seal emits PROOF-CWE-807"
             (%sbr-test-has-rule? 'PROOF-CWE-807))

;; -----------------------------------------------------------------------
;; 2. SAST-FFI-002-GC-RAW-PTR (raw c-ptr live across GC allocation)
;; -----------------------------------------------------------------------
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "FFI-002 flags raw c-ptr held across make-vector before foreign call"
              (sast-audit-scheme-expr
               '(define (bad-ptr)
                  (let* ((p (%call-foreign '(sysv-abi c-ptr get_ptr () #f)))
                         (v (make-vector 8 0)))
                    (%call-foreign '(sysv-abi i32 use_ptr (c-ptr) #f) p)))))
(assert-true "FFI-002 emits SAST-FFI-002-GC-RAW-PTR"
             (%sbr-test-has-rule? 'SAST-FFI-002-GC-RAW-PTR))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-002 allows immediate raw c-ptr use without intervening GC alloc"
             (sast-audit-scheme-expr
              '(define (ok-ptr)
                 (let ((p (%call-foreign '(sysv-abi c-ptr get_ptr () #f))))
                   (%call-foreign '(sysv-abi i32 use_ptr (c-ptr) #f) p)))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-002 allows cb-sync? = #t trampoline call"
             (sast-audit-scheme-expr
              '(define (ok-cb-sync)
                 (let* ((p (%call-foreign '(sysv-abi c-ptr get_ptr () #f)))
                        (v (make-vector 8 0)))
                   (%call-foreign '(sysv-abi i32 use_ptr (c-ptr) #f #t) p)))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-002 suppressed by genuine :gc-safe proof seal"
             (sast-audit-scheme-expr
              (list 'define '(sealed-ptr)
                    (list 'let*
                          '((p (%call-foreign '(sysv-abi c-ptr get_ptr () #f)))
                            (v (make-vector 8 0)))
                          (proof-make-seal
                           '(:gc-safe)
                           '(%call-foreign '(sysv-abi i32 use_ptr (c-ptr) #f) p))))))

;; -----------------------------------------------------------------------
;; 3. SAST-FFI-003-EVAL-SHELL (dynamic eval & shell command injection)
;; -----------------------------------------------------------------------
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "FFI-003 flags dynamic (eval user-expr)"
              (sast-audit-scheme-expr '(eval user-expr)))
(assert-true "FFI-003 emits SAST-FFI-003-EVAL-SHELL for eval"
             (%sbr-test-has-rule? 'SAST-FFI-003-EVAL-SHELL))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "FFI-003 flags (system (string-append \"ls \" arg))"
              (sast-audit-scheme-expr '(system (string-append "ls " arg))))
(assert-true "FFI-003 emits SAST-FFI-003-EVAL-SHELL for system"
             (%sbr-test-has-rule? 'SAST-FFI-003-EVAL-SHELL))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "FFI-003 flags (process-exec (list \"/bin/sh\" \"-c\" cmd))"
              (sast-audit-scheme-expr '(process-exec (list "/bin/sh" "-c" cmd))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-003 allows constant literal (system \"true\")"
             (sast-audit-scheme-expr '(system "true")))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "FFI-003 allows zero-shell (process-exec (list \"gcc\" \"-c\" file))"
             (sast-audit-scheme-expr '(process-exec (list "gcc" "-c" file))))

;; -----------------------------------------------------------------------
;; 4. SAST-WASM-001-IMPORT-LEAK (0-import standalone & wasm-js 4-import)
;; -----------------------------------------------------------------------
(let ((wasm-0 (%sbr-test-make-wasm-bv '()))
      (wasm-1 (%sbr-test-make-wasm-bv '(("env" . "eval_js"))))
      (wasm-js-4 (%sbr-test-make-wasm-bv
                  '(("env" . "proteus_host_write")
                    ("env" . "proteus_host_read")
                    ("env" . "proteus_host_clock_ns")
                    ("env" . "proteus_host_io"))))
      (wasm-js-5 (%sbr-test-make-wasm-bv
                  '(("env" . "proteus_host_write")
                    ("env" . "proteus_host_read")
                    ("env" . "proteus_host_clock_ns")
                    ("env" . "proteus_host_io")
                    ("env" . "eval_js"))))
      (wasm-bad (make-bytevector 4 0)))
  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-true "WASM-001 accepts standalone 0-import binary"
               (sast-audit-wasm-imports wasm-0 'standalone))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "WASM-001 rejects standalone binary with 1 import"
                (sast-audit-wasm-imports wasm-1 'standalone))
  (assert-true "WASM-001 emits SAST-WASM-001-IMPORT-LEAK"
               (%sbr-test-has-rule? 'SAST-WASM-001-IMPORT-LEAK))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-true "WASM-001 accepts wasm-js binary with exact 4 allowlist imports"
               (sast-audit-wasm-imports wasm-js-4 'wasm-js))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "WASM-001 rejects wasm-js binary with unauthorized 5th import"
                (sast-audit-wasm-imports wasm-js-5 'wasm-js))

  (reset-diagnostic-state!)
  (sast-reset-violations!)
  (assert-false "WASM-001 rejects truncated Wasm binary fail-closed"
                (sast-audit-wasm-imports wasm-bad 'standalone)))

;; -----------------------------------------------------------------------
;; 5. SAST-NET-001-UNBOUNDED-READ (unbounded vs bounded read loops)
;; -----------------------------------------------------------------------
(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-false "NET-001 flags unbounded accumulating tcp-recv loop"
              (sast-audit-scheme-expr
               '(define (read-all-bad peer)
                  (let loop ((acc #u8()))
                    (let ((chunk (tcp-recv peer 4096)))
                      (if (= (bytevector-length chunk) 0)
                          acc
                          (loop (bytevector-append acc chunk))))))))
(assert-true "NET-001 emits SAST-NET-001-UNBOUNDED-READ"
             (%sbr-test-has-rule? 'SAST-NET-001-UNBOUNDED-READ))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "NET-001 allows bounded read loop with *http-max-header-bytes*"
             (sast-audit-scheme-expr
              '(define (read-all-ok peer)
                 (let loop ((acc #u8()))
                   (let ((chunk (tcp-recv peer 4096)))
                     (cond
                       ((= (bytevector-length chunk) 0) acc)
                       ((> (bytevector-length acc) *http-max-header-bytes*) 'too-large)
                       (else (loop (bytevector-append acc chunk)))))))))

(reset-diagnostic-state!)
(sast-reset-violations!)
(assert-true "NET-001 allows streaming callback loop without accumulator"
             (sast-audit-scheme-expr
              '(define (stream-ok peer proc)
                 (let loop ()
                   (let ((chunk (socket-recv peer 4096)))
                     (if (> (bytevector-length chunk) 0)
                         (begin (proc chunk) (loop))))))))

;; -----------------------------------------------------------------------
;; 6. Real Boundary Libraries Zero-FP Audit (net, process, polyglot .sld)
;; -----------------------------------------------------------------------
(let ((real-files
       '("lib/proteus/net/tcp.sld"
         "lib/proteus/net/tcp_impl.scm"
         "lib/proteus/net/http.sld"
         "lib/proteus/net/http_impl.scm"
         "lib/proteus/process.sld"
         "lib/core/process.scm"
         "examples/polyglot/proteus/example/vec_math.sld")))
  (for-each
   (lambda (f)
     (if (file-exists? f)
         (begin
           (reset-diagnostic-state!)
           (sast-reset-violations!)
           (sast-audit-scheme-file f)
           ;; Only assert 0 violations from the 5 #1318 boundary rules
           (let ((b-hits (let loop ((ds (diagnostic-collected-list)) (cnt 0))
                           (if (null? ds)
                               cnt
                               (let ((c (diagnostic-code (car ds))))
                                 (loop (cdr ds)
                                       (if (memq c '(SAST-FFI-001-SLICE-LEN
                                                     SAST-FFI-002-GC-RAW-PTR
                                                     SAST-FFI-003-EVAL-SHELL
                                                     SAST-WASM-001-IMPORT-LEAK
                                                     SAST-NET-001-UNBOUNDED-READ))
                                           (+ cnt 1)
                                           cnt)))))))
             (assert-equal (string-append "Zero boundary SAST FP on " f)
                           0 b-hits)))))
   real-files))

(sast-rule-engine-reset!)
(sast-set-eval-fuel! *sast-rule-default-fuel*)

(test-end)
(assert-report)
