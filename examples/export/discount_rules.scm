;;; =======================================================================
;;; C ABI Export Example: Discount & Payload Rules (Issue #1138)
;;; Compiles via:
;;;   ./bin/proteus export --target=c-lib  --module-name discount -o build/libdiscount examples/export/discount_rules.scm
;;;   ./bin/proteus export --target=shared --module-name discount -o build/libdiscount.so examples/export/discount_rules.scm
;;; =======================================================================

(define-export (eval-discount (tier i64) (amount i64)) -> i64
  (cond
    ((= tier 2) (quotient (* amount 80) 100))
    ((= tier 1) (quotient (* amount 90) 100))
    (else amount)))

(define-export (checksum-bytes (payload bytes-slice)) -> i64
  (let ((n (bytevector-length payload)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          acc
          (loop (+ i 1) (+ acc (bytevector-u8-ref payload i)))))))

(define-export (echo-bytes (payload bytes-slice) (out bytes-out)) -> status-i32
  payload)
