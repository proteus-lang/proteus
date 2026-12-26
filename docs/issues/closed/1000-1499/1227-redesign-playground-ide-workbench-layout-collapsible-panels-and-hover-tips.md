---
ID: 1227
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] Browser Playground UI/UX 全面刷新: index.html ヘッダー統一・開閉式 4 領域 IDE ワークベンチ・単一 Portal Tip/Hint・価値伝達導線・ミニ用語集削除 (ID: 1227)

## 1. 概要 / Summary

現行 Browser Playground（`site/playground.html`）は Phase 1〜3（#1224〜#1226）で機能・解説・進捗制御を拡充した一方、縦積み構成（`.pg-intro`・バナー・Try Next・スニペットバー・バッジ・初期展開ツアー等 約 10 ブロック）により、`1280×800` ビューポートで**ソースコードエディタ 1 行目が Y ≈ 666〜780 px まで押し下げられ見切れる**課題があった。

本 Issue では 3 観点の UI/UX 専門レビュー（**① 初回体験・価値伝達 / ② IDE エルゴノミクス・空間設計 / ③ マイクロインタラクション・A11y・CSP**）を統合し、以下 **6 領域をもれなく刷新**し、**エディタ 1 行目 Y ≤ 150 px（設計値 `142px`）・`1280×800` で `28行` 可視**、かつ**初見 3〜5 秒で Proteus の 4 大価値が伝わる**開閉式 IDE ワークベンチを構築した。

### 多角 UI/UX レビュー統合サマリー
- **価値伝達（Value Storytelling）の補強**: エディタ上部の縦幅を 1px も増やさず **バリューピル / 価値直結モード名 / 常設ツアー起動ボタン / 初期 2 行コメント / 3 段階 Aha! リレー CTA / WAT ビフォー・アフター明示**で価値伝達を担保。
- **空間・操作性（IDE Ergonomics）の破綻根絶**: 流体グリッド・32px ステータスバー移設・可変分割比率・空 stdout 圧縮・モバイル縦積み解除で全ビューポートの横溢れ・多重スクロールを解消。
- **Tooltip / A11y / CSP の致命的欠陥回避**: `overflow-y: auto` 内のクリッピング、置換要素非対応、二重読み上げを **単一 Fixed Portal `#pg-tooltip` + CSSOM `--tip-x/--tip-y`** へ転換して根絶。

### 1.1 ヘッダーの `site/index.html` 統一
- `site/index.html` と同一構造のヘッダー（全幅 `54px`、ブランド表記 `MIT · Verified Workbench`）、6 リンク（`./#features` / `./#architecture` / `./#benchmarks` / `./#quickstart` / `./#docs` / `./playground.html` [`aria-current="page"`]）、EN / テーマ / GitHub へ統一し、`.pg-mobile-home` を削除。`<= 420px` で `.brand-badge` を非表示（DOM 保持）とし 1 行 `50px` を維持。

### 1.2 価値伝達を組み込んだ 4 領域 IDE ワークベンチ
- `.pg-intro` を削除し `<h1 class="sr-only">` を配置。エッジ・トゥ・エッジ `.pg-workbench-shell`（`100dvh`、`1px` ヘアライン分割）を構築。
- **横トップメニュー `#pg-top-bar`（展開 `48px` / 折畳み `34px` + 下縁 `2px` プログレス `#pg-top-progress`）**: 常時表示スロット（左/右/集中/上トグル、折畳みモードチップ、Run / Compile / Cancel、ステータス / ms）＋展開時スロット（`#pg-value-pill`、`#pg-mode-tabs` [`R7RS Scheme` / `DSL 特化 (Cogen)` / `0-import 出力`]、`#pg-tour-launch` [`0/5`]、Reset、Share）。
- **左縦サイドメニュー `#pg-left-panel`（`clamp(236px, 19vw, 268px)`）**: プリセット要約、カテゴリ別 1 列スニペット一覧（全 19 件統合、`#pg-snippet-more` 廃止）、実行制限（`Fuel` / `Timeout` + クイックプリセット `200`/`10k`/`100k`/`∞` + 1 行マイクロヘルプ）、初期閉 `<details id="pg-tour">`、初期閉 `<details id="pg-cli-panel">`。
- **中央縦メインコンテンツ `#pg-center-panel`（`minmax(380px, 1.15fr)`）**: エディタヘッダ `32px`、2 行初期ガイドコメント（VM / コンパイラ両通過検証済）、`13px / 20px` エディタ（ガター・コメント `#8496ae`）、3 段階 Aha! リレー CTA バー `#pg-try-next`（`30px`）、エディタフッター `26px`、下部入力ドック `#pg-input-dock`（`scheme` 時は `0px`、他モード時は 1 行 `~62px`）。
- **右縦インスペクタ／出力 `#pg-right-panel`（`minmax(340px, 0.95fr)`）**: `data-right-split="balanced|output|inspector"` + `#pg-stdout:empty` 圧縮（`28px`）、上段出力/ベンチ切替（`role="group"` + `aria-pressed`）、下段 4 タブインスペクタ（固定 `max-height` 撤廃、1 行 `.pg-wat-bar`、`#pg-guide-wat` ビフォー／アフター動的表示 + `#pg-guide-wat-cta`）。
- **32px スリムフッター（IDE ステータスバー）**: `#pg-limits-jump-btn`・`#pg-badge-bytes`・`#pg-badge-imports`・`#pg-status-hint`・コンパクト `#pg-pipeline`（`<= 1024px` 省略）・ローカル完結表記。

### 1.3 開閉制御・ショートカット・レスポンシブ
- `data-panel-{top,left,right}` + `data-focus`（インライン `style`・`localStorage` 0 件）、集中モード解除ピル＆メモリ内直前状態復元、閉鎖前フォーカス退避 → `inert` + `aria-hidden="true"`、非衝突ショートカット（`Ctrl/⌘+B`, `Ctrl/⌘+Alt+J`, `Ctrl/⌘+Alt+T`, `Ctrl/⌘+Alt+Z`, `Esc` 優先順 1→2→3）、`<= 1279px` / `<= 1024px` / `<= 768px` / `<= 420px` 対応。

### 1.4 単一 Fixed Portal Tooltip（全 40 要素以上・WCAG 1.4.13 準拠）
- `<body>` 末尾の単一 Portal `<div id="pg-tooltip" role="tooltip">`（`position: fixed; z-index: 900`）＋ CSSOM `--tip-x/--tip-y` 自動反転・`8px` クランプ、`pointerType === "mouse"`（`260ms` / `#pg-snippets` `320ms` 右配置）、hoverable（`120ms` 猶予）、`:focus-visible` `150ms` デバウンス、`#pg-status-hint` `0ms`、`Esc` 消去＆再発火抑止、`data-tip-key` 静的 `72` 件 / `I18N` 辞書 `91` キー日英完全一致。

### 1.5 ミニ用語集の完全削除と 3 層理解支援
- `#pg-glossary`・`#pg-glossary-link`・`I18N.*.glossary*`・`renderGlossary()`・`.pg-glossary*` を完全削除し、E2E 不在回帰ガードを追加。7 概念をインライン平易ラベル・4 タブ 1 行ガイド・左パネル要約＆制限マイクロヘルプへ再配置。

### 1.6 厳格 CSP・コントラスト・`site/app.js` 契約
- 厳格 CSP 維持、`innerHTML`・`cssText`・`setAttribute("style")`・`localStorage` 0 件。`.pg-gutter`/`.tok-comment` → `#8496ae`、ライト `--success-text: #047857`・`--danger-text: #b91c1c`。`role="tab"` == 4 かつ `role="tabpanel"` == 4、`[data-en][data-ja]` 単一テキスト整合、`prefers-reduced-motion: reduce` 対応。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md](1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology.md)
  - [1225-playground-tips-hints-contextual-guides-glossary-and-tour.md](1225-playground-tips-hints-contextual-guides-glossary-and-tour.md)
  - [1226-playground-layout-progress-cancel-error-recovery-and-a11y.md](1226-playground-layout-progress-cancel-error-recovery-and-a11y.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)
- [x] [playground.js](../../../../site/playground.js)
- [x] [styles.css](../../../../site/styles.css)
- [x] [index.html](../../../../site/index.html)（ヘッダー構造・リンク・クラス参照元、無変更）
- [x] [app.js](../../../../site/app.js)（グローバル `[role='tab'][data-tab-target]`・`[data-en][data-ja]` 束縛との整合確認、無変更）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（無変更で PASS）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1227-redesign-playground-ide-workbench-layout-collapsible-panels-and-hover-tips`

### 4.1 ビューポート別ピクセル予算
| ビューポート | 縦予算（Header `54` + Top `48` + Footer `32` = `134px`） | 横配分（左 / 中 / 右） | エディタ開始 Y / 可視行数 |
| :--- | :--- | :--- | :--- |
| **`1440×900`** | 本体 `766px` | `268px` / `641px` / `529px` | `Y = 142px` / `33行` |
| **`1280×800`** | 本体 `666px` | `243px` / `568px` / `469px` | `Y = 142px` / `28行` |
| **`1025–1047px`** | 本体 `634px`（`768px` 高） | `236px` + `minmax(380)` + `minmax(340)` = `956px` | 横溢れ 0px |
| **`1024×768`** | 本体 `634px`（左ドロワー初期閉） | 中 `560px` / 右 `464px` | `Y = 142px` / `26行` |
| **`390×844`** | `height: auto; overflow: visible;` 自然縦スクロール | 1 カラム `390px`（`.brand-badge` 非表示で `50px` ヘッダー） | エディタ先頭（`min-height: 300px`） |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `site/playground.html` のヘッダーが `site/index.html` と同一構成に統一され、`.pg-mobile-home` が削除されていること
- [x] `1280×800` でエディタ 1 行目が **Y ≤ 150 px（設計値 `142px`）・`28行` 可視**、`1440×900` で **`33行`**、**`1025–1047px` 横溢れ 0px** であること
- [x] `#pg-top-bar`（`48px`/`34px`）・`#pg-left-panel`・`#pg-right-panel` が独立開閉でき、4 トグル常時表示・集中モード解除ピル・直前状態復元・フォーカス退避 → `inert` + `aria-hidden="true"` が機能すること
- [x] `#pg-value-pill`・価値直結モードラベル・常設 `#pg-tour-launch`・2 行初期コメント（VM & コンパイラ両通過）・3 段階 Aha! リレー CTA・`#pg-guide-wat` ビフォー／アフター切替が機能すること
- [x] 32px フッターステータスバー・`data-right-split`・`#pg-stdout:empty` 圧縮・`#pg-input-dock`（`scheme` 0px / 他 1 行）が実装されていること
- [x] 3 分体験ツアーと CLI 再現が初期閉、スニペット全 19 件が左パネルカテゴリ別 1 列リストに統合され、`.pg-wat-bar` が 1 行収容されること
- [x] 単一 Fixed Portal `<div id="pg-tooltip" role="tooltip">`・`data-tip-key` 静的 `72` 件 / `I18N` `91` キー日英完全一致・孤立 `?` ボタン 4 件廃止を満たすこと
- [x] ミニ用語集が完全削除され、7 概念が 3 層理解支援に再配置されていること
- [x] WCAG AA コントラスト（`#8496ae`, `--success-text: #047857`, `--danger-text: #b91c1c`）と `prefers-reduced-motion: reduce` を満たすこと
- [x] 非衝突ショートカット・`Esc` 優先順 1→2→3・レスポンシブ（`<= 1279px` / `<= 1024px` / `<= 768px` / `<= 420px`）が成立すること
- [x] `role="tab"` == 4 かつ `role="tabpanel"` == 4、`[data-en][data-ja]` 単一テキスト整合、`verify_pages_site.py`・`test_playground_site_e2e.sh`・`pre-commit` が 100% PASS すること

---

## 6. 検証結果 / Verification Results
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets, playground manifest verified）
- `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（全 4/4 グループ）
  - `[1/4]` manifest 整合・#1224〜#1227 ワークベンチ・ヘッダー統一・`app.js` 契約・ミニ用語集不在・**72 static tip keys** PASS
  - `[2/4]` 負例セキュリティ検査 **8/8** PASS
  - `[3/4]` `node --check` 4/4・**DOM ID parity `156/156`**・`proteus-vm.wasm` 11/11・`mini_rules.wasm` 5/5・`rules_eval.wasm`・`discount_rules.wasm`・URL hash CWE-20/400・`proteus-compiler.wasm` live compile・**`I18N` tips parity（`91` keys, `72` static）＆ 日英 2 行初期コメント（VM + Compiler）** PASS
  - `[4/4]` ローカル HTTP 200（17/17 アセット）PASS
- Node.js 単体テスト: CSS 波括弧 **`398 == 398`**・禁止 DOM/CSSOM パターン **0**・`I18N` JA/EN 深層キー一致・`renderSyntaxHighlight` / `analyzeParens` PASS
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（552 files, 27/27）
- `bash .githooks/pre-commit`: **PASS**（R7RS traceability 195 `.sld` + 84 `.scm`, residual ulisp check 0）
