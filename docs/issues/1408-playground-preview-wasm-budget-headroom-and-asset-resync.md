---
ID: 1408
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `proteus-codegen-preview.wasm` の 7.5 MiB 予算余裕確保（非ブラウザバックエンド経路分離）＆ `site/playground-assets` 再同期 (ID: 1408)

## 1. 概要 / Summary
[Issue #1405](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で `7,453,374 B`（`7.11 MiB`）まで削減し再同期した直後、`#1325`–`#1331` のバックエンド拡張（AArch64 パリティ・Portable C マルチ OS `%osal-*` 等）により、ローカルの `build/proteus-codegen-preview.wasm` が **`7,700,586 B`（`7.34 MiB`）** まで再膨張した。

[test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) の `7.5 MiB`（`7,864,320 B`）上限までの余白が約 160 KiB しかなく、`site/playground-assets/proteus-codegen-preview.wasm` も未再同期状態となっている。本 Issue ではブラウザプレビューに不要なバックエンド出力経路を切り離して予算余裕（500 KiB 以上）を回復し、`site/playground-assets/*` を再同期する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [Issue #1303 (`proteus-codegen-preview.wasm` サイズダイエット)](./closed/1000-1499/1303-wasm-codegen-preview-size-diet-and-site-resync.md)
  - [Issue #1330 (AArch64 バックエンド機能パリティ)](./closed/1000-1499/1330-aarch64-backend-parity-fpic-tls-peephole-and-neon.md)
  - [Issue #1331 (Portable C マルチ OS `%osal-*`)](./closed/1000-1499/1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` ダイエット post-DCE Phase 3)](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1407 (Playground DCE UX 強化)](./1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] `src/backends/aarch64/` <!-- link-audit-ignore -->
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1408-playground-preview-wasm-budget-headroom-and-asset-resync`

> （`polish-issue` フェーズで詳細化予定）

1. `build/proteus-codegen-preview.wasm` の関数／データセクション寄与度を計測し、`#1325`–`#1331` で増加した主因（Portable C `kqueue`/`Winsock2` OSAL、AArch64 ELF/PIC 拡張等）を特定する。
2. ブラウザプレビュー非該当のネイティブ専用コード経路を `WASM_CODEGEN_PREVIEW_SRCS` から分離・スタブ化し、`7.5 MiB` 上限に対して十分な余裕（`>= 500 KiB`）を確保する。
3. `scripts/build_playground_assets.sh` で `site/playground-assets/*` および `manifest.json` を再同期し、再同期ドリフト／予算マージン検知チェックを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` フェーズで詳細化予定）
