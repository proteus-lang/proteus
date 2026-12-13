---
ID: 1099
種別: Documentation
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [DOC] Proteus 固有要求仕様 `REQ-01` / `REQ-02` 新設 ＆ `MNG-01` 台帳統合 (ID: 1099)

## 1. 概要 / Summary
Proteus プロジェクト専用のシステム要求事項定義書（`docs/requirements/REQ-01-system_requirements.md`：WHAT / WHY および RTM）および主要機能マスター一覧（`docs/requirements/REQ-02-feature_list.md`：F-01〜F-10）を新規作成し、`docs/processes/MNG-01-document_ledger.md` および `docs/README.md` へ登録して `REQ → DSN → SPEC/REF → ISS/Tests` の完全なトレーサビリティを確立した。

---

## 2. 実施内容 / Implemented Changes
1. **`docs/requirements/REQ-01-system_requirements.md` 新設**:
   - 背景・戦略目的（WHY）、機能要求事項（`REQ-FR-01`〜`08`）、非機能要求事項（`REQ-NFR-01`〜`06`）、および要求事項トレーサビリティ・マトリクス（RTM）を定義。
2. **`docs/requirements/REQ-02-feature_list.md` 新設**:
   - Proteus 10 大機能領域（`F-01`〜`F-10`）と Phase 3 実装ディレクトリ・`DSN-*`/`spec_*`・要求 ID の対応表およびサブシステム相関 Mermaid 図を定義。
3. **`MNG-01` ＆ `docs/README.md` 統合**:
   - `docs/processes/MNG-01-document_ledger.md` に `§2.2 要求仕様書` を新設し、階層図・境界規定・優先順位を更新。
   - `docs/README.md` 冒頭・ディレクトリ構成に `REQ-01` / `REQ-02` および `requirements/` / `processes/` を反映。

---

## 3. 検証結果 / Verification Results
- `REQ-01`, `REQ-02`, `MNG-01`, `docs/README.md`, `docs/issues/README.md` 内の全相対リンク解決（リンク切れ 0 件・絶対パス 0 件・禁止旧用語 0 件）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` ＆ `bash .githooks/pre-commit`: PASS
