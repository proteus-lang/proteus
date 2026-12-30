#!/usr/bin/env bash
# ==============================================================================
# AArch64 Backend Parity E2E Suite (Issue #1330):
#   [1/5] -fPIC shared library (.so), GOT relocs, 0 TEXTREL, qemu-aarch64 run
#   [2/5] ELF TLS (non-PIC TLSLE exe + -fPIC TLSDESC .so, 0 TEXTREL)
#   [3/5] Computed Goto (%blockaddr / %indirect-br) non-PIC & -fPIC .so
#   [4/5] NEON 128-bit SIMD (%v128-* -> v0..v31 / q0..q31) encode + qemu run
#   [5/5] Peephole rules (madd/msub, ext, adrp+add, wide ldp/stp), DAG sched,
#         and CWE-125 Fail-Closed reloc range/alignment checks
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"
RUN_SCHEME="${RUN_SCHEME:-$PROTEUS_DIR/bin/proteus}"
AARCH64_CC="${PROTEUS_AARCH64_CC:-aarch64-linux-gnu-gcc}"
AARCH64_AS="${PROTEUS_AARCH64_AS:-aarch64-linux-gnu-as}"
AARCH64_LD="${PROTEUS_AARCH64_LD:-aarch64-linux-gnu-ld}"
AARCH64_OBJDUMP="${PROTEUS_AARCH64_OBJDUMP:-aarch64-linux-gnu-objdump}"
QEMU_AARCH64="${QEMU_AARCH64:-qemu-aarch64}"
QEMU_SYSROOT="${QEMU_SYSROOT:-/usr/aarch64-linux-gnu}"

TMP_DIR="$(mktemp -d /tmp/proteus_arm64_parity.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$label ($actual)"
    else
        fail "$label expected=[$expected] actual=[$actual]"
    fi
}

check_zero_textrel() {
    local label="$1" so="$2"
    if readelf -d "$so" | grep -q "TEXTREL"; then
        fail "$label has forbidden TEXTREL"
    else
        pass "$label has 0 TEXTREL"
    fi
}

run_qemu() {
    local bin="$1"
    shift || true
    timeout 30 "$QEMU_AARCH64" -L "$QEMU_SYSROOT" "$bin" "$@"
}

run_qemu_rc() {
    local bin="$1"
    local rc=0
    timeout 30 "$QEMU_AARCH64" -L "$QEMU_SYSROOT" "$bin" >/dev/null || rc=$?
    echo "$rc"
}

link_so() {
    local out="$1"; shift
    "$AARCH64_LD" -shared -o "$out" "$@"
}

echo "======================================================================"
echo " AArch64 Backend Parity E2E Suite (Issue #1330)"
echo "======================================================================"

if ! command -v "$AARCH64_LD" >/dev/null 2>&1 || ! command -v "$QEMU_AARCH64" >/dev/null 2>&1; then
    echo "  [SKIP] aarch64-linux-gnu-ld or qemu-aarch64 not available"
    exit 0
fi

# Note: In containers without libc6-dev-arm64-cross (crti.o), we verify .so via
# aarch64-linux-gnu-ld -shared (zero libc!) and execute via freestanding _start
# harnesses (using AArch64 svc #0 exit=93 / write=64) under qemu-aarch64.

echo "--- [1/5] -fPIC shared library (.so), GOT relocs, 0 TEXTREL ---"
cat > "$TMP_DIR/demo.c" <<'EOF'
#include <stdint.h>
int64_t g_acc = 10;
int64_t demo_add(int64_t x) {
    g_acc += x;
    return g_acc;
}
int64_t demo_mac(int64_t a, int64_t b, int64_t c) {
    return a * b + c;
}
int64_t demo_fnptr(int64_t x) {
    int64_t (*fp)(int64_t) = demo_add;
    return fp(x);
}
EOF

"$PROTEUS_CC" --target=aarch64 -fPIC -c -o "$TMP_DIR/demo.o" "$TMP_DIR/demo.c"
if readelf -rW "$TMP_DIR/demo.o" | grep -q "R_AARCH64_ADR_GOT_PAGE" &&
   readelf -rW "$TMP_DIR/demo.o" | grep -q "R_AARCH64_LD64_GOT_LO12_NC"; then
    pass "demo.o emits GOT relocations (311/312)"
else
    fail "demo.o missing R_AARCH64_ADR_GOT_PAGE/LD64_GOT_LO12_NC"
    readelf -rW "$TMP_DIR/demo.o" >&2
fi
link_so "$TMP_DIR/libdemo.so" "$TMP_DIR/demo.o"
check_eq "libdemo.so EM_AARCH64" "AArch64" "$(readelf -h "$TMP_DIR/libdemo.so" | awk '/Machine:/ {print $2}')"
check_eq "libdemo.so ET_DYN" "DYN" "$(readelf -h "$TMP_DIR/libdemo.so" | awk '/Type:/ {print $2}')"
check_zero_textrel "libdemo.so" "$TMP_DIR/libdemo.so"

cat > "$TMP_DIR/demo_drv.s" <<'EOF'
    .text
    .globl _start
_start:
    mov x0, #5
    bl demo_add         // r1 = 15
    mov x19, x0
    mov x0, #7
    bl demo_fnptr       // r2 = 22
    add x19, x19, x0    // 37
    mov x0, #6
    mov x1, #7
    mov x2, #1
    bl demo_mac         // r3 = 43
    add x0, x19, x0     // 80
    mov x8, #93
    svc #0
EOF
"$AARCH64_AS" -o "$TMP_DIR/demo_drv.o" "$TMP_DIR/demo_drv.s"
"$AARCH64_LD" -dynamic-linker /lib/ld-linux-aarch64.so.1 -rpath "$TMP_DIR" -o "$TMP_DIR/demo_main" "$TMP_DIR/demo_drv.o" "$TMP_DIR/libdemo.so"
check_eq "qemu libdemo.so execution (15+22+43=80)" "80" "$(run_qemu_rc "$TMP_DIR/demo_main")"

echo "--- [2/5] ELF TLS (TLSLE executable & -fPIC TLSDESC .so) ---"
cat > "$TMP_DIR/tls_lib.c" <<'EOF'
#include <stdint.h>
_Thread_local int64_t tls_init = 40;
_Thread_local int64_t tls_zero;
int64_t tls_step(int64_t d) {
    tls_init += d;
    tls_zero += 3;
    return tls_init + tls_zero;
}
EOF
cat > "$TMP_DIR/tls_exe.c" <<'EOF'
#include <stdint.h>
_Thread_local int64_t tls_e_init = 100;
_Thread_local int64_t tls_e_zero;
int64_t tls_exe_run(void) {
    tls_e_init += 23;
    tls_e_zero += 7;
    return tls_e_init + tls_e_zero;
}
EOF

"$PROTEUS_CC" --target=aarch64 -c -o "$TMP_DIR/tls_exe.o" "$TMP_DIR/tls_exe.c"
if readelf -rW "$TMP_DIR/tls_exe.o" | grep -q "R_AARCH64_TLSLE_ADD_TPREL_HI12" &&
   readelf -rW "$TMP_DIR/tls_exe.o" | grep -q "R_AARCH64_TLSLE_ADD_TPREL_LO12_NC"; then
    pass "tls_exe.o emits TLSLE relocs (549/551)"
else
    fail "tls_exe.o missing TLSLE relocs"
    readelf -rW "$TMP_DIR/tls_exe.o" >&2
fi
cat > "$TMP_DIR/tls_exe_drv.s" <<'EOF'
    .bss
    .align 4
fake_tcb:
    .space 256
    .text
    .globl _start
_start:
    // Set tpidr_el0 to a valid writable TCB+TLS block (static no-libc executable)
    // AArch64 ELF TLS Variant I places .tdata at tpidr_el0 + 16; seed tls_e_init = 100.
    adrp x9, fake_tcb
    add x9, x9, :lo12:fake_tcb
    mov x10, #100
    str x10, [x9, #16]
    msr tpidr_el0, x9
    bl tls_exe_run      // 123 + 7 = 130
    mov x8, #93
    svc #0
EOF
"$AARCH64_AS" -o "$TMP_DIR/tls_exe_drv.o" "$TMP_DIR/tls_exe_drv.s"
"$AARCH64_LD" -static -o "$TMP_DIR/tls_exe" "$TMP_DIR/tls_exe_drv.o" "$TMP_DIR/tls_exe.o"
check_eq "qemu TLSLE exe execution (123+7=130)" "130" "$(run_qemu_rc "$TMP_DIR/tls_exe")"

"$PROTEUS_CC" --target=aarch64 -fPIC -c -o "$TMP_DIR/tls_lib.o" "$TMP_DIR/tls_lib.c"
if readelf -rW "$TMP_DIR/tls_lib.o" | grep -q "R_AARCH64_TLSDESC_ADR_PAGE21" &&
   readelf -rW "$TMP_DIR/tls_lib.o" | grep -q "R_AARCH64_TLSDESC_CALL"; then
    pass "tls_lib.o emits TLSDESC relocs (562/563/564/569)"
else
    fail "tls_lib.o missing TLSDESC relocs"
    readelf -rW "$TMP_DIR/tls_lib.o" >&2
fi
link_so "$TMP_DIR/libtlsdemo.so" "$TMP_DIR/tls_lib.o"
check_zero_textrel "libtlsdemo.so" "$TMP_DIR/libtlsdemo.so"
cat > "$TMP_DIR/tls_drv.s" <<'EOF'
    .text
    .globl _start
_start:
    // Dynamic loader initializes TPIDR_EL0 via PT_TLS + TLSDESC!
    mov x0, #2
    bl tls_step         // 42 + 3 = 45
    mov x19, x0
    mov x0, #5
    bl tls_step         // 47 + 6 = 53
    add x0, x19, x0     // 98
    mov x8, #93
    svc #0
EOF
"$AARCH64_AS" -o "$TMP_DIR/tls_drv.o" "$TMP_DIR/tls_drv.s"
"$AARCH64_LD" -dynamic-linker /lib/ld-linux-aarch64.so.1 -rpath "$TMP_DIR" -o "$TMP_DIR/tls_main" "$TMP_DIR/tls_drv.o" "$TMP_DIR/libtlsdemo.so" "$QEMU_SYSROOT/lib/libc.so.6"
check_eq "qemu TLSDESC .so execution (45+53=98)" "98" "$(run_qemu_rc "$TMP_DIR/tls_main")"

echo "--- [3/5] Computed Goto (%blockaddr / %indirect-br) ---"
cat > "$TMP_DIR/cgoto.c" <<'EOF'
#include <stdint.h>
int64_t cgoto_eval(const int64_t *ops, int64_t n) {
    static void *jt[3];
    int64_t i = 0, acc = 10;
    jt[0] = &&op_add;
    jt[1] = &&op_mul;
    jt[2] = &&op_done;
    goto *jt[ops[i]];
op_add:
    acc += 5;
    i++;
    if (i >= n) goto op_done;
    goto *jt[ops[i]];
op_mul:
    acc *= 3;
    i++;
    if (i >= n) goto op_done;
    goto *jt[ops[i]];
op_done:
    return acc;
}
EOF
"$PROTEUS_CC" --target=aarch64 -fPIC -c -o "$TMP_DIR/cgoto_pic.o" "$TMP_DIR/cgoto.c"
link_so "$TMP_DIR/libcgoto.so" "$TMP_DIR/cgoto_pic.o"
check_zero_textrel "libcgoto.so" "$TMP_DIR/libcgoto.so"
cat > "$TMP_DIR/cgoto_drv.s" <<'EOF'
    .data
    .align 3
ops_arr:
    .quad 0, 1, 0, 2
    .text
    .globl _start
_start:
    adrp x0, ops_arr
    add x0, x0, :lo12:ops_arr
    mov x1, #4
    bl cgoto_eval       // ((10+5)*3)+5 = 50
    mov x8, #93
    svc #0
EOF
"$AARCH64_AS" -o "$TMP_DIR/cgoto_drv.o" "$TMP_DIR/cgoto_drv.s"
"$AARCH64_LD" -dynamic-linker /lib/ld-linux-aarch64.so.1 -rpath "$TMP_DIR" -o "$TMP_DIR/cgoto_main" "$TMP_DIR/cgoto_drv.o" "$TMP_DIR/libcgoto.so"
check_eq "qemu computed-goto .so execution" "50" "$(run_qemu_rc "$TMP_DIR/cgoto_main")"

"$PROTEUS_CC" --target=aarch64 -c -o "$TMP_DIR/cgoto_nopic.o" "$TMP_DIR/cgoto.c"
"$AARCH64_LD" -static -o "$TMP_DIR/cgoto_exe" "$TMP_DIR/cgoto_drv.o" "$TMP_DIR/cgoto_nopic.o"
check_eq "qemu computed-goto exe execution" "50" "$(run_qemu_rc "$TMP_DIR/cgoto_exe")"

echo "--- [4/5] NEON 128-bit SIMD (v0..v31 / q0..q31) ---"
cat > "$TMP_DIR/neon_check.scm" <<'EOF'
(let* ((neon-fn
        '(%lir-function neon_add_f64x2 (a b out)
           (frame-size 32)
           (lang c99)
           (body
             (%vload-128 %f0 %arg0 0)
             (%vload-128 %f1 %arg1 0)
             (%vadd-f64x2 %f0 %f1)
             (%vstore-128 %arg2 0 %f0)
             (%vload-128 %f2 %arg0 16)
             (%vload-128 %f3 %arg1 16)
             (%vadd-i32x4 %f2 %f3)
             (%vstore-128 %arg2 16 %f2)
             (%vsplat-i32x4 %f4 7)
             (%vsub-i32x4 %f2 %f4)
             (%vstore-128 %arg2 32 %f2)
             (%vload-128 %f5 %arg0 0)
             (%vload-128 %f6 %arg1 0)
             (%vmul-f64x2 %f5 %f6)
             (%vstore-128 %arg2 48 %f5)
             (%mov %ret 0)
             (%return %ret))))
       (prog (lir-make-program '() '() '() (list neon-fn)
                               '(%lir-main (frame-size 16) (body (%mov %ret 0) (%return %ret)))
                               '()))
       (obj-bv (build-aarch64-elf-obj prog 'c-tu)))
  (elf64-write-binary-file! "$TMP_DIR/neon.o" obj-bv))
EOF
cat "$PROTEUS_DIR/build/compiler_passes.scm" "$TMP_DIR/neon_check.scm" > "$TMP_DIR/neon_runner.scm"
sed -i "s|\$TMP_DIR/neon.o|$TMP_DIR/neon.o|g" "$TMP_DIR/neon_runner.scm"
$RUN_SCHEME "$TMP_DIR/neon_runner.scm"
if "$AARCH64_OBJDUMP" -d "$TMP_DIR/neon.o" | grep -q "ldr[[:space:]]*q" &&
   "$AARCH64_OBJDUMP" -d "$TMP_DIR/neon.o" | grep -q "fadd[[:space:]]*v0.2d" &&
   "$AARCH64_OBJDUMP" -d "$TMP_DIR/neon.o" | grep -q "add[[:space:]]*v2.4s" &&
   "$AARCH64_OBJDUMP" -d "$TMP_DIR/neon.o" | grep -q "dup[[:space:]]*v4.4s"; then
    pass "neon.o emits real NEON q/v instructions"
else
    fail "neon.o missing expected NEON instructions"
    "$AARCH64_OBJDUMP" -d "$TMP_DIR/neon.o" >&2
fi
cat > "$TMP_DIR/neon_drv.s" <<'EOF'
    .data
    .align 4
in_a:
    .double 1.5, 2.25
    .word 10, 20, 30, 40
in_b:
    .double 3.5, 4.75
    .word 1, 2, 3, 4
    .bss
    .align 4
out_buf:
    .space 64
    .text
    .globl _start
_start:
    adrp x0, in_a
    add x0, x0, :lo12:in_a
    adrp x1, in_b
    add x1, x1, :lo12:in_b
    adrp x2, out_buf
    add x2, x2, :lo12:out_buf
    bl neon_add_f64x2
    // Verify:
    //   out[0..15]  = {5.0, 7.0}
    //   out[16..31] = {11, 22, 33, 44} (sum = 110)
    //   out[32..47] = {4, 15, 26, 37}  (sum = 82)
    //   out[48..63] = {5.25, 10.6875}
    adrp x9, out_buf
    add x9, x9, :lo12:out_buf
    ldr w10, [x9, #16]
    ldr w11, [x9, #20]
    add w10, w10, w11
    ldr w11, [x9, #24]
    add w10, w10, w11
    ldr w11, [x9, #28]
    add w10, w10, w11   // 110
    cmp w10, #110
    b.ne .L_fail
    ldr w10, [x9, #32]
    ldr w11, [x9, #36]
    add w10, w10, w11
    ldr w11, [x9, #40]
    add w10, w10, w11
    ldr w11, [x9, #44]
    add w10, w10, w11   // 82
    cmp w10, #82
    b.ne .L_fail
    // f64 check: 5.0 + 7.0 + 5.25 + 10.6875 = 27.9375 -> fcvtzs = 27
    ldr d0, [x9, #0]
    ldr d1, [x9, #8]
    fadd d0, d0, d1
    ldr d1, [x9, #48]
    fadd d0, d0, d1
    ldr d1, [x9, #56]
    fadd d0, d0, d1
    fcvtzs x0, d0
    cmp x0, #27
    b.ne .L_fail
    mov x0, #42
    mov x8, #93
    svc #0
.L_fail:
    mov x0, #1
    mov x8, #93
    svc #0
EOF
"$AARCH64_AS" -o "$TMP_DIR/neon_drv.o" "$TMP_DIR/neon_drv.s"
"$AARCH64_LD" -static -o "$TMP_DIR/neon_main" "$TMP_DIR/neon_drv.o" "$TMP_DIR/neon.o"
check_eq "qemu NEON 128-bit execution (all lanes OK)" "42" "$(run_qemu_rc "$TMP_DIR/neon_main")"

echo "--- [5/5] Peephole, DAG scheduler & CWE-125 reloc guards ---"
cat > "$TMP_DIR/peep_check.scm" <<'EOF'
(define (p-assert name ok)
  (if ok
      (begin (display "  [PASS] ") (display name) (newline))
      (begin (display "  [FAIL] ") (display name) (newline) (error "peep_check failed" name))))

(let* ((raw '((mul x0 x1 x2)
              (add x0 x3 x0)
              (mul x4 x5 x6)
              (sub x4 x7 x4)
              (ldrb w8 (%mem x10 0))
              (uxtb w8 w8)
              (ldrh w11 (%mem x10 4))
              (and w11 w11 65535)
              (movz x12 0)
              (movk x12 42 16)
              (adrp x9 g_sym)
              (add-lo12 x9 x9 g_sym)
              (ldr x13 (%mem x9 0))
              (mov x9 0)
              (str x1 (%mem x10 16))
              (add x14 x15 x16)
              (str x2 (%mem x10 24))
              (ret)))
       (opt (aarch64-peephole-insts raw))
       (sched (aarch64-dag-schedule-insts opt)))
  (display "  [BENCH] AArch64 peephole insts: ") (display (length opt))
  (display " vs raw: ") (display (length raw)) (newline)
  (p-assert "peephole reduces inst count" (< (length opt) (length raw)))
  (p-assert "madd fused" (if (assq 'madd opt) #t #f))
  (p-assert "msub fused" (if (assq 'msub opt) #t #f))
  (p-assert "uxtb after ldrb removed" (not (assq 'uxtb opt)))
  (p-assert "and 65535 after ldrh removed" (not (assq 'and opt)))
  (p-assert "movz 0 + movk folded" (and (not (assq 'movk opt)) (if (assq 'movz opt) #t #f)))
  (p-assert "adrp+add-lo12 folded" (not (assq 'add-lo12 opt)))
  (p-assert "wide str->stp paired" (if (assq 'stp opt) #t #f))
  (p-assert "DAG scheduler preserves length" (= (length sched) (length opt))))
EOF
cat "$PROTEUS_DIR/build/compiler_passes.scm" "$TMP_DIR/peep_check.scm" > "$TMP_DIR/peep_runner.scm"
if $RUN_SCHEME "$TMP_DIR/peep_runner.scm"; then
    pass "peephole & DAG scheduler checks"
else
    fail "peephole/DAG checks failed"
fi

check_cwe125_reject() {
    local label="$1" expr="$2"
    cat "$PROTEUS_DIR/build/compiler_passes.scm" > "$TMP_DIR/cwe_runner.scm"
    printf '%s\n' "$expr" >> "$TMP_DIR/cwe_runner.scm"
    local out
    set +e
    out="$($RUN_SCHEME "$TMP_DIR/cwe_runner.scm" 2>&1)"
    local rc=$?
    set -e
    if [ "$rc" -ne 0 ] && echo "$out" | grep -qE "CWE-(125|190/681)"; then
        pass "$label"
    else
        fail "$label (rc=$rc out=$out)"
    fi
}
check_cwe125_reject "CWE-125 GOT_LO12 misaligned rejected" "(arm64-patch-reloc-word 0 312 4 0 0)"
check_cwe125_reject "CWE-125 LDST128 misaligned rejected" "(arm64-patch-reloc-word 0 299 8 0 0)"
check_cwe125_reject "CWE-125 TLSLE_HI12 overflow rejected" "(arm64-patch-reloc-word 0 549 16777216 0 0)"
check_cwe125_reject "CWE-125 ADR_GOT_PAGE out-of-range rejected" "(arm64-patch-reloc-word 0 311 8589934592 0 0)"

echo "======================================================================"
echo " PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
