;;; =======================================================================
;;; Unit Tests: Pure-Scheme Build Orchestrator Core (Issue #1419)
;;; Loaded after scripts/verify_sha256_core.scm & scripts/proteus_build_core.scm
;;; =======================================================================

(import (scheme base) (scheme file) (scheme write) (scheme read) (scheme char)
        (scheme process-context) (srfi 170) (proteus process))

(define *pbt-pass* (cons 0 '()))
(define *pbt-fail* (cons 0 '()))

(define (pbt-assert label cond?)
  (if cond?
      (set-car! *pbt-pass* (+ (car *pbt-pass*) 1))
      (begin
        (set-car! *pbt-fail* (+ (car *pbt-fail*) 1))
        (display "[FAIL] ") (display label) (newline))))

(define (pbt-raises? thunk)
  (guard (ex (else #t))
    (thunk)
    #f))

;; 1. Path validation (BLD-PATH-001, CWE-22)
(pbt-assert "path-valid-rel-1" (pb-valid-rel-path? "build/a.o"))
(pbt-assert "path-valid-rel-2" (pb-valid-rel-path? "src/driver/driver.scm"))
(pbt-assert "path-reject-empty" (not (pb-valid-rel-path? "")))
(pbt-assert "path-reject-abs" (not (pb-valid-rel-path? "/etc/passwd")))
(pbt-assert "path-reject-dotdot-1" (not (pb-valid-rel-path? "../outside")))
(pbt-assert "path-reject-dotdot-2" (not (pb-valid-rel-path? "build/../x")))
(pbt-assert "path-reject-bs" (not (pb-valid-rel-path? "a\\b")))
(pbt-assert "path-reject-nul" (not (pb-valid-rel-path? (string-append "a" (string (integer->char 0)) "b"))))
(pbt-assert "build-path-valid" (string=? (pb-assert-build-path! "build/stage1.s") "build/stage1.s"))
(pbt-assert "build-path-reject-src" (pbt-raises? (lambda () (pb-assert-build-path! "src/foo.scm"))))
(pbt-assert "build-path-reject-root" (pbt-raises? (lambda () (pb-assert-build-path! "build/"))))
(pbt-assert "build-path-reject-trav" (pbt-raises? (lambda () (pb-assert-build-path! "build/../bin/x"))))

;; 2. Argv validation (CWE-78)
(pbt-assert "argv-valid" (pb-valid-argv? (list "./bin/proteus-boot" "--as" "a.s")))
(pbt-assert "argv-reject-empty" (not (pb-valid-argv? '())))
(pbt-assert "argv-reject-empty-exe" (not (pb-valid-argv? (list ""))))
(pbt-assert "argv-reject-sh-c" (not (pb-valid-argv? (list "sh" "-c" "echo hi"))))
(pbt-assert "argv-reject-bash-c" (not (pb-valid-argv? (list "/bin/bash" "-c" "id"))))
(pbt-assert "argv-reject-dash-ec" (not (pb-valid-argv? (list "dash" "-ec" "ls"))))
(pbt-assert "argv-reject-nul" (not (pb-valid-argv? (list "echo" (string-append "a" (string (integer->char 0)))))))

;; 3. -j & MemAvailable clamping (CWE-400/835)
(pbt-assert "parse-meminfo" (= (pb-parse-proc-memavail-kb "MemTotal: 16000000 kB\nMemAvailable: 4096000 kB\n") 4096000))
(pbt-assert "parse-cpuinfo" (= (pb-parse-proc-cpu-count "processor\t: 0\nprocessor\t: 1\nprocessor\t: 2\n") 3))
(pbt-assert "jobs-mem-clamp-2" (= (pb-compute-jobs-from-metrics #f 8 4096000) 2))
(pbt-assert "jobs-mem-clamp-1" (= (pb-compute-jobs-from-metrics #f 8 100000) 1))
(pbt-assert "jobs-explicit-max-16" (= (pb-compute-jobs-from-metrics 99 8 100000000) 16))
(pbt-assert "jobs-explicit-0-fail" (pbt-raises? (lambda () (pb-compute-jobs-from-metrics 0 4 8000000))))
(pbt-assert "jobs-explicit-neg-fail" (pbt-raises? (lambda () (pb-compute-jobs-from-metrics -1 4 8000000))))

;; 4. Kahn topological sort & cycle detection (BLD-DAG-001)
(let ((res (pb-topo-sort (list (list 'd '(b c))
                               (list 'b '(a))
                               (list 'c '(a))
                               (list 'a '())))))
  (pbt-assert "topo-ok" (eq? (car res) 'ok))
  (pbt-assert "topo-len" (= (length (cdr res)) 4))
  (pbt-assert "topo-first-a" (eq? (car (car (cdr res))) 'a))
  (pbt-assert "topo-last-d" (eq? (car (list-ref (cdr res) 3)) 'd)))

(let ((res2 (pb-topo-sort (list (list 'a '(b)) (list 'b '(a))))))
  (pbt-assert "topo-cycle-2" (eq? (car res2) 'cycle))
  (pbt-assert "topo-cycle-2-len" (= (length (cdr res2)) 2)))

(let ((res3 (pb-topo-sort (list (list 'x '(y)) (list 'y '(z)) (list 'z '(x)) (list 'root '())))))
  (pbt-assert "topo-cycle-3" (eq? (car res3) 'cycle))
  (pbt-assert "topo-cycle-3-len" (= (length (cdr res3)) 3)))

;; 5. Incremental cache round-trip (atomic write + SHA-256 fallback)
(let* ((tmp-dir "build/tmp_pb_unit_1419")
       (in-f (string-append tmp-dir "/in.txt"))
       (out-f (string-append tmp-dir "/out.txt"))
       (cache-f (string-append tmp-dir "/cache.sexp")))
  (create-directory-parents tmp-dir)
  (pb-write-file-string in-f "hello-1419")
  (pb-write-file-string out-f "world-1419")
  (let ((entries (pb-cache-record '() "t1" (list in-f) (list out-f) '(cmd v1))))
    (pb-cache-save! cache-f entries)
    (let ((loaded (pb-cache-load cache-f)))
      (pbt-assert "cache-hit-initial" (pb-cache-hit? loaded "t1" (list in-f) (list out-f) '(cmd v1)))
      (pbt-assert "cache-miss-cmd" (not (pb-cache-hit? loaded "t1" (list in-f) (list out-f) '(cmd v2))))
      (pb-write-file-string in-f "hello-1419") ; same content, potentially new mtime
      (pbt-assert "cache-hit-same-sha" (pb-cache-hit? loaded "t1" (list in-f) (list out-f) '(cmd v1)))
      (pb-write-file-string in-f "hello-9999")
      (pbt-assert "cache-miss-changed" (not (pb-cache-hit? loaded "t1" (list in-f) (list out-f) '(cmd v1))))))
  (guard (ex (else #f)) (delete-directory-recursive tmp-dir)))

;; 6. Pure-Scheme Dockerfile & workflow YAML auditor
(pbt-assert "df-clean"
            (null? (pb-lint-dockerfile-text
                    "clean.df"
                    "FROM ubuntu:24.04\nSHELL [\"/bin/bash\", \"-euo\", \"pipefail\", \"-c\"]\nRUN echo ok | cat\n")))
(pbt-assert "df-reject-sc3011"
            (let ((es (pb-lint-dockerfile-text "bad1.df" "FROM ubuntu:24.04\nRUN cat <<< \"hi\"\n")))
              (and (pair? es) (%pb-string-contains? (car es) "SC3011"))))
(pbt-assert "df-reject-sc3045"
            (let ((es (pb-lint-dockerfile-text "bad2.df" "FROM ubuntu:24.04\nRUN read -r -d '' f\n")))
              (and (pair? es) (%pb-string-contains? (car es) "SC3045"))))
(pbt-assert "df-reject-dl3006"
            (let ((es (pb-lint-dockerfile-text "bad3.df" "FROM ubuntu\nRUN echo ok\n")))
              (and (pair? es) (%pb-string-contains? (car es) "DL3006"))))
(pbt-assert "wf-clean"
            (null? (pb-lint-workflow-text
                    "ok.yml"
                    "name: CI\njobs:\n  build:\n    timeout-minutes: 20\n    runs-on: ubuntu-latest\n")))
(pbt-assert "wf-missing-timeout"
            (pair? (pb-lint-workflow-text
                    "bad.yml"
                    "name: CI\njobs:\n  build:\n    runs-on: ubuntu-latest\n")))

;; 7. Real manifest parity check vs mk/sources.mk
(let ((cm (pb-check-manifest "scripts/build_manifest.sexp" "mk/sources.mk")))
  (pbt-assert "manifest-0-drift" (car cm))
  (if (not (car cm))
      (begin (display "Manifest drift: ") (write (cdr cm)) (newline))))

(display "[PASS] Ran ")
(display (+ (car *pbt-pass*) (car *pbt-fail*)))
(display " assertions in test_proteus_build_orchestrator (")
(display (car *pbt-pass*))
(display " passed, ")
(display (car *pbt-fail*))
(display " failed).\n")
(if (> (car *pbt-fail*) 0)
    (exit 1))
