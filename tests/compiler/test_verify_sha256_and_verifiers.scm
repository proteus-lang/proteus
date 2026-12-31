;;; =======================================================================
;;; Unit Tests: FIPS 180-4 SHA-256 & Optimized Verifier Cores (#1435)
;;; Verifies:
;;;   1. verify_sha256_core.scm constant-shift pre-masked rotr32 matches
;;;      NIST FIPS 180-4 vectors (0, 3, 55, 56, 63, 64, 65, 128, 1M 'a')
;;;      and streaming 7-byte chunks == in-memory single-shot.
;;;   2. verify_wasm_stubs_parity_core.scm %vwsp-extract-define-sig-bv,
;;;      %vwsp-count-ws-tokens-bv, and O(1) hash table lookups.
;;;   3. verify_pages_site_core.scm zero-alloc %vps-find-substr,
;;;      %vps-find-substr-ci, %vps-has-prefix?, %vps-has-suffix-ci?.
;;;   4. verify_public_claims_core.scm zero-alloc %vpc-find-substr.
;;; =======================================================================

(define *tvs-pass* (cons 0 '()))
(define *tvs-fail* (cons 0 '()))

(define (tvs-assert label ok?)
  (if ok?
      (set-car! *tvs-pass* (+ (car *tvs-pass*) 1))
      (begin
        (set-car! *tvs-fail* (+ (car *tvs-fail*) 1))
        (display "FAIL: ")
        (display label)
        (newline))))

(define (tvs-assert-equal label expected actual)
  (if (equal? expected actual)
      (set-car! *tvs-pass* (+ (car *tvs-pass*) 1))
      (begin
        (set-car! *tvs-fail* (+ (car *tvs-fail*) 1))
        (display "FAIL: ")
        (display label)
        (display " expected=") (write expected)
        (display " actual=") (write actual)
        (newline))))

(define (tvs-stream-hex bv chunk-sz)
  (let ((ctx (%vsha-make-ctx))
        (n (bytevector-length bv)))
    (let loop ((off 0))
      (if (< off n)
          (let* ((rem (- n off))
                 (take (if (< rem chunk-sz) rem chunk-sz))
                 (sub (make-bytevector take 0)))
            (bytevector-copy! sub 0 bv off (+ off take))
            (%vsha-update! ctx sub)
            (loop (+ off take)))
          (vsha-bytes->hex (%vsha-finalize! ctx))))))

(define (tvs-run-tests)
  ;; 1. NIST FIPS 180-4 SHA-256 vectors & padding boundaries
  (tvs-assert-equal "sha256-empty"
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    (vsha-sha256-string-hex ""))
  (tvs-assert-equal "sha256-abc"
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    (vsha-sha256-string-hex "abc"))
  (tvs-assert-equal "sha256-nist-56"
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
    (vsha-sha256-string-hex "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"))

  (for-each
   (lambda (spec)
     (let* ((len (car spec))
            (expected (cdr spec))
            (bv (make-bytevector len 97))) ; 'a' = 97
       (tvs-assert-equal (string-append "sha256-oneshot-" (number->string len))
         expected (vsha-sha256-hex bv))
       (tvs-assert-equal (string-append "sha256-stream7-" (number->string len))
         expected (tvs-stream-hex bv 7))))
   (list
    (cons 55  "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318")
    (cons 56  "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a")
    (cons 63  "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34")
    (cons 64  "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb")
    (cons 65  "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0")
    (cons 128 "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e")))

  ;; 1,000,000 'a' bytes via 1000 x 1000-byte chunks
  (let ((ctx (%vsha-make-ctx))
        (chunk (make-bytevector 1000 97)))
    (let loop ((k 0))
      (if (< k 1000)
          (begin
            (%vsha-update! ctx chunk)
            (loop (+ k 1)))
          (tvs-assert-equal "sha256-1m-a"
            "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"
            (vsha-bytes->hex (%vsha-finalize! ctx))))))

  ;; 2. verify_wasm_stubs_parity_core.scm bytevector scan & O(1) hash table
  (let* ((sample (string-append
                  "(define (zero-arg) 0)\n"
                  "(define  (one-arg  x) (+ x 1))\n"
                  "(define\n  (multi-arg a b\tc) (list a b c))\n"
                  "(define not-a-fn 42)\n"
                  "(define (nested p) (if (pair? p) (car p) #f))\n"))
         (bv (string->utf8 sample))
         (sigs (%vwsp-extract-define-sig-bv bv))
         (ht (%vwsp-make-ht)))
    (tvs-assert-equal "vwsp-sigs-parity"
      '(("zero-arg" . 0) ("one-arg" . 1) ("multi-arg" . 3) ("nested" . 1))
      sigs)
    (tvs-assert-equal "vwsp-empty-sigs" '() (%vwsp-extract-define-sig-bv (string->utf8 "(+ 1 2)")))
    (for-each (lambda (sg) (%vwsp-ht-add-sig! ht (car sg) "mock.scm" (cdr sg))) sigs)
    (tvs-assert-equal "vwsp-ht-hit" '(("mock.scm" . 3)) (%vwsp-ht-get ht "multi-arg"))
    (tvs-assert-equal "vwsp-ht-miss" '() (%vwsp-ht-get ht "missing-fn"))
    (tvs-assert-equal "vwsp-str-hash-empty"
      (bitwise-and 5381 2047)
      (%vwsp-str-hash "")))

  ;; 3. verify_pages_site_core.scm zero-alloc substring / prefix / suffix
  (tvs-assert-equal "vps-find-empty" 3 (%vps-find-substr "abcdef" "" 3))
  (tvs-assert-equal "vps-find-start0" 0 (%vps-find-substr "abcdef" "abc" 0))
  (tvs-assert-equal "vps-find-end" 3 (%vps-find-substr "abcdef" "def" 0))
  (tvs-assert-equal "vps-find-offset" 4 (%vps-find-substr "ababab" "ab" 3))
  (tvs-assert-equal "vps-find-miss" -1 (%vps-find-substr "abcdef" "deg" 0))
  (tvs-assert-equal "vps-find-ci-mixed" 4 (%vps-find-substr-ci "foo @ImPoRt url" "@import" 0))
  (tvs-assert-equal "vps-find-ci-end" 8 (%vps-find-substr-ci "abc def HTTP://" "http://" 0))
  (tvs-assert-equal "vps-find-ci-miss" -1 (%vps-find-substr-ci "abcdef" "xyz" 0))
  (tvs-assert "vps-has-prefix-true" (%vps-has-prefix? "https://x" "https://"))
  (tvs-assert "vps-has-prefix-false" (not (%vps-has-prefix? "http://x" "https://")))
  (tvs-assert "vps-has-suffix-ci-true" (%vps-has-suffix-ci? "FOO.ScM" ".scm"))
  (tvs-assert "vps-has-suffix-ci-false" (not (%vps-has-suffix-ci? "foo.js" ".scm")))

  ;; 4. verify_public_claims_core.scm zero-alloc %vpc-find-substr
  (tvs-assert-equal "vpc-find-empty" 2 (%vpc-find-substr "hello" "" 2))
  (tvs-assert-equal "vpc-find-hit" 6 (%vpc-find-substr "hello proteus-boot!" "proteus-boot" 0))
  (tvs-assert-equal "vpc-find-miss" -1 (%vpc-find-substr "hello" "world" 0))

  (display "[TEST] test_verify_sha256_and_verifiers: ")
  (display (car *tvs-pass*))
  (display " passed, ")
  (display (car *tvs-fail*))
  (display " failed\n")
  (if (> (car *tvs-fail*) 0)
      (exit 1)
      (exit 0)))

(tvs-run-tests)
