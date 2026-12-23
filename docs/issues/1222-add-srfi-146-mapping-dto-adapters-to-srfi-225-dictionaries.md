---
ID: 1222
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 225 汎用辞書インターフェースへの SRFI 146 マッピング DTO アダプタ追加 (ID: 1222)

## 1. 概要 / Summary
`lib/core/dictionary.scm`（SRFI 225）は現在 `alist`、`hash-table-dto`（SRFI 125）、`fxmapping-dto`（SRFI 224）の DTO アダプタを提供しているが、既実装の SRFI 146 イミュータブルマッピング（`(srfi 146)` / `(srfi 146 hash)`）向け DTO アダプタが未整備である。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [dictionary.scm](../../lib/core/dictionary.scm)
- [ ] [225.sld](../../lib/srfi/225.sld)
- [ ] [mapping.scm](../../lib/core/mapping.scm)
- [ ] [test_srfi_225.scm](../../tests/srfi/test_srfi_225.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1222-add-srfi-146-dto-adapters-to-srfi-225`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] SRFI 146（順序付き／ハッシュ）マッピングを SRFI 225 汎用辞書 API 経由で操作する DTO アダプタが提供されていること
- [ ] `tests/srfi/test_srfi_225.scm` にアダプタ検証ケースが追加され PASS すること
