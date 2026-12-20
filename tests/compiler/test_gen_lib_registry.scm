;;; =======================================================================
;;; Unit Tests for SSOT .sld Built-in Library Registry Generator
;;; (tests/compiler/test_gen_lib_registry.scm)
;;; Conforms to Issue #1147
;;; =======================================================================

(define *test-count* 0)
(define *test-failures* 0)

(define (assert-true msg cond-val)
  (set! *test-count* (+ *test-count* 1))
  (if (not cond-val)
      (begin
        (set! *test-failures* (+ *test-failures* 1))
        (display "FAIL: ")
        (display msg)
        (newline))))

(define (assert-equal msg expected actual)
  (set! *test-count* (+ *test-count* 1))
  (if (not (equal? expected actual))
      (begin
        (set! *test-failures* (+ *test-failures* 1))
        (display "FAIL: ")
        (display msg)
        (display " | expected: ")
        (write expected)
        (display " | actual: ")
        (write actual)
        (newline))))

(define (assert-raises msg thunk)
  (set! *test-count* (+ *test-count* 1))
  (let ((caught
         (guard (ex (else #t))
           (thunk)
           #f)))
    (if (not caught)
        (begin
          (set! *test-failures* (+ *test-failures* 1))
          (display "FAIL (expected error): ")
          (display msg)
          (newline)))))

(define (string-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (> nlen hlen)
        #f
        (let outer ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (outer (+ i 1))))))))

;; 1. CWE-22 path safety tests
(assert-true "safe valid .sld path" (gen-lib-safe-path? "lib/proteus/net/tcp.sld"))
(assert-true "reject empty path" (not (gen-lib-safe-path? "")))
(assert-true "reject .. prefix traversal" (not (gen-lib-safe-path? "../evil.sld")))
(assert-true "reject .. middle traversal" (not (gen-lib-safe-path? "lib/../evil.sld")))
(assert-true "reject backslash" (not (gen-lib-safe-path? "lib\\evil.sld")))
(assert-true "reject NUL byte (bytevector-level, C-string-safe)"
             (gen-lib-bv-has-nul-or-bs? (bytevector 97 0 98)))
(assert-true "accept clean ASCII bytevector"
             (not (gen-lib-bv-has-nul-or-bs? (string->utf8 "lib/proteus/net/tcp.sld"))))
(assert-true "reject absolute include" (not (gen-lib-safe-rel-include? "/etc/passwd")))
(assert-true "accept relative include" (gen-lib-safe-rel-include? "workbench/stage_impl.scm"))
(assert-true "accept build/ output path" (gen-lib-safe-output-path? "build/gen_test.scm"))
(assert-true "reject output outside build/ (src/)" (not (gen-lib-safe-output-path? "src/evil.scm")))
(assert-true "reject output outside build/ (/tmp/)" (not (gen-lib-safe-output-path? "/tmp/evil.scm")))
(assert-true "reject output with build/../ escape" (not (gen-lib-safe-output-path? "build/../evil.scm")))

;; 2. .sld parser: normal exports, rename, deduplication, malformed, CWE-400
(let ((parsed (gen-lib-parse-sld-forms
               '((define-library (demo sample)
                   (export alpha (rename internal-beta beta) alpha)
                   (import (scheme base))
                   (include "sample_impl.scm"))))))
  (assert-equal "parsed library count" 1 (length parsed))
  (assert-equal "parsed library name" '(demo sample) (car (car parsed)))
  (assert-equal "parsed exports with rename & dedup"
                '((alpha . alpha) (internal-beta . beta))
                (cadr (car parsed)))
  (assert-equal "parsed includes" '("sample_impl.scm") (caddr (car parsed))))

(assert-raises "reject malformed export spec"
               (lambda ()
                 (gen-lib-parse-export-specs '((rename only-one)))))

(assert-raises "reject CWE-400 oversized export list"
               (lambda ()
                 (let loop ((i 0) (acc '()))
                   (if (> i *gen-lib-max-exports*)
                       (gen-lib-parse-export-specs acc)
                       (loop (+ i 1)
                             (cons (string->symbol (string-append "s" (number->string i))) acc))))))

(assert-raises "reject unsafe include path in .sld"
               (lambda ()
                 (gen-lib-parse-sld-forms
                  '((define-library (demo bad)
                      (export a)
                      (include "../../etc/passwd"))))))

;; 3. Real Net .sld parsing & 0-arg arity wrapping
(let* ((net-pair (gen-lib-parse-sld-files '("lib/proteus/net/tcp.sld" "lib/proteus/net/http.sld")))
       (net-libs (car net-pair))
       (net-zargs (cdr net-pair))
       (net-out1 (gen-lib-emit-registry-string net-libs net-zargs))
       (net-out2 (gen-lib-emit-registry-string net-libs net-zargs)))
  (assert-equal "net library count" 2 (length net-libs))
  (assert-equal "net tcp export count" 11 (length (cadr (car net-libs))))
  (assert-equal "net http export count" 17 (length (cadr (cadr net-libs))))
  (assert-true "tcp-active-connections detected as 0-arg"
               (and (memq 'tcp-active-connections net-zargs) #t))
  (assert-true "get-rfc9110-date-bv detected as 0-arg"
               (and (memq 'get-rfc9110-date-bv net-zargs) #t))
  (assert-true "net registry wraps tcp-active-connections"
               (string-contains? net-out1 "(cons 'tcp-active-connections (lambda () (tcp-active-connections)))"))
  (assert-true "net registry wraps get-rfc9110-date-bv"
               (string-contains? net-out1 "(cons 'get-rfc9110-date-bv (lambda () (get-rfc9110-date-bv)))"))
  (assert-true "net registry keeps tcp-send-all unwrapped"
               (string-contains? net-out1 "(cons 'tcp-send-all tcp-send-all)"))
  (assert-true "net registry deterministic output" (string=? net-out1 net-out2)))

;; 4. Real Workbench .sld parsing & facade re-export 0-arg parity
(let* ((wb-pair (gen-lib-parse-sld-files
                 '("lib/proteus/workbench/stage.sld"
                   "lib/proteus/workbench/frame.sld"
                   "lib/proteus/workbench.sld")))
       (wb-libs (car wb-pair))
       (wb-zargs (cdr wb-pair))
       (wb-out (gen-lib-emit-registry-string wb-libs wb-zargs)))
  (assert-equal "workbench library count" 3 (length wb-libs))
  (assert-equal "workbench stage export count" 25 (length (cadr (car wb-libs))))
  (assert-equal "workbench frame export count" 15 (length (cadr (cadr wb-libs))))
  (assert-equal "workbench facade export count" 46 (length (cadr (caddr wb-libs))))
  (assert-true "wb-frame-empty detected as 0-arg"
               (and (memq 'wb-frame-empty wb-zargs) #t))
  (assert-true "workbench registry wraps wb-frame-empty"
               (string-contains? wb-out "(cons 'wb-frame-empty (lambda () (wb-frame-empty)))")))

;; 5. Real jit.scm keep-list extraction & fail-closed drift detection
;; (Net & Workbench keep-lists are now SSOT keep-fn generated; Issue #1149 / #1151)
(let* ((jit-forms (gen-lib-read-all-forms "src/driver/jit.scm"))
       (keep-syms (gen-lib-extract-jit-keep-list jit-forms))
       (wb-pair (gen-lib-parse-sld-files
                 '("lib/proteus/workbench/stage.sld"
                   "lib/proteus/workbench/frame.sld"
                   "lib/proteus/workbench.sld")))
       (wb-libs (car wb-pair))
       (wb-kf-empty (gen-lib-emit-keep-fn-string "proteus-workbench-static-keep-list" "*proteus-workbench-static-embedded*" wb-libs #t))
       (wb-kf-full (gen-lib-emit-keep-fn-string "proteus-workbench-static-keep-list" "*proteus-workbench-static-embedded*" wb-libs #f)))
  (assert-true "extracted non-empty jit.scm keep-list" (and (pair? keep-syms) (> (length keep-syms) 100)))
  (assert-true "workbench keep-fn empty emits #f flag"
               (string-contains? wb-kf-empty "(define *proteus-workbench-static-embedded* #f)"))
  (assert-true "workbench keep-fn full includes wb-make-evaluator"
               (and (string-contains? wb-kf-full "(define *proteus-workbench-static-embedded* #t)")
                    (string-contains? wb-kf-full "wb-make-evaluator")
                    (string-contains? wb-kf-full "stage-verify-tower-collapse")))
  (let ((drift (gen-lib-verify-keep-list
                keep-syms
                '(((demo drift) ((nonexistent-drift-sym . nonexistent-drift-sym)) ())))))
    (assert-equal "drift detection catches missing symbol (fail-closed)"
                  '(((demo drift) . nonexistent-drift-sym))
                  drift)))

;; 6. Keep-list & keep-fn emitter checks
(let* ((sample '(((demo k) ((foo-int . foo-ext) (bar . bar)) ())))
       (kl (gen-lib-emit-keep-list-string sample))
       (kf-empty (gen-lib-emit-keep-fn-string "demo-keep" "*demo-flag*" sample #t))
       (kf-full (gen-lib-emit-keep-fn-string "demo-keep" "*demo-flag*" sample #f)))
  (assert-true "keep-list emitter uses internal symbol names"
               (and (string-contains? kl "foo-int")
                    (string-contains? kl "bar")
                    (not (string-contains? kl "foo-ext"))))
  (assert-true "keep-fn empty emits #f flag and empty list"
               (and (string-contains? kf-empty "(define *demo-flag* #f)")
                    (string-contains? kf-empty "(define (demo-keep)")
                    (string-contains? kf-empty "'())")))
  (assert-true "keep-fn full emits #t flag and internal symbols"
               (and (string-contains? kf-full "(define *demo-flag* #t)")
                    (string-contains? kf-full "(list")
                    (string-contains? kf-full "foo-int")
                    (string-contains? kf-full "bar")
                    (not (string-contains? kf-full "foo-ext"))))
  (assert-raises "keep-fn rejects unsafe fn-name"
                 (lambda () (gen-lib-emit-keep-fn-string "bad name()" "*f*" sample #t))))

(if (= *test-failures* 0)
    (begin
      (display "[PASS] Ran ")
      (display *test-count*)
      (display " assertions in test_gen_lib_registry.\n")
      (exit 0))
    (begin
      (display "[FAIL] ")
      (display *test-failures*)
      (display " / ")
      (display *test-count*)
      (display " assertions failed in test_gen_lib_registry.\n")
      (exit 1)))
