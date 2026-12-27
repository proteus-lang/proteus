#!/usr/bin/env bash
set -euo pipefail

# =======================================================================
# 5-Way Cross-Backend Differential Oracle Runner
# Issue #1276 / #1286 / DSN-33-13 §5.5, §5.6 & §6.4 / DSN-33-42
#
# Executes the SAME Canonical %lir-program across 5 engines (6 runs):
#   1. <lir-vm>          (Reference VM, bounded fuel)
#   2. x86-64 ELF64      (as + ld -static)
#   3. Portable C (GCC)  (-Wall -Wextra -Werror -O2 -fsanitize=undefined)
#   4. Portable C (Clang)(-Wall -Wextra -Werror -O2 -fsanitize=undefined)
#   5. AArch64 ELF64     (aarch64-linux-gnu-as + ld -static + qemu-aarch64)
#   6. R7RS Scheme       (bin/proteus-vm executing emitted .scm)
#
# Fail-closed security invariants:
#   - CWE-22: isolated mktemp workspace with EXIT trap cleanup
#   - CWE-78: strict ^[a-z0-9_]+$ case-id validation, quoted argv
#   - CWE-400: per-process timeout bounds on every execution
#   - CWE-755: missing tool always fails closed (exit 1), never skips
# =======================================================================

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

UBSAN_FLAGS="-Wall -Wextra -Werror -Wno-unused-label -O2 -fsanitize=undefined -fno-sanitize-recover=all"

# Strict comparator used by both real runs and --self-test negative checks.
# Args: case_id kind vm_status vm_val vm_out x_val x_out cg_val cg_out cc_val cc_out arm_rc arm_out scm_val scm_out
compare_5way_case() {
    local cid="$1"
    local kind="$2"
    local vm_status="$3"
    local vm_val="$4"
    local vm_out="$5"
    local x_val="$6"
    local x_out="$7"
    local cg_val="$8"
    local cg_out="$9"
    local cc_val="${10}"
    local cc_out="${11}"
    local arm_rc="${12}"
    local arm_out="${13}"
    local scm_val="${14}"
    local scm_out="${15}"

    if [ "$vm_status" != "ok" ]; then
        echo "  [FAIL] $kind/$cid: <lir-vm> status='$vm_status' (val='$vm_val')" >&2
        return 1
    fi

    if [ "$kind" = "c99" ]; then
        if [ "$vm_val" != "$x_val" ] || [ "$vm_val" != "$cg_val" ] || \
           [ "$vm_val" != "$cc_val" ] || [ "$vm_val" != "$arm_rc" ] || \
           [ "$vm_val" != "$scm_val" ]; then
            echo "  [FAIL] $kind/$cid exit mismatch: vm=$vm_val x86=$x_val c-gcc=$cg_val c-clang=$cc_val arm64=$arm_rc scheme=$scm_val" >&2
            return 1
        fi
        if [ "$vm_out" != "$x_out" ] || [ "$vm_out" != "$cg_out" ] || \
           [ "$vm_out" != "$cc_out" ] || [ "$vm_out" != "$arm_out" ] || \
           [ "$vm_out" != "$scm_out" ]; then
            echo "  [FAIL] $kind/$cid stdout mismatch:" >&2
            echo "    vm     =[$vm_out]" >&2
            echo "    x86    =[$x_out]" >&2
            echo "    c-gcc  =[$cg_out]" >&2
            echo "    c-clang=[$cc_out]" >&2
            echo "    arm64  =[$arm_out]" >&2
            echo "    scheme =[$scm_out]" >&2
            return 1
        fi
    else
        if [ "$vm_val" != "$x_val" ] || [ "$vm_val" != "$cg_val" ] || \
           [ "$vm_val" != "$cc_val" ] || [ "$vm_val" != "$scm_val" ]; then
            echo "  [FAIL] $kind/$cid value mismatch: vm='$vm_val' x86='$x_val' c-gcc='$cg_val' c-clang='$cc_val' scheme='$scm_val'" >&2
            return 1
        fi
        # AArch64 freestanding _start returns (fixnum mod 256) as exit status.
        local expected_arm_rc
        expected_arm_rc="$(python3 -c 'import sys; print(int(sys.argv[1]) % 256)' "$vm_val")"
        if [ "$arm_rc" != "$expected_arm_rc" ]; then
            echo "  [FAIL] $kind/$cid arm64 exit mismatch: expected='$expected_arm_rc' (from $vm_val % 256) got='$arm_rc'" >&2
            return 1
        fi
    fi
    return 0
}

run_self_test() {
    echo "=== Running 5-Way Oracle Negative Divergence Self-Tests (#1276 / #1286) ==="
    local ok=0

    # 1. Exit code divergence (AArch64 returns 43 vs 42)
    if compare_5way_case "neg_exit" "c99" "ok" "42" "hi" "42" "hi" "42" "hi" "42" "hi" "43" "hi" "42" "hi" 2>/dev/null; then
        echo "  [FAIL] self-test/exit-divergence unexpectedly passed!" >&2
        exit 1
    fi
    echo "  [PASS] self-test/exit-divergence rejected (fail-closed)"
    ok=$((ok + 1))

    # 2. Stdout divergence (Clang prints "15" vs "16")
    if compare_5way_case "neg_stdout" "c99" "ok" "7" "16" "7" "16" "7" "16" "7" "15" "7" "16" "7" "16" 2>/dev/null; then
        echo "  [FAIL] self-test/stdout-divergence unexpectedly passed!" >&2
        exit 1
    fi
    echo "  [PASS] self-test/stdout-divergence rejected (fail-closed)"
    ok=$((ok + 1))

    # 3. <lir-vm> trap / non-ok status
    if compare_5way_case "neg_vm_trap" "scheme" "trap" "out-of-fuel" "" "42" "" "42" "" "42" "" "42" "" "42" "" 2>/dev/null; then
        echo "  [FAIL] self-test/vm-trap unexpectedly passed!" >&2
        exit 1
    fi
    echo "  [PASS] self-test/vm-trap rejected (fail-closed)"
    ok=$((ok + 1))

    # 4. Scheme exit/value divergence (Scheme returns 43 vs 42)
    if compare_5way_case "neg_scm_exit" "c99" "ok" "42" "hi" "42" "hi" "42" "hi" "42" "hi" "42" "hi" "43" "hi" 2>/dev/null; then
        echo "  [FAIL] self-test/scheme-exit-divergence unexpectedly passed!" >&2
        exit 1
    fi
    echo "  [PASS] self-test/scheme-exit-divergence rejected (fail-closed)"
    ok=$((ok + 1))

    # 5. Scheme stdout divergence (Scheme prints "wrong" vs "hi")
    if compare_5way_case "neg_scm_stdout" "c99" "ok" "42" "hi" "42" "hi" "42" "hi" "42" "hi" "42" "hi" "42" "wrong" 2>/dev/null; then
        echo "  [FAIL] self-test/scheme-stdout-divergence unexpectedly passed!" >&2
        exit 1
    fi
    echo "  [PASS] self-test/scheme-stdout-divergence rejected (fail-closed)"
    ok=$((ok + 1))

    echo "=== 5-Way Oracle Self-Test Summary: $ok/5 passed ==="
}

if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit 0
fi

# -----------------------------------------------------------------------
# Fail-Closed Toolchain Check (CWE-755)
# -----------------------------------------------------------------------
AS_X86="${AS:-as}"
LD_X86="${LD:-ld}"
CROSS_AS="${CROSS_AS_AARCH64:-aarch64-linux-gnu-as}"
CROSS_LD="${CROSS_LD_AARCH64:-aarch64-linux-gnu-ld}"
QEMU="${QEMU_AARCH64:-$(command -v qemu-aarch64 2>/dev/null || command -v qemu-aarch64-static 2>/dev/null || true)}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"

missing_tools=()
for t in gcc clang python3 "$AS_X86" "$LD_X86" "$CROSS_AS" "$CROSS_LD"; do
    if ! command -v "$t" >/dev/null 2>&1; then
        missing_tools+=("$t")
    fi
done
if [ -z "$QEMU" ] || [ ! -x "$QEMU" ]; then
    missing_tools+=("qemu-aarch64/qemu-aarch64-static")
fi
if [ ! -x "$PROTEUS_VM" ]; then
    missing_tools+=("$PROTEUS_VM")
fi
if [ "${#missing_tools[@]}" -gt 0 ]; then
    echo "[FAIL] Missing required 5-way differential oracle tool(s): ${missing_tools[*]}" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_5way_diff_1286.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

RUNNER="${RUNNER_SCM:-build/test_backend_4way_diff_runner.scm}"
if [ ! -f "$RUNNER" ]; then
    echo "[FAIL] Runner not found: $RUNNER (run via 'make test_backend_5way_diff')" >&2
    exit 1
fi

echo "======================================================================"
echo " Proteus 5-Way Cross-Backend Differential Oracle (#1276 / #1286)"
echo " Engines: <lir-vm> | x86-64 ELF64 | C (GCC+Clang UBSan) | AArch64 | Scheme"
echo " UBSan  : $UBSAN_FLAGS"
echo "======================================================================"

# -----------------------------------------------------------------------
# Freestanding AArch64 C99 syscall shim (_start, putchar, puts)
# Eliminates any dependency on libc6-dev-arm64-cross.
# -----------------------------------------------------------------------
SHIM_S="$TMP_DIR/c99_arm64_shim.s"
SHIM_O="$TMP_DIR/c99_arm64_shim.o"
cat > "$SHIM_S" <<'EOF'
    .text
    .globl _start
    .type _start, %function
_start:
    bl main
    and x0, x0, #0xff
    mov x8, #94
    svc #0

    .globl putchar
    .type putchar, %function
putchar:
    sub sp, sp, #16
    strb w0, [sp]
    mov x0, #1
    mov x1, sp
    mov x2, #1
    mov x8, #64
    svc #0
    ldrb w0, [sp]
    add sp, sp, #16
    ret

    .globl puts
    .type puts, %function
puts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x19, x0
    mov x2, #0
.L_puts_len:
    ldrb w9, [x19, x2]
    cbz w9, .L_puts_write
    add x2, x2, #1
    b .L_puts_len
.L_puts_write:
    mov x0, #1
    mov x1, x19
    mov x8, #64
    svc #0
    mov w9, #10
    strb w9, [sp, #16]
    mov x0, #1
    add x1, sp, #16
    mov x2, #1
    mov x8, #64
    svc #0
    mov w0, #0
    ldp x29, x30, [sp], #32
    ret
EOF
"$CROSS_AS" -march=armv8.1-a "$SHIM_S" -o "$SHIM_O"

# -----------------------------------------------------------------------
# Phase 1: Single-LIR Compilation, <lir-vm> Evaluation & 3-Backend Emit
# -----------------------------------------------------------------------
if [ -n "${RUN_SCHEME:-}" ]; then
    env PROTEUS_4WAY_OUT_DIR="$TMP_DIR" $RUN_SCHEME "$RUNNER"
else
    env PROTEUS_4WAY_OUT_DIR="$TMP_DIR" gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I . "$RUNNER"
fi

MANIFEST="$TMP_DIR/manifest.txt"
if [ ! -f "$MANIFEST" ]; then
    echo "[FAIL] Missing manifest.txt from emitter" >&2
    exit 1
fi

PASS=0
TOTAL=0
echo ""
echo "--- Phase 2: Build, Execute & Compare All 5 Engines (6 runs/case) ---"

while read -r cid kind; do
    if [ -z "$cid" ]; then
        continue
    fi
    # CWE-78: validate case ID strictly
    if [[ ! "$cid" =~ ^[a-z0-9_]+$ ]]; then
        echo "[FAIL] Unsafe case id in manifest: '$cid'" >&2
        exit 1
    fi
    if [ "$kind" != "scheme" ] && [ "$kind" != "c99" ] && [ "$kind" != "polyglot" ]; then
        echo "[FAIL] Unknown case kind '$kind' for '$cid'" >&2
        exit 1
    fi

    TOTAL=$((TOTAL + 1))
    base="$TMP_DIR/$cid"
    vm_status="$(sed -n '1p' "${base}.vm.meta")"
    vm_val="$(sed -n '2p' "${base}.vm.meta")"
    vm_out="$(cat "${base}.vm.out"; printf x)"
    vm_out="${vm_out%x}"

    x_val=""
    x_out=""
    cg_val=""
    cg_out=""
    cc_val=""
    cc_out=""
    arm_rc=0
    arm_out=""
    scm_val=""
    scm_out=""

    if [ "$kind" = "c99" ]; then
        # x86-64 (link with host libc via gcc -no-pie)
        gcc -no-pie "${base}.x86.s" -o "${base}_x86"
        set +e
        raw_x="$(timeout 15s "${base}_x86" 2>"${base}_x86.err"; printf '\n__RC__=%d' "$?")"
        set -e
        x_val="${raw_x##*$'\n__RC__='}"
        x_out="${raw_x%$'\n__RC__='*}"

        # Portable C (GCC + UBSan)
        gcc $UBSAN_FLAGS "${base}.c" -o "${base}_c_gcc"
        set +e
        raw_cg="$(timeout 15s "${base}_c_gcc" 2>"${base}_cg.err"; printf '\n__RC__=%d' "$?")"
        set -e
        if [ -s "${base}_cg.err" ]; then
            echo "  [FAIL] $kind/$cid GCC UBSan/stderr:" >&2
            cat "${base}_cg.err" >&2
            exit 1
        fi
        cg_val="${raw_cg##*$'\n__RC__='}"
        cg_out="${raw_cg%$'\n__RC__='*}"

        # Portable C (Clang + UBSan)
        clang $UBSAN_FLAGS "${base}.c" -o "${base}_c_clang"
        set +e
        raw_cc="$(timeout 15s "${base}_c_clang" 2>"${base}_cc.err"; printf '\n__RC__=%d' "$?")"
        set -e
        if [ -s "${base}_cc.err" ]; then
            echo "  [FAIL] $kind/$cid Clang UBSan/stderr:" >&2
            cat "${base}_cc.err" >&2
            exit 1
        fi
        cc_val="${raw_cc##*$'\n__RC__='}"
        cc_out="${raw_cc%$'\n__RC__='*}"

        # AArch64 (freestanding shim + GNU as/ld + QEMU)
        "$CROSS_AS" -march=armv8.1-a "${base}.arm.s" -o "${base}_arm.o"
        "$CROSS_LD" -static "${base}_arm.o" "$SHIM_O" -o "${base}_arm"
        set +e
        raw_arm="$(timeout 20s "$QEMU" "${base}_arm" 2>"${base}_arm.err"; printf '\n__RC__=%d' "$?")"
        set -e
        arm_rc="${raw_arm##*$'\n__RC__='}"
        arm_out="${raw_arm%$'\n__RC__='*}"

        # R7RS Scheme backend (executed on bin/proteus-vm)
        set +e
        raw_scm="$(timeout 15s "$PROTEUS_VM" "${base}.scm" 2>"${base}_scm.err"; printf '\n__RC__=%d' "$?")"
        set -e
        scm_val="${raw_scm##*$'\n__RC__='}"
        scm_out="${raw_scm%$'\n__RC__='*}"
        if [ -s "${base}_scm.err" ]; then
            echo "  [FAIL] $kind/$cid Scheme stderr:" >&2
            cat "${base}_scm.err" >&2
            exit 1
        fi
    else
        # Scheme / Polyglot (gc-mode = 'none)
        "$AS_X86" --64 "${base}.x86.s" -o "${base}_x86.o"
        "$LD_X86" -m elf_x86_64 -static "${base}_x86.o" -o "${base}_x86"
        x_val="$(timeout 15s env PROTEUS_PRINT_RESULT=1 "${base}_x86")"

        gcc $UBSAN_FLAGS "${base}.c" -o "${base}_c_gcc"
        cg_val="$(timeout 15s env PROTEUS_PRINT_RESULT=1 "${base}_c_gcc")"

        clang $UBSAN_FLAGS "${base}.c" -o "${base}_c_clang"
        cc_val="$(timeout 15s env PROTEUS_PRINT_RESULT=1 "${base}_c_clang")"

        "$CROSS_AS" -march=armv8.1-a "${base}.arm.s" -o "${base}_arm.o"
        "$CROSS_LD" -static "${base}_arm.o" -o "${base}_arm"
        set +e
        timeout 20s "$QEMU" "${base}_arm" >/dev/null 2>&1
        arm_rc=$?
        set -e

        scm_val="$(timeout 15s env PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "${base}.scm")"
    fi

    if ! compare_5way_case "$cid" "$kind" "$vm_status" "$vm_val" "$vm_out" \
                           "$x_val" "$x_out" "$cg_val" "$cg_out" \
                           "$cc_val" "$cc_out" "$arm_rc" "$arm_out" \
                           "$scm_val" "$scm_out"; then
        exit 1
    fi

    PASS=$((PASS + 1))
    if [ "$kind" = "c99" ]; then
        echo "  [PASS] $kind/$cid (exit=$vm_val, stdout=$(printf '%q' "$vm_out"))"
    else
        echo "  [PASS] $kind/$cid (val=$vm_val, arm64_exit=$arm_rc)"
    fi
done < "$MANIFEST"

if [ "$TOTAL" -lt 24 ]; then
    echo "[FAIL] Expected at least 24 cases, got $TOTAL" >&2
    exit 1
fi

echo "======================================================================"
echo " ALL $PASS/$TOTAL 5-Way Cross-Backend Differential Cases PASSED!"
echo "======================================================================"
