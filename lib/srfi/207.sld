;;; =======================================================================
;;; SRFI Standard Library: (srfi 207)
;;; Conforms to SRFI 207: String-notated bytevectors (Bytestrings)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 207)
  (export
    bytestring-error?
    bytestring
    make-bytestring
    make-bytestring!
    make-bytestring-generator
    bytestring->list
    bytevector->hex-string
    hex-string->bytevector
    bytevector->base64
    base64->bytevector
    bytestring=?
    bytestring<?
    bytestring>?
    bytestring<=?
    bytestring>=?
    bytestring-index
    bytestring-index-right
    bytestring-break
    bytestring-span
    bytestring-split
    bytestring-join
    bytestring-starts-with?
    bytestring-ends-with?
    bytestring-contains
    bytestring-replace
    bytestring-pad
    bytestring-pad-right
    bytestring-trim
    bytestring-trim-right
    bytestring-trim-both)
  (include "../core/bytestring.scm"))
