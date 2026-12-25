---
ID: 1240
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-25
---

# [BUG/SEC] Playground: リロード・実行時の右パネル（出力領域）レイアウトシフト（カクつき）解消 (ID: 1240)

## 1. 概要 / Summary
Browser Playground の右パネル（`#pg-panel-output`）が、ページリロード時や「実行」ボタン押下時のたびに上下・左右にカクカク動くレイアウトシフト（CLS）が発生していた。通常レイアウトフロー上の動的要素の出し入れと高さ変化が 4 箇所で重なっていたことが原因であり、すべて解消した。

### 再現手順 / Steps to Reproduce
1. `site/playground.html` をブラウザで開く、またはリロードする。
2. 初期の初回自動実行中・完了時に `stdout` および `戻り値 / エラー` 領域が上下に動くことを確認する。
3. 「実行」ボタンを繰り返し押下し、毎回バナーの出現・消滅と `stdout` の収縮・再展開で上下に揺れることを確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground (`site/playground.html` on Chromium / Firefox / Safari)
- File: [site/playground.html](../../../../site/playground.html), [site/playground.js](../../../../site/playground.js), [site/styles.css](../../../../site/styles.css)

---

## 2. トレーサビリティ & 影響範囲 / Scope and Affected Files
- [x] [site/playground.html](../../../../site/playground.html)（`#pg-panel-output`、`#pg-progress-banner`、`#pg-compile-notice` を `.pg-output-grid` 直下へ移動）
- [x] [site/playground.js](../../../../site/playground.js)（`setRunning` `data-running` 切替、`PROGRESS_BANNER_DELAY_MS = 180`・`hideProgressBanner()`・`renderProgress` デバウンス、`runCurrent`/`compileCurrent` atomic swap、全終了経路でのタイマー解除）
- [x] [site/styles.css](../../../../site/styles.css)（`.pg-tab-panel` `position: relative` & `scrollbar-gutter: stable`、`.pg-progress-banner` 非シフト `position: absolute` オーバーレイ、`.pg-compile-notice` 分離、`.pg-stdout-pre:empty` 削除、`.pg-stdout-pre/.pg-result-pre[data-running="true"]` 減光＋`prefers-reduced-motion` 対応）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（Group 8: CSS 波括弧バランス・`.pg-stdout-pre:empty` 不在・`scrollbar-gutter: stable`・`position: absolute`・DOM 配置順・atomic swap・デバウンス挙動テスト追加）
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)（静的サイト・CSP 検証 PASS）

> [!NOTE]
> 既存の [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh) で `id="pg-progress-banner"` および `id="pg-compile-notice"`（ならびに配下の `id="pg-compile-notice-text"`, `id="pg-compile-copy-res-btn"`, `id="pg-compile-bench-btn"`）の存在チェックがあるため、DOM 要素自体は削除せず CSS・配置・表示タイミングで制御した。

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **【最大要因】`#pg-progress-banner` が実行のたびに `stdout` の真上で一瞬だけ出現・消滅する**
   - `site/playground.html` で `#pg-progress-banner` が `.pg-output-grid` の真上の通常フローに配置されていた。
   - `site/playground-worker.js` が実行ごとに毎回 `emitProgress(..., "running")` を送るため、`renderProgress()` が `hidden = false` → 数十 ms 後に `hidden = true` と切り替えていた。
   - これにより、実行のたびに `stdout` と `戻り値 / エラー` 全体が約 44px 下に落ちてすぐ戻る現象が毎回発生していた。
2. **【実行時】`runCurrent()` / `compileCurrent()` 開始時に即座にクリア＋`.pg-stdout-pre:empty` で高さが縮む**
   - 実行開始と同時に `stdoutPre.textContent = ""` / `resultPre.textContent = ""` を実行していた。
   - `.pg-stdout-pre { min-height: 84px; }` と `.pg-stdout-pre:empty { min-height: 40px; }` があるため、空にした瞬間に `stdout` が `84px+` → `40px` へ縮んで `戻り値 / エラー` が上に跳ね、完了時に再び下に落ちていた。
3. **【リロード時】初期描画 → `manifest.json` 読込 → 初回自動実行の 3 段階シフト**
   - リロード直後は `#pg-stdout` が空（`40px`）→ 初回実行で `#pg-progress-banner` 出現 → 完了でバナー消滅＋`stdout` 展開（`84px+`）と、短時間に 3 回レイアウトが動いていた。
4. **【補助要因】他バナーの出し入れ・スクロールバー幅の揺れ**
   - `#pg-compile-notice` および `#pg-verdict-banner` も `.pg-output-grid` の真上で `hidden` 切替されていた。
   - `.pg-tab-panel` に `scrollbar-gutter: stable` がなく、縦スクロールバーの出入りで横幅も揺れていた。

---

## 4. セキュリティ・アクセシビリティ脅威分析と対策 / Security & Accessibility Threat Model

| 観点 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-79 / CSP（`style-src 'self'`）** | 実行中表示や減光処理にインライン `style="..."` や `innerHTML` を使うと CSP 違反や XSS リスクを生む | 実行中・減光状態はすべて `data-running="true"\|"false"` 属性と `site/styles.css` ルールで表現し、テキスト更新は `textContent` のみ使用 |
| **タイマー残留 / 競合状態** | 遅延表示用 `setTimeout` を完了・エラー・キャンセル・タイムアウト・プリセット切替時に解除し忘れると、終了後に古いプログレスバナーが残存表示される | タイマー解除と非表示化を `hideProgressBanner()` に集約し、全 6 経路（message / error / cancel / selectPreset / runCurrent timeout / compileCurrent timeout）から必ず呼び出し |
| **アクセシビリティ（`aria-live="polite"`・キーボード操作）** | バナー非表示化や移動によりスクリーンリーダー通知やボタン操作性が損なわれる | `id="pg-progress-banner"` と `aria-live="polite"` を DOM 上に維持し、180 ms 超の長時間処理のみ通知。`#pg-compile-notice` を `.pg-output-grid` の下へ移動後も配下ボタンのキーボード操作性を維持 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1240-fix-playground-output-panel-layout-shift`

1. **Step 1 (`site/playground.html`)**: `#pg-compile-notice` を `.pg-output-grid` 直下へ移動し、全 DOM ID・属性を維持。
2. **Step 2 (`site/styles.css`)**: `.pg-tab-panel` に `position: relative;`・`scrollbar-gutter: stable;`、`.pg-progress-banner` を `position: absolute` オーバーレイ化、`.pg-stdout-pre:empty` 撤廃、`data-running="true"` 減光＋`prefers-reduced-motion` 対応。
3. **Step 3 (`site/playground.js`)**: `PROGRESS_BANNER_DELAY_MS = 180`・`hideProgressBanner()`・`renderProgress()` デバウンス、`setRunning()` の `data-running` 切替、`runCurrent()` / `compileCurrent()` 開始時の即クリア撤廃とエラー／タイムアウト／キャンセル時の確実なリセット。
4. **Step 4 (`tests/backend/test_playground_site_e2e.sh`)**: Group 8 静的・挙動回帰ガードを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 通常実行（180 ms 未満）で `#pg-progress-banner` が表示されず、`#pg-stdout` / `#pg-result` の Y 座標が実行前後で 0px シフト（CLS = 0）となる構造であること（デバウンス単体テストおよび `position: absolute` オーバーレイ化で確認）。
- [x] 初回 Wasm ダウンロード等の長時間処理（180 ms 超）では `#pg-progress-banner` が通常フローを押し下げずにオーバーレイ表示され、`aria-live="polite"` で通知され、完了・エラー・キャンセル・タイムアウト・プリセット切替時に `hideProgressBanner()` で確実に消去されること。
- [x] リロード時の初回自動実行および再実行時に `#pg-stdout` の高さ収縮（`40px ↔ 84px`）が起きず（`.pg-stdout-pre:empty` 削除済・常時 `min-height: 84px`）、実行中は前結果が `data-running="true"` で減光維持された後に一括置換されること。
- [x] `.pg-tab-panel` に `scrollbar-gutter: stable;` が適用され、縦スクロールバー出入りによる横揺れが発生しないこと。
- [x] `#pg-compile-notice` が `.pg-output-grid` の下に配置され、Wasm 生成 ⇄ 実行 切替時に `#pg-stdout` / `#pg-result` が上下にズレないこと。
- [x] `make test_playground_site_e2e`（4/4 PASS・DOM `206/206`・負例 `12/12`・HTTP 200×23・Group 8 zero-CLS guards `CSS 384==384, delay=180ms, atomic swap, debounce`）、`python3 scripts/verify_pages_site.py`（PASS）、`make verify_zero_gauche` / `make lint_sexpr`（`666/666`） / `make test_lint_sexpr`（`27/27`）が 100% PASS すること。
