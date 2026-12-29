;;; =======================================================================
;;; Proteus C99 Frontend: SysV AMD64 Type Layout, Bitfields & ABI Classifier
;;; Conforms to System V AMD64 psABI §3.1/§3.2.3, ISO C99 §6.7.2, Issue #918
;;; Zero local `set!` (Proteus AOT safe).
;;; =======================================================================

;;; -----------------------------------------------------------------------
;;; 1. Object Size Bounds & Checked Integer Arithmetic (CWE-190)
;;; -----------------------------------------------------------------------

(define *c99-max-object-size* #x7fffffff) ; 2 GiB - 1 signed object size ceiling

(define (c99-checked-add a b . maybe-err)
  (let ((err-fn (if (pair? maybe-err) (car maybe-err) #f)))
    (if (or (< a 0) (< b 0) (> b (- *c99-max-object-size* a)))
        (if err-fn
            (err-fn "C99-LAY-004" "Object size overflow exceeds SysV C99 maximum object size (CWE-190)")
            (error "Object size overflow" (list a b)))
        (+ a b))))

(define (c99-checked-mul a b . maybe-err)
  (let ((err-fn (if (pair? maybe-err) (car maybe-err) #f)))
    (cond
      ((or (< a 0) (< b 0))
       (if err-fn
           (err-fn "C99-LAY-004" "Negative object size or count in layout computation (CWE-190)")
           (error "Negative size" (list a b))))
      ((or (= a 0) (= b 0)) 0)
      ((> a (quotient *c99-max-object-size* b))
       (if err-fn
           (err-fn "C99-LAY-004" "Object size multiplication overflow exceeds maximum object size (CWE-190)")
           (error "Object size overflow" (list a b))))
      (else (* a b)))))

(define (c99-align-up-checked n align . maybe-err)
  (let ((err-fn (if (pair? maybe-err) (car maybe-err) #f)))
    (if (<= align 1)
        n
        (let ((rem (modulo n align)))
          (if (= rem 0)
              n
              (c99-checked-add n (- align rem) err-fn))))))

;;; -----------------------------------------------------------------------
;;; 2. Layout Records & Scoped Layout Environment (<c-layout-env>)
;;; -----------------------------------------------------------------------

(define-record-type <c-field-layout>
  (%make-c-field-layout name ctype offset bit-offset bit-width storage-unit-offset storage-unit-type anon-chain)
  c-field-layout?
  (name                c-field-layout-name)
  (ctype               c-field-layout-ctype)
  (offset              c-field-layout-offset)
  (bit-offset          c-field-layout-bit-offset)
  (bit-width           c-field-layout-bit-width)
  (storage-unit-offset c-field-layout-storage-unit-offset)
  (storage-unit-type   c-field-layout-storage-unit-type)
  (anon-chain          c-field-layout-anon-chain))

(define-record-type <c-struct-layout>
  (%make-c-struct-layout tag-id kind tag size align fields direct-fields has-fam? complete? eightbytes)
  c-struct-layout?
  (tag-id        c-struct-layout-tag-id)
  (kind          c-struct-layout-kind)
  (tag           c-struct-layout-tag)
  (size          c-struct-layout-size          c-struct-layout-size-set!)
  (align         c-struct-layout-align         c-struct-layout-align-set!)
  (fields        c-struct-layout-fields        c-struct-layout-fields-set!)
  (direct-fields c-struct-layout-direct-fields c-struct-layout-direct-fields-set!)
  (has-fam?      c-struct-layout-has-fam?      c-struct-layout-has-fam?-set!)
  (complete?     c-struct-layout-complete?     c-struct-layout-complete?-set!)
  (eightbytes    c-struct-layout-eightbytes    c-struct-layout-eightbytes-set!))

(define-record-type <c-enum-layout>
  (%make-c-enum-layout tag-id tag complete? enumerators)
  c-enum-layout?
  (tag-id      c-enum-layout-tag-id)
  (tag         c-enum-layout-tag)
  (complete?   c-enum-layout-complete?   c-enum-layout-complete?-set!)
  (enumerators c-enum-layout-enumerators c-enum-layout-enumerators-set!))

(define-record-type <c-layout-env>
  (%make-c-layout-env next-id vec-box)
  c-layout-env?
  (next-id c-layout-env-next-id)
  (vec-box c-layout-env-vec-box))

(define (make-c99-layout-env)
  (%make-c-layout-env (cons 0 '()) (cons (make-vector 64 #f) '())))

(define (c99-layout-env-alloc-tag-id! lenv)
  (let* ((box (c-layout-env-next-id lenv))
         (id (car box)))
    (set-car! box (+ id 1))
    id))

(define (%c99-layout-ensure-cap! lenv idx)
  (let* ((vbox (c-layout-env-vec-box lenv))
         (vec (car vbox))
         (cap (vector-length vec)))
    (if (>= idx cap)
        (let loop ((new-cap (* cap 2)))
          (if (<= new-cap idx)
              (loop (* new-cap 2))
              (let ((nvec (make-vector new-cap #f)))
                (let copy ((i 0))
                  (if (< i cap)
                      (begin
                        (vector-set! nvec i (vector-ref vec i))
                        (copy (+ i 1)))))
                (set-car! vbox nvec)))))))

(define (c99-layout-env-set! lenv tag-id entry)
  (%c99-layout-ensure-cap! lenv tag-id)
  (vector-set! (car (c-layout-env-vec-box lenv)) tag-id entry)
  entry)

(define (c99-layout-env-ref lenv tag-id)
  (let ((vec (car (c-layout-env-vec-box lenv))))
    (if (and (integer? tag-id) (>= tag-id 0) (< tag-id (vector-length vec)))
        (vector-ref vec tag-id)
        #f)))

(define (%c-layout-env-lookup-by-tag lenv kind tag-sym)
  (let ((vec (car (c-layout-env-vec-box lenv)))
        (limit (car (c-layout-env-next-id lenv))))
    (let loop ((i (- limit 1)))
      (if (< i 0)
          #f
          (let ((e (vector-ref vec i)))
            (if (and (c-struct-layout? e)
                     (eq? (c-struct-layout-kind e) kind)
                     (eq? (c-struct-layout-tag e) tag-sym))
                e
                (loop (- i 1))))))))

(define (c-layout-env-lookup-struct lenv tag-sym)
  (%c-layout-env-lookup-by-tag lenv 'struct tag-sym))

(define (c-layout-env-lookup-union lenv tag-sym)
  (%c-layout-env-lookup-by-tag lenv 'union tag-sym))

(define (c99-make-incomplete-struct-layout tag-id kind tag)
  (%make-c-struct-layout tag-id kind tag 0 1 '() '() #f #f #f))

(define (c99-make-incomplete-enum-layout tag-id tag)
  (%make-c-enum-layout tag-id tag #f '()))

;;; -----------------------------------------------------------------------
;;; 3. Completeness, Size, Alignment & Field Lookup Queries
;;; -----------------------------------------------------------------------

(define (c-type-layout-in lenv ty)
  (cond
    ((not lenv) #f)
    ((or (c-struct-ref-type? ty) (c-union-ref-type? ty))
     (c99-layout-env-ref lenv (c-tag-ref-id ty)))
    (else #f)))

(define (c-type-complete? lenv ty)
  (cond
    ((c-atomic-type? ty) (c-type-complete? lenv (c-atomic-inner ty)))
    ((eq? ty 'void) #f)
    ((or (c-arithmetic-type? ty) (c-pointer-type? ty) (c-function-type? ty))
     (if (c-enum-ref-type? ty)
         (let ((el (c99-layout-env-ref lenv (c-tag-ref-id ty))))
           (if el (c-enum-layout-complete? el) #t))
         #t))
    ((c-array-type? ty)
     (let ((len (c-array-length ty)))
       (and (integer? len)
            (>= len 0)
            (c-type-complete? lenv (c-array-elem ty)))))
    ((or (c-struct-ref-type? ty) (c-union-ref-type? ty))
     (let ((sl (c-type-layout-in lenv ty)))
       (and sl (c-struct-layout-complete? sl) #t)))
    ((or (c-struct-type? ty) (c-union-type? ty)) #t)
    (else #f)))

(define (c-type-has-fam? lenv ty)
  (let ((sl (c-type-layout-in lenv ty)))
    (and sl (c-struct-layout-has-fam? sl) #t)))

(define (c-type-size-in lenv t . maybe-err)
  (let ((err-fn (if (pair? maybe-err) (car maybe-err) #f)))
    (cond
      ((c-atomic-type? t) (c-type-size-in lenv (c-atomic-inner t) err-fn))
      ((eq? t 'void) 0)
      ((memq t '(bool i8 u8)) 1)
      ((memq t '(i16 u16)) 2)
      ((memq t '(i32 u32 f32)) 4)
      ((memq t '(i64 u64 f64 cf32)) 8)
      ((memq t '(f80 cf64)) 16)
      ((eq? t 'cf80) 32)
      ((c-enum-type? t) 4)
      ((c-pointer-type? t) 8)
      ((c-function-type? t) 8)
      ((c-array-type? t)
       (let ((cnt (c-array-length t))
             (esz (c-type-size-in lenv (c-array-elem t) err-fn)))
         (if (integer? cnt)
             (c99-checked-mul cnt esz err-fn)
             esz)))
      ((or (c-struct-ref-type? t) (c-union-ref-type? t))
       (let ((sl (c-type-layout-in lenv t)))
         (if sl
             (c-struct-layout-size sl)
             (c-type-size t))))
      (else (c-type-size t)))))

(define (c-type-align-in lenv t)
  (cond
    ((c-atomic-type? t)
     (let* ((inner (c-atomic-inner t))
            (sz (c-type-size-in lenv inner))
            (al (c-type-align-in lenv inner)))
       (if (memv sz '(1 2 4 8)) (max al sz) al)))
    ((eq? t 'void) 1)
    ((memq t '(bool i8 u8)) 1)
    ((memq t '(i16 u16)) 2)
    ((memq t '(i32 u32 f32 cf32)) 4)
    ((memq t '(i64 u64 f64 cf64)) 8)
    ((memq t '(f80 cf80)) 16)
    ((c-enum-type? t) 4)
    ((c-pointer-type? t) 8)
    ((c-function-type? t) 8)
    ((c-array-type? t) (c-type-align-in lenv (c-array-elem t)))
    ((or (c-struct-ref-type? t) (c-union-ref-type? t))
     (let ((sl (c-type-layout-in lenv t)))
       (if sl
           (c-struct-layout-align sl)
           1)))
    (else (c-type-align t))))

(define (%c99-storage-unit-lir-type bytes)
  (case bytes
    ((1) 'u8)
    ((2) 'u16)
    ((3) 'u24)
    ((4) 'u32)
    ((5) 'u40)
    ((6) 'u48)
    ((7) 'u56)
    ((8) 'u64)
    ((9) 'u72)
    (else 'u64)))

(define (c-struct-layout-find-field lenv agg-ty field-sym)
  (let ((sl (c-type-layout-in lenv agg-ty)))
    (if (not sl)
        #f
        (let loop ((fs (c-struct-layout-fields sl)))
          (cond
            ((null? fs) #f)
            ((eq? (c-field-layout-name (car fs)) field-sym) (car fs))
            (else (loop (cdr fs))))))))

;;; -----------------------------------------------------------------------
;;; 4. SysV AMD64 Struct / Union / Bitfield / FAM / Anonymous Layout Engine
;;; -----------------------------------------------------------------------
;;; Member specs passed in: list of (name ctype bit-width-or-#f)
;;; - Normal member: (sym ctype #f)
;;; - FAM member: (sym (array elem #f) #f)
;;; - Named bitfield: (sym int-ctype width)
;;; - Unnamed bitfield / : 0: (#f int-ctype width)
;;; - Anonymous struct/union: (#f aggregate-ref-ctype #f)

(define (%c99-shift-anon-field fl base-off parent-idx)
  (%make-c-field-layout
   (c-field-layout-name fl)
   (c-field-layout-ctype fl)
   (+ base-off (c-field-layout-offset fl))
   (c-field-layout-bit-offset fl)
   (c-field-layout-bit-width fl)
   (if (c-field-layout-storage-unit-offset fl)
       (+ base-off (c-field-layout-storage-unit-offset fl))
       #f)
   (c-field-layout-storage-unit-type fl)
   (cons parent-idx (or (c-field-layout-anon-chain fl) '()))))

(define (c99-compute-struct-layout! lenv tag-id kind tag member-specs . maybe-opts)
  (let ((err-fn (if (pair? maybe-opts) (car maybe-opts) #f))
        (struct-packed? (and (pair? maybe-opts) (pair? (cdr maybe-opts)) (cadr maybe-opts) #t))
        (struct-req-align (if (and (pair? maybe-opts) (pair? (cdr maybe-opts)) (pair? (cddr maybe-opts))
                                   (integer? (caddr maybe-opts)))
                              (caddr maybe-opts)
                              0))
        (is-union? (eq? kind 'union)))
    (let loop ((ms member-specs)
               (idx 0)
               (bit-pos 0)
               (max-bytes 0)
               (max-align 1)
               (has-fam? #f)
               (seen-names '())
               (rev-direct '())
               (rev-fields '()))
      (if (null? ms)
          (let* ((raw-bytes (if is-union?
                                max-bytes
                                (if (= bit-pos 0)
                                    0
                                    (quotient (+ bit-pos 7) 8))))
                 (final-align (max max-align (if (> struct-req-align 0) struct-req-align 1)))
                 (total-sz (if (= raw-bytes 0)
                               0
                               (c99-align-up-checked raw-bytes final-align err-fn)))
                 (existing (and tag-id (c99-layout-env-ref lenv tag-id)))
                 (sl (if existing
                         existing
                         (%make-c-struct-layout tag-id kind tag 0 1 '() '() #f #f #f))))
            (c-struct-layout-size-set! sl total-sz)
            (c-struct-layout-align-set! sl final-align)
            (c-struct-layout-fields-set! sl (reverse rev-fields))
            (c-struct-layout-direct-fields-set! sl (reverse rev-direct))
            (c-struct-layout-has-fam?-set! sl has-fam?)
            (c-struct-layout-complete?-set! sl #t)
            (c-struct-layout-eightbytes-set! sl #f)
            (if tag-id
                (c99-layout-env-set! lenv tag-id sl))
            sl)
          (let* ((m (car ms))
                 (mname (list-ref m 0))
                 (mtype (list-ref m 1))
                 (mbitw (list-ref m 2))
                 (mreq-align (if (>= (length m) 4) (list-ref m 3) 0))
                 (mfield-packed? (and (>= (length m) 5) (list-ref m 4) #t))
                 (eff-packed? (or struct-packed? mfield-packed?))
                 (is-anon-comp? (and (not mname)
                                     (not mbitw)
                                     (or (c-struct-ref-type? mtype)
                                         (c-union-ref-type? mtype))))
                 (is-fam? (and (not mbitw)
                               (c-array-type? mtype)
                               (not (c-array-length mtype)))))
            ;; Check duplicate name among already seen fields
            (if (and mname (memq mname seen-names) err-fn)
                (err-fn "C99-LAY-002"
                        (string-append "Duplicate member '" (symbol->string mname) "' in struct/union")))
            (cond
              ;; Case 1: Bitfield (named or unnamed, including : 0)
              (mbitw
               (let* ((unit-bytes (max 1 (c-type-size-in lenv mtype err-fn)))
                      (unit-bits (* 8 unit-bytes))
                      (nat-fa (max 1 (c-type-align-in lenv mtype)))
                      (fa (if eff-packed?
                              (if (> mreq-align 0) mreq-align 1)
                              (if (> mreq-align 0) (max nat-fa mreq-align) nat-fa)))
                      (su-type (%c99-storage-unit-lir-type unit-bytes)))
                 (cond
                   (is-union?
                    (let* ((new-align (if mname (max max-align fa) max-align))
                           (req-bytes (if (= mbitw 0) 0 (quotient (+ mbitw 7) 8)))
                           (new-max (max max-bytes req-bytes))
                           (p-su-ty (%c99-storage-unit-lir-type (max 1 req-bytes)))
                           (fl (%make-c-field-layout mname mtype 0 0 mbitw 0 (if eff-packed? p-su-ty su-type) #f)))
                      (loop (cdr ms) (+ idx 1) 0 new-max new-align has-fam?
                            (if mname (cons mname seen-names) seen-names)
                            (cons fl rev-direct)
                            (if mname (cons fl rev-fields) rev-fields))))
                   ((= mbitw 0)
                    ;; Zero-width bitfield aligns bit cursor to unit boundary, no align contribution
                    (let* ((rem (modulo bit-pos unit-bits))
                           (next-bit-pos (if (= rem 0) bit-pos (+ bit-pos (- unit-bits rem))))
                           (fl (%make-c-field-layout #f mtype (quotient next-bit-pos 8) 0 0 (quotient next-bit-pos 8) su-type #f)))
                      (loop (cdr ms) (+ idx 1) next-bit-pos max-bytes max-align has-fam?
                            seen-names
                            (cons fl rev-direct)
                            rev-fields)))
                   (eff-packed?
                    ;; GCC packed bitfield: pack tightly at bit-pos with minimal byte-covering storage unit
                    (let* ((start-bit bit-pos)
                           (end-bit (+ start-bit mbitw))
                           (byte-off (quotient start-bit 8))
                           (end-byte (quotient (+ end-bit 7) 8))
                           (span-bytes (max 1 (- end-byte byte-off)))
                           (bit-off (modulo start-bit 8))
                           (p-su-ty (%c99-storage-unit-lir-type span-bytes))
                           (new-align (if mname (max max-align fa) max-align))
                           (fl (%make-c-field-layout mname mtype byte-off bit-off mbitw byte-off p-su-ty #f)))
                      (if (and err-fn (> end-byte *c99-max-object-size*))
                          (err-fn "C99-LAY-001" "Object size overflow in packed bit-field layout"))
                      (loop (cdr ms) (+ idx 1) end-bit max-bytes new-align has-fam?
                            (if mname (cons mname seen-names) seen-names)
                            (cons fl rev-direct)
                            (if mname (cons fl rev-fields) rev-fields))))
                   (else
                    (let* ((rem (modulo bit-pos unit-bits))
                           (start-bit (if (> (+ rem mbitw) unit-bits)
                                          (+ bit-pos (- unit-bits rem))
                                          bit-pos))
                           (end-bit (+ start-bit mbitw))
                           (su-idx (quotient start-bit unit-bits))
                           (su-off (* su-idx unit-bytes))
                           (bit-off (modulo start-bit unit-bits))
                           (byte-off (quotient start-bit 8))
                           (new-align (if mname (max max-align fa) max-align))
                           (fl (%make-c-field-layout mname mtype byte-off bit-off mbitw su-off su-type #f)))
                      (if (and err-fn (> (quotient (+ end-bit 7) 8) *c99-max-object-size*))
                          (err-fn "C99-LAY-001" "Object size overflow in bit-field layout"))
                      (loop (cdr ms) (+ idx 1) end-bit max-bytes new-align has-fam?
                            (if mname (cons mname seen-names) seen-names)
                            (cons fl rev-direct)
                            (if mname (cons fl rev-fields) rev-fields)))))))

              ;; Case 2: Flexible Array Member (T arr[])
              (is-fam?
               (let* ((nat-fa (max 1 (c-type-align-in lenv (c-array-elem mtype))))
                      (fa (if eff-packed?
                              (if (> mreq-align 0) mreq-align 1)
                              (if (> mreq-align 0) (max nat-fa mreq-align) nat-fa)))
                      (aligned-bits (let ((rem (modulo bit-pos (* 8 fa))))
                                      (if (= rem 0) bit-pos (+ bit-pos (- (* 8 fa) rem)))))
                      (off (quotient aligned-bits 8))
                      (new-align (max max-align fa))
                      (fl (%make-c-field-layout mname mtype off #f #f #f #f #f)))
                 (loop (cdr ms) (+ idx 1) aligned-bits max-bytes new-align #t
                       (if mname (cons mname seen-names) seen-names)
                       (cons fl rev-direct)
                       (cons fl rev-fields))))

              ;; Case 3: Normal field or Anonymous struct/union member
              (else
               (let* ((nat-fa (max 1 (c-type-align-in lenv mtype)))
                      (fa (if eff-packed?
                              (if (> mreq-align 0) mreq-align 1)
                              (if (> mreq-align 0) (max nat-fa mreq-align) nat-fa)))
                      (fsz (c-type-size-in lenv mtype err-fn))
                      (off (if is-union?
                               0
                               (let ((cur-byte (quotient (+ bit-pos 7) 8)))
                                 (c99-align-up-checked cur-byte fa err-fn))))
                      (next-bit-pos (if is-union?
                                        0
                                        (* (c99-checked-add off fsz err-fn) 8)))
                      (new-max (if is-union? (max max-bytes fsz) max-bytes))
                      (new-align (max max-align fa))
                      (fl (%make-c-field-layout mname mtype off #f #f #f #f #f)))
                 (if is-anon-comp?
                     (let* ((inner-sl (c-type-layout-in lenv mtype))
                            (inner-fields (if inner-sl (c-struct-layout-fields inner-sl) '())))
                       (let promote ((ifs inner-fields)
                                     (cur-seen seen-names)
                                     (cur-fields rev-fields))
                         (if (null? ifs)
                             (loop (cdr ms) (+ idx 1) next-bit-pos new-max new-align has-fam?
                                   cur-seen
                                   (cons fl rev-direct)
                                   cur-fields)
                             (let* ((ifl (car ifs))
                                    (iname (c-field-layout-name ifl)))
                               (if (and iname (memq iname cur-seen) err-fn)
                                   (err-fn "C99-LAY-002"
                                           (string-append "Anonymous aggregate member '"
                                                          (symbol->string iname)
                                                          "' collides with existing field")))
                               (promote (cdr ifs)
                                        (if iname (cons iname cur-seen) cur-seen)
                                        (cons (%c99-shift-anon-field ifl off idx) cur-fields))))))
                     (loop (cdr ms) (+ idx 1) next-bit-pos new-max new-align has-fam?
                           (if mname (cons mname seen-names) seen-names)
                           (cons fl rev-direct)
                           (if mname (cons fl rev-fields) rev-fields)))))))))))

;;; -----------------------------------------------------------------------
;;; 5. SysV AMD64 psABI §3.2.3 Classification & Unified Param/Ret Planner
;;; -----------------------------------------------------------------------

(define (%c99-abi-merge-class c1 c2)
  (cond
    ((eq? c1 c2) c1)
    ((eq? c1 'NO_CLASS) c2)
    ((eq? c2 'NO_CLASS) c1)
    ((or (eq? c1 'MEMORY) (eq? c2 'MEMORY)) 'MEMORY)
    ((or (eq? c1 'INTEGER) (eq? c2 'INTEGER)) 'INTEGER)
    ((or (eq? c1 'X87) (eq? c2 'X87)
         (eq? c1 'X87UP) (eq? c2 'X87UP)
         (eq? c1 'COMPLEX_X87) (eq? c2 'COMPLEX_X87))
     'MEMORY)
    (else 'SSE)))

(define (%c99-abi-classify-into! lenv vec ty byte-off)
  (cond
    ((or (eq? ty 'void))
     #t)
    ((or (c-integer-type? ty) (c-pointer-type? ty) (c-function-type? ty))
     (let* ((al (c-type-align-in lenv ty))
            (sz (c-type-size-in lenv ty)))
       (if (not (= (modulo byte-off al) 0))
           (vector-set! vec 0 'MEMORY)
           (if (> sz 0)
               (let* ((eb0 (quotient byte-off 8))
                      (eb1 (quotient (+ byte-off sz -1) 8)))
                 (let loop ((i eb0))
                   (if (<= i eb1)
                       (begin
                         (if (< i (vector-length vec))
                             (vector-set! vec i (%c99-abi-merge-class (vector-ref vec i) 'INTEGER)))
                         (loop (+ i 1))))))))))
    ((eq? ty 'cf80)
     (vector-set! vec 0 'MEMORY))
    ((eq? ty 'f80)
     (let ((al (c-type-align-in lenv ty)))
       (if (not (= (modulo byte-off al) 0))
           (vector-set! vec 0 'MEMORY)
           (let ((eb0 (quotient byte-off 8)))
             (if (< eb0 (vector-length vec))
                 (vector-set! vec eb0 (%c99-abi-merge-class (vector-ref vec eb0) 'X87)))
             (if (< (+ eb0 1) (vector-length vec))
                 (vector-set! vec (+ eb0 1) (%c99-abi-merge-class (vector-ref vec (+ eb0 1)) 'X87UP)))))))
    ((c-complex-type? ty)
     (let* ((al (c-type-align-in lenv ty))
            (sz (c-type-size-in lenv ty)))
       (if (not (= (modulo byte-off al) 0))
           (vector-set! vec 0 'MEMORY)
           (let* ((eb0 (quotient byte-off 8))
                  (eb1 (quotient (+ byte-off sz -1) 8)))
             (let loop ((i eb0))
               (if (<= i eb1)
                   (begin
                     (if (< i (vector-length vec))
                         (vector-set! vec i (%c99-abi-merge-class (vector-ref vec i) 'SSE)))
                     (loop (+ i 1)))))))))
    ((c-float-type? ty)
     (let* ((al (c-type-align-in lenv ty))
            (sz (c-type-size-in lenv ty)))
       (if (not (= (modulo byte-off al) 0))
           (vector-set! vec 0 'MEMORY)
           (let* ((eb0 (quotient byte-off 8))
                  (eb1 (quotient (+ byte-off sz -1) 8)))
             (let loop ((i eb0))
               (if (<= i eb1)
                   (begin
                     (if (< i (vector-length vec))
                         (vector-set! vec i (%c99-abi-merge-class (vector-ref vec i) 'SSE)))
                     (loop (+ i 1)))))))))
    ((c-array-type? ty)
     (let ((len (c-array-length ty))
           (elem (c-array-elem ty)))
       (if (integer? len)
           (let ((esz (c-type-size-in lenv elem)))
             (if (> esz 0)
                 (let loop ((i 0))
                   (if (< i len)
                       (begin
                         (%c99-abi-classify-into! lenv vec elem (+ byte-off (* i esz)))
                         (loop (+ i 1))))))))))
    ((or (c-struct-ref-type? ty) (c-union-ref-type? ty))
     (let ((sl (c-type-layout-in lenv ty)))
       (if sl
           (for-each
            (lambda (dfl)
              (let ((bw (c-field-layout-bit-width dfl))
                    (bo (c-field-layout-bit-offset dfl))
                    (foff (c-field-layout-offset dfl))
                    (ftype (c-field-layout-ctype dfl)))
                (cond
                  (bw
                   (if (> bw 0)
                       (let* ((abs-bit0 (+ (* byte-off 8)
                                           (* (c-field-layout-storage-unit-offset dfl) 8)
                                           bo))
                              (abs-bit1 (- (+ abs-bit0 bw) 1))
                              (eb0 (quotient abs-bit0 64))
                              (eb1 (quotient abs-bit1 64)))
                         (let loop ((i eb0))
                           (if (<= i eb1)
                               (begin
                                 (if (< i (vector-length vec))
                                     (vector-set! vec i (%c99-abi-merge-class (vector-ref vec i) 'INTEGER)))
                                 (loop (+ i 1))))))))
                  (else
                   (%c99-abi-classify-into! lenv vec ftype (+ byte-off foff))))))
            (c-struct-layout-direct-fields sl))
           (vector-set! vec 0 'MEMORY))))
    (else
     (vector-set! vec 0 'MEMORY))))

(define (c99-classify-sysv-aggregate lenv ty)
  (let ((sl (c-type-layout-in lenv ty)))
    (if (and sl (c-struct-layout-eightbytes sl))
        (c-struct-layout-eightbytes sl)
        (let* ((sz (c-type-size-in lenv ty))
               (res
                (cond
                  ((= sz 0) 'empty)
                  ((> sz 16) 'MEMORY)
                  (else
                   (let* ((neb (quotient (+ sz 7) 8))
                          (vec (make-vector neb 'NO_CLASS)))
                     (%c99-abi-classify-into! lenv vec ty 0)
                     (let loop ((i 0) (has-mem? #f) (prev-c 'NO_CLASS) (acc '()))
                       (if (= i neb)
                           (if (or has-mem? (eq? prev-c 'X87)) 'MEMORY (reverse acc))
                           (let* ((c (vector-ref vec i))
                                  (bad-x87up? (and (eq? c 'X87UP) (not (eq? prev-c 'X87))))
                                  (bad-x87? (and (eq? prev-c 'X87) (not (eq? c 'X87UP)))))
                             (loop (+ i 1)
                                   (or has-mem? (eq? c 'MEMORY) bad-x87up? bad-x87?)
                                   c
                                   (cons c acc))))))))))
          (if sl (c-struct-layout-eightbytes-set! sl res))
          res))))

(define (c99-sysv-type-abi-class lenv ty)
  (cond
    ((eq? ty 'void) 'VOID)
    ((or (c-struct-ref-type? ty) (c-union-ref-type? ty))
     (c99-classify-sysv-aggregate lenv ty))
    ((eq? ty 'f80)
     (list 'X87 'X87UP))
    ((eq? ty 'cf80)
     (list 'COMPLEX_X87))
    ((eq? ty 'cf32)
     (list 'SSE))
    ((eq? ty 'cf64)
     (list 'SSE 'SSE))
    ((c-float-type? ty)
     (list 'SSE))
    (else
     (list 'INTEGER))))

(define (c99-plan-sysv-abi lenv ret-ty param-tys)
  (let* ((gpr-arg-regs '(%arg0 %arg1 %arg2 %arg3 %arg4 %arg5))
         (xmm-arg-regs '(%f0 %f1 %f2 %f3 %f4 %f5 %f6 %f7))
         (gpr-ret-regs '(%ret %arg2))
         (xmm-ret-regs '(%f0 %f1))
         (ret-cls (c99-sysv-type-abi-class lenv ret-ty))
         (ret-sz (c-type-size-in lenv ret-ty))
         (ret-al (c-type-align-in lenv ret-ty))
         (sret? (eq? ret-cls 'MEMORY))
         (ret-plan
          (cond
            ((eq? ret-cls 'VOID) '(void))
            ((eq? ret-cls 'empty) '(empty))
            ((equal? ret-cls '(X87 X87UP)) '(x87 0 16))
            ((equal? ret-cls '(COMPLEX_X87)) '(x87-complex 0 32))
            (sret? (list 'sret ret-sz ret-al))
            (else
             (let loop ((cs ret-cls) (off 0) (rem ret-sz) (gi 0) (xi 0) (pieces '()))
               (if (null? cs)
                   (list 'regs (reverse pieces))
                   (let* ((c (car cs))
                          (psz (min 8 rem)))
                     (if (eq? c 'INTEGER)
                         (loop (cdr cs) (+ off 8) (- rem psz) (+ gi 1) xi
                               (cons (list 'gpr (list-ref gpr-ret-regs gi) off psz) pieces))
                         (loop (cdr cs) (+ off 8) (- rem psz) gi (+ xi 1)
                               (cons (list 'sse (list-ref xmm-ret-regs xi) off psz) pieces))))))))))
    (let loop ((ps param-tys)
               (used-gpr (if sret? 1 0))
               (used-xmm 0)
               (stack-off 0)
               (acc '()))
      (if (null? ps)
          (list ret-plan (reverse acc) stack-off)
          (let* ((pty (car ps))
                 (psz (c-type-size-in lenv pty))
                 (pal (max 8 (c-type-align-in lenv pty)))
                 (cls (c99-sysv-type-abi-class lenv pty)))
            (cond
              ((or (eq? cls 'empty) (eq? cls 'VOID))
               (loop (cdr ps) used-gpr used-xmm stack-off (cons '(empty) acc)))
              ((or (eq? cls 'MEMORY)
                   (and (pair? cls)
                        (or (memq 'X87 cls) (memq 'X87UP cls) (memq 'COMPLEX_X87 cls))))
               (let* ((aligned-st (c99-align-up-checked stack-off pal))
                      (next-st (c99-align-up-checked (+ aligned-st psz) 8)))
                 (loop (cdr ps) used-gpr used-xmm next-st
                       (cons (list 'stack aligned-st psz) acc))))
              (else
               (let* ((need-g (let count-g ((xs cls) (k 0))
                                (if (null? xs) k (count-g (cdr xs) (if (eq? (car xs) 'INTEGER) (+ k 1) k)))))
                      (need-x (- (length cls) need-g)))
                 (if (and (<= (+ used-gpr need-g) 6)
                          (<= (+ used-xmm need-x) 8))
                     (let assign ((cs cls) (off 0) (rem psz) (gi used-gpr) (xi used-xmm) (pieces '()))
                       (if (null? cs)
                           (loop (cdr ps) gi xi stack-off
                                 (cons (list 'regs (reverse pieces)) acc))
                           (let* ((c (car cs))
                                  (csz (min 8 rem)))
                             (if (eq? c 'INTEGER)
                                 (assign (cdr cs) (+ off 8) (- rem csz) (+ gi 1) xi
                                         (cons (list 'gpr (list-ref gpr-arg-regs gi) off csz) pieces))
                                 (assign (cdr cs) (+ off 8) (- rem csz) gi (+ xi 1)
                                         (cons (list 'sse (list-ref xmm-arg-regs xi) off csz) pieces))))))
                     (let* ((aligned-st (c99-align-up-checked stack-off pal))
                            (next-st (c99-align-up-checked (+ aligned-st psz) 8)))
                       (loop (cdr ps) used-gpr used-xmm next-st
                             (cons (list 'stack aligned-st psz) acc))))))))))))

;;; -----------------------------------------------------------------------
;;; 6. Little-Endian Static Data Byte Encoders
;;; Relocated to src/frontends/c99/lower_to_lir.scm (Issue #1270) so
;;; C99_PARSE_SEMA_SOURCES has zero dependency on src/vm/lir_interpreter.scm.
;;; -----------------------------------------------------------------------

;;; -----------------------------------------------------------------------
;;; 7. PCH Snapshot Serialization / Deserialization Codec (<c-layout-env>)
;;; -----------------------------------------------------------------------

(define (%c99-clone-shallow-alist xs)
  (let loop ((cur xs) (acc '()))
    (if (null? cur)
        (reverse acc)
        (let ((e (car cur)))
          (loop (cdr cur)
                (cons (if (pair? e) (cons (car e) (cdr e)) e) acc))))))

(define (c99-field-layout->sexpr fl)
  (list 'c-field-layout
        (c-field-layout-name fl)
        (c-field-layout-ctype fl)
        (c-field-layout-offset fl)
        (c-field-layout-bit-offset fl)
        (c-field-layout-bit-width fl)
        (c-field-layout-storage-unit-offset fl)
        (c-field-layout-storage-unit-type fl)
        (c-field-layout-anon-chain fl)))

(define (sexpr->c99-field-layout sx)
  (%make-c-field-layout
   (list-ref sx 1)
   (list-ref sx 2)
   (list-ref sx 3)
   (list-ref sx 4)
   (list-ref sx 5)
   (list-ref sx 6)
   (list-ref sx 7)
   (list-ref sx 8)))

(define (c99-struct-layout->sexpr sl)
  (list 'c-struct-layout
        (c-struct-layout-tag-id sl)
        (c-struct-layout-kind sl)
        (c-struct-layout-tag sl)
        (c-struct-layout-size sl)
        (c-struct-layout-align sl)
        (map c99-field-layout->sexpr (c-struct-layout-fields sl))
        (map c99-field-layout->sexpr (c-struct-layout-direct-fields sl))
        (c-struct-layout-has-fam? sl)
        (c-struct-layout-complete? sl)
        (c-struct-layout-eightbytes sl)))

(define (sexpr->c99-struct-layout sx)
  (%make-c-struct-layout
   (list-ref sx 1)
   (list-ref sx 2)
   (list-ref sx 3)
   (list-ref sx 4)
   (list-ref sx 5)
   (map sexpr->c99-field-layout (list-ref sx 6))
   (map sexpr->c99-field-layout (list-ref sx 7))
   (list-ref sx 8)
   (list-ref sx 9)
   (let ((eb (list-ref sx 10)))
     (if (list? eb) (map (lambda (x) x) eb) eb))))

(define (c99-enum-layout->sexpr el)
  (list 'c-enum-layout
        (c-enum-layout-tag-id el)
        (c-enum-layout-tag el)
        (c-enum-layout-complete? el)
        (c-enum-layout-enumerators el)))

(define (sexpr->c99-enum-layout sx)
  (%make-c-enum-layout
   (list-ref sx 1)
   (list-ref sx 2)
   (list-ref sx 3)
   (%c99-clone-shallow-alist (list-ref sx 4))))

(define (c99-layout-env->sexpr lenv)
  (let* ((limit (car (c-layout-env-next-id lenv)))
         (vec (car (c-layout-env-vec-box lenv)))
         (entries
          (let loop ((i 0) (acc '()))
            (if (>= i limit)
                (reverse acc)
                (let ((e (if (< i (vector-length vec)) (vector-ref vec i) #f)))
                  (loop (+ i 1)
                        (cons (cond
                                ((c-struct-layout? e) (c99-struct-layout->sexpr e))
                                ((c-enum-layout? e)   (c99-enum-layout->sexpr e))
                                (else #f))
                              acc)))))))
    (list 'c-layout-env-v1 limit entries)))

(define (sexpr->c99-layout-env sx)
  (if (or (not (pair? sx)) (not (eq? (car sx) 'c-layout-env-v1)))
      (error "Invalid serialized c-layout-env snapshot" sx))
  (let* ((limit (cadr sx))
         (entries (caddr sx))
         (cap (let loop ((c 64)) (if (> c limit) c (loop (* c 2)))))
         (vec (make-vector cap #f)))
    (let loop ((i 0) (es entries))
      (if (and (pair? es) (< i cap))
          (let ((e (car es)))
            (vector-set! vec i
                         (cond
                           ((not e) #f)
                           ((and (pair? e) (eq? (car e) 'c-struct-layout))
                            (sexpr->c99-struct-layout e))
                           ((and (pair? e) (eq? (car e) 'c-enum-layout))
                            (sexpr->c99-enum-layout e))
                           (else #f)))
            (loop (+ i 1) (cdr es)))))
    (%make-c-layout-env (cons limit '()) (cons vec '()))))

;;; -----------------------------------------------------------------------
;;; 8. Scheme Library Facade API Metadata Extraction (Issue #1289 / S1.5)
;;; -----------------------------------------------------------------------

(define (%c99-slib-struct-eligible? sl)
  (and (c-struct-layout? sl)
       (eq? (c-struct-layout-kind sl) 'struct)
       (symbol? (c-struct-layout-tag sl))
       (c-struct-layout-complete? sl)
       (not (c-struct-layout-has-fam? sl))
       (> (c-struct-layout-size sl) 0)
       (let check ((fs (c-struct-layout-direct-fields sl)))
         (cond
           ((null? fs) #t)
           ((c-field-layout-bit-width (car fs)) #f)
           ((not (symbol? (c-field-layout-name (car fs)))) #f)
           (else (check (cdr fs)))))))

(define (%c99-slib-collect-struct-types! ty lenv visited-box out-box)
  (if (pair? ty)
      (let ((tag (car ty)))
        (cond
          ((eq? tag 'atomic)
           (%c99-slib-collect-struct-types! (cadr ty) lenv visited-box out-box))
          ((eq? tag 'ptr)
           (%c99-slib-collect-struct-types! (cadr ty) lenv visited-box out-box))
          ((eq? tag 'array)
           (%c99-slib-collect-struct-types! (cadr ty) lenv visited-box out-box))
          ((eq? tag 'struct-ref)
           (let ((tag-id (cadr ty)))
             (if (not (memv tag-id (car visited-box)))
                 (begin
                   (set-car! visited-box (cons tag-id (car visited-box)))
                   (let ((sl (c99-layout-env-ref lenv tag-id)))
                     (if (%c99-slib-struct-eligible? sl)
                         (let* ((fields
                                 (let flp ((fs (c-struct-layout-direct-fields sl)) (acc '()))
                                   (if (null? fs)
                                       (reverse acc)
                                       (let* ((fl (car fs))
                                              (ft (c-field-layout-ctype fl)))
                                         (%c99-slib-collect-struct-types! ft lenv visited-box out-box)
                                         (flp (cdr fs)
                                              (cons (list (c-field-layout-name fl)
                                                          (c-field-layout-offset fl)
                                                          ft)
                                                    acc))))))
                                (rec (list (c-struct-layout-tag-id sl)
                                           (c-struct-layout-tag sl)
                                           (c-struct-layout-size sl)
                                           (c-struct-layout-align sl)
                                           fields)))
                           (set-car! out-box (cons rec (car out-box))))))))))))))

(define (c99-extract-scheme-lib-api-meta typed-unit)
  (let* ((funcs (caddr typed-unit))
         (lenv (if (pair? (cdddr typed-unit)) (list-ref typed-unit 3) #f))
         (ext-meta (if (>= (length typed-unit) 5) (list-ref typed-unit 4) '()))
         (sf-hit (assq 'static-fns ext-meta))
         (static-fns (if (and sf-hit (pair? (cdr sf-hit))) (cdr sf-hit) '()))
         (visited-box (cons '() '()))
         (structs-box (cons '() '()))
         (fn-metas
          (let floop ((fs funcs) (acc '()))
            (if (null? fs)
                (reverse acc)
                (let* ((f (car fs))
                       (fn-sym (list-ref f 1))
                       (ret-ty (list-ref f 2))
                       (variadic? (if (list-ref f 3) #t #f))
                       (tparams (list-ref f 4))
                       (static? (if (memq fn-sym static-fns) #t #f))
                       (params
                        (let plp ((ps tparams) (idx 0) (pacc '()))
                          (if (null? ps)
                              (reverse pacc)
                              (let* ((tp (car ps))
                                     (pname (if (and (pair? (cdr tp)) (symbol? (cadr tp)))
                                                (cadr tp)
                                                (string->symbol (string-append "arg" (number->string idx)))))
                                     (pty (caddr tp)))
                                (if (and (not static?) lenv)
                                    (%c99-slib-collect-struct-types! pty lenv visited-box structs-box))
                                (plp (cdr ps) (+ idx 1) (cons (cons pname pty) pacc)))))))
                  (if (and (not static?) lenv)
                      (%c99-slib-collect-struct-types! ret-ty lenv visited-box structs-box))
                  (floop (cdr fs)
                         (cons (list fn-sym ret-ty params variadic? static?) acc))))))
         (dedup-structs
          (let slp ((ss (reverse (car structs-box))) (seen '()) (acc '()))
            (if (null? ss)
                (reverse acc)
                (let ((tag (cadr (car ss))))
                  (if (memq tag seen)
                      (slp (cdr ss) seen acc)
                      (slp (cdr ss) (cons tag seen) (cons (car ss) acc))))))))
    (list (cons 'funcs fn-metas)
          (cons 'structs dedup-structs))))

(define (c99-merge-scheme-lib-api-meta meta-list)
  (let ((fn-box (cons '() '()))
        (st-box (cons '() '())))
    (for-each
     (lambda (m)
       (if (pair? m)
           (let ((fh (assq 'funcs m))
                 (sh (assq 'structs m)))
             (if (and fh (pair? (cdr fh)))
                 (for-each
                  (lambda (fm)
                    (let* ((name (car fm))
                           (static? (list-ref fm 4))
                           (existing (assq name (car fn-box))))
                      (cond
                        ((not existing)
                         (set-car! fn-box (cons (cons name fm) (car fn-box))))
                        ((and (list-ref (cdr existing) 4) (not static?))
                         (set-cdr! existing fm)))))
                  (cdr fh)))
             (if (and sh (pair? (cdr sh)))
                 (for-each
                  (lambda (sm)
                    (let ((tag (cadr sm)))
                      (if (not (assq tag (car st-box)))
                          (set-car! st-box (cons (cons tag sm) (car st-box))))))
                  (cdr sh))))))
     meta-list)
    (list (cons 'funcs (reverse (map (lambda (p) (cdr p)) (car fn-box))))
          (cons 'structs (reverse (map (lambda (p) (cdr p)) (car st-box)))))))

;;; -----------------------------------------------------------------------
;;; 9. Polyglot (import-c ...) Header Metadata Extraction (Issue #1291)
;;; -----------------------------------------------------------------------

(define (%c99-poly-agg-class lenv ty)
  (if (and lenv (pair? ty) (or (eq? (car ty) 'struct-ref) (eq? (car ty) 'union-ref)))
      (c99-classify-sysv-aggregate lenv ty)
      #f))

(define (c99-extract-polyglot-header-meta typed-unit)
  (let* ((base (c99-extract-scheme-lib-api-meta typed-unit))
         (funcs-body (cdr (assq 'funcs base)))
         (lenv (if (pair? (cdddr typed-unit)) (list-ref typed-unit 3) #f))
         (ext-meta (if (>= (length typed-unit) 5) (list-ref typed-unit 4) '()))
         (ec-hit (assq 'enum-consts ext-meta))
         (enums (if (and ec-hit (pair? (cdr ec-hit))) (cdr ec-hit) '()))
         (fp-hit (assq 'fn-protos ext-meta))
         (fn-protos (if (and fp-hit (pair? (cdr fp-hit))) (cdr fp-hit) '()))
         (visited-box (cons '() '()))
         (structs-box (cons '() '()))
         (fn-acc-box (cons '() '()))
         (add-fn!
          (lambda (fn-sym ret-ty params variadic? static?)
            (if (and (symbol? fn-sym)
                     (not static?)
                     (not (assq fn-sym (car fn-acc-box))))
                (let* ((ret-cls (%c99-poly-agg-class lenv ret-ty))
                       (params-with-cls
                        (map (lambda (p)
                               (if lenv (%c99-slib-collect-struct-types! (cdr p) lenv visited-box structs-box))
                               (list (car p) (cdr p) (%c99-poly-agg-class lenv (cdr p))))
                             params)))
                  (if lenv (%c99-slib-collect-struct-types! ret-ty lenv visited-box structs-box))
                  (set-car! fn-acc-box
                            (cons (list fn-sym ret-ty ret-cls params-with-cls variadic?)
                                  (car fn-acc-box))))))))
    ;; 1. Defined functions from typed-unit body
    (for-each
     (lambda (fm)
       (add-fn! (list-ref fm 0) (list-ref fm 1) (list-ref fm 2) (list-ref fm 3) (list-ref fm 4)))
     funcs-body)
    ;; 2. Header-only prototypes from sema-env fn-table
    (for-each
     (lambda (entry)
       (let ((ent (cdr entry)))
         (if (and (pair? ent) (eq? (car ent) 'fn) (>= (length ent) 5))
             (let* ((fn-sym (list-ref ent 1))
                    (fn-type (list-ref ent 2))
                    (static? (if (list-ref ent 4) #t #f)))
               (if (and (not static?) (c-function-type? fn-type))
                   (let* ((ret-ty (c-fn-ret fn-type))
                          (raw-params (c-fn-params fn-type))
                          (variadic? (if (c-fn-variadic? fn-type) #t #f))
                          (params
                           (let plp ((ps raw-params) (idx 0) (acc '()))
                             (if (null? ps)
                                 (reverse acc)
                                 (let* ((pt (car ps))
                                        (pname (string->symbol (string-append "arg" (number->string idx)))))
                                   (plp (cdr ps) (+ idx 1) (cons (cons pname pt) acc)))))))
                     (add-fn! fn-sym ret-ty params variadic? #f)))))))
     fn-protos)
    ;; Also preserve any structs collected by base extraction
    (for-each
     (lambda (sm)
       (set-car! structs-box (cons sm (car structs-box))))
     (cdr (assq 'structs base)))
    (let ((dedup-structs
           (let slp ((ss (reverse (car structs-box))) (seen '()) (acc '()))
             (if (null? ss)
                 (reverse acc)
                 (let ((tag (cadr (car ss))))
                   (if (memq tag seen)
                       (slp (cdr ss) seen acc)
                       (slp (cdr ss) (cons tag seen) (cons (car ss) acc))))))))
      (list (cons 'funcs (reverse (car fn-acc-box)))
            (cons 'structs dedup-structs)
            (cons 'enums enums)))))

;;; -----------------------------------------------------------------------
;;; 7. C99 DWARF-4 Reachable Type & Debug Metadata Extractor (Issue #1387)
;;;    CWE-400 bounded: reachable-type pruning + explicit node/tag/td caps.
;;; -----------------------------------------------------------------------

(define *c99-dbg-max-ast-fuel* 250000)
(define *c99-dbg-max-tags* 4096)
(define *c99-dbg-max-typedefs* 2048)

(define (%c99-dbg-sym-hash s cap)
  (let ((n (string-length s)))
    (let loop ((i 0) (h 5381))
      (if (>= i n)
          (modulo (if (< h 0) (- 0 h) h) cap)
          (loop (+ i 1)
                (bitwise-and (+ (* h 33) (char->integer (string-ref s i))) #x3fffffff))))))

(define (%c99-dbg-ht-make cap)
  (make-vector cap '()))

(define (%c99-dbg-ht-set! ht sym val)
  (let* ((cap (vector-length ht))
         (idx (%c99-dbg-sym-hash (symbol->string sym) cap))
         (bucket (vector-ref ht idx))
         (hit (assq sym bucket)))
    (if hit
        (set-cdr! hit val)
        (vector-set! ht idx (cons (cons sym val) bucket)))))

(define (%c99-dbg-ht-ref ht sym)
  (let* ((cap (vector-length ht))
         (idx (%c99-dbg-sym-hash (symbol->string sym) cap))
         (hit (assq sym (vector-ref ht idx))))
    (if hit (cdr hit) #f)))

(define (%c99-dbg-type-unwrap-tag-id ty)
  (let loop ((t ty) (depth 0))
    (cond
      ((or (not t) (>= depth 32)) #f)
      ((or (c-struct-ref-type? t) (c-union-ref-type? t) (c-enum-ref-type? t))
       (cadr t))
      ((c-pointer-type? t) (loop (c-ptr-target t) (+ depth 1)))
      ((c-array-type? t) (loop (c-array-elem t) (+ depth 1)))
      ((c-atomic-type? t) (loop (c-strip-atomic t) (+ depth 1)))
      (else #f))))

(define (%c99-dbg-type-scalar-or-void? ty)
  (let loop ((t ty) (depth 0))
    (cond
      ((or (not t) (>= depth 16)) #f)
      ((symbol? t) #t)
      ((c-pointer-type? t) (loop (c-ptr-target t) (+ depth 1)))
      ((c-array-type? t) (loop (c-array-elem t) (+ depth 1)))
      ((c-atomic-type? t) (loop (c-strip-atomic t) (+ depth 1)))
      (else #f))))

(define (%c99-dbg-apply-td-hint resolved-ty td-sym td-ht)
  (if (not td-sym)
      resolved-ty
      (let ((td-target (%c99-dbg-ht-ref td-ht td-sym)))
        (if (not td-target)
            resolved-ty
            (let wrap ((t resolved-ty) (depth 0))
              (cond
                ((>= depth 16) t)
                ((equal? t td-target)
                 (list 'dbg-td td-sym t))
                ((c-pointer-type? t)
                 (let* ((inner (c-ptr-target t))
                        (w (wrap inner (+ depth 1))))
                   (if (eq? w inner) t (make-c-ptr-type w))))
                ((c-array-type? t)
                 (let* ((inner (c-array-elem t))
                        (w (wrap inner (+ depth 1))))
                   (if (eq? w inner) t (make-c-array-type w (c-array-length t)))))
                ((c-atomic-type? t)
                 (let* ((inner (c-strip-atomic t))
                        (w (wrap inner (+ depth 1))))
                   (if (eq? w inner) t (make-c-atomic-type w))))
                (else t)))))))

(define (%c99-dbg-collect-type-tags! ty lenv tag-vec tag-cnt-box depth)
  (if (and ty (< depth 32) (< (car tag-cnt-box) *c99-dbg-max-tags*))
      (cond
        ((not (pair? ty)) #f)
        ((eq? (car ty) 'dbg-td)
         (%c99-dbg-collect-type-tags! (caddr ty) lenv tag-vec tag-cnt-box (+ depth 1)))
        ((or (c-struct-ref-type? ty) (c-union-ref-type? ty) (c-enum-ref-type? ty))
         (let ((tid (cadr ty)))
           (if (and (integer? tid) (>= tid 0) (< tid (vector-length tag-vec))
                    (not (vector-ref tag-vec tid)))
               (begin
                 (vector-set! tag-vec tid #t)
                 (set-car! tag-cnt-box (+ (car tag-cnt-box) 1))
                 (let ((layout (and lenv (c99-layout-env-ref lenv tid))))
                   (if (c-struct-layout? layout)
                       (for-each
                        (lambda (fl)
                          (%c99-dbg-collect-type-tags! (c-field-layout-ctype fl)
                                                       lenv tag-vec tag-cnt-box (+ depth 1)))
                        (c-struct-layout-direct-fields layout))))))))
        ((c-pointer-type? ty)
         (%c99-dbg-collect-type-tags! (c-ptr-target ty) lenv tag-vec tag-cnt-box (+ depth 1)))
        ((c-array-type? ty)
         (%c99-dbg-collect-type-tags! (c-array-elem ty) lenv tag-vec tag-cnt-box (+ depth 1)))
        ((c-atomic-type? ty)
         (%c99-dbg-collect-type-tags! (c-strip-atomic ty) lenv tag-vec tag-cnt-box (+ depth 1)))
        ((c-function-type? ty)
         (%c99-dbg-collect-type-tags! (c-fn-ret ty) lenv tag-vec tag-cnt-box (+ depth 1))
         (for-each
          (lambda (pt)
            (%c99-dbg-collect-type-tags! pt lenv tag-vec tag-cnt-box (+ depth 1)))
          (c-fn-params ty))))))

(define (%c99-dbg-scan-ast-types! node lenv tag-vec tag-cnt-box fuel-box)
  (if (and (pair? node)
           (> (car fuel-box) 0)
           (< (car tag-cnt-box) *c99-dbg-max-tags*))
      (begin
        (set-car! fuel-box (- (car fuel-box) 1))
        (let ((hd (car node)))
          (cond
            ((memq hd '(c-const-val c-enum-const c-str-val c-float-bits c-complex-bits)) #f)
            ((and (eq? hd 'c-typed) (>= (length node) 3))
             (%c99-dbg-collect-type-tags! (cadr node) lenv tag-vec tag-cnt-box 0)
             (%c99-dbg-scan-ast-types! (caddr node) lenv tag-vec tag-cnt-box fuel-box))
            ((and (memq hd '(c-cast c-implicit-cast)) (>= (length node) 3))
             (%c99-dbg-collect-type-tags! (cadr node) lenv tag-vec tag-cnt-box 0)
             (%c99-dbg-scan-ast-types! (caddr node) lenv tag-vec tag-cnt-box fuel-box))
            ((and (eq? hd 'c-typed-decl) (>= (length node) 6))
             (%c99-dbg-collect-type-tags! (list-ref node 3) lenv tag-vec tag-cnt-box 0)
             (%c99-dbg-scan-ast-types! (list-ref node 5) lenv tag-vec tag-cnt-box fuel-box))
            (else
             (let loop ((xs node))
               (if (and (pair? xs) (> (car fuel-box) 0))
                   (begin
                     (%c99-dbg-scan-ast-types! (car xs) lenv tag-vec tag-cnt-box fuel-box)
                     (loop (cdr xs)))))))))))

(define (c99-extract-dwarf-debug-meta typed-unit fn-vars-alist resolve-span-fn comp-dir)
  (let* ((globals (cadr typed-unit))
         (funcs (caddr typed-unit))
         (lenv (if (pair? (cdddr typed-unit)) (list-ref typed-unit 3) #f))
         (ext-meta (if (>= (length typed-unit) 5) (list-ref typed-unit 4) '()))
         (tds-hit (assq 'dbg-typedefs ext-meta))
         (raw-tds (if (and tds-hit (pair? (cdr tds-hit))) (cdr tds-hit) '()))
         (fi-hit (assq 'dbg-fn-info ext-meta))
         (fn-info-list (if (and fi-hit (pair? (cdr fi-hit))) (cdr fi-hit) '()))
         (vtd-hit (assq 'dbg-var-td ext-meta))
         (var-td-list (if (and vtd-hit (pair? (cdr vtd-hit))) (cdr vtd-hit) '()))
         (tls-hit (assq 'tls-vars ext-meta))
         (tls-vars (if (and tls-hit (pair? (cdr tls-hit))) (cdr tls-hit) '()))
         (td-ht (%c99-dbg-ht-make 512))
         (vtd-ht (%c99-dbg-ht-make 512))
         (n-tags (if lenv (max 1 (car (c-layout-env-next-id lenv))) 1))
         (tag-vec (make-vector n-tags #f))
         (tag-cnt-box (cons 0 '()))
         (fuel-box (cons *c99-dbg-max-ast-fuel* '())))
    (for-each (lambda (p) (%c99-dbg-ht-set! td-ht (car p) (cdr p))) raw-tds)
    (for-each (lambda (p) (%c99-dbg-ht-set! vtd-ht (car p) (cdr p))) var-td-list)
    ;; Build structured global variable entries (defined non-extern only)
    (let* ((dbg-globals
            (let glp ((gs globals) (acc '()))
              (if (null? gs)
                  (reverse acc)
                  (let* ((g (car gs))
                         (u-sym (list-ref g 1))
                         (orig-sym (list-ref g 2))
                         (raw-ty (list-ref g 3))
                         (link (list-ref g 4))
                         (tls? (if (memq u-sym tls-vars) #t #f)))
                    (if (or (eq? link 'extern) (not orig-sym))
                        (glp (cdr gs) acc)
                        (let* ((td-s (%c99-dbg-ht-ref vtd-ht u-sym))
                               (eff-ty (%c99-dbg-apply-td-hint raw-ty td-s td-ht)))
                          (%c99-dbg-collect-type-tags! eff-ty lenv tag-vec tag-cnt-box 0)
                          (glp (cdr gs)
                               (cons (list (symbol->string orig-sym)
                                           (symbol->string u-sym)
                                           (eq? link 'global)
                                           tls?
                                           eff-ty)
                                     acc))))))))
           ;; Build structured function entries with params & locals
           (dbg-funcs
            (let flp ((fs funcs) (acc '()))
              (if (null? fs)
                  (reverse acc)
                  (let* ((f (car fs))
                         (rt-sym (list-ref f 1))
                         (raw-ret-ty (list-ref f 2))
                         (fbody (list-ref f 5))
                         (finfo (assq rt-sym fn-info-list))
                         (orig-sym (if finfo (list-ref finfo 1) rt-sym))
                         (static? (if finfo (list-ref finfo 2) #f))
                         (fsp (if finfo (list-ref finfo 3) #f))
                         (loc-pair (if (and fsp resolve-span-fn) (resolve-span-fn fsp) (cons 1 1)))
                         (decl-fid (car loc-pair))
                         (decl-line (cdr loc-pair))
                         (ret-td (if finfo (list-ref finfo 4) #f))
                         (p-tds (if finfo (list-ref finfo 5) '()))
                         (ret-ty (%c99-dbg-apply-td-hint raw-ret-ty ret-td td-ht))
                         (fv-entry (assq rt-sym fn-vars-alist))
                         (raw-params (if fv-entry (list-ref fv-entry 1) '()))
                         (raw-locals (if fv-entry (list-ref fv-entry 2) '()))
                         (dbg-params
                          (map (lambda (p)
                                 (let* ((psym (list-ref p 0))
                                        (u-sym (list-ref p 1))
                                        (pty (list-ref p 2))
                                        (si (list-ref p 3))
                                        (al? (list-ref p 4))
                                        (td-hit (assq u-sym p-tds))
                                        (eff-ty (%c99-dbg-apply-td-hint pty (if td-hit (cdr td-hit) #f) td-ht)))
                                   (%c99-dbg-collect-type-tags! eff-ty lenv tag-vec tag-cnt-box 0)
                                   (list (if psym (symbol->string psym) "") eff-ty si al?)))
                               raw-params))
                         (dbg-locals
                          (map (lambda (lv)
                                 (let* ((lsym (list-ref lv 0))
                                        (u-sym (list-ref lv 1))
                                        (lty (list-ref lv 2))
                                        (si (list-ref lv 3))
                                        (al? (list-ref lv 4))
                                        (td-s (%c99-dbg-ht-ref vtd-ht u-sym))
                                        (eff-ty (%c99-dbg-apply-td-hint lty td-s td-ht)))
                                   (%c99-dbg-collect-type-tags! eff-ty lenv tag-vec tag-cnt-box 0)
                                   (list (if lsym (symbol->string lsym) "") eff-ty si al?)))
                               raw-locals)))
                    (%c99-dbg-collect-type-tags! ret-ty lenv tag-vec tag-cnt-box 0)
                    (%c99-dbg-scan-ast-types! fbody lenv tag-vec tag-cnt-box fuel-box)
                    (flp (cdr fs)
                         (cons (list (symbol->string orig-sym)
                                     (symbol->string rt-sym)
                                     (not static?)
                                     decl-fid
                                     decl-line
                                     ret-ty
                                     dbg-params
                                     dbg-locals)
                               acc))))))
           ;; Filter typedefs to reachable tag-ids + scalar typedefs (CWE-400 bounded)
           (seen-td-ht (%c99-dbg-ht-make 512))
           (dbg-typedefs
            (let tlp ((xs raw-tds) (cnt 0) (acc '()))
              (if (or (null? xs) (>= cnt *c99-dbg-max-typedefs*))
                  (reverse acc)
                  (let* ((p (car xs))
                         (tsym (car p))
                         (tty (cdr p)))
                    (if (%c99-dbg-ht-ref seen-td-ht tsym)
                        (tlp (cdr xs) cnt acc)
                        (let ((tid (%c99-dbg-type-unwrap-tag-id tty)))
                          (if (or (%c99-dbg-type-scalar-or-void? tty)
                                  (and (integer? tid) (>= tid 0) (< tid n-tags)
                                       (vector-ref tag-vec tid)))
                              (begin
                                (%c99-dbg-ht-set! seen-td-ht tsym #t)
                                (tlp (cdr xs) (+ cnt 1)
                                     (cons (cons (symbol->string tsym) tty) acc)))
                              (tlp (cdr xs) cnt acc))))))))
           ;; Serialize reachable <c-struct-layout>/<c-enum-layout> into plain S-exprs
           ;; so backend dwarf4_builder.scm has zero dependency on C99 record accessors.
           (dbg-layouts
            (let ((out-vec (make-vector n-tags #f)))
              (if lenv
                  (let vlp ((i 0))
                    (if (< i n-tags)
                        (begin
                          (if (vector-ref tag-vec i)
                              (let ((lay (c99-layout-env-ref lenv i)))
                                (cond
                                  ((c-struct-layout? lay)
                                   (let* ((kind (c-struct-layout-kind lay))
                                          (t (c-struct-layout-tag lay))
                                          (t-str (if t (symbol->string t) #f))
                                          (sz (c-struct-layout-size lay))
                                          (comp? (if (c-struct-layout-complete? lay) #t #f))
                                          (dfs (if comp?
                                                   (map (lambda (fl)
                                                          (let ((fn (c-field-layout-name fl)))
                                                            (list (if fn (symbol->string fn) #f)
                                                                  (c-field-layout-ctype fl)
                                                                  (c-field-layout-offset fl)
                                                                  (c-field-layout-bit-offset fl)
                                                                  (c-field-layout-bit-width fl)
                                                                  (c-field-layout-storage-unit-offset fl))))
                                                        (c-struct-layout-direct-fields lay))
                                                   '())))
                                     (vector-set! out-vec i (list 'struct kind t-str sz comp? dfs))))
                                  ((c-enum-layout? lay)
                                   (let* ((t (c-enum-layout-tag lay))
                                          (t-str (if t (symbol->string t) #f))
                                          (es (map (lambda (ep)
                                                     (cons (symbol->string (car ep)) (cdr ep)))
                                                   (c-enum-layout-enumerators lay))))
                                     (vector-set! out-vec i (list 'enum t-str es)))))))
                          (vlp (+ i 1))))))
              out-vec)))
      (list 'c99-dwarf-meta
            (if (string? comp-dir) comp-dir ".")
            dbg-typedefs
            dbg-globals
            dbg-funcs
            dbg-layouts))))
