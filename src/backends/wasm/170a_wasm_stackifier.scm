;;; =======================================================================
;;; Proteus Backend: Native Wasm32 Stackifier & Binary Buffer Helpers
;;; Path: src/backends/wasm/170a_wasm_stackifier.scm
;;; Conforms to DSN-33-14 §4.2 & Issue #1141
;;;
;;; Reuses pure-Scheme LEB128 / bytevector primitives from
;;; src/backends/common/wasm_linker.scm. Converts arbitrary LIR CFGs
;;; (reducible or irreducible) into structured WebAssembly dispatch loops.
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Safe Signed LEB128, Name/Vector Encoding & Growable Byte Buffer
;;; -----------------------------------------------------------------------

(define *wasm-u32-mod* 4294967296)
(define *wasm-i32-half* 2147483648)
(define *wasm-u64-mod* 18446744073709551616)
(define *wasm-i64-half* 9223372036854775808)

;; Proteus Scheme immediate / heap value tags (SSOT for Wasm32 backend)
(define *wasm-val-true*   111)
(define *wasm-val-false*  47)
(define *wasm-val-eof*    79)
(define *wasm-val-void*   31)
(define *wasm-tag-char*   14)
(define *wasm-tag-string* 3)

(define (%wasm-normalize-i32 n)
  (let ((u (modulo n *wasm-u32-mod*)))
    (if (>= u *wasm-i32-half*)
        (- u *wasm-u32-mod*)
        u)))

(define (%wasm-normalize-i64 n)
  (let ((u (modulo n *wasm-u64-mod*)))
    (if (>= u *wasm-i64-half*)
        (- u *wasm-u64-mod*)
        u)))

(define (%wasm-encode-sleb128-i32 n)
  (%wasm-encode-sleb128 (%wasm-normalize-i32 n)))

(define (%wasm-encode-sleb128-i64 n)
  (%wasm-encode-sleb128 (%wasm-normalize-i64 n)))

(define (%wasm-encode-name s)
  (let ((sbv (%wasm-string->bv s)))
    (%wasm-bv-concat-list
     (list (%wasm-encode-uleb128 (bytevector-length sbv))
           sbv))))

(define (%wasm-encode-vec bvs)
  (%wasm-bv-concat-list
   (cons (%wasm-encode-uleb128 (length bvs)) bvs)))

;; Growable buffer: #(rev-chunks rev-pending-bytes byte-len)
(define (%wasm-make-buf)
  (vector '() '() 0))

(define (%wasm-buf-len buf)
  (vector-ref buf 2))

(define (%wasm-buf-flush-pending! buf)
  (let ((pend (vector-ref buf 1)))
    (if (pair? pend)
        (begin
          (vector-set! buf 0 (cons (%wasm-bytes->bv (reverse pend)) (vector-ref buf 0)))
          (vector-set! buf 1 '())))))

(define (%wasm-buf-u8! buf b)
  (vector-set! buf 1 (cons (modulo b 256) (vector-ref buf 1)))
  (vector-set! buf 2 (+ (vector-ref buf 2) 1)))

(define (%wasm-buf-bytes! buf xs)
  (let loop ((rs xs))
    (if (pair? rs)
        (begin
          (%wasm-buf-u8! buf (car rs))
          (loop (cdr rs))))))

(define (%wasm-buf-bv! buf bv)
  (let ((n (bytevector-length bv)))
    (if (> n 0)
        (begin
          (%wasm-buf-flush-pending! buf)
          (vector-set! buf 0 (cons bv (vector-ref buf 0)))
          (vector-set! buf 2 (+ (vector-ref buf 2) n))))))

(define (%wasm-buf-uleb! buf n)
  (if (< n 0)
      (error "wasm-backend: negative value passed to uleb128 encoder (CWE-190)" n)
      (%wasm-buf-bv! buf (%wasm-encode-uleb128 n))))

(define (%wasm-buf-uleb5! buf n)
  (let loop ((v (if (< n 0) 0 n)) (i 0))
    (if (= i 4)
        (%wasm-buf-u8! buf (modulo v 128))
        (begin
          (%wasm-buf-u8! buf (+ (modulo v 128) 128))
          (loop (quotient v 128) (+ i 1))))))

(define (%wasm-buf-sleb64-10! buf n)
  (let ((u (modulo n *wasm-u64-mod*)))
    (let loop ((v u) (i 0))
      (if (= i 9)
          (%wasm-buf-u8! buf (let ((top (modulo v 2)))
                               (if (< (%wasm-normalize-i64 n) 0) (+ top 126) top)))
          (begin
            (%wasm-buf-u8! buf (+ (modulo v 128) 128))
            (loop (quotient v 128) (+ i 1)))))))

(define (%wasm-buf-sleb32! buf n)
  (%wasm-buf-bv! buf (%wasm-encode-sleb128-i32 n)))

(define (%wasm-buf-sleb64! buf n)
  (%wasm-buf-bv! buf (%wasm-encode-sleb128-i64 n)))

(define (%wasm-buf-u32-le! buf n)
  (let ((u (modulo n *wasm-u32-mod*)))
    (%wasm-buf-u8! buf (modulo u 256))
    (%wasm-buf-u8! buf (modulo (quotient u 256) 256))
    (%wasm-buf-u8! buf (modulo (quotient u 65536) 256))
    (%wasm-buf-u8! buf (modulo (quotient u 16777216) 256))))

(define (%wasm-buf-u64-le! buf n)
  (let ((u (modulo n *wasm-u64-mod*)))
    (%wasm-buf-u32-le! buf (modulo u *wasm-u32-mod*))
    (%wasm-buf-u32-le! buf (quotient u *wasm-u32-mod*))))

(define (%wasm-buf->bv buf)
  (%wasm-buf-flush-pending! buf)
  (%wasm-bv-concat-list (reverse (vector-ref buf 0))))

;;; -----------------------------------------------------------------------
;;; 2. LIR CFG Flattening & Basic Block Extraction
;;; -----------------------------------------------------------------------

(define (%wasm-flatten-insts insts)
  (let ((out-box (cons '() '())))
    (let ((emit-one! (lambda (x) (set-car! out-box (cons x (car out-box))))))
      (let walk ((xs insts))
        (if (pair? xs)
            (let ((inst (car xs)))
              (if (pair? inst)
                  (let ((op (car inst)))
                    (cond
                      ((eq? op '%loc) #f)
                      ((eq? op '%label)
                       (emit-one! (list '%block-start (cadr inst) '())))
                      ((eq? op '%block)
                       (emit-one! (list '%block-start (cadr inst) (caddr inst)))
                       (walk (cdddr inst)))
                      (else
                       (emit-one! inst)))))
              (walk (cdr xs)))))
      (reverse (car out-box)))))

(define (%wasm-partition-blocks flat-insts)
  ;; Returns (list blocks label->idx label->params)
  ;; Each block is (list idx lbl params insts)
  (let ((blocks-box (cons '() '()))
        (lbl-idx-box (cons '() '()))
        (lbl-params-box (cons '() '()))
        (cur-lbl-box (cons #f '()))
        (cur-params-box (cons '() '()))
        (cur-insts-box (cons '() '()))
        (next-idx-box (cons 0 '())))
    (let ((flush!
           (lambda ()
             (if (car cur-lbl-box)
                 (let ((idx (car next-idx-box))
                       (lbl (car cur-lbl-box))
                       (ps  (car cur-params-box))
                       (is  (reverse (car cur-insts-box))))
                   (set-car! blocks-box (cons (list idx lbl ps is) (car blocks-box)))
                   (set-car! lbl-idx-box (cons (cons lbl idx) (car lbl-idx-box)))
                   (set-car! lbl-params-box (cons (cons lbl ps) (car lbl-params-box)))
                   (set-car! next-idx-box (+ idx 1))
                   (set-car! cur-lbl-box #f)
                   (set-car! cur-params-box '())
                   (set-car! cur-insts-box '()))))))
      (let loop ((xs flat-insts))
        (if (pair? xs)
            (let ((inst (car xs)))
              (if (and (pair? inst) (eq? (car inst) '%block-start))
                  (begin
                    (flush!)
                    (set-car! cur-lbl-box (cadr inst))
                    (set-car! cur-params-box (caddr inst))
                    (set-car! cur-insts-box '()))
                  (begin
                    (if (not (car cur-lbl-box))
                        (begin
                          (set-car! cur-lbl-box '__wasm_entry)
                          (set-car! cur-params-box '())))
                    (set-car! cur-insts-box (cons inst (car cur-insts-box)))))
              (loop (cdr xs)))))
      (flush!)
      (if (null? (car blocks-box))
          (list (list (list 0 '__wasm_entry '() '()))
                '((__wasm_entry . 0))
                '((__wasm_entry)))
          (list (reverse (car blocks-box))
                (reverse (car lbl-idx-box))
                (reverse (car lbl-params-box)))))))

(define (%wasm-block-ends-with-terminator? insts)
  (if (null? insts)
      #f
      (let loop ((xs insts))
        (if (null? (cdr xs))
            (let ((last-inst (car xs)))
              (and (pair? last-inst)
                   (memq (car last-inst)
                         '(%return %jump %direct-jump %jump-if %switch %indirect-br %raise))))
            (loop (cdr xs))))))

(define (%wasm-inst-jumps-to-label? inst lbl)
  (and (pair? inst)
       (case (car inst)
         ((%jump %direct-jump) (eq? (cadr inst) lbl))
         ((%jump-if-false %jump-cond) (eq? (caddr inst) lbl))
         ((%jump-if-zero) (eq? (cadr inst) lbl))
         ((%jump-if)
          (or (eq? (caddr inst) lbl)
              (eq? (car (cdr (cdddr inst))) lbl)))
         ((%indirect-br)
          (let ((lbls (if (and (pair? (cddr inst)) (list? (caddr inst))) (caddr inst) '())))
            (if (memq lbl lbls) #t #f)))
         ((%switch)
          (let* ((def-lbl (caddr inst))
                 (has-def-args? (= (length inst) 5))
                 (cases (cond (has-def-args? (car (cddddr inst)))
                              ((pair? (cdddr inst)) (cadddr inst))
                              (else '()))))
            (or (eq? def-lbl lbl)
                (let cloop ((cs cases))
                  (if (null? cs)
                      #f
                      (or (eq? (cadar cs) lbl)
                          (cloop (cdr cs))))))))
         (else #f))))

(define (%wasm-list-take xs k)
  (let loop ((cur xs) (i 0) (acc '()))
    (if (or (>= i k) (null? cur))
        (reverse acc)
        (loop (cdr cur) (+ i 1) (cons (car cur) acc)))))

(define (%wasm-list-drop xs k)
  (let loop ((cur xs) (i 0))
    (if (or (>= i k) (null? cur))
        cur
        (loop (cdr cur) (+ i 1)))))

(define (%wasm-insts-has-handler? insts)
  (let loop ((xs insts))
    (if (null? xs)
        #f
        (let ((it (car xs)))
          (if (and (pair? it) (eq? (car it) '%push-handler))
              #t
              (loop (cdr xs)))))))

(define (%wasm-single-block-simple? blocks)
  (if (not (= (length blocks) 1))
      #f
      (let* ((b0 (car blocks))
             (lbl (cadr b0))
             (insts (cadddr b0)))
        (if (%wasm-insts-has-handler? insts)
            #f
            (let loop ((xs insts))
              (if (null? xs)
                  #t
                  (if (%wasm-inst-jumps-to-label? (car xs) lbl)
                      #f
                      (loop (cdr xs)))))))))

(define (%wasm-match-hp-alloc-bytes xs)
  ;; Matches (%mov dst %hp) (%add dst tag) (%add %hp aligned) -> aligned | #f
  (and (pair? xs)
       (pair? (cdr xs))
       (pair? (cddr xs))
       (let ((i0 (car xs))
             (i1 (cadr xs))
             (i2 (caddr xs)))
         (and (pair? i0) (eq? (car i0) '%mov) (eq? (caddr i0) '%hp)
              (pair? i1) (eq? (car i1) '%add) (equal? (cadr i1) (cadr i0)) (integer? (caddr i1))
              (pair? i2) (eq? (car i2) '%add) (eq? (cadr i2) '%hp) (integer? (caddr i2)) (> (caddr i2) 0)
              (caddr i2)))))

(define (%wasm-emit-gc-precheck! buf ctx need-bytes)
  (if (%wasm-ctx-gc-enabled? ctx)
      (begin
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (if (> need-bytes 4096)
            (begin
              (%wasm-emit-i64-const! buf need-bytes)
              (%wasm-buf-u8! buf #x7C))) ; i64.add
        (%wasm-emit-gget! buf *wasm-g-gc-limit*)
        (%wasm-buf-u8! buf #x56) ; i64.gt_u
        (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if
        (%wasm-emit-i64-const! buf (%wasm-ctx-frame-size ctx))
        (%wasm-emit-helper-call! buf ctx *wasm-h-gc-collect*)
        (%wasm-buf-u8! buf #x0B))))

(define (%wasm-match-dynamic-hp-alloc xs)
  ;; Matches make-bytevector (4) / make-vector (5) 5-inst header emit AND
  ;; make-string (3) 9-inst header emit with pad_delta in bits [17:10] (Issue #1278).
  (and (pair? xs)
       (pair? (cdr xs))
       (pair? (cddr xs))
       (pair? (cdddr xs))
       (pair? (cddddr xs))
       (let ((i0 (list-ref xs 0))
             (i1 (list-ref xs 1))
             (i2 (list-ref xs 2))
             (i3 (list-ref xs 3))
             (i4 (list-ref xs 4)))
         (and (equal? i0 '(%mov %arg2 %ret))
              (equal? i1 '(%shl %arg2 16))
              (pair? i2) (eq? (car i2) '%bit-or) (eq? (cadr i2) '%arg2)
              (integer? (caddr i2)) (memv (caddr i2) '(3 4 5))
              (equal? i3 '(%shl %arg2 2))
              (or (equal? i4 '(%store %hp 0 %arg2))
                  (and (= (caddr i2) 3)
                       (equal? i4 '(%mov %tmp0 %ret))
                       (pair? (list-tail xs 5))
                       (let ((t5 (list-tail xs 5)))
                         (and (pair? (cdr t5))
                              (pair? (cddr t5))
                              (pair? (cdddr t5))
                              (equal? (list-ref t5 0) '(%sub %tmp0 %arg3))
                              (equal? (list-ref t5 1) '(%shl %tmp0 10))
                              (equal? (list-ref t5 2) '(%bit-or %arg2 %tmp0))
                              (equal? (list-ref t5 3) '(%store %hp 0 %arg2))))))))))

(define (%wasm-emit-gc-dynamic-precheck! buf ctx)
  (if (%wasm-ctx-gc-enabled? ctx)
      (begin
        ;; need = %ret + 16 (covers header + payload)
        (%wasm-emit-gget! buf *wasm-g-ret*)
        (%wasm-emit-i64-const! buf 16)
        (%wasm-buf-u8! buf #x7C) ; i64.add
        (%wasm-emit-lset! buf *wasm-loc-t0*)
        ;; If (hp + need < hp) || (hp + need > gc_limit), collect/grow with *wasm-rt-gc-need*
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-emit-lget! buf *wasm-loc-t0*)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-buf-u8! buf #x54) ; i64.lt_u (wrap)
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-emit-lget! buf *wasm-loc-t0*)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-emit-gget! buf *wasm-g-gc-limit*)
        (%wasm-buf-u8! buf #x56) ; i64.gt_u
        (%wasm-buf-u8! buf #x72) ; i32.or
        (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if
        (%wasm-emit-i32-const! buf *wasm-rt-gc-need*)
        (%wasm-emit-lget! buf *wasm-loc-t0*)
        (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00) ; i64.store
        (%wasm-emit-i64-const! buf (%wasm-ctx-frame-size ctx))
        (%wasm-emit-helper-call! buf ctx *wasm-h-gc-collect*)
        (%wasm-emit-i32-const! buf *wasm-rt-gc-need*)
        (%wasm-emit-i64-const! buf 0)
        (%wasm-buf-u8! buf #x37) (%wasm-buf-u8! buf #x00) (%wasm-buf-u8! buf #x00) ; clear
        ;; Fail-closed OOM guard (CWE-400/787)
        (%wasm-emit-gget! buf *wasm-g-ret*)
        (%wasm-emit-i64-const! buf 16)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-emit-lset! buf *wasm-loc-t0*)
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-emit-lget! buf *wasm-loc-t0*)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-buf-u8! buf #x54) ; end2 < hp
        (%wasm-emit-gget! buf *wasm-g-hp*)
        (%wasm-emit-lget! buf *wasm-loc-t0*)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-emit-gget! buf *wasm-g-from-space*)
        (%wasm-emit-gget! buf *wasm-g-semi-size*)
        (%wasm-buf-u8! buf #x7C)
        (%wasm-buf-u8! buf #x56) ; end2 > from_space + semi_size
        (%wasm-buf-u8! buf #x72)
        (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40)
        (%wasm-buf-u8! buf #x00) ; unreachable
        (%wasm-buf-u8! buf #x0B)
        (%wasm-buf-u8! buf #x0B))))

(define (%wasm-inst-reads-flags? inst)
  (and (pair? inst)
       (let ((op (car inst)))
         (or (eq? op '%jump-cond)
             (eq? op '%jump-if-zero)
             (eq? op '%set-boolean)
             (and (memq op '(%setb %setbe %seta %setae))
                  (= (length inst) 2))))))

(define (%wasm-inst-kills-flags? inst)
  (and (pair? inst)
       (memq (car inst)
             '(%cmp %raw-cmp %fcmp %return
               %direct-call %call-indirect %call-closure %dispatch-consumer
               %c-call %call-foreign %raise))))

(define (%wasm-block-reads-flags-at-entry? insts)
  (let loop ((xs insts))
    (cond
      ((null? xs) #f)
      ((%wasm-inst-reads-flags? (car xs)) #t)
      ((%wasm-inst-kills-flags? (car xs)) #f)
      (else (loop (cdr xs))))))

(define (%wasm-any-block-reads-flags-at-entry? blocks)
  (let loop ((bs blocks))
    (cond
      ((null? bs) #f)
      ((%wasm-block-reads-flags-at-entry? (cadddr (car bs))) #t)
      (else (loop (cdr bs))))))

(define (%wasm-flags-dead-after? rest any-entry-reader?)
  (let loop ((xs rest))
    (cond
      ((null? xs) (not any-entry-reader?))
      ((%wasm-inst-reads-flags? (car xs)) #f)
      ((%wasm-inst-kills-flags? (car xs)) #t)
      ((and (pair? (car xs)) (memq (caar xs) '(%jump %direct-jump %jump-if %switch %indirect-br)))
       (not any-entry-reader?))
      ((and (pair? (car xs)) (eq? (caar xs) '%jump-if-false))
       (if any-entry-reader?
           #f
           (loop (cdr xs))))
      (else (loop (cdr xs))))))

(define (%wasm-can-fuse-cmp? inst0 inst1 rest any-entry-reader?)
  (and (pair? inst0)
       (memq (car inst0) '(%cmp %raw-cmp))
       (pair? inst1)
       (or (and (eq? (car inst1) '%jump-cond) (%wasm-cc-cmp-opcode (cadr inst1)))
           (eq? (car inst1) '%jump-if-zero)
           (and (eq? (car inst1) '%set-boolean) (%wasm-cc-cmp-opcode (caddr inst1)))
           (and (memq (car inst1) '(%setb %setbe %seta %setae)) (= (length inst1) 2)))
       (not (and any-entry-reader? (memq (car inst1) '(%jump-cond %jump-if-zero))))
       (%wasm-flags-dead-after? rest any-entry-reader?)))

(define (%wasm-inst-invalidates-gc-budget? inst)
  (and (pair? inst)
       (let ((op (car inst)))
         (or (if (memq op '(%direct-call %call-indirect %call-closure %dispatch-consumer
                            %c-call %call-foreign %syscall %raise
                            %gc-check %gc-collect %alloc %alloc-array %alloc-bytes %alloc-string
                            %inline-asm))
                 #t #f)
             (and (pair? (cdr inst)) (eq? (cadr inst) '%hp))))))

(define (%wasm-simple-gpr? opnd)
  (and (symbol? opnd)
       (not (eq? opnd '%ret8))
       (not (%wasm-float-reg? opnd))
       (if (%wasm-reg->global-idx opnd) #t #f)))

(define (%wasm-alu-binop-opcode op)
  (case op
    ((%add %raw-add)   #x7C)
    ((%sub %raw-sub)   #x7D)
    ((%imul %raw-mul)  #x7E)
    ((%bit-and)        #x83)
    ((%bit-or)         #x84)
    ((%bit-xor)        #x85)
    ((%shl)            #x86)
    ((%sar)            #x87)
    ((%shr)            #x88)
    (else #f)))

(define (%wasm-opnd-free-of-reg? opnd reg)
  (cond
    ((pair? opnd)
     (and (%wasm-opnd-free-of-reg? (car opnd) reg)
          (%wasm-opnd-free-of-reg? (cdr opnd) reg)))
    ((eq? opnd reg) #f)
    ((and (eq? reg '%ret) (eq? opnd '%ret8)) #f)
    ((and (eq? reg '%ret8) (eq? opnd '%ret)) #f)
    (else #t)))

(define (%wasm-reg-dead-in-rest? reg rest)
  (let loop ((xs rest) (steps 4))
    (if (or (null? xs) (= steps 0))
        #f
        (let ((inst (car xs)))
          (if (not (pair? inst))
              #f
              (let ((op (car inst)))
                (cond
                  ((and (eq? op '%mov)
                        (= (length inst) 3)
                        (eq? (cadr inst) reg)
                        (%wasm-opnd-free-of-reg? (caddr inst) reg))
                   #t)
                  ((and (eq? op '%load)
                        (= (length inst) 4)
                        (eq? (cadr inst) reg)
                        (%wasm-opnd-free-of-reg? (caddr inst) reg)
                        (%wasm-opnd-free-of-reg? (cadddr inst) reg))
                   #t)
                  ((and (memq op '(%global-ref %lea))
                        (= (length inst) 3)
                        (eq? (cadr inst) reg))
                   #t)
                  ((and (eq? op '%mov)
                        (= (length inst) 3)
                        (%wasm-opnd-free-of-reg? (cadr inst) reg)
                        (%wasm-opnd-free-of-reg? (caddr inst) reg))
                   (loop (cdr xs) (- steps 1)))
                  ((and (memq op '(%load %store))
                        (= (length inst) 4)
                        (%wasm-opnd-free-of-reg? (cadr inst) reg)
                        (%wasm-opnd-free-of-reg? (caddr inst) reg)
                        (%wasm-opnd-free-of-reg? (cadddr inst) reg))
                   (loop (cdr xs) (- steps 1)))
                  (else #f))))))))

(define (%wasm-match-load-chain? xs)
  (and (pair? xs)
       (pair? (cdr xs))
       (let ((i0 (car xs))
             (i1 (cadr xs)))
         (and (pair? i0) (eq? (car i0) '%load) (= (length i0) 4)
              (let ((reg (cadr i0)))
                (and (%wasm-simple-gpr? reg)
                     (not (eq? reg '%hp))
                     (pair? i1) (eq? (car i1) '%load) (= (length i1) 4)
                     (eq? (cadr i1) reg)
                     (eq? (caddr i1) reg)
                     (integer? (cadddr i1))))))))

(define (%wasm-emit-block-insts! buf ctx insts dispatch-depth exit-depth any-entry-reader? init-gc-acc)
  (let iloop ((xs insts) (gc-acc init-gc-acc))
    (if (pair? xs)
        (let ((i0 (car xs)))
          (cond
            ;; 1. Fused %cmp + branch/set
            ((and (pair? (cdr xs))
                  (%wasm-can-fuse-cmp? i0 (cadr xs) (cddr xs) any-entry-reader?))
             (%wasm-emit-fused-cmp! buf ctx i0 (cadr xs) dispatch-depth 0)
             (iloop (cddr xs) gc-acc))

            ;; 2. Static alloc + Peephole A (always fuse when %hp alloc matches; gate precheck on GC)
            ((%wasm-match-hp-alloc-bytes xs)
             => (lambda (need)
                  (let* ((i1 (cadr xs))
                         (i2 (caddr xs))
                         (dst (cadr i0))
                         (tag (caddr i1))
                         (next-acc
                          (if (%wasm-ctx-gc-enabled? ctx)
                              (if (and gc-acc (<= need 4096) (<= (+ gc-acc need) 4096))
                                  (+ gc-acc need)
                                  (begin
                                    (%wasm-emit-gc-precheck! buf ctx need)
                                    (if (<= need 4096) need #f)))
                              gc-acc)))
                    (if (and (%wasm-simple-gpr? dst) (not (eq? dst '%hp)))
                        (begin
                          (%wasm-emit-gget! buf *wasm-g-hp*)
                          (if (not (= tag 0))
                              (begin
                                (%wasm-emit-i64-const! buf tag)
                                (%wasm-buf-u8! buf #x7C)))
                          (%wasm-emit-gset! buf (%wasm-reg->global-idx dst))
                          (%wasm-emit-gget! buf *wasm-g-hp*)
                          (%wasm-emit-i64-const! buf need)
                          (%wasm-buf-u8! buf #x7C)
                          (%wasm-emit-gset! buf *wasm-g-hp*))
                        (begin
                          (%wasm-emit-lir-inst! buf ctx i0 dispatch-depth exit-depth 0)
                          (%wasm-emit-lir-inst! buf ctx i1 dispatch-depth exit-depth 0)
                          (%wasm-emit-lir-inst! buf ctx i2 dispatch-depth exit-depth 0)))
                    (iloop (cdddr xs) next-acc))))

            ;; 3. Dynamic alloc GC precheck (MUST run before Peepholes B/C/D)
            ((and (%wasm-ctx-gc-enabled? ctx)
                  (%wasm-match-dynamic-hp-alloc xs))
             (%wasm-emit-gc-dynamic-precheck! buf ctx)
             (%wasm-emit-lir-inst! buf ctx i0 dispatch-depth exit-depth 0)
             (iloop (cdr xs) #f))

            ;; 4. Peephole B: Chained same-reg loads (%load r b1 o1; %load r r o2; ...)
            ((%wasm-match-load-chain? xs)
             (let ((reg (cadr i0)))
               (%wasm-emit-addr-base-i32! buf (caddr i0) (cadddr i0))
               (%wasm-emit-memop! buf #x29 (cadddr i0))
               (let cloop ((cur (cdr xs)))
                 (if (and (pair? cur)
                          (pair? (car cur))
                          (eq? (caar cur) '%load)
                          (= (length (car cur)) 4)
                          (eq? (cadar cur) reg)
                          (eq? (caddar cur) reg)
                          (integer? (cadddr (car cur))))
                     (let ((offk (cadddr (car cur))))
                       (%wasm-buf-u8! buf #xA7) ; i32.wrap_i64
                       (if (and (not (%wasm-inline-memarg-offset? offk))
                                (not (= offk 0)))
                           (begin
                             (%wasm-emit-i32-const! buf offk)
                             (%wasm-buf-u8! buf #x6A))) ; i32.add
                       (%wasm-emit-memop! buf #x29 offk)
                       (cloop (cdr cur)))
                     (begin
                       (%wasm-emit-gset! buf (%wasm-reg->global-idx reg))
                       (iloop cur gc-acc))))))

            ;; 5. Peephole C: Same-reg mov/load + ALU binop
            ((and (pair? (cdr xs))
                  (pair? i0)
                  (pair? (cadr xs))
                  (let ((i1 (cadr xs)))
                    (and (or (and (eq? (car i0) '%mov) (= (length i0) 3))
                             (and (eq? (car i0) '%load) (= (length i0) 4)))
                         (let ((reg (cadr i0)))
                           (and (%wasm-simple-gpr? reg)
                                (not (eq? reg '%hp))
                                (= (length i1) 3)
                                (eq? (cadr i1) reg)
                                (%wasm-alu-binop-opcode (car i1))
                                (let ((rhs (caddr i1)))
                                  (or (integer? rhs)
                                      (and (%wasm-simple-gpr? rhs)
                                           (not (eq? rhs reg))))))))))
             (let* ((i1 (cadr xs))
                    (reg (cadr i0))
                    (rhs (caddr i1))
                    (opcode (%wasm-alu-binop-opcode (car i1))))
               (if (eq? (car i0) '%mov)
                   (%wasm-emit-read-opnd! buf (caddr i0))
                   (begin
                     (%wasm-emit-addr-base-i32! buf (caddr i0) (cadddr i0))
                     (%wasm-emit-memop! buf #x29 (cadddr i0))))
               (%wasm-emit-read-opnd! buf rhs)
               (%wasm-buf-u8! buf opcode)
               (%wasm-emit-gset! buf (%wasm-reg->global-idx reg))
               (iloop (cddr xs) gc-acc)))

            ;; 6. Peephole D: Dead-reg copy propagation
            ((and (pair? (cdr xs))
                  (pair? i0)
                  (pair? (cadr xs))
                  (let ((i1 (cadr xs)))
                    (and (or (and (memq (car i0) '(%mov %global-ref %lea)) (= (length i0) 3))
                             (and (eq? (car i0) '%load) (= (length i0) 4)))
                         (let ((reg (cadr i0)))
                           (and (%wasm-simple-gpr? reg)
                                (not (eq? reg '%hp))
                                (eq? (car i1) '%mov)
                                (= (length i1) 3)
                                (eq? (caddr i1) reg)
                                (let ((dst (cadr i1)))
                                  (and (%wasm-simple-gpr? dst)
                                       (not (eq? dst '%hp))
                                       (not (eq? dst reg))))
                                (%wasm-reg-dead-in-rest? reg (cddr xs)))))))
             (let* ((i1 (cadr xs))
                    (dst (cadr i1)))
               (if (not (and (eq? (car i0) '%mov) (eq? (caddr i0) dst)))
                   (%wasm-emit-lir-inst! buf ctx (cons (car i0) (cons dst (cddr i0)))
                                         dispatch-depth exit-depth 0))
               (iloop (cddr xs) gc-acc)))

            ;; 7. Default fallback
            (else
             (%wasm-emit-lir-inst! buf ctx i0 dispatch-depth exit-depth 0)
             (iloop (cdr xs)
                    (if (%wasm-inst-invalidates-gc-budget? i0)
                        #f
                        gc-acc))))))))

(define (%wasm-emit-fn-prologue! buf ctx)
  (if (%wasm-ctx-has-exn? ctx)
      (begin
        (%wasm-emit-gget! buf *wasm-g-sp*)
        (%wasm-emit-lset! buf *wasm-loc-entry-sp*)))
  (if (and (%wasm-ctx-gc-enabled? ctx)
           (not (%wasm-ctx-is-gc-helper? ctx)))
      (%wasm-emit-gc-precheck! buf ctx 0)))

(define (%wasm-drop-last xs)
  (if (or (null? xs) (null? (cdr xs)))
      '()
      (cons (car xs) (%wasm-drop-last (cdr xs)))))

(define (%wasm-strip-fallthrough-jump insts cur-lbl next-lbl next-params)
  (if (and next-lbl
           (not (eq? next-lbl cur-lbl))
           (null? next-params)
           (pair? insts))
      (let loop ((xs insts))
        (if (null? (cdr xs))
            (let ((last-inst (car xs)))
              (if (and (pair? last-inst)
                       (memq (car last-inst) '(%jump %direct-jump))
                       (eq? (cadr last-inst) next-lbl)
                       (or (null? (cddr last-inst)) (null? (caddr last-inst))))
                  (%wasm-drop-last insts)
                  insts))
            (loop (cdr xs))))
      insts))

(define (%wasm-split-chunks blocks chunk-size)
  (let loop ((bs blocks) (lo 0) (acc '()))
    (if (null? bs)
        (reverse acc)
        (loop (%wasm-list-drop bs chunk-size)
              (+ lo chunk-size)
              (cons (cons lo (%wasm-list-take bs chunk-size)) acc)))))

(define (%wasm-emit-chunk-br-table! buf ctx chunk-blocks lo total-n
                                    base-dispatch-depth base-exit-depth
                                    any-entry-reader? is-last-chunk-in-br-table?)
  (let ((m (length chunk-blocks)))
    ;; Open m nested blocks ($b_{m-1} outer ... $b_0 inner)
    (let open-loop ((i 0))
      (if (< i m)
          (begin
            (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40)
            (open-loop (+ i 1)))))
    ;; Inner dispatch: local.get $pc [; i32.const lo; i32.sub]; br_table 0..m-1 default=m+base-exit-depth
    (%wasm-buf-u8! buf #x20) (%wasm-buf-uleb! buf 0)
    (if (> lo 0)
        (begin
          (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf lo)
          (%wasm-buf-u8! buf #x6B))) ; i32.sub
    (%wasm-buf-u8! buf #x0E) (%wasm-buf-uleb! buf m)
    (let tbl-loop ((k 0))
      (if (< k m)
          (begin
            (%wasm-buf-uleb! buf k)
            (tbl-loop (+ k 1)))))
    (%wasm-buf-uleb! buf (+ m base-exit-depth))
    ;; Emit each block j = 0 .. m-1 in chunk
    (let bb-loop ((bs chunk-blocks) (j 0))
      (if (pair? bs)
          (let* ((blk (car bs))
                 (cur-lbl (cadr blk))
                 (insts (cadddr blk))
                 (rem (- (- m 1) j))
                 (dispatch-depth (+ base-dispatch-depth rem))
                 (exit-depth (+ base-exit-depth rem))
                 (has-next-in-chunk? (< (+ j 1) m))
                 (next-lbl (if has-next-in-chunk? (cadr (cadr bs)) #f))
                 (next-params (if has-next-in-chunk? (caddr (cadr bs)) '()))
                 (eff-insts (if has-next-in-chunk?
                                (%wasm-strip-fallthrough-jump insts cur-lbl next-lbl next-params)
                                insts)))
            ;; Close $b_j
            (%wasm-buf-u8! buf #x0B)
            (%wasm-emit-block-insts! buf ctx eff-insts dispatch-depth exit-depth any-entry-reader? #f)
            (if (not (%wasm-block-ends-with-terminator? insts))
                (cond
                  (has-next-in-chunk?
                   ;; Fall straight through next end ($b_{j+1}) into block lo+j+1
                   #f)
                  ((< (+ lo m) total-n)
                   ;; Last block of non-final chunk: jump back to dispatch for next chunk
                   (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf (+ lo m))
                   (%wasm-buf-u8! buf #x21) (%wasm-buf-uleb! buf 0)
                   (%wasm-buf-u8! buf #x0C) (%wasm-buf-uleb! buf dispatch-depth))
                  (is-last-chunk-in-br-table?
                   ;; Very last block falls through loop $dispatch and block $exit
                   #f)
                  (else
                   (%wasm-buf-u8! buf #x0C) (%wasm-buf-uleb! buf exit-depth))))
            (bb-loop (cdr bs) (+ j 1)))))))

(define (%wasm-emit-chunk-tree! buf ctx chunks c-lo c-hi depth total-n any-entry-reader?)
  (let ((len (- c-hi c-lo)))
    (if (<= len 1)
        (let ((chunk (car chunks)))
          (%wasm-emit-chunk-br-table! buf ctx (cdr chunk) (car chunk) total-n
                                      depth (+ depth 1) any-entry-reader? #f))
        (let* ((half (quotient len 2))
               (mid (+ c-lo half))
               (left (%wasm-list-take chunks half))
               (right (%wasm-list-drop chunks half)))
          (%wasm-buf-u8! buf #x20) (%wasm-buf-uleb! buf 0)
          (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf 6)
          (%wasm-buf-u8! buf #x76) ; i32.shr_u
          (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf mid)
          (%wasm-buf-u8! buf #x49) ; i32.lt_u
          (%wasm-buf-u8! buf #x04) (%wasm-buf-u8! buf #x40) ; if
          (%wasm-emit-chunk-tree! buf ctx left c-lo mid (+ depth 1) total-n any-entry-reader?)
          (%wasm-buf-u8! buf #x05) ; else
          (%wasm-emit-chunk-tree! buf ctx right mid c-hi (+ depth 1) total-n any-entry-reader?)
          (%wasm-buf-u8! buf #x0B)))))

;;; -----------------------------------------------------------------------
;;; 3. Structured Control Flow Emitter (Single/2-Level Chunked br_table)
;;; -----------------------------------------------------------------------

(define (%wasm-emit-stackified-body! buf ctx blocks return-mode)
  (let ((n (length blocks))
        (any-entry-reader? (%wasm-any-block-reads-flags-at-entry? blocks)))
    (%wasm-emit-fn-prologue! buf ctx)
    (cond
      ((%wasm-single-block-simple? blocks)
       (let* ((b0 (car blocks))
              (insts (cadddr b0))
              (init-gc-acc (if (and (%wasm-ctx-gc-enabled? ctx)
                                    (not (%wasm-ctx-is-gc-helper? ctx)))
                               0 #f)))
         (%wasm-emit-block-insts! buf ctx insts #f #f any-entry-reader? init-gc-acc)
         (if (not (%wasm-block-ends-with-terminator? insts))
             (if (eq? return-mode 'i64-ret)
                 (begin
                   (%wasm-emit-gget! buf *wasm-g-ret*)
                   (%wasm-buf-u8! buf #x0F))))))
      ((> n 64)
       ;; 2-level chunked br_table (chunk=64) keeps V8 nesting <= 132 for n <= 4096
       (let* ((chunks (%wasm-split-chunks blocks 64))
              (m-chunks (length chunks)))
         (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf 0)
         (%wasm-buf-u8! buf #x21) (%wasm-buf-uleb! buf 0)
         (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40) ; block $exit
         (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x40) ; loop $dispatch
         (if (<= m-chunks 64)
             (begin
               (let open-loop ((i 0))
                 (if (< i m-chunks)
                     (begin
                       (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40)
                       (open-loop (+ i 1)))))
               (%wasm-buf-u8! buf #x20) (%wasm-buf-uleb! buf 0)
               (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf 6)
               (%wasm-buf-u8! buf #x76) ; i32.shr_u
               (%wasm-buf-u8! buf #x0E) (%wasm-buf-uleb! buf m-chunks)
               (let tbl-loop ((k 0))
                 (if (< k m-chunks)
                     (begin
                       (%wasm-buf-uleb! buf k)
                       (tbl-loop (+ k 1)))))
               (%wasm-buf-uleb! buf (+ m-chunks 1))
               (let chunk-loop ((cs chunks) (c 0))
                 (if (pair? cs)
                     (let ((chunk (car cs)))
                       (%wasm-buf-u8! buf #x0B) ; close $c_c
                       (%wasm-emit-chunk-br-table! buf ctx (cdr chunk) (car chunk) n
                                                   (- (- m-chunks 1) c)
                                                   (- m-chunks c)
                                                   any-entry-reader?
                                                   (= (+ c 1) m-chunks))
                       (chunk-loop (cdr cs) (+ c 1))))))
             (%wasm-emit-chunk-tree! buf ctx chunks 0 m-chunks 0 n any-entry-reader?))
         (%wasm-buf-u8! buf #x0B) ; end $dispatch
         (%wasm-buf-u8! buf #x0B) ; end $exit
         (if (eq? return-mode 'i64-ret)
             (%wasm-emit-gget! buf *wasm-g-ret*))))
      (else
       ;; local.set $pc = 0
       (%wasm-buf-u8! buf #x41) (%wasm-buf-sleb32! buf 0)
       (%wasm-buf-u8! buf #x21) (%wasm-buf-uleb! buf 0)
       ;; block $exit (void)
       (%wasm-buf-u8! buf #x02) (%wasm-buf-u8! buf #x40)
       ;; loop $dispatch (void)
       (%wasm-buf-u8! buf #x03) (%wasm-buf-u8! buf #x40)
       (%wasm-emit-chunk-br-table! buf ctx blocks 0 n 0 1 any-entry-reader? #t)
       ;; Close $dispatch and $exit
       (%wasm-buf-u8! buf #x0B)
       (%wasm-buf-u8! buf #x0B)
       (if (eq? return-mode 'i64-ret)
           (%wasm-emit-gget! buf *wasm-g-ret*))))))
