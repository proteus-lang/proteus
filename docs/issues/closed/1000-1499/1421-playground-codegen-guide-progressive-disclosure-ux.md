---
ID: 1421
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Playground コード生成タブの冗長なパイプライン説明文の解消と Progressive Disclosure による UI/UX 最適化 (ID: 1421)

## 1. 概要 / Summary
Playground（[`site/playground.html`](../../../../site/playground.html)）の **ASM / C**（コード生成プレビュー）タブ `#pg-panel-codegen` 上部に配置されていた長文常設バナー `<p id="pg-guide-codegen" class="pg-tab-guide">`（[`#1409`](1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md) で追加）を撤去し、**Progressive Disclosure（段階的開示）** に基づく **Zero-Chrome Top + インラインメタピル + アクセシブル開示ポップオーバー** へ刷新した。

### 実装された UX 設計（候補 A + B ハイブリッド）
1. **上部常設バナー `#pg-guide-codegen` の完全撤去（Zero-Chrome Top）**:
   - `#pg-panel-codegen` 先頭の `<p id="pg-guide-codegen" class="pg-tab-guide">` を削除し、`.pg-codegen-bar` をパネル最上部に配置（常設バナー高さ `0px`、コード閲覧スペースを確保）。
2. **メタ行へのコンパクトピル配置（追加行数 0）**:
   - `#pg-codegen-meta` を `.pg-codegen-meta-row` でラップし、右側に控えめなエンジンピルボタン `#pg-codegen-pipeline-btn`（`Slim ⓘ`、`class="pg-cgpipe-pill"`、`aria-expanded="false"`、`aria-controls="pg-codegen-pipeline-popover"`、`data-tip-key="codegenPipeline"`）を配置。
   - レガシー不在ガード（`pg-pipeline`）との衝突を避けるため、新 CSS クラス接頭辞には `.pg-cgpipe-*` を採用。
3. **2 段階の Progressive Disclosure**:
   - **Tier 1（ホバー / キーボードフォーカス — 既存ポータルツールチップ）**: `data-tip-key="codegenPipeline"` により JA/EN 1 行要約を表示（ユニーク `data-tip-key` = **26 件**、`12..28` 範囲内）。
   - **Tier 2（クリック / Enter / Space — アクセシブル開示ポップオーバー `#pg-codegen-pipeline-popover`）**: `role="region"`、`aria-labelledby="pg-codegen-pipeline-title"`、初期 `hidden`。`Esc` キー（ボタンへフォーカス復帰）・外側クリック・閉じるボタン・タブ切り替えのいずれでも閉じる。
     - **Browser (Slim)** 行: `desugar → CP0 → LVN → ANF → LIR → Pass 135 DCE`
     - **CLI (`--dce-output`)** 行: `+ Annotator / RTyper / Braun SSA / Peephole`
     - 動的遅延ロード Wasm サイズ表示（`formatBytes(manifest.codegenPreview.wasmBytes)`）
     - フッターアクションボタン `#pg-codegen-open-cli`（`CLI コマンドを見る` / `View CLI command`）: 既存 `updateCliCommands()`（[`#1409`](1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md) の動的 `formatCliCommands`）を更新して `#pg-cli-dialog` モーダルを開く。

---

## 2. トレーサビリティ & セキュリティ / アクセシビリティ要件
- 関連資料:
  - [1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md](1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md)
  - [1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md](1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
- **Strict CSP / CWE-79 XSS 防止**: `textContent` および DOM API のみで描画（`innerHTML`・インラインイベント・インライン `style` 属性 0 件）。
- **WCAG 2.1 AA / レスポンシブ**: キーボード操作（`Tab` / `Enter` / `Space` / `Esc` フォーカス復帰）、`aria-expanded` / `aria-controls` / `role="region"` / `aria-labelledby`、ダーク＆`[data-theme="light"]` 両テーマのコントラスト・`:focus-visible` リング、`<= 640px` 狭幅対応。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)（`#pg-guide-codegen` 撤去、`.pg-codegen-meta-row`・`.pg-cgpipe-disclosure`・`#pg-codegen-pipeline-btn`・`#pg-codegen-pipeline-popover`・`#pg-codegen-open-cli` 追加）
- [x] [playground.js](../../../../site/playground.js)（`guideCodegenEl` / `I18N.ja/en.tabGuides.codegen` 撤去、`I18N.ja/en.tips.codegenPipeline`・`I18N.ja/en.codegenPipeline`・`renderCodegenPipelineDisclosure()`・`setCodegenPipelinePopoverOpen()`・`setupCodegenPipelineDisclosure()` 追加、タブ切替クローズ＆`#pg-cli-dialog` 接続）
- [x] [styles.css](../../../../site/styles.css)（`.pg-codegen-meta-row` / `.pg-cgpipe-*` ダーク・`[data-theme="light"]`・`:focus-visible`・`<= 640px` スタイル追加）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（`#pg-guide-codegen` 不在、新 DOM/ARIA/ツールチップパリティ 26/26、`I18N.ja/en.codegenPipeline` キーワード、ライト/ダーク CSS、`formatCliCommands` CWE-20 fail-closed 検証）

---

## 4. 検証結果 / Verification Results
- `./build/verify_pages_site`: **PASS**（3 HTML files, 5 JS files, 11 required assets, playground manifest verified）
- `bash tests/backend/test_playground_site_e2e.sh`: **PASS（全 4 グループ）**
  - DOM ID parity: **220/220 matched**
  - Targeted I18N tips parity: **26 keys, 26 static**
  - CSS braces balanced (`423 == 423`), zero-CLS / CSP / `innerHTML` / inline `style` 負例すべて拒否
  - `#1409/#1421 progressive-disclosure pipeline pill/popover (JA/EN, A11y, light/dark) & dynamic formatCliCommands (CWE-20 fail-closed)` PASS
  - HTTP 200 on all 25 site & playground assets
- `bash .githooks/pre-commit`: **PASS**（Zero Gauche、`lint_sexpr` 784 files、`verify_markdown_links` 127 files / 0 errors、`verify_pages_site`、`verify_public_claims`）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `#pg-panel-codegen` 上部の `<p id="pg-guide-codegen">` が完全に撤去され、`.pg-codegen-bar` 上の常設バナー高さが `0px` になっていること
- [x] `.pg-codegen-meta-row` 内に `#pg-codegen-meta` と `#pg-codegen-pipeline-btn`（`Slim ⓘ`）が追加行数なしで収まっていること
- [x] マウスホバー／キーボードフォーカスで `data-tip-key="codegenPipeline"` のポータルツールチップ（JA/EN）が表示されること（ユニーク `data-tip-key` 数 = 26 件、`12..28` 範囲内）
- [x] クリック / `Enter` / `Space` で `#pg-codegen-pipeline-popover` が開閉し、`Esc`（フォーカス復帰）・外側クリック・タブ切り替えで閉じること
- [x] ポップオーバー内に Slim 経路（`desugar` / `CP0` / `LVN` / `ANF` / `LIR` / `Pass 135 DCE`・モジュールサイズ）と CLI フル経路（`--dce-output` / `Annotator` / `RTyper` / `Braun SSA` / `Peephole`）の比較が表示され、`#pg-codegen-open-cli` 押下で `#pg-cli-dialog` を開いて確認できること
- [x] JA/EN 両言語およびダーク／ライト両テーマでレイアウト崩れ・コントラスト不足がなく、`<= 640px` モバイル幅で水平オーバーフローが発生しないこと
- [x] `innerHTML`・インラインイベントハンドラ・インライン `style` 属性の追加が 0 件であること（Strict CSP 準拠）
- [x] `bash tests/backend/test_playground_site_e2e.sh`、`./build/verify_pages_site`、`bash .githooks/pre-commit` が 100% PASS すること
