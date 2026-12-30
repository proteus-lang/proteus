# =======================================================================
# Proteus Concurrency Runtime: System V AMD64 Native Threading (thread.s)
# Conforms to DSN-37 Section 7.4 & Phase 7 Task 7.1 (Issue #675)
# =======================================================================
# Provides:
#   1. proteus_spawn_thread(fn_ptr, arg) :
#      Linux SYS_clone (syscall 56) with dedicated 1MB stack & guard page.
#   2. proteus_set_affinity(core_id) :
#      Linux SYS_sched_setaffinity (syscall 203) for 1:1 CPU core pinning.
#   3. proteus_get_online_cpus() :
#      Linux SYS_sched_getaffinity (syscall 204) with POPCNT for hardware topology.
#   4. proteus_thread_exit() :
#      Linux SYS_exit (syscall 60) for clean thread termination.
# =======================================================================

    .intel_syntax noprefix
    .text

# -----------------------------------------------------------------------
# Constants & Flags
# -----------------------------------------------------------------------
# Clone flags:
#   CLONE_VM      = 0x00000100
#   CLONE_FS      = 0x00000200
#   CLONE_FILES   = 0x00000400
#   CLONE_SIGHAND = 0x00000800
#   CLONE_THREAD  = 0x00010000
#   CLONE_SYSVSEM = 0x00040000
#   CLONE_SETTLS  = 0x00080000
# Total flags = 0x000d0f00
.equ CLONE_SETTLS,       0x00080000
.equ CLONE_THREAD_FLAGS, 0x000d0f00

# Stack size = 1MB (1048576 bytes = 0x100000)
.equ THREAD_STACK_SIZE,  0x100000
# Guard page size = 4KB (4096 bytes = 0x1000)
.equ STACK_GUARD_SIZE,   0x1000

# Syscall numbers (Linux x86-64)
.equ SYS_MMAP,             9
.equ SYS_MPROTECT,        10
.equ SYS_MUNMAP,          11
.equ SYS_CLONE,           56
.equ SYS_EXIT,            60
.equ SYS_ARCH_PRCTL,      158
.equ SYS_SCHED_SETAFFINITY, 203
.equ SYS_SCHED_GETAFFINITY, 204
.equ SYS_GETCPU,           309

# Arch prctl codes (Linux x86-64)
.equ ARCH_SET_FS,         0x1002

# mmap flags: PROT_READ|PROT_WRITE = 3, MAP_PRIVATE|MAP_ANONYMOUS = 0x22
.equ PROT_READ_WRITE,     3
.equ MAP_ANON_PRIVATE,    0x22
.equ PROT_NONE,           0

# Scheme tagged constants
.equ SCHEME_TRUE,         111   # #t (0x6F)
.equ SCHEME_FALSE,        47    # #f (0x2F)

# -----------------------------------------------------------------------
# 0. Worker TLS Initializer (Main Thread / Worker 0)
# -----------------------------------------------------------------------
    .globl proteus_init_worker_tls
    .globl proteus_fn__pctinit_worker_tls
    .globl proteus_fn__pctsys_init_worker_tls
    .type proteus_init_worker_tls, @function
    .p2align 4
proteus_init_worker_tls:
proteus_fn__pctinit_worker_tls:
proteus_fn__pctsys_init_worker_tls:
    push rbp
    mov rbp, rsp
    cmp qword ptr [rip + proteus_tls_initialized], 1
    je .L_tls_init_done
    # Setup Worker 0 slot at offset 0
    lea rdx, [rip + proteus_worker_tls_table]
    mov qword ptr [rdx], 0              # worker_id = 0
    # SYS_arch_prctl(ARCH_SET_FS, proteus_worker_tls_table)
    mov rax, SYS_ARCH_PRCTL
    mov rdi, ARCH_SET_FS
    mov rsi, rdx
    syscall
    test rax, rax
    jnz .L_tls_init_done
    mov qword ptr [rip + proteus_tls_initialized], 1
.L_tls_init_done:
    mov rax, SCHEME_TRUE
    pop rbp
    ret

# -----------------------------------------------------------------------
# 1. Native Thread Stack Allocator
#    Returns allocated stack_top in %rax, or 0 on failure.
# -----------------------------------------------------------------------
    .globl proteus_alloc_thread_stack
    .type proteus_alloc_thread_stack, @function
    .p2align 4
proteus_alloc_thread_stack:
    push rbp
    mov rbp, rsp
    push rbx

    # SYS_mmap(0, THREAD_STACK_SIZE, PROT_READ|PROT_WRITE, MAP_ANON_PRIVATE, -1, 0)
    mov rax, SYS_MMAP
    xor rdi, rdi
    mov rsi, THREAD_STACK_SIZE
    mov rdx, PROT_READ_WRITE
    mov r10, MAP_ANON_PRIVATE
    mov r8, -1
    xor r9, r9
    syscall

    # Check for mmap error (rax < 0 or > -4096)
    cmp rax, -4096
    ja .L_mmap_fail

    mov rbx, rax                # rbx = stack_base

    # SYS_mprotect(stack_base, STACK_GUARD_SIZE, PROT_NONE) -> CWE-119 guard page
    mov rax, SYS_MPROTECT
    mov rdi, rbx
    mov rsi, STACK_GUARD_SIZE
    xor rdx, rdx                # PROT_NONE
    syscall

    # stack_top = stack_base + THREAD_STACK_SIZE
    lea rax, [rbx + THREAD_STACK_SIZE]
    pop rbx
    pop rbp
    ret

.L_mmap_fail:
    xor rax, rax
    pop rbx
    pop rbp
    ret

# -----------------------------------------------------------------------
# 2. Native Thread Spawn Primitive
#    Scheme: (%sys-spawn-thread proc arg)
#    rdi = proc (tagged Scheme closure or raw function pointer)
#    rsi = arg  (tagged Scheme object)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_spawn_thread
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_spawn_thread
    .type proteus_fn__pctsys_spawn_thread, @function
    .p2align 4
proteus_fn__pctsys_spawn_thread:
proteus_fn___lib_proteus_concurrency_thread___pctsys_spawn_thread:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push rbx
    push r15

    mov r13, rdi                # r13 = proc (preserve BEFORE any calls)
    mov r14, rsi                # r14 = arg  (preserve BEFORE any calls)

    # Ensure main thread has valid TLS (%fs_base)
    call proteus_init_worker_tls

    # Allocate 1MB stack with 4KB guard page
    call proteus_alloc_thread_stack
    test rax, rax
    jz .L_spawn_stack_fail

    mov rbx, rax                # rbx = stack_top
    and rbx, -16                # Ensure 16-byte alignment

    # Allocate unique thread worker slot (1..63), recycling exited slots (thread_state == 0, #1377)
    mov qword ptr [rip + proteus_thread_idx_mask], 63
    # Enter GC-safe parked state BEFORE acquiring proteus_gc_lock (prevents STW deadlock, CWE-833!)
    # Push r13 (proc) and r14 (arg) so STW GC relocates them if promoted while we wait.
    push r13
    push r14
    mov fs:[24], rsp
    mov fs:[48], r12
    mov qword ptr fs:[40], 2            # thread_state = parked (GC-safe)
    mfence
.L_spawn_lock_wait:
    cmp dword ptr [rip + proteus_stw_state], 0
    je .L_spawn_try_lock
    pause
    jmp .L_spawn_lock_wait
.L_spawn_try_lock:
    xor eax, eax
    mov ecx, 1
    lock cmpxchg dword ptr [rip + proteus_gc_lock], ecx
    jz .L_spawn_lock_ok
    pause
    jmp .L_spawn_lock_wait
.L_spawn_lock_ok:
    cmp dword ptr [rip + proteus_stw_state], 0
    je .L_spawn_lock_really_ok
    mov dword ptr [rip + proteus_gc_lock], 0
    jmp .L_spawn_lock_wait
.L_spawn_lock_really_ok:
    # Reload potentially GC-relocated r12, r14 (arg), r13 (proc)
    mov r12, fs:[48]
    pop r14
    pop r13
    # Find free worker slot 1..63 where thread_state (offset 40) == 0
    lea r8, [rip + proteus_worker_tls_table]
    mov r15, 1
.L_find_slot_loop:
    cmp r15, 64
    jae .L_spawn_limit_unlock_fail
    mov rax, r15
    shl rax, 6
    cmp qword ptr [r8 + rax + 40], 0
    je .L_found_slot
    inc r15
    jmp .L_find_slot_loop
.L_found_slot:
    # Keep proteus_thread_spawn_counter updated as high-water mark
    cmp r15, [rip + proteus_thread_spawn_counter]
    jbe .L_hwm_ok
    mov [rip + proteus_thread_spawn_counter], r15
.L_hwm_ok:
    # Check if generational GC mode (proteus_gc_state[88] == 1)
    lea rdx, [rip + proteus_gc_state]
    cmp qword ptr [rdx + 88], 1
    jne .L_spawn_legacy_arena

    # --- Generational GC Mode: TLAB + STW Activation (Issue #1377) ---
    cmp qword ptr [rip + proteus_mt_active], 0
    jne .L_spawn_mt_already_on
    # First child thread: transition main thread (Worker 0) into bounded TLAB!
    mov rax, [rdx + 0]                  # nursery_base
    mov rcx, [rdx + 8]                  # nursery_size
    add rcx, rax                        # nursery_end
    mov [rip + proteus_tlab_limit], rcx
    # cursor = align_up(max(r12, nursery_base), 4096), clamped <= nursery_end
    mov r9, r12
    cmp r9, rax
    cmovb r9, rax
    add r9, 4095
    and r9, -4096
    cmp r9, rcx
    cmova r9, rcx
    mov [rip + proteus_tlab_cursor], r9
    # Shrink Worker 0's tlab_limit to cursor so it never overlaps child TLABs
    mov [r8 + 8], rax                   # worker0.tlab_base = nursery_base
    mov [r8 + 16], r9                   # worker0.tlab_limit = cursor
    cmp qword ptr [r8 + 32], 0
    jne .L_w0_stack_ok
    mov rax, [rip + proteus_stack_base]
    mov [r8 + 32], rax
.L_w0_stack_ok:
    # Set default tlab_size = min(tlab_size or 256K, max(16K, nursery_size / 8))
    mov rax, [rdx + 8]
    shr rax, 3
    and rax, -4096
    cmp rax, 16384
    jae .L_ts_min_ok
    mov rax, 16384
.L_ts_min_ok:
    mov rcx, [rip + proteus_tlab_size]
    test rcx, rcx
    cmovz rcx, rax
    cmp rcx, rax
    cmova rcx, rax
    mov [rip + proteus_tlab_size], rcx
    mov qword ptr [rip + proteus_mt_active], 1
    mfence
.L_spawn_mt_already_on:
    # Give child empty TLAB (child_r12 = 0, tlab_base = 0, tlab_limit = 0).
    # Child's first allocation cleanly carves a disjoint TLAB via proteus_gc_collect.
    xor ecx, ecx
    jmp .L_spawn_setup_tls

.L_spawn_legacy_arena:
    # Non-generational (!gc none / dual-space): isolated 32MB per-thread arena
    mov rax, r15
    shl rax, 25                         # rax = worker_id * 32MB (0x02000000)
    mov rcx, [rdx]
    test rcx, rcx
    cmovz rcx, r12
    add rcx, rax                        # rcx = isolated child_r12
    mov rdx, rcx
    add rdx, 0x02000000
    cmp [rip + proteus_heap_limit], rdx
    jae .L_spawn_setup_tls
    mov [rip + proteus_heap_limit], rdx

.L_spawn_setup_tls:
    # Setup child TLS structure in proteus_worker_tls_table[child_worker_id * 64]
    lea r8, [rip + proteus_worker_tls_table]
    mov rax, r15
    shl rax, 6                          # 64 bytes per worker
    add r8, rax                         # r8 = &proteus_worker_tls_table[child_worker_id * 64]
    mov [r8 + 0], r15                   # worker_id at offset 0
    mov [r8 + 8], rcx                   # tlab_base (0 in gen mode, child_r12 in legacy)
    test rcx, rcx
    jz .L_child_tls_zero_lim
    lea rax, [rcx + 0x02000000]
    mov [r8 + 16], rax                  # legacy 32MB tlab_limit
    jmp .L_child_tls_lim_done
.L_child_tls_zero_lim:
    mov qword ptr [r8 + 16], 0          # gen mode: force TLAB refill on first alloc
.L_child_tls_lim_done:
    lea rsi, [rbx - 32]                 # child_sp = rbx - 32
    mov [r8 + 24], rsi                  # saved_rsp
    mov [r8 + 32], rbx                  # stack_top
    mov [r8 + 48], rcx                  # saved_r12
    mov qword ptr [r8 + 56], 1024       # safepoint budget counter (#1373)
    mov qword ptr [r8 + 40], 1          # thread_state = running
    mfence
    # Transition back to running while still holding proteus_gc_lock (no STW can be active!)
    mov qword ptr fs:[40], 1            # thread_state = running
    mfence
    mov dword ptr [rip + proteus_gc_lock], 0

    # Prepare child stack frame (32 bytes, maintains 16-byte alignment):
    #   [rbx - 8]  = stack_base (for cleanup)
    #   [rbx - 16] = child_r12 (0 in gen mode or legacy arena ptr)
    #   [rbx - 24] = arg
    #   [rbx - 32] = proc
    lea rdx, [rbx - THREAD_STACK_SIZE]  # stack_base
    mov [rbx - 8], rdx
    mov [rbx - 16], rcx
    mov [rbx - 24], r14
    mov [rbx - 32], r13

    # SYS_clone(flags, child_sp, parent_tid, child_tid, tls)
    mov rax, SYS_CLONE
    mov rdi, CLONE_THREAD_FLAGS
    # rsi is already child_sp
    xor rdx, rdx                        # parent_tidptr = 0
    xor r10, r10                        # child_tidptr = 0
    # r8 is child TLS block address passed via CLONE_SETTLS
    syscall

    test rax, rax
    js .L_clone_fail
    jz .L_child_thread_start

    # Parent thread: rax = child tid
    shl rax, 2                          # Convert tid to Scheme fixnum
    pop r15
    pop rbx
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

.L_spawn_limit_unlock_fail:
    mov qword ptr fs:[40], 1
    mfence
    mov dword ptr [rip + proteus_gc_lock], 0
    jmp .L_spawn_limit_fail

.L_child_thread_start:
    # -------------------------------------------------------------------
    # Child Thread Execution Engine
    # Stack layout at entry:
    #   [rsp]     = proc
    #   [rsp + 8] = arg
    #   [rsp + 16]= parent_r12
    #   [rsp + 24]= stack_base
    # -------------------------------------------------------------------
    pop r11                             # r11 = proc
    pop rdi                             # rdi = arg (1st argument in System V ABI)
    pop r12                             # r12 = live heap pointer restored
    pop rbx                             # rbx = stack_base (rsp is now 16-byte aligned!)

    # Check if proc is tagged pair/closure (low tag == 1)
    mov rax, r11
    and rax, 3
    cmp rax, 1
    jne .L_child_call_raw
    # Scheme closure: pass closure in r10, load entry address into r11
    mov r10, r11
    mov r11, [r10 - 1]
.L_child_call_raw:
    # System V ABI: before call, rsp % 16 == 0. Call pushes 8-byte ret addr.
    mov rax, 4                          # Arity: 1 argument tagged fixnum (1 << 2 = 4)
    call r11

    # Mark TLS slot stopped so STW GC never scans this exited stack (CWE-416)
    mov qword ptr fs:[8], 0
    mov qword ptr fs:[16], 0
    mov qword ptr fs:[24], 0
    mov qword ptr fs:[32], 0
    mov qword ptr fs:[48], 0
    mfence
    mov qword ptr fs:[40], 0

    # Clean exit via SYS_exit(0)
    mov rax, SYS_EXIT
    xor rdi, rdi
    syscall
    ud2

.L_clone_fail:
    # Mark TLS slot stopped & free allocated stack before returning
    mov qword ptr [r8 + 24], 0
    mov qword ptr [r8 + 32], 0
    mov qword ptr [r8 + 40], 0
    mov rdi, rbx
    sub rdi, THREAD_STACK_SIZE          # rdi = stack_base
    mov rsi, THREAD_STACK_SIZE          # rsi = length
    mov rax, SYS_MUNMAP
    syscall
    mov rax, -1
    shl rax, 2
    pop r15
    pop rbx
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

.L_spawn_limit_fail:
    # Max thread limit (64) reached: free stack and return -1 fixnum
    mov rdi, rbx
    sub rdi, THREAD_STACK_SIZE          # rdi = stack_base
    mov rsi, THREAD_STACK_SIZE          # rsi = length
    mov rax, SYS_MUNMAP
    syscall
    mov rax, -1
    shl rax, 2
    pop r15
    pop rbx
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

.L_spawn_stack_fail:
    mov rax, -2
    shl rax, 2
    pop r15
    pop rbx
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
    ret

# -----------------------------------------------------------------------
# 3. CPU Core Pinning Primitive
#    Scheme: (%sys-set-affinity! core-id)
#    rdi = core-id (tagged fixnum)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_set_affinity_excl
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_set_affinity_excl
    .type proteus_fn__pctsys_set_affinity_excl, @function
    .p2align 4
proteus_fn__pctsys_set_affinity_excl:
proteus_fn___lib_proteus_concurrency_thread___pctsys_set_affinity_excl:
    push rbp
    mov rbp, rsp
    sub rsp, 16

    sar rdi, 2                          # rdi = raw core-id
    cmp rdi, 0
    jl .L_affinity_invalid
    cmp rdi, 63
    jg .L_affinity_invalid

    # Build 64-bit cpu mask: 1 << core_id
    mov rcx, rdi
    mov rax, 1
    shl rax, cl
    mov [rsp], rax                      # cpu_set mask on stack
    mov qword ptr [rsp + 8], 0

    # SYS_sched_setaffinity(0, 8, &mask)
    mov rax, SYS_SCHED_SETAFFINITY
    xor rdi, rdi                        # 0 = calling thread
    mov rsi, 8                          # sizeof(cpu_set_t) = 8 bytes
    lea rdx, [rsp]                      # mask ptr
    syscall

    test rax, rax
    jnz .L_affinity_fail

    mov rax, SCHEME_TRUE                # Return #t
    add rsp, 16
    pop rbp
    ret

.L_affinity_invalid:
.L_affinity_fail:
    mov rax, SCHEME_FALSE               # Return #f
    add rsp, 16
    pop rbp
    ret

# -----------------------------------------------------------------------
# 4. Hardware Topology: Online CPU Count Primitive
#    Scheme: (%sys-online-cpu-count)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_online_cpu_count
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_online_cpu_count
    .type proteus_fn__pctsys_online_cpu_count, @function
    .p2align 4
proteus_fn__pctsys_online_cpu_count:
proteus_fn___lib_proteus_concurrency_thread___pctsys_online_cpu_count:
    mov rax, [rip + proteus_cached_online_cpus]
    test rax, rax
    jnz .L_popcnt_cached

    push rbp
    mov rbp, rsp
    sub rsp, 128                        # 1024-bit mask buffer

    # SYS_sched_getaffinity(0, 128, &mask)
    mov rax, SYS_SCHED_GETAFFINITY
    xor rdi, rdi                        # 0 = calling process
    mov rsi, 128
    mov rdx, rsp
    syscall

    test rax, rax
    js .L_getaff_fallback

    # Count set bits across returned buffer using POPCNT
    xor ecx, ecx                        # total count = 0
    xor r8, r8                          # byte index = 0
.L_popcnt_loop:
    cmp r8, rax
    jge .L_popcnt_done
    popcnt r9, [rsp + r8]
    add rcx, r9
    add r8, 8
    jmp .L_popcnt_loop

.L_popcnt_done:
    test rcx, rcx
    jnz .L_popcnt_store

.L_getaff_fallback:
    mov rcx, 1                          # Fallback to 1 core

.L_popcnt_store:
    mov [rip + proteus_cached_online_cpus], rcx
    mov rax, rcx
    shl rax, 2                          # Tag as Scheme Fixnum
    add rsp, 128
    pop rbp
    ret

.L_popcnt_cached:
    shl rax, 2                          # Tag as Scheme Fixnum
    ret

# -----------------------------------------------------------------------
# 4b. Hardware Topology: Current CPU Core and NUMA Node Primitive
#     Scheme: (%sys-getcpu-core), (%sys-getcpu-node)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_getcpu_core
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_getcpu_core
    .type proteus_fn__pctsys_getcpu_core, @function
    .p2align 4
proteus_fn__pctsys_getcpu_core:
proteus_fn___lib_proteus_concurrency_thread___pctsys_getcpu_core:
    push rbp
    mov rbp, rsp
    sub rsp, 16                         # space for cpu (rsp) and node (rsp+4)
    mov dword ptr [rsp], 0
    mov dword ptr [rsp + 4], 0
    mov rax, SYS_GETCPU
    lea rdi, [rsp]                      # cpup
    lea rsi, [rsp + 4]                  # nodep
    xor rdx, rdx                        # unused
    syscall
    test rax, rax
    jnz .L_getcpu_core_fail
    mov eax, [rsp]                      # raw core id
    shl rax, 2                          # fixnum tag
    add rsp, 16
    pop rbp
    ret
.L_getcpu_core_fail:
    xor rax, rax                        # fixnum 0
    add rsp, 16
    pop rbp
    ret

    .globl proteus_fn__pctsys_getcpu_node
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_getcpu_node
    .type proteus_fn__pctsys_getcpu_node, @function
    .p2align 4
proteus_fn__pctsys_getcpu_node:
proteus_fn___lib_proteus_concurrency_thread___pctsys_getcpu_node:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    mov dword ptr [rsp], 0
    mov dword ptr [rsp + 4], 0
    mov rax, SYS_GETCPU
    lea rdi, [rsp]
    lea rsi, [rsp + 4]
    xor rdx, rdx
    syscall
    test rax, rax
    jnz .L_getcpu_node_fail
    mov eax, [rsp + 4]                  # raw node id
    shl rax, 2                          # fixnum tag
    add rsp, 16
    pop rbp
    ret
.L_getcpu_node_fail:
    xor rax, rax                        # fixnum 0
    add rsp, 16
    pop rbp
    ret

# -----------------------------------------------------------------------
# 5. Thread Exit Primitive
#    Scheme: (%sys-thread-exit! code)
# -----------------------------------------------------------------------
    .globl proteus_fn__pctsys_thread_exit_excl
    .globl proteus_fn___lib_proteus_concurrency_thread___pctsys_thread_exit_excl
    .type proteus_fn__pctsys_thread_exit_excl, @function
    .p2align 4
proteus_fn__pctsys_thread_exit_excl:
proteus_fn___lib_proteus_concurrency_thread___pctsys_thread_exit_excl:
    # Mark TLS slot stopped so STW GC never scans this exited stack (CWE-416)
    mov qword ptr fs:[8], 0
    mov qword ptr fs:[16], 0
    mov qword ptr fs:[24], 0
    mov qword ptr fs:[32], 0
    mov qword ptr fs:[48], 0
    mfence
    mov qword ptr fs:[40], 0
    sar rdi, 2                          # rdi = exit code
    mov rax, SYS_EXIT
    syscall
    ud2

# -----------------------------------------------------------------------
# Static Data: Cached CPU count & Atomic Thread Spawn Counter
# -----------------------------------------------------------------------
    .data
    .p2align 3
    .globl proteus_cached_online_cpus
proteus_cached_online_cpus:
    .quad 0
    .globl proteus_thread_spawn_counter
proteus_thread_spawn_counter:
    .quad 0
    .globl proteus_thread_idx_mask
    .weak proteus_thread_idx_mask
proteus_thread_idx_mask:
    .quad 0
    .globl proteus_heap_limit
    .weak proteus_heap_limit
proteus_heap_limit:
    .quad 0
    .globl proteus_mt_active
    .weak proteus_mt_active
proteus_mt_active:
    .quad 0
    .globl proteus_tlab_cursor
    .weak proteus_tlab_cursor
proteus_tlab_cursor:
    .quad 0
    .globl proteus_tlab_limit
    .weak proteus_tlab_limit
proteus_tlab_limit:
    .quad 0
    .globl proteus_tlab_size
    .weak proteus_tlab_size
proteus_tlab_size:
    .quad 0
    .globl proteus_gc_lock
    .weak proteus_gc_lock
proteus_gc_lock:
    .quad 0
    .globl proteus_stw_state
    .weak proteus_stw_state
proteus_stw_state:
    .quad 0
    .globl proteus_gc_state
    .weak proteus_gc_state
proteus_gc_state:
    .zero 288
    .globl proteus_stack_base
    .weak proteus_stack_base
proteus_stack_base:
    .quad 0

# -----------------------------------------------------------------------
# Worker TLS Table (.bss) - 64 workers * 64 bytes
# -----------------------------------------------------------------------
    .bss
    .p2align 6
    .globl proteus_worker_tls_table
    .weak proteus_worker_tls_table
proteus_worker_tls_table:
    .zero 4096
    .globl proteus_tls_initialized
    .weak proteus_tls_initialized
proteus_tls_initialized:
    .quad 0

    .section .note.GNU-stack,"",@progbits
