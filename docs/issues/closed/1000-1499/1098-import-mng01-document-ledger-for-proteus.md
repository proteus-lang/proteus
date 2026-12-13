---
ID: 1098
種別: Documentation
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [DOC] `MNG-01` 文書管理・ドキュメント台帳の Proteus 適合取り込み (ID: 1098)

## 1. 概要 / Summary
`/workspace/arxiv-security-papers/docs/processes/MNG-01-document_ledger.md` をベースに、Proteus 現行構成（16 大専門エージェント体制、全 `DSN-33*`/`DSN-37` 設計書、`spec_*`/`guide_*`/`ref_*` 仕様群、`docs/benchmarks/`・`benchmarks/`、`docs/issues/README.md`）へ完全適合させた `docs/processes/MNG-01-document_ledger.md` を新設し、`docs/README.md` および `DSN-33` とのリンク整合性を確立した。

---

## 2. 実施内容 / Implemented Changes
1. **`docs/processes/MNG-01-document_ledger.md` の新設**:
   - 全 16 大専門エージェント体制・ドキュメント・スキル・コード三位一体モデルを規定。
   - 現存する全 `DSN-*`（16 文書）、`spec_*`（6 文書）、`guide_*`/`dev_cheatsheet`（4 文書）、`ref_*`/`benchmarks`（6 文書）、および `DOC-00`/`ISS-00`/`MNG-01` の計 35 相対リンクを台帳登録。
   - `REQ`（将来/必要時拡張）・`DSN`・`spec_*`/`guide_*`/`ref_*`・`ISS` の分掌ルールおよびトレーサビリティ階層図を定義。
2. **`docs/README.md` への導線追加**:
   - 冒頭から `processes/MNG-01-document_ledger.md` への相対リンクを追加。

---

## 3. 検証結果 / Verification Results
- `docs/processes/MNG-01-document_ledger.md`: 全 35 相対リンク解決（リンク切れ 0 件・絶対パス 0 件・残留旧用語 0 件）
- `docs/README.md`: 全 14 相対リンク解決（リンク切れ 0 件）
- `docs/designs/DSN-33-*.md` 内の `../processes/MNG-01-document_ledger.md` リンク解決確認
- `docs/issues/README.md`: 全 713 相対リンク解決（リンク切れ 0 件）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` ＆ `bash .githooks/pre-commit`: PASS
