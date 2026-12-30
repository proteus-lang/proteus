---
ID: 1404
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DCE 次世代基盤 Phase D3: CFG 簡約・局所 DSE・スローパス剪定の宣言的パターン書換えルール化 ＆ Peephole / Axiom 健全性検証接続 (ID: 1404)

## 1. 概要 / Summary
[DSN-33-15](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 3 層（Layer 3）として、[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)（Phase A0 定数分岐畳み込み・A1b B1〜B4 CFG 簡約・A1c オーバーフロー降格／死ストア除去）および [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) に手書きで埋め込まれている局所／CFG 書換え規則を宣言的パターン書換えルール表（`define-lir-picopass` / `fuse-cfg-rules`）へ抽出する。

抽出した全ルールを [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)（[DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）および Axiom `(proteus axiom equiv)`（[DSN-33-46](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)）へ接続し、DCE 変換規則の健全性を機械的に検証できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§2, §6.2 Layer 3, §6.3 Phase D3）
  - [DSN-33-12 階層型最適化パイプライン設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1349 (定数・範囲スローパス除去)](./closed/1000-1499/1349-dce-phase3-const-range-slowpath-pruning-in-lir.md), [Issue #1350 (CFG 簡約)](./closed/1000-1499/1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md), [Issue #1354 (不動点反復 DCE)](./closed/1000-1499/1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md), [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 前提 Issue:
  - [Issue #1402 (DCE Phase D1: `define-lir-op` メタデータ SSOT 拡張)](./closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
  - [Issue #1403 (DCE Phase D2: 統一 `ProgramFacts` ＆ 依存グラフ)](./closed/1000-1499/1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md)
- 連携 Issue:
  - [Issue #1396 (工学的第3二村射影・中下位 LIR Picopass 全面展開)](./1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)
  - [Issue #1346 (Axiom PCO / Peephole 網羅 LRAT 検証接続)](./1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)
- [ ] [nanopass_meta.scm](../../src/core/nanopass_meta.scm)
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification`

> （`polish-issue` フェーズで詳細化予定）

1. [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)（A0 定数分岐畳み込み・A1b B1〜B4 CFG 簡約・A1c オーバーフロー降格／死ストア除去）および [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) の局所・CFG 変換規則を、`define-lir-picopass` / `fuse-cfg-rules`（`#1396` と基盤共有）ベースの宣言的ルール表へ抽出する。
2. 抽出したルール定義メタデータを [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) および Axiom `(proteus axiom equiv)` 検証パイプラインへ投入し、不健全な変換規則の反例を自動検出する。
3. 既存 `test_backend_dce_ratchet` および全バックエンド意味等価テストで退行ゼロを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] A0 / A1b / A1c / `133a` の主要書換え規則が宣言的ルール表へ抽出され、単一走査で実行されること
- [ ] 抽出した全ルールが `peephole_exhaustive_verifier.scm` / Axiom 健全性検証へ接続され、不健全反例が 0 件であること
- [ ] `make test_backend_dce_ratchet`（100% PASS）・`make check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2 == stage3`）・`make verify_zero_gauche`・`make lint_sexpr` がすべて PASS すること
