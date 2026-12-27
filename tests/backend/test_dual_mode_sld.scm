;;; =======================================================================
;;; Dual-Mode cond-expand External .sld Unit Suite (Issue #1292)
;;; Verifies:
;;;   - Default proteus-native-ffi is #f (selects portable else arm)
;;;   - set-proteus-native-ffi-enabled! toggles cond-expand dispatch
;;;   - proteus-apply-feature-spec! "-proteus-native-ffi" overrides to #f
;;;   - proteus-validate-feature-ident? enforces CWE-20 allowlist (1..64 chars)
;;;   - >64 -F feature specs rejected fail-closed (CWE-400)
;;; =======================================================================

(define *dm-pass* (cons 0 '()))
(define *dm-fail* (cons 0 '()))

(define (dm-check label ok?)
  (if ok?
      (begin
        (set-car! *dm-pass* (+ (car *dm-pass*) 1))
        (display "  [PASS] ") (display label) (newline))
      (begin
        (set-car! *dm-fail* (+ (car *dm-fail*) 1))
        (display "  [FAIL] ") (display label) (newline))))

(define (dm-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (let lp ((i 0))
      (cond
        ((> (+ i nl) hl) #f)
        ((string=? (substring hay i (+ i nl)) needle) #t)
        (else (lp (+ i 1)))))))

(define (dm-expect-err label needle thunk)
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
                         (and (string? msg) (dm-str-contains? msg needle)))))
             (thunk)
             #f)))
      (set! compiler-diagnostic-report prev-diag)
      (set-car! *compiler-abort-on-error* prev-abort)
      (set-car! *compiler-suppress-diagnostics* prev-suppress)
      (set-car! *compiler-in-error* prev-in-err)
      (dm-check label hit))))

(display "=== Dual-Mode cond-expand .sld Unit Suite (Issue #1292) ===\n")

(proteus-reset-feature-overrides!)
(set-proteus-native-ffi-enabled! #f)

;; 1. Default state is #f (portable arm)
(dm-check "default proteus-native-ffi-enabled? is #f"
          (not (proteus-native-ffi-enabled?)))
(dm-check "default proteus-supported-feature? proteus-native-ffi is #f"
          (not (proteus-supported-feature? 'proteus-native-ffi)))
(dm-check "default expand-cond-expand selects portable else arm"
          (equal? (expand-cond-expand '((proteus-native-ffi native-arm) (else portable-arm)))
                  '(portable-arm)))

;; 2. Enable proteus-native-ffi
(set-proteus-native-ffi-enabled! #t)
(dm-check "enabled proteus-supported-feature? proteus-native-ffi is #t"
          (proteus-supported-feature? 'proteus-native-ffi))
(dm-check "enabled expand-cond-expand selects native arm"
          (equal? (expand-cond-expand '((proteus-native-ffi native-arm) (else portable-arm)))
                  '(native-arm)))

;; 3. -F -proteus-native-ffi overrides enabled native FFI to #f
(proteus-apply-feature-spec! "-proteus-native-ffi")
(dm-check "override -proteus-native-ffi disables feature"
          (not (proteus-supported-feature? 'proteus-native-ffi)))
(dm-check "override forces expand-cond-expand to else arm"
          (equal? (expand-cond-expand '((proteus-native-ffi native-arm) (else portable-arm)))
                  '(portable-arm)))

;; 4. Reset restores underlying flag
(proteus-reset-feature-overrides!)
(dm-check "reset-feature-overrides! restores underlying #t"
          (proteus-supported-feature? 'proteus-native-ffi))
(set-proteus-native-ffi-enabled! #f)
(dm-check "set-proteus-native-ffi-enabled! #f returns to #f"
          (not (proteus-supported-feature? 'proteus-native-ffi)))

;; 5. CWE-20 feature identifier validation
(dm-check "accepts valid feature identifier proteus-native-ffi"
          (proteus-validate-feature-ident? "proteus-native-ffi"))
(dm-check "accepts underscore & digits feature_1"
          (proteus-validate-feature-ident? "feature_1"))
(dm-check "rejects empty identifier"
          (not (proteus-validate-feature-ident? "")))
(dm-check "rejects leading hyphen identifier"
          (not (proteus-validate-feature-ident? "-bad")))
(dm-check "rejects semicolon injection"
          (not (proteus-validate-feature-ident? "foo;bar")))
(dm-check "rejects whitespace in identifier"
          (not (proteus-validate-feature-ident? "foo bar")))
(dm-check "rejects >64 char identifier"
          (not (proteus-validate-feature-ident? (make-string 65 #\a))))
(dm-expect-err "apply rejects invalid -F spec (CWE-20)" "CWE-20"
  (lambda () (proteus-apply-feature-spec! "bad;id")))

;; 6. CWE-400 >64 feature override ops limit
(proteus-reset-feature-overrides!)
(let lp ((i 0))
  (if (< i 64)
      (begin
        (proteus-apply-feature-spec! (string-append "feat_" (number->string i)))
        (lp (+ i 1)))))
(dm-expect-err "apply rejects 65th -F spec (CWE-400)" "CWE-400"
  (lambda () (proteus-apply-feature-spec! "feat_overflow")))
(proteus-reset-feature-overrides!)

(display "Result: ") (display (car *dm-pass*)) (display " passed, ")
(display (car *dm-fail*)) (display " failed\n")
(if (> (car *dm-fail*) 0) (exit 1))
