# =======================================================================
# Proteus Concurrency Runtime: System V AMD64 Linux Futex Core (futex.s)
# Conforms to DSN-37 Section 7.4.2 & Section 14.9 Task 7.2 (Issue #676)
# =======================================================================
# Provides:
#   1. proteus_futex_alloc_cell() -> cell_addr
#   2. proteus_futex_free_cell(cell_addr) -> #t
#   3. proteus_futex_get(cell_addr) -> u32_val
#   4. proteus_futex_set(cell_addr, val) -> #t
#   5. proteus_futex_cas(cell_addr, expected, new_val) -> #t / #f
#   6. proteus_futex_wait(cell_addr, expected_val, timeout_ms) -> status
#   7. proteus_futex_wake(cell_addr, count) -> woken_count
# =======================================================================

    .intel_syntax noprefix
    .text

# -----------------------------------------------------------------------
# Constants & Flags
# -----------------------------------------------------------------------
.equ SYS_MMAP,             9
.equ SYS_MUNMAP,          11
.equ SYS_FUTEX,          202

# Futex operation flags (Private to process for ultra-low latency)
.equ FUTEX_WAIT_PRIVATE, 128
.equ FUTEX_WAKE_PRIVATE, 129

# mmap flags: PROT_READ|PROT_WRITE = 3, MAP_PRIVATE|MAP_ANONYMOUS = 0x22
.equ PROT_READ_WRITE,     3
.equ MAP_ANON_PRIVATE,    0x22

# Scheme tagged constants
.equ SCHEME_TRUE,         111   # #t (0x6F)
.equ SCHEME_FALSE,        47    # #f (0x2F)

# -----------------------------------------------------------------------
# 1. 64-Byte Cacheline-Aligned Futex Cell Allocator
#    proteus_fn__pctsys_futex_alloc_cell() -> Fixnum(addr)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_alloc_cell
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_alloc_cell
    .type proteus_fn__pctsys_futex_alloc_cell, @function
    .p2align 4
proteus_fn__pctsys_futex_alloc_cell:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_alloc_cell:
    push rbp
    mov rbp, rsp

    # Allocate 4096-byte page via sys_mmap (guaranteed 4096-byte aligned > 64-byte)
    mov rax, SYS_MMAP
    xor rdi, rdi                # addr = NULL
    mov rsi, 4096               # length = 4096 bytes
    mov rdx, PROT_READ_WRITE    # prot = PROT_READ | PROT_WRITE
    mov r10, MAP_ANON_PRIVATE   # flags = MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1                  # fd = -1
    xor r9, r9                  # offset = 0
    syscall

    test rax, rax
    js .L_alloc_fail

    # Initialize first 32-bit word to 0
    mov dword ptr [rax], 0

    # Tag address as Scheme fixnum (shl rax, 2)
    shl rax, 2
    pop rbp
    ret

.L_alloc_fail:
    mov rax, SCHEME_FALSE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 2. Futex Cell Deallocator
#    proteus_fn__pctsys_futex_free_cell_excl(cell_addr) -> #t
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_free_cell_excl
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_free_cell_excl
    .type proteus_fn__pctsys_futex_free_cell_excl, @function
    .p2align 4
proteus_fn__pctsys_futex_free_cell_excl:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_free_cell_excl:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw ptr
    test rdi, rdi
    jz .L_free_done

    mov rax, SYS_MUNMAP
    mov rsi, 4096               # length = 4096
    syscall

.L_free_done:
    mov rax, SCHEME_TRUE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 3. Futex 32-bit Value Getter
#    proteus_fn__pctsys_futex_get(cell_addr) -> Fixnum(val)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_get
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_get
    .type proteus_fn__pctsys_futex_get, @function
    .p2align 4
proteus_fn__pctsys_futex_get:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_get:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw ptr
    xor rax, rax
    mov eax, dword ptr [rdi]    # 32-bit load
    shl rax, 2                  # Tag as Fixnum
    pop rbp
    ret

# -----------------------------------------------------------------------
# 4. Futex 32-bit Value Setter
#    proteus_fn__pctsys_futex_set_excl(cell_addr, val) -> #t
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_set_excl
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_set_excl
    .type proteus_fn__pctsys_futex_set_excl, @function
    .p2align 4
proteus_fn__pctsys_futex_set_excl:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_set_excl:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw ptr
    sar rsi, 2                  # raw val
    xchg dword ptr [rdi], esi   # Atomic swap (implicit lock)
    mov rax, SCHEME_TRUE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 5. Futex 32-bit Compare-and-Swap
#    proteus_fn__pctsys_futex_cas_excl(cell_addr, expected, new_val) -> #t / #f
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_cas_excl
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_cas_excl
    .type proteus_fn__pctsys_futex_cas_excl, @function
    .p2align 4
proteus_fn__pctsys_futex_cas_excl:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_cas_excl:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw ptr
    sar rsi, 2                  # raw expected
    sar rdx, 2                  # raw new_val

    mov eax, esi                # rax = expected
    lock cmpxchg dword ptr [rdi], edx
    jz .L_cas_success

    mov rax, SCHEME_FALSE
    pop rbp
    ret

.L_cas_success:
    mov rax, SCHEME_TRUE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 6. Futex Wait (FUTEX_WAIT_PRIVATE)
#    proteus_fn__pctsys_futex_wait(cell_addr, expected_val, timeout_ms) -> Fixnum(status)
#    Status:
#      0 = Woken successfully
#      1 = Value mismatch (EAGAIN / EWOULDBLOCK)
#      2 = Timed out (ETIMEDOUT)
#      3 = Interrupted by signal (EINTR)
#     -1 = Other error
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_wait
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_wait
    .type proteus_fn__pctsys_futex_wait, @function
    .p2align 4
proteus_fn__pctsys_futex_wait:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_wait:
    push rbp
    mov rbp, rsp
    sub rsp, 32                 # Space for struct timespec { tv_sec, tv_nsec }

    sar rdi, 2                  # raw ptr (rdi)
    sar rsi, 2                  # raw expected_val
    sar rdx, 2                  # raw timeout_ms

    mov r8, rdi                 # save ptr in r8
    mov r9, rsi                 # save expected in r9

    # Check timeout_ms: if < 0, timeout = NULL
    cmp rdx, 0
    jl .L_wait_no_timeout

    # Convert timeout_ms to struct timespec:
    # sec = timeout_ms / 1000
    # nsec = (timeout_ms % 1000) * 1000000
    mov rax, rdx
    xor rdx, rdx
    mov rcx, 1000
    idiv rcx                    # rax = sec, rdx = rem_ms
    mov qword ptr [rsp], rax    # tv_sec

    imul rdx, 1000000           # nsec = rem_ms * 1,000,000
    mov qword ptr [rsp + 8], rdx # tv_nsec
    lea r10, [rsp]              # r10 = &timespec
    jmp .L_do_syscall

.L_wait_no_timeout:
    xor r10, r10                # r10 = NULL

.L_do_syscall:
    # GC-safe parked transition when multi-threaded STW GC is active (CWE-833)
    cmp qword ptr [rip + proteus_mt_active], 0
    je .L_futex_no_park
    # Save callee-saved regs so STW can scan & update them on stack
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
    je .L_futex_do_wait_parked
    # STW already requested: return EAGAIN-like mismatch (1) after waiting out STW
    call proteus_stw_resume_from_park
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    mov rax, 3                  # EINTR-like retry signal so caller re-checks predicate
    jmp .L_wait_ret
.L_futex_do_wait_parked:
    mov rax, SYS_FUTEX          # 202
    mov rdi, r8                 # uaddr
    mov rsi, FUTEX_WAIT_PRIVATE # op = 128
    mov rdx, r9                 # val = expected
    xor r8, r8                  # uaddr2 = NULL
    xor r9, r9                  # val3 = 0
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
    mov r12, fs:[48]            # Reload r12 (may be 0 if STW invalidated TLAB)
    jmp .L_futex_decode
.L_futex_no_park:
    mov rax, SYS_FUTEX          # 202
    mov rdi, r8                 # uaddr
    mov rsi, FUTEX_WAIT_PRIVATE # op = 128
    mov rdx, r9                 # val = expected
    # r10 already set to &timespec or NULL
    xor r8, r8                  # uaddr2 = NULL
    xor r9, r9                  # val3 = 0
    syscall
.L_futex_decode:

    # Decode return value
    test rax, rax
    jz .L_status_woken          # rax == 0 -> 0

    cmp rax, -11                # -EAGAIN / -EWOULDBLOCK
    je .L_status_mismatch

    cmp rax, -110               # -ETIMEDOUT
    je .L_status_timeout

    cmp rax, -4                 # -EINTR
    je .L_status_intr

    # Other error (-1)
    mov rax, -1
    jmp .L_wait_ret

.L_status_woken:
    xor rax, rax
    jmp .L_wait_ret

.L_status_mismatch:
    mov rax, 1
    jmp .L_wait_ret

.L_status_timeout:
    mov rax, 2
    jmp .L_wait_ret

.L_status_intr:
    mov rax, 3
    jmp .L_wait_ret

.L_wait_ret:
    shl rax, 2                  # Tag as Fixnum
    add rsp, 32
    pop rbp
    ret

# -----------------------------------------------------------------------
# 7. Futex Wake (FUTEX_WAKE_PRIVATE)
#    proteus_fn__pctsys_futex_wake(cell_addr, count) -> Fixnum(woken_count)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_futex_wake
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_wake
    .type proteus_fn__pctsys_futex_wake, @function
    .p2align 4
proteus_fn__pctsys_futex_wake:
proteus_fn___lib_proteus_concurrency_futex___pctsys_futex_wake:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw ptr
    sar rsi, 2                  # raw count

    mov rdx, rsi                # val = count
    mov rax, SYS_FUTEX          # 202
    # rdi already uaddr
    mov rsi, FUTEX_WAKE_PRIVATE # op = 129
    xor r10, r10                # timeout = NULL
    xor r8, r8                  # uaddr2 = NULL
    xor r9, r9                  # val3 = 0
    syscall

    test rax, rax
    jns .L_wake_done
    xor rax, rax                # On error return 0 woken

.L_wake_done:
    shl rax, 2                  # Tag as Fixnum
    pop rbp
    ret

# -----------------------------------------------------------------------
# 8. CPU Pause Loop Primitive (rep nop / PAUSE)
#    proteus_fn__pctsys_cpu_pause(cycles) -> #t
#    Executes x86-64 PAUSE instruction to yield SMT resources and
#    mitigate memory ordering stalls during adaptive spin-waiting.
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_cpu_pause
    .globl proteus_fn___lib_proteus_concurrency_futex___pctsys_cpu_pause
    .type proteus_fn__pctsys_cpu_pause, @function
    .p2align 4
proteus_fn__pctsys_cpu_pause:
proteus_fn___lib_proteus_concurrency_futex___pctsys_cpu_pause:
    push rbp
    mov rbp, rsp

    sar rdi, 2                  # raw cycles
    cmp rdi, 0
    jle .L_pause_single

.L_pause_loop:
    pause
    dec rdi
    jnz .L_pause_loop
    jmp .L_pause_ret

.L_pause_single:
    pause

.L_pause_ret:
    mov rax, SCHEME_TRUE        # #t (0x6F)
    pop rbp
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
