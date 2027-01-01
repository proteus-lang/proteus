---
ID: 1335
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] データ並列 GPU カーネル方言 L_gpu_kernel と PTX（CUDA）/ WGSL（WebGPU Playground 統合）二正面バックエンド (ID: 1335)

## 1. 概要 / Summary
純粋・非エスケープ・非割付のデータ並列 GPU カーネル方言 **`L_gpu_kernel`**（[src/lir/gpu_kernel_ir.scm](../../../../src/lir/gpu_kernel_ir.scm)）と、Fail-Closed 静的検証器（`GPU-KERNEL-001`）、1D/2D グリッド＋`barrier-workgroup` 対応の Pure-Scheme CPU 参照シミュレータ、および **PTX（CUDA SM 7.0+）**（[src/backends/gpu/195_backend_ptx.scm](../../../../src/backends/gpu/195_backend_ptx.scm)）／**WGSL（WebGPU 1.0）**（[src/backends/gpu/196_backend_wgsl.scm](../../../../src/backends/gpu/196_backend_wgsl.scm)）の二正面テキストエミッタを実装した。

## 2. 設計・実装 / Design & Security
- **`L_gpu_kernel` IR・検証器・シミュレータ（[src/lir/gpu_kernel_ir.scm](../../../../src/lir/gpu_kernel_ir.scm)）**:
  - 表面構文: `(define-gpu-kernel (<name> (<param> <type>) ...) (workgroup-size <wx> <wy> <wz>) [(shared ...)] <body...>)`
  - 明示アドレス空間: `global`, `const-global`, `shared`, `local`
  - 厳格スカラー型: `i32`, `u32`, `i64`, `f32`, `f64`, `(ptr <space> <elem>)`
  - `verify-gpu-kernel-ir`（`GPU-KERNEL-001` Fail-Closed）: GC 割付・クロージャ・再帰・`addrspace-cast`・`const-global` への `store`・重複／エイリアス引数・`workgroup-size` 範囲外（`1..1024`）を拒否
  - `gpu-kernel-simulate`: `barrier-workgroup` でフェーズ分割実行する Pure-Scheme CPU 参照シミュレータ
- **PTX エミッタ（[src/backends/gpu/195_backend_ptx.scm](../../../../src/backends/gpu/195_backend_ptx.scm)、`--target=ptx`）**:
  - `.version 7.0` / `.target sm_70` / `.address_size 64`、`.visible .entry`、`bar.sync 0;`、`ld.global`/`st.global`/`ld.shared`/`st.shared` を決定論出力
- **WGSL エミッタ（[src/backends/gpu/196_backend_wgsl.scm](../../../../src/backends/gpu/196_backend_wgsl.scm)、`--target=wgsl`）**:
  - `@group(0) @binding(N) var<storage, read|read_write>`、`var<workgroup>`、`@compute @workgroup_size(wx, wy, wz)`、`workgroupBarrier()` を決定論出力

## 3. 実測・検証結果
- **`tests/backend/test_gpu_ptx_wgsl_backend.sh`**: **5/5 グループ PASS**
  - `vec_add` / `saxpy` / `shared_scale` の PTX / WGSL バイト決定論生成: **PASS**
  - PTX SM 7.0+ / WGSL WebGPU 1.0 構造検証: **PASS**（検証環境に `naga`/`tint`/`ptxas` 不在のため組み込み構造検証＋存在時オプション呼出）
  - Fail-Closed `GPU-KERNEL-001` / CWE-22 負テスト 6 件（`make-vector`, `lambda`, `addrspace-cast`, `const-global` への `store`, `workgroup-size 2048`, `-o ../outside_gpu_1335.ptx`）: **ALL PASS**
  - CPU 参照シミュレータ数値オラクル（`vec_add` および `barrier-workgroup` 付き `shared_scale`）: **PASS**
  - stdout 出力（`-o` 省略時）: **PASS**
- **3 段階 `./bootstrap.sh`**: **PASS**（全 18 モジュール + `stage2-modular == stage3-modular` ビット完全一致、SHA-256: `40b42df31db524e0868f624abbedc85796475fd1076bce49f81a4056ab3ceb59`）
- **`make -j4 jit cng vm`**: **PASS**
- **`make test_verify_regression`**: **73/73 PASS**
- **`SKIP_STATIC_GATES=1 make test_fast`**: **PASS**
- **`bash .githooks/pre-commit`**: **PASS**

## 4. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [cogen.scm](../../../../src/workbench/cogen.scm)
  - [Issue #1300 (最適化基盤 Phase O4: MIR ループ展開・SLP 自動ベクトル化)](1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)

## 5. 変更ファイル / Changed Files
- [x] [src/lir/gpu_kernel_ir.scm](../../../../src/lir/gpu_kernel_ir.scm)（新規）
- [x] [src/backends/gpu/195_backend_ptx.scm](../../../../src/backends/gpu/195_backend_ptx.scm)（新規）
- [x] [src/backends/gpu/196_backend_wgsl.scm](../../../../src/backends/gpu/196_backend_wgsl.scm)（新規）
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [tests/backend/test_gpu_ptx_wgsl_backend.sh](../../../../tests/backend/test_gpu_ptx_wgsl_backend.sh)（新規）
- [x] `bin/proteus-boot` および公開ハッシュ同期ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）

## 6. 完了条件 / Success Criteria (DoD)
- [x] `L_gpu_kernel` 検証器が非純粋・エスケープ・アドレス空間混在カーネルを `GPU-KERNEL-001` で Fail-Closed 拒否する。
- [x] `--target=ptx` および `--target=wgsl` で代表データ並列カーネル（`vec_add`・`saxpy`・`shared_scale`）が決定論生成され、組み込み構造検証（および存在時は `naga`/`ptxas`）を PASS する。
- [x] CPU 参照シミュレータによる 1D/2D グリッド実行結果が期待値と一致し、CWE-20 / CWE-22 / CWE-94 負テストが PASS する。
- [x] `make verify_zero_gauche`、`make lint_sexpr`、3 段階 `./bootstrap.sh`、`make -j4 jit cng vm`、`pre-commit`、`test_fast`、`test_verify_regression` がすべて PASS する。
