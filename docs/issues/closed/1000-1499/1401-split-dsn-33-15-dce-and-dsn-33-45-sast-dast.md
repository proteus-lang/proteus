---
ID: 1401
種別: Docs / Refactor
優先度: High
ステータス: Closed
---

# [DOCS/REFACTOR] DCE 専任設計書（DSN-33-15）および Self-SAST / IR DAST 専任設計書（DSN-33-45）の SSOT 分離 (ID: 1401)

## 1. 概要 / Summary
従来 [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) §5.7 に同梱されていた **デッドコード除去（DCE）・出力ツリーシェイキング仕様** と、[DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) §10 に統合されていた **コンパイラ内蔵 Self-SAST / IR DAST・ハードニング C99 仕様** を、`DSN-33-46`（Axiom）再分離の前例（コミット `9851d5b`）に倣って独立子番号の SSOT 正本設計書として分離する。

1. **[DSN-33-15](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)**: 10 番台（コアコンパイラ）の DCE 専任正本（5 層 DCE 全体マップ、Pass 135 有界不動点、5 バックエンド出力 Tree-Shaking & 特化、`#1355` ラチェット、および `define-lir-op` メタデータ SSOT × 3 層複合 DCE 次世代設計 `#1402`–`#1404`）。
2. **[DSN-33-45](../../../designs/DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)**: 40 番台（検証・セキュリティ・ベンチマーク）の SAST/DAST 専任正本（`DSN-33-42` §10 移管、宣言的 S 式ルールエンジン＆4 大ルールパック `#1316`–`#1320`、構造認識 IR ミューテーション DAST `#1296`/`#1312`、Hardened C99、`DSN-39` 連携 `#1383`）。

---

## 2. トレーサビリティ / Traceability
- 親設計書: [DSN-33](../../../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- 分離元: [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md), [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 先例: [DSN-33-46](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)（`DSN-33-42` §11 より独立再正本化）
- 管理台帳: [MNG-01](../../../processes/MNG-01-document_ledger.md)
- 派生ロードマップ Issue: [`#1402`](../../1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md), [`#1403`](../../1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md), [`#1404`](../../1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [DSN-33-15](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（新規）
- [x] [DSN-33-45](../../../designs/DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)（新規）
- [x] [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（DCE 分離・SSOT 委譲化）
- [x] [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10 分離・SSOT 委譲化・旧 `DSN-33-46` リンク修正）
- [x] [DSN-33](../../../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)（目次・構成図・SSOT 表・旧番号マッピング更新）
- [x] [MNG-01](../../../processes/MNG-01-document_ledger.md)（台帳登録・責務説明同期）
- [x] [docs/README.md](../../../README.md)（文書数・正典導線同期）
- [x] 相互参照文書: `DSN-33-14`, `DSN-33-22`, `DSN-33-41`, `DSN-33-46`, `DSN-39`, `CS-02`, `REQ-01`, `REQ-02`, `spec_diagnostic_protocol.md`

---

## 4. 実装方針 / Implementation Plan
Target Branch: `docs/1401-split-dsn-33-15-dce-and-dsn-33-45-sast-dast`

1. `DSN-33-15`（DCE 専任正本）を新規作成する（5 層マップ・Pass 135・5 バックエンド・Fail-Closed・`#1355` ラチェット・次世代 3 層複合 DCE 設計）。
2. `DSN-33-45`（Self-SAST / IR DAST 専任正本）を `DSN-33-42` §10 から独立再正本化し、宣言的ルールエンジン＆4 大パック（`#1316`–`#1320`）・IR ミューテーション DAST（`#1296`/`#1312`）等を統合する。
3. `DSN-33-13` および `DSN-33-42` から該当仕様を委譲リンクへ整理し、旧 `DSN-33-46` の陳腐化リンクを是正する。
4. `DSN-33`, `MNG-01`, `docs/README.md`, および全相互参照文書のリンク・タイトルを同期する。
5. `bash .githooks/pre-commit`（`verify_md_links` 0 エラー）およびリンク監査 grep を通過させ、Issue `#1401` をクローズ・アーカイブしてコミットする（ドキュメントのみ変更のため `./bootstrap.sh` はスキップ）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `DSN-33-15` と `DSN-33-45` が作成され、全リンクが厳格な相対パスで構成されていること
- [x] `DSN-33-13`・`DSN-33-42` が本来の単一責務（SSOT）に整理され、委譲リンクが正しく張られていること
- [x] `DSN-33`・`MNG-01`・`docs/README.md` および全関連文書の相互参照が同期されていること
- [x] `bash .githooks/pre-commit` がエラー 0 で PASS し、旧 `DSN-33-45`/`DSN-33-46` の誤参照が 0 件であること
- [x] Issue `#1401` を `docs/issues/closed/1000-1499/` へ移動し、`docs/issues/README.md` を更新してコミットすること

---

## 6. 完了サマリー / Completion Summary (2026-12-30)
- `DSN-33-15`（DCE 専任正本）および `DSN-33-45`（Self-SAST / IR DAST 専任正本）を独立子番号として新規作成。
- `DSN-33-13` §5.7 / `DSN-33-42` §10 を SSOT 委譲へ整理し、`DSN-33`（親 1 + 子 13 = 全 14 文書）・`MNG-01`・`docs/README.md` および関連 9 文書を同期。
- `DSN-33-15` §6 の「3 層複合 DCE アーキテクチャ」実装ロードマップとして Issue `#1402`（Phase D1）、`#1403`（Phase D2）、`#1404`（Phase D3）を新規起票・台帳登録。
- ドキュメントのみの変更のため `.agents/AGENTS.md` §3 に従い `./bootstrap.sh` はスキップ。
