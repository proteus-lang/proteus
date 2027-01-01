;;; =======================================================================
;;; Shared Export-Layer Cross-Backend Differential Oracle Fixture (#1337)
;;; Compatible with ALL 5 export targets:
;;;   1. Reference (<lir-vm> / bin/proteus-vm)
;;;   2. C Shared Library (--target=shared, .so)
;;;   3. Wasm32 (--target=wasm, Node.js)
;;;   4. Safe Rust (--target=rust-lib, rustc)
;;;   5. Zero-cgo Pure Go (--target=go-lib, go test)
;;; =======================================================================

(define-export (eval-tier (tier i64) (amount i64)) -> i64
  (cond
    ((= tier 2) (quotient (* amount 80) 100))
    ((= tier 1) (quotient (* amount 90) 100))
    (else amount)))

(define-export (arith-boundary (a i64) (b i64)) -> i64
  (+ (* a 3) (- b 7)))

(define-export (fact-loop (n i64)) -> i64
  (if (<= n 1)
      1
      (let loop ((i n) (acc 1))
        (if (<= i 1)
            acc
            (loop (- i 1) (* acc i))))))

(define-export (gcd-loop (a i64) (b i64)) -> i64
  (let loop ((x a) (y b))
    (if (= y 0)
        x
        (loop y (modulo x y)))))

(define-export (clamp3 (x i64) (lo i64) (hi i64)) -> i64
  (cond
    ((< x lo) lo)
    ((> x hi) hi)
    (else x)))

(define-export (checksum-bytes (payload bytes-slice)) -> i64
  (let ((n (bytevector-length payload)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          acc
          (loop (+ i 1) (+ acc (bytevector-u8-ref payload i)))))))

(define-export (echo-bytes (payload bytes-slice) (out bytes-out)) -> status-i32
  payload)
