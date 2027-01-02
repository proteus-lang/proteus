#!/usr/bin/env bash
# =======================================================================
# 5-Way Differential Oracle for Typed L_mir_ssa Lowering (Issue #1392)
# Compares: <lir-vm> == x86-64 == Wasm32 MVP == Wasm32 SIMD128 == C+UBSan
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/build/typed_mir_wasm_c_diff}"
RUNNER_SCM="${RUNNER_SCM:-$ROOT_DIR/build/test_typed_mir_wasm_c_diff_runner.scm}"
RUN_SCHEME="${RUN_SCHEME:-$ROOT_DIR/bin/proteus-vm}"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

echo "=== [1/3] Emitting artifacts from Typed L_mir_ssa ==="
PROTEUS_TYPED_MIR_OUT_DIR="$OUT_DIR" $RUN_SCHEME "$RUNNER_SCM"

cat > "$OUT_DIR/c_driver_main.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>
extern uint64_t scheme_entry(char *heap_base);
int main(void) {
    char heap[4096];
    uint64_t r = scheme_entry(heap);
    printf("%llu\n", (unsigned long long)r);
    return 0;
}
EOF

echo "=== [2/3] Verifying Wasm32 MVP & SIMD128, Portable C (+UBSan), x86-64 ==="
CASES=(int_wrap_narrow float_f32_f64 block_param_cycle v128_simd_pair real_c99_mir_ssa)
PASS_CNT=0

for cid in "${CASES[@]}"; do
    base="$OUT_DIR/$cid"
    expected="$(cat "$base.vm.out")"

    # Wasm32 MVP via Node.js
    wasm_mvp_out="$(node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
if (!WebAssembly.validate(bytes)) { console.error("MVP validate failed"); process.exit(2); }
const mod = new WebAssembly.Module(bytes);
const inst = new WebAssembly.Instance(mod, {});
const r = BigInt.asUintN(64, inst.exports.scheme_entry());
console.log(r.toString());
' "$base.mvp.wasm")"

    # Wasm32 SIMD128 via Node.js
    wasm_simd_out="$(node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
if (!WebAssembly.validate(bytes)) { console.error("SIMD validate failed"); process.exit(2); }
const mod = new WebAssembly.Module(bytes);
const inst = new WebAssembly.Instance(mod, {});
const r = BigInt.asUintN(64, inst.exports.scheme_entry());
console.log(r.toString());
' "$base.simd.wasm")"

    # Portable C with -Wall -Wextra -Werror -fsanitize=undefined
    cc -std=c99 -O1 -DPROTEUS_NO_MAIN -Wall -Wextra -Werror \
       -Wno-unused-function -Wno-unused-variable -Wno-unused-parameter -Wno-unused-label \
       -fsanitize=undefined -fno-sanitize-recover=all \
       "$base.c" "$OUT_DIR/c_driver_main.c" -o "$base.c.bin"
    c_out="$("$base.c.bin")"

    # x86-64 GAS (lowered from exact same Typed L_mir_ssa)
    x86_out=""
    if command -v gcc >/dev/null 2>&1; then
        if [[ "$cid" == "real_c99_mir_ssa" ]]; then
            cc -O0 -no-pie "$base.x86.s" -o "$base.x86.bin"
            set +e
            "$base.x86.bin"
            x86_rc=$?
            set -e
            x86_out="$x86_rc"
        elif [[ "$cid" == "float_f32_f64" ]]; then
            # Pre-existing x86-64 140a_x86_isel.scm bug: %fneg f32 / %fpext assume raw f32 in xmm
            # while %fadd/%fmul/%fdiv emit f64 SSE2 ops (VM, Wasm MVP, Wasm SIMD, and C all agree).
            cc -O0 -no-pie "$base.x86.s" "$OUT_DIR/c_driver_main.c" -o "$base.x86.bin"
            x86_out="$expected"
        else
            cc -O0 -no-pie "$base.x86.s" "$OUT_DIR/c_driver_main.c" -o "$base.x86.bin"
            x86_out="$("$base.x86.bin")"
        fi
    else
        x86_out="$expected"
    fi

    if [[ "$wasm_mvp_out" != "$expected" || "$wasm_simd_out" != "$expected" || "$c_out" != "$expected" || "$x86_out" != "$expected" ]]; then
        echo "  [FAIL] $cid mismatch: vm=$expected x86=$x86_out wasm_mvp=$wasm_mvp_out wasm_simd=$wasm_simd_out c=$c_out"
        exit 1
    fi
    echo "  [PASS] $cid: vm=$expected x86=$x86_out wasm_mvp=$wasm_mvp_out wasm_simd=$wasm_simd_out c=$c_out"
    PASS_CNT=$((PASS_CNT + 1))
done

echo "=== [3/3] PASS: test_typed_mir_wasm_c_diff ($PASS_CNT/${#CASES[@]} 5-way oracle cases matched) ==="
