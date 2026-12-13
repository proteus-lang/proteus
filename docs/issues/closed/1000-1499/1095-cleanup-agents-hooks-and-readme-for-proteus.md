---
ID: 1095
種別: Refactoring
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [FEAT/ENH] 不要 `.agents` 設定削除 ＆ エージェント定義・`git-workflow`・`pre-commit`・`README.md` の Proteus 統一刷新 (ID: 1095)

## 1. 概要 / Summary
旧プロジェクト（arXiv/OKF/Python パイプライン）由来の不要設定ファイル・記述を一掃し、リポジトリの運用設定とドキュメントを Proteus 実態に完全統一した。

---

## 2. 実施内容 / Implemented Changes
- `.agents/mcp_config.json`・`.agents/hooks.json` を削除
- `README.md` から `(formerly ULisp)` の記載を削除
- `.githooks/pre-commit` を `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` 実行＋`--exclude-dir=.githooks` 対応へ更新
- `.agents/skills/git-workflow/SKILL.md` を Proteus 構成（`docs/issues/closed/<bucket>/` 等）へ刷新
- `.agents/agents/*.agent.md`（全 16 エージェント）を Proteus コンパイラ・ランタイム・品質ゲート構成へ統一刷新

---

## 3. 検証結果 / Verification Results
- 残存旧用語監査（`.agents/agents/*.agent.md`, `.agents/skills/git-workflow/SKILL.md`, `.agents/AGENTS.md`, `README.md`）: 0 件
- `bash .githooks/pre-commit`: PASS
