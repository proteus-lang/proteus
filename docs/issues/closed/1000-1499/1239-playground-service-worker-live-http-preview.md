---
ID: 1239
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: Service Worker 連携による仮想 HTTP サーバの fetch / iframe ライブプレビュー (ID: 1239)

## 1. 概要 / Summary
完了済み Issue [1238](1238-playground-virtual-loopback-tcp-http-server.md)（案 A: 仮想ループバック基盤 `proteus-net-vm.wasm`）を拡張し、Service Worker（`site/playground-sw.js`）経由で相対仮想パス `./__virtual-http__/*` への `fetch()` および `sandbox=""` 付き `<iframe>` リクエストを Web Worker 内 Proteus HTTP サーバへ転送してライブプレビューできるようにした（案 B）。

- GitHub Pages のサブパス配信（相対 URL 必須）および厳格 CSP に完全準拠。
- Service Worker 非対応環境・非セキュアコンテキストでは案 A（ワイヤトレース表示）へ安全にフォールバック。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [1238](1238-playground-virtual-loopback-tcp-http-server.md)（案 A: ブラウザ内仮想ループバック基盤、`proteus-net-vm.wasm`）
- 関連実装・検証:
  - [site/playground-sw.js](../../../../site/playground-sw.js)
  - [site/playground-worker.js](../../../../site/playground-worker.js)
  - [site/playground.html](../../../../site/playground.html)
  - [site/playground.js](../../../../site/playground.js)
  - [site/styles.css](../../../../site/styles.css)
  - [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)
  - [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [site/playground-sw.js](../../../../site/playground-sw.js)（新規作成: Service Worker 本体）
- [x] [site/playground.html](../../../../site/playground.html)（CSP `frame-src 'self'` 明示、`#pg-net-preview-wrap` / `<iframe id="pg-net-preview-frame" sandbox="">` / URL バー・リロードボタン追加、右ペイン `role="tab"` 6 件維持）
- [x] [site/playground.js](../../../../site/playground.js)（SW 遅延登録、`MessageChannel` ブリッジ、`net` モード HTML サンプル `net-http-html` 追加・非対応時フォールバック）
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（`resBytes` / `bodyBytes` 返却および `msg.type === "sw-http"` 対応）
- [x] [site/styles.css](../../../../site/styles.css)（プレビュー `<iframe>`・URL バー・リロードスタイル）
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)（`REQUIRED_FILES` に `playground-sw.js`、`frame-src: ("'self'",)`、`<iframe>` 空 `sandbox=""` 静的強制）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（負例 3 件・SW ルーティング＆ヘッダサニタイズ単体テスト・HTTP 200×20・DOM ID `188/188`）

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 実装対策 |
| :--- | :--- | :--- |
| **CWE-79**（同一オリジン SW 応答による XSS・親 DOM 侵害） | ユーザー編集した Proteus HTTP サーバが返す HTML/JS が親ページと同じオリジン権限で実行される | `<iframe id="pg-net-preview-frame" sandbox="">` を `verify_pages_site.py` で静的強制。SW 側で `Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; img-src data:; sandbox`、`X-Content-Type-Options: nosniff`、`Referrer-Policy: no-referrer` を強制付与 |
| **Cookie / Storage / SW 権限汚染** | 仮想 HTTP 応答のヘッダで親オリジンの Cookie・ストレージ・SW スコープを操作される | `Set-Cookie` / `Clear-Site-Data` / `Service-Worker-Allowed` / 外部 `Location` / 既存 CSP・`X-Frame-Options` をサニタイズ除去 |
| **CWE-22 / サブパス逸脱** | 想定外のパスを SW が横取りし、GitHub Pages サブパス配信や他アセットを破壊する | `<scope>__virtual-http__/` に完全一致するリクエストのみ捕捉し、その他は素通し |
| **CWE-400**（ハング・巨大応答） | サーバ側の応答停止や巨大ボディによるタブ凍結・メモリ枯渇 | `MessageChannel` 応答待ち 3,000 ms タイムアウト（`504` 返却）、レスポンスボディ `64 KiB` クランプ、不正ステータス `502` クランプ |
| **CSP 違反** | `frame-src` 未定義や禁止トークン混入 | `playground.html` は `frame-src 'self'` のみ追加（`unsafe-inline` / `unsafe-eval` / `innerHTML` / `console.log` / `localStorage` 不使用） |

---

## 5. 実装内容と検証結果 / Implementation & Verification
Branch: `feat/1239-playground-service-worker-live-http-preview`（Issue 1238 作業ツリー上に統合）

- `python3 scripts/verify_pages_site.py`: PASS（3 HTML files, 5 JS files, 11 required assets, playground manifest verified）
- `make test_playground_site_e2e`: PASS（4/4、負例 11 件［`iframe` `sandbox` 欠落 / `allow-scripts` / `allow-same-origin` 拒否含む］、SW 単体テスト［サブパス互換・ヘッダサニタイズ・64 KiB クランプ・502 クランプ］、DOM ID `188/188`、HTTP 200×20、I18N `22` キー）
- `make test_proteus_compiler_wasm_e2e`: PASS（9/9、`net-http-html` 追加後も 10 スニペットパリティ不変）
- `make verify_zero_gauche` / `make lint_sexpr`（660 ファイル）/ `make test_lint_sexpr`（27/27）: PASS

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Playground 上で起動した Proteus HTTP サーバの応答 HTML / JSON が仮想 URL（`./__virtual-http__/*`）経由の `fetch()` および `<iframe id="pg-net-preview-frame" sandbox="">` でライブ表示できること。
- [x] 仮想レスポンスから危険ヘッダが除去され、防御ヘッダ（CSP / `nosniff` / `Referrer-Policy`）が付与され、ボディ上限 `64 KiB` およびタイムアウト `504` が単体テストで PASS すること。
- [x] `scripts/verify_pages_site.py` が `frame-src 'self'` および `iframe sandbox=""` を静的強制し、負例 3 件（`sandbox` 欠落 / `allow-scripts` / `allow-same-origin`）を拒否すること。
- [x] Service Worker 非対応・非セキュア環境で案 A（Issue 1238）へ安全にフォールバックすること。
- [x] `verify_pages_site.py`、`test_playground_site_e2e`、`make verify_zero_gauche`、`make lint_sexpr` を含む関連品質ゲートが PASS すること。
