;;; =======================================================================
;;; Proteus Core: Shared Definition-Level Stdlib Tree-Shaker &
;;;               define-export Extractor (Issue #1197 / SSOT)
;;; Path: src/core/stdlib_shaker.scm
;;;
;;; Eliminates duplicated hand-written preludes and define-export
;;; extractors between src/driver/driver.scm and src/driver/wasm_compiler_main.scm.
;;; Strictly conforms to Proteus self-hosting Scheme subset (lint_sexpr).
;;; =======================================================================

(define *shaker-ht-size* 1024)
(define *shaker-index-cache* (cons #f '()))
(define *shaker-blob-cache* (cons #f '()))

(define (%shaker-materialize x)
  (if (string? x)
      x
      (if (vector? x)
          (let ((n (vector-length x))
                (p (open-output-string)))
            (let loop ((i 0))
              (if (< i n)
                  (begin
                    (write-string (vector-ref x i) p)
                    (loop (+ i 1)))))
            (get-output-string p))
          "")))

(define (%shaker-has-bundle?)
  (let ((x *proteus-stdlib-bundle-index*))
    (cond
      ((string? x) (> (string-length x) 0))
      ((vector? x) (> (vector-length x) 0))
      (else #f))))

(define (%shaker-get-blob)
  (let ((cached (car *shaker-blob-cache*)))
    (if cached
        cached
        (let ((s (%shaker-materialize *proteus-stdlib-bundle-blob*)))
          (set-car! *shaker-blob-cache* s)
          s))))

;; -----------------------------------------------------------------------
;; 1. Shared define-export Extractor
;; -----------------------------------------------------------------------
(define (extract-define-export-forms forms)
  (let ((specs-box (cons '() '()))
        (names-box (cons '() '())))
    (let loop ((fs forms) (rev-out '()))
      (if (null? fs)
          (let ((specs (reverse (car specs-box)))
                (names (reverse (car names-box))))
            (set-c-export-specs! specs)
            (if (null? names)
                (reverse rev-out)
                (let ((keep-form (list 'define '__proteus_export_keep (cons 'list names))))
                  (reverse (cons '__proteus_export_keep (cons keep-form rev-out))))))
          (let ((f (car fs)))
            (if (and (pair? f)
                     (eq? (car f) 'define-export)
                     (pair? (cdr f))
                     (pair? (cadr f)))
                (let* ((sig (cadr f))
                       (fn-name (car sig))
                       (typed-params (cdr sig))
                       (after-sig (cddr f))
                       (has-arrow? (and (pair? after-sig)
                                        (eq? (car after-sig) '->)
                                        (pair? (cdr after-sig))))
                       (ret-type (if has-arrow? (cadr after-sig) 'i64))
                       (body (if has-arrow? (cddr after-sig) after-sig))
                       (norm-params (map (lambda (p)
                                           (if (pair? p)
                                               (list (car p) (cadr p))
                                               (list p 'i64)))
                                         typed-params))
                       (raw-param-names (let ploop ((ps norm-params) (acc '()))
                                          (if (null? ps)
                                              (reverse acc)
                                              (ploop (cdr ps) (cons (caar ps) acc))))))
                  (set-car! specs-box (cons (list fn-name norm-params ret-type) (car specs-box)))
                  (set-car! names-box (cons fn-name (car names-box)))
                  (loop (cdr fs)
                        (cons (cons 'define (cons (cons fn-name raw-param-names) body)) rev-out)))
                (loop (cdr fs) (cons f rev-out))))))))

;; -----------------------------------------------------------------------
;; 2. String Hash Table (1024 buckets, O(1) lookup)
;; -----------------------------------------------------------------------
(define (%shaker-str-hash s)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (>= i n)
          (modulo h *shaker-ht-size*)
          (loop (+ i 1)
                (modulo (+ (* h 33) (char->integer (string-ref s i))) 65536))))))

(define (%shaker-ht-make)
  (make-vector *shaker-ht-size* '()))

(define (%shaker-ht-get ht key)
  (let ((pair (assoc key (vector-ref ht (%shaker-str-hash key)))))
    (if pair (cdr pair) #f)))

(define (%shaker-ht-add-list! ht key val)
  (let* ((h (%shaker-str-hash key))
         (bucket (vector-ref ht h))
         (pair (assoc key bucket)))
    (if pair
        (set-cdr! pair (cons val (cdr pair)))
        (vector-set! ht h (cons (cons key (list val)) bucket)))))

(define (%shaker-ht-set-true! ht key)
  (let* ((h (%shaker-str-hash key))
         (bucket (vector-ref ht h)))
    (if (not (assoc key bucket))
        (vector-set! ht h (cons (cons key #t) bucket)))))

;; -----------------------------------------------------------------------
;; 3. Index Parser (lazy, parsed once per process)
;;    Entry vector: #(idx start end dep-str-list name-str)
;; -----------------------------------------------------------------------
(define (%shaker-split-spaces s start end)
  (let loop ((i start) (tok-start #f) (acc '()))
    (if (>= i end)
        (reverse (if tok-start (cons (substring s tok-start end) acc) acc))
        (let ((ch (string-ref s i)))
          (if (char=? ch #\space)
              (if tok-start
                  (loop (+ i 1) #f (cons (substring s tok-start i) acc))
                  (loop (+ i 1) #f acc))
              (loop (+ i 1) (if tok-start tok-start i) acc))))))

(define (%shaker-find-char s ch start end)
  (let loop ((i start))
    (cond
      ((>= i end) end)
      ((char=? (string-ref s i) ch) i)
      (else (loop (+ i 1))))))

(define (%shaker-get-index-ht)
  (let ((cached (car *shaker-index-cache*)))
    (if cached
        cached
        (let* ((idx-str (%shaker-materialize *proteus-stdlib-bundle-index*))
               (n (string-length idx-str))
               (ht (%shaker-ht-make)))
          (let loop ((pos 0) (idx 0))
            (if (< pos n)
                (let ((nl (%shaker-find-char idx-str #\newline pos n)))
                  (if (> nl pos)
                      (let* ((t1 (%shaker-find-char idx-str #\tab pos nl))
                             (t2 (%shaker-find-char idx-str #\tab (+ t1 1) nl))
                             (t3 (%shaker-find-char idx-str #\tab (+ t2 1) nl))
                             (name (substring idx-str pos t1))
                             (s-off (string->number (substring idx-str (+ t1 1) t2)))
                             (e-off (string->number (substring idx-str (+ t2 1) t3)))
                             (deps (if (< (+ t3 1) nl)
                                       (%shaker-split-spaces idx-str (+ t3 1) nl)
                                       '())))
                        (%shaker-ht-add-list! ht name (vector idx s-off e-off deps name))
                        (loop (+ nl 1) (+ idx 1)))
                      (loop (+ nl 1) idx)))))
          (set-car! *shaker-index-cache* ht)
          ht))))

;; -----------------------------------------------------------------------
;; 4. Primitive & User-Definition Classification
;; -----------------------------------------------------------------------
(define (%shaker-skip-sym? sym)
  (case sym
    ((+ - * = < > <= >= quotient
      cons car cdr set-car! set-cdr!
      null? pair? eq? not boolean?
      char? char->integer integer->char char=? char<? char<=? char>? char>=?
      string? make-string string-length string-ref string-set!
      vector? make-vector vector-length vector-ref vector-set!
      bytevector? make-bytevector bytevector-length bytevector-u8-ref bytevector-u8-set!
      procedure? eof-object? eof-object
      list vector values call-with-values apply
      modulo bitwise-and bitwise-ior
      define define-syntax define-library lambda case-lambda
      let let* letrec letrec* if cond case and or begin set!
      quote quasiquote unquote unquote-splicing else => ...
      syntax-rules import export guard raise
      %raw-syscall %to-raw %to-fixnum %ptr-add %ptr-tag %ptr-untag %ptr-tag-add
      %osal-io-open %osal-io-read %osal-io-write %osal-io-close
      %osal-clock-mono-ns
      %osal-net-socket %osal-net-bind-listen %osal-net-accept %osal-net-connect
      %osal-poll-create %osal-poll-ctl %osal-poll-wait
      %osal-mmap %osal-munmap
      %raw-load %raw-store %code-ref %num-args)
     #t)
    (else #f)))

(define (%shaker-io-prim-arity-ok? sym arg-count)
  (case sym
    ((write-char write-string) (= arg-count 1))
    ((read-char peek-char flush-output-port) (= arg-count 0))
    (else #f)))

(define (%shaker-numeric-trigger-sym? sym)
  (case sym
    ((/ inexact exact exact->inexact inexact->exact
      number->string string->number
      floor ceiling truncate round
      floor/ floor-quotient floor-remainder
      truncate/ truncate-quotient truncate-remainder
      rational? real? complex? exact? inexact? exact-integer?
      numerator denominator rationalize expt sqrt
      display write write-simple write-shared
      num+ num- num* num/ num= num< num<= num> num>=
      num-quotient num-modulo num-bitwise-and num-bitwise-ior num-bitwise-xor num-arithmetic-shift)
     #t)
    (else #f)))

(define *shaker-numeric-slow-fns*
  '("num+" "num-" "num*" "num/" "num=" "num<" "num<=" "num>" "num>="
    "num-quotient" "num-modulo" "num-bitwise-and" "num-bitwise-ior" "num-bitwise-xor" "num-arithmetic-shift"))

(define (%shaker-collect-user-defs! forms user-ht)
  (let walk ((fs forms))
    (if (pair? fs)
        (let ((f (car fs)))
          (if (pair? f)
              (let ((head (car f)))
                (cond
                  ((and (or (eq? head 'define) (eq? head 'define-syntax))
                        (pair? (cdr f)))
                   (let ((target (cadr f)))
                     (cond
                       ((symbol? target)
                        (%shaker-ht-set-true! user-ht (symbol->string target)))
                       ((and (pair? target) (symbol? (car target)))
                        (%shaker-ht-set-true! user-ht (symbol->string (car target)))))))
                  ((eq? head 'begin)
                   (walk (cdr f)))
                  ((and (eq? head 'define-library) (pair? (cdr f)) (pair? (cddr f)))
                   (let lwalk ((ds (cddr f)))
                     (if (pair? ds)
                         (let ((d (car ds)))
                           (if (and (pair? d) (eq? (car d) 'begin))
                               (walk (cdr d)))
                           (lwalk (cdr ds))))))))
              #f)
          (walk (cdr fs))))))

(define (%shaker-collect-seeds! expr user-ht seed-box seed-seen-ht num-flag-box)
  (let ((add-seed! (lambda (str)
                     (if (and (not (%shaker-ht-get user-ht str))
                              (not (%shaker-ht-get seed-seen-ht str)))
                         (begin
                           (%shaker-ht-set-true! seed-seen-ht str)
                           (set-car! seed-box (cons str (car seed-box))))))))
    (let walk ((e expr))
      (cond
        ((symbol? e)
         (let ((nm (symbol->string e)))
           (if (and (not (%shaker-skip-sym? e))
                    (not (and (> (string-length nm) 0)
                              (char=? (string-ref nm 0) #\%))))
               (begin
                 (add-seed! nm)
                 (if (%shaker-numeric-trigger-sym? e)
                     (set-car! num-flag-box #t)))
               (if (eq? e '/)
                   (set-car! num-flag-box #t)))))
        ((number? e)
         (if (not (and (exact? e) (integer? e)))
             (set-car! num-flag-box #t)
             (if (or (> e 576460752303423487) (< e -576460752303423488))
                 (set-car! num-flag-box #t))))
        ((pair? e)
         (let ((op (car e)))
           (cond
             ((eq? op 'quote) #f)
             ((and (symbol? op)
                   (or (eq? op 'write-char) (eq? op 'write-string)
                       (eq? op 'read-char) (eq? op 'peek-char)
                       (eq? op 'flush-output-port)))
              (let ((argc (length (cdr e))))
                (if (not (%shaker-io-prim-arity-ok? op argc))
                    (add-seed! (symbol->string op)))
                (for-each walk (cdr e))))
             ((eq? op 'define-syntax) #f)
             ((and (eq? op 'define-library) (pair? (cdr e)))
              (let lwalk ((ds (cddr e)))
                (if (pair? ds)
                    (let ((d (car ds)))
                      (if (and (pair? d) (eq? (car d) 'begin))
                          (for-each walk (cdr d)))
                      (lwalk (cdr ds))))))
             (else
              (walk op)
              (walk (cdr e))))))))))

;; -----------------------------------------------------------------------
;; 5. Merge Sort for Entry Indices (preserves canonical lib/core order)
;; -----------------------------------------------------------------------
(define (%shaker-split-half xs)
  (let loop ((slow xs) (fast xs) (left '()))
    (if (or (null? fast) (null? (cdr fast)))
        (cons (reverse left) slow)
        (loop (cdr slow) (cddr fast) (cons (car slow) left)))))

(define (%shaker-merge-entries a b)
  (let loop ((xs a) (ys b) (acc '()))
    (cond
      ((null? xs) (append (reverse acc) ys))
      ((null? ys) (append (reverse acc) xs))
      ((<= (vector-ref (car xs) 0) (vector-ref (car ys) 0))
       (loop (cdr xs) ys (cons (car xs) acc)))
      (else
       (loop xs (cdr ys) (cons (car ys) acc))))))

(define (%shaker-sort-entries xs)
  (if (or (null? xs) (null? (cdr xs)))
      xs
      (let ((halves (%shaker-split-half xs)))
        (%shaker-merge-entries (%shaker-sort-entries (car halves))
                               (%shaker-sort-entries (cdr halves))))))

;; -----------------------------------------------------------------------
;; 6. Public Entrypoint: stdlib-link-reachable-forms
;; -----------------------------------------------------------------------
(define (stdlib-link-reachable-forms-standalone-wasm user-forms)
  ;; Standalone 0-import Wasm32 (Issue #1306): provide a trap-only `error`
  ;; definition so stdlib tree-shaking never pulls exception/port/syscall I/O.
  (let ((has-error?
         (let loop ((fs user-forms))
           (and (pair? fs)
                (let ((f (car fs)))
                  (or (and (pair? f)
                           (eq? (car f) 'define)
                           (pair? (cdr f))
                           (or (eq? (cadr f) 'error)
                               (and (pair? (cadr f)) (eq? (caadr f) 'error))))
                      (loop (cdr fs))))))))
    (if has-error?
        (stdlib-link-reachable-forms user-forms)
        (let ((trap-err
               '(define error
                  (case-lambda
                    ((m) (%c-unreachable))
                    ((m a) (%c-unreachable))
                    ((m a b) (%c-unreachable))
                    ((m a b c) (%c-unreachable))
                    ((m a b c d) (%c-unreachable))))))
          (stdlib-link-reachable-forms (cons trap-err user-forms))))))

(define (stdlib-link-reachable-forms user-forms)
  (if (or (null? user-forms)
          (not (%shaker-has-bundle?)))
      user-forms
      (let* ((user-ht (%shaker-ht-make))
             (seed-seen-ht (%shaker-ht-make))
             (seed-box (cons '() '()))
             (num-flag-box (cons #f '())))
        (%shaker-collect-user-defs! user-forms user-ht)
        (%shaker-collect-seeds! user-forms user-ht seed-box seed-seen-ht num-flag-box)
        (if (car num-flag-box)
            (for-each (lambda (nm)
                        (if (and (not (%shaker-ht-get user-ht nm))
                                 (not (%shaker-ht-get seed-seen-ht nm)))
                            (begin
                              (%shaker-ht-set-true! seed-seen-ht nm)
                              (set-car! seed-box (cons nm (car seed-box))))))
                      *shaker-numeric-slow-fns*))
        (if (null? (car seed-box))
            user-forms
            (let* ((idx-ht (%shaker-get-index-ht))
                   (visited-idx-ht (%shaker-ht-make))
                   (selected-box (cons '() '()))
                   (queue-box (cons '() '()))
                   (enqueue-name!
                    (lambda (nm)
                      (if (not (%shaker-ht-get user-ht nm))
                          (let ((entries (%shaker-ht-get idx-ht nm)))
                            (if entries
                                (for-each
                                 (lambda (ent)
                                   (let ((id-key (number->string (vector-ref ent 0))))
                                     (if (not (%shaker-ht-get visited-idx-ht id-key))
                                         (begin
                                           (%shaker-ht-set-true! visited-idx-ht id-key)
                                           (set-car! selected-box (cons ent (car selected-box)))
                                           (set-car! queue-box (cons ent (car queue-box)))))))
                                 entries)))))))
              (for-each enqueue-name! (car seed-box))
              (let bfs ()
                (if (pair? (car queue-box))
                    (let ((ent (caar queue-box)))
                      (set-car! queue-box (cdar queue-box))
                      (for-each enqueue-name! (vector-ref ent 3))
                      (bfs))))
              (if (null? (car selected-box))
                  user-forms
                  (let* ((sorted (%shaker-sort-entries (car selected-box)))
                         (blob (%shaker-get-blob))
                         (pulled-forms
                          (let rloop ((es sorted) (acc '()))
                            (if (null? es)
                                (reverse acc)
                                (let* ((ent (car es))
                                       (src (substring blob (vector-ref ent 1) (vector-ref ent 2)))
                                       (form (read (open-input-string src))))
                                  (rloop (cdr es) (cons form acc)))))))
                    (append pulled-forms user-forms))))))))

;; -----------------------------------------------------------------------
;; 7. Helpers for Precompiled stdlib.wasm.o Integration (Issue #1198)
;; -----------------------------------------------------------------------
(define (forms-need-numeric-tower? user-forms)
  (let ((user-ht (%shaker-ht-make))
        (seed-seen-ht (%shaker-ht-make))
        (seed-box (cons '() '()))
        (num-flag-box (cons #f '())))
    (%shaker-collect-user-defs! user-forms user-ht)
    (%shaker-collect-seeds! user-forms user-ht seed-box seed-seen-ht num-flag-box)
    (car num-flag-box)))

(define (stdlib-filter-unshadowed-macros user-forms macro-forms)
  (if (or (null? macro-forms) (null? user-forms))
      macro-forms
      (let ((user-ht (%shaker-ht-make)))
        (%shaker-collect-user-defs! user-forms user-ht)
        (let loop ((ms macro-forms) (acc '()))
          (if (null? ms)
              (reverse acc)
              (let ((m (car ms)))
                (if (and (pair? m) (eq? (car m) 'define-syntax)
                         (pair? (cdr m)) (symbol? (cadr m))
                         (%shaker-ht-get user-ht (symbol->string (cadr m))))
                    (loop (cdr ms) acc)
                    (loop (cdr ms) (cons m acc)))))))))
