;;; =======================================================================
;;; Proteus Compiler: Common MIR / LIR Taint & Constant-Time SAST Rules
;;; Conforms to DSN-33-42 (§10.2.2, §11.3.5), DSN-33-46 & Issue #1319
;;; =======================================================================
;;; Provides 4 declarative cross-frontend rules over L_mir_ssa / L_lir_core
;;; registered on src/core/sast_rule_engine.scm:
;;;   1. SAST-TAINT-001-ALLOC-SIZE (CWE-789: tainted allocation size)
;;;   2. SAST-TAINT-002-INDEX      (CWE-129: tainted memory index/offset)
;;;   3. SAST-TAINT-003-IND-CALL   (CWE-94:  tainted indirect call target)
;;;   4. SAST-CRYPTO-001-TIMING    (CWE-208: secret-dependent branch/addr)
;;;
;;; Self-hosting constraints:
;;;   - Zero local/global set! (boxed cells only)
;;;   - Binary + and * only; 1- or 2-arg - only
;;;   - No letrec, no dotted variadics, no first-class car/cdr, zero eval/load
;;;   - Zero Gauche dependencies
;;; =======================================================================

(define *sast-mir-taint-rules-enabled* (cons #t '()))
(define *sast-mir-taint-rules-registered* (cons #f '()))

(define (sast-enable-mir-taint-rules!)
  (set-car! *sast-mir-taint-rules-enabled* #t))

(define (sast-disable-mir-taint-rules!)
  (set-car! *sast-mir-taint-rules-enabled* #f))

(define (sast-mir-taint-rules-enabled?)
  (car *sast-mir-taint-rules-enabled*))

(define (sast-register-mir-taint-rules!)
  ;; -------------------------------------------------------------------
  ;; 1. SAST-TAINT-001-ALLOC-SIZE (CWE-789)
  ;; -------------------------------------------------------------------
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-001-ALLOC-SIZE")
      (cwe "CWE-789")
      (severity error)
      (target-ir lir)
      (head-tags (%alloc %managed-alloc))
      (:match ((or %alloc %managed-alloc) ?dst ?sz _ ...))
      (:where (and (tainted? ?sz) (not (bounds-checked? ?sz))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted allocation size ?sz passed to allocator")
      (fix-hint "Validate 0 < ?sz <= max_limit before allocating memory.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-001-ALLOC-SIZE")
      (cwe "CWE-789")
      (severity error)
      (target-ir lir)
      (head-tags (%c-call))
      (:match (%c-call (or "malloc" malloc) _ ...))
      (:where (and (tainted? '%arg0) (not (bounds-checked? '%arg0))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted allocation size %arg0 passed to malloc")
      (fix-hint "Validate 0 < size <= max_limit before calling malloc.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-001-ALLOC-SIZE")
      (cwe "CWE-789")
      (severity error)
      (target-ir lir)
      (head-tags (%c-call))
      (:match (%c-call (or "calloc" calloc) _ ...))
      (:where (or (and (tainted? '%arg0) (not (bounds-checked? '%arg0)))
                  (and (tainted? '%arg1) (not (bounds-checked? '%arg1)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted count or element size passed to calloc")
      (fix-hint "Validate both count and element size bounds before calling calloc.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-001-ALLOC-SIZE")
      (cwe "CWE-789")
      (severity error)
      (target-ir lir)
      (head-tags (%c-call))
      (:match (%c-call (or "realloc" realloc) _ ...))
      (:where (and (tainted? '%arg1) (not (bounds-checked? '%arg1))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted allocation size %arg1 passed to realloc")
      (fix-hint "Validate 0 < new_size <= max_limit before calling realloc.")))

  ;; -------------------------------------------------------------------
  ;; 2. SAST-TAINT-002-INDEX (CWE-129) — address/offset operands only
  ;; -------------------------------------------------------------------
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%load %load-byte-zx))
      (:match ((or %load %load-byte-zx) ?dst ?base ?off))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in load")
      (fix-hint "Guard index/offset with lower and upper bounds checks before loading.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%load %load-byte-zx))
      (:match ((or %load %load-byte-zx) ?dst (%mem ?base ?off)))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in load")
      (fix-hint "Guard index/offset with lower and upper bounds checks before loading.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%load-typed))
      (:match (%load-typed ?mty ?dst ?base ?off))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in typed load")
      (fix-hint "Guard index/offset with lower and upper bounds checks before %load-typed.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%store %store-byte))
      (:match ((or %store %store-byte) ?base ?off ?val))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in store")
      (fix-hint "Guard index/offset with lower and upper bounds checks before storing.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%store %store-byte))
      (:match ((or %store %store-byte) (%mem ?base ?off) ?val))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in store")
      (fix-hint "Guard index/offset with lower and upper bounds checks before storing.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-002-INDEX")
      (cwe "CWE-129")
      (severity error)
      (target-ir lir)
      (head-tags (%store-typed))
      (:match (%store-typed ?mty ?base ?off ?val))
      (:where (or (and (tainted? ?base) (not (bounds-checked? ?base)))
                  (and (tainted? ?off) (not (bounds-checked? ?off)))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted memory base/offset (?base + ?off) in typed store")
      (fix-hint "Guard index/offset with lower and upper bounds checks before %store-typed.")))

  ;; -------------------------------------------------------------------
  ;; 3. SAST-TAINT-003-IND-CALL (CWE-94)
  ;; -------------------------------------------------------------------
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-TAINT-003-IND-CALL")
      (cwe "CWE-94")
      (severity error)
      (target-ir lir)
      (head-tags (%call-indirect))
      (:match (%call-indirect ?target _ ...))
      (:where (and (tainted? ?target) (not (bounds-checked? ?target))))
      (:suppress-if-sealed :bounds-checked)
      (message "Unchecked tainted indirect call target ?target")
      (fix-hint "Validate ?target against a static function-pointer allowlist before %call-indirect.")))

  ;; -------------------------------------------------------------------
  ;; 4. SAST-CRYPTO-001-TIMING (CWE-208)
  ;; -------------------------------------------------------------------
  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%jump-cond))
      (:match (%jump-cond ?cc ?lbl))
      (:where (secret? '%flags))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent conditional branch %jump-cond ?cc ?lbl (timing side-channel)")
      (fix-hint "Replace secret-dependent branch with branchless %cmov or bitwise mask select.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%jump-if-zero))
      (:match (%jump-if-zero ?lbl))
      (:where (secret? '%flags))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent conditional branch %jump-if-zero ?lbl (timing side-channel)")
      (fix-hint "Replace secret-dependent branch with branchless %cmov or bitwise mask select.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%jump-if-zero))
      (:match (%jump-if-zero ?reg ?lbl))
      (:where (or (secret? ?reg) (secret? '%flags)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent conditional branch %jump-if-zero ?reg ?lbl (timing side-channel)")
      (fix-hint "Replace secret-dependent branch with branchless %cmov or bitwise mask select.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%jump-if-false %jump-if))
      (:match ((or %jump-if-false %jump-if) ?reg _ ...))
      (:where (secret? ?reg))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent conditional branch on ?reg (timing side-channel)")
      (fix-hint "Replace secret-dependent branch with branchless %cmov or bitwise mask select.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%load %load-byte-zx))
      (:match ((or %load %load-byte-zx) ?dst ?base ?off))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent memory load address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid indexing lookup tables with secret values; use constant-time masked scan.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%load %load-byte-zx))
      (:match ((or %load %load-byte-zx) ?dst (%mem ?base ?off)))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent memory load address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid indexing lookup tables with secret values; use constant-time masked scan.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%load-typed))
      (:match (%load-typed ?mty ?dst ?base ?off))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent typed memory load address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid indexing lookup tables with secret values; use constant-time masked scan.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%store %store-byte))
      (:match ((or %store %store-byte) ?base ?off ?val))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent memory store address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid writing to secret-indexed addresses; use constant-time masked updates.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%store %store-byte))
      (:match ((or %store %store-byte) (%mem ?base ?off) ?val))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent memory store address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid writing to secret-indexed addresses; use constant-time masked updates.")))

  (sast-register-declarative-rule!
   '(sast-rule
      (id "SAST-CRYPTO-001-TIMING")
      (cwe "CWE-208")
      (severity error)
      (target-ir lir)
      (head-tags (%store-typed))
      (:match (%store-typed ?mty ?base ?off ?val))
      (:where (or (secret? ?base) (secret? ?off)))
      (:suppress-if-sealed :constant-time)
      (message "Secret-dependent typed memory store address (?base + ?off) (cache timing side-channel)")
      (fix-hint "Avoid writing to secret-indexed addresses; use constant-time masked updates.")))

  (set-car! *sast-mir-taint-rules-registered* #t)
  #t)

(define (sast-ensure-mir-taint-rules!)
  (if (and (car *sast-mir-taint-rules-enabled*)
           (not (car *sast-mir-taint-rules-registered*)))
      (sast-register-mir-taint-rules!)
      #f))

(sast-add-reset-hook!
 (lambda ()
   (set-car! *sast-mir-taint-rules-registered* #f)))
