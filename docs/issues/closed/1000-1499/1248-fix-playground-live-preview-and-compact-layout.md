---
ID: 1248
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [BUG/SEC] Playground の Live Preview 誤表示・404 と省領域レイアウトの修正 (ID: 1248)

## 1. 概要 / Summary
Browser Playground（[site/playground.html](../../../../site/playground.html)）において以下の 3 つの不具合・UX 課題を修正する。

1. `Live Preview` が不要なモード（`scheme`, `mini_rules`, `discount`, `c99`）や非 HTML サンプルでも表示されてしまう。
2. `TCP / HTTP サーバ` モードで `Live Preview` が「ページが見つかりません」（`site/404.html`）になる。
3. `TCP / HTTP サーバ` モードの入力フォーム（`Protocol / Method / Path / Body / Raw TCP`）および全体レイアウトが縦方向に広すぎる。

### 再現手順 / Steps to Reproduce
1. Playground を開く（`scheme` 等の非 `net` モード）と、`.pg-net-preview-wrap` に `hidden` 属性が付いていても `display: flex` により表示される。
2. `TCP / HTTP サーバ` モードで `HTML Live Preview (/page)` を実行すると、`sandbox=""` の opaque origin iframe が `./__virtual-http__/page` へのナビゲーションで SW をバイパスし `404.html` を表示する。
3. `TCP / HTTP サーバ` モードの入力ドックが 1 列縦積み（約 240 px）でエディタ領域を圧迫する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / Browser Playground (`site/`)
- Files: `site/styles.css`, `site/playground.js`, `tests/backend/test_playground_site_e2e.sh`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [styles.css](../../../../site/styles.css)
- [ ] [playground.js](../../../../site/playground.js)
- [ ] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **CSS `[hidden]` 指定の欠如**: `.pg-net-preview-wrap { display: flex; }` 等が UA スタイルシートの `[hidden] { display: none; }` を上書きしていた（同様の漏れが `#pg-net-method-wrap`, `#pg-net-path-wrap`, `#pg-compile`, `.pg-pass-badge`, `.pg-bench-bars`, `.pg-badge` 等計 11 要素に存在）。さらに `net` モード内でも `/json` や `/health` 等の非 HTML 応答で Live Preview を開いていた。
2. **opaque origin `sandbox=""` iframe での SW バイパス**: Fetch/SW 仕様上、厳格な `sandbox=""`（opaque origin `null`）iframe からのナビゲーションは Service Worker に捕捉されず、静的サーバの `./__virtual-http__/...`（`404.html`）へ直行していた。
3. **`#pg-input-net .pg-field-grid` 未定義と全体余白**: `#pg-input-rules` / `#pg-input-discount` と異なり `#pg-input-net .pg-field-grid` の列定義が無く、1 列の縦積みになっていた。またヘッダ・メニューバー・入力ドック・出力パネル全体の縦余白が大きかった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: ワイヤトレース（`#pg-net-wire`）で応答内容を確認する。
* **恒久対策 (Permanent Fix)**:
  - `body.pg-workbench [hidden] { display: none !important; }` および `.pg-net-preview-wrap[hidden]` / `.pg-field[hidden]` を追加し、全 `hidden` トグル要素の非表示を保証する。
  - `sandbox=""` を維持したまま `netPreviewFrameEl.srcdoc` へ直接応答を描画し、非 HTML 応答はエスケープして `<pre>` にラップする。Live Preview の自動表示は HTML 応答のみに限定する。
  - `#pg-input-net .pg-field-grid` を 1 行 4 列（`data-proto="raw"` 時は 2 列）に統合し、Playground 全体の縦余白・高さを省領域化する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1248-fix-playground-live-preview-and-compact-layout`

1. `site/styles.css`: `[hidden]` 保護ルール、`#pg-input-net` / `[data-proto="raw"]` 単一行グリッド、全体省領域化（既存 `#1240` CLS ガード・`.pg-stdout-pre` `min-height: 84px` 等を維持）。
2. `site/playground.js`: `escapeHtmlText`, `getHttpHeaderValue`, `isHtmlHttpResponse`, `buildPreviewSrcdoc`, `renderNetPreviewDocument`, `clearNetPreview`, `syncNetProtoUi` を実装し、`loadNetPreviewFrame` を `ensureSwWorker()` + `srcdoc` 化。`net-http-html` からインライン `style` を除去。
3. `tests/backend/test_playground_site_e2e.sh`: `#1248` の CSS/JS 回帰テストを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `python3 scripts/verify_pages_site.py` PASS
- [x] `bash tests/backend/test_playground_site_e2e.sh` PASS（#1248 CSS `[hidden]`・コンパクトグリッド・`srcdoc`・HTML 判定・エスケープ検証含む、CSS `393==393`、`frame=150px`）
- [x] `python3 scripts/verify_public_claims.py --check` PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` PASS（669 files, 27/27）
