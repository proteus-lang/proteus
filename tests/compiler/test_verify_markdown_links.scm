;;; =======================================================================
;;; Unit Tests for Pure-Scheme Markdown Link Auditor (#1413)
;;; Ports all 7 tests from tests/compiler/test_verify_markdown_links.py.
;;; Run via: -l scripts/verify_markdown_links_core.scm
;;;          tests/compiler/test_verify_markdown_links.scm
;;; =======================================================================

(define *vml-test-pass* (cons 0 '()))
(define *vml-test-fail* (cons 0 '()))

(define (vml-assert label cond-val)
  (if cond-val
      (set-car! *vml-test-pass* (+ (car *vml-test-pass*) 1))
      (begin
        (set-car! *vml-test-fail* (+ (car *vml-test-fail*) 1))
        (display "FAIL: ")
        (display label)
        (newline))))

(define (vml-has-code? errs code)
  (cond
    ((null? errs) #f)
    ((string=? (caddr (car errs)) code) #t)
    (else (vml-has-code? (cdr errs) code))))

(define (vml-write-file path content)
  (let ((p (open-output-file path)))
    (display content p)
    (close-output-port p)))

(define (vml-run-tests)
  (let* ((cwd (%vml-get-cwd))
         (base (%vml-normalize-abs-path (%vml-join-path cwd "build/tmp_vml_test_1413"))))
    ;; 1. Valid links, anchors, and external URLs
    (let ((r (%vml-join-path base "t1")))
      (vml-write-file (%vml-join-path r "docs/other.md") "# Other\n")
      (vml-write-file (%vml-join-path r "docs/index.md")
        "[ok](other.md)\n[anchor](other.md#other)\n[local](#top)\n[web](https://example.com/a)\n[mail](mailto:test@example.com)\n")
      (let* ((tgs (cdr (vml-collect-targets r #f #f '())))
             (errs (apply append (map (lambda (f) (vml-audit-file f r)) tgs))))
        (vml-assert "valid-links-0-errs" (null? errs))
        (vml-assert "valid-links-count" (= (length tgs) 2))))

    ;; 2. Broken relative link rejected (MD-LINK-001)
    (let ((r (%vml-join-path base "t2")))
      (vml-write-file (%vml-join-path r "docs/bad.md") "[missing](nope.md)\n")
      (let* ((tgs (cdr (vml-collect-targets r #f #f '())))
             (errs (vml-audit-file (car tgs) r)))
        (vml-assert "broken-link-rejected" (vml-has-code? errs "MD-LINK-001"))))

    ;; 3. Absolute paths rejected outside code (MD-ABS-001)
    (let ((r (%vml-join-path base "t3")))
      (vml-write-file (%vml-join-path r "docs/abs1.md") "[a](file:///workspace/x.md)\n")
      (vml-write-file (%vml-join-path r "docs/abs2.md") "See /root/foo.md\n")
      (let* ((e1 (vml-audit-file (%vml-join-path r "docs/abs1.md") r))
             (e2 (vml-audit-file (%vml-join-path r "docs/abs2.md") r)))
        (vml-assert "abs1-rejected" (vml-has-code? e1 "MD-ABS-001"))
        (vml-assert "abs2-rejected" (vml-has-code? e2 "MD-ABS-001"))))

    ;; 4. Code fences and inline spans ignored
    (let ((r (%vml-join-path base "t4")))
      (vml-write-file (%vml-join-path r "docs/code.md")
        "Inline `[fake](missing.md)` and `/workspace/foo`.\n```markdown\n[fake](also_missing.md)\nfile:///root/ignored.md\n```\n~~~\n[tilde](nope.md)\n~~~\n")
      (let ((errs (vml-audit-file (%vml-join-path r "docs/code.md") r)))
        (vml-assert "code-fences-and-inline-ignored" (null? errs))))

    ;; 5. Ignore marker honored
    (let ((r (%vml-join-path base "t5")))
      (vml-write-file (%vml-join-path r ".agents/template.md")
        "- [placeholder](../path/to/file) <!-- link-audit-ignore -->\n")
      (let ((errs (vml-audit-file (%vml-join-path r ".agents/template.md") r)))
        (vml-assert "ignore-marker-honored" (null? errs))))

    ;; 6. CWE-22 escape rejected
    (let ((r (%vml-join-path base "t6")))
      (vml-write-file (%vml-join-path r "docs/escape.md") "[esc](../../../../etc/passwd)\n")
      (let ((errs (vml-audit-file (%vml-join-path r "docs/escape.md") r)))
        (vml-assert "cwe22-escape-rejected" (vml-has-code? errs "MD-CWE-22"))))

    ;; 7. closed/ skipped by default and checked with --paths
    (let ((r (%vml-join-path base "t7")))
      (vml-write-file (%vml-join-path r "docs/issues/closed/0001-0499/old.md") "[old](missing.md)\n")
      (let* ((tgs-def (cdr (vml-collect-targets r #f #f '())))
             (tgs-paths (cdr (vml-collect-targets r #f #f '("docs/issues/closed/0001-0499/old.md"))))
             (errs-paths (vml-audit-file (car tgs-paths) r)))
        (vml-assert "closed-skipped-by-default" (null? tgs-def))
        (vml-assert "closed-checked-with-paths" (vml-has-code? errs-paths "MD-LINK-001"))))

    ;; 8. --require-tracked: tracked -> tracked PASS, tracked -> untracked MD-GIT-001,
    ;;    tracked -> dir (with '-' < '/' edge case), untracked -> untracked allowed,
    ;;    and non-git directory fallback returns #f.
    (let ((r (%vml-join-path base "t8")))
      (vml-write-file (%vml-join-path r "docs/ok.md") "# OK\n")
      (vml-write-file (%vml-join-path r "docs/draft.md") "# Draft\n")
      (vml-write-file (%vml-join-path r "docs/index.md")
        "[ok](ok.md)\n[dir](./)\n[draft](draft.md)\n")
      (vml-write-file (%vml-join-path r "docs/local_draft.md")
        "[other](draft.md)\n")
      (let ((tracked-vec (vector "docs-extra.md" "docs/index.md" "docs/ok.md")))
        (let ((e-idx (vml-audit-file-opts (%vml-join-path r "docs/index.md") r tracked-vec))
              (e-untr (vml-audit-file-opts (%vml-join-path r "docs/local_draft.md") r tracked-vec)))
          (vml-assert "tracked-to-untracked-md-git-001"
                      (and (= (length e-idx) 1)
                           (vml-has-code? e-idx "MD-GIT-001")))
          (vml-assert "tracked-to-dir-edge-case"
                      (%vml-vec-tracked-path? tracked-vec "docs"))
          (vml-assert "tracked-to-dir-with-slash"
                      (%vml-vec-tracked-path? tracked-vec "docs/"))
          (vml-assert "untracked-dir-rejected"
                      (not (%vml-vec-tracked-path? tracked-vec "docs-missing")))
          (vml-assert "untracked-source-allowed"
                      (null? e-untr))
          (vml-assert "non-git-dir-fallback"
                      (not (%vml-git-tracked-files r)))))))

  (display "[TEST] test_verify_markdown_links: ")
  (display (car *vml-test-pass*))
  (display " passed, ")
  (display (car *vml-test-fail*))
  (display " failed\n")
  (if (> (car *vml-test-fail*) 0)
      (exit 1)
      (exit 0)))

(vml-run-tests)
