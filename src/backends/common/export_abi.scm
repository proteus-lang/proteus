;;; =======================================================================
;;; Proteus Shared Export ABI, Label Sanitization & LIR Data Helpers (SSOT)
;;; Conforms to DSN-33-14 & DSN-33-25 (Issue #1200)
;;; Shared verbatim across C99 (160_backend_c.scm), Wasm32
;;; (170*_backend_wasm*.scm), and proteus-compiler.wasm.
;;; =======================================================================

(define *c-backend-c-tu* (cons #f '()))
(define *c-backend-c99-fn-syms* (cons '() '()))
(define *c-export-specs* (cons '() '()))
(define *c-export-module-name* (cons "proteus_mod" '()))
(define *native-export-mode* (cons #f '()))
(define *ffi-shadow-guard-enabled* (cons #f '()))
(define *native-obj-export-x86-hook* (cons #f '()))
(define *native-obj-export-aarch64-hook* (cons #f '()))

(define (enable-ffi-shadow-guard!)  (set-car! *ffi-shadow-guard-enabled* #t))
(define (disable-ffi-shadow-guard!) (set-car! *ffi-shadow-guard-enabled* #f))
(define (ffi-shadow-guard-enabled?) (car *ffi-shadow-guard-enabled*))

(define *mode2-api-symbols*
  '(proteus_rt_init
    proteus_rt_shutdown
    proteus_handle_release
    proteus_handle_is_valid
    proteus_last_error_message
    proteus_last_error_code
    proteus_exit_frame_current))

(define (native-export-mode?)       (car *native-export-mode*))
(define (enable-native-export-mode!) (set-car! *native-export-mode* #t))
(define (disable-native-export-mode!) (set-car! *native-export-mode* #f))

(define (set-c-export-specs! specs) (set-car! *c-export-specs* specs))
(define (c-export-specs)            (car *c-export-specs*))

(define (set-c-export-module-name! m) (set-car! *c-export-module-name* m))
(define (c-export-module-name)        (car *c-export-module-name*))

(define (export-abi-mode2-c-fn-name mod-name fn-sym)
  (string-append (%c-export-sanitize-ident mod-name)
                 "_"
                 (%c-export-sanitize-ident fn-sym)))

(define (export-abi-public-c-symbols mod-name specs include-wasm?)
  (let* ((raw-m (%c-export-sanitize-ident mod-name))
         (m (if (= (string-length raw-m) 0) "proteus_mod" raw-m))
         (base (list (string-append m "_ctx_sizeof")
                     (string-append m "_ctx_create")
                     (string-append m "_ctx_init_static")
                     (string-append m "_ctx_reset")
                     (string-append m "_ctx_destroy")
                     (string-append m "_ctx_last_error")))
         (with-wasm (if include-wasm?
                        (append base
                                (list (string-append m "_wasm_alloc")
                                      (string-append m "_wasm_reset")))
                        base)))
    (let loop ((xs specs) (acc (reverse with-wasm)))
      (if (null? xs)
          (reverse acc)
          (let ((sp (car xs)))
            (if (and (pair? sp) (car sp))
                (loop (cdr xs)
                      (cons (string-append m "_" (%c-export-sanitize-ident (car sp))) acc))
                (loop (cdr xs) acc)))))))

(define (%c-export-sanitize-ident s)
  (let* ((raw (if (symbol? s) (symbol->raw-name s) s))
         (len (string-length raw))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (let ((c (string-ref raw i)))
            (if (or (and (char>=? c #\a) (char<=? c #\z))
                    (and (char>=? c #\A) (char<=? c #\Z))
                    (and (char>=? c #\0) (char<=? c #\9))
                    (char=? c #\_))
                (string-set! out i c)
                (string-set! out i #\_))
            (loop (+ i 1)))))))

(define (export-abi-error-codes)
  '((0 "OK" "success")
    (-1 "INVALID_ARG" "invalid argument")
    (-2 "BOUNDS" "slice or bounds exceeded")
    (-3 "FUEL_EXHAUSTED" "fuel exhausted")
    (-4 "ARENA_OOM" "arena out of memory")
    (-5 "BUFFER_TOO_SMALL" "output buffer too small")))

(define (export-abi-valid-raw-ident? s)
  (let ((raw (cond ((symbol? s) (symbol->raw-name s))
                   ((string? s) s)
                   (else ""))))
    (let ((len (string-length raw)))
      (and (> len 0)
           (<= len 128)
           (let loop ((i 0))
             (if (>= i len)
                 #t
                 (let ((c (string-ref raw i)))
                   (cond
                     ((and (char>=? c #\a) (char<=? c #\z)) (loop (+ i 1)))
                     ((and (char>=? c #\A) (char<=? c #\Z)) (loop (+ i 1)))
                     ((and (char>=? c #\0) (char<=? c #\9)) (loop (+ i 1)))
                     ((or (char=? c #\_) (char=? c #\-)) (loop (+ i 1)))
                     (else #f)))))))))

(define (export-abi-normalize-ident s fallback)
  (let* ((san (%c-export-sanitize-ident s))
         (base (if (= (string-length san) 0) fallback san)))
    (let ((c0 (string-ref base 0)))
      (if (and (char>=? c0 #\0) (char<=? c0 #\9))
          (string-append "p_" base)
          base))))

(define (%export-abi-find-out-param norm-params)
  (let loop ((ps norm-params))
    (cond
      ((null? ps) #f)
      ((eq? (cadar ps) 'bytes-out) (caar ps))
      (else (loop (cdr ps))))))

(define (%export-abi-normalize-param p)
  (list (export-abi-normalize-ident (car p) "arg")
        (cadr p)))

(define (%export-abi-normalize-fn mod-san sp)
  (let* ((raw-sym (car sp))
         (raw-name (if (symbol? raw-sym) (symbol->raw-name raw-sym) raw-sym))
         (fn-san (export-abi-normalize-ident raw-sym "fn"))
         (norm-params (map %export-abi-normalize-param (cadr sp)))
         (rt (caddr sp))
         (out-param (%export-abi-find-out-param norm-params)))
    (list (cons 'name raw-name)
          (cons 'ident fn-san)
          (cons 'c-name (string-append mod-san "_" fn-san))
          (cons 'params norm-params)
          (cons 'return-type rt)
          (cons 'out-param out-param))))

(define (export-abi-normalize-spec mod-name specs)
  (let ((mod-san (export-abi-normalize-ident mod-name "proteus_mod")))
    (list 'export-abi-module
          (list 'module-name mod-san)
          (list 'error-codes (export-abi-error-codes))
          (list 'functions (map (lambda (sp) (%export-abi-normalize-fn mod-san sp)) specs)))))

(define (c-sanitize-label lbl)
  (let* ((str (if (symbol? lbl)
                  (let ((s (symbol->raw-name lbl)))
                    (if (or (string=? s "?") (string=? s ""))
                        (symbol->string lbl)
                        s))
                  (if (string? lbl) lbl (number->string lbl))))
         (clean (sanitize-label-str str))
         (len (string-length clean)))
    (if (and (> len 0) (char=? (string-ref clean 0) #\.))
        (let ((res (make-string (+ len 7))))
          (string-set! res 0 #\p)
          (string-set! res 1 #\r)
          (string-set! res 2 #\o)
          (string-set! res 3 #\t)
          (string-set! res 4 #\e)
          (string-set! res 5 #\u)
          (string-set! res 6 #\s)
          (string-set! res 7 #\_)
          (let loop ((i 1))
            (if (< i len)
                (let ((c (string-ref clean i)))
                  (string-set! res (+ i 7) (if (char=? c #\.) #\_ c))
                  (loop (+ i 1)))
                res)))
        clean)))

(define (c-backend-fn-label lbl)
  (let ((s (c-sanitize-label lbl)))
    (if (or (car *c-backend-c-tu*)
            (and (symbol? lbl)
                 (pair? (car *c-backend-c99-fn-syms*))
                 (memq lbl (car *c-backend-c99-fn-syms*))))
        (string-append "proteus_c99_fn_" s)
        s)))

(define (%c-export-resolve-fn-label fn-sym funcs)
  (let* ((base (c-sanitize-label fn-sym))
         (pref (string-append "proteus_fn_" base))
         (pref-us (string-append pref "_")))
    (let loop-exact ((fs funcs))
      (if (null? fs)
          (let loop-base ((fs2 funcs))
            (if (null? fs2)
                (let loop-pref ((fs3 funcs))
                  (if (null? fs3)
                      pref
                      (let ((name (c-backend-fn-label (cadar fs3))))
                        (if (string-starts-with? name pref-us)
                            name
                            (loop-pref (cdr fs3))))))
                (let ((name (c-backend-fn-label (cadar fs2))))
                  (if (string=? name base)
                      name
                      (loop-base (cdr fs2))))))
          (let ((name (c-backend-fn-label (cadar fs))))
            (if (string=? name pref)
                name
                (loop-exact (cdr fs))))))))

(define (c-param-location idx param)
  (cond
    ((memq param '(%ret %tmp2 %arg3 %arg2 %arg1 %arg0 %fp %sp %arg4 %arg5 %tmp0 %tmp1 %hp %env %hlim %tmp3
                   %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7
                   %f8 %f9 %f10 %f11 %f12 %f13 %f14 %f15))
     param)
    ((and (pair? param) (eq? (car param) '%reg))
     (if (and (pair? (cdr param)) (pair? (cddr param))) (caddr param) (cadr param)))
    ((and (pair? param) (eq? (car param) '%freg))
     (cadr param))
    ((and (pair? param) (eq? (car param) '%stack)) param)
    (else
     (list '%stack (* -8 (+ idx 2))))))

(define (c99-flatten-data-chunks lbl chunks relocs-box)
  (let loop ((cs chunks) (pos 0) (rev-bytes '()))
    (if (null? cs)
        (reverse rev-bytes)
        (let ((c (car cs)))
          (cond
            ((integer? c)
             (loop (cdr cs) (+ pos 1) (cons (modulo c 256) rev-bytes)))
            ((and (pair? c) (eq? (car c) 'zero))
             (let ((cnt (cadr c)))
               (let zloop ((k 0) (acc rev-bytes))
                 (if (< k cnt)
                     (zloop (+ k 1) (cons 0 acc))
                     (loop (cdr cs) (+ pos cnt) acc)))))
            ((and (pair? c) (eq? (car c) 'reloc))
             (set-car! relocs-box (cons (list lbl pos (cadr c) (caddr c)) (car relocs-box)))
             (let zloop ((k 0) (acc rev-bytes))
               (if (< k 8)
                   (zloop (+ k 1) (cons 0 acc))
                   (loop (cdr cs) (+ pos 8) acc))))
            (else
             (loop (cdr cs) pos rev-bytes)))))))
