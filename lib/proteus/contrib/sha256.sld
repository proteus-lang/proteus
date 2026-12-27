;;; Traceability: docs/ref_r7rs_compliance.md
;;; Provenance: id=sha256 version=1.0.0 spdx=MIT source_sha256=4bec6da011f3706e5287ab1fc245c1ec35a4d5d415c8ba8be30e4ef6c2866da5
;;; Dual-Mode External .sld (Issue #1292): Native C99->LIR LTO / Portable R7RS
(define-library (proteus contrib sha256)
  (export
    make-sha256-context
    sha256-context?
    sha256-context-reset!
    with-sha256-context
    sha256-alloc-bytes
    sha256-read-bytes
    sha256-write-bytes!
    sha256-free-ptr
    sha256-crc32
    sha256-digest
    sha256-digest-hex)
  (import (scheme base))
  (cond-expand
    (proteus-native-ffi
      (import-c "third_party/c_libs/sha256/sha256_crc32.h"
                (sources "third_party/c_libs/sha256/sha256_crc32.c")
                (prefix "%native-sha256-")
                (callback #f)))
    (else))
  (cond-expand
    ((not proteus-native-ffi)
      (import (prefix (proteus contrib sha256 portable) %p-)))
    (else))
  (begin
    (cond-expand
      (proteus-native-ffi
        (define *nsha-mem-size* 262144)
        (define *nsha-null-guard* 4096)
        (define *nsha-hp-init* 4464)
        (define *nsha-active-mem* (cons (make-bytevector *nsha-mem-size* 0) '()))
        (define *nsha-active-hp* (cons *nsha-hp-init* '()))

        (define (%nsha-check-addr addr nbytes)
          (if (or (not (integer? addr)) (not (exact? addr)) (< addr *nsha-null-guard*))
              (error "sha256: invalid arena pointer (CWE-125/787)" addr))
          (if (or (not (integer? nbytes)) (not (exact? nbytes)) (< nbytes 0))
              (error "sha256: invalid arena byte count (CWE-190)" nbytes))
          (if (> (+ addr nbytes) *nsha-mem-size*)
              (error "sha256: arena access out of bounds (CWE-125/787)" addr nbytes))
          addr)

        (define (%nsha-run-with-restore before! thunk after!)
          (let ((done-box (cons #f '())))
            (let ((finish! (lambda ()
                             (if (not (car done-box))
                                 (begin (set-car! done-box #t) (after!))))))
              (dynamic-wind
                before!
                (lambda ()
                  (let ((res (guard (ex (else (finish!) (raise ex))) (thunk))))
                    (finish!)
                    res))
                finish!))))

        (define-record-type %sha256-ctx
          (%make-sha256-ctx mem-box hp-box)
          sha256-context?
          (mem-box %sha256-ctx-mem-box)
          (hp-box %sha256-ctx-hp-box))

        (define (make-sha256-context)
          (%make-sha256-ctx (cons (make-bytevector *nsha-mem-size* 0) '())
                            (cons *nsha-hp-init* '())))

        (define (sha256-context-reset! ctx)
          (if (not (sha256-context? ctx))
              (error "Expected library context (CWE-704)" ctx))
          (set-car! (%sha256-ctx-mem-box ctx) (make-bytevector *nsha-mem-size* 0))
          (set-car! (%sha256-ctx-hp-box ctx) *nsha-hp-init*)
          ctx)

        (define (with-sha256-context ctx thunk)
          (if (not (sha256-context? ctx))
              (error "Expected library context (CWE-704)" ctx))
          (if (not (procedure? thunk))
              (error "Expected thunk procedure (CWE-704)" thunk))
          (let ((prev-mem (car *nsha-active-mem*))
                (prev-hp (car *nsha-active-hp*))
                (mb (%sha256-ctx-mem-box ctx))
                (hb (%sha256-ctx-hp-box ctx)))
            (%nsha-run-with-restore
              (lambda ()
                (set-car! *nsha-active-mem* (car mb))
                (set-car! *nsha-active-hp* (car hb)))
              thunk
              (lambda ()
                (set-car! mb (car *nsha-active-mem*))
                (set-car! hb (car *nsha-active-hp*))
                (set-car! *nsha-active-mem* prev-mem)
                (set-car! *nsha-active-hp* prev-hp)))))

        (define (sha256-alloc-bytes n)
          (if (or (not (integer? n)) (not (exact? n)) (< n 0))
              (error "alloc-bytes: expected non-negative exact integer (CWE-190)" n))
          (let* ((aligned (if (= n 0) 16 (* (quotient (+ n 15) 16) 16)))
                 (ptr (car *nsha-active-hp*))
                 (next (+ ptr aligned)))
            (if (> next (- *nsha-mem-size* 1088))
                (error "Linear memory heap exhausted" n)
                (begin
                  (set-car! *nsha-active-hp* next)
                  ptr))))

        (define (sha256-read-bytes ptr len)
          (if (or (not (integer? len)) (not (exact? len)) (< len 0))
              (error "read-bytes: expected non-negative exact integer length (CWE-190)" len))
          (if (= len 0)
              (make-bytevector 0 0)
              (let ((base (%nsha-check-addr ptr len))
                    (out (make-bytevector len 0))
                    (mem (car *nsha-active-mem*)))
                (let loop ((i 0))
                  (if (>= i len)
                      out
                      (begin
                        (bytevector-u8-set! out i (bytevector-u8-ref mem (+ base i)))
                        (loop (+ i 1))))))))

        (define (sha256-write-bytes! ptr bv)
          (if (not (bytevector? bv))
              (error "write-bytes!: expected bytevector (CWE-704)" bv))
          (let ((len (bytevector-length bv)))
            (if (> len 0)
                (let ((base (%nsha-check-addr ptr len))
                      (mem (car *nsha-active-mem*)))
                  (let loop ((i 0))
                    (if (< i len)
                        (begin
                          (bytevector-u8-set! mem (+ base i) (bytevector-u8-ref bv i))
                          (loop (+ i 1)))))))
            len))

        (define (sha256-free-ptr ptr) 0)

        (define (%nsha-check-buf name a len)
          (if (not (or (not a) (bytevector? a) (and (integer? a) (exact? a) (>= a 0))))
              (error (string-append name ": expected bytevector, #f, or ptr (CWE-704)") a))
          (if (not (and (integer? len) (exact? len)))
              (error (string-append name ": expected exact integer (CWE-704)") len))
          (if (bytevector? a)
              (if (or (< len 0) (> len (bytevector-length a)))
                  (error (string-append name ": buffer length out of bounds (CWE-125/787)") len (bytevector-length a)))))

        (define (sha256-crc32 a0 a1)
          (%nsha-check-buf "sha256-crc32" a0 a1)
          (let ((b0 (if (and (integer? a0) (exact? a0))
                        (sha256-read-bytes a0 a1)
                        a0)))
            (%native-sha256-crc32 b0 a1)))

        (define (sha256-digest a0 a1 a2 a3)
          (%nsha-check-buf "sha256-digest" a0 a1)
          (%nsha-check-buf "sha256-digest" a2 a3)
          (let ((b0 (if (and (integer? a0) (exact? a0))
                        (sha256-read-bytes a0 a1)
                        a0))
                (b2 (if (and (integer? a2) (exact? a2))
                        (begin (%nsha-check-addr a2 a3) (make-bytevector a3 0))
                        a2)))
            (let ((rc (%native-sha256-digest b0 a1 b2 a3)))
              (if (and (integer? a2) (exact? a2) (> rc 0))
                  (sha256-write-bytes! a2 b2))
              rc)))

        (define (sha256-digest-hex a0 a1 a2 a3)
          (%nsha-check-buf "sha256-digest-hex" a0 a1)
          (%nsha-check-buf "sha256-digest-hex" a2 a3)
          (let ((b0 (if (and (integer? a0) (exact? a0))
                        (sha256-read-bytes a0 a1)
                        a0))
                (b2 (if (and (integer? a2) (exact? a2))
                        (begin (%nsha-check-addr a2 a3) (make-bytevector a3 0))
                        a2)))
            (let ((rc (%native-sha256-digest_hex b0 a1 b2 a3)))
              (if (and (integer? a2) (exact? a2) (> rc 0))
                  (sha256-write-bytes! a2 b2))
              rc))))
      (else
        (define make-sha256-context %p-make-portable-context)
        (define sha256-context? %p-portable-context?)
        (define sha256-context-reset! %p-portable-context-reset!)
        (define with-sha256-context %p-with-portable-context)
        (define sha256-alloc-bytes %p-sha256-alloc-bytes)
        (define sha256-read-bytes %p-sha256-read-bytes)
        (define sha256-write-bytes! %p-sha256-write-bytes!)
        (define sha256-free-ptr %p-sha256-free-ptr)
        (define sha256-crc32 %p-sha256-crc32)
        (define sha256-digest %p-sha256-digest)
        (define sha256-digest-hex %p-sha256-digest-hex)))))
