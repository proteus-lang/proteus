#!/usr/bin/env bash
set -euo pipefail

# =======================================================================
# E2E Test: AArch64 Built-in Assembler & Zero-Toolchain Direct ELF64
# Issue #1143
# =======================================================================

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

PROTEUS="${PROTEUS:-bin/proteus}"
QEMU="${QEMU_AARCH64:-$(command -v qemu-aarch64 2>/dev/null || command -v qemu-aarch64-static 2>/dev/null || true)}"
READELF_ARM="${CROSS_READELF_AARCH64:-$(command -v aarch64-linux-gnu-readelf 2>/dev/null || command -v readelf 2>/dev/null || true)}"
CROSS_AS="${CROSS_AS_AARCH64:-$(command -v aarch64-linux-gnu-as 2>/dev/null || true)}"
OBJDUMP_ARM="${CROSS_OBJDUMP_AARCH64:-$(command -v aarch64-linux-gnu-objdump 2>/dev/null || true)}"

REL_DIR="build/test_aarch64_elf_e2e_$$"
mkdir -p "$REL_DIR"
trap 'rm -rf "$REL_DIR"' EXIT

echo "=== [E2E Test: AArch64 Built-in Assembler & Direct ELF64 (#1143)] ==="

# -----------------------------------------------------------------------
# Part A: Differential instruction encoding check vs aarch64-linux-gnu-as
# -----------------------------------------------------------------------
REQUIRE_ARM_TOOLS=0
if [ "${PROTEUS_REQUIRE_AARCH64_TOOLS:-0}" = "1" ] || [ "${CI:-false}" = "true" ]; then
    REQUIRE_ARM_TOOLS=1
fi
if [ "$REQUIRE_ARM_TOOLS" -eq 1 ] && { [ -z "$CROSS_AS" ] || [ -z "$OBJDUMP_ARM" ]; }; then
    echo "[FAIL] PROTEUS_REQUIRE_AARCH64_TOOLS/CI set, but aarch64-linux-gnu-as/objdump missing!" >&2
    exit 1
fi
if [ -n "$CROSS_AS" ] && [ -n "$OBJDUMP_ARM" ]; then
    echo "--- Part A: Differential instruction encoding vs aarch64-linux-gnu-as ---"
    DIFF_ASM="$REL_DIR/diff.s"
    cat > "$DIFF_ASM" << 'EOF'
    .text
    .globl _start
_start:
    nop
    mov x0, #42
    mov x1, #0
    mov x2, sp
    mov sp, x2
    add x0, x1, #8
    add x0, x1, x2, lsl #3
    adds x3, x1, x2
    sub sp, sp, #16
    subs x3, x1, x2
    cmp x0, #42
    cmp x0, x1
    neg x0, x1
    and w0, w0, #0xff
    and x0, x0, #~15
    orr x0, x0, x1
    eor x0, x0, x1
    lsl x0, x1, #3
    lsr x0, x1, #2
    asr x0, x1, #2
    mul x0, x1, x2
    msub x0, x1, x2, x3
    smulh x0, x1, x2
    sdiv x0, x1, x2
    udiv x0, x1, x2
    sxtb x0, w1
    sxth x0, w1
    sxtw x0, w1
    uxtb w0, w1
    uxth w0, w1
    cset x0, eq
    cset x1, vs
    stp x29, x30, [sp, #-16]!
    ldp x29, x30, [sp], #16
    str x0, [sp, #8]
    ldr x0, [sp, #8]
    strb w0, [x1], #1
    ldrb w0, [x1], #1
    ldrb w0, [x1, x2]
    strb wzr, [x1]
    dmb ish
    ldarb w9, [x9]
    casal x0, x1, [x9]
    mrs x1, tpidr_el0
    msr tpidr_el0, x1
    fadd d0, d1, d2
    fsub d0, d1, d2
    fmul d0, d1, d2
    fdiv d0, d1, d2
    fneg d0, d1
    fmov d0, d1
    fmov s0, s1
    fmov d0, x0
    fmov x0, d0
    fmov s0, w1
    fmov w0, s1
    fcmp d0, d1
    fcmp d0, #0.0
    fcvt d0, s1
    fcvt s0, d1
    scvtf d0, x0
    ucvtf d0, x0
    fcvtzs x0, d0
    fcvtzu x0, d0
    mvn x0, x1
    mvn w0, w1
    ldar x0, [x1]
    ldar w0, [x1]
    ldarh w0, [x1]
    stlr x0, [x1]
    stlr w0, [x1]
    stlrh w0, [x1]
    stlrb w0, [x1]
    ldaxr x0, [x1]
    ldaxr w0, [x1]
    ldaxrh w0, [x1]
    ldaxrb w0, [x1]
    stlxr w2, x0, [x1]
    stlxr w2, w0, [x1]
    stlxrh w2, w0, [x1]
    stlxrb w2, w0, [x1]
    clrex
    brk #0
    sub sp, sp, x11
    add sp, sp, x11
    movz x0, #0x1234, lsl #16
    movk x0, #0x5678, lsl #32
    movn x0, #0x000F, lsl #0
    str x0, [sp, #-16]!
    ldr x0, [sp], #16
    ldrsw x11, [x9, x10, lsl #2]
    svc #0
    ret
EOF
    "$CROSS_AS" -march=armv8.1-a "$DIFF_ASM" -o "$REL_DIR/diff_gnu.o"
    # Extract exact .text bytes from GNU as
    GNU_HEX="$("$OBJDUMP_ARM" -d "$REL_DIR/diff_gnu.o" | awk '/^[[:space:]]*[0-9a-f]+:/{print $2}')"
    # Assemble same file via Proteus built-in assembler using Scheme
    DIFF_SCM="$REL_DIR/diff_run.scm"
    cat build/compiler_passes.scm > "$DIFF_SCM"
    cat >> "$DIFF_SCM" << EOF
(let* ((lines (call-with-input-file "$DIFF_ASM"
                (lambda (p)
                  (let lp ((acc '()))
                    (let ((ln (read-line p)))
                      (if (eof-object? ln) (reverse acc) (lp (cons ln acc))))))))
       (res (assemble-aarch64-lines lines))
       (tbv (car res))
       (n (bytevector-length tbv)))
  (let lp ((i 0))
    (if (< i n)
        (begin
          (let ((w (elf64-get-u32-le tbv i)))
            (display (number->string w 16))
            (newline))
          (lp (+ i 4))))))
EOF
    PRO_HEX="$(${RUN_SCHEME:-gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I .} "$DIFF_SCM" 2>/dev/null || PYTHONPATH=. python3 -m ilisp "$DIFF_SCM" 2>/dev/null || true)"
    if [ -z "$PRO_HEX" ]; then
        echo "[FAIL] Part A differential assembler produced empty output!"
        exit 1
    fi
    DIFF_OUT="$(diff -u <(echo "$GNU_HEX" | tr 'A-F' 'a-f' | sed 's/^0*//;s/^$/0/') <(echo "$PRO_HEX" | tr 'A-F' 'a-f' | sed 's/^0*//;s/^$/0/') || true)"
    if [ -n "$DIFF_OUT" ]; then
        echo "[FAIL] Differential encoding mismatch vs aarch64-linux-gnu-as:"
        echo "$DIFF_OUT"
        echo "--- GNU objdump ---"
        "$OBJDUMP_ARM" -d "$REL_DIR/diff_gnu.o" | head -n 75
        exit 1
    fi
    COUNT="$(echo "$GNU_HEX" | wc -l)"
    echo "  [OK] $COUNT/$COUNT ARMv8.1-A instructions match aarch64-linux-gnu-as bit-for-bit!"
fi

# -----------------------------------------------------------------------
# Part B: Zero-toolchain Direct ELF64 QEMU Smoke Suite (9 core cases)
# -----------------------------------------------------------------------
echo "--- Part B: Zero-toolchain Direct ELF64 QEMU Smoke Suite (9 cases) ---"
if [ -z "$QEMU" ] || [ ! -x "$QEMU" ]; then
    if [ "$REQUIRE_ARM_TOOLS" -eq 1 ]; then
        echo "[FAIL] PROTEUS_REQUIRE_AARCH64_TOOLS/CI set, but qemu-aarch64 missing!" >&2
        exit 1
    fi
    echo "  [SKIP] qemu-aarch64 not installed"
    exit 0
fi

PASS=0
TOTAL=0
run_direct_case() {
    local name="$1"
    local code="$2"
    local exp_rc="$3"
    local exp_out="${4:-}"
    TOTAL=$((TOTAL + 1))
    local src="$REL_DIR/case_${TOTAL}.scm"
    local bin="$REL_DIR/case_${TOTAL}"
    local out="$REL_DIR/case_${TOTAL}.out"
    printf "%s\n" "$code" > "$src"

    "$PROTEUS" --target=aarch64 --target-elf -o "$bin" < "$src"

    if [ -n "$READELF_ARM" ]; then
        local hdr
        hdr="$("$READELF_ARM" -h "$bin")"
        echo "$hdr" | grep -q "AArch64" || { echo "[FAIL] $name: ELF not AArch64"; exit 1; }
        echo "$hdr" | grep -q "EXEC" || { echo "[FAIL] $name: ELF not ET_EXEC"; exit 1; }
    fi

    set +e
    timeout 30s "$QEMU" "$bin" > "$out" 2>&1
    local got_rc=$?
    set -e
    if [ "$got_rc" -ne "$exp_rc" ]; then
        echo "  [FAIL] $name: expected exit $exp_rc, got $got_rc"
        cat "$out"
        exit 1
    fi
    if [ -n "$exp_out" ]; then
        local got_out
        got_out="$(cat "$out")"
        if [ "$got_out" != "$exp_out" ]; then
            echo "  [FAIL] $name: expected stdout '$exp_out', got '$got_out'"
            exit 1
        fi
    fi
    echo "  [PASS] $name (exit=$got_rc)"
    PASS=$((PASS + 1))
}

run_direct_case "Arithmetic (+ 40 2)" "(+ 40 2)" 42
run_direct_case "Recursive Fibonacci (fib 10)" '
(define (fib n)
  (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)' 55
run_direct_case "Strings & Zero-libc write-string" '
(begin
  (write-string "Hello AArch64 Pure Scheme!\n")
  0)' 0 "Hello AArch64 Pure Scheme!"
run_direct_case "Higher-Order Closures & Capture" '
((lambda (x) ((lambda (y) (+ x y)) 12)) 30)' 42
run_direct_case "100k-iteration TCO Loop" '
(define (loop-test n acc)
  (if (= n 0) acc (loop-test (- n 1) (+ acc 1))))
(loop-test 100000 42)' 202
run_direct_case "write-char primitives & newline" '
(begin
  (write-char #\A) (write-char #\A) (write-char #\R)
  (write-char #\C) (write-char #\H) (write-char #\6)
  (write-char #\4) (write-char #\newline)
  0)' 0 "AARCH64"
run_direct_case "Exception Guard & Raise via TPIDR_EL0 TLS" '
(guard (ex ((eq? ex 99) 42) (else 0))
  (+ 10 20)
  (raise 99))' 42
run_direct_case "First-Class Continuation call/cc" '
(%raw-call/cc (lambda (k) (k 42) 100))' 42
run_direct_case "Nested Exception Guard & Handler Isolation" '
(guard (outer ((eq? outer 999) 0))
  (let ((res (guard (inner ((eq? inner 10) 42))
               (raise 10))))
    res))' 42

echo "  [OK] Part B direct ELF64 QEMU Smoke Suite: $PASS/$TOTAL passed (0 external as/ld!)"

# -----------------------------------------------------------------------
# Part C: EM_AARCH64 ET_REL + Built-in --ld + Mixed-Arch Rejection
# -----------------------------------------------------------------------
echo "--- Part C: EM_AARCH64 ET_REL, built-in --ld & mixed-arch rejection ---"
ARM_SRC="$REL_DIR/rel_main.scm"
ARM_OBJ="$REL_DIR/rel_main.o"
ARM_BIN="$REL_DIR/rel_main"
printf "(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (fib 10)\n" > "$ARM_SRC"
"$PROTEUS" --target=aarch64 -c -o "$ARM_OBJ" < "$ARM_SRC"
if [ -n "$READELF_ARM" ]; then
    OHDR="$("$READELF_ARM" -h "$ARM_OBJ")"
    echo "$OHDR" | grep -q "REL" || { echo "[FAIL] rel_main.o not ET_REL"; exit 1; }
    echo "$OHDR" | grep -q "AArch64" || { echo "[FAIL] rel_main.o not AArch64"; exit 1; }
fi
"$PROTEUS" --ld "$ARM_OBJ" -o "$ARM_BIN"
set +e
timeout 30s "$QEMU" "$ARM_BIN" >/dev/null 2>&1
LINK_RC=$?
set -e
if [ "$LINK_RC" -ne 55 ]; then
    echo "[FAIL] linked AArch64 ET_REL expected exit 55, got $LINK_RC"
    exit 1
fi
echo "  [OK] EM_AARCH64 ET_REL + built-in --ld -> QEMU exit 55"

# Mixed architecture rejection test (CWE-125/787)
X86_OBJ="$REL_DIR/x86.o"
"$PROTEUS" --target=obj --nostdlib -o "$X86_OBJ" < "$ARM_SRC"
set +e
"$PROTEUS" --ld "$X86_OBJ" "$ARM_OBJ" -o "$REL_DIR/mixed" 2>"$REL_DIR/mixed.err"
MIX_RC=$?
set -e
if [ "$MIX_RC" -eq 0 ]; then
    echo "[FAIL] mixed-architecture link unexpectedly succeeded!"
    exit 1
fi
echo "  [OK] mixed x86-64/AArch64 link rejected (exit=$MIX_RC)"

# -----------------------------------------------------------------------
# Part D: Phase B3 QEMU Execution (Switch JT, Atomics, Bitcast, Not, Alloca, .weak/.set)
# -----------------------------------------------------------------------
echo "--- Part D: Phase B3 QEMU Execution (switch JT, atomics, bitcast, alloca, .weak/.set) ---"
B3_ASM="$REL_DIR/b3_runtime.s"
cat > "$B3_ASM" << 'EOF'
    .text
    .globl _start
    .globl real_helper
    .weak weak_alias
    .set weak_alias, real_helper

real_helper:
    mvn x0, x0
    mvn x0, x0
    ret

dispatch_jt:
    cmp x0, #5
    b.hi .L_sw_def
    adrp x9, .L_arm_jt_d
    add x9, x9, :lo12:.L_arm_jt_d
    ldrsw x11, [x9, x0, lsl #2]
    add x9, x9, x11
    br x9
.L_sw_0:
    mov x0, #10
    ret
.L_sw_1:
    mov x0, #20
    ret
.L_sw_2:
    mov x0, #30
    ret
.L_sw_3:
    mov x0, #40
    ret
.L_sw_4:
    mov x0, #50
    ret
.L_sw_5:
    mov x0, #60
    ret
.L_sw_def:
    mov x0, #0
    ret

_start:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    // 1. Switch jump table (dispatch_jt(2) == 30)
    mov x0, #2
    bl dispatch_jt
    mov x19, x0
    // 2. .weak/.set alias + double mvn (30 -> 30)
    mov x0, x19
    bl weak_alias
    mov x19, x0
    // 3. Bitcast roundtrip (fmov d0, x0 / fmov x0, d0)
    fmov d0, x19
    fmov x19, d0
    // 4. Atomics: stlr / ldar / ldaxr+stlxr fetch-add (+12 -> 42)
    adrp x14, b3_slot
    add x14, x14, :lo12:b3_slot
    stlr x19, [x14]
    ldar x20, [x14]
    mov x10, #12
.L_b3_fa:
    ldaxr x9, [x14]
    add x11, x9, x10
    stlxr w12, x11, [x14]
    cbnz w12, .L_b3_fa
    ldar x20, [x14]
    // 5. Dynamic 16B-aligned alloca via extended sub sp, sp, x11
    mov x11, #21
    adds x11, x11, #15
    b.cc .L_b3_alloca_ok
    brk #0
.L_b3_alloca_ok:
    and x11, x11, #~15
    sub sp, sp, x11
    str x20, [sp]
    ldr x0, [sp]
    mov sp, x29
    ldp x29, x30, [sp], #16
    mov x8, #93
    svc #0

    .section .rodata
    .p2align 2
.L_arm_jt_d:
    .word .L_sw_0 - .L_arm_jt_d
    .word .L_sw_1 - .L_arm_jt_d
    .word .L_sw_2 - .L_arm_jt_d
    .word .L_sw_3 - .L_arm_jt_d
    .word .L_sw_4 - .L_arm_jt_d
    .word .L_sw_5 - .L_arm_jt_d

    .section .data
    .p2align 3
b3_slot:
    .xword 0
EOF

B3_SCM="$REL_DIR/b3_build.scm"
cat build/compiler_passes.scm > "$B3_SCM"
cat >> "$B3_SCM" << EOF
(let* ((lines (call-with-input-file "$B3_ASM"
                (lambda (p)
                  (let lp ((acc '()))
                    (let ((ln (read-line p)))
                      (if (eof-object? ln) (reverse acc) (lp (cons ln acc))))))))
       (elf-bv (assemble-and-build-aarch64-elf lines))
       (obj-bv (assemble-and-build-aarch64-elf-obj lines)))
  (elf64-write-binary-file! "$REL_DIR/b3_direct" elf-bv)
  (sys-chmod "$REL_DIR/b3_direct" 493)
  (elf64-write-binary-file! "$REL_DIR/b3_rel.o" obj-bv))
EOF
${RUN_SCHEME:-gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I .} "$B3_SCM"

set +e
timeout 30s "$QEMU" "$REL_DIR/b3_direct" >/dev/null 2>&1
B3_DIR_RC=$?
set -e
if [ "$B3_DIR_RC" -ne 42 ]; then
    echo "[FAIL] Part D direct ELF64 expected exit 42, got $B3_DIR_RC"
    exit 1
fi
echo "  [OK] Part D direct ELF64 (switch JT + .weak/.set + bitcast + atomics + alloca) -> QEMU exit 42"

"$PROTEUS" --ld "$REL_DIR/b3_rel.o" -o "$REL_DIR/b3_linked"
set +e
timeout 30s "$QEMU" "$REL_DIR/b3_linked" >/dev/null 2>&1
B3_LNK_RC=$?
set -e
if [ "$B3_LNK_RC" -ne 42 ]; then
    echo "[FAIL] Part D ET_REL + --ld expected exit 42, got $B3_LNK_RC"
    exit 1
fi
echo "  [OK] Part D ET_REL + built-in --ld (R_AARCH64_PREL32) -> QEMU exit 42"

if [ -n "$CROSS_AS" ] && [ -n "$(command -v aarch64-linux-gnu-ld 2>/dev/null || true)" ]; then
    "$CROSS_AS" -march=armv8.1-a "$B3_ASM" -o "$REL_DIR/b3_gnu.o"
    aarch64-linux-gnu-ld -static "$REL_DIR/b3_gnu.o" -o "$REL_DIR/b3_gnu"
    set +e
    timeout 30s "$QEMU" "$REL_DIR/b3_gnu" >/dev/null 2>&1
    B3_GNU_RC=$?
    set -e
    if [ "$B3_GNU_RC" -ne 42 ]; then
        echo "[FAIL] Part D GNU as/ld expected exit 42, got $B3_GNU_RC"
        exit 1
    fi
    echo "  [OK] Part D GNU aarch64-linux-gnu-as/ld parity -> QEMU exit 42"
fi

echo "[PASS] AArch64 Built-in Assembler & Direct ELF64 E2E passed!"
