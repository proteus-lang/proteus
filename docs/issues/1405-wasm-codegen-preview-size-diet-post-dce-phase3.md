---
ID: 1405
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] `proteus-codegen-preview.wasm` サイズダイエット（DCE Phase 3 / x87 `f80` 導入後の `7.5 MiB` 予算回復）＆ `site/playground-assets` 再同期 (ID: 1405)

## 1. 概要 / Summary
[Issue #1324](./closed/1000-1499/1324-fix-playground-wasm-vm-exit-unreachable-on-c99-scheme-tier1.md)（`44546ae`, 2026-12-28）時点の `site/playground-assets/proteus-codegen-preview.wasm` は **`7,531,813 B`（`7.18 MiB`）** であったが、その後の大型拡張（`#1349`–`#1354`: `135_lir_dce.scm` `+3,013` 行、`180_backend_scheme.scm` `+1,043` 行、`160a`/`160b` `+844` 行、および `#1386` x87 `f80` 対応）により、最新 `build/proteus-codegen-preview.wasm` が **`8,549,447 B`（`8.15 MiB`）** となり、[test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) の **`7.5 MiB`（`7,864,320 B`）予算を `+685,127 B` 超過**している。

> **注**: [Issue #1402](./closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md) で追加した軽量 SSOT `src/lir/lir_op_meta.scm` は `461` 行 / `26 KB`（入力 3.04 MB の `< 0.9%`）に留まり、機能検証 7/7 グループはすべて PASS している。`MAX_BYTES` ラチェットを安易に緩めず、本 Issue で正規のサイズダイエットを実施して `7.5 MiB` 未満へ回復し、`site/playground-assets/proteus-codegen-preview.wasm` を再同期する（前例：[Issue #1303](./closed/1000-1499/1303-wasm-codegen-preview-size-diet-and-site-resync.md)）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1303 (`proteus-codegen-preview.wasm` サイズダイエット前例)](./closed/1000-1499/1303-wasm-codegen-preview-size-diet-and-site-resync.md)
  - [Issue #1402 (DCE Phase D1: `lir_op_meta.scm` SSOT)](./closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
- 対象テスト: [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sources.mk](../../mk/sources.mk)（`WASM_CODEGEN_PREVIEW_SRCS` 構成精査）
- [ ] [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm)
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm) / [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
- [ ] `site/playground-assets/proteus-codegen-preview.wasm` <!-- link-audit-ignore -->
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1405-wasm-codegen-preview-size-diet-post-dce-phase3`

> （`polish-issue` フェーズで詳細化予定）

1. `build/proteus-codegen-preview.wasm` の関数・データ節別サイズ内訳をプロファイルし、`#1349`–`#1354` / `#1386` で増大した上位ホットコード・重複テーブルを特定する。
2. `WASM_CODEGEN_PREVIEW_SRCS` で不要なバックエンドパス（例：プレビュー未使用の x87 `f80` や重厚補助経路）のスタブ分離、および `lir_op_meta.scm` 活用による `135` / `180` 重複ロジックの圧縮を行う。
3. `7.5 MiB` 未満へ回復後、`site/playground-assets/proteus-codegen-preview.wasm` を再同期する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make wasm-codegen-preview` 出力が `7,864,320 B`（`7.5 MiB`）未満に収まること
- [ ] `make test_proteus_codegen_preview_wasm_e2e`（`MAX_BYTES` 未変更）および `make test_backend_dce_ratchet` が 100% PASS すること
- [ ] `site/playground-assets/proteus-codegen-preview.wasm` が再同期され、`bash .githooks/pre-commit` が PASS すること
