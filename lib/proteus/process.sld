;;; =======================================================================
;;; Proteus Standard Library: (proteus process)
;;; Subprocess Output Capture, Parallel Runner & Safe Filesystem Helpers
;;; Conforms to Issue #1108 & DSN-38 Zero-libc Architecture
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus process)
  (export
    process-result?
    process-result-exit-code
    process-result-stdout
    process-result-stderr
    process-result-stdout-bytes
    process-result-stderr-bytes
    process-result-timed-out?
    process-result-truncated?
    process-result-elapsed-ns
    process-run
    process-capture
    process-run-parallel
    file-size
    file-regular?
    file-directory?
    file-symlink?
    create-directory-parents
    delete-directory-recursive
    directory-walk
    make-temp-directory)
  (import
    (scheme base)
    (scheme file)
    (scheme process-context)
    (srfi 170))
  (include "../core/process.scm"))
