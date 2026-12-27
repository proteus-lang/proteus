;;; =======================================================================
;;; Unit Test Suite: Scheme Backend Phase S1.5 (--target=scheme-lib)
;;; Path: tests/backend/test_scheme_backend_s15.scm
;;; Issue #1289 / DSN-33-13 §5.6
;;; =======================================================================

(define *s15-pass* (cons 0 '()))
(define *s15-fail* (cons 0 '()))

(define (s15-check name ok?)
  (if ok?
      (begin
        (set-car! *s15-pass* (+ (car *s15-pass*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (set-car! *s15-fail* (+ (car *s15-fail*) 1))
        (display "  [FAIL] ")
        (display name)
        (newline))))

(define (s15-contains? haystack needle)
  (let ((hlen (string-length haystack))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) #t)
      ((> nlen hlen) #f)
      (else
       (let outer ((i 0))
         (cond
           ((> (+ i nlen) hlen) #f)
           ((string=? (substring haystack i (+ i nlen)) needle) #t)
           (else (outer (+ i 1)))))))))

(define (s15-capture-lines thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*))
        (prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-diag compiler-diagnostic-report))
    (set-emit-line-sink!
     (lambda (s) (set-car! lines (cons s (car lines)))))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (set! compiler-diagnostic-report
          (lambda (msg val)
            (set-car! *compiler-in-error* #f)
            (raise (list 'compiler-error msg val))))
    (let ((res (guard (ex (else
                           (cons 'err ex)))
                 (cons 'ok (thunk)))))
      (set-emit-line-sink! prev)
      (set-car! *compiler-abort-on-error* prev-abort)
      (set-car! *compiler-suppress-diagnostics* prev-suppress)
      (set! compiler-diagnostic-report prev-diag)
      (set-car! *compiler-in-error* #f)
      (let* ((ls (reverse (car lines)))
             (text (let join ((xs ls) (acc ""))
                     (if (null? xs)
                         acc
                         (join (cdr xs) (string-append acc (car xs) "\n"))))))
        (cons res text)))))

(define (s15-err-str ex)
  (cond
    ((and (pair? ex) (eq? (car ex) 'compiler-error)) (cadr ex))
    ((and (pair? ex) (eq? (car ex) 'error-object)) (cadr ex))
    ((error-object? ex) (error-object-message ex))
    ((string? ex) ex)
    (else "")))

(define (s15-res-ok? res) (eq? (car (car res)) 'ok))
(define (s15-res-err? res) (eq? (car (car res)) 'err))
(define (s15-res-err-str res) (s15-err-str (cdr (car res))))

(define (s15-run-tests)
  (display "=== Scheme Backend Phase S1.5 Unit Suite (#1289) ===\n")

  (let ((simple-prog '(%lir-program
                        (%lir-functions
                          (%func add2 ((lang c99) (abi sysv-abi))
                            (body
                              (%mov %ret %arg0)
                              (%add %ret %arg1)
                              (%return)))
                          (%func helper_priv ((lang c99) (abi sysv-abi))
                            (body
                              (%mov %ret 99)
                              (%return))))
                        (%lir-main (body (%mov %ret 0) (%return)))))
        (sample-meta '((funcs
                         (add2 i32 ((x . i32) (y . i32)) #f #f)
                         (helper_priv i32 () #f #t)
                         (vfn i32 ((n . i32)) #t #f))
                       (structs
                         (1 Point 16 8 ((x 0 i32) (y 4 i32) (scale 8 f64)))))))

    ;; 1. Valid .sld generation + module isolation + R7RS cond-expand structure
    (let* ((res (s15-capture-lines
                 (lambda ()
                   (emit-scheme-lib simple-prog 'c-tu
                     (list (cons 'lib-name "demo.math")
                           (cons 'api-meta sample-meta))))))
           (txt (cdr res)))
      (s15-check "emit-scheme-lib succeeds on valid options" (s15-res-ok? res))
      (s15-check "emits (define-library (demo math))"
                 (s15-contains? txt "(define-library (demo math)"))
      (s15-check "emits cond-expand (proteus (import (scheme bitwise)))"
                 (s15-contains? txt "(cond-expand\n    (proteus\n      (import (scheme bitwise)))"))
      (s15-check "exports context API (make-math-context / with-math-context)"
                 (and (s15-contains? txt "make-math-context")
                      (s15-contains? txt "math-context?")
                      (s15-contains? txt "math-context-reset!")
                      (s15-contains? txt "with-math-context")))
      (s15-check "exports idiomatic add2 and omits static helper_priv and variadic vfn"
                 (and (s15-contains? txt "    math-add2\n")
                      (not (s15-contains? txt "    math-helper-priv"))
                      (not (s15-contains? txt "    math-vfn"))))
      (s15-check "exports struct Point record type"
                 (and (s15-contains? txt "make-math-Point")
                      (s15-contains? txt "math-Point?")
                      (s15-contains? txt "math-Point-scale")))
      (s15-check "does not export internal symbols (*scm-mem*, fn_*, bb_*)"
                 (let ((exp-end (let lp ((i 0))
                                  (cond ((>= (+ i 10) (string-length txt)) (string-length txt))
                                        ((string=? (substring txt i (+ i 10)) "  (import ") i)
                                        (else (lp (+ i 1)))))))
                   (let ((exp-sec (substring txt 0 exp-end)))
                     (and (not (s15-contains? exp-sec "*scm-mem*"))
                          (not (s15-contains? exp-sec "fn_add2"))
                          (not (s15-contains? exp-sec "scm-load-"))))))
      (s15-check "does not import (scheme process-context)"
                 (not (s15-contains? txt "(scheme process-context)")))
      (s15-check "uses (error msg) in scm-trap! and not (exit"
                 (and (s15-contains? txt "(define (scm-trap! msg) (error msg))")
                      (not (s15-contains? txt "(exit "))))
      (s15-check "zero lexical set! in emitted .sld"
                 (not (s15-contains? txt "(set! "))))

    ;; 2. CWE-94 / CWE-20 library name validation
    (let ((r-empty (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . ""))))))
          (r-inj   (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "a)(evil"))))))
          (r-sch   (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "scheme.base"))))))
          (r-srfi  (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "srfi.1"))))))
          (r-deep  (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "a.b.c.d.e.f.g.h.i")))))))
      (s15-check "rejects empty lib-name (CWE-20)"
                 (and (s15-res-err? r-empty) (s15-contains? (s15-res-err-str r-empty) "SCHEME-LIB-001")))
      (s15-check "rejects S-expr injection in lib-name (CWE-94)"
                 (and (s15-res-err? r-inj) (s15-contains? (s15-res-err-str r-inj) "SCHEME-LIB-001")))
      (s15-check "rejects reserved (scheme ...) namespace (CWE-94)"
                 (and (s15-res-err? r-sch) (s15-contains? (s15-res-err-str r-sch) "SCHEME-LIB-001")))
      (s15-check "rejects reserved (srfi ...) namespace (CWE-94)"
                 (and (s15-res-err? r-srfi) (s15-contains? (s15-res-err-str r-srfi) "SCHEME-LIB-001")))
      (s15-check "rejects >8 lib-name segments (CWE-20)"
                 (and (s15-res-err? r-deep) (s15-contains? (s15-res-err-str r-deep) "SCHEME-LIB-001"))))

    ;; 3. CWE-400 mem-bytes clamping
    (let ((r-small (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "t.a") (mem-bytes . 1024))))))
          (r-huge  (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "t.a") (mem-bytes . 999999999)))))))
      (s15-check "rejects mem-bytes < 65536 (CWE-400)"
                 (and (s15-res-err? r-small) (s15-contains? (s15-res-err-str r-small) "SCHEME-LIB-002")))
      (s15-check "rejects mem-bytes > 67108864 (CWE-400)"
                 (and (s15-res-err? r-huge) (s15-contains? (s15-res-err-str r-huge) "SCHEME-LIB-002"))))

    ;; 4. CWE-94 prefix & top-asm / %inline-asm rejection
    (let ((r-pfx (s15-capture-lines (lambda () (emit-scheme-lib simple-prog 'c-tu '((lib-name . "t.a") (prefix . "bad)(x"))))))
          (r-top (s15-capture-lines (lambda () (emit-scheme-lib '(%lir-program (top-asm ("nop")) (%lir-functions) (%lir-main (body (%return)))) 'c-tu '((lib-name . "t.a"))))))
          (r-inl (s15-capture-lines (lambda () (emit-scheme-lib '(%lir-program (%lir-functions) (%lir-main (body (%inline-asm "nop" () () () #t) (%return)))) 'c-tu '((lib-name . "t.a")))))))
      (s15-check "rejects invalid prefix (CWE-94)"
                 (and (s15-res-err? r-pfx) (s15-contains? (s15-res-err-str r-pfx) "SCHEME-LIB-003")))
      (s15-check "rejects top-asm fail-closed (CWE-94)"
                 (and (s15-res-err? r-top) (s15-contains? (s15-res-err-str r-top) "top-asm")))
      (s15-check "rejects %inline-asm fail-closed (CWE-94)"
                 (and (s15-res-err? r-inl) (s15-contains? (s15-res-err-str r-inl) "%inline-asm"))))

    ;; 5. State restoration after error
    (s15-check "state box *scheme-backend-cont-seq* restored after error"
               (= (car *scheme-backend-cont-seq*) 0)))

  (display "Result: ")
  (display (car *s15-pass*))
  (display " passed, ")
  (display (car *s15-fail*))
  (display " failed\n")
  (exit (if (= (car *s15-fail*) 0) 0 1)))

(s15-run-tests)
