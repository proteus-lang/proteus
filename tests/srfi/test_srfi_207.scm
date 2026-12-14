;;; =======================================================================
;;; Proteus SRFI 207 & (scheme bytevector) Test Suite (Issue #1118)
;;; Portable across all 4 interpreter modes AND AOT ELF (--target=elf).
;;; =======================================================================

(import (scheme base)
        (scheme write)
        (srfi 207)
        (scheme bytevector))

(define (assert-true msg cond-val)
  (if (not cond-val)
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (assert-eq msg expected actual)
  (if (not (equal? expected actual))
      (begin
        (display "FAIL: ")
        (display msg)
        (display " expected=")
        (write expected)
        (display " actual=")
        (write actual)
        (newline)
        (exit 1))))

(define (run-srfi-207-tests)
  ;; 1. Constructors, generator, list conversion & negative validation (CWE-20)
  (let ((bs (bytestring "HTTP" #\/ "1.1" 13 10)))
    (assert-eq "bytestring len" 10 (bytevector-length bs))
    (assert-eq "bytestring->list" '(#\H #\T #\T #\P #\/ #\1 #\. #\1 13 10)
               (bytestring->list (bytestring "HTTP/1.1" 13 10)))
    (let ((gen (make-bytestring-generator "A" 66 #\C)))
      (assert-eq "gen 0" 65 (gen))
      (assert-eq "gen 1" 66 (gen))
      (assert-eq "gen 2" 67 (gen))
      (assert-true "gen eof" (eof-object? (gen))))
    (let ((dst (make-bytevector 5 0)))
      (make-bytestring! dst 1 (list "XY" 90))
      (assert-eq "make-bytestring!" '(0 88 89 90 0) (bytevector->u8-list dst))))

  (assert-true "bytestring rejects non-ASCII char"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (bytestring (integer->char 200))
                 #f))
  (assert-true "bytestring rejects out-of-range byte 256"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (bytestring 256)
                 #f))

  ;; 2. Hex & RFC 4648 Base64 codecs + negative tests
  (let ((raw (bytestring 0 1 15 16 171 255)))
    (assert-eq "hex encode" "00010f10abff" (bytevector->hex-string raw))
    (assert-true "hex roundtrip" (bytevector=? raw (hex-string->bytevector "00010F10abFF"))))
  (assert-true "hex rejects odd length"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (hex-string->bytevector "abc")
                 #f))
  (assert-true "hex rejects non-hex"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (hex-string->bytevector "0g")
                 #f))

  (assert-eq "base64 empty" "" (bytevector->base64 (bytestring)))
  (assert-eq "base64 f" "Zg==" (bytevector->base64 (bytestring "f")))
  (assert-eq "base64 fo" "Zm8=" (bytevector->base64 (bytestring "fo")))
  (assert-eq "base64 foo" "Zm9v" (bytevector->base64 (bytestring "foo")))
  (assert-eq "base64 foobar" "Zm9vYmFy" (bytevector->base64 (bytestring "foobar")))
  (assert-true "base64 decode fo"
               (bytevector=? (bytestring "fo") (base64->bytevector "Zm8=")))
  (assert-eq "base64 url-safe" "--__"
             (bytevector->base64 (hex-string->bytevector "fbefff") "-_"))
  (let* ((url-b64 (bytevector->base64 (hex-string->bytevector "fbefff") "-_")))
    (assert-true "base64 url-safe roundtrip"
                 (bytevector=? (hex-string->bytevector "fbefff")
                               (base64->bytevector url-b64 "-_"))))
  (assert-true "base64 rejects bad length"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (base64->bytevector "Zg=")
                 #f))
  (assert-true "base64 rejects invalid char"
               (guard (ex ((bytestring-error? ex) #t) (else #f))
                 (base64->bytevector "Zm$=")
                 #f))

  ;; 3. Comparisons, search, break/span, split/join, replace, trim
  (assert-true "bytestring=?" (bytestring=? (bytestring "ab") (bytestring "ab")))
  (assert-true "bytestring<?" (bytestring<? (bytestring "ab") (bytestring "ac")))
  (assert-eq "index colon" 4 (bytestring-index (bytestring "Host: localhost") #\:))
  (assert-eq "index-right o" 12 (bytestring-index-right (bytestring "Host: localhost") #\o))
  (call-with-values
    (lambda () (bytestring-break (bytestring "Content-Length: 42") #\:))
    (lambda (k v)
      (assert-true "break prefix" (bytevector=? (bytestring "Content-Length") k))
      (assert-true "break suffix" (bytevector=? (bytestring ": 42") v))))
  (call-with-values
    (lambda () (bytestring-span (bytestring "   abc") #\space))
    (lambda (ws rest)
      (assert-eq "span ws len" 3 (bytevector-length ws))
      (assert-true "span rest" (bytevector=? (bytestring "abc") rest))))

  (let* ((crlf (bytestring 13 10))
         (req (bytestring "GET / HTTP/1.1" 13 10 "Host: ex" 13 10))
         (lines (bytestring-split req crlf 'suffix)))
    (assert-eq "split suffix count" 2 (length lines))
    (assert-true "split line 0" (bytevector=? (bytestring "GET / HTTP/1.1") (car lines)))
    (assert-true "split line 1" (bytevector=? (bytestring "Host: ex") (cadr lines)))
    (assert-true "join back"
                 (bytevector=? req (bytestring-join lines crlf 'suffix))))

  (assert-true "starts-with?" (bytestring-starts-with? (bytestring "GET /index.html") (bytestring "GET ")))
  (assert-true "ends-with?" (bytestring-ends-with? (bytestring "index.html") (bytestring ".html")))
  (assert-eq "contains" 6 (bytestring-contains (bytestring "hello world") (bytestring "world")))
  (assert-true "replace"
               (bytevector=? (bytestring "GET /v2 HTTP/1.1")
                             (bytestring-replace (bytestring "GET /v1 HTTP/1.1") (bytestring "v2") 5 7)))
  (assert-true "trim-both"
               (bytevector=? (bytestring "val")
                             (bytestring-trim-both (bytestring " \t val\r\n"))))
  (assert-true "pad left"
               (bytevector=? (bytestring "0042") (bytestring-pad (bytestring "42") 4 #\0)))

  ;; 4. (scheme bytevector) R6RS endianness & multi-byte codecs
  (assert-eq "endianness big" 'big (endianness big))
  (assert-eq "endianness little" 'little (endianness little))
  (assert-eq "native-endianness" 'little (native-endianness))

  (let ((bv (make-bytevector 16 0)))
    (bytevector-s8-set! bv 0 -42)
    (assert-eq "s8-ref" -42 (bytevector-s8-ref bv 0))

    (bytevector-u16-set! bv 1 4660 (endianness big)) ; 0x1234
    (assert-eq "u16 big hi" 18 (bytevector-u8-ref bv 1))
    (assert-eq "u16 big lo" 52 (bytevector-u8-ref bv 2))
    (assert-eq "u16 big ref" 4660 (bytevector-u16-ref bv 1 (endianness big)))

    (bytevector-s16-set! bv 3 -1234 (endianness little))
    (assert-eq "s16 little ref" -1234 (bytevector-s16-ref bv 3 (endianness little)))

    (bytevector-u32-set! bv 5 305419896 (endianness big)) ; 0x12345678
    (assert-eq "u32 big ref" 305419896 (bytevector-u32-ref bv 5 (endianness big)))
    (bytevector-s32-set! bv 5 -2000000000 (endianness little))
    (assert-eq "s32 little ref" -2000000000 (bytevector-s32-ref bv 5 (endianness little)))

    (bytevector-s64-set! bv 8 -9000000000000 (endianness big))
    (assert-eq "s64 big ref" -9000000000000 (bytevector-s64-ref bv 8 (endianness big)))
    (bytevector-u64-set! bv 8 72623859790382856 (endianness little)) ; 0x0102030405060708
    (assert-eq "u64 little ref" 72623859790382856 (bytevector-u64-ref bv 8 (endianness little)))
    (assert-eq "u64 byte0" 8 (bytevector-u8-ref bv 8))

    ;; Native accessors & 3-byte uint
    (bytevector-u32-native-set! bv 0 16909060)
    (assert-eq "u32 native ref" 16909060 (bytevector-u32-native-ref bv 0))
    (bytevector-uint-set! bv 4 11259375 (endianness big) 3) ; 0xABCDEF
    (assert-eq "3-byte uint big" 11259375 (bytevector-uint-ref bv 4 (endianness big) 3))

    ;; OOB negative guard
    (assert-true "OOB u32-ref raises error"
                 (guard (ex (else #t))
                   (bytevector-u32-ref bv 14 (endianness big))
                   #f)))

  (let ((u8bv (u8-list->bytevector '(1 2 255))))
    (assert-eq "u8-list roundtrip" '(1 2 255) (bytevector->u8-list u8bv))
    (bytevector-fill! u8bv 77)
    (assert-eq "bytevector-fill!" '(77 77 77) (bytevector->u8-list u8bv))))

(run-srfi-207-tests)
(display "PASS\n")
(flush-output-port)
