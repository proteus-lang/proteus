---
ID: 1226
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
ブランチ: feat/1226-playground-layout-progress-cancel-error-recovery-and-a11y
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 3: ファーストビュー最適化・段階プログレス＆中断・エラー修復ガイド・軽量シンタックスハイライトおよびアクセシビリティ強化 (ID: 1226)

## 1. 概要 / Summary
Browser Playground のレイアウト密度、大容量 Wasm 読込時の待機体験、エディタ操作性、エラー復旧導線、インスペクタ可読性、およびアクセシビリティ（a11y）を総合的に引き上げる。

### 主な改善項目
1. **ファーストビュー圧縮と情報階層の整理**:
   - プリセット `<select>` を視覚的に明快な 3 モード切替ボタングループ（`#pg-mode-tabs`）へ拡張
   - 12 個の Scheme スニペットを定番 5 ボタン＋カテゴリ別 `<select>`（`#pg-snippet-more`）へ整理
   - `Fuel` / `Timeout` をコンパクトな `<details>` 設定ポップオーバー（`#pg-limits-panel`）へ集約
   - 4 段階パイプラインステッパーに現在アクティブな段階のハイライト（`data-active="true"`）を追加
2. **大容量 Wasm（`proteus-vm.wasm` 約 3.0 MB / `proteus-compiler.wasm` 約 8.8 MB）向けの段階プログレス & 中断 UX**:
   - Web Worker から `downloading` → `compiling` → `running` の段階イベントを通知し、初回キャッシュ案内付きで進捗表示
   - 既存の安全な Worker 再起動機構を活用した「中止」ボタン（`#pg-cancel`）を追加
3. **エディタ・エラー修復・インスペクタ・a11y 強化**:
   - 実装済みの `Ctrl/⌘ + Shift + Enter`（Wasm コンパイル）ショートカットを OS 判定付きでヒント表示
   - ソース編集後・未再実行時の「編集済み（未反映）」インジケータ（`#pg-dirty-pill`）を追加
   - エラー時のワンクリック修復導線（Fuel 超過時の `Fuel を 100,000 にして再実行` ボタン、括弧不一致ボタンクリックでの該当行ジャンプ）
   - 構造化入力フォームの `250 ms` デバウンス自動実行と、生入力の `<details>` 折りたたみ化
   - `document.createElement("span")` のみで実装するゼロ依存・CSP 準拠の軽量シンタックスハイライトオーバーレイ（`innerHTML` 不使用、上限 32,768 文字）
   - `Wasm Info` タブの一般向けサマリー優先化と内部 `Stage 3 Worker Protocol` 仕様の折りたたみ化
   - 実行ステータス・出力領域への `aria-live="polite"` 付与と、モバイル幅（`<= 820px`）での Home 戻りやすさ改善

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行 Issue:
  - [#1224 (Browser Playground UI/UX 改善 Phase 1: UI バグ修正・サイズ動的同期・用語一般化)](closed/1000-1499/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md)（Closed）
  - [#1225 (Browser Playground UI/UX 改善 Phase 2: Tip/Hint・解説・用語集・Tour)](closed/1000-1499/1225-playground-tips-hints-contextual-guides-glossary-and-tour.md)（Closed）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](closed/1000-1499/1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](closed/1000-1499/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: シンタックスハイライトオーバーレイ（`#pg-highlight-layer`）は `document.createElement("span")` と `textContent` のみでトークンノードを生成し、`.innerHTML` を一切使用しない。進捗文言・Wasm Info サマリー・エラー修復ラベルも `textContent` のみ。インライン `style` / `on*` 禁止。
- **CWE-400 (DoS / メインスレッド停止防止)**:
  - シンタックスハイライトは `source.length > 32768` 文字のときトークナイズをスキップしプレーン `textContent` にフォールバックする。
  - 構造化入力フォームの自動実行は `250 ms` デバウンスを掛け、`activeReqId` で古い実行結果を破棄する。
  - Fuel 回復ボタンは `fuelInput.value` を `[1, SHARE_MAX_FUEL]`（上限 `100000`）内にクランプする。
  - 中止ボタンは `pendingTimer` をクリア・`activeReqId = 0` に無効化した上で `spawnWorker()` で Worker を安全に再起動する。
- **厳格 CSP ＆ Zero-CDN**: `verify_pages_site.py` 準拠（`localStorage` 不使用・外部リソース不使用）。
- **既存実装との競合回避（重要制約）**: `site/app.js` は `[role='tab'][data-tab-target]` をページ全体から収集し、クリックされたタブ以外の `[role='tabpanel']` をすべて非表示にする。そのためプリセット切替 UI（`#pg-mode-tabs`）には `role="tab"` / `data-tab-target` を絶対に付与せず、`role="group"` + `aria-pressed="true"|"false"` を使用する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../site/playground.html)
- [ ] [playground.js](../../site/playground.js)
- [ ] [playground-worker.js](../../site/playground-worker.js)
- [ ] [styles.css](../../site/styles.css)
- [ ] [app.js](../../site/app.js)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [verify_pages_site.py](../../scripts/verify_pages_site.py)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1226-playground-layout-progress-cancel-error-recovery-and-a11y`

1. **`site/playground.html` のレイアウト・進捗・a11y・ハイライト層マークアップ**
   - 3 モード切替ボタングループ `#pg-mode-tabs`（`role="group"`, `aria-label`, `<button type="button" class="pg-mode-tab" data-preset="scheme|mini_rules|discount" aria-pressed="...">`）を追加し、既存の `#pg-preset` と双方向同期（視覚的には非表示またはモバイル補助）。**`role="tab"` は使用しない。**
   - `Fuel` / `Timeout` 入力群を `<details id="pg-limits-panel" class="pg-limits-pop">` で囲み、`<summary id="pg-limits-summary">` に現在の設定値要約（例: `制限: Fuel 100k · 2s`）を表示。
   - `#pg-snippets` の横にカテゴリ別 `<select id="pg-snippet-more" class="pg-select pg-snippet-more" hidden>` を追加。
   - `#pg-compile` 横に `#pg-cancel`（`hidden`）、実行結果ヘッダに `#pg-dirty-pill`（`hidden`）、出力カード内に `#pg-progress-banner`（`hidden`, `aria-live="polite"`）と `#pg-error-actions`（`hidden`）を追加。
   - `#pg-badge-status`, `#pg-result`, `#pg-verdict-banner` に `aria-live="polite"` を付与。
   - `#pg-paren-status` を `<span>` から `<button id="pg-paren-status" type="button" class="pg-foot-item pg-paren-btn">` へ変更し、キーボード／マウス操作で該当行へジャンプ可能にする。
   - `#pg-input-row` を `<details id="pg-raw-input-wrap" class="pg-raw-input-wrap" hidden>`（`<summary id="pg-raw-input-summary">`）で包む。
   - `.pg-editor-wrap` 内に `#pg-highlight-wrap` と `<pre id="pg-highlight-layer" class="pg-highlight-layer" aria-hidden="true">` を配置し、`#pg-source` の背面へ重ねる。
   - `#pg-panel-info` 内に一般向けサマリー領域 `#pg-info-summary` と折りたたみ `<details id="pg-info-protocol">`（内部 `Stage 3 Worker Protocol` 用）を追加。
   - `.header-actions` にモバイル幅（`<= 820px`）のみ表示する Home 戻りリンク（`.pg-mobile-home`）を追加。
2. **`site/playground-worker.js` の段階プログレス通知追加**
   - `getModuleInfo(url, onProgress)` を拡張し、キャッシュ未登録時の `fetch()` 開始前に `{ id, type: "progress", stage: "downloading", asset, bytes, cached: false }` を送信（キャッシュ済みは `cached: true` またはスキップ）。
   - `compileAndRun`, `runSchemePreset`, `runMiniRulesPreset`, `runDiscountPreset`, `runTowerBenchmark` から `{ stage: "compiling" }` / `{ stage: "running" }` を通知する。
   - 最終応答メッセージ（`id`, `ok`, `type`, `stdout`, `result`, ...）のスキーマは 100% 後方互換を維持する。
3. **`site/playground.js` の状態管理・エラー修復・ハイライト・デバウンス実装**
   - Worker の `message` リスナーで `msg.type === "progress"` を処理する際、`pendingTimer` のクリアや `setRunning(false)` は行わず、`#pg-progress-banner` の文言（未キャッシュ時は初回キャッシュ案内付き）のみ更新する。
   - `cancelCurrent()` を実装: `clearPendingTimer()`, `activeReqId = 0`, `spawnWorker()`, 実行系ボタン復帰、`#pg-cancel` / `#pg-progress-banner` 非表示、ステータスを `"cancelled"` に更新。
   - `#pg-mode-tabs` ↔ `#pg-preset` の同期、`fuelInput`/`timeoutInput` 変更時の `#pg-limits-summary` 更新、`loop-fuel` / `loop-timeout` スニペット適用時の `#pg-limits-panel` 自動展開を実装。
   - `renderPresetSnippets()` を更新: `scheme` では定番 5 件（`fib`, `hof`, `macro`, `tower`, `loop-fuel`）をインラインボタン表示し、残りを `#pg-snippet-more` の `<optgroup>` カテゴリ（基本 / 関数型・アルゴリズム / 言語機能 / サンドボックス）へ格納。`mini_rules` / `discount` では全件インライン表示して `#pg-snippet-more` を非表示にする。
   - `isSourceDirty` / `lastParenErrorLine` を管理し、編集時に `#pg-dirty-pill` を表示・実行完了時に非表示、`#pg-paren-status` クリック時にエラー行先頭へキャレット移動する。
   - OS 判定（`navigator.platform` / `navigator.userAgent`）により `#pg-shortcut-hint` を macOS（`⌘+Enter / ⌘+Shift+Enter`）とその他（`Ctrl+Enter / Ctrl+Shift+Enter`）で出し分ける。
   - `renderResponse()` / `renderCompileResponse()` でエラー文が `/fuel limit exceeded/i` に一致した場合、`#pg-error-actions` に `#pg-recover-fuel` ボタンを表示し、クリックで `fuelInput.value = String(SHARE_MAX_FUEL)` 設定＋`runCurrent()` を実行する。
   - `ruleFields` / `dcFields` の `input`/`change` に `250 ms` デバウンス自動実行を追加。
   - `renderSyntaxHighlight(text, presetId)` を実装: コメント・文字列・数値・キーワード・括弧を `<span class="tok-comment|tok-string|tok-number|tok-keyword|tok-paren">`（`createElement` + `textContent`）で描画し、`sourceArea` と `scrollTop`/`scrollLeft` を同期（32,768 文字超はプレーン表示）。
   - `setActivePipelineStep(targetId)` を実装し、`#pg-pipeline` の該当ボタンへ `data-active="true"` を付与。
   - `#pg-info-summary` にサイズ・外部依存数・エクスポート数・モードを構造化表示し、`Stage 3 Worker Protocol` を `#pg-info-protocol` 内へ格納。
4. **`site/styles.css` ＆ `site/app.js` 調整**
   - `#pg-mode-tabs`, `.pg-mode-tab[aria-pressed="true"]`, `.pg-limits-pop`, `.pg-snippet-more`, `.pg-progress-banner`, `#pg-dirty-pill`, `.pg-error-actions`, `.pg-highlight-wrap`, `.pg-highlight-layer`, 透明テキスト＋`caret-color: var(--text)` の `.pg-textarea`、ダーク/ライト両テーマ用トークン色（`.tok-*`）、`.pg-pipe-btn[data-active="true"]`、`.pg-mobile-home`（デスクトップ `display: none`、`<= 820px` で `inline-flex`）を定義。
   - `site/app.js` のタブ制御がプレビューパネル（`#pg-tab-*`）のみに作用し、`#pg-mode-tabs` と干渉しないことを確認。
5. **`tests/backend/test_playground_site_e2e.sh` の検証追加**
   - 新規 DOM ID パリティ検証、`aria-live="polite"` の存在確認、`#pg-mode-tabs` 配下に `role="tab"` が含まれないことの検証、`playground-worker.js` の `type: "progress"` 存在および構文チェック、CSS 波括弧均衡検証を追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件・レイアウト・a11y
- [ ] 標準的なノート PC 画面（`1280×800`）のファーストビュー内にエディタと実行結果エリアが収まること
- [ ] 3 モード切替（`#pg-mode-tabs`）がプレビュータブパネル（`#pg-panel-*`）を誤って非表示にしないこと
- [ ] 初回 Wasm 読込・コンパイル時に段階プログレスが表示され、実行中・コンパイル中に「中止」ボタンで安全に停止・Worker 再起動できること
- [ ] 未反映インジケータ、OS 別ショートカットヒント、Fuel 超過回復ボタン、括弧不一致ジャンプ、デバウンス自動実行、折りたたみ生入力、CSP 準拠シンタックスハイライト、再編成済み `Wasm Info` が日英・ライト/ダーク両テーマで動作すること
- [ ] `aria-live="polite"` がステータス／結果領域に付与され、モバイル幅（`<= 820px`）で Home リンクからトップページへ戻れること

### 品質・セキュリティゲート
- [ ] `python3 scripts/verify_pages_site.py`: PASS（厳格 CSP・インライン style/script ゼロ・`innerHTML`/`localStorage` ゼロ）
- [ ] `make test_playground_site_e2e`: PASS（新規検証・DOM ID パリティ・HTTP 200 を含む全 4 グループ）
- [ ] `node --check site/app.js && node --input-type=module --check < site/playground.js && node --input-type=module --check < site/playground-worker.js`: PASS
- [ ] `site/styles.css` 波括弧均衡チェック: PASS
- [ ] `make verify_zero_gauche lint_sexpr test_lint_sexpr && bash .githooks/pre-commit`: PASS
