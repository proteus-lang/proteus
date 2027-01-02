;;; =======================================================================
;;; Proteus Persistent Relocatable CNG Slab Cache (.ucng v1) (Issue #1087)
;;; Conforms to DSN-33-43 & CWE-502/CWE-829/CWE-345/CWE-787/CWE-59/CWE-400/CWE-200
;;; Pure Scheme. Zero External Subprocesses. Fail-Closed Verification.
;;; =======================================================================

(define *ucng-magic-0* #x55) ; 'U'
(define *ucng-magic-1* #x43) ; 'C'
(define *ucng-magic-2* #x4E) ; 'N'
(define *ucng-magic-3* #x47) ; 'G'
(define *ucng-format-version* 1)
(define *ucng-arch-x86-64* 1)
(define *ucng-abi-version* 1)
(define *ucng-header-size* 128)
(define *ucng-meta-size* 60)
(define *ucng-absent-off* 4294967295)
(define *ucng-flag-fast-tier* 4)

;; Hard security caps (CWE-400)
(define *ucng-max-deps* 1024)
(define *ucng-max-dep-path-len* 4096)
(define *ucng-max-ext-syms* 16384)
(define *ucng-max-sym-len* 512)
(define *ucng-max-local-relocs* 1048576)
(define *ucng-max-ext-relocs* 1048576)
(define *ucng-max-include-depth* 16)
(define *ucng-max-source-bytes* 67108864)

;; POSIX open/stat flags
(cond-expand
  ((or aarch64 arm64)
   (define *ucng-o-nofollow* 65536)
   (define *ucng-stat-mode-off* 16)
   (define *ucng-stat-size-off* 48))
  (else
   (define *ucng-o-nofollow* 131072)
   (define *ucng-stat-mode-off* 24)
   (define *ucng-stat-size-off* 48)))

;; O_WRONLY(1) | O_CREAT(64) | O_EXCL(128) = 193
(define *ucng-o-wronly-creat-excl* 193)
(define *ucng-o-nonblock* 2048)
(define *ucng-at-symlink-nofollow* 256)
(define *ucng-s-ifmt* 61440)
(define *ucng-s-ifreg* 32768)
(define *ucng-s-ifdir* 16384)

(define *ucng-abi-fingerprint-box* (cons #f '()))

;;; -----------------------------------------------------------------------
;;; 1. Little-Endian Binary Codecs & Bounded Raw Memory Patchers
;;; -----------------------------------------------------------------------

(define (ucng-read-u16-le bv off)
  (+ (bytevector-u8-ref bv off)
     (* (bytevector-u8-ref bv (+ off 1)) 256)))

(define (ucng-read-u32-le bv off)
  (+ (+ (bytevector-u8-ref bv off)
        (* (bytevector-u8-ref bv (+ off 1)) 256))
     (+ (* (bytevector-u8-ref bv (+ off 2)) 65536)
        (* (bytevector-u8-ref bv (+ off 3)) 16777216))))

(define (ucng-read-s32-le bv off)
  (let ((u (ucng-read-u32-le bv off)))
    (if (>= u 2147483648)
        (- u 4294967296)
        u)))

(define (ucng-read-u64-le bv off)
  (let ((lo (ucng-read-u32-le bv off))
        (hi (ucng-read-u32-le bv (+ off 4))))
    (+ lo (* hi 4294967296))))

(define (ucng-read-s64-le bv off)
  (let ((lo (ucng-read-u32-le bv off))
        (hi (ucng-read-u32-le bv (+ off 4))))
    (if (< hi 2147483648)
        (+ lo (* hi 4294967296))
        (+ lo (* (- hi 4294967296) 4294967296)))))

(define (ucng-write-u16-le! bv off val)
  (let ((u (modulo (if (< val 0) (+ val 65536) val) 65536)))
    (bytevector-u8-set! bv off (modulo u 256))
    (bytevector-u8-set! bv (+ off 1) (quotient u 256))))

(define (ucng-write-u32-le! bv off val)
  (let* ((u (modulo (if (< val 0) (+ val 4294967296) val) 4294967296))
         (b0 (modulo u 256))
         (q0 (quotient u 256))
         (b1 (modulo q0 256))
         (q1 (quotient q0 256))
         (b2 (modulo q1 256))
         (b3 (quotient q1 256)))
    (bytevector-u8-set! bv off b0)
    (bytevector-u8-set! bv (+ off 1) b1)
    (bytevector-u8-set! bv (+ off 2) b2)
    (bytevector-u8-set! bv (+ off 3) b3)))

(define (ucng-write-s32-le! bv off val)
  (ucng-write-u32-le! bv off (if (< val 0) (+ val 4294967296) val)))

(define (ucng-write-u64-le! bv off val)
  (let ((lo (modulo val 4294967296))
        (hi (quotient val 4294967296)))
    (ucng-write-u32-le! bv off lo)
    (ucng-write-u32-le! bv (+ off 4) hi)))

(define (ucng-write-s64-le! bv off val)
  (if (>= val 0)
      (ucng-write-u64-le! bv off val)
      (let* ((nv (- 0 val))
             (lo0 (modulo nv 4294967296))
             (hi0 (modulo (quotient nv 4294967296) 4294967296)))
        (if (= lo0 0)
            (begin
              (ucng-write-u32-le! bv off 0)
              (ucng-write-u32-le! bv (+ off 4) (modulo (- 4294967296 hi0) 4294967296)))
            (begin
              (ucng-write-u32-le! bv off (- 4294967296 lo0))
              (ucng-write-u32-le! bv (+ off 4) (- 4294967295 hi0)))))))

(define *ucng-accel-slab-box* (cons #f '()))
(define *ucng-sha256-k-bv-box* (cons #f '()))

(define (%ucng-get-sha256-k-bv)
  (or (car *ucng-sha256-k-bv-box*)
      (let ((bv (make-bytevector 272 0)))
        (let loop ((i 0))
          (if (< i 64)
              (begin
                (ucng-write-u32-le! bv (* i 4) (vector-ref *sbi-sha256-k* i))
                (loop (+ i 1)))))
        ;; Bytes 256..271: 16-byte pshufb byte-swap mask for 4x big-endian u32 words
        (let ((mask '(3 2 1 0 7 6 5 4 11 10 9 8 15 14 13 12)))
          (let mloop ((i 0) (ms mask))
            (if (pair? ms)
                (begin
                  (bytevector-u8-set! bv (+ 256 i) (car ms))
                  (mloop (+ i 1) (cdr ms))))))
        (set-car! *ucng-sha256-k-bv-box* bv)
        bv)))

(define (%ucng-sha-ni-step-lines s)
  (let* ((cur (modulo s 4))
         (prev (modulo (+ s 3) 4))
         (a1 (modulo (+ s 1) 4))
         (a2 (modulo (+ s 2) 4))
         (k-off (* s 16))
         (load-k (cond
                   ((= s 0) ".byte 243, 15, 111, 7")
                   ((< s 8) (string-append ".byte 243, 15, 111, 71, " (number->string k-off)))
                   (else (string-append ".byte 243, 15, 111, 135, " (string-append (number->string k-off) ", 0, 0, 0")))))
         (add-m (string-append ".byte 102, 15, 254, " (number->string (+ 195 cur))))
         (base (list load-k
                     add-m
                     ".byte 15, 56, 203, 202"
                     ".byte 102, 15, 112, 192, 14"
                     ".byte 15, 56, 203, 209"))
         (with-msg1 (if (<= s 12)
                        (append base
                                (list (string-append ".byte 15, 56, 204, "
                                                     (number->string (+ (+ 192 (* 8 (+ 3 cur))) (+ 3 a1))))))
                        base)))
    (if (and (>= s 1) (<= s 13))
        (append with-msg1
                (list (string-append ".byte 102, 15, 111, " (number->string (+ 195 a2)))
                      (string-append ".byte 102, 15, 58, 15, " (string-append (number->string (+ 195 a1)) ", 4"))
                      (string-append ".byte 102, 15, 254, " (number->string (+ 192 (* 8 (+ 3 prev)))))
                      (string-append ".byte 15, 56, 205, "
                                     (number->string (+ (+ 192 (* 8 (+ 3 prev))) (+ 3 a2))))))
        with-msg1)))

(define (%ucng-sha-ni-asm-lines)
  (let loop ((s 0) (acc '()))
    (if (< s 16)
        (loop (+ s 1) (append acc (%ucng-sha-ni-step-lines s)))
        acc)))

(define (%ucng-accel-shani-entry-lines)
  '(".text"
    ".globl scheme_entry"
    "scheme_entry:"
    "mov rax, qword ptr [rdi]"
    "cmp rax, 0"
    "je L_op_sha256"
    "cmp rax, 1"
    "je L_op_memcpy"
    "cmp rax, 2"
    "je L_op_preval"
    "cmp rax, 3"
    "je L_op_apply"
    "mov rax, -99"
    "shl rax, 2"
    "ret"
    "L_op_memcpy:"
    "mov rax, qword ptr [rdi+8]"
    "mov rsi, qword ptr [rdi+16]"
    "mov rcx, qword ptr [rdi+24]"
    "mov rdi, rax"
    "cld"
    "rep-movsb"
    "xor eax, eax"
    "ret"
    "L_op_sha256:"
    "mov rcx, qword ptr [rdi+16]"
    "cmp rcx, 0"
    "jle L_sha_ret0"
    "push rbx"
    "push rbp"
    "push r12"
    "push r13"
    "push r14"
    "push r15"
    "sub rsp, 328"
    "mov rax, qword ptr [rdi+8]"
    "mov qword ptr [rsp+256], rax"
    "mov qword ptr [rsp+264], rcx"
    "mov rax, qword ptr [rdi+24]"
    "mov qword ptr [rsp+272], rax"
    "mov rax, qword ptr [rdi+32]"
    "mov qword ptr [rsp+280], rax"
    "mov eax, 1"
    "xor ecx, ecx"
    "cpuid"
    "test ecx, 524288"
    "jz L_sha_block"
    "test ecx, 512"
    "jz L_sha_block"
    "mov eax, 7"
    "xor ecx, ecx"
    "cpuid"
    "test ebx, 536870912"
    "jnz L_sha_ni_entry"
    "jmp L_sha_block"
    "L_sha_ni_entry:"
    "mov rsi, qword ptr [rsp+272]"
    ".byte 243, 15, 111, 6"
    ".byte 243, 15, 111, 78, 16"
    ".byte 102, 15, 112, 192, 177"
    ".byte 102, 15, 112, 201, 27"
    ".byte 102, 15, 111, 208"
    ".byte 102, 15, 58, 15, 209, 8"
    ".byte 102, 15, 58, 14, 200, 240"
    "mov rdi, qword ptr [rsp+280]"
    ".byte 243, 15, 111, 191, 0, 1, 0, 0"
    "mov rsi, qword ptr [rsp+256]"
    "mov rcx, qword ptr [rsp+264]"
    "L_sha_ni_loop:"
    ".byte 243, 15, 127, 20, 36"
    ".byte 243, 15, 127, 76, 36, 16"
    ".byte 243, 15, 111, 30"
    ".byte 102, 15, 56, 0, 223"
    ".byte 243, 15, 111, 102, 16"
    ".byte 102, 15, 56, 0, 231"
    ".byte 243, 15, 111, 110, 32"
    ".byte 102, 15, 56, 0, 239"
    ".byte 243, 15, 111, 118, 48"
    ".byte 102, 15, 56, 0, 247"))

(define (%ucng-accel-shani-tail-lines)
  '(".byte 102, 15, 254, 20, 36"
    ".byte 102, 15, 254, 76, 36, 16"
    "add rsi, 64"
    "dec rcx"
    "jnz L_sha_ni_loop"
    "mov rsi, qword ptr [rsp+272]"
    ".byte 102, 15, 112, 210, 27"
    ".byte 102, 15, 112, 201, 177"
    ".byte 102, 15, 111, 194"
    ".byte 102, 15, 58, 14, 209, 240"
    ".byte 102, 15, 58, 15, 200, 8"
    ".byte 243, 15, 127, 22"
    ".byte 243, 15, 127, 78, 16"
    "add rsp, 328"
    "pop r15"
    "pop r14"
    "pop r13"
    "pop r12"
    "pop rbp"
    "pop rbx"
    "xor eax, eax"
    "ret"))

(define (%ucng-accel-sha-scalar-lines)
  '("L_sha_block:"
    "mov rsi, qword ptr [rsp+256]"
    "mov rbx, rsp"
    "mov rcx, 16"
    "L_sha_load_w:"
    "mov eax, dword ptr [rsi]"
    "bswap eax"
    "mov dword ptr [rbx], eax"
    "add rsi, 4"
    "add rbx, 4"
    "dec rcx"
    "jnz L_sha_load_w"
    "mov qword ptr [rsp+256], rsi"

    ;; Expand W[16..63]; rbx points to &W[16]
    "mov rcx, 48"
    "L_sha_exp_w:"
    "mov eax, dword ptr [rbx-60]"
    "mov edx, eax"
    ".byte 193, 200, 7"
    "mov r8d, eax"
    "mov eax, edx"
    ".byte 193, 200, 18"
    "xor r8d, eax"
    "mov eax, edx"
    "shr rax, 3"
    "xor r8d, eax"
    "mov eax, dword ptr [rbx-8]"
    "mov edx, eax"
    ".byte 193, 200, 17"
    "mov r9d, eax"
    "mov eax, edx"
    ".byte 193, 200, 19"
    "xor r9d, eax"
    "mov eax, edx"
    "shr rax, 10"
    "xor r9d, eax"
    "mov eax, dword ptr [rbx-64]"
    "add eax, r8d"
    "add eax, dword ptr [rbx-28]"
    "add eax, r9d"
    "mov dword ptr [rbx], eax"
    "add rbx, 4"
    "dec rcx"
    "jnz L_sha_exp_w"

    ;; Load state h0..h7 into r8d..r15d
    "mov rsi, qword ptr [rsp+272]"
    "mov r8d, dword ptr [rsi]"
    "mov r9d, dword ptr [rsi+4]"
    "mov r10d, dword ptr [rsi+8]"
    "mov r11d, dword ptr [rsi+12]"
    "mov r12d, dword ptr [rsi+16]"
    "mov r13d, dword ptr [rsi+20]"
    "mov r14d, dword ptr [rsi+24]"
    "mov r15d, dword ptr [rsi+28]"
    "mov rsi, rsp"
    "mov rdi, qword ptr [rsp+280]"
    "mov rcx, 64"

    "L_sha_round:"
    ;; Sigma1(e = r12d) -> ebx
    "mov eax, r12d"
    ".byte 193, 200, 6"
    "mov ebx, eax"
    "mov eax, r12d"
    ".byte 193, 200, 11"
    "xor ebx, eax"
    "mov eax, r12d"
    ".byte 193, 200, 25"
    "xor ebx, eax"
    ;; Ch(e, f, g) = ((f ^ g) & e) ^ g -> edx
    "mov edx, r13d"
    "xor edx, r14d"
    "and edx, r12d"
    "xor edx, r14d"
    ;; temp1 = hh + Sigma1 + Ch + K[i] + W[i] -> ebp
    "mov ebp, r15d"
    "add ebp, ebx"
    "add ebp, edx"
    "add ebp, dword ptr [rdi]"
    "add ebp, dword ptr [rsi]"
    ;; Sigma0(a = r8d) -> ebx
    "mov eax, r8d"
    ".byte 193, 200, 2"
    "mov ebx, eax"
    "mov eax, r8d"
    ".byte 193, 200, 13"
    "xor ebx, eax"
    "mov eax, r8d"
    ".byte 193, 200, 22"
    "xor ebx, eax"
    ;; Maj(a, b, c) = (a & b) | (c & (a ^ b)) -> eax
    "mov eax, r8d"
    "xor eax, r9d"
    "and eax, r10d"
    "mov edx, r8d"
    "and edx, r9d"
    "or eax, edx"
    ;; temp2 -> ebx
    "add ebx, eax"
    ;; Rotate a..hh
    "mov r15d, r14d"
    "mov r14d, r13d"
    "mov r13d, r12d"
    "mov r12d, r11d"
    "add r12d, ebp"
    "mov r11d, r10d"
    "mov r10d, r9d"
    "mov r9d, r8d"
    "mov r8d, ebp"
    "add r8d, ebx"
    "add rsi, 4"
    "add rdi, 4"
    "dec rcx"
    "jnz L_sha_round"

    ;; Update state
    "mov rsi, qword ptr [rsp+272]"
    "add dword ptr [rsi], r8d"
    "add dword ptr [rsi+4], r9d"
    "add dword ptr [rsi+8], r10d"
    "add dword ptr [rsi+12], r11d"
    "add dword ptr [rsi+16], r12d"
    "add dword ptr [rsi+20], r13d"
    "add dword ptr [rsi+24], r14d"
    "add dword ptr [rsi+28], r15d"
    "mov rax, qword ptr [rsp+264]"
    "dec rax"
    "mov qword ptr [rsp+264], rax"
    "jnz L_sha_block"
    "add rsp, 328"
    "pop r15"
    "pop r14"
    "pop r13"
    "pop r12"
    "pop rbp"
    "pop rbx"
    "L_sha_ret0:"
    "xor eax, eax"
    "ret"))

(define (%ucng-accel-preval-lines)
  '("L_op_preval:"
    "mov r8, rdi"
    "mov rsi, qword ptr [r8+64]"
    "mov rcx, qword ptr [r8+72]"
    "cmp rcx, 0"
    "je L_p2_ext_start"
    "L_p2_loc_loop:"
    "movzx eax, byte ptr [rsi+3]"
    "cmp eax, 0"
    "jne L_p2_e1"
    "movzx eax, byte ptr [rsi]"
    "cmp eax, 1"
    "jb L_p2_e2"
    "cmp eax, 5"
    "ja L_p2_e2"
    "movzx edx, byte ptr [rsi+1]"
    "cmp edx, 0"
    "je L_p2_loc_s0"
    "cmp edx, 2"
    "je L_p2_loc_s2"
    "cmp edx, 1"
    "jne L_p2_e3"
    "mov r9, qword ptr [r8+48]"
    "jmp L_p2_loc_chk_tsec"
    "L_p2_loc_s0:"
    "mov r9, qword ptr [r8+40]"
    "jmp L_p2_loc_chk_tsec"
    "L_p2_loc_s2:"
    "mov r9, qword ptr [r8+56]"
    "L_p2_loc_chk_tsec:"
    "cmp eax, 4"
    "jb L_p2_loc_tsec_range"
    "cmp edx, 0"
    "jne L_p2_e4"
    "jmp L_p2_loc_bounds"
    "L_p2_loc_tsec_range:"
    "movzx edx, byte ptr [rsi+2]"
    "cmp edx, 3"
    "ja L_p2_e5"
    "L_p2_loc_bounds:"
    "mov r10d, dword ptr [rsi+4]"
    "mov r11, 4"
    "cmp eax, 1"
    "jne L_p2_loc_w_done"
    "mov r11, 8"
    "L_p2_loc_w_done:"
    "add r10, r11"
    "cmp r10, r9"
    "ja L_p2_e6"
    "add rsi, 16"
    "dec rcx"
    "jnz L_p2_loc_loop"

    "L_p2_ext_start:"
    "mov rsi, qword ptr [r8+80]"
    "mov rcx, qword ptr [r8+88]"
    "cmp rcx, 0"
    "je L_p2_ok"
    "L_p2_ext_loop:"
    "movzx eax, byte ptr [rsi+3]"
    "cmp eax, 0"
    "jne L_p2_e7"
    "movzx eax, byte ptr [rsi]"
    "cmp eax, 10"
    "jb L_p2_e8"
    "cmp eax, 14"
    "ja L_p2_e8"
    "movzx edx, byte ptr [rsi+1]"
    "cmp edx, 0"
    "je L_p2_ext_s0"
    "cmp edx, 2"
    "je L_p2_ext_s2"
    "cmp edx, 1"
    "jne L_p2_e9"
    "mov r9, qword ptr [r8+48]"
    "jmp L_p2_ext_weak"
    "L_p2_ext_s0:"
    "mov r9, qword ptr [r8+40]"
    "jmp L_p2_ext_weak"
    "L_p2_ext_s2:"
    "mov r9, qword ptr [r8+56]"
    "L_p2_ext_weak:"
    "cmp eax, 11"
    "ja L_p2_ext_sym"
    "cmp edx, 0"
    "jne L_p2_e10"
    "L_p2_ext_sym:"
    "mov r10d, dword ptr [rsi+4]"
    "cmp r10, qword ptr [r8+104]"
    "jae L_p2_e11"
    "mov r10d, dword ptr [rsi+8]"
    "mov r11, 4"
    "cmp eax, 12"
    "jne L_p2_ext_w_done"
    "mov r11, 8"
    "L_p2_ext_w_done:"
    "add r10, r11"
    "cmp r10, r9"
    "ja L_p2_e12"
    "add rsi, 16"
    "dec rcx"
    "jnz L_p2_ext_loop"
    "L_p2_ok:"
    "xor eax, eax"
    "ret"
    "L_p2_e1:"  "mov rax, -1"  "shl rax, 2" "ret"
    "L_p2_e2:"  "mov rax, -2"  "shl rax, 2" "ret"
    "L_p2_e3:"  "mov rax, -3"  "shl rax, 2" "ret"
    "L_p2_e4:"  "mov rax, -4"  "shl rax, 2" "ret"
    "L_p2_e5:"  "mov rax, -5"  "shl rax, 2" "ret"
    "L_p2_e6:"  "mov rax, -6"  "shl rax, 2" "ret"
    "L_p2_e7:"  "mov rax, -7"  "shl rax, 2" "ret"
    "L_p2_e8:"  "mov rax, -8"  "shl rax, 2" "ret"
    "L_p2_e9:"  "mov rax, -9"  "shl rax, 2" "ret"
    "L_p2_e10:" "mov rax, -10" "shl rax, 2" "ret"
    "L_p2_e11:" "mov rax, -11" "shl rax, 2" "ret"
    "L_p2_e12:" "mov rax, -12" "shl rax, 2" "ret"))

(define (%ucng-accel-apply-lines)
  '("L_op_apply:"
    "push rbx"
    "push rbp"
    "mov rbx, rdi"
    "mov r8, qword ptr [rbx+8]"
    "mov r9, qword ptr [rbx+16]"
    "mov r10, qword ptr [rbx+24]"
    "mov r11, qword ptr [rbx+32]"
    "mov rbp, qword ptr [rbx+96]"

    "mov rsi, qword ptr [rbx+64]"
    "mov rcx, qword ptr [rbx+72]"
    "cmp rcx, 0"
    "je L_a3_ext_start"
    "L_a3_loc_loop:"
    "movzx eax, byte ptr [rsi+1]"
    "cmp eax, 0"
    "jne L_a3_loc_p_nz"
    "xor edi, edi"
    "jmp L_a3_loc_p_done"
    "L_a3_loc_p_nz:"
    "cmp eax, 2"
    "je L_a3_loc_p2"
    "mov rdi, r9"
    "jmp L_a3_loc_p_done"
    "L_a3_loc_p2:"
    "mov rdi, r10"
    "L_a3_loc_p_done:"
    "mov edx, dword ptr [rsi+4]"
    "add rdi, rdx"
    "add rdi, r8"
    "movzx eax, byte ptr [rsi]"
    "mov rdx, qword ptr [rsi+8]"
    "cmp eax, 3"
    "ja L_a3_loc_weak"
    "movzx eax, byte ptr [rsi+2]"
    "cmp eax, 0"
    "jne L_a3_loc_ts1"
    "mov rax, r8"
    "jmp L_a3_loc_t_done"
    "L_a3_loc_ts1:"
    "cmp eax, 1"
    "jne L_a3_loc_ts2"
    "mov rax, r8"
    "add rax, r9"
    "jmp L_a3_loc_t_done"
    "L_a3_loc_ts2:"
    "cmp eax, 2"
    "jne L_a3_loc_ts3"
    "mov rax, r8"
    "add rax, r10"
    "jmp L_a3_loc_t_done"
    "L_a3_loc_ts3:"
    "mov rax, r8"
    "add rax, r10"
    "add rax, r11"
    "L_a3_loc_t_done:"
    "add rdx, rax"
    "movzx eax, byte ptr [rsi]"
    "cmp eax, 1"
    "jne L_a3_loc_rk2"
    "mov qword ptr [rdi], rdx"
    "jmp L_a3_loc_next"
    "L_a3_loc_rk2:"
    "cmp eax, 2"
    "jne L_a3_loc_rk3"
    "mov eax, edx"
    "cmp rax, rdx"
    "jne L_a3_e2"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_loc_next"
    "L_a3_loc_rk3:"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e3"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_loc_next"

    "L_a3_loc_weak:"
    "cmp eax, 4"
    "jne L_a3_loc_rk5"
    "sub rdx, rdi"
    "sub rdx, 4"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e4"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_loc_next"
    "L_a3_loc_rk5:"
    "xor eax, eax"
    "sub rax, rdi"
    "sub rax, 4"
    "sub rax, rdx"
    "mov rdx, rax"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e5"
    "mov dword ptr [rdi], edx"
    "L_a3_loc_next:"
    "add rsi, 16"
    "dec rcx"
    "jnz L_a3_loc_loop"

    "L_a3_ext_start:"
    "mov rsi, qword ptr [rbx+80]"
    "mov rcx, qword ptr [rbx+88]"
    "cmp rcx, 0"
    "je L_a3_ok"
    "L_a3_ext_loop:"
    "movzx eax, byte ptr [rsi+1]"
    "cmp eax, 0"
    "jne L_a3_ext_p_nz"
    "xor edi, edi"
    "jmp L_a3_ext_p_done"
    "L_a3_ext_p_nz:"
    "cmp eax, 2"
    "je L_a3_ext_p2"
    "mov rdi, r9"
    "jmp L_a3_ext_p_done"
    "L_a3_ext_p2:"
    "mov rdi, r10"
    "L_a3_ext_p_done:"
    "mov edx, dword ptr [rsi+8]"
    "add rdi, rdx"
    "add rdi, r8"
    "mov eax, dword ptr [rsi+4]"
    "shl rax, 3"
    "add rax, rbp"
    "mov rdx, qword ptr [rax]"
    "movsxd rax, dword ptr [rsi+12]"
    "add rdx, rax"
    "movzx eax, byte ptr [rsi]"
    "cmp eax, 10"
    "jne L_a3_ext_rk11"
    "sub rdx, rdi"
    "sub rdx, 4"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e10"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_ext_next"
    "L_a3_ext_rk11:"
    "cmp eax, 11"
    "jne L_a3_ext_rk12"
    "sub rdx, rdi"
    "sub rdx, 4"
    "movzx eax, byte ptr [rsi+2]"
    "sub rdx, rax"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e11"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_ext_next"
    "L_a3_ext_rk12:"
    "cmp eax, 12"
    "jne L_a3_ext_rk13"
    "mov qword ptr [rdi], rdx"
    "jmp L_a3_ext_next"
    "L_a3_ext_rk13:"
    "cmp eax, 13"
    "jne L_a3_ext_rk14"
    "mov eax, edx"
    "cmp rax, rdx"
    "jne L_a3_e13"
    "mov dword ptr [rdi], edx"
    "jmp L_a3_ext_next"
    "L_a3_ext_rk14:"
    "movsxd rax, edx"
    "cmp rax, rdx"
    "jne L_a3_e14"
    "mov dword ptr [rdi], edx"
    "L_a3_ext_next:"
    "add rsi, 16"
    "dec rcx"
    "jnz L_a3_ext_loop"

    "L_a3_ok:"
    "xor eax, eax"
    "pop rbp"
    "pop rbx"
    "ret"
    "L_a3_e2:"  "mov rax, -22" "jmp L_a3_err"
    "L_a3_e3:"  "mov rax, -23" "jmp L_a3_err"
    "L_a3_e4:"  "mov rax, -24" "jmp L_a3_err"
    "L_a3_e5:"  "mov rax, -25" "jmp L_a3_err"
    "L_a3_e10:" "mov rax, -30" "jmp L_a3_err"
    "L_a3_e11:" "mov rax, -31" "jmp L_a3_err"
    "L_a3_e13:" "mov rax, -33" "jmp L_a3_err"
    "L_a3_e14:" "mov rax, -34"
    "L_a3_err:"
    "shl rax, 2"
    "pop rbp"
    "pop rbx"
    "ret"))

(define (%ucng-accel-asm-lines)
  (append (%ucng-accel-shani-entry-lines)
          (append (%ucng-sha-ni-asm-lines)
                  (append (%ucng-accel-shani-tail-lines)
                          (append (%ucng-accel-sha-scalar-lines)
                                  (append (%ucng-accel-preval-lines)
                                          (%ucng-accel-apply-lines)))))))

(define (%ucng-ensure-accel-entry!)
  (cond-expand
    ((or aarch64 arm64) #f)
    (else
     (let ((cached (car *ucng-accel-slab-box*)))
       (if cached
           (if (eq? cached 'disabled) #f cached)
           (let* ((slab-box (cons #f '()))
                  (len-box (cons 0 '()))
                  (alloc-cb
                   (lambda (rx-len rw-len total-len)
                     (let* ((sp (sys-mmap-32bit total-len))
                            (sa (%to-fixnum sp)))
                       (if (<= sa 0)
                           (list '%cng-error sa)
                           (begin
                             (set-car! slab-box sp)
                             (set-car! len-box total-len)
                             (list '%cng-slab sp sa))))))
                  (asm-res (assemble-x86-lines-at-base-with-externs
                            (%ucng-accel-asm-lines) alloc-cb #f)))
             (if (and (pair? asm-res)
                      (not (memq (car asm-res) '(%cng-error %asm-unresolved-symbol %asm-reloc-overflow))))
                 (let* ((sp (car slab-box))
                        (total-len (car len-box))
                        (text-bv (list-ref asm-res 0))
                        (entry-off (list-ref asm-res 4))
                        (rx-len (list-ref asm-res 5)))
                   (%cng-copy-bv-slice-to-raw! sp 0 text-bv 0 (bytevector-length text-bv))
                   (if (= (sys-mprotect sp rx-len 5) 0)
                       (let ((entry-ptr (%ptr-add sp entry-off)))
                         (set-car! *ucng-accel-slab-box* entry-ptr)
                         entry-ptr)
                       (begin
                         (sys-munmap sp total-len)
                         (set-car! *ucng-accel-slab-box* 'disabled)
                         #f)))
                 (begin
                   (if (and (car slab-box) (> (car len-box) 0))
                       (sys-munmap (car slab-box) (car len-box)))
                   (set-car! *ucng-accel-slab-box* 'disabled)
                   #f))))))))

(define (%ucng-sha256-accel-finish! entry src-bv src-raw start-off end-off)
  (let* ((k-bv (%ucng-get-sha256-k-bv))
         (rem (- end-off start-off))
         (full-blocks (quotient rem 64))
         (tail-len (modulo rem 64))
         (tail-blocks (if (>= tail-len 56) 2 1))
         (tail-bytes (* tail-blocks 64))
         (tail-bv (make-bytevector tail-bytes 0))
         (tail-src-base (+ start-off (* full-blocks 64)))
         (state-bv (make-bytevector 32 0))
         (args-bv (make-bytevector 40 0)))
    (if src-bv
        (let copy-tail ((ti 0))
          (if (< ti tail-len)
              (begin
                (bytevector-u8-set! tail-bv ti (bytevector-u8-ref src-bv (+ tail-src-base ti)))
                (copy-tail (+ ti 1)))))
        (let copy-tail-raw ((ti 0))
          (if (< ti tail-len)
              (begin
                (bytevector-u8-set! tail-bv ti (%raw-load-u8 src-raw (+ tail-src-base ti)))
                (copy-tail-raw (+ ti 1))))))
    (bytevector-u8-set! tail-bv tail-len #x80)
    (let ((bit-len (* rem 8))
          (tail-pos (- tail-bytes 8)))
      (let bit-loop ((k 7) (v bit-len))
        (if (>= k 0)
            (begin
              (bytevector-u8-set! tail-bv (+ tail-pos k) (modulo v 256))
              (bit-loop (- k 1) (quotient v 256))))))
    (ucng-write-u32-le! state-bv 0 #x6a09e667)
    (ucng-write-u32-le! state-bv 4 #xbb67ae85)
    (ucng-write-u32-le! state-bv 8 #x3c6ef372)
    (ucng-write-u32-le! state-bv 12 #xa54ff53a)
    (ucng-write-u32-le! state-bv 16 #x510e527f)
    (ucng-write-u32-le! state-bv 20 #x9b05688c)
    (ucng-write-u32-le! state-bv 24 #x1f83d9ab)
    (ucng-write-u32-le! state-bv 28 #x5be0cd19)
    ;; GC-safe: compute all raw pointers immediately before synchronous leaf calls
    (let ((args-ptr (%ptr-add (%ptr-untag args-bv) 8))
          (state-ptr (%ptr-add (%ptr-untag state-bv) 8))
          (k-ptr (%ptr-add (%ptr-untag k-bv) 8)))
      (%raw-store! args-ptr 0 0)
      (%raw-store! args-ptr 24 state-ptr)
      (%raw-store! args-ptr 32 k-ptr)
      (if (> full-blocks 0)
          (begin
            (%raw-store! args-ptr 8
                         (if src-bv
                             (%ptr-add (%ptr-untag src-bv) (+ 8 start-off))
                             (%ptr-add src-raw start-off)))
            (%raw-store! args-ptr 16 (%to-raw full-blocks))
            (%jit-call-raw1 entry args-ptr)))
      (%raw-store! args-ptr 8 (%ptr-add (%ptr-untag tail-bv) 8))
      (%raw-store! args-ptr 16 (%to-raw tail-blocks))
      (%jit-call-raw1 entry args-ptr))
    (let ((digest (make-bytevector 32 0)))
      (let pack-loop ((i 0))
        (if (< i 8)
            (let* ((word (ucng-read-u32-le state-bv (* i 4)))
                   (base (* i 4))
                   (b3 (quotient word 16777216)) (r3 (- word (* b3 16777216)))
                   (b2 (quotient r3 65536))      (r2 (- r3 (* b2 65536)))
                   (b1 (quotient r2 256))        (b0 (- r2 (* b1 256))))
              (bytevector-u8-set! digest base b3)
              (bytevector-u8-set! digest (+ base 1) b2)
              (bytevector-u8-set! digest (+ base 2) b1)
              (bytevector-u8-set! digest (+ base 3) b0)
              (pack-loop (+ i 1)))))
      digest)))

;; Pluggable native SHA-256 hook (Issue #1365, e.g. Dual-Mode (proteus contrib sha256))
(define *ucng-native-sha256-hook* (cons #f '()))
(define *ucng-sha256-hook-fallback-count* (cons 0 '()))

(define (ucng-register-native-sha256-hook! fn)
  (if (not (procedure? fn))
      (error "ucng-register-native-sha256-hook!: expected procedure (CWE-704)" fn)
      (set-car! *ucng-native-sha256-hook* fn)))

(define (ucng-clear-native-sha256-hook!)
  (set-car! *ucng-native-sha256-hook* #f))

(define (ucng-sha256-hook-fallback-count)
  (car *ucng-sha256-hook-fallback-count*))

(define (ucng-sha256-backend-kind)
  (cond
    ((%ucng-ensure-accel-entry!) 'x86-accel)
    ((procedure? (car *ucng-native-sha256-hook*)) 'native-hook)
    (else 'pure-scheme)))

(define (ucng-sha256-via-hook-or-fallback bv start-off end-off)
  (let ((hook (car *ucng-native-sha256-hook*)))
    (if (not (procedure? hook))
        (sbi-sha256-bytevector-range bv start-off end-off)
        (let ((res (guard (ex (else #f))
                     (hook bv start-off end-off))))
          (if (and (bytevector? res) (= (bytevector-length res) 32))
              res
              (begin
                (set-car! *ucng-sha256-hook-fallback-count*
                          (+ (car *ucng-sha256-hook-fallback-count*) 1))
                (sbi-sha256-bytevector-range bv start-off end-off)))))))

(define (ucng-sha256-bytevector-range bv start-off end-off)
  (let ((entry (%ucng-ensure-accel-entry!)))
    (if entry
        (%ucng-sha256-accel-finish! entry bv #f start-off end-off)
        (ucng-sha256-via-hook-or-fallback bv start-off end-off))))

(define (ucng-sha256-bytevector bv)
  (ucng-sha256-bytevector-range bv 0 (bytevector-length bv)))

(define (ucng-sha256-raw-ptr-range raw-ptr start-off end-off)
  (let ((entry (%ucng-ensure-accel-entry!)))
    (if entry
        (%ucng-sha256-accel-finish! entry #f raw-ptr start-off end-off)
        (let* ((rem (- end-off start-off))
               (tmp (make-bytevector rem 0)))
          (let loop ((i 0))
            (if (< i rem)
                (begin
                  (bytevector-u8-set! tmp i (%raw-load-u8 raw-ptr (+ start-off i)))
                  (loop (+ i 1)))))
          (ucng-sha256-via-hook-or-fallback tmp 0 rem)))))

(define (%ucng-copy-raw-to-slab-fast! slab-ptr dst-off src-raw src-off len)
  (if (> len 0)
      (let ((entry (and (>= len 256) (%ucng-ensure-accel-entry!))))
        (if entry
            (let* ((args-bv (make-bytevector 32 0))
                   (args-ptr (%ptr-add (%ptr-untag args-bv) 8)))
              (%raw-store! args-ptr 0 (%to-raw 1))
              (%raw-store! args-ptr 8 (%ptr-add slab-ptr dst-off))
              (%raw-store! args-ptr 16 (%ptr-add src-raw src-off))
              (%raw-store! args-ptr 24 (%to-raw len))
              (%jit-call-raw1 entry args-ptr))
            (let loop ((i 0))
              (if (< i len)
                  (begin
                    (%raw-store-u8! slab-ptr (+ dst-off i) (%raw-load-u8 src-raw (+ src-off i)))
                    (loop (+ i 1)))))))))

(define (ucng-raw-u16-le ptr off)
  (+ (%raw-load-u8 ptr off)
     (* (%raw-load-u8 ptr (+ off 1)) 256)))

(define (ucng-raw-u32-le ptr off)
  (+ (+ (%raw-load-u8 ptr off)
        (* (%raw-load-u8 ptr (+ off 1)) 256))
     (+ (* (%raw-load-u8 ptr (+ off 2)) 65536)
        (* (%raw-load-u8 ptr (+ off 3)) 16777216))))

(define (ucng-raw-s32-le ptr off)
  (let ((u (ucng-raw-u32-le ptr off)))
    (if (>= u 2147483648)
        (- u 4294967296)
        u)))

(define (ucng-raw-u64-le ptr off)
  (let ((lo (ucng-raw-u32-le ptr off))
        (hi (ucng-raw-u32-le ptr (+ off 4))))
    (+ lo (* hi 4294967296))))

(define (ucng-raw-s64-le ptr off)
  (let ((lo (ucng-raw-u32-le ptr off))
        (hi (ucng-raw-u32-le ptr (+ off 4))))
    (if (< hi 2147483648)
        (+ lo (* hi 4294967296))
        (+ lo (* (- hi 4294967296) 4294967296)))))

(define (ucng-raw-utf8->string ptr off len)
  (let ((bv (make-bytevector len 0)))
    (let loop ((i 0))
      (if (< i len)
          (begin
            (bytevector-u8-set! bv i (%raw-load-u8 ptr (+ off i)))
            (loop (+ i 1)))))
    (sbi-utf8-slice->string bv 0 len)))

(define (%ucng-raw-slice-match? ptr off expected-bv len)
  (let loop ((i 0))
    (cond
      ((>= i len) #t)
      ((= (%raw-load-u8 ptr (+ off i)) (bytevector-u8-ref expected-bv i))
       (loop (+ i 1)))
      (else #f))))

(define (ucng-copy-bv-slice! dst dst-off src src-off len)
  (let ((entry (and (>= len 256) (%ucng-ensure-accel-entry!))))
    (if entry
        (let* ((args-bv (make-bytevector 32 0))
               (args-ptr (%ptr-add (%ptr-untag args-bv) 8)))
          (%raw-store! args-ptr 0 (%to-raw 1))
          (%raw-store! args-ptr 8 (%ptr-add (%ptr-untag dst) (+ 8 dst-off)))
          (%raw-store! args-ptr 16 (%ptr-add (%ptr-untag src) (+ 8 src-off)))
          (%raw-store! args-ptr 24 (%to-raw len))
          (%jit-call-raw1 entry args-ptr))
        (let loop ((i 0))
          (if (< i len)
              (begin
                (bytevector-u8-set! dst (+ dst-off i) (bytevector-u8-ref src (+ src-off i)))
                (loop (+ i 1))))))))

(define (ucng-zero-bv-range! bv off width)
  (let loop ((i 0))
    (if (< i width)
        (begin
          (bytevector-u8-set! bv (+ off i) 0)
          (loop (+ i 1))))))

(define (ucng-raw-store-u32-le! ptr off val)
  (let* ((u (modulo (if (< val 0) (+ val 4294967296) val) 4294967296))
         (b0 (modulo u 256))
         (q0 (quotient u 256))
         (b1 (modulo q0 256))
         (q1 (quotient q0 256))
         (b2 (modulo q1 256))
         (b3 (quotient q1 256)))
    (%raw-store-u8! ptr off b0)
    (%raw-store-u8! ptr (+ off 1) b1)
    (%raw-store-u8! ptr (+ off 2) b2)
    (%raw-store-u8! ptr (+ off 3) b3)))

(define (ucng-raw-store-u64-le! ptr off val)
  (if (>= val 0)
      (begin
        (ucng-raw-store-u32-le! ptr off (modulo val 4294967296))
        (ucng-raw-store-u32-le! ptr (+ off 4) (quotient val 4294967296)))
      (let* ((nv (- 0 val))
             (lo0 (modulo nv 4294967296))
             (hi0 (modulo (quotient nv 4294967296) 4294967296)))
        (if (= lo0 0)
            (begin
              (ucng-raw-store-u32-le! ptr off 0)
              (ucng-raw-store-u32-le! ptr (+ off 4) (modulo (- 4294967296 hi0) 4294967296)))
            (begin
              (ucng-raw-store-u32-le! ptr off (- 4294967296 lo0))
              (ucng-raw-store-u32-le! ptr (+ off 4) (- 4294967295 hi0)))))))

;;; -----------------------------------------------------------------------
;;; 2. Bounded Bulk POSIX I/O & Atomic Cache Persistence (CWE-59/362/377/400)
;;; -----------------------------------------------------------------------

(define (ucng-max-file-bytes)
  (+ (cng-max-slab-bytes) 16777216))

(define (%ucng-open-reg-fstat path max-bytes nofollow?)
  (if (not (cli-safe-path-str? path))
      (cons 'error "invalid file path")
      (let* ((flags (+ *ucng-o-nonblock* (if nofollow? *ucng-o-nofollow* 0)))
             (fd (sys-open path flags 0)))
        (if (< fd 0)
            (if (= fd -2)
                (cons 'not-found path)
                (cons 'error (list "sys-open failed" fd path)))
            (guard (ex (else
                        (guard (ex2 (else #f)) (sys-close fd))
                        (cons 'error ex)))
              (let* ((statbuf (make-bytevector 160 0))
                     (st-ret (sys-fstat fd statbuf)))
                (if (< st-ret 0)
                    (begin
                      (sys-close fd)
                      (cons 'error (list "sys-fstat failed" st-ret path)))
                    (let ((mode (ucng-read-u32-le statbuf *ucng-stat-mode-off*))
                          (size (ucng-read-u64-le statbuf *ucng-stat-size-off*)))
                      (cond
                        ((not (= (bitwise-and mode *ucng-s-ifmt*) *ucng-s-ifreg*))
                         (sys-close fd)
                         (cons 'error (list "not a regular file (CWE-59)" mode path)))
                        ((or (< size 0) (> size max-bytes))
                         (sys-close fd)
                         (cons 'error (list "file size exceeds limit (CWE-400)" size max-bytes)))
                        (else
                         (list 'ok fd size)))))))))))

(define (ucng-mmap-file-ro-bounded path max-bytes nofollow?)
  (let ((st (%ucng-open-reg-fstat path max-bytes nofollow?)))
    (if (not (eq? (car st) 'ok))
        st
        (let ((fd (cadr st))
              (size (caddr st)))
          (if (= size 0)
              (begin
                (sys-close fd)
                (list 'ok #f 0))
              (let* ((mp (sys-mmap-file-ro fd size))
                     (mp-addr (%to-fixnum mp)))
                (sys-close fd)
                (if (<= mp-addr 0)
                    (cons 'error (list "sys-mmap-file-ro failed" mp-addr path))
                    (list 'ok mp size))))))))

(define (ucng-read-file-bytes-bounded path max-bytes nofollow?)
  (let ((st (%ucng-open-reg-fstat path max-bytes nofollow?)))
    (if (not (eq? (car st) 'ok))
        st
        (let ((fd (cadr st))
              (size (caddr st)))
          (guard (ex (else
                      (guard (ex2 (else #f)) (sys-close fd))
                      (cons 'error ex)))
            (let ((bv (make-bytevector size 0)))
              (let loop ((pos 0))
                (if (< pos size)
                    (let* ((rem (- size pos))
                           (chunk (if (> rem 1048576) 1048576 rem))
                           (n (sys-read fd (%ptr-add (%ptr-untag bv) (+ 8 pos)) chunk)))
                      (cond
                        ((= n -4) (loop pos))
                        ((<= n 0)
                         (sys-close fd)
                         (cons 'error (list "unexpected EOF or sys-read failure" n pos size)))
                        (else (loop (+ pos n)))))
                    (let* ((probe (make-bytevector 1 0))
                           (extra (let e-loop ()
                                    (let ((r (sys-read fd (%ptr-add (%ptr-untag probe) 8) 1)))
                                      (if (= r -4) (e-loop) r)))))
                      (sys-close fd)
                      (if (= extra 0)
                          (cons 'ok bv)
                          (cons 'error (list "file grew concurrently during read" extra path))))))))))))

(define (ucng-random-hex-suffix)
  (let ((rb (make-bytevector 8 0)))
    (let ((r (sys-getrandom rb 8 0)))
      (if (< r 8)
          (let ((ts (sys-clock-gettime-monotonic)))
            (if (pair? ts)
                (string-append (number->string (car ts)) "_" (number->string (cdr ts)))
                "0"))
          (sbi-bytes->hex rb)))))

(define (ucng-write-file-atomic! dest-path bv)
  (if (not (cli-safe-path-str? dest-path))
      (cons 'error "invalid output path")
      (let* ((pid (sys-getpid))
             (rand-hex (ucng-random-hex-suffix))
             (tmp-path (string-append dest-path
                                      ".tmp."
                                      (number->string pid)
                                      "."
                                      rand-hex))
             (flags (+ *ucng-o-wronly-creat-excl* *ucng-o-nofollow*))
             (fd (sys-open tmp-path flags 384))) ; mode 0600
        (if (< fd 0)
            (cons 'error (list "failed to open temp cache file" fd tmp-path))
            (guard (ex (else
                        (guard (ex2 (else #f)) (sys-close fd))
                        (guard (ex3 (else #f)) (sys-unlink tmp-path))
                        (cons 'error ex)))
              (let ((total (bytevector-length bv)))
                (let loop ((pos 0))
                  (if (< pos total)
                      (let* ((rem (- total pos))
                             (chunk (if (> rem 65536) 65536 rem))
                             (n (sys-write fd (%ptr-add (%ptr-untag bv) (+ 8 pos)) chunk)))
                        (cond
                          ((= n -4) (loop pos))
                          ((<= n 0)
                           (sys-close fd)
                           (sys-unlink tmp-path)
                           (cons 'error (list "sys-write failed" n pos total)))
                          (else (loop (+ pos n)))))
                      (let ((cret (sys-close fd)))
                        (if (< cret 0)
                            (begin
                              (sys-unlink tmp-path)
                              (cons 'error (list "sys-close failed" cret tmp-path)))
                            (let ((rret (sys-rename tmp-path dest-path)))
                              (if (< rret 0)
                                  (begin
                                    (sys-unlink tmp-path)
                                    (cons 'error (list "sys-rename failed" rret tmp-path dest-path)))
                                  (cons 'ok dest-path)))))))))))))

(define (ucng-ensure-cache-dir! dir-path)
  (if (not (cli-safe-path-str? dir-path))
      (cons 'error "invalid cache directory path")
      (let* ((statbuf (make-bytevector 160 0))
             (ret (sys-newfstatat *sys-at-fdcwd* dir-path statbuf *ucng-at-symlink-nofollow*)))
        (if (= ret -2)
            (let ((mret (sys-mkdir dir-path 448))) ; mode 0700
              (if (and (< mret 0) (not (= mret -17))) ; ignore EEXIST from race
                  (cons 'error (list "sys-mkdir failed" mret dir-path))
                  (let ((ret2 (sys-newfstatat *sys-at-fdcwd* dir-path statbuf *ucng-at-symlink-nofollow*)))
                    (if (< ret2 0)
                        (cons 'error (list "sys-newfstatat failed after mkdir" ret2 dir-path))
                        (let ((mode (ucng-read-u32-le statbuf *ucng-stat-mode-off*)))
                          (if (= (bitwise-and mode *ucng-s-ifmt*) *ucng-s-ifdir*)
                              (cons 'ok dir-path)
                              (cons 'error (list "cache dir is not a directory (CWE-59)" mode dir-path))))))))
            (if (< ret 0)
                (cons 'error (list "sys-newfstatat failed on cache dir" ret dir-path))
                (let ((mode (ucng-read-u32-le statbuf *ucng-stat-mode-off*)))
                  (if (= (bitwise-and mode *ucng-s-ifmt*) *ucng-s-ifdir*)
                      (cons 'ok dir-path)
                      (cons 'error (list "cache dir is not a real directory (CWE-59)" mode dir-path)))))))))

;;; -----------------------------------------------------------------------
;;; 3. Dynamic Host ABI Fingerprint & Content-Addressed Keys
;;; -----------------------------------------------------------------------

(define (ucng-host-abi-fingerprint)
  (or (car *ucng-abi-fingerprint-box*)
      (let* ((bounds (%get-hexp-bounds))
             (bptr (if (not (= bounds 0)) (%raw-load bounds 0) 0))
             (bcnt (if (not (= bounds 0)) (%to-fixnum (%raw-load bounds 8)) 0))
             (use-sec? (and (not (= bptr 0)) (> bcnt 0) (<= bcnt 65536)))
             (tbl (if use-sec? bptr (%get-host-export-table)))
             (cnt (if use-sec?
                      bcnt
                      (if (= tbl 0) 0 (%to-fixnum (%raw-load tbl 0)))))
             (base-off (if use-sec? 0 8))
             (w (sbi-make-writer))
             (prefix (sbi-string->utf8-bytes "proteus-ucng-v1")))
        (sbi-buf-bytes! w prefix)
        (sbi-buf-u8! w 0)
        (if (or (= tbl 0) (<= cnt 0) (> cnt 65536))
            (sbi-buf-u32-le! w 0)
            (begin
              (sbi-buf-u32-le! w cnt)
              (let loop ((i 0))
                (if (< i cnt)
                    (let* ((off (+ base-off (* i 16)))
                           (name-ptr (%raw-load tbl off)))
                      (if (not (= name-ptr 0))
                          (let cloop ((k 0))
                            (if (< k *ucng-max-sym-len*)
                                (let ((b (%raw-load-u8 name-ptr k)))
                                  (sbi-buf-u8! w b)
                                  (if (not (= b 0))
                                      (cloop (+ k 1))))
                                (sbi-buf-u8! w 0)))
                          (sbi-buf-u8! w 0))
                      (loop (+ i 1)))))))
        (let ((fp (ucng-sha256-bytevector (sbi-writer->bytevector w))))
          (set-car! *ucng-abi-fingerprint-box* fp)
          fp))))

(define (ucng-features-canonical-str feats)
  (if (not (list? feats))
      ""
      (let loop ((fs feats) (acc ""))
        (if (null? fs)
            acc
            (let* ((f (car fs))
                   (s (if (symbol? f) (symbol->string f) "")))
              (loop (cdr fs)
                    (if (= (string-length acc) 0)
                        s
                        (string-append acc (string-append "," s)))))))))

(define (%ucng-source-key-from-raw-sha raw-sha feats)
  (let* ((fbytes (sbi-string->utf8-bytes (ucng-features-canonical-str feats)))
         (flen (bytevector-length fbytes))
         (buf (make-bytevector (+ 33 flen) 0)))
    (ucng-copy-bv-slice! buf 0 raw-sha 0 32)
    (bytevector-u8-set! buf 32 0)
    (ucng-copy-bv-slice! buf 33 fbytes 0 flen)
    (ucng-sha256-bytevector buf)))

(define (%ucng-features-with-tier feats tier)
  (cond
    ((eq? tier 'fast) (cons '%cng-tier-fast feats))
    ((eq? tier 'opt) (cons '%cng-tier-opt feats))
    (else feats)))

(define (ucng-compute-source-key-sha256 raw-bv feats)
  (%ucng-source-key-from-raw-sha (ucng-sha256-bytevector raw-bv) feats))

(define (ucng-compute-source-key-sha256-with-tier raw-bv feats tier)
  (%ucng-source-key-from-raw-sha (ucng-sha256-bytevector raw-bv)
                                 (%ucng-features-with-tier feats tier)))

(define (ucng-sha256-file-ro path max-bytes nofollow?)
  (let ((mp (ucng-mmap-file-ro-bounded path max-bytes nofollow?)))
    (if (not (eq? (car mp) 'ok))
        mp
        (let ((raw-ptr (cadr mp))
              (size (caddr mp)))
          (let ((sha (guard (ex (else
                                 (if (and (> size 0) raw-ptr)
                                     (sys-munmap raw-ptr size))
                                 (raise ex)))
                       (ucng-sha256-raw-ptr-range raw-ptr 0 size))))
            (if (and (> size 0) raw-ptr)
                (sys-munmap raw-ptr size))
            (cons 'ok sha))))))

(define (ucng-compute-source-key-sha256-file path feats)
  (let ((sres (ucng-sha256-file-ro path *ucng-max-source-bytes* #f)))
    (if (not (eq? (car sres) 'ok))
        sres
        (cons 'ok (%ucng-source-key-from-raw-sha (cdr sres) feats)))))

(define (ucng-compute-source-key-sha256-file-with-tier path feats tier)
  (let ((sres (ucng-sha256-file-ro path *ucng-max-source-bytes* #f)))
    (if (not (eq? (car sres) 'ok))
        sres
        (cons 'ok (%ucng-source-key-from-raw-sha (cdr sres)
                                                (%ucng-features-with-tier feats tier))))))

(define (ucng-compute-source-key-sha256-files-with-tier paths feats tier)
  (cond
    ((null? paths)
     (list 'err "empty source file list"))
    ((null? (cdr paths))
     (ucng-compute-source-key-sha256-file-with-tier (car paths) feats tier))
    (else
     (let loop ((ps paths) (rev-shas '()) (count 0))
       (if (null? ps)
           (let ((buf (make-bytevector (* count 32) 0)))
             (let copy ((ss (reverse rev-shas)) (off 0))
               (if (null? ss)
                   (cons 'ok (%ucng-source-key-from-raw-sha
                              (ucng-sha256-bytevector buf)
                              (%ucng-features-with-tier feats tier)))
                   (begin
                     (ucng-copy-bv-slice! buf off (car ss) 0 32)
                     (copy (cdr ss) (+ off 32))))))
           (let ((sres (ucng-sha256-file-ro (car ps) *ucng-max-source-bytes* #f)))
             (if (not (eq? (car sres) 'ok))
                 sres
                 (loop (cdr ps) (cons (cdr sres) rev-shas) (+ count 1)))))))))

(define (ucng-compute-cache-filename-hex source-sha256 abi-fp)
  (let ((buf (make-bytevector 64 0)))
    (ucng-copy-bv-slice! buf 0 source-sha256 0 32)
    (ucng-copy-bv-slice! buf 32 abi-fp 0 32)
    (sbi-bytes->hex (ucng-sha256-bytevector buf))))

;;; -----------------------------------------------------------------------
;;; 4. Bounded (include ...) Dependency Collector (CWE-22 / CWE-400)
;;; -----------------------------------------------------------------------

(define (%ucng-dep-seen? path deps)
  (let loop ((ds deps))
    (and (pair? ds)
         (or (string=? (caar ds) path)
             (loop (cdr ds))))))

(define (%ucng-import-set-base-name iset)
  (if (and (pair? iset)
           (memq (car iset) '(only except prefix rename))
           (pair? (cdr iset)))
      (%ucng-import-set-base-name (cadr iset))
      iset))

(define (%ucng-skip-baked-import? lib-name)
  (and (pair? lib-name)
       (or (and (eq? (car lib-name) 'srfi)
                (pair? (cdr lib-name))
                (null? (cddr lib-name))
                (memq (cadr lib-name) '(88 89)))
           (and (proteus-frozen-modules?)
                (or (and (eq? (car lib-name) 'scheme)
                         (pair? (cdr lib-name))
                         (null? (cddr lib-name))
                         (or (memq (cadr lib-name)
                                   '(base write read time file process-context cxr
                                     inexact complex char lazy case-lambda eval repl r5rs load
                                     box comparator hash-table set ilist ideque rbtree
                                     sort division fixnum bitwise generator list mapping
                                     stream ephem))
                             (and *proteus-large-static-embedded*
                                  (memq (cadr lib-name)
                                        '(charset json regex text flonum bytevector show vector)))))
                    (and (eq? (car lib-name) 'srfi)
                         (pair? (cdr lib-name))
                         (null? (cddr lib-name))
                         (or (memq (cadr lib-name)
                                   '(1 2 8 9 11 13 16 17 23 26 28 31 39 41 42
                                     43 45 48 60 69 95 111 113 116 117 124 125
                                     127 128 130 132 133 134 141 143 145 146 151
                                     152 158 171 173 175))
                             (and *proteus-large-static-embedded*
                                  (memq (cadr lib-name)
                                        '(14 18 19 27 64 106 115 135 144 159 160 170 180 194 207 214 252)))))
                    (and *proteus-workbench-static-embedded*
                         (eq? (car lib-name) 'proteus)
                         (pair? (cdr lib-name))
                         (eq? (cadr lib-name) 'workbench)))))))

(define (%ucng-dep-add-and-walk! resolved depth is-sld? deps-box cnt-box read-all-fn)
  (if (and (string? resolved)
           (sbi-safe-dep-path? resolved)
           (not (%ucng-dep-seen? resolved (car deps-box))))
      (begin
        (if (>= (car cnt-box) *ucng-max-deps*)
            (error "proteus-cng: too many dependencies for .ucng (CWE-400)"
                   (car cnt-box)))
        (let ((rd (ucng-read-file-bytes-bounded resolved *ucng-max-source-bytes* #f)))
          (if (eq? (car rd) 'ok)
              (let* ((fbytes (cdr rd))
                     (sha (ucng-sha256-bytevector fbytes))
                     (port (guard (ex (else #f)) (open-input-file resolved))))
                (set-car! deps-box (cons (cons resolved sha) (car deps-box)))
                (set-car! cnt-box (+ (car cnt-box) 1))
                (if port
                    (let ((sub-forms (guard (ex (else '()))
                                       (read-all-fn port)))
                          (prev-stack (car *include-path-stack*)))
                      (guard (ex2 (else #f)) (close-port port))
                      (set-car! *include-path-stack* (cons resolved prev-stack))
                      (guard (ex3 (else
                                   (set-car! *include-path-stack* prev-stack)
                                   (raise ex3)))
                        (if is-sld?
                            (%ucng-dep-walk-sld sub-forms (+ depth 1) deps-box cnt-box read-all-fn)
                            (%ucng-dep-walk sub-forms (+ depth 1) deps-box cnt-box read-all-fn)))
                      (set-car! *include-path-stack* prev-stack)))))))))

(define (%ucng-dep-walk-imports isets depth deps-box cnt-box read-all-fn)
  (let iloop ((is isets))
    (if (pair? is)
        (let ((lib-name (%ucng-import-set-base-name (car is))))
          (if (and (pair? lib-name)
                   (not (%ucng-skip-baked-import? lib-name)))
              (let ((sld-path (guard (ex (else #f))
                                (%eval-find-library-sld lib-name))))
                (if (string? sld-path)
                    (%ucng-dep-add-and-walk! sld-path depth #t deps-box cnt-box read-all-fn))))
          (iloop (cdr is))))))

(define (%ucng-dep-walk-sld fs depth deps-box cnt-box read-all-fn)
  (if (and (<= depth *ucng-max-include-depth*) (pair? fs))
      (let ((f (car fs)))
        (if (and (pair? f) (eq? (car f) 'define-library) (pair? (cdr f)))
            (%ucng-dep-walk-decls (cddr f) depth deps-box cnt-box read-all-fn)
            (%ucng-dep-walk (list f) depth deps-box cnt-box read-all-fn))
        (%ucng-dep-walk-sld (cdr fs) depth deps-box cnt-box read-all-fn))))

(define (%ucng-dep-walk-decls ds depth deps-box cnt-box read-all-fn)
  (if (and (<= depth *ucng-max-include-depth*) (pair? ds))
      (let ((d (car ds)))
        (cond
          ((and (pair? d) (eq? (car d) 'import))
           (%ucng-dep-walk-imports (cdr d) depth deps-box cnt-box read-all-fn))
          ((and (pair? d) (or (eq? (car d) 'include) (eq? (car d) 'include-ci)))
           (let inc-loop ((paths (cdr d)))
             (if (pair? paths)
                 (let ((p (car paths)))
                   (if (string? p)
                       (let ((resolved (guard (ex (else #f))
                                         (resolve-include-path p))))
                         (if (string? resolved)
                             (%ucng-dep-add-and-walk! resolved depth #f deps-box cnt-box read-all-fn))))
                   (inc-loop (cdr paths))))))
          ((and (pair? d) (eq? (car d) 'include-library-declarations))
           (let inc-d ((paths (cdr d)))
             (if (pair? paths)
                 (let ((p (car paths)))
                   (if (string? p)
                       (let ((resolved (guard (ex (else #f))
                                         (resolve-include-path p))))
                         (if (string? resolved)
                             (%ucng-dep-add-and-walk! resolved depth #t deps-box cnt-box read-all-fn))))
                   (inc-d (cdr paths))))))
          ((and (pair? d) (eq? (car d) 'cond-expand))
           (let ((matched (guard (ex (else '()))
                            (%eval-expand-cond-expand (cdr d)))))
             (%ucng-dep-walk-decls matched depth deps-box cnt-box read-all-fn)))
          ((and (pair? d) (eq? (car d) 'import-c))
           (error "POLYGLOT-001: import-c requires polyglot compiler driver (bin/proteus-cc)" d))
          ((and (pair? d) (eq? (car d) 'begin))
           (%ucng-dep-walk (cdr d) depth deps-box cnt-box read-all-fn)))
        (%ucng-dep-walk-decls (cdr ds) depth deps-box cnt-box read-all-fn))))

(define (%ucng-dep-walk fs depth deps-box cnt-box read-all-fn)
  (if (and (<= depth *ucng-max-include-depth*) (pair? fs))
      (let ((f (car fs)))
        (cond
          ((and (pair? f) (eq? (car f) 'begin))
           (%ucng-dep-walk (cdr f) depth deps-box cnt-box read-all-fn))
          ((and (pair? f) (eq? (car f) 'import))
           (%ucng-dep-walk-imports (cdr f) depth deps-box cnt-box read-all-fn))
          ((and (pair? f) (eq? (car f) 'define-library) (pair? (cdr f)))
           (%ucng-dep-walk-decls (cddr f) depth deps-box cnt-box read-all-fn))
          ((and (pair? f) (or (eq? (car f) 'include) (eq? (car f) 'include-ci)))
           (let inc-loop ((paths (cdr f)))
             (if (pair? paths)
                 (let ((p (car paths)))
                   (if (string? p)
                       (let ((resolved (guard (ex (else #f))
                                         (resolve-include-path p))))
                         (if (string? resolved)
                             (%ucng-dep-add-and-walk! resolved depth #f deps-box cnt-box read-all-fn))))
                   (inc-loop (cdr paths)))))))
        (%ucng-dep-walk (cdr fs) depth deps-box cnt-box read-all-fn))))

(define (ucng-collect-include-deps forms read-all-fn)
  (let ((deps-box (cons '() '()))
        (cnt-box (cons 0 '())))
    (%ucng-dep-walk forms 0 deps-box cnt-box read-all-fn)
    (reverse (car deps-box))))

;;; -----------------------------------------------------------------------
;;; 5. .ucng v1 Binary Encoder (Canonical Zeroed Relocation Slots / CWE-200)
;;; -----------------------------------------------------------------------

(define (%ucng-opt-off x)
  (if (and (integer? x) (>= x 0)) x *ucng-absent-off*))

(define (%ucng-decode-opt-off v)
  (if (= v *ucng-absent-off*) #f v))

(define (ucng-encode-slab asm-res source-sha256 deps flags)
  (let* ((text-bv (list-ref asm-res 0))
         (rodata-bv (list-ref asm-res 1))
         (data-bv (list-ref asm-res 2))
         (bss-len (list-ref asm-res 3))
         (entry-off (list-ref asm-res 4))
         (rx-len (list-ref asm-res 5))
         (rw-len (list-ref asm-res 6))
         (heap-limit-off (list-ref asm-res 7))
         (final-r12-off (list-ref asm-res 8))
         (gstart-off (list-ref asm-res 10))
         (gstop-off (list-ref asm-res 11))
         (reloc-info (list-ref asm-res 12))
         (ext-syms (vector-ref reloc-info 0))
         (local-relocs (vector-ref reloc-info 1))
         (ext-relocs (vector-ref reloc-info 2))
         (text-len (bytevector-length text-bv))
         (rodata-len (bytevector-length rodata-bv))
         (data-len (bytevector-length data-bv))
         (dep-cnt (length deps))
         (ext-sym-cnt (length ext-syms))
         (loc-cnt (length local-relocs))
         (ext-cnt (length ext-relocs)))
    (if (> dep-cnt *ucng-max-deps*)
        (error "ucng-encode-slab: dep count exceeds limit (CWE-400)" dep-cnt))
    (if (> ext-sym-cnt *ucng-max-ext-syms*)
        (error "ucng-encode-slab: external symbol count exceeds limit (CWE-400)" ext-sym-cnt))
    (if (> loc-cnt *ucng-max-local-relocs*)
        (error "ucng-encode-slab: local reloc count exceeds limit (CWE-400)" loc-cnt))
    (if (> ext-cnt *ucng-max-ext-relocs*)
        (error "ucng-encode-slab: external reloc count exceeds limit (CWE-400)" ext-cnt))
    (let* ((dep-entries
            (let loop ((ds deps) (acc '()) (sz 0))
              (if (null? ds)
                  (cons (reverse acc) sz)
                  (let* ((d (car ds))
                         (pb (sbi-string->utf8-bytes (car d)))
                         (plen (bytevector-length pb)))
                    (if (or (= plen 0) (> plen *ucng-max-dep-path-len*) (not (sbi-safe-dep-path? (car d))))
                        (error "ucng-encode-slab: invalid dependency path" (car d)))
                    (loop (cdr ds)
                          (cons (list pb plen (cdr d)) acc)
                          (+ sz (+ (+ 2 plen) 32)))))))
           (dep-list (car dep-entries))
           (dep-table-bytes (cdr dep-entries))
           (sym-entries
            (let loop ((ss ext-syms) (acc '()) (sz 0))
              (if (null? ss)
                  (cons (reverse acc) sz)
                  (let* ((sb (sbi-string->utf8-bytes (car ss)))
                         (slen (bytevector-length sb)))
                    (if (or (= slen 0) (> slen *ucng-max-sym-len*))
                        (error "ucng-encode-slab: invalid external symbol length" (car ss)))
                    (loop (cdr ss)
                          (cons (cons sb slen) acc)
                          (+ sz (+ 2 slen)))))))
           (sym-list (car sym-entries))
           (sym-table-bytes (cdr sym-entries))
           (loc-table-bytes (* loc-cnt 16))
           (ext-table-bytes (* ext-cnt 16))
           (sec-bytes (+ (+ text-len rodata-len) data-len))
           (payload-len (+ (+ (+ *ucng-meta-size* dep-table-bytes)
                              (+ sym-table-bytes loc-table-bytes))
                           (+ ext-table-bytes sec-bytes)))
           (total-len (+ *ucng-header-size* payload-len))
           (out-bv (make-bytevector total-len 0))
           (pos-box (cons *ucng-header-size* '())))
      ;; 1. Metadata block (60 bytes)
      (let ((p (car pos-box)))
        (ucng-write-u32-le! out-bv p text-len)
        (ucng-write-u32-le! out-bv (+ p 4) rodata-len)
        (ucng-write-u32-le! out-bv (+ p 8) data-len)
        (ucng-write-u32-le! out-bv (+ p 12) bss-len)
        (ucng-write-u32-le! out-bv (+ p 16) rx-len)
        (ucng-write-u32-le! out-bv (+ p 20) rw-len)
        (ucng-write-u32-le! out-bv (+ p 24) entry-off)
        (ucng-write-u32-le! out-bv (+ p 28) (%ucng-opt-off heap-limit-off))
        (ucng-write-u32-le! out-bv (+ p 32) (%ucng-opt-off final-r12-off))
        (ucng-write-u32-le! out-bv (+ p 36) (%ucng-opt-off gstart-off))
        (ucng-write-u32-le! out-bv (+ p 40) (%ucng-opt-off gstop-off))
        (ucng-write-u32-le! out-bv (+ p 44) dep-cnt)
        (ucng-write-u32-le! out-bv (+ p 48) ext-sym-cnt)
        (ucng-write-u32-le! out-bv (+ p 52) loc-cnt)
        (ucng-write-u32-le! out-bv (+ p 56) ext-cnt)
        (set-car! pos-box (+ p *ucng-meta-size*)))
      ;; 2. Dependency table
      (let dloop ((ds dep-list))
        (if (pair? ds)
            (let* ((de (car ds))
                   (pb (car de))
                   (plen (cadr de))
                   (sha (caddr de))
                   (p (car pos-box)))
              (ucng-write-u16-le! out-bv p plen)
              (ucng-copy-bv-slice! out-bv (+ p 2) pb 0 plen)
              (ucng-copy-bv-slice! out-bv (+ (+ p 2) plen) sha 0 32)
              (set-car! pos-box (+ (+ (+ p 2) plen) 32))
              (dloop (cdr ds)))))
      ;; 3. External symbol table
      (let sloop ((ss sym-list))
        (if (pair? ss)
            (let* ((se (car ss))
                   (sb (car se))
                   (slen (cdr se))
                   (p (car pos-box)))
              (ucng-write-u16-le! out-bv p slen)
              (ucng-copy-bv-slice! out-bv (+ p 2) sb 0 slen)
              (set-car! pos-box (+ (+ p 2) slen))
              (sloop (cdr ss)))))
      ;; 4. Local relocation table (16B each)
      (let lloop ((ls local-relocs))
        (if (pair? ls)
            (let* ((r (car ls))
                   (p (car pos-box)))
              (bytevector-u8-set! out-bv p (list-ref r 0))
              (bytevector-u8-set! out-bv (+ p 1) (list-ref r 1))
              (bytevector-u8-set! out-bv (+ p 2) (list-ref r 2))
              (bytevector-u8-set! out-bv (+ p 3) 0)
              (ucng-write-u32-le! out-bv (+ p 4) (list-ref r 3))
              (ucng-write-s64-le! out-bv (+ p 8) (list-ref r 4))
              (set-car! pos-box (+ p 16))
              (lloop (cdr ls)))))
      ;; 5. External relocation table (16B each)
      (let eloop ((es ext-relocs))
        (if (pair? es)
            (let* ((r (car es))
                   (p (car pos-box)))
              (bytevector-u8-set! out-bv p (list-ref r 0))
              (bytevector-u8-set! out-bv (+ p 1) (list-ref r 1))
              (bytevector-u8-set! out-bv (+ p 2) (list-ref r 2))
              (bytevector-u8-set! out-bv (+ p 3) 0)
              (ucng-write-u32-le! out-bv (+ p 4) (list-ref r 3))
              (ucng-write-u32-le! out-bv (+ p 8) (list-ref r 4))
              (ucng-write-s32-le! out-bv (+ p 12) (list-ref r 5))
              (set-car! pos-box (+ p 16))
              (eloop (cdr es)))))
      ;; 6. Copy raw sections and zero-canonicalize dynamic relocation slots (CWE-200)
      (let* ((text-base (car pos-box))
             (rodata-base (+ text-base text-len))
             (data-base (+ rodata-base rodata-len)))
        (ucng-copy-bv-slice! out-bv text-base text-bv 0 text-len)
        (ucng-copy-bv-slice! out-bv rodata-base rodata-bv 0 rodata-len)
        (ucng-copy-bv-slice! out-bv data-base data-bv 0 data-len)
        (let zloc ((ls local-relocs))
          (if (pair? ls)
              (let* ((r (car ls))
                     (rk (list-ref r 0))
                     (psec (list-ref r 1))
                     (poff (list-ref r 3))
                     (width (if (= rk 1) 8 4))
                     (sbase (cond ((= psec 0) text-base) ((= psec 2) data-base) (else rodata-base))))
                (ucng-zero-bv-range! out-bv (+ sbase poff) width)
                (zloc (cdr ls)))))
        (let zext ((es ext-relocs))
          (if (pair? es)
              (let* ((r (car es))
                     (rk (list-ref r 0))
                     (psec (list-ref r 1))
                     (poff (list-ref r 4))
                     (width (if (= rk 12) 8 4))
                     (sbase (cond ((= psec 0) text-base) ((= psec 2) data-base) (else rodata-base))))
                (ucng-zero-bv-range! out-bv (+ sbase poff) width)
                (zext (cdr es))))))
      ;; 7. Write 128-byte header with payload SHA-256
      (let ((payload-sha (ucng-sha256-bytevector-range out-bv *ucng-header-size* total-len))
            (abi-fp (ucng-host-abi-fingerprint)))
        (bytevector-u8-set! out-bv 0 *ucng-magic-0*)
        (bytevector-u8-set! out-bv 1 *ucng-magic-1*)
        (bytevector-u8-set! out-bv 2 *ucng-magic-2*)
        (bytevector-u8-set! out-bv 3 *ucng-magic-3*)
        (ucng-write-u32-le! out-bv 4 *ucng-format-version*)
        (ucng-write-u32-le! out-bv 8 *ucng-arch-x86-64*)
        (ucng-write-u32-le! out-bv 12 *ucng-abi-version*)
        (ucng-copy-bv-slice! out-bv 16 abi-fp 0 32)
        (if (bytevector? source-sha256)
            (ucng-copy-bv-slice! out-bv 48 source-sha256 0 32))
        (ucng-copy-bv-slice! out-bv 80 payload-sha 0 32)
        (ucng-write-u64-le! out-bv 112 payload-len)
        (ucng-write-u64-le! out-bv 120 flags)
        out-bv))))

;;; -----------------------------------------------------------------------
;;; 6. Fail-Closed .ucng Verifier & In-Slab Relocator
;;; -----------------------------------------------------------------------

(define (%ucng-slice-match? bv off expected-bv len)
  (let loop ((i 0))
    (cond
      ((>= i len) #t)
      ((= (bytevector-u8-ref bv (+ off i)) (bytevector-u8-ref expected-bv i))
       (loop (+ i 1)))
      (else #f))))

(define (%ucng-valid-aligned-opt-off? off min-bound max-bound)
  (or (= off *ucng-absent-off*)
      (and (>= off min-bound)
           (<= (+ off 8) max-bound)
           (= (modulo off 8) 0))))

(define (%ucng-resolve-host-sym ext-map sym-str)
  (if (not ext-map)
      #f
      (if (procedure? ext-map)
          (ext-map sym-str)
          (symbol-map-get ext-map sym-str))))

(define (%ucng-decode-accel-err code)
  (cond
    ((= code -1)  (cons 'error "non-zero reserved byte in local reloc"))
    ((= code -2)  (cons 'error "unknown local reloc kind (CWE-502)"))
    ((= code -3)  (cons 'error "invalid patch_sec in local reloc"))
    ((= code -4)  (cons 'error "weak rel32/rip_disp32 outside text"))
    ((= code -5)  (cons 'error "invalid target_sec in local reloc"))
    ((= code -6)  (cons 'error "out-of-bounds local reloc offset (CWE-787)"))
    ((= code -7)  (cons 'error "non-zero reserved byte in external reloc"))
    ((= code -8)  (cons 'error "unknown external reloc kind (CWE-502)"))
    ((= code -9)  (cons 'error "invalid patch_sec in external reloc"))
    ((= code -10) (cons 'error "external rel32/rip_disp32 outside text"))
    ((= code -11) (cons 'error "external reloc symbol index OOB (CWE-787)"))
    ((= code -12) (cons 'error "out-of-bounds external reloc offset (CWE-787)"))
    ((= code -22) (cons 'error "local abs32 relocation overflow"))
    ((= code -23) (cons 'error "local abs32s relocation overflow"))
    ((= code -24) (cons 'error "weak rel32 relocation overflow"))
    ((= code -25) (cons 'error "weak rip_disp32 relocation overflow"))
    ((= code -30) (cons 'error "external rel32 relocation overflow"))
    ((= code -31) (cons 'error "external rip_disp32 relocation overflow"))
    ((= code -33) (cons 'error "external abs32 relocation overflow"))
    ((= code -34) (cons 'error "external abs32s relocation overflow"))
    (else (cons 'error (list "ucng accel relocation error" code)))))

(define (%ucng-call-reloc-accel-raw! entry op slab-addr rodata-off rx-len bss-off text-len rodata-len data-len loc-ptr loc-cnt ext-ptr ext-cnt ext-addrs-bv ext-sym-cnt)
  (let ((args-bv (make-bytevector 112 0)))
    (ucng-write-u64-le! args-bv 0 op)
    (ucng-write-u64-le! args-bv 8 slab-addr)
    (ucng-write-u64-le! args-bv 16 rodata-off)
    (ucng-write-u64-le! args-bv 24 rx-len)
    (ucng-write-u64-le! args-bv 32 bss-off)
    (ucng-write-u64-le! args-bv 40 text-len)
    (ucng-write-u64-le! args-bv 48 rodata-len)
    (ucng-write-u64-le! args-bv 56 data-len)
    (ucng-write-u64-le! args-bv 72 loc-cnt)
    (ucng-write-u64-le! args-bv 88 ext-cnt)
    (ucng-write-u64-le! args-bv 104 ext-sym-cnt)
    ;; GC-safe: compute raw pointers right before synchronous leaf call
    (let ((args-ptr (%ptr-add (%ptr-untag args-bv) 8)))
      (%raw-store! args-ptr 64 loc-ptr)
      (%raw-store! args-ptr 80 ext-ptr)
      (%raw-store! args-ptr 96 (if ext-addrs-bv (%ptr-add (%ptr-untag ext-addrs-bv) 8) 0))
      (let ((ret (%jit-call-raw1 entry args-ptr)))
        (if (= ret 0)
            (cons 'ok #t)
            (%ucng-decode-accel-err ret))))))

(define (%ucng-prevalidate-relocs-raw raw-ptr loc-base loc-cnt ext-base ext-cnt ext-sym-cnt text-len rodata-len data-len)
  (let ((entry (%ucng-ensure-accel-entry!)))
    (if entry
        (%ucng-call-reloc-accel-raw! entry 2 0 0 0 0 text-len rodata-len data-len
                                     (%ptr-add raw-ptr loc-base) loc-cnt
                                     (%ptr-add raw-ptr ext-base) ext-cnt #f ext-sym-cnt)
        (let ((sec-len-fn (lambda (s)
                            (cond
                              ((= s 0) text-len)
                              ((= s 1) rodata-len)
                              ((= s 2) data-len)
                              (else -1)))))
          (let lloop ((i 0) (p loc-base))
            (if (< i loc-cnt)
                (let* ((rk (%raw-load-u8 raw-ptr p))
                       (psec (%raw-load-u8 raw-ptr (+ p 1)))
                       (tsec (%raw-load-u8 raw-ptr (+ p 2)))
                       (resv (%raw-load-u8 raw-ptr (+ p 3)))
                       (poff (ucng-raw-u32-le raw-ptr (+ p 4)))
                       (slen (sec-len-fn psec)))
                  (cond
                    ((not (= resv 0))
                     (cons 'error (list "non-zero reserved byte in local reloc" i resv)))
                    ((or (< rk 1) (> rk 5))
                     (cons 'error (list "unknown local reloc kind (CWE-502)" i rk)))
                    ((< slen 0)
                     (cons 'error (list "invalid patch_sec in local reloc" i psec)))
                    ((and (or (= rk 4) (= rk 5)) (not (= psec 0)))
                     (cons 'error (list "weak rel32/rip_disp32 outside text" i psec)))
                    ((and (<= rk 3) (> tsec 3))
                     (cons 'error (list "invalid target_sec in local reloc" i tsec)))
                    ((let ((width (if (= rk 1) 8 4)))
                       (> (+ poff width) slen))
                     (cons 'error (list "out-of-bounds local reloc offset (CWE-787)" i poff slen)))
                    (else (lloop (+ i 1) (+ p 16)))))
                (let eloop ((i 0) (p ext-base))
                  (if (< i ext-cnt)
                      (let* ((rk (%raw-load-u8 raw-ptr p))
                             (psec (%raw-load-u8 raw-ptr (+ p 1)))
                             (resv (%raw-load-u8 raw-ptr (+ p 3)))
                             (sidx (ucng-raw-u32-le raw-ptr (+ p 4)))
                             (poff (ucng-raw-u32-le raw-ptr (+ p 8)))
                             (slen (sec-len-fn psec)))
                        (cond
                          ((not (= resv 0))
                           (cons 'error (list "non-zero reserved byte in external reloc" i resv)))
                          ((or (< rk 10) (> rk 14))
                           (cons 'error (list "unknown external reloc kind (CWE-502)" i rk)))
                          ((< slen 0)
                           (cons 'error (list "invalid patch_sec in external reloc" i psec)))
                          ((and (or (= rk 10) (= rk 11)) (not (= psec 0)))
                           (cons 'error (list "external rel32/rip_disp32 outside text" i psec)))
                          ((>= sidx ext-sym-cnt)
                           (cons 'error (list "external reloc symbol index OOB (CWE-787)" i sidx ext-sym-cnt)))
                          ((let ((width (if (= rk 12) 8 4)))
                             (> (+ poff width) slen))
                           (cons 'error (list "out-of-bounds external reloc offset (CWE-787)" i poff slen)))
                          (else (eloop (+ i 1) (+ p 16)))))
                      (cons 'ok #t)))))))))

(define (%ucng-apply-slab-relocs-raw! slab-ptr slab-addr rodata-off rx-len bss-off raw-ptr loc-base loc-cnt ext-base ext-cnt ext-addrs-bv)
  (let ((entry (%ucng-ensure-accel-entry!)))
    (if entry
        (%ucng-call-reloc-accel-raw! entry 3 slab-addr rodata-off rx-len bss-off 0 0 0
                                     (%ptr-add raw-ptr loc-base) loc-cnt
                                     (%ptr-add raw-ptr ext-base) ext-cnt ext-addrs-bv 0)
        (let* ((vaddr-text slab-addr)
               (vaddr-rodata (+ slab-addr rodata-off))
               (vaddr-data (+ slab-addr rx-len))
               (vaddr-bss (+ (+ slab-addr rx-len) bss-off))
               (patch-base-off (lambda (s)
                                 (cond ((= s 0) 0) ((= s 2) rx-len) (else rodata-off))))
               (sec-vaddr (lambda (s)
                            (cond
                              ((= s 0) vaddr-text)
                              ((= s 1) vaddr-rodata)
                              ((= s 2) vaddr-data)
                              (else vaddr-bss)))))
          (let lloop ((i 0) (p loc-base))
            (if (< i loc-cnt)
                (let* ((rk (%raw-load-u8 raw-ptr p))
                       (psec (%raw-load-u8 raw-ptr (+ p 1)))
                       (tsec (%raw-load-u8 raw-ptr (+ p 2)))
                       (poff (ucng-raw-u32-le raw-ptr (+ p 4)))
                       (val (ucng-raw-s64-le raw-ptr (+ p 8)))
                       (dst-off (+ (patch-base-off psec) poff)))
                  (cond
                    ((= rk 1)
                     (ucng-raw-store-u64-le! slab-ptr dst-off (+ (sec-vaddr tsec) val))
                     (lloop (+ i 1) (+ p 16)))
                    ((= rk 2)
                     (let ((tv (+ (sec-vaddr tsec) val)))
                       (if (or (< tv 0) (> tv 4294967295))
                           (cons 'error (list "local abs32 relocation overflow" i tv))
                           (begin
                             (ucng-raw-store-u32-le! slab-ptr dst-off tv)
                             (lloop (+ i 1) (+ p 16))))))
                    ((= rk 3)
                     (let ((tv (+ (sec-vaddr tsec) val)))
                       (if (or (< tv -2147483648) (> tv 2147483647))
                           (cons 'error (list "local abs32s relocation overflow" i tv))
                           (begin
                             (ucng-raw-store-u32-le! slab-ptr dst-off tv)
                             (lloop (+ i 1) (+ p 16))))))
                    ((= rk 4)
                     (let* ((next-ip (+ (+ vaddr-text poff) 4))
                            (diff (- val next-ip)))
                       (if (or (< diff -2147483648) (> diff 2147483647))
                           (cons 'error (list "weak rel32 relocation overflow" i diff))
                           (begin
                             (ucng-raw-store-u32-le! slab-ptr dst-off diff)
                             (lloop (+ i 1) (+ p 16))))))
                    (else ;; rk == 5
                     (let* ((next-ip (+ (+ (+ vaddr-text poff) 4) val))
                            (diff (- 0 next-ip)))
                       (if (or (< diff -2147483648) (> diff 2147483647))
                           (cons 'error (list "weak rip_disp32 relocation overflow" i diff))
                           (begin
                             (ucng-raw-store-u32-le! slab-ptr dst-off diff)
                             (lloop (+ i 1) (+ p 16))))))))
                (let eloop ((i 0) (p ext-base))
                  (if (< i ext-cnt)
                      (let* ((rk (%raw-load-u8 raw-ptr p))
                             (psec (%raw-load-u8 raw-ptr (+ p 1)))
                             (adj (%raw-load-u8 raw-ptr (+ p 2)))
                             (sidx (ucng-raw-u32-le raw-ptr (+ p 4)))
                             (poff (ucng-raw-u32-le raw-ptr (+ p 8)))
                             (addend (ucng-raw-s32-le raw-ptr (+ p 12)))
                             (sym-addr (ucng-read-u64-le ext-addrs-bv (* sidx 8)))
                             (target-vaddr (+ sym-addr addend))
                             (dst-off (+ (patch-base-off psec) poff)))
                        (cond
                          ((= rk 10)
                           (let* ((next-ip (+ (+ vaddr-text poff) 4))
                                  (diff (- target-vaddr next-ip)))
                             (if (or (< diff -2147483648) (> diff 2147483647))
                                 (cons 'error (list "external rel32 relocation overflow" i diff))
                                 (begin
                                   (ucng-raw-store-u32-le! slab-ptr dst-off diff)
                                   (eloop (+ i 1) (+ p 16))))))
                          ((= rk 11)
                           (let* ((next-ip (+ (+ (+ vaddr-text poff) 4) adj))
                                  (diff (- target-vaddr next-ip)))
                             (if (or (< diff -2147483648) (> diff 2147483647))
                                 (cons 'error (list "external rip_disp32 relocation overflow" i diff))
                                 (begin
                                   (ucng-raw-store-u32-le! slab-ptr dst-off diff)
                                   (eloop (+ i 1) (+ p 16))))))
                          ((= rk 12)
                           (ucng-raw-store-u64-le! slab-ptr dst-off target-vaddr)
                           (eloop (+ i 1) (+ p 16)))
                          ((= rk 13)
                           (if (or (< target-vaddr 0) (> target-vaddr 4294967295))
                               (cons 'error (list "external abs32 relocation overflow" i target-vaddr))
                               (begin
                                 (ucng-raw-store-u32-le! slab-ptr dst-off target-vaddr)
                                 (eloop (+ i 1) (+ p 16)))))
                          (else ;; rk == 14
                           (if (or (< target-vaddr -2147483648) (> target-vaddr 2147483647))
                               (cons 'error (list "external abs32s relocation overflow" i target-vaddr))
                               (begin
                                 (ucng-raw-store-u32-le! slab-ptr dst-off target-vaddr)
                                 (eloop (+ i 1) (+ p 16)))))))
                      (cons 'ok #t)))))))))

(define (%ucng-load-and-verify-mapped! raw-ptr total-file-len path expected-source-sha256 auto-cache?)
  (cond
    ((< total-file-len (+ *ucng-header-size* *ucng-meta-size*))
     (list 'error 'ucng-truncated total-file-len))
    ((not (and (= (%raw-load-u8 raw-ptr 0) *ucng-magic-0*)
               (= (%raw-load-u8 raw-ptr 1) *ucng-magic-1*)
               (= (%raw-load-u8 raw-ptr 2) *ucng-magic-2*)
               (= (%raw-load-u8 raw-ptr 3) *ucng-magic-3*)))
     (list 'error 'ucng-magic path))
    ((not (= (ucng-raw-u32-le raw-ptr 4) *ucng-format-version*))
     (list 'error 'ucng-version (ucng-raw-u32-le raw-ptr 4)))
    ((not (= (ucng-raw-u32-le raw-ptr 8) *ucng-arch-x86-64*))
     (list 'error 'ucng-arch (ucng-raw-u32-le raw-ptr 8)))
    ((not (= (ucng-raw-u32-le raw-ptr 12) *ucng-abi-version*))
     (list 'error 'ucng-abi-version (ucng-raw-u32-le raw-ptr 12)))
    (else
     (let* ((payload-len (ucng-raw-u64-le raw-ptr 112))
            (flags (ucng-raw-u64-le raw-ptr 120)))
       (cond
         ((not (= (+ *ucng-header-size* payload-len) total-file-len))
          (list 'error 'ucng-length-mismatch (list payload-len total-file-len)))
         ((not (= (bitwise-and flags -8) 0))
          (list 'error 'ucng-invalid-flags flags))
         (else
          ;; Verify payload SHA-256 directly on mapped file BEFORE parsing/mapping (CWE-502/CWE-345)
          (let* ((actual-sha (ucng-sha256-raw-ptr-range raw-ptr *ucng-header-size* total-file-len))
                 (abi-fp (ucng-host-abi-fingerprint)))
            (if (not (%ucng-raw-slice-match? raw-ptr 80 actual-sha 32))
                (list 'error 'ucng-sha256-mismatch path)
                (if (not (%ucng-raw-slice-match? raw-ptr 16 abi-fp 32))
                    (if auto-cache?
                        (list 'stale 'abi-mismatch path)
                        (list 'error 'ucng-abi-fingerprint-mismatch path))
                    (if (and (bytevector? expected-source-sha256)
                             (not (%ucng-raw-slice-match? raw-ptr 48 expected-source-sha256 32)))
                        (if auto-cache?
                            (list 'stale 'source-mismatch path)
                            (list 'error 'ucng-source-sha256-mismatch path))
                        (let* ((m *ucng-header-size*)
                               (text-len (ucng-raw-u32-le raw-ptr m))
                               (rodata-len (ucng-raw-u32-le raw-ptr (+ m 4)))
                               (data-len (ucng-raw-u32-le raw-ptr (+ m 8)))
                               (bss-len (ucng-raw-u32-le raw-ptr (+ m 12)))
                               (hdr-rx-len (ucng-raw-u32-le raw-ptr (+ m 16)))
                               (hdr-rw-len (ucng-raw-u32-le raw-ptr (+ m 20)))
                               (entry-off (ucng-raw-u32-le raw-ptr (+ m 24)))
                               (raw-hlim (ucng-raw-u32-le raw-ptr (+ m 28)))
                               (raw-fr12 (ucng-raw-u32-le raw-ptr (+ m 32)))
                               (raw-gstart (ucng-raw-u32-le raw-ptr (+ m 36)))
                               (raw-gstop (ucng-raw-u32-le raw-ptr (+ m 40)))
                               (dep-cnt (ucng-raw-u32-le raw-ptr (+ m 44)))
                               (ext-sym-cnt (ucng-raw-u32-le raw-ptr (+ m 48)))
                               (loc-cnt (ucng-raw-u32-le raw-ptr (+ m 52)))
                               (ext-cnt (ucng-raw-u32-le raw-ptr (+ m 56)))
                               (rodata-off (asm-align-16 text-len))
                               (bss-off (asm-align-16 data-len))
                               (rx-len (asm-align-4096 (+ rodata-off rodata-len)))
                               (rw-len (asm-align-4096 (+ bss-off bss-len)))
                               (total-slab-len (+ rx-len rw-len)))
                          (cond
                            ((or (<= text-len 0)
                                 (not (= rx-len hdr-rx-len))
                                 (not (= rw-len hdr-rw-len))
                                 (> rx-len (cng-max-code-bytes))
                                 (<= total-slab-len 0)
                                 (> total-slab-len (cng-max-slab-bytes)))
                             (list 'error 'ucng-code-limit (list text-len rx-len rw-len total-slab-len)))
                            ((>= entry-off text-len)
                             (list 'error 'ucng-invalid-entry-off (list entry-off text-len)))
                            ((or (not (%ucng-valid-aligned-opt-off? raw-hlim rx-len total-slab-len))
                                 (not (%ucng-valid-aligned-opt-off? raw-fr12 rx-len total-slab-len))
                                 (not (or (and (= raw-gstart *ucng-absent-off*) (= raw-gstop *ucng-absent-off*))
                                          (and (not (= raw-gstart *ucng-absent-off*))
                                               (not (= raw-gstop *ucng-absent-off*))
                                               (>= raw-gstart rx-len)
                                               (<= raw-gstart raw-gstop)
                                               (<= raw-gstop total-slab-len)
                                               (= (modulo raw-gstart 8) 0)
                                               (= (modulo raw-gstop 8) 0)))))
                             (list 'error 'ucng-invalid-slab-offsets
                                   (list raw-hlim raw-fr12 raw-gstart raw-gstop total-slab-len)))
                            ((or (> dep-cnt *ucng-max-deps*)
                                 (> ext-sym-cnt *ucng-max-ext-syms*)
                                 (> loc-cnt *ucng-max-local-relocs*)
                                 (> ext-cnt *ucng-max-ext-relocs*))
                             (list 'error 'ucng-table-limit (list dep-cnt ext-sym-cnt loc-cnt ext-cnt)))
                            (else
                             (let ((cur-pos (+ *ucng-header-size* *ucng-meta-size*)))
                               ;; Parse and validate dependencies
                               (let dloop ((i 0) (p cur-pos) (stale-dep #f))
                                 (if (< i dep-cnt)
                                     (if (> (+ p 2) total-file-len)
                                         (list 'error 'ucng-truncated-dep i)
                                         (let ((plen (ucng-raw-u16-le raw-ptr p)))
                                           (if (or (= plen 0)
                                                   (> plen *ucng-max-dep-path-len*)
                                                   (> (+ (+ p 2) (+ plen 32)) total-file-len))
                                               (list 'error 'ucng-corrupt-dep-len plen)
                                               (let ((dpath (ucng-raw-utf8->string raw-ptr (+ p 2) plen)))
                                                 (if (not (sbi-safe-dep-path? dpath))
                                                     (list 'error 'ucng-unsafe-dep-path dpath)
                                                     (let ((sha-off (+ (+ p 2) plen))
                                                           (next-p (+ (+ p 2) (+ plen 32))))
                                                       (if stale-dep
                                                           (dloop (+ i 1) next-p stale-dep)
                                                           (let* ((drd (ucng-sha256-file-ro dpath *ucng-max-source-bytes* #f))
                                                                  (match? (and (eq? (car drd) 'ok)
                                                                               (%ucng-raw-slice-match? raw-ptr sha-off (cdr drd) 32))))
                                                             (dloop (+ i 1) next-p (if match? #f dpath))))))))))
                                     (if stale-dep
                                         (if auto-cache?
                                             (list 'stale 'include-stale stale-dep)
                                             (list 'error 'ucng-include-stale stale-dep))
                                         ;; Parse and resolve external host symbols
                                         (let ((ext-map (car *cng-host-export-map*))
                                               (ext-addrs-bv (make-bytevector (* ext-sym-cnt 8) 0)))
                                           (let sloop ((i 0) (sp p))
                                             (if (< i ext-sym-cnt)
                                                 (if (> (+ sp 2) total-file-len)
                                                     (list 'error 'ucng-truncated-sym i)
                                                     (let ((slen (ucng-raw-u16-le raw-ptr sp)))
                                                       (if (or (= slen 0)
                                                               (> slen *ucng-max-sym-len*)
                                                               (> (+ (+ sp 2) slen) total-file-len))
                                                           (list 'error 'ucng-corrupt-sym-len slen)
                                                           (let* ((sname (ucng-raw-utf8->string raw-ptr (+ sp 2) slen))
                                                                  (entry (%ucng-resolve-host-sym ext-map sname)))
                                                             (if (not (and (pair? entry) (integer? (cdr entry))))
                                                                 (list 'error 'ucng-unresolved-extern sname)
                                                                 (begin
                                                                   (ucng-write-u64-le! ext-addrs-bv (* i 8) (cdr entry))
                                                                   (sloop (+ i 1) (+ (+ sp 2) slen))))))))
                                                 (let* ((loc-base sp)
                                                        (ext-base (+ loc-base (* loc-cnt 16)))
                                                        (sec-base (+ ext-base (* ext-cnt 16)))
                                                        (text-base sec-base)
                                                        (rodata-base (+ text-base text-len))
                                                        (data-base (+ rodata-base rodata-len))
                                                        (end-pos (+ data-base data-len)))
                                                   (if (not (= end-pos total-file-len))
                                                       (list 'error 'ucng-section-bounds (list end-pos total-file-len))
                                                       (let ((pre (%ucng-prevalidate-relocs-raw
                                                                   raw-ptr loc-base loc-cnt ext-base ext-cnt
                                                                   ext-sym-cnt text-len rodata-len data-len)))
                                                         (if (not (eq? (car pre) 'ok))
                                                             pre
                                                             (let* ((slab-ptr (sys-mmap-32bit total-slab-len))
                                                                    (slab-addr (%to-fixnum slab-ptr)))
                                                               (if (<= slab-addr 0)
                                                                   (list 'error 'ucng-mmap-error slab-addr)
                                                                   (let ((map-res
                                                                          (guard (ex (else
                                                                                      (sys-munmap slab-ptr total-slab-len)
                                                                                      (list 'error 'ucng-map-exception ex)))
                                                                            (%ucng-copy-raw-to-slab-fast! slab-ptr 0 raw-ptr text-base text-len)
                                                                            (%ucng-copy-raw-to-slab-fast! slab-ptr rodata-off raw-ptr rodata-base rodata-len)
                                                                            (%ucng-copy-raw-to-slab-fast! slab-ptr rx-len raw-ptr data-base data-len)
                                                                            (let ((rres (%ucng-apply-slab-relocs-raw!
                                                                                         slab-ptr slab-addr rodata-off rx-len bss-off
                                                                                         raw-ptr loc-base loc-cnt ext-base ext-cnt ext-addrs-bv)))
                                                                              (if (not (eq? (car rres) 'ok))
                                                                                  (begin
                                                                                    (sys-munmap slab-ptr total-slab-len)
                                                                                    rres)
                                                                                  (let ((mret (sys-mprotect slab-ptr rx-len 5)))
                                                                                    (if (not (= mret 0))
                                                                                        (begin
                                                                                          (sys-munmap slab-ptr total-slab-len)
                                                                                          (list 'error 'ucng-mprotect-error mret))
                                                                                        (list 'ok
                                                                                              (list '%cng-native-compiled
                                                                                                    slab-ptr
                                                                                                    total-slab-len
                                                                                                    entry-off
                                                                                                    text-len
                                                                                                    (%ucng-decode-opt-off raw-hlim)
                                                                                                    (%ucng-decode-opt-off raw-fr12)
                                                                                                    (%ucng-decode-opt-off raw-gstart)
                                                                                                    (%ucng-decode-opt-off raw-gstop))
                                                                                              (list flags text-len total-slab-len)))))))))
                                                                     map-res)))))))))))))))))))))))))))

(define (ucng-load-and-verify! path expected-source-sha256 auto-cache?)
  (let ((mp (ucng-mmap-file-ro-bounded path (ucng-max-file-bytes) #t)))
    (if (not (eq? (car mp) 'ok))
        (if (eq? (car mp) 'not-found)
            (list 'not-found path)
            (list 'error 'ucng-io (cdr mp)))
        (let ((raw-ptr (cadr mp))
              (total-file-len (caddr mp)))
          (let ((res (guard (ex (else
                                 (if (and (> total-file-len 0) raw-ptr)
                                     (sys-munmap raw-ptr total-file-len))
                                 (raise ex)))
                       (%ucng-load-and-verify-mapped!
                        raw-ptr total-file-len path expected-source-sha256 auto-cache?))))
            (if (and (> total-file-len 0) raw-ptr)
                (sys-munmap raw-ptr total-file-len))
            res)))))

;;; -----------------------------------------------------------------------
;;; Split-Module Export Table Sidecar (.ucng.exp) (Issue #1440)
;;; Format: plain UTF-8 lines "<sym-name>\t<decimal-rel-offset>\n"
;;; Security: strict CWE-400 entry/length bounds, no S-expr eval (CWE-502).
;;; -----------------------------------------------------------------------

(define (%ucng-exp-sym-prefix? s)
  (and (string? s)
       (let ((len (string-length s)))
         (or (and (>= len 11) (string=? (substring s 0 11) "proteus_fn_"))
             (and (>= len 13) (string=? (substring s 0 13) "proteus_gvar_"))))))

(define (ucng-write-exports-sidecar! cache-file exports-alist)
  (let* ((exp-path (string-append cache-file ".exp"))
         (count (length exports-alist)))
    (if (> count *ucng-max-ext-syms*)
        (cons 'error 'ucng-exp-too-many)
        (let loop ((xs exports-alist) (parts '()))
          (if (null? xs)
              (let ((text (apply string-append (reverse parts))))
                (ucng-write-file-atomic! exp-path (string->utf8 text)))
              (let* ((p (car xs))
                     (name (car p))
                     (off (cdr p)))
                (if (and (%ucng-exp-sym-prefix? name)
                         (<= (string-length name) *ucng-max-sym-len*)
                         (integer? off) (exact? off) (>= off 0))
                    (loop (cdr xs)
                          (cons "\n"
                                (cons (number->string off)
                                      (cons "\t"
                                            (cons name parts)))))
                    (cons 'error 'ucng-exp-invalid-entry))))))))

(define (ucng-read-exports-sidecar cache-file total-len)
  (let* ((exp-path (string-append cache-file ".exp"))
         (max-bytes (+ (* *ucng-max-ext-syms* (+ *ucng-max-sym-len* 24)) 16))
         (rd (ucng-read-file-bytes-bounded exp-path max-bytes #t)))
    (if (not (eq? (car rd) 'ok))
        rd
        (let* ((text (utf8->string (cdr rd)))
               (n (string-length text)))
          (let line-loop ((pos 0) (acc '()) (cnt 0))
            (cond
              ((>= pos n) (cons 'ok (reverse acc)))
              ((>= cnt *ucng-max-ext-syms*) (cons 'error 'ucng-exp-too-many))
              (else
               (let ((nl (let find-nl ((i pos))
                           (if (or (>= i n) (char=? (string-ref text i) #\newline))
                               i
                               (find-nl (+ i 1))))))
                 (if (= nl pos)
                     (line-loop (+ nl 1) acc cnt)
                     (let ((tab (let find-tab ((i pos))
                                  (cond
                                    ((>= i nl) #f)
                                    ((char=? (string-ref text i) #\tab) i)
                                    (else (find-tab (+ i 1)))))))
                       (if (not tab)
                           (cons 'error 'ucng-exp-corrupt-line)
                           (let* ((name (substring text pos tab))
                                  (off-s (substring text (+ tab 1) nl))
                                  (off (string->number off-s)))
                             (if (and (%ucng-exp-sym-prefix? name)
                                      (<= (string-length name) *ucng-max-sym-len*)
                                      (integer? off) (exact? off)
                                      (>= off 0) (< off total-len))
                                 (line-loop (+ nl 1) (cons (cons name off) acc) (+ cnt 1))
                                 (cons 'error 'ucng-exp-corrupt-entry))))))))))))))

;;; -----------------------------------------------------------------------
;;; Quoted Symbol Literal Sidecar (.ucng.sym) (Issue #1441)
;;; Format: length-prefixed UTF-8 lines "<char-len>\t<raw-name>\n"
;;; Security: zero S-expr read/eval (CWE-502), O_NOFOLLOW (CWE-59),
;;;           strict CWE-400 count & length bounds, Fail-Closed on corrupt.
;;; -----------------------------------------------------------------------

(define (ucng-collect-form-symbols forms)
  (let ((seen (make-symbol-map 512))
        (acc-box (cons '() '()))
        (cnt-box (cons 0 '())))
    (letrec ((visit
              (lambda (x)
                (cond
                  ((>= (car cnt-box) *ucng-max-ext-syms*) #f)
                  ((symbol? x)
                   (let* ((s (symbol->string x))
                          (slen (string-length s)))
                     (if (and (>= slen 1)
                              (<= slen *ucng-max-sym-len*)
                              (not (symbol-map-contains? seen s)))
                         (begin
                           (symbol-map-set! seen s #t)
                           (set-car! acc-box (cons s (car acc-box)))
                           (set-car! cnt-box (+ (car cnt-box) 1))))))
                  ((pair? x)
                   (visit (car x))
                   (visit (cdr x)))
                  ((vector? x)
                   (let ((n (vector-length x)))
                     (let vloop ((i 0))
                       (if (and (< i n) (< (car cnt-box) *ucng-max-ext-syms*))
                           (begin
                             (visit (vector-ref x i))
                             (vloop (+ i 1)))))))))))
      (visit forms)
      (reverse (car acc-box)))))

(define (ucng-write-symbols-sidecar! cache-file forms)
  (let* ((sym-path (string-append cache-file ".sym"))
         (syms (ucng-collect-form-symbols forms)))
    (if (null? syms)
        (cons 'ok 0)
        (let loop ((xs syms) (parts '()))
          (if (null? xs)
              (let ((text (apply string-append (reverse parts))))
                (ucng-write-file-atomic! sym-path (string->utf8 text)))
              (let* ((name (car xs))
                     (nlen (string-length name)))
                (if (and (>= nlen 1) (<= nlen *ucng-max-sym-len*))
                    (loop (cdr xs)
                          (cons "\n"
                                (cons name
                                      (cons "\t"
                                            (cons (number->string nlen) parts)))))
                    (cons 'error 'ucng-sym-invalid-len))))))))

(define (ucng-reintern-symbols-sidecar! cache-file)
  (let ((sym-path (string-append cache-file ".sym")))
    (if (not (file-exists? sym-path))
        (cons 'ok 0)
        (let* ((max-bytes (+ (* *ucng-max-ext-syms* (+ *ucng-max-sym-len* 16)) 16))
               (rd (ucng-read-file-bytes-bounded sym-path max-bytes #t)))
          (if (not (eq? (car rd) 'ok))
              rd
              (let* ((text (utf8->string (cdr rd)))
                     (n (string-length text)))
                (let loop ((pos 0) (cnt 0))
                  (cond
                    ((>= pos n) (cons 'ok cnt))
                    ((>= cnt *ucng-max-ext-syms*) (cons 'error 'ucng-sym-too-many))
                    (else
                     (let ((tab (let find-tab ((i pos))
                                  (cond
                                    ((>= i n) #f)
                                    ((char=? (string-ref text i) #\tab) i)
                                    (else (find-tab (+ i 1)))))))
                       (if (not tab)
                           (cons 'error 'ucng-sym-corrupt-header)
                           (let* ((len-s (substring text pos tab))
                                  (slen (string->number len-s))
                                  (name-start (+ tab 1)))
                             (if (and (integer? slen) (exact? slen)
                                      (>= slen 1) (<= slen *ucng-max-sym-len*)
                                      (< (+ name-start slen) n)
                                      (char=? (string-ref text (+ name-start slen)) #\newline))
                                 (begin
                                   (string->symbol (substring text name-start (+ name-start slen)))
                                   (loop (+ name-start (+ slen 1)) (+ cnt 1)))
                                 (cons 'error 'ucng-sym-corrupt-entry))))))))))))))
