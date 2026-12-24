---
ID: 1239
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] Playground: Service Worker 連携による仮想 HTTP サーバの fetch / iframe ライブプレビュー (ID: 1239)

## 1. 概要 / Summary
Issue 1238 の仮想ループバック基盤（案 A）を拡張し、Service Worker で仮想 URL（例: `/playground-virtual-http/*`）への `fetch()` および右ペイン `<iframe>` のリクエストを Web Worker 内の Proteus HTTP サーバ（`(proteus net http)`）へ転送して直接レンダリング・検証できるようにする（案 B）。

Service Worker のスコープ管理、CSP（`frame-src` / `connect-src` / `sandbox` 属性）検証、および Fuel / タイムアウト保護を対象とする。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [1238](1238-playground-virtual-loopback-tcp-http-server.md)（案 A: ブラウザ内仮想ループバック基盤）
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/styles.css](../../site/styles.css)
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1239-playground-service-worker-live-http-preview`

1. （`polish-issue` で詳細化）Service Worker（スコープ `/playground-virtual-http/*` 等）の設計・登録および Web Worker（Issue 1238 基盤）との `MessageChannel` ブリッジ構築。
2. （`polish-issue` で詳細化）CSP（`frame-src` / `connect-src`）・`<iframe>` `sandbox` 属性の厳格設計と `scripts/verify_pages_site.py` の静的検証ルール更新。
3. （`polish-issue` で詳細化）Playground 右ペインのライブプレビュー UI（URL バー・リロード・HTML/JSON 描画・Fuel/タイムアウト保護・SW 非対応時の案 A フォールバック）および E2E テストの実装。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）Playground 上で起動した Proteus HTTP サーバの応答 HTML / JSON が仮想 URL 経由の `fetch()` および `sandbox` 付き `<iframe>` でライブ表示できること。
- [ ] （`polish-issue` で詳細化）Service Worker 非対応環境で案 A（Issue 1238）へ安全にフォールバックし、`verify_pages_site.py` および `test_playground_site_e2e` を含む関連品質ゲートが PASS すること。
