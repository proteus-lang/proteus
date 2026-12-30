;;; =======================================================================
;;; Proteus Wasm Stubs Parity & Slim Pipeline Verifier Core
;;; (scripts/verify_wasm_stubs_parity_core.scm)
;;; Conforms to Issue #1204 and Issue #1413.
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

(define (%vwsp-read-text path)
  (let ((p (open-binary-input-file path)))
    (let loop ((chunks '()) (total 0))
      (let ((c (read-bytevector 65536 p)))
        (if (eof-object? c)
            (begin
              (close-input-port p)
              (let ((out (make-bytevector total 0)))
                (let copy ((xs (reverse chunks)) (off 0))
                  (if (null? xs)
                      (utf8->string out)
                      (let* ((k (car xs))
                             (kn (bytevector-length k)))
                        (bytevector-copy! out off k 0 kn)
                        (copy (cdr xs) (+ off kn)))))))
            (loop (cons c chunks) (+ total (bytevector-length c))))))))

(define (%vwsp-find-substr hay needle start)
  (let* ((hb (string->utf8 hay))
         (nb (string->utf8 needle))
         (hn (bytevector-length hb))
         (nn (bytevector-length nb)))
    (if (= nn 0)
        start
        (let loop ((i start))
          (if (> (+ i nn) hn)
              -1
              (if (let eq ((k 0))
                    (cond
                      ((= k nn) #t)
                      ((= (bytevector-u8-ref hb (+ i k)) (bytevector-u8-ref nb k))
                       (eq (+ k 1)))
                      (else #f)))
                  i
                  (loop (+ i 1))))))))

(define (%vwsp-split-ws s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc '()))
      (let skip ((k i))
        (cond
          ((>= k n) (reverse acc))
          ((%vwsp-ws-char? (string-ref s k)) (skip (+ k 1)))
          (else
           (let scan ((j k))
             (cond
               ((>= j n) (reverse (cons (substring s k j) acc)))
               ((%vwsp-ws-char? (string-ref s j))
                (loop (+ j 1) (cons (substring s k j) acc)))
               (else (scan (+ j 1)))))))))))

(define (%vwsp-extract-define-sig text)
  ;; Returns list of (cons name arity) for all (define (<name> <args...>))
  (let ((n (string-length text)))
    (let loop ((i 0) (acc '()))
      (let ((p (%vwsp-find-substr text "(define" i)))
        (if (< p 0)
            (reverse acc)
            (let ((q (+ p 7)))
              (if (and (< q n) (%vwsp-ws-char? (string-ref text q)))
                  (let sk ((k q))
                    (if (and (< k n) (%vwsp-ws-char? (string-ref text k)))
                        (sk (+ k 1))
                        (if (and (< k n) (char=? (string-ref text k) #\())
                            (let ((ns (+ k 1)))
                              (let ne ((j ns))
                                (if (or (>= j n)
                                        (%vwsp-ws-char? (string-ref text j))
                                        (char=? (string-ref text j) #\)))
                                    (if (> j ns)
                                        (let ((name (substring text ns j)))
                                          (let ae ((m j))
                                            (cond
                                              ((>= m n) (reverse acc))
                                              ((char=? (string-ref text m) #\))
                                               (let ((args-str (substring text j m)))
                                                 (loop (+ m 1)
                                                       (cons (cons name (length (%vwsp-split-ws args-str))) acc))))
                                              (else (ae (+ m 1))))))
                                        (loop (+ j 1) acc))
                                    (ne (+ j 1)))))
                            (loop k acc))))
                  (loop q acc))))))))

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

(define (%vwsp-verify-all-stubs src-cache)
  (let ((errp (current-error-port))
        (total-errs 0))
    (let sloop ((ss *vwsp-stub-files*) (errs total-errs))
      (if (null? ss)
          errs
          (let* ((rel (car ss))
                 (stub-defs (%vwsp-extract-define-sig (%vwsp-read-text rel))))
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
                             (hits-box (cons '() '())))
                        (for-each
                         (lambda (pair)
                           (let ((path (car pair))
                                 (sigs (cdr pair)))
                             (for-each
                              (lambda (sg)
                                (if (string=? (car sg) name)
                                    (set-car! hits-box (cons (cons path (cdr sg)) (car hits-box)))))
                              sigs)))
                         src-cache)
                        (let ((hits (car hits-box)))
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
                            (else (dloop (cdr ds) se)))))))))))))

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

(define (%vwsp-verify-slim-passes all-src-defs)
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
                  (if (%vwsp-str-member? fn all-src-defs)
                      (loop (cdr ps) errs)
                      (begin
                        (display "[FAIL] Slim pipeline pass '" errp)
                        (display fn errp)
                        (display "' not defined in src/\n" errp)
                        (loop (cdr ps) (+ errs 1)))))))))))

(define (vwsp-run)
  (let* ((excl (map %vwsp-basename *vwsp-stub-files*))
         (src-files (%vwsp-walk-src-scm))
         (src-cache
          (let loop ((fs src-files) (acc '()))
            (if (null? fs)
                acc
                (let ((f (car fs)))
                  (if (%vwsp-str-member? (%vwsp-basename f) excl)
                      (loop (cdr fs) acc)
                      (loop (cdr fs)
                            (cons (cons f (%vwsp-extract-define-sig (%vwsp-read-text f))) acc)))))))
         (all-defs-box (cons '() '())))
    (for-each (lambda (pair)
                (for-each (lambda (sg)
                            (if (not (%vwsp-str-member? (car sg) (car all-defs-box)))
                                (set-car! all-defs-box (cons (car sg) (car all-defs-box)))))
                          (cdr pair)))
              src-cache)
    (let ((e1 (%vwsp-verify-all-stubs src-cache))
          (e2 (%vwsp-verify-slim-passes (car all-defs-box))))
      (if (> (+ e1 e2) 0) 1 0))))
