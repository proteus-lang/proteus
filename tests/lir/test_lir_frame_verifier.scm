;;; =======================================================================
;;; Unit & Negative Test Suite: Pass 134 Virtual FrameIndex,
;;; Single-Pass Frame Finalization & LIR Stack Verifier (Issue #1280)
;;; Covers:
;;;   1. FrameObject & (%fi id off) resolution (Region A fixed / Region B)
;;;   2. Single-pass disjoint Region A/B/C finalization & hot disp8 ordering
;;;   3. Outgoing call stack args preserved strictly below live locals
;;;   4. Dynamic alloca / balanced %c-sp-adjust / va_list / sret
;;;   5. CWE-400 slot-cap Fail-Closed fallback (> 512 slots)
;;;   6. Fail-Closed LIR-FRAME-001..005 verifier negative tests:
;;;      - LIR-FRAME-001: unfinalized (%fi ...) & malformed frame-layout
;;;      - LIR-FRAME-002: CPython #1259 call shift overlapping live local
;;;      - LIR-FRAME-003: misaligned call shift / %c-sp-adjust
;;;      - LIR-FRAME-004: Gauche #1243 red-zone violation / out-of-frame
;;;      - LIR-FRAME-005: unbalanced %c-sp-adjust at %return / CFG merge
;;;   7. Scheme LIR untouched (eq? invariance)
;;; =======================================================================

(define *fv-pass* 0)
(define *fv-fail* 0)

(define (fv-assert name cond)
  (if cond
      (begin
        (set! *fv-pass* (+ *fv-pass* 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set! *fv-fail* (+ *fv-fail* 1))
        (display "  [FAIL] ") (display name) (newline))))

(define (fv-assert-eq name expected actual)
  (if (equal? expected actual)
      (begin
        (set! *fv-pass* (+ *fv-pass* 1))
        (display "  [PASS] ") (display name) (newline))
      (begin
        (set! *fv-fail* (+ *fv-fail* 1))
        (display "  [FAIL] ") (display name) (newline)
        (display "         expected: ") (write expected) (newline)
        (display "         actual:   ") (write actual) (newline))))

(define *fv-last-errors* (cons '() '()))

(define (fv-verify-fn-ok? fn)
  (let ((saved-report lir-report-error)
        (saved-supp (car *compiler-suppress-diagnostics*)))
    (set-car! *fv-last-errors* '())
    (dynamic-wind
      (lambda ()
        (set-car! *compiler-suppress-diagnostics* #t)
        (set! lir-report-error
              (lambda (msg expr)
                (set-car! *fv-last-errors* (cons (list msg expr) (car *fv-last-errors*)))
                #f)))
      (lambda ()
        (let ((ok (lir-verify-stack-frame-invariants fn)))
          (and ok (null? (car *fv-last-errors*)))))
      (lambda ()
        (set! lir-report-error saved-report)
        (set-car! *compiler-suppress-diagnostics* saved-supp)))))

(define (fv-verify-fn-fails-code? fn expected-code)
  (let ((saved-report lir-report-error)
        (saved-supp (car *compiler-suppress-diagnostics*)))
    (set-car! *fv-last-errors* '())
    (dynamic-wind
      (lambda ()
        (set-car! *compiler-suppress-diagnostics* #t)
        (set! lir-report-error
              (lambda (msg expr)
                (set-car! *fv-last-errors* (cons (list msg expr) (car *fv-last-errors*)))
                #f)))
      (lambda ()
        (let ((ok (lir-verify-stack-frame-invariants fn))
              (errs (car *fv-last-errors*)))
          (and (not ok)
               (let loop ((es errs))
                 (and (pair? es)
                      (or (let* ((msg (car (car es)))
                                 (len (string-length msg))
                                 (clen (string-length expected-code)))
                            (let sl ((i 0))
                              (and (<= (+ i clen) len)
                                   (or (string=? (substring msg i (+ i clen)) expected-code)
                                       (sl (+ i 1))))))
                          (loop (cdr es))))))))
      (lambda ()
        (set! lir-report-error saved-report)
        (set-car! *compiler-suppress-diagnostics* saved-supp)))))

(define (fv-make-c99-fn name fsz body extra-attrs)
  (append (list '%lir-function name '(params ()) (list 'frame-size fsz) (cons 'body body))
          (cons '(lang c99) (cons '(abi sysv-abi) extra-attrs))))

(define (fv-contains-sym? tree sym)
  (cond
    ((eq? tree sym) #t)
    ((not (pair? tree)) #f)
    (else (or (fv-contains-sym? (car tree) sym)
              (fv-contains-sym? (cdr tree) sym)))))

(display "=======================================================\n")
(display " Starting Virtual FrameIndex & Stack Verifier Suite (#1280)\n")
(display "=======================================================\n")

(enable-verifier!)
(set-verifier-strict! #f)

(let ((prev-c99 (car *lir-c99-mode*)))
  (dynamic-wind
    (lambda ()
      (set-car! *lir-c99-mode* #t))
    (lambda ()
      ;; ------------------------------------------------------------------
      ;; Group 1: FrameObject & (%fi id off) resolution
      ;; ------------------------------------------------------------------
      (display "\n--- Group 1: FrameObject & (%fi id off) Resolution ---\n")
      (let* ((fobjs (list (lir-make-frame-obj 0 'aggregate 16 16 #t)
                          (lir-make-frame-obj 1 'local 8 8 #f)))
             (fn-fi (fv-make-c99-fn
                     'fi_demo
                     16
                     '((%mov (%fi 0 0) %arg0)
                       (%mov (%fi 1 0) %arg1)
                       (%mov %ret (%fi 1 0))
                       (%return))
                     (list (list 'frame-objects fobjs))))
             (fin (lir-finalize-frame-fn fn-fi #f)))
        (fv-assert "1.1 resolved body contains zero %fi operands"
                   (not (fv-contains-sym? (lir-func-body fin) '%fi)))
        (fv-assert "1.2 frame-objects clause stripped after finalization"
                   (null? (lir-func-frame-objects fin)))
        (fv-assert "1.3 frame-layout metadata attached"
                   (list? (lir-func-frame-layout fin)))
        (fv-assert "1.4 finalized %fi function passes stack verifier"
                   (fv-verify-fn-ok? fin))
        (fv-assert-eq "1.5 leaf <=128B function marked red-zone-safe? #t"
                      #t
                      (lir-frame-layout-ref (lir-func-frame-layout fin) 'red-zone-safe? #f)))

      ;; ------------------------------------------------------------------
      ;; Group 2: Disjoint Region A/B/C Finalization & Coloring Reuse
      ;; ------------------------------------------------------------------
      (display "\n--- Group 2: Disjoint Regions & Coloring Reuse ---\n")
      (let* ((fn-color (fv-make-c99-fn
                        'color_demo
                        64
                        '((%store %sp -16 %arg0)
                          (%load %ret %sp -16)
                          (%store %sp -24 %arg1)
                          (%load %ret %sp -24)
                          (%store %sp -32 %arg2)
                          (%load %ret %sp -32)
                          (%direct-call helper 24 #f 0)
                          (%return))
                        '()))
             (fin (lir-finalize-frame-fn fn-color #t))
             (lay (lir-func-frame-layout fin)))
        (fv-assert "2.1 non-interfering slots compacted to smaller total-size"
                   (<= (lir-frame-layout-ref lay 'total-size 999) 32))
        (fv-assert "2.2 non-leaf function marked red-zone-safe? #f"
                   (not (lir-frame-layout-ref lay 'red-zone-safe? #t)))
        (fv-assert "2.3 call shift covers local-end with SysV alignment (shift % 16 == 8)"
                   (let ((ms (lir-frame-layout-ref lay 'max-call-shift 0))
                         (le (lir-frame-layout-ref lay 'local-end 999)))
                     (and (>= ms le) (= (modulo ms 16) 8))))
        (fv-assert "2.4 finalized colored function passes stack verifier"
                   (fv-verify-fn-ok? fin)))

      ;; ------------------------------------------------------------------
      ;; Group 3: Outgoing Stack Args Strictly Below Live Locals
      ;; ------------------------------------------------------------------
      (display "\n--- Group 3: Outgoing Stack Args & Live Locals ---\n")
      (let* ((fn-args (fv-make-c99-fn
                       'args_demo
                       48
                       '((%store %sp -16 %arg0)
                         (%store %sp -40 %arg1)
                         (%c-call ext_many 40 #f 0)
                         (%load %ret %sp -16)
                         (%return))
                       '()))
             (fin (lir-finalize-frame-fn fn-args #t))
             (lay (lir-func-frame-layout fin)))
        (fv-assert "3.1 outgoing stack-arg store at -40 preserved"
                   (let has-40? ((xs (lir-func-body fin)))
                     (and (pair? xs)
                          (or (equal? (car xs) '(%store %sp -40 %arg1))
                              (has-40? (cdr xs))))))
        (fv-assert "3.2 call shift >= 40 and passes verifier"
                   (and (>= (lir-frame-layout-ref lay 'max-call-shift 0) 40)
                        (fv-verify-fn-ok? fin))))

      ;; ------------------------------------------------------------------
      ;; Group 4: Dynamic alloca + Balanced %c-sp-adjust & Inline Asm
      ;; ------------------------------------------------------------------
      (display "\n--- Group 4: Dynamic alloca / Balanced %c-sp-adjust / Inline Asm ---\n")
      (let* ((fn-alloca (fv-make-c99-fn
                         'alloca_demo
                         32
                         '((%c-alloca %tmp0 %arg0)
                           (%c-sp-adjust -16)
                           (%c-call ext_fn 0 #f 0)
                           (%c-sp-adjust 16)
                           (%return))
                         '()))
             (fin-a (lir-finalize-frame-fn fn-alloca #t))
             (fn-asm (fv-make-c99-fn
                      'asm_demo
                      16
                      '((%store %sp -16 %arg0)
                        (%inline-asm "nop" (:outputs ()) (:inputs ()) (:clobbers ()) (:volatile? #t))
                        (%load %ret %sp -16)
                        (%return))
                      '()))
             (fin-m (lir-finalize-frame-fn fn-asm #t)))
        (fv-assert "4.1 has-alloca? recorded in frame-layout"
                   (lir-frame-layout-ref (lir-func-frame-layout fin-a) 'has-alloca? #f))
        (fv-assert "4.2 balanced %c-sp-adjust passes verifier"
                   (fv-verify-fn-ok? fin-a))
        (fv-assert "4.3 %inline-asm marks red-zone-safe? #f"
                   (not (lir-frame-layout-ref (lir-func-frame-layout fin-m) 'red-zone-safe? #t)))
        (fv-assert "4.4 %inline-asm function passes verifier"
                   (fv-verify-fn-ok? fin-m)))

      ;; ------------------------------------------------------------------
      ;; Group 5: CWE-400 Slot-Cap Fail-Closed Fallback (> 512 slots)
      ;; ------------------------------------------------------------------
      (display "\n--- Group 5: CWE-400 Slot-Cap Fallback ---\n")
      (let* ((many-insts
              (let loop ((i 0) (acc '((%return))))
                (if (>= i 520)
                    acc
                    (loop (+ i 1)
                          (cons (list '%store '%sp (- -16 (* i 8)) '%arg0) acc)))))
             (fn-big (fv-make-c99-fn 'big_slots 4208 many-insts '()))
             (fin-b (lir-finalize-frame-fn fn-big #t)))
        (fv-assert "5.1 >512 slots falls back safely without crashing or overlapping"
                   (fv-verify-fn-ok? fin-b))
        (fv-assert "5.2 fallback preserves full frame-size >= 4176"
                   (>= (lir-func-frame-size fin-b) 4176)))

      ;; ------------------------------------------------------------------
      ;; Group 6: Fail-Closed Negative Verifier Tests (LIR-FRAME-001..005)
      ;; ------------------------------------------------------------------
      (display "\n--- Group 6: Fail-Closed LIR-FRAME-001..005 Negative Tests ---\n")
      (fv-assert "6.1 LIR-FRAME-001 rejects unfinalized (%fi 0 0)"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_fi 16 '((%mov (%fi 0 0) %arg0) (%return)) '())
                  "LIR-FRAME-001"))
      (fv-assert "6.2 LIR-FRAME-001 rejects malformed (frame-layout ...)"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_fl 16 '((%return)) '((frame-layout ((total-size "oops")))))
                  "LIR-FRAME-001"))
      (fv-assert "6.3 LIR-FRAME-002 rejects call shift overlapping live local (#1259)"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_ovl 48
                                  '((%store %sp -40 %arg0)
                                    (%direct-call symtable_callee 24 #f 0)
                                    (%load %ret %sp -40)
                                    (%return))
                                  '())
                  "LIR-FRAME-002"))
      (fv-assert "6.4 LIR-FRAME-002 rejects layout local-end > max-call-shift"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_lay_ovl 48
                                  '((%return))
                                  '((frame-layout ((total-size 48) (local-end 40) (max-call-shift 24)))))
                  "LIR-FRAME-002"))
      (fv-assert "6.5 LIR-FRAME-003 rejects misaligned call shift = 16"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_align_sh 32
                                  '((%direct-call helper 16 #f 0) (%return))
                                  '())
                  "LIR-FRAME-003"))
      (fv-assert "6.6 LIR-FRAME-003 rejects misaligned %c-sp-adjust 8"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_align_adj 32
                                  '((%c-alloca %tmp0 %arg0) (%c-sp-adjust -8) (%c-sp-adjust 8) (%return))
                                  '())
                  "LIR-FRAME-003"))
      (fv-assert "6.7 LIR-FRAME-004 rejects red-zone violation < -128 with frame-size 0 (#1243)"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_rz 0
                                  '((%store %sp -136 %arg0) (%return))
                                  '())
                  "LIR-FRAME-004"))
      (fv-assert "6.8 LIR-FRAME-004 rejects out-of-frame access below -frame-size"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_oof 16
                                  '((%store %sp -32 %arg0) (%return))
                                  '())
                  "LIR-FRAME-004"))
      (fv-assert "6.9 LIR-FRAME-005 rejects unbalanced %c-sp-adjust at %return"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_sp_ret 32
                                  '((%c-alloca %tmp0 %arg0) (%c-sp-adjust -16) (%return))
                                  '())
                  "LIR-FRAME-005"))
      (fv-assert "6.10 LIR-FRAME-005 rejects conflicting %c-sp-adjust at label merge"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_sp_mrg 32
                                  '((%c-alloca %tmp0 %arg0)
                                    (%c-sp-adjust -16)
                                    (%direct-jump .L_m)
                                    (%label .L_alt)
                                    (%direct-jump .L_m)
                                    (%label .L_m)
                                    (%return))
                                  '())
                  "LIR-FRAME-005"))
      (fv-assert "6.11 LIR-FRAME-002 allows reused dead outgoing arg slot across smaller call shift"
                 (fv-verify-fn-ok?
                  (fv-make-c99-fn 'ok_reuse_arg 64
                                  '((%store %sp -48 %arg0)
                                    (%store %sp -40 %arg1)
                                    (%direct-call call_many 56 #f 0)
                                    (%direct-call call_few 24 #f 0)
                                    (%store %sp -48 %arg2)
                                    (%load %ret %sp -48)
                                    (%return))
                                  '())))
      (fv-assert "6.12 LIR-FRAME-002 rejects live slot carried across loop backedge into smaller call shift"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_loop_ovl 48
                                  '((%store %sp -40 %arg0)
                                    (%label .L_lp)
                                    (%direct-call loop_callee 24 #f 0)
                                    (%load %ret %sp -40)
                                    (%jump-if-not-zero .L_lp)
                                    (%return))
                                  '())
                  "LIR-FRAME-002"))
      (fv-assert "6.13 LIR-FRAME-002 allows split 4B+4B stores covering 8B load across call"
                 (fv-verify-fn-ok?
                  (fv-make-c99-fn 'ok_split_kill 64
                                  '((%direct-call helper 24 #f 0)
                                    (%store-typed f32 %sp -48 %f0)
                                    (%store-typed f32 %sp -44 %f1)
                                    (%load %ret %sp -48)
                                    (%return))
                                  '())))
      (fv-assert "6.14 LIR-FRAME-002 rejects partial 4B store leaving upper 4B live across call"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_partial_kill 64
                                  '((%direct-call helper 24 #f 0)
                                    (%store-typed f32 %sp -48 %f0)
                                    (%load %ret %sp -48)
                                    (%return))
                                  '())
                  "LIR-FRAME-002"))

      ;; ------------------------------------------------------------------
      ;; Group 7: Scheme LIR Untouched (eq? Invariance)
      ;; ------------------------------------------------------------------
      (display "\n--- Group 7: Scheme LIR Untouched ---\n")
      (let ((scm-fn '(%lir-function scm_id (params (x)) (frame-size 16)
                        (body (%store %sp -8 %arg0) (%load %ret %sp -8) (%return)))))
        (fv-assert "7.1 lir-finalize-frame-fn returns Scheme fn eq? unchanged"
                   (eq? scm-fn (lir-finalize-frame-fn scm-fn #t))))

      ;; ------------------------------------------------------------------
      ;; Group 8: Frozen Slot-Type Metadata & Single-Scan Cache (#1391)
      ;; ------------------------------------------------------------------
      (display "\n--- Group 8: Frozen Slot-Type Metadata & Rescan Elimination (#1391) ---\n")
      (let* ((fobjs-typed (list (lir-make-typed-frame-obj 0 'local 8 8 #f 'i32 '(safe-int frozen))
                                (lir-make-typed-frame-obj 1 'local 8 8 #f 'f64 '(safe-float frozen))))
             (stypes '((-8 i32 (safe-int frozen))
                       (-16 f64 (safe-float frozen))))
             (fn-meta (fv-make-c99-fn
                       'meta_demo
                       32
                       '((%store-typed i32 %sp -8 %arg0)
                         (%store-typed f64 %sp -16 %f0)
                         (%load-typed i32 %ret %sp -8)
                         (%load-typed f64 %f1 %sp -16)
                         (%return))
                       (list (list 'frame-objects fobjs-typed)
                             (list 'slot-types stypes))))
             (_ (reset-lir-slot-scan-stats!))
             (valid-before? (lir-valid-function? fn-meta '()))
             (fin (lir-finalize-frame-fn fn-meta #t))
             (st-meta (lir-slot-scan-stats)))
        (fv-assert "8.1a typed FrameObj & (slot-types ...) pass LIR-FRAME-001 validation"
                   valid-before?)
        (fv-assert "8.1b lir-finalize-frame-fn strips resolved frame-objects and slot-types"
                   (and (null? (lir-func-frame-objects fin))
                        (null? (lir-func-slot-types fin))
                        (fv-verify-fn-ok? fin)))
        (fv-assert "8.1c explicit frozen (slot-types ...) causes 0 raw inst scans"
                   (and (= (cdr (assq 'raw-scans st-meta)) 0)
                        (> (cdr (assq 'cache-hits st-meta)) 0))))

      ;; 8.2 Fail-Closed LIR-FRAME-001 rejection for malformed slot-types / FrameObj
      (fv-assert "8.2a LIR-FRAME-001 rejects malformed (slot-types ...) machine type"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_st_mty 16 '((%return))
                                  '((slot-types ((-8 bogus-mty (safe-int))))))
                  "LIR-FRAME-001"))
      (fv-assert "8.2b LIR-FRAME-001 rejects non-negative offset in (slot-types ...)"
                 (fv-verify-fn-fails-code?
                  (fv-make-c99-fn 'bad_st_pos 16 '((%return))
                                  '((slot-types ((8 i32 (safe-int))))))
                  "LIR-FRAME-001"))
      (let ((decl-err?
             (let ((saved lir-report-error)
                   (errs (cons '() '())))
               (dynamic-wind
                 (lambda ()
                   (set! lir-report-error (lambda (m e) (set-car! errs (cons m (car errs))) #f)))
                 (lambda ()
                   (let ((ok (lir-valid-function?
                              (fv-make-c99-fn 'bad_fo_mty 16 '((%return))
                                              '((frame-objects ((0 local 8 8 #f invalid-mty)))))
                              '())))
                     (and (not ok) (pair? (car errs)))))
                 (lambda () (set! lir-report-error saved))))))
        (fv-assert "8.2c LIR-FRAME-001 rejects typed FrameObj with invalid machine type"
                   decl-err?))

      ;; 8.3 Full peephole+regalloc+finalize pipeline scans <= 1x without explicit slot-types
      ;;     and 0x when (slot-types ...) is already frozen from MIR->Mach lowering
      (let* ((prog-unannot
              (list '%lir-program
                    '(strings ())
                    '(stackmaps ())
                    (list '%lir-functions
                          (fv-make-c99-fn
                           'pipe_no_st
                           48
                           '((%store-typed i32 %sp -16 %arg0)
                             (%store-typed f64 %sp -24 %f0)
                             (%store %sp -32 %arg1)
                             (%direct-call helper 40 #f 0)
                             (%load-typed i32 %tmp0 %sp -16)
                             (%load-typed f64 %f2 %sp -24)
                             (%add %tmp0 %ret)
                             (%mov %ret %tmp0)
                             (%return))
                           '()))
                    '(%lir-main (frame-size 0) (body (%return)) (lang scheme) (abi scheme-fast))))
             (_r1 (reset-lir-slot-scan-stats!))
             (opt1 (lir-peephole-optimize prog-unannot))
             (st1 (lir-slot-scan-stats))
             (prog-annot
              (list '%lir-program
                    '(strings ())
                    '(stackmaps ())
                    (list '%lir-functions
                          (fv-make-c99-fn
                           'pipe_with_st
                           48
                           '((%store-typed i32 %sp -16 %arg0)
                             (%store-typed f64 %sp -24 %f0)
                             (%store %sp -32 %arg1)
                             (%direct-call helper 40 #f 0)
                             (%load-typed i32 %tmp0 %sp -16)
                             (%load-typed f64 %f2 %sp -24)
                             (%add %tmp0 %ret)
                             (%mov %ret %tmp0)
                             (%return))
                           '((slot-types ((-16 i32 (safe-int frozen))
                                          (-24 f64 (safe-float frozen)))))))
                    '(%lir-main (frame-size 0) (body (%return)) (lang scheme) (abi scheme-fast))))
             (_r2 (reset-lir-slot-scan-stats!))
             (opt2 (lir-peephole-optimize prog-annot))
             (st2 (lir-slot-scan-stats))
             (fn1 (cadr (assq '%lir-functions (cdr opt1))))
             (fn2 (cadr (assq '%lir-functions (cdr opt2)))))
        (fv-assert "8.3a pipeline scans unannotated C99 fn <= 1x with cache hits"
                   (and (<= (cdr (assq 'raw-scans st1)) 1)
                        (> (+ (cdr (assq 'int-queries st1))
                              (cdr (assq 'float-queries st1)))
                           1)
                        (> (cdr (assq 'cache-hits st1)) 0)))
        (fv-assert "8.3b pipeline scans frozen (slot-types ...) C99 fn 0x"
                   (and (= (cdr (assq 'raw-scans st2)) 0)
                        (> (cdr (assq 'cache-hits st2)) 0)))
        (fv-assert "8.3c annotated and unannotated pipelines produce identical lowered bodies"
                   (equal? (cdr (cddr fn1)) (cdr (cddr fn2)))))

      ;; 8.4 Direct L_lir_mach fallback without freeze scope stays accurate across mutations
      (let* ((b-int '((%store-typed i32 %sp -8 %arg0) (%load-typed i32 %ret %sp -8) (%return)))
             (b-mix '((%store-typed i32 %sp -8 %arg0) (%store %sp -8 %arg0) (%return)))
             (_ (lir-invalidate-slot-cache!))
             (r1 (lir-c99-safe-typed-int-slots b-int '()))
             (r2 (lir-c99-safe-typed-int-slots b-mix '())))
        (fv-assert "8.4 direct L_lir_mach fallback returns safe w32 then empty when mutated"
                   (and (equal? r1 '((-8 . w32)))
                        (null? r2)))))
    (lambda ()
      (set-car! *lir-c99-mode* prev-c99))))

(display "\n=======================================================\n")
(display " Virtual FrameIndex & Stack Verifier: ")
(display *fv-pass*) (display " passed, ") (display *fv-fail*) (display " failed\n")
(display "=======================================================\n")
(if (> *fv-fail* 0) (exit 1))
