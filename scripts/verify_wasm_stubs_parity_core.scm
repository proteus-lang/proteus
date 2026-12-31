;;; =======================================================================
;;; Proteus Wasm Stubs Parity & Slim Pipeline Verifier Core
;;; (scripts/verify_wasm_stubs_parity_core.scm)
;;; Conforms to Issue #1204, Issue #1413, and Issue #1435.
;;; Exact parity with scripts/verify_wasm_stubs_parity.py.
;;; Must conform strictly to Proteus self-hosting AOT subset rules.
;;; =======================================================================

(cond-expand
  (gauche
   (use scheme.base)
   (use scheme.file)
   (use scheme.write)
   (use scheme.process-context)
   (use file.util))
  (else
   (import (scheme base)
           (scheme file)
           (scheme write)
           (scheme process-context)
           (proteus process))))

(define *vwsp-stub-files*
  '("src/driver/wasm_compiler_stubs.scm"
    "src/driver/wasm_codegen_preview_stubs.scm"
    "src/driver/wasm_cc_stubs.scm"))

(define *vwsp-define-pat* (string->utf8 "(define"))
(define *vwsp-ht-size* 2048)

(define (%vwsp-ws-byte? b)
  (or (= b 32) (= b 9) (= b 10) (= b 13)))

(define (%vwsp-ws-char? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(define (%vwsp-ident-char? c)
  (let ((b (char->integer c)))
    (or (and (>= b 48) (<= b 57))
        (and (>= b 65) (<= b 90))
        (and (>= b 97) (<= b 122))
        (= b 95) (= b 45))))

(define (%vwsp-lower-ident-start? c)
  (let ((b (char->integer c)))
    (and (>= b 97) (<= b 122))))

(define (%vwsp-word-char? c)
  (let ((b (char->integer c)))
    (or (and (>= b 48) (<= b 57))
        (and (>= b 65) (<= b 90))
        (and (>= b 97) (<= b 122))
        (= b 95))))

(define (%vwsp-basename p)
  (let ((n (string-length p)))
    (let loop ((i (- n 1)))
      (cond
        ((< i 0) p)
        ((char=? (string-ref p i) #\/) (substring p (+ i 1) n))
        (else (loop (- i 1)))))))

(define (%vwsp-has-suffix? s sfx)
  (let ((sn (string-length s))
        (xn (string-length sfx)))
    (and (>= sn xn) (string=? (substring s (- sn xn) sn) sfx))))

(define (%vwsp-str-member? s xs)
  (cond
    ((null? xs) #f)
    ((string=? s (car xs)) #t)
    (else (%vwsp-str-member? s (cdr xs)))))

(define (%vwsp-read-bytes path)
  (cond-expand
    (gauche
     (let ((p (open-binary-input-file path)))
       (let loop ((chunks '()) (total 0))
         (let ((c (read-bytevector 65536 p)))
           (if (eof-object? c)
               (begin
                 (close-input-port p)
                 (let ((out (make-bytevector total 0)))
                   (let copy ((xs (reverse chunks)) (off 0))
                     (if (null? xs)
                         out
                         (let* ((k (car xs))
                                (kn (bytevector-length k)))
                           (bytevector-copy! out off k 0 kn)
                           (copy (cdr xs) (+ off kn)))))))
               (loop (cons c chunks) (+ total (bytevector-length c))))))))
    (else
     (let ((p (open-binary-input-file path))
           (buf (make-bytevector 65536 0)))
       (let loop ((chunks '()) (total 0))
         (let ((n (port-read-some-bytevector! buf p 0 65536)))
           (cond
             ((eof-object? n)
              (close-input-port p)
              (cond
                ((= total 0) (make-bytevector 0 0))
                ((null? (cdr chunks)) (car chunks))
                (else
                 (let ((out (make-bytevector total 0)))
                   (let copy ((xs (reverse chunks)) (off 0))
                     (if (null? xs)
                         out
                         (let* ((k (car xs))
                                (kn (bytevector-length k)))
                           (bytevector-copy! out off k 0 kn)
                           (copy (cdr xs) (+ off kn)))))))))
             ((eq? n 'would-block) (loop chunks total))
             ((<= n 0) (loop chunks total))
             (else
              (let ((sub (make-bytevector n 0)))
                (bytevector-copy! sub 0 buf 0 n)
                (loop (cons sub chunks) (+ total n)))))))))))

(define (%vwsp-read-into-scratch path scratch)
  ;; Returns (cons bv len); reuses scratch with zero alloc for files <= (bytevector-length scratch).
  (cond-expand
    (gauche
     (let ((bv (%vwsp-read-bytes path)))
       (cons bv (bytevector-length bv))))
    (else
     (let ((p (open-binary-input-file path))
           (cap (bytevector-length scratch)))
       (let fill ((pos 0))
         (if (< pos cap)
             (let ((n (port-read-some-bytevector! scratch p pos cap)))
               (cond
                 ((eof-object? n)
                  (close-input-port p)
                  (cons scratch pos))
                 ((eq? n 'would-block) (fill pos))
                 ((<= n 0) (fill pos))
                 (else (fill (+ pos n)))))
             ;; File reached scratch capacity: read any remainder into extra chunks
             (let ((tmp (make-bytevector 65536 0)))
               (let more ((chunks '()) (extra 0))
                 (let ((n (port-read-some-bytevector! tmp p 0 65536)))
                   (cond
                     ((eof-object? n)
                      (close-input-port p)
                      (if (= extra 0)
                          (cons scratch cap)
                          (let ((out (make-bytevector (+ cap extra) 0)))
                            (bytevector-copy! out 0 scratch 0 cap)
                            (let copy ((xs (reverse chunks)) (off cap))
                              (if (null? xs)
                                  (cons out (+ cap extra))
                                  (let* ((k (car xs))
                                         (kn (bytevector-length k)))
                                    (bytevector-copy! out off k 0 kn)
                                    (copy (cdr xs) (+ off kn))))))))
                     ((eq? n 'would-block) (more chunks extra))
                     ((<= n 0) (more chunks extra))
                     (else
                      (let ((sub (make-bytevector n 0)))
                        (bytevector-copy! sub 0 tmp 0 n)
                        (more (cons sub chunks) (+ extra n))))))))))))))

(define (%vwsp-read-text path)
  (utf8->string (%vwsp-read-bytes path)))

(define (%vwsp-bv->string bv start end)
  (let ((len (- end start)))
    (let ascii? ((i start))
      (cond
        ((>= i end)
         (let ((s (make-string len)))
           (let fill ((k 0))
             (if (= k len)
                 s
                 (begin
                   (string-set! s k (integer->char (bytevector-u8-ref bv (+ start k))))
                   (fill (+ k 1)))))))
        ((>= (bytevector-u8-ref bv i) 128)
         (utf8->string bv start end))
        (else (ascii? (+ i 1)))))))

(define (%vwsp-bv-find-substr-len hb hn nb start)
  (let ((nn (bytevector-length nb)))
    (if (= nn 0)
        start
        (let ((b0 (bytevector-u8-ref nb 0))
              (limit (- hn nn)))
          (let loop ((i start))
            (cond
              ((> i limit) -1)
              ((not (= (bytevector-u8-ref hb i) b0))
               (loop (+ i 1)))
              ((let eq ((k 1))
                 (cond
                   ((= k nn) #t)
                   ((= (bytevector-u8-ref hb (+ i k)) (bytevector-u8-ref nb k))
                    (eq (+ k 1)))
                   (else #f)))
               i)
              (else (loop (+ i 1)))))))))

(define (%vwsp-bv-find-substr hb nb start)
  (%vwsp-bv-find-substr-len hb (bytevector-length hb) nb start))

(define (%vwsp-find-substr hay needle start)
  (let ((hn (string-length hay))
        (nn (string-length needle)))
    (if (= nn 0)
        start
        (let ((c0 (string-ref needle 0))
              (limit (- hn nn)))
          (let loop ((i start))
            (cond
              ((> i limit) -1)
              ((not (char=? (string-ref hay i) c0))
               (loop (+ i 1)))
              ((let eq ((k 1))
                 (cond
                   ((= k nn) #t)
                   ((char=? (string-ref hay (+ i k)) (string-ref needle k))
                    (eq (+ k 1)))
                   (else #f)))
               i)
              (else (loop (+ i 1)))))))))

(define (%vwsp-count-ws-tokens-bv bv start end)
  (let loop ((i start) (cnt 0))
    (let skip ((k i))
      (cond
        ((>= k end) cnt)
        ((%vwsp-ws-byte? (bytevector-u8-ref bv k)) (skip (+ k 1)))
        (else
         (let scan ((j (+ k 1)))
           (cond
             ((>= j end) (+ cnt 1))
             ((%vwsp-ws-byte? (bytevector-u8-ref bv j))
              (loop (+ j 1) (+ cnt 1)))
             (else (scan (+ j 1))))))))))

(define (%vwsp-extract-define-sig-bv-len bv n)
  ;; O(N) raw bytevector scan returning list of (cons name arity) for all (define (<name> <args...>))
  (let ((pat *vwsp-define-pat*))
    (let loop ((i 0) (acc '()))
      (let ((p (%vwsp-bv-find-substr-len bv n pat i)))
        (if (< p 0)
            (reverse acc)
            (let ((q (+ p 7)))
              (if (and (< q n) (%vwsp-ws-byte? (bytevector-u8-ref bv q)))
                  (let sk ((k q))
                    (if (and (< k n) (%vwsp-ws-byte? (bytevector-u8-ref bv k)))
                        (sk (+ k 1))
                        (if (and (< k n) (= (bytevector-u8-ref bv k) 40)) ; '('
                            (let ((ns (+ k 1)))
                              (let ne ((j ns))
                                (if (or (>= j n)
                                        (%vwsp-ws-byte? (bytevector-u8-ref bv j))
                                        (= (bytevector-u8-ref bv j) 41)) ; ')'
                                    (if (> j ns)
                                        (let ((name (%vwsp-bv->string bv ns j)))
                                          (let ae ((m j))
                                            (cond
                                              ((>= m n) (reverse acc))
                                              ((= (bytevector-u8-ref bv m) 41) ; ')'
                                               (loop (+ m 1)
                                                     (cons (cons name (%vwsp-count-ws-tokens-bv bv j m)) acc)))
                                              (else (ae (+ m 1))))))
                                        (loop (+ j 1) acc))
                                    (ne (+ j 1)))))
                            (loop k acc))))
                  (loop q acc))))))))

(define (%vwsp-extract-define-sig-bv bv)
  (%vwsp-extract-define-sig-bv-len bv (bytevector-length bv)))

(define (%vwsp-extract-define-sig text)
  (%vwsp-extract-define-sig-bv (string->utf8 text)))

(define (%vwsp-str-hash s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (< i n)
          (loop (+ i 1)
                (bitwise-and (+ (+ (arithmetic-shift h 5) h)
                                (char->integer (string-ref s i)))
                             2047))
          (bitwise-and h 2047)))))

(define (%vwsp-make-ht)
  (make-vector *vwsp-ht-size* '()))

(define (%vwsp-ht-add-sig! ht name path arity)
  (let* ((idx (%vwsp-str-hash name))
         (bucket (vector-ref ht idx))
         (entry (assoc name bucket))
         (rec (cons path arity)))
    (if entry
        (set-cdr! entry (cons rec (cdr entry)))
        (vector-set! ht idx (cons (cons name (list rec)) bucket)))))

(define (%vwsp-ht-get ht name)
  (let* ((bucket (vector-ref ht (%vwsp-str-hash name)))
         (entry (assoc name bucket)))
    (if entry (cdr entry) '())))

(define (%vwsp-walk-src-scm)
  (cond-expand
    (gauche
     (let ((acc-box (cons '() '())))
       (let walk ((dir "src"))
         (for-each
          (lambda (e)
            (if (and (not (string=? e ".")) (not (string=? e "..")))
                (let ((full (string-append dir (string-append "/" e))))
                  (cond
                    ((file-is-symlink? full) #f)
                    ((file-is-directory? full) (walk full))
                    ((and (%vwsp-has-suffix? e ".scm") (file-is-regular? full))
                     (set-car! acc-box (cons full (car acc-box))))))))
          (guard (ex (else '())) (sys-readdir dir))))
       (car acc-box)))
    (else
     (let ((raw (guard (ex (else '())) (directory-walk "src" 64))))
       (let loop ((xs raw) (acc '()))
         (if (null? xs)
             acc
             (let ((f (car xs)))
               (if (and (%vwsp-has-suffix? f ".scm") (file-regular? f))
                   (loop (cdr xs) (cons f acc))
                   (loop (cdr xs) acc)))))))))

(define (%vwsp-verify-all-stubs defs-ht scratch)
  (let ((errp (current-error-port))
        (total-errs 0))
    (let sloop ((ss *vwsp-stub-files*) (errs total-errs))
      (if (null? ss)
          errs
          (let* ((rel (car ss))
                 (pair (%vwsp-read-into-scratch rel scratch))
                 (stub-defs (%vwsp-extract-define-sig-bv-len (car pair) (cdr pair))))
            (if (null? stub-defs)
                (begin
                  (display "[FAIL] No function stubs found in " errp)
                  (display rel errp) (newline errp)
                  (sloop (cdr ss) (+ errs 1)))
                (let dloop ((ds stub-defs) (se 0))
                  (if (null? ds)
                      (begin
                        (if (= se 0)
                            (begin
                              (display "[PASS] All ")
                              (display (length stub-defs))
                              (display " ")
                              (display (%vwsp-basename rel))
                              (display " signatures match src/.\n")))
                        (sloop (cdr ss) (+ errs se)))
                      (let* ((name (car (car ds)))
                             (arity (cdr (car ds)))
                             (hits (%vwsp-ht-get defs-ht name)))
                        (cond
                          ((null? hits)
                           (display "[FAIL] Stub '" errp) (display name errp)
                           (display "' in " errp) (display rel errp)
                           (display " has no real definition in src/\n" errp)
                           (dloop (cdr ds) (+ se 1)))
                          ((let bad? ((hs hits))
                             (cond
                               ((null? hs) #f)
                               ((not (= (cdr (car hs)) arity)) #t)
                               (else (bad? (cdr hs)))))
                           (display "[FAIL] Arity mismatch for '" errp) (display name errp)
                           (display "' in " errp) (display rel errp) (newline errp)
                           (dloop (cdr ds) (+ se 1)))
                          (else (dloop (cdr ds) se))))))))))))

(define (%vwsp-extract-slim-body text)
  (let ((s (%vwsp-find-substr text "(define (wasm-pipeline-slim-compile-to-lir" 0)))
    (if (< s 0)
        #f
        (let ((m (%vwsp-find-substr text "(lower-managed-dialect " s)))
          (if (< m 0)
              #f
              (let ((e (%vwsp-find-substr text ")" m)))
                (if (< e 0)
                    #f
                    (substring text s (+ e 1)))))))))

(define (%vwsp-extract-pass-calls body)
  ;; Matches \(([a-z][a-z0-9_-]*)\s+\w+\) excluding define, let*, desugar-fn
  (let ((n (string-length body))
        (seen-box (cons '() '())))
    (let loop ((i 0))
      (if (< i n)
          (if (and (char=? (string-ref body i) #\()
                   (< (+ i 1) n)
                   (%vwsp-lower-ident-start? (string-ref body (+ i 1))))
              (let ((fs (+ i 1)))
                (let fe ((j fs))
                  (if (and (< j n) (%vwsp-ident-char? (string-ref body j)))
                      (fe (+ j 1))
                      (let ((fn (substring body fs j)))
                        (if (and (< j n) (%vwsp-ws-char? (string-ref body j)))
                            (let sk ((k j))
                              (if (and (< k n) (%vwsp-ws-char? (string-ref body k)))
                                  (sk (+ k 1))
                                  (let ((as k))
                                    (let ae ((m as))
                                      (if (and (< m n) (%vwsp-word-char? (string-ref body m)))
                                          (ae (+ m 1))
                                          (if (and (> m as)
                                                   (< m n)
                                                   (char=? (string-ref body m) #\))
                                                   (not (string=? fn "define"))
                                                   (not (string=? fn "let*"))
                                                   (not (string=? fn "desugar-fn"))
                                                   (not (%vwsp-str-member? fn (car seen-box))))
                                              (set-car! seen-box (cons fn (car seen-box))))))))))
                        (loop j)))))
              (loop (+ i 1)))))
    (car seen-box)))

(define (%vwsp-verify-slim-passes defs-ht)
  (let* ((errp (current-error-port))
         (text (%vwsp-read-text "src/backends/wasm/170d_wasm_pipeline.scm"))
         (body (%vwsp-extract-slim-body text)))
    (if (not body)
        (begin
          (display "[FAIL] Could not locate wasm-pipeline-slim-compile-to-lir body\n" errp)
          1)
        (let ((passes (%vwsp-extract-pass-calls body)))
          (let loop ((ps passes) (errs 0))
            (if (null? ps)
                (begin
                  (if (= errs 0)
                      (begin
                        (display "[PASS] All ")
                        (display (length passes))
                        (display " slim pipeline passes verified in src/.\n")))
                  errs)
                (let ((fn (car ps)))
                  (if (pair? (%vwsp-ht-get defs-ht fn))
                      (loop (cdr ps) errs)
                      (begin
                        (display "[FAIL] Slim pipeline pass '" errp)
                        (display fn errp)
                        (display "' not defined in src/\n" errp)
                        (loop (cdr ps) (+ errs 1)))))))))))

(define (vwsp-run)
  (let* ((excl (map %vwsp-basename *vwsp-stub-files*))
         (src-files (%vwsp-walk-src-scm))
         (defs-ht (%vwsp-make-ht))
         (scratch (make-bytevector 262144 0)))
    (let loop ((fs src-files))
      (if (pair? fs)
          (let ((f (car fs)))
            (if (not (%vwsp-str-member? (%vwsp-basename f) excl))
                (let* ((pair (%vwsp-read-into-scratch f scratch))
                       (sigs (%vwsp-extract-define-sig-bv-len (car pair) (cdr pair))))
                  (for-each
                   (lambda (sg)
                     (%vwsp-ht-add-sig! defs-ht (car sg) f (cdr sg)))
                   sigs)))
            (loop (cdr fs)))))
    (let ((e1 (%vwsp-verify-all-stubs defs-ht scratch))
          (e2 (%vwsp-verify-slim-passes defs-ht)))
      (if (> (+ e1 e2) 0) 1 0))))
