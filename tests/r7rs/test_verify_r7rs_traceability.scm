;;; =======================================================================
;;; Unit Test Suite for R7RS Traceability Verifier
;;; (tests/r7rs/test_verify_r7rs_traceability.scm)
;;; Conforms to Issue #1110 and DSN-33 Architecture Specification.
;;; Invoke via: -l scripts/verify_r7rs_traceability_core.scm
;;;             tests/r7rs/test_verify_r7rs_traceability.scm
;;; =======================================================================

(define *trace-test-pass-count* 0)
(define *trace-test-tmp-seq* 0)

(define (trace-test-fail msg)
  (display "FAIL: " (current-error-port))
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

(define (assert-true msg val)
  (if (not val)
      (trace-test-fail msg)))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: " (current-error-port))
        (display msg (current-error-port))
        (display " expected=" (current-error-port))
        (write expected (current-error-port))
        (display " actual=" (current-error-port))
        (write actual (current-error-port))
        (newline (current-error-port))
        (exit 1))))

(define (run-trace-test name thunk)
  (thunk)
  (set! *trace-test-pass-count* (+ *trace-test-pass-count* 1)))

(cond-expand
  (gauche
   (define (%test-mkdir-p path)
     (create-directory* path))
   (define (%test-rm-rf path)
     (if (file-exists? path)
         (remove-files path)))
   (define (%test-symlink! target link)
     (sys-symlink target link))
   (define (%test-make-tmpdir)
     (set! *trace-test-tmp-seq* (+ *trace-test-tmp-seq* 1))
     (let ((d (string-append "/tmp/proteus-trace-test-"
                             (number->string (sys-getpid))
                             "-"
                             (number->string *trace-test-tmp-seq*))))
       (sys-mkdir d 448)
       d)))
  (else
   (define (%test-mkdir-p path)
     (create-directory-parents path))
   (define (%test-rm-rf path)
     (if (file-exists? path)
         (delete-directory-recursive path)))
   (define (%test-symlink! target link)
     (let ((r (process-run (list "/bin/ln" "-s" target link))))
       (if (not (= (process-result-exit-code r) 0))
           (trace-test-fail "ln -s failed"))))
   (define (%test-make-tmpdir)
     (make-temp-directory "proteus-trace-test"))))

(define (%test-write-text path content)
  (if (file-exists? path)
      (delete-file path))
  (let ((p (open-output-file path)))
    (display content p)
    (close-output-port p)))

(define (%test-write-valid-tree root)
  (%test-mkdir-p (string-append root "/lib/scheme"))
  (%test-mkdir-p (string-append root "/lib/core"))
  (%test-mkdir-p (string-append root "/src/frontends/scheme"))
  (%test-mkdir-p (string-append root "/docs"))
  (%test-write-text
   (string-append root "/lib/scheme/base.sld")
   ";;; Traceability: docs/ref_r7rs_compliance.md\n(define-library (scheme base))\n")
  (%test-write-text
   (string-append root "/lib/core/list.scm")
   ";; §6.4 Pairs and lists\n(define (id x) x)\n")
  (%test-write-text
   (string-append root "/src/frontends/scheme/020_macro_expander.scm")
   "(define a \"[R7RS §4.3.2] err1\")\n(define b \"[R7RS §7.1.5] err2\")\n")
  (%test-write-text
   (string-append root "/src/frontends/scheme/030_desugar.scm")
   "(define c \"[R7RS §4.2.1] err1\")\n(define d \"[R7RS §4.2.2] err2\")\n")
  (%test-write-text
   (string-append root "/docs/ref_r7rs_compliance.md")
   (string-append
    "## 3. R7RS 仕様トレーサビリティとライブラリメタデータ管理規約\n"
    "Issue #658 Issue #659 Issue #660 Issue #661 "
    "Issue #662 Issue #663 Issue #664 Issue #665\n")))

(define (with-temp-tree thunk)
  (let ((tmp (%test-make-tmpdir)))
    (guard (ex
            (else
             (%test-rm-rf tmp)
             (raise ex)))
      (thunk tmp)
      (%test-rm-rf tmp))))

;; 1. Valid synthetic repository tree passes all 4 checks
(define (test-valid-tree)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (let ((sld-res (verify-sld-traceability-headers tmp))
           (scm-res (verify-scm-section-comments tmp))
           (diag-errs (verify-frontend-diagnostic-tags tmp))
           (doc-errs (verify-compliance-doc tmp)))
       (assert-eq "valid sld count" 1 (car sld-res))
       (assert-eq "valid sld errs" '() (cdr sld-res))
       (assert-eq "valid scm count" 1 (car scm-res))
       (assert-eq "valid scm errs" '() (cdr scm-res))
       (assert-eq "valid diag errs" '() diag-errs)
       (assert-eq "valid doc errs" '() doc-errs)))))

;; 2. Missing Traceability header in .sld is reported with relative path
(define (test-missing-sld-header)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (%test-write-text
      (string-append tmp "/lib/scheme/bad.sld")
      "(define-library (scheme bad))\n")
     (let* ((res (verify-sld-traceability-headers tmp))
            (errs (cdr res)))
       (assert-eq "missing sld header count" 2 (car res))
       (assert-eq "missing sld header err len" 1 (length errs))
       (assert-true "missing sld header msg"
                    (%trace-bv-contains?
                     (string->utf8 (car errs))
                     "lib/scheme/bad.sld: Missing 'Traceability: docs/ref_r7rs_compliance.md'"))))))

;; 3. Empty or missing lib/ produces expected error
(define (test-empty-lib-dir)
  (with-temp-tree
   (lambda (tmp)
     (%test-mkdir-p (string-append tmp "/lib"))
     (let* ((res (verify-sld-traceability-headers tmp))
            (errs (cdr res)))
       (assert-eq "empty lib errs"
                  (list "No .sld library definition files found in lib/")
                  errs)))))

;; 4. Single semicolon or split-line section symbol fails ;;+.*§ check
(define (test-scm-section-comment-validation)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (%test-write-text
      (string-append tmp "/lib/core/single_semi.scm")
      "; §6.4 single semicolon is not enough\n")
     (%test-write-text
      (string-append tmp "/lib/core/multiline.scm")
      ";; comment without section\n(define x \"§\")\n")
     (let* ((res (verify-scm-section-comments tmp))
            (errs (cdr res)))
       (assert-eq "scm err count" 2 (length errs))
       (assert-true "scm err mentions multiline"
                    (%trace-bv-contains? (string->utf8 (car errs)) "lib/core/multiline.scm"))
       (assert-true "scm err mentions single_semi"
                    (%trace-bv-contains? (string->utf8 (cadr errs)) "lib/core/single_semi.scm"))))))

;; 5. Frontend diagnostic tag count (< 2 and missing file)
(define (test-frontend-diagnostic-tags)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (%test-write-text
      (string-append tmp "/src/frontends/scheme/020_macro_expander.scm")
      "(define a \"[R7RS §4.3.2] only one\")\n(define b \"[R7RS] missing section\")\n")
     (delete-file (string-append tmp "/src/frontends/scheme/030_desugar.scm"))
     (let ((errs (verify-frontend-diagnostic-tags tmp)))
       (assert-eq "frontend diag err count" 2 (length errs))
       (assert-true "frontend diag count=1"
                    (%trace-bv-contains? (string->utf8 (car errs)) "found 1"))
       (assert-true "frontend diag missing pass"
                    (%trace-bv-contains? (string->utf8 (cadr errs))
                                         "Missing frontend pass: src/frontends/scheme/030_desugar.scm"))))))

;; 6. Compliance doc missing section & missing doc file
(define (test-compliance-doc-validation)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (%test-write-text
      (string-append tmp "/docs/ref_r7rs_compliance.md")
      "## 3. R7RS 仕様トレーサビリティとライブラリメタデータ管理規約\nIssue #658\n")
     (let ((errs (verify-compliance-doc tmp)))
       (assert-eq "compliance missing 7 issues" 7 (length errs)))
     (delete-file (string-append tmp "/docs/ref_r7rs_compliance.md"))
     (let ((errs2 (verify-compliance-doc tmp)))
       (assert-eq "compliance missing doc"
                  (list "Missing compliance doc: docs/ref_r7rs_compliance.md")
                  errs2)))))

;; 7. CWE-22 Empty, NUL, and '..' traversal root paths rejected safely
(define (test-cwe22-invalid-root)
  (let ((bad-nul (string-append "lib" (string (integer->char 0)) "evil"))
        (bad-dotdot "lib/../evil"))
    (assert-true "empty rejected" (%trace-invalid-root? ""))
    (assert-true "nul/truncated handled"
                 (or (%trace-invalid-root? (string (integer->char 0)))
                     (string=? bad-nul "lib")))
    (assert-true "dotdot detected" (%trace-invalid-root? bad-dotdot))
    (assert-true "leading dotdot detected" (%trace-invalid-root? "../escape"))
    (let ((sld-errs (cdr (verify-sld-traceability-headers bad-dotdot)))
          (scm-errs (cdr (verify-scm-section-comments bad-dotdot)))
          (diag-errs (verify-frontend-diagnostic-tags bad-dotdot))
          (doc-errs (verify-compliance-doc bad-dotdot)))
      (assert-eq "dotdot sld err" 1 (length sld-errs))
      (assert-eq "dotdot scm err" 1 (length scm-errs))
      (assert-eq "dotdot diag err" 1 (length diag-errs))
      (assert-eq "dotdot doc err" 1 (length doc-errs)))))

;; 8. CWE-59 Symlink loop inside lib/ does not cause infinite recursion
(define (test-cwe59-symlink-loop)
  (with-temp-tree
   (lambda (tmp)
     (%test-write-valid-tree tmp)
     (%test-symlink! ".." (string-append tmp "/lib/scheme/loop"))
     (let* ((res (verify-sld-traceability-headers tmp))
            (errs (cdr res)))
       (assert-eq "symlink loop sld count" 1 (car res))
       (assert-eq "symlink loop errs" '() errs)))))

;; 9. Real repository audit passes cleanly
(define (test-real-repository)
  (let ((sld-res (verify-sld-traceability-headers "."))
        (scm-res (verify-scm-section-comments "."))
        (diag-errs (verify-frontend-diagnostic-tags "."))
        (doc-errs (verify-compliance-doc ".")))
    (assert-true "real repo sld >= 125" (>= (car sld-res) 125))
    (assert-eq "real repo sld errs" '() (cdr sld-res))
    (assert-true "real repo scm >= 57" (>= (car scm-res) 57))
    (assert-eq "real repo scm errs" '() (cdr scm-res))
    (assert-eq "real repo diag errs" '() diag-errs)
    (assert-eq "real repo doc errs" '() doc-errs)))

(run-trace-test "valid-tree" test-valid-tree)
(run-trace-test "missing-sld-header" test-missing-sld-header)
(run-trace-test "empty-lib-dir" test-empty-lib-dir)
(run-trace-test "scm-section-comment-validation" test-scm-section-comment-validation)
(run-trace-test "frontend-diagnostic-tags" test-frontend-diagnostic-tags)
(run-trace-test "compliance-doc-validation" test-compliance-doc-validation)
(run-trace-test "cwe22-invalid-root" test-cwe22-invalid-root)
(run-trace-test "cwe59-symlink-loop" test-cwe59-symlink-loop)
(run-trace-test "real-repository" test-real-repository)

(display "[PASS] test_verify_r7rs_traceability: ")
(display *trace-test-pass-count*)
(display " unit tests passed.\n")
(exit 0)
