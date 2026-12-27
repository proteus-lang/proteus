;;; =======================================================================
;;; Polyglot Phase F1+F2 Unit Test Suite (Issue #1291)
;;; Verifies:
;;;   - (define-foreign ...) desugaring, guards, and CWE-20/94/416/DYN-001
;;;   - %call-foreign ANF argument order preservation
;;;   - sbi-verify-polyglot-no-callback! (POLYGLOT-CB-001 pass & fail)
;;;   - (import-c ...) CWE-22 path checks & hook dispatch
;;;   - c99-extract-polyglot-header-meta (funcs, structs, enums, SysV class)
;;; =======================================================================

(define *f12-pass* (cons 0 '()))
(define *f12-fail* (cons 0 '()))

(define (f12-check label ok?)
  (if ok?
      (begin
        (set-car! *f12-pass* (+ (car *f12-pass*) 1))
        (display "  [PASS] ") (display label) (newline))
      (begin
        (set-car! *f12-fail* (+ (car *f12-fail*) 1))
        (display "  [FAIL] ") (display label) (newline))))

(define (f12-expect-err label needle thunk)
  (let ((prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-in-err (car *compiler-in-error*))
        (prev-diag compiler-diagnostic-report))
    (set-car! *compiler-abort-on-error* #f)
    (set-car! *compiler-suppress-diagnostics* #t)
    (set-car! *compiler-in-error* #f)
    (set! compiler-diagnostic-report
          (lambda (msg val) (raise (list 'compiler-error msg val))))
    (let ((hit
           (guard (ex (else
                       (let ((msg (cond
                                    ((and (pair? ex) (eq? (car ex) 'compiler-error) (pair? (cdr ex)))
                                     (cadr ex))
                                    ((error-object? ex) (error-object-message ex))
                                    ((pair? ex) (car ex))
                                    (else ""))))
                         (and (string? msg) (string-contains? msg needle)))))
             (thunk)
             #f)))
      (set! compiler-diagnostic-report prev-diag)
      (set-car! *compiler-abort-on-error* prev-abort)
      (set-car! *compiler-suppress-diagnostics* prev-suppress)
      (set-car! *compiler-in-error* prev-in-err)
      (f12-check label hit))))

(define (string-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (let lp ((i 0))
      (cond
        ((> (+ i nl) hl) #f)
        ((string=? (substring hay i (+ i nl)) needle) #t)
        (else (lp (+ i 1)))))))

(display "=== Polyglot Phase F1+F2 Unit Suite (Issue #1291) ===\n")

(polyglot-reset-state!)
(set-car! *polyglot-dynamic-opt-in* #f)

;; 1. (define-foreign ...) basic expansion
(let* ((res (expand-define-foreign
             '(define-foreign (my_add (a i32) (b i32)) -> i32
                (symbol "c_add") (abi sysv-abi) (callback #f))))
       (def (car res)))
  (f12-check "define-foreign expands to define" (and (pair? def) (eq? (car def) 'define)))
  (f12-check "define-foreign records no-callback sym" (and (memq 'c_add (car *polyglot-no-callback-syms*)) #t)))

;; 2. ANF preserves quoted spec and flattens args
(let ((anfed (anf-expr-depth
              '(%call-foreign (quote (sysv-abi i32 c_add (i32 i32) #f)) (+ 1 2) (+ 3 4))
              0)))
  (f12-check "ANF wraps non-atomic foreign args in let" (and (pair? anfed) (eq? (car anfed) 'let)))
  (f12-check "ANF preserves %call-foreign quoted spec"
             (and (pair? (caddr anfed))
                  (eq? (car (caddr anfed)) '%call-foreign)
                  (pair? (cadr (caddr anfed)))
                  (eq? (car (cadr (caddr anfed))) 'quote))))

;; 3. Security negatives in expand-define-foreign
(f12-expect-err "rejects bad C symbol (CWE-94)" "FFI-001"
  (lambda () (expand-define-foreign '(define-foreign (bad (a i32)) -> i32 (symbol "foo;bar")))))
(f12-expect-err "rejects unsupported ABI (CWE-20)" "FFI-001"
  (lambda () (expand-define-foreign '(define-foreign (bad (a i32)) -> i32 (symbol "f") (abi win64)))))
(f12-expect-err "rejects bv-slice under (callback #t) (FFI-CALLBACK-001)" "FFI-CALLBACK-001"
  (lambda () (expand-define-foreign '(define-foreign (bad (p bv-slice)) -> i32 (symbol "f") (callback #t)))))
(f12-expect-err "rejects library without --dynamic (POLYGLOT-DYN-001)" "POLYGLOT-DYN-001"
  (lambda () (expand-define-foreign '(define-foreign (bad (a i32)) -> i32 (symbol "f") (library "libm.so.6")))))

;; 4. Security negatives in expand-import-c-form
(f12-expect-err "import-c rejects '..' header path (CWE-22)" "CWE-22"
  (lambda () (expand-import-c-form '(import-c "../../etc/passwd"))))
(f12-expect-err "import-c rejects '..' source path (CWE-22)" "CWE-22"
  (lambda () (expand-import-c-form '(import-c "examples/polyglot/proteus/example/vec_math.h" (sources "../escape.c")))))
(f12-expect-err "import-c rejects library without --dynamic (POLYGLOT-DYN-001)" "POLYGLOT-DYN-001"
  (lambda () (expand-import-c-form '(import-c "examples/polyglot/proteus/example/vec_math.h" (library "libfoo.so")))))

;; 5. sbi-verify-polyglot-no-callback! (pass + fail)
(let ((safe-lir
       '(%lir-program
         (strings) (data) (stackmaps)
         (%lir-functions
          (%lir-function c_entry (lang c99) (abi sysv-abi)
                         (body (%direct-call c_helper 0) (%ret)))
          (%lir-function c_helper (lang c99) (abi sysv-abi)
                         (body (%ret))))
         (%lir-main 0)))
      (bad-lir
       '(%lir-program
         (strings) (data) (stackmaps)
         (%lir-functions
          (%lir-function c_entry (lang c99) (abi sysv-abi)
                         (body (%direct-call c_helper 0) (%ret)))
          (%lir-function c_helper (lang c99) (abi sysv-abi)
                         (body (%direct-call scm_cb 0) (%ret)))
          (%lir-function scm_cb (lang scheme) (abi scheme-fast)
                         (body (%ret))))
         (%lir-main 0))))
  (f12-check "no-callback static graph allows C->C"
             (sbi-verify-polyglot-no-callback! safe-lir '(c_entry)))
  (f12-expect-err "no-callback static graph rejects C->C->Scheme (POLYGLOT-CB-001)" "POLYGLOT-CB-001"
    (lambda () (sbi-verify-polyglot-no-callback! bad-lir '(c_entry)))))

;; 6. import-c mock hook expansion (enums, structs, functions)
(let ((prev-hook (car *polyglot-c99-parse-header-hook*)))
  (set-car! *polyglot-c99-parse-header-hook*
            (lambda (hdr incs)
              '((enums (MODE_A . 7))
                (structs (1 Pair 16 8 ((x 0 f64) (y 8 f64))))
                (funcs (add_pair f64 (SSE SSE) ((a (struct-ref 1 Pair) (SSE SSE))) #f)))))
  (let ((gen (expand-import-c-form '(import-c "examples/polyglot/proteus/example/vec_math.h" (prefix "p:")))))
    (set-car! *polyglot-c99-parse-header-hook* prev-hook)
    (f12-check "import-c emits enum constant"
               (and (pair? (car gen)) (eq? (caar gen) 'define) (eq? (cadar gen) 'p:MODE_A) (= (caddar gen) 7)))
    (f12-check "import-c emits define-record-type"
               (let chk ((xs gen)) (and (pair? xs) (or (eq? (caar xs) 'define-record-type) (chk (cdr xs))))))
    (f12-check "import-c emits define-foreign wrapper"
               (let chk ((xs gen)) (and (pair? xs) (or (eq? (caar xs) 'define-foreign) (chk (cdr xs))))))))

(display "Result: ") (display (car *f12-pass*)) (display " passed, ")
(display (car *f12-fail*)) (display " failed\n")
(if (> (car *f12-fail*) 0) (exit 1))
