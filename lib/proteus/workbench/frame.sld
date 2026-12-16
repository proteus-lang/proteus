;;; =======================================================================
;;; Proteus Language Workbench Library: (proteus workbench frame)
;;; Conforms to DSN-33-22 §2 / §5, DSN-33-25 §2.2 & Issue #1134
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus workbench frame)
  (export
    wb-frame-empty
    wb-frame-alloc-slot!
    wb-frame-lookup-slot
    wb-frame-slot-count
    wb-frame-slot-names
    wb-frame-emit-ref
    wb-frame-emit-set!
    wb-make-dual-span
    wb-dual-span?
    wb-dual-span-guest-file
    wb-dual-span-guest-line
    wb-dual-span-guest-col
    wb-dual-span-interp-file
    wb-dual-span-interp-line
    wb-dual-span-interp-col)
  (import
    (scheme base))
  (include "frame_impl.scm"))
