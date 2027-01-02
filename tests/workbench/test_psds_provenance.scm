;;; =======================================================================
;;; Unit Test Suite: PSDS & Provenance (Issue #871)
;;; Conforms to DSN-33-03 §3.4
;;; =======================================================================

(test-begin "PSDS & Provenance (Issue #871)")

;;; -----------------------------------------------------------------------
;;; Group 1: <stage-val> Record Instantiation & Predicates
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: <stage-val> Instantiation & Predicates ---\n")

(define sv-stat (make-static-val 'integer 42 "host.scm:1" "guest.dsl:1"))
(define sv-dyn  (make-dynamic-val 'unknown 'x "host.scm:2" "guest.dsl:2"))
(define sv-psds (make-psds-val 'pair (cons sv-stat sv-dyn) "host.scm:3" "guest.dsl:3"))

(assert-equal "1.1 sv-stat is stage-val?" #t (stage-val? sv-stat))
(assert-equal "1.2 sv-stat is pure-static?" #t (stage-val-pure-static? sv-stat))
(assert-equal "1.3 sv-stat is not pure-dynamic?" #f (stage-val-pure-dynamic? sv-stat))
(assert-equal "1.4 sv-dyn is pure-dynamic?" #t (stage-val-pure-dynamic? sv-dyn))
(assert-equal "1.5 sv-psds is partially-static?" #t (stage-val-partially-static? sv-psds))
(assert-equal "1.6 sv-stat payload is 42" 42 (stage-val-payload sv-stat))
(assert-equal "1.7 sv-dyn payload is x" 'x (stage-val-payload sv-dyn))

;;; -----------------------------------------------------------------------
;;; Group 2: PSDS Pair Construction & Static Spine Elimination
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: PSDS Pair Static Spine Elimination ---\n")

(define later-d (make-later-dict))

;; Case A: Both pure-static -> Pure-static pair
(define pair-stat (stage-cons sv-stat (make-static-val 'integer 100 "h" "g") "h" "g"))
(assert-equal "2.1 Both static -> pure-static pair" #t (stage-val-pure-static? pair-stat))
(assert-equal "2.2 Static pair payload" '(42 . 100) (stage-val-payload pair-stat))

;; stage-car and stage-cdr on pure-static pair
(define car-from-stat (stage-car later-d pair-stat "callsite:1"))
(assert-equal "2.3 stage-car on static pair returns pure-static" #t (stage-val-pure-static? car-from-stat))
(assert-equal "2.4 stage-car on static pair payload is 42" 42 (stage-val-payload car-from-stat))

;; Case B: Static car + Dynamic cdr -> Partially-Static Pair
(define pair-psds (stage-cons sv-stat sv-dyn "h-cons" "g-cons"))
(assert-equal "2.5 Static + Dynamic -> partially-static pair" #t (stage-val-partially-static? pair-psds))

;; CRITICAL Futamura Property: stage-car and stage-cdr on PSDS must NOT emit residual code!
(define car-from-psds (stage-car later-d pair-psds "callsite:2"))
(assert-equal "2.6 stage-car on PSDS directly returns static car" #t (stage-val-pure-static? car-from-psds))
(assert-equal "2.7 stage-car on PSDS payload is 42 (zero residual instructions!)" 42 (stage-val-payload car-from-psds))

(define cdr-from-psds (stage-cdr later-d pair-psds "callsite:3"))
(assert-equal "2.8 stage-cdr on PSDS directly returns dynamic cdr" #t (stage-val-pure-dynamic? cdr-from-psds))
(assert-equal "2.9 stage-cdr on PSDS payload is x (zero residual instructions!)" 'x (stage-val-payload cdr-from-psds))

;;; -----------------------------------------------------------------------
;;; Group 3: Pure Dynamic Fallback (Residual Instruction Emission)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Pure Dynamic Residual Fallback ---\n")

(define dyn-pair (make-dynamic-val 'pair 'my-pair "h-dyn" "g-dyn"))

(define car-from-dyn (stage-car later-d dyn-pair "callsite:4"))
(assert-equal "3.1 stage-car on dynamic returns pure-dynamic" #t (stage-val-pure-dynamic? car-from-dyn))
(assert-equal "3.2 stage-car on dynamic emits residual (car my-pair)" '(car my-pair) (stage-val-payload car-from-dyn))

(define cdr-from-dyn (stage-cdr later-d dyn-pair "callsite:5"))
(assert-equal "3.3 stage-cdr on dynamic returns pure-dynamic" #t (stage-val-pure-dynamic? cdr-from-dyn))
(assert-equal "3.4 stage-cdr on dynamic emits residual (cdr my-pair)" '(cdr my-pair) (stage-val-payload cdr-from-dyn))

;;; -----------------------------------------------------------------------
;;; Group 4: Dual Source Span Provenance Stack
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Dual Source Span Provenance Stack ---\n")

(define sv-with-span (make-static-val 'symbol 'query-var "evaluator.scm:145:8" "user_query.dsl:42:15"))
(define prov (stage-val-provenance sv-with-span))

(assert-equal "4.1 guest span correctly tracked" "user_query.dsl:42:15" (cdr (assq 'guest prov)))
(assert-equal "4.2 host span correctly tracked" "evaluator.scm:145:8" (cdr (assq 'host prov)))

;;; -----------------------------------------------------------------------
;;; Group 5: Field-Level PSDS (Record, Vector, Env) & CWE-400 (#1363)
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Field-Level PSDS (Record/Vector/Env, #1363) ---\n")

(define rec-psds
  (stage-make-record 'rule
                     (list (cons 'tier (make-static-val 'integer 3 "h:10" "g:10"))
                           (cons 'amount (make-dynamic-val 'integer 'amt "h:11" "g:11")))
                     "h:10" "g:10"))
(assert-equal "5.1 mixed record is partially-static" #t (stage-val-partially-static? rec-psds))
(assert-equal "5.2 static record field folds without residual" 3
              (stage-val-payload (stage-record-ref later-d rec-psds 'tier "h:12")))
(assert-equal "5.3 dynamic record field returns dynamic payload" 'amt
              (stage-val-payload (stage-record-ref later-d rec-psds 'amount "h:13")))
(define rec-upd (stage-record-set rec-psds 'amount (make-static-val 'integer 99 "h:14" "g:14") "h:14" "g:14"))
(assert-equal "5.4 setting last dynamic field promotes record to pure-static" #t
              (stage-val-pure-static? rec-upd))
(assert-equal "5.5 residualized PSDS record emits list/cons"
              '(list (cons 'tier 3) (cons 'amount amt))
              (stage-psds-residualize rec-psds))

(define vec-psds
  (stage-make-vector (list (make-static-val 'integer 10 "h:20" "g:20")
                           (make-dynamic-val 'integer 'dx "h:21" "g:21"))
                     "h:20" "g:20"))
(assert-equal "5.6 mixed vector is partially-static" #t (stage-val-partially-static? vec-psds))
(assert-equal "5.7 static vector ref index 0" 10
              (stage-val-payload (stage-vector-ref later-d vec-psds (make-static-val 'integer 0 "h" "g") "h:22")))
(assert-equal "5.8 dynamic index residualizes vector-ref" '(vector-ref (vector 10 dx) i)
              (stage-val-payload (stage-vector-ref later-d vec-psds (make-dynamic-val 'integer 'i "h" "g") "h:23")))

(define env-psds
  (stage-make-env (list (cons 'k (make-static-val 'integer 7 "h:30" "g:30"))
                        (cons 'x (make-dynamic-val 'integer 'dyn_x "h:31" "g:31")))
                  "h:30" "g:30"))
(assert-equal "5.9 env-ref returns static binding" 7
              (stage-val-payload (stage-env-ref env-psds 'k)))
(assert-equal "5.10 env-ref returns dynamic binding" 'dyn_x
              (stage-val-payload (stage-env-ref env-psds 'x)))

;; End of tests
