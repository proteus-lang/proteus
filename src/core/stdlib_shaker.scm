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

(define *shaker-scheme-host-fns*
  '("display" "write" "write-simple" "write-shared" "newline"
    "write-char" "write-string" "write-u8"
    "flush-output-port" "current-output-port" "current-error-port"
    "port-display" "port-write" "port-newline"
    "port-write-char" "port-write-string" "port-write-u8"
    "port-flush-output" "*stdout-port*" "*stderr-port*" "*stdin-port*"
    "error"))

(define (shaker-scheme-host-sym? sym)
  (if (symbol? sym)
      (if (member (symbol->string sym) *shaker-scheme-host-fns*) #t #f)
      #f))

(define *shaker-compact-fold-left-form*
  '(define fold-left
     (case-lambda
       ((proc init) init)
       ((proc init xs)
        (let loop ((acc init) (l xs))
          (if (null? l) acc (loop (proc acc (car l)) (cdr l)))))
       ((proc init xs ys)
        (let loop ((acc init) (a xs) (b ys))
          (if (or (null? a) (null? b))
              acc
              (loop (proc acc (car a) (car b)) (cdr a) (cdr b))))))))

(define *shaker-compact-abs-form*
  '(define (abs x) (if (< x 0) (- 0 x) x)))

(define *shaker-compact-gcd2-form*
  '(define (gcd-2 a b)
     (let loop ((x (if (< a 0) (- 0 a) a))
                (y (if (< b 0) (- 0 b) b)))
       (if (= y 0) x (loop y (modulo x y))))))

(define *shaker-compact-lcm2-form*
  '(define (lcm-2 a b)
     (if (or (= a 0) (= b 0))
         0
         (* (quotient (if (< a 0) (- 0 a) a) (gcd-2 a b))
            (if (< b 0) (- 0 b) b)))))

(define *shaker-compact-min2-form*
  '(define (min-2 a b) (if (< a b) a b)))

(define *shaker-compact-max2-form*
  '(define (max-2 a b) (if (> a b) a b)))

(define *shaker-compact-vector-map-form*
  '(define vector-map
     (case-lambda
       ((proc vec)
        (let* ((len (vector-length vec))
               (res (make-vector len #f)))
          (let loop ((i 0))
            (if (< i len)
                (begin
                  (vector-set! res i (proc (vector-ref vec i)))
                  (loop (+ i 1)))
                res))))
       ((proc v1 v2)
        (let* ((l1 (vector-length v1))
               (l2 (vector-length v2))
               (len (if (< l1 l2) l1 l2))
               (res (make-vector len #f)))
          (let loop ((i 0))
            (if (< i len)
                (begin
                  (vector-set! res i (proc (vector-ref v1 i) (vector-ref v2 i)))
                  (loop (+ i 1)))
                res)))))))

(define (%shaker-has-vector? expr)
  (cond
    ((vector? expr) #t)
    ((pair? expr) (or (%shaker-has-vector? (car expr)) (%shaker-has-vector? (cdr expr))))
    (else #f)))

(define (%shaker-needs-variadic-fold-left? user-forms)
  (let walk ((e user-forms))
    (cond
      ((pair? e)
       (let ((op (car e)))
         (cond
           ((or (eq? op 'quote) (eq? op 'define-syntax)) #f)
           ((and (eq? op 'fold-left) (> (length (cdr e)) 4)) #t)
           (else (or (walk op) (walk (cdr e)))))))
      (else #f))))

(define (%shaker-needs-variadic-vector-map? user-forms)
  (let walk ((e user-forms))
    (cond
      ((pair? e)
       (let ((op (car e)))
         (cond
           ((or (eq? op 'quote) (eq? op 'define-syntax)) #f)
           ((and (eq? op 'vector-map) (> (length (cdr e)) 3)) #t)
           (else (or (walk op) (walk (cdr e)))))))
      (else #f))))

(define (%shaker-numeric-trigger-sym-no-io? sym)
  (case sym
    ((/ inexact exact exact->inexact inexact->exact
      number->string string->number
      floor ceiling truncate round
      floor/ floor-quotient floor-remainder
      truncate/ truncate-quotient truncate-remainder
      rational? real? complex? exact? inexact? exact-integer?
      numerator denominator rationalize expt sqrt
      num+ num- num* num/ num= num< num<= num> num>=
      num-quotient num-modulo num-bitwise-and num-bitwise-ior num-bitwise-xor num-arithmetic-shift)
     #t)
    (else #f)))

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
  (%shaker-collect-seeds-ext! expr user-ht seed-box seed-seen-ht num-flag-box #t))

(define (%shaker-collect-seeds-ext! expr user-ht seed-box seed-seen-ht num-flag-box io-triggers-num?)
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
           (cond
             ((and (not io-triggers-num?) (eq? e 'unquote-splicing))
              (add-seed! "append"))
             ((and (not (%shaker-skip-sym? e))
                   (not (and (> (string-length nm) 0)
                             (char=? (string-ref nm 0) #\%))))
              (add-seed! nm)
              (if (not io-triggers-num?)
                  (case e
                    ((map) (add-seed! "reverse"))
                    ((gcd) (add-seed! "gcd-2") (add-seed! "%math-abs"))
                    ((lcm) (add-seed! "lcm-2") (add-seed! "gcd-2") (add-seed! "%math-abs"))
                    ((min) (add-seed! "min-2"))
                    ((max) (add-seed! "max-2"))
                    ((make-list) (add-seed! "make-list-fill"))
                    (else #f)))
              (if (if io-triggers-num?
                      (%shaker-numeric-trigger-sym? e)
                      (%shaker-numeric-trigger-sym-no-io? e))
                  (set-car! num-flag-box #t)))
             ((eq? e '/)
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
             ((and (not io-triggers-num?) (eq? op 'quasiquote))
              (if (%shaker-has-vector? (cdr e))
                  (add-seed! "list->vector"))
              (walk (cdr e)))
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

;; Scheme-target tree-shaker (Issue #1420):
;; - Treats *shaker-scheme-host-fns* as pre-satisfied (host runtime shims).
;; - Does not let display/write trigger *shaker-numeric-slow-fns*.
;; - Only pulls *shaker-numeric-slow-fns* when "bignum?" exists in bundle.
;; - Deduplicates overridden stdlib defs (keeps last-defined entry (car entries)).
(define (stdlib-link-reachable-forms-scheme user-forms)
  (if (or (null? user-forms)
          (not (%shaker-has-bundle?)))
      user-forms
      (let* ((user-ht (%shaker-ht-make))
             (seed-seen-ht (%shaker-ht-make))
             (seed-box (cons '() '()))
             (num-flag-box (cons #f '()))
             (idx-ht (%shaker-get-index-ht)))
        (%shaker-collect-user-defs! user-forms user-ht)
        (for-each (lambda (nm) (%shaker-ht-set-true! user-ht nm))
                  *shaker-scheme-host-fns*)
        (%shaker-collect-seeds-ext! user-forms user-ht seed-box seed-seen-ht num-flag-box #f)
        (if (and (car num-flag-box) (%shaker-ht-get idx-ht "bignum-add"))
            (for-each (lambda (nm)
                        (if (and (not (%shaker-ht-get user-ht nm))
                                 (not (%shaker-ht-get seed-seen-ht nm)))
                            (begin
                              (%shaker-ht-set-true! seed-seen-ht nm)
                              (set-car! seed-box (cons nm (car seed-box))))))
                      *shaker-numeric-slow-fns*))
        (let* ((use-compact-fl?
                (and (%shaker-ht-get seed-seen-ht "fold-left")
                     (not (%shaker-needs-variadic-fold-left? user-forms))))
               (has-bignum? (if (%shaker-ht-get idx-ht "bignum-add") #t #f))
               (use-compact-abs?
                (and (%shaker-ht-get seed-seen-ht "abs") (not has-bignum?)))
               (use-compact-math-abs?
                (and (%shaker-ht-get seed-seen-ht "%math-abs") (not has-bignum?)))
               (use-compact-gcd2?
                (and (%shaker-ht-get seed-seen-ht "gcd-2") (not has-bignum?)))
               (use-compact-lcm2?
                (and (%shaker-ht-get seed-seen-ht "lcm-2") (not has-bignum?)))
               (use-compact-min2?
                (and (%shaker-ht-get seed-seen-ht "min-2") (not has-bignum?)))
               (use-compact-max2?
                (and (%shaker-ht-get seed-seen-ht "max-2") (not has-bignum?)))
               (use-compact-vmap?
                (and (%shaker-ht-get seed-seen-ht "vector-map")
                     (not (%shaker-needs-variadic-vector-map? user-forms))))
               (extra-forms
                (let* ((acc '())
                       (acc (if use-compact-vmap? (cons *shaker-compact-vector-map-form* acc) acc))
                       (acc (if use-compact-max2? (cons *shaker-compact-max2-form* acc) acc))
                       (acc (if use-compact-min2? (cons *shaker-compact-min2-form* acc) acc))
                       (acc (if use-compact-lcm2? (cons *shaker-compact-lcm2-form* acc) acc))
                       (acc (if use-compact-gcd2? (cons *shaker-compact-gcd2-form* acc) acc))
                       (acc (if use-compact-math-abs? (cons '(define (%math-abs x) (if (< x 0) (- 0 x) x)) acc) acc))
                       (acc (if use-compact-abs? (cons *shaker-compact-abs-form* acc) acc))
                       (acc (if use-compact-fl? (cons *shaker-compact-fold-left-form* acc) acc)))
                  acc)))
          (if use-compact-fl? (%shaker-ht-set-true! user-ht "fold-left"))
          (if use-compact-abs? (%shaker-ht-set-true! user-ht "abs"))
          (if use-compact-math-abs? (%shaker-ht-set-true! user-ht "%math-abs"))
          (if use-compact-gcd2? (%shaker-ht-set-true! user-ht "gcd-2"))
          (if use-compact-lcm2? (%shaker-ht-set-true! user-ht "lcm-2"))
          (if use-compact-min2? (%shaker-ht-set-true! user-ht "min-2"))
          (if use-compact-max2? (%shaker-ht-set-true! user-ht "max-2"))
          (if use-compact-vmap? (%shaker-ht-set-true! user-ht "vector-map"))
          (if (null? (car seed-box))
              (if (pair? extra-forms)
                  (append extra-forms user-forms)
                  user-forms)
              (let* ((visited-idx-ht (%shaker-ht-make))
                     (selected-box (cons '() '()))
                     (queue-box (cons '() '()))
                     (enqueue-name!
                      (lambda (nm)
                        (if (not (%shaker-ht-get user-ht nm))
                            (let ((entries (%shaker-ht-get idx-ht nm)))
                              (if (pair? entries)
                                  (let* ((ent (car entries))
                                         (id-key (number->string (vector-ref ent 0))))
                                    (if (not (%shaker-ht-get visited-idx-ht id-key))
                                        (begin
                                          (%shaker-ht-set-true! visited-idx-ht id-key)
                                          (set-car! selected-box (cons ent (car selected-box)))
                                          (set-car! queue-box (cons ent (car queue-box))))))))))))
                (for-each enqueue-name! (car seed-box))
                (let bfs ()
                  (if (pair? (car queue-box))
                      (let ((ent (caar queue-box)))
                        (set-car! queue-box (cdar queue-box))
                        (for-each enqueue-name! (vector-ref ent 3))
                        (bfs))))
                (if (null? (car selected-box))
                    (if (pair? extra-forms)
                        (append extra-forms user-forms)
                        user-forms)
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
                      (append pulled-forms (append extra-forms user-forms))))))))))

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
