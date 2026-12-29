# =======================================================================
# Proteus Concurrency Runtime: System V AMD64 Linux io_uring Core (io_uring.s)
# Conforms to DSN-37 Section 7.4.3 & Section 14.9 Task 7.3 (Issue #677, #683)
# =======================================================================
# Provides:
#   1. proteus_fn__pctsys_io_uring_probe() -> #t / #f
#   2. proteus_fn__pctsys_io_uring_setup(entries) -> Fixnum(ring_fd) or #f
#   2b. proteus_fn__pctsys_io_uring_setup_sqpoll(entries, sq_thread_idle_ms) -> Fixnum(ring_fd) or #f
#   3. proteus_fn__pctsys_io_uring_enter(ring_fd, to_submit, min_complete, flags) -> Fixnum(res) or #f
#   3b. proteus_fn__pctsys_io_uring_register(ring_fd, opcode, arg, nr_args) -> Fixnum(res) or #f
#   4. proteus_fn__pctsys_io_uring_close_excl(ring_fd) -> #t
# =======================================================================

    .intel_syntax noprefix
    .text

# -----------------------------------------------------------------------
# Constants & Flags
# -----------------------------------------------------------------------
.equ SYS_CLOSE,             3
.equ SYS_MMAP,              9
.equ SYS_MUNMAP,           11
.equ SYS_IO_URING_SETUP,  425
.equ SYS_IO_URING_ENTER,  426
.equ SYS_IO_URING_REG,    427

.equ IORING_SETUP_SQPOLL,          2
.equ IORING_ENTER_GETEVENTS,       1
.equ IORING_ENTER_SQ_WAKEUP,       2
.equ IORING_REGISTER_BUFFERS,      0
.equ IORING_UNREGISTER_BUFFERS,    1
.equ IORING_FEAT_SINGLE_MMAP,      1
.equ IORING_OFF_SQ_RING,           0
.equ IORING_OFF_CQ_RING,   0x8000000
.equ IORING_OFF_SQES,     0x10000000

.equ PROT_READ_WRITE,              3
.equ MAP_SHARED_POP,          0x8001   # MAP_SHARED | MAP_POPULATE
.equ IORING_MAX_ENTRIES,        4096

# struct io_uring_params offsets (verified against linux/io_uring.h)
.equ PARAMS_SQ_ENTRIES,            0
.equ PARAMS_CQ_ENTRIES,            4
.equ PARAMS_FLAGS,                 8
.equ PARAMS_SQ_IDLE,              16
.equ PARAMS_FEATURES,             20
.equ PARAMS_SQ_OFF,               40
.equ PARAMS_CQ_OFF,               80

# sq_off / cq_off relative offsets
.equ OFF_HEAD,                     0
.equ OFF_TAIL,                     4
.equ OFF_RING_MASK,                8
.equ OFF_RING_ENTRIES,            12
.equ SQ_OFF_ARRAY,                24
.equ CQ_OFF_CQES,                 20

# Scheme tagged constants
.equ SCHEME_TRUE,         111   # #t (0x6F)
.equ SCHEME_FALSE,        47    # #f (0x2F)

# -----------------------------------------------------------------------
# 1. Probe io_uring Support
#    proteus_fn__pctsys_io_uring_probe() -> #t / #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_probe
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_probe
    .type proteus_fn__pctsys_io_uring_probe, @function
    .p2align 4
proteus_fn__pctsys_io_uring_probe:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_probe:
    push rbp
    mov rbp, rsp
    sub rsp, 144                # Allocate 144 bytes for struct io_uring_params (120 bytes + padding)

    # Zero out params buffer
    lea rdi, [rbp - 144]
    xor eax, eax
    mov ecx, 18                 # 18 * 8 = 144 bytes
    rep stosq

    # Attempt io_uring_setup(2, &params)
    mov rax, SYS_IO_URING_SETUP
    mov rdi, 2                  # 2 entries minimum
    lea rsi, [rbp - 144]        # params pointer
    syscall

    test rax, rax
    js .L_probe_failed

    # Succeeded: close the test fd and return #t
    mov rdi, rax
    mov rax, SYS_CLOSE
    syscall

    mov rax, SCHEME_TRUE
    leave
    ret

.L_probe_failed:
    mov rax, SCHEME_FALSE
    leave
    ret

# -----------------------------------------------------------------------
# 2. Setup io_uring Ring (Standard)
#    proteus_fn__pctsys_io_uring_setup(entries) -> Fixnum(fd) or #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_setup
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_setup
    .type proteus_fn__pctsys_io_uring_setup, @function
    .p2align 4
proteus_fn__pctsys_io_uring_setup:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_setup:
    push rbp
    mov rbp, rsp
    sub rsp, 144                # struct io_uring_params buffer

    # Unbox entries (Fixnum: rdi >> 2)
    sar rdi, 2
    test rdi, rdi
    jle .L_setup_failed

    # Zero out params struct
    mov r8, rdi                 # Save unboxed entries count in r8
    lea rdi, [rbp - 144]
    xor eax, eax
    mov ecx, 18
    rep stosq

    # Call io_uring_setup(entries, params)
    mov rax, SYS_IO_URING_SETUP
    mov rdi, r8                 # entries
    lea rsi, [rbp - 144]
    syscall

    test rax, rax
    js .L_setup_failed

    # Box return fd as Scheme fixnum (rax << 2)
    sal rax, 2
    leave
    ret

.L_setup_failed:
    mov rax, SCHEME_FALSE
    leave
    ret

# -----------------------------------------------------------------------
# 2b. Setup io_uring Ring with SQPOLL
#    proteus_fn__pctsys_io_uring_setup_sqpoll(entries, sq_thread_idle_ms) -> Fixnum(fd) or #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_setup_sqpoll
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_setup_sqpoll
    .type proteus_fn__pctsys_io_uring_setup_sqpoll, @function
    .p2align 4
proteus_fn__pctsys_io_uring_setup_sqpoll:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_setup_sqpoll:
    push rbp
    mov rbp, rsp
    sub rsp, 144                # struct io_uring_params buffer

    # Unbox entries (Fixnum: rdi >> 2)
    sar rdi, 2
    test rdi, rdi
    jle .L_setup_sqpoll_failed

    # Unbox sq_thread_idle_ms (Fixnum: rsi >> 2)
    sar rsi, 2
    test rsi, rsi
    jl .L_setup_sqpoll_failed

    mov r8, rdi                 # Save unboxed entries count in r8
    mov r9, rsi                 # Save unboxed idle ms in r9

    # Zero out params struct
    lea rdi, [rbp - 144]
    xor eax, eax
    mov ecx, 18
    rep stosq

    # Set params.flags = IORING_SETUP_SQPOLL (offset 8 in struct io_uring_params)
    mov dword ptr [rbp - 144 + 8], IORING_SETUP_SQPOLL

    # Set params.sq_thread_idle = idle_ms (offset 16 in struct io_uring_params)
    mov dword ptr [rbp - 144 + 16], r9d

    # Call io_uring_setup(entries, params)
    mov rax, SYS_IO_URING_SETUP
    mov rdi, r8                 # entries
    lea rsi, [rbp - 144]        # params
    syscall

    test rax, rax
    js .L_setup_sqpoll_failed

    # Box return fd as Scheme fixnum (rax << 2)
    sal rax, 2
    leave
    ret

.L_setup_sqpoll_failed:
    mov rax, SCHEME_FALSE
    leave
    ret

# -----------------------------------------------------------------------
# 3. Enter io_uring (Submit / Wait)
#    proteus_fn__pctsys_io_uring_enter(ring_fd, to_submit, min_complete, flags) -> Fixnum(res) or #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_enter
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_enter
    .type proteus_fn__pctsys_io_uring_enter, @function
    .p2align 4
proteus_fn__pctsys_io_uring_enter:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_enter:
    push rbp
    mov rbp, rsp

    # Unbox args from System V AMD64 calling convention:
    # rdi: ring_fd, rsi: to_submit, rdx: min_complete, rcx: flags
    sar rdi, 2                  # ring_fd
    sar rsi, 2                  # to_submit
    sar rdx, 2                  # min_complete
    sar rcx, 2                  # flags

    mov r10, rcx                # Linux syscall 4th arg is r10
    mov r11, rdx                # Remember min_complete for GC-safe park
    # GC-safe transition when blocking inside io_uring_enter in MT mode (CWE-833)
    test r11, r11
    jle .L_enter_no_park
    cmp qword ptr [rip + proteus_mt_active], 0
    je .L_enter_no_park
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov fs:[24], rsp
    mov fs:[48], r12
    mov qword ptr fs:[40], 2    # thread_state = parked (GC-safe)
    mfence
    cmp dword ptr [rip + proteus_stw_state], 0
    je .L_enter_do_parked
    call proteus_stw_resume_from_park
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    mov r12, fs:[48]
    jmp .L_enter_failed
.L_enter_do_parked:
    mov rax, SYS_IO_URING_ENTER
    xor r8, r8
    xor r9, r9
    syscall
    push rax
    call proteus_stw_resume_from_park
    pop rax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    mov r12, fs:[48]
    jmp .L_enter_check_res
.L_enter_no_park:
    mov rax, SYS_IO_URING_ENTER
    xor r8, r8                  # sig = NULL
    xor r9, r9                  # sigsz = 0
    syscall
.L_enter_check_res:
    test rax, rax
    js .L_enter_failed

    sal rax, 2                  # Box as Scheme fixnum
    leave
    ret

.L_enter_failed:
    mov rax, SCHEME_FALSE
    leave
    ret

# -----------------------------------------------------------------------
# 3b. Register Buffers / Resources
#    proteus_fn__pctsys_io_uring_register(ring_fd, opcode, arg, nr_args) -> Fixnum(res) or #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_register
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_register
    .type proteus_fn__pctsys_io_uring_register, @function
    .p2align 4
proteus_fn__pctsys_io_uring_register:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_register:
    push rbp
    mov rbp, rsp
    # Allocate stack buffer for struct iovec array: 64 * 16 = 1024 bytes (+ 16 bytes alignment)
    sub rsp, 1040

    # Save incoming arguments
    # rdi: ring_fd (Scheme fixnum)
    # rsi: opcode (Scheme fixnum)
    # rdx: arg (Scheme value: bytevector, vector, or fixnum 0)
    # rcx: nr_args (Scheme fixnum)
    sar rdi, 2                  # ring_fd
    sar rsi, 2                  # opcode
    sar rcx, 2                  # nr_args

    test rdi, rdi
    js .L_reg_failed

    cmp rsi, IORING_REGISTER_BUFFERS
    je .L_reg_buffers

    cmp rsi, IORING_UNREGISTER_BUFFERS
    je .L_unreg_buffers

    # Generic register opcode (fallback)
    xor rdx, rdx
    xor r10, r10
    jmp .L_do_syscall_reg

.L_unreg_buffers:
    xor rdx, rdx                # arg = NULL
    xor r10, r10                # nr_args = 0
    jmp .L_do_syscall_reg

.L_reg_buffers:
    # Build iovec array on stack at [rsp]
    # Check if arg (in rdx) is a bytevector (tag 7) or vector (tag 5)
    mov r8, rdx
    and r8, 7
    cmp r8, 7
    je .L_reg_single_bv
    cmp r8, 5
    je .L_reg_vector_bv
    jmp .L_reg_failed

.L_reg_single_bv:
    # Single bytevector: rdx has tag 7
    # iov_base = rdx + 1
    # iov_len = [rdx - 7] >> 2
    lea rax, [rdx + 1]
    mov r9, [rdx - 7]
    sar r9, 2
    test r9, r9
    js .L_reg_failed

    mov [rsp], rax              # iov[0].iov_base
    mov [rsp + 8], r9           # iov[0].iov_len

    mov rdx, rsp                # arg = &iov[0]
    mov r10, 1                  # nr_args = 1
    jmp .L_do_syscall_reg

.L_reg_vector_bv:
    # Vector of bytevectors: rdx has tag 5
    # Vector length: [rdx - 5] >> 2
    mov rax, [rdx - 5]
    sar rax, 2
    test rax, rax
    jle .L_reg_failed
    cmp rax, 64
    jg .L_reg_failed

    mov r10, rax                # r10 = count of buffers
    xor r8, r8                  # r8 = index loop (0 .. count - 1)

.L_vec_loop:
    cmp r8, r10
    jge .L_vec_loop_done

    # Fetch element: [rdx + 3 + r8*8]
    mov r11, [rdx + 3 + r8*8]
    mov rax, r11
    and rax, 7
    cmp rax, 7                  # Must be bytevector (tag 7)
    jne .L_reg_failed

    # iov_base = r11 + 1
    lea rax, [r11 + 1]
    # iov_len = [r11 - 7] >> 2
    mov r9, [r11 - 7]
    sar r9, 2

    # Store into iov[r8] at [rsp + r8*16]
    mov rcx, r8
    shl rcx, 4                  # rcx = r8 * 16
    mov [rsp + rcx], rax        # iov_base
    mov [rsp + rcx + 8], r9     # iov_len

    inc r8
    jmp .L_vec_loop

.L_vec_loop_done:
    mov rdx, rsp                # arg = &iov[0]
    # r10 already has nr_args count
    jmp .L_do_syscall_reg

.L_do_syscall_reg:
    mov rax, SYS_IO_URING_REG
    # Linux syscall 427: rdi=ring_fd, rsi=opcode, rdx=arg, r10=nr_args
    syscall

    test rax, rax
    js .L_reg_failed

    sal rax, 2                  # Box as Scheme fixnum
    leave
    ret

.L_reg_failed:
    mov rax, SCHEME_FALSE
    leave
    ret

# -----------------------------------------------------------------------
# 4. Close io_uring Ring
#    proteus_fn__pctsys_io_uring_close_excl(ring_fd) -> #t
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_close_excl
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_close_excl
    .type proteus_fn__pctsys_io_uring_close_excl, @function
    .p2align 4
proteus_fn__pctsys_io_uring_close_excl:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_close_excl:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # Unbox ring_fd
    test rdi, rdi
    js .L_close_done

    mov rax, SYS_CLOSE
    syscall

.L_close_done:
    mov rax, SCHEME_TRUE
    leave
    ret

# -----------------------------------------------------------------------
# 5. Real Kernel io_uring SQ/CQ Ring Creation & mmap (Issue #1377)
#    proteus_fn__pctsys_io_uring_ring_create(entries, flags, out_meta_bv)
#    out_meta_bv: bytevector >= 128 bytes
#    Returns: Fixnum(ring_fd) on success, #f on failure (ENOSYS/EPERM/seccomp)
#    out_meta_bv uint64 layout:
#      [0]   ring_fd        [8]   sq_ring_ptr   [16]  sq_ring_sz
#      [24]  cq_ring_ptr    [32]  cq_ring_sz    [40]  sqes_ptr
#      [48]  sqes_sz        [56]  sq_head_ptr   [64]  sq_tail_ptr
#      [72]  sq_mask        [80]  sq_array_ptr  [88]  cq_head_ptr
#      [96]  cq_tail_ptr    [104] cq_mask       [112] cqes_ptr
#      [120] single_mmap (0 or 1)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_ring_create
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_ring_create
    .type proteus_fn__pctsys_io_uring_ring_create, @function
    .p2align 4
proteus_fn__pctsys_io_uring_ring_create:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_ring_create:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 160                # [rsp..rsp+144]: io_uring_params; [rsp+144]: meta_ptr; [rsp+152]: fd

    # Validate out_meta_bv (rdx) is bytevector (tag 7, not immediate #f/#t) with length >= 128
    cmp rdx, 256
    jb .L_rc_fail
    mov rax, rdx
    and rax, 7
    cmp rax, 7
    jne .L_rc_fail
    mov rax, [rdx - 7]
    sar rax, 2
    cmp rax, 128
    jb .L_rc_fail
    lea rax, [rdx + 1]
    mov [rsp + 144], rax        # save raw meta_ptr

    # Unbox and clamp entries (rdi) to [2, 4096], round up to power of 2
    sar rdi, 2
    cmp rdi, 2
    jge .L_rc_ent_min_ok
    mov rdi, 2
.L_rc_ent_min_ok:
    cmp rdi, IORING_MAX_ENTRIES
    jle .L_rc_ent_max_ok
    mov rdi, IORING_MAX_ENTRIES
.L_rc_ent_max_ok:
    # Next power of 2 for rdi in [2..4096]
    mov rcx, 2
.L_rc_pow2:
    cmp rcx, rdi
    jae .L_rc_pow2_done
    shl rcx, 1
    jmp .L_rc_pow2
.L_rc_pow2_done:
    mov r12, rcx                # r12 = pow2 entries
    sar rsi, 2                  # r13 = setup flags
    mov r13, rsi

    # Zero params struct (144 bytes)
    mov rdi, rsp
    xor eax, eax
    mov ecx, 18
    rep stosq

    # Set flags (only allow safe IORING_SETUP_SQPOLL bit 2)
    and r13d, IORING_SETUP_SQPOLL
    mov dword ptr [rsp + PARAMS_FLAGS], r13d
    test r13d, IORING_SETUP_SQPOLL
    jz .L_rc_do_setup
    mov dword ptr [rsp + PARAMS_SQ_IDLE], 1000
.L_rc_do_setup:
    mov rax, SYS_IO_URING_SETUP
    mov rdi, r12
    mov rsi, rsp
    syscall
    test rax, rax
    js .L_rc_fail
    mov [rsp + 152], rax        # save ring_fd
    mov r14, rax                # r14 = ring_fd

    # Validate kernel-returned sq_entries / cq_entries (CWE-190 / CWE-400)
    mov eax, dword ptr [rsp + PARAMS_SQ_ENTRIES]
    test eax, eax
    jz .L_rc_close_fail
    cmp eax, 32768
    ja .L_rc_close_fail
    mov ecx, dword ptr [rsp + PARAMS_CQ_ENTRIES]
    test ecx, ecx
    jz .L_rc_close_fail
    cmp ecx, 65536
    ja .L_rc_close_fail

    # Compute sq_ring_sz = sq_off.array + sq_entries * 4
    mov r8d, dword ptr [rsp + PARAMS_SQ_OFF + SQ_OFF_ARRAY]
    mov r9d, eax
    shl r9, 2
    add r8, r9                  # r8 = sq_ring_sz
    # Compute cq_ring_sz = cq_off.cqes + cq_entries * 16
    mov r9d, dword ptr [rsp + PARAMS_CQ_OFF + CQ_OFF_CQES]
    mov r10d, ecx
    shl r10, 4
    add r9, r10                 # r9 = cq_ring_sz
    # Compute sqes_sz = sq_entries * 64
    mov r15d, eax
    shl r15, 6                  # r15 = sqes_sz

    # Handle IORING_FEAT_SINGLE_MMAP
    xor ebx, ebx                # ebx = single_mmap flag
    mov eax, dword ptr [rsp + PARAMS_FEATURES]
    test eax, IORING_FEAT_SINGLE_MMAP
    jz .L_rc_map_sq
    mov ebx, 1
    cmp r9, r8
    cmova r8, r9
    mov r9, r8
.L_rc_map_sq:
    mov r12, r8                 # r12 = sq_ring_sz (final)
    mov r13, r9                 # r13 = cq_ring_sz (final)

    # mmap SQ ring
    mov rax, SYS_MMAP
    xor rdi, rdi
    mov rsi, r12
    mov rdx, PROT_READ_WRITE
    mov r10, MAP_SHARED_POP
    mov r8, r14
    mov r9, IORING_OFF_SQ_RING
    syscall
    cmp rax, -4096
    ja .L_rc_close_fail
    push rax                    # [push1] sq_ring_ptr

    # mmap CQ ring (or reuse sq_ring_ptr when SINGLE_MMAP)
    test ebx, ebx
    jnz .L_rc_cq_shared
    mov rax, SYS_MMAP
    xor rdi, rdi
    mov rsi, r13
    mov rdx, PROT_READ_WRITE
    mov r10, MAP_SHARED_POP
    mov r8, r14
    mov r9, IORING_OFF_CQ_RING
    syscall
    cmp rax, -4096
    ja .L_rc_unmap_sq_fail
    push rax                    # [push2] cq_ring_ptr
    jmp .L_rc_map_sqes
.L_rc_cq_shared:
    mov rax, [rsp]
    push rax                    # [push2] cq_ring_ptr == sq_ring_ptr

.L_rc_map_sqes:
    mov rax, SYS_MMAP
    xor rdi, rdi
    mov rsi, r15
    mov rdx, PROT_READ_WRITE
    mov r10, MAP_SHARED_POP
    mov r8, r14
    mov r9, IORING_OFF_SQES
    syscall
    cmp rax, -4096
    ja .L_rc_unmap_cq_fail

    # All mappings succeeded! Populate out_meta_bv (rsp shifted by 16 from 2 pushes)
    mov r10, [rsp + 16 + 144]   # meta_ptr
    mov rcx, [rsp + 8]          # sq_ring_ptr
    mov rdx, [rsp]              # cq_ring_ptr
    mov [r10 + 0], r14          # ring_fd
    mov [r10 + 8], rcx          # sq_ring_ptr
    mov [r10 + 16], r12         # sq_ring_sz
    mov [r10 + 24], rdx         # cq_ring_ptr
    mov [r10 + 32], r13         # cq_ring_sz
    mov [r10 + 40], rax         # sqes_ptr
    mov [r10 + 48], r15         # sqes_sz

    # sq_head_ptr, sq_tail_ptr, sq_mask, sq_array_ptr
    mov esi, dword ptr [rsp + 16 + PARAMS_SQ_OFF + OFF_HEAD]
    lea rdi, [rcx + rsi]
    mov [r10 + 56], rdi
    mov esi, dword ptr [rsp + 16 + PARAMS_SQ_OFF + OFF_TAIL]
    lea rdi, [rcx + rsi]
    mov [r10 + 64], rdi
    mov esi, dword ptr [rsp + 16 + PARAMS_SQ_OFF + OFF_RING_MASK]
    mov eax, dword ptr [rcx + rsi]
    mov [r10 + 72], rax
    mov esi, dword ptr [rsp + 16 + PARAMS_SQ_OFF + SQ_OFF_ARRAY]
    lea rdi, [rcx + rsi]
    mov [r10 + 80], rdi

    # cq_head_ptr, cq_tail_ptr, cq_mask, cqes_ptr
    mov esi, dword ptr [rsp + 16 + PARAMS_CQ_OFF + OFF_HEAD]
    lea rdi, [rdx + rsi]
    mov [r10 + 88], rdi
    mov esi, dword ptr [rsp + 16 + PARAMS_CQ_OFF + OFF_TAIL]
    lea rdi, [rdx + rsi]
    mov [r10 + 96], rdi
    mov esi, dword ptr [rsp + 16 + PARAMS_CQ_OFF + OFF_RING_MASK]
    mov eax, dword ptr [rdx + rsi]
    mov [r10 + 104], rax
    mov esi, dword ptr [rsp + 16 + PARAMS_CQ_OFF + CQ_OFF_CQES]
    lea rdi, [rdx + rsi]
    mov [r10 + 112], rdi

    mov [r10 + 120], rbx        # single_mmap flag

    add rsp, 16                 # drop pushed sq/cq ptrs
    mov rax, r14
    sal rax, 2                  # Fixnum(ring_fd)
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.L_rc_unmap_cq_fail:
    pop rdi                     # cq_ring_ptr
    test ebx, ebx
    jnz .L_rc_unmap_sq_fail
    mov rsi, r13
    mov rax, SYS_MUNMAP
    syscall
.L_rc_unmap_sq_fail:
    pop rdi                     # sq_ring_ptr
    mov rsi, r12
    mov rax, SYS_MUNMAP
    syscall
.L_rc_close_fail:
    mov rdi, r14
    mov rax, SYS_CLOSE
    syscall
.L_rc_fail:
    mov rax, SCHEME_FALSE
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# -----------------------------------------------------------------------
# 6. Destroy & munmap Kernel io_uring Ring (CWE-400 / CWE-416 safe)
#    proteus_fn__pctsys_io_uring_ring_destroy_excl(meta_bv) -> #t
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_ring_destroy_excl
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_ring_destroy_excl
    .type proteus_fn__pctsys_io_uring_ring_destroy_excl, @function
    .p2align 4
proteus_fn__pctsys_io_uring_ring_destroy_excl:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_ring_destroy_excl:
    push rbp
    mov rbp, rsp
    push rbx
    push r12

    cmp rdi, 256
    jb .L_rd_done
    mov rax, rdi
    and rax, 7
    cmp rax, 7
    jne .L_rd_done
    mov rax, [rdi - 7]
    sar rax, 2
    cmp rax, 128
    jb .L_rd_done

    lea rbx, [rdi + 1]          # rbx = raw meta_ptr
    mov r12, [rbx + 120]        # single_mmap flag

    # munmap sqes
    mov rdi, [rbx + 40]
    mov rsi, [rbx + 48]
    test rdi, rdi
    jz .L_rd_cq
    test rsi, rsi
    jz .L_rd_cq
    mov rax, SYS_MUNMAP
    syscall
.L_rd_cq:
    test r12, r12
    jnz .L_rd_sq
    mov rdi, [rbx + 24]
    mov rsi, [rbx + 32]
    test rdi, rdi
    jz .L_rd_sq
    test rsi, rsi
    jz .L_rd_sq
    mov rax, SYS_MUNMAP
    syscall
.L_rd_sq:
    mov rdi, [rbx + 8]
    mov rsi, [rbx + 16]
    test rdi, rdi
    jz .L_rd_close
    test rsi, rsi
    jz .L_rd_close
    mov rax, SYS_MUNMAP
    syscall
.L_rd_close:
    mov rdi, [rbx + 0]
    test rdi, rdi
    js .L_rd_zero
    cmp qword ptr [rbx + 8], 0
    je .L_rd_zero
    mov rax, SYS_CLOSE
    syscall
.L_rd_zero:
    # Zero metadata to prevent double-close / UAF (CWE-416)
    mov rdi, rbx
    xor eax, eax
    mov ecx, 16
    rep stosq
    mov qword ptr [rbx + 0], -1
.L_rd_done:
    mov rax, SCHEME_TRUE
    pop r12
    pop rbx
    pop rbp
    ret

# -----------------------------------------------------------------------
# 7. Push 64-byte SQE into Real Kernel SQ Ring (with store-release)
#    proteus_fn__pctsys_io_uring_sqe_push_excl(meta_bv, sqe_bv, buf_or_false, buf_off)
#    Returns: #t on success, #f if SQ ring full or invalid args
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_sqe_push_excl
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_sqe_push_excl
    .type proteus_fn__pctsys_io_uring_sqe_push_excl, @function
    .p2align 4
proteus_fn__pctsys_io_uring_sqe_push_excl:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_sqe_push_excl:
    push rbp
    mov rbp, rsp

    # Validate meta_bv (rdi) >= 128 bytes
    cmp rdi, 256
    jb .L_sp_fail
    mov rax, rdi
    and rax, 7
    cmp rax, 7
    jne .L_sp_fail
    mov rax, [rdi - 7]
    sar rax, 2
    cmp rax, 128
    jb .L_sp_fail
    lea r8, [rdi + 1]           # r8 = meta_ptr
    cmp qword ptr [r8 + 40], 0  # sqes_ptr != 0
    je .L_sp_fail

    # Validate sqe_bv (rsi) >= 64 bytes
    cmp rsi, 256
    jb .L_sp_fail
    mov rax, rsi
    and rax, 7
    cmp rax, 7
    jne .L_sp_fail
    mov rax, [rsi - 7]
    sar rax, 2
    cmp rax, 64
    jb .L_sp_fail
    lea r9, [rsi + 1]           # r9 = sqe_src_ptr

    # Acquire-load sq_head, load sq_tail, check space
    mov r10, [r8 + 56]          # sq_head_ptr
    mov r11, [r8 + 64]          # sq_tail_ptr
    mov eax, dword ptr [r10]    # sq_head
    mov r10d, dword ptr [r11]   # sq_tail
    lfence
    mov r11d, r10d
    sub r11d, eax               # used = sq_tail - sq_head
    mov rax, [r8 + 72]          # sq_mask (entries - 1)
    cmp r11, rax
    ja .L_sp_fail               # ring full when used >= entries (used > mask)

    # idx = sq_tail & sq_mask
    and r11, 0                  # unused
    mov r11d, r10d
    and r11, rax                # r11 = idx
    mov rax, r11
    shl rax, 6                  # idx * 64
    add rax, [r8 + 40]          # rax = dst_sqe = sqes_ptr + idx * 64

    # Copy 64 bytes (8 qwords) from sqe_bv to kernel SQE slot
    push rdi
    push rsi
    mov rsi, r9
    mov rdi, rax
    mov ecx, 8
    rep movsq
    pop rsi
    pop rdi

    # If buf_or_false (rdx) is bytevector (tag 7, >= 256 to exclude #f=47/#t=111/char), patch sqe.addr
    cmp rdx, 256
    jb .L_sp_commit
    mov r9, rdx
    and r9, 7
    cmp r9, 7
    jne .L_sp_commit
    sar rcx, 2                  # buf_off
    test rcx, rcx
    js .L_sp_fail
    mov r9, [rdx - 7]           # bytevector len (tagged)
    sar r9, 2
    cmp rcx, r9
    ja .L_sp_fail
    lea r9, [rdx + 1]
    add r9, rcx                 # buf_data + buf_off
    mov [rax + 16], r9          # sqe.addr = r9

.L_sp_commit:
    # Write sq_array[idx] = idx
    mov r9, [r8 + 80]           # sq_array_ptr
    mov dword ptr [r9 + r11*4], r11d
    # Release-store sq_tail = sq_tail + 1
    sfence
    inc r10d
    mov r9, [r8 + 64]           # sq_tail_ptr
    mov dword ptr [r9], r10d

    mov rax, SCHEME_TRUE
    pop rbp
    ret

.L_sp_fail:
    mov rax, SCHEME_FALSE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 8. Pop 16-byte CQE from Real Kernel CQ Ring (with load-acquire)
#    proteus_fn__pctsys_io_uring_cqe_pop_excl(meta_bv, out_cqe_bv)
#    Returns: #t if CQE popped, #f if empty or invalid args
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_cqe_pop_excl
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_cqe_pop_excl
    .type proteus_fn__pctsys_io_uring_cqe_pop_excl, @function
    .p2align 4
proteus_fn__pctsys_io_uring_cqe_pop_excl:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_cqe_pop_excl:
    push rbp
    mov rbp, rsp

    # Validate meta_bv (rdi) >= 128 bytes
    cmp rdi, 256
    jb .L_cp_empty
    mov rax, rdi
    and rax, 7
    cmp rax, 7
    jne .L_cp_empty
    mov rax, [rdi - 7]
    sar rax, 2
    cmp rax, 128
    jb .L_cp_empty
    lea r8, [rdi + 1]
    cmp qword ptr [r8 + 112], 0 # cqes_ptr != 0
    je .L_cp_empty

    # Validate out_cqe_bv (rsi) >= 16 bytes
    cmp rsi, 256
    jb .L_cp_empty
    mov rax, rsi
    and rax, 7
    cmp rax, 7
    jne .L_cp_empty
    mov rax, [rsi - 7]
    sar rax, 2
    cmp rax, 16
    jb .L_cp_empty
    lea r9, [rsi + 1]

    # Load cq_head, acquire-load cq_tail
    mov r10, [r8 + 88]          # cq_head_ptr
    mov r11, [r8 + 96]          # cq_tail_ptr
    mov eax, dword ptr [r10]    # cq_head
    mov ecx, dword ptr [r11]    # cq_tail
    lfence
    cmp eax, ecx
    je .L_cp_empty

    # cqe_ptr = cqes_ptr + (cq_head & cq_mask) * 16
    mov edx, eax
    and rdx, [r8 + 104]         # cq_mask
    shl rdx, 4
    add rdx, [r8 + 112]         # cqes_ptr

    # Copy 16 bytes (user_data u64, res s32, flags u32)
    mov r11, [rdx + 0]
    mov [r9 + 0], r11
    mov r11, [rdx + 8]
    mov [r9 + 8], r11

    # Release-store cq_head = cq_head + 1
    sfence
    inc eax
    mov dword ptr [r10], eax

    mov rax, SCHEME_TRUE
    pop rbp
    ret

.L_cp_empty:
    mov rax, SCHEME_FALSE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 9. Query SQ / CQ Ready Counts
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_io_uring_sq_ready
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_sq_ready
    .type proteus_fn__pctsys_io_uring_sq_ready, @function
    .p2align 4
proteus_fn__pctsys_io_uring_sq_ready:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_sq_ready:
    cmp rdi, 256
    jb .L_sqr_zero
    mov rax, rdi
    and rax, 7
    cmp rax, 7
    jne .L_sqr_zero
    lea r8, [rdi + 1]
    mov r9, [r8 + 56]
    test r9, r9
    jz .L_sqr_zero
    mov r10, [r8 + 64]
    mov eax, dword ptr [r10]
    sub eax, dword ptr [r9]
    movsxd rax, eax
    sal rax, 2
    ret
.L_sqr_zero:
    xor eax, eax
    ret

    .globl proteus_fn__pctsys_io_uring_cq_ready
    .globl proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_cq_ready
    .type proteus_fn__pctsys_io_uring_cq_ready, @function
    .p2align 4
proteus_fn__pctsys_io_uring_cq_ready:
proteus_fn___lib_proteus_concurrency_io_uring___pctsys_io_uring_cq_ready:
    cmp rdi, 256
    jb .L_cqr_zero
    mov rax, rdi
    and rax, 7
    cmp rax, 7
    jne .L_cqr_zero
    lea r8, [rdi + 1]
    mov r9, [r8 + 88]
    test r9, r9
    jz .L_cqr_zero
    mov r10, [r8 + 96]
    mov eax, dword ptr [r10]
    lfence
    sub eax, dword ptr [r9]
    movsxd rax, eax
    sal rax, 2
    ret
.L_cqr_zero:
    xor eax, eax
    ret

    .data
    .weak proteus_mt_active
proteus_mt_active:
    .quad 0
    .weak proteus_stw_state
proteus_stw_state:
    .quad 0

    .text
    .weak proteus_stw_resume_from_park
proteus_stw_resume_from_park:
    ret

    .section .note.GNU-stack,"",@progbits
