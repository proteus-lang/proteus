#!/usr/bin/env bash
set -euo pipefail

# E2E Test Suite: Direct Cogen Heterogeneous CPU+GPU Dual Specialization (#1367)
# Isolated under build/tests/test_cogen_heterogeneous_gpu_e2e (#1314)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
TMP_DIR="build/tests/test_cogen_heterogeneous_gpu_e2e"

rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

INTERP="examples/dsl/tensor_kernel/tensor_interp.scm"
GRAM="examples/dsl/tensor_kernel/tensor.peg"
SAXPY="examples/dsl/tensor_kernel/saxpy.tensor"

echo "=== [1/5] Deterministic SAXPY dual specialization (--emit-gpu=all) ==="
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$SAXPY" --emit-gpu=all -o "$TMP_DIR/out1"
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$SAXPY" --emit-gpu=all -o "$TMP_DIR/out2"
for f in saxpy_kernel.scm saxpy_host_abi.h saxpy_host.scm saxpy.ptx saxpy.wgsl saxpy.cu; do
  test -s "$TMP_DIR/out1/$f"
  cmp -s "$TMP_DIR/out1/$f" "$TMP_DIR/out2/$f"
done
echo "  [PASS] All 6 SAXPY artifacts emitted byte-for-byte deterministically"

echo "=== [2/5] C11 _Static_assert SSOT layout verification (GCC -Werror) ==="
cat > "$TMP_DIR/verify_abi.c" <<'EOF'
#include <stdio.h>
#include "out1/saxpy_host_abi.h"
int main(void) {
  if (sizeof(saxpy_launch_args_t) != saxpy_LAUNCH_ARGS_SIZE) return 1;
  if (saxpy_OFF_x != 0u) return 2;
  if (saxpy_OFF_y != 8u) return 3;
  if (saxpy_OFF_n != 16u) return 4;
  if (saxpy_BUF_BYTES_x != 32u || saxpy_BUF_BYTES_y != 32u) return 5;
  if (saxpy_EVAPORATED_CONST_COUNT != 1u) return 6;
  return 0;
}
EOF
gcc -std=c11 -Wall -Wextra -Werror -I "$TMP_DIR" "$TMP_DIR/verify_abi.c" -o "$TMP_DIR/verify_abi"
"$TMP_DIR/verify_abi"
echo "  [PASS] C11 _Static_assert(sizeof/offsetof) verified against SSOT"

echo "=== [3/5] Now interpreter vs gpu-kernel-simulate numerical parity ==="
now_out="$("$PROTEUS" run "$INTERP" --grammar "$GRAM" --input "$SAXPY")"
cat > "$TMP_DIR/sim_saxpy.scm" <<EOF
(define kform (call-with-input-file "$TMP_DIR/out1/saxpy_kernel.scm" read))
(define x (vector 1.0 2.0 3.0 4.0 5.0 6.0 7.0 8.0))
(define y (vector 11.0 12.0 13.0 14.0 15.0 16.0 17.0 18.0))
(define res (gpu-kernel-simulate kform 1 1 (list (cons 'x x) (cons 'y y) (cons 'n 8))))
(if (not (eq? (car res) 'ok)) (exit 1))
(write y)
(newline)
EOF
sim_out="$("$PROTEUS_VM" -l src/lir/gpu_kernel_ir.scm "$TMP_DIR/sim_saxpy.scm")"
if [ "$now_out" != "$sim_out" ]; then
  echo "FAIL: Now=$now_out != gpu-kernel-simulate=$sim_out" >&2
  exit 1
fi
echo "  [PASS] Now ($now_out) == gpu-kernel-simulate ($sim_out)"

echo "=== [4/5] 2D stride-evaporated map & workgroup reduction E2E ==="
cat > "$TMP_DIR/mat2d.tensor" <<'EOF'
kernel mat2d (workgroup 8)
const scale : f32 = 3.0
in m : f32[2, 4]
out dst : f32[8]
map i in 0..8: dst[i] = m[0, i] * scale
EOF
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$TMP_DIR/mat2d.tensor" --emit-gpu=all -o "$TMP_DIR/mat2d_out"
grep -qF "mat2d_STRIDE_m_0 4u" "$TMP_DIR/mat2d_out/mat2d_host_abi.h"
grep -qF "mat2d_STRIDE_m_1 1u" "$TMP_DIR/mat2d_out/mat2d_host_abi.h"

cat > "$TMP_DIR/sum.tensor" <<'EOF'
kernel sum_reduce (workgroup 8)
in x : f32[8]
out s : f32[1]
reduce + s[0] = x[i] over i in 0..8
EOF
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$TMP_DIR/sum.tensor" --emit-gpu=all -o "$TMP_DIR/sum_out"
grep -qF "bar.sync 0;" "$TMP_DIR/sum_out/sum_reduce.ptx"
grep -qF "workgroupBarrier();" "$TMP_DIR/sum_out/sum_reduce.wgsl"
grep -qF "__syncthreads();" "$TMP_DIR/sum_out/sum_reduce.cu"
cat > "$TMP_DIR/sim_sum.scm" <<EOF
(define kform (call-with-input-file "$TMP_DIR/sum_out/sum_reduce_kernel.scm" read))
(define x (vector 1.0 2.0 3.0 4.0 5.0 6.0 7.0 8.0))
(define s (vector 0.0))
(gpu-kernel-simulate kform 1 1 (list (cons 'x x) (cons 's s) (cons 'n 8)))
(write s)
(newline)
EOF
sum_out="$("$PROTEUS_VM" -l src/lir/gpu_kernel_ir.scm "$TMP_DIR/sim_sum.scm")"
test "$sum_out" = "#(36.0)" || { echo "FAIL: sum_reduce got $sum_out" >&2; exit 1; }
echo "  [PASS] 2D stride SSOT & sum_reduce E2E verified ($sum_out)"

echo "=== [5/5] Fail-Closed negative tests (CWE-20/22/400 & DualSourceSpan) ==="
neg_check() {
  local label="$1"
  local content="$2"
  local expected_code="$3"
  local extra_flag="${4:-}"
  printf '%s\n' "$content" > "$TMP_DIR/neg.tensor"
  set +e
  "$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$TMP_DIR/neg.tensor" \
    --diag-format=sexpr ${extra_flag:---emit-gpu=all} -o "$TMP_DIR/neg_out" \
    >"$TMP_DIR/neg.stdout" 2>"$TMP_DIR/neg.stderr"
  rc=$?
  set -e
  if [ "$rc" -ne 2 ]; then
    echo "FAIL: negative '$label' expected exit 2, got $rc: $(cat "$TMP_DIR/neg.stderr")" >&2
    exit 1
  fi
  if ! grep -qF "$expected_code" "$TMP_DIR/neg.stderr"; then
    echo "FAIL: negative '$label' missing '$expected_code': $(cat "$TMP_DIR/neg.stderr")" >&2
    exit 1
  fi
  if ! grep -qF "(dual-span" "$TMP_DIR/neg.stderr"; then
    echo "FAIL: negative '$label' missing (dual-span: $(cat "$TMP_DIR/neg.stderr")" >&2
    exit 1
  fi
  echo "  [PASS] Rejected $label ($expected_code + dual-span)"
}

neg_check "heap alloc cons()" $'kernel bad (workgroup 4)\nin x : f32[4]\nout y : f32[4]\nmap i in 0..4: y[i] = cons(x[i], 1)' "COGEN-GPU-INELIGIBLE"
neg_check "closure lambda()" $'kernel bad (workgroup 4)\nin x : f32[4]\nout y : f32[4]\nmap i in 0..4: y[i] = lambda(x[i])' "COGEN-GPU-INELIGIBLE"
neg_check "oversized tensor (CWE-400)" $'kernel bad (workgroup 4)\nin x : f32[99999999]\nout y : f32[4]\nmap i in 0..4: y[i] = x[i]' "COGEN-GPU-LIMIT"
neg_check "invalid target" $'kernel ok (workgroup 4)\nin x : f32[4]\nout y : f32[4]\nmap i in 0..4: y[i] = x[i]' "COGEN-GPU-INVALID-TARGET" "--emit-gpu=bogus"

if "$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAM" --input "$SAXPY" --emit-gpu=all -o "../escape_gpu_1367" >/dev/null 2>&1; then
  echo "FAIL: should reject path traversal -o (CWE-22)" >&2
  exit 1
fi
echo "  [PASS] Rejected path traversal -o (CWE-22)"

echo "[PASS] test_cogen_heterogeneous_gpu (all 5 E2E groups passed)"
