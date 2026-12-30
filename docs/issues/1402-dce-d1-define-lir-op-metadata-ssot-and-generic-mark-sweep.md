---
ID: 1402
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE 次世代基盤 Phase D1: `define-lir-op` メタデータ SSOT 拡張（`:side-effect` / `:abi-resources`）＆ メタデータ駆動ジェネリック Mark-and-Sweep 統一 (ID: 1402)

## 1. 概要 / Summary
[DSN-33-15](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 1 層（Layer 1）として、[lir_semantics.scm](../../src/lir/lir_semantics.scm) の `define-lir-op` レジストリへ命令ごとの宣言的メタデータ属性（`:side-effect` および `:abi-resources`）を追加・完備する。

現在 [132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm)・[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)・[backend_driver.scm](../../src/backends/common/backend_driver.scm)・[nanopass_meta.scm](../../src/core/nanopass_meta.scm) に分散重複している手書きの命令分類テーブル（副作用有無・読み書きレジスタ・メモリ/FP/フラグ利用判定）を単一正本（SSOT）照会へ置換し、メタデータ駆動のジェネリック Mark-and-Sweep エンジンへ統一する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§1, §6.2 Layer 1, §6.3 Phase D1）
  - [DSN-33-42 LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§2 `define-lir-op`）
  - [Issue #1308 (出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1309 (出力 DCE Phase 2)](./closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
  - [Issue #1354 (Pass 135 有界不動点 DCE)](./closed/1000-1499/1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 連携 Issue:
  - [Issue #1403 (DCE Phase D2: 統一 `ProgramFacts` ＆ 依存グラフ)](./1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md)
  - [Issue #1404 (DCE Phase D3: 宣言的書換えルール ＆ 健全性検証)](./1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm)
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [backend_driver.scm](../../src/backends/common/backend_driver.scm)
- [ ] [nanopass_meta.scm](../../src/core/nanopass_meta.scm)
- [ ] [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep`

> （`polish-issue` フェーズで詳細化予定）

1. [lir_semantics.scm](../../src/lir/lir_semantics.scm) の `define-lir-op` に `:side-effect`（`pure` / `read-mem` / `write-mem` / `trap` / `call` / `barrier`）および `:abi-resources`（`mem` / `fregs` / `flags` / `heap` / `io` / `cc`）を追加し、全 LIR 命令のメタデータを Fail-Closed に完備する。
2. [132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm)・[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)・[backend_driver.scm](../../src/backends/common/backend_driver.scm)・[nanopass_meta.scm](../../src/core/nanopass_meta.scm) の重複した命令分類テーブルを、`define-lir-op` 照会 API および共通のメタデータ駆動ジェネリック Mark-and-Sweep エンジンへ置換する。
3. [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py) を拡張し、`:side-effect` / `:abi-resources` 未定義命令を Fail-Closed で検出する契約ゲートを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 全 LIR 命令に `:side-effect` / `:abi-resources` が定義され、欠落命令が契約ゲートで Fail-Closed 検出されること
- [ ] `132c6` / `135` / `backend_driver` / `nanopass_meta` の重複分類テーブルが `define-lir-op` SSOT 照会へ統一されていること
- [ ] `make test_backend_dce_ratchet`・`make check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2 == stage3`）・`make verify_zero_gauche`・`make lint_sexpr` がすべて PASS すること
