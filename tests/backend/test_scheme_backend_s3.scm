;;; =======================================================================
;;; Scheme Backend Phase S3 Unit Tests (Issue #1287)
;;; Tests: readable high-level lifting (--target=scheme-high), zero linear
;;;        memory / zero regs vector, single-block no-letrec, eligibility
;;;        checks, fallback banner, strict SCHEME-HIGH-001 Fail-Closed,
;;;        CWE-94 top-asm/%inline-asm rejection, and state restoration.
;;; =======================================================================

(define *s3-pass* (cons 0 '()))
(define *s3-fail* (cons 0 '()))

(define (s3-check name cond?)
  (if cond?
      (begin
        (set-car! *s3-pass* (+ (car *s3-pass*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *s3-fail* (+ (car *s3-fail*) 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (s3-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (s3-capture-lines thunk)
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*))
        (prev-abort (car *compiler-abort-on-error*))
        (prev-suppress (car *compiler-suppress-diagnostics*))
        (prev-diag compiler-diagnostic-report))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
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

(define (s3-err-str ex)
  (cond
    ((and (pair? ex) (eq? (car ex) 'compiler-error)) (cadr ex))
    ((and (pair? ex) (eq? (car ex) 'error-object)) (cadr ex))
    ((error-object? ex) (error-object-message ex))
    ((string? ex) ex)
    (else "")))

(define (s3-res-ok? r) (eq? (caar r) 'ok))
(define (s3-res-err? r) (eq? (caar r) 'err))
(define (s3-res-err-str r) (s3-err-str (cdar r)))

(define (s3-run-tests)
  (display "=== Scheme Backend Phase S3 Unit Tests ===\n")

  ;; 1. Single-block pure C99 scalar function (no letrec, no *scm-mem*, no regs)
  (let* ((prog '(%lir-program
                  (%lir-functions
                    (%func add2 ((lang c99) (abi sysv-abi))
                      (body
                        (%mov %ret %arg0)
                        (%add %ret %arg1)
                        (%return)))
                    (%func main ((lang c99) (abi sysv-abi))
                      (body
                        (%mov %arg0 19)
                        (%mov %arg1 23)
                        (%direct-call add2 16)
                        (%return))))
                  (%lir-main (body (%return)))))
         (res (s3-capture-lines (lambda () (emit-scheme-high prog 'c-tu))))
         (status (car res))
         (txt (cdr res)))
    (s3-check "eligible single-block C99 emits successfully" (eq? (car status) 'ok))
    (s3-check "single-block omits *scm-mem* and bytevector"
              (and (not (s3-contains? txt "*scm-mem*"))
                   (not (s3-contains? txt "make-bytevector"))))
    (s3-check "single-block omits regs/fregs/flags vectors"
              (and (not (s3-contains? txt "vector-set!"))
                   (not (s3-contains? txt "(make-vector"))))
    (s3-check "single-block omits lexical set!"
              (not (s3-contains? txt "(set! ")))
    (s3-check "single-block emits readable (define (fn_add2 arg0 arg1)"
              (s3-contains? txt "(define (fn_add2 arg0 arg1)"))
    (s3-check "single-block fn_add2 omits letrec"
              (not (s3-contains? txt "(letrec"))))

  ;; 2. Multi-block recursive C99 fib with non-escaping stack slot promotion
  (let* ((prog '(%lir-program
                  (%lir-functions
                    (%func fib ((lang c99) (abi sysv-abi))
                      (body
                        (%store-typed i32 %sp -16 %arg0)
                        (%load-typed i32 %ret %sp -16)
                        (%cmp %ret 1)
                        (%jump-cond jg L_rec)
                        (%load-typed i32 %ret %sp -16)
                        (%jump L_ret)
                        (%label L_rec)
                        (%load-typed i32 %ret %sp -16)
                        (%sub %ret 1)
                        (%mov %arg0 %ret)
                        (%direct-call fib 32)
                        (%store %sp -24 %ret)
                        (%load-typed i32 %ret %sp -16)
                        (%sub %ret 2)
                        (%mov %arg0 %ret)
                        (%direct-call fib 32)
                        (%mov %arg3 %ret)
                        (%load %ret %sp -24)
                        (%add %ret %arg3)
                        (%label L_ret)
                        (%return)))
                    (%func main ((lang c99) (abi sysv-abi))
                      (body
                        (%mov %arg0 10)
                        (%direct-call fib 16)
                        (%return))))
                  (%lir-main (body (%return)))))
         (res (s3-capture-lines (lambda () (emit-scheme-high prog 'c-tu))))
         (status (car res))
         (txt (cdr res)))
    (s3-check "multi-block fib lifts cleanly" (eq? (car status) 'ok))
    (s3-check "fib omits *scm-mem* and vector-set!"
              (and (not (s3-contains? txt "*scm-mem*"))
                   (not (s3-contains? txt "vector-set!"))))
    (s3-check "fib infers exact parameter list (arg0)"
              (s3-contains? txt "(define (fn_fib arg0)"))
    (s3-check "fib promotes stack slots to loc_16 / loc_24"
              (and (s3-contains? txt "loc_16")
                   (s3-contains? txt "loc_24"))))

  ;; 3. Ineligible (%alloc) falls back to Tier 1 with banner when strict?=#f
  (let* ((prog '(%lir-program
                  (%lir-functions)
                  (%lir-main
                    (body
                      (%alloc %ret 16 1)
                      (%return)))))
         (res (s3-capture-lines (lambda () (emit-scheme-high prog 'gc))))
         (status (car res))
         (txt (cdr res)))
    (s3-check "ineligible %alloc falls back cleanly (strict=#f)" (eq? (car status) 'ok))
    (s3-check "fallback emits diagnostic banner"
              (s3-contains? txt ";;; [scheme-high] Fallback to Tier 1"))
    (s3-check "fallback emits Tier 1 linear memory"
              (s3-contains? txt "*scm-mem*")))

  ;; 4. Ineligible (%alloc) fails closed with SCHEME-HIGH-001 when strict?=#t
  (let* ((prog '(%lir-program
                  (%lir-functions)
                  (%lir-main
                    (body
                      (%alloc %ret 16 1)
                      (%return)))))
         (res (s3-capture-lines (lambda () (emit-scheme-high-opts prog 'gc #t)))))
    (s3-check "ineligible %alloc fails closed with SCHEME-HIGH-001 (strict=#t)"
              (and (s3-res-err? res)
                   (s3-contains? (s3-res-err-str res) "SCHEME-HIGH-001"))))

  ;; 5. Overlapping stack slots trigger fallback / strict rejection
  (let* ((prog '(%lir-program
                  (%lir-functions
                    (%func bad_alias ((lang c99) (abi sysv-abi))
                      (body
                        (%store-typed i64 %sp -16 %arg0)
                        (%load-typed i32 %ret %sp -12)
                        (%return))))
                  (%lir-main (body (%return)))))
         (res-fb (s3-capture-lines (lambda () (emit-scheme-high prog 'c-tu))))
         (res-st (s3-capture-lines (lambda () (emit-scheme-high-opts prog 'c-tu #t)))))
    (s3-check "overlapping stack slots fall back to Tier 1"
              (and (s3-res-ok? res-fb)
                   (s3-contains? (cdr res-fb) "Fallback to Tier 1")))
    (s3-check "overlapping stack slots rejected in strict mode"
              (and (s3-res-err? res-st)
                   (s3-contains? (s3-res-err-str res-st) "SCHEME-HIGH-001"))))

  ;; 6. CWE-94: top-asm and %inline-asm always fail closed even when strict?=#f
  (let* ((p-top '(%lir-program (top-asm ("nop")) (%lir-functions) (%lir-main (body (%return)))))
         (p-inl '(%lir-program (%lir-functions) (%lir-main (body (%inline-asm "nop" () () () #t) (%return)))))
         (r-top (s3-capture-lines (lambda () (emit-scheme-high p-top 'c-tu))))
         (r-inl (s3-capture-lines (lambda () (emit-scheme-high p-inl 'c-tu)))))
    (s3-check "top-asm fails closed (CWE-94)"
              (and (s3-res-err? r-top)
                   (s3-contains? (s3-res-err-str r-top) "top-asm")))
    (s3-check "%inline-asm fails closed (CWE-94)"
              (and (s3-res-err? r-inl)
                   (s3-contains? (s3-res-err-str r-inl) "%inline-asm"))))

  ;; 7. CWE-94/116 identifier sanitization + state restoration after error
  (let* ((prog '(%lir-program
                  (%lir-functions
                    (%func |evil)(name| ((lang c99) (abi sysv-abi))
                      (body
                        (%mov %ret 42)
                        (%return))))
                  (%lir-main (body (%return)))))
         (res (s3-capture-lines (lambda () (emit-scheme-high prog 'c-tu))))
         (txt (cdr res)))
    (s3-check "identifier sanitization escapes injection chars (CWE-94)"
              (and (eq? (car (car res)) 'ok)
                   (not (s3-contains? txt "fn_evil)(name"))))
    (s3-check "state box *scheme-backend-cont-seq* restored after run"
              (= (car *scheme-backend-cont-seq*) 0)))

  ;; 8. Regression: string condition code in %jump-cond (mid-block & block-end)
  (let* ((p-mid '(%lir-program
                   (%lir-functions)
                   (%lir-main
                     (body
                       (%mov %ret 1)
                       (%cmp %ret 0)
                       (%jump-cond "jne" L_nz)
                       (%mov %ret 2)
                       (%label L_nz)
                       (%return)))))
         (p-end '(%lir-program
                   (%lir-functions)
                   (%lir-main
                     (body
                       (%block L0 ()
                         (%mov %ret 1)
                         (%cmp %ret 0)
                         (%jump-cond "jne" L1))
                       (%block L1 ()
                         (%return))))))
         (r-mid (s3-capture-lines (lambda () (emit-scheme-high p-mid 'gc))))
         (r-end (s3-capture-lines (lambda () (emit-scheme-high p-end 'gc)))))
    (s3-check "string %jump-cond mid-block (__scm_cbranch) succeeds"
              (and (s3-res-ok? r-mid)
                   (s3-contains? (cdr r-mid) "(scm-cc? fl_a fl_b 'jne)")))
    (s3-check "string %jump-cond block-end succeeds"
              (and (s3-res-ok? r-end)
                   (s3-contains? (cdr r-end) "(scm-cc? fl_a fl_b 'jne)"))))

  (display "Result: ")
  (display (car *s3-pass*))
  (display " passed, ")
  (display (car *s3-fail*))
  (display " failed\n")
  (exit (if (= (car *s3-fail*) 0) 0 1)))

(s3-run-tests)
