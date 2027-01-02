---
ID: 1369
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen 自己再生固定点（make test_cogen_fixpoint）＆ 四重差分オラクルの多言語拡張（Scheme＋第 2 言語）および CI 必須ゲート化 (ID: 1369)

## 1. 概要 / Summary
現在、[mk/test_compiler.mk](../../mk/test_compiler.mk)（L470〜482）には [test_case_c_offline_futamura_cogen.scm](../../tests/workbench/test_case_c_offline_futamura_cogen.scm) および [test_quadruple_futamura_oracle.scm](../../tests/workbench/test_quadruple_futamura_oracle.scm) が存在するものの、以下の課題が残っている。

1. **CI 未編入・検証範囲の限定性**: [ci.yml](../../.github/workflows/ci.yml)（L83）では `test_workbench_cogen` のみ実行されており、Scheme 自己再生サイクルや四重差分オラクル（`Now` / `Case-A` / `Case-B` / `Case-C`）が CI の必須ゲートになっていない。またテスト入力も単一行の `(let ((a (+ 10 5))) (* a 2))` 程度に留まっている。
2. **第 2 言語での汎用性未実証**: Direct Cogen が Scheme 専用に過適合しておらず、別構文・別意味論の言語（例：ループ・関数・配列・ローカル変数を持つ C99 サブセットまたはミニ Python サブセット）でも同一の二村射影・自己再生・四重差分オラクルが完走することの継続的実証ゲートがない。

本 Issue では、Scheme（拡張ベンチマーク群＋セルフホスト固定点）と第 2 言語の双方をカバーする **`make test_cogen_fixpoint`** を整備し、CI 必須ゲートとして常設化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [test_case_c_offline_futamura_cogen.scm](../../tests/workbench/test_case_c_offline_futamura_cogen.scm)
  - [test_quadruple_futamura_oracle.scm](../../tests/workbench/test_quadruple_futamura_oracle.scm)
  - [ci.yml](../../.github/workflows/ci.yml)
- 連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./closed/1000-1499/1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1363 (PSDS フィールド粒度 BTA)](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](./closed/1000-1499/1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [test_case_c_offline_futamura_cogen.scm](../../tests/workbench/test_case_c_offline_futamura_cogen.scm)
- [ ] [test_quadruple_futamura_oracle.scm](../../tests/workbench/test_quadruple_futamura_oracle.scm)
- [ ] `tests/workbench/test_cogen_second_lang_fixpoint.sh`（新規：第 2 言語［Mini-C / Mini-Py サブセット］四重オラクル＆固定点テスト）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1369-cogen-multilang-fixpoint-ci-gate`

> （`polish-issue` フェーズで詳細化予定）

1. Scheme 側四重差分オラクル（`Now` / `Case-A` / `Case-B` / `Case-C`）および自己再生固定点テストの題材を、再帰・クロージャ・分岐・let 束縛・算術境界値を含む実用テスト群（15 ケース以上）へ拡充し、手書き AOT コンパイラ出力との結果完全一致を検証する。
2. 第 2 言語（ループ・条件分岐・関数定義・配列操作を備えた Mini-C または Mini-Python サブセットの `.peg`＋ステージ多相評価器）に対して、Direct Cogen → スタンドアロン `<lang>c` 生成 → ゲストプログラムコンパイル → `Now` 評価との差分一致・2 段再現性（決定論的バイナリ一致）を検証する。
3. `build/tests/$@/` 隔離規約（`#1314`）準拠の **`make test_cogen_fixpoint`** を [test_compiler.mk](../../mk/test_compiler.mk) に定義し、[ci.yml](../../.github/workflows/ci.yml) へ必須ゲートとして編入する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make test_cogen_fixpoint` で Scheme 四重差分オラクル（15 ケース以上）＋自己再生固定点が 100% PASS すること
- [ ] 第 2 言語（ループ・関数・配列付き）で Direct Cogen による `<lang>c` 生成・ゲスト実行・`Now` 評価一致・決定論的再現性が 100% PASS すること
- [ ] `make test_cogen_fixpoint` が [ci.yml](../../.github/workflows/ci.yml) の必須ゲートとして登録され、ゼロ Gauche 依存で実行時間予算内に完了すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
