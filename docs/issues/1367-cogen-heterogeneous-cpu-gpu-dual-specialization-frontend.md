---
ID: 1367
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen 異種混合（CPU ホスト＋GPU デバイス）同時特化フロントエンド（L_gpu_kernel / PTX / CUDA C 向け構造体レイアウト SSOT 連携） (ID: 1367)

## 1. 概要 / Summary
GPU バックエンド本体（`L_gpu_kernel` 方言 → PTX / WGSL 出力）は [Issue #1335](./closed/1000-1499/1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md) で構築する一方、数値計算・配列処理・テンソル演算向けの独自 DSL を書くユーザーにとっては「ホスト側（CPU / Synapse バッファ管理・カーネル起動引数）とデバイス側（GPU カーネル）の双方を別々に書くと構造体レイアウトや型・次元がズレる」ことが最大の実務課題となる。

本 Issue では、Direct Cogen（[cogen.scm](../../src/workbench/cogen.scm) / `(proteus workbench stage)`）を異種混合（CPU＋GPU）同時特化フロントエンドへ拡張し、単一の S 式 DSL 評価器から **`Now` ステージでループ境界・形状・型タグ・静的パラメータを完全に蒸発させたうえで、ホスト起動コード（CPU / Synapse）とデバイスカーネル（`L_gpu_kernel` → PTX / CUDA C / WGSL）を同一のメモリレイアウト SSOT から同時生成**できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [cogen.scm](../../src/workbench/cogen.scm)
- 前提・連携 Issue:
  - [Issue #1335 (データ並列 GPU カーネル方言 L_gpu_kernel と PTX / WGSL バックエンド)](./closed/1000-1499/1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md)
  - [Issue #1363 (Direct Cogen PSDS フィールド粒度 BTA)](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)
- [ ] `src/workbench/cogen_gpu.scm`（新規：異種混合 CPU/GPU 特化分割＆共通構造体 ABI 生成）
- [ ] `examples/dsl/tensor_kernel/`（新規：配列・テンソル演算 DSL 同時特化サンプル）
- [ ] `tests/workbench/test_cogen_heterogeneous_gpu.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1367-cogen-heterogeneous-cpu-gpu-frontend`

> （`polish-issue` フェーズで詳細化予定）

1. `(proteus workbench stage)` にデータ並列カーネル注釈（`@gpu-map` / `@gpu-reduce` / 静的テンソル形状・ストライド）を追加し、`Now` ステージでループ境界・次元オフセット・型タグを完全消去して `L_gpu_kernel` IR を抽出する。
2. 単一の型・レイアウト記述から、ホスト側 C99/Scheme ラッパ（バッファサイズ計算・オフセット・カーネルディスパッチ記述子）とデバイス側カーネル（PTX / CUDA C / WGSL）を同時に出力し、レイアウト不一致を構造的にゼロ化する。
3. GPU 非搭載 CI 環境でも、ホスト参照評価（`Now`）と出力カーネル構文・型検証・CPU エミュレーション実行の一致を検証するテストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 単一のテンソル／配列 DSL 評価器から、静的形状・型タグが蒸発した GPU カーネル（PTX / CUDA C / WGSL）と整合するホスト側ディスパッチ定義が同時生成されること
- [ ] ホスト側・デバイス側の構造体オフセットおよび引数 ABI が単一レイアウト表から一致生成されることが自動検証されること
- [ ] GPU 非適格な DSL 構文（動的ヒープ割付・未解決エスケープ）が `DualSourceSpan` 付きで Fail-Closed 診断されること
- [ ] `make test_workbench_cogen`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
