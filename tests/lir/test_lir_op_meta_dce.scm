;;; =======================================================================
;;; Test Suite: Lightweight LIR Opcode Metadata SSOT & Mark-and-Sweep DCE
;;; Issue #1402 / DSN-33-15 §6 (Phase D1)
;;; =======================================================================

(display "=======================================================\n")
(display " Starting LIR Op Meta SSOT & Mark-and-Sweep Suite (#1402)\n")
(display "=======================================================\n")

(define *lom-total* (cons 0 '()))
(define *lom-passed* (cons 0 '()))

(define (lom-assert name cond)
  (set-car! *lom-total* (+ (car *lom-total*) 1))
  (if cond
      (begin
        (set-car! *lom-passed* (+ (car *lom-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_lir_op_meta_dce assertion failed" name))))

;;; Group 1: SSOT Bijection & Coverage
(display "\n--- Group 1: SSOT Bijection & Coverage ---\n")
(let ((metas (all-lir-op-metas))
      (specs (all-lir-op-specs)))
  (lom-assert "1.1 exact 172 metadata entries registered" (= (length metas) 172))
  (lom-assert "1.2 metadata count matches lir_semantics specs" (= (length metas) (length specs)))
  (lom-assert "1.3 %global-set!, %atomic-cas! and %osal-* registered"
              (and (lir-op-meta-registered? '%global-set!)
                   (lir-op-meta-registered? '%atomic-cas!)
                   (lir-op-meta-registered? '%osal-io-open)
                   (lir-op-meta-registered? '%osal-poll-wait))))

;;; Group 2: Fail-Closed Negative Cases
(display "\n--- Group 2: Fail-Closed Negative Cases ---\n")
(lom-assert "2.1 unknown opcode side-effect is 'barrier"
            (eq? (lir-op-side-effect '(%unknown-future-op %ret %arg0)) 'barrier))
(lom-assert "2.2 unknown opcode is NOT pure"
            (not (lir-op-pure? '(%unknown-future-op %ret %arg0))))
(lom-assert "2.3 unknown opcode abi-resources is all resources"
            (equal? (lir-op-abi-resources '(%unknown-future-op %ret %arg0))
                    *lir-abi-all-resources*))
(lom-assert "2.4 unknown opcode flags-effect is 'clobber-all"
            (eq? (lir-op-meta-flags-effect-of '(%unknown-future-op %ret %arg0)) 'clobber-all))
(lom-assert "2.5 %inline-asm is Fail-Closed barrier & all resources"
            (and (eq? (lir-op-side-effect '(%inline-asm "nop")) 'barrier)
                 (not (lir-op-pure? '(%inline-asm "nop")))
                 (equal? (lir-op-abi-resources '(%inline-asm "nop"))
                         *lir-abi-all-resources*)))
(lom-assert "2.6 malformed non-pair instruction is Fail-Closed barrier"
            (and (eq? (lir-op-side-effect 42) 'barrier)
                 (not (lir-op-pure? 42))))

;;; Group 3: Trap / Memory / GC Safety Classifications
(display "\n--- Group 3: Trap / Memory / GC Safety Classifications ---\n")
(for-each
 (lambda (op)
   (lom-assert (string-append "3.trap " (symbol->string op) " is 'trap & non-pure")
               (and (eq? (lir-op-side-effect op) 'trap)
                    (not (lir-op-pure? op)))))
 '(%idiv %udiv %urem %fdiv %vdiv-f64x2 %raise %c-unreachable))

(lom-assert "3.gc %store is write-mem with mem resource"
            (and (eq? (lir-op-side-effect '%store) 'write-mem)
                 (lir-op-uses-resource? '%store 'mem)
                 (not (lir-op-pure? '%store))))
(lom-assert "3.gc %alloc / %managed-alloc use mem & heap"
            (and (lir-op-uses-resource? '%alloc 'mem)
                 (lir-op-uses-resource? '%alloc 'heap)
                 (lir-op-uses-resource? '%managed-alloc 'heap)
                 (not (lir-op-pure? '%alloc))))
(lom-assert "3.gc %managed-write-barrier & %safepoint-poll are barrier"
            (and (eq? (lir-op-side-effect '%managed-write-barrier) 'barrier)
                 (eq? (lir-op-side-effect '%safepoint-poll) 'barrier)))
(lom-assert "3.tls %c-tls-addr uses tls resource"
            (lir-op-uses-resource? '%c-tls-addr 'tls))

;;; Group 4: Reads / Writes / Pure Classifications
(display "\n--- Group 4: Reads / Writes / Pure Classifications ---\n")
(lom-assert "4.1 %mov reads op2 and writes op1"
            (and (lir-op-pure? '(%mov %ret %arg0))
                 (equal? (lir-op-reads '(%mov %ret %arg0)) '(%arg0))
                 (equal? (lir-op-meta-writes '(%mov %ret %arg0)) '(%ret))
                 (null? (lir-op-abi-resources '(%mov %ret %arg0)))))
(lom-assert "4.2 %add 2-addr vs 3-addr reads"
            (and (equal? (lir-op-reads '(%add %ret %arg0)) '(%ret %arg0))
                 (equal? (lir-op-reads '(%add %ret %arg0 %arg1)) '(%arg0 %arg1))
                 (lir-op-uses-resource? '%add 'flags)))
(lom-assert "4.3 %add-overflow writes op1-op2, reads op3-op4"
            (and (lir-op-pure? '(%add-overflow %ret %tmp0 %arg0 %arg1))
                 (equal? (lir-op-meta-writes '(%add-overflow %ret %tmp0 %arg0 %arg1)) '(%ret %tmp0))
                 (equal? (lir-op-reads '(%add-overflow %ret %tmp0 %arg0 %arg1)) '(%arg0 %arg1))))
(lom-assert "4.4 %fadd uses fregs, %cmp uses flags"
            (and (lir-op-uses-resource? '%fadd 'fregs)
                 (not (lir-op-uses-resource? '%fadd 'mem))
                 (lir-op-uses-resource? '%cmp 'flags)
                 (null? (lir-op-meta-writes '(%cmp %arg0 %arg1)))))
(lom-assert "4.5 %set-boolean reads no operands & uses flags"
            (and (null? (lir-op-reads '(%set-boolean %ret eq)))
                 (equal? (lir-op-meta-writes '(%set-boolean %ret eq)) '(%ret))
                 (lir-op-uses-resource? '%set-boolean 'flags)))
(lom-assert "4.6 %load-typed reads op3 & writes op2"
            (and (equal? (lir-op-reads '(%load-typed i32 %ret %arg0 8)) '(%arg0))
                 (equal? (lir-op-meta-writes '(%load-typed i32 %ret %arg0 8)) '(%ret))))

;;; Group 5: Generic Mark-and-Sweep Worklist & Program ABI Resources
(display "\n--- Group 5: Mark-and-Sweep Worklist & Program ABI Resources ---\n")
(let* ((graph '((a . (b c)) (b . (d)) (c . (a d)) (d . ()) (dead . (dead2)) (dead2 . ())))
       (reached (lir-dce-mark-sweep-worklist
                 '(a)
                 (lambda (n)
                   (let ((e (assq n graph)))
                     (if e (cdr e) '()))))))
  (lom-assert "5.1 worklist reaches a, b, c, d with cycle"
              (and (memq 'a reached) (memq 'b reached) (memq 'c reached) (memq 'd reached)
                   (= (length reached) 4)))
  (lom-assert "5.2 worklist excludes unreachable dead nodes"
              (and (not (memq 'dead reached))
                   (not (memq 'dead2 reached)))))

(let ((pure-prog '(%lir-program
                   (%lir-main (frame 0) (body (%mov %ret 1) (%add %ret 2) (%return %ret)))))
      (fp-prog '(%lir-program
                 (%lir-main (frame 0) (body (%fmov (%freg 0) (%freg 1)) (%fadd (%freg 0) (%freg 2)) (%return %ret)))))
      (mem-prog '(%lir-program
                  (%lir-main (frame 0) (body (%load %ret %arg0 0) (%return %ret)))))
      (asm-prog '(%lir-program
                  (%lir-main (frame 0) (body (%inline-asm "nop") (%return %ret))))))
  (lom-assert "5.3 pure-prog uses flags only (no mem/heap/fregs)"
              (let ((rs (backend-program-abi-resources pure-prog)))
                (and (memq 'flags rs) (not (memq 'mem rs)) (not (memq 'heap rs)) (not (memq 'fregs rs)))))
  (lom-assert "5.4 fp-prog uses fregs (no mem/heap)"
              (let ((rs (backend-program-abi-resources fp-prog)))
                (and (memq 'fregs rs) (not (memq 'mem rs)) (not (memq 'heap rs)))))
  (lom-assert "5.5 mem-prog uses mem"
              (memq 'mem (backend-program-abi-resources mem-prog)))
  (lom-assert "5.6 asm-prog fails closed to all resources"
              (equal? (backend-program-abi-resources asm-prog) *lir-abi-all-resources*)))

(display "\n=======================================================\n")
(display " Summary: ")
(display (car *lom-passed*))
(display "/")
(display (car *lom-total*))
(display " PASSED\n")
(display "=======================================================\n")
