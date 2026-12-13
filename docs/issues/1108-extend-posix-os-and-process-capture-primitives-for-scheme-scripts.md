---
ID: 1108
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Phase 2: Scheme スクリプト向け POSIX OS・プロセス出力キャプチャ基盤の拡充 (ID: 1108)

## 1. 概要 / Summary
Tier 2 の Python スクリプト移行の前提基盤として、[lib/core/posix.scm](../../lib/core/posix.scm) 等に `sys-pipe`・`sys-mkdir`・`sys-getdents64`（ディレクトリ走査）・`stat`（ファイルサイズ取得）、および stdout/stderr キャプチャ・タイムアウト監視付きサブプロセス実行手続き（`process-run` 等）を追加・検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料: [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/posix.scm](../../lib/core/posix.scm)
- [ ] [tests/runtime/](../../tests/runtime/)（新規テスト追加予定）
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `sys-pipe`・`sys-mkdir`・`sys-getdents64`・`stat` および出力キャプチャ／タイムアウト付きサブプロセス実行 API が実装されること
- [ ] `tests/runtime/` 配下の新規テストおよび既存ランタイムテスト・品質ゲートをすべて通過すること
