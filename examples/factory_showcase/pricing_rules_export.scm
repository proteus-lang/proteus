;;; =======================================================================
;;; Direct Cogen x Export Factory Showcase Module (#1338)
;;;
;;; Specialized exportable pricing & protocol-header validation rules.
;;; Compatible with ALL 5 export targets:
;;;   shared (.so + CMake/pkg-config + Python/Rust/Go/C++ bindings),
;;;   wasm (0-import Wasm32), wasm-component (WIT + .component.wasm),
;;;   rust-lib (#![forbid(unsafe_code)] #![no_std]),
;;;   go-lib (zero-cgo pure Go)
;;; =======================================================================

(define-export (eval-order-price (tier i64) (qty i64) (unit-price i64)) -> i64
  (let ((gross (* qty unit-price)))
    (cond
      ((and (= tier 2) (>= qty 100)) (quotient (* (quotient (* gross 80) 100) 95) 100))
      ((= tier 2) (quotient (* gross 80) 100))
      ((and (= tier 1) (>= qty 100)) (quotient (* (quotient (* gross 90) 100) 95) 100))
      ((= tier 1) (quotient (* gross 90) 100))
      ((>= qty 100) (quotient (* gross 95) 100))
      (else gross))))

(define-export (validate-header-checksum (payload bytes-slice)) -> i64
  (let ((n (bytevector-length payload)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          (modulo acc 256)
          (loop (+ i 1) (+ acc (bytevector-u8-ref payload i)))))))

(define-export (echo-payload (payload bytes-slice) (out bytes-out)) -> status-i32
  payload)
