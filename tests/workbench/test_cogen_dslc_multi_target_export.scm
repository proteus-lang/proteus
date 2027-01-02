;;; =======================================================================
;;; Test Suite: Direct Cogen <dsl>c Multi-Backend Export Factory (#1366)
;;; Verifies synthesized CLI source contains:
;;;   1. %cg-looks-like-sexpr? & AND/OR keyword support
;;;   2. %cg-emit-export-scheme-program & %cg-emit-scheme-lib-sld
;;;   3. All 5 export targets: shared, c-lib, wasm, wasm-via-c, scheme-lib
;;;   4. --dce-output, --module-name, --scheme-lib-name
;;;   5. CWE-20 / CWE-400 codes: COGEN-INVALID-TARGET, COGEN-INVALID-ARG, COGEN-ARITY-LIMIT
;;; =======================================================================

(test-begin "Direct Cogen <dsl>c Multi-Backend Export Factory (#1366)")

(define (%t1366-contains? s sub)
  (let ((n (string-length s)) (m (string-length sub)))
    (if (= m 0)
        #t
        (let loop ((i 0))
          (if (> (+ i m) n)
              #f
              (let inner ((j 0))
                (cond
                  ((= j m) #t)
                  ((char=? (string-ref s (+ i j)) (string-ref sub j)) (inner (+ j 1)))
                  (else (loop (+ i 1))))))))))

(let ((src (synthesize-compiler-cli-source
            "rule = ws ternary ws end\nternary = or_expr\n"
            '((eval-rule x))
            'tagging
            "examples/dsl/cti_ql/cti_ql_interp.scm"
            "examples/dsl/cti_ql/cti_ql.peg"
            'rule)))
  (assert-equal "1.1 emits %cg-looks-like-sexpr?" #t (%t1366-contains? src "%cg-looks-like-sexpr?"))
  (assert-equal "1.2 emits %cg-valid-ident?" #t (%t1366-contains? src "%cg-valid-ident?"))
  (assert-equal "1.3 emits %cg-emit-export-scheme-program" #t (%t1366-contains? src "%cg-emit-export-scheme-program"))
  (assert-equal "1.4 emits %cg-emit-scheme-lib-sld" #t (%t1366-contains? src "%cg-emit-scheme-lib-sld"))
  (assert-equal "1.5 supports --target=shared" #t (%t1366-contains? src "--target=shared"))
  (assert-equal "1.6 supports --target=c-lib" #t (%t1366-contains? src "--target=c-lib"))
  (assert-equal "1.7 supports --target=wasm" #t (%t1366-contains? src "--target=wasm"))
  (assert-equal "1.8 supports --target=wasm-via-c" #t (%t1366-contains? src "--target=wasm-via-c"))
  (assert-equal "1.9 supports --target=scheme-lib" #t (%t1366-contains? src "--target=scheme-lib"))
  (assert-equal "1.10 supports --dce-output" #t (%t1366-contains? src "--dce-output"))
  (assert-equal "1.11 supports --module-name" #t (%t1366-contains? src "--module-name"))
  (assert-equal "1.12 supports --scheme-lib-name" #t (%t1366-contains? src "--scheme-lib-name"))
  (assert-equal "1.13 supports AND keyword in stream lowerer" #t (%t1366-contains? src "\"AND\""))
  (assert-equal "1.14 supports OR keyword in stream lowerer" #t (%t1366-contains? src "\"OR\""))
  (assert-equal "1.15 emits COGEN-INVALID-TARGET (CWE-20)" #t (%t1366-contains? src "COGEN-INVALID-TARGET"))
  (assert-equal "1.16 emits COGEN-INVALID-ARG (CWE-20)" #t (%t1366-contains? src "COGEN-INVALID-ARG"))
  (assert-equal "1.17 emits COGEN-ARITY-LIMIT (CWE-400)" #t (%t1366-contains? src "COGEN-ARITY-LIMIT"))
  (assert-equal "1.18 emitted CLI balances parentheses" #t
                (let ((len (string-length src)))
                  (let lp ((i 0) (d 0) (in-str? #f) (esc? #f))
                    (if (>= i len)
                        (= d 0)
                        (let ((c (string-ref src i)))
                          (cond
                            (esc? (lp (+ i 1) d in-str? #f))
                            (in-str? (cond ((char=? c #\\) (lp (+ i 1) d #t #t))
                                           ((char=? c #\") (lp (+ i 1) d #f #f))
                                           (else (lp (+ i 1) d #t #f))))
                            ((and (char=? c #\#) (< (+ i 1) len) (char=? (string-ref src (+ i 1)) #\\))
                             (lp (+ i 3) d #f #f))
                            ((char=? c #\") (lp (+ i 1) d #t #f))
                            ((char=? c #\;) (let sk ((j (+ i 1)))
                                              (if (or (>= j len) (char=? (string-ref src j) #\newline))
                                                  (lp j d #f #f)
                                                  (sk (+ j 1)))))
                            ((char=? c #\() (lp (+ i 1) (+ d 1) #f #f))
                            ((char=? c #\)) (if (= d 0) #f (lp (+ i 1) (- d 1) #f #f)))
                            (else (lp (+ i 1) d #f #f)))))))))

(assert-report)
