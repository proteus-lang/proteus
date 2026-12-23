---
ID: 1219
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Issue 台帳の Closed 行のセクション移設と R7RS 準拠表リンク記法の統一 (ID: 1219)

## 1. 概要 / Summary
`docs/issues/README.md` において、本日クローズされた #1155〜#1174・#1176（および一部既存の Closed Issue）が `## 1. 進行中・未着手 Issue 一覧 (Open Issues)` テーブルに残ったままになっている。これらを `## 2. 完了・クローズ済み Issue 一覧 (Closed Issues)` テーブルへ移設する。

あわせて、`docs/ref_r7rs_compliance.md` の実装リンク列において一部（例: SRFI 35 が相対ファイルリンクではなく `(srfi 35)` のテキスト表記）で不統一になっている記法を相対パスリンクに統一する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [README.md](README.md)
  - [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [README.md](README.md)
- [ ] [ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `docs/1219-reconcile-issue-ledger-and-compliance-links`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `docs/issues/README.md` の `## 1. 進行中・未着手 Issue 一覧` に `Closed` 状態の行が残っていないこと
- [ ] `docs/ref_r7rs_compliance.md` の本日追加 21 SRFI 分の実装リンクが相対ファイルリンク記法で統一されていること
