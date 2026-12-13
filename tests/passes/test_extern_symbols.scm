;;; =======================================================================
;;; Unit Test Suite: Proteus External Symbols & 2-Split Modular Linking
;;; Conforms to DSN-33 Architecture Specification & Issue #607
;;; =======================================================================




(test-begin "External Symbols (Issue #607)")

;; 1. Symbol Mangling
(assert-equal "mangle-fn-label map" 'proteus_fn_map (mangle-fn-label 'map))
(assert-equal "mangle-fn-label string-append" 'proteus_fn_string_append (mangle-fn-label 'string-append))
(assert-equal "mangle-fn-label null?" 'proteus_fn_null_p (mangle-fn-label 'null?))
(assert-equal "mangle-fn-label string=?" 'proteus_fn_string_eq_p (mangle-fn-label 'string=?))
(assert-equal "mangle-fn-label string<?" 'proteus_fn_string_lt_p (mangle-fn-label 'string<?))
(assert-equal "mangle-fn-label string<=?" 'proteus_fn_string_lt_eq_p (mangle-fn-label 'string<=?))
(assert-equal "mangle-gvar-label *stdin-port*" "proteus_gvar__starstdin_port_star" (mangle-gvar-label '*stdin-port*))

;; 2. Pass 110: Top-level define function has deterministic proteus_fn_ label
(let* ((prog '(%program ((define my-add (lambda (a b) (+ a b)))) (my-add 1 2)))
       (lifted (closure-convert prog))
       (funcs (cadr lifted))
       (my-fn (car funcs)))
  (assert-equal "top-level function has proteus_fn_my_add label" 'proteus_fn_my_add (cadr my-fn)))

;; 3. Pass 110: Unbound symbol in call position becomes %direct-call when allow-extern-symbols? is #t
(set-allow-extern-symbols! #t)
(let* ((expr '(external-callee 10 20))
       (conv (convert-expr expr '())))
  (assert-equal "extern call becomes %direct-call to proteus_fn_external_callee"
                '(%direct-call proteus_fn_external_callee 10 20)
                conv))

;; 4. Pass 110: Unbound symbol as value becomes %global-ref when allow-extern-symbols? is #t
(let* ((expr 'external-var)
       (conv (convert-expr expr '())))
  (assert-equal "extern var becomes %global-ref"
                '(%global-ref external-var)
                conv))

;; 5. Pass 130: lir-compile-variable emits %global-ref when allow-extern-symbols? is #t
(reset-lir!)
(lir-compile-variable 'my-extern-global '())
(let ((insts (reverse (car *lir-instructions*))))
  (assert-equal "lir-compile-variable emits %global-ref"
                '((%global-ref %ret my-extern-global))
                insts))

;; 6. Pass 140: select-instructions-function exports proteus_fn_ as globl
(let* ((fn-ast '(%lir-function proteus_fn_test_add
                               (params (a b))
                               (frame-size 16)
                               (body (%load %ret %sp -8)
                                     (%return))))
       (asm-fn (select-instructions-function fn-ast))
       (body (cdr (assq 'body (cddr asm-fn)))))
  ;; Verify that the reversed body starts with .section, .globl, .weak, and .type
  (assert-equal "asm-fn starts with per-function .section"
                '(%raw-asm "    .section .text.proteus_fn_test_add,\"ax\",@progbits")
                (car body))
  (assert-equal "asm-fn has .globl"
                '(%raw-asm "    .globl proteus_fn_test_add")
                (cadr body))
  (assert-equal "asm-fn has .weak"
                '(%raw-asm "    .weak proteus_fn_test_add")
                (caddr body))
  (assert-equal "asm-fn has .type @function"
                '(%raw-asm "    .type proteus_fn_test_add, @function")
                (cadddr body)))

;; Reset flags
(set-allow-extern-symbols! #f)
(set-module-mode! #f)

(test-end "External Symbols (Issue #607)")
