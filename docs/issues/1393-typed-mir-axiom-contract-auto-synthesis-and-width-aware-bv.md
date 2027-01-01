---
ID: 1393
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Typed `L_mir_ssa` ↔ Axiom (`typed_lir.scm` / `bv_solver.scm`) 型契約自動合成 ＆ 幅認識ビットベクトル検証 (ID: 1393)

## 1. 概要 / Summary
Axiom 検証層（[typed_lir.scm](../../src/axiom/typed_lir.scm) の `define-lir-contract` および [symexec.scm](../../src/axiom/equiv/symexec.scm) / [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)）は、Untyped な `L_lir_core` / `L_lir_mach` に対して外付けで `:reg-types` や `:borrow` 契約を重ねて検証する設計となっている。しかし現状は `:reg-types` を手動記述する必要があり、さらに記号実行・ビットブラスト SAT 側が機械型幅（8/16/32-bit vs 64-bit）を `L_mir_ssa` から自動取得できていないため、32-bit 以下の演算でも不要に 64-bit 幅の SAT 変数を展開している。

本 Issue では、[Issue #1388](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) / [Issue #1389](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md) の Typed `L_mir_ssa` から `define-lir-contract` の `:reg-types` を自動合成し、ユーザー・AI が記述する契約を所有権・境界・停止性（`:borrow ro/rw`, `:decreases`）に集中させるとともに、`symexec.scm` / `bv_solver.scm` へ正確なビット幅と符号性を自動供給して形式検証を高速化する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./closed/1000-1499/1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
- 関連資料 ＆ 連携 Issue:
  - [DSN-33-46 Axiom 形式検証 ＆ 等価性証明アーキテクチャ設計書](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1343 (Axiom `bv_solver`/`symexec` 演算カバレッジ拡張)](./closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1345 (Axiom `typed_lir` 依存長スライス ＆ 並行 `Meets` 拡張)](./closed/1000-1499/1345-axiom-typed-lir-dynamic-slice-bounds-and-concurrent-atomic-meets.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)（Typed `L_mir_ssa` からの `:reg-types` 自動合成 ＆ 既存 `:borrow` / `:decreases` 契約とのマージ・矛盾 Fail-Closed 検出）
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm) / [normalize.scm](../../src/axiom/equiv/normalize.scm) / [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)（`mty` 由来ビット幅・符号性の記号実行／ビットブラスト反映）
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)（PCO 封印パイプラインとの型契約連動）
- [ ] `tests/axiom/`（`:reg-types` 自動合成・矛盾拒否・32-bit 幅 SAT 高速化の単体・統合テスト追加）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細な自動合成ルール・TCB 最小性・CWE 検証要件を確定する -->
Target Branch: `feat/1393-typed-mir-axiom-contract-auto-synthesis`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的なテスト基準・TCB 境界条件を確定する -->
- [ ] Typed `L_mir_ssa` から `:reg-types` 契約が自動合成され、明示契約との型矛盾が Fail-Closed 拒否されること
- [ ] `symexec` / `bv_solver` が 8/16/32-bit 型幅を活かした等価性検証を実行でき、`test_axiom_typed_lir`・`test_axiom_kernel`・Proteus 5 大品質ゲートが 100% PASS すること
