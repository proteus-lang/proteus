;;; =======================================================================
;;; Pass 133d7: Cross-Language Polyglot LIR Leaf Inliner & Box/Unbox Elim
;;; Path: src/lir/133d7_polyglot_inline.scm
;;; Conforms to DSN-33-14 Phase F4 & Issue #1329.
;;; Inlines statically verified (callback #f) small pure-leaf C99 functions
;;; into Scheme callers in the unified Polyglot %lir-program, then cancels
;;; redundant temp-slot spills and fixnum/flonum box->unbox pairs.
;;; Excluded from WASM_CODEGEN_PREVIEW_SRCS (LIR_C99_OPT_PASSES only).
;;; =======================================================================

;; Stats vector: #(eligible-callees sites-inlined box-unbox-eliminated spill-elided)
(define *polyglot-inline-stats* (make-vector 4 0))

(define (reset-polyglot-inline-stats!)
  (vector-set! *polyglot-inline-stats* 0 0)
  (vector-set! *polyglot-inline-stats* 1 0)
  (vector-set! *polyglot-inline-stats* 2 0)
  (vector-set! *polyglot-inline-stats* 3 0)
  #t)

(define (polyglot-inline-stats)
  (list (cons 'eligible-callees (vector-ref *polyglot-inline-stats* 0))
        (cons 'sites-inlined (vector-ref *polyglot-inline-stats* 1))
        (cons 'box-unbox-eliminated (vector-ref *polyglot-inline-stats* 2))
        (cons 'spill-elided (vector-ref *polyglot-inline-stats* 3))))

(define (%pg-inl-stat-inc! idx)
  (vector-set! *polyglot-inline-stats* idx
               (+ (vector-ref *polyglot-inline-stats* idx) 1)))

(define (%pg-inl-sym-name x)
  (cond
    ((symbol? x) (symbol->string x))
    ((string? x) x)
    (else "")))

(define (%pg-inl-target-sym x)
  (cond
    ((symbol? x) x)
    ((string? x) (string->symbol x))
    (else #f)))

(define (%pg-inl-forbidden-op? op)
  (or (lir-osal-op? op)
      (memq op '(%direct-call %c-call %call-foreign %call-indirect %call-closure
                 %syscall %call %dispatch-consumer
                 %switch %indirect-br
                 %global-addr %c-tls-addr %code-ref %data-addr %string-addr %blockaddr
                 %inline-asm %raw-asm %alloca %push %pop
                 %push-handler %pop-handler %raise
                 %safepoint-poll %alloc %managed-alloc %alloc-stack %managed-alloc-stack))))

(define (%pg-inl-forbidden-dst? dst)
  (memq dst '(%hp %env %hlim %fp %sp %rsp %rbp)))

(define (%pg-inl-sp-offset-negative? inst)
  ;; Reject any positive or zero %sp offset (stack-passed / vararg reads).
  (if (not (pair? inst))
      #t
      (let ((op (car inst)))
        (cond
          ((and (memq op '(%load %load-byte-zx %load-byte-sx))
                (>= (length inst) 4)
                (eq? (caddr inst) '%sp)
                (integer? (cadddr inst)))
           (< (cadddr inst) 0))
          ((and (eq? op '%load-typed)
                (>= (length inst) 5)
                (eq? (cadddr inst) '%sp)
                (integer? (list-ref inst 4)))
           (< (list-ref inst 4) 0))
          ((and (memq op '(%store %store-byte))
                (>= (length inst) 4)
                (eq? (cadr inst) '%sp)
                (integer? (caddr inst)))
           (< (caddr inst) 0))
          ((and (eq? op '%store-typed)
                (>= (length inst) 5)
                (eq? (caddr inst) '%sp)
                (integer? (cadddr inst)))
           (< (cadddr inst) 0))
          (else #t)))))

(define (%pg-inl-has-loop? body)
  ;; Reject any backward jump (target label already defined at lower index).
  (let ((lbl-pos-box (cons '() '())))
    (let p1 ((xs body) (idx 0))
      (if (pair? xs)
          (let ((inst (car xs)))
            (if (and (pair? inst) (eq? (car inst) '%label) (pair? (cdr inst)))
                (set-car! lbl-pos-box (cons (cons (cadr inst) idx) (car lbl-pos-box))))
            (p1 (cdr xs) (+ idx 1)))))
    (let ((lbl-pos (car lbl-pos-box)))
      (let p2 ((xs body) (idx 0))
        (if (null? xs)
            #f
            (let ((inst (car xs)))
              (if (not (pair? inst))
                  (p2 (cdr xs) (+ idx 1))
                  (let* ((op (car inst))
                         (tgt (cond
                                ((and (memq op '(%jump %direct-jump %jump-if-zero))
                                      (pair? (cdr inst)))
                                 (cadr inst))
                                ((and (memq op '(%jump-cond %jump-if-false))
                                      (pair? (cdr inst)) (pair? (cddr inst)))
                                 (caddr inst))
                                (else #f)))
                         (hit (and tgt (assq tgt lbl-pos))))
                    (cond
                      ((and hit (<= (cdr hit) idx)) #t)
                      ((eq? op '%jump-if)
                       (let* ((tl (and (pair? (cdr inst)) (pair? (cddr inst)) (caddr inst)))
                              (el (cond ((= (length inst) 4) (cadddr inst))
                                        ((pair? (cddddr inst)) (car (cddddr inst)))
                                        (else #f)))
                              (th (and tl (assq tl lbl-pos)))
                              (eh (and el (assq el lbl-pos))))
                         (if (or (and th (<= (cdr th) idx))
                                 (and eh (<= (cdr eh) idx)))
                             #t
                             (p2 (cdr xs) (+ idx 1)))))
                      (else (p2 (cdr xs) (+ idx 1))))))))))))

(define (%pg-inl-analyze-leaf fn-form no-cb-syms)
  ;; Strictly accepts only (callback #f) C99 pure leaves:
  ;;   - <= 32 real instructions (excluding %loc / %label)
  ;;   - no calls, no loops, no varargs/positive-%sp reads, no asm/alloca/heap
  ;;   - does not write %hp/%env/%hlim/%fp/%sp
  ;; Returns (fn-sym min-off body) or #f.
  (if (not (and (pair? fn-form) (eq? (car fn-form) '%lir-function) (symbol? (cadr fn-form))))
      #f
      (let* ((fn-sym (cadr fn-form))
             (body-cl (assq 'body (cddr fn-form))))
        (if (or (not body-cl)
                (not (memq fn-sym no-cb-syms))
                (lir-inl-unsafe-call-sym? fn-sym))
            #f
            (let ((body (cdr body-cl)))
              (if (or (null? body)
                      (lir-has-nested-blocks? body)
                      (not (eq? (lir-decl-explicit-lang fn-form) 'c99))
                      (%pg-inl-has-loop? body))
                  #f
                  (let loop ((xs body) (real-cnt 0) (min-off 0) (has-ret? #f))
                    (cond
                      ((null? xs)
                       (if (and has-ret? (> real-cnt 0) (<= real-cnt 32))
                           (list fn-sym min-off body)
                           #f))
                      ((> real-cnt 32) #f)
                      (else
                       (let ((inst (car xs)))
                         (if (not (pair? inst))
                             #f
                             (let ((op (car inst)))
                               (cond
                                 ((memq op '(%loc %label))
                                  (loop (cdr xs) real-cnt min-off has-ret?))
                                 ((%pg-inl-forbidden-op? op) #f)
                                 ((not (%pg-inl-sp-offset-negative? inst)) #f)
                                 ((and (memq op '(%mov %add %raw-add %sub %raw-sub %imul %raw-mul
                                                  %bit-and %bit-or %bit-xor %shl %shr %sar
                                                  %lea %neg %load %load-byte-zx %load-byte-sx))
                                       (pair? (cdr inst))
                                       (%pg-inl-forbidden-dst? (cadr inst)))
                                  #f)
                                 ((and (eq? op '%return) (<= (length inst) 2))
                                  (loop (cdr xs) (+ real-cnt 1) min-off #t))
                                 ((and (memq op '(%store %store-byte))
                                       (>= (length inst) 4)
                                       (eq? (cadr inst) '%sp)
                                       (integer? (caddr inst)))
                                  (loop (cdr xs) (+ real-cnt 1) (min min-off (caddr inst)) has-ret?))
                                 ((and (eq? op '%store-typed)
                                       (>= (length inst) 5)
                                       (eq? (caddr inst) '%sp)
                                       (integer? (cadddr inst)))
                                  (loop (cdr xs) (+ real-cnt 1) (min min-off (cadddr inst)) has-ret?))
                                 (else
                                  (loop (cdr xs) (+ real-cnt 1) min-off has-ret?)))))))))))))))

(define (%pg-inl-has-cb-sync? inst)
  (and (pair? (cdddr inst))
       (pair? (cddddr inst))
       (let ((cb (car (cddddr inst))))
         (or (eq? cb #t)
             (and (pair? cb) (eq? (car cb) 'cb-sync))))))

(define (%pg-inl-followed-by-shadow-exit? rest)
  (let loop ((xs rest) (n 0))
    (cond
      ((or (null? xs) (>= n 3)) #f)
      ((and (pair? (car xs))
            (eq? (caar xs) '%c-call)
            (pair? (cdar xs))
            (string=? (%pg-inl-sym-name (cadar xs)) "proteus_ffi_shadow_exit"))
       #t)
      (else (loop (cdr xs) (+ n 1))))))

(define (%pg-inl-sp-load-count body off)
  (let loop ((xs body) (cnt 0))
    (if (null? xs)
        cnt
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) cnt)
              (let ((op (car inst)))
                (cond
                  ((and (memq op '(%load %load-byte-zx %load-byte-sx))
                        (>= (length inst) 4)
                        (eq? (caddr inst) '%sp)
                        (eqv? (cadddr inst) off))
                   (loop (cdr xs) (+ cnt 1)))
                  ((and (eq? op '%load-typed)
                        (>= (length inst) 5)
                        (eq? (cadddr inst) '%sp)
                        (eqv? (list-ref inst 4) off))
                   (loop (cdr xs) (+ cnt 1)))
                  (else (loop (cdr xs) cnt)))))))))

(define (%pg-inl-sp-store-count body off)
  (let loop ((xs body) (cnt 0))
    (if (null? xs)
        cnt
        (let ((inst (car xs)))
          (if (not (pair? inst))
              (loop (cdr xs) cnt)
              (let ((op (car inst)))
                (cond
                  ((and (memq op '(%store %store-byte))
                        (>= (length inst) 4)
                        (eq? (cadr inst) '%sp)
                        (eqv? (caddr inst) off))
                   (loop (cdr xs) (+ cnt 1)))
                  ((and (eq? op '%store-typed)
                        (>= (length inst) 5)
                        (eq? (caddr inst) '%sp)
                        (eqv? (cadddr inst) off))
                   (loop (cdr xs) (+ cnt 1)))
                  (else (loop (cdr xs) cnt)))))))))

(define (%pg-inl-safe-reg? r)
  (and (symbol? r)
       (memq r '(%rax %rdi %rsi %rdx %rcx %r8 %r9 %ret
                 %arg0 %arg1 %arg2 %arg3 %arg4 %arg5
                 %tmp0 %tmp1 %tmp2 %tmp3
                 %f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7))))

(define (%pg-inl-inst-blocks-forward? inst src)
  (if (not (pair? inst))
      #t
      (let ((op (car inst)))
        (cond
          ((eq? op '%loc) #f)
          ((or (lir-osal-op? op)
               (memq op '(%label %jump %direct-jump %jump-cond %jump-if-zero %jump-if-false
                          %jump-if %switch %indirect-br %return
                          %direct-call %c-call %call-foreign %call-indirect %call-closure
                          %syscall %call %dispatch-consumer
                          %inline-asm %raw-asm %alloca %push %pop
                          %push-handler %pop-handler %raise %safepoint-poll
                          %alloc %managed-alloc %alloc-stack %managed-alloc-stack)))
           #t)
          ((and (eq? op '%lea) (pair? (cdr inst))
                (or (eq? (cadr inst) src)
                    (memq '%sp (cdr inst))))
           #t)
          ((and (eq? op '%mov) (>= (length inst) 3)
                (or (eq? (cadr inst) src)
                    (eq? (cadr inst) '%sp)
                    (eq? (caddr inst) '%sp)))
           #t)
          ((and (eq? op '%load-typed) (>= (length inst) 4)
                (or (eq? (caddr inst) src) (eq? (caddr inst) '%sp)))
           #t)
          ((and (memq op '(%load %load-byte-zx %load-byte-sx %fmov
                           %add %raw-add %sub %raw-sub %imul %raw-mul
                           %bit-and %bit-or %bit-xor %shl %shr %sar %neg
                           %sitofp %fptosi %fpext %fptrunc %fadd %fsub %fmul %fdiv
                           %box-flonum %unbox-flonum))
                (pair? (cdr inst))
                (or (eq? (cadr inst) src) (eq? (cadr inst) '%sp)))
           #t)
          ((and (memq op '(%store %store-byte %store-typed))
                (memq '%sp (cdr inst)))
           ;; Allow disjoint %sp temp stores (sp-slot uniqueness already verified).
           #f)
          (else #t)))))

(define (%pg-inl-try-forward-load rest off src f64? max-win)
  ;; Scans up to max-win instructions for the unique matching load from %sp+off.
  ;; Returns (prefix-rev . (load-inst . after)) or #f.
  (let loop ((xs rest) (n 0) (pref '()))
    (if (or (null? xs) (>= n max-win))
        #f
        (let ((inst (car xs))
              (tail (cdr xs)))
          (cond
            ((and (not f64?)
                  (pair? inst) (eq? (car inst) '%load) (= (length inst) 4)
                  (eq? (caddr inst) '%sp) (eqv? (cadddr inst) off))
             (cons pref (cons inst tail)))
            ((and f64?
                  (pair? inst) (eq? (car inst) '%load-typed) (= (length inst) 5)
                  (eq? (cadr inst) 'f64) (eq? (cadddr inst) '%sp)
                  (eqv? (list-ref inst 4) off))
             (cons pref (cons inst tail)))
            ((%pg-inl-inst-blocks-forward? inst src) #f)
            (else (loop tail (+ n 1) (cons inst pref))))))))

(define (%pg-inl-label-referenced-full? body lbl)
  (let loop ((xs body))
    (if (null? xs)
        #f
        (let ((inst (car xs)))
          (if (and (pair? inst) (not (eq? (car inst) '%label))
                   (lir-inl-tree-has-any-sym? (cdr inst) (list lbl)))
              #t
              (loop (cdr xs)))))))

(define (%pg-inl-peephole-once body)
  ;; Eliminates:
  ;;   1. (%store %sp off src) (%load dst %sp off) when single-read slot
  ;;   2. (%store-typed f64 %sp off fsrc) (%load-typed f64 fdst %sp off) when single-read slot
  ;;   3. (%shl r 2) (%sar r 2) (fixnum box->unbox cancel)
  ;;   4. (%box-flonum r f) (%unbox-flonum f r) (when r overwritten before next use)
  ;;   5. (%mov r r) self-move
  ;;   6. unreferenced .L_c99_inl_* exit labels
  (let ((changed-box (cons #f '())))
    (let loop ((xs body) (acc '()))
      (if (null? xs)
          (cons (reverse acc) (car changed-box))
          (let ((i0 (car xs))
                (r1 (cdr xs)))
            (cond
              ;; Skip self-move
              ((and (pair? i0) (eq? (car i0) '%mov) (= (length i0) 3) (eq? (cadr i0) (caddr i0)))
               (set-car! changed-box #t)
               (%pg-inl-stat-inc! 3)
               (loop r1 acc))
              ;; Dead unreferenced inline label
              ((and (pair? i0) (eq? (car i0) '%label) (= (length i0) 2)
                    (symbol? (cadr i0))
                    (string-starts-with? (symbol->string (cadr i0)) ".L_c99_inl_")
                    (not (%pg-inl-label-referenced-full? body (cadr i0))))
               (set-car! changed-box #t)
               (loop r1 acc))
              ;; Pair peepholes
              ((pair? r1)
               (let ((i1 (car r1))
                     (r2 (cdr r1)))
                 (cond
                   ;; (%store %sp off src) + (%load dst %sp off)
                   ((and (pair? i0) (eq? (car i0) '%store) (= (length i0) 4)
                         (eq? (cadr i0) '%sp) (integer? (caddr i0))
                         (pair? i1) (eq? (car i1) '%load) (= (length i1) 4)
                         (eq? (caddr i1) '%sp) (eqv? (cadddr i1) (caddr i0))
                         (= (%pg-inl-sp-load-count body (caddr i0)) 1))
                    (let ((src (cadddr i0))
                          (dst (cadr i1)))
                      (set-car! changed-box #t)
                      (%pg-inl-stat-inc! 3)
                      (if (eq? dst src)
                          (loop r2 acc)
                          (loop r2 (cons (list '%mov dst src) acc)))))
                   ;; (%store-typed f64 %sp off fsrc) ... (%load-typed f64 fdst %sp off)
                   ((and (pair? i0) (eq? (car i0) '%store-typed) (= (length i0) 5)
                         (eq? (cadr i0) 'f64) (eq? (caddr i0) '%sp) (integer? (cadddr i0))
                         (%pg-inl-safe-reg? (list-ref i0 4))
                         (= (%pg-inl-sp-store-count body (cadddr i0)) 1)
                         (= (%pg-inl-sp-load-count body (cadddr i0)) 1)
                         (%pg-inl-try-forward-load r1 (cadddr i0) (list-ref i0 4) #t 8))
                    => (lambda (hit)
                         (let* ((fsrc (list-ref i0 4))
                                (pref-rev (car hit))
                                (ld (cadr hit))
                                (after (cddr hit))
                                (fdst (caddr ld))
                                (new-acc (append pref-rev acc)))
                           (set-car! changed-box #t)
                           (%pg-inl-stat-inc! 3)
                           (if (eq? fdst fsrc)
                               (loop after new-acc)
                               (loop after (cons (list '%fmov fdst fsrc) new-acc))))))
                   ;; (%store %sp off src) ... (%load dst %sp off) (same-block single-store/single-load)
                   ((and (pair? i0) (eq? (car i0) '%store) (= (length i0) 4)
                         (eq? (cadr i0) '%sp) (integer? (caddr i0))
                         (%pg-inl-safe-reg? (cadddr i0))
                         (= (%pg-inl-sp-store-count body (caddr i0)) 1)
                         (= (%pg-inl-sp-load-count body (caddr i0)) 1)
                         (%pg-inl-try-forward-load r1 (caddr i0) (cadddr i0) #f 8))
                    => (lambda (hit)
                         (let* ((src (cadddr i0))
                                (pref-rev (car hit))
                                (ld (cadr hit))
                                (after (cddr hit))
                                (dst (cadr ld))
                                (new-acc (append pref-rev acc)))
                           (set-car! changed-box #t)
                           (%pg-inl-stat-inc! 3)
                           (if (eq? dst src)
                               (loop after new-acc)
                               (loop after (cons (list '%mov dst src) new-acc))))))
                   ;; Fixnum box->unbox: (%shl r 2) (%sar r 2)
                   ((and (pair? i0) (eq? (car i0) '%shl) (= (length i0) 3) (eqv? (caddr i0) 2)
                         (pair? i1) (eq? (car i1) '%sar) (= (length i1) 3)
                         (eq? (cadr i1) (cadr i0)) (eqv? (caddr i1) 2))
                    (set-car! changed-box #t)
                    (%pg-inl-stat-inc! 2)
                    (loop r2 acc))
                   ;; Fixnum unbox->box across safe move: (%shl %ret 2) (%mov r %ret) (%sar r 2)
                   ((and (pair? i0) (eq? (car i0) '%shl) (= (length i0) 3) (eqv? (caddr i0) 2)
                         (pair? i1) (eq? (car i1) '%mov) (= (length i1) 3) (eq? (caddr i1) (cadr i0))
                         (pair? r2) (pair? (car r2)) (eq? (caar r2) '%sar)
                         (= (length (car r2)) 3) (eq? (cadar r2) (cadr i1)) (eqv? (caddar r2) 2))
                    (set-car! changed-box #t)
                    (%pg-inl-stat-inc! 2)
                    (let ((r (cadr i1))
                          (src (cadr i0)))
                      (loop (cdr r2) (if (eq? r src) acc (cons (list '%mov r src) acc)))))
                   ;; Flonum box->unbox: (%box-flonum r f) (%unbox-flonum f2 r)
                   ((and (pair? i0) (eq? (car i0) '%box-flonum) (= (length i0) 3)
                         (pair? i1) (eq? (car i1) '%unbox-flonum) (= (length i1) 3)
                         (eq? (caddr i1) (cadr i0))
                         (eq? (cadr i1) (caddr i0)))
                    (set-car! changed-box #t)
                    (%pg-inl-stat-inc! 2)
                    (loop r2 acc))
                   ;; Flonum box->mov->unbox: (%box-flonum %ret f) (%mov r %ret) (%unbox-flonum f r)
                   ((and (pair? i0) (eq? (car i0) '%box-flonum) (= (length i0) 3)
                         (pair? i1) (eq? (car i1) '%mov) (= (length i1) 3) (eq? (caddr i1) (cadr i0))
                         (pair? r2) (pair? (car r2)) (eq? (caar r2) '%unbox-flonum)
                         (= (length (car r2)) 3) (eq? (caddar r2) (cadr i1)))
                    (set-car! changed-box #t)
                    (%pg-inl-stat-inc! 2)
                    (let ((fdst (cadar r2))
                          (fsrc (caddr i0)))
                      (loop (cdr r2) (if (eq? fdst fsrc) acc (cons (list '%fmov fdst fsrc) acc)))))
                   (else (loop r1 (cons i0 acc))))))
              (else (loop r1 (cons i0 acc)))))))))

(define (%pg-inl-peephole body)
  (let loop ((cur body) (pass 0))
    (if (>= pass 3)
        cur
        (let ((res (%pg-inl-peephole-once cur)))
          (if (cdr res)
              (loop (car res) (+ pass 1))
              (car res))))))

(define (%pg-inl-inline-caller fn-form callees)
  (if (not (and (pair? fn-form) (memq (car fn-form) '(%lir-function %lir-main))))
      fn-form
      (let* ((is-main? (eq? (car fn-form) '%lir-main))
             (fn-sym (if is-main? '%main (cadr fn-form)))
             (clauses (if is-main? (cdr fn-form) (cddr fn-form)))
             (body-cl (assq 'body clauses))
             (fs-cl (assq 'frame-size clauses)))
        (if (or (not body-cl) (null? (cdr body-cl)) (lir-has-nested-blocks? (cdr body-cl)))
            fn-form
            (let* ((orig-body (cdr body-cl))
                   (min-info (lir-inl-body-min-off-and-unsafe? orig-body))
                   (cur-min-init (lir-inl-floor16 (cdar min-info)))
                   (changed-box (cons #f '()))
                   (needs-frame-update-box (cons #f '())))
              ;; Only inline into Scheme callers (never into another C99 leaf callee)
              (if (or (assq fn-sym callees) (not (cdr min-info)))
                  fn-form
                  (let loop ((xs orig-body) (cur-min cur-min-init) (acc '()) (sites 0))
                    (if (null? xs)
                        (if (not (car changed-box))
                            fn-form
                            (let* ((inlined-body (reverse acc))
                                   (opt-body (%pg-inl-peephole inlined-body))
                                   (final-body
                                    (if (car needs-frame-update-box)
                                        (let* ((nm (lir-inl-body-min-off-and-unsafe? opt-body))
                                               (sh (lir-inl-min-call-shift (caar nm))))
                                          (lir-inl-update-calls-after-inline opt-body sh))
                                        opt-body))
                                   (new-fsz
                                    (if (car needs-frame-update-box)
                                        (let ((nm (lir-inl-body-min-off-and-unsafe? final-body)))
                                          (max (if fs-cl (cadr fs-cl) 0)
                                               (lir-inl-align16-pos (- 0 (caar nm)))))
                                        (if fs-cl (cadr fs-cl) 0)))
                                   (new-clauses
                                    (map (lambda (cl)
                                           (cond
                                             ((and (pair? cl) (eq? (car cl) 'body))
                                              (cons 'body final-body))
                                             ((and (pair? cl) (eq? (car cl) 'frame-size))
                                              (list 'frame-size new-fsz))
                                             (else cl)))
                                         clauses)))
                              (if is-main?
                                  (cons '%lir-main new-clauses)
                                  (cons '%lir-function (cons fn-sym new-clauses)))))
                        (let ((inst (car xs))
                              (rest (cdr xs)))
                          (if (and (pair? inst)
                                   (eq? (car inst) '%c-call)
                                   (pair? (cdr inst))
                                   (< sites 16)
                                   (not (%pg-inl-has-cb-sync? inst))
                                   (not (%pg-inl-followed-by-shadow-exit? rest)))
                              (let* ((tname (%pg-inl-sym-name (cadr inst)))
                                     (tsym (%pg-inl-target-sym (cadr inst)))
                                     (cinfo (and tsym
                                                 (not (string-starts-with? tname "proteus_ffi_shadow_"))
                                                 (assq tsym callees))))
                                (if cinfo
                                    (let* ((c-min-off (cadr cinfo))
                                           (c-body (caddr cinfo))
                                           (exit-lbl (string->symbol
                                                      (string-append ".L_c99_inl_pg_"
                                                                     (number->string (lir-inl-next-id!)))))
                                           (base-delta (if (< c-min-off 0) cur-min 0))
                                           (next-min (if (< c-min-off 0) (+ cur-min c-min-off) cur-min))
                                           (instantiated (lir-inl-instantiate-callee c-body base-delta exit-lbl)))
                                      (set-car! changed-box #t)
                                      (if (< c-min-off 0)
                                          (set-car! needs-frame-update-box #t))
                                      (%pg-inl-stat-inc! 1)
                                      (loop rest next-min (append (reverse instantiated) acc) (+ sites 1)))
                                    (loop rest cur-min (cons inst acc) sites)))
                              (loop rest cur-min (cons inst acc) sites)))))))))))

(define (polyglot-lir-inline-and-unbox-opt merged-lir no-cb-syms)
  (if (or (not (pair? merged-lir))
          (not (eq? (car merged-lir) '%lir-program))
          (null? no-cb-syms))
      merged-lir
      (let* ((fns (lir-program-functions merged-lir))
             (callees
              (let cloop ((fs fns) (acc '()))
                (if (null? fs)
                    acc
                    (let ((info (%pg-inl-analyze-leaf (car fs) no-cb-syms)))
                      (if info
                          (begin
                            (%pg-inl-stat-inc! 0)
                            (cloop (cdr fs) (cons info acc)))
                          (cloop (cdr fs) acc)))))))
        (if (null? callees)
            merged-lir
            (let* ((new-fns (map (lambda (fn) (%pg-inl-inline-caller fn callees)) fns))
                   (old-main (lir-program-main merged-lir))
                   (new-main (if old-main (%pg-inl-inline-caller old-main callees) old-main)))
              (lir-make-program
               (lir-program-strings merged-lir)
               (lir-program-data merged-lir)
               (lir-program-stackmaps merged-lir)
               new-fns
               new-main
               (lir-program-meta-clauses merged-lir)))))))
