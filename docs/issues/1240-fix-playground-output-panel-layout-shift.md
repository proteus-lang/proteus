---
ID: 1240
種別: Bug
優先度: Medium
ステータス: Open (New)
---

# [BUG/SEC] Playground: リロード・実行時の右パネル（出力領域）レイアウトシフト（カクつき）解消 (ID: 1240)

## 1. 概要 / Summary
Browser Playground の右パネル（`#pg-panel-output`）が、ページリロード時や「実行」ボタン押下時のたびに上下・左右にカクカク動くレイアウトシフト（CLS）が発生している。通常レイアウトフロー上の動的要素の出し入れと高さ変化が 4 箇所で重なっていることが原因。

### 再現手順 / Steps to Reproduce
1. `site/playground.html` をブラウザで開く、またはリロードする。
2. 初期の初回自動実行中・完了時に `stdout` および `戻り値 / エラー` 領域が上下に動くことを確認する。
3. 「実行」ボタンを繰り返し押下し、毎回バナーの出現・消滅と `stdout` の収縮・再展開で上下に揺れることを確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground (`site/playground.html` on Chromium / Firefox / Safari)
- File: [site/playground.html](../../site/playground.html), [site/playground.js](../../site/playground.js), [site/styles.css](../../site/styles.css)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [site/playground.html](../../site/playground.html)（`#pg-panel-output`, `#pg-progress-banner`, `#pg-compile-notice`）
- [ ] [site/playground.js](../../site/playground.js)（`renderProgress`, `runCurrent`, `compileCurrent`, `renderResponse`, `renderCompileResponse`）
- [ ] [site/styles.css](../../site/styles.css)（`.pg-tab-panel`, `.pg-progress-banner`, `.pg-stdout-pre`, `.pg-result-pre`）
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)（DOM ID 維持・回帰ガード追加）

※ 既存の `tests/backend/test_playground_site_e2e.sh` で `id="pg-progress-banner"` と `id="pg-compile-notice"` の存在チェックがあるため、DOM 要素自体は削除せず CSS・表示タイミングで制御すること。

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **【最大要因】`#pg-progress-banner` が実行のたびに `stdout` の真上で一瞬だけ出現・消滅する**
   - `site/playground.html` で `#pg-progress-banner` が `.pg-output-grid` の真上の通常フローに配置されている。
   - `site/playground-worker.js` が実行ごとに毎回 `emitProgress(..., "running")` を送るため、`site/playground.js` が `hidden = false` → 数十 ms 後に `hidden = true` と切り替える。
   - これにより、実行のたびに `stdout` と `戻り値 / エラー` 全体が約 44px 下に落ちてすぐ戻る現象が毎回発生する。
2. **【実行時】`runCurrent()` 開始時に即座にクリア＋`.pg-stdout-pre:empty` で高さが縮む**
   - `site/playground.js` で実行開始と同時に `stdoutPre.textContent = ""` / `resultPre.textContent = ""` を実行している。
   - `site/styles.css` に `.pg-stdout-pre { min-height: 84px; }` と `.pg-stdout-pre:empty { min-height: 40px; }` があるため、空にした瞬間に `stdout` が `84px+` → `40px` へ縮んで `戻り値 / エラー` が上に跳ね、完了時に再び下に落ちる。
3. **【リロード時】初期描画 → `manifest.json` 読込 → 初回自動実行の 3 段階シフト**
   - リロード直後は `#pg-stdout` が空（`40px`）→ 初回実行で `#pg-progress-banner` 出現 → 完了でバナー消滅＋`stdout` 展開（`84px+`）と、短時間に 3 回レイアウトが動く。
4. **【補助要因】他バナーの出し入れ・スクロールバー幅の揺れ**
   - `#pg-compile-notice` / `#pg-verdict-banner` も `.pg-output-grid` の真上で `hidden` 切替される。
   - `.pg-tab-panel`（`site/styles.css`）に `scrollbar-gutter: stable` がなく、縦スクロールバーの出入りで横幅も揺れる。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: なし（ユーザー体験上の視覚的なガクつきのため恒久対策を直接適用）。
* **恒久対策 (Permanent Fix)**: 以下の 4 対策により、通常フロー押し下げ・空クリア時の収縮・スクロールバー横揺れを解消し、高速実行時 CLS = 0 を達成する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1240-fix-playground-output-panel-layout-shift`

1. **`#pg-progress-banner` の遅延表示＋非シフト化**:
   - 150〜200 ms 未満の高速実行ではバナーを出さない（`setTimeout` デバウンスで初回 DL・長時間実行時のみ表示）。
   - 表示時も通常フローを押し下げないよう、固定高さの通知スロット確保またはパネル上部オーバーレイ（`position: sticky` / `absolute`）にする（短時間実行は既存の `#pg-top-progress` バーと `#pg-badge-status` で通知）。
2. **`.pg-stdout-pre:empty` の高さ収縮を廃止し、実行中は前結果を減光維持**:
   - `.pg-stdout-pre:empty { min-height: 40px; }` を撤廃して常時 `min-height: 84px` に統一。
   - `runCurrent()` / `compileCurrent()` 開始時に即座に `textContent = ""` にせず、`data-running="true"`（例: `opacity: 0.55`）で前結果を保持し、結果到着時に一括置換（atomic swap）する。
3. **スクロールバー横揺れ防止**:
   - `.pg-tab-panel` に `scrollbar-gutter: stable;` を追加。
4. **通知バナーの配置整理（任意）**:
   - `#pg-compile-notice` を `.pg-output-grid` の下（または固定スロット／トースト）へ移動し、Wasm 生成 ⇄ 実行 切替時の縦ズレを抑止。
5. **回帰ガード追加**:
   - `tests/backend/test_playground_site_e2e.sh` で `id="pg-progress-banner"` / `id="pg-compile-notice"` 維持および `.pg-stdout-pre:empty` 収縮なし・`scrollbar-gutter: stable` 等の静的回帰チェックを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 通常実行（200 ms 未満）で `#pg-stdout` / `#pg-result` の Y 座標が実行前後で 0px シフト（CLS = 0）であること。
- [ ] リロード時の初回自動実行で `stdout` ボックスの高さ収縮（`40px ↔ 84px`）が起きないこと。
- [ ] 初回 Wasm ダウンロード等の長時間処理ではプログレス通知が適切に表示され、`aria-live="polite"` および既存 E2E（`test_playground_site_e2e` / `verify_pages_site.py`）がすべて PASS すること。
