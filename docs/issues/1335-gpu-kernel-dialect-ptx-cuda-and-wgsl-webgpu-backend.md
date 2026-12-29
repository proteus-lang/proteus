---
ID: 1335
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] データ並列 GPU カーネル方言 L_gpu_kernel と PTX（CUDA）/ WGSL（WebGPU Playground 統合）二正面バックエンド (ID: 1335)

## 1. 概要 / Summary
CPU バックエンド（x86-64 / AArch64 / C / Wasm32 / Scheme）の単純な横展開ではなく、**Direct Cogen（コンパイル時部分評価特化）** および **Synapse データプレーン（[DSN-37](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)）** の強みをアクセラレータ領域へ展開するため、GPU 向けコード生成基盤を設計・構築する。

GC・動的ヒープ割付・任意再帰を含む一般 LIR を直接 GPU 命令へ下ろすのは不向きであるため、**Phase O3（非エスケープ・静的領域証明）＋ Phase O4（ループ／ベクトル IR・非エイリアス証明）** を前提ゲートとした純粋データ並列カーネル方言 **`L_gpu_kernel`**（`global` / `shared` / `local` メモリ空間・スレッド ID・ワークグループバリア明示）を定義し、以下の二正面テキストエミッタを実装する。

1. **PTX バックエンド（`--target=ptx`）**: `nvcc` 非依存で NVIDIA CUDA ドライバへ直接投入できる PTX テキストを生成。
2. **WGSL バックエンド（`--target=wgsl`）**: ベンダー中立（NVIDIA / AMD / Apple Silicon）な WebGPU コンピュートシェーダを生成し、既存の **Proteus Wasm32 Web Playground** 上でのライブ実行デモおよびソフトウェア WebGPU（`wgpu`/Dawn 等）による CI 自動検証を可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [cogen.scm](../../src/workbench/cogen.scm)
- 前提 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: MIR ループ展開・SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/lir/gpu_kernel_ir.scm`（新規：`L_gpu_kernel` 方言定義・純粋性/非エスケープ/アドレス空間検証器）
- [ ] `src/backends/gpu/195_backend_ptx.scm`（新規：PTX テキストエミッタ）
- [ ] `src/backends/gpu/196_backend_wgsl.scm`（新規：WGSL コンピュートシェーダエミッタ）
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_gpu_ptx_wgsl_backend.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1335-gpu-kernel-dialect-ptx-and-wgsl`

> （`polish-issue` フェーズで詳細化予定）

1. `L_gpu_kernel` IR と静的検証器を実装し、動的割付・GC セーフポイント・未証明ポインタエイリアスを含むカーネルを Fail-Closed で拒否する（`GPU-KERNEL-001`）。
2. PTX（SM 7.0+ 互換）および WGSL（WebGPU 1.0 準拠）の二正面エミッタを実装し、同一カーネル（ベクトル加算・行列積・フィルタリング・Direct Cogen 特化済み DSL カーネル）から双方のシェーダを出力する。
3. CPU 参照実行（`<lir-vm>`）との数値一致オラクル、WGSL 静的検証（`naga` / `tint` 等）および PTX 構文検証、ならびに Playground プレビュー連携を整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `L_gpu_kernel` 検証器が非純粋・エスケープ・アドレス空間混在カーネルを Fail-Closed で拒否すること
- [ ] `--target=ptx` および `--target=wgsl` で代表データ並列カーネル（および Direct Cogen 特化カーネル）が正当な PTX / WGSL として生成され、構文・型検証器を PASS すること
- [ ] CPU `<lir-vm>` 参照実行と GPU（またはソフトウェア WebGPU）実行の結果が一致すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
