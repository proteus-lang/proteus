;;; =======================================================================
;;; Proteus Scheme Backend Phase S0 Unit Tests (Issue #1284)
;;; Covers:
;;;   1. CWE-94 identifier sanitization (allowlist + hex encoding + prefix)
;;;   2. CWE-116 string escaping (quotes, backslashes, newlines, controls, bytes)
;;;   3. %inline-asm Fail-Closed rejection
;;;   4. Unknown LIR opcode Fail-Closed rejection
;;;   5. Exception safety restores all Scheme backend state boxes
;;;   6. Emitted AST check: zero lexical set!, binary + and * only
;;;   7. Linear memory NULL-page (CWE-119) / OOB guard & 64-bit wrap (CWE-190)
;;; Zero Gauche dependencies; conforms to lint_sexpr.scm.
;;; =======================================================================

(define *s0-pass* (cons 0 '()))
(define *s0-fail* (cons 0 '()))

(define (s0-check name pred)
  (if pred
      (begin
        (set-car! *s0-pass* (+ (car *s0-pass*) 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set-car! *s0-fail* (+ (car *s0-fail*) 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (s0-str-contains? hay needle)
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (if (= nlen 0)
        #t
        (let loop ((i 0))
          (cond
            ((> (+ i nlen) hlen) #f)
            ((string=? (substring hay i (+ i nlen)) needle) #t)
            (else (loop (+ i 1))))))))

(define (s0-capture-lines thunk)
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
    (let ((ok (guard (ex (else
                          (set! compiler-diagnostic-report prev-diag)
                          (set-car! *compiler-abort-on-error* prev-abort)
                          (set-car! *compiler-suppress-diagnostics* prev-suppress)
                          (set-emit-line-sink! prev)
                          (cons 'err ex)))
                (let ((r (thunk)))
                  (set! compiler-diagnostic-report prev-diag)
                  (set-car! *compiler-abort-on-error* prev-abort)
                  (set-car! *compiler-suppress-diagnostics* prev-suppress)
                  (set-emit-line-sink! prev)
                  (cons 'ok r)))))
      (list ok (reverse (car lines))))))

(define (s0-join-lines lines)
  (let loop ((xs lines) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs) (string-append acc (string-append (car xs) "\n"))))))

(define (s0-read-all-forms text)
  (let ((p (open-input-string text)))
    (let loop ((acc '()))
      (let ((f (read p)))
        (if (eof-object? f)
            (reverse acc)
            (loop (cons f acc)))))))

(define (s0-has-lexical-set!? forms)
  (let walk ((x forms))
    (cond
      ((not (pair? x)) #f)
      ((eq? (car x) 'quote) #f)
      ((eq? (car x) 'set!) #t)
      (else (or (walk (car x)) (walk (cdr x)))))))

(define (s0-has-non-binary-arith? forms)
  (let walk ((x forms))
    (cond
      ((not (pair? x)) #f)
      ((eq? (car x) 'quote) #f)
      ((and (or (eq? (car x) '+) (eq? (car x) '*))
            (not (= (length (cdr x)) 2)))
       #t)
      (else (or (walk (car x)) (walk (cdr x)))))))

(display "=== Scheme Backend Phase S0 Unit Tests ===\n")

;; 1. CWE-94 identifier sanitization
(s0-check "sanitize simple ident"
          (string=? (scheme-sanitize-ident "fn_" "my_func_1") "fn_my_func_1"))
(s0-check "sanitize empty ident"
          (string=? (scheme-sanitize-ident "fn_" "") "fn_empty"))
(s0-check "sanitize injection chars (CWE-94)"
          (let ((out (scheme-sanitize-ident "fn_" "a) (exit 99) ; \"b\n")))
            (and (not (s0-str-contains? out ")"))
                 (not (s0-str-contains? out "("))
                 (not (s0-str-contains? out ";"))
                 (not (s0-str-contains? out "\""))
                 (not (s0-str-contains? out " "))
                 (not (s0-str-contains? out "\n")))))

;; 2. CWE-116 string escaping
(s0-check "escape quotes, backslash, newline, tab, cr"
          (string=? (scheme-escape-string (string #\a #\" #\\ #\newline #\return #\tab #\z))
                    "a\\\"\\\\\\n\\r\\tz"))
(s0-check "escape NUL and control byte"
          (let ((out (scheme-escape-string (string (integer->char 0) (integer->char 7)))))
            (and (s0-str-contains? out "\\x0;")
                 (s0-str-contains? out "\\x7;"))))
(s0-check "escape raw byte list"
          (string=? (scheme-escape-string '(bytes 65 0 10 34 66)) "A\\x0;\\n\\\"B"))

;; 3. %inline-asm Fail-Closed
(let* ((bad-prog
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%func bad_asm (lang c99)
             (body
              (%inline-asm "nop" () () () #t)
              (%return))))
          (%lir-main (body (%return)))))
       (res (s0-capture-lines (lambda () (emit-scheme bad-prog 'c-tu)))))
  (s0-check "%inline-asm fails closed"
            (eq? (caar res) 'err))
  ;; 5. State restoration after exception
  (s0-check "exception restores *scheme-backend-c-tu*"
            (eq? (car *scheme-backend-c-tu*) #f))
  (s0-check "exception restores *scheme-backend-fn-syms*"
            (null? (car *scheme-backend-fn-syms*))))

;; 4. Unknown opcode Fail-Closed
(let* ((bad-prog
        '(%lir-program
          (strings ())
          (stackmaps ())
          (%lir-functions
           (%func bad_op (lang c99)
             (body
              (%totally-unknown-opcode %ret)
              (%return))))
          (%lir-main (body (%return)))))
       (res (s0-capture-lines (lambda () (emit-scheme bad-prog 'c-tu)))))
  (s0-check "unknown opcode fails closed"
            (eq? (caar res) 'err)))

;; 6. Emit full minimal program and inspect parsed S-expressions
(let* ((sample-prog
        '(%lir-program
          (strings ((.L_str_0 "hi")))
          (stackmaps ())
          (%lir-functions
           (%func main (lang c99)
             (body
              (%block entry ()
                (%mov %ret 20)
                (%add %ret 22)
                (%cmp %ret 42)
                (%jump-cond je ok_blk))
              (%block fail_blk ()
                (%mov %ret 1)
                (%return))
              (%block ok_blk ()
                (%mov %ret 42)
                (%return)))))
          (%lir-main (body (%return)))))
       (res (s0-capture-lines (lambda () (emit-scheme sample-prog 'c-tu))))
       (text (s0-join-lines (cadr res)))
       (forms (s0-read-all-forms text)))
  (s0-check "emit-scheme succeeds on minimal C99 CFG"
            (and (eq? (caar res) 'ok) (pair? forms)))
  (s0-check "emitted Scheme has zero lexical set!"
            (not (s0-has-lexical-set!? forms)))
  (s0-check "emitted Scheme uses binary + and * only"
            (not (s0-has-non-binary-arith? forms)))
  (s0-check "emitted Scheme includes cond-expand (proteus ...)"
            (s0-str-contains? text "(cond-expand"))
  (s0-check "emitted Scheme includes letrec CFG"
            (s0-str-contains? text "(letrec"))
  (s0-check "emitted Scheme includes NULL guard page check"
            (s0-str-contains? text "*scm-null-guard*"))
  (s0-check "emitted Scheme uses 64-bit mask constant"
            (s0-str-contains? text "18446744073709551616")))

(display (string-append "Result: " (number->string (car *s0-pass*)) " passed, " (number->string (car *s0-fail*)) " failed\n"))
(if (> (car *s0-fail*) 0)
    (exit 1))
