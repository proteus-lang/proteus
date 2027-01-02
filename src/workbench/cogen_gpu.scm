;;; =======================================================================
;;; Direct Cogen Heterogeneous CPU+GPU Dual Specialization Frontend
;;; Path: src/workbench/cogen_gpu.scm
;;; Conforms to DSN-33-21, DSN-37 & Issue #1367
;;;
;;; Lowers a single staged tensor/array DSL specification into:
;;;   1. Single-source-of-truth ABI & tensor layout table (SSOT)
;;;   2. Host C99 launch header (<name>_host_abi.h) with _Static_assert checks
;;;   3. Host Scheme dispatch descriptor (<name>_host.scm) for CPU / Synapse
;;;   4. Verified L_gpu_kernel device IR (<name>_kernel.scm)
;;;   5. Device PTX (SM 7.0+), WGSL (WebGPU 1.0), and CUDA C (.cu)
;;;
;;; Placed in BACKEND_GPU_PASSES (BACKEND_MULTI_TOOLS_PASSES): +0 B on Wasm preview.
;;; Self-hosting constraints:
;;;   - Zero local or top-level set! (boxed cons + set-car!)
;;;   - Binary + and * only (2 arguments)
;;;   - No first-class car/cdr, no dotted variadics, zero Gauche dependencies
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Security Limits (CWE-190, CWE-400) & Fail-Closed Diagnostics
;;; -----------------------------------------------------------------------

(define *cogen-gpu-max-dims* 8)
(define *cogen-gpu-max-elems* 16777216)
(define *cogen-gpu-max-args* 32)
(define *cogen-gpu-max-depth* 128)
(define *cogen-gpu-max-byte-size* 268435456)

(define *cogen-gpu-forbidden-ops*
  '(cons list vector make-vector make_vector make-string make_string
    make-bytevector make_bytevector
    lambda call/cc call-with-current-continuation %raw-call/cc
    dynamic-wind with-exception-handler %with-handler
    raise %raise eval apply map for-each
    set! set-car! set-cdr! vector-set! string-set!
    %global-set! %closure-set! %atomic-cas!
    %make-closure %make-closure-env
    %inline-asm top-asm %syscall define-foreign addrspace-cast))

(define (%cg-gpu-join-lines lines)
  (let loop ((xs lines) (acc ""))
    (if (null? xs)
        acc
        (loop (cdr xs)
              (if (= (string-length acc) 0)
                  (string-append (car xs) "\n")
                  (string-append (car xs) "\n" acc))))))

(define (%cg-gpu-char->string ch)
  (let ((st (make-string 1)))
    (string-set! st 0 ch)
    st))

(define (%cg-gpu-escape-str s)
  (let ((len (string-length s)))
    (let loop ((i 0) (acc ""))
      (if (>= i len)
          acc
          (let ((c (string-ref s i)))
            (cond
              ((char=? c #\\) (loop (+ i 1) (string-append acc "\\\\")))
              ((char=? c #\") (loop (+ i 1) (string-append acc "\\\"")))
              ((char=? c #\newline) (loop (+ i 1) (string-append acc "\\n")))
              (else (loop (+ i 1) (string-append acc (%cg-gpu-char->string c))))))))))

(define (cogen-gpu-format-diag-sexpr code gfile gline gcol ifile iline icol msg)
  (string-append
   "(diagnostic (id " code ")"
   " (severity error)"
   " (span (file \"" (%cg-gpu-escape-str gfile) "\")"
   " (line " (number->string gline) ")"
   " (col " (number->string gcol) "))"
   " (dual-span (interp-file \"" (%cg-gpu-escape-str ifile) "\")"
   " (interp-line " (number->string iline) ")"
   " (interp-col " (number->string icol) "))"
   " (message \"" (%cg-gpu-escape-str msg) "\")"
   " (fix-hint \"Use pure scalar arithmetic and bounded buffer load/store without heap allocation or closures.\"))\n"))

(define (cogen-gpu-format-diag-human code gfile gline gcol ifile iline icol msg)
  (string-append
   gfile ":" (number->string gline) ":" (number->string gcol)
   ": error[" code "]: " msg
   " (interp " ifile ":" (number->string iline) ":" (number->string icol) ")\n"))

(define (%cg-gpu-err code gfile gline gcol ifile iline icol msg)
  (list 'err code
        (cogen-gpu-format-diag-sexpr code gfile gline gcol ifile iline icol msg)
        (cogen-gpu-format-diag-human code gfile gline gcol ifile iline icol msg)))

(define (%cg-gpu-dtype-bytes dtype)
  (cond
    ((or (eq? dtype 'f64) (eq? dtype 'i64)) 8)
    ((or (eq? dtype 'f32) (eq? dtype 'i32) (eq? dtype 'u32)) 4)
    (else #f)))

(define (%cg-gpu-dtype-align dtype)
  (%cg-gpu-dtype-bytes dtype))

(define (%cg-gpu-c-scalar-ty dtype)
  (cond
    ((eq? dtype 'f32) "float")
    ((eq? dtype 'f64) "double")
    ((eq? dtype 'i32) "int32_t")
    ((eq? dtype 'u32) "uint32_t")
    ((eq? dtype 'i64) "int64_t")
    (else "uint32_t")))

(define (%cg-gpu-checked-mul a b limit)
  (cond
    ((or (not (integer? a)) (not (exact? a)) (< a 0)
         (not (integer? b)) (not (exact? b)) (< b 0))
     #f)
    ((or (= a 0) (= b 0)) 0)
    ((> a (quotient limit b)) #f)
    (else (* a b))))

(define (%cg-gpu-align-up off align)
  (let ((rem (modulo off align)))
    (if (= rem 0) off (+ off (- align rem)))))

(define (%cg-gpu-next-pow2 n)
  (let loop ((p 1))
    (if (>= p n) p (loop (* p 2)))))

(define (%cg-gpu-compute-strides shape)
  (let loop ((rs (reverse shape)) (acc 1) (out '()))
    (if (null? rs)
        out
        (let ((next-acc (%cg-gpu-checked-mul acc (car rs) *cogen-gpu-max-elems*)))
          (if (not next-acc)
              #f
              (loop (cdr rs) next-acc (cons acc out)))))))

(define (%cg-gpu-compute-elems shape)
  (let loop ((ds shape) (acc 1))
    (if (null? ds)
        acc
        (let ((d (car ds)))
          (if (or (not (integer? d)) (not (exact? d)) (<= d 0))
              #f
              (let ((next-acc (%cg-gpu-checked-mul acc d *cogen-gpu-max-elems*)))
                (if (not next-acc) #f (loop (cdr ds) next-acc))))))))

(define (%cg-gpu-field-get alist key default)
  (let ((h (assq key alist)))
    (if h (cdr h) default)))

;;; -----------------------------------------------------------------------
;;; 2. GPU Eligibility Verifier (Fail-Closed COGEN-GPU-INELIGIBLE)
;;; -----------------------------------------------------------------------

(define (cogen-gpu-check-expr-eligible expr kname gfile gline gcol ifile iline icol)
  (let ((err-box (cons #f '())))
    (let walk ((node expr) (depth 0))
      (cond
        ((car err-box) #f)
        ((> depth *cogen-gpu-max-depth*)
         (set-car! err-box
                   (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                (string-append "expression nesting depth exceeds "
                                               (number->string *cogen-gpu-max-depth*)
                                               " (CWE-400)"))))
        ((pair? node)
         (let ((hd (car node)))
           (cond
             ((and (symbol? hd) (memq hd *cogen-gpu-forbidden-ops*))
              (set-car! err-box
                        (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                     (string-append "forbidden non-GPU operation '"
                                                    (symbol->string hd) "' (heap allocation/closure/escape)"))))
             ((and (symbol? hd) (eq? hd kname))
              (set-car! err-box
                        (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                     (string-append "recursive call to kernel '"
                                                    (symbol->string kname) "' is not GPU-eligible"))))
             ((and (symbol? hd) (not (memq hd '(+ - * / < <= > >= = load store if let begin global-id-x thread-id-x block-id-x block-dim-x))))
              (set-car! err-box
                        (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                     (string-append "unsupported or escaping call '"
                                                    (symbol->string hd) "' in GPU kernel body"))))
             (else
              (let loop ((xs (cdr node)))
                (if (pair? xs)
                    (begin
                      (walk (car xs) (+ depth 1))
                      (loop (cdr xs)))))))))
        ((or (string? node) (vector? node))
         (set-car! err-box
                   (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                "non-scalar literal (string/vector) is not GPU-eligible")))
        (else #t)))
    (if (car err-box)
        (car err-box)
        (list 'ok))))

;;; -----------------------------------------------------------------------
;;; 3. SSOT Struct & Tensor Layout Builder (CWE-190 / CWE-400)
;;; -----------------------------------------------------------------------

;; Entry format in input params list:
;;   Buffer : (buffer <name> <addr-space> <dtype> <shape-list>)
;;            addr-space in (global const-global shared)
;;   Scalar : (scalar <name> <dtype>)
;;   Const  : (const  <name> <dtype> <value>)  ;; evaporated at Now stage!
(define (cogen-gpu-build-layout-table kname params wg-size elem-count gfile gline gcol ifile iline icol)
  (cond
    ((not (%gpu-valid-ident? kname))
     (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                  "invalid GPU kernel identifier (CWE-20)"))
    ((or (not (integer? wg-size)) (not (exact? wg-size)) (< wg-size 1) (> wg-size 1024))
     (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                  "workgroup-size must be within 1..1024 (CWE-400)"))
    ((> (length params) *cogen-gpu-max-args*)
     (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                  (string-append "kernel parameter count exceeds "
                                 (number->string *cogen-gpu-max-args*) " (CWE-400)")))
    ((or (not (integer? elem-count)) (not (exact? elem-count)) (< elem-count 1) (> elem-count *cogen-gpu-max-elems*))
     (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                  "kernel element count out of bounds 1..16777216 (CWE-400)"))
    (else
     (let ((seen-box (cons '() '()))
           (consts-box (cons '() '()))
           (fields-box (cons '() '()))
           (off-box (cons 0 '()))
           (max-align-box (cons 4 '()))
           (err-box (cons #f '())))
       (let loop ((ps params))
         (if (and (pair? ps) (not (car err-box)))
             (let* ((p (car ps))
                    (tag (if (pair? p) (car p) #f))
                    (nm (if (and (pair? p) (pair? (cdr p))) (cadr p) #f)))
               (cond
                 ((not (%gpu-valid-ident? nm))
                  (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                 "invalid parameter identifier (CWE-20)")))
                 ((memq nm (car seen-box))
                  (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                 (string-append "duplicate parameter name '" (symbol->string nm) "'"))))
                 ((eq? tag 'const)
                  (let ((dtype (caddr p))
                        (val (cadddr p)))
                    (if (not (%cg-gpu-dtype-bytes dtype))
                        (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                       "unsupported const dtype (CWE-20)"))
                        (begin
                          (set-car! seen-box (cons nm (car seen-box)))
                          (set-car! consts-box (cons (list nm dtype val) (car consts-box)))))))
                 ((eq? tag 'scalar)
                  (let* ((dtype (caddr p))
                         (sz (%cg-gpu-dtype-bytes dtype)))
                    (if (not sz)
                        (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                       "unsupported scalar dtype (CWE-20)"))
                        (let* ((al sz)
                               (off (%cg-gpu-align-up (car off-box) al)))
                          (set-car! seen-box (cons nm (car seen-box)))
                          (if (> al (car max-align-box)) (set-car! max-align-box al))
                          (set-car! off-box (+ off sz))
                          (set-car! fields-box
                                    (cons (list (cons 'kind 'scalar)
                                                (cons 'name nm)
                                                (cons 'dtype dtype)
                                                (cons 'offset off)
                                                (cons 'size sz)
                                                (cons 'align al))
                                          (car fields-box)))))))
                 ((eq? tag 'buffer)
                  (let* ((space (caddr p))
                         (dtype (cadddr p))
                         (shape (list-ref p 4))
                         (eb (%cg-gpu-dtype-bytes dtype)))
                    (cond
                      ((not (memq space '(global const-global shared)))
                       (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                      "invalid buffer address space (CWE-20)")))
                      ((not eb)
                       (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                      "unsupported buffer dtype (CWE-20)")))
                      ((or (not (list? shape)) (null? shape) (> (length shape) *cogen-gpu-max-dims*))
                       (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                      "tensor rank must be within 1..8 (CWE-400)")))
                      (else
                       (let* ((ec (%cg-gpu-compute-elems shape))
                              (strides (%cg-gpu-compute-strides shape))
                              (bytes (if ec (%cg-gpu-checked-mul ec eb *cogen-gpu-max-byte-size*) #f)))
                         (if (or (not ec) (not strides) (not bytes))
                             (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                            "tensor shape overflow or exceeds 256 MiB / 16M elements (CWE-190/CWE-400)"))
                             (let* ((al 8)
                                    (sz 8)
                                    (off (%cg-gpu-align-up (car off-box) al)))
                               (set-car! seen-box (cons nm (car seen-box)))
                               (if (> al (car max-align-box)) (set-car! max-align-box al))
                               (set-car! off-box (+ off sz))
                               (set-car! fields-box
                                         (cons (list (cons 'kind 'buffer)
                                                     (cons 'name nm)
                                                     (cons 'addr-space space)
                                                     (cons 'dtype dtype)
                                                     (cons 'elem-bytes eb)
                                                     (cons 'shape shape)
                                                     (cons 'strides strides)
                                                     (cons 'elem-count ec)
                                                     (cons 'buffer-bytes bytes)
                                                     (cons 'offset off)
                                                     (cons 'size sz)
                                                     (cons 'align al))
                                               (car fields-box))))))))))
                 (else
                  (set-car! err-box (%cg-gpu-err "COGEN-GPU-LIMIT" gfile gline gcol ifile iline icol
                                                 "unknown kernel parameter descriptor"))))
               (loop (cdr ps)))))
       (if (car err-box)
           (car err-box)
           ;; Append implicit launch element count field `n : u32` if not already declared
           (begin
             (if (not (memq 'n (car seen-box)))
                 (let ((off (%cg-gpu-align-up (car off-box) 4)))
                   (set-car! off-box (+ off 4))
                   (set-car! fields-box
                             (cons (list (cons 'kind 'scalar)
                                         (cons 'name 'n)
                                         (cons 'dtype 'u32)
                                         (cons 'offset off)
                                         (cons 'size 4)
                                         (cons 'align 4))
                                   (car fields-box)))))
             (let* ((struct-align (car max-align-box))
                    (struct-size (%cg-gpu-align-up (car off-box) struct-align))
                    (grid-x (quotient (+ elem-count (- wg-size 1)) wg-size)))
               (list 'ok
                     (list (cons 'kernel-name kname)
                           (cons 'workgroup-size wg-size)
                           (cons 'grid-x grid-x)
                           (cons 'elem-count elem-count)
                           (cons 'struct-align struct-align)
                           (cons 'struct-size struct-size)
                           (cons 'fields (reverse (car fields-box)))
                           (cons 'evaporated-constants (reverse (car consts-box))))))))))))

;;; -----------------------------------------------------------------------
;;; 4. Constant Folding & L_gpu_kernel Lowering
;;; -----------------------------------------------------------------------

(define (%cg-gpu-subst-and-fold expr consts)
  (cond
    ((symbol? expr)
     (let ((h (assq expr consts)))
       (if h (caddr h) expr)))
    ((pair? expr)
     (let ((op (car expr)))
       (cond
         ((and (memq op '(+ - * /)) (= (length expr) 3))
          (let ((l (%cg-gpu-subst-and-fold (cadr expr) consts))
                (r (%cg-gpu-subst-and-fold (caddr expr) consts)))
            (cond
              ((and (number? l) (number? r) (not (and (eq? op '/) (= r 0))))
               (cond
                 ((eq? op '+) (+ l r))
                 ((eq? op '-) (- l r))
                 ((eq? op '*) (* l r))
                 (else (/ l r))))
              ((and (eq? op '+) (number? l) (= l 0)) r)
              ((and (eq? op '+) (number? r) (= r 0)) l)
              ((and (eq? op '-) (number? r) (= r 0)) l)
              ((and (eq? op '*) (number? l) (= l 1)) r)
              ((and (eq? op '*) (number? r) (= r 1)) l)
              ((and (eq? op '*) (number? l) (= l 0)) 0)
              ((and (eq? op '*) (number? r) (= r 0)) 0)
              (else (list op l r)))))
         (else
          (map (lambda (sub) (%cg-gpu-subst-and-fold sub consts)) expr)))))
    (else expr)))

(define (%cg-gpu-reduce-steps tile-sym stride op acc)
  (if (<= stride 0)
      (reverse acc)
      (%cg-gpu-reduce-steps
       tile-sym (quotient stride 2) op
       (cons '(barrier-workgroup)
             (cons (list 'if (list '< 'l stride)
                         (list 'store tile-sym 'l
                               (list op (list 'load tile-sym 'l)
                                     (list 'load tile-sym (list '+ 'l stride)))))
                   acc)))))

(define (cogen-gpu-lower-kernel-spec spec layout-table)
  (let* ((kname (%cg-gpu-field-get layout-table 'kernel-name 'kernel))
         (kind (%cg-gpu-field-get spec 'kind 'map))
         (wg (%cg-gpu-field-get layout-table 'workgroup-size 64))
         (fields (%cg-gpu-field-get layout-table 'fields '()))
         (consts (%cg-gpu-field-get layout-table 'evaporated-constants '()))
         (out-name (%cg-gpu-field-get spec 'out-name 'out))
         (raw-body (%cg-gpu-field-get spec 'body-expr 0))
         (combine-op (%cg-gpu-field-get spec 'combine-op '+))
         (gfile (%cg-gpu-field-get spec 'guest-file "<guest>"))
         (gline (%cg-gpu-field-get spec 'guest-line 1))
         (gcol (%cg-gpu-field-get spec 'guest-col 1))
         (ifile (%cg-gpu-field-get spec 'interp-file "<interp>"))
         (iline (%cg-gpu-field-get spec 'interp-line 1))
         (icol (%cg-gpu-field-get spec 'interp-col 1))
         (elig (cogen-gpu-check-expr-eligible raw-body kname gfile gline gcol ifile iline icol)))
    (if (eq? (car elig) 'err)
        elig
        (let* ((folded (%cg-gpu-subst-and-fold raw-body consts))
               (out-field (let fl ((fs fields))
                            (cond
                              ((null? fs) #f)
                              ((eq? (%cg-gpu-field-get (car fs) 'name #f) out-name) (car fs))
                              (else (fl (cdr fs))))))
               (out-dtype (if out-field (%cg-gpu-field-get out-field 'dtype 'f32) 'f32))
               (kparams (map (lambda (f)
                               (let ((nm (%cg-gpu-field-get f 'name #f))
                                     (fk (%cg-gpu-field-get f 'kind #f)))
                                 (if (eq? fk 'buffer)
                                     (list nm (list 'ptr (%cg-gpu-field-get f 'addr-space 'global)
                                                    (%cg-gpu-field-get f 'dtype 'f32)))
                                     (list nm (%cg-gpu-field-get f 'dtype 'u32)))))
                             fields))
               (kform
                (if (eq? kind 'reduce)
                    (let* ((sh-len (%cg-gpu-next-pow2 wg))
                           (init-v (if (or (eq? out-dtype 'f32) (eq? out-dtype 'f64))
                                       (if (eq? combine-op '*) 1.0 0.0)
                                       (if (eq? combine-op '*) 1 0)))
                           (steps (%cg-gpu-reduce-steps 'tile (quotient sh-len 2) combine-op '())))
                      (list 'define-gpu-kernel (cons kname kparams)
                            (list 'workgroup-size sh-len 1 1)
                            (list 'shared (list 'tile (list 'array out-dtype sh-len)))
                            (cons 'let
                                  (cons (list (list 'i (list 'global-id-x))
                                              (list 'l (list 'thread-id-x)))
                                        (append (list (list 'store 'tile 'l init-v)
                                                      (list 'if (list '< 'i 'n)
                                                            (list 'store 'tile 'l folded))
                                                      '(barrier-workgroup))
                                                (append steps
                                                        (list '(barrier-workgroup)
                                                              (list 'if (list '= 'l 0)
                                                                    (list 'store out-name
                                                                          (list 'block-id-x)
                                                                          (list 'load 'tile 0))))))))))
                    (list 'define-gpu-kernel (cons kname kparams)
                          (list 'workgroup-size wg 1 1)
                          (list 'let (list (list 'i (list 'global-id-x)))
                                (list 'if (list '< 'i 'n)
                                      (list 'store out-name 'i folded))))))
               (vr (verify-gpu-kernel-ir kform)))
          (if (eq? (car vr) 'err)
              (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol (cadr vr))
              (list 'ok kform))))))

;;; -----------------------------------------------------------------------
;;; 5. Simultaneous Host + Device Emitters (SSOT Layout Table)
;;; -----------------------------------------------------------------------

(define (cogen-gpu-emit-host-c-header layout-table)
  (let* ((kname (%gpu-c-ident (%cg-gpu-field-get layout-table 'kernel-name 'kernel)))
         (guard-name (string-append "PROTEUS_GPU_ABI_" kname "_H"))
         (wg (%cg-gpu-field-get layout-table 'workgroup-size 64))
         (gx (%cg-gpu-field-get layout-table 'grid-x 1))
         (ec (%cg-gpu-field-get layout-table 'elem-count 1))
         (ssz (%cg-gpu-field-get layout-table 'struct-size 0))
         (sal (%cg-gpu-field-get layout-table 'struct-align 8))
         (fields (%cg-gpu-field-get layout-table 'fields '()))
         (consts (%cg-gpu-field-get layout-table 'evaporated-constants '()))
         (lines-box (cons '() '()))
         (push! (lambda (s) (set-car! lines-box (cons s (car lines-box))))))
    (push! (string-append "/* Generated by Proteus Direct Cogen GPU SSOT (Issue #1367): " kname " */"))
    (push! (string-append "#ifndef " guard-name))
    (push! (string-append "#define " guard-name))
    (push! "#include <stdint.h>")
    (push! "#include <stddef.h>")
    (push! "")
    (push! (string-append "#define " kname "_WORKGROUP_X " (number->string wg) "u"))
    (push! (string-append "#define " kname "_GRID_X " (number->string gx) "u"))
    (push! (string-append "#define " kname "_ELEM_COUNT " (number->string ec) "u"))
    (push! (string-append "#define " kname "_LAUNCH_ARGS_SIZE " (number->string ssz) "u"))
    (push! (string-append "#define " kname "_LAUNCH_ARGS_ALIGN " (number->string sal) "u"))
    (push! (string-append "#define " kname "_EVAPORATED_CONST_COUNT " (number->string (length consts)) "u"))
    (for-each
     (lambda (f)
       (let ((fn (%gpu-c-ident (%cg-gpu-field-get f 'name 'f)))
             (off (%cg-gpu-field-get f 'offset 0)))
         (push! (string-append "#define " kname "_OFF_" fn " " (number->string off) "u"))
         (if (eq? (%cg-gpu-field-get f 'kind #f) 'buffer)
             (begin
               (push! (string-append "#define " kname "_BUF_BYTES_" fn " "
                                     (number->string (%cg-gpu-field-get f 'buffer-bytes 0)) "u"))
               (push! (string-append "#define " kname "_BUF_ELEMS_" fn " "
                                     (number->string (%cg-gpu-field-get f 'elem-count 0)) "u"))
               (let sloop ((ss (%cg-gpu-field-get f 'strides '())) (d 0))
                 (if (pair? ss)
                     (begin
                       (push! (string-append "#define " kname "_STRIDE_" fn "_" (number->string d) " "
                                             (number->string (car ss)) "u"))
                       (sloop (cdr ss) (+ d 1)))))))))
     fields)
    (push! "")
    (push! "typedef struct {")
    (for-each
     (lambda (f)
       (let ((fn (%gpu-c-ident (%cg-gpu-field-get f 'name 'f))))
         (if (eq? (%cg-gpu-field-get f 'kind #f) 'buffer)
             (let ((ctype (%cg-gpu-c-scalar-ty (%cg-gpu-field-get f 'dtype 'f32)))
                   (qual (if (eq? (%cg-gpu-field-get f 'addr-space 'global) 'const-global) "const " "")))
               (push! (string-append "  " qual ctype " *" fn ";")))
             (push! (string-append "  " (%cg-gpu-c-scalar-ty (%cg-gpu-field-get f 'dtype 'u32)) " " fn ";")))))
     fields)
    (push! (string-append "} " kname "_launch_args_t;"))
    (push! "")
    (push! (string-append "#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L"))
    (push! (string-append "_Static_assert(sizeof(" kname "_launch_args_t) == "
                          (number->string ssz) "u, \"SSOT launch struct size mismatch\");"))
    (for-each
     (lambda (f)
       (let ((fn (%gpu-c-ident (%cg-gpu-field-get f 'name 'f)))
             (off (%cg-gpu-field-get f 'offset 0)))
         (push! (string-append "_Static_assert(offsetof(" kname "_launch_args_t, " fn ") == "
                               (number->string off) "u, \"SSOT field offset mismatch: " fn "\");"))))
     fields)
    (push! "#endif")
    (push! "")
    (push! (string-append "#endif /* " guard-name " */"))
    (%cg-gpu-join-lines (car lines-box))))

(define (%cg-gpu-fmt-datum x)
  (cond
    ((symbol? x) (symbol->string x))
    ((number? x) (number->string x))
    ((string? x) (string-append "\"" (%cg-gpu-escape-str x) "\""))
    ((boolean? x) (if x "#t" "#f"))
    ((null? x) "()")
    ((pair? x)
     (let ((items (let loop ((xs x) (acc '()))
                    (cond
                      ((null? xs) (reverse acc))
                      ((pair? xs) (loop (cdr xs) (cons (%cg-gpu-fmt-datum (car xs)) acc)))
                      (else (reverse (cons (string-append ". " (%cg-gpu-fmt-datum xs)) acc)))))))
       (string-append "("
                      (let join ((is items) (s ""))
                        (if (null? is)
                            s
                            (join (cdr is)
                                  (if (= (string-length s) 0)
                                      (car is)
                                      (string-append s " " (car is))))))
                      ")")))
    (else "()")))

(define (cogen-gpu-emit-host-scheme-dispatch layout-table)
  (let* ((kname (%gpu-c-ident (%cg-gpu-field-get layout-table 'kernel-name 'kernel)))
         (wg (%cg-gpu-field-get layout-table 'workgroup-size 64))
         (gx (%cg-gpu-field-get layout-table 'grid-x 1))
         (ec (%cg-gpu-field-get layout-table 'elem-count 1))
         (fields (%cg-gpu-field-get layout-table 'fields '()))
         (lines-box (cons '() '()))
         (push! (lambda (s) (set-car! lines-box (cons s (car lines-box))))))
    (push! (string-append ";;; Generated by Proteus Direct Cogen GPU SSOT (Issue #1367): " kname))
    (push! (string-append "(define *" kname "-gpu-abi-layout* '" (%cg-gpu-fmt-datum layout-table) ")"))
    (push! (string-append "(define (" kname "-host-launch-config)"))
    (push! (string-append "  (list (cons 'grid-x " (number->string gx) ")"
                          " (cons 'workgroup-x " (number->string wg) ")"
                          " (cons 'elem-count " (number->string ec) ")))"))
    (push! (string-append "(define (" kname "-host-buffer-spec)"))
    (let ((bspec (let loop ((fs fields) (acc '()))
                   (if (null? fs)
                       (reverse acc)
                       (let ((f (car fs)))
                         (if (eq? (%cg-gpu-field-get f 'kind #f) 'buffer)
                             (loop (cdr fs)
                                   (cons (list (%cg-gpu-field-get f 'name #f)
                                               (%cg-gpu-field-get f 'addr-space 'global)
                                               (%cg-gpu-field-get f 'dtype 'f32)
                                               (%cg-gpu-field-get f 'buffer-bytes 0)
                                               (%cg-gpu-field-get f 'offset 0))
                                         acc))
                             (loop (cdr fs) acc)))))))
      (push! (string-append "  '" (%cg-gpu-fmt-datum bspec) ")")))
    (push! (string-append "(define (" kname "-host-validate-buffers buf-alist)"))
    (push! "  (let loop ((specs (" )
    (set-car! lines-box (cdr (car lines-box)))
    (push! (string-append "  (let loop ((specs (" kname "-host-buffer-spec)))"))
    (push! "    (if (null? specs) #t")
    (push! "        (let* ((s (car specs)) (hit (assq (car s) buf-alist)))")
    (push! "          (and hit (>= (cdr hit) (cadddr s)) (loop (cdr specs)))))))")
    (%cg-gpu-join-lines (car lines-box))))

(define (%cg-gpu-cuda-expr expr)
  (cond
    ((number? expr) (number->string expr))
    ((symbol? expr) (%gpu-c-ident expr))
    ((pair? expr)
     (let ((op (car expr))
           (args (cdr expr)))
       (cond
         ((eq? op 'global-id-x) "(blockIdx.x * blockDim.x + threadIdx.x)")
         ((eq? op 'thread-id-x) "threadIdx.x")
         ((eq? op 'block-id-x) "blockIdx.x")
         ((eq? op 'block-dim-x) "blockDim.x")
         ((eq? op 'load)
          (string-append (%gpu-c-ident (car args)) "[" (%cg-gpu-cuda-expr (cadr args)) "]"))
         ((memq op '(+ - * / < <= > >= =))
          (let ((os (if (eq? op '=) " == " (string-append " " (symbol->string op) " "))))
            (string-append "(" (%cg-gpu-cuda-expr (car args)) os (%cg-gpu-cuda-expr (cadr args)) ")")))
         (else "0"))))
    (else "0")))

(define (%cg-gpu-cuda-stmt! push! indent stmt)
  (let ((pad (let loop ((i 0) (s "")) (if (>= i indent) s (loop (+ i 1) (string-append s "  "))))))
    (cond
      ((and (pair? stmt) (eq? (car stmt) 'barrier-workgroup))
       (push! (string-append pad "__syncthreads();")))
      ((and (pair? stmt) (eq? (car stmt) 'store))
       (push! (string-append pad (%gpu-c-ident (cadr stmt)) "[" (%cg-gpu-cuda-expr (caddr stmt)) "] = "
                             (%cg-gpu-cuda-expr (cadddr stmt)) ";")))
      ((and (pair? stmt) (eq? (car stmt) 'if))
       (push! (string-append pad "if (" (%cg-gpu-cuda-expr (cadr stmt)) ") {"))
       (%cg-gpu-cuda-stmt! push! (+ indent 1) (caddr stmt))
       (if (pair? (cdddr stmt))
           (begin
             (push! (string-append pad "} else {"))
             (%cg-gpu-cuda-stmt! push! (+ indent 1) (cadddr stmt))))
       (push! (string-append pad "}")))
      ((and (pair? stmt) (eq? (car stmt) 'begin))
       (for-each (lambda (s) (%cg-gpu-cuda-stmt! push! indent s)) (cdr stmt)))
      ((and (pair? stmt) (eq? (car stmt) 'let))
       (for-each
        (lambda (b)
          (push! (string-append pad "uint32_t " (%gpu-c-ident (car b)) " = " (%cg-gpu-cuda-expr (cadr b)) ";")))
        (cadr stmt))
       (for-each (lambda (s) (%cg-gpu-cuda-stmt! push! indent s)) (cddr stmt)))
      (else #f))))

(define (cogen-gpu-emit-cuda-c-module kform)
  (let ((vr (verify-gpu-kernel-ir kform)))
    (if (eq? (car vr) 'err)
        vr
        (let* ((parsed (%gpu-parse-kernel kform))
               (kname (%gpu-c-ident (list-ref parsed 1)))
               (params (list-ref parsed 2))
               (shared-decls (list-ref parsed 4))
               (body (list-ref parsed 5))
               (lines-box (cons '() '()))
               (push! (lambda (s) (set-car! lines-box (cons s (car lines-box))))))
          (push! "/* Generated by Proteus Direct Cogen GPU CUDA C Emitter (Issue #1367) */")
          (push! "#include <stdint.h>")
          (push! "")
          (let ((pstrs (map (lambda (p)
                              (let ((pn (%gpu-c-ident (car p)))
                                    (pty (cadr p)))
                                (if (%gpu-ptr-type? pty)
                                    (string-append (if (eq? (cadr pty) 'const-global) "const " "")
                                                   (%cg-gpu-c-scalar-ty (caddr pty)) " *" pn)
                                    (string-append (%cg-gpu-c-scalar-ty pty) " " pn))))
                            params)))
            (push! (string-append "extern \"C\" __global__ void " kname "("
                                  (let join ((xs pstrs) (acc ""))
                                    (if (null? xs)
                                        acc
                                        (join (cdr xs)
                                              (if (= (string-length acc) 0)
                                                  (car xs)
                                                  (string-append acc ", " (car xs))))))
                                  ") {")))
          (for-each
           (lambda (sd)
             (let ((sn (%gpu-c-ident (car sd)))
                   (ety (%cg-gpu-c-scalar-ty (car (cdadr sd))))
                   (slen (cadr (cdadr sd))))
               (push! (string-append "  __shared__ " ety " " sn "[" (number->string slen) "];"))))
           shared-decls)
          (for-each (lambda (st) (%cg-gpu-cuda-stmt! push! 1 st)) body)
          (push! "}")
          (list 'ok (%cg-gpu-join-lines (car lines-box)))))))

;;; -----------------------------------------------------------------------
;;; 6. Unified Dual Specialization Driver
;;; -----------------------------------------------------------------------

(define (cogen-gpu-parse-targets-csv csv)
  (if (or (not (string? csv)) (= (string-length csv) 0))
      (list 'err "COGEN-GPU-INVALID-TARGET" "empty --emit-gpu target list")
      (let* ((len (string-length csv))
             (parts (let loop ((i 0) (start 0) (acc '()))
                      (cond
                        ((>= i len) (reverse (cons (substring csv start len) acc)))
                        ((char=? (string-ref csv i) #\,)
                         (loop (+ i 1) (+ i 1) (cons (substring csv start i) acc)))
                        (else (loop (+ i 1) start acc))))))
        (let check ((ps parts) (acc '()))
          (if (null? ps)
              (list 'ok (reverse acc))
              (let ((t (car ps)))
                (cond
                  ((string=? t "all")
                   (list 'ok '(ptx wgsl cuda host-c host-scm)))
                  ((member t '("ptx" "wgsl" "cuda" "host-c" "host-scm"))
                   (let ((sym (string->symbol t)))
                     (check (cdr ps) (if (memq sym acc) acc (cons sym acc)))))
                  (else
                   (list 'err "COGEN-GPU-INVALID-TARGET"
                         (string-append "unsupported --emit-gpu target '" t
                                        "' (expected ptx,wgsl,cuda,host-c,host-scm,all)"))))))))))

(define (cogen-specialize-heterogeneous-gpu spec targets)
  (let* ((kname (%cg-gpu-field-get spec 'kernel-name 'kernel))
         (params (%cg-gpu-field-get spec 'params '()))
         (wg (%cg-gpu-field-get spec 'workgroup-size 64))
         (ec (%cg-gpu-field-get spec 'elem-count 1))
         (gfile (%cg-gpu-field-get spec 'guest-file "<guest>"))
         (gline (%cg-gpu-field-get spec 'guest-line 1))
         (gcol (%cg-gpu-field-get spec 'guest-col 1))
         (ifile (%cg-gpu-field-get spec 'interp-file "<interp>"))
         (iline (%cg-gpu-field-get spec 'interp-line 1))
         (icol (%cg-gpu-field-get spec 'interp-col 1))
         (lt-res (cogen-gpu-build-layout-table kname params wg ec gfile gline gcol ifile iline icol)))
    (if (eq? (car lt-res) 'err)
        lt-res
        (let* ((lt (cadr lt-res))
               (kr (cogen-gpu-lower-kernel-spec spec lt)))
          (if (eq? (car kr) 'err)
              kr
              (let* ((kform (cadr kr))
                     (out-box (cons (list (cons 'layout lt) (cons 'kernel-form kform)) '()))
                     (err-box (cons #f '())))
                (if (memq 'ptx targets)
                    (let ((pr (emit-gpu-ptx-module (list kform) '())))
                      (if (or (eq? (car pr) 'err) (not (verify-ptx-text-structure (cadr pr))))
                          (set-car! err-box (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                                         "PTX emission or structure verification failed"))
                          (set-car! out-box (cons (cons 'ptx (cadr pr)) (car out-box))))))
                (if (and (not (car err-box)) (memq 'wgsl targets))
                    (let ((wr (emit-gpu-wgsl-module (list kform) '())))
                      (if (or (eq? (car wr) 'err) (not (verify-wgsl-text-structure (cadr wr))))
                          (set-car! err-box (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                                         "WGSL emission or structure verification failed"))
                          (set-car! out-box (cons (cons 'wgsl (cadr wr)) (car out-box))))))
                (if (and (not (car err-box)) (memq 'cuda targets))
                    (let ((cr (cogen-gpu-emit-cuda-c-module kform)))
                      (if (eq? (car cr) 'err)
                          (set-car! err-box (%cg-gpu-err "COGEN-GPU-INELIGIBLE" gfile gline gcol ifile iline icol
                                                         (cadr cr)))
                          (set-car! out-box (cons (cons 'cuda (cadr cr)) (car out-box))))))
                (if (and (not (car err-box)) (memq 'host-c targets))
                    (set-car! out-box (cons (cons 'host-c (cogen-gpu-emit-host-c-header lt)) (car out-box))))
                (if (and (not (car err-box)) (memq 'host-scm targets))
                    (set-car! out-box (cons (cons 'host-scm (cogen-gpu-emit-host-scheme-dispatch lt)) (car out-box))))
                (if (car err-box)
                    (car err-box)
                    (list 'ok (reverse (car out-box))))))))))

;;; -----------------------------------------------------------------------
;;; 7. Tensor Kernel DSL Parser (with line/column tracking for DualSourceSpan)
;;; -----------------------------------------------------------------------

(define (%cg-gpu-ws? c)
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\return)))
(define (%cg-gpu-digit? c)
  (and (char>=? c #\0) (char<=? c #\9)))
(define (%cg-gpu-id-start? c)
  (or (and (char>=? c #\a) (char<=? c #\z))
      (and (char>=? c #\A) (char<=? c #\Z))
      (char=? c #\_)))
(define (%cg-gpu-id-cont? c)
  (or (%cg-gpu-id-start? c) (%cg-gpu-digit? c)))

(define (%cg-gpu-trim s)
  (let ((len (string-length s)))
    (let l ((i 0))
      (if (and (< i len) (%cg-gpu-ws? (string-ref s i)))
          (l (+ i 1))
          (let r ((j len))
            (if (and (> j i) (%cg-gpu-ws? (string-ref s (- j 1))))
                (r (- j 1))
                (substring s i j)))))))

(define (%cg-gpu-split-lines text)
  (let ((len (string-length text)))
    (let loop ((i 0) (start 0) (line-no 1) (acc '()))
      (if (>= i len)
          (reverse (if (< start len)
                       (cons (cons line-no (substring text start len)) acc)
                       acc))
          (if (char=? (string-ref text i) #\newline)
              (loop (+ i 1) (+ i 1) (+ line-no 1)
                    (cons (cons line-no (substring text start i)) acc))
              (loop (+ i 1) start line-no acc))))))

(define (%cg-gpu-tokenize-expr s)
  (let ((len (string-length s)))
    (let loop ((i 0) (acc '()))
      (if (>= i len)
          (reverse acc)
          (let ((c (string-ref s i)))
            (cond
              ((%cg-gpu-ws? c) (loop (+ i 1) acc))
              ((char=? c #\() (loop (+ i 1) (cons '(lp . "(") acc)))
              ((char=? c #\)) (loop (+ i 1) (cons '(rp . ")") acc)))
              ((char=? c #\[) (loop (+ i 1) (cons '(lb . "[") acc)))
              ((char=? c #\]) (loop (+ i 1) (cons '(rb . "]") acc)))
              ((char=? c #\,) (loop (+ i 1) (cons '(comma . ",") acc)))
              ((char=? c #\+) (loop (+ i 1) (cons '(op . +) acc)))
              ((char=? c #\-) (loop (+ i 1) (cons '(op . -) acc)))
              ((char=? c #\*) (loop (+ i 1) (cons '(op . *) acc)))
              ((char=? c #\/) (loop (+ i 1) (cons '(op . /) acc)))
              ((%cg-gpu-digit? c)
               (let nl ((j (+ i 1)) (dot? #f))
                 (cond
                   ((and (< j len) (%cg-gpu-digit? (string-ref s j)))
                    (nl (+ j 1) dot?))
                   ((and (< j len) (not dot?) (char=? (string-ref s j) #\.))
                    (nl (+ j 1) #t))
                   (else
                    (loop j (cons (cons 'num (string->number (substring s i j))) acc))))))
              ((%cg-gpu-id-start? c)
               (let il ((j (+ i 1)))
                 (if (and (< j len) (%cg-gpu-id-cont? (string-ref s j)))
                     (il (+ j 1))
                     (loop j (cons (cons 'id (string->symbol (substring s i j))) acc)))))
              (else (loop (+ i 1) acc))))))))

(define (%cg-gpu-parse-flat-index id-sym idx-exprs buf-strides)
  (let ((hit (assq id-sym buf-strides)))
    (if (not hit)
        (if (pair? idx-exprs) (car idx-exprs) 0)
        (let ((strides (cdr hit)))
          (let loop ((ss strides) (es idx-exprs) (acc 0))
            (if (or (null? ss) (null? es))
                acc
                (let* ((st (car ss))
                       (e (car es))
                       (term (if (= st 1) e (list '* e st)))
                       (next (if (and (number? acc) (= acc 0)) term (list '+ acc term))))
                  (loop (cdr ss) (cdr es) next))))))))

(define (%cg-gpu-parse-primary toks buf-strides)
  (if (null? toks)
      (cons 0 '())
      (let ((t (car toks)))
        (cond
          ((eq? (car t) 'num) (cons (cdr t) (cdr toks)))
          ((eq? (car t) 'lp)
           (let* ((r (%cg-gpu-parse-add (cdr toks) buf-strides))
                  (rem (cdr r)))
             (if (and (pair? rem) (eq? (caar rem) 'rp))
                 (cons (car r) (cdr rem))
                 r)))
          ((eq? (car t) 'id)
           (let ((id (cdr t))
                 (rest (cdr toks)))
             (cond
               ((and (pair? rest) (eq? (caar rest) 'lb))
                (let iloop ((ts (cdr rest)) (idxs '()))
                  (let* ((ir (%cg-gpu-parse-add ts buf-strides))
                         (nidxs (cons (car ir) idxs))
                         (rem (cdr ir)))
                    (cond
                      ((and (pair? rem) (eq? (caar rem) 'comma))
                       (iloop (cdr rem) nidxs))
                      ((and (pair? rem) (eq? (caar rem) 'rb))
                       (cons (list 'load id (%cg-gpu-parse-flat-index id (reverse nidxs) buf-strides))
                             (cdr rem)))
                      (else
                       (cons (list 'load id (car (reverse nidxs))) rem))))))
               ((and (pair? rest) (eq? (caar rest) 'lp))
                (let aloop ((ts (cdr rest)) (args '()))
                  (if (and (pair? ts) (eq? (caar ts) 'rp))
                      (cons (cons id (reverse args)) (cdr ts))
                      (let* ((ar (%cg-gpu-parse-add ts buf-strides))
                             (nargs (cons (car ar) args))
                             (rem (cdr ar)))
                        (cond
                          ((and (pair? rem) (eq? (caar rem) 'comma))
                           (aloop (cdr rem) nargs))
                          ((and (pair? rem) (eq? (caar rem) 'rp))
                           (cons (cons id (reverse nargs)) (cdr rem)))
                          (else (cons (cons id (reverse nargs)) rem)))))))
               (else (cons id rest)))))
          (else (cons 0 (cdr toks)))))))

(define (%cg-gpu-parse-mul toks buf-strides)
  (let loop ((r (%cg-gpu-parse-primary toks buf-strides)))
    (let ((rem (cdr r)))
      (if (and (pair? rem) (eq? (caar rem) 'op) (or (eq? (cdar rem) '*) (eq? (cdar rem) '/)))
          (let* ((op (cdar rem))
                 (r2 (%cg-gpu-parse-primary (cdr rem) buf-strides)))
            (loop (cons (list op (car r) (car r2)) (cdr r2))))
          r))))

(define (%cg-gpu-parse-add toks buf-strides)
  (let loop ((r (%cg-gpu-parse-mul toks buf-strides)))
    (let ((rem (cdr r)))
      (if (and (pair? rem) (eq? (caar rem) 'op) (or (eq? (cdar rem) '+) (eq? (cdar rem) '-)))
          (let* ((op (cdar rem))
                 (r2 (%cg-gpu-parse-mul (cdr rem) buf-strides)))
            (loop (cons (list op (car r) (car r2)) (cdr r2))))
          r))))

(define (%cg-gpu-split-ws-tokens s)
  (let ((len (string-length s)))
    (let loop ((i 0) (acc '()))
      (cond
        ((>= i len) (reverse acc))
        ((%cg-gpu-ws? (string-ref s i)) (loop (+ i 1) acc))
        ((memv (string-ref s i) '(#\: #\= #\[ #\] #\( #\) #\,))
         (loop (+ i 1) (cons (%cg-gpu-char->string (string-ref s i)) acc)))
        (else
         (let wl ((j (+ i 1)))
           (if (or (>= j len)
                   (%cg-gpu-ws? (string-ref s j))
                   (memv (string-ref s j) '(#\: #\= #\[ #\] #\( #\) #\,)))
               (loop j (cons (substring s i j) acc))
               (wl (+ j 1)))))))))

(define (%cg-gpu-find-char s ch)
  (let ((len (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i len) #f)
        ((char=? (string-ref s i) ch) i)
        (else (loop (+ i 1)))))))

(define (%cg-gpu-parse-shape-toks toks)
  (let loop ((ts toks) (acc '()))
    (cond
      ((or (null? ts) (string=? (car ts) "]")) (reverse acc))
      ((string=? (car ts) ",") (loop (cdr ts) acc))
      (else
       (let ((n (string->number (car ts))))
         (loop (cdr ts) (cons (if (and n (integer? n) (exact? n)) n -1) acc)))))))

(define (cogen-gpu-parse-tensor-dsl src-text gfile ifile)
  (let ((lines (%cg-gpu-split-lines src-text))
        (kname-box (cons 'tensor_kernel '()))
        (wg-box (cons 64 '()))
        (params-box (cons '() '()))
        (strides-box (cons '() '()))
        (kind-box (cons 'map '()))
        (out-name-box (cons 'y '()))
        (combine-box (cons '+ '()))
        (elem-count-box (cons 1 '()))
        (body-box (cons 0 '()))
        (body-line-box (cons 1 '()))
        (err-box (cons #f '())))
    (for-each
     (lambda (lp)
       (if (not (car err-box))
           (let* ((lno (car lp))
                  (raw (%cg-gpu-trim (cdr lp))))
             (if (and (> (string-length raw) 0)
                      (not (char=? (string-ref raw 0) #\#)))
                 (let ((toks (%cg-gpu-split-ws-tokens raw)))
                   (cond
                     ((string=? (car toks) "kernel")
                      (set-car! kname-box (string->symbol (cadr toks)))
                      (let wl ((ts (cddr toks)))
                        (if (and (pair? ts) (pair? (cdr ts)))
                            (if (string=? (car ts) "workgroup")
                                (let ((w (string->number (cadr ts))))
                                  (if (and w (integer? w) (exact? w))
                                      (set-car! wg-box w)))
                                (wl (cdr ts))))))
                     ((string=? (car toks) "const")
                      (let* ((nm (string->symbol (list-ref toks 1)))
                             (dt (string->symbol (list-ref toks 3)))
                             (vl (string->number (list-ref toks 5))))
                        (set-car! params-box (cons (list 'const nm dt vl) (car params-box)))))
                     ((string=? (car toks) "param")
                      (let* ((nm (string->symbol (list-ref toks 1)))
                             (dt (string->symbol (list-ref toks 3))))
                        (set-car! params-box (cons (list 'scalar nm dt) (car params-box)))))
                     ((member (car toks) '("in" "out" "inout"))
                      (let* ((dir (car toks))
                             (space (if (string=? dir "in") 'const-global 'global))
                             (nm (string->symbol (list-ref toks 1)))
                             (dt (string->symbol (list-ref toks 3)))
                             (shape-start (let fl ((ts (cddddr toks)))
                                            (cond
                                              ((null? ts) '())
                                              ((string=? (car ts) "[") (cdr ts))
                                              (else (fl (cdr ts))))))
                             (shape (%cg-gpu-parse-shape-toks shape-start))
                             (st (%cg-gpu-compute-strides shape))
                             (ec (%cg-gpu-compute-elems shape)))
                        (if (or (null? shape) (> (length shape) *cogen-gpu-max-dims*) (not st) (not ec))
                            (set-car! err-box
                                      (%cg-gpu-err "COGEN-GPU-LIMIT" gfile lno 1 ifile 1 1
                                                   "invalid tensor shape or exceeds 8 dims / 16M elements (CWE-400/CWE-190)"))
                            (begin
                              (if (member dir '("out" "inout"))
                                  (begin
                                    (set-car! out-name-box nm)
                                    (if (eq? (car kind-box) 'map)
                                        (set-car! elem-count-box ec))))
                              (set-car! strides-box (cons (cons nm st) (car strides-box)))
                              (set-car! params-box (cons (list 'buffer nm space dt shape) (car params-box)))))))
                     ((string=? (car toks) "map")
                      (set-car! kind-box 'map)
                      (set-car! body-line-box lno)
                      (let* ((eq-pos (%cg-gpu-find-char raw #\=))
                             (rhs (if eq-pos (%cg-gpu-trim (substring raw (+ eq-pos 1) (string-length raw))) "0"))
                             (col-pos (%cg-gpu-find-char raw #\:))
                             (lhs (if (and col-pos eq-pos (> eq-pos col-pos))
                                      (%cg-gpu-trim (substring raw (+ col-pos 1) eq-pos))
                                      ""))
                             (lhs-toks (%cg-gpu-split-ws-tokens lhs)))
                        (if (pair? lhs-toks)
                            (set-car! out-name-box (string->symbol (car lhs-toks))))
                        (let ((r (%cg-gpu-parse-add (%cg-gpu-tokenize-expr rhs) (car strides-box))))
                          (set-car! body-box (car r)))))
                     ((string=? (car toks) "reduce")
                      (set-car! kind-box 'reduce)
                      (set-car! body-line-box lno)
                      (set-car! combine-box (string->symbol (cadr toks)))
                      (set-car! out-name-box (string->symbol (caddr toks)))
                      (let* ((eq-pos (%cg-gpu-find-char raw #\=))
                             (rhs-full (if eq-pos (%cg-gpu-trim (substring raw (+ eq-pos 1) (string-length raw))) "0"))
                             (over-pos (let fl ((i 0) (n (string-length rhs-full)))
                                         (cond
                                           ((> (+ i 6) n) #f)
                                           ((string=? (substring rhs-full i (+ i 6)) " over ") i)
                                           (else (fl (+ i 1) n)))))
                             (rhs (if over-pos (substring rhs-full 0 over-pos) rhs-full))
                             (r (%cg-gpu-parse-add (%cg-gpu-tokenize-expr rhs) (car strides-box))))
                        (set-car! body-box (car r))
                        (let rl ((ts toks))
                          (if (and (pair? ts) (string=? (car ts) "in") (pair? (cdr ts)))
                              (let* ((rng (cadr ts))
                                     (len (string-length rng))
                                     (dpos (let dl ((i 0))
                                             (cond
                                               ((> (+ i 2) len) #f)
                                               ((string=? (substring rng i (+ i 2)) "..") i)
                                               (else (dl (+ i 1)))))))
                                (if dpos
                                    (let ((hi (string->number (substring rng (+ dpos 2) len))))
                                      (if (and hi (integer? hi) (exact? hi))
                                          (set-car! elem-count-box hi)))))
                              (if (pair? ts) (rl (cdr ts)))))))
                     (else #f)))))))
     lines)
    (if (car err-box)
        (car err-box)
        (list 'ok
              (list (cons 'kernel-name (car kname-box))
                    (cons 'workgroup-size (car wg-box))
                    (cons 'params (reverse (car params-box)))
                    (cons 'kind (car kind-box))
                    (cons 'out-name (car out-name-box))
                    (cons 'combine-op (car combine-box))
                    (cons 'elem-count (car elem-count-box))
                    (cons 'body-expr (car body-box))
                    (cons 'guest-file gfile)
                    (cons 'guest-line (car body-line-box))
                    (cons 'guest-col 1)
                    (cons 'interp-file ifile)
                    (cons 'interp-line 1)
                    (cons 'interp-col 1))))))

(define (%cg-gpu-emit-diag! diag-format res)
  (let ((ep (current-error-port)))
    (if (or (eq? diag-format 'sexpr) (eq? diag-format 'sexpr-pretty))
        (display (caddr res) ep)
        (display (cadddr res) ep))))

(define (cogen-gpu-driver-emit! interp-path grammar-path input-path out-dir targets-csv diag-format)
  (if (not (and input-path out-dir))
      (begin
        (display (%cg-gpu-err-msg "COGEN-GPU-LIMIT" "proteus-cogen --emit-gpu requires --input and -o <dir>\n")
                 (current-error-port))
        #f)
      (begin
        (if interp-path (cogen-validate-path interp-path))
        (if grammar-path (cogen-validate-path grammar-path))
        (cogen-validate-path input-path)
        (cogen-validate-output-path out-dir)
        (let ((t-res (cogen-gpu-parse-targets-csv targets-csv)))
          (if (eq? (car t-res) 'err)
              (let ((e (%cg-gpu-err (cadr t-res) input-path 1 1 (or interp-path "<interp>") 1 1 (caddr t-res))))
                (%cg-gpu-emit-diag! diag-format e)
                #f)
              (let* ((targets (cadr t-res))
                     (src (cogen-read-file-as-string input-path))
                     (p-res (cogen-gpu-parse-tensor-dsl src input-path (or interp-path "<interp>"))))
                (if (eq? (car p-res) 'err)
                    (begin (%cg-gpu-emit-diag! diag-format p-res) #f)
                    (let ((s-res (cogen-specialize-heterogeneous-gpu (cadr p-res) targets)))
                      (if (eq? (car s-res) 'err)
                          (begin (%cg-gpu-emit-diag! diag-format s-res) #f)
                          (let* ((arts (cadr s-res))
                                 (lt (%cg-gpu-field-get arts 'layout '()))
                                 (kname (%gpu-c-ident (%cg-gpu-field-get lt 'kernel-name 'kernel)))
                                 (mk-rc (sys-mkdir out-dir 493)))
                            (if (and (< mk-rc 0) (not (= mk-rc -17)))
                                (begin
                                  (display (string-append "proteus-cogen: error: cannot create output dir: " out-dir "\n")
                                           (current-error-port))
                                  #f)
                                (begin
                                  (cogen-write-string-to-file
                                   (string-append out-dir "/" kname "_kernel.scm")
                                   (string-append (%cg-gpu-fmt-datum (%cg-gpu-field-get arts 'kernel-form '())) "\n"))
                                  (if (assq 'host-c arts)
                                      (cogen-write-string-to-file
                                       (string-append out-dir "/" kname "_host_abi.h")
                                       (cdr (assq 'host-c arts))))
                                  (if (assq 'host-scm arts)
                                      (cogen-write-string-to-file
                                       (string-append out-dir "/" kname "_host.scm")
                                       (cdr (assq 'host-scm arts))))
                                  (if (assq 'ptx arts)
                                      (cogen-write-string-to-file
                                       (string-append out-dir "/" kname ".ptx")
                                       (cdr (assq 'ptx arts))))
                                  (if (assq 'wgsl arts)
                                      (cogen-write-string-to-file
                                       (string-append out-dir "/" kname ".wgsl")
                                       (cdr (assq 'wgsl arts))))
                                  (if (assq 'cuda arts)
                                      (cogen-write-string-to-file
                                       (string-append out-dir "/" kname ".cu")
                                       (cdr (assq 'cuda arts))))
                                  (cogen-display-stderr
                                   (string-append "[OK] Heterogeneous CPU+GPU artifacts emitted: " out-dir " (" kname ")\n"))
                                  #t))))))))))))

(define (%cg-gpu-err-msg code msg)
  (string-append "proteus: error [" code "]: " msg))
