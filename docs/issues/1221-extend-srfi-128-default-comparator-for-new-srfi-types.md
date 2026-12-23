---
ID: 1221
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 128 default-comparator の新規 SRFI 型（SRFI 88/209/222 等）対応拡張 (ID: 1221)

## 1. 概要 / Summary
`lib/core/comparator.scm` の `default-comparator` は、新規追加された SRFI 型（SRFI 88 キーワード、SRFI 209 enum、SRFI 222 compound オブジェクト等）を専用の順序・ハッシュ・ディスジョイント型タグとして認識していない（現状、SRFI 88 キーワードはベクタ型タグ `7` に衝突する）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1213-make-srfi-88-keywords-disjoint-from-vectors.md](1213-make-srfi-88-keywords-disjoint-from-vectors.md)
  - [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [comparator.scm](../../lib/core/comparator.scm)
- [ ] [comparator_srfi228.scm](../../lib/core/comparator_srfi228.scm)
- [ ] [keyword.scm](../../lib/core/keyword.scm)
- [ ] [enum.scm](../../lib/core/enum.scm)
- [ ] [compound.scm](../../lib/core/compound.scm)
- [ ] [test_srfi_228.scm](../../tests/srfi/test_srfi_228.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1221-extend-default-comparator-for-new-srfi-types`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `default-comparator` が SRFI 88 / 209 / 222 等の新規型に衝突しない型タグ・全順序・ハッシュを提供すること
- [ ] `tests/srfi/test_srfi_228.scm` および比較器テスト群が PASS すること
