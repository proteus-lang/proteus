;;; =======================================================================
;;; Proteus Compiler Pass 124: LIR Procedure Invocations & Call ABI Pass
;;; Conforms to DSN-33 Architecture Specification & Issue #583, #625
;;; =======================================================================
;;; Lowers general closure calls and direct static-label calls into LIR instructions,
;;; handling System V AMD64 register argument passing (rdi, rsi, rdx, rcx, r8, r9),
;;; stack spill argument evaluation, frame shift alignment, Tail Call Optimization (TCO),
;;; and exact GC safepoint registration.
;;; =======================================================================

(define *arg-registers* '(%arg0 %arg1 %arg2 %arg3 %arg4 %arg5))

;; Issue #1231: Reverse stack-passed argument slice (args 6..num-args-1) in-place
;; so that callee always observes arg i (i >= 6) at [callee_sp + 8 * (i - 5)].
;; Uses %tmp1 and %ret only (preserving %tmp0 closure pointer).
(define (lir-emit-reverse-stack-args! frame-shift num-stack-args)
  (let loop ((lo 0) (hi (- num-stack-args 1)))
    (if (< lo hi)
        (let ((off-lo (- (* lo 8) frame-shift))
              (off-hi (- (* hi 8) frame-shift)))
          (emit-lir! (list '%load '%tmp1 '%sp off-lo))
          (emit-lir! (list '%load '%ret '%sp off-hi))
          (emit-lir! (list '%store '%sp off-lo '%ret))
          (emit-lir! (list '%store '%sp off-hi '%tmp1))
          (loop (+ lo 1) (- hi 1))))))

;; Match compute-stackmap-bitmap slot order after reversing stack args (indices 6+).
(define (lir-reorder-stack-args-for-bitmap args)
  (if (<= (length args) 6)
      args
      (let split ((xs args) (i 0) (head '()))
        (if (< i 6)
            (split (cdr xs) (+ i 1) (cons (car xs) head))
            (append (reverse head) (reverse xs))))))

(define (lir-compile-call proc args si env tail?)
  (let* ((num-args (length args))
         (cur-params-entry (assq '%num-params env))
         (cur-num-params (if cur-params-entry (cdr cur-params-entry) #f))
         (variadic-entry (assq '%variadic-fn env))
         (is-variadic? (and variadic-entry (cdr variadic-entry)))
         (stack-vars (get-stack-vars env))
         (is-stack-closure? (and (symbol? proc) (memq proc stack-vars)))
         (can-tco? (and tail?
                        (not is-stack-closure?)
                        (if cur-num-params
                            (or (and (not is-variadic?) (= cur-num-params num-args))
                                (and (<= cur-num-params 6) (<= num-args 6))
                                (and is-variadic? (<= num-args 6)))
                            #f)))
         (frame-shift (align-frame-shift (if (= num-args 0)
                                             (- 0 si)
                                             (- (* 8 (- num-args 1)) si))))
         (aligned-si (if (= num-args 0)
                         (- 0 frame-shift)
                         (- (* 8 (- num-args 1)) frame-shift))))
    ;; 1. Evaluate arguments sequentially and place into temporary stack slots
    (let loop ((as args) (curr-si aligned-si))
      (if (not (null? as))
          (begin
            (track-lir-si! curr-si)
            (lir-compile-expr (car as) curr-si env #f)
            (emit-lir! (list '%store '%sp curr-si '%ret))
            (loop (cdr as) (- curr-si 8)))))

    (let ((end-args-si (- aligned-si (* num-args 8))))
      (track-lir-si! end-args-si)
      ;; 2. Evaluate procedure expression -> RAX
      (lir-compile-expr proc end-args-si env #f)
      (emit-lir! '(%mov %tmp0 %ret))

      (if can-tco?
          ;; --- TAIL CALL OPTIMIZATION (TCO) ---
          (begin
            (let loop ((i 0))
              (if (< i num-args)
                  (if (< i 6)
                      (let ((temp-offset (- aligned-si (* i 8)))
                            (reg (list-ref *arg-registers* i)))
                        (emit-lir! (list '%load reg '%sp temp-offset))
                        (loop (+ i 1)))
                      (let ((temp-offset (- aligned-si (* i 8)))
                            (param-offset (* 8 (- i 5))))
                        (emit-lir! (list '%load '%tmp1 '%sp temp-offset))
                        (emit-lir! (list '%store '%sp param-offset '%tmp1))
                        (loop (+ i 1))))))
            (emit-lir! '(%load %tmp1 %tmp0 -1))
            (emit-lir! (list '%mov '%ret (* num-args 4)))
            (emit-lir! '(%jump %tmp1)))

          ;; --- NON-TAIL CALL ---
          (let* ((bitmap-args (lir-reorder-stack-args-for-bitmap args))
                 (bitmap (compute-stackmap-bitmap frame-shift aligned-si bitmap-args env))
                 (safepoint-lbl (new-safepoint-label!)))
            (record-safepoint! safepoint-lbl frame-shift bitmap)
            ;; Load register arguments (0..min(num-args, 6)-1)
            (let loop ((i 0))
              (if (and (< i num-args) (< i 6))
                  (let ((temp-offset (- aligned-si (* i 8)))
                        (reg (list-ref *arg-registers* i)))
                    (emit-lir! (list '%load reg '%sp temp-offset))
                    (loop (+ i 1)))))
            (if (> num-args 6)
                (lir-emit-reverse-stack-args! frame-shift (- num-args 6)))
            (emit-lir! (list '%mov '%ret (* num-args 4)))
            (emit-lir! (list '%call-closure frame-shift safepoint-lbl)))))))

(define (direct-call-simple-arg? arg env)
  (cond
    ((integer? arg)
     (let ((q (quotient arg 1073741824)))
       (and (< q 536870912) (> q -536870912))))
    ((and (symbol? arg) (number? (env-stack-slot? arg env))) #t)
    ((and (pair? arg) (eq? (car arg) '%unbox-fixnum))
     (let ((inner (cadr arg)))
       (or (integer? inner)
           (and (symbol? inner)
                (number? (env-stack-slot? inner env))
                (memq inner (get-raw-vars env))))))
    (else #f)))

(define (every-direct-simple-arg? args env)
  (let loop ((as args))
    (if (null? as)
        #t
        (and (direct-call-simple-arg? (car as) env)
             (loop (cdr as))))))

(define (emit-direct-simple-arg! arg reg env)
  (cond
    ((integer? arg)
     (emit-lir! (list '%mov reg (* arg 4))))
    ((symbol? arg)
     (let ((slot (env-stack-slot? arg env)))
       (emit-lir! (list '%load reg '%sp slot))))
    ((and (pair? arg) (eq? (car arg) '%unbox-fixnum))
     (let ((inner (cadr arg)))
       (if (integer? inner)
           (emit-lir! (list '%mov reg inner))
           (let ((slot (env-stack-slot? inner env)))
             (emit-lir! (list '%load reg '%sp slot))))))))

(define (lir-compile-direct-call label args si env tail?)
  (let* ((num-args (length args))
         (cur-params-entry (assq '%num-params env))
         (cur-num-params (if cur-params-entry (cdr cur-params-entry) #f))
         (variadic-entry (assq '%variadic-fn env))
         (is-variadic? (and variadic-entry (cdr variadic-entry)))
         (can-tco? (and tail?
                        (if cur-num-params
                            (or (and (not is-variadic?) (= cur-num-params num-args))
                                (and (<= cur-num-params 6) (<= num-args 6))
                                (and is-variadic? (<= num-args 6)))
                            #f)))
         (cur-fn-entry (assq '%current-func env))
         (is-self-call (and cur-fn-entry (eq? (cdr cur-fn-entry) label)))
         (loop-head-entry (and is-self-call (assq '%self-loop-head env)))
         (self-loop-head (if loop-head-entry (cdr loop-head-entry) #f))
         (direct-simple? (and (<= num-args 6) (every-direct-simple-arg? args env))))
    (if direct-simple?
        ;; Fast path: All arguments are immediate constants or stack variables (no temp stack spill needed)
        (let ((frame-shift (align-frame-shift (- 0 si))))
          (let loop ((as args) (i 0))
            (if (not (null? as))
                (begin
                  (emit-direct-simple-arg! (car as) (list-ref *arg-registers* i) env)
                  (loop (cdr as) (+ i 1)))))
          (if can-tco?
              (if (and self-loop-head (not is-variadic?) (= cur-num-params num-args))
                  (emit-lir! (list '%jump self-loop-head))
                  (begin
                    (if (not (unboxed-fn? label))
                        (emit-lir! (list '%mov '%ret (* num-args 4))))
                    (emit-lir! (list '%direct-jump label))))
              (let ((is-unboxed? (unboxed-fn? label)))
                (if (not is-unboxed?)
                    (let* ((bitmap (compute-stackmap-bitmap frame-shift (- 0 frame-shift) '() env))
                           (safepoint-lbl (new-safepoint-label!)))
                      (record-safepoint! safepoint-lbl frame-shift bitmap)
                      (emit-lir! (list '%mov '%ret (* num-args 4)))
                      (emit-lir! (list '%direct-call label frame-shift safepoint-lbl)))
                    (emit-lir! (list '%direct-call label frame-shift))))))
        ;; Standard path: Evaluate arguments sequentially into temporary stack slots
        (let* ((frame-shift (align-frame-shift (if (= num-args 0)
                                                   (- 0 si)
                                                   (- (* 8 (- num-args 1)) si))))
               (aligned-si (if (= num-args 0)
                               (- 0 frame-shift)
                               (- (* 8 (- num-args 1)) frame-shift))))
          ;; 1. Evaluate arguments sequentially and place into temporary stack slots
          (let loop ((as args) (curr-si aligned-si))
            (if (not (null? as))
                (begin
                  (track-lir-si! curr-si)
                  (lir-compile-expr (car as) curr-si env #f)
                  (emit-lir! (list '%store '%sp curr-si '%ret))
                  (loop (cdr as) (- curr-si 8)))))

          (if can-tco?
              ;; --- TAIL CALL OPTIMIZATION (TCO) via Direct Jump ---
              (begin
                (let loop ((i 0))
                  (if (< i num-args)
                      (if (< i 6)
                          (let ((temp-offset (- aligned-si (* i 8)))
                                (reg (list-ref *arg-registers* i)))
                            (emit-lir! (list '%load reg '%sp temp-offset))
                            (loop (+ i 1)))
                          (let ((temp-offset (- aligned-si (* i 8)))
                                (param-offset (* 8 (- i 5))))
                            (emit-lir! (list '%load '%tmp1 '%sp temp-offset))
                            (emit-lir! (list '%store '%sp param-offset '%tmp1))
                            (loop (+ i 1))))))
                (if (and self-loop-head (not is-variadic?) (= cur-num-params num-args))
                    (emit-lir! (list '%jump self-loop-head))
                    (begin
                      (if (not (unboxed-fn? label))
                          (emit-lir! (list '%mov '%ret (* num-args 4))))
                      (emit-lir! (list '%direct-jump label)))))

              ;; --- NON-TAIL DIRECT CALL ---
              (let ((is-unboxed? (unboxed-fn? label)))
                (if (not is-unboxed?)
                    (let* ((bitmap-args (lir-reorder-stack-args-for-bitmap args))
                           (bitmap (compute-stackmap-bitmap frame-shift aligned-si bitmap-args env))
                           (safepoint-lbl (new-safepoint-label!)))
                      (record-safepoint! safepoint-lbl frame-shift bitmap)
                      ;; Load register arguments (0..min(num-args, 6)-1)
                      (let loop ((i 0))
                        (if (and (< i num-args) (< i 6))
                            (let ((temp-offset (- aligned-si (* i 8)))
                                  (reg (list-ref *arg-registers* i)))
                              (emit-lir! (list '%load reg '%sp temp-offset))
                              (loop (+ i 1)))))
                      (if (> num-args 6)
                          (lir-emit-reverse-stack-args! frame-shift (- num-args 6)))
                      (emit-lir! (list '%mov '%ret (* num-args 4)))
                      (emit-lir! (list '%direct-call label frame-shift safepoint-lbl)))
                    (begin
                      ;; Load register arguments (0..min(num-args, 6)-1)
                      (let loop ((i 0))
                        (if (and (< i num-args) (< i 6))
                            (let ((temp-offset (- aligned-si (* i 8)))
                                  (reg (list-ref *arg-registers* i)))
                              (emit-lir! (list '%load reg '%sp temp-offset))
                              (loop (+ i 1)))))
                      (if (> num-args 6)
                          (lir-emit-reverse-stack-args! frame-shift (- num-args 6)))
                      (emit-lir! (list '%direct-call label frame-shift))))))))))

