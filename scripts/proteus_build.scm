;;; =======================================================================
;;; Proteus Pure-Scheme Build Orchestrator CLI (scripts/proteus_build.scm)
;;; Issue #1419 — Standalone AOT entrypoint compiled to build/proteus-build.
;;; =======================================================================

(define (%pb-print-usage)
  (display "Usage: proteus-build <command> [options]\n")
  (display "Commands:\n")
  (display "  bootstrap [--quick] [--skip-stage0] [--skip-dast] [--host-tools] [--pure] [-j N]\n")
  (display "  pre-commit [-j N] [--print-jobs]\n")
  (display "  check-manifest [--manifest PATH] [--sources-mk PATH]\n")
  (display "  build [--no-cache] [--host-tools] <target>...\n")
  (display "  graph\n")
  (display "  clean [build/<path>...]\n")
  (display "Options:\n")
  (display "  -h, --help      Show this help message\n")
  (display "  --version       Show version\n"))

(define (proteus-build-main raw-args)
  (cond
    ((null? raw-args)
     (%pb-print-usage)
     1)
    (else
     (let ((cmd (car raw-args))
           (rest (cdr raw-args)))
       (cond
         ((or (string=? cmd "-h") (string=? cmd "--help"))
          (%pb-print-usage)
          0)
         ((string=? cmd "--version")
          (%pb-print-out (string-append "proteus-build " *pb-version*))
          0)
         ((string=? cmd "check-manifest")
          (pb-cmd-check-manifest rest))
         ((string=? cmd "clean")
          (pb-cmd-clean rest))
         ((string=? cmd "bootstrap")
          (pb-cmd-bootstrap (pb-load-manifest *pb-default-manifest*) rest))
         ((string=? cmd "pre-commit")
          (pb-cmd-pre-commit (pb-load-manifest *pb-default-manifest*) rest))
         ((string=? cmd "graph")
          (pb-cmd-graph (pb-load-manifest *pb-default-manifest*)))
         ((string=? cmd "build")
          (pb-cmd-build (pb-load-manifest *pb-default-manifest*) rest))
         (else
          (%pb-print-err (string-append "error[BLD-ARGS-001]: unknown command: " cmd))
          (%pb-print-usage)
          1))))))

(exit
 (guard (ex
         (else
          (%pb-print-err (if (error-object? ex) (error-object-message ex) "proteus-build failed"))
          1))
   (proteus-build-main (cdr (command-line)))))
