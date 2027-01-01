;;; =======================================================================
;;; Axiom Guarded Rewrite Lemma DSL & Soundness Gate Test Suite (#1358)
;;; Covers:
;;;   1. Valid guarded lemmas (#:when & :when) & path-sensitive application
;;;      (including branched LIR axiom-equiv-verify end-to-end)
;;;   2. Unsound lemmas (bogus, off-by-one weak guard, unguarded shift,
;;;      unsound 3-arg registration) rejected with AXIOM-LEMMA-UNSOUND + CEX
;;;   3. Vacuous preconditions (#f, impossible range, x = x + 1) rejected
;;;   4. Termination / anti-cycle protection (commutative, identity, inverse)
;;;   5. Capture-avoidance, unbound vars, duplicate binders, forbidden markers
;;;   6. --audit-axioms & equiv-proof simulation integration
;;; =======================================================================

(test-begin "Axiom Guarded Rewrite Lemma DSL & Soundness Gate (#1358)")

(define (make-lemma-fuel) (cons *proof-equiv-max-steps* '()))

(define (has-cex-detail? res)
  (and (pair? res)
       (eq? (car res) 'rejected)
       (>= (length res) 4)
       (pair? (list-ref res 3))
       (eq? (car (list-ref res 3)) 'counterexample)
       (pair? (cdr (list-ref res 3)))))

;;; -----------------------------------------------------------------------
;;; Group 1: Valid Guarded Lemmas & Path-Sensitive Application
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Valid Guarded Lemmas & Path-Sensitive Application ---\n")

(reset-proof-state!)
(let ((r1 (axiom-define-rewrite-lemma!
           '(define-rewrite-lemma mask16_id
              (forall (x) #:when (<u x 65536)
                (= (bit-and x 65535) x)))))
      (r2 (axiom-define-rewrite-lemma!
           '(define-rewrite-lemma nonneg_sar_shr
              (forall (x) :when (<u x 9223372036854775808)
                (= (sar x 1) (shr x 1)))))))
  (assert-equal "1.1a valid guarded mask16_id accepted" 'ok (car r1))
  (assert-equal "1.1b valid guarded nonneg_sar_shr (:when) accepted" 'ok (car r2))
  (assert-equal "1.1c two lemmas registered" 2 (length (axiom-registered-rewrite-lemmas))))

;; Guarded lemma fires ONLY when assumption / unary-facts imply guard
(let ((expr-mask '(sym-and (sym-in %arg0) 65535))
      (expr-sar  '(sym-sar (sym-in %arg0) 1)))
  (assert-equal "1.2a mask16_id fires under exact guard (<u %arg0 65536)"
                '(sym-in %arg0)
                (equiv-norm-expr-with-assumptions
                 expr-mask '((<u (sym-in %arg0) 65536)) '() '() (make-lemma-fuel)))
  (assert-equal "1.2b mask16_id fires under stronger assumption (<u %arg0 256)"
                '(sym-in %arg0)
                (equiv-norm-expr-with-assumptions
                 expr-mask '((<u (sym-in %arg0) 256)) '() '() (make-lemma-fuel)))
  (assert-equal "1.2c mask16_id does NOT fire with empty assumptions"
                '(sym-and 65535 (sym-in %arg0))
                (equiv-norm-expr-with-assumptions
                 expr-mask '() '() '() (make-lemma-fuel)))
  (assert-equal "1.2d mask16_id does NOT fire on false branch (>=u %arg0 65536)"
                '(sym-and 65535 (sym-in %arg0))
                (equiv-norm-expr-with-assumptions
                 expr-mask '((>=u (sym-in %arg0) 65536)) '() '() (make-lemma-fuel)))
  (assert-equal "1.2e mask16_id fires via predicate unary-facts"
                '(sym-in %arg0)
                (equiv-norm-expr expr-mask '() '((<u (sym-in %arg0) 65536)) (make-lemma-fuel)))
  (assert-equal "1.2f nonneg_sar_shr fires under non-negative guard"
                '(sym-shr (sym-in %arg0) 1)
                (equiv-norm-expr-with-assumptions
                 expr-sar '((<u (sym-in %arg0) 9223372036854775808)) '() '() (make-lemma-fuel)))
  (assert-equal "1.2g nonneg_sar_shr does NOT fire without guard"
                '(sym-sar (sym-in %arg0) 1)
                (equiv-norm-expr-with-assumptions
                 expr-sar '() '() '() (make-lemma-fuel))))

;; End-to-end branched LIR verification using path-sensitive guarded lemma
(let* ((orig '((%mov %ret %arg0)
               (%cmp %arg0 65536)
               (%jump-cond %jb L_small)
               (%return)
               (%label L_small)
               (%and %ret 65535)
               (%return)))
       (good-opt '((%mov %ret %arg0)
                   (%cmp %arg0 65536)
                   (%jump-cond %jb L_small)
                   (%return)
                   (%label L_small)
                   (%return)))
       (bad-orig '((%mov %ret %arg0)
                   (%cmp %arg0 65536)
                   (%jump-cond %jb L_small)
                   (%and %ret 65535)
                   (%return)
                   (%label L_small)
                   (%return)))
       (bad-opt  '((%mov %ret %arg0)
                   (%cmp %arg0 65536)
                   (%jump-cond %jb L_small)
                   (%return)
                   (%label L_small)
                   (%return)))
       (res-ok  (axiom-equiv-verify orig good-opt '(%ret) 0 '()))
       (res-bad (axiom-equiv-verify bad-orig bad-opt '(%ret) 0 '())))
  (assert-equal "1.3a branched LIR optimization on <65536 branch is PROVED"
                'proved (car res-ok))
  (assert-equal "1.3b branched LIR optimization on >=65536 branch is REJECTED"
                'rejected (car res-bad)))

;;; -----------------------------------------------------------------------
;;; Group 2: Unsound Lemmas Rejected with AXIOM-LEMMA-UNSOUND & Concrete CEX
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Unsound Lemmas Rejected with AXIOM-LEMMA-UNSOUND & CEX ---\n")

(reset-proof-state!)
(let ((r-bogus (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma bogus_xor_add
                   (forall (x y) (= (bit-xor x y) (+ x y))))))
      (r-weak (axiom-define-rewrite-lemma!
               '(define-rewrite-lemma weak_mask16
                  (forall (x) #:when (<u x 65537)
                    (= (bit-and x 65535) x)))))
      (r-shift (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma unguarded_sar_shr
                   (forall (x) (= (sar x 1) (shr x 1))))))
      (r-3arg (proof-register-rewrite-lemma!
               'bad_3arg '(sym-xor ?x ?y) '(sym-add ?x ?y))))
  (assert-equal "2.1a bogus xor=add rejected" 'rejected (car r-bogus))
  (assert-equal "2.1b bogus xor=add code is AXIOM-LEMMA-UNSOUND" 'AXIOM-LEMMA-UNSOUND (cadr r-bogus))
  (assert-true  "2.1c bogus xor=add includes counterexample" (has-cex-detail? r-bogus))
  (assert-equal "2.2a weak guard (<u x 65537) rejected" 'rejected (car r-weak))
  (assert-equal "2.2b weak guard code is AXIOM-LEMMA-UNSOUND" 'AXIOM-LEMMA-UNSOUND (cadr r-weak))
  (assert-true  "2.2c weak guard includes counterexample" (has-cex-detail? r-weak))
  (assert-true  "2.2d weak guard counterexample binds 65536"
                (let ((model (cadr (list-ref r-weak 3))))
                  (and (list? model)
                       (let mloop ((ms model))
                         (and (pair? ms)
                              (or (and (pair? (car ms)) (equal? (cdar ms) 65536))
                                  (mloop (cdr ms))))))))
  (assert-equal "2.3a unguarded sar=shr rejected" 'rejected (car r-shift))
  (assert-true  "2.3b unguarded sar=shr includes counterexample" (has-cex-detail? r-shift))
  (assert-equal "2.4a unsound 3-arg lemma rejected fail-closed" 'rejected (car r-3arg))
  (assert-equal "2.4b registry remains clean (0 lemmas)" 0 (length (axiom-registered-rewrite-lemmas))))

;;; -----------------------------------------------------------------------
;;; Group 3: Vacuous Preconditions Rejected (CWE-345)
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: Vacuous Preconditions Rejected ---\n")

(reset-proof-state!)
(let ((v-false (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma vac_false
                   (forall (x) #:when #f (= x (+ x 999))))))
      (v-range (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma vac_range
                   (forall (x) #:when (and (<u x 5) (>u x 10))
                     (= x (+ x 999))))))
      (v-eq (axiom-define-rewrite-lemma!
             '(define-rewrite-lemma vac_eq
                (forall (x) #:when (= x (+ x 1))
                  (= x (+ x 999)))))))
  (assert-equal "3.1a #f guard rejected" 'rejected (car v-false))
  (assert-equal "3.1b #f guard reason is vacuous-precondition"
                'vacuous-precondition (car (list-ref v-false 3)))
  (assert-equal "3.2a impossible range guard rejected" 'rejected (car v-range))
  (assert-equal "3.2b impossible range reason is vacuous-precondition"
                'vacuous-precondition (car (list-ref v-range 3)))
  (assert-equal "3.3a impossible x=x+1 guard rejected" 'rejected (car v-eq))
  (assert-equal "3.3b impossible x=x+1 reason is vacuous-precondition"
                'vacuous-precondition (car (list-ref v-eq 3)))
  (assert-equal "3.4 registry remains clean (0 lemmas)" 0 (length (axiom-registered-rewrite-lemmas))))

;;; -----------------------------------------------------------------------
;;; Group 4: Termination / Anti-Cycle Protection (CWE-400 / CWE-835)
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Termination & Anti-Cycle Protection ---\n")

(reset-proof-state!)
(let ((c-comm (axiom-define-rewrite-lemma!
               '(define-rewrite-lemma comm_add
                  (forall (x y) (= (+ x y) (+ y x))))))
      (c-id (axiom-define-rewrite-lemma!
             '(define-rewrite-lemma id_x
                (forall (x) (= x x))))))
  (assert-equal "4.1a commutative self-loop rejected" 'rejected (car c-comm))
  (assert-equal "4.1b commutative reason is cyclic-rewrite-lemma"
                'cyclic-rewrite-lemma (car (list-ref c-comm 3)))
  (assert-equal "4.2a identity self-loop rejected" 'rejected (car c-id))
  (assert-equal "4.2b identity reason is cyclic-rewrite-lemma"
                'cyclic-rewrite-lemma (car (list-ref c-id 3))))

;; Mutually inverse valid lemmas terminate immediately via visited-set / step budget
(let ((inv-a (axiom-define-rewrite-lemma!
              '(define-rewrite-lemma xor_inv_a
                 (forall (x)
                   (= (bit-xor x 255)
                      (bit-xor (bit-not x) 18446744073709551360))))))
      (inv-b (axiom-define-rewrite-lemma!
              '(define-rewrite-lemma xor_inv_b
                 (forall (x)
                   (= (bit-xor (bit-not x) 18446744073709551360)
                      (bit-xor x 255)))))))
  (assert-equal "4.3a inverse lemma A accepted" 'ok (car inv-a))
  (assert-equal "4.3b inverse lemma B accepted" 'ok (car inv-b))
  (let* ((fuel (make-lemma-fuel))
         (normed (equiv-norm-expr '(sym-xor (sym-in %arg0) 255) '() '() fuel)))
    (assert-true "4.3c mutually inverse lemmas terminate with fuel remaining"
                 (and (pair? normed) (> (car fuel) 0)))))

;;; -----------------------------------------------------------------------
;;; Group 5: Capture-Avoidance, Malformed Syntax & Forbidden Markers
;;; -----------------------------------------------------------------------
(display "\n--- Group 5: Capture-Avoidance, Malformed Syntax & Forbidden Markers ---\n")

(reset-proof-state!)
(let ((m-unb-rhs (axiom-define-rewrite-lemma!
                  '(define-rewrite-lemma unb_rhs
                     (forall (x) (= (bit-and x 65535) y)))))
      (m-unb-pre (axiom-define-rewrite-lemma!
                  '(define-rewrite-lemma unb_pre
                     (forall (x) #:when (<u y 10) (= (bit-and x 0) 0)))))
      (m-dup (axiom-define-rewrite-lemma!
              '(define-rewrite-lemma dup_bind
                 (forall (x x) (= (bit-and x 0) 0)))))
      (m-sorry (axiom-define-rewrite-lemma!
                '(define-rewrite-lemma sorry_lem
                   (forall (x) #:when sorry (= (bit-and x 0) 0)))))
      (m-reg (axiom-define-rewrite-lemma!
              '(define-rewrite-lemma reg_binder
                 (forall (%rdi) (= (bit-and %rdi 0) 0)))))
      (m-ok (axiom-define-rewrite-lemma!
             '(define-rewrite-lemma cap_ok
                (forall (x) #:when (<u x 65536) (= (bit-and x 65535) x))))))
  (assert-equal "5.1 unbound var in rhs rejected" 'rejected (car m-unb-rhs))
  (assert-equal "5.1b unbound var in rhs reason" 'unbound-pattern-var (car (list-ref m-unb-rhs 3)))
  (assert-equal "5.2 unbound var in pre rejected" 'rejected (car m-unb-pre))
  (assert-equal "5.2b unbound var in pre reason" 'unbound-pattern-var (car (list-ref m-unb-pre 3)))
  (assert-equal "5.3 duplicate binder rejected" 'rejected (car m-dup))
  (assert-equal "5.4 forbidden marker sorry rejected" 'rejected (car m-sorry))
  (assert-equal "5.5 register name as binder rejected" 'rejected (car m-reg))
  (assert-equal "5.6 valid lemma accepted" 'ok (car m-ok))
  (assert-equal "5.7 capture-avoidance: %rdi not rewritten without guard on %rdi"
                '(sym-and 65535 (sym-in %rdi))
                (equiv-norm-expr-with-assumptions
                 '(sym-and (sym-in %rdi) 65535)
                 '((<u (sym-in %rsi) 65536)) '() '() (make-lemma-fuel))))

;;; -----------------------------------------------------------------------
;;; Group 6: --audit-axioms & equiv-proof Simulation Integration
;;; -----------------------------------------------------------------------
(display "\n--- Group 6: --audit-axioms Integration ---\n")

(let* ((orig '((%label L0) (%mov %rax %rdi) (%ret)))
       (opt  '((%label R0) (%mov %rax %rdi) (%ret)))
       (proof-ok '(equiv-proof
                    (target-fn "guarded_audit_ok")
                    (lemmas
                      ((define-rewrite-lemma mask16_audit
                         (forall (x) #:when (<u x 65536)
                           (= (bit-and x 65535) x)))))
                    (matching-points ((L0 R0) (relation (equal-machine-state? L R))))
                    (obs-spec sysv-amd64-obs)))
       (proof-weak '(equiv-proof
                      (target-fn "guarded_audit_weak")
                      (lemmas
                        ((define-rewrite-lemma mask16_weak_audit
                           (forall (x) #:when (<u x 65537)
                             (= (bit-and x 65535) x)))))
                      (matching-points ((L0 R0) (relation (equal-machine-state? L R))))
                      (obs-spec sysv-amd64-obs)))
       (proof-vac '(equiv-proof
                     (target-fn "guarded_audit_vac")
                     (lemmas
                       ((define-rewrite-lemma mask16_vac_audit
                          (forall (x) #:when (and (<u x 5) (>u x 10))
                            (= x (+ x 999))))))
                     (matching-points ((L0 R0) (relation (equal-machine-state? L R))))
                     (obs-spec sysv-amd64-obs)))
       (rep-ok   (axiom-audit-dependencies proof-ok orig opt))
       (rep-weak (axiom-audit-dependencies proof-weak orig opt))
       (rep-vac  (axiom-audit-dependencies proof-vac orig opt)))
  (assert-true  "6.1a audit accepts valid guarded define-rewrite-lemma"
                (axiom-audit-passed? rep-ok))
  (assert-false "6.1b audit rejects weak-guarded define-rewrite-lemma"
                (axiom-audit-passed? rep-weak))
  (assert-false "6.1c audit rejects vacuous-guarded define-rewrite-lemma"
                (axiom-audit-passed? rep-vac)))

(axiom-clear-rewrite-lemmas!)
(test-end)
