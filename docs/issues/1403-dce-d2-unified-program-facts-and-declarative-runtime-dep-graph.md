---
ID: 1403
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE 次世代基盤 Phase D2: 抽象解釈による統一 `ProgramFacts` レコード導入 ＆ 全 5 バックエンド向けランタイム依存グラフのデータ駆動化 (ID: 1403)

## 1. 概要 / Summary
[DSN-33-15](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 2 層（Layer 2）として、`%lir-program` に対して 1 回の抽象解釈／単調データフロー解析で算出する不変レコード `ProgramFacts` を導入する。

定数・区間・タグマスク情報（`#1349`）、メモリ／ヒープ／`sp`／`tls`／Write-Only グローバル情報（`#1351`）、`fregs`／`flags`／ライブ GPR 情報（`#1352`）、および `scm-cc?`／エントリ戻り値タグマスク情報（`#1353`）を `ProgramFacts` に集約し、Pass 135 と全 5 バックエンド（Scheme / Portable C / x86-64 / AArch64 / Wasm32）で再走査ゼロの読み取り専用共有消費へ移行する。あわせて、各バックエンドに散在するアドホックなヘルパー剪定条件分岐を宣言的なランタイムヘルパー依存グラフへデータ駆動化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§3, §6.2 Layer 2, §6.3 Phase D2）
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [Issue #1349 (定数・範囲スローパス除去)](./closed/1000-1499/1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)〜[Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 前提 Issue:
  - [Issue #1402 (DCE Phase D1: `define-lir-op` メタデータ SSOT 拡張)](./closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
- 連携 Issue:
  - [Issue #1404 (DCE Phase D3: 宣言的書換えルール ＆ 健全性検証)](./1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [backend_driver.scm](../../src/backends/common/backend_driver.scm)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm) / [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm) / [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph`

> （`polish-issue` フェーズで詳細化予定）

1. `%lir-program` から `define-lir-op` メタデータ（`#1402`）を参照して 1 回の単調解析で構築する不変レコード `ProgramFacts`（区間/タグマスク・メモリ/ヒープ/`sp`/`tls`/Write-Only グローバル・`fregs`/`flags`/ライブ GPR・`scm-cc?`/戻り値タグマスク）を [backend_driver.scm](../../src/backends/common/backend_driver.scm) に整備する。
2. [135_lir_dce.scm](../../src/lir/135_lir_dce.scm) および全 5 バックエンドの個別スキャン処理を `ProgramFacts` からの読み取り専用参照へ統一し、重複走査と判定乖離を排除する。
3. 各バックエンドのランタイムヘルパー／スタブ剪定条件分岐を宣言的な依存グラフ（データ駆動 BFS 閉包）へ置換する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `ProgramFacts` が 1 回の解析で算出され、Pass 135 と全 5 バックエンドで読み取り専用に共有消費されること
- [ ] 各バックエンドのランタイムヘルパー依存閉包が宣言的データ表から算出されること
- [ ] 全 5 バックエンドの出力サイズが既存ベースライン（`make test_backend_dce_ratchet`）以下を維持し、意味等価性およびコンパイル時間・RSS が悪化しないこと
- [ ] `make check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2 == stage3`）・`make verify_zero_gauche`・`make lint_sexpr` がすべて PASS すること
