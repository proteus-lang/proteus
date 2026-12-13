---
ID: 1109
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Phase 3: S 式リンタ（lint_sexpr / test_lint_sexpr）の Proteus Scheme セルフホスト化 ＆ AOT ツール化 (ID: 1109)

## 1. 概要 / Summary
`scripts/lint_sexpr.py`（897 行）および `tests/compiler/test_lint_sexpr.py` を Proteus Scheme で再実装する。ブートストラップ前ゲート・`pre-commit` で毎回高速に実行される要件を満たすため、`bin/proteus-boot` または専用 AOT バイナリによる実行方式・フォールバック方針を含めて設計・移行する。

---

## 2. トレーサビリティ / Traceability
- 関連資料: [docs/processes/MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/lint_sexpr.py](../../scripts/lint_sexpr.py)
- [ ] [tests/compiler/test_lint_sexpr.py](../../tests/compiler/test_lint_sexpr.py)
- [ ] [Makefile](../../Makefile)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)
- [ ] [.github/workflows/ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1109-self-host-lint-sexpr-in-proteus-scheme`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] S 式リンタおよび単体テストが Proteus Scheme で実装され、既存の全ルール（括弧深度・文字列・ブロックコメント・自己ホスティング制約検査）を網羅すること
- [ ] `pre-commit`・CI・ブートストラップ前ゲートで Python 版と同等以上の速度・精度で動作すること
