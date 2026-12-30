---
ID: 1406
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Playground ライブ Wasm コンパイル（`proteus-compiler.wasm`）・WAT / LIR タブ ＆ 事前ビルド Wasm アセットの `--dce-output` 対応 (ID: 1406)

## 1. 概要 / Summary
現在 `src/lir/135_lir_dce.scm` が組み込まれているのは `WASM_CODEGEN_PREVIEW_SRCS`（`proteus-codegen-preview.wasm`）のみであり、ライブ Wasm32 コンパイル側の `WASM_COMPILER_SRCS`（[wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm) / [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)）には `--dce-output`（`#!dce=<0|1>`）が未接続となっている。

そのため Playground 上で Wasm32 へライブコンパイルした際、ゼロヒープ・GC 関数省略・`initial-pages: 32 → 5` といった Wasm バックエンドの DCE 効果や、DCE 後の縮約済み LIR / WAT タブ出力を確認できない。また [build_playground_assets.sh](../../scripts/build_playground_assets.sh) で事前ビルドしている `discount_rules.wasm` / `mini_rules.wasm` / `rules_eval.wasm` にも `--dce-output` が渡されていない。本 Issue ではこれらを一貫して DCE 対応させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1351 (メモリ非使用ゼロヒープ・Wasm initial-pages 縮小)](./closed/1000-1499/1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` サイズダイエット ＆ `backend-dce-output?` SSOT 移設)](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1407 (Playground DCE UX 強化)](./1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
  - [Issue #1409 (Playground スリム経路最適化ギャップ縮小)](./1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [playground-worker.js](../../site/playground-worker.js)
- [ ] [playground.js](../../site/playground.js)
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1406-playground-wasm-compiler-dce-and-precompiled-assets`

> （`polish-issue` フェーズで詳細化予定）

1. `WASM_COMPILER_SRCS` へ `src/lir/135_lir_dce.scm` を追加し、`wasm_compiler_main.scm` に CWE-20 検証付き `#!dce=<0|1>` ヘッダ解析を実装する。
2. `170d_wasm_pipeline.scm` で `dce?` 指定時に `lir-dce-program` と `backend-dce-output?` を例外安全に有効化し、縮約後 LIR / WAT / Wasm バイナリを返す。
3. `playground-worker.js` / `playground.js` からライブ Wasm コンパイル要求へ `dce` を伝播させ、WAT / LIR タブにも DCE 結果を反映する。
4. `scripts/build_playground_assets.sh` の事前ビルド成果物（`discount_rules.wasm` / `mini_rules.wasm` / `rules_eval.wasm`）へ `--dce-output` 適用を検証・導入する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` フェーズで詳細化予定）
