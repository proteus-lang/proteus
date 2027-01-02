---
ID: 1457
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] define-dsl-policy 向けポスト最適化 Axiom バックエンド定数時間性（CT）保存検証ゲート接続 (ID: 1457)

## 1. 概要 / Summary
Issue #1368 の `<dsl>c` 内蔵定数時間性（CT）検証は AST / 簡易 LIR レベルで `:secret` 依存分岐・メモリアクセス・除算を検出するが、下流 x86-64 / AArch64 / Wasm バックエンドの最適化後に分岐が再導入されないこと（機械語レベルの CT 保存）までは保証していない。

本 Issue では、`define-dsl-policy`（`:const-time #t`）付き `--target=elf|shared|wasm` ビルドにおいて [security_check.scm](../../src/axiom/equiv/security_check.scm) をポスト最適化ゲートとして接続し、DSL ソースから最終機械語まで一貫した CT 保証を確立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1368 (DSL 特化セキュリティ検証パス自動合成)](./closed/1000-1499/1368-cogen-auto-synthesized-dsl-security-const-time-and-fuel-passes.md)
  - [security_check.scm](../../src/axiom/equiv/security_check.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [security_check.scm](../../src/axiom/equiv/security_check.scm)
- [ ] [test_cogen_dsl_security_policy.sh](../../tests/workbench/test_cogen_dsl_security_policy.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1457-cogen-post-opt-axiom-ct-preservation`

1. <!-- polish-issue フェーズで具体化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで具体化 -->
