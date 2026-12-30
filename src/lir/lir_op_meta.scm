;;; =======================================================================
;;; Proteus Canonical LIR Lightweight Opcode Metadata SSOT & Mark-and-Sweep
;;; Path: src/lir/lir_op_meta.scm
;;; Conforms to DSN-33-15 §6 (Phase D1), DSN-33-42 §2, and Issue #1402
;;;
;;; Lightweight, Wasm-slim-safe Single Source of Truth (SSOT) for all 172
;;; canonical LIR opcodes:
;;;   - :side-effect   pure | read-mem | write-mem | trap | call | control | barrier | meta
;;;   - :reads         operand-read descriptor (none | op1 | op2 | op3 | op1-op2 |
;;;                    op2-op3 | op3-op4 | op1-op2-var | op1-var | setcc-var |
;;;                    div-var | all-args)
;;;   - :writes        operand-write descriptor (none | op1 | op2 | op3 | op1-op2 |
;;;                    div-var | fixed-ret | fixed-arg2 | fixed-ret-arg2)
;;;   - :flags-effect  none | set-arith | set-logic | set-cmp | reads-flags |
;;;                    clobber | clobber-all
;;;   - :abi-resources list of (mem heap sp tls fregs flags io cc)
;;;
;;; Security (Fail-Closed):
;;;   - Unregistered/malformed opcodes and %inline-asm ALWAYS return
;;;     side-effect = 'barrier, flags-effect = 'clobber-all, and
;;;     abi-resources = *lir-abi-all-resources*.
;;;   - Trapping ops (%idiv, %udiv, %urem, %fdiv, %vdiv-f64x2, %raise,
;;;     %c-unreachable) are ALWAYS classified 'trap (never 'pure).
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only, binary + and * only
;;;   - Zero lexical set!, zero internal define, zero first-class car/cdr
;;;   - Zero Gauche deps, zero (scheme bitwise) deps (pure modulo hashing)
;;; =======================================================================

(define *lir-abi-all-resources* '(mem heap sp tls fregs flags io cc))
(define *lir-valid-side-effects* '(pure read-mem write-mem trap call control barrier meta))

(define *lir-osal-op-arity-table*
  '((%osal-io-open         . 3)
    (%osal-io-read         . 3)
    (%osal-io-write        . 3)
    (%osal-io-close        . 1)
    (%osal-clock-mono-ns   . 0)
    (%osal-net-socket      . 3)
    (%osal-net-bind-listen . 4)
    (%osal-net-accept      . 2)
    (%osal-net-connect     . 3)
    (%osal-poll-create     . 1)
    (%osal-poll-ctl        . 4)
    (%osal-poll-wait       . 4)
    (%osal-mmap            . 2)
    (%osal-munmap          . 2)))

(define (lir-osal-op? op)
  (if (and (symbol? op) (assq op *lir-osal-op-arity-table*)) #t #f))

(define (lir-osal-op-arity op)
  (let ((hit (if (symbol? op) (assq op *lir-osal-op-arity-table*) #f)))
    (if hit (cdr hit) #f)))

(define *lir-op-meta-list* (cons '() '()))

(define *lir-op-meta-buckets*
  (let ((v (make-vector 256)))
    (let loop ((i 0))
      (if (= i 256)
          v
          (begin
            (vector-set! v i '())
            (loop (+ i 1)))))))

(define (%lir-op-meta-bucket-idx op)
  (if (not (symbol? op))
      0
      (let* ((s (symbol->string op))
             (n (string-length s)))
        (if (< n 2)
            n
            (let* ((c1 (char->integer (string-ref s 1)))
                   (c2 (if (> n 2) (char->integer (string-ref s 2)) 0))
                   (cL (char->integer (string-ref s (- n 1)))))
              (modulo (+ (+ (* c1 33) (* c2 7))
                         (+ (* cL 17) n))
                      256))))))

(define (make-lir-op-meta name side-effect reads-mode writes-mode flags-effect abi-resources)
  (let ((v (make-vector 7)))
    (vector-set! v 0 'lir-op-meta)
    (vector-set! v 1 name)
    (vector-set! v 2 side-effect)
    (vector-set! v 3 reads-mode)
    (vector-set! v 4 writes-mode)
    (vector-set! v 5 flags-effect)
    (vector-set! v 6 abi-resources)
    v))

(define (lir-op-meta? x)
  (and (vector? x) (= (vector-length x) 7) (eq? (vector-ref x 0) 'lir-op-meta)))

(define (lir-op-meta-name m) (vector-ref m 1))
(define (lir-op-meta-side-effect m) (vector-ref m 2))
(define (lir-op-meta-reads-mode m) (vector-ref m 3))
(define (lir-op-meta-writes-mode m) (vector-ref m 4))
(define (lir-op-meta-flags-effect m) (vector-ref m 5))
(define (lir-op-meta-abi-resources m) (vector-ref m 6))

(define *lir-op-meta-initialized* (cons #f '()))

(define (%ensure-lir-op-meta-initialized!)
  (if (not (car *lir-op-meta-initialized*))
      (begin
        (set-car! *lir-op-meta-initialized* #t)
        (%init-all-lir-op-metas!))))

(define (register-lir-op-meta! m)
  (%ensure-lir-op-meta-initialized!)
  (if (not (lir-op-meta? m))
      (error "register-lir-op-meta!: expected lir-op-meta" m))
  (let* ((name (lir-op-meta-name m))
         (cur (car *lir-op-meta-list*))
         (filtered (let loop ((xs cur))
                     (cond
                       ((null? xs) '())
                       ((eq? (caar xs) name) (loop (cdr xs)))
                       (else (cons (car xs) (loop (cdr xs)))))))
         (bidx (%lir-op-meta-bucket-idx name))
         (bcur (vector-ref *lir-op-meta-buckets* bidx))
         (bfiltered (let bloop ((xs bcur))
                      (cond
                        ((null? xs) '())
                        ((eq? (caar xs) name) (bloop (cdr xs)))
                        (else (cons (car xs) (bloop (cdr xs))))))))
    (set-car! *lir-op-meta-list* (cons (cons name m) filtered))
    (vector-set! *lir-op-meta-buckets* bidx (cons (cons name m) bfiltered))
    m))

(define-syntax define-lir-op-meta
  (syntax-rules ()
    ((_ op side-effect reads-mode writes-mode flags-effect abi-resources)
     (register-lir-op-meta!
      (make-lir-op-meta 'op side-effect reads-mode writes-mode flags-effect abi-resources)))))

(define (lir-op-meta-lookup op)
  (%ensure-lir-op-meta-initialized!)
  (if (not (symbol? op))
      #f
      (let* ((bucket (vector-ref *lir-op-meta-buckets* (%lir-op-meta-bucket-idx op)))
             (entry (assq op bucket)))
        (if entry (cdr entry) #f))))

(define (lir-op-meta-registered? op)
  (if (lir-op-meta-lookup op) #t #f))

(define (all-lir-op-metas)
  (%ensure-lir-op-meta-initialized!)
  (map (lambda (e) (cdr e)) (reverse (car *lir-op-meta-list*))))

;;; -----------------------------------------------------------------------
;;; Query APIs (Fail-Closed on unknown / malformed / %inline-asm)
;;; -----------------------------------------------------------------------

(define (%lir-op-extract-op inst-or-op)
  (cond
    ((symbol? inst-or-op) inst-or-op)
    ((and (pair? inst-or-op) (symbol? (car inst-or-op))) (car inst-or-op))
    (else #f)))

(define (lir-op-side-effect inst-or-op)
  (let ((op (%lir-op-extract-op inst-or-op)))
    (cond
      ((or (not op) (eq? op '%inline-asm)) 'barrier)
      (else
       (let ((m (lir-op-meta-lookup op)))
         (if m (lir-op-meta-side-effect m) 'barrier))))))

(define (lir-op-pure? inst-or-op)
  (eq? (lir-op-side-effect inst-or-op) 'pure))

(define (lir-op-abi-resources inst-or-op)
  (let ((op (%lir-op-extract-op inst-or-op)))
    (cond
      ((or (not op) (eq? op '%inline-asm)) *lir-abi-all-resources*)
      (else
       (let ((m (lir-op-meta-lookup op)))
         (if m (lir-op-meta-abi-resources m) *lir-abi-all-resources*))))))

(define (lir-op-uses-resource? inst-or-op res)
  (if (memq res (lir-op-abi-resources inst-or-op)) #t #f))

(define (lir-op-meta-flags-effect-of inst-or-op)
  (let ((op (%lir-op-extract-op inst-or-op)))
    (cond
      ((or (not op) (eq? op '%inline-asm)) 'clobber-all)
      (else
       (let ((m (lir-op-meta-lookup op)))
         (if m (lir-op-meta-flags-effect m) 'clobber-all))))))

(define (lir-op-reads inst)
  (if (not (pair? inst))
      '()
      (let* ((op (car inst))
             (m (if (symbol? op) (lir-op-meta-lookup op) #f))
             (len (length inst)))
        (if (not m)
            (cdr inst)
            (case (lir-op-meta-reads-mode m)
              ((none) '())
              ((op1) (if (>= len 2) (list (cadr inst)) '()))
              ((op2) (if (>= len 3) (list (caddr inst)) '()))
              ((op3) (if (>= len 4) (list (cadddr inst)) '()))
              ((op1-op2)
               (cond
                 ((>= len 3) (list (cadr inst) (caddr inst)))
                 ((>= len 2) (list (cadr inst)))
                 (else '())))
              ((op2-op3)
               (cond
                 ((>= len 4) (list (caddr inst) (cadddr inst)))
                 ((>= len 3) (list (caddr inst)))
                 (else '())))
              ((op3-op4)
               (cond
                 ((>= len 5) (list (cadddr inst) (car (cddddr inst))))
                 ((>= len 4) (list (cadddr inst)))
                 (else '())))
              ((op1-op2-var)
               (cond
                 ((>= len 4) (list (caddr inst) (cadddr inst)))
                 ((>= len 3) (list (cadr inst) (caddr inst)))
                 ((>= len 2) (list (cadr inst)))
                 (else '())))
              ((op1-var)
               (cond
                 ((>= len 3) (list (caddr inst)))
                 ((>= len 2) (list (cadr inst)))
                 (else '())))
              ((setcc-var)
               (if (>= len 4) (list (caddr inst) (cadddr inst)) '()))
              ((div-var)
               (cond
                 ((>= len 4) (list (caddr inst) (cadddr inst)))
                 ((>= len 2) (list (cadr inst)))
                 (else '())))
              ((all-args) (cdr inst))
              (else (cdr inst)))))))

(define (lir-op-meta-writes inst)
  (if (not (pair? inst))
      '()
      (let* ((op (car inst))
             (m (if (symbol? op) (lir-op-meta-lookup op) #f))
             (len (length inst)))
        (if (not m)
            '()
            (case (lir-op-meta-writes-mode m)
              ((none) '())
              ((op1) (if (>= len 2) (list (cadr inst)) '()))
              ((op2) (if (>= len 3) (list (caddr inst)) '()))
              ((op3) (if (>= len 4) (list (cadddr inst)) '()))
              ((op1-op2)
               (cond
                 ((>= len 3) (list (cadr inst) (caddr inst)))
                 ((>= len 2) (list (cadr inst)))
                 (else '())))
              ((div-var)
               (if (>= len 4)
                   (list (cadr inst))
                   '(%ret %arg2)))
              ((fixed-ret) '(%ret))
              ((fixed-arg2) '(%arg2))
              ((fixed-ret-arg2) '(%ret %arg2))
              (else '()))))))

;;; -----------------------------------------------------------------------
;;; Generic Metadata-Driven Worklist Mark-and-Sweep Engine (LVN-Safe)
;;; -----------------------------------------------------------------------

(define (%lir-ms-hash-idx node)
  (cond
    ((symbol? node) (%lir-op-meta-bucket-idx node))
    ((integer? node) (modulo (if (< node 0) (- 0 node) node) 256))
    ((pair? node)
     (modulo (+ (* (%lir-ms-hash-idx (car node)) 31)
                (%lir-ms-hash-idx (cdr node)))
             256))
    (else 0)))

(define (%lir-ms-seen-add! tbl node)
  (let* ((b (%lir-ms-hash-idx node))
         (bucket (vector-ref tbl b)))
    (if (member node bucket)
        #f
        (begin
          (vector-set! tbl b (cons node bucket))
          #t))))

;; Purely functional worklist loop (queue passed as loop parameter for LVN safety).
;; Returns list of all reachable nodes (in reverse discovery order).
(define (lir-dce-mark-sweep-worklist seed-nodes neighbors-fn)
  (let ((seen-tbl (make-vector 256 '())))
    (let bfs ((queue seed-nodes) (visited '()))
      (if (null? queue)
          visited
          (let ((node (car queue))
                (rest (cdr queue)))
            (if (not (%lir-ms-seen-add! seen-tbl node))
                (bfs rest visited)
                (let ((nbrs (neighbors-fn node)))
                  (bfs (if (null? nbrs) rest (append nbrs rest))
                       (cons node visited)))))))))

;;; -----------------------------------------------------------------------
;;; Canonical 158 LIR Opcode Metadata Table (1:1 with lir_semantics.scm)
;;; Format: (define-lir-op-meta op side-effect reads writes flags abi-res)
;;; -----------------------------------------------------------------------

(define (%init-all-lir-op-metas!)
  ;; --- 3.1 Metadata & Control Flow (14) ---
  (define-lir-op-meta %nop            'meta    'none        'none           'none        '())
  (define-lir-op-meta %loc            'meta    'none        'none           'none        '())
  (define-lir-op-meta %label          'meta    'none        'none           'none        '())
  (define-lir-op-meta %block          'meta    'none        'none           'none        '())
  (define-lir-op-meta %jump           'control 'all-args    'none           'none        '())
  (define-lir-op-meta %jump-if-false  'control 'all-args    'none           'none        '())
  (define-lir-op-meta %jump-if        'control 'all-args    'none           'none        '())
  (define-lir-op-meta %jump-cond      'control 'none        'none           'reads-flags '(flags))
  (define-lir-op-meta %jump-if-zero   'control 'none        'none           'reads-flags '(flags))
  (define-lir-op-meta %direct-jump    'control 'none        'none           'none        '())
  (define-lir-op-meta %switch         'control 'all-args    'none           'none        '())
  (define-lir-op-meta %indirect-br    'control 'all-args    'none           'none        '())
  (define-lir-op-meta %return         'control 'op1         'none           'none        '())
  (define-lir-op-meta %ret            'control 'op1         'none           'none        '())

  ;; --- 3.2 Procedure Calls & ABI (7) ---
  (define-lir-op-meta %c-call             'call 'all-args 'none 'clobber-all '(mem flags))
  (define-lir-op-meta %call-foreign       'call 'all-args 'none 'clobber-all '(mem flags io))
  (define-lir-op-meta %call-indirect      'call 'all-args 'none 'clobber-all '(mem flags))
  (define-lir-op-meta %call-closure       'call 'all-args 'none 'clobber-all '(mem flags))
  (define-lir-op-meta %direct-call        'call 'all-args 'none 'clobber-all '(mem flags))
  (define-lir-op-meta %dispatch-consumer  'call 'all-args 'none 'clobber-all '(mem sp cc flags))
  (define-lir-op-meta %tail-call-closure  'call 'all-args 'none 'clobber-all '(mem flags))

  ;; --- 3.3 Data Transfer, Memory & Constants (16) ---
  (define-lir-op-meta %mov          'pure      'op2      'op1  'none '())
  (define-lir-op-meta %load         'read-mem  'op2-op3  'op1  'none '(mem))
  (define-lir-op-meta %store        'write-mem 'all-args 'none 'none '(mem))
  (define-lir-op-meta %load-byte-zx 'read-mem  'op2-op3  'op1  'none '(mem))
  (define-lir-op-meta %store-byte   'write-mem 'all-args 'none 'none '(mem))
  (define-lir-op-meta %load-typed   'read-mem  'op3      'op2  'none '(mem))
  (define-lir-op-meta %store-typed  'write-mem 'all-args 'none 'none '(mem))
  (define-lir-op-meta %push         'barrier   'op1      'none 'none '(mem sp))
  (define-lir-op-meta %pop          'barrier   'none     'op1  'none '(mem sp))
  (define-lir-op-meta %code-ref     'pure      'none     'op1  'none '())
  (define-lir-op-meta %str-ref      'pure      'none     'op1  'none '())
  (define-lir-op-meta %global-ref   'read-mem  'none     'op1  'none '(mem))
  (define-lir-op-meta %global-addr  'pure      'none     'op1  'none '())
  (define-lir-op-meta %c-tls-addr   'pure      'none     'op1  'none '(tls))
  (define-lir-op-meta %blockaddr    'pure      'none     'op1  'none '())
  (define-lir-op-meta %global-set!  'write-mem 'all-args 'none 'none '(mem))

  ;; --- 3.4 Arithmetic, Logic & Bitwise (32 + %c-bitop) ---
  (define-lir-op-meta %add          'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %raw-add      'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %sub          'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %raw-sub      'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %imul         'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %raw-mul      'pure 'op1-op2-var 'op1            'set-arith   '(flags))
  (define-lir-op-meta %neg          'pure 'op1-var     'op1            'set-arith   '(flags))
  (define-lir-op-meta %not          'pure 'op1-var     'op1            'none        '())
  (define-lir-op-meta %inc          'pure 'op1-var     'op1            'set-arith   '(flags))
  (define-lir-op-meta %cqo          'pure 'op1         'fixed-arg2     'none        '())
  (define-lir-op-meta %idiv         'trap 'all-args    'fixed-ret-arg2 'clobber-all '(flags))
  (define-lir-op-meta %udiv         'trap 'div-var     'div-var        'clobber-all '(flags))
  (define-lir-op-meta %urem         'trap 'div-var     'div-var        'clobber-all '(flags))
  (define-lir-op-meta %shl          'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %shr          'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %sar          'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %bit-and      'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %bit-or       'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %bit-xor      'pure 'op1-op2-var 'op1            'set-logic   '(flags))
  (define-lir-op-meta %cmp          'pure 'op1-op2     'none           'set-cmp     '(flags))
  (define-lir-op-meta %raw-cmp      'pure 'op1-op2     'none           'set-cmp     '(flags))
  (define-lir-op-meta %set-boolean  'pure 'none        'op1            'reads-flags '(flags))
  (define-lir-op-meta %add-overflow 'pure 'op3-op4     'op1-op2        'set-arith   '(flags))
  (define-lir-op-meta %sub-overflow 'pure 'op3-op4     'op1-op2        'set-arith   '(flags))
  (define-lir-op-meta %mul-overflow 'pure 'op3-op4     'op1-op2        'set-arith   '(flags))
  (define-lir-op-meta %setb         'pure 'setcc-var   'op1            'reads-flags '(flags))
  (define-lir-op-meta %setbe        'pure 'setcc-var   'op1            'reads-flags '(flags))
  (define-lir-op-meta %seta         'pure 'setcc-var   'op1            'reads-flags '(flags))
  (define-lir-op-meta %setae        'pure 'setcc-var   'op1            'reads-flags '(flags))
  (define-lir-op-meta %trunc        'pure 'op3         'op2            'none        '())
  (define-lir-op-meta %zext         'pure 'op3         'op2            'none        '())
  (define-lir-op-meta %sext         'pure 'op3         'op2            'none        '())
  (define-lir-op-meta %c-bitop      'pure 'op3         'op2            'clobber-all '(flags))

  ;; --- 3.5 Floating-Point & SSE2 / x87 f80 (37) ---
  (define-lir-op-meta %fmov               'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %fadd               'pure      'op1-op2-var 'op1  'none    '(fregs))
  (define-lir-op-meta %fsub               'pure      'op1-op2-var 'op1  'none    '(fregs))
  (define-lir-op-meta %fmul               'pure      'op1-op2-var 'op1  'none    '(fregs))
  (define-lir-op-meta %fdiv               'trap      'op1-op2-var 'op1  'none    '(fregs))
  (define-lir-op-meta %fcmp               'pure      'op1-op2     'none 'set-cmp '(fregs flags))
  (define-lir-op-meta %fneg               'pure      'op3         'op2  'none    '(fregs))
  (define-lir-op-meta %fpext              'pure      'op3         'op2  'none    '(fregs))
  (define-lir-op-meta %fptrunc            'pure      'op3         'op2  'none    '(fregs))
  (define-lir-op-meta %sitofp             'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %uitofp             'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %fptosi             'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %fptoui             'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %fcmp-oeq           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %fcmp-une           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %fcmp-olt           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %fcmp-ole           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %fcmp-ogt           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %fcmp-oge           'pure      'op2-op3     'op1  'set-cmp '(fregs flags))
  (define-lir-op-meta %bitcast-f64-to-i64 'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %bitcast-i64-to-f64 'pure      'op2         'op1  'none    '(fregs))
  (define-lir-op-meta %f80-from-f64       'write-mem 'op1-op2     'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-to-f64         'read-mem  'op2         'op1  'none    '(mem fregs))
  (define-lir-op-meta %f80-from-f32       'write-mem 'op1-op2     'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-to-f32         'read-mem  'op2         'op1  'none    '(mem fregs))
  (define-lir-op-meta %f80-from-i64       'write-mem 'op1-op2     'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-from-u64       'write-mem 'op1-op2     'none 'clobber '(mem fregs flags))
  (define-lir-op-meta %f80-to-i64         'read-mem  'op2         'op1  'clobber '(mem fregs flags))
  (define-lir-op-meta %f80-to-u64         'read-mem  'op2         'op1  'clobber '(mem fregs flags))
  (define-lir-op-meta %f80-add            'write-mem 'all-args    'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-sub            'write-mem 'all-args    'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-mul            'write-mem 'all-args    'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-div            'write-mem 'all-args    'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-neg            'write-mem 'op1-op2     'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-cmp            'read-mem  'op3-op4     'op2  'clobber '(mem fregs flags))
  (define-lir-op-meta %f80-ret-load       'read-mem  'op1         'none 'none    '(mem fregs))
  (define-lir-op-meta %f80-ret-store      'write-mem 'op1         'none 'none    '(mem fregs))

  ;; --- 3.5.1 128-bit Packed Vector SIMD (18) ---
  (define-lir-op-meta %vload-128       'read-mem  'op2      'op1  'none '(mem fregs))
  (define-lir-op-meta %vstore-128      'write-mem 'all-args 'none 'none '(mem fregs))
  (define-lir-op-meta %vmov-128        'pure      'op2      'op1  'none '(fregs))
  (define-lir-op-meta %vadd-f64x2      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vsub-f64x2      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vmul-f64x2      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vdiv-f64x2      'trap      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vadd-i32x4      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vsub-i32x4      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vadd-i64x2      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vsub-i64x2      'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vxor-128        'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vand-128        'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vor-128         'pure      'op1-op2  'op1  'none '(fregs))
  (define-lir-op-meta %vpack-f64x2     'pure      'op2-op3  'op1  'none '(fregs))
  (define-lir-op-meta %vextract-f64x2  'pure      'op2      'op1  'none '(fregs))
  (define-lir-op-meta %vsplat-i32x4    'pure      'op2      'op1  'none '(fregs))
  (define-lir-op-meta %vsplat-i64x2    'pure      'op2      'op1  'none '(fregs))

  ;; --- 3.6 Runtime, GC, Atomics, Inline-ASM, CC & Values (47) ---
  (define-lir-op-meta %syscall                'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-io-open           'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-io-read           'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-io-write          'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-io-close          'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-clock-mono-ns     'call      'all-args 'fixed-ret 'clobber-all '(mem flags))
  (define-lir-op-meta %osal-net-socket        'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-net-bind-listen   'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-net-accept        'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-net-connect       'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-poll-create       'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-poll-ctl          'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-poll-wait         'call      'all-args 'fixed-ret 'clobber-all '(mem io flags))
  (define-lir-op-meta %osal-mmap              'call      'all-args 'fixed-ret 'clobber-all '(mem flags))
  (define-lir-op-meta %osal-munmap            'call      'all-args 'fixed-ret 'clobber-all '(mem flags))
  (define-lir-op-meta %memory-fence           'barrier   'none     'none      'none        '(mem))
  (define-lir-op-meta %safepoint-poll         'barrier   'none     'none      'none        '(mem heap))
  (define-lir-op-meta %atomic-cas!            'barrier   'all-args 'op1       'set-cmp     '(mem flags))
  (define-lir-op-meta %c-atomic-load          'barrier   'all-args 'op2       'none        '(mem))
  (define-lir-op-meta %c-atomic-store         'barrier   'all-args 'none      'none        '(mem))
  (define-lir-op-meta %c-atomic-xchg          'barrier   'all-args 'op2       'none        '(mem))
  (define-lir-op-meta %c-atomic-cmpxchg       'barrier   'all-args 'op2       'clobber-all '(mem flags))
  (define-lir-op-meta %c-atomic-fetch-op      'barrier   'all-args 'op3       'clobber-all '(mem flags))
  (define-lir-op-meta %c-alloca               'barrier   'all-args 'op1       'clobber-all '(mem sp flags))
  (define-lir-op-meta %c-unreachable          'trap      'none     'none      'none        '())
  (define-lir-op-meta %c-sp-adjust            'barrier   'all-args 'none      'clobber-all '(sp flags))
  (define-lir-op-meta %inline-asm             'barrier   'all-args 'none      'clobber-all *lir-abi-all-resources*)
  (define-lir-op-meta %alloc                  'write-mem 'all-args 'op1       'none        '(mem heap))
  (define-lir-op-meta %alloc-stack            'barrier   'all-args 'op1       'none        '(mem sp))
  (define-lir-op-meta %managed-alloc          'write-mem 'all-args 'op1       'none        '(mem heap))
  (define-lir-op-meta %managed-alloc-stack    'barrier   'all-args 'op1       'none        '(mem sp))
  (define-lir-op-meta %managed-safepoint-poll 'barrier   'none     'none      'none        '(mem heap))
  (define-lir-op-meta %managed-write-barrier  'barrier   'all-args 'none      'none        '(mem heap))
  (define-lir-op-meta %managed-region-mark    'barrier   'all-args 'none      'none        '(mem heap))
  (define-lir-op-meta %managed-region-rewind  'barrier   'all-args 'none      'none        '(mem heap))
  (define-lir-op-meta %managed-box            'pure      'op3      'op2       'none        '())
  (define-lir-op-meta %managed-unbox          'pure      'op3      'op2       'none        '())
  (define-lir-op-meta %box-fixnum             'pure      'op2      'op1       'none        '())
  (define-lir-op-meta %unbox-fixnum           'pure      'op2      'op1       'none        '())
  (define-lir-op-meta %box-flonum             'write-mem 'op2      'op1       'none        '(mem heap fregs))
  (define-lir-op-meta %unbox-flonum           'read-mem  'op2      'op1       'none        '(mem fregs))
  (define-lir-op-meta %capture-cc             'barrier   'all-args 'none      'clobber-all '(mem sp cc flags))
  (define-lir-op-meta %push-handler           'barrier   'all-args 'none      'none        '(mem sp cc))
  (define-lir-op-meta %pop-handler            'barrier   'all-args 'none      'none        '(mem sp cc))
  (define-lir-op-meta %raise                  'trap      'none     'none      'clobber-all '(mem sp cc flags))
  (define-lir-op-meta %set-values-count       'barrier   'all-args 'none      'none        '(mem))
  (define-lir-op-meta %store-values-buf       'barrier   'all-args 'none      'none        '(mem sp)))
