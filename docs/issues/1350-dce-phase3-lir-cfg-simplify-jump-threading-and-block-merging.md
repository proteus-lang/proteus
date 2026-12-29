---
ID: 1350
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3b: 汎用 LIR CFG 簡約パス（空ブロック・中継トランポリン除去、ジャンプスレッディング、単一先行ブロック統合） (ID: 1350)

## 1. 概要 / Summary
現行の出力では、実質的に直線コードである `fn___scheme_entry`（例：`(+ 1 1)`）であっても、以下の理由により中身が空または単一ジャンプだけの中継基本ブロック・中継ラムダが多数残存する。
- [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) の `bin_imm_done_*` や [128b_hot_cold_split.scm](../../src/lir/128b_hot_cold_split.scm) の `.L_hot_exit_*` が、スローパス消滅後や通常合流後に「単一先行・空ブロック」として残る。
- [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm) が基本ブロック境界ごとに `bb___scm_cont_*` 継続ラムダを生成するため、`bb___scm_cont_1` → `bb__x2e_bin_imm_done_1` → `bb__x2e_L_hot_exit_2` のように 2〜3 段の空トランポリン呼び出しが連鎖する。

本 Issue では、**全 5 バックエンド（Scheme / C / x86-64 / AArch64 / Wasm32）に共通して効く LIR CFG 簡約パス**を Pass 135（[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)）に実装し、冗長な中継ブロック・空ラベル・無駄なジャンプを根絶する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
  - [128b_hot_cold_split.scm](../../src/lir/128b_hot_cold_split.scm)
  - [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
- 連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
- [ ] [180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm)
- [ ] `tests/backend/test_backend_dce_cfg_simplify.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1350-dce-phase3-lir-cfg-simplify`

> （`polish-issue` フェーズで詳細化予定）

1. Pass 135 内に以下の 4 つの CFG 簡約変換（すべて自己ループ・`%blockaddr`/例外ハンドラ/スタックマップ参照ラベル保護付きの Fail-Closed 設計）を実装する。
   - **ジャンプスレッディング**: 空ブロック `L1: (%jump L2)` へのすべての参照を `L2` へ直接張り替え。
   - **フォールスルージャンプ除去**: 直後ブロックへの `(%jump L_next)` を削除。
   - **単一先行ブロック統合**: 外部参照も例外/継続エントリも持たず先行ブロックが 1 つだけのブロックを先行ブロック末尾へ融合。
   - **未参照ラベル除去**: どの命令からも参照されない `%label` を削除し、Scheme バックエンド側での不要な `letrec` / `bb___scm_cont_*` 分割を防止。
2. Scheme / C / x86-64 / AArch64 / Wasm32 全ターゲットで CFG 簡約前後の等価性を 5 系統差分オラクルで検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(+ 1 1)` の `--dce-output` 出力において、`bb___scm_cont_*` / `bb__x2e_bin_imm_done_*` / `bb__x2e_L_hot_exit_*` のような空の中継ブロック・中継ラムダが 0 個になること
- [ ] `%switch`・例外ハンドラ・スタックマップラベル・再帰ループを含む複雑な CFG でも誤統合が発生しないこと
- [ ] 全 5 バックエンド（Scheme / C / x86-64 / AArch64 / Wasm32）でブロック数・ラベル数削減と実行結果 100% 一致が確認できること
- [ ] `make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
