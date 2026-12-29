;;; =======================================================================
;;; Proteus Compiler Pass 7c-high: Readable High-Level R7RS Scheme Emitter
;;; Path: src/backends/scheme/180c_scheme_high.scm
;;; Conforms to DSN-33-13 §5.6 & Issue #1287 (Scheme Backend Phase S3)
;;;
;;; Public entrypoints:
;;;   (emit-scheme-high prog gc-mode)
;;;   (emit-scheme-high-opts prog gc-mode strict?)
;;;
;;; Emits pure-functional, linear-memory-free R7RS-small Scheme for eligible
;;; scalar / non-escaping-stack-slot LIR programs. Falls back safely to
;;; Tier 1 (emit-scheme) with a sanitized diagnostic comment when ineligible
;;; (or fails closed with SCHEME-HIGH-001 when strict? = #t).
;;; top-asm and %inline-asm always fail closed (CWE-94).
;;;
;;; Self-hosting constraints:
;;;   - Fixed-arity definitions only (no variadic define)
;;;   - Binary + and * only
;;;   - Zero lexical set!, no internal define, no first-class car/cdr
;;;   - Zero Gauche dependencies
;;; =======================================================================

;; -----------------------------------------------------------------------
;; 1. Tables, Helpers, Sanitizers & Register Classification
;; -----------------------------------------------------------------------

(define *sh-phys-names*
  '#(r_ret r_rbx arg3 arg2 arg1 arg0 r_rbp r_sp arg4 arg5 r_t0 r_t1 r_r12 r_r13 r_r14 r_r15))

(define *sh-bin-op-fns*
  '((%add . "scm-add") (%raw-add . "scm-add")
    (%sub . "scm-sub") (%raw-sub . "scm-sub")
    (%imul . "scm-mul") (%raw-mul . "scm-mul")
    (%shl . "scm-shl") (%sar . "scm-sar")
    (%bit-and . "scm-band") (%bit-or . "scm-bor") (%bit-xor . "scm-bxor")))

(define *sh-ovf-ops*
  '((%add-overflow . "+") (%sub-overflow . "-") (%mul-overflow . "*")))

(define *sh-allowed-ops*
  '(%label %block
    %mov %add %raw-add %sub %raw-sub %imul %raw-mul
    %neg %not %inc %add-overflow %sub-overflow %mul-overflow
    %cqo %idiv %udiv %urem %shl %shr %sar
    %bit-and %bit-or %bit-xor %c-bitop
    %box-fixnum %unbox-fixnum %trunc %zext %sext
    %cmp %raw-cmp %set-boolean %setb %setbe %seta %setae
    %c-sp-adjust %safepoint-poll %memory-fence %c-unreachable
    %return %jump %direct-jump %jump-if %jump-if-false
    %jump-cond %jump-if-zero %switch
    %direct-call %c-call %call-foreign
    %load %store %load-typed %store-typed))

(define (%sh-sanitize-comment s)
  (let* ((raw (if (string? s) s ""))
         (len (string-length raw)))
    (let loop ((i 0) (parts '()))
      (if (>= i len)
          (let join ((ps parts) (acc ""))
            (if (null? ps) acc (join (cdr ps) (string-append (car ps) acc))))
          (let ((c (char->integer (string-ref raw i))))
            (loop (+ i 1)
                  (cons (if (or (< c 32) (= c 127)) " " (string (integer->char c))) parts)))))))

(define (%sh-append-unique xs x) (if (memq x xs) xs (cons x xs)))

(define (%sh-union-syms a b)
  (let loop ((xs b) (acc a))
    (if (null? xs) acc (loop (cdr xs) (%sh-append-unique acc (car xs))))))

(define (%sh-diff-syms a b)
  (let loop ((xs a) (acc '()))
    (cond ((null? xs) (reverse acc))
          ((memq (car xs) b) (loop (cdr xs) acc))
          (else (loop (cdr xs) (cons (car xs) acc))))))

(define (%sh-same-sym-set? a b)
  (and (= (length a) (length b))
       (let loop ((xs a))
         (cond ((null? xs) #t)
               ((memq (car xs) b) (loop (cdr xs)))
               (else #f)))))

(define (%sh-sp-reg? r)
  (let ((u (scheme-unwrap-reg r)))
    (and (symbol? u) (memq u '(%rsp rsp %sp)))))

(define (%sh-mty-width mty)
  (let ((h (assq mty '((i8 . 1) (u8 . 1) (i16 . 2) (u16 . 2) (i32 . 4) (u32 . 4) (i64 . 8) (u64 . 8) (ptr . 8)))))
    (if h (cdr h) #f)))

(define (%sh-reg-sym r)
  (let* ((u (scheme-unwrap-reg r))
         (s (if (symbol? u) (scheme-phys-reg-slot u) #f)))
    (cond
      (s (vector-ref *sh-phys-names* s))
      ((symbol? u) (string->symbol (scheme-sanitize-ident "v_" u)))
      (else (error "SCHEME-HIGH: invalid register operand" r)))))

(define (%sh-slot-sym off)
  (string->symbol (string-append "loc_" (number->string (if (< off 0) (- 0 off) off)))))

(define (%sh-raw-fn-sym fn)
  (if (symbol? fn) (string->symbol (symbol->raw-name fn)) (string->symbol fn)))

;; -----------------------------------------------------------------------
;; 2. Eligibility Analysis (Stack-Slot Escape / Overlap / Purity Check)
;; -----------------------------------------------------------------------

(define (%sh-record-slot! slots-box off w)
  (let loop ((ss (car slots-box)))
    (cond
      ((null? ss)
       (set-car! slots-box (cons (cons off w) (car slots-box)))
       #f)
      ((= (caar ss) off)
       (if (= (cdar ss) w)
           #f
           (string-append "partial-width stack slot aliasing at offset " (number->string off))))
      ((and (< off (+ (caar ss) (cdar ss))) (< (caar ss) (+ off w)))
       (string-append "overlapping stack slots at offsets " (number->string off) " and " (number->string (caar ss))))
      (else (loop (cdr ss))))))

(define (%sh-check-operand opnd slots-box)
  (cond
    ((integer? opnd) #f)
    ((symbol? opnd) (if (scheme-phys-fpr-slot opnd) "uses floating-point register" #f))
    ((pair? opnd)
     (let ((tag (car opnd)))
       (cond
         ((eq? tag '%freg) "uses floating-point register")
         ((eq? tag '%reg)
          (if (and (pair? (cdr opnd)) (memq (cadr opnd) '(f32 f64))) "uses floating-point value" #f))
         ((eq? tag '%stack)
          (let ((off (if (pair? (cdr opnd)) (cadr opnd) #f)))
            (if (and (integer? off) (< off 0))
                (%sh-record-slot! slots-box off 8)
                "uses non-constant or positive stack offset")))
         ((eq? tag '%mem)
          (if (and (= (length opnd) 3) (%sh-sp-reg? (cadr opnd)) (integer? (caddr opnd)) (< (caddr opnd) 0))
              (%sh-record-slot! slots-box (caddr opnd) 8)
              "uses heap or non-local memory operand"))
         (else "uses unsupported operand form"))))
    (else "uses floating-point or non-scalar constant")))

(define (%sh-check-dst-not-sp dst)
  (if (and (or (symbol? dst) (and (pair? dst) (eq? (car dst) '%reg))) (%sh-sp-reg? dst))
      "modifies stack pointer directly"
      #f))

(define (%sh-check-opnd-list opnds slots-box)
  (if (not (list? opnds))
      #f
      (let loop ((xs opnds))
        (if (null? xs) #f (let ((r (%sh-check-operand (car xs) slots-box))) (if r r (loop (cdr xs))))))))

(define (%sh-check-mem-inst dst base off src w slots-box label)
  (cond
    ((not w) (string-append "uses non-integer " label))
    ((and dst (%sh-check-dst-not-sp dst)))
    ((not (and (%sh-sp-reg? base) (integer? off) (< off 0)))
     (string-append "uses heap or pointer " label))
    ((and src (%sh-check-operand src slots-box)))
    (else (%sh-record-slot! slots-box off w))))

(define (%sh-check-inst inst fn-syms slots-box)
  (if (not (pair? inst))
      #f
      (let ((op (car inst)))
        (cond
          ((eq? op '%inline-asm)
           (error "Scheme backend Fail-Closed: %inline-asm is not supported (CWE-94)" inst))
          ((not (memq op *sh-allowed-ops*))
           (string-append "uses memory/runtime op " (symbol->string op)))
          ((eq? op '%block)
           (let ((pr (%sh-check-opnd-list (caddr inst) slots-box)))
             (if pr pr (%sh-check-insts (cdddr inst) fn-syms slots-box))))
          ((eq? op '%load) (%sh-check-mem-inst (cadr inst) (caddr inst) (cadddr inst) #f 8 slots-box "load"))
          ((eq? op '%store) (%sh-check-mem-inst #f (cadr inst) (caddr inst) (cadddr inst) 8 slots-box "store"))
          ((eq? op '%load-typed) (%sh-check-mem-inst (caddr inst) (cadddr inst) (car (cddddr inst)) #f (%sh-mty-width (cadr inst)) slots-box "typed load"))
          ((eq? op '%store-typed) (%sh-check-mem-inst #f (caddr inst) (cadddr inst) (car (cddddr inst)) (%sh-mty-width (cadr inst)) slots-box "typed store"))
          ((eq? op '%direct-call)
           (if (memq (cadr inst) '(__proteus_setjmp __proteus_longjmp __proteus_san_trap))
               (string-append "calls runtime primitive " (symbol->string (cadr inst)))
               #f))
          ((memq op '(%c-call %call-foreign))
           (let ((fsym (%sh-raw-fn-sym (cadr inst))))
             (if (memq fsym fn-syms) #f (string-append "calls external function " (symbol->string fsym)))))
          ((memq op '(%jump %direct-jump))
           (if (memq (cadr inst) '(%arg2 %ret %arg3 %tmp1 %rax %rcx %rdx %r11))
               "uses indirect jump"
               (%sh-check-opnd-list (if (pair? (cddr inst)) (caddr inst) '()) slots-box)))
          ((eq? op '%jump-if)
           (or (%sh-check-operand (cadr inst) slots-box)
               (%sh-check-opnd-list (cadddr inst) slots-box)
               (%sh-check-opnd-list (cadr (cdr (cdddr inst))) slots-box)))
          ((eq? op '%jump-if-false)
           (or (%sh-check-operand (cadr inst) slots-box)
               (%sh-check-opnd-list (if (pair? (cddr inst)) (if (pair? (cdddr inst)) (cadddr inst) '()) '()) slots-box)))
          ((eq? op '%switch)
           (let* ((has-def-args? (= (length inst) 5))
                  (def-args (if (and has-def-args? (list? (cadddr inst))) (cadddr inst) '()))
                  (cases (if has-def-args? (car (cddddr inst)) (if (pair? (cdddr inst)) (cadddr inst) '()))))
             (or (%sh-check-operand (cadr inst) slots-box)
                 (%sh-check-opnd-list def-args slots-box)
                 (let cloop ((cs cases))
                   (if (null? cs)
                       #f
                       (or (%sh-check-opnd-list (if (and (pair? (cddr (car cs))) (list? (caddr (car cs)))) (caddr (car cs)) '()) slots-box)
                           (cloop (cdr cs))))))))
          ((or (assq op *sh-bin-op-fns*) (memq op '(%mov %shr %neg %not %inc %set-boolean %setb %setbe %seta %setae)))
           (or (%sh-check-dst-not-sp (cadr inst))
               (%sh-check-opnd-list (cdr inst) slots-box)))
          ((assq op *sh-ovf-ops*)
           (or (%sh-check-dst-not-sp (cadr inst))
               (%sh-check-dst-not-sp (caddr inst))
               (%sh-check-opnd-list (cdr inst) slots-box)))
          ((memq op '(%idiv %udiv %urem))
           (if (= (length inst) 2)
               (%sh-check-operand (cadr inst) slots-box)
               (or (%sh-check-dst-not-sp (cadr inst))
                   (%sh-check-opnd-list (cdr inst) slots-box))))
          ((memq op '(%c-bitop %box-fixnum %unbox-fixnum %trunc %zext %sext))
           (let ((dst (if (memq op '(%box-fixnum %unbox-fixnum)) (cadr inst) (caddr inst)))
                 (src (if (memq op '(%box-fixnum %unbox-fixnum)) (caddr inst) (cadddr inst))))
             (cond ((and (memq op '(%trunc %zext %sext)) (not (%sh-mty-width (cadr inst)))) "uses floating-point width conversion")
                   ((%sh-check-dst-not-sp dst))
                   ((%sh-check-operand dst slots-box))
                   (else (%sh-check-operand src slots-box)))))
          ((memq op '(%cmp %raw-cmp)) (%sh-check-opnd-list (cdr inst) slots-box))
          (else #f)))))

(define (%sh-check-insts insts fn-syms slots-box)
  (let loop ((xs insts))
    (if (null? xs) #f (let ((r (%sh-check-inst (car xs) fn-syms slots-box))) (if r r (loop (cdr xs)))))))

(define (%sh-check-program prog fn-syms)
  (let ((bad (cond
               ((pair? (backend-program-clause-val prog 'data '())) "contains static data (.rodata/.data/.bss)")
               ((pair? (backend-program-clause-val prog 'strings '())) "contains static string literals")
               ((pair? (backend-program-clause-val prog 'weak-fns '())) "contains weak functions")
               ((pair? (backend-program-clause-val prog 'weak-data '())) "contains weak data symbols")
               ((pair? (backend-program-clause-val prog 'aliases '())) "contains symbol aliases")
               (else #f))))
    (if bad
        (cons 'ineligible bad)
        (let ((funcs-clause (assq '%lir-functions (cdr prog)))
              (main-clause (assq '%lir-main (cdr prog))))
          (let floop ((fs (if funcs-clause (cdr funcs-clause) '())))
            (if (null? fs)
                (if main-clause
                    (let* ((mb (assq 'body (cdr main-clause)))
                           (mr (%sh-check-insts (if mb (cdr mb) '()) fn-syms (cons '() '()))))
                      (if mr (cons 'ineligible mr) 'ok))
                    'ok)
                (let* ((mb (assq 'body (cddr (car fs))))
                       (fr (%sh-check-insts (if mb (cdr mb) '()) fn-syms (cons '() '()))))
                  (if fr (cons 'ineligible fr) (floop (cdr fs))))))))))

;; -----------------------------------------------------------------------
;; 3. Unified Variable Collection & Exact Backward Liveness Inference
;; -----------------------------------------------------------------------

(define (%sh-scan-prog-features! prog div-box bit-box cmp-box)
  (let walk ((x prog))
    (if (pair? x)
        (let ((hd (car x)))
          (if (memq hd '(%idiv %udiv %urem)) (set-car! div-box #t))
          (if (eq? hd '%c-bitop) (set-car! bit-box #t))
          (if (memq hd '(%cmp %raw-cmp %jump-cond %jump-if-zero %set-boolean %setb %setbe %seta %setae))
              (set-car! cmp-box #t))
          (walk hd)
          (walk (cdr x))))))

(define (%sh-opnd-use-sym opnd)
  (cond
    ((symbol? opnd) (if (%sh-sp-reg? opnd) #f (%sh-reg-sym opnd)))
    ((pair? opnd)
     (let ((tag (car opnd)))
       (cond ((eq? tag '%reg) (if (%sh-sp-reg? opnd) #f (%sh-reg-sym opnd)))
             ((eq? tag '%stack) (%sh-slot-sym (cadr opnd)))
             ((eq? tag '%mem) (%sh-slot-sym (caddr opnd)))
             (else #f))))
    (else #f)))

;; Returns (lbl use-set def-set succ-set all-vars uses-cmp?)
(define (%sh-analyze-block blk next-lbl all-lbls fn-syms fn-params-map)
  (let ((use-box (cons '() '()))
        (def-box (cons '() '()))
        (succ-box (cons '() '()))
        (all-box (cons '() '()))
        (cmp-box (cons #f '()))
        (term-box (cons #f '())))
    (let ((note-sym! (lambda (s def?)
                       (set-car! all-box (%sh-append-unique (car all-box) s))
                       (if def?
                           (set-car! def-box (%sh-append-unique (car def-box) s))
                           (if (not (memq s (car def-box)))
                               (set-car! use-box (%sh-append-unique (car use-box) s)))))))
      (let ((add-use! (lambda (opnd) (let ((s (%sh-opnd-use-sym opnd))) (if s (note-sym! s #f)))))
            (add-def! (lambda (opnd) (let ((s (%sh-opnd-use-sym opnd))) (if s (note-sym! s #t)))))
            (add-succ! (lambda (lbl)
                         (if (memq lbl all-lbls)
                             (set-car! succ-box (%sh-append-unique (car succ-box) lbl)))))
            (add-call-uses! (lambda (fsym)
                              (let ((h (assq fsym fn-params-map)))
                                (if h (for-each (lambda (r) (note-sym! r #f)) (cdr h)))))))
        (for-each
         (lambda (inst)
           (if (pair? inst)
               (let ((op (car inst)))
                 (cond
                   ((eq? op '__scm_cbranch)
                    (let ((br (cadr inst)))
                      (set-car! term-box #t)
                      (cond
                        ((eq? (car br) '%jump-cond) (set-car! cmp-box #t) (add-succ! (caddr br)))
                        ((eq? (car br) '%jump-if-zero) (set-car! cmp-box #t) (add-succ! (cadr br)))
                        ((eq? (car br) '%jump-if-false)
                         (add-use! (cadr br))
                         (if (pair? (cdddr br)) (for-each add-use! (cadddr br)))
                         (add-succ! (caddr br))))
                      (add-succ! (caddr inst))))
                   ((eq? op '%mov) (add-use! (caddr inst)) (add-def! (cadr inst)))
                   ((assq op *sh-bin-op-fns*)
                    (add-use! (cadr inst)) (add-use! (caddr inst)) (add-def! (cadr inst)))
                   ((eq? op '%shr)
                    (if (= (length inst) 3)
                        (begin (add-use! (cadr inst)) (add-use! (caddr inst)) (add-def! (cadr inst)))
                        (begin (add-use! (caddr inst)) (add-use! (cadddr inst)) (add-def! (cadr inst)))))
                   ((memq op '(%neg %not %inc)) (add-use! (cadr inst)) (add-def! (cadr inst)))
                   ((assq op *sh-ovf-ops*)
                    (add-use! (cadddr inst)) (add-use! (car (cddddr inst)))
                    (add-def! (caddr inst)) (add-def! (cadr inst)))
                   ((eq? op '%idiv)
                    (note-sym! 'r_ret #f) (add-use! (cadr inst)) (note-sym! 'arg2 #t) (note-sym! 'r_ret #t))
                   ((memq op '(%udiv %urem))
                    (if (= (length inst) 2)
                        (begin (note-sym! 'r_ret #f) (add-use! (cadr inst)) (note-sym! 'arg2 #t) (note-sym! 'r_ret #t))
                        (begin (add-use! (caddr inst)) (add-use! (cadddr inst)) (add-def! (cadr inst)))))
                   ((memq op '(%box-fixnum %unbox-fixnum)) (add-use! (caddr inst)) (add-def! (cadr inst)))
                   ((memq op '(%c-bitop %trunc %zext %sext)) (add-use! (cadddr inst)) (add-def! (caddr inst)))
                   ((memq op '(%cmp %raw-cmp)) (set-car! cmp-box #t) (add-use! (cadr inst)) (add-use! (caddr inst)))
                   ((eq? op '%set-boolean) (set-car! cmp-box #t) (add-def! (cadr inst)))
                   ((memq op '(%setb %setbe %seta %setae))
                    (set-car! cmp-box #t)
                    (if (> (length inst) 2) (begin (add-use! (caddr inst)) (add-use! (cadddr inst))))
                    (add-def! (cadr inst)))
                   ((eq? op '%load) (note-sym! (%sh-slot-sym (cadddr inst)) #f) (add-def! (cadr inst)))
                   ((eq? op '%store) (add-use! (cadddr inst)) (note-sym! (%sh-slot-sym (caddr inst)) #t))
                   ((eq? op '%load-typed) (note-sym! (%sh-slot-sym (car (cddddr inst))) #f) (add-def! (caddr inst)))
                   ((eq? op '%store-typed) (add-use! (car (cddddr inst))) (note-sym! (%sh-slot-sym (cadddr inst)) #t))
                   ((memq op '(%direct-call %c-call %call-foreign))
                    (let ((fsym (%sh-raw-fn-sym (cadr inst))))
                      (if (memq fsym fn-syms) (add-call-uses! fsym))
                      (note-sym! 'r_ret #t)))
                   ((eq? op '%return) (set-car! term-box #t) (note-sym! 'r_ret #f))
                   ((memq op '(%jump %direct-jump))
                    (set-car! term-box #t)
                    (if (pair? (cddr inst)) (for-each add-use! (caddr inst)))
                    (if (memq (cadr inst) fn-syms) (add-call-uses! (cadr inst)) (add-succ! (cadr inst))))
                   ((eq? op '%jump-if)
                    (set-car! term-box #t)
                    (add-use! (cadr inst))
                    (if (list? (cadddr inst)) (for-each add-use! (cadddr inst)))
                    (if (list? (cadr (cdr (cdddr inst)))) (for-each add-use! (cadr (cdr (cdddr inst)))))
                    (add-succ! (caddr inst))
                    (add-succ! (car (cdr (cdddr inst)))))
                   ((eq? op '%jump-if-false)
                    (set-car! term-box #t)
                    (add-use! (cadr inst))
                    (if (pair? (cdddr inst)) (for-each add-use! (cadddr inst)))
                    (add-succ! (caddr inst))
                    (if next-lbl (add-succ! next-lbl)))
                   ((eq? op '%jump-cond)
                    (set-car! term-box #t) (set-car! cmp-box #t)
                    (add-succ! (caddr inst)) (if next-lbl (add-succ! next-lbl)))
                   ((eq? op '%jump-if-zero)
                    (set-car! term-box #t) (set-car! cmp-box #t)
                    (add-succ! (cadr inst)) (if next-lbl (add-succ! next-lbl)))
                   ((eq? op '%switch)
                    (set-car! term-box #t)
                    (add-use! (cadr inst))
                    (let* ((has-def-args? (= (length inst) 5))
                           (def-args (if (and has-def-args? (list? (cadddr inst))) (cadddr inst) '()))
                           (cases (if has-def-args? (car (cddddr inst)) (if (pair? (cdddr inst)) (cadddr inst) '()))))
                      (for-each add-use! def-args)
                      (add-succ! (caddr inst))
                      (for-each (lambda (c)
                                  (if (and (pair? (cddr c)) (list? (caddr c))) (for-each add-use! (caddr c)))
                                  (add-succ! (cadr c)))
                                cases)))))))
         (cdr blk))
        (if (and (not (car term-box)) next-lbl) (add-succ! next-lbl))
        (list (car blk) (car use-box) (car def-box) (car succ-box) (car all-box) (car cmp-box))))))

(define (%sh-analyze-fn-blocks blocks fn-syms fn-params-map)
  (let ((all-lbls (let lp ((bs blocks) (acc '()))
                    (if (null? bs) (reverse acc) (lp (cdr bs) (cons (caar bs) acc))))))
    (let lp ((bs blocks) (acc '()))
      (if (null? bs)
          (reverse acc)
          (let ((next-lbl (if (pair? (cdr bs)) (caadr bs) #f)))
            (lp (cdr bs) (cons (%sh-analyze-block (car bs) next-lbl all-lbls fn-syms fn-params-map) acc)))))))

(define (%sh-collect-block-vars blocks fn-syms fn-params-map)
  (let* ((infos (%sh-analyze-fn-blocks blocks fn-syms fn-params-map))
         (vars-box (cons '() '()))
         (cmp-box (cons #f '())))
    (for-each (lambda (inf)
                (set-car! vars-box (%sh-union-syms (car vars-box) (list-ref inf 4)))
                (if (list-ref inf 5) (set-car! cmp-box #t)))
              infos)
    (let ((base (reverse (car vars-box))))
      (if (car cmp-box) (append base '(fl_a fl_b)) base))))

(define (%sh-infer-live-in blocks fn-syms fn-params-map)
  (let* ((infos (%sh-analyze-fn-blocks blocks fn-syms fn-params-map))
         (entry (caar blocks))
         (in-map (let lp ((is infos) (acc '()))
                   (if (null? is) acc (lp (cdr is) (cons (cons (caar is) '()) acc))))))
    (let iter ((changed? #t) (cur-in in-map))
      (if (not changed?)
          (let ((hit (assq entry cur-in))) (if hit (cdr hit) '()))
          (let ((chg-box (cons #f '())))
            (let ((next-in
                   (let blp ((is infos) (acc '()))
                     (if (null? is)
                         (reverse acc)
                         (let* ((inf (car is))
                                (lbl (car inf))
                                (out-s (let slp ((ss (list-ref inf 3)) (u '()))
                                         (if (null? ss)
                                             u
                                             (let ((h (assq (car ss) cur-in)))
                                               (slp (cdr ss) (if h (%sh-union-syms u (cdr h)) u))))))
                                (new-s (%sh-union-syms (list-ref inf 1) (%sh-diff-syms out-s (list-ref inf 2))))
                                (old-s (cdr (assq lbl cur-in))))
                           (if (not (%sh-same-sym-set? new-s old-s)) (set-car! chg-box #t))
                           (blp (cdr is) (cons (cons lbl new-s) acc)))))))
              (iter (car chg-box) next-in)))))))

(define (%sh-live-in->params live-in)
  (let* ((arg-order '(arg0 arg1 arg2 arg3 arg4 arg5))
         (max-idx (let loop ((as arg-order) (i 0) (best -1))
                    (if (null? as) best (loop (cdr as) (+ i 1) (if (memq (car as) live-in) i best)))))
         (prefix (let ploop ((as arg-order) (i 0) (acc '()))
                   (if (or (null? as) (> i max-idx))
                       (reverse acc)
                       (ploop (cdr as) (+ i 1) (cons (car as) acc))))))
    (if (memq 'r_ret live-in) (append prefix '(r_ret)) prefix)))

(define (%sh-infer-all-params fn-blocks-map fn-syms)
  (let ((init-map (let lp ((fbs fn-blocks-map) (acc '()))
                    (if (null? fbs) (reverse acc) (lp (cdr fbs) (cons (cons (caar fbs) '()) acc))))))
    (let iter ((changed? #t) (cur-map init-map))
      (if (not changed?)
          cur-map
          (let ((chg-box (cons #f '())))
            (let ((next-map
                   (let lp ((fbs fn-blocks-map) (acc '()))
                     (if (null? fbs)
                         (reverse acc)
                         (let* ((fsym (caar fbs))
                                (new-ps (%sh-live-in->params (%sh-infer-live-in (cdar fbs) fn-syms cur-map)))
                                (old-ps (cdr (assq fsym cur-map))))
                           (if (not (%sh-same-sym-set? new-ps old-ps)) (set-car! chg-box #t))
                           (lp (cdr fbs) (cons (cons fsym new-ps) acc)))))))
              (iter (car chg-box) next-map)))))))

;; -----------------------------------------------------------------------
;; 4. Pure-Functional Expression & Block Code Generator
;; -----------------------------------------------------------------------

(define (%sh-opnd-read opnd)
  (cond
    ((integer? opnd)
     (if (< opnd 0) (string-append "(scm-u64 " (number->string opnd) ")") (number->string opnd)))
    ((symbol? opnd) (symbol->string (%sh-reg-sym opnd)))
    ((pair? opnd)
     (cond ((eq? (car opnd) '%reg) (symbol->string (%sh-reg-sym opnd)))
           ((eq? (car opnd) '%stack) (symbol->string (%sh-slot-sym (cadr opnd))))
           ((eq? (car opnd) '%mem) (symbol->string (%sh-slot-sym (caddr opnd))))
           (else (error "SCHEME-HIGH: unexpected operand" opnd))))
    (else (error "SCHEME-HIGH: invalid operand" opnd))))

(define (%sh-opnd-target-sym dst)
  (cond
    ((symbol? dst) (%sh-reg-sym dst))
    ((pair? dst)
     (cond ((eq? (car dst) '%reg) (%sh-reg-sym dst))
           ((eq? (car dst) '%stack) (%sh-slot-sym (cadr dst)))
           ((eq? (car dst) '%mem) (%sh-slot-sym (caddr dst)))
           (else (error "SCHEME-HIGH: unexpected dst" dst))))
    (else (error "SCHEME-HIGH: invalid dst" dst))))

(define (%sh-width-expr mty expr sign?)
  (let ((fn (case mty
              ((i8) (if sign? "scm-s8" "scm-u8"))
              ((u8) "scm-u8")
              ((i16) (if sign? "scm-s16" "scm-u16"))
              ((u16) "scm-u16")
              ((i32) (if sign? "scm-s32" "scm-u32"))
              ((u32) "scm-u32")
              (else #f))))
    (cond
      ((not fn) (string-append "(scm-u64 " expr ")"))
      ((and sign? (memq mty '(i8 i16 i32))) (string-append "(scm-u64 (" fn " " expr "))"))
      (else (string-append "(" fn " " expr ")")))))

(define (%sh-format-call fn-sym fn-params-map caller-vars)
  (let* ((hit (assq fn-sym fn-params-map))
         (ps (if hit (cdr hit) '())))
    (let loop ((xs ps) (acc (string-append "(" (scheme-sanitize-ident "fn_" fn-sym))))
      (if (null? xs)
          (string-append acc ")")
          (loop (cdr xs)
                (string-append acc " " (if (memq (car xs) caller-vars) (symbol->string (car xs)) "0")))))))

(define (%sh-format-bb-call lbl state-vars)
  (let loop ((xs state-vars) (acc (string-append "(" (scheme-sanitize-ident "bb_" lbl))))
    (if (null? xs) (string-append acc ")") (loop (cdr xs) (string-append acc " " (symbol->string (car xs)))))))

(define (%sh-wrap-let binds kw tail-expr)
  (if (null? binds)
      tail-expr
      (let loop ((bs binds) (acc (string-append "(" kw " (")))
        (if (null? bs)
            (string-append acc ") " tail-expr ")")
            (let ((b (car bs)))
              (loop (cdr bs)
                    (string-append acc "(" (symbol->string (car b)) " " (cdr b) ")"
                                   (if (null? (cdr bs)) "" " "))))))))

(define (%sh-wrap-block-target lbl args state-vars)
  (let ((params (backend-get-block-params *scheme-backend-block-params* lbl))
        (call-s (%sh-format-bb-call lbl state-vars)))
    (if (and (pair? params) (pair? args))
        (let loop ((ps params) (as args) (bs '()))
          (if (or (null? ps) (null? as))
              (%sh-wrap-let (reverse bs) "let" call-s)
              (loop (cdr ps) (cdr as) (cons (cons (%sh-opnd-target-sym (car ps)) (%sh-opnd-read (car as))) bs))))
        call-s)))

(define (%sh-emit-nonterm-binds inst fn-syms fn-params-map caller-vars)
  (let* ((op (car inst))
         (bin (assq op *sh-bin-op-fns*))
         (ovf (assq op *sh-ovf-ops*)))
    (cond
      (bin
       (list (cons (%sh-opnd-target-sym (cadr inst))
                   (string-append "(" (cdr bin) " " (%sh-opnd-read (cadr inst)) " " (%sh-opnd-read (caddr inst)) ")"))))
      (ovf
       (list (cons '_sh_a (string-append "(scm-s64 " (%sh-opnd-read (cadddr inst)) ")"))
             (cons '_sh_b (string-append "(scm-s64 " (%sh-opnd-read (car (cddddr inst))) ")"))
             (cons '_sh_r (string-append "(" (cdr ovf) " _sh_a _sh_b)"))
             (cons (%sh-opnd-target-sym (caddr inst))
                   "(if (or (> _sh_r 9223372036854775807) (< _sh_r -9223372036854775808)) 1 0)")
             (cons (%sh-opnd-target-sym (cadr inst)) "(scm-u64 _sh_r)")))
      ((eq? op '%mov)
       (list (cons (%sh-opnd-target-sym (cadr inst)) (string-append "(scm-u64 " (%sh-opnd-read (caddr inst)) ")"))))
      ((memq op '(%neg %not %inc))
       (let ((fn (if (eq? op '%neg) "scm-neg" (if (eq? op '%not) "scm-bnot" "scm-add")))
             (extra (if (eq? op '%inc) " 1" "")))
         (list (cons (%sh-opnd-target-sym (cadr inst))
                     (string-append "(" fn " " (%sh-opnd-read (cadr inst)) extra ")")))))
      ((memq op '(%cqo %c-sp-adjust %safepoint-poll %memory-fence)) '())
      ((eq? op '%c-unreachable) (list (cons '_sh_u "(error \"Reached %c-unreachable\")")))
      ((memq op '(%idiv %udiv %urem))
       (let ((is-idiv? (eq? op '%idiv)) (is-urem? (eq? op '%urem)))
         (if (= (length inst) 2)
             (let ((d (%sh-opnd-read (cadr inst))))
               (if is-urem?
                   (list (cons '_sh_r (string-append "(scm-urem64 r_ret " d ")"))
                         (cons 'arg2 "_sh_r") (cons 'r_ret "_sh_r"))
                   (list (cons '_sh_d d) (cons '_sh_a "r_ret")
                         (cons 'arg2 (if is-idiv? "(scm-irem64 _sh_a _sh_d)" "(scm-urem64 _sh_a _sh_d)"))
                         (cons 'r_ret (if is-idiv? "(scm-idiv64 _sh_a _sh_d)" "(scm-udiv64 _sh_a _sh_d)")))))
             (list (cons (%sh-opnd-target-sym (cadr inst))
                         (string-append (if is-urem? "(scm-urem64 " "(scm-udiv64 ")
                                        (%sh-opnd-read (caddr inst)) " " (%sh-opnd-read (cadddr inst)) ")"))))))
      ((eq? op '%shr)
       (let ((a (if (= (length inst) 3) (cadr inst) (caddr inst)))
             (b (if (= (length inst) 3) (caddr inst) (cadddr inst))))
         (list (cons (%sh-opnd-target-sym (cadr inst))
                     (string-append "(scm-shr " (%sh-opnd-read a) " " (%sh-opnd-read b) ")")))))
      ((eq? op '%c-bitop)
       (let ((h (assq (cadr inst) *scheme-bitop-fns*)))
         (list (cons (%sh-opnd-target-sym (caddr inst))
                     (string-append "(" (if h (cdr h) "scm-clz64") " " (%sh-opnd-read (cadddr inst)) ")")))))
      ((memq op '(%box-fixnum %unbox-fixnum))
       (list (cons (%sh-opnd-target-sym (cadr inst))
                   (string-append (if (eq? op '%box-fixnum) "(scm-shl " "(scm-sar ")
                                  (%sh-opnd-read (caddr inst)) " 2)"))))
      ((memq op '(%trunc %zext %sext))
       (list (cons (%sh-opnd-target-sym (caddr inst))
                   (%sh-width-expr (cadr inst) (%sh-opnd-read (cadddr inst)) (eq? op '%sext)))))
      ((memq op '(%cmp %raw-cmp))
       (list (cons 'fl_a (string-append "(scm-u64 " (%sh-opnd-read (cadr inst)) ")"))
             (cons 'fl_b (string-append "(scm-u64 " (%sh-opnd-read (caddr inst)) ")"))))
      ((eq? op '%set-boolean)
       (let ((cc (if (symbol? (caddr inst)) (symbol->string (caddr inst)) (caddr inst))))
         (list (cons (%sh-opnd-target-sym (cadr inst)) (string-append "(if (scm-cc? fl_a fl_b '" cc ") 111 47)")))))
      ((memq op '(%setb %setbe %seta %setae))
       (if (= (length inst) 2)
           (let ((cc (substring (symbol->string op) 1 (string-length (symbol->string op)))))
             (list (cons (%sh-opnd-target-sym (cadr inst)) (string-append "(if (scm-cc? fl_a fl_b '" cc ") 1 0)"))))
           (let ((cmp-op (cdr (assq op '((%setb . "<") (%setbe . "<=") (%seta . ">") (%setae . ">="))))))
             (list (cons (%sh-opnd-target-sym (cadr inst))
                         (string-append "(if (" cmp-op " (scm-u64 " (%sh-opnd-read (caddr inst))
                                        ") (scm-u64 " (%sh-opnd-read (cadddr inst)) ")) 1 0)"))))))
      ((eq? op '%load)
       (list (cons (%sh-opnd-target-sym (cadr inst))
                   (string-append "(scm-u64 " (symbol->string (%sh-slot-sym (cadddr inst))) ")"))))
      ((eq? op '%store)
       (list (cons (%sh-slot-sym (caddr inst)) (string-append "(scm-u64 " (%sh-opnd-read (cadddr inst)) ")"))))
      ((eq? op '%load-typed)
       (list (cons (%sh-opnd-target-sym (caddr inst))
                   (%sh-width-expr (cadr inst) (symbol->string (%sh-slot-sym (car (cddddr inst)))) #t))))
      ((eq? op '%store-typed)
       (list (cons (%sh-slot-sym (cadddr inst))
                   (%sh-width-expr (cadr inst) (%sh-opnd-read (car (cddddr inst))) #f))))
      ((eq? op '%direct-call)
       (let ((lbl (cadr inst)))
         (list (cons 'r_ret
                     (if (memq lbl fn-syms)
                         (string-append "(scm-u64 " (%sh-format-call lbl fn-params-map caller-vars) ")")
                         (string-append "(error \"Unsupported runtime slow-path in scheme-high\" \""
                                        (scheme-escape-string (%scheme-sym-or-str->raw lbl)) "\")"))))))
      ((memq op '(%c-call %call-foreign))
       (list (cons 'r_ret
                   (string-append "(scm-u64 " (%sh-format-call (%sh-raw-fn-sym (cadr inst)) fn-params-map caller-vars) ")"))))
      (else (error "SCHEME-HIGH: unexpected instruction" inst)))))

(define (%sh-emit-block-body insts next-lbl state-vars fn-syms fn-params-map)
  (let loop ((is insts) (binds '()) (avail state-vars))
    (if (null? is)
        (%sh-wrap-let (reverse binds) "let*" (if next-lbl (%sh-format-bb-call next-lbl state-vars) "r_ret"))
        (let* ((inst (car is))
               (op (car inst))
               (fall (if next-lbl (%sh-format-bb-call next-lbl state-vars) "r_ret")))
          (cond
            ((eq? op '__scm_cbranch)
             (let* ((br (cadr inst)) (bop (car br)) (fc (%sh-format-bb-call (caddr inst) state-vars)))
               (%sh-wrap-let (reverse binds) "let*"
                 (cond ((eq? bop '%jump-cond)
                        (let ((cc (if (symbol? (cadr br)) (symbol->string (cadr br)) (cadr br))))
                          (string-append "(if (scm-cc? fl_a fl_b '" cc ") "
                                         (%sh-format-bb-call (caddr br) state-vars) " " fc ")")))
                       ((eq? bop '%jump-if-false)
                        (string-append "(if (= " (%sh-opnd-read (cadr br)) " 47) "
                                       (%sh-wrap-block-target (caddr br) (if (pair? (cdddr br)) (cadddr br) '()) state-vars) " " fc ")"))
                       ((eq? bop '%jump-if-zero)
                        (string-append "(if (scm-cc? fl_a fl_b 'je) " (%sh-format-bb-call (cadr br) state-vars) " " fc ")"))
                       (else (error "SCHEME-HIGH: unexpected cbranch" br))))))
            ((eq? op '%return) (%sh-wrap-let (reverse binds) "let*" "r_ret"))
            ((memq op '(%jump %direct-jump))
             (%sh-wrap-let (reverse binds) "let*"
               (if (memq (cadr inst) fn-syms)
                   (%sh-format-call (cadr inst) fn-params-map avail)
                   (%sh-wrap-block-target (cadr inst) (if (pair? (cddr inst)) (caddr inst) '()) state-vars))))
            ((eq? op '%jump-if)
             (%sh-wrap-let (reverse binds) "let*"
               (let ((re (cdr (cdddr inst))))
                 (string-append "(if (not (= " (%sh-opnd-read (cadr inst)) " 47)) "
                                (%sh-wrap-block-target (caddr inst) (cadddr inst) state-vars) " "
                                (%sh-wrap-block-target (car re) (cadr re) state-vars) ")"))))
            ((eq? op '%jump-if-false)
             (%sh-wrap-let (reverse binds) "let*"
               (string-append "(if (= " (%sh-opnd-read (cadr inst)) " 47) "
                              (%sh-wrap-block-target (caddr inst) (if (pair? (cdddr inst)) (cadddr inst) '()) state-vars) " " fall ")")))
            ((eq? op '%jump-cond)
             (let ((cc (if (symbol? (cadr inst)) (symbol->string (cadr inst)) (cadr inst))))
               (%sh-wrap-let (reverse binds) "let*"
                 (string-append "(if (scm-cc? fl_a fl_b '" cc ") "
                                (%sh-format-bb-call (caddr inst) state-vars) " " fall ")"))))
            ((eq? op '%jump-if-zero)
             (%sh-wrap-let (reverse binds) "let*"
               (string-append "(if (scm-cc? fl_a fl_b 'je) " (%sh-format-bb-call (cadr inst) state-vars) " " fall ")")))
            ((eq? op '%switch)
             (let* ((has-def-args? (= (length inst) 5))
                    (def-args (if (and has-def-args? (list? (cadddr inst))) (cadddr inst) '()))
                    (cases (if has-def-args? (car (cddddr inst)) (if (pair? (cdddr inst)) (cadddr inst) '())))
                    (clauses (let clp ((cs cases) (acc '()))
                               (if (null? cs)
                                   (reverse acc)
                                   (let* ((c (car cs))
                                          (rv (car c))
                                          (cv (if (and (integer? rv) (> rv 9223372036854775807)) (- rv 18446744073709551616) rv))
                                          (ca (if (and (pair? (cddr c)) (list? (caddr c))) (caddr c) '())))
                                     (clp (cdr cs) (cons (string-append "((" (number->string cv) ") "
                                                                        (%sh-wrap-block-target (cadr c) ca state-vars) ")") acc))))))
                    (def-c (string-append "(else " (%sh-wrap-block-target (caddr inst) def-args state-vars) ")")))
               (%sh-wrap-let (reverse binds) "let*"
                 (let jn ((cs (append clauses (list def-c))) (acc (string-append "(case (scm-s64 " (%sh-opnd-read (cadr inst)) ")")))
                   (if (null? cs) (string-append acc ")") (jn (cdr cs) (string-append acc " " (car cs))))))))
            (else
             (let ((nb (%sh-emit-nonterm-binds inst fn-syms fn-params-map avail)))
               (let ((na (let ap ((bs nb) (a avail)) (if (null? bs) a (ap (cdr bs) (%sh-append-unique a (caar bs)))))))
                 (loop (cdr is) (append (reverse nb) binds) na)))))))))

(define (%sh-join-syms syms)
  (let loop ((xs syms) (acc ""))
    (cond ((null? xs) acc)
          ((string=? acc "") (loop (cdr xs) (symbol->string (car xs))))
          (else (loop (cdr xs) (string-append acc " " (symbol->string (car xs))))))))

(define (%sh-single-block-simple? blocks)
  (and (= (length blocks) 1)
       (let ((lbl (caar blocks))
             (dce? (backend-dce-output?)))
         (if (and dce? (null? (cdar blocks)))
             #t
             (let loop ((is (cdar blocks)) (has-ret? dce?))
               (if (null? is)
                   has-ret?
                   (let ((inst (car is)))
                     (if (not (pair? inst))
                         (loop (cdr is) has-ret?)
                         (let ((op (car inst)))
                           (cond
                             ((memq op '(__scm_cbranch %jump-cond %jump-if %jump-if-false %jump-if-zero %switch)) #f)
                             ((memq op '(%jump %direct-jump)) (not (eq? (cadr inst) lbl)))
                             ((eq? op '%return) #t)
                             (else (loop (cdr is)
                                         (or has-ret? (memq op '(%mov %direct-call %c-call %call-foreign %add %raw-add %sub %raw-sub %imul %raw-mul %load %load-typed)))))))))))))))

(define (%sh-emit-single-block-body insts params fn-syms fn-params-map)
  (let loop ((is insts) (binds '()) (avail params))
    (if (null? is)
        (%sh-wrap-let (reverse binds) "let*" (if (memq 'r_ret avail) "r_ret" "0"))
        (let* ((inst (car is)) (op (car inst)))
          (cond
            ((eq? op '%return) (%sh-wrap-let (reverse binds) "let*" (if (memq 'r_ret avail) "r_ret" "0")))
            ((memq op '(%jump %direct-jump))
             (%sh-wrap-let (reverse binds) "let*" (%sh-format-call (cadr inst) fn-params-map avail)))
            (else
             (let ((nb (%sh-emit-nonterm-binds inst fn-syms fn-params-map avail)))
               (let ((na (let ap ((bs nb) (a avail)) (if (null? bs) a (ap (cdr bs) (%sh-append-unique a (caar bs)))))))
                 (loop (cdr is) (append (reverse nb) binds) na)))))))))

(define (%sh-emit-function! fn-sym blocks params fn-syms fn-params-map)
  (let* ((state-vars (%sh-collect-block-vars blocks fn-syms fn-params-map))
         (fname (scheme-sanitize-ident "fn_" fn-sym))
         (param-s (%sh-join-syms params)))
    (emit (string-append "(define (" fname (if (string=? param-s "") "" (string-append " " param-s)) ")"))
    (if (%sh-single-block-simple? blocks)
        (emit (string-append "  " (%sh-emit-single-block-body (cdar blocks) params fn-syms fn-params-map) ")"))
        (let* ((state-s (%sh-join-syms state-vars))
               (init-args (let loop ((vs state-vars) (acc ""))
                            (if (null? vs)
                                acc
                                (let ((v (if (memq (car vs) params) (symbol->string (car vs)) "0")))
                                  (loop (cdr vs) (if (string=? acc "") v (string-append acc " " v))))))))
          (emit "  (letrec")
          (emit "    (")
          (let bloop ((bs blocks))
            (if (pair? bs)
                (let* ((blk (car bs))
                       (next-lbl (if (pair? (cdr bs)) (caadr bs) #f)))
                  (emit (string-append "      (" (scheme-sanitize-ident "bb_" (car blk)) " (lambda (" state-s ")"))
                  (emit (string-append "        " (%sh-emit-block-body (cdr blk) next-lbl state-vars fn-syms fn-params-map) "))"))
                  (bloop (cdr bs)))))
          (emit "    )")
          (emit (string-append "    (" (scheme-sanitize-ident "bb_" (caar blocks))
                               (if (string=? init-args "") "" (string-append " " init-args)) ")))"))))
    (emit "")))

;; -----------------------------------------------------------------------
;; 5. Minimal High-Level R7RS-small Prelude (Zero Linear Memory)
;; -----------------------------------------------------------------------

(define (%sh-emit-prelude! uses-div? uses-bitops? uses-cmp? c99-entry?)
  (%scheme-emit-blob! ";;; Generated by Proteus R7RS-small Scheme Backend (Phase S3: --target=scheme-high)\n;;; Pure-functional high-level output (no linear memory, no regs/fregs vectors)\n(import (scheme base) (scheme write) (scheme process-context))\n")
  (%scheme-emit-core-arith-prelude!)
  (if uses-div?
            (%scheme-emit-blob! "(define (scm-idiv64 a b) (let ((sa (scm-s64 a)) (sb (scm-s64 b))) (cond ((= sb 0) (error \"Division by zero\")) ((and (= sa -9223372036854775808) (= sb -1)) *scm-sign64*) (else (scm-u64 (quotient sa sb))))))\n(define (scm-irem64 a b) (let ((sa (scm-s64 a)) (sb (scm-s64 b))) (cond ((= sb 0) (error \"Remainder by zero\")) ((and (= sa -9223372036854775808) (= sb -1)) 0) (else (scm-u64 (remainder sa sb))))))\n(define (scm-udiv64 a b) (let ((ua (scm-u64 a)) (ub (scm-u64 b))) (if (= ub 0) (error \"Unsigned division by zero\") (quotient ua ub))))\n(define (scm-urem64 a b) (let ((ua (scm-u64 a)) (ub (scm-u64 b))) (if (= ub 0) (error \"Unsigned remainder by zero\") (remainder ua ub))))"))
  (if uses-cmp?
            (%scheme-emit-blob! "(define (scm-cc? s1 s2 cc)\n  (case cc\n    ((je sete) (= s1 s2))\n    ((jne setne) (not (= s1 s2)))\n    ((jl setl) (< (scm-s64 s1) (scm-s64 s2)))\n    ((jle setle) (<= (scm-s64 s1) (scm-s64 s2)))\n    ((jg setg) (> (scm-s64 s1) (scm-s64 s2)))\n    ((jge setge) (>= (scm-s64 s1) (scm-s64 s2)))\n    ((jb setb) (< s1 s2))\n    ((jbe setbe) (<= s1 s2))\n    ((ja seta) (> s1 s2))\n    ((jae setae) (>= s1 s2))\n    ((jp jpe) #f)\n    ((jnp jpo) #t)\n    (else (error \"Unknown condition code\" cc))))"))
  (if uses-bitops? (%scheme-emit-bitop-runtime!))
  (if (not c99-entry?)
            (%scheme-emit-blob! "(define (scm-decode-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (scm-s64 (scm-sar u 2)))\n      ((= u 47) #f)\n      ((= u 111) #t)\n      ((= u 63) '())\n      ((= (modulo u 256) 14) (integer->char (scm-u8 (scm-sar u 8))))\n      (else u))))\n(define (scm-print-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (display (scm-s64 (scm-sar u 2))) (newline))\n      ((= u 47) (display \"#f\") (newline))\n      ((= u 111) (display \"#t\") (newline))\n      ((= u 63) (display \"()\") (newline))\n      ((= (modulo u 256) 14) (write (integer->char (scm-u8 (scm-sar u 8)))) (newline))\n      (else (display u) (newline)))))"))
  (emit ""))

;; -----------------------------------------------------------------------
;; 6. Public Entrypoints
;; -----------------------------------------------------------------------

(define (%sh-build-extra-runtime-entries)
  (let* ((div-forms (%scheme-capture-forms
                     (lambda ()
                       (%scheme-emit-blob! "(define (scm-idiv64 a b) (let ((sa (scm-s64 a)) (sb (scm-s64 b))) (cond ((= sb 0) (error \"Division by zero\")) ((and (= sa -9223372036854775808) (= sb -1)) *scm-sign64*) (else (scm-u64 (quotient sa sb))))))\n(define (scm-irem64 a b) (let ((sa (scm-s64 a)) (sb (scm-s64 b))) (cond ((= sb 0) (error \"Remainder by zero\")) ((and (= sa -9223372036854775808) (= sb -1)) 0) (else (scm-u64 (remainder sa sb))))))\n(define (scm-udiv64 a b) (let ((ua (scm-u64 a)) (ub (scm-u64 b))) (if (= ub 0) (error \"Unsigned division by zero\") (quotient ua ub))))\n(define (scm-urem64 a b) (let ((ua (scm-u64 a)) (ub (scm-u64 b))) (if (= ub 0) (error \"Unsigned remainder by zero\") (remainder ua ub))))"))))
         (cmp-forms (%scheme-capture-forms
                     (lambda ()
                       (%scheme-emit-blob! "(define (scm-cc? s1 s2 cc)\n  (case cc\n    ((je sete) (= s1 s2))\n    ((jne setne) (not (= s1 s2)))\n    ((jl setl) (< (scm-s64 s1) (scm-s64 s2)))\n    ((jle setle) (<= (scm-s64 s1) (scm-s64 s2)))\n    ((jg setg) (> (scm-s64 s1) (scm-s64 s2)))\n    ((jge setge) (>= (scm-s64 s1) (scm-s64 s2)))\n    ((jb setb) (< s1 s2))\n    ((jbe setbe) (<= s1 s2))\n    ((ja seta) (> s1 s2))\n    ((jae setae) (>= s1 s2))\n    ((jp jpe) #f)\n    ((jnp jpo) #t)\n    (else (error \"Unknown condition code\" cc))))"))))
         (bit-forms (%scheme-capture-forms %scheme-emit-bitop-runtime!))
         (io-forms (%scheme-capture-forms
                    (lambda ()
                      (%scheme-emit-blob! "(define (scm-decode-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (scm-s64 (scm-sar u 2)))\n      ((= u 47) #f)\n      ((= u 111) #t)\n      ((= u 63) '())\n      ((= (modulo u 256) 14) (integer->char (scm-u8 (scm-sar u 8))))\n      (else u))))\n(define (scm-print-value v)\n  (let ((u (scm-u64 v)))\n    (cond\n      ((= (modulo u 4) 0) (display (scm-s64 (scm-sar u 2))) (newline))\n      ((= u 47) (display \"#f\") (newline))\n      ((= u 111) (display \"#t\") (newline))\n      ((= u 63) (display \"()\") (newline))\n      ((= (modulo u 256) 14) (write (integer->char (scm-u8 (scm-sar u 8)))) (newline))\n      (else (display u) (newline)))))")))))
    (append div-forms (append cmp-forms (append bit-forms io-forms)))))

(define (emit-scheme-high-opts prog gc-mode strict?)
  (let ((top-asm (backend-program-clause-val prog 'top-asm '())))
    (if (pair? top-asm)
        (error "Scheme backend Fail-Closed: top-asm is not supported (CWE-94)" top-asm)))
  (let* ((tu-c99? (eq? gc-mode 'c-tu))
         (funcs-clause (assq '%lir-functions (cdr prog)))
         (funcs (if funcs-clause (cdr funcs-clause) '()))
         (fn-syms (let lp ((fs funcs) (acc '()))
                    (if (null? fs) (reverse acc) (lp (cdr fs) (cons (cadar fs) acc)))))
         (check (%sh-check-program prog fn-syms)))
    (if (not (eq? check 'ok))
        (let ((reason (%sh-sanitize-comment (cdr check))))
          (if strict?
              (error "SCHEME-HIGH-001: Program not eligible for --target=scheme-high" reason)
              (begin
                (emit (string-append ";;; [scheme-high] Fallback to Tier 1 (linear-memory R7RS): " reason))
                (emit-scheme prog gc-mode))))
        (let ((prev-cont (car *scheme-backend-cont-seq*)))
          (guard (ex (else
                      (backend-reset-block-params! *scheme-backend-block-params*)
                      (set-car! *scheme-backend-cont-seq* prev-cont)
                      (raise ex)))
            (set-car! *scheme-backend-cont-seq* 0)
            (let* ((main-clause (assq '%lir-main (cdr prog)))
                   (main-body (if main-clause (cdr (assq 'body (cdr main-clause))) '()))
                   (c99-entry? (and tu-c99? (%scheme-program-has-fn? funcs 'main)))
                   (div-box (cons #f '()))
                   (bit-box (cons #f '()))
                   (cmp-box (cons #f '()))
                   (_ (%sh-scan-prog-features! prog div-box bit-box cmp-box))
                   (fn-blocks-map
                    (let loop ((fs funcs) (acc '()))
                      (if (null? fs)
                          (reverse acc)
                          (let* ((fn (car fs)) (b (assq 'body (cddr fn))))
                            (backend-reset-block-params! *scheme-backend-block-params*)
                            (loop (cdr fs) (cons (cons (cadr fn) (scheme-split-mid-cond-blocks (scheme-flatten-body (if b (cdr b) '())))) acc))))))
                   (fn-params-map (%sh-infer-all-params fn-blocks-map fn-syms))
                   (emit-body!
                    (lambda ()
                      (for-each
                       (lambda (fn)
                         (let* ((fsym (cadr fn))
                                (b (assq 'body (cddr fn))))
                           (backend-reset-block-params! *scheme-backend-block-params*)
                           (%sh-emit-function! fsym (scheme-split-mid-cond-blocks (scheme-flatten-body (if b (cdr b) '())))
                                               (cdr (assq fsym fn-params-map)) fn-syms fn-params-map)))
                       funcs)
                      (if c99-entry?
                          (%scheme-emit-blob! "(define (scm-run-main!)\n  (exit (scm-u8 (fn_main))))\n\n(scm-run-main!)")
                          (begin
                            (backend-reset-block-params! *scheme-backend-block-params*)
                            (%sh-emit-function! '__scheme_entry (scheme-split-mid-cond-blocks (scheme-flatten-body main-body)) '() fn-syms fn-params-map)
                            (%scheme-emit-blob! "(define (scm-run-main!)\n  (let ((res (fn___scheme_entry)))\n    (if (equal? (get-environment-variable \"PROTEUS_PRINT_RESULT\") \"1\")\n        (begin (scm-print-value res) (exit 0))\n        (scm-decode-value res))))\n\n(scm-run-main!)"))))))
              (if (backend-dce-output?)
                  (let* ((body-lines (scheme-capture-emitted-lines emit-body!))
                         (scan (scheme-scan-runtime-refs body-lines))
                         (extra (%sh-build-extra-runtime-entries)))
                    (scheme-emit-treeshaken-runtime! #f #f (car scan) extra (cdr scan))
                    (for-each emit body-lines))
                  (begin
                    (%sh-emit-prelude! (car div-box) (car bit-box) (car cmp-box) c99-entry?)
                    (emit-body!)))
              (backend-reset-block-params! *scheme-backend-block-params*)
              (set-car! *scheme-backend-cont-seq* prev-cont)
              #t))))))

(define (emit-scheme-high prog gc-mode)
  (emit-scheme-high-opts prog gc-mode #f))
