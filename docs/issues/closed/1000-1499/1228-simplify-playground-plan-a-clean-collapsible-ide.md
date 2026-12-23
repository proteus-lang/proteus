---
ID: 1228
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] Browser Playground UI 簡素化（案 A: Google Docs 型メニューバー & すっきり開閉 2 ペイン IDE）(ID: 1228)

## 1. 概要 / Summary

#1224〜#1227 の機能追加が「足し算」に寄りすぎた結果、`1280×800` 画面内に約 65 個以上のボタン・バッジ・タブ・通知・重複導線が押し込まれ、主役である「コードを書いて実行する体験」が埋没していた。

本 Issue では **案 A（すっきり開閉 IDE 型）** として大胆な引き算を行い、さらにローカル確認フィードバックを反映して **Google Docs 型ドロップダウンメニューバー（カスケードサブメニュー付き）＋ 視覚的 SVG 右ペイン開閉ボタン ＋ 左サイドバー/上部折畳み撤廃** のすっきりした 2 ペイン IDE へ刷新する。

### 主な設計変更
1. **Google Docs 型トップメニューバー（44px）**:
   - 左側に `モード` / `サンプル`（4 カテゴリ・カスケードサブメニュー `▸`）/ `コード`（コピー・リセット・共有・`ダウンロード ▸`・`CLI で再現...`）/ `実行`（実行・Wasm 生成・中止・`ステップ上限 (Fuel) ▸`・`タイムアウト ▸`）/ `表示`（右パネル表示切替＋6 タブ切替）/ `ガイド`（3 分ツアー 5 ステップ）の 6 メニューを集約。
   - ステータス表示（`.pg-menubar-status`: `#pg-badge-status` / `#pg-badge-elapsed`、`tabular-nums`）を操作ボタン群の**左側**へ分離し、文字幅変化によるボタン横揺れを解消。
   - 右側に最小限の主要アクション（`実行` [再生 SVG] / `Wasm 生成` / `中止` [常時マウント `disabled` 切替] / **視覚的 SVG 右パネル開閉ボタン**）を配置。
2. **上部ツールバー折畳み（`▲`）と左サイドバーの完全撤廃**:
   - `#pg-toggle-top` / `data-panel-top` / `#pg-left-panel` / `#pg-toggle-left` / `#pg-drawer-backdrop` / `#pg-mode-tabs` を削除し、初期状態から画面いっぱいの **2 ペイン（コード＋単一タブ右ペイン）** に統一。
3. **視覚的 SVG 右パネル開閉ボタン（3 箇所同期）**:
   - メニューバー右端の SVG パネルトグル（開閉状態を塗りつぶし表現、`aria-pressed` 連動）。
   - 右ペインタブバー右端の「右へ折りたたむ」SVG アイコン（`#pg-right-close`）。
   - 右パネル閉時にエディタ右端に出る再開エッジタブ（`#pg-reopen-right`）。
4. **右パネル単一 6 タブ統合 & 見切れ防止・ネイティブ `<dialog>` モーダル**:
   - `実行結果` / `WAT` / `LIR` / `C / JS` / `概要` / `速度比較`（`mini_rules` 時）の単一 `role="tablist"`（`site/app.js` ネイティブ管理）。
   - `.pg-tabs` で共通 `.tab-list` の `padding-bottom: 14px; border-bottom; flex-wrap: wrap;` を明示リセットし、`.pg-editor-head` / `.pg-right-head` を `40px` 高に統一してタブ選択線・フォーカスリングの見切れを解消。
   - `詳細設定...` と `CLI で再現...` はネイティブ `<dialog>`（`showModal()`）へ退避し、エディタ領域のノイズを徹底削減。
5. **エディタ周辺のノイズ全廃 & 静かな 26px フッター**:
   - `14px / 1.6`（`22.4px/行`）、現在選択中の `Scheme / fib(10)` コンテキスト表示、アイコンのみのソースコピーボタン。
   - 下部 26px フッター（左: `100% Browser Wasm32 · Zero Server · Web Worker Sandbox`、右: エンジン・サイズ・imports・`MIT`）。
6. **静かな厳選ツールチップ（22 キー・`380ms` 遅延）**:
   - 単一 Fixed Portal `#pg-tooltip`（CSP `style-src 'self'`・WCAG 1.4.13 準拠）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1227-redesign-playground-ide-workbench-layout-collapsible-panels-and-hover-tips.md](1227-redesign-playground-ide-workbench-layout-collapsible-panels-and-hover-tips.md)
  - [1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md](1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)
- [x] [styles.css](../../../../site/styles.css)
- [x] [playground.js](../../../../site/playground.js)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（無変更で PASS）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1228-simplify-playground-plan-a-clean-collapsible-ide`

1. `site/playground.html` を Google Docs 型 6 メニューバー（`role="menubar"` / `role="menu"` / カスケードサブメニュー）、視覚的 SVG 右ペイン開閉ボタン（`#pg-toggle-right` / `#pg-right-close` / `#pg-reopen-right`）、ゼロシフト操作バー（`.pg-menubar-status` 左分離＆`#pg-cancel` `disabled` 常時マウント）、ネイティブ `<dialog>`（`#pg-settings-dialog` / `#pg-cli-dialog`）、単一右 6 タブ構成へ刷新する。
2. `site/styles.css` の `.pg-*` を `54px 44px minmax(0, 1fr) 26px` の 2 ペイン構成、メニューポップアップ・サブメニュー（右端自動左反転＆モバイル縦展開＆最大高スクロール）、SVG パネルトグル状態表現、`dialog::backdrop`、`.pg-tabs` 共通 `.tab-list` リセット＆`40px` ヘッダ統一、ツールバー `transform: none`、内側フォーカスリングへ更新する。
3. `site/playground.js` に `setupMenuBar()`（クリック開閉、ホバー遷移、矢印キー移動、`Escape`、外側クリック閉じ）、動的 `サンプル` サブメニュー生成、`syncMenuChecks()`、ダイアログ制御、`#pg-cancel` `disabled` 切替を実装し、全右ペイン開閉導線を `toggleRightPanel()` へ統一する。
4. `tests/backend/test_playground_site_e2e.sh` の不在・存在ガード、I18N 22 キー一致、ボタン安定化・タブ見切れ防止回帰ガードを更新して検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `site/playground.html` のヘッダーが `site/index.html` と同一構成（`MIT · Verified Workbench`、6 リンク）で、初期状態が `data-panel-right="open"` の広々 2 ペインであること
- [x] `#pg-toggle-top`・`data-panel-top`・`#pg-left-panel`・`#pg-toggle-left`・`#pg-mode-tabs`・レガシーノイズ要素がすべて撤去されていること
- [x] `モード` / `サンプル`（サブメニュー `▸`）/ `コード` / `実行` / `表示` / `ガイド` の 6 メニューが `role="menubar"` で動作し、`Ctrl/⌘+Enter`・`Ctrl/⌘+Shift+Enter`・`Ctrl/⌘+Alt+J`・`Esc` が有効であること
- [x] `role="tab"` == 6 かつ `role="tabpanel"` == 6、`[data-en][data-ja]` がプレーンテキストのみであること
- [x] 視覚的 SVG 右パネル開閉ボタン（`#pg-toggle-right` / `#pg-right-close` / `#pg-reopen-right`）が同期動作すること
- [x] ボタン押下時の横揺れ・縦ホップおよび選択タブ枠・フォーカスリングの見切れが解消されていること
- [x] 単一 Fixed Portal `#pg-tooltip` が 22 キー（日英 100% 一致、`380ms` ホバー遅延）で動作すること
- [x] `python3 scripts/verify_pages_site.py`・`bash tests/backend/test_playground_site_e2e.sh`・`bash tests/backend/test_proteus_compiler_wasm_e2e.sh`・Node.js 単体検証・`python3 scripts/verify_public_claims.py --check`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 6. 検証結果 / Verification Results
- **ローカルプレビュー指摘修正**:
  - `.pg-menubar-status` を `.pg-menubar-actions` 左側へ分離 + `tabular-nums`、`#pg-cancel` を `hidden` → `disabled` 常時マウント化、`body.pg-workbench .btn:hover { transform: none; }` によりボタンのガタつきを解消。
  - `.pg-tabs` にて継承 `.tab-list` を明示リセット（`border-bottom: 0; flex-wrap: nowrap; padding: 4px 4px;`）、`.pg-editor-head` / `.pg-right-head` を `40px` 高に統一、`body.pg-workbench :focus-visible` を `outline-offset: 1px`、`.pg-menu-entry:focus-visible` を内側 `box-shadow` 化、`.pg-submenu-popup` に `max-height: calc(100dvh - 120px); overflow-y: auto;`、`.pg-quiet-footer` を `26px` 高化して見切れを解消。
- **静的検証・E2E・品質ゲート**:
  - `styles.css` 波括弧バランス: `376 == 376`
  - `python3 scripts/verify_pages_site.py`: PASS（3 HTML / 4 JS / 10 required assets）
  - `bash tests/backend/test_playground_site_e2e.sh`: PASS（全 4 グループ、DOM ID `170/170`、22 tip keys 日英一致、負例 8 件、HTTP 200×17）
  - `bash tests/backend/test_proteus_compiler_wasm_e2e.sh`: PASS（全 8 グループ、10/10 スニペット一致）
  - Node.js 単体検証（禁止 DOM/CSSOM パターンゼロ、深層 `I18N` JA/EN 一致、`analyzeParens`）: PASS
  - `python3 scripts/verify_public_claims.py --check`: PASS
  - `bash .githooks/pre-commit`: PASS
