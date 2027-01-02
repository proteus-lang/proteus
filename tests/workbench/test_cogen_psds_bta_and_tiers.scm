;;; =======================================================================
;;; Test Suite: Direct Cogen Field-Level PSDS & --cng-opt=fast|opt (#1363)
;;; Verifies:
;;;   1. Core <stage-val> record/vector/env PSDS, residualization & CWE-400
;;;   2. Phase O3 uniqueness-psds-scalar-frame-safe? helper
;;;   3. --cng-opt=fast|opt CWE-20 allowlist parser & tier state
;;;   4. Synthesized <dsl>c CLI --cng-opt=fast|opt flags & COGEN-INVALID-OPT
;;; =======================================================================

(test-begin "Direct Cogen Field-Level PSDS & --cng-opt=fast|opt (#1363)")

(define (%pt-str-contains? s sub)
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

;;; -----------------------------------------------------------------------
;;; Group 1: Core <stage-val> Record / Vector / Env PSDS & CWE-400
;;; -----------------------------------------------------------------------
(display "\n--- Group 1: Core <stage-val> PSDS & CWE-400 ---\n")

(let* ((ld (make-later-dict))
       (r (stage-make-record 'cfg
                             (list (cons 'version (make-static-val 'integer 2 "h:1" "g:1"))
                                   (cons 'port (make-dynamic-val 'integer 'p "h:2" "g:2")))
                             "h:1" "g:1")))
  (assert-equal "1.1 mixed record partially-static" #t (stage-val-partially-static? r))
  (assert-equal "1.2 static field lookup" 2 (stage-val-payload (stage-record-ref ld r 'version "h:3")))
  (assert-equal "1.3 dynamic field lookup" 'p (stage-val-payload (stage-record-ref ld r 'port "h:4")))
  (assert-equal "1.4 residualized record"
                '(list (cons 'version 2) (cons 'port p))
                (stage-psds-residualize r))
  (let ((r2 (stage-record-set r 'port (make-static-val 'integer 443 "h:5" "g:5") "h:5" "g:5")))
    (assert-equal "1.5 promoting last dynamic field yields pure-static" #t (stage-val-pure-static? r2))))

;; CWE-400 field-count limit (returns error irritant symbol when abort-on-error = #f)
(let ((orig-abort (car *compiler-abort-on-error*))
      (orig-suppress (car *compiler-suppress-diagnostics*)))
  (set-car! *compiler-abort-on-error* #f)
  (set-car! *compiler-suppress-diagnostics* #t)
  (let ((big (let lp ((i 0) (acc '()))
               (if (>= i 260) acc (lp (+ i 1) (cons (make-static-val 'integer i "h" "g") acc))))))
    (assert-equal "1.6 CWE-400 vector fields limit" 'psds-fields-limit
                  (stage-make-vector big "h" "g")))
  (assert-equal "1.7 CWE-20 invalid cng-opt tier" 'cogen-invalid-opt
                (set-cogen-cng-opt-tier! 'turbo))
  (set-car! *compiler-abort-on-error* orig-abort)
  (set-car! *compiler-suppress-diagnostics* orig-suppress))

;;; -----------------------------------------------------------------------
;;; Group 2: Phase O3 uniqueness-psds-scalar-frame-safe? Helper
;;; -----------------------------------------------------------------------
(display "\n--- Group 2: Phase O3 uniqueness-psds-scalar-frame-safe? ---\n")

(assert-equal "2.1 pure SRA scalar/vector-ref expr is safe" #t
              (uniqueness-psds-scalar-frame-safe? '(let ((a (vector-ref __slots 0))) (+ a 10))))
(assert-equal "2.2 mutation vector-set! rejected" #f
              (uniqueness-psds-scalar-frame-safe? '(begin (vector-set! __slots 0 1) 42)))
(assert-equal "2.3 control hazard call/cc rejected" #f
              (uniqueness-psds-scalar-frame-safe? '(call/cc (lambda (k) (k 1)))))

;;; -----------------------------------------------------------------------
;;; Group 3: parse-cogen-cng-opt-str CWE-20 Allowlist & Tier State
;;; -----------------------------------------------------------------------
(display "\n--- Group 3: --cng-opt=fast|opt Validation ---\n")

(assert-equal "3.1 parse fast" 'fast (parse-cogen-cng-opt-str "fast"))
(assert-equal "3.2 parse opt" 'opt (parse-cogen-cng-opt-str "opt"))
(assert-equal "3.3 reject unknown" #f (parse-cogen-cng-opt-str "aggressive"))
(assert-equal "3.4 reject empty" #f (parse-cogen-cng-opt-str ""))
(assert-equal "3.5 reject non-string" #f (parse-cogen-cng-opt-str 'fast))
(assert-equal "3.6 default tier is opt" 'opt (cogen-cng-opt-tier))
(set-cogen-cng-opt-tier! 'fast)
(assert-equal "3.7 set tier fast" 'fast (cogen-cng-opt-tier))
(set-cogen-cng-opt-tier! 'opt)
(assert-equal "3.8 restore tier opt" 'opt (cogen-cng-opt-tier))

;;; -----------------------------------------------------------------------
;;; Group 4: Synthesized <dsl>c CLI Tier Flags & Fail-Closed Code
;;; -----------------------------------------------------------------------
(display "\n--- Group 4: Synthesized <dsl>c --cng-opt=fast|opt ---\n")

(let ((cli-src (synthesize-compiler-cli-source
                "entry = expr\nexpr = term (('+' / '-') term)*\n"
                '() 'tagging "interp.scm" "gram.peg" 'entry)))
  (assert-equal "4.1 generated CLI has --cng-opt=fast" #t (%pt-str-contains? cli-src "--cng-opt=fast"))
  (assert-equal "4.2 generated CLI has --cng-opt=opt" #t (%pt-str-contains? cli-src "--cng-opt=opt"))
  (assert-equal "4.3 generated CLI has COGEN-INVALID-OPT" #t (%pt-str-contains? cli-src "COGEN-INVALID-OPT"))
  (assert-equal "4.4 generated CLI propagates --opt-level" #t (%pt-str-contains? cli-src "--opt-level")))

;; End of tests
