;;; =======================================================================
;;; Proteus Fast Bytecode VM: AOT-Compiled Bytecode Virtual Machine
;;; Conforms to DSN-33-43 §9.3, Phase I5-2 & Issue #1014
;;; Pure Proteus R7RS Scheme (Zero Gauche Dependencies, Zero Local set!)
;;; =======================================================================

;; -----------------------------------------------------------------------
;; Security Limits & Closure Representation (CWE-400 / CWE-829)
;; -----------------------------------------------------------------------
(define *vm-default-fuel* 50000000)
(define *vm-max-call-depth* 4096)
(define *vm-max-stack-size* 16384)
(define *vm-hard-max-stack-size* 1048576)
(define *vm-hard-max-call-depth* 262144)
(define *vm-max-stack-size-box* (cons *vm-max-stack-size* '()))
(define *vm-max-call-depth-box* (cons *vm-max-call-depth* '()))

(define (vm-get-max-stack-size)
  (car *vm-max-stack-size-box*))

(define (vm-get-max-call-depth)
  (car *vm-max-call-depth-box*))

(define (vm-set-max-stack-size! n)
  (if (not (and (integer? n) (exact? n) (>= n 512) (<= n *vm-hard-max-stack-size*)))
      (error "proteus-vm: invalid max-stack-size (expected 512..1048576)" n)
      (begin
        (set-car! *vm-max-stack-size-box* n)
        (set-car! *vm-max-call-depth-box*
                  (min *vm-hard-max-call-depth*
                       (max *vm-max-call-depth* (quotient n 4))))
        n)))

(define *vm-frame-stride* 5)

;; Tiered JIT promotion hooks (#1031 / #1088 3-tier)
(define *vm-tier1-promoter* (cons #f '()))
(define *vm-tier1-threshold* (cons 32 '()))
(define *vm-tier1-promotions* (cons 0 '()))
(define *vm-tier1-dispatches* (cons 0 '()))
(define *vm-tier2-promoter* (cons #f '()))
(define *vm-tier2-threshold* (cons 512 '()))
(define *vm-tier2-promotions* (cons 0 '()))
(define *vm-tier2-dispatches* (cons 0 '()))
(define *vm-tier1-track-stats* (cons #f '()))
(define *vm-tier1-transitive-protos* (cons '() '()))
(define *vm-tier1-fallback-sentinel* (cons '%tier1-fallback '()))
(define *vm-tier1-allow-small* (cons #f '()))
(define *vm-t1-cb-args* (make-vector 8 #f))
(define *vm-tier1-upcall-glob-env* (cons #f '()))
(define *vm-tier1-upcall-fuel-box* (cons (cons #f '()) '()))
(define *vm-tier1-upcall-has-fuel?* (cons #f '()))
(define *vm-tier1-upcall-depth* (cons 0 '()))
(define *vm-tier1-upcalls* (cons 0 '()))
(define *vm-osr-promoter* (cons #f '()))
(define *vm-osr-threshold* (cons 256 '()))
(define *vm-osr-promotions* (cons 0 '()))
(define *vm-osr-dispatches* (cons 0 '()))
(define *vm-tier1-reject-count* 19)
(define *vm-tier1-reject-names*
  (vector 'meta-missing
          'invalid-session
          'cache-full
          'arg-buf-oom
          'arity
          'too-small
          'node-limit
          'fn-limit
          'gvar-limit
          'gvar-unbound
          'callee-meta-missing
          'callee-unbound
          'callee-captured
          'callee-unsafe-extern
          'callee-non-proc
          'compile-error
          'slab-abi-missing
          'no-promoter
          'invalidated))
(define *vm-tier1-reject-counts* (make-vector 19 0))

(define (vm-tier1-record-reject! idx)
  (if (car *vm-tier1-track-stats*)
      (vector-set! *vm-tier1-reject-counts* idx
                   (+ (vector-ref *vm-tier1-reject-counts* idx) 1))))

(define (vm-tier1-reject-names) *vm-tier1-reject-names*)
(define (vm-tier1-reject-counts) *vm-tier1-reject-counts*)

(define (vm-tier1-reset-stats!)
  (set-car! *vm-tier1-promotions* 0)
  (set-car! *vm-tier1-dispatches* 0)
  (set-car! *vm-tier2-promotions* 0)
  (set-car! *vm-tier2-dispatches* 0)
  (set-car! *vm-tier1-upcalls* 0)
  (set-car! *vm-tier1-upcall-depth* 0)
  (set-car! *vm-osr-promotions* 0)
  (set-car! *vm-osr-dispatches* 0)
  (set-car! *vm-tier1-transitive-protos* '())
  (let loop ((i 0))
    (if (< i *vm-tier1-reject-count*)
        (begin
          (vector-set! *vm-tier1-reject-counts* i 0)
          (loop (+ i 1))))))

(define (vm-tier1-register-transitive-proto! proto)
  (set-car! *vm-tier1-transitive-protos*
            (cons proto (car *vm-tier1-transitive-protos*))))

(define (%vm-tier1-invalidate-transitive!)
  (let loop ((ps (car *vm-tier1-transitive-protos*)))
    (if (pair? ps)
        (let ((p (car ps)))
          (if (and (pair? p) (eq? (car p) '%osr-desc))
              (let ((d (cdr p)))
                (if (not (eq? (vector-ref d 8) 'osr-disabled))
                    (vm-tier1-record-reject! 18))
                (vector-set! d 8 'osr-disabled))
              (begin
                (if (not (eq? (vm-proto-tier1-entry p) 'tier1-disabled))
                    (vm-tier1-record-reject! 18))
                (vm-proto-set-tier1-entry! p 'tier1-disabled)
                (vm-proto-set-tier-level! p 0)
                (vm-proto-set-tier1-dispatches! p 0)))
          (loop (cdr ps)))))
  (set-car! *vm-tier1-transitive-protos* '()))

(define (%vm-tier1-store-args! arg-buf stack arg-base argc)
  (if (or (< argc 0) (> argc 8))
      (error "proteus-vm: tier1 argc out of bounds (CWE-787)" argc))
  (let copy ((i 0))
    (if (< i argc)
        (begin
          (%raw-store! arg-buf (* i 8) (vector-ref stack (+ arg-base i)))
          (copy (+ i 1))))))

(define (%vm-tier1-store-caps! arg-buf argc cap-locs-vec c-env)
  (let ((nc (vector-length cap-locs-vec)))
    (if (> (+ argc nc) 8)
        (error "proteus-vm: tier1 cap args out of bounds (CWE-787)" (+ argc nc)))
    (let copy ((i 0))
      (if (< i nc)
          (let* ((loc (vector-ref cap-locs-vec i))
                 (d (car loc))
                 (s (cdr loc))
                 (val (if (= d 0)
                          (vector-ref (car c-env) s)
                          (%vm-env-walk-ref c-env d s))))
            (%raw-store! arg-buf (* (+ argc i) 8) val)
            (copy (+ i 1)))))))

(define (%vm-tier1-finish-r12! slab-r12-ptr host-gc? hcur-addr hend-addr)
  (let* ((nr12 (%raw-load slab-r12-ptr 0))
         (nr12-addr (%to-fixnum nr12)))
    (if host-gc?
        (if (not (= nr12-addr 0))
            (let ((rem (bitwise-and nr12-addr 7)))
              (%set-heap-ptr! (if (= rem 0) nr12 (%ptr-add nr12 (- 8 rem))))))
        (if (and (>= nr12-addr hcur-addr) (<= nr12-addr hend-addr))
            (let ((rem (bitwise-and nr12-addr 7)))
              (%set-heap-ptr! (if (= rem 0) nr12 (%ptr-add nr12 (- 8 rem)))))))))

(define (%vm-tier1-call-alloc-vec t1-vec stack arg-base argc c-env)
  (let* ((slab-hlim (vector-ref t1-vec 3))
         (host-gc? (eq? slab-hlim 'host-gc))
         (hcur (%get-heap-ptr))
         (hend (if host-gc? #f (%raw-load (vector-ref t1-vec 1) 0)))
         (hcur-addr (%to-fixnum hcur))
         (hend-addr (if host-gc? 0 (%to-fixnum hend))))
    (if (and (not host-gc?) (< (- hend-addr hcur-addr) 524288))
        *vm-tier1-fallback-sentinel*
        (begin
          (if (not host-gc?)
              (%raw-store! slab-hlim 0 hend))
          (let ((arg-buf (vector-ref t1-vec 2)))
            (cond
              ((= argc 0) #f)
              ((= argc 1) (%raw-store! arg-buf 0 (vector-ref stack arg-base)))
              ((= argc 2)
               (%raw-store! arg-buf 0 (vector-ref stack arg-base))
               (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1))))
              ((= argc 3)
               (%raw-store! arg-buf 0 (vector-ref stack arg-base))
               (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1)))
               (%raw-store! arg-buf 16 (vector-ref stack (+ arg-base 2))))
              (else
               (%vm-tier1-store-args! arg-buf stack arg-base argc)))
            (if (= (vector-length t1-vec) 6)
                (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-vec 5) c-env)))
          (let ((res (%jit-call-raw1 (vector-ref t1-vec 0) hcur)))
            (%vm-tier1-finish-r12! (vector-ref t1-vec 4) host-gc? hcur-addr hend-addr)
            res)))))

(define (%vm-tier1-call-alloc-vec-direct t1-vec argc a0 a1 a2 c-env)
  (let* ((slab-hlim (vector-ref t1-vec 3))
         (host-gc? (eq? slab-hlim 'host-gc))
         (hcur (%get-heap-ptr))
         (hend (if host-gc? #f (%raw-load (vector-ref t1-vec 1) 0)))
         (hcur-addr (%to-fixnum hcur))
         (hend-addr (if host-gc? 0 (%to-fixnum hend))))
    (if (and (not host-gc?) (< (- hend-addr hcur-addr) 524288))
        *vm-tier1-fallback-sentinel*
        (begin
          (if (not host-gc?)
              (%raw-store! slab-hlim 0 hend))
          (let ((arg-buf (vector-ref t1-vec 2)))
            (cond
              ((= argc 1) (%raw-store! arg-buf 0 a0))
              ((= argc 2)
               (%raw-store! arg-buf 0 a0)
               (%raw-store! arg-buf 8 a1))
              ((= argc 3)
               (%raw-store! arg-buf 0 a0)
               (%raw-store! arg-buf 8 a1)
               (%raw-store! arg-buf 16 a2)))
            (if (= (vector-length t1-vec) 6)
                (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-vec 5) c-env)))
          (let ((res (%jit-call-raw1 (vector-ref t1-vec 0) hcur)))
            (%vm-tier1-finish-r12! (vector-ref t1-vec 4) host-gc? hcur-addr hend-addr)
            res)))))

(define (%vm-tier1-call-vec t1-vec stack arg-base argc c-env)
  (if (vector-ref t1-vec 3)
      (%vm-tier1-call-alloc-vec t1-vec stack arg-base argc c-env)
      (let ((arg-buf (vector-ref t1-vec 2)))
        (%vm-tier1-store-args! arg-buf stack arg-base argc)
        (if (= (vector-length t1-vec) 6)
            (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-vec 5) c-env))
        (%jit-call-raw1 (vector-ref t1-vec 0) (vector-ref t1-vec 1)))))

(define (%vm-maybe-promote-tier2! cproto cur-entry)
  (let ((p2 (car *vm-tier2-promoter*)))
    (if (and (procedure? p2) (p2 cproto))
        (begin
          (set-car! *vm-tier2-promotions* (+ (car *vm-tier2-promotions*) 1))
          (vm-proto-tier1-entry cproto))
        (begin
          (vm-proto-set-tier-level! cproto 'tier2-disabled)
          cur-entry))))

(define (%vm-try-tier1-call closure cproto stack arg-base argc)
  (let ((entry (vm-proto-tier1-entry cproto))
        (c-env (vm-closure-env closure)))
    (cond
      ((or (vector? entry) (procedure? entry))
       (let* ((eff-entry
               (if (eq? (vm-proto-tier-level cproto) 1)
                   (let ((d (+ (vm-proto-tier1-dispatches cproto) 1))
                         (p2 (car *vm-tier2-promoter*)))
                     (vm-proto-set-tier1-dispatches! cproto d)
                     (if (and (procedure? p2)
                              (>= d (car *vm-tier2-threshold*)))
                         (%vm-maybe-promote-tier2! cproto entry)
                         entry))
                   entry))
              (v (if (vector? eff-entry)
                     (%vm-tier1-call-vec eff-entry stack arg-base argc c-env)
                     (eff-entry stack arg-base argc))))
         (if (eq? v *vm-tier1-fallback-sentinel*)
             #f
             (begin
               (if (car *vm-tier1-track-stats*)
                   (begin
                     (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                     (if (eq? (vm-proto-tier-level cproto) 2)
                         (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
               (cons '%tier1-ok v)))))
      ((eq? entry 'tier1-disabled)
       #f)
      ((not (vm-proto-tier1-meta cproto))
       (vm-tier1-record-reject! 0)
       (vm-proto-set-tier1-entry! cproto 'tier1-disabled)
       #f)
      (else
       (let* ((cnt (+ (vm-proto-call-count cproto) 1))
              (meta (vm-proto-tier1-meta cproto))
              (has-loop? (if (and (pair? meta)
                                  (pair? (cddddr meta))
                                  (pair? (cdr (cddddr meta))))
                             (cadr (cddddr meta))
                             #f))
              (base-th (car *vm-tier1-threshold*))
              (eff-th (if (and has-loop? (> base-th 256)) 256 base-th)))
         (vm-proto-set-call-count! cproto cnt)
         (if (< cnt eff-th)
             #f
             (let* ((promoter (car *vm-tier1-promoter*))
                    (promoted (if (procedure? promoter)
                                  (promoter cproto)
                                  (begin
                                    (vm-tier1-record-reject! 17)
                                    #f))))
               (if (or (vector? promoted) (procedure? promoted))
                   (begin
                     (vm-proto-set-tier1-entry! cproto promoted)
                     (set-car! *vm-tier1-promotions* (+ (car *vm-tier1-promotions*) 1))
                     (let ((v (if (vector? promoted)
                                  (%vm-tier1-call-vec promoted stack arg-base argc c-env)
                                  (promoted stack arg-base argc))))
                       (if (eq? v *vm-tier1-fallback-sentinel*)
                           #f
                           (begin
                             (if (car *vm-tier1-track-stats*)
                                 (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1)))
                             (cons '%tier1-ok v)))))
                   (begin
                     (vm-proto-set-tier1-entry! cproto 'tier1-disabled)
                     #f)))))))))

(define (%vm-t1-cb-store-and-clear! argc a0 a1 a2 clear?)
  (let ((buf *vm-t1-cb-args*))
    (if clear?
        (begin
          (if (>= argc 1) (vector-set! buf 0 #f))
          (if (>= argc 2) (vector-set! buf 1 #f))
          (if (>= argc 3) (vector-set! buf 2 #f)))
        (begin
          (if (>= argc 1) (vector-set! buf 0 a0))
          (if (>= argc 2) (vector-set! buf 1 a1))
          (if (>= argc 3) (vector-set! buf 2 a2))))))

(define (%vm-tier1-host-cb-call closure cproto argc a0 a1 a2)
  (let* ((c-env (vm-closure-env closure))
         (raw-t1 (vm-proto-tier1-entry cproto))
         (t1-entry (if (and (procedure? (car *vm-tier2-promoter*))
                            (or (vector? raw-t1) (procedure? raw-t1))
                            (eq? (vm-proto-tier-level cproto) 1))
                       (let ((d (+ (vm-proto-tier1-dispatches cproto) 1)))
                         (vm-proto-set-tier1-dispatches! cproto d)
                         (if (>= d (car *vm-tier2-threshold*))
                             (%vm-maybe-promote-tier2! cproto raw-t1)
                             raw-t1))
                       raw-t1)))
    (cond
      ((vector? t1-entry)
       (if (not (vector-ref t1-entry 3))
           (let ((arg-buf (vector-ref t1-entry 2)))
             (cond
               ((= argc 1) (%raw-store! arg-buf 0 a0))
               ((= argc 2)
                (%raw-store! arg-buf 0 a0)
                (%raw-store! arg-buf 8 a1))
               ((= argc 3)
                (%raw-store! arg-buf 0 a0)
                (%raw-store! arg-buf 8 a1)
                (%raw-store! arg-buf 16 a2)))
             (if (= (vector-length t1-entry) 6)
                 (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-entry 5) c-env))
             (if (car *vm-tier1-track-stats*)
                 (begin
                   (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                   (if (eq? (vm-proto-tier-level cproto) 2)
                       (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
             (%jit-call-raw1 (vector-ref t1-entry 0) (vector-ref t1-entry 1)))
           (let ((av (%vm-tier1-call-alloc-vec-direct t1-entry argc a0 a1 a2 c-env)))
             (if (and (car *vm-tier1-track-stats*) (not (eq? av *vm-tier1-fallback-sentinel*)))
                 (begin
                   (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                   (if (eq? (vm-proto-tier-level cproto) 2)
                       (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
             av)))
      ((procedure? t1-entry)
       (%vm-t1-cb-store-and-clear! argc a0 a1 a2 #f)
       (let ((cv (guard (ex (else
                              (%vm-t1-cb-store-and-clear! argc #f #f #f #t)
                              (raise ex)))
                   (t1-entry *vm-t1-cb-args* 0 argc))))
         (%vm-t1-cb-store-and-clear! argc #f #f #f #t)
         (if (and (car *vm-tier1-track-stats*) (not (eq? cv *vm-tier1-fallback-sentinel*)))
             (begin
               (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
               (if (eq? (vm-proto-tier-level cproto) 2)
                   (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
         cv))
      ((eq? t1-entry 'tier1-disabled)
       *vm-tier1-fallback-sentinel*)
      (else
       (%vm-t1-cb-store-and-clear! argc a0 a1 a2 #f)
       (let ((prev-small (car *vm-tier1-allow-small*)))
         (set-car! *vm-tier1-allow-small* #t)
         (let ((tr (guard (ex (else
                                (set-car! *vm-tier1-allow-small* prev-small)
                                (%vm-t1-cb-store-and-clear! argc #f #f #f #t)
                                (raise ex)))
                     (%vm-try-tier1-call closure cproto *vm-t1-cb-args* 0 argc))))
           (set-car! *vm-tier1-allow-small* prev-small)
           (%vm-t1-cb-store-and-clear! argc #f #f #f #t)
           (if tr (cdr tr) *vm-tier1-fallback-sentinel*)))))))

(define (%vm-clear-stack-range! stack lo hi)
  (let loop ((i lo))
    (if (< i hi)
        (begin
          (vector-set! stack i 0)
          (loop (+ i 1))))))

(define (%vm-grow-vector old new-len)
  (let ((nv (make-vector new-len #f))
        (olen (vector-length old)))
    (let loop ((i 0))
      (if (< i olen)
          (begin
            (vector-set! nv i (vector-ref old i))
            (loop (+ i 1)))))
    nv))

(define (%vm-fuel-exhausted! vstate)
  (set-car! (vector-ref vstate 6) 0)
  (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))

(define (%vm-consume-request-fuel!)
  (let ((rf (car *proteus-fuel-limit*)))
    (if rf
        (let ((nrf (- rf 1)))
          (if (<= nrf 0)
              (begin
                (set-car! *proteus-fuel-limit* #f)
                (%r7rs-raise (list 'fuel-exhausted-error 0)))
              (set-car! *proteus-fuel-limit* nrf))))))

(define (%vm-gref-miss! vstate ci glob-env)
  (let* ((sym (vector-ref (vector-ref vstate 1) ci))
         (cell (%r7rs-env-find-cell glob-env sym)))
    (if cell
        (begin
          (vector-set! (vector-ref vstate 2) ci cell)
          (cdr cell))
        (error "proteus-vm: unbound variable" (if (symbol? sym) (symbol->string sym) sym)))))

(define (vm-make-closure proto env)
  (let ((v (make-vector 3 #f)))
    (vector-set! v 0 '%vm-closure)
    (vector-set! v 1 proto)
    (vector-set! v 2 env)
    v))

(define (vm-closure? x)
  (and (vector? x)
       (= (vector-length x) 3)
       (eq? (vector-ref x 0) '%vm-closure)))

(define (vm-closure-proto c) (vector-ref c 1))
(define (vm-closure-env c)   (vector-ref c 2))

;; -----------------------------------------------------------------------
;; Whitelisted Host Primitive Table (aligned 1:1 with *vm-prim-names*)
;; -----------------------------------------------------------------------
(define *vm-prim-procs-box* (make-vector 1 #f))

(define (%vm-init-prim-procs!)
  (or (vector-ref *vm-prim-procs-box* 0)
      (let ((tbl
             (vector
               %eval-plus %eval-minus %eval-mul %eval-div
               %eval-num= %eval-num< %eval-num<= %eval-num> %eval-num>=
               (lambda (a b) (cons a b))
               (lambda (x) (car x))
               (lambda (x) (cdr x))
               (lambda (x) (null? x))
               (lambda (x) (pair? x))
               (lambda (x) (not x))
               (lambda (a b) (eq? a b))
               (lambda (a b) (eqv? a b))
               %eval-equal?
               (lambda (v i) (vector-ref v i))
               (lambda (v i x) (vector-set! v i x))
               (lambda (v) (vector-length v))
               (case-lambda
                 ((k) (make-vector k #f))
                 ((k fill) (make-vector k fill)))
               (lambda (s) (%utf8-string-length s))
               (lambda (s i) (%utf8-string-ref s i))
               (lambda (s i c)
                 (%utf8-invalidate-ascii-cache! s)
                 (string-set! s i c))
               (lambda (bv) (bytevector-length bv))
               (lambda (bv i) (bytevector-u8-ref bv i))
               %eval-list
               length
               %eval-append
               reverse
               (lambda (x) (number? x))
               (lambda (x) (boolean? x))
               (lambda (x) (symbol? x))
               (lambda (x) (string? x))
               (lambda (x) (vector? x))
               (lambda (x) (char? x))
               (lambda (x) (or (procedure? x) (vm-closure? x))))))
        (vector-set! *vm-prim-procs-box* 0 tbl)
        tbl)))

(define (%vm-call-host proc args)
  (let ((n (length args)))
    (cond
      ((= n 0) (proc))
      ((= n 1) (proc (car args)))
      ((= n 2) (proc (car args) (cadr args)))
      ((= n 3) (proc (car args) (cadr args) (caddr args)))
      ((= n 4) (proc (car args) (cadr args) (caddr args) (cadddr args)))
      (else (apply proc args)))))

(define (%vm-make-global-env)
  (let ((env (make-interaction-environment)))
    (%r7rs-env-define! env '%%make-promise %%make-promise)
    (%r7rs-env-define! env '%eval-make-parameter %eval-make-parameter)
    env))

;; -----------------------------------------------------------------------
;; Lexical Frame Binding & Host Closure Bridge
;; -----------------------------------------------------------------------
(define (%vm-bind-closure-frame proto stack arg-base argc parent-env)
  (let* ((arity (vm-proto-arity proto))
         (rest? (vm-proto-rest? proto))
         (num-locals (vm-proto-num-locals proto)))
    (if rest?
        (if (< argc arity)
            (error "proteus-vm: too few arguments" (vm-proto-name proto)))
        (if (not (= argc arity))
            (error "proteus-vm: arity mismatch" (vm-proto-name proto))))
    (let ((fvec (if (= num-locals 0) '#() (make-vector num-locals #f))))
      (let loop ((i 0))
        (if (< i arity)
            (begin
              (vector-set! fvec i (vector-ref stack (+ arg-base i)))
              (loop (+ i 1)))))
      (if rest?
          (let loop ((j (- argc 1)) (rlist '()))
            (if (< j arity)
                (vector-set! fvec arity rlist)
                (loop (- j 1) (cons (vector-ref stack (+ arg-base j)) rlist)))))
      (cons fvec parent-env))))

(define (%vm-bind-closure-frame-list proto args parent-env)
  (let* ((arity (vm-proto-arity proto))
         (rest? (vm-proto-rest? proto))
         (num-locals (vm-proto-num-locals proto))
         (argc (length args)))
    (if rest?
        (if (< argc arity)
            (error "proteus-vm: too few arguments" (vm-proto-name proto)))
        (if (not (= argc arity))
            (error "proteus-vm: arity mismatch" (vm-proto-name proto))))
    (let ((fvec (if (= num-locals 0) '#() (make-vector num-locals #f))))
      (let loop ((i 0) (xs args))
        (cond
          ((< i arity)
           (vector-set! fvec i (car xs))
           (loop (+ i 1) (cdr xs)))
          (rest?
           (vector-set! fvec arity xs))))
      (cons fvec parent-env))))

(define (%vm-export-arg val glob-env fuel-box)
  (if (vm-closure? val)
      (case-lambda
        (() (vm-apply-closure-0 val glob-env fuel-box))
        ((a) (vm-apply-closure-1 val a glob-env fuel-box))
        ((a b) (vm-apply-closure-2 val a b glob-env fuel-box))
        ((a b c) (vm-apply-closure-3 val a b c glob-env fuel-box))
        (args (vm-apply-closure val args glob-env fuel-box)))
      val))

(define (%vm-call-host-with-bridge proc argc stack arg-base glob-env fuel-box)
  (cond
    ((= argc 0) (proc))
    ((= argc 1) (proc (%vm-export-arg (vector-ref stack arg-base) glob-env fuel-box)))
    ((= argc 2)
     (proc (%vm-export-arg (vector-ref stack arg-base) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 1)) glob-env fuel-box)))
    ((= argc 3)
     (proc (%vm-export-arg (vector-ref stack arg-base) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 1)) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 2)) glob-env fuel-box)))
    ((= argc 4)
     (proc (%vm-export-arg (vector-ref stack arg-base) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 1)) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 2)) glob-env fuel-box)
           (%vm-export-arg (vector-ref stack (+ arg-base 3)) glob-env fuel-box)))
    (else
     (let loop ((i (- argc 1)) (acc '()))
       (if (< i 0)
           (apply proc acc)
           (loop (- i 1)
                 (cons (%vm-export-arg (vector-ref stack (+ arg-base i)) glob-env fuel-box)
                       acc)))))))

(define (%vm-env-walk-ref env depth slot)
  (let loop ((cur env) (d depth))
    (if (= d 0)
        (vector-ref (car cur) slot)
        (loop (cdr cur) (- d 1)))))

(define (%vm-env-walk-set! env depth slot val)
  (let loop ((cur env) (d depth))
    (if (= d 0)
        (vector-set! (car cur) slot val)
        (loop (cdr cur) (- d 1)))))

(define (%vm-sync-fuel-out! vstate)
  (set-car! (vector-ref vstate 6) (vector-ref vstate 5)))

(define (%vm-sync-fuel-in! vstate)
  (vector-set! vstate 5 (car (vector-ref vstate 6))))

(define (%vm-ensure-stack! stack need-sp)
  (let ((cap (vector-length stack))
        (max-stack (vm-get-max-stack-size)))
    (if (<= need-sp (- cap 16))
        stack
        (if (> need-sp (- max-stack 16))
            (error "proteus-vm: operand stack limit exceeded" max-stack)
            (let ((next-cap (let dbl ((c cap))
                              (if (>= c max-stack)
                                  max-stack
                                  (if (> (+ need-sp 256) c)
                                      (dbl (* c 2))
                                      c)))))
              (%vm-grow-vector stack next-cap))))))

(define (%vm-osr-read-local depth slot stack loc-base cur-env)
  (if (>= loc-base 0)
      (if (= depth 0)
          (vector-ref stack (+ loc-base slot))
          (%vm-env-walk-ref cur-env (- depth 1) slot))
      (if (= depth 0)
          (vector-ref (car cur-env) slot)
          (%vm-env-walk-ref cur-env depth slot))))

(define (%vm-osr-dispatch! t1-vec osr-desc stack loc-base vstate unlimited-fuel? track-stats?)
  (let* ((slots-vec (vector-ref osr-desc 4))
         (cap-locs-vec (vector-ref osr-desc 5))
         (k (vector-length slots-vec))
         (m (vector-length cap-locs-vec))
         (cur-env (vector-ref vstate 3)))
    (if (> (+ k m) 8)
        (error "proteus-vm: OSR arg count out of bounds (CWE-787)" (+ k m)))
    (let* ((slab-hlim (vector-ref t1-vec 3))
           (host-gc? (eq? slab-hlim 'host-gc))
           (hcur (if slab-hlim (%get-heap-ptr) 0))
           (hend (if (and slab-hlim (not host-gc?)) (%raw-load (vector-ref t1-vec 1) 0) #f))
           (hcur-addr (if slab-hlim (%to-fixnum hcur) 0))
           (hend-addr (if (and slab-hlim (not host-gc?)) (%to-fixnum hend) 0)))
      (if (and slab-hlim (not host-gc?) (< (- hend-addr hcur-addr) 524288))
          #f
          (begin
            (if (and slab-hlim (not host-gc?))
                (%raw-store! slab-hlim 0 hend))
            (let ((arg-buf (vector-ref t1-vec 2)))
              (let lp ((i 0))
                (if (< i k)
                    (begin
                      (%raw-store! arg-buf (* i 8)
                                   (%vm-osr-read-local 0 (vector-ref slots-vec i) stack loc-base cur-env))
                      (lp (+ i 1)))))
              (let clp ((j 0))
                (if (< j m)
                    (let ((loc (vector-ref cap-locs-vec j)))
                      (%raw-store! arg-buf (* (+ k j) 8)
                                   (%vm-osr-read-local (car loc) (cdr loc) stack loc-base cur-env))
                      (clp (+ j 1))))))
            (let ((res
                   (if slab-hlim
                       (begin
                         (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                         (let ((r (%jit-call-raw1 (vector-ref t1-vec 0) hcur)))
                           (%vm-tier1-finish-r12! (vector-ref t1-vec 4) host-gc? hcur-addr hend-addr)
                           (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                           r))
                       (begin
                         (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                         (let ((r (%jit-call-raw1 (vector-ref t1-vec 0) (vector-ref t1-vec 1))))
                           (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                           r)))))
              (if (eq? res *vm-tier1-fallback-sentinel*)
                  #f
                  (begin
                    (if track-stats?
                        (set-car! *vm-osr-dispatches* (+ (car *vm-osr-dispatches*) 1)))
                    (cons (vector-ref osr-desc 1) res)))))))))

(define (%vm-try-osr! osr-tbl tgt stack loc-base vstate unlimited-fuel? track-stats?)
  (let ((n (vector-length osr-tbl)))
    (let find ((i 0))
      (if (>= i n)
          #f
          (let ((d (vector-ref osr-tbl i)))
            (if (not (= (vector-ref d 0) tgt))
                (find (+ i 1))
                (let ((entry (vector-ref d 8)))
                  (cond
                    ((eq? entry 'osr-disabled) #f)
                    ((or (car *proteus-fuel-limit*)
                         (and (not unlimited-fuel?)
                              (let ((cf (vector-ref vstate 5)))
                                (or (not cf) (< cf 1000000)))))
                     #f)
                    ((vector? entry)
                     (%vm-osr-dispatch! entry d stack loc-base vstate unlimited-fuel? track-stats?))
                    (else
                     (let ((cnt (+ (vector-ref d 7) 1)))
                       (vector-set! d 7 cnt)
                       (if (< cnt (car *vm-osr-threshold*))
                           #f
                           (let* ((oprom (car *vm-osr-promoter*))
                                  (promoted (if (procedure? oprom) (oprom d) #f)))
                             (if (vector? promoted)
                                 (begin
                                   (vector-set! d 8 promoted)
                                   (set-car! *vm-osr-promotions* (+ (car *vm-osr-promotions*) 1))
                                   (%vm-osr-dispatch! promoted d stack loc-base vstate unlimited-fuel? track-stats?))
                                 (begin
                                   (vector-set! d 8 'osr-disabled)
                                   #f))))))))))))))

;; -----------------------------------------------------------------------
;; Flat Bytecode Dispatch Engine (6-reg SSA named-let + binary decode)
;; vstate: #(cur-proto consts gcache cur-env frames fuel fuel-box)
;; -----------------------------------------------------------------------
(define *vm-buf-pool-vec* (make-vector 64 #f))
(define *vm-buf-pool-top* (make-vector 1 0))
(define *vm-gc-tick-box* (make-vector 1 0))

(define (%vm-maybe-gc!)
  (let ((t (+ (vector-ref *vm-gc-tick-box* 0) 1)))
    (if (>= t 65536)
        (begin
          (vector-set! *vm-gc-tick-box* 0 0)
          (gc-reclaim-if-over! 128))
        (vector-set! *vm-gc-tick-box* 0 t))))

(define (%vm-acquire-buf!)
  (let ((top (vector-ref *vm-buf-pool-top* 0)))
    (if (> top 0)
        (let* ((idx (- top 1))
               (entry (vector-ref *vm-buf-pool-vec* idx)))
          (vector-set! *vm-buf-pool-top* 0 idx)
          (vector-set! *vm-buf-pool-vec* idx #f)
          entry)
        (vector (make-vector 128 #f)
                (make-vector (* 16 *vm-frame-stride*) #f)
                (make-vector 7 #f)))))

(define (%vm-release-buf! entry stack frames)
  (let ((top (vector-ref *vm-buf-pool-top* 0)))
    (if (< top 64)
        (let ((vs (vector-ref entry 2)))
          (vector-set! vs 0 #f)
          (vector-set! vs 1 #f)
          (vector-set! vs 2 #f)
          (vector-set! vs 3 #f)
          (vector-set! vs 4 #f)
          (vector-set! vs 5 #f)
          (vector-set! vs 6 #f)
          (vector-set! entry 0 stack)
          (vector-set! entry 1 frames)
          (vector-set! *vm-buf-pool-vec* top entry)
          (vector-set! *vm-buf-pool-top* 0 (+ top 1))))))

(define (%vm-execute-proto-core proto init-env glob-env fuel-box stack-args? argc a0 a1 a2)
  (let* ((prim-tbl (%vm-init-prim-procs!))
         (init-fuel (car fuel-box))
         (unlimited-fuel? (not init-fuel))
         (has-tier1? (if (car *vm-tier1-promoter*) #t #f))
         (has-tier2? (procedure? (car *vm-tier2-promoter*)))
         (tier2-th (car *vm-tier2-threshold*))
         (track-t1-stats? (if (car *vm-tier1-track-stats*) #t #f))
         (max-cd (vm-get-max-call-depth))
         (gc-tick-box *vm-gc-tick-box*)
         (buf-entry (%vm-acquire-buf!))
         (raw-stack (vector-ref buf-entry 0))
         (init-frames (vector-ref buf-entry 1))
         (vstate (vector-ref buf-entry 2))
         (num-locals (if stack-args? (vm-proto-num-locals proto) 0))
         (init-stack (if stack-args?
                         (if (< (+ num-locals 64) (vector-length raw-stack))
                             raw-stack
                             (%vm-ensure-stack! raw-stack (+ num-locals 64)))
                         raw-stack)))
    (if stack-args?
        (begin
          (if (>= argc 1) (vector-set! init-stack 0 a0))
          (if (>= argc 2) (vector-set! init-stack 1 a1))
          (if (>= argc 3) (vector-set! init-stack 2 a2))
          (if (> num-locals argc)
              (%vm-clear-stack-range! init-stack argc num-locals))))
    (vector-set! vstate 0 proto)
    (vector-set! vstate 1 (vm-proto-consts proto))
    (vector-set! vstate 2 (vm-proto-gcache proto))
    (vector-set! vstate 3 init-env)
    (vector-set! vstate 4 init-frames)
    (vector-set! vstate 5 init-fuel)
    (vector-set! vstate 6 fuel-box)
    (if (and init-fuel (<= init-fuel 0))
        (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
    (let ((vm-res
           (let loop ((sp (if stack-args? num-locals 0))
                      (fp 0)
                      (stack init-stack)
                      (code (vm-proto-code proto))
                      (loc-base (if stack-args? 0 -1))
                      (pc 0))
      (let ((op (vector-ref code pc)))
        (if (< op 32)
            (if (< op 16)
            (if (< op 8)
                (if (< op 4)
                    (cond
                      ;; 0: CONST [const-idx]
                      ((= op 0)
                       (vector-set! stack sp
                                    (vector-ref (vector-ref vstate 1) (vector-ref code (+ pc 1))))
                       (loop (+ sp 1) fp stack code loc-base (+ pc 2)))
                      ;; 1: LREF [depth slot]
                      ((= op 1)
                       (let ((depth (vector-ref code (+ pc 1)))
                             (slot (vector-ref code (+ pc 2))))
                         (vector-set! stack sp
                                      (if (>= loc-base 0)
                                          (if (= depth 0)
                                              (vector-ref stack (+ loc-base slot))
                                              (%vm-env-walk-ref (vector-ref vstate 3) (- depth 1) slot))
                                          (%vm-env-walk-ref (vector-ref vstate 3) depth slot)))
                         (loop (+ sp 1) fp stack code loc-base (+ pc 3))))
                      ;; 2: LSET [depth slot]
                      ((= op 2)
                       (let ((depth (vector-ref code (+ pc 1)))
                             (slot (vector-ref code (+ pc 2)))
                             (val (vector-ref stack (- sp 1))))
                         (if (>= loc-base 0)
                             (if (= depth 0)
                                 (vector-set! stack (+ loc-base slot) val)
                                 (%vm-env-walk-set! (vector-ref vstate 3) (- depth 1) slot val))
                             (%vm-env-walk-set! (vector-ref vstate 3) depth slot val))
                         (loop sp fp stack code loc-base (+ pc 3))))
                      ;; 3: LREF0 [slot]
                      (else
                       (let ((slot (vector-ref code (+ pc 1))))
                         (vector-set! stack sp
                                      (if (>= loc-base 0)
                                          (vector-ref stack (+ loc-base slot))
                                          (vector-ref (car (vector-ref vstate 3)) slot)))
                         (loop (+ sp 1) fp stack code loc-base (+ pc 2)))))
                    (cond
                      ;; 4: LSET0 [slot]
                      ((= op 4)
                       (let ((slot (vector-ref code (+ pc 1)))
                             (val (vector-ref stack (- sp 1))))
                         (if (>= loc-base 0)
                             (vector-set! stack (+ loc-base slot) val)
                             (vector-set! (car (vector-ref vstate 3)) slot val))
                         (loop sp fp stack code loc-base (+ pc 2))))
                      ;; 5: GREF [const-idx]
                      ((= op 5)
                       (let* ((ci (vector-ref code (+ pc 1)))
                              (gcache (vector-ref vstate 2))
                              (cached (vector-ref gcache ci)))
                         (vector-set! stack sp
                                      (if cached
                                          (cdr cached)
                                          (%vm-gref-miss! vstate ci glob-env)))
                         (loop (+ sp 1) fp stack code loc-base (+ pc 2))))
                      ;; 6: GSET [const-idx]
                      ((= op 6)
                       (let* ((ci (vector-ref code (+ pc 1)))
                              (sym (vector-ref (vector-ref vstate 1) ci))
                              (val (vector-ref stack (- sp 1))))
                         (if (pair? (car *vm-tier1-transitive-protos*))
                             (%vm-tier1-invalidate-transitive!))
                         (%r7rs-env-set! glob-env sym val)
                         (loop sp fp stack code loc-base (+ pc 2))))
                      ;; 7: GDEF [const-idx]
                      (else
                       (let* ((ci (vector-ref code (+ pc 1)))
                              (sym (vector-ref (vector-ref vstate 1) ci))
                              (val (vector-ref stack (- sp 1))))
                         (if (and (pair? (car *vm-tier1-transitive-protos*))
                                  (%r7rs-env-find-cell glob-env sym))
                             (%vm-tier1-invalidate-transitive!))
                         (%r7rs-env-define! glob-env sym val)
                         (loop sp fp stack code loc-base (+ pc 2))))))
                (if (< op 12)
                    (cond
                      ;; 8: POP
                      ((= op 8)
                       (loop (- sp 1) fp stack code loc-base (+ pc 1)))
                      ;; 9: JMP [target-pc]
                      ((= op 9)
                       (let ((tgt (vector-ref code (+ pc 1))))
                         (if (<= tgt pc)
                             (begin
                               (%vm-consume-request-fuel!)
                               (if (not unlimited-fuel?)
                                   (let ((cur-f (vector-ref vstate 5)))
                                     (if cur-f
                                         (let ((f (- cur-f 1)))
                                           (if (<= f 0)
                                               (%vm-fuel-exhausted! vstate)
                                               (vector-set! vstate 5 f))))))
                               (let ((osr-tbl (if has-tier1?
                                                  (vm-proto-osr-table (vector-ref vstate 0))
                                                  #f)))
                                 (let ((osr-res (if osr-tbl
                                                    (%vm-try-osr! osr-tbl tgt stack loc-base vstate unlimited-fuel? track-t1-stats?)
                                                    #f)))
                                   (if osr-res
                                       (begin
                                         (vector-set! stack sp (cdr osr-res))
                                         (loop (+ sp 1) fp stack code loc-base (car osr-res)))
                                       (loop sp fp stack code loc-base tgt)))))
                             (loop sp fp stack code loc-base tgt))))
                      ;; 10: JMPF [target-pc]
                      ((= op 10)
                       (let ((v (vector-ref stack (- sp 1))))
                         (if v
                             (loop (- sp 1) fp stack code loc-base (+ pc 2))
                             (let ((tgt (vector-ref code (+ pc 1))))
                               (if (<= tgt pc)
                                   (begin
                                     (%vm-consume-request-fuel!)
                                     (if (not unlimited-fuel?)
                                         (let ((cur-f (vector-ref vstate 5)))
                                           (if cur-f
                                               (let ((f (- cur-f 1)))
                                                 (if (<= f 0)
                                                     (%vm-fuel-exhausted! vstate)
                                                     (vector-set! vstate 5 f))))))))
                               (loop (- sp 1) fp stack code loc-base tgt)))))
                      ;; 11: CLOSURE [const-idx]
                      (else
                       (let ((cproto (vector-ref (vector-ref vstate 1) (vector-ref code (+ pc 1)))))
                         (vector-set! stack sp (vm-make-closure cproto (vector-ref vstate 3)))
                         (loop (+ sp 1) fp stack code loc-base (+ pc 2)))))
                    (cond
                      ;; 12: CALL [argc]
                      ((= op 12)
                       (let ((t (+ (vector-ref gc-tick-box 0) 1)))
                         (if (>= t 65536)
                             (begin
                               (vector-set! gc-tick-box 0 0)
                               (gc-reclaim-if-over! 128))
                             (vector-set! gc-tick-box 0 t)))
                       (%vm-consume-request-fuel!)
                       (if (not unlimited-fuel?)
                           (let ((cur-f (vector-ref vstate 5)))
                             (if cur-f
                                 (let ((f (- cur-f 1)))
                                   (if (<= f 0)
                                       (%vm-fuel-exhausted! vstate)
                                       (vector-set! vstate 5 f))))))
                       (let* ((argc (vector-ref code (+ pc 1)))
                              (arg-base (- sp argc))
                              (callee (vector-ref stack (- arg-base 1))))
                         (cond
                           ((vm-closure? callee)
                            (if (>= fp max-cd)
                                (error "proteus-vm: call stack depth limit exceeded" max-cd))
                            (let ((cproto (vm-closure-proto callee)))
                              (if (and (not (vm-proto-escapes? cproto))
                                       (not (vm-proto-rest? cproto)))
                                (let ((arity (vm-proto-arity cproto)))
                                  (if (not (= argc arity))
                                      (error "proteus-vm: arity mismatch" (vm-proto-name cproto)))
                                  (let* ((raw-t1 (if (and has-tier1? (not (car *proteus-fuel-limit*)))
                                                     (vm-proto-tier1-entry cproto)
                                                     'tier1-disabled))
                                         (t1-entry (if (and has-tier2?
                                                            (or (vector? raw-t1) (procedure? raw-t1))
                                                            (eq? (vm-proto-tier-level cproto) 1))
                                                       (let ((d (+ (vm-proto-tier1-dispatches cproto) 1)))
                                                         (vm-proto-set-tier1-dispatches! cproto d)
                                                         (if (>= d tier2-th)
                                                             (%vm-maybe-promote-tier2! cproto raw-t1)
                                                             raw-t1))
                                                       raw-t1))
                                         (t1-res
                                          (cond
                                            ((vector? t1-entry)
                                             (let ((slab-hlim (vector-ref t1-entry 3)))
                                               (if (not slab-hlim)
                                                   (begin
                                                     (let ((arg-buf (vector-ref t1-entry 2)))
                                                       (cond
                                                         ((= argc 0) #f)
                                                         ((= argc 1) (%raw-store! arg-buf 0 (vector-ref stack arg-base)))
                                                         ((= argc 2)
                                                          (%raw-store! arg-buf 0 (vector-ref stack arg-base))
                                                          (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1))))
                                                         ((= argc 3)
                                                          (%raw-store! arg-buf 0 (vector-ref stack arg-base))
                                                          (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1)))
                                                          (%raw-store! arg-buf 16 (vector-ref stack (+ arg-base 2))))
                                                         (else (%vm-tier1-store-args! arg-buf stack arg-base argc)))
                                                       (if (= (vector-length t1-entry) 6)
                                                           (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-entry 5) (vm-closure-env callee))))
                                                     (if track-t1-stats?
                                                         (begin
                                                           (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                           (if (eq? (vm-proto-tier-level cproto) 2)
                                                               (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                                     (%jit-call-raw1 (vector-ref t1-entry 0) (vector-ref t1-entry 1)))
                                                   (begin
                                                     (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                                     (let ((av (%vm-tier1-call-alloc-vec t1-entry stack arg-base argc (vm-closure-env callee))))
                                                       (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                                       (if (and track-t1-stats? (not (eq? av *vm-tier1-fallback-sentinel*)))
                                                           (begin
                                                             (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                             (if (eq? (vm-proto-tier-level cproto) 2)
                                                                 (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                                       av)))))
                                            ((procedure? t1-entry)
                                             (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                             (let ((cv (t1-entry stack arg-base argc)))
                                               (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                               (if (and track-t1-stats? (not (eq? cv *vm-tier1-fallback-sentinel*)))
                                                   (begin
                                                     (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                     (if (eq? (vm-proto-tier-level cproto) 2)
                                                         (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                               cv))
                                            ((eq? t1-entry 'tier1-disabled)
                                             *vm-tier1-fallback-sentinel*)
                                            (else
                                             (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                             (let ((tr (%vm-try-tier1-call callee cproto stack arg-base argc)))
                                               (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                               (if tr (cdr tr) *vm-tier1-fallback-sentinel*))))))
                                    (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
                                        (begin
                                          (vector-set! stack (- arg-base 1) t1-res)
                                          (loop arg-base fp stack code loc-base (+ pc 2)))
                                        (let* ((frames-cur (vector-ref vstate 4))
                                                     (fcap-slots (vector-length frames-cur))
                                                     (fb (* fp *vm-frame-stride*))
                                                     (frames (if (> (+ fb *vm-frame-stride*) fcap-slots)
                                                                 (let ((nf (%vm-grow-vector frames-cur (* fcap-slots 2))))
                                                                   (vector-set! vstate 4 nf)
                                                                   nf)
                                                                 frames-cur))
                                                     (cur-proto (vector-ref vstate 0))
                                                     (cur-env (vector-ref vstate 3))
                                                     (c-env (vm-closure-env callee)))
                                                (vector-set! frames fb (+ pc 2))
                                                (vector-set! frames (+ fb 1) cur-proto)
                                                (vector-set! frames (+ fb 2) cur-env)
                                                (vector-set! frames (+ fb 3) (- arg-base 1))
                                                (vector-set! frames (+ fb 4) loc-base)
                                                (if (not (eq? cproto cur-proto))
                                                    (begin
                                                      (vector-set! vstate 0 cproto)
                                                      (vector-set! vstate 1 (vm-proto-consts cproto))
                                                      (vector-set! vstate 2 (vm-proto-gcache cproto))))
                                                (if (not (eq? c-env cur-env))
                                                    (vector-set! vstate 3 c-env))
                                                (let* ((next-code (if (eq? cproto cur-proto) code (vm-proto-code cproto)))
                                                       (num-locals (vm-proto-num-locals cproto))
                                                       (new-sp (+ arg-base num-locals))
                                                       (st2 (if (< (+ new-sp 64) (vector-length stack))
                                                                stack
                                                                (%vm-ensure-stack! stack (+ new-sp 64)))))
                                                  (if (> new-sp sp)
                                                      (%vm-clear-stack-range! st2 sp new-sp))
                                                  (loop new-sp
                                                        (+ fp 1)
                                                        st2
                                                        next-code
                                                        arg-base
                                                        0))))))
                                (let* ((frames-cur (vector-ref vstate 4))
                                       (fcap-slots (vector-length frames-cur))
                                       (fb (* fp *vm-frame-stride*))
                                       (frames (if (> (+ fb *vm-frame-stride*) fcap-slots)
                                                   (let ((nf (%vm-grow-vector frames-cur (* fcap-slots 2))))
                                                     (vector-set! vstate 4 nf)
                                                     nf)
                                                   frames-cur))
                                       (cur-proto (vector-ref vstate 0))
                                       (cur-env (vector-ref vstate 3))
                                       (c-env (vm-closure-env callee)))
                                  (vector-set! frames fb (+ pc 2))
                                  (vector-set! frames (+ fb 1) cur-proto)
                                  (vector-set! frames (+ fb 2) cur-env)
                                  (vector-set! frames (+ fb 3) (- arg-base 1))
                                  (vector-set! frames (+ fb 4) loc-base)
                                  (if (not (eq? cproto cur-proto))
                                      (begin
                                        (vector-set! vstate 0 cproto)
                                        (vector-set! vstate 1 (vm-proto-consts cproto))
                                        (vector-set! vstate 2 (vm-proto-gcache cproto))))
                                  (if (not (eq? c-env cur-env))
                                      (vector-set! vstate 3 c-env))
                                  (let* ((next-code (if (eq? cproto cur-proto) code (vm-proto-code cproto)))
                                         (new-env (%vm-bind-closure-frame cproto stack arg-base argc c-env))
                                         (st2 (if (< (+ arg-base 64) (vector-length stack))
                                                  stack
                                                  (%vm-ensure-stack! stack (+ arg-base 64)))))
                                    (vector-set! vstate 3 new-env)
                                    (loop (- arg-base 1)
                                          (+ fp 1)
                                          st2
                                          next-code
                                          -1
                                          0))))))
                           ((procedure? callee)
                            (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                            (let ((res (%vm-call-host-with-bridge callee argc stack arg-base glob-env fuel-box)))
                              (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                              (vector-set! stack (- arg-base 1) res)
                              (loop arg-base fp stack code loc-base (+ pc 2))))
                           (else
                            (error "proteus-vm: attempt to call non-procedure" callee)))))
                      ;; 13: TAILCALL [argc]
                      ((= op 13)
                       (%vm-consume-request-fuel!)
                       (if (not unlimited-fuel?)
                           (let ((cur-f (vector-ref vstate 5)))
                             (if cur-f
                                 (let ((f (- cur-f 1)))
                                   (if (<= f 0)
                                       (%vm-fuel-exhausted! vstate)
                                       (vector-set! vstate 5 f))))))
                       (let* ((argc (vector-ref code (+ pc 1)))
                              (arg-base (- sp argc))
                              (callee (vector-ref stack (- arg-base 1))))
                         (cond
                           ((vm-closure? callee)
                            (let ((cproto (vm-closure-proto callee)))
                              (if (and (not (vm-proto-escapes? cproto))
                                       (not (vm-proto-rest? cproto)))
                                  (let ((arity (vm-proto-arity cproto)))
                                    (if (not (= argc arity))
                                        (error "proteus-vm: arity mismatch" (vm-proto-name cproto)))
                                    (let* ((raw-t1 (if (and has-tier1? (not (car *proteus-fuel-limit*)))
                                                       (vm-proto-tier1-entry cproto)
                                                       'tier1-disabled))
                                           (t1-entry (if (and has-tier2?
                                                              (or (vector? raw-t1) (procedure? raw-t1))
                                                              (eq? (vm-proto-tier-level cproto) 1))
                                                         (let ((d (+ (vm-proto-tier1-dispatches cproto) 1)))
                                                           (vm-proto-set-tier1-dispatches! cproto d)
                                                           (if (>= d tier2-th)
                                                               (%vm-maybe-promote-tier2! cproto raw-t1)
                                                               raw-t1))
                                                         raw-t1))
                                           (t1-res
                                            (cond
                                              ((vector? t1-entry)
                                               (let ((slab-hlim (vector-ref t1-entry 3)))
                                                 (if (not slab-hlim)
                                                     (begin
                                                       (let ((arg-buf (vector-ref t1-entry 2)))
                                                         (cond
                                                           ((= argc 0) #f)
                                                           ((= argc 1) (%raw-store! arg-buf 0 (vector-ref stack arg-base)))
                                                           ((= argc 2)
                                                            (%raw-store! arg-buf 0 (vector-ref stack arg-base))
                                                            (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1))))
                                                           ((= argc 3)
                                                            (%raw-store! arg-buf 0 (vector-ref stack arg-base))
                                                            (%raw-store! arg-buf 8 (vector-ref stack (+ arg-base 1)))
                                                            (%raw-store! arg-buf 16 (vector-ref stack (+ arg-base 2))))
                                                           (else (%vm-tier1-store-args! arg-buf stack arg-base argc)))
                                                         (if (= (vector-length t1-entry) 6)
                                                             (%vm-tier1-store-caps! arg-buf argc (vector-ref t1-entry 5) (vm-closure-env callee))))
                                                       (if track-t1-stats?
                                                           (begin
                                                             (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                             (if (eq? (vm-proto-tier-level cproto) 2)
                                                                 (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                                       (%jit-call-raw1 (vector-ref t1-entry 0) (vector-ref t1-entry 1)))
                                                     (begin
                                                       (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                                       (let ((av (%vm-tier1-call-alloc-vec t1-entry stack arg-base argc (vm-closure-env callee))))
                                                         (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                                         (if (and track-t1-stats? (not (eq? av *vm-tier1-fallback-sentinel*)))
                                                             (begin
                                                               (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                               (if (eq? (vm-proto-tier-level cproto) 2)
                                                                   (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                                         av)))))
                                              ((procedure? t1-entry)
                                               (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                               (let ((cv (t1-entry stack arg-base argc)))
                                                 (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                                 (if (and track-t1-stats? (not (eq? cv *vm-tier1-fallback-sentinel*)))
                                                     (begin
                                                       (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                                                       (if (eq? (vm-proto-tier-level cproto) 2)
                                                           (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
                                                 cv))
                                              ((eq? t1-entry 'tier1-disabled)
                                               *vm-tier1-fallback-sentinel*)
                                              (else
                                               (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                               (let ((tr (%vm-try-tier1-call callee cproto stack arg-base argc)))
                                                 (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                                                 (if tr (cdr tr) *vm-tier1-fallback-sentinel*))))))
                                      (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
                                          (let ((res t1-res))
                                            (if (= fp 0)
                                                (begin
                                                  (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                                                  res)
                                                (let* ((frames (vector-ref vstate 4))
                                                       (fb (* (- fp 1) *vm-frame-stride*))
                                                       (rpc (vector-ref frames fb))
                                                       (pproto (vector-ref frames (+ fb 1)))
                                                       (penv (vector-ref frames (+ fb 2)))
                                                       (ret-base (vector-ref frames (+ fb 3)))
                                                       (ploc (vector-ref frames (+ fb 4)))
                                                       (pcode (if (eq? pproto (vector-ref vstate 0))
                                                                  code
                                                                  (begin
                                                                    (vector-set! vstate 0 pproto)
                                                                    (vector-set! vstate 1 (vm-proto-consts pproto))
                                                                    (vector-set! vstate 2 (vm-proto-gcache pproto))
                                                                    (vm-proto-code pproto)))))
                                                  (if (not (eq? penv (vector-ref vstate 3)))
                                                      (vector-set! vstate 3 penv))
                                                  (vector-set! frames (+ fb 1) 0)
                                                  (vector-set! frames (+ fb 2) 0)
                                                  (let clr ((i (+ ret-base 1)))
                                                    (if (< i sp)
                                                        (begin
                                                          (vector-set! stack i 0)
                                                          (clr (+ i 1)))))
                                                  (vector-set! stack ret-base res)
                                                  (loop (+ ret-base 1) (- fp 1) stack pcode ploc rpc))))
                                          (let* ((frames (vector-ref vstate 4))
                                                 (cur-proto (vector-ref vstate 0))
                                                 (cur-env (vector-ref vstate 3))
                                                 (ret-slot (if (= fp 0) 0 (vector-ref frames (+ (* (- fp 1) *vm-frame-stride*) 3))))
                                                 (c-env (vm-closure-env callee)))
                                            (if (not (eq? cproto cur-proto))
                                                (begin
                                                  (vector-set! vstate 0 cproto)
                                                  (vector-set! vstate 1 (vm-proto-consts cproto))
                                                  (vector-set! vstate 2 (vm-proto-gcache cproto))))
                                            (if (not (eq? c-env cur-env))
                                                (vector-set! vstate 3 c-env))
                                            (let* ((next-code (if (eq? cproto cur-proto) code (vm-proto-code cproto)))
                                                   (num-locals (vm-proto-num-locals cproto))
                                                   (dest-base (if (= fp 0) 0 (+ ret-slot 1)))
                                                   (new-sp (+ dest-base num-locals))
                                                   (st2 (if (< (+ new-sp 64) (vector-length stack))
                                                            stack
                                                            (%vm-ensure-stack! stack (+ new-sp 64)))))
                                              (let copy-args ((i 0))
                                                (if (< i argc)
                                                    (begin
                                                      (vector-set! st2 (+ dest-base i) (vector-ref st2 (+ arg-base i)))
                                                      (copy-args (+ i 1)))))
                                              (if (> sp (+ dest-base argc))
                                                  (%vm-clear-stack-range! st2 (+ dest-base argc) sp))
                                              (loop new-sp
                                                    fp
                                                    st2
                                                    next-code
                                                    dest-base
                                                    0))))))
                                  (let* ((frames (vector-ref vstate 4))
                                         (cur-proto (vector-ref vstate 0))
                                         (cur-env (vector-ref vstate 3))
                                         (ret-slot (if (= fp 0) 0 (vector-ref frames (+ (* (- fp 1) *vm-frame-stride*) 3))))
                                         (c-env (vm-closure-env callee)))
                                    (if (not (eq? cproto cur-proto))
                                        (begin
                                          (vector-set! vstate 0 cproto)
                                          (vector-set! vstate 1 (vm-proto-consts cproto))
                                          (vector-set! vstate 2 (vm-proto-gcache cproto))))
                                    (if (not (eq? c-env cur-env))
                                        (vector-set! vstate 3 c-env))
                                    (let* ((next-code (if (eq? cproto cur-proto) code (vm-proto-code cproto)))
                                           (new-env (%vm-bind-closure-frame cproto stack arg-base argc c-env)))
                                      (vector-set! vstate 3 new-env)
                                      (if (> sp ret-slot)
                                          (%vm-clear-stack-range! stack ret-slot sp))
                                      (loop ret-slot
                                            fp
                                            stack
                                            next-code
                                            -1
                                            0))))))
                           ((procedure? callee)
                            (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                            (let ((res (%vm-call-host-with-bridge callee argc stack arg-base glob-env fuel-box)))
                              (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                              (if (= fp 0)
                                  res
                                  (let* ((frames (vector-ref vstate 4))
                                         (fb (* (- fp 1) *vm-frame-stride*))
                                         (rpc (vector-ref frames fb))
                                         (pproto (vector-ref frames (+ fb 1)))
                                         (penv (vector-ref frames (+ fb 2)))
                                         (ret-base (vector-ref frames (+ fb 3)))
                                         (ploc (vector-ref frames (+ fb 4)))
                                         (pcode (if (eq? pproto (vector-ref vstate 0))
                                                    code
                                                    (begin
                                                      (vector-set! vstate 0 pproto)
                                                      (vector-set! vstate 1 (vm-proto-consts pproto))
                                                      (vector-set! vstate 2 (vm-proto-gcache pproto))
                                                      (vm-proto-code pproto)))))
                                    (if (not (eq? penv (vector-ref vstate 3)))
                                        (vector-set! vstate 3 penv))
                                    (vector-set! frames (+ fb 1) 0)
                                    (vector-set! frames (+ fb 2) 0)
                                    (let clr ((i (+ ret-base 1)))
                                      (if (< i sp)
                                          (begin
                                            (vector-set! stack i 0)
                                            (clr (+ i 1)))))
                                    (vector-set! stack ret-base res)
                                    (loop (+ ret-base 1) (- fp 1) stack pcode ploc rpc)))))
                           (else
                            (error "proteus-vm: attempt to tail-call non-procedure" callee)))))
                      ;; 14: RET
                      ((= op 14)
                       (let ((res (vector-ref stack (- sp 1))))
                         (if (= fp 0)
                             (begin
                               (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                               res)
                             (let* ((frames (vector-ref vstate 4))
                                    (fb (* (- fp 1) *vm-frame-stride*))
                                    (rpc (vector-ref frames fb))
                                    (pproto (vector-ref frames (+ fb 1)))
                                    (penv (vector-ref frames (+ fb 2)))
                                    (ret-base (vector-ref frames (+ fb 3)))
                                    (ploc (vector-ref frames (+ fb 4)))
                                    (pcode (if (eq? pproto (vector-ref vstate 0))
                                               code
                                               (begin
                                                 (vector-set! vstate 0 pproto)
                                                 (vector-set! vstate 1 (vm-proto-consts pproto))
                                                 (vector-set! vstate 2 (vm-proto-gcache pproto))
                                                 (vm-proto-code pproto)))))
                               (if (not (eq? penv (vector-ref vstate 3)))
                                   (vector-set! vstate 3 penv))
                               (vector-set! stack ret-base res)
                               (loop (+ ret-base 1) (- fp 1) stack pcode ploc rpc)))))
                      ;; 15: HALT
                      (else
                       (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                       (if (> sp 0) (vector-ref stack (- sp 1)) (if #f #f))))))
            (if (< op 24)
                (if (< op 20)
                    (cond
                      ;; 16: ADD2
                      ((= op 16)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (+ a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 17: SUB2
                      ((= op 17)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (- a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 18: MUL2
                      ((= op 18)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (* a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 19: LT2
                      (else
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (< a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1)))))
                    (cond
                      ;; 20: LE2
                      ((= op 20)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (<= a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 21: GT2
                      ((= op 21)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (> a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 22: GE2
                      ((= op 22)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (>= a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 23: NUM-EQ2
                      (else
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (= a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))))
                (if (< op 28)
                    (cond
                      ;; 24: CONS
                      ((= op 24)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (cons a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 25: CAR
                      ((= op 25)
                       (vector-set! stack (- sp 1) (car (vector-ref stack (- sp 1))))
                       (loop sp fp stack code loc-base (+ pc 1)))
                      ;; 26: CDR
                      ((= op 26)
                       (vector-set! stack (- sp 1) (cdr (vector-ref stack (- sp 1))))
                       (loop sp fp stack code loc-base (+ pc 1)))
                      ;; 27: NULLP
                      (else
                       (vector-set! stack (- sp 1) (null? (vector-ref stack (- sp 1))))
                       (loop sp fp stack code loc-base (+ pc 1))))
                    (cond
                      ;; 28: PAIRP
                      ((= op 28)
                       (vector-set! stack (- sp 1) (pair? (vector-ref stack (- sp 1))))
                       (loop sp fp stack code loc-base (+ pc 1)))
                      ;; 29: NOT
                      ((= op 29)
                       (vector-set! stack (- sp 1) (not (vector-ref stack (- sp 1))))
                       (loop sp fp stack code loc-base (+ pc 1)))
                      ;; 30: EQP
                      ((= op 30)
                       (let ((b (vector-ref stack (- sp 1)))
                             (a (vector-ref stack (- sp 2))))
                         (vector-set! stack (- sp 2) (eq? a b))
                         (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                      ;; 31: PRIM [prim-id argc]
                      ((= op 31)
                       (let* ((pid (vector-ref code (+ pc 1)))
                              (argc (vector-ref code (+ pc 2)))
                              (arg-base (- sp argc))
                              (proc (vector-ref prim-tbl pid)))
                         (if (not unlimited-fuel?) (%vm-sync-fuel-out! vstate))
                         (let ((res
                                (cond
                                  ((= argc 0) (proc))
                                  ((= argc 1) (proc (vector-ref stack arg-base)))
                                  ((= argc 2) (proc (vector-ref stack arg-base)
                                                    (vector-ref stack (+ arg-base 1))))
                                  ((= argc 3) (proc (vector-ref stack arg-base)
                                                    (vector-ref stack (+ arg-base 1))
                                                    (vector-ref stack (+ arg-base 2))))
                                  ((= argc 4) (proc (vector-ref stack arg-base)
                                                    (vector-ref stack (+ arg-base 1))
                                                    (vector-ref stack (+ arg-base 2))
                                                    (vector-ref stack (+ arg-base 3))))
                                  (else
                                   (let ((args (let mk ((i (- argc 1)) (acc '()))
                                                 (if (< i 0) acc
                                                     (mk (- i 1) (cons (vector-ref stack (+ arg-base i)) acc))))))
                                     (%vm-call-host proc args))))))
                           (if (not unlimited-fuel?) (%vm-sync-fuel-in! vstate))
                           (vector-set! stack arg-base res)
                           (loop (+ arg-base 1) fp stack code loc-base (+ pc 3)))))
                      (else
                       (error "proteus-vm: illegal opcode in runtime dispatch" op))))))
            ;; Extended Compiler-Hot Superinstructions (32..63, #1079)
            (if (< op 48)
                (if (< op 40)
                    (if (< op 36)
                        (cond
                          ;; 32: CADR
                          ((= op 32)
                           (vector-set! stack (- sp 1) (cadr (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 33: CDDR
                          ((= op 33)
                           (vector-set! stack (- sp 1) (cddr (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 34: CAAR
                          ((= op 34)
                           (vector-set! stack (- sp 1) (caar (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 35: CDAR
                          (else
                           (vector-set! stack (- sp 1) (cdar (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1))))
                        (cond
                          ;; 36: CADDR
                          ((= op 36)
                           (vector-set! stack (- sp 1) (caddr (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 37: CADDDR
                          ((= op 37)
                           (vector-set! stack (- sp 1) (cadddr (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 38: SYMBOLP
                          ((= op 38)
                           (vector-set! stack (- sp 1) (symbol? (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 39: STRINGP
                          (else
                           (vector-set! stack (- sp 1) (string? (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))))
                    (if (< op 44)
                        (cond
                          ;; 40: VECTORP
                          ((= op 40)
                           (vector-set! stack (- sp 1) (vector? (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 41: INTEGERP
                          ((= op 41)
                           (vector-set! stack (- sp 1) (integer? (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 42: MEMQ
                          ((= op 42)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (memq a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 43: ASSQ
                          (else
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (assq a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1)))))
                        (cond
                          ;; 44: VECTOR-REF
                          ((= op 44)
                           (let ((i (vector-ref stack (- sp 1)))
                                 (v (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (vector-ref v i))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 45: VECTOR-SET!
                          ((= op 45)
                           (let ((val (vector-ref stack (- sp 1)))
                                 (i (vector-ref stack (- sp 2)))
                                 (v (vector-ref stack (- sp 3))))
                             (vector-set! v i val)
                             (vector-set! stack (- sp 3) (if #f #f))
                             (loop (- sp 2) fp stack code loc-base (+ pc 1))))
                          ;; 46: STRING=?
                          ((= op 46)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (string=? a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 47: SET-CAR!
                          (else
                           (let ((val (vector-ref stack (- sp 1)))
                                 (p (vector-ref stack (- sp 2))))
                             (set-car! p val)
                             (vector-set! stack (- sp 2) (if #f #f))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1)))))))
                (if (< op 56)
                    (if (< op 52)
                        (cond
                          ;; 48: SET-CDR!
                          ((= op 48)
                           (let ((val (vector-ref stack (- sp 1)))
                                 (p (vector-ref stack (- sp 2))))
                             (set-cdr! p val)
                             (vector-set! stack (- sp 2) (if #f #f))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 49: LIST-REF
                          ((= op 49)
                           (let ((i (vector-ref stack (- sp 1)))
                                 (xs (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (list-ref xs i))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 50: EQUALP
                          ((= op 50)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (%eval-equal? a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 51: STR-APPEND2
                          (else
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (string-append2 a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1)))))
                        (cond
                          ;; 52: LIST [argc]
                          ((= op 52)
                           (let* ((argc (vector-ref code (+ pc 1)))
                                  (arg-base (- sp argc)))
                             (if (< arg-base 0)
                                 (error "proteus-vm: operand stack underflow in LIST" argc))
                             (let ((res (let mk ((i (- sp 1)) (acc '()))
                                          (if (< i arg-base)
                                              acc
                                              (mk (- i 1) (cons (vector-ref stack i) acc))))))
                               (vector-set! stack arg-base res)
                               (loop (+ arg-base 1) fp stack code loc-base (+ pc 2)))))
                          ;; 53: LENGTH
                          ((= op 53)
                           (vector-set! stack (- sp 1) (length (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 54: REVERSE
                          ((= op 54)
                           (vector-set! stack (- sp 1) (reverse (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1)))
                          ;; 55: APPEND2
                          (else
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (append a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))))
                    (if (< op 60)
                        (cond
                          ;; 56: LSET0-POP [slot]
                          ((= op 56)
                           (let ((slot (vector-ref code (+ pc 1)))
                                 (val (vector-ref stack (- sp 1))))
                             (if (>= loc-base 0)
                                 (vector-set! stack (+ loc-base slot) val)
                                 (vector-set! (car (vector-ref vstate 3)) slot val))
                             (loop (- sp 1) fp stack code loc-base (+ pc 2))))
                          ;; 57: BITWISE-AND2
                          ((= op 57)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (bitwise-and a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 58: BITWISE-IOR2
                          ((= op 58)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (bitwise-ior a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 59: VECTOR-LENGTH
                          (else
                           (vector-set! stack (- sp 1) (vector-length (vector-ref stack (- sp 1))))
                           (loop sp fp stack code loc-base (+ pc 1))))
                        (cond
                          ;; 60: ASSV
                          ((= op 60)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (assv a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 61: MEMV
                          ((= op 61)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (memv a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 62: QUOTIENT
                          ((= op 62)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (quotient a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          ;; 63: MODULO
                          ((= op 63)
                           (let ((b (vector-ref stack (- sp 1)))
                                 (a (vector-ref stack (- sp 2))))
                             (vector-set! stack (- sp 2) (modulo a b))
                             (loop (- sp 1) fp stack code loc-base (+ pc 1))))
                          (else
                           (error "proteus-vm: illegal opcode in runtime dispatch" op)))))))))))
      (if (and stack-args? (> num-locals 0))
          (%vm-clear-stack-range! init-stack 0 num-locals))
      (%vm-release-buf! buf-entry init-stack (vector-ref vstate 4))
      vm-res)))

(define (vm-execute-proto-with-env proto init-env glob-env fuel-box)
  (%vm-execute-proto-core proto init-env glob-env fuel-box #f 0 #f #f #f))

(define (%vm-apply-closure-generic closure args glob-env fuel-box)
  (let* ((proto (vm-closure-proto closure))
         (init-env (%vm-bind-closure-frame-list proto args (vm-closure-env closure))))
    (vm-execute-proto-with-env proto init-env glob-env fuel-box)))

(define (vm-apply-closure-0 closure glob-env fuel-box)
  (let ((proto (vm-closure-proto closure)))
    (if (and (not (vm-proto-escapes? proto))
             (not (vm-proto-rest? proto))
             (= (vm-proto-arity proto) 0))
        (let ((t1-res (if (and (car *vm-tier1-promoter*)
                               (not (car *proteus-fuel-limit*)))
                          (%vm-tier1-host-cb-call closure proto 0 #f #f #f)
                          *vm-tier1-fallback-sentinel*)))
          (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
              t1-res
              (%vm-execute-proto-core proto (vm-closure-env closure) glob-env fuel-box #t 0 #f #f #f)))
        (%vm-apply-closure-generic closure '() glob-env fuel-box))))

(define (vm-apply-closure-1 closure a0 glob-env fuel-box)
  (let ((proto (vm-closure-proto closure)))
    (if (and (not (vm-proto-escapes? proto))
             (not (vm-proto-rest? proto))
             (= (vm-proto-arity proto) 1))
        (let ((t1-res (if (and (car *vm-tier1-promoter*)
                               (not (car *proteus-fuel-limit*)))
                          (%vm-tier1-host-cb-call closure proto 1 a0 #f #f)
                          *vm-tier1-fallback-sentinel*)))
          (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
              t1-res
              (%vm-execute-proto-core proto (vm-closure-env closure) glob-env fuel-box #t 1 a0 #f #f)))
        (%vm-apply-closure-generic closure (list a0) glob-env fuel-box))))

(define (vm-apply-closure-2 closure a0 a1 glob-env fuel-box)
  (let ((proto (vm-closure-proto closure)))
    (if (and (not (vm-proto-escapes? proto))
             (not (vm-proto-rest? proto))
             (= (vm-proto-arity proto) 2))
        (let ((t1-res (if (and (car *vm-tier1-promoter*)
                               (not (car *proteus-fuel-limit*)))
                          (%vm-tier1-host-cb-call closure proto 2 a0 a1 #f)
                          *vm-tier1-fallback-sentinel*)))
          (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
              t1-res
              (%vm-execute-proto-core proto (vm-closure-env closure) glob-env fuel-box #t 2 a0 a1 #f)))
        (%vm-apply-closure-generic closure (list a0 a1) glob-env fuel-box))))

(define (vm-apply-closure-3 closure a0 a1 a2 glob-env fuel-box)
  (let ((proto (vm-closure-proto closure)))
    (if (and (not (vm-proto-escapes? proto))
             (not (vm-proto-rest? proto))
             (= (vm-proto-arity proto) 3))
        (let ((t1-res (if (and (car *vm-tier1-promoter*)
                               (not (car *proteus-fuel-limit*)))
                          (%vm-tier1-host-cb-call closure proto 3 a0 a1 a2)
                          *vm-tier1-fallback-sentinel*)))
          (if (not (eq? t1-res *vm-tier1-fallback-sentinel*))
              t1-res
              (%vm-execute-proto-core proto (vm-closure-env closure) glob-env fuel-box #t 3 a0 a1 a2)))
        (%vm-apply-closure-generic closure (list a0 a1 a2) glob-env fuel-box))))

(define (vm-apply-closure closure args glob-env fuel-box)
  (cond
    ((null? args) (vm-apply-closure-0 closure glob-env fuel-box))
    ((null? (cdr args)) (vm-apply-closure-1 closure (car args) glob-env fuel-box))
    ((null? (cddr args)) (vm-apply-closure-2 closure (car args) (cadr args) glob-env fuel-box))
    ((null? (cdddr args)) (vm-apply-closure-3 closure (car args) (cadr args) (caddr args) glob-env fuel-box))
    (else (%vm-apply-closure-generic closure args glob-env fuel-box))))

;; -----------------------------------------------------------------------
;; Tier-1 -> VM Host Upcall Trampolines (Issue #1083)
;; -----------------------------------------------------------------------
(define (%vm-tier1-upcall-check-fuel!)
  (if (car *vm-tier1-upcall-has-fuel?*)
      (let* ((fb (car *vm-tier1-upcall-fuel-box*))
             (f (- (car fb) 1)))
        (if (<= f 0)
            (begin
              (set-car! fb 0)
              (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
            (set-car! fb f)))))

(define (%vm-tier1-upcall-slow-0 callee)
  (if (car *vm-tier1-track-stats*)
      (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1)))
  (if (car *proteus-fuel-limit*) (%vm-consume-request-fuel!))
  (let ((d (car *vm-tier1-upcall-depth*))
        (max-d (vm-get-max-call-depth)))
    (if (>= d max-d)
        (error "proteus-vm: call stack depth limit exceeded" max-d))
    (set-car! *vm-tier1-upcall-depth* (+ d 1))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-depth* d)
                       (raise ex)))
             (let ((glob-env (car *vm-tier1-upcall-glob-env*))
                   (fuel-box (car *vm-tier1-upcall-fuel-box*)))
               (cond
                 ((vm-closure? callee)
                  (vm-apply-closure-0 callee glob-env fuel-box))
                 ((procedure? callee)
                  (callee))
                 (else
                  (error "proteus-vm: attempt to call non-procedure" callee)))))))
      (set-car! *vm-tier1-upcall-depth* d)
      res)))

(define (%vm-tier1-upcall-slow-1 callee a0)
  (if (car *vm-tier1-track-stats*)
      (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1)))
  (if (car *proteus-fuel-limit*) (%vm-consume-request-fuel!))
  (let ((d (car *vm-tier1-upcall-depth*))
        (max-d (vm-get-max-call-depth)))
    (if (>= d max-d)
        (error "proteus-vm: call stack depth limit exceeded" max-d))
    (set-car! *vm-tier1-upcall-depth* (+ d 1))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-depth* d)
                       (raise ex)))
             (let ((glob-env (car *vm-tier1-upcall-glob-env*))
                   (fuel-box (car *vm-tier1-upcall-fuel-box*)))
               (cond
                 ((vm-closure? callee)
                  (vm-apply-closure-1 callee a0 glob-env fuel-box))
                 ((procedure? callee)
                  (callee (%vm-export-arg a0 glob-env fuel-box)))
                 (else
                  (error "proteus-vm: attempt to call non-procedure" callee)))))))
      (set-car! *vm-tier1-upcall-depth* d)
      res)))

(define (%vm-tier1-upcall-slow-2 callee a0 a1)
  (if (car *vm-tier1-track-stats*)
      (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1)))
  (if (car *proteus-fuel-limit*) (%vm-consume-request-fuel!))
  (let ((d (car *vm-tier1-upcall-depth*))
        (max-d (vm-get-max-call-depth)))
    (if (>= d max-d)
        (error "proteus-vm: call stack depth limit exceeded" max-d))
    (set-car! *vm-tier1-upcall-depth* (+ d 1))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-depth* d)
                       (raise ex)))
             (let ((glob-env (car *vm-tier1-upcall-glob-env*))
                   (fuel-box (car *vm-tier1-upcall-fuel-box*)))
               (cond
                 ((vm-closure? callee)
                  (vm-apply-closure-2 callee a0 a1 glob-env fuel-box))
                 ((procedure? callee)
                  (callee (%vm-export-arg a0 glob-env fuel-box)
                          (%vm-export-arg a1 glob-env fuel-box)))
                 (else
                  (error "proteus-vm: attempt to call non-procedure" callee)))))))
      (set-car! *vm-tier1-upcall-depth* d)
      res)))

(define (%vm-tier1-upcall-slow-3 callee a0 a1 a2)
  (if (car *vm-tier1-track-stats*)
      (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1)))
  (if (car *proteus-fuel-limit*) (%vm-consume-request-fuel!))
  (let ((d (car *vm-tier1-upcall-depth*))
        (max-d (vm-get-max-call-depth)))
    (if (>= d max-d)
        (error "proteus-vm: call stack depth limit exceeded" max-d))
    (set-car! *vm-tier1-upcall-depth* (+ d 1))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-depth* d)
                       (raise ex)))
             (let ((glob-env (car *vm-tier1-upcall-glob-env*))
                   (fuel-box (car *vm-tier1-upcall-fuel-box*)))
               (cond
                 ((vm-closure? callee)
                  (vm-apply-closure-3 callee a0 a1 a2 glob-env fuel-box))
                 ((procedure? callee)
                  (callee (%vm-export-arg a0 glob-env fuel-box)
                          (%vm-export-arg a1 glob-env fuel-box)
                          (%vm-export-arg a2 glob-env fuel-box)))
                 (else
                  (error "proteus-vm: attempt to call non-procedure" callee)))))))
      (set-car! *vm-tier1-upcall-depth* d)
      res)))

(define (%vm-tier1-upcall-0 callee)
  (if (car *vm-tier1-upcall-has-fuel?*)
      (let* ((fb (car *vm-tier1-upcall-fuel-box*))
             (f (- (car fb) 1)))
        (if (<= f 0)
            (begin
              (set-car! fb 0)
              (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
            (set-car! fb f))))
  (if (and (vm-closure? callee) (not (car *proteus-fuel-limit*)))
      (let* ((cproto (vm-closure-proto callee))
             (t1 (vm-proto-tier1-entry cproto)))
        (if (and (vector? t1)
                 (not (vector-ref t1 3))
                 (not (vm-proto-rest? cproto))
                 (= (vm-proto-arity cproto) 0))
            (begin
              (if (= (vector-length t1) 6)
                  (%vm-tier1-store-caps! (vector-ref t1 2) 0 (vector-ref t1 5) (vm-closure-env callee)))
              (if (car *vm-tier1-track-stats*)
                  (begin
                    (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1))
                    (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                    (if (eq? (vm-proto-tier-level cproto) 2)
                        (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
              (%jit-call-raw1 (vector-ref t1 0) (vector-ref t1 1)))
            (%vm-tier1-upcall-slow-0 callee)))
      (%vm-tier1-upcall-slow-0 callee)))

(define (%vm-tier1-upcall-1 callee a0)
  (if (car *vm-tier1-upcall-has-fuel?*)
      (let* ((fb (car *vm-tier1-upcall-fuel-box*))
             (f (- (car fb) 1)))
        (if (<= f 0)
            (begin
              (set-car! fb 0)
              (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
            (set-car! fb f))))
  (if (and (vm-closure? callee) (not (car *proteus-fuel-limit*)))
      (let* ((cproto (vm-closure-proto callee))
             (t1 (vm-proto-tier1-entry cproto)))
        (if (and (vector? t1)
                 (not (vector-ref t1 3))
                 (not (vm-proto-rest? cproto))
                 (= (vm-proto-arity cproto) 1))
            (let ((arg-buf (vector-ref t1 2)))
              (%raw-store! arg-buf 0 a0)
              (if (= (vector-length t1) 6)
                  (%vm-tier1-store-caps! arg-buf 1 (vector-ref t1 5) (vm-closure-env callee)))
              (if (car *vm-tier1-track-stats*)
                  (begin
                    (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1))
                    (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                    (if (eq? (vm-proto-tier-level cproto) 2)
                        (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
              (%jit-call-raw1 (vector-ref t1 0) (vector-ref t1 1)))
            (%vm-tier1-upcall-slow-1 callee a0)))
      (%vm-tier1-upcall-slow-1 callee a0)))

(define (%vm-tier1-upcall-2 callee a0 a1)
  (if (car *vm-tier1-upcall-has-fuel?*)
      (let* ((fb (car *vm-tier1-upcall-fuel-box*))
             (f (- (car fb) 1)))
        (if (<= f 0)
            (begin
              (set-car! fb 0)
              (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
            (set-car! fb f))))
  (if (and (vm-closure? callee) (not (car *proteus-fuel-limit*)))
      (let* ((cproto (vm-closure-proto callee))
             (t1 (vm-proto-tier1-entry cproto)))
        (if (and (vector? t1)
                 (not (vector-ref t1 3))
                 (not (vm-proto-rest? cproto))
                 (= (vm-proto-arity cproto) 2))
            (let ((arg-buf (vector-ref t1 2)))
              (%raw-store! arg-buf 0 a0)
              (%raw-store! arg-buf 8 a1)
              (if (= (vector-length t1) 6)
                  (%vm-tier1-store-caps! arg-buf 2 (vector-ref t1 5) (vm-closure-env callee)))
              (if (car *vm-tier1-track-stats*)
                  (begin
                    (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1))
                    (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                    (if (eq? (vm-proto-tier-level cproto) 2)
                        (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
              (%jit-call-raw1 (vector-ref t1 0) (vector-ref t1 1)))
            (%vm-tier1-upcall-slow-2 callee a0 a1)))
      (%vm-tier1-upcall-slow-2 callee a0 a1)))

(define (%vm-tier1-upcall-3 callee a0 a1 a2)
  (if (car *vm-tier1-upcall-has-fuel?*)
      (let* ((fb (car *vm-tier1-upcall-fuel-box*))
             (f (- (car fb) 1)))
        (if (<= f 0)
            (begin
              (set-car! fb 0)
              (error "proteus-vm: fuel limit exceeded" *vm-default-fuel*))
            (set-car! fb f))))
  (if (and (vm-closure? callee) (not (car *proteus-fuel-limit*)))
      (let* ((cproto (vm-closure-proto callee))
             (t1 (vm-proto-tier1-entry cproto)))
        (if (and (vector? t1)
                 (not (vector-ref t1 3))
                 (not (vm-proto-rest? cproto))
                 (= (vm-proto-arity cproto) 3))
            (let ((arg-buf (vector-ref t1 2)))
              (%raw-store! arg-buf 0 a0)
              (%raw-store! arg-buf 8 a1)
              (%raw-store! arg-buf 16 a2)
              (if (= (vector-length t1) 6)
                  (%vm-tier1-store-caps! arg-buf 3 (vector-ref t1 5) (vm-closure-env callee)))
              (if (car *vm-tier1-track-stats*)
                  (begin
                    (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1))
                    (set-car! *vm-tier1-dispatches* (+ (car *vm-tier1-dispatches*) 1))
                    (if (eq? (vm-proto-tier-level cproto) 2)
                        (set-car! *vm-tier2-dispatches* (+ (car *vm-tier2-dispatches*) 1)))))
              (%jit-call-raw1 (vector-ref t1 0) (vector-ref t1 1)))
            (%vm-tier1-upcall-slow-3 callee a0 a1 a2)))
      (%vm-tier1-upcall-slow-3 callee a0 a1 a2)))

(define (%vm-tier1-upcall-n callee args)
  (%vm-tier1-upcall-check-fuel!)
  (if (car *vm-tier1-track-stats*)
      (set-car! *vm-tier1-upcalls* (+ (car *vm-tier1-upcalls*) 1)))
  (if (car *proteus-fuel-limit*) (%vm-consume-request-fuel!))
  (let ((d (car *vm-tier1-upcall-depth*))
        (max-d (vm-get-max-call-depth)))
    (if (>= d max-d)
        (error "proteus-vm: call stack depth limit exceeded" max-d))
    (set-car! *vm-tier1-upcall-depth* (+ d 1))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-depth* d)
                       (raise ex)))
             (let ((glob-env (car *vm-tier1-upcall-glob-env*))
                   (fuel-box (car *vm-tier1-upcall-fuel-box*)))
               (cond
                 ((vm-closure? callee)
                  (vm-apply-closure callee args glob-env fuel-box))
                 ((procedure? callee)
                  (apply callee
                         (let xloop ((xs args) (acc '()))
                           (if (null? xs)
                               (reverse acc)
                               (xloop (cdr xs)
                                      (cons (%vm-export-arg (car xs) glob-env fuel-box)
                                            acc))))))
                 (else
                  (error "proteus-vm: attempt to call non-procedure" callee)))))))
      (set-car! *vm-tier1-upcall-depth* d)
      res)))

(define (%vm-exec-ubc-entries! entries glob-env fuel verify-only?)
  (if (not verify-only?)
      (%eval-set-foreign-apply-hook!
       (lambda (proc args)
         (if (vm-closure? proc)
             (vm-apply-closure proc args glob-env (cons fuel '()))
             (error "proteus-vm: not a procedure" proc)))))
  (let ((res
         (guard (ex (else
                     (%eval-set-foreign-apply-hook! #f)
                     (raise ex)))
           (let loop ((es entries) (last-res (if #f #f)))
             (if (null? es)
                 last-res
                 (let ((e (car es)))
                   (if verify-only?
                       (loop (cdr es) 'VERIFIED)
                       (let ((v (if (eq? (car e) 'bc)
                                    (vm-run (cdr e) glob-env fuel)
                                    (eval (cdr e) glob-env))))
                         (loop (cdr es) v)))))))))
    (%eval-set-foreign-apply-hook! #f)
    res))

(define (%vm-run-core proto glob-env fuel)
  (let ((chk (verify-bytecode-proto proto)))
    (if (not (car chk))
        (error (cadr chk) (vm-proto-name proto))))
  (let* ((fuel-box (cons fuel '()))
         (num-locals (vm-proto-num-locals proto))
         (init-env (if (= num-locals 0)
                       '()
                       (cons (make-vector num-locals #f) '())))
         (prev-ge (car *vm-tier1-upcall-glob-env*))
         (prev-fb (car *vm-tier1-upcall-fuel-box*))
         (prev-hf (car *vm-tier1-upcall-has-fuel?*)))
    (set-car! *vm-tier1-upcall-glob-env* glob-env)
    (set-car! *vm-tier1-upcall-fuel-box* fuel-box)
    (set-car! *vm-tier1-upcall-has-fuel?* (if fuel #t #f))
    (let ((res
           (guard (ex (else
                       (set-car! *vm-tier1-upcall-glob-env* prev-ge)
                       (set-car! *vm-tier1-upcall-fuel-box* prev-fb)
                       (set-car! *vm-tier1-upcall-has-fuel?* prev-hf)
                       (raise ex)))
             (vm-execute-proto-with-env proto init-env glob-env fuel-box))))
      (set-car! *vm-tier1-upcall-glob-env* prev-ge)
      (set-car! *vm-tier1-upcall-fuel-box* prev-fb)
      (set-car! *vm-tier1-upcall-has-fuel?* prev-hf)
      res)))

(define vm-run
  (case-lambda
    ((proto glob-env) (%vm-run-core proto glob-env *vm-default-fuel*))
    ((proto glob-env fuel) (%vm-run-core proto glob-env fuel))))
