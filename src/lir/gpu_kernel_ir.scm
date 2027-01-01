;;; =======================================================================
;;; Proteus Data-Parallel GPU Kernel Dialect (L_gpu_kernel)
;;; Path: src/lir/gpu_kernel_ir.scm
;;; Conforms to DSN-33-13, DSN-37 & Issue #1335
;;;
;;; Defines the pure, non-escaping, non-allocating GPU kernel dialect
;;; L_gpu_kernel with explicit address spaces (global / shared / local),
;;; workgroup/thread intrinsics, Fail-Closed static verifier (GPU-KERNEL-001),
;;; and a pure-Scheme CPU reference simulator for hardware-free CI oracles.
;;;
;;; Self-hosting constraints:
;;;   - Zero local or top-level set! (boxed cons + set-car!)
;;;   - Binary + and * only (2 arguments)
;;;   - No first-class car/cdr, no dotted variadics, zero Gauche dependencies
;;; =======================================================================

(define *gpu-scalar-types* '(i32 u32 i64 f32 f64))
(define *gpu-addr-spaces* '(global shared local const-global))

(define *gpu-forbidden-ops*
  '(cons list vector make-vector make-string make-bytevector
    lambda call/cc call-with-current-continuation %raw-call/cc
    dynamic-wind with-exception-handler %with-handler
    raise %raise %inline-asm top-asm %syscall define-foreign
    set! set-car! set-cdr! vector-set! string-set!
    %global-set! %closure-set! %atomic-cas!
    %make-closure %make-closure-env
    addrspace-cast))

(define (%gpu-valid-ident-str? s)
  (and (string? s)
       (let ((len (string-length s)))
         (and (> len 0)
              (<= len 64)
              (let ((c0 (string-ref s 0)))
                (and (or (and (char>=? c0 #\a) (char<=? c0 #\z))
                         (and (char>=? c0 #\A) (char<=? c0 #\Z))
                         (char=? c0 #\_))
                     (let loop ((i 1))
                       (if (>= i len)
                           #t
                           (let ((c (string-ref s i)))
                             (if (or (and (char>=? c #\a) (char<=? c #\z))
                                     (and (char>=? c #\A) (char<=? c #\Z))
                                     (and (char>=? c #\0) (char<=? c #\9))
                                     (char=? c #\_)
                                     (char=? c #\-))
                                 (loop (+ i 1))
                                 #f))))))))))

(define (%gpu-valid-ident? x)
  (cond
    ((symbol? x) (%gpu-valid-ident-str? (symbol->string x)))
    ((string? x) (%gpu-valid-ident-str? x))
    (else #f)))

(define (%gpu-c-ident x)
  (let* ((raw (if (symbol? x) (symbol->string x) x))
         (len (string-length raw))
         (out (make-string len)))
    (let loop ((i 0))
      (if (>= i len)
          out
          (let ((c (string-ref raw i)))
            (string-set! out i (if (char=? c #\-) #\_ c))
            (loop (+ i 1)))))))

(define (%gpu-ptr-type? t)
  (and (pair? t) (eq? (car t) 'ptr)
       (pair? (cdr t)) (memq (cadr t) *gpu-addr-spaces*)
       (pair? (cddr t)) (memq (caddr t) *gpu-scalar-types*)
       (null? (cdddr t))))

(define (%gpu-valid-type? t)
  (or (memq t *gpu-scalar-types*)
      (%gpu-ptr-type? t)))

(define (extract-gpu-kernel-forms forms)
  (let loop ((fs forms) (acc '()))
    (if (null? fs)
        (reverse acc)
        (let ((f (car fs)))
          (cond
            ((and (pair? f) (eq? (car f) 'begin))
             (loop (append (cdr f) (cdr fs)) acc))
            ((and (pair? f) (eq? (car f) 'define-gpu-kernel))
             (loop (cdr fs) (cons f acc)))
            (else
             (loop (cdr fs) acc)))))))

(define (%gpu-parse-kernel kform)
  ;; (define-gpu-kernel (name (p ty) ...) (workgroup-size wx wy wz) [(shared (s (array ty len)) ...)] body...)
  (if (not (and (pair? kform) (eq? (car kform) 'define-gpu-kernel)
                (pair? (cdr kform)) (pair? (cadr kform))
                (pair? (cddr kform))))
      (list 'err "proteus: error [GPU-KERNEL-001]: malformed define-gpu-kernel form")
      (let* ((sig (cadr kform))
             (name (car sig))
             (params (cdr sig))
             (rest (cddr kform))
             (wg (car rest))
             (after-wg (cdr rest))
             (has-shared? (and (pair? after-wg) (pair? (car after-wg)) (eq? (caar after-wg) 'shared)))
             (shared-decls (if has-shared? (cdar after-wg) '()))
             (body (if has-shared? (cdr after-wg) after-wg)))
        (list 'ok name params wg shared-decls body))))

(define (%gpu-set-err! err-box msg)
  (if (not (car err-box))
      (set-car! err-box msg)))

(define (%gpu-check-expr expr kname ptr-spaces err-box depth)
  (cond
    ((car err-box) #f)
    ((<= depth 0)
     (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: expression nesting depth exceeded (CWE-400)"))
    ((pair? expr)
     (let ((hd (car expr)))
       (cond
         ((and (symbol? hd) (memq hd *gpu-forbidden-ops*))
          (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: forbidden non-pure/address-space op '"
                                               (symbol->string hd) "' in kernel '" (symbol->string kname) "'")))
         ((and (symbol? hd) (eq? hd kname))
          (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: recursion forbidden in GPU kernel '"
                                               (symbol->string kname) "'")))
         ((and (eq? hd 'store) (pair? (cdr expr)))
          (let* ((target (cadr expr))
                 (hit (and (symbol? target) (assq target ptr-spaces))))
            (cond
              ((not hit)
               (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: store target is not a declared buffer pointer in '"
                                                     (symbol->string kname) "'")))
              ((eq? (cdr hit) 'const-global)
               (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: cannot store into read-only const-global buffer '"
                                                     (symbol->string target) "'")))
              (else
               (for-each (lambda (sub) (%gpu-check-expr sub kname ptr-spaces err-box (- depth 1))) (cddr expr))))))
         ((and (eq? hd 'load) (pair? (cdr expr)))
          (let* ((target (cadr expr))
                 (hit (and (symbol? target) (assq target ptr-spaces))))
            (if (not hit)
                (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: load target is not a declared buffer pointer in '"
                                                      (symbol->string kname) "'"))
                (for-each (lambda (sub) (%gpu-check-expr sub kname ptr-spaces err-box (- depth 1))) (cddr expr)))))
         (else
          (let loop ((xs expr))
            (if (pair? xs)
                (begin
                  (%gpu-check-expr (car xs) kname ptr-spaces err-box (- depth 1))
                  (loop (cdr xs)))))))))
    (else #t)))

(define (verify-gpu-kernel-ir kform)
  (let ((parsed (%gpu-parse-kernel kform)))
    (if (eq? (car parsed) 'err)
        parsed
        (let* ((kname (list-ref parsed 1))
               (params (list-ref parsed 2))
               (wg (list-ref parsed 3))
               (shared-decls (list-ref parsed 4))
               (body (list-ref parsed 5))
               (err-box (cons #f '())))
          (cond
            ((not (%gpu-valid-ident? kname))
             (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: invalid kernel identifier (CWE-20/CWE-94)"))
            ((not (and (list? wg) (= (length wg) 4) (eq? (car wg) 'workgroup-size)
                       (integer? (cadr wg)) (integer? (caddr wg)) (integer? (cadddr wg))))
             (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: malformed (workgroup-size wx wy wz) declaration"))
            (else
             (let ((wx (cadr wg)) (wy (caddr wg)) (wz (cadddr wg)))
               (if (or (< wx 1) (> wx 1024) (< wy 1) (> wy 1024) (< wz 1) (> wz 1024)
                       (> (* (* wx wy) wz) 1024))
                   (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: workgroup-size out of bounds 1..1024 (CWE-20)")))))
          (let ((seen-names (cons '() '()))
                (ptr-spaces (cons '() '())))
            (for-each
             (lambda (p)
               (if (not (car err-box))
                   (cond
                     ((not (and (list? p) (= (length p) 2) (%gpu-valid-ident? (car p)) (%gpu-valid-type? (cadr p))))
                      (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: invalid kernel parameter declaration (CWE-20)"))
                     ((memq (car p) (car seen-names))
                      (%gpu-set-err! err-box (string-append "proteus: error [GPU-KERNEL-001]: duplicate/aliased parameter '"
                                                            (symbol->string (car p)) "'")))
                     (else
                      (set-car! seen-names (cons (car p) (car seen-names)))
                      (if (%gpu-ptr-type? (cadr p))
                          (set-car! ptr-spaces (cons (cons (car p) (cadadr p)) (car ptr-spaces))))))))
             params)
            (for-each
             (lambda (sd)
               (if (not (car err-box))
                   (if (not (and (list? sd) (= (length sd) 2) (%gpu-valid-ident? (car sd))
                                 (list? (cadr sd)) (= (length (cadr sd)) 3)
                                 (eq? (caadr sd) 'array)
                                 (memq (car (cdadr sd)) *gpu-scalar-types*)
                                 (integer? (cadr (cdadr sd)))
                                 (>= (cadr (cdadr sd)) 1)
                                 (<= (cadr (cdadr sd)) 16384)))
                       (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: invalid shared memory declaration (CWE-20/CWE-400)")
                       (set-car! ptr-spaces (cons (cons (car sd) 'shared) (car ptr-spaces))))))
             shared-decls)
            (if (not (pair? body))
                (%gpu-set-err! err-box "proteus: error [GPU-KERNEL-001]: empty kernel body"))
            (for-each (lambda (st) (%gpu-check-expr st kname (car ptr-spaces) err-box 256)) body))
          (if (car err-box)
              (list 'err (car err-box))
              (list 'ok))))))

;;; -----------------------------------------------------------------------
;;; CPU Reference Simulator (1D/2D workgroup grid + barrier-workgroup)
;;; -----------------------------------------------------------------------

(define (%gpu-sim-eval expr env bufs)
  (cond
    ((number? expr) expr)
    ((boolean? expr) expr)
    ((symbol? expr)
     (let ((h (assq expr env)))
       (if h (cdr h) 0)))
    ((not (pair? expr)) 0)
    (else
     (let ((op (car expr))
           (args (cdr expr)))
       (cond
         ((eq? op 'global-id-x) (cdr (assq '%gid-x env)))
         ((eq? op 'global-id-y) (cdr (assq '%gid-y env)))
         ((eq? op 'global-id-z) (cdr (assq '%gid-z env)))
         ((eq? op 'thread-id-x) (cdr (assq '%lid-x env)))
         ((eq? op 'thread-id-y) (cdr (assq '%lid-y env)))
         ((eq? op 'thread-id-z) (cdr (assq '%lid-z env)))
         ((eq? op 'block-id-x) (cdr (assq '%wid-x env)))
         ((eq? op 'block-id-y) (cdr (assq '%wid-y env)))
         ((eq? op 'block-id-z) (cdr (assq '%wid-z env)))
         ((eq? op 'block-dim-x) (cdr (assq '%wdim-x env)))
         ((eq? op 'block-dim-y) (cdr (assq '%wdim-y env)))
         ((eq? op 'block-dim-z) (cdr (assq '%wdim-z env)))
         ((eq? op 'load)
          (let* ((vec (cdr (assq (car args) bufs)))
                 (idx (%gpu-sim-eval (cadr args) env bufs)))
            (if (and (>= idx 0) (< idx (vector-length vec)))
                (vector-ref vec idx)
                0)))
         ((eq? op 'store)
          (let* ((vec (cdr (assq (car args) bufs)))
                 (idx (%gpu-sim-eval (cadr args) env bufs))
                 (val (%gpu-sim-eval (caddr args) env bufs)))
            (if (and (>= idx 0) (< idx (vector-length vec)))
                (vector-set! vec idx val))
            0))
         ((eq? op 'barrier-workgroup) 0)
         ((eq? op '+) (+ (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '-) (if (null? (cdr args))
                          (- (%gpu-sim-eval (car args) env bufs))
                          (- (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs))))
         ((eq? op '*) (* (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '/) (let ((d (%gpu-sim-eval (cadr args) env bufs)))
                        (if (= d 0) 0 (/ (%gpu-sim-eval (car args) env bufs) d))))
         ((eq? op '<) (< (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '<=) (<= (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '>) (> (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '>=) (>= (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op '=) (= (%gpu-sim-eval (car args) env bufs) (%gpu-sim-eval (cadr args) env bufs)))
         ((eq? op 'if)
          (if (%gpu-sim-eval (car args) env bufs)
              (%gpu-sim-eval (cadr args) env bufs)
              (if (pair? (cddr args))
                  (%gpu-sim-eval (caddr args) env bufs)
                  0)))
         ((eq? op 'begin)
          (let loop ((xs args) (last 0))
            (if (null? xs) last (loop (cdr xs) (%gpu-sim-eval (car xs) env bufs)))))
         ((eq? op 'let)
          (let* ((binds (car args))
                 (sub-env (let bloop ((bs binds) (e env))
                            (if (null? bs)
                                e
                                (let ((b (car bs)))
                                  (bloop (cdr bs) (cons (cons (car b) (%gpu-sim-eval (cadr b) env bufs)) e)))))))
            (let sloop ((ss (cdr args)) (last 0))
              (if (null? ss) last (sloop (cdr ss) (%gpu-sim-eval (car ss) sub-env bufs))))))
         (else 0))))))

(define (%gpu-split-phases stmts)
  (let loop ((xs stmts) (cur '()) (phases '()))
    (if (null? xs)
        (reverse (cons (reverse cur) phases))
        (let ((s (car xs)))
          (if (and (pair? s) (eq? (car s) 'barrier-workgroup))
              (loop (cdr xs) '() (cons (reverse cur) phases))
              (loop (cdr xs) (cons s cur) phases))))))

(define (gpu-kernel-simulate kform grid-x grid-y bindings)
  ;; bindings: alist of (param-sym . vector-or-number)
  (let ((vr (verify-gpu-kernel-ir kform)))
    (if (eq? (car vr) 'err)
        vr
        (let* ((parsed (%gpu-parse-kernel kform))
               (params (list-ref parsed 2))
               (wg (list-ref parsed 3))
               (wx (cadr wg))
               (wy (caddr wg))
               (shared-decls (list-ref parsed 4))
               (body (list-ref parsed 5))
               (base-env (let loop ((ps params) (e '()))
                           (if (null? ps)
                               e
                               (let* ((p (car ps))
                                      (hit (assq (car p) bindings)))
                                 (if (and hit (not (vector? (cdr hit))))
                                     (loop (cdr ps) (cons (cons (car p) (cdr hit)) e))
                                     (loop (cdr ps) e))))))
               (global-bufs (let loop ((ps params) (b '()))
                              (if (null? ps)
                                  b
                                  (let* ((p (car ps))
                                         (hit (assq (car p) bindings)))
                                    (if (and hit (vector? (cdr hit)))
                                        (loop (cdr ps) (cons hit b))
                                        (loop (cdr ps) b)))))))
          (let by-loop ((by 0))
            (if (< by grid-y)
                (begin
                  (let bx-loop ((bx 0))
                    (if (< bx grid-x)
                        (let* ((shared-bufs
                                (map (lambda (sd)
                                       (cons (car sd) (make-vector (cadr (cdadr sd)) 0)))
                                     shared-decls))
                               (all-bufs (append shared-bufs global-bufs))
                               (exec-body (if (and (= (length body) 1) (pair? (car body)) (eq? (caar body) 'let))
                                              (let* ((lt (car body))
                                                     (lbinds (cadr lt))
                                                     (lstmt (cddr lt))
                                                     (phases (%gpu-split-phases lstmt)))
                                                (for-each
                                                 (lambda (phase)
                                                   (let ty-loop ((ty 0))
                                                     (if (< ty wy)
                                                         (begin
                                                           (let tx-loop ((tx 0))
                                                             (if (< tx wx)
                                                                 (let* ((tenv (append
                                                                               (list (cons '%lid-x tx) (cons '%lid-y ty) (cons '%lid-z 0)
                                                                                     (cons '%wid-x bx) (cons '%wid-y by) (cons '%wid-z 0)
                                                                                     (cons '%wdim-x wx) (cons '%wdim-y wy) (cons '%wdim-z 1)
                                                                                     (cons '%gid-x (+ (* bx wx) tx))
                                                                                     (cons '%gid-y (+ (* by wy) ty))
                                                                                     (cons '%gid-z 0))
                                                                               base-env)))
                                                                   (%gpu-sim-eval (cons 'let (cons lbinds phase)) tenv all-bufs)
                                                                   (tx-loop (+ tx 1)))))
                                                           (ty-loop (+ ty 1))))))
                                                 phases))
                                              (let ((phases (%gpu-split-phases body)))
                                                (for-each
                                                 (lambda (phase)
                                                   (let ty-loop ((ty 0))
                                                     (if (< ty wy)
                                                         (begin
                                                           (let tx-loop ((tx 0))
                                                             (if (< tx wx)
                                                                 (let* ((tenv (append
                                                                               (list (cons '%lid-x tx) (cons '%lid-y ty) (cons '%lid-z 0)
                                                                                     (cons '%wid-x bx) (cons '%wid-y by) (cons '%wid-z 0)
                                                                                     (cons '%wdim-x wx) (cons '%wdim-y wy) (cons '%wdim-z 1)
                                                                                     (cons '%gid-x (+ (* bx wx) tx))
                                                                                     (cons '%gid-y (+ (* by wy) ty))
                                                                                     (cons '%gid-z 0))
                                                                               base-env)))
                                                                   (%gpu-sim-eval (cons 'begin phase) tenv all-bufs)
                                                                   (tx-loop (+ tx 1)))))
                                                           (ty-loop (+ ty 1))))))
                                                 phases)))))
                          (bx-loop (+ bx 1)))))
                  (by-loop (+ by 1)))))
          (list 'ok global-bufs)))))
