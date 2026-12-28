;;; =======================================================================
;;; Unit Tests for Static Module Header Export Checker (#1310)
;;; Run via: ./bin/proteus -l scripts/verify_module_headers_core.scm
;;;          tests/compiler/test_verify_module_headers.scm
;;; =======================================================================

(define *vmh-test-pass* (cons 0 '()))
(define *vmh-test-fail* (cons 0 '()))

(define (vmh-assert label cond-val)
  (if cond-val
      (set-car! *vmh-test-pass* (+ (car *vmh-test-pass*) 1))
      (begin
        (set-car! *vmh-test-fail* (+ (car *vmh-test-fail*) 1))
        (display "FAIL: ")
        (display label)
        (newline))))

(define (vmh-has-err-kind? errs kind)
  (let loop ((xs errs))
    (cond
      ((null? xs) #f)
      ((eq? (%vmh-err-kind (car xs)) kind) #t)
      (else (loop (cdr xs))))))

(define (vmh-write-file path contents)
  (let ((p (open-output-file path)))
    (display contents p)
    (close-output-port p)))

(define (vmh-run-tests)
  (let* ((tmp-dir "build/tmp_vmh_test_1310")
         (h-comp (string-append tmp-dir "/comp_hdr.scm"))
         (h-c99  (string-append tmp-dir "/c99_hdr.scm"))
         (h-dup  (string-append tmp-dir "/dup_hdr.scm"))
         (h-ovlp (string-append tmp-dir "/ovlp_hdr.scm"))
         (h-dead (string-append tmp-dir "/dead_hdr.scm"))
         (m-std  (string-append tmp-dir "/stdlib.scm"))
         (m-c1   (string-append tmp-dir "/comp1.scm"))
         (m-c2   (string-append tmp-dir "/comp2.scm"))
         (m-x1   (string-append tmp-dir "/c99_1.scm"))
         (m-x2   (string-append tmp-dir "/c99_2.scm"))
         (m-c1-miss (string-append tmp-dir "/comp1_miss.scm"))
         (m-x1-miss (string-append tmp-dir "/c99_1_miss.scm")))
    (vmh-write-file m-std "(define (std-helper x) x)\n")
    (vmh-write-file m-c1
      "(define (comp-fn-a x) (std-helper x))\n(define (comp-val-b) 42)\n(define-macro (local-mac x) x)\n(define (shadow-test y) (let ((secret-sym 1)) (define (inner z) (+ z secret-sym)) (inner (local-mac y))))\n")
    (vmh-write-file m-c2
      "(define (comp-caller) (list comp-fn-a (comp-val-b)))\n(define-language L_demo (terminals (symbol (x))) (Expr (e) x))\n(define (secret-sym) 99)\n")
    (vmh-write-file m-x1
      "(define (c99-fn-a x) (comp-fn-a x))\n(define (c99-fn-b) (c99-callee))\n")
    (vmh-write-file m-x2
      "(define (c99-callee) 7)\n")
    (vmh-write-file m-c1-miss
      "(define (comp-miss-user) (list comp-unexported))\n(define (comp-unexported) 1)\n")
    (vmh-write-file m-x1-miss
      "(define (c99-miss-user) (c99-callee))\n")

    ;; Valid SSOT headers
    (vmh-write-file h-comp
      "(%declare-extern-identifiers comp-fn-a comp-val-b L_demo L_demo? __lang_L_demo parse-L_demo unparse-L_demo verify-l-demo?)\n")
    (vmh-write-file h-c99
      "(%declare-extern-identifiers c99-callee)\n")
    ;; Invalid headers
    (vmh-write-file h-dup
      "(%declare-extern-identifiers comp-fn-a comp-fn-a)\n")
    (vmh-write-file h-ovlp
      "(%declare-extern-identifiers comp-fn-a c99-callee)\n")
    (vmh-write-file h-dead
      "(%declare-extern-identifiers comp-fn-a no-such-exported-symbol-1310)\n")

    ;; Test 1: CWE-22 path safety
    (vmh-assert "cwe22-empty" (not (%vmh-safe-path? "")))
    (vmh-assert "cwe22-dotdot-rel" (not (%vmh-safe-path? "../etc/passwd")))
    (vmh-assert "cwe22-dotdot-mid" (not (%vmh-safe-path? "a/../b.scm")))
    (vmh-assert "cwe22-dotdot-end" (not (%vmh-safe-path? "a/..")))
    (vmh-assert "cwe22-nul" (not (%vmh-safe-path? (string-append "a" (string (integer->char 0)) "b"))))
    (vmh-assert "cwe22-normal" (%vmh-safe-path? "src/core/module_header.scm"))
    (vmh-assert "cwe22-dots-in-name" (%vmh-safe-path? "src/foo..bar.scm"))

    ;; Test 2: Valid clean manifest -> 0 errors (incl. define-language + local shadow + macro)
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-comp compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler
                         (module c1 (,m-c1))
                         (module c2 (,m-c2)))
                       (c99
                         (module x1 (,m-x1))
                         (module x2 (,m-x2))))))))
      (vmh-assert "clean-manifest-0-errs" (null? errs)))

    ;; Test 3: Check 1 - Duplicate export within header
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-dup compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler (module c1 (,m-c1)) (module c2 (,m-c2)))
                       (c99 (module x1 (,m-x1)) (module x2 (,m-x2))))))))
      (vmh-assert "detect-dup-within-header" (vmh-has-err-kind? errs 'dup-within-header)))

    ;; Test 4: Check 2 - Cross-header SSOT overlap
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-comp compiler) (,h-ovlp c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler (module c1 (,m-c1)) (module c2 (,m-c2)))
                       (c99 (module x1 (,m-x1)) (module x2 (,m-x2))))))))
      (vmh-assert "detect-ssot-overlap" (vmh-has-err-kind? errs 'ssot-overlap)))

    ;; Test 5: Check 3 - Undefined export in header
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-dead compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler (module c1 (,m-c1)) (module c2 (,m-c2)))
                       (c99 (module x1 (,m-x1)) (module x2 (,m-x2))))))))
      (vmh-assert "detect-undef-export" (vmh-has-err-kind? errs 'undef-export)))

    ;; Test 6: Check 4 - Missing cross-module export (compiler val-position)
    (vmh-write-file m-c1-miss
      "(define (comp-miss-user) (list comp-unexported))\n(define (comp-unexported) 1)\n")
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-comp compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler (module c1 (,m-c1 ,m-c1-miss)) (module c2 (,m-c2)))
                       (c99 (module x1 (,m-x1)) (module x2 (,m-x2))))))))
      (vmh-assert "same-module-no-false-positive" (null? errs)))
    (vmh-write-file m-c1-miss
      "(define (comp-miss-user) (list comp-unexported))\n")
    (vmh-write-file (string-append tmp-dir "/comp2_def.scm")
      "(define (comp-unexported) 1)\n")
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-comp compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler
                         (module c1 (,m-c1 ,m-c1-miss))
                         (module c2 (,m-c2 ,(string-append tmp-dir "/comp2_def.scm"))))
                       (c99 (module x1 (,m-x1)) (module x2 (,m-x2))))))))
      (vmh-assert "detect-missing-export-val-pos"
                  (vmh-has-err-kind? errs 'missing-export)))

    ;; Test 7: Check 4 - Missing cross-module export (C99 call-position)
    (vmh-write-file h-c99 "(%declare-extern-identifiers)\n")
    (let ((errs (vmh-verify-manifest-form
                  `(module-manifest
                     (headers (,h-comp compiler) (,h-c99 c99))
                     (stdlib (,m-std))
                     (groups
                       (compiler (module c1 (,m-c1)) (module c2 (,m-c2)))
                       (c99 (module x1 (,m-x1-miss)) (module x2 (,m-x2))))))))
      (vmh-assert "detect-missing-export-c99-call" (vmh-has-err-kind? errs 'missing-export)))

    ;; Test 8: Missing file error & diagnostic formatting
    (let ((errs (vmh-verify-manifest-file "build/tmp_vmh_test_1310/__does_not_exist__.scm")))
      (vmh-assert "missing-manifest-fails" (vmh-has-err-kind? errs 'missing-file))
      (vmh-assert "format-error-nonempty"
                  (and (pair? errs)
                       (> (string-length (vmh-format-error (car errs))) 10))))

    ;; Test 9: Unsafe manifest path rejected (CWE-22)
    (let ((errs (vmh-verify-manifest-file "../outside_manifest.scm")))
      (vmh-assert "unsafe-manifest-rejected" (vmh-has-err-kind? errs 'unsafe-path)))

    ;; Report
    (display "[TEST] test_verify_module_headers: ")
    (display (car *vmh-test-pass*))
    (display " passed, ")
    (display (car *vmh-test-fail*))
    (display " failed\n")
    (if (> (car *vmh-test-fail*) 0)
        (exit 1)
        (exit 0))))

(vmh-run-tests)
