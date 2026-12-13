---
ID: 1100
種別: Documentation
優先度: Medium
ステータス: Closed
完了日: 2026-12-13
---

# [DOC] `MNG-01` 2 系統文書体系への見直し ＆ `DSN-33` 未移植リンク修正 (ID: 1100)

## 1. 概要 / Summary
`docs/*.md` の実ファイル名および `Makefile`/`scripts/` からの参照を維持したまま、`docs/processes/MNG-01-document_ledger.md` 側を Proteus の実態（系統 A: 管理番号付き上流・ガバナンス文書 / 系統 B: 役割プレフィックス付き技術・運用文書）に合わせて見直した。あわせて `docs/designs/DSN-33-...md` に残る未移植設計書へのリンク切れ 4 件をテキスト参照へ修正した。

---

## 2. 実施内容 / Implemented Changes
1. **`docs/processes/MNG-01-document_ledger.md` の見直し**:
   - 台帳側のみの便宜連番（`SPEC-01..06`, `GUIDE-01..04`, `REF-01..02`, `BENCH-01..04`, `DOC-00`）を撤廃し、実在管理番号（`MNG-*`, `REQ-*`, `DSN-*`, `ISS`）と役割プレフィックス管理（`spec_*`, `guide_*`, `ref_*`, `benchmarks/`）の 2 系統ポリシーへ整理。
   - `docs/README.md`（開発者向け詳細目次）と `MNG-01`（ガバナンス・承認者・更新契機・分掌規約）の役割分担を明確化。
2. **`DSN-33` の未移植リンク切れ 4 件修正**:
   - `docs/designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md` 内の `DSN-01`, `DSN-29`, `DSN-31`, `DSN-32` リンク切れをテキスト参照へ更新し、`DSN-33` のリンク切れ 0 件を達成。

---

## 3. 検証結果 / Verification Results
- `MNG-01-document_ledger.md`: 台帳専用便宜番号 0 件、全 37 相対リンク解決
- `DSN-33`, `REQ-01`, `REQ-02`, `docs/README.md`, `docs/issues/README.md`: 全相対リンク切れ 0 件・絶対パス 0 件
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` ＆ `bash .githooks/pre-commit`: PASS
