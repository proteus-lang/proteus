---
ID: 1217
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 新規実装 21 SRFI の cond-expand および (features) フィーチャ識別子登録 (ID: 1217)

## 1. 概要 / Summary
`src/core/helpers.scm:2499` と `lib/core/posix.scm:703-706` のフィーチャ一覧が `srfi-194` / `srfi-252` 止まりであり、本日実装された 21 本の SRFI のフィーチャ識別子（`srfi-35`, `srfi-88`, `srfi-89`, `srfi-139`, `srfi-166`, `srfi-178`, `srfi-179`, `srfi-188`, `srfi-190`, `srfi-196`, `srfi-209`, `srfi-210`, `srfi-212`, `srfi-213`, `srfi-216`, `srfi-217`, `srfi-222`, `srfi-223`, `srfi-224`, `srfi-225`, `srfi-228`）が未登録となっている。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [helpers.scm](../../src/core/helpers.scm)
- [ ] [posix.scm](../../lib/core/posix.scm)
- [ ] [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1217-register-new-srfis-in-cond-expand-features`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 21 SRFI の識別子が `src/core/helpers.scm` の `cond-expand` 判定と `lib/core/posix.scm` の `(features)` の双方に登録されていること
- [ ] コンパイル時 `cond-expand` および実行時 `(features)` の両方で全 21 識別子が正しく認識されること
