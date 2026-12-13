;;; =======================================================================
;;; R7RS Library: (proteus synapse registry)
;;; Conforms to DSN-37 Section 8.4.5 & Section 14.8 Task 6.4 (Issue #669)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (proteus synapse registry)
  (export
    <process-registry>
    process-registry?
    make-process-registry
    <registry-entry>
    registry-entry?
    registry-entry-name
    registry-entry-target
    registry-entry-epoch
    current-synapse-registry
    set-default-synapse-registry!
    synapse-register!
    synapse-unregister!
    synapse-unregister-target!
    synapse-whereis
    synapse-rebind!
    synapse-send-named!
    synapse-registered-names
    synapse-registry-count
    synapse-registry-clear!
    synapse-enable-supervisor-rebind!
    synapse-enable-termination-unregister!
    *registry-max-entries*)

  (import
    (scheme base))

  (include "src/runtime/concurrency/registry.scm"))

