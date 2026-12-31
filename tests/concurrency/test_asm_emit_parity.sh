#!/usr/bin/env bash
# =======================================================================
# Synapse Concurrency Pure-Scheme Assembly Emitter Parity & Guard Suite
# Issue #1416
# =======================================================================
set -euo pipefail

PROTEUS_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
EMITTER="$PROTEUS_DIR/build/emit_concurrency_asm"
BOOT="$PROTEUS_DIR/bin/proteus-boot"

if [ ! -x "$EMITTER" ]; then
    echo "ERROR: emit_concurrency_asm not built: $EMITTER" >&2
    exit 1
fi

TMPDIR="$(mktemp -d /tmp/proteus_asm_emit.XXXXXX)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "=== [test_asm_emit_parity] Verifying Issue #1416 ==="

# 1. Assert zero handwritten .s/.S files remain under src/
leftover="$(find "$PROTEUS_DIR/src" -name '*.s' -o -name '*.S')"
if [ -n "$leftover" ]; then
    echo "FAIL: handwritten assembly files still exist under src/:" >&2
    echo "$leftover" >&2
    exit 1
fi
echo "  [PASS] Zero handwritten .s/.S files remain under src/"

# 2. Deterministic emission across 2 independent runs for all 5 modules
for mod in futex thread io_uring context context_aarch64; do
    "$EMITTER" "$mod" "$TMPDIR/${mod}_1.s"
    "$EMITTER" "$mod" "$TMPDIR/${mod}_2.s"
    if [ ! -s "$TMPDIR/${mod}_1.s" ]; then
        echo "FAIL: empty output for module '$mod'" >&2
        exit 1
    fi
    if ! cmp -s "$TMPDIR/${mod}_1.s" "$TMPDIR/${mod}_2.s"; then
        echo "FAIL: non-deterministic emission for module '$mod'" >&2
        exit 1
    fi
done
echo "  [PASS] All 5 modules emitted deterministically (byte-for-byte identical)"

# 3. Assemble all 4 x86-64 modules via builtin --as --64 and verify key symbols
for mod in futex thread io_uring context; do
    env PROTEUS_GC_PROFILE=compiler "$BOOT" --as --64 "$TMPDIR/${mod}_1.s" -o "$TMPDIR/${mod}.o"
    test -s "$TMPDIR/${mod}.o"
done

check_syms() {
    local obj="$1"
    local tool="$2"
    shift 2
    local syms
    syms="$("$tool" -sW "$obj")"
    for sym in "$@"; do
        if ! grep -qE "[[:space:]]${sym}([[:space:]]|\$)" <<< "$syms"; then
            echo "FAIL: missing expected symbol '$sym' in $obj" >&2
            exit 1
        fi
    done
}

check_syms "$TMPDIR/futex.o" readelf \
    proteus_fn__pctsys_futex_alloc_cell \
    proteus_fn__pctsys_futex_wait \
    proteus_fn__pctsys_futex_wake \
    proteus_fn__pctsys_futex_cas_excl
check_syms "$TMPDIR/thread.o" readelf \
    proteus_init_worker_tls \
    proteus_alloc_thread_stack \
    proteus_mt_active \
    proteus_tlab_cursor \
    proteus_gc_lock \
    proteus_stw_state
check_syms "$TMPDIR/io_uring.o" readelf \
    proteus_fn__pctsys_io_uring_probe \
    proteus_fn__pctsys_io_uring_setup \
    proteus_fn__pctsys_io_uring_enter \
    proteus_fn__pctsys_io_uring_register
check_syms "$TMPDIR/context.o" readelf \
    proteus_init_worker_tls \
    swap_context \
    proteus_task_entry_trampoline \
    proteus_task_exit_trampoline \
    proteus_handler_chain \
    proteus_total_context_switches
echo "  [PASS] All 4 x86-64 modules assembled with Pass 144a and exported required symbols"

# 4. AArch64 cross-assembly & symbol parity (when cross-toolchain is available)
if command -v aarch64-linux-gnu-as >/dev/null 2>&1; then
    aarch64-linux-gnu-as -march=armv8.1-a "$TMPDIR/context_aarch64_1.s" -o "$TMPDIR/context_aarch64.o"
    test -s "$TMPDIR/context_aarch64.o"
    check_syms "$TMPDIR/context_aarch64.o" aarch64-linux-gnu-readelf \
        proteus_init_worker_tls \
        swap_context \
        proteus_task_entry_trampoline \
        proteus_task_exit_trampoline \
        proteus_handler_chain \
        proteus_total_context_switches
    echo "  [PASS] context_aarch64 assembled cleanly and exported required AAPCS64 symbols"
fi

# 5. Security Fail-Closed negative tests (CWE-20 / CWE-22)
if "$EMITTER" "bogus_mod" "$TMPDIR/x.s" 2>/dev/null; then
    echo "FAIL: emitter accepted unknown module name!" >&2; exit 1
fi
if "$EMITTER" "futex" "$TMPDIR/../escape.s" 2>/dev/null; then
    echo "FAIL: emitter accepted CWE-22 traversal path!" >&2; exit 1
fi
if "$EMITTER" "futex" "" 2>/dev/null; then
    echo "FAIL: emitter accepted empty output path!" >&2; exit 1
fi
echo "  [PASS] Fail-Closed CWE-20 / CWE-22 negative checks passed"

echo "PASS: test_asm_emit_parity (all checks verified)"
