---
ID: 1389
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `verify-mir-ssa` 厳格型検査（`MIR-TYPE-001..004`）＆ ミューテーション DAST 連動 (ID: 1389)

## 1. 概要 / Summary
現行の `verify-mir-ssa`（[lir_verifier.scm](../../src/lir/lir_verifier.scm)）は、`L_mir_ssa` の基本構文スキーマと物理レジスタ非混入のみを検査しており、無型仮想レジスタ `(%reg x)` の混入、同一 SSA 仮想レジスタに対する定義・使用間の型不一致、`%block` パラメータと分岐実引数の型不整合、および命令オペコードとオペランド型の矛盾（例: `f64` 命令への `i64` 直接入力）を静的検出できていない。

本 Issue では、[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) の機械型 SSOT 上に Fail-Closed な SSA 型検査規則 `MIR-TYPE-001..004`（無型仮想レジスタ拒否・定義/参照型一意性・CFG エッジブロック引数型一致・命令オペランド/結果型整合および明示 `%bitcast` 必須化）を実装し、`132c0`〜`132c8` の MIR 最適化パス前後および IR ミューテーション DAST（[test_ir_mutation_dast.scm](../../tests/lir/test_ir_mutation_dast.scm)）で常時検証する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1294 (IR-V2: MIR/LIR ポストチェッカー ＆ Axiom パスブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1312 (IR ミューテーション DAST MIR SSA 3 重オラクル化)](./closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`verify-mir-ssa` への `MIR-TYPE-001..004` 厳格型検査追加）
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm) / [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm) / [132c1_mir_sccp.scm](../../src/lir/132c1_mir_sccp.scm) / [132c2_mir_gvn.scm](../../src/lir/132c2_mir_gvn.scm) / [132c3_mir_licm.scm](../../src/lir/132c3_mir_licm.scm) / [132c5_mir_loop_unroll.scm](../../src/lir/132c5_mir_loop_unroll.scm) / [132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm) / [132c7_mir_slp_vec.scm](../../src/lir/132c7_mir_slp_vec.scm) / [132c8_mir_inline.scm](../../src/lir/132c8_mir_inline.scm)（型保存適合監査・必要箇所の型明示補完）
- [ ] [test_ir_mutation_dast.scm](../../tests/lir/test_ir_mutation_dast.scm)（型保存ミューテータ ＆ `MIR-TYPE-001..004` 負例回帰テスト追加）
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)（MIR 最適化パス群の `:preserves` 型不変条件連携）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細なアルゴリズム・CWE-400 上限・段階的 strict 有効化計画を確定する -->
Target Branch: `feat/1389-verify-mir-ssa-strict-type-checker`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的なテスト項目を確定する -->
- [ ] `verify-mir-ssa` が `MIR-TYPE-001..004` の各違反を構造化診断付きで Fail-Closed 検出し、全正常 MIR 最適化出力を受理すること
- [ ] `test_ir_mutation_dast_smoke`・`test_ir_verify_parallel` および Proteus 5 大品質ゲートが 100% PASS すること
