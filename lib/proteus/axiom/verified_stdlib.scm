;;; =======================================================================
;;; Proteus Axiom Dogfooding Library: Verified Standard Utilities
;;; Covers Issue #1342 (define/total, define/verified, define-theorem)
;;; =======================================================================
;;; Self-hosting constraints:
;;;   - Strictly 2-arg arithmetic (+, -, *)
;;;   - Zero local set!, zero Gauche branches
;;;   - Every function is verified statically by Axiom (0 proof errors)
;;;   - All define-theorem proofs erase completely to 0 runtime bytes
;;; =======================================================================

;; 1. verified-abs (non-recursive total utility)
(define/total (verified-abs x)
  (if (< x 0) (- 0 x) x))

;; 2. verified-min (non-recursive total utility)
(define/total (verified-min a b)
  (if (<= a b) a b))

;; 3. verified-max (non-recursive total utility)
(define/total (verified-max a b)
  (if (>= a b) a b))

;; 4. verified-clamp (bounded integer clamp)
(define/total (verified-clamp x lo hi)
  (cond
    ((< x lo) lo)
    ((> x hi) hi)
    (else x)))

;; 5. verified-sum-to (triangular sum via tail recursion, :measure n)
(define/total (verified-sum-to n acc) :measure n
  (if (<= n 0)
      acc
      (verified-sum-to (- n 1) (+ acc n))))

;; 6. verified-pow-nat (integer exponentiation, :measure e)
(define/total (verified-pow-nat base e acc) :measure e
  (if (<= e 0)
      acc
      (verified-pow-nat base (- e 1) (* acc base))))

;; 7. verified-countdown-sum (step-down accumulator, :measure n)
(define/total (verified-countdown-sum n step acc) :measure n
  (if (<= n 0)
      acc
      (if (<= step 0)
          acc
          (verified-countdown-sum (- n step) step (+ acc n)))))

;; 8. verified-list-len (structural recursion on pairs)
(define/total (verified-list-len xs acc)
  (if (null? xs)
      acc
      (verified-list-len (cdr xs) (+ acc 1))))

;; 9. verified-list-append (structural recursion on pairs)
(define/total (verified-list-append xs ys)
  (if (null? xs)
      ys
      (cons (car xs) (verified-list-append (cdr xs) ys))))

;; 10. verified-vec-sum (bounds-checked vector scan with static BCE)
(define/total (verified-vec-sum v i acc) :measure (- (vector-length v) i)
  (if (or (< i 0) (>= i (vector-length v)))
      acc
      (verified-vec-sum v (+ i 1) (+ acc (vector-ref/checked v i)))))

;; 11. verified-vec-get (refinement-typed vector lookup with static BCE)
(define/verified (verified-vec-get (v vector)
                                   (i (where i (and (>= i 0) (< i (vector-length v))))))
  (vector-ref v i))

;; 12. verified-bv-u8-get (refinement-typed bytevector lookup with static BCE)
(define/verified (verified-bv-u8-get (bv bytevector)
                                     (i (where i (and (>= i 0) (< i (bytevector-length bv))))))
  (bytevector-u8-ref bv i))

;; -----------------------------------------------------------------------
;; Verified Theorems (0-byte erased at compile time)
;; -----------------------------------------------------------------------

(define-theorem thm_verified_abs_nonneg
  (forall (x) (>= (verified-abs x) 0))
  :proof ((unfold verified-abs) split-if simp-arithmetic simp-arithmetic))

(define-theorem thm_verified_min_le_left
  (forall (a b) (<= (verified-min a b) a))
  :proof ((unfold verified-min) split-if simp-arithmetic simp-arithmetic))

(define-theorem thm_verified_max_ge_right
  (forall (a b) (>= (verified-max a b) b))
  :proof ((unfold verified-max) split-if simp-arithmetic simp-arithmetic))

(define-theorem thm_verified_nat_nonneg
  (forall ((n (>= 0))) (>= (+ n 1) 1))
  :proof ((induct-nat n) simp-arithmetic omega-lia))

(define-theorem thm_verified_lia_chain
  (forall ((x (>= 0)) (y (>= 0)) (z (>= 0)))
    (<= (+ x y) (+ (+ x y) z)))
  :proof (omega-lia))

(define-theorem thm_verified_xor_self_zero
  (forall (x) (= (bitwise-xor x x) 0))
  :proof (bv-decide))
