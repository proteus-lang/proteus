---
ID: 1407
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Playground Codegen Preview の DCE UX 強化（既定 ON・削減率表示・共有 URL 永続化・文言同期・`discount` / `scheme-lib` 対応） (ID: 1407)

## 1. 概要 / Summary
Playground の Codegen Preview では [playground.html](../../site/playground.html) / [playground.js](../../site/playground.js) の初期値が `codegenDceEnabled = false`（`DCE: OFF`）となっているため、初見ユーザーがトグルを押すまで冗長な未最適化コードが表示される。また共有 URL ハッシュ（`decodeShareHash` / `encodeShareHash`）に `dce`・`target` 状態が含まれず、英語ツールチップも `"unused Scheme runtime helpers"` のまま古い。

さらに [playground-worker.js](../../site/playground-worker.js) のプレビュー対象が `scheme` / `mini_rules` / `c99` 限定となっており、`define-export` ルート保持の好例である `discount` プリセットや `scheme-lib` ターゲットが選べない。本 Issue ではこれら UI/UX ギャップを一括改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1 / Playground トグル導入)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../site/playground.html)
- [ ] [playground.js](../../site/playground.js)
- [ ] [playground-worker.js](../../site/playground-worker.js)
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1407-playground-dce-ux-default-on-metrics-share-url-and-targets`

> （`polish-issue` フェーズで詳細化予定）

1. `codegenDceEnabled` の既定値を `true`（`DCE: ON`）へ変更し、必要に応じて OFF/ON 切替時の削減サイズ・削減率（例: `13.8 KiB → 1.5 KiB (-88.9%)`）を `#pg-codegen-meta` に表示する。
2. 共有 URL ハッシュのエンコード／デコードに `dce` と `target`（厳格なホワイトリスト検証付き）を追加し、プレビュー状態を URL 経由で再現可能にする。
3. 日英ツールチップ文言を全 5 ターゲット対応の正確な記述へ同期する。
4. `discount`（`define-export`）プリセットおよび `scheme-lib` ターゲットを Codegen Preview で選択できるよう検討・拡張する（Wasm 予算は `#1408` と連携）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` フェーズで詳細化予定）
