;;; =======================================================================
;;; Test Suite: Unified Single-Pass ProgramFacts & Declarative Runtime Graph
;;; Issue #1403 / DSN-33-15 §6 (Phase D2)
;;; =======================================================================

(display "=============================================================\n")
(display " Starting ProgramFacts & Declarative Runtime Dep Graph (#1403)\n")
(display "=============================================================\n")

(define *pf-total* (cons 0 '()))
(define *pf-passed* (cons 0 '()))

(define (pf-assert name cond)
  (set-car! *pf-total* (+ (car *pf-total*) 1))
  (if cond
      (begin
        (set-car! *pf-passed* (+ (car *pf-passed*) 1))
        (display "  [PASS] ")
        (display name)
        (newline))
      (begin
        (display "  [FAIL] ")
        (display name)
        (newline)
        (error "test_program_facts_and_dep_graph assertion failed" name))))

(define (pf-memq? x xs)
  (if (memq x xs) #t #f))

;;; Group 1: Pure Integer Program
(display "\n--- Group 1: Pure Integer Program ---\n")
(let* ((prog '(%lir-program
               (%lir-functions
                (func add_one (frame 0)
                  (body
                   (%add %arg0 4)
                   (%mov %ret %arg0)
                   (%return %ret))))
               (%lir-main (frame 0)
                 (body
                  (%mov %arg0 40)
                  (%direct-call add_one)
                  (%return %ret)))))
       (pf (backend-analyze-program-facts prog)))
  (pf-assert "1.1 program-facts? predicate" (program-facts? pf))
  (pf-assert "1.2 has-asm? is #f" (not (pf-has-asm? pf)))
  (pf-assert "1.3 uses-mem? is #f" (not (pf-uses-mem? pf)))
  (pf-assert "1.4 uses-heap? is #f" (not (pf-uses-heap? pf)))
  (pf-assert "1.5 uses-sp? is #f" (not (pf-uses-sp? pf)))
  (pf-assert "1.6 uses-tls? is #f" (not (pf-uses-tls? pf)))
  (pf-assert "1.7 uses-fregs? is #f" (not (pf-uses-fregs? pf)))
  (pf-assert "1.8 uses-flags? is #f (no branch/cmp reads flags), abi-resources has flags"
             (and (not (pf-uses-flags? pf))
                  (pf-memq? 'flags (pf-abi-resources pf))))
  (pf-assert "1.9 features all #f" (equal? (pf-features pf) '(#f #f #f #f #f #f)))
  (pf-assert "1.10 direct-callees contains add_one" (equal? (pf-direct-callees pf) '(add_one)))
  (pf-assert "1.11 foreign-callees is empty" (null? (pf-foreign-callees pf)))
  (pf-assert "1.12 abi-resources excludes fregs/heap/tls/sp"
             (and (not (pf-memq? 'fregs (pf-abi-resources pf)))
                  (not (pf-memq? 'heap (pf-abi-resources pf)))
                  (not (pf-memq? 'tls (pf-abi-resources pf)))
                  (not (pf-memq? 'sp (pf-abi-resources pf))))))

;;; Group 2: FP / SIMD, libm, and Condition Codes
(display "\n--- Group 2: FP / SIMD, libm & Condition Codes ---\n")
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame 0)
                 (body
                  (%fadd %xmm0 %xmm1)
                  (%vadd-f64x2 %xmm2 %xmm3)
                  (%fcmp %xmm0 %xmm2)
                  (%jump-cond jlt L_done)
                  (%set-boolean %ret eq)
                  (%setb %arg0)
                  (%c-call sqrt %xmm0)
                  (%label L_done)
                  (%return %ret)))))
       (pf (backend-analyze-program-facts prog))
       (feats (pf-features pf))
       (cc (pf-cc-uses pf)))
  (pf-assert "2.1 uses-fregs? is #t" (pf-uses-fregs? pf))
  (pf-assert "2.2 uses-flags? is #t" (pf-uses-flags? pf))
  (pf-assert "2.3 fp? and libm? are #t" (and (list-ref feats 0) (list-ref feats 1)))
  (pf-assert "2.4 setjmp? and bitop? are #f" (and (not (list-ref feats 2)) (not (list-ref feats 5))))
  (pf-assert "2.5 cc-uses has fcmp? = #t and count = 3"
             (and (list-ref cc 0) (= (list-ref cc 1) 3)))
  (pf-assert "2.6 cc-uses records jlt, eq, setb in order"
             (equal? (list-ref cc 2) '(jlt eq setb)))
  (pf-assert "2.7 foreign-callees contains sqrt" (equal? (pf-foreign-callees pf) '(sqrt)))
  (pf-assert "2.8 uses-tls? is #t due to %c-call" (pf-uses-tls? pf)))

;;; Group 3: Globals (Write-Only vs Read-Write) & TLS
(display "\n--- Group 3: Globals & TLS ---\n")
(let* ((prog '(%lir-program
               (data ((tdata t_slot 8 (u64 1))))
               (%lir-functions)
               (%lir-main (frame 0)
                 (body
                  (%global-set! g_wo %arg0)
                  (%global-set! g_rw %arg0)
                  (%global-ref %ret g_rw)
                  (%c-tls-addr %arg1 t_slot)
                  (%return %ret)))))
       (pf (backend-analyze-program-facts prog)))
  (pf-assert "3.1 all-gvars contains g_wo and g_rw"
             (equal? (pf-all-gvars pf) '(g_wo g_rw)))
  (pf-assert "3.2 write-only-gvars is (g_wo)"
             (equal? (pf-write-only-gvars pf) '(g_wo)))
  (pf-assert "3.3 read-gvars contains g_rw and t_slot"
             (and (pf-memq? 'g_rw (pf-read-gvars pf))
                  (pf-memq? 't_slot (pf-read-gvars pf))))
  (pf-assert "3.4 uses-tls? and uses-mem? are #t"
             (and (pf-uses-tls? pf) (pf-uses-mem? pf)))
  (pf-assert "3.5 uses-heap? is #f" (not (pf-uses-heap? pf))))

;;; Group 4: External %direct-call & Per-Backend Scalar Allowlist
(display "\n--- Group 4: External %direct-call & Scalar Allowlist ---\n")
(let* ((prog-safe '(%lir-program
                    (%lir-functions)
                    (%lir-main (frame 0)
                      (body
                       (%direct-call proteus_write_char)
                       (%direct-call __proteus_slow_add)
                       (%return %ret)))))
       (pf-safe (backend-analyze-program-facts prog-safe))
       (mu-strict (backend-pf-mem-usage pf-safe '() '() #f))
       (mu-allow (backend-pf-mem-usage pf-safe '() '(proteus_write_char) #f))
       (prog-ext '(%lir-program
                   (%lir-functions)
                   (%lir-main (frame 0)
                     (body
                      (%direct-call unknown_external_fn)
                      (%return %ret)))))
       (pf-ext (backend-analyze-program-facts prog-ext))
       (mu-ext (backend-pf-mem-usage pf-ext '() '(proteus_write_char) #f)))
  (pf-assert "4.1 standalone pf-uses-heap? is #t without allowlist"
             (pf-uses-heap? pf-safe))
  (pf-assert "4.2 strict backend-pf-mem-usage marks heap #t"
             (list-ref mu-strict 1))
  (pf-assert "4.3 allowlisted proteus_write_char + slow helper keeps heap #f"
             (and (not (list-ref mu-allow 0))
                  (not (list-ref mu-allow 1))
                  (not (list-ref mu-allow 2))))
  (pf-assert "4.4 unknown external call forces mem/heap/sp #t"
             (and (list-ref mu-ext 0)
                  (list-ref mu-ext 1)
                  (list-ref mu-ext 2))))

;;; Group 5: Fail-Closed %inline-asm & top-asm
(display "\n--- Group 5: Fail-Closed %inline-asm & top-asm ---\n")
(let* ((prog-asm '(%lir-program
                   (%lir-functions)
                   (%lir-main (frame 0)
                     (body
                      (%global-set! g_secret 1)
                      (%block L_inner ()
                        (%inline-asm "nop"))
                      (%return %ret)))))
       (pf-asm (backend-analyze-program-facts prog-asm))
       (prog-top '(%lir-program
                   (top-asm (".text\n"))
                   (%lir-functions)
                   (%lir-main (frame 0)
                     (body (%return 0)))))
       (pf-top (backend-analyze-program-facts prog-top)))
  (pf-assert "5.1 nested %inline-asm sets has-asm? #t" (pf-has-asm? pf-asm))
  (pf-assert "5.2 %inline-asm forces all resource flags #t"
             (and (pf-uses-mem? pf-asm)
                  (pf-uses-heap? pf-asm)
                  (pf-uses-sp? pf-asm)
                  (pf-uses-tls? pf-asm)
                  (pf-uses-fregs? pf-asm)
                  (pf-uses-flags? pf-asm)))
  (pf-assert "5.3 %inline-asm clears write-only-gvars"
             (null? (pf-write-only-gvars pf-asm)))
  (pf-assert "5.4 %inline-asm forces all ABI resources"
             (equal? (pf-abi-resources pf-asm) *lir-abi-all-resources*))
  (pf-assert "5.5 top-asm sets has-asm? #t and all ABI resources"
             (and (pf-has-asm? pf-top)
                  (equal? (pf-abi-resources pf-top) *lir-abi-all-resources*))))

;;; Group 6: Declarative Runtime Dependency Closure & Cycle Safety
(display "\n--- Group 6: Declarative Runtime Dependency Closure ---\n")
(let* ((plan-u64 (scheme-compute-treeshaken-plan 262144 #f '(scm-u64) '() #f))
       (entries-u64 (cdr (assq 'entries plan-u64)))
       (live-u64 (cdr (assq 'live plan-u64)))
       (u64-ent (assq 'scm-u64 entries-u64))
       (two64-ent (assq '*scm-two64* entries-u64))
       (plan-s64 (scheme-compute-treeshaken-plan 262144 #f '(scm-s64) '() #f))
       (plan-libm (scheme-compute-treeshaken-plan 262144 #f '(scm-libm-sqrt) '() #f))
       (cyc-graph '((a . (b)) (b . (c)) (c . (a))))
       (cyc-live (lir-dce-mark-sweep-worklist
                  '(a)
                  (lambda (n)
                    (let ((hit (assq n cyc-graph)))
                      (if hit (cdr hit) '()))))))
  (pf-assert "6.1 *scm-two64* tagged 'core-const"
             (and two64-ent (eq? (caddr two64-ent) 'core-const)))
  (pf-assert "6.2 scm-u64 tagged 'cond-both"
             (and u64-ent (eq? (caddr u64-ent) 'cond-both)))
  (pf-assert "6.3 scm-u64 closure pulls *scm-two64* and sets need-bitops? #t"
             (and (pf-memq? '*scm-two64* live-u64)
                  (cdr (assq 'need-bitops? plan-u64))
                  (not (cdr (assq 'need-inexact? plan-u64)))))
  (pf-assert "6.4 scm-u64 closure excludes scm-libm-sqrt and scm-alloc!"
             (and (not (pf-memq? 'scm-libm-sqrt live-u64))
                  (not (pf-memq? 'scm-alloc! live-u64))))
  (pf-assert "6.5 scm-s64 pulls scm-u64 transitively (need-bitops? #t)"
             (and (pf-memq? 'scm-u64 (cdr (assq 'live plan-s64)))
                  (pf-memq? '*scm-sign64* (cdr (assq 'live plan-s64)))
                  (cdr (assq 'need-bitops? plan-s64))))
  (pf-assert "6.6 scm-libm-sqrt sets need-inexact? #t"
             (cdr (assq 'need-inexact? plan-libm)))
  (pf-assert "6.7 cyclic graph terminates with all 3 nodes"
             (and (= (length cyc-live) 3)
                  (pf-memq? 'a cyc-live)
                  (pf-memq? 'b cyc-live)
                  (pf-memq? 'c cyc-live))))

(display "\n=============================================================\n")
(display " Passed: ")
(display (car *pf-passed*))
(display " / ")
(display (car *pf-total*))
(display "\n=============================================================\n")
