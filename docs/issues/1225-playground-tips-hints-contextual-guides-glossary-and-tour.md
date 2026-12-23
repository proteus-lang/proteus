---
ID: 1225
種別: Feature
優先度: High
ステータス: Open (In Progress)
ブランチ: feat/1225-playground-tips-hints-contextual-guides-glossary-and-tour
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 2: Tip/Hint ツールチップ・タブ解説・スニペット連動ガイド・ミニ用語集および 3 分体験ツアー拡充 (ID: 1225)

## 1. 概要 / Summary
厳格な CSP 要件（`style-src 'self'`・インライン style/イベントハンドラ禁止・`innerHTML` 禁止・外部 CDN ゼロ）を完全に維持したまま、初見ユーザーが迷わず Proteus の特徴（R7RS VM・Direct Cogen・ブラウザ内ライブ Wasm32 コンパイル・0-import 境界検査・Fuel サンドボックス）を理解・体験できる Tip/Hint および解説 UI を追加する。

### 主な追加機能
1. **インライン `?` ツールチップ**（CSS / `aria-expanded` / `aria-describedby`、キーボード操作対応）: `Fuel`、`Timeout`、`即時実行` vs `Wasm にコンパイル`、メトリクスバッジ（`外部依存`）の意味を 1〜2 文で簡潔に解説する。
2. **プレビュータブ上部の「1 行ガイドバー」**: `WAT`、`LIR / 最適化コード`、`C / JS 呼び出し`、`Wasm 概要` の各タブで「いま表示している出力は何で、どこに注目するとよいか」を示す。
3. **スニペット・状態連動の「この例のポイント & 次に試すこと（Try Next）」カード**: 選択中スニペットの解説と次の操作ヒントを表示し、特に `mini_rules` 編集時には汎用評価器へ切り替わった旨と「『Wasm にコンパイル』を押すと書き換えたルール専用の Wasm をその場で生成できる」旨の CTA 付き案内を表示する。
4. **3 分体験ガイド（`#pg-tour`）の強化**: 各ステップ実行時に注目ポイントのミニ解説を表示し、`proteus-compiler.wasm` によるブラウザ内ライブ Wasm コンパイル体験ステップ（5 ステップ目）を新たに追加する。
5. **コンパクトな日英ミニ用語集（`<details id="pg-glossary">`）**: WebAssembly / WAT、R7RS Scheme、PEG / DSL、事前特化コンパイル（二村射影 / Direct Cogen）、LIR、0-import / C ABI、Fuel サンドボックスの 7 項目を簡潔に解説する。

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1224 (Browser Playground UI/UX 改善 Phase 1: UI バグ修正・サイズ動的同期・用語一般化)](closed/1000-1499/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md)（Closed・前提）
  - [#1226 (Browser Playground UI/UX 改善 Phase 3: レイアウト・進捗・修復・a11y)](1226-playground-layout-progress-cancel-error-recovery-and-a11y.md)（後続）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](closed/1000-1499/1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](closed/1000-1499/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: ツールチップ・タブガイド・Try Next カード・ツアー解説・ミニ用語集のすべての DOM は静的 HTML または `document.createElement` + `textContent` のみで構築する。`.innerHTML`・インライン `style`・インライン `on*` 属性は厳禁。
- **厳格 CSP ＆ Zero-CDN**: `style-src 'self'`, `script-src 'self' 'wasm-unsafe-eval'`, `worker-src 'self'` を維持。外部 CDN・フォント・スクリプト不使用。`localStorage` 不使用（ツアー進捗はセッション内 `Set` のみで保持）。
- **キーボード・フォーカス安全性**: ツールチップは `click` / `focus` / `Escape` および外側クリックで安全に開閉し、フォーカストラップを発生させない。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../site/playground.html)
- [ ] [playground.js](../../site/playground.js)
- [ ] [styles.css](../../site/styles.css)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [verify_pages_site.py](../../scripts/verify_pages_site.py)

※ 既存の Wasm バイナリおよび `site/playground-assets/manifest.json` の再ビルドは不要。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1225-playground-tips-hints-contextual-guides-glossary-and-tour`

1. **`site/playground.html` の Tip/Hint・ガイド・用語集・ツアーマークアップ追加**
   - 次の 4 箇所に `.pg-tip-wrap`（`<button type="button" class="pg-tip-btn" aria-expanded="false" aria-controls="pg-tip-..." aria-describedby="pg-tip-...">?</button>` ＋ `<span id="pg-tip-..." class="pg-tip-pop" role="tooltip"></span>`）を配置:
     - `pg-tip-actions`（`#pg-compile` 横: 即時実行とライブ Wasm コンパイルの違い・初回コンパイラ読込サイズ）
     - `pg-tip-fuel`（`#pg-fuel` 横: ステップ上限・`0` は無制限）
     - `pg-tip-timeout`（`#pg-timeout` 横: Web Worker 強制停止と安全再起動）
     - `pg-tip-imports`（`#pg-badge-imports` 横: `0 imports` = 外部依存ゼロの独立 Wasm）
   - `#pg-preset-banner` 直下に `<aside id="pg-try-next" class="pg-try-next" hidden>` を追加（内部に `#pg-try-point`, `#pg-try-action`, および任意 CTA `#pg-try-cta` [`hidden`]）。
   - 各 `.pg-tab-panel` 先頭に 1 行ガイドバー（`#pg-guide-wat`, `#pg-guide-lir`, `#pg-guide-abi`, `#pg-guide-info`）を追加。
   - `<details id="pg-tour">` を拡張: 5 ステップ目ボタン `#pg-tour-s5`（`data-tour-step="5"`）を追加し、`#pg-tour-progress` の初期表示を `0/5` へ変更、内部に `#pg-tour-callout`（`<div id="pg-tour-callout" class="pg-tour-callout" hidden>`）を追加。
   - `<details id="pg-glossary" class="pg-glossary">`（`<summary id="pg-glossary-title">` ＋ `<dl id="pg-glossary-list" class="pg-glossary-grid">`）をページ下部に追加し、`.pg-intro` 内にコンパクトなジャンプ導線 `#pg-glossary-link`（`href="#pg-glossary"`）を配置。
2. **`site/playground.js` の I18N 辞書拡充とインタラクション実装**
   - `I18N.ja` / `I18N.en` に以下を追加:
     - `tips`: `{ actions, fuel, timeout, imports }`
     - `tabGuides`: `{ wat, lir, abi, info }`
     - `snippetHints`: `scheme` / `mini_rules` / `discount` 全スニペット分の `{ point, next }`、プリセット既定キー、および `mini_rules_edited`（`{ point, next, ctaLabel }`）
     - `tourSteps`（5 要素: Step 5 にブラウザ内ライブ Wasm コンパイルを追加）および `tourCallouts`（5 要素の注目ポイント解説）
     - `glossaryTitle` および `glossary` 配列（7 項目: WebAssembly / WAT、R7RS Scheme、PEG / DSL、事前特化コンパイル（二村射影 / Direct Cogen）、LIR、0-import / C ABI、Fuel サンドボックス）
   - `setupTooltips()` を実装: クリックで `.is-open` / `aria-expanded` をトグルし、他ツールチップを閉じ、`Escape` および外側クリックで全閉する。
   - `renderTryNext(hintKey)` を実装: `lastHintKey` を保持して `#pg-try-point` / `#pg-try-action` / `#pg-try-cta` を更新（`hintKey === "mini_rules_edited"` 時のみ CTA を表示し `compileCurrent()` へ結線）。`applyPresetDefaults`・`applySnippet`・`updateMiniRulesEngineState` から呼び出す。
   - `renderGlossary()` を実装: `createElement` + `textContent` で `<div class="pg-glossary-item"><dt>...</dt><dd>...</dd></div>` を構築。
   - `runTourStep(step)` を 5 ステップ対応に拡張（Step 5: `scheme` プリセット選択 → `closure` など簡潔な例を投入 → `compileCurrent()` → `#pg-tab-wat` 選択）、`#pg-tour-progress` を `X/5` 表記にし `#pg-tour-callout` を表示。初期ロード時は URL 共有復元（`shared`）でない場合のみ `#pg-tour` を展開する。
   - `renderLocalizedUI()` からツールチップ本文・タブガイド・`lastHintKey`・`lastTourStep` 解説・用語集を再描画し、`EN / 日本語` 切替へ完全追従させる。
3. **`site/styles.css` のスタイル追加**
   - `.pg-tip-wrap`, `.pg-tip-btn`, `.pg-tip-pop`（`:hover`, `:focus-within`, `.is-open` で表示、高コントラスト背景・適切な `z-index`・モバイル幅ではみ出さない最大幅制御）。
   - `.pg-try-next`, `.pg-tab-guide`, `.pg-tour-callout`, `.pg-glossary`, `.pg-glossary-grid`（デスクトップ 2 列、`<= 900px` 1 列）, `.pg-glossary-item`（ライト/ダーク両テーマ対応）。
4. **`tests/backend/test_playground_site_e2e.sh` の検証追加**
   - 既存の DOM ID パリティ検査により新規追加された全 `getElementById` の整合を自動保証。
   - `playground.html` における `#pg-glossary`・`#pg-tour-s5`・`#pg-try-next`・`role="tooltip"` の存在確認を追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [ ] 全 4 箇所の `?` ツールチップがマウスホバー・フォーカス・クリックで開閉でき、`Escape` / 外側クリックで閉じられること
- [ ] プレビュータブ 4 枚それぞれの先頭に 1 行ガイドバーが表示されること
- [ ] スニペット選択時に「ポイント & 次に試すこと」が切り替わり、`mini_rules` を編集した際にライブコンパイル誘導 CTA（`#pg-try-cta`）が表示・動作すること
- [ ] 3 分体験ガイドが 5 ステップ（ライブ Wasm コンパイルを含む、`X/5`）になり、各ステップ実行時に注目ポイント解説（`#pg-tour-callout`）が表示されること
- [ ] 7 項目の日英ミニ用語集（`#pg-glossary`）が開閉でき、`EN / 日本語` 切替時にすべての解説・ツールチップ・ガイド文言が即時更新されること

### 品質・セキュリティゲート
- [ ] `python3 scripts/verify_pages_site.py`: PASS（厳格 CSP・インライン style/script ゼロ・`innerHTML`/`localStorage` ゼロ）
- [ ] `make test_playground_site_e2e`: PASS（DOM ID パリティ・新規 UI 要素チェック・HTTP 200 を含む全 4 グループ）
- [ ] `node --input-type=module --check < site/playground.js`: PASS
- [ ] `site/styles.css` 波括弧均衡チェック: PASS
- [ ] `make verify_zero_gauche lint_sexpr test_lint_sexpr && bash .githooks/pre-commit`: PASS
