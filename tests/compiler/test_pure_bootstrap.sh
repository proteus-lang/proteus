#!/usr/bin/env bash
# ==============================================================================
# Proteus Pure Self-Contained Bootstrap & Toolchain Isolation Test Suite
# Conforms to DSN-33 Architecture Specification & Issue #617
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
BUILD_DIR="$PROTEUS_DIR/build/test_pure_bootstrap"
STUBS_DIR="$BUILD_DIR/isolated_stubs"
COMPILER="$PROTEUS_DIR/bin/proteus-boot"

mkdir -p "$BUILD_DIR" "$STUBS_DIR"

echo "========================================================================"
echo " Starting Pure Self-Contained Bootstrap Isolation Suite (#617 / #995)"
echo " Environment: gcc, clang, as, ld, objcopy, strip, ar, python, python3, gosh"
echo "              completely masked by exit-99 shadow stubs BEFORE any build"
echo "========================================================================"

if [ ! -x "$COMPILER" ]; then
    echo "FATAL: Bootstrap seed compiler $COMPILER not found!" >&2
    exit 1
fi

PASS_COUNT=0
TOTAL_COUNT=0

# ------------------------------------------------------------------------------
# 1. Setup Shadow Stubs (Exit code 99 upon invocation) BEFORE any build
# ------------------------------------------------------------------------------
create_failing_stub() {
    local tool_name="$1"
    local stub_path="$STUBS_DIR/$tool_name"
    cat <<EOF > "$stub_path"
#!/bin/sh
echo "FATAL: Host external tool '$tool_name' was unexpectedly invoked in pure bootstrap mode!" >&2
exit 99
EOF
    chmod +x "$stub_path"
}

MASKED_TOOLS="gcc clang as ld objcopy strip ar python python3 gosh"
for tool in $MASKED_TOOLS; do
    create_failing_stub "$tool"
done

# Prepend stubs directory to PATH to completely mask external toolchains
ORIGINAL_PATH="$PATH"
export PATH="$STUBS_DIR:$PATH"

# ------------------------------------------------------------------------------
# 2. Verify Stub Masking
# ------------------------------------------------------------------------------
echo "--- Step 1: Verifying Host Toolchain Shadowing (10 tools) ---"
for tool in $MASKED_TOOLS; do
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    set +e
    "$tool" >/dev/null 2>&1
    tool_rc=$?
    set -e
    if [ "$tool_rc" -ne 99 ]; then
        echo "  [FAIL] Tool '$tool' was not properly masked (exit code: $tool_rc, expected 99)"
        exit 1
    fi
    PASS_COUNT=$((PASS_COUNT + 1))
    printf "  \033[32m[PASS]\033[0m Shadow stub verified for '%s' (exited with code 99)\n" "$tool"
done

# ------------------------------------------------------------------------------
# 3. Direct-to-ELF Mode Isolation Verification
# ------------------------------------------------------------------------------
echo "--- Step 2: Direct-to-ELF (--target-elf) Zero-Host-Tool Verification ---"
if [ ! -s "$PROTEUS_DIR/build/proteus_stdlib_gc.o" ]; then
    BOOTSTRAP_PURE=1 USE_BUILTIN_TOOLS=1 make -C "$PROTEUS_DIR" build/proteus_stdlib_gc.o
fi
TOTAL_COUNT=$((TOTAL_COUNT + 1))
TEST1_BIN="$BUILD_DIR/pure_direct_elf"
"$COMPILER" -e '(display (+ (* 6 7) 0)) (newline)' --target-elf -o "$TEST1_BIN"
OUT1="$("$TEST1_BIN")"
if [ "$OUT1" != "42" ]; then
    echo "  [FAIL] Direct-to-ELF returned unexpected output: '$OUT1'"
    exit 1
fi
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Direct-to-ELF executable generated without external tools (output: %s)\n" "$OUT1"

# ------------------------------------------------------------------------------
# 4. Built-in Relocatable Object (-c) & Linker (--ld) Isolation Verification
# ------------------------------------------------------------------------------
echo "--- Step 3: Built-in Relocatable Object (-c) & Static Linker (--ld) Verification ---"
TOTAL_COUNT=$((TOTAL_COUNT + 1))
TEST2_SCM="$BUILD_DIR/test_pure_obj.scm"
TEST2_OBJ="$BUILD_DIR/test_pure_obj.o"
TEST2_BIN="$BUILD_DIR/test_pure_obj_bin"
cat <<'EOF' > "$TEST2_SCM"
(define (fact n)
  (if (<= n 1)
      1
      (* n (fact (- n 1)))))
(fact 5)
EOF
"$COMPILER" -c "$TEST2_SCM" -o "$TEST2_OBJ"
"$COMPILER" --ld "$TEST2_OBJ" -o "$TEST2_BIN"
OUT2="$(PROTEUS_PRINT_RESULT=1 "$TEST2_BIN")"
if [ "$OUT2" != "120" ]; then
    echo "  [FAIL] Built-in -c and --ld returned unexpected output: '$OUT2'"
    exit 1
fi
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Built-in object compiler & static linker produced working executable (output: %s)\n" "$OUT2"

# ------------------------------------------------------------------------------
# 5. Pure Build of proteus_stdlib.o & Split-Link Integration Under Isolation
# ------------------------------------------------------------------------------
echo "--- Step 4: Pure Build of build/proteus_stdlib.o & Split-Link Runtime Integration ---"
TOTAL_COUNT=$((TOTAL_COUNT + 1))
rm -f "$PROTEUS_DIR/build/proteus_stdlib.s" "$PROTEUS_DIR/build/proteus_stdlib.o"
BOOTSTRAP_PURE=1 USE_BUILTIN_TOOLS=1 make -C "$PROTEUS_DIR" build/proteus_stdlib.o
TEST3_SCM="$BUILD_DIR/test_pure_split.scm"
TEST3_OBJ="$BUILD_DIR/test_pure_split.o"
TEST3_BIN="$BUILD_DIR/test_pure_split_bin"
cat <<'EOF' > "$TEST3_SCM"
(include "lib/core/stdlib_macros.scm")
(display "PureBootstrap:")
(display (+ 40 2))
(newline)
EOF
"$COMPILER" -I "$PROTEUS_DIR/.." -c "$TEST3_SCM" -o "$TEST3_OBJ" --allow-extern
"$COMPILER" --ld "$PROTEUS_DIR/build/proteus_stdlib.o" "$TEST3_OBJ" -o "$TEST3_BIN"
OUT3="$("$TEST3_BIN")"
if [ "$OUT3" != "PureBootstrap:42" ]; then
    echo "  [FAIL] Split-link built-in static linker returned unexpected output: '$OUT3'"
    exit 1
fi
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Pure proteus_stdlib.o + split-link executable passed (output: %s)\n" "$OUT3"

# ------------------------------------------------------------------------------
# 6. Runtime Assembly Self-Assemble Verification (--as on emitted context/thread/futex/io_uring)
# ------------------------------------------------------------------------------
echo "--- Step 5: Runtime Assembly (emit_concurrency_asm + --as) Under 10-Tool Isolation ---"
if [ ! -x "$PROTEUS_DIR/build/emit_concurrency_asm" ]; then
    BOOTSTRAP_PURE=1 USE_BUILTIN_TOOLS=1 make -C "$PROTEUS_DIR" build/emit_concurrency_asm
fi
for rt_asm in context thread futex io_uring; do
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    RT_SRC="$BUILD_DIR/${rt_asm}.s"
    RT_OBJ="$BUILD_DIR/${rt_asm}_pure.o"
    rm -f "$RT_SRC" "$RT_OBJ"
    "$PROTEUS_DIR/build/emit_concurrency_asm" "$rt_asm" "$RT_SRC"
    "$COMPILER" --as --64 "$RT_SRC" -o "$RT_OBJ"
    if [ ! -s "$RT_OBJ" ]; then
        echo "  [FAIL] Pass 144a produced empty object for emitted ${rt_asm}.s"
        exit 1
    fi
    PASS_COUNT=$((PASS_COUNT + 1))
    printf "  \033[32m[PASS]\033[0m Emitted & assembled %s.s cleanly via pure Scheme + Pass 144a (%s bytes)\n" \
        "$rt_asm" "$(wc -c < "$RT_OBJ")"
done

# ------------------------------------------------------------------------------
# 7. Full 5-Module Parallel 3-Stage Pure Bootstrap Under Toolchain Isolation
# ------------------------------------------------------------------------------
echo "--- Step 6: Full 5-Module Parallel Pure 3-Stage Bootstrap (./bootstrap.sh --pure) ---"
TOTAL_COUNT=$((TOTAL_COUNT + 1))
rm -f "$PROTEUS_DIR/build"/stage{1,2,3}_* "$PROTEUS_DIR/build"/stage{1,2,3}-modular "$PROTEUS_DIR/build/proteus_kernel_stdlib.s" "$PROTEUS_DIR/build/proteus_kernel_stdlib.o" "$PROTEUS_DIR/build/proteus_stdlib.s" "$PROTEUS_DIR/build/proteus_stdlib.o" "$PROTEUS_DIR/build/proteus_stdlib_gc.s" "$PROTEUS_DIR/build/proteus_stdlib_gc.o"
cd "$PROTEUS_DIR"
./bootstrap.sh --pure

# Verify bit-for-bit identical fixed point across ALL outputs (.s, .o, proteus_kernel_stdlib, ELF)
for art in proteus_kernel_stdlib.s proteus_kernel_stdlib.o \
           compiler_base_core.s compiler_base_core.o \
           compiler_base_proof.s compiler_base_proof.o \
           compiler_base_eval.s compiler_base_eval.o \
           compiler_base_runtime.s compiler_base_runtime.o \
           frontend_expand_passes.s frontend_expand_passes.o \
           frontend_desugar_passes.s frontend_desugar_passes.o \
           frontend_opt_passes.s frontend_opt_passes.o \
           lir_passes.s lir_passes.o \
           lir_ssa_passes.s lir_ssa_passes.o \
           lir_peep_passes.s lir_peep_passes.o \
           lir_c99_opt_passes.s lir_c99_opt_passes.o \
           backend_x86_codegen.s backend_x86_codegen.o \
           backend_x86_peephole.s backend_x86_peephole.o \
           backend_x86_elf.s backend_x86_elf.o \
           backend_aarch64_c.s backend_aarch64_c.o \
           backend_wasm.s backend_wasm.o \
           backend_multi_tools.s backend_multi_tools.o \
           compiler_driver.s compiler_driver.o; do
    if ! cmp -s "$PROTEUS_DIR/build/stage2_${art}" "$PROTEUS_DIR/build/stage3_${art}"; then
        echo "  [FAIL] Stage 2 and Stage 3 ${art} are not bit-for-bit identical!"
        exit 1
    fi
done
if ! cmp -s "$PROTEUS_DIR/build/stage2-modular" "$PROTEUS_DIR/build/stage3-modular"; then
    echo "  [FAIL] Stage 2 and Stage 3 modular ELF binaries are not bit-for-bit identical!"
    exit 1
fi
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Full 5-module parallel pure 3-stage bootstrap reached ELF bit-for-bit fixed point\n"

# ------------------------------------------------------------------------------
# 8. Builtin --strip, --ar rcs/t/x, --ld archive link & target builds (Issue #1414)
# ------------------------------------------------------------------------------
echo "--- Step 7: Builtin --strip, --ar & jit/cng/vm/proteus-cc Under 10-Tool Isolation ---"
TOTAL_COUNT=$((TOTAL_COUNT + 1))
AR_DIR="$BUILD_DIR/ar_strip_pure"
rm -rf "$AR_DIR" && mkdir -p "$AR_DIR/extract"
cat <<'EOF' > "$AR_DIR/helper.s"
    .intel_syntax noprefix
    .section .text
    .globl pure_add
pure_add:
    mov rax, rdi
    add rax, rsi
    ret
EOF
cat <<'EOF' > "$AR_DIR/main.s"
    .intel_syntax noprefix
    .section .text
    .globl _start
_start:
    mov rdi, 19
    mov rsi, 23
    call pure_add
    mov rdi, rax
    mov rax, 60
    syscall
EOF
"$COMPILER" --as --64 "$AR_DIR/helper.s" -o "$AR_DIR/helper_long_member_name.o"
"$COMPILER" --as --64 "$AR_DIR/main.s" -o "$AR_DIR/main.o"
"$COMPILER" --ar rcs "$AR_DIR/libpure.a" "$AR_DIR/helper_long_member_name.o"
if [ "$("$COMPILER" --ar t "$AR_DIR/libpure.a")" != "helper_long_member_name.o" ]; then
    echo "  [FAIL] --ar t failed under 10-tool isolation"
    exit 1
fi
(cd "$AR_DIR/extract" && "$COMPILER" --ar x "$AR_DIR/libpure.a")
cmp -s "$AR_DIR/helper_long_member_name.o" "$AR_DIR/extract/helper_long_member_name.o"
"$COMPILER" --ld -e _start "$AR_DIR/main.o" "$AR_DIR/libpure.a" -o "$AR_DIR/pure_ar_bin"
"$COMPILER" --strip --strip-all "$AR_DIR/pure_ar_bin"
set +e
"$AR_DIR/pure_ar_bin"
ar_rc=$?
set -e
if [ "$ar_rc" -ne 42 ]; then
    echo "  [FAIL] --ar + --ld + --strip binary exited with $ar_rc (expected 42)"
    exit 1
fi
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Builtin --ar (rcs/t/x), --ld archive link, and --strip passed under 10-tool isolation (exit 42)\n"

TOTAL_COUNT=$((TOTAL_COUNT + 1))
rm -f "$PROTEUS_DIR/bin/proteus" "$PROTEUS_DIR/bin/proteus-cng" "$PROTEUS_DIR/bin/proteus-vm" "$PROTEUS_DIR/bin/proteus-cc"
USE_BUILTIN_TOOLS=1 make -C "$PROTEUS_DIR" -j4 jit cng vm proteus-cc
for b in bin/proteus bin/proteus-cng bin/proteus-vm bin/proteus-cc; do
    if [ ! -x "$PROTEUS_DIR/$b" ]; then
        echo "  [FAIL] Expected executable missing under 10-tool isolation: $b"
        exit 1
    fi
done
PASS_COUNT=$((PASS_COUNT + 1))
printf "  \033[32m[PASS]\033[0m Built jit, cng, vm, proteus-cc under 10-tool isolation\n"

# Restore original PATH
export PATH="$ORIGINAL_PATH"

echo "========================================================================"
printf " All %d / %d Pure Self-Contained Bootstrap Tests PASSED!\n" "$PASS_COUNT" "$TOTAL_COUNT"
echo "========================================================================"
