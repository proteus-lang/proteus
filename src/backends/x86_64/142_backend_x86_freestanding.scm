;;; =======================================================================
;;; Proteus Compiler Pass 142: Native x86-64 Freestanding Runtime Generator
;;; Conforms to DSN-33 Architecture Specification & Issue #569
;;; Emits low-level I/O and runtime primitives for bare-metal/libc-free environments.
;;; =======================================================================

(define (emit-freestanding-runtime-impl funcs)
  (define (has-fn? name)
    (let loop ((fs funcs))
      (cond
        ((null? fs) #f)
        ((string=? (asm-label->str (cadr (car fs))) name) #t)
        (else (loop (cdr fs))))))
  ;; 1. I/O primitives: proteus_read_char, proteus_peek_char, proteus_write_char
  (%x86-emit-blob! "    .section .text.proteus_read_char,\"ax\",@progbits\n    .globl proteus_read_char\n    .weak proteus_read_char\n    .type proteus_read_char, @function\nproteus_read_char:\n    lea rdx, [rip + proteus_has_peek]\n    cmp byte ptr [rdx], 0\n    je .L_read_direct\n    mov byte ptr [rdx], 0\n    lea rdx, [rip + proteus_peek_buf]\n    movzx rax, byte ptr [rdx]")
  (emit (string-append "    shl rax, " (number->string (repr-char-shift))))
  (emit (string-append "    or rax, " (number->string (repr-char-tag))))              ; CHAR_TAG
  (%x86-emit-blob! "    ret\n.L_read_direct:\n    xor rax, rax\n    xor rdi, rdi\n    lea rsi, [rip + proteus_io_buf]\n    mov rdx, 1\n    syscall\n    test rax, rax\n    jle .L_read_eof\n    lea rdx, [rip + proteus_io_buf]\n    movzx rax, byte ptr [rdx]")
  (emit (string-append "    shl rax, " (number->string (repr-char-shift))))
  (emit (string-append "    or rax, " (number->string (repr-char-tag))))
  (%x86-emit-blob! "    ret\n.L_read_eof:")
  (emit (string-append "    mov rax, " (number->string (repr-encode-eof))))             ; EOF_OBJECT
  (%x86-emit-blob! "    ret\n\n    .section .text.proteus_peek_char,\"ax\",@progbits\n    .globl proteus_peek_char\n    .weak proteus_peek_char\n    .type proteus_peek_char, @function\nproteus_peek_char:\n    lea rdx, [rip + proteus_has_peek]\n    cmp byte ptr [rdx], 0\n    jne .L_peek_buf_ready\n    xor rax, rax\n    xor rdi, rdi\n    lea rsi, [rip + proteus_peek_buf]\n    mov rdx, 1\n    syscall\n    test rax, rax\n    jle .L_peek_eof\n    lea rdx, [rip + proteus_has_peek]\n    mov byte ptr [rdx], 1\n.L_peek_buf_ready:\n    lea rdx, [rip + proteus_peek_buf]\n    movzx rax, byte ptr [rdx]")
  (emit (string-append "    shl rax, " (number->string (repr-char-shift))))
  (emit (string-append "    or rax, " (number->string (repr-char-tag))))
  (%x86-emit-blob! "    ret\n.L_peek_eof:")
  (emit (string-append "    mov rax, " (number->string (repr-encode-eof))))
  (%x86-emit-blob! "    ret\n\n    .section .text.proteus_flush,\"ax\",@progbits\n    .globl proteus_flush\n    .weak proteus_flush\n    .type proteus_flush, @function\nproteus_flush:\n    mov edi, 1\n    jmp .L_flush_fd_common\n    .globl proteus_flush_stderr\n    .weak proteus_flush_stderr\n    .type proteus_flush_stderr, @function\nproteus_flush_stderr:\n    mov edi, 2\n.L_flush_fd_common:\n    lea rcx, [rip + proteus_out_buf_len]\n    mov rdx, [rcx]\n    test rdx, rdx\n    jle .L_flush_done\n    mov qword ptr [rcx], 0\n    mov eax, 1\n    lea rsi, [rip + proteus_out_buf]\n    syscall\n.L_flush_done:")
  (emit (string-append "    mov eax, " (number->string (repr-encode-boolean #t))))            ; #t (0x6F)
  (%x86-emit-blob! "    ret\n\n    .section .text.proteus_emit_byte,\"ax\",@progbits\n    .globl proteus_emit_byte\n    .weak proteus_emit_byte\n    .type proteus_emit_byte, @function\nproteus_emit_byte:\n    lea rcx, [rip + proteus_out_buf_len]\n    mov rdx, [rcx]\n    lea rsi, [rip + proteus_out_buf]\n    mov byte ptr [rsi + rdx], dil\n    inc rdx\n    mov [rcx], rdx\n    cmp rdx, 4096\n    jl .L_emit_byte_ret\n    sub rsp, 8\n    call proteus_flush\n    add rsp, 8\n.L_emit_byte_ret:")
  (emit (string-append "    mov rax, " (number->string (repr-encode-boolean #t))))
  (%x86-emit-blob! "    ret\n\n    .section .text.proteus_write_char,\"ax\",@progbits\n    .globl proteus_write_char\n    .weak proteus_write_char\n    .type proteus_write_char, @function\nproteus_write_char:")
  (emit (string-append "    sar rdi, " (number->string (repr-char-shift))))
  (%x86-emit-blob! "    jmp proteus_emit_byte\n\n    .section .text.proteus_emit_str,\"ax\",@progbits\n    .globl proteus_emit_str\n    .weak proteus_emit_str\n    .type proteus_emit_str, @function\nproteus_emit_str:\n    push rbx\n    sub rsp, 8\n    mov rbx, rdi\n.L_strlen_loop:\n    movzx rdi, byte ptr [rbx]\n    test dil, dil\n    jz .L_strlen_done\n    call proteus_emit_byte\n    inc rbx\n    jmp .L_strlen_loop\n.L_strlen_done:\n    add rsp, 8\n    pop rbx")
  (emit (string-append "    mov rax, " (number->string (repr-encode-boolean #t))))
  (%x86-emit-blob! "    ret\n\n    .section .text.proteus_write_string,\"ax\",@progbits\n    .globl proteus_write_string\n    .weak proteus_write_string\n    .type proteus_write_string, @function\nproteus_write_string:")
  (emit (string-append "    sub rdi, " (number->string (repr-heap-tag 'string))))              ; untag string (tag 3)
  (%x86-emit-blob! "    jmp proteus_emit_str\n")
  ;; 3. Scheme Value Printer: proteus_print_value
  (%x86-emit-blob! "    .section .text.proteus_print_value,\"ax\",@progbits\n    .globl proteus_print_value\n    .weak proteus_print_value\n    .type proteus_print_value, @function\nproteus_print_value:\n    push rbx\n    mov rbx, rdi")
  (emit (string-append "    test rbx, " (number->string (repr-fixnum-mask))))
  (emit "    jnz .L_pv_not_fixnum")
  (emit (string-append "    sar rbx, " (number->string (repr-fixnum-shift))))
  (%x86-emit-blob! "    mov rdi, rbx\n    pop rbx\n    jmp proteus_print_fixnum\n.L_pv_not_fixnum:")
  (emit (string-append "    cmp rbx, " (number->string (repr-encode-boolean #f))))              ; #f
  (%x86-emit-blob! "    jne .L_pv_not_false\n    lea rdi, [rip + .L_str_false]\n    jmp .L_pv_tail_str\n.L_pv_not_false:")
  (emit (string-append "    cmp rbx, " (number->string (repr-encode-boolean #t))))             ; #t
  (%x86-emit-blob! "    jne .L_pv_not_true\n    lea rdi, [rip + .L_str_true]\n    jmp .L_pv_tail_str\n.L_pv_not_true:")
  (emit (string-append "    cmp rbx, " (number->string (repr-encode-null))))              ; ()
  (%x86-emit-blob! "    jne .L_pv_not_nil\n    lea rdi, [rip + .L_str_nil]\n    jmp .L_pv_tail_str\n.L_pv_not_nil:")
  (emit (string-append "    cmp rbx, " (number->string (repr-encode-eof))))              ; eof
  (%x86-emit-blob! "    jne .L_pv_not_eof\n    lea rdi, [rip + .L_str_eof]\n    jmp .L_pv_tail_str\n.L_pv_not_eof:\n    mov rax, rbx")
  (emit (string-append "    and eax, " (number->string (repr-char-mask))))
  (emit (string-append "    cmp eax, " (number->string (repr-char-tag))))              ; char tag
  (%x86-emit-blob! "    jne .L_pv_not_char\n    mov rdi, rbx")
  (emit (string-append "    sar rdi, " (number->string (repr-char-shift))))
  (%x86-emit-blob! "    pop rbx\n    jmp proteus_print_char\n.L_pv_not_char:\n    mov rax, rbx")
  (emit (string-append "    and eax, " (number->string (repr-pointer-mask))))
  (emit (string-append "    cmp eax, " (number->string (repr-heap-tag 'string))))              ; string tag
  (%x86-emit-blob! "    jne .L_pv_not_string\n    mov edi, 34\n    call proteus_emit_byte\n    mov rdi, rbx")
  (emit (string-append "    sub rdi, " (number->string (repr-heap-tag 'string))))
  (%x86-emit-blob! "    call proteus_emit_str\n    mov edi, 34\n    pop rbx\n    jmp proteus_emit_byte\n.L_pv_not_string:")
  (emit (string-append "    cmp eax, " (number->string (repr-heap-tag 'bytevector))))              ; bytevector tag
  (%x86-emit-blob! "    jne .L_pv_not_bytevector\n    mov rdi, rbx\n    pop rbx\n    jmp proteus_print_bytevector\n.L_pv_not_bytevector:")
  (emit (string-append "    cmp eax, " (number->string (repr-heap-tag 'vector))))              ; vector tag
  (%x86-emit-blob! "    jne .L_pv_not_vector\n    mov rdi, rbx\n    pop rbx\n    jmp proteus_print_vector\n.L_pv_not_vector:")
  (emit (string-append "    cmp eax, " (number->string (repr-heap-tag 'pair))))              ; pair tag
  (%x86-emit-blob! "    jne .L_pv_not_pair\n    mov rdi, rbx\n    pop rbx\n    jmp proteus_print_pair\n.L_pv_not_pair:\n    mov rax, rbx")
  (emit (string-append "    and eax, " (number->string (repr-symbol-mask))))
  (emit (string-append "    cmp eax, " (number->string (repr-symbol-tag))))              ; symbol tag
  (%x86-emit-blob! "    jne .L_pv_unknown\n    mov rdi, rbx\n    pop rbx\n    jmp proteus_print_symbol\n.L_pv_unknown:\n    lea rdi, [rip + .L_str_unknown]\n.L_pv_tail_str:\n    pop rbx\n    jmp proteus_emit_str\n\n    .section .text.proteus_find_symbol_str,\"ax\",@progbits\n    .globl proteus_find_symbol_str\n    .weak proteus_find_symbol_str\n    .type proteus_find_symbol_str, @function\nproteus_find_symbol_str:\n    push rbx\n    push r12\n    push r13\n    mov rbx, rdi\n    lea r12, [rip + __start_proteus_symtab_sec]\n    lea r13, [rip + __stop_proteus_symtab_sec]\n.L_fss_sec_loop:\n    cmp r12, r13\n    jae .L_fss_sec_done\n    cmp rbx, [r12]\n    je .L_fss_sec_found\n    add r12, 16\n    jmp .L_fss_sec_loop\n.L_fss_sec_found:\n    mov rax, [r12 + 8]\n    pop r13\n    pop r12\n    pop rbx\n    ret\n.L_fss_sec_done:\n    lea r12, [rip + __proteus_symbol_table]\n    mov r13, [r12]\n    test r13, r13\n    jz .L_fss_not_found\n    xor rcx, rcx\n.L_fss_loop:\n    cmp rcx, r13\n    jge .L_fss_not_found\n    mov rax, rcx\n    shl rax, 4\n    cmp rbx, [r12 + 8 + rax]\n    je .L_fss_found\n    inc rcx\n    jmp .L_fss_loop\n.L_fss_found:\n    mov rax, [r12 + 16 + rax]\n    pop r13\n    pop r12\n    pop rbx\n    ret\n.L_fss_not_found:\n    xor rax, rax\n    pop r13\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_print_symbol,\"ax\",@progbits\n    .globl proteus_print_symbol\n    .weak proteus_print_symbol\n    .type proteus_print_symbol, @function\nproteus_print_symbol:\n    push rbx\n    mov rbx, rdi\n    call proteus_find_symbol_str\n    test rax, rax\n    jz .L_ps_fallback\n    mov rdi, rax\n    call proteus_emit_str\n    pop rbx\n    ret\n.L_ps_fallback:\n    lea rdi, [rip + .L_str_symbol]\n    call proteus_emit_str\n    pop rbx\n    ret\n\n    .section .text.proteus_print_fixnum,\"ax\",@progbits\nproteus_print_fixnum:\n    push rbx\n    push r12\n    mov rbx, rdi\n    test rbx, rbx\n    jnz .L_pn_not_zero\n    mov rdi, 48\n    call proteus_emit_byte\n    pop r12\n    pop rbx\n    ret\n.L_pn_not_zero:\n    jns .L_pn_pos\n    mov rdi, 45\n    call proteus_emit_byte\n    neg rbx\n.L_pn_pos:\n    sub rsp, 32\n    xor r12, r12\n    mov rax, rbx\n    mov rcx, 10\n.L_pn_loop:\n    test rax, rax\n    jz .L_pn_emit_digits\n    xor rdx, rdx\n    div rcx\n    add dl, 48\n    mov [rsp + r12], dl\n    inc r12\n    jmp .L_pn_loop\n.L_pn_emit_digits:\n    test r12, r12\n    jz .L_pn_fin\n    dec r12\n    movzx rdi, byte ptr [rsp + r12]\n    call proteus_emit_byte\n    jmp .L_pn_emit_digits\n.L_pn_fin:\n    add rsp, 32\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_print_char,\"ax\",@progbits\nproteus_print_char:\n    push rbx\n    mov rbx, rdi\n    lea rdi, [rip + .L_str_char_prefix]\n    call proteus_emit_str\n    cmp rbx, 10\n    jne .L_pc_not_nl\n    lea rdi, [rip + .L_str_newline]\n    call proteus_emit_str\n    pop rbx\n    ret\n.L_pc_not_nl:\n    cmp rbx, 32\n    jne .L_pc_not_sp\n    lea rdi, [rip + .L_str_space]\n    call proteus_emit_str\n    pop rbx\n    ret\n.L_pc_not_sp:\n    cmp rbx, 9\n    jne .L_pc_raw\n    lea rdi, [rip + .L_str_tab]\n    call proteus_emit_str\n    pop rbx\n    ret\n.L_pc_raw:\n    mov rdi, rbx\n    call proteus_emit_byte\n    pop rbx\n    ret\n\n    .section .text.proteus_print_pair,\"ax\",@progbits\nproteus_print_pair:\n    push rbx\n    push r12\n    mov rbx, rdi\n    mov rdi, 40\n    call proteus_emit_byte\n    mov r12, 1\n.L_pair_loop:\n    test r12, r12\n    jnz .L_pair_no_space\n    mov rdi, 32\n    call proteus_emit_byte\n.L_pair_no_space:\n    xor r12, r12")
  (emit (string-append "    mov rdi, [rbx - " (number->string (repr-heap-tag 'pair)) "]"))      ; car
  (emit "    call proteus_print_value")
  (emit (string-append "    mov rbx, [rbx + " (number->string (repr-field-offset 'pair 8)) "]"))      ; cdr
  (emit (string-append "    cmp rbx, " (number->string (repr-encode-null))))             ; EMPTY_LIST
  (%x86-emit-blob! "    je .L_pair_done\n    mov rax, rbx")
  (emit (string-append "    and rax, " (number->string (repr-pointer-mask))))
  (emit (string-append "    cmp rax, " (number->string (repr-heap-tag 'pair))))              ; PAIR_TAG
  (%x86-emit-blob! "    je .L_pair_loop\n    lea rdi, [rip + .L_str_dot]\n    call proteus_emit_str\n    mov rdi, rbx\n    call proteus_print_value\n.L_pair_done:\n    mov rdi, 41\n    call proteus_emit_byte\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_print_bytevector,\"ax\",@progbits\nproteus_print_bytevector:\n    push rbx\n    push r12\n    push r13\n    mov rbx, rdi\n    lea rdi, [rip + .L_str_u8_prefix]\n    call proteus_emit_str")
  (emit (string-append "    mov r12, [rbx - " (number->string (repr-heap-tag 'bytevector)) "]"))      ; len (fixnum)
  (emit (string-append "    sar r12, " (number->string (repr-fixnum-shift))))              ; raw len
  (%x86-emit-blob! "    xor r13, r13\n.L_pbv_loop:\n    cmp r13, r12\n    jge .L_pbv_done\n    test r13, r13\n    jz .L_pbv_elem\n    mov dil, 32\n    call proteus_emit_byte\n.L_pbv_elem:")
  (emit (string-append "    movzx rdi, byte ptr [rbx - " (number->string (repr-heap-tag 'bytevector)) " + 8 + r13]"))
  (%x86-emit-blob! "    call proteus_print_fixnum\n    inc r13\n    jmp .L_pbv_loop\n.L_pbv_done:\n    mov dil, 41\n    call proteus_emit_byte\n    pop r13\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_print_vector,\"ax\",@progbits\nproteus_print_vector:\n    push rbx\n    push r12\n    push r13\n    mov rbx, rdi\n    lea rdi, [rip + .L_str_vec_prefix]\n    call proteus_emit_str")
  (emit (string-append "    mov r12, [rbx - " (number->string (repr-heap-tag 'vector)) "]"))      ; len (fixnum)
  (emit (string-append "    sar r12, " (number->string (repr-fixnum-shift))))              ; raw len
  (%x86-emit-blob! "    xor r13, r13\n.L_pvec_loop:\n    cmp r13, r12\n    jge .L_pvec_done\n    test r13, r13\n    jz .L_pvec_elem\n    mov dil, 32\n    call proteus_emit_byte\n.L_pvec_elem:")
  (emit (string-append "    mov rdi, [rbx - " (number->string (repr-heap-tag 'vector)) " + 8 + r13*8]"))
  (%x86-emit-blob! "    call proteus_print_value\n    inc r13\n    jmp .L_pvec_loop\n.L_pvec_done:\n    mov dil, 41\n    call proteus_emit_byte\n    pop r13\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_pair_type_error,\"ax\",@progbits\n.L_unhandled_exn:\n    mov rdi, rax\n    call proteus_unhandled_exception\n\n    .globl proteus_pair_type_error\n    .weak proteus_pair_type_error\n    .type proteus_pair_type_error, @function\nproteus_pair_type_error:")
  (emit (string-append "    mov rax, " (number->string (intern-symbol 'type-error))))
  (if (native-export-mode?)
      (%x86-emit-blob! "    xor rcx, rcx\n    lea rdx, [rip + proteus_handler_chain]\n    mov rbx, [rdx]\n    test rbx, rbx\n    jz .L_unhandled_exn\n    mov rdi, [rbx]\n    mov [rdx], rdi")
      (%x86-emit-blob! "    mov rcx, fs:0\n    and rcx, 63\n    shl rcx, 3\n    lea rdx, [rip + proteus_handler_chain]\n    add rdx, rcx\n    mov rbx, [rdx]\n    test rbx, rbx\n    jz .L_unhandled_exn\n    mov rdi, [rbx]\n    mov [rdx], rdi"))
  ;; Task Unwinding Protocol (DSN-37 / Issue #740, #799, #807)
  (%x86-emit-blob! "    lea r8, [rip + proteus_current_task_top]\n    add r8, rcx\n.L_pte_unwind_loop:\n    mov r11, [r8]\n    test r11, r11\n    jz .L_pte_unwind_done\n    mov rcx, [r11 - 72]\n    test rcx, rcx\n    jnz .L_pte_check_range\n    lea rcx, [r11 - 65536]\n.L_pte_check_range:\n    cmp rbx, rcx\n    jb .L_pte_unwind_next\n    cmp rbx, r11\n    jae .L_pte_unwind_next\n    jmp .L_pte_unwind_done\n.L_pte_unwind_next:\n    mov qword ptr [r11 - 24], 3\n    mov qword ptr [r11 - 32], 0\n    mov rdi, [r11 - 48]\n    cmp rdi, r11\n    jne .L_pte_clear_top\n    xor rdi, rdi\n.L_pte_clear_top:\n    mov [r8], rdi\n    jmp .L_pte_unwind_loop\n.L_pte_unwind_done:\n    mov rdi, rax\n    mov rsp, [rbx + 8]\n    mov rbp, [rbx + 16]\n    mov r10, [rbx + 24]\n    mov rax, [rbx + 32]\n    jmp r10\n\n    .section .text.proteus_streq,\"ax\",@progbits\nproteus_streq:\n.L_streq_loop:\n    mov al, [rdi]\n    mov dl, [rsi]\n    cmp al, dl\n    jne .L_streq_no\n    test al, al\n    jz .L_streq_yes\n    inc rdi\n    inc rsi\n    jmp .L_streq_loop\n.L_streq_yes:\n    mov rax, 1\n    ret\n.L_streq_no:\n    xor rax, rax\n    ret\n\n    .section .text.proteus_is_error_symbol,\"ax\",@progbits\n    .globl proteus_is_error_symbol\n    .weak proteus_is_error_symbol\n    .type proteus_is_error_symbol, @function\nproteus_is_error_symbol:\n    push rbx\n    push r12\n    sub rsp, 8\n    call proteus_find_symbol_str\n    test rax, rax\n    jz .L_ies_no\n    mov r12, rax\n    lea rdi, [rip + .L_str_sym_error_object]\n    mov rsi, r12\n    call proteus_streq\n    test rax, rax\n    jnz .L_ies_yes\n    lea rdi, [rip + .L_str_sym_error]\n    mov rsi, r12\n    call proteus_streq\n    test rax, rax\n    jnz .L_ies_yes\n.L_ies_no:\n    xor rax, rax\n    add rsp, 8\n    pop r12\n    pop rbx\n    ret\n.L_ies_yes:\n    mov rax, 1\n    add rsp, 8\n    pop r12\n    pop rbx\n    ret\n\n    .section .text.proteus_unhandled_exception,\"ax\",@progbits\n    .globl proteus_unhandled_exception")
  (if (not (debug-symbols-enabled?))
      (emit "    .weak proteus_unhandled_exception"))
  (%x86-emit-blob! "    .type proteus_unhandled_exception, @function\nproteus_unhandled_exception:\n    push rbx")
  (if (debug-symbols-enabled?)
      (emit "    push rbp"))
  (%x86-emit-blob! "    push r12\n    push r13\n    push r14")
  (if (debug-symbols-enabled?)
      (begin
        (emit "    push r15")
        (emit "    sub rsp, 8"))
      (emit "    sub rsp, 8"))
  (emit "    mov rbx, rdi")
  (if (debug-symbols-enabled?)
      (begin
        (emit "    mov r15, rsi")
        (emit "    lea rbp, [rsp + 64]"))) ; entry rsp + 8 (caller stack scan start)
  (%x86-emit-blob! "    call proteus_flush\n    mov rax, rbx\n    and rax, 7\n    cmp rax, 1\n    jne .L_ue_generic\n    mov rdi, [rbx - 1]\n    mov rax, rdi\n    and rax, 255\n    cmp rax, 2\n    jne .L_ue_generic\n    call proteus_is_error_symbol\n    test rax, rax\n    jz .L_ue_generic\n    mov r12, [rbx + 7]\n    mov rax, r12\n    and rax, 7\n    cmp rax, 1\n    jne .L_ue_generic\n    mov r13, [r12 - 1]\n    mov r14, [r12 + 7]\n    lea rdi, [rip + .L_str_err_prefix]\n    call proteus_emit_str\n    mov rax, r13\n    and rax, 7\n    cmp rax, 3\n    jne .L_ue_msg_value\n    mov rdi, r13\n    sub rdi, 3\n    call proteus_emit_str\n    jmp .L_ue_msg_done\n.L_ue_msg_value:\n    mov rdi, r13\n    call proteus_print_value\n.L_ue_msg_done:\n    mov dil, 10\n    call proteus_emit_byte\n    cmp r14, 63\n    je .L_ue_exit\n    lea rdi, [rip + .L_str_irritants_prefix]\n    call proteus_emit_str\n.L_ue_irritants_loop:\n    mov rax, r14\n    and rax, 7\n    cmp rax, 1\n    jne .L_ue_irritants_tail\n    mov rdi, [r14 - 1]\n    call proteus_print_value\n    mov r14, [r14 + 7]\n    cmp r14, 63\n    je .L_ue_irritants_done\n    mov dil, 32\n    call proteus_emit_byte\n    jmp .L_ue_irritants_loop\n.L_ue_irritants_tail:\n    lea rdi, [rip + .L_str_dot]\n    call proteus_emit_str\n    mov rdi, r14\n    call proteus_print_value\n.L_ue_irritants_done:\n    mov dil, 10\n    call proteus_emit_byte\n    jmp .L_ue_exit\n.L_ue_generic:\n    lea rdi, [rip + .L_str_unhandled_exn]\n    call proteus_emit_str\n    mov rdi, rbx\n    call proteus_print_value\n    mov dil, 10\n    call proteus_emit_byte\n.L_ue_exit:")
  (if (debug-symbols-enabled?)
      (begin
        (%x86-emit-blob! "    mov rdi, r15\n    mov rsi, rbp")
        (emit "    call proteus_print_guest_stack_trace")))
  (%x86-emit-blob! "    call proteus_flush_stderr\n    add rsp, 8")
  (if (debug-symbols-enabled?)
      (emit "    pop r15"))
  (%x86-emit-blob! "    pop r14\n    pop r13\n    pop r12")
  (if (debug-symbols-enabled?)
      (emit "    pop rbp"))
  (%x86-emit-blob! "    pop rbx\n    mov rdi, 1\n    mov rax, 60\n    syscall\n")
  (if (debug-symbols-enabled?)
      (begin
        ;; Bounded Zero-libc Guest Stack Trace Unwinder (Issue #1142, CWE-125/CWE-400)
        ;; rdi = optional raise-site PC, rsi = stack scan start pointer
        (%x86-emit-blob! "    .section .text.proteus_print_guest_stack_trace,\"ax\",@progbits\n    .globl proteus_print_guest_stack_trace\n    .weak proteus_print_guest_stack_trace\n    .type proteus_print_guest_stack_trace, @function\nproteus_print_guest_stack_trace:\n    push rbx\n    push rbp\n    push r12\n    push r13\n    push r14\n    push r15\n    sub rsp, 24\n    mov [rsp], rdi\n    mov rbx, rsi\n    lea r12, [rip + __proteus_guest_pc_table_start]\n    lea r13, [rip + __proteus_guest_pc_table_end]\n    test r12, r12\n    jz .L_gst_done\n    cmp r13, r12\n    jbe .L_gst_done\n    sub r13, r12\n    cmp r13, 16\n    jb .L_gst_done\n    mov eax, [r12]\n    cmp eax, 1414874960\n    jne .L_gst_done\n    mov r14d, [r12 + 8]\n    test r14, r14\n    jz .L_gst_done\n    cmp r14, 65536\n    ja .L_gst_done\n    mov rax, r14\n    shl rax, 4\n    lea rax, [rax + rax*2]\n    add rax, 16\n    cmp rax, r13\n    ja .L_gst_done")
        ;; Compute safe stack scan upper bound: min(proteus_stack_base, cur_sp + 65536)
        (%x86-emit-blob! "    lea rdx, [rip + proteus_stack_base]\n    mov rdx, [rdx]\n    lea rax, [rbx + 65536]\n    cmp rdx, rax\n    jbe .L_gst_bound_ok\n    mov rdx, rax\n.L_gst_bound_ok:\n    mov [rsp + 8], rdx\n    mov qword ptr [rsp + 16], 0\n    xor r15d, r15d")
        ;; 1. Check optional raise_pc first
        (%x86-emit-blob! "    mov rdi, [rsp]\n    test rdi, rdi\n    jz .L_gst_scan_loop\n    call .L_gst_bsearch\n    test rax, rax\n    jz .L_gst_scan_loop\n    mov [rsp + 16], rax\n    mov rdi, rax\n    mov rsi, r15\n    call .L_gst_emit_frame\n    inc r15")
        ;; 2. Bounded stack scan (max 64 guest frames, 8-byte aligned slots)
        (%x86-emit-blob! ".L_gst_scan_loop:\n    cmp r15, 64\n    jae .L_gst_done\n    cmp rbx, [rsp + 8]\n    jae .L_gst_done\n    mov rdi, [rbx]\n    add rbx, 8\n    cmp rdi, 5\n    jb .L_gst_scan_loop\n    mov rbp, rdi\n    dec rdi\n    call .L_gst_bsearch\n    test rax, rax\n    jz .L_gst_scan_loop")
        ;; Verify cand - 5 is within mapped .text [first_pc_start .. last_pc_end]
        (%x86-emit-blob! "    mov rcx, [r12 + 16]\n    add rcx, 5\n    cmp rbp, rcx\n    jb .L_gst_scan_loop")
        ;; Verify preceding instruction looks like x86-64 CALL (0xE8 rel32 or 0xFF indirect)
        (%x86-emit-blob! "    movzx ecx, byte ptr [rbp - 5]\n    cmp ecx, 232\n    je .L_gst_is_call\n    movzx ecx, byte ptr [rbp - 2]\n    cmp ecx, 255\n    je .L_gst_is_call\n    movzx ecx, byte ptr [rbp - 3]\n    cmp ecx, 255\n    jne .L_gst_scan_loop\n.L_gst_is_call:\n    cmp rax, [rsp + 16]\n    je .L_gst_scan_loop\n    mov [rsp + 16], rax\n    mov rdi, rax\n    mov rsi, r15\n    call .L_gst_emit_frame\n    inc r15\n    jmp .L_gst_scan_loop\n.L_gst_done:\n    add rsp, 24\n    pop r15\n    pop r14\n    pop r13\n    pop r12\n    pop rbp\n    pop rbx\n    ret")
        ;; Binary search helper: rdi=query_pc, r12=table_base, r14=entry_count -> rax=rec_ptr or 0
        (%x86-emit-blob! ".L_gst_bsearch:\n    xor r8d, r8d\n    mov r9, r14\n.L_gst_bs_loop:\n    cmp r8, r9\n    jae .L_gst_bs_miss\n    mov r10, r8\n    add r10, r9\n    shr r10, 1\n    mov rax, r10\n    shl rax, 4\n    lea rax, [rax + rax*2]\n    lea rax, [r12 + rax + 16]\n    cmp rdi, [rax]\n    jb .L_gst_bs_left\n    cmp rdi, [rax + 8]\n    jb .L_gst_bs_hit\n    lea r8, [r10 + 1]\n    jmp .L_gst_bs_loop\n.L_gst_bs_left:\n    mov r9, r10\n    jmp .L_gst_bs_loop\n.L_gst_bs_miss:\n    xor eax, eax\n.L_gst_bs_hit:\n    ret")
        ;; Emit one formatted guest frame: rdi=rec_ptr, rsi=frame_idx, r12=table_base, r13=table_size
        (%x86-emit-blob! ".L_gst_emit_frame:\n    push rbx\n    push r14\n    push r15\n    mov rbx, rdi\n    mov r14, rsi\n    test r14, r14\n    jnz .L_gst_no_hdr\n    lea rdi, [rip + .L_str_gst_header]\n    call proteus_emit_str\n.L_gst_no_hdr:\n    lea rdi, [rip + .L_str_gst_hash]\n    call proteus_emit_str\n    mov rdi, r14\n    shl rdi, 2\n    call proteus_print_value\n    mov dil, 32\n    call proteus_emit_byte")
        ;; guest_file:line:col
        (%x86-emit-blob! "    mov eax, [rbx + 16]\n    cmp rax, r13\n    jae .L_gst_ef_nl\n    lea rdi, [r12 + rax]\n    call proteus_emit_str\n    mov dil, 58\n    call proteus_emit_byte\n    mov edi, [rbx + 20]\n    shl rdi, 2\n    call proteus_print_value\n    mov dil, 58\n    call proteus_emit_byte\n    mov edi, [rbx + 24]\n    shl rdi, 2\n    call proteus_print_value")
        ;; optional function name
        (%x86-emit-blob! "    mov eax, [rbx + 40]\n    test eax, eax\n    jz .L_gst_ef_interp\n    cmp rax, r13\n    jae .L_gst_ef_interp\n    mov r15d, eax\n    lea rdi, [rip + .L_str_gst_in]\n    call proteus_emit_str\n    lea rdi, [r12 + r15]\n    call proteus_emit_str")
        ;; optional [via interp_file:i_line:i_col]
        (%x86-emit-blob! ".L_gst_ef_interp:\n    mov eax, [rbx + 28]\n    test eax, eax\n    jz .L_gst_ef_nl\n    cmp rax, r13\n    jae .L_gst_ef_nl\n    mov r15d, eax\n    lea rdi, [rip + .L_str_gst_via]\n    call proteus_emit_str\n    lea rdi, [r12 + r15]\n    call proteus_emit_str\n    mov dil, 58\n    call proteus_emit_byte\n    mov edi, [rbx + 32]\n    shl rdi, 2\n    call proteus_print_value\n    mov dil, 58\n    call proteus_emit_byte\n    mov edi, [rbx + 36]\n    shl rdi, 2\n    call proteus_print_value\n    mov dil, 93\n    call proteus_emit_byte\n.L_gst_ef_nl:\n    mov dil, 10\n    call proteus_emit_byte\n    pop r15\n    pop r14\n    pop rbx\n    ret")
        (emit "")))
  (if (native-export-mode?)
      (%x86-emit-blob! "    .section .text.proteus_continuation_invoke,\"ax\",@progbits\n    .globl proteus_continuation_invoke\n    .weak proteus_continuation_invoke\n    .type proteus_continuation_invoke, @function\nproteus_continuation_invoke:\n    mov rax, rdi\n    mov rcx, [r10 - 1 + 8]\n    mov r8,  [r10 - 1 + 16]\n    mov rbp, [r10 - 1 + 24]\n    mov rbx, [r10 - 1 + 32]\n    mov r13, [r10 - 1 + 48]\n    mov r14, [r10 - 1 + 56]\n    mov r15, [r10 - 1 + 64]\n    mov r11, [r10 - 1 + 72]\n    mov r9,  [r10 - 1 + 80]\n    lea rdx, [rip + proteus_handler_chain]\n    mov [rdx], r9\n    test rcx, rcx\n    jle .L_cont_inv_clamp\n    cmp rcx, 8388608\n    jbe .L_cont_inv_copy\n.L_cont_inv_clamp:\n    mov rcx, 65536\n.L_cont_inv_copy:\n    lea rsi, [r10 - 1 + 96]\n    lea rdi, [r8 - 256]\n    cld\n    rep movsb\n    mov rsp, r8\n    jmp r11\n")
      (%x86-emit-blob! "    .section .text.proteus_continuation_invoke,\"ax\",@progbits\n    .globl proteus_continuation_invoke\n    .weak proteus_continuation_invoke\n    .type proteus_continuation_invoke, @function\nproteus_continuation_invoke:\n    mov rax, rdi\n    mov rcx, [r10 - 1 + 8]\n    mov r8,  [r10 - 1 + 16]\n    mov rbp, [r10 - 1 + 24]\n    mov rbx, [r10 - 1 + 32]\n    mov r13, [r10 - 1 + 48]\n    mov r14, [r10 - 1 + 56]\n    mov r15, [r10 - 1 + 64]\n    mov r11, [r10 - 1 + 72]\n    mov r9,  [r10 - 1 + 80]\n    mov rsi, fs:0\n    and rsi, 63\n    shl rsi, 3\n    lea rdx, [rip + proteus_handler_chain]\n    add rdx, rsi\n    mov [rdx], r9\n    test rcx, rcx\n    jle .L_cont_inv_clamp\n    cmp rcx, 8388608\n    jbe .L_cont_inv_copy\n.L_cont_inv_clamp:\n    mov rcx, 65536\n.L_cont_inv_copy:\n    lea rsi, [r10 - 1 + 96]\n    lea rdi, [r8 - 256]\n    cld\n    rep movsb\n    mov rsp, r8\n    jmp r11\n"))
  ;; Fallback weak implementations of runtime arithmetic functions (Issue #851 / #856)
  ;; Skip when compiling separately with allow-extern so real stdlib symbols are resolved cleanly.
  (for-each
   (lambda (name)
     (if (and (not (allow-extern-symbols?)) (not (has-fn? name)))
         (begin
           (emit (string-append "    .section .text." name ",\"ax\",@progbits"))
           (emit (string-append "    .globl " name))
           (emit (string-append "    .weak " name))
           (emit (string-append "    .type " name ", @function"))
                    (emit (string-append name ":"))
           (if (backend-num-pred-fn? name)
               (emit "    mov rax, 47")
               (emit "    xor rax, rax"))
           (emit "    ret")
           (emit ""))))
   *backend-stdlib-num-fns*)
  ;; Shared slow-path tail-jump trampoline stubs (Issue #957)
  ;; Preserves caller return address on [rsp] so Exact GC stackmaps work unchanged.
  ;; In CNG JIT slab mode, host binary exports all __proteus_slow_* stubs directly (#1029).
  (if (not (cng-jit-slab-mode?))
      (begin
        (%x86-emit-blob! "    .section .text.__proteus_slow_neg,\"ax\",@progbits\n    .globl __proteus_slow_neg\n    .weak __proteus_slow_neg\n    .type __proteus_slow_neg, @function\n__proteus_slow_neg:\n    mov rdi, rax\n    mov eax, 4\n    xor r10d, r10d\n    jmp proteus_fn_num_\n")
        (for-each
         (lambda (name)
           (let ((stub-a8 (backend-slow-stub-name name "a8"))
                 (stub-a16 (backend-slow-stub-name name "a16")))
             (emit (string-append "    .section .text." stub-a8 ",\"ax\",@progbits"))
             (emit (string-append "    .globl " stub-a8))
             (emit (string-append "    .weak " stub-a8))
             (emit (string-append "    .type " stub-a8 ", @function"))
             (emit (string-append stub-a8 ":"))
             (%x86-emit-blob! "    mov rdi, [rsp + 8]\n    mov rsi, rax\n    mov eax, 8\n    xor r10d, r10d")
             (emit (string-append "    jmp " name))
             (emit (string-append "    .section .text." stub-a16 ",\"ax\",@progbits"))
             (emit (string-append "    .globl " stub-a16))
             (emit (string-append "    .weak " stub-a16))
             (emit (string-append "    .type " stub-a16 ", @function"))
             (emit (string-append stub-a16 ":"))
             (%x86-emit-blob! "    mov rdi, [rsp + 16]\n    mov rsi, rax\n    mov eax, 8\n    xor r10d, r10d")
             (emit (string-append "    jmp " name))
             (emit "")))
         *backend-stdlib-num-fns*)))
  (%x86-emit-blob! "    .section .rodata.proteus_freestanding_strs,\"a\",@progbits\n.L_str_unhandled_exn: .asciz \"*** ERROR: unhandled exception: \"\n.L_str_err_prefix: .asciz \"*** ERROR: \"\n.L_str_irritants_prefix: .asciz \"    Irritants: \"\n.L_str_sym_error_object: .asciz \"error-object\"\n.L_str_sym_error: .asciz \"error\"\n.L_str_false: .asciz \"#f\"\n.L_str_true: .asciz \"#t\"\n.L_str_nil: .asciz \"()\"\n.L_str_eof: .asciz \"#<eof>\"\n.L_str_char_prefix: .asciz \"#\\\\\"\n.L_str_newline: .asciz \"newline\"\n.L_str_space: .asciz \"space\"\n.L_str_tab: .asciz \"tab\"\n.L_str_dot: .asciz \" . \"")
  (if (debug-symbols-enabled?)
      (begin
        (%x86-emit-blob! ".L_str_gst_header: .asciz \"Guest stack trace (most recent call first):\\n\"\n.L_str_gst_hash: .asciz \"  #\"\n.L_str_gst_in: .asciz \" in \"")
        (emit ".L_str_gst_via: .asciz \" [via \"")))
  (%x86-emit-blob! ".L_str_symbol: .asciz \"#<symbol>\"\n.L_str_unknown: .asciz \"#<unknown>\"\n.L_str_u8_prefix: .asciz \"#u8(\"\n.L_str_vec_prefix: .asciz \"#(\"")
  (emit ""))

(define emit-freestanding-runtime
  (case-lambda
    (() (emit-freestanding-runtime-impl '()))
    ((funcs) (emit-freestanding-runtime-impl funcs))))
