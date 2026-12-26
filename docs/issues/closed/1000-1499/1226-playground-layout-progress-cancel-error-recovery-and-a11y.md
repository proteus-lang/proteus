---
ID: 1226
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1226-playground-layout-progress-cancel-error-recovery-and-a11y
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 3: ファーストビュー最適化・段階プログレス＆中断・エラー修復ガイド・軽量シンタックスハイライトおよびアクセシビリティ強化 (ID: 1226)

## 1. 概要 / Summary
Browser Playground のレイアウト密度、大容量 Wasm 読込時の待機体験、エディタ操作性、エラー復旧導線、インスペクタ可読性、およびアクセシビリティ（a11y）を総合的に引き上げた。

### 実装した改善項目
1. **ファーストビュー圧縮と情報階層の整理**:
   - プリセット `<select>` を視覚的に明快な 3 モード切替ボタングループ（`#pg-mode-tabs`: `role="group"` + `aria-pressed`、`app.js` タブ制御と非競合）へ拡張し、既存 `#pg-preset` と双方向同期。
   - 12 個の Scheme スニペットを定番 5 ボタン＋カテゴリ別 `<select id="pg-snippet-more">`（基本 / アルゴリズム・GC / 言語機能 / 安全性・制限）へ整理。
   - `Fuel` / `Timeout` をコンパクトな `<details id="pg-limits-panel">`（現在値要約表示付き）へ集約し、無限ループ例選択時は自動展開。
   - 4 段階パイプラインステッパーに現在アクティブな段階のハイライト（`data-active="true"`）を追加し、主要領域の余白を最適化。
2. **大容量 Wasm 向けの段階プログレス & 中断 UX**:
   - `site/playground-worker.js` に `emitProgress()` を追加し、`downloading`（初回キャッシュ案内付き）→ `compiling` → `running` の段階イベントを通知。
   - 既存の安全な Worker 再起動機構を活用した「中止」ボタン（`#pg-cancel`）を追加。
3. **エディタ・エラー修復・インスペクタ・a11y 強化**:
   - 実装済みの `Ctrl/⌘ + Shift + Enter`（Wasm コンパイル）ショートカットを OS 判定付きでヒント表示（`#pg-shortcut-hint`）。
   - ソース編集後・未再実行時の「編集済み（未反映）」ピル（`#pg-dirty-pill`）を追加。
   - Fuel 超過エラー時のワンクリック修復ボタン（`#pg-recover-fuel`: `100,000` に引き上げて再実行）と、括弧不一致ボタン（`#pg-paren-status`）クリックによる該当行ジャンプを実装。
   - 構造化入力フォームの `250 ms` デバウンス自動実行と、生入力の `<details id="pg-raw-input-wrap">` 折りたたみ化。
   - `document.createElement("span")` + `textContent` のみで実装したゼロ依存・CSP 準拠の軽量シンタックスハイライトオーバーレイ（`#pg-highlight-layer`、上限 `32,768` 文字でプレーンフォールバック）。
   - `Wasm Summary` タブをユーザー向けサマリー（`#pg-info-summary`）優先に再編成し、内部 `Stage 3 Worker Protocol` を `<details id="pg-info-protocol">` へ格納。
   - `aria-live="polite"` を 4 領域（`#pg-badge-status`, `#pg-progress-banner`, `#pg-verdict-banner`, `#pg-result`）へ付与し、モバイル幅（`<= 820px`）向け `.pg-mobile-home` リンクを追加。

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行 Issue:
  - [#1224 (Browser Playground UI/UX 改善 Phase 1: UI バグ修正・サイズ動的同期・用語一般化)](1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md)（Closed）
  - [#1225 (Browser Playground UI/UX 改善 Phase 2: Tip/Hint・解説・用語集・Tour)](1225-playground-tips-hints-contextual-guides-glossary-and-tour.md)（Closed）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: シンタックスハイライト（`#pg-highlight-layer`）・進捗バナー・`Wasm Summary` はすべて `createElement` + `createTextNode` + `textContent` のみで構築。`.innerHTML`・インライン `style`・インライン `on*` ゼロ。
- **CWE-400 (DoS / メインスレッド停止防止)**: ハイライトは `32,768` 文字超でプレーン `textContent` へフォールバック。構造化入力自動実行は `250 ms` デバウンス＋`activeReqId` で古い応答を破棄。Fuel 回復ボタンは `SHARE_MAX_FUEL`（`100,000`）にクランプ。中止ボタンは `pendingTimer` 解除・`activeReqId = 0` 無効化後に `spawnWorker()` で安全に再起動。
- **厳格 CSP ＆ Zero-CDN**: `verify_pages_site.py` 全 PASS（`localStorage` 不使用・外部リソースゼロ）。
- **既存実装との競合回避**: `#pg-mode-tabs` は `role="group"` + `aria-pressed` を採用し、`site/app.js` の `[role='tab'][data-tab-target]` と完全に分離（E2E で `role="tab"` 不在を自動検証）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)
- [x] [playground.js](../../../../site/playground.js)
- [x] [playground-worker.js](../../../../site/playground-worker.js)
- [x] [styles.css](../../../../site/styles.css)
- [x] [app.js](../../../../site/app.js)（非競合を確認・変更不要）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（検証対象として変更不要を確認）

---

## 5. 実装内容 / Implementation Summary
Target Branch: `feat/1226-playground-layout-progress-cancel-error-recovery-and-a11y`

1. `site/playground.html`: `.pg-mobile-home`、`#pg-mode-tabs`（`role="group"` + `#pg-preset` 視覚非表示同期）、`#pg-cancel`、`<details id="pg-limits-panel">`、`#pg-snippet-more`、`#pg-shortcut-hint`、`#pg-highlight-wrap`/`#pg-highlight-layer`、`#pg-paren-status` の `<button>` 化、`<details id="pg-raw-input-wrap">`、`#pg-dirty-pill`、`#pg-progress-banner`、`#pg-error-actions`/`#pg-recover-fuel`、`#pg-info-summary` + `<details id="pg-info-protocol">`、`aria-live="polite"` × 4 を追加。
2. `site/playground-worker.js`: `emitProgress()` および `getModuleInfo(url, progressCtx)` を拡張し、`runSchemePreset` / `runMiniRulesPreset` / `runDiscountPreset` / `compileAndRun` / `runTowerBenchmark` から段階プログレスを通知（最終応答スキーマ後方互換 100%）。
3. `site/playground.js`: `I18N.{ja,en}` 拡張、`cancelCurrent()` / `renderProgress()` / `syncModeTabs()` / `updateLimitsSummary()` / `scheduleStructuredAutoRun()` / `setSourceDirty()` / `setActivePipelineStep()` / `renderSyntaxHighlight()`（`32,768` 文字上限）/ `renderInfoSummary()`、カテゴリ別スニペット、括弧エラー行ジャンプ、Fuel 回復ボタン、OS 判定ショートカット表示を実装。
4. `site/styles.css`: Phase 3 全コンポーネント（ライト/ダーク・`<= 820px` モバイル Home・余白圧縮・透明テキストオーバーレイ・トークン配色）を追加。
5. `tests/backend/test_playground_site_e2e.sh`: `#pg-mode-tabs` の `role="tab"` 非含有、`aria-live="polite"` 4 件以上、新規 DOM ID、`type: "progress"`、`renderSyntaxHighlight` / `cancelCurrent` / `32768` シンボル検証を追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件・レイアウト・a11y
- [x] 主要エリアの余白圧縮・3 モード切替・折りたたみ制限設定・定番＋カテゴリ別スニペットによりファーストビュー密度を最適化
- [x] 3 モード切替（`#pg-mode-tabs`）がプレビュータブパネル（`#pg-panel-*`）を誤って非表示にしないこと（`role="group"` 採用を E2E で検証）
- [x] 初回 Wasm 読込・コンパイル時に段階プログレスが表示され、実行中・コンパイル中に「中止」ボタンで安全に停止・Worker 再起動できること
- [x] 未反映インジケータ、OS 別ショートカットヒント、Fuel 超過回復ボタン、括弧不一致ジャンプ、デバウンス自動実行、折りたたみ生入力、CSP 準拠シンタックスハイライト、再編成済み `Wasm Summary` が日英・ライト/ダーク両テーマで動作すること
- [x] `aria-live="polite"` がステータス／結果領域（4 箇所）に付与され、モバイル幅（`<= 820px`）向け Home リンクが追加されていること

### 品質・セキュリティゲート（実測結果）
- [x] `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets, manifest verified）
- [x] `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4 グループ、負例 8 件、DOM ID パリティ **`132/132`**、`#1224/#1225/#1226` 全チェック、HTTP 200 × 17 パス）
- [x] `node --check site/app.js && node --input-type=module --check < site/playground.js && node --input-type=module --check < site/playground-worker.js`: **PASS**
- [x] `renderSyntaxHighlight` 単体検証（Scheme・`mini_rules`・コメント・文字列・`#t`・`32,768` 文字上限フォールバック）＆ `I18N` JA/EN パリティ: **PASS**
- [x] `python3 scripts/verify_public_claims.py --check`: **PASS**（`bin/proteus-boot` SHA-256 `399234cbda23...` 不変）
- [x] `site/styles.css` 波括弧均衡チェック: **PASS**（`317 == 317`）
- [x] `bash .githooks/pre-commit`: **PASS**（Zero Gauche, `lint_sexpr` 552 file(s), `test_lint_sexpr` 27 tests, `test_r7rs_traceability` 195 `.sld` / 84 `.scm`, residual `ulisp` 0 件）
