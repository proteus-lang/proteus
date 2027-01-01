#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1335:
# Data-parallel GPU kernel dialect (L_gpu_kernel), GPU-KERNEL-001 verifier,
# PTX (CUDA SM 7.0+) & WGSL (WebGPU 1.0) emitters, and CPU reference simulator.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

COMPILER="${PROTEUS_COMPILER_BIN:-./bin/proteus-boot}"
if [ ! -x "$COMPILER" ]; then
  COMPILER="./build/stage1-modular"
fi
if [ ! -x "$COMPILER" ]; then
  echo "[SKIP] compiler binary not present"
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_gpu_1335.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

cat > "$TMP_DIR/kernels.scm" <<'EOF'
(define-gpu-kernel (vec_add (a (ptr global f32)) (b (ptr global f32)) (out (ptr global f32)) (n u32))
  (workgroup-size 64 1 1)
  (let ((i (global-id-x)))
    (if (< i n)
        (store out i (+ (load a i) (load b i))))))

(define-gpu-kernel (saxpy (alpha f32) (x (ptr const-global f32)) (y (ptr global f32)) (n u32))
  (workgroup-size 64 1 1)
  (let ((i (global-id-x)))
    (if (< i n)
        (store y i (+ (* alpha (load x i)) (load y i))))))

(define-gpu-kernel (shared_scale (inp (ptr const-global f32)) (out (ptr global f32)) (n u32))
  (workgroup-size 64 1 1)
  (shared (tile (array f32 64)))
  (let ((i (global-id-x))
        (l (thread-id-x)))
    (if (< i n)
        (store tile l (load inp i)))
    (barrier-workgroup)
    (if (< i n)
        (store out i (* (load tile l) 2.0)))))
EOF

echo "=== [test_gpu_ptx_wgsl_backend] 1/5: Emit PTX & WGSL deterministically ==="
"$COMPILER" --target=ptx -o "$TMP_DIR/k1.ptx" "$TMP_DIR/kernels.scm"
"$COMPILER" --target=ptx -o "$TMP_DIR/k2.ptx" "$TMP_DIR/kernels.scm"
"$COMPILER" --target=wgsl -o "$TMP_DIR/k1.wgsl" "$TMP_DIR/kernels.scm"
"$COMPILER" --target=wgsl -o "$TMP_DIR/k2.wgsl" "$TMP_DIR/kernels.scm"
cmp -s "$TMP_DIR/k1.ptx" "$TMP_DIR/k2.ptx"
cmp -s "$TMP_DIR/k1.wgsl" "$TMP_DIR/k2.wgsl"
echo "  [PASS] Byte-for-byte deterministic PTX and WGSL emitted"

echo "=== [test_gpu_ptx_wgsl_backend] 2/5: PTX & WGSL structural verification ==="
for pat in '.version 7.0' '.target sm_70' '.address_size 64' '.visible .entry vec_add(' '.visible .entry saxpy(' '.visible .entry shared_scale(' 'bar.sync 0;' 'ld.shared.f32' 'st.shared.f32' 'ret;'; do
  if ! grep -qF "$pat" "$TMP_DIR/k1.ptx"; then
    echo "FAIL: PTX missing '$pat'" >&2
    cat "$TMP_DIR/k1.ptx" >&2
    exit 1
  fi
done
for pat in '@compute @workgroup_size(64, 1, 1)' '@group(0) @binding(0)' 'var<storage, read>' 'var<storage, read_write>' 'var<workgroup> tile: array<f32, 64>;' 'workgroupBarrier();' 'fn vec_add(' 'fn saxpy(' 'fn shared_scale('; do
  if ! grep -qF "$pat" "$TMP_DIR/k1.wgsl"; then
    echo "FAIL: WGSL missing '$pat'" >&2
    cat "$TMP_DIR/k1.wgsl" >&2
    exit 1
  fi
done
if command -v naga >/dev/null 2>&1; then naga "$TMP_DIR/k1.wgsl"; fi
if command -v ptxas >/dev/null 2>&1; then ptxas -arch=sm_70 "$TMP_DIR/k1.ptx" -o "$TMP_DIR/k1.cubin"; fi
echo "  [PASS] PTX SM 7.0+ and WGSL WebGPU 1.0 structural checks passed"

echo "=== [test_gpu_ptx_wgsl_backend] 3/5: Fail-Closed GPU-KERNEL-001 negative tests ==="
neg_check() {
  local label="$1"
  local body="$2"
  local tgt="$3"
  printf '%s\n' "$body" > "$TMP_DIR/neg.scm"
  if "$COMPILER" --target="$tgt" -o "$TMP_DIR/neg.out" "$TMP_DIR/neg.scm" >"$TMP_DIR/neg.stdout" 2>"$TMP_DIR/neg.stderr"; then
    echo "FAIL: negative case '$label' should have been rejected" >&2
    exit 1
  fi
  if ! grep -q 'GPU-KERNEL-001' "$TMP_DIR/neg.stderr"; then
    echo "FAIL: negative case '$label' missing GPU-KERNEL-001 diagnostic: $(cat "$TMP_DIR/neg.stderr")" >&2
    exit 1
  fi
  echo "  [PASS] Rejected $label (GPU-KERNEL-001)"
}

neg_check "GC allocation (make-vector)" \
  '(define-gpu-kernel (bad (out (ptr global f32))) (workgroup-size 32 1 1) (store out 0 (make-vector 4 0)))' ptx
neg_check "closure (lambda)" \
  '(define-gpu-kernel (bad (out (ptr global f32))) (workgroup-size 32 1 1) (store out 0 ((lambda (x) x) 1)))' wgsl
neg_check "illegal address-space cast" \
  '(define-gpu-kernel (bad (out (ptr global f32))) (workgroup-size 32 1 1) (store out 0 (addrspace-cast global out)))' ptx
neg_check "store to read-only const-global" \
  '(define-gpu-kernel (bad (inp (ptr const-global f32))) (workgroup-size 32 1 1) (store inp 0 1.0))' wgsl
neg_check "invalid workgroup size (2048)" \
  '(define-gpu-kernel (bad (out (ptr global f32))) (workgroup-size 2048 1 1) (store out 0 1.0))' ptx

if "$COMPILER" --target=ptx -o "../outside_gpu_1335.ptx" "$TMP_DIR/kernels.scm" >/dev/null 2>&1; then
  echo "FAIL: should reject path traversal -o (CWE-22)" >&2
  exit 1
fi
echo "  [PASS] Rejected path traversal -o (CWE-22)"

echo "=== [test_gpu_ptx_wgsl_backend] 4/5: CPU Reference Simulator numerical oracle ==="
cat > "$TMP_DIR/sim_oracle.scm" <<'EOF'
(define vec-add-k
  '(define-gpu-kernel (vec_add (a (ptr global f32)) (b (ptr global f32)) (out (ptr global f32)) (n u32))
     (workgroup-size 4 1 1)
     (let ((i (global-id-x)))
       (if (< i n)
           (store out i (+ (load a i) (load b i)))))))

(define a (vector 1 2 3 4 5 6 7 8))
(define b (vector 10 20 30 40 50 60 70 80))
(define out (make-vector 8 0))
(define r1 (gpu-kernel-simulate vec-add-k 2 1 (list (cons 'a a) (cons 'b b) (cons 'out out) (cons 'n 8))))
(if (not (equal? out (vector 11 22 33 44 55 66 77 88)))
    (begin (display "FAIL vec_add: ") (write out) (newline) (exit 1)))

(define sh-k
  '(define-gpu-kernel (shared_scale (inp (ptr const-global f32)) (out (ptr global f32)) (n u32))
     (workgroup-size 4 1 1)
     (shared (tile (array f32 4)))
     (let ((i (global-id-x))
           (l (thread-id-x)))
       (if (< i n)
           (store tile l (load inp i)))
       (barrier-workgroup)
       (if (< i n)
           (store out i (* (load tile l) 2))))))

(define inp (vector 1 2 3 4 5 6))
(define sout (make-vector 6 0))
(define r2 (gpu-kernel-simulate sh-k 2 1 (list (cons 'inp inp) (cons 'out sout) (cons 'n 6))))
(if (not (equal? sout (vector 2 4 6 8 10 12)))
    (begin (display "FAIL shared_scale: ") (write sout) (newline) (exit 1)))

(display "OK_SIM_ORACLE")
(newline)
EOF
sim_out="$(./bin/proteus-vm -l src/lir/gpu_kernel_ir.scm "$TMP_DIR/sim_oracle.scm")"
if [ "$sim_out" != "OK_SIM_ORACLE" ]; then
  echo "FAIL: simulator oracle output='$sim_out'" >&2
  exit 1
fi
echo "  [PASS] CPU Reference Simulator matched vec_add and shared_scale (with barrier-workgroup)"

echo "=== [test_gpu_ptx_wgsl_backend] 5/5: stdout emission (--target=ptx/wgsl without -o) ==="
"$COMPILER" --target=ptx "$TMP_DIR/kernels.scm" | grep -q '.visible .entry vec_add('
"$COMPILER" --target=wgsl "$TMP_DIR/kernels.scm" | grep -q 'fn vec_add('
echo "  [PASS] stdout emission verified"

echo "[PASS] test_gpu_ptx_wgsl_backend (all 5 groups verified)"
