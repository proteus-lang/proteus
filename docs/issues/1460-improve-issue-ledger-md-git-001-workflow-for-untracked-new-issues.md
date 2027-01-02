---
ID: 1460
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] docs/issues/README.md 未追跡 New Issue 登録時の MD-GIT-001 競合解消と起票フロー改善 (ID: 1460)

## 1. 概要 / Summary
`/create-issue` で起票した未追跡 Issue ファイルを [README.md](README.md) に登録した状態で別 Issue をコミットすると、`pre-commit` の `MD-GIT-001`（[verify_markdown_links_core.scm](../../scripts/verify_markdown_links_core.scm)）が未追跡ファイルへのリンクをエラーにするため、コミットのたびに `README.md` の手動退避・復元が必要になっている。

本 Issue では、リンク破損検出の厳格さを維持しつつ、`README.md` の `New` エントリ登録に伴う `MD-GIT-001` 競合を解消する運用／検証機構（即時登録コミット規約・補助スクリプト・ステージ対象限定スコープ等）を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [verify_markdown_links_core.scm](../../scripts/verify_markdown_links_core.scm)
  - [docs/issues/README.md](README.md)
  - [create-issue SKILL.md](../../.agents/skills/create-issue/SKILL.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [verify_markdown_links_core.scm](../../scripts/verify_markdown_links_core.scm)
- [ ] [test_verify_markdown_links.scm](../../tests/compiler/test_verify_markdown_links.scm)
- [ ] [create-issue SKILL.md](../../.agents/skills/create-issue/SKILL.md)
- [ ] [docs/issues/README.md](README.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1460-issue-ledger-md-git-001-workflow`

1. <!-- polish-issue フェーズで具体化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで具体化 -->
