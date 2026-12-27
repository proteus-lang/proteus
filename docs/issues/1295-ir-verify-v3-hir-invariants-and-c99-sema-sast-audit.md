---
ID: 1295
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] IR 検証 Phase V3: HIR 盲点の解消（Scheme 040〜120 不変条件＆前後評価オラクル・C99 sema 型付き AST / Self-SAST 監査） (ID: 1295)

## 1. 概要 / Summary
Scheme フロントエンド（`040_analysis`〜`120_alias_escape`）および C99 フロントエンド（`sema.scm` 型付き AST）に残る **HIR 層の検証盲点** を解消する（IR 検証 **Phase V3**）。

- **Scheme HIR 不変条件＆前後評価オラクル**: [verifier.scm](../../src/core/verifier.scm) に軽量 O(N) チェッカーを追加し、[050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)（融合・畳み込み後の副作用順序・変数捕捉禁止）・[060_lvn.scm](../../src/frontends/scheme/060_lvn.scm)・[090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)（型アノテーション整合）・[100_contify.scm](../../src/frontends/scheme/100_contify.scm)（継続化後の非エスケープ）・[120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)（保守的エスケープ解析不変条件）を検査する。あわせて軽量 HIR 参照評価器＋SRFI 252 PBT により、`030 → 050 → 070 → 110` の前後意味等価性を差動検証する（`--verify-each-pass-hir` 相当）。
- **C99 HIR 型付き AST ＆ Self-SAST 監査**: [c_driver.scm](../../src/driver/c_driver.scm) の `--verify-ir=fast|full` 経路で [sema.scm](../../src/frontends/c99/sema.scm) 直後の `verify-c99-ast`（[c_lang.scm](../../src/frontends/c99/c_lang.scm)）を接続・拡充し、解決済み型・構造体サイズ／整列／SysV 戻り値ピース整合・`lvalue`／整数拡張不変条件を検査する。あわせて [sast.scm](../../src/core/sast.scm) の C99 HIR ルール（`SAST-CWE-134/190/195/20`, `SAST-MACRO-001`）を統合し、OASIS SARIF 2.1.0 出力を検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE 設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1293 (Phase V1: 既存 SAST/DAST/Axiom の CI 統合・ゼロ Gauche 化・--verify-ir CLI)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
- 後続 Issue:
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [verifier.scm](../../src/core/verifier.scm)
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [060_lvn.scm](../../src/frontends/scheme/060_lvn.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] [100_contify.scm](../../src/frontends/scheme/100_contify.scm)
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)
- [ ] [c_lang.scm](../../src/frontends/c99/c_lang.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [tests/compiler/](../../tests/compiler/)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1295-ir-verify-v3-hir-invariants`

> （`polish-issue` フェーズで詳細化予定）

1. `verifier.scm` に Scheme HIR パス（`050`/`060`/`090`/`100`/`120`）の O(N) 不変条件チェッカーを追加し、正常系・故障注入負例テストを作成する。
2. 軽量 HIR 参照評価器と SRFI 252 プロパティテストで `030 → 050 → 070 → 110` 変換の前後等価性を自動検証する。
3. `c_driver.scm` の `--verify-ir=fast|full` 経路で `sema.scm` 直後に拡張 `verify-c99-ast` を常設接続する。
4. `sast.scm` の C99 HIR 監査ルール（`SAST-CWE-134/190/195/20`, `SAST-MACRO-001`）を代表コーパスで検証し、SARIF 2.1.0 出力整合を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Scheme HIR 不変条件（`050`/`060`/`090`/`100`/`120`）および SRFI 252 HIR 前後等価性 PBT が正常系・故障注入負例ともに PASS すること
- [ ] C99 `sema` 型付き HIR に対する `verify-c99-ast` と Self-SAST（`SAST-CWE-134/190/195/20`）・SARIF 2.1.0 出力テストが PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
