---
ID: 1313
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Markdown 相対リンク実在・絶対パス禁止チェックの pre-commit 組み込みと DSN-33-42 既存リンク修復 (ID: 1313)

## 1. 概要 / Summary
Issue を `docs/issues/closed/<bucket>/` へアーカイブする際、設計書側の参照リンク更新漏れが発生しやすく、[Issue #1296](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) の検証時にも [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) に既存のリンク切れ（`../issues/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md`）が残存していた。

`docs/`・`benchmarks/`・`.agents/` 配下の Markdown 相対リンク実在チェックおよび絶対パス禁止チェックを `.githooks/pre-commit` に組み込み、あわせて `DSN-33-42` の `#1137` リンクを修復する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [AGENTS.md §5 (Relative Link & Documentation Rules)](../../.agents/AGENTS.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1137 (Axiom × AI 自律修復プロトコル統一)](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [pre-commit](../../.githooks/pre-commit)
- [ ] [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- [ ] [README.md](./README.md)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] `scripts/verify_markdown_links.py`（新規・または既存チェッカー統合）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1313-precommit-markdown-link-audit`

> （`polish-issue` フェーズで詳細化予定）

1. `docs/`・`benchmarks/`・`.agents/` 配下の `.md` ファイルを走査し、外部 URL とアンカーを除いた相対リンクの実在確認および絶対パス（`/workspace/...`, `/root/...` 等）禁止を 0.2 秒未満で検査するスクリプトを作成する。
2. [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) 内の `../issues/1137-...` を `../issues/closed/1000-1499/1137-...` へ修正し、同時検出された他の既存リンク切れがあれば一括整理する。
3. `.githooks/pre-commit`（および任意の `make verify_md_links` ターゲット）へ組み込む。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 相対リンク実在・絶対パス禁止監査スクリプトが `docs/`・`benchmarks/`・`.agents/` に対して 0 件の違反で PASS すること
- [ ] [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) の `#1137` リンク切れが修復されていること
- [ ] `bash .githooks/pre-commit` がリンク切れおよび絶対パスを確実にブロックすること
