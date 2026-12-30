;;; =======================================================================
;;; Backend LIR Opcode Registry & 4-Backend Smoke Conformance Test Suite
;;; Issue #1272 / DSN-33-13 Phase B0
;;; =======================================================================

(display "=======================================================\n")
(display " Starting Backend LIR Opcode Conformance Suite (#1272)\n")
(display "=======================================================\n")

(define *boc-total* (cons 0 '()))
(define *boc-passed* (cons 0 '()))

(define (boc-assert name cond)
  (set-car! *boc-total* (+ (car *boc-total*) 1))
  (if cond
      (begin
        (set-car! *boc-passed* (+ (car *boc-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_backend_opcode_conformance assertion failed" name))))

(define (boc-capture-lines thunk)
  (let ((lines (cons '() '())))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (guard (ex (else (set-emit-line-sink! #f) (raise ex)))
      (thunk))
    (set-emit-line-sink! #f)
    (reverse (car lines))))

(define (boc-str-contains? hay needle)
  (let ((hl (string-length hay))
        (nl (string-length needle)))
    (if (> nl hl)
        #f
        (let ((limit (- hl nl)))
          (let loop ((i 0))
            (cond
              ((> i limit) #f)
              ((string=? (substring hay i (+ i nl)) needle) #t)
              (else (loop (+ i 1)))))))))

(define (boc-lines-contain? lines needle)
  (let loop ((ls lines))
    (cond
      ((null? ls) #f)
      ((boc-str-contains? (car ls) needle) #t)
      (else (loop (cdr ls))))))

;;; -----------------------------------------------------------------------
;;; Group 1: SSOT lir_semantics.scm Registry Integrity
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: SSOT lir_semantics.scm Registry Integrity ---\n")

(let* ((specs (all-lir-op-specs))
       (valid-cats '(control-flow call-abi memory arithmetic-logic float-sse2 vector-simd runtime-gc misc))
       (all-specs?
        (let loop ((xs specs))
          (if (null? xs) #t (and (lir-op-spec? (car xs)) (loop (cdr xs))))))
       (all-valid-names?
        (let loop ((xs specs) (seen '()))
          (if (null? xs)
              #t
              (let ((nm (lir-op-spec-name (car xs))))
                (and (symbol? nm)
                     (let ((s (symbol->string nm)))
                       (and (> (string-length s) 1)
                            (char=? (string-ref s 0) #\%)))
                     (not (memq nm seen))
                     (loop (cdr xs) (cons nm seen)))))))
       (all-valid-meta?
        (let loop ((xs specs))
          (if (null? xs)
              #t
              (let ((sp (car xs)))
                (and (memq (lir-op-spec-category sp) valid-cats)
                     (string? (lir-op-spec-syntax sp))
                     (> (string-length (lir-op-spec-syntax sp)) 0)
                     (integer? (lir-op-spec-arity-min sp))
                     (>= (lir-op-spec-arity-min sp) 1)
                     (loop (cdr xs))))))))
  (boc-assert "1.1 (all-lir-op-specs) contains >= 117 opcodes" (>= (length specs) 117))
  (boc-assert "1.2 every entry satisfies lir-op-spec?" all-specs?)
  (boc-assert "1.3 all opcode names are unique %-prefixed symbols" all-valid-names?)
  (boc-assert "1.4 all entries have valid category, syntax, and arity" all-valid-meta?)
  (boc-assert "1.5 lir-op-meta count matches lir-op-spec count (1:1 SSOT)"
              (= (length (all-lir-op-metas)) (length specs)))
  (boc-assert "1.6 every spec has valid side-effect, reads-mode, abi-resources, and meta entry"
              (let loop ((xs specs))
                (if (null? xs)
                    #t
                    (let ((sp (car xs)))
                      (and (lir-op-meta-registered? (lir-op-spec-name sp))
                           (memq (lir-op-spec-side-effect sp) *lir-valid-side-effects*)
                           (symbol? (lir-op-spec-reads-mode sp))
                           (list? (lir-op-spec-abi-resources sp))
                           (loop (cdr xs))))))))

;;; -----------------------------------------------------------------------
;;; Group 2: 4-Backend Core Machine LIR Smoke Emission
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: 4-Backend Core Machine LIR Smoke Emission ---\n")

(let* ((helper-fn
        (lir-make-function
         'boc_arith_helper '(a b) 32
         '((%mov %ret %arg0)
           (%add %ret %arg1)
           (%sub %ret 1)
           (%imul %ret 3)
           (%shl %ret 1)
           (%shr %ret 1)
           (%sar %ret 1)
           (%bit-and %ret 255)
           (%bit-or %ret 1)
           (%bit-xor %ret 2)
           (%store %sp -8 %ret)
           (%load %ret %sp -8)
           (%cmp %ret 0)
           (%jump-cond je .L_boc_zero)
           (%jump .L_boc_done)
           (%label .L_boc_zero)
           (%mov %ret 7)
           (%label .L_boc_done)
           (%return %ret))
         '((lang c99) (abi sysv-abi))))
       (float-fn
        (lir-make-function
         'boc_float_helper '() 16
         '((%fadd %f0 %f1)
           (%fmul %f0 %f2)
           (%fsub %f0 %f1)
           (%return %ret))
         '((lang c99) (abi sysv-abi))))
       (smoke-prog
        (lir-make-program
         '() '()
         (list helper-fn float-fn)
         '(%lir-main
           (frame-size 16)
           (body (%mov %arg0 10)
                 (%mov %arg1 5)
                 (%direct-call boc_arith_helper 0)
                 (%return %ret)))))
       (x86-asm (compile-x86-64-ir smoke-prog 'c-tu))
       (x86-lines (boc-capture-lines (lambda () (emit-x86-asm-program x86-asm 'c-tu))))
       (arm-lines (boc-capture-lines (lambda () (emit-aarch64 smoke-prog 'c-tu))))
       (c-lines (boc-capture-lines (lambda () (emit-c smoke-prog 'c-tu))))
       (scm-lines (boc-capture-lines (lambda () (emit-scheme smoke-prog 'c-tu))))
       (wasm-bv (build-wasm32-module-bv smoke-prog 'none)))
  (boc-assert "2.1 x86-64 emits non-empty assembly with boc_arith_helper"
              (and (pair? x86-lines) (boc-lines-contain? x86-lines "boc_arith_helper:")))
  (boc-assert "2.2 AArch64 emits non-empty assembly with boc_arith_helper"
              (and (pair? arm-lines) (boc-lines-contain? arm-lines "boc_arith_helper:")))
  (boc-assert "2.3 Portable C emits non-empty source with boc_arith_helper"
              (and (pair? c-lines) (boc-lines-contain? c-lines "boc_arith_helper")))
  (boc-assert "2.4 Wasm32 emits valid \\0asm module bytevector"
              (and (bytevector? wasm-bv)
                   (>= (bytevector-length wasm-bv) 8)
                   (= (bytevector-u8-ref wasm-bv 0) 0)
                   (= (bytevector-u8-ref wasm-bv 1) 97)
                   (= (bytevector-u8-ref wasm-bv 2) 115)
                   (= (bytevector-u8-ref wasm-bv 3) 109)))
  (boc-assert "2.5 Scheme backend emits non-empty R7RS source with fn_boc_arith_helper"
              (and (pair? scm-lines) (boc-lines-contain? scm-lines "fn_boc_arith_helper"))))

(display "\n=======================================================\n")
(display " Backend Opcode Conformance Summary: ")
(display (car *boc-passed*))
(display "/")
(display (car *boc-total*))
(display " passed.\n")
(display "=======================================================\n")
(if (not (= (car *boc-passed*) (car *boc-total*)))
    (exit 1))
