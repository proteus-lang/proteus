;;; =======================================================================
;;; R7RS-large / R6RS Standard Library: (scheme bytevector)
;;; Conforms to R6RS Bytevector Endianness & Multi-byte Integer Operations
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme bytevector)
  (export
    endianness
    native-endianness
    bytevector-s8-ref
    bytevector-s8-set!
    bytevector-u16-ref
    bytevector-s16-ref
    bytevector-u16-set!
    bytevector-s16-set!
    bytevector-u16-native-ref
    bytevector-s16-native-ref
    bytevector-u16-native-set!
    bytevector-s16-native-set!
    bytevector-u32-ref
    bytevector-s32-ref
    bytevector-u32-set!
    bytevector-s32-set!
    bytevector-u32-native-ref
    bytevector-s32-native-ref
    bytevector-u32-native-set!
    bytevector-s32-native-set!
    bytevector-u64-ref
    bytevector-s64-ref
    bytevector-u64-set!
    bytevector-s64-set!
    bytevector-u64-native-ref
    bytevector-s64-native-ref
    bytevector-u64-native-set!
    bytevector-s64-native-set!
    bytevector-uint-ref
    bytevector-sint-ref
    bytevector-uint-set!
    bytevector-sint-set!
    bytevector->u8-list
    u8-list->bytevector
    bytevector-fill!)
  (include "../core/bytevector_r6rs.scm"))
