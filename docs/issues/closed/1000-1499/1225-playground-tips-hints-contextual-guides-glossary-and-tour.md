---
ID: 1225
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1225-playground-tips-hints-contextual-guides-glossary-and-tour
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 2: Tip/Hint ツールチップ・タブ解説・スニペット連動ガイド・ミニ用語集および 3 分体験ツアー拡充 (ID: 1225)

## 1. 概要 / Summary
厳格な CSP 要件（`style-src 'self'`・インライン style/イベントハンドラ禁止・`innerHTML` 禁止・外部 CDN ゼロ）を完全に維持したまま、初見ユーザーが迷わず Proteus の特徴（R7RS VM・Direct Cogen・ブラウザ内ライブ Wasm32 コンパイル・0-import 境界検査・Fuel サンドボックス）を理解・体験できる Tip/Hint および解説 UI を実装した。

### 追加機能
1. **インライン `?` ツールチップ**（CSS + `aria-expanded` / `aria-controls` / `aria-describedby`、クリック・フォーカス・`Escape`・外側クリック対応）: 実行モードの違い（即時実行 vs ライブ Wasm コンパイル）、`Fuel`、`Timeout`、`外部依存 (imports)` の 4 箇所を簡潔に解説。
2. **プレビュータブ上部の「1 行ガイドバー」**: `WAT` / `LIR / 最適化コード` / `C / JS 呼び出し` / `Wasm 概要` の各タブで表示内容と注目ポイントを提示。
3. **スニペット・状態連動の「ポイント & 次に試すこと（Try Next）」カード**: 全スニペット（`scheme` 12 件・`mini_rules` 4 件・`discount` 3 件）およびプリセット既定値に対応するヒントを日英実装。特に `mini_rules` 編集時は汎用評価器へ切り替わった旨と `Wasm にコンパイルして特化する` CTA ボタン（`#pg-try-cta`）を表示してライブコンパイルへ直結。
4. **3 分体験ガイド（`#pg-tour`）の 5 ステップ化**: 5 ステップ目として `proteus-compiler.wasm` によるブラウザ内ライブ Wasm コンパイル体験を追加し、各ステップ実行時に注目ポイント解説（`#pg-tour-callout`）を表示。非共有リンクアクセス時は初回展開。
5. **コンパクトな日英ミニ用語集（`<details id="pg-glossary">`）**: 7 項目（WebAssembly / WAT、R7RS Scheme、PEG / DSL、事前特化コンパイル（第 1 二村射影 / Direct Cogen）、LIR、0-import / C ABI、最大ステップ数 (Fuel) サンドボックス）を解説し、ヘッダ直下から `#pg-glossary-link` でジャンプ可能にした。

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1224 (Browser Playground UI/UX 改善 Phase 1: UI バグ修正・サイズ動的同期・用語一般化)](1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md)（Closed・前提）
  - [#1226 (Browser Playground UI/UX 改善 Phase 3: レイアウト・進捗・修復・a11y)](1226-playground-layout-progress-cancel-error-recovery-and-a11y.md)（Closed・後続）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: ツールチップ・タブガイド・Try Next・ツアー解説・ミニ用語集は静的 HTML および `document.createElement` + `textContent` のみで構築。`.innerHTML`・インライン `style`・インライン `on*` 属性はゼロ。
- **厳格 CSP ＆ Zero-CDN**: `style-src 'self'`, `script-src 'self' 'wasm-unsafe-eval'`, `worker-src 'self'` を維持。`localStorage` 不使用（ツアー進捗はセッション内 `Set` のみ）。
- **キーボード・フォーカス安全性**: `setupTooltips()` により `click` / `focus-within` / `Escape` / 外側クリックでフォーカストラップなく開閉。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)
- [x] [playground.js](../../../../site/playground.js)
- [x] [styles.css](../../../../site/styles.css)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（検証対象として変更不要を確認）

※ 既存の Wasm バイナリおよび `site/playground-assets/manifest.json` の再ビルドは不要。

---

## 5. 実装内容 / Implementation Summary
Target Branch: `feat/1225-playground-tips-hints-contextual-guides-glossary-and-tour`

1. `site/playground.html`: `#pg-glossary-link`、4 箇所の `.pg-tip-wrap` / `role="tooltip"`、`#pg-try-next` + `#pg-try-cta`、4 タブの `#pg-guide-{wat,lir,abi,info}`、`#pg-tour-s5`（`0/5`）+ `#pg-tour-callout`、`<details id="pg-glossary">` + `<dl id="pg-glossary-list">` を追加。
2. `site/playground.js`: `I18N.{ja,en}` に `tips` / `tipAria` / `tabGuides` / `snippetHints` / `tourSteps`（5 要素）/ `tourCallouts`（5 要素）/ `glossaryTitle` / `glossary`（7 項目）を追加し、`setupTooltips()`・`renderTooltipsAndGuides()`・`renderTryNext()`・`renderTourCallout()`・`renderGlossary()` を実装。`runTourStep(5)`・`updateMiniRulesEngineState()`・`applyPresetDefaults()`・`applySnippet()`・`renderLocalizedUI()`・`init()` へ結線。
3. `site/styles.css`: `.pg-intro-head` / `.pg-glossary-jump` / `.pg-tip-*` / `.pg-try-*` / `.pg-tab-guide` / `.pg-tour-callout` / `.pg-glossary-*` を追加（ライト/ダーク両テーマ・`<= 900px` レスポンシブ対応）。
4. `tests/backend/test_playground_site_e2e.sh`: `#1225` 新規要素・`role="tooltip"`（4 件以上）・`playground.js` シンボル存在チェックを追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] 全 4 箇所の `?` ツールチップがマウスホバー・フォーカス・クリックで開閉でき、`Escape` / 外側クリックで閉じられること
- [x] プレビュータブ 4 枚それぞれの先頭に 1 行ガイドバーが表示されること
- [x] スニペット選択時に「ポイント & 次に試すこと」が切り替わり、`mini_rules` 編集時にライブコンパイル誘導 CTA（`#pg-try-cta`）が表示・動作すること
- [x] 3 分体験ガイドが 5 ステップ（ライブ Wasm コンパイルを含む、`X/5`）になり、各ステップ実行時に注目ポイント解説（`#pg-tour-callout`）が表示されること
- [x] 7 項目の日英ミニ用語集（`#pg-glossary`）が開閉でき、`EN / 日本語` 切替時にすべての解説・ツールチップ・ガイド文言が即時更新されること

### 品質・セキュリティゲート（実測結果）
- [x] `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets, manifest verified）
- [x] `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4 グループ、負例 8 件、DOM ID パリティ **`114/114`**、`#1224/#1225` 回帰チェック、HTTP 200 × 17 パス）
- [x] `I18N` JA/EN パリティ Node.js 単体検証（`tips` / `tipAria` / `tabGuides` / 全 `snippetHints` / 5 `tourSteps`・`tourCallouts` / 7 `glossary`）: **PASS**
- [x] `python3 scripts/verify_public_claims.py --check`: **PASS**（`bin/proteus-boot` SHA-256 `399234cbda23...` 不変）
- [x] `site/styles.css` 波括弧均衡チェック: **PASS**（`266 == 266`）
- [x] `bash .githooks/pre-commit`: **PASS**（Zero Gauche, `lint_sexpr` 552 file(s), `test_lint_sexpr` 27 tests, `test_r7rs_traceability` 195 `.sld` / 84 `.scm`, residual `ulisp` 0 件）
