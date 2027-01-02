# Tensor Kernel DSL (Heterogeneous CPU+GPU Dual Specialization)

[Issue #1367](../../../docs/issues/closed/1000-1499/1367-cogen-heterogeneous-cpu-gpu-dual-specialization-frontend.md) の実例です。単一のテンソル演算 DSL（`saxpy.tensor`）から、静的定数 `alpha` やテンソル形状・ストライドを `Now` ステージで完全蒸発させつつ、以下を **単一レイアウト表（SSOT）** から同時生成します。

- ホスト C99 起動 ABI ヘッダ（`<name>_host_abi.h`、`_Static_assert(sizeof/offsetof)` 付き）
- ホスト Scheme ディスパッチ記述子（`<name>_host.scm`）
- 検証済み `L_gpu_kernel` IR（`<name>_kernel.scm`）
- デバイス PTX（`<name>.ptx`）、WGSL（`<name>.wgsl`）、CUDA C（`<name>.cu`）

## 実行例

```sh
# 1. Now ステージ CPU 参照実行
./bin/proteus run examples/dsl/tensor_kernel/tensor_interp.scm \
  --grammar examples/dsl/tensor_kernel/tensor.peg \
  --input examples/dsl/tensor_kernel/saxpy.tensor

# 2. Direct Cogen 異種混合 CPU+GPU 同時特化出力
./bin/proteus-cogen \
  --interpreter examples/dsl/tensor_kernel/tensor_interp.scm \
  --grammar examples/dsl/tensor_kernel/tensor.peg \
  --input examples/dsl/tensor_kernel/saxpy.tensor \
  --emit-gpu=all -o build/tensor_out
```

関連実装: [cogen_gpu.scm](../../../src/workbench/cogen_gpu.scm), [gpu_kernel_ir.scm](../../../src/lir/gpu_kernel_ir.scm), [195_backend_ptx.scm](../../../src/backends/gpu/195_backend_ptx.scm), [196_backend_wgsl.scm](../../../src/backends/gpu/196_backend_wgsl.scm)
