;;; =======================================================================
;;; Proteus Synapse Dual-Plane Embedded DSL Sample (Issue #1139)
;;; Zero-libc standalone AOT ELF with compile-time affine validation,
;;; zero dynamic GC collections, and bounded Fuel preemption.
;;;
;;; Build:
;;;   ./build/proteus-modular --enable-synapse-planes --nostdlib --target=elf \
;;;     -o build/embedded_data_plane_dsl examples/synapse/embedded_data_plane_dsl.scm
;;; =======================================================================

(define-data-plane (eval-packet-rule status latency port is-ext)
  (if (and (>= status 500) (> latency 200))
      2
      (if (and (= port 22) (= is-ext 1))
          1
          0)))

(define-data-plane (run-bounded-batch remaining acc)
  (if (<= remaining 0)
      acc
      (let ((d0 (eval-packet-rule 200 50 443 1))
            (d1 (eval-packet-rule 200 50 22 1))
            (d2 (eval-packet-rule 503 250 443 1)))
        (run-bounded-batch (- remaining 1) (+ acc (+ d0 (+ d1 d2)))))))

;; 10 iterations * (0 + 1 + 2) = 30 -> deterministic bounded result
(run-bounded-batch 10 0)
