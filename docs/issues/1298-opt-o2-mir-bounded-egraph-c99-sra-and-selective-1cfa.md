---
ID: 1298
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 最適化基盤 Phase O2: MIR 有界基本ブロック e-graph（等式飽和）・C99 ローカル構造体 SRA・MIR 共通インライン＆選択的 1-CFA (ID: 1298)

## 1. 概要 / Summary
Phase O1（[Issue #1297](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)）で整備した単一責務 Nanopass 基盤の上に、**Phase Ordering 問題の根本解決とデータ表現最適化** を担う 3 つの高 ROI アルゴリズムを導入する（**最適化基盤 Phase O2**）。

- **有界基本ブロック e-graph（`src/lir/132c0_mir_egraph.scm`）**: [normalize.scm](../../src/axiom/equiv/normalize.scm) の Hash-Consing DAG 設計を応用し、`L_mir_ssa` 基本ブロック内の純粋算術・ビット演算 DAG に等式飽和とコスト最小抽出を適用する。ノード数・反復回数に厳格な上限（CWE-400 防御）を設け、手書き畳み込み規則の順序依存・肥大化を解消する。
- **C99 ローカル構造体 SRA（MIR 層）**: [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm) を拡張し、アドレス非エスケープの C99 ローカル `struct` 各フィールドを独立した SSA 仮想レジスタへ分解する（Lua / CPython の短命構造体スタックスロット負荷を削減）。
- **MIR 共通インライン ＆ 選択的 1-CFA**: Scheme / C99 双方で再利用可能な MIR インライン化経路を整えるとともに、`080b_cfa_monomorph.scm` にて全プログラム状態爆発を避ける **予算制御付き選択的 1-CFA**（高階イテレータ `map` / `fold` / 局所クロージャループ限定）を追加する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/lir/132c0_mir_egraph.scm`（新規）
- [ ] [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [tests/lir/](../../tests/lir/)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1298-opt-o2-egraph-c99-sra-1cfa`

> （`polish-issue` フェーズで詳細化予定）

1. `132c0_mir_egraph.scm` に Hash-Consing / Union-Find ベースの有界 e-graph エンジン・等式規則（`define-picopass` 互換表現）・命令数/レジスタ負荷コスト抽出器を実装し、`%poison` / `%ub` 保存を厳守する。
2. `132b_c99_mem2reg.scm` に非エスケープ C99 ローカル構造体のフィールド分割 SRA（`femto` 非エスケープ解析＋`pico` 置換）を追加する。
3. Scheme 側の高階イテレータ（`map` / `fold` / 局所ループ）を対象とした予算付き選択的 1-CFA と、MIR 共通小関数インライン経路を実装する。
4. e-graph 予算上限（CWE-400）負例、SRA マイクロベンチ、Axiom / 4-way / UBSan / EMI 差動検証を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 有界 e-graph が CWE-400 予算テストおよび Axiom / 4-way / UBSan / EMI 差動検証を 100% PASS すること
- [ ] C99 ローカル構造体 SRA により対象マイクロベンチマークのスタック load/store 削減が実測されること
- [ ] 選択的 1-CFA がコンパイル時間・RSS 予算（`#1278`）内で高階関数脱仮想化を改善すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
