;;; =======================================================================
;;; Proteus Backend Common: DWARF-4 Type, Struct, Static Function & CFI Builder
;;; Issue #1387: Full DWARF-4 .debug_abbrev / .debug_info / .debug_str /
;;;              .debug_frame / .rela.debug_{info,frame} 2-pass serializer
;;;              for GDB & CPython python-gdb.py (test_gdb) compatibility.
;;; Self-hosting constraints:
;;;   - Zero mutable local set! (use vector/cons boxes)
;;;   - Binary + and * only; no first-class car/cdr; no dotted variadics.
;;;   - Zero C99-module dependencies (operates purely on plain S-expr meta).
;;;   - CWE-400 bounded: explicit DIE / depth / string-table / FDE ceilings.
;;;   - CWE-20/CWE-22 sanitized: NUL-free strings and sanitized source paths.
;;; =======================================================================

(define *dwarf4-max-dies* 65536)
(define *dwarf4-max-type-depth* 48)
(define *dwarf4-max-strtab-bytes* 4194304)

;;; -----------------------------------------------------------------------
;;; 1. Byte Accumulator Buffer & String Table Pool (.debug_str)
;;; -----------------------------------------------------------------------

(define (dwarf4-buf-make)
  (vector '() 0))

(define (dwarf4-buf-len buf)
  (vector-ref buf 1))

(define (dwarf4-buf-u8! buf b)
  (vector-set! buf 0 (cons (bitwise-and b 255) (vector-ref buf 0)))
  (vector-set! buf 1 (+ (vector-ref buf 1) 1)))

(define (dwarf4-buf-u16! buf v)
  (let ((x (bitwise-and v #xffff)))
    (dwarf4-buf-u8! buf (bitwise-and x 255))
    (dwarf4-buf-u8! buf (bitwise-and (quotient x 256) 255))))

(define (dwarf4-buf-u32! buf v)
  (let* ((u (if (< v 0) (+ v 4294967296) v))
         (b0 (modulo u 256))
         (q0 (quotient u 256))
         (b1 (modulo q0 256))
         (q1 (quotient q0 256))
         (b2 (modulo q1 256))
         (b3 (modulo (quotient q1 256) 256)))
    (dwarf4-buf-u8! buf b0)
    (dwarf4-buf-u8! buf b1)
    (dwarf4-buf-u8! buf b2)
    (dwarf4-buf-u8! buf b3)))

(define (dwarf4-buf-u64! buf v)
  (let* ((u (if (< v 0) (+ v #x10000000000000000) v))
         (lo (modulo u 4294967296))
         (hi (modulo (quotient u 4294967296) 4294967296)))
    (dwarf4-buf-u32! buf lo)
    (dwarf4-buf-u32! buf hi)))

(define (dwarf4-buf-bytes! buf bs)
  (let loop ((xs bs))
    (if (pair? xs)
        (begin
          (dwarf4-buf-u8! buf (car xs))
          (loop (cdr xs))))))

(define (dwarf4-buf-uleb! buf val)
  (dwarf4-buf-bytes! buf (dwarf-uleb128 val)))

(define (dwarf4-buf-sleb! buf val)
  (dwarf4-buf-bytes! buf (dwarf-sleb128 val)))

(define (dwarf4-buf->bytevector buf)
  (let* ((len (vector-ref buf 1))
         (bv (make-bytevector len 0)))
    (let loop ((xs (vector-ref buf 0)) (i (- len 1)))
      (if (and (pair? xs) (>= i 0))
          (begin
            (bytevector-u8-set! bv i (car xs))
            (loop (cdr xs) (- i 1)))
          bv))))

(define (%dwarf4-clean-str s)
  (if (not (string? s))
      ""
      (let ((n (string-length s)))
        (let loop ((i (- n 1)) (acc '()))
          (if (< i 0)
              (list->string acc)
              (let* ((c (string-ref s i))
                     (code (char->integer c)))
                (if (= code 0)
                    (loop (- i 1) acc)
                    (loop (- i 1) (cons c acc)))))))))

(define (dwarf4-strtab-make)
  (let ((st (vector (make-symbol-map 1024) '() 0)))
    ;; Intern "" at offset 0 so fallback offset 0 is always a valid NUL-terminated string
    (symbol-map-set! (vector-ref st 0) "" 0)
    (vector-set! st 1 (list '(0)))
    (vector-set! st 2 1)
    st))

(define (dwarf4-strtab-intern! st raw-str)
  (let* ((s (%dwarf4-clean-str raw-str))
         (mp (vector-ref st 0))
         (hit (symbol-map-get mp s)))
    (if hit
        (cdr hit)
        (let* ((bs (dwarf-string->bytes s))
               (need (+ (length bs) 1))
               (cur (vector-ref st 2)))
          (if (> (+ cur need) *dwarf4-max-strtab-bytes*)
              0
              (begin
                (symbol-map-set! mp s cur)
                (vector-set! st 1 (cons (append bs '(0)) (vector-ref st 1)))
                (vector-set! st 2 (+ cur need))
                cur))))))

(define (dwarf4-strtab->bytevector st)
  (let* ((total (vector-ref st 2))
         (bv (make-bytevector total 0)))
    (let outer ((chunks (reverse (vector-ref st 1))) (pos 0))
      (if (null? chunks)
          bv
          (let inner ((bs (car chunks)) (p pos))
            (if (null? bs)
                (outer (cdr chunks) p)
                (begin
                  (if (< p total)
                      (bytevector-u8-set! bv p (car bs)))
                  (inner (cdr bs) (+ p 1)))))))))

;;; -----------------------------------------------------------------------
;;; 2. Fixed DWARF-4 Abbreviation Table (.debug_abbrev)
;;; -----------------------------------------------------------------------
;;; Abbrev codes:
;;;   1: DW_TAG_compile_unit (CHILDREN_yes)
;;;   2: DW_TAG_base_type
;;;   3: DW_TAG_pointer_type (typed)
;;;   4: DW_TAG_pointer_type (void*)
;;;   5: DW_TAG_typedef (typed)
;;;   6: DW_TAG_typedef (void)
;;;   7: DW_TAG_const_type (typed)
;;;   8: DW_TAG_structure_type (named complete, CHILDREN_yes)
;;;   9: DW_TAG_structure_type (unnamed complete, CHILDREN_yes)
;;;  10: DW_TAG_structure_type (named forward decl, CHILDREN_no)
;;;  11: DW_TAG_union_type (named complete, CHILDREN_yes)
;;;  12: DW_TAG_union_type (unnamed complete, CHILDREN_yes)
;;;  13: DW_TAG_member (named normal)
;;;  14: DW_TAG_member (unnamed anonymous struct/union)
;;;  15: DW_TAG_member (named bitfield via DW_AT_bit_size + DW_AT_data_bit_offset)
;;;  16: DW_TAG_enumeration_type (named, CHILDREN_yes)
;;;  17: DW_TAG_enumeration_type (unnamed, CHILDREN_yes)
;;;  18: DW_TAG_enumerator
;;;  19: DW_TAG_array_type (CHILDREN_yes)
;;;  20: DW_TAG_subrange_type (bounded)
;;;  21: DW_TAG_subrange_type (unbounded / FAM)
;;;  22: DW_TAG_subroutine_type (typed return)
;;;  23: DW_TAG_subroutine_type (void return)
;;;  24: DW_TAG_subprogram (external, typed return, CHILDREN_yes)
;;;  25: DW_TAG_subprogram (external, void return, CHILDREN_yes)
;;;  26: DW_TAG_subprogram (static/local, typed return, CHILDREN_yes)
;;;  27: DW_TAG_subprogram (static/local, void return, CHILDREN_yes)
;;;  28: DW_TAG_formal_parameter (with DW_AT_location)
;;;  29: DW_TAG_variable (local or static global, with DW_AT_location)
;;;  30: DW_TAG_variable (external global, with DW_AT_location)
;;;  31: DW_TAG_union_type (named forward decl, CHILDREN_no)
;;;  32: DW_TAG_formal_parameter (without location)
;;;  33: DW_TAG_volatile_type (typed)

(define (dwarf4-make-debug-abbrev-bytes)
  (let ((buf (dwarf4-buf-make)))
    (let ((emit-ab
           (lambda (code tag children? attrs)
             (dwarf4-buf-uleb! buf code)
             (dwarf4-buf-uleb! buf tag)
             (dwarf4-buf-u8! buf (if children? 1 0))
             (let loop ((as attrs))
               (if (pair? as)
                   (begin
                     (dwarf4-buf-uleb! buf (caar as))
                     (dwarf4-buf-uleb! buf (cdar as))
                     (loop (cdr as)))))
             (dwarf4-buf-u8! buf 0)
             (dwarf4-buf-u8! buf 0))))
      ;; 1: DW_TAG_compile_unit (0x11)
      (emit-ab 1 #x11 #t
               '((#x25 . #x0e)   ; DW_AT_producer, DW_FORM_strp
                 (#x13 . #x05)   ; DW_AT_language, DW_FORM_data2
                 (#x03 . #x0e)   ; DW_AT_name, DW_FORM_strp
                 (#x1b . #x0e)   ; DW_AT_comp_dir, DW_FORM_strp
                 (#x11 . #x01)   ; DW_AT_low_pc, DW_FORM_addr
                 (#x12 . #x06)   ; DW_AT_high_pc, DW_FORM_data4 (length)
                 (#x10 . #x17))) ; DW_AT_stmt_list, DW_FORM_sec_offset
      ;; 2: DW_TAG_base_type (0x24)
      (emit-ab 2 #x24 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x3e . #x0b)   ; DW_AT_encoding, data1
                 (#x0b . #x0b))) ; DW_AT_byte_size, data1
      ;; 3: DW_TAG_pointer_type (0x0f) typed
      (emit-ab 3 #x0f #f
               '((#x0b . #x0b)   ; DW_AT_byte_size, data1
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 4: DW_TAG_pointer_type (0x0f) void*
      (emit-ab 4 #x0f #f
               '((#x0b . #x0b))) ; DW_AT_byte_size, data1
      ;; 5: DW_TAG_typedef (0x16) typed
      (emit-ab 5 #x16 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 6: DW_TAG_typedef (0x16) void
      (emit-ab 6 #x16 #f
               '((#x03 . #x0e))) ; DW_AT_name, strp
      ;; 7: DW_TAG_const_type (0x26)
      (emit-ab 7 #x26 #f
               '((#x49 . #x13))) ; DW_AT_type, ref4
      ;; 8: DW_TAG_structure_type (0x13) named complete
      (emit-ab 8 #x13 #t
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x0b . #x06))) ; DW_AT_byte_size, data4
      ;; 9: DW_TAG_structure_type (0x13) unnamed complete
      (emit-ab 9 #x13 #t
               '((#x0b . #x06))) ; DW_AT_byte_size, data4
      ;; 10: DW_TAG_structure_type (0x13) named forward declaration
      (emit-ab 10 #x13 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x3c . #x19))) ; DW_AT_declaration, flag_present
      ;; 11: DW_TAG_union_type (0x17) named complete
      (emit-ab 11 #x17 #t
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x0b . #x06))) ; DW_AT_byte_size, data4
      ;; 12: DW_TAG_union_type (0x17) unnamed complete
      (emit-ab 12 #x17 #t
               '((#x0b . #x06))) ; DW_AT_byte_size, data4
      ;; 13: DW_TAG_member (0x0d) named normal
      (emit-ab 13 #x0d #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x38 . #x06))) ; DW_AT_data_member_location, data4
      ;; 14: DW_TAG_member (0x0d) unnamed anonymous struct/union
      (emit-ab 14 #x0d #f
               '((#x49 . #x13)   ; DW_AT_type, ref4
                 (#x38 . #x06))) ; DW_AT_data_member_location, data4
      ;; 15: DW_TAG_member (0x0d) named bitfield
      (emit-ab 15 #x0d #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x0d . #x0b)   ; DW_AT_bit_size, data1
                 (#x6b . #x06))) ; DW_AT_data_bit_offset, data4
      ;; 16: DW_TAG_enumeration_type (0x04) named
      (emit-ab 16 #x04 #t
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x3e . #x0b)   ; DW_AT_encoding, data1
                 (#x0b . #x0b)   ; DW_AT_byte_size, data1
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 17: DW_TAG_enumeration_type (0x04) unnamed
      (emit-ab 17 #x04 #t
               '((#x3e . #x0b)   ; DW_AT_encoding, data1
                 (#x0b . #x0b)   ; DW_AT_byte_size, data1
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 18: DW_TAG_enumerator (0x28)
      (emit-ab 18 #x28 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x1c . #x0d))) ; DW_AT_const_value, sdata
      ;; 19: DW_TAG_array_type (0x01)
      (emit-ab 19 #x01 #t
               '((#x49 . #x13))) ; DW_AT_type, ref4
      ;; 20: DW_TAG_subrange_type (0x21) bounded
      (emit-ab 20 #x21 #f
               '((#x49 . #x13)   ; DW_AT_type, ref4
                 (#x2f . #x06))) ; DW_AT_upper_bound, data4
      ;; 21: DW_TAG_subrange_type (0x21) unbounded
      (emit-ab 21 #x21 #f
               '((#x49 . #x13))) ; DW_AT_type, ref4
      ;; 22: DW_TAG_subroutine_type (0x15) typed return
      (emit-ab 22 #x15 #f
               '((#x27 . #x19)   ; DW_AT_prototyped, flag_present
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 23: DW_TAG_subroutine_type (0x15) void return
      (emit-ab 23 #x15 #f
               '((#x27 . #x19))) ; DW_AT_prototyped, flag_present
      ;; 24: DW_TAG_subprogram (0x2e) external, typed return
      (emit-ab 24 #x2e #t
               '((#x3f . #x19)   ; DW_AT_external, flag_present
                 (#x03 . #x0e)   ; DW_AT_name, strp
                 (#x3a . #x05)   ; DW_AT_decl_file, data2
                 (#x3b . #x06)   ; DW_AT_decl_line, data4
                 (#x27 . #x19)   ; DW_AT_prototyped, flag_present
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x11 . #x01)   ; DW_AT_low_pc, addr
                 (#x12 . #x06)   ; DW_AT_high_pc, data4 (length)
                 (#x40 . #x18))) ; DW_AT_frame_base, exprloc
      ;; 25: DW_TAG_subprogram (0x2e) external, void return
      (emit-ab 25 #x2e #t
               '((#x3f . #x19)
                 (#x03 . #x0e)
                 (#x3a . #x05)
                 (#x3b . #x06)
                 (#x27 . #x19)
                 (#x11 . #x01)
                 (#x12 . #x06)
                 (#x40 . #x18)))
      ;; 26: DW_TAG_subprogram (0x2e) static, typed return
      (emit-ab 26 #x2e #t
               '((#x03 . #x0e)
                 (#x3a . #x05)
                 (#x3b . #x06)
                 (#x27 . #x19)
                 (#x49 . #x13)
                 (#x11 . #x01)
                 (#x12 . #x06)
                 (#x40 . #x18)))
      ;; 27: DW_TAG_subprogram (0x2e) static, void return
      (emit-ab 27 #x2e #t
               '((#x03 . #x0e)
                 (#x3a . #x05)
                 (#x3b . #x06)
                 (#x27 . #x19)
                 (#x11 . #x01)
                 (#x12 . #x06)
                 (#x40 . #x18)))
      ;; 28: DW_TAG_formal_parameter (0x05) with location
      (emit-ab 28 #x05 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x02 . #x18))) ; DW_AT_location, exprloc
      ;; 29: DW_TAG_variable (0x34) local or static global
      (emit-ab 29 #x34 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x02 . #x18))) ; DW_AT_location, exprloc
      ;; 30: DW_TAG_variable (0x34) external global
      (emit-ab 30 #x34 #f
               '((#x3f . #x19)   ; DW_AT_external, flag_present
                 (#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13)   ; DW_AT_type, ref4
                 (#x02 . #x18))) ; DW_AT_location, exprloc
      ;; 31: DW_TAG_union_type (0x17) named forward declaration
      (emit-ab 31 #x17 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x3c . #x19))) ; DW_AT_declaration, flag_present
      ;; 32: DW_TAG_formal_parameter (0x05) without location
      (emit-ab 32 #x05 #f
               '((#x03 . #x0e)   ; DW_AT_name, strp
                 (#x49 . #x13))) ; DW_AT_type, ref4
      ;; 33: DW_TAG_volatile_type (0x35)
      (emit-ab 33 #x35 #f
               '((#x49 . #x13))) ; DW_AT_type, ref4
      ;; Table terminator
      (dwarf4-buf-u8! buf 0)
      (dwarf4-buf->bytevector buf))))

;;; -----------------------------------------------------------------------
;;; 3. x86-64 Prologue Decoder & .debug_frame (CIE + Per-Function FDEs)
;;; -----------------------------------------------------------------------

(define (%dwarf4-bv-u8-safe bv idx len)
  (if (and (>= idx 0) (< idx len)) (bytevector-u8-ref bv idx) -1))

(define (%dwarf4-bv-u32-le bv idx)
  (let ((b0 (bytevector-u8-ref bv idx))
        (b1 (bytevector-u8-ref bv (+ idx 1)))
        (b2 (bytevector-u8-ref bv (+ idx 2)))
        (b3 (bytevector-u8-ref bv (+ idx 3))))
    (+ (+ b0 (* b1 256))
       (+ (* b2 65536) (* b3 16777216)))))

(define (%dwarf4-scan-x86-prologue text-bv start-off end-off)
  ;; Decodes Proteus x86-64 function prologue at [start-off .. end-off):
  ;;   push rbx(53->r3) | push rbp(55->r6) | push r12..r15(41 54..57->r12..15)
  ;;   mov rbp, rsp (48 89 e5)
  ;;   sub rsp, imm8 (48 83 ec u8) | sub rsp, imm32 (48 81 ec u32)
  ;; Returns (list has-fp? push-bytes hoist-f events)
  ;; where events is ordered list of (adv-bytes kind arg1 arg2).
  (let ((limit (min end-off (+ start-off 64))))
    (let loop ((pos start-off) (has-fp? #f) (pb 0) (hoist 0) (cfa 8) (ev-rev '()))
      (if (>= pos limit)
          (list has-fp? pb hoist (reverse ev-rev))
          (let ((b0 (%dwarf4-bv-u8-safe text-bv pos limit))
                (b1 (%dwarf4-bv-u8-safe text-bv (+ pos 1) limit))
                (b2 (%dwarf4-bv-u8-safe text-bv (+ pos 2) limit)))
            (cond
              ((and (not has-fp?) (= hoist 0) (= b0 #x53))
               ;; push rbx (1B, DWARF reg 3)
               (let ((nc (+ cfa 8)))
                 (loop (+ pos 1) #f (+ pb 8) 0 nc
                       (cons (list 1 'push 3 nc) ev-rev))))
              ((and (not has-fp?) (= hoist 0) (= b0 #x55))
               ;; push rbp (1B, DWARF reg 6)
               (let ((nc (+ cfa 8)))
                 (loop (+ pos 1) #f (+ pb 8) 0 nc
                       (cons (list 1 'push 6 nc) ev-rev))))
              ((and (not has-fp?) (= hoist 0) (= b0 #x41) (>= b1 #x54) (<= b1 #x57))
               ;; push r12..r15 (2B, DWARF reg 12..15)
               (let ((nc (+ cfa 8))
                     (dreg (+ 12 (- b1 #x54))))
                 (loop (+ pos 2) #f (+ pb 8) 0 nc
                       (cons (list 2 'push dreg nc) ev-rev))))
              ((and (not has-fp?) (= hoist 0) (> pb 0) (= b0 #x48) (= b1 #x89) (= b2 #xe5))
               ;; mov rbp, rsp (3B): CFA now tracked via rbp + cfa (typically 16)
               (loop (+ pos 3) #t pb 0 cfa
                     (cons (list 3 'set-fp 6 cfa) ev-rev)))
              ((and (= hoist 0) (= b0 #x48) (= b1 #x83) (= b2 #xec) (< (+ pos 3) limit))
               ;; sub rsp, imm8 (4B)
               (let ((imm (%dwarf4-bv-u8-safe text-bv (+ pos 3) limit)))
                 (if (and (> imm 0) (< imm 128))
                     (let ((nc (+ cfa imm)))
                       (loop (+ pos 4) has-fp? pb imm nc
                             (if has-fp? ev-rev (cons (list 4 'sub-rsp nc 0) ev-rev))))
                     (list has-fp? pb hoist (reverse ev-rev)))))
              ((and (= hoist 0) (= b0 #x48) (= b1 #x81) (= b2 #xec) (< (+ pos 6) limit))
               ;; sub rsp, imm32 (7B)
               (let ((imm (%dwarf4-bv-u32-le text-bv (+ pos 3))))
                 (if (and (> imm 0) (< imm 16777216))
                     (let ((nc (+ cfa imm)))
                       (loop (+ pos 7) has-fp? pb imm nc
                             (if has-fp? ev-rev (cons (list 7 'sub-rsp nc 0) ev-rev))))
                     (list has-fp? pb hoist (reverse ev-rev)))))
              (else
               (list has-fp? pb hoist (reverse ev-rev)))))))))

(define (dwarf4-build-debug-frame text-bv fn-ranges dframe-shndx)
  ;; fn-ranges: list of (asm-lbl-str start-off end-off) in .text (section 1).
  ;; Returns (list debug-frame-bv debug-frame-relas fn-frame-map)
  ;; where fn-frame-map maps asm-lbl-str -> (list has-fp? push-bytes hoist-f).
  (let ((buf (dwarf4-buf-make))
        (relas-box (cons '() '()))
        (fmap (make-symbol-map 256)))
    ;; 1. Emit CIE (24 bytes, 8-byte aligned): length=20, CIE_id=0xffffffff, v=1
    (dwarf4-buf-u32! buf 20)
    (dwarf4-buf-u32! buf #xffffffff)
    (dwarf4-buf-u8! buf 1)            ; version = 1
    (dwarf4-buf-u8! buf 0)            ; augmentation = ""
    (dwarf4-buf-uleb! buf 1)          ; code_alignment_factor = 1
    (dwarf4-buf-sleb! buf -8)         ; data_alignment_factor = -8
    (dwarf4-buf-u8! buf 16)           ; return_address_register = rip (16)
    ;; Initial CFA instructions: DW_CFA_def_cfa(rsp=7, 8), DW_CFA_offset(rip=16, 1 => CFA-8)
    (dwarf4-buf-u8! buf #x0c)
    (dwarf4-buf-uleb! buf 7)
    (dwarf4-buf-uleb! buf 8)
    (dwarf4-buf-u8! buf (+ #x80 16))
    (dwarf4-buf-uleb! buf 1)
    ;; Pad CIE to 24 bytes (6 DW_CFA_nop bytes)
    (let pad-cie ((k (- 24 (dwarf4-buf-len buf))))
      (if (> k 0)
          (begin (dwarf4-buf-u8! buf 0) (pad-cie (- k 1)))))
    ;; 2. Emit one FDE per function in fn-ranges
    (for-each
     (lambda (fr)
       (let* ((lbl (car fr))
              (s-off (cadr fr))
              (e-off (caddr fr))
              (flen (- e-off s-off)))
         (if (> flen 0)
             (let* ((scan (%dwarf4-scan-x86-prologue text-bv s-off e-off))
                    (has-fp? (list-ref scan 0))
                    (pb (list-ref scan 1))
                    (hoist (list-ref scan 2))
                    (events (list-ref scan 3))
                    (ins-buf (dwarf4-buf-make)))
               (symbol-map-set! fmap lbl (list has-fp? pb hoist))
               ;; Encode CFA prologue transitions
               (for-each
                (lambda (ev)
                  (let ((adv (list-ref ev 0))
                        (kind (list-ref ev 1))
                        (a1 (list-ref ev 2))
                        (a2 (list-ref ev 3)))
                    (if (and (> adv 0) (< adv 64))
                        (dwarf4-buf-u8! ins-buf (+ #x40 adv))
                        (if (> adv 0)
                            (begin (dwarf4-buf-u8! ins-buf #x02) (dwarf4-buf-u8! ins-buf adv))))
                    (cond
                      ((eq? kind 'push)
                       ;; DW_CFA_def_cfa_offset a2; DW_CFA_offset a1 (a2 / 8)
                       (dwarf4-buf-u8! ins-buf #x0e)
                       (dwarf4-buf-uleb! ins-buf a2)
                       (dwarf4-buf-u8! ins-buf (+ #x80 a1))
                       (dwarf4-buf-uleb! ins-buf (quotient a2 8)))
                      ((eq? kind 'set-fp)
                       ;; DW_CFA_def_cfa_register rbp (6)
                       (dwarf4-buf-u8! ins-buf #x0d)
                       (dwarf4-buf-uleb! ins-buf a1))
                      ((eq? kind 'sub-rsp)
                       ;; DW_CFA_def_cfa_offset a1
                       (dwarf4-buf-u8! ins-buf #x0e)
                       (dwarf4-buf-uleb! ins-buf a1)))))
                events)
               (let* ((ins-bytes (reverse (vector-ref ins-buf 0)))
                      (raw-body (+ 20 (length ins-bytes))) ; 4 CIE_ptr + 8 init_loc + 8 range + insns
                      (rem8 (modulo (+ 4 raw-body) 8))
                      (pad-n (if (= rem8 0) 0 (- 8 rem8)))
                      (fde-body-len (+ raw-body pad-n))
                      (fde-start (dwarf4-buf-len buf)))
                 (dwarf4-buf-u32! buf fde-body-len)
                 ;; CIE_pointer at fde-start + 4: R_X86_64_32 to .debug_frame + 0
                 (set-car! relas-box
                           (cons (list dframe-shndx (+ fde-start 4) dframe-shndx 10 0)
                                 (car relas-box)))
                 (dwarf4-buf-u32! buf 0)
                 ;; initial_location at fde-start + 8: R_X86_64_64 to .text (1) + s-off
                 (set-car! relas-box
                           (cons (list dframe-shndx (+ fde-start 8) 1 1 s-off)
                                 (car relas-box)))
                 (dwarf4-buf-u64! buf 0)
                 ;; address_range at fde-start + 16: byte length
                 (dwarf4-buf-u64! buf flen)
                 (dwarf4-buf-bytes! buf ins-bytes)
                 (let pad-fde ((k pad-n))
                   (if (> k 0)
                       (begin (dwarf4-buf-u8! buf 0) (pad-fde (- k 1))))))))))
     fn-ranges)
    (list (dwarf4-buf->bytevector buf) (reverse (car relas-box)) fmap)))

;;; -----------------------------------------------------------------------
;;; 4. DWARF-4 Type Graph Interning & 2-Pass DIE Serializer (.debug_info)
;;; -----------------------------------------------------------------------

(define (%dwarf4-base-type-info sym)
  ;; Returns (list dwarf-name encoding byte-size) or #f
  (case sym
    ((bool) (list "_Bool" 2 1))
    ((i8)   (list "char" 6 1))
    ((u8)   (list "unsigned char" 8 1))
    ((i16)  (list "short" 5 2))
    ((u16)  (list "unsigned short" 7 2))
    ((i32)  (list "int" 5 4))
    ((u32)  (list "unsigned int" 7 4))
    ((i64)  (list "long" 5 8))
    ((u64)  (list "unsigned long" 7 8))
    ((i128) (list "__int128" 5 16))
    ((u128) (list "unsigned __int128" 7 16))
    ((f32)  (list "float" 4 4))
    ((f64)  (list "double" 4 8))
    ((f80)  (list "long double" 4 16))
    ((cf32) (list "complex float" 3 8))
    ((cf64) (list "complex double" 3 16))
    ((cf80) (list "complex long double" 3 32))
    (else   #f)))

(define (%dwarf4-ctype-key ty depth)
  (cond
    ((or (not ty) (eq? ty 'void) (>= depth *dwarf4-max-type-depth*)) "V")
    ((symbol? ty) (string-append "B:" (symbol->string ty)))
    ((not (pair? ty)) "V")
    ((eq? (car ty) 'dbg-td)
     (string-append "T:" (symbol->string (cadr ty))))
    ((eq? (car ty) 'atomic)
     (%dwarf4-ctype-key (cadr ty) (+ depth 1)))
    ((eq? (car ty) 'ptr)
     (string-append "P:" (%dwarf4-ctype-key (cadr ty) (+ depth 1))))
    ((eq? (car ty) 'array)
     (let ((len (if (pair? (cddr ty)) (caddr ty) #f)))
       (string-append "A:" (if (integer? len) (number->string len) "U")
                      ":" (%dwarf4-ctype-key (cadr ty) (+ depth 1)))))
    ((eq? (car ty) 'struct-ref)
     (string-append "S:" (number->string (cadr ty))))
    ((eq? (car ty) 'union-ref)
     (string-append "U:" (number->string (cadr ty))))
    ((eq? (car ty) 'enum-ref)
     (string-append "E:" (number->string (cadr ty))))
    ((eq? (car ty) 'fn)
     (string-append "F:" (%dwarf4-ctype-key (cadr ty) (+ depth 1))))
    (else "V")))

(define (%dwarf4-build-type-graph dbg-typedefs dbg-globals dbg-funcs dbg-layouts)
  ;; Builds flat ordered list of type DIE descriptors with pre-assigned node IDs 0..N-1.
  ;; Each node is a vector:
  ;;   #(kind payload-list)
  ;; where kind is one of:
  ;;   'base        payload: (name-str encoding byte-size)
  ;;   'ptr         payload: (target-id-or-#f)
  ;;   'typedef     payload: (name-str target-id-or-#f)
  ;;   'struct      payload: (tag-str-or-#f byte-size complete? member-list)
  ;;                         member = (name-str-or-#f type-id byte-off bit-off-or-#f bit-w-or-#f su-off-or-#f)
  ;;   'union       payload: (tag-str-or-#f byte-size complete? member-list)
  ;;   'enum        payload: (tag-str-or-#f i32-id enumerators)
  ;;   'array       payload: (elem-id u64-id len-or-#f)
  ;;   'subroutine  payload: (ret-id-or-#f)
  (let* ((key-map (make-symbol-map 2048))
         (nodes-vec-box (cons (make-vector 256 #f) '()))
         (count-box (cons 0 '()))
         (td-target-map (make-symbol-map 512))
         (n-layouts (if (vector? dbg-layouts) (vector-length dbg-layouts) 0))
         (ensure-cap!
          (lambda (need)
            (let* ((v (car nodes-vec-box))
                   (cap (vector-length v)))
              (if (>= need cap)
                  (let* ((ncap (* cap 2))
                         (nv (make-vector ncap #f)))
                    (let cp ((i 0))
                      (if (< i cap)
                          (begin (vector-set! nv i (vector-ref v i)) (cp (+ i 1)))))
                    (set-car! nodes-vec-box nv))))))
         (alloc-node!
          (lambda (key init-node)
            (let ((id (car count-box)))
              (if (>= id *dwarf4-max-dies*)
                  #f
                  (begin
                    (ensure-cap! (+ id 1))
                    (vector-set! (car nodes-vec-box) id init-node)
                    (symbol-map-set! key-map key id)
                    (set-car! count-box (+ id 1))
                    id))))))
    (for-each (lambda (p) (symbol-map-set! td-target-map (car p) (cdr p))) dbg-typedefs)
    (letrec
        ((intern-type!
          (lambda (ty depth)
            (cond
              ((or (not ty) (eq? ty 'void) (>= depth *dwarf4-max-type-depth*)) #f)
              ((and (pair? ty) (eq? (car ty) 'atomic))
               (intern-type! (cadr ty) (+ depth 1)))
              (else
               (let* ((key (%dwarf4-ctype-key ty depth))
                      (hit (symbol-map-get key-map key)))
                 (if hit
                     (cdr hit)
                     (cond
                       ((symbol? ty)
                        (let ((bi (%dwarf4-base-type-info ty)))
                          (if bi
                              (alloc-node! key (vector 'base bi))
                              (intern-type! 'i64 (+ depth 1)))))
                       ((not (pair? ty)) #f)
                       ((eq? (car ty) 'dbg-td)
                        (let* ((td-name (symbol->string (cadr ty)))
                               (target-ty (caddr ty))
                               (id (alloc-node! key (vector 'typedef (list td-name #f)))))
                          (if id
                              (let ((tid (intern-type! target-ty (+ depth 1))))
                                (vector-set! (car nodes-vec-box) id (vector 'typedef (list td-name tid)))))
                          id))
                       ((eq? (car ty) 'ptr)
                        (let ((id (alloc-node! key (vector 'ptr (list #f)))))
                          (if id
                              (let ((tid (intern-type! (cadr ty) (+ depth 1))))
                                (vector-set! (car nodes-vec-box) id (vector 'ptr (list tid)))))
                          id))
                       ((eq? (car ty) 'array)
                        (let* ((elem-ty (cadr ty))
                               (alen (if (pair? (cddr ty)) (caddr ty) #f))
                               (id (alloc-node! key (vector 'array (list #f #f alen)))))
                          (if id
                              (let* ((eid (or (intern-type! elem-ty (+ depth 1))
                                              (intern-type! 'u8 (+ depth 1))))
                                     (u64-id (intern-type! 'u64 (+ depth 1))))
                                (vector-set! (car nodes-vec-box) id (vector 'array (list eid u64-id alen)))))
                          id))
                       ((or (eq? (car ty) 'struct-ref) (eq? (car ty) 'union-ref))
                        (let* ((is-u? (eq? (car ty) 'union-ref))
                               (kind (if is-u? 'union 'struct))
                               (tid (cadr ty))
                               (raw-tag (if (and (pair? (cddr ty)) (caddr ty))
                                            (symbol->string (caddr ty))
                                            #f))
                               (lay (if (and (integer? tid) (>= tid 0) (< tid n-layouts))
                                        (vector-ref dbg-layouts tid)
                                        #f))
                               (tag-str (if (and lay (eq? (car lay) 'struct) (list-ref lay 2))
                                            (list-ref lay 2)
                                            raw-tag))
                               (sz (if (and lay (eq? (car lay) 'struct)) (list-ref lay 3) 0))
                               (comp? (and lay (eq? (car lay) 'struct) (list-ref lay 4) #t))
                               (id (alloc-node! key (vector kind (list tag-str sz comp? '())))))
                          (if (and id comp?)
                              (let* ((raw-fs (list-ref lay 5))
                                     (mems
                                      (let mlp ((fs raw-fs) (acc '()))
                                        (if (null? fs)
                                            (reverse acc)
                                            (let* ((f (car fs))
                                                   (fname (list-ref f 0))
                                                   (fty (list-ref f 1))
                                                   (foff (list-ref f 2))
                                                   (fboff (list-ref f 3))
                                                   (fbw (list-ref f 4))
                                                   (fsuoff (list-ref f 5)))
                                              ;; Skip unnamed zero-width or unnamed padding bitfields
                                              (if (and (not fname) fbw)
                                                  (mlp (cdr fs) acc)
                                                  (let ((mtid (or (intern-type! fty (+ depth 1))
                                                                  (intern-type! 'u8 (+ depth 1)))))
                                                    (mlp (cdr fs)
                                                         (cons (list fname mtid foff fboff fbw fsuoff) acc)))))))))
                                (vector-set! (car nodes-vec-box) id (vector kind (list tag-str sz #t mems)))))
                          id))
                       ((eq? (car ty) 'enum-ref)
                        (let* ((tid (cadr ty))
                               (raw-tag (if (and (pair? (cddr ty)) (caddr ty))
                                            (symbol->string (caddr ty))
                                            #f))
                               (lay (if (and (integer? tid) (>= tid 0) (< tid n-layouts))
                                        (vector-ref dbg-layouts tid)
                                        #f))
                               (tag-str (if (and lay (eq? (car lay) 'enum) (cadr lay))
                                            (cadr lay)
                                            raw-tag))
                               (enums (if (and lay (eq? (car lay) 'enum)) (caddr lay) '()))
                               (id (alloc-node! key (vector 'enum (list tag-str #f enums)))))
                          (if id
                              (let ((i32-id (intern-type! 'i32 (+ depth 1))))
                                (vector-set! (car nodes-vec-box) id (vector 'enum (list tag-str i32-id enums)))))
                          id))
                       ((eq? (car ty) 'fn)
                        (let ((id (alloc-node! key (vector 'subroutine (list #f)))))
                          (if id
                              (let ((rid (intern-type! (cadr ty) (+ depth 1))))
                                (vector-set! (car nodes-vec-box) id (vector 'subroutine (list rid)))))
                          id))
                       (else #f)))))))))
      ;; Always intern core C scalar base types required by GDB & python-gdb.py
      (for-each (lambda (s) (intern-type! s 0))
                '(i8 u8 i16 u16 i32 u32 i64 u64))
      ;; Intern all reachable typedefs (so gdb.lookup_type('PyObject') etc. resolve)
      (for-each
       (lambda (td)
         (let ((td-name (car td))
               (td-ty (cdr td)))
           (intern-type! (list 'dbg-td (string->symbol td-name) td-ty) 0)))
       dbg-typedefs)
      ;; Intern types of globals and functions (params, locals, return types)
      (for-each (lambda (g) (intern-type! (list-ref g 4) 0)) dbg-globals)
      (for-each
       (lambda (f)
         (intern-type! (list-ref f 5) 0)
         (for-each (lambda (p) (intern-type! (list-ref p 1) 0)) (list-ref f 6))
         (for-each (lambda (lv) (intern-type! (list-ref lv 1) 0)) (list-ref f 7)))
       dbg-funcs)
      (list (car nodes-vec-box) (car count-box) key-map))))

(define (%dwarf4-type-node-byte-size node)
  (let ((kind (vector-ref node 0))
        (pl (vector-ref node 1)))
    (case kind
      ((base) 7)                        ; 1 ab + 4 strp + 1 enc + 1 sz
      ((ptr) (if (car pl) 6 2))         ; 1 ab + 1 sz [+ 4 ref4]
      ((typedef) (if (cadr pl) 9 5))    ; 1 ab + 4 strp [+ 4 ref4]
      ((subroutine) (if (car pl) 5 1))  ; 1 ab [+ 4 ref4]
      ((struct union)
       (let ((tag (list-ref pl 0))
             (comp? (list-ref pl 2))
             (mems (list-ref pl 3)))
         (if (not comp?)
             (if tag 5 6) ; named forward decl = 5B; unnamed empty complete = 5 + 1 = 6B
             (let ((hdr (if tag 9 5)))
               (let mlp ((ms mems) (sz (+ hdr 1))) ; +1 for child terminator 0
                 (if (null? ms)
                     sz
                     (let* ((m (car ms))
                            (mname (list-ref m 0))
                            (mbw (list-ref m 4))
                            (msz (cond
                                   ((and mname mbw) 14) ; ab15: 1+4+4+1+4
                                   (mname 13)           ; ab13: 1+4+4+4
                                   (else 9))))          ; ab14: 1+4+4
                       (mlp (cdr ms) (+ sz msz)))))))))
      ((enum)
       (let ((tag (list-ref pl 0))
             (enums (list-ref pl 2)))
         (let ((hdr (if tag 11 7)))
           (let elp ((es enums) (sz (+ hdr 1))) ; +1 for child terminator 0
             (if (null? es)
                 sz
                 (let ((val-len (length (dwarf-sleb128 (cdar es)))))
                   (elp (cdr es) (+ sz (+ 5 val-len)))))))))
      ((array)
       (let ((alen (list-ref pl 2)))
         ;; 5 (ab19 + ref4) + (9 bounded or 5 unbounded) + 1 terminator
         (if (and (integer? alen) (> alen 0)) 15 11)))
      (else 0))))

(define (%dwarf4-emit-strp! buf relas-box dinfo-shndx dstr-shndx strtab s)
  (let ((soff (dwarf4-strtab-intern! strtab s))
        (poff (dwarf4-buf-len buf)))
    (set-car! relas-box (cons (list dinfo-shndx poff dstr-shndx 10 soff) (car relas-box)))
    (dwarf4-buf-u32! buf 0)))

(define (%dwarf4-emit-exprloc-fbreg! buf fb-off deref?)
  (let* ((sleb (dwarf-sleb128 fb-off))
         (elen (+ 1 (+ (length sleb) (if deref? 1 0)))))
    (dwarf4-buf-uleb! buf elen)
    (dwarf4-buf-u8! buf #x91) ; DW_OP_fbreg
    (dwarf4-buf-bytes! buf sleb)
    (if deref? (dwarf4-buf-u8! buf #x06)))) ; DW_OP_deref

(define (%dwarf4-lookup-type-offset ty key-map offsets-vec)
  (let* ((key (%dwarf4-ctype-key ty 0))
         (hit (symbol-map-get key-map key)))
    (if hit (vector-ref offsets-vec (cdr hit)) #f)))

(define (dwarf4-build-sections c99-meta main-file text-len sym-map text-bv
                               dline-shndx dinfo-shndx dabbr-shndx dstr-shndx dframe-shndx
                               opt-level)
  ;; Main entrypoint called from 144a_x86_assembler.scm when -g C99 debug meta is present.
  ;; Returns (list debug-info-bv debug-abbrev-bv debug-str-bv debug-frame-bv all-relas).
  (let* ((comp-dir (sanitize-source-path (list-ref c99-meta 1)))
         (dbg-typedefs (list-ref c99-meta 2))
         (dbg-globals (list-ref c99-meta 3))
         (dbg-funcs (list-ref c99-meta 4))
         (dbg-layouts (list-ref c99-meta 5))
         ;; Collect resolved .text function ranges sorted by start offset
         (raw-fn-starts
          (let flp ((fs dbg-funcs) (acc '()))
            (if (null? fs)
                acc
                (let* ((f (car fs))
                       (asm-lbl (list-ref f 1))
                       (sp (symbol-map-get sym-map asm-lbl)))
                  (if (and sp (pair? (cdr sp)) (eq? (cadr sp) 'text))
                      (flp (cdr fs) (cons (cons (caddr sp) f) acc))
                      (flp (cdr fs) acc))))))
         ;; Sort by start-off ascending
         (sorted-fns (elf64-merge-sort-by raw-fn-starts (lambda (p) (car p))))
         (fn-entries
          ;; Each entry: (list start-off end-off fn-meta)
          (let blp ((xs sorted-fns) (acc '()))
            (if (null? xs)
                (reverse acc)
                (let* ((s-off (caar xs))
                       (f (cdar xs))
                       (e-off (if (pair? (cdr xs)) (caadr xs) text-len))
                       (eff-e (if (> e-off s-off) e-off (min text-len (+ s-off 1)))))
                  (blp (cdr xs) (cons (list s-off eff-e f) acc))))))
         (fn-ranges (map (lambda (fe) (list (list-ref (caddr fe) 1) (car fe) (cadr fe))) fn-entries))
         ;; 1. Build .debug_frame (CIE + per-function FDEs) and decode exact prologues
         (df-res (dwarf4-build-debug-frame text-bv fn-ranges dframe-shndx))
         (debug-frame-bv (list-ref df-res 0))
         (debug-frame-relas (list-ref df-res 1))
         (fn-frame-map (list-ref df-res 2))
         ;; 2. Build type graph and compute exact Pass-1 DIE offsets
         (tg (let ((res (%dwarf4-build-type-graph dbg-typedefs dbg-globals dbg-funcs dbg-layouts)))
               res))
         (nodes-vec (list-ref tg 0))
         (node-count (list-ref tg 1))
         (key-map (list-ref tg 2))
         (offsets-vec (make-vector (max 1 node-count) 0))
         (_pass1
          (let p1 ((i 0) (cur-off 42)) ; 11B CU header + 31B CU DIE
            (if (< i node-count)
                (let* ((nd (vector-ref nodes-vec i))
                       (sz (%dwarf4-type-node-byte-size nd)))
                  (vector-set! offsets-vec i cur-off)
                  (p1 (+ i 1) (+ cur-off sz))))))
         ;; 3. Pass 2: Emit .debug_info, .debug_str, and .rela.debug_info
         (strtab (dwarf4-strtab-make))
         (buf (dwarf4-buf-make))
         (relas-box (cons '() '()))
         (safe-main (sanitize-source-path main-file))
         (emit-str! (lambda (s) (%dwarf4-emit-strp! buf relas-box dinfo-shndx dstr-shndx strtab s))))
    ;; CU Header (11 bytes)
    (dwarf4-buf-u32! buf 0) ; unit_length placeholder (patched at end)
    (dwarf4-buf-u16! buf 4) ; DWARF version = 4
    (set-car! relas-box (cons (list dinfo-shndx 6 dabbr-shndx 10 0) (car relas-box)))
    (dwarf4-buf-u32! buf 0) ; debug_abbrev_offset = 0
    (dwarf4-buf-u8! buf 8)  ; address_size = 8
    ;; Root DW_TAG_compile_unit DIE (Abbrev 1, starts at 11, length 31 bytes)
    (dwarf4-buf-u8! buf 1)
    (emit-str! "Proteus 2.0 AOT C99/C11 Compiler")
    (dwarf4-buf-u16! buf #x000c) ; DW_LANG_C99
    (emit-str! safe-main)
    (emit-str! comp-dir)
    (set-car! relas-box (cons (list dinfo-shndx (dwarf4-buf-len buf) 1 1 0) (car relas-box)))
    (dwarf4-buf-u64! buf 0)      ; DW_AT_low_pc (.text + 0)
    (dwarf4-buf-u32! buf text-len) ; DW_AT_high_pc (length)
    (set-car! relas-box (cons (list dinfo-shndx (dwarf4-buf-len buf) dline-shndx 10 0) (car relas-box)))
    (dwarf4-buf-u32! buf 0)      ; DW_AT_stmt_list (.debug_line + 0)
    ;; Emit all type DIEs 0 .. node-count - 1
    (let emit-types ((i 0))
      (if (< i node-count)
          (let* ((nd (vector-ref nodes-vec i))
                 (kind (vector-ref nd 0))
                 (pl (vector-ref nd 1)))
            (case kind
              ((base)
               (dwarf4-buf-u8! buf 2)
               (emit-str! (list-ref pl 0))
               (dwarf4-buf-u8! buf (list-ref pl 1))
               (dwarf4-buf-u8! buf (list-ref pl 2)))
              ((ptr)
               (let ((tid (car pl)))
                 (if tid
                     (begin
                       (dwarf4-buf-u8! buf 3)
                       (dwarf4-buf-u8! buf 8)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec tid)))
                     (begin
                       (dwarf4-buf-u8! buf 4)
                       (dwarf4-buf-u8! buf 8)))))
              ((typedef)
               (let ((tname (list-ref pl 0))
                     (tid (list-ref pl 1)))
                 (if tid
                     (begin
                       (dwarf4-buf-u8! buf 5)
                       (emit-str! tname)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec tid)))
                     (begin
                       (dwarf4-buf-u8! buf 6)
                       (emit-str! tname)))))
              ((subroutine)
               (let ((rid (car pl)))
                 (if rid
                     (begin
                       (dwarf4-buf-u8! buf 22)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec rid)))
                     (dwarf4-buf-u8! buf 23))))
              ((struct union)
               (let* ((is-u? (eq? kind 'union))
                      (tag (list-ref pl 0))
                      (sz (list-ref pl 1))
                      (comp? (list-ref pl 2))
                      (mems (list-ref pl 3)))
                 (if (not comp?)
                     (if tag
                         (begin
                           (dwarf4-buf-u8! buf (if is-u? 31 10))
                           (emit-str! tag))
                         (begin
                           (dwarf4-buf-u8! buf (if is-u? 12 9))
                           (dwarf4-buf-u32! buf 0)
                           (dwarf4-buf-u8! buf 0)))
                     (begin
                       (if tag
                           (begin
                             (dwarf4-buf-u8! buf (if is-u? 11 8))
                             (emit-str! tag)
                             (dwarf4-buf-u32! buf sz))
                           (begin
                             (dwarf4-buf-u8! buf (if is-u? 12 9))
                             (dwarf4-buf-u32! buf sz)))
                       (for-each
                        (lambda (m)
                          (let ((mname (list-ref m 0))
                                (mtid (list-ref m 1))
                                (moff (list-ref m 2))
                                (mboff (list-ref m 3))
                                (mbw (list-ref m 4))
                                (msuoff (list-ref m 5)))
                            (cond
                              ((and mname mbw)
                               (let ((bit-loc (+ (* (or msuoff moff) 8) (or mboff 0))))
                                 (dwarf4-buf-u8! buf 15)
                                 (emit-str! mname)
                                 (dwarf4-buf-u32! buf (vector-ref offsets-vec mtid))
                                 (dwarf4-buf-u8! buf (min 255 (max 1 mbw)))
                                 (dwarf4-buf-u32! buf bit-loc)))
                              (mname
                               (dwarf4-buf-u8! buf 13)
                               (emit-str! mname)
                               (dwarf4-buf-u32! buf (vector-ref offsets-vec mtid))
                               (dwarf4-buf-u32! buf moff))
                              (else
                               (dwarf4-buf-u8! buf 14)
                               (dwarf4-buf-u32! buf (vector-ref offsets-vec mtid))
                               (dwarf4-buf-u32! buf moff)))))
                        mems)
                       (dwarf4-buf-u8! buf 0)))))
              ((enum)
               (let ((tag (list-ref pl 0))
                     (i32-id (list-ref pl 1))
                     (enums (list-ref pl 2)))
                 (if tag
                     (begin
                       (dwarf4-buf-u8! buf 16)
                       (emit-str! tag)
                       (dwarf4-buf-u8! buf 5) ; DW_ATE_signed
                       (dwarf4-buf-u8! buf 4)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec i32-id)))
                     (begin
                       (dwarf4-buf-u8! buf 17)
                       (dwarf4-buf-u8! buf 5)
                       (dwarf4-buf-u8! buf 4)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec i32-id))))
                 (for-each
                  (lambda (ep)
                    (dwarf4-buf-u8! buf 18)
                    (emit-str! (car ep))
                    (dwarf4-buf-sleb! buf (cdr ep)))
                  enums)
                 (dwarf4-buf-u8! buf 0)))
              ((array)
               (let ((eid (list-ref pl 0))
                     (u64-id (list-ref pl 1))
                     (alen (list-ref pl 2)))
                 (dwarf4-buf-u8! buf 19)
                 (dwarf4-buf-u32! buf (vector-ref offsets-vec eid))
                 (if (and (integer? alen) (> alen 0))
                     (begin
                       (dwarf4-buf-u8! buf 20)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec u64-id))
                       (dwarf4-buf-u32! buf (- alen 1)))
                     (begin
                       (dwarf4-buf-u8! buf 21)
                       (dwarf4-buf-u32! buf (vector-ref offsets-vec u64-id))))
                 (dwarf4-buf-u8! buf 0))))
            (emit-types (+ i 1)))))
    ;; Emit defined global variables (skip TLS vars & undefined symbols)
    (for-each
     (lambda (g)
       (let* ((orig-name (list-ref g 0))
              (asm-sym (list-ref g 1))
              (ext? (list-ref g 2))
              (tls? (list-ref g 3))
              (gty (list-ref g 4))
              (sp (and (not tls?) (symbol-map-get sym-map asm-sym)))
              (toff (and sp (%dwarf4-lookup-type-offset gty key-map offsets-vec))))
         (if (and sp toff)
             (let* ((gsec (cadr sp))
                    (goff (caddr sp))
                    (sec-shndx (cond
                                 ((eq? gsec 'text) 1)
                                 ((eq? gsec 'rodata) 2)
                                 ((eq? gsec 'data) 3)
                                 ((eq? gsec 'bss) 4)
                                 ((integer? gsec) gsec)
                                 (else #f))))
               (if sec-shndx
                   (begin
                     (dwarf4-buf-u8! buf (if ext? 30 29))
                     (emit-str! orig-name)
                     (dwarf4-buf-u32! buf toff)
                     ;; DW_AT_location: exprloc(9) = DW_OP_addr(0x03) + 8B R_X86_64_64
                     (dwarf4-buf-u8! buf 9)
                     (dwarf4-buf-u8! buf #x03)
                     (let ((poff (dwarf4-buf-len buf)))
                       (set-car! relas-box
                                 (cons (if ext?
                                           (list dinfo-shndx poff asm-sym 1 0)
                                           (list dinfo-shndx poff sec-shndx 1 goff))
                                       (car relas-box))))
                     (dwarf4-buf-u64! buf 0)))))))
     dbg-globals)
    ;; Emit defined functions (DW_TAG_subprogram + formal_parameters + local variables)
    (for-each
     (lambda (fe)
       (let* ((s-off (list-ref fe 0))
              (e-off (list-ref fe 1))
              (flen (- e-off s-off))
              (f (list-ref fe 2))
              (orig-name (list-ref f 0))
              (asm-lbl (list-ref f 1))
              (ext? (list-ref f 2))
              (decl-fid (max 1 (list-ref f 3)))
              (decl-line (max 1 (list-ref f 4)))
              (ret-ty (list-ref f 5))
              (params (list-ref f 6))
              (locals (list-ref f 7))
              (ret-toff (%dwarf4-lookup-type-offset ret-ty key-map offsets-vec))
              (fi-hit (symbol-map-get fn-frame-map asm-lbl))
              (has-fp? (if fi-hit (list-ref (cdr fi-hit) 0) #f))
              (pb (if fi-hit (list-ref (cdr fi-hit) 1) 0))
              (ab-code (cond
                         ((and ext? ret-toff) 24)
                         (ext? 25)
                         (ret-toff 26)
                         (else 27))))
         (dwarf4-buf-u8! buf ab-code)
         (emit-str! orig-name)
         (dwarf4-buf-u16! buf (min 65535 decl-fid))
         (dwarf4-buf-u32! buf (elf64-clip-dwarf-line decl-line))
         (if ret-toff (dwarf4-buf-u32! buf ret-toff))
         ;; DW_AT_low_pc (.text + s-off)
         (set-car! relas-box (cons (list dinfo-shndx (dwarf4-buf-len buf) 1 1 s-off) (car relas-box)))
         (dwarf4-buf-u64! buf 0)
         ;; DW_AT_high_pc (byte length)
         (dwarf4-buf-u32! buf flen)
         ;; DW_AT_frame_base = exprloc(1): DW_OP_call_frame_cfa (0x9c)
         (dwarf4-buf-u8! buf 1)
         (dwarf4-buf-u8! buf #x9c)
         ;; Children: formal parameters (always pinned under -g!)
         (for-each
          (lambda (p)
            (let* ((pname (list-ref p 0))
                   (pty (list-ref p 1))
                   (si (list-ref p 2))
                   (al? (list-ref p 3))
                   (ptoff (%dwarf4-lookup-type-offset pty key-map offsets-vec)))
              (if (and (> (string-length pname) 0) ptoff)
                  (if (integer? si)
                      (let ((fb-off (if (>= si 0) (- si 8) (if has-fp? (- si 16) (- (- si 8) pb)))))
                        (dwarf4-buf-u8! buf 28)
                        (emit-str! pname)
                        (dwarf4-buf-u32! buf ptoff)
                        (%dwarf4-emit-exprloc-fbreg! buf fb-off al?))
                      (begin
                        (dwarf4-buf-u8! buf 32)
                        (emit-str! pname)
                        (dwarf4-buf-u32! buf ptoff))))))
          params)
         ;; Children: local variables (emit at -O0 where every local stack home is exact)
         (if (<= opt-level 0)
             (let ((seen-loc-names (make-symbol-map 64)))
               (for-each
                (lambda (lv)
                  (let* ((lname (list-ref lv 0))
                         (lty (list-ref lv 1))
                         (si (list-ref lv 2))
                         (al? (list-ref lv 3))
                         (ltoff (%dwarf4-lookup-type-offset lty key-map offsets-vec)))
                    (if (and (> (string-length lname) 0)
                             (not (symbol-map-contains? seen-loc-names lname))
                             ltoff
                             (integer? si))
                        (let ((fb-off (if (>= si 0) (- si 8) (if has-fp? (- si 16) (- (- si 8) pb)))))
                          (symbol-map-set! seen-loc-names lname #t)
                          (dwarf4-buf-u8! buf 29)
                          (emit-str! lname)
                          (dwarf4-buf-u32! buf ltoff)
                          (%dwarf4-emit-exprloc-fbreg! buf fb-off al?)))))
                locals)))
         ;; End of subprogram children
         (dwarf4-buf-u8! buf 0)))
     fn-entries)
    ;; End of CU children
    (dwarf4-buf-u8! buf 0)
    (let* ((info-bv (dwarf4-buf->bytevector buf))
           (total-len (bytevector-length info-bv))
           (abbrev-bv (dwarf4-make-debug-abbrev-bytes))
           (str-bv (dwarf4-strtab->bytevector strtab)))
      ;; Patch unit_length at offset 0 (= total-len - 4)
      (elf64-set-u32-le! info-bv 0 (- total-len 4))
      (list info-bv
            abbrev-bv
            str-bv
            debug-frame-bv
            (append (reverse (car relas-box)) debug-frame-relas)))))
