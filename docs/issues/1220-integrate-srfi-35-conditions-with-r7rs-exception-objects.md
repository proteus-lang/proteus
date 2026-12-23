---
ID: 1220
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 35 コンディション階層と R7RS 例外・エラーオブジェクト（error / error-object? / guard）の統合 (ID: 1220)

## 1. 概要 / Summary
`lib/core/condition.scm` が定義する `&error` / `error?` / `message-condition?` は、R7RS `error` 手続き（`lib/core/exception.scm`）が送出するエラーオブジェクトとは独立した別系統のレコードになっているため、`guard` 内で捕捉した R7RS エラーを SRFI 35 述語で判定・抽出できない。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [condition.scm](../../lib/core/condition.scm)
- [ ] [exception.scm](../../lib/core/exception.scm)
- [ ] [35.sld](../../lib/srfi/35.sld)
- [ ] [test_srfi_35.scm](../../tests/srfi/test_srfi_35.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1220-integrate-srfi-35-conditions-with-r7rs-exceptions`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] R7RS `error` が送出したオブジェクトを `guard` 内で SRFI 35 の `error?` / `message-condition?` / `condition-message` 等で一貫して判定・参照できること
- [ ] 既存の R7RS 例外テストおよび `tests/srfi/test_srfi_35.scm` が PASS すること
