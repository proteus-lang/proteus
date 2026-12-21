;;; =======================================================================
;;; Proteus Property-Based Test Suite: Reader / Printer / Unicode (Issue #1180)
;;; Covers:
;;;   1. #\null, control chars, escape chars, UTF-8 multibyte strings
;;;   2. Empty symbol ||, numeric-looking symbols, special-char symbols
;;;   3. Long strings & bytevectors (> 32 B and > 4 KB, <= 8192 B, make-bytevector)
;;;   4. Dotted pairs, nested S-expressions, vectors (write & write-simple)
;;;   5. Cyclic lists, self-referential vectors, shared DAGs (write-shared + graph-iso?)
;;; Executed via ./bin/proteus-cng with (import (proteus property)).
;;; =======================================================================

(import (scheme base)
        (scheme process-context)
        (scheme read)
        (scheme write)
        (srfi 64)
        (proteus property))

(define (%rp-resolve-seed default-seed deep?)
  (let ((env-s (pbt-env-seed #f)))
    (cond
      ((and (integer? env-s) (exact? env-s))
       (if (= env-s 0) default-seed (if (< env-s 0) (- 0 env-s) env-s)))
      (deep?
       (guard (ex (else default-seed))
         (let* ((bv (make-bytevector 4))
                (n (sys-getrandom bv 4 0)))
           (if (= n 4)
               (let* ((b0 (bytevector-u8-ref bv 0))
                      (b1 (bytevector-u8-ref bv 1))
                      (b2 (bytevector-u8-ref bv 2))
                      (b3 (bytevector-u8-ref bv 3))
                      (raw (+ (+ b0 (* b1 256))
                              (+ (* b2 65536) (* (remainder b3 128) 16777216)))))
                 (if (= raw 0) default-seed raw))
               default-seed))))
      (else default-seed))))

(define *rp-deep?* (pbt-deep-mode?))
(define *rp-runs* (pbt-env-runs (if *rp-deep?* 1000 50)))
(define *rp-seed* (%rp-resolve-seed 118002 *rp-deep?*))

(define (%rp-write-to-string val writer)
  (let ((p (open-output-string)))
    (writer val p)
    (get-output-string p)))

(define (%rp-read-from-string s)
  (let ((p (open-input-string s)))
    (read p)))

(define (%rp-roundtrip-eq? val writer)
  (let* ((txt (%rp-write-to-string val writer))
         (back (%rp-read-from-string txt)))
    (equal? val back)))

;; Cycle-safe graph isomorphism checker using paired visited association list.
;; Avoids infinite recursion from naive equal? on cyclic structures (CWE-674).
(define (%rp-graph-iso-lookup a visited)
  (let loop ((xs visited))
    (cond
      ((null? xs) #f)
      ((eq? (caar xs) a) (car xs))
      (else (loop (cdr xs))))))

(define (%rp-graph-iso-step a b visited depth max-depth)
  (cond
    ((> depth max-depth) #f)
    ((pair? a)
     (if (not (pair? b))
         #f
         (let ((seen (%rp-graph-iso-lookup a visited)))
           (if seen
               (eq? (cdr seen) b)
               (let ((v2 (cons (cons a b) visited)))
                 (and (%rp-graph-iso-step (car a) (car b) v2 (+ depth 1) max-depth)
                      (%rp-graph-iso-step (cdr a) (cdr b) v2 (+ depth 1) max-depth)))))))
    ((vector? a)
     (if (or (not (vector? b))
             (not (= (vector-length a) (vector-length b))))
         #f
         (let ((seen (%rp-graph-iso-lookup a visited)))
           (if seen
               (eq? (cdr seen) b)
               (let ((v2 (cons (cons a b) visited))
                     (len (vector-length a)))
                 (let loop ((i 0))
                   (if (>= i len)
                       #t
                       (and (%rp-graph-iso-step (vector-ref a i) (vector-ref b i)
                                                v2 (+ depth 1) max-depth)
                            (loop (+ i 1))))))))))
    (else (equal? a b))))

(define (%rp-graph-iso? a b)
  (%rp-graph-iso-step a b '() 0 64))

(define (make-control-or-unicode-char-gen)
  ;; Generates byte-safe chars (0..255) for string-set! and string/symbol round-trip.
  (weighted-generator
   (list
    (cons 3 (choose-from
             (list #\newline #\tab #\space #\~ #\a #\Z #\0 #\" #\\
                   (integer->char #x00E9))))
    (cons 2 (choose-from
             (list #\null #\alarm #\backspace #\return #\escape #\delete
                   #\| #\; #\( #\) #\[ #\] #\{ #\}
                   (integer->char 1)
                   (integer->char 27)
                   (integer->char 31)))))))

(define (make-unicode-char-gen)
  ;; Generates standalone Unicode scalar chars including #\null, BMP, and supplementary planes.
  (weighted-generator
   (list
    (cons 3 (choose-from
             (list #\null #\alarm #\backspace #\tab #\newline #\return #\escape #\space #\delete
                   #\~ #\a #\Z #\0 #\" #\\ #\| #\; #\( #\))))
    (cons 3 (choose-from
             (list (integer->char 1)
                   (integer->char 31)
                   (integer->char #x00E9)
                   (integer->char #x03BB)
                   (integer->char #x3042)
                   (integer->char #x6F22)
                   (integer->char #x1F600)
                   (integer->char #x10F700)
                   (integer->char #x10FFFF)))))))

(define (make-ident-symbol-gen)
  (choose-from '(alpha beta gamma foo bar baz sym-1 x_2 ok? set!)))

(define (make-special-string-gen)
  (let ((cgen (make-control-or-unicode-char-gen))
        (lgen (exact-integer-range-generator 0 64)))
    (lambda ()
      (let* ((len (lgen))
             (s (make-string len)))
        (let loop ((i 0))
          (if (< i len)
              (begin
                (string-set! s i (cgen))
                (loop (+ i 1)))
              s))))))

(define (make-special-symbol-gen)
  (let ((edges (list (string->symbol "")
                     (string->symbol "123")
                     (string->symbol "+1")
                     (string->symbol "-0.5")
                     (string->symbol ".")
                     (string->symbol "...")
                     (string->symbol "hello world")
                     (string->symbol "a|b\\c")
                     (string->symbol "a\nb")
                     (string->symbol "lambda-λ")
                     (string->symbol "日本語シンボル")))
        (sgen (make-special-string-gen))
        (pick (exact-integer-range-generator 0 10)))
    (lambda ()
      (let ((k (pick)))
        (if (< k 4)
            (let ((idx (exact-integer-range-generator 0 (- (length edges) 1))))
              (list-ref edges (idx)))
            (string->symbol (sgen)))))))

(define (make-dyn-bytevector-gen max-len)
  (let ((lgen (exact-integer-range-generator 0 max-len))
        (bgen (exact-integer-range-generator 0 255)))
    (lambda ()
      (let* ((len (lgen))
             (bv (make-bytevector len)))
        (let loop ((i 0))
          (if (< i len)
              (begin
                (bytevector-u8-set! bv i (bgen))
                (loop (+ i 1)))
              bv))))))

(define (make-long-string len seed-ch)
  (let ((s (make-string len)))
    (let loop ((i 0))
      (if (< i len)
          (let ((ch (integer->char (+ 65 (remainder (+ i seed-ch) 26)))))
            (string-set! s i (if (= (remainder i 17) 0) #\" (if (= (remainder i 29) 0) #\\ ch)))
            (loop (+ i 1)))
          s))))

(define (make-long-bv len seed-byte)
  (let ((bv (make-bytevector len)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i (remainder (+ i seed-byte) 256))
            (loop (+ i 1)))
          bv))))

(define (make-dotted-pair-gen)
  (let ((igen (exact-integer-range-generator -1000 1000))
        (sgen (make-ident-symbol-gen)))
    (lambda ()
      (cons (cons (igen) (sgen)) (cons (sgen) (igen))))))

(define (run-reader-printer-pbt!)
  (display "=== [Test Suite: reader-printer-pbt (#1180)] ===\n")
  (display "  [PBT] suite=reader_printer seed=")
  (display *rp-seed*)
  (display " runs=")
  (display *rp-runs*)
  (display " deep=")
  (display (if *rp-deep?* "true" "false"))
  (newline)
  (let ((runner (test-runner-null))
        (fails (cons '() '())))
    (test-runner-on-test-end!
     runner
     (lambda (r)
       (if (eq? (test-result-kind r) 'fail)
           (set-car! fails
                     (cons (list (test-result-ref r 'test-name)
                                 (test-result-ref r 'counterexample))
                           (car fails))))))
    (with-property-seed
     *rp-seed*
     (lambda ()
       (test-with-runner runner
         (test-begin "reader-printer-pbt")
         (let ((cgen (make-unicode-char-gen))
               (sgen (make-special-string-gen))
               (symgen (make-ident-symbol-gen))
               (sp-symgen (make-special-symbol-gen))
               (bvgen (make-dyn-bytevector-gen 96))
               (sexpgen (sexpr-generator 3))
               (dotgen (make-dotted-pair-gen))
               (big-len-gen (choose-from '(33 64 257 1025 4097 6000 8192)))
               (off-gen (exact-integer-range-generator 0 255)))

           ;; 1. Special / control / escape / UTF-8 chars & strings
           (test-property/shrink
            "char-write-read-roundtrip"
            (lambda (c) (%rp-roundtrip-eq? c write))
            (list cgen)
            *rp-runs*)

           ;; Issue #1186 resolved: #\null and BMP/supplementary Unicode chars (no trailing ';')
           (test-assert
            "char-null-and-unicode-roundtrip-issue-1186"
            (and (%rp-roundtrip-eq? #\null write)
                 (%rp-roundtrip-eq? #\null write-simple)
                 (%rp-roundtrip-eq? #\null write-shared)
                 (%rp-roundtrip-eq? (integer->char #x03BB) write)
                 (%rp-roundtrip-eq? (integer->char #x3042) write)
                 (%rp-roundtrip-eq? (integer->char #x6F22) write)
                 (%rp-roundtrip-eq? (integer->char #x1F600) write)
                 (%rp-roundtrip-eq? (integer->char #x10FFFF) write)
                 (%rp-roundtrip-eq? (list (integer->char #x03BB) 1) write)
                 (%rp-roundtrip-eq? (list #\null (integer->char #x1F600) 2) write-shared)))

           (test-property/shrink
            "string-control-escape-utf8-roundtrip"
            (lambda (s) (%rp-roundtrip-eq? s write))
            (list sgen)
            *rp-runs*)

           ;; 2. Identifier symbols + |...| escaped symbols (Issue #1186 resolved)
           (test-property/shrink
            "symbol-identifier-roundtrip"
            (lambda (sym)
              (let* ((txt (%rp-write-to-string sym write))
                     (back (%rp-read-from-string txt)))
                (and (symbol? back) (eq? sym back))))
            (list symgen)
            *rp-runs*)

           (test-property/shrink
            "symbol-special-bar-roundtrip"
            (lambda (sym)
              (and (eq? sym (%rp-read-from-string (%rp-write-to-string sym write)))
                   (eq? sym (%rp-read-from-string (%rp-write-to-string sym write-simple)))
                   (eq? sym (%rp-read-from-string (%rp-write-to-string sym write-shared)))))
            (list sp-symgen)
            *rp-runs*)

           (test-assert
            "symbol-bar-escaped-edge-cases-issue-1186"
            (let ((cases (list (string->symbol "")
                               (string->symbol ".")
                               (string->symbol "123")
                               (string->symbol "+1")
                               (string->symbol "-0.5")
                               (string->symbol "a|b\\c")
                               (string->symbol "space inside")
                               (string->symbol "a\nb")
                               (string->symbol (string #\a #\null #\b)))))
              (let loop ((xs cases))
                (if (null? xs)
                    #t
                    (and (eq? (car xs) (%rp-read-from-string (%rp-write-to-string (car xs) write)))
                         (eq? (car xs) (%rp-read-from-string (%rp-write-to-string (car xs) write-simple)))
                         (eq? (car xs) (%rp-read-from-string (%rp-write-to-string (car xs) write-shared)))
                         (loop (cdr xs)))))))

           ;; 3. Bytevectors & long strings/bytevectors (> 32 B and > 4 KB, <= 8192 B)
           (test-property/shrink
            "bytevector-write-read-roundtrip"
            (lambda (bv) (%rp-roundtrip-eq? bv write))
            (list bvgen)
            *rp-runs*)

           (test-property/shrink
            "long-string-write-read-roundtrip"
            (lambda (len off)
              (let ((s (make-long-string len off)))
                (%rp-roundtrip-eq? s write)))
            (list big-len-gen off-gen)
            (if *rp-deep?* 30 10))

           (test-property/shrink
            "long-bytevector-write-read-roundtrip"
            (lambda (len off)
              (let ((bv (make-long-bv len off)))
                (%rp-roundtrip-eq? bv write)))
            (list big-len-gen off-gen)
            (if *rp-deep?* 30 10))

           ;; 4. Dotted pairs, nested S-expressions & vectors (write & write-simple)
           (test-property/shrink
            "dotted-pair-roundtrip"
            (lambda (p)
              (and (%rp-roundtrip-eq? p write)
                   (%rp-roundtrip-eq? p write-simple)))
            (list dotgen)
            *rp-runs*)

           (test-property/shrink
            "sexpr-write-and-write-simple-roundtrip"
            (lambda (e)
              (and (%rp-roundtrip-eq? e write)
                   (%rp-roundtrip-eq? e write-simple)))
            (list sexpgen)
            *rp-runs*)

           ;; 5. Cyclic & shared DAG structures (write-shared + cycle-safe graph-iso?)
           (test-assert
            "write-shared-cyclic-list-iso"
            (let ((c (list 1 2 3)))
              (set-cdr! (cddr c) c)
              (let* ((txt (%rp-write-to-string c write-shared))
                     (back (%rp-read-from-string txt)))
                (%rp-graph-iso? c back))))

           (test-assert
            "write-shared-self-referential-vector-iso"
            (let ((v (vector 'head #f 42)))
              (vector-set! v 1 v)
              (let* ((txt (%rp-write-to-string v write-shared))
                     (back (%rp-read-from-string txt)))
                (%rp-graph-iso? v back))))

           (test-property/shrink
            "write-shared-dag-iso"
            (lambda (a b)
              (let* ((leaf (list a b))
                     (dag (vector leaf (cons leaf leaf) leaf)))
                (let* ((txt (%rp-write-to-string dag write-shared))
                       (back (%rp-read-from-string txt)))
                  (and (%rp-graph-iso? dag back)
                       (eq? (vector-ref back 0) (vector-ref back 2))
                       (eq? (vector-ref back 0) (car (vector-ref back 1)))
                       (eq? (vector-ref back 0) (cdr (vector-ref back 1)))))))
            (list (exact-integer-range-generator -500 500)
                  (make-ident-symbol-gen))
            *rp-runs*))
         (test-end "reader-printer-pbt"))))
    (let ((p (test-runner-pass-count runner))
          (f (test-runner-fail-count runner)))
      (display "-------------------------------------------------------\n")
      (display " [RESULT] reader-printer-pbt: ")
      (display p) (display " passed, ") (display f) (display " failed (Total: ")
      (display (+ p f)) (display ")\n")
      (display "-------------------------------------------------------\n")
      (if (> f 0)
          (begin
            (for-each
             (lambda (info)
               (display "  [FAIL] ") (display (car info))
               (display " counterexample=") (write (cadr info))
               (newline))
             (reverse (car fails)))
            (display "  Reproduce with: PROTEUS_PBT_SEED=") (display *rp-seed*)
            (display " PROTEUS_PBT_RUNS=") (display *rp-runs*) (newline)
            (exit 1))))))

(run-reader-printer-pbt!)
