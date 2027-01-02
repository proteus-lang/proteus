;;; =======================================================================
;;; Test Suite: Direct Cogen Stream / CPS Zero-AST Lowering (Issue #1362)
;;; Verifies:
;;;   1. Transactional LIR stream sink (mark/rewind, GFD truncate, CWE-400 caps)
;;;   2. Double-CPS PEG backtrack & lookahead (& / !) zero-leak rollback
;;;   3. 100% parity between 2-stage AST path and Stream/CPS zero-AST path
;;;   4. derive-cogen-compiler 'stream-cps + DualSourceSpan preservation
;;;   5. Synthesized <dsl>c CLI --stream-cps / --no-stream-cps flag generation
;;;   6. Large DSL input (1000 terms) parity & compile-time measurement
;;; =======================================================================

(test-begin "Direct Cogen Stream / CPS Zero-AST Lowering (#1362)")

(define (%sc-str-contains? s sub)
  (let ((n (string-length s))
        (m (string-length sub)))
    (if (= m 0)
        #t
        (let loop ((i 0))
          (if (> (+ i m) n)
              #f
              (let inner ((j 0))
                (if (= j m)
                    #t
                    (if (char=? (string-ref s (+ i j)) (string-ref sub j))
                        (inner (+ j 1))
                        (loop (+ i 1))))))))))

(define (%sc-caught-err? thunk)
  (guard (e (else #t))
    (thunk)
    #f))

;;; -----------------------------------------------------------------------
;;; Group 1: Transactional LIR Stream Sink & GFD Truncate (CWE-400)
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Transactional LIR Stream Sink & GFD Truncate ---\n")

(let* ((gfd (gfd-empty))
       (fbox (cons '() '()))
       (sink (make-lir-stream-sink gfd fbox)))
  (assert-equal "1.1 sink predicate" #t (lir-stream-sink? sink))
  (gfd-add-slot! gfd 'keep 'any)
  (set-car! fbox '(keep))
  (lir-stream-emit! sink (make-lir-const 1))
  (let ((m1 (lir-stream-mark sink)))
    (gfd-add-slot! gfd 'dead1 'any)
    (gfd-mark-escape! gfd 1)
    (set-car! fbox '(keep dead1))
    (lir-stream-emit! sink (make-lir-const 2))
    (let ((m2 (lir-stream-mark sink)))
      (gfd-add-slot! gfd 'dead2 'any)
      (set-car! fbox '(keep dead1 dead2))
      (lir-stream-emit! sink (make-lir-const 3))
      (lir-stream-rewind! sink m2)
      (assert-equal "1.2 inner rewind restores ops=2" 2 (length (lir-stream-finalize sink)))
      (assert-equal "1.3 inner rewind restores gfd=2" 2 (gfd-slot-count gfd)))
    (lir-stream-rewind! sink m1)
    (assert-equal "1.4 outer rewind restores ops=1" (list (make-lir-const 1)) (lir-stream-finalize sink))
    (assert-equal "1.5 outer rewind restores gfd=1" 1 (gfd-slot-count gfd))
    (assert-equal "1.6 outer rewind clears dead escape bit" #f (gfd-escapes? gfd 1))
    (assert-equal "1.7 outer rewind restores fields-box" '(keep) (car fbox))
    (let ((st (lir-stream-stats sink)))
      (assert-equal "1.8 ast-allocs == 0" 0 (cdr (assq 'ast-allocs st)))
      (assert-equal "1.9 rollbacks == 2" 2 (cdr (assq 'rollbacks st))))))

;; CWE-400 op limit & rollback limit Fail-Closed
(let ((orig-abort (car *compiler-abort-on-error*))
      (orig-suppress (car *compiler-suppress-diagnostics*)))
  (set-car! *compiler-abort-on-error* #f)
  (set-car! *compiler-suppress-diagnostics* #t)
  (let ((s-op (make-lir-stream-sink #f #f 3 10)))
    (lir-stream-emit! s-op (make-lir-const 1))
    (lir-stream-emit! s-op (make-lir-const 2))
    (lir-stream-emit! s-op (make-lir-const 3))
    (assert-equal "1.10 CWE-400 op cap returns stream-op-limit"
                  'stream-op-limit
                  (lir-stream-emit! s-op (make-lir-const 4))))
  (let ((s-rb (make-lir-stream-sink #f #f 10 1)))
    (let ((m (lir-stream-mark s-rb)))
      (lir-stream-emit! s-rb (make-lir-const 1))
      (lir-stream-rewind! s-rb m)
      (lir-stream-emit! s-rb (make-lir-const 2))
      (assert-equal "1.11 CWE-400 rollback cap returns stream-rollback-limit"
                    'stream-rollback-limit
                    (lir-stream-rewind! s-rb m))))
  (set-car! *compiler-abort-on-error* orig-abort)
  (set-car! *compiler-suppress-diagnostics* orig-suppress))

;;; -----------------------------------------------------------------------
;;; Group 2: Double-CPS PEG Backtrack & Lookahead Rollback
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Double-CPS PEG Backtrack & Lookahead Rollback ---\n")

(let* ((gfd (gfd-empty))
       (fbox (cons '() '()))
       (sink (make-lir-stream-sink gfd fbox))
       (emit-tok (lambda (tag name)
                   (lambda (ctx v pos next-pos)
                     (let ((idx (gfd-add-slot! gfd name 'any)))
                       (set-car! fbox (append (car fbox) (list name)))
                       (lir-stream-emit! sink (list tag idx pos next-pos))))))
       (alt1 (peg:seq (peg:tx-action (emit-tok 'T-BAD 'bad_slot) (peg:lit "foo"))
                      (peg:lit "bar")))
       (alt2 (peg:seq (peg:tx-action (emit-tok 'T-GOOD 'good_slot) (peg:lit "foo"))
                      (peg:lit "baz")))
       (la-pos (peg:and (peg:tx-action (emit-tok 'T-LA 'la_slot) (peg:lit "foo"))))
       (la-neg (peg:not (peg:tx-action (emit-tok 'T-NEG 'neg_slot) (peg:lit "qux"))))
       (grammar (peg:seq la-pos la-neg (peg:alt alt1 alt2)))
       (ctx (make-parse-context "foobaz")))
  (parse-ctx-tx-hooks-set! ctx (lir-stream-make-tx-hooks sink))
  (let ((ok? #f))
    (grammar ctx 0
             (lambda (val end-pos fk) (set! ok? (= end-pos 6)))
             (lambda () (set! ok? #f)))
    (assert-equal "2.1 PEG matched alt2" #t ok?)
    (let ((ops (lir-stream-finalize sink)))
      (assert-equal "2.2 zero leaked ops from lookahead or failed alt1"
                    (list (list 'T-GOOD 0 0 3))
                    ops)
      (assert-equal "2.3 zero leaked gfd slots" 1 (gfd-slot-count gfd))
      (assert-equal "2.4 only good_slot recorded" '(good_slot) (car fbox))
      (assert-equal "2.5 rollbacks occurred for la-pos/la-neg/alt1" #t
                    (>= (cdr (assq 'rollbacks (lir-stream-stats sink))) 2)))))

;; Also verify peg:opt and peg:star rollback tentative emissions on trailing fail
(let* ((gfd (gfd-empty))
       (sink (make-lir-stream-sink gfd #f))
       (step-fail (peg:seq (peg:tx-action (lambda (ctx v p np)
                                            (gfd-add-slot! gfd 'tmp 'any)
                                            (lir-stream-emit! sink (list 'T-STEP p np)))
                                          (peg:lit "a"))
                           (peg:lit "!")))
       (g (peg:seq (peg:opt step-fail) (peg:star step-fail) (peg:lit "ab")))
       (ctx (make-parse-context "ab")))
  (parse-ctx-tx-hooks-set! ctx (lir-stream-make-tx-hooks sink))
  (let ((ok? #f))
    (g ctx 0
       (lambda (v np fk) (set! ok? (= np 2)))
       (lambda () (set! ok? #f)))
    (assert-equal "2.6 opt/star grammar matched" #t ok?)
    (assert-equal "2.7 opt/star rolled back tentative ops" '() (lir-stream-finalize sink))
    (assert-equal "2.8 opt/star rolled back tentative gfd slots" 0 (gfd-slot-count gfd))))

;; Verify peg:rule bypasses memo when tx-hooks is active
(let* ((sink (make-lir-stream-sink))
       (cnt (cons 0 '()))
       (r (peg:rule 'item (peg:tx-action (lambda (ctx v p np)
                                           (set-car! cnt (+ (car cnt) 1))
                                           (lir-stream-emit! sink (list 'T-ITEM p np)))
                                         (peg:lit "x"))))
       (g (peg:seq (peg:and r) r))
       (ctx (make-parse-context "x")))
  (parse-ctx-tx-hooks-set! ctx (lir-stream-make-tx-hooks sink))
  (let ((ok? #f))
    (g ctx 0 (lambda (v np fk) (set! ok? #t)) (lambda () (set! ok? #f)))
    (assert-equal "2.9 rule matched with tx-hooks" #t ok?)
    (assert-equal "2.10 rule re-executed after lookahead (memo bypassed)" 2 (car cnt))
    (assert-equal "2.11 only real match op retained" (list (list 'T-ITEM 0 1)) (lir-stream-finalize sink))))

;;; -----------------------------------------------------------------------
;;; Group 3: %cogen-stream-specialize-guest vs 2-Stage AST Parity
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Stream/CPS vs 2-Stage Specializer Parity ---\n")

(define *sc-test-exprs*
  (list
   "42"
   "(2 + 3) * (10 - 2) + 2"
   "price * qty + (vip ? 0 : 500)"
   "0 && (dead_field + 1)"
   "1 || (dead_field2 + 2)"
   "(10 > 3) ? (20 + 22) : (unused_x * 9)"
   "(5 < 2) ? (unused_y + 1) : (a + b * 2)"
   "!(x == 0) && (y >= 10 || z != 3)"
   "-a + -5 * (b % 3)"
   "(x + 1) * (y + 2) + (z > 0 ? 10 : 20)"))

(let loop ((xs *sc-test-exprs*) (idx 1))
  (if (pair? xs)
      (let* ((src (car xs))
             (fb-ref (cons '() '()))
             (fb-st (cons '() '()))
             (sink (make-lir-stream-sink #f fb-st))
             (parsed (%cogen-host-parse-guest-ex src #f))
             (ref-spec (%cogen-host-specialize (cadr parsed) fb-ref 0))
             (st-res (%cogen-stream-specialize-guest src fb-st #f sink)))
        (assert-equal (string-append "3." (number->string idx) " spec ok") 'ok (car st-res))
        (assert-equal (string-append "3." (number->string idx) " spec-ast parity")
                      ref-spec (cadr st-res))
        (assert-equal (string-append "3." (number->string idx) " fields parity")
                      (car fb-ref) (car fb-st))
        (assert-equal (string-append "3." (number->string idx) " ast-allocs == 0")
                      0 (cdr (assq 'ast-allocs (lir-stream-stats sink))))
        (loop (cdr xs) (+ idx 1)))))

;; Verify %gspan parity when track? = #t
(let* ((src "(a + 2) * (b ? 3 : 4)")
       (fb1 (cons '() '()))
       (fb2 (cons '() '()))
       (p1 (%cogen-host-parse-guest-ex src #t))
       (r1 (%cogen-host-specialize (cadr p1) fb1 0))
       (r2 (%cogen-stream-specialize-guest src fb2 #t)))
  (assert-equal "3.11 %gspan tracked parity" r1 (cadr r2))
  (assert-equal "3.12 %gspan fields parity" (car fb1) (car fb2)))

;; Verify syntax error line/col parity
(let* ((bad-src "a +\n  (b + 1")
       (fb1 (cons '() '()))
       (e1 (%cogen-host-parse-guest-ex bad-src #f))
       (e2 (%cogen-stream-specialize-guest bad-src fb1 #f)))
  (assert-equal "3.13 error tag" 'err (car e2))
  (assert-equal "3.14 error line parity" (cadr e1) (cadr e2))
  (assert-equal "3.15 error col parity" (caddr e1) (caddr e2)))

;; Verify CWE-400 depth limit on deeply nested parens
(let* ((nest (let mk ((k 510) (s "1"))
               (if (= k 0) s (mk (- k 1) (string-append "(" s ")")))))
       (fb (cons '() '()))
       (er (%cogen-stream-specialize-guest nest fb #f)))
  (assert-equal "3.16 CWE-400 depth limit error" 'err (car er))
  (assert-equal "3.17 CWE-400 message" #t (%sc-str-contains? (cadddr er) "CWE-400")))

;;; -----------------------------------------------------------------------
;;; Group 4: derive-cogen-compiler 'stream-cps & DualSourceSpan Preservation
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: derive-cogen-compiler stream-cps & DualSourceSpan ---\n")

(let* ((gfd1 (gfd-empty))
       (gfd2 (gfd-empty))
       (c-2stage (derive-cogen-compiler '() 'tagging))
       (c-stream (derive-cogen-compiler '() 'tagging 'stream-cps))
       (src "(x + 3) * (y - 2) + (z > 0 ? 10 : 20)")
       (ast '(+ (* (+ x 3) (- y 2)) (if (> z 0) 10 20)))
       (lir1 (c-2stage ast gfd1))
       (lir2 (c-stream src gfd2))
       (frame1 (vector 7 5 1))
       (frame2 (vector 7 5 1)))
  (assert-equal "4.1 stream-cps LIR eval matches 2-stage" (lir-eval lir1 frame1) (lir-eval lir2 frame2))
  (assert-equal "4.2 stream-cps slot count matches" (gfd-slot-count gfd1) (gfd-slot-count gfd2)))

;; DualSourceSpan preservation on lowered LIR
(let* ((gfd (gfd-empty))
       (sink (make-lir-stream-sink gfd #f))
       (res (cogen-stream-lower-infix "a +\n  b" gfd sink "rule.dsl" "interp.scm"))
       (lir (cadr res))
       (sp (cogen-expr-span lir)))
  (assert-equal "4.3 dual span attached" #t (dual-source-span? sp))
  (assert-equal "4.4 dual span guest file" "rule.dsl" (span-guest-file sp))
  (assert-equal "4.5 dual span interp file" "interp.scm" (span-interp-file sp))
  (assert-equal "4.6 dual span guest line" 1 (span-guest-line sp)))

;;; -----------------------------------------------------------------------
;;; Group 5: Synthesized <dsl>c CLI Flags & Source Verification
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Synthesized <dsl>c --stream-cps Flags ---\n")

(let ((cli-src (synthesize-compiler-cli-source
                "entry = expr\nexpr = term (('+' / '-') term)*\n"
                '() 'tagging "interp.scm" "gram.peg" 'entry)))
  (assert-equal "5.1 generated CLI has --stream-cps" #t (%sc-str-contains? cli-src "--stream-cps"))
  (assert-equal "5.2 generated CLI has --no-stream-cps" #t (%sc-str-contains? cli-src "--no-stream-cps"))
  (assert-equal "5.3 generated CLI has zero-AST lowerer" #t (%sc-str-contains? cli-src "%cg-stream-parse-and-specialize")))

;;; -----------------------------------------------------------------------
;;; Group 6: Large DSL Benchmark (400-term head-to-head + 1000-term O(1))
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: Large DSL Input (400-term head-to-head & 1000-term stream) ---\n")

(let* ((mk-src (lambda (n)
                 (let build ((i 1) (acc "x"))
                   (if (> i n)
                       acc
                       (build (+ i 1)
                              (string-append acc " + " (number->string i)))))))
       (src-400 (mk-src 400))
       (src-1000 (mk-src 1000))
       (iters 5)
       (t0 (current-time-monotonic-us))
       (r-ref-last
        (let loop ((k 0) (last #f))
          (if (>= k iters)
              last
              (let* ((fb (cons '() '()))
                     (p (%cogen-host-parse-guest-ex src-400 #f))
                     (r (%cogen-host-specialize (cadr p) fb 0)))
                (loop (+ k 1) (cons r (car fb)))))))
       (t1 (current-time-monotonic-us))
       (r-st-last
        (let loop ((k 0) (last #f))
          (if (>= k iters)
              last
              (let* ((fb (cons '() '()))
                     (sink (make-lir-stream-sink #f fb))
                     (r (%cogen-stream-specialize-guest src-400 fb #f sink)))
                (loop (+ k 1) (list r (car fb) (lir-stream-stats sink)))))))
       (t2 (current-time-monotonic-us))
       (us-2stage (- t1 t0))
       (us-stream (- t2 t1))
       ;; 1000-term left-assoc exceeds 2-stage recursion limit (500),
       ;; whereas stream-cps folds iteratively in O(1) stack depth.
       (fb-1000 (cons '() '()))
       (sink-1000 (make-lir-stream-sink #f fb-1000))
       (r-1000 (%cogen-stream-specialize-guest src-1000 fb-1000 #f sink-1000)))
  (display (string-append "  [BENCH] 400-term x5: 2-stage=" (number->string us-2stage)
                          " us, stream-cps=" (number->string us-stream) " us\n"))
  (assert-equal "6.1 400-term stream ok" 'ok (car (car r-st-last)))
  (assert-equal "6.2 400-term spec parity" (car r-ref-last) (cadr (car r-st-last)))
  (assert-equal "6.3 400-term fields parity" (cdr r-ref-last) (cadr r-st-last))
  (assert-equal "6.4 400-term ast-allocs == 0" 0 (cdr (assq 'ast-allocs (caddr r-st-last))))
  (assert-equal "6.5 1000-term stream succeeds in O(1) stack" 'ok (car r-1000))
  (assert-equal "6.6 1000-term ast-allocs == 0" 0 (cdr (assq 'ast-allocs (lir-stream-stats sink-1000)))))

;; End of tests
